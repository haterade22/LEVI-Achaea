"""Build the local wade database from what the client recorded.

Sources, all in the Mudlet profile (read, copied to the data folder, never changed):

    wades/*.jsonl            the wade log (mnemosyne/020_Wade_Log.lua), one file per client session
    mnemosyne_history.lua    the run history (mnemosyne/007_History.lua): boons offered and claimed per
                             ripple. No class, no death, no time. Since Season 3 it holds only the runs that
                             are not archived yet (normally the current run), plus `runSeasons` {run = season}
    mnemosyne_archive_s<N>.jsonl  the closed runs of season N, append-only: a header line
                             {"block":"run","rows":K,"run":R,"season":N,"at":T} and K row lines
                             {"kind":"offer"|"claim"|"affix", ...}. A block counts only when all K rows follow it;
                             a line that is not JSON is skipped and its block is then incomplete; of several
                             complete blocks of one run, the one with the most rows wins (the first on a tie)
    decisions/*.log          the decision log (misc_scripts/034, `why`): what each system chose and why (D rows, R repeats) and
                             every line that we echoed (E rows, e repeats). Each row is joined to the wade that holds its time
                             (to its last row + TAIL s) and to the ripple with the latest start <= t: tables decisions, skips, echoes.
                             Rows outside every wade are dropped. Without decision files these tables are empty.
    Database_expdb.db        area visits with class, stats, kills, gold and time. The tower has no area name

Result: <repo>/../.wades/wades.db (beside the worktrees and outside git, like .classleads). It is
REBUILT from the sources on every run, so a better rule here corrects old wades too. The sources are
copied to .wades/ first: a copy there is replaced only by a source that holds at least as much.
The one exception is mnemosyne_history.lua: it SHRINKS when the client archives, so it is copied whenever
the source is newer. The rows of a run that has a complete archive block come from the archive only.
THE SEASON of a wade is the season of its run (archive block, else runSeasons, else 2). `wades.season`.

    python tools/wade_db.py                    # copy the sources, rebuild, print the counts
    python tools/wade_db.py sql "select ..."   # ask the database
    python tools/wade_db.py migrate            # add Revel fields to an old DB without rebuilding its rows
    python tools/wade_db.py --profile DIR --out DIR [--offline]

ONE CLIMB CAN BE SEVERAL PIECES. A pause, a restart of the client and a missed start line each begin a
new piece. The ripple number is the game's own, and a fresh wade starts at ripple 1. So a piece that starts
above ripple 1, at or past the last ripple of the open climb, continues it (`continues`).

THE CLASS OF AN OLD WADE is inferred: some boons are offered to one class only. The tracker's public list
(/boons/export, the server the client already reports to) says which classes saw each boon. No token and
nothing of ours is sent. `wades.class_src` says `log` (recorded) or `boons` (inferred).
"""
import argparse
import bisect
import collections
import glob
import json
import os
import re
import shutil
import sqlite3
import sys
import time
import urllib.request

import decision_import as di
from decision_import import mask
from wade_stats import LINE_COUNTED

# The line before a hit that nobody claims, when it is our own text: the prompt, an echo ("(MNEM): ", "[RIFT]: ", "(((( EQUILIBRIUM", "- ( def")
# or the time of our last action. It names no cause.
OURS = re.compile(r"~(#:#:#:# |\((LEVI|MNEM|mapper)\)|\[|\(\(|- \(|Equilibrium used|Balance used)")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(os.path.dirname(ROOT), ".wades")
PROFILES = os.path.join(os.path.expanduser("~"), ".config", "mudlet", "profiles")
EXPORT_URL = "http://104.128.56.238:8000/boons/export"
BACKSLASH = chr(92)

SCHEMA = """
create table wades(id integer primary key, source text, class text, class_src text, race text, started real,
  ended real, first_ripple int, last_ripple int, end_reason text, threads int, deaths int, pieces int,
  level real, maxhp int, str int, dex int, con int, int_ int, gold int, xp real, coin text, version text, runs text,
  last_end text, season int, band_arm int, band_how text);    -- what became of last_ripple: lost, beaten, or null (we left in it, or we do not know)
-- band_arm: the boon bands trial (014): 1 = the advisor ranked by kind bands in this wade, 0 = by today's score, null = no `band` row
-- (a client before the trial, or no screen judged); band_how: trial (the wade's drawn arm) or setting (ataxia.settings.mnemBandRank).
create table ripples(wade int, ripple int, started real, sec real, done int, partial int, waves int, spawn text,
  boss text, kills int, din int, dout int, combat real, minhp int, deaths int, lives int, dlevel int, dspeed int,
  auto int, hidden int, dodge int, focus int, focusx int, revel_lines int, revel_cured int, revel_none int,
  primary key(wade, ripple));   -- hidden: venoms with no name; null = afflictions were not counted yet
-- dodge: attacks against us that Oracle stopped (020 `dodge`); null = the client of that ripple did not count them
-- focus, focusx: our FOCUS cures, and the extra cures of Sohtanate's Suffering (020 `focus`, `focusx`); null = not counted then
-- offers.ripple: the ripple that was beaten before the screen (1 also for the screen at the start of a wade).
-- boons.ripple: the first ripple faced with the boon.
create table offers(wade int, ripple int, screen int, boon text, taken int);
create table boons(wade int, ripple int, boon text, how text);
-- band_screens: one row a boon screen that the advisor judged (020 `band`): the arm, and the RECOMMEND of the kind bands and of
-- today's sort (null: no clean pick). The pick is offers.taken of the same wade and screen.
create table band_screens(wade int, ripple int, screen int, arm int, band_top text, today_top text, how text);
create table affixes(wade int, ripple int, affix text);
create table kills(wade int, ripple int, mob text, n int);
create table hits(wade int, ripple int, mob text, kind text, n int, total int, biggest int);
create table tactics(wade int, ripple int, what text, refused int, n int);
create table deaths(wade int, ripple int, t real, killer text, boss text, lives int, sec real, auto int, room text,
  denizens text, afflictions text, detail text);
-- what: parry (we parried it), aim (a hit with limb damage), broke, through (aim or broke on the limb that we parried)
create table limbs(wade int, ripple int, what text, limb text, n int);
-- landed: we got it (sec: how long we had it). stopped: an immunity stopped it.
create table affs(wade int, ripple int, aff text, landed int, stopped int, sec real);
-- Revel in Slaughter: paired removes per affliction. ripples.revel_* are null for old or mixed-coverage ripples.
-- revel_none means no paired remove, not proof that no affliction was cured.
create table revel(wade int, ripple int, aff text, n int, primary key(wade, ripple, aff));
create table library(boon text primary key, rarity text, category text, description text, changed_season int, new_season int);
create table visits(t real, class text, str int, dex int, con int, int_ int, kills int, sec real, xp real, gold int);
create table meta(key text primary key, value text);
-- The decision log (misc_scripts/034), joined to the wade that holds its time and to the ripple with the latest start <= t.
-- decisions: one row per D record. kind: pick | hold | none. what: the name before the first ": " of the pick or hold; why: the rest.
-- n: rounds in all (1 + the repeats of its R row: "x14" is 14); sec: the span of that R row (0 without one).
-- sent: what the round sent, digits masked, at most SENT_CUT characters (the commands that name an ability).
create table decisions(wade int, ripple int, t real, sys text, kind text, what text, why text, n int, sec real, sent text);
-- skips: the skip fields, summed per wade, ripple, system and name; why has its digits masked ("on its # s cooldown: # s left").
create table skips(wade int, ripple int, sys text, name text, why text, n int);
-- echoes: one row per E row (a line that we echoed in the main window); n and sec from its e run.
create table echoes(wade int, ripple int, t real, text text, n int, sec real);
-- OUR HITS (020, `out` on a rip row; the wades of a client from 2026-12-04 on). One row per wade and ripple. An attack is the damage rows
-- and a crit line up to a cost line ("Equilibrium used: 1.56s."). atk: attacks; eq, bal: the attacks that a cost line of equilibrium /
-- balance ended; dmg: their damage; crit: attacks with a crit line; cdmg, pdmg: the damage of those and of the others; t2 .. t64: crit
-- attacks by their highest tier; passive: damage that the prompt closed with no cost line; pcrit: crit lines in passive blocks; fight:
-- fight seconds (bashStats.combatTime); types, ptypes: JSON {type: damage} of the attacks / the passive blocks; lines: JSON {tier: the
-- first crit line of that tier in a client session, as the game wrote it}; procs: JSON {boon: attacks in which its proc line came}
-- (020 R.PROC_LINES; once an attack); nb: attacks made while the basher was off.
create table offence(wade int, ripple int, atk int, eq int, bal int, dmg int, crit int, cdmg int, pdmg int, t2 int, t4 int, t8 int,
  t16 int, t32 int, t64 int, passive int, pcrit int, fight real, types text, ptypes text, lines text, procs text, nb int,
  primary key(wade, ripple));
-- picks: per wade, ripple and pick (the basher round that sent the attack, misc_scripts/034; "other" without one): attacks, damage, crits.
create table picks(wade int, ripple int, pick text, atk int, dmg int, crit int);
"""

