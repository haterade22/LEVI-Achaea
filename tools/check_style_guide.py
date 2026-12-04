"""The UI style manual and the code agree (`.claude/projects/gui/style-guide.md`).

The manual is the one home of the LEVI look (the maintainer, 2026-12-04). This gate keeps it true:

  1. The palette block (between `<!-- palette:start -->` and `<!-- palette:end -->`) parses. Each role row
     has exactly one border colour (or `none`), and no border colour belongs to two roles: one colour, one
     meaning.
  2. Each echo tag of a role exists in `misc_scripts/007_Custom_Colour_Table.lua` (that table REPLACES
     Mudlet's palette, so a missing name throws at render time) and is not a name of the orange family,
     which the maintainer keeps in reserve (the same test as `tools/check_colours.py`).
  3. The follows block names at least one file; each exists; and every Qt colour in it, outside a `--`
     comment line, is a colour of the palette block. A colour is any `#hex` of 6 or 8 digits, any
     `rgb(...)` / `rgba(...)` in any case, and, in the value of a colour property (`color`,
     `background-color`, `background`, `border`, `border-color`, `border-<side>`), a 3-digit `#hex` and a
     colour NAME (`gray`). A name is allowed only when the Window chrome table names it.
  4. The first code name of each role (`STYLE.safe`) is a key in a file of the follows list (the module is
     checked by 6 instead), and that line
     carries the role's border colour: a role and its code cannot drift apart.

  5. The style module (`misc_scripts/047_Style.lua`) is in the follows list, so check 3 holds its colours.
  6. For each role row of the palette table the module's `S.ROLE` has an entry `<role> = { ... }` (it may span
     lines; a repeated field keeps its LAST value, as in Lua) whose values hold every colour of the row's Fill,
     Border, Text and Hover / On cells, and whose `echo` is the row's echo tag.
  7. The state-word table of section 5 (header `Word`, `Echo tag`) and the module's `S.STATE` block hold
     exactly the same words with the same tags.
  8. Every literal first argument of `leviEcho(`, `leviDebug(` and `leviStatusHeader(` in `src_new` (not
     `src_new/tests`) is a subsystem tag of the tag table of section 5 (header `Area`, `Tags`).
  9. Every literal first argument of `leviHighlight(` in `src_new` (not `src_new/tests`) is a family of the
     highlight table of section 6 (header `Family`).
 10. The module's `S.HL` and the highlight table of section 6 hold the same families, each with the same
     colour and the same bold.
 11. The module's `S.BASHTAG` and the Bash Log tag table of section 11 (header `Tags`, `Family`, `Colour`)
     hold the same tags with the same colours.

A literal tag or family is checked; a tag passed as a variable is not. An empty literal tag fails (it prints `[]`).

It reads stylesheet strings only: a colour set through `setBackgroundColor(r, g, b)` is not seen.

Usage: python -B tools/check_style_guide.py [repository root]
"""
import io
import os
import re
import sys

GUIDE = ".claude/projects/gui/style-guide.md"
TABLE = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/007_Custom_Colour_Table.lua"
MODULE = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/047_Style.lua"
ECHO_CALL = re.compile(r"(?<![\w.])(leviEcho|leviDebug|leviStatusHeader)\s*\(\s*\\?[\"']([^\"'\\]*)")
HL_CALL = re.compile(r"(?<![\w.])(leviHighlight)\s*\(\s*\\?[\"']([^\"'\\]*)")

# Everywhere: a 6- or 8-digit hex (a 3-digit one would also match a Lua length such as `#add`), and an
# rgb()/rgba() of any spelling.
HEX = re.compile(r"#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?(?![0-9a-zA-Z_])")
# A word character before it makes a name, not a colour: `_rgb(name)`, `toRGB(x)`. The n, t and r of a
# backslash escape are not part of a name, so a colour after one still counts (a Lua "\nrgb(1,2,3)").
RGB = re.compile(r"(?:(?<![\w])|(?<=\\[nrtabfv]))rgba?\([^)]*\)", re.I)
# Inside the value of a colour property only: the short hex and the colour names.
PROP = re.compile(r"(?<![\w-])(color|background-color|background|border-color|border|"
                  r"border-(?:top|bottom|left|right)(?:-color)?)\s*:\s*([^;\"'}\]]+)", re.I)
