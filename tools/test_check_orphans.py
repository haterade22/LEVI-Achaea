"""Tests for tools/check_orphans.py, check 1c: a global that NO file defines (2026-11-08).

    python -B tools/test_check_orphans.py
"""
import contextlib
import io
import os
import re
import sys
import tempfile
import unittest
import warnings
from unittest import mock

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import check_orphans as co  # noqa: E402


def setUpModule():
    # Checks 1 to 2b read files with open().read(); unittest would print a ResourceWarning for each.
    warnings.simplefilter("ignore", ResourceWarning)


HEADER = """--[[mudlet
type: %s
name: x
attributes:
  isActive: '%s'
]]--
"""


@contextlib.contextmanager
def tree(files, known=None):
    """A throwaway src_new with these {relative path: text} files; check_orphans reads it. `known`: check 3's list, empty by default."""
    saved = co.ROOT, co.SRC, co.INCIDENT_KNOWN
    with tempfile.TemporaryDirectory() as root:
        for rel, text in files.items():
            path = os.path.join(root, "src_new", *rel.split("/"))
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8", newline="\n") as fh:
                fh.write(text)
        co.ROOT, co.SRC, co.INCIDENT_KNOWN = root, os.path.join(root, "src_new"), known or {}
        try:
            yield
        finally:
            co.ROOT, co.SRC, co.INCIDENT_KNOWN = saved


class BlankCode(unittest.TestCase):
    def test_strings_and_comments_hide_each_other_no_longer(self):
        # mnemosyne/004_Parsers.lua:1239 holds "... TAINTED (Splinterbark) ... -- on our own" in a
        # string; strip_comments() cut it at the `--` and the rest read as a call to TAINTED.
        code = co.blank_code('M.echo("a TAINTED (x) -- on our own")\n-- don\'t call(this)\nf(1)\n')
        self.assertNotIn("TAINTED", code)
        self.assertNotIn("call", code)
        self.assertIn("f(1)", code)
        self.assertEqual(code.count("\n"), 3)

    def test_long_strings_and_comments_keep_their_line_breaks(self):
        code = co.blank_code("a = [[x(\ny(]]\n--[[ z(\n]] g()\n")
        self.assertNotIn("x(", code)
        self.assertNotIn("z(", code)
        self.assertEqual(code.splitlines()[3].strip(), "g()")


class UnfoldYaml(unittest.TestCase):
    def test_a_definition_folded_across_two_rows_reads_whole(self):
        # scripts/_groups.yaml, the genRunning script: `function\` / `\ bashConsoleEcho(type, msg)`.
        raw = 'script: "x = 1\\n\\nfunction\\\n          \\ bashConsoleEcho(type, msg)\\n\\tend"\n'
        self.assertIn("function bashConsoleEcho(", co.unfold_yaml(raw))


