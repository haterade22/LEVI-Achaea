"""Tests for tools/check_load.py: a script that raises an error when the package loads must fail, and an old script that is
still there must fail.

    python -B tools/test_check_load.py
"""
import contextlib
import io
import os
import sys
import tempfile
import unittest
from unittest import mock

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import check_load as cl  # noqa: E402

ROWS = cl.scripts()


def errors(*codes):
    return [err for _, err in cl.load([("a/%d.lua" % i, code, False) for i, code in enumerate(codes)])[0]]


def replaced(*codes):
    return cl.load([("a/%d.lua" % i, code, False) for i, code in enumerate(codes)])[1]


class Order(unittest.TestCase):
    def test_the_script_of_a_group_runs_before_its_children_and_after_the_group_above(self):
        names = [name for name, _, _ in ROWS]
        redux, items, chat = (next(i for i, n in enumerate(names) if n.endswith(end))
                              for end in ("group zGUI Redux", "002_showRoomItems.lua", "012_buildChat.lua"))
        self.assertLess(items, redux)   # why the room items scripts make zgui themselves
        self.assertLess(redux, chat)

    def test_a_script_below_a_switched_off_group_is_switched_off(self):
        head = "--[[mudlet\ntype: script\nname: %s\nhierarchy:\n- Levi_Ataxia\n- %s\nattributes:\n  isActive: '%s'\n  isFolder: 'no'\n]]--\n"
        tree = ("groups:\n- name: Levi_Ataxia\n  children:\n  - name: Live\n    directory: levi_ataxia/a\n"
                "  - name: Dead\n    isActive: false\n    directory: levi_ataxia/b\n")
        with tempfile.TemporaryDirectory(dir=cl.ROOT) as src:   # scripts() gives a path relative to ROOT
            os.makedirs(os.path.join(src, "scripts", "levi_ataxia"))
            with open(os.path.join(src, "scripts", "_groups.yaml"), "w") as f:
                f.write(tree)
            for name, group, on in (("One", "Live", "yes"), ("Two", "Live", "no"), ("Three", "Dead", "yes")):
                with open(os.path.join(src, "scripts", "levi_ataxia", "001_%s.lua" % name), "w") as f:
                    f.write(head % (name, group, on) + "x = 1\n")
            off = {name.rsplit("_", 1)[-1]: off for name, _, off in cl.scripts(src)}
        self.assertEqual(off, {"One.lua": False, "Two.lua": True, "Three.lua": True})

    def test_all_scripts_are_here(self):
        self.assertGreater(len(ROWS), 300)


class Load(unittest.TestCase):
    def test_a_table_that_a_later_script_makes_is_an_error(self):
        bad = errors("function ours.f() end", "ours = ours or {}")
        self.assertEqual(len(bad), 1)
        self.assertIn("ours", bad[0])

    def test_the_same_scripts_in_the_right_order_are_not(self):
        self.assertEqual(errors("ours = ours or {}", "function ours.f() end"), [])

    def test_nobody_is_logged_in(self):
        self.assertEqual(len(errors("local x = gmcp.Char.Vitals.hp")), 1)

    def test_a_call_of_our_own_function_that_is_not_there_is_an_error(self):
        self.assertEqual(len(errors("shecho('x')")), 1)

    def test_a_script_that_is_not_lua_is_an_error(self):
        self.assertEqual(len(errors("function (")), 1)

    def test_a_window_can_be_built_at_load(self):
        self.assertEqual(errors("local w = Geyser.Label:new({name = 'x'}) w:echo('a' .. w.name) setFontSize('x', 9)"), [])


class Owners(unittest.TestCase):
    def test_the_later_script_that_takes_a_function_is_named_with_the_first(self):
        self.assertEqual(replaced("function fight() return 'new' end", "function fight() return 'old' end"),
                         [("a/1.lua", "fight", "a/0.lua")])

    def test_a_function_in_a_table_too(self):
        self.assertEqual(replaced("bm = {a = {}} function bm.a.hit() end", "x = 1", "function bm.a.hit() end"),
                         [("a/2.lua", "bm.a.hit", "a/0.lua")])

    def test_a_script_can_define_its_own_function_twice(self):
        self.assertEqual(replaced("function f() end function f() end", "g = f"), [])

    def test_a_function_of_mudlet_can_be_wrapped(self):
        self.assertEqual(replaced("local s = send function send(x) s(x) end"), [])


class Main(unittest.TestCase):
    def run_main(self, rows):
        out = io.StringIO()
        with mock.patch.object(cl, "scripts", lambda: rows), contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            try:
                return cl.main([]), out.getvalue()
            except SystemExit as e:
                return e.code, out.getvalue()

    def test_the_package_is_clean(self):
        status, text = self.run_main(ROWS)
        self.assertEqual(status, 0, text)

    def test_an_error_names_the_file_and_fails(self):
        status, text = self.run_main(ROWS + [("x/099_New.lua", "local x = tAffs.shield", False)])
        self.assertEqual(status, 1)
        self.assertIn("x/099_New.lua", text)

    def test_a_switched_off_script_fails(self):
        status, text = self.run_main(ROWS + [("x/099_Old.lua", "local x = 1", True)])
        self.assertEqual(status, 1)
        self.assertIn("x/099_Old.lua", text)

    def test_the_old_shikudo_script_would_fail(self):
        status, text = self.run_main(ROWS + [("x/008_Old.lua", "function shikudo.dispatch() end", False)])
        self.assertEqual(status, 1)
        self.assertRegex(text, r"x/008_Old\.lua\n +replaces shikudo\.dispatch of .*006_CC_Shikudo_Dispatch\.lua")

    def test_no_scripts_is_not_a_pass(self):
        self.assertEqual(self.run_main([])[0], 2)
        with tempfile.TemporaryDirectory() as empty:
            os.makedirs(os.path.join(empty, "scripts"))
            self.assertEqual(cl.scripts(empty), [])


if __name__ == "__main__":
    unittest.main()
