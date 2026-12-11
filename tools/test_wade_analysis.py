"""The wade database, the statistics, the report, the timer's decision and the way from a death to a fix
(wade_db, wade_stats, wade_report, wade_death).

Run: python -B tools/test_wade_analysis.py
"""
import contextlib
import io
import json
import os
from pathlib import Path
import random
import re
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wade_db as db
import wade_death as death
import wade_report as report
import wade_stats as stats

EXPORT = {"anvil": {"classes_seen": ["runewarden"], "races_seen": ["horkval"]}, "hymn": {"classes_seen": ["bard"]},
          "common": {"classes_seen": ["bard", "magi", "monk"]}, "dao": {"classes_seen": ["magi"]}}


def hist(claims, offers):
    """The shape that load_table gives: Lua lists are dicts from 1."""
    f = lambda rows, *keys: {i: dict(zip(keys, r)) for i, r in enumerate(rows, 1)}
    return {"claims": f(claims, "run", "ripple", "name"), "offers": f(offers, "run", "ripple", "name")}


class Join(unittest.TestCase):
    def test_a_piece_continues_only_from_the_ripple_we_reached(self):
        self.assertTrue(db.continues(18, 19))
        self.assertTrue(db.continues(18, 18))
        self.assertFalse(db.continues(18, 17))
        self.assertFalse(db.continues(1, 1), "ripple 1 is a new wade")
        self.assertTrue(db.continues(1, 1, paused=True), "a pause on ripple 1 is the same wade")
        self.assertFalse(db.continues(None, 5))

    def test_history_runs_join_to_climbs(self):
        h = hist([], [(260, 1, "A"), (260, 18, "A"), (263, 19, "A"), (263, 35, "A"), (264, 36, "A"), (265, 1, "A")])
        w = db.history_wades(h, {})
        self.assertEqual([(x["first"], x["last"], x["runs"]) for x in w], [(1, 36, [260, 263, 264]), (1, 1, [265])])

    def test_old_claims_carry_the_ripple_of_their_screen(self):
        # Two screens have the stamp 1: the one at the start, and the one after ripple 1.
        h = hist([(1, 1, "S"), (1, 1, "A"), (1, 2, "B")],
                 [(1, 1, "S"), (1, 1, "X"), (1, 1, "A"), (1, 1, "Y"), (1, 2, "B"), (1, 2, "Z")])
        w = db.history_wades(h, {})[0]
        self.assertEqual(w["boons"], [(1, "S", "claim"), (2, "A", "claim"), (3, "B", "claim")])
        self.assertEqual(sorted(o[2] for o in w["offers"] if o[3]), ["A", "B", "S"])
        self.assertEqual(w["last"], 3, "a boon claimed after ripple 2 was carried into ripple 3")

    def test_new_claims_carry_the_next_ripple(self):
        # "Both" is on the screens 2 and 3; it was claimed on the screen 2, with the stamp 3.
        h = hist([(1, 1, "S"), (1, 2, "A"), (1, 3, "Both"), (1, 4, "C")],
                 [(1, 1, "S"), (1, 1, "A"), (1, 2, "Both"), (1, 2, "Z"), (1, 3, "Both"), (1, 3, "C")])
        w = db.history_wades(h, {})[0]
        self.assertEqual(w["boons"], [(1, "S", "claim"), (2, "A", "claim"), (3, "Both", "claim"), (4, "C", "claim")])
        self.assertEqual(sorted((o[0], o[2]) for o in w["offers"] if o[3]), [(1, "A"), (1, "S"), (2, "Both"), (3, "C")])
        self.assertEqual(w["last"], 4)

    def test_a_reroll_in_a_new_run_has_the_moved_number_itself(self):
        late = [(1, n + 1, "B%d" % n) for n in range(2, 6)] + [(1, 6, "Reroll")]
        w = db.history_wades(hist(late, [(1, n, "B%d" % n) for n in range(2, 6)] + [(1, 6, "Reroll")]), {})
        self.assertEqual([b for b in w[0]["boons"] if b[1] == "Reroll"], [(6, "Reroll", "claim")])
        self.assertEqual(w[0]["last"], 6)

    def test_a_listed_boon_needs_no_ripple(self):
        h = hist([(1, 5, "A")], [(1, 5, "A")])
        h["claims"] = {1: {"run": 1, "name": "(ECHO) A", "fromList": True}}
        w = db.history_wades(h, {})[0]
        self.assertEqual((w["boons"], w["offers"]), ([(5, "A", "list")], [(5, 0, "A", 0)]), "the list does not say which screen")

    def test_class_from_the_boons(self):
        self.assertEqual(db.infer({"Anvil", "Common"}, EXPORT, "classes_seen"), "Runewarden")
        self.assertEqual(db.infer({"Anvil"}, EXPORT, "races_seen"), "Horkval")
        self.assertIsNone(db.infer({"Common"}, EXPORT, "classes_seen"), "a boon of three classes says nothing")
        self.assertIsNone(db.infer({"Anvil", "Hymn"}, EXPORT, "classes_seen"), "two classes, one boon each")

    def test_history_is_cut_where_the_log_starts(self):
        h = hist([], [(5, 1, "A"), (5, 9, "A"), (5, 10, "A"), (6, 1, "A")])
        w = db.history_wades(h, {}, cut=(5, 10))
        self.assertEqual([(x["first"], x["last"]) for x in w], [(1, 9)])


WHO = {"class": "Magi", "race": "Horkval", "lvl": 101.5, "gold": 1000, "mhp": 9000}


def status(t, n, **kw):
    return dict({"t": t, "e": "status", "n": n, "lives": 3, "auto": True, "go": True, "who": WHO, "run": 7}, **kw)


def rip(t, n, **kw):
    return dict({"t": t, "e": "rip", "n": n, "sec": 100, "done": True, "waves": 1, "nk": 10, "din": 5000, "dout": 90000, "cbt": 80,
                 "minhp": 60, "deaths": 0, "kills": {"a rat": 10}, "hit": [["a rat", "fire", 10, 5000, 900]], "spawn": ["Rats!"]}, **kw)


class Journal(unittest.TestCase):
    def one(self, rows):
        w = db.journal_wades(rows)
        self.assertEqual(len(w), 1, [(x["first"], x["last"]) for x in w])
        return w[0]

    def test_the_typed_name_of_an_echo_is_its_option(self):
        # The rows of 2026-12-03_150638.jsonl, ripple 10: until v4.7.595 the log had the typed text for an echo.
        w = self.one([status(1, 10), rip(9, 10), {"t": 10, "e": "offer", "n": 10, "at": 10, "b": ["(ECHO) Legacy", "Dulled Senses", "Iron Throat", "Restoration"]},
                      {"t": 11, "e": "claim", "n": 11, "at": 10, "b": "legacy", "ok": True}, status(12, 11)])
        self.assertEqual(w["boons"], [(11, "Legacy", "claim")])
        self.assertEqual([o[2] for o in w["offers"] if o[3]], ["Legacy"])

    def test_a_wade_from_start_to_death(self):
        rows = [{"t": 1, "e": "open", "ver": "9.9"}, {"t": 1, "e": "start", "coin": "face"}, {"t": 2, "e": "offer", "at": 0, "b": ["S", "X"]},
                {"t": 3, "e": "claim", "at": 0, "b": "S", "ok": True}, status(4, 1, go=False), rip(104, 1), {"t": 105, "e": "offer", "n": 1, "at": 1, "b": ["A", "B"]},
                status(106, 2), {"t": 107, "e": "claim", "n": 2, "b": "A", "ok": True}, {"t": 108, "e": "claim", "n": 2, "b": "B", "ok": False},
                rip(200, 2, done=False, deaths=1), {"t": 190, "e": "death", "n": 2, "killer": "a cat", "lives": 1},
                {"t": 201, "e": "end", "n": 2, "threads": 55}]
        w = self.one(rows)
        self.assertEqual((w["first"], w["last"], w["reason"], w["class"], w["class_src"], w["coin"], w["version"], w["threads"]),
                         (1, 2, "died", "Magi", "log", "face", "9.9", 55))
        self.assertEqual(w["boons"], [(1, "S", "claim"), (2, "A", "claim")], "an unconfirmed claim is no boon")
        self.assertEqual([(o[0], o[2]) for o in w["offers"] if o[3]], [(1, "S"), (1, "A")])
        self.assertEqual([w["ripples"][n]["done"] for n in (1, 2)], [1, 0])

    def test_our_own_text_is_no_source_of_damage(self):
        # the first live ripple, 2026-12-03 11:20
        own = ["~#:#:#:# [#] [#] |(#)|[] Target: Burns # ", "~(LEVI): [V#] States reset", "~Equilibrium used: #.#s.", "~(MNEM): [explore] room clear -> moving sw."]
        hit = [[m, "raw", 2, 10, 5 + i] for i, m in enumerate(own)] + [["~The roaring inferno engulfs you", "fire", 1, 1351, 1351]]
        self.assertEqual(self.one([status(1, 6), rip(9, 6, hit=hit)])["hits"],
                         {(6, "not named", "raw"): [8, 40, 8], (6, "~The roaring inferno engulfs you", "fire"): [1, 1351, 1351]})

    def test_leave_without_a_death(self):
        w = self.one([{"t": 1, "e": "start"}, status(2, 1), rip(100, 1), {"t": 400, "e": "end", "n": 2}])
        self.assertEqual(w["reason"], "left")

    def test_the_screen_after_the_last_ripple_is_no_ripple(self):
        w = self.one([{"t": 1, "e": "start"}, status(2, 5), rip(100, 5), {"t": 101, "e": "offer", "n": 5, "at": 5, "b": ["A"]},
                      status(102, 6, go=False), {"t": 400, "e": "end", "n": 6}])
        self.assertEqual((w["last"], w["reason"], db.last_end(w), sorted(w["ripples"])), (5, "left", "beaten", [5]))
        w = self.one([status(2, 5), rip(100, 5), status(102, 6), {"t": 400, "e": "end", "n": 6}])
        self.assertEqual((w["last"], db.last_end(w)), (6, None), "WADE LEAVE in a ripple is no failure in it")
        self.assertEqual(db.journal_wades([{"t": 1, "e": "start"}, {"t": 2, "e": "offer", "at": 0, "b": ["A"]}, status(3, 1, go=False),
                                           {"t": 9, "e": "end", "n": 1}]), [], "left at the first screen")

    def test_a_reroll_and_a_second_pick_come_from_the_ripple_that_was_beaten(self):
        w = self.one([status(1, 5), rip(100, 5), {"t": 101, "e": "offer", "n": 5, "at": 5, "b": ["A"]}, status(102, 6, go=False),
                      {"t": 103, "e": "offer", "n": 6, "at": 5, "b": ["B", "C"]}, {"t": 104, "e": "claim", "n": 6, "at": 5, "b": "B", "ok": True},
                      {"t": 105, "e": "claim", "n": 6, "at": 5, "b": "C", "ok": True}, status(110, 6)])
        self.assertEqual(w["boons"], [(6, "B", "claim"), (6, "C", "claim")])
        self.assertEqual(w["offers"], [(5, 1, "A", 0), (5, 2, "B", 1), (5, 2, "C", 1)])

    def test_the_boon_bands_trial_rows(self):
        # 020 `band`: one row a judged screen; the first screen of a wade comes before its ripple number, like its offer.
        w = self.one([{"t": 1, "e": "start"}, {"t": 2, "e": "offer", "at": 0, "b": ["A", "B"]},
                      {"t": 3, "e": "band", "at": 0, "arm": True, "band": "A", "today": "B", "how": "trial"},
                      {"t": 4, "e": "claim", "at": 0, "b": "B", "ok": True}, status(5, 1, go=False), rip(100, 1),
                      {"t": 101, "e": "offer", "n": 1, "at": 1, "b": ["C", "D"]},
                      {"t": 102, "e": "band", "n": 1, "at": 1, "arm": True, "band": "C", "today": "C", "how": "trial"},
                      {"t": 103, "e": "band", "n": 1, "at": 1, "arm": True, "band": "D", "today": "C", "how": "trial"},
                      {"t": 104, "e": "end", "n": 2}])
        self.assertEqual((w["band"], w["band_how"]), (1, "trial"))
        self.assertEqual(sorted(w["bands"].values()), [(1, 1, 1, "A", "B", "trial"), (1, 2, 1, "C", "C", "trial")], "a screen judged twice: the first row")
        self.assertIsNone(self.one([status(1, 3), rip(9, 3)])["band"], "no band row: no arm")
        # a reimport at a boon screen (no start line, no number yet): the band row waits for the next status, as its offer does
        w = self.one([{"t": 1, "e": "open", "ver": "9.9"}, {"t": 2, "e": "offer", "b": ["A", "B"]},
                      {"t": 3, "e": "band", "arm": False, "band": "A", "today": "B", "how": "trial"}, status(4, 6), rip(9, 6)])
        self.assertEqual((w["band"], list(w["bands"].values())), (0, [(5, 1, 0, "A", "B", "trial")]))

    def test_a_band_row_after_the_claim_of_its_screen_is_a_stale_row(self):
        # `mnem advise`, or a summary that ran after a fast claim, writes a later row for a screen already judged or claimed.
        w = self.one([{"t": 1, "e": "start"}, {"t": 2, "e": "offer", "at": 0, "b": ["A", "B"]},
                      {"t": 3, "e": "band", "at": 0, "arm": True, "band": "X", "today": "Y", "how": "trial"},
                      {"t": 4, "e": "claim", "at": 0, "b": "A", "ok": True},
                      {"t": 5, "e": "band", "at": 0, "arm": True, "band": "Z", "today": "Z", "how": "trial"},
                      status(6, 1, go=False), rip(100, 1), {"t": 104, "e": "end", "n": 2}])
        self.assertEqual(list(w["bands"].values()), [(1, 1, 1, "X", "Y", "trial")], "the first row of the screen stays")
        w = self.one([{"t": 1, "e": "start"}, {"t": 2, "e": "offer", "at": 0, "b": ["A", "B"]},
                      {"t": 3, "e": "claim", "at": 0, "b": "A", "ok": True},
                      {"t": 4, "e": "band", "at": 0, "arm": True, "band": "Z", "today": "Z", "how": "trial"},
                      status(5, 1, go=False), rip(100, 1), {"t": 104, "e": "end", "n": 2}])
        self.assertEqual(list(w["bands"].values()), [], "a row written after the claim of its screen is not kept")
        self.assertEqual((w["band"], w["band_how"]), (1, "trial"), "the arm line still reads it")

    def test_a_death_that_is_written_after_the_end_belongs_to_it(self):
        w = self.one([status(1, 6), rip(99, 6, done=False), {"t": 100, "e": "end", "n": 6}, {"t": 101, "e": "death", "n": 6, "killer": "a cat"}])
        self.assertEqual((w["reason"], len(w["deaths"]), db.last_end(w)), ("died", 1, "lost"))

    def test_a_life_lost_and_the_ripple_beaten_is_not_the_end(self):
        w = self.one([status(1, 6), {"t": 100, "e": "death", "n": 6, "killer": "a cat"}, rip(150, 6), {"t": 190, "e": "end", "n": 7}])
        self.assertEqual((w["reason"], db.last_end(w)), ("left", "beaten"))

    def test_pause_restart_and_a_missed_start_are_one_wade(self):
        w = self.one([{"t": 1, "e": "start"}, status(2, 1), status(90, 5), {"t": 100, "e": "pause", "n": 5},
                      {"t": 500, "e": "open", "ver": "9.9"}, {"t": 501, "e": "start", "paused": True}, status(502, 5), rip(600, 5),
                      {"t": 700, "e": "open", "ver": "9.9"}, status(702, 6)])
        self.assertEqual((w["first"], w["last"], w["pieces"], w["reason"]), (1, 6, 2, "open"))

    def test_the_screen_of_a_resume_comes_before_its_ripple(self):
        w = self.one([{"t": 1, "e": "start"}, {"t": 2, "e": "offer", "b": ["A", "B"]}, {"t": 3, "e": "claim", "b": "B", "ok": True}, status(4, 36)])
        self.assertEqual((w["first"], w["offers"], w["boons"]), (36, [(35, 1, "A", 0), (35, 1, "B", 1)], [(36, "B", "claim")]))

    def test_a_new_start_at_ripple_1_closes_the_old_one(self):
        w = db.journal_wades([{"t": 1, "e": "start"}, status(2, 1), status(90, 5), {"t": 100, "e": "start"}, status(101, 1)])
        self.assertEqual([(x["last"], x["reason"]) for x in w], [(5, "not seen"), (1, "open")])

    def test_a_missed_end_and_a_missed_start(self):
        w = db.journal_wades([status(1, 8), status(50, 1)])
        self.assertEqual([x["first"] for x in w], [8, 1], "a lower ripple in WADE STATUS is another wade")
        self.one([status(1, 8), status(50, 9), rip(51, 8)])     # a late row is not

    def test_the_same_screen_twice_is_one_offer(self):
        s = {"e": "offer", "n": 3, "b": ["A", "B"]}
        w = self.one([status(1, 3), dict(s, t=2), dict(s, t=3), {"t": 4, "e": "offer", "n": 3, "b": ["C", "D"]}])
        self.assertEqual([o[2] for o in w["offers"]], ["A", "B", "C", "D"], "a reroll is a new screen, a re-print is not")

    def test_the_boons_list_fills_what_was_missed(self):
        w = self.one([status(1, 3), {"t": 2, "e": "offer", "n": 3, "at": 3, "b": ["A"]}, {"t": 3, "e": "claim", "n": 3, "at": 3, "b": "A", "ok": True},
                      {"t": 4, "e": "held", "n": 4, "b": [["A", 2, "rare"], ["Z", 1, "common"]]}])
        self.assertEqual(sorted(w["boons"]), [(4, "A", "claim"), (4, "A", "list"), (4, "Z", "list")])

    def test_the_log_continues_a_climb_of_the_history(self):
        old = db.history_wades(hist([(1, 1, "S"), (1, 19, "Q")], [(1, 1, "S"), (1, 18, "Q")]), EXPORT)
        new = db.journal_wades([status(1, 20), {"t": 2, "e": "held", "n": 20, "b": [["S", 1, "c"], ["Q", 1, "c"], ["N", 1, "c"]]}])
        w = db.join_history(old, new)
        self.assertEqual(len(w), 1)
        self.assertEqual((w[0]["first"], w[0]["last"], w[0]["source"], w[0]["class"]), (1, 20, "log", "Magi"))
        self.assertEqual(sorted(b[1] for b in w[0]["boons"]), ["N", "Q", "S"], "the list repeats what the history has")

    def test_a_reimport_at_the_boon_screen_keeps_the_picks(self):
        # live, 2026-12-03 11:16: the recorder began between the screen of ripple 5 and the GO! of ripple 6
        old = db.history_wades(hist([(1, 1, "S"), (1, 6, "Indomitable")], [(1, 1, "S"), (1, 5, "Indomitable"), (1, 5, "X")]), {}, cut=(1, 6))
        rows = [{"t": 1, "e": "open", "ver": "9.9"}, {"t": 2, "e": "claim", "b": "Indomitable", "ok": True},
                {"t": 3, "e": "stat", "n": 6, "str": 16}, status(4, 6), rip(9, 6, partial=True)]
        w = db.join_history(old, db.journal_wades(rows))
        self.assertEqual([(x["first"], x["last"]) for x in w], [(1, 6)])
        self.assertIn((6, "Indomitable", "claim"), w[0]["boons"])
        self.assertEqual({o[2]: o[3] for o in w[0]["offers"] if o[0] == 5}, {"Indomitable": 1, "X": 0})
        # live, 12:09: the recorder had stopped at ripple 7, the reimport came at the screen of ripple 12 (client from v4.7.580 on: no old number)
        empty = dict(waves=0, nk=0, din=0, dout=0, cbt=0, minhp=100, partial=True, hid=0, kills=None, hit=None, spawn=None)
        rows = [status(1, 7), rip(5, 7), dict(rip(9, None, **empty), sec=3), {"t": 10, "e": "held", "b": [["Late", 1, "rare"]]},
                {"t": 11, "e": "offer", "b": ["A", "B"]}, {"t": 12, "e": "claim", "b": "A", "ok": True}, status(13, 13), rip(19, 13, hid=2)]
        w = self.one(rows)
        self.assertEqual(sorted(w["boons"]), [(13, "A", "claim"), (13, "Late", "list")])
        self.assertEqual([o[0] for o in w["offers"]], [12, 12])
        self.assertEqual((w["ripples"][7]["sec"], w["ripples"][7].get("hidden"), w["ripples"][13]["hidden"]), (100, None, 2))
        w = self.one([status(1, 7), rip(5, 7, **empty), status(9, 8)])       # it was beaten, and we did not see the fight
        self.assertEqual((w["ripples"][7]["done"], w["ripples"][7].get("sec"), w["ripples"][7].get("hidden")), (1, None, None))
        # live, 13:59: a reimport in the middle of a ripple, then a death before the next status row. Neither row has a number
        w = self.one([status(1, 17), {"t": 2, "e": "open", "ver": "9.9"}, {"t": 3, "e": "held", "b": [["Late", 1, "rare"]]},
                      {"t": 4, "e": "death", "by": "an unbound firestorm elemental"}])
        self.assertEqual((w["boons"], [d["n"] for d in w["deaths"]]), ([(17, "Late", "list")], [17]))
        # a session that began with a pick and no ripple gives it to no later session
        rows = [{"t": 1, "e": "claim", "b": "A", "ok": True}, {"t": 2, "e": "open", "ver": "9.9"}, status(4, 6), rip(9, 6)]
        self.assertEqual(self.one(rows)["boons"], [])


# A trial wade needs a band row to be a trial wade: one screen whose two tops are the same (no override screen).
SAME = [("A", "A", "trial", ["A"])]


class TrialRows:
    """The rows of trial wades for the boon bands trial (014): wade(on, last ripple, dies, [(band pick, today's pick, how, [picks])])."""

    def __init__(self):
        self.rows, self.t = [], 0

    def wade(self, on, last, die, screens):
        self.t += 1000
        t, rows = self.t, self.rows
        rows.append({"t": t, "e": "start"})
        for i, (band, today, how, picks) in enumerate(screens):
            # Each screen has its own time stamps (read_journal sorts by time: with shared stamps all offers sort before all
            # claims, and screens 2 and 3 vanish) and its own options: the names get the screen's number.
            at = t + 1 + 0.01 * 3 * i
            nm = lambda x: None if x is None else "%s%d" % (x, i)
            rows.append({"t": at, "e": "offer", "at": 0, "b": ["A%d" % i, "B%d" % i, "C%d" % i]} if i == 0 else
                        {"t": at, "e": "offer", "n": 1, "at": 0, "b": ["A%d" % i, "B%d" % i, "C%d" % i]})
            rows.append({"t": at + 0.01, "e": "band", "at": 0, "arm": on, "band": nm(band), "today": nm(today), "how": how})
            rows += [{"t": at + 0.02, "e": "claim", "at": 0, "b": nm(p), "ok": True} for p in picks]
        for n in range(1, last + 1):
            rows.append(status(t + 10 * n, n))
            if n < last:
                rows.append(rip(t + 10 * n + 5, n))
        if die:
            rows += [rip(t + 10 * last + 5, last, done=False, deaths=1), {"t": t + 10 * last + 6, "e": "death", "n": last, "killer": "a cat", "lives": 1}]
        rows.append({"t": t + 10 * last + 8, "e": "end", "n": last})


def make_db(folder, rows, history=None):
    """Through the real writer."""
    with contextlib.redirect_stdout(io.StringIO()):
        wades = db.join_history(db.history_wades(history or {}, EXPORT), db.journal_wades(rows))
        path = os.path.join(folder, "wades.db")
        library = {"Good": {"rarity": "rare", "description": "<red>it \"helps\""}}
        library.update({"Im%d" % i: {"description": "You are immune to the x affliction."} for i in range(30)})
        library.update({"D%d" % i: {"description": "Gain 25% resistance to fire damage."} for i in range(20)})
        db.write_db(path, wades, library, [], {})
    return path


