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
from pathlib import Path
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
    for t in ("decisions", "skips", "echoes", "offence", "picks", "band_screens", "revel", "resources", "claim_pools"):  # older databases can lack these tables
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
    # "immune to X" and "immunity to X", but not to a damage type ("immune to your Elemental form's associated damage type",
    # "immunity to fire damage"): those are no affliction immunity. Aloofness, Grace and Sapwise say "immunity to".
    ("immunity to an affliction", r"\bimmun(?:e|ity) to\b(?! (?:[\w']+ ){0,4}damage)"),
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


# Forgeweaver (rare Defence boon): "You may wear any armour regardless of class, but you lose 10% magic resistance." With it we can
# wear full plate. FULLPLATE is the maintainer's WP ARMOUR of 2026-12-07 (kb/raw/live/2026-12-07_forgeweaver_fullplate.txt): an
# empowered suit with 3 paragons, so another suit can differ. ARMOUR_NOW is per class, without the boon. Serpent: our scale mail's
# WP ARMOUR of 2026-12-10 (kb/raw/live/2026-12-10_serpent_scalemail_wp_armour.txt). Magi: NOT CAPTURED. While a class's value is
# None, each NOW_RANGE value is a scenario (UNVERIFIED), never a measured resistance.
FULLPLATE = {"physical cutting": 0.51, "physical blunt": 0.51}
ARMOUR_NOW = {"Magi": None, "Serpent": {"physical cutting": 0.28, "physical blunt": 0.25}}
ARMOUR_NAMES = {"Magi": "cloth", "Serpent": "scale mail"}
NOW_RANGE = (0.0, 0.1, 0.2, 0.3, 0.4, 0.51)
FORGEWEAVER_MAGIC = 0.10
# The Shield of Absorption (WP, the maintainer 2026-12-07, kb/raw/live/2026-12-07_shield_of_absorption.txt): 11% cutting and blunt.
# Our Magi wields it in every attack (.claude/classes/magi.md, "Right hand: shield45368"), so the recorded damage already went
# through it. A shield and an armour are ASSUMED to multiply as layers (UNVERIFIED: no log or document states the rule).
# The cases: (name, shield in the recorded damage, shield after the swap). Full plate does not free a weapon hand.
# Serpent: no shield on either side, INFERRED from the weapon forms (kb/mechanics/armour.md), not a captured equipment check.
SHIELD = {"physical cutting": 0.11, "physical blunt": 0.11}
SHIELD_CASES = {"Magi": (("kept", SHIELD, SHIELD),), "Serpent": (("none", {}, {}),)}


def armour_swap(data, new=FULLPLATE, now=None, magic_loss=FORGEWEAVER_MAGIC, shields=None):
    """Class -> model rows, using only that class's recorded hits and equipment assumptions.
    Explicit `now` and `shields` override the class settings for a model experiment, not a capture.
    Unknown classes assume an unchanged shield, labelled UNVERIFIED; they never borrow Magi's hits or cloth."""
    out = {}
    for cls in sorted({w["class"] for w in data["wades"] if w.get("class")}):
        wades = [w for w in data["wades"] if w["class"] == cls]
        ids = {w["id"] for w in wades}
        subset = {"wades": wades, "hits": [h for h in data["hits"] if h["wade"] in ids],
                  "deaths": [d for d in data["deaths"] if d["wade"] in ids]}
        groups = _armour_swap(subset, new, ARMOUR_NOW.get(cls) if now is None else now, magic_loss,
                              SHIELD_CASES.get(cls, (("unchanged (UNVERIFIED)", {}, {}),)) if shields is None else shields)
        for g in groups:
            g["armour"] = ARMOUR_NAMES.get(cls, "armour")
        if groups:
            out[cls] = groups
    return out


def _armour_swap(data, new, now, magic_loss, shields):
    """How much less damage we would take in armour `new` than in the armour that we wear (`now`, per type), with Forgeweaver's
    loss of magic resistance, for each start ripple in DMG_FROM and for the ripples that we died in.
    The model (each part an assumption, kb/mechanics/armour.md): a resistance r of a type lets (1 - r) of that type through, so a
    type that came through `now` becomes x (1 - new) / (1 - now). The magic loss adds to the magical damage that came through
    x (1 + magic_loss), which is exact only when our magic resistance is 0 now. Unblockable and raw damage do not change.
    A shield is one more layer: x (1 - shield after) / (1 - shield before), one row for each case in `shields`.
    A ripple counts in health bars of its wade, as in damage_types. change < 0 is less damage."""
    known = [w["maxhp"] for w in data["wades"] if w["maxhp"]]
    bar = {w["id"]: w["maxhp"] or (median(known) if known else 1) for w in data["wades"]}
    per = collections.defaultdict(collections.Counter)
    for h in data["hits"]:
        per[(h["wade"], h["ripple"])][h["kind"]] += h["total"] / (bar.get(h["wade"]) or 1)
    nows = [now] if now is not None else [{k: r for k in new} for r in NOW_RANGE]
    died = {(d["wade"], d["ripple"]) for d in data["deaths"]}
    groups = [(start, [k for k in per if k[1] >= start]) for start in DMG_FROM] + [("died", [k for k in per if k in died])]
    out = []
    for start, keys in groups:
        keys = [k for k in keys if sum(per[k].values()) > 0]
        if not keys:
            continue
        total = sum(sum(per[k].values()) for k in keys)
        share = {t: sum(per[k][t] for k in keys) / total for t in list(new) + ["magical"]}
        rows = []
        for case, before, after in shields:
            for n in nows:
                change = sum(share[t] * ((1 - new[t]) * (1 - after.get(t, 0)) / ((1 - n.get(t, 0)) * (1 - before.get(t, 0))) - 1)
                             for t in new) + share["magical"] * magic_loss
                rows.append({"now": n, "shield": case, "change": change, "bars": change * total / len(keys)})
        out.append({"from": start, "n": len(keys), "w": len({k[0] for k in keys}), "bars": total / len(keys),
                    "physical": sum(share[t] for t in new), "magical": share["magical"], "measured": now is not None, "rows": rows})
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
    """Ripples per hour and health per ripple by class, recorded ripples only. The damage dealt a fight second only from the ripples
    of a client that records our hits (an offence row, v4.7.610 on; `dps_n` of them): before it trigger 350 read no two-word damage
    type ("physical blunt"), so `dout` of an older ripple is short, and a sum over both kinds mixes two measures (review of v4.7.610)."""
    cls = {w["id"]: w["class"] for w in data["wades"]}
    hits = {(o["wade"], o["ripple"]) for o in data.get("offence") or []}
    acc = collections.defaultdict(lambda: [0, 0.0, 0, 0, 0.0, 0])
    for r in data["ripples"]:
        if r["sec"] and not r["partial"]:
            a = acc[cls[r["wade"]]]
            a[0] += 1
            a[1] += r["sec"]
            a[2] += r["din"] or 0
            if (r["wade"], r["ripple"]) in hits:
                a[3] += r["dout"] or 0
                a[4] += r["combat"] or 0
                a[5] += 1
    return {c: {"ripples": a[0], "rph": a[0] * 3600 / a[1], "din": a[2] / a[0], "dps": a[3] / a[4] if a[4] else None, "dps_n": a[5]}
            for c, a in acc.items() if c}


