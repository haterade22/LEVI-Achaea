---
name: debate
description: "Use at a design choice between workable options, or when asked: Gemini, Kimi, Grok (and Codex) attack the current plan in rounds and offer better ones; Claude rules."
argument-hint: "[the question, or the folder of a debate already sent]"
---

# Debate

Copied from the TAOM repository's skill of the same name on 2026-12-08 (the maintainer asked for it: "send to Achaea PM
the /debate and /outside-team skills") and changed for LEVI. The form: every outside model attacks the current plan
and must offer a better one, and Claude hands out the improved version round after round. A whole job (census,
simulator, build by a model) is [`/outside-team`](../outside-team/SKILL.md), which sends its design question here.

## Hard rules

1. **Privacy and evidence** are rules 2 and 3 of [`/outside-team`](../outside-team/SKILL.md): this repo's own code,
   docs and `kb/` only; no person's name (the maintainer, a player, a logger: write "the maintainer", "a player"), no
   path with a user name in it, no profile file, no secret. A claim about the game that the packet cannot quote from
   `kb/` or a captured log comes back UNVERIFIED, and Claude settles it from `kb/`, a log, or the game itself
   (`/ask-the-game`).
2. **Two real plans.** The second one comes from a fresh agent that never saw yours. Two plans by one author share one
   blind spot, and then the models argue inside it.
3. **Versioned rounds.** Each round, every model gets the current version, attacks it and offers a better solution.
   Claude writes AGREE or DISAGREE with a reason for each point, and each AGREE goes into the next version (v1, v2,
   ...) at once; the next round gets that version. A deletion or a shrink that holds is preferred. A point that only
   fixes text the previous version added needs a proof: a counterexample, a quoted code or log line, or a run.
   One row a point in `rounds.md`: version, model and round, point, verdict, reason, change; end the change cell with
   one tag: `[B]` behaviour, `[G]` gate or proof, `[W]` wording, `[D]` duplicate or refusal. Under each round, one
   line a model: `Usage rN <model>: <runs> run, exit <e>, usable yes|no`. The trend tool checks the format: the header
   starts `| Version | Model |`, the version cell is `vN to vM`, the model is `Gemini|Kimi|Grok|Claude rN`, every
   change cell ends with its tag (`none [D]`), a `[G]` row needs AGREE, and a self tag (`[B self]`) waits for round 2. From round 2 a version may grow at most
   10 % a round. Every version holds a section `## Edge cases` with at least one line.
   After each round run the trend tool (it lives in the TAOM checkout and reads only the folder you give it):
   `python E:/repos/TAOM/tools/debate_trend.py <absolute path of .tmp/debate/<name>>` and act on its status word:
   FINAL (the last version is final; report it), ASK (send the PM session one question with the table and your
   recommendation), SPLIT, RERUN (run the round again), CONTINUE (dispatch), BAD (fix the named row and run it again).
   A model out of usage until a date not yet passed gets no dispatch (Codex: until 2026-12-10). Exit 1 or 3, or an
   empty answer: run it once more in that round. Exit 5: fix the packet and send it once more. Exit 4, or a failed
   retry: the model is out for this debate, and one fresh Claude subagent, told to read only the packet, takes its
   seat; a seat never counts as an outside model.
4. **No vote.** Four models with the same opinion are one hypothesis. A run, a quoted line or a measured number
   decides.
5. **No option list for the maintainer** (memory: decide and build). Decide, act, then tell him what, why, the number
   and the undo. A push, a release or a deletion follows the repo's normal rules (`CLAUDE.md`, "Build, Test and
   Release"). Push back where the data disagrees with his wish, with the number.

## Phases

1. **Frame.** Write the question as one sentence with a number in it, and what the maintainer has fixed. Claim the
   outcome (`C:/Python314/python.exe -B tools/claim.py take <claim> --as <you> --work "..."`, `CLAUDE.md` Rule A).
   Collect the facts in `<worktree>/.tmp/debate/<name>/facts.md`, each with file and line or the command that printed
   it (for a boon or a wade: the query on the wade database, `tools/wade_report.py`, `tools/wade_stats.py`). Done when
   a stranger could plan from that file alone.
2. **Two blind plans.** Save yours as `plan-1.md` (v0) first. Then spawn one fresh agent with `facts.md` and the fixed
   wishes, and no word about your idea; it writes `plan-2.md`. Each plan names its exact values, its cost, its undo
   and the number that would prove it wrong.
3. **Simulate both, and "change nothing".** For a design that rests on numbers, run the rows in a quick script
   ([simulation.md](../outside-team/references/simulation.md)): for a boon or advisor weight, replay the offer
   screens of the wade database through each version and count the picks that change. First run it on a case that
   was already measured and show that it comes out near. Say aloud what each column counts and check it in the script.
   Nothing to simulate: write which test, game run or quoted line replaces it.
4. **Packet.** For round r, copy [references/packet.md](references/packet.md) to
   `<worktree>/.tmp/debate/<name>/r<r>/prompt.md` (`.tmp` is git-ignored) and fill it. Its files go in
   `.tmp/debate/<name>/r<r>/attach.txt`, one repo path a line. Grep the packet and the attached files for names and
   user paths. Done when the grep is empty and each path exists.
5. **Dispatch** each available model in the background, in one message, each with a long timeout:
   - Gemini (LEVI's own dispatcher): `C:/Python314/python.exe -B tools/gemini_review.py --cwd <worktree> --prompt-file .tmp/debate/<name>/r<r>/prompt.md --out <absolute report path outside the repo>`.
     It reads the worktree read-only; name the files it must read in the prompt.
   - Kimi and Grok (TAOM's dispatchers; they copy only the attached files into a new folder, and the model has no
     tools): `python E:/repos/TAOM/tools/kimi_review.py --root <worktree> --prompt-file .tmp/debate/<name>/r<r>/prompt.md --attach-list .tmp/debate/<name>/r<r>/attach.txt --out <absolute report path> --timeout 3600`,
     and the same with `grok_review.py`. Kimi failed to start beside another run once: if it does not start, run it
     alone. Exit codes: 2 not installed or a wrong argument, 3 no usable answer, 4 it wrote in its run folder, 5 the
     packet was refused (a private path or name, or over the size limit: attach fewer files).
     A LEVI worktree is in the home folder, so Kimi and Grok refuse it as `--root` (exit 5, "root is in the home
     folder and is not the top of a checkout"): copy the packet to a folder outside home with the same relative
     paths (for example `<scratchpad on E:>/debate_<name>/.tmp/debate/<name>/...`) and give that folder as `--root`
     (boon debate, 2026-12-08).
   - Codex: [docs/outside-models.md](../../../docs/outside-models.md) (out of usage until 2026-12-10).
   Do other work and do not poll.
6. **Check.** List each claim that you will use and read its line: CONFIRMED, WRONG or UNVERIFIED. For Grok check
   every claim. A wrong claim drops the argument that rests on it, not the whole answer.
7. **Simulate their plans too,** in the same script, one row each, next to the current version. Then rule on each
   point (rule 3) and run the trend tool. CONTINUE starts the next round at phase 4.
8. **Decide.** The last version is the decision. Write the round log, what you refused and why, and the dead ends on
   the review page `docs/reviews/<job>-<date>.md`.
9. **Build** what you decided, by the normal rules (claim, tests first, the `deep-review` that `ci_local` names, a
   version and a `CHANGELOG.md` entry for shipped Lua). The model that wrote code never reviews it.

Final report: the question, the final version with its number and its round count, what each model gave (and was
wrong about), the undo, the checks still owed. Release the claim, and delete the run folders.
