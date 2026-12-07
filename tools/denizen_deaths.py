"""The denizens that kill us, and why: one record per denizen that grows with each death. Local only.

Reads the wade database (tools/wade_db.py) and the death logs that the client wrote
(<profile>/wades/deaths/<stem>.txt for the tower, <profile>/wades/deaths/out_<date>_<time>.txt for a death outside it),
and keeps beside the wade database:

    denizens.db    deaths, events (every attack of a denizen in a death log: damage, afflictions given, immunity
                   that stopped one, hidden venoms, limb damage), denizens (one row and one JSON record each),
                   attacks (one row per attack text), damage (our damage taken by denizen and kind, every ripple)
    denizens.md    the report: the top killers, and for each denizen its deaths, attacks, timing, damage and counter-play

The events and deaths tables GROW: a death whose log file is gone keeps its rows, a death whose log exists is
replaced, and every aggregate is recomputed from the stored events on each run. wade_report.py calls build() after
the wade database, so the 15-minute task keeps the record current.

    python tools/denizen_deaths.py [--db PATH] [--profile DIR] [--out DIR] [--window 30] [--show NAME] [--json NAME]

An ATTACK ROW is a game row that names a known denizen and says "you" or "your". The rows after it, up to the next attack row or
our prompt, belong to it: its damage rows, the afflictions whose game line they show (kb/afflictions/afflictions.json
`afflicted_msg`), the immunity that stopped one, the venoms we could not read, and the limb row ("... has dealt 30.0% damage
to your head.", which names the denizen and says "your" but is part of the same blow, so it is NOT a second attack). A damage
row with no attack row before it in its prompt is an event with no denizen: it still counts in the death's burst. A row that
says its attack fell on our reflection is counted as `reflected`, not as an attack. Our own actions ("You point ...", "your
attack kindles ...") are not attacks. Every counter-play line is INFERRED from the rows it names; nothing here is the game's
own statement.

Our MAXIMUM HEALTH for a death is the highest prompt hp of its log (boons raise it in the tower); wades.maxhp, the base, is the
fallback only when the log has no prompt. A death outside the tower by a PLAYER (one capitalised word, no article) is kept in
the deaths table with pvp = 1 and stays out of the denizen records.
"""
import argparse
import collections
import contextlib
import glob
import json
import os
import re
import sqlite3
import statistics
import sys
import time

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
AFFLICTIONS = os.path.join(ROOT, "kb", "afflictions", "afflictions.json")

DAY = 86400.0
GAP_MAX = 15.0              # seconds: a longer gap between two attacks of one denizen is not its rhythm
NOT_DENIZENS = {"misadventure"}
LIMB_MIN = 3                # hits on one limb before the counter-play names it

ROW = re.compile(r"^(\d\d):(\d\d):(\d\d)\.(\d+) ?(.*)$")
PROMPT = re.compile(r"^\d\d:\d\d:\d\d:\d+ \[(\d+)\] \[\d+\] \|.*?\|\[ ?\[(.*?)\]\]")
DEFENCE = re.compile(r"^- \( def (\S+) \) -$")
DAMAGE = re.compile(r"^Health lost: (\d+) \((.+?)\)\.$")
SLAIN = re.compile(r"^You have been slain by (.+?)\.$")
DIED = re.compile(r"^You were afflicted with (.+) when you died\.$")
IMMUNE = re.compile(r"^Your immunity shields you from (\w+)\.")
HIDDEN = re.compile(r"^You are confused as to the effects of the venom")
OURS_ONLY = re.compile(r"^[()\s]*(EQUILIBRIUM|BALANCE)[()\s]*$")
YOU = re.compile(r"\byou(r)?\b")
LIMB = re.compile(r"dealt ([0-9.]+)% damage to your ([a-z ]+)\.")
REFLECT = re.compile(r"attack fall on your reflection")
# Rows that name a denizen and say "you" but are not its attack: our own action, its corpse, our spell's effect on it.
NOT_ATTACK = re.compile(r"^(you |as you |the corpse of )|falls out of your|before your eyes|your attack")
ARTICLE = re.compile(r"^(a|an|the) ")
PLAYER = re.compile(r"^[A-Z][a-z]+$")


def norm(name):
    return ARTICLE.sub("", (name or "").strip().lower())


def plural(n, word):
    return "%d %s%s" % (n, word, "" if n == 1 else "s")


