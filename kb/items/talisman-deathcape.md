---
topic: talisman-deathcape
confidence: mixed (tagged per claim)
sources:
  - kb/raw/help/19.24.2_death-talismans.txt
  - kb/raw/live/2026-12-04_talisman-info-deathcape.txt
  - kb/raw/players/deathcape-reset-user-2026-12-04.txt
  - kb/raw/live/master_of_four_proc_2026-11-29.txt
  - kb/raw/live/2026-12-04_deathcape-kill-line-two-rows.txt
code:
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/021_Death_Cape.lua
  - src_new/triggers/levi_ataxia/for_levi/leviticus/343_Cape_Stack.lua
  - src_new/scripts/levi_ataxia/levi/levi_scripts/update_windows/007_showCape.lua
  - src_new/timers/levi_ataxia/for_levi/levi_062424/death_cape/001_Deathcape_Timer.lua
  - src_new/scripts/levi_ataxia/levi/levi_scripts/build_windows/016_buildVitalBars.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/014_Boon_Advisor.lua
  - src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/130_Claim_Another_Boon.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/genrunning/001_Bashing_API.lua
last_verified: 2026-12-04
---

# The death cape (a sycophantic shoulder cape)

A Death set talisman that we wear. Each denizen we kill adds to our maximum health, up to 150% of the
standard maximum. The bonus goes away when we kill nothing for a time. In the Mnemosyne tower a full
stack is a third of our maximum health, and the boon screen, where we kill nothing, is where we lose it.
Its record in the card database ([cards.json](cards.json), key `deathcape`) ranks it first among our bashing aids;
this page stays the home of how the stack is measured.

## Facts

- **Effect:** "killing a denizen confers a bonus to your total maximum health. This increases up to
  150% of standard maximum." Not against loyal entities. **CONFIRMED (HELP 19.24.2, TALISMAN INFO
  DEATHCAPE)**.
- **Kills to a full stack: 50.** **TOLD** (the maintainer, 2026-12-04). One kill adds 1% of the standard
  maximum: **INFERRED** from our wade log (below), not measured kill by kill. The code counts to 50
  (`mnemosyne/021_Death_Cape.lua:70`, `C.FULL`).
- **GMCP `Char.Vitals.maxhp` carries the stack.** **INFERRED (OURS, the wade log in the Mudlet profile,
  `wades/2026-12-03_150638.jsonl` and `2026-12-04_093109.jsonl`, not in git):** our maximum outside the
  tower is 8915, and a WADE STATUS row read 13372 = 1.5 x 8915 at ripple 5 of one wade and ripple 17 of
  another; other rows moved in steps of 89 or 90, 1% of 8915 (11856, 11946, 12035). This is what lets the
  code measure the stack. Between ripples 19 and 33 of the wade of 2026-12-03 the rows stayed within one
  or two steps of 11856: the stack did not last from one ripple to the next.
- **Time to the reset: 3 minutes (180 s) from the last kill.** **TOLD** (another player, through the
  maintainer, 2026-12-04). HELP says only "if some time passes without killing a denizen". Conflict #87
  in [CONFLICTS.md](../CONFLICTS.md): the code uses the told 180 s until it has measured a reset (below).
- **All at once, or step by step?** **UNKNOWN.** No source says. The code records both the first drop
  of `maxhp` and its return to the standard, so a measurement answers it. Inside the 8 s window after a
  claim or GO! the code ASSUMES all at once: only a fall onto the standard is taken as the reset there
  (`capeFall`, `021:383`); a reset in steps would be read as the boon's or the affix's change.
- **Line seen (ours):** "You feel a surge of energy course through your body as a sycophantic shoulder
  cape feeds upon the lifeforce of your fallen foe." 127 columns: **it reaches Mudlet in two rows**,
  "...feeds upon the lifeforce of your " and "fallen foe." (**CONFIRMED, OURS:** the live buffer,
  2026-12-04, read with the Mudlet MCP: 79 cape lines in the last 20,000 rows, every one split there;
  `raw/live/2026-12-04_deathcape-kill-line-two-rows.txt`).
  A paste shows it whole (`raw/live/master_of_four_proc_2026-11-29.txt:18`). Until 2026-12-04 both
  triggers that read it anchored on the whole line and never matched: no kill was ever counted. Trigger
  `343_Cape_Stack.lua:35` now matches up to "feeds upon the lifeforce". No line is captured for the reset.
