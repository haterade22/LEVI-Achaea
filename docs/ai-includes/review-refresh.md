# The deep review and its scheduled refresh

Since 2026-12-03 this repository has one review (the skill `deep-review`) and one program that keeps its checklists up to date from our own
defects (`tools/review_refresh.py`). The program came from the maintainer's TAOM project. This page is for the session that works on
either of them, or that has to tell the maintainer what happened.

## The review

| Part | Where | What it holds |
|---|---|---|
| The steps | `.claude/skills/deep-review/SKILL.md` | gates, scope, launch, refute, fix, record |
| The rule | `.claude/skills/deep-review/scope.toml` | which checklists a change needs, and how many reviewers. The only copy |
| The tool | `tools/review_scope.py` | applies the rule to this branch, a commit, or a list of files |
| The checklists | `.claude/skills/deep-review/lenses/` | five files, one question each |
| The reviewer's contract | `.claude/skills/deep-review/reviewer.md` | a built-in agent reads it. `.claude/agents/` is not offered here (`docs/reference/harness-facts.md`) |

`tools/ci_local.py` ends with the line `Review: ...`, the review that the branch owes. It is a reminder and not a gate: no machine can see
that a review was good. The reason for the line: until 2026-12-03 the skill existed and never ran, in 59 sessions with a transcript.

## The refresh

Once a day a Windows task ("LEVI review refresh") runs `tools/review_refresh.py run` from the main checkout. On most days it ends in seconds,
with no model call. It is due after 120 new records, or after 45 days with at least 20. A record is a new entry of `CHANGELOG.md` or a new
`docs/reviews/rca-*.md`. The program waits while `Bannerlord*` or `TaleWorlds.MountAndBlade*` runs, and at least 7 days after its last run.

A run that is due makes its own worktree under `E:/LEVI-Review-Refresh/trees` and goes through these stages:

1. `trunk`: the full local check on `main`. A red `main` postpones the run: nothing is spent, and it starts again when `main` has moved.
2. `pack`, `read`: four Sonnet readers read the new changelog entries, lessons and records, and report the classes of defects.
3. `edit`: Opus corrects the checklists, the rule or a Lua test, in a draft folder. It cuts as much as it adds.
4. `gates`: the full local check on the result. A red gate goes back to the editor twice, then the run stops.
5. `critic`: a second Opus run tries to show that the change is worse or false. The editor answers.
6. `replay`: each case in `tools/review_refresh_kit/cases/` is a commit that still holds a known defect. The new checklist must find it.
7. `publish`: one commit on the branch `review-refresh/<date>`, **one pull request**, and a Windows notification.

**What the maintainer does:** read the pull request, above all the record `docs/reviews/review-refresh-<date>.md` and the diff of
`src_new/tests/`, and merge it or close it. Nothing is live before that. This pull request is the one exception to "no pull requests" (the
maintainer, 2026-11-11): a program wrote the change, and it changes the rules that judge our later changes, so a person decides. Do not
merge it for the maintainer.

### Commands (from the main checkout)

```bash
C:/Python314/python.exe -B tools/review_refresh.py status          # the last run, its stages and its notes
C:/Python314/python.exe -B tools/review_refresh.py due             # exit 0: due, 1: not due, 2: cannot tell
C:/Python314/python.exe -B tools/review_refresh.py pack --out <new folder>   # what the readers would get; no model call
C:/Python314/python.exe -B tools/review_refresh.py replay --lens state --out <new folder>    # ask a checklist for its known defects
C:/Python314/python.exe -B tools/review_refresh.py run --now       # a complete run, due or not (some hours)
pwsh tools/register_review_refresh_task.ps1 -At 05:20              # registers the task; -Unregister removes it
```

The task takes the program, its settings and its prompts from the main checkout, and the checklists and cases from `origin/main`. So a change of
the program or of `tools/review_refresh_kit/` counts only after the main checkout is fast-forwarded.

State, prompts, reports and the log are in `E:/LEVI-Review-Refresh/`, outside the repository. A run that stopped continues at its stage the
next day, three times at most. `status` says what it needs.

### What it may not do

The limits are in `tools/review_refresh_kit/config.toml` and in the program, and `tools/test_review_refresh.py` holds them:

- The model has no git write, no push, no web and no hooks. The program itself commits and opens the pull request. It never merges.
- It may change the files of the review, Lua tests, replay cases, `docs/ai-includes/` and `docs/reference/`. It may not change shipped Lua,
  `kb/`, the changelog, a check script, `ci_steps.json`, `build.yml`, `CLAUDE.md`, its own program or its own prompts.
- The usual ways to remove or silence a test stop the run (`review.silenced`), and so does a change of what an existing replay case must find.
  It is a list of patterns and not a proof: read the diff of `src_new/tests/` and of the cases.
- The pull request, the commit message and the record may hold no home folder, email address or login token (`public_text.py` in the kit).
- The limit on the size of all review files is `review.max_bytes`. To raise it, ask the maintainer.

### What we changed in the program

`tools/review_refresh.py` is the package of 2026-12-03 with three additions. A later version from TAOM must keep them:

1. `due.entry_files`: each new dated heading of a file counts as one record. Our record of a defect is an entry of one long changelog.
2. `lesson_blocks`: a long list of entries is split, so that several readers share it. The package gives it to one reader.
3. `review.names` and `review.code`: the pattern of a name in our code, and where it must stand. The package looks only for names with a capital
   letter, in each file; ours are `ataxia_saveSettings`, and the changelog keeps the name of each deleted function.

`tools/tests/test_review_refresh.py` is the package's own test file, unchanged. `tools/test_review_refresh.py` adds ours and runs both. The
long tests run in CI, and on this machine when the program changed (`--all` runs them always).

## A replay case

One TOML file: `lens`, `commit` (the last one that holds the defect), `files`, `scope` (the author's purpose, never a hint), `expect` (patterns
that a good answer holds), `redact` (the example in the checklist that tells this story), `samples` (two good answers) and `bad_samples`
(two answers about the same code that did not find the defect). A test proves the patterns with both: the first patterns of 2026-12-03 accepted
each answer that only named the file. Judge a miss by its answer file before you believe it: one run is one sample, and a pattern can be too narrow.
