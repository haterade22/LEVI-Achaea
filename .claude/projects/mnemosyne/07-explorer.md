# Auto-Explorer

`mnem explore` sweeps a Mnemosyne ripple hands-free: it walks the fixed 4×4 room grid, lets the autobasher clear the denizens in each room, and **pauses the instant the boon-selection screen appears** so you pick a boon and wade deeper. The pause keeps the basher fully on (`explore.on` stays `true`), and picking a boon + wading auto-resumes the sweep on the next wave (see [Boon-screen pause](#boon-screen-pause)). It writes no attack logic — it only navigates. One file: `008_Explorer.lua`, everything hanging off `ataxia.mnemosyne` (`local M`) and reusing the ripple map's graph API (`local MAP = ataxia.mnemosyne.map`).

## Division of labour

The explorer deliberately owns nothing about combat. Two existing systems do the fighting and the mapping; this module is only the glue that decides *when to step and where*.

| Concern | Owner | How |
|---------|-------|-----|
| **Combat** | the autobasher in **MANUAL** mode | Manual mode attacks whatever is in the room but never mapper-moves (its auto-move is Mudlet-mapper based and can't route the unmapped tower). No-flee/shield is already handled by `ataxiaBasher.inMnemosyne` — see the [basher no-flee doc](../basher/05-safety-systems.md#no-flee-areas) |
| **Mapping** | the ripple map (`005_Ripple_Map.lua`, `MAP`) | The 4×4 room graph, unexplored-exit detection and BFS pathfinding are all reused, not reimplemented — see [04-ripple-map.md](04-ripple-map.md) |
| **Navigation** | this module | One move per room-clear, toward the nearest unwalked exit; pause on the boon screen |

Depends on `001` (echo), `002` (run state) and `005` (`MAP`), and loads after them.

## Room-clear signal

"Room clear" is GMCP ground truth, not a text trigger: `M._roomHasDenizens()` scans `ataxia.denizensHere` and returns `true` if any entry is **not** one of your own pets/summons.

```
_roomHasDenizens():
  dz = ataxia.denizensHere
  for name in dz:
    if not isOwnDenizen(name): return true   -- a real kill target remains
  return false
```

`isOwnDenizen(name)` guards `ataxiaBasher_isOwnDenizen` in a `pcall` and treats an absent basher or any error as "not own" — so an unrecognised name safely counts as a real denizen and the sweep waits rather than walking off mid-fight.

## Movement command

Every step is ONE queue entry, by the server alias `lvmove` (v4.7.515, `M._queueMove`,
`008_Explorer.lua`, which calls `ataxia_queueChain` in `ataxia/003_Queueing_Related.lua`):

```lua
M._queueMove({ "stand", dir })
-- on the wire:  setalias lvmove stand/<dir>
--               queue addclear free lvmove
```

`queue addclear free` is the only routing that works in the unmapped tower. It **stands first** because you are frequently prone right after a fight. The game reads the alias body when the entry fires, so the stand AND the step wait on the server for what `free` waits for: balance, equilibrium, unbound, not paralysed, not stunned. Until v4.7.515 this was `send("queue addclear free stand;<dir>")`, and Mudlet splits `;`: only `stand` was queued and the step went out raw, into "You are recovering equilibrium and cannot move yet." when equilibrium was down (`kb/raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt` rows 124-125; the gag triggers delete the game's refusals and every `[System]` queue line). Every mover uses the same alias: the swarm's escapes (`S._queueMove`, 009), the chase, the lava escape, the wall leap, and the mount re-sends (`basher/013`). The Homebound and Seclusion prefixes ride inside it. The Senseless Flurry numb is `lvmove` = `stand/numb`, with the step as its own `queue add free <dir>` (v4.7.512's rule). The ripple map still sees the direction: the `setalias` line ends in it (`005_Ripple_Map.lua`, `sysDataSendRequest`). Trigger 800 gags the game's `Alias "lvmove" will now execute:` echo.

## State machine

The loop is event-driven, not polled. Handlers on `gmcp.Room` (arrival) and `targets updated` (a denizen killed / left / arrived) fire a **debounced** `_scheduleTick(delay)`, which waits `delay` and then runs the single decision function `_exploreTick`. The delay depends on the event: an **arrival** waits `TICK_DELAY` (0.5s) so the new room's `Char.Items` (denizens) can load before we decide — otherwise we could walk past a room whose mobs hadn't arrived; a **denizen change** (the "killed the last mob → move on" case) uses `FAST_TICK` (0.15s), because `denizensHere` is already current when `targets updated` fires, so there's nothing to wait for.

```
gmcp.Room (arrival) ── _scheduleTick(TICK_DELAY 0.5s) ──▶  _exploreTick()
targets updated (kill) ── _scheduleTick(FAST_TICK 0.15s) ──▶  _exploreTick()
```

```
_exploreTick():
  not explore.on            -> return
  not inMnem()              -> _exploreStop("left Mnemosyne")   -- leave-tower check runs BEFORE the pause gate
  explore.pausedAtBoon      -> return          -- paused at the boon screen; don't navigate
  explore.moving            -> return          -- one move per clear; await arrival
  _roomHasDenizens()        -> return          -- basher is clearing; wait
  dir = _nextExploreStep()
  if dir: _exploreMove(dir)
  else:   _exploreStop("grid fully swept")
```

The `explore.moving` flag is the **one-move-per-clear guard**: `_exploreMove` sets it, and it clears only on the `gmcp.Room` arrival (or the move timeout below), so a burst of `targets updated` events during a fight can't stack up steps.

### Move retry / timeout

A step that produces no arrival within `MOVE_TIMEOUT` is retried, then condemned. `_exploreMove` records `fromRoom`/`fromDir` and arms `M._explMoveT`:

```
after MOVE_TIMEOUT:
  if MAP.current is still fromRoom:            -- the move didn't take
    if tries < MOVE_RETRIES: re-send same exit  -- lag / transient prone
    else: mark exit failed[fromRoom][normDir(dir)] = true   -- stop retrying a wall
  moving = false; _exploreTick()
```

A condemned exit is recorded per-room in `explore.failed` (keyed by canonical `MAP.normDir`). Every way a move
can fail writes it: `Room.WrongDir` (`M.onWrongDir`), the wall line, the move timeout.

**A step that waits for equilibrium has not failed (2026-12-07).** The timeout first reads GMCP
(`gmcp.Char.Vitals.eq`; not the balance, which the basher keeps down in every fight). While it is down and we
are still in `fromRoom`, the step sits in the server's `free` queue: the timeout says once `WAIT -- the step
<dir> waits in the queue for our equilibrium; not re-sending it.`, re-arms itself, and neither re-sends nor
condemns, up to `MOVE_QUEUE_WAIT` (30 s, longer than the equilibrium watch's tries); then `M._endQueueWait`
says `equilibrium down N s while the step waited for equilibrium -- re-deciding (exit kept).` and the sweep
decides again, with no condemned exit. A denizen in the room ends the wait at once, in the timeout and in
`M._exploreTick` (while `moving` holds the tick returns early, so the swarm's `S.onTick` and hit and run would
never decide). The step may still sit in the server queue; an attack's `queue addclearfull` replaces it. In the
Margam wade (`kb/raw/live/2026-12-07_disrupted_eq_stuck_margam.txt`) the equilibrium stayed down three minutes
and the explorer printed `room clear -> moving w.` every 10 s (one re-send, then a condemned real exit and the
same pick again), with no word of why. The equilibrium itself is the job of the equilibrium watch
(`.claude/projects/curing/README.md`, "The equilibrium watch").

**A walk on the edge our own wall stands on is a leap (2026-12-07).** `M._exploreMove` reads
`swarm.wallRaised[here]` (the walled edge's long direction): when the step goes through it, the step is
`leap <dir>` (`mountjump` from the saddle, through `ataxiaBasher_mountVerb`) from the start, and the echo says
`(our wall stands there: leap w)`, and `ataxiaBasher_jumpSent` records it. With `mnem swarm leap off` it stays a walk;
with a leg out on foot ("Both of your legs must be free and unhindered to do that.", the raw file) it walks and
the echo says `a leg is out: no leap`. Before, every sweep step was a
walk and the wall was left to the `A wall blocks your way.` reflex (`M.onWallBlocked`).

**A condemned exit is never routed or sent again (v4.7.605).** Until v4.7.602 only the current room's own pick
read `explore.failed` (`usableUnexplored` -> `M._stepRefusal`). The backtrack (`M._backtrackStep`) and the
patrol (`M._nextPatrolStep`) took their first step from `MAP.path` / `MAP.pathKnown`, which did not read it, and
`MAP.pathKnown` infers a link from a neighbour's reported opposite exit, so the refused exit came back on every
call. Live, 2026-12-04, ripple 44: "room clear -> moving n." and "wall (n, server) -> condemned; rerouting."
again and again, in a burning room whose exits were northeast and south only. Now:

- `MAP.path(from, to, blocked)` and `MAP.pathKnown(from, to, blocked)` (005) skip each step for which
  `blocked(room, longDir)` is true, also a link that only the reverse inference made. The explorer passes
  `condemnedStep` (008). It reads only `ataxiaTemp.mnemWalls.noExit`, which `M.onWrongDir` writes: the
  server's own word that the exit does not exist. The other marks in `explore.failed` (the move timeout,
  the wall line, the ice-slip cap) can stand on a real exit (a queue wipe or lag times a walked edge out),
  so they keep their old reach: the room's own pick only. The deep review of v4.7.605 found that a timeout
  mark on a walked edge, read by the routes, cut a part of the grid off for the rest of the ripple. The map
  window (006) calls `MAP.path` without `blocked`.
- **The room's own exit list decides its doors (v4.7.606).** `MAP.pathKnown` infers a reverse link from a
  neighbour's exit only by a direction that the room's own list has (`mayLeave`, 005): the neighbour's
  report says where a door leads, and never makes a door. A room whose list we never read (a stub, or a
  room crossed blind, with an empty list and no "There are no obvious exits.") keeps the old inference.
  This is the root of the ripple 44 loop: the room's exits line read northeast and south, and its northern
  neighbour's south gave it a north on every call.
- `M._exploreMove` refuses a new pick of a direction that is condemned from the current room. It sends
  nothing, echoes "not moving <dir>: the server said there is no exit <dir> here; rerouting." and re-ticks.
  A retry of the move in flight is not a new pick.
- **The backstop (the maintainer: "It should've realized that after sending the message 3 to 5 times"):**
  `ataxiaTemp.mnemWalls.streak` counts each `Room.WrongDir` and each refused pick in the SAME ROOM, whatever the
  direction (v4.7.606; two condemned doors in turn used to never reach 3), with no arrival after a move between them. An arrival after a move, each ripple reset, each resume and `mnem
  explore` clear the count. A look with no move in flight does not: under dead reckoning a look can give the
  room a new number, where the refused direction is not condemned. The once-per-ripple failed-exit rescue
  clears `noExit` but keeps the count.
- **No manual move (v4.7.606; the maintainer, 2026-12-04: "All you have to do is LOOK or QL, identify the room
  exits, identify the room you already mapped and move to the room you haven't. There should be no manual
  movement really required").** v4.7.605 stopped the sweep at the third refusal ("move by hand"). Now
  `wallBreak` (008) runs at `WALL_STREAK_STOP` (3): it sends `ql`, so the exits line adds the doors the room
  lists (outside dementia `MAP.onExitsLine` only ADDS: a phantom door that gmcp pushes again stays, and only
  `noExit` keeps the step out from it), and re-ticks after `WALL_LOOK_SETTLE` (1 s). A third refusal within `WALL_REREAD_FOR` (60 s) of that
  look leaves through a real door of the room (`realExitOut`: a door into a room not entered first, else a
  door into a mapped one; the refused and the condemned doors never; lava never; a door a glance showed 2+
  greater elementals behind never (`M._greaterHeld`, v4.7.606: if only held doors are left the sweep waits
  `WALL_HELD_WAIT` 5 s with an echo, it does not stop); a door into a room that panicked us twice this
  ripple last (`M._panicHeld`, v4.7.619: `S._maybePanic` counts each panic out of a room in
  `ataxiaTemp.mnemPanicRooms`, which `M.onRippleReset` clears; from the second panic the sweep and the
  backtrack take every other door and target first, also a route through that room, and go back in
  only when nothing else is left, with the echo "only doors into a room that panicked us twice are
  left". The death of 2026-12-04, ripple 29: six walks into room 64329, five panic tumbles out, death
  on the sixth); the hazards of `M._stepRefusal` in the first pass
  only). That step runs the tick's gates first (`M._navRefusal`, `M._roomHasDenizens`): a refusal or a
  denizen schedules a tick and keeps the phase. The arrival ends the count AND the look time (`rereadAt`, v4.7.606:
  a `ql` in room A must not make room B skip its own look). The look is keyed on time, not on the room, because
  under dead reckoning a look gives the room a new number. Only a room that lists no other door stops the sweep:
  "the server refused <dir> and this room lists no other exit", or "... no exits were read for this room" when
  the list is empty and no "no obvious exits" line came (no data is not no exits, v4.7.260).
- **Dead reckoning is disarmed at each give-up (v4.7.606).** `MAP.drArm` is set when a sweep move is sent and
  the first room event after it is credited as the step. A refused move left it armed, so wallBreak's `ql`
  moved the map one cell into the wall. `disarmReckoning()` (008) runs in `onWrongDir`, the move timeout (the
  give-up and the numb-wait branch), the ice and the wall caps and the fall/gravehands cap. A retry re-arms
  through `_exploreMove`. `M._disarmMove` (the swarm taking over) does not: its move may still land.

Tests: `test_mnemosyne.lua`, the cases after "pathKnown routes over the exit graph". Each part, reverted,
fails one of them (the patrol's `blocked`, the arrival reset, a reset on a look, a route that reads
`explore.failed`, the `noExit` write; v4.7.606: `mayLeave`, the `ql`, the step out, the last stop).

**Rubble (v4.7.357).** "You begin to slowly clamber over the rubble that blocks your way." means the
move is happening, slowly -- and the Psion's Earthquake boon now piles rubble on our own exits. Trigger
`mnemosyne/104_Rubble_Clamber` calls `M.onClamber()`, which kills the pending timeout and re-arms the
SAME callback for `CLAMBER_GRACE` (10s), once per sent move (`explore.clambered`, reset at each arm),
and only while a move of ours is in flight. Both `_exploreMove` and `_tacticalArm` store their callback
in `M._explMoveOnTimeout` for this. Without it the 5s timeout re-sent the step (restarting the clamber)
and, after `MOVE_RETRIES`, condemned a real exit; a tactical retreat was handed back as failed.

**Dizziness (v4.7.426).** "The ground seems to tilt and you fall with a thump." fails the move,
knocks us prone and TAKES balance (user, 2026-10-15), and the dizziness can be uncurable (Poindexter:
"permanent dizziness"). Before this, the timeout re-sent once and then condemned a real exit. Trigger
`mnemosyne/109_Dizzy_Fall` calls `M.onDizzyFall()`, the ice-slip shape: a sweep move is re-sent
(`stand/<dir>` as the `lvmove` entry on the free queue, which waits for the balance; before v4.7.515 only the stand waited) and its timeout is re-armed for
`MOVE_TIMEOUT + DIZZY_GRACE` (8s); a tactical move is handed to `S.onMoveFailed()`, which re-sends the
swarm's own verb. Since 2026-12-04 a WATCHED swarm or kite move is taken first by `S.onDizzyFall` ->
`S.onMoveTripped` (`mnemosyne/009`, the gravehands path): the same move again, bounded by `S.GRAVE_RESENDS`; the
mounted throw ("The world spins dizzyingly around you and you sway upon <mount>, ...", `Balance used: 2.1s.`, OURS,
`kb/raw/live/fire_elementals_kite_death_2026-12-04.txt`) is 109's second pattern. Its own counter `explore.dizzyFalls` (reset with `iceSlips`) is capped at
`MAX_DIZZY_FALLS` (12), and the cap only re-decides the step: **a dizzy fall never condemns the
exit**, because the fall is ours, not the door's. For the same reason the timeout does not write
`explore.failed` while `ataxia.afflictions.dizziness` is up, so a fall line we never saw costs no exit.

**Gravehands (v4.7.593).** "The hands of the grave grasp at your ankles and throw you off balance." (the
affix Suffering of Abbadon): the move fails by chance, about 4 of 10 tries, and takes 1.0 s of balance.
Trigger `mnemosyne/125_Gravehands_Grab` calls `M.onGraveGrab()`. The swarm's own move goes first:
`S.onGraveGrab()` sends the watched move again with the swarm's verb (the bullet "The watch", below). A sweep
move takes the same road as a dizzy fall (`moveTripped`, one function for both): the same step again on the
free queue, its timeout re-armed for `MOVE_TIMEOUT + GRAVE_GRACE` (6 s), its own counter
`explore.graveGrabs` with the cap `MAX_GRAVE_GRABS` (12), the retry not spent, and the exit never
condemned. Before this, 32 of 34 grabs cost the 5 s timeout, and the second one condemned the exit. A
thornwall needs nothing: it stops no move. The evidence: `kb/mechanics/mnemosyne-affixes.md`.

### `Room.WrongDir` — server-authoritative wall (v4.7.99)

The `MOVE_TIMEOUT` path above is the *fallback*. When the server knows the direction doesn't exist it sends `gmcp.Room.WrongDir` (body = the direction), and `M.onWrongDir(dir)` condemns it **instantly** instead of eating the ~10s timeout+retry: it marks `explore.failed[fromRoom][normDir(dir)] = true`, **prunes the exit from `MAP.rooms[fromRoom].exits`** (so `pathKnown`/relayout stop routing through a dementia-faked exit — the fragmentation behind "nowhere left to patrol"), kills `_explMoveT`, clears `moving`, and `_scheduleTick`s. It only acts on an in-flight explorer move (`explore.on and explore.moving`) and normalises the server's short-form direction (`"n"` → `"north"`). Because `WrongDir` fires *only* for a genuinely nonexistent exit, it never fires for an ice-slip/dizzy fall/prone/lag (which keep `onIceSlip`/`MOVE_TIMEOUT`), so condemning outright is safe. Handler registered reload-safe (`M._explWrongDirH`, kill-before-register).

## Navigation

`M._nextExploreStep()` returns the next single **short** direction to send, or `nil` when the reachable grid is fully swept. It is a DFS sweep with BFS backtracking:

```
_nextExploreStep():
  un = usableUnexplored(current)
  if #un > 0: return shortDir(un[1])            -- 1) unwalked exit here

  best = nil                                     -- 2) else backtrack
  for num, r in MAP.rooms:
    if r.visited and num ~= current and #usableUnexplored(num) > 0:
      steps = MAP.path(current, num)             -- BFS over WALKED edges
      if steps and (not best or #steps < #best): best = steps
  return best and best[1] or nil
```

`usableUnexplored(num)` is the filter that makes the sweep both correct and terminating. It takes `MAP.unexploredExits(num)` (reported but not yet walked) and keeps only exits that are:

| Kept | Rejected | Why |
|------|----------|-----|
| planar (`MAP.OFFSETS`: n/s/e/w + diagonals) | a non-planar `up`/`down`/`in`/`out` **when the room also has a planar exit** | A grid room's *deeper* vertical exit would walk off the level and skip the boon — the 4×4 is flat |
| a `down` exit from a room with **no planar exit at all** | any `up`/`in`/`out`, and any `down` from a room that *does* have a planar exit | The ripple's entry is a *holding room whose only exit is `down`* into the 4×4 — the one non-planar move in Mnemosyne. `up`/`in`/`out` don't exist here, so they're never taken |
| not in `explore.failed[num]` | condemned exits | So a timed-out wall isn't retried, and a room whose only unexplored exits are failed counts as swept (no infinite backtrack) |

The rule reduces to: **only `down`, and only from a pure-vertical room** (the holding room) — never `up`/`in`/`out`, and never a `down` from a 4×4 room (which always has planar exits). This closes a v4.7.56 bug where a room reporting a spurious `up` exit made the explorer loop on `moving u`. The same `usableUnexplored` gates both the current-room pick **and** backtrack candidacy, so "does this visited room still have somewhere to go?" has exactly one definition. Backtracking prefers `MAP.path` (BFS over **walked edges**, doors confirmed by walking), then falls back to **`MAP.pathKnown`** (BFS over the known-exit graph ∪ walked edges) — the walked graph can fragment (dementia fakes gmcp exits, so a move's direction isn't always determinable and its walked edge is dropped), leaving a *placed*, still-`?` room the walked BFS can't reach; `pathKnown` uses the same exit graph `relayout` places all rooms from, so it still routes there (a faked exit just fails the move and self-corrects). **Failed-exit one-shot (v4.7.95):** before quitting "nowhere left to patrol", if any exit was blacklisted this ripple, clear `explore.failed` and re-decide once (`explore._retriedFailed`) — a spurious move-timeout/prone shouldn't strand a real exit forever.

### Boss hunt (patrol)

On a **boss ripple** (every 5th) the boss spawns *at the end* — after the regular waves are cleared — in one of the already-swept rooms, so "no unexplored exit left" is **not** the end of the ripple. When `_nextExploreStep()` returns `nil`, the explorer therefore does **not** stop; it enters **patrol** (`explore.hunting`) and calls `M._nextPatrolStep()`:

```
_nextPatrolStep():
  if patrolQueue empty:
    refill with all visited rooms (sorted, != current); patrolLoops += 1
  target = front of queue; drop it if it's current / gone
  return first step of MAP.path(current, target); else advance / nil
```

It re-visits rooms round-robin and lets the basher clear whatever it finds (the boss, or a straggler). The **boon screen is still the real per-ripple terminus** (which now *pauses* rather than stops — see [Boon-screen pause](#boon-screen-pause)); the patrol is only capped at `MAX_PATROL_LOOPS` *fruitless* full loops — `patrolLoops` resets to `0` whenever a room has denizens (so a real boss fight keeps it going), and finding new ground to sweep exits patrol entirely.

The patrol queue is built from visited **grid** rooms only: `roomHasPlanarExit` excludes the pure-vertical entry **holding room** (its only exit is `down`), because the boss spawns in the 4×4, never there — and, crucially, `MAP.path` back to the holding room returns the `up` edge, which is how the sweep used to walk `up` out of the grid. As a second guard, both patrol and backtrack reject any path whose **first step is non-planar** (`planarStep`), so `up`/`in`/`out`/`down` are never *walked* as a routing step. (The one legitimate non-planar move — the initial `down` from the holding room into the grid — is a `usableUnexplored` pick, not a path step, so it's unaffected.)

## Stop conditions

| Trigger | Path | Notes |
|---------|------|-------|
| Left Mnemosyne | `_exploreTick` → `_exploreStop("left Mnemosyne")` | `inMnem()` is the **strict** check `ataxiaBasher.inMnemosyne == true`; the room-update clears that flag the instant you enter any real (mapped) area, so the sweep stops walking/fighting immediately |
| Patrol exhausted | `MAX_PATROL_LOOPS` fruitless patrol loops → `_exploreStop("nothing left")` | The grid is swept **and** no boss/straggler turned up after patrolling (see [Boss hunt](#boss-hunt-patrol)); or the patrol has nowhere reachable left |
| Slain | `007_Death.lua` → `M.exploreOnDeath(killer)` → `_exploreStop("slain")` | Death boots you out of the ripple (you respawn elsewhere), so a running sweep would walk/fight from the wrong place. Fires **regardless of telemetry** (the sweep runs off `inMnemosyne`, not the tracked run); no-op if not sweeping |
| Manual off | `mnem explore off` → `M.exploreOff()` | |
| Reload / auto-update | `sysLoadEvent` handler marks it off | See [Reload safety](#reload-safety) |

The **boon screen is deliberately not in this table** — it *pauses*, it doesn't stop (see below).

**A told-zero room HOLDS, it does not stop** (v4.7.263). When the game has answered
`There are no obvious exits.` for the room we are standing in (`room.exitsTextZero`, see
[04-ripple-map.md](04-ripple-map.md)), the sweep waits — bounded, ~40 × 3s — instead of falling
through to `_exploreStop("nowhere left to patrol")`. Stopping there would be unrecoverable for the
run: `_exploreStop` restores the basher and clears `explore.on`, and `exploreOnGo` only
*un-pauses* (it requires `pausedAtBoon`), so nothing would restart it. The holding room is exactly
that case — it prints the zero line every ripple and its `down` opens on GO.

**"Nowhere left to patrol" prints its refusals** (v4.7.260). The stop used to state a conclusion
about the ripple when it was really reporting our own ignorance; it now lists each remaining exit
and why `_stepRefusal` declined it.

### Boon-screen pause

The boon-offer screen marks the ripple swept, but it no longer **stops** the sweep — it **pauses** it. `M.onBoonScreen()` (called straight from the boon-offer trigger **regardless of telemetry state**) sets `explore.pausedAtBoon = true`, clears `moving`, and kills the tick / move / watchdog timers — but it leaves `explore.on = true` and the basher exactly as the sweep set it (**enabled + manual + autoLearn + no-flee**). Nothing is restored or disabled here: the basher stays on through the boon pick and into the next ripple. `_prevBasher` is preserved so the eventual real stop still restores the *original* pre-sweep basher state.

#### What a pause suspends — and what it must not (v4.7.263)

The axis is **not** paused/not-paused. Every site belongs to exactly one of three classes:

| Class | Examples | Rule |
|---|---|---|
| **INITIATION** | sweep step, backtrack, patrol, pull, funnel re-entry, boss chase, map upkeep, wall melt | **suspend** |
| **COMPLETION** | a move in flight landing, failing, slipping, being retried | **never suspend** — doing so strands `explore.moving`, `swarmHold` and `S.state` |
| **SELF-PRESERVATION** | lava, the escape ladder, the panic tumble, the recovery loop, the tincture, a forced disengage | **never suspend** |

`M._navRefusal()` is the single owner, returning a **reason string or nil** in the same shape as
`_stepRefusal` / `_chaseRefusal`. It answers *"is navigation suspended"*, deliberately **not**
*"is the sweep running"* — the boss chase legitimately works with the explorer off — and folds in
nothing else (`inMnem` means *stop*, not suspend; `roomLava` outranks every pause; `moving` means
*wait*, not refuse). A guard that answers every question refuses everything.

Consumers: `_exploreTick` (below the swarm delegation), `_watchdogNudge` and both watchdog re-arm
sites, `_chaseRefusal`, and the **idle assess** inside `S.onTick`.

**Two traps, both of which this code fell into before v4.7.263:**

1. **`S._enabled()` (009) is deliberately NOT pause-aware.** It gates `S.onVitals`, `S.disengage`
   *and* `S.onTick` together, so adding the pause there — the obvious one-line fix — kills the
   escape ladder, the panic tumble, the tincture and the forced disengage at a stroke: the
   reported bug with its sign flipped. The gate belongs on the idle assess, at its single call
   site, never inside `_beginPull` (which *stamps* `pulls`/`entrySnap`/`swarmPullDir`).
2. **The old gate was in the wrong place**, third line of `_exploreTick`, **above** the swarm
   delegation. Every swarm state machine self-ticks through `M._scheduleTick`, so pausing the
   sweep froze the recovery loop too: at the boon screen the escape ladder fired **once** and then
   disabled itself (`S.onVitals` returns early while `recovering`, and only the tick can leave that
   state). Nothing landed, nothing re-sent an eaten `fly`, nothing enforced `RECOVER_MAX`, until
   GO — which needs the user at the keyboard, i.e. exactly the case a pause exists to survive.

The gate now sits **below** the delegation, so the swarm finishes what is in flight and the sweep
starts nothing new.

**The arrival tick is still re-armed while paused, deliberately.** A tick under suspension is a
*decision point*, not an action, and it is the only clock `S._beginEscape`'s indoor branch has —
that branch sets `state = "pulling"`, arms the hold, sends the retreat and does **not**
self-schedule. Suppress it and an indoor escape taken during the pause never reaches `recovering`,
`swarmHold` self-clears at 8s, and the basher resumes swinging at crash HP with the recovery
abandoned (the v4.7.235 / v4.7.252 family). The **watchdog** is navigation-only and does not
re-arm; `onBoonScreen` killed the outstanding one, and both resume paths arm a fresh one.

The `inMnem()` leave-tower check stays **above** the nav gate, so leaving the tower, dying, or
`mnem explore off` during the pause still runs the normal lifecycle and restores the basher.

**Resume** is shared in `M._exploreResume(reason)`: it re-asserts the explore-mode basher config (idempotent — guards a flag that flickered during the pause, notably `inMnemosyne` missed between floors), clears `pausedAtBoon`, resets the per-ripple progress (`failed`, `hunting`, `patrolQueue`, `patrolLoops`, `iceSlips`) and opens the settle window, then schedules a tick and re-arms the watchdog — mirroring the fresh-start path so the next ripple starts clean. It does **not** re-save `_prevBasher`.

Two things resume:

| Path | Trigger | Behaviour |
|------|---------|-----------|
| **GO auto-resume** | `006_Go.lua` (`^GO!$`) → `M.exploreOnGo()` | No-op unless `pausedAtBoon`. Sends `look` first (to re-establish the ripple's holding room — its only exit is `down` into the 4×4, and dementia can otherwise leave a stale room around us), then `_exploreResume("GO")`. So picking a boon + wading continues the sweep hands-free |
| **Manual** | `mnem explore on` → `M.exploreOn()` | If already `on` **and** `pausedAtBoon`, it un-pauses via `_exploreResume()` instead of complaining "already running" |

### Start guard

`M.exploreOn()` refuses unless `canStart()` passes, which requires **both** `MAP.inMnem()` **and** `gmcp.Room.Info.area == ""`. Requiring the empty area directly means a telemetry run that outlived your presence (a missed `/run_end`) can't kick off a sweep in a real, mapped area off a stale map — you must physically be in the unmapped tower.

## Basher save/restore

To drive combat, `exploreOn` forces the basher into the right mode and remembers exactly what it changed so `_exploreStop` can put it back.

```
exploreOn saves _prevBasher = { enabled, manual, areabash, autoLearn }
           _raisedBasher = (not ataxiaBasher.enabled)   -- did WE turn it on?
  forces:  enabled=true  manual=true  areabash=false  autoLearn=true  inMnemosyne=true
           if _raisedBasher: raiseEvent("basher enabled")

_exploreStop restores manual / areabash / autoLearn
           if _raisedBasher: enabled=prev; raiseEvent("basher disabled")
```

`autoLearn=true` lets Mnemosyne denizens populate `targetList[""]`; `manual=true` keeps the basher attacking-in-place; `areabash=false` stops it trying to route. The **asymmetric enable** matters: it only raises `basher enabled` if the basher was off (`_raisedBasher`), and on stop only lowers it back if it was the one that raised it — so an already-running basher is left running when the sweep ends.

This save/restore is tied to the *real* stop only. The [boon-screen pause](#boon-screen-pause) restores **nothing** — it holds `_prevBasher` untouched and re-asserts the forced config on resume — so the basher keeps fighting across the boon pick and every ripple until the sweep truly stops.

## Safety extras

### Stall watchdog

`M._armWatchdog()` arms `M._explWatchT` for `WATCHDOG` seconds and is **re-armed on every progress event** (arrival, denizen change). If it ever actually fires, nothing progressed for that long — and the usual cause is a **stale GMCP snapshot**: we actually moved, or the room actually cleared, but Achaea never pushed a fresh `Room.Info` / `Char.Items`, so no event ever woke the machine. The fire body is extracted to `M._watchdogNudge()` (so it's unit-testable without a live timer), which:

- **no-ops while a move is in flight** (`M.explore.moving`) — the move machinery owns that: `MOVE_TIMEOUT` for a lost move, `onIceSlip`'s `MAX_ICE_SLIPS` cap for a stuck icy exit. A `ql` here would be seen by the arrival handler as an arrival and reset the ice-slip counter, livelocking the sweep on one exit (an adversarial-review finding);
- otherwise sends **`ql`** (quicklook — the codebase idiom for a room/denizen refresh, needs no balance) to force the server to re-push room + contents. That fires `gmcp.Room` / `"targets updated"` — the events the explorer already listens on — which re-arm and re-tick it on fresh data, unsticking a stale-GMCP park;
- calls `_scheduleTick()` directly too, so it re-decides even if the `ql` yields no event (clear-but-parked room → the tick moves on);
- if denizens are still present, also echoes the mid-fight hint (`mnem explore off` if stuck) — a wandered-in unlearned mob or a hard affliction can genuinely park a room.

It never hard-stops on its own; it re-arms and keeps watching.

The **arrival handler** (`M._onExploreRoom`, extracted for testing) closes the other half of that livelock: `gmcp.Room` fires for *any* room re-push, not just a move, so it only ends a move (`moving=false`, kills the move timeout) on a **genuine arrival** — "moving AND the room actually changed from `explore.fromRoom`". A same-room re-push (our watchdog `ql`, the target-not-here `ql`, a stray re-send) is treated as *not arrived yet*, leaving the in-flight move / ice-slip loop intact.

### Reload safety

`M` and `M.explore` persist across an uninstall→install, but the tempTimers do not — so a live sweep would be left half-alive with the basher still force-mutated. The `sysLoadEvent` handler zeroes `explore.on`/`explore.pausedAtBoon`/`explore.moving` and drops `_prevBasher`, so a reload never resurrects a partial sweep (or a leftover boon-screen pause); you re-issue `mnem explore on`.

### Progress echoes

The sweep narrates itself (`M._exploreEcho`, prefix `[explore]`) so you can follow it live:

- each step: `room clear -> moving <dir>.` (a stalled retry echoes `retrying <dir> (no arrival)`);
- once per occupied room (tracked by `explore.fightingRoom`, not every tick): `clearing this room (N denizen(s)) -- basher on it.` — `N` from `denizenCount()` (killable, own-denizen-excluded);
- the start / stop / boon-screen pause / resume / fully-swept transitions each announce themselves (the boon-screen echo says the basher stays on and to `mnem explore on` to resume; resume echoes `resuming the sweep (<reason>)`).

### Icy rooms

Some rooms are icy: leaving can print **"You slip and fall on the ice as you try to leave."** (mounted: **"Your mount slips and falls on the ice as you try to leave."** -- matched since v4.7.369; before that a mounted slip waited out the move timeout and condemned the exit). On ice, mounted or not, moving **requires** balance but a slip does not **take** it (user, 2026-09-30) -- so the free-queue re-send fires on the slip line — the move fails (you fall prone) but the *exit is fine*. Trigger `011_Ice_Slip.lua` calls `M.onIceSlip()`, which (while a sweep move is in flight) re-sends the stand+move and re-arms the move timeout, **without** touching the failed-exit budget — so the explorer keeps trying until it actually leaves rather than condemning a good exit. Capped at `MAX_ICE_SLIPS` re-sends (then the exit is marked failed, so a permanently stuck exit still yields). `explore.iceSlips` resets on each fresh move.

**A TACTICAL slip is a different problem (v4.7.243).** `_exploreMove` sends a bare `stand;<dir>` **walk**. That is exactly right for a sweep step and exactly wrong for a swarm retreat, which was a `leap`/`backflip` — and a walk into our own standing icewall fails *silently*. The caves-beneath-Kuthalebak death log shows the loop: `pull move lost -- retry 1 -> n`, then `You slip and fall on the ice as you try to leave`, then `slipped on the ice -- up and going again`, against a room reporting `An icewall is here, blocking passage to the north`. Fifteen of those is **thirteen seconds** standing in the room we are fleeing, at ~2,150 HP/s.

So when `M.explore.tacticalMove` is set, `onIceSlip` does **not** call `_exploreMove`. It clears `moving`, kills the move timer and hands back to `S.onMoveFailed()`, which restores the route anchor, re-arms the hold and re-sends the swarm's **own** verb via `_tacticalGo`, bounded by `S.PULL_RETRIES`. The budget is separate too: `MAX_TACTICAL_ICE_SLIPS = 3`, because fifteen re-sends is defensible for an idle sweep and indefensible under fire.

`onIceSlip`, `onWallBlocked` and `_exploreMove` all also refuse outright while `S.moveLocked()` — see the movement lock in the swarm section. A tactical slip under the lock is not even counted against the budget.

## Tuning constants

| Constant | Value | Meaning |
|----------|-------|---------|
| `TICK_DELAY` | `0.5` | Debounce on **arrival**; let the new room's `Char.Items` (denizens) load before deciding |
| `FAST_TICK` | `0.15` | Debounce on a **denizen change** (a kill); `denizensHere` is already current, so react fast |
| `MOVE_TIMEOUT` | `5` | A move producing no arrival within this → retry / unstick |
| `MOVE_RETRIES` | `1` | Re-send a stalled move this many times before condemning the exit |
| `WATCHDOG` | `30` | Seconds of no progress before a soft nudge / notify |
| `MAX_PATROL_LOOPS` | `3` | Fruitless full boss-hunt patrol loops before giving up |
| `MAX_ICE_SLIPS` | `15` | Re-send a *sweep* move this many times after an ice slip before condemning the exit |
| `MAX_TACTICAL_ICE_SLIPS` | `3` | The same budget for a swarm retreat, where each attempt costs a second under fire (v4.7.243) |
| `MAX_DIZZY_FALLS` | `12` | Re-sends after a dizzy fall before re-deciding the step; the exit is never condemned (v4.7.426) |
| `DIZZY_GRACE` | `3` | Added to `MOVE_TIMEOUT` after a dizzy fall, for the balance the fall took (v4.7.426) |
| `MAX_GRAVE_GRABS` | `12` | Re-sends after gravehands stopped a step, before re-deciding it; the exit is never condemned (v4.7.593) |
| `GRAVE_GRACE` | `1` | Added to `MOVE_TIMEOUT` after a grab, for the 1.0 s of balance (v4.7.593) |

## Commands

Dispatched from `003_Commands.lua`; a bare `mnem explore` toggles.

| Command | Function | Effect |
|---------|----------|--------|
| `mnem explore on` | `M.exploreOn()` | Start (guarded by `canStart`), **or resume** if paused at a boon (`_exploreResume`) |
| `mnem explore off` | `M.exploreOff()` | Stop and restore the basher |
| `mnem explore status` | `M.exploreStatus()` | Echo `ON` / `paused (boon screen)` / `off`, `inMnem`, `denizens`, `moving`, `next` |
| `mnem explore why` | `M.exploreWhy()` | **Why is the sweep not moving?** Per-exit refusal reasons, the grid bounding box (a box wider than `GRID` means the coordinates are wrong and every geometric refusal is suspect), the nav-suspension state, the **lava ledger** with provenance, and the map's witnessed arrival beside the explorer's armed pair — seeing those two disagree *is* the diagnosis (v4.7.259, extended v4.7.262) |
| `mnem explore` | `M.exploreToggle()` | Flip on/off |

See [05-commands.md](05-commands.md) for the full `mnem` dispatch.

## Testing

The **pure logic** is unit-tested — `M._nextExploreStep` and `M._roomHasDenizens` are exercised directly against a mocked `MAP`/`ataxia.denizensHere`, locking in the pick-here-then-backtrack order, the planar/failed filtering, and the own-denizen guard. The **timer/event state machine** (debounced ticks, the `moving` guard, move timeout, watchdog) depends on live tempTimers and GMCP and is validated in-game.

**Every fix here must be broken back**: revert the hunk and confirm the named assertion fails.
This is not ceremony — three tests in this suite have passed against reverted code and had to be
rewritten (an assertion that was nil in both worlds; a helper that *reimplemented* the code under
test; an adjacency test whose anchor tripped an earlier guard instead of the one under test).

`test_swarm_tactics.lua` mocks `ataxia.mnemosyne` because 008 is not loaded there, so any predicate
009 consults needs a **faithful stand-in** in that mock (`roomIsLava`, `edgeIsLava`, `_navRefusal`).
Without one the tests pass while the guard is simply absent — the file says so in a comment, and it
is worth re-reading before adding a cross-module guard.

---

## Swarm tactics (multi-mob rooms) — `009_Swarm_Tactics.lua`

Deep ripples pack 3-4+ roaming denizens per room. On every decidable tick the explorer
delegates first to `ataxia.mnemosyne.swarm.onTick()` (a consumed tick = no navigation/announce
this tick). Stage 1 = the **pull & funnel** loop:

- **Assess** (idle, settled arrival): killable count (`M._denizenCount()`) >= threshold
  (`mnem swarm assess <n>`, default 3; optional depth scaling `mnem swarm deep <ripple> <n>`)
  AND a **validated back-route**: planar + adjacency-verified
  (`MAP.rooms[cur].exits[OPPOSITE[fromDir]] == fromRoom`) — never "up" out of the first grid
  room, never a stale `fromDir`. No route -> fight in place (room marked no-tactics).
- **Pull**: arm a ONE-SHOT decorator (`ataxiaTemp.swarmPullDir`); the next
  `ataxiaBasher_assembleAttack` send becomes `"<attack>;<backdir>"` — swing + step-out as one
  queued line, atomic on balance (the shape of the old manual RAGEPULL aliases, deleted in v4.7.591). Consumption arms
  `ataxiaTemp.swarmHold` (gates `ataxiaBasher_tryAttack` so the next `queue addclearfull`
  can't wipe the chain; self-clears after 5s), clears `found_target` (stale-target race) and
  kills `ataxiaTemp.mobshieldtimer` (cross-room re-settarget). If no swing comes within 2.5s
  (shield branch, no target), the fallback walks out plain.
- **Funnel**: arrival in the previous room -> hold navigation; the basher fights whatever
  follows (followers arrive via `Char.Items.Add` -> "targets updated"; one `ql` re-Lists for
  never-Listed spawns). Fighting refreshes the 4s follow window; when it expires empty ->
  **re-enter** and re-assess. `MAX_PULLS` (3) per room counts only UNPRODUCTIVE cycles —
  progress refunds the budget (hit-and-run continuation, v4.7.117 below) — then the room
  is fought in place. The escape cycle has its own bound, two stalled returns per room
  ("The escape bound", below, 2026-12-07).
- **Indoors route** (`swarm.icewall`, default on). It needs the player's OWN Bracers of Frost (`S._bracers("frost")`:
  the maintainer's setting, else the artefact list) and LEAP (`mnem swarm leap`); without one of them
  `S._icewallOn()` is false and the plain pull is used (v4.7.568; before, every other player's pull sent the
  maintainer's id). No Bracers of Flame: the wall is left standing. The first escape suffix is
  `point <bracersId> <LONG back>`, `leap <back>` — swing, WALL the door we came through, LEAP
  over our own wall. **Since v4.7.515 that is truly one queue entry:** `S.decorate` sets
  `lvmove` = `stand/point .../leap <back>` and appends one raw `queue addclear free lvmove` to the
  attack, so Mudlet sends it after the attack's `queue addclearfull` and the free entry fires at
  the next balance and equilibrium. Before, the suffix was `;point ...;leap <back>` on the attack:
  Mudlet split it, and the point and leap went out raw behind a swing that had just taken the
  balance (the malagma death: the swing ran and no point or leap line appeared). `S.wallRaised` is
  still set at send time: no capture holds the game's line for our own wall going up. Hold behind the wall with the longer `WALL_WINDOW`. **The wall
  STAYS UP across cycles** (v4.7.119, user-confirmed: chitin-greaves LEAP clears our own
  wall in BOTH directions): re-entry is a single eq-gated `leap <fwd>` — no melt, no walk —
  and while `S.wallRaised[room]` is set, follow-up escapes go **leap-only** (skip the
  point), firing a full balance-round sooner. A broken/expired wall degrades leap-only to a
  plain unwalled pull — acceptable, since denizens walk through walls anyway without the
  boon. The wall is melted (`point <meltId> at icewall`) only when the room is DONE — the
  assess sees zero denizens, consumes the tick so the explorer's own `queue addclear free`
  move can't wipe the queued melt, arms a short `swarmHold` (a roamer's `addclearfull`
  can't wipe it either), and — review HIGH — clears the memory only on the melt
  CONFIRMATION line (trigger 026 → `onWallMelted`); unconfirmed melts re-send on later
  empty assesses, bounded at 4 tries, after which the wall is left standing. Since 2026-12-07 the give-up
  keeps `wallRaised[room]` only when the room's icewall line came at or after the first melt try
  (`S.wallSeenAt`, stamped by `highlighting/001_Icewall`, which since then also reads the sentence inside a
  full room description): `wallRaised` is also written on our own send, before the game confirms. Then the
  sweep's step on that edge is a leap (`M._exploreMove`); else the memory goes, as before. Either way
  `S._meltGaveUp[room]` stops the melt from starting again there. `onWallMelted` and a new ripple clear them.
  `wallRaised` stores the walled edge's LONG dir (the panic tumble avoids it) and is wiped
  only on a GENUINE ripple change (`S._wallsRipple`) — a mid-ripple `mnem explore off/on`
  restart keeps it (review MEDIUM: walls are physical). ALL tactical moves LEAP
  (`_tacticalGo` sends `cq all` and the `lvmove` entry `stand/<jump> <dir>` — see *Which jump* below; review CRITICAL: the indoor low-HP retreat
  crosses the walled funnel edge — a plain walk livelocked the anti-death ladder).

**Wall-leap navigation** (`M.onWallBlocked`, trigger 025, v4.7.119, user-directed): "A
wall blocks your way." / "A wall bars your path." during an in-flight explorer move —
ANY wall, ours or an affix's — replaces the walk with the `lvmove` entry `stand/leap <dir>`. The exit is
real, so it is never condemned; the already-armed move timer keeps watching (its
walk-retry just earns another wall line → another leap), and the ice-slip budget bounds
it. `766_Wall`, the handler for a walk of ours outside the sweep, is gated off while exploring:
its jump would `addclearfull`-wipe the explorer's queue (`.claude/projects/basher/01-architecture.md`).
  **Live-validated 2026-07-26** (3-troll room, no deaths, melt-era cycle). Lines: leap "You
  bunch your powerful muscles and launch yourself in a majestic leap <dir>wards."; melt
  "You send a lash of fire to strike the icewall to the <dir>, and it quickly melts." NOT
  atomic: `point` fires on the NEXT balance, `leap` on equilibrium (~7s escape; the 8s
  swarmHold covered it; leap-only cycles are faster). **Without Maklak's Promise denizens
  WALK THROUGH icewalls** — the wall paces the fight rather than barring it; with the boon
  it should actually impede (still to observe). Since 2026-12-01 the boon is flagged
  (`mnemMaklaksPromise`) and the hit and run walls its door with it at any count ("Followers
  and the boons that shed them", below); the ordinary pull's wall rule is unchanged.
- **Outdoors swarm-followed** (`swarm.kite`, default on): followers >= threshold in the
  funnel, and `S._canFly()` (see *When flight is not an option* below) → `fly`; the
  decorator turns every attack into `land;<attack>;fly` (ground contact
  only for the swing). Below threshold → `land` and finish grounded. If FLY needs balance the
  trailing fly is simply rejected that round — degrades to grounded fighting, never wedges.
  Flight is landed on every reset (boon screen / stop / death) so it can't leak into a wade.
  **Live-confirmed 2026-07-26** (ring of flying): fly line `The ring of shining metal carries
  you up into the skies.`; land lines `You begin to descend, the wind whistling past you...`
  + `You land easily, back on the ground again.` While airborne, melee cannot reach us and
  our passive psychic damage keeps ticking; the grounded swing window absorbs one round
  (observed: thrall hinder + treemite leg break) — the kite's designed price. Still open:
  whether the TRAILING fly fires after the swing consumes balance (watch for "carries you
  up" after every swing round; two consecutive grounded rounds = balance-gated → switch to
  the dispatch-gated fallback).
- **Low-HP escape** (`swarm.escape`, default on, `escapeAt` 35%, land at `recoverAt` 95%
  AND affliction-free — broken limbs are afflictions, so restoration finishes airborne;
  kept defences blindness/deafness/curseward/insomnia never hold the hover):
  HP-gated ONLY (a two-mob chip-down killed below the swarm threshold). Outdoors, and only
  where hovering is actually viable (`S._canHover()` — see *When flight is not an option*
  below) -> fly and hover (state `recovering`, attacks hold-gated, 2s re-checks, 60s cap) --
  flight works with every limb broken, unlike `touch shield`; land + resume when healed.
  **LIVE-VALIDATED
  end-to-end 2026-07-27** (Blazing mountainside: 19% -> fly -> hover-heal to 99% through the
  smoke -> land -> resume). **Landing settles, never decides** (v4.7.125): airborne gmcp
  Char.Items reflects the SKY (denizensHere empty), so the landing tick is CONSUMED and the
  arrival settle window opened -- the land's Room/Items re-push supplies real ground data;
  handing the tick back immediately walked out of a still-mob-filled room as "clear".
  Blazing affix: ~725 fire on grounded entry, ~511 asphyxiation per ~5s while hovering (the
  hover still out-heals it). Indoors -> plain
  retreat to the cleared room (no swing) and cure while fighting the trickle; no route ->
  shield-in-place remains. SLC's both-arms flee is inert in the tower (fixed-direction blind
  runs); the swarm module owns tower escapes.
- **Roll Hide OUTRANKS the icewall (v4.7.223)**: the wall was never a barrier -- denizens
  walk through icewalls without Maklak's Promise, so it only PACED the swarm, at the cost of a
  balance-gated `point`, a wall-memory entry and a later melt. With `mnemRollHide` up, indoors
  takes `mode = "pull"` and `_escapeSuffix` returns `;tumble <back>`: shedding every pursuer
  beats pacing them, and the funnel/kite branches then never fire at all. Safe inside the single
  queue entry for the reason the wall chain already proves -- the entry's commands do NOT all run
  on one balance (`point` on the next balance, `leap` on eq), so a balance-gated tumble is HELD
  rather than rejected.

- **Roll Hide panic** (`swarm.panic`, default on, needs the `mnemRollHide` boon): at
  `swarm.panicAt`% HP (default **35** since v4.7.218 — the old 40 is migrated once, behind a
  persisted `panicAt35` marker so `mnem swarm panic 40` stays typeable) OR the absolute
  `panicHp` floor (3000), tumble out through a non-swarm exit — the boon sheds ALL pursuers.
  10s cooldown.
  **Then it HEALS THERE (v4.7.218)** rather than dropping to `idle`. Until v4.7.218 the tumble
  handed straight back to the explorer and the `swarmHold` self-cleared in `HOLD_TIMEOUT`
  (~8s), so we navigated back into the room we had just fled, still at panic HP — the boon's
  entire value spent on an immediate return. It now enters `recovering` with
  `S.recoverGround = true`, held until `recoverAt`% AND affliction-free, then hands back for
  the next run-in. That is the hit-and-run cycle the boon exists for (user, 2026-08-06: "the
  denizens wont follow so we can use this to our advantage to heal up and then do hit and run
  tactics").
  A **ground** recovery is not a hover and differs in two ways: a denizen arriving ENDS it
  (standing attack-gated at panic HP while something hits us is worse than fighting it), and
  it never sends `land` — it never left the ground. `_maybePanic` also refuses while
  `state == "recovering"`: Roll Hide already shed them, so a repeat tumble sheds nothing and
  only walks us off the sweep (previously only the 10s cooldown stood between a slow heal and
  a tumble every ten seconds). Since v4.7.482 it also refuses, at any HP, once a retreat has
  landed, except the reckless reveal of v4.7.506 and the lethal-hit and arms-out exemptions of v4.7.514
  (see "One retreat, then we fight"). The lock retreat's exemption (2026-12-01) is not the panic's.
  Since 2026-11-30 it also fires on DYING FAST (now, or within `dyingFastMemory`) above the panic
  floor, in place of the mountjump; the basher's danger level asks it first (`S.panicFirst`); and it
  refuses while a last stand's shield is queued and not up (see "An escape waits for the
  equilibrium").

- **Vitalising Tincture** (`S._maybeTincture`, v4.7.241, needs the boon): 33% of maximum
  health on a 20s cooldown -- the largest single heal in the system, ~6,000 at tower pools, and
  the ladder previously ignored it. Fires at `escapeAt` from `S.onVitals` **before** the
  flee/panic decision, because a third of our health back may mean the retreat is unnecessary.
  **`ataxia.mnemosyne.tinctureCmd` is nil by default** -- the command that imbibes a nutritional
  formulation is unconfirmed, and guessing commands is how bare `BOONS`/`PERFORMANCE` shipped
  broken. Inert until set.

- **Class cure at 3 afflictions** (`ataxia_loadCure*`, `can(x)/003`, v4.7.484): the bash round
  carries it, and during a recovery the prompt sends it, because attacks are held there and no
  round runs. It waits while we leave a room (`escapeMode`) and while a tumble is in the air or
  still queued (`S.moveLocked`, `S._retreatInFlight`): a `free` queue waits for equilibrium too, so
  a cure sent then would delay the tumble. The Miracle boon needs no code. A boon's permanent
  affliction does not count (v4.7.495, "A boon's permanent affliction must not hold a recovery"
  below). Full rule: `kb/afflictions/class-cures.md`.

- **Forced disengage** (`S.disengage(reason)`, v4.7.215): leave on a TACTICAL judgement rather
  than an HP reading. The ladder above is entirely reactive, which is useless against an enemy
  whose kill pattern is "apply an unsurvivable lock, then wait" — by the time HP crosses
  `escapeAt` we are locked, and a locked character cannot be relied on to execute an escape at
  all. Callers that can RECOGNISE a losing pattern get to leave while we can still obey.
  Everything downstream is the proven ladder (hover outdoors / pull back indoors) including
  the recovery gate, which is what makes it a real disengage: we do not return until the lock
  is gone. Returns **false** rather than pretending — disabled, on cooldown
  (`DISENGAGE_COOLDOWN` 10s), bound, indoors with no validated route, or with the one retreat
  already spent (v4.7.482) — and a FAILED attempt does not stamp the cooldown, so a caller that
  read the fight as lethal retries the moment a route exists. Returns **true** while a tumble is
  in the air (`S.moveLocked()`, v4.7.483), because that tumble IS the disengage. First consumer: Seasone's second phial burst (see 03-parsing-triggers). Second: the lock retreat (2026-12-01, "One retreat, then we fight" below), which leaves on our own lock stage and walks back in once healed.

**Re-entry readiness (`S._reenterReady`, v4.7.242)**: the funnel does NOT go back in just
because the trickle stopped. `_beginReenter` used to decide on one question -- *"did anything
follow?"* -- and **"nothing followed" is not the same fact as "we are ready"**: 0 followers means
the retreat worked perfectly, which it read as permission to undo it. A death log has it walking
back onto Seasone **two seconds** after a successful disengage, at 28% HP and still soft-locked.
Re-entry now needs `recoverAt`% AND affliction-free -- the SAME gate the hover uses -- and when
we are not ready it enters `recovering` (ground recovery: diagnose confirm, tumble-on-company,
`RECOVER_MAX` cap) rather than inventing a second wait.

Worth knowing why nothing else caught it: the low-HP ladder runs BEFORE the funnel branch and
would have fired at 28%, but `_beginEscape` needs a back-route and we were already standing in
the room it would have retreated to -- so it returned false and fell through. **The one moment
the ladder could not help was the one moment we walked back in.**

**The escape pull HOLDS the attack dispatcher (v4.7.235)**: `_beginEscape`'s hover branch always
armed the hold; the indoor pull branch did not, so the next attack's `queue addclearfull` --
which clears the FULL queue -- threw the queued escape away. A Seasone log shows three complete
attack rounds between the disengage and `pull move lost`. General rule for this module:
**anything we queue that is not an attack must hold the dispatcher.**

**The banner that was never true (v4.7.314)**: `_beginEscape` armed `escapeMode` and printed
`ESCAPE MODE -- attacks held until we are out` **before** resolving a route, and its no-route
branch then called `escapeOff()`, which un-mutes silently. `escapeOn` only prints when
`_escapeAnnounced` is falsy and only `escapeOff` clears it, so the death log's **six banners in
1.7s** were six arm/announce/release cycles -- each release a window the prompt dispatcher put a
full attack round through. Arming now happens only on a path that commits to leaving. The
regression test counts banners and reads `6` against the reverted code.

Three consequences of the same reasoning error, all fixed together:

- **`S.disengage` destroyed before it asked.** It called `S.reset()` -- `cq all`, tactic torn
  down -- and only then discovered `_beginEscape` could not leave. On a no-route room that is a
  destructive no-op *per prompt*. Now gated on the side-effect-free `S._escapeRouteReady()`. A
  fixed retry throttle was tried first and rejected: it delayed the documented contract that a
  failed attempt must not lock us out "the moment a route exists", and the existing test for that
  contract caught it.
- **The move could not spend the balance it needed.** The escape rides the FREE queue, a committed
  attack rides the STANDARD queue, and the attack takes balance first -- so `-> e` went out with
  nothing to backflip on. `_tacticalGo` now sends `cq all` first. **A hold stops the NEXT round
  being queued; it cannot retract one the server already holds.** Skipped in LAVA (that queued
  escape is keeping us alive) and never reached by the PULL path (whose escape rides the attack).
- **No route did not mean no exit.** `_backDir` returned nil whenever
  `explore.fromRoom == MAP.current` or the anchor is stale -- both normal after a pull, a tumble
  or a forced move (since v4.7.594 the first case asks the map: "The way back while a pull waits",
  below) -- and the room had an east exit throughout. `S._escapeLastResort()` takes any
  planar non-lava exit when `S._dyingFast()` (the time-to-death watchdog, or the absolute
  `panicHp` floor -- **not** `_panicHpHit`, whose `panicAt` defaults to the same 35 as `escapeAt`
  and would make it fire always). Reuses `S._panicDir` as the scanner; echoes the downgrade
  loudly; sets `S.mode = "escape"`, not `"pull"`, since there is no verified way back in.

**One emergency, one clock (v4.7.314)**: `onTick`'s low-HP branch had no cooldown where
`onVitals` had `EMERGENCY_COOLDOWN`, so it re-entered the escape every tick. It now shares the
constant *and* `S._lastEmergencyAt`.

**A lost move is RETRIED (v4.7.235)**: `onMoveFailed` used to go idle and rely on the next tick.
The tick is EVENT-driven, and in a stationary slugfest the gap measured **fourteen seconds**.
Bounded by `S.PULL_RETRIES`, hold re-armed on each retry.

**A leg tumble whose leg mends is sent again as a leap (v4.7.635)**: `S._tacticalGo` marks its watch
`legTumble` when it chose a tumble because a leg was out (`S.moveVerb`, "one leg out: tumble").
While the move cannot fire (off balance, stunned, bound), `S._checkMoveWatch` asks `S.moveVerb`
again; when no leg is out and the answer is no longer "tumble", it sends the move once more through
the same sender (`cq all`, then the leap or the mountjump; in Maklak's Promise wall mode it points the wall first, about 2.45 s of equilibrium, still faster than the 4 s tumble). That re-send spends none of the
`MOVE_RESENDS` and happens once. A tumble chosen for ice, Roll Hide under Prey or `leap = false`
stays a tumble. Why: the death of 2026-12-07 16:44, ripple 26: the leg healed at 23.1 while we were
off balance, the queued 4 s tumble still went out at 24.0, and two rounds in the room took 14,828 hp.
Test: `test_swarm_tactics.lua`, "a leg tumble whose leg mended goes out as a leap".

**Tumble confirmation (v4.7.233/234)**: `"You begin to tumble agilely to the <dir>."` is the
START of a two-stage action -- paralysis, prone or a stun between the halves cancels it, which
killed us once. `"You tumble out of the room."` is the completion line (trigger
`misc_alerts/005`); the room-change fallback fires only after `S.TUMBLE_CONFIRM` = **5s**,
because a real tumble takes **4.0s** and the first version's 2s window would have re-sent a
tumble that was working. *A retry window must outlast the action it guards.*

**Which jump — `S.moveVerb(dir)` (v4.7.217)**: `_tacticalGo` sends **`backflip`** for a Bard
and **`leap`** for everyone else. Acrobatics BACKFLIP recovers quicker than the chitin-greaves
LEAP (user, 2026-08-06: "it is faster balance"), and every tactical move here is a retreat made
because something is going badly — the balance we get back is the balance we spend curing. The
normal sweep already WALKS (`_exploreMove` sends a bare direction), so there was never balance
to save there.

**LEAP is kept wherever a wall is known to stand** — `_escapeSuffix` wall-mode (both branches),
the wall-mode re-entry, and the explorer's "a wall blocks the way". Those jumps exist to clear
our OWN icewall, and greaves-LEAP is the ability confirmed to do that in both directions.
Whether BACKFLIP crosses an icewall is **not confirmed**, and guessing wrong is not a slow move
— it is a silent no-op in the indoor low-HP escape, i.e. the anti-death ladder livelocking at
crash HP, the exact failure the LEAP was introduced to fix. `moveVerb` disambiguates from
`wallRaised[room]` (the same field the panic tumble reads to avoid its own ice) and falls back
to LEAP when the wall state cannot be resolved — the conservative answer is the one that still
moves us. *If backflip turns out to clear icewalls, the wall branch can be dropped.*

**MOUNTED OUTRANKS ALL OF IT — `mountjump` (v4.7.345, user-directed)**: *"When mounted, we should
use mountjump instead of LEAP."* From the saddle the game refuses the leap **and** the backflip —
`You cannot do that while mounted.` — so the reasoning above never gets its chance. `S.moveVerb`
answers `mountjump` before it looks at the wall or the class; the four wall-crossing jumps ask
`ataxiaBasher_mountVerb("leap")` instead, deliberately, so that on foot the verb stays exactly
what it was. The evidence that mountjump crosses a wall: `kb/mechanics/walls-and-jumps.md`. (Until
v4.7.558 this page cited `766_Wall` for it; that handler chose the verb by class and name, not by the saddle.)

The belief lives in `basher/013_Mounts.lua` (`ataxiaBasher_isMounted`), taught by nine lines whose
triggers mostly already existed, and **taught in both directions by refusals as well as
successes** — so being wrong costs one refused command rather than a run. Every jump site also
records what it sent (`ataxiaBasher_jumpSent`), because the refusal does not merely latch the
state: `ataxiaBasher_jumpRefusedMounted` **re-issues the lost move as a mountjump**. Without that
the escape which queued the leap is still waiting on an arrival that will never come, and the
ladder stalls until its timeout — at crash HP, the death the jump exists to avoid. It re-issues
only a jump we sent, from the room we sent it in, within 4s, and never one already a mountjump:
the full set of commands that earn the line is unknown, so an older direction would be a move
nobody asked for, while an unknown sibling refusal costs the latch and nothing else.

**Both directions recover, and both defer (v4.7.351).** "You have no mount on which to jump."
re-sends a recorded MOUNTJUMP as `leap` -- a stale mounted belief (died in the saddle, the mount
killed) used to lose that escape. Neither recovery sends while a tumble is in flight (a jump
cancels it) or in lava (`M.onLava` owns the move); both still latch. `S.reset` clears the ledger,
and death sets the belief to *unknown*. The triggers are `783`/`784` now.

**TUMBLE goes through while mounted** (v4.7.346, user-corrected). v4.7.345 assumed the opposite
and flagged Roll Hide's panic tumble as a livelock waiting to happen — refused from the saddle,
`_tumbleRetry` would spend its budget on a command that could never land. It would not; the four
tumble sites need no conversion. The Bard's BACKFLIP is on the mountjump path as a **deliberate
default, not a confirmed refusal** — never observed either way, and mountjump works regardless,
whereas a refused backflip is a silent no-op in exactly this escape. *"Acrobatic" was our word,
not the game's.*

**Hit-and-run continuation (v4.7.117)**: the pull budget (`MAX_PULLS` 3) exists to stop
POINTLESS ping-pong — but the Putoran-wildcat log showed non-chasing mobs ("peak
followers: 0" every cycle) where each cycle was one free swing chipping the soldier
94→83→78→71% with a kill on cycle two. Doctrine: "continue hit and run until the room is
cleared or below 3 denizens." Each pull snapshots `entrySnap[room] = {n, id, hp}` (count +
focused-target hp via `S._targetHp()` — denizen-state `hpp` / `IRE.Target.Info.hpperc`,
the HUD mob-bar chain). On the next assess, count dropped OR same-target hp dropped →
`pulls[room] = 0` ("hit-and-run continues" echo). Only unproductive cycles spend budget —
denizens REGEN while we funnel ("a wildcat soldier ceases tending to his wounds"), so a
true stalemate still caps and fights in place, with the escape ladder as backstop. Also
learned: flying renames the GMCP room to "Flying above <room>" (same room otherwise —
watch that the room NUM stays stable for the kite/hover room guards).

**Vitals-driven emergency wake-up (`S.onVitals`, v4.7.116)**: the explorer tick is
EVENT-driven (arrivals, target-list changes, a 30s watchdog) — a stationary slugfest
generates almost none. The Pinnacle death (2026-07-26, 3 angelic razers + a roamed-in
inquisitor angel) crossed the 35% escape threshold and died ~3s later with the single
tick-driven evaluation landing on a potash heal bounce. A `gmcp.Char.Vitals` handler now
runs the panic/escape gates on EVERY prompt: reads HP fresh from the gmcp payload (the
shared `ataxia.vitals` may be one prompt stale — same event, registration order),
`hp <= 0` is treated as blackout-unknown (never "dying"), 2s cooldown between actions,
and — unlike the tick path — it acts even while a pull is in flight (the explorer
`moving` guard blinded the old path for the pull's full 8s): `M._disarmMove()` releases
the move machinery without condemning, the escape's reset `cq all`s the doomed chain.
The recovery hover also self-ticks now (`_scheduleTick(RECOVER_TICK)` at hover start,
not just in the loop) so landing never waits on an outside event.

**Pull retry after a lost move (v4.7.116)**: razer stupidity replaces queued commands
with involuntary actions ("You pull down your pants and moon the world" — that ate the
Pinnacle step-out). `_tacticalArm` clobbers `explore.fromRoom/fromDir` with the pull
itself, so a lost pull used to make the reassess find "no valid pull route" and latch
`noTactics` on exactly the room that most needs tactics. `onMoveFailed` now restores the
anchor from the tactic's own saved route (`S.funnelRoom`/`S.fwdShort`, only when still in
the swarm room; `_backDir` re-validates against the exit graph) so the reassess re-pulls;
`MAX_PULLS` still bounds it.

**Flight confirmation (v4.7.116)**: the escape's own fly can be eaten too. `S.flying` is
the MODE flag (optimistic); `S.flightConfirmed` is the last confirmed physical state, fed
by trigger `022_Flight_Lines` ("The ring of shining metal carries you up into the skies."
/ "You land easily, back on the ground again."). The recovery hover re-sends
the `lvmove` entry `stand/fly` each 2s tick until confirmed — grounded-but-gated is the
worst of both worlds. Since v4.7.321 the re-send also stops once gmcp names the room
"Flying above" -- only the ring's line is captured, so every other fly source used to re-send
on every tick of a hover that was already up -- and a fly with no airborne evidence at all ends
the hover after `FLY_CONFIRM_MAX` (10s) instead of riding to the 60s cap. Kiting flaps the flag
freely; the hover's re-send and `_hoverCompromised`'s land-or-flush choice consume it.

**The hover is not a sanctuary (v4.7.321, from a death).** The recovery hover holds every attack
for up to 60s on the premise that the sky is untouchable. Dream horrors flew up after us, knocked us
out of the sky, and we sat on the ground attack-gated for 52 seconds. The prompt trigger's "YOU ARE
FLYING" echo had stopped, and nothing in the swarm read it. The recovery tick now checks the
premise every tick -- but only once we are IN the air:

- **Airborne evidence for this hover** is gmcp's room name starting "Flying above" (the mapper
  strips it as a leading prefix; `S._gmcpFlying`), stamped as `S.hoverSeenUpAt` by the `gmcp.Room`
  handler at the rename itself (`S._noteAirborne`) and by the tick -- or the ring's fly line
  (`S.flightUpAt`, trigger 022) stamped after this hover's send. A fresh hover, including a kite
  converting to one, carries no earlier hover's evidence.
- **Before any evidence**, the only question is the budget: no evidence within `FLY_CONFIRM_MAX`
  (10s -- FLY needs balance, and one to two balances is 4-9s on the slower classes) means the fly
  was refused, eaten or bound. Not latched: every such cause is transient.
- **From `ARRIVE_SETTLE` after the first evidence**: a hover SEEN up that gmcp no longer names
  "Flying above" was knocked, dragged or dropped out of the sky (skipped under dementia, where the
  name is an invention, and when gmcp names no room); company in `Char.Items` while gmcp says we are
  up is something in the air with us. Both latch `S.grounded` for the ripple.

The first cut timed the settle from the fly SEND, so at the first tick -- still on the ground,
waiting on balance -- the mobs we were fleeing read as "company in the air" and killed the hover
before takeoff. Trigger 091 accelerates the exit for the flyer lines. `S._hoverCompromised` releases
BOTH holds, `land`s if there is any evidence we are up or `cq all`s the still-queued fly if there is
none, and re-runs the ladder only if its conditions still hold, otherwise the basher fights; it
consumes the tick and opens the settle window like any landing. A stray flight nothing will land
(idle, not kiting, gmcp says "Flying above") gets a throttled `land` at the top of `S.onTick`.

**When flight is not an option (`S._canFly` / `S._canHover`)**: the escape ladder's outdoor
branch and the fly-kite both go UP, so both need to know when up is a trap. `S._canFly()` is
`fly ~= false`, no current-ripple Airborne affix, `not mnemDeluge`, `not S.grounded`, and
`not S._bound()` — flight must be enabled, possible, and useful;
`S._canHover()` is `_canFly()` plus `M.roomAblaze()` — "and even if we could, hanging there is no
safer than the ground". Airborne's handling is described in "Airborne and a refused leap" below.
The other environmental and affliction checks are:

- **Deluge** (affix, trigger 037, the whole ripple): all rooms are underwater, so FLY is simply
  rejected — the ladder and the kite take their grounded branches.
- **Dragged out of the air** (v4.7.168): *"A tentacle shoots up from the ground, wraps itself
  around you, and drags you back to earth."* A DENIZEN can pull us down. This is the third way
  flight fails, after Deluge and an eaten FLY, and the worst of the three because it was SILENT
  to the state machine: the recovery hover keeps `S.flying` optimistically true until a flight
  line confirms (the *Flight confirmation* guard above, which exists precisely because
  stupidity eats queued commands) — and after a drag that confirmation never comes, so the
  hover re-sent `fly` EVERY TICK while the tentacle yanked us straight back down, holding us
  attack-GATED at crash HP with the swarm still on us until `RECOVER_MAX` (60s) expired.
  Strictly worse than never having flown. `S.onDraggedDown()` (trigger `mnemosyne/050`,
  `inMnemosyne`-gated) latches `S.grounded`, clears both flight flags to correct the state,
  and — if a hover was already running — drops to `idle`, releases the attack hold and re-runs
  `_beginEscape()`, which now falls through to the grounded retreat (`pulling`, or the
  shield-in-place fallback with no route; a test that asserted it should land back in
  `recovering` was the thing that was wrong). **Per-ripple, not per-run** (user call): the
  denizen that dragged us lives on this ripple and will do it again, but the next ripple is a
  different room set — `S.onRipple` clears `S.grounded`, and since v4.7.321 so does
  `M.onRippleReset` (the genuine ripple boundary: `S.onRipple` is only called from the
  explorer's resume/on paths, so a missed boon screen carried "no flying" into the next ripple).
  **The same latch is set by flyers** (v4.7.321): trigger `mnemosyne/091`'s "flies up to your
  level from below" / "swoops down from the skies to land beside you", and a recovery hover
  compromised by a knock-down or by company in the air. Not by a fly that merely never took.
- **Bound** (v4.7.321): `S._bound()` -- webbed, entangled, transfixation, impaled, paralysis,
  bound, daeggerimpale. The death this came from re-hovered at the cap while WEBBED: `fly` was
  refused ("Sticky strands of webbing prevent you from moving.") and the recovery state and its
  hold were armed anyway, for the last 17 seconds of the character's life. Bound also refuses
  the LEAP, so `_beginEscape` and `_escapeRouteReady` return false too, and the low-HP paths in
  `onVitals` and the tick arm, announce and flush nothing while it lasts: curing frees us and
  the next vitals re-decide.
- **Burning rooms** (v4.7.167): `The area is ablaze!` in the room text, then *"The roaring
  inferno engulfs you as you fight to find a way out."* for ~800 every few seconds,
  indefinitely — ~6% of max HP a tick on top of whatever the denizens are doing. `M.roomAblaze()`
  (fed by trigger `mnemosyne/049` -> `M.onAblazeBurn`, in `004_Parsers.lua`) latches on the
  **burn line, not the room description**: the description arrives mid-line ("The sky darkens
  with the onset of night. The area is ablaze!"), and more importantly the burn line is the
  thing that proves the fire is still hurting *us* — so a lazy `ABLAZE_STALE` (12s) expiry
  clears it when we leave, with no "the fire goes out" line, which we have never captured. It
  gates the **hover** only: flying up to heal is a fine plan in a normal room and a bad one
  over a fire that follows you, since the hover then spends its whole budget out-healing the
  floor and lands no better off. (Contrast the Blazing affix's ~511 asphyxiation per 5s, which
  the hover was measured to out-heal — same mechanism, smaller number.) The **kite is
  deliberately not gated**: it lands for every swing anyway, so it is not a way of avoiding the
  ground, and grounding a kite mid-swarm is worse. The gate is on *going up* — an
  already-airborne kite still converts to a hover in place (`_convertToHover`) unless Airborne
  has since been learned; that affix requires landing and the ground escape path below.

**The general rule** the drag cost us, worth carrying forward: *an optimistic state flag
cleared only by a CONFIRMATION line becomes a livelock the moment something makes that
confirmation impossible.* `S.flying` was right to be optimistic (a queued fly can be eaten)
and the re-send loop was right to keep trying — but between them they had no way to represent
"this will never confirm". Such a flag needs a third input: the line that says the thing can
never happen at all.

v4.7.321 is the same rule one level up. The recovery hover's HOLD was justified by a premise --
the sky is empty -- checked once, on entry, and then only the clock was consulted for 60 seconds.
**A hold justified by a premise must re-check the premise, not just the clock**, and must check it
from evidence that the premise has started (we are actually up), not from the command that was
meant to start it.

**Tactical moves never condemn exits**: `M._tacticalArm(dir)` sets `explore.moving` +
`explore.tacticalMove`; the three condemn paths (move-timeout give-up, ice-slip cap,
`Room.WrongDir`) skip the `explore.failed` write when the flag is up — these are WALKED edges,
condemning them would poison the sweep — and notify `swarm.onMoveFailed()` instead.
`M._disarmMove()` is the no-callback cancel (emergency escape owns the teardown).

**Resets** (`swarm.reset`): boon screen (every ripple ends there), `_exploreStop`
(death/leave-tower/off), `basher disabled`, `sysLoadEvent` (plus load-time clears of
`ataxiaTemp.swarmHold`/`swarmPullDir` — they'd otherwise survive a SYSUPDATE and silently gate
the basher). `swarm.onRipple` (exploreOn/_exploreResume) wipes per-ripple pull budgets and the
dragged-down `grounded` latch.

**Recon — Bloodscent (parsed) + Sleuth (raw)**: the **Bloodscent** boon ("You sense out
your prey upon entering a ripple.", flag `mnemBloodscent`) prints, unprompted per ripple
entry, one `You sense <mob> (#id) at <room>.` row per denizen (live-captured 2026-07-26 —
the parsed format the recon system was waiting for). Trigger 028 feeds
`swarm.onSenseStart/onSenseRow`; a 1.5s quiet window commits `swarm.recon = { mobs =
{{name,id,room}}, byRoom, rooms, ripple, at }` and echoes a summary with **crowded-room
callouts** (rooms holding >= the swarm threshold). Both handlers self-gate on
`ataxiaBasher.inMnemosyne`. With **Sleuth** (`mnemSleuth`), GO fires `fullsense` captured
raw via `_captureLines`; if its rows share the sense-line shape they feed the same parser.
`mnem sense` re-scans manually (denizens ROAM; recon is a snapshot — per-arrival assess
stays authoritative). Recon-driven ROUTING remains stage 3+. `mnemRollHide` (tumble sheds
pursuers) is captured for the panic abort.

**Haemophiliac pacing** (affix, v4.7.119, user-directed "wade significantly slower"): the
effect row "Defeating a denizen causes you to bleed significantly and your mana costs are
increased by 20%." (trigger 029 → `onHaemophiliacSeen`, Splinterbark's shape:
inMnemosyne-gated, transition-guarded, cleared run start/confirmed end) bleeds THOUSANDS
per kill. While `mnemHaemophiliac` is set, `_exploreTick` holds post-clear navigation
until the bleed is **CLOTTED** (user spec) — since 2026-12-11 `ataxia.vitals.bleed < 30` (`BLEED_MOVE`, a file local read by `M._bleedBars()`,
the bar of every wade, see "The bleed hold" below; live per prompt
from gmcp charstats; SSC's `curing clotat 30` does the actual clotting, at the affix's
+20% mana cost — our job is standing still while it works) — AND `hpp >= 90`
(`M._haemoHold`, which asks `M._bleedHold()` first; 1.5s re-checks). The tick says the bleed half as its own
hold, "BLEED -- clot the bleed first (bleeding N; SSC clots above 30).", and the health half as
"Haemophiliac -- heal to 90% first (health N%).", each once per wait.
A missing bleed reading counts as 0, so the hold can never wedge. Mid-fight behavior
(swarm pulls, attacks) is deliberately untouched: the bleed comes from KILLS, and pacing
belongs between rooms.

Pure logic (threshold, `_backDir`, the state machine, decorator, resets) is unit-tested in
`test_swarm_tactics.lua`; timer-fired paths are validated in-game.

---

See also: [04-ripple-map.md](04-ripple-map.md) (the `MAP` graph API this reuses), [05-commands.md](05-commands.md) (`mnem` dispatch), [01-architecture.md](01-architecture.md) (run lifecycle / gating).


### The way back while a pull waits (v4.7.594)

Each move of ours writes `explore.fromRoom` = the room we stand in, at the moment when it is SENT (`M._tacticalArm`). So while a pull or an
escape waited for balance, `fromRoom` was the current room and `S._backDir` said "no way back". In seven sessions of decision logs, 24
emergencies said `NO VALIDATED ROUTE`. In 21 of them a pull was under way, and 4 of those 21 took an unexplored door. Health low but not dying fast:
the same gap said "no route out" and we stayed.

- **`S._backDir` asks `M._inbound()` then** (008, v4.7.262; it reads `MAP._lastArrival`, the arrival that the game confirmed). The other checks do
  not change: the edge must be proven, and not lava. It has a fourth return value, the room behind that door, for `S.funnelRoom`.
- **Our own icewall in that door** is no way back while a leg is out: the game refuses the jump, and a tumble does not cross a wall. With good legs `S.moveVerb` jumps.
- **No new wall with a leg out** (`S._escapeCmds`, `S._tacticalGo`): the pull becomes a plain walk, and an escape becomes the tumble. The reason is in the decision log
  ("a leg is out: no wall"). A wall costs 2.45 s of equilibrium before the jump (`kb/mechanics/walls-and-jumps.md`).
- **Not proven:** that this saves a life. In the death that showed it (2026-12-03 10:24, a nascent vampire, ripple 41) the leg broke again after the pull was sent,
  and that denizen follows through a door. Tests: `test_way_back_in_a_pull.lua`. Not yet seen in a fight.

### A lost escape move is found in a second; its refusals show (v4.7.515)

From the malagma death (2026-11-24): the escape sent `stand;leap ne` three times in 8.7 s, no game
line answered on screen, onVitals printed "the escape already under way has it" while nothing was
under way, and only the explorer's 5 s move timeout noticed ("pull move lost -- retry 1").

- **The watch** (`S._watchMove`, `S._checkMoveWatch`, `009_Swarm_Tactics.lua`). Every swarm move
  starts one: `_tacticalGo`, the pull's decorated suffix and its no-swing fallback, the wall
  re-entry leap, the panic tumble. Every 0.25 s it asks `S._moveAble()` (gmcp `Char.Vitals` bal and
  eq, the stun, sleep, `S._bound()`). Able for `S.MOVE_LOST_AFTER` (1.0 s) with no room change and
  no tumble begun: the move is lost, and the watch re-sends it (the sender's own function, so
  `_tacticalGo` picks the verb again), at most `S.MOVE_RESENDS` (2) times, with "escape move lost
  -- <cause>; re-sending n/2 <dir>." Then it is "lost": `S._escapeOwns()` stops holding the
  ladder, and onVitals prints "the escape move is LOST (...); acting again."
- **The "under way" line says what is true**: "(waiting: stunned)", "(pending: able for 0.4s)",
  "(moving: the tumble is under way)" (`S._escapeMoveState`).
- **Stops**: arrival (`S.escapeCheckRoom`, and the look itself), a tumble starting (the tumble chain
  owns it), `S.reset` (death, leaving the tower, the boon screen), "basher disabled",
  `S.MOVE_WATCH_MAX` (12 s). Not `M._disarmMove`: the panic path disarms right after its tumble.
- **The answers the gags delete** (trigger `mnemosyne/114_Escape_Move_Answer`, `S.onMoveLine`).
  `006_GAG` and `clean-up/002` delete "You must regain balance/equilibrium first.", `006_GAG` deletes
  every `[System]` line, `001`/`007` delete the holds. 114 deletes nothing; while a move is watched
  the swarm says them in its own words on `tempTimer(0)`: refused (the re-send then waits only
  `S.MOVE_REFUSED_GRACE`, 0.3 s, once we are able), held by the game for a recovery (waiting, not
  lost), queued, fired. With no watch it is silent.
- **Gravehands** (v4.7.593, `S.onGraveGrab`, called first by `M.onGraveGrab`). The step ran and the hands
  stopped it, so the move is not lost: it goes out again at once, and the two `S.MOVE_RESENDS` stay. At
  most `S.GRAVE_RESENDS` (6) in one watch; the next grab goes to `S.onMoveFailed`. A sweep step, another
  room and a lost watch are not its business.
- **Not seen in game yet**: a move inside a server alias. `free` waits for balance AND equilibrium,
  so a leap that needs only equilibrium now also waits for balance.

### Greater elementals one at a time (v4.7.431)

User doctrine: "When fighting elementals, we want to only fight one greater at a time." Before
this, every denizen counted 1 and the pull needed 3, so two greaters alone got no tactic.

- **Count.** `S._isGreater(name)` matches `S.GREATER_PATTERNS` (`"greater %a+ elemental"`, lowercase)
  plus `cfg.greaterExtra` (plain substrings, `mnem swarm greater add <name>`). `S._greaterCount()`
  reads `ataxia.denizensHere` and skips our own denizens. `cfg.greater = false` turns the rule off.
- **One owner.** `S._crowded(n)` returns `true, reason, g` when the room holds 2+ greaters OR
  `n >= S.threshold()`. The idle assess, the panic gate and `S._checkPursuit` all ask it.
- **Both follow = fight both (user choice).** Because `_checkPursuit` asks `_crowded`, two greaters
  that follow a pull stamp `pursuedAt`, and no new pull starts for `PURSUIT_MEMORY`.
- **Progress.** `entrySnap[room].g` holds the greater count at the pull; one greater fewer on
  re-entry refunds the pull budget, even when a lesser took its place.
- **Mode.** Unchanged: indoors icewall + leap, outdoors plain pull (fly-kite if the swarm follows),
  Roll Hide or ice = tumble.
- **GLANCE (008).** `_glanceStart` arms a short `tempRegexTrigger("^(.*)$")` that hands rows to
  `M.onGlanceLine`, kept only while the header token is armed for our direction (the
  `onLavaSeen` proof). `_glanceResolve` joins the rows and `M._greatersInText` reads
  "There are N <plural> here." (the wrap can split it). N >= 2 greaters records
  `M.explore.greaterEdges[room][dir] = { n, at }` for `GREATER_SKIP` (45 s).
- **Skip for now (user choice).** `_nextExploreStep` takes, in order: a free unexplored door here;
  a backtrack to a room with a free door (`M._backtrackStep(cur, true)`); a held door here (second
  return value `"greater"`, which the tick echoes); a plain backtrack. So the rule only delays a
  room and never strands the sweep. An expired record earns a fresh glance (`_glanceWanted`); a
  fresh glance with fewer than 2 clears it. `M.onRippleReset` and the load handler clear the table.
  Patrol needs no change: it only targets visited rooms, and a held door is always unwalked.
- **Not detected:** two greaters of DIFFERENT kinds (two singular long descriptions, no sample
  yet). The assess still isolates them on entry. SQUINT is not used (no sample).
- **Shown in:** `mnem swarm` (`greater=on(N here)`), `mnem explore status` (`greater doors
  waiting: ...`), Bloodscent recon (`<room> (N greaters)` in the crowded list).
- Tests: `test_swarm_tactics.lua` ("greater elementals one at a time"), `test_mnemosyne.lua`
  (end of "glance recon before a never-walked door").

### The swarm that follows, the U-turn, ice, and entanglement (v4.7.370)

From a death: every retreat was followed within a second, 15 of 30 seconds were spent attack-held,
the fighting that did happen was winning, and ice turned each retreat into several slips.

- **Pursuit.** `S._noteRetreat(room)` at every ground escape and pull; `S._checkPursuit()` on every
  prompt/tick: after landing, wait `PURSUIT_SETTLE` (1.5s, the denizen list lags the room change),
  then a swarm (>= threshold) within `PURSUIT_WINDOW` (4s) stamps `S.pursuedAt`. While
  `S._pursued()` (`PURSUIT_MEMORY` 45s, cleared when the room empties or on a new ripple) the
  ground retreat, last resort, disengage and pulls are refused -- `S._retreatBlock()` says why. The
  hover (outdoors) is not a ground retreat, so it stays. The Roll Hide panic tumble stayed too until v4.7.482,
  which made it read the one-retreat latch (see "One retreat, then we fight").
- **The U-turn.** `S._fled = { room, at }` at every ground escape. For `FLED_MEMORY` (30s), a
  retreat whose door leads back into that room (`exitDest`: `room.edges` / `room.exits`) needs
  `S._fitToEscape()` = `returnAt` (85, through `healBar`) AND aff-free, and nothing else: no bleed, no side
  effect, so an escape never waits on a bleed (review 2026-12-11). Its readers ask "may we flee this way, or
  fight on as usual": the U-turn rule of `S._spendExemption`, `S._maybeHitRun` and `S._retreatBlock`, the
  Magi kite's mid-fight end (`018`, cast phase) and the basher's shield-safe stand
  (`ataxiaBasher_shieldSafeRecovered`). **Going back in is a different question**: `S._mayReturn()` =
  `S._fitToEscape()` AND the bleed hold (`M._bleedHold`, "The bleed hold" below), asked only from a quiet
  room: `_reenterReady` (the trickle re-entry), `S._lockGoBack`, `S._outGoBack` / `S._outHold` (the player's
  ESCAPE), the landing of an escape (`S.onTick`, "escaped"), the empty-room recoveries before moving on, and
  the kite's clear fight room. When not ready the ground recovery ends at `S.recoverTarget` (85), not
  `recoverAt` (95), and `S._recoverHealed` waits for the bleed hold too.
- **Ice.** `M.onIceSlip` calls `S.noteIce(MAP.current)` on any slip (before its own guards).
  `S.moveVerb` then answers `tumble` out of that room (below the own-wall check, above the mount);
  `_tacticalGo` arms `TUMBLE_ARM` (8s) and records no jump; `_escapeSuffix` tumbles the pull's
  step-out; the assess chooses the plain pull over the wall in an icy room. `S.icyRooms` resets
  per ripple.
- **Bound.** onVitals: bound -> one line ("leaving the moment we are free"), no cooldown stamp;
  the first unbound prompt acts. "DYING FAST ... leaving." only when `_beginEscape` succeeds.
- **Refused move.** Trigger `mnemosyne/107` -> `S.onMoveRefusedBound()` parks `{dir, room}` (state
  pulling in the swarm room, or reenter in the funnel room), `M._disarmMove()`s the timeout, and
  `S._resendWhenFree()` re-sends via `_tacticalGo` on the first unbound prompt if we are still in
  that room, within `BOUND_PENDING` (12s).

### Diagnose whenever we leave (v4.7.390)

User: "When we leave a room because of a swarm, etc. We can always use DIAGNOSE." DIAGNOSE costs equilibrium (BASE 1.00 s, AB 1380; OURS 0.78 s in the 2026-11-30 logs) and no balance (this said "free" until 2026-10-10);
the server answers with a full `Char.Afflictions.List` and `afflictionList()` (004) rebuilds
`ataxia.afflictions` from it, so a phantom affliction cannot hold a recovery.

- `S._diagnose()` sends it and stamps `S._diagAt`; it refuses while `S.moveLocked()` or in lava,
  and since 2026-11-30 while `ataxia_escapeOwnsEq()` holds ("no DIAGNOSE yet: <reason>"). The
  recovery's confirming DIAGNOSE waits the same way. The Dyissan death's arrival DIAGNOSE took the
  equilibrium 2.9 s before the death (above).
- Sent from `_enterFunnel`, `_recoverHere`, the refusing branch of `_beginReenter`, the first
  `_recoverWatch` tick of a recovery (unless one went out in the last 3s), and every
  `S.RECOVER_DIAG` (8s) while `_blockingAffs()` is non-empty.
- The stall release needs `S._diagAt >= rp.at` (sent after the last progress) and an age of at least
  `S.DIAG_SETTLE` (1.5s). In practice the release lands at about 10s, not 8.

### A recovery never sits silent (v4.7.389)

Live: "NOT going back in at 92% and still afflicted -- healing here first." then 30s of nothing until
the explorer watchdog's QL. The recovery was ticking every 2s, but HP was met and one affliction SSC
was not curing held `_mayReturn`; only "cured" or `RECOVER_MAX` (60s) could end it.

- `S._recoverWatch(s)` (009), called on every recovering tick below the company and hover-premise
  checks. Its record `S._rp` is keyed to `S.recoverStarted`, so every entry (ground, hover, tumble)
  starts fresh without each entry point resetting it; `S.reset` and the fixture clear it.
- **Progress** = an affliction from the last tick's set is gone, or HP rose while still below
  `recoverTarget`. HP above the bar is not progress.
- **Stall** = HP >= target, afflictions remain, no progress for `S.RECOVER_STALL` (8s): ends the
  recovery like the healed exit (land if up, clear hold, idle, settle + tick) and names the affs.
- **Status** every `S.RECOVER_ECHO` (6s); **ql** every `S.RECOVER_QL` (5s), ground only, not while
  `S.moveLocked()` or in lava.
- 008 `_exploreTick`: a consumed tick with `M.swarm.state ~= "idle"` re-arms the watchdog (not while
  paused).

### After an escape, and when the legs give out (v4.7.378, legs changed v4.7.513)

From a Monk death: the sweep walked on after an escape (twice, at 71%, blind, chased), the last
resort picked doors alphabetically into uncleared rooms, a pull overwrote the unjudged pursuit record,
a leap refused for broken legs left a false funnel and 8s of "escape under way", and the retreat line
said "LOW HP (100%)" for a damage-rate escape.

- **Heal where it lands.** `_beginEscape` (ground) sets `S._escaping`; the pulling branch, on landing
  anywhere but the swarm room or a real funnel, calls `S._recoverHere(why)` -- ground recovery with
  `S.recoverTarget = returnAt` -- unless `S._mayReturn()` already holds. Pulls are unaffected.
- **Best door.** `S._exitRank(dir)`: 1 visited and not just fled, 2 just fled / the swarm room, 3
  unexplored (`exitDest` -> `MAP.rooms[dest].visited`). `_panicDir` takes the lowest rank, sorted
  order breaking ties; `S._exitRankLabel` names it in the escape line. It shuts out the hit and
  run's forward door (`S.fwdShort`) only while we stand in `S.funnelRoom`, in every state
  (v4.7.598). That value is a door of the funnel room, and a re-entry that lands goes idle without
  `S.reset`, so it outlived its room: on 2026-12-03 at ripple 43 it shut out the cleared room
  behind us, and the tumble went into an unexplored room with two more dream horrors.
- **Pursuit record.** `S._noteRetreat` returns early while the current record has `landedAt`.
- **Legs (v4.7.513; crippled aliases added vNEXT).** `S._legsOut()`: crippled/broken/damaged/mangled, both sides. It no longer
  blocks a ground escape: the TUMBLE needs no legs (`kb/afflictions/limb-damage.md`, "Moving on bad
  legs"). v4.7.378 waited for a mend, and the Seasone death (2026-11-23) died in that wait at 23%.
  Any bad leg makes `S.moveVerb` return `tumble`; both legs out also make the Terror shed step
  (`S._shedCmd`) and the pull step-out (`S._escapeSuffix`) tumble. Each swarm tumble send stamps
  `ataxiaTemp.swarmTumbleSentAt` (`S._noteTumbleSent`; cleared by `S.onTumbleDone`). Trigger 345
  first feeds `S.onMoveLine`: a watched leap refused by the game is replaced immediately, even
  without a tracked leg affliction. A recent tumble keeps going when its STAND is refused.
  The old tracked-double-break fallback still calls `S.onMoveRefusedBound("both legs broken")`.
  A last resort sets `S.funnelRoom = nil`; the pulling branch requires `funnelRoom ~= swarmRoom`.
- **Refusal reasons (v4.7.513).** `S.disengage` returns `false, why`: `S._enabledWhyNot()` ("the
  explorer is off", ...), the cooldown, "bound", `S._routeWhyNot()` (the reason of
  `_escapeRouteReady`), or `S._escapeNo`. `ataxiaBasher_dangerLevel` prints "DANGER: cannot leave
  this room -- <why>." (5 s throttle per reason) and names it in the spike line. Before, it printed
  "no way out" when the swarm was only off: the explorer turns itself off on a death, so a manual
  re-engage ran with no escape at all.
- **Reason.** onVitals hands `_beginEscape` "DYING FAST (n%)" or "LOW HP (n%)" from `hppFresh`.

### Airborne and a refused leap (vNEXT, 2026-12-10)

The captured affix says "All denizens gain the ability to fly."
Our ring then takes us up, spends balance, and a magma elemental follows
(`kb/raw/live/2026-12-10_airborne_leap_death.txt:26`, `:461`, `:465`, `:476`).
`S._canFly` now calls `M.runHasAffix("Airborne")`, as `_preyAffix` does for Prey.
The registry matches the whole name, without case, for the current ripple
(`src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/017_Affix_Registry.lua`, `M.runHasAffix`).
The first attempted flight denied by Airborne says
`airborne affix: every denizen flies -- no fly this ripple`.
Its notice lives on `ataxiaTemp`, keyed by run and ripple (`009 S._canFly`).
The `fly == false` switch is checked first. Route/status queries pass the quiet argument
(`S._canFly(true)`, propagated by `_canHover`) and neither log nor consume this notice.
`017 M.AFFIX_REGISTRY` lists Airborne's response and names the shared flight gate.

Flight path audit, in `src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/`:

| Path | Gate |
|---|---|
| Low-health hover and forced disengage | `009 S._beginEscape` asks `_canHover`, which asks `_canFly` |
| Followers outdoors | `009 S.onTick` asks `_canFly` after the outdoor, non-wall kite checks |
| The kite's land/attack/fly wrapper | `009 S.decorate` asks `_canFly` before adding FLY |
| Converting the kite to a healing hover | `009 S._convertToHover` checks Airborne and uses the ground ladder |
| Late Airborne during `disengage`, `_outLeave`, or the low-health `onTick` / `onVitals` branches | Land, then continue through that caller's ground path. Disengage checks the route before reset and spends cooldown only on success; player ESCAPE retains its order, SAFE door and one-retreat exemption. Vitals checks the retreat block before reset, preserving the tactic and queue when blocked |
| Unconfirmed hover flight sent again | `009 S.onTick` asks `_canFly` before retrying. A newly learned Airborne affix also ends a confirmed hover |
| Magi cast exit, urgent exit, and flight retry | `K.flyWhyNot` returns `_canFly`'s reason; these action sites request the announcement, while status/eligibility calls stay quiet (`018 K.flyWhyNot`, `K.onCast`, `K.leaveNow`, `K.step`) |
| Magi stop requesting a hover | `018 K.stop` refuses the hand-off under Airborne, sends LAND and sets `M.explore.settling`; it does not claim the hover holds the air |

The prompt's `ll1` means a level-one left-leg affliction. Both `crippledleftleg` and
`brokenleftleg` print it (`src_new/scripts/levi_ataxia/levi/ataxia/008_Affliction_Colouring.lua:91`, `:96`).
The old swarm lookup omitted the crippled family. Both `legOut` copies now include it on both sides
(`009_Swarm_Tactics.lua`, `345_Broken_Legs_Block.lua`). The SLC's damage accumulator is a separate measurement, not the
prompt key (`.claude/projects/defense/README.md:143`); its level-one break handler resets damage
before marking the threshold broken (`src_new/triggers/levi_ataxia/for_levi/leviticus/038_Limb_Broken_L1.lua:78`).
It must not be used as proof that a leg can leap.

The game's refusal is enough even with an empty affliction table. Trigger 345 feeds it before
its old double-break gate. The sent verb lives on `S._moveWatch`, with its direction, room and
send time; stopping the watch, a room change or reset ends that evidence. A later plain walk
cannot inherit an earlier leap. Hit-and-run arrival uses the out verb recorded with its queued
chain; Magi retry callbacks update the watch with the verb they actually send.
`onEscapeLegRefusal` requires that recent watch in the same room. It records hurt legs on
`ataxiaTemp.swarmLegRefusedAt` until a leg-mend line, a new ripple, or `LEG_REFUSAL_MAX = 10`
seconds. Only a refused LEAP out is immediately replaced, once, with
`queue addclearfull free stand` and `queue add free tumble <dir>`, as separate sends
(`009 legRefusalActive`, `resendLegEscape`, `onEscapeLegRefusal`; trigger 345).
The replacement is watched like other escapes. `w.legHandled` is set before any send.
A watched TUMBLE's refusal is always the STAND: stamp it, log `stand refused`, and send nothing,
including after the 8-second tumble arm expires while the 12-second watch is still active.
A refused re-entry or any move toward the swarm becomes lost with a reason, never a tumble.
A known own icewall on either side of the edge also makes the watched move lost and disarms
the explorer; the retry sender checks the wall again. If a current-room wall makes `moveVerb`
choose LEAP while a leg is hurt, the retry refuses with a reason and sends nothing.
`S._checkMoveWatch` treats an explicit `false, why` resend result as lost immediately and
disarms the explorer, including the leg-mended resend path.
With the explorer off, a Magi escape's replacement never calls `M._tacticalArm`
(`009 onEscapeLegRefusal`, `resendLegEscape`). An idle swarm with an active Magi kite refreshes
`magiKiteHold` instead of enabling `escapeMode`; swarm-owned moves retain `S.escapeOn()`.
The existing panic door selection is unchanged (`009 S.panicTumbleReady`).

Tests are in `src_new/tests/test_mnemosyne.lua`, "Airborne and refused escape legs".
They isolate confirmed-hover loss from a Deluge-blocked unconfirmed retry, count the new
ripple's announcement, assert lost/disarmed wall refusals, and cover stale watches, delayed
tumble refusals, re-entry, explorer-off retries and late-Airborne caller contracts. AIR3 adds
vitals tactic preservation, Magi landing-settle and hold cleanup, current-room retry walls,
immediate lost-watch results, and queued hit-and-run verb propagation; the open-route tick
test checks its caller's reset reason as well as its final state.
Lua tests: NOT RUN for AIR3, as instructed; Claude runs them. Revert-to-fail behaviour
has been checked by tracing the assertions, not by executing mutations.
The in-game check is filed in `docs/live-checks.md`, `vNEXT (Airborne and escape legs)`.

### Wrath and Righteousness: def up and fight on (v4.7.372, changed v4.7.512)

"When you would die, the power of Righteous Fire will allow you to restore yourself to full health and
instantly slay the non-boss denizen that defeated you" (1h cooldown).

**The user's rule, 2026-11-23, replaces "escape the room" (v4.7.372):** "with boon wrath and
righteousness and we die, we need to continue to attack if more than one denizen in there. We usually
turn off all systems." So `S.onRighteousFire(how)` -> `systemDefup(ataxia.settings.defences.current)`,
then `ataxiaBasher_attack()` when a denizen is still here. It does not disengage. `S.pursuedAt` and
`S._lastDisengageAt` are cleared and the one retreat is given back, so the ladder is free if the room
turns bad again: the next death is real for an hour.

**Detection.** The save's own line is CONFIRMED (the maintainer's paste, 2026-11-24,
`kb/raw/live/mnemosyne-righteous-fire-save_2026-11-24.txt`): "Fire surges about you, restoring you from
death's cold brink and bringing holy wrath down upon <name> in a brilliant conflagration." Trigger
`mnemosyne/115` (v4.7.518) matches its early phrase and calls `S.onRighteousFire("the fire line")`, which
drops a held death at once; it skips a save that the health jump ran in the last 3 s. The backstop is
`S._checkRighteousFire(hp)` at the top of `S.onVitals`:
`mnemWrathRighteousness`, `RF_COOLDOWN` 3600s since the last, denizens present, and health up by
`RF_JUMP` (45) points to `RF_FULL` (95%) or more in one prompt. It reads the game's own health
(`hppRawFresh`), not health minus the numbness debt.

**The death signal that may be the save (`S.deathHold`).** "You have been slain by" turns everything
off: `ataxiaBasher_onDeath` (triggers 407, the "player death" event) disables the basher and clears the
queue, and trigger `mnemosyne/007` reports the death and stops the sweep. Whether the game prints that
line at a save is NOT KNOWN. So while the boon can save us (`S._rfReady()`: the
boon is held and its hour is over), each of those handlers asks `S.deathHold(key, fn)` first and waits. After `RF_VERIFY` (1.5 s)
`S._resolveDeathHold()` judges by the state: ALIVE in the room we were slain in is the save (nothing is
turned off, and `S.onRighteousFire` runs if the detector has not run it); no health, or another room, is
a real death, and the held handlers run then. Not "at full health": we fight on during the hold. The
slain line of a save the detector already saw (in the last 3 s, and we are alive) is dropped with no
hold. The hold is session state (`ataxiaTemp.rfDeathHold`, `rfDeathHoldT`), because `S` is saved to
disk; a hold older than 3 s has lost its timer and is given up. A starburst (trigger 406) is a real death at once
(`S.deathIsReal`), and calls `ataxiaBasher_onDeath(true)`, which is never held.

**Open:** the order of the fire line and the slain line, and whether a slain line prints at all; what a boss kill does (the boon slays only a
non-boss); the boon "can echo (max 8)", and the code counts one save an hour.

### Senseless Flurry: numb before a never-walked door (v4.7.512)

User, 2026-11-23: "We should numb before entering a room, to save time. Waiting for a denizen to be in
room and then numbing gives them like 1 to 2 attacks to tank."

`M._exploreMove` asks `M._preNumb(dir)`. On a yes it sends two queue entries:
`queue addclear free stand;numb`, then `queue add free <dir>`. NUMB takes the equilibrium and a move
needs it, so one entry `numb;<dir>` would lose the move. The move timeout is 5 + `PRE_NUMB_WAIT` (3) s.
If that timeout finds us in the same room WITH a denizen, the move is not re-sent: a denizen walked in
while the move waited, the basher's round wiped the move, and a re-send would walk us out of the fight.
The room is decided again by the tick.

`M._preNumb` says yes when all of these hold: the door was never walked from this room (the same test
as the glance recon; a walked door leads to a cleared room); the glance did not name the room as lava
(`ataxiaTemp.mnemLavaPlan`); the move is not a swarm-tactics move, not a retry, and carries no raido or
hermit; and the keeper `ataxiaBasher_senselessFlurryNumb()` returns a numb (the boon, a Kaido stance or
Rain form, numbness down, its recovery over, the crowd gate, the 5 s attempt-hold, which this call arms).

**Why not "glance to see if a denizen is there"** (the user's other idea): the glance recon reads two
facts from the glanced prose, lava and "There are N greater elementals here."; it does not read
denizens from it. A never-walked door is the test that needs no new parser.

**Not covered:** numbness that is still up from the last fight is not renewed before the move (whether
NUMB can be sent while it is up is not known), so it can fade early in the next room. A denizen that
walks in during the wait and does NOT make the basher attack before the equilibrium returns is left
behind by the move, as with any move.

### The movement lock (v4.7.243)

> "If we tumble and then leap or walk in a direction it cancels the tumble." — user, 2026-08-10

A tumble is a **two-stage action spanning ~4 seconds** (`You begin to tumble agilely to the <dir>.` → `You tumble out of the room.`), and any other movement inside that window cancels it. Five of our own paths could send one, so movement is now **serialised**:

```lua
function S.moveLocked()
  return (ataxiaTemp and ataxiaTemp.tumbleDir ~= nil) or false
end
```

It reads state that already existed — `ataxiaTemp.tumbleDir`, armed by `S.onTumbleStart` and released by `S.onTumbleDone` (the game's own completion line via `misc_alerts/005`, or the `S.TUMBLE_CONFIRM` = 5s fallback) — so there is no second lifecycle to keep in sync.

Guarded sites: `_tacticalGo`, `_beginPull`'s arm-timeout fallback, `_maybePanic`, `_beginEscape`'s hover branch, `_beginReenter`'s wall branch, and in the explorer `_exploreMove`, `onIceSlip`, `onWallBlocked`.

**`S.onVitals` is the one that mattered.** A Roll Hide pull tumble leaves `S.state == "pulling"`, and the only early return in `onVitals` is the `recovering` one — so two seconds into a four-second tumble it fired `cq all` + `_beginEscape` → `stand;leap <dir>`, throwing away a tumble that was about to land. It is also the single path independent of every existing hold, which is what makes it valuable *and* dangerous.

`_maybeTincture` sits **outside** the lock, deliberately: healing is not movement, and mid-tumble at crash HP is when it is worth most.

Also cleared on `sysLoadEvent` alongside `escapeMode` — both are timer-backed and the timers do not survive a reload.

### The tumble chain, and the line that says a tumble failed (v4.7.245)

> "Seems like tumble is a tad bit broken." — user, 2026-08-10

Live log: **four tumbles in nineteen seconds**, four rooms, while the Ablaze affix took ~1,200 per tick. HP 31% → 14% and stuck — *a recovery that keeps moving never recovers*. Two causes, neither of them the movement lock, which behaved correctly: these were **sequential** tumbles, not concurrent ones.

**Cause 1 — the mid-recovery tumble decided on a stale denizen list.** `M._roomHasDenizens()` reads `ataxia.denizensHere`, fed by gmcp `Char.Items`, which lags the room change. The recovery tick that fires *on arrival* therefore reads the room we just left. The arrival rooms in the log name no denizens at all ("Glowing pools of heat", "Upon a sluggish stream") — Roll Hide had shed the pursuers exactly as advertised, and we fled an empty room three times.

Same class as the v4.7.125 catch (airborne `Char.Items` reflects the sky, so a mob-filled ground room reads as clear), sign flipped. The explorer already carries a settle window for this; the swarm's recovery branch did not.

| Guard | Value | Why |
|---|---|---|
| `S.ARRIVE_SETTLE` | 1.5s from the tumble **resolving** (stamped in `onTumbleDone`) | inside it the tick is consumed and re-scheduled, not decided — the next look is at real data |
| `since >= 0` | — | a future-dated stamp cannot hold the settle open. Impossible on a monotonic clock, but the failure direction — a recovery tick that never decides again — is the one that hurts |

v4.7.245 also capped the chain at `S.RECOVER_TUMBLES` = 2 re-tumbles per recovery. v4.7.482 removed the re-tumble and the budget: each panic reset the budget, and the chain killed us. Company during a ground recovery now always hands back to the basher (see "One retreat, then we fight", below).

**Cause 2 — `You cease your tumbling.` was never wired to anything.** `misc_alerts/003` has printed a banner and sent `cq all` for a long time without ever telling the swarm. So a cancelled tumble was invisible to the only system that depends on tumbles landing: `ataxiaTemp.tumbleDir` stayed set until the `TUMBLE_CONFIRM` fallback expired — and since v4.7.243 made that state a **movement lock**, those were seconds in which nothing could move at all.

The log measures the cost: cancel at **11:40:41.115**, retry at **11:40:45.938**. Four and a half seconds at 14% HP in a burning room, waiting out a timer, while the line that said *this failed* was already on screen in a box.

`S.onTumbleCanceled()` retries immediately, sharing `S._tumbleRetry()` with the timer path so both honour `TUMBLE_RETRIES`. It is ordered **after** the trigger's existing `cq all` — that flush would otherwise wipe the retry it is about to queue — and is inert outside Mnemosyne and when no tumble is tracked, so the manual/PvP uses of the line are unaffected.

**A fallback timer is for when the game says NOTHING. When it names the failure, use it.**

### An escape waits for the equilibrium: nothing else may spend it (2026-11-30)

Two deaths of 2026-11-30, both Leviticus (Magi, v4.7.541) in the tower. Evidence:
`kb/raw/live/dyissan_swarm_death_2026-11-30.txt` (five Dyissans, 10:08) and
`kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt` (one Tsol'dasi mystic, 11:12). The figures are
OURS (the death logs).

**The Dyissan death.** 10:08:19.8 "DYING FAST -- 66% ... bound". A potash heal 0.5 s later read
93%, the rate no longer counted, and the intent to leave was gone. The swarm pulled; the pull's hit
was the tower stormhammer ("Equilibrium used: 4.69s"), and the mountjump out waited for it at
65 -> 49%. All five followed. At 10:08:27.3 the arrival DIAGNOSE (0.78 s) and the class-cure
heartbeat's raw `cast bloodboil` (3.12 s, `can(x)/003 ataxia_loadCureHeartbeat`) took the
equilibrium in the room we landed in. At 28.6 the last stand queued `touch shield`; at 28.75 the
panic tumble's `cq all` (Roll Hide, on the reckless exemption) deleted it. Slain at 30.2 with the
equilibrium still down. The bloodboil printed no line and wrote no decision row: `send(cmd, false)`
has no echo, and its `cure` record folded into a twin 67 minutes old (below).

**The Tsol'dasi death.** At 13% the last stand queued the shield (11:12:58.44). Blackout had just
gone, so `004_Aff_gains_losses` sent `curing predict disrupted`, SSC concentrated, and the game
answered "You are already concentrating on regaining equilibrium." twice. Trigger 348 hides that
line and sent `cq all;diagnose`: each `cq all` deleted the queued shield, and each DIAGNOSE spent
0.78 s. The shield never rose. (ALLIES, sent on the same blackout cure, used no equilibrium in this
log: no "Equilibrium used" line follows it.)

The rules, approved by the maintainer 2026-11-30 ("proceed with your recommendations"):

1. **Dying fast outlives one heal.** `S.onVitals` stamps `S._dyingFastAt` on every prompt the
   damage watchdog fires (009:3351). For `swarm.dyingFastMemory` seconds (default 8, 009:216)
   `S.dyingFastRecent()` (009:2335) is true, unless an escape started since (`S.escapeOn` stamps
   `S._leftAt`, 009:2077). Within it: no pull starts (the `onTick` pull gate, 009:3137, says
   "DYING FAST Xs ago -- no pull hit: the escape goes first"), `onVitals` still leaves, `S._dyingFast()`
   counts staying as lethal (009:2346), and the basher's danger level still disengages (basher/001:787).
2. **The pull's hit.** `S.pullHitPending()` (009:1340) is the decorator's own test. The Magi
   ladder's first rung is "pull hit" (basher/002:2991, `ataxiaBasher_magiPullHit` 002:3012). Since
   v4.7.545 (user, 2026-12-01) it is stormhammer at 3+ denizens with the mana, and the staffcast
   (1.56 s OURS) at 1-2 denizens or on low mana. Dying fast: no pull (point 1); the swarm leaves,
   heals to `returnAt`, and the next pull is the stormhammer. In v4.7.543 it was always the staffcast. Other classes are unchanged.
3. **Roll Hide (or Terror) first for a DYING FAST retreat.** `onVitals` hands a DYING FAST escape to
   `S._maybePanic(hp, true)` when the shed is ready (`shedOnRate`, 009:3471); the head reads "DYING
   FAST (66% hp)". The mountjump/leap stays the fallback. The shed is the same move as the panic: it
   spends the one retreat on its landing as the mountjump would, shares the 10 s panic cooldown, and
   the reckless, lethal and arms exemptions apply to it unchanged. It never replaces an escape of ours
   already under way (`S._escapeOwns`).
4. **Nothing spends the equilibrium while an escape waits.** One predicate,
   `ataxia_escapeOwnsEq(activeOnly)` (009:1873), returns the reason and a kind: `escape` (escape mode
   in the room it was armed in), `pull`, `tumble`, `retreat` (queued, not landed), `stand` (a
   last-stand shield queued and not up), then, unless `activeOnly`: `dying` (the memory) and `panic`
   (the panic floor with the shed ready). False while a recovery hover is up, while the kite runs,
   and with the swarm off. Who asks it: see `.claude/projects/basher/05-safety-systems.md`, "Nothing
   spends the equilibrium while an escape waits".
5. **One owner at the panic.** The basher's danger level asks the panic first (`S.panicFirst`,
   009:1839, from basher/001:774): a ready shed tumbles and the round waits, so no last stand starts
   behind it. When no shed is ready, a stand may start, and from then until its shield is up the
   stand owns the moment: `S._standOwnsMove()` (009:759) refuses the panic (`S.panicTumbleReady`,
   009:1723) and every other move of ours (`S._retreatBlock` 009:769, `_escapeRouteReady`,
   `_routeWhyNot`), because each opens with `cq all`. The losing path sends nothing and records a hold.

Tests: `src_new/tests/test_swarm_death_2026_11_30.lua` (cases a to g).

### One retreat, then we fight (v4.7.482)

> "We kept tumbling here from a room with 3 denizens into a room of 1 denizen. At this point. we should only tumble once. That is it. If there is a mob in that room. We have to kill it." — user, 2026-11-09

Live log (`kb/raw/live/mnemosyne-tumble-loop_2026-11-09.txt`): **seven retreats in 35 seconds** between the same two rooms, and a death. Three paths sent them, and none knew about the others: the panic tumble, the recovery re-tumble, and the escape ladder (the basher's disengage is the ladder too). Only the re-tumble had a budget, and each panic reset it.

Every ground retreat now reads one latch, `S.retreatSpentAt`.

| Question | Answer |
|---|---|
| When is it spent? | On the **landing**, in `S._noteLanding`. A refused leap or a lost tumble spends nothing. |
| What does it refuse, at any HP? (six exceptions: the reckless reveal, hidden health, a lethal hit, both arms out, the lock retreat's own disengage, and the start of a hit-and-run cycle, below) | The panic tumble (`_maybePanic`) and the DYING FAST shed (2026-11-30), the ground escape, the disengage (`S._retreatBlock`, which `_beginEscape`, `_escapeRouteReady`, `S.disengage` and both low-HP ladders read), and a new pull (the `onTick` pull gate). Since 2026-11-30 a queued last-stand shield refuses all of these too, exemption or not (above). |
| What stays allowed? | The outdoor recovery hover, the Seclusion fling, the lava escape (`M.onLava`) and a retry of the same tumble (`_tumbleRetry`). None is a walk into another room of the same fight. |
| What happens to a denizen in the landing room? | The normal basher fights it. |
| What gives it back? | The room is empty and `S._mayReturn()` holds (85% and cured), a recovery ends (healed, stalled or capped), a fit re-entry starts (`_beginReenter`), Righteous Fire, a reload (`S._restoreRetreat`). `S.onRipple` clears it for a new ripple or an explorer restart. |

**A Magi kites instead (v4.7.530).** Below the escape line a Magi in the tower does not take the ladder's one retreat: it casts, steps out on the cast line (outdoors it flies up instead, v4.7.531) and comes back (`mnemosyne/018`). The kite neither reads nor spends this latch; the pursuit, Prey, lethal and last-stand rules still stop it. See [08-magi-kite.md](08-magi-kite.md).

If the landing room empties and we are not fit, `S._recoverHere` heals there before the sweep moves on. Otherwise the sweep walks into the next room hurt, with no retreat left.

**The reckless reveal (v4.7.506).** "Once we cure recklessness and see our health is critical we need to leave." — user, 2026-11-20. Recklessness makes the prompt and GMCP read full health (`kb/afflictions/README.md`, "Recklessness hides our health"), so while it lasts no HP-gated escape can fire. The nightmare death (`kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt`) read 15696 HP until FITNESS cured it at 13:08:43:721 and the next prompt read 2743 (17%). The swarm then refused to leave: "LOW HP -- 17% -- NOT leaving: we already left one room". Now trigger `804_Recklessness_Cured` (`Prudence rules your psyche once again.`) stamps `ataxiaTemp.recklessCuredAt`. For 6 s after it, at critical health (`ataxiaBasher_lastStandCritical`: `escapeAt` % or `panicHp`), `S._recklessReveal` (`mnemosyne/009`:680) makes `S._spentRefuses` false, so the latch does not refuse ONE more ground retreat. `S._spendExemption` (009:765) uses it up in `_maybePanic` and `_beginEscape`. Pursued, Prey and the U-turn rule still refuse it. Tests: `test_swarm_tactics.lua`, the reckless-reveal cases.

**Hidden health (2026-12-04).** "We need to be more conservative because we cannot see our health." (the maintainer, 2026-12-04). Under the Bravado affix no cure ever reveals our health, so the reveal above never comes. While health is hidden, the decisions read an estimate (`basher/018_Hidden_Health.lua`; [the basher's safety doc](../basher/05-safety-systems.md), "Hidden health"). When that estimate is critical (`ataxiaBasher_lastStandCritical`), `S._spentExemption` returns `hidden`. That lifts the spent retreat ONCE per episode of hidden health. `S._spendExemption` uses it up and prints "HEALTH HIDDEN -- ...; leaving although we already left one room". Pursued, Prey and the U-turn rule still refuse it. The escape line is at least 50% while health is hidden (`S.escapeLine()`). This relaxes the user rule "One retreat, then we fight" (2026-11-09) by one retreat for each hidden episode, the same way v4.7.506 did. Tests: `test_hidden_health_2026_12_04.lua`.

**A lethal hit, and both arms out (v4.7.514).** From the oryx death (2026-11-24, not filed in `kb/raw/`): one retreat spent, the only door a U-turn, and an ochre-necked oryx whose charge is one attack of two `Health lost:` lines (1020 + 2502 = 3522, then 1328 + 2879 = 4207 into 4207 health). For 12 s our health sat below one charge while the swarm said "what is in this one we kill", and from 10:09:11 both arms were broken, so our weapon round was refused.

- **Lethal hit.** `S._lethalHit` (009:703) is true when the biggest single attack in THIS room within `S.LETHAL_HIT_MEMORY` (30 s) is at least our health (`ataxiaBasher_safeHp`, health minus the numbness debt). The record is `ataxiaBasher_biggestHitHere` (`basher/001`:921), fed by `ataxiaBasher_noteAttackHit` (001:901) from every `Health lost:` line (trigger 351): lines within 0.25 s of each other in the same gmcp room are one attack. It lifts the spent retreat AND the U-turn rule (`_retreatBlock`, 009:1827): the room we fled is not certain death, this one is.
- **Both arms out.** `S._armsOut` (009:722) reads `ataxiaBasher_weaponRefused` (001:945): the game's refusal "You cannot do that because both of your arms must be whole and unbound." (trigger 344 stamps `ataxiaTemp.armsRefusedAt`; not while only a transfix refused the round, v4.7.662 (broken arms are stamped, transfixed or not, by `ataxia_selfArmsOut`): the game prints the same line after "You are transfixed and cannot do that. You must writhe to escape." with both arms whole) within 10 s, and `ataxia_selfArmsOut()` still true. It lifts the spent retreat only; the U-turn still needs 85% and cured. A class with an arm-free attack (Psion, Pariah) never gets that refusal, so it is not forced out.
- **One reader.** `S._spentExemption` (009:748) returns, in this order, `player` (only while the player's ESCAPE starts its move, 2026-12-04, "The SAFE room and the player's ESCAPE"), `lock` (only inside the lock retreat's own disengage, 2026-12-01, below), `hitrun` (only while a hit-and-run cycle starts, 2026-12-01, "Hit and run where the denizens hit hard"), `reckless`, `lethal`, `arms`, then `hidden` (2026-12-04, above). **Why `hidden` is last** (review of 2026-12-04): `lethal` and `arms` hold as long as their cause does, and `hidden` is good ONCE per episode of hidden health, spent by `S._spendExemption`. Asked before them, a lethal hit or both arms out under hidden health spent the one hidden exemption on a retreat the others carried anyway, and the next retreat had nothing left once the lethal hit aged out. `reckless` is also used up and is still asked before `lethal` (pinned by `test_swarm_tactics.lua`; not changed). `S._spentRefuses` (009:784) is `spent and no exemption`, and `_retreatBlock`, `_maybePanic` and the `onTick` ladder gate all read it. `S._spendExemption(dir)` prints why a ground retreat starts on an exemption ("LETHAL HIT -- ...", "BOTH ARMS OUT -- ..."). Pursued and Prey still refuse every exemption.
- **The bound line.** While bound, `onVitals` asks `_retreatBlock()` and prints "bound -- and free we still stay: <reason>." when the free prompt would refuse, instead of promising to leave (009:2864).

Tests: `test_swarm_tactics.lua`, "v4.7.514 -- a lethal hit or a refused weapon lifts the spent retreat"; `test_basher_noflee.lua`, the v4.7.514 cases.

**The lock retreat: leave before the lock closes, heal, go back in (2026-12-01).** "Please try and leave the room when getting close to hard lock and true lock (before this). Heal up and then go back in." — user, 2026-12-01. The log (not filed in `kb/raw/`): Dyissan archers in the tower; at 91% health the prompt read `Locks: PRE-LOCK 2/3` (asthma, slickness) for 1.5 s, the swarm and the basher said "cannot leave this room -- we already left one room -- what is in this one we kill", and the next volley's anorexia made it `Locks: soft, hard`. Health never fell, so no HP-gated path could see the lock coming.

| Question | Answer |
|---|---|
| When? | Our lock stage `ataxia_lockStage()` (`can(x)/003`:287, the prompt's `Locks:` tests) is 1 or more: two of asthma / slickness (or bloodfire) / anorexia ("PRE-LOCK 2/3"), or a soft, hard or true lock already closed. A denizen is here and the swarm is idle. `S._lockStage` (009:728) reads it. |
| Who asks? | `S.onVitals` on every prompt: when no HP emergency is wanted (009:3620), and after the panic before the HP ladder (009:3696, quiet: the ladder speaks next). `S._maybeLockRetreat` (009:782). |
| How does it leave? | `S.disengage("LOCK: <stage>")` (009:2745): the validated back route (a pull: funnel, then the re-entry gate), or else a door into a room we cleared (`S._escapeLastResort` in lock mode, 009:2559: `_panicDir` rank 1 only, never unexplored, never lava). Every refusal of the disengage still refuses: bound, a queued last-stand shield, followed, Prey, the U-turn, no route, the 10 s disengage cooldown. Bad legs tumble (v4.7.513). |
| The one-retreat latch? | Lifted for this disengage only: `S._lockLeaving` is set around the call, and `S._spentExemption` reads it before every other kind but the player's ESCAPE (kind `lock`), so the lock retreat never uses up a reckless reveal. `S._spendExemption` prints "LOCK -- ...; leaving although we already left one room (the lock retreat, user 2026-12-01)". No other path gets it. |
| The way back | `S._lockReturn` remembers the room we left. `S._lockGoBack` (009:842) walks back through the door to it (`S._doorTo`, walked edges first) in state `reenter` once `S._mayReturn()` holds (85% and cured): at the end of the recovery that follows the landing (009:3094), when the landing room is empty and we are fit (009:3288), and when we land already fit (009:3194). A pull's own re-entry counts too. Arrival back prints "back in the room we left for the lock" (`S._noteLockTrip`, 009:760). Not cured at the recovery's stall or cap, a lava door or room, no known door, two lost moves, or 120 s (`S.LOCK_RETURN_MAX`): the way back is dropped, the line says why, and the sweep goes on. |
| The bound | At most `S.LOCK_RETREAT_MAX` (2) LANDED lock retreats out of one room per ripple (`S._lockRetreats`, counted on the landing, cleared by `S.onRipple`, 009:4010, and by `M.onRippleReset`, 008:640, the real ripple boundary: the tower reuses room numbers); a lost move spends nothing. None out of the landing room before we have gone back: that room is fought, the v4.7.482 rule ("this is where the last lock retreat landed"). Each refusal is echoed once per 5 s and recorded (`swarm`, `hold`, skip `lock retreat`). |
| Outdoors | The disengage hovers (v4.7.215): the recovery flies up in the room and lands there, so there is no way back to walk. A hover counts against the bound at once. |
| Not covered | The explorer off (the swarm does not run), a pull's funnel or a recovery under way (the state is not idle: recorded, not echoed), and the basher's own danger check, which can still print "DANGER: cannot leave this room -- we already left one room" on the prompt before our handler leaves. |

Tests: `test_swarm_tactics.lua`, "2026-12-01 -- the lock retreat: leave at PRE-LOCK, heal, go back in" (14 cases, the real `ataxia_lockStage` loaded in its own environment; each guard was broken back and a case failed).

**The escape bound: two stalled returns, then we fight (2026-12-07).** "we dont want a situation where we are being so defense that we cannot possibly kill the mob" (the maintainer). The escape ladder could leave a room, heal, and come back without end while the target regenerated ("tending his wounds") to full. Each way back in gives the one retreat back (`S._restoreRetreat`, called by `_lockGoBack`, `_hitRunGoIn`, `_beginReenter`, `_outGoBack`, the two ends of a recovery, the cleared room, Righteous Fire, and the reload). The pull cycle has `MAX_PULLS` and the lock retreat `LOCK_RETREAT_MAX`. This cycle had no bound, and outdoors `S._retreatBlock` answered before any latch was read. The review of the first version (2026-12-07, `docs/reviews/rca-escape-bound-2026-12-07.md`) found a refusal at critical health with no floor to catch us; the rows below are the fixed version.

| Question | Answer |
|---|---|
| Which leaving is counted? | An ESCAPE only. `S._noteEscape(room)` (009:993) arms the room (`S._expectReturn`, 009:980) and writes the retreat record (`S._noteRetreat`, 009:580). Its callers: the ground escape in `_beginEscape` (009:4233, so also every `S.disengage`: the basher's, the lock retreat's, the phial's) and the Roll Hide / Terror panic tumble (009:3532). The hover arms the room itself (009:4186). The Magi kite arms its fight room at each step out or fly when it was started for health (018:1003 `counted`, not for a kite started by the room's blows, `k.byRoom`, 018:641). NOT counted: a pull (`_beginPull`, 009:2891) and the hit and run's step out (009:1841) call `S._noteRetreat` alone. They hit on every visit and have their own bound (`MAX_PULLS` with `S._pullProgress`); counted, they armed this bound in the 4000+-hit rooms the hit and run is for (review finding C4). |
| What is an entry? | The next settled stand in an armed room, whatever brought us back: the escape's own return, a hover's landing, a walk of the sweep. `S._entryWatch` (009:1078) runs on every tick (009:4859) and every prompt (009:5529, above the hover's early return). It marks the armed rooms we are away from, or are above in the air. When we stand in one again, settled (`S.ARRIVE_SETTLE`, 1.5 s), on the ground and with a fresh reading, it judges the return ONCE and disarms the room: a later walk back is not judged until another escape arms it. In the room it also takes the baseline. A different target there (the old one died, or the basher took another) starts a new count. A return to an empty room starts a new count. A return with no fresh reading for `ENTRY_WAIT` (10 s) is not judged, says so ("... no fresh reading of the target since we came back for 10 s -- this return is not judged"), and disarms; the count stays. |
| What is measured? | `S._entryStall(cur, needFresh)` (009:1019). The target's id and hp% (`S._entryReading`, 009:970: `S._targetHp`, and only a target that is in this room) against the SERIES REFERENCE: the reading when the count last started (the baseline, the last progress, or a new target). A STALL is the same id not lower than the reference by `ESCAPE_PROGRESS_MIN` (5). Progress is hp at least 5 points under the reference, another id, or the target gone; the count goes back to 0 and the reference moves to that reading. So 60 -> 58 is a stall, and 80 -> 76 -> 72 is one stall and then progress (8 points under 80). The first version compared each entry with the previous one only, and called 80/76/72 two stalls: a steady one-blow chip armed the bound (review finding S2). The margin is our choice: about one of our blows. A cycle that `S._pullProgress` (009:1671) counts as progress (the hit and run's own comparator: fewer denizens, a greater gone, the target chipped) also starts the count again (`S._escapeBoundProgress`, 009:1001, called at 009:1680). |
| A fresh reading only | A return is judged only on a `gmcp.IRE.Target.Info` the game sent AFTER we arrived (`S._readingFresh`, 009:935), and on the health IN that message: `S._noteTargetInfo` (009:911) keeps its time, id and `hpperc` (`ataxiaTemp.targetInfoAt` / `targetInfoId` / `targetInfoHp`), and the judge reads that value when the id is our target's. The denizen state is copied from gmcp only on the prompt (`ataxia/010_Prompt_Running.lua:104`), so on the vitals event it can still hold the value we left the target at: 85% sent on our return read as the 50% we left, and a stall read as progress (review finding S3; the code path is confirmed, the game's timing is not). The handler is on the exact event (009:6158). `S._noteRoomArrival` (009:924) stamps each arrival: a new game room number, or a takeoff or landing (the hover renames the room), from the `gmcp.Room` handler (009:6148) and, as a backstop, from the watch. Until a fresh reading comes, the reading is unknown: no stall, no progress, and the count stays. |
| The bound | `ESCAPE_STALL_MAX` (2) stalled returns into one room this ripple: the next escape that room's fight would start is refused. `S._escapeBoundWhy()` (009:1158) is read by `S._retreatBlock` (009:2303) before its outdoor hover answer, by `S._routeWhyNot` (009:4150) and `S._escapeRouteReady` (009:4162) before theirs, and by the Magi kite before it starts (`K.wanted`, 018:592) and before each step out (`K.leaveNow`, 018:995: the kite ends, "NOT leaving -- the escape bound: ..."). So the hover is bounded too, and so are the basher's disengage and the last stand's question. We fight in place, as the pull and lock bounds do. The low-HP prompt says "NOT leaving: 2 stalled returns into room R this ripple: <name> (<id>) was at H% when we came back (F% when the count started) -- it healed while we were away, so we fight it here (the limit is 2)". The text holds no live value, so the basher's "DANGER: cannot leave this room -- ..." line, which prints again only when the reason changes, does not print every round (review finding C3). "it healed while we were away" only when the reading rose above the health we left it at (else above the last entry); otherwise "no progress since we came back" (review finding S5). The second stall prints and records "ESCAPE BOUND -- back in room R ...: the next escape from this room fights here instead." |
| Not bounded (the exemptions) | All read in `S._escapeBoundWhy` (009:1158). (1) The player's ESCAPE, an order (`outLeaving`). (2) The lock retreat (`S._lockLeaving`, set around its one `S.disengage`, 009:1295): it leaves at PRE-LOCK, before the lock closes, and has its own bound of 2 (`LOCK_RETREAT_MAX`), which still refuses in a bounded room. The first version refused it (review finding S1). (3) The Seasone phial disengage: `S.disengagePhial` (009:4362) sets the file local `phialLeaving` around its one `S.disengage`, and `M.onSeasonePhials` (004:1432) calls it. A repeat burst is a truelock one tattoo cannot answer twice. A refused phial disengage now prints the disengage's own reason ("PHIAL BURST #n -- NOT LEAVING: <reason>"), never "NO ESCAPE ROUTE" for every refusal (review finding C2). (4) A lethal hit here (`S._lethalHit`) and both arms out (`S._armsOut`): the causes that lift the one-retreat latch (review finding C1). (5) DYING FAST: the damage watchdog (`ataxiaBasher_isDamageRateExtreme`) or its memory (`S.dyingFastRecent`). (6) NO FLOOR: at or under the escape line, or raw health at the panic floor (`ataxiaBasher_lastStandCritical`, the stand's own test), when neither floor can act (`S._escapeFloorWhyNot`, 009:1130): no Roll Hide / Terror (or `mnem swarm panic off`), and no last stand: Bravado, Rimewrought, a shield breaker here, hits passed our shield in this room, prone on a bad leg, `bash laststand off`. Without this the first version refused the escape at 21% under Rimewrought and the basher attacked to death (review finding S1, CRITICAL). It reads the floor's gates directly; `ataxiaBasher_lastStandWanted` asks `S._escapeRouteReady`, which asks the bound. The Roll Hide panic tumble, the last stand and the Seclusion fling (`S._maybeSeclusion`, 009:3696, run first on every prompt at 009:5549: it heals and leaves at the panic floor, reads no bound and arms no room) are not bounded: they are the floor. The fly-kite's conversion into a hover (`S.flying`) is next door, not in the fight room. Each exempt escape's return still counts. |
| Reset | A new ripple: `S.onRipple` (009:5998), `M.onRippleReset` (008:1047), and the state's own ripple key. The target's death, another target in the room, progress, or the hit and run's progress. NOT the escape's own room change. |
| State | `ataxiaTemp.escapeBound` (`S._escapeBoundState`, 009:947), `ataxiaTemp.targetInfoAt` / `targetInfoId` / `targetInfoHp`, `ataxiaTemp.roomArrival`, and the handler id `ataxiaTemp.mnemTargetInfoH`, not `S`. `S` is `ataxia.mnemosyne.swarm`, which is saved to disk (`ataxia_saveSettings` saves all of `ataxia`, and the load's `deepMerge` writes each saved scalar over the code's). The limits are file locals (009:901: `ESCAPE_STALL_MAX` 2, `ESCAPE_PROGRESS_MIN` 5, `ENTRY_WAIT` 10; read them with `S.escapeBoundLimits()`): as `S.X = S.X or 2` the first save froze the number on the profile, and a later change never reached it. The old saved fields `S.ESCAPE_STALL_MAX`, `S.ESCAPE_PROGRESS_MIN`, `S.ENTRY_WAIT` and `S._targetInfoH` are set to nil at load and never read; the old handler id is cleared, never killed, because after a load it is an earlier session's number (review finding S6). |

Known limits: (a) A target change resets the count (009:1115, and the bound reads only while the counted target is our target here, 009:1167), so a room whose basher swaps targets between returns is never bounded; kept on purpose (review finding S4). (b) The first escape out of a room is judged only against a baseline taken in the room. If an escape left within 1.5 s of arriving, its first return becomes the baseline, and one more cycle runs before the bound. (c) UNVERIFIED: whether the game sends `gmcp.IRE.Target.Info` again when we come back, before the target is hit. If it does not, the first fresh reading is the one after our first blow, and every entry is measured about one blow in; the 5-point margin absorbs one ordinary blow. A return with no fresh reading in 10 s is not judged. (d) With no floor at critical health the bound stands down, so a regen loop can still run in a Bravado or Rimewrought room, or against a shield breaker: a loop is the price of not dying there. (e) The Seclusion fling does not count as a floor: when it is ready and nothing else is, the bound still stands down.
Tests: `test_escape_bound_2026_12_07.lua` (47 cases: the comparator, its margin and its series reference, the real ladder indoors through `_beginReenter` and outdoors through the hover's landing, a return with no fresh reading, the Target.Info value, the lock retreat's exemption and its own bound, a test per floor gate, dying fast, a lethal hit, both arms out, the room change, the target's death, the ripple, the player's ESCAPE, the hit and run not counted and its progress, the Magi kite, the phial disengage through the real `M.onSeasonePhials`, the saved fields; the S1 and S2 fixes were broken back and their cases failed).

**Known cost, accepted by the rule:** an unkillable hazard or a strong denizen in the landing room can kill us. There is no config switch. Since v4.7.486 the basher's last stand (below) shields at critical health when no retreat is left.

Three guards came with it:

- **`S._retreatInFlight()`.** A free-queued panic tumble can wait up to 5.5 s for balance, and we are still in the old room. Until it lands, or for at most `S.TUMBLE_ARM` (8 s), the recovery holds, because a hand-back lets the next attack's `queue addclearfull` wipe the tumble.
- **`noLadder` in `onTick`.** With the latch spent and no hover possible, the tick skips the low-HP branch. An early return there would skip the `pulling` and `funnel` branches that heal where an escape lands.
- **False landings.** `_noteRetreat` sits below the `MAX_PULLS` refusal in `_beginPull`, and `S._forgetUnlandedRetreat()` drops the record of a retreat that never left. Otherwise the next walk of the sweep reads as its landing.

`S.reset` does not touch the latch, because the panic and the ladder both reset on their way out.

**The landing is recorded by whoever asks first (v4.7.483).** "We tumble out, successfully and then tumble back IN????" — user, 2026-11-09 (`kb/raw/live/mnemosyne-tumble-back-in_2026-11-09.txt`). A landing's GMCP comes before its text. `gmcp.Room.Info` moves the map and lifts escape mode, then the basher's `gmcp.Char.Vitals` handler (registered before ours) can call `S.disengage`. When only `_checkPursuit` armed the latch, that disengage read it unarmed, its `S.reset` released the move lock, and its `_noteRetreat` wrote over the record of the tumble that had just landed. Our own `onVitals` then saw no landing and the panic tumbled back in. `S._noteLanding()` now does the recording, and `_retreatSpent`, `_noteRetreat`, `_forgetUnlandedRetreat` and `_checkPursuit` call it first. `S.disengage` also returns true while `S.moveLocked()`, and `S.onTumbleStart` restarts the record's 15 s "never left" clock.

### Prey blocks every ground retreat; the last stand shields (v4.7.486)

From a death (`kb/raw/live/mnemosyne-tashla-prey_2026-11-10.txt`, the profile still on v4.7.478):
the DYING FAST leap at 70% went into a room with a blood pool. Under **Prey** both tash'la arrived
0.6 s later, and under **Sanguine Restoration** the pool healed them twice. The U-turn rule then
refused the way back, and the only action left at 28% and 15% health was another attack. Facts and
lines: `kb/mechanics/mnemosyne-affixes.md`.

- **Prey.** `S._preyTracks()` (009:574) is true when this RIPPLE's affix list holds `Prey` (the whole
  name, case-blind) and neither Roll Hide nor Terror of the Skies is held. `S._retreatBlock` (009:589)
  then answers "Prey -- every denizen tracks a retreat, so we fight here", so the ground escape, the
  disengage and both low-HP ladders stay in the room, with nothing torn down (the v4.7.314 rule).
  The outdoor hover is not a ground retreat and still flies. Pulls are not affected.
- **The boons that cancel Prey (v4.7.581).** User, 2026-12-03: "Prey is canceled out by specific boons like roll hide,
  maklak's promise, etc." The boon works only with its own move, so the escape under Prey uses that move:

  | Boon | The escape (`S._beginEscape`) | It stays when |
  |---|---|---|
  | Roll Hide | a TUMBLE (`S.moveVerb`; before, the ladder leapt, which trackers follow) | never on Prey |
  | Terror of the Skies | the ordinary jump: any move sheds | a boss is here |
  | Maklak's Promise | mode `wall`: `point <bracers> <back>`, then a leap over it (`S._escapeWall`, `S._tacticalGo`) | a boss is here, a leg is broken (no leap), the room is icy, no bracers of frost, or no checked way back. The refusal line names the reason |

  Without Prey the escape is the bare jump, as before. If they follow through the wall, `S._pursued` refuses the next one.
- **The last stand** lives in the basher (`ataxiaBasher_lastStand`, basher/001:850): in a
  no-flee area, at `escapeAt` or `panicHp`, with `S._escapeRouteReady()` false, it sends
  `cq all` and `touch shield` (and, when prone, a queued stand: TOUCH SHIELD needs us standing,
  v4.7.521) even though `canShield()` says no, and holds every round from that
  send until 70% health (v4.7.490; before it, the next attack round deleted the queued shield;
  since v4.7.519, in a room of shield-safe denizens, until 85% and cured).
  Two sends with no shield end it, with a 10 s cooldown. Prone on a bad leg no stand starts, and
  one whose shield is not up ends, because the stand is refused (v4.7.521). A
  denizen that breaks the shield is learned and never trusted again. Full rules:
  `.claude/projects/basher/05-safety-systems.md`, "The last stand".

Not built (the user's choice, 2026-11-10): recording blood-pool rooms and keeping retreats out of them.

### A room of shield-safe denizens gets the shield, not the retreat (v4.7.519)

The maintainer (2026-11-24): "there are some mobs who cannot break shields... this has to be tracked
so we know when to touch shield instead of running". In the log
(`kb/raw/live/mnemosyne-shield-safe-mobs_2026-11-24.txt`) a savage boar and a fearsome lion only ever
hit our shield, and the stand let go at 72%.

- **The ladder asks first.** `S.onVitals` (009:3099), once it wants an escape or a panic (HP at
  `escapeAt`, `panicHp`, or the damage watchdog) and past the emergency cooldown, calls
  `ataxiaBasher_safeStandBegin(hp, cause)` (basher/001:1265) under `pcall`, ahead of the bound wait,
  the Roll Hide panic and the retreat. On true (every hostile denizen here is shield-safe and the
  shield can go up) it prints `<LOW HP|DYING FAST> -- <hp>% -- NOT leaving: every denizen here is
  shield-safe (<names>) -- shielding instead.` once per 5 s (`S._sayOnce("shieldsafe")`) and returns:
  nothing is reset and no move is sent. On false, or an error, the ladder runs exactly as before.
  Prone on a bad leg it returns false ("prone on a bad leg: the stand is refused, so no shield"),
  and ends a shield-safe stand whose shield is not up, so the ladder tumbles (v4.7.521).
- **The basher holds it.** The stand is the basher's last stand with `ataxiaTemp.lastStandSafe`: it
  holds every round until the explorer's return gate (`S._mayReturn()`: `returnAt` 85% and cured), up
  to 120 s, and ends at once (back to this ladder) when an unsafe denizen comes in or a hit passes the
  shield while a retreat is open. Rules, the saved record and its limits:
  `.claude/projects/basher/05-safety-systems.md`, "Shield-safe denizens".
- Under Prey nothing changes in the ladder (the retreat is refused anyway); the old last stand now
  holds to the same return gate when the room is shield-safe, instead of letting go at 70%.

Tests: `test_swarm_tactics.lua`, "the low-HP ladder asks for a shield-safe stand before it retreats"
(a spy for the basher function); the real function in `test_shield_safe.lua`.

### Hit and run where the denizens hit hard (2026-12-01)

> "Starting around level 30 (wades), the denizens start hitting very hard depending on your boons, when we see that it is better to do hit and run tactics. Hit, run, heal quickly, go back in hit, run, heal. Time for one sip and go back in." — user, 2026-12-01. The bar: "I mean 4K a hit here."

The screenshot behind the bar (OURS, 2026-12-01, `kb/raw/live/fire_elemental_hit_2026-12-01.txt`): "As a lesser fire elemental flares brightly, the area is blanketed with a thick cloud of ash and smoke, making it hard to breathe and causing your eyes to water." then `Health lost: 2364 (fire).` and `Health lost: 2631 (asphyxiation).`: one attack of 4995. Our maximum health is about 9-11K (OURS: the lava log of 2026-08-11 read 10,939, the Tsol'dasi death of 2026-11-30 read 9,400; not a figure the maintainer gave), so 4000 is about 35-45% of it, OURS.

The code: `S._maybeHitRun` (`mnemosyne/009`:997) and its helpers (009:890-1110), settings in `S._cfg()` (009:218), the command `mnem swarm hitrun [on|off|now|from <wade>|hit <health>|rate <pct>]` (`mnemosyne/003`:420). Since 2026-12-04 a room is also hard by the room rate, at any wade, and by the player's press ("The player's HIT AND RUN and the room rate", below); `S._hitRunWhy` (009:1625) is the one reader of the three.

| Question | Answer |
|---|---|
| When does it start? | The explorer and swarm tactics on, the swarm idle, a denizen here, from wade `swarm.hitRunFrom` (30), and one attack in this room in the last `S.HIT_RUN_MEMORY` (30 s) took `swarm.hitRunHit` (4000) health or more (`S._hitRunApplies`, 009:936). One attack is the sum of its `Health lost:` lines (`ataxiaBasher_biggestHitHere`, `basher/001`:1627: lines within 0.25 s in one gmcp room). Asked by `onTick`'s assess at any denizen count (009:3609), by `S.onVitals` on every prompt that wants no emergency (009:3911), and by the dying-fast alarm (below). |
| Why this rule? | "Depending on your boons": the wade alone does not say a room is dangerous, the damage we take does. The record already feeds the lethal-hit rule (v4.7.514) and the Magi stands, so the cycle reads what is already measured. The threshold is absolute health, not a percentage, because the user named a number. Two separate 2500 attacks do not qualify; one 3500 attack does not. |
| The cycle | **Hit**: the next attack round carries the step out (`S.decorate`, `queue addclear free lvmove`), exactly as a pull (`S._beginPull`, 009:1664, prints "HIT AND RUN -- ..."). **Run**: into the room we came from (`_backDir`), only when it is rank 1 (cleared: never unexplored, never lava) and not a U-turn unless `S._mayReturn()`. A crowded indoor room with icewall on walls the door and leaps it, as any pull. **Heal**: in the funnel room, one health sip ("The elixir heals and soothes you.", `ataxiaTemp.healthSipAt`, `balances/002`), or one Hot Springs heal (`ataxiaTemp.hotSpringsHealAt`, `magi_offense_tracking/033`), or one sip clock (`S.HIT_RUN_SIP_CLOCK` 4.4 s, the ALL LOGS median in `kb/mechanics/foundations.md`) with neither, counted from the landing (009:1873). **Back in** (`S._beginReenter`, 009:1926; `S._hitRunReady`, 009:1082): that one heal, no lock forming, health above the escape line and the panic floor, and no attack of the last 30 s (any room) as big as our health (`ataxiaBasher_safeHp`): one blow in there must not kill. Not the ordinary 85%-and-cured bar. **Back in carries the hit and the step out** (2026-12-01, below: "In, hit, out"); without a recorded hit, back in the room the assess starts the next cycle while the hits stay hard. |
| Out first, no hit | When the next blow kills (`S._lethalHit`, 009:628) or we are dying fast and have not left since (`S.dyingFastRecent`, 009:2805): the step out goes at once with `cq all`, no attack round (`S._pullNoSwing(why, true)`, 009:1720). The user's v4.7.545 rule: "if we are dying fast, we should leave, heal up and then stormhammer once and run out of the room again". |
| The one-retreat latch (v4.7.482) | Not refused: an exemption of its own kind, `hitrun`, read by `S._spentExemption` (009:757) only while one cycle starts (`S._hitRunLeaving`, set around the call), as the lock retreat's. `S._spendExemption` (009:790) prints "HIT AND RUN -- ...; stepping out although we already left one room (hit and run, user 2026-12-01)". No other path gets it, and each re-entry gives the retreat back as every re-entry does. |
| Refusals, said and recorded | It does not start, and says why once per 5 s (`S._sayOnce("hitrun-<key>")`, decision `hold`, skip `hit and run`), on: lava; a last stand or a shield-safe stand owning the room; bound; followed (pursued) with no boon that sheds or blocks followers (2026-12-01, below); Prey; no cleared room behind us; a back door that is not rank 1; a U-turn not yet allowed. It stays quiet (recorded only) where another owner speaks: the escape line or the panic floor, the swarm not idle, a lock forming, the Magi kite or the Magi reflection stand active, a tumble or retreat in flight, a room already given up (`noTactics`). Then we fight on. |
| What ends it | The room clear. The hits no longer hard (no attack that big in 30 s). The escape line or the panic floor (the ladder, the panic and the last stand own those). A lock forming (the lock retreat owns it). Followers WITHOUT a shedding boon: the funnel fights them, as for any pull, and a swarm that followed (`S._pursued`) refuses the next cycle; with Roll Hide, Terror of the Skies or Maklak's Promise (walled) they do not end it (below). `MAX_PULLS` (3) cycles with no progress, then `noTactics` and the room is fought in place (progress, a kill or a chip on the target, refunds the budget). No heal and safe way back within `S.HIT_RUN_WAIT_MAX` (12 s) next door: "hit and run ends here", and the ordinary re-entry (85% and cured) decides. A new ripple (`S.onRipple` -> `S.reset`), a reload (`S._hitRun` is cleared at load, 009:135), `mnem swarm hitrun off`. |

**The dying-fast alarm is the cycle's in its room.** One hard hit trips the damage watchdog by itself: `ataxiaBasher_isDamageRateExtreme` (`basher/001`:653) divides by at least `ataxiaBasher_dmgMinSpan` (3 s, 001:547), so 4995 reads 1665 a second, and 9,400 health lasts 5.6 s at that rate, under `dangerTTL` 6 s (001:657). Left alone, the basher's danger level would disengage, or the ladder would retreat to 85% and cured, on every hard hit: the opposite of "time for one sip". So, above the escape line and the panic floor, `S.hitRunOwnsAlarm` (009:1063) takes the alarm: a cycle already stepping out keeps stepping out (a hit not yet sent is dropped, out first), and an idle room starts a cycle with no hit. Two callers: the basher's danger level, before the panic and the disengage (`basher/001`:773, returns `wait` with decision `danger` / `hit and run`), and `S.onVitals` after the emergency cooldown and before the Roll Hide shed (009:3983). The back-in gate does not read the watchdog: it would still read the hit that made us leave.

**Precedence** (first that acts wins):

| Order | Owner | Over the hit and run when |
|---|---|---|
| 1 | Righteous Fire, a recovery under way, the tincture, the movement lock, Seclusion | always (the swarm is not idle, or `onVitals` returns earlier) |
| 2 | The Magi kite (`018`) and the Magi reflection stand (`017`) | while active: the cycle refuses quietly |
| 3 | The escape line (`escapeAt`) and the panic floor (`panicHp`): the shield-safe stand, the reflection stand, the kite start, the bound wait, the Roll Hide panic, the lock retreat, the HP ladder, the last stand | always: the cycle never acts at ladder health, and a cycle next door ends at it |
| 4 | The lock retreat (2026-12-01, above) | a lock forming (stage 1+): the cycle refuses and the lock retreat leaves |
| 5 | **The hit and run** | the dying-fast alarm above the escape line, and every quiet prompt and tick in a hard-hitting room |
| 6 | The Roll Hide shed on DYING FAST, the ladder on the alarm | only when the cycle refused the alarm (it says why) |

**Bound.** At most `MAX_PULLS` (3) unproductive cycles per room; at most 12 s next door per cycle; the latch exemption lives only while a cycle starts; every start, wait, end and refusal echoes (throttled) and records a decision row (`.claude/projects/decision-log/README.md`).

#### Followers and the boons that shed them (2026-12-01)

> "Denizens can follow us out, but if we have specific boons it will work out well. Roll Hide, Maklak's Promise, etc." — user, 2026-12-01.

`S._hitRunShedBy(noWall)` (009:2355) names the boon whose step out sheds or blocks the followers, or nil. With one, a swarm that followed a retreat (`S._pursued`) no longer refuses the cycle (`S._hitRunRefusal`, 009:968); without one, today's rule stands (v4.7.370: it fights here). The cycle's start row says it: "followers: <boon> sheds them".

| Boon | What the step out does | Followers |
|---|---|---|
| Terror of the Skies (dragon, `mnemTerrorSkies`) | a plain step (`S._shedCmd`) | shed, except the ripple's boss (`S._bossHere`) |
| Roll Hide (`mnemRollHide`) | a tumble (`S._escapeCmds`, ~4 s) | shed |
| Maklak's Promise (`mnemMaklaksPromise`, 2026-12-01) | the swarm's wall mode at ANY count, indoors or out (`S._maklakWallable`, 009:2344): `point <bracersId> <long back>`, then a leap over our own wall; later cycles leap only | impeded by the wall, except a boss (`S._maklakWalls`, 009:2338) |

**What Maklak's Promise is.** The boon's text: "Non-boss denizens can now be impeded by icewalls." (`mnemosyne/010_Boon_Seed.lua:215`; no game line of it is captured in `kb/`, and `kb/classes/abadmin.json` has only Glaciate's "A doom of Maklak's make."). It does nothing by itself: it makes OUR icewall a barrier instead of a pace (above, "Without Maklak's Promise denizens WALK THROUGH icewalls"). The wall is the Bracers of Frost (`swarm.bracersId`, default `bracers417868`), an item: any class that holds them. The Magi also has `CAST ICEWALL <direction>` (`kb/classes/magi.md`, BASE 3.00 s of equilibrium); the code does not use it. Latched like the other boons: `M.BOON_FLAGS` (`mnemosyne/004`:1479) from the BOON CLAIM and the BOONS list rows, cleared at run start and end. Not yet observed in a fight: whether the wall holds with the boon, and whether the bracers' wall rises outdoors.

**Not covered.** Out first (no hit) raises no new wall (the `point` costs a balance in the room), so Maklak sheds nobody then unless a wall already stands, and a followed swarm still refuses. Under Prey the same three boons let the step out go (v4.7.581, `S._hitRunShedBy`). A follower that comes anyway (a boss, a broken wall) is fought in the funnel, as before. A hit-and-run funnel waits `FOLLOW_WINDOW` (2 s) even behind a wall, not `WALL_WINDOW` (8 s): `S._funnelWindow` (009:2144), "time for one sip".

#### In, hit, out: the way back in carries the hit (2026-12-01)

> "Our hit lands first if you queue it like this, go directional;hit;go back out. However we have to monitor the go back out because we might get paralysed, entangled, etc. So we may have to keep trying to go out." — user, 2026-12-01.

`S._hitRunGoIn` (009:1275), called by `S._beginReenter` once the one heal is in (`S._hitRunReady`), sends ONE free-queue entry by the chain alias (v4.7.515):

```
cq all
setalias lvmove stand/<in>/<hit>/stand/<out>
queue addclear free lvmove
```

| Piece | What it is |
|---|---|
| `<in>` | the plain step (the user's "go directional"); `leap` (mountjump mounted) over our own wall on that edge; on a re-send, `S.moveVerb` (a leap). A tumble (ice, both legs out) is never followed in one entry (a move after it cancels it, v4.7.243): then the old way |
| `<hit>` | the class's part of the round that carried the last cycle's hit: `ataxiaBasher_assembleAttack` passes it to `S.decorate(command, sep, classCmd)` (`basher/001`:2463, 009:2063), which keeps it with its target id and the denizen ids here. For the Magi it includes the wield rule (`wield left .../wield right .../staff cast horripilation at <id>`) |
| `<out>` | `S._escapeCmds()`, the pull's own step out (plain; a leap over our wall; Roll Hide's tumble; both legs out, a tumble) |
| `activate bloodshield` | NOT a piece of the alias (v4.7.550): it costs equilibrium (0.78 s OURS), so it held every piece behind it. When a Blood Maiden charge is ready (`ataxiaBasher_bloodshieldReady`) `S._hitRunSendInHit` sends it alone after `cq all` and the `setalias`, before `queue addclear free lvmove`; the `free` entry waits for that equilibrium |

**Why the order holds.** Mudlet splits `;`, so a `;` chain would queue the first command and send the rest at once (AGENTS.md, "A `;` chain is NOT one queue entry"): the step out would go first. Inside the alias the game runs the pieces in order when the entry fires (balance, equilibrium, not bound). The hit goes on arrival; it takes the balance, so the `stand` and the step out behind it are refused and HELD by the game until balance returns (`kb/mechanics/balance-and-queueing.md`, "An off-balance spender inside an alias is refused and then HELD"). UNVERIFIED in a live fight: that a plain step costs no balance (the user's own order says the hit lands first), and how a held leap behaves after a leap in.

**Nothing wipes it.** The swarm hold (`HOLD_TIMEOUT`, 8 s) from the send, re-armed on arrival, until we land next door (`S._enterFunnel` clears it); escape mode in each room. A held command survives `queue addclear`, not CLEARQUEUE ALL (same kb section).

**Keep trying to get out** is the pull's own machinery, armed on arrival (`S._hitRunArrived`, 009:1330; called from the gmcp room handler, every prompt and every tick, whichever sees the room first):

| Failure | What happens | Bound |
|---|---|---|
| Paralysed, webbed, entangled, transfixed, impaled, bound; stunned; asleep | the move watch waits (`S._moveAble`) and says once per reason "move s held -- bound (paralysis); re-sending the moment we can move" (decision `hold`, skip `move`, `S._checkMoveWatch` 009:1826); 1.0 s after we can move with no room change, `S._tacticalGo(back)`: `cq all`, `stand/leap s` (a tumble on a bad leg, v4.7.513) | `S.MOVE_RESENDS` (2) re-sends per watch; a watch lasts `S.MOVE_WATCH_MAX` (12 s) from its last send |
| "You are too tangled up to do that." (trigger `mnemosyne/107`) | `S.onMoveRefusedBound` parks the step out, `S._resendWhenFree` re-sends it on the first free prompt | `S.BOUND_PENDING` (12 s) |
| Prone | `stand` precedes the step out in the entry and in every re-send | - |
| The move never lands (stupidity ate it, a slip) | the explorer's timeout (`HOLD_TIMEOUT`) -> `S.onMoveFailed` re-sends it | `S.PULL_RETRIES` (2) |
| All of these spent | "pull move lost -- reassessing": the room's assess decides (a new cycle against `MAX_PULLS`, or the ladder at its health) | - |

Why bounded: a move that cannot go after these is not going to go by repeating it; the ladder, the last stand and the panic own the health below the escape line in any case. The paralysis refusal lines (`You are paralysed and unable to do that.`, `You are paralysed and cannot do that.`, 45 each in `kb/raw`) are not wired: which one answers a MOVE is not captured, and the watch does not need them (it reads the affliction).

**The entry never took us in** (the explorer's timeout, or `HOLD_TIMEOUT` with no arrival seen): `S._hitRunInLost` (009:1356) refunds the cycle and the funnel decides again, said ("in, hit, out lost"). Twice lost: the old way.

**The old way** (the plain step back in; the assess inside starts the next cycle) when: no hit was recorded (the last cycle left without one); the hit's target was not in the room when we left, or the basher's target changed; no attack of the bar in 30 s (the hits are no longer hard); the step in is a tumble; the door the step out names from next door leads to a room that is not cleared or is lava (if the step in fails, the step out runs from there); the entry cannot be one alias (`/`, `%`, `{`, over 138 characters); the entry was lost twice. Each is a `hold` row, skip `in, hit, out`. The cycle budget is the pull's: each entry counts one against `MAX_PULLS`, and progress seen on arrival (`S._pullProgress`, 009:1174) refunds it.

#### The bloodshield (2026-12-01)

> "Try reflections and stand, but if we are taking too much damage (they attack faster than our reflections) you can also try activate bloodshield (any class it is a talisman we have)." — user, 2026-12-01.

The Blood Maiden cloak's one charge (`bmc` on) is also spent when the next blow is big: in a hit-and-run room (the basher's shield round, when no pull waits) and on the way back in (sent alone just before the entry above, never inside it). It costs equilibrium, 0.78 s OURS (`kb/defences/README.md`, "Bloodshield"), so since v4.7.550 it never sits in front of a command. UNVERIFIED: that a bloodshield raised next door survives the step in (no capture). Rules: `.claude/projects/basher/05-safety-systems.md`, "Blood Maiden Cloak".

**Risks, not settled by a log.** With Roll Hide the Roll Hide panic still owns the health floor. If the denizens always land their blow before ours on the way back in, cycles make no progress and `MAX_PULLS` ends them. For a Magi alone with one denizen the reflection stand and the kite own the room; their "exposed" wait is stricter than one sip. Dementia room numbers are the map's keys, as in the swarm.

Tests: `src_new/tests/test_hit_and_run_2026_12_01.lua` (50 cases: the real trigger 351 and the real sip trigger, the real basher round and danger level, `S.onVitals`, the real chain alias; every guard broken back). The Maklak flag: `test_mnemosyne.lua`, "Maklak's Promise latches through the boon registry".

### The player's HIT AND RUN and the room rate (2026-12-04)

> "Could be automatic too..." -- the maintainer, 2026-12-04, asking for a HIT AND RUN button.

**Why a room is fought hit and run** is answered by `S._hitRunWhy()` (009:1734), side-effect-free, in this order: the player's press (`S.hitRunForced`, 009:1704), the big hit (`S._hitRunApplies`, unchanged, because the basher's bloodshield reads it alone: `basher/001`:2823), the room rate (`S._roomRateHard`, 009:1672). `S._maybeHitRun` prints its answer ("HIT AND RUN -- this room took 34% of our health in 6 s, ..."), and the next door asks `S._hitRunStill` (009:1750) whether the cycle still holds.

**The press** (`S.hitRunToggle`, 009:1762; the map's HIT AND RUN button; `mnem swarm hitrun now`). This room is fought hit and run at any wade, whatever the hits, also with `mnem swarm hitrun off`. Every other refusal of the cycle still refuses and is said (the escape line, a lock forming, Prey, no way back). Refused and said: swarm tactics off, no room on the map, no denizen here. A second press ends it; so does leaving the room for good (not the cycle's own step out: its swarm room is still the pressed room) and a new ripple (`S._hitRunForceCheck`, 009:1714, on every prompt and `gmcp.Room.Info`). Session state: `ataxiaTemp.mnemHitRunForce = { room, ripple, at }`.

**The room rate** (`S.noteRoomHit`, 009:1628, called by trigger 351 "Health Lost By Type" for every `Health lost:` line with the amount and the damage type). The order of its questions:

1. **The Blazing inferno's tick is not a room hit** (009:1636). "The roaring inferno engulfs you as you fight to find a way out." (trigger 049; `basher/018` `ataxia_hiddenHpInferno` stamps `ataxiaTemp.infernoLineAt`) is followed by its own `Health lost: N (fire).` row (`kb/raw/live/blind_empty_room_surge_2026-12-03.txt` rows 21-22; `kb/raw/live/vampire_death_2026-12-03.txt` rows 23 and 25, with our own echo between). The first fire row (or a row with no type) within 0.5 s of the inferno line (`INFERNO_LINK`) is the inferno's, once per inferno line (`ataxiaTemp.mnemInfernoTaken`). **Why:** the line before that row (the inferno's, or our echo) names nobody, so with exactly one denizen in the room the tick was laid on that denizen (the vampire room had two at row 25, and there the row was already refused). The affix cost us 72,305 health in ripple 44 and follows us next door, so it is no reason to step out.
2. **Whose hit** (`S._roomHitSource`, 009:1591). The hit counts when the attack line before it (`ataxiaBasher_attackLineBefore`, `basher/001`:1871) names a hostile denizen of the room (its key or the last word of it, 4+ letters), or when the room holds exactly one denizen and the line is not a known hazard. A line seen with NO denizen in the room is a hazard (digits masked).
3. **A hazard is learned only after the room has settled.** A hit within 1 s (`HAZARD_SETTLE`, 009:1560) of the room's `gmcp.Room.Info` (stamped on `ataxiaTemp.mnemRoomInfoAt` by the order's room handler, 009:4305) teaches nothing: the denizen list may not be in yet, so "no denizen here" is not known. **Why:** a denizen's blow on the step in was learned as a hazard, and that denizen's hits never counted again.
4. **Hazards are kept per ripple** (`envLines`, 009:1578: `ataxiaTemp.mnemEnvLines = { ripple, lines }`). Until the review they were kept for the session, so a denizen of a later ripple whose attack line matched an old hazard never counted.

Hits are kept 12 s (`ROOM_HITS_KEEP`) in `ataxiaTemp.mnemRoomHits`. When the sum of this room's last 6 s (`HIT_RUN_RATE_WINDOW`) reaches the bar as a share of maximum health, the room is marked in `ataxiaTemp.mnemRateRooms` for 30 s (`S.HIT_RUN_MEMORY`) in this ripple. The bar: `mnem swarm hitrun rate <pct>`, `S._cfg().hitRunRate`, default **30** through `or` (009:1622; a new key, so the `or` is the whole migration); `0` or `hitrun off` turns it off.

**Hidden health says so** (`S._roomRateHard`, 009:1696). Under Bravado the game prints no `Health lost:` line (`kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt`: none in the whole log), so the rate reads nothing. A room with no reading now gives "health is hidden: the game prints no Health lost lines", not "no 6 s in this room took 30%", which called a room soft that could not be measured. A mark made before the health was hidden still holds.

**Under Bravado a clock stands for the hit (v4.7.619).** Reckless, we see no `Health lost:` line and the prompt reads 100%, so the 4000 bar, the dying-fast alarm and the escape line are all blind. In wade 45 of 2026-12-04 (Celepharn) three lives went into one boss fought in place, each dead 14-21 s after it went in. Under Bravado with no hit that big, `S._hitRunApplies` (009) starts the cycle when the explorer's stamp says we fought this room for `BRAVADO_CLOCK` (10 s, a file local: `S` is saved). The stamp is `M.explore.fightingRoom` and `M.explore.fightingAt` (008 `M._exploreTick`). The reason says "Bravado: health unknown, Ns in the room". Next door, `S._hitRunStill` cannot read "the hits are no longer hard", so the fought room stays a cycle ("Bravado: health unknown"). The cycle still ends as any other: the room clear, or `MAX_PULLS` with no progress. Tests: `src_new/tests/test_hit_and_run_2026_12_01.lua`, "hit and run: Bravado, blind, a lone boss".

**The numbers are file locals** (009:1546-1560): `HIT_RUN_RATE_WINDOW` (6), `ROOM_HITS_KEEP` (12), `INFERNO_LINK` (0.5), `HAZARD_SETTLE` (1). They were `S.X = S.X or ...`, and `S` is saved, so the first save froze them on the profile. The line `S.HIT_RUN_RATE_WINDOW, S.ROOM_HITS_KEEP = nil, nil` drops a value an older save carried. Another file reads the window through `S.hitRunRateWindow()` (009:1549). `mnemosyne/003_Commands.lua`:452 still reads `S.HIT_RUN_RATE_WINDOW or 6`; it prints 6, the same number, until the window changes.

**Why 6 s and 30% (OURS, the death windows of `wades/deaths/` in the profile, read 2026-12-04).** Six of the nine death windows have `Health lost:` lines (the three Bravado deaths of 2026-12-04 at ripple 45 have none: hidden health, which neither rule can see). Counting only the denizens' lines:

| Death window | Ripple, max health | First 6 s at or above 30% | What the big-hit rule did |
|---|---|---|---|
| 2026-12-03_140000, firestorm elementals | 17, 12,467 | 13:59:08.87, 39% (at 80% health), 53 s before the death | nothing: no attack reached 4,000 (largest 2,877), and wade 17 is under 30 |
| 2026-12-03_141240, firestorm elementals | 17, 12,467 | 14:11:09, 30%, 2 s after walking back in, 93 s before the death | nothing: largest attack of the last 120 s 2,486. At 35% the rule fires only 3.9 s before the death: the bar is 30 |
| 2026-12-03_194152, a dream horror | 43, 15,053 | 19:40:24.6, 33% | fired 22 s later, at the first 4,000+ attack (19:40:46.6) |
| 2026-12-03_103733, a manifested nightmare | 41, 21,066 | 10:33:48.6, 43% | fired about 4 s later (its only 4,000 attack); the rate fires again at 10:35:47 and 10:37:24, when no attack of the last 120 s reached 4,000 (largest 3,235) |
| 2026-12-03_102117 and _102442, nascent vampires | | | 4,000+ attacks were already there: no change |

So the rate would have changed the two firestorm deaths (no rule at all before) and started the cycle earlier in the dream horror and the nightmare. Caveat: both firestorm deaths ran under a stale Prey (fixed in v4.7.597), which refused every step out; in those logs the cycle would have been refused and said. Not measured: how often 30% in 6 s happens in fights we survive (no time-resolved record of them: `wades.db` keeps per-ripple sums), so the rate of needless cycles is UNVERIFIED.

Tests: `src_new/tests/test_wade_map_escape_2026_12_04.lua` (the firestorm lines of `kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt`, the inferno rows of the empty room and of the vampire death, through the real trigger 351's pattern and the real trigger 049 with a scroll buffer; each part broken back).

### The SAFE room and the player's ESCAPE (2026-12-04)

> "SO I press the button, it stops attacking and focuses on running to the safe room and healing up." -- the maintainer, 2026-12-04 ("fly, tumble, leap, icewall leap").

**The SAFE room** is `S.safeRoom()` (009:4007), the one source for the map's SAFE box (006) and for the ESCAPE button. It returns `{ room, dir, why }` or nil and why:

1. a pull, hit and run or escape running from this room: the room it steps back into (`S.funnelRoom` through `S.backShort`), visited and not lava;
2. else the validated way back (`S._backDir`, the door the escape ladder, the pull and the hit and run take) when it leads into a cleared room (`S._exitRank` 1: visited, not the room we just fled, not the swarm room, never lava);
3. else the panic's ranked scan (`S._panicDir`, the Roll Hide tumble's and the lock retreat's door) when it is a cleared room.

Else none ("no cleared room next to this one"), and the map marks nothing SAFE.

**The ESCAPE order** (`S.playerOut`, 009:4158; the map's ESCAPE button; `mnem out`):

1. **Attacks stop.** When the escape goes, `S._beginEscape` arms escape mode (it holds the basher's round, `basher/001`:201), and the ladder's move goes after `cq all` (our queued attack; curing is server-side and in neither queue). The press itself does NOT arm escape mode (review of 2026-12-04, 009:4187). It used to, before it knew it could leave, and that hold sits above the danger level. So a wait (bound, a stand's shield) also held the danger level's flee and shield and the last stand's re-send for 10 s, broke "BOUND IS NOT AN ESCAPE" (`S._beginEscape`), and stamped `S._leftAt`, the dying-fast memory's "an escape started", for an escape that never started.
2. **Out by the ladder's own move to the SAFE door.** `S._outLeave` (009:4096) sets the file local `outLeaving = { dir, room }` for one call of `S._beginEscape`, which takes that door through `S._escapeDoor` (009:4033, call site 009:3811) instead of `_backDir`. The move is the ladder's: a leap, a tumble on ice or a bad leg, a mountjump, and under Prey with Maklak's Promise the wall and the leap. Outdoors with flight it is the ladder's hover (heal in the air to `returnAt`, then the order ends). Already flying: the hover takes over. A retreat already queued (`S._retreatInFlight`) counts as leaving.
3. **The order waits, and holds the attacks only.** It waits while we are bound, while a last stand's shield is queued, while a Seclusion fling is in flight (`ataxiaTemp.seclusionSentAt` within `S.SECLUSION_WAIT`: it takes us home and heals) and while the phial tree and its shield are queued (`ataxiaTemp.phialHold`, the lock answer). The last two were added in the review, because our escape's `cq all` deleted them. The wait lasts up to 10 s (`OUT_WAIT`), and the order leaves the moment it can (`S._outTick`, 009:4263, on every prompt and room change), or ends and says so. While it waits, `ataxia_playerOutWaits()` (009:4076, side-effect-free) gives the reason ("bound (webbed) (0 of 10 s)"). Two places read it:
   - the basher's round, which holds BELOW the danger level (`basher/001`:291), so the flee, the shield and the last stand's re-send still go;
   - `ataxia_escapeOwnsEq` (009:3228), as kind `player`, so the optional equilibrium spenders wait too. `activeOnly` callers do not count it.
4. **The one-retreat rule does not limit it.** `S._spentExemption` returns `player` while `outLeaving` is set (009:750), and `S._spendExemption` records "ESCAPE -- the player pressed ESCAPE; leaving although we already left one room (a press is the player's order, not an automatic retreat)" (decision `retreat anyway`). Pursued, Prey without the wall, a queued stand shield and the U-turn rule still refuse, and say why. `outLeaving` is a FILE LOCAL (009:743) and lives for one call: everything between its set and its clear runs in one `pcall` (009:4129), and it is cleared on every path, in `S._outCancel` and in `S.outForget`. It used to be `S._outLeaving`, on the saved `S`: a call that died between the set and the clear left it set, which exempted every later escape and gave it the door of an old room. `S._outLeaving = nil` (009:4004) drops a value an older save carried.
5. **Heal next door to 85% and cured** (`returnAt`, the lock retreat's bar). The landing goes into the recovery even when we land fit (the landing branch, 009:4733), and the quiet-room assess holds for the order (`S._outHold`, 009:4251, call site 009:4835).
6. **Back in** (`S._outGoBack`, 009:4220, called where the recovery ends, 009:4412 and 009:4625): through `S._doorTo(from)` as the lock retreat's way back (state `reenter`, the retreat given back). Refused and said: not healed, no known door, the way back is lava, the move lost twice. Arriving back ends the order ("back in the room we left -- fighting on").

**No move: heal here.** With no denizen in the room the press heals here (no move), and in the funnel room next to the fight it then goes back in. The funnel room heals in place ONLY while no denizen is here (009:4174, review of 2026-12-04). Followers in it are a fight, and "heal here" stood still among them. With denizens here the press leaves, as anywhere.

**Refusals and the end of an order.** Refused and said: swarm tactics off, no room on the map, standing in lava (the lava escape owns the move), already healing. A **second press cancels** (`S._outCancel`, 009:4209): the order ends, the tactic is reset, the basher fights where we stand. An order lives at most 180 s (`OUT_MAX`) and ends on a new ripple. Two more ends came with the review (`S.outForget`, 009:4061), each with a `hold` row "ESCAPE order ends: <why>":
- **A swarm reset** that is not the order's own (`S.reset`, 009:5494). In 009 these are a new ripple, the basher off, the panic tumble, Seclusion, the low-HP escape, a disengage, lost mid-pull or mid-reenter. In other files: the boon screen and the explorer's stop (`mnemosyne/008`:2608 and 2525), lava (008:970) and the Magi kite (`mnemosyne/018`:387). Each of these is a new owner of the move, so the order's plan (this door, heal there, back in) no longer holds. Before the review the order lived on behind them, up to its 180 s. The order's own reset in `S._outLeave` sets `outOwnReset` and keeps it. `S._beginEscape` resets nothing, so the order's own escape keeps it too.
- **A death** (`ataxiaBasher_onDeath`, `genrunning/001`:167). Before this, an order lived its 180 s past a death and walked a rebirth back toward a dead fight.

`OUT_WAIT` and `OUT_MAX` are file locals (009:4001); they were `S.X = S.X or ...` on the saved `S`. Session state: `ataxiaTemp.mnemOut = { from, at, ripple, stage = leaving|out|back, waitWhy }`; the handler ids are on `ataxiaTemp` too (`S` is saved). Every step is a decision row `player escape` (or `hold` for an end or a refusal).

UNVERIFIED in the live game: the button press itself (Geyser), a press while a pull's move is in flight, the hover path of the order.

### Boiling lava - the only unconditional "leave now" (v4.7.254, hardened v4.7.256)

```
Molten lava bubbles and churns. ...
You splash into boiling lava!
Health lost: 5890 (unblockable).
You continue to struggle in the boiling grasp of the lava as it eats away at your body.
```

**5,890 unblockable per tick against a 10,939 pool** - 54% of the pool, two ticks is a death,
and *unblockable* means no shield, no barrier, no resistance. Ablaze is ~1,200 and merely gates
the hover; this cannot be traded with at all.

**It is the exception to the validated-route rule.** The escape ladder refuses unvalidated exits
by user decision (v4.7.243) because a wrong door costs a move and some HP. Here staying costs
half the pool per tick, so any door beats the floor - including one we have never walked.

| | |
|---|---|
| Exit order | any UNEXPLORED planar exit not into known lava (v4.7.297) -> any FORWARD planar exit not a known lava edge (v4.7.318) -> back the way we came (last resort) -> any planar -> `down` |
| Attack hold | escape mode, so the next `queue addclearfull` cannot wipe the move |
| Tactics | any swarm tactic in flight is reset - a funnel is a plan for a room we can survive |
| Repeat | re-sends every tick; an eaten move must be retried against a two-tick death |
| No exit known | `ql` (the exits line is parsed) and **MOVE MANUALLY** - the one case the sweep cannot save us from |

Both lines are used: the splash is entry, the struggle is the tick, and the tick fires without
an entry line when we were already standing in it.

#### v4.7.256 - the death, and why marking the room was not enough

Marking the lava room caught the unexplored-exit chooser. **Three other paths still led back
in**, and the log shows all of them inside twenty seconds:

| Path | Why |
|---|---|
| Sweep **backtrack** | once the room was walked, its exits stopped counting as unexplored - but the unexplored exit *beyond* it made lava the shortest path, and `MAP.path` has no hazard filter |
| `S._backDir` | the room we came from is normally the safest square on the grid |
| `S._panicDir` | avoided icewalls and the forward edge, not lava |

**Remember the EDGE, not just the room.** Room-keyed marking is unusable from the room next
door: `_exitTarget` returns nil whenever gmcp has not filled a destination id, which is exactly
the case for a neighbour we have not visited. At the instant we splash we know which room we
came *from* and which way we walked - `M.explore.lavaEdges[from][dir]` needs no id from anyone.
Shared predicates `M.roomIsLava` / `M.edgeIsLava` now feed all four consumers.

The backtrack checks only the **first step**: every step is re-decided on arrival, so a route we
never enter is a route we never traverse. `S._backDir` returning nil drops the ladder to
shield-in-place - bad, and not fatal. **"We walked through it" is not the same fact as "it is
survivable."**

Both exit scans are **sorted**, because an unordered choice makes the log unreadable *and* made
the guards untestable.

#### The witness, not the intent (v4.7.262)

The `from ~= cur` guard shipped in v4.7.256 was **not an adjacency check** — every other room on
the grid satisfies it — and the bill arrived as a phantom refusal:
`67777 northwest: leads into lava`, on a door the user glanced through and found an ordinary room.
There had never been lava there.

`M.explore.fromRoom` / `fromDir` are a record of the move we last **ARMED**. Nothing on any arrival
path confirms, rewrites or clears them, so after any *unarmed* room change — panic tumble,
drag, forced move, and the lava escape itself — they name a room we are not next to, and
the next lava tick condemns an edge out of *that* room permanently.

The map already knew the truth and never published it. `MAP.onRoom` resolves the traversed
direction for **every** arrival however caused (it survives a tumble because `MAP._lastMoveDir` is
captured from `sysDataSendRequest`, which sees `...;tumble ne` exactly as it sees `...;nw`) and
then *proves* adjacency by writing the edge both ways. It now publishes `MAP._lastArrival`, and
**`M._inbound()` is the single owner of "how did we get into this room"**: prefer the witnessed
arrival, accept the armed pair only where the map can corroborate it, and return the **reason**
when it cannot — echoed in red at the moment the edge is declined.

Four more faults surfaced in the same code, all confirmed by executing the real modules:

- **A trailing struggle tick spoke for a room we had already left.** The splash is the ENTRY, the
  struggle is the TICK, and they shared one script with no way to tell them apart — so a buffered
  tick processed after the escape's `gmcp.Room` marked the *safe* room we had just reached and
  condemned the escape edge. Trigger 064 now passes `line`. Bounded at **one** discarded tick: a
  second identical tick means we really are burning and the entry line was missed, so it is
  adopted. **Never raise `LAVA_STRAY_TICKS` above 1** — two discarded ticks is 11,780 unblockable.
- **The escape flipped direction mid-episode.** `_tacticalArm` overwrites `fromDir` with the
  *escape* direction, so from tick 2 "back the way we came" resolved to its OPPOSITE. Since each
  send is `queue addclear` (it *replaces* the queued line), the last tick before balance is the one
  that executed — a coin flip over which way we left, re-flipped every tick, and invisible because
  only tick 1 prints a banner. The door is now chosen **once per episode** and re-validated.
- **The banner never re-armed** (`first` was `not ataxiaTemp.mnemLavaAt`, and nothing nils that
  stamp), so every lava episode after the first in a session was silent — a large part of why
  phantom marks accumulated unnoticed.
- **`_beginPull` armed a move it then never sent** — the arm ran *before* the `moveLocked()` bail.
  A bail must precede the state it would strand.

**Marks are records, not booleans** (`at`, `ripple`, `cur`, `why`), `_stepRefusal` names *which* of
the two independent lava facts fired (a remembered inbound edge, or a known lava destination room —
different repair paths), and `mnem explore why` prints the whole ledger.

#### Ripple-scoped, because a room number is not a place (v4.7.260)

The tower draws each ripple's 4×4 from a **pool of real rooms**, so the same gmcp id returns on a
later level with a different layout and different affixes. `lavaRooms`, `lavaEdges`, `failed` and
the boss-chase counter are all keyed by room number and were cleared **only on a package reload** —
so lava learned on one level condemned that id for the rest of the session.

`M.onRippleReset()` hangs off `MAP.reset()`, which already draws exactly that line (ripple change +
fresh tower entry). **When you add a table keyed by an id, name the scope in which that id means
something, and clear it there.**

**Residual, by design:** if a lava room is the only route to unexplored territory the sweep
refuses and returns nil, so a ripple can end partially swept. That is the intended trade.

#### v4.7.318 - the entry damage is sunk, so forward beats back; the patrol; GLANCE recon

User, from a death: *"Once we enter the room, we already take the damage. So there is no point
in leaving immediately... We died because we kept leaving, and going back into the room."*

```
Molten lava bubbles and churns. The nebulous form of a phantom grizzly bear lumbers here.
[dozens of corpses]
You see exits leading north and east.
You splash into boiling lava!
(MNEM): [explore] BOILING LAVA (5890/tick, unblockable) -- leaving by n immediately.
```

**Forward beats back, walked or not.** v4.7.297 ranked *unexplored* doors ahead of the way we
came; in a well-fought room every door has a walked edge, so it found nothing and fell to
"back" -- and the entry hit was already paid. Retreating buys nothing against it and guarantees
paying it again, because whatever drew us in (the denizen, an exit beyond) is still there and
the sweep or patrol routes straight back. Passing THROUGH pays once. `_lavaExit` now has a
forward pass between the unexplored pass and back; both it and the final fallback use
`edgeIsLava` (edge OR room), because `_exitTarget` is nil for a prose exit and only the EDGE
remembers a neighbour we splashed into from here.

**The patrol had no lava filter at all.** The sweep and backtrack learned it in v4.7.256;
`_nextPatrolStep`'s only test was `planarStep`, so once the grid was swept it round-robined the
lava room forever. It now skips a known lava TARGET and a known lava first-step EDGE. The target
check is not redundant: a prose exit stores `0`, unresolvable by `_exitTarget`, and `lavaEdges`
only knows the door we SPLASHED through -- a lava room reached by any other door is invisible to
the edge check (the room-keyed complement of "remember the EDGE").

**GLANCE recon** (user-directed: glance every never-walked door; always enter and pass through).
GLANCE is free and prints the neighbour's description AND exits line before we step:

| | |
|---|---|
| When | before any door we have never walked (a backtrack is over a known edge and gets none) |
| Hold | the step waits for the glanced exits line, or `GLANCE_TIMEOUT` (1s) -- BLIND is up on Monk/BM now, and a glance that prints nothing must not stall the sweep; a glance older than 3x the timeout is force-resolved at the gate |
| Never refuses | entry damage is sunk either way, and a denizen in the lava is drawn out by us moving on -- a dead-end lava room is still entered, then we step straight back out (the user's choice) |
| Plans | "Molten lava bubbles and churns." inside the glanced block (trigger `mnemosyne/090`, one sample) -> `ataxiaTemp.mnemLavaPlan = {room, dir, fwd}`, `fwd` = any planar exit of the glanced room other than the one we enter by, sorted; `onLava` fires it on the splash instead of deriving a door under fire |
| Block proof | `onLavaSeen` counts the line only while the header token (`MAP._glanceSkip`, armed by 071, spent by the exits line) is armed for the pending direction -- the same line prints for OUR room on arrival/LOOK/ql |
| The exits reach 008 | 005's glance token existed to DISCARD a neighbour's exits line (v4.7.262); it now also publishes it (`M._onGlanceExits`, guarded) |
| Re-tick | only if still in the room we glanced from: `_scheduleTick` is last-call-wins and would otherwise kill an arrival settle if something moved us mid-glance |
| Off | `mnem explore glance off` (v4.7.319; persisted as `ataxia.settings.reporting.glance`) |
| Blind | skipped while `ataxia.defences.blindness` is up AND `mindseye` is down (v4.7.319; mindseye exception v4.7.432) -- blind without mindseye, the glance shows only "A mysterious entity abides."; with mindseye up it reads as if sighted (user), and the keeper touches mindseye whenever we are blind |
| Left the room | a glance still pending for a room we have left is DROPPED at the gate (v4.7.319) -- not waited for, which stalled the sweep until the 30s watchdog |

Parsed since v4.7.431: ONE denizen sentence, "There are N <plural> here.", for greater
elementals only (see "Greater elementals one at a time"); no other denizen prose is read. Not used:
SQUINT. Open: a boss that spawns in lava is unreachable by the patrol
(honest MOVE MANUALLY); a denizen that does not follow us out is never cleared.

**v4.7.319 -- what the full review found in the above.** (1) **Livelock.** A lava room with its own
unwalked exit was still a sweep *backtrack target*, refused only at the first step; the sweep walked
adjacent, refused, the patrol stepped away, the sweep step reset the patrol counters -- forever.
The backtrack now never targets a lava room, and backtrack AND patrol check the whole route
(`M._pathIsLavaFree`), since a clean target whose only route crosses lava is the same loop one hop
further out. (2) **The plan skipped itself.** It was gated on `first` (episode timing), so a second
lava room entered within `LAVA_EPISODE_GAP` ignored its plan and inherited the first room's
remembered door -- the way we came. Gated on `entry` now; the remembered door is scoped to the
episode's anchor room. (3) **Neither door was lava-checked** -- the plan cannot know at glance
time; both are `edgeIsLava`-checked at the splash. (4) **A look moved us** -- 005's send capture
took `glance south`'s last word as the last move direction; look verbs are excluded now.

### A boss that runs away (v4.7.255)

```
Lyaeus, the travelling bard flails in panic.
His fingers plucking a plaintive melody on his lyre, a satyri bard strolls out to the southeast...
```

**The two lines name him differently** - proper name on the panic, generic denizen description
on the departure. Neither suffices alone: the panic says *who*, the departure says *where*, and
they are paired within `PANIC_WINDOW` (6s). A boss ripple only ends when the boss dies, so a
boss that walks out is not a fight we can decline - the opposite of every other "should we
move?" decision here.

`M._chaseRefusal(dir)` is split from the send so the decision is testable and every refusal is
named: `nothing panicked recently`, `escaping` / `recovering` / `lava`, `too hurt to chase`,
`chase budget spent` (4/ripple), `basher off`, `not in the tower`. **Never chase while leaving**
- adding a pursuit to a retreat is how a retreat becomes a death. The HP guard is **defaulted**
(35) rather than conditional, because a guard that evaporates on a missing config key would
chase at crash HP on a fresh profile.

**Two grammars** (v4.7.272). `out to the <direction>` was Lyaeus's wording, not a shared one:
`Celepharn, High Priest of Life` departs as `The muted rustling of fabric accompanies Celepharn as
he departs east.` -- a different syntactic FRAME, so the panic latched, the departure never matched
and the boss walked. The pattern is now `(?:out to the|departs?(?: to the)?)\s+<dir>`. **One boss is
not a sample** -- the generalisation held on the verb axis and failed on the frame axis.

The line is passed to `M.onDenizenFled(dir, line)` as corroboration that can only STRENGTHEN:
Celepharn's departure names him, Lyaeus's names nobody ("a satyri bard"), so a match proves identity
and a non-match proves nothing and is still followed. `M._fledLineNames` compares the FIRST WORD of
the panicked name, since the panic line carries a comma-title the room line does not repeat. The
follow echo reports which evidence fired -- proof by name, or inference from the 6s window.

Trigger `mnemosyne/066` matches the **fragment** with the directions
enumerated - every denizen words its exit differently ("strolls", "prowls", "stomps"), and
enumerating verbs gives a trigger that works for the boss you captured and silently misses the
next. Safe because it decides nothing on its own.

### A tumble in flight is not "nowhere to go" (v4.7.252)

*v4.7.482 removed the re-tumble. Its lesson stays as `S._retreatInFlight`: a tumble that has not landed holds the recovery.*

The mid-recovery re-tumble computed its direction as

```lua
local dir = (not S.moveLocked()) and (spent < budget) and mnemRollHide and S._panicDir()
```

and the fall-through below treated a falsy `dir` as *we cannot leave* — handing back to the
basher. So while a tumble was **mid-air** the v4.7.243 move lock made `dir` falsy and the
recovery was abandoned, the attack hold cleared, and we fought on with the escape still
resolving. The log times it: tumble east at 13.736, "nowhere to go — handing back" at 14.841,
two attack rounds, then "You tumble out of the room."

Four conditions were `and`-ed into one value and the else-branch gave them all the same meaning
— but **"already leaving" means WAIT and "no route" means GIVE UP**. The lock now consumes the
tick and re-schedules; a genuine dead end still hands back, because standing attack-gated while
something hits us is the one thing worse than trading.

### Truthseeker: phantom `?` wedge the same gate (v4.7.257)

`S._afflicted()` also reads `ataxia.afflictions.unknown > 0` as a real affliction. That counter
only ever goes **up** in `gotUnknownAff` -- nothing decrements it -- and under the **Truthseeker**
boon ("perceive the truth of all hidden afflictions") there are no hidden afflictions, so every
increment is a phantom. A live screenshot showed ~20 banked: `S._reenterReady()` could never
pass and every hover burned its full 60s cap for the rest of the run.

Same failure as manaleech below, reached by a different field, which is the point -- this gate
has now been wedged shut twice by inputs that were never real afflictions. Fixed at the
**source** (`gotUnknownAff` returns before even arming its next-line capture) rather than in the
gate, because the boon means the input is wrong and the prompt and the `diagnose` trigger read
it too. The flag-setting paths also clear what is already banked, since they are how the flag
returns after a reload or mid-run re-latch.

### Manaleech must not hold a recovery (v4.7.252)

`manaleech` is a real affliction at PvP priority 13 — under the PARKED floor, so `parkedAff`
did not excuse it. While it was up `S._afflicted()` was permanently TRUE, `S._reenterReady()`
could never pass, and **every hover burned its full 60s cap**. In the tower it is re-applied
faster than it is cured, so that is not a wait that ends.

It is now in `AFF_IGNORE` beside the kept defences, and the reasoning generalises: the cost runs
the *opposite* way from every other affliction there. Blindness or a broken limb is a state that
waiting **fixes**; a leech is a state that waiting **pays for**. Only the first belongs in a gate
whose action is "stand still longer" — especially as mana is a kill condition for several routes.

### A boon's permanent affliction must not hold a recovery (v4.7.495)

Sprightly ("...but you suffer permanent clumsiness."), Meathead (confusion), Snowflake
(sensitivity), Corrupted Cold (dehydration and tenderskin) and the other "permanent" boons put an
affliction on us that no cure takes. `S._blockingAffs()` (`009_Swarm_Tactics.lua`) skips any
affliction for which `ataxia_permanentAff(k)` names a boon (`004_Parsers.lua`: this run's claims,
less our immunities, nil outside the tower). Without the skip it was the manaleech wedge again:
`S._afflicted()` stays true and every hover burns its full cap. The same reader keeps the class cure
and the blackout tree from spending on it (`kb/afflictions/class-cures.md`). Test:
`test_swarm_tactics.lua`, "_blockingAffs skips a boon's permanent affliction".

### Escape mode (v4.7.243)

> "We should've stopped attacking here and put a priority on leaving the room." — user, 2026-08-10

Before this there were three ad-hoc holds — `swarmHold` (8s), `bardComposeHold` (3s), `phialHold` (4s) — armed inconsistently, and `_beginReenter` and `_beginPull`'s fallback armed nothing at all. Each really means "protect *this* queued command", not "we are leaving".

`ataxiaTemp.escapeMode` is the single authoritative answer, read by **both** `ataxiaBasher_attack()` and `ataxiaBasher_tryAttack()`. (`tryAttack` was also missing `bardComposeHold`/`phialHold` entirely: `attack()` returns immediately for them, but reaching it still burns the 0.3s re-queue cooldown — which is what makes the next real dispatch late.)

| Armed at | Why |
|---|---|
| `S._tacticalGo` | the choke point **every** tactical move passes through — escape, retry, re-entry |
| `S._maybePanic` | the Roll Hide tumble |
| `_beginPull`'s no-swing fallback | this branch armed nothing at all before |
| `S._onPullSent` | the pull chain is now queued and another `addclearfull` would wipe it |

| Cleared by | Why |
|---|---|
| `S.escapeCheckRoom` on `gmcp.Room` | the room number changing is the **only** real proof we got out |
| `S.reset` | the tactic is over either way; a new escape re-arms it |
| `S.ESCAPE_MODE_MAX` (12s) | a wedged escape must never mute the basher indefinitely |
| `_beginEscape`'s no-route branch | fighting in place is then the best answer available |

Two placements are load-bearing:

- **It arms at `_onPullSent`, never `_beginPull`.** A pull's escape *rides* the next attack — `ataxiaTemp.swarmPullDir` decorates the assembled round into `<attack>;<backdir>` as one queued line. Gating attacks at arm time would starve the very swing carrying the step-out, and every pull would degrade to its timeout fallback. A guard that disables the feature it protects.
- **`_beginEscape` clears it when `_backDir()` returns nil.** Indoors with no validated route back, shield-in-place is the fallback and muting the basher there would be lethal.

The room-change handler is registered on `gmcp.Room` in 009 itself, **not** inside the explorer's handler, which is gated on `M.explore.on`: a flag that mutes the basher must not depend on a second subsystem still running in order to be released.

### The danger alarm now runs here too (v4.7.243)

`ataxiaBasher_isDamageRateExtreme()` is called from `S.onVitals` (as well as from `dangerLevel()` for non-tower bashing). `onVitals` runs on every prompt and reads none of the holds, so the alarm keeps working while an escape is in flight — which is exactly when it went silent before. It ORs with the HP gate: the HP gate answers "we are nearly dead", this answers "we will be dead in six seconds", and at ~2,150 HP/s that fires at ~12,000 HP rather than at 1,024. See `basher/05-safety-systems.md` for the rewrite itself.

### The thrall grasp lines (v4.7.243)

`As the thrall draws near, it wildly grasps at your arms and legs, disrupting your focus.` and `A mindless thrall hurls itself at you in a frenzy, disrupting your countermeasures.` matched **nothing** in the package until now — the mechanic eating our escapes was invisible in the logs. Both come from the **Necromantic** affix ("Denizens may revive as mindless thralls"), captured in v4.7.196 and deliberately left unhandled pending observation.

Trigger `denizen_attacks_misc_lines/025_Thrall_Move_Disruption` stamps `ataxiaTemp.moveDisruptedAt` and echoes while a tactic is running. It **re-sends nothing**: with the movement lock, a disruption landing mid-tumble must wait for the lock to resolve, and a reflexive re-send is exactly the tumble-cancelling move the lock exists to prevent.

### The icewall we could not see (v4.7.243)

`An icewall is here, blocking passage to the <dir>.` was **highlight-only**, and `S.wallRaised` was written in exactly one place: optimistically, from our own `_escapeSuffix` send. So a wall we did not place — an affix's, a denizen's, or one of ours that survived a reload — was invisible to both consumers: `S.moveVerb` (which decides BACKFLIP vs LEAP, and only LEAP is confirmed to clear an icewall) and `S._panicDir` (which avoids tumbling into a walled edge).

`highlighting/001_Icewall` now captures the direction and writes `S.wallRaised[MAP.current] = <long dir>`. Keyed on the Mnemosyne map's current room, which is nil outside the tower — that is what keeps real-world rooms out of the table without a second area check.

## Re-latching boon flags (v4.7.188, guard corrected v4.7.192)

`M._relatchBoons()` sends `BOONS` once per run so every owned boon flag re-latches from the
list rows. It exists because the two normal latch signals -- the `BOON CLAIM` alias and a
BOONS row -- both miss a boon that was already owned before its handling shipped.

Called from `M.onRipple` **and** both explorer entry points. The onRipple call is what covers
manual-mode users, who never touch `mnem explore` and would otherwise never re-latch.

The once-per-run guard is on **`ataxiaTemp`**. It was originally on `ataxia.mnemosyne`, which
is serialized -- so after a reload the guard came back `true` from disk while the bare-global
boon flags came back `nil`, and the relatch silently no-opped on precisely the path it was
built for.

## Wearing armour before a dive (v4.7.175)

`M._wearArmour()` sends `WEAR ARMOUR`, and is called from **both** explorer entry points:

- `M.exploreOn()` — the explicit `mnem explore on`.
- `M._exploreResume()` — the **per-ripple** entry. `GO` calls it after every boon screen.

The second is the one that earns its keep. A run is 5–25 ripples, so wiring only the explicit
turn-on would have covered a small fraction of the actual exposure. **General rule for this
module: a start-of-work safety belongs on both — `exploreOn` is the session start,
`_exploreResume` is the loop.**

Sent **directly, not queued**: the basher rebuilds its command every prompt with
`queue addclearfull`, which wipes queued lines — the same reason the hyena/falcon passive
orders and the disarm recovery bypass the queue. `WEAR` costs no balance, so it rides any
round.

Deliberately **not** gated on a "already wearing?" check. There is no reliable worn-state to
read, and the failure mode of guessing wrong — skipping the wear because we believe armour is
on — is exactly the situation this exists to prevent. An unconditional free command is the
better trade.

Consequence: `"You are already wearing this item."` prints once per ripple in the common
case. Left **ungagged** — it is a real refusal line, and silencing it would also bury the
pre-existing login-path double-send found in the v4.7.167 audit.


## Post-clear pacing holds (v4.7.196)

**The bleed hold (2026-12-11, every wade).** The maintainer's wade (ripple 40, Bravado, Haemophiliac,
prompt `[ bld(2711) rec ]`, health shown as 100%) left a trickle fight and re-entered the next room bleeding
2647: "We are in a wade with Bravado, recklessness, bleeding for 1000's and we are moving to fight? ... clot
to 0 bleeding first before moving, especially if we have death's demise boon." One gate, `M._bleedHold()`
(`008_Explorer.lua`), returns `hold, bleed, why`: it holds while `ataxia.vitals.bleed >= BLEED_MOVE` (30,
not 0: SSC clots only above `curing clotat 30`, `003_Install_System.lua:32`, so a wait for 0 could never end).
A wait with no new lowest bleed for `BLEED_STALL` (20 s) is released once with a "BLEED STALLED" echo and
stays released until the bleed drops under 30 (the watch is `ataxiaTemp.mnemBleedWait`, session only).

*A query and a hold (review 2026-12-11).* `M._bleeding()` is the pure query: `bleed, over, released`, no
watch, no echo; it only describes (the " and bleeding N" of the "not going back in" lines, `S._bleedWords`).
`M._bleedHold(say)` is stateful (it starts, advances and releases the watch; `say` is the caller's echo for
the stall line, so the swarm's says `[swarm]` and the kite's `[kite]`, never `[brazier]`). Only a decision
to MOVE ON or GO BACK IN, in a quiet room, calls it: `M._engageHold` (kind `bleed`: the sweep tick's
"BLEED" echo, once per wait on `ataxiaTemp.mnemBleedSaid`, and the brazier pull), `M._haemoHold`, the
swarm's `S._mayReturn` and `S._recoverHealed`, `S._hitRunReady`, `S._recoverWatch` (the affliction
timeout cannot release an active bleed hold), and the Magi kite's way back in next door ("away") and its
landing ("air"; `018` `bleedWaits`: it waits where it is, said once; past `K.AIR_MAX` up, the recovery
hover takes the flight). An escape never waits on a bleed: see "The U-turn" (`S._fitToEscape`).

*The watch starts again* (`M._bleedWaitReset()`, so an old watch cannot release a new bleed at once): a fight
in the room (`M._fightResetsWaits`, the swarm's funnel fight, the kite's cast phase with denizens), a new
ripple (`M.onRippleReset`), a run start and end (`004` `M.onRunStart`, `M.onRunEnd`), a death
(`M.exploreOnDeath`, explorer on or off), the explorer started or stopped (`M.exploreOn`, `M._exploreStop`), a Magi kite started (`018` `K.start`), and a reload (the load
of `008` and its `sysLoadEvent` handler).

Two affixes make the moment a room goes quiet the *worst* moment to walk, so `_exploreTick`
carries two post-clear holds. Both re-check every 1.5s, both echo once on engaging, and both
gate on 90% HP (`HAEMO_MOVE_HP`). Either one holding is sufficient; Haemophiliac is evaluated
first only so its echo wins when both are up.

| affix | predicate | waits on |
|---|---|---|
| Bleed (every wade, 2026-12-11) | `M._bleedHold()` | bleed under 30 (`BLEED_MOVE`, a file local read by `M._bleedBars()`), or no lower bleed for 20 s (`BLEED_STALL`) |
| Haemophiliac | `M._haemoHold()` | the bleed hold above **AND** HP >= 90 |
| Last Word | `M._lastWordHold()` | HP >= 90 only |
| Spawn on kill (v4.7.511): Deathmarked, Deathbound, Dreambound, Dreamcursed, Heretical, Suffering of Abbadon | `M._spawnHold()` (017) | HP >= 90 only |

**One list (2026-12-04).** These three holds, the Hot Springs cast and the Death's Demise hold (both
below) come from one function, `M._engageHold(site)` (`008:2380`), in this order: the Hot Springs cast,
the bleed (every wade, 2026-12-11), Haemophiliac, Last Word, spawn on kill, Death's Demise. It returns the first hold that applies and its
reason. The tick (`008:2460`) keeps each hold's echo (once per wait) and its 1.5 s re-check. With the
explorer off, the brazier pull asks the same list ("The Convocation brazier step"). A fight in the
room starts the waits again (the fracture wait, the hidden-health wait, the Hot Springs cast of the
room): `M._fightResetsWaits()` (`008:2366`), called by the tick in a room with denizens and, with the
explorer off, by the "targets updated" handler (`M.onBrazierTargets`). The Death's Demise stall is
announced inside `M._engageHold`, as the hidden-health stall announces itself in `M._hpHoldWaits`.

The HP clause of all three is one function, `M._hpHoldWaits(bar)` (`008:2208`, 2026-12-04 review).
While health is hidden it reads the estimate, lowers the 90 bar to the sip line that the sip floor
proves (`ataxia_hiddenHealBar`, `basher/018`), and lets go after 20 s with no rise of the estimate
(`HIDDEN_HOLD_STALL`, `008:62`), with the reason echoed: before, these holds waited without end. The
rule and its reasons: [the basher's safety doc](../basher/05-safety-systems.md), "Hidden health",
"The sweep's 90% holds". While health is visible nothing changed.

The spawn hold comes after the Last Word hold and has the same shape: a kill can bring an elite
assassin, a nightmare spirit or a priest into the room, so the moment the room goes quiet is the
wrong moment to walk at half health. The list is the `spawnsOnKill` rows of `M.AFFIX_REGISTRY`.
A row with a `spawnName` (Dreambound, Dreamcursed: `manifested nightmare`, v4.7.662) also changes the target order,
explorer on or off: the basher attacks the spawn before any normal denizen ([the basher's README](../basher/README.md),
"The spawn first").

The Last Word flag has two sources: the status screen row (trigger 056) and the explosion line itself
(trigger 117). The line is `The corpse of <denizen> erupts in a violent explosion!`, then
`Health lost: N (unblockable).` One capture of OURS shows 2050 for a steel-encased Death Knight
(`kb/raw/live/mnemosyne_last_word_explosion_2026-12-02.txt`). UNCONFIRMED: whether N changes with the
denizen or the ripple. A death during a fight explodes too. With 2 or more denizens here (our own not counted), the escape
line, the panic line and the panic floor keep one explosion in reserve (`S.boomReserve`,
`S.escapeLine`, `S.panicLine`, `S.panicFloor`, `009`). The size is the last one trigger 118 read, and
2050 before that. The ladder, the panic, the hit-and-run refusal, the tincture, the last stand
(basher/001) and the Magi kite read these lines. The boss chase (`008`) and the Jester badjoke guard
(basher/002) still read `escapeAt`.

**One reserve, decided 2026-12-02.** The live buffer of that day holds 3 explosions, all OURS, all
steel-encased Death Knights, each 2050 and each after one kill
(`kb/raw/live/mnemosyne_last_word_explosions_buffer_2026-12-02.txt`). Our health in that stretch was
about 15,500, so one explosion was about 13% and the escape line became about 49%. No two explosions
arrived together. Three reserves (a stormhammer that kills three) would put the line near 75% and end
most crowd fights, with no capture that shows the need. Look at this again if a log shows two
explosions in one round. There is no switch for the reserve. UNCONFIRMED: other denizens and deeper
ripples may explode for another amount; trigger 118 reads it.

The difference is the damage's shape, and it matters: haemophiliac damage is a **bleed** that
SSC clots down (`curing clotat 30`), so standing still is doing work. A Last Word explosion is
**instantaneous** -- there is nothing to clot, only HP to regain, so waiting on a bleed reading
would just idle the sweep. At 95% HP with 900 bleed the haemophiliac hold holds and the Last
Word hold does not.

### The Hot Springs cast before the step (2026-11-29)

Before the holds above, a Magi with the Hot Springs boon casts bloodboil in a cleared room when `ataxiaBasher_magiHotSpringsHeal` (`basher/001`) says the heal is worth a cast (`M._hotSpringsBeforeStep`, `008`): at most one cast per clear of a room (`M.explore._boil`; a fight there resets it), and the sweep waits for the cast's equilibrium, at most 6 s (`BOIL_WAIT`), so `MOVE_TIMEOUT` never times a step that sits behind the cast. The swarm's recovery (hover and ground) and the funnel's empty wait cast it too (`S._hotSpringsWait`, `009`). The rule and every site: `.claude/classes/magi.md`, "The Hot Springs heal".

### The Death's Demise fracture hold (v4.7.449)

A third post-clear hold, after the two affix holds, keyed on a BOON (`mnemDeathsDemise`, latched
through `M.BOON_FLAGS`). User: "If we have death's demise, we should wait until we cure all
fractures before moving on". Death's Demise removes the death-cape life-steal, so health comes
from elixirs, and the fractures spoil elixirs (crackedribs cuts the heal, skullfractures slows the
elixir balance and gives periodic nausea).

| boon | predicate | waits on |
|---|---|---|
| Death's Demise | `M._fractureHold()` | `crackedribs`, `skullfractures`, `wristfractures`, `torntendons` all at 0 |

- The fractures are STACK afflictions: `ataxia.afflictions.skullfractures = 7`, a number.
  `M._fractureStacks()` counts a number as that many stacks and `true` as one. (`S._blockingAffs`
  in 009 counts only `v == true`, so no recovery gate ever saw a fracture.)
- They cure slowly by design: `APPLY HEALTH` removes one stack, and SSC applies health for them
  only above 70% HP. See `kb/afflictions/cure-channels.md`.
- **Stall release:** `FRACTURE_STALL` (20 s) with no stack cured releases the hold for that room
  and echoes why. A cure restarts the clock; a new stack does not. `M.explore._fracWait` holds
  `{ room, total, at, released, announced }`; a new room or a fight (denizens present) resets it.


### The Convocation brazier step

Boon `mnemConvocation` (via `M.BOON_FLAGS`): "use brazier tattoos on non-boss denizens, 1 minute
cooldown". User rule (2026-11-20): touch brazier whenever it is off cooldown and the room has no
denizen. `M._brazierPick()` (008:324) returns `touch brazier <key>` or nil plus a reason (shown by
`mnem explore why` and `mnem explore`).

**Two callers, one send path (2026-12-04).** Live, 2026-12-04 (v4.7.614, ripple 33): the boon held,
the explorer off, so the pick answered "explorer off"; its only caller was the explorer's tick, and
the tattoo was never touched. The maintainer often wades with the explorer off and the basher on (the
kite and the hit and run run that way, v4.7.543). Now every caller goes through `M.tryBrazier(source)`
(008:398):

| Caller | Where | Why that moment |
|---|---|---|
| `"explore"` | `_exploreTick` (008:2544), after the holds before the next fight (`M._engageHold`: the Hot Springs cast, Haemophiliac, Last Word, spawn on kill, Death's Demise), before the sweep picks an exit; re-ticks after 2 s on a send | a hold means "do not start a fight", and a pull starts one |
| `"room clear"` | `M.onBrazierRoomClear` (008:436), called by the basher's "no target here" branch in manual movement (`genrunning/004` `ataxiaBasher_tryAttack`, 004:221), after that gate's decision frame closes | the basher reaches it on every prompt and `gmcp.Char.Vitals` in an empty room, below its own holds (flee, pause, flee return, system pause, the hard afflictions, skip room, swarm hold, escape mode, the compose, phial and dissect holds). So the prompt that brings back the balance and equilibrium of the killing blow asks again; the "targets updated" event alone came while we were still off balance. No new timer. Not in area bashing (`ataxiaBasher.manual` false: the basher walks on), not outside the tower, not without the boon: quiet, no record |

- **The ready line sends nothing** (review 2026-12-04). Trigger 113 (`Power returns to your brazier
  tattoo in a muted flash.`) calls `M.onBrazierReady` (004_Parsers.lua:1638), which only clears the
  stamps (below). A send from the trigger skipped every basher hold above the room-clear point; the
  prompt right after the line reaches that point, below all of them. With the explorer on, the tick
  decides as before.
- **The explorer decides while it runs.** With the explorer on, the room-clear point says nothing, and
  `M.tryBrazier` from any caller but the tick answers "the explorer is on: its tick decides, after its
  holds". A send from there would skip the holds above and could go while a move of the sweep lands or
  a room's denizens still load (the arrival settle).
- **The send** is the explorer's own: `send(cmd, false)`, no queue. The pick has checked balance,
  equilibrium and an empty room, so the command runs at once and no queued round can delete it. It
  echoes "Convocation -- summoning <key>" (with the caller, outside the tick).
- **The decision log**: a `brazier` record (`.claude/projects/decision-log/README.md`): the command
  with "<caller>: the tattoo is ready and the room is empty", or `hold` with "<caller>: <reason>".
  Without the boon nothing is recorded (context, not a refusal).
- **The keyword with the explorer off**: the "targets updated" handler (008:3148) calls
  `M.onBrazierTargets` (008:466), which learns it from a room with denizens as the tick does, stamps
  the room as one that cleared around us, starts the holds' clear-room waits again
  (`M._fightResetsWaits`), and ends the room's one try (`mnemBrazierTriedRoom`, second review
  2026-12-04).

**The stamps, and what ends each** (all on `ataxiaTemp`, session state):

| Stamp | Set by | Cleared by | What it gates |
|---|---|---|---|
| `mnemBrazierAt` (the cooldown) | the taxed line, trigger 112 (`M.onBrazierTaxed`), not the send | the ready line (`M.onBrazierReady`); run start. Never on a ripple change: the tattoo cooldown is game state | "tattoo on cooldown (<n>s left)" for at most `BRAZIER_COOLDOWN` = **62 s** (008:184), the backstop. The game's own cooldown is about 60 s: the ready line came 58.6 to 60.9 s after the taxed line in five readings (OURS, prompt brackets, `kb/raw/live/2026-11-21_convocation_brazier_ready.txt`), so a 60 s count could end before the tattoo was ready (review 2026-12-04) |
| `mnemBrazierTriedRoom` (one try) | the pick's send | **the taxed line and the ready line** (review 2026-12-04); **our refusal** (`M.onBrazierRefused`: the bad key is dropped, so it cannot repeat) and, **with the explorer off, a new fight** (`M.onBrazierTargets` seeing denizens; second review 2026-12-04); run start, run end, ripple change | "already tried in this room": one try per room until one of those. A touch with no answer (no taxed line, no refusal) stops a repeat in that room until the next ready line or, with the explorer off, the next fight there; at most one touch per fight comes of it. Before the second review a refusal ended nothing: a refused room stayed blocked even for a new keyword, and under dementia (every room one key, below) one refused or unanswered touch blocked every pull of the ripple. Before the review nothing cleared it, so a room gave one pull per ripple: right for the explorer, which always moves on, wrong for the basher, which stays (`docs/reviews/rca-brazier-2026-12-04.md`) |
| `mnemBrazierSentAt` (in flight) | the pick's send | the taxed line; our refusal (`M.onBrazierRefused`); run start, run end, ripple change | "the last touch has no answer yet" for `M.BRAZIER_REFUSE_WINDOW` = 3 s (004_Parsers.lua:1609, the window the refusal trigger reads), in any room |
| `mnemBrazierFoughtRoom` (explorer off) | `M.onBrazierTargets`: denizens in the current room | a room change (`M._brazierNoteRoom`, 008:448, on every `gmcp.Room.Info` and every "targets updated"); **under dementia with the explorer off, every `gmcp.Room.Info`** (second review 2026-12-04: the room key does not change then, see below); run start, run end, ripple change | "the room did not clear around us (no denizen seen here since we arrived)" |

**Gates of the pick, in order** (each refusal names itself; `M._brazierPick`, 008:324): the flag; not
Rimewrought (tattoos inert); **the explorer on, or the basher on** (`ataxiaBasher.enabled`, the
autobash flag of `ataxiaBasher_manual`; 008:331). Both off: "explorer and basher off: you move by
hand"; the basher paused: "explorer off and the basher paused: nothing would fight the pull". Then: in
Mnemosyne; no `_navRefusal`; swarm idle ("swarm <state>": a pull, the funnel and the hit and run's
heal next door, a recovery, a re-entry); no denizen here; **with the explorer off, the room cleared
around us** (008:349, review 2026-12-04: by hand a prompt can come before the room's denizen list loads,
or in a room a map-click walk only passes through; the explorer has its arrival settle instead); **not
unsafe** (`M._brazierUnsafe`, below); a keyword known; the cooldown; not in flight (008:369); not
already tried in this room (the stop for a resend loop while the refusal lines are uncaptured); balance
and equilibrium; **with the explorer off, no hold before the next fight** (`M._engageHold`, 008:377,
below).

**Never pull while unsafe** (`M._brazierUnsafe`, 008:243, 2026-12-04). A pull brings a denizen into our
room: a new fight. Each refusal is its owner's own predicate; no number in it is ours. In order:

| Refusal (the reason text) | Owner |
|---|---|
| "the escape owns the equilibrium: <why>" | `ataxia_escapeOwnsEq()` (009), the predicate every optional equilibrium spender asks: escape mode, a pull's hit due, a tumble or a retreat in flight, a queued last-stand shield, the player's ESCAPE waiting, DYING FAST, the panic floor with the shed ready |
| "the Magi kite is running (<phase>)" | `K.active()` (018): cast, out, away (healing next door), back, up, air, down |
| "a last stand holds" | `ataxiaBasher_lastStandLive()` (basher/001): the stand with its shield up |
| "a queued command comes first: <why>" | `ataxiaBasher_queueOwnedWhy()` (basher/001, review 2026-12-04): the prone-shield hold's stand and shield, a queued shield in its 4 s window, a pull chain, the phial tree, a dissect, the kite's step or cast, a compose; a touch would take their equilibrium first |
| "the player's ESCAPE is under way" | `S.outActive()` (009) |
| "a lock retreat waits to go back in" | `S._lockReturn` (009), for at most `S.LOCK_RETURN_MAX` (120 s) |
| "the player pressed HIT AND RUN for this room" | `S.hitRunForced()` (009) |
| "too hurt to pull: <why>" | `S._hitRunLadderWhy()` (009): the escape line or the panic floor, where the hit and run never goes back in and the basher's last stand shields (the lines of `ataxiaBasher_lastStandCritical`) |
| "the kite would not go back in: <why>" | `K.healthPermits()` (018: dying fast, or one attack of the last 30 s as big as our health), then `ataxiaBasher_blowMargin(K.HIT_MEMORY, true) == "exposed"` (two such attacks would kill): the Magi kite's own gate before it steps back in, read for every class |
| "the class cure goes first" | `ataxia_loadCureCommand()` (can(x)/003, review 2026-12-04): the prompt heartbeat's own query (it records nothing). It answers a command while three or more afflictions a random cure can take are up and the cure is usable; a pull would take the balance and equilibrium it needs |

**The holds before the next fight, with the explorer off** (2026-12-04: a pull is an engagement). The
pick asks the explorer's own list, `M._engageHold("in a cleared room before the brazier pull")`, last,
after every gate above, so a Hot Springs cast and the holds' stall clocks start only when a pull would
otherwise go. With the explorer on the tick has asked the same list before it calls, and the pick does
not ask again. Each refusal is recorded like the others (`brazier` `hold`, "<caller>: <reason>"):

| Hold (the reason text) | Predicate |
|---|---|
| "the Hot Springs heal comes first: bloodboil cast (<why>)", then "...: the bloodboil's equilibrium comes back first" or "...: the heal is due; bloodboil waits, off equilibrium" | `M._hotSpringsBeforeStep(site)` (008:2332): a Magi with the boon casts bloodboil when `ataxiaBasher_magiHotSpringsHeal` says the heal is worth it, once per clear of a room, and waits at most 6 s for its equilibrium. The cast's decision record names the site "in a cleared room before the brazier pull" |
| "clot the bleed first (bleeding <n>; SSC clots above 30)" (kind `bleed`, every wade) | `M._bleedHold()`: bleed 30 or more and not stalled |
| "Haemophiliac: heal to <bar>% first (health <hp>%)" | `M._haemoHold()`: health under the bar (its bleed half is the row above) |
| "Last Word: denizens explode on death; heal to <bar>% first (health <hp>%)" | `M._lastWordHold()` |
| "<affix>: a kill can spawn an enemy; heal to <bar>% first (health <hp>%)" | `M._spawnHold()` (017) |
| "Death's Demise: cure the fractures first (<stacks>)" | `M._fractureHold()`: stalls out after 20 s with no stack cured, with its echo, and the pull goes |

The bar is 90, or the sip line that hidden health proves (`M._hpHoldBar`); the 90% holds stall out
after 20 s while health is hidden (`M._hpHoldWaits`). Left out of the list, because only the explorer
has them: a move of the sweep in flight (`explore.moving`) and the arrival settle (`explore.settling`;
with the explorer off the fought-room rule stands in for it); the swarm's tick (it runs only with the
explorer on, and the pick already refuses a swarm that is not idle).

**Who the holds speak for** (`M._holdVoice`, `M._holdEcho`, 008:2188, review 2026-12-04). The Hot
Springs cast echo and the three stall releases (Death's Demise, hidden health, and the bleed when the sweep
or the brazier asks; the swarm and the kite pass their own echo to `M._bleedHold`) say `[explore] ... moving
on` with the explorer on, as before, and `[brazier] ... the brazier pull` / `the brazier pull goes` with
it off. The hidden-health release is a `brazier` `release` record then (an `explore` `move on` record
with the explorer on), and a Hot Springs heal that is due but not cast is a `brazier` `hold` "no
bloodboil before the brazier pull".

**Under dementia with the explorer off** (the Dementia boon, Creville's Legacy; second review
2026-12-04). `MAP.current` is the dead-reckoning key, and only the explorer arms a step (`MAP.drArm`,
008:1809; 005's `MAP.drArrive` moves the reckoning only when armed), so every room is `dr:0,0` and a
room change cannot be seen. So every `gmcp.Room.Info` drops the fought-room stamp (`M._brazierNoteRoom`
with `MAP.drActive()`, 008:448). This fails closed: a look (`ql`) after the room cleared stops the pull
until the next fight there. A new fight ends the tried-room stamp, so one touch does not block the rooms
after it.

Not covered: the boon screen with the explorer off (`pausedAtBoon` is the explorer's). UNVERIFIED: a
stale `Char.Items` event of the old room and the new room's `gmcp.Room.Info` handled in one read could
stamp the new room with the old list; a GMCP capture of a move would settle it. Not yet seen in a wade.

Not fixed, reported by the 2026-12-04 review: the `BRAZIER` alias sends `clearqueue all;touch brazier`
(a `cq all` deletes a queued shield or move); the `M._expl*H` handler ids sit on the saved
`ataxia.mnemosyne`.

Tests: `src_new/tests/test_mnem_brazier.lua` (91 cases; the 2026-12-04 blocks run the real trigger 113,
the real `ataxiaBasher_tryAttack`, the real 009, 018 and basher/001 predicates, the real 008 and 017
holds, the explorer's real `gmcp.Room.Info`, "targets updated" and `sysLoadEvent` handlers, and under
dementia 005's real `gmcp.Room.Info` handler before 008's; each of 22 changes, 13 changes for the holds,
18 changes of the review fixes and 6 changes of the second review was broken back and a case failed.
The dementia case "a refused touch, then a new key learned in the next room" fails only when both the
refusal's and the fight's end of the tried room are taken out: with the explorer off every new key comes
from a fight).

- **Keyword** (`ataxiaTemp.mnemBrazierKey`): the head noun, lower case, of the first non-own denizen
  seen in a room with denizens (`M._learnBrazierKey`): the name is cut at its first comma and first
  " of ", then the last word is taken ("an acolyte of Life" -> `acolyte`; v4.7.508, because the
  plain last word gave `life` and the game refused it in every room). Re-learned from the summon
  line (`onBrazierSummon`, trigger 111). Cleared at run start, run end and ripple change. The
  ripple's boss (`M.run.boss`) is skipped (v4.7.509): the brazier cannot take a boss. The check is
  strict (`M._brazierIsBoss`, false when no boss is known), unlike `M._isBossName` for the chase.
- **Refused keyword** (v4.7.508): `I do not recognise anything called that here.` within 3 s of our
  send (`ataxiaTemp.mnemBrazierSentAt`) calls `M.onBrazierRefused` from the shared trigger
  `denizen_attacks_misc_lines/003_Target_Not_Here`. It drops the key and adds it to
  `ataxiaTemp.mnemBrazierBadKeys`, which `_learnBrazierKey` skips until the ripple changes. The send
  stamp is the gate because that line answers every targeted command.
- **Cooldown stamp** (`mnemBrazierAt`): set by the taxed line (trigger 112), not by the send. The
  ready line (trigger 113, `M.onBrazierReady`, v4.7.510) clears it, so the game line ends the
  cooldown; the 62 s count is the backstop (the stamps table above). It is also cleared at run start,
  never on a ripple change (the tattoo cooldown is game state).
- Lines and the UNCONFIRMED ones: `kb/mechanics/mnemosyne-affixes.md`, "Boon: Convocation".


---

## The funnel window owns its own clock (v4.7.282)

```
13:12:26.370  [swarm] in the funnel room -- fighting what follows (window 2s).
13:12:34      [swarm] trickle over (peak followers: 0) -- leaping our wall back in -> n.
```

**Peak followers: 0** -- nothing came, nothing was fought, and we stood in an empty room for eight
seconds of a two second window. Six seconds off every unproductive hit-and-run cycle.

Two faults:

1. **`S._enterFunnel` stamped `funnelAt` and scheduled nothing.** Every recovery state in `009`
   self-ticks on `RECOVER_TICK` -- eight call sites -- because v4.7.116 already learned that an
   event-driven tick starves in a quiet room. The funnel never got the same treatment. It does send
   a `ql`, which *usually* produces a room event and therefore a tick; with nothing following there
   is no combat, no arrival and no target change, so "usually" was the bug.
2. **`M._scheduleTick` is LAST-CALL-WINS.** It kills the pending timer and arms a new one, so even
   once the funnel branch computed `remain + 0.1`, another caller could push it out -- the explorer
   alone re-arms at 1.5s (the no-exit `ql`) and 3s (the told-zero hold). Chained, 2s becomes 8.

> **A shared single-slot timer where every caller assumes it owns the schedule cannot hold a
> deadline.**

Fixed with a DEDICATED `S._funnelT` -- armed at birth in `_enterFunnel`, re-armed whenever combat
refreshes the window, killed in `S.reset` -- rather than changing tick semantics globally to
"earliest wins", which would let an early tick undercut every deliberate deferral in the explorer
(the told-zero hold, the arrival settle, the no-exit `ql`). `_exploreTick` still re-decides
everything when it fires; the timer only guarantees that it fires.

**Note the two windows**: `FOLLOW_WINDOW` is 2s, `WALL_WINDOW` is 8s (behind our own icewall,
leakers trickle slower). An 8s wait in wall mode is correct, not this bug.
