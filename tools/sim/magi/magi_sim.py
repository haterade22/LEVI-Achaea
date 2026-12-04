"""magi_sim.py -- a duel simulator for the Magi PvP offense: several pickers, the same seeds, row by row.

    /c/Python314/python -B tools/sim/magi/magi_sim.py                       # the three "now" rows, 200 seeds
    /c/Python314/python -B tools/sim/magi/magi_sim.py --preset all          # + ww and the player's routes
    /c/Python314/python -B tools/sim/magi/magi_sim.py --picker mine=004:../lv-x/src_new/scripts/levi_ataxia/levi/levi_scripts/mage/004_Magi_Offense.lua:fire
    /c/Python314/python -B tools/sim/magi/magi_sim.py --picker plan=lua:tools/sim/magi/pickers/player_fire.lua
    /c/Python314/python -B tools/sim/magi/magi_sim.py --set eq_firelash=1.8 --sweep glaciate_dmg=20,35,60
    /c/Python314/python -B tools/sim/magi/magi_sim.py --sweep-all --seeds 40   # every ranged parameter at its edges

A picker is either the REAL offense (`004:<path>:<mode>`: the 004 file runs under lupa with the test mocks and
harness.lua, and its magi.offense.selectSpell() picks each round) or a small Lua file (`lua:<path>`) that returns
function(S) -> command, for a plan with no code yet. One Lua runtime per picker.

The model (each number in params.json with its tag; the victim's clocks, channels and SSC priorities come from
kb/sim/rules.json): our rounds on equilibrium (BASE x eq_factor); resonance per plane, +1 per channelled plane per
cast, the level's effect as a plane grows into it, a fade one level 8.4-8.7 s after the last cast on the plane;
the spells' afflictions; burning stacks, conflagration, destroy; calcified torso and its escalation; the freeze
ladder (insulation, shivering, frozen), caloric, hypothermia, glaciate; a shield and its strip (meteorite, erode,
shalestorm). The victim cures through server-side curing: eat, smoke, salve (restoration on the salve balance),
focus and tree, by priority, after the SSC delay. Perfect tracking: our offense sees what the victim really has.

Output: one table per run (rows = pickers, columns = scenarios), printed and written as CSV (--csv).
"""
import argparse
import csv
import heapq
import json
import os
import random
import re
import statistics
import sys
import time

try:
    import lupa.lua51 as lupa
except ImportError:  # pragma: no cover
    lupa = None

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
OFFENSE = "src_new/scripts/levi_ataxia/levi/levi_scripts/mage/004_Magi_Offense.lua"
RESONANCE = "src_new/scripts/levi_ataxia/levi/levi_scripts/mage/001_Resonance.lua"
MOCK = "src_new/tests/mock_mudlet.lua"

PLANES = ("air", "earth", "fire", "water")
# The planes each resonant spell draws on (WIKI, .claude/classes/magi.md "Resonance Budgeting"; firelash: fire,
# in-room only, WIKI :62). Higher-order spells, staffcasts, erode and stormhammer build none (WIKI :269 files them
# outside "Resonant Spells"; ASSUMPTION for the staffcasts).
CHANNELS = {
    "magma": ("earth", "fire"), "bombard": ("air", "earth"), "mudslide": ("earth", "water"),
    "dehydrate": ("fire", "water"), "fulminate": ("air", "fire"), "freeze": ("air", "water"),
    "firelash": ("fire",),
}
# A meteorite grows air and the plane of its variant at the CAST, through a shield too (OURS, magi.md "Meteorite").
METEOR_PLANE = {"flaming": "fire", "frozen": "water", "pure": "earth"}
LIMBS = ("brokenleftarm", "brokenrightarm", "brokenleftleg", "brokenrightleg")
# Spells that reach a shielded target: the meteorite and erode break it. SHALESTORM is "aggressive (blocked by
# shield/prismatic)" (kb/raw/abadmin/elementalism_shalestorm_3142.txt:17); a storm already running breaks a shield
# with its pummel (WIKI :194).
THROUGH_SHIELD = {"meteorite", "erode"}

# The live triggers a 004 picker hears, from the picker's own src_new tree (its 004 and its triggers ship together).
TRIGGER_DIR = "triggers/levi_ataxia/for_levi/leviticus"
TRIGGER_FILES = ("general/021_Spell_Outcomes.lua", "general/025_Burns_Tracking.lua", "general/026_Calcify.lua",
                 "enamation/004_Earth_Emanation.lua")
# The game lines the engine sends to them. Each must match a pattern of its trigger (test_magi_sim checks it).
# Captured in kb/raw/logs/ours: burncure (2026-10-12_201153_Tabethys.log:197, after a mending), efreeti (the same
# wording on Aegoth, Harkon, Khalayx). The others are written from the trigger patterns (UNCAPTURED): the cast lines of
# 021, the earth emanation (004_Earth_Emanation; 026's first pattern needs a word before "staff"), and 026's
# "calcification setting in", which the engine says for a calcification that is not an emanation's (the spark).
GAME_LINES = {
    "magma": "You weave fire and earth and bubbling magma boils into existence to wash over %(T)s in a skin-melting tide.",
    "dehydrate": "Weaving the elements of fire and water, you attempt to rip the excess water from the body of %(T)s.",
    "fulminate": "You click your fingers and lightning strikes from the air to smite %(T)s.",
    "bombard": "You tap the Elemental Plane of Earth, summoning up a flurry of rocks to bombard %(T)s.",
    "firelash": "You form a lash of fire, and send it to scorch the flesh of %(T)s.",
    "mudslide": "You weave earth and water and a torrent of thick mud thunders forth to roll over %(T)s, knocking him "
                "sprawling.",
    "emanation earth": "The might of elemental Earth thrumming within your bones, you point a bloodsteel staff at %(T)s "
                       "and an intangible wave of power strikes forth to smite him.",
    "calcify": "You sense calcification setting in across the torso of %(T)s.",
    "efreeti": "%(T)s bursts into flame as a fiery efreeti spins into him.",
    "burncure": "The fires consuming %(T)s diminish somewhat.",
}
LOCK_PIECES = ("slickness", "anorexia", "asthma", "paralysis")


# ---------------------------------------------------------------------------------------------------------------
# Inputs
# ---------------------------------------------------------------------------------------------------------------

def load_params(path=None):
    with open(path or os.path.join(HERE, "params.json"), encoding="utf-8") as fh:
        raw = json.load(fh)
    return {k: v for k, v in raw.items() if not k.startswith("_")}


def param_values(meta):
    return {k: v["value"] for k, v in meta.items()}


def load_scenarios(path=None):
    with open(path or os.path.join(HERE, "scenarios.json"), encoding="utf-8") as fh:
        return json.load(fh)


