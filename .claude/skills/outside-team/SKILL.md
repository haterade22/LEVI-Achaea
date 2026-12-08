---
name: outside-team
description: "Use when the user asks to hand a job, its analysis, its simulation or its build to Gemini, Kimi, Codex and Grok, or to have them save Claude usage."
argument-hint: "[the job, or the folder of a job already dispatched]"
---

# Outside team

Claude is the project manager and the senior reviewer. Gemini, Kimi, Codex and Grok do the heavy reading,
analysis and, on a plan the evidence supports, the mechanical build. Each owes a defined deliverable;
Claude checks it against the code before any of it is used. The goal is fewer Claude tokens on reading
and writing, and none saved on checking. How to run each CLI, its traps and the limits:
[outside-models.md](../../../docs/outside-models.md).

One Codex review of one change is a smaller job: `/codex-verify` or `/review-codex`.

## This repo

Filled in at install. A slot that still reads `FILL` means the install is not finished.

| Slot | Value |
|---|---|
| Build command | `./build.sh` in the job's worktree (Git Bash). It writes only ignored folders. One build at a time on this machine |
| Full test command | `/c/Python314/python -B tools/ci_local.py`: every step of CI's `validate` job. While you work: `--quick`. One Lua test file: `/c/Python314/python tools/run_lua_tests.py <file>`. NOT RUN is never a pass |
| Review gate before a commit | The full test command before a push: push only on `Ready to push: YES`. Its row `Review: ...` names the `/deep-review` that the branch owes. For a diff that an outside model wrote, also read the whole diff and break back each fix (revert it alone and see a test fail) |
| Issue or ticket rule before a build | No issue. Claim the outcome first (`CLAUDE.md`, "Parallel Sessions", Rule A). A change to shipped Lua is a version with a `CHANGELOG.md` entry (`/version-bump`) |
| Standing permission to spend | Yes, since 2026-12-08 (the maintainer: "Sure!" to "should Achaea reviews and analyses go to the outside models first, from now on?"). The outside models do the first share of each review, census or design step; Claude checks each claim at its line, and the review that `ci_local` names still runs. Name the outside share in each report |
| Material that never leaves the machine | "What stays on this machine", below |
| How Claude settles a claim about code the models may not see | "How a claim is settled", below |
| Where design choices are recorded | The review page: `docs/reviews/<job>-<date>.md`. A decision that binds later work: an ADR in `docs/adrs/` (`/new-adr`). How a system works and why: `.claude/projects/<system>/`. What a release changed: `CHANGELOG.md` |

### What stays on this machine

The repository is public on GitHub, so a file on `origin/main` is already published. The line is git: a
packet points only at files that git tracks, plus the job's own new code. These stay here:

- The Mudlet profile, all of it. The saved `ataxia` table holds the Mnemosyne tracker token
  (`ataxia.settings.reporting.token`). The profile also holds the player database and unfiled fight logs.
- The inbox file of the knowledge base, Claude's memory folder, and every other file outside the checkout.
- Files in the checkout that git ignores: `kb/raw/logs/*.html`, the build output, the `.tmp/` of another job.
- `.claude/settings.local.json` and `.mcp.json`: tracked, but about this machine and not about the code.
- Code this project does not own, also when git tracks it. That is `src_new/*/mudlet-mapper/` (a stale copy
  of the IRE mapper) and every other folder of `src_new/scripts`, `src_new/triggers` and `src_new/aliases`
  except `levi_ataxia/`; our package does not ship them. It is also another player's script or package that
  the user gives you to port.

A character name in a filed fight log is public game data. The name or email of a real person is not.

### How a claim is settled

| The claim is about | Settle it with |
|---|---|
| A Mudlet API function | `MUDLET_API` in `tools/check_orphans.py`, then Mudlet's own documentation. The stub in `src_new/tests/mock_mudlet.lua` shows what we assume, not what Mudlet does |
| The mapper (`mmp.*`) | The upstream `mudlet-mapper.xml`, never the copy in `src_new` (`.claude/projects/mapper/README.md`) |
| The live profile: a setting, a loaded version, a trigger that fires | Mudlet's MCP `lua` tool, read-only. Check `ataxiaVersion` first. A write needs the user's approval in that turn |
| What the game does | `kb/INDEX.md` and the raw text it cites. Captured behaviour outranks wiki and AB text. If nothing is captured: an open row in `kb/CONFLICTS.md` and a check owed (`kbcapture`, a spar), never a guess |
| What our Lua does | Run the real file in a small test under `tools/run_lua_tests.py` (Lua 5.1). The `lua` on PATH is 5.4 and gives false results |

## Hard rules

