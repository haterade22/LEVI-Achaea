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


class Issues(unittest.TestCase):
    """--issue: one open issue for each FAIL row, never a second one, and none when the open issues cannot be read."""

    def fake(self, listed, code=0):
        calls = []

        def runner(argv, timeout=60):
            calls.append(argv)
            if argv[:3] == ["gh", "issue", "list"]:
                return code, listed
            return 0, "https://github.com/x/y/issues/9\n"
        return runner, calls

    def test_one_issue_per_new_fail(self):
        rows = [{"id": "a", "status": "OK", "evidence": "e"}, {"id": "b", "status": "FAIL", "evidence": "broke"},
                {"id": "c", "status": "FAIL", "evidence": "broke too"}]
        runner, calls = self.fake('[{"title": "Process check FAIL: c"}]')
        lines = cp.open_issues(rows, runner)
        creates = [c for c in calls if c[:3] == ["gh", "issue", "create"]]
        self.assertEqual(len(creates), 1, "c has an open issue: only b gets one")
        self.assertIn("Process check FAIL: b", creates[0])
        self.assertIn("broke", creates[0][-1])
        self.assertEqual(lines, ["issue: b https://github.com/x/y/issues/9", "issue: c already has an open issue"])

    def test_no_fail_asks_nothing(self):
        runner, calls = self.fake("[]")
        self.assertEqual(cp.open_issues([{"id": "a", "status": "LATE", "evidence": "e"}], runner), [])
        self.assertEqual(calls, [], "LATE and UNVERIFIED open no issue")

    def test_unreadable_list_opens_none(self):
        runner, calls = self.fake("gh: not logged in", code=1)
        lines = cp.open_issues([{"id": "b", "status": "FAIL", "evidence": "e"}], runner)
        self.assertFalse([c for c in calls if c[:3] == ["gh", "issue", "create"]])
        self.assertIn("could not be read", lines[0])

    def test_issue_run_exits_0_so_the_task_row_stays_ok(self):
        saved = cp.rows, cp.open_issues
        cp.rows = lambda now=None: [{"id": "b", "status": "FAIL", "evidence": "e"}]
        cp.open_issues = lambda results, runner=None: ["issue: b opened"]
        try:
            self.assertEqual(cp.main(["--json"]), 1, "a plain run says FAIL by its exit code")
            self.assertEqual(cp.main(["--json", "--issue"]), 0, "the daily task: the issue is the alarm, not the exit code")
            with tempfile.TemporaryDirectory() as d:
                log = os.path.join(d, "new", "check.log")
                cp.main(["--json", "--issue", "--log", log])
                with open(log, encoding="utf-8") as f:
                    self.assertIn("issue: b opened", f.read(), "the folder is made and the issue line is logged")
        finally:
            cp.rows, cp.open_issues = saved


if __name__ == "__main__":
    unittest.main()
