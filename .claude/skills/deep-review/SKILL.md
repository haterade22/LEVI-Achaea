---
name: deep-review
description: Use before you push a change of shipped Lua, tests, tools or CI, and to audit one system or class. Picks the checklists by the risk of the change, starts independent reviewers, refutes severe findings before a fix, and records what was missed.
argument-hint: "[nothing for this branch, or a system or class to audit]"
---

# Deep review

Run it when the change is complete and before the push. The reviewers only read. You, the session that started them, change code.
`tools/ci_local.py` ends each run with the review that this branch owes.

## 1. Gates first

Run `C:/Python314/python.exe -B tools/ci_local.py` on this exact change. Correct a red step before a reviewer starts: a machine is better at
syntax, dead callees, load order, width and versions, so no checklist asks for them.

## 2. Scope: what runs, and why

`C:/Python314/python.exe -B tools/review_scope.py` names the tier, the checklists, their files and the number of reviewers. For an audit:
`--files "<glob>" ...`. The rule is in `scope.toml`, beside this file. It is the only copy:

- **Tier 1**: the shared core (escape, curing, queue, tracking, login, updater) or a large change. Opus reads, because combat logic needs it.
- **Tier 2**: other shipped files, tests, tools, CI. One reviewer reads every checklist that applies: Opus for a script with combat logic,
  Sonnet for the rest.
- **Tier 3**: documents and `kb/` only. No reviewer.

| Checklist | Its question |
|---|---|
| `state.md` | Which line of the game says that this is true, and what ends it? |
| `commands.md` | What does this send, what does it cost and delete, who answers, who else sends it? |
| `triggers.md` | Does the pattern fit the captured row, once, for the right person? |
| `saved-data.md` | What happens to an old profile, another player, a reload, the client's speed? |
| `tests-and-tools.md` | Can this test fail, and can this gate pass a broken state? |

You may add a checklist that the tool left out. Leave one out only with a reason in your report.

## 3. Launch

Start built-in agents (`general-purpose`, with `model` as the tool says), at most four at a time, with this brief and nothing else:

```
Read <tree>/docs/ai-includes/agent-brief.md first, then <tree>/.claude/skills/deep-review/reviewer.md.
Checklist: <tree>/.claude/skills/deep-review/lenses/<file>. It is your whole task and your output format.
TREE: <absolute path>    DIFF: git -C <tree> diff <merge base with origin/main> (for an audit: the files as they are; a file of the
      list that is not in the diff is new: read it whole)
FILES: <the list of the tool for this checklist>
NOTES: <the purpose in two sentences; the maintainer's decisions with their dates; your doubts as questions, never as facts>
```

Do not change a file while a reviewer reads it. A reviewer that returns nothing is UNVERIFIED: start it again, one model higher.

## 4. Refute before you fix

A finding is a claim. For each CRITICAL or HIGH, start one more reviewer with only the finding, and ask it to refute it with a quoted line
or a captured row. Read each other finding at its line yourself. A refuted finding is named in your report with the line that refutes it.
When a CRITICAL or HIGH is confirmed, run the checklists that the tier left out on the files involved.

## 5. Fix, prove, record

1. Correct every route to the harm, not only the example, and every place that reads or writes the same thing.
2. Each fix has a test. Take the fix out again and see the test fail. Then run the gates, and review the fix of a severe finding like new code.
3. A confirmed CRITICAL or HIGH, and a defect that reached the player although a review read that code, gets a row in
   `docs/reviews/rca-<topic>-<date>.md`: a table (number, severity, what was wrong, why it was missed, what prevents it) and a section "Why
   each checklist missed this". The changelog tells the fix; a lesson that can come back goes to `.claude/AGENTS.md`.
4. The scheduled refresh reads those three, and it changes these checklists (`docs/ai-includes/review-refresh.md`). Do not add a check by
   hand because of one finding.

Report to the user: the tier and why, the findings with their result (fixed, refuted, open), and what nobody reviewed.