- **Boons that change it:** Death's Demise ("you can no longer benefit from the life-stealing effect of
  a death cape") and Gravedigger ("Your death cape can now stack up to 200% of your health")
  (`mnemosyne/010_Boon_Seed.lua:104,162`). Gravedigger is voided by Death's Demise
  (`014_Boon_Advisor.lua:142`).
- **A boon that moves `maxhp` per kill:** Bodybuilder ("Each kill on a denizen grants you 3 additional
  maximum health", 6 with its echo; **SEED**, `010_Boon_Seed.lua:72`, not measured by us). That health is
  not the cape's, so the code raises the standard by it at each kill while the boon is held this run
  (`C.bodybuilder`, `021:203`; 3 for each claim of it in the run, more than two claims **INFERRED**).
  Without it a reset fell 0.9% above the standard after 30 kills and was never seen.

## How it is measured (`021_Death_Cape.lua`)

- **The standard maximum** is `maxhp` while no stack is known (count 0) (`C.onVitals`, `:423`). A boon
  claim (from the send, `C.onClaimSent` `:536`) and a wave's start (GO!, an affix) open an 8 s window in
  which the standard moves with `maxhp` by the same factor (`C.rebase`, `:405`), except for a fall onto
  the standard 60 s or more after the last kill: that is the cape's own reset, measured as any other
  (`capeFall`, `:383`). A new run, its end, a pause (WADE STILL) and leaving the tower end the measurement
  of that cycle, and with no stack known the standard is taken again (`C.onRunEdge`, `:705`). `maxhp`
  below the standard lowers it (boons gone, or a standard taken over a stack). Stack = `maxhp / standard
  - 1`, under 0.5% is none (`C.stackPct`, `:163`).
- **A standard that may hold a stack.** A standard taken while no reset has been seen this session (Mudlet
  started in the middle of a wade) is marked: while the mark holds, a reading at the standard is not "no
  stack", the count is not ended at the standard, and the kill count decides the pick. The mark ends when
  `maxhp` falls from above the standard to it or below (`track`, `:343`).
- **GMCP comes before the text.** When an event's line arrives, the code has already read the `maxhp` that
  the event brought. So a new sample is held 3 s (`C.PENDING`) and saved only if no run edge, pause,
  leave or death comes in that time (`hold`, `:305`; `dropPending`, `:313`; the death from
  `genrunning/001_Bashing_API.lua:172`). While a SURVEY ask is open (`ataxiaTemp.mnemLeftTimer`,
  `basher/001_Bashing_Functions.lua:2144`: when the run's end was missed, the leave comes only from it, after
  up to three 2 s windows) the sample waits longer (`surveyOpen`, `:271`). A run edge also takes back a
  sample saved within its lookback + 3 s (`C.onRunEdge`), with one echo. GO! undoes what its own reading
  (the one within 0.25 s before the line) did, and opens its window from the reading before it
  (`C.rebase`). The first kill inside a window takes back the rise of its own reading and closes the window
  (`C.onKill`, `:457`). A death ends an open window and takes the standard again at the next reading
  (`C.onDeath`, `:485`): a window would carry the death's change of `maxhp` into the standard.
- **The reset time:** from the last kill, the first drop of `maxhp` with no kill in between and the return
  to the standard are one sample, saved in `ataxia.settings.cape.samples` (the last 10). A drop counts only
  when the reading before it is at most 5 s old (`C.RECENT`: after a longer quiet the drop happened
  somewhere in it, and the late reading would make a reset that is too long), and only at margin + 30 s
  or more after the last kill (`C.minSample`, `:110`: the screen opens at the wave's last kill, so a
  shorter reset leaves no time to read it). The smallest such drop is the reset time once one exists; else
  the told value, `ataxia.settings.cape.reset` (default 180, read with `or` and written only when set) (`C.resetSecs`,
  `:137`). A death ends the cycle (no sample).

## What it means for our code

Built 2026-12-04 (claim `cape-autopick`): the boon screen holds us without kills, a claim waits for its
confirmation, and the next kill can take more time.

- **One owner of the kill:** trigger 343 calls `ataxiaCape.onKill` (`021:457`): the stamp of the last
  kill (getEpoch, `ataxiaTemp.cape.lastKill`) and the count (at most 50). A death reaches the cape from the
  real death path once it is a death: trigger 407 (or 406) -> `ataxiaBasher_onDeath`
  (`genrunning/001_Bashing_API.lua:172`), below the Wrath and Righteousness hold (a save is no death). The
  cape window
  (`update_windows/007_showCape.lua:48-94`), its timer (`death_cape/001_Deathcape_Timer.lua`) and the
  vital bar (`build_windows/016_buildVitalBars.lua:395`) read `ataxiaCape.view()`: the same reset time,
  not 240 s. The old DeathCape trigger is deleted.
- **The boon screen line:** `cape: +38% health, 41 s left` (`C.screenLine`, `021:229`, printed by
  `014_Boon_Advisor.lua:986`). None with no cape kill this session, with no stack, or with Death's Demise
  held.
- **The automatic pick** (`C.plan`, `021:636`): while the offer screen is open and unclaimed, without
  Death's Demise, with a kill since the stack last ended, and with a stack (or kills counted when the stack
  is not measured yet, or the standard may hold one): when the time since
  the last kill reaches reset - margin (margin `ataxia.settings.cape.margin`, default 60 s, the
  maintainer's), it claims the option the advisor marks RECOMMEND (`M.recommendOf`,
  `014_Boon_Advisor.lua:864`) through the BOON CLAIM alias, so the claim waits for the game's answer like
  one by hand. One timer on `ataxiaTemp.cape.timer`, killed when the screen closes, a claim goes out, a
  kill comes (then armed again from the new stamp), the run ends, we leave the tower or the pick is
  switched off. No clean RECOMMEND, or a refusal: a warning with the reason and the seconds left, no
  guess, and never a second claim for one pick. Every decision is a decision log row (system `cape`)
  and one echo; with no cape kill this session the row only.
