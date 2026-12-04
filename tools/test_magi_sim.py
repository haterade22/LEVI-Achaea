"""Tests for the Magi duel simulator (tools/sim/magi/magi_sim.py).

    /c/Python314/python -B tools/test_magi_sim.py

1. The REAL offense picks: hand-worked states run through mage/004_Magi_Offense.lua (lupa, Lua 5.1, the test mocks and
   tools/sim/magi/harness.lua) and must give the exact command read off the code (004 line numbers in each test).
2. The engine's hand-worked rounds: one spell on a known victim, the afflictions, burns and resonance it must leave.
3. Known cases from filed logs: our two Aegoth fights (2026-12-01) replayed cast by cast must give the resonance level of
   every 'You are now ... resonant' line, at both ends of the fade range; Tabethys's three casts must give the prompt's
   resonance bars and the order in which they fade.
4. The plumbing: a picker from another 004 file gets its own row; the same seed gives the same table.
Exit 2 (NOT RUN) when lupa is missing.
"""
import json
import os
import shutil
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "sim", "magi"))
import magi_sim as M  # noqa: E402

if M.lupa is None:
    print("NOT RUN: test_magi_sim needs lupa with Lua 5.1 (use /c/Python314/python)", file=sys.stderr)
    sys.exit(2)

P = M.param_values(M.load_params())
R = M.Rules()
SCEN = M.load_scenarios()
S1 = SCEN["scenarios"][0]
REAL = "004:%s" % M.OFFENSE


def snap(**kw):
    """A snapshot as the engine hands it to a picker: a fresh target, no insulation, health known at 100."""
    s = {"now": 100.0, "air": 0, "fire": 0, "water": 0, "earth": 0, "burns": 0, "conflagrated": False,
         "scalded": False, "calcifiedTorso": False, "shalestorm": False, "spark": False, "hpKnown": True,
         "hp": 100, "shield": False, "affs": {"nocaloric": 1}}
    affs = kw.pop("affs", {})
    s.update(kw)
    s["affs"] = dict(s["affs"], **affs)
    if s["burns"] > 0:
        s["affs"]["burning"] = 1
    if s["shield"]:
        s["affs"]["shield"] = 1
    return s


class NullPicker:
    label = "null"

    def start(self):
        pass

    def pick(self, s):
        return "cast magma at Victim"

    def after(self, *a):
        pass


def duel(scen=None, seed=7):
    return M.Duel(NullPicker(), dict(P), R, scen or S1, seed)


class RealOffensePicks(unittest.TestCase):
    """Each expected command is read off 004_Magi_Offense.lua by hand (the line that returns it)."""

    @classmethod
    def setUpClass(cls):
        cls.pk = {m: M.make_picker("now-%s=%s:%s" % (m, REAL, m)) for m in ("fire", "lock", "waterroute")}

    def pick(self, mode, **kw):
        pk = self.pk[mode]
        pk.start()
        return pk.pick(snap(**kw))

    def test_fresh_fire_target_gets_magma(self):
        # P1-P8 all fail on a fresh target; fire mode: P9 'not scalded' -> magma (:643).
        self.assertEqual(self.pick("fire"), "cast magma at Victim")

    def test_scalded_earth1_falls_back_to_bombard(self):
        # P9 skipped (scalded), P10-P13 fail (no shivering, no torso, no burns, earth 1); selectFallback :1144.
        self.assertEqual(self.pick("fire", scalded=True, earth=1, fire=1), "cast bombard at Victim")

    def test_shalestorm_up_gives_scintilla(self):
        # P5 (:604): shalestorm, no torso, no spark, earth 2, burns 1 (under 5, not >= 2).
        self.assertEqual(self.pick("fire", scalded=True, earth=2, fire=1, burns=1, shalestorm=True),
                         "staffcast scintilla at Victim")

    def test_destroy_under_35_not_at_37(self):
        # P1 (:551): conflagrated and health under destroyThreshold 35 (:71).
        self.assertEqual(self.pick("fire", conflagrated=True, burns=2, hp=30), "cast destroy at Victim")
        self.assertNotEqual(self.pick("fire", conflagrated=True, burns=2, hp=37), "cast destroy at Victim")

    def test_shield_with_kill_waiting_gets_erode(self):
        # P2 (:557): shielded and destroy waits -> selectMeteorite(kill) -> erode maintain (:430).
        self.assertEqual(self.pick("fire", conflagrated=True, burns=2, hp=30, shield=True),
                         "cast erode at Victim maintain")

    def test_unknown_health_never_destroys(self):
        # getTargetHP (:360) returns 100 without a reading; P1 needs under 35.
        self.assertNotEqual(self.pick("fire", conflagrated=True, burns=2, hpKnown=False, hp=None),
                            "cast destroy at Victim")

    def test_lock_opens_with_horripilation(self):
        # selectLockSpell (:772-778): no waterbond/blistered/paralysis/anorexia, fire 0 -> horripilation.
        self.assertEqual(self.pick("lock"), "staffcast horripilation Victim")

    def test_waterroute_frozen_unknown_health_glaciates(self):
        # waterRoutePick (:1000-1009): frozen, water 2 and air 2, health unknown -> glaciate.
        self.assertEqual(self.pick("waterroute", water=2, air=2, hpKnown=False, hp=None, affs={"frozen": 1}),
                         "cast glaciate at Victim")


