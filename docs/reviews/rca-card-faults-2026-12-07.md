# Root causes: the legend deck and talisman card faults, 2026-12-07

For the next refresh of the checklists. The change was the vNEXT card faults entry of `CHANGELOG.md` (commit 98c1ee9c,
branch `card-code-faults`: the real draw line, names with an article, `aconfig seasone`, the area cards as rider
rounds, the talon's 300 s). A tier 1 review read the committed change before the push. One HIGH fault was corrected in
the working tree of `lv-card-faults`, with the MEDIUM and LOW findings of the same review (see "Review fixes" in the
vNEXT entry of `CHANGELOG.md`).

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | Area-card draw replayed for 4 s per card with no charge or ownership check; 8.4 s with no swing and no class cure for a player without the cards | The tests only model a deck that answers (the direct ataxiaBasher_mnemLdeckConfirm call, or the refusal). Nothing models silence or "another player" (saved-data check 6, commands check 4) | Charge gate, give up for the session after one silent hold, the area card never ahead of an owed class cure |
