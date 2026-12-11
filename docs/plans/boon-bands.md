# Plan: kind bands for the boon advisor (decided by debate; RELEASED in v4.7.644, live trial running)

Status (2026-12-08): the maintainer approved it (every band "Agreed"; "Proceed with your recommendations" on the result
and the live trial). BUILT in v4.7.644, branch `boon-bands`: see "What was built" at the end. The debate folder (rounds.md,
sim/sim.md, the replay code in sim/, v1-v6) is kept outside git at `C:/Users/mikew/source/repos/Achaea/boon-review/debate/`;
the paths below are relative to it. Decided by the boon debate (`docs/reviews/boon-debate-2026-12-08.md`). Built in
`mnemosyne/014_Boon_Advisor.lua` behind `ataxia.settings.mnemBandRank`.

The decided version (v6 of the debate), verbatim:

## Version 6 (final, round 5): kind bands, Defence above Immunity, Dead first, a Costly band

Rulings: rounds.md. Replay and tests: sim/sim.md (round 3; baseline ties by name; replay key `v4`).

## The rule

Sort by `(band, inner)`, highest first; ties by name. Test in this order; the first match sets the band:

| band | kind | who |
|---|---|---|
| 0 | Dead | conflicts with a held boon, inert, an immunity we already have with no other parsed benefit, Death's Demise or Gravedigger voided by the other |
| 5 | Health | Death's Demise, Gravedigger, and their echoes |
| 4.5 | Restoration, hurt | under 50% health (untested: the replay has no health) |
| 0.75 | Restoration | not hurt (it restores once: wasted at full health) |
| 0.5 | Costly | a permanent affliction we are not immune to, no moss/potash healing, lost shields, or a bad class synergy; stat trades stay inner; no move |
| 4 | Legendary | library rarity `legendary` |
| 3 | Defence | library category `Defence`; Maklak's Promise when its escape-wall rule applies |
| 2 | Immunity | grants an immunity to an affliction that we do not have now |
| 1 | Other | Offence, Utility, AOE, unknown, not in the library |

### Correction, 2026-12-11: resistance gains have a defence effect

`014` `bandTag` now marks a positive `+N% <type> resistance` or
`+N% resistance to all damage` score part as a defence gain. Kind 3 applies even
when the library calls the boon Utility. A resistance loss alone has no such tag.
The earlier Dead, Health, Costly and Legendary rules, and the verdict moves, still apply.
Ogre's Defence and Earthen Will therefore share kind 3. Combo chance adds inner
points and never moves a band. See `src_new/tests/test_boon_maintainer.lua`.

The original replay fixture stays intact. This correction changes its selections
on `w139 r9 s0` to Asphyxiation Mastery and `w3 r1 s0` to Stout.
`src_new/tests/test_boon_bands.lua` names both corrections beside the parity check.
The trial continues with its existing arm draws, counters and stop rules. No old
screen, arm or result is rewritten. Future screens use the corrected band rule;
both arms use the new class and usage scores. The pooled trial now spans scoring
policies, so its old replay agreement is not evidence for the corrected policy.

TASK B also makes Deliquesce and unused Haskor's Bravado Costly. Maklak retains
its defence kind when its wall is usable, even if its measured benefit is zero.
Oracle and Fae-Lapse use kind 3 for their denial effect. Their inner denial value
comes from the share of hits denied; their rarity credit is removed from that
value so a small proc share does not outrank constitution on rarity alone.

Inner = today's `M.scoreBoon` score minus the category part and the Death's Demise/Gravedigger top tier; in band 4
also minus a legendary or mythical rarity and its "rarity does not buy a cost" cancel. Every other part stays.

Moves (clipped to -1..+1; any -1 wins; bands 0, 0.5, 0.75, 4.5 and 5 never move):
1. Verdict (`tools/wade_stats.py`, sure >= 0.90, held in >= 10 wades): good +1 (not with a bad class synergy), bad -1
   (not when move 3 applies). A bad verdict on band 1: -30 inner.
