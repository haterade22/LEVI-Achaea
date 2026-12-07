#!/usr/bin/env python3
"""Tests of the decisions of tools/check_processes.py: each judge gets made-up evidence and must give the status a person expects."""
import os
import sys
import tempfile
import time
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_processes as cp  # noqa: E402

NOW = time.mktime(time.strptime("2026-12-07 09:30", "%Y-%m-%d %H:%M"))


class Judges(unittest.TestCase):
    def test_runs(self):
        ok = [{"status": "completed", "conclusion": "success", "createdAt": "b"}, {"status": "completed", "conclusion": "failure", "createdAt": "a"}]
        self.assertEqual(cp.judge_runs(ok), ("OK", "last b success; 1 of 2 failed"))
        self.assertEqual(cp.judge_runs(list(reversed(ok)))[0], "FAIL", "the newest run failed")
        self.assertEqual(cp.judge_runs([{"status": "in_progress"}])[0], "UNVERIFIED")
        self.assertEqual(cp.judge_runs(None)[0], "UNVERIFIED")
        cancelled = [{"status": "completed", "conclusion": "cancelled", "createdAt": "c"}] + ok
        self.assertEqual(cp.judge_runs(cancelled), ("OK", "last b success; 1 of 2 failed"), "a cancelled run is no answer")

    def test_task(self):
        self.assertEqual(cp.judge_task({"found": True, "last": NOW - 600, "result": 0}, 900, NOW)[0], "OK")
        self.assertEqual(cp.judge_task({"found": True, "last": NOW - 3600, "result": 0}, 900, NOW)[0], "LATE", "two runs missed")
        self.assertEqual(cp.judge_task({"found": True, "last": NOW - 600, "result": 1}, 900, NOW)[0], "FAIL")
        self.assertEqual(cp.judge_task({"found": True, "last": NOW - 60, "result": 0x41301}, 900, NOW)[0], "OK", "it runs now")
        self.assertEqual(cp.judge_task({"found": False}, 900, NOW)[0], "FAIL")
        self.assertEqual(cp.judge_task({"found": True, "state": "Disabled", "result": 0}, 900, NOW)[0], "LATE")
        self.assertEqual(cp.judge_task(None, 900, NOW)[0], "UNVERIFIED")
        self.assertEqual(cp.judge_task({"found": True, "last": None, "result": 0x41303}, 900, NOW)[0], "LATE", "never ran yet")

    def test_refresh(self):
        log = ("--- 2026-12-04 05:20 run\nreview opened pull request 178\n"
               "--- 2026-12-07 05:20 run\nnot due: the last run was 2026-12-04, and 7 days lie between two runs\n")
        self.assertEqual(cp.judge_refresh(log, NOW), ("OK", "last run 2026-12-07; last review 2026-12-04"))
        self.assertEqual(cp.judge_refresh(log.replace("2026-12-07 05:20", "2026-12-03 05:20"), NOW)[0], "LATE", "no run for 4 days")
        old = "--- 2026-12-07 05:20 run\nnot due: the last run was 2026-11-20, and 7 days lie between two runs\n"
        self.assertEqual(cp.judge_refresh(old, NOW)[0], "LATE", "the weekly review is 17 days old")
        self.assertEqual(cp.judge_refresh("--- 2026-12-07 05:20 run\nTraceback (most recent call last):\n", NOW)[0], "FAIL")
        self.assertEqual(cp.judge_refresh(None, NOW)[0], "UNVERIFIED")

    def test_wade_rows(self):
        self.assertEqual(cp.judge_wade_report({"report_at": NOW - 3600}, NOW)[0], "OK")
        self.assertEqual(cp.judge_wade_report({"report_at": NOW - 30 * 3600}, NOW)[0], "LATE")
        self.assertEqual(cp.judge_deaths({"a": NOW - 7200, "b": NOW - 60}, {"a"}, NOW), ("OK", "2 deaths written, 1 explained"),
                         "b is a minute old: the task has an hour")
        self.assertEqual(cp.judge_deaths({"a": NOW - 7200}, set(), NOW)[0], "LATE")
        # a death outside the tower (020 slainOutside) is never explained (tools/wade_death.py logs()): it is not late
        self.assertEqual(cp.judge_deaths({"a": NOW - 7200, "out_2026-12-07_110001": NOW - 7200}, {"a"}, NOW),
                         ("OK", "1 deaths written, 1 explained"))
        self.assertEqual(cp.judge_fixes(["fix 2026-12-07_090217: waits, 3 fixes are ready and not released: x"])[0], "LATE")
        self.assertEqual(cp.judge_fixes(["fix a: made death/a", "other"])[0], "OK")
        self.assertEqual(cp.judge_fixes([])[0], "UNVERIFIED")
        self.assertEqual(cp.judge_review(["review: no (0 new finished wades in the log, 3 are needed)"])[0], "OK")
        self.assertEqual(cp.judge_review(["review: failed: claude exited 1"])[0], "FAIL")

    def test_update_and_written(self):
        self.assertEqual(cp.judge_update("4.7.614", "4.7.618")[0], "LATE")
        self.assertEqual(cp.judge_update("4.7.618", "4.7.618")[0], "OK")
        self.assertEqual(cp.judge_update("4.7.99", "4.7.100")[0], "LATE", "versions compare as numbers, not text")
        self.assertEqual(cp.judge_update(None, "4.7.618")[0], "UNVERIFIED")
        self.assertEqual(cp.judge_update("4.7.618", "dmap-v1.0.0")[0], "UNVERIFIED", "another release is no version")
        self.assertEqual(cp.judge_written(None, NOW, "x")[0], "FAIL")
        self.assertEqual(cp.judge_written(None, NOW, "x", home_seen=False)[0], "UNVERIFIED", "the profile is not on this machine")
        self.assertEqual(cp.judge_written(NOW - 3600, NOW, "x")[0], "OK")
        self.assertEqual(cp.judge_written(NOW - 3 * 86400, NOW, "x")[0], "LATE")
        self.assertEqual(cp.judge_written(None, NOW, "x")[0], "FAIL")
        self.assertEqual(cp.judge_written(NOW, None, "x")[0], "UNVERIFIED")

    def test_write_register_changes_only_the_last_two_cells(self):
        page = ("# t\n\n| Id | a | Status, last checked | Evidence |\n|---|---|---|---|\n"
                "| `gh-build` | the build | OK 2026-12-01 | old |\n| `other` | keep | OK 2026-12-01 | keep |\n")
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "p.md")
            with open(path, "w", encoding="utf-8") as f:
                f.write(page)
            before, cp.REGISTER = cp.REGISTER, path
            try:
                cp.write_register([{"id": "gh-build", "status": "FAIL", "evidence": "last x failure | y"}], "2026-12-07")
            finally:
                cp.REGISTER = before
            with open(path, encoding="utf-8") as f:
                out = f.read()
        self.assertIn("| `gh-build` | the build | FAIL 2026-12-07 | last x failure / y |", out)
        self.assertIn("| `other` | keep | OK 2026-12-01 | keep |", out)


if __name__ == "__main__":
    unittest.main()
