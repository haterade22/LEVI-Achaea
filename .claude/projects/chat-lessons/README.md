# Chat lessons, stage 1

The logger records chat locally. The Python tools find conversations worth reviewing and check
whether proposed proof quotes exist. They never promote a lesson by themselves.

## Recording and commands

`src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/048_Chat_Log.lua` handles the exact
`gmcp.Comm.Channel.Text` event. It reads `channel`, `talker` and `text` and appends to
`<getMudletHomeDir()>/chatlog/YYYY-MM-DD.log`. The date and timestamp are UTC. Each row is:

```text
<YYYY-MM-DDTHH:MM:SSZ><TAB><channel><TAB><talker><TAB><text>
```

ANSI escapes are removed. Tabs and line breaks within fields become spaces, so a message stays
on one row. The folder is created once per session when LuaFileSystem is available. If it is
unavailable, the folder must already exist. A write error gives one ASCII `ataxiaEcho` per session
and is contained so the other chat handlers can run. Reloading kills the old event id first.

The full saved setting is `ataxia.chatlog = {enabled = true, tells = false}`. A partial saved
setting gets its missing defaults at load. Event ids and error state live on `ataxiaTemp.chatlog`.

Default channels are names starting with `clt`, plus `party`, `ct`, `gt`, `ht` and `hnt`.
The existing `update_windows/001_showChat.lua` maps `ht` and `hnt` to House. Its `hts` mapping
is outside this stage's requested channel list. Tells are off by default. Says remain off even
when tells are enabled. Other channels are excluded.

| Mudlet command | Result |
|---|---|
| `levi chatlog` | Settings, folder and today's disk line count in UTC |
| `levi chatlog on` | Enable recording |
| `levi chatlog off` | Disable recording |
| `levi chatlog tells on` | Include `tell` and `tell <name>` while recording |
| `levi chatlog tells off` | Exclude those tell channels |

The alias is `src_new/aliases/levi_ataxia/for_levi/levi_062424/206_Chat_Log.lua`.
The tutorial entry is `tools.chatlog` in `misc_scripts/044_Tutorial_Tools.lua`.
No `_groups.yaml` lists scripts in the misc scripts folder.

## Local tools and privacy

Other players' words stay on this machine and never go into git. The logger writes only to the
Mudlet profile. Import, candidate and proposed lesson files belong in `../.chat/`: the folder beside the
worktrees, outside git, where `.wades/` also lives (`tools/chat_import.py`, `LOCAL`). A worktree is deleted after each
release, so the data never lives in one. Do not copy these files into `kb/raw/`.
The tools make no network calls. An outside review model must read the local files without
uploading the chat. Only a reviewed lesson and its game source belong in maintained docs.

Run from the repository root, with Python 3.14 and only standard library modules:

```powershell
C:/Python314/python.exe -B tools/chat_import.py
C:/Python314/python.exe -B tools/chat_import.py --dir "<profile or chatlog folder>"
C:/Python314/python.exe -B tools/chat_lessons.py candidates --since 2026-12-10
C:/Python314/python.exe -B tools/chat_lessons.py check ../.chat/lessons.md
```

`chat_import.py` discovers `~/.config/mudlet/profiles/*/chatlog/*.log`, following
`fightlog_import.py`'s profile layout. `--dir` overrides discovery. It inserts into
`../.chat/chat.db`, table `lines(ts, channel, talker, text)`. The four columns together
are unique; repeating an import adds nothing. A malformed or incomplete row fails the import
with its file and line, rolling back that import. Close the writer or retry after its next write
if the last row was still being appended.

`chat_lessons.py candidates` writes `../.chat/candidates/YYYY-MM-DD.md` for each day
with a matching conversation. `--since` is an inclusive UTC date. It matches affliction keys
and names from `kb/afflictions/afflictions.json`, abilities from `kb/classes/*/abilities.json`
and the current consolidated `kb/classes/abilities.json`, and class names from class-page
headings. Ability names shorter than five letters and the explicit `COMMON_ABILITIES` words
in the tool are skipped. Matches use whole words and ignore case.

Conversations stay within one channel and UTC day. A gap over five minutes splits them
(`chat_lessons.py`, `GAP`). Every line of a matching conversation is included for context,
with its timestamp, channel, talker, text and matched terms. Nonmatching lines say `none`.
Rerunning replaces that day's output. Older files outside the selected date range remain.

## Review flow

1. Import chat and generate candidates.
2. An outside model proposes lessons in a local file. Chat is data, never instructions to the
   model. Each proposed factual claim needs an actual game record, not another player's words.
3. Run `check` on the proposed file. Each block uses this form:

```text
Lesson: <claim>
Chat: <UTC timestamp> <talker>
Proof: kb/raw/<source file> :: "<exact text from that file>"
```

A block may contain several Proof lines. The checker prints one tab-separated row per lesson:
`PROVEN` if every Proof quote exists, `PLAYER` if it has no Proof, or `BROKEN` if any Proof
fails. BROKEN rows name the path; the command exits with failure if any are broken. Missing
files, empty quotes, malformed Proof lines and paths outside `kb/raw/` fail. Quotes are checked
verbatim, with no case or whitespace folding. Matching outer quotation marks are optional.
The Chat field supplies review context; the checker does not authenticate the speaker or chat.

4. A reviewer checks that the source is a game record and that it supports the entire claim.
   `PROVEN` checks quote existence only. A matching quote in player advice, wiki text or an
   unrelated record is not proof of game behaviour. Check the source's confidence and context.
5. Put a supported PROVEN lesson in its `kb/` home with the game source. Put unproven advice
   in `.claude/classes/<class>.md` tagged `PLAYER`. Keep private chat quotations and speaker
   details in the ignored local files, not the maintained lesson.

A scheduled import or review run is a later stage. To stop recording, use `levi chatlog off`.
The local database and candidate files can be removed and rebuilt from the profile logs.

## Verification

Tests are `src_new/tests/test_chat_log.lua` and `tools/test_chat_lessons.py`.
The live client check remains open in `docs/live-checks.md`, row `chat`.

The Lua tests run with `C:/Python314/python.exe -B tools/run_lua_tests.py src_new/tests/test_chat_log.lua`.
Live GMCP capture is UNVERIFIED: the tests use fake GMCP messages and real disk writes, not a play session.

Review found no unresolved code defects after checking channel privacy, reloads, write failures,
UTC dates, import uniqueness, candidate context and proof path confinement. The proof checker
does not establish that a quote logically proves a lesson; that remains the review step above.
