"""Tests for tools/tutorial_pages.py: the gate must fail on a lesson that teaches something wrong.

    python -B tools/test_tutorial_pages.py

The real aliases, keys and lessons are read once. Each test changes one command and names the finding it wants.
"""
import contextlib
import copy
import io
import os
import sys
import tempfile
import unittest
import warnings
from unittest import mock

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import tutorial_pages as tp  # noqa: E402

CHAPTERS = tp.load_lessons()
ALIASES = tp.active_aliases()


def setUpModule():
    # The tool reads each file with open().read(); unittest would print a ResourceWarning for each.
    warnings.simplefilter("ignore", ResourceWarning)


def with_command(command, **more):
    """The real lessons, and one more command in the first one."""
    chapters = copy.deepcopy(CHAPTERS)
    chapters[0]["lessons"][0]["cmds"].append({"cmd": command, "what": more.get("what", "x"), "game": more.get("game", False)})
    return chapters


class Gate(unittest.TestCase):
    def bad(self, chapters, part):
        found = tp.findings(chapters, ALIASES)
        self.assertEqual(len(found), 1, found)
        self.assertIn(part, found[0])

    def good(self, *commands):
        for command in commands:
            self.assertEqual(tp.findings(with_command(command), ALIASES), [], command)

    def test_the_lessons_of_this_tree_are_clean(self):
        self.assertEqual(tp.findings(CHAPTERS, ALIASES), [])
        self.assertGreater(sum(len(c["lessons"]) for c in CHAPTERS), 40)
        self.assertGreater(len(ALIASES), 400)

    def test_a_command_that_no_alias_takes(self):
        self.bad(with_command("bash faster"), "no active alias takes 'bash faster'")

    def test_a_command_in_the_middle_of_a_sentence(self):
        self.bad(with_command("bash pause", what="see {bash faster}"), "bash faster")

    def test_a_game_command_is_not_checked(self):
        self.assertEqual(tp.findings(with_command("wade still", game=True, what="and {!boon reroll}"), ALIASES), [])

    def test_the_second_word_of_an_alias_that_takes_any_text(self):
        for command, word in (("mnem swarm jump off", "jump"), ("levi setup wings", "wings"), ("gearaudit finest", "finest"),
                              ("catalog look", "look"), ("armour wear <name>", "wear")):
            self.bad(with_command(command), 'does not read the word "%s"' % word)
        self.good("mnem swarm leap off", "levi setup weapons set staff <id>", "gearaudit bis", "catalog show [type]")

    def test_each_choice_of_a_command_must_work(self):
        self.good("autoepi <on|off>")
        self.bad(with_command("autoepi <on|off|maybe>"), "autoepi maybe")

    def test_a_key_that_nothing_is_on(self):
        self.good("F1", "F3")
        with mock.patch.object(tp, "active_keys", lambda: {}):
            found = tp.findings(with_command("F1"), ALIASES)
        self.assertIn("no active key script is on F1", "\n".join(found))

    def test_a_word_of_the_tutorial_itself(self):
        self.good("atut", "atut hunt", "atut remind <days>", "levi tutorial wade")
        self.bad(with_command("atut fishing"), "the tutorial has no 'fishing'")

    def test_a_chapter_with_the_name_of_a_command(self):
        chapters = copy.deepcopy(CHAPTERS)
        chapters[0]["key"] = "start"
        self.assertIn("the chapter has the name of a command (atut start)", "\n".join(tp.findings(chapters, ALIASES)))

    def test_an_id_twice_a_long_page_and_a_byte_that_is_not_ascii(self):
        chapters = copy.deepcopy(CHAPTERS)
        a, b, c = chapters[1]["lessons"][:3]
        a["id"] = b["id"]
        c["printed"] = "x\n" * 60 + "—"
        found = "\n".join(tp.findings(chapters, ALIASES))
        for part in ("the id is missing or used twice", "60 rows, more than 44", "not ASCII"):
            self.assertIn(part, found)

    def test_a_command_that_the_setup_wizard_prints(self):
        real = tp.wizard_commands()
        self.assertGreater(len(real), 60)
        with mock.patch.object(tp, "wizard_commands", lambda: real + ["levi setup faster"]):
            self.bad(CHAPTERS, "the setup wizard")


