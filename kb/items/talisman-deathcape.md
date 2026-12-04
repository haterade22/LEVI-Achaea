---
topic: talisman-deathcape
confidence: mixed (tagged per claim)
sources:
  - kb/raw/help/19.24.2_death-talismans.txt
  - kb/raw/live/2026-12-04_talisman-info-deathcape.txt
  - kb/raw/players/deathcape-reset-user-2026-12-04.txt
code:
  - src_new/scripts/levi_ataxia/levi/levi_scripts/update_windows/007_showCape.lua
  - src_new/triggers/levi_ataxia/for_levi/leviticus/343_Cape_Stack.lua
  - src_new/triggers/levi_ataxia/for_levi/leviticus/deathcape/001_Death_Cape_Growing.lua
  - src_new/timers/levi_ataxia/for_levi/levi_062424/death_cape/001_Deathcape_Timer.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/014_Boon_Advisor.lua
last_verified: 2026-12-04
---

# The death cape (a sycophantic shoulder cape)

A Death set talisman that we wear. Each denizen we kill adds to our maximum health, up to 150% of the
standard maximum. The bonus goes away when we kill nothing for a time. In the Mnemosyne tower a full
stack is a third of our maximum health, and the boon screen, where we kill nothing, is where we lose it.

## Facts

- **Effect:** "killing a denizen confers a bonus to your total maximum health. This increases up to
  150% of standard maximum." Not against loyal entities. **CONFIRMED (HELP 19.24.2, TALISMAN INFO
  DEATHCAPE)**.
- **Kills to a full stack: 50.** **TOLD** (the maintainer, 2026-12-04). If the growth is linear, one
  kill adds 1% of the standard maximum: **INFERRED**, not measured. The code agrees on 50: the count
  stops at 50 (`update_windows/007_showCape.lua:56`).
- **Time to the reset: 3 minutes (180 s) from the last kill.** **TOLD** (another player, through the
  maintainer, 2026-12-04). HELP says only "if some time passes without killing a denizen". The code
  uses 240 s (`007_showCape.lua:19-46`, `build_windows/016_buildVitalBars.lua:406`): conflict #87 in
  [CONFLICTS.md](../CONFLICTS.md).
- **All at once, or step by step?** **UNKNOWN.** No source says. The code assumes all at once: at
  240 s, `zgui.clearCape()` sets the count to 0 (`007_showCape.lua:46`).
- **Line seen (ours):** "You feel a surge of energy course through your body as a sycophantic
  shoulder cape feeds upon the lifeforce of your fallen foe." Two triggers read it:
  `343_Cape_Stack.lua:35` (any item name) and `deathcape/001_Death_Cape_Growing.lua:35` (calls
  `zgui.renewCape()`, `:42`). No line is captured for the reset.
- **Boons that change it:** Death's Demise ("you can no longer benefit from the life-stealing effect of
  a death cape") and Gravedigger ("Your death cape can now stack up to 200% of your health")
  (`mnemosyne/010_Boon_Seed.lua:104,162`). Gravedigger is voided by Death's Demise
  (`014_Boon_Advisor.lua:142`).

## How to measure it

GMCP `Char.Vitals` gives `maxhp` on each prompt. The stack is `maxhp / standard maximum - 1`, where the
standard maximum is `maxhp` at a count of 0. Other things also change `maxhp` (Death's Demise, a
health boon, a constitution boon), so record the standard maximum again after each boon claim. From
the last kill, two times settle conflict #87 and the shape of the loss: the first drop of `maxhp`, and
the return to the standard maximum.

## What it means for our code

The boon screen holds us without kills. A claim also waits for its confirmation, and then the next
kill can take more time. The planned automatic pick (claim `cape-autopick`) claims the recommended boon
when the time since the last kill reaches the reset time minus 60 s. The 60 s is the maintainer's
margin (2026-12-04). It does nothing while we hold Death's Demise.

## Conflicts

- #87: the reset time, 180 s (TOLD) against the code's 240 s. Settle it with the measurement above.