# --------------------------------------------------------------------------- the log
def classify(text, row):
    m = PROMPT.match(text)
    if m:
        row.update(kind="prompt", hp=int(m.group(1)), affs=m.group(2).strip())
        return
    m = DEFENCE.match(text)
    if m:
        row.update(kind="defence", name=m.group(1))
    elif text.startswith(("(", "[Armour]", "[[")) or OURS_ONLY.match(text):
        row["kind"] = "ours"
    elif DAMAGE.match(text):
        m = DAMAGE.match(text)
        row.update(kind="damage", amount=int(m.group(1)), type=m.group(2))
    elif SLAIN.match(text):
        row.update(kind="slain", killer=SLAIN.match(text).group(1))
    elif DIED.match(text):
        body = DIED.match(text).group(1)
        parts = [re.sub(r"^and\s+", "", p.strip()) for p in re.split(r",", body)]
        parts = [x for p in parts for x in re.split(r"\s+and\s+", p) if x]
        row.update(kind="died", affs=parts)
    elif IMMUNE.match(text):
        row.update(kind="immune", aff=IMMUNE.match(text).group(1))
    elif HIDDEN.match(text):
        row["kind"] = "hidden"
    else:
        row["kind"] = "game"


def parse_log(lines):
    """The rows of a death log: {t, kind, text, ...}. A wrapped row (continuations start with 12 dashes) is one row,
    joined with one space."""
    raw = []
    for line in lines:
        line = line.rstrip("\r\n")
        if line.startswith("#"):
            raw.append([None, line])
            continue
        if line.startswith("------------"):
            if raw and raw[-1][0] is not None:
                raw[-1][1] = raw[-1][1].rstrip() + " " + line[12:].strip()
            continue
        m = ROW.match(line)
        if not m:
            continue
        h, mi, s, frac, text = m.groups()
        raw.append([int(h) * 3600 + int(mi) * 60 + int(s) + float("0." + frac), text])
    rows, offset, prev = [], 0.0, None
    for t, text in raw:
        if t is None:
            rows.append({"t": 0.0, "kind": "header", "text": text})
            continue
        text = text.strip()
        if not text:
            continue
        t += offset
        if prev is not None and t < prev - 12 * 3600:
            offset += DAY
            t += DAY
        prev = t
        row = {"t": t, "text": text}
        classify(text, row)
        rows.append(row)
    return rows


def outside_meta(lines):
    """The `#json {...}` row of an out_ log as a dict ({} when it is missing or unreadable)."""
    for line in lines:
        if line.startswith("#json "):
            try:
                meta = json.loads(line[6:])
                return meta if isinstance(meta, dict) else {}
            except ValueError:
                return {}
    return {}


PET_SOURCES = (  # our own pets: the same keywords that the basher ignores (ataxiaBasher_isOwnDenizen)
    ("src_new/**/002_Check_For_Any_Missing_Variables.lua", re.compile(r"ataxiaBasher\.ownDenizens\s*=\s*\{([^}]*)\}")),
    ("src_new/**/basher/001_Bashing_Functions.lua", re.compile(r"ataxiaBasher_CLASS_PETS\s*=\s*\{(.*?)\n\}", re.S)),
)


def own_pets(root=ROOT):
    """The keywords of our own pets, read from the basher code (sorted). A pet in the room is no denizen that hurts us."""
    found = set()
    for pattern, rx in PET_SOURCES:
        for path in glob.glob(os.path.join(root, pattern), recursive=True):
            with open(path, encoding="utf-8") as f:
                m = rx.search(f.read())
            if m:
                found.update(re.findall(r'"([^"]+)"', m.group(1)))
    return tuple(sorted(k.lower() for k in found))


def is_pet(name, pets):
    return any(k in name for k in pets)


def known_names(conn, pets=None):
    """Every lower-case denizen name the wade database knows, without article, and without our own pets."""
    pets = own_pets() if pets is None else pets
    names = set()
    q = conn.execute
    raw = [r[0] for r in q("select distinct mob from hits")] + [r[0] for r in q("select distinct mob from kills")]
    for r in q("select killer, boss, denizens from deaths"):
        raw += [r[0], r[1]]
        try:
            raw += list(json.loads(r[2] or "{}"))
        except ValueError:
            pass
    for n in raw:
        if not n or n.startswith("~") or n in ("?", "not named"):
            continue
        n = norm(n)
        if len(n) >= 4 and not is_pet(n, pets):
            names.add(n)
    return names