def many(seed=3, per=60, weak_kind=False):
    """A Magi wade ends four times as often per ripple. "Bad" triples the risk; "Late" is only offered deep, and
    does nothing. "D0" to "D19" do nothing either: what chance alone does is learned from them.
    `weak_kind`: 30 "immune" boons, and each one held makes the risk 30% higher."""
    rnd, rows, t = random.Random(seed), [], 0
    for i in range(2 * per):
        cls, risk = (("Runewarden", .015), ("Magi", .06))[i % 2]
        bad, t = rnd.random() < .5, t + 1000
        rows.append({"t": t, "e": "start"})
        n, weak = 1, 0
        while True:
            t += 10
            rows.append(status(t, n, who=dict(WHO, **{"class": cls}), affixes=["Dread"] if n % 5 == 0 else None))
            if n == 2 and bad:
                rows += [{"t": t, "e": "offer", "n": 1, "at": 1, "b": ["Bad", "Dull"]}, {"t": t, "e": "claim", "n": 2, "b": "Bad", "ok": True}]
            if 3 <= n <= 8:
                dull = "D%d" % rnd.randrange(20)
                rows += [{"t": t, "e": "offer", "n": n - 1, "at": n - 1, "b": [dull, "Dull"]}, {"t": t, "e": "claim", "n": n, "b": dull, "ok": True}]
            if weak_kind and n > 2 and rnd.random() < .25:
                weak, b = weak + 1, "Im%d" % rnd.randrange(30)
                rows += [{"t": t, "e": "offer", "n": n - 1, "at": n - 1, "b": [b, "Dull"]}, {"t": t, "e": "claim", "n": n, "b": b, "ok": True}]
            if n == 15:
                rows += [{"t": t, "e": "offer", "n": 14, "at": 14, "b": ["Late", "Dull"]}, {"t": t, "e": "claim", "n": 15, "b": "Late", "ok": True}]
            if rnd.random() < risk * (3 if bad and n > 1 else 1) * 1.3 ** weak:
                det = {"hits": [[-2.5, 4000, "fire", "a wyrm", "A wyrm breathes."]], "hp": [[-3, 70], [-1, 12]],
                       "tac": [[-4, "hold|tumble", "prone", -4]], "den": {"a wyrm": 2}, "aff": ["paralysis"]}
                rows += [dict({"t": t + 5, "e": "death", "n": n, "killer": "a wyrm", "lives": 1, "sec": 30}, **det),
                         rip(t + 6, n, done=False, deaths=1, minhp=0, spawn=["Wyrms!"]), {"t": t + 7, "e": "end", "n": n}]
                break
            rows.append(rip(t + 8, n))
            n += 1
    return rows


