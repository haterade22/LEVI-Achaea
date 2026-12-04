"""Tests for tools/decision_import.py (the decision log reader). The Lua suite cannot reach this Python reader.

    python -B tools/test_decision_import.py
"""
import contextlib
import importlib.util
import io
import os
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("decision_import", os.path.join(HERE, "decision_import.py"))
di = importlib.util.module_from_spec(spec)
spec.loader.exec_module(di)

LOG = """# LEVI decision log | version 4.7.535 | started 2026-11-28 14:02:00 | class Magi
# rows: D record, R repeat run, # note. D: <id> <sys>, then labelled fields split on " | ": pick|hold, skip, sent, dropped, facts
14:02:11.204 D 1 basher | pick hellfumes: the proc is ready, 2 denizens here | skip erode: no shield up; quake: on its 30 s cooldown, 12 s left | sent queue addclearfull freestand stand;cast hellfumes | facts hp=62 mp=80
14:02:12.000 D 2 basher | pick hellfumes: the proc is ready, 3 denizens here | skip quake: on its 30 s cooldown, 9 s left | facts hp=60
14:02:20.410 R 2 x14 9.2s
14:02:21.000 D 3 kite | hold not kiting: Prey | facts hp=60
14:02:22.000 D 4 basher | hold nothing was sent and no reason was given | facts hp=59
14:02:23.000 D 5 basher | dropped trait filter: no trait (cast x) | facts hp=59
14:02:24.000 # reloaded, version 4.7.535
"""
PART2 = """# LEVI decision log | version 4.7.535 | started 2026-11-28 14:02:00 | class Magi | part 2
14:05:00.000 R 5 x3 2.0s
14:05:01.000 D 6 kite | hold not kiting: Prey | facts hp=50
"""
FIGHT = """# LEVI fight log | opponent Bob | our class Magi | auto
14:02:10.000 < you hit
14:02:12.500 > cast hellfumes
14:02:30.000 < end
14:09:00.000 < later
"""


def write(folder, name, text):
    path = os.path.join(folder, name)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)
    return path