def load_aff_msgs(path=AFFLICTIONS):
    """({afflicted_msg: key}, {key: cures text}) from the game's own affliction records."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    msgs, cures = {}, {}
    for key, rec in data.items():
        if not isinstance(rec, dict):
            continue
        cures[key] = rec.get("cures") or ""
        m = (rec.get("afflicted_msg") or "").strip()
        if m and m.lower() != "none" and not rec.get("alias_of"):
            msgs.setdefault(m, key)
    return msgs, cures


def new_event(t, denizen, sig, text):
    return {"t": t, "denizen": denizen, "sig": sig, "text": text, "dmg": [], "affs": [], "stopped": [], "hidden": 0,
            "limbs": {}, "reflected": 0}


def attacks(rows, names, aff_msgs):
    """The attack events of a log (up to its last slain row). See the module text."""
    slain = [i for i, r in enumerate(rows) if r["kind"] == "slain"]
    last = slain[-1] if slain else len(rows)
    # A ripple with lives has no GO! between its deaths, so a log can hold an earlier death too: its fight belongs to that death.
    first = slain[-2] + 1 if len(slain) > 1 else 0
    rx = None
    if names:
        rx = re.compile(r"\b(" + "|".join(re.escape(n) for n in sorted(names, key=lambda n: (-len(n), n))) + r")\b")
    events, cur = [], None
    for r in rows[first:last]:
        k = r["kind"]
        if k == "prompt":
            cur = None
        elif k == "game":
            low = r["text"].lower()
            m = rx.search(low) if rx else None
            if m and YOU.search(low) and not NOT_ATTACK.search(low):
                name = m.group(1)
                sig = re.sub(r"\d+", "#", re.sub(r"\b(?:(?:a|an|the) )?" + re.escape(name) + r"\b", "<d>", low))
                limb = LIMB.search(low)
                if REFLECT.search(low):
                    e = new_event(r["t"], name, sig, r["text"])
                    e["reflected"] = 1
                    events.append(e)
                    cur = None
                elif limb and cur is not None:
                    cur["limbs"][limb.group(2)] = max(float(limb.group(1)), cur["limbs"].get(limb.group(2), 0.0))
                else:
                    cur = new_event(r["t"], name, sig, r["text"])
                    if limb:
                        cur["limbs"][limb.group(2)] = float(limb.group(1))
                    events.append(cur)
            elif cur is not None and r["text"] in aff_msgs:
                cur["affs"].append(aff_msgs[r["text"]])
        elif k == "damage":
            if cur is not None:
                cur["dmg"].append([r["amount"], r["type"]])
            else:
                e = new_event(r["t"], None, "?", "")
                e["dmg"].append([r["amount"], r["type"]])
                events.append(e)
        elif k == "immune" and cur is not None:
            cur["stopped"].append(r["aff"])
        elif k == "hidden" and cur is not None:
            cur["hidden"] += 1
    return events


def burst(points, span=5.0):
    """The largest damage sum inside any `span` seconds. points: [(t, amount)]."""
    pts = sorted(points)
    best, j, run = 0, 0, 0
    for i, (t, a) in enumerate(pts):
        run += a
        while t - pts[j][0] > span + 1e-9:
            run -= pts[j][1]
            j += 1
        best = max(best, run)
    return best


def death_from_log(rows, window=30, names=None, aff_msgs=None):
    body = [r for r in rows if r["kind"] != "header"]
    slain = [i for i, r in enumerate(rows) if r["kind"] == "slain"]
    if slain:
        T, killer, no_slain, after = rows[slain[-1]]["t"], rows[slain[-1]]["killer"], False, rows[slain[-1] + 1:]
    else:
        T, killer, no_slain, after = (body[-1]["t"] if body else 0.0), None, True, []
    died = [r for r in rows if r["kind"] == "died"]
    if names is None:
        names = {norm(killer)} if killer else set()
    events = attacks(rows, names, aff_msgs or {})
    inw = lambda t: T - window <= t <= T
    timeline = [{"dt": round(e["t"] - T, 3), "kind": "attack", "denizen": e["denizen"], "sig": e["sig"], "dmg": e["dmg"],
                 "affs": e["affs"], "stopped": e["stopped"], "hidden": e["hidden"], "limbs": e["limbs"],
                 "reflected": e["reflected"]} for e in events if inw(e["t"])]
    prompts = [r for r in body if r["kind"] == "prompt" and inw(r["t"])]
    timeline += [{"dt": round(r["t"] - T, 3), "kind": "hp", "hp": r["hp"]} for r in prompts]
    timeline.sort(key=lambda x: x["dt"])
    dmg = [(r["t"], r["amount"]) for r in body if r["kind"] == "damage" and inw(r["t"])]
    return {"T": T, "killer": killer, "no_slain": no_slain, "died_affs": died[-1]["affs"] if died else [],
            "defences": [r["name"] for r in after if r["kind"] == "defence"],
            "hp_start": prompts[0]["hp"] if prompts else None,
            "hp_max": max((r["hp"] for r in body if r["kind"] == "prompt"), default=None), "timeline": timeline,
            "did": [[round(r["t"] - T, 3), r["text"][:140]] for r in body if r["kind"] == "ours" and inw(r["t"])][:40],
            "burst5": burst(dmg), "last10": sum(a for t, a in dmg if T - 10 <= t <= T), "events": events}


# --------------------------------------------------------------------------- the database
DB = """
create table if not exists deaths(stem text primary key, t real, wade int, ripple int, room text, killer text, boss text,
  lives int, auto int, class text, maxhp int, died_affs text, defences text, hp_start int, burst5 int, last10 int,
  no_slain int, timeline text, summary text, present text, tlog real, hp_max_log int, outside int, pvp int, area text,
  defences_src text);
create table if not exists events(stem text, t real, denizen text, sig text, text text, dmg text, affs text, stopped text,
  hidden int, limbs text, reflected int);
