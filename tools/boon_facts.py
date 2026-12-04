"""List where the code names a boon (a hard-coded fact about it), for a season change.

Boon names: the keys of M.BOON_SEED in src_new/.../mnemosyne/010_Boon_Seed.lua, and with --profile DIR the names in
DIR/mnemosyne_boons.lua. Scanned: src_new/**/*.lua, except src_new/tests/ and the seed file itself. A hit is the name,
any case, as a whole phrase (not inside a longer word) on a line whose code part (before `--`) holds it. A line inside
a `--[[ ... ]]` comment is skipped; the `--[[mudlet` header of a file is not, so a trigger `pattern:` line counts.
A short or common name gives noise: the count is printed so that the reader can judge. With --changed, each boon also
gets the line of its seed entry, because a new install starts with the seed's (old) text.
Not found (review of v4.7.599): a name split over two strings, a name in a regex with `\\s+` or `.` between its words,
a name after a `--` inside a string on the same line, a name in a `--[=[ ... ]=]` comment or in an inline script of
`_groups.yaml` (none holds a boon name on 2026-12-03). For such a boon, `git grep -n` its last word as well.

    python tools/boon_facts.py                          # every boon with a hit
    python tools/boon_facts.py --names                  # only "Name (N)", most hits first
    python tools/boon_facts.py --changed --profile DIR [--season N]
                                                        # the boons that Season N changed or added: what changed, then the hits

Standard library only.
"""
import argparse
import glob
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wade_db  # noqa: E402  (load_table, as_list)

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SEED = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/010_Boon_Seed.lua"
KEY = re.compile(r'^\s*\["(.+?)"\]\s*=\s*\{')
CUT = 140
# record field of the catalogue that held the value before the season, and the field it is compared with
PAIRS = (("baseDescription", "description"), ("baseRarity", "rarity"), ("baseMaxEchoes", "maxEchoes"),
         ("baseUnlockedBy", "unlockedBy"), ("baseConflicts", "conflictsWith"))


def seed_lines(root):
    """{name: line number of its key} in the seed file (the text a new install starts with)."""
    path = os.path.join(root, SEED)
    if not os.path.exists(path):
        return {}
    out = {}
    with open(path, encoding="utf-8", errors="replace") as f:
        for n, line in enumerate(f, 1):
            m = KEY.match(line)
            if m:
                out.setdefault(m.group(1), n)
    return out


def seed_names(root):
    return list(seed_lines(root))


def code_files(root):
    seed, tests = os.path.normpath(os.path.join(root, SEED)), os.path.normpath(os.path.join(root, "src_new", "tests"))
    for path in sorted(glob.glob(os.path.join(root, "src_new", "**", "*.lua"), recursive=True)):
        p = os.path.normpath(path)
        if p != seed and not p.startswith(tests + os.sep):
            yield path


def code_lines(path):
    """(line number, code part of the line) for each line that is not comment-only. The code part ends at `--`."""
    in_block = False
    with open(path, encoding="utf-8", errors="replace") as f:
        for n, line in enumerate(f, 1):
            text = line.rstrip("\r\n")
            if in_block:
                if "]]" in text:
                    in_block = False
                continue
            stripped = text.strip()
            if stripped.startswith("--[[") and not stripped.startswith("--[[mudlet"):
                in_block = "]]" not in stripped
                continue
            yield n, "" if stripped.startswith("--[[mudlet") else text.split("--", 1)[0]


def scan(root, names):
    """{name: [(relative path, line number, trimmed line)]} for the names that have a hit."""
    pats = {n: re.compile(r"(?<!\w)" + re.escape(n) + r"(?!\w)", re.I) for n in names}
    hits = {}
    for path in code_files(root):
        rel = os.path.relpath(path, root).replace("\\", "/")
        with open(path, encoding="utf-8", errors="replace") as f:
            raw = f.read().splitlines()
        for n, code in code_lines(path):
            if not code.strip():
                continue
            for name, pat in pats.items():
                if pat.search(code):
                    hits.setdefault(name, []).append((rel, n, raw[n - 1].strip()[:CUT]))
    return hits


