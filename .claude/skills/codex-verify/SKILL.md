---
name: codex-verify
description: Dispatch an independent Codex verification job for the current changes
argument-hint: "[system-name or class-name]"
---

# Codex Independent Verification

Dispatch an independent Codex review via the codex-plugin-cc. Codex reviews with no shared Claude context.

Target: `$ARGUMENTS` (if empty, verify all uncommitted changes).

## Step 1: Identify Files to Review

- `C:/Python314/python.exe -B tools/review_scope.py` names the files and the checklists of this branch. For a system or a class:
  `--files "src_new/**/<folder>/**"`.

## Step 2: Dispatch Codex Review

```
/codex:rescue Review a change of the LEVI-Achaea combat system (a Mudlet Lua 5.1 package for the text game Achaea).

Read docs/ai-includes/agent-brief.md and .claude/skills/deep-review/reviewer.md first. They are your rules.
Then apply each of these checklists: [the paths in .claude/skills/deep-review/lenses/ that the tool named]
FILES: [file list]
PURPOSE: [two sentences, in the author's words]
```

## Step 3: Monitor Background Job

Use the Monitor tool to stream Codex progress. When complete, proceed to Step 4.

Alternatively, check manually: `/codex:status`

## Step 4: Retrieve Results

```
/codex:result
```

## Step 5: Display Report

```
CODEX VERIFICATION REPORT
==========================
Target: [system or files]

[Findings grouped by severity]

CRITICAL: N
HIGH: N
MEDIUM: N
LOW: N

VERDICT: CLEAN / ISSUES FOUND
```

## Important

- Codex knows about Mudlet and Achaea only what it reads: `reviewer.md` sends it to `.claude/AGENTS.md` and `kb/`
- If Codex flags valid Mudlet API usage as errors, those are false positives
- Codex does NOT run builds or tests -- static analysis only