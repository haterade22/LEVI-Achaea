"""Tests for tools/kb_classleads.py: the report parser, the filing, the Discord paste, the database and the gate.

The report texts are the game's, from the first capture (2026-12-02). The Discord rows are the maintainer's paste.

    python -B tools/test_kb_classleads.py
"""
import contextlib
import io
import os
import sqlite3
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import kb_capture_import as ki  # noqa: E402
import kb_classleads as kc  # noqa: E402

RULE = "-" * 79
R30 = f"""Report #30
{RULE}
Submitted by: Anonymous      Status      : Finalised                Archived                 Original status: Approved
Skill       : TwoArts        Ability     : New
{RULE}
Problem:
Sword management for blademaster can be fiddly even after the auto-sheathe was added in.
{RULE}
Solution #1:
Have position scabbard accept a number argument as well.
Solution #2:
Instead of blocking an attack outright, have attacking with the sword be slower.
Solution #3:
{RULE}
Decision:
We'll look at how viable more auto sheathe situations are
{RULE}"""
R209 = f"""Report #209
{RULE}
Submitted by: Anonymous      Status      : Approved                 Priority : -2
Skill       : Miscellaneous  Ability     : Inline commands
{RULE}
Problem:
Some classes stand to benefit from using the inline syntax.
{RULE}
Solution #1:
HEW [SPEED/PRECISION] <target>.
Solution #2:
Solution #3:
{RULE}
Decision:
Both solutions one and two
{RULE}"""
WEATHER = f"""Report #300
{RULE}
Submitted by: Anonymous      Status      : Submitted
Skill       : Weatherweaving Ability     : Feedback
{RULE}
Problem:
One line.

And a second paragraph.
{RULE}
Solution #1:
Solution #2:
Solution #3:
{RULE}"""
NO_SKILL = R209.replace("Report #209", "Report #69").replace("Skill       : Miscellaneous  Ability",
                                                            "Skill       :                Ability")
DRAFT = R209.replace("Report #209", "Report #2").replace("Approved                 Priority : -2", "Unsubmitted")
CHAT = "(Market): Wyverex says, \"Paying well for faceless coin edge.\""
STAMP = "2026-12-02T18:00:00Z"


def blocks(*rows):
    return ki.parse("".join(f"##### KBCAPTURE {STAMP} | {cmd}\n{body}\n##### END\n" for cmd, body in rows))


class Parser(unittest.TestCase):
    def test_a_live_report(self):
        r = kc.parse_report(R30)
        self.assertEqual((r["id"], r["status"], r["archived"], r["original"], r["priority"], r["stage"]),
                         (30, "Finalised", True, "Approved", None, "live"))
        self.assertEqual((r["skill"], r["ability"], r["submitted_by"]), ("TwoArts", "New", "Anonymous"))
        self.assertTrue(r["solution2"].startswith("Instead of blocking"))
        self.assertEqual(r["solution3"], "")
        self.assertEqual(r["decision"], "We'll look at how viable more auto sheathe situations are")

    def test_a_negative_priority_and_an_approved_report_is_not_live(self):
        r = kc.parse_report(R209)
        self.assertEqual((r["priority"], r["stage"], r["archived"]), (-2, "coming", False))

    def test_a_skill_name_that_fills_its_column_and_a_report_with_no_decision(self):
        r = kc.parse_report(WEATHER)
        self.assertEqual((r["skill"], r["ability"], r["stage"], r["decision"]), ("Weatherweaving", "Feedback", "waiting", ""))
        self.assertEqual(r["problem"], "One line.\n\nAnd a second paragraph.")

    def test_an_empty_skill(self):
        r = kc.parse_report(NO_SKILL)
        self.assertEqual((r["skill"], r["ability"]), ("", "Inline commands"))


