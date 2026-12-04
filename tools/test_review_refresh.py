"""Tests for the review refresh of this repository: the pipeline (tools/review_refresh.py), its kit and the review's own files.

    python -B tools/test_review_refresh.py          # the kit and the review files, and the pipeline when it changed
    python -B tools/test_review_refresh.py --all    # everything (some minutes: each pipeline test makes a git repository)

tools/tests/test_review_refresh.py came with the package and stays as it came, so that a later version can replace it. This file adds
what is LEVI's own. The pipeline tests run when a pipeline file differs from origin/main, when git cannot say, with --all, and always
in CI. Otherwise the same bytes passed them on main, and a push does not wait for them again: the run says so.

Doc: docs/ai-includes/review-refresh.md
"""
import os
import re
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from tools import review_refresh as rr  # noqa: E402
from tools.tests import test_review_refresh as package  # noqa: E402

PIPELINE = ["tools/review_refresh.py", "tools/tests/test_review_refresh.py", "tools/test_review_refresh.py"]
REVIEW = ROOT / ".claude" / "skills" / "deep-review"


class ChangelogEvidenceTests(package.RefreshCase):
    """LEVI's addition to the tool: a changelog holds one record for each entry."""

    def setUp(self):
        super().setUp()
        config = self.repo / "tools/review_refresh_kit/config.toml"
        text = config.read_text(encoding="utf-8")
        for old, new in (("days_between_runs = 7", 'days_between_runs = 7\nentry_files = ["CHANGELOG.md"]'),
                         ('"docs/lessons/*.md"', '"docs/lessons/*.md", "CHANGELOG.md"'),
                         ('lesson_heading = "### "', 'lesson_heading = "##"')):
            self.assertIn(old, text)
            text = text.replace(old, new)
        config.write_text(text, encoding="utf-8")
        self.changelog("2026-02-05", "2026-02-04", "2026-01-01")

    def changelog(self, *days):
        self.write("CHANGELOG.md", "# Changelog\n\n" + "".join(f"## {d} - v1: fix of {d}\n\nWhy {d}.\n\n### How\n\ntext\n\n" for d in days))
        self.commit("changelog " + days[0])

    def refreshed(self):
        """A refresh record that read everything up to the commit of now."""
        base = self.git("rev-parse", "HEAD").strip()
        self.write("docs/reviews/refresh-2026-02-06.md", f"# R\n\nRead up to trunk commit: {base}\n")
        self.commit("refresh")

    def test_each_new_dated_entry_is_a_record(self):
        _, out = self.call("due")
        self.assertIn("6 new records", out)  # three root cause records and three entries; "### How" has no date in its heading

    def test_only_entries_since_the_commit_that_was_read_count(self):
        self.refreshed()
        self.assertIn("0 new records", self.call("due")[1])
        self.changelog("2026-02-07", "2026-02-05", "2026-02-04", "2026-01-01")
        self.assertIn("1 new records", self.call("due")[1])

    def test_the_pack_holds_the_new_entry_and_not_the_old_ones(self):
        self.refreshed()
        self.changelog("2026-02-07", "2026-02-05", "2026-02-04", "2026-01-01")
        self.assertEqual(self.call("pack", "--out", str(self.tmp / "p"))[0], 0)
        text = "".join(p.read_text(encoding="utf-8") for p in (self.tmp / "p").glob("part_*.md"))
        self.assertIn("# CHANGELOG.md\n## 2026-02-07", text)
        self.assertNotIn("fix of 2026-02-05", text)

    def test_an_entry_file_that_is_gone_is_cannot_tell(self):
        (self.repo / "CHANGELOG.md").unlink()
        self.commit("gone")
        rc, out = self.call("due")
        self.assertEqual((rc, "does not hold it" in out), (2, True), out)

    def test_a_long_changelog_reaches_several_readers_and_no_entry_is_cut(self):
        cfg = rr.load_config(self.repo, self.repo / "tools/review_refresh_kit")
        entries = [f"## 2026-02-{d:02d} - v{d}: x\n\n" + f"line {d} " * 900 for d in range(1, 21)]
        blocks = rr.lesson_blocks("CHANGELOG.md", "# C\n\n" + "\n\n".join(entries), "2026-01-01", cfg)
        self.assertTrue(all(b.startswith("\n\n# CHANGELOG.md\n## 2026-") for b in blocks))
        parts = rr.split_parts(blocks, 4, 10 ** 6)
        self.assertEqual(len(parts), 4)
        for entry in entries:
            self.assertEqual(sum(entry.strip() in part for part in parts), 1)