create index if not exists events_stem on events(stem);
drop table if exists denizens;
drop table if exists attacks;
drop table if exists damage;
create table denizens(name text primary key, killed int, present int, ripples int, dmg_total int, top_type text,
  top_share real, biggest int, burst5 int, gap_median real, gap_n int, record text);
create table attacks(denizen text, sig text, example text, n int, dmg_n int, dmg_total int, dmg_max int, types text,
  affs text, stopped text, hidden int);
create table damage(denizen text, kind text, n int, total int, biggest int, ripples int);
"""
NEW_COLUMNS = {"deaths": {"tlog": "real", "hp_max_log": "int", "outside": "int", "pvp": "int", "area": "text",
                          "defences_src": "text", "present": "text"},
               "events": {"limbs": "text", "reflected": "int"}}
DEATH_COLUMNS = ("stem", "t", "wade", "ripple", "room", "killer", "boss", "lives", "auto", "class", "maxhp", "died_affs",
                 "defences", "hp_start", "burst5", "last10", "no_slain", "timeline", "summary", "present", "tlog", "hp_max_log",
                 "outside", "pvp", "area", "defences_src")


def summary_of(out, stem):
    path = os.path.join(out, "deaths", stem + ".md")
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                m = re.match(r"^\*\*(.+?)\*\*", line.strip())
                if m:   # a bold sentence; a bold upper-case heading ("**WHAT HAPPENED**") is no summary
                    return None if m.group(1).upper() == m.group(1) else m.group(1)
                if line.strip():
                    break
    except OSError:
        pass
    return None


def stem_date(stem):
    m = re.search(r"(\d{4}-\d\d-\d\d)_(\d\d)(\d\d)(\d\d)", stem)
    return "%s %s:%s:%s" % m.groups() if m else stem


def ro(path):
    return sqlite3.connect("file:%s?mode=ro" % os.path.abspath(path).replace("\\", "/"), uri=True)


def store(dest, fields, events):
    dest.execute("delete from events where stem = ?", (fields["stem"],))
    dest.execute("insert or replace into deaths(%s) values(%s)" % (",".join(DEATH_COLUMNS), ",".join("?" * len(DEATH_COLUMNS))),
                 tuple(fields.get(c) for c in DEATH_COLUMNS))
    dest.executemany("insert into events values(?,?,?,?,?,?,?,?,?,?,?)",
                     [(fields["stem"], e["t"], e["denizen"], e["sig"], e["text"], json.dumps(e["dmg"]), json.dumps(e["affs"]),
                       json.dumps(e["stopped"]), e["hidden"], json.dumps(e["limbs"]), e["reflected"]) for e in events])


def defences_of(d, record_defs):
    """(list or None, source): the log's own rows first, then the record that the client kept, else unknown."""
    if d["defences"]:
        return d["defences"], "log"
    if record_defs:
        return list(record_defs), "record"
    return None, "none"


def read_lines(path):
    with open(path, encoding="utf-8", errors="replace") as f:
        return f.read().split("\n")