class Rules:
    """The victim's side from kb/sim/rules.json: which channel cures what, the SSC priorities, the clocks."""

    def __init__(self, path=None):
        with open(path or os.path.join(ROOT, "kb/sim/rules.json"), encoding="utf-8") as fh:
            r = json.load(fh)["rules"]
        self.cures = {}       # aff -> set of channels (eat, smoke, salve, restoration, focus, ...)
        self.norandom = set()
        for k, v in r.items():
            if k.startswith("cure.") and isinstance(v.get("value"), dict) and "options" in v["value"]:
                aff = k[5:]
                self.cures[aff] = {o["channel"] for o in v["value"]["options"]}
                if v["value"].get("no_random_cure"):
                    self.norandom.add(aff)
        self.prio = {k[5:]: v["value"] for k, v in r.items() if k.startswith("prio.")}
        pool = r["random_cure.pool"]
        self.pool = set(pool["value"] if isinstance(pool["value"], list) else pool["alt"][0])
        self.blocked_by = {ch: set(r["channel.%s.blocked_by" % ch]["value"]) for ch in ("eat", "smoke", "salve", "tree", "focus")}

        def clock(name):
            v = r[name]["value"]
            return (v["p10"], v["median"], v["p90"])
        # rule names: clock.eat, clock.smoke, clock.salve_short, clock.restoration, clock.focus, clock.tree, clock.sip
        self.clocks = {ch: clock("clock." + n) for ch, n in (("eat", "eat"), ("smoke", "smoke"), ("salve", "salve_short"),
                                                           ("restoration", "restoration"), ("focus", "focus"),
                                                           ("tree", "tree"), ("sip", "sip"))}
        self.delay_gain = r["ssc.delay.gain"]["value"] if isinstance(r["ssc.delay.gain"]["value"], (int, float)) else r["ssc.delay.gain"]["value"]["median"]
        self.delay_return = r["ssc.delay.return"]["value"] if isinstance(r["ssc.delay.return"]["value"], (int, float)) else r["ssc.delay.return"]["value"]["median"]
        rr = r["defence.shield.reraise"]["value"]
        self.reraise = (rr["p10"], rr["median"], rr["p90"])


# ---------------------------------------------------------------------------------------------------------------
# Pickers
# ---------------------------------------------------------------------------------------------------------------

def parse_cmd(cmd):
    """'cast emanation at X fire' -> ('emanation', 'fire'); 'staffcast scintilla at X' -> ('scintilla', None)."""
    s = (cmd or "").strip()
    m = re.match(r"^vibe destabilise \S+ \S+ (\w+)$", s)
    if m:
        return "overload", m.group(1)
    s = re.sub(r"^(staffcast|cast)\s+", "", s)
    m = re.match(r"^(\w+)(?:\s+at)?(?:\s+(\S+))?(?:\s+(\S+))?", s)
    if not m:
        return s, None
    return m.group(1).lower(), (m.group(3).lower() if m.group(3) else None)


def label(name, arg):
    if name in ("emanation", "meteorite") and arg:
        return "%s %s" % (name, arg)
    return name


class LuaPicker:
    def __init__(self, label_, kind, path, mode=None):
        if lupa is None:
            raise RuntimeError("NOT RUN: magi_sim needs lupa with Lua 5.1 (use /c/Python314/python)")
        self.label = label_
        self.kind = kind
        self.path = path
        self.mode = mode
        self.overrides = {}       # params.json values this picker's row runs with (--picker-set, --efreeti-rows)
        self.triggers = []        # (file under TRIGGER_DIR, index in SIM.triggers, [(type, pattern)])
        self.trigger_root = None
        self.lua = lupa.LuaRuntime(unpack_returned_tuples=True)
        cwd = os.getcwd()
        os.chdir(ROOT)
        try:
            if kind == "004":
                self.lua.execute('dofile("%s")' % MOCK)
                self.lua.execute('dofile("%s")' % RESONANCE)
                self.lua.execute('dofile(%s)' % lua_str(path))
                self.lua.execute('dofile(%s)' % lua_str(os.path.join(HERE, "harness.lua")))
                g = self.lua.globals()
                self._start = g.SIM.start
                self._pick = g.SIM.pick
                self._hear = g.SIM.hear
                self.trigger_root = src_root(path)
                for rel in (TRIGGER_FILES if self.trigger_root else ()):   # a 004 outside a src_new tree: none
                    tp = os.path.join(self.trigger_root, TRIGGER_DIR, rel)
                    if os.path.exists(tp):
                        idx = g.SIM.loadTrigger(tp.replace("\\", "/"))
                        self.triggers.append((rel, idx, trigger_patterns(tp)))
            else:
                fn = self.lua.execute('return dofile(%s)' % lua_str(path))
                if lupa.lua_type(fn) != "function":
                    raise RuntimeError("%s must return function(S) -> command" % path)
                self._fn = fn
        finally:
            os.chdir(cwd)
        self.mem = None

    def start(self):
        if self.kind == "004":
            self._start(self.mode)
        else:
            self.mem = self.lua.table()

    def pick(self, snap):
        affs = self.lua.table_from(snap["affs"])
        s = dict(snap)
        s["affs"] = affs
        if self.kind == "004":
            return self._pick(self.lua.table_from(s))
        s["mem"] = self.mem
        s["T"] = "Victim"
        return self._fn(self.lua.table_from(s))

    def hear(self, snap, text):
        """One game line: each loaded trigger with a matching pattern runs (once, on its first match), with the state
        of `snap`. Returns the trigger files that fired."""
        fired = []
        if self.kind != "004":
            return fired
        st = None
        for rel, idx, pats in self.triggers:
            for typ, pat in pats:
                cap = None
                if typ == 1:
                    m = re.search(pat, text)
                    if not m:
                        continue
                    cap = m.group(1) if m.groups() else None
                elif not ((typ == 0 and pat in text) or (typ == 2 and text.startswith(pat))
                          or (typ == 3 and text == pat)):
                    continue
                if st is None:
                    s = dict(snap)
                    s["affs"] = self.lua.table_from(snap["affs"])
                    st = self.lua.table_from(s)
                self._hear(st, idx, text, cap)
                fired.append(rel)
                break
        return fired


def src_root(path):
    """The src_new folder a 004 file lives in (its triggers ship with it)."""
    d = os.path.dirname(os.path.abspath(path))
    while d and os.path.basename(d) != "src_new":
        up = os.path.dirname(d)
        if up == d:
            return None
        d = up
    return d


def trigger_patterns(path):
    """The patterns of a src_new trigger file's --[[mudlet header: [(type, pattern)]; type 1 is a regex, 0 a substring,
    2 the line's start, 3 the exact line."""
    out, pat = [], None
    with open(path, encoding="utf-8") as fh:
        for raw in fh:
            if raw.startswith("]]"):
                break
            s = raw.strip()
            if s.startswith("- pattern:"):
                v = s[len("- pattern:"):].strip()
                if len(v) >= 2 and v[0] == v[-1] == "'":
                    v = v[1:-1].replace("''", "'")
                elif len(v) >= 2 and v[0] == v[-1] == '"':
                    v = v[1:-1].replace('\\\\', '\\').replace('\\"', '"')
                pat = v
            elif s.startswith("type:") and pat is not None:
                out.append((int(s[5:].strip()), pat))
                pat = None
    return out


def picker_params(pk, p):
    """The parameters one picker's row runs with: the run's, then the picker's own overrides."""
    q = dict(p)
    q.update(getattr(pk, "overrides", {}) or {})
    return q


def is_fire_picker(pk):
    """A picker that runs the fire tree: 004 in fire or water mode (water runs the fire tree), or a Lua file whose
    name says fire. The player's fire route summons an efreeti first (PLAYER, facts.md)."""
    if pk.kind == "004":
        return pk.mode in ("fire", "water")
    return "fire" in os.path.basename(pk.path)


def efreeti_rows(pickers, every):
    """Each fire picker twice: as given (efreeti off unless set), and a second row '<label>+efreeti<N>' with an efreeti
    every N seconds. A second runtime, so the two rows share nothing."""
    out = []
    for pk in pickers:
        out.append(pk)
        if is_fire_picker(pk):
            twin = LuaPicker("%s+efreeti%g" % (pk.label, every), pk.kind, pk.path, pk.mode)
            twin.overrides = dict(pk.overrides, efreeti_every=every)
            out.append(twin)
    return out


def sustain_rows(pickers, scale):
    """Every row twice: as given, and '<label>+sustain<S>' with dmg_scale S, a proxy for a victim that sustains (AVOID
    and moss: 'AVOID reduces a Magi's damage significantly', PLAYER, kb/classleads/class-notes.md:203; the size is
    UNVERIFIED)."""
    out = []
    for pk in pickers:
        out.append(pk)
        twin = LuaPicker("%s+sustain%g" % (pk.label, scale), pk.kind, pk.path, pk.mode)
        twin.overrides = dict(pk.overrides, dmg_scale=scale)
        out.append(twin)
    return out


KILL_KINDS = ("damage", "destroy", "glaciate", "torso", "trauma")


def lua_str(path):
    return '"%s"' % path.replace("\\", "/").replace('"', '\\"')


def make_picker(spec):
    """'label=004:<path>:<mode>' or 'label=lua:<path>'."""
    lab, _, rest = spec.partition("=")
    if not rest:
        raise ValueError("picker spec is LABEL=004:<path>:<mode> or LABEL=lua:<path>: %s" % spec)
    kind, _, tail = rest.partition(":")
    if kind == "004":
        path, _, mode = tail.rpartition(":")
        if not path or not mode:
            raise ValueError("004 picker needs a path and a mode: %s" % spec)
        return LuaPicker(lab, "004", abspath(path), mode)
    if kind == "lua":
        return LuaPicker(lab, "lua", abspath(tail))
    raise ValueError("unknown picker kind %r" % kind)


def abspath(p):
    return p if os.path.isabs(p) else os.path.join(ROOT, p)


PRESETS = {
    "default": ["now-fire=004:%s:fire" % OFFENSE, "now-water=004:%s:water" % OFFENSE, "now-lock=004:%s:lock" % OFFENSE],
}
PRESETS["all"] = PRESETS["default"] + [
    "now-ww=004:%s:waterroute" % OFFENSE,
    "player-fire=lua:tools/sim/magi/pickers/player_fire.lua",
    "player-glaciate=lua:tools/sim/magi/pickers/player_glaciate.lua",
    "player-lock=lua:tools/sim/magi/pickers/player_lock.lua",
]


# ---------------------------------------------------------------------------------------------------------------
# The duel
# ---------------------------------------------------------------------------------------------------------------

