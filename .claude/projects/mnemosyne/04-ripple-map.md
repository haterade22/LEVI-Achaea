# Ripple Map

Every Mnemosyne ripple ("level") is a fresh room layout, so the map builds a per-ripple room graph as you walk and wipes it whenever the ripple changes. Mnemosyne is an **unmapped instance** (`gmcp.Room.Info.area == ""`) so Mudlet's own mapper draws nothing — but `num`/`name`/`exits` still arrive over gmcp, so we plot rooms on a self-managed grid. Two files: `005_Ripple_Map.lua` is the pure graph + runtime hooks; `006_Ripple_Map_Window.lua` is the draggable grid widget. Everything hangs off `ataxia.mnemosyne.map` (aliased `local MAP`).

## Data model

Each room is a record keyed by its gmcp room `num` — **except under dementia, where the key is
our own dead-reckoned position instead** (`dr:2,1`; see *Dementia* below, v4.7.250). Everything
downstream treats the key as opaque, so both worlds use the same structures:

| Field | Type | Meaning |
|-------|------|---------|
| `num` | number | Room id (coerced to number — see below) |
| `name` | string | Room name from gmcp |
| `x`, `y` | number/nil | Grid coordinate (`+y` = north); `nil` until placed |
| `exits` | table | `dir -> dest` for **every** exit the game REPORTS |
| `edges` | table | `dir -> nbNum` for exits we've actually WALKED |
| `visited` | bool | `true` on a real arrival; `false` on a propagation stub |

The `exits`/`edges` split is the core of the model. **`exits`** is everything gmcp advertises for the room (used to detect unexplored exits and to place neighbours); **`edges`** is only the connections we've traversed (used for pathfinding, so BFS never routes through a door we haven't confirmed by walking it). A **`visited` room** is one we've physically arrived in via `onRoom`; an **unvisited stub** is a neighbour created coords-only by topology propagation — it exists on the grid but isn't drawn until we walk into it.

Direction handling is table-driven:

| Table | Maps | Use |
|-------|------|-----|
| `MAP.OFFSETS` | `dir -> {dx, dy}` | Planar placement (`north {0,1}`, `southeast {1,-1}`, …). `up`/`down`/`in`/`out` are non-planar: absent here, so they're tracked only as edges and never get a grid coord |
| `MAP.OPPOSITE` | `dir -> reverse dir` | Records the reverse walked edge; includes `up/down`, `in/out` |
| `DIRNORM` (`MAP.normDir`) | short/long/any-case -> canonical long form | e.g. `n`/`NORTH` -> `north`; returns `nil` for non-directions |
| `DIRSHORT` (`MAP.shortDir`) | long form -> short form | `north` -> `n`, `southwest` -> `sw`; used when queueing movement commands |

## onRoom flow

`MAP.onRoom(num, name, exits, moveDir)` records an arrival. Order of operations:

```
onRoom(num, name, exits, moveDir):
  num = tonumber(num) or num                 -- normalise the id
  from = rooms[current]                       -- room we came from (if any)
  create rooms[num] if absent, push onto order[]
  room.visited = true                         -- a real arrival, not a stub
  if name: room.name = name

  -- 1. Record REPORTED exits -- rebuilt fresh ONLY when gmcp named something (v4.7.263)
  if exits is a non-empty table: room.exits = {}    -- else KEEP what we have
  for d, dest in gmcp exits:
    nd = normDir(d)
    if nd: room.exits[nd] = tonumber(dest) or dest   -- coerce string dest -> number

  -- 2. Resolve which direction we moved to get here
  dir = normDir(moveDir)                              -- (a) explicit move dir
  if not dir and from: for d,dest in from.exits: if dest==num then dir=d   -- (b) exits-dest match
  if not dir and from and _lastMoveDir: dir = normDir(_lastMoveDir)        -- (c) fallback

  -- 3. Assign coordinates
  if origin == nil: origin = num; room.x, room.y = 0, 0     -- first room anchors at (0,0)
  elseif room.x == nil and from placed and dir known:
    room.x, room.y = from.x + OFFSETS[dir][1], from.y + OFFSETS[dir][2]
  -- else: keep whatever coord propagation already assigned

  -- 4. Record the walked edge BOTH ways
  if from and dir: from.edges[dir] = num; room.edges[OPPOSITE[dir]] = from.num

  -- 5. Fill in neighbours from the exit graph
  _propagate(room)

  current = num; _lastMoveDir = nil
```