def build(db_path, profile, out, window=30):
    os.makedirs(out, exist_ok=True)
    with contextlib.closing(ro(db_path)) as src, contextlib.closing(sqlite3.connect(os.path.join(out, "denizens.db"))) as dest:
        pets = own_pets()
        names = known_names(src, pets)
        msgs, cures = load_aff_msgs()
        dest.executescript(DB)
        for table, cols in NEW_COLUMNS.items():
            have = {r[1] for r in dest.execute("pragma table_info(%s)" % table)}
            for c, typ in cols.items():
                if c not in have:
                    dest.execute("alter table %s add column %s %s" % (table, c, typ))
        missing = 0
        classes = {r[0]: (r[1], r[2]) for r in src.execute("select id, class, maxhp from wades")}
        for wade, ripple, t, killer, boss, lives, auto, room, dens, _affs, detail in src.execute(
                "select wade, ripple, t, killer, boss, lives, auto, room, denizens, afflictions, detail from deaths").fetchall():
            try:
                det = json.loads(detail or "{}") or {}
            except ValueError:
                det = {}
            log = det.get("log")
            path = os.path.join(profile, "wades", log) if (profile and log) else None
            if not (path and os.path.isfile(path)):
                missing += 1
                continue
            stem = os.path.splitext(os.path.basename(log))[0]
            d = death_from_log(parse_log(read_lines(path)), window, names, msgs)
            cls, maxhp = classes.get(wade, (None, None))
            defs, src_name = defences_of(d, det.get("defs"))
            store(dest, {"stem": stem, "t": t, "wade": wade, "ripple": ripple, "room": room, "killer": killer or d["killer"],
                         "boss": boss, "lives": lives, "auto": auto, "class": cls, "maxhp": maxhp,
                         "died_affs": json.dumps(d["died_affs"]), "defences": json.dumps(defs) if defs is not None else None,
                         "hp_start": d["hp_start"], "burst5": d["burst5"], "last10": d["last10"], "no_slain": int(d["no_slain"]),
                         "timeline": json.dumps({"timeline": d["timeline"], "did": d["did"]}), "present": dens or "{}",
                         "tlog": d["T"], "hp_max_log": d["hp_max"], "outside": 0, "pvp": 0, "area": None,
                         "defences_src": src_name}, d["events"])
        # deaths outside the tower: out_<date>_<time>.txt, with a #json row of what the client knew
        outs = sorted(glob.glob(os.path.join(profile, "wades", "deaths", "out_*.txt"))) if profile else []
        for path in outs:
            lines = read_lines(path)
            meta = outside_meta(lines)
            rows = parse_log(lines)
            slain = [r for r in rows if r["kind"] == "slain"]
            killer = slain[-1]["killer"] if slain else meta.get("killer")
            pvp = bool(killer) and bool(PLAYER.match(killer))
            den = meta.get("den") or {}
            extra = set() if pvp else {n for n in [norm(killer)] + [norm(k) for k in den] if len(n) >= 4 and not is_pet(n, pets)}
            d = death_from_log(rows, window, names | extra, msgs)
            defs, src_name = defences_of(d, meta.get("defs"))
            stem = os.path.splitext(os.path.basename(path))[0]
            store(dest, {"stem": stem, "t": meta.get("t"), "room": meta.get("room"), "killer": killer, "class": meta.get("class"),
                         "maxhp": meta.get("maxhp"), "died_affs": json.dumps(d["died_affs"] or meta.get("aff") or []),
                         "defences": json.dumps(defs) if defs is not None else None, "hp_start": d["hp_start"],
                         "burst5": d["burst5"], "last10": d["last10"], "no_slain": int(d["no_slain"]),
                         "timeline": json.dumps({"timeline": d["timeline"], "did": d["did"]}), "present": json.dumps(den),
                         "tlog": d["T"], "hp_max_log": d["hp_max"], "outside": 1, "pvp": int(pvp), "area": meta.get("area"),
                         "defences_src": src_name}, d["events"])
        for (stem,) in dest.execute("select stem from deaths").fetchall():
            dest.execute("update deaths set summary = ? where stem = ?", (summary_of(out, stem), stem))
        # our damage taken by denizen and kind: every ripple, not only the deaths
        seen = collections.defaultdict(set)
        dmg = collections.defaultdict(lambda: [0, 0, 0, set()])
        for wade, ripple, mob, kind, n, total, big in src.execute("select wade, ripple, mob, kind, n, total, biggest from hits"):
            if not mob or mob.startswith("~") or mob in ("?", "not named"):
                continue
            name = norm(mob)
            a = dmg[(name, kind)]
            a[0] += n or 0
            a[1] += total or 0
            a[2] = max(a[2], big or 0)
            a[3].add((wade, ripple))
            seen[name].add((wade, ripple))
        dest.executemany("insert into damage values(?,?,?,?,?,?)",
                         [(k[0], k[1], v[0], v[1], v[2], len(v[3])) for k, v in dmg.items()])
        rec = aggregate(dest, {n: len(s) for n, s in seen.items()}, cures, pets)
        players = dest.execute("select stem, killer, area from deaths where pvp = 1 order by stem").fetchall()
        dest.commit()
        summary = {"deaths": dest.execute("select count(*) from deaths").fetchone()[0], "denizens": len(rec),
                   "attack_rows": dest.execute("select count(*) from attacks").fetchone()[0], "logs_missing": missing}
    with open(os.path.join(out, "denizens.md"), "w", encoding="utf-8", newline="\n") as f:
        f.write(report(rec, players))
    return summary


