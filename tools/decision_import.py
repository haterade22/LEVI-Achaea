"""File the in-game decision logs into kb/raw/logs/decisions/ and summarise them.

The decision log (`why`, misc_scripts/034_Decision_Log.lua) writes one file per session to
<mudlet profile>/decisions/<date>_<time>_<Class>.log (and _part2.log, _part3.log when a file passes
its size cap). The row kinds are in the header comment of 034 and in each file's second header row:

    # LEVI decision log | version 4.7.540 | started 2026-11-28 14:02:00 | class Magi [| part 2]
    14:02:11.204 D 412 basher | pick hellfumes: <why> | skip erode: <why>; quake: <why> | sent <text> | facts hp=62 ...
    14:02:20.410 R 412 x14 9.2s          (record 412 repeated: x14 rounds in all, 9.2 s from first to last)
    14:02:21.000 E (MNEM): [swarm] hit and run       (one line that we echoed in the main window; "|" may be in it)
    14:02:30.000 e x3 4.1s                           (the last E row repeated: x3 in all, 4.1 s from first to last)
    14:03:00.000 # reloaded, version 4.7.540

    python tools/decision_import.py                    # copy new logs, print a summary of each
    python tools/decision_import.py --dry-run          # summary only, copy nothing
    python tools/decision_import.py some.log           # file and summarise these logs only
    python tools/decision_import.py --fight F.log      # decision rows and fight-log rows in time order
                                                       #   (copies nothing; decision rows are never put in a fight log)

Logs are copied, never moved or edited: the Mudlet folder keeps its copy, and a log already filed with
the same content is skipped.
"""
import argparse
import collections
import glob
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEST = os.path.join(ROOT, "kb", "raw", "logs", "decisions")
PROFILES = os.path.join(os.path.expanduser("~"), ".config", "mudlet", "profiles")
ROW = re.compile(r"^(\d\d):(\d\d):(\d\d)\.(\d\d\d) (\S+) ?(.*)$")
HEADER = re.compile(r"^# LEVI decision log \| version (\S+) \| started (\S+ \S+) \| class (.+?)(?: \| part (\d+))?$")
REPEAT = re.compile(r"^(\d+) x(\d+) ([\d.]+)s$")
ECHO_REPEAT = re.compile(r"^x(\d+) ([\d.]+)s$")
SILENT = "nothing was sent and no reason was given"
STOPPED = "the round stopped before it finished"
LABELS = ("pick", "hold", "skip", "sent", "dropped", "facts")
DAY = 86400.0


def find_logs(profiles):
    return sorted(glob.glob(os.path.join(profiles, "*", "decisions", "*.log")))


def seconds(h, mi, s, ms):
    return int(h) * 3600 + int(mi) * 60 + int(s) + int(ms) / 1000


def mask(text):
    """A reason with its digits masked, so "12 s left" and "3 s left" are one reason."""
    return re.sub(r"\d+(?:\.\d+)?", "#", text)


def parse_d(text):
    """The text of a D row after the kind: "<id> <sys> | pick a: why | skip x: y; z: w | ..." -> a dict."""
    fields = text.split(" | ")
    head = fields[0].split(" ", 1)
    rec = {"id": head[0], "sys": head[1] if len(head) > 1 else "?", "pick": None, "pickWhy": "", "hold": None,
           "skips": [], "sent": None, "dropped": None, "facts": ""}
    for field in fields[1:]:
        label, _, rest = field.partition(" ")
        if label not in LABELS:
            continue
        if label == "pick":
            name, _, why = rest.partition(": ")
            rec["pick"], rec["pickWhy"] = name, why
        elif label == "skip":
            for item in rest.split("; "):
                name, _, why = item.partition(": ")
                if name:
                    rec["skips"].append((name, why))
        else:
            rec[label] = rest
    return rec