class EngineRounds(unittest.TestCase):
    """One spell on a known victim (WIKI/record effects as magi_sim.py states them)."""

    def test_dehydrate_on_weary_target(self):
        d = duel()
        d.affs.add("weariness")
        self.assertEqual(d.cast("dehydrate", None), 2.3)
        self.assertEqual(d.burns, 1)                        # weary -> a stack of burning
        self.assertEqual((d.res["fire"], d.res["water"]), (1, 1))
        self.assertTrue({"nausea", "weariness", "frostbite"} <= d.affs)   # minor water: frostbite

    def test_freeze_with_frostbite_and_insulation(self):
        d = duel()
        d.insulation = True
        d.affs.add("frostbite")
        d.res["water"] = 1                                  # water 1 -> 2 gives stuttering, not frostbite again
        d.cast("freeze", None)
        self.assertFalse(d.insulation)
        self.assertIn("shivering", d.affs)                  # stripped AND struck (frostbite record)
        self.assertNotIn("frostbite", d.affs)

    def test_magma_into_moderate_fire_on_scalded_target(self):
        d = duel()
        d.res["fire"] = 1
        d.scald()
        d.cast("magma", None)
        self.assertEqual((d.res["fire"], d.res["earth"]), (2, 1))
        self.assertEqual(d.burns, 1)                        # moderate fire on a scalded target: ablaze

    def test_destroy_at_40_not_41(self):
        d = duel()
        d.conflagrated, d.burns, d.hp = True, 2, 41.0
        self.assertIsNone(d.cast("destroy", None))
        self.assertEqual(d.refused_destroy, 1)
        d.hp = 40.0
        self.assertEqual(d.cast("destroy", None), 3.6)
        self.assertEqual(d.dead, "destroy")

    def test_glaciate_needs_water2_air2(self):
        d = duel()
        d.affs.add("frozen")
        d.res.update(water=1, air=2)
        self.assertIsNone(d.cast("glaciate", None))
        d.res["water"] = 2
        self.assertEqual(d.cast("glaciate", None), 3.0)
        self.assertEqual(d.hp, 65.0)                        # glaciate_dmg 35 at dmg_scale 1

    def test_emanation_earth_slays_serious_trauma(self):
        d = duel()
        d.res["earth"] = 3
        d.affs.add("serioustrauma")
        d.cast("emanation", "earth")
        self.assertEqual(d.dead, "emanation earth")

    def test_shield_takes_a_spell_but_not_a_meteorite(self):
        d = duel()
        d.shield = True
        d.cast("magma", None)
        self.assertEqual((d.blocked, d.res["fire"]), (1, 0))
        d.cast("meteorite", "flaming")
        self.assertEqual((d.res["air"], d.res["fire"]), (1, 1))   # grows at the cast, through the shield (OURS)


