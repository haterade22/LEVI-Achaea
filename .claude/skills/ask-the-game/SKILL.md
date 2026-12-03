---
name: ask-the-game
description: Get a fact from the live game through Mudlet (HELP, ARTSEARCH, PROBE, AB, GMCP and so on) instead of a guess or a question to the user. Use it when a task needs game information that kb/ does not have and Mudlet is open.
argument-hint: "[what you need to know]"
---

# Ask the game

The maintainer's standing rule for all sessions (2026-12-03): "if you need information from in game and mudlet is
open, try and do the commands and get what you need."

## 1. Look in `kb/` first

`git grep -i "<words>" -- kb .claude docs`. The game is for what is not there, or for what is in doubt.

## 2. See if you can ask

Load the Mudlet `lua` tool (ToolSearch `select:mcp__mudlet__lua`). No tool, or "Cannot reach Mudlet": ask the maintainer
to open it, or say that the fact is open. Then see that nothing is in the room:

```lua
print(ataxiaVersion, gmcp.Room.Info.name, next(ataxia.denizensHere or {}) and "BUSY" or "free", gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp)
```

Send nothing while it says BUSY, in a PvP fight, or while the explorer moves. A long answer also pushes the game's text off the screen.

## 3. Send only commands that ASK

| Question | Command |
|---|---|
| What is this artefact, what does it do, its price | `ARTSEARCH <name>` (the exact entry) |
| Any subject | `HELP <words>`. No such file: the game lists the files that name it. Read the best FILE in full: `HELP <file>` |
| This item | `PROBE <id>`, `ARTEFACT <id> VALUE` |
| What we own, and the original name of a renamed item | `ARTEFACT LIST`, `ARTEFACT POWER LIST OWNED` |
| An ability | `AB <skill> <ability>`, `ABADMIN SHOW <n>` |
| An affliction, a cure | `AFFLICTION SHOW <name>`, `WHATCURES <name>` |
| A talisman | `TALISMAN INFO <keyword>` |
| Items as data | `sendGMCP("Char.Items.Inv")`, `sendGMCP("Char.Items.Contents <id>")`, each with `send("\n", false)` after it. A closed container does not answer |

**Not covered by the rule; the maintainer says yes in that turn:** a command that uses, gives, drops, trades, buys, opens, moves,
attacks, takes balance or equilibrium, changes a setting or a curingset, or talks to a person. `ARTEFACT <id> TRADEIN`
is one of them, also without `CONFIRM`. A subagent sends nothing; it reports the question to its parent.

## 4. Send, page, read

The tool returns at once, and the answer comes later: send in one call, read the buffer in the next. Only `send(text, false)`,
never `expandAlias`. This sends each command, pages MORE, and stops when something comes into the room:

```lua
askQ = { "HELP ARTEFACTSDEFENSIVE", "ARTSEARCH LYRE" }
askFrom, askDone = getLineCount(), false
askNext = function()
  if next(ataxia.denizensHere or {}) then askDone = "stopped: denizens" killTrigger(askTrig) return end
  local c = table.remove(askQ, 1)
  if not c then askDone = true killTrigger(askTrig) return end
  echo("\n##" .. c .. "\n") send(c, false) askT = tempTimer(2.5, askNext)
end
askTrig = tempRegexTrigger([[^\[Type MORE if you wish]], function()
  if askT then killTimer(askT) end
  tempTimer(0.2, function() send("MORE", false) end)
  askT = tempTimer(2.5, askNext)
end)
askNext()
```

Then wait (about 3 s for each command and 0.5 s for each page), and read. A long answer goes to a file in your scratch folder:

```lua
print(askDone) print(table.concat(getLines(askFrom, getLineCount()), "\n"))
if askDone then askQ, askFrom, askDone, askNext, askTrig, askT = nil end
```

## 5. File it

- The answer, unedited, into `kb/raw/` (a help file: `kb/raw/help/<number>_<title>.txt`, without our prompts, the MORE lines and
  other players' chat) and a row in `kb/INDEX.md`.
- The fact in its one home. If it disagrees with code or a doc, correct that: on the first day of this rule, the HELP files showed 28
  artefact names in our item catalog that the game does not have.
