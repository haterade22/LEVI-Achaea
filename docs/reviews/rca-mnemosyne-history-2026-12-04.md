# Root causes: the open climb lost after a file sync, in the first cut of v4.7.602, 2026-12-04

For the next refresh of the checklists. The change was the first cut of v4.7.602 (`e9270245`, not pushed): the fixes of
the review of v4.7.599 for the tower's run history, archive and seasons. Four reviewers read it before the push, and
three more read the fixes of their findings. Fault 1 was corrected before the push, and it reached no player. Fault 2
was in the released code since v4.7.596 (the backup) and v4.7.599 (its guard); no report of a loss is known.

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH (CRITICAL by the saved-data rubric, because saved rows were lost; a file sync must come first) | Two fixes of the same release worked against each other. The archive floor (`_archiveFloor`) raised a history that a sync had put back to the run after the archive's highest. In real play that is the run of the open climb, which only the `.bak` still held. The backup guard read the `.bak`'s run only at the first save, after that raise, so `run < bakRun` was false: the `.bak` was overwritten, and the open climb was in no file | Each fix had its own test, and no test ran the two together. The guard's test built its history with a helper (`climbs(5)`) that never starts a climb, so its archive was empty and the floor never ran. The client never has that state: in real play each closed climb is in the archive. The author wrote both fixes in one sitting and did not ask what the second did to the state that the first reads | The load reads the `.bak` before the tidy, and uses it when its run is higher (`007_History.lua`, `_historyLoad`). The test "a history that a sync put back is older than its backup" (`test_history_file.lua`) builds its history with `_historyNewRun`, as the client does, and fails with the fix taken out. Lesson: `.claude/AGENTS.md`, "Two fixes of one release can cancel each other" |
| 2 | HIGH | "Older than the backup" was the run number alone, at the load and in the guard. A file sync within ONE climb puts back the same run with fewer offers: that file replaced the backup, and the newest offers of the open climb were in no file | Every test of a sync, and the fix of fault 1, built the older file with a LOWER run. The author and the first four reviewers asked which run is older, not which file is older; a climb has many saves | A count of saves (`history.saves`): of two files of one run, the one with fewer saves is older, at the load and in the guard (`007_History.lua`, `stamp` and `olderThan`). A file from before the count compares the offers of its open climb, which only grow. The first fix compared only the offers, and the next reviewer found that it missed a claim and the pause mark. Tests: `test_history_file.lua`, "a sync within one climb", "a sync within one climb that took only a claim back" and "the same run with fewer saves". Each fails with its part taken out |

## Why each checklist missed this

Fault 1: two checklists found it, each with a probe on the real modules: `saved-data.md` (check 4, a damaged, empty or missing
file) and `state.md` (its table of who sets and who reads `history.run`). Two reviewers that found the same fault
independently are the reason the severity was not argued further.

- `tests-and-tools.md` read the guard's test and passed it. Its check of real input speaks about rows of the game and
  GMCP. The same fault here is a test STATE that the client never makes: closed climbs in the history, and an empty
  archive. The check could ask: does the test build its state through the same calls as the client?
- `triggers.md` does not read this code.
- The review of v4.7.599 could not see it: both fixes are from v4.7.602.
- Fault 2: `saved-data.md` found it on the second pass, when it read the fixes of fault 1. Its check 4 (a damaged, empty or missing file) speaks of a file that is lost or broken, not of a whole file
  that is one save too old. The check could ask: what does each guard compare, and can two files with the same value be
  of different age?