RESOURCE_SCHEMA = """
create table if not exists resources(wade int, ripple int, pool text, class text,
  minpct real, low int, below90 real, observed real, complete int, useful real,
  refill_kills int, deficit real, kill_samples int, kill_count int, primary key(wade, ripple, pool));
create table if not exists claim_pools(wade int, ripple int, t real, boon text, class text,
  before_t real, dt real, before_json text, after_json text, reason text);
"""
SCHEMA += RESOURCE_SCHEMA

DAY = 86400.0
TAIL = 30                    # seconds after a wade's last journal row that still belong to it (the death's last rows)
SENT_CUT = 200               # characters of a decision's `sent` kept in the database
TIERS = (2, 4, 8, 16, 32, 64)


def migrate_revel(db):
    """Add nullable counters and the affliction table in place. Old records stay unknown; safe to call again."""
    columns = {r[1] for r in db.execute("pragma table_info(ripples)")}
    for name in ("revel_lines", "revel_cured", "revel_none"):
        if name not in columns:
            db.execute("alter table ripples add column " + name + " int")
    db.execute("create table if not exists revel(wade int, ripple int, aff text, n int, primary key(wade, ripple, aff))")


def migrate_resources(db):
    """Add empty resource tables in place. Historical pools and claim changes remain unknown."""
    for statement in RESOURCE_SCHEMA.split(";"):
        if statement.strip():
            db.execute(statement)


# --------------------------------------------------------------------------- the client's table.save file
def load_table(path):
    """Parse a Mudlet table.save file: `return {{...},{...}}`, where a value {N} is the Nth table."""
    with open(path, encoding="utf-8", errors="replace") as f:
        s = f.read()
    ref, num = re.compile(r"\{(\d+)\}"), re.compile(r"-?[\d.]+(?:[eE][+-]?\d+)?")
    word, gap = re.compile(r"true|false|nil"), re.compile(r"[\s,]*")

    def value(p):
        if s[p] == "{":
            m = ref.match(s, p)
            return ("ref", int(m.group(1))), m.end()
        if s[p] == '"':
            q, buf = p + 1, []
            while s[q] != '"':
                if s[q] == BACKSLASH:
                    q += 1
                buf.append(s[q])
                q += 1
            return "".join(buf), q + 1
        m = num.match(s, p)
        if m:
            text = m.group(0)
            return (int(text) if re.fullmatch(r"-?\d+", text) else float(text)), m.end()
        m = word.match(s, p)
        return {"true": True, "false": False, "nil": None}[m.group(0)], m.end()

    tables, p = [], s.index("{") + 1
    while True:
        p = gap.match(s, p).end()
        if s[p] == "}":
            break
        p, t = p + 1, {}
        while True:
            p = gap.match(s, p).end()
            if s[p] == "}":
                p += 1
                break
            key, p = value(p + 1)
            p = gap.match(s, s.index("=", p) + 1).end()
            t[key], p = value(p)
        tables.append(t)
    for t in tables:
        for k, v in t.items():
            if isinstance(v, tuple):
                t[k] = tables[v[1] - 1]
    return tables[0]


def as_list(t):
    return [t[k] for k in sorted(k for k in (t or {}) if isinstance(k, int))]


def base_boon(name):
    return re.sub(r"^\(ECHO\)\s*", "", str(name or "")).strip()


# --------------------------------------------------------------------------- copy the sources
def copy_sources(profile, out):
    os.makedirs(os.path.join(out, "journal"), exist_ok=True)
    os.makedirs(os.path.join(out, "decisions"), exist_ok=True)
    pairs = [(p, os.path.join(out, "journal", os.path.basename(p)))
             for p in glob.glob(os.path.join(profile, "wades", "*.jsonl"))]
    pairs += [(p, os.path.join(out, "decisions", os.path.basename(p))) for p in glob.glob(os.path.join(profile, "decisions", "*.log"))]
    pairs += [(os.path.join(profile, n), os.path.join(out, n)) for n in ("mnemosyne_history.lua", "Database_expdb.db")]
    pairs += [(p, os.path.join(out, os.path.basename(p))) for p in glob.glob(os.path.join(profile, "mnemosyne_archive_s*.jsonl"))]
    for src, dst in pairs:
        if not os.path.exists(src):
            continue
        if os.path.basename(src) == "mnemosyne_history.lua":
            # it shrinks when the client archives, so the size guard would keep a stale big copy
            if not os.path.exists(dst) or os.path.getmtime(src) > os.path.getmtime(dst):
                shutil.copy2(src, dst)
            continue
        old, new = (os.path.getsize(dst) if os.path.exists(dst) else 0), os.path.getsize(src)
        if new >= old * 0.9 and (new != old or os.path.getmtime(src) > os.path.getmtime(dst)):
            shutil.copy2(src, dst)