class UndefinedGlobals(unittest.TestCase):
    FILES = {
        "scripts/_groups.yaml": 'groups:\n- name: g\n  script: "function\\\n    \\ fromYaml(a)\\nend"\n',
        "scripts/a/001_Helpers.lua": HEADER % ("script", "yes") + "function helper() end\nlate = nil\nataxia = {}\n",
        "scripts/a/002_Off.lua": HEADER % ("script", "no") + "function offOnly() end\n",
        "triggers/t/001_Line.lua": HEADER % ("trigger", "yes") + "\n".join([
            'expandALias("bp")',                       # a typo: reported
            'expandAlias("bp")',                       # Mudlet API
            'helper(); fromYaml(1); offOnly()',        # defined: by a script, a group script, a switched-off one
            'if maybe then maybe() end',               # guarded
            'send("goto(x)") -- later(y)',             # a string and a comment
            'local function mine() end mine()',        # bound by the file
            'ataxia.field()',                          # a field: check 2's business
            'goto(target)',                            # not a keyword in Lua 5.1: reported
        ]) + "\n",
        "aliases/a/001_Off.lua": HEADER % ("alias", "no") + "neverDefined()\n",
    }

    def test_reports_only_the_undefined_names_in_active_code(self):
        with tree(self.FILES):
            found = co.undefined_global_calls()
        self.assertEqual(sorted((n, ln) for _, ln, n in found), [("expandALias", 7), ("goto", 14)])
        self.assertTrue(all(f == "src_new/triggers/t/001_Line.lua" for f, _, _ in found))

    def test_report_only_leaves_the_exit_status_alone(self):
        with mock.patch.object(co, "STRICT_UNDEFINED_GLOBALS", False), tree(self.FILES), \
                contextlib.redirect_stdout(io.StringIO()) as out:
            status = co.report_undefined_globals()
        self.assertEqual(status, 0)
        self.assertIn("expandALias()", out.getvalue())
        self.assertIn("(report-only)", out.getvalue())

    def test_strict_fails_ci_on_a_finding_and_passes_a_clean_tree(self):
        self.assertTrue(co.STRICT_UNDEFINED_GLOBALS)
        with tree(self.FILES), contextlib.redirect_stdout(io.StringIO()) as out:
            status = co.report_undefined_globals()
        self.assertEqual(status, 1)
        self.assertNotIn("(report-only)", out.getvalue())
        with tree({"triggers/t/001_Line.lua": HEADER % ("trigger", "yes") + 'send("x")\n'}), \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(co.report_undefined_globals(), 0)

    def test_the_fixed_callers_are_clean_in_the_real_tree(self):
        # 2026-11-08: these active items each called a global no file defined (see test_dead_callee_lines.lua).
        names = {n for _, _, n in co.undefined_global_calls()}
        for fixed in ("sylvan_propagateAff", "bard_tremvib", "earth_powderiseHit", "priest_selftLimbHit",
                      "expandALias", "osend", "goto", "showColours", "bashConsoleEcho", "limbCounter_promptAddon",
                      "OppGainedAff", "addToCommand", "apostate_viviprio", "infernalpriosprep", "infernalpriosbasic",
                      "infernalpriosdamage", "infernalpriosimpale", "infernalpriosblackout", "infernalpriosdarkshade",
                      "infernalpriostrample", "infernalpriosweariness", "rightside", "leftside", "noDisplay",
                      "svo_init_system", "bardlimbattack"):
            self.assertNotIn(fixed, names)

    def test_the_real_tree_is_clean(self):
        self.assertEqual(co.undefined_global_calls(), [])

    def test_a_table_that_no_file_creates_is_reported_and_a_guard_is_enough(self):
        files = {"triggers/a/001_T.lua": HEADER % ("trigger", "yes") + "svo.bals.voice = false\nif ak then ak.x = 1 end\n"
                 "local t = {}\nt.x = ours.y\ngmcp.Char = 1\nmatches[2]:title()\n",
                 "scripts/a/001_S.lua": HEADER % ("script", "yes") + "ours = ours or {}\n"}
        with tree(files):
            found = co.undefined_global_calls()
        self.assertEqual([n for _, _, n in found], ["svo."])


class EmptyWalk(unittest.TestCase):
    """A walk that finds no file is NOT RUN (exit 2), never "OK": every check would pass over nothing."""

    def run_main(self, files):
        with tree(files), contextlib.redirect_stdout(io.StringIO()) as out:
            return co.main(), out.getvalue()

    def test_an_empty_tree_is_not_run(self):
        status, said = self.run_main({})
        self.assertEqual(status, 2)
        self.assertIn("NOT RUN", said)
        self.assertNotIn("OK", said)

    def test_scripts_with_no_caller_files_is_not_run(self):
        status, said = self.run_main({"scripts/a/001_Helpers.lua": HEADER % ("script", "yes") + "function helper() end\n"})
        self.assertEqual(status, 2)
        self.assertIn("0 trigger/alias/timer/key file(s)", said)

    def test_a_small_clean_tree_still_passes(self):
        status, said = self.run_main({
            "scripts/a/001_Helpers.lua": HEADER % ("script", "yes") + "function helper() end\n",
            "triggers/t/001_Line.lua": HEADER % ("trigger", "yes") + "helper()\n",
        })
        self.assertEqual(status, 0)
        self.assertNotIn("NOT RUN", said)

    def test_the_real_tree_is_checked(self):
        self.assertIsNone(co.unchecked())


