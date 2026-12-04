# Root causes: the Magi kite's one cast per visit, caught before release, 2026-12-04

For the next refresh of the checklists. The change was v4.7.613 (branch `kite-one-aoe`, not pushed): in a room whose known
attacks, doubled, reach our safe health, the kite casts one AoE, steps out or flies up, heals up and comes back
(`mnemosyne/018_Magi_Kite.lua`; the death: `kb/raw/live/fire_elementals_kite_death_2026-12-04.txt`). A deep review of five
reviewers found fault 1; the review of its fixes found fault 2. Neither reached a player. This file says what let them into
the code.

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | Outdoors, the one-cast room had no heal-up. The kite's out is a fly where the sky is open (v4.7.531), and the air phase kept its old rule: land when balance and equilibrium are back. So after the one cast we landed back into the room that hits hard at the health we left with: the standing fight of the death, one cast later | The change was written from the death, which was indoors: step out, wait next door, walk back. The heal-up went into the `away` phase only. The fly is the mirror path of the same cycle (`K.onCast` picks fly or step), and no test flew. The trap is in the Trap Sheet ("A fix at one site": the same fault sits in the mirror path) | `K.healedUp` is the one definition of "healed up", read next door and in the air (`018`, the `air` phase lands only healed up above a one-cast room). Tests in `test_magi_kite_fire_elementals_2026_12_04.lua` fly out and fail with the air check taken out |
| 2 | HIGH | The heal-up wait could never end. Its bar is our health above one round of the room's known blows, and health never climbs above our maximum: five lesser fire elementals at 3031 make 15155 against our 14909. The wait refreshed `magiKiteHold` on each look, so the basher's 15 s backstop never fired, and the explorer's tick deferred to the kite: nothing but the player ended it | The coordinator's decision (D2) named the bar and dropped the old 60 s stop ("after 60 s, go back only above one round; else keep waiting"), without asking whether the bar can be reached. The Trap Sheet's "a guarded start needs a guarded stop" covers it; the fix review applied it. The tests checked that the bar holds, not that the wait ends | `K.healedUp` returns `never` when one round of the known blows is at or above our maximum health, and after `HEAL_GIVEUP` (120 s) whatever the reason. Next door the kite then stops and the recovery heals; in the air the hover takes the flight; with the explorer off the line names the way out. Tests: the five-elementals case and the 120 s case |

The same review pass found a MEDIUM of the same family as fault 2: the class-cure heartbeat held on `magiKiteHold`, a flag the
kite also sets in its waits, so the class cure could not go while the heal-up waited for "cured". A hold keys on the state it
protects (`K.movePending`: a move queued), not on a broader flag that happens to be set at the same time.

## Why each checklist missed this

- `state.md` asks who writes and who reads a value. Fault 2 is about a value's RANGE: the bar (`hotSum`) has no upper bound and
  the value compared with it (our health) has one. The check could ask: for each wait, name the condition that ends it, and show
  that the condition can be met at the edges (maximum health, zero health, an empty room).
- `commands.md` reads what is sent. Fault 1 sends nothing wrong: it is a missing wait on the other branch of a choice.
- A test of a choice with two branches (fly or step) runs both. The tests of this change ran only the step.