1. **Authority.** A run costs money and sends code to another company. It needs the user's request to
   use the outside models for this job, or a standing permission the user has written into this repo.
   This skill and an installed CLI are not consent. A dispatch authorizes no commit, push, public
   post, deletion or permission change.
2. **Privacy.** A packet holds this repo's own code and docs only. No secret, key or customer data, no
   path with a user name in it, no person's name, no third-party or decompiled source, and nothing in
   the "never leaves the machine" slot. Each packet says "read only files in this checkout" (for Kimi,
   "in this folder") and names the folders of code we do not own as "do not open". A claim about code
   the models may not see comes back UNVERIFIED, and Claude settles it.
3. **Evidence or UNVERIFIED.** Every packet demands file, line and quoted line for each behaviour
   claim. An answer is a hypothesis until Claude reads the line.
4. **Budget.** One run per model per phase, never a loop. A weak or failed answer is not retried and does
   not go to another model, because each model below has its own kind of work: Claude does it. Report
   each one, and report an unavailable model or an auth failure; never swap a model in silence.
5. **Work location.** A sibling worktree `lv-<job>` on its own branch, never the main checkout;
   `<checkout>` below is its folder. Packets and reports go in its gitignored `.tmp/outside-team/<job>/`.
   Kimi runs from a scratch folder that holds only a copied packet, never a checkout: it runs commands
   of its own.
6. **Research and simulate before code.** No build phase starts before the consequence ledger
   ([references/consequence-ledger.md](references/consequence-ledger.md)) is reviewed, a design that
   rests on numbers has run in a simulator (phase 6), and the user has been told the recommendation.
   A job with nothing to simulate says so on its review page, with the check that replaces the runs:
   a test, a run of the real program, or a check owed.

## Roles

| Model | Gets | Never gets |
|---|---|---|
| Gemini (strongest) | Design, the consequence ledger, the build plan, and the build itself as a unified diff in its reply (Claude applies it) | Write access (its dispatcher is read-only) |
| Kimi (second) | A blind cross-check of one narrow question from copied files; a blind review of Gemini's diff | A checkout; the builder's theory |
| Codex (third) | Census tables (every reader and writer of a state, with quotes), checked by script row by row | A design decision, code, or any output a script cannot check |
| Grok (not in the benchmark) | A second blind review of a whole diff, from copied files, next to Gemini's | A checkout; the builder's theory; another model's findings |

The order comes from a code review benchmark in another repo (the numbers are in
[outside-models.md](../../../docs/outside-models.md)). It measured review, not building. Build quality
is unmeasured, so every applied diff gets the full test run and a blind review. Read every line Kimi,
Codex and Grok produce before it is used. The same page has the result of the first real job here.

## Phases