def boon_export(out, offline):
    path = os.path.join(out, "boons_export.json")
    if not os.path.exists(path) and not offline:
        try:
            with urllib.request.urlopen(EXPORT_URL, timeout=20) as r:
                data = r.read()
            json.loads(data)
            with open(path, "wb") as f:
                f.write(data)
        except (OSError, ValueError) as e:
            print("the tracker's boon list is not available (%s): old wades get no class" % e)
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return {b["name"].lower(): b for b in json.load(f)}


# --------------------------------------------------------------------------- the archive and the seasons
DEFAULT_SEASON = 2          # runs from before Season 3 carry no season


def read_archive(paths, notes=None):
    """The closed runs in the archive files: {run: {"season", "at", "rows": [row dicts, "kind" kept]}}.
    A block counts when all its K rows follow its header. A line that is not JSON inside a block makes the block
    incomplete; after a complete block it is a cut line between blocks and spoils nothing (review of v4.7.599).
    Of several complete blocks of one run, the one with the most rows wins, the first on a tie: a block written again
    after a crash is the same, and an older state (a history restored from its backup) has fewer rows. When two
    complete blocks of a run differ, one line goes to `notes` (a list), if one is given."""
    out = {}

    def close(b):
        if not (b and not b["bad"] and len(b["rows"]) == b["k"]):
            return
        old = out.get(b["run"])
        if old is not None and old["rows"] != b["rows"] and notes is not None:
            notes.append("archive: run %d has two complete blocks that differ (%d and %d rows); the larger is used"
                         % (b["run"], len(old["rows"]), len(b["rows"])))
        if old is None or len(b["rows"]) > len(old["rows"]):
            out[b["run"]] = {"season": b["season"], "at": b["at"], "rows": b["rows"]}
    for path in sorted(paths):
        cur = None
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                if not line.strip():
                    continue
                try:
                    r = json.loads(line)
                except ValueError:
                    r = None
                if isinstance(r, dict) and r.get("block") == "run" and isinstance(r.get("rows"), int) and isinstance(r.get("run"), (int, float)):
                    close(cur)
                    cur = {"run": int(r["run"]), "season": r.get("season") or DEFAULT_SEASON, "at": r.get("at"), "k": r["rows"], "rows": [], "bad": False}
                elif cur is None:
                    continue                    # a row of no block
                elif not isinstance(r, dict) and len(cur["rows"]) >= cur["k"]:
                    close(cur)                  # a cut line after a complete block: the block counts, the line does not
                    cur = None
                elif not isinstance(r, dict) or len(cur["rows"]) >= cur["k"]:
                    cur["bad"] = True           # a line we cannot read inside a block, or more rows than the header says
                else:
                    cur["rows"].append(r)
        close(cur)
    return out


def combine_history(live, archive):
    """One `hist` (the shape history_wades takes) from the live file and the archive. A run with a complete archive block comes
    from the archive only; the live rows are used for the runs that are not archived. Adds `runSeasons`."""
    live = live or {}
    hist = {k: v for k, v in live.items() if k not in ("claims", "offers", "affixes")}
    seasons = {}
    for k, v in (live.get("runSeasons") or {}).items():
        try:
            seasons[int(k)] = int(v)
        except (TypeError, ValueError):
            pass
    lists = {"claims": [], "offers": [], "affixes": []}
    names = {"claim": "claims", "offer": "offers", "affix": "affixes"}
    for run in sorted(archive):
        seasons[run] = archive[run]["season"]
        for r in archive[run]["rows"]:
            if r.get("kind") in names:
                lists[names[r["kind"]]].append({k: v for k, v in r.items() if k != "kind"})
    for key in lists:
        for r in as_list(live.get(key)):
            run = r.get("run") or 0
            if int(run) not in archive:
                lists[key].append(r)
                seasons.setdefault(int(run), DEFAULT_SEASON)
    for key, rows in lists.items():
        hist[key] = {i: r for i, r in enumerate(rows, 1)}
    hist["runSeasons"] = seasons
    return hist


def set_seasons(wades, seasons):
    """The season of a wade: that of its first run with a known season, else 2."""
    for w in wades:
        w["season"] = next((seasons[int(r)] for r in w["runs"] if int(r) in seasons), DEFAULT_SEASON)


# --------------------------------------------------------------------------- pieces -> climbs
def continues(last, first, paused=False):
    """Does a piece that starts at ripple `first` continue the open climb, which reached `last`?"""
    if first is None or last is None:
        return False
    return first >= last and (first > 1 or paused)


def new_wade(source):
    return {"source": source, "class": None, "class_src": None, "race": None, "started": None, "ended": None,
            "first": None, "last": None, "seen": 0, "beat_t": 0, "reason": None, "threads": None, "pieces": 1, "who": {}, "who0": {},
            "stat": {}, "coin": None, "version": None, "runs": [], "ripples": {}, "offers": [], "boons": [],
            "affixes": set(), "kills": collections.Counter(), "hits": {}, "tactics": collections.Counter(), "limbs": collections.Counter(),
            "affs": {}, "out": {}, "picks": {}, "revel": collections.Counter(),
            "deaths": [], "held": None, "screen": 0, "closed": False, "season": DEFAULT_SEASON,
            "band": None, "band_how": None, "bands": {}, "claimed": 0}


def touch(w, n):
    w["first"] = n if w["first"] is None else min(w["first"], n)
    w["last"] = n if w["last"] is None else max(w["last"], n)


def infer(names, export, field):
    """The class (or race) that the one-class boons point to, or None when they do not agree."""
    score = collections.Counter()
    for n in names:
        seen = (export.get(n.lower()) or {}).get(field) or []
        if 1 <= len(seen) <= 2:
            for c in seen:
                score[c] += 1 / len(seen)
    top = score.most_common(2)
    if not top or top[0][0] is None or (len(top) > 1 and top[0][1] < 1.5 * top[1][1]):
        return None
    return str(top[0][0]).replace("_", " ").title()