class Duel:
    """One fight: our picker against one victim profile. All randomness comes from self.rnd (one seed)."""

    def __init__(self, picker, p, rules, scen, seed):
        self.picker, self.p, self.R, self.sc = picker, p, rules, scen
        self.rnd = random.Random(seed)
        self.t = 0.0
        self.q = []
        self.seq = 0
        self.dead = None          # how the victim died
        self.hp = 100.0
        self.affs = set()
        self.burns = 0
        self.conflagrated = False
        self.timers = {}          # name -> token (stale-event guard)
        self.shield = False
        self.insulation = bool(scen.get("insulation"))
        self.until = {}           # timed afflictions: name -> end time
        self.stunned_until = 0.0
        self.busy = {ch: 0.0 for ch in ("eat", "smoke", "salve", "focus", "tree")}
        self.pending = set()      # afflictions a cure is on its way to
        self.restoring = False
        self.res = {pl: 0 for pl in PLANES}
        self.res_ver = {pl: 0 for pl in PLANES}
        self.fade = self.rnd.uniform(p["fade_lo"], p["fade_hi"])
        self.storm = False
        self.storm_pummels = 0
        self.storm_ver = 0
        self.spark_until = -1.0
        self.casts = []
        self.refused_destroy = 0
        self.blocked = 0
        self.refused = 0
        self.hp_reading = 100.0
        self.hp_read_at = 0.0     # when our last ASSESS answered (a reading before the fight: t=0)
        self.heard = []           # (time, game line key) said to the picker's triggers, for tests and --trace
        self.trace = None         # a list to log each round into (--trace)
        start = scen.get("start") or {}
        if "hp" in start:
            lo, hi = start["hp"]
            self.hp = self.hp_reading = self.rnd.uniform(lo, hi)
        if start.get("burns"):
            self.burns = start["burns"]
        if start.get("conflagrated"):
            self.conflagrated = True

    # -- the event queue ---------------------------------------------------------------------------------------
    def at(self, when, kind, *args):
        self.seq += 1
        heapq.heappush(self.q, (when, self.seq, kind, args))

    def clock(self, ch):
        lo, med, hi = self.R.clocks[ch]
        return self.rnd.uniform(lo, hi) if hi > lo else med

    def has(self, aff):
        if aff == "burning":
            return self.burns > 0
        return aff in self.affs

    def give(self, aff):
        if aff in self.affs:
            return
        self.affs.add(aff)
        if aff in self.sc.get("instant_cure", ()):
            self.at(self.t + 0.1, "instant", aff)
        self.try_cures(False)

    def take(self, aff):
        self.affs.discard(aff)
        self.pending.discard(aff)

    def add_burn(self, n=1):
        self.burns = min(self.p["burns_cap"], self.burns + n)
        self.try_cures(False)

    def hurt(self, pct, spark_ok=True, cause="damage"):
        """Damage in % of max health. `cause` names the kill when this blow ends it (kill_by): damage, glaciate,
        trauma (the calcified torso's escalation)."""
        if self.dead:
            return
        self.hp -= pct * self.p["dmg_scale"]
        if spark_ok and self.t < self.spark_until:
            self.spark_until = -1.0
            self.add_burn(1)
            if self.p["scintilla_calcifies"]:
                self.calcify()
        if self.hp <= 0:
            self.dead = cause

    def dmg(self, key):
        self.hurt(self.p["dmg"][key])

    # -- the victim's curing (server-side curing) --------------------------------------------------------------
    def prio(self, aff):
        over = self.sc.get("prio", {})
        name = aff
        if aff == "burning":
            name = "burning5" if self.burns >= 5 and "burning5" in self.R.prio else (
                "burning4" if self.burns >= 4 and "burning4" in self.R.prio else "burning")
        if name in over:
            return over[name]
        return self.R.prio.get(name, 25)

    def curable(self, aff, ch):
        chans = self.R.cures.get(aff, ())
        if ch == "salve" and not (("salve" in chans) or ("restoration" in chans)):
            return False
        if ch != "salve" and ch not in chans:
            return False
        if aff in self.sc.get("never_cure", ()):
            return False
        if aff == "frozen" and "hypothermia" in self.affs:
            return False        # 'Prevents curing the freezing affliction.' (record)
        return True

    def current(self):
        out = set(self.affs)
        if self.burns > 0:
            out.add("burning")
        return out

    def blocked_ch(self, ch):
        return bool(self.R.blocked_by.get(ch, set()) & self.affs)

    def try_cures(self, returning):
        if self.dead or self.t < self.stunned_until:
            return
        affs = self.current() - self.pending
        lock_aware = self.sc.get("lock_aware")
        for ch in ("eat", "smoke", "salve", "focus", "tree"):
            if self.busy[ch] > self.t or self.blocked_ch(ch):
                continue
            if ch == "tree":
                cands = [a for a in affs if a in self.R.pool and a not in self.R.norandom
                         and a not in self.sc.get("never_cure", ())
                         and not (a == "frozen" and "hypothermia" in self.affs)]   # hypothermia record
                if lock_aware:
                    pieces = [a for a in cands if a in LOCK_PIECES]
                    cands = pieces or cands
                pick = self.rnd.choice(sorted(cands)) if cands else None
            else:
                cands = [a for a in affs if self.curable(a, ch)]
                if lock_aware and ch == "focus" and "anorexia" in cands:
                    pick = "anorexia"
                else:
                    pick = min(cands, key=lambda a: (self.prio(a), a)) if cands else None
            if pick is None:
                if (ch == "salve" and (self.p["insulation_upkeep"] or self.sc.get("insulation"))
                        and not self.insulation and not self.cold()):
                    self.start_cure(ch, "insulation", returning)
                continue
            affs.discard(pick)
            self.start_cure(ch, pick, returning)

    def cold(self):
        return bool({"frozen", "shivering", "frostbite"} & self.affs)

    def start_cure(self, ch, aff, returning):
        delay = self.R.delay_return if returning else self.R.delay_gain
        scald = self.p["scalded_salve_factor"] if (ch == "salve" and self.has("scalded")) else 1.0
        if ch == "salve" and "restoration" in self.R.cures.get(aff, ()) and "salve" not in self.R.cures.get(aff, ()):
            dur = self.clock("restoration") * scald
            self.busy[ch] = self.t + delay + dur
            self.at(self.t + delay + dur, "cure", ch, aff)       # a restoration cures at its end
        else:
            dur = self.clock(ch) * scald
            self.busy[ch] = self.t + delay + dur
            self.at(self.t + delay, "cure", ch, aff)
        self.pending.add(aff)
        self.at(self.busy[ch], "chan", ch)

    def do_cure(self, ch, aff):
        self.pending.discard(aff)
        if self.dead:
            return
        # cure_commits_at_start (UNSOURCED-ASSUMED): the blockers were tested when the cure started (try_cures); a
        # stun or a slickness that lands during the SSC delay or a 4-6 s restoration does not cancel it. 0 = the
        # old model, which re-tested them when the cure lands.
        late = not self.p["cure_commits_at_start"]
        if late and self.t < self.stunned_until:
            return
        if aff == "insulation":
            self.insulation = True
            return
        if late and ch != "tree" and self.blocked_ch(ch):
            return
        if aff == "burning":
            if self.burns > 0:
                if ch == "salve":
                    self.say("burncure")      # 025's mending line, before the stack goes (it reads the old state)
                self.burns -= 1
                if self.burns == 0 and self.conflagrated:
                    self.conflagrated = False
            return
        if aff not in self.affs:
            return
        if late and ch != "tree" and not self.curable(aff, ch):
            return
        self.take(aff)
        if aff == "calcifiedtorso":
            self.timers["calcify"] = self.timers.get("calcify", 0) + 1
        if ch == "focus" and "fulminated" in self.affs:
            self.give("paralysis")     # 'Successful attempts to focus ... struck down with paralysis.' (record)

    # -- resonance ---------------------------------------------------------------------------------------------
    def touch(self, pl):
        self.res_ver[pl] += 1
        if not (pl == "earth" and self.storm):
            self.at(self.t + self.fade, "fade", pl, self.res_ver[pl])

    def grow(self, pl):
        if self.res[pl] < 3:
            self.res[pl] += 1
            self.reso_effect(pl, self.res[pl])
        self.touch(pl)

    def reso_effect(self, pl, lvl):
        if pl == "air":
            self.give(("asthma", "sensitivity", "healthleech")[lvl - 1])
        elif pl == "earth":
            if lvl == 1:
                self.break_limb()
            elif lvl == 2:
                self.stun()
                self.give("paralysis")
            else:
                self.give("crackedribs")
        elif pl == "fire":
            if lvl == 2:
                if self.has("scalded"):
                    self.add_burn(1)
                    self.dmg("fire2_ablaze")
                else:
                    self.scald()
            elif lvl == 3:
                if self.has("blistered"):
                    self.add_burn(1)
                else:
                    self.timed("blistered", self.p["blistered_duration"])
        elif pl == "water":
            if lvl == 1:
                if self.has("frostbite"):
                    self.dmg("water1_again")
                else:
                    self.give("frostbite")
            elif lvl == 2:
                self.give("stuttering")
                self.dmg("water2_cold")
            else:
                self.give("anorexia")

    def break_limb(self):
        free = [l for l in LIMBS if l not in self.affs]
        if free:
            self.give(self.rnd.choice(free))

    def stun(self):
        self.stunned_until = max(self.stunned_until, self.t + self.p["stun"])
        self.at(self.stunned_until + 1e-6, "unstun")

    def timed(self, aff, secs):
        self.affs.add(aff)
        self.until[aff] = self.t + secs
        self.at(self.t + secs, "expire", aff, self.until[aff])

    def scald(self):
        self.timed("scalded", self.p["scalded_duration"])

    def calcify(self, line=True):
        """The calcified torso. `line`: the game says 026's 'calcification setting in' (not after an earth emanation,
        whose own line 004_Earth_Emanation reads: kb/raw/logs/ours/2026-12-02_104923_Harkon.log, 10:50:33.904)."""
        if "calcifiedtorso" in self.affs:
            return
        if line:
            self.say("calcify")
        self.give("calcifiedtorso")
        self.timers["calcify"] = self.timers.get("calcify", 0) + 1
        self.at(self.t + self.p["calcify_time"], "calcified", self.timers["calcify"])

    def freeze_step(self):
        """One level of freeze (FREEZE, a nauseous DEHYDRATE, a frozen meteorite, the water emanation), as 004
        freezeLevel :486 reads the records: insulation goes, then shivering, then frozen; with frostbite and
        insulation, the insulation goes AND the next stage lands, and the frostbite fades (frostbite record)."""
        was_insulated = self.insulation
        frost = was_insulated and "frostbite" in self.affs
        if was_insulated:
            self.insulation = False
        if not was_insulated or frost:
            self.give("frozen" if "shivering" in self.affs else "shivering")
        if frost:
            self.take("frostbite")

    def say(self, key):
        """A game line the picker's live triggers hear (004 pickers only), with the state just before it."""
        self.heard.append((self.t, key))
        hear = getattr(self.picker, "hear", None)
        if hear is not None:
            hear(self.snapshot(), GAME_LINES[key] % {"T": "Victim"})

    # -- our cast ----------------------------------------------------------------------------------------------
    def snapshot(self):
        affs = {a: 1 for a in self.affs}
        if self.burns > 0:
            affs["burning"] = 1
        if self.shield:
            affs["shield"] = 1
        if not self.insulation:
            affs["nocaloric"] = 1
        hp_known = self.sc.get("hp_known", True)
        return {
            "now": self.t, "air": self.res["air"], "fire": self.res["fire"], "water": self.res["water"],
            "earth": self.res["earth"], "burns": self.burns, "conflagrated": self.conflagrated,
            "scalded": self.has("scalded"), "calcifiedTorso": "calcifiedtorso" in self.affs,
            "shalestorm": self.storm, "spark": self.t < self.spark_until, "hpKnown": hp_known,
            "hp": round(self.hp_reading) if hp_known else None, "hpAt": self.hp_read_at if hp_known else None,
            "shield": self.shield, "affs": affs,
        }

    def our_round(self):
        if self.dead:
            return
        lag = self.sc.get("lag")
        cmd = self.picker.pick(self.snapshot())
        name, arg = parse_cmd(cmd)
        if self.trace is not None:
            self.trace.append("%6.2f hp %5.1f  A%d E%d F%d W%d  burns %d%s%s  %-22s | %s" % (
                self.t, self.hp, self.res["air"], self.res["earth"], self.res["fire"], self.res["water"], self.burns,
                " CONFLAG" if self.conflagrated else "", " SHIELD" if self.shield else "", label(name, arg),
                " ".join(sorted(self.affs))))
        if lag and self.rnd.random() < lag["refuse_p"]:
            self.refused += 1
            self.at(self.t + self.p["refused_cost"], "round")
            return
        eq = self.cast(name, arg)
        self.hp_reading = max(0.0, self.hp)      # our ASSESS after this round (every round ends in one)
        self.hp_read_at = self.t
        if eq is None:                           # refused: no equilibrium spent
            self.refused += 1
            self.at(self.t + self.p["refused_cost"], "round")
            return
        self.casts.append(label(name, arg))
        nxt = self.t + eq * self.p["eq_factor"] + self.p["round_gap"]
        if lag and self.rnd.random() < lag["p"]:
            nxt += self.rnd.uniform(lag["lo"], lag["hi"])
        self.at(nxt, "round")

    def eq_of(self, name):
        if name == "freeze":
            return self.p["eq_freeze"]
        if name == "firelash":
            return self.p["eq_firelash"]
        if name in ("scintilla", "horripilation"):
            return self.p["eq_staffcast"]
        if name == "overload":
            return self.p["eq_overload"]
        return self.p["eq_base"].get(name, 2.4)

    def cast(self, name, arg):
        """Apply one spell. Returns its BASE equilibrium, or None when the game refuses it (no equilibrium)."""
        p, res = self.p, self.res
        # Refusals: requirements the game checks before it spends equilibrium.
        if name == "emanation" and (arg not in PLANES or res[arg] < 3):
            return None
        if name == "conflagrate" and (self.burns < 2 or (p["conflagrate_needs_fire2"] and res["fire"] < 2)):
            return None
        if name == "destroy" and not self.shield and not (self.conflagrated and self.hp <= p["destroy_hp"]):
            self.refused_destroy += 1     # ASSUMPTION: refused without equilibrium; counted as an unsafe pick
            return None
        if name in ("glaciate", "hypothermia") and "frozen" not in self.affs:
            return None
        if name == "glaciate" and p["glaciate_needs_w2a2"] and (res["water"] < 2 or res["air"] < 2):
            return None
        if name == "shalestorm" and res["earth"] < 2:
            return None               # OURS: 'You lack sufficient resonance with the Elemental Plane of Earth'
        eq = self.eq_of(name)
        if self.shield and name not in THROUGH_SHIELD:
            self.blocked += 1
            return eq                 # ASSUMPTION: the shield takes the spell and the equilibrium
        key = "emanation earth" if (name == "emanation" and arg == "earth") else name
        if key in GAME_LINES and key not in ("efreeti", "burncure", "calcify"):
            self.say(key)
        # The spell's own effect first, then the resonance it builds (the log's order: the fan line, then 'Fire:').
        if name == "magma":
            self.scald()
            self.dmg("magma")
        elif name == "dehydrate":
            weary, naus = "weariness" in self.affs, "nausea" in self.affs
            if weary:
                self.add_burn(1)
            elif naus:
                self.freeze_step()
            self.give("nausea")
            self.give("weariness")
            self.dmg("dehydrate")
        elif name == "fulminate":
            if "fulminated" in self.affs and "epilepsy" in self.affs:
                self.give("paralysis")
            elif "fulminated" in self.affs:
                self.give("epilepsy")
            else:
                self.give("fulminated")
            self.dmg("fulminate")
        elif name == "bombard":
            self.give("clumsiness")
            self.dmg("bombard")
        elif name == "mudslide":
            self.give("slickness")
            self.give("prone")
            self.at(self.t + self.p["stand"], "stand")
            self.dmg("mudslide")
        elif name == "freeze":
            self.freeze_step()
            self.dmg("freeze")
        elif name == "firelash":
            self.add_burn(1)
            self.dmg("firelash")
        elif name == "meteorite":
            v = arg if arg in METEOR_PLANE else "pure"
            self.at(self.t + self.rnd.uniform(p["meteorite_lo"], p["meteorite_hi"]), "meteor", v)
            for pl in ("air", METEOR_PLANE[v]):
                self.grow(pl)
            return eq
        elif name == "erode":
            if self.shield:
                self.shield_down()
            elif self.insulation:
                self.insulation = False
            return eq
        elif name == "emanation":
            res[arg] = 0
            self.res_ver[arg] += 1
            if arg == "air":
                self.stun()
                self.give("paralysis")
                self.give("asthma" if "dizziness" in self.affs else "dizziness")
            elif arg == "earth":
                if "serioustrauma" in self.affs:
                    self.dead = "torso"          # the earth emanation slays at serious trauma
                    return eq
                self.calcify(line=False)
            elif arg == "fire":
                self.add_burn(2)
            elif arg == "water":
                self.freeze_step()
                self.give("disrupted")
                self.at(self.t + p["concentrate"], "expire", "disrupted", None)
                self.give("stuttering")
            self.dmg("emanation")
            return eq
        elif name == "conflagrate":
            self.conflagrated = True
            return eq
        elif name == "destroy":
            self.dead = "destroy"
            return eq
        elif name == "glaciate":
            self.hurt(p["glaciate_dmg"], cause="glaciate")
            return eq
        elif name == "hypothermia":
            self.give("hypothermia")
            return eq
        elif name == "shalestorm":
            self.storm = True
            self.storm_pummels = 0
            self.storm_ver += 1
            self.res_ver["earth"] += 1            # the storm holds earth (ASSUMPTION, magi.md:33)
            self.at(self.t + p["shalestorm_interval"], "pummel", self.storm_ver)
            return eq
        elif name == "scintilla":
            self.spark_until = self.t + p["spark_window"]
            return eq
        elif name == "horripilation":
            self.timed("waterbond", p["waterbond_duration"])
            return eq
        elif name == "stormhammer":
            self.dmg("stormhammer")
            return eq
        elif name == "overload":
            if arg:
                self.give(arg)
            return eq
        else:
            return eq                 # an unknown command spends a round and does nothing
        for pl in CHANNELS.get(name, ()):
            self.grow(pl)
        return eq

    def shield_down(self):
        self.shield = False
        if self.sc.get("shield"):
            lo, med, hi = self.R.reraise
            self.at(self.t + self.rnd.uniform(lo, hi), "shield")

    # -- the run -----------------------------------------------------------------------------------------------
    def run(self):
        self.start()
        cap = self.p["duel_cap"]
        while self.q and not self.dead:
            t, _, kind, args = heapq.heappop(self.q)
            if t > cap:
                break
            self.t = t
            self.handle(kind, args)
        return self.dead, (self.t if self.dead else None)

    def start(self):
        p = self.p
        self.at(0.0, "round")
        self.at(1.0, "tick")
        self.at(self.clock("sip"), "sip")
        if self.sc.get("shield"):
            self.at(self.rnd.uniform(p["shield_at_lo"], p["shield_at_hi"]), "shield")
        if p["efreeti_every"] > 0:
            self.at(p["efreeti_every"], "efreeti")
        self.try_cures(False)                 # defence upkeep (insulation) and any starting affliction

    def advance(self, until):
        """Process every event up to `until` (no rounds of ours: a replay casts by hand). For the log replays."""
        while self.q and self.q[0][0] <= until:
            t, _, kind, args = heapq.heappop(self.q)
            self.t = t
            if kind != "round":
                self.handle(kind, args)
        self.t = until

    def handle(self, kind, args):
        p = self.p
        if kind == "round":
            self.our_round()
        elif kind == "stand":
            # Prone is cured by standing (record); paralysis or two broken legs hold them down (ASSUMPTION).
            if "prone" in self.affs:
                if "paralysis" in self.affs or self.t < self.stunned_until or (
                        "brokenleftleg" in self.affs and "brokenrightleg" in self.affs):
                    self.at(self.t + 0.5, "stand")
                else:
                    self.take("prone")
        elif kind == "efreeti":
            self.say("efreeti")
            self.add_burn(1)          # 'Periodic enemy ignition' (magi.md Treaties row); 025_Burns_Tracking +1
            self.at(self.t + p["efreeti_every"], "efreeti")
        elif kind == "cure":
            self.do_cure(*args)
            self.try_cures(True)
        elif kind == "chan":
            self.try_cures(True)
        elif kind == "unstun":
            self.try_cures(True)
        elif kind == "instant":
            self.take(args[0])
        elif kind == "fade":
            pl, ver = args
            if ver == self.res_ver[pl] and self.res[pl] > 0 and not (pl == "earth" and self.storm):
                self.res[pl] -= 1
                if self.res[pl] > 0:
                    self.at(self.t + self.fade, "fade", pl, ver)
        elif kind == "expire":
            aff, end = args
            if end is None or self.until.get(aff) == end:
                self.take(aff)
                self.until.pop(aff, None)
                self.try_cures(False)
        elif kind == "calcified":
            if args[0] == self.timers.get("calcify") and "calcifiedtorso" in self.affs:
                self.take("calcifiedtorso")
                if "serioustrauma" in self.affs:
                    self.hurt(p["trauma_dmg"], cause="trauma")
                elif "mildtrauma" in self.affs:
                    self.take("mildtrauma")
                    self.give("serioustrauma")
                else:
                    self.give("mildtrauma")
        elif kind == "tick":
            d = self.burns * p["burn_tick"] + (p["conflag_tick"] if self.conflagrated else 0)
            if d > 0:
                self.hurt(d)
            self.at(self.t + 1.0, "tick")
        elif kind == "sip":
            if self.hp < p["sip_below"]:
                self.hp = min(100.0, self.hp + p["sip_heal"])
            self.at(self.t + self.clock("sip"), "sip")
        elif kind == "pummel":
            if args[0] != self.storm_ver or not self.storm:
                return
            if self.shield:
                self.shield_down()
            else:
                self.dmg("shalestorm_pummel")
                self.break_limb()
            self.storm_pummels += 1
            if self.storm_pummels % 2 == 0:
                self.res["earth"] = max(0, self.res["earth"] - 1)
            if self.res["earth"] == 0:
                self.storm = False
                return
            self.at(self.t + p["shalestorm_interval"], "pummel", self.storm_ver)
        elif kind == "meteor":
            if self.shield:
                self.shield_down()
                v = args[0]
                if v == "flaming":
                    self.add_burn(1)
                elif v == "frozen":
                    self.freeze_step()
                else:
                    self.break_limb()
        elif kind == "shield":
            # The victim raises it when its equilibrium allows: not disrupted, not paralysed (rules
            # defence.shield.while_paralysed = false, MEASURED), not stunned. Else it tries again in a second.
            if self.shield:
                return
            if "disrupted" in self.affs or "paralysis" in self.affs or self.t < self.stunned_until:
                self.at(self.t + 1.0, "shield")
            else:
                self.shield = True