### Notable behaviours

- **String-dest coercion (step 1).** gmcp reports exit destinations as **strings** (`exits = { north = "67701" }`). They are run through `tonumber` so they compare against numeric room `num`s. Without this, `"67701" == 67700` is always false and neither the exits-dest fallback (step 2b) nor propagation (step 5) ever matches anything.
- **Direction resolution is a three-tier fallback (step 2).** Prefer the explicit `moveDir`; else find the exit in the previous room whose dest equals this room's num; else fall back to the last movement direction captured from `sysDataSendRequest`. Only a resolved direction with an entry in `OFFSETS` yields movement-based coordinates.
- **Coordinates are sticky (step 3).** If a room already has an `x` (assigned by propagation before we walked in), `onRoom` keeps it rather than recomputing — so a stub's position doesn't jump when it's finally visited.
- **Edges are bidirectional (step 4).** Walking `north` from A to B records `A.edges.north = B` and `B.edges.south = A`, so BFS can route the return trip.

## Topology propagation — `MAP._propagate`

This is the load-bearing mechanism (added v4.7.44). Because the game hands us each room's full exit graph as `dir -> neighbour num`, once a room is placed we can position all of its neighbours **directly from the exit graph**, without ever having captured which way we moved:

```
_propagate(room):
  if room unplaced (room.x == nil): return
  for d, dest in room.exits:
    off = OFFSETS[d]
    if off and dest is a positive number and dest ~= room.num:
      nb = rooms[dest] or new stub { exits={}, edges={}, visited=false }
      if nb.x == nil:
        nb.x, nb.y = room.x + off[1], room.y + off[2]
```

Neighbours are created as **unvisited stubs** — coordinates only, no name or exits — and only start rendering (and gain their own exits) once they're actually visited via `onRoom`. This is what makes the grid fill in reliably even when the captured movement direction is unknown or wrong.

### The bug it fixed

Before propagation coerced dest ids, exit destinations (strings) were compared against numeric room nums, so `"67701" == 67700` was always false. No room past the origin ever received coordinates: only the origin got `(0,0)`, every other room stayed `x == nil`, and `mnem map status` reported `bounds=0,0,0,0` with a blank grid. Coercing dests to numbers (in both `onRoom` step 1 and the `type(dest) == "number"` guard here) is what lets propagation place real neighbours.

## Derived queries

| Function | Returns | Notes |
|----------|---------|-------|
| `MAP.unexploredExits(num)` | list of dirs REPORTED but not in `edges` | The exits we know about but haven't walked |
| `MAP.hasUnexplored(num)` | bool | `#unexploredExits > 0`; drives the gold "?" cell style |
| `MAP.path(fromNum, toNum)` | list of SHORT-dir steps, or `nil` | **BFS over WALKED `edges` only**; `{}` if already there, `nil` if unreachable |
| `MAP.bounds()` | `minx, maxx, miny, maxy` | **VISITED rooms only**, so unplaced/stub coords don't stretch the grid |

`MAP.path` walks the `edges` graph (never `exits`), reconstructs the route via a `from_of` predecessor map, and emits each hop through `shortDir` so the result is directly sendable (e.g. `{"w","s"}`). Restricting `bounds` to `r.visited` keeps the drawn window tight even though stubs carry coordinates.

## Dementia — when the room itself is a lie (v4.7.249, v4.7.250, v4.7.251)

Creville's Legacy is a **common** boon: *"You attack 20% faster but you have incurable
dementia."* It hallucinates the room wholesale — a real Achaea room name, a real room **number**,
NPCs who are not there, and invented exits — and all of it arrives through the same gmcp channel
the map trusts. There is no field that says "this is fake".

### 1. The 4×4 is evidence (`MAP.GRID`, `MAP.exitFitsGrid`)