2. Obligate Carnivore not held: +1.
3. An immunity that ends a permanent affliction we carry: +1 (rare; not replayable).
4. Band 4 never enters band 5: a +1 there is +30 inner.

Pick count: shown on each row, never scored.

Reroll hint: every option Dead, or the best is band 0.5 or 0.75, or it is band 1 with an old score under
`rerollBelow` or a bad verdict.

Live (main 014): band 0 sets `r.blocked` (also a voided DD/GD, 014:555, and a redundant immunity, 014:716); each row
shows its band; the margin reads "band X vs band Y", or the inner gap in one band (today's 014:1395 prints a negative
gap); the herb-healing cost skips a held boon's echo (014:766); the band tables are file locals (a table on `M` is
saved and merged back at login, 014:912). Off: `ataxia.settings.mnemBandRank = false`.

## The measured result (sim/sim.md, out of sample, post-selection)

Paired diff: on screens where the top differs from today's, the new top minus today's top. Matched = held minus
ripple-matched wade ends; per 100 = wade ends per 100 ripples held. Negative = fewer ends. 95% = bootstrap over wades.
Both splits shaped the design for five rounds, so the intervals are not a validation. The replay's static top
matches the live advisor on 102 of 140 logged screens (72.9%).

| version (sim key) | split | changed | agrees | matched [95%] | per 100 [95%] | costly / dead tops |
|---|---|---|---|---|---|---|
| today, ties by name (`current`) | both | 0 | 59-60% | 0 | 0 | 6 / 4, 0 |
| maintainer's order as bands (`plan_1`) | A / B | 764 / 707 | 58% / 59% | +0.62 [+0.34,+0.89] / +0.30 [+0.05,+0.56] | +0.18 / +0.39 | 15 / 18, 6 / 1 |
| v6 with Immunity above Defence (`v4_swap`) | A / B | 621 / 587 | 58% / 58% | +0.55 [+0.26,+0.87] / +0.35 [+0.07,+0.68] | +0.14 [-0.04,+0.32] / +0.59 [+0.38,+0.83] | 0 / 0 |
| **v6** (`v6`, sim.md "Final v6") | A / B | 618 / 622 | 57% / 56% | **-0.36 [-0.69,-0.04] / -0.55 [-0.76,-0.34]** | -0.28 [-0.47,-0.09] / -0.16 [-0.33,+0.03] | 0 / 0 |

Over all screens, per 100: 5.55 against today's 5.61 (-0.06). The band-4 cap, the rarity cancel, the Gravedigger
rarity, the Outlaw case and the redundant-immunity rule change no replayed screen or are untested (rare). Selection
is not ruled out: after a DECLINED immunity screen, wade ends are 0.78 of expected [0.51, 1.16]; late minus early
after the first immunity +0.52 [-0.55, +1.61]; test (b) is invalid (no wade can end before its pick). Defence
above Immunity is the replay's answer, not proof.

Not in the replay: health, the wade log's shares (020), armour (Forgeweaver), the combo catalogue, clear time, a
pick's effect on later screens and on how deep the wade goes, rerolls, multi-take screens, quits (stored as losses),
downsides the advisor does not parse (Catastrophic Mixture, Pain Procrastinator, Stone Stomach). Class is inferred
for 189 of 201 wades. The player sees each band, so a live test is not blind and he can copy it on off wades.

## The live trial (a guardrail, not proof)