class Analysis(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.path = make_db(cls.tmp.name, many())
        cls.a = stats.analyse(cls.path)
        cls.adv = report.advice(cls.a)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_the_class_table_finds_the_better_class(self):
        c = {x["class"]: x for x in self.a["classes"]}
        self.assertGreater(c["Runewarden"]["lo"], c["Magi"]["hi"])
        self.assertIn("Runewarden goes deeper for you than Magi", [x["head"] for x in self.adv])

    def test_a_class_with_one_great_wade_is_pulled_back(self):
        rows = many(per=20) + [{"t": 10 ** 6, "e": "start"}] + [status(10 ** 6 + n, n, who=dict(WHO, **{"class": "Bard"})) for n in range(1, 90)]
        rows.append({"t": 10 ** 6 + 500, "e": "end", "n": 89})
        with tempfile.TemporaryDirectory() as d:
            c = {x["class"]: x for x in stats.analyse(make_db(d, rows))["classes"]}
        self.assertEqual(c["Bard"]["best"], 89)
        self.assertLess(c["Bard"]["fair"], 70)

    def test_a_boon_is_judged_by_the_risk_and_not_by_the_depth(self):
        b = {x["boon"]: x for x in self.a["boons"]}
        self.assertEqual(b["Bad"]["verdict"], "bad")
        self.assertGreater(b["Bad"]["rr"], 1.1)
        # Each wade that holds "Late" is a deep one. It does nothing, and the numbers must say so.
        self.assertIsNone(b["Late"]["verdict"], b["Late"])
        self.assertEqual((b["Bad"]["offered"], b["Bad"]["taken"]), (b["Bad"]["wades"], b["Bad"]["wades"]))

    def test_a_kind_of_boon_is_judged_as_a_group(self):
        self.assertEqual([k["verdict"] for k in self.a["boon_kinds"]], [None], "the resistance boons do nothing here")
        with tempfile.TemporaryDirectory() as d:
            a = stats.analyse(make_db(d, many(per=90, weak_kind=True)))
        k = next(k for k in a["boon_kinds"] if k["kind"] == "immunity to an affliction")
        self.assertEqual((k["verdict"], len(k["boons"])), ("bad", 30))
        self.assertTrue(1.1 < k["rr"] < 1.6, k["rr"])
        self.assertIn('Boons of the kind "immunity to an affliction" go with more wade ends', [x["head"] for x in report.advice(a)])
        line = report.insights(a, [], [], 1)["boons"]["Im7"]
        # Im7 is held in 15 wades: since 2026-12-08 an immunity says its own number from 3 wades on (the kind line is for fewer)
        self.assertRegex(line, r'^wade ends: \d+% (MORE|fewer) while held \(\d+ wades(, not sure)?\)$')

    def test_an_immunity_boon_has_its_own_wade_end_line(self):
        # the maintainer, 2026-12-08: "for each immunity, its own wade-end number, so we can check it after more wades"
        def boon(name, text, wades, rr, verdict=None):
            return {"boon": name, "text": text, "wades": wades, "rr": rr, "verdict": verdict, "offered": 5, "taken": 5}
        kind = {"kind": "immunity to an affliction", "boons": ["Few", "Unsure", "Sure"], "rr": 1.24, "z": 3.0, "recent": None, "verdict": "bad"}
        a = dict(self.a, boon_kinds=[kind], boons=[
            boon("Few", "You are immune to the impatience affliction.", 2, 0.9),
            boon("Unsure", "You are immune to the confusion affliction.", 5, 0.88),
            boon("Sure", "You are immune to the aeon affliction.", 7, 1.3, "bad"),
            boon("Plain", "Your dances are free.", 9, 0.7)])
        out = report.insights(a, [], [], 1)["boons"]
        self.assertEqual(out["Unsure"], "wade ends: 12% fewer while held (5 wades, not sure)")
        self.assertEqual(out["Sure"], "wade ends: 30% MORE while held (7 wades)")
        self.assertRegex(out["Few"], r'^wade ends: \d+% MORE per "immunity to an affliction" boon held', "under 3 wades: the kind line")
        self.assertNotIn("Plain", out, "a boon that is no immunity and has no verdict says nothing")

    def test_the_immunity_kind_means_an_affliction_immunity(self):
        pat = re.compile(dict(stats.KINDS)["immunity to an affliction"])
        for text in ("You are immune to the impatience affliction.", "Your sireni heritage grants you immunity to transfixion.",
                     "Your Tsol'aa heritage grants immunity to entanglement and webbing.",
                     "Your Tsol'aa heritage grants you immunity to the voyria affliction and 10% resistance to poison damage."):
            self.assertTrue(pat.search(text.lower()), text)
        for text in ("You are immune to your Elemental form's associated damage type (Fire Lords: fire), but take 30% increased damage.",
                     "Gain immunity to fire damage for 60 seconds at the start of each new ripple."):
            self.assertFalse(pat.search(text.lower()), text)

    def test_an_immunity_that_changes_nothing_says_about_the_same(self):
        a = dict(self.a, boon_kinds=[], boons=[{"boon": "Flat", "text": "You are immune to the aeon affliction.", "wades": 4, "rr": 1.004,
                                                "verdict": None, "offered": 5, "taken": 4}])
        self.assertEqual(report.insights(a, [], [], 1)["boons"]["Flat"], "wade ends: about the same while held (4 wades, not sure)")

    def test_the_killer_and_the_refused_escape(self):
        self.assertEqual((self.a["killers"][0]["killer"], self.a["killers"][0]["n"]), ("a wyrm", 120))
        heads = " | ".join(x["head"] for x in self.adv)
        self.assertIn("A wyrm killed you 120 times", heads)
        self.assertIn('The swarm code refused "tumble" before 120 of 120 deaths', heads)

    def test_the_insights_are_what_the_client_reads(self):
        out = report.insights(self.a, self.adv, ["use <red>fire\x07 more"], 1000)
        self.assertEqual(set(out), {"made", "head", "top", "boons", "bstat", "waves", "dmg", "off", "armour", "resources", "stat_pools", "boon_usage"},
                         "`off` always; armour is per class with recorded incoming hits")
        # the boon bands (014) read each boon's verdict and pick count as data: [verdict or "", wades held, offered, taken]
        self.assertEqual(out["bstat"]["Bad"][0], "bad")
        self.assertEqual(out["bstat"]["Dull"][0], "")
        self.assertGreater(out["bstat"]["Dull"][2], 100)
        self.assertEqual(out["off"], {})
        self.assertEqual(out["waves"], {"Wyrms!": "this wave killed you 120 times in 120 meetings"})
        self.assertRegex(out["boons"]["Bad"], r"^wade ends: \d+% MORE while held \(\d+ wades\)$")
        self.assertNotIn("Late", out["boons"])
        text = json.dumps(out)
        self.assertNotIn("<", text)
        self.assertTrue(all(len(x) <= 210 and x.isascii() and x.isprintable() for x in out["top"]), out["top"])
        self.assertTrue(out["top"][-1].startswith("review: use (red)fire"))

    def test_the_page_escapes_what_the_game_and_the_review_say(self):
        p = report.page(self.a, self.adv, {"text": "<script>x</script>", "t": 1}, 1000)
        self.assertNotIn("<script>x", p)
        self.assertIn("&lt;script&gt;x", p)
        self.assertIn("killed by a wyrm", p)
        self.assertEqual(p.count("<svg"), 3)
        self.assertNotRegex(p, r"(src|href)=|https?://")

    def test_a_few_wades_give_a_page(self):
        with tempfile.TemporaryDirectory() as d:
            a = stats.analyse(make_db(d, [status(1, 5), rip(9, 5), {"t": 10, "e": "end", "n": 5}, {"t": 20, "e": "start"}, status(21, 9)]))
            self.assertIn("Where wades end", report.page(a, report.advice(a), None, 1))

    def test_a_ripple_that_we_left_is_no_failure(self):
        rows = [{"t": 1, "e": "start"}, status(2, 4), rip(90, 4), status(92, 5), {"t": 99, "e": "end", "n": 5},
                {"t": 100, "e": "start"}, status(101, 4), rip(190, 4), {"t": 191, "e": "end", "n": 4},
                {"t": 200, "e": "start"}, status(201, 4), {"t": 210, "e": "death", "n": 4, "killer": "a cat"}, {"t": 211, "e": "end", "n": 4}]
        with tempfile.TemporaryDirectory() as d:
            a = stats.analyse(make_db(d, rows))
        self.assertEqual([(r["ripple"], r["faced"], r["ended"]) for r in a["risk"] if r["faced"]], [(4, 3, 1)])

    def test_the_parry_table(self):
        limb = {"parry": {"head": 2}, "aim": {"torso": 3, "left leg": 1}, "broke": {"left leg": 1}, "through": {"torso": 1}}
        rows = [status(1, 5), rip(9, 5, limb=limb), {"t": 10, "e": "claim", "n": 6, "at": 5, "b": stats.PARRY_BOON, "ok": True}, status(11, 6), rip(20, 6)]
        with tempfile.TemporaryDirectory() as d:
            a = stats.analyse(make_db(d, rows))
        self.assertEqual(a["parries"], [
            {"class": "Magi", "held": False, "ripples": 1, "hits": 10, "aim": 4, "parry": 2, "broke": 1, "through": 1},
            {"class": "Magi", "held": True, "ripples": 1, "hits": 10, "aim": 0, "parry": 0, "broke": 0, "through": 0}])
        self.assertIn("Parries and broken limbs", report.page(a, [], None, 1))
        self.assertNotIn(stats.PARRY_BOON, report.insights(a, [], [], 1)["boons"], "two ripples say nothing")
        a["parries"][0]["ripples"] = 30
        self.assertEqual(report.insights(a, [], [], 1)["boons"][stats.PARRY_BOON], "parried: 9% of hits (22 hits, 31 ripples)")

    def test_how_often_an_affliction_comes(self):
        rows = [status(1, 1), rip(9, 1, aff={"asthma": [9, 0, 50]})]                       # older client: no `hid`, so it says nothing about the others
        for n in range(2, 42):
            aff = {"clumsiness": [0, 0, 100]}                                              # a boon's own, all the time: it never "came"
            if n in (5, 35, 36):
                aff.update(confusion=[2, 0, 10], haemophilia=[0, 3, 0])
            if n > 30 and n % 2:
                aff["paralysis"] = [1, 1, 5]
            rows += [status(n * 100, n), rip(n * 100 + 50, n, aff=aff, hid=n == 36)]
        rows += [rip(5000, 41, aff={"paralysis": [4, 0, 1]}, hid=2)]                       # the same ripple after a restart
        rows += [status(6000, 42), rip(6050, 42, aff={"aeon": [1, 0, 1]}, hid=0, partial=True)]      # half a ripple says nothing about a share
        with tempfile.TemporaryDirectory() as d:
            path = make_db(d, rows)
            con = sqlite3.connect(path)
            con.executemany("insert into library(boon,rarity,category,description) values(?,?,?,?)", [("Hyperfixate", "common", "Utility", "You are immune to the confusion affliction."),
                                                                    ("Lithe", "", "", "You are immune to the paralysis affliction."), ("Alacritous", "", "", "You are immune to the aeon affliction.")])
            con.execute("delete from library where boon like 'Im%'")
            con.commit()
            con.close()
            a = stats.analyse(path)
        f = a["affs"]
        self.assertEqual((f["n"], f["deep"], f["hidden"], f["sec"]), (40, 11, 3, 4100))
        row = {x["aff"]: x for x in f["rows"]}
        self.assertNotIn("asthma", row)
        self.assertEqual(row["paralysis"], {"aff": "paralysis", "ripples": 6, "deep": 6, "landed": 10, "stopped": 6, "sec": 31, "boons": ["Lithe"],
                                            "share": 0.15, "rate": 6 / 11})
        self.assertEqual([(row[k]["ripples"], row[k]["landed"], row[k]["stopped"]) for k in ("confusion", "haemophilia", "clumsiness", "aeon")],
                         [(3, 6, 0), (3, 0, 9), (0, 0, 0), (0, 0, 0)])
        self.assertEqual(f["rows"][0]["aff"], "paralysis")
        out = report.insights(a, [], [], 1)
        self.assertEqual((out["affn"], out["affw"]), (40, 1))
        # [the long text (kept: the screen no longer prints it), the rate that scores, the share of ripples that the screen shows]
        self.assertEqual(out["affs"]["confusion"], ["came in 3 of 40 recorded ripples (8%), 6 times; past ripple 30 in 2 of 11", 0.182, 0.075])
        self.assertEqual(out["affs"]["aeon"], ["never came in 40 recorded ripples", 0, 0])
        self.assertNotIn("clumsiness", out["affs"], "nothing to say: it never came and no boon stops it")
        adv = next(x for x in report.advice(a) if x["head"].startswith("Immunities"))
        self.assertEqual(adv["head"], "Immunities that the tower makes useful: paralysis, confusion")
        self.assertIn("paralysis came in 6 (Lithe); confusion came in 3 (Hyperfixate). These never came: aeon.", adv["text"])
        self.assertIn("40 recorded ripples, 11 of them past ripple 30", report.page(a, [], None, 1))
        f["n"] = 9
        self.assertNotIn("affs", report.insights(a, [], [], 1), "nine ripples say nothing")

    def test_the_share_of_each_damage_type(self):
        rows = []
        for n in range(1, 41):
            hit = [["a rat", "physical blunt", 2, 4500, 3000]]                              # half a health bar (WHO: 9,000) in each ripple
            if n == 17:
                hit.append(["a firestorm elemental", "fire", 10, 18000, 1500])               # one spike of two bars
            if n > 30:
                hit += [["a horror", "psychic", 1, 900, 900], ["a horror", "unblockable", 1, 900, 900]]
            rows += [status(n * 100, n), rip(n * 100 + 50, n, hit=hit)]
        with tempfile.TemporaryDirectory() as d:
            a = stats.analyse(make_db(d, rows))
        t = {x["from"]: x for x in a["dmg_types"]}
        self.assertEqual([(x["from"], x["n"], x["w"]) for x in a["dmg_types"]], [(1, 40, 1), (11, 30, 1), (21, 20, 1), (31, 10, 1)])
        self.assertAlmostEqual(t[1]["bars"], 24)
        self.assertAlmostEqual(t[1]["share"]["Physical"], 20 / 24)
        self.assertAlmostEqual(t[1]["share"]["Fire"], 2 / 24, msg="the spike counts by its size")
        self.assertEqual((t[1]["share"]["Magical"], t[1]["share"]["Arcane"]), (0, 0))
        self.assertAlmostEqual(sum(t[31]["share"].values()), 6 / 7, msg="unblockable is in the total and in no type")
        self.assertEqual((t[1]["spike"]["Fire"], t[1]["spike"]["Physical"]), (1, 0))
        self.assertEqual((t[21]["share"]["Fire"], round(t[31]["share"]["Psychic"], 4)), (0, round(1 / 7, 4)))
        out = report.insights(a, [], [], 1)["dmg"]
        self.assertEqual([x["from"] for x in out], [1, 11, 21, 31])
        self.assertEqual((out[0]["share"]["Fire"], out[0]["w"]), (0.083, 1))
        self.assertEqual(out[0]["text"]["Fire"], "was 8% of the damage that we took from ripple 1 on (40 ripples), a whole health bar in 1 of them")
        self.assertEqual(out[3]["text"]["Fire"], "never hit us in 10 recorded ripples from ripple 31 on")
        a["dmg_types"] = [dict(a["dmg_types"][0], n=9)]
        self.assertNotIn("dmg", report.insights(a, [], [], 1), "nine ripples say nothing")
        two = [{"t": 1, "e": "start"}, status(2, 5), rip(9, 5), {"t": 10, "e": "end", "n": 5}, {"t": 20, "e": "start"}, status(21, 5), rip(29, 5)]
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual([(x["from"], x["n"], x["w"]) for x in stats.analyse(make_db(d, two))["dmg_types"]], [(1, 2, 2)], "two wades")

    def test_full_plate_against_the_armour_that_we_wear(self):
        # Forgeweaver: full plate (51% cutting and blunt) against the armour that we wear, with 10% less magic resistance.
        rows = []
        for n in range(1, 11):
            hit = [["a rat", "physical cutting", 2, 4500, 3000], ["a mage", "magical", 1, 900, 900], ["a wraith", "unblockable", 1, 900, 900]]
            rows += [status(n * 100, n), rip(n * 100 + 50, n, hit=hit)]
        with tempfile.TemporaryDirectory() as d:
            data = stats.load(make_db(d, rows))
        g, = stats.armour_swap(data)["Magi"]                             # 10 ripples: only the group "from ripple 1"; no death
        self.assertEqual((g["from"], g["n"], g["measured"]), (1, 10, False))
        self.assertAlmostEqual(g["bars"], 0.7)                           # 6,300 of 9,000 health in each ripple
        self.assertAlmostEqual(g["physical"], 0.7142857)
        by = {(r["shield"], r["now"]["physical cutting"]): r["change"] for r in g["rows"]}
        self.assertEqual(sorted(k[1] for k in by if k[0] == "kept"), [0.0, 0.1, 0.2, 0.3, 0.4, 0.51])
        self.assertAlmostEqual(by["kept", 0.0], -0.35, msg="cloth at 0%: 51% of the cutting goes, magic +10%; the shield is on both sides")
        self.assertAlmostEqual(by["kept", 0.51], 0.0142857, msg="the same physical resistance: only the magic loss is left")
        self.assertNotIn("added", {k[0] for k in by}, "our Magi already wields the shield")
        g, = stats.armour_swap(data, now={"physical cutting": 0.2, "physical blunt": 0.2})["Magi"]
        self.assertTrue(g["measured"])
        self.assertEqual([r["shield"] for r in g["rows"]], ["kept"])
        self.assertAlmostEqual(g["rows"][0]["change"], -0.2625, msg="what came through at 20% is scaled")
        self.assertAlmostEqual(g["rows"][0]["bars"], -0.18375)
        self.assertIn("Full plate", report.armour_section({"armour": stats.armour_swap(data)}))
        self.assertIn("UNVERIFIED", report.armour_section({"armour": stats.armour_swap(data)}))

    def test_full_plate_uses_each_class_hits_armour_and_shield(self):
        # Synthetic shares from the task's wade 203 figures, not a new WP capture.
        data = {"wades": [{"id": 1, "class": "Magi", "maxhp": 9000},
                          {"id": 2, "class": "Serpent", "maxhp": 16126}], "deaths": [],
                "hits": [{"wade": 1, "ripple": 1, "kind": "fire", "total": 9000}] +
                        [{"wade": 2, "ripple": n, "kind": kind, "total": amount}
                         for n in range(1, 18) for kind, amount in
                         (("physical cutting", 3820), ("physical blunt", 2460), ("magical", 520), ("fire", 3200))]}
        self.assertEqual(stats.ARMOUR_NOW, {"Magi": None, "Serpent": {"physical cutting": 0.28, "physical blunt": 0.25}})
        real = stats.armour_swap(data)["Serpent"][0]                   # the WP ARMOUR of 2026-12-10: one measured row
        self.assertTrue(real["measured"])
        self.assertEqual([r["now"] for r in real["rows"]], [{"physical cutting": 0.28, "physical blunt": 0.25}])
        self.assertAlmostEqual(real["rows"][0]["change"], .382 * (.49 / .72 - 1) + .246 * (.49 / .75 - 1) + .052 * .1)
        with mock.patch.dict(stats.ARMOUR_NOW, {"Serpent": None}):     # the scenarios of a class with no capture
            armour = stats.armour_swap(data)
        m, s = armour["Magi"][0], armour["Serpent"][0]
        self.assertEqual((m["armour"], s["armour"], m["n"], s["n"]), ("cloth", "scale mail", 1, 17))
        self.assertEqual({r["shield"] for r in s["rows"]}, {"none"})
        self.assertEqual(m["physical"], 0)
        self.assertAlmostEqual(s["physical"], .628)
        at20 = next(r for r in s["rows"] if r["now"]["physical cutting"] == .2)
        self.assertAlmostEqual(at20["change"], .628 * (.49 / .8 - 1) + .052 * .1)
        self.assertFalse(s["measured"])
        html = report.armour_section({"armour": armour})
        for phrase in ("Magi", "Serpent", "cloth", "scale mail", "INFERRED", "NOT CAPTURED"):
            self.assertIn(phrase, html)
        exported = report.hits_export({"armour": armour})["armour"]
        self.assertEqual(exported["Serpent"][0]["n"], 17)
        self.assertAlmostEqual(exported["Serpent"][0]["rows"][2]["change"], at20["change"])
        with mock.patch.dict(stats.ARMOUR_NOW, {"Serpent": {"physical cutting": .2, "physical blunt": .2}}):
            captured = stats.armour_swap(data)
        self.assertTrue(captured["Serpent"][0]["measured"])
        self.assertFalse(captured["Magi"][0]["measured"])

    def test_the_afflictions_that_a_boon_stops(self):
        for text, want in (
                ("You are immune to masochism, hallucinations, and paranoia, and you always walk with a zealous warding against the Outer Cold.",
                 ["masochism", "hallucinations", "paranoia"]),
                ("You are immune to the justice and guilt afflictions.", ["justice", "guilt"]),
                ("You are immune to burning, but suffer permanent shivering.", ["burning"]),
                ("You are immune to the blackout affliction by the clarity of the Lightbringer.", ["blackout"]),
                ("Your mhun heritage renders you immune to the effects of nausea.", ["nausea"]),
                ("While protected by a curseward, you are immune to mental afflictions.", []),
                ("Your dwarven heritage renders you immune to mental afflictions but at the expense of all your intelligence.", []),
                ("Gain 25% resistance to fire damage.", []), (None, [])):
            self.assertEqual(stats.stops(text), want, text)

    def test_a_refusal_that_lasted_until_the_death_counts(self):
        rows = many(per=8)
        for r in rows:
            if r["e"] == "death":
                r["tac"] = [[-25, "hold|tumble", "prone", -1]]
        with tempfile.TemporaryDirectory() as d:
            adv = report.advice(stats.analyse(make_db(d, rows)))
        self.assertIn('The swarm code refused "tumble"', " | ".join(x["head"] for x in adv))

    def test_the_boon_bands_trial(self):
        # 40 trial wades, on and off in turn: the on arm dies in ripple 2; the off arm quits (WADE LEAVE) IN ripple 10, which it
        # never beat (last_end None). Each screen's two RECOMMENDs differ: on picks B against its A, off picks its own B.
        b = TrialRows()
        for i in range(40):
            on = i % 2 == 0
            b.wade(on, 2 if on else 10, on, [("A", "B", "trial", ["B"])])
        with tempfile.TemporaryDirectory() as tmp:
            a = stats.analyse(make_db(tmp, b.rows))
            page = report.page(a, report.advice(a), None, 1000)
        tr = a["band_trial"]
        self.assertEqual((tr["n"], tr["on"]["wades"], tr["off"]["wades"]), (40, 20, 20))
        self.assertEqual((tr["on"]["ends"], tr["on"]["ripples"]), (20, 40))
        self.assertEqual((tr["off"]["quits"], tr["off"]["ends"], tr["off"]["ripples"]), (20, 20, 200),
                         "a WADE LEAVE is an end, and the ripple that we quit in was faced")
        self.assertAlmostEqual(tr["on"]["per100"], 50.0)
        self.assertAlmostEqual(tr["off"]["per100"], 10.0)
        self.assertEqual((tr["on"]["override"], tr["off"]["override"]), (1.0, 0.0), "on picked B against A; off picked its own B")
        self.assertGreater(tr["per100_ci"][0], 0)
        self.assertEqual((tr["look"], tr["stop"]), (40, True))
        self.assertIn("Boon bands trial", page)
        self.assertIn("later draws go off", page)

        # A quit in ripple 1 is one end in one ripple; a second pick that follows the RECOMMEND is no override; a screen with no
        # clean band pick (all Dead) or judged under a setting (`mnem bands` mid-wade) is no override screen at all.
        b = TrialRows()
        b.wade(True, 1, False, [("A", "B", "trial", ["B", "A"]), (None, "B", "trial", ["B"]), ("A", "B", "setting", ["B"]), ("A", None, "trial", ["B"])])
        b.wade(False, 3, True, [("A", "B", "trial", ["A"])])
        with tempfile.TemporaryDirectory() as tmp:
            tr = stats.analyse(make_db(tmp, b.rows))["band_trial"]
        self.assertEqual((tr["on"]["ripples"], tr["on"]["ends"]), (1, 1))
        self.assertEqual((tr["on"]["diff_screens"], tr["on"]["override"]), (1, 0.0))
        self.assertEqual((tr["off"]["diff_screens"], tr["off"]["override"]), (1, 1.0))

    def trial_of(self, b):
        with tempfile.TemporaryDirectory() as tmp:
            a = stats.analyse(make_db(tmp, b.rows))
            return a["band_trial"], report.page(a, report.advice(a), None, 1000)

    def test_the_trial_looks_at_the_first_40_wades_only(self):
        # Review of v4.7.644: the look used ALL wades, so each run of the 15-minute task peeked again at a growing sample (a stop at
        # 55 could vanish at 56). The plan's look at 40 is the FIRST 40 wades. Here the first 40 are alike (both arms quit in ripple
        # 10: 10 ends per 100 ripples), and the 15 that come after make the on arm die in ripple 2: all 55 would stop the trial.
        b = TrialRows()
        for i in range(40):
            b.wade(i % 2 == 0, 10, False, SAME)
        for i in range(15):
            on = i % 2 == 0
            b.wade(on, 2 if on else 10, on, SAME)
        tr, page = self.trial_of(b)
        self.assertEqual(tr["n"], 55)
        self.assertGreater(tr["per100_ci"][0], 0, "the running interval of all 55 wades is above 0 (it is shown, it does not decide)")
        self.assertEqual((tr["look"], tr["stop"]), (40, False))
        self.assertIn("no interval wholly above 0: the trial goes on.", page)
        # The same 55 wades handed in another order of the file: the order is the wades' start, not the file's.
        rows = b.rows
        starts = [i for i, r in enumerate(rows) if r.get("e") == "start"]
        blocks = [rows[s:e] for s, e in zip(starts, starts[1:] + [len(rows)])]
        again = TrialRows()
        again.rows = [r for blk in reversed(blocks) for r in blk]
        tr2, _ = self.trial_of(again)
        self.assertEqual((tr2["look"], tr2["stop"]), (40, False))

    def test_every_look_that_the_count_has_reached_is_evaluated(self):
        # Review of e183acac: the look was the LARGEST reached, so a stop at 40 vanished when the 80th wade came. Every look has its own
        # first-N sample; `stop` is true if any reached look stops, and `stop_look` says which.
        # (1) The first 40 stop the trial (on dies in ripple 2, off quits in ripple 10); 40 more wades make the on arm far better:
        # the 80-sample has no interval above 0, the 40-look still stands.
        b = TrialRows()
        for i in range(40):
            on = i % 2 == 0
            b.wade(on, 2 if on else 10, on, SAME)
        for i in range(40):
            on = i % 2 == 0
            b.wade(on, 50 if on else 10, False, SAME)
        tr, page = self.trial_of(b)
        self.assertEqual(tr["n"], 80)
        self.assertEqual((tr["look"], tr["stop"], tr["stop_look"]), (80, True, 40))
        self.assertEqual([(x["look"], x["stop"]) for x in tr["looks"]], [(40, True), (80, False)])
        self.assertIn("Look at 40 wades: an interval is wholly above 0", page)
        # (2) The first 40 are alike; the next 40 make the on arm die: only the 80-look stops.
        b = TrialRows()
        for i in range(40):
            b.wade(i % 2 == 0, 10, False, SAME)
        for i in range(40):
            on = i % 2 == 0
            b.wade(on, 2 if on else 10, on, SAME)
        tr, page = self.trial_of(b)
        self.assertEqual((tr["n"], tr["look"], tr["stop"], tr["stop_look"]), (80, 80, True, 80))
        self.assertEqual([(x["look"], x["stop"]) for x in tr["looks"]], [(40, False), (80, True)])
        self.assertIn("Look at 80 wades: an interval is wholly above 0", page)
        # (3) No look stops: stop_look is None.
        b = TrialRows()
        for i in range(40):
            b.wade(i % 2 == 0, 10, False, SAME)
        tr, _ = self.trial_of(b)
        self.assertEqual((tr["look"], tr["stop"], tr["stop_look"]), (40, False, None))

    def test_the_trial_guards(self):
        # Each guard of band_trial has a case that fails without it (the maintainer removes each guard once to see it).
        # A screen whose two tops are the same is no override screen, whoever's pick it was.
        b = TrialRows()
        b.wade(True, 5, False, [("A", "A", "trial", ["B"])])
        tr, _ = self.trial_of(b)
        self.assertEqual((tr["on"]["diff_screens"], tr["on"]["override"]), (0, None))
        # A screen that nobody claimed on is no override screen (and needs no claim row to be read).
        b = TrialRows()
        b.wade(True, 5, False, [("A", "B", "trial", [])])
        tr, _ = self.trial_of(b)
        self.assertEqual((tr["on"]["diff_screens"], tr["on"]["override"]), (0, None))
        # One arm only: no difference, no interval, and its own numbers are None.
        b = TrialRows()
        b.wade(True, 5, True, [("A", "B", "trial", ["B"])])
        tr, _ = self.trial_of(b)
        self.assertEqual((tr["off"]["wades"], tr["off"]["per100"], tr["off"]["override"]), (0, None, None))
        self.assertEqual((tr["per100_diff"], tr["per100_ci"], tr["override_diff"], tr["override_ci"]), (None, None, None, None))
        # Below 40 wades there is no look; 40 wades with 10 on one side are no look either (TRIAL_SIDE is 15).
        b = TrialRows()
        for i in range(39):
            b.wade(i % 2 == 0, 2 if i % 2 == 0 else 10, i % 2 == 0, SAME)
        tr, page = self.trial_of(b)
        self.assertEqual((tr["n"], tr["look"], tr["stop"]), (39, 0, False))
        self.assertIn("No look yet", page)
        b = TrialRows()
        for i in range(40):
            on = i < 30
            b.wade(on, 2 if on else 10, on, SAME)
        tr, _ = self.trial_of(b)
        self.assertEqual((tr["on"]["wades"], tr["off"]["wades"], tr["look"], tr["stop"]), (30, 10, 0, False))
        # A look where nothing differs: the trial goes on (stop False, with its text).
        b = TrialRows()
        for i in range(40):
            b.wade(i % 2 == 0, 10, False, SAME)
        tr, page = self.trial_of(b)
        self.assertEqual((tr["look"], tr["stop"]), (40, False))
        self.assertIn("Look at 40 wades: no interval wholly above 0: the trial goes on.", page)

    def test_an_empty_database_gives_a_page(self):
        with tempfile.TemporaryDirectory() as d:
            a = stats.analyse(make_db(d, []))
            adv = report.advice(a)
            self.assertEqual(adv, [], "a number of deaths that is too small is no advice: each one has its own explanation")
            self.assertIn("No death recorded yet", report.page(a, adv, None, 1))
            self.assertEqual(report.insights(a, adv, [], 1)["top"], [])


class Timer(unittest.TestCase):
    DAY = 86400

    def a(self, n, reason="died"):
        return {"data": {"wades": [{"source": "log", "end_reason": reason}] * n + [{"source": "history", "end_reason": None}] * 50}}

    def test_when_a_review_is_due(self):
        now = 100 * self.DAY
        due = lambda state, a: report.review_due(state, a, now)[0]
        self.assertTrue(due({}, self.a(3)))
        self.assertFalse(due({}, self.a(2)), "too few new wades")
        self.assertFalse(due({}, self.a(9, "open")), "an open wade is not finished")
        self.assertFalse(due({"reviews": False}, self.a(9)))
        self.assertFalse(due({"review_at": now - self.DAY}, self.a(9)), "one day after the last")
        self.assertTrue(due({"review_at": now - 2 * self.DAY + 600}, self.a(9)), "the daily task can start some minutes early")
        self.assertFalse(due({"review_wades": 7}, self.a(9)))

    def run_auto(self, folder, answer):
        """One `auto` run on a folder with a journal, with a made-up claude."""
        prof, out = os.path.join(folder, "prof"), os.path.join(folder, "out")
        if not os.path.isdir(prof):
            os.makedirs(os.path.join(prof, "wades"))
            with open(os.path.join(prof, "wades", "a.jsonl"), "w") as f:
                f.write("\n".join(json.dumps(r) for r in many(per=3)) + "\n{\"t\": 5, \"e\": \"ri")
        calls = []

        def claude(cmd, **kw):
            calls.append((cmd, kw))
            return mock.Mock(returncode=0, stdout=answer, stderr="")
        if os.path.isdir(out):                          # the next day
            report.state_set(out, report_at=report.state_load(out)["report_at"] - 86400)
        with mock.patch.object(death.shutil, "which", return_value="claude"), mock.patch.object(death.subprocess, "run", claude):
            code = report.main(["auto", "--offline", "--profile", prof, "--out", out])
        with open(os.path.join(prof, "wades", "insights.json"), encoding="ascii") as f:
            ins = json.load(f)
        with open(os.path.join(out, "auto.log"), encoding="utf-8") as f:
            return code, calls, ins, f.read()

    def test_the_review_reaches_the_game_and_can_only_read(self):
        with tempfile.TemporaryDirectory() as d:
            code, calls, ins, log = self.run_auto(d, "1. FINDINGS\nnothing\n\nTOP: shield on wyrms\n- TOP: sip\n")
            self.assertEqual((code, len(calls)), (0, 1), log)
            self.assertIn("6 wades, ", log)
            self.assertIn("1 unreadable rows", log, "a row that a crash cut does not stop the rest")
            self.assertEqual(ins["top"][-2:], ["review: shield on wyrms", "review: sip"])
            cmd, kw = calls[0]
            self.assertEqual(cmd[cmd.index("--tools") + 1], "Read,Grep,Glob")
            self.assertIn("--restricted", cmd)
            self.assertIn("--strict-mcp-config", cmd)
            self.assertIn('"killer": "a wyrm"', kw["input"])
            # The next day: the report runs, the review does not, and its advice stays.
            code, calls, ins, log = self.run_auto(d, "unused")
            self.assertEqual((code, calls), (0, []))
            self.assertIn("review: shield on wyrms", ins["top"])

    def test_a_failed_review_is_said_and_the_report_is_still_written(self):
        with tempfile.TemporaryDirectory() as d:
            code, calls, ins, log = self.run_auto(d, "Error: not logged in")
            self.assertEqual((code, len(calls)), (0, 1))
            self.assertIn("review FAILED: no TOP line in the answer: Error: not logged in", log)
            self.assertFalse([x for x in ins["top"] if x.startswith("review")])
            self.assertFalse(os.path.exists(os.path.join(d, "out", "review.md")))
            self.assertEqual(self.run_auto(d, "x")[1], [], "no second try the next day")

    def test_new_rows_give_new_counts_before_the_next_report(self):
        with tempfile.TemporaryDirectory() as d:
            _, _, first, log = self.run_auto(d, "TOP: x")
            prof, out = os.path.join(d, "prof"), os.path.join(d, "out")
            src = os.path.join(prof, "wades", "a.jsonl")

            def tick():
                with mock.patch.object(death.subprocess, "run", side_effect=AssertionError("no Claude for new counts")):
                    self.assertEqual(report.main(["auto", "--offline", "--profile", prof, "--out", out]), 0)
                with open(os.path.join(prof, "wades", "insights.json"), encoding="ascii") as f:
                    return json.load(f)
            at = report.state_load(out)["report_at"]
            os.utime(src, (at - 5, at - 5))
            with mock.patch.object(report, "run", side_effect=AssertionError("nothing is new")):
                self.assertEqual(tick(), first)
            with open(src, "a") as f:
                f.write("\n" + "\n".join(json.dumps(r) for r in [{"t": 10 ** 6, "e": "start"}] + [
                    x for n in range(1, 13) for x in (status(10 ** 6 + n * 9, n), rip(10 ** 6 + n * 9 + 5, n, aff={"aeon": [1, 0, 2]}, hid=0))]) + "\n")
            os.utime(src, (at + 5, at + 5))
            now = tick()
            self.assertEqual((now["affn"], now["affs"]["aeon"][1], now["made"]), (12, 1.0, first["made"]), "the advice is not said again")
            state = report.state_load(out)
            self.assertEqual((state["report_at"], state["fresh_at"] > at), (at, True), "the daily report stays due")
            with open(os.path.join(out, "auto.log"), encoding="utf-8") as f:
                self.assertEqual(f.read(), log, "the log is for reports, deaths and faults")
            os.utime(src, (time.time() + 99,) * 2)
            with mock.patch.object(report, "run", side_effect=ValueError("a fault")):
                self.assertEqual(report.main(["auto", "--offline", "--profile", prof, "--out", out]), 1)
            with open(os.path.join(out, "auto.log"), encoding="utf-8") as f:
                self.assertIn("ValueError: a fault", f.read())

    def test_the_source_files_are_never_opened_for_writing(self):
        with tempfile.TemporaryDirectory() as d:
            self.run_auto(d, "TOP: x")
            src = os.path.join(d, "prof", "wades", "a.jsonl")
            with open(src, "rb") as f:
                before = f.read()
            self.run_auto(d, "TOP: x")
            with open(src, "rb") as f:
                self.assertEqual(f.read(), before)


SAY = "WHAT HAPPENED\nWe did not shield.\n\nVERDICT: "
YES = {"cause": "no shield at 30% health", "kind": "code", "fix": True, "title": "Shield first", "change": "a.lua, f: shield first.", "rule": "",
       "same_as": "", "improve": [{"who": "system", "what": "Shield at 30%", "proof": "10:21:15"}, {"who": "player", "what": "sip", "proof": "10:21:16"}]}
CODE, TEST = "src_new/scripts/a.lua", "src_new/tests/test_a.lua"


class Death(unittest.TestCase):
    """A real git repository with a remote; the two test tools are small stand-ins, and `claude` is a list of answers."""

    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        d = self.dir.name
        self.main, self.prof, self.out = (os.path.join(d, x) for x in ("main", "prof", "out"))
        for f, text in ((CODE, "old"), ("tools/run_lua_tests.py", "import sys\nt, c = open(sys.argv[1]).read(), open('%s').read()\n"
                                        "print('Failed: the shield')\nsys.exit(0 if 'FIXED' in c or 'vacuous' in t else 1)" % CODE),
                        ("tools/ci_local.py", "import subprocess, sys\nc = open('%s').read()\n"
                         "dirty = subprocess.run(['git', 'status', '--porcelain'], capture_output=True, text=True).stdout\n"
                         "print('NOT YET ' + dirty if dirty else 'wrap gate' if 'WIDE' in c else 'Ready to push: YES')" % CODE)):
            self.put(os.path.join(self.main, f), text)
        g = lambda *a, cwd=self.main: subprocess.run(["git"] + list(a), cwd=cwd, check=True, capture_output=True, text=True)
        g("init", "-q", "-b", "main")
        for k, v in (("user.name", "t"), ("user.email", "t@t"), ("commit.gpgsign", "false"), ("core.autocrlf", "false")):
            g("config", k, v)
        g("add", "."), g("commit", "-q", "-m", "one")
        g("init", "-q", "--bare", "-b", "main", os.path.join(d, "origin.git"))
        g("remote", "add", "origin", os.path.join(d, "origin.git")), g("push", "-q", "origin", "main")
        self.git = g
        self.log("2026-12-03_102117")
        p = mock.patch.object(death, "ROOT", self.main)
        p.start(), self.addCleanup(p.stop)

    def put(self, path, text):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)

    def test_each_kind_of_death_log_keeps_its_newest(self):
        keep = death.KEEP_LOGS
        death.KEEP_LOGS = 2
        try:
            for name in ("2026-12-01_000000", "2026-12-02_000000", "2026-12-03_000000",
                         "out_2026-11-01_000000", "out_2026-11-02_000000", "out_2026-11-03_000000"):
                self.log(name)
            death.prune(self.prof)
        finally:
            death.KEEP_LOGS = keep
        left = sorted(os.listdir(os.path.join(self.prof, "wades", "deaths")))
        self.assertEqual(left, ["2026-12-03_000000.txt", "2026-12-03_102117.txt", "out_2026-11-02_000000.txt", "out_2026-11-03_000000.txt"],
                         "the newest tower logs and the newest logs outside the tower stay; neither kind pushes out the other")

    def log(self, name, age=1000):
        path = os.path.join(self.prof, "wades", "deaths", name + ".txt")
        self.put(path, "# ripple 41, slain by a nascent vampire, Magi, v9\n10:21:07.257 GO!\n10:21:17.200 You have been slain by a nascent vampire.\n")
        os.utime(path, (time.time() - age,) * 2)

    def run_it(self, answers, force=False):
        """One look of the timer. An answer is a text, or a function that edits the worktree and gives a text."""
        calls = []
        rows = [status(1, 41), dict(t=5, e="death", n=41, killer="a nascent vampire", log="deaths/2026-12-03_102117.txt"), status(6, 41)]
        with tempfile.TemporaryDirectory() as d:
            data = stats.analyse(make_db(d, rows))["data"]

        def ask(prompt, cwd, dirs=(), edit=False, budget=None):
            calls.append((prompt, cwd, edit))
            a = answers[len(calls) - 1]
            if isinstance(a, Exception):
                raise a
            return a(cwd) if callable(a) else a
        said = io.StringIO()
        with mock.patch.object(death, "ask", ask), contextlib.redirect_stdout(said):
            death.explain_new(self.prof, self.out_dir(), data, time.time(), force)
            death.fix_next(self.prof, self.out, force)
        return calls, (death.state_load(self.out).get("deaths") or {}).get("2026-12-03_102117"), said.getvalue()

    def out_dir(self):
        os.makedirs(self.out, exist_ok=True)
        return self.out

    def edit(self, code=None, test=None, also=None, text="Shield first. test_a proves it."):
        def go(cwd):
            self.assertTrue(os.path.exists(os.path.join(cwd, death.LOG_NAME)), "the log is there to read")
            for f, t in ((CODE, code), (TEST, test)) + tuple(also or ()):
                if t is not None:
                    self.put(os.path.join(cwd, f), t)
            return text
        return go

    def no_tree(self):
        self.assertEqual([x for x in os.listdir(self.dir.name) if x.startswith("lv-")], [], "the worktree is gone")
        self.assertEqual(self.git("rev-parse", "main").stdout, self.git("rev-parse", "origin/main").stdout, "main did not move")

    def test_a_death_becomes_a_cause_and_a_tested_commit_on_a_local_branch(self):
        calls, row, said = self.run_it([SAY + json.dumps(YES), self.edit("FIXED", "real test")])
        self.assertEqual((row["fix"], row["branch"], row["cause"]), ("ready", "death/2026-12-03_102117", "no shield at 30% health"), said)
        self.assertEqual([c[2] for c in calls], [False, True], "the first call can only read")
        self.assertEqual(calls[0][1], self.main)
        self.assertIn("slain by a nascent vampire", calls[0][0])
        self.assertIn('"ripple": 41', calls[0][0])
        self.assertNotIn("not_recorded", calls[0][0])
        self.assertEqual(self.git("show", "--name-only", "--format=%s", row["branch"]).stdout.split(),
                         ["wade:", "Shield", "first", CODE, TEST])
        self.assertIn("Not reviewed by a person", self.git("log", "-1", "--format=%B", row["branch"]).stdout)
        self.assertEqual(self.git("ls-remote", "--heads", "origin").stdout.count("refs/"), 1, "nothing is pushed")
        self.no_tree()
        with open(os.path.join(self.out, "deaths", "2026-12-03_102117.md")) as f:
            self.assertEqual(f.read(), "WHAT HAPPENED\nWe did not shield.\n")
        death.settle(self.out)                                       # the branch is there: still ready
        n = death.news(death.state_load(self.out))
        self.assertEqual(n["lines"], ["your death at ripple 41 (a nascent vampire): no shield at 30% health", "to improve (our code): Shield at 30%",
                                      "to improve (you): sip", "a tested fix is ready: Shield first", 'to ship: tell Claude "release the wade fixes".'])
        self.git("branch", "-D", row["branch"])                      # released, or thrown away
        self.assertEqual(len(death.news(death.state_load(self.out))["lines"]), 3)
        death.settle(self.out)
        self.assertEqual(death.state_load(self.out)["deaths"]["2026-12-03_102117"]["fix"], "done", "a later death must not wait for it")
        self.assertEqual(self.run_it([])[0], [], "a death is explained once")

    def test_what_fails_goes_back_with_the_reason(self):
        calls, row, said = self.run_it([SAY + json.dumps(YES), self.edit("FIXED", None), self.edit("FIXED", "vacuous"), self.edit("FIXED WIDE", "real")])
        self.assertIn("There is no test", calls[2][0])
        self.assertIn("also pass WITHOUT your change", calls[3][0])
        self.assertEqual((row["fix"], len(calls)), ("failed", 4), "three rounds, then a person")
        self.assertIn("ci_local.py fails", row["why"])
        with open(os.path.join(self.out, "deaths", "2026-12-03_102117.failed.diff")) as f:
            self.assertIn("+FIXED WIDE", f.read())
        self.assertEqual(death.branches(), [])
        self.no_tree()

    def test_a_round_can_correct_the_last_one(self):
        _, row, said = self.run_it([SAY + json.dumps(YES), self.edit("still old", "real"), self.edit("FIXED WIDE", None), self.edit("FIXED", None)])
        self.assertEqual(row["fix"], "ready", said)
        self.assertEqual(self.git("show", row["branch"] + ":" + CODE).stdout, "FIXED")
        self.assertEqual(self.git("rev-list", "--count", "origin/main.." + row["branch"]).stdout.strip(), "1")

    def test_a_change_outside_the_package_or_a_call_out_of_the_client_is_refused_at_once(self):
        for also, code, why in (([("tools/ci_local.py", "x")], "FIXED", "must not touch: tools/ci_local.py"),
                                ([(".githooks/pre-push", "x")], "FIXED", "must not touch"), ([("CLAUDE.md", "x")], "FIXED", "must not touch"),
                                ([("kb/raw/a.md", "x")], "FIXED", "must not touch"), ([("src_new/../x.lua", "x")], "FIXED", "must not touch"),
                                (None, "FIXED os.execute('x')", "reaches outside"), (None, "FIXED\nio . popen('x')", "reaches outside")):
            calls, row, _ = self.run_it([SAY + json.dumps(YES), self.edit(code, "real", also)])
            self.assertEqual((row["fix"], len(calls)), ("failed", 2), (also, code))
            self.assertIn(why, row["why"])
            self.no_tree()
            os.remove(os.path.join(self.out, "state.json"))

    def test_no_fix_when_the_verdict_or_the_second_look_says_so(self):
        for change, why in (({"rule": "one ground retreat"}, "your rule: one ground retreat"), ({"fix": False}, ""), ({"change": ""}, ""),
                            ({"same_as": "2026-12-02_1"}, ""), ({"fix": "true"}, "")):
            calls, row, _ = self.run_it([SAY + json.dumps(dict(YES, **change))])
            self.assertEqual((row["fix"], len(calls)), ("none", 1), change)
            self.assertIn(why, row["why"])
            os.remove(os.path.join(self.out, "state.json"))
        _, row, _ = self.run_it([SAY + json.dumps(YES), "I read it.\nNO FIX: the code does this already"])
        self.assertEqual((row["fix"], row["why"]), ("none", "the code does this already"))
        self.assertEqual(death.branches(), [])

    def test_an_answer_that_is_none_is_asked_again_later_and_not_for_ever(self):
        name, why = "2026-12-03_102117", lambda: death.every(self.prof, death.state_load(self.out), time.time())["2026-12-03_102117"]["why"]
        self.out_dir()
        self.assertIn("less than 15 minutes", why())
        for n in range(1, death.EXPLAIN_TRIES + 1):
            _, row, said = self.run_it([RuntimeError("usage limit")] if n % 2 else ["no verdict here"])
            self.assertEqual((row["cause"], row["tries"]), ("", n), said)
            self.assertIsNone(death.news(death.state_load(self.out)))
            self.assertIn("no answer" if n == death.EXPLAIN_TRIES else "tried again later", why())
            hours = 2 ** (n - 1)                                      # 1, 2, 4, 8, 16: a usage limit can last for a day
            death.keep(self.out, name, dict(row, at=row["at"] - 3600 * hours + 100))
            self.assertEqual(self.run_it([])[0], [], "not before %d hours" % hours)
            death.keep(self.out, name, dict(row, at=row["at"] - 3600 * hours - 100))
        self.assertEqual(self.run_it([])[0], [])
        self.assertEqual(len(self.run_it([SAY + json.dumps(dict(YES, fix=False))], force=True)[0]), 1, "a person can ask once more")
        self.assertEqual(self.run_it([], force=True)[0], [], "an explained death is not explained again")
        os.remove(os.path.join(self.out, "state.json"))
        _, row, _ = self.run_it([SAY + json.dumps(YES), RuntimeError("usage limit")])
        self.assertEqual((row["fix"], row["tries"]), ("wanted", 1))
        self.no_tree()

    def test_every_death_is_explained_however_many_there_are(self):
        more = ["2026-12-03_1%05d" % n for n in range(8)]
        for name in more:
            self.log(name)
        calls, _, said = self.run_it([SAY + json.dumps(dict(YES, fix=False))] * 9)
        rows = death.state_load(self.out)["deaths"]
        self.assertEqual((len(calls), sorted(rows)), (9, sorted(more + ["2026-12-03_102117"])), said)
        self.assertTrue(all(r["cause"] for r in rows.values()))
        self.log("2026-12-03_190000")
        self.assertTrue(death.due(self.prof, death.state_load(self.out), time.time()), "the tenth of the day is due too")

    def test_each_death_must_say_how_we_improve(self):
        for bad in ([], None, "sip", [{"who": "system", "what": "", "proof": "x"}], [{"who": "system", "what": "Shield"}], [{"who": "luck", "what": "a", "proof": "b"}]):
            self.assertIsNone(death.verdict(SAY + json.dumps(dict(YES, improve=bad))), bad)
        got = death.verdict(SAY + json.dumps(dict(YES, kind="chance", improve=["x"] + [{"who": "boon", "what": str(n), "proof": "p"} for n in range(5)])))
        self.assertEqual([i["what"] for i in got["improve"]], ["0", "1", "2"])
        # a wave that was too strong can still have a change of the code: it is made
        _, row, said = self.run_it([SAY + json.dumps(dict(YES, kind="chance")), self.edit("FIXED", "real test")])
        self.assertEqual(row["fix"], "ready", said)

    def test_the_analysis_knows_the_way_to_the_fight(self):
        rows = []
        for w, (cls, end) in enumerate((("Magi", "died"), ("Magi", "left"), ("Bard", "died"))):
            t = w * 1000
            rows += [{"t": t, "e": "start"}, dict(status(t + 1, 2), cls=cls), rip(t + 50, 2, cls=cls),
                     dict(t=t + 60, e="offer", n=3, at=2, b=["Good", "Bad"]), dict(t=t + 70, e="claim", n=3, at=2, b="Bad", ok=True), status(t + 80, 3)]
            rows += [dict(t=t + 99, e="death", n=3, killer="a cat", lives=1, log="deaths/N%d.txt" % w)] if end == "died" else []
            rows += [rip(t + 100, 3, cls=cls, done=end == "left", hit=[["cat", "fire", 4, 900, 400]]), {"t": t + 110, "e": "end", "n": 3}]
        with tempfile.TemporaryDirectory() as d:
            data = stats.analyse(make_db(d, rows))["data"]
        dead = data["deaths"][-1]
        got = death.way(data, next(w for w in data["wades"] if w["id"] == dead["wade"]), dead)
        self.assertEqual(got["boon_screens"], [{"after_ripple": 2, "offered": ["Good"], "taken": ["Bad"]}])
        data["library"] = [{"boon": "Good", "description": "it heals"}, {"boon": "Bad", "description": "it hurts"}, {"boon": "Other", "description": "x"}]
        self.assertEqual(death.way(data, data["wades"][-1], dead)["what_these_boons_do"], {"Good": "it heals", "Bad": "it hurts"})
        # the boons against the damage of this ripple: only those that name its type, with how often we were offered them and took them
        data["library"] = [{"boon": "Good", "description": "You gain 10% magical resistance."}, {"boon": "None", "description": None},
                           {"boon": "Bad", "description": "Your Fire resistance is increased by 66% but you suffer permanent itching."},
                           {"boon": "Fire", "description": "Your fire damage is increased by 15%."}]
        t, = death.way(data, data["wades"][-1], dead)["damage_types_and_the_boons_against_them"]
        self.assertEqual((t["type"], t["in_this_ripple"], t["percent_of_all_recorded_damage"]), ("fire", 900, 100.0))
        self.assertEqual([(b["boon"], b["offered"], b["taken"]) for b in t["boons_that_name_it"]], [("Bad", 3, 3)])
        self.assertEqual([r["ripple"] for r in got["last_ripples"]], [2, 3])
        self.assertEqual(got["hits_in_this_ripple"][0]["total"], 900)
        self.assertEqual(got["this_killer"]["deaths"], 2)
        self.assertEqual(got["this_killer"]["ripples_met"], 3)
        self.assertEqual(got["this_ripple_in_all_wades"], {"faced": 3, "ended": 2})

    def test_the_report_says_what_the_deaths_ask_for(self):
        i = lambda who, what: {"who": who, "what": what, "proof": "why " + what}
        deaths = {"2026-12-03_141240": {"cause": "c3", "fix": "none", "why": "", "improve": [i("system", "attack it"), i("boon", "Take fire armour.")], "text": "<t3>"},
                  "2026-12-03_140000": {"cause": "c2", "fix": "done", "title": "Attack", "improve": [i("system", "Attack  it."), i("player", "reimport")], "text": "t2"},
                  "2026-12-03_102117": {"cause": "", "why": "its log is gone", "ripple": 41, "killer": "a cat"}}
        got = report.improvements(deaths)
        self.assertEqual([(x["what"], len(x["deaths"])) for x in got], [("attack it", 2), ("Take fire armour.", 1), ("reimport", 1)])
        self.assertEqual([x["code"] for x in got], ["The fix was released or dropped: Attack", "", ""])
        html = report.death_list(deaths)
        for part in ("3 deaths, 2 explained", "2 of 2 deaths", "12-03 14:12, 12-03 14:00: why attack it [The fix was released", "&lt;t3&gt;", "its log is gone", "a cat: not explained yet"):
            self.assertIn(part, html)
        older = dict(deaths, **{"2026-12-03_090000": {"cause": "c1", "fix": "failed", "why": "no test", "improve": [i("system", "attack it")], "text": "t1"}})
        self.assertEqual(report.improvements(older)[0]["code"], "The fix was released or dropped: Attack", "the newest word about a change counts")
        self.assertIn("[open]", report.death_list({"2026-12-03_141240": deaths["2026-12-03_141240"]}))
        self.assertIn("No death with a log yet", report.death_list({}))

    def test_a_death_without_a_row_does_not_look_like_a_wade_without_boons(self):
        # live: "this build had none of them", and the wade had held Maklak's Promise for 13 ripples
        self.log("2026-12-03_190000")
        calls, _, _ = self.run_it([SAY + json.dumps(dict(YES, fix=False))] * 2)
        self.assertEqual([("not_recorded" in c[0]) for c in calls].count(True), 1)
        self.assertTrue(all("NOT KNOWN" in c[0] for c in calls))

    def test_a_person_says_that_a_change_is_released(self):
        self.run_it([SAY + json.dumps(dict(YES, fix=False))])
        tool = lambda *a: report.main(list(a) + ["--out", self.out])
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(tool("done", "2026-12-03_102117", "v9: shield"), 0)
            for bad in (("done", "2026-12-03_999999", "v9"), ("done", "2026-12-03_102117"), ("fixes",), ("reviews", "of")):
                with self.assertRaises(SystemExit):
                    tool(*bad)
        rows = death.every(self.prof, death.state_load(self.out), time.time())
        self.assertEqual(report.improvements(rows)[0]["code"], "The fix was released or dropped: v9: shield")

    def test_when_there_is_work(self):
        now = time.time()
        due = lambda **state: death.due(self.prof, state, now)
        self.assertTrue(due())
        self.assertFalse(due(reviews=False))
        seen = {"2026-12-03_102117": {"at": now - 7200, "cause": "x", "fix": "wanted"}}
        self.assertTrue(due(deaths=seen))
        self.assertFalse(due(deaths=seen, fixes=False))
        self.assertFalse(due(deaths=seen, fix_at=now - 60))
        self.put(os.path.join(self.prof, "wades", "a.jsonl"), "{}")
        self.assertFalse(due(deaths=seen), "a wade is going on: the tests would slow the machine")
        self.assertIn("waits until the wade log is quiet", self.run_it([SAY + json.dumps(YES)])[2])
        self.log("2026-11-01_000000", age=40 * 86400)
        self.log("2026-12-03_110000", age=5)
        self.assertEqual([n for n, _ in death.new_logs(self.prof, {}, now)], ["2026-12-03_102117"], "not an old one, not one that is still written")
        self.assertEqual([n for n, _ in death.new_logs(self.prof, {}, now, True)], ["2026-12-03_102117", "2026-11-01_000000"], "a person wants the old one too")
        self.log("out_2026-12-03_120000")       # a death outside the tower (020 slainOutside): tools/denizen_deaths.py reads it
        self.assertEqual([n for n, _ in death.new_logs(self.prof, {}, now, True)], ["2026-12-03_102117", "2026-11-01_000000"],
                         "a death outside the tower is no wade death to explain")
        why = {k: r["why"] for k, r in death.every(self.prof, {}, now).items()}
        self.assertIn("is old", why["2026-11-01_000000"])
        self.assertIn("explanations are off", death.every(self.prof, {"reviews": False}, now)["2026-12-03_102117"]["why"])
        self.assertEqual(death.every(self.prof, {}, now)["2026-12-03_102117"]["killer"], "a nascent vampire")

    def test_the_timer_is_silent_when_there_is_nothing_to_do(self):
        at = time.mktime((2026, 12, 3, 7, 40, 0, 0, 0, -1))
        self.assertFalse(report.report_due({"report_at": at + 60}, at + 7200))
        self.assertTrue(report.report_due({"report_at": at - 60}, at + 60))
        self.assertFalse(report.report_due({"report_at": at - 3600}, at - 60), "today's is not due yet")
        self.assertFalse(report.report_due({"report_at": at - 3600, "at": "06:00"}, at - 60))
        self.assertTrue(report.report_due({"report_at": at - 3600, "at": "07:00"}, at - 60))
        out = self.out_dir()
        os.remove(os.path.join(self.prof, "wades", "deaths", "2026-12-03_102117.txt"))
        report.state_set(out, report_at=time.time())
        self.assertEqual(report.main(["auto", "--profile", self.prof, "--out", out]), 0)
        self.assertEqual(os.listdir(out), ["state.json"])

    def test_one_run_at_a_time(self):
        with report.Lock(self.out_dir()):
            with self.assertRaises(SystemExit):
                report.main(["report", "--profile", self.prof, "--out", self.out, "--offline"])
        self.assertFalse(os.path.exists(os.path.join(self.out, "lock")))

    def test_the_page_and_the_flags_of_the_calls(self):
        seen = []

        def run(cmd, **kw):
            seen.append(cmd)
            return mock.Mock(returncode=0, stdout="x", stderr="")
        with mock.patch.object(death.shutil, "which", return_value="claude"), mock.patch.object(death.subprocess, "run", run):
            death.ask("p", self.main)
            death.ask("p", self.main, edit=True)
        self.assertEqual([c[c.index("--tools") + 1] for c in seen], ["Read,Grep,Glob", "Read,Grep,Glob,Edit,Write"])
        for c in seen:
            self.assertTrue({"--restricted", "--strict-mcp-config", "--no-session-persistence", "--max-budget-usd"} <= set(c))
            self.assertFalse(re.search("Bash|bypass|dangerous", " ".join(c)))
        d = {"t": 1, "ripple": 41, "killer": "a <b>vampire", "lives": 3, "sec": 6, "boss": None, "auto": 1, "denizens": "{}", "afflictions": "[]",
             "detail": json.dumps({"log": "deaths/N.txt", "tac": [[-9, "hold|tumble", "prone", -1]]})}
        html = report.death_block(d, "Magi", {"N": dict(YES, text="<i>why</i>", fix="ready", branch="death/N")})
        for part in ("a &lt;b&gt;vampire", "no shield at 30% health", "-9.0 to -1.0"):
            self.assertIn(part, html)
        self.assertIn("No log was saved", report.death_block(d, "Magi", {}))
        self.assertIn("Not explained yet: it waits", report.death_block(d, "Magi", {"N": {"cause": "", "why": "it waits"}}))
        html = report.death_list({"2026-12-03_102117": dict(YES, text="<i>why</i>", fix="ready", branch="death/N")})
        for part in ("&lt;i&gt;why", "waits on the branch death/N: Shield first"):
            self.assertIn(part, html)


