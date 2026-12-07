"""Tests for tools/denizen_deaths.py: the death-log parser, the attack blocks, the database and the report.

Every expected value is a literal read by hand from the filed death log
kb/raw/logs/2026-12-07_soldier-osterrych-death.txt (rows 4 to the end are the log; rows 1 to 3 are the filing header).

    python -B tools/test_denizen_deaths.py
"""
import contextlib
import io
import json
import os
import shutil
import sqlite3
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import denizen_deaths as dd  # noqa: E402
import wade_db  # noqa: E402
import wade_report  # noqa: E402

FILED = os.path.join(ROOT, "kb", "raw", "logs", "2026-12-07_soldier-osterrych-death.txt")
NAME = "soldier of osterrych"
T = 10 * 3600 + 3 * 60 + 37.924          # the slain row, 10:03:37.924
# kb/afflictions/afflictions.json: "brokenleftleg" has afflicted_msg "Your left leg breaks with a loud crack."
MSGS = {"Your left leg breaks with a loud crack.": "brokenleftleg"}


def filed_lines():
    with open(FILED, encoding="utf-8", errors="replace") as f:
        return f.read().split("\n")[3:]


def kinds(rows, kind):
    return [r for r in rows if r["kind"] == kind]


class Parser(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rows = dd.parse_log(filed_lines())

    def test_the_header_row_is_a_header(self):
        self.assertEqual(self.rows[0]["kind"], "header")
        self.assertIn("slain by a soldier of Osterrych", self.rows[0]["text"])

    def test_continuation_rows_join_the_died_list(self):
        died = kinds(self.rows, "died")
        self.assertEqual(len(died), 1)
        self.assertEqual(died[0]["affs"], ["blindness", "brokenleftarm", "brokenrightarm", "clumsiness", "deafness",
                                           "disloyalty", "indifference", "shyness"])
        self.assertAlmostEqual(died[0]["t"], T, places=3)

    def test_the_slain_row_gives_the_killer_and_the_time(self):
        slain = kinds(self.rows, "slain")
        self.assertEqual(len(slain), 1)
        self.assertEqual(slain[0]["killer"], "a soldier of Osterrych")
        self.assertAlmostEqual(slain[0]["t"], 36217.924, places=3)

    def test_the_defence_rows_after_death(self):
        d = [r["name"] for r in kinds(self.rows, "defence")]
        self.assertEqual(len(d), 10)
        self.assertIn("frostshield", d)
        self.assertIn("speed", d)
        self.assertEqual(d[0], "oxtattoo")

    def test_a_prompt_gives_our_health_and_the_codes(self):
        p = [r for r in kinds(self.rows, "prompt") if abs(r["t"] - (36215 + 0.993)) < 0.0005]
        self.assertEqual(len(p), 1)
        self.assertEqual(p[0]["hp"], 3364)
        self.assertEqual(p[0]["affs"], "? rl1 indifference ra1 la1 prone ll1")

    def test_our_own_rows_are_ours(self):
        ours = [r["text"] for r in kinds(self.rows, "ours")]
        self.assertIn("(LEVI): Both arms broken -- weapon attack refused; battlerage and pet still ride.", ours)
        self.assertTrue(any(t.startswith("[Armour]") for t in ours))

    def test_damage_immunity_and_a_game_row(self):
        near = [r for r in self.rows if abs(r["t"] - 36215.991) < 0.0005]
        self.assertEqual([(r["kind"], r.get("amount"), r.get("type"), r.get("aff")) for r in near if r["kind"] != "game"],
                         [("damage", 2037, "psychic", None), ("immune", None, None, "paralysis")])

    def test_a_wrapped_game_row_is_one_row(self):
        row = [r for r in self.rows if abs(r["t"] - 36215.991) < 0.0005 and r["kind"] == "game"][0]
        self.assertTrue(row["text"].startswith("In response to a soldier of Osterrych's whistled tune"))
        self.assertTrue(row["text"].endswith("ghostly rapier coalesced in her hand."))
        self.assertIn("long enough for her", row["text"])

    def test_a_joined_row_has_one_space_at_each_join(self):
        # filed log row 10:03:35.911 and its continuation: the first part ends in a space, which must not double
        row = [r for r in self.rows if r["text"].startswith("(LEVI): DANGER: cannot leave this room")][0]
        self.assertEqual(row["text"], "(LEVI): DANGER: cannot leave this room -- the explorer is off; no kite: the kite stopped "
                         "(the denizens followed 2 steps in a row: fighting here); the ladder has the room for 31s.")

    def test_the_hidden_venom_row(self):
        # modelled on the filed log's row shape: only the text is the game's (kb/afflictions/afflictions.json venom text)
        rows = dd.parse_log(["10:00:00.000 You are confused as to the effects of the venom."])
        self.assertEqual(rows[0]["kind"], "hidden")

    def test_a_clock_wrap_adds_a_day(self):
        rows = dd.parse_log(["23:59:59.000 Health lost: 5 (raw).", "00:00:01.000 Health lost: 6 (raw)."])
        self.assertAlmostEqual(rows[1]["t"] - rows[0]["t"], 2.0, places=3)


class Attacks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.rows = dd.parse_log(filed_lines())
        cls.ev = dd.attacks(cls.rows, {NAME}, MSGS)

    def at(self, t):
        return [e for e in self.ev if abs(e["t"] - t) < 0.0005]

    def test_the_whistled_tune_attack(self):
        e = self.at(36215.991)
        self.assertEqual(len(e), 1)
        e = e[0]
        self.assertEqual(e["denizen"], NAME)
        self.assertEqual(e["dmg"], [[2037, "psychic"]])
        self.assertEqual(e["stopped"], ["paralysis"])
        self.assertEqual(e["affs"], ["brokenleftleg"])
        self.assertEqual(e["hidden"], 0)
        self.assertTrue(e["sig"].startswith("in response to <d>'s whistled tune"))

    def test_our_own_staff_cast_is_no_attack_of_the_target(self):
        # the row is verbatim from kb/raw/live/staffcast_scintilla_2026-11-29.txt:3; the clock is added (modelled on that file)
        rows = dd.parse_log(["10:00:00.000 As you point a primordial staff at an Arcadian archer, a scintilla of bright, burning "
                             "light shoots out, striking him with focused elemental power."])
        self.assertEqual([e for e in dd.attacks(rows, {"arcadian archer"}, MSGS) if e["denizen"]], [])

    def test_a_log_with_two_deaths_keeps_only_the_last_fight(self):
        # a ripple with lives has no GO! between its deaths, so one log can hold two (kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt,
        # section C). Modelled on kb/raw/logs/2026-12-07_soldier-osterrych-death.txt: the attack and slain rows are filed rows.
        txt = SOLDIER_ROW[len("10:00:00.000 "):]
        rows = dd.parse_log(["10:00:00.000 " + txt, "10:00:00.001 Health lost: 2000 (psychic).",
                             "10:00:01.000 You have been slain by a soldier of Osterrych.",
                             "10:01:00.000 " + txt, "10:01:00.001 Health lost: 3000 (psychic).",
                             "10:01:01.000 You have been slain by a soldier of Osterrych."])
        self.assertEqual([e["dmg"] for e in dd.attacks(rows, {NAME}, MSGS) if e["denizen"]], [[[3000, "psychic"]]])

    def test_a_prompt_ends_the_block(self):
        e = self.at(36216.734)
        self.assertEqual(len(e), 1)
        self.assertIsNone(e[0]["denizen"])
        self.assertEqual(e[0]["dmg"], [[4151, "raw"]])

    def test_the_last_attack_holds_the_one_point_of_damage(self):
        e = self.at(36217.921)
        self.assertEqual(len(e), 1)
        self.assertEqual(e[0]["denizen"], NAME)
        self.assertEqual(e[0]["dmg"], [[1, "psychic"]])
        self.assertTrue(e[0]["sig"].startswith("grabbing her spectral mandolin by the neck, <d> runs up to you"))

    def test_nothing_after_the_slain_row_is_an_attack(self):
        # "The corpse of a soldier of Osterrych falls out of your inventory." names the soldier and "your"
        self.assertEqual([e for e in self.ev if e["t"] > T], [])

    def test_the_slain_row_is_not_an_attack(self):
        self.assertEqual([e for e in self.ev if abs(e["t"] - T) < 0.0005], [])

    def test_a_limb_row_belongs_to_the_attack_before_it(self):
        # filed log 10:02:19.043: the mandolin attack, 1792 psychic, then (10:02:19.045) the limb row in the same block
        e = [x for x in self.ev if 36139.0 <= x["t"] <= 36139.1]
        self.assertEqual(len(e), 1)
        self.assertEqual((e[0]["denizen"], e[0]["dmg"], e[0]["limbs"]), (NAME, [[1792, "psychic"]], {"head": 30.0}))
        # and 10:02:14.499 with the other form of the row ("a soldier of Osterrych's blow crunches into you")
        e = [x for x in self.ev if 36134.4 <= x["t"] <= 36134.6]
        self.assertEqual(len(e), 1)
        self.assertEqual((e[0]["dmg"], e[0]["limbs"], e[0]["affs"]), ([[2018, "psychic"]], {"head": 30.0}, ["brokenleftleg"]))

    def test_a_limb_row_alone_is_its_own_event(self):
        # modelled on the filed log's 10:02:14.501 row, with no attack row before it
        rows = dd.parse_log(["10:00:00.000 As a soldier of Osterrych's blow crunches into you, you perceive that she has dealt "
                             "12.5% damage to your left arm."])
        e = dd.attacks(rows, {NAME}, {})
        self.assertEqual((len(e), e[0]["denizen"], e[0]["limbs"]), (1, NAME, {"left arm": 12.5}))
        self.assertEqual(e[0]["sig"], "as <d>'s blow crunches into you, you perceive that she has dealt #.#% damage to your left arm.")

    def test_a_reflected_blow_is_marked_not_an_attack(self):
        # filed log 09:59:29.660
        e = dd.attacks(self.rows, {"undead colonel"}, {})
        r = [x for x in e if abs(x["t"] - 35969.66) < 0.0005]
        self.assertEqual(len(r), 1)
        self.assertEqual((r[0]["denizen"], r[0]["reflected"], r[0]["dmg"]), ("undead colonel", 1, []))
        self.assertEqual(len([x for x in e if x["reflected"]]), 2)

    def test_our_attack_is_not_the_denizens(self):
        # filed log 09:59:14.344
        e = dd.attacks(self.rows, {"undead colonel"}, {})
        self.assertEqual([x for x in e if abs(x["t"] - 35954.344) < 0.0005], [])

    def test_the_name_must_be_a_whole_word(self):
        rows = dd.parse_log(["10:00:00.000 A soldier of Osterrychs strikes you."])
        self.assertEqual(dd.attacks(rows, {NAME}, {}), [])
        rows = dd.parse_log(["10:00:00.000 Nosoldier of Osterrych strikes you."])
        self.assertEqual(dd.attacks(rows, {NAME}, {}), [])

    def test_our_own_action_and_a_corpse_are_not_attacks(self):
        # the first row is modelled on the filed log's rows of the 09:52 fight (we hit a denizen); the corpse row is the filed
        # log's 10:03:38.262 row
        rows = dd.parse_log(["10:00:00.000 You point a primordial staff at a soldier of Osterrych and she screams in pain.",
                             "10:00:01.000 The corpse of a soldier of Osterrych falls out of your inventory."])
        self.assertEqual(dd.attacks(rows, {NAME}, {}), [])

    def test_the_first_name_in_the_row_wins(self):
        rows = dd.parse_log(["10:00:00.000 a lich of nemuritoaure watches a soldier of osterrych hit you."])
        e = dd.attacks(rows, {NAME, "lich of nemuritoaure"}, {})
        self.assertEqual(e[0]["denizen"], "lich of nemuritoaure")

    def test_digits_in_a_signature_are_masked(self):
        rows = dd.parse_log(["10:00:00.000 a soldier of osterrych hits you 14 times."])
        self.assertEqual(dd.attacks(rows, {NAME}, {})[0]["sig"], "<d> hits you # times.")

    def test_a_hidden_venom_row_counts_in_the_block(self):
        rows = dd.parse_log(["10:00:00.000 A soldier of Osterrych pricks you.",
                             "10:00:00.010 You are confused as to the effects of the venom."])
        self.assertEqual(dd.attacks(rows, {NAME}, {})[0]["hidden"], 1)


MODEL = [
    # modelled on kb/raw/logs/2026-12-07_soldier-osterrych-death.txt: the row shapes are the log's, the numbers are made up
    "09:59:20.000 Health lost: 9999 (raw).",
    "09:59:45.000 09:59:45:000 [6000] [100] |(690042|96%)|[ [ ? ]] Target: Burns 0 ",
    "09:59:55.000 Health lost: 700 (cold).",
    "10:00:00.100 Health lost: 1000 (psychic).",
    "10:00:00.200 10:00:00:200 [5000] [100] |(690042|96%)|[ [ ? ]] Target: Burns 0 ",
    "10:00:04.000 Health lost: 500 (raw).",
    "10:00:06.000 Health lost: 300 (raw).",
    "10:00:09.000 (LEVI): DANGER: Extreme incoming damage",
    "10:00:09.500 Health lost: 200 (cold).",
    "10:00:09.900 Health lost: 50 (raw).",
    "10:00:10.000 You have been slain by a soldier of Osterrych.",
]


class Death(unittest.TestCase):
    def test_burst5_last10_and_hp_start(self):
        d = dd.death_from_log(dd.parse_log(MODEL), 30)
        self.assertAlmostEqual(d["T"], 36010.0, places=3)
        self.assertEqual(d["killer"], "a soldier of Osterrych")
        self.assertEqual(d["hp_start"], 6000)
        # 0.1 s .. 4.0 s: 1000 + 500 = 1500 is the best 5 s; the 9999 row is 40 s before the death
        self.assertEqual(d["burst5"], 1500)
        # [T-10, T]: 1000 + 500 + 300 + 200 + 50
        self.assertEqual(d["last10"], 2050)
        self.assertFalse(d["no_slain"])

    def test_what_we_did_is_in_the_window(self):
        d = dd.death_from_log(dd.parse_log(MODEL), 30)
        self.assertEqual([x[1] for x in d["did"]], ["(LEVI): DANGER: Extreme incoming damage"])

    def test_the_timeline_is_relative_to_the_death(self):
        d = dd.death_from_log(dd.parse_log(MODEL), 30)
        dts = [x["dt"] for x in d["timeline"]]
        self.assertAlmostEqual(min(dts), -25.0, places=2)
        self.assertNotIn(-40.0, [round(x, 1) for x in dts])

    def test_no_slain_row_uses_the_last_row(self):
        d = dd.death_from_log(dd.parse_log(MODEL[:-1]), 30)
        self.assertTrue(d["no_slain"])
        self.assertAlmostEqual(d["T"], 36009.9, places=3)

    def test_the_highest_prompt_hp(self):
        # the highest [hp] of a prompt row in the filed log (grep) is 15779
        self.assertEqual(dd.death_from_log(dd.parse_log(filed_lines()), 30)["hp_max"], 15779)
        self.assertIsNone(dd.death_from_log(dd.parse_log(MODEL[-1:]), 30)["hp_max"])

    def test_the_filed_log(self):
        d = dd.death_from_log(dd.parse_log(filed_lines()), 30, names={NAME}, aff_msgs=MSGS)
        self.assertAlmostEqual(d["T"], T, places=3)
        self.assertEqual(d["killer"], "a soldier of Osterrych")
        self.assertEqual(len(d["defences"]), 10)
        self.assertEqual(len(d["died_affs"]), 8)


class Names(unittest.TestCase):
    def test_known_names(self):
        c = sqlite3.connect(":memory:")
        self.addCleanup(c.close)
        c.executescript(wade_db.SCHEMA)
        c.executemany("insert into hits values(1,1,?,'psychic',1,10,10)",
                      [("soldier of osterrych",), ("~Your left leg",), ("?",), ("not named",), ("orc",)])
        c.execute("insert into kills values(1,1,'dream horror',3)")
        c.execute("insert into deaths(wade, ripple, killer, boss, denizens) values(1,1,'an unbound firestorm elemental',"
                  "'Celepharn, High Priest of Life','{\"a blazing ashbeast\": 1}')")
        self.assertEqual(dd.known_names(c), {"soldier of osterrych", "dream horror", "unbound firestorm elemental",
                                             "celepharn, high priest of life"}, "our own Magi pet is no denizen that hurts us")

    def test_our_own_pets_come_from_the_basher_code(self):
        # the seed of ataxiaBasher.ownDenizens (002_Check_For_Any_Missing_Variables.lua) and ataxiaBasher_CLASS_PETS (basher/001)
        self.assertEqual(dd.own_pets(), ("ashbeast", "baalzadeen", "death adder", "falcon", "homunculus", "hyena"))
        self.assertTrue(dd.is_pet("blazing ashbeast", dd.own_pets()))
        self.assertFalse(dd.is_pet("soldier of osterrych", dd.own_pets()))


class Counter(unittest.TestCase):
    def rec(self, **kw):
        base = {"name": "x", "damage": {"unblockable": {"n": 3, "total": 900, "biggest": 400, "share": 0.9}},
                "top_type": "unblockable", "top_share": 0.9, "burst5": 6000, "maxhp": 12000, "afflictions": {},
                "stopped": {}, "gap_median": None, "gap_n": 0, "deaths": []}
        base.update(kw)
        return base

    def test_unblockable_main_damage_and_the_burst(self):
        lines = dd.counterplay(self.rec(), {})
        self.assertEqual(lines[0], "No resistance cuts its main damage (unblockable, 90%): keep health above its 5 s burst."
                                   " (INFERRED from 3 rows)")
        self.assertEqual(lines[1], "Keep health above 6000 (its worst 5 s, 50% of our max health). (INFERRED from 3 rows)")

    def test_a_blockable_kind(self):
        r = self.rec(top_type="psychic", top_share=0.6, damage={"psychic": {"n": 5, "total": 600, "biggest": 200, "share": 0.6}})
        self.assertEqual(dd.counterplay(r, {})[0],
                         "60% of its damage is psychic: a psychic resistance cuts that part. (INFERRED from 5 rows)")

    def test_afflictions_stopped_and_timing(self):
        r = self.rec(afflictions={"brokenleftleg": 4, "clumsiness": 2}, stopped={"paralysis": 3}, gap_median=2.5, gap_n=7)
        out = dd.counterplay(r, {"brokenleftleg": "Apply Mending To Legs"})
        self.assertIn("It gives brokenleftleg (4 times): cure Apply Mending To Legs. (INFERRED from 4 rows)", out)
        self.assertIn("Our immunity stopped paralysis 3 times: keep it. (INFERRED from 3 rows)", out)
        self.assertIn("It attacks about every 2.5 s (7 gaps). (INFERRED from 7 rows)", out)

    def test_a_limb_that_is_hit_three_times(self):
        out = dd.counterplay(self.rec(limbs={"head": [8, 240.0, 30.0], "left arm": [2, 20.0, 12.5]}), {})
        self.assertIn("It damages your head (8 hits, up to 30.0% each): watch that limb's break. (INFERRED from 8 rows)", out)
        self.assertFalse([x for x in out if "left arm" in x])

    def test_the_section_counts_the_rows_with_no_effect(self):
        text = dd.section(self.rec(killed=1, present=1, ripples=1, other_rows=7, reflected=0, hidden=0, room_max=1, burst_pct=None,
                                   attacks=[], counterplay=[], limbs={}, defences=None))
        self.assertIn("7 other rows with no damage or effect", text)

    def test_few_gaps_say_nothing_about_timing(self):
        out = dd.counterplay(self.rec(gap_median=2.5, gap_n=2), {})
        self.assertFalse([x for x in out if "attacks about every" in x])


SOLDIER_ROW = ("10:00:00.000 In response to a soldier of Osterrych's whistled tune, a skeletal bird starts fluttering about you, "
               "distracting you long enough for her to skewer you with a ghostly rapier coalesced in her hand.")


def q(path, sql, *args):
    """One query on a database, with the connection closed."""
    c = sqlite3.connect(path)
    try:
        return c.execute(sql, args).fetchall()
    finally:
        c.close()


def report_text(out):
    with open(os.path.join(out, "denizens.md"), encoding="utf-8") as f:
        return f.read()


def make_world(tmp, with_log=True, log=None, defs=None, denizens=None, extra_files=None):
    """A wades.db with one death and the filed log (or `log` lines) in a profile; returns (db path, profile, out)."""
    prof, out = os.path.join(tmp, "prof"), os.path.join(tmp, "out")
    os.makedirs(os.path.join(prof, "wades", "deaths"))
    os.makedirs(out)
    if with_log:
        with open(os.path.join(prof, "wades", "deaths", "2026-12-07_100338.txt"), "w", encoding="utf-8") as f:
            f.write("\n".join(filed_lines() if log is None else log))
    for name, lines in (extra_files or {}).items():
        with open(os.path.join(prof, "wades", "deaths", name), "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
    path = os.path.join(out, "wades.db")
    c = sqlite3.connect(path)
    try:
        c.executescript(wade_db.SCHEMA)
        c.execute("insert into wades(id, class, maxhp) values(197, 'Magi', 8000)")
        detail = {"hits": None, "hp": None, "tac": [], "shield": False, "nk": 1, "log": "deaths/2026-12-07_100338.txt"}
        if defs is not None:
            detail["defs"] = defs
        c.execute("insert into deaths values(197, 41, 1796637818.0, 'a soldier of Osterrych', null, 1, 12.0, 0, 'a room', ?, ?, ?)",
                  (json.dumps(denizens or {"a soldier of Osterrych": 2}), json.dumps(["blindness"]), json.dumps(detail)))
        c.execute("insert into hits values(197, 41, 'soldier of osterrych', 'psychic', 48, 91018, 2243)")
        c.execute("insert into hits values(197, 41, 'soldier of osterrych', 'raw', 2, 8000, 4151)")
        c.commit()
    finally:
        c.close()
    return path, prof, out


# modelled on kb/raw/logs/2026-12-07_soldier-osterrych-death.txt (rows 4 and 5 are the filed rows; the clock and hp are made up)
OUTSIDE = ["# outside the tower, slain by a soldier of Osterrych, Magi, v4.7.619",
           '#json {"aff":["blindness"],"area":"the Soulrealms","class":"Magi","defs":["speed","frostshield"],'
           '"den":{"a soldier of Osterrych":1},"hp":0,"killer":"a soldier of Osterrych","maxhp":8915,"mp":3000,"num":1,'
           '"room":"A hall","t":1796640000,"version":"4.7.619"}',
           SOLDIER_ROW.replace("10:00:00.000", "11:00:00.000"),
           "11:00:00.100 Health lost: 2037 (psychic).",
           "11:00:00.200 11:00:00:200 [5000] [100] |(1|50%)|[ [ ? ]] Target: Burns 0 ",
           "11:00:01.000 You have been slain by a soldier of Osterrych."]
PVP = ["# outside the tower, slain by Akri, Magi, v4.7.619",
       '#json {"area":"Aetherwood","class":"Magi","killer":"Akri","maxhp":8915,"t":1796641000,"version":"4.7.619"}',
       "11:30:00.100 Health lost: 2037 (psychic).",
       "11:30:01.000 You have been slain by Akri."]


class Build(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.tmp, True)

    def test_build_stores_the_death_the_events_and_the_record(self):
        path, prof, out = make_world(self.tmp)
        s = dd.build(path, prof, out)
        self.assertEqual((s["deaths"], s["logs_missing"]), (1, 0))
        db = os.path.join(out, "denizens.db")
        row = q(db, "select killer, class, maxhp, ripple, wade, no_slain from deaths")[0]
        self.assertEqual(row, ("a soldier of Osterrych", "Magi", 8000, 41, 197, 0))
        died = json.loads(q(db, "select died_affs from deaths")[0][0])
        self.assertEqual(len(died), 8)
        self.assertGreater(q(db, "select count(*) from events where denizen = ?", NAME)[0][0], 2)
        d = q(db, "select killed, present, top_type, record from denizens where name = ?", NAME)[0]
        self.assertEqual((d[0], d[1], d[2]), (1, 1, "psychic"))
        rec = json.loads(d[3])
        self.assertEqual(rec["name"], NAME)
        self.assertEqual(rec["damage"]["psychic"]["total"], 91018)
        self.assertEqual(rec["room_max"], 2)
        self.assertEqual(q(db, "select total from damage where denizen=? and kind='raw'", NAME)[0][0], 8000)
        text = report_text(out)
        self.assertIn("## soldier of osterrych", text)
        self.assertIn("# The denizens that kill us", text)
        self.assertIn("Local only. Built by tools/denizen_deaths.py from wades.db and the death logs.", text)
        text.encode("ascii")

    def test_the_summary_is_the_bold_first_line_never_a_heading(self):
        os.makedirs(os.path.join(self.tmp, "deaths"))
        # the two first lines of .wades/deaths/2026-12-07_095040.md and 2026-12-04_131500.md (wade_death.py writes them)
        for stem, text in (("a", "**Ripple 41, Magi, v4.7.618: a queued escape tumble fired after the save.**\n\nWHAT HAPPENED\n"),
                           ("b", "**WHAT HAPPENED**\n- Ripple 27, Magi, version 4.7.606.\n")):
            with open(os.path.join(self.tmp, "deaths", stem + ".md"), "w", encoding="utf-8") as f:
                f.write(text)
        self.assertEqual(dd.summary_of(self.tmp, "a"), "Ripple 41, Magi, v4.7.618: a queued escape tumble fired after the save.")
        self.assertIsNone(dd.summary_of(self.tmp, "b"), "an upper-case heading is no summary")

    def test_our_own_pet_gets_no_record(self):
        # "A blazing ashbeast is not by your side." is verbatim from kb/raw/live/ashbeast_not_by_your_side_2026-12-03.txt:20;
        # the damage row after it is modelled on kb/raw/logs/2026-12-07_soldier-osterrych-death.txt (a bleed of 1)
        log = filed_lines() + ["10:03:39.000 A blazing ashbeast is not by your side.", "10:03:39.001 Health lost: 1 (raw)."]
        path, prof, out = make_world(self.tmp, log=log, denizens={"a soldier of Osterrych": 2, "a blazing ashbeast": 1})
        dd.build(path, prof, out)
        db = os.path.join(out, "denizens.db")
        self.assertEqual(q(db, "select count(*) from events where denizen = 'blazing ashbeast'")[0][0], 0)
        self.assertEqual(q(db, "select count(*) from denizens where name = 'blazing ashbeast'")[0][0], 0)
        self.assertNotIn("ashbeast", report_text(out))

    def test_max_health_is_the_highest_prompt_of_the_log(self):
        path, prof, out = make_world(self.tmp)
        dd.build(path, prof, out)
        db = os.path.join(out, "denizens.db")
        # the highest [hp] of any prompt row of the filed log is 15779 (wades.maxhp, the base, is 8000 here)
        self.assertEqual(q(db, "select hp_max_log from deaths")[0][0], 15779)
        rec = json.loads(q(db, "select record from denizens where name = ?", NAME)[0][0])
        self.assertEqual(rec["maxhp"], 15779)

    def test_max_health_falls_back_to_the_base_without_a_prompt(self):
        log = [SOLDIER_ROW, "10:00:00.100 Health lost: 2037 (psychic).", "10:00:01.000 You have been slain by a soldier of Osterrych."]
        path, prof, out = make_world(self.tmp, log=log)
        dd.build(path, prof, out)
        db = os.path.join(out, "denizens.db")
        self.assertIsNone(q(db, "select hp_max_log from deaths")[0][0])
        rec = json.loads(q(db, "select record from denizens where name = ?", NAME)[0][0])
        self.assertEqual(rec["maxhp"], 8000)

    def test_limb_damage_is_aggregated_once_per_row(self):
        path, prof, out = make_world(self.tmp)
        dd.build(path, prof, out)
        rec = json.loads(q(os.path.join(out, "denizens.db"), "select record from denizens where name = ?", NAME)[0][0])
        # the filed log has 15 "dealt 30.0% damage to your head" rows, and each follows its attack row in one block
        self.assertEqual(rec["limbs"], {"head": [15, 450.0, 30.0]})
        self.assertIn("It damages your head (15 hits, up to 30.0% each): watch that limb's break. (INFERRED from 15 rows)",
                      rec["counterplay"])
        text = report_text(out)
        self.assertIn("It damages your head (15 hits", text)

    def test_reflected_blows_are_counted_and_not_attacks(self):
        # kb/raw/logs/2026-12-07_soldier-osterrych-death.txt rows 1830 and 1942: "An undead colonel rages, seeing his attack fall
        # on your reflection." The log has two of them and no hits row for the colonel, so it is a record by its reflections alone
        path, prof, out = make_world(self.tmp, denizens={"a soldier of Osterrych": 2, "an undead colonel": 1})
        c = sqlite3.connect(path)
        try:
            c.execute("insert into hits values(197, 41, 'undead colonel', 'unblockable', 5, 5000, 2000)")
            c.commit()
        finally:
            c.close()
        dd.build(path, prof, out)
        rec = json.loads(q(os.path.join(out, "denizens.db"), "select record from denizens where name = 'undead colonel'")[0][0])
        self.assertEqual(rec["reflected"], 2)
        self.assertFalse([a for a in rec["attacks"] if "reflection" in a["example"]])
        text = report_text(out)
        self.assertIn("A reflection took 2 of its blows.", text)

    def test_a_denizen_that_never_hurt_us_has_no_section_and_no_row(self):
        # the filed log's death list names the colonel and others; a denizen with no hits row, no effect and no kill is skipped
        path, prof, out = make_world(self.tmp, denizens={"a soldier of Osterrych": 2, "a phantom grizzly bear": 1})
        dd.build(path, prof, out)
        text = report_text(out)
        self.assertNotIn("phantom grizzly bear", text)
        self.assertIn("soldier of osterrych", text)
        self.assertEqual(q(os.path.join(out, "denizens.db"), "select count(*) from denizens where name = 'phantom grizzly bear'")[0][0], 1)

    def test_the_text_says_one_time_and_one_death(self):
        path, prof, out = make_world(self.tmp)
        dd.build(path, prof, out)
        text = report_text(out)
        self.assertIn("Killed us 1 time; present at 1 death; seen on 1 ripple.", text)
        self.assertNotIn("1 times", text)
        self.assertNotIn("  ", text.split("## soldier of osterrych")[1].split("### Deaths")[0])

    def test_the_defences_come_from_the_log_first(self):
        path, prof, out = make_world(self.tmp, defs=["speed"])
        dd.build(path, prof, out)
        row = q(os.path.join(out, "denizens.db"), "select defences, defences_src from deaths")[0]
        self.assertEqual((len(json.loads(row[0])), row[1]), (10, "log"))
        text = report_text(out)
        self.assertIn("defences: 10 up (log)", text)

    def test_the_defences_from_the_record_and_none(self):
        log = ["11:00:00.100 Health lost: 2037 (psychic).", "11:00:01.000 You have been slain by a soldier of Osterrych."]
        path, prof, out = make_world(self.tmp, log=log, defs=["speed", "frostshield", "dawnhand"])
        dd.build(path, prof, out)
        row = q(os.path.join(out, "denizens.db"), "select defences, defences_src from deaths")[0]
        self.assertEqual((len(json.loads(row[0])), row[1]), (3, "record"))
        tmp2 = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, tmp2, True)
        path, prof, out = make_world(tmp2, log=log)
        dd.build(path, prof, out)
        row = q(os.path.join(out, "denizens.db"), "select defences, defences_src from deaths")[0]
        self.assertEqual((row[0], row[1]), (None, "none"))

    def test_a_death_outside_the_tower(self):
        path, prof, out = make_world(self.tmp, extra_files={"out_2026-12-07_110001.txt": OUTSIDE})
        s = dd.build(path, prof, out)
        self.assertEqual(s["deaths"], 2)
        db = os.path.join(out, "denizens.db")
        row = q(db, "select outside, pvp, wade, ripple, class, area, room, killer, defences_src, hp_max_log, maxhp "
                    "from deaths where stem = 'out_2026-12-07_110001'")[0]
        self.assertEqual(row, (1, 0, None, None, "Magi", "the Soulrealms", "A hall", "a soldier of Osterrych", "record", 5000, 8915))
        self.assertEqual(json.loads(q(db, "select present from deaths where stem = 'out_2026-12-07_110001'")[0][0]),
                         {"a soldier of Osterrych": 1})
        self.assertEqual(q(db, "select killed from denizens where name = ?", NAME)[0][0], 2)
        text = report_text(out)
        self.assertIn("outside the tower, the Soulrealms", text)

    def test_a_player_killer_stays_out_of_the_denizens(self):
        path, prof, out = make_world(self.tmp, extra_files={"out_2026-12-07_113001.txt": PVP})
        dd.build(path, prof, out)
        db = os.path.join(out, "denizens.db")
        self.assertEqual(q(db, "select pvp, outside from deaths where stem = 'out_2026-12-07_113001'")[0], (1, 1))
        self.assertEqual(q(db, "select count(*) from denizens where name = 'akri'")[0][0], 0)
        text = report_text(out)
        self.assertIn("## Deaths to players", text)
        self.assertIn("2026-12-07 11:30:01, Akri, Aetherwood", text)
        self.assertNotIn("## akri", text.lower())

    def test_an_outside_death_whose_file_is_gone_keeps_its_rows(self):
        path, prof, out = make_world(self.tmp, extra_files={"out_2026-12-07_110001.txt": OUTSIDE})
        dd.build(path, prof, out)
        os.remove(os.path.join(prof, "wades", "deaths", "out_2026-12-07_110001.txt"))
        dd.build(path, prof, out)
        self.assertEqual(q(os.path.join(out, "denizens.db"), "select count(*) from deaths where outside = 1")[0][0], 1)

    def test_a_death_whose_log_is_gone_keeps_its_rows(self):
        path, prof, out = make_world(self.tmp)
        dd.build(path, prof, out)
        db = os.path.join(out, "denizens.db")
        before = q(db, "select count(*) from events")[0][0]
        os.remove(os.path.join(prof, "wades", "deaths", "2026-12-07_100338.txt"))
        s = dd.build(path, prof, out)
        self.assertEqual(s["logs_missing"], 1)
        self.assertEqual(q(db, "select count(*) from deaths")[0][0], 1)
        self.assertEqual(q(db, "select count(*) from events")[0][0], before)
        self.assertEqual(q(db, "select killed from denizens where name = ?", NAME)[0][0], 1)

    def test_a_second_run_does_not_double_the_events(self):
        path, prof, out = make_world(self.tmp)
        dd.build(path, prof, out)
        dd.build(path, prof, out)
        db = os.path.join(out, "denizens.db")
        self.assertEqual(q(db, "select count(*) from deaths")[0][0], 1)
        self.assertEqual(q(db, "select count(*) from events where t between 36215.99 and 36215.992")[0][0], 1)

    def test_an_old_database_gets_the_new_columns(self):
        path, prof, out = make_world(self.tmp)
        c = sqlite3.connect(os.path.join(out, "denizens.db"))
        try:
            c.execute("create table deaths(stem text primary key, t real, wade int, ripple int, room text, killer text, boss text, "
                      "lives int, auto int, class text, maxhp int, died_affs text, defences text, hp_start int, burst5 int, "
                      "last10 int, no_slain int, timeline text, summary text, present text, tlog real)")
            c.execute("create table events(stem text, t real, denizen text, sig text, text text, dmg text, affs text, "
                      "stopped text, hidden int)")
            c.commit()
        finally:
            c.close()
        self.assertEqual(dd.build(path, prof, out)["deaths"], 1)

    def test_the_summary_comes_from_the_explanation(self):
        path, prof, out = make_world(self.tmp)
        os.makedirs(os.path.join(out, "deaths"))
        with open(os.path.join(out, "deaths", "2026-12-07_100338.md"), "w", encoding="utf-8") as f:
            f.write("**Ripple 41, Magi, v4.7.618: the soldier broke both arms.**\n\nmore\n")
        dd.build(path, prof, out)
        self.assertEqual(q(os.path.join(out, "denizens.db"), "select summary from deaths")[0][0],
                         "Ripple 41, Magi, v4.7.618: the soldier broke both arms.")
        text = report_text(out)
        self.assertIn("Death 2026-12-07_100338: Ripple 41, Magi, v4.7.618: the soldier broke both arms.", text)

    def test_the_cli(self):
        path, prof, out = make_world(self.tmp)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(dd.main(["--db", path, "--profile", prof, "--out", out]), 0)
        self.assertRegex(buf.getvalue(), r"denizens: 1 deaths, \d+ denizens, \d+ attack rows, 0 logs missing")
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(dd.main(["--db", path, "--profile", prof, "--out", out, "--json", NAME]), 0)
        self.assertEqual(json.loads(buf.getvalue())["name"], NAME)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(dd.main(["--db", path, "--profile", prof, "--out", out, "--show", NAME]), 0)
        self.assertIn("## soldier of osterrych", buf.getvalue())

    def test_a_missing_wades_db_is_exit_2(self):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            self.assertEqual(dd.main(["--db", os.path.join(self.tmp, "none.db"), "--out", self.tmp]), 2)
        self.assertIn("no wades.db", buf.getvalue())


class Hook(unittest.TestCase):
    """wade_report.run calls denizen_deaths.build right after wade_db.build, and a failure there does not stop it."""

    def run_report(self, stub):
        class Stop(Exception):
            pass
        with mock.patch.object(wade_report.wade_db, "build", return_value=("P", [], {"rows": 0, "bad_rows": 0})), \
                mock.patch.object(wade_report.wade_death, "settle"), \
                mock.patch.object(wade_report.denizen_deaths, "build", stub), \
                mock.patch.object(wade_report.wade_stats, "analyse", side_effect=Stop("reached the analysis")):
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf), self.assertRaises(Stop):
                wade_report.run("PROF", "OUT", offline=True)
        return buf.getvalue()

    def test_run_calls_build_with_path_profile_and_out(self):
        stub = mock.Mock(return_value={})
        self.run_report(stub)
        stub.assert_called_once_with("P", "PROF", "OUT")

    def test_a_raising_build_does_not_stop_the_report(self):
        out = self.run_report(mock.Mock(side_effect=ValueError("boom")))
        self.assertIn("denizens: failed: boom", out)


if __name__ == "__main__":
    if not os.path.exists(FILED):
        print("NOT RUN: the filed log is missing: " + FILED)
        sys.exit(2)
    unittest.main()