class LeviReviewTests(unittest.TestCase):
    """The review's own files: what a person would find on the first read, found by a machine."""

    def setUp(self):
        self.cfg = rr.load_config(ROOT, ROOT / "tools" / "review_refresh_kit")
        self.skill = (REVIEW / "SKILL.md").read_text(encoding="utf-8")
        self.lenses = sorted(p.name for p in (REVIEW / "lenses").glob("*.md"))

    def test_the_skill_names_each_checklist_and_no_other(self):
        self.assertTrue(self.lenses, "no checklist")
        named = set(re.findall(r"`([a-z-]+\.md)`", self.skill)) - {"reviewer.md"}
        self.assertEqual(sorted(named), self.lenses)

    def test_each_path_and_name_in_the_review_files_exists(self):
        machine = rr.Machine()
        files = rr.git(machine, ROOT, "ls-files", "--cached", "--others", "--exclude-standard").splitlines()
        self.assertTrue([f for f in files if rr.matches(f, self.cfg["review.files"])], "no review file")
        self.assertEqual(rr.unknown_names(self.cfg, machine, ROOT, files), [])

    def test_each_checklist_ends_with_its_output_format(self):
        for name in self.lenses:
            self.assertRegex((REVIEW / "lenses" / name).read_text(encoding="utf-8"), r"(?m)^OUTPUT: ", name)

    def test_a_replay_case_shows_what_a_good_answer_holds(self):
        """`samples` proves the patterns: the package's test matches each pattern with each sample."""
        for path in sorted((ROOT / "tools/review_refresh_kit/cases").glob("*.toml")):
            self.assertTrue(tomllib.loads(path.read_text(encoding="utf-8")).get("samples"), path.name)

    def test_a_replay_case_refuses_an_answer_that_did_not_find_the_defect(self):
        """A pattern that fits each answer about the file proves nothing (the first patterns accepted six of six such answers)."""
        for path in sorted((ROOT / "tools/review_refresh_kit/cases").glob("*.toml")):
            case = tomllib.loads(path.read_text(encoding="utf-8"))
            self.assertGreaterEqual(len(case.get("bad_samples", [])), 2, path.name)
            for answer in case["bad_samples"]:
                self.assertFalse(all(re.search(p, answer, re.IGNORECASE | re.DOTALL) for p in case["expect"]), f"{path.name}: {answer}")

    def test_a_name_that_only_the_changelog_keeps_is_unknown(self):
        """ataxia_bluntWield was deleted in v4.7.591, and the changelog still names it."""
        with tempfile.TemporaryDirectory() as tmp:
            tree = Path(tmp)
            for path, text in ((".claude/skills/deep-review/a.md", "`ataxia_gone` and `ataxia_here`"), ("CHANGELOG.md", "ataxia_gone left"),
                               ("src_new/scripts/a.lua", "function ataxia_here() end")):
                (tree / path).parent.mkdir(parents=True, exist_ok=True)
                (tree / path).write_text(text, encoding="utf-8")
            for args in (["init", "-q"], ["add", "-A"]):
                subprocess.run(["git", *args], cwd=tree, check=True, capture_output=True)
            files = [".claude/skills/deep-review/a.md", "CHANGELOG.md", "src_new/scripts/a.lua"]
            self.assertEqual(rr.unknown_names(self.cfg, rr.Machine(), tree, files), ["`ataxia_gone` .claude/skills/deep-review/a.md:1"])

    def test_what_is_published_holds_no_private_text(self):
        sys.path.insert(0, str(ROOT / "tools/review_refresh_kit"))
        import public_text
        for private in ("read C:\\Users\\x\\y", "see c:/users/x", "\\Users\\x\\y", "/Users/x", "/home/x/y", "mail a.b@mail.com", "ghp_" + "a1" * 10):
            self.assertEqual(len(public_text.findings("ok\n" + private)), 1, private)
        fine = "C:/Python314/python.exe, E:/LEVI-Review-Refresh, src_new/scripts/a.lua:3, `@reviewer`, noreply@anthropic.com, git@github.com:a/b.git, 1+u@users.noreply.github.com, src/users/x"
        self.assertEqual(public_text.findings(fine), [])
        script = "tools/review_refresh_kit/public_text.py"
        self.assertIn(script, [word for check in self.cfg["commit.checks"] for word in check])
        done = subprocess.run([sys.executable, "-B", script, str(ROOT / "version.txt")], cwd=ROOT, capture_output=True)
        self.assertEqual(done.returncode, 0)

    def test_a_replay_case_takes_its_own_example_out_of_the_checklist(self):
        """A redacted text that the checklist does not hold any more takes nothing out: the replay would hand over the answer."""
        for path in sorted((ROOT / "tools/review_refresh_kit/cases").glob("*.toml")):
            case = tomllib.loads(path.read_text(encoding="utf-8"))
            text = (REVIEW / "lenses" / case["lens"]).read_text(encoding="utf-8")
            for words in case["redact"]:
                self.assertIn(words, text, path.name)
                text = text.replace(words, "(example)")
            version = re.search(r"v4\.\d+\.\d+", path.read_text(encoding="utf-8").split("\n")[0]).group()
            self.assertNotIn(version, text, f"{path.name}: the checklist still tells the story of {version}")

    def test_the_editor_may_not_change_shipped_code_or_the_rules(self):
        allowed, locked = [*self.cfg["review.files"], *self.cfg["review.also_editable"]], self.cfg["review.locked"]
        for path in ("src_new/scripts/_groups.yaml", "src_new/tests/test_runner.lua", "src_new/tests/mock_mudlet.lua", "kb/INDEX.md",
                     "tools/ci_steps.json", "tools/check_orphans.py", ".github/workflows/build.yml", ".githooks/pre-push", "version.txt",
                     "CHANGELOG.md", ".claude/AGENTS.md", "docs/adrs/002-knowledge-delivery-tiers.md", "docs/ai-includes/review-refresh.md"):
            self.assertFalse(rr.matches(path, allowed) and not rr.matches(path, locked), path)
        gate = "src_new/tests/test_new_gate.lua"
        self.assertTrue(rr.matches(gate, allowed) and not rr.matches(gate, locked))