def history_wades(hist, export, cut=None):
    """The climbs in mnemosyne_history.lua. `cut` = (run, ripple): the wade log has everything from there on."""
    runs = collections.defaultdict(lambda: {"claims": [], "offers": []})
    for kind in ("claims", "offers"):
        for r in as_list(hist.get(kind)):
            run, ripple = r.get("run") or 0, r.get("ripple") or 0
            if cut and (run > cut[0] or (run == cut[0] and (ripple == 0 or ripple >= cut[1]))):
                continue
            runs[run][kind].append(r)
    out, cur = [], None
    for run in sorted(runs):
        d = runs[run]
        seen = [r["ripple"] for k in d for r in d[k] if r.get("ripple")]
        if not seen:
            continue
        if cur and continues(cur["last"], min(seen)):
            cur["pieces"] += 1
        else:
            cur = new_wade("history")
            out.append(cur)
        cur["runs"].append(run)
        offers = collections.Counter((o.get("ripple") or min(seen), base_boon(o.get("name"))) for o in d["offers"])
        claims = [(c.get("ripple") or min(seen), base_boon(c.get("name")), bool(c.get("fromList"))) for c in d["claims"]]
        # The screen after ripple n has the stamp n. Its claim has n in old runs and n + 1 in newer ones (the number had
        # moved on by then). A name can be on both screens, so the run as a whole says which of the two it is.
        late = sum(offers[(n - 1, b)] > 0 for n, b, _ in claims) > sum(offers[(n, b)] > 0 for n, b, _ in claims)
        taken, starts = collections.Counter(), 0
        for n, name, listed in claims:
            at = None if listed else next((x for x in ((n - 1, n) if late else (n, n - 1)) if offers[(x, name)] > taken[(x, name)]), None)
            if at is not None:
                taken[(at, name)] += 1
            if at is None or late:
                faced = n                           # also after a reroll: that screen has the moved number itself
            elif at == 1 and not starts:
                faced, starts = 1, 1                # ripple 1 has two screens: the one at the start, and its own
            else:
                faced = at + 1
            cur["boons"].append((faced, name, "list" if listed else "claim"))
            touch(cur, faced)
        for (n, name), k in offers.items():
            touch(cur, n)
            cur["offers"] += [(n, 0, name, int(i < taken[(n, name)])) for i in range(k)]
    for w in out:
        names = {x[2] for x in w["offers"]} | {x[1] for x in w["boons"]}
        w["class"] = infer(names, export, "classes_seen")
        w["race"] = infer(names, export, "races_seen")
        w["class_src"] = "boons" if w["class"] else None
        for n in range(w["first"], w["last"] + 1):
            w["ripples"][n] = {"done": int(n < w["last"])}
    return out


def read_journal(folder):
    rows, bad = [], 0
    for path in sorted(glob.glob(os.path.join(folder, "*.jsonl"))):
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                try:
                    r = json.loads(line)
                    if isinstance(r, dict) and r.get("e"):
                        rows.append(r)
                except ValueError:
                    bad += 1          # a row cut by a crash
    rows.sort(key=lambda r: r.get("t") or 0)
    return rows, bad


