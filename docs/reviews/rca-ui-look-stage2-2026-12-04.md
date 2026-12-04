# Root causes: the vital bars of v4.7.617, 2026-12-04

For the next refresh of the checklists. The change was v4.7.617 (the six live windows take the LEVI look). Five
reviewers read it after the push; two HIGH faults made `levibars` useless for every player. Both were corrected on the
branch `ui-look-stage2` (see the section "Review fixes" of the v4.7.617 entry in `CHANGELOG.md`).

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | `ataxia.bars.buildAll` and `ataxia.bars.resetPositions` (`build_windows/016_buildVitalBars.lua`) refused to run unless a global `main` existed. No code in `src_new` assigns `main`, and a reviewer read `type(main) == "nil"` in the live profile. So `levibars on`, `off`, `<name>` and `reset` always said FAILED in Mudlet | The author's tests (`test_ui_bars.lua`, `test_ui_bonuses.lua`, `test_ui_limb_counter.lua`, `test_ui_map.lua`) set a global `main = {}` that Mudlet does not have, so the guard passed. The commands and state checklists caught it: they ask who assigns a value that a guard reads | The guards no longer read `main` (the parent stays `main`, nil = the main window). The four test files run with `main = nil`, and `test_ui_bars.lua` asserts `main == nil` before `levibars on` builds five windows and `levibars reset` rebuilds them. `.claude/AGENTS.md`: "A test that defines a global the client does not have hides a guard that always fails" |
| 2 | HIGH | `ataxia.bars.update()` was called only from `ataxiagui_updateVitals` (`gui_stuff/004_Vitals_Related.lua`), inside the block `if (ataxia.usegui == nil or ataxia.usegui == true) and ataxiagui.balIdentifier then`. The default is `usegui = false`, so the HP/MP/WP/EP bars never filled for a default player | The author tested `ataxia.bars.update()` by a direct call and never through its real caller with the default settings. The state checklist asks who calls a function and under which condition; it found the condition | The call sits after the block, so it runs on every `ataxiagui_updateVitals` (the vitals event calls it from `update_stuff/004_ataxia_Vitals_Update.lua`). `test_ui_bars.lua`, "H2", loads the real 004 and 016 with `usegui = false` and no `balIdentifier`, and asserts the health gauge text `<center><b>HP 777</b>` and value 77 |

## Why each checklist missed this

Both: the commands checklist (what a player types, and what must be true for it to work) and the state checklist (who
sets a value, who reads it, under which condition) found them. The author's own tests could not, for one reason: each
built a world that the client never makes (a global `main`; a direct call that skips the caller's condition).

- `tests-and-tools.md` could ask: does each global that a test sets exist in Mudlet, and does each function under test
  run through its real caller with the default settings?
- `triggers.md` reads patterns and their handlers; neither fault is in a pattern.
- Related, found by the same review and also fixed: a saved `levibars on` was ignored after a restart (the only caller of
  `ensure()` was the command), and every bar was built at `x = 0, y = 0`.
