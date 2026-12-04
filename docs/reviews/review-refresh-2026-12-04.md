# Review refresh, 2026-12-04

For the next refresh and for the maintainer. How the review and its refresh work: `docs/ai-includes/review-refresh.md`.

## Summary

The evidence since the first refresh is small: one root-cause record (`docs/reviews/rca-review-refresh-2026-12-03.md`, seven rows
about the first version of the new review) and one lesson in `.claude/AGENTS.md`. No release came in between. Each fault of the record
was corrected before its push, and most of them now have a gate. What the record asked of the checklists had not landed.

`tests-and-tools.md` now says what the record found missing: a gate over our own code is tested with the lines that its release
removed; the spellings of a thing are found in the code and not in the documents (rows 3 and 6), and a list of places where a rule holds
names or excuses each folder at the root that holds code (row 4); a judge of answers has answers that it must refuse; a list of known cases holds a count for each row, so
that one more case in a listed file fails. Each sentence names its row of the record.

While checking that last point, the width gate turned out to have the same fault: `tools/check_wrap.py` excuses each listed file whole.
It is a check script, so it is a proposal below.

One correction: `reviewer.md` said that code in a switched-off item does not run. A switched-off script runs its code at load, but not
its event handlers (v4.7.590); `triggers.md` 5 now points a script to that line.

To stay within the size, the five checklists no longer repeat the fields of a finding: `reviewer.md` lists them once, and each
checklist names only what it adds. Two sentences without a source are gone.

No replay case was added: no commit of this repository holds one of these defects.

## Evidence

- The pack: `rca-review-refresh-2026-12-03.md` (read whole, rows 1 to 7, with its section "Why each checklist missed this"), the lesson
  "A review that nothing starts does not run (2026-12-03)" of `.claude/AGENTS.md`, and issue #177 (open, known; nothing for the review).
  `git log 6bc1eec8..acad3800` shows two commits, `b4ee1c4e` and `acad3800`, and no changelog entry, so the pack is complete. The second
  reader thought its part was cut off; it was not, the part only held the lesson.
- The first reader's citations, opened in this run: rca rows 1 to 4 and lines 21 to 28; `tests-and-tools.md` lines 8, 20, 21-22 and 24;
  `scope.toml` lines 4-5, 40, 54 and 59; `SKILL.md` lines 65-66. Each matched. Its line numbers count lines of the pack, not of the file
  (its "rca:14-15" is line 21-22 of the record).
- That the fixes of the record stand: `tools/test_check_orphans.py:217-227` holds the removed lines of v4.7.456, .469, .481 and .560, and
  `git log -S` finds the lines of v4.7.469 (`40847490`) and v4.7.560 (`ff28a196`). `tools/test_review_scope.py:54-59` asks for
  `dmap_src`, and line 71 for `M._busy`. `tools/test_review_refresh.py:123-125` refuses a case whose pattern accepts a bad sample.
  `tools/test_check_load.py:57` holds "one more in a known file".
- New in this run: `tools/check_wrap.py:39-178` (`ALLOWLIST`, a set of file names) and `:288` (`if rel not in ALLOWLIST`).
- `.claude/AGENTS.md:852-858`: a switched-off script still runs its code, not its event handlers; an alias, a trigger, a timer or a key
  that is off does not run.
- `.github/workflows/build.yml:16` and `:205`: CI runs on `ubuntu-latest` only. `tools/ci_steps.json:49`: `ci-local-test` compares the
  step table with `build.yml`, not the systems.
- `CHANGELOG.md`: 117 headings from 2026-11-13 to 2026-12-03, 104 of them versions (v4.7.494 to v4.7.597), as `scope.toml` says; the
  other 13 have no version (for example "(docs only, no version bump)").

## Classes

| Class | Incidents | Where it went |
|---|---|---|
| The test of a gate uses lines written to fit its pattern | rca row 1 | Site: gated (`tools/test_check_orphans.py:217`). Rule: `tests-and-tools.md` 2 |
| A judge of answers has no answer it must refuse | rca row 2 | Site: gated (`tools/test_review_refresh.py:123`). Rule: one sentence in `tests-and-tools.md` 9 |
| A search reads the names of the documents, or too many places | rca rows 3 and 6 | Site: gated (`tools/test_review_scope.py:71`, `review.code`). Rule: `tests-and-tools.md` 8 |
| The list of places where a rule holds is incomplete | rca row 4 | Site: gated (`tools/test_review_scope.py:54-59`). Rule: `tests-and-tools.md` 8. A gate for the next root folder: proposal below |
| A list of known cases hides a new case in a listed file | rca row 5; `tools/check_wrap.py:288`, found in this run | `tests-and-tools.md` 9. The width gate: proposal below |
| A pattern said to stop more than it does | rca row 7 | Nothing: `silenced_examples` in the kit's config and its test hold it, and `docs/ai-includes/review-refresh.md:65-66` says it is no proof |
| A duty that no command names does not run | the lesson of 2026-12-03 | Nothing: `tools/ci_local.py` names the review that the branch owes (`docs/ai-includes/review-refresh.md:17`) |

