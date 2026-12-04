# Root causes: the Magi routes of v4.7.616 (plan S), 2026-12-04

For the next refresh of the checklists. The change was the branch `magi-pharaus-routes`: a top player's fire, glaciate
and lock routes put into `mage/004_Magi_Offense.lua` (`xx`, `vv`, `cc`), new hooks in seven triggers, a timed health
reading for every kill site, and a stormhammer exit. Three kinds of review read it before the push: two outside models
(Kimi, Grok) on a copied folder, the duel simulator (`tools/sim/magi/`), and the five checklist reviewers of the skill
`deep-review` (state, commands, triggers, saved-data, tests-and-tools), with one refuter for the HIGH finding. All
faults below were corrected before the push and reached no player.

| # | Severity | Found by | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|---|
| 1 | CRITICAL | Grok | Any body salve of the target opened the glaciate route's "salve balance busy" window, so a mending or a caloric looked like the restoration that cures a calcified torso. FREEZE then went out into an open caloric | The author built the window from the row "takes some salve ... body" (393) and did not list what else prints that row. Trap sheet "Three separate facts": the row says a salve, not which salve | The window opens only on the restoration branch of 393 (it passes the length that branch gives); other salves get the short window. Tests in `test_magi_pharaus.lua` ("the restoration window") |
| 2 | HIGH | Grok | The kill sites (DESTROY, stormhammer, glaciate) read `getTargetHP()` with no age, so a reading from minutes ago or from another target could start an execute | The old code had one kill site with the same read; the author copied the read to new sites. No test set an old reading | `killHealth` (004): a reading stamped for this target, at most `killMaxAge` (8 s) old, read by every kill site. Tests "destroy needs a fresh reading" |
| 3 | HIGH | Grok | Fire path 2 started on a broken limb at probability 0.3 and never ended for the fight | The author tested the switch on, not the switch off | Path 2 needs a limb at probability 0.5 or more, and lapses `burnCureExpire` (20 s) after the last burn cure. Tests "path 2 lapses" |
| 4 | HIGH | Kimi | A bluffed second application re-stamped `salveAt`, so the freeze window counted from the bluff, not from the real application, and FREEZE went out after the salve balance was back | The author read the bluff check in 393 and put the stamp before it | 393 stamps after the bluff check; a window that is open is not re-stamped. Test "a bluff does not re-stamp" |
| 5 | HIGH | Kimi | A restoration cleared V3 `calcifiedtorso` but not the route's own flag `state.calcifiedTorso`, so `torsoUncured()` stayed true and `vv` emanated earth at a cured torso again and again | One fact had two homes (V3 and the route state); the author cleared one. Trap sheet "One flag for two facts" | `torsoCalcified` reads both; 393's cure timers call `noteTorsoCured`, which clears the route state. Test "a restoration ends the torso kill" |
| 6 | HIGH | Simulator | At a reading of 25% or less, the stormhammer went out every round while the target sipped back over the line: no exit | No test or review runs a fight long enough to see a pick repeat; only the simulator plays a whole fight | `stormOk` / `noteStorm` (004): a second stormhammer only after the reading fell, or after `stormhammerRetryAfter` (10 s). Simulator rows in `.claude/classes/magi.md` |
| 7 | HIGH | `state.md` reviewer, refuter: PARTLY | The route clocks and verdicts (`lockSince`, `stalledWho`, `calcifications`) outlived the target's death. `reset()` runs only on "changed target", and a rematch where the target walks back in and we type the same name raises no such event (016, "Same target"). `cc` then left the lock at once, and `vv` ran the fire route all fight | The author cleared the state on a target change and did not list the other ends of a fight: a death, our death, the same name again. No test ran two fights against one name | 401 (our target slain) calls `magi.offense.reset()`; `cc`'s clock restarts after `lockIdleRestart` idle seconds. Tests in `test_magi_pharaus.lua` (see the CHANGELOG entry of v4.7.616) |

## Why each checklist missed this, or found it

- **The outside models found 1 to 5** on a copied folder, before the checklist reviewers ran. Each fault is in the life
  or the meaning of a stamp: what row sets it, what else prints that row, what clears it.
- **The simulator found 6.** A repeat that costs equilibrium only shows over a whole fight. The commands checklist asks
  "every round in a loop?" but answers it per press; it could ask: what ends the repeat, as a game line or a reading?
- **`state.md` found 7.** Its table "cleared at" is the check that caught it. The author's own list of ends had only
  "changed target". The check could ask outright: a death, our death, the same target typed again, the basher on.
- **`triggers.md` and `state.md` both found** (MEDIUM, fixed in the same release) that a body row followed by "The
  fires consuming X diminish somewhat." is a mending, and that a tree also prints the diminish row. A hook that reads one
  row must ask which row comes next and changes its meaning.
- **`tests-and-tools.md` found** three trigger edits whose removal left the suite green (`026`'s `noteCalcify`, five of
  the six `021` rows, `enamation/004`'s `noteCast`). Tests that call a note function directly skip the trigger's own
  guard. Each now has a test through the real trigger.