def apply_row(w, r):
    e, n = r["e"], r.get("n") or w["seen"]
    w["seen"] = max(w["seen"], n)
    if r.get("n") and (e in ("rip", "death") or (e == "status" and r.get("go"))):
        touch(w, n)                   # only these rows are from a ripple that we stood in: the number moves on before GO!
    who = r.get("who") if isinstance(r.get("who"), dict) else {}
    if who:
        w["who0"] = w["who0"] or who
        w["who"] = who
        if who.get("class"):
            w["class"], w["class_src"] = who["class"], "log"
        w["race"] = who.get("race") or w["race"]
    w["started"], w["ended"] = w["started"] or r.get("t"), r.get("t")
    rip = w["ripples"].setdefault(n, {}) if n else {}
    if e == "status":
        for key in ("lives", "dlevel", "dspeed", "boss"):
            if r.get(key) is not None:
                rip[key] = r[key]
        rip["auto"] = int(bool(r.get("auto")))
        if r.get("run") and r["run"] not in w["runs"]:
            w["runs"].append(r["run"])
        for a in r.get("affixes") or []:
            w["affixes"].add((n, a))
    elif e == "offer":
        names = [base_boon(b) for b in r.get("b") or []]
        last = [o for o in w["offers"] if o[1] == w["screen"]]
        if [o[2] for o in last] == names and not any(o[3] for o in last):
            return                    # the same screen printed again
        w["screen"] += 1
        w["offers"] += [(max(1, r.get("at", n - 1)), w["screen"], b, 0) for b in names]
    elif e == "claim" and r.get("ok") and r.get("b") not in (None, "?"):
        name = base_boon(r["b"])
        # The option of the screen, also when the log has the typed text: a claim of an echo, until v4.7.595.
        name = next((o[2] for o in w["offers"] if o[1] == w["screen"] and o[2].lower() == name.lower()), name)
        for i in range(len(w["offers"]) - 1, -1, -1):
            o = w["offers"][i]
            if o[1] != w["screen"]:
                break
            if o[2] == name and not o[3] and not r.get("how"):
                w["offers"][i] = o[:3] + (1,)
                break
        w["boons"].append((r.get("at", n - 1) + 1, name, "combo" if r.get("how") else "claim"))
        w["claimed"] = w["screen"]          # a band row after this is a stale one (`mnem advise`, a summary after a fast claim)
    elif e == "claim_pools":
        w.setdefault("claim_pools", []).append(dict(r, n=n))
    elif e == "band":
        arm = int(bool(r.get("arm")))
        if w["band"] is None:
            w["band"], w["band_how"] = arm, r.get("how")       # the arm of a wade is the arm of its first judged screen
        # The first row of a screen, written before its claim: a later one (`mnem advise`, a summary after a fast claim) is stale.
        if w["screen"] > 0 and w["screen"] not in w["bands"] and w.get("claimed") != w["screen"]:
            w["bands"][w["screen"]] = (max(1, r.get("at", n - 1)), w["screen"], arm, r.get("band"), r.get("today"), r.get("how"))
    elif e == "held":
        w["held"] = (n, [(base_boon(b[0]), int(b[1] or 1)) for b in r.get("b") or []])
        have = collections.Counter(b[1] for b in w["boons"])
        for name, echoes in w["held"][1]:
            for _ in range(echoes - have[name]):
                w["boons"].append((n, name, "list"))
    elif e == "stat":
        w["stat"] = {k: r.get(k) for k in ("str", "dex", "con", "int")}
    elif e == "rip" and r.get("partial") and not (r.get("waves") or r.get("nk") or r.get("din")):
        rip["done"] = int(bool(r.get("done")))      # a reimport at a boon screen: seconds with no fight, so no ripple to count in
        w["beat_t"] = r["t"] if r.get("done") else w["beat_t"]
    elif e == "rip":
        add_resources(rip, r, w["class"])
        rip["started"] = rip.get("started") or (r["t"] - (r.get("sec") or 0))
        for key, src in (("sec", "sec"), ("kills", "nk"), ("din", "din"), ("dout", "dout"), ("combat", "cbt"),
                         ("waves", "waves"), ("deaths", "deaths")):
            rip[key] = (rip.get(key) or 0) + (r.get(src) or 0)
        if r.get("minhp") is not None:
            rip["minhp"] = min(r["minhp"], rip.get("minhp", 100))
        rip["done"] = int(bool(r.get("done")))
        w["beat_t"] = r["t"] if r.get("done") else w["beat_t"]
        for what, per in (r.get("limb") or {}).items():
            for limb, k in per.items():
                w["limbs"][(n, what, limb)] += k
        if r.get("hid") is not None:
            rip["hidden"] = rip.get("hidden", 0) + r["hid"]
        if isinstance(r.get("dodge"), int):
            rip["dodge"] = rip.get("dodge", 0) + r["dodge"]
        for k in ("focus", "focusx"):
            if isinstance(r.get(k), int):
                rip[k] = rip.get(k, 0) + r[k]
        for aff, three in (r.get("aff") or {}).items():
            w["affs"][(n, aff)] = [x + y for x, y in zip(w["affs"].get((n, aff), (0, 0, 0)), three)]
        revel = r.get("revel")
        if isinstance(revel, dict):
            for key in ("lines", "cured", "none"):
                col = "revel_" + key
                rip[col] = rip.get(col, 0) + revel.get(key, 0)
            for aff, count in (revel.get("affs") or {}).items():
                w["revel"][(n, aff)] += count
        else:
            # A resumed ripple can span versions. Its full landed-affliction total must not be compared with part of its cures.
            rip["revel_missing"] = True
        # A missing key is unrecorded, not zero. Keep that absence across every
        # non-empty piece, including an old piece with no offence row at all.
        out = r.get("out") if isinstance(r.get("out"), dict) else {}
        procs = out.get("procs") if isinstance(out.get("procs"), dict) else {}
        missing = rip.setdefault("boon_lines_missing", set())
        missing.update(set(LINE_COUNTED) - procs.keys())
        if isinstance(r.get("out"), dict):
            add_out(w, n, r["out"])
        if n in w["out"]:
            for boon in missing:
                w["out"][n]["procs"].pop(boon, None)
        rip["partial"] = int(bool(r.get("partial") or rip.get("partial")))
        rip["boss"] = r.get("boss") or rip.get("boss")
        if r.get("spawn"):
            rip["spawn"] = " / ".join(([rip["spawn"]] if rip.get("spawn") else []) + r["spawn"])
        for mob, k in (r.get("kills") or {}).items():
            w["kills"][(n, mob)] += k
        for mob, kind, k, total, big in r.get("hit") or []:
            mob = "not named" if OURS.match(mob) else mob
            h = w["hits"].setdefault((n, mob, kind), [0, 0, 0])
            h[0], h[1], h[2] = h[0] + k, h[1] + total, max(h[2], big)
        for what, k in (r.get("tac") or {}).items():
            w["tactics"][(n, what, 0)] += k
        for what, k in (r.get("refused") or {}).items():
            w["tactics"][(n, what, 1)] += k
    elif e == "death":
        w["deaths"].append(dict(r, n=n))
    elif e == "end":
        w["threads"], w["closed"] = r.get("threads"), True
        died = w["deaths"][-1]["t"] if w["deaths"] else 0
        w["reason"] = "died" if r["t"] - died < 120 and w["beat_t"] <= died else "left"    # beaten since: that cost a life only


def add_resources(rip, row, cls):
    """Merge pieces of one ripple; any missing piece or class change excludes that pool from analysis."""
    pools = row.get("pools") or {}
    merged = rip.setdefault("resources", {})
    for pool in ("mp", "wp", "ep"):
        p = pools.get(pool) or {}
        dst = merged.setdefault(pool, {"class": row.get("poolClass") or cls, "minpct": None, "low": False,
                                       "below90": 0, "observed": 0, "complete": True, "useful": 0,
                                       "refill_kills": 0, "deficit": 0, "kill_samples": 0, "kill_count": 0})
        if not p or p.get("min") is None or p.get("missing") or (row.get("poolClass") or cls) != dst["class"]:
            dst["complete"] = False
        if p.get("min") is not None:
            dst["minpct"] = min(dst["minpct"] if dst["minpct"] is not None else 100, p["min"])
        dst["low"] = dst["low"] or bool(p.get("low"))
        for key in ("below90", "observed"):
            dst[key] += p.get(key, 0)
        tireless, thirst = row.get("tireless") or {}, row.get("thirst") or {}
        dst["kill_count"] += tireless.get("kills", row.get("nk", 0))
        if pool in ("wp", "ep"):
            dst["useful"] += tireless.get(pool, 0)
            dst["refill_kills"] += tireless.get(pool + "Kills", 0)
        else:
            dst["deficit"] += thirst.get("deficit", 0)
            dst["kill_samples"] += thirst.get("kills", 0)


def add_out(w, n, o):
    """OUR HITS of one rip row into the wade (a ripple can have several rows: a reimport cuts it)."""
    num = lambda v: v if isinstance(v, (int, float)) and not isinstance(v, bool) else 0
    a = w["out"].setdefault(n, {"atk": 0, "eq": 0, "bal": 0, "crit": 0, "cdmg": 0, "pdmg": 0, "pcrit": 0, "sec": 0.0, "nb": 0,
                                "tier": collections.Counter(), "dmg": collections.Counter(), "pas": collections.Counter(), "lines": {},
                                "procs": collections.Counter()})
    for k in ("atk", "eq", "bal", "crit", "cdmg", "pdmg", "pcrit", "sec", "nb"):
        a[k] += num(o.get(k))
    for field in ("tier", "dmg", "pas", "procs"):
        for k, v in (o.get(field) if isinstance(o.get(field), dict) else {}).items():
            a[field][str(k)] += num(v)
    for k, v in (o.get("lines") if isinstance(o.get("lines"), dict) else {}).items():
        a["lines"].setdefault(str(k), str(v))
    for pick, three in (o.get("pk") if isinstance(o.get("pk"), dict) else {}).items():
        if isinstance(three, list) and len(three) == 3:
            p = w["picks"].setdefault((n, str(pick)), [0, 0, 0])
            for i in range(3):
                p[i] += num(three[i])