- **A second pick** (Negotiator's Prospero's Fortune): the game answers the claim with `Claim another
  boon.` and prints no new screen ([mechanics/mnemosyne-boons.md](../mechanics/mnemosyne-boons.md)).
  Trigger `mnemosyne/130_Claim_Another_Boon.lua` calls `C.onAnotherPick` (`021:554`): the screen opens
  again with its options less the one claimed, and the pick claims the RECOMMEND that the advisor's own
  ranking (`M.rankOffer`, `M.recommendOf`) gives for the options left, never one that is no longer offered
  (`C.recommendation`, `021:607`). No clean RECOMMEND among them: a warning, no guess.
- **Commands:** `mnem capepick [on|off|at <s>|reset <s>|forget]`
  ([05-commands.md](../../.claude/projects/mnemosyne/05-commands.md)). A value out of range names its limit.
- **NOT SEEN LIVE:** the automatic claim, the second pick, the drop of `maxhp` at the reset (and whether
  the game sends Char.Vitals at it, or only with the next prompt: a reading more than 5 s after the one
  before is no sample), the 8 s window after a claim (when the game's new `maxhp` arrives), whether GO!'s
  own `maxhp` comes before its line and how long before (OPEN: an affix reading more than 0.25 s before
  GO! is read as a drop), the `maxhp` at a death, and Bodybuilder's gain per kill.

## Conflicts

- #87: the reset time, 180 s (TOLD); the code learns the real one from `maxhp`. Open until a sample is
  recorded (`mnem capepick` lists them).
