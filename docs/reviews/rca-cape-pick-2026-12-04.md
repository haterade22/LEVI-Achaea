# Root causes: the death cape's pick, caught before release, 2026-12-04

For the next refresh of the checklists. The change was v4.7.611 (`d447b008`, branch `cape-autopick`, not pushed): the death
cape's kill line in two rows, its stack measured from GMCP `maxhp`, its reset time learnt from the drops of `maxhp`, and the
boon screen's pick (`mnemosyne/021_Death_Cape.lua`). A deep review of five reviewers read it before the push and found both
faults below, with a probe that reproduced them on the real modules. Neither reached a player. This file says what let them
into the code.

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | The cape's death handler never ran. 021 registered it on the events `You Died` and `You Starbursted`, and nothing in `src_new` raises either. The real death path is trigger 407 (`^You have been slain by`) and 406 (starburst) into `ataxiaBasher_onDeath` (`genrunning/001_Bashing_API.lua`). So a death kept the cape's count, and the drop of `maxhp` at the death was saved as a reset sample | The test of a death raised `You Died` itself (`raiseEvent("You Died")`). It proved that the handler works when that event comes, and nothing about whether it comes. Nothing in the change, its test or the gates looked for a raiser of either name | `ataxiaBasher_onDeath` calls `ataxiaCape.onDeath` below the Wrath and Righteousness hold (a save is no death) and above the early return. The two registrations are deleted. The test fires the captured slain row (`kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt:169`) through trigger 407 after the death's GMCP, and a second test holds the row as a save would. Both fail with the call taken out; the hold test fails with the call moved above the hold |
| 2 | HIGH | A run's end, leaving the tower, a pause or a death saved a false short reset sample. The game sends GMCP before the text, so the boons' drop of `maxhp` reached `C.onVitals` before the edge's line reached `C.onRunEdge`, and the sample was saved at the reading. The smallest sample is the reset time and is saved, so every later screen of every later wade claimed early | The module's own header said "GMCP comes first" (for its ring of readings), and the code of the edges did not apply it. The tests fed the edge's line FIRST and the `maxhp` after it (`raiseEvent("mnemosyne left")`, then `vitals(9000)`; `M.onGo()`, then `vitals(9900)`): the order the code needed, not the order the game sends. In that order the fault cannot show | A new sample is held 3 s (`C.PENDING`) and saved only when no run edge, pause, leave or death comes in that time (`hold`, `dropPending`); GO! undoes what its own reading did (`C.rebase`); the first kill in a window takes back its own reading's rise (`C.onKill`). Every test in `test_death_cape_pick.lua` now gives an event its GMCP first and its line after. With the pending hold taken out, six tests fail |

The same fault as 2 sat at three more sites, all found in the same pass: GO!'s own `maxhp` (an affix) was read as a drop and lowered the
standard before the window opened; a kill's own rise inside a window was folded into the standard (MEDIUM, M3a); and the cape's own reset inside
a claim's window was taken for the boon's change (MEDIUM, M3b). The review of those fixes found it once more (LOW): with the run's end
missed, the leave comes only from the SURVEY fallback, after up to three 2 s windows, so the 3 s hold saved the boons' drop before the
leave arrived. The sample now waits while a SURVEY ask is open, and a run edge takes back a sample saved within its lookback + 3 s.

## Why each checklist missed this

Here the review caught both faults. What let them into the code:

- **A test that raises an event the game path never raises.** `raiseEvent("You Died")` passed because the test made the event. Before a
  handler is registered on a name, grep its raiser: `git grep -n 'raiseEvent("You Died"' -- src_new ':!src_new/tests'` was empty. The
  lesson is in `.claude/AGENTS.md`, "A test that invents the game's input proves only itself": the input of a test is a row of a log
  through the real trigger, or the real event. A second dead registration of the same kind was seen while fixing this one, and not
  examined: `"player death"` (`genrunning/001_Bashing_API.lua:281`) has no raiser in `src_new` either.
- **A test that feeds events in the order the code needs.** `.claude/AGENTS.md`, "Do not depend on the order of GMCP and text", says it.
  The author wrote it into the module's header and then wrote each test with the line first. A test of an event that changes `maxhp` (or any
  GMCP value) gives the GMCP first, then the line, then the next reading.
- `tests-and-tools.md` asks whether a test's input is a real row. Both faults pass that check row by row: the rows were real, the event name
  and the ORDER were not. The check could ask: is every event that a test raises raised by the package, and does each test give an event's
  GMCP before its line?
- `triggers.md` reads trigger patterns; the death here was not a trigger of the change.
- `state.md` and `saved-data.md` would catch fault 2 only by asking when the saved sample is written relative to the line that proves it
  wrong. Their "who writes, who reads" tables list the writer, not the moment.
- A gate could list the event names that `src_new` registers and nothing in `src_new` raises (not `sys*` and not `gmcp.*`, which the client
  raises). Not built: proposed for the refresh.