Only while `mnemBandRank` is unset AND the wade analysis runs on this machine (`insights.json` holds `bstat`; the maintainer's
decision of 2026-12-08, vNEXT: another player has no analysis, so for him unset is today's sort, with no draw and no row):
each wade draws its arm at its first screen, in pairs (on, off; then off, on)
inside (class, season), stored in the run history (`history.bandArm`, written at the draw); the trial never writes
the setting. Primary: on minus
off, wade ends per 100 ripples, a marked quit counted as an end, bootstrap over wades; quit share printed by arm.
At 40 and 80 wades (the FIRST 40 or 80 trial wades by their start, at least 15 a side, one fixed sample; vNEXT: the look used
all wades before, so each run of the task peeked at a growing sample): later draws go off if that interval is wholly above 0, or if the on-arm
override rate on screens where the two tops differ minus the off-arm rate on such screens is wholly above 0. The
maintainer decides from the page; 80 wades see only a large harm (about +-2.4 per 100).

## Edge cases

- Death's Demise and Gravedigger on one screen: both band 5; once one is held, the other is Dead.
- A legendary immunity (Unhurried): band 4. A costly legendary: band 0.5 (more than one band down: the maintainer's
  rule of v4.7.331 on an uncurable cost, against his "one band": his choice on the page).
- Season 3 (2026-12-18): a boon whose text changes loses its verdict move until it has new wades.

## Decided after the plan

- **No stat band** (the maintainer, 2026-12-09 01:18 UTC: "stat band no"). The replay's `v6_stat` (a band 3.5 for a net
  stat gain, after Legendary) was mixed, and it is not built: a stat boon moves up one band only through a good verdict
  of our wades, as Strength of Lessers does, which move 1 already does.

## What was built (v4.7.644)