def save_table(root):
    """Python dicts to the text of Mudlet's table.save (what load_table reads): every table in a list, a child is {N}."""
    tables = []

    def put(t):
        tables.append(t)
        return len(tables)
    put(root)
    out, i = [], 0
    while i < len(tables):
        parts = []
        for k, v in tables[i].items():
            key = '["%s"]' % k if isinstance(k, str) else "[%d]" % k
            if isinstance(v, dict):
                val = "{%d}" % put(v)
            elif isinstance(v, bool):
                val = "true" if v else "false"
            elif isinstance(v, str):
                val = '"%s"' % v
            else:
                val = repr(v)
            parts.append("%s = %s" % (key, val))
        out.append("{\n" + ",\n".join(parts) + "\n}")
        i += 1
    return "return {\n" + ",\n".join(out) + "\n}\n"


def block(run, season, rows, k=None, at=1000):
    """The lines of one archive block: a header and its rows (k: what the header says, if it is not len(rows))."""
    head = {"at": at, "block": "run", "rows": len(rows) if k is None else k, "run": run, "season": season}
    return [json.dumps(head, sort_keys=True)] + [json.dumps(r, sort_keys=True) for r in rows]


def offer(run, ripple, name):
    return {"kind": "offer", "run": run, "ripple": ripple, "name": name, "description": "d", "rarity": "common"}


def claim(run, ripple, name):
    return {"kind": "claim", "run": run, "ripple": ripple, "name": name, "rarity": "common", "echoes": 1, "description": "d"}


def write_lines(path, lines):
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


class Archive(unittest.TestCase):
    def read(self, *files):
        with tempfile.TemporaryDirectory() as d:
            paths = []
            for i, lines in enumerate(files):
                paths.append(os.path.join(d, "mnemosyne_archive_s%d.jsonl" % (i + 2)))
                write_lines(paths[-1], lines)
            return db.read_archive(paths)

    def test_a_complete_block_counts(self):
        got = self.read(block(5, 2, [offer(5, 1, "A"), claim(5, 2, "A")]))
        self.assertEqual(list(got), [5])
        self.assertEqual((got[5]["season"], len(got[5]["rows"])), (2, 2))

    def test_an_incomplete_block_is_skipped(self):
        got = self.read(block(5, 2, [offer(5, 1, "A")], k=2) + block(6, 2, [offer(6, 1, "B")]) + block(7, 2, [offer(7, 1, "C")], k=3))
        self.assertEqual(list(got), [6], "run 5 lacks a row before the next header; run 7 lacks one at the end of the file")

    def test_a_line_that_is_not_json_makes_its_block_incomplete(self):
        lines = block(5, 2, [offer(5, 1, "A")])
        lines.insert(1, '{"kind":"offer","run":5,"rip')
        lines += block(6, 2, [offer(6, 1, "B")])
        self.assertEqual(list(self.read(lines)), [6])

    def test_the_complete_block_with_the_most_rows_wins(self):
        got = self.read(block(5, 2, [offer(5, 1, "Old")]) + block(5, 2, [offer(5, 1, "New"), offer(5, 1, "Newer")], at=2000)
                        + block(5, 2, [offer(5, 1, "Cut")], k=4))
        self.assertEqual([r["name"] for r in got[5]["rows"]], ["New", "Newer"], "the cut block after it does not replace it")
        got = self.read(block(5, 2, [offer(5, 1, "Old")]), block(5, 3, [offer(5, 1, "Next")]))
        self.assertEqual((got[5]["season"], got[5]["rows"][0]["name"]), (2, "Old"), "on a tie the first block stays")

    def test_an_older_state_of_a_run_does_not_replace_it(self):
        # Review of v4.7.599: a history restored from its backup (up to 5 minutes old) archives a closed climb again,
        # with fewer rows. Until then the LAST block won, and 20 rows became 10.
        whole = [offer(7, n, "R%d" % n) for n in range(1, 6)]
        notes = []
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "mnemosyne_archive_s2.jsonl")
            write_lines(path, block(7, 2, whole) + block(7, 2, whole[:3], at=2000))
            got = db.read_archive([path], notes)
        self.assertEqual([r["name"] for r in got[7]["rows"]], ["R1", "R2", "R3", "R4", "R5"])
        self.assertEqual(notes, ["archive: run 7 has two complete blocks that differ (5 and 3 rows); the larger is used"])

    def test_a_cut_line_after_a_complete_block_spoils_nothing(self):
        # Review of v4.7.599: an append that stopped in the middle of a header left a line that is not JSON after a
        # whole block, and the reader threw the whole block away.
        got = self.read(block(5, 2, [offer(5, 1, "A")]) + ['{"at":1,"block":"run","ro'] + block(6, 2, [offer(6, 1, "B")]))
        self.assertEqual(sorted(got), [5, 6])

    def test_a_climb_written_again_after_a_cut_append_counts(self):
        # The writer (007) starts an append with a line end when the file ends in a cut line, so the next header is
        # not glued onto it. This is the file that it leaves: run 7 cut in a row, then run 7 again, whole.
        cut = block(7, 2, [offer(7, 1, "A"), offer(7, 2, "B")])
        lines = block(6, 2, [offer(6, 1, "Z")]) + cut[:2] + [cut[2][:15]] + cut
        got = self.read(lines)
        self.assertEqual(sorted(got), [6, 7])
        self.assertEqual([r["name"] for r in got[7]["rows"]], ["A", "B"])

    def test_the_live_file_counts_only_for_runs_that_are_not_archived(self):
        archive = self.read(block(5, 2, [offer(5, 1, "Arch"), claim(5, 2, "Arch")]))
        live = {"run": 6, "boonLibrary": {"X": {"description": "x"}}, "runSeasons": {6: 3},
                "offers": {1: {"run": 5, "ripple": 1, "name": "Stale"}, 2: {"run": 6, "ripple": 1, "name": "Live"}},
                "claims": {1: {"run": 5, "ripple": 2, "name": "Stale"}}}
        h = db.combine_history(live, archive)
        self.assertEqual(sorted(r["name"] for r in db.as_list(h["offers"])), ["Arch", "Live"])
        self.assertEqual([r["name"] for r in db.as_list(h["claims"])], ["Arch"])
        self.assertEqual(h["runSeasons"], {5: 2, 6: 3})
        self.assertNotIn("kind", db.as_list(h["offers"])[0])
        self.assertEqual(h["boonLibrary"], live["boonLibrary"], "the other keys stay")

    def test_a_live_run_without_a_season_is_season_2(self):
        h = db.combine_history({"offers": {1: {"run": 9, "ripple": 1, "name": "A"}}}, {})
        self.assertEqual(h["runSeasons"], {9: 2})

    def test_the_copy_of_the_live_file_follows_the_source_when_it_shrinks(self):
        with tempfile.TemporaryDirectory() as p, tempfile.TemporaryDirectory() as o:
            src, dst = os.path.join(p, "mnemosyne_history.lua"), os.path.join(o, "mnemosyne_history.lua")
            with open(dst, "w") as f:
                f.write("x" * 5000)
            os.utime(dst, (1000, 1000))
            with open(src, "w") as f:
                f.write("small")
            db.copy_sources(p, o)
            with open(dst) as f:
                self.assertEqual(f.read(), "small", "a newer, much smaller source is copied")
            os.utime(src, (500, 500))
            os.utime(dst, (1000, 1000))
            with open(src, "w") as f:
                f.write("older")
            os.utime(src, (500, 500))
            db.copy_sources(p, o)
            with open(dst) as f:
                self.assertEqual(f.read(), "small", "an older source is not copied")

    def test_the_archive_files_are_copied_and_only_grow(self):
        with tempfile.TemporaryDirectory() as p, tempfile.TemporaryDirectory() as o:
            src, dst = os.path.join(p, "mnemosyne_archive_s2.jsonl"), os.path.join(o, "mnemosyne_archive_s2.jsonl")
            write_lines(src, block(5, 2, [offer(5, 1, "A")]))
            db.copy_sources(p, o)
            self.assertTrue(os.path.exists(dst))
            big = os.path.getsize(dst)
            write_lines(src, ["x"])
            os.utime(src, (os.path.getmtime(dst) + 10,) * 2)
            db.copy_sources(p, o)
            self.assertEqual(os.path.getsize(dst), big, "a source below 0.9 of the copy is not taken")