class OldName(unittest.TestCase):
    def test_a_text_with_the_old_name_is_a_finding_and_this_tree_has_none(self):
        self.assertEqual(tp.old_names(), [])
        bad = {"a.lua": 'local x = 1\necho("Type ataxia setup now")', "b.lua": "header('The Ataxia Wizard')", "c.lua": "echo([[ataxiabars]])",
               "README.md": "# The Book of Leviticus\nType `ataxiadmg`\n", "d.lua": 'echo("The Leviticus Code v1")'}
        found = tp.old_names(bad)
        self.assertEqual([f.split(": ")[0] for f in found], ["README.md:2", "a.lua:2", "b.lua:1", "c.lua:1", "d.lua:1"])

    def test_the_old_command_still_reaches_the_same_alias(self):
        # Players have the old commands in their own aliases and keys.
        for new in ("levi setup", "levi setup weapons scan", "levi tutorial", "levi tutorial hunt 2", "levibars", "levibars health",
                    "levichat", "levidmg", "levidmg delete rat"):
            taken = tp.takers(new, ALIASES)
            self.assertEqual(len(taken), 1, new)
            self.assertEqual(tp.takers(new.replace("levi", "ataxia", 1), ALIASES), taken)
            rx = next(r for r, text, path in ALIASES if (text, path) == taken[0])
            self.assertEqual(rx.search(new).groups(), rx.search(new.replace("levi", "ataxia", 1)).groups())
            self.assertLessEqual(rx.groups, 1, "the script reads matches[2]")

    def test_what_is_not_a_text_for_a_player(self):
        good = {"a.lua": '--[[ Ataxia ]]\n-- ataxia setup\nataxia.settings = ataxiaTemp -- Ataxia\nenableTrigger("Ataxia Chat Capture")\n'
                         'if name:find("Ataxia") then raiseEvent("ataxia system loaded") end\nio.open("Levi_Ataxia.mpackage")',
                "README.md": "Get Levi_Ataxia.mpackage\n\n## Credits\n\nIt came from Ataxia.\n\n## Features\n"}
        self.assertEqual(tp.old_names(good), [])
        good["README.md"] += "Ataxia\n"
        self.assertEqual(len(tp.old_names(good)), 1)


class ActiveOnly(unittest.TestCase):
    def test_an_alias_in_a_folder_that_is_off_does_not_count(self):
        # The converter's tree, as `active_aliases` walks it.
        tree = [{"isActive": "no", "children": [{"isActive": "yes", "regex": "^hidden$", "_safe_name": "a"}]},
                {"isActive": "yes", "children": [{"isActive": "yes", "regex": "^shown$", "_safe_name": "b"},
                                                 {"isActive": "no", "regex": "^off$", "_safe_name": "c"}]}]
        import convert_to_muddler as conv
        with mock.patch.object(conv.MuddlerConverter, "_build_muddler_tree", lambda *a: tree):
            self.assertEqual([r[1] for r in tp.active_aliases()], ["^shown$"])


class Variants(unittest.TestCase):
    def test_an_alias_that_does_nothing_does_not_count(self):
        self.assertIn("no active alias takes 'ashow prios'", "\n".join(tp.findings(with_command("ashow prios"), ALIASES)))
        with tempfile.TemporaryDirectory() as folder:
            def alias(command, body):
                path = os.path.join(folder, "x.lua")
                with open(path, "w", encoding="utf-8") as fh:
                    fh.write("--[[mudlet\ntype: alias\nregex: ^x$\ncommand: %s\npackageName: ''\n]]--\n%s" % (command, body))
                return tp.does_something(path)
            self.assertFalse(alias("''", ""))
            self.assertFalse(alias("''", "-- send(1)\n--[[ send(2)\n]]\n"))
            self.assertTrue(alias("''", "send(1) -- one"))
            self.assertTrue(alias("look", ""))

    def test_help_and_a_typing_error_write_nothing(self):
        with mock.patch.object(tp, "load_lessons", side_effect=AssertionError("read the lessons")):
            for args, status in ((["--help"], 0), (["-h"], 0), (["--chek"], 2), (["check"], 2)):
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    self.assertEqual(tp.main(["x"] + args), status)
                self.assertIn("--which", out.getvalue())

    def test_what_a_command_stands_for(self):
        self.assertEqual(tp.variants("t <name>"), ["t Penwize"])
        self.assertEqual(tp.variants("pp <on|off>"), ["pp on", "pp off"])
        self.assertEqual(tp.variants("zshow [name]"), ["zshow", "zshow name"])
        self.assertEqual(tp.variants("bash threshold <hp>"), ["bash threshold 3000"])

    def test_the_words_that_are_fixed(self):
        self.assertEqual(tp.fixed_words(" swarm leap <on|off>"), ["swarm", "leap", "on", "off"])
        self.assertEqual(tp.fixed_words(" add <name>"), ["add"])


class Page(unittest.TestCase):
    def run_main(self, out, *args):
        shown = io.StringIO()
        with mock.patch.object(tp, "OUT", out), contextlib.redirect_stdout(shown):
            code = tp.main(["tutorial_pages.py", *args])
        return code, shown.getvalue()

    def test_check_fails_on_an_old_page_and_passes_on_a_new_one(self):
        with tempfile.TemporaryDirectory() as folder:
            out = os.path.join(folder, "tutorial.md")
            self.assertEqual(self.run_main(out, "--check")[0], 1)
            self.assertFalse(os.path.exists(out), "--check writes nothing")
            self.assertEqual(self.run_main(out)[0], 0)
            self.assertEqual(self.run_main(out, "--check")[0], 0)
            with open(out, "a", encoding="utf-8") as fh:
                fh.write("edited by hand\n")
            code, shown = self.run_main(out, "--check")
            self.assertEqual(code, 1)
            self.assertIn("run python tools/tutorial_pages.py", shown)

    def test_the_page_has_each_lesson_and_a_table_row_survives_a_choice(self):
        text = tp.page(CHAPTERS)
        for c in CHAPTERS:
            self.assertIn("## " + c["title"], text)
            for n, l in enumerate(c["lessons"], 1):
                self.assertIn("### %d. %s" % (n, l["title"]), text)
        for row in (r for r in text.split("\n") if r.startswith("| `")):
            self.assertEqual(row.replace("\\|", "").count("|"), 3, row)


if __name__ == "__main__":
    unittest.main()
