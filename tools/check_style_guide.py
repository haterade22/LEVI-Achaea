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
  4. The first code name of each role (`STYLE.safe`) is a key in a file of the follows list, and that line
     carries the role's border colour: a role and its code cannot drift apart.

It reads stylesheet strings only: a colour set through `setBackgroundColor(r, g, b)` is not seen.

Usage: python -B tools/check_style_guide.py [repository root]
"""
import io
import os
import re
import sys

GUIDE = ".claude/projects/gui/style-guide.md"
TABLE = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/007_Custom_Colour_Table.lua"

# Everywhere: a 6- or 8-digit hex (a 3-digit one would also match a Lua length such as `#add`), and an
# rgb()/rgba() of any spelling.
HEX = re.compile(r"#[0-9a-fA-F]{6}(?:[0-9a-fA-F]{2})?(?![0-9a-zA-Z_])")
RGB = re.compile(r"rgba?\([^)]*\)", re.I)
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
        hits = [(rel, n, line) for rel, ls in lines_of.items() for n, line in enumerate(ls, 1)
                if pat.search(line) and not line.lstrip().startswith("--")]
        if not hits:
            fail("%s names %s, which no file of the follows list defines" % (role, name))
        elif not any(border in colours(line) for _, _, line in hits):
            rel, n, _ = hits[0]
            fail("%s: %s (%s:%d) does not carry the role's border %s" % (role, name, rel, n, border))

    if not faults:
        say("check_style_guide: OK -- %d roles, %d colours, %d file(s) follow the manual, %d code names match"
            % (roles, len(allowed), len(files), len(code_checks)))
    return faults


def main(argv):
    root = argv[1] if len(argv) > 1 else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    return 1 if check(root, print) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