class Seasons(unittest.TestCase):
    def profile(self, d, live, archives, rows):
        p, o = os.path.join(d, "profile"), os.path.join(d, "out")
        os.makedirs(os.path.join(p, "wades"))
        with open(os.path.join(p, "mnemosyne_history.lua"), "w") as f:
            f.write(save_table(live))
        for name, lines in archives.items():
            write_lines(os.path.join(p, name), lines)
        write_lines(os.path.join(p, "wades", "a.jsonl"), [json.dumps(r) for r in rows])
        with contextlib.redirect_stdout(io.StringIO()):
            path, wades, _ = db.build(p, o, offline=True)
        con = sqlite3.connect(path)
        try:
            return wades, con.execute("select first_ripple, source, season, runs from wades order by id").fetchall()
        finally:
            con.close()

    def test_each_wade_has_the_season_of_its_run(self):
        arch = {"mnemosyne_archive_s2.jsonl": block(5, 2, [offer(5, 1, "A"), offer(5, 2, "B"), claim(5, 2, "B")]),
                "mnemosyne_archive_s3.jsonl": block(6, 3, [offer(6, 1, "C"), offer(6, 2, "D"), claim(6, 2, "D")])}
        live = {"run": 7, "runSeasons": {7: 3}, "offers": {1: {"run": 4, "ripple": 1, "name": "Old"}, 2: {"run": 4, "ripple": 2, "name": "Old2"}},
                "claims": {1: {"run": 4, "ripple": 2, "name": "Old2"}}}
        rows = [{"t": 1, "e": "start"}, status(10, 1, run=7), rip(20, 1), {"t": 30, "e": "end", "n": 1},
                {"t": 40, "e": "start"}, status(50, 1, run=99), rip(60, 1), {"t": 70, "e": "end", "n": 1}]
        with tempfile.TemporaryDirectory() as d:
            wades, got = self.profile(d, live, arch, rows)
        by_run = {w[3]: w[2] for w in got}
        self.assertEqual(by_run["4"], 2, "a live run with no runSeasons entry: season 2")
        self.assertEqual(by_run["5"], 2)
        self.assertEqual(by_run["6"], 3)
        self.assertEqual(by_run["7"], 3, "a wade of the journal takes the season of its run")
        self.assertEqual(by_run["99"], 2, "an unknown run: season 2")
        self.assertEqual(len(got), 5)

    def test_the_library_keeps_the_season_marks(self):
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "x.db")
            with contextlib.redirect_stdout(io.StringIO()):
                db.write_db(path, [], {"A": {"description": "a", "changedSeason": 3}, "B": {"newSeason": 3}}, [], {})
            con = sqlite3.connect(path)
            rows = con.execute("select boon, changed_season, new_season from library order by boon").fetchall()
            con.close()
        self.assertEqual(rows, [("A", 3, None), ("B", None, 3)])



class BoonSeasons(unittest.TestCase):
    """The boon numbers cover the current season only."""

    def analyse(self, d, old, new):
        rows, t, runs = [], 0, {}
        for season, count in ((2, old), (3, new)):
            for i in range(count):
                t += 1000
                run = season * 1000 + i
                runs[run] = season
                rows += [{"t": t, "e": "start"}, status(t + 1, 1, run=run), {"t": t + 2, "e": "offer", "n": 1, "at": 1, "b": ["Seasonal", "Dull"]},
                         {"t": t + 3, "e": "claim", "n": 2, "b": "Seasonal", "ok": True}, status(t + 4, 2, run=run), rip(t + 5, 2),
                         {"t": t + 6, "e": "end", "n": 2}]
        with contextlib.redirect_stdout(io.StringIO()):
            wades = db.journal_wades(rows)
            db.set_seasons(wades, runs)
            path = os.path.join(d, "wades.db")
            db.write_db(path, wades, {"Seasonal": {"description": "x"}}, [], {})
        return stats.analyse(path)

    def test_only_the_current_season_is_counted(self):
        with tempfile.TemporaryDirectory() as d:
            a = self.analyse(d, 15, stats.MIN_SEASON_WADES + 2)
        self.assertEqual(a["season"], {"current": 3, "wades": stats.MIN_SEASON_WADES + 2, "enough": True, "min": stats.MIN_SEASON_WADES})
        b = {x["boon"]: x for x in a["boons"]}
        self.assertEqual(b["Seasonal"]["wades"], stats.MIN_SEASON_WADES + 2, "the 15 wades of season 2 are not in it")
        self.assertEqual(len(a["data"]["wades"]), 15 + stats.MIN_SEASON_WADES + 2, "the rest of the report keeps all wades")
        self.assertIn("Season 3 only", report.page(a, [], None, 1))

    def test_too_few_wades_in_the_season_give_no_boon_statistic(self):
        with tempfile.TemporaryDirectory() as d:
            a = self.analyse(d, 40, 3)
        self.assertEqual((a["season"]["current"], a["season"]["enough"]), (3, False))
        self.assertEqual((a["boons"], a["boon_kinds"]), ([], []), "no fallback to season 2")
        self.assertIn("older seasons are not mixed in", report.page(a, [], None, 1))


# --------------------------------------------------------------------------- the decision log joined to the wades
T0 = time.mktime((2026, 12, 3, 23, 58, 0, 0, 0, -1))        # a wade that runs over midnight; the rows are in local time
LOG_HEAD = "# LEVI decision log | version 4.7.603 | started 2026-12-03 23:57:30 | class Magi\n"
LOG_ROWS = """23:57:40.000 D 1 swarm | pick back in: x | facts hp=1
23:58:10.000 D 2 swarm | pick back in: HIT AND RUN -- one health sip (81%) | skip heal: not taken (no reason recorded); out: on its 30 s cooldown, 12 s left | facts hp=81
23:58:20.000 D 3 basher | hold afflicted: webbed (no action is possible) | skip quake: on its 30 s cooldown, 9 s left | facts hp=70
23:58:30.000 R 3 x14 9.2s
23:59:55.000 D 4 basher | hold afflicted: stun (no action is possible) | facts hp=60
00:00:05.000 D 5 basher | hold no target here (manual mode: staying) | facts hp=60
00:00:06.000 R 5 x2 1.5s
00:00:10.000 E (MNEM): [swarm] hit and run | one sip, 81%
00:00:11.000 e x3 2.0s
00:03:20.000 D 6 basher | pick horripilation: the proc is ready | skip quake: on its 30 s cooldown, 3 s left | facts hp=50
00:04:00.000 D 7 basher | hold escape mode: leaving | facts hp=50
"""


def decision_wades():
    """One wade: ripple 1 from T0 to T0+100, ripple 2 from T0+110 to T0+300, ended at T0+301 (00:03:01 on the next day)."""
    rows = [{"t": T0, "e": "start"}, status(T0 + 1, 1, go=False), rip(T0 + 100, 1, sec=100), status(T0 + 101, 2),
            rip(T0 + 300, 2, sec=190, done=False), {"t": T0 + 301, "e": "end", "n": 2, "threads": 1}]
    return db.journal_wades(rows)


class DecisionJoin(unittest.TestCase):
    def build(self, d, text=LOG_HEAD + LOG_ROWS):
        folder = os.path.join(d, "decisions")
        os.makedirs(folder)
        if text:
            with open(os.path.join(folder, "2026-12-03_235730_Magi.log"), "w", encoding="utf-8") as f:
                f.write(text)
        path = os.path.join(d, "wades.db")
        with contextlib.redirect_stdout(io.StringIO()):
            db.write_db(path, decision_wades(), {}, [], {}, db.read_decisions(folder))
        return path

    def sql(self, path, query):
        c = sqlite3.connect(path)
        try:
            return c.execute(query).fetchall()
        finally:
            c.close()

    def test_a_row_joins_to_its_wade_and_ripple_and_the_next_day_rolls_over(self):
        with tempfile.TemporaryDirectory() as d:
            p = self.build(d)
            got = self.sql(p, "select ripple, round(t - %r, 3), sys, kind, what, why, n, sec from decisions order by t" % T0)
        self.assertEqual(got, [
            (1, 10.0, "swarm", "pick", "back in", "HIT AND RUN -- one health sip (81%)", 1, 0.0),
            (1, 20.0, "basher", "hold", "afflicted", "webbed (no action is possible)", 14, 9.2),
            (2, 115.0, "basher", "hold", "afflicted", "stun (no action is possible)", 1, 0.0),
            (2, 125.0, "basher", "hold", "no target here (manual mode: staying)", "", 2, 1.5),
            (2, 320.0, "basher", "pick", "horripilation", "the proc is ready", 1, 0.0)])

    def test_rows_outside_every_wade_are_dropped(self):
        with tempfile.TemporaryDirectory() as d:
            p = self.build(d)
            self.assertEqual(self.sql(p, "select count(*) from decisions where t < %r or t > %r" % (T0, T0 + 301 + db.TAIL)), [(0,)])
            self.assertEqual(self.sql(p, "select value from meta where key='decision_rows'"), [("7",)])
            self.assertEqual(self.sql(p, "select value from meta where key='decision_joined'"), [("5",)])

    def test_skips_are_summed_with_their_digits_masked_and_repeats_counted(self):
        with tempfile.TemporaryDirectory() as d:
            got = self.sql(self.build(d), "select ripple, sys, name, why, n from skips order by ripple, sys, name")
        self.assertEqual(got, [(1, "basher", "quake", "on its # s cooldown, # s left", 14), (1, "swarm", "heal", "not taken (no reason recorded)", 1),
                               (1, "swarm", "out", "on its # s cooldown, # s left", 1), (2, "basher", "quake", "on its # s cooldown, # s left", 1)])

    def test_an_echo_row_has_its_run(self):
        with tempfile.TemporaryDirectory() as d:
            got = self.sql(self.build(d), "select ripple, round(t - %r, 3), text, n, sec from echoes" % T0)
        self.assertEqual(got, [(2, 130.0, "(MNEM): [swarm] hit and run | one sip, 81%", 3, 2.0)])

    def test_no_decision_files_give_empty_tables(self):
        with tempfile.TemporaryDirectory() as d:
            p = self.build(d, text="")
            for t in ("decisions", "skips", "echoes"):
                self.assertEqual(self.sql(p, "select count(*) from " + t), [(0,)], t)
            a = stats.decisions(stats.load(p))
        self.assertEqual((a["rows"], a["held"], a["aff_cost"], a["silent"], a["echoes"]), (0, [], [], [], {"prefixes": [], "top": []}))
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(io.StringIO()):
            db.write_db(os.path.join(d, "wades.db"), decision_wades(), {}, [], {})     # an old caller: no decision argument
            self.assertEqual(self.sql(os.path.join(d, "wades.db"), "select count(*) from decisions"), [(0,)])
        self.assertEqual(db.read_decisions(os.path.join(tempfile.gettempdir(), "no-such-decision-folder-lv")), {"d": [], "e": [], "unplaced": 0})

    def test_a_small_step_back_is_no_new_day_and_a_big_one_is(self):
        text = LOG_HEAD.replace("23:57:30", "10:00:00") + "10:00:05.000 D 1 a | hold h: w\n10:00:04.000 D 2 a | hold h: w\n20:00:00.000 D 3 a | hold h: w\n01:00:00.000 D 4 a | hold h: w\n"
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "2026-12-03_100000_Magi.log"), "w", encoding="utf-8") as f:
                f.write(text)
            got = [round(r["t"] - time.mktime((2026, 12, 3, 10, 0, 0, 0, 0, -1))) for r in db.read_decisions(d)["d"]]
        self.assertEqual(got, [5, 4, 36000, 54000], "10:00:05 then 10:00:04 is the order of the writes; 20:00 then 01:00 is the next day")

    def test_the_real_shape_across_midnight_the_old_days_rows_come_before_the_new_header(self):
        # What 034 writes (a probe of the real script): the new file's first lines are the OLD day's rows, then its header.
        text = ("23:59:59.700 D 2 swarm | hold h: w\n"
                "# LEVI decision log | version 4.7.603 | started 2026-12-04 00:00:00 | class Magi\n"
                "00:00:00.300 D 3 kite | hold h: w\n00:00:01.000 E (MNEM): later\n")
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "2026-12-04_000000_Magi.log"), "w", encoding="utf-8") as f:
                f.write(text)
            out = db.read_decisions(d)
        mid = time.mktime((2026, 12, 4, 0, 0, 0, 0, 0, -1))
        self.assertEqual([round(r["t"] - mid, 3) for r in out["d"]], [-0.3, 0.3])
        self.assertEqual([round(r["t"] - mid, 3) for r in out["e"]], [1.0])
        self.assertEqual(out["unplaced"], 0)

    def test_a_file_with_no_header_is_counted_not_dropped_silently(self):
        with tempfile.TemporaryDirectory() as d:
            with open(os.path.join(d, "2026-12-04_000000_Magi.log"), "w", encoding="utf-8") as f:
                f.write("00:00:00.300 D 3 kite | hold h: w\n00:00:01.000 E (MNEM): x\n")
            out = db.read_decisions(d)
            path = os.path.join(d, "wades.db")
            with contextlib.redirect_stdout(io.StringIO()):
                db.write_db(path, decision_wades(), {}, [], {}, out)
            self.assertEqual((out["d"], out["e"], out["unplaced"]), ([], [], 2))
            self.assertEqual(self.sql(path, "select value from meta where key='decision_unplaced'"), [("2",)])

    def test_part_files_go_on_from_one_another(self):
        with tempfile.TemporaryDirectory() as d:
            for name, text in (("2026-12-03_235730_Magi.log", LOG_HEAD + "23:59:00.000 D 1 a | hold h: w\n23:59:30.000 D 2 a | hold h: w\n"),
                               ("2026-12-03_235730_Magi_part2.log", LOG_HEAD.rstrip() + " | part 2\n00:00:10.000 R 2 x5 4.0s\n00:00:20.000 D 3 a | hold h: w\n")):
                with open(os.path.join(d, name), "w", encoding="utf-8") as f:
                    f.write(text)
            got = db.read_decisions(d)["d"]
        self.assertEqual([(round(r["t"] - T0), r["n"], r["sec"]) for r in got], [(60, 1, 0.0), (90, 5, 4.0), (140, 1, 0.0)])


class DecisionStats(unittest.TestCase):
    """stats.decisions over literal rows: every number below is added by hand."""
    ROWS = [
        {"wade": 1, "ripple": 3, "t": 1, "sys": "basher", "kind": "hold", "what": "afflicted", "why": "webbed (no action is possible)", "n": 10, "sec": 4.0},
        {"wade": 1, "ripple": 12, "t": 2, "sys": "basher", "kind": "hold", "what": "afflicted", "why": "webbed (no action is possible)", "n": 5, "sec": 1.5},
        {"wade": 2, "ripple": 35, "t": 3, "sys": "basher", "kind": "hold", "what": "afflicted", "why": "stun (no action is possible)", "n": 3, "sec": 0.0},
        {"wade": 1, "ripple": 3, "t": 4, "sys": "swarm", "kind": "hold", "what": "DYING FAST at 80%, but an emergency started 0.0s ago", "why": "", "n": 2, "sec": 0.5},
        {"wade": 1, "ripple": 3, "t": 5, "sys": "swarm", "kind": "hold", "what": "DYING FAST at 95%, but an emergency started 1.5s ago", "why": "", "n": 1, "sec": 0.0},
        {"wade": 1, "ripple": 3, "t": 6, "sys": "basher", "kind": "hold", "what": "the danger level says wait", "why": "afflicted: webbed", "n": 4, "sec": 2.0},
        {"wade": 1, "ripple": 3, "t": 7, "sys": "swarm", "kind": "pick", "what": "back in", "why": "x", "n": 1, "sec": 0.0},
        {"wade": 1, "ripple": 3, "t": 8, "sys": "swarm", "kind": "pick", "what": "hit-and-run continues", "why": "x", "n": 6, "sec": 2.0},
        {"wade": 2, "ripple": 3, "t": 9, "sys": "swarm", "kind": "pick", "what": "hit and run", "why": "x", "n": 1, "sec": 0.0},
        {"wade": 2, "ripple": 3, "t": 10, "sys": "pvp", "kind": "pick", "what": "bloodboil", "why": "x", "n": 9, "sec": 0.0},
        {"wade": 2, "ripple": 3, "t": 11, "sys": "swarm", "kind": "none", "what": "", "why": "", "n": 1, "sec": 0.0}]
    SKIPS = [{"wade": 1, "ripple": 3, "sys": "basher", "name": "pull hit", "why": "not taken (no reason recorded)", "n": 7},
             {"wade": 2, "ripple": 3, "sys": "basher", "name": "pull hit", "why": "not taken (no reason recorded)", "n": 5},
             {"wade": 2, "ripple": 3, "sys": "swarm", "name": "escape", "why": "not taken", "n": 2},
             {"wade": 2, "ripple": 3, "sys": "swarm", "name": "out", "why": "on its # s cooldown", "n": 9}]
    ECHOES = [{"wade": 1, "ripple": 3, "t": 1, "text": "[CURE]: you eat bloodroot 3", "n": 1, "sec": 0.0},
              {"wade": 1, "ripple": 3, "t": 2, "text": "(MNEM): [swarm] hit and run now", "n": 4, "sec": 3.0},
              {"wade": 1, "ripple": 3, "t": 3, "text": "(MNEM): [explore] 5 rooms", "n": 1, "sec": 0.0},
              {"wade": 2, "ripple": 3, "t": 4, "text": "[CURE]: you eat bloodroot 7", "n": 2, "sec": 1.0},
              {"wade": 2, "ripple": 3, "t": 5, "text": "You are no longer webbed.", "n": 1, "sec": 0.0}]
    AFFS = [{"wade": 1, "aff": "webbed", "landed": 2}, {"wade": 2, "aff": "webbed", "landed": 3}, {"wade": 3, "aff": "webbed", "landed": 40}]

    def result(self):
        return stats.decisions({"decisions": self.ROWS, "skips": self.SKIPS, "echoes": self.ECHOES, "affs": self.AFFS})

    def test_held_rounds_and_seconds_in_all_and_per_band(self):
        held = {(r["sys"], r["what"], r["why"]): r for r in self.result()["held"]}
        web = held[("basher", "afflicted", "webbed (no action is possible)")]
        self.assertEqual((web["rounds"], web["sec"], web["bands"]), (15, 5.5, {1: (10, 4.0), 11: (5, 1.5)}))
        self.assertEqual(held[("basher", "afflicted", "stun (no action is possible)")]["bands"], {31: (3, 0.0)})
        dying = held[("swarm", "DYING FAST at #%, but an emergency started #s ago", "")]
        self.assertEqual((dying["rounds"], dying["sec"]), (3, 0.5), "two digits-only differences are one reason")
        self.assertEqual(self.result()["held"][0]["rounds"], 15, "the biggest first")

    def test_the_cost_of_an_affliction_counts_only_the_wades_with_decisions(self):
        cost = {r["aff"]: r for r in self.result()["aff_cost"]}
        self.assertEqual((cost["webbed"]["rounds"], cost["webbed"]["waited"], cost["webbed"]["sec"], cost["webbed"]["wades"], cost["webbed"]["landed"]),
                         (15, 4, 7.5, 1, 5), "wade 3 has no decision row: its 40 landings are not in it")
        self.assertEqual(cost["webbed"]["per_landing"], 3.0)
        self.assertEqual((cost["stun"]["rounds"], cost["stun"]["landed"], cost["stun"]["per_landing"]), (3, 0, None))

    def test_key_picks_are_counted_per_wade_in_swarm_and_basher_only(self):
        k = self.result()["key"]
        self.assertEqual(k, {1: {"back in": 1, "hit and run": 6}, 2: {"hit and run": 1}}, "pvp bloodboil and a pick with no key are not in it")

    def test_silent_skips_are_listed_with_their_count(self):
        self.assertEqual(self.result()["silent"], [{"sys": "basher", "name": "pull hit", "why": "not taken (no reason recorded)", "n": 12},
                                                   {"sys": "swarm", "name": "escape", "why": "not taken", "n": 2}])

    def test_echoes_by_prefix_and_the_most_frequent_texts(self):
        e = self.result()["echoes"]
        self.assertEqual(e["prefixes"], [("(MNEM): [swarm]", 4), ("[CURE]", 3), ("(MNEM): [explore]", 1), ("(none)", 1)])
        self.assertEqual(e["top"][:2], [("(MNEM): [swarm] hit and run now", 4), ("[CURE]: you eat bloodroot #", 3)])

    def test_the_report_section_shows_each_row_and_says_when_there_is_nothing(self):
        a = {"decisions": self.result(), "data": {"wades": [{"id": 1, "class": "Magi", "started": T0}, {"id": 2, "class": "Magi", "started": None}]}}
        html = report.decision_section(a)
        for text in ("webbed (no action is possible)", "3.0", "pull hit", "(MNEM): [swarm]", "Key decisions", "11 decision records in 2 wades, 5 echoed lines in 2 wades"):
            self.assertIn(text, html)
        a["decisions"] = stats.decisions({})
        self.assertIn("No decision-log row falls inside a recorded wade", report.decision_section(a))


# --------------------------------------------------------------------------- our hits (020 `out`), our skills and the boons that fire
# Real rows, copied verbatim (2026-12-04) from the maintainer's profile, decisions/<name>, at the line numbers given; the test
# never reads the profile. Each row is split into pieces only to fit this file; the pieces join to the row as written.
REAL_DECISIONS = {
    '2026-11-29_164754_Magi.log': (  # lines 1, 6, 7
        '# LEVI decision log | version 4.7.538 | started 2026-11-29 16:47:54 | class Magi\n'
        '16:47:55.739 D 3 basher | pick horripilation: the default hit: no rung above it was ready | skip bloodboil: no'
        ' heal or class cure due; erode: no denizen shield up; masteroffour: no Master of Four boon; hellfumes: no Evoc'
        "ation of Fire boon; quake: no Evocation of Earth boon; kite: no kite; deepfreeze: no Winter's Heart boon; elem"
        'ental surge: no Aspect of Kkractle boon; tower stormhammer: 1 denizen(s) here, the line is 3; stormhammer: abs'
        'huse is off | sent queue addclearfull freestand stand;;staff cast horripilation at 363986 | facts hp=100 mp=10'
        '0 eq=1 bal=1 den=1 tgt=363986 room=70941 shield=0 prone=0 class=Magi\n'
        '16:47:57.602 R 3 x3 1.9s\n'
    ),
    '2026-12-01_084120_Magi.log': (  # lines 1, 7519, 7520, 7521
        '# LEVI decision log | version 4.7.544 | started 2026-12-01 08:41:20 | class Magi\n'
        '12:59:51.738 D 5173 basher | pick quake: the Evocation of Earth proc is ready, 2 denizens here | skip bloodboi'
        'l: no heal (no Hot Springs boon) and no class cure due; erode: no denizen shield up; masteroffour: no Master o'
        'f Four boon; hellfumes: no Evocation of Fire boon; bloodshield: the charge is ready, kept for 4+ target denize'
        'ns or a boss (2 here); pull hit: not taken (no reason recorded) | sent queue addclearfull freestand stand;wiel'
        'd left staff569815;wield right shield45368;;cast quake | facts hp=100 mp=100 eq=1 bal=1 den=2 tgt=511707 room='
        '68009 shield=0 prone=0 class=Magi\n'
        '12:59:52.946 D 5174 basher | pick horripilation: the default hit: no rung above it was ready | skip bloodboil:'
        ' no heal (no Hot Springs boon) and no class cure due; erode: no denizen shield up; masteroffour: no Master of '
        "Four boon; hellfumes: no Evocation of Fire boon; quake: the proc's 30 s clock: 29 s left; flood: no Evocation "
        "of Water boon; gust: no Evocation of Air boon; kite: no kite; deepfreeze: no Winter's Heart boon; elemental su"
        'rge: no Aspect of Kkractle boon; tower stormhammer: 2 denizen(s) here, the line is 3; stormhammer: abshuse is '
        'off; bloodshield: the charge is ready, kept for 4+ target denizens or a boss (2 here); pull hit: not taken (no'
        ' reason recorded) | sent queue addclearfull freestand stand;wield left staff569815;wield right shield45368;;st'
        'aff cast horripilation at 511707 | facts hp=83 mp=98 eq=0 bal=1 den=2 tgt=511707 room=68009 shield=0 prone=0 c'
        'lass=Magi\n'
        '12:59:53.883 R 5174 x3 0.9s\n'
    ),
}
TA = time.mktime((2026, 11, 29, 16, 47, 50, 0, 0, -1))       # wade 1: Evocation of Earth not held (the rows say "no Evocation of Earth boon")
TB = time.mktime((2026, 12, 1, 12, 59, 50, 0, 0, -1))        # wade 2: held; the quake round of D 5173
# `out` as 020 writes it (test_wade_log.lua, "wade log: our hits", has the rows that the real triggers give).
OUT_A = {"atk": 3, "eq": 3, "bal": 0, "crit": 0, "cdmg": 0, "pdmg": 9000, "dmg": {"cold": 9000}, "pas": {}, "pcrit": 0, "sec": 40, "tier": {},
         "lines": {}, "pk": {"horripilation": [3, 9000, 0]}, "procs": {}}