# --------------------------------------------------------------------------- our hits (020 `out`, the table offence)
# The multiplier of each crit tier: HELP 13.8 (kb/raw/help/13.8_adventurer-vs-denizen-combat.txt) names 2x to 32x. The plane-razing
# tier is not in it: 64 is UNCONFIRMED (Worldreaver: "Your plane-razing critical hits will now ... deal 128 x damage"). kb/mechanics/critical-hits.md
TIER_MULT = {2: 2, 4: 4, 8: 8, 16: 16, 32: 32, 64: 64}
# The type word of "Damage dealt: 842 (electricity)." -> the names of a boon's text (011); "unblockable" is in no type.
DEALT_KIND = dict(RESIST_KIND, cutting="Physical", blunt="Physical")
OFF_LEAST = 10         # recorded ripples before the client shows numbers (014, OFFENCE_LEAST)
CRIT_CHECK_LEAST = 30  # ripples on each side before the crit-chance comparison is shown

# Primary attack switches proved by basher/002: Serpent (v4.7.381), Bard's Warmarch refrain. Same table in 014.
# Maw converts the venom to unblockable; its ripples must not supply Toxicologist's poison mix.
# Other classes can add rows when both their switch and damage type are evidenced.
ATTACK_SWITCHES = {
    "Toxicologist": {"class": "Serpent", "attack": "bite", "damage": "Poison", "without": "Serpent's Maw"},
    "Serpent's Maw": {"class": "Serpent", "attack": "bite", "damage": "Unblockable"},
    "Warmarch": {"class": "Bard", "attack": "flick paean", "damage": "Psychic"},
}


def attack_profile(cls, held):
    for boon, spec in ATTACK_SWITCHES.items():
        if cls.lower() == spec["class"].lower() and boon in held and spec.get("without") not in held:
            return spec["attack"] + "/" + spec["damage"]
    return "base"


def damage_mix(rows):
    """Damage-weighted shares, including passive damage and untyped damage in the denominator.
    A row with no dealt damage supplies no evidence of a damage mix."""
    rows = [r for r in rows if r["cdmg"] + r["pdmg"] + r["passive"] > 0]
    dealt = sum(r["cdmg"] + r["pdmg"] + r["passive"] for r in rows)
    types = collections.Counter()
    for row in rows:
        for field in ("types", "ptypes"):
            for kind, amount in json.loads(row[field] or "{}").items():
                types[DEALT_KIND.get(kind, "")] += amount
    return {"n": len(rows), "share": {t: types[t] / dealt if dealt else 0.0 for t in sorted(set(DEALT_KIND.values()))}}


def recorded(data):
    """The ripples with our hits that count: a ripple of a client that records them, not cut by a reimport, with seconds. Not a
    ripple with damage and no attack: without CONFIG SEEBALANCES the game prints no cost line, and every damage row read as passive
    (the first draft of v4.7.610 (never released) wrote those; the client writes no `out` for them)."""
    rip = {(r["wade"], r["ripple"]): r for r in data["ripples"] if r["sec"] and not r["partial"]}
    return {(o["wade"], o["ripple"]): o for o in data.get("offence") or []
            if (o["wade"], o["ripple"]) in rip and not (o["atk"] == 0 and o["passive"] > 0)}, rip


def offence(data):
    """OUR HITS per class and start ripple (DMG_FROM): attacks a ripple, kills a ripple (the kills table), attacks a kill, the crit
    rate p (crit attacks / attacks), the tier counts, M (the mean multiplier of a crit, TIER_MULT), the measured ratio of a crit
    attack's damage to a plain attack's (a check of M, the report only), a (the attacks' share of all damage dealt), our dealt share
    per type, eq (the share of attacks that equilibrium ended) and f (fight seconds / ripple seconds)."""
    outs, rip = recorded(data)
    cls = {w["id"]: w["class"] for w in data["wades"]}
    held = collections.defaultdict(set)
    for boon, cells in boon_cells(data).items():
        if boon in ATTACK_SWITCHES:
            for key in cells:
                held[key].add(boon)
    kills = collections.Counter()
    for k in data["kills"]:
        kills[(k["wade"], k["ripple"])] += k["n"]
    out = collections.defaultdict(list)
    for c in sorted({cls[k[0]] for k in outs if cls.get(k[0])}):
        for start in DMG_FROM:
            keys = [k for k in outs if cls.get(k[0]) == c and k[1] >= start]
            if not keys:
                continue
            o = [outs[k] for k in keys]
            n, atk, crit = len(keys), sum(x["atk"] for x in o), sum(x["crit"] for x in o)
            tiers = {t: sum(x["t%d" % t] or 0 for x in o) for t in TIER_MULT}
            ncrit = sum(tiers.values())
            cdmg, pdmg, passive = sum(x["cdmg"] for x in o), sum(x["pdmg"] for x in o), sum(x["passive"] for x in o)
            dealt = cdmg + pdmg + passive
            types = collections.Counter()
            for x in o:
                for field in ("types", "ptypes"):
                    for kind, v in json.loads(x[field] or "{}").items():
                        types[DEALT_KIND.get(kind, "")] += v
            k = sum(kills[key] for key in keys)
            eq, bal = sum(x["eq"] for x in o), sum(x["bal"] for x in o)
            sec = sum(rip[key]["sec"] for key in keys)
            profiles = collections.defaultdict(list)
            for key in keys:
                profiles[attack_profile(c, held[key])].append(outs[key])
            mix = {profile: damage_mix(rows) for profile, rows in profiles.items()}
            out[c].append({
                "from": start, "n": n, "w": len({key[0] for key in keys}), "atk": atk / n, "kills": k / n, "apk": atk / k if k else None,
                "p": crit / atk if atk else 0.0, "tiers": tiers, "m": sum(TIER_MULT[t] * v for t, v in tiers.items()) / ncrit if ncrit else None,
                "ratio": (cdmg / crit) / (pdmg / (atk - crit)) if crit and atk > crit and pdmg else None,
                "a": (cdmg + pdmg) / dealt if dealt else 1.0, "dealt": dealt, "passive": passive,
                "crit_share": cdmg / dealt if dealt else None,
                "pcrit": sum(x["pcrit"] for x in o), "eq": eq / (eq + bal) if eq + bal else 1.0,
                "f": sum(x["fight"] or 0 for x in o) / sec if sec else 0.0,
                "share": {t: types[t] / dealt if dealt else 0.0 for t in sorted(set(DEALT_KIND.values()))},
                "mix": {profile: row for profile, row in mix.items() if row["n"]}})
    return dict(out)


def crit_chance(text):
    """(points, condition) of a boon's crit chance, as M.offenceEffect (014) reads it; (None, None) when it names none.
    "always critically strike" (Pyrrhic Victory) is (None, "always"): no number, and its ripples are in no side of the check."""
    low = (text or "").lower()
    if "always critically strike" in low:
        return None, "always"
    m = re.search(r"chance to critically strike by\s+(\d+)%", low) or re.search(r"(\d+)%\s+([a-z\s]{0,24}?)critical\s+strike\s+chance", low) \
        or re.search(r"(\d+)%\s+([a-z\s]{0,24}?)critical\s+chance", low)
    if not m:
        return None, None
    n = int(m.group(1)) * (-1 if low[max(0, m.start() - 5):m.start()] == "lose " else 1)
    sentence = low[low.rfind(".", 0, m.start()) + 1:].split(".")[0]
    cond = re.search(r"^\s*(while|when|for \d+ seconds)\b|\b(while|when)\b", sentence)
    return n, (cond.group(0).strip() if cond else None)


def crit_check(data):
    """Does "+3% critical strike chance" add 3 points or multiply by 1.03? Per class: the crit rate in recorded ripples without a crit
    chance boon held, and in those with one (c: the points held, by the base text); what each reading predicts for the second side.
    `shown` from CRIT_CHECK_LEAST ripples on each side. Deeper ripples hold more boons, so the sides also differ in depth: a first look."""
    outs, _ = recorded(data)
    cls = {w["id"]: w["class"] for w in data["wades"]}
    pts, skip = {}, set()
    for b in data["library"]:
        n, cond = crit_chance(b["description"])
        if cond:
            skip.add(b["boon"])
        elif n:
            pts[b["boon"]] = n
    held = collections.defaultdict(list)
    for name, cells in boon_cells(data).items():
        for cell in cells:
            held[cell].append(name)
    out = []
    for c in sorted({cls[k[0]] for k in outs if cls.get(k[0])}):
        side = {0: [0, 0, 0, 0.0], 1: [0, 0, 0, 0.0]}     # ripples, attacks, crit attacks, points x attacks
        for k, o in outs.items():
            if cls.get(k[0]) != c or any(b in skip for b in held[k]):
                continue
            c_pts = sum(pts.get(b, 0) for b in held[k])
            s = side[int(c_pts > 0)]
            s[0], s[1], s[2], s[3] = s[0] + 1, s[1] + o["atk"], s[2] + o["crit"], s[3] + c_pts * o["atk"]
        (n0, a0, k0, _), (n1, a1, k1, ca) = side[0], side[1]
        p0, p1, cbar = (k0 / a0 if a0 else None), (k1 / a1 if a1 else None), (ca / a1 if a1 else None)
        out.append({"class": c, "without": n0, "with": n1, "p0": p0, "p1": p1, "c": cbar,
                    "add": p0 + cbar / 100 if p0 is not None and cbar is not None else None,
                    "mul": p0 * (1 + cbar / 100) if p0 is not None and cbar is not None else None,
                    "shown": n0 >= CRIT_CHECK_LEAST and n1 >= CRIT_CHECK_LEAST})
    return out


# --------------------------------------------------------------------------- one ability: how often we use it, and what it does
# No parenthesis: "bloodboil: no heal (no Hot Springs boon) and no class cure due" names no boon of bloodboil.
NO_BOON = re.compile(r"^no ([^()]+?) boon\b")
# "Your firelash deals 100% increased damage", "Your psionics shatter ability deals 500% increased damage", "Your draconic blast
# ability does 25% more damage": the words before the verb name the ability.
ABILITY_BOOST = re.compile(r"\byour ([a-z][a-z ,]*?) (?:abilit(?:y|ies) )?(?:now )?(?:deals?|does) (\d+)% (?:increased |bonus |more |additional )?damage")
ABILITY_STOP = {"your", "ability", "abilities", "and", "the", "basic", "attacks", "attack"}


def ability_map(data):
    """{class: {boon: {"picks": [...], "boost": pct or None}}}. A proc boon from the round's own skip reason ("gust: no Evocation of Air
    boon", basher/002); a boon that adds damage to one ability from its text, matched to the pick names of that class, else to a command
    word that only one pick of the class sends."""
    cls = {w["id"]: w["class"] for w in data["wades"]}
    out = collections.defaultdict(dict)
    for s in data.get("skips") or []:
        m = NO_BOON.match(s["why"] or "")
        c = cls.get(s["wade"])
        if m and c and s["sys"] == "basher":
            row = out[c].setdefault(m.group(1), {"picks": [], "boost": None})
            if s["name"] not in row["picks"]:
                row["picks"].append(s["name"])
    names, words = collections.defaultdict(set), collections.defaultdict(lambda: collections.defaultdict(set))
    for d in data.get("decisions") or []:
        c = cls.get(d["wade"])
        if c and d["sys"] == "basher" and d["kind"] == "pick":
            names[c].add(d["what"])
            for word in re.findall(r"[a-z]{4,}", (d.get("sent") or "").lower()):
                words[c][word].add(d["what"])
    for b in data["library"]:
        m = ABILITY_BOOST.search((b["description"] or "").lower())
        if not m:
            continue
        said = [x for x in re.findall(r"[a-z]+", m.group(1)) if x not in ABILITY_STOP]
        for c in names:
            hit = sorted(p for p in names[c] if p and all(x in said for x in p.split()))
            if not hit:
                hit = sorted({next(iter(words[c][x])) for x in said if len(words[c].get(x, ())) == 1})
            if hit:
                out[c].setdefault(b["boon"], {"picks": hit, "boost": int(m.group(2))})
    return {c: v for c, v in out.items()}


def abilities(data):
    """Per class and pick (the basher round, `decisions`): uses a ripple (all ripples with decision rows, and those where its boon was
    held), uses a minute, its share of the rounds that picked; with our hits recorded (table picks): attacks, its share of the damage
    that we dealt, damage an attack. And per boon of `ability_map`: the picks it changes, with the same numbers.
    A USE is one D record that picked it. Its R repeats are rounds that decided the same again (each prompt while the queued command
    waits for equilibrium), not new uses: they count in the share of rounds only. The attacks of `picks` are the true count once our
    hits are recorded."""
    _, rip = recorded(data)
    cls = {w["id"]: w["class"] for w in data["wades"]}
    rounds = collections.defaultdict(collections.Counter)     # (wade, ripple) -> pick -> rounds
    uses = collections.defaultdict(collections.Counter)       # (wade, ripple) -> pick -> D records
    seen = set()
    for d in data.get("decisions") or []:
        k = (d["wade"], d["ripple"])
        if k in rip:
            seen.add(k)
            if d["sys"] == "basher" and d["kind"] == "pick":
                rounds[k][d["what"]] += d["n"]
                uses[k][d["what"]] += 1
    outs, _ = recorded(data)
    hits = collections.defaultdict(lambda: [0, 0, 0])          # (class, pick) -> attacks, damage, crits
    for p in data.get("picks") or []:
        if (p["wade"], p["ripple"]) in outs:
            h = hits[(cls.get(p["wade"]), p["pick"])]
            h[0], h[1], h[2] = h[0] + p["atk"], h[1] + p["dmg"], h[2] + p["crit"]
    dealt, nout = collections.Counter(), collections.Counter()
    for k, o in outs.items():
        dealt[cls.get(k[0])] += o["dmg"] + o["passive"]
        nout[cls.get(k[0])] += 1
    cells = boon_cells(data)
    amap = ability_map(data)
    out = {}
    for c in sorted({cls[k[0]] for k in seen if cls.get(k[0])}):
        keys = [k for k in seen if cls.get(k[0]) == c]
        total = sum(sum(rounds[k].values()) for k in keys)
        mins = sum(rip[k]["sec"] for k in keys) / 60
        picks = {}
        for p in sorted({p for k in keys for p in rounds[k]} | {p for b in amap.get(c, {}).values() for p in b["picks"]}):
            n, r = sum(uses[k][p] for k in keys), sum(rounds[k][p] for k in keys)
            h = hits.get((c, p))
            picks[p] = {"ripples": len(keys), "per_ripple": n / len(keys), "per_min": n / mins if mins else None,
                        "uses": n, "rounds": r / total if total else 0.0, "atk": h[0] if h else 0, "recorded": nout[c],
                        "share": h[1] / dealt[c] if h and dealt[c] else None, "per_use": h[1] / h[0] if h and h[0] else None}
        boons = {}
        for b, info in amap.get(c, {}).items():
            held = [k for k in keys if k in cells.get(b, ())]
            n = sum(uses[k][p] for k in held for p in info["picks"])
            sec = sum(rip[k]["sec"] for k in held)
            rec = [h for h in (hits.get((c, p)) for p in info["picks"]) if h]
            share = sum(h[1] for h in rec) / dealt[c] if rec and dealt[c] else None
            boons[b] = {"picks": info["picks"], "boost": info["boost"], "held": len(held), "ripples": len(keys), "uses": n,
                        "per_ripple": n / len(held) if held else None, "per_min": n * 60 / sec if sec else None,
                        "share": share, "recorded": nout[c]}
        out[c] = {"ripples": len(keys), "minutes": mins, "rounds": total, "picks": picks, "boons": boons}
    return out