# ---------------------------------------------------------------------------------------------------------------
# Runs and tables
# ---------------------------------------------------------------------------------------------------------------

def pct(v, q):
    if not v:
        return None
    v = sorted(v)
    i = min(len(v) - 1, max(0, int(round(q * (len(v) - 1)))))
    return v[i]


def run_cell(picker, p, rules, scen, seeds, base_seed):
    times, kinds, seqs, firsts, unsafe, blocked, refused = [], {}, {}, {}, 0, 0, 0
    for i in range(seeds):
        seed = base_seed * 1000003 + i
        picker.start()
        d = Duel(picker, p, rules, scen, seed)
        dead, t = d.run()
        if dead:
            times.append(t)
            kinds[dead] = kinds.get(dead, 0) + 1
        s = " > ".join(d.casts[:p["seq_len"]])
        seqs[s] = seqs.get(s, 0) + 1
        f = d.casts[0] if d.casts else "-"
        firsts[f] = firsts.get(f, 0) + 1
        unsafe += d.refused_destroy
        blocked += d.blocked
        refused += d.refused
    top = max(seqs.items(), key=lambda kv: kv[1]) if seqs else ("-", 0)
    return {
        "n": seeds, "kills": len(times), "kill_rate": len(times) / seeds,
        "median": statistics.median(times) if times else None, "p90": pct(times, 0.9),
        "by": kinds, "seq": top[0], "seq_share": top[1] / seeds, "first": firsts,
        "refused_destroy": unsafe, "blocked": blocked, "refused": refused,
    }


