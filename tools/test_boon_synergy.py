#!/usr/bin/env python3
"""Tests of tools/boon_synergy.py: the census rows, and the two copies that it writes."""
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import boon_synergy as bs  # noqa: E402

NAMES = {"Sharp Mind", "Pure Mana", "Wild Magic"}


def row(**kw):
    r = {"boon": "Sharp Mind", "class": "monk", "level": "strong", "why": "Crits refill mana", "evidence": "x.lua:1 \"y\"", "verified": True}
    r.update(kw)
    return r


class Rows(unittest.TestCase):
    def test_a_good_row_passes(self):
        self.assertEqual(bs.problems([row()], NAMES), [])

    def test_each_fault_is_named(self):
        for r, said in ((row(boon="Sharp Mynd"), "no boon of that name"), (row(boon="Forgeweaver"), "scored by the class's armour"),
                        (row(**{"class": "wizard"}), "unknown class key"), (row(level="great"), "level must be"),
                        (row(why="x" * 91), "1 to 90 ASCII"), (row(why='a "quote"'), "1 to 90 ASCII"), (row(why='a\\'), "1 to 90 ASCII"),
                        (row(verified="yes"), "verified true or false")):
            out = bs.problems([r], NAMES | {"Forgeweaver"})
            self.assertTrue(any(said in p for p in out), (r, out))
        self.assertTrue(any("second row" in p for p in bs.problems([row(), row()], NAMES)))

    def test_only_verified_rows_reach_the_score(self):
        block = bs.lua_block([row(), row(boon="Pure Mana", **{"class": "magi"}, verified=False)])
        self.assertIn('["Sharp Mind"] = { monk = { "strong", "Crits refill mana" } },', block)
        self.assertNotIn("Pure Mana", block)
        self.assertTrue(block.startswith(bs.BEGIN) and block.endswith(bs.END))

    def test_the_page_marks_an_unverified_row(self):
        page = bs.doc([row(verified=False)], "classSynergy = { strong = 30, some = 12, bad = -20 }")
        self.assertIn("| Sharp Mind | strong | Crits refill mana | x.lua:1 \"y\" | NO (UNVERIFIED) |", page)
        self.assertIn("strong = 30, some = 12, bad = -20", page)

    def test_the_repository_is_in_step(self):
        self.assertEqual(bs.main(["--check"]), 0)


if __name__ == "__main__":
    unittest.main()