def load_cases():
    with open(os.path.join(HERE, "sim", "magi", "logcases.json"), encoding="utf-8") as fh:
        return json.load(fh)


def secs(hms):
    h, m, s = hms.split(":")
    return int(h) * 3600 + int(m) * 60 + float(s)


class LogReplays(unittest.TestCase):
    def test_our_aegoth_fights_resonance(self):
        doc = load_cases()
        w = doc["window"]
        for fade in (P["fade_lo"], 8.55, P["fade_hi"]):
            for case in doc["cases"]:
                d = duel()
                d.fade = fade
                t0 = secs(case["events"][0]["t"])
                for ev in case["events"]:
                    t = secs(ev["t"]) - t0
                    if "cast" in ev:
                        d.advance(t)
                        d.cast(ev["cast"], ev.get("arg"))
                        continue
                    where = "%s:%s at fade %s" % (case["source"], ev["line"], fade)
                    if ev.get("fade"):
                        d.advance(t - w)
                        for pl, lvl in ev["expect"].items():
                            self.assertEqual(d.res[pl], lvl + 1, "%s %s before the fade" % (where, pl))
                        d.advance(t + w)
                    else:
                        d.advance(t)
                    for pl, lvl in ev["expect"].items():
                        self.assertEqual(d.res[pl], lvl, "%s %s" % (where, pl))

    def test_tabethys_bars(self):
        bars = load_cases()["bars"]
        d = duel()
        d.fade = 8.55
        for (spell, t, _line), want in zip(bars["casts"], bars["after_each_cast"]):
            d.advance(t)
            d.cast(spell, None)
            self.assertEqual(sorted(v for v in d.res.values() if v), want, "after %s at %s" % (spell, t))
        seen, last = [], None
        t = bars["casts"][-1][1]
        while t < 40:
            t += 0.05
            d.advance(t)
            now = sorted(v for v in d.res.values() if v)
            if now != last:
                seen.append(now)
                last = now
        self.assertEqual(seen[1:3], bars["then"])           # seen[0] is the state after the last cast


class Plumbing(unittest.TestCase):
    def test_another_004_file_gets_its_own_row(self):
        tmp = tempfile.mkdtemp(prefix="magi_sim_test_")
        try:
            with open(os.path.join(M.ROOT, M.OFFENSE), encoding="utf-8") as fh:
                src = fh.read()
            self.assertIn("destroyThreshold = 35,", src)
            path = os.path.join(tmp, "004_copy.lua")
            with open(path, "w", encoding="utf-8") as fh:
                fh.write(src.replace("destroyThreshold = 35,", "destroyThreshold = 41,"))
            now = M.make_picker("now=%s:fire" % REAL)
            copy = M.make_picker("copy=004:%s:fire" % path)
            s10 = SCEN["scenarios"][9]
            a = M.run_cell(now, P, R, s10, 20, 3)
            b = M.run_cell(copy, P, R, s10, 20, 3)
            self.assertEqual(b["first"].get("destroy", 0), 20)          # health 30-40 is always under 41
            self.assertLess(a["first"].get("destroy", 0), 20)          # 35 misses the fights started at 35-40
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_same_seed_same_table_and_water_runs_the_fire_tree(self):
        fire = M.make_picker("f=%s:fire" % REAL)
        water = M.make_picker("w=%s:water" % REAL)
        a = M.run_cell(fire, P, R, S1, 5, 11)
        b = M.run_cell(fire, P, R, S1, 5, 11)
        c = M.run_cell(water, P, R, S1, 5, 11)
        self.assertEqual((a["kills"], a["median"], a["seq"]), (b["kills"], b["median"], b["seq"]))
        self.assertEqual((a["kills"], a["median"], a["seq"]), (c["kills"], c["median"], c["seq"]))

    def test_lua_picker_file(self):
        pk = M.make_picker("pf=lua:tools/sim/magi/pickers/player_fire.lua")
        pk.start()
        self.assertEqual(pk.pick(snap()), "cast magma at Victim")


if __name__ == "__main__":
    unittest.main(verbosity=1)