# --------------------------------------------------------------------------- proc boons: how often did it fire, in how many attacks
# A boon that fires by chance on an attack, a crit or a kill. The ones whose line has a trigger are counted by the client (020
# R.PROC_LINES, `out.procs`); a key with "/" is a line that two boons print. PROC_COUNTED is the same list (test_wade_analysis checks
# it against 020): a counted boon with no proc in a ripple fired 0 times; any other proc boon has no count at all.
BOON_LINES = {
    'Legacy': {"trigger": 'denizen_attacks_misc_lines/021', "kind": 'proc'},
    'Necrotic Aura': {"trigger": 'denizen_attacks_misc_lines/024', "kind": 'proc'},
    'Cleave/Hammer and Nail': {"trigger": 'denizen_attacks_misc_lines/026', "kind": 'proc'},
    'Sharp Mind': {"trigger": 'highlighting/040', "kind": 'proc'},
    'Full Mettle Alchemist': {"trigger": 'highlighting/047', "kind": 'proc'},
    'Timequake': {"trigger": 'highlighting/048', "kind": 'proc'},
    "Baron's Bro": {"trigger": 'highlighting/057', "kind": 'proc'},
    'The Human Spirit': {"trigger": 'highlighting/058', "kind": 'proc'},
    'Evocation of Fire': {"trigger": 'magi_offense_tracking/020', "kind": 'proc'},
    'Evocation of Earth': {"trigger": 'magi_offense_tracking/027', "kind": 'proc'},
    'Master of Four': {"trigger": 'magi_offense_tracking/032', "kind": 'proc'},
    'Searing Light': {"trigger": 'mnemosyne/088', "kind": 'proc'},
    'Fae-Lapse': {"trigger": 'highlighting/078', "kind": 'proc'},
    'Oracle': {"trigger": 'highlighting/079', "kind": 'dodge'},
    "Sohtanate's Suffering": {"trigger": 'highlighting/080', "kind": 'focus'},
    'Revel in Slaughter': {"trigger": 'mnemosyne/132', "kind": 'kill'},
    'Master of Harmony': {"trigger": 'mnemosyne/133', "kind": 'kill'},
    'Tireless': {"trigger": 'mnemosyne/134', "kind": 'kill'},
    'Expansive Mind': {"trigger": 'mnemosyne/135', "kind": 'kill'},
    'Bodybuilder': {"trigger": 'mnemosyne/136', "kind": 'kill'},
    'Rage-Fuelled': {"trigger": 'mnemosyne/137', "kind": 'kill'},
    'Shattered Glass': {"trigger": 'mnemosyne/138', "kind": 'kill'},
    'Dulled Senses': {"trigger": 'mnemosyne/139', "kind": 'ripple'},
    'Miracle': {"trigger": 'mnemosyne/140', "kind": 'cure'},
    "Ankh's Blessing": {"trigger": 'mnemosyne/141', "kind": 'ripple'},
}
PROC_COUNTED = tuple(b for b, row in BOON_LINES.items() if row["kind"] == "proc")
DODGE_COUNTED = tuple(b for b, row in BOON_LINES.items() if row["kind"] == "dodge")
FOCUS_COUNTED = tuple(b for b, row in BOON_LINES.items() if row["kind"] == "focus")
LINE_COUNTED = tuple(b for b, row in BOON_LINES.items()
                     if row["kind"] in ("kill", "cure", "ripple") and b != "Revel in Slaughter")
# Proc boons with no filed raw line (020 R.PROC_UNCAPTURED): never counted, even from
# an older record that names them. Listed explicitly so the report can say "no count".
PROC_UNCAPTURED = ("Evocation of Water", "Evocation of Air", "Necrotic Aura", "Full Mettle Alchemist", "Timequake")
COUNTED = {b for key in PROC_COUNTED for b in key.split("/")}
# The lines of these boons come from the trigger folder "Denizen Attacks / Misc Lines", which is on only while the basher is (020
# R.PROC_LINES): their base is the attacks made with the basher on, `atk - nb`.
FOLDER_GATED = {"Legacy", "Necrotic Aura", "Cleave", "Hammer and Nail"}
# PROC_TEXT and NOT_PROC are also 014 M.procLike (the screen's "its proc line is not captured").
PROC_TEXT = re.compile(r"\bchance\b|\bcleaves?\b|splash damage|another random denizen")
NOT_PROC = re.compile(r"critical strike chance|critical chance|chance to critically strike|chance to dodge|to fully miss|reroll")
CRIT_GATED = re.compile(r"critically strike|critical strikes")


def proc_terms(text):
    """(stated chance in %, or None; cooldown in seconds, or None; gated by a crit?) from a boon's text."""
    low = (text or "").lower()
    m = re.search(r"(\d+)% chance", low)
    cd = re.search(r"once every (\d+) seconds|only occur every (\d+) seconds|(\d+) seconds? cooldown|(\d+) seconds cooldown", low)
    return (int(m.group(1)) if m else None, int(next(g for g in cd.groups() if g)) if cd else None, bool(CRIT_GATED.search(low)))


