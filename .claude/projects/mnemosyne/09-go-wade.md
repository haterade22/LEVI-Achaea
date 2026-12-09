# `gowade`: from anywhere into the tower (v4.7.556)

File: `mnemosyne/019_Go_Wade.lua`. Alias: `mnemosyne/003_Go_Wade.lua`. Tests: `src_new/tests/test_go_wade.lua`.
The game facts behind it: `kb/mechanics/mnemosyne-entry.md`.

| Command | What it does |
|---|---|
| `gowade` (or `go wade`) | Starts. After a stop, start it again: each step reads what is already true |
| `gowade go` | Continues after the run stopped to ask |
| `gowade stop` | Ends the run, stops the mapper, turns curing on |
| `gowade status` | The step, an active aggression wait (first refusal epoch, elapsed seconds, tries including the refused send), the coin's hour and its 24 h cooldown, and the two 2 h holds below (v4.7.604) |

## The steps

| Stage | Done when |
|---|---|
| `check` | `LOOK ME` was read: which of jera, algiz, berkana we have. Astronomy is `ataxia.defences.astronomy`. After a refusal of the orrery in the last 2 h, astronomy is skipped |
| `buff` | Nothing is missing and the GMCP class is the one we started with. The class we are in does its own work first, so a Runewarden or Alchemist saves a switch |
| `defup` | `systemDefup(profile)` ran, if the profile is empty (a switch empties it) |
| `coin`, `tavern`, `flip` | The coin was flipped, or it is on its 24 h cooldown, or the game said "too soon" in the last 2 h |
| `portal`, `touch`, `wings`, `west` | Rooms 21722, 1226, 51188, 68155. `west` goes WEST from the clouds (the maintainer, 2026-12-02) |
| `wade` | The boon screen (trigger 004), or `GO!` (006) as a backstop |

A 0.5 s tick (`ataxiaGoWade_tick`) runs the stage function. A stage is finished by the game's STATE (class,
defence, room number). These facts come from a line: a sketched rune (trigger 119) or one that is on us already
(128), the orrery's refusal (127), the coin (120, 122, 129), and the wade (001 start,
118 broken off, 004 and 006 in).

## The maintainer's decisions (2026-12-02)

- The run wades at once at the statue.
- If no tavern takes the coin, the run stops and asks.
- The Brass Lantern Inn is the first tavern. The tavern that worked last goes before it.

Ours, with the same idea: a buff that does not land also stops and asks, but only after we are back in our
own class with the defences going up.

## The maintainer's decisions (2026-12-04)

- "Your city is not focusing upon an astronomical body." means that no empower is possible: skip it and move on. So
  it is no failure, and the run does not stop to ask (trigger 127, `ataxiaGoWade_onNoFocus`).
- "Fate will not be tempted twice so soon, and a faceless coin lies inert in your palm." means that the coin is on its
  cooldown: the run goes on to the portal.

