# Root causes: the escape bound before its release, 2026-12-07

For the next refresh of the checklists. The change was the branch `escape-bound` (`mnemosyne/009` `S._escapeBoundWhy`:
after two stalled returns into one room in a ripple, the next escape from it is refused and we fight in place). Two
reviewers read it before the push (commands, state). All four faults below were corrected on the branch before the
push and reached no player. The fixes, with a test for each, are in the vNEXT entry of `CHANGELOG.md` ("Review fixes")
and in `.claude/projects/mnemosyne/07-explorer.md`, "The escape bound".

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | CRITICAL | The escape bound (009 _escapeBoundWhy) refused the escape at critical health with no survival floor: under Bravado/Rimewrought, a shield breaker, or prone on a bad leg, with no Roll Hide/Terror, the basher attacked to death where the old cycle lived. | The change reasoned that the panic tumble and last stand are the floor and left them unbounded, but never checked that a floor exists in the case the bound fires; the tests cover the refusal and not who catches us after it. | The bound reads the floor's own gates (_shedsPursuers, bravado, tattoosDead, shieldBreakerHere, shieldPassHere, proneNoShield) and stands down below the escape line when none can act; a test per affix. |
| 2 | HIGH | The escape bound compared each entry only with the previous one, with a 5-point margin ("about one blow"), so hit-and-run cycles that chip one blow per visit counted as stalled returns and armed the bound in the 4000+-hit rooms, refusing the ladder there. | The tests drove regen cases (+2, 60->58) and never a steady one-blow chip; the margin's own doc text names the case and calls it intended. | Stall measured against the series reference (the reading when the count last started: the baseline, the last progress or a new target), not the previous entry; _pullProgress progress resets it; a test with three entries each 4 lower. |
| 3 | HIGH | The bound's exemptions were not the one-retreat latch's: `S._spentExemption` lets a lethal hit here (`S._lethalHit`) and both arms out (`S._armsOut`) leave, and `S._escapeBoundWhy` exempted only the player's ESCAPE. In a bounded room a hit as big as our health, or a weapon refused for both arms, was answered with "fight it here". | The bound was written as a new gate beside the latch, and the author copied the latch's place in `S._retreatBlock`, not its list of exemptions. Trap sheet "A fix at one site": the same question (may this escape go?) had two readers that disagreed. | `S._escapeBoundWhy` reads `S._lethalHit` and `S._armsOut` (and dying fast, the lock retreat, the phial disengage). Tests: `test_escape_bound_2026_12_07.lua`, "the escape bound's exemptions match the latch's (C1)". |
| 4 | HIGH | The Seasone phial disengage (`mnemosyne/004` `M.onSeasonePhials`, the answer to a repeat truelock) goes through `S.disengage`, so the bound refused it, and the echo said "NO ESCAPE ROUTE" for that refusal and for every other one (the swarm switched off included). | The author listed the callers of `S._retreatBlock` and `S._escapeRouteReady` inside `009`, not the callers of `S.disengage` in other files. The phial path drops the disengage's reason (it read only the first return value), so no line showed which gate refused. | `S.disengagePhial` (009) lifts the bound for that one call (a file local, set and cleared around one pcall), and 004 prints the disengage's own reason ("NOT LEAVING: <reason>"). Tests: "the escape bound and the Seasone phial disengage (C2)", through the real `M.onSeasonePhials`. |

## Why each checklist missed this, and what found it

- `state.md` found faults 1 and 2. Fault 1 by asking who acts after a refusal, and in which state; fault 2 by running
  the comparator on a series the tests did not hold. The check could ask of every new refusal: name the path that
  runs next, and show it can act in each state the refusal can fire in (the affixes, the boons, the limbs).
- `commands.md` found faults 3 and 4: it reads every send and every caller of a send path, across files. Fault 4 is a
  caller in another file; fault 3 is two readers of one question that disagree.
- The author's tests asserted the refusal (the bound holds) and not the outcome after it. A refusal test should end
  in the state the client is in after the refusal, with each floor switched off once.