Every ripple fits in a 4×4 box, so an exit whose destination would push the bounding box past 4
cells on either axis **cannot be a real exit of this ripple**. That fact previously lived only
in the renderer (`006`'s `LEVEL = 4`); the graph never used it.

It rejects only what it can *prove*: an unplaced or unknown room, a non-planar `up`/`down` (the
holding room's descent is real), and a box still smaller than the grid all pass. Never reject on
ignorance, or a half-mapped ripple refuses its own real exits. Consumed by `relayout`'s BFS
(a placement that would burst the box is refused, so the fake link never enters the coordinates)
and by the explorer's `usableUnexplored` (never spend a move + `MOVE_TIMEOUT` + retry on an exit
the geometry already rules out).

### 2. Dead reckoning — the room id is also a lie (`MAP.drActive`, `MAP.drArrive`)

The id is re-invented on every look, so keying by it is broken at the root: every look mints a
new room record, `MAP.current` changes without us moving (so `MAP.current ~= explore.fromRoom`
reads TRUE for a plain `ql` and never FALSE), and exit destinations never match any key we hold.

The one reliable input is **our own movement** — we know which direction we sent, and every way
a move can fail has its own line (`Room.WrongDir`, the wall line, the ice slip, the move
timeout). So position is dead-reckoned and the key becomes that position.

Deliberately a **key swap, not a parallel map**: `MAP.rooms`, `room.edges`, `MAP.path`,
`unexploredExits` and the whole sweep treat the key as opaque and keep working unchanged.

| Piece | Behaviour |
|---|---|
| `MAP.drActive()` | dementia up **and** in the tower (`MAP.drForce` overrides in tests) |
| `MAP.drArm(dir)` / `drDisarm()` | the reckoning is armed for **exactly one step** when a move is sent, consumed by the first event after it |
| `MAP.drArrive(exits)` | the whole arrival: advance, record. **Single owner** — runs from 005's `gmcp.Room` handler, registered before the explorer's, so it still sees `explore.moving` |
| `MAP.relayout` | coordinates parsed straight back out of the key; no BFS to mislead |
| `MAP.reset` | a new ripple restarts the reckoning at its own origin |

**Why the arm flag.** v4.7.250 first replaced the arrival test with "any room event while a move
is in flight". That is the same bug in a new hat: several room events land inside one move's
window, so the move ended early *and* the reckoning advanced again each time. The live log shows
`room clear -> moving e` eight times in five seconds. A token that gets **spent** is what
distinguishes the first event after a move from the rest; a predicate over current state cannot.

### 3. Track by exits (`MAP.parseExitsLine`, `MAP.onExitsLine`)

`You see exits leading northeast, southeast, and south.` is the only honest exit reading under
dementia: gmcp pairs each direction with an invented **destination**, while this line carries
directions and nothing else — exactly the half that survives.

**Both wordings** parse (v4.7.260) — the game says `a single exit leading northeast` for one and
`exits leading …` for two or more, and the singular is what a one-exit room prints. Trigger
`mnemosyne/063` matches both and is a one-line adapter so the parse stays unit-testable.
(`353_Real_Exits` had captured both since v4.7.75 into `ataxiaTemp.realExits`, which nothing ever
read — dead output is indistinguishable from a missing feature.)

**REPLACE under dementia, BACKFILL outside it** (v4.7.260). The ids differ in trustworthiness, not
the directions:

- **Dead reckoning on** — the ids are inventions, so the text is authoritative and *replaces* the
  set. A direction that stopped being reported is one the room does not have.
- **Dead reckoning off** — the ids are real and `relayout` needs them, so the text only *adds*
  directions gmcp did not give, storing `0` = "exit exists, destination unknown".

Not gated on dementia any more: in the tower gmcp's exit table is frequently empty, and CHANGELOG
v4.7.75 had already recorded that the text is the usable adjacency source there.

### 4. Zero is an answer (`MAP.onNoExits`, v4.7.263)

`There are no obvious exits.` is a **positive statement**, and until v4.7.263 nothing parsed it —
so an empty `room.exits` meant both "the room has none" and "we have not been told", and the
explorer re-asked forever. That was the boon-screen `ql` storm.

`room.exitsTextZero` records it and is **deliberately inert**: it never writes `room.exits`, and
no consumer of the exit graph reads it. **"No OBVIOUS exits" is not "no exits"** — the ripple's
holding room prints this line and still has the `down` the sweep descends by, so zeroing the table
would run `usableUnexplored` → nil → `_exploreStop` → `raiseEvent("basher disabled")`, i.e. combat
off in a no-flee instance. Its only job is to stop the asking. Retracted by any later exits line
for that key, and by `MAP.reset`.

### 5. A glance prints someone else's room (`MAP.onGlance`, v4.7.262)

`Glancing to the northwest, you see:` is followed by the **neighbour's** description and the
neighbour's exits line, and trigger 063 has no notion of whose room a line describes. Observed
live: room 67777, whose own description listed two exits, holding four — the extras being exactly
the glanced room's pair. Not cosmetic: text exits store as destination `0`, which reads as an
unwalked door, so the sweep would step through a door that does not exist.

`MAP._glanceSkip` is a **one-shot token** (not a time window — the glanced block prints its exits
line immediately, and a token that gets *spent* distinguishes the first line from the rest; same
reasoning as `MAP.drArm`). Trigger `mnemosyne/071` arms it; **both** `onExitsLine` and `onNoExits`
spend it. Expires at 3s and is cleared on arrival so a stale token cannot eat our own next line.

Deliberately **not** used to populate the glanced room: tempting, and a separate change with its
own failure modes (a glanced room has no id at all under dementia).

**v4.7.318 -- the token now also PUBLISHES.** The exits line a glance prints is information as
well as noise: it says which doors the neighbour has, and the explorer's lava recon needs exactly
that (the door it will leave by after entering). When `onExitsLine`/`onNoExits` spend the token
they call `publishGlance(dir, exits)` -> `ataxia.mnemosyne._onGlanceExits` (guarded, so 005 stays
independent of 008). `parseExitsLine` returns a SET keyed by long direction, not a list.

### 6. The empty push is silence, not a denial (v4.7.263)

`MAP.onRoom` rebuilt `room.exits` from the gmcp table on **every** push, and 005's handler runs
before the explorer's — so in the tower, where that table is empty, each push erased whatever the
prose had just supplied. Combined with the explorer's unbounded arrival `ql`, that closed a loop:
ask → wipe → find nothing → ask again, ~15 room descriptions in half a second.

The wipe's *purpose* is retained: a non-empty push replaces exactly as before, so a direction gmcp
stops naming is still dropped, and a demented push (which always names directions) still overrides
completely. An **empty or absent** table now changes nothing.

Chosen over per-direction `gmcp`/`text` provenance, which is more powerful and strictly riskier —
it lets a leaked exit survive indefinitely and turns the demented exit set from a snapshot into a
union. "An empty push changes nothing" is the smallest rule that breaks the loop.

### 7. Registered on `gmcp.Room.Info`, not the prefix (v4.7.263)

Mudlet raises the `gmcp.Room` **prefix** for every sub-event — `Room.Players`, `Room.AddPlayer`,
`Room.RemovePlayer`, `Room.WrongDir` — and 005's handler acted on all of them using whatever
`gmcp.Room.Info` happened to be left over. Consequences, all real:

- **another player walking in** rebuilt our exits (and fed the `ql` storm);
- **`Room.WrongDir` advanced the dead reckoning** — `drArrive` consumed the arm and credited a
  step for a move the server had just *refused*;
- a non-Info push looked like an **arrival** to the explorer, clearing `moving` and killing the
  move timer mid-move.

**The obvious guard does not work and must not be used**: `if not gmcp.Room.Info then return end`
(as at `update_stuff/002_ataxia_Room_Update.lua:39`) tests whether the *table exists*, not whether
*this event* was an Info — and the table persists after the first room push, so it is dead code
from the second room onward. 005 already had exactly that non-guard. Registering on the sub-event
is unambiguous.

008's arrival handler moved in the same change: it is where the arrival decision is actually made,
so 005 declining alone would have changed nothing. A two-line handler stays on the prefix purely
for `MAP.autoShow()`.

## Reset & re-seed

The map's lifecycle is driven by two events, both independent of telemetry reporting:

| Event | Handler | Effect |
|-------|---------|--------|
| Ripple number changes | `MAP.onRipple(n)` | `MAP.reset()` (wipe graph), set `_ripple = n`, **re-seed** the current room from gmcp, `render()` |
| Fresh Mnemosyne entry | `gmcp.Room` handler | `MAP.reset()` + clear `_ripple` on the `inMnem()` rising edge (`_wasInMnem` tracks it) |

```
onRipple(n):
  if n ~= nil and n ~= _ripple:
    reset()
    _ripple = n
    if inMnem() and gmcp.Room.Info:            -- RE-SEED
      onRoom(Info.num, Info.name, Info.exits, nil)
    render()
```

`MAP.reset()` clears `rooms`, `order`, `current`, `origin`, and `_lastMoveDir`. The **re-seed is essential**: the "You wade N ripples deep…" line fires while you are *already standing* in the new level's first room, so a bare reset would leave the map blank until you took a step. Re-seeding from `gmcp.Room.Info` immediately plots (and propagates) the arrival room.

### Notable behaviours

- **`MAP.inMnem()` gate.** True when `ataxiaBasher.inMnemosyne` is set **OR** a telemetry run is active (`ataxia.mnemosyne.run.active`). The survey flag is set opportunistically and can be missed between floors, so either signal counts — the map works with reporting fully off.
- **Movement capture (`sysDataSendRequest`).** While `inMnem()`, the outgoing command's trailing word is matched (`(%a+)%s*$`), normalised, and stored in `MAP._lastMoveDir` — the movement aliases send `".. <dir>"`, so this recovers the direction the exits-dest fallback and step-2c use. It's self-correcting: the last movement command before the room change wins.
- **Room hook (`gmcp.Room`).** On every room change it resets on a fresh Mnemosyne entry, calls `autoShow()`, then (if `inMnem()`) `onRoom(Info.num, Info.name, Info.exits, _lastMoveDir)` + `render()`.
- **WADE STATUS drives the reset.** `M.onGo()` (trigger 006) fires for telemetry OR just for the map — it's gated `M._auto() or ataxiaBasher.inMnemosyne` and always issues `send("wade status", false)`. That pulls the ripple line even with reporting off, so `M.onRipple(n)` (which calls `map.onRipple(n)` *before* its own `_auto()` gate) still drives the per-ripple wipe. See [01-architecture.md](01-architecture.md) for the full run/GO! lifecycle.

## Widget — `006_Ripple_Map_Window.lua`

A draggable grid mini-map. `MAP.build()` wraps an `Adjustable.Container` named `ataxia.mnemosyne.map.window` (position auto-persists by that name) holding a `Geyser.Container`; `MAP._cell(id)` lazily creates the per-cell `Geyser.Label`s. Build is wrapped in `pcall` and retried on `sysLoadEvent` in case `main` wasn't ready.

`MAP.render()` draws a **fixed `LEVEL = 4` × 4 grid** — every Mnemosyne ripple is a 4×4 room layout, so the whole frame is shown rather than auto-sizing to visited rooms. `+y` (north) is at the top. The frame extent is the bounds of the visited rooms **plus the "frontier"** (grid positions of unvisited rooms that a visited room's unwalked exit points at — `r.x/r.y + OFFSETS[unexploredExit]`), so it aligns toward where real rooms are; `fit()` then pads each axis up to 4, or windows on the current room if the graph ever spans wider than 4 (loop/inconsistency).

Every one of the (usually 16) cells is drawn. A **visited** room's cell uses a priority style branch (`r.num == MAP.current` → `elseif hasUnexplored` → else), so the current room is always green even when it has unwalked exits:

| Cell | Style |
|------|-------|
| Current room (`r.num == MAP.current`) | green (`STYLE.current`) |
| The SAFE room, a door of the current room (2026-12-04, below) | cyan, bold border, text `SAFE` (`STYLE.safe`), `006_Ripple_Map_Window.lua:316` |
| Known lava room (`ataxia.mnemosyne.roomIsLava`), not current (v4.7.546) | orange-red (`STYLE.lava`), `006_Ripple_Map_Window.lua:165` |
| Visited room with unexplored exits (`hasUnexplored`) | gold-bordered (`STYLE.unexplored`) |
| Other visited room | grey (`STYLE.room`) |
| A door of the current room into a room never entered (2026-12-04, below) | violet, text `NEW` (`STYLE.new`), `006_Ripple_Map_Window.lua:331` |
| **Unvisited grid position** | dim (`STYLE.placeholder`) |

The `"?"` marker is set **separately** — `lbl:echo(MAP.hasUnexplored(r.num) and "?" or "")` runs unconditionally for visited cells, independent of the style branch. So any room with a reported-but-unwalked exit shows `?`, **including the green current room** (the common case — you've just arrived and haven't walked its other exits yet); a fully-explored room shows nothing.

**Lava marker (v4.7.546, `006_Ripple_Map_Window.lua:159-171`).** The label text is `~` for a known lava room and `~?` when it also has an unwalked door; the current lava room keeps the green `STYLE.current` but shows the same text; the tooltip ends with ` -- LAVA`. The predicate `roomIsLava` (`008_Explorer.lua:671`, backed by `lavaRooms`, cleared per ripple) is read at render time through a guard, because 008 loads after 006. Display only: the lava escape still walks forward through the room, so the lava room's own `?` usually disappears (the escape walks its door). The map redraws on every `gmcp.Room.Info` (`005_Ripple_Map.lua:812`), so the mark written by `onLava` while we stand in the room shows after we leave it.

### The current room's doors: SAFE and NEW (2026-12-04)

> "if I walk into a room and see an exit n and ne the map shows like a color for a new room we have not gone into yet and another color for a room that we just left from (maybe write SAFE in the box). So when I look at it I know which room to run to." -- the maintainer, 2026-12-04, wading.

`MAP.exitMarks()` (`006_Ripple_Map_Window.lua:185`) marks the cells around the current room, keyed `"x,y"`:

| Mark | Which cell | Source |
|---|---|---|
| `safe` | the grid position of the room the escape runs to (its own `x,y`; else current + the offset of its door) | **`S.safeRoom()` only** (`mnemosyne/009`:3857, read under `pcall`). The map never guesses: the SAFE box is the room the ESCAPE button, the pull and the escape ladder take. Its three tiers: [07-explorer.md](07-explorer.md), "The SAFE room and the player's ESCAPE" |
| `new` | each planar door of the current room (`cur.exits`, `MAP.OFFSETS`) whose destination is not a visited room | the graph of 005 |

`MAP.render()` paints a `safe` mark on a visited, non-current room (`STYLE.safe`, text `SAFE`, tooltip `<name> -- SAFE: the escape runs here (<dir>)`) and a `new` mark on an unvisited cell (`STYLE.new`, text `NEW`, tooltip `NEW: a room we never entered (<dir>)`). The SAFE style wins over lava (a lava room is never SAFE: `S.safeRoom` refuses it) and over the gold `?`. The current room keeps its green and its `?`. The colours are bright borders with white text, readable on the dark window (`rgba(0,0,0,235)`).

**Refresh.** `render` runs on every `gmcp.Room.Info` (005), and stores `MAP.marksSignature(marks)` in `ataxiaTemp.mnemMapMarksSig`. The SAFE room also moves without a room change (a pull starts, a retreat is spent, a room turns out to be lava), so a `gmcp.Char.Vitals` handler (`ataxiaTemp.mnemMapMarksH`, 006:451) calls `MAP.refreshMarks()`: it re-renders only when the signature changed, and refreshes the buttons. Inside the tower only.

### The buttons: ESCAPE and HIT AND RUN (2026-12-04)

The map's cell and button colours are the model of the UI style manual (`.claude/projects/gui/style-guide.md`): change a colour there first, then here (gate `tools/check_style_guide.py`).

`MAP.buildButtons()` (006:100) shrinks the grid container by `BUTTON_BAR` (26 px) and puts a bar of two `Geyser.Label`s under it: **ESCAPE** (`MAP.pressEscape` -> `S.playerOut`, the same as `mnem out`) and **HIT AND RUN** (`MAP.pressHitRun` -> `S.hitRunToggle`, the same as `mnem swarm hitrun now`). The labels are GUI objects, so they live in `ataxiagui.rippleMap`, never under the saved `ataxia` (`docs/adrs/001-no-gui-objects-in-saved-state.md`). `MAP.build` calls it; so do the load line and `sysLoadEvent`, because `MAP.build` returns early when the window exists (a script reload). `MAP.buttonState()` (006:144) reads the state with no side effect: `ESCAPE: LEAVING` / `HEALING` / `GOING BACK` (red, lit) while an order runs (`ataxiaTemp.mnemOut.stage`), `HIT AND RUN: ON` (amber, lit) while the player's press holds, `HIT AND RUN (running)` while an automatic cycle runs. What the buttons do: [07-explorer.md](07-explorer.md), "The SAFE room and the player's ESCAPE" and "The player's HIT AND RUN and the room rate".

A visited cell's tooltip is the room name, and its `setClickCallback(function() MAP.walkTo(r.num) end)` uses a **direct function** (not a name-string callback) so it always resolves. Placeholder cells are inert — a no-op click callback and an `"unexplored"` tooltip.

### Click-to-walk

`MAP.walkTo(num)` computes `MAP.path(current, num)`. On `nil` it echoes `No known path to that room` (you haven't walked a route there yet); on a non-empty path it queues the moves through the game's **free queue** — `send("queue addclear free <first>")` then `send("queue add free <step>")` for the rest — the same mechanism the movement aliases use, so moves execute one per balance in order.

### Show / hide & diagnostics

| Function | Purpose |
|----------|---------|
| `MAP.autoShow()` | Shows the window when `_enabled()` and `inMnem()`, else hides it. Called from the room hook and on load. Note: 006's local `inMnem()` checks **only** `ataxiaBasher.inMnemosyne`, stricter than `MAP.inMnem()` |
| `MAP.toggle(state)` | Flips `ataxia.settings.reporting.mapEnabled` (`mnem map on\|off`), saves settings, re-runs `autoShow()` |
| `MAP._enabled()` | Reads `mapEnabled` from `_cfg()`, defaulting to `true` |
| `MAP.status()` | `mnem map status` diagnostic — echoes `inMnem`/`enabled`/`rooms`/`visited`/`placed`/`current`/`lastMove`/`ripple`/`bounds`, **and** dumps the raw `gmcp.Room.Info.exits` (`dir->dest`) so you can tell at a glance whether the game hands real neighbour room-nums (usable for propagation) or unmapped placeholders |

## Testing

The widget (006) needs `Geyser`/`main` and Adjustable containers; its tests run the real `MAP.render` with fake labels: the lava marker in `test_mnemosyne.lua` ("ripple map lava marker"), and the SAFE and NEW doors and the two buttons in `test_wade_map_escape_2026_12_04.lua` ("the ripple map: SAFE and NEW doors, and the buttons", with the real 005, 006 and 009). The pure graph in 005 is covered in [`test_mnemosyne.lua`](../../../src_new/tests/test_mnemosyne.lua) under the `describe("ripple map graph")` block. Locked-in behaviours:

| Test | Locks in |
|------|----------|
| assigns grid coordinates by direction of travel | movement-based placement from a known `moveDir` |
| infers direction from the previous room's exits when moveDir is nil | the exits-dest fallback (step 2b) |
| positions neighbours from the exit graph before they're visited | `_propagate` creates placed unvisited stubs; the stub keeps its coord on arrival |
| coerces string exit dest ids so exits-dest inference still matches | the `tonumber` dest coercion (the propagation bug fix) |
| marks exits reported but not walked as unexplored | `unexploredExits` / `hasUnexplored` (exits minus edges) |
| pathfinds back through walked edges as short directions | BFS over `edges` returning `{"w","s"}` |
| returns nil for an unreachable room | islanded room with no edges -> `nil` path |
| resets the graph only when the ripple number changes | `onRipple` keeps on same `n`, wipes on new `n` |
| re-seeds the current room from gmcp after a ripple reset | reset + `onRoom` from `gmcp.Room.Info` (current becomes the new room) |
| normalises and shortens directions | `normDir` / `shortDir` |

All Mudlet I/O is mocked; the graph is exercised by calling `MAP.onRoom` / `MAP.onRipple` / `MAP.path` directly.

---

See also: [01-architecture.md](01-architecture.md) (run lifecycle, gating, event flow), [02-reporting.md](02-reporting.md) (HTTP queue + Reporter API), [03-parsing-triggers.md](03-parsing-triggers.md) (trigger→handler wiring).
