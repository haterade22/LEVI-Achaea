# Review refresh, 2026-12-03 (the first one, by hand)

For the next refresh, for the session that works on the review, and for the maintainer. How the review and its refresh work:
`docs/ai-includes/review-refresh.md`. This page says what was found, what changed, and what is still open.

## Summary

The skill `deep-review` existed from 2026-04-10. In 59 sessions with a transcript it never ran. It always asked the same four lists, on
Sonnet, whatever the change was. The lists named neither the Trap Sheet nor `.claude/AGENTS.md` nor `kb/`, and some of their checks were
false or belonged to a gate.

The review has five checklists now, and 38 of the 56 checks name the release that paid for them. They come from all changelog entries from v4.7.318
to v4.7.597 and from all lessons. A rule (`scope.toml`) picks the checklists and the model from the changed files and lines, and
`tools/ci_local.py` ends each run with the review that the branch owes. What a machine can decide went into three gates. They list 19
places in active code, see below.

Seven known defects are replay cases. With the same model and the same question, the old lists found six of the seven, and the new
checklists found all seven, one of them not in each answer (below). So the main fault of the old review was that nothing started it. Its text was the smaller one.

A Windows task looks once a day if enough new records exist. Then a program corrects the checklists, proves them and opens a pull request.
The maintainer merges it.

## Evidence

- `CHANGELOG.md` from v4.7.318 to v4.7.597: 303 entries, 758 KB. `.claude/AGENTS.md`: 131 KB. Each part had one reader, and each version
  that a checklist names was opened again after that.
- 59 transcripts of sessions: no call of `deep-review`.
- Two independent Opus reviewers read the finished change. They reported 31 findings. Each was read at its line, and each led
  to a correction of code, a test or a text. The important ones:
  three of the new gate patterns did not fit the line of their own incident; the rule did not see the tower's short names for saved tables
  (`M.`, `S.`); the second package (`dmap_src/`) owed no review; and six of the seven replay patterns accepted an answer that did not find the
  defect.
- The replays. "Old" is the text of the four lists at `6bc1eec8`. The case's own example is taken out of the new checklist. The model
  has no history and no lessons, only the files of the commit that holds the defect.

| Case | Release | Old lists, Opus | New checklist, Opus | Old lists as they were defined (Sonnet, one for each list) |
|---|---|---|---|---|
| `a-refusal-that-nobody-reads` | v4.7.575 | **missed, 3 of 3 runs** | found, 3 of 3 runs | missed by all three |
| `one-more-sender` | v4.7.566 | found | found | found |
| `a-diagnose-deletes-the-escape` | v4.7.448 | found | found | found |
| `affix-outlives-its-ripple` | v4.7.597 | found | found | found |
| `save-for-each-row` | v4.7.596 | found | found | not asked |
| `claim-counts-before-the-answer` | v4.7.595 | found | found | not asked |
| `a-count-in-brackets` | v4.7.562 | found | found | not asked |

One answer is one sample. Only the first case was asked more than once. Later the same evening the program asked it five times more, with this
checklist and with the one of its own first run: two answers found it and three did not. So the new text finds that defect in 5 of 8 answers, and the old
one in 0 of 6. Each question named two to four files and one system; a review
of a whole release is harder than that, and no replay measures it.

## Classes

The count is the number of records in the evidence that belong to the class. A record can be in two classes.

| Class | Records | Where it went |
|---|---|---|
| A belief is written when we send, not when the game answers | 25 | `state.md` 1 and 2 |
| One event with two recorders, one fact in two variables | 13 | `state.md` 3 and 4, `triggers.md` 4 |
| A name, key or value that nobody writes or reads | 27 | `state.md` 5; calls of missing functions stay in `tools/check_orphans.py` |
| A value that is not cleared at the end of its truth | 25 | `state.md` 6 and 7 |
| A rule that holds at one place and not at its neighbours | 34 | `commands.md` 7 and 8 |
| A refusal that nobody reads, a repeat without an end | 30 | `commands.md` 3 and 4, `state.md` 8 |
| A limit that refuses the rescue | 11 | `commands.md` 9, `state.md` 9 |
| A command that deletes another one, two spenders of one balance | 30 | `commands.md` 5 and 6 |
| A command, cost or condition without a source | 35 | `commands.md` 1 and 2 |
| A pattern or a decoder that never fits the game's line | 30 | `triggers.md` 1 and 2; regex text in a plain-text pattern is a gate now (`tools/check_wrap.py`) |
| The line is about somebody else | 20 | `triggers.md` 3 |
| Lua and Mudlet traps | about 15 | `triggers.md` 7 and 8; five of them are in check 3 of `tools/check_orphans.py`; the text of a timer is in `tools/check_load.py` |
| Saved data, old profiles, other players, cost for the client | about 40 | `saved-data.md` |
| A test that proves only itself | 16 | `tests-and-tools.md` 1 to 6 |
| A fix that wakes code which never ran before; a class or a mode without a check; a silent guard | about 20 | `state.md` 10, `commands.md` 10 and 11 |