def journal_wades(rows):
    """The climbs in the wade log. Rows between a start line and the first ripple number wait for it; after a reimport at a boon
    screen there is no start line, and its picks wait too."""
    out, cur, start, wait, version = [], None, None, [], None
    for r in rows:
        e = r["e"]
        if e == "open":
            version, wait = r.get("ver"), wait if start else []
            continue
        if e == "start":
            start, wait = r, [r]
            continue
        n = r.get("n")
        if e == "death" and cur and cur["closed"] and not start and r["t"] - cur["ended"] < 10:
            cur["reason"] = "died"    # the client holds a death for the Wrath and Righteousness save: the end line can be first
            cur["deaths"].append(r)
            continue
        held = e == "held" and cur and not cur["closed"]           # after a stop of the recorder: the number comes with the next status
        if not n and (start or not cur or cur["closed"] or e in ("offer", "claim", "claim_pools", "band") or held):
            if start or e in ("offer", "claim", "claim_pools", "band") or held:
                wait.append(r)
            continue
        fresh = start is not None
        if n and (not cur or cur["closed"] or (fresh and not continues(cur["seen"], n, start.get("paused")))
                  or (not fresh and e == "status" and n < cur["seen"])):   # any other row can only be late
            if cur and not cur["closed"]:
                cur["closed"], cur["reason"] = True, "not seen"
            cur = new_wade("log")
            cur["coin"] = start.get("coin") if start else None
            out.append(cur)
        elif fresh:
            cur["pieces"] += 1
        for x in wait:
            at = n or cur["seen"]        # a reimport in a ripple, then a death: no status row came, so no number (2026-12-03, 13:59)
            apply_row(cur, dict({"at": at - 1}, **x, n=at))      # that screen came before ripple n
        start, wait = None, []
        cur["version"] = version or cur["version"]
        apply_row(cur, r)
    if cur and not cur["closed"]:
        cur["reason"] = "open"
    out = [w for w in out if w["first"]]              # the others left at the first screen
    for w in out:
        for n in range(w["first"], w["last"]):       # a ripple below the last one was cleared, seen or not
            w["ripples"].setdefault(n, {})["done"] = 1
        for n in [n for n in w["ripples"] if n > w["last"]]:
            del w["ripples"][n]                      # the status at the last screen had the next number
    return out


def last_end(w):
    """What became of the last ripple: "lost" (the wade ended in it), "beaten", or None: we do not know, or we left."""
    if w["reason"] in (None, "died"):
        return "lost"                # the old history has no reason: its last ripple counts as lost
    return "beaten" if (w["ripples"].get(w["last"]) or {}).get("done") else None


def join_history(old, new):
    """The wade log can start in the middle of a climb that the history holds the first part of."""
    if not (old and new and new[0]["first"] and continues(old[-1]["last"], new[0]["first"])):
        return old + new
    a, b = old[-1], new[0]
    have = collections.Counter(x[1] for x in a["boons"])
    took = {(x[0] - 1, x[1]) for x in b["boons"] if x[2] == "claim"}     # a pick in the log, from the last screen of the history
    b["boons"] = a["boons"] + [x for x in b["boons"] if x[2] != "list" or have[x[1]] <= 0 or have.subtract([x[1]])]
    b["offers"] = [o[:3] + (max(o[3], int((o[0], o[2]) in took)),) for o in a["offers"]] + b["offers"]
    for n, rip in a["ripples"].items():
        b["ripples"].setdefault(n, {"done": 1})["done"] = int(n < b["last"])
    b["first"], b["pieces"], b["runs"] = a["first"], a["pieces"] + b["pieces"], a["runs"] + b["runs"]
    return old[:-1] + new


# --------------------------------------------------------------------------- the database
def visits(path):
    """Tower visits from the experience database: the rows with no area name, 5 minutes and 10 kills or more."""
    if not os.path.exists(path):
        return []

    def num(v):
        try:
            return float(v)
        except (TypeError, ValueError):
            return None
    db = sqlite3.connect(path)
    try:
        rows = db.execute('select "when",class,str,dex,con,"int",kill,time,rawexp,gold from zones where area=\'\'').fetchall()
    except sqlite3.Error as e:
        print("the experience database cannot be read: %s" % e)
        return []
    finally:
        db.close()
    out = []
    for r in rows:
        v = [num(r[0]), r[1]] + [num(x) for x in r[2:]]
        if v[0] and (v[7] or 0) >= 300 and (v[6] or 0) >= 10:
            out.append(v)
    return out


# --------------------------------------------------------------------------- the decision log
def split_reason(field):
    """"afflicted: stun (no action is possible)" -> ("afflicted", "stun (no action is possible)")."""
    text, depth = field or "", 0
    for i, ch in enumerate(text):
        depth += (ch == "(") - (ch == ")")
        if ch == ":" and depth <= 0 and text[i + 1:i + 2] == " ":      # "no target here (manual mode: staying)" has none
            return text[:i], text[i + 2:]
    return text.rstrip(":"), ""


def read_decisions(folder):
    """Every decision file in `folder` -> {"d": [D rows], "e": [E rows]}, each with an epoch time `t`.
    The date is the day in the header ("started YYYY-MM-DD HH:MM:SS", local time, as getEpoch() is on this machine); a row
    whose time of day is more than 12 hours earlier than the row before it is on the next day. The part files of one session go on from one another.
    A row BEFORE the header is a row of the previous day (an old file: 034 wrote the old day's buffer into the new file, before its header):
    its time of day is later than the header's, so it goes on the day before the file's date. `unplaced` counts the D and E rows of a file
    with no header (no date): they are in no table.
    A D row: sys, kind, what, why, n, sec, skips [(name, why)]. An E row: text, n, sec."""
    out = {"d": [], "e": [], "unplaced": 0}
    for group in di.group_sessions(glob.glob(os.path.join(folder, "*.log"))):
        base, prev, days = None, None, 0
        by_id, last_echo = {}, None
        for path in group:
            data = di.parse(path)
            head = data["header"]
            hod = None
            if head:
                try:
                    st = time.strptime(head["started"], "%Y-%m-%d %H:%M:%S")
                except ValueError:
                    st = None
                if st:
                    hod = st.tm_hour * 3600 + st.tm_min * 60 + st.tm_sec
                if st and base is None:
                    base = st
                    prev = st.tm_hour * 3600 + st.tm_min * 60 + st.tm_sec - 120
            if base is None:
                out["unplaced"] += sum(1 for kind, _ in data["seq"] if kind in ("D", "E"))
                continue                                  # no header and no date: the rows cannot be placed
            for at, (kind, row) in enumerate(data["seq"]):
                early = at < data["pre"] and hod is not None
                if early:
                    back = 1 if row["t"] > hod else 0        # the old day's row, or a row of the new class on the same day
                elif row["t"] < prev - DAY / 2:        # a small step back is the order of the writes (an R row comes late), not a new day
                    days += 1
                if not early:
                    prev = row["t"]
                if kind in ("D", "E"):
                    whole = int(row["t"])
                    row["epoch"] = time.mktime((base.tm_year, base.tm_mon, base.tm_mday + days - (back if early else 0), whole // 3600, whole % 3600 // 60,
                                                whole % 60, 0, 0, -1)) + (row["t"] - whole)
                if kind == "D":
                    pick = (row["pick"], row["pickWhy"]) if row["pick"] else None
                    hold = split_reason(row["hold"]) if row["hold"] else None
                    what, why = pick or hold or ("", "")
                    rec = {"t": row["epoch"], "sys": row["sys"], "kind": "pick" if pick else "hold" if hold else "none",
                           "what": what, "why": why, "n": 1, "sec": 0.0, "skips": row["skips"],
                           "sent": mask(row["sent"])[:SENT_CUT] if row.get("sent") else None}
                    out["d"].append(rec)
                    by_id[row["id"]] = rec
                elif kind == "R":
                    rec = by_id.get(row["id"])
                    if rec:
                        rec["n"], rec["sec"] = row["n"], row["dur"]
                elif kind == "E":
                    last_echo = {"t": row["epoch"], "text": row["text"], "n": 1, "sec": 0.0}
                    out["e"].append(last_echo)
                elif kind == "e" and last_echo:
                    last_echo["n"], last_echo["sec"] = row["n"], row["dur"]
    return out