def aggregate(dest, ripples, cures, pets=()):
    """Recompute the denizens, attacks tables from the stored deaths and events. Returns {name: record}."""
    deaths = {r[0]: r for r in dest.execute(
        "select stem, ripple, room, killer, summary, maxhp, tlog, present, hp_max_log, outside, pvp, area, defences, defences_src "
        "from deaths order by stem")}
    killed, present, room_max = collections.defaultdict(list), collections.defaultdict(list), {}
    for stem, ripple, room, killer, summ, maxhp, tlog, pres, hpmax, outside, pvp, area, defs, dsrc in deaths.values():
        if pvp:
            continue
        k = norm(killer)
        if k and k not in NOT_DENIZENS:
            killed[k].append(stem)
        try:
            counts = json.loads(pres or "{}")
        except ValueError:
            counts = {}
        for n, c in counts.items():
            n = norm(n)
            present[n].append(stem)
            room_max[n] = max(room_max.get(n, 0), c)
    ev = collections.defaultdict(list)
    for stem, t, den, sig, text, dm, af, st, hid, limbs, refl in dest.execute(
            "select stem, t, denizen, sig, text, dmg, affs, stopped, hidden, limbs, reflected from events order by stem, t"):
        if den and stem in deaths and not deaths[stem][10]:
            ev[den].append((stem, t, sig, text, json.loads(dm), json.loads(af), json.loads(st), hid, json.loads(limbs or "{}"),
                            refl or 0))
    kinds = collections.defaultdict(dict)
    for den, kind, n, total, big, rip in dest.execute("select * from damage"):
        kinds[den][kind] = {"n": n, "total": total, "biggest": big, "ripples": rip}
    names = {n for n in (set(killed) | set(present) | set(ev)) - NOT_DENIZENS if not is_pet(n, pets)}
    out = {}
    for name in sorted(names):
        e_all = ev.get(name, [])
        e = [x for x in e_all if not x[9]]
        reflected = sum(x[9] for x in e_all)
        dm = kinds.get(name, {})
        total = sum(v["total"] for v in dm.values())
        for v in dm.values():
            v["share"] = round(v["total"] / total, 4) if total else 0.0
        top = max(dm, key=lambda k: dm[k]["total"]) if dm else None
        sigs = collections.OrderedDict()
        affs, stopped, hidden, limbs = collections.Counter(), collections.Counter(), 0, {}
        for stem, t, sig, text, d, a, s, h, lb, _r in e:
            row = sigs.setdefault(sig, {"sig": sig, "example": text[:200], "n": 0, "dmg_n": 0, "total": 0, "max": 0,
                                        "types": {}, "affs": collections.Counter(), "stopped": collections.Counter(), "hidden": 0,
                                        "limbs": {}, "effective": False})
            row["n"] += 1
            row["effective"] = row["effective"] or bool(d or a or s or h or lb)
            for amount, typ in d:
                row["dmg_n"] += 1
                row["total"] += amount
                row["max"] = max(row["max"], amount)
                x = row["types"].setdefault(typ, [0, 0, 0])
                x[0] += 1
                x[1] += amount
                x[2] = max(x[2], amount)
            for limb, pct in lb.items():
                for table in (row["limbs"], limbs):
                    x = table.setdefault(limb, [0, 0.0, 0.0])
                    x[0] += 1
                    x[1] = round(x[1] + pct, 1)
                    x[2] = max(x[2], pct)
            row["affs"].update(a)
            row["stopped"].update(s)
            row["hidden"] += h
            affs.update(a)
            stopped.update(s)
            hidden += h
        eff = sorted((r for r in sigs.values() if r["effective"]), key=lambda r: (-r["total"], -r["n"], r["sig"]))
        other_rows = sum(r["n"] for r in sigs.values() if not r["effective"])
        for r in eff:
            r["affs"], r["stopped"] = dict(r["affs"]), dict(r["stopped"])
        # timing: gaps between the effective attacks of this denizen inside one log
        gaps, per = [], collections.defaultdict(list)
        for stem, t, sig, text, d, a, s, h, lb, _r in e:
            if d or a or s or h or lb:
                per[stem].append(t)
        for ts in per.values():
            ts.sort()
            gaps += [b - a for a, b in zip(ts, ts[1:]) if 0 < b - a < GAP_MAX]
        # burst: its own damage in 5 s, inside the death windows; the health base is the log's highest prompt
        best, best_hp = None, None
        for stem in set(x[0] for x in e):
            tlog = deaths[stem][6]
            base = deaths[stem][8] or deaths[stem][5]
            pts = [(t, sum(y[0] for y in d)) for st, t, sig, text, d, a, s, h, lb, _r in e
                   if st == stem and tlog is not None and tlog - 30 <= t <= tlog and d]
            b = burst(pts) if pts else 0
            if b and (best is None or b > best):
                best, best_hp = b, base
        rec = {"name": name, "killed": len(killed.get(name, [])), "present": len(present.get(name, [])),
               "room_max": room_max.get(name), "ripples": ripples.get(name, 0),
               "deaths": [{"stem": s, "date": stem_date(s), "ripple": deaths[s][1], "room": deaths[s][2], "area": deaths[s][11],
                           "outside": bool(deaths[s][9]), "summary": deaths[s][4], "killed": s in killed.get(name, []),
                           "defences_n": len(json.loads(deaths[s][12])) if deaths[s][12] else None, "defences_src": deaths[s][13]}
                          for s in sorted(set(killed.get(name, [])) | set(present.get(name, [])))],
               "attacks": eff, "other_rows": other_rows, "reflected": reflected, "limbs": limbs,
               "afflictions": dict(affs), "stopped": dict(stopped), "hidden": hidden,
               "gap_median": round(statistics.median(gaps), 2) if gaps else None, "gap_n": len(gaps),
               "damage": dm, "dmg_total": total, "top_type": top, "top_share": dm[top]["share"] if top else 0.0,
               "biggest": max((v["biggest"] for v in dm.values()), default=0),
               "burst5": best, "maxhp": best_hp,
               "burst_pct": round(100.0 * best / best_hp) if best and best_hp else None}
        rec["shown"] = bool(rec["killed"] or rec["dmg_total"] or eff)
        rec["counterplay"] = counterplay(rec, cures)
        out[name] = rec
        dest.execute("insert into denizens values(?,?,?,?,?,?,?,?,?,?,?,?)",
                     (name, rec["killed"], rec["present"], rec["ripples"], total, top, rec["top_share"], rec["biggest"],
                      best, rec["gap_median"], rec["gap_n"], json.dumps(rec)))
        for r in eff:
            dest.execute("insert into attacks values(?,?,?,?,?,?,?,?,?,?,?)",
                         (name, r["sig"], r["example"], r["n"], r["dmg_n"], r["total"], r["max"], json.dumps(r["types"]),
                          json.dumps(r["affs"]), json.dumps(r["stopped"]), r["hidden"]))
    return out


def counterplay(rec, cures):
    """Plain sentences, each derived from a number of the record and ending with the rows it rests on."""
    out = []
    dm = rec.get("damage") or {}
    rows = sum(v["n"] for v in dm.values())
    top = rec.get("top_type")
    if top and dm.get(top):
        p = int(round(100 * rec["top_share"]))
        if top in ("unblockable", "raw"):
            out.append("No resistance cuts its main damage (%s, %d%%): keep health above its 5 s burst. (INFERRED from %d rows)" % (top, p, dm[top]["n"]))
        else:
            out.append("%d%% of its damage is %s: a %s resistance cuts that part. (INFERRED from %d rows)" % (p, top, top, dm[top]["n"]))
    if rec.get("burst5"):
        pct = ("%d%% of our max health" % round(100.0 * rec["burst5"] / rec["maxhp"])) if rec.get("maxhp") else "our max health unknown"
        out.append("Keep health above %d (its worst 5 s, %s). (INFERRED from %d rows)" % (rec["burst5"], pct, rows))
    for aff, n in sorted((rec.get("afflictions") or {}).items(), key=lambda x: (-x[1], x[0]))[:3]:
        out.append("It gives %s (%s): cure %s. (INFERRED from %d rows)" % (aff, plural(n, "time"), cures.get(aff) or "unknown (see kb/afflictions)", n))
    for limb, (n, total, big) in sorted((rec.get("limbs") or {}).items(), key=lambda x: (-x[1][0], x[0])):
        if n >= LIMB_MIN:
            out.append("It damages your %s (%d hits, up to %.1f%% each): watch that limb's break. (INFERRED from %d rows)" % (limb, n, big, n))
    for aff, n in sorted((rec.get("stopped") or {}).items(), key=lambda x: (-x[1], x[0])):
        out.append("Our immunity stopped %s %s: keep it. (INFERRED from %d rows)" % (aff, plural(n, "time"), n))
    if (rec.get("gap_n") or 0) >= 3:
        out.append("It attacks about every %s s (%d gaps). (INFERRED from %d rows)" % (rec["gap_median"], rec["gap_n"], rec["gap_n"]))
    for d in rec.get("deaths") or []:
        if d.get("killed") and d.get("summary"):
            out.append("Death %s: %s (INFERRED from 1 death log)" % (d["stem"], d["summary"]))
    return out


# --------------------------------------------------------------------------- the report
def ascii_(text):
    return text.encode("ascii", "replace").decode("ascii")


def death_line(d):
    if d.get("outside"):
        where = "outside the tower, %s" % (d.get("area") or "area unknown")
    else:
        where = "ripple %s, %s" % (d["ripple"], d["room"] or "room unknown")
    defs = ("defences: %d up (%s)" % (d["defences_n"], d["defences_src"])) if d.get("defences_n") is not None else "defences: unknown"
    return "- %s, %s%s; %s%s" % (d["date"], where, " (killer)" if d["killed"] else "", defs,
                                 (". " + d["summary"]) if d["summary"] else "")


