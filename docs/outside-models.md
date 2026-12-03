# Outside models: Gemini, Kimi, Codex, Grok

How to run each model from a Claude Code session, what went wrong before, and the limits that stay.
The skill that uses them for a whole job is `.claude/skills/outside-team/SKILL.md`.

## How to run each one

Checked on Windows 11 on 2026-12-02 with agy 1.5.22, Kimi 2.8.1, codex-cli 0.153.4 and Grok 1.0.98. Model
names change. `agy models` lists the Gemini names and `grok models` the Grok names; for Kimi and Codex, a run
with a wrong name reports it.

**On the maintainer's machine all four are installed (seen 2026-12-02, with commands that cost nothing).**
`agy models` lists `gemini-4-neon-high`. `codex login status` says "Logged in using ChatGPT", and the model
list that Codex keeps on disk holds `gpt-6-astra`. `kimi provider list` shows an OAuth provider, and its
config holds `kimi-code/k3.1-pro`. `grok models` says "logged in" and lists `grok-4.7`.

**First runs in this repository (2026-12-02), one small question about `ataxia_eqFactor` for each model, each
answer checked against the code:**

| Model | Time | Result |
|---|---|---|
| Gemini | 177 s, 61,820 tokens | Exit 0, no denied action. The three call sites, the formula and the conclusion are correct, and it named what it did not check |
| Kimi | 64 s | 5 of 5 values and 47 of 47 quoted lines correct. It opened only the two files in its folder |
| Codex with `--ignore-user-config` | 14 s | **Exit 0 and no answer** (see "Codex") |
| Codex with the command below | 61 s, 19,477 tokens | A census of 25 of 25 lines, no wrong quote (checked by a script against `git grep`) |

This proves that the commands run and that each model can quote. It does not measure a design or a build. The
other traps and run times on this page come from the repository this page was copied from.

**First real job here (2026-12-02): a blind review of the change that became v4.7.563, about 85 files.** Each
model had the changed files and the raw logs, no theory of the builder and no word from another model. Two Claude
reviewers had read the same change before, and their findings were already corrected in the working tree but not
in the packets. So "already corrected" below means that a model found alone what a Claude reviewer had found.

| Model | Job | Time and size | Result, after each claim was read at its line |
|---|---|---|---|
| Gemini (`high`) | Everything | 16 minutes, 680,770 tokens | 9 findings, and one side note that was true too. 4 already corrected, 4 new and true, 1 half accepted |
| Grok 4.7 (`high`) | Everything, from a copied folder | 30 minutes, 53 turns, 4.19 USD | The most serious findings of Gemini and Kimi again, 3 new and true, 2 not accepted. It opened a part of the files, and it said which part |
| Kimi k3.1-pro | The Serpent offence and the affliction tracker, from a copied folder | 17 minutes | 5 findings. 2 new and true (a raw log proved one of them), 2 already corrected, 1 gap in a test |
| Codex `gpt-6-astra` (`high`) | A census of 11 names | 14 minutes, 115,045 tokens | 422 rows, all 422 equal to the file and line (checked by a script). Its one remark was the most serious fault of the whole review: a truth test on a value that had become a count, and 0 is true in Lua |

What this job shows, and it is one job:

- Each model found something true that the others and the two Claude reviewers did not find. The new findings
  hardly overlapped, so four blind reviews gave more than one review four times.
- None of them saw the largest fault: the order of the Serpent's round was wrong, because a DSTAB waits for
  equilibrium. That fact was in a raw log, and only a search for a counterexample in the logs found it. A review
  of code does not replace a check of the premise against captured behaviour.
- A census is a review too. Ask for the table, and leave one line for "what looks wrong".

Run the commands in Git Bash from the root of the checkout. The two scripts use the standard library only, so
any Python 3 runs them (`tools/ci_local.py` and the Lua suite still need `/c/Python314/python`).

| Model | Command | Read-only? |
|---|---|---|
| Gemini 4 Neon (Antigravity CLI, `agy`) | `python -B tools/gemini_review.py --cwd <checkout> --prompt-file <path relative to the checkout> --out <absolute file> [--model <name>]`; the default model is `gemini-4-neon-high` | By filter: `tools/agy_readonly.settings.json` denies the file, URL and MCP tools and the write commands it knows. The dispatcher then compares `git status` |
| Kimi k3.1-pro | `kimi -p "<one line>" -m kimi-code/k3.1-pro --output-format stream-json` | Not proven: run it from a scratch folder that holds only a copied packet, never a checkout |
| Codex gpt-6-astra | `codex exec --disable plugins --disable apps --disable computer_use --disable browser_use -c mcp_servers.node_repl.enabled=false -m gpt-6-astra -c model_reasoning_effort="high" -s read-only --skip-git-repo-check -C <checkout> -o <absolute file> "<one line>" < /dev/null` | The shell, yes: `-s read-only`. The other flags switch off what that does not cover: see "Codex" below |
| Grok 4.7 | `~/.grok/bin/grok.exe -p "<one line>" -m grok-4.7 --effort high --tools "read_file,grep,list_dir" --no-subagents --no-memory --disable-web-search --output-format json < /dev/null > <absolute file>` | By the list of tools: it gets no shell and no write tool. Its sandbox does not work on Windows, so run it from a copied folder too: see "Grok" below |

The prompt is one line that names a packet file, by a path relative to the folder the model runs in. An
absolute path can carry a user name. The packet holds the real instructions.

## Gemini: the dispatcher and the traps it closes

Never call `agy` by hand for a job.

- `agy` installs to `%LOCALAPPDATA%\agy\bin\agy.exe` and is not on PATH. The dispatcher finds it there.
  The older `gemini` CLI is the wrong client for Gemini 4.