def procs(data):
    """Per class and proc boon, over the recorded ripples in which we held it: proc lines, attacks, crit attacks, the rate per 100
    attacks (per 100 crits for a boon that only a crit can fire), procs a minute (of ripple time), and the chance and the cooldown
    that its text states. A cooldown caps the rate: a 5 s cooldown at 1.5 s attacks caps a 5% chance below 5%. `counted` is False for
    a proc boon whose line has no trigger (its procs are 0 because nothing counts them)."""
    outs, rip = recorded(data)
    cls = {w["id"]: w["class"] for w in data["wades"]}
    text = {b["boon"]: b["description"] or "" for b in data["library"]}
    cells = boon_cells(data)
    held = collections.defaultdict(set)
    for name, cs in cells.items():
        for cell in cs:
            held[cell].add(name)
    fired = collections.defaultdict(collections.Counter)      # (wade, ripple) -> boon -> procs
    named = set()
    for k, o in outs.items():
        for key, n in json.loads(o.get("procs") or "{}").items():
            if key in BOON_LINES and BOON_LINES[key]["kind"] != "proc":
                continue
            names = key.split("/")
            named.update(names)
            who = [b for b in names if b in held[k]] or names
            fired[k][who[0]] += n
    out = collections.defaultdict(dict)
    for c in sorted({cls[k[0]] for k in outs if cls.get(k[0])}):
        boons = {b for k in outs if cls.get(k[0]) == c for b in held[k]
                 if (b not in BOON_LINES or BOON_LINES[b]["kind"] == "proc")
                 and (b in named or b in COUNTED or b in PROC_UNCAPTURED
                      or (PROC_TEXT.search(text.get(b, "").lower()) and not NOT_PROC.search(text.get(b, "").lower())))}
        for b in sorted(boons):
            keys = [k for k in outs if cls.get(k[0]) == c and b in held[k]]
            n, crit = sum(fired[k][b] for k in keys), sum(outs[k]["crit"] for k in keys)
            atk = sum(outs[k]["atk"] - ((outs[k].get("nb") or 0) if b in FOLDER_GATED else 0) for k in keys)
            mins = sum(rip[k]["sec"] for k in keys) / 60
            chance, cooldown, gated = proc_terms(text.get(b))
            per = crit if gated else atk
            out[c][b] = {"ripples": len(keys), "procs": n, "atk": atk, "crit": crit, "gated": gated, "rate": n / per if per else None,
                         "per_min": n / mins if mins else None, "chance": chance, "cooldown": cooldown,
                         "counted": (b in COUNTED or b in named) and b not in PROC_UNCAPTURED}
    return dict(out)


def boon_lines(data):
    """Individual kill/cure/ripple lines, over complete counted ripples held.

    Counters are seeded at GO only for held boons. An absent key means unrecorded,
    never zero. These lines need no attack cost line. Partial ripples are excluded.
    """
    cls = {w["id"]: w["class"] for w in data["wades"]}
    rip = {(r["wade"], r["ripple"]): r for r in data["ripples"] if r["sec"] and not r["partial"]}
    counted = {(o["wade"], o["ripple"]): json.loads(o.get("procs") or "{}") for o in data.get("offence") or []}
    held = boon_cells(data)
    out = collections.defaultdict(dict)
    for boon in LINE_COUNTED:
        cells = [k for k in held.get(boon, ()) if k in rip and boon in counted.get(k, {})]
        for c in sorted({cls[k[0]] for k in cells if cls.get(k[0])}):
            keys = [k for k in cells if cls.get(k[0]) == c]
            n = sum(counted[k][boon] for k in keys)
            kills = sum(rip[k].get("kills") or 0 for k in keys)
            out[c][boon] = {"kind": BOON_LINES[boon]["kind"], "lines": n, "ripples": len(keys),
                            "kills": kills, "rate": n / len(keys), "kills_per_ripple": kills / len(keys),
                            "probable": boon == "Ankh's Blessing"}
    return dict(out)


def dodges(data):
    """Per class and dodge boon (DODGE_COUNTED), over the ripples in which we held it that a client with the counter recorded: the
    attacks it stopped (`dodge`), the hits that landed (the ripple's `hits` rows, every "Health lost:" line with damage), the attacks
    against us (stopped + landed) and the share that it stopped. The base is all landed damage events, a burn tick too: the rate is a
    floor of the true share. A ripple with no `dodge` (an older client) is left out, not counted as 0."""
    cls = {w["id"]: w["class"] for w in data["wades"]}
    rip = {(r["wade"], r["ripple"]): r for r in data["ripples"]
           if r["sec"] and not r["partial"] and r.get("dodge") is not None}
    landed = collections.Counter()
    for h in data["hits"]:
        landed[(h["wade"], h["ripple"])] += h["n"] or 0
    held = collections.defaultdict(set)
    for name, cs in boon_cells(data).items():
        for cell in cs:
            held[cell].add(name)
    text = {b["boon"]: b["description"] or "" for b in data["library"]}
    out = collections.defaultdict(dict)
    for b in DODGE_COUNTED:
        for c in sorted({cls[k[0]] for k in rip if cls.get(k[0]) and b in held[k]}):
            keys = [k for k in rip if cls.get(k[0]) == c and b in held[k]]
            n, hit = sum(rip[k]["dodge"] for k in keys), sum(landed[k] for k in keys)
            chance, _, _ = proc_terms(text.get(b))
            out[c][b] = {"ripples": len(keys), "dodges": n, "landed": hit, "against": n + hit, "chance": chance,
                         "rate": n / (n + hit) if n + hit else None}
    return dict(out)


REVEL_BOON = "Revel in Slaughter"


def revel_rates(data):
    """Paired cures per class and wade, over fully counted ripples held. The landed total uses exactly the same ripples.

    A zero counter is data; a missing counter, partial ripple or mixed-version ripple is not. The time match is an estimate of
    attribution (020 REVEL_WINDOW), so `none` means an unpaired line and can include a missed cure. Affliction shares count
    distinct ripples with a paired cure, not removes divided by ripples. Immunities' stopped afflictions are not landed.
    """
    cls = {w["id"]: w["class"] for w in data["wades"]}
    held = boon_cells(data).get(REVEL_BOON, set())
    rip = {(r["wade"], r["ripple"]): r for r in data["ripples"]
           if r["sec"] and not r["partial"] and (r["wade"], r["ripple"]) in held
           and all(r.get("revel_" + k) is not None for k in ("lines", "cured", "none"))}
    landed = collections.Counter()
    for a in data["affs"]:
        landed[(a["wade"], a["ripple"])] += a["landed"] or 0
    affs = collections.defaultdict(collections.Counter)
    for a in data.get("revel") or []:
        affs[(a["wade"], a["ripple"])][a["aff"]] += a["n"]

    def total(keys):
        row = {k: sum(rip[cell]["revel_" + k] for cell in keys) for k in ("lines", "cured", "none")}
        row.update(ripples=len(keys), wades=len({k[0] for k in keys}), landed=sum(landed[k] for k in keys))
        row["kills"] = sum(rip[k].get("kills") or 0 for k in keys)
        row["rate"] = row["cured"] / len(keys)
        row["share"] = row["cured"] / row["landed"] if row["landed"] else None
        n, seen = collections.Counter(), collections.Counter()
        for k in keys:
            n.update(affs[k])
            seen.update(a for a, count in affs[k].items() if count > 0)
        row["affs"] = [{"aff": a, "n": count, "ripples": seen[a], "share": seen[a] / len(keys)}
                       for a, count in sorted(n.items(), key=lambda item: (-item[1], item[0])) if count > 0]
        return row

    out = {}
    for c in sorted({cls[k[0]] for k in rip if cls.get(k[0])}):
        keys = [k for k in rip if cls.get(k[0]) == c]
        row = total(keys)
        row["by_wade"] = [dict(total([k for k in keys if k[0] == w]), wade=w) for w in sorted({k[0] for k in keys})]
        out[c] = row
    return out