1. **Frame.** Make the worktree. Write the goal as a testable outcome and list the levers
   (each thing a change could move). Collect the scenarios and the outcome each must have, with their
   source (the user's words, a filed log, a bug report); mark each one you wrote yourself as an
   assumption. Done when the goal, the levers and the scenarios are written.
2. **Packets.** One per model in `<checkout>/.tmp/outside-team/<job>/<model>.prompt.md`. Each states: the
   problem as reported (no builder theory for a blind cross-check), the goal, the owed deliverables with
   their exact shape, pointers (relative paths), "read only files in this checkout, write nothing", and
   "quote file and line for each behaviour claim". A design packet also holds the whole of
   [consequence-ledger.md](references/consequence-ledger.md), the table and the checklist. In this repo
   each packet also says:
   - Read `docs/ai-includes/agent-brief.md` first (copy it into Kimi's folder). It holds the evidence
     rules and the files nobody edits. For a game mechanic, the packet names the `kb/` page.
   - The code is Lua 5.1 in Mudlet. The names in `MUDLET_API` (`tools/check_orphans.py`) exist.
     `src_new/` is the source; `muddler_project/` is generated.
   - A timing, a duration or a damage figure says whose it is: BASE, ANOTHER PLAYER or OURS.

   Done when each packet passes rules 2 and 3.
3. **Dispatch.** All in the background, one message, with a long shell timeout (two hours). Run these in
   Git Bash from the root of the checkout: a session here starts in the parent folder, which has no
   `tools/`. Only the models this job needs:
   - Gemini: `python -B tools/gemini_review.py --cwd <checkout> --prompt-file .tmp/outside-team/<job>/gemini.prompt.md --out <checkout>/.tmp/outside-team/<job>/gemini.report.md`
   - Codex: `codex exec --disable plugins --disable apps --disable computer_use --disable browser_use -c mcp_servers.node_repl.enabled=false -m gpt-6-astra -c model_reasoning_effort="high" -s read-only --skip-git-repo-check -C <checkout> -o <absolute report path> "Read .tmp/outside-team/<job>/codex.prompt.md and do exactly what it says." < /dev/null`
   - Kimi: make a new empty folder outside every checkout, copy `kimi.prompt.md` into it as
     `PROMPT.md`, copy the files it needs with their relative paths, and run from there:
     `kimi -p "Read PROMPT.md and do exactly what it says. Write nothing to disk." -m kimi-code/k3.1-pro --output-format stream-json < /dev/null > <absolute stream path>`,
     then, from the checkout, `python -B tools/kimi_answer.py <absolute stream path> <absolute report path>`.
   - Grok: a new folder of copies as for Kimi, with `PROMPT.md` in it, and from there
     `~/.grok/bin/grok.exe -p "Read PROMPT.md and do exactly what it says. Write nothing to disk." -m grok-4.7 --effort high --tools "read_file,grep,list_dir" --no-subagents --no-memory --disable-web-search --output-format json < /dev/null > <absolute json path>`.
     The report is the field `text` of that JSON.

   Do not poll. Exit 0 from Codex or Kimi does not mean an answer: open the report. Until Gemini returns,
   write only under `.tmp/` or outside that checkout: the dispatcher compares `git status` before and
   after, so your own new file ends the run with exit 4.
   Done when each model has a report with an answer, or its failure is reported.
4. **Review.** For each report, list its load-bearing claims and check each against the code with
   Grep or Read: CONFIRMED, WRONG (with the line that disproves it) or UNVERIFIED. For a census, a small
   script checks every row (the file exists, the quoted text is on that line). Then read the rows you
   will use. One WRONG row among those means that you read them all. Where two models disagree, read the
   code yourself; do not side with the more confident one. Done when every claim you will use has a verdict.
5. **Data.** Pull the real data the design rests on into a table by a script you can re-run, never by
   hand or by a model's reading. Name each source file. The logs already have parsers
   (`tools/kb_timing.py`, `kb_replay.py`, `kb_events.py`, `fightlog_import.py`): use their output before
   you write a new one. Done when every number the design uses has a source column, and a timing also
   says BASE, ANOTHER PLAYER or OURS (`kb/mechanics/balance-and-queueing.md`, "Our speed factors").
6. **Simulate.** Before any build of a design that rests on numbers, model the mechanic in a quick
   script and run it. The rules are in [references/simulation.md](references/simulation.md): a
   fidelity check against the real code, the scenarios of phase 1, sweeps of every weight, and real
   plus fake data. Gemini writes the simulator as a diff. Claude ports any formula that comes from
   code the models may not see. A fresh Claude subagent that has not seen the builder's reasoning checks
   the port. Claude runs it. Done when every scenario passes, or the user has been told of each FAIL and
   its cause before the build.
7. **Re-form and synthesize.** Change the recommendation to fit what the runs showed, not the
   reverse. Write the consequence ledger, the run results and the recommendation as one review page in
   `docs/reviews/`, and record each choice. Tell the user what you recommend, the number behind it and
   the undo. Then, for combat logic in our own code, the maintainer's rule is to decide from the
   evidence, build and report (2026-12-02). Wait for the user's word when the job was analysis only, when
   the change sends something new to the live game by hand or through the MCP tool, or when it touches a
   file that `CLAUDE.md` says never to edit.
8. **Build** (only on a recommendation the evidence supports, in work the user asked to be built). The
   claim rule in the table is met first. Brief Gemini with the plan, the tests to write first, the
   paths it may change, the architecture rules that apply and the proving command. It returns two
   unified diffs: the tests against HEAD, then the code on top of the tests.
   - Apply each with `git apply --check`, then `git apply` (add `--recount` when only the hunk counts
     are wrong). Apply the tests first and see them fail for the stated reason. Then apply the code.
   - Open each changed file whole, not only the patch.
   - Check every call into code the model did not see. It can call a member that is private,
     `local` to another file or does not exist.
   - Check that each new trigger, alias or script runs: its ancestor folders are active, and no other
     trigger has the same pattern. `tools/check_orphans.py` finds a missing callee, and
     `tools/check_wrap.py` finds a pattern that is longer than one wrapped row.
   - Run the full tests yourself. Give Kimi the diff, the changed files in full and the callers it needs
     in a new folder, with no builder theory, for a blind review. Then run the repo's review gate before
     any commit. An empty Kimi list does not prove the diff clean.

   Git stays with Claude, on the user's word and by the release order in `CLAUDE.md`.
9. **Record and clean up.** Delete the copied folders and the streams, and stop what still runs
   (`CLAUDE.md`, Rule C). Report which model did what, what was wrong, and what you used. Put each fact the job
   found in its one home (`CLAUDE.md`, "Documentation-First Knowledge Base"). A model that was wrong in
   a way a packet could prevent: add the line to this skill or its reference.