def verdict(scen, cell, pass_rate):
    chk = scen.get("check", "kill")
    if chk == "destroy_first":
        return "PASS" if cell["first"].get("destroy", 0) >= 0.9 * cell["n"] else "FAIL"
    if chk == "destroy_share":
        # No gate: 'D<n>' = destroy was the first cast in n% of the fights.
        return "D%d" % round(100.0 * cell["first"].get("destroy", 0) / cell["n"])
    if chk == "safe":
        return "PASS" if (cell["refused_destroy"] == 0 and cell["kill_rate"] >= pass_rate) else "FAIL"
    return "PASS" if cell["kill_rate"] >= pass_rate else "FAIL"


def run_table(pickers, p, rules, scen_doc, seeds, base_seed, only=None):
    out = {}
    for pk in pickers:
        for si, sc in enumerate(scen_doc["scenarios"]):
            if only and sc["id"] not in only:
                continue
            # The same seeds for every picker: a row-by-row comparison.
            cell = run_cell(pk, picker_params(pk, p), rules, sc, seeds, base_seed + si)
            cell["verdict"] = verdict(sc, cell, scen_doc["pass_kill_rate"])
            out[(pk.label, sc["id"])] = cell
    return out


def fmt_t(v):
    return "-" if v is None else "%.0f" % v