def join_decisions(wades, rows):
    """Rows of the decision tables: the wade that holds each time (the one with the latest start at or before it, and not more
    than TAIL seconds after its last row), and in it the ripple with the latest start at or before it (the first ripple when
    none has started). A row in no wade is dropped. Wade ids are the positions in `wades`, from 1, as write_db writes them."""
    spans = sorted((w["started"], i) for i, w in enumerate(wades, 1) if w.get("started"))
    starts = [s[0] for s in spans]

    def place(t):
        k = bisect.bisect_right(starts, t) - 1
        if k < 0:
            return None
        i = spans[k][1]
        w = wades[i - 1]
        if t > w["ended"] + TAIL:
            return None
        ripples = sorted((r["started"], n) for n, r in w["ripples"].items() if r.get("started"))
        at = bisect.bisect_right([r[0] for r in ripples], t) - 1
        return i, ripples[at][1] if at >= 0 else w["first"]
    decisions, skips, echoes = [], collections.Counter(), []
    for d in rows["d"]:
        p = place(d["t"])
        if not p:
            continue
        decisions.append(p + (d["t"], d["sys"], d["kind"], d["what"], d["why"], d["n"], d["sec"], d.get("sent")))
        for name, why in d["skips"]:
            skips[p + (d["sys"], name, mask(why))] += d["n"]
    for e in rows["e"]:
        p = place(e["t"])
        if p:
            echoes.append(p + (e["t"], e["text"], e["n"], e["sec"]))
    return decisions, [k + (n,) for k, n in sorted(skips.items())], echoes


def write_db(path, wades, library, visit_rows, meta, decision_rows=None):
    tmp = path + ".new"
    if os.path.exists(tmp):
        os.remove(tmp)
    db = sqlite3.connect(tmp)
    db.executescript(SCHEMA)
    for i, w in enumerate(wades, 1):
        a, b, s = w["who0"], w["who"], w["stat"]
        xp = b["lvl"] - a["lvl"] if a.get("lvl") and b.get("lvl") else None
        gold = b["gold"] - a["gold"] if a.get("gold") is not None and b.get("gold") is not None else None
        db.execute("insert into wades values(%s)" % ",".join("?" * 28), (
            i, w["source"], w["class"], w["class_src"], w["race"], w["started"], w["ended"], w["first"], w["last"],
            w["reason"], w["threads"], len(w["deaths"]) if w["source"] == "log" else None, w["pieces"], b.get("lvl"),
            b.get("mhp"), s.get("str"), s.get("dex"), s.get("con"), s.get("int"), gold, xp, w["coin"], w["version"],
            ",".join(str(int(x)) for x in w["runs"]), last_end(w), w.get("season", DEFAULT_SEASON), w.get("band"), w.get("band_how")))
        db.executemany("insert into band_screens values(?,?,?,?,?,?,?)", [(i,) + x for _, x in sorted(w.get("bands", {}).items())])
        for n, r in sorted(w["ripples"].items()):
            db.execute("insert into ripples values(%s)" % ",".join("?" * 26), (
                i, n, r.get("started"), r.get("sec"), r.get("done", 0), r.get("partial"), r.get("waves"), r.get("spawn"),
                r.get("boss"), r.get("kills"), r.get("din"), r.get("dout"), r.get("combat"), r.get("minhp"),
                r.get("deaths"), r.get("lives"), r.get("dlevel"), r.get("dspeed"), r.get("auto"), r.get("hidden"), r.get("dodge"), r.get("focus"), r.get("focusx"))
                + tuple(None if r.get("revel_missing") else r.get("revel_" + k) for k in ("lines", "cured", "none")))
            for pool, p in sorted(r.get("resources", {}).items()):
                # No row for wholly old coverage. A mixed row stays visible with complete=0.
                if p["minpct"] is not None:
                    db.execute("insert into resources values(?,?,?,?,?,?,?,?,?,?,?,?,?,?)", (
                        i, n, pool, p["class"], p["minpct"], int(p["low"]), p["below90"], p["observed"], int(p["complete"]),
                        p["useful"] if pool != "mp" else None, p["refill_kills"] if pool != "mp" else None,
                        p["deficit"] if pool == "mp" else None, p["kill_samples"] if pool == "mp" else None, p["kill_count"]))
        for p in w.get("claim_pools", []):
            db.execute("insert into claim_pools values(?,?,?,?,?,?,?,?,?,?)", (
                i, p["n"], p.get("claim_t"), p.get("b"), p.get("class") or w["class"], p.get("before_t"), p.get("dt"),
                json.dumps(p.get("before") or {}, sort_keys=True), json.dumps(p.get("after") or {}, sort_keys=True), p.get("reason")))
        db.executemany("insert into offers values(?,?,?,?,?)", [(i,) + o for o in w["offers"]])
        db.executemany("insert into boons values(?,?,?,?)", [(i,) + x for x in w["boons"]])
        db.executemany("insert into affixes values(?,?,?)", [(i,) + x for x in sorted(w["affixes"])])
        db.executemany("insert into kills values(?,?,?,?)", [(i,) + k + (v,) for k, v in sorted(w["kills"].items())])
        db.executemany("insert into hits values(?,?,?,?,?,?,?)", [(i,) + k + tuple(v) for k, v in sorted(w["hits"].items())])
        db.executemany("insert into tactics values(?,?,?,?,?)", [(i,) + k + (v,) for k, v in sorted(w["tactics"].items())])
        for d in w["deaths"]:
            db.execute("insert into deaths values(%s)" % ",".join("?" * 12), (
                i, d["n"], d.get("t"), d.get("killer"), d.get("boss"), d.get("lives"), d.get("sec"),
                int(bool(d.get("auto"))), d.get("room"), json.dumps(d.get("den") or {}), json.dumps(d.get("aff") or []),
                json.dumps({k: d.get(k) for k in ("hits", "hp", "tac", "shield", "nk", "log", "defs", "mp")})))
        db.executemany("insert into limbs values(?,?,?,?,?)", [(i,) + k + (v,) for k, v in sorted(w["limbs"].items())])
        db.executemany("insert into affs values(?,?,?,?,?,?)", [(i,) + k + tuple(v) for k, v in sorted(w["affs"].items())])
        db.executemany("insert into revel values(?,?,?,?)", [(i,) + k + (v,) for k, v in sorted(w.get("revel", {}).items())
                                                            if k[0] in w["ripples"] and not w["ripples"][k[0]].get("revel_missing")])
        for n, o in sorted(w.get("out", {}).items()):
            db.execute("insert into offence values(%s)" % ",".join("?" * 23), (
                i, n, o["atk"], o["eq"], o["bal"], o["cdmg"] + o["pdmg"], o["crit"], o["cdmg"], o["pdmg"])
                + tuple(o["tier"][str(t)] for t in TIERS) + (sum(o["pas"].values()), o["pcrit"], o["sec"], json.dumps(dict(o["dmg"]), sort_keys=True),
                json.dumps(dict(o["pas"]), sort_keys=True), json.dumps(o["lines"], sort_keys=True),
                json.dumps(dict(o["procs"]), sort_keys=True), o["nb"]))
        db.executemany("insert into picks values(?,?,?,?,?,?)", [(i,) + k + tuple(v) for k, v in sorted(w.get("picks", {}).items())])
    db.executemany("insert into library values(?,?,?,?,?,?)", [
        (n, r.get("rarity"), r.get("category"), r.get("description"), r.get("changedSeason"), r.get("newSeason"))
        for n, r in sorted(library.items()) if isinstance(r, dict)])
    db.executemany("insert into visits values(?,?,?,?,?,?,?,?,?,?)", visit_rows)
    if decision_rows:
        decisions, skips, echoes = join_decisions(wades, decision_rows)
        db.executemany("insert into decisions values(?,?,?,?,?,?,?,?,?,?)", decisions)
        db.executemany("insert into skips values(?,?,?,?,?,?)", skips)
        db.executemany("insert into echoes values(?,?,?,?,?,?)", echoes)
        meta = dict(meta, decision_rows=len(decision_rows["d"]), decision_joined=len(decisions), echo_rows=len(decision_rows["e"]),
                    echo_joined=len(echoes), decision_unplaced=decision_rows.get("unplaced", 0))
    db.executemany("insert into meta values(?,?)", [(k, str(v)) for k, v in sorted(meta.items())])
    db.commit()
    db.close()
    os.replace(tmp, path)


