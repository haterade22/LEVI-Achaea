# Root causes: the Convocation brazier with the explorer off, 2026-12-04

For the next refresh of the checklists. The change was v4.7.618 (the Convocation brazier pulls also with the explorer
off: `mnemosyne/008` `M.tryBrazier`, the basher's room-clear point in `genrunning/004`). Five reviewers (tier 1: four
Opus, one Sonnet) read the committed change before the push. One HIGH fault would have left the feature almost unused
for the player it was built for. It was corrected in the working tree of `lv-brazier`, with the six MEDIUM and four LOW
findings of the same review (see the review fixes in the v4.7.618 entry of `CHANGELOG.md`).

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| H1 | HIGH | `ataxiaTemp.mnemBrazierTriedRoom` (`mnemosyne/008` `M._brazierPick`) was set on every send and cleared only at run start, run end and a ripple change. With the explorer off the basher stays in its room, so a room gave ONE pull per ripple: after the first pull, every later prompt there answered "already tried in this room", even once the tattoo was ready again | The per-room stamp was built for the explorer, which always moves on after a room, so "one try per room" never stopped a second pull there. The new caller (the basher, which stays) inherited the stamp without a look at what ends it. The orchestrator's brief asked for a test that asserted one try per room ("a second ready line in the same room sends nothing: already tried"), and the implementer wrote it, so the suite asserted the fault | The stamp now ends on the game's taxed line (`M.onBrazierTaxed`: the pull worked) and on its ready line (`M.onBrazierReady`: the cooldown is over), in `mnemosyne/004_Parsers.lua`: one try per room per cooldown. Since the second review (2026-12-04, MEDIUM) our refusal line also ends the stamp, and with the explorer off so does a new fight: a touch with no answer stops a repeat there until the next ready line or that fight. `test_mnem_brazier.lua` makes two pulls in one room ("two pulls in one room: send, taxed, fight, ready, next prompt"), a second pull with no ready line seen (the taxed line and the 62 s backstop), and a silent touch that waits for the ready line. Each clear was broken back and a case failed. `.claude/AGENTS.md`: the sequel paragraph of "A yield to a path that cannot act is an attack" |

## Why each checklist missed this

The state checklist found it: it asks who sets a value, who clears it, and whether the clearing event comes in every
mode that reads it. The implementer's own tests could not find it, because one of them asserted it: the brief described
the stamp's old behaviour as a requirement, and the test turned that into a guard of the fault.

- `tests-and-tools.md` could ask: does a test assert a limit (once per room, once per ripple) that the feature's user
  rule does not state? The user rule here was "touch brazier whenever the tattoo is off cooldown and the room has no
  denizen", which has no per-room limit.
- `state.md` could ask, when a change adds a caller to an existing function: for each stamp the function writes, which
  events end it, and does each of those events happen in the new caller's mode?
- Related, found by the same review and also fixed: the ready line sent the pull past every basher hold (it now only
  clears stamps); the 60 s backstop ended before the game's ready line (now 62 s); a pull could go on arrival before the
  room's denizen list loaded or in a room a walk only passed through (now the room must clear around us); the class
  cure, a queued command and a touch in flight did not hold the pull.