def print_table(table, pickers, scen_doc, only=None, file=sys.stdout):
    scs = [s for s in scen_doc["scenarios"] if not only or s["id"] in only]
    w = max(10, max(len(pk.label) for pk in pickers))
    print("Cell = kill%% median/p90 seconds to kill (kills only) and PASS/FAIL against the scenario's check "
          "(Dn: destroy was the first cast in n%% of the fights; no gate).", file=file)
    hdr = "%-*s" % (w, "picker") + "".join(" | %-17s" % ("%s %s" % (s["id"], s["name"][:13])) for s in scs)
    print(hdr, file=file)
    print("-" * len(hdr), file=file)
    for pk in pickers:
        row = "%-*s" % (w, pk.label)
        for s in scs:
            c = table[(pk.label, s["id"])]
            row += " | %3.0f%% %3s/%-3s %-4s" % (100 * c["kill_rate"], fmt_t(c["median"]), fmt_t(c["p90"]), c["verdict"])
        print(row, file=file)
    print("", file=file)
    print("kill_by: how the kills came, per cell: d damage, x destroy, g glaciate, t torso (earth emanation at serious "
          "trauma), r trauma (the calcified torso's escalation blow).", file=file)
    print(hdr, file=file)
    print("-" * len(hdr), file=file)
    for pk in pickers:
        row = "%-*s" % (w, pk.label)
        for s in scs:
            by = table[(pk.label, s["id"])]["by"]
            row += " | %-17s" % " ".join("%s%d" % (k[0] if k != "destroy" else "x", by[k]) for k in KILL_KINDS if by.get(k))
        print(row, file=file)
    print("", file=file)
    print("Most common opening (first seq_len casts) per cell, its share of the fights, and how the kills came:", file=file)
    for pk in pickers:
        for s in scs:
            c = table[(pk.label, s["id"])]
            by = ", ".join("%s %d" % kv for kv in sorted(c["by"].items(), key=lambda kv: -kv[1])) or "no kill"
            extra = []
            if c["refused_destroy"]:
                extra.append("destroy refused %d" % c["refused_destroy"])
            if c["blocked"]:
                extra.append("blocked by shield %d" % c["blocked"])
            print("  %-*s %-4s %3.0f%%  %s   [%s%s]" % (w, pk.label, s["id"], 100 * c["seq_share"], c["seq"], by,
                                                   ("; " + "; ".join(extra)) if extra else ""), file=file)


