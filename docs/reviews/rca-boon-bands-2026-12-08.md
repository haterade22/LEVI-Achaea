# Root causes: the boon bands trial and the band moves, in the first cut of v4.7.644, 2026-12-08

For the next refresh of the checklists. The change was the first cut of v4.7.644 (`07c7fc4d`, not pushed): the kind bands of
the boon advisor (debate v6, `docs/plans/boon-bands.md`) behind `mnemBandRank`, with a live trial that draws an arm for each
wade. Gemini did the first review of that cut; each finding was read at its line before the fix (`e8c7059c`). An Opus
reviewer and a second Gemini run then read the fixed branch; their findings were fixed before the push. No fault reached a
player.

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | A bad verdict from our wades on a band-1 boon gave -30 inner but no -1. So a +1 (food from corpses) still moved the boon up a band, against the v6 rule "any -1 wins" | The Lua was checked by parity with the Python reference port of the debate (5,442 screens, 0 differences). The port had the same fault (`_common.py`), so parity proved that the two agree, not that either follows the rule. No test held a bad verdict and a +1 together | The -1 is added in every band, and band 1 turns it into -30 inner with no move (`014_Boon_Advisor.lua`, `M.bandOf`). Test: `test_boon_bands.lua` runs the real `M.scoreBoon("Obligate Carnivore")` with a bad verdict from 12 wades. Lesson: `.claude/AGENTS.md`, "Parity with a reference port inherits the reference's bugs" |
| 2 | HIGH | The trial's counter lived on `M` and the wade's arm on the climb record. A crash or a reimport at the first boon screen, before the climb had a record and before any save, lost both: the same wade drew a second arm, and the pairs (on, off; off, on) went out of step | The tests drew the arm and read it back in one Lua state. None stopped the client between the draw and the next save, and none changed the run number under a wade with no start line | The counter (`history.bandTrial`) and the arm (`history.bandArm`) live in the run history, and a draw writes that file at once. `M.bandArmCarry` moves the arm when the number changes with no start line. Tests in `test_combo_progress.lua` run the real 002/004/007 over a restart, a crash at screen 1, an expired pause and a start line |
| 3 | HIGH | A WADE LEAVE did not count its last ripple as faced, so a quit in ripple 1 was an end in zero ripples, and the trial's end rate was wrong for quits | The test of the trial's numbers quit at a ripple boundary, where the fault gives the right count | `tools/wade_stats.py` counts the ripple of a quit once. The test quits inside ripple 10 and, in a separate case, in ripple 1 |
| 4 | MEDIUM (the fix of 2) | The carry of fault 2 took "this session's screen used the arm" (`run.bandRankRun`) as proof that the arm belongs to the wade that is on. A pause that ran out in the same session left `bandRankRun` of the old climb, so the new climb took the old arm with no draw | Every carry test restarted Mudlet between the pause and the resume, and a restart clears `M.run`. The same game lines with no restart were not tested | A resume (`004_Parsers.lua`, `onRunStart`) clears `run.bandRankRun`. Tests: `test_combo_progress.lua`, the two "same session" cases; the first fails with the clear taken out |

The second review also found five MEDIUM and LOW faults that were fixed before the push (the CHANGELOG entry of v4.7.644 names
them): a nil band pick recorded as today's pick, a cape claim before the summary that ranked with no arm, a costly
legendary that lost its legendary inner points, a boon screen in the reload gap ranked with no arm, and a band row from
`mnem advise` or from a summary after a fast claim that replaced the first row of its screen.

## Why each checklist missed this

The lenses were not run on the first cut: Gemini's first share read the diff with a free prompt. The second review (Opus
and Gemini) used the same free prompt. So this records which lens would have asked the question.

- Fault 1: no lens reads a rule against a written specification. `tests-and-tools.md` asks whether a test can fail; a
  parity test can fail, but only where the two ports differ. The check could ask: when the proof is agreement with a
  reference, who checked the reference against the rule?
- Fault 2: `saved-data.md` (check 4, a damaged, empty or missing file) and `state.md` (who sets and who reads a value)
  ask the right question: what happens to a value that is written only to session state when the client stops before
  the next save? The arm and the counter are trial state that must outlive a crash.
- Fault 3: `tests-and-tools.md` asks for real input; the quit at a ripple boundary was real but the one value where the
  fault does not show.
