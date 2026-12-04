"""The numbers of the wade analysis (tools/wade_report.py prints them). Pure functions over wades.db.

TWO TRAPS decide how each number is made:

1. Deep wades hold more boons. "Wades with boon X went deeper" is true of almost every boon and means nothing.
   So a boon is judged per RIPPLE FACED: at the same class and the same ripple, does a wade end less often when it
   holds the boon than when it does not? (Peto's one-step rate ratio, stratified.) The ripple is exact: in a band of
   five the last ripples hold more boons and are more dangerous, and every boon looked worse than it is.
2. There are some 300 boons and 200 wades, so chance alone makes some boons look good. The spread of the true effects
   is estimated from all boons together, and each one is pulled toward "no effect" by as much as its own data is thin.
   When the spread is zero, no boon is called good or bad: that is the correct answer for small data.

The same rule ranks classes: a class played twice is pulled toward the average of all.
"""
import collections
import json
import math
import re
import sqlite3

from decision_import import mask

SURE = 0.90            # how sure a verdict must be
MIN_EXPECTED = 3.0     # wade ends that the group must have had by chance alone before it gets a verdict


def norm_cdf(z):
    return 0.5 * math.erfc(-z / math.sqrt(2))


def median(xs):
    s = sorted(xs)
    n = len(s)
    return None if not n else (s[n // 2] if n % 2 else (s[n // 2 - 1] + s[n // 2]) / 2)


def class_name(raw):
    """The experience database writes a specialisation: "Run - S&B", "Inf - DWC", "Golden Dragon"."""
    s = str(raw or "")
    if s.startswith("Run"):
        return "Runewarden"
    if s.startswith("Inf"):
        return "Infernal"
    return "Dragon" if s.endswith("Dragon") else s


def load(path):
    db = sqlite3.connect("file:%s?mode=ro" % path.replace("\\", "/"), uri=True)
    db.row_factory = sqlite3.Row
    out = {t: [dict(r) for r in db.execute("select * from " + t)] for t in (
        "wades", "ripples", "offers", "boons", "affixes", "kills", "hits", "tactics", "deaths", "limbs", "affs", "library", "visits")}
    for t in ("decisions", "skips", "echoes"):       # a database from before the decision log joined has no such table
        try:
            out[t] = [dict(r) for r in db.execute("select * from " + t)]
        except sqlite3.OperationalError:
            out[t] = []
    db.close()
    return out


def closed(w):
    return w["end_reason"] != "open"


def stood(w, r):
    """Did this wade face ripple r, and do we know how that went? A ripple that we left on purpose is no failure."""
    return w["first_ripple"] <= r <= w["last_ripple"] and (r < w["last_ripple"] or bool(w["last_end"]))


def lost(w, r):
    return r == w["last_ripple"] and w["last_end"] == "lost"


# --------------------------------------------------------------------------- classes
def class_table(wades):
    """Depth by class, corrected for the trend over time and pulled toward the mean by how little we know.

    Classes were played in blocks over months, while the system and the gear changed. The trend is the slope INSIDE
    the classes, so a class that was only played early is not blamed for the early system."""
    rows = [(i, w) for i, w in enumerate(wades) if w["class"] and closed(w)]
    groups = collections.defaultdict(list)
    for i, w in rows:
        groups[w["class"]].append((i, w["last_ripple"]))
    if not groups:
        return [], {"slope": 0.0, "mean": 0.0}
    mean = {c: (sum(x for x, _ in g) / len(g), sum(y for _, y in g) / len(g)) for c, g in groups.items()}
    sxy = sum((x - mean[c][0]) * (y - mean[c][1]) for c, g in groups.items() for x, y in g)
    sxx = sum((x - mean[c][0]) ** 2 for c, g in groups.items() for x, y in g)
    slope = sxy / sxx if sxx else 0.0
    n = len(rows)
    mid = sum(i for i, _ in rows) / n
    adj = {c: [y + slope * (mid - x) for x, y in g] for c, g in groups.items()}
    grand = sum(sum(v) for v in adj.values()) / n
    within = sum((y - sum(v) / len(v)) ** 2 for v in adj.values() for y in v) / max(1, n - len(adj))
    between = 0.0
    if len(adj) > 1:
        ss = sum(len(v) * (sum(v) / len(v) - grand) ** 2 for v in adj.values())
        n0 = (n - sum(len(v) ** 2 for v in adj.values()) / n) / (len(adj) - 1)
        between = max(0.0, (ss / (len(adj) - 1) - within) / n0) if n0 else 0.0
    out = []
    for c, g in groups.items():
        depths = [y for _, y in g]
        weight = len(g) / (len(g) + within / between) if between else 0.0
        fair = grand + weight * (sum(adj[c]) / len(g) - grand)
        sd = math.sqrt(between * (1 - weight)) if between else 0.0
        out.append({"class": c, "n": len(g), "mean": mean[c][1], "median": median(depths), "best": max(depths),
                    "early": sum(d <= 15 for d in depths) / len(g), "fair": fair, "lo": fair - 1.28 * sd,
                    "hi": fair + 1.28 * sd, "last": max(x for x, _ in g)})
    out.sort(key=lambda r: -r["fair"])
    return out, {"slope": slope, "mean": grand, "sd": math.sqrt(within)}


def economy(visits):
    """Kills and gold per hour in the tower, by class, from the experience database."""
    acc = collections.defaultdict(lambda: [0, 0.0, 0, 0])
    for v in visits:
        a = acc[class_name(v["class"])]
        a[0] += 1
        a[1] += v["sec"] or 0
        a[2] += v["kills"] or 0
        a[3] += v["gold"] or 0
    return {c: {"visits": a[0], "hours": a[1] / 3600, "kph": a[2] * 3600 / a[1], "gph": a[3] * 3600 / a[1]}
            for c, a in acc.items() if a[1] > 0}


# --------------------------------------------------------------------------- where wades end
def risk_by_ripple(wades):
    top = max([w["last_ripple"] for w in wades] or [0])
    out = []
    for r in range(1, top + 1):
        faced = sum(stood(w, r) for w in wades)
        ended = sum(lost(w, r) for w in wades)
        out.append({"ripple": r, "faced": faced, "ended": ended, "rate": ended / faced if faced else None})
    return out


def spikes(risk, window=4, min_faced=25):
    """Ripples where more wades end than in the ripples around them (one-sided, Poisson, 2%)."""
    out = []
    for i, r in enumerate(risk):
        near = [x for x in risk[max(0, i - window):i + window + 1] if x is not r]
        faced, ended = sum(x["faced"] for x in near), sum(x["ended"] for x in near)
        if r["faced"] < min_faced or not faced or r["ended"] < 4:
            continue
        mu = r["faced"] * ended / faced
        p = 1 - sum(math.exp(-mu) * mu ** k / math.factorial(k) for k in range(r["ended"]))
        if p < 0.02:
            out.append(dict(r, expected=mu))
    return out


# --------------------------------------------------------------------------- what changes the risk
def faced_rows(data):
    """One row per ripple faced: (wade, ripple, stratum, event). Event: the wade ended there."""
    out = []
    for w in data["wades"]:
        for r in range(w["first_ripple"], w["last_ripple"] + 1):
            if stood(w, r):
                out.append((w["id"], r, (w["class"], r), int(lost(w, r))))
    return out


def effects(rows, has):
    """The risk with a thing against the risk without it. `has`: thing -> set of (wade, ripple).

    Returns thing -> n (ripples faced with it), seen and expected wade ends, rr (shrunk), sure (how sure that the
    direction is right) and verdict ("good", "bad" or None)."""
    total = collections.defaultdict(lambda: [0, 0])
    where = {}
    for w, r, s, e in rows:
        total[s][0] += 1
        total[s][1] += e
        where[(w, r)] = (s, e)
    raw = {}
    for thing, cells in has.items():
        n, seen, exp, var = 0, 0, 0.0, 0.0
        per = collections.Counter()
        for c in cells:
            if c in where:
                s, e = where[c]
                per[s] += 1
                n += 1
                seen += e
        for s, k in per.items():
            t, m = total[s]
            exp += m * k / t
            if t > 1:
                var += m * k * (t - k) / (t * t)
        if n:
            raw[thing] = (n, seen, exp, var)
    used = [(s - x, v) for n, s, x, v in raw.values() if v > 0.5]
    tau2 = 0.0
    if len(used) > 2:
        q = sum(d * d / v for d, v in used)
        tau2 = max(0.0, (q - len(used)) / sum(v for _, v in used))
    out = {}
    for thing, (n, seen, exp, var) in raw.items():
        log, sure = 0.0, 0.5
        if tau2 > 0:
            prec = var + 1 / tau2
            log = (seen - exp) / prec
            sure = norm_cdf(abs(log) * math.sqrt(prec))
        verdict = None
        if sure >= SURE and max(exp, seen) >= MIN_EXPECTED:
            verdict = "good" if log < 0 else "bad"
        out[thing] = {"n": n, "seen": seen, "expected": exp, "rr": math.exp(log), "sure": sure, "verdict": verdict}
    return out


def boon_cells(data):
    last = {w["id"]: w["last_ripple"] for w in data["wades"]}
    out = collections.defaultdict(set)
    for b in data["boons"]:
        for r in range(b["ripple"] or 1, last[b["wade"]] + 1):
            out[b["boon"]].add((b["wade"], r))
    return out


def picks(data):
    """How often each boon was offered and taken."""
    out = collections.defaultdict(lambda: [0, 0])
    for o in data["offers"]:
        out[o["boon"]][0] += 1
        out[o["boon"]][1] += o["taken"]
    return out


# What a boon is for, by its own text (a boon can be of two kinds). One boon has few wades; its kind has many.
KINDS = [
    ("immunity to an affliction", r"\bimmune to\b"),
    ("resistance", r"\bresistance\b"),
    ("constitution and health", r"constitution|maximum health|health is increased"),
    ("more damage", r"you deal [^.]*\d+%|\d+% (bonus|more) damage|damage (dealt )?is increased|critical strike chance"),
    ("healing", r"restor\w+ [^.]*health|\bheal|elixir"),
    ("speed", r"(balance|equilibrium)[^.]*faster"),
]
KIND_Z = 2.6           # six kinds are tested, so a verdict needs more than one boon does (99%)
RECENT = 50            # wades


def kind_table(data, rows, cells):
    """For each kind: what one more boon of it does to the risk, at the same class and the same ripple."""
    text = {r["boon"]: (r["description"] or "").lower() for r in data["library"]}
    late = {w["id"] for w in [w for w in data["wades"] if closed(w)][-RECENT:]}
    out = []
    for kind, pattern in KINDS:
        names = [b for b in cells if re.search(pattern, text.get(b, ""))]
        held = collections.Counter(c for b in names for c in cells[b])

        def dose(keep):
            by, u, v = collections.defaultdict(list), 0.0, 0.0
            for w, r, s, e in rows:
                if keep(w):
                    by[s].append((held[(w, r)], e))
            for group in by.values():
                n, ends = len(group), sum(e for _, e in group)
                if n > 1 and ends:
                    mean = sum(x for x, _ in group) / n
                    u += sum(e * (x - mean) for x, e in group)
                    v += sum((x - mean) ** 2 for x, _ in group) / (n - 1) * ends * (n - ends) / n
            return (math.exp(u / v), u / math.sqrt(v)) if v > 0.5 else (None, 0.0)
        (rr, z), (recent, _) = dose(lambda w: True), dose(late.__contains__)
        if rr:
            out.append({"kind": kind, "boons": names, "rr": rr, "z": z, "recent": recent,
                        "verdict": None if abs(z) < KIND_Z else "good" if z < 0 else "bad"})
    out.sort(key=lambda k: k["z"])
    return out


def boon_table(data, rows, cells):
    eff, pick = effects(rows, cells), picks(data)
    lib = {r["boon"]: r for r in data["library"]}
    held = collections.Counter(b for b, _ in {(b["boon"], b["wade"]) for b in data["boons"]})
    out = []
    for name in set(eff) | set(pick):
        e = eff.get(name) or {"n": 0, "seen": 0, "expected": 0.0, "rr": 1.0, "sure": 0.5, "verdict": None}
        offered, taken = pick.get(name, (0, 0))
        info = lib.get(name) or {}
        out.append(dict(e, boon=name, offered=offered, taken=taken, wades=held[name], rarity=info.get("rarity"),
                        category=info.get("category"), text=info.get("description")))
    out.sort(key=lambda r: (r["rr"], r["boon"]))
    return out


# --------------------------------------------------------------------------- the wade log only: deaths and danger
PARRY_BOON = "Legacy of the Scrula"


def parries(data):
    """Can a parry do anything in the tower? Per class, with and without the boon that parries all limbs at once."""
    cls, held = {w["id"]: w["class"] for w in data["wades"]}, boon_cells(data).get(PARRY_BOON, set())
    out = {}

    def row(w, r):
        key = (cls[w], (w, r) in held)
        return out.setdefault(key, dict({"class": key[0], "held": key[1]}, **dict.fromkeys(("ripples", "hits", "aim", "parry", "broke", "through"), 0)))
    for r in data["ripples"]:
        if r["sec"]:
            row(r["wade"], r["ripple"])["ripples"] += 1
    for h in data["hits"]:
        row(h["wade"], h["ripple"])["hits"] += h["n"]
    for x in data["limbs"]:
        row(x["wade"], x["ripple"])[x["what"]] += x["n"]
    return sorted(out.values(), key=lambda r: -r["ripples"])


DEEP = 30              # most wades end past this ripple


def stops(text):
    """The afflictions that a boon makes us immune to, by its text: the same reading as M._immunitiesFrom in the client (004_Parsers)."""
    m = re.search(r"immune to (?:the )?(?:effects of )?([^.;]+)", (text or "").lower())
    parts = re.split(r",| and ", re.sub(r" afflictions?\b.*", "", m[1])) if m else []
    return [p.strip() for p in parts if re.fullmatch(r"[a-z]+", p.strip()) and p.strip() != "mental"]      # "mental afflictions" is no name


def afflictions(data):
    """How often does the tower give us each affliction, and which boons stop it? Landed and stopped by an immunity both count as "came"."""
    rip = {(r["wade"], r["ripple"]): r for r in data["ripples"] if r["hidden"] is not None and not r["partial"]}
    out, boons = {}, collections.defaultdict(list)
    for b in data["library"]:
        for aff in stops(b["description"]):
            boons[aff].append(b["boon"])
    for aff in boons:
        out[aff] = {"aff": aff, "ripples": 0, "deep": 0, "landed": 0, "stopped": 0, "sec": 0.0, "boons": sorted(boons[aff])}
    for x in data["affs"]:
        if (x["wade"], x["ripple"]) in rip:
            a = out.setdefault(x["aff"], {"aff": x["aff"], "ripples": 0, "deep": 0, "landed": 0, "stopped": 0, "sec": 0.0, "boons": []})
            came = x["landed"] + x["stopped"] > 0          # one that was there at GO! and stayed did not come in this ripple
            a["ripples"] += came
            a["deep"] += came and x["ripple"] > DEEP
            for k in ("landed", "stopped", "sec"):
                a[k] += x[k]
    n, deep = len(rip), sum(k[1] > DEEP for k in rip)
    for a in out.values():
        a["share"] = a["ripples"] / n if n else 0.0
        a["rate"] = max(a["share"], a["deep"] / deep if deep >= 10 else 0.0)      # it must matter where wades end
    return {"n": n, "wades": len({k[0] for k in rip}), "deep": deep, "sec": sum(r["sec"] or 0 for r in rip.values()), "hidden": sum(r["hidden"] for r in rip.values()),
            "rows": sorted(out.values(), key=lambda a: (-a["rate"], -a["landed"] - a["stopped"], a["aff"]))}


def rates(cells, bad):
    """For each key: ripples faced, and how many of them were `bad`."""
    return [{"key": k, "faced": len(c), "bad": len(c & bad)} for k, c in cells.items()]


def fights(data):
    """Waves, bosses, affixes and denizens of the recorded ripples, with deaths and close calls (under 20% health)."""
    rip = {(r["wade"], r["ripple"]): r for r in data["ripples"] if r["sec"]}
    death = {(d["wade"], d["ripple"]) for d in data["deaths"]}
    close = {k for k, r in rip.items() if r["minhp"] is not None and r["minhp"] < 20} - death
    groups = {"wave": collections.defaultdict(set), "boss": collections.defaultdict(set),
              "affix": collections.defaultdict(set), "mob": collections.defaultdict(set)}
    for k, r in rip.items():
        for s in (r["spawn"] or "").split(" / "):
            if s:
                groups["wave"][s].add(k)
        if r["boss"]:
            groups["boss"][r["boss"]].add(k)
    for a in data["affixes"]:
        if (a["wade"], a["ripple"]) in rip:
            groups["affix"][a["affix"]].add((a["wade"], a["ripple"]))
    for m in data["kills"]:
        groups["mob"][m["mob"]].add((m["wade"], m["ripple"]))
    out = {}
    for g, cells in groups.items():
        rows = []
        for k, c in cells.items():
            rows.append({"key": k, "faced": len(c), "deaths": len(c & death), "close": len(c & close)})
        rows.sort(key=lambda r: (-r["deaths"], -r["close"], -r["faced"], r["key"]))
        out[g] = rows
    out["recorded"] = {"ripples": len(rip), "deaths": len(data["deaths"]), "close": len(close),
                       "hours": sum(r["sec"] for r in rip.values()) / 3600}
    return out


def killers(data):
    acc = collections.defaultdict(list)
    for d in data["deaths"]:
        acc[str(d["killer"]).lower()].append(d)
    out = []
    for k, ds in acc.items():
        kinds = collections.Counter()
        for d in ds:
            for h in json.loads(d["detail"]).get("hits") or []:
                kinds[h[2]] += h[1]
        out.append({"killer": k, "n": len(ds), "ripples": sorted(d["ripple"] or 0 for d in ds),
                    "kinds": [x for x, _ in kinds.most_common(3)]})
    out.sort(key=lambda r: (-r["n"], r["killer"]))
    return out


def damage(data):
    """Who and what took our health, over all recorded ripples."""
    mobs, kinds, total = collections.defaultdict(lambda: [0, 0, 0]), collections.Counter(), 0
    for h in data["hits"]:
        m = mobs[(h["mob"], h["kind"])]
        m[0] += h["n"]
        m[1] += h["total"]
        m[2] = max(m[2], h["biggest"])
        kinds[h["kind"]] += h["total"]
        total += h["total"]
    rows = [{"mob": k[0], "kind": k[1], "n": v[0], "total": v[1], "biggest": v[2], "share": v[1] / total}
            for k, v in mobs.items()]
    rows.sort(key=lambda r: -r["total"])
    return rows, [{"kind": k, "total": v, "share": v / total} for k, v in kinds.most_common()]


# The resistance type of each word in "Health lost: N (<kind>).", by the names that a boon's text gives (`RESIST_TYPES` in
# mnemosyne/011_Bonuses.lua). Unblockable and raw damage are in the total and in no type: no resistance stops them.
RESIST_KIND = {"physical cutting": "Physical", "physical blunt": "Physical", "physical": "Physical", "fire": "Fire", "cold": "Cold",
               "psychic": "Psychic", "magical": "Magical", "magic": "Magical", "poison": "Poison", "asphyxiation": "Asphyxiation",
               "electricity": "Electric", "electric": "Electric", "arcane": "Arcane"}
DMG_FROM = (1, 11, 21, 31)      # a boon taken at ripple R pays for the damage from R on


def damage_types(data):
    """For each start ripple in DMG_FROM: the share of each resistance type in the damage that we took from that ripple on,
    and in how many ripples the type took a whole health bar. A ripple counts in health bars of its wade, so a wade with more
    health weighs the same. A heavy ripple weighs more than a light one, and that is correct: one denizen kind fills a heavy
    ripple with one type (the firestorm elementals of ripple 17: 89% fire), and there a resistance stops a death.
    The damage is what came through: a resistance that we held makes its type look smaller."""
    known = [w["maxhp"] for w in data["wades"] if w["maxhp"]]
    bar = {w["id"]: w["maxhp"] or (median(known) if known else 1) for w in data["wades"]}
    per = collections.defaultdict(collections.Counter)
    for h in data["hits"]:
        per[(h["wade"], h["ripple"])][RESIST_KIND.get(h["kind"], "")] += h["total"] / (bar.get(h["wade"]) or 1)
    types = sorted(set(RESIST_KIND.values()))
    out = []
    for start in DMG_FROM:
        keys = [k for k, c in per.items() if k[1] >= start and sum(c.values()) > 0]
        rows = [per[k] for k in keys]
        total = sum(sum(c.values()) for c in rows)
        if rows:
            out.append({"from": start, "n": len(rows), "w": len({k[0] for k in keys}), "bars": total,
                        "share": {t: sum(c[t] for c in rows) / total for t in types},
                        "spike": {t: sum(c[t] >= 1 for c in rows) for t in types}})
    return out


# --------------------------------------------------------------------------- what the system decided (the decision log)
# The picks that matter, by the name the file has (swarm and basher). A rung that has no pick in the files has a count of 0.
KEY_PICKS = [("hit and run", r"hit.and.run"), ("back in", r"^(go )?back in$"), ("in, hit, out", r"^in, hit, out$"),
             ("last stand", r"last.stand"), ("lock retreat", r"^lock retreat"), ("retreat anyway", r"^retreat anyway"), ("panic", r"^panic"),
             ("escape mode", r"^escape (mode|plain)"), ("funnel", r"^funnel"), ("reenter", r"^reenter"), ("land and resume", r"^land and resume"),
             ("diagnose", r"^diagnose"), ("bloodboil", r"bloodboil"), ("reflection", r"reflect"), ("pull", r"^pull"), ("recover here", r"^recover here")]
KEY_SYS = ("swarm", "basher")
ECHO_TAG = re.compile(r"^(?:\([^)]*\):? ?)?(?:\[[^\]]*\] ?)*")
AFF_ALIAS = {"transfixation": "transfixed"}      # the hold says the cure name, the affliction table the game's


def ripple_band(n):
    return max([b for b in DMG_FROM if b <= (n or 1)] or [DMG_FROM[0]])


def split_afflicted(why):
    """"webbed (no action is possible)" -> "webbed"."""
    return re.sub(r" \(.*$", "", why or "").strip()


def decisions(data):
    """What the system decided, from the decision-log rows that joined to a wade (the tables decisions, skips, echoes).
    held: each hold reason (system, what, why with digits masked): rounds (a record counts n rounds), seconds (the span of its
    repeat run: a round that did not repeat has none), and both per band of DMG_FROM.
    aff_cost: for each affliction named by an "afflicted" hold: the rounds and seconds held, the rounds of the danger hold that
    waits on it, and how many times it landed in the same wades (table affs): the cost of one landing.
    key: per wade, the rounds of each pick in KEY_PICKS. silent: the skips with no reason, with their count.
    echoes: counts by prefix, and the most frequent texts."""
    rows, skips, echoes = data.get("decisions") or [], data.get("skips") or [], data.get("echoes") or []
    held = collections.OrderedDict()
    for d in rows:
        if d["kind"] != "hold":
            continue
        h = held.setdefault((d["sys"], mask(d["what"]), mask(d["why"])), {"rounds": 0, "sec": 0.0, "bands": collections.defaultdict(lambda: [0, 0.0])})
        b = h["bands"][ripple_band(d["ripple"])]
        h["rounds"] += d["n"]
        h["sec"] += d["sec"]
        b[0] += d["n"]
        b[1] += d["sec"]
    held_rows = sorted(({"sys": k[0], "what": k[1], "why": k[2], "rounds": v["rounds"], "sec": v["sec"],
                         "bands": {b: tuple(x) for b, x in sorted(v["bands"].items())}} for k, v in held.items()),
                       key=lambda r: (-r["rounds"], r["sys"], r["what"], r["why"]))
    cost = {}
    for d in rows:
        if d["kind"] != "hold":
            continue
        if d["what"] == "afflicted":
            aff, field = split_afflicted(d["why"]), "rounds"
        elif d["why"].startswith("afflicted: "):
            aff, field = split_afflicted(d["why"][len("afflicted: "):]), "waited"
        else:
            continue
        c = cost.setdefault(aff, {"aff": aff, "rounds": 0, "waited": 0, "sec": 0.0, "wades": set()})
        c[field] += d["n"]
        c["sec"] += d["sec"]
        c["wades"].add(d["wade"])
    joined = {d["wade"] for d in rows}
    landed = collections.Counter()
    for a in data.get("affs") or []:
        if a["wade"] in joined:
            landed[a["aff"]] += a["landed"] or 0
    aff_rows = []
    for c in cost.values():
        n = landed[AFF_ALIAS.get(c["aff"], c["aff"])]
        aff_rows.append({"aff": c["aff"], "rounds": c["rounds"], "waited": c["waited"], "sec": c["sec"], "wades": len(c["wades"]), "landed": n,
                         "per_landing": c["rounds"] / n if n and c["rounds"] else None})
    aff_rows.sort(key=lambda r: (-r["rounds"], r["aff"]))
    key = collections.defaultdict(collections.Counter)
    for d in rows:
        if d["kind"] == "pick" and d["sys"] in KEY_SYS:
            for label, pat in KEY_PICKS:
                if re.search(pat, d["what"], re.I):
                    key[d["wade"]][label] += d["n"]
                    break
    silent = collections.Counter()
    for s in skips:
        if s["why"].startswith("not taken"):
            silent[(s["sys"], s["name"], s["why"])] += s["n"]
    silent_rows = [{"sys": k[0], "name": k[1], "why": k[2], "n": n} for k, n in sorted(silent.items(), key=lambda x: (-x[1], x[0]))]
    prefixes, texts = collections.Counter(), collections.Counter()
    for e in echoes:
        m = ECHO_TAG.match(e["text"])
        prefixes[m.group(0).strip() or "(none)"] += e["n"]
        texts[mask(e["text"])] += e["n"]
    return {"rows": len(rows), "wades": len(joined), "echo_rows": len(echoes), "echo_wades": len({e["wade"] for e in echoes}),
            "bands": DMG_FROM, "held": held_rows, "aff_cost": aff_rows,
            "key": {w: dict(c) for w, c in sorted(key.items())}, "key_names": [k[0] for k in KEY_PICKS],
            "silent": silent_rows, "echoes": {"prefixes": prefixes.most_common(), "top": texts.most_common(20)}}


def speed(data):
    """Ripples per hour and health per ripple by class, recorded ripples only."""
    cls = {w["id"]: w["class"] for w in data["wades"]}
    acc = collections.defaultdict(lambda: [0, 0.0, 0, 0, 0.0])
    for r in data["ripples"]:
        if r["sec"] and not r["partial"]:
            a = acc[cls[r["wade"]]]
            a[0] += 1
            a[1] += r["sec"]
            a[2] += r["din"] or 0
            a[3] += r["dout"] or 0
            a[4] += r["combat"] or 0
    return {c: {"ripples": a[0], "rph": a[0] * 3600 / a[1], "din": a[2] / a[0], "dps": a[3] / a[4] if a[4] else None}
            for c, a in acc.items() if c}


MIN_SEASON_WADES = 20  # closed wades of the current season that a boon statistic needs


def season_of(w):
    return w.get("season") or 2


def season_data(data, season):
    """The same data with only the wades of one season (and their rows). A boon changes between seasons, so its numbers must not mix them."""
    ids = {w["id"] for w in data["wades"] if season_of(w) == season}
    out = dict(data)
    for t, rows in data.items():
        if rows and "wade" in rows[0]:
            out[t] = [r for r in rows if r["wade"] in ids]
    out["wades"] = [w for w in data["wades"] if w["id"] in ids]
    return out


def analyse(path):
    data = load(path)
    classes, fit = class_table(data["wades"])
    risk = risk_by_ripple(data["wades"])
    dmg, kinds = damage(data)
    season = max([season_of(w) for w in data["wades"]] or [0])
    sd = season_data(data, season)
    n = sum(closed(w) for w in sd["wades"])
    enough = n >= MIN_SEASON_WADES
    # Boon statistics cover the current season only. With too few wades there is no statistic: no fallback to an older season.
    rows, cells = (faced_rows(sd), boon_cells(sd)) if enough else ([], {})
    return {"data": data, "classes": classes, "fit": fit, "economy": economy(data["visits"]), "risk": risk,
            "season": {"current": season, "wades": n, "enough": enough, "min": MIN_SEASON_WADES},
            "spikes": spikes(risk), "boons": boon_table(sd, rows, cells) if enough else [],
            "boon_kinds": kind_table(sd, rows, cells) if enough else [], "parries": parries(sd), "affs": afflictions(data), "fights": fights(data), "killers": killers(data),
            "damage": dmg, "kinds": kinds, "dmg_types": damage_types(data), "speed": speed(data),
            "decisions": decisions(data)}
