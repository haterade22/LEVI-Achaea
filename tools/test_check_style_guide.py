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
         "        orange_red1 = {255, 69, 0},\n"
         "}\n")

HEADER = ("| Role | Means | Fill | Border | Text | Hover / On fill | Echo tag | In the code |\n"
          "|---|---|---|---|---|---|---|---|\n")
SAFE = "| SAFE | go here | `rgba(0,90,110,255)` | `#00e5ff` | `#ffffff` | - | `green` | `STYLE.safe` |\n"
DANGER = ("| DANGER | leave | `rgba(110,20,20,255)` | `#ff6060` | `#ffffff` "
          "| `rgba(150,30,30,255)` / `rgba(220,40,40,255)` | `indian_red` | `BUTTON.escape`, `BUTTON.escapeOn` |\n")
NOROW = "| NONE | outside | `rgba(0,0,0,0)` | none | - | - | - | `STYLE.empty` |\n"
CHROME = ("\n**Window chrome**\n\n| Part | Value |\n|---|---|\n"
          "| Frame | `rgba(0,0,0,235)`, `#404040`, `rgba(140,140,140,100%)` |\n| Title | `gray`, 8pt |\n")

GOOD_LUA = ('local STYLE = {\n'
            '  empty = "background-color: rgba(0,0,0,0); border: 0px;",\n'
            '  safe = "background-color: rgba(0,90,110,255); border: 2px solid #00e5ff; color: #ffffff;",\n'
            '}\n'
            'local BUTTON = {\n'
            '  escape = "QLabel{ background-color: rgba(110,20,20,255); border: 1px solid #ff6060; }",\n'
            '  escapeOn = "QLabel{ background-color: rgba( 110, 20, 20, 255 ); border: 2px solid #FFFFFF; }",\n'
            '}\n'
            'local frame = "background-color: rgba(0,0,0,235); border:1px solid #404040;"\n'
            'local menu = "background-color: rgba(140,140,140,100%);"\n'
            'local title = "color: gray; font-size: 8pt;"\n'
            'local n = #add + #cafe\n')
LUA = "src_new/x/006_Map.lua"
MOD = sg.MODULE

GOOD_MODULE = ('S.ROLE = {\n'
               '  safe = {fill = "rgba(0,90,110,255)", border = "#00e5ff", text = "#ffffff", echo = "green"},\n'
               '  danger = {fill = "rgba(110,20,20,255)", border = "#ff6060", text = "#ffffff", hover = "rgba(150,30,30,255)", on = "rgba(220,40,40,255)", echo = "indian_red"},\n'
               '  none = {fill = "rgba(0,0,0,0)"},\n'
               '}\n'
               'S.STATE = {\n'
               '  ON = "green", YES = "green",\n'
               '  OFF = "grey",\n'
               '}\n'
               'S.HL = {\n'
               '  landed = {colour = "chartreuse", bold = true},\n'
               '  ours = {colour = "DodgerBlue"},\n'
               '  alert = {colour = "magenta", bold = true},\n'
               '  info = {colour = "NavajoWhite"},\n'
               '}\n'
               'S.BASHTAG = {\n'
               '  ATK = "chartreuse", PEW = "chartreuse",\n'
               '  DEN = "indian_red",\n'
               '  ["$$$$"] = "white",\n'
               '}\n')

OTHER_TABLES = ("\n| Word | Echo tag | Role |\n|---|---|---|\n"
                "| `ON`, `YES` | `green` | HERE |\n| `OFF` | `grey` | PLAIN |\n| `?` after a value | `gold` | OPEN |\n"
                "\n| Area | Tags |\n|---|---|\n| Tower | `[mnem]`, `[kite]` |\n| Own | `[gear]` |\n"
                "\n| Family | Highlight | Means |\n|---|---|---|\n| LANDED | `chartreuse`, bold | hit |\n"
                "| OURS | `DodgerBlue` | our own |\n| ALERT | `magenta`, bold | react |\n"
                "| INFO | `NavajoWhite` | read |\n"
                "\n| Tags | Family | Colour |\n|---|---|---|\n| `ATK`, `PEW` | LANDED | `chartreuse` |\n"
                "| `DEN` | DANGER | `indian_red` |\n| `$$$$` | a gain | `white` |\n\n")


def guide(roles=SAFE + DANGER + NOROW, follows="- `%s`\n- `%s`\n" % (LUA, MOD), palette=True, header=HEADER,
          other=OTHER_TABLES):
    text = "# Manual\n\n"
    if palette:
        text += "<!-- palette:start -->\n" + header + roles + CHROME + "<!-- palette:end -->\n\n"
    text += other
    text += "<!-- follows:start -->\n" + follows + "<!-- follows:end -->\n"
    return text


