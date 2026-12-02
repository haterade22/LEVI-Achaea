# `gowade`: from anywhere into the tower (v4.7.556)

File: `mnemosyne/019_Go_Wade.lua`. Alias: `mnemosyne/003_Go_Wade.lua`. Tests: `src_new/tests/test_go_wade.lua`.
The game facts behind it: `kb/mechanics/mnemosyne-entry.md`.

| Command | What it does |
|---|---|
| `gowade` (or `go wade`) | Starts. After a stop, start it again: each step reads what is already true |
| `gowade go` | Continues after the run stopped to ask |
| `gowade stop` | Ends the run, stops the mapper, turns curing on |
| `gowade status` | The step, the coin's hour and its 24 h cooldown |

## The steps

| Stage | Done when |
|---|---|
| `check` | `LOOK ME` was read: which of jera, algiz, berkana we have. Astronomy is `ataxia.defences.astronomy` |
| `buff` | Nothing is missing and the GMCP class is the one we started with. The class we are in does its own work first, so a Runewarden or Alchemist saves a switch |
| `defup` | `systemDefup(profile)` ran, if the profile is empty (a switch empties it) |
| `coin`, `tavern`, `flip` | The coin was flipped, or it is on its 24 h cooldown |
| `portal`, `touch`, `wings`, `west` | Rooms 21722, 1226, "On the clouds", 68155 |
| `wade` | The boon screen (trigger 004), or `GO!` (006) as a backstop |

A 0.5 s tick (`ataxiaGoWade_tick`) runs the stage function. A stage is finished by the game's STATE (class,
defence, room number). Only three facts come from a line: a sketched rune (trigger 119), the coin's reply, and
the wade (001 start, 118 broken off, 004 and 006 in).

## The maintainer's decisions (2026-12-02)

- The run wades at once at the statue.
- If no tavern takes the coin, the run stops and asks.
- The Brass Lantern Inn is the first tavern. The tavern that worked last goes before it.

Ours, with the same idea: a buff that does not land also stops and asks, but only after we are back in our
own class with the defences going up.

## Why it waits before the wade

The wade is a 5 s channel, and an action of ours ends it. A Magi defup is a chain: the `simultaneity` line makes
trigger `general/012_Fortify` queue `fortify all` and `bind all`. So the run leaves curing ON until equilibrium
and balance are both up for 4 s without a gap (`G.QUIET`, at most 60 s), then sends `curing off`, then wades after
one more quiet second. If the wade breaks off, it tries again, three times in all.

**Curing always comes back.** `cleanup()` sends `curing on` when the run had paused, and every way out uses it: the
boon screen, `GO!`, a stop, a death, an error, three failed wades, or 20 s without a boon screen. A lost connection
between the pause and the boon screen is covered by the login: `levilogin` (`login/001_Login_Function.lua`) runs
`ataxiaToggle("on")`, which sends `curing on`.

## State

- `ataxiaTemp.goWade` is the run (session only). `ataxiaTemp.goWadeCoinTimers` are the two coin reminders.
- `<profile>/levi_gowade.lua` holds `coin` (`flippedAt`, `result`, `room`, the raw `reply`) and `profiles`, the last
  defence profile of each class. A Monk or a Runewarden has more than one profile, so it needs that memory; with
  none, the run asks.

## The coin's answer

Only the refusal is captured. `ataxiaGoWade_readFlip` compares the two DEF bonus rows before and after the flip. If
they are equal it reads the words (heads, tails, then words such as "again" or "already" for the cooldown). Any other
reply counts as a flip with an unknown side, and the hour starts. **After the first real flip, file the reply in
`kb/raw/talismans/` and replace the guess with the real line.**