- Headless mode denies every shell command, and one denial can end the run with an empty answer. The
  dispatcher passes read permissions for that session only; the user's saved settings do not change.
- `--mode plan` puts `/plan` in front of the prompt and changes the task. No mode is passed.
- `-p` takes the prompt as an argument only, so the prompt file must be inside `--cwd`, given as a
  relative path.
- `agy` exits 0 on an empty answer. The dispatcher reads the result and exits 3.
- The read permission covers every file on the machine, not only the checkout. The packet must say
  "read only files in this checkout". Here that matters: the Mudlet profile holds a tracker token.
- The allow rule checks only how a command starts, so the deny rules must stop the rest of the line. They
  match the text of a command and are not a sandbox: a write that nobody thought of can pass. A write to an
  ignored file, or outside the repo, does not show in `git status` either. Keep secrets off the paths it can
  reach. This repository adds `gh` and `--output` to the rules it received (2026-12-02): a pattern test
  covers them, a live run does not.
- `--prompt-file` is read relative to `--cwd`, and `--out` relative to the folder you call from. Give
  `--out` an absolute path.

| Exit code | Meaning |
|---|---|
| 0 | Every run gave an answer |
| 1 | The prompt file is not inside `--cwd`, or its path is absolute |
| 2 | `agy` is missing, or an option is wrong. The message says which. Report a missing `agy`; do not install it on your own |
| 3 | No usable answer. Read the `INVALID:` line at the top of the report |
| 4 | `git status` changed during the run. Either the model wrote a file or you did. Read `git status` before anything else |

A run takes minutes: 3 to 10 in the review benchmark, 13 and 17 for a design and a build. The dispatcher
stops a run after one hour (`--timeout`, in seconds).

## Kimi

It runs commands of its own (it ran Python on one job), so the folder it runs in is the whole of its
protection. The stream holds tool calls too; the answer is the last event whose role is `assistant`.
`python -B tools/kimi_answer.py <stream> <report>`, run from the checkout, extracts it and exits 3 when there
is none. Copy files into its folder with their relative paths, so that the paths in the packet stay true.

## Codex

Pass the model and the reasoning effort on every call, or it takes both from the user's own config. A
higher level than `high` scored no better in the benchmark. A census took 24 minutes. Give `-o` an
absolute path.

`-s read-only` is the sandbox of the shell commands. It does not cover plugins and MCP servers, and on the
maintainer's machine Codex has browser and computer-use plugins and a `node_repl` server. The four `--disable`
flags and `-c mcp_servers.node_repl.enabled=false` switch them off for one run. To see what is still on, run
`codex <the same flags> mcp list`; it costs nothing. On a machine without `node_repl`, leave that flag out.

**Do not use `--ignore-user-config`.** The run with it ended with "blocked by policy" on the first file read,
exit 0 and no answer, and a plugin's MCP server still tried to connect. The probable cause is that the flag
also drops `[windows] sandbox` from the config (not tested alone).

Codex reads stdin when it is open, so a background run gets `< /dev/null`.

## Grok

- **Run it from a folder that holds only copies, never from a checkout.** Its `--sandbox` has no effect on Windows
  (it says so when it starts), so the list in `--tools` is the only fence. Copy the files with their relative
  paths, as for Kimi. For thousands of files use `tar` through a pipe; one `cp` for each file took more than ten
  minutes.
- It reads the user's `~/.claude` skills and settings when it starts. The packet says "read only files in this
  folder", and `--no-memory` and `--no-subagents` keep the rest out.
- The answer is the field `text` of one JSON object. The output file stays empty until the run ends, so an empty
  file does not mean that it hangs. `total_cost_usd` and `num_turns` are in the same object.
- `--effort high` is the level of the run above. No other level was tried.

## What the models do not know here

- **Mudlet.** A model can call a valid Mudlet function an error. The checked names are `MUDLET_API` in
  `tools/check_orphans.py`.
- **Lua 5.1.** Mudlet runs 5.1, so `goto`, `//` and the bit operators of later versions are errors. The
  `syntax` step of `tools/ci_local.py` refuses them.
- **Achaea.** Do not use what a model remembers about the game. The authority is `kb/`, and a game fact
  without a `kb/` line is UNVERIFIED.

`docs/ai-includes/agent-brief.md` holds these rules for an agent, and each packet names it. The two Codex
skills (`/codex-verify`, `/review-codex`) are older and go through the Codex plugin: one review of one change.

## What the trust order rests on

A code review benchmark in a C# repo, each model at its `high` level. It did not measure design or
building. Re-measure before you lean on it for another kind of work.

| | Gemini | Claude | Kimi | Codex |
|---|---|---|---|---|
| Planted defects, weighted recall out of 16 (9 or 10 runs each) | 16.0 | 14.2 | 12.0 | 11.3 |
| Real change, verified problems per run out of 6 (6 to 10 runs each) | 2.7 | 2.7 | 0 | 0.1 |

The prompt wording matters as much as the model. One sentence, "A wrong finding counts against you as
much as a missed defect", held Codex at 0.1 on the real change. Without it, Codex found 4 and 3 in two
runs. Do not punish findings in a review packet; check them afterwards.

## Limits that stay

- **Privacy.** Send this repo's own code and docs only. Never send secrets, customer data, a person's
  name, third-party or decompiled source, or anything the skill's table keeps on the machine.
- **An answer is a hypothesis.** Verify each claim against the code or a run before you act on it. An
  outside vote is not the user's approval.
- **A blind first pass for a review.** No suspect list and no builder theory in the packet: a reviewer
  that is handed a premise returns it confirmed.
- **Report what it changed.** Say which model you asked, what it said, and what you did with it.
- **No authority beyond advice.** A dispatch does not authorize a commit, a push, a public post, a
  deletion or a permission change.