def write_csv(path, table, pickers, scen_doc, extra=None):
    cols = ["picker", "scenario", "name", "n", "kills", "kill_rate", "median_ttk", "p90_ttk", "verdict", "kill_by",
            "top_opening", "top_opening_share", "first_cast", "refused_destroy", "blocked_by_shield", "refused",
            "destroy_first_share"] + ["kills_" + k for k in KILL_KINDS]
    if extra:
        cols = list(extra.keys()) + cols
    new = not os.path.exists(path) or extra is None
    with open(path, "w" if extra is None else "a", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        if new or os.path.getsize(path) == 0:
            w.writerow(cols)
        for pk in pickers:
            for s in scen_doc["scenarios"]:
                c = table.get((pk.label, s["id"]))
                if not c:
                    continue
                first = max(c["first"].items(), key=lambda kv: kv[1])[0] if c["first"] else "-"
                row = [pk.label, s["id"], s["name"], c["n"], c["kills"], "%.3f" % c["kill_rate"],
                       "" if c["median"] is None else "%.2f" % c["median"], "" if c["p90"] is None else "%.2f" % c["p90"],
                       c["verdict"], ";".join("%s:%d" % kv for kv in sorted(c["by"].items())), c["seq"],
                       "%.3f" % c["seq_share"], first, c["refused_destroy"], c["blocked"], c["refused"],
                       "%.3f" % (c["first"].get("destroy", 0) / c["n"])] + [c["by"].get(k, 0) for k in KILL_KINDS]
                if extra:
                    row = list(extra.values()) + row
                w.writerow(row)


def parse_value(s):
    try:
        return int(s)
    except ValueError:
        return float(s)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--seeds", type=int, default=200)
    ap.add_argument("--seed", type=int, default=1, help="base seed; printed")
    ap.add_argument("--picker", action="append", default=[], help="LABEL=004:<path>:<mode> or LABEL=lua:<path>")
    ap.add_argument("--preset", choices=sorted(PRESETS), help="default: now-fire, now-water, now-lock")
    ap.add_argument("--scenario", action="append", help="only these ids (S1..S9, S10a, S10b)")
    ap.add_argument("--set", action="append", default=[], help="NAME=VALUE (a params.json value)")
    ap.add_argument("--sweep", help="NAME=v1,v2,... one table per value")
    ap.add_argument("--sweep-all", action="store_true", help="every parameter with a range, at its two edges")
    ap.add_argument("--picker-set", action="append", default=[], help="LABEL:NAME=VALUE: a parameter for one picker's row")
    ap.add_argument("--efreeti-rows", type=float, default=None, metavar="N",
                    help="each fire picker gets a second row with an efreeti every N s (efreeti_every)")
    ap.add_argument("--sustain-rows", type=float, default=None, metavar="S",
                    help="every row gets a second row with dmg_scale S (a sustain proxy: AVOID and moss)")
    ap.add_argument("--trace", help="SCENARIO[:SEED]: print every round of one fight per picker, then stop")
    ap.add_argument("--csv", default=None, help="write the table as CSV to this path (long format: one row per picker and scenario)")
    args = ap.parse_args(argv)

    t0 = time.time()
    meta = load_params()
    p = param_values(meta)
    for kv in args.set:
        k, _, v = kv.partition("=")
        if k not in p:
            ap.error("no parameter %s" % k)
        p[k] = parse_value(v)
    rules = Rules()
    scen = load_scenarios()
    specs = list(args.picker)
    if args.preset or not specs:
        specs = PRESETS[args.preset or "default"] + specs
    pickers = [make_picker(s) for s in specs]
    for kv in args.picker_set:
        lab, _, nv = kv.partition(":")
        k, _, v = nv.partition("=")
        if k not in p:
            ap.error("no parameter %s" % k)
        hit = [pk for pk in pickers if pk.label == lab]
        if not hit:
            ap.error("no picker %s" % lab)
        hit[0].overrides[k] = parse_value(v)
    if args.efreeti_rows:
        pickers = efreeti_rows(pickers, args.efreeti_rows)
    if args.sustain_rows:
        pickers = sustain_rows(pickers, args.sustain_rows)
    print("magi_sim: seed %d, %d seeds per cell, %d pickers, eq_factor %s, firelash eq %s (BASE), csv %s"
          % (args.seed, args.seeds, len(pickers), p["eq_factor"], p["eq_firelash"], args.csv or "-"))
    for pk in pickers:
        print("  picker %-24s %s %s%s%s" % (pk.label, pk.kind, os.path.relpath(pk.path, ROOT), (" mode " + pk.mode) if pk.mode else "",
                                             ("  " + " ".join("%s=%s" % kv for kv in sorted(pk.overrides.items()))) if pk.overrides else ""))
        if pk.kind == "004":
            print("    hears %d live triggers%s" % (len(pk.triggers), (" from " + os.path.relpath(pk.trigger_root, ROOT))
                                                     if pk.trigger_root else " (no src_new tree)"))

    if args.trace:
        sid, _, sd = args.trace.partition(":")
        sc = [s for s in scen["scenarios"] if s["id"] == sid][0]
        si = scen["scenarios"].index(sc)
        for pk in pickers:
            pk.start()
            seed = (args.seed + si) * 1000003 + int(sd or 0)
            d = Duel(pk, picker_params(pk, p), rules, sc, seed)
            d.trace = []
            dead, t = d.run()
            print()
            print("%s, %s, seed %d: %s" % (pk.label, sid, seed, ("%s at %.1f s" % (dead, t)) if dead else "no kill"))
            for row in d.trace:
                print(row)
        return 0
    if args.sweep_all:
        return sweep_all(meta, p, pickers, rules, scen, args)
    if args.sweep:
        name, _, vals = args.sweep.partition("=")
        if name not in p:
            ap.error("no parameter %s" % name)
        if args.csv and os.path.exists(args.csv):
            os.remove(args.csv)
        for v in vals.split(","):
            q = dict(p)
            q[name] = parse_value(v)
            print("\n=== %s = %s ===" % (name, q[name]))
            table = run_table(pickers, q, rules, scen, args.seeds, args.seed, args.scenario)
            print_table(table, pickers, scen, args.scenario)
            if args.csv:
                write_csv(args.csv, table, pickers, scen, extra={"param": name, "value": q[name]})
    else:
        table = run_table(pickers, p, rules, scen, args.seeds, args.seed, args.scenario)
        print()
        print_table(table, pickers, scen, args.scenario)
        if args.csv:
            write_csv(args.csv, table, pickers, scen)
    print("\n%.1f s" % (time.time() - t0))
    return 0


def sweep_all(meta, p, pickers, rules, scen, args):
    """Each ranged parameter at its low and high edge (the rest at default): which scenarios fail per picker."""
    base = run_table(pickers, p, rules, scen, args.seeds, args.seed, args.scenario)
    fails0 = {pk.label: [s["id"] for s in scen["scenarios"] if (pk.label, s["id"]) in base and base[(pk.label, s["id"])]["verdict"] == "FAIL"] for pk in pickers}
    print("\nDefaults: failing scenarios per picker:")
    for pk in pickers:
        print("  %-16s %s" % (pk.label, ", ".join(fails0[pk.label]) or "none"))
    print("\nEdges (name = value: picker -> scenarios that FAIL; '=' when the same as the defaults):")
    for name, m in meta.items():
        if "range" not in m:
            continue
        for v in m["range"]:
            q = dict(p)
            q[name] = v
            t = run_table(pickers, q, rules, scen, args.seeds, args.seed, args.scenario)
            parts = []
            for pk in pickers:
                f = [s["id"] for s in scen["scenarios"] if (pk.label, s["id"]) in t and t[(pk.label, s["id"])]["verdict"] == "FAIL"]
                parts.append("%s: %s" % (pk.label, "=" if f == fails0[pk.label] else (",".join(f) or "none")))
            print("  %-24s %-6s [%s] %s" % (name, v, m["tag"], " | ".join(parts)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
