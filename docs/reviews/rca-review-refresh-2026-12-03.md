# Root causes: the faults in the first version of the new review, 2026-12-03

For the next refresh of the checklists. The change was `b4ee1c4e` (five checklists, three wider gates, the refresh program). Two independent
Opus reviewers read it before the commit. Every fault below was corrected before the push, and none reached a player.

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | Three of five new patterns in `tools/check_orphans.py`, check 3, did not match the line of the incident that they named: `send("cq all;goto 11090")` (v4.7.560), `if ataxiaTemp.shieldRaiseAt == nowT` (v4.7.469), and a save in a script (v4.7.596) | The test used lines that the author invented to fit the pattern. Nobody opened the diff of the release | The test holds the removed lines of v4.7.456, v4.7.469, v4.7.481 and v4.7.560. The save in a script is named as not seen. The wider pattern found a second place at once (`highlighting/037_Denizen_Clumsy_Proc.lua`) |
| 2 | HIGH | Six of seven replay cases accepted an answer that did not find the defect: the pattern fitted each answer that named the file or the command | Each pattern was tested with two good answers and with no wrong one | Each case has `bad_samples`, and `tools/test_review_refresh.py` fails when a pattern accepts one |
| 3 | HIGH | The rule did not pick `saved-data.md` for `M._busy = true`, the field of the v4.7.336 incident that this checklist cites. The tower's code writes saved tables through the short names `M`, `S` and `MAP` | The pattern was written from the full names in the documents and not from the code. It was tried on 68 commits, but only the number of reviewers was looked at | `scope.toml` knows the short names, with a test row for each |
| 4 | HIGH | `dmap_src/`, the second package of this repository, owed no review: a commit that adds the whole package gave "none owed" | The list of shipped folders came from the build of the main package | `scope.toml` names its folders, and a test asks for them |
| 5 | MEDIUM | A known place in a gate excused its whole file: a second broken timer in `004_Aff_gains_losses.lua` passed | The list held file names. Check 3, written the same day, held counts | Both lists hold counts, with a test for "one more in a known file" |
| 6 | MEDIUM | The test "each name in the checklists exists" passed for a deleted function, because `CHANGELOG.md` keeps each name | The search read each file of the repository | The search reads code only (`review.code`) |
| 7 | MEDIUM | The review's own documentation said that a removed or skipped test stops a run. Four usual ways to silence a test did not | The sentence came from the purpose of the pattern and not from a trial | The pattern has a list of examples, and a test holds it to each. The text says that it is no proof |

## Why each checklist missed this

No checklist read the first version: the two reviewers had open questions, and no list. `tests-and-tools.md` read only the corrected version,
on Sonnet, and reported no severe fault. So this record does not say that the checklist would have found them.

- `tests-and-tools.md`, check 2 ("the input is real") speaks about rows of the game and about GMCP. Row 1 is the same fault with a line of our
  own code: the test of a gate must hold the line that the release removed.
- `tests-and-tools.md`, check 9 ("both directions") speaks about a broken and a good state. Row 2 is the same fault in a judge of answers: a
  pattern needs an answer that it must refuse.
- `tests-and-tools.md`, check 8 ("the same input as the consumer") asks for each spelling. Row 3 and row 6 are about a search that reads too few
  spellings or too many places. Check 8 does not say how to find the spellings: search the code for the thing, not for its name in the documents.
- No check asks whether a list of known cases can hide a new case in the same file (row 5).
- No check asks whether the list of places where a rule holds is complete (row 4). The folders at the root of the repository are the list.