def run(files):
    rows = []
    temp = tempfile.TemporaryDirectory()
    try:
        for rel, data in files.items():
            path = os.path.join(temp.name, *rel.split("/"))
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8", newline="\n") as fh:
                fh.write(data)
        faults = sg.check(temp.name, rows.append)
    finally:
        temp.cleanup()
    return faults, rows


def base(**over):
    files = {sg.GUIDE: guide(), sg.TABLE: TABLE, LUA: GOOD_LUA, MOD: GOOD_MODULE}
    files.update(over)
    return files


def with_line(line):
    return GOOD_LUA + line + "\n"


class StyleGuideGate(unittest.TestCase):
    def test_a_file_that_follows_passes(self):
        faults, rows = run(base())
        self.assertEqual(faults, 0, rows)
        self.assertIn("OK -- 3 roles", rows[-1])
        self.assertIn("2 code names match", rows[-1])

    def test_upper_case_and_spaces_are_the_same_colour(self):
        # #FFFFFF and rgba( 110, 20, 20, 255 ) in GOOD_LUA: reverting norm()'s lower() or space strip fails here.
        faults, rows = run(base())
        self.assertEqual(faults, 0, rows)

    def test_a_new_hex_in_a_following_file_fails_with_its_line(self):
        faults, rows = run(base(**{LUA: with_line('local lava = "border: 2px solid #ff5a00;"')}))
        self.assertEqual(faults, 1, rows)
        self.assertIn("006_Map.lua:13 uses #ff5a00", rows[0])

    def test_other_colour_forms_are_seen(self):
        for line, token in (('local a = "color: #f00;"', "#f00"),
                            ('local a = "border: 1px solid #ff5a00aa;"', "#ff5a00aa"),
                            ('local a = "background-color: RGBA(1,2,3,4);"', "rgba(1,2,3,4)"),
                            ('local a = "background-color: rgba(0,0,0,0.5);"', "rgba(0,0,0,0.5)"),
                            ('local a = "color: rgb(255,0,0);"', "rgb(255,0,0)"),
                            ('local a = "border: 1px solid red;"', "red"),
                            ('local a = "background: transparent;"', "transparent")):
            faults, rows = run(base(**{LUA: with_line(line)}))
            self.assertEqual(faults, 1, (line, rows))
            self.assertIn("uses " + token + ",", rows[0])

    def test_a_lua_length_is_not_a_colour(self):
        # `#add + #cafe` in GOOD_LUA: a 3- or 4-digit hex outside a colour property is not read.
        faults, rows = run(base())
        self.assertEqual(faults, 0, rows)

    def test_a_function_named_rgb_is_not_a_colour(self):
        for line in ('  local r, g, b = _rgb(S.HUD.label)', '  local c = toRGB(name)'):
            faults, rows = run(base(**{LUA: with_line(line)}))
            self.assertEqual(faults, 0, (line, rows))

    def test_a_colour_after_a_backslash_escape_is_seen(self):
        # The n or t of a Lua escape is a word character: the colour after it must still fail.
        for line, token in (('local a = "\\nrgb(1,2,3)"', "rgb(1,2,3)"),
                            ('local a = "\\trgba(0,0,0,255)"', "rgba(0,0,0,255)"),
                            ('local a = "x\\nrgb(9,9,9)"', "rgb(9,9,9)")):
            faults, rows = run(base(**{LUA: with_line(line)}))
            self.assertEqual(faults, 1, (line, rows))
            self.assertIn("uses " + token + ",", rows[0])

    def test_a_name_that_ends_in_n_or_t_is_not_a_colour(self):
        for line in ('  local c = brgb(1,2,3)', '  local c = nrgb(x)', '  local c = print_rgb(x)'):
            faults, rows = run(base(**{LUA: with_line(line)}))
            self.assertEqual(faults, 0, (line, rows))

    def test_a_colour_only_in_a_comment_line_is_not_checked(self):
        faults, rows = run(base(**{LUA: with_line("  -- the lava border was #ff5a00")}))
        self.assertEqual(faults, 0, rows)

    def test_a_named_colour_needs_the_chrome_table(self):
        chrome_less = guide().replace("| Title | `gray`, 8pt |\n", "")
        faults, rows = run(base(**{sg.GUIDE: chrome_less}))
        self.assertEqual(faults, 1, rows)
        self.assertIn("uses gray,", rows[0])

    def test_one_border_for_two_meanings_fails(self):
        twin = DANGER.replace("#ff6060", "#00e5ff")
        faults, rows = run(base(**{sg.GUIDE: guide(roles=SAFE + twin + NOROW)}))
        self.assertIn("#00e5ff means two things: SAFE and DANGER", rows[0])

    def test_a_border_that_does_not_parse_fails(self):
        bad = SAFE.replace("`#00e5ff`", "`#00e5f`")
        faults, rows = run(base(**{sg.GUIDE: guide(roles=bad + DANGER + NOROW)}))
        self.assertTrue(any("is not one colour" in r for r in rows), rows)

    def test_an_echo_tag_missing_from_our_palette_fails(self):
        roles = SAFE.replace("`green`", "`silver`") + DANGER + NOROW
        faults, rows = run(base(**{sg.GUIDE: guide(roles=roles)}))
        self.assertGreaterEqual(faults, 1, rows)  # the module line lacks the tag too (check 6)
        self.assertIn("echo tag silver", rows[0])

    def test_any_orange_echo_tag_fails(self):
        for tag in ("orange", "orange_red1"):
            roles = SAFE.replace("`green`", "`%s`" % tag) + DANGER + NOROW
            faults, rows = run(base(**{sg.GUIDE: guide(roles=roles)}))
            self.assertGreaterEqual(faults, 1, (tag, rows))  # the module line lacks the tag too (check 6)
            self.assertIn("orange family is reserved", rows[0])

    def test_a_role_whose_code_lost_its_border_fails(self):
        lua = GOOD_LUA.replace("border: 2px solid #00e5ff", "border: 2px solid #ff6060")
        faults, rows = run(base(**{LUA: lua}))
        self.assertEqual(faults, 1, rows)
        self.assertIn("SAFE: STYLE.safe", rows[0])

    def test_a_role_whose_code_name_is_gone_fails(self):
        lua = GOOD_LUA.replace("  safe = ", "  safest = ")
        faults, rows = run(base(**{LUA: lua}))
        self.assertEqual(faults, 1, rows)
        self.assertIn("which no file of the follows list defines", rows[0])

    def test_a_missing_follows_file_fails(self):
        files = base()
        del files[LUA]
        faults, rows = run(files)
        self.assertTrue(any("does not exist" in r for r in rows), rows)

    def test_an_empty_follows_block_fails(self):
        faults, rows = run(base(**{sg.GUIDE: guide(follows="nothing yet\n")}))
        self.assertTrue(any("names no file" in r for r in rows), rows)

    def test_a_missing_block_fails(self):
        faults, rows = run(base(**{sg.GUIDE: guide(palette=False)}))
        self.assertEqual(faults, 1)
        self.assertIn("palette:start", rows[0])

    def test_a_missing_column_fails(self):
        header = HEADER.replace("| In the code |", "| Code |")
        faults, rows = run(base(**{sg.GUIDE: guide(header=header)}))
        self.assertEqual(faults, 1, rows)
        self.assertIn("no column In the code", rows[0])

    def test_a_missing_guide_fails(self):
        files = base()
        del files[sg.GUIDE]
        faults, rows = run(files)
        self.assertEqual(faults, 1)
        self.assertIn("is missing", rows[0])

    def test_a_row_with_a_missing_cell_fails(self):
        short = "| NEW | never seen | `rgba(80,30,110,255)` | `#c080ff` | `#ffffff` |\n"
        faults, rows = run(base(**{sg.GUIDE: guide(roles=SAFE + DANGER + NOROW + short)}))
        self.assertTrue(any("has 5 cells" in r for r in rows), rows)

    # Check 5: the module is in the follows list.
    def test_a_follows_list_without_the_module_fails(self):
        faults, rows = run(base(**{sg.GUIDE: guide(follows="- `%s`\n" % LUA)}))
        self.assertEqual(faults, 1, rows)
        self.assertIn("047_Style.lua is not in the follows list", rows[0])

    # Check 6: one S.ROLE line for each role, with its colours and its echo tag.
    def test_a_role_without_a_module_line_fails(self):
        mod = GOOD_MODULE.replace("  danger = {", "  dangerous = {")
        faults, rows = run(base(**{MOD: mod}))
        self.assertTrue(any("no entry `danger = {`" in r for r in rows), rows)

    def test_a_role_line_that_lost_a_colour_fails(self):
        mod = GOOD_MODULE.replace('border = "#ff6060"', 'border = "#ff6061"')
        faults, rows = run(base(**{MOD: mod}))
        self.assertTrue(any("DANGER lacks the colour #ff6060" in r for r in rows), rows)

    def test_a_role_line_that_lost_its_echo_tag_fails(self):
        mod = GOOD_MODULE.replace('echo = "indian_red"', 'echo = "red"')
        faults, rows = run(base(**{MOD: mod}))
        self.assertTrue(any('DANGER has echo "red", the manual says "indian_red"' in r for r in rows), rows)

    def test_a_role_line_outside_the_role_table_does_not_count(self):
        mod = GOOD_MODULE.replace("  danger = {", "  dangerx = {") + 'danger = {border = "#ff6060"}\n'
        faults, rows = run(base(**{MOD: mod}))
        self.assertTrue(any("no entry `danger = {`" in r for r in rows), rows)

    def test_a_role_entry_over_two_lines_passes(self):
        mod = GOOD_MODULE.replace('border = "#00e5ff", text', 'border = "#00e5ff",\n       text')
        self.assertIn("border = \"#00e5ff\",\n       text", mod)
        faults, rows = run(base(**{MOD: mod}))
        self.assertEqual(faults, 0, rows)

    def test_a_duplicate_echo_field_keeps_its_last_value(self):
        mod = GOOD_MODULE.replace('echo = "green"}', 'echo = "green", echo = "red"}')
        faults, rows = run(base(**{MOD: mod}))
        self.assertTrue(any('SAFE has echo "red", the manual says "green"' in r for r in rows), rows)

    def test_a_duplicate_colour_field_keeps_its_last_value(self):
        mod = GOOD_MODULE.replace('border = "#00e5ff",', 'border = "#00e5ff", border = "#111111",')
        faults, rows = run(base(**{MOD: mod}))
        self.assertTrue(any("SAFE lacks the colour #00e5ff" in r for r in rows), rows)

    def test_a_role_without_its_hover_colour_fails(self):
        mod = GOOD_MODULE.replace('hover = "rgba(150,30,30,255)", ', "")
        faults, rows = run(base(**{MOD: mod}))
        self.assertEqual(faults, 1, rows)
        self.assertIn("DANGER lacks the colour rgba(150,30,30,255)", rows[0])
        mod = GOOD_MODULE.replace('on = "rgba(220,40,40,255)", ', "")
        faults, rows = run(base(**{MOD: mod}))
        self.assertEqual(faults, 1, rows)
        self.assertIn("DANGER lacks the colour rgba(220,40,40,255)", rows[0])

    # Check 10: the highlight families. Check 11: the Bash Log tags.
    def test_a_highlight_family_that_differs_fails(self):
        for mod, want in ((GOOD_MODULE.replace('  ours = {colour = "DodgerBlue"},\n', ""), "S.HL lacks the family ours"),
                          (GOOD_MODULE.replace('  info = ', '  mystery = {colour = "grey"},\n  info = '),
                           "S.HL has the family mystery"),
                          (GOOD_MODULE.replace('colour = "magenta"', 'colour = "red"'), "S.HL: alert is red, the manual says magenta"),
                          (GOOD_MODULE.replace('{colour = "chartreuse", bold = true}', '{colour = "chartreuse"}'),
                           "S.HL: landed has bold False, the manual says bold True"),
                          (GOOD_MODULE.replace('{colour = "NavajoWhite"}', '{colour = "NavajoWhite", bold = true}'),
                           "S.HL: info has bold True, the manual says bold False")):
            faults, rows = run(base(**{MOD: mod}))
            self.assertEqual(faults, 1, (want, rows))
            self.assertIn(want, rows[0])

    def test_a_bash_tag_that_differs_fails(self):
        for mod, want in ((GOOD_MODULE.replace('DEN = "indian_red"', 'DEN = "white"'), "S.BASHTAG: DEN is white, the manual says indian_red"),
                          (GOOD_MODULE.replace('  DEN = "indian_red",\n', ""), "S.BASHTAG lacks the tag DEN"),
                          (GOOD_MODULE.replace('DEN = "indian_red",', 'DEN = "indian_red", XYZ = "grey",'), "S.BASHTAG has the tag XYZ"),
                          (GOOD_MODULE.replace('["$$$$"] = "white"', '["$$$$"] = "grey"'), "S.BASHTAG: $$$$ is grey, the manual says white"),
                          (GOOD_MODULE.replace('["$$$$"] = "white",\n', ""), "S.BASHTAG lacks the tag $$$$")):
            faults, rows = run(base(**{MOD: mod}))
            self.assertEqual(faults, 1, (want, rows))
            self.assertIn(want, rows[0])

    def test_a_manual_without_the_bash_table_fails(self):
        other = OTHER_TABLES.replace("| Tags | Family | Colour |", "| Tags | Group | Colour |")
        faults, rows = run(base(**{sg.GUIDE: guide(other=other)}))
        self.assertTrue(any("no Bash Log tag table" in r for r in rows), rows)

    # Check 7: the state words.
    def test_a_missing_extra_or_changed_state_word_fails(self):
        for mod, want in ((GOOD_MODULE.replace('  OFF = "grey",\n', ""), "lacks the state word OFF"),
                          (GOOD_MODULE.replace('  OFF = "grey",', '  OFF = "grey", MAYBE = "grey",'), "has the word MAYBE"),
                          (GOOD_MODULE.replace('OFF = "grey"', 'OFF = "indian_red"'), "OFF is indian_red, the manual says grey")):
            faults, rows = run(base(**{MOD: mod}))
            self.assertEqual(faults, 1, (want, rows))
            self.assertIn(want, rows[0])

    def test_a_manual_without_the_state_table_fails(self):
        other = OTHER_TABLES.replace("| Word | Echo tag | Role |", "| Term | Colour | Role |")
        faults, rows = run(base(**{sg.GUIDE: guide(other=other)}))
        self.assertTrue(any("no state-word table" in r for r in rows), rows)

    # Check 8: the tags of leviEcho, leviDebug and leviStatusHeader.
    def test_a_known_tag_passes_and_an_unknown_tag_fails(self):
        good = ('leviEcho("mnem", "x")\nleviDebug("kite", "y")\nleviStatusHeader("gear", "z")\n'
                'leviEcho(nil, "no tag")\nleviEcho(tag, "variable")\n')
        faults, rows = run(base(**{"src_new/x/use.lua": good}))
        self.assertEqual(faults, 0, rows)
        for fn in ("leviEcho", "leviDebug", "leviStatusHeader"):
            faults, rows = run(base(**{"src_new/x/use.lua": '%s("bogus", "x")\n' % fn}))
            self.assertEqual(faults, 1, (fn, rows))
            self.assertIn('use.lua:1 %s("bogus")' % fn, rows[0])
            self.assertIn("add it to the tag table first", rows[0])

    def test_a_space_before_the_bracket_and_an_empty_tag_are_seen(self):
        faults, rows = run(base(**{"src_new/x/use.lua": 'leviEcho ("bogus", "x")\n'}))
        self.assertEqual(faults, 1, rows)
        self.assertIn('use.lua:1 leviEcho("bogus")', rows[0])
        faults, rows = run(base(**{"src_new/x/use.lua": 'leviHighlight\t("rainbow")\n'}))
        self.assertEqual(faults, 1, rows)
        self.assertIn('leviHighlight("rainbow")', rows[0])
        faults, rows = run(base(**{"src_new/x/use.lua": 'leviEcho("", "x")\n'}))
        self.assertEqual(faults, 1, rows)
        self.assertIn("has an empty tag", rows[0])

    def test_a_tag_in_a_yaml_script_is_read_with_its_escaped_quotes(self):
        yaml = '  script: "leviEcho(\\"bogus\\", 1)\\n"\n'
        faults, rows = run(base(**{"src_new/x/_groups.yaml": yaml}))
        self.assertEqual(faults, 1, rows)
        self.assertIn('_groups.yaml:1 leviEcho("bogus")', rows[0])

    def test_tests_and_comment_lines_are_not_scanned_for_tags(self):
        faults, rows = run(base(**{"src_new/tests/test_x.lua": 'leviEcho("bogus", "x")\n',
                                   "src_new/x/use.lua": '-- leviEcho("bogus", "x")\n'}))
        self.assertEqual(faults, 0, rows)

    # Check 9: the families of leviHighlight.
    def test_a_known_family_passes_and_an_unknown_family_fails(self):
        faults, rows = run(base(**{"src_new/x/t.lua": 'leviHighlight("landed")\nleviHighlight("info", "text")\n'}))
        self.assertEqual(faults, 0, rows)
        faults, rows = run(base(**{"src_new/x/t.lua": 'leviHighlight("rainbow")\n'}))
        self.assertEqual(faults, 1, rows)
        self.assertIn('t.lua:1 leviHighlight("rainbow")', rows[0])

    def test_the_real_manual_and_code_agree(self):
        rows = []
        self.assertEqual(sg.check(os.path.dirname(HERE), rows.append), 0, rows)


if __name__ == "__main__":
    unittest.main(verbosity=1)