def pipeline_changed() -> bool:
    """Whether a pipeline file differs from origin/main. True when git cannot say."""
    diff = subprocess.run(["git", "diff", "--quiet", "origin/main", "--", *PIPELINE], cwd=ROOT, capture_output=True)
    there = subprocess.run(["git", "ls-files", "--error-unmatch", "--", *PIPELINE], cwd=ROOT, capture_output=True)
    return diff.returncode != 0 or there.returncode != 0


def main() -> int:
    everything = "--all" in sys.argv or bool(os.environ.get("CI")) or pipeline_changed()
    load = unittest.defaultTestLoader.loadTestsFromTestCase
    suite = unittest.TestSuite([load(LeviReviewTests), load(package.ShippedKitTests)])
    if everything:
        suite.addTest(load(ChangelogEvidenceTests))
        suite.addTests(load(case) for name, case in sorted(vars(package).items())
                       if isinstance(case, type) and issubclass(case, unittest.TestCase) and name not in ("RefreshCase", "ShippedKitTests"))
    result = unittest.TextTestRunner(verbosity=1).run(suite)
    if not everything:
        print("The pipeline tests did not run: the bytes of %s are those of origin/main, where CI ran them. --all runs them." % ", ".join(PIPELINE))
    return 0 if result.wasSuccessful() and result.testsRun else 1


if __name__ == "__main__":
    sys.exit(main())