Ours, with the same idea: a refusal that names its cause is no failure. A rune that is on us already ("There is no need
to duplicate runes.", trigger 128) counts as on. The two refusals that do not end by themselves are remembered for 2 h,
because a switch to Alchemist and back, or a walk to a tavern, would only hear them again: no run switches to
Alchemist only for astronomy (`G.NO_FOCUS_HOLD`, also after an empower by hand), and no run walks to a tavern
(`G.COIN_RECHECK`, only when our clock said the coin was ready). Trigger 129 starts the coin's hold, also for a flip
by hand, and a flip ends it. GMCP's `Char.Defences.Add` of astronomy ends the orrery's hold (`ataxiaGoWade_onDefAdd`),
and a run that starts as Alchemist always tries, because it needs no switch.

Known limit (review of v4.7.604, LOW, not fixed): the rune line names no rune. A sketch that the player types during
the run's Runewarden step can mark the run's own rune as on. Only the player can cause it; the next LOOK ME shows
the truth.

## Aggression blocks a switch (2026-12-09)

The maintainer pasted: "You have been aggressive too recently to switch class." The line is **CONFIRMED (live)**;
the aggression duration is **UNKNOWN** (`kb/mechanics/mnemosyne-entry.md`). Trigger 131 matches that exact whole
line (type 3) and calls `ataxiaGoWade_onAggressive`. Outside a pending class switch it returns `false, reason` and
records the reason through `ataxiaWhy` when loaded, without a normal gowade echo.

During a switch, the first refusal starts an aggression wait. The same switch keeps trying every
`G.SWITCH_RETRY = 8` s when balance and equilibrium are up. This wait does not count against the normal
`G.SWITCH_LIMIT = 100` s. `G.AGGRESSIVE_WAIT = 300` s is OUR choice, not a game timer. Repeated refusals do not
restart it. At the limit, `gowade` stops with the refusal as its reason, whether switching to a buff class or back
to the starting class. A buff arriving during the wait does not replace the pending switch. `gowade stop` ends it.

The notice prints once per wait through `leviEcho`, with the existing untagged prefix:
`gowade: aggressive too recently to switch class -- trying again every 8 s (up to 5 min). gowade stop ends it.`
The run keeps the first refusal time and the time a tick observes the requested GMCP class. It echoes
`switched after <measured seconds> s of aggression wait` once on success. This measures our observed wait,
not the game's full aggression duration. The measured number is neither saved nor sent anywhere else.
`gowade status` shows the first refusal epoch, elapsed seconds and switch tries since that refusal.

All wait state is `ataxiaTemp.goWade.aggressiveWait`; stopping discards it. A later refusal gets a fresh wait.
Existing combat clocks include `bashStats.lastDamageAt` (`basher/003_Bash_Stats_Functions.lua`,
`bashStats_recordDamage`) and `tekura.state.lastAttackTime` (`tekura/001_Tekura_Offense.lua`). Neither starts
this wait or predicts when a switch can work. Only the game's refusal starts it.

Regression tests: `src_new/tests/test_go_wade.lua`, "gowade, aggression blocks a class switch".
Break-back: apply `G.SWITCH_LIMIT` during an active aggression wait. The test that keeps the same switch alive
past that limit must fail. The tests also cover retries, one notice, measured success, both timeout destinations,
manual stop and restart, ignored lines, exact matching, and a recent attack without a refusal.

Validation, 2026-12-09: the tests were written before the handler. The required command
`python tools/run_lua_tests.py src_new/tests/test_go_wade.lua` is **NOT RUN** because `lupa` is missing.
Separately, Python `ctypes` loaded Mudlet's installed `lua51.dll` and ran the repository's `test_runner.lua`
on this test file: **61 passed, 0 failed**. A later replay with the original `HEAD` script loaded in memory
gave **8 failures**, including `Expected buff but got held` in the test that waits past the normal switch limit.
The break-back above, also in memory, gave **5 failures**, including that same assertion.
The source files were not replaced for these comparisons. The execution transcript is `.tmp/bp/codexfix_gw.log`.
`git diff --check`, `python tools/check_wrap.py`, and `python tools/check_style_guide.py` passed.
Live operation and the game's aggression duration remain **UNVERIFIED**; no live run was performed here.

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
- `<profile>/levi_gowade.lua` holds `noFocusAt` (the orrery's last refusal), `coin` (`flippedAt`, `result`, `room`, the raw
  `reply`, `coolSeenAt` (the game's "too soon" to a coin that our clock called ready), and `endsAt` when DEF set the
  clock) and `profiles`, the last
  defence profile of each class. A Monk or a Runewarden has more than one profile, so it needs that memory; with
  none, the run asks.

## The coin's answer

Three triggers read the coin, with or without a run. So a flip by hand also counts, and the next `gowade` then walks
to no tavern.

| Trigger | Row | What it does |
|---|---|---|
| 120 | the flip line | Stamps `flippedAt`, joins the rows up to the full stop, reads the side, highlights, echoes "COIN HEADS: +10% experience for 1 hour." and arms the two reminders |
| 121 | "A sense of destiny settles upon you" | Highlights only |
| 122 | the coin's row in `DEF` | Sets the clock of the hour when ours is more than 2 min off, names a side that we could not read, and turns two different rows into "both". Silent when it agrees |

The side comes from a name: Crown of Yggdrasil is experience, Root of the Underworld is critical hits, "edge" is both.
Only heads is captured. If the words name no side, the script sends `DEF` and trigger 122 decides. A reply WITHOUT the
flip line is the refusal (the next tavern), the cooldown line (go on to the portal), or anything else (stop and ask).
The cooldown line is captured (2026-12-04): "Fate will not be tempted twice so soon, and a faceless coin lies inert in
your palm." The older guess at it (words such as "again") is gone: it also read a bystander's say. The line names no time
left. **The tails line and the edge line are UNCAPTURED.** The
`reply` field keeps the flip line.

## The clouds

GMCP names the room "On the clouds (indoors)". The first live run (v4.7.560) compared that with "on the clouds", stopped
one step before the statue, and the test did not see it: its game model used a room name that nobody had captured.
`onClouds()` now takes room 51188, or a name that begins with "On the clouds". `gowade` typed ON the clouds goes on
only in room 51188, because the clouds over Sapience (3885) have the same name.

## Seen live (2026-12-02, v4.7.560)

LOOK ME, the switch to Alchemist and back, astronomy, the defup, the walk, the flip in the bar of the Brass Lantern Inn
(30417), the portal and duanathar all worked. The walk from 11108 to the bar took 49.1 s, because defence casts held it
("You are recovering equilibrium and cannot move yet."). That is before the flip, so it costs none of the coin's hour.
The walk from the bar to the portal took 24.5 s. The `west` and `wade` steps have not run live yet.
