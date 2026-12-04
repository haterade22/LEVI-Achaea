"""Tests for tools/review_scope.py and for the rule it applies, .claude/skills/deep-review/scope.toml.

    python -B tools/test_review_scope.py
"""
import contextlib
import io
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import ci_local  # noqa: E402
import review_scope as rs  # noqa: E402

LEVI = "src_new/scripts/levi_ataxia/levi/"
TRIGGERS = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
SKILL = rs.ROOT / ".claude/skills/deep-review"


class TheRule(unittest.TestCase):
    """What this repository asks for, with one real kind of change for each row. A weaker rule fails here, whoever writes it."""

    @classmethod
    def setUpClass(cls):
        cls.rule = rs.load_rule(rs.ROOT)

    def ask(self, changed):
        result = rs.decide(self.rule, changed)
        return result["tier"], sorted(f[:-3] for f in result["lenses"]), result["reviewers"]

    def test_a_document_owes_no_review(self):
        for path in ("CHANGELOG.md", "kb/mechanics/foundations.md", ".claude/classes/psion.md", "docs/plans/x.md"):
            self.assertEqual(self.ask({path: ["send('x')"]}), (3, [], "no reviewer"), path)

    def test_the_tower_and_the_shared_core_are_tier_1_at_any_size(self):
        for path in ("ataxia/mnemosyne/009_Swarm_Tactics.lua", "ataxia/basher/001_Bashing_Functions.lua", "ataxia/004_Aff_gains_losses.lua",
                     "ataxia/ataxia/003_Queueing_Related.lua", "ataxia/can(x)/003_Lock_breakers.lua", "ataxia/update_stuff/004_ataxia_Vitals_Update.lua",
                     "levi_scripts/algedonic_defense_1.0/003_Kill_Alarms.lua", "levi_scripts/class_detect/001_Class_Detect_Engine.lua",
                     "ataxia/misc_scripts/021_Auto_Update.lua", "ataxia/misc_scripts/031_Traits.lua"):
            self.assertEqual(self.ask({LEVI + path: ["local x = 1"]}), (1, ["state"], "one Opus reviewer for all of them"), path)

    def test_a_class_script_is_tier_2_and_a_large_change_of_it_is_tier_1(self):
        path = LEVI + "levi_scripts/psion/001_x.lua"
        self.assertEqual(self.ask({path: ["local x = 1"]}), (2, ["state"], "one Opus reviewer for all of them"))
        self.assertEqual(self.ask({path: ["local x = 1"] * 400})[0], 1)
        self.assertEqual(self.ask({path: ["local x = 1"] * 399})[0], 2)

    def test_a_script_without_combat_logic_and_a_small_trigger_need_no_opus(self):
        for path in (LEVI + "ataxia/gui_stuff/001_x.lua", LEVI + "levi_scripts/item_catalog/001_x.lua", TRIGGERS + "general/025_Burns_Tracking.lua",
                     "dmap_src/scripts/dementia_mapper/001_x.lua"):
            self.assertEqual(self.ask({path: ["local x = 1"]})[2], "one Sonnet reviewer for all of them", path)

    def test_the_other_package_owes_a_review_too(self):
        self.assertEqual(self.ask({"dmap_src/scripts/dementia_mapper/001_x.lua": ["send('x')"]})[:2], (2, ["commands", "state"]))
        self.assertEqual(self.ask({"dmap_src/tests/test_dmap.lua": ["x"]})[:2], (2, ["tests-and-tools"]))

    def test_a_tier_1_change_from_250_lines_gets_one_reviewer_for_each_checklist(self):
        path = LEVI + "ataxia/mnemosyne/008_Explorer.lua"
        self.assertIn("for each checklist", self.ask({path: ["x()"] * 250})[2])
        self.assertIn("for all of them", self.ask({path: ["x()"] * 249})[2])

    def test_what_the_changed_lines_hold_picks_the_checklists(self):
        path = LEVI + "levi_scripts/psion/001_x.lua"
        for line, lens in (('send("queue addclear free stand")', "commands"), ("combatQueue(cmd)", "commands"), ("tempTimer(2, f)", "commands"),
                           ('return "weave cleave " .. target', "commands"), ("ataxia_rawSend(cmd)", "commands"),
                           ('ataxia_queueChain("free", "lvmove", dir)', "commands"), ('ataxia_setAffPrio("asthma", 1)', "commands"), ("mmp.gotoRoom(1)", "commands"),
                           ("M._busy = true", "saved-data"), ("M.run.active = true", "saved-data"), ("S._backDir = dir", "saved-data"),
                           ('tempRegexTrigger("^x$", f)', "triggers"), ("local hp = gmcp.Char.Vitals.hp", "triggers"), ('if s:match("%d") then', "triggers"),
                           ("ataxia_saveSettings(false)", "saved-data"), ("ataxia.settings.raid = {}", "saved-data"),
                           ("ataxiaBasher.delay = 4", "saved-data"), ("if partyrelay == nil then partyrelay = true end", "saved-data")):
            self.assertIn(lens, self.ask({path: [line]})[1], line)

    def test_a_trigger_file_always_gets_the_trigger_checklist(self):
        self.assertEqual(self.ask({TRIGGERS + "general/025_Burns_Tracking.lua": ["  type: 1"]})[1], ["state", "triggers"])

    def test_tests_and_tools_are_tier_2_with_their_own_checklist(self):
        for path in ("src_new/tests/test_x.lua", "tools/check_wrap.py", ".githooks/pre-push", ".github/workflows/build.yml", "build.sh",
                     ".claude/skills/deep-review/scope.toml"):
            self.assertEqual(self.ask({path: ["x"]}), (2, ["tests-and-tools"], "one Sonnet reviewer for all of them"), path)

    def test_the_rule_names_each_checklist_file_and_no_other(self):
        self.assertEqual({lens["file"] for lens in self.rule["lens"]}, {p.name for p in (SKILL / "lenses").glob("*.md")})

    def test_each_folder_with_lua_is_in_the_rule_or_does_not_ship(self):
        """dmap_src, the second package, owed no review in the first version of the rule."""
        does_not_ship = {".claude": "templates and old code of the documents", "muddler_project": "generated from src_new"}
        files = [f for f in rs.git(rs.ROOT, "ls-files", "--cached", "--others", "--exclude-standard", "*.lua").splitlines() if "/" in f]
        named = {g.split("/")[0] for g in self.rule["shipped"] + [g for lens in self.rule["lens"] for g in lens["paths"]]}
        self.assertEqual({f.split("/")[0] for f in files} - named - set(does_not_ship), set())
        self.assertIn("src_new", {f.split("/")[0] for f in files})

    def test_each_path_of_the_rule_matches_a_file_of_the_repository(self):
        files = rs.git(rs.ROOT, "ls-files", "--cached", "--others", "--exclude-standard").splitlines()
        globs = self.rule["shipped"] + self.rule["combat"] + self.rule["no_combat"] + [g for row in self.rule["tier1"] + self.rule["lens"] for g in row["paths"]]
        self.assertGreater(len(globs), 20)
        self.assertEqual([g for g in globs if not any(rs.matches(f, [g]) for f in files)], [])


