"""Tests for tools/check_style_guide.py.

    python -B tools/test_check_style_guide.py
"""
import os
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import check_style_guide as sg  # noqa: E402

TABLE = ("color_table = {\n"
         "        white = {255, 255, 255},\n"
         "        green = {0, 255, 0},\n"
         "        indian_red = {205, 92, 92},\n"
         "        orange = {255, 165, 0},\n"
         "}\n")

HEADER = "| Role | Means | Fill | Border | Text | Echo tag | In the code |\n|---|---|---|---|---|---|---|\n"
SAFE = "| SAFE | go here | `rgba(0,90,110,255)` | `#00e5ff` | `#ffffff` | `green` | `STYLE.safe` |\n"
DANGER = "| DANGER | leave | `rgba(110,20,20,255)` | `#ff6060` | `#ffffff` | `indian_red` | `BUTTON.escape` |\n"
CHROME = "\n**Window chrome**\n\n| Part | Value |\n|---|---|\n| Frame | `rgba(0,0,0,235)`, `#404040`, `rgba(140,140,140,100%)` |\n"

GOOD_LUA = ('local STYLE = {\n'
            '  safe = "background-color: rgba(0,90,110,255); border: 2px solid #00e5ff; color: #ffffff;",\n'
            '  -- a comment may name #123456 without a row\n'
            '  frame = "background-color: rgba( 0, 0, 0, 235 ); border: 1px solid #404040;",\n'
            '  menu = "background-color: rgba(140,140,140,100%);",\n'
            '}\n')
LUA = "src_new/x/006_Map.lua"


def guide(roles=SAFE + DANGER, follows="- `%s`\n" % LUA, palette=True):
    text = "# Manual\n\n"
    if palette:
        text += "<!-- palette:start -->\n" + HEADER + roles + CHROME + "<!-- palette:end -->\n\n"
    text += "<!-- follows:start -->\n" + follows + "<!-- follows:end -->\n"
    return text


def tree(files):
    temp = tempfile.TemporaryDirectory()
    for rel, data in files.items():
        path = os.path.join(temp.name, *rel.split("/"))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(data)
    return temp


def run(files):
    rows = []
    temp = tree(files)
    try:
        faults = sg.check(temp.name, rows.append)
    finally:
        temp.cleanup()
    return faults, rows


def base(**over):
    files = {sg.GUIDE: guide(), sg.TABLE: TABLE, LUA: GOOD_LUA}
    files.update(over)
    return files


class StyleGuideGate(unittest.TestCase):
    def test_a_file_that_follows_passes(self):
        faults, rows = run(base())
        self.assertEqual(faults, 0, rows)
        self.assertIn("OK -- 2 roles", rows[-1])

    def test_a_new_colour_in_a_following_file_fails_with_its_line(self):
        lua = GOOD_LUA.replace("menu =", 'lava = "border: 2px solid #ff5a00;",\n  menu =')
        faults, rows = run(base(**{LUA: lua}))
        self.assertEqual(faults, 1)
        self.assertIn("006_Map.lua:5 uses #ff5a00", rows[0])

    def test_an_rgba_with_a_percent_is_checked(self):
        lua = GOOD_LUA.replace("rgba(140,140,140,100%)", "rgba(160,160,160,100%)")
        faults, rows = run(base(**{LUA: lua}))
        self.assertEqual(faults, 1)
        self.assertIn("rgba(160,160,160,100%)", rows[0])

    def test_a_comment_line_is_not_checked(self):
        faults, _ = run(base())
        self.assertEqual(faults, 0)

    def test_one_border_for_two_meanings_fails(self):
        twin = DANGER.replace("#ff6060", "#00e5ff")
        faults, rows = run(base(**{sg.GUIDE: guide(roles=SAFE + twin)}))
        self.assertEqual(faults, 1)
        self.assertIn("#00e5ff means two things: SAFE and DANGER", rows[0])

    def test_an_echo_tag_missing_from_our_palette_fails(self):
        roles = SAFE.replace("`green`", "`silver`") + DANGER
        faults, rows = run(base(**{sg.GUIDE: guide(roles=roles)}))
        self.assertEqual(faults, 1)
        self.assertIn("echo tag silver", rows[0])

    def test_an_orange_echo_tag_fails(self):
        roles = SAFE.replace("`green`", "`orange`") + DANGER
        faults, rows = run(base(**{sg.GUIDE: guide(roles=roles)}))
        self.assertEqual(faults, 1)
        self.assertIn("orange family is reserved", rows[0])

    def test_a_missing_follows_file_fails(self):
        files = base()
        del files[LUA]
        faults, rows = run(files)
        self.assertEqual(faults, 1)
        self.assertIn("does not exist", rows[0])

    def test_a_missing_block_fails(self):
        faults, rows = run(base(**{sg.GUIDE: guide(palette=False)}))
        self.assertEqual(faults, 1)
        self.assertIn("palette:start", rows[0])

    def test_a_row_with_a_missing_cell_fails(self):
        short = "| NEW | never seen | `rgba(80,30,110,255)` | `#c080ff` | `#ffffff` |\n"
        faults, rows = run(base(**{sg.GUIDE: guide(roles=SAFE + short)}))
        self.assertEqual(faults, 1)
        self.assertIn("has 5 cells", rows[0])

    def test_the_real_manual_and_code_agree(self):
        root = os.path.dirname(HERE)
        rows = []
        self.assertEqual(sg.check(root, rows.append), 0, rows)


if __name__ == "__main__":
    unittest.main(verbosity=1)