class Parse(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = self.tmp.name
        self.main = write(self.dir, "2026-11-28_140200_Magi.log", LOG)
        self.part = write(self.dir, "2026-11-28_140200_Magi_part2.log", PART2)

    def tearDown(self):
        self.tmp.cleanup()

    def test_a_d_row_splits_into_its_labelled_fields(self):
        rec = di.parse(self.main)["records"][0]
        self.assertEqual((rec["id"], rec["sys"], rec["pick"]), ("1", "basher", "hellfumes"))
        self.assertEqual(rec["pickWhy"], "the proc is ready, 2 denizens here")
        self.assertEqual(rec["skips"], [("erode", "no shield up"), ("quake", "on its 30 s cooldown, 12 s left")])
        self.assertTrue(rec["sent"].startswith("queue addclearfull"))
        self.assertEqual(rec["facts"], "hp=62 mp=80")

    def test_header_repeat_and_note_rows(self):
        data = di.parse(self.main)
        self.assertEqual(data["header"], {"version": "4.7.535", "started": "2026-11-28 14:02:00", "class": "Magi", "part": 1})
        self.assertEqual(data["repeats"], [{"t": 14 * 3600 + 2 * 60 + 20.41, "id": "2", "n": 14, "dur": 9.2}])
        self.assertIn("reloaded, version 4.7.535", data["notes"])
        self.assertEqual(di.parse(self.part)["header"]["part"], 2)

    def test_the_summary_counts_each_kind(self):
        systems, _ = di.summarise([self.main, self.part])
        b, k = systems["basher"], systems["kite"]
        self.assertEqual(b["records"], 4)
        self.assertEqual(b["picks"]["hellfumes"], 2)
        self.assertEqual(b["silent"], 1)
        self.assertEqual(b["dropped"], 1)
        self.assertEqual((b["repeat_rows"], b["repeat_rounds"]), (2, 15))  # R 2 x14, and R 5 x3 which opens the part file
        self.assertEqual(k["records"], 2)
        self.assertEqual(k["holds"]["not kiting: Prey"], 2)

    def test_skip_reasons_with_other_numbers_are_one_reason(self):
        systems, _ = di.summarise([self.main])
        self.assertEqual(systems["basher"]["skips"]["quake: on its # s cooldown, # s left"], 2)

    def test_part_files_are_one_session(self):
        groups = di.group_sessions([self.part, self.main])
        self.assertEqual(len(groups), 1)
        self.assertEqual([os.path.basename(p) for p in groups[0]],
                         ["2026-11-28_140200_Magi.log", "2026-11-28_140200_Magi_part2.log"])


ECHO_LOG = """# LEVI decision log | version 4.7.603 | started 2026-11-28 14:02:00 | class Magi
# rows: D record, R repeat run, E echo, e echo repeat run, # note
14:02:11.204 D 1 basher | pick hellfumes: the proc is ready | facts hp=62
14:02:12.000 E (MNEM): [swarm] hit and run | one sip, 81%
14:02:13.000 e x3 4.5s
14:02:14.000 E [CURE]: you eat bloodroot.
14:02:15.000 e garbage
"""


class EchoRows(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = self.tmp.name
        self.path = write(self.dir, "2026-11-28_140200_Magi.log", ECHO_LOG)

    def tearDown(self):
        self.tmp.cleanup()

    def test_e_rows_keep_their_text_with_a_bar_in_it(self):
        data = di.parse(self.path)
        self.assertEqual([e["text"] for e in data["echoes"]], ["(MNEM): [swarm] hit and run | one sip, 81%", "[CURE]: you eat bloodroot."])
        self.assertEqual(len(data["records"]), 1)

    def test_an_e_row_is_a_repeat_run_and_a_bad_one_is_skipped(self):
        data = di.parse(self.path)
        self.assertEqual(data["echo_repeats"], [{"t": 14 * 3600 + 2 * 60 + 13.0, "n": 3, "dur": 4.5}])
        self.assertEqual([k for k, _ in data["seq"]], ["D", "E", "e", "E"])

    def test_the_summary_counts_the_repeats_of_an_echo(self):
        s = di.echo_summary([self.path])
        self.assertEqual((s["lines"], s["rounds"]), (2, 4))
        self.assertEqual(s["top"]["(MNEM): [swarm] hit and run | one sip, #%"], 3)

    def test_an_old_file_without_e_rows_still_parses(self):
        old = write(self.dir, "old.log", LOG)
        data = di.parse(old)
        self.assertEqual((data["echoes"], data["echo_repeats"], len(data["records"])), ([], [], 5))
        self.assertEqual(di.echo_summary([old])["lines"], 0)

    def fight_rows(self, start):
        fight = write(self.dir, "2026-11-28_140200_Bob.log", "# LEVI fight log\n14:02:%s < you hit\n14:02:20.000 < end\n" % start)
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            di.main([self.path, "--fight", fight])
        out = buf.getvalue().splitlines()
        return out[0], [r for r in out if r.startswith("[")]

    def test_fight_output_holds_the_echo_rows_in_time_order(self):
        # The span starts at 12.500: the E row at 12.000 is outside it, so the run that repeats it (e x3 at 13.000) is not shown;
        # the malformed row (e garbage) is no data row: it is counted in the head line.
        head, rows = self.fight_rows("12.500")
        self.assertEqual([r.split()[0] + " " + r.split()[2] for r in rows], ["[fight] <", "[why] E", "[fight] <"])
        self.assertIn("1 decision row(s), 1 malformed repeat row(s) not shown", head)
        self.assertFalse(any("garbage" in r or " e x3" in r for r in rows))

    def test_fight_output_shows_a_run_when_its_echo_row_is_inside_the_span(self):
        head, rows = self.fight_rows("11.500")
        self.assertEqual([r.split()[0] + " " + r.split()[2] for r in rows], ["[fight] <", "[why] E", "[why] e", "[why] E", "[fight] <"])
        self.assertIn("1 malformed", head)

    def test_parse_counts_the_malformed_repeat_row(self):
        self.assertEqual(di.parse(self.path)["malformed"], 1)


class Main(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = self.tmp.name
        self.src = os.path.join(self.dir, "src")
        self.dest = os.path.join(self.dir, "dest")
        os.makedirs(self.src)
        self.main = write(self.src, "2026-11-28_140200_Magi.log", LOG)
        self.fight = write(self.dir, "2026-11-28_140205_Bob.log", FIGHT)

    def tearDown(self):
        self.tmp.cleanup()

    def run_main(self, *args):
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            di.main(list(args))
        return buf.getvalue()

    def test_files_unedited_and_a_second_run_copies_nothing(self):
        out = self.run_main(self.main, "--dest", self.dest)
        self.assertIn("1 log(s): copied 1, 0 already filed", out)
        self.assertIn('"nothing was sent and no reason was given": 1', out)
        with open(self.main, "rb") as a, open(os.path.join(self.dest, os.path.basename(self.main)), "rb") as b:
            self.assertEqual(a.read(), b.read())
        self.assertIn("copied 0, 1 already filed", self.run_main(self.main, "--dest", self.dest))

    def test_dry_run_copies_nothing(self):
        self.run_main(self.main, "--dest", self.dest, "--dry-run")
        self.assertFalse(os.path.exists(self.dest))

    def test_fight_merges_in_time_order_and_never_touches_the_fight_log(self):
        with open(self.fight, "rb") as fh:
            before = fh.read()
        out = self.run_main(self.main, "--fight", self.fight, "--dest", self.dest).splitlines()
        rows = [r for r in out if r.startswith("[")]
        stamps = [r.split()[1] for r in rows]
        self.assertEqual(stamps, sorted(stamps))
        self.assertTrue(any(r.startswith("[why]") and " D 1 basher" in r for r in rows))
        self.assertTrue(any(r.startswith("[fight]") and "cast hellfumes" in r for r in rows))
        self.assertFalse(any("later" in r for r in rows if r.startswith("[why]")))
        with open(self.fight, "rb") as fh:
            self.assertEqual(fh.read(), before)
        self.assertFalse(os.path.exists(self.dest))


if __name__ == "__main__":
    unittest.main()