class Filing(unittest.TestCase):
    def test_new_free_and_unanswered(self):
        b = blocks(("classlead show 30", R30 + "\n" + CHAT), ("classlead show 9999", kc.NONE), ("classlead show 31", CHAT))
        r = kc.route(b, {})
        self.assertEqual(r["reports"], {30: f"# classlead show 30  ({STAMP})\n{R30}\n"})
        self.assertEqual((r["new"], r["free"], r["unanswered"]), ([30], [9999], ["classlead show 31"]))

    def test_a_late_answer_is_filed_by_its_own_number(self):
        r = kc.route(blocks(("classlead show 29", ""), ("classlead show 30", R209 + "\n" + R30)), {})
        self.assertEqual(sorted(r["reports"]), [30, 209])

    def test_a_cut_report_is_no_answer(self):
        r = kc.route(blocks(("classlead show 30", "Report #30")), {})
        self.assertEqual((r["reports"], r["unanswered"]), ({}, ["classlead show 30"]))

    def test_the_same_text_changes_nothing_and_a_new_text_keeps_the_old_one(self):
        have = {209: ("2026-11-01T10:00:00Z", R209)}
        self.assertEqual(kc.route(blocks(("classlead show 209", R209)), have)["reports"], {})
        done = R209.replace("Approved                 Priority : -2", "Rejected")
        r = kc.route(blocks(("classlead show 209", done)), have)
        self.assertEqual((r["changed"], r["new"]), ([209], []))
        self.assertEqual(r["old"], {"209_20261101T100000Z.txt": f"# classlead show 209  (2026-11-01T10:00:00Z)\n{R209}\n"})
        self.assertIn("Rejected", r["reports"][209])

    def test_a_draft_is_never_a_report(self):
        r = kc.route(blocks(("classlead show 2", DRAFT)), {})
        self.assertEqual((r["reports"], list(r["drafts"])), ({}, [2]))

    def test_the_whole_copy_in_git_has_no_classlead(self):
        lead = f"##### KBCAPTURE s | classlead show 2\n{DRAFT}\n##### END\n"
        other = "##### KBCAPTURE s | help cures\nHELP TEXT\n##### END\n"
        self.assertEqual(ki.without_classleads(lead + other + lead), other)
        self.assertEqual(ki.without_classleads(lead), "")
        self.assertTrue(ki.is_routed("classlead show 2") and ki.is_routed("classlead list"))


PASTE = """[7:11 AM] \nAPP
 Bot'met: Classlead #209 miscellaneous (inline commands) status changed to Approved.
[7:12 AM] \nAPP
 Bot'met: (Classleads): The decision for classlead #209 (miscellaneous-inline commands) is:
Both solutions one and two (note: in solution 2,
the loop is first).
[4:47 PM] \nAPP
 Bot'met: Classlead #74  (curing) status changed to Approved in Principle.
"""


class Discord(unittest.TestCase):
    def test_status_and_decision(self):
        self.assertEqual(kc.parse_discord(PASTE), [
            {"id": 209, "clock": "7:11 AM", "kind": "status", "value": "Approved"},
            {"id": 209, "clock": "7:12 AM", "kind": "decision",
             "value": "Both solutions one and two (note: in solution 2,\nthe loop is first)."},
            {"id": 74, "clock": "4:47 PM", "kind": "status", "value": "Approved in Principle"}])

    def test_an_overlap_of_two_pastes_counts_once_and_a_repeat_in_one_paste_twice(self):
        with tempfile.TemporaryDirectory() as d:
            for name, text in (("2026-12-01_a.txt", PASTE + PASTE), ("2026-12-02_b.txt", PASTE)):
                kc.write(os.path.join(d, name), text)
            self.assertEqual(len(kc.load_discord(d)), 6)

    def test_every_row_of_the_filed_paste_is_read(self):
        folder = os.path.join(kc.RAW, "discord")
        for name in os.listdir(folder):
            text = kc.read(os.path.join(folder, name))
            self.assertEqual(len(kc.parse_discord(text)), text.count("Bot'met:"), name)


FINDING = {"key": "bm-x", "title": "t", "reports": [30], "classes": ["Blademaster"], "kind": "offense", "basis": "dev",
           "verdict": "gap", "value": "high", "state": "open", "claim": "c", "evidence": "e",
           "code": ["tools/kb_classleads.py:1-9"], "action": "a"}


class Gate(unittest.TestCase):
    def test_a_good_finding_and_each_fault(self):
        self.assertEqual(kc.finding_errors([FINDING], {30}), [])
        for change, word in (({"reports": [31]}, "#31"), ({"kind": "pvp"}, "kind"), ({"code": ["src_new/no.lua:3"]}, "no.lua"),
                             ({"state": "done"}, "done_in"), ({"action": ""}, "action"), ({"reports": []}, "no report"),
                             ({"classes": ["Earthlord"]}, "Earthlord")):
            bad = kc.finding_errors([dict(FINDING, **change)], {30})
            self.assertEqual(len(bad), 1, bad)
            self.assertIn(word, bad[0])
        moved = dict(FINDING, state="done", done_in="v1", code=["src_new/moved.lua:3"])
        self.assertEqual(kc.finding_errors([moved], {30}), [])
        self.assertIn("twice", kc.finding_errors([FINDING, FINDING], {30})[0])

    def test_a_doctrine_quote_must_be_in_the_decision(self):
        reports = {30: kc.parse_report(R30), 209: kc.parse_report(R209)}
        d = {"principle": "p", "use": "u", "quotes": [{"id": 30, "quote": "how viable more auto"},
                                                      {"id": 209, "quote": "Both solutions"}]}
        a = {"findings": [], "class_notes": [], "doctrine": [d]}
        self.assertEqual(kc.analysis_errors(a, reports), [])
        d["quotes"][1]["quote"] = "Both of the solutions"
        self.assertIn("#209", kc.analysis_errors(a, reports)[0])
        d["quotes"].pop()
        self.assertIn("two reports", kc.analysis_errors(a, reports)[0])