OUT_B = {"atk": 4, "eq": 4, "bal": 0, "crit": 1, "cdmg": 2000, "pdmg": 50000, "dmg": {"physical blunt": 41441, "cold": 10559},
         "pas": {"unblockable": 8000}, "pcrit": 0, "sec": 60, "tier": {"16": 1},
         "lines": {"16": "You have scored an ANNIHILATINGLY POWERFUL CRITICAL hit!"},
         "pk": {"quake": [1, 41441, 0], "horripilation": [3, 10559, 1]}, "procs": {"Legacy": 1}}


def hit_rows():
    return [{"t": TA, "e": "start"}, status(TA + 1, 1, go=False), rip(TA + 100, 1, sec=100, out=OUT_A), {"t": TA + 101, "e": "end", "n": 1, "threads": 1},
            {"t": TB, "e": "start"}, {"t": TB + 0.5, "e": "offer", "at": 0, "b": ["Evocation of Earth", "Dull"]},
            {"t": TB + 0.6, "e": "claim", "at": 0, "b": "Evocation of Earth", "ok": True}, status(TB + 1, 1, go=False),
            rip(TB + 100, 1, sec=100, out=OUT_B), {"t": TB + 101, "e": "end", "n": 1, "threads": 1}]


class OurHits(unittest.TestCase):
    """The rows of `out` through the real importer, and the numbers that the boon screen gets. Every expected number is added by hand."""

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        folder = os.path.join(cls.tmp.name, "decisions")
        os.makedirs(folder)
        for name, text in REAL_DECISIONS.items():
            with open(os.path.join(folder, name), "w", encoding="utf-8") as f:
                f.write("".join(text))
        cls.path = os.path.join(cls.tmp.name, "wades.db")
        with contextlib.redirect_stdout(io.StringIO()):
            db.write_db(cls.path, db.journal_wades(hit_rows()), {}, [], {}, db.read_decisions(folder))
        cls.data = stats.load(cls.path)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def sql(self, query):
        c = sqlite3.connect(self.path)
        try:
            return c.execute(query).fetchall()
        finally:
            c.close()

    def test_a_rip_row_with_out_is_one_row_of_offence_and_its_picks(self):
        self.assertEqual(self.sql("select wade, ripple, atk, eq, bal, dmg, crit, cdmg, pdmg, t2, t4, t8, t16, t32, t64, passive, pcrit, fight "
                                  "from offence order by wade"),
                         [(1, 1, 3, 3, 0, 9000, 0, 0, 9000, 0, 0, 0, 0, 0, 0, 0, 0, 40.0),
                          (2, 1, 4, 4, 0, 52000, 1, 2000, 50000, 0, 0, 0, 1, 0, 0, 8000, 0, 60.0)])
        self.assertEqual(self.sql("select types, ptypes, lines, procs from offence where wade = 2"),
                         [('{"cold": 10559, "physical blunt": 41441}', '{"unblockable": 8000}',
                           '{"16": "You have scored an ANNIHILATINGLY POWERFUL CRITICAL hit!"}', '{"Legacy": 1}')])
        self.assertEqual(self.sql("select wade, ripple, pick, atk, dmg, crit from picks order by wade, pick"),
                         [(1, 1, "horripilation", 3, 9000, 0), (2, 1, "horripilation", 3, 10559, 1), (2, 1, "quake", 1, 41441, 0)])

    def test_two_rows_of_one_ripple_add_up_and_an_old_row_has_none(self):
        half = dict(OUT_A, atk=1, pdmg=3000, dmg={"cold": 3000}, pk={"horripilation": [1, 3000, 0]}, nb=1)
        rows = [{"t": TA, "e": "start"}, status(TA + 1, 1, go=False), rip(TA + 50, 1, sec=50, out=half), rip(TA + 100, 1, sec=50, out=OUT_A),
                status(TA + 101, 2), rip(TA + 200, 2), {"t": TA + 201, "e": "end", "n": 2}]
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "wades.db")
            with contextlib.redirect_stdout(io.StringIO()):
                db.write_db(p, db.journal_wades(rows), {}, [], {})
            c = sqlite3.connect(p)
            got = c.execute("select ripple, atk, pdmg, types, nb from offence").fetchall()
            pk = c.execute("select ripple, pick, atk, dmg from picks").fetchall()
            c.close()
        self.assertEqual(got, [(1, 4, 12000, '{"cold": 12000}', 1)], "ripple 2 is a row of an older client: no out, no offence row")
        self.assertEqual(pk, [(1, "horripilation", 4, 12000)])

    def test_the_dps_comes_from_the_ripples_with_our_hits_only(self):
        # Ripple 1 is of a client before v4.7.610 (no offence row): trigger 350 missed the two-word types, its dout is short.
        data = {"wades": [{"id": 1, "class": "Magi"}],
                "ripples": [{"wade": 1, "ripple": 1, "sec": 60, "partial": 0, "din": 0, "dout": 1000, "combat": 10},
                            {"wade": 1, "ripple": 2, "sec": 60, "partial": 0, "din": 0, "dout": 9000, "combat": 10}],
                "offence": [{"wade": 1, "ripple": 2, "atk": 3, "passive": 0}]}
        s = stats.speed(data)["Magi"]
        self.assertEqual((s["ripples"], s["rph"], s["dps"], s["dps_n"]), (2, 60.0, 900.0, 1))

    def test_a_ripple_with_damage_and_no_attack_is_not_recorded(self):
        # Without CONFIG SEEBALANCES the game prints no "Equilibrium used": the first draft of v4.7.610 counted every damage row as passive.
        data = {"ripples": [{"wade": 1, "ripple": n, "sec": 60, "partial": 0} for n in (1, 2, 3)],
                "offence": [{"wade": 1, "ripple": 1, "atk": 0, "passive": 52000}, {"wade": 1, "ripple": 2, "atk": 3, "passive": 8000},
                            {"wade": 1, "ripple": 3, "atk": 0, "passive": 0}]}
        self.assertEqual(sorted(stats.recorded(data)[0]), [(1, 2), (1, 3)], "a ripple with no damage at all is still 0 attacks")

    def test_the_sent_command_of_a_decision_is_kept_with_its_digits_masked(self):
        self.assertEqual(self.sql("select what, sent from decisions where what = 'quake'"),
                         [("quake", "queue addclearfull freestand stand;wield left staff#;wield right shield#;;cast quake")])

    def test_offence_measures_attacks_kills_crits_and_shares(self):
        x = stats.offence(self.data)["Magi"][0]
        # 2 ripples: 7 attacks, 20 kills (rip() gives 10 a ripple), 1 crit of 16x; crit 2000 / 1 against plain 59000 / 6;
        # dealt 61000 by attacks and 8000 passive; fights 100 of 200 s.
        self.assertEqual((x["from"], x["n"], x["w"], x["atk"], x["kills"], x["apk"], x["tiers"], x["m"]),
                         (1, 2, 2, 3.5, 10.0, 0.35, {2: 0, 4: 0, 8: 0, 16: 1, 32: 0, 64: 0}, 16.0))
        self.assertAlmostEqual(x["p"], 1 / 7)
        self.assertAlmostEqual(x["ratio"], 2000 / (59000 / 6))
        self.assertAlmostEqual(x["a"], 61000 / 69000)
        self.assertEqual((x["eq"], x["f"], x["passive"], x["dealt"]), (1.0, 0.5, 8000, 69000))
        self.assertAlmostEqual(x["share"]["Physical"], 41441 / 69000)
        self.assertAlmostEqual(x["share"]["Cold"], 19559 / 69000)
        self.assertEqual(x["share"]["Fire"], 0.0)
        self.assertEqual([r["from"] for r in stats.offence(self.data)["Magi"]], [1], "no ripple from 11 on: no row")

    def test_attack_switch_mix_keeps_passives_and_separates_maw(self):
        rows = [{"t": 1, "e": "start"}]
        # Two GARROTE ripples, then two BITE ripples. The second bite has twice the damage:
        # use damage-weighted shares, including passive poison, not the mean of the percentages.
        for n, poison, other in ((1, 5, 95), (2, 5, 95), (3, 89, 11), (4, 192, 8), (5, 3, 97)):
            if n in (3, 5):
                rows.append({"t": n * 100 - 2, "e": "claim", "at": n - 1,
                             "b": "Toxicologist" if n == 3 else "Serpent's Maw", "ok": True})
            out = dict(OUT_A, atk=1, eq=0, bal=1, crit=0, cdmg=0, pdmg=other,
                       dmg={"asphyxiation" if n < 5 else "unblockable": other}, pas={"poison": poison})
            rows += [status(n * 100, n, who=dict(WHO, **{"class": "Serpent"})), rip(n * 100 + 50, n, out=out)]
        rows.append({"t": 600, "e": "end", "n": 5})
        with tempfile.TemporaryDirectory() as d:
            a = stats.analyse(make_db(d, rows))
        mix = a["offence"]["Serpent"][0]["mix"]
        self.assertEqual(set(mix), {"base", "bite/Poison", "bite/Unblockable"})
        self.assertEqual((mix["base"]["n"], mix["bite/Poison"]["n"], mix["bite/Unblockable"]["n"]), (2, 2, 1))
        self.assertAlmostEqual(mix["base"]["share"]["Poison"], .05)
        self.assertAlmostEqual(mix["bite/Poison"]["share"]["Poison"], 281 / 300)
        self.assertAlmostEqual(mix["bite/Unblockable"]["share"]["Poison"], .03)
        exported = report.insights(a, [], [], 1)["off"]["Serpent"][0]["mix"]
        self.assertEqual(exported["bite/Poison"]["n"], 2, "a switch needs no ten-ripple wait")
        self.assertEqual(exported["bite/Poison"]["share"]["Poison"], .937)
        # A class cannot inherit the Serpent's switches merely by holding the same name.
        a["data"]["wades"][0]["class"] = "Magi"
        self.assertEqual(set(stats.offence(a["data"])["Magi"][0]["mix"]), {"base"})

    def test_attack_mix_excludes_partial_and_uncounted_ripples(self):
        data = {"wades": [{"id": 1, "class": "Serpent", "last_ripple": 4}], "kills": [],
                "boons": [{"wade": 1, "ripple": 1, "boon": "Toxicologist"}],
                "ripples": [{"wade": 1, "ripple": n, "sec": 100, "partial": int(n == 2)} for n in range(1, 5)],
                "offence": [dict(self.data["offence"][0], wade=1, ripple=n, atk=1 if n < 3 else 0,
                                 cdmg=0, pdmg=100 if n < 3 else 0, passive=100 if n == 3 else 0,
                                 types=json.dumps({"poison": 100}) if n < 3 else "{}",
                                 ptypes=json.dumps({"poison": 100}) if n == 3 else "{}") for n in range(1, 5)]}
        mix = stats.offence(data)["Serpent"][0]["mix"]["bite/Poison"]
        self.assertEqual(mix["n"], 1, "partial, passive-only without a cost line, and zero damage give no mix")
        self.assertEqual(mix["share"]["Poison"], 1)

    def test_lua_and_python_use_the_same_attack_switch_registry(self):
        path = os.path.join(os.path.dirname(__file__), "../src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/014_Boon_Advisor.lua")
        with open(path, encoding="utf-8") as f:
            source = f.read().split("local ATTACK_SWITCHES = {", 1)[1].split("\n}", 1)[0]
        parsed = {}
        for name, row in re.findall(r'\["([^"]+)"\]\s*=\s*\{([^}]+)\}', source):
            parsed[name] = dict(re.findall(r'(\w+)\s*=\s*"([^"]+)"', row))
        self.assertEqual(parsed, stats.ATTACK_SWITCHES, "a registry edit must reach the live and historical readers together")

    def test_warmarch_uses_the_proved_bard_refrain_switch(self):
        # basher/002 changes FLICK NOMOS to FLICK PAEAN with Warmarch and names its psychic damage.
        data = dict(self.data, wades=[dict(w, **{"class": "Bard"}) for w in self.data["wades"]],
                    boons=[{"wade": 2, "ripple": 1, "boon": "Warmarch"}])
        mix = stats.offence(data)["Bard"][0]["mix"]
        self.assertEqual(set(mix), {"base", "flick paean/Psychic"})
        self.assertEqual(mix["flick paean/Psychic"]["n"], 1)

    def test_the_boon_of_a_pick_comes_from_the_rounds_own_skip_reason(self):
        amap = stats.ability_map(self.data)["Magi"]
        self.assertEqual({b: v["picks"] for b, v in amap.items()},
                         {"Master of Four": ["masteroffour"], "Evocation of Fire": ["hellfumes"], "Evocation of Earth": ["quake"],
                          "Winter's Heart": ["deepfreeze"], "Aspect of Kkractle": ["elemental surge"], "Evocation of Water": ["flood"],
                          "Evocation of Air": ["gust"]}, "\"no heal (no Hot Springs boon)\" names no boon of bloodboil")

    def test_a_boon_that_adds_damage_to_one_ability_finds_its_pick_by_name_or_by_the_command_it_sends(self):
        lib = [{"boon": "Mindbreak", "description": "Your psionics shatter ability deals 500% increased damage."},     # the boon library
               {"boon": "Boon of the Lord Dragon", "description": "Your firelash deals 100% increased damage against denizens."}]
        # Modelled on D 5173 above (a Psion round, which our Magi logs do not have): the pick name, then a pick named otherwise.
        for what, sent in (("shatter", "queue addclearfull freestand psi shatter #"), ("big hit", "queue addclearfull freestand psi shatter #")):
            data = {"wades": [{"id": 1, "class": "Psion"}], "skips": [], "library": lib,
                    "decisions": [{"wade": 1, "sys": "basher", "kind": "pick", "what": what, "sent": sent},
                                  {"wade": 1, "sys": "basher", "kind": "pick", "what": "other", "sent": "queue addclearfull freestand psi weave #"}]}
            self.assertEqual(stats.ability_map(data), {"Psion": {"Mindbreak": {"picks": [what], "boost": 500}}}, what)

    def test_uses_a_ripple_a_minute_and_damage_share_of_each_pick_and_boon(self):
        a = stats.abilities(self.data)["Magi"]
        self.assertEqual((a["ripples"], a["rounds"]), (2, 7), "D 3 x3, D 5173, D 5174 x3: rounds count the repeats")
        q, h = a["picks"]["quake"], a["picks"]["horripilation"]
        self.assertEqual((q["per_ripple"], q["atk"], q["per_use"]), (0.5, 1, 41441.0))
        self.assertAlmostEqual(q["per_min"], 0.3)
        self.assertAlmostEqual(q["rounds"], 1 / 7)
        self.assertAlmostEqual(q["share"], 41441 / 69000)
        self.assertEqual((h["uses"], h["per_ripple"], h["atk"]), (2, 1.0, 6), "a use is one D record; D 5174's x3 are rounds, not uses")
        self.assertAlmostEqual(h["rounds"], 6 / 7)
        self.assertAlmostEqual(h["share"], 19559 / 69000)
        earth, air = a["boons"]["Evocation of Earth"], a["boons"]["Evocation of Air"]
        self.assertEqual((earth["held"], earth["ripples"], earth["per_ripple"]), (1, 2, 1.0))
        self.assertAlmostEqual(earth["per_min"], 0.6)
        self.assertEqual(report.ability_text(earth), "QUAKE 1.0 times a ripple while you held it (1 ripple), 0.6 a minute, 60% of our damage")
        self.assertEqual(report.ability_text(air), "never held in 2 recorded ripples: no count yet")
        self.assertEqual(report.ability_line(earth), "QUAKE: 1.0 uses a ripple while held (1)", "the boon screen: one short line")
        self.assertEqual(report.ability_line(air), "GUST: no count yet (never held in 2 ripples)")

    def test_the_export_for_the_boon_screen(self):
        a = stats.analyse(self.path)
        ins = report.insights(a, [], [], 1000)
        self.assertEqual(ins["off"]["Magi"][0]["atk"], 3.5)
        self.assertEqual(ins["off"]["Magi"][0]["p"], 0.143)
        self.assertEqual(ins["abil"]["Magi"]["Evocation of Earth"],
                         {"text": "QUAKE: 1.0 uses a ripple while held (1)", "share": 0.601, "picks": ["quake"]},
                         "a proc boon has no boost: the key is left out, never a null")
        nulls = []
        walk = lambda v, at: (v is None and nulls.append(at)) or (isinstance(v, dict) and [walk(x, at + "." + str(k)) for k, x in v.items()])             or (isinstance(v, list) and [walk(x, at + "[%d]" % i) for i, x in enumerate(v)])
        walk(ins, "insights")
        self.assertEqual(nulls, [], "Mudlet's yajl reads a JSON null as a userdata that is TRUE (review of v4.7.610)")
        self.assertEqual(ins["procs"], {"Magi": {"Evocation of Earth": "Evocation of Earth: 0.0% of our attacks (4)"}},
                         "Legacy fired but was not held: nothing to say of it; Earth's line (027) is counted, and none came in this ripple")
        html = report.hits_section(a)
        for text in ("Our hits", "3.5", "16x", "Evocation of Earth", "never held in 2 recorded ripples", "Not yet: each side needs 30"):
            self.assertIn(text, html)
        a["offence"], a["abilities"] = {}, {}
        self.assertIn("No ripple with our hits yet", report.hits_section(a))
        self.assertEqual(report.hits_export({}), {"off": {}, "boon_usage": {}}, "none recorded is said too: the screen tells it from an old file")