## Cut

From the old lists:

| Text | Why |
|---|---|
| Lua 5.1 syntax, YAML headers, version and changelog heading, missing callees | gates: `syntax`, `yaml`, `convert-test`, `version`, `orphans`, `load` |
| "luacheck would pass" | there is no such step |
| "`./build.sh` succeeds" | a reviewer may not run it; CI builds |
| String concatenation in loops, dead code, severity without a case | no record in the evidence |
| "Commands sent only when on balance" | false: the server's queue holds a command until balance is there, and most of ours go that way |
| "pcall around GMCP parsing" | it hid faults (the silent guards of the evidence) |
| "Proper GMCP cross-referencing to reject illusions" | no record in the evidence |
| "Missing patterns: known game output not covered by any trigger" | nobody can check it without a source |
| Sonnet for combat logic | `CLAUDE.md` gives combat logic to Opus |

`review-codex` and `codex-verify` held a second and a third copy of the old list. They point to the checklists now.

## Not done, and why

**Fixed since, in v4.7.601:** every defect in this section, after a second check at its line. The
haemophilia trigger was deleted, not repaired (its line proves bleeding, CHANGELOG v4.7.601). The two gates under "Not built" are
still not built.

**No shipped Lua changed here.** The three gates list what they found. Each list fails when its site is gone, and when one more appears:

- `tools/check_wrap.py`, `REGEX_AS_TEXT`: seven patterns that can never match. Four cost something: the refusal of a second
  performance of the Bard, the Infernal's haemophilia, our own burns from a firestorm, and the warning of a Depthswalker portal.
- `tools/check_load.py`, `KNOWN_TIMERS`: two timers whose code does not compile. No restoration goes to the legs 2 s after internal
  bleeding, and there is no reminder an hour after a prospect.
- `tools/check_orphans.py`, `INCIDENT_KNOWN`: ten sites in eight files. Open are five ids on saved tables, the `false` that
  `462_NEW_DEADEYES.lua` loses, and the echo of `highlighting/037_Denizen_Clumsy_Proc.lua`, which says "once in 3 s" and has no limit.

**Defects that the work met, also open:**

- `basher/001_Bashing_Functions.lua:260-265`: with two unknown afflictions the round sends a DIAGNOSE before the shield, also when the danger
  level says "shield". It stands in the queue that the last stand's shield uses, and the shield is not sent again for 3 s. Trigger 348 and the
  swarm's own DIAGNOSE got this rule after the death of 2026-11-30; this sender did not. Three of five replay answers on the equilibrium
  rule report it. No test or log shows it yet.
- `001_Save_Load_Settings.lua`: a settings file that exists but is damaged raises an error, the session goes on with defaults, and the next
  save copies the damaged file over the good `.bak`. `findFile` takes the `.bak` only when the first file is missing. Issue #177 is about the
  third copy, the profile backup.
- `197_Magi_Reset.lua:14`, the alias `mreset`, calls `tget:new`, and no file defines `tget`: the alias raises an error.

**Not built:**

- A gate for ids of timers and handlers behind the short names `M.` and `S.`: 43 such lines exist in the tower's code, and its state is kept
  there on purpose in most of them. `saved-data.md` 1 asks for it.
- A gate for a save in a script that a trigger calls for each row. `saved-data.md` 3 asks for it.
- An outside model as a second critic. The maintainer asks for outside models job by job.

Read up to trunk commit: 6bc1eec86ad2c80672e74db32ccf9cfb4064b3f4
