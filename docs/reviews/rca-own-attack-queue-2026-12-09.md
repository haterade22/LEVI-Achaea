# RCA: our attack marks and the stale-queue clear (v4.7.648), 2026-12-09

Codex wrote the change from the maintainer's Desitru fight log; Gemini reviewed it, Codex fixed that review, and Claude fixed one
regression it found while reading the diff. A second Gemini review of Claude's late fixes found three HIGH, all in the
target-change clear of `ataxia/003` (`ataxia_roundTargetChanged`) in the server-alias round mode (off by default). All were
confirmed at their lines and fixed before any push, each with a test that fails without the fix (`test_round_send.lua`, "finding 1"
to "finding 4"). The Opus checklist reviews did not run (the outside-model mode of 2026-12-09: outside models do the first share,
Claude checks each claim at its line).

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | Trigger 114 now records every `[System]: Added ... to your ... queue.` line, our own `Added LVFREE to your free queue.` too. The entry `lvfree` names no player, so a target change read the queue as "mixed" and cleared nothing: our alias round fired at the old target, the fault that the code fixed after the 081009_Froedine log (rows 550, 3838) | The tests drove the held-command triggers (001, 007) but never sent the game's answer to our own alias; the old no-argument path, which the old tests call, does not read the entries | An entry counts by the text of our alias (`entryNames`, `ourAlias`). Test "finding 1" sends the real line through the real trigger 114 |
| 2 | HIGH | Our round's queue keys (`bal`, `eq`) were compared by text with the game's words (`balance`, `equilibrium`): an escape in `balance` did not protect a round queued as `bal`, so `clearqueue bal` could delete the escape | The test cases used `free` only, the one name that both sides spell the same | One table of queue names (`sameQueue`); a name we cannot map counts as every queue, so it never lets a clear through. Test "finding 2" |
| 3 | HIGH | `ataxiaTemp.shieldQueuedAt` was read as a raw flag. Nothing clears it when the shield simply comes up, so one old stamp blocked every clear for the rest of the session | The new code copied the field's name, not the way the basher reads it (`001_Bashing_Functions.lua:1323`: only while the shield is down and for `ataxiaBasher_SHIELD_QUEUED_HOLD` seconds) | `shieldPending()` reads it as the basher does. Test "finding 3", an old and a fresh stamp |

Also fixed: the round's hold times were reset when nothing was cleared (MEDIUM, test "finding 4"), and the boon pair hook reported
success with nothing stored (LOW).

Lesson: a recorder that now sees MORE lines (here every `Added` line) changes every reader of its entries. Grep each reader and
ask what a line of our own does to it. And a field that another system owns is read the way that system reads it: grep its
readers before you treat it as a flag.