SHORT = re.compile(r"#[0-9a-fA-F]{3}(?![0-9a-zA-Z_])")
WORD = re.compile(r"(?<![\w#.-])[A-Za-z]+(?![\w(-])")
KEYWORDS = {"solid", "dashed", "dotted", "double", "groove", "ridge", "inset", "outset", "none", "hidden",
            "px", "pt", "em", "important"}
TICK = re.compile(r"`([^`]+)`")
NONE = {"none", "-", ""}


def norm(token):
    """One spelling per colour: lower case, no spaces."""
    return re.sub(r"\s+", "", token).lower()


def colours(text, names=False):
    """The colours of a text. With names, also the short hex and the colour names in property values."""
    found = {norm(t) for t in HEX.findall(text)} | {norm(t) for t in RGB.findall(text)}
    if names:
        for _, value in PROP.findall(text):
            rest = RGB.sub(" ", HEX.sub(" ", value))
            found |= {norm(t) for t in SHORT.findall(rest)}
            found |= {w.lower() for w in WORD.findall(SHORT.sub(" ", rest)) if w.lower() not in KEYWORDS}
    return found


def block(text, name):
    m = re.search(r"<!-- %s:start -->(.*?)<!-- %s:end -->" % (name, name), text, re.S)
    return m.group(1) if m else None


def rows(table_text):
    """The cells of each markdown table row that is not a rule."""
    out = []
    for line in table_text.splitlines():
        line = line.strip()
        if not line.startswith("|") or re.match(r"^\|[\s|:-]+\|$", line):
            continue
        out.append([c.strip() for c in line.strip("|").split("|")])
    return out


def tables(text):
    """Each markdown table of a text: a list of row-cell lists (the header first, rules dropped)."""
    out, cur = [], []
    for line in text.splitlines():
        if line.strip().startswith("|"):
            cur.append(line)
        else:
            if cur:
                out.append(rows("\n".join(cur)))
            cur = []
    if cur:
        out.append(rows("\n".join(cur)))
    return out


def lua_block(lines, opener):
    """The lines of `opener = {` up to the closing `}` at the start of a line (comment lines dropped)."""
    out, inside = [], False
    for line in lines:
        if not inside:
            if re.match(r"\s*%s\s*=\s*\{" % re.escape(opener), line):
                inside = True
            continue
        if line.startswith("}"):
            break
        if not line.lstrip().startswith("--"):
            out.append(line)
    return out if inside else None


def lua_entries(lines):
    """name -> body of each `name = { ... }` entry (it may span lines; no nested braces) of a block's lines.
    A name that appears twice keeps its last entry."""
    out = {}
    for m in re.finditer(r"^\s*([A-Za-z_]\w*)\s*=\s*\{([^{}]*)\}", "".join(lines), re.M):
        out[m.group(1)] = m.group(2)
    return out


def lua_fields(body):
    """key -> value of the `key = "text"`, `key = true` and `key = false` pairs of an entry; the LAST one wins."""
    out = {}
    for m in re.finditer(r'([A-Za-z_]\w*)\s*=\s*(?:"([^"]*)"|(true|false)\b)', body):
        out[m.group(1)] = m.group(2) if m.group(2) is not None else m.group(3)
    return out


def calls(root, pattern):
    """(file, line number, function, first argument) of each literal call of a pattern in src_new."""
    found = []
    base = os.path.join(root, "src_new")
    for dirpath, dirnames, filenames in os.walk(base):
        rel_dir = os.path.relpath(dirpath, base).replace(os.sep, "/")
        if rel_dir == "tests" or rel_dir.startswith("tests/"):
            dirnames[:] = []
            continue
        for name in sorted(filenames):
            if not name.endswith((".lua", ".yaml")):
                continue
            fp = os.path.join(dirpath, name)
            rel = os.path.relpath(fp, root).replace(os.sep, "/")
            for n, line in enumerate(read_lines(fp), 1):
                if line.lstrip().startswith("--"):
                    continue
                for m in pattern.finditer(line):
                    found.append((rel, n, m.group(1), m.group(2)))
    return found


