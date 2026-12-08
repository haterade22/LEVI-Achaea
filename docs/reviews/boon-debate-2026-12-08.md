# Boon debate, 2026-12-08: how the boon advisor should rank an offer screen

**Question.** Which rule ranks the Mnemosyne boon offer screen so that the top pick goes with fewer wade ends? The
maintainer gave an order (analysis > Death's Demise/Gravedigger > Legendary > Immunity > Defence > AOE/Offence/Utility),
asked for a debate "by analysis", and for a page where he can comment on every boon.

**Decision.** Version 6, FINAL at the round cap (5 rounds; trend tool `STATUS: FINAL: round cap r5`). The text is in
`docs/plans/boon-bands.md`. Not built: it waits for the maintainer's comments on `boon-review/boon-weights.html`.

**Where the record is.** Outside git, at `C:/Users/mikew/source/repos/Achaea/boon-review/debate/`: `rounds.md` (98
ruled points, one row each, with the usage lines), `sim/sim.md` (every replay table), the replay code in `sim/`
(it loads the real `010`-`015` advisor files through lupa; run it from a LEVI worktree copy at `.tmp/debate/boons/`),
`v1.md`-`v6.md`, the five round packets with the models' answers (`r1/`-`r5/`).

## The method

- Data: 5,442 offer screens of 201 recorded wades (season 2). The replay runs today's advisor (`M.scoreBoon`, through
  lupa) on each screen and ranks it with each version. Its static top matches the live advisor on 102 of 140 logged
  screens (72.9%).
- Measure: on the screens where a version's top differs from today's, ripple-matched wade ends of the new top minus
  today's top (matched), and wade ends per 100 ripples held (per 100). Out of sample: built on one half of the wades
  (by wade id), scored on the other, both directions; bootstrap over wades.
- Each round, Gemini, Kimi and Grok attacked the current version and offered their own; Claude ruled each point
  (AGREE or DISAGREE with a reason; a replay where the point was testable). Codex was out of usage.

## The rounds

| Round | Version out | Main changes |
|---|---|---|
| 1 | v2 | inner score unclamped; Dead tested first; a cost moves a boon down one band; combo +1 deleted |
| 2 | v3 | a Costly band (v2 left 300 costly tops); full-health Restoration below Other; legendary rarity out of the inner score; ties by name |
| 3 | v4 | band 4 cannot reach band 5 (it beat Death's Demise and Gravedigger); hurt Restoration band 4.5; the replay baseline tied by screen order (phantom changes) |
| 4 | v5 | the live proof became a randomised trial and a guardrail, not proof (60 wades see only a large harm); full-health Restoration back to 0.75 |
| 5 | v6 | the trial never writes the saved setting and blocks inside class and season; a marked quit counts as an end; Gravedigger keeps its rarity inside band 5; band tables as file locals (a table on `M` is merged back from the save) |

## What was refused, and why

- **Immunity above Defence (the maintainer's order).** Out of sample it goes with MORE wade ends on both halves:
  `plan_1` +0.62 [+0.34,+0.89] / +0.30 [+0.05,+0.56]; inside v6, head to head +1.09 [+0.81,+1.38] /
  +0.90 [+0.63,+1.15]. Defence stays above Immunity. Selection is not ruled out (after a declined immunity screen,
  ends are 0.78 of expected [0.51, 1.16]), so the page calls it the replay's answer, not proof.
- **Costly only for an inert class synergy** (Kimi r3): no screen with evidence, 2 more costly tops.
- **A bad verdict -30 in every band** (Grok r3): 1 screen changed.
- **Full-health Restoration in band 1** (Grok r3, taken in round 3, reversed in round 4): its 13-screen gain was an
  artefact; Restoration restores once, so its "held" ripples measure nothing (Gemini r4).
- **Restoration below Costly** (Kimi r2, Grok r2): the maintainer's rule of v4.7.331 says an uncurable cost is not
  worth it; the reroll hint fires on those screens.

## Dead ends

- **Test (b) of selection** (wade ends before and after the immunity pick) is invalid: no wade can end before its
  pick (immortal-time bias; Gemini r2, confirmed by count: 0 ends in the BEFORE window).
- **The maintainer's order as bands** is worse than today out of sample (+0.62 / +0.30).
- **A live proof of the replay's small gain** (-0.2 to -0.4 per 100 on changed screens; -0.06 over all screens) is
  not possible in a useful number of wades; the trial is a guardrail against a large harm.

## What each model gave

- **Gemini:** the strongest findings: the clamp that erased costs (r1), test (b) invalid (r2), band 4 reaching band 5
  (r3), the Restoration artefact (r4), the save merge of `M` tables (r5).
- **Kimi:** the power of the live trial (r4), v3's swap never run as one factor (r3, settled by replay), season in
  the trial blocks (r5). Its class-synergy change did not hold in the replay.
- **Grok:** Dead tested last in v1's text (r1), the text order that left hurt Restoration in band 1 (r3), the trial
  writing the saved setting and quits leaving the endpoint (r5), Gravedigger's rarity (r5). Its full-health
  Restoration band 1 (r3) was reversed in r4.

## Undo, and what is owed

- Undo (when built): `ataxia.settings.mnemBandRank = false` gives today's sort.
- Owed: the maintainer's comments; then the build (tests first, `deep-review`, a version), with the live notes of
  v6 (`r.blocked` on band 0, the margin by band, the herb-healing echo at `014:766`, band tables as file locals).
- Not in the replay: health (hurt Restoration is untested), the wade log's damage shares (`020`), armour, the combo
  catalogue, clear time, a pick's effect on later screens, rerolls, quits.
