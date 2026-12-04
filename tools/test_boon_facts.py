"""tools/boon_facts.py: which code names a boon.

Run: python -B tools/test_boon_facts.py
"""
import contextlib
import io
import os
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import boon_facts as bf

MN = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/"

SEED = '''M.BOON_SEED = {
  ["Aarashi Tactics"] = { description = "x" },
  ["Troll Hide"] = { description = "y" },
  ["Unused Boon"] = { description = "z" },
}
'''
FILES = {
    MN + "010_Boon_Seed.lua": SEED + 'local a = "Aarashi Tactics"\n',
    MN + "020_Code.lua": '\n'.join([
        'local x = "Aarashi Tactics"',                      # 2: a code line
        '-- Aarashi Tactics is only in a comment',          # 3: comment only
        'local y = 1 -- Troll Hide after code',             # 4: the name is in the comment part
        'local z = "aarashi tactics"',                      # 5: case does not matter
        'local w = "Troll Hides"',                          # 6: inside a longer word
        'local v = "Trolls Troll Hide here"',               # 7: a whole phrase
        '--[[ a block comment',                             # 8
        'Aarashi Tactics in a block',                       # 9
        ']]',                                               # 10
        'local after = "Aarashi Tactics"',                  # 11
    ]) + '\n',
    "src_new/triggers/levi/030_Trigger.lua": '\n'.join([
        '--[[mudlet', 'type: trigger', 'name: T', 'patterns:', '- pattern: You feel Aarashi Tactics fade.', ']]--', 'local q = 1']) + '\n',
    "src_new/tests/040_Test.lua": 'local t = "Aarashi Tactics"\n',
}


def write(root, files):
    for rel, text in files.items():
        path = os.path.join(root, rel)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)


BOONS = '''return {
{
["version"] = 1,
["boons"] = {2},
},
{
["Aarashi Tactics"] = {3},
["Troll Hide"] = {4},
["Plain"] = {5},
["Brand New"] = {6},
},
{
["description"] = "now text",
["baseDescription"] = "old text",
["rarity"] = "rare",
["baseRarity"] = "rare",
["maxEchoes"] = 3,
["baseMaxEchoes"] = 5,
["conflictsWith"] = {7},
["baseConflicts"] = {8},
["changedSeason"] = 3,
},
{
["description"] = "t",
["changedSeason"] = 2,
["baseDescription"] = "was",
},
{
["description"] = "p",
},
{
["description"] = "new one",
["newSeason"] = 3,
},
{
[1] = "B",
},
{
[1] = "A",
},
}
'''


BOONS_PLAIN = """return {
{
["boons"] = {2},
},
{
["A"] = {3},
},
{
["description"] = "x",
},
}
"""


# A boon first seen on the eve of the season, not known then (007, v4.7.602).
BOONS_EARLY = """return {
{
["boons"] = {2},
},
{
["Tidal Shift"] = {3},
},
{
["description"] = "Waves obey you.",
["unknownSeason"] = 3,
},
}
"""


def run(*argv):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        code = bf.main(list(argv))
    return code, out.getvalue()


class BoonFacts(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.root = cls.tmp.name
        write(cls.root, FILES)
        cls.profile = os.path.join(cls.root, "profile")
        write(cls.profile, {"mnemosyne_boons.lua": BOONS})

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_hits_on_code_and_trigger_lines(self):
        code, out = run("--root", self.root)
        self.assertEqual(code, 0)
        lines = out.splitlines()
        self.assertEqual(lines[0], "Aarashi Tactics (4)")
        hits = [l.strip() for l in lines[1:5]]
        self.assertEqual([h.split(": ")[0] for h in hits], [MN + "020_Code.lua:1", MN + "020_Code.lua:4", MN + "020_Code.lua:10",
                                                            "src_new/triggers/levi/030_Trigger.lua:5"])
        self.assertTrue(hits[3].endswith("- pattern: You feel Aarashi Tactics fade."))
        self.assertEqual(lines[5], "Troll Hide (1)")
        self.assertEqual(lines[6].strip(), MN + '020_Code.lua:6: local v = "Trolls Troll Hide here"')

    def test_no_hit_in_a_comment_a_longer_word_a_block_the_tests_or_the_seed(self):
        _, out = run("--root", self.root)
        for gone in ("020_Code.lua:2:", "020_Code.lua:3:", "020_Code.lua:5:", "020_Code.lua:8:", "040_Test.lua", "010_Boon_Seed.lua"):
            self.assertNotIn(gone, out)
        self.assertNotIn("Unused Boon", out, "a boon with no hit is not listed")

    def test_a_long_line_is_cut(self):
        with tempfile.TemporaryDirectory() as d:
            write(d, {MN + "010_Boon_Seed.lua": SEED, "src_new/a.lua": 'x = "Troll Hide" .. "%s"\n' % ("y" * 300)})
            _, out = run("--root", d)
        self.assertEqual(len(out.splitlines()[1].split(": ", 1)[1]), bf.CUT)

    def test_names_sorted_by_count(self):
        _, out = run("--root", self.root, "--names")
        self.assertEqual(out.splitlines(), ["Aarashi Tactics (4)", "Troll Hide (1)"])

    def test_the_profile_adds_names(self):
        with tempfile.TemporaryDirectory() as d:
            write(d, {MN + "010_Boon_Seed.lua": SEED, "src_new/a.lua": 'x = "Plain"\n'})
            _, out = run("--root", d, "--profile", self.profile)
        self.assertEqual(out.splitlines()[0], "Plain (1)")

    def test_changed_shows_what_changed_and_the_hits(self):
        code, out = run("--root", self.root, "--changed", "--profile", self.profile)
        self.assertEqual(code, 0)
        lines = out.splitlines()
        self.assertEqual(lines[0], "Season 3: 2 boons changed or new")
        self.assertEqual(lines[1], "Aarashi Tactics (4)")
        self.assertEqual(lines[2:5], ['  description: was "old text", now "now text"', "  maxEchoes: was 5, now 3",
                                      "  conflictsWith: was ['A'], now ['B']"], "rarity is the same, so it is not shown")
        self.assertEqual(lines[5], "  seed: " + MN + "010_Boon_Seed.lua:2", "a new install starts with the seed's text")
        self.assertIn("Brand New (0) NEW", lines)
        self.assertIn("  no code names it", lines)
        self.assertEqual(sum(1 for l in lines if l.startswith("  seed: ")), 1, "Brand New is not in the seed")
        self.assertNotIn("Troll Hide (1)", out, "that one changed in season 2")

    def test_changed_for_another_season(self):
        _, out = run("--root", self.root, "--changed", "--profile", self.profile, "--season", "2")
        self.assertEqual(out.splitlines()[:3], ["Season 2: 1 boons changed or new", "Troll Hide (1)", '  description: was "was", now "t"'])

    def test_a_boon_seen_before_the_season_is_listed(self):
        with tempfile.TemporaryDirectory() as d:
            write(d, {"mnemosyne_boons.lua": BOONS_EARLY})
            code, out = run("--root", self.root, "--changed", "--profile", d)
        self.assertEqual(code, 0)
        self.assertEqual(out.splitlines()[:2], ["Season 3: 1 boons changed or new",
                                                "Tidal Shift (0) NEW? (not known, seen before the season came)"])

    def test_nothing_changed(self):
        with tempfile.TemporaryDirectory() as d:
            write(d, {"mnemosyne_boons.lua": BOONS_PLAIN})
            code, out = run("--root", self.root, "--changed", "--profile", d)
        self.assertEqual((code, out.strip()), (0, "no boon is marked changed or new"))


if __name__ == "__main__":
    unittest.main()
