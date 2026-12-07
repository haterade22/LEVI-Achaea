# The processes that run by themselves

The maintainer, 2026-12-07: *"there are processes and workflows that run, some at specific times or conditions and it should make a
note of all of them and ensure they are working as intended and keep track of that."*

This is the register: one row for each process of this repository that runs on a schedule, on an event or on a condition. The check
is `tools/check_processes.py`: it reads each row's evidence and prints OK, LATE, FAIL or UNVERIFIED. `--write` puts the status and the
date into the last two columns below. It only reads: it changes no schedule, no file of a process, and nothing in the game.

```bash
C:/Python314/python.exe -B tools/check_processes.py           # the table, and the counts
C:/Python314/python.exe -B tools/check_processes.py --write   # also the last two columns of this page
```

**Statuses.** OK: the evidence shows that it ran when it should and did its work. LATE: it did not run in its time, or it waits for a
person. FAIL: it ran and failed. UNVERIFIED: nothing it leaves can say. A FAIL gets a GitHub issue.

**Cadence (installed 2026-12-07 on the maintainer's word: row `task-check`).** Run the check each day after the daily wade report
(07:50), and once a week with `--write` and a commit, so that "last checked" moves. A new process gets a row here and a judge in the
script in the same change.

**Census of 2026-12-07** (where each row was found): `.github/workflows/` (2 workflows), the Windows task scheduler (the tasks whose
command is in this repository: 2; the KAOE and TAOM tasks belong to other repositories), `.githooks/`, the active timers of the package
(`src_new/timers/`: 3 of 9 are active), and the files that the package writes in the Mudlet profile (`Book_of_Leviticus/`, `ataxia`,
`mnemosyne_history.lua`, `wades/`, `decisions/`, `fightlogs/`). No Claude Code schedule or hook runs for this repository
(`docs/reference/harness-facts.md`).

| Id | Process | Starts on | Does | Writes (the evidence) | Owner | Status, last checked | Evidence of the last check |
|---|---|---|---|---|---|---|---|
| `gh-build` | GitHub "Build & Validate" (`build.yml`) | a push to main, a `v*` tag, a pull request | every CI step; on a tag, the release with `Book_of_Leviticus.mpackage` | the run in GitHub Actions; the release | the session that pushes (`CLAUDE.md`, release order) | OK 2026-12-07 | last 2026-12-05T01:03:58Z success; 0 of 20 failed |
| `gh-dmap` | GitHub "Dementia Mapper Build & Release" (`dmap.yml`) | a push to main, a `dmap-v*` tag, a pull request | builds the standalone mapper package; on a tag, its release | the run in GitHub Actions | the session that pushes | OK 2026-12-07 | last 2026-12-05T01:00:21Z success; 0 of 20 failed |
| `task-wade` | Windows task "LEVI wade analysis" (`wade_report.py auto` of the main checkout) | every 15 minutes | imports the wade log, explains each new death, makes the numbers, the daily report, the review and one fix (below) | the task's last result; `.wades/` | the maintainer's machine (`.claude/projects/mnemosyne/10-wade-log.md`) | OK 2026-12-07 | last run 14 min ago, result 0x0 |
| `wade-import` | the import of the wade log (part of `task-wade`) | new rows in the profile's `wades/*.jsonl` | the local database | `.wades/wades.db`, not older than the newest wade log by more than 1 h | as `task-wade` | OK 2026-12-07 | the wade database written 2026-12-07 09:15, play seen 2026-12-07 09:02 |
| `wade-report` | the daily wade report (part of `task-wade`) | once a day, from 07:40 | the report page and the advice | `.wades/state.json` `report_at`, within 26 h | as `task-wade` | OK 2026-12-07 | report made 14 min ago |
| `wade-deaths` | the explanation of each death (part of `task-wade`) | a new death file from the game | a page that explains the death | `.wades/deaths/<id>.md` for each `wades/deaths/<id>.txt` of the profile, within 1 h | as `task-wade` | OK 2026-12-07 | 13 deaths written, 13 explained |
| `wade-fixes` | the fix of a death (part of `task-wade`) | a death whose explanation says "fix wanted" | one fix on a local branch `death/<id>` | the last `fix <id>:` line of `.wades/auto.log`; "waits" = fixes wait for a release | as `task-wade`; a release needs the maintainer's word ("release the wade fixes") | LATE 2026-12-07 | fix 2026-12-07_090217: waits, 3 fixes are ready and not released: death/2026-12-04_094920, death/2026-12-04_131500, death/2026-12-04_135230 |
| `wade-review` | the review by Claude (part of `task-wade`) | the last review is 2 days old AND 3 more wades finished | `.wades/reviews/`, and the review in the report | the last `review:` line of `.wades/auto.log` | as `task-wade` | OK 2026-12-07 | review: no (0 new finished wades in the log, 3 are needed) |
| `task-refresh` | Windows task "LEVI review refresh" (`tools/review_refresh.py run`) | each day at 05:20 | the run below | the task's last result | the maintainer's machine (`docs/ai-includes/review-refresh.md`) | OK 2026-12-07 | last run 4.2 h ago, result 0x0 |
| `refresh-run` | the review refresh itself | every 7 days (the daily run says "not due" between) | refreshes the review checklists from our defects; opens ONE pull request that only the maintainer merges | `E:/LEVI-Review-Refresh/refresh.log`; the pull request | as `task-refresh` | OK 2026-12-07 | last run 2026-12-07; last review 2026-12-04 |
| `task-check` | Windows task "LEVI daily health check" (`pythonw.exe -B tools/check_processes.py --issue --log D:/LEVI-Data/process-check.log`, working folder: the main checkout). Undo: `Unregister-ScheduledTask -TaskName "LEVI daily health check" -Confirm:$false` | each day at 07:50 | runs this check; opens one GitHub issue (title `Process check FAIL: <id>`) for each FAIL row that has no open issue; writes nothing else | the task's last result; `D:/LEVI-Data/process-check.log` | the maintainer's machine (installed 2026-12-07, the maintainer's word) | OK 2026-12-07 | installed |
| `git-prepush` | the pre-push hook (`.githooks/pre-push`) | each `git push` | refuses two `v*` tags in one push, a wrong tag, a tag off main, a rewrite of main | `core.hooksPath = .githooks` in the main checkout | each session | OK 2026-12-07 | core.hooksPath = .githooks |
| `game-update` | the updater in the game (`misc_scripts/021_Auto_Update.lua`) | each login | compares `version.txt` on GitHub with the installed version and OFFERS the update; the maintainer reimports | `Book_of_Leviticus/config.lua` in the profile against the latest release | the maintainer (reimport) | OK 2026-12-07 | installed v4.7.618 = latest |
| `game-decisions` | the decision log (`misc_scripts/034_Decision_Log.lua`) | each decision of a system while we play | one log file per login and class | the profile's `decisions/*.log`, written within a day of the saved settings | the package | OK 2026-12-07 | the decision log written 2026-12-07 09:29, play seen 2026-12-07 09:06 |
| `game-save` | the save of the settings and its backup | each change of a setting, and the exit | `ataxia`, `ataxia.bak` and the other saved tables | the profile's `ataxia`, within a day of play | the package (`.claude/projects/persistence/README.md`; issue #177 is its open defect) | OK 2026-12-07 | the saved settings (ataxia) written 2026-12-07 09:06, play seen 2026-12-07 09:29 |
| `game-history` | the Mnemosyne history (`mnemosyne/007_History.lua`) | each offer, claim and ripple in the tower | the history and its backup | the profile's `mnemosyne_history.lua`, within a day of play | the package | OK 2026-12-07 | the Mnemosyne history written 2026-12-07 09:29, play seen 2026-12-07 09:29 |
| `game-wadelog` | the wade log (`mnemosyne/020_Wade_Log.lua`) | each wade (on by default, `wadelog off` stops it) | one JSON-lines file per wade session; a death file per death | the profile's `wades/*.jsonl`, within 7 days of play | the package | OK 2026-12-07 | the wade log written 2026-12-07 09:02, play seen 2026-12-07 09:29 |
| `game-fightlog` | the fight log (`fightlog`, `kb/README.md`, "Capture tools") | a PvP fight starts | one log file per fight | the profile's `fightlogs/` | the package | UNVERIFIED 2026-12-07 | it records a PvP fight; newest 2026-12-02; no source says when the last fight was |
| `timer-bard` | timer "Bard Performance" (`src_new/timers/.../my_timers/004_Bard_Performance.lua`) | every 15 minutes, when the class is Bard | keeps the bard's composition up (`ataxiaBasher_bardCompose`) | nothing | the package | UNVERIFIED 2026-12-07 | a game timer that writes nothing: only its source can be read (docs/processes.md) |
| `timer-nightmare` | timer "NIGHTMARE AFFLICTION" (`src_new/timers/.../apo/002_NIGHTMARE_AFFLICTION.lua`) | every 8.5 s while active | the Apostate nightmare affliction clock | nothing | the package | UNVERIFIED 2026-12-07 | a game timer that writes nothing: only its source can be read (docs/processes.md) |
| `timer-mapper` | timer "Check for updates periodically" (`src_new/timers/mudlet-mapper/`) | every hour | the Mudlet Mapper's own map update check (a separate package: `.claude/projects/mapper/README.md`) | nothing | the mapper package | UNVERIFIED 2026-12-07 | a game timer that writes nothing: only its source can be read (docs/processes.md) |