class CritAndProcs(unittest.TestCase):
    # The texts: mnemosyne/010_Boon_Seed.lua, and the boon library (.wades/wades.db, `mnem boonfill`).
    TEXT = {"Lady Luck's Legacy": "The memory of Luckbinder grants you 3% increased critical strike chance.",
            "Ogre's Defence": "You lose 2% critical strike chance, but you gain 10% resistance to all damage.",
            "Razor Clarity": "You deal 50% bonus damage and have 2% bonus critical chance while benefitting from the emulation clarity defence.",
            "Rat Catcher": "Extispicy is now permanent and grants an additional 2% critical strike chance.",
            "Legacy": "Your attacks have a 5% chance to invoke the dazzling charisma of the Great Bard, stunning all denizens in the location for 2 "
                      "seconds. This can only occur once every 5 seconds.",
            "Baron's Bro": "When you critically strike, there is a low chance that your attack will invoke Baron Balam Agab, summoning a squad of "
                           "ogre goons to lay waste to your enemies. This may only occur once every 20 seconds.",
            "Haskor's Bravado": "Your attacks have a 5% chance to afflict the target with recklessness. This may only occur every 5 seconds.",
            # quoted in the comment of denizen_attacks_misc_lines/026
            "Hammer and Nail": "While a sowulu rune is present, your attacks will cause damage to another random denizen in the location."}

    def test_crit_chance_reads_points_a_loss_and_a_condition(self):
        got = {b: stats.crit_chance(t) for b, t in self.TEXT.items() if b in ("Lady Luck's Legacy", "Ogre's Defence", "Razor Clarity", "Rat Catcher")}
        self.assertEqual(got, {"Lady Luck's Legacy": (3, None), "Ogre's Defence": (-2, None), "Razor Clarity": (2, "while"), "Rat Catcher": (2, None)})
        self.assertEqual(stats.crit_chance("You always critically strike."), (None, "always"))

    def crit_data(self, n):
        rips = [{"wade": 1, "ripple": r, "sec": 100, "partial": 0} for r in range(1, 2 * n + 1)]
        off = [{"wade": 1, "ripple": r, "atk": 10, "crit": 3 if r <= n else 4} for r in range(1, 2 * n + 1)]
        return {"wades": [{"id": 1, "class": "Magi", "last_ripple": 2 * n}], "ripples": rips, "offence": off,
                "boons": [{"wade": 1, "ripple": n + 1, "boon": "Lady Luck's Legacy"}],
                "library": [{"boon": b, "description": t} for b, t in self.TEXT.items()]}

    def test_the_crit_check_compares_both_readings_from_30_ripples_on_each_side(self):
        x = stats.crit_check(self.crit_data(30))[0]
        self.assertEqual((x["class"], x["without"], x["with"], x["c"], x["shown"]), ("Magi", 30, 30, 3.0, True))
        self.assertAlmostEqual(x["p0"], 0.3)
        self.assertAlmostEqual(x["p1"], 0.4)
        self.assertAlmostEqual(x["add"], 0.33, msg="+3 points")
        self.assertAlmostEqual(x["mul"], 0.309, msg="x1.03")
        self.assertFalse(stats.crit_check(self.crit_data(29))[0]["shown"])

    def proc_data(self):
        held = ("Legacy", "Baron's Bro", "Haskor's Bravado", "Hammer and Nail", "Lady Luck's Legacy")
        return {"wades": [{"id": 1, "class": "Magi", "last_ripple": 1}], "ripples": [{"wade": 1, "ripple": 1, "sec": 420, "partial": 0}],
                "offence": [{"wade": 1, "ripple": 1, "atk": 42, "crit": 3, "procs": '{"Cleave/Hammer and Nail": 43, "Legacy": 4}'}],
                "boons": [{"wade": 1, "ripple": 1, "boon": b} for b in held],
                "library": [{"boon": b, "description": t} for b, t in self.TEXT.items()]}

    def test_procs_per_attack_per_crit_and_per_minute_against_what_the_text_says(self):
        p = stats.procs(self.proc_data())["Magi"]
        self.assertEqual(sorted(p), ["Baron's Bro", "Hammer and Nail", "Haskor's Bravado", "Legacy"], "a crit chance is no proc")
        self.assertEqual(report.proc_text(p["Legacy"]), "fired 4 times in 42 attacks (9.5%; it says 5%, once in 5 s), 0.6 a minute, while held in 1 ripple")
        self.assertEqual(report.proc_text(p["Baron's Bro"]), "fired 0 times in 3 crits (0.0%; once in 20 s), 0.0 a minute, while held in 1 ripple")
        self.assertEqual(report.proc_text(p["Hammer and Nail"]), "fired 43 times in 42 attacks (102.4%), 6.1 a minute, while held in 1 ripple",
                         "the line of two boons goes to the one that we held")
        self.assertEqual((p["Haskor's Bravado"]["counted"], p["Haskor's Bravado"]["chance"], p["Haskor's Bravado"]["cooldown"]), (False, 5, 5))
        procs = report.hits_export({"procs": stats.procs(self.proc_data())})["procs"]["Magi"]
        self.assertEqual(sorted(procs), ["Baron's Bro", "Hammer and Nail", "Legacy"], "no trigger, no count: the screen says so itself")
        # The boon screen: one short line, the share of our attacks (or crits) and their number; the stated chance is in the report.
        self.assertEqual(procs, {"Legacy": "Legacy: 9.5% of our attacks (42)", "Baron's Bro": "Baron's Bro: 0.0% of our crits (3)",
                                 "Hammer and Nail": "Hammer and Nail: 102% of our attacks (42)"})
        none = dict(p["Legacy"], atk=0, rate=None)
        self.assertEqual(report.proc_line("Legacy", none), "Legacy: no count yet (no attack recorded while held)")

    def test_a_folder_gated_proc_counts_over_the_attacks_made_with_the_basher_on(self):
        data = self.proc_data()
        data["offence"][0]["nb"] = 2      # 2 of the 42 attacks made with the basher off: 021 and 026 saw none of them
        p = stats.procs(data)["Magi"]
        self.assertEqual((p["Legacy"]["atk"], p["Hammer and Nail"]["atk"], p["Haskor's Bravado"]["atk"]), (40, 40, 42))

    def test_an_inferred_proc_line_is_never_counted(self):
        data = self.proc_data()
        data["boons"].append({"wade": 1, "ripple": 1, "boon": "Evocation of Water"})
        data["offence"][0]["procs"] = '{"Evocation of Water": 1, "Legacy": 4}'     # a first-draft record of the inferred line
        p = stats.procs(data)["Magi"]["Evocation of Water"]
        self.assertFalse(p["counted"])
        self.assertNotIn("Evocation of Water", report.hits_export({"procs": stats.procs(data)})["procs"]["Magi"])
        with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src_new", "scripts", "levi_ataxia", "levi", "ataxia", "mnemosyne",
                               "020_Wade_Log.lua"), encoding="utf-8") as f:
            block = re.search(r"R\.PROC_UNCAPTURED = \{(.*?)\}\n", f.read(), re.S).group(1)
        self.assertEqual(sorted(re.findall(r'\["([^"]+)"\] =', block)), sorted(stats.PROC_UNCAPTURED))

    def test_fae_lapse_is_a_counted_proc_over_our_attacks(self):
        data = self.proc_data()
        data["boons"].append({"wade": 1, "ripple": 1, "boon": "Fae-Lapse"})
        data["library"].append({"boon": "Fae-Lapse", "description": "There is a 5% chance you give the denizen you are attacking amnesia. "
                                "This may only occur every 5 seconds."})
        data["offence"][0]["procs"] = '{"Fae-Lapse": 2}'
        p = stats.procs(data)["Magi"]["Fae-Lapse"]
        self.assertTrue(p["counted"])
        self.assertEqual((p["procs"], p["atk"], p["chance"], p["cooldown"]), (2, 42, 5, 5))
        self.assertEqual(report.hits_export({"procs": stats.procs(data)})["procs"]["Magi"]["Fae-Lapse"], "Fae-Lapse: 4.8% of our attacks (42)")

    def dodge_data(self, dodge=3):
        r = lambda n, d: {"wade": 1, "ripple": n, "sec": 100, "partial": 0, "dodge": d}
        return {"wades": [{"id": 1, "class": "Magi", "last_ripple": 3}], "ripples": [r(1, dodge), r(2, 1), dict(r(3, None))],
                "hits": [{"wade": 1, "ripple": 1, "mob": "a wyrm", "kind": "fire", "n": 60, "total": 1, "biggest": 1},
                         {"wade": 1, "ripple": 1, "mob": "not named", "kind": "cold", "n": 36, "total": 1, "biggest": 1},
                         {"wade": 1, "ripple": 2, "mob": "a wyrm", "kind": "fire", "n": 100, "total": 1, "biggest": 1},
                         {"wade": 1, "ripple": 3, "mob": "a wyrm", "kind": "fire", "n": 500, "total": 1, "biggest": 1}],
                "boons": [{"wade": 1, "ripple": n, "boon": "Oracle"} for n in (1, 2, 3)],
                "library": [{"boon": "Oracle", "description": "The Moon grants you the gift of foresight: attacks against you have a 3% chance "
                                                                "to fully miss."}]}

    def test_oracle_counts_dodges_against_the_attacks_that_came_at_us(self):
        d = stats.dodges(self.dodge_data())["Magi"]["Oracle"]
        # ripple 3 has no dodge counter (an older client): its 500 hits are not a base
        self.assertEqual((d["ripples"], d["dodges"], d["landed"], d["against"], d["chance"]), (2, 4, 196, 200, 3))
        self.assertAlmostEqual(d["rate"], 0.02)
        self.assertEqual(report.dodge_line("Oracle", d), "Oracle: dodged 4 of 200 hits and dodges (2.0%, 2 ripples)")
        self.assertEqual(report.hits_export({"dodges": {"Magi": {"Oracle": d}}})["procs"]["Magi"]["Oracle"],
                         "Oracle: dodged 4 of 200 hits and dodges (2.0%, 2 ripples)")
        self.assertNotIn("Oracle", stats.procs(self.dodge_data()).get("Magi", {}), "a dodge is not an on-attack proc")

    def test_oracle_with_no_hit_and_no_dodge_says_no_count(self):
        data = self.dodge_data(0)
        data["hits"], data["ripples"][1]["dodge"] = [], 0
        d = stats.dodges(data)["Magi"]["Oracle"]
        self.assertIsNone(d["rate"])
        self.assertEqual(report.dodge_line("Oracle", d), "Oracle: no count yet (no attack against us recorded while held)")

    def focus_data(self):
        r = lambda n, f, x: {"wade": 1, "ripple": n, "sec": 100, "partial": 0, "focus": f, "focusx": x}
        return {"wades": [{"id": 1, "class": "Magi", "last_ripple": 4}],
                "ripples": [r(1, 3, 0), r(2, 4, 0), r(3, 2, 2), r(4, None, None)],
                "boons": [{"wade": 1, "ripple": 3, "boon": "Sohtanate's Suffering"}], "hits": [], "library": []}

    def test_focus_rates_count_our_focus_and_the_extra_cures_while_the_boon_is_held(self):
        # ripple 4 is of an older client (focus null): left out. Ripples 1-3 hold 9 FOCUS; the boon is held from ripple 3 (2 FOCUS, 2 extra).
        c = stats.focus_rates(self.focus_data())["Magi"]
        self.assertEqual((c["ripples"], c["wades"], c["focus"], c["rate"]), (3, 1, 9, 3.0))
        self.assertEqual(c["boons"]["Sohtanate's Suffering"], {"ripples": 1, "focus": 2, "extra": 2})
        line = report.focus_line("Sohtanate's Suffering", c)
        self.assertEqual(line, "Sohtanate's Suffering: we FOCUS 3.0 times a ripple (9 in 3 ripples); it cured 2 more in 2 FOCUS while held")
        e = report.hits_export({"focus": {"Magi": c}})
        self.assertEqual(e["procs"]["Magi"]["Sohtanate's Suffering"], line)
        self.assertEqual(e["focus"], {"Magi": {"rate": 3.0, "n": 3, "w": 1, "x": {"Sohtanate's Suffering": {"focus": 2, "extra": 2}}}})

    def test_shield_rates_count_ripples_with_a_shield_pick_once_each(self):
        d = lambda w, rip, kind, sys="basher", what="shield": {"wade": w, "ripple": rip, "kind": kind, "sys": sys, "what": what}
        data = {"wades": [{"id": 1, "class": "Magi", "last_ripple": 3}, {"id": 2, "class": "Magi", "last_ripple": 1},
                          {"id": 3, "class": "Bard", "last_ripple": 1}],
                "ripples": [{"wade": 1, "ripple": n, "started": 10.0 * n} for n in (1, 2, 3)]
                + [{"wade": 2, "ripple": 1, "started": 50.0}, {"wade": 3, "ripple": 1, "started": 60.0}],
                "boons": [], "affixes": [],
                "decisions": [d(1, 1, "pick"), d(1, 1, "pick", "basher", "bloodshield"),   # two picks, one cell
                              d(1, 2, "hold"),                                              # a non-pick: in the denominator only
                              d(1, 3, "pick", "basher", "attack"),                          # a pick that is not a shield
                              d(2, 1, "pick", "danger", "last stand"),
                              d(3, 1, "hold")]}
        s = stats.shield_rates(data)
        self.assertEqual(s["Magi"], {"ripples": 4, "wades": 2, "used": 2, "rate": 0.5})
        self.assertEqual(s["Bard"], {"ripples": 1, "wades": 1, "used": 0, "rate": 0.0})
        e = report.hits_export({"shields": s})
        self.assertEqual(e["shields"]["Magi"], {"rate": 0.5, "n": 4, "w": 2, "u": 2})
        self.assertNotIn("shields", report.hits_export({}))

    def shield_data(self):
        d = lambda w, rip, kind="pick": {"wade": w, "ripple": rip, "kind": kind, "sys": "basher", "what": "shield"}
        return {"wades": [{"id": 1, "class": "Magi", "last_ripple": 4}, {"id": 2, "class": "Magi", "last_ripple": 3}],
                "ripples": [{"wade": 1, "ripple": n, "started": 100.0 * n} for n in (1, 2, 3, 4)]
                + [{"wade": 2, "ripple": n, "started": 1000.0 + n} for n in (1, 2, 3)],
                "boons": [], "affixes": [],
                "decisions": [d(1, 1), d(1, 2, "hold"), d(1, 3), d(1, 4), d(2, 1, "hold")]}

    def test_shield_rates_drop_a_wade_with_a_gap_and_cells_without_a_ripple_row(self):
        data = self.shield_data()
        self.assertEqual(stats.shield_rates(data)["Magi"], {"ripples": 5, "wades": 2, "used": 3, "rate": 0.6})
        data["ripples"] = [r for r in data["ripples"] if (r["wade"], r["ripple"]) != (1, 3)]    # wade 1: ripple 3 unrecorded, 4 after it
        self.assertEqual(stats.shield_rates(data)["Magi"], {"ripples": 1, "wades": 1, "used": 0, "rate": 0.0}, "wade 1 is dropped whole")
        data = self.shield_data()
        data["ripples"] = [r for r in data["ripples"] if (r["wade"], r["ripple"]) != (1, 4)]    # the last decision ripple has no row: also a gap
        self.assertEqual(stats.shield_rates(data)["Magi"], {"ripples": 1, "wades": 1, "used": 0, "rate": 0.0})
        data = self.shield_data()      # wade 194 of 2026-12-05: the row is there, but with no start (its decisions fold into the ripple before)
        data["ripples"][2]["started"] = None
        self.assertEqual(stats.shield_rates(data)["Magi"], {"ripples": 1, "wades": 1, "used": 0, "rate": 0.0}, "a row with no start is a gap")

    def test_shield_rates_leave_out_the_cells_where_a_shield_is_refused_by_design(self):
        data = self.shield_data()
        data["boons"] = [{"wade": 1, "ripple": 3, "boon": "Reckless Rage"}]        # held from ripple 3 to the last ripple (4)
        self.assertEqual(stats.shield_rates(data)["Magi"], {"ripples": 3, "wades": 2, "used": 1, "rate": 1 / 3})
        data = self.shield_data()
        data["affixes"] = [{"wade": 1, "ripple": 1, "affix": "Bravado"}, {"wade": 1, "ripple": 4, "affix": "Rimewrought"},
                           {"wade": 1, "ripple": 3, "affix": "Prey"}]
        self.assertEqual(stats.shield_rates(data)["Magi"], {"ripples": 3, "wades": 2, "used": 1, "rate": 1 / 3})

    def test_the_shield_picks_are_written_by_the_client(self):
        root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src_new", "scripts")
        text = ""
        for base, _, files in os.walk(root):
            for fn in files:
                if fn.endswith(".lua"):
                    with open(os.path.join(base, fn), encoding="utf-8", errors="replace") as f:
                        text += f.read()
        for sys_, what in sorted(stats.SHIELD_PICKS):
            writer = {"basher": r'why(?:Pick|Decide)\(\s*"%s"', "danger": r'whyDecide\(\s*"danger",\s*"%s"'}[sys_] % re.escape(what)
            self.assertTrue(re.search(writer, text), "no Lua writes the decision %s/%s" % (sys_, what))

    def test_focus_line_when_the_boon_was_never_held(self):
        d = self.focus_data()
        d["boons"] = []
        c = stats.focus_rates(d)["Magi"]
        self.assertEqual(report.focus_line("Sohtanate's Suffering", c),
                         "Sohtanate's Suffering: we FOCUS 3.0 times a ripple (9 in 3 ripples); never held in a recorded ripple")
        self.assertEqual(stats.focus_rates({"wades": d["wades"], "ripples": [d["ripples"][3]], "boons": [], "hits": [], "library": []}), {},
                         "no ripple with a counter: no row")

    def test_a_focus_count_goes_through_the_journal_and_the_database(self):
        rows = [{"t": TA, "e": "start"}, status(TA + 1, 1, go=False), rip(TA + 50, 1, sec=50, focus=2, focusx=1),
                rip(TA + 100, 1, sec=50, focus=1, focusx=0), status(TA + 101, 2), rip(TA + 200, 2), {"t": TA + 201, "e": "end", "n": 2}]
        with tempfile.TemporaryDirectory() as d:
            p = os.path.join(d, "wades.db")
            with contextlib.redirect_stdout(io.StringIO()):
                db.write_db(p, db.journal_wades(rows), {}, [], {})
            c = sqlite3.connect(p)
            got = c.execute("select ripple, focus, focusx from ripples order by ripple").fetchall()
            c.close()
        self.assertEqual(got, [(1, 3, 1), (2, None, None)], "two rows of one ripple add up; a row of an older client has none")

    def test_the_legacy_views_are_derived_from_the_client_registry(self):
        from check_boon_lines import read_registry, ROOT
        table, _ = read_registry(ROOT)
        for kind, view in (("proc", stats.PROC_COUNTED), ("focus", stats.FOCUS_COUNTED), ("dodge", stats.DODGE_COUNTED)):
            self.assertEqual(sorted(b for b, row in table.items() if row["kind"] == kind), sorted(view))


class BoonLines(unittest.TestCase):
    def test_gate_checks_files_evidence_and_both_call_forms(self):
        from check_boon_lines import check, RECORDER
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / RECORDER).parent.mkdir(parents=True)
            registry = 'R.BOON_LINES = {\n  ["Boon"] = { trigger = "mnemosyne/001", kind = "kill" },\n}\nR.PROC_UNCAPTURED = {}\n'
            (root / RECORDER).write_text(registry, encoding="utf-8")
            trigger = root / "src_new/triggers/mnemosyne/001_Boon.lua"
            trigger.parent.mkdir(parents=True)
            body = '--[[mudlet\npatterns:\n- pattern: Captured game line.\n  type: 3\n]]--\nataxiaWades.onProc("Boon")\n'
            trigger.write_text(body, encoding="utf-8")
            raw = root / "kb/raw/capture.txt"
            raw.parent.mkdir(parents=True)
            raw.write_text("12:00:00.000 Captured game line.\n", encoding="utf-8")
            self.assertEqual(check(root)[0], [])
            trigger.write_text(body.replace('ataxiaWades.onProc("Boon")', 'pcall(ataxiaWades.onProc, "Unknown")'), encoding="utf-8")
            self.assertTrue(any("Unknown is not in BOON_LINES" in e for e in check(root)[0]))
            trigger.write_text(body + '-- ataxiaWades.onProc("Unknown")\n', encoding="utf-8")
            self.assertEqual(check(root)[0], [], "comments are not callers")
            raw.write_text("A different line.\n", encoding="utf-8")
            self.assertTrue(any("no kb/raw capture" in e for e in check(root)[0]))
            (root / RECORDER).write_text(registry.replace('R.PROC_UNCAPTURED = {}', 'R.PROC_UNCAPTURED = { ["Boon"] = "mnemosyne/001" }'), encoding="utf-8")
            errors, uncaptured, evidence = check(root)
            self.assertEqual(errors, []); self.assertEqual(uncaptured, {"Boon": "mnemosyne/001"})
            self.assertEqual(evidence, {})
            trigger.unlink()
            self.assertTrue(any("expected one trigger file" in e for e in check(root)[0]))

    def test_registry_matches_the_client_including_paths_and_kinds(self):
        from check_boon_lines import read_registry, ROOT
        table, uncaptured = read_registry(ROOT)
        self.assertEqual(table, stats.BOON_LINES)
        self.assertEqual(set(uncaptured), set(stats.PROC_UNCAPTURED))

    def test_gate_rejects_broken_registered_triggers_in_a_copy(self):
        from check_boon_lines import check, ROOT
        import shutil
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            shutil.copytree(ROOT / "src_new/triggers", root / "src_new/triggers")
            source = Path("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/020_Wade_Log.lua")
            (root / source).parent.mkdir(parents=True)
            shutil.copyfile(ROOT / source, root / source)
            # A compact raw corpus with every line the real gate found.
            errors, uncaptured, evidence = check(ROOT)
            self.assertEqual(errors, [])
            (root / "kb/raw").mkdir(parents=True)
            (root / "kb/raw/fixture.txt").write_text("\n".join(evidence.values()), encoding="utf-8")
            path = root / "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/133_Master_Of_Harmony.lua"
            body = path.read_text(encoding="utf-8")
            path.write_text(body.replace('onProc("Master of Harmony")', 'onProc("Unknown Boon")'), encoding="utf-8")
            errors, _, _ = check(root)
            self.assertTrue(any("Unknown Boon" in error and "not in BOON_LINES" in error for error in errors), errors)
            path.write_text(body.replace("isActive: 'yes'", "isActive: 'no'"), encoding="utf-8")
            errors, _, _ = check(root)
            self.assertTrue(any("Master of Harmony: registered trigger is inactive" in e for e in errors), errors)
            path.write_text(body, encoding="utf-8")

            path = root / "src_new/triggers/levi_ataxia/for_levi/leviticus/highlighting/080_Focus_Extra_Cure.lua"
            body = path.read_text(encoding="utf-8")
            call = 'if ataxiaWades and ataxiaWades.onFocusExtra then pcall(ataxiaWades.onFocusExtra) end'
            self.assertIn(call, body)
            for replacement in ("", "ataxiaWades.onFocus()", "ataxiaWades.onRevel()"):
                with self.subTest(replacement=replacement):
                    path.write_text(body.replace(call, replacement), encoding="utf-8")
                    errors, _, _ = check(root)
                    self.assertIn("Sohtanate's Suffering: registry trigger does not call its counter", errors)
            path.write_text(body, encoding="utf-8")
            self.assertEqual(check(root)[0], [])

    def test_lines_are_per_held_ripple_and_keep_the_kill_denominator(self):
        data = {"wades": [{"id": 1, "class": "Magi", "last_ripple": 5}],
                "ripples": [{"wade": 1, "ripple": n, "sec": 20, "kills": k, "partial": int(n == 5)}
                            for n, k in ((1, 100), (2, 6), (3, 4), (4, 90), (5, 80))],
                "boons": [{"wade": 1, "ripple": 2, "boon": "Tireless"}], "library": [],
                "offence": [{"wade": 1, "ripple": n, "atk": 0, "passive": 100, "crit": 0,
                             "procs": json.dumps({"Tireless": count} if count is not None else {})}
                            for n, count in ((1, 99), (2, 3), (3, 0), (4, None), (5, 80))]}
        got = stats.boon_lines(data)["Magi"]["Tireless"]
        self.assertEqual((got["lines"], got["ripples"], got["kills"], got["rate"], got["kills_per_ripple"]), (3, 2, 10, 1.5, 5))
        expected = "Tireless: 1.50 a ripple held (5.00 kills a ripple)"
        self.assertEqual(report.boon_line("Tireless", got), expected)
        self.assertEqual(report.hits_export({"boon_lines": {"Magi": {"Tireless": got}}})["procs"]["Magi"]["Tireless"], expected)
        self.assertIn(expected, report.hits_section({"boon_lines": {"Magi": {"Tireless": got}}}))
        # Give procs a recorded attack row, so its kind filter actually runs.
        data["offence"][1].update(atk=10, passive=0)
        self.assertIn((1, 2), stats.recorded(data)[0])
        self.assertNotIn("Tireless", stats.procs(data).get("Magi", {}))

    def test_merged_pieces_require_each_line_counter_in_every_nonempty_piece(self):
        for old_out in ({}, {"out": dict(OUT_A, procs={})}):
            for old_first in (True, False):
                with self.subTest(old_out=old_out, old_first=old_first):
                    counted = {"out": dict(OUT_A, procs={"Tireless": 1, "Miracle": 2, "Legacy": 3})}
                    pieces = [old_out, counted] if old_first else [counted, old_out]
                    rows = [{"t": TA, "e": "start"},
                            {"t": TA + 0.5, "e": "claim", "at": 0, "b": "Tireless", "ok": True},
                            status(TA + 1, 1), rip(TA + 50, 1, nk=10, **pieces[0]),
                            rip(TA + 100, 1, nk=2, **pieces[1]),
                            # A later counted piece must not restore missing keys.
                            rip(TA + 150, 1, nk=1, **counted),
                            status(TA + 151, 2),
                            rip(TA + 200, 2, nk=3, **counted),
                            rip(TA + 250, 2, nk=4, out=dict(OUT_A, procs={"Tireless": 0})),
                            # An empty reimport at the boon screen does not invalidate coverage.
                            rip(TA + 251, 2, partial=True, waves=0, nk=0, din=0),
                            {"t": TA + 252, "e": "end", "n": 2}]
                    with tempfile.TemporaryDirectory() as folder:
                        data = stats.load(make_db(folder, rows))
                    outs = {o["ripple"]: json.loads(o["procs"]) for o in data["offence"]}
                    self.assertNotIn("Tireless", outs[1])
                    self.assertNotIn("Miracle", outs[1])
                    self.assertEqual(outs[1]["Legacy"], 6, "attack procs retain their existing merge rule")
                    self.assertEqual(outs[2]["Tireless"], 1, "an explicit zero is counted")
                    self.assertNotIn("Miracle", outs[2], "coverage is tracked per boon")
                    got = stats.boon_lines(data)["Magi"]["Tireless"]
                    self.assertEqual((got["lines"], got["ripples"], got["kills"]), (1, 1, 7))

    def test_revel_keeps_its_cure_details_and_adds_lines_per_ripple_with_kills(self):
        data = {"wades": [{"id": 1, "class": "Magi", "last_ripple": 1}],
                "ripples": [{"wade": 1, "ripple": 1, "sec": 20, "partial": 0, "kills": 3,
                             "revel_lines": 2, "revel_cured": 1, "revel_none": 1}],
                "boons": [{"wade": 1, "ripple": 1, "boon": "Revel in Slaughter"}], "affs": []}
        row = stats.revel_rates(data)["Magi"]
        expected = "Revel in Slaughter: 2.00 a ripple held (3.00 kills a ripple)"
        self.assertIn(expected, report.revel_lines(row))
        self.assertIn("Revel lines with no paired cure: 1 of 2", report.revel_lines(row))

    def test_new_line_counters_survive_the_real_importer_without_attack_costs(self):
        zero = dict(OUT_A, atk=0, eq=0, pdmg=0, dmg={}, pas={"cold": 200}, pk={}, procs={"Tireless": 0})
        fired = dict(zero, procs={"Tireless": 2})
        rows = [{"t": TA, "e": "start"}, {"t": TA + 0.5, "e": "claim", "at": 0, "b": "Tireless", "ok": True},
                status(TA + 1, 1), rip(TA + 100, 1, sec=99, nk=3, out=fired),
                status(TA + 101, 2), rip(TA + 200, 2, sec=99, nk=1, out=zero),
                status(TA + 201, 3), rip(TA + 300, 3, sec=99, nk=9, out=OUT_A),
                {"t": TA + 301, "e": "end", "n": 3}]
        with tempfile.TemporaryDirectory() as folder:
            path = make_db(folder, rows)
            data = stats.load(path)
            self.assertNotIn((1, 1), stats.recorded(data)[0])
            got = stats.boon_lines(data)["Magi"]["Tireless"]
            self.assertEqual((got["ripples"], got["lines"], got["kills"]), (2, 2, 4))
            self.assertEqual(report.hits_export(stats.analyse(path))["procs"]["Magi"]["Tireless"],
                             "Tireless: 1.00 a ripple held (2.00 kills a ripple)")