class TheDiff(unittest.TestCase):
    def test_a_removed_comment_is_a_line_and_not_a_path(self):
        diff = ("diff --git a/x/a (b).lua b/x/a (b).lua\nindex 1..2 100644\n--- a/x/a (b).lua\t\n+++ b/x/a (b).lua\t\n@@ -1,2 +1 @@\n"
                "--- a/not a path, a Lua comment\n-local y = 2\n+++ b/also text\n"
                "diff --git a/gone.lua b/gone.lua\ndeleted file mode 100644\n--- a/gone.lua\n+++ /dev/null\n@@ -1 +0,0 @@\n-send('x')\n")
        self.assertEqual(rs.parse_diff(diff), {"x/a (b).lua": ["-- a/not a path, a Lua comment", "local y = 2", "++ b/also text"],
                                               "gone.lua": ["send('x')"]})

    def repo(self, root):
        def git(*args):
            subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false", *args],
                           cwd=root, check=True, capture_output=True)
        (root / "src_new/scripts/basher").mkdir(parents=True)
        (root / ".claude/skills/deep-review").mkdir(parents=True)
        (root / rs.RULE).write_bytes((rs.ROOT / rs.RULE).read_bytes())
        (root / "src_new/scripts/basher/1.lua").write_text("a = 1\n", encoding="utf-8")
        git("init", "-q", "-b", "main")
        git("add", "-A")
        git("commit", "-q", "-m", "one")
        git("update-ref", "refs/remotes/origin/main", "HEAD")
        return git

    def run_main(self, root, *args):
        with contextlib.redirect_stdout(io.StringIO()) as out:
            return rs.main(list(args), root=root), out.getvalue()

    def test_a_branch_counts_commits_the_working_tree_and_new_files(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            git = self.repo(root)
            self.assertIn("none owed", self.run_main(root)[1])
            (root / "src_new/scripts/basher/1.lua").write_text("a = 1\nsend('x')\n", encoding="utf-8")
            status, said = self.run_main(root)
            self.assertEqual((status, "tier 1" in said, "commands.md" in said), (0, True, True), said)
            git("commit", "-qam", "two")
            self.assertIn("commands.md", self.run_main(root)[1])
            (root / "src_new/triggers").mkdir()
            (root / "src_new/triggers/new.lua").write_text("x\n", encoding="utf-8")
            self.assertIn("triggers.md", self.run_main(root)[1])
            self.assertIn("commands.md", self.run_main(root, "--commit", "HEAD")[1])
            self.assertIn("state.md", self.run_main(root, "--files", "src_new/scripts/**")[1])
            self.assertEqual(rs.branch_line(root).count("\n"), 0)

    def test_the_git_config_and_unreadable_files_change_nothing(self):
        for option in ("diff.noprefix", "diff.mnemonicPrefix"):
            with tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                git = self.repo(root)
                git("config", option, "true")
                (root / "src_new/scripts/basher/1.lua").write_text("a = 1\nsend('x')\n", encoding="utf-8")
                self.assertIn("tier 1", self.run_main(root)[1], option)
                (root / "src_new/scripts/basher/1.lua").unlink()
                self.assertEqual(self.run_main(root, "--files", "src_new/**")[0], 0)

    def test_what_it_cannot_tell_is_said_and_is_no_pass(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.repo(root)
            self.assertEqual(self.run_main(root, "--files", "nothing/**")[0], 2)
            self.assertEqual(self.run_main(root, "--commit", "0000000")[0], 2)
            (root / rs.RULE).write_text("tier1 = [", encoding="utf-8")
            self.assertEqual(self.run_main(root)[0], 2)
            self.assertIn("cannot tell", rs.branch_line(root))


class ItIsSaid(unittest.TestCase):
    def test_the_local_check_ends_with_the_review_that_is_owed(self):
        """A review that nobody has to remember: the old one never ran."""
        with contextlib.redirect_stdout(io.StringIO()) as out:
            ci_local.main(["--only", "wrap", "--no-remote"])
        self.assertEqual([row for row in out.getvalue().splitlines() if row.startswith("Review: ")], [rs.branch_line()])

    def test_the_skill_names_the_tool_and_holds_no_second_rule(self):
        skill = (SKILL / "SKILL.md").read_text(encoding="utf-8")
        self.assertIn("tools/review_scope.py", skill)
        self.assertFalse(re.findall(r"src_new/scripts/\S+", skill))


if __name__ == "__main__":
    unittest.main()