def focus_rates(data):
    """Per class: how often we FOCUS (`focus` of the ripple, 020 balances/009) and, in the ripples in which we held a FOCUS_COUNTED
    boon, how many extra cures it gave (`focusx`, highlighting/080). Over the ripples that a client with the counter recorded: an
    older ripple (focus null) is left out, not counted as 0. The first row is the class: ripples, wades, focus, rate (FOCUS a ripple);
    `boons` has one row for each boon: the ripples that held it, their FOCUS, the extra cures."""
    cls = {w["id"]: w["class"] for w in data["wades"]}
    rip = {(r["wade"], r["ripple"]): r for r in data["ripples"]
           if r["sec"] and not r["partial"] and r.get("focus") is not None}
    held = collections.defaultdict(set)
    for name, cs in boon_cells(data).items():
        for cell in cs:
            held[cell].add(name)
    out = {}
    for c in sorted({cls[k[0]] for k in rip if cls.get(k[0])}):
        keys = [k for k in rip if cls.get(k[0]) == c]
        n, f = len(keys), sum(rip[k]["focus"] for k in keys)
        row = {"ripples": n, "wades": len({k[0] for k in keys}), "focus": f, "rate": f / n, "boons": {}}
        for b in FOCUS_COUNTED:
            hk = [k for k in keys if b in held[k]]
            row["boons"][b] = {"ripples": len(hk), "focus": sum(rip[k]["focus"] for k in hk),
                               "extra": sum(rip[k].get("focusx") or 0 for k in hk)}
        out[c] = row
    return out


# What a shield pick is in the decision log (sys, what). The Maran card has no decision row, so it is not counted here.
SHIELD_PICKS = {("basher", "shield"), ("basher", "bloodshield"), ("danger", "last stand"), ("danger", "shield-safe stand")}


# Affixes under which the basher refuses a shield by design (basher/001 ataxiaBasher_bravado, ataxiaBasher_tattoosDead).
NO_SHIELD_AFFIXES = ("bravado", "rimewrought")


def shield_rates(data):
    """Per class: how often we use a shield. A cell is a (wade, ripple) with at least one decision row; `ripples` counts the cells,
    `wades` the distinct wades, `used` the cells with a pick in SHIELD_PICKS (once per cell, however many picks), `rate` = used /
    ripples. The Maran card has no decision row, so it is not counted. A boon that takes shields away (Reckless Rage) is charged by
    this rate (014 W.shieldsLostPerShare).
    Left out: a cell with no started ripple row; a whole wade whose started ripples have a gap between its first and last decision ripple
    (wade_db.join_decisions folds the decisions of an unrecorded ripple into the latest recorded one); and the cells in which the
    basher refuses a shield by design (Reckless Rage held, an affix of NO_SHIELD_AFFIXES), since there no shield could be used."""
    cls = {w["id"]: w["class"] for w in data["wades"]}
    recorded = collections.defaultdict(set)
    for r in data.get("ripples") or []:
        if r.get("started"):     # a row with no start gets no decisions: join_decisions folds them into the ripple before it
            recorded[r["wade"]].add(r["ripple"])
    span = collections.defaultdict(list)
    for d in data.get("decisions") or []:
        span[d["wade"]].append(d["ripple"])
    gappy = {w for w, rs in span.items() if any(n not in recorded[w] for n in range(min(rs), max(rs) + 1))}
    refused = set(boon_cells(data).get("Reckless Rage", ()))
    for a in data.get("affixes") or []:
        if (a["affix"] or "").lower() in NO_SHIELD_AFFIXES:
            refused.add((a["wade"], a["ripple"]))
    cells, used = set(), set()
    for d in data.get("decisions") or []:
        if not cls.get(d["wade"]) or d["wade"] in gappy:
            continue
        cell = (d["wade"], d["ripple"])
        if cell in refused or d["ripple"] not in recorded[d["wade"]]:
            continue
        cells.add(cell)
        if d["kind"] == "pick" and (d["sys"], d["what"]) in SHIELD_PICKS:
            used.add(cell)
    out = {}
    for c in sorted({cls[k[0]] for k in cells}):
        keys = [k for k in cells if cls[k[0]] == c]
        u = sum(1 for k in keys if k in used)
        out[c] = {"ripples": len(keys), "wades": len({k[0] for k in keys}), "used": u, "rate": u / len(keys)}
    return out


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


# --------------------------------------------------------------------------- the boon bands trial (014, docs/plans/boon-bands.md)
TRIAL_CHECKS = (40, 80)    # the plan's looks: at 40 and 80 trial wades, at least TRIAL_SIDE a side
TRIAL_SIDE = 15
TRIAL_DRAWS = 2000


def _boot(on, off, stat, draws=TRIAL_DRAWS, seed=7):
    """95% interval of stat(on) - stat(off), resampling the wades of each arm (deterministic seed)."""
    import random
    rnd = random.Random(seed)
    out = []
    for _ in range(draws):
        a = [rnd.choice(on) for _ in on]
        b = [rnd.choice(off) for _ in off]
        x, y = stat(a), stat(b)
        if x is not None and y is not None:
            out.append(x - y)
    if not out:
        return None
    out.sort()
    return out[int(0.025 * len(out))], out[min(len(out) - 1, int(0.975 * len(out)))]


def band_trial(data):
    """The live trial of the boon bands: the wades whose arm the advisor drew (band_how = trial), closed ones only.
    Per arm: wades, ripples faced, ends (lost, or a marked quit: end_reason "left"), ends per 100 ripples, quit share; the override
    rate on screens whose two RECOMMENDs differ (no pick of the screen is the arm's own RECOMMEND; a screen with no clean pick on
    either side, or one judged under a setting, is left out). on - off with a bootstrap over wades. The last ripple of a quit
    counts as faced: a WADE LEAVE in ripple 1 is one end in one ripple, not one end in none (review of vNEXT).
    `stop`: True when a look finds an interval wholly above 0 (the plan: later draws go off). A look is the FIRST 40 (or 80) trial
    wades by their start, TRIAL_SIDE a side, with its own intervals (`look_*_ci`); the other intervals are the running numbers."""
    wades = [w for w in data["wades"] if w.get("band_how") == "trial" and w.get("band_arm") is not None and closed(w)]
    wades.sort(key=lambda w: (w["started"] if w.get("started") is not None else 0, w["id"]))   # the look takes the FIRST wades
    taken = collections.defaultdict(set)       # a screen with "Claim another boon." has more than one pick
    for o in data["offers"]:
        if o["taken"]:
            taken[(o["wade"], o["screen"])].add(o["boon"])
    rows = {}
    for w in wades:
        quit = w["end_reason"] == "left"
        faced = sum(1 for r in range(w["first_ripple"] or 1, (w["last_ripple"] or 0) + 1) if stood(w, r) or (quit and r == w["last_ripple"]))
        end = int(lost(w, w["last_ripple"]) or quit)
        rows[w["id"]] = {"arm": w["band_arm"], "faced": faced, "end": end, "quit": int(quit), "diff": 0, "over": 0}
    for s in data.get("band_screens") or []:
        x = rows.get(s["wade"])
        if not x or s.get("how") != "trial" or s["band_top"] is None or s["today_top"] is None or s["band_top"] == s["today_top"]:
            continue
        picks = taken.get((s["wade"], s["screen"]))
        if not picks:
            continue
        mine = s["band_top"] if s["arm"] else s["today_top"]
        x["diff"] += 1
        x["over"] += int(mine not in picks)
    on = [x for x in rows.values() if x["arm"] == 1]
    off = [x for x in rows.values() if x["arm"] == 0]

    def per100(xs):
        f = sum(x["faced"] for x in xs)
        return 100.0 * sum(x["end"] for x in xs) / f if f else None

    def over(xs):
        d = sum(x["diff"] for x in xs)
        return sum(x["over"] for x in xs) / d if d else None

    def side(xs):
        return {"wades": len(xs), "ripples": sum(x["faced"] for x in xs), "ends": sum(x["end"] for x in xs),
                "quits": sum(x["quit"] for x in xs), "per100": per100(xs), "diff_screens": sum(x["diff"] for x in xs), "override": over(xs)}
    out = {"on": side(on), "off": side(off), "n": len(rows)}
    both = on and off
    out["per100_diff"] = (per100(on) - per100(off)) if both and per100(on) is not None and per100(off) is not None else None
    out["per100_ci"] = _boot(on, off, per100) if both else None
    out["override_diff"] = (over(on) - over(off)) if both and over(on) is not None and over(off) is not None else None
    out["override_ci"] = _boot(on, off, over) if both else None
    # EVERY LOOK IS ONE FIXED SAMPLE (reviews of v4.7.644 and of e183acac): a look is the first 40 (or 80) trial wades by their
    # start, never all of them (with all wades each run of the 15-minute task peeked again at a growing sample), and EVERY look that
    # the count has reached is evaluated, so a stop at 40 does not vanish when the 80th wade comes. The intervals above are the
    # running numbers (shown). `stop`: any reached look stops; `stop_look`: the first one that did; `look`: the largest evaluated.
    ordered = list(rows.values())              # `rows` was filled in the order of the wades' start
    looks = []
    for c in TRIAL_CHECKS:
        if len(ordered) < c:
            continue
        on1 = [x for x in ordered[:c] if x["arm"] == 1]
        off1 = [x for x in ordered[:c] if x["arm"] == 0]
        if min(len(on1), len(off1)) < TRIAL_SIDE:
            continue
        p_ci, o_ci = _boot(on1, off1, per100), _boot(on1, off1, over)
        looks.append({"look": c, "per100_ci": p_ci, "override_ci": o_ci,
                      "stop": any(ci is not None and ci[0] > 0 for ci in (p_ci, o_ci))})
    out["looks"] = looks
    out["look"] = looks[-1]["look"] if looks else 0
    out["look_per100_ci"] = looks[-1]["per100_ci"] if looks else None
    out["look_override_ci"] = looks[-1]["override_ci"] if looks else None
    stops = [x["look"] for x in looks if x["stop"]]
    out["stop"] = bool(stops)
    out["stop_look"] = stops[0] if stops else None
    return out