def section(rec):
    L = ["## " + rec["name"], ""]
    L.append("Killed us %s; present at %s; seen on %s." % (plural(rec["killed"], "time"), plural(rec["present"], "death"),
                                                         plural(rec.get("ripples") or 0, "ripple")))
    L.append("")
    L.append("### Deaths")
    L += [death_line(d) for d in rec["deaths"] or []] or ["- none"]
    L += ["", "### Attacks (top 5 by damage, from the death logs)"]
    for a in rec["attacks"][:5]:
        types = ", ".join("%s %dx total %d max %d" % (k, v[0], v[1], v[2]) for k, v in sorted(a["types"].items(), key=lambda x: -x[1][1]))
        extra = ""
        if a["affs"]:
            extra += "; gives " + ", ".join("%s x%d" % kv for kv in sorted(a["affs"].items()))
        if a["stopped"]:
            extra += "; stopped " + ", ".join("%s x%d" % kv for kv in sorted(a["stopped"].items()))
        if a["hidden"]:
            extra += "; hidden venoms %d" % a["hidden"]
        if a.get("limbs"):
            extra += "; limbs " + ", ".join("%s %dx up to %.1f%%" % (k, v[0], v[2]) for k, v in sorted(a["limbs"].items()))
        L.append("- %dx: %s | %s%s" % (a["n"], a["example"], types or "no damage row", extra))
    if not rec["attacks"]:
        L.append("- no attack with an effect in a stored death log")
    if rec.get("other_rows"):
        L.append("- %d other rows with no damage or effect." % rec["other_rows"])
    if rec.get("reflected"):
        L.append("- A reflection took %d of its blows." % rec["reflected"])
    L += ["", "### Afflictions given"]
    L.append(", ".join("%s x%d" % kv for kv in sorted(rec["afflictions"].items(), key=lambda x: (-x[1], x[0]))) or "none seen")
    if rec["stopped"]:
        L.append("Stopped by our immunity: " + ", ".join("%s x%d" % kv for kv in sorted(rec["stopped"].items())))
    if rec["hidden"]:
        L.append("Hidden venoms: %d" % rec["hidden"])
    for limb, (n, total, big) in sorted((rec.get("limbs") or {}).items(), key=lambda x: (-x[1][0], x[0])):
        L.append("Limb damage: %s %d hits, total %.1f%%, up to %.1f%% each" % (limb, n, total, big))
    L += ["", "### Timing"]
    if rec["gap_n"]:
        L.append("Median gap between its attacks: %s s (%d gaps under %d s)." % (rec["gap_median"], rec["gap_n"], GAP_MAX))
        if (rec["room_max"] or 0) > 1:
            L.append("The room had up to %d of them, so the gap is shorter than one denizen's own rhythm." % rec["room_max"])
    else:
        L.append("No gap measured.")
    if rec["burst5"]:
        L.append("Its worst 5 s inside a death window: %d%s." % (rec["burst5"], (" (%d%% of our max health)" % rec["burst_pct"]) if rec["burst_pct"] else ""))
    L += ["", "### Damage profile (every ripple)"]
    for k, v in sorted(rec["damage"].items(), key=lambda x: -x[1]["total"]):
        L.append("- %s: %d%% (%s, total %d, biggest %d)" % (k, round(100 * v["share"]), plural(v["n"], "hit"), v["total"], v["biggest"]))
    if not rec["damage"]:
        L.append("- no damage rows")
    L += ["", "### Counter-play"]
    L += ["- " + x for x in rec["counterplay"]] or ["- nothing inferred yet"]
    return ascii_("\n".join(L) + "\n")


def report(recs, players=()):
    shown = sorted((r for r in recs.values() if r["shown"]), key=lambda r: (-r["killed"], -r["dmg_total"], r["name"]))
    L = ["# The denizens that kill us", "",
         "Local only. Built by tools/denizen_deaths.py from wades.db and the death logs.", "",
         "Generated %s: %d denizens in the table." % (time.strftime("%Y-%m-%d %H:%M"), len(shown)), "",
         "## Top killers", "",
         "| Denizen | Killed | Present | Ripples seen | Damage total | Top kind | Burst 5 s |", "|---|---|---|---|---|---|---|"]
    for r in shown:
        top = "%s %d%%" % (r["top_type"], round(100 * r["top_share"])) if r["top_type"] else "-"
        L.append("| %s | %d | %d | %d | %d | %s | %s |" % (r["name"], r["killed"], r["present"], r["ripples"], r["dmg_total"], top, r["burst5"] or "-"))
    L.append("")
    text = "\n".join(L) + "\n" + "\n".join(section(r) for r in shown)
    if players:
        text += "\n## Deaths to players\n\n" + "\n".join("- %s, %s, %s" % (stem_date(s), k, a or "area unknown") for s, k, a in players) + "\n"
    return ascii_(text)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--db")
    ap.add_argument("--profile")
    ap.add_argument("--out")
    ap.add_argument("--window", type=int, default=30)
    ap.add_argument("--show")
    ap.add_argument("--json")
    a = ap.parse_args(argv)
    import wade_db
    db = a.db or os.path.join(wade_db.OUT, "wades.db")
    out = a.out or os.path.dirname(os.path.abspath(db))
    if not os.path.isfile(db):
        print("no wades.db at %s: run tools/wade_report.py first" % db)
        return 2
    profile = a.profile or wade_db.find_profile()
    s = build(db, profile, out, a.window)
    want = a.show or a.json
    if want:
        with contextlib.closing(sqlite3.connect(os.path.join(out, "denizens.db"))) as c:
            row = c.execute("select record from denizens where name = ?", (norm(want),)).fetchone()
        if not row:
            print("no record for " + want)
            return 1
        rec = json.loads(row[0])
        print(json.dumps(rec, indent=1) if a.json else section(rec))
        return 0
    print("denizens: %d deaths, %d denizens, %d attack rows, %d logs missing" % (s["deaths"], s["denizens"], s["attack_rows"], s["logs_missing"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
