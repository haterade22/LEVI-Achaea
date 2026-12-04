"""The UI style manual and the code agree (`.claude/projects/gui/style-guide.md`).

The manual is the one home of the LEVI look (the maintainer, 2026-12-04). This gate keeps it true:

  1. The palette block (between `<!-- palette:start -->` and `<!-- palette:end -->`) parses. Each role row
     has a border colour of its own: one colour, one meaning.
  2. Each echo tag of a role exists in `misc_scripts/007_Custom_Colour_Table.lua` (that table REPLACES
     Mudlet's palette, so a missing name throws at render time) and is not a name of the orange family,
     which the maintainer keeps in reserve.
  3. Each file in the follows block exists, and every Qt colour in it (`#rrggbb`, `rgba(...)`, outside a
     `--` comment line) is a colour of the palette block. A new colour in such a file needs a manual row
     first.

Usage: python -B tools/check_style_guide.py [repository root]
"""
import io
import os
import re
import sys

GUIDE = ".claude/projects/gui/style-guide.md"
TABLE = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/007_Custom_Colour_Table.lua"
ORANGE = {"orange", "dark_orange", "DarkOrange", "orange_red", "OrangeRed"}

HEX = re.compile(r"#[0-9a-fA-F]{6}\b")
RGBA = re.compile(r"rgba\(\s*\d+\s*,\s*\d+\s*,\s*\d+\s*,\s*\d+%?\s*\)")
TICK = re.compile(r"`([^`]+)`")


def norm(token):
    """One spelling per colour: lower-case hex, rgba without spaces."""
    return re.sub(r"\s+", "", token).lower()


def colours(text):
    return {norm(t) for t in HEX.findall(text)} | {norm(t) for t in RGBA.findall(text)}


def block(text, name):
    m = re.search(r"<!-- %s:start -->(.*?)<!-- %s:end -->" % (name, name), text, re.S)
    return m.group(1) if m else None


def rows(table_text):
    """The cells of each markdown table row that is not a header or a rule."""
    out = []
    for line in table_text.splitlines():
        line = line.strip()
        if not line.startswith("|") or re.match(r"^\|[\s|:-]+\|$", line):
            continue
        out.append([c.strip() for c in line.strip("|").split("|")])
    return out


def palette_names(root):
    src = io.open(os.path.join(root, TABLE), encoding="utf-8", errors="replace").read()
    names = set(re.findall(r'\["([a-zA-Z_0-9]+)"\]\s*=', src))
    names |= set(re.findall(r"^\s*([a-zA-Z_][a-zA-Z_0-9]*)\s*=\s*\{", src, re.M))
    return names


def check(root, say):
    """Return the number of faults; `say` gets one line per fault and a summary."""
    faults = 0
    path = os.path.join(root, GUIDE)
    if not os.path.isfile(path):
        say("check_style_guide: FAIL -- %s is missing" % GUIDE)
        return 1
    text = io.open(path, encoding="utf-8").read()
    pal = block(text, "palette")
    fol = block(text, "follows")
    for name, part in (("palette", pal), ("follows", fol)):
        if part is None:
            say("check_style_guide: FAIL -- %s has no <!-- %s:start --> ... <!-- %s:end --> block"
                % (GUIDE, name, name))
            faults += 1
    if faults:
        return faults

    allowed = colours(pal)
    known = palette_names(root)

    # 1 and 2: the role table is the first table of the block, with a "Border" and an "Echo tag" column.
    table = rows(pal.split("**Window chrome**")[0])
    header = table[0] if table else []
    if "Border" not in header or "Echo tag" not in header or "Role" not in header:
        say("check_style_guide: FAIL -- the role table needs the columns Role, Border and Echo tag")
        return faults + 1
    bi, ei, ri = header.index("Border"), header.index("Echo tag"), header.index("Role")
    seen = {}
    roles = 0
    for cells in table[1:]:
        if len(cells) != len(header):
            say("check_style_guide: FAIL -- role row %r has %d cells, the header %d"
                % (cells[0] if cells else "", len(cells), len(header)))
            faults += 1
            continue
        roles += 1
        role = cells[ri]
        for b in colours(cells[bi]):
            if b in seen:
                say("check_style_guide: FAIL -- the border %s means two things: %s and %s"
                    % (b, seen[b], role))
                faults += 1
            seen[b] = role
        for tag in TICK.findall(cells[ei]):
            tag = tag.strip()
            if tag in ORANGE:
                say("check_style_guide: FAIL -- %s uses the echo tag %s: the orange family is reserved"
                    % (role, tag))
                faults += 1
            elif tag not in known:
                say("check_style_guide: FAIL -- %s uses the echo tag %s, which is not in %s"
                    % (role, tag, TABLE))
                faults += 1

    # 3: every Qt colour of each file that follows the manual is a manual colour.
    files = [t.strip() for t in TICK.findall(fol)]
    for rel in files:
        fp = os.path.join(root, rel)
        if not os.path.isfile(fp):
            say("check_style_guide: FAIL -- %s is in the follows list but does not exist" % rel)
            faults += 1
            continue
        with io.open(fp, encoding="utf-8", errors="replace") as fh:
            lines = fh.readlines()
        for n, line in enumerate(lines, 1):
            if line.lstrip().startswith("--"):
                continue
            for c in sorted(colours(line) - allowed):
                say("check_style_guide: FAIL -- %s:%d uses %s, which is not a colour of the manual "
                    "(add a row to %s first)" % (rel, n, c, GUIDE))
                faults += 1

    if not faults:
        say("check_style_guide: OK -- %d roles, %d colours, %d file(s) follow the manual"
            % (roles, len(allowed), len(files)))
    return faults


def main(argv):
    root = argv[1] if len(argv) > 1 else os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    return 1 if check(root, print) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