def parse(path):
    """One log file -> {"header": dict or None, "records": [...], "repeats": [...], "notes": [...]}."""
    out = {"header": None, "records": [], "repeats": [], "notes": [], "rows": 0, "echoes": [], "echo_repeats": [], "seq": [], "pre": 0, "malformed": 0}
    with open(path, encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            line = raw.rstrip("\n")
            if line.startswith("# LEVI decision log"):
                m = HEADER.match(line)
                if m:
                    if out["header"] is None:
                        out["pre"] = len(out["seq"])     # rows before the header: 034 writes the old day's rows there (a new day, a new class)
                    out["header"] = {"version": m.group(1), "started": m.group(2), "class": m.group(3),
                                     "part": int(m.group(4) or 1)}
                continue
            if line.startswith("# "):
                out["notes"].append(line[2:])
                continue
            m = ROW.match(line)
            if not m:
                continue
            h, mi, s, ms, kind, text = m.groups()
            t = seconds(h, mi, s, ms)
            stamp = f"{h}:{mi}:{s}.{ms}"
            out["rows"] += 1
            if kind == "D":
                rec = parse_d(text)
                rec["t"], rec["stamp"], rec["text"] = t, stamp, text
                out["records"].append(rec)
                out["seq"].append(("D", rec))
            elif kind == "R":
                r = REPEAT.match(text)
                if r:
                    rep = {"t": t, "id": r.group(1), "n": int(r.group(2)), "dur": float(r.group(3))}
                    out["repeats"].append(rep)
                    out["seq"].append(("R", rep))
                else:
                    out["malformed"] += 1
            elif kind == "E":
                echo = {"t": t, "stamp": stamp, "text": text, "n": 1, "dur": 0.0}
                out["echoes"].append(echo)
                out["seq"].append(("E", echo))
            elif kind == "e":
                r = ECHO_REPEAT.match(text)
                if r:
                    rep = {"t": t, "n": int(r.group(1)), "dur": float(r.group(2))}
                    out["echo_repeats"].append(rep)
                    out["seq"].append(("e", rep))
                else:
                    out["malformed"] += 1
            elif kind == "#":
                out["notes"].append(text)
    return out


def session_of(path):
    """The part files of one session share a base: <base>.log, <base>_part2.log."""
    return re.sub(r"_part\d+\.log$", ".log", os.path.basename(path))


def summarise(paths):
    """Per system: records, picks, holds, skips by reason, silent holds, repeat runs."""
    systems = collections.OrderedDict()
    notes = []
    owner = {}  # record id -> system, over the whole session: an R row can open a part file
    for path in paths:
        data = parse(path)
        notes.extend(data["notes"])
        for rec in data["records"]:
            s = systems.setdefault(rec["sys"], {"records": 0, "picks": collections.Counter(),
                                                "holds": collections.Counter(), "skips": collections.Counter(),
                                                "silent": 0, "stopped": 0, "dropped": 0, "sent": 0,
                                                "repeat_rows": 0, "repeat_rounds": 0, "ids": set()})
            s["records"] += 1
            s["ids"].add(rec["id"])
            if rec["pick"]:
                s["picks"][rec["pick"]] += 1
            if rec["hold"]:
                if SILENT in rec["hold"]:
                    s["silent"] += 1
                elif STOPPED in rec["hold"]:
                    s["stopped"] += 1
                s["holds"][mask(rec["hold"])] += 1
            if rec["sent"]:
                s["sent"] += 1
            if rec["dropped"]:
                s["dropped"] += 1
            for name, why in rec["skips"]:
                s["skips"][f"{name}: {mask(why)}"] += 1
        for rec in data["records"]:
            owner[rec["id"]] = rec["sys"]
        for rep in data["repeats"]:
            sysname = owner.get(rep["id"])
            if sysname is None:
                continue  # no D row of that id in these files
            systems[sysname]["repeat_rows"] += 1
            systems[sysname]["repeat_rounds"] += rep["n"] - 1
    return systems, notes


def echo_summary(paths):
    """The E rows of a session: {"lines": E rows, "rounds": lines counting each e run in full, "top": Counter of masked texts}.
    An e row belongs to the E row before it (in file order, also across the part files of a session)."""
    out = {"lines": 0, "rounds": 0, "top": collections.Counter()}
    last = None
    for path in paths:
        for kind, row in parse(path)["seq"]:
            if kind == "E":
                last = row
                out["lines"] += 1
                out["rounds"] += 1
                out["top"][mask(row["text"])] += 1
            elif kind == "e" and last is not None:
                out["rounds"] += row["n"] - 1
                out["top"][mask(last["text"])] += row["n"] - 1
    return out


def report(path_group):
    first = parse(path_group[0])
    h = first["header"] or {}
    names = ", ".join(os.path.basename(p) for p in path_group)
    print(f"\n{session_of(path_group[0])}  ({len(path_group)} file(s): {names})")
    print(f"  version {h.get('version', '?')} | started {h.get('started', '?')} | class {h.get('class', '?')}")
    systems, notes = summarise(path_group)
    if not systems:
        print("  no records")
    for sysname, s in systems.items():
        print(f"  {sysname}: {s['records']} records, {s['repeat_rounds']} repeated rounds in {s['repeat_rows']} repeat runs")
        if s["picks"]:
            print("    picks: " + ", ".join(f"{k} x{n}" for k, n in s["picks"].most_common(12)))
        if s["holds"]:
            print("    holds: " + "; ".join(f"{k} x{n}" for k, n in s["holds"].most_common(8)))
        if s["skips"]:
            print("    skips by reason: " + "; ".join(f"{k} x{n}" for k, n in s["skips"].most_common(8)))
        print(f"    \"{SILENT}\": {s['silent']}; round stopped early: {s['stopped']}; "
              f"dropped by a filter: {s['dropped']}; sent: {s['sent']}")
    echoes = echo_summary(path_group)
    if echoes["lines"]:
        print(f"  echoes: {echoes['lines']} lines, {echoes['rounds']} with repeats counted; most often: "
              + "; ".join(f"{k} x{n}" for k, n in echoes["top"].most_common(5)))
    cut = [n for n in notes if "dropped" in n or "cap" in n or "reloaded" in n]
    for n in cut[:5]:
        print(f"  note: {n}")


def group_sessions(logs):
    groups = collections.OrderedDict()
    for p in sorted(logs):
        key = os.path.join(os.path.dirname(p), session_of(p))
        groups.setdefault(key, []).append(p)
    return list(groups.values())


def fight_day(path):
    m = re.match(r"(\d{4}-\d\d-\d\d)", os.path.basename(path))
    return m.group(1) if m else None


def merged(fight, decision_logs, bad=None):
    """(fight rows, decision rows) of the fight's time span, in time order: a list of (t, tag, row).
    A repeat row (R, e) is shown only when the row it repeats is shown too: a run whose first row is outside the span
    is a count of rows that are not on the screen. A repeat row that does not read as one is malformed: it is not a
    row, and `bad` (a list) gets its text, so the caller can count it."""
    rows = []
    first = last = None
    with open(fight, encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            line = raw.rstrip("\n")
            m = ROW.match(line)
            if not m:
                continue
            h, mi, s, ms = m.groups()[:4]
            t = seconds(h, mi, s, ms)
            if first is None:
                first = t
            if t < first - DAY / 2:
                t += DAY
            last = t
            rows.append((t, "fight", line))
    if first is None:
        return []
    day = fight_day(fight)
    shown_ids = set()
    for path in decision_logs:
        if day and fight_day(path) not in (None, day):
            continue
        echo_shown = False
        with open(path, encoding="utf-8", errors="replace") as fh:
            for raw in fh:
                line = raw.rstrip("\n")
                m = ROW.match(line)
                if not m:
                    continue
                h, mi, s, ms, kind, text = m.groups()
                t = seconds(h, mi, s, ms)
                if t < first - DAY / 2:
                    t += DAY
                inside = first <= t <= last
                if kind == "E":
                    echo_shown = inside
                if kind == "D" and inside:
                    shown_ids.add(text.split(" ", 1)[0])
                if kind in ("R", "e"):
                    r = (REPEAT if kind == "R" else ECHO_REPEAT).match(text)
                    if not r:
                        if inside and bad is not None:
                            bad.append(line)
                        continue
                    if not (r.group(1) in shown_ids if kind == "R" else echo_shown):
                        continue
                if inside:
                    rows.append((t, "why", line))
    rows.sort(key=lambda r: (r[0], 0 if r[1] == "fight" else 1))
    return rows


def same_file(a, b):
    if not os.path.exists(b) or os.path.getsize(a) != os.path.getsize(b):
        return False
    with open(a, "rb") as fa, open(b, "rb") as fb:
        return fa.read() == fb.read()


def main(argv=None):
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("logs", nargs="*", help="log files (default: every <profile>/decisions/*.log)")
    ap.add_argument("--profiles", default=PROFILES, help="Mudlet profiles folder")
    ap.add_argument("--dest", default=DEST, help="where the logs are filed (default kb/raw/logs/decisions)")
    ap.add_argument("--dry-run", action="store_true", help="summarise only, copy nothing")
    ap.add_argument("--fight", help="a fight log: print its rows and the decision rows of its time span, merged")
    args = ap.parse_args(argv)

    logs = args.logs or find_logs(args.profiles)
    if not logs:
        sys.exit(f"No decision logs under {args.profiles}. In Mudlet: `why` shows the log; `why file on` turns the file on.")
    if args.fight:
        bad = []
        rows = merged(args.fight, logs, bad)
        if not rows:
            sys.exit(f"No rows in {args.fight}.")
        n = sum(1 for r in rows if r[1] == "why")
        print(f"{os.path.basename(args.fight)}: {len(rows) - n} fight row(s), {n} decision row(s)"
              + (f", {len(bad)} malformed repeat row(s) not shown" if bad else ""))
        for _, tag, line in rows:
            print(("[why]   " if tag == "why" else "[fight] ") + line)
        return 0
    copied = skipped = 0
    for group in group_sessions(logs):
        for src in group:
            dst = os.path.join(args.dest, os.path.basename(src))
            if os.path.abspath(src) == os.path.abspath(dst) or same_file(src, dst):
                skipped += 1
            elif not args.dry_run:
                os.makedirs(args.dest, exist_ok=True)
                shutil.copyfile(src, dst)
                copied += 1
        report(group)
    verb = "would copy" if args.dry_run else "copied"
    print(f"\n{len(logs)} log(s): {verb} {len(logs) - skipped if args.dry_run else copied}, "
          f"{skipped} already filed. Folder: {os.path.relpath(args.dest, ROOT) if args.dest == DEST else args.dest}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