- Fault 4: `state.md` asks who clears a value. `run.bandRankRun` was cleared by a load (`_resetRun`) but not by a resume,
  and the tests made only the load.

## The checklist lenses ran AFTER the release

`tools/ci_local.py` named a tier-1 review for v4.7.644: one Opus reviewer for each of `state.md`, `commands.md`, `triggers.md`
and `saved-data.md`, and Sonnet for `tests-and-tools.md`. Before the push only the free-prompt reviews ran (Gemini twice, one
Opus reviewer). The release went out without the lenses. The PM session found the gap, and the five lenses then ran on
`git diff v4.7.643 v4.7.644`, after the tag. None found a CRITICAL or HIGH fault. Their MEDIUM and LOW faults are fixed in the
next version (its CHANGELOG entry lists them). Two lenses (`state.md` and `triggers.md`) found the same fault on their own: a
summary that prints after a BOON REROLL wrote its band row under the next screen.

What prevents it now: a free-prompt reviewer does not count as the review that `ci_local` names. The release session runs
the named lenses (`review_scope.py`) before the push, and says in its report which lenses ran.

What the free-prompt reviews missed that the lenses found: other players got the maintainer's live trial by default
(`saved-data.md`, "another player"); the cape claimed nothing on a screen where every option was band 0 (`commands.md`, "a
limit that refuses the rescue"); the trial's look rule peeked at every count from 40 on (`tests-and-tools.md`, "can this gate
pass a broken state"); the Restoration band read raw health that the game falsifies (`state.md`, "which line says this is
true").

## A HIGH fault that reached the player: the death cape claimed Death's Demise beside Gravedigger (v4.7.612 to v4.7.644)

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 5 | HIGH | The death cape's automatic claim (021, since v4.7.612) takes the advisor's RECOMMEND. With Gravedigger held, `scoreBoon` only flags Death's Demise "pointless beside Gravedigger" and does not block it, so the cape could claim Death's Demise, which ends the cape's life-steal for the rest of the climb. It could also claim a boon with a permanent affliction we are not immune to (Corrupted Blood, Inflammable). The first fix in the v4.7.645 branch guarded only the band order (it read fields that only `applyBands` writes), so the order without bands (the trial's off arm, `mnem bands off`, every player without the wade analysis) kept the fault | The cape was reviewed as a timer and a sender (when, how often, what answers), not as a choice: no review asked "which boon can the RECOMMEND be, and can the automatic claim harm us?". The cape tests used stubbed scores, not the real scorer with a held Gravedigger. The `commands.md` lens on the v4.7.645 branch asked "every route to the harm" and ran the real scorer with the bands off; a refuter confirmed it with a full run (`claims sent = [boon claim Death's Demise]`) | The cape's guard reads what `scoreBoon` writes, in both orders and on both paths, and the cape never claims an option that is "pointless beside" a held boon or that costs an affliction we are not immune to; with no harmless option it claims nothing and says why at arming (`021_Death_Cape.lua`, `harmful`, `C.recommendation`). Tests in `test_death_cape_pick.lua` run the real scorer with `mnemBandRank` false and true |
| 6 | HIGH (not released) | The fix of row 5 let a cost count as curable (`r.costCurable`, 014) when the description had no "permanent"/"perpetual" word. Creville's Legacy ("incurable dementia") and Matter Over Mind ("uncurable stupidity") passed, so the cape claimed them beside Death's Demise with Gravedigger held, or alone | The fourth batch tested one curable boon (Tainted Grail) and no boon whose cost says "incurable" in another word; `_permanentAffsFrom` (004) reads only the two words, and the new rule reused it as the full test of "permanent" | Found before the push by all three reviewers of 38886b46 (the `commands.md` and `state.md` lenses, and Gemini). The rule also rejects "incurable"/"uncurable"; tests run the real scorer with both boons in both orders and on both paths, and fail without the fix (`test_death_cape_pick.lua`) |

Why each checklist missed this before: `commands.md` item 8 ("every route to the harm") was never run on 021 before the v4.7.645 branch; the reviews of v4.7.612 read the cape's timing. `tests-and-tools.md` asks whether a test runs the real code; the cape tests stubbed `scoreBoon`, so a held Gravedigger never reached the scorer.