class Database(unittest.TestCase):
    def data(self):
        reports = {i: dict(kc.parse_report(b), since=STAMP, body=b, classes=c)
                   for i, b, c in ((30, R30, ["Blademaster"]), (209, R209, []))}
        older = dict(kc.parse_report(R209.replace("Approved ", "Submitted")), since="2026-11-01T10:00:00Z", body="x")
        return {"reports": reports, "old": [older], "discord": [dict(r, source="p") for r in kc.parse_discord(PASTE)],
                "posts": [{"id": 30, "source": "s", "line": 3, "text": "done"}], "findings": [FINDING],
                "class_notes": [{"class": "Blademaster", "basis": "dev", "note": "n", "reports": [30]}],
                "doctrine": [], "list": None}

    def test_round_trip_search_history_and_drafts(self):
        with tempfile.TemporaryDirectory() as d, mock.patch.object(kc, "LOCAL", d):
            draft = dict(kc.parse_report(DRAFT), since="s", body=DRAFT, classes=[])
            kc.build_db(self.data(), kc.db_path(), {2: draft})
            kc.build_db(self.data(), kc.db_path(), {2: draft})  # a rebuild replaces the old database
            con = kc.connect()

            def q(sql):
                return [tuple(r) for r in con.execute(sql)]
            self.assertEqual(q("SELECT id, stage, published FROM report ORDER BY id"),
                             [(2, "draft", 0), (30, "live", 1), (209, "coming", 1)])
            self.assertEqual(q("SELECT rowid FROM report_text WHERE report_text MATCH 'sheathing sword'"), [(30,)])
            self.assertEqual(q("SELECT status, current FROM revision WHERE id = 209 ORDER BY since")[1], ("Approved", 1))
            self.assertEqual(q("SELECT COUNT(*) FROM verdict WHERE id = 209"), [(2,)])
            self.assertEqual(q("SELECT f.title FROM finding f JOIN finding_report x USING(key) WHERE x.id = 30"), [("t",)])
            with self.assertRaises(sqlite3.OperationalError):
                con.execute("DELETE FROM report")  # the query commands cannot write
            con.close()
            for argv, texts in ((["show", "209"], ("Report #209", "earlier, since 2026-11-01", "p 7:11 AM: status: Approved")),
                                (["find", "sheathe sword", "--class", "blademaster"], ("#30 [live] TwoArts", "1 report(s)")),
                                (["sql", "SELECT id FROM post"], ("id\n30",))):
                out = io.StringIO()
                with contextlib.redirect_stdout(out), mock.patch.object(sys, "argv", ["x"] + argv):
                    kc.main()
                for text in texts:
                    self.assertIn(text, out.getvalue())

    def test_an_older_tree_does_not_replace_a_newer_database(self):
        with tempfile.TemporaryDirectory() as d, mock.patch.object(kc, "LOCAL", d):
            new = self.data()
            new["reports"][30]["since"] = "2099-01-01T00:00:00Z"
            kc.build_db(new, kc.db_path())
            with mock.patch.object(kc, "load_all", self.data), mock.patch.object(kc, "pages", lambda data: {}), \
                    contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(SystemExit):
                    kc.build()
                kc.build(force=True)


class Repository(unittest.TestCase):
    def test_every_filed_report_parses_and_none_is_a_draft(self):
        data = kc.load_all()
        self.assertGreaterEqual(len(data["reports"]), 353)
        self.assertEqual({r["stage"] for r in data["reports"].values()} - set(kc.STAGE_TEXT), set())
        self.assertFalse([i for i, r in data["reports"].items() if r["stage"] == "draft"])

    def test_finalised_means_live(self):
        # The proof of STAGES: every report that the change posts of 2026-10-23 name is Finalised.
        data = kc.load_all()
        posted = {p["id"] for p in data["posts"] if p["source"].startswith("classleads_2026-10-23")}
        self.assertEqual(len(posted), 27)
        self.assertEqual({data["reports"][i]["stage"] for i in posted}, {"live"})


if __name__ == "__main__":
    unittest.main()