The two readers found no class on their own, so no class is strong. The first reader's classes A to E are rows 1 to 5; it did not see
rows 6 and 7, because the pack holds only the severe rows.

## Cut

| Text | Why |
|---|---|
| The fields of a finding (`path:line`, the quoted line, severity, correction, test) in the OUTPUT of all five checklists | said five times; `reviewer.md` says it once now |
| `reviewer.md`: "A finding has `path:line` and the quoted line that proves it" in the bullet on evidence | the same as the new bullet on a finding |
| `reviewer.md`: "Code in a switched-off item, or in a group that is switched off, does not run" | false for a script (`.claude/AGENTS.md:852`); corrected |
| `tests-and-tools.md` 8: "Where else can the fault be?" | a question with nothing to open; the new sentence says where to search |
| `tests-and-tools.md` 11: "(The rows in CI have a gate.)" | no gate compares the systems: CI runs on Ubuntu only, and `ci-local-test` compares the step table |
| `triggers.md` 5: the long form | the half on switched-off items is in `reviewer.md` |
| `SKILL.md` 2: "It is the only copy" | `scope.toml:1-2` says it |

## After the critic

Six findings, each true at its source and corrected:
1. `tests-and-tools.md` OUTPUT had narrowed HIGH to "a file of the repository". HIGH here is this list's minimum and does not contradict
   CRITICAL in `reviewer.md`; `tools/mudlet_install_test.py:254` deletes the `--work` folder, and `tools/fightlog_import.py:25` reads
   the Mudlet profiles. It now says "damage data: a file of the repository, a Mudlet profile, a folder that a flag names".
2. `reviewer.md`: "a switched-off script does [run]" now says that its code runs at load, but not its event handlers
   (`.claude/AGENTS.md:854-855`).
3. `tests-and-tools.md` 8 merged rows 3/6 (search the code, not the documents) with row 4 (the places of a rule); it is two sentences now.
4. The count of `CHANGELOG.md` headings was 117, not 104 (104 are versions); the Evidence and the proposal for `config.toml` are corrected.
5. `triggers.md` 5 judged a script by `isActive` alone; it now points a script to `reviewer.md`.
6. `tests-and-tools.md` 2 said "a gate holds the lines"; the record's rule (rca line 22) is about the gate's test.

## Not done, and why

- **`tools/check_wrap.py`: one more too-wide pattern in a listed file passes.** `ALLOWLIST` (lines 39-178) holds about 138 file names, and
  line 288 skips every pattern of a listed file. A trigger with more than one pattern can get a new one that never fits, and the gate stays
  green. This is the fault of rca row 5, which `REGEX_AS_TEXT` in the same file and both lists of `tools/check_orphans.py` and
  `tools/check_load.py` no longer have. Proposal for the maintainer: make `ALLOWLIST` a map from file to the number of too-wide patterns,
  fail on one more and on one fewer, and add a test "one more in a known file" to `tools/test_check_wrap.py`, like
  `tools/test_check_load.py:57`. Today it would report nothing new. A check script may not change in a refresh.
- **A gate for the next root folder (rca row 4).** Proposal: a test in `tools/test_review_scope.py` that takes the first part of each path
  of `git ls-files '*.lua'`, and fails for a folder that neither `scope.toml` (`shipped`, or the `paths` of a `[[lens]]`) nor a list of
  folders that do not ship names. The list would be `.claude/` (the templates and old code of the documents) and `muddler_project/`
  (generated). Today it would report nothing: `src_new/`, `dmap_src/` and `tools/` are named. The refresh may not change a Python test.
- **A wrong word in the config.** `tools/review_refresh_kit/config.toml:18`, the comment of `[due]`, says that 117 versions came out
  from 2026-11-13 to 2026-12-03. 117 is right for the dated headings of `CHANGELOG.md`, which the due counter counts
  (`docs/ai-includes/review-refresh.md:74`); 104 of them are versions. Proposal: "117 entries". The config is not a file that a refresh
  may change.
- **Checks that name no release.** The lesson of 2026-12-03 says each check names the release that paid for it. These do not:
  `commands.md` 8 and 11, `triggers.md` 5, 6 and 10, `saved-data.md` 8 and 10, `tests-and-tools.md` 5, 6, 7, 10, 11, 12, 13 and 14. They
  came from classes of the first refresh, so this run did not cut them. The next refresh should give each a release from its evidence,
  or cut it.
- **The size.** This run could not run `tools/test_review_refresh.py`. The changed files were cut by about as many bytes as were added;
  the repair after the critic added about 150 bytes more. The gates stage measures it.
- No defect of shipped code was met in this run. Whether the three that the first refresh left open are fixed was not checked.

Read up to trunk commit: acad38003b5361bc55218e2538fdb7129d071632