class IncidentPatterns(unittest.TestCase):
    """CHECK 3: code that had an incident, and the list of the sites that were there when the check became strict."""

    FILES = {
        "scripts/a/001_Live.lua": HEADER % ("script", "yes") + "\n".join([
            "local t = os.clock()",                                               # 7: reported
            "-- getEpoch(), not os.clock(): a comment is not a call",             # 8: not reported
            'ataxia.bals.handler = registerAnonymousEventHandler("gmcp.Char.Vitals", "f")',   # 9: an id on a saved namespace
            'registerAnonymousEventHandler("gmcp.Room", function() end)',         # 10: the bare prefix
            'registerAnonymousEventHandler("gmcp.Room.Info", function() end)',    # 11: the exact event: fine
            "ataxiaTemp.timer = tempTimer(1, function() end)",                    # 12: session state: fine
            "ataxiaBasher.swarmTimer = tempTimer(40, [[x()]])",                   # 13: reported
            "ataxia.settings.delay = 4",                                          # 14: data: fine
        ]) + "\n",
        "scripts/a/002_Off.lua": HEADER % ("script", "no") + "local t = os.clock()\n",
        "triggers/t/001_Line.lua": HEADER % ("trigger", "yes") + "local now = os.clock ()\n",
    }

    def test_only_real_sites_in_active_code_are_reported(self):
        with tree(self.FILES):
            found = co.incident_sites()
        self.assertEqual(sorted((caller.split("/")[-1], line, label) for caller, line, label in found), [
            ("001_Line.lua", 7, "os.clock()"),
            ("001_Live.lua", 7, "os.clock()"),
            ("001_Live.lua", 9, "an id on a saved namespace"),
            ("001_Live.lua", 10, 'a handler on bare "gmcp.Room"'),
            ("001_Live.lua", 13, "an id on a saved namespace"),
        ])

    def report(self, files, known=None, strict=True):
        """(the status, what check 3 said) for these files and this list of known sites."""
        with tree(files, known), mock.patch.object(co, "STRICT_INCIDENT_PATTERNS", strict), contextlib.redirect_stdout(io.StringIO()) as out:
            return co.report_incident_patterns(), out.getvalue()

    def test_a_new_site_fails_and_report_only_does_not(self):
        status, said = self.report(self.FILES)
        self.assertEqual((status, "001_Live.lua:13" in said, "(report-only)" in said), (1, True, False))
        status, said = self.report(self.FILES, strict=False)
        self.assertEqual((status, "(report-only)" in said), (0, True))

    def test_a_known_site_passes_one_more_in_its_file_fails_and_so_does_a_row_without_its_site(self):
        call, known = "local t = os.clock()\n", {("scripts/a/001_Live.lua", "os.clock()"): (1, "a reason")}
        for body, status in ((call, 0), (call + call, 1), ("", 1)):
            self.assertEqual(self.report({"scripts/a/001_Live.lua": HEADER % ("script", "yes") + body}, known)[0], status, body)

    def test_each_pattern_of_2026_12_03_catches_the_bad_form_and_leaves_the_right_one(self):
        # Where a release removed the line, it stands here as it was (v4.7.456, .481, .469, .560). The save of v4.7.596 was in a script.
        for label, kind, bad, good in (
                ("a profile save in a trigger", "triggers", "ataxia_saveSettings(false)", "ataxiaTemp.artefactsDirty = true"),
                ("X = X or true", "scripts", "partyrelay = partyrelay or true", "if partyrelay == nil then partyrelay = true end"),
                ('a comparison with ("a" or "b")', "scripts", 'elseif type(target) == "string" and ataxiaNDB_getClass(target) == ("Runewarden" or "Infernal" or "Paladin") then',
                 'if x == "Runewarden" or x == "Infernal" then return end'),
                ("getEpoch() with ==", "scripts", "if ataxiaTemp.shieldRaiseAt == nowT then return end", "if nowT - ataxiaTemp.shieldRaiseAt < 1 then return end"),
                ("getEpoch() with ==", "scripts", "if lastAt == getEpoch() then return end", "if nowT ~= nil then return end"),
                ("getEpoch() with ==", "triggers", "if nowT ~= ataxiaTemp.clumsyEchoAt then", "if nowT == nil then return end"),
                ("send of the mapper's goto", "scripts", 'send("cq all;goto 11090")', 'expandAlias("goto 11090")'),
                ("send of the mapper's goto", "scripts", 'send("goto 11090")', 'send("say I will goto the shop")')):
            with tree({kind + "/a/001_Live.lua": HEADER % (kind[:-1], "yes") + bad + "\n" + good + "\n"}):
                self.assertEqual([(line, found) for _, line, found in co.incident_sites()], [(7, label)])

    def test_a_script_may_save_the_profile(self):
        with tree({"scripts/a/001_Live.lua": HEADER % ("script", "yes") + "ataxia_saveSettings(false)\n"}):
            self.assertEqual(co.incident_sites(), [])

    def test_a_clean_tree_is_ok(self):
        with tree({"scripts/a/001_Live.lua": HEADER % ("script", "yes") + "local t = getEpoch()\n"}), \
                contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(co.report_incident_patterns(), 0)
        self.assertIn("OK", out.getvalue())

    def test_the_real_tree_holds_only_the_known_sites(self):
        self.assertTrue(co.STRICT_INCIDENT_PATTERNS)
        self.assertEqual(co.incident_changes(co.incident_sites()), ([], []))


if __name__ == "__main__":
    unittest.main()
