"""A boon line is tagged to its boon, or it is lost data.

Check the client registry, the real trigger callers and captured game text. Exact
patterns must occur verbatim; legacy regexes must match a physical captured line.
PROC_UNCAPTURED entries are reported, never treated as captured evidence.
Run: python -B tools/check_boon_lines.py
"""
from pathlib import Path
import re
import sys

from check_orphans import strip_comments
from check_wrap import patterns

ROOT = Path(__file__).resolve().parent.parent
RECORDER = Path("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/020_Wade_Log.lua")
KINDS = {"proc", "dodge", "focus", "cure", "kill", "ripple"}
ENTRIES = r"onProc|onRevel|onForesight|onFocusExtra|onFocus"
CALL = re.compile(r"(?:\bpcall\s*\(\s*ataxiaWades\.(" + ENTRIES + r")\b\s*(?:,\s*)?"
                  r"|\bataxiaWades\.(" + ENTRIES + r")\s*\(\s*)([^)]*)\)")
STRING = re.compile(r'''(["'])(.*?)\1''', re.S)


def read_registry(root=ROOT):
    text = strip_comments((root / RECORDER).read_text(encoding="utf-8"))
    match = re.search(r"R\.BOON_LINES\s*=\s*\{(.*?)\n\}", text, re.S)
    if not match:
        raise ValueError("020 has no R.BOON_LINES table")
    row = re.compile(r'\["([^"]+)"\]\s*=\s*\{\s*trigger\s*=\s*"([^"]+)",\s*kind\s*=\s*"([^"]+)"\s*\},?')
    body = match.group(1)
    rows = row.findall(body)
    if row.sub("", body).strip() or len({b for b, _, _ in rows}) != len(rows) or not rows:
        raise ValueError("BOON_LINES has an unreadable or duplicate row")
    table = {b: {"trigger": path, "kind": kind} for b, path, kind in rows}
    match = re.search(r"R\.PROC_UNCAPTURED\s*=\s*\{(.*?)\}", text, re.S)
    if not match:
        raise ValueError("020 has no PROC_UNCAPTURED table")
    uncaptured = dict(re.findall(r'\["([^"]+)"\]\s*=\s*"([^"]+)"', match.group(1)))
    return table, uncaptured


def trigger_id(path):
    return path.parent.name + "/" + path.name.split("_", 1)[0]


def raw_lines(root):
    """Keep physical rows, removing only the client's clock and ANSI colour codes."""
    for path in sorted((root / "kb/raw").rglob("*")):
        if path.is_file() and path.suffix in (".txt", ".log"):
            for row in path.read_text(encoding="utf-8", errors="replace").splitlines():
                row = re.sub(r"\x1b\[[0-9;]*m", "", row)
                yield re.sub(r"^\d{2}:\d{2}:\d{2}(?:\.\d+)?\s+", "", row)


def matches(pattern, typ, line):
    if typ == "3":
        return line == pattern
    if typ == "2":
        return line.startswith(pattern)
    if typ == "0":
        return pattern in line
    if typ == "1":
        return re.search(pattern, line) is not None
    raise ValueError("unsupported pattern type " + typ)


def check(root=ROOT):
    errors, evidence = [], {}
    try:
        table, uncaptured = read_registry(root)
    except (OSError, ValueError) as error:
        return [str(error)], {}, evidence
    paths = sorted((root / "src_new/triggers").rglob("*.lua"))
    by_id = {}
    for path in paths:
        by_id.setdefault(trigger_id(path), []).append(path)
    for boon, row in table.items():
        if row["kind"] not in KINDS:
            errors.append(boon + ": unknown kind " + row["kind"])
        if boon in uncaptured and uncaptured[boon] != row["trigger"]:
            errors.append(boon + ": uncaptured trigger disagrees with BOON_LINES")
    corpus = sorted(set(raw_lines(root)))
    for boon, row in list(table.items()) + [(b, {"trigger": t}) for b, t in uncaptured.items() if b not in table]:
        found = by_id.get(row["trigger"], [])
        if len(found) != 1:
            errors.append(boon + ": expected one trigger file for " + row["trigger"])
            continue
        text = found[0].read_text(encoding="utf-8")
        if re.search(r"isActive:\s*'?no\b", text.split("]]--")[0]):
            errors.append(boon + ": registered trigger is inactive: " + row["trigger"])
        if boon in uncaptured:
            continue
        pats = list(patterns(text))
        if not pats:
            errors.append(boon + ": trigger has no patterns")
        for pattern, typ in pats:
            try:
                captured = next((line for line in corpus if matches(pattern, typ, line)), None)
            except (re.error, ValueError) as error:
                errors.append(boon + ": invalid pattern: " + str(error))
                continue
            key = row["trigger"] + ": " + pattern
            if captured is None:
                errors.append(boon + ": no kb/raw capture for " + key)
            else:
                evidence[key] = captured
    owners = set()
    for path in paths:
        code = strip_comments(path.read_text(encoding="utf-8"))
        for call in CALL.finditer(code):
            entry, args = call.group(1) or call.group(2), call.group(3).strip()
            label = "%s:%d" % (path.relative_to(root).as_posix(), code.count("\n", 0, call.start()) + 1)
            arg = STRING.fullmatch(args)
            if args and not arg:
                errors.append(label + ": boon argument must be a literal name")
                continue
            # Legacy specialised entries have no argument. Their registry row owns
            # the trigger. onFocus is the shared denominator of the focus kind.
            candidates = ([arg.group(2)] if arg else
                          [b for b, row in table.items() if row["trigger"] == trigger_id(path)])
            if not args and entry == "onFocus":
                candidates = [b for b, row in table.items() if row["kind"] == "focus"]
            if not args and entry == "onProc":
                candidates = []
            if not candidates:
                errors.append(label + ": " + entry + " has no boon in BOON_LINES")
            for boon in candidates:
                if boon not in table:
                    errors.append(label + ": " + boon + " is not in BOON_LINES")
                    continue
                row = table[boon]
                allowed = {"onProc": {"proc", "kill", "cure", "ripple"}, "onRevel": {"kill"},
                           "onForesight": {"dodge"}, "onFocus": {"focus"}, "onFocusExtra": {"focus"}}
                if row["kind"] not in allowed[entry]:
                    errors.append(label + ": wrong entry kind for " + boon)
                if entry != "onFocus" and row["trigger"] != trigger_id(path):
                    errors.append(label + ": " + boon + " is counted by an unregistered trigger")
                if entry != "onFocus" and row["kind"] in allowed[entry] and row["trigger"] == trigger_id(path):
                    owners.add(boon)
    for boon in table.keys() - owners:
        errors.append(boon + ": registry trigger does not call its counter")
    return errors, uncaptured, evidence


def main():
    errors, uncaptured, evidence = check()
    for boon, trigger in sorted(uncaptured.items()):
        print("UNCAPTURED: %s (%s), not counted" % (boon, trigger))
    for error in errors:
        print("FAIL: " + error)
    if not errors:
        print("PASS: boon callers, registry and raw captures agree (%d patterns)" % len(evidence))
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