| Plan item | Where | State |
|---|---|---|
| The bands, tested in order (Dead, Health, Restoration hurt / full, Costly, Legendary, Defence with Maklak's escape wall, Immunity, Other) | `014` `M.bandOf`; the kind of each score part by its `why` text (`bandTag`) | built |
| Inner = score less the category, the DD/GD top tier, and in band 4 (only; a costly legendary keeps them) a legendary/mythical rarity and its cancel; no clamp | `014` `M.bandOf` | built |
| Moves 1-4, clipped, any -1 wins; 0, 0.5, 0.75, 4.5, 5 never move; band 4 + 1 = +30 inner | `014` `M.bandOf` | built |
| Verdict and pick count | `tools/wade_report.py` writes `bstat` (`[verdict or "", wades held, offered, taken]`) into `insights.json`; `020` `R.boonStat` reads it; `014` `M.boonStatOf` | built; a verdict moves from 10 wades held |
| Pick count on each row | `014` offer summary: `taken N of M` after the band | built (bands on only) |
| Sort `(band, inner)`, ties by name | `014` `M.applyBands`, `M.rankOffer(list, ctx, W, bands)` | built; `bands = false` is today's sort |
| Reroll hint | `014` `M.bandRerollHint` | built |
| Band 0 sets `r.blocked` (also a voided DD/GD and a redundant immunity with no other benefit) | `014` `M.applyBands` | built; a block that the bands set carries `r.bandBlocked`. With every option band 0 there is no RECOMMEND, but the cape pick (021 `bandZeroPick`) claims the first option with a band block only (never a conflict from `scoreBoon`, never a harmful one: "pointless beside" Death's Demise or Gravedigger, or a cost we are not immune to); a costly (0.5) RECOMMEND gives way to such a harmless option; the same rules hold with the bands OFF (they read the scoreBoon flag and part, not band fields); the armed notice names the pick or says "no claim" (vNEXT, rules of 2026-12-09); the harm test is `014` `M.harmOf` for both orders (no shields and no moss/potash healing count, a bad class fit and a curable cost do not) |
| Each row shows its band; the margin reads "band X vs band Y" or "by N inside band X" | `014` offer summary, `M.bandMargin` | built |
| The herb-healing cost skips a held boon's echo | `014` `M.scoreBoon` | built (both arms: a scoring fix) |
| Band tables are file locals | `014` (`BAND_*` locals) | built |
| The live trial: arm drawn at the first screen, in pairs (on, off; off, on) inside (class, season); one arm a wade over a restart, a reimport at the first screen, a resume and a new run number; never writes the setting; printed once a wade, and again after a reload (`_clearStaleRun` clears `bandRankSaid`) | `014` `M.bandRankOn` (counters `history.bandTrial`, the arm `history.bandArm`, the history file written at the draw), `M.bandArmCarry` (called by `007` `_historyNewRun` when no start line changed the number; `_climbMark` sets `rippled`); `002` `_resetRun` clears the run's copy | built; the first version kept the counter on M and the arm on the climb (review of v4.7.644). vNEXT: with no analysis (`insights.bstat`) `bandRankOn` says `false, "default"` (no draw, no counter, no row, no line); `mnem advise` draws nothing; an arm of an ended wade (`ended`, set by 004 `onRunEnd` through 014 `M.bandArmEnd`) is absent; the arm is ended by the confirmed end line only (004 `onRunEnd` -> `M.bandArmEnd`); a stored arm is read before the `bstat` test; `mnem advise` leaves `_lastAdvice` alone; KNOWN, not fixed: with reporting off a WADE STILL before the first GO! then a restart gives the same climb a second arm (a climb mark at ripple 0 merges wades: tried and reverted); the Restoration band reads `ataxiaBasher_safeHpp()` |
| Record a screen: arm, band RECOMMEND, today's RECOMMEND, the pick; `mnem advise` records none (`offerSummary(list, { noRecord = true })`), and `wade_db.py` keeps a screen's first row, none after its claim; a screen in the reload gap (`ataxiaBasher.inMnemosyne`, run not yet active) reads the history's arm and writes its row too (vNEXT; the gate is `bandRankOn`'s); the row is written only when the summary's list is the open screen (`run.lastOffered`: a summary that a BOON REROLL outlived writes none, vNEXT) | `020` `band` row; `tools/wade_db.py` `wades.band_arm`, `band_how`, table `band_screens` (pick = `offers.taken`) | built |
| The trial's analysis and stop rules (the first 40 and the first 80 wades by start, 15 a side; EVERY reached look is evaluated on its own sample, `stop` is true if any stops, `stop_look` says which; the other intervals are the running numbers) | `tools/wade_stats.py` `band_trial`; `tools/wade_report.py` section "Boon bands trial" | built: ends per 100 ripples (death or a WADE LEAVE end; the ripple of a quit is faced), quits, override rates (trial screens only, any pick of a multi-pick screen counts, an all-dead side is skipped), bootstrap 95% over wades, the look and its verdict |
| `mnem bands [on/off/trial]` | `003` | built |
| Stat band (point 7 of the brief) | - | NOT built: the maintainer's "stat band no" above |

**Parity.** With the Python reference (`_common.v2` with v6's options plus the band-4 cap, which changes no screen) the
first commit gave the same top on all 5,442 replayed screens of `sim/screens.json`. The review of v4.7.644 found two faults
that the reference shares, so parity hid them: a bad verdict on band 1 gave no -1 (so Obligate Carnivore's +1 still
lifted it), and the category part of an AOE or empty-category boon stayed in the inner points. With both fixed (and a
weakness no longer counted as a benefit) the Lua gives the reference's top on 5,426 screens. The 16 others are all the
category fix (reverting it alone gives 5,442 again; the other two fixes change no replayed top): w3 r1 s0, w15 r9 s0,
w31 r1 s0, w36 r11 s0, w40 r1 s0, w41 r4 s0, w41 r16 s0, w41 r30 s0, w62 r1 s0, w76 r26 s0, w80 r18 s0, w93 r4 s0, w93
r12 s0, w106 r19 s0, w153 r4 s0, w154 r26 s0. On each an empty-category boon (Stout, Halfthought, Frostbite, Kevadrin's
Patience, Stone Stomach ...) loses its 10 points inside its band. 20 screens are a fixture in
`src_new/tests/test_boon_bands.lua`; there w3 r1 s0 now expects Divine Thunder Cataclysm (the reference: Stout, 50
against 42).

Two choices where the text and the reference differ, both with no replayed screen affected: Health is tested before
Costly (the table's order; the reference tests Costly for every band), and band 5 never moves (the reference moves a bad
verdict from 5 to 4). The Season 3 edge case needs nothing new: `wade_stats` judges boons on the current season's wades
only, so a verdict starts again with the season.

Open (only the live game proves it): `docs/live-checks.md`, rows 54-57 (v4.7.644 "boon bands"; the release renumbers them if rows land before it).