def resource_pools(data):
    """Current-season complete sampled ripples, by class and pool. Percentages are percentage points of a full pool.

    Tireless is a hypothetical capacity at the last pre-kill prompt, whether held or not. Missing kill samples never
    become zero refill. Per-ripple refill uses only ripples with all kills sampled; per-kill uses sampled kills.
    """
    ripples = {(r["wade"], r["ripple"]): r for r in data["ripples"]}
    groups = collections.defaultdict(list)
    for r in data.get("resources", []):
        rip = ripples.get((r["wade"], r["ripple"]))
        if rip and (rip.get("combat") or 0) <= 0 and (rip.get("kills") or 0) <= 0:
            continue  # GO followed by a pause/leave without fighting is not a pool observation.
        if rip and not rip.get("partial") and r.get("complete") and r.get("minpct") is not None and r.get("class"):
            groups[(class_name(r["class"]), r["pool"])].append(r)
    out = {}
    for (cls, pool), rows in sorted(groups.items()):
        n = len(rows)
        p = {"ripples": n, "wades": len({r["wade"] for r in rows}), "below_share": sum(bool(r["low"]) for r in rows) / n,
             "median_min": median([r["minpct"] for r in rows]), "below90_per_ripple": sum(r["below90"] for r in rows) / n,
             "median_below90": median([r["below90"] for r in rows])}
        if pool in ("wp", "ep"):
            sampled = [r for r in rows if r["refill_kills"] and r["useful"] is not None]
            full = [r for r in rows if r["refill_kills"] == r["kill_count"] and r["useful"] is not None]
            kills = sum(r["refill_kills"] for r in sampled)
            useful = sum(r["useful"] for r in sampled)
            potential = 2 * kills  # 010_Boon_Seed.lua: Tireless restores 2% of each pool per kill
            per_kill = useful / kills if kills else None
            p.update({"refill_kills": kills, "refill_ripples": len(full), "useful": useful,
                      "potential": potential, "waste": potential - useful, "useful_per_kill": per_kill,
                      "potential_per_kill": 2 if kills else None, "waste_per_kill": 2 - per_kill if kills else None,
                      "waste_share": (potential - useful) / potential if potential else None,
                      "useful_per_ripple": sum(r["useful"] for r in full) / len(full) if full else None,
                      "potential_per_ripple": sum(2 * r["kill_count"] for r in full) / len(full) if full else None,
                      "waste_per_ripple": sum(2 * r["kill_count"] - r["useful"] for r in full) / len(full) if full else None})
        else:
            kills = sum(r["kill_samples"] or 0 for r in rows)
            p.update({"kill_samples": kills, "deficit_per_kill": sum(r["deficit"] or 0 for r in rows) / kills if kills else None})
        out.setdefault(cls, {})[pool] = p
    return out


STAT_WORDS = r"strength|dexterity|constitution|intelligence"


def stat_points(text):
    """Signed stat amounts stated in the seed, including multi-stat sentences. No pool conversion formula."""
    low, out = (text or "").lower(), {}
    for match in re.finditer(r"(?:\+|(?:gain|grants(?: you)?|additional)\s+)(\d+)\s+(?:points? of |additional )?(" + STAT_WORDS + r")(?: and (" + STAT_WORDS + r"))?", low):
        for stat in match.groups()[1:]:
            if stat:
                out[stat] = int(match[1])
    for pattern in (r"increases your ([a-z ,]+?) by (?:an additional )?(\d+)",
                    r"your ([a-z ,]+?) (?:is|are each) increased by (\d+)"):
        for names, amount in re.findall(pattern, low):
            for stat in re.findall(STAT_WORDS, names):
                out[stat] = int(amount)
    for stat, amount in re.findall(r"(" + STAT_WORDS + r") is reduced by (\d+)", low):
        out[stat] = -int(amount)
    return out


def stat_boons():
    """Read stat gains and losses from 010, including conditional/multi-stat boons and echo wording."""
    seed = Path(__file__).resolve().parents[1] / "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/010_Boon_Seed.lua"
    out = {}
    for name, body in re.findall(r'\["([^"\n]+)"\]\s*=\s*\{([^\n]+)\}', seed.read_text(encoding="utf-8")):
        desc = re.search(r'description = "([^"]+)"', body)
        points = stat_points(desc[1]) if desc else {}
        if points:
            echo = re.search(r'echo = "([^"]+)"', body)
            out[name] = {"stats": points, "echo_stats": stat_points(echo[1]) if echo else {}}
    return out