def find_profile():
    found = glob.glob(os.path.join(PROFILES, "*", "mnemosyne_history.lua")) + glob.glob(os.path.join(PROFILES, "*", "wades"))
    return os.path.dirname(max(found, key=os.path.getmtime)) if found else None


def build(profile, out=OUT, offline=False):
    """Copy, join, write. Returns (path of the database, the climbs, notes)."""
    os.makedirs(out, exist_ok=True)
    if profile:
        copy_sources(profile, out)
    rows, bad = read_journal(os.path.join(out, "journal"))
    hist_path = os.path.join(out, "mnemosyne_history.lua")
    live = load_table(hist_path) if os.path.exists(hist_path) else {}
    notes = []
    hist = combine_history(live, read_archive(glob.glob(os.path.join(out, "mnemosyne_archive_s*.jsonl")), notes))
    for line in notes:
        print(line)
    first = next((r for r in rows if r["e"] == "status" and r.get("n") and r.get("run")), None)
    old = history_wades(hist, boon_export(out, offline), (first["run"], first["n"]) if first else None)
    if old and not rows:
        old[-1]["reason"] = "open"           # the log has not started yet: nothing says that this one is over
    wades = join_history(old, journal_wades(rows))
    set_seasons(wades, hist["runSeasons"])
    path = os.path.join(out, "wades.db")
    meta = {"rows": len(rows), "bad_rows": bad, "profile": profile or "", "archive_notes": len(notes)}
    write_db(path, wades, hist.get("boonLibrary") or {}, visits(os.path.join(out, "Database_expdb.db")), meta,
             read_decisions(os.path.join(out, "decisions")))
    return path, wades, meta


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("command", nargs="?", choices=["build", "sql", "migrate"], default="build")
    ap.add_argument("query", nargs="?")
    ap.add_argument("--profile")
    ap.add_argument("--out", default=OUT)
    ap.add_argument("--offline", action="store_true", help="do not fetch the tracker's boon list")
    a = ap.parse_args(argv)
    if a.command == "migrate":
        db = sqlite3.connect("file:%s?mode=rw" % os.path.join(a.out, "wades.db").replace("\\", "/"), uri=True)
        try:
            with db:
                migrate_revel(db)
                migrate_resources(db)
        finally:
            db.close()
        print("Revel schema ready; old counters remain unknown.")
        print("Resource schema ready; old pools and claim measurements remain unknown.")
        return 0
    if a.command == "sql":
        db = sqlite3.connect("file:%s?mode=ro" % os.path.join(a.out, "wades.db").replace("\\", "/"), uri=True)
        cur = db.execute(a.query or "select name from sqlite_master where type='table'")
        print("\t".join(c[0] for c in cur.description))
        for r in cur:
            print("\t".join("" if v is None else str(v) for v in r))
        return 0
    profile = a.profile or find_profile()
    if not profile:
        print("no Mudlet profile with a wade log or a run history below " + PROFILES)
        return 2
    path, wades, meta = build(profile, a.out, a.offline)
    by = collections.Counter(w["source"] for w in wades)
    print("%s: %d wades (%d from the wade log, %d from the old history), %d log rows, %d unreadable"
          % (path, len(wades), by["log"], by["history"], meta["rows"], meta["bad_rows"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
