# Root causes: hidden health in the first cut of v4.7.607, 2026-12-04

For the next refresh of the checklists. The change was the branch `wade-decisions` (the Magi review of three wades,
the health estimate under Bravado, the SAFE doors, the ESCAPE and HIT AND RUN buttons, the DIAGNOSE gate). Five
reviewers read it before the push (state, commands, triggers, saved-data, tests-and-tools), and one refuter for each
HIGH confirmed it. All three faults were corrected before the push and reached no player in this form. Fault 1 has an
older part: since v4.7.333 `ataxiaBasher_bravado` and `ataxiaBasher_tattoosDead` skipped the shield outside the tower
too, when a flag was left over.

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | The affix flags (`mnemBravado`, `mnemRimewrought`, `mnemShadowTempo`) live until the next ripple number or run start (`mnemosyne/004`, `affixesOver`), so they outlive a pause, a SURVEY leave, a death outside and a disconnect. Their readers did not ask whether we are in the tower. Outside it, a left-over Bravado said our health was hidden: the safeties fought on an estimate, and the shield and the tattoos were skipped as useless | The author's tests set the flag and never left the tower, and no older test did either. The Shadow Tempo tests set the flag with `inMnemosyne` false (`test_basher_battlerage.lua`, its `reset()`) and expected the bonus: they pinned the fault. The author read who reads the flag, not how long it lives | `affixInTower` (`basher/001`) and its helpers `ataxiaBasher_bravado`, `_tattoosDead` and `_shadowTempo`. The first fix guarded only the helpers; the reviewer of the fixes found six more readers outside tower code that read the raw flags: the PvP shield and tree answers (`ataxia/003:171`, `:187`), the blackout tree (`004_Aff_gains_losses:360`), the mindseye keeper (`deffing/007:113`) and the Bard back-hit bonus (`basher/002:926`, `:944`). Each now calls a helper. A test scans the package: no file outside `mnemosyne/`, `basher/001` and `basher/010` reads a raw flag (`test_hidden_health_2026_12_04.lua`, "no code outside the tower reads a raw affix flag"); it fails with one reader put back. Tests of the behaviour: "the affix flags count only in the tower", `test_sense_keepers.lua` ("never under Rimewrought", outside the tower the keeper touches) |
| 2 | HIGH | Three sweep holds (Haemophiliac, Last Word, spawn on kill, `mnemosyne/008` and `017`) wait for 90% health. Under hidden health they read the estimate, which rises out of combat only on a heal line, and the sip floor holds it at the sip line (80). So the estimate stayed under 90 and the holds never let go: the sweep stopped for the rest of the ripple | The author put the estimate into the one health reader of the safeties (`safeHpp`) and did not list the readers that compare it with a bar above the sip line. No test ran a hold under hidden health to its end. Trap sheet "a guarded start needs a guarded stop": a hold with no stall | `M._hpHoldWaits` (`008`): the bar goes through `ataxia_hiddenHealBar` (`018`), and while health is hidden a hold with no rise of the estimate for `HIDDEN_HOLD_STALL` (20 s) lets go for the room and says why. The swarm's heal bars (`009`, `healBar`) read the same function. Tests: `test_hidden_health_2026_12_04.lua`, "the sweep's holds" |
| 3 | HIGH | A recklessness that we only PREDICT (`gotUnknownAff`, `ataxia/004`, sends `curing predict recklessness` at full vitals) sets no affliction flag. So health was not hidden while the prompt read full: the nightmare death of 2026-11-20 had this state (the bracket showed no `rec`, the prompt 15696, real health about 2743) | The author built the hidden reason from the flag alone and did not grep the paths that tell SSC about recklessness without the flag. The death log that shows the case was filed, and was not read again for this change | `gotUnknownAff` stamps `ataxiaTemp.recklessPredictedAt`; `ataxia_healthHidden` (`018`) counts it while the reading is full, for at most `PREDICT_KEEP` s after the last stamp, and ends it at the first reading below the maximum and at a death. Tests: `test_hidden_health_2026_12_04.lua`, "a predicted recklessness" |

## Why each checklist missed this

All three: `state.md` found them. Its table of who sets and who reads a value, and how long the value lives, is the check
that caught each one. `saved-data.md` also named fault 1, from the life of the affix flags across a pause.

- `commands.md` reads what we send. Fault 3 starts with a send (`curing predict recklessness`), but the fault is the
  belief that the send does not set. The check could ask: when we tell the server a fact, which of our own flags
  carries the same fact?
- `triggers.md` reads patterns and their handlers. None of the three faults is in a pattern.
- `tests-and-tools.md` read the new tests and passed them. Faults 1 and 2 had tests that model a state the client never
  makes (a tower flag outside the tower), or stop before the end (a hold that never reaches its release). The check
  could ask: does each test of a wait run to the wait's end, and does each fixture reach its state through the client's
  own calls?
- The reviewer of the fixes found that fix 1 covered the three helpers and not the six other readers. The author grepped the
  readers of the helper functions, not of the flags. The same rule as `.claude/AGENTS.md`, "One flag for two facts": grep
  every place that reads the GLOBAL. The scan test now makes that grep part of the suite.
- After the fixes, the full suite found one more test of that kind (a fixture with no prompt tick, which passed alone on
  a fallback path). It was in the fix of a MEDIUM finding, and it is in `.claude/AGENTS.md`, "A test that loads part of
  the package takes the fallback paths".
