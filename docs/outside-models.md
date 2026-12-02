# Outside models: Gemini, Kimi, Codex

How to run each model from a Claude Code session, what went wrong before, and the limits that stay.
The skill that uses them for a whole job is `.claude/skills/outside-team/SKILL.md`.

## How to run each one

Checked on Windows 11 on 2026-12-02 with agy 1.5.22, Kimi 2.8.1 and codex-cli 0.153.4. Model names
change: list them with the command in the last column before you trust this table.

**On the maintainer's machine all three are installed (seen 2026-12-02, with commands that cost nothing).**
`agy models` lists `gemini-4-neon-high`. `codex login status` says "Logged in using ChatGPT", and the model
list that Codex keeps on disk holds `gpt-6-astra`. `kimi provider list` shows an OAuth provider, and its
config holds `kimi-code/k3.1-pro`. **No paid run has been made in this repository yet:** the traps and the run
times below come from the repository this page was copied from.

Run the commands in Git Bash from the root of the checkout. The two scripts use the standard library only, so
any Python 3 runs them (`tools/ci_local.py` and the Lua suite still need `/c/Python314/python`).

| Model | Command | Read-only? | Check |
|---|---|---|---|
| Gemini 4 Neon (Antigravity CLI, `agy`) | `python tools/gemini_review.py --prompt-file <file> --out <file> [--cwd <checkout>]` | Yes: `tools/agy_readonly.settings.json` denies every write, URL and MCP call | `agy models` |
| Kimi k3.1-pro | `kimi -p "<one line>" -m kimi-code/k3.1-pro --output-format stream-json` | Not proven: run it from a scratch folder that holds only a copied packet, never a checkout | `kimi --version` |
| Codex gpt-6-astra | `codex exec -m gpt-6-astra -c model_reasoning_effort="high" -s read-only --skip-git-repo-check -C <checkout> -o <file> "<one line>"` | Yes: `-s read-only` | `codex --version` |

The prompt is one line that names a packet file. The packet holds the real instructions.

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
- The allow rule checks only how a command starts. The deny rule is what stops the rest of the line, so a
  program that can write belongs in it. `gh`, `sed -i`, `find -delete`, `find -exec` and `--output` were added
  at the install here (2026-12-02); the pattern was tested, a live run with it was not.

| Exit code | Meaning |
|---|---|
| 0 | Every run gave an answer |
| 2 | `agy` is missing. Report it; do not install it on your own |
| 3 | No usable answer. Read the `INVALID:` line at the top of the report |
| 4 | `git status` changed during the run. Either the model wrote a file or you did. Read `git status` before anything else |

A run takes minutes: 3 to 10 in the review benchmark, 13 and 17 for a design and a build.

## Kimi

It runs commands of its own (it ran Python on one job), so the folder it runs in is the whole of its
protection. The stream holds tool calls too; the answer is the last event whose role is `assistant`.
`python tools/kimi_answer.py <stream> <report>` extracts it and exits 3 when there is none.

## Codex

Pass the model and the reasoning effort on every call, or it takes both from the user's own config. A
higher level than `high` scored no better in the benchmark. A census took 24 minutes. Give `-o` an
absolute path.

`-s read-only` is the sandbox of the shell commands. It does not cover the plugins and MCP servers in the
user's own Codex config, and on the maintainer's machine that config holds browser and computer-use plugins
(seen 2026-12-02). `codex exec --ignore-user-config` leaves that config out and keeps the sign-in, by its
help text. Not tested here: try it on the first run, and add it to the command in both files if it works.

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