class Revel(unittest.TestCase):
    BOON = "Revel in Slaughter"

    def journal(self):
        def counted(lines=0, cured=0, none=0, **affs):
            return {"lines": lines, "cured": cured, "none": none, "affs": affs}
        # Ripple 1 predates the claim. Ripple 4 is old, 5 partial, and 6 has mixed coverage.
        return [{"t": TA, "e": "start"}, status(TA + 1, 1),
                rip(TA + 100, 1, revel=counted(8, 8, lethargy=8), aff={"lethargy": [100, 0, 2]}),
                {"t": TA + 101, "e": "claim", "n": 2, "at": 1, "b": self.BOON, "ok": True},
                status(TA + 102, 2), rip(TA + 150, 2, sec=48, revel=counted(2, 2, lethargy=2), aff={"lethargy": [6, 4, 2]}),
                rip(TA + 200, 2, sec=50, revel=counted(2, 1, 1, asthma=1), aff={"asthma": [6, 0, 2]}),
                status(TA + 201, 3), rip(TA + 300, 3, revel=counted()),
                status(TA + 301, 4), rip(TA + 400, 4, aff={"asthma": [90, 0, 2]}),
                status(TA + 401, 5), rip(TA + 500, 5, partial=True, revel=counted(1, 1, asthma=1)),
                status(TA + 501, 6), rip(TA + 550, 6, sec=49, aff={"asthma": [80, 0, 2]}),
                rip(TA + 600, 6, sec=50, revel=counted(1, 1, asthma=1)),
                {"t": TA + 601, "e": "end", "n": 6}]

    def build(self, folder):
        # Read real JSONL before joining and writing, including an old row with no revel key.
        path = os.path.join(folder, "revel.jsonl")
        with open(path, "w", encoding="utf-8") as f:
            for row in self.journal():
                f.write(json.dumps(row) + "\n")
        rows, bad = db.read_journal(folder)
        self.assertEqual(bad, 0)
        return make_db(folder, rows)

    def test_import_new_old_and_mixed_ripple_records(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.build(folder)
            with contextlib.closing(sqlite3.connect(path)) as con, con:
                self.assertEqual(con.execute("select ripple, revel_lines, revel_cured, revel_none from ripples order by ripple").fetchall(),
                                 [(1, 8, 8, 0), (2, 4, 3, 1), (3, 0, 0, 0), (4, None, None, None), (5, 1, 1, 0), (6, None, None, None)])
                self.assertEqual(con.execute("select aff, n from revel where ripple=2 order by aff").fetchall(), [("asthma", 1), ("lethargy", 2)])
                self.assertEqual(con.execute("select count(*) from revel where ripple in (4, 6)").fetchone()[0], 0)

    def test_migration_preserves_an_old_database_and_is_repeatable(self):
        with contextlib.closing(sqlite3.connect(":memory:")) as con, con:
            con.execute("create table ripples(wade int, ripple int, sec real, primary key(wade, ripple))")
            con.execute("insert into ripples values(7, 4, 100)")
            db.migrate_revel(con)
            db.migrate_revel(con)
            self.assertEqual(con.execute("select wade, ripple, sec, revel_lines, revel_cured, revel_none from ripples").fetchall(),
                             [(7, 4, 100, None, None, None)])
            self.assertEqual(con.execute("select * from revel").fetchall(), [])

    def test_unnumbered_revel_row_after_a_boon_screen_does_not_abort_build(self):
        unnumbered = rip(TA + 103, None, revel={"lines": 1, "cured": 1, "none": 0, "affs": {"asthma": 1}})
        del unnumbered["n"]
        rows = [{"t": TA, "e": "start"}, status(TA + 1, 4), rip(TA + 100, 4),
                status(TA + 101, 5, go=False), unnumbered]
        with tempfile.TemporaryDirectory() as folder:
            path = make_db(folder, rows)
            with contextlib.closing(sqlite3.connect(path)) as con:
                self.assertEqual(con.execute("select last_ripple from wades").fetchall(), [(4,)])
                self.assertEqual(con.execute("select ripple from ripples").fetchall(), [(4,)])
                self.assertEqual(con.execute("select * from revel").fetchall(), [])

    def test_migrate_cli_out_preserves_old_rows_and_is_repeatable(self):
        with tempfile.TemporaryDirectory(prefix="revel migrate ") as folder:
            path = os.path.join(folder, "wades.db")
            with contextlib.closing(sqlite3.connect(path)) as con, con:
                con.execute("create table ripples(wade int, ripple int, sec real, primary key(wade, ripple))")
                con.execute("insert into ripples values(7, 4, 100)")
            for _ in range(2):
                done = subprocess.run([sys.executable, "-B", db.__file__, "migrate", "--out", folder],
                                      capture_output=True, text=True)
                self.assertEqual(done.returncode, 0, done.stdout + done.stderr)
                self.assertIn("Revel schema ready; old counters remain unknown.", done.stdout)
            with contextlib.closing(sqlite3.connect(path)) as con:
                self.assertEqual(con.execute("select wade, ripple, sec, revel_lines, revel_cured, revel_none from ripples").fetchall(),
                                 [(7, 4, 100, None, None, None)])
                self.assertEqual(con.execute("select * from revel").fetchall(), [])

    def test_report_and_insights_use_the_same_held_ripples_for_cures_and_landed(self):
        with tempfile.TemporaryDirectory() as folder:
            a = stats.analyse(self.build(folder))
        r = a["revel"]["Magi"]
        self.assertEqual((r["ripples"], r["wades"], r["cured"], r["landed"], r["none"], r["lines"]), (2, 1, 3, 12, 1, 4))
        self.assertEqual((r["rate"], r["share"]), (1.5, 0.25))
        self.assertEqual([(x["aff"], x["n"], x["ripples"], x["share"]) for x in r["affs"]],
                         [("lethargy", 2, 1, 0.5), ("asthma", 1, 1, 0.5)])
        self.assertEqual(r["by_wade"][0]["cured"], 3)
        summary = "cured 3 of 12 afflictions landed (25%) in 2 ripples"
        screen = report.insights(a, [], [], TA)["procs"]["Magi"][self.BOON]
        for text in ("1.50 cures per ripple held (2)", summary, "lethargy: 50% of ripples (2); 2 cures", "Revel lines with no paired cure: 1 of 4"):
            self.assertIn(text, screen)
            self.assertIn(text, report.page(a, [], "", TA))
        self.assertNotIn("kills with no paired cure", screen.lower())
        self.assertNotIn("kills with no paired cure", report.page(a, [], "", TA).lower())

    def test_zero_landed_has_no_invented_percentage_and_old_database_reads_without_migration(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.build(folder)
            with contextlib.closing(sqlite3.connect(path)) as con, con:
                con.execute("delete from affs")
            a = stats.analyse(path)
            self.assertIsNone(a["revel"]["Magi"]["share"])
            self.assertIn("cured 3; no afflictions landed in 2 ripples", report.hits_export(a)["procs"]["Magi"][self.BOON])
            with contextlib.closing(sqlite3.connect(path)) as con, con:
                con.execute("drop table revel")
                for col in ("revel_lines", "revel_cured", "revel_none"):
                    con.execute("alter table ripples drop column " + col)
            a = stats.analyse(path)
            self.assertEqual(a["revel"], {})
            self.assertIn("Revel in Slaughter: no data yet", report.page(a, [], "", TA))

    def test_revel_statistics_are_for_the_current_season(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.build(folder)
            with contextlib.closing(sqlite3.connect(path)) as con, con:
                con.execute("insert into wades(id, class, first_ripple, last_ripple, end_reason, season) values(2, 'Magi', 1, 1, 'open', 3)")
            a = stats.analyse(path)
        self.assertEqual(a["revel"], {})


class ResourcePools(unittest.TestCase):
    def test_vr6_zero_combat_zero_kill_ripples_do_not_enter_pool_statistics(self):
        empty = self.measured(kills=0, wp=0, ep=0)
        for pool in empty["pools"].values():
            pool["observed"] = 0
        for ending in ("pause", "end", "left"):
            with self.subTest(ending=ending), tempfile.TemporaryDirectory() as folder:
                rows = [status(TA, 1), rip(TA + 1, 1, cbt=0, nk=0, waves=1, done=False, **empty),
                        {"e": ending, "n": 1, "t": TA + 2}]
                self.assertEqual(stats.analyse(make_db(folder, rows))["resources"], {})
        # Either combat time or kills is enough. The test does not exclude real fights without kills.
        for combat, kills in ((1, 0), (0, 1)):
            with self.subTest(combat=combat, kills=kills), tempfile.TemporaryDirectory() as folder:
                rows = [status(TA, 1), rip(TA + 1, 1, cbt=combat, nk=kills, **self.measured(kills=kills))]
                self.assertEqual(stats.analyse(make_db(folder, rows))["resources"]["Magi"]["mp"]["ripples"], 1)

    @staticmethod
    def measured(minimum=100, below=0, wp=1, ep=4, kills=2):
        return {"pools": {p: {"min": minimum, "low": minimum < 90, "below90": below, "observed": 80}
                          for p in ("mp", "wp", "ep")},
                "tireless": {"wp": wp, "ep": ep, "kills": kills, "wpKills": kills, "epKills": kills},
                "thirst": {"deficit": 12, "kills": kills}}

    def journal(self):
        return [status(TA, 1), rip(TA + 100, 1, **self.measured(80, 12)),
                status(TA + 101, 2), rip(TA + 200, 2, **self.measured(100, 0, wp=0, ep=0)),
                status(TA + 201, 3), rip(TA + 300, 3),  # old coverage
                status(TA + 301, 4), rip(TA + 350, 4, **self.measured()), rip(TA + 400, 4),
                status(TA + 401, 5), rip(TA + 500, 5, partial=True, **self.measured()),
                {"e": "end", "n": 5, "t": TA + 501}]

    def test_resources_roundtrip_old_jsonl_mixed_coverage_and_report(self):
        with tempfile.TemporaryDirectory() as folder:
            source = os.path.join(folder, "resources.jsonl")
            with open(source, "w", encoding="utf-8") as f:
                f.writelines(json.dumps(r) + "\n" for r in self.journal())
            rows, bad = db.read_journal(folder)
            self.assertEqual(bad, 0)
            a = stats.analyse(make_db(folder, rows))
        p = a["resources"]["Magi"]["wp"]
        self.assertEqual((p["ripples"], p["below_share"], p["median_min"], p["below90_per_ripple"]), (2, .5, 90, 6))
        self.assertEqual((p["refill_kills"], p["useful_per_kill"], p["useful_per_ripple"]), (4, .25, .5))
        self.assertEqual((p["potential_per_kill"], p["waste_per_kill"], p["waste_per_ripple"]), (2, 1.75, 3.5))
        ins = report.insights(a, [], [], TA)
        self.assertEqual(ins["resources"]["Magi"]["wp"]["refill_kills"], 4)
        self.assertIn("willpower: below 90% in 50% of ripples (2)", report.page(a, [], "", TA))
        self.assertNotIn("useful_per_kill", a["resources"]["Magi"]["mp"])
        self.assertEqual(a["resources"]["Magi"]["mp"]["deficit_per_kill"], 6)

    def test_migration_is_idempotent_and_old_data_stays_unknown(self):
        with tempfile.TemporaryDirectory() as folder:
            path = make_db(folder, [status(TA, 1), rip(TA + 100, 1)])
            with contextlib.closing(sqlite3.connect(path)) as con, con:
                con.execute("drop table resources"); con.execute("drop table claim_pools")
            self.assertEqual(stats.analyse(path)["resources"], {})
            with contextlib.closing(sqlite3.connect(path)) as con, con:
                before = con.execute("select * from ripples").fetchall()
                db.migrate_resources(con); db.migrate_resources(con)
                self.assertEqual(con.execute("select * from ripples").fetchall(), before)
                self.assertEqual(con.execute("select count(*) from resources").fetchone()[0], 0)
            self.assertIn("Resource pools: no data yet", report.page(stats.analyse(path), [], "", TA))

    def test_joined_pieces_add_time_and_kills_take_minimum_and_keep_class_separate(self):
        rows = [status(TA, 1), rip(TA + 50, 1, **self.measured(89.99, 10)),
                rip(TA + 100, 1, **self.measured(70, 20)), {"e": "end", "n": 1, "t": TA + 101},
                status(TA + 102, 1, who=dict(WHO, **{"class": "Serpent"})), rip(TA + 202, 1, **self.measured())]
        with tempfile.TemporaryDirectory() as folder:
            a = stats.analyse(make_db(folder, rows))
        self.assertEqual(a["resources"]["Magi"]["wp"]["median_min"], 70)
        self.assertEqual(a["resources"]["Magi"]["wp"]["below90_per_ripple"], 30)
        self.assertEqual(a["resources"]["Serpent"]["wp"]["below_share"], 0)

    def test_missing_pool_and_missing_kill_samples_do_not_mean_zero_refill(self):
        row = self.measured()
        row["pools"]["wp"]["missing"] = True
        row["tireless"]["epKills"] = 0
        with tempfile.TemporaryDirectory() as folder:
            a = stats.analyse(make_db(folder, [status(TA, 1), rip(TA + 100, 1, **row)]))
        self.assertNotIn("wp", a["resources"]["Magi"])
        self.assertIsNone(a["resources"]["Magi"]["ep"]["useful_per_kill"])


class StatPoolClaims(unittest.TestCase):
    def test_vr5_report_names_the_stat_for_each_pool(self):
        a = {"stat_pools": {"Magi": {"Providence": {"stats": {"strength": 4, "constitution": 4, "intelligence": 4},
             "pools": {"maxhp": {"per_point": 200, "claims": 1}, "maxmp": {"per_point": 100, "claims": 1}}}}}}
        html = report.resource_section(a)
        self.assertIn("<td>constitution</td><td>maxhp</td>", html)
        self.assertIn("<td>intelligence</td><td>maxmp</td>", html)
        self.assertNotIn("each listed stat together", html)

    def test_vr5_each_pool_uses_its_own_signed_stat_amount(self):
        rows = [status(TA, 1), self.claim(TA + 1, "Meathead", hp=500),
                self.claim(TA + 4, "Sprightly", hp=500),
                self.claim(TA + 7, "Elusive Foolery", hp=-200, mp=999),
                self.claim(TA + 10, "Providence", hp=800, mp=400),
                self.claim(TA + 13, "Wisdom of Aeloratha", hp=400, mp=200),
                self.claim(TA + 16, "Elder Wisdom", hp=500, mp=120)]
        with tempfile.TemporaryDirectory() as folder:
            c = stats.analyse(make_db(folder, rows))["stat_pools"]["Magi"]
        self.assertNotIn("Meathead", c)
        self.assertNotIn("Sprightly", c)
        self.assertEqual(c["Elusive Foolery"]["stats"], {"dexterity": 2, "constitution": -1})
        self.assertEqual(c["Elusive Foolery"]["pools"]["maxhp"]["per_point"], 200)
        self.assertEqual(set(c["Elusive Foolery"]["pools"]), {"maxhp", "maxep"})
        for name in ("Providence", "Wisdom of Aeloratha"):
            self.assertEqual(c[name]["pools"]["maxhp"]["per_point"], 200)
            self.assertEqual(c[name]["pools"]["maxmp"]["per_point"], 100)
            self.assertNotIn("maxwp", c[name]["pools"])
        self.assertEqual(set(c["Elder Wisdom"]["pools"]), {"maxmp"})
        # A mixed increment is valid per pool; a zero constitution echo must not select health.
        catalogue = {"Mixed": {"stats": {"constitution": 1, "intelligence": 1},
                               "echo_stats": {"constitution": 1, "intelligence": 2}}}
        with mock.patch.object(stats, "stat_boons", return_value=catalogue), tempfile.TemporaryDirectory() as folder:
            c = stats.analyse(make_db(folder, [status(TA, 1), self.claim(TA + 1, "(ECHO) Mixed", hp=999, mp=100)]))
        self.assertEqual(c["stat_pools"]["Magi"]["Mixed"]["pools"], {"maxmp": {"per_point": 100, "claims": 1}})

    @staticmethod
    def claim(t, boon, hp=200, mp=0, dt=.5, **kw):
        before = {"maxhp": 16000, "maxmp": 8000, "maxwp": 30000, "maxep": 40000}
        return dict({"e": "claim_pools", "n": 1, "t": t + dt, "claim_t": t, "before_t": t,
                     "b": boon, "class": "Magi", "dt": dt, "before": before,
                     "after": dict(before, maxhp=16000 + hp, maxmp=8000 + mp)}, **kw)

    def test_stat_claims_are_measured_per_point_per_boon_and_class_with_two_second_limit(self):
        rows = [status(TA, 1), self.claim(TA + 1, "Indomitable", hp=200),
                self.claim(TA + 4, "(ECHO) Indomitable", hp=300),
                self.claim(TA + 7, "Indomitable", hp=9999, dt=2.01),
                self.claim(TA + 10, "Indomitable", hp=9999, reason="overlapping claims"),
                self.claim(TA + 13, "Elder Wisdom", hp=0, mp=120),
                self.claim(TA + 16, "Strength of Lessers", hp=1000),
                self.claim(TA + 19, "Indomitable", hp=80, **{"class": "Serpent"}),
                self.claim(TA + 22, "Providence", hp=800, mp=400), rip(TA + 100, 1)]
        with tempfile.TemporaryDirectory() as folder:
            a = stats.analyse(make_db(folder, rows))
        c = a["stat_pools"]["Magi"]
        # Echo text says two points total, replacing the held one: one additional point.
        self.assertEqual(c["Indomitable"]["pools"]["maxhp"], {"per_point": 250, "claims": 2})
        self.assertEqual(c["Strength of Lessers"]["pools"]["maxhp"]["per_point"], 200)
        self.assertEqual(c["Elder Wisdom"]["pools"]["maxmp"]["per_point"], 120)
        self.assertEqual(c["Providence"]["pools"]["maxhp"]["per_point"], 200)
        self.assertEqual(a["stat_pools"]["Serpent"]["Indomitable"]["pools"]["maxhp"]["per_point"], 80)
        self.assertEqual(report.insights(a, [], [], TA)["stat_pools"], a["stat_pools"])
        self.assertIn("within 2 s", report.page(a, [], "", TA))

    def test_all_positive_stat_boons_in_the_seed_have_points_without_invented_health(self):
        expected = {"Earthen Weights", "Elder Wisdom", "Fury of Ages", "Good Jera", "Heroic Strength", "Indomitable",
                    "Meathead", "Offspring's Error", "Poindexter", "Providence", "Rose of Pain", "Serpentine",
                    "Snowflake", "Strength of Lessers", "Sprightly", "Elusive Foolery", "Wisdom of Aeloratha"}
        catalogue = stats.stat_boons()
        self.assertEqual(set(catalogue), expected)
        self.assertEqual(catalogue["Good Jera"]["stats"], {"strength": 1, "constitution": 1})
        self.assertEqual(catalogue["Wisdom of Aeloratha"]["stats"], {"constitution": 2, "intelligence": 2})


class AdvisorUsage(unittest.TestCase):
    def data(self):
        return {"wades": [dict(id=1, **{"class": "Serpent"}, first_ripple=1, last_ripple=3, end_reason="death"),
                          dict(id=2, **{"class": "Magi"}, first_ripple=1, last_ripple=2, end_reason="death")],
                "ripples": [dict(wade=1, ripple=n, sec=120, partial=0) for n in range(1, 4)]
                           + [dict(wade=2, ripple=1, sec=120, partial=0)],
                "boons": [{"wade": 1, "ripple": 2, "boon": "Fae-Lapse"},
                          {"wade": 1, "ripple": 2, "boon": "Sprightly"},
                          {"wade": 1, "ripple": 2, "boon": "Maklak's Promise"}],
                "offence": [dict(wade=1, ripple=n, atk=72, passive=0, fight=108,
                                 procs=json.dumps({"Fae-Lapse": 3 if n == 2 else 0})) for n in range(1, 4)],
                "hits": [dict(wade=1, ripple=n, n=107) for n in range(1, 4)]
                        + [dict(wade=2, ripple=1, n=20)],
                "offers": [dict(wade=1, ripple=1, screen=0, boon="Ogre's Strike"),
                           dict(wade=1, ripple=1, screen=0, boon="Ogre's Speed"),
                           dict(wade=2, ripple=1, screen=0, boon="Ogre's Strike")],
                "decisions": []}

    def test_denial_pairs_hits_and_attacks_and_starts_at_the_claim(self):
        data = self.data()
        row = stats.advisor_usage(data)["Serpent"]["denial"]
        self.assertEqual((row["n"], row["atk"], row["hits"], row["interval"]), (3, 72, 107, 1.5))
        self.assertEqual((row["held_n"], row["held_procs"], row["held_hits"]), (2, 3, 214))
        data["ripples"][2]["partial"] = 1
        data["offence"][1]["procs"] = None
        self.assertEqual(stats.advisor_usage(data)["Serpent"]["denial"]["held_n"], 0)

    def test_stat_hits_use_recorded_hit_cells_by_class_and_do_not_fill_missing_cells_with_zero(self):
        data = self.data()
        data["hits"] = [r for r in data["hits"] if (r["wade"], r["ripple"]) != (1, 3)]
        row = stats.advisor_usage(data)["Serpent"]["stat_hits"]["Sprightly"]
        self.assertEqual(row, {"with": {"n": 1, "hits": 107}, "without": {"n": 1, "hits": 107}})
        self.assertEqual(stats.advisor_usage(data)["Magi"]["stat_hits"]["Sprightly"]["with"]["n"], 0)

    def test_offer_denominator_is_screens_and_class_rate_starts_at_500(self):
        data = self.data()
        row = stats.advisor_usage(data)["Serpent"]["combo"]
        self.assertEqual((row["screens"], row["offers"]["Ogre's Strike"], row["basis"]), (2, 2, "all classes"))
        self.assertEqual(row["remaining"], {"1": 2, "2": 1, "3": 0})
        # Duplicate offer rows do not become more screens or a rate above one.
        data["offers"].append(data["offers"][0].copy())
        for screen in range(1, 500):
            data["offers"].append(dict(wade=1, ripple=1, screen=screen, boon="Ogre's Speed"))
        row = stats.advisor_usage(data)["Serpent"]["combo"]
        self.assertEqual((row["screens"], row["offers"]["Ogre's Strike"], row["basis"]), (500, 1, "Serpent"))

    def test_wall_exit_requires_arrival_and_follower_retries_count_once(self):
        data = self.data()
        def decision(ripple, t, what, why="", kind="pick"):
            return dict(wade=1, ripple=ripple, t=t, sys="swarm", kind=kind, what=what, why=why, n=1)
        data["decisions"] = [decision(1, 1, "pull"), decision(1, 2, "funnel"),
            decision(1, 3, "leap", "trickle over (peak followers: 2) -- re-entering"),
            decision(1, 4, "leap", "trickle over (peak followers: 2) -- re-entering"),
            decision(2, 5, "pull and wall"), decision(2, 6, "funnel"),
            decision(2, 7, "reenter", "trickle over (peak followers: 0) -- leaping our wall back in"),
            decision(3, 8, "pull and wall")]  # no arrival: not an exit
        row = stats.advisor_usage(data)["Serpent"]["escape"]
        self.assertEqual(row["with"], {"n": 2, "walls": 1, "exits": 1, "followers": 0})
        self.assertEqual(row["without"], {"n": 1, "walls": 0, "exits": 1, "followers": 2})

    def test_structured_usage_survives_the_report_export(self):
        usage = stats.advisor_usage(self.data())
        self.assertEqual(report.hits_export({"boon_usage": usage})["boon_usage"], usage)

    def test_incoming_damage_stays_in_its_class_and_open_wades_do_not_predict_an_end(self):
        data = self.data()
        for hit in data["hits"]:
            hit.update(total=100, kind="physical" if hit["wade"] == 1 else "magical")
        row = stats.advisor_usage(data)
        self.assertEqual(row["Serpent"]["damage"][0]["share"]["Magical"], 0)
        self.assertEqual(row["Magi"]["damage"][0]["share"]["Magical"], 1)
        data["wades"][0]["end_reason"] = "open"
        self.assertEqual(stats.advisor_usage(data)["Serpent"]["combo"]["remaining"], {})

    def test_battlerage_config_reader_finds_bracketed_class_keys(self):
        import boon_battlerage
        config = 'Monk = { specialuse = "mind blast "..target },\n["Blue Dragon"] = { specialuse = "frostwave "..target },\n' \
                 '["Earth Elemental"] = { specialuse = "manifest quake "..target }'
        self.assertEqual(boon_battlerage.config_blocks(config, "Monk"), [' specialuse = "mind blast "..target '])
        self.assertEqual(boon_battlerage.config_blocks(config, "Blue Dragon"), [' specialuse = "frostwave "..target '])
        self.assertEqual(boon_battlerage.config_blocks(config, "Earth Lord"), [' specialuse = "manifest quake "..target '])
        self.assertEqual(boon_battlerage.config_blocks(config, "Red Dragon"), [])

    def test_recklessness_census_is_generated_from_captured_records_and_actual_send_paths(self):
        import boon_battlerage
        rows = boon_battlerage.census()
        self.assertEqual(len(rows), 8)
        self.assertEqual({r["class"] for r in rows if r["used"]}, {"blademaster", "magi"})
        self.assertTrue(all(r["other"] and r["source"] and r["line"] for r in rows))
        self.assertIn(boon_battlerage.lua_table(rows), boon_battlerage.ADVISOR.read_text(encoding="utf-8"))
        import boon_synergy
        data = json.loads(Path(boon_synergy.DATA).read_text(encoding="utf-8"))
        text = boon_battlerage.ADVISOR.read_text(encoding="utf-8")
        self.assertEqual(boon_synergy.build(data, text)[0], text, "the two generated tables must coexist")


if __name__ == "__main__":
    unittest.main()