def catalogue(profile):
    path = os.path.join(profile, "mnemosyne_boons.lua")
    if not os.path.exists(path):
        return None
    return (wade_db.load_table(path).get("boons")) or {}


def as_value(v):
    if isinstance(v, dict):
        return sorted(str(x) for x in wade_db.as_list(v))
    return v


def changes(rec):
    """The base* fields that differ from the current value: [(field, before, now)]."""
    out = []
    for base, now in PAIRS:
        if base in rec and as_value(rec[base]) != as_value(rec.get(now)):
            out.append((now, as_value(rec[base]), as_value(rec.get(now))))
    return out


def short(v):
    s = repr(v) if not isinstance(v, str) else '"%s"' % v
    return s if len(s) <= 200 else s[:197] + "..."


def season_mark(rec, season):
    if rec.get("newSeason") == season:
        return "NEW"
    if rec.get("changedSeason") == season:
        return "CHANGED"
    # Seen before the climb's season came, and not known then (007, v4.7.602): NEW at its first sighting in it.
    return "EARLY" if rec.get("unknownSeason") == season else None


MARK_TEXT = {"NEW": " NEW", "EARLY": " NEW? (not known, seen before the season came)"}


def main(argv=None):
    ap = argparse.ArgumentParser(description="List where the code names a boon (hard-coded facts to check when a season changes a boon).")
    ap.add_argument("--profile", metavar="DIR", help="Mudlet profile folder: adds the names of its mnemosyne_boons.lua")
    ap.add_argument("--changed", action="store_true", help="only the boons that a season changed or added (needs --profile)")
    ap.add_argument("--season", type=int, help="the season for --changed (default: the highest changedSeason, newSeason or unknownSeason in the catalogue)")
    ap.add_argument("--names", action="store_true", help="only the 'Name (N)' lines, most hits first")
    ap.add_argument("--root", default=ROOT, help=argparse.SUPPRESS)
    a = ap.parse_args(argv)
    cat = catalogue(a.profile) if a.profile else None
    if a.profile and cat is None:
        print("no mnemosyne_boons.lua in " + a.profile)
        if a.changed:
            return 0
    marked, season = {}, None
    if a.changed:
        if cat is None:
            print("--changed needs --profile DIR with a mnemosyne_boons.lua")
            return 0
        seasons = [r[k] for r in cat.values() if isinstance(r, dict) for k in ("changedSeason", "newSeason", "unknownSeason") if isinstance(r.get(k), (int, float))]
        season = a.season if a.season is not None else (max(seasons) if seasons else None)
        marked = {n: r for n, r in cat.items() if isinstance(r, dict) and season is not None and season_mark(r, season)}
        if not marked:
            print("no boon is marked changed or new" + (" in season %d" % season if a.season is not None else ""))
            return 0
        names = sorted(marked)
    else:
        names = sorted(set(seed_names(a.root)) | set((cat or {}).keys()))
    hits = scan(a.root, names)
    if a.changed:
        order = names
    elif a.names:
        order = sorted(hits, key=lambda n: (-len(hits[n]), n))
    else:
        order = sorted(hits)
    seeded = seed_lines(a.root) if a.changed else {}
    if a.changed:
        print("Season %d: %d boons changed or new" % (season, len(names)))
    for n in order:
        h = hits.get(n, [])
        if a.changed:
            print("%s (%d)%s" % (n, len(h), MARK_TEXT.get(season_mark(marked[n], season), "")))
            for field, before, now in changes(marked[n]):
                print("  %s: was %s, now %s" % (field, short(before), short(now)))
            # The seed is not scanned above (it names every boon), but a new install starts with its text.
            if n in seeded:
                print("  seed: %s:%d" % (SEED, seeded[n]))
            if not h:
                print("  no code names it")
        else:
            print("%s (%d)" % (n, len(h)))
        if not a.names:
            for rel, ln, text in h:
                print("  %s:%d: %s" % (rel, ln, text))
    return 0


if __name__ == "__main__":
    sys.exit(main())
