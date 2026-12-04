---
topic: mechanics
confidence: mixed (tagged per claim)
sources:
  - kb/raw/help/13.8_adventurer-vs-denizen-combat.txt
  - kb/raw/help/19.10.2_offensive-artefacts.txt
  - kb/raw/abadmin/emulation_guidedstrike_2727.txt
  - kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt
  - kb/raw/logs/ours/2026-12-01_091132_Aegoth.log
  - kb/raw/logs/ours/2026-10-28_073547_Tabethys.log
code:
  - src_new/triggers/levi_ataxia/for_levi/leviticus/334_Crits.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/020_Wade_Log.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/014_Boon_Advisor.lua
  - tools/wade_stats.py
last_verified: 2026-12-04
---

# Critical hits against denizens

A critical hit multiplies the damage of one attack. Against denizens it is most of our damage: in the session below a crit averaged
about 13x. So a boon that adds crit chance or crit damage is worth what our own crit rate and tiers make it, and those we now measure
(the wade log, `out`: `.claude/projects/mnemosyne/10-wade-log.md`, "Our hits").

## The tiers

**BASE, CONFIRMED (HELP 13.8, captured 2026-12-04 with `help critical`).** "Higher experience levels provide the benefit of critical
hits, which will come more often as you rise farther."

| Line word | Multiplier | Source |
|---|---|---|
| CRITICAL | 2x | HELP 13.8 |
| CRUSHING CRITICAL | 4x | HELP 13.8 |
| OBLITERATING CRITICAL | 8x | HELP 13.8 |
| ANNIHILATINGLY POWERFUL CRITICAL | 16x | HELP 13.8 |
| WORLD-SHATTERING CRITICAL | 32x | HELP 13.8 |
| plane-razing | **64x, UNCONFIRMED** | not in HELP 13.8 (below) |

**The plane-razing tier (READ, multiplier UNCONFIRMED).** HELP 13.8 names five tiers. Three texts name a sixth:
- The Mnemosyne boon Borrowed Power: "Your critical hits can now reach plane-razing level without requiring paragons or the Psion
  class. This does not stack with those effects, however." (`mnemosyne/010_Boon_Seed.lua:74`)
- Psion Guidedstrike: "you will be able to potentially deal up to plane-razing critical strikes" (`kb/raw/abadmin/emulation_guidedstrike_2727.txt`).
- The paragon: our armour holds "a crucious paragon ... critical level gambling" (`kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt`,
  09:45:44).

No text gives its multiplier. The boon Worldreaver says "Your plane-razing critical hits will now rend creation, dealing 128 x damage"
(`010_Boon_Seed.lua:393`), so without it the tier is below 128. Our code counts it as 64, the next doubling: `TIER_MULT` in
`tools/wade_stats.py` and `R.critTier` in `mnemosyne/020_Wade_Log.lua`. A crit line of each tier is now kept (below), but its damage
against a plain hit is the only way to read the multiplier, and the measured ratio (below) mixes all tiers.

## The line

"You have scored a CRUSHING CRITICAL hit!" (trigger `334_Crits.lua`, `^You have scored (a|an) (.+)!$`). It comes BEFORE the damage rows
of its attack. 334 deletes the line while the basher runs (not in manual mode), so our own logs have none of our crit lines: kb/raw has
only other players' ("Saibel has scored a CRUSHING CRITICAL hit!", `kb/raw/logs/ours/2026-12-01_091132_Aegoth.log:6462`; "Tabethys has
scored an ANNIHILATINGLY POWERFUL CRITICAL hit!", `2026-10-28_073547_Tabethys.log:776`). 334 and 020 read the tier by one word:
crushing, obliterating, annihilating, shattering, plane; anything else is 2x. The words "shattering" and "plane" are UNCAPTURED in our
lines. **To capture them:** since 2026-12-04 the wade log keeps the first line of each tier in a session as the game wrote it
(`out.lines` of the rip row, column `lines` of the table `offence`).

## Our crits (OURS)

**MEASURED, our Magi, the session of 2026-12-04, `bashStats.criticals` since login** (read live by the coordinating session):

| Tier | 2x | 4x | 8x | 16x | 32x | plane | all |
|---|---|---|---|---|---|---|---|
| Crits | 40 | 185 | 148 | 84 | 44 | 34 | 535 |

At 64x for plane-razing the mean multiplier is (2x40 + 4x185 + 8x148 + 16x84 + 32x44 + 64x34) / 535 = 6932 / 535 = 13.0x. The lowest
tier is the rarest: at our level most crits are 4x or 8x. A plane tier of 128x would make it 17.0x.

Our crit chance includes the Stygian pendant, +6% (`docs/my-artefacts.md`; the artefact text: "increases your chance of critical hits
by 6%", `kb/raw/help/19.10.2_offensive-artefacts.txt`). The rate of our attacks (crit attacks / attacks) and the tiers per class and
depth are in the wade report ("Our hits"), from the wades recorded since 2026-12-04.

## The open question: does "+3% critical strike chance" add 3 points?

**UNKNOWN.** The game's texts say "3% increased critical strike chance" (Lady Luck's Legacy), "Gain 5% critical strike chance" (Single
Minded Focus), "increases your chance of critical hits by 6%" (the pendant). Each can mean +3 points (30% -> 33%) or x1.03 (30% ->
30.9%). The boon screen ASSUMES points, and says so on its row ("if it adds 3 points"; `014_Boon_Advisor.lua`, `M.offenceGain`).

**How our data settles it.** `wade_stats.crit_check` compares, per class, the crit rate of recorded ripples with no crit-chance boon
held against the ripples with one, and prints what each reading predicts for the second side (`add`: p0 + c/100; `mul`: p0 x (1 +
c/100), c the mean points held). The wade report shows it once each side has 30 ripples ("Does +N% crit chance add N points?"). A boon
whose crit chance has a condition (Razor Clarity: "while benefitting from the emulation clarity defence") keeps its ripples out of both
sides. Deeper ripples hold more boons, so the two sides also differ in depth: a first look, not a proof.

**A second check.** The measured ratio of a crit attack's damage to a plain attack's (`ratio` in `wade_stats.offence`, the report only)
should be near the mean multiplier M. Two things bend it: one attack can hit several denizens (a cleave), and a crit attack is counted
as crit when ANY of its hits was one.
