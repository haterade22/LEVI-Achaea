"""Tests for tools/check_load.py: a script that raises an error when the package loads must fail.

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
    return [err for _, err in cl.load([("a/%d.lua" % i, code, False) for i, code in enumerate(codes)])]


class Order(unittest.TestCase):
    def test_the_script_of_a_group_runs_before_its_children_and_after_the_group_above(self):
        names = [name for name, _, _ in ROWS]
        redux, items, chat = (next(i for i, n in enumerate(names) if n.endswith(end))
                              for end in ("group zGUI Redux", "002_showRoomItems.lua", "012_buildChat.lua"))
        self.assertLess(items, redux)   # why the room items scripts make zgui themselves
        self.assertLess(redux, chat)

    def test_a_switched_off_script_is_loaded_too(self):
        off = {name.rsplit("/", 1)[-1] for name, _, off in ROWS if off}
        self.assertIn("008_CC_Shikudo_Offense_ALL.lua", off)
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

    def test_no_scripts_is_not_a_pass(self):
        self.assertEqual(self.run_main([])[0], 2)
        with tempfile.TemporaryDirectory() as empty:
            os.makedirs(os.path.join(empty, "scripts"))
            self.assertEqual(cl.scripts(empty), [])


if __name__ == "__main__":
    unittest.main()