def palette_names(root):
    with io.open(os.path.join(root, TABLE), encoding="utf-8", errors="replace") as fh:
        src = fh.read()
    names = set(re.findall(r'\["([a-zA-Z_0-9]+)"\]\s*=', src))
    names |= set(re.findall(r"^\s*([a-zA-Z_][a-zA-Z_0-9]*)\s*=\s*\{", src, re.M))
    return names


def read_lines(path):
    with io.open(path, encoding="utf-8", errors="replace") as fh:
        return fh.readlines()


def check(root, say):
    """Return the number of faults; `say` gets one line per fault, or one OK line."""
    faults = 0

    def fail(msg):
        nonlocal faults
        say("check_style_guide: FAIL -- " + msg)
        faults += 1

    path = os.path.join(root, GUIDE)
    if not os.path.isfile(path):
        fail("%s is missing" % GUIDE)
        return faults
    with io.open(path, encoding="utf-8") as fh:
        text = fh.read()
    pal = block(text, "palette")
    fol = block(text, "follows")
    for name, part in (("palette", pal), ("follows", fol)):
        if part is None:
            fail("%s has no <!-- %s:start --> ... <!-- %s:end --> block" % (GUIDE, name, name))
    if faults:
        return faults

    parts = pal.split("**Window chrome**")
    roles_text, chrome_text = parts[0], (parts[1] if len(parts) > 1 else "")
    allowed = colours(pal)
    allowed |= {t.strip().lower() for t in TICK.findall(chrome_text) if re.match(r"^[A-Za-z]+$", t.strip())}
    known = palette_names(root)

    # 1 and 2: the role table, with the columns Role, Border, Echo tag and In the code.
    table = rows(roles_text)
    header = table[0] if table else []
    need = ("Role", "Border", "Echo tag", "In the code")
    missing = [c for c in need if c not in header]
    if missing:
        fail("the role table has no column %s" % ", ".join(missing))
        return faults
    ri, bi, ei, ci = (header.index(c) for c in need)
    seen, code_checks, roles = {}, [], 0
    for cells in table[1:]:
        if len(cells) != len(header):
            fail("role row %r has %d cells, the header %d" % (cells[0] if cells else "", len(cells), len(header)))
            continue
        roles += 1
        role = cells[ri]
        border = colours(cells[bi])
        if len(border) != 1 and cells[bi].strip("` ").lower() not in NONE:
            fail("%s: the border %r is not one colour (or none)" % (role, cells[bi]))
        for b in border:
            if b in seen:
                fail("the border %s means two things: %s and %s" % (b, seen[b], role))
            seen[b] = role
        for tag in TICK.findall(cells[ei]):
            tag = tag.strip()
            if "orange" in tag.lower():
                fail("%s uses the echo tag %s: the orange family is reserved" % (role, tag))
            elif tag not in known:
                fail("%s uses the echo tag %s, which is not in %s" % (role, tag, TABLE))
        code = [t.strip() for t in TICK.findall(cells[ci])]
        if code and len(border) == 1:
            code_checks.append((role, code[0], next(iter(border))))

    # 3: the files that follow the manual.
    files = [t.strip() for t in TICK.findall(fol)]
    if not files:
        fail("the follows block names no file")
    lines_of = {}
    for rel in files:
        fp = os.path.join(root, rel)
        if not os.path.isfile(fp):
            fail("%s is in the follows list but does not exist" % rel)
            continue
        lines_of[rel] = read_lines(fp)
        for n, line in enumerate(lines_of[rel], 1):
            if line.lstrip().startswith("--"):
                continue
            for c in sorted(colours(line, names=True) - allowed):
                fail("%s:%d uses %s, which is not a colour of the manual (add a row to %s first)"
                     % (rel, n, c, GUIDE))

    # 4: each role's first code name is a key in a follows file, on a line with the role's border.
    for role, name, border in code_checks:
        key = name.split(".")[-1]
        pat = re.compile(r"(?<![\w.])%s\s*=\s*" % re.escape(key))
        hits = [(rel, n, line) for rel, ls in lines_of.items() if rel != MODULE for n, line in enumerate(ls, 1)
                if pat.search(line) and not line.lstrip().startswith("--")]
        if not hits:
            fail("%s names %s, which no file of the follows list defines" % (role, name))
        elif not any(border in colours(line) for _, _, line in hits):
            rel, n, _ = hits[0]
            fail("%s: %s (%s:%d) does not carry the role's border %s" % (role, name, rel, n, border))

    # 5: the style module follows the manual.
    if MODULE not in files:
        fail("%s is not in the follows list: add it, so that check 3 holds its colours" % MODULE)
    if MODULE in lines_of:
        mod = lines_of[MODULE]
        # 6: one `<role> = {` entry in S.ROLE for each role row, with its colours and its echo tag.
        role_lines = lua_block(mod, "S.ROLE")
        if role_lines is None:
            fail("%s has no S.ROLE table" % MODULE)
        else:
            entries = lua_entries(role_lines)
            cols = {c: header.index(c) for c in ("Fill", "Border", "Text", "Hover / On fill") if c in header}
            for cells in table[1:]:
                if len(cells) != len(header):
                    continue
                role = cells[ri]
                if role.lower() not in entries:
                    fail("S.ROLE has no entry `%s = {` for the role %s" % (role.lower(), role))
                    continue
                fields = lua_fields(entries[role.lower()])
                have_cols = {norm(v) for v in fields.values()}
                want = set()
                for c, i in cols.items():
                    want |= colours(cells[i])
                for c in sorted(want - have_cols):
                    fail("S.ROLE entry of %s lacks the colour %s of the manual" % (role, c))
                for tag in TICK.findall(cells[ei]):
                    if fields.get("echo") != tag.strip():
                        fail("S.ROLE entry of %s has echo \"%s\", the manual says \"%s\""
                             % (role, fields.get("echo"), tag.strip()))
        # 7: the state words.
        want_state = None
        for t in tables(text):
            if t and "Word" in t[0] and "Echo tag" in t[0]:
                wi, ti = t[0].index("Word"), t[0].index("Echo tag")
                want_state = {}
                for cells in t[1:]:
                    tags = [x.strip() for x in TICK.findall(cells[ti])]
                    for w in TICK.findall(cells[wi]):
                        if re.match(r"^[A-Z]+$", w.strip()) and tags:
                            want_state[w.strip()] = tags[0]
                break
        state_lines = lua_block(mod, "S.STATE")
        if want_state is None:
            fail("%s has no state-word table (header Word, Echo tag)" % GUIDE)
        elif state_lines is None:
            fail("%s has no S.STATE table" % MODULE)
        else:
            have = dict(re.findall(r"([A-Za-z_]+)\s*=\s*\"([^\"]+)\"", "\n".join(state_lines)))
            for w in sorted(set(want_state) - set(have)):
                fail("S.STATE lacks the state word %s of the manual" % w)
            for w in sorted(set(have) - set(want_state)):
                fail("S.STATE has the word %s, which the manual does not list" % w)
            for w in sorted(set(have) & set(want_state)):
                if have[w] != want_state[w]:
                    fail("S.STATE: %s is %s, the manual says %s" % (w, have[w], want_state[w]))

        # 10: the highlight families. 11: the Bash Log tags.
        want_hl, want_bash = None, None
        for t in tables(text):
            if t and "Family" in t[0] and "Highlight" in t[0]:
                fi, hi = t[0].index("Family"), t[0].index("Highlight")
                want_hl = {}
                for cells in t[1:]:
                    tick = TICK.findall(cells[hi])
                    fam = cells[fi].strip("` ").lower()
                    if fam and tick:
                        want_hl[fam] = (tick[0].strip(), "bold" in cells[hi].lower())
            if t and "Tags" in t[0] and "Family" in t[0] and "Colour" in t[0]:
                ti, ci2 = t[0].index("Tags"), t[0].index("Colour")
                want_bash = {}
                for cells in t[1:]:
                    tick = TICK.findall(cells[ci2])
                    for tag in TICK.findall(cells[ti]):
                        if tick:
                            want_bash[tag.strip()] = tick[0].strip()
        hl_lines = lua_block(mod, "S.HL")
        if want_hl is None:
            fail("%s has no highlight family table (header Family, Highlight)" % GUIDE)
        elif hl_lines is None:
            fail("%s has no S.HL table" % MODULE)
        else:
            have_hl = {}
            for fam, body in lua_entries(hl_lines).items():
                f = lua_fields(body)
                have_hl[fam] = (f.get("colour"), f.get("bold") == "true")
            for fam in sorted(set(want_hl) - set(have_hl)):
                fail("S.HL lacks the family %s of the manual (%s, bold %s)" % ((fam,) + want_hl[fam]))
            for fam in sorted(set(have_hl) - set(want_hl)):
                fail("S.HL has the family %s, which the manual does not list" % fam)
            for fam in sorted(set(have_hl) & set(want_hl)):
                if have_hl[fam][0] != want_hl[fam][0]:
                    fail("S.HL: %s is %s, the manual says %s" % (fam, have_hl[fam][0], want_hl[fam][0]))
                if have_hl[fam][1] != want_hl[fam][1]:
                    fail("S.HL: %s has bold %s, the manual says bold %s" % (fam, have_hl[fam][1], want_hl[fam][1]))
        bash_lines = lua_block(mod, "S.BASHTAG")
        if want_bash is None:
            fail("%s has no Bash Log tag table (header Tags, Family, Colour)" % GUIDE)
        elif bash_lines is None:
            fail("%s has no S.BASHTAG table" % MODULE)
        else:
            have_bash = {}
            for m in re.finditer(r'(?:\[\s*"([^"]+)"\s*\]|([A-Za-z_]\w*))\s*=\s*"([^"]*)"', "".join(bash_lines)):
                have_bash[m.group(1) or m.group(2)] = m.group(3)
            for tag in sorted(set(want_bash) - set(have_bash)):
                fail("S.BASHTAG lacks the tag %s of the manual (%s)" % (tag, want_bash[tag]))
            for tag in sorted(set(have_bash) - set(want_bash)):
                fail("S.BASHTAG has the tag %s, which the manual does not list" % tag)
            for tag in sorted(set(have_bash) & set(want_bash)):
                if have_bash[tag] != want_bash[tag]:
                    fail("S.BASHTAG: %s is %s, the manual says %s" % (tag, have_bash[tag], want_bash[tag]))

    # 8: the tags of leviEcho, leviDebug and leviStatusHeader calls.
    tags_ok, fams_ok = None, None
    for t in tables(text):
        if t and "Area" in t[0] and "Tags" in t[0]:
            ti = t[0].index("Tags")
            tags_ok = set()
            for cells in t[1:]:
                for x in TICK.findall(cells[ti]):
                    m = re.match(r"^\[([A-Za-z0-9_]+)\]$", x.strip())
                    if m:
                        tags_ok.add(m.group(1))
        if t and "Family" in t[0] and "Highlight" in t[0]:
            fi = t[0].index("Family")
            fams_ok = {cells[fi].strip("` ").lower() for cells in t[1:] if cells[fi].strip("` ")}
    if tags_ok is None:
        fail("%s has no subsystem tag table (header Area, Tags)" % GUIDE)
    else:
        for rel, n, fn, arg in calls(root, ECHO_CALL):
            if arg == "":
                fail("%s:%d %s(\"\") has an empty tag, which prints []" % (rel, n, fn))
            elif arg not in tags_ok:
                fail("%s:%d %s(\"%s\") uses a tag that is not in the manual (add it to the tag table first)"
                     % (rel, n, fn, arg))
    # 9: the families of leviHighlight calls.
    if fams_ok is None:
        fail("%s has no highlight family table (header Family)" % GUIDE)
    else:
        for rel, n, fn, arg in calls(root, HL_CALL):
            if arg not in fams_ok:
                fail("%s:%d leviHighlight(\"%s\") is not a family of the manual (section 6)" % (rel, n, arg))

    if not faults:
        say("check_style_guide: OK -- %d roles, %d colours, %d file(s) follow the manual, %d code names match"
            % (roles, len(allowed), len(files), len(code_checks)))
    return faults


def main(argv):
    root = argv[1] if len(argv) > 1 else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    return 1 if check(root, print) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
