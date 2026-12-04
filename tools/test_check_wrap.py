"""Tests for tools/check_wrap.py: a pattern wider than one row, and regex text in a plain-text pattern.

    python -B tools/test_check_wrap.py
"""
import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_wrap as cw  # noqa: E402

HEADER = "--[[mudlet\ntype: trigger\nname: x\nattributes:\n  isActive: '%s'\npatterns:\n%s]]--\necho('x')\n"


class CheckWrap(unittest.TestCase):
    def run_main(self, triggers, regex_as_text=None, allowlist=None):
        """(exit status, what it said) for {file name: (isActive, [(pattern as YAML, type)])}."""
        with tempfile.TemporaryDirectory() as root:
            for name, (active, rows) in triggers.items():
                text = HEADER % (active, "".join("- pattern: %s\n  type: %d\n" % row for row in rows))
                (Path(root) / name).write_text(text, encoding="utf-8")
            with mock.patch.object(cw, "TRIGGERS", Path(root)), mock.patch.object(cw, "ALLOWLIST", allowlist or {}), \
                    mock.patch.object(cw, "REGEX_AS_TEXT", regex_as_text or {}), contextlib.redirect_stdout(io.StringIO()) as out:
                return cw.main(), out.getvalue()

    def test_regex_text_in_a_plain_text_pattern_fails(self):
        # performance_tracking/006 (type 2) and 143_Haemophilia_Confirmed (type 0) as they were on 2026-12-03.
        for row in (("^You are already performing", 2), (r"^.+ trembles in your hands as it feeds upon the blood of (\w+)", 0),
                    (r"The fires consuming \w+ diminish somewhat", 0), ("Your song ends$", 3), (r"You gain \(5\) gold", 0),
                    ("Blood streams from (him|her)", 0)):
            status, said = self.run_main({"1.lua": ("yes", [row])})
            self.assertEqual((status, "can never match" in said), (1, True), row)

    def test_plain_text_and_a_real_regex_pass(self):
        rows = [("You are already performing", 2), ("', enfeebling'", 0), ("You gain 5 (five) gold. Really?", 3), (r"^(\w+) sips\.$", 1)]
        self.assertEqual(self.run_main({"1.lua": ("yes", rows)})[0], 0)

    def test_a_trigger_that_is_switched_off_does_not_count(self):
        self.assertEqual(self.run_main({"1.lua": ("no", [("^You are", 2)])})[0], 0)

    def test_a_known_site_passes_and_its_row_fails_when_the_site_is_gone(self):
        known = {"1.lua": (1, "a reason")}
        self.assertEqual(self.run_main({"1.lua": ("yes", [("^You are", 2)])}, known)[0], 0)
        self.assertEqual(self.run_main({"1.lua": ("yes", [("You are", 2)])}, known)[0], 1)

    def test_a_known_file_does_not_excuse_one_more_site(self):
        status, said = self.run_main({"1.lua": ("yes", [("^You are", 2), ("^You were", 2)])}, {"1.lua": (1, "a reason")})
        self.assertEqual((status, "^You were" in said), (1, True))

    def test_a_pattern_wider_than_a_row_fails(self):
        self.assertEqual(self.run_main({"1.lua": ("yes", [("x" * 119, 0)])})[0], 1)
        self.assertEqual(self.run_main({"1.lua": ("yes", [("x" * 118, 0)])})[0], 0)

    def test_a_known_wide_file_does_not_excuse_one_more_and_its_row_goes_with_the_fault(self):
        wide, more = ("x" * 119, 0), ("y" * 119, 0)
        for rows, status in (([wide], 0), ([wide, more], 1), ([("x", 0)], 1)):
            self.assertEqual(self.run_main({"1.lua": ("yes", rows)}, allowlist={"1.lua": 1})[0], status, rows)

    def test_an_empty_walk_is_not_a_pass(self):
        self.assertEqual(self.run_main({})[0], 2)


if __name__ == "__main__":
    unittest.main()