def stat_pool_claims(data):
    """Changes observed within 2 s of confirmation. Association with a claim, not an isolated causal stat formula.

    Cape changes and other max-pool effects can share that window. HELP 4.20 maps constitution to health/endurance,
    intelligence to mana. Each pool uses its own signed stat delta. Echo wording replaces the base wording.
    """
    catalogue, groups = stat_boons(), collections.defaultdict(lambda: collections.defaultdict(list))
    for r in data.get("claim_pools", []):
        if r.get("reason") or r.get("dt") is None or not 0 <= r["dt"] <= 2:
            continue
        if r.get("t") is None or r.get("before_t") is None or not 0 <= r["t"] - r["before_t"] <= 2:
            continue
        raw = r.get("boon") or ""
        name = re.sub(r"^\(ECHO\)\s*", "", raw, flags=re.I)
        boon = catalogue.get(name)
        if not boon or not r.get("class"):
            continue
        points = boon["stats"]
        if raw != name:
            points = {s: v - points.get(s, 0) for s, v in boon["echo_stats"].items()}
        before, after = json.loads(r["before_json"]), json.loads(r["after_json"])
        for pool, stat in (("maxhp", "constitution"), ("maxep", "constitution"), ("maxmp", "intelligence")):
            amount = points.get(stat, 0)
            if not abs(amount) > 0:
                continue  # Strength/dexterity and unchanged echo stats have no pool sample.
            a, b = before.get(pool), after.get(pool)
            if isinstance(a, (int, float)) and isinstance(b, (int, float)) and a > 0 and b > 0 and math.isfinite(a) and math.isfinite(b):
                groups[(class_name(r["class"]), name)][pool].append((b - a) / amount)
    out = {}
    for (cls, name), pools in sorted(groups.items()):
        out.setdefault(cls, {})[name] = {"stats": catalogue[name]["stats"],
                                       "pools": {p: {"per_point": median(values), "claims": len(values)} for p, values in sorted(pools.items())}}
    return out


def advisor_usage(data):
    """Class-specific inputs for 014. No causal effect is claimed by a held/unheld comparison.

    A hit record is required for hit means (absence is unknown, never zero). Denial pairs
    those cells with complete outgoing records. Wall exits require an arrival in the funnel
    after a wall-mode pull; a retry of the same re-entry is not another follower sample.
    Escape denominators are complete ripples with swarm decision coverage, not all historical
    ripples. Offer rates count distinct screens, not rows or picks. Open wades cannot supply
    a final depth, so remaining-ripple means use closed wades that reached that ripple.
    """
    classes = {w["id"]: w.get("class") for w in data["wades"]}
    cells = boon_cells(data)
    outs, ripples = recorded(data)
    hits = collections.Counter()
    for h in data["hits"]:
        key = h["wade"], h["ripple"]
        if key in ripples and h.get("n") is not None:
            hits[key] += h["n"]
    screens = collections.defaultdict(set)
    for offer in data["offers"]:
        screens[offer["wade"], offer["ripple"], offer["screen"]].add(offer["boon"])
    decisions = sorted((d for d in data.get("decisions", []) if d["sys"] == "swarm"
                        and (d["wade"], d["ripple"]) in ripples), key=lambda d: (d["wade"], d["ripple"], d["t"]))
    coverage = {(d["wade"], d["ripple"]) for d in decisions}
    walls, followers = collections.Counter(), collections.defaultdict(list)
    pending, arrived = {}, {}
    for d in decisions:
        if d["kind"] != "pick":
            continue
        key = d["wade"], d["ripple"]
        what, why = d["what"], d.get("why") or ""
        if what in ("pull", "pull and wall", "hit and run"):
            pending[key] = what == "pull and wall" or "wall the door" in why.lower()
            arrived.pop(key, None)
        elif what == "escape plain":
            pending[key] = False
        elif what == "funnel":
            if key in pending:
                walls[key] += int(pending.pop(key))
            arrived[key] = True
        match = re.search(r"trickle over \(peak followers: (\d+)\)", why)
        if match and arrived.pop(key, False):
            followers[key].append(int(match[1]))
    stat_names = stat_boons()
    out = {}
    for cls in sorted({c for c in classes.values() if c}):
        own = lambda k: classes.get(k[0]) == cls
        paired = [k for k in outs if own(k) and k in hits]
        atk = sum(outs[k]["atk"] for k in paired)
        fight_keys = [k for k in paired if outs[k].get("fight") is not None and outs[k]["fight"] > 0 and outs[k]["atk"] > 0]
        timed_atk = sum(outs[k]["atk"] for k in fight_keys)
        held = [k for k in paired if k in cells.get("Fae-Lapse", set()) and outs[k].get("procs") is not None]
        denial = {"n": len(paired), "atk": atk / len(paired) if paired else None,
                  "hits": sum(hits[k] for k in paired) / len(paired) if paired else None,
                  "interval": sum(outs[k]["fight"] for k in fight_keys) / timed_atk if timed_atk else None,
                  "held_n": len(held), "held_atk": sum(outs[k]["atk"] for k in held),
                  "held_hits": sum(hits[k] for k in held),
                  "held_procs": sum(json.loads(outs[k]["procs"] or "{}").get("Fae-Lapse", 0) for k in held)}
        stat_hits = {}
        for name in stat_names:
            groups = {}
            for flag, label in ((True, "with"), (False, "without")):
                keys = [k for k in hits if own(k) and (k in cells.get(name, set())) == flag]
                groups[label] = {"n": len(keys), "hits": sum(hits[k] for k in keys)}
            stat_hits[name] = groups
        escape = {}
        for flag, label in ((True, "with"), (False, "without")):
            keys = [k for k in coverage if own(k) and (k in cells.get("Maklak's Promise", set())) == flag]
            peaks = [n for k in keys for n in followers[k]]
            escape[label] = {"n": len(keys), "walls": sum(walls[k] for k in keys),
                             "exits": len(peaks), "followers": sum(peaks)}
        own_screens = {k: v for k, v in screens.items() if own(k)}
        selected = own_screens if len(own_screens) >= 500 else screens
        offers = collections.Counter(name for names in selected.values() for name in names)
        remaining = collections.defaultdict(list)
        for w in data["wades"]:
            if w.get("class") == cls and closed(w):
                for ripple in range(max(1, w.get("first_ripple") or 1), w["last_ripple"] + 1):
                    remaining[str(ripple)].append(w["last_ripple"] - ripple)
        combo = {"screens": len(selected), "offers": dict(offers), "basis": cls if len(own_screens) >= 500 else "all classes",
                 "remaining": {r: sum(ns) / len(ns) for r, ns in remaining.items()}}
        damage_data = {"wades": [dict(w, maxhp=w.get("maxhp")) for w in data["wades"] if w.get("class") == cls],
                       "hits": [h for h in data["hits"] if own((h["wade"], h["ripple"]))
                                and (h["wade"], h["ripple"]) in ripples and h.get("total") is not None and h.get("kind")]}
        out[cls] = {"denial": denial, "stat_hits": stat_hits, "escape": escape, "combo": combo,
                    "damage": damage_types(damage_data)}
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
            "damage": dmg, "kinds": kinds, "dmg_types": damage_types(data), "armour": armour_swap(data), "speed": speed(data),
            "decisions": decisions(data), "offence": offence(data), "crit_check": crit_check(data), "abilities": abilities(data),
            "procs": procs(data), "boon_lines": boon_lines(data), "dodges": dodges(data), "focus": focus_rates(data), "shields": shield_rates(data),
            "revel": revel_rates(sd),
            "resources": resource_pools(sd), "stat_pools": stat_pool_claims(sd),
            "boon_usage": advisor_usage(sd),
            "band_trial": band_trial(data)}
