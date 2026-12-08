--- test_swarm_tactics.lua — Mnemosyne swarm tactics (mnemosyne/009)
-- Pure-logic tests: threshold resolution, back-direction validation, the
-- assess -> pull -> funnel -> reenter state machine, decorator consumption,
-- hold hygiene, and resets. Timer-fired paths (fallback/hold timeouts) are
-- validated in-game; everything here is deterministic.

ataxia_isMaintainer = function() return true end -- the maintainer's bracers (misc_scripts/038); the runner puts it back
require("mock_mudlet")

-- Controllable clock (009 prefers getEpoch when present).
local clock = 10000
function getEpoch() return clock end

-- Recording stubs. The mock's own `send` (with its capture buffer that test_example
-- asserts on) is restored at the END of this file -- test files share one Lua state and
-- discovery order differs between Windows (dir) and CI (find), so a leaked override
-- breaks whoever runs after us.
local _mockSend = send
local sent = {}
-- A move goes out as `setalias lvmove <body>` + `queue addclear free lvmove` (v4.7.515). The
-- recorders below write the queue line WITH the body the server will run, from the real helper's
-- own record, so an assertion names the whole move: "queue addclear free lvmove <stand/leap n>".
-- The `setalias lvmove ...` row itself is not recorded (nil), so a count of a move counts it once;
-- the tests of the helper's own sends ("an escape move is one queue entry") record raw.
local function moveNorm(cmd)
  if type(cmd) == "string" and cmd:find("^setalias lvmove ") then return nil end
  if type(cmd) == "string" and cmd == "queue addclear free lvmove" then
    local a = ataxiaTemp and ataxiaTemp.chainAlias and ataxiaTemp.chainAlias.lvmove
    return "queue addclear free lvmove <" .. tostring(a and a.text) .. ">"
  end
  return cmd
end
-- A decorated attack ends in the raw queue line; show it with the alias body it runs.
local function withAlias(cmd)
  local a = ataxiaTemp and ataxiaTemp.chainAlias and ataxiaTemp.chainAlias.lvmove
  return (cmd:gsub("queue addclear free lvmove$", "lvmove <" .. tostring(a and a.text) .. ">"))
end
function send(cmd) table.insert(sent, moveNorm(cmd)) end
local armed = {}
local scheduled = {}

-- GMCP + vitals mocks (indoors flag, panic HP)
gmcp = { Room = { Info = { details = {} } } }

-- Mock mnemosyne core (008/005/004 surface that 009 touches).
local cfg = { swarm = { enabled = true, threshold = 3 } }
local MAP = {
  current = nil,
  rooms = {},
  OFFSETS = { north = {0,1}, south = {0,-1}, east = {1,0}, west = {-1,0},
              northeast = {1,1}, northwest = {-1,1}, southeast = {1,-1}, southwest = {-1,-1} },
  OPPOSITE = { north = "south", south = "north", east = "west", west = "east",
               northeast = "southwest", southwest = "northeast",
               northwest = "southeast", southeast = "northwest",
               up = "down", down = "up" },
}
local LONG = { n = "north", s = "south", e = "east", w = "west", d = "down", u = "up",
               ne = "northeast", nw = "northwest", se = "southeast", sw = "southwest" }
local SHORT = {}
for s, l in pairs(LONG) do SHORT[l] = s end
function MAP.normDir(d) return LONG[d] or (SHORT[d] and d) or nil end
function MAP.shortDir(d) return SHORT[d] or d end

local mobs = 0
local disarmed = 0
ataxia = { settings = { separator = ";" }, vitals = { hpp = 100 } }
ataxia.mnemosyne = {
  map = MAP,
  run = { ripple = 1 },
  explore = { on = true, pausedAtBoon = false, fromRoom = nil, fromDir = nil,
              lavaRooms = {}, lavaEdges = {} },
  -- Same reason as the lava stand-ins below: S.onTick consults this, so leaving it out would
  -- make the pause tests pass against an absent guard (v4.7.263). Mirrors 008's real one.
  _navRefusal = function()
    return ataxia.mnemosyne.explore.pausedAtBoon and "paused at the boon screen" or nil
  end,
  -- Faithful minimal stand-ins for the predicates that live in 008 (not loaded here). The
  -- swarm's escape routes consult these, so without them the lava guards are simply absent
  -- and the tests would pass while the guard did nothing.
  roomIsLava = function(k)
    return k ~= nil and ataxia.mnemosyne.explore.lavaRooms[k] == true
  end,
  edgeIsLava = function(num, dir)
    local nd = MAP.normDir(dir)
    if num == nil or not nd then return false end
    local e = ataxia.mnemosyne.explore.lavaEdges[num]
    if e and e[nd] then return true end
    local r = MAP.rooms[num]
    local dest = r and r.exits and r.exits[nd]
    if type(dest) == "number" and dest > 0 then
      return ataxia.mnemosyne.explore.lavaRooms[dest] == true
    end
    return false
  end,
  _cfg = function() return cfg end,
  _roomHasDenizens = function() return mobs > 0 end,
  _denizenCount = function() return mobs end,
  _scheduleTick = function(d) table.insert(scheduled, d or 0.5) end,
  _tacticalArm = function(dir) table.insert(armed, dir) end,
  _disarmMove = function() disarmed = disarmed + 1 end,
  _exploreEcho = function() end,
  echo = function() end,
  _captureLines = function(opts) opts.onDone({ "line one", "line two" }) end,
}
ataxiaBasher = { enabled = true }
ataxiaTemp = {}
found_target = false

-- S._afflicted consults the PvE curing profile to tell a PARKED affliction (one we have
-- decided not to cure, so it must not hold the recovery hover) from a real one. Loaded
-- explicitly rather than relying on test_bash_curing_profile.lua having run first --
-- the runner sorts filenames, so that ordering is incidental, not a contract.
if not ataxia_bashCuringPrios then
  local okp = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/ataxia/008_Bash_Curing_Profile.lua")
  if not okp then error("Failed to load bash curing profile") end
end

-- The movement chain alias (ataxia_queueChain, ataxia/003, v4.7.515) is the real one, loaded here
-- rather than left to whichever file ran first: without it 009 sends its old raw fallback.
do
  local okq, errq = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/ataxia/003_Queueing_Related.lua")
  if not okq then error("Failed to load queueing: " .. tostring(errq)) end
end

local file = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/009_Swarm_Tactics.lua"
local ok, err = pcall(dofile, file)
if not ok then error("Failed to load swarm tactics file: " .. tostring(err)) end
local S = ataxia.mnemosyne.swarm
local swarmRoomH = ataxiaTemp.mnemSwarmRoomH -- the id the load left on ataxiaTemp (the fixture clears the table; 009 SD2)
local M = ataxia.mnemosyne

-- Grid fixture: room 100 (funnel, cleared) north of us -> we walked north INTO
-- room 200 (the swarm room). fromDir = "n", so back = south, forward = north.
local function fixture(count)
  S.onRipple()
  sent, armed, scheduled = {}, {}, {}
  ataxiaTemp = {}
  clock = 10000
  disarmed = 0
  S._lastEmergencyAt = nil
  gmcp.Char = nil
  target = nil            -- basher's current-target global (progress check)
  ataxiaBasher_dsGet = nil
  -- onRipple deliberately preserves wall memory within a ripple, so tests must
  -- clear it explicitly for isolation.
  S.wallRaised = {}
  M.explore.lavaRooms, M.explore.lavaEdges = {}, {}
  M.explore.pausedAtBoon = false -- v4.7.263: the pause is per-test state
  S._wallsRipple = nil
  S.tumbleResolvedAt = nil -- fixture rewinds the clock; this must go with it
  S._rp = nil -- v4.7.389: the recovery watch is keyed to recoverStarted, which the clock rewind reuses
  S._diagAt = nil -- v4.7.390: same clock
  S._meltRoom, S._meltTries = nil, nil
  S._meltGaveUp, S.wallSeenAt, S._meltFirstAt = {}, {}, nil -- 2026-12-07
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end -- v4.7.515: the watch is per-test
  -- v4.7.321: the hover/escape clocks. A stamp left by an earlier test sits in this test's FUTURE
  -- once the clock rewinds, and reads as fresh evidence (a flightUpAt >= recoverStarted is "up").
  S.flightUpAt, S.hoverSeenUpAt, S._escapeStartedAt, S._strayLandAt = nil, nil, nil, nil
  gmcp.Room.Info.name = nil
  mobs = count or 3
  MAP.current = 200
  MAP.rooms = {
    [100] = { visited = true, exits = { north = 200 } },
    [200] = { visited = true, exits = { south = 100 } },
  }
  M.explore.on = true
  M.explore.fromRoom = 100
  M.explore.fromDir = "n"
  M.run.ripple = 1
  cfg.swarm = { enabled = true, threshold = 3 }
  ataxiaBasher.enabled = true
  ataxiaBasher.manual = true
  gmcp.Room.Info.details = {}
  ataxia.vitals = { hpp = 100 }
  ataxia.afflictions = {}
  mnemRollHide = false
  mnemTerrorSkies = false -- v4.7.447
  M.run.boss = nil
end

describe("swarm threshold resolution", function()
  it("uses the flat threshold by default", function()
    fixture()
    expect(S.threshold()).toBe(3)
  end)
  it("switches to the deep threshold at/past deepAt", function()
    fixture()
    cfg.swarm.deepAt, cfg.swarm.deepThreshold = 10, 4
    M.run.ripple = 9
    expect(S.threshold()).toBe(3)
    M.run.ripple = 10
    expect(S.threshold()).toBe(4)
  end)
end)

describe("swarm _backDir validation", function()
  it("returns short back, long back and short forward for a valid walked edge", function()
    fixture()
    local sb, lb, sf = S._backDir()
    expect(sb).toBe("s")
    expect(lb).toBe("south")
    expect(sf).toBe("n")
  end)
  it("rejects a non-planar entry (holding room's down)", function()
    fixture()
    M.explore.fromDir = "d"
    expect(S._backDir()).toBe(nil)
  end)
  it("rejects when adjacency does not match (stale fromDir)", function()
    fixture()
    MAP.rooms[200].exits.south = 150 -- reported exit leads elsewhere
    expect(S._backDir()).toBe(nil)
  end)
  it("rejects when we never left the from-room", function()
    fixture()
    MAP.current = 100
    M.explore.fromRoom = 100
    expect(S._backDir()).toBe(nil)
  end)
end)

describe("swarm assess -> pull", function()
  it("starts a pull at threshold with a valid route", function()
    fixture(3)
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmPullDir).toBe("s")
    expect(S.pulls[200]).toBe(1)
  end)
  it("does not engage below threshold", function()
    fixture(2)
    expect(S.onTick()).toBeFalse()
    expect(S.state).toBe("idle")
  end)
  it("fights in place when there is no valid pull route", function()
    fixture(4)
    M.explore.fromDir = "d" -- entered via the holding room's down
    expect(S.onTick()).toBeFalse()
    expect(S.noTactics[200]).toBeTrue()
    expect(S.state).toBe("idle")
  end)
  it("gives up after MAX_PULLS and marks the room no-tactics", function()
    fixture(3)
    S.pulls[200] = 3 -- budget already spent
    expect(S.onTick()).toBeFalse()
    expect(S.noTactics[200]).toBeTrue()
  end)
  it("does nothing when the swarm config is off", function()
    fixture(5)
    cfg.swarm.enabled = false
    expect(S.onTick()).toBeFalse()
    expect(S.state).toBe("idle")
  end)
end)

describe("swarm decorate (pull consumption)", function()
  it("appends the back-dir once, arms the hold, and clears stale targeting", function()
    fixture(3)
    S.onTick() -- arms the pull
    found_target = true
    local cmd = withAlias(S.decorate("infuse fire; drawslash t sternum", ";"))
    expect(cmd).toBe("infuse fire; drawslash t sternum;lvmove <stand/s>")
    expect(ataxiaTemp.swarmPullDir).toBe(nil) -- one-shot consumed
    expect(ataxiaTemp.swarmHold).toBeTrue()
    expect(found_target).toBeFalse()
    expect(armed[1]).toBe("s") -- explorer in-flight machinery armed
    local again = S.decorate("attack", ";")
    expect(again).toBe("attack") -- no double decoration
  end)
  it("passes commands through untouched when idle", function()
    fixture(0)
    expect(S.decorate("attack", ";")).toBe("attack")
  end)
end)

describe("swarm funnel phase", function()
  local function pullAndArrive()
    fixture(3)
    S.onTick()
    S.decorate("attack", ";")
    MAP.current = 100 -- arrived in the funnel room
    mobs = 0
    S.onTick() -- pulling -> funnel
  end

  it("enters funnel on arrival, clears the hold, and quicklooks", function()
    pullAndArrive()
    expect(S.state).toBe("funnel")
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(sent[#sent - 1]).toBe("ql")
    expect(sent[#sent]).toBe("diagnose") -- v4.7.390: we just left a swarm
  end)
  it("holds navigation while followers are being fought", function()
    pullAndArrive()
    mobs = 2
    expect(S.onTick()).toBeTrue()
    expect(S.peakFollowers).toBe(2)
    expect(S.state).toBe("funnel")
  end)
  it("holds navigation through the empty follow window", function()
    pullAndArrive()
    mobs = 0
    local armedAtBirth = S._funnelT
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("funnel")
    -- The DEDICATED timer, not M._scheduleTick (v4.7.282). The shared tick is last-call-wins:
    -- it kills whatever is pending, so an unrelated caller re-arming it at 1.5s or 3s pushed
    -- this deadline out. A live 2s window measured EIGHT seconds that way.
    --
    -- Compared against the birth-armed id on purpose: asserting only that SOME timer exists
    -- passes even if this branch goes back to the shared tick, because the birth timer is
    -- still pending. That is exactly the break-back this test failed to catch first time.
    expect(S._funnelT ~= nil).toBeTrue()
    expect(S._funnelT ~= armedAtBirth).toBeTrue()
  end)

  -- THE BUG ITSELF: the window is armed when we ENTER the funnel, not merely when a tick
  -- happens to reach the branch. Nothing follows us, so there is no combat, no arrival and no
  -- target change -- an event-driven tick has nothing to fire it, and the deadline was owned
  -- by nobody. Every recovery state in this file has self-ticked since v4.7.116; the funnel
  -- never got the same treatment.
  it("arms the window clock on ENTERING the funnel, before any tick", function()
    pullAndArrive()
    expect(S.state).toBe("funnel")
    expect(S._funnelT ~= nil).toBeTrue()
  end)

  it("restarts the clock when combat refreshes the window", function()
    pullAndArrive()
    mobs = 2
    local first = S._funnelT
    S.onTick()
    expect(S._funnelT ~= nil).toBeTrue()
    expect(S._funnelT ~= first).toBeTrue() -- re-armed, not left on the original deadline
  end)

  it("kills the clock when the tactic resets", function()
    pullAndArrive()
    expect(S._funnelT ~= nil).toBeTrue()
    S.reset("test")
    expect(S._funnelT).toBe(nil)
  end)
  it("re-enters the swarm room once the window expires", function()
    pullAndArrive()
    mobs = 0
    clock = clock + 10 -- well past FOLLOW_WINDOW
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("reenter")
    expect(armed[#armed]).toBe("n") -- forward = original entry direction
    expect(sent[#sent]).toBe("queue addclear free lvmove <stand/leap n>") -- tactical moves always LEAP (wall-safe)
  end)
  it("resets if we somehow end up in a third room", function()
    pullAndArrive()
    MAP.current = 300
    expect(S.onTick()).toBeFalse()
    expect(S.state).toBe("idle")
  end)
end)

describe("swarm reenter -> re-assess", function()
  it("re-assesses the swarm room and pulls again while still crowded", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick() -- funnel
    clock = clock + 10; S.onTick()          -- reenter
    MAP.current = 200; mobs = 3             -- back in, still 3 mobs
    expect(S.onTick()).toBeTrue()           -- pull #2 begins
    expect(S.state).toBe("pulling")
    expect(S.pulls[200]).toBe(2)
  end)
  it("hands back to the normal fight when the room thinned out", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick()
    clock = clock + 10; S.onTick()
    MAP.current = 200; mobs = 2
    expect(S.onTick()).toBeFalse() -- below threshold: normal explorer flow fights here
    expect(S.state).toBe("idle")
  end)
end)

describe("swarm stage 2 — icewall (indoors)", function()
  it("routes to wall mode indoors and decorates with point+leap in one entry", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("pulling")
    expect(S.mode).toBe("wall")
    local cmd = withAlias(S.decorate("attack", ";"))
    expect(cmd).toBe("attack;lvmove <stand/point bracers417868 south/leap s>")
  end)

  it("holds through the longer wall window", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick() -- funnel behind the wall
    clock = clock + 5 -- past FOLLOW_WINDOW, inside WALL_WINDOW
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("funnel")
  end)

  it("re-enters by LEAPING our own wall -- the icewall stays up", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick()
    clock = clock + 20 -- past WALL_WINDOW
    S.onTick()
    expect(S.state).toBe("reenter")
    expect(sent[#sent]).toBe("queue addclear free lvmove <stand/leap n>")
    expect(S.wallRaised[200]).toBe("south") -- wall memory (the walled edge) survives the cycle
  end)

  it("goes leap-only on the next escape while our wall still stands", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    S.onTick()
    expect(withAlias(S.decorate("attack", ";"))).toBe("attack;lvmove <stand/point bracers417868 south/leap s>")
    MAP.current = 100; mobs = 0; S.onTick()  -- funnel
    clock = clock + 20; S.onTick()           -- reenter (leap back in)
    MAP.current = 200; mobs = 3
    S.onTick()                                -- re-assess: pull #2, wall still up
    expect(withAlias(S.decorate("attack", ";"))).toBe("attack;lvmove <stand/leap s>") -- no point: eq-only escape
  end)

  it("melts the wall once the room is done: hold armed, cleared only on CONFIRMATION", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick()
    clock = clock + 20; S.onTick()           -- reenter
    MAP.current = 200; mobs = 0              -- back in, everything is dead
    expect(S.onTick()).toBeTrue()            -- consumed: the melt must not be wiped by a nav move
    expect(sent[#sent]).toBe("queue addclear free point bracers151113 at icewall")
    expect(ataxiaTemp.swarmHold).toBeTrue()  -- a roamer's addclearfull must not wipe the queued melt
    expect(S.wallRaised[200]).toBe("south")  -- NOT cleared optimistically (review HIGH)
    S.onWallMelted()                          -- "You send a lash of fire..." landed
    expect(S.wallRaised[200]).toBe(nil)
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(S.onTick()).toBeFalse()           -- next tick hands navigation back
  end)

  it("re-sends a wiped/whiffed melt, then gives up after bounded retries", function()
    fixture(0)
    S.wallRaised[200] = "south"
    MAP.current = 200
    local melts = 0
    for _ = 1, 4 do
      expect(S.onTick()).toBeTrue()          -- each attempt consumes the tick + re-sends
    end
    for _, c in ipairs(sent) do
      if c == "queue addclear free point bracers151113 at icewall" then melts = melts + 1 end
    end
    expect(melts).toBe(4)
    expect(S.onTick()).toBeFalse()           -- budget spent: leave the wall
    -- No icewall line since the first try: the memory may be a send-time guess, so it goes (as before).
    expect(S.wallRaised[200]).toBe(nil)
  end)

  -- 2026-12-07 (the Margam wade): the room showed the wall after the first melt try, so it still
  -- stands: it stays known -- the sweep's walk on that edge leaps it (008 M._exploreMove) -- and the
  -- melt does not start again in this room.
  it("a give-up keeps a wall the room showed since the first try, and melts no more there", function()
    fixture(0)
    S.wallRaised[200] = "south"
    MAP.current = 200
    expect(S.onTick()).toBeTrue()            -- try 1 at `clock`
    S.wallSeenAt = { [200] = clock + 1 }      -- "...An icewall is here, blocking passage to the south. ..."
    clock = clock + 2
    for _ = 1, 3 do expect(S.onTick()).toBeTrue() end
    expect(S.onTick()).toBeFalse()
    expect(S.wallRaised[200]).toBe("south")
    expect(S._meltGaveUp[200]).toBeTrue()
    expect(S.onTick()).toBeFalse()
    local melts = 0
    for _, c in ipairs(sent) do
      if c == "queue addclear free point bracers151113 at icewall" then melts = melts + 1 end
    end
    expect(melts).toBe(4)
    S.onWallMelted()                          -- a melt by hand: the give-up goes with the wall
    expect(S._meltGaveUp[200]).toBeNil()
    expect(S.wallRaised[200]).toBe(nil)
  end)

  -- The full room description of the raw file (kb/raw/live/2026-12-07_disrupted_eq_stuck_margam.txt, Part B):
  -- the icewall sentence sits inside it, and the old ^...$ pattern never saw it.
  it("the Icewall trigger reads the wall inside a full room description and stamps when", function()
    fixture(0)
    MAP.current = 200
    local TL = dofile("src_new/tests/trigger_lib.lua")
    local P = "src_new/triggers/levi_ataxia/for_levi/leviticus/highlighting/001_Icewall.lua"
    local DESC = "Serving twin functions as both stairwell and operations room, this is the heart of the ship. Here, betwixt the upper and lower decks and sandwiched between the infirmary and galley, the air is a peculiar concoction of sterile fluids and rotting foodstuffs. A pair of ladders lead upwards and downwards at the north and south points of the room, while in the centre is an upturned table, its finely carved legs reduced to a quartet of shattered stumps. Surrounding the command table is a plethora of tattered maps and an ornate brass compass; its face smashed to pieces and its needle pointing perpetually south, never to again guide passage through the merciless seas. An icewall is here, blocking passage to the west. A razor-beaked falcon looms overhead, seeking prey."
    local caps = TL.captures(TL.patterns(P), DESC)
    expect(caps and caps[2]).toBe("west")
    expect((TL.captures(TL.patterns(P), "An icewall is here, blocking passage to the west."))[2]).toBe("west") -- Part A
    local realM, realL = matches, line
    local realF = { selectString = selectString, setBold = setBold, fg = fg, deselect = deselect, resetFormat = resetFormat }
    local selected
    selectString = function(t) selected = t; return 1 end
    setBold, fg, deselect, resetFormat = function() end, function() end, function() end, function() end
    matches, line = caps, DESC
    local okT, errT = pcall(dofile, P)
    matches, line = realM, realL
    selectString, setBold, fg = realF.selectString, realF.setBold, realF.fg
    deselect, resetFormat = realF.deselect, realF.resetFormat
    expect(selected).toBe("An icewall is here, blocking passage to the west.") -- the sentence, not the paragraph
    if not okT then error(errT, 0) end
    expect(S.wallRaised[200]).toBe("west")
    expect(S.wallSeenAt[200]).toBe(clock)
  end)

  it("a wall line from BEFORE the first try keeps nothing", function()
    fixture(0)
    S.wallRaised[200] = "south"
    S.wallSeenAt = { [200] = clock - 5 }
    MAP.current = 200
    for _ = 1, 4 do S.onTick() end
    expect(S.onTick()).toBeFalse()
    expect(S.wallRaised[200]).toBe(nil)
  end)

  it("never melts from a DIFFERENT room (memory retained)", function()
    fixture(0)
    S.wallRaised[200] = "south"
    MAP.current = 100
    expect(S.onTick()).toBeFalse()
    expect(S.wallRaised[200]).toBe("south")
    local sawMelt = false
    for _, c in ipairs(sent) do if c:find("bracers151113", 1, true) then sawMelt = true end end
    expect(sawMelt).toBeFalse()
  end)

  it("reset PRESERVES wall memory (the wall is physical)", function()
    fixture(3)
    S.wallRaised[200] = "south"
    S.state = "funnel"
    S.reset("test")
    expect(S.wallRaised[200]).toBe("south")
  end)

  it("keeps wall memory on a same-ripple restart, wipes on a genuine new ripple", function()
    fixture(3)
    S.wallRaised[200] = "south"
    S._wallsRipple = 1                        -- raised during ripple 1
    S.onRipple()                              -- mnem explore off/on mid-ripple (still ripple 1)
    expect(S.wallRaised[200]).toBe("south")
    M.run.ripple = 2
    S.onRipple()                              -- genuine boundary: fresh layout
    expect(S.wallRaised[200]).toBe(nil)
  end)

  -- A PLAYER WHO IS NOT THE MAINTAINER (v4.7.568). Every pull indoors sent the maintainer's bracers id, a refused
  -- command in the place of the wall, and every jump was a LEAP, which takes 18,999 lessons of Survival.
  local function another(own, fn)
    local real, realOwn = ataxia_isMaintainer, ataxia_artefact
    ataxia_isMaintainer = function() return false end
    ataxia_artefact = function(power) return own[power] and { id = own[power] } or nil end
    local ok, err = pcall(fn)
    ataxia_isMaintainer, ataxia_artefact = real, realOwn
    local s = S._cfg()
    s.leap, s.fly = true, true
    if not ok then error(err, 0) end
  end

  it("another player without Bracers of Frost pulls without a wall, and no id of ours is sent", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    another({}, function()
      expect(S.onTick()).toBeTrue()
      expect(S.mode).toBe("pull")
      expect(withAlias(S.decorate("attack", ";")):find("bracers", 1, true)).toBeNil()
      local said, realEcho = "", M.echo
      M.echo = function(m) said = said .. m end
      S.status()
      M.echo = realEcho
      expect(said:find("no Bracers of Frost", 1, true) ~= nil).toBeTrue()
    end)
  end)

  it("...and with them points their own", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    another({ frost_mastery = "777" }, function()
      S.onTick()
      expect(withAlias(S.decorate("attack", ";"))).toBe("attack;lvmove <stand/point bracers777 south/leap s>")
    end)
  end)

  it("with no Bracers of Flame the wall is left standing at once, with no melt command", function()
    fixture(0)
    S.wallRaised[200] = "south"
    MAP.current = 200
    another({ frost_mastery = "777" }, function()
      expect(S.onTick()).toBeFalse()
      expect(S.wallRaised[200]).toBe(nil) -- no icewall line seen since the try (2026-12-07)
      for _, c in ipairs(sent) do expect(c:find("at icewall", 1, true)).toBeNil() end
    end)
  end)

  it("`mnem swarm leap off`: no wall that only a leap can cross, and each jump is a tumble", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    S._cfg().leap = false
    expect(S._icewallOn()).toBeFalse()
    expect(S.moveVerb("s")).toBe("tumble")
    S.onTick()
    expect(S.mode).toBe("pull")
    S._cfg().leap = true
    expect(S._icewallOn()).toBeTrue()
    expect(S.moveVerb("s")).toBe("leap")
  end)

  it("`mnem swarm fly off`: no escape waits for a takeoff", function()
    fixture(1)
    expect(S._canFly()).toBeTrue()
    S._cfg().fly = false
    expect(S._canFly()).toBeFalse()
    S._cfg().fly = true
  end)

  it("panic tumble avoids the walled edge in a fight-in-place room", function()
    fixture(4)
    S.noTactics[200] = true                   -- pulls exhausted; wall on the south edge
    S.wallRaised[200] = "south"
    MAP.rooms[200].exits.east = 60
    mnemRollHide = true
    S._lastPanicAt = nil
    ataxia.vitals = { hpp = 30 }
    expect(S.onTick()).toBeTrue()
    local sawEast, sawSouth = false, false
    for _, c in ipairs(sent) do
      if c:find("tumble e", 1, true) then sawEast = true end
      if c:find("tumble s", 1, true) then sawSouth = true end
    end
    expect(sawEast).toBeTrue()                -- never tumble INTO our own wall
    expect(sawSouth).toBeFalse()
  end)
end)

-- ROLL HIDE PANIC, v4.7.202. Two user-driven changes: an ABSOLUTE hp floor beside the
-- percentage ("we are entering critical health, like 3000"), and tumbling specifically
-- back into the room we just cleared ("we should tumble out into the room we just cleared")
-- -- the one place on the grid known to be empty, and with Roll Hide shedding every pursuer
-- we arrive there alone.
describe("Last Word in a crowd", function()
  it("a crowd keeps one explosion in reserve on both health lines", function()
    local S = M.swarm
    local savedV, savedD, savedT = ataxia.vitals, ataxia.denizensHere, ataxiaTemp
    local cfg = S._cfg()
    local e, p, f = cfg.escapeAt, cfg.panicAt, cfg.panicHp
    cfg.escapeAt, cfg.panicAt, cfg.panicHp = 35, 35, 3000
    ataxiaTemp = {}
    ataxia.vitals = { hp = 8000, maxhp = 20000, hpp = 40 }
    ataxia.denizensHere = { [1] = "a steel-encased Death Knight", [2] = "a ghoul" }
    mnemLastWord = false
    local off = S.escapeLine()
    mnemLastWord = true
    local two, floor = S.escapeLine(), S.panicFloor()
    local panics = S._panicHpHit(40)
    -- modelled on kb/raw/live/mnemosyne_last_word_explosion_2026-12-02.txt, with a bigger number
    dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/117_Last_Word_Explosion.lua")
    matches = { "Health lost: 3000 (unblockable).", "3000" }
    dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/118_Last_Word_Damage.lua")
    local learned = S.escapeLine()
    ataxia.denizensHere = { [1] = "a ghoul" }
    local one = S.escapeLine()
    mnemLastWord = false
    cfg.escapeAt, cfg.panicAt, cfg.panicHp = e, p, f
    ataxia.vitals, ataxia.denizensHere, ataxiaTemp = savedV, savedD, savedT
    expect(off).toBe(35)
    expect(two).toBe(46)      -- 2050 of 20000 is 10.25%, rounded up
    expect(floor).toBe(5050)
    expect(panics).toBeTrue() -- 40% is above 35 and under 46
    expect(learned).toBe(50)  -- 3000 of 20000
    expect(one).toBe(35)
  end)
end)

describe("Roll Hide panic -- absolute hp floor", function()
  it("fires on the PERCENTAGE as before", function()
    fixture(4); mnemRollHide = true; S._lastPanicAt = nil
    local sc = S._cfg(); sc.panicAt, sc.panicHp = 40, 0
    ataxia.vitals = { hpp = 39, hp = 99999 }
    expect(S._panicHpHit(39)).toBeTrue()
    expect(S._panicHpHit(41)).toBeFalse()
  end)

  it("fires on the ABSOLUTE floor even while the percentage is comfortable", function()
    fixture(4); local sc = S._cfg(); sc.panicAt, sc.panicHp = 40, 3000
    -- 3000 of a 60k pool is 5% -- but a huge max HP means 40% is still 24000, so the
    -- percentage alone would not fire until long after 3000 became lethal.
    ataxia.vitals = { hpp = 80, hp = 2900 }
    expect(S._panicHpHit(80)).toBeTrue()
    ataxia.vitals = { hpp = 80, hp = 3100 }
    expect(S._panicHpHit(80)).toBeFalse()
  end)

  it("either line is enough -- whichever is crossed first", function()
    fixture(4); local sc = S._cfg(); sc.panicAt, sc.panicHp = 40, 3000
    ataxia.vitals = { hpp = 20, hp = 50000 } -- percentage only
    expect(S._panicHpHit(20)).toBeTrue()
    ataxia.vitals = { hpp = 90, hp = 100 }   -- absolute only
    expect(S._panicHpHit(90)).toBeTrue()
  end)

  it("a blackout/unknown hp reading never FAKES a panic", function()
    fixture(4); local sc = S._cfg(); sc.panicAt, sc.panicHp = 40, 3000
    ataxia.vitals = { hpp = 90, hp = 0 }
    expect(S._panicHpHit(90)).toBeFalse()
    ataxia.vitals = { hpp = 90 }
    expect(S._panicHpHit(90)).toBeFalse()
  end)

  it("panicHp 0 disables the floor and leaves the percentage alone", function()
    fixture(4); local sc = S._cfg(); sc.panicAt, sc.panicHp = 40, 0
    ataxia.vitals = { hpp = 90, hp = 1 }
    expect(S._panicHpHit(90)).toBeFalse()
  end)
end)

describe("Roll Hide panic -- tumble back into the cleared room", function()
  it("prefers the validated back-route, not just any exit", function()
    fixture(4)
    MAP.rooms[200].exits.east = 60      -- an unexplored alternative
    mnemRollHide = true; S._lastPanicAt = nil
    local back = select(1, S._backDir())
    expect(back ~= nil).toBeTrue()
    expect(S._panicDir()).toBe(back)    -- the cleared room wins over the unknown exit
  end)

  it("still refuses to tumble into our OWN icewall", function()
    fixture(4)
    local back, longBack = S._backDir()
    S.wallRaised[200] = longBack        -- the icewall sits on exactly the back edge
    MAP.rooms[200].exits.east = 60
    expect(S._panicDir() ~= back).toBeTrue() -- falls through to the heuristic
  end)

  it("falls back to a heuristic exit when there is no back-route at all", function()
    fixture(4)
    M.explore.fromRoom = nil            -- no validated route home
    MAP.rooms[200].exits.east = 60
    expect(S._panicDir() ~= nil).toBeTrue()
  end)

  -- v4.7.444 death: a retreat from 100 landed in 200, then the panic fired. "Back" is 100,
  -- the room we fled -- the tumble must take the cleared room instead.
  it("never tumbles back into the room a retreat just fled", function()
    fixture(4)
    MAP.rooms[200].exits = { south = 100, north = 300 }
    MAP.rooms[300] = { visited = true, exits = { south = 200 } }
    S._fled = { room = 100, at = clock }
    S.swarmRoom, S.fwdShort = 100, "s"
    expect(select(1, S._backDir())).toBe("s") -- the precondition: "back" IS the fled room
    expect(S._panicDir()).toBe("n")
  end)

  it("still uses the fled room when it is the only door", function()
    fixture(4)
    S._fled = { room = 100, at = clock }
    S.swarmRoom, S.fwdShort = 100, "s"
    expect(S._panicDir()).toBe("s")
  end)

  -- 2026-12-03 death (ripple 43): a hit and run re-entered "se"; the landing went idle with
  -- fwdShort still "se". Three rooms on, DYING FAST shut out "se" -- the cleared room behind us --
  -- and tumbled w into an unexplored room with two more dream horrors.
  it("a hit and run's forward door does not follow us out of its funnel room", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")   -- the pull out of 200
    MAP.current = 100; mobs = 0; S.onTick() -- the funnel room
    clock = clock + 10; S.onTick()          -- the re-entry
    MAP.current = 200; mobs = 0
    S.onTick()                              -- it lands: idle, no reset
    expect(S.state).toBe("idle")
    expect(S.fwdShort).toBe("n")            -- the precondition: the leftover door
    -- The sweep goes on: 200 -e-> 300 (cleared) -s-> 400, which holds the horrors.
    MAP.rooms[200].exits.east = 300
    MAP.rooms[300] = { visited = true, exits = { west = 200, south = 400 } }
    MAP.rooms[400] = { visited = true, exits = { north = 300, west = 500 } } -- 500: never seen
    MAP.current, mobs = 400, 2
    M.explore.fromRoom, M.explore.fromDir = 300, "s"
    expect(select(1, S._backDir())).toBe("n")
    expect(S._panicDir()).toBe("n")         -- the cleared room, not the unexplored w
  end)

  -- Review of v4.7.598: in the funnel room the forward door is the way into the swarm, in every
  -- state. A lost re-entry goes idle there (S.onMoveFailed) with the swarm still next door.
  it("the forward door stays the last choice in its funnel room, also after a lost re-entry", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")   -- the pull out of 200
    MAP.current = 100; mobs = 0; S.onTick() -- the funnel room
    MAP.rooms[100].exits.east = 50          -- 50: never seen
    expect(S.funnelRoom).toBe(100)          -- the preconditions
    expect(S.fwdShort).toBe("n")
    expect(S._panicDir()).toBe("e")         -- a tactic runs: not back into the swarm
    clock = clock + 10; S.onTick()          -- the re-entry
    expect(S.state).toBe("reenter")
    S.onMoveFailed()                        -- its move is lost: idle, and still in 100
    expect(S.state).toBe("idle")
    expect(MAP.current).toBe(100)
    expect(S._panicDir()).toBe("e")
  end)
end)

-- BRAVADO affix (v4.7.206): "perpetually reckless and unable to benefit from shields,
-- prismatic barriers, or blood barriers". It removes our mitigations rather than adding a
-- threat, so the hit-and-run becomes the ONLY one left -- user rule: pull at 2 denizens
-- instead of 3, because "we will never know our health pool".
describe("Bravado clamps the hit-and-run threshold", function()
  it("leaves the threshold alone when the affix is off", function()
    fixture(3); mnemBravado = false
    local sc = S._cfg(); sc.threshold = 3; sc.deepAt, sc.deepThreshold = nil, nil
    expect(S.threshold()).toBe(3)
  end)

  it("pulls 3 down to 2 while the affix is up", function()
    fixture(3); mnemBravado = true
    local sc = S._cfg(); sc.threshold = 3; sc.deepAt, sc.deepThreshold = nil, nil
    expect(S.threshold()).toBe(2)
    mnemBravado = false
  end)

  it("clamps DOWN only -- never raises a threshold already at 2", function()
    fixture(3); mnemBravado = true
    local sc = S._cfg(); sc.threshold = 2; sc.deepAt, sc.deepThreshold = nil, nil
    expect(S.threshold()).toBe(2)
    mnemBravado = false
  end)

  it("also clamps the DEEP-ripple threshold, not just the base one", function()
    fixture(3); mnemBravado = true
    local sc = S._cfg()
    sc.threshold, sc.deepAt, sc.deepThreshold = 5, 25, 4
    M.run.ripple = 30
    expect(S.threshold()).toBe(2)
    mnemBravado = false
  end)

  it("is configurable", function()
    fixture(3); mnemBravado = true
    local sc = S._cfg()
    sc.threshold, sc.bravadoThreshold = 4, 3
    sc.deepAt, sc.deepThreshold = nil, nil
    expect(S.threshold()).toBe(3)
    sc.bravadoThreshold = 2
    mnemBravado = false
  end)
end)

describe("swarm stage 2 — fly-kite (outdoors)", function()
  local function swarmFollowed()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick() -- funnel
    mobs = 3 -- the whole swarm chased us
    S.onTick()
  end

  it("takes off when the swarm follows outdoors", function()
    swarmFollowed()
    expect(S.flying).toBeTrue()
    expect(sent[#sent]).toBe("queue addclear free lvmove <stand/fly>")
  end)

  it("wraps every attack in land/fly while flying", function()
    swarmFollowed()
    expect(S.decorate("attack", ";")).toBe("land;attack;fly")
  end)

  it("lands once the room thins below threshold", function()
    swarmFollowed()
    mobs = 2
    S.onTick()
    expect(S.flying).toBe(nil)
    expect(sent[#sent]).toBe("land")
  end)

  it("never kites in wall mode / indoors", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 3
    S.onTick()
    expect(S.flying).toBe(nil)
  end)

  it("lands on reset so flight never leaks into the next context", function()
    swarmFollowed()
    S.reset("test")
    expect(S.flying).toBe(nil)
    local sawLand = false
    for _, c in ipairs(sent) do if c == "land" then sawLand = true end end
    expect(sawLand).toBeTrue()
  end)
end)

describe("swarm stage 2 — Roll Hide panic", function()
  local TUMBLE = "queue addclear free lvmove <stand/tumble w>"

  local function findCmd(needle)
    for i, c in ipairs(sent) do if c == needle then return i end end
    return nil
  end

  it("tumbles out (free-queued) at panic HP with the boon up, then resets", function()
    fixture(3)
    -- v4.7.482: still in the swarm room, so this tumble IS the one retreat. This test used to fire
    -- the panic from the funnel room, after the pull had landed. That is now refused.
    S.onTick(); S.decorate("attack", ";")
    mnemRollHide = true
    ataxia.vitals = { hpp = 30 }
    S._lastPanicAt = nil
    expect(S.onTick()).toBeTrue()
    -- REQUIREMENT CHANGED v4.7.218: the tumble used to drop to `idle`, which handed straight
    -- back to the explorer and walked us into the room we had just fled once the hold expired
    -- (~8s), still at panic HP. Roll Hide's value is that the room we land in is QUIET; we now
    -- heal there first. This is a deliberate behaviour change, not a test bent to pass.
    expect(S.state).toBe("recovering")
    expect(S.recoverGround).toBeTrue()
    expect(findCmd("queue addclear free lvmove <stand/tumble s>") ~= nil).toBeTrue()
    -- The hold must guard the queued tumble from the next attack's addclearfull.
    expect(ataxiaTemp.swarmHold).toBeTrue()
  end)

  it("LANDS before tumbling when the panic fires mid-kite", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick() -- funnel
    mobs = 3; S.onTick()                    -- swarm followed outdoors -> flying
    expect(S.flying).toBeTrue()
    S._restoreRetreat() -- v4.7.482: this test is about the order of the two commands, not the latch
    MAP.rooms[100].exits.west = 50
    mnemRollHide = true
    ataxia.vitals = { hpp = 30 }
    S._lastPanicAt = nil
    expect(S.onTick()).toBeTrue()
    expect(S.flying).toBe(nil)
    local landAt, tumbleAt = findCmd("land"), findCmd(TUMBLE)
    expect(landAt ~= nil).toBeTrue()
    expect(tumbleAt ~= nil).toBeTrue()
    expect(landAt < tumbleAt).toBeTrue() -- ground FIRST, tumble second
  end)

  it("covers the fight-in-place fallback (idle state, crowded no-tactics room)", function()
    fixture(4)
    S.noTactics[200] = true -- pulls exhausted: we are standing in the crowd
    MAP.rooms[200].exits.east = 60 -- an escape exit
    mnemRollHide = true
    ataxia.vitals = { hpp = 30 }
    S._lastPanicAt = nil
    expect(S.onTick()).toBeTrue()
    local sawTumble = false
    for _, c in ipairs(sent) do if c:find("tumble", 1, true) then sawTumble = true end end
    expect(sawTumble).toBeTrue()
  end)

  it("does not panic without the boon or above the threshold", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 2; S.onTick()
    -- 38%: inside panic's 40% window but ABOVE the 35% escape ladder, so this isolates
    -- the boon gate (at <=35% the low-HP escape correctly takes over regardless).
    ataxia.vitals = { hpp = 38 } -- low-ish HP but no boon
    S.onTick()
    expect(S.state).toBe("funnel")
    mnemRollHide = true
    ataxia.vitals = { hpp = 90 } -- boon but healthy
    S.onTick()
    expect(S.state).toBe("funnel")
  end)
end)

describe("swarm stage 2 — kite wrap room guard", function()
  it("does not wrap attacks after a forced move left the funnel room", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick()
    mobs = 3; S.onTick() -- flying in the funnel
    MAP.current = 300    -- forced/manual move elsewhere
    expect(S.decorate("attack", ";")).toBe("attack")
    MAP.current = 100
    expect(S.decorate("attack", ";")).toBe("land;attack;fly")
  end)
end)

describe("swarm low-HP escape ladder", function()
  local function findCmd(needle)
    for i, c in ipairs(sent) do if c == needle then return i end end
    return nil
  end

  it("flies to recover outdoors at escape HP (any mob count) and gates attacks", function()
    fixture(2) -- BELOW the swarm threshold: the cave-bat death had only two mobs
    ataxia.vitals = { hpp = 30 }
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(S.flying).toBeTrue()
    expect(findCmd("queue addclear free lvmove <stand/fly>") ~= nil).toBeTrue()
    expect(ataxiaTemp.swarmHold).toBeTrue()
  end)

  it("keeps hovering until FULLY healed (95%+ AND aff-free), then lands", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick() -- recovering
    S.flightConfirmed = true -- 2026-11-30: the fly is up; until it is, its DIAGNOSE waits (escape mode)
    ataxia.vitals = { hpp = 80 } -- healthier but below the 95% bar
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    ataxia.vitals = { hpp = 96 }
    ataxia.afflictions = { crippledrightarm = true } -- healed HP, limb still broken
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering") -- restoration must finish first
    ataxia.afflictions = { blindness = true, deafness = true } -- kept defences never hold us
    -- Landing CONSUMES the tick and settles (live catch 2026-07-27: airborne gmcp
    -- Items reflect the SKY, so denizensHere is empty -- deciding now would read a
    -- mob-filled ground room as "clear" and walk out of the fight on touchdown).
    -- DIAGNOSE FIRST (v4.7.233): the first tick that believes we are clean sends `diagnose`
    -- and waits one more, because S._afflicted() reads client-side tracking -- the thing that
    -- is least reliable straight after a chaotic fight. One extra tick per recovery.
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(findCmd("diagnose") ~= nil).toBeTrue()
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("idle")
    expect(S.flying).toBe(nil)
    expect(findCmd("land") ~= nil).toBeTrue()
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(M.explore.settling).toBeTrue() -- the land's Room/Items push decides next
    expect(#scheduled > 0).toBeTrue()     -- no-event backstop tick armed
    M.explore.settling = false
  end)

  it("lands with PARKED afflictions up -- the bash curing profile decided not to cure them", function()
    -- The PvE curing profile (ataxia/008) parks the junk mental spray at priority 25 so
    -- it cannot outbid a potash for the eating balance. Those affs therefore stay up for
    -- the rest of the fight -- and an unmodified aff-free test would hold every hover to
    -- its RECOVER_MAX cap waiting on a paranoia nobody is curing. A parked affliction is
    -- one we have DECIDED not to cure; only a REAL one may hold the hover.
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick() -- recovering
    S.flightConfirmed = true -- 2026-11-30: the fly is up; until it is, its DIAGNOSE waits (escape mode)
    ataxia.vitals = { hpp = 96 }
    ataxia.settings.bashcuring = { active = true }
    ataxia.afflictions = { paranoia = true, shyness = true, crippledrightarm = true }
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering") -- the BROKEN LIMB is real and still holds us
    ataxia.afflictions = { paranoia = true, shyness = true } -- only parked affs left
    expect(S.onTick()).toBeTrue()      -- diagnose tick (v4.7.233)
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("idle")       -- lands rather than floating to the cap
    expect(findCmd("land") ~= nil).toBeTrue()
    ataxia.settings.bashcuring.active = false
    M.explore.settling = false
  end)

  it("still holds the hover for parked affs when the bash profile is OFF (PvP unchanged)", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick()
    ataxia.vitals = { hpp = 96 }
    ataxia.settings.bashcuring = { active = false }
    ataxia.afflictions = { paranoia = true }
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
  end)

  it("lands at the hard cap even if never healed -- also settling, never deciding blind", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick()
    -- v4.7.321: model a hover that is genuinely UP with an empty sky -- the fly confirmed, gmcp
    -- naming the room "Flying above", and Char.Items (which reflects the sky while airborne) empty.
    -- Before v4.7.321 the hover never checked any of this, so the old fixture left the ground
    -- room's two mobs "in our company" for the whole 120s; the hover now rightly ends on that.
    mobs = 0
    S.flightConfirmed, S.flightUpAt = true, clock
    gmcp.Room.Info.name = "Flying above A corridor."
    clock = clock + 120 -- past RECOVER_MAX
    expect(S.onTick()).toBeTrue() -- consumed: settle on real ground data first
    expect(S.state).toBe("idle")
    expect(S.flying).toBe(nil)
    expect(M.explore.settling).toBeTrue()
    M.explore.settling = false
    gmcp.Room.Info.name = nil
  end)

  it("retreats to the cleared room indoors (no fly available) -- by LEAP", function()
    fixture(2)
    gmcp.Room.Info.details = { "indoors" }
    ataxia.vitals = { hpp = 30 }
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmPullDir).toBe(nil) -- plain retreat, no swing decorator
    -- LEAP, not walk: the retreat may cross our OWN standing icewall (review
    -- CRITICAL -- a walk silently fails there and the escape ladder livelocks).
    expect(sent[#sent]).toBe("queue addclear free lvmove <stand/leap s>")
  end)

  it("leaves shield-in-place as the fallback indoors with no route", function()
    fixture(2)
    gmcp.Room.Info.details = { "indoors" }
    M.explore.fromDir = "d" -- no valid back-route
    ataxia.vitals = { hpp = 30 }
    expect(S.onTick()).toBeFalse()
    expect(S.state).toBe("idle")
  end)

  it("Deluge (underwater): the OUTDOOR escape goes grounded -- retreat, never fly", function()
    fixture(2)
    mnemDeluge = true -- "All rooms are underwater." -- FLY is impossible (v4.7.140)
    ataxia.vitals = { hpp = 30 }
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("pulling") -- the grounded retreat branch, outdoors
    expect(S.flying).toBe(nil)
    expect(findCmd("queue addclear free lvmove <stand/fly>")).toBe(nil)
    expect(sent[#sent]).toBe("queue addclear free lvmove <stand/leap s>")
    mnemDeluge = false
  end)

  it("converts an active kite to a hover without land/fly churn", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick()
    mobs = 3; S.onTick() -- kiting
    local flyCount = 0
    for _, c in ipairs(sent) do if c == "queue addclear free lvmove <stand/fly>" then flyCount = flyCount + 1 end end
    ataxia.vitals = { hpp = 30 }
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(S.flying).toBeTrue()
    local flyCount2 = 0
    for _, c in ipairs(sent) do if c == "queue addclear free lvmove <stand/fly>" then flyCount2 = flyCount2 + 1 end end
    expect(flyCount2).toBe(flyCount) -- no second fly sent
  end)

  it("does nothing when escape is configured off", function()
    fixture(2)
    cfg.swarm.escape = false
    ataxia.vitals = { hpp = 30 }
    expect(S.onTick()).toBeFalse()
    expect(S.state).toBe("idle")
  end)
end)

describe("swarm reset + lifecycle", function()
  it("reset clears hold, armed decorator, and state, and flushes the queue", function()
    fixture(3)
    S.onTick()
    ataxiaTemp.swarmHold = true
    S.reset("test")
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmPullDir).toBe(nil)
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(sent[#sent]).toBe("cq all")
  end)
  it("onRipple clears pull budgets and no-tactics marks", function()
    fixture(3)
    S.pulls[200] = 2; S.noTactics[300] = true
    S.onRipple()
    expect(S.pulls[200]).toBe(nil)
    expect(S.noTactics[300]).toBe(nil)
  end)
  -- REQUIREMENT CHANGED v4.7.235: a lost move is now RETRIED before we fall back to idle.
  -- Going idle relied on the next tick re-deciding, and the explorer tick is EVENT-driven --
  -- in a stationary slugfest almost nothing fires it. Against Seasone that gap was FOURTEEN
  -- SECONDS, by which point both legs were broken and every action was refused.
  it("onMoveFailed retries the move, then falls back to idle", function()
    fixture(3)
    S.onTick()
    S.onMoveFailed()
    expect(S.state).toBe("pulling")            -- retry #1 in flight
    S.onMoveFailed()
    expect(S.state).toBe("pulling")            -- retry #2
    S.onMoveFailed()
    expect(S.state).toBe("idle")               -- budget spent: hand back, condemn nothing
    expect(S.noTactics[200]).toBe(nil)
  end)

  it("re-arms the hold on each retry, so the attack cannot eat it either", function()
    fixture(3)
    S.onTick()
    ataxiaTemp.swarmHold = nil
    S.onMoveFailed()
    expect(ataxiaTemp.swarmHold).toBeTrue()
  end)
  it("sense stores raw recon lines", function()
    fixture(0)
    S.sense("test")
    expect(S.recon ~= nil).toBeTrue()
    expect(#S.recon.lines).toBe(2)
  end)
  -- v4.7.433: a fight never goes quiet, and a live GO recon kept 2659 lines of combat (saved to
  -- disk with `ataxia`). The capture now stops itself on a line cap and on a time limit.
  it("sense stops at the line cap and at the time limit, however busy the room", function()
    fixture(0)
    local real = M._captureLines
    local ok, e = pcall(function()
      local function feeder(perLineSeconds)
        return function(opts)
          local lines = {}
          for i = 1, 3000 do
            clock = clock + perLineSeconds
            if opts.onLine("combat line " .. i) == "stop" then break end
            lines[#lines + 1] = "combat line " .. i
          end
          opts.onDone(lines)
        end
      end
      M._captureLines = feeder(0)
      S.sense("test")
      expect(#S.recon.lines).toBe(S.SENSE_MAX_LINES)
      M._captureLines = feeder(0.1) -- 10 lines a second: the time limit wins
      S.sense("test")
      expect(#S.recon.lines <= S.SENSE_MAX_TIME * 10 + 1).toBeTrue()
    end)
    M._captureLines = real
    if not ok then error(e, 0) end
  end)
  it("passes through un-decorated after a forced move left the swarm room mid-arm", function()
    fixture(3)
    S.onTick()
    MAP.current = 300 -- forced/manual move before the swing came
    expect(S.decorate("attack", ";")).toBe("attack")
    expect(ataxiaTemp.swarmPullDir).toBe("s") -- still armed; the fallback handles it
    MAP.current = 200
  end)

  it("onGo schedules recon only with Sleuth up, swarm enabled, and in the tower", function()
    fixture(0)
    ataxiaBasher.inMnemosyne = true
    mnemSleuth = false
    expect(S.onGo()).toBeFalse()
    mnemSleuth = true
    cfg.swarm.enabled = false
    expect(S.onGo()).toBeFalse()
    cfg.swarm.enabled = true
    ataxiaBasher.inMnemosyne = false
    expect(S.onGo()).toBeFalse()
    ataxiaBasher.inMnemosyne = true
    expect(S.onGo()).toBeTrue() -- scheduled (delayed past the GO burst)
    mnemSleuth = false
  end)
end)

describe("vitals-driven emergency wake-up", function()
  local function findCmd(needle)
    for i, c in ipairs(sent) do if c == needle then return i end end
    return nil
  end

  it("fires the escape mid-pull, killing the in-flight move and the queued chain", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";") -- pull chain queued, hold armed, move in flight
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    S.onVitals()
    expect(S.state).toBe("recovering")
    expect(S.flying).toBeTrue()
    expect(disarmed > 0).toBeTrue() -- explorer move machinery released, no condemn
    expect(findCmd("cq all") ~= nil).toBeTrue() -- the queued pull chain is dead
    expect(findCmd("queue addclear free lvmove <stand/fly>") ~= nil).toBeTrue()
    expect(ataxiaTemp.swarmHold).toBeTrue()
  end)

  it("reads the FRESH gmcp payload, not the possibly-stale shared vitals", function()
    fixture(2)
    ataxia.vitals = { hpp = 100 } -- the shared table has not been updated yet
    gmcp.Char = { Vitals = { hp = "2800", maxhp = "11500" } }
    S.onVitals()
    expect(S.state).toBe("recovering")
  end)

  it("prefers the Roll Hide panic over the escape when the boon is up", function()
    fixture(4)
    S.noTactics[200] = true -- fight-in-place: the exact Pinnacle situation
    MAP.rooms[200].exits.east = 60
    mnemRollHide = true
    S._lastPanicAt = nil
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    S.onVitals()
    local sawTumble = false
    for _, c in ipairs(sent) do if c:find("tumble", 1, true) then sawTumble = true end end
    expect(sawTumble).toBeTrue()
    -- Recovers on the GROUND where it landed (v4.7.218), not in a hover: we landed to tumble.
    expect(S.state).toBe("recovering")
    expect(S.recoverGround).toBeTrue()
    expect(S.flying).toBe(nil)
  end)

  it("rate-limits repeat firings", function()
    fixture(2)
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    S.onVitals()
    S.reset("test")
    local n = #sent
    S.onVitals() -- same clock: inside EMERGENCY_COOLDOWN
    expect(#sent).toBe(n)
    expect(S.state).toBe("idle")
  end)

  it("stays quiet when healthy, blacked out, or disabled", function()
    fixture(2)
    gmcp.Char = { Vitals = { hp = "9000", maxhp = "10000" } }
    S.onVitals()
    expect(S.state).toBe("idle") -- healthy
    gmcp.Char = { Vitals = { hp = "0", maxhp = "10000" } }
    S.onVitals()
    expect(S.state).toBe("idle") -- blackout sentinel: hp 0 is "unknown", not "dying"
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    M.explore.on = false
    S.onVitals()
    expect(S.state).toBe("idle") -- disabled
  end)
end)

describe("pull retry after a lost move", function()
  it("restores the route anchor so the reassess can pull again", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";") -- pull #1 armed + consumed
    -- The tactical arm clobbered the explorer's anchor with the pull itself:
    M.explore.fromRoom, M.explore.fromDir = 200, "s"
    S.onMoveFailed() -- the step-out was eaten (stupidity); we never left room 200
    -- Retries first (v4.7.235), then hands back. The anchor restore still has to happen on
    -- the FIRST failure -- it is what stops the eventual reassess latching noTactics on the
    -- room that most needs tactics.
    expect(M.explore.fromRoom).toBe(100) -- anchor restored from the tactic's own route
    expect(M.explore.fromDir).toBe("n")
    S.onMoveFailed(); S.onMoveFailed()    -- spend the retry budget
    expect(S.state).toBe("idle")
    expect(S.onTick()).toBeTrue() -- reassess: pull #2, not a noTactics latch
    expect(S.state).toBe("pulling")
    expect(S.pulls[200]).toBe(2)
    expect(S.noTactics[200]).toBe(nil)
  end)

  it("still latches no-tactics once MAX_PULLS is spent on eaten moves", function()
    fixture(3)
    for _ = 1, 3 do
      expect(S.onTick()).toBeTrue()
      S.decorate("attack", ";")
      M.explore.fromRoom, M.explore.fromDir = 200, "s"
      S.onMoveFailed(); S.onMoveFailed(); S.onMoveFailed() -- retries then idle (v4.7.235)
    end
    expect(S.onTick()).toBeFalse()
    expect(S.noTactics[200]).toBeTrue()
  end)

  it("does not restore the anchor if a forced move took us elsewhere", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 300 -- forced move mid-chain
    M.explore.fromRoom, M.explore.fromDir = 300, "e"
    S.onMoveFailed()
    expect(M.explore.fromRoom).toBe(300) -- left alone: the saved route is for room 200
  end)
end)

describe("hit-and-run continuation (progress refunds the pull budget)", function()
  -- One full pull cycle ending back in the swarm room, ready to re-assess.
  local function pullCycle()
    S.onTick()                 -- (re)assess -> pull begins
    S.decorate("attack", ";")
    MAP.current = 100; mobs = 0
    S.onTick()                 -- funnel
    clock = clock + 10
    S.onTick()                 -- reenter
    MAP.current = 200
  end

  it("refunds the budget when a kill dropped the count", function()
    fixture(4)
    pullCycle()                -- snapshot: n=4
    mobs = 3                   -- one died to the pull swing
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("pulling")
    expect(S.pulls[200]).toBe(1) -- refreshed, not 2: the loop keeps going
  end)

  it("refunds when the same focused target got chipped lower", function()
    fixture(3)
    target = 777
    ataxiaBasher_dsGet = function(id) return id == 777 and { hpp = 94 } or nil end
    pullCycle()                -- snapshot: n=3, id=777, hp=94
    mobs = 3                   -- nobody died...
    ataxiaBasher_dsGet = function(id) return id == 777 and { hpp = 71 } or nil end
    expect(S.onTick()).toBeTrue() -- ...but the soldier is 23% lower: progress
    expect(S.pulls[200]).toBe(1)
    target = nil; ataxiaBasher_dsGet = nil
  end)

  it("spends budget on unproductive cycles and still caps at MAX_PULLS", function()
    fixture(3)
    for _ = 1, 3 do
      pullCycle()              -- no kills, no target data: nothing improved
      mobs = 3
    end
    expect(S.pulls[200]).toBe(3)
    expect(S.onTick()).toBeFalse() -- budget spent -> fight in place
    expect(S.noTactics[200]).toBeTrue()
  end)
end)

describe("S._targetHp gmcp fallback", function()
  it("parses a percent-suffixed live hpperc (gsub multi-return trap regression)", function()
    fixture(3)
    target = 777
    ataxiaBasher_dsGet = nil -- no denizen-state: force the live-GMCP fallback path
    gmcp.IRE = { Target = { Info = { hpperc = "66%" } } }
    local id, hp = S._targetHp()
    expect(id).toBe(777)
    expect(hp).toBe(66) -- tonumber(str, count) would have thrown "base out of range"
    gmcp.IRE = nil
    target = nil
  end)
end)

describe("Bloodscent recon parser", function()
  it("parses sense rows into per-room counts (crowded-room detection)", function()
    fixture(0)
    ataxiaBasher.inMnemosyne = true
    S.onSenseStart()
    S.onSenseRow("a shadowy basilisk", "371988", "Beneath an ancient tree")
    S.onSenseRow("a fearsome lion", "419157", "Beneath an ancient tree")
    S.onSenseRow("a savage boar", "476131", "Among moss-coated trees")
    S.onSenseRow("a fearsome lion", "441807", "Beneath an ancient tree")
    S._senseCommit()
    expect(#S.recon.mobs).toBe(4)
    expect(S.recon.byRoom["Beneath an ancient tree"]).toBe(3) -- >= threshold: crowded
    expect(S.recon.byRoom["Among moss-coated trees"]).toBe(1)
    expect(S.recon.ripple).toBe(1)
    ataxiaBasher.inMnemosyne = false
  end)

  it("ignores sense lines outside the tower", function()
    fixture(0)
    ataxiaBasher.inMnemosyne = false
    S.onSenseStart()
    S.onSenseRow("a rat", "1", "Somewhere")
    expect(S._senseRows).toBe(nil)
    S.recon = nil
    S._senseCommit()
    expect(S.recon).toBe(nil)
  end)
end)

describe("flight confirmation for the recovery hover", function()
  local function flyCount()
    local n = 0
    for _, c in ipairs(sent) do if c == "queue addclear free lvmove <stand/fly>" then n = n + 1 end end
    return n
  end

  it("re-sends the fly each recovery tick until the flight line confirms", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick() -- recovering; first fly sent
    expect(flyCount()).toBe(1)
    S.onTick() -- still unconfirmed: the fly was eaten -> re-send
    expect(flyCount()).toBe(2)
    S.onFlightUp() -- "The ring of shining metal carries you up into the skies."
    S.onTick()
    expect(flyCount()).toBe(2) -- confirmed: no more re-sends
    S.onFlightDown() -- forced/incidental landing mid-hover
    S.onTick()
    expect(flyCount()).toBe(3) -- grounded again -> re-send
  end)
end)

-- ROLL HIDE, the point of it (user, 2026-08-06): "the denizens wont follow so we can use this
-- to our advantage to heal up and then do hit and run tactics". The tumble was only ever half
-- the tactic -- shedding pursuers is worth nothing if we walk straight back in.
-- A TUMBLE THAT NEVER LANDED (v4.7.233). Death log, 2026-08-07: "You begin to tumble agilely
-- to the north." then paralysis, then still in the room, then dead. That line is the START of
-- a two-stage action; paralysis, prone or a stun between the halves cancels it. Nothing
-- checked, and the panic tumble is the one move the anti-death ladder depends on.
--
-- Confirmation is the ROOM CHANGING, not a success line -- the game prints several depending
-- on how the tumble ends, and picking one to trust is how triggers ship dead in this project.
-- THE KILLER FROM THE SEASONE DEATH (v4.7.235). `_beginEscape`'s HOVER branch armed the
-- attack hold; the indoor PULL branch never did. `_tacticalGo` queues `stand;<jump> <dir>`,
-- and the next attack dispatch sends `queue addclearfull`, which clears the FULL queue and
-- throws the escape away. The log shows three complete attack rounds between the disengage
-- and "pull move lost" -- we were swinging while trying to leave, and the swings ate it.
describe("the escape pull holds the attack dispatcher", function()
  it("arms the hold when retreating indoors", function()
    fixture(1)
    gmcp.Room.Info.details = { "indoors" } -- no hover: takes the pull branch
    ataxiaTemp.swarmHold = nil
    expect(S._beginEscape()).toBeTrue()
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmHold).toBeTrue()
  end)

  it("arms it on a disengage too -- same branch, same hazard", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt = nil
    ataxiaTemp.swarmHold = nil
    expect(S.disengage("phial burst #2")).toBeTrue()
    expect(ataxiaTemp.swarmHold).toBeTrue()
  end)

  -- The echo said "LOW HP (97%)" on a tactical disengage -- 97 was the mana column and HP was
  -- nowhere near the threshold. Reporting the wrong reason made the death log much harder to
  -- read than it needed to be.
  it("reports the disengage as a disengage, not as low HP", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt = nil
    local said = {}
    local realEcho = S._echo
    S._echo = function(m) said[#said + 1] = tostring(m) end
    S.disengage("phial burst #2")
    S._echo = realEcho
    local sawLowHp, sawDisengage = false, false
    for _, m in ipairs(said) do
      if m:find("LOW HP", 1, true) then sawLowHp = true end
      if m:find("DISENGAGE", 1, true) then sawDisengage = true end
    end
    expect(sawDisengage).toBeTrue()
    expect(sawLowHp).toBeFalse()
  end)
end)

describe("tumble confirmation and retry", function()
  local function armTumble()
    fixture(1)
    ataxiaBasher.inMnemosyne = true
    MAP.current = 200
    sent = {}
    S.onTumbleDone()
    S.onTumbleStart("n")
  end
  local function tumbles()
    local n = 0
    for _, c in ipairs(sent) do if c:find("tumble", 1, true) then n = n + 1 end end
    return n
  end

  it("records where it started from, so the check has a baseline", function()
    armTumble()
    expect(ataxiaTemp.tumbleDir).toBe("n")
    expect(ataxiaTemp.tumbleFrom).toBe(200)
  end)

  it("re-sends when the room did NOT change", function()
    armTumble()
    S._tumbleCheck()               -- still in room 200: the tumble was cancelled
    expect(tumbles()).toBe(1)
    expect(ataxiaTemp.tumbleTries).toBe(1)
    expect(sent[#sent]).toBe("queue addclear free lvmove <stand/tumble n>")
  end)

  -- `stand` in front matters: prone is one of the two things that cancels a tumble, so a bare
  -- re-send would be cancelled exactly the same way.
  it("stands first on the retry", function()
    armTumble()
    S._tumbleCheck()
    expect(sent[#sent]:find("stand", 1, true) ~= nil).toBeTrue()
  end)

  it("stops re-sending once the room changed -- the tumble landed", function()
    armTumble()
    MAP.current = 100              -- we moved
    S._tumbleCheck()
    expect(tumbles()).toBe(0)
    expect(ataxiaTemp.tumbleDir).toBe(nil)   -- and the state is cleared
  end)

  -- Bounded: a genuinely stuck character (permanently paralysed, walled in) must not spin
  -- forever re-sending a move that cannot work.
  it("gives up after the retry budget and hands back", function()
    armTumble()
    S._tumbleCheck(); S._tumbleCheck(); S._tumbleCheck(); S._tumbleCheck()
    expect(tumbles()).toBe(2)      -- TUMBLE_RETRIES
    expect(ataxiaTemp.tumbleDir).toBe(nil)
  end)

  -- THE GAME'S OWN COMPLETION LINE (v4.7.234, user-supplied): "You tumble out of the room."
  -- Timed at FOUR SECONDS after the start line, which is why the v4.7.233 window of 2s was
  -- itself a bug -- it would have re-sent a tumble that was working. The line confirms
  -- directly; the timer is only the fallback for when it never comes.
  it("the completion line ends the watch outright, mid-flight", function()
    armTumble()
    expect(ataxiaTemp.tumbleDir).toBe("n")
    S.onTumbleDone()                 -- what trigger misc_alerts/005 calls
    expect(ataxiaTemp.tumbleDir).toBe(nil)
    expect(ataxiaTemp.tumbleFrom).toBe(nil)
    expect(ataxiaTemp.tumbleTries).toBe(nil)
    -- ...and a later check cannot resurrect it into a spurious re-send.
    sent = {}
    S._tumbleCheck()
    expect(tumbles()).toBe(0)
  end)

  -- The window must outlast the action it guards, or the "safety net" re-sends mid-tumble.
  it("allows longer than a real tumble takes before retrying", function()
    -- Observed: 11:52:29.160 start -> 11:52:33.178 complete = 4.0s.
    expect(S.TUMBLE_CONFIRM ~= nil).toBeTrue()
    expect(S.TUMBLE_CONFIRM > 4).toBeTrue()
  end)

  it("is inert outside the tower", function()
    fixture(1)
    ataxiaBasher.inMnemosyne = false
    sent = {}
    S.onTumbleStart("n")
    expect(ataxiaTemp.tumbleDir).toBe(nil)
    ataxiaBasher.inMnemosyne = true
  end)

  it("a reset clears any tumble in flight", function()
    armTumble()
    S.reset("test")
    expect(ataxiaTemp.tumbleDir).toBe(nil)
  end)
end)

describe("Roll Hide -- heal where we landed, then go back in", function()
  local function panicNow()
    fixture(3); mnemRollHide = true
    S._lastPanicAt = nil
    S.onTick(); S.decorate("attack", ";") -- v4.7.482: not left yet, so the panic is the one retreat
    ataxia.vitals = { hpp = 30 }
    S._lastPanicAt = nil
    expect(S.onTick()).toBeTrue()
  end

  it("holds navigation and attacks after the tumble instead of walking back in", function()
    panicNow()
    expect(S.state).toBe("recovering")
    expect(ataxiaTemp.swarmHold).toBeTrue()
    -- Self-ticking: a recovery must never wait on an outside event to notice it healed.
    expect(#scheduled > 0).toBeTrue()
  end)

  it("stays put until FULLY healed -- HP alone is not enough", function()
    panicNow()
    MAP.current = 100 -- 2026-11-30: the tumble landed (until it does, the confirming DIAGNOSE waits)
    mobs = 0
    ataxia.vitals = { hpp = 99 }
    ataxia.afflictions = { ["broken left leg"] = true } -- restoration still running
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    ataxia.afflictions = {}
    expect(S.onTick()).toBeTrue()          -- diagnose tick (v4.7.233)
    local sawDiag = false
    for _, c in ipairs(sent) do if c == "diagnose" then sawDiag = true end end
    expect(sawDiag).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("idle") -- healed, clean AND confirmed: hand back for the next run-in
  end)

  it("does not land -- it never left the ground", function()
    panicNow()
    mobs = 0
    ataxia.vitals = { hpp = 99 }
    ataxia.afflictions = {}
    local before = #sent
    S.onTick()
    for i = before + 1, #sent do expect(sent[i] ~= "land").toBeTrue() end
  end)

  -- REQUIREMENT REVERSED AGAIN, v4.7.482, from a death log. v4.7.233 tumbled on from here, and
  -- the 2026-11-09 log shows the cost: seven retreats in 35 seconds between a room of three and a
  -- room of one, healing nothing. User: "we should only tumble once. That is it."
  it("hands back to the basher when a denizen wanders in, with no second tumble", function()
    panicNow()
    MAP.current = 100                      -- the tumble landed
    mobs = 2
    local before = #sent
    expect(S.onTick()).toBeFalse()
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmHold).toBe(nil)
    for i = before + 1, #sent do expect(sent[i]:find("tumble", 1, true) == nil).toBeTrue() end
  end)

  it("does not tumble again while recovering", function()
    panicNow()
    mobs = 0
    clock = clock + 60 -- well past PANIC_COOLDOWN
    ataxia.vitals = { hpp = 20 } -- still deep in panic territory
    local before = #sent
    S.onTick()
    for i = before + 1, #sent do expect(sent[i]:find("tumble", 1, true) == nil).toBeTrue() end
  end)

  it("defaults to 35% and migrates a stored 40 exactly once", function()
    fixture(1)
    cfg.swarm = { enabled = true, threshold = 3, panicAt = 40 } -- the old shipped default
    expect(S._cfg().panicAt).toBe(35)
    -- ...but 40 stays TYPEABLE afterwards: `mnem swarm panic 40` must not be dragged back to
    -- 35 by the next _cfg() call, which happens every tick.
    S._cfg().panicAt = 40
    expect(S._cfg().panicAt).toBe(40)
  end)
end)

describe("which jump -- Bard backflips, everyone leaps", function()
  local function asBard()
    gmcp.Char = { Status = { class = "Bard" } }
  end
  local function lastJump()
    for i = #sent, 1, -1 do
      if sent[i]:find("leap ", 1, true) or sent[i]:find("backflip ", 1, true) then return sent[i] end
    end
  end

  it("uses backflip for a Bard -- faster balance on every tactical retreat", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    asBard()
    S._tacticalGo("s", nil)
    expect(lastJump()).toBe("queue addclear free lvmove <stand/backflip s>")
  end)

  it("leaves every other class on leap", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    gmcp.Char = { Status = { class = "Runewarden" } }
    S._tacticalGo("s", nil)
    expect(lastJump()).toBe("queue addclear free lvmove <stand/leap s>")
  end)

  it("`mnem swarm leap off` leaves the backflip alone: it is the Bard's own jump", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    asBard()
    S._cfg().leap = false
    local verb = S.moveVerb("s")
    S._cfg().leap = true
    expect(verb).toBe("backflip")
  end)

  -- The safeguard. Several of this module's jumps exist to clear our OWN icewall, and
  -- greaves-LEAP is the ability confirmed to do that; backflip is NOT confirmed to. Being
  -- wrong there is not a slow move, it is a silent no-op in the indoor low-HP escape --
  -- the anti-death ladder livelocking at crash HP, which is why the leap exists at all.
  it("falls back to leap when crossing OUR OWN walled edge", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    asBard()
    S.wallRaised[200] = "south" -- we walled the edge we are about to cross
    expect(S.moveVerb("s")).toBe("leap")
  end)

  it("still backflips across an edge that is not the walled one", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    asBard()
    S.wallRaised[200] = "south"
    expect(S.moveVerb("n")).toBe("backflip")
  end)

  it("falls back to leap when the wall state cannot be resolved to a direction", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    asBard()
    S.wallRaised[200] = true -- legacy/boolean marker: we know a wall stands, not where
    expect(S.moveVerb("s")).toBe("leap")
  end)

  it("is unaffected by a wall in a DIFFERENT room", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    asBard()
    S.wallRaised[100] = "south" -- the funnel room's wall, not ours
    expect(S.moveVerb("s")).toBe("backflip")
  end)
end)

-- MOUNTED OUTRANKS ALL OF IT (v4.7.345). User: "When mounted, we should use mountjump instead of
-- LEAP." From the saddle the game refuses the leap -- "You cannot do that while mounted." -- so
-- every branch above is moot: MOUNTJUMP is the verb that crosses. (The backflip is taken on the
-- same path by default, not because it has been seen refused -- see S.moveVerb.)
-- These load the REAL mount module rather than stubbing it, because what is being pinned is that
-- these two files agree about the belief.
describe("mounted: every jump in this module becomes a mountjump", function()
  local loaded = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/basher/013_Mounts.lua")

  local function asBard()
    gmcp.Char = { Status = { class = "Bard" } }
  end
  local function lastJump()
    for i = #sent, 1, -1 do
      if sent[i]:find("lvmove <stand/", 1, true) then return sent[i] end
    end
  end

  it("loads the mount module", function()
    expect(loaded).toBeTrue()
    expect(type(ataxiaBasher_mountVerb)).toBe("function")
  end)

  it("moveVerb answers mountjump before it looks at the wall or the class", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    asBard()
    S.wallRaised[200] = "south"            -- our own wall, which would force a leap on foot
    expect(S.moveVerb("s")).toBe("leap")
    ataxiaBasher_mountedSet(true)
    expect(S.moveVerb("s")).toBe("mountjump")
    expect(S.moveVerb("n")).toBe("mountjump") -- ...and where a Bard would have backflipped
  end)

  it("the tactical move goes out as a mountjump, and is recorded for the refusal", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mountedSet(true)
    S._tacticalGo("s", nil)
    expect(lastJump()).toBe("queue addclear free lvmove <stand/mountjump s>")
    expect(ataxiaTemp.lastJump.dir).toBe("s")
    expect(ataxiaTemp.lastJump.verb).toBe("mountjump")
  end)

  it("...and is still a plain leap on foot", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    S._tacticalGo("s", nil)
    expect(lastJump()).toBe("queue addclear free lvmove <stand/leap s>")
    expect(ataxiaTemp.lastJump.verb).toBe("leap") -- recorded either way: that is what recovers it
  end)

  it("the wall escape suffix -- both the first (point + jump) and the follow-ups", function()
    fixture(4); ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mountedSet(true)
    S.mode, S.swarmRoom, S.backShort, S.backLong = "wall", 200, "s", "south"
    S.wallRaised = {}
    local first = S._escapeSuffix(";")
    expect(first:find("mountjump s", 1, true) ~= nil).toBeTrue()
    expect(first:find("point ", 1, true) ~= nil).toBeTrue()   -- the wall still goes up
    expect(first:find(";leap ", 1, true)).toBeNil()
    local again = S._escapeSuffix(";")                         -- the wall stands now
    expect(again).toBe(";mountjump s")
  end)

  -- The ledger belongs to the tactic that wrote it (v4.7.351, deep review): a refusal arriving
  -- after S.reset must not re-send a move nobody still wants.
  it("S.reset forgets the jump ledger", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mountedSet(true)
    S._tacticalGo("s", nil)
    expect(ataxiaTemp.lastJump ~= nil).toBeTrue()
    S.reset("test")
    expect(ataxiaTemp.lastJump).toBeNil()
  end)

  it("the re-entry jump back over our own wall", function()
    fixture(0); ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mountedSet(true)
    S.state, S.mode, S.fwdShort, S.swarmRoom = "funnel", "wall", "n", 200
    S._beginReenter()
    expect((lastJump() or ""):find("mountjump n", 1, true) ~= nil).toBeTrue()
  end)
end)

-- ROLL HIDE OUTRANKS THE ICEWALL (v4.7.223). User: "if we have roll hide boon, we dont need to
-- icewall, just tumble out." The wall was never a barrier -- denizens walk through icewalls
-- without Maklak's Promise, so it only PACED the swarm -- and it costs a balance-gated `point`,
-- a wall-memory entry and a melt cycle later. Shedding every pursuer beats pacing them.
-- TERROR OF THE SKIES (v4.7.447). User: "As dragon we can leave without them tracking which is
-- like roll hide and maklak's promise". Any move sheds non-boss pursuers, so it takes Roll Hide's
-- paths with a plain step instead of a tumble -- except when the ripple's boss is in the room.
describe("Terror of the Skies -- leaving sheds the swarm", function()
  local function has(needle)
    for _, c in ipairs(sent) do if c == needle then return true end end
    return false
  end

  it("panics out with a plain step, then heals where it lands", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";") -- v4.7.482: not left yet, so this step is the one retreat
    mnemTerrorSkies = true
    ataxia.vitals = { hpp = 30 }
    S._lastPanicAt = nil
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(has("queue addclear free lvmove <stand/s>")).toBeTrue()
    expect(has("queue addclear free lvmove <stand/tumble s>")).toBeFalse()
  end)

  it("lands first when flying, then steps (the recovery is on the ground)", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick()
    mobs = 3; S.onTick()
    expect(S.flying).toBeTrue()
    S._restoreRetreat() -- v4.7.482: this test is about the order of the two commands, not the latch
    MAP.rooms[100].exits.west = 50
    mnemTerrorSkies = true
    ataxia.vitals = { hpp = 30 }
    S._lastPanicAt = nil
    expect(S.onTick()).toBeTrue()
    local landAt, stepAt
    for i, c in ipairs(sent) do
      if c == "land" and not landAt then landAt = i end
      if c == "queue addclear free lvmove <stand/w>" then stepAt = i end
    end
    expect(landAt ~= nil and stepAt ~= nil).toBeTrue()
    expect(landAt < stepAt).toBeTrue()
  end)

  it("steps out of the pull, even with Roll Hide too", function()
    fixture(3)
    mnemTerrorSkies = true; mnemRollHide = true
    S.onTick()
    expect(withAlias(S.decorate("attack", ";"))).toBe("attack;lvmove <stand/s>")
  end)

  it("takes the plain pull indoors instead of walling", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    cfg.swarm.icewall = true
    mnemTerrorSkies = true
    expect(S.onTick()).toBeTrue()
    expect(S.mode).toBe("pull")
  end)

  it("an icy room still tumbles", function()
    fixture(3)
    mnemTerrorSkies = true
    S.icyRooms = { [200] = true, [100] = true }
    expect(S._shedCmd("w")).toBe("tumble w")
    S.icyRooms = {}
    expect(S._shedCmd("w")).toBe("w")
  end)

  it("the ripple's boss in the room: Terror sheds nothing; Roll Hide still tumbles", function()
    fixture(3)
    mnemTerrorSkies = true
    M.run.boss = "a towering fire lord"
    ataxia.denizensHere = { [1001] = "a towering fire lord", [1002] = "a fire imp" }
    local ok, err = pcall(function()
      expect(S._shedsPursuers()).toBeFalse()
      mnemRollHide = true
      expect(S._shedsPursuers()).toBeTrue()
      expect(S._shedCmd("w")).toBe("tumble w")
      M.run.boss = nil -- an UNKNOWN boss does not switch Terror off
      mnemRollHide = false
      expect(S._shedsPursuers()).toBeTrue()
    end)
    ataxia.denizensHere = nil
    if not ok then error(err, 0) end
  end)
end)

describe("Roll Hide replaces the icewall", function()
  it("takes the plain pull indoors instead of walling, while the boon is up", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    cfg.swarm.icewall = true
    mnemRollHide = true
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("pulling")
    expect(S.mode).toBe("pull")
    -- ...and no bracers were pointed: that is the balance the boon saves us.
    for _, c in ipairs(sent) do expect(c:find("point ", 1, true) == nil).toBeTrue() end
    mnemRollHide = false
  end)

  it("still walls indoors when the boon is NOT up", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    cfg.swarm.icewall = true
    mnemRollHide = false
    expect(S.onTick()).toBeTrue()
    expect(S.mode).toBe("wall")
  end)

  it("tumbles out of the pull rather than stepping, so nothing follows", function()
    fixture(3)
    mnemRollHide = true
    S.onTick()
    local cmd = withAlias(S.decorate("attack", ";"))
    expect(cmd).toBe("attack;lvmove <stand/tumble s>")
    mnemRollHide = false
  end)

  it("steps out normally without the boon -- the funnel branch still has work to do", function()
    fixture(3)
    mnemRollHide = false
    S.onTick()
    expect(withAlias(S.decorate("attack", ";"))).toBe("attack;lvmove <stand/s>")
  end)

  it("leaves the wall-mode suffix alone -- a raised wall still needs leaping", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    cfg.swarm.icewall = true
    mnemRollHide = false
    S.onTick() -- enters wall mode and raises the wall
    local cmd = withAlias(S.decorate("attack", ";"))
    expect(cmd:find("point ", 1, true) ~= nil).toBeTrue()
    expect(cmd:find("leap s", 1, true) ~= nil).toBeTrue()
  end)
end)

-- VITALISING TINCTURE (v4.7.241): a third of max health on a 20s cooldown, which the escape
-- ladder never used. Gated on the BOON and on a command being configured -- I do not know what
-- imbibes a nutritional formulation, and guessing a command is how bare BOONS and bare
-- PERFORMANCE shipped as no-ops that ate real behaviour for a release each.
-- NEVER GO BACK IN HURT (v4.7.242). User, from a death log: "We should've never went back
-- into that room until fully cured!"
--
--   12:50:38  in the funnel room -- fighting what follows (window 2s)
--   12:50:40  trickle over (peak followers: 0) -- re-entering -> w
--
-- Two seconds, 28% HP, still locked. `_beginReenter` re-entered on ONE question -- "did
-- anything follow?" -- and "nothing followed" is not the same fact as "we are ready".
describe("re-entry readiness", function()
  local function funnelled(hp, affs)
    fixture(3)
    ataxiaBasher.inMnemosyne = true
    S.onTick(); S.decorate("attack", ";")   -- pull armed + consumed
    MAP.current = 100                        -- we are in the funnel room
    S.state = "funnel"
    S.fwdShort = "n"
    S.peakFollowers = 0
    ataxia.vitals = { hpp = hp }
    ataxia.afflictions = affs or {}
    sent = {}
  end
  local function movedBack()
    for _, c in ipairs(sent) do
      if c:find("leap n", 1, true) or c:find("backflip n", 1, true) then return true end
    end
    return false
  end

  it("goes back in when healthy and clean", function()
    funnelled(100, {})
    expect(S._beginReenter()).toBeTrue()
    expect(S.state).toBe("reenter")
    expect(movedBack()).toBeTrue()
  end)

  it("refuses at the HP from the death log, and heals instead", function()
    funnelled(28, {})
    expect(S._beginReenter()).toBeTrue()
    expect(S.state).toBe("recovering")   -- not "reenter"
    expect(movedBack()).toBeFalse()
    expect(ataxiaTemp.swarmHold).toBeTrue()
  end)

  -- Health alone is not the question: we left because of a LOCK, so returning while still
  -- carrying it walks back into the thing we fled.
  it("refuses while still afflicted even at full health", function()
    funnelled(100, { slickness = true, asthma = true })
    expect(S._beginReenter()).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(movedBack()).toBeFalse()
  end)

  -- Kept defences must not hold us out forever -- the same exemption the hover already uses.
  it("is not held out by kept defences", function()
    funnelled(100, { blindness = true, deafness = true })
    expect(S._reenterReady()).toBeTrue()
  end)

  it("recovers on the GROUND -- we never left it", function()
    funnelled(28, {})
    S._beginReenter()
    expect(S.recoverGround).toBeTrue()
    for _, c in ipairs(sent) do expect(c ~= "land").toBeTrue() end
  end)
end)

describe("Vitalising Tincture", function()
  local function setup(boon, cmd, hp)
    fixture(1); ataxiaBasher.inMnemosyne = true
    mnemVitalisingTincture = boon
    M.tinctureCmd = cmd
    ataxia.vitals = { hpp = hp, hp = hp * 100 }
    ataxiaTemp.tinctureAt = nil
    sent = {}
  end
  local function fired()
    for _, c in ipairs(sent) do if c == "drink formulation" then return true end end
    return false
  end

  it("is inert without the boon, however low we are", function()
    setup(false, "drink formulation", 10)
    expect(S._maybeTincture(10)).toBeFalse()
    expect(fired()).toBeFalse()
  end)

  -- The command is NOT shipped: unset means the whole thing stays quiet rather than sending a
  -- guess and eating the round on a syntax error.
  it("is inert with the boon but no command configured", function()
    setup(true, nil, 10)
    expect(S._maybeTincture(10)).toBeFalse()
    expect(#sent).toBe(0)
  end)

  it("fires at the escape threshold with both in place", function()
    setup(true, "drink formulation", 30)
    expect(S._maybeTincture(30)).toBeTrue()
    expect(fired()).toBeTrue()
  end)

  -- At the escape threshold, not the panic floor: a heal we could have had ten seconds earlier
  -- is a heal we did not get.
  it("does not fire while healthy", function()
    setup(true, "drink formulation", 80)
    expect(S._maybeTincture(80)).toBeFalse()
    expect(fired()).toBeFalse()
  end)

  it("respects its 20s cooldown", function()
    setup(true, "drink formulation", 30)
    expect(S._maybeTincture(30)).toBeTrue()
    sent = {}
    expect(S._maybeTincture(30)).toBeFalse()   -- straight away: still on cooldown
    clock = clock + 21
    expect(S._maybeTincture(30)).toBeTrue()
    mnemVitalisingTincture = false
    M.tinctureCmd = nil
  end)
end)

describe("forced disengage (tactical, not HP-driven)", function()
  local function lastLeap()
    for i = #sent, 1, -1 do if sent[i]:find("leap ", 1, true) then return sent[i] end end
  end

  it("retreats to the cleared room and holds the attack dispatch", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" } -- no hover: takes the pull branch
    S._lastDisengageAt = nil
    expect(S.disengage("phial burst #2")).toBeTrue()
    expect(S.state).toBe("pulling")
    -- Free-queued, never raw: at the moment we decide to leave the balance is normally
    -- spent mid-round, and a raw leap would simply be rejected.
    expect(lastLeap()).toBe("queue addclear free lvmove <stand/leap s>")
  end)

  it("does not need low HP -- that is the whole point", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt = nil
    ataxia.vitals = { hpp = 100 } -- far above escapeAt: the reactive ladder would not fire
    expect(S.disengage("test")).toBeTrue()
    expect(S.state).toBe("pulling")
  end)

  it("is cooldown-limited so repeat bursts cannot churn the retreat", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt = nil
    expect(S.disengage("one")).toBeTrue()
    S.state = "idle" -- pretend the pull completed
    expect(S.disengage("two")).toBeFalse()
    clock = clock + 11
    expect(S.disengage("three")).toBeTrue()
  end)

  -- A failed attempt must not burn the cooldown: the caller that read the fight as lethal
  -- gets to try again the moment a route exists, rather than being locked out for 10s.
  it("returns false WITHOUT stamping the cooldown when there is no route out", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt = nil
    M.explore.fromRoom = nil -- no validated back edge
    expect(S.disengage("no route")).toBeFalse()
    expect(S._lastDisengageAt).toBe(nil)
    M.explore.fromRoom = 100
    expect(S.disengage("route back")).toBeTrue()
  end)

  it("reports success when we are already out and recovering", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    S._lastDisengageAt = nil
    S.state = "recovering"
    local before = #sent
    expect(S.disengage("already gone")).toBeTrue()
    expect(#sent).toBe(before) -- no churn
  end)

  it("is inert when swarm tactics are disabled", function()
    fixture(1); ataxiaBasher.inMnemosyne = true
    S._lastDisengageAt = nil
    cfg.swarm.enabled = false
    local before = #sent
    expect(S.disengage("disabled")).toBeFalse()
    expect(#sent).toBe(before)
    cfg.swarm.enabled = true
  end)
end)

-- ============================================================================
-- v4.7.243 -- the movement lock and escape mode
-- ============================================================================

-- User: "If we tumble and then leap or walk in a direction it cancels the tumble."
-- A tumble is ~4s between "You begin to tumble agilely to the <dir>." and "You tumble out of
-- the room."; anything else we send in that window throws it away. Four of our own code paths
-- could do exactly that, and S.onVitals -- which runs on EVERY prompt and is exempt from every
-- existing hold -- was the worst of them.
describe("the movement lock (v4.7.243)", function()
  local function tumbling()
    fixture(3); ataxiaBasher.inMnemosyne = true
    mnemRollHide = true
    S.onTumbleStart("south")
    sent = {}
  end

  it("is armed by a tumble and released when it lands", function()
    tumbling()
    expect(S.moveLocked()).toBeTrue()
    S.onTumbleDone()
    expect(S.moveLocked()).toBeFalse()
  end)

  it("is off when nothing is tumbling", function()
    fixture(3)
    expect(S.moveLocked()).toBeFalse()
  end)

  it("blocks _tacticalGo -- the jump that cancelled the tumble", function()
    tumbling()
    S._tacticalGo("s", "test")
    expect(#sent).toBe(0)
    S.onTumbleDone()
    S._tacticalGo("s", "test")
    -- v4.7.314: a tactical move now FLUSHES first -- an attack already committed to the server
    -- queue would otherwise take the balance the escape needs. Two sends, in this order.
    expect(#sent).toBe(2)
    expect(sent[1]).toBe("cq all")
    expect(sent[2]:find("s", 1, true) ~= nil).toBeTrue()
  end)

  it("blocks a second panic tumble", function()
    tumbling()
    S._lastPanicAt = nil -- or the panic COOLDOWN would refuse it and the lock go untested
    ataxia.vitals.hpp = 10
    expect(S._maybePanic(10)).toBeFalse()
    expect(#sent).toBe(0)
  end)

  it("blocks the escape ladder's hover", function()
    tumbling()
    gmcp.Room.Info.details = {} -- outdoors: the hover branch
    S.state = "idle"
    expect(S._beginEscape("test")).toBeFalse()
    expect(#sent).toBe(0)
  end)

  -- THE CRITICAL PATH. A Roll Hide pull tumble leaves state == "pulling", so the only early
  -- return in onVitals (the `recovering` one) does not apply -- two seconds later it fired
  -- `cq all` + _beginEscape -> `stand;leap <dir>` into a tumble that was 2s from landing.
  it("stops onVitals cancelling a tumble in flight", function()
    tumbling()
    S.state = "pulling"
    ataxia.vitals.hpp = 12
    gmcp.Char = { Vitals = { hp = "1200", maxhp = "10000" } }
    S.onVitals()
    expect(#sent).toBe(0)
  end)

  -- Healing is NOT movement. Blocking the tincture mid-tumble would take it away at exactly
  -- the moment it is worth most.
  it("does NOT block healing", function()
    tumbling()
    S.state = "pulling"
    mnemVitalisingTincture = true
    M.tinctureCmd = "apply tincture"
    ataxiaTemp.tinctureAt = nil
    ataxia.vitals.hpp = 12
    gmcp.Char = { Vitals = { hp = "1200", maxhp = "10000" } }
    S.onVitals()
    expect(#sent).toBe(1)
    expect(sent[1]).toBe("apply tincture")
    mnemVitalisingTincture = nil
    M.tinctureCmd = nil
  end)
end)

-- User: "We should've stopped attacking here and put a priority on leaving the room."
describe("escape mode (v4.7.243)", function()
  it("arms on every tactical move and reports the room it is leaving", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    expect(ataxiaTemp.escapeMode).toBe(nil)
    S._tacticalGo("s", "retreating")
    expect(ataxiaTemp.escapeMode).toBeTrue()
    expect(ataxiaTemp.escapeRoom).toBe(200)
  end)

  it("clears when the room ACTUALLY changes -- the only proof we got out", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    S._tacticalGo("s", "retreating")
    expect(ataxiaTemp.escapeMode).toBeTrue()
    S.escapeCheckRoom()                 -- same room: still trying
    expect(ataxiaTemp.escapeMode).toBeTrue()
    MAP.current = 100                   -- we arrived
    S.escapeCheckRoom()
    expect(ataxiaTemp.escapeMode).toBe(nil)
  end)

  it("arms on the panic tumble", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    mnemRollHide = true
    S._lastPanicAt = nil -- fixture() rewinds the clock but not the panic cooldown stamp
    ataxia.vitals.hpp = 10
    expect(S._maybePanic(10)).toBeTrue()
    expect(ataxiaTemp.escapeMode).toBeTrue()
  end)

  -- A pull's escape RIDES the next attack (the swarmPullDir decorator turns the round into
  -- "<attack>;<backdir>"), so arming the attack gate at _beginPull time would starve the very
  -- swing carrying the step-out. It must arm only once the chain has actually been sent.
  it("does NOT arm while the pull is still waiting for its swing", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmPullDir).toBe("s")
    expect(ataxiaTemp.escapeMode).toBe(nil) -- the swing must still be allowed through
    S._onPullSent()
    expect(ataxiaTemp.escapeMode).toBeTrue() -- ...and gated the instant it is queued
  end)

  -- Fighting in place is sometimes the best answer. Muting the basher there would be lethal.
  it("does not latch when the escape had nowhere to go", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    M.explore.fromRoom, M.explore.fromDir = nil, nil -- no validated route back
    gmcp.Room.Info.details = { "indoors" }
    S.state = "idle"
    expect(S._beginEscape("test")).toBeFalse()
    expect(ataxiaTemp.escapeMode).toBe(nil)
  end)

  it("is dropped by a reset, so the next context starts clean", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    S._tacticalGo("s", "retreating")
    expect(ataxiaTemp.escapeMode).toBeTrue()
    S.reset("test")
    expect(ataxiaTemp.escapeMode).toBe(nil)
  end)
end)

-- ============================================================================
-- v4.7.245 -- the tumble chain, and the cancellation line
-- ============================================================================
--
-- User log, 2026-08-10: "Seems like tumble is a tad bit broken." FOUR tumbles in nineteen
-- seconds, across rooms whose descriptions named no denizens at all, while the Ablaze affix
-- took ~1,200 per tick. HP went 31% -> 14% and stayed there: a recovery that keeps moving
-- never recovers. v4.7.482 removed the re-tumble altogether: company is fought.
describe("company during a ground recovery (v4.7.245, v4.7.482)", function()
  -- Put us in a ground recovery with company, the state the log was stuck in.
  local function recovering()
    fixture(3); ataxiaBasher.inMnemosyne = true
    mnemRollHide = true
    S._lastPanicAt = nil
    ataxia.vitals.hpp = 30
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    expect(S._maybePanic(30)).toBeTrue()
    expect(S.state).toBe("recovering")
    -- _maybePanic SENDS the tumble; trigger misc_alerts/004 is what arms the state off the
    -- game's "You begin to tumble" line. Stand in for it, then land it.
    S.onTumbleStart("n")
    S.onTumbleDone() -- the tumble landed
    MAP.current = 100
    sent = {}
    mobs = 2         -- ...and the stale denizen list still lists the room we fled
  end
  local function tumbles()
    local n = 0
    for _, c in ipairs(sent) do if c:find("tumble", 1, true) then n = n + 1 end end
    return n
  end

  -- `_roomHasDenizens` reads `ataxia.denizensHere`, fed by gmcp Char.Items, which lags the
  -- room change. The tick that fires ON arrival reads the OLD room's company.
  it("does not re-tumble on the stale denizen list right after landing", function()
    recovering()
    expect(S.onTick()).toBeTrue()   -- tick consumed...
    expect(tumbles()).toBe(0)       -- ...but nothing sent: re-decide on fresh data
    expect(S.state).toBe("recovering")
  end)

  it("hands back to the basher once the arrival has settled and company is real", function()
    recovering()
    clock = clock + 5               -- past ARRIVE_SETTLE
    expect(S.onTick()).toBeFalse()  -- the tick is the basher's now
    expect(S.state).toBe("idle")
    expect(tumbles()).toBe(0)
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(ataxiaTemp.escapeMode).toBe(nil)
  end)

  -- A stamp that outlived its context must not hold the settle open forever: we would stand
  -- attack-gated while something hits us.
  it("a stale future-dated stamp cannot wedge the settle", function()
    recovering()
    S.tumbleResolvedAt = clock + 10000
    expect(S.onTick()).toBeFalse()
    expect(S.state).toBe("idle")
    expect(tumbles()).toBe(0)
  end)
end)

describe("the tumble cancellation line (v4.7.245)", function()
  local function tumbling()
    fixture(3); ataxiaBasher.inMnemosyne = true
    mnemRollHide = true
    S.onTumbleStart("north")
    sent = {}
  end

  -- Before this the trigger printed a banner and flushed the queue, and the state machine
  -- sat on `tumbleDir` for the full TUMBLE_CONFIRM window -- which v4.7.243 made a MOVEMENT
  -- LOCK, so nothing could move for those seconds either.
  it("retries immediately instead of waiting out TUMBLE_CONFIRM", function()
    tumbling()
    S.onTumbleCanceled()
    expect(#sent).toBe(1)
    expect(sent[1]:find("tumble north", 1, true) ~= nil).toBeTrue()
  end)

  it("still respects the retry budget", function()
    tumbling()
    for _ = 1, S.TUMBLE_RETRIES + 1 do S.onTumbleCanceled() end
    expect(#sent).toBe(S.TUMBLE_RETRIES)
    expect(S.moveLocked()).toBeFalse() -- gave up and released the lock
  end)

  it("is inert when no tumble is being tracked", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    sent = {}
    S.onTumbleCanceled()
    expect(#sent).toBe(0)
  end)

  it("is inert outside the tower", function()
    tumbling()
    ataxiaBasher.inMnemosyne = false
    S.onTumbleCanceled()
    expect(#sent).toBe(0)
    ataxiaBasher.inMnemosyne = true
  end)
end)

-- ============================================================================
-- v4.7.252 -- a tumble in flight is not "nowhere to go"
-- ============================================================================
describe("recovery while a tumble is still in the air", function()
  local function recovering()
    fixture(3); ataxiaBasher.inMnemosyne = true
    mnemRollHide = true
    S._lastPanicAt = nil
    ataxia.vitals.hpp = 30
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    expect(S._maybePanic(30)).toBeTrue()
    S.onTumbleStart("n")   -- the game confirms the tumble started
    sent = {}
    mobs = 2               -- ...and something is in the room with us
  end

  -- THE LIVE BUG: the v4.7.243 move lock made `dir` falsy while a tumble was mid-air, and the
  -- fall-through read that as "we cannot leave" -- abandoning the recovery, clearing the hold
  -- and handing the round back to the basher WHILE THE ESCAPE WAS STILL RESOLVING.
  it("holds the recovery instead of handing back", function()
    recovering()
    clock = clock + 5                 -- past the arrival settle
    expect(S.moveLocked()).toBeTrue() -- the tumble has not landed yet
    expect(S.onTick()).toBeTrue()     -- tick consumed...
    expect(S.state).toBe("recovering") -- ...and we are STILL recovering
    expect(ataxiaTemp.swarmHold).toBeTrue() -- the basher is still held off
  end)

  it("sends nothing while it waits -- a second tumble would cancel the first", function()
    recovering()
    clock = clock + 5
    S.onTick()
    local tumbles = 0
    for _, c in ipairs(sent) do if c:find("tumble", 1, true) then tumbles = tumbles + 1 end end
    expect(tumbles).toBe(0)
  end)

  -- ...but a resolved tumble must still hand back: standing attack-gated while something hits us
  -- is the one thing worse than trading.
  it("still hands back once the tumble has resolved and landed", function()
    recovering()
    S.onTumbleDone()                  -- the tumble resolved
    MAP.current = 100                 -- ...and we are out
    clock = clock + 5
    expect(S.onTick()).toBeFalse()
    expect(S.state).toBe("idle")
  end)
end)

-- User: "We do have manaleech so our mana will decrease over time."
describe("manaleech must not hold a recovery (v4.7.252)", function()
  it("does not count as an affliction for readiness", function()
    fixture(3)
    ataxia.afflictions = { manaleech = true }
    expect(S._afflicted()).toBeFalse()
  end)

  it("a real affliction still does", function()
    fixture(3)
    ataxia.afflictions = { manaleech = true, paralysis = true }
    expect(S._afflicted()).toBeTrue()
    ataxia.afflictions = {}
  end)

  -- It is a DRAIN: waiting does not recover from it, it pays for it. Before this, a hover with
  -- manaleech up could never satisfy the aff-free gate and burned its full 60s cap.
  it("lets a healed recovery actually complete", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    S.state = "recovering"
    S.recoverGround = true
    S.recoverStarted = clock  -- `now` is module-local; the fixture clock is the same source
    S.recoverDiagnosed = true
    ataxia.vitals.hpp = 99
    gmcp.Char = { Vitals = { hp = "9900", maxhp = "10000" } }
    ataxia.afflictions = { manaleech = true }
    mobs = 0
    S.onTick()
    expect(S.state).toBe("idle")   -- handed back to the sweep, recovery done
    ataxia.afflictions = {}
  end)
end)

-- ============================================================================
-- v4.7.256 -- the escape routes refuse lava
-- ============================================================================
--
-- Death log: "LOW HP (65%) retreating -> s" walked into boiling lava, and at 20% the ladder
-- chose it again. 6,874 unblockable a tick, three times, dead. The room we came from is
-- normally the safest square on the grid -- but "we walked through it" is not the same fact
-- as "it is survivable".
describe("escape routes refuse lava (v4.7.256)", function()
  it("_backDir returns nil rather than retreating into it", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    expect(S._backDir()).toBe("s")            -- normally the cleared room behind us
    M.explore.lavaRooms = { [100] = true }    -- ...which turns out to be lava
    expect(S._backDir()).toBe(nil)            -- nil -> shield fallback, not death
    M.explore.lavaRooms = {}
  end)

  it("_backDir also refuses on the remembered EDGE", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    M.explore.lavaEdges = { [200] = { south = true } }
    expect(S._backDir()).toBe(nil)
    M.explore.lavaEdges = {}
  end)

  -- The lava edge must sort BEFORE the safe one, or the scan would reach the safe exit first
  -- and the test would pass whether or not the guard exists. (It did, on the first draft.)
  it("the panic tumble never tumbles into it", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    MAP.rooms[200].exits = { east = 0, west = 0 }
    M.explore.fromRoom, M.explore.fromDir = nil, nil  -- no back route: force the scan
    S.wallRaised = {}
    S.fwdShort = nil
    M.explore.lavaEdges = { [200] = { east = true } } -- "east" sorts first
    expect(S._panicDir()).toBe("w")           -- skips the lava despite it sorting first
    M.explore.lavaEdges = {}
  end)

  it("panic direction is deterministic", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    MAP.rooms[200].exits = { south = 100, east = 0, north = 0 }
    S.wallRaised = {}
    local first = S._panicDir()
    for _ = 1, 10 do expect(S._panicDir()).toBe(first) end
  end)
end)

-- Restore the mock send for whoever runs after us (see the note at the top).
send = _mockSend

-- ---------------------------------------------------------------------------
-- v4.7.321: THE HOVER IS NOT A SANCTUARY (a death, 2026-09-18). Dream horrors FLEW UP after us,
-- knocked us to the ground, and we sat there ~52s with every attack held by the recovery hover
-- until its 60s cap -- then re-hovered into a web that refused the fly, and died.
-- ---------------------------------------------------------------------------
describe("the recovery hover checks its own premise", function()
  -- `send` is the mock's own from here on (restored above), so a test that asserts on commands
  -- captures locally -- and restores even if its body throws.
  local function capture(fn)
    local got, real = {}, send
    send = function(cmd) got[#got + 1] = moveNorm(cmd) end
    local ok, err = pcall(fn)
    send = real
    if not ok then error(err, 0) end
    return got
  end
  local function has(cmds, want)
    for i, c in ipairs(cmds) do if c == want then return i end end
    return nil
  end
  local FLY = "queue addclear free lvmove <stand/fly>"
  -- Start a hover, SEE it airborne with an empty sky (the evidence the checks key on), and step
  -- past the takeoff settle.
  local function hovering()
    fixture(2)
    ataxiaBasher.inMnemosyne = true
    ataxia.vitals = { hpp = 30 }
    S.onTick()                                  -- low HP -> fly and hover
    expect(S.state).toBe("recovering")
    mobs = 0                                    -- Char.Items reflects the (empty) SKY
    S.onFlightUp()                              -- the fly line
    gmcp.Room.Info.name = "Flying above A corridor."
    ataxia.vitals = { hpp = 60 }                -- recovering; not yet at recoverAt
    clock = clock + 2
    expect(S.onTick()).toBeTrue()               -- the hover sees itself airborne
    expect(S.state).toBe("recovering")
    expect(S.hoverSeenUpAt ~= nil).toBeTrue()
    clock = clock + 2                           -- past ARRIVE_SETTLE
  end
  local function done()
    gmcp.Room.Info.name = nil
    M.explore.settling = false
  end

  it("a real hover with an empty sky keeps holding -- and nothing lands it", function()
    hovering()
    local cmds = capture(function() expect(S.onTick()).toBeTrue() end)
    expect(S.state).toBe("recovering")
    expect(ataxiaTemp.swarmHold).toBeTrue()
    expect(has(cmds, "land")).toBe(nil)
    done()
  end)

  -- THE DEATH: gmcp stopped saying "Flying above" at 12:10:37 and the swarm never noticed.
  it("ends the hover when gmcp says we are no longer airborne -- releasing BOTH holds", function()
    hovering()
    gmcp.Room.Info.name = "A narrow pathway of grey pebbles."
    expect(S.onTick()).toBeTrue()               -- consumed: the landing settles
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmHold).toBe(nil)      -- the recovery hold
    expect(ataxiaTemp.escapeMode).toBe(nil)     -- ...and the escape mode the hover also armed
    expect(S.grounded).toBeTrue()               -- whatever did it lives on this ripple
    expect(M.explore.settling).toBeTrue()
    done()
  end)

  it("ends the hover when a denizen is in the air with us, and comes down", function()
    hovering()
    mobs = 2
    local cmds = capture(function() expect(S.onTick()).toBeTrue() end)
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(S.grounded).toBeTrue()
    expect(has(cmds, "land") ~= nil).toBeTrue() -- gmcp says we are up: get out of the air
    done()
  end)

  -- The review's lead finding. FLY needs balance: at the first ticks we are often still on the
  -- ground, and gmcp (correctly) lists the mobs we are fleeing. The first cut called that
  -- "company in the air", killed the hover before takeoff and latched no-flying for the ripple.
  it("never calls the ground we are leaving 'company in the air' -- before takeoff", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick()
    ataxia.vitals = { hpp = 40 }
    gmcp.Room.Info.name = "A corridor."         -- the fly is still waiting on balance
    for _ = 1, 4 do                             -- 8s, all inside FLY_CONFIRM_MAX (mobs stay 2)
      clock = clock + 2
      expect(S.onTick()).toBeTrue()
      expect(S.state).toBe("recovering")
    end
    expect(S.grounded).toBe(nil)
    done()
  end)

  -- The mutation review's hole: the tick only looks every RECOVER_TICK, so a knock-down inside the
  -- first window left no "seen up" -- and the knock-down check never armed until the 60s cap.
  it("a takeoff noted by the gmcp.Room event is judged even if a tick never saw it", function()
    fixture(2)
    ataxiaBasher.inMnemosyne = true
    ataxia.vitals = { hpp = 30 }
    S.onTick()
    mobs = 0
    ataxia.vitals = { hpp = 60 }
    local mock = require("mock_mudlet")
    local list = mock.named_handlers and mock.named_handlers["gmcp.Room"]
    local handler = list and list[swarmRoomH]
    expect(type(handler)).toBe("function")
    gmcp.Room.Info.name = "Flying above A corridor."
    handler("gmcp.Room")                        -- the takeoff, as gmcp reports it
    clock = clock + 1
    gmcp.Room.Info.name = "A narrow pathway."   -- knocked down before any tick saw us up
    clock = clock + 1
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("idle")
    expect(S.grounded).toBeTrue()
    done()
  end)

  -- Wings, class flight, anything but the ring: no 022 line, so no flightConfirmed. The check is
  -- keyed on what gmcp showed, not on the line.
  it("a hover seen up by gmcp alone is still judged when it comes down", function()
    fixture(2)
    ataxiaBasher.inMnemosyne = true
    ataxia.vitals = { hpp = 30 }
    S.onTick()
    mobs = 0
    ataxia.vitals = { hpp = 60 }
    gmcp.Room.Info.name = "Flying above A corridor."
    clock = clock + 2
    expect(S.onTick()).toBeTrue()
    expect(S.flightConfirmed).toBe(nil)
    clock = clock + 2
    gmcp.Room.Info.name = "A narrow pathway."
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("idle")
    done()
  end)

  it("does not call a missing room name 'no longer airborne'", function()
    hovering()
    gmcp.Room.Info.name = nil                   -- no word from gmcp is not a word about the ground
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    done()
  end)

  it("a kite converting to a hover carries no earlier hover's evidence", function()
    fixture(3)
    ataxiaBasher.inMnemosyne = true
    S.state, S.flying, S.flightConfirmed = "funnel", true, true
    S.funnelRoom = MAP.current
    S.hoverSeenUpAt = clock - 100               -- a previous hover's, never cleared
    gmcp.Char = { Vitals = { hp = "2000", maxhp = "10000" } }
    S.onVitals()
    gmcp.Char = nil
    expect(S.state).toBe("recovering")
    ataxia.vitals = { hpp = 20 }
    gmcp.Room.Info.name = "A corridor."         -- mid-swing: the kite had landed to hit
    clock = clock + 2
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")          -- not "knocked out of the sky"
    done()
  end)

  it("only a LEADING 'Flying above' is flight -- the mapper strips it the same way", function()
    gmcp.Room.Info.name = "Flying above A corridor."
    expect(S._gmcpFlying()).toBeTrue()
    gmcp.Room.Info.name = "The Hall of Flying above the Sea"
    expect(S._gmcpFlying()).toBeFalse()
    done()
  end)

  it("times the settle from TAKEOFF, not from the fly send", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick()
    ataxia.vitals = { hpp = 40 }
    clock = clock + 4                           -- a slow takeoff: two balances
    S.onFlightUp()
    gmcp.Room.Info.name = "Flying above A corridor."
    -- mobs stays 2: Char.Items has not been re-pushed for the sky yet
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")          -- inside ARRIVE_SETTLE of the takeoff
    mobs = 0                                    -- the sky's own (empty) list arrives
    clock = clock + 2
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    done()
  end)

  it("ends the hover when the fly never took -- without grounding the ripple", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick()                                  -- fly sent; nothing ever says we are up
    mobs = 0
    ataxia.vitals = { hpp = 60 }
    gmcp.Room.Info.name = "A corridor."
    clock = clock + 8
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")          -- a slow balance is not a failure yet
    clock = clock + 3                           -- past FLY_CONFIRM_MAX (10)
    local cmds = capture(function() expect(S.onTick()).toBeTrue() end)
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(S.grounded).toBe(nil)                -- transient cause: the ripple may still fly
    expect(S._canFly()).toBeTrue()
    expect(has(cmds, "cq all") ~= nil).toBeTrue() -- the fly may still be queued: kill it
    expect(has(cmds, "land")).toBe(nil)         -- no evidence we ever left the ground
    done()
  end)

  it("a stale confirmation from an earlier hover is not evidence for this one", function()
    fixture(2)
    S.flightConfirmed, S.flightUpAt = true, clock - 30 -- an earlier hover's, never cleared
    ataxia.vitals = { hpp = 30 }
    S.onTick()
    expect(S.flightConfirmed).toBe(nil)
    ataxia.vitals = { hpp = 40 }
    gmcp.Room.Info.name = "A corridor."
    clock = clock + 2
    local cmds = capture(function() expect(S.onTick()).toBeTrue() end)
    expect(S.state).toBe("recovering")          -- not judged: we have not been seen up
    expect(has(cmds, FLY) ~= nil).toBeTrue()    -- ...so the eaten-fly re-send still runs
    -- ...and the stale stamp does not pass for a takeoff: the budget still ends a fly that never took.
    clock = clock + 9
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("idle")
    done()
  end)

  -- The ring's fly line (022) is proof of takeoff on its own: the budget is for a fly with NO
  -- evidence, and must not call a confirmed takeoff a failed one because gmcp is silent.
  it("the fly line alone is proof of takeoff -- the budget does not fire", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick()
    mobs = 0
    ataxia.vitals = { hpp = 60 }
    clock = clock + 3
    S.onFlightUp()
    gmcp.Room.Info.name = nil                   -- gmcp silent about the room
    clock = clock + 9                           -- 12s after the send: past FLY_CONFIRM_MAX
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    done()
  end)

  it("stops re-sending fly once gmcp says we are up (no captured line needed)", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    S.onTick()
    mobs = 0
    ataxia.vitals = { hpp = 40 }
    gmcp.Room.Info.name = "Flying above A corridor." -- wings/class flight: no 022 line
    clock = clock + 2
    local cmds = capture(function() expect(S.onTick()).toBeTrue() end)
    expect(has(cmds, FLY)).toBe(nil)
    expect(S.state).toBe("recovering")
    done()
  end)

  it("does not trust the room name under dementia", function()
    hovering()
    MAP.drActive = function() return true end
    gmcp.Room.Info.name = "A hallucinated hall."
    local ok, err = pcall(function()
      expect(S.onTick()).toBeTrue()
      expect(S.state).toBe("recovering")
    end)
    MAP.drActive = nil
    done()
    if not ok then error(err, 0) end
  end)

  it("hands back to FIGHT, not a new escape, when HP is no longer low", function()
    hovering()
    ataxia.vitals = { hpp = 80 }                -- above escapeAt: the ladder does not re-run
    gmcp.Room.Info.name = "A narrow pathway."
    S.onTick()
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(ataxiaTemp.escapeMode).toBe(nil)
    done()
  end)

  it("re-runs the ladder ON FOOT when HP is still low", function()
    hovering()
    ataxia.vitals = { hpp = 20 }
    gmcp.Room.Info.name = "A narrow pathway."
    expect(S.onTick()).toBeTrue()
    expect(S.grounded).toBeTrue()
    expect(S.state).toBe("pulling")             -- the grounded retreat, not another hover
    expect(ataxiaTemp.escapeMode).toBeTrue()
    expect(S.flying).toBe(nil)
    done()
  end)

  -- The flyer lines, as the trigger feeds them.
  it("a flyer rising to our level ends the hover at once, and we come down", function()
    hovering()
    local cmds = capture(function()
      S.onFlightTruth("A dream horror flies up to your level from below.")
    end)
    expect(S.state).toBe("idle")
    expect(S.grounded).toBeTrue()
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(has(cmds, "land") ~= nil).toBeTrue()
    done()
  end)

  it("a flyer swooping down beside us ends the hover", function()
    hovering()
    S.onFlightTruth("A dream horror swoops down from the skies to land beside you.")
    expect(S.state).toBe("idle")
    expect(S.flying).toBe(nil)
    expect(S.grounded).toBeTrue()
    done()
  end)

  it("a flyer during a KITE ends the kite properly -- landing, not just forgetting", function()
    fixture(3)
    ataxiaBasher.inMnemosyne = true
    S.state, S.flying = "funnel", true
    local cmds = capture(function()
      S.onFlightTruth("A dream horror flies up to your level from below.")
    end)
    expect(S.grounded).toBeTrue()
    expect(S.state).toBe("idle")
    expect(S.flying).toBe(nil)
    expect(has(cmds, "land") ~= nil).toBeTrue()
  end)

  it("a flyer seen on the ground latches the ripple and touches nothing else", function()
    fixture(2)
    ataxiaBasher.inMnemosyne = true
    local cmds = capture(function()
      S.onFlightTruth("A dream horror swoops down from the skies to land beside you.")
    end)
    expect(S.grounded).toBeTrue()
    expect(S.state).toBe("idle")
    expect(#cmds).toBe(0)
  end)

  it("outside the tower the lines mean nothing", function()
    fixture(2)
    local was = ataxiaBasher.inMnemosyne
    ataxiaBasher.inMnemosyne = false
    S.onFlightTruth("A dream horror flies up to your level from below.")
    ataxiaBasher.inMnemosyne = was
    expect(S.grounded).toBe(nil)
  end)

  it("'You are not flying, my friend.' corrects the physical belief -- only", function()
    fixture(2)
    ataxiaBasher.inMnemosyne = true
    S.state, S.flying, S.flightConfirmed = "funnel", true, true -- a kite
    S.onFlightTruth("You are not flying, my friend.")
    expect(S.flightConfirmed).toBe(nil)
    expect(S.flying).toBeTrue()                 -- the kite's MODE flag is not the line's to clear
    expect(S.state).toBe("funnel")
  end)

  -- The death's 12:11:29: the reply to the cap's `land` arrived after a NEW hover had begun.
  it("a stale 'not flying' reply does not kill a new hover", function()
    hovering()
    S.onFlightTruth("You are not flying, my friend.")
    expect(S.state).toBe("recovering")
    expect(S.onTick()).toBeTrue()               -- gmcp still says we are up; the sky is empty
    expect(S.state).toBe("recovering")
    done()
  end)

  -- The re-hover into the web -- and the retreat that would have been refused just the same.
  it("bound: no hover, no retreat, nothing armed or announced", function()
    fixture(2)
    ataxia.afflictions = { webbed = true }
    expect(S._canFly()).toBeFalse()
    expect(S._canHover()).toBeFalse()
    expect(S._escapeRouteReady()).toBeFalse()
    expect(S._beginEscape()).toBeFalse()
    expect(ataxiaTemp.escapeMode).toBe(nil)
    expect(S.state).toBe("idle")
    ataxia.vitals = { hpp = 30 }                -- and the tick's low-HP branch agrees
    S.onTick()
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(ataxiaTemp.escapeMode).toBe(nil)
    for _, k in ipairs({ "entangled", "transfixation", "impaled", "paralysis", "bound", "daeggerimpale" }) do
      ataxia.afflictions = { [k] = true }
      expect(S._bound()).toBeTrue()
    end
    ataxia.afflictions = {}
    expect(S._canFly()).toBeTrue()
    expect(S._escapeRouteReady()).toBeTrue()
  end)

  -- Same principle as v4.7.314's _escapeRouteReady: do not tear down what you cannot replace.
  it("bound mid-pull: low HP does not flush a tactic it cannot replace", function()
    fixture(3)
    S.onTick()
    expect(S.state).toBe("pulling")
    ataxia.afflictions = { webbed = true }
    gmcp.Char = { Vitals = { hp = "2000", maxhp = "10000" } }
    local cmds = capture(function() S.onVitals() end)
    gmcp.Char = nil
    expect(S.state).toBe("pulling")
    expect(has(cmds, "cq all")).toBe(nil)
    clock = clock + 3
    ataxia.vitals = { hpp = 20 }
    cmds = capture(function() S.onTick() end)
    ataxia.afflictions = {}
    expect(has(cmds, "cq all")).toBe(nil)
    expect(S.state).toBe("pulling")
  end)

  it("a fresh hover flushes the committed queue before the fly -- except in lava", function()
    fixture(2)
    ataxia.vitals = { hpp = 30 }
    local cmds = capture(function() S.onTick() end)
    local flush, fly = has(cmds, "cq all"), has(cmds, FLY)
    expect(flush ~= nil and fly ~= nil).toBeTrue()
    expect(flush < fly).toBeTrue()
    fixture(2)
    local realLava = M.roomLava
    M.roomLava = function() return true end
    ataxia.vitals = { hpp = 30 }
    local ok, err = pcall(function() cmds = capture(function() S._beginEscape() end) end)
    M.roomLava = realLava
    if not ok then error(err, 0) end
    expect(has(cmds, "cq all")).toBe(nil)       -- the queued lava escape must survive
    expect(has(cmds, FLY) ~= nil).toBeTrue()
  end)

  -- The pre-existing race the hover exit made immediate: onVitals reset the escape it had
  -- started two seconds earlier and re-ran the ladder from a clobbered anchor.
  it("an escape it just started owns the situation -- for a bounded time", function()
    fixture(2)
    gmcp.Room.Info.details = { "indoors" }
    ataxia.vitals = { hpp = 30 }
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("pulling")
    clock = clock + 3                           -- past EMERGENCY_COOLDOWN, inside ESCAPE_OWN
    gmcp.Char = { Vitals = { hp = "2000", maxhp = "10000" } }
    local cmds = capture(function() S.onVitals() end)
    expect(S.state).toBe("pulling")
    expect(has(cmds, "cq all")).toBe(nil)       -- the retreat was not flushed
    clock = clock + 3
    ataxia.vitals = { hpp = 20 }
    cmds = capture(function() expect(S.onTick()).toBeTrue() end)
    expect(has(cmds, "cq all")).toBe(nil)       -- ...nor by the tick's low-HP branch
    clock = clock + (tonumber(S.ESCAPE_OWN) or 8) -- a stuck escape cannot wedge the ladder
    cmds = capture(function() S.onVitals() end)
    expect(has(cmds, "cq all") ~= nil).toBeTrue()
    gmcp.Char = nil
  end)

  -- The ownership belongs to the ESCAPE: a pull begun after it has ended must stay replaceable,
  -- or a low-HP prompt mid-pull would be ignored for the rest of the window.
  it("a pull is a tactic, not an escape -- vitals may still replace it", function()
    fixture(3)
    S._escapeStartedAt = clock - 1              -- an escape that ended a moment ago
    S.onTick()
    expect(S.state).toBe("pulling")
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    local cmds = capture(function() S.onVitals() end)
    gmcp.Char = nil
    expect(has(cmds, "cq all") ~= nil).toBeTrue()
    expect(S.state ~= "pulling").toBeTrue()
  end)

  it("lands a stray flight nothing else will land -- throttled", function()
    fixture(0)
    gmcp.Room.Info.name = "Flying above A corridor."
    local cmds = capture(function() S.onTick() end)
    expect(has(cmds, "land") ~= nil).toBeTrue()
    cmds = capture(function() S.onTick() end)
    expect(has(cmds, "land")).toBe(nil)         -- a refused land cannot spam
    clock = clock + 3
    cmds = capture(function() S.onTick() end)
    expect(has(cmds, "land") ~= nil).toBeTrue()
    done()
  end)

  it("the escape-mode banner never claims we are swinging while any hold is up", function()
    local function expire(hold)
      fixture(2)
      local said, cb = {}, nil
      local realEcho, realTimer = S._echo, tempTimer
      S._echo = function(m) said[#said + 1] = tostring(m) end
      tempTimer = function(_, f) cb = f; return 1 end
      local ok, err = pcall(function()
        S.escapeOn()
        if hold then ataxiaTemp[hold] = true end
        cb()
      end)
      tempTimer, S._echo = realTimer, realEcho
      if hold then ataxiaTemp[hold] = nil end
      if not ok then error(err, 0) end
      for _, m in ipairs(said) do if m:find("swinging again", 1, true) then return true end end
      return false
    end
    expect(expire("swarmHold")).toBeFalse()
    expect(expire("phialHold")).toBeFalse()
    expect(expire("bardComposeHold")).toBeFalse()
    expect(expire(nil)).toBeTrue()              -- and with nothing holding, it says so
  end)
end)

-- The two triggers, read and run as files: a guard inside a trigger is a guard the suite cannot
-- see unless the suite reads the trigger (the v4.7.260 lesson).
describe("v4.7.321 triggers", function()
  it("091 feeds all three lines to onFlightTruth as tail substrings", function()
    local f = io.open("src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/091_Flight_Truth.lua")
    expect(f ~= nil).toBeTrue()
    local src = f:read("*a"); f:close()
    for _, want in ipairs({ "flies up to your level from below.",
                            "swoops down from the skies to land beside you.",
                            "You are not flying, my friend." }) do
      expect(src:find("- pattern: " .. want .. "\n  type: 0", 1, true) ~= nil).toBeTrue()
    end
    expect(src:find("S.onFlightTruth(line)", 1, true) ~= nil).toBeTrue()
  end)

  it("344 says the arms are BOUND when they are, not broken", function()
    local function fire(affs)
      local said, realEcho, realAffs = {}, ataxiaEcho, ataxia.afflictions
      ataxiaEcho = function(m) said[#said + 1] = m end
      ataxia.afflictions = affs
      local ok, err = pcall(dofile, "src_new/triggers/levi_ataxia/for_levi/leviticus/344_Broken_Arms.lua")
      ataxiaEcho, ataxia.afflictions = realEcho, realAffs
      if not ok then error(err, 0) end
      return said[1] or ""
    end
    ataxiaBasher.enabled = true
    for _, k in ipairs({ "webbed", "entangled", "bound" }) do
      local m = fire({ [k] = true })
      expect(m:find("Arms bound", 1, true) ~= nil).toBeTrue()
      expect(m:find("broken", 1, true)).toBe(nil)
    end
    expect(fire({}):find("Both arms broken", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("dragged out of the sky -- flight is a trap on this ripple", function()
  it("latches grounded so the ladder stops trying to fly", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    expect(S._canFly()).toBeTrue()
    S.onDraggedDown()
    expect(S._canFly()).toBeFalse()
    expect(S._canHover()).toBeFalse()
  end)

  it("aborts an in-progress hover instead of re-sending fly forever", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    S.state = "recovering"
    S.flying = true
    S.flightConfirmed = true
    S.onDraggedDown()
    expect(S.flying).toBe(nil)
    expect(S.flightConfirmed).toBe(nil)
    -- The ladder is re-run and, with flight now unavailable, takes the GROUNDED
    -- retreat -- which is the whole point. It must not be left sitting in
    -- "recovering", where it would re-send fly every tick while attack-gated.
    expect(S.state).toBe("pulling")
  end)

  -- The hover armed escape mode as well as the recovery hold. With a route, the re-run escape
  -- re-arms it anyway; WITHOUT one, only the explicit release stops it holding attacks for up to
  -- ESCAPE_MODE_MAX while we stand there being hit (v4.7.321 review).
  it("releases the hover's escape mode when there is nowhere to retreat to", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    ataxia.vitals = { hpp = 30 }
    S.onTick()                                  -- a real hover: escape mode AND the recovery hold
    expect(S.state).toBe("recovering")
    expect(ataxiaTemp.escapeMode).toBeTrue()
    M.explore.fromRoom = nil                    -- no validated route back
    S.onDraggedDown()
    expect(ataxiaTemp.escapeMode).toBe(nil)
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(S.state).toBe("idle")
  end)

  it("is per-RIPPLE -- the next ripple is a different room set", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    S.onDraggedDown()
    expect(S.grounded).toBeTrue()
    S.onRipple()
    expect(S.grounded).toBe(nil)
    expect(S._canFly()).toBeTrue()
  end)

  it("is inert outside the tower", function()
    fixture(3); ataxiaBasher.inMnemosyne = true
    ataxiaBasher.inMnemosyne = false
    S.onDraggedDown()
    expect(S.grounded).toBe(nil)
    ataxiaBasher.inMnemosyne = true
  end)
end)

-- ---------------------------------------------------------------------------
-- The boon-screen pause: finish escaping, never start hunting (v4.7.263)
-- ---------------------------------------------------------------------------
describe("a suspended sweep still defends itself", function()
  -- The headline anti-over-gating assertion. S._enabled() gates onVitals, disengage AND onTick
  -- together, so folding the pause into it would kill the escape ladder outright.
  it("still runs the low-HP escape ladder while paused", function()
    fixture(1)
    M.explore.pausedAtBoon = true
    S._cfg().escape = true
    gmcp.Char = { Vitals = { hp = "2000", maxhp = "10000" } }
    ataxia.vitals.hpp = 20
    S.onVitals()
    expect(S.state ~= "idle").toBeTrue()
    M.explore.pausedAtBoon = false
  end)

  it("still lets a forced disengage through while paused", function()
    fixture(1)
    M.explore.pausedAtBoon = true
    S._lastDisengageAt = nil
    expect(S.disengage("phial burst")).toBeTrue()
    M.explore.pausedAtBoon = false
  end)

  -- ...but it must not START anything. A pull commits to a funnel cycle that walks the grid and
  -- spends per-room budgets on a ripple that is already over.
  it("does not assess or pull while paused, and stamps nothing", function()
    fixture(3)
    M.explore.pausedAtBoon = true
    ataxia.vitals.hpp = 100
    S.state = "idle"
    expect(S.onTick()).toBeTrue() -- consumed: the sweep must not navigate either
    expect(S.pulls[200]).toBe(nil)
    expect(ataxiaTemp.swarmPullDir).toBe(nil)
    M.explore.pausedAtBoon = false
  end)

  it("assesses normally once the pause lifts", function()
    fixture(3)
    M.explore.pausedAtBoon = false
    ataxia.vitals.hpp = 100
    S.state = "idle"
    S.onTick()
    expect(ataxiaTemp.swarmPullDir ~= nil or S.state ~= "idle").toBeTrue()
  end)
end)

-- ---------------------------------------------------------------------------
-- _backDir under dead reckoning, and the lava-safe reset (v4.7.264)
-- ---------------------------------------------------------------------------
describe("the back route survives dementia", function()
  -- Under dead reckoning `fromRoom` is a synthetic string key while every exit destination is
  -- stored as the integer 0, so the destination comparison could NEVER be true -- the pull, the
  -- funnel, the indoor escape and the preferred panic direction were all dead for the whole of a
  -- demented ripple, and dementia is common and incurable in the tower.
  it("proves adjacency from the WALKED edge, not the exit destination", function()
    fixture(1)
    MAP.current = "dr:1,0"
    MAP.rooms = {
      ["dr:0,0"] = { visited = true, exits = { north = 0 }, edges = { north = "dr:1,0" } },
      ["dr:1,0"] = { visited = true, exits = { south = 0 }, edges = { south = "dr:0,0" } },
    }
    M.explore.fromRoom, M.explore.fromDir = "dr:0,0", "north"
    local short, long = S._backDir()
    expect(short).toBe("s")
    expect(long).toBe("south")
  end)

  it("still refuses when nothing proves adjacency", function()
    fixture(1)
    MAP.current = "dr:1,0"
    MAP.rooms = {
      ["dr:1,0"] = { visited = true, exits = { south = 0 }, edges = {} }, -- never walked
    }
    M.explore.fromRoom, M.explore.fromDir = "dr:9,9", "north"
    expect(S._backDir()).toBe(nil)
  end)
end)

describe("a reset in lava does not flush the escape", function()
  it("skips cq all and keeps the hold while burning", function()
    fixture(1)
    S.state = "pulling"
    ataxiaTemp.escapeMode = true
    local realLava, realSend = M.roomLava, send
    local cmds = {}
    M.roomLava = function() return true end
    send = function(c) table.insert(cmds, moveNorm(c)) end
    S.reset("boon screen")
    send, M.roomLava = realSend, realLava
    local flushed = false
    for _, c in ipairs(cmds) do if c == "cq all" then flushed = true end end
    expect(flushed).toBeFalse()
    expect(ataxiaTemp.escapeMode).toBeTrue() -- lava owns the hold until we are out
  end)

  it("still flushes normally when not in lava", function()
    fixture(1)
    local realLava, realSend = M.roomLava, send
    local cmds = {}
    M.roomLava = function() return false end
    send = function(c) table.insert(cmds, moveNorm(c)) end
    S.state = "pulling"
    S.reset("boon screen")
    send, M.roomLava = realSend, realLava
    local flushed = false
    for _, c in ipairs(cmds) do if c == "cq all" then flushed = true end end

    expect(flushed).toBeTrue()
  end)
end)

-- ===========================================================================
-- v4.7.314: the escape banner that was never true
--
-- The death: "ESCAPE MODE -- attacks held until we are out" printed SIX times in 1.7s while
-- two full attack rounds fired through it, and the move landed 1.7s late with no balance
-- behind it. _beginEscape armed and ANNOUNCED the hold before asking whether it could leave,
-- then released it silently on the no-route branch -- and every release was a window the
-- prompt dispatcher put a round through.
-- ===========================================================================
describe("v4.7.314 -- escape mode arms only when it can actually leave", function()
  -- Strip the validated back edge AND the last-resort scanner's exits, so there is genuinely
  -- no way out. Indoors, so the hover branch cannot answer instead.
  local function noRouteRoom()
    fixture(1)
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    M.explore.fromRoom = nil       -- no validated back edge
    MAP.rooms[200].exits = {}      -- and no exit for _panicDir to fall back on
    S._lastDisengageAt = nil
  end

  local function capture(fn)
    local said = {}
    local realEcho = S._echo
    S._echo = function(m) said[#said + 1] = tostring(m) end
    local ok, err = pcall(fn)
    S._echo = realEcho
    if not ok then error(err) end
    return said
  end

  it("does not arm OR announce when there is no route and we are not dying fast", function()
    noRouteRoom()
    ataxiaBasher_isDamageRateExtreme = function() return false end
    ataxia.vitals.hp = 9000 -- well above the panicHp floor

    local said = capture(function() expect(S._beginEscape("test")).toBeFalse() end)

    -- The basher must be left free to fight in place -- that part was always correct.
    expect(ataxiaTemp.escapeMode).toBe(nil)
    -- The part that was not: it printed the banner anyway.
    local sawBanner = false
    for _, m in ipairs(said) do
      if m:find("ESCAPE MODE", 1, true) then sawBanner = true end
    end
    expect(sawBanner).toBeFalse()
  end)

  it("repeated failures stay silent -- six banners in 1.7s was the symptom", function()
    noRouteRoom()
    ataxiaBasher_isDamageRateExtreme = function() return false end
    ataxia.vitals.hp = 9000

    local said = capture(function()
      for _ = 1, 6 do expect(S._beginEscape("test")).toBeFalse() end
    end)

    local banners = 0
    for _, m in ipairs(said) do
      if m:find("ESCAPE MODE", 1, true) then banners = banners + 1 end
    end
    expect(banners).toBe(0)
    expect(ataxiaTemp.escapeMode).toBe(nil)
  end)

  -- The lava rule, generalised: when staying is provably lethal, any door beats the floor.
  it("takes an UNVALIDATED exit when the damage watchdog says we are dying", function()
    fixture(1)
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    M.explore.fromRoom = nil            -- no validated back edge ...
    MAP.rooms[200].exits = { east = 0 } -- ... but the room plainly has a door
    ataxiaBasher_isDamageRateExtreme = function() return true end

    local realSend = send
    local cmds = {}
    send = function(c) table.insert(cmds, moveNorm(c)) end
    local said = capture(function() expect(S._beginEscape("test")).toBeTrue() end)
    send = realSend

    expect(ataxiaTemp.escapeMode).toBeTrue()
    expect(S.mode).toBe("escape") -- NOT "pull": there is no verified way back in
    local movedEast, saidDowngrade = false, false
    for _, c in ipairs(cmds) do
      if c:find("stand", 1, true) and c:sub(-3) == " e>" then movedEast = true end
    end
    for _, m in ipairs(said) do
      if m:find("NO VALIDATED ROUTE", 1, true) then saidDowngrade = true end
    end
    expect(movedEast).toBeTrue()
    -- A deliberate rule-break must not look like an ordinary retreat in the log.
    expect(saidDowngrade).toBeTrue()
  end)

  it("does NOT take an unvalidated exit at merely-low HP", function()
    fixture(1)
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    M.explore.fromRoom = nil
    MAP.rooms[200].exits = { east = 0 }
    ataxiaBasher_isDamageRateExtreme = function() return false end
    ataxia.vitals.hp = 9000 -- low enough for the ladder, nowhere near the crash floor

    expect(S._beginEscape("test")).toBeFalse()
    expect(ataxiaTemp.escapeMode).toBe(nil)
  end)

  -- S.disengage used to reset (cq all, tactic torn down) and THEN discover it could not leave.
  it("a doomed disengage does not tear down the tactic first", function()
    noRouteRoom()
    ataxiaBasher_isDamageRateExtreme = function() return false end
    ataxia.vitals.hp = 9000
    S.state = "funnel"
    local realSend = send
    local cmds = {}
    send = function(c) table.insert(cmds, moveNorm(c)) end

    expect(S.disengage("no route")).toBeFalse()
    send = realSend

    expect(S.state).toBe("funnel")   -- not reset out from under us
    expect(#cmds).toBe(0)            -- and no `cq all`
    expect(S._lastDisengageAt).toBe(nil) -- failure still must not burn the 10s cooldown
  end)

  -- The balance thief: the move rides the FREE queue, a committed attack rides the STANDARD
  -- queue, and the attack takes balance first.
  it("_tacticalGo flushes the committed attack before queueing the move", function()
    fixture(1)
    -- Stub `send` locally, as the lava tests above do: the file-level `sent` table is not
    -- reliable this late in the run (another test leaves the global `send` replaced).
    local realSend = send
    local cmds = {}
    send = function(c) table.insert(cmds, moveNorm(c)) end
    S._tacticalGo("s", "test")
    send = realSend
    expect(cmds[1]).toBe("cq all")
    expect(cmds[2]:find("stand", 1, true) ~= nil).toBeTrue()
  end)

  -- onVitals was throttled by EMERGENCY_COOLDOWN; onTick's low-HP branch calls the same
  -- machinery for the same reason and had no bound at all, so it ran every tick -- and each
  -- pass reset the tactic (`cq all`) before re-entering the escape.
  it("onTick's low-HP branch is throttled like onVitals, and shares its stamp", function()
    fixture(1)
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    ataxia.vitals = { hpp = 20, hp = 9000 } -- under escapeAt, above the crash floor
    ataxiaBasher_isDamageRateExtreme = function() return false end

    local realSend = send
    local cmds = {}
    send = function(c) table.insert(cmds, moveNorm(c)) end
    for _ = 1, 6 do S.onTick() end -- six ticks inside one cooldown window
    send = realSend

    -- One escape, not six. The move is `cq all` + the jump.
    local moves = 0
    for _, c in ipairs(cmds) do
      if c:find("stand", 1, true) and c:find("leap", 1, true) then moves = moves + 1 end
    end
    expect(moves).toBe(1)
    -- And it shares onVitals' stamp, so the two clocks cannot drift apart.
    expect(S._lastEmergencyAt ~= nil).toBeTrue()
  end)

  it("but NOT while standing in lava -- that queued escape is keeping us alive", function()
    fixture(1)
    local realSend, realLava = send, M.roomLava
    local cmds = {}
    send = function(c) table.insert(cmds, moveNorm(c)) end
    M.roomLava = function() return true end
    S._tacticalGo("s", "test")
    send, M.roomLava = realSend, realLava
    local flushed = false
    for _, c in ipairs(cmds) do if c == "cq all" then flushed = true end end
    expect(flushed).toBeFalse()
    expect(#cmds).toBe(1) -- the move still goes out
  end)
end)

-- =====================================================================================
-- v4.7.370, from a death: a Runewarden on an icy ripple, 30 seconds, every retreat followed by the
-- whole swarm within a second, fifteen of the thirty seconds spent attack-held, and the one stretch
-- spent fighting killing three of them. The user's calls: stop fleeing a swarm that follows; go
-- back into a room we fled only "cured and roughly 85 percent"; "With ice, try tumbling instead";
-- say why we are not leaving, and "retry the command when we are free".
-- An earlier test in this file replaces the global `send` and does not put it back (a known leak),
-- so by here it no longer records into `sent`. Re-install the recorder for this block; the file's
-- tail restores the mock's own `send` as before.
send = function(cmd) table.insert(sent, moveNorm(cmd)) end
local function lowHp(hp) gmcp.Char = { Vitals = { hp = tostring(hp), maxhp = "10000" } } end
local function count(pat)
  local n = 0
  for _, c in ipairs(sent) do if c:find(pat, 1, true) then n = n + 1 end end
  return n
end
local function capture(fn)
  local said, realEcho = {}, S._echo
  S._echo = function(m) said[#said + 1] = tostring(m) end
  local ok, err = pcall(fn)
  S._echo = realEcho
  if not ok then error(err, 0) end
  return table.concat(said, "\n")
end

describe("v4.7.370 -- a swarm that follows every retreat is fought, not fled", function()
  local function retreatAndLand(mobsThere)
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    lowHp(3000)
    S.onVitals()
    expect(S.state).toBe("pulling")          -- the first retreat is fine: no evidence yet
    expect(count("leap s")).toBe(1)
    MAP.current = 100                        -- landed
    mobs = mobsThere
    S._checkPursuit()                        -- the first look after landing stamps the landing
  end

  it("waits for the denizen list to settle before judging", function()
    retreatAndLand(4)
    clock = clock + 1
    S._checkPursuit()
    expect(S._pursued()).toBeFalse()         -- 1s: may still be the old room's list
    clock = clock + 1
    S._checkPursuit()
    expect(S._pursued()).toBeTrue()
  end)

  it("a retreat that lands somewhere quiet is not 'followed'", function()
    retreatAndLand(0)
    clock = clock + 5
    S._checkPursuit()
    expect(S._pursued()).toBeFalse()
    expect(S._retreat).toBeNil()             -- judged and forgotten
  end)

  it("once followed, a low-HP retreat does not start -- we fight here, nothing torn down", function()
    retreatAndLand(4)
    clock = clock + 2
    S._checkPursuit()
    S.state, S._escapeStartedAt = "idle", nil -- the tactic has handed back
    clock = clock + 3
    sent = {}
    local said = capture(function() S.onVitals() end)
    expect(count("leap")).toBe(0)
    expect(count("cq all")).toBe(0)
    expect(S.state).toBe("idle")
    expect(said:find("follows every retreat", 1, true) ~= nil).toBeTrue()
  end)

  it("...and no new pull either", function()
    fixture(4)
    S.pursuedAt = clock
    S.onTick()
    expect(S.state).toBe("idle")
    expect(#armed).toBe(0)
  end)

  it("the sky is not a ground retreat: outdoors, the hover still flies", function()
    fixture(4)
    S.pursuedAt = clock
    lowHp(3000)
    S.onVitals()
    expect(S.state).toBe("recovering")
    expect(S.flying).toBeTrue()
  end)

  it("an empty room ends the pursuit", function()
    fixture(0)
    S.pursuedAt = clock
    S.onTick()
    expect(S._pursued()).toBeFalse()
  end)

  it("a followed PULL counts as well", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    S.onTick()                               -- starts the pull, notes the room
    expect(S._retreat ~= nil).toBeTrue()
    MAP.current = 100
    S._checkPursuit()
    clock = clock + 2
    S._checkPursuit()
    expect(S._pursued()).toBeTrue()
  end)
end)

describe("v4.7.370 -- back into the room we just fled only cured and at 85%", function()
  local function fledFrom100()
    fixture(3)
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt = nil
    S._fled = { room = 100, at = clock }     -- the fixture's back route leads to 100
  end

  it("refuses the U-turn hurt", function()
    fledFrom100()
    ataxia.vitals = { hpp = 68 }
    expect(S.disengage("incoming damage")).toBeFalse()
    expect(count("leap")).toBe(0)
  end)

  it("takes it cured at 85%", function()
    fledFrom100()
    ataxia.vitals = { hpp = 85 }
    expect(S.disengage("incoming damage")).toBeTrue()
    expect(count("leap s")).toBe(1)
  end)

  it("refuses it afflicted, whatever the health", function()
    fledFrom100()
    ataxia.vitals = { hpp = 100 }
    ataxia.afflictions = { asthma = true }
    expect(S.disengage("incoming damage")).toBeFalse()
  end)

  it("forgets the fled room after FLED_MEMORY", function()
    fledFrom100()
    ataxia.vitals = { hpp = 40 }
    clock = clock + S.FLED_MEMORY
    expect(S.disengage("incoming damage")).toBeTrue()
  end)

  it("the funnel's re-entry uses the same bar, and heals to it rather than to 95", function()
    fixture(3)
    ataxiaBasher.inMnemosyne = true
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100
    S.state, S.fwdShort, S.peakFollowers = "funnel", "n", 0
    ataxia.vitals = { hpp = 85 }
    expect(S._reenterReady()).toBeTrue()
    ataxia.vitals = { hpp = 84 }
    mobs = 0                                 -- nothing followed us out
    S._beginReenter()
    expect(S.state).toBe("recovering")
    expect(S.recoverTarget).toBe(85)
    ataxia.vitals = { hpp = 86 }
    S.onTick()                               -- clean at 86: one DIAGNOSE to confirm
    S.onTick()
    expect(S.state).toBe("idle")
    expect(S.recoverTarget).toBeNil()
  end)
end)

describe("v4.7.370 -- ice: tactical moves out of an icy room tumble", function()
  local realMounted
  local function iced()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    S.noteIce(200)
  end

  it("a slip makes the room icy; the verb becomes tumble -- mounted too", function()
    iced()
    expect(S.moveVerb("s")).toBe("tumble")
    realMounted = ataxiaBasher_isMounted
    ataxiaBasher_isMounted = function() return true end
    local v = S.moveVerb("s")
    ataxiaBasher_isMounted = realMounted
    expect(v).toBe("tumble")
    MAP.current = 100
    expect(S.moveVerb("n")).toBe("leap")     -- other rooms are not icy
  end)

  it("never tumbles into our own icewall", function()
    iced()
    S.wallRaised[200] = "south"
    expect(S.moveVerb("s")).toBe("leap")
  end)

  it("the escape tumbles, arms a tumble-length timeout, and records no jump", function()
    iced()
    local timeouts, realArm = {}, M._tacticalArm
    M._tacticalArm = function(dir, to) table.insert(armed, dir); timeouts[#timeouts + 1] = to end
    local realJump, jumps = ataxiaBasher_jumpSent, 0
    ataxiaBasher_jumpSent = function() jumps = jumps + 1 end
    lowHp(3000)
    local ok, err = pcall(S.onVitals)
    M._tacticalArm, ataxiaBasher_jumpSent = realArm, realJump
    if not ok then error(err, 0) end
    expect(count("queue addclear free lvmove <stand/tumble s>")).toBe(1)
    expect(timeouts[1]).toBe(S.TUMBLE_ARM)
    expect(jumps).toBe(0)
  end)

  it("a pull out of an icy room takes the plain pull (no wall to jump) and tumbles the step-out", function()
    iced()
    S.onTick()
    expect(S.mode).toBe("pull")               -- indoors, but the wall would be crossed by a jump
    local cmd = withAlias(S.decorate("attack", ";"))
    expect(cmd:find("tumble s", 1, true) ~= nil).toBeTrue()
    expect(cmd:find("point", 1, true)).toBeNil()
  end)

  it("a new ripple forgets the ice", function()
    iced()
    S.onRipple()
    expect(S.moveVerb("s")).toBe("leap")
  end)
end)

-- v4.7.448 death: one broken leg + prone, the game refused the stand AND the leap. User: tumble.
describe("v4.7.448 -- one leg out: tactical moves tumble", function()
  it("one broken leg makes the verb tumble -- mounted too; both legs or none do not", function()
    fixture(4)
    expect(S.moveVerb("s")).toBe("leap")
    ataxia.afflictions = { brokenrightleg = true }
    expect(S.moveVerb("s")).toBe("tumble")
    local realMounted = ataxiaBasher_isMounted
    ataxiaBasher_isMounted = function() return true end
    local v = S.moveVerb("s")
    ataxiaBasher_isMounted = realMounted
    expect(v).toBe("tumble")
    ataxia.afflictions = { brokenrightleg = 0 }  -- a cured stacking aff sits at 0
    expect(S.moveVerb("s")).toBe("leap")
  end)

  it("the low-HP escape on one leg tumbles with a tumble-length timeout", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    ataxia.afflictions = { damagedleftleg = true }
    local timeouts, realArm = {}, M._tacticalArm
    M._tacticalArm = function(dir, to) table.insert(armed, dir); timeouts[#timeouts + 1] = to end
    lowHp(3000)
    local ok, err = pcall(S.onVitals)
    M._tacticalArm = realArm
    if not ok then error(err, 0) end
    expect(count("queue addclear free lvmove <stand/tumble s>")).toBe(1)
    expect(timeouts[1]).toBe(S.TUMBLE_ARM)
  end)

  it("both legs out tumbles at once (v4.7.513: the tumble needs no legs)", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    ataxia.afflictions = { brokenrightleg = true, brokenleftleg = true }
    lowHp(3000)
    S.onVitals()
    expect(count("queue addclear free lvmove <stand/tumble s>")).toBe(1)
    expect(count("queue addclear free lvmove <stand/leap s>")).toBe(0)
  end)
end)

describe("v4.7.370 -- bound: say so, and leave the moment we are free", function()
  it("does not stamp the emergency clock while bound, so the first free prompt leaves", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    ataxia.afflictions = { entangled = true }
    lowHp(3000)
    local said = capture(function() S.onVitals() end)
    expect(count("leap")).toBe(0)
    expect(S._lastEmergencyAt).toBeNil()
    expect(said:find("leaving the moment we are free", 1, true) ~= nil).toBeTrue()
    ataxia.afflictions = {}
    S.onVitals()                             -- same second: no 2s wait
    expect(count("leap s")).toBe(1)
  end)

  it("DYING FAST says 'leaving' only when it leaves, and why not otherwise", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    local realX, realT = ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive
    ataxiaBasher_isDamageRateExtreme = function() return true end
    ataxiaBasher_secondsToLive = function() return 3.9 end
    lowHp(8000)
    S.pursuedAt = clock
    local blocked = capture(function() S.onVitals() end)
    clock = clock + 3
    S.pursuedAt = nil
    local left = capture(function() S.onVitals() end)
    ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive = realX, realT
    expect(blocked:find("NOT leaving", 1, true) ~= nil).toBeTrue()
    expect(blocked:find("; leaving.", 1, true)).toBeNil()
    expect(left:find("; leaving.", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("v4.7.370 -- 'leaving' is never printed over an escape that did not start", function()
  it("a room with no way out says so instead", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    MAP.rooms[200].exits = {}                -- nowhere to go at all
    M.explore.fromRoom = nil
    local realX, realT = ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive
    ataxiaBasher_isDamageRateExtreme = function() return true end
    ataxiaBasher_secondsToLive = function() return 2.6 end
    lowHp(4300)
    local said = capture(function() S.onVitals() end)
    ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive = realX, realT
    expect(said:find("; leaving.", 1, true)).toBeNil()
    expect(said:find("NOT leaving: no route out", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("v4.7.370 -- a move refused while entangled is re-sent when we are free", function()
  local function escaping()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    lowHp(3000)
    S.onVitals()
    expect(S.state).toBe("pulling")
    ataxia.afflictions = { entangled = true }
    disarmed = 0
  end

  it("parks the move, drops the timeout, and re-sends on the first free prompt", function()
    escaping()
    S.onMoveRefusedBound()
    S.onMoveRefusedBound()                   -- the second refusal of the same chain
    expect(disarmed).toBe(1)
    S.onVitals()
    expect(count("leap s")).toBe(1)          -- still bound: nothing yet
    ataxia.afflictions = {}
    S.onVitals()
    expect(count("leap s")).toBe(2)
    expect(S._pendingFree).toBeNil()
  end)

  it("does nothing if we already got out some other way", function()
    escaping()
    S.onMoveRefusedBound()
    MAP.current = 100
    ataxia.afflictions = {}
    S.onVitals()
    expect(count("leap s")).toBe(1)
  end)

  it("gives up waiting after BOUND_PENDING", function()
    escaping()
    S.onMoveRefusedBound()
    clock = clock + S.BOUND_PENDING + 1
    S.onVitals()
    expect(S._pendingFree).toBeNil()
  end)

  it("ignores the line when no tactical move is waiting", function()
    fixture(4)
    S.onMoveRefusedBound()
    expect(S._pendingFree).toBeNil()
  end)

  it("the trigger matches the line and calls it", function()
    local TL = dofile("src_new/tests/trigger_lib.lua")
    local P = "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/107_Tangled_Refusal.lua"
    expect(TL.anyMatches(TL.patterns(P), "You are too tangled up to do that.")).toBeTrue()
    local real, called = S.onMoveRefusedBound, 0
    S.onMoveRefusedBound = function() called = called + 1 end
    local ok, err = pcall(dofile, P)
    S.onMoveRefusedBound = real
    if not ok then error(err, 0) end
    expect(called).toBe(1)
  end)
end)

-- =====================================================================================
-- v4.7.372, user: "When we have this and die, we should escape the room. and def up."
-- Wrath and Righteousness restores us to full health instead of dying, once an hour.
describe("Wrath and Righteousness: def up and fight on (v4.7.372, changed v4.7.512)", function()
  local realDefup, realDefs, defups
  local realAttack, attacks
  local mock = require("mock_mudlet")
  local function setup(n)
    fixture(n or 4)
    send = function(cmd) table.insert(sent, moveNorm(cmd)) end -- see the v4.7.370 note: a leaked `send`
    gmcp.Room.Info.details = { "indoors" }
    mnemWrathRighteousness = true
    S._rfAt, S._prevHp = nil, nil
    defups = {}
    realDefup, realDefs = systemDefup, ataxia.settings.defences
    systemDefup = function(p) defups[#defups + 1] = p end
    ataxia.settings.defences = { current = "bash" }
    realAttack, attacks = ataxiaBasher_attack, 0
    ataxiaBasher_attack = function() attacks = attacks + 1 end
    ataxiaTemp.rfDeathHold, ataxiaTemp.rfDeathHoldT = nil, nil
  end
  local function teardown()
    systemDefup, ataxia.settings.defences = realDefup, realDefs
    ataxiaBasher_attack = realAttack
    mnemWrathRighteousness = nil
    ataxiaTemp.rfDeathHold, ataxiaTemp.rfDeathHoldT = nil, nil
  end
  local function leaps()
    local n = 0
    for _, c in ipairs(sent) do if c:find("leap", 1, true) then n = n + 1 end end
    return n
  end
  local function run(fn)
    local ok, err = pcall(fn)
    teardown()
    if not ok then error(err, 0) end
  end

  -- v4.7.512, user 2026-11-23: "we need to continue to attack if more than one denizen in there."
  -- Until then the save defed up and LEFT the room (v4.7.372).
  it("a near-death restore defs up and fights on: no retreat, and the basher attacks", function()
    setup()
    run(function()
      S._prevHp = 20
      expect(S._checkRighteousFire(100)).toBeTrue()
      expect(defups[1]).toBe("bash")
      expect(S.state).toBe("idle")
      expect(leaps()).toBe(0)
      expect(attacks).toBe(1)
    end)
  end)

  it("with the room clear after the save it sends no attack", function()
    setup()
    run(function()
      mobs = 0
      expect(S.onRighteousFire("test")).toBeTrue()
      expect(attacks).toBe(0)
      expect(leaps()).toBe(0)
    end)
  end)

  it("the 'before' need not be low -- a lethal hit and the restore can share a prompt", function()
    setup()
    run(function()
      S._prevHp = 50
      expect(S._checkRighteousFire(96)).toBeTrue()
    end)
  end)

  it("not without the boon, not for a smaller jump, not in an empty room", function()
    setup()
    run(function()
      mnemWrathRighteousness = nil
      S._prevHp = 20
      expect(S._checkRighteousFire(100)).toBeFalse()
      mnemWrathRighteousness = true
      S._prevHp = 60
      expect(S._checkRighteousFire(100)).toBeFalse()
      mobs = 0
      S._prevHp = 20
      expect(S._checkRighteousFire(100)).toBeFalse()
    end)
  end)

  it("once an hour", function()
    setup()
    run(function()
      S._prevHp = 20
      expect(S._checkRighteousFire(100)).toBeTrue()
      S.reset("test")
      clock = clock + 3599
      S._prevHp = 20
      expect(S._checkRighteousFire(100)).toBeFalse()
      clock = clock + 1
      S._prevHp = 20
      expect(S._checkRighteousFire(100)).toBeTrue()
    end)
  end)

  it("forgets the pursuit and the disengage cooldown of the fight that killed us", function()
    setup()
    run(function()
      S.pursuedAt = clock
      S._lastDisengageAt = clock
      S._prevHp = 20
      S._checkRighteousFire(100)
      expect(S.pursuedAt).toBeNil()
      expect(S._lastDisengageAt).toBeNil()
      expect(S.state).toBe("idle")
    end)
  end)

  it("runs from the prompt handler", function()
    setup()
    run(function()
      S._prevHp = 20
      gmcp.Char = { Vitals = { hp = "10000", maxhp = "10000" } }
      S.onVitals()
      expect(defups[1]).toBe("bash")
      expect(attacks).toBe(1)
      expect(S.state).toBe("idle")
    end)
  end)

  -- The detector looks for a JUMP in health. Health minus a numbness debt (basher/016) is what
  -- the ladder reads since v4.7.512, and a debt that ends would look like that jump.
  it("the detector reads the game's own health, the ladder reads health minus the numbness debt", function()
    setup()
    run(function()
      local realDebt, realEff, realVitals = ataxia_numbDebt, ataxia_effHpp, ataxia.vitals
      local ok, err = pcall(function()
        ataxia.vitals = { hpp = 100, hp = 10000, maxhp = 10000 }
        expect(S._panicHpHit()).toBeFalse()
        ataxia_numbDebt = function() return 7000, 0 end
        ataxia_effHpp = function() return 30 end
        expect(S._panicHpHit()).toBeTrue()          -- 30% is under panicAt
        S._prevHp = 20
        gmcp.Char = { Vitals = { hp = "10000", maxhp = "10000" } }
        S.onVitals()
        expect(attacks).toBe(1)                     -- the save is seen at the game's 100%
      end)
      ataxia_numbDebt, ataxia_effHpp, ataxia.vitals = realDebt, realEff, realVitals
      if not ok then error(err, 0) end
    end)
  end)

  it("the starburst trigger ends a hold and calls the death handler as a real death", function()
    setup()
    local realOnDeath = ataxiaBasher_onDeath
    run(function()
      local held, args = 0, {}
      local ok, err = pcall(function()
        ataxiaBasher_onDeath = function(v) args[#args + 1] = v end
        S.deathHold("mnemosyne", function() held = held + 1 end)
        dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/406_Own_Starburst.lua")
        expect(held).toBe(1)
        expect(#args).toBe(1)
        expect(args[1]).toBe(true)
      end)
      ataxiaBasher_onDeath = realOnDeath
      if not ok then error(err, 0) end
    end)
  end)

  -- THE DEATH SIGNAL THAT MAY BE THE SAVE (v4.7.512). "You have been slain by" turns the basher
  -- and the sweep off; with the boon ready that line is held and judged by health and room.
  it("a slain line with the boon ready is held; alive in the same room nothing stops", function()
    setup()
    run(function()
      local ran = 0
      expect(S.deathHold("basher", function() ran = ran + 1 end)).toBeTrue()
      expect(ran).toBe(0)
      -- 60%, not full: we have fought on for the 1.5 s of the hold (review, v4.7.512)
      gmcp.Char = { Vitals = { hp = "6000", maxhp = "10000" } }
      expect(S._resolveDeathHold()).toBeTrue()
      expect(ran).toBe(0)
      expect(S._rfAt).toBe(clock)       -- the hour of the boon starts here
      expect(defups[1]).toBe("bash")
      expect(attacks).toBe(1)
    end)
  end)

  it("the hold is settled by its timer", function()
    setup()
    run(function()
      local ran = 0
      S.deathHold("basher", function() ran = ran + 1 end)
      expect(mock.active_timers[ataxiaTemp.rfDeathHoldT].delay).toBe(1.5)
      gmcp.Char = { Vitals = { hp = "0", maxhp = "10000" } }
      mock.fire_timers()
      expect(ran).toBe(1)
      expect(ataxiaTemp.rfDeathHold).toBeNil()
    end)
  end)

  it("a real death runs each held handler once: no health", function()
    setup()
    run(function()
      local basher, mnem = 0, 0
      S.deathHold("basher", function() basher = basher + 1 end)
      S.deathHold("basher", function() basher = basher + 1 end) -- trigger 407 and the event
      S.deathHold("mnemosyne", function() mnem = mnem + 1 end)
      gmcp.Char = { Vitals = { hp = "0", maxhp = "10000" } }
      expect(S._resolveDeathHold()).toBeFalse()
      expect(basher).toBe(1)
      expect(mnem).toBe(1)
      expect(S._rfAt).toBeNil()
      expect(attacks).toBe(0)
    end)
  end)

  it("a real death: full health, but in another room", function()
    setup()
    run(function()
      local ran = 0
      S.deathHold("basher", function() ran = ran + 1 end)
      gmcp.Char = { Vitals = { hp = "10000", maxhp = "10000" } }
      MAP.current = 100
      expect(S._resolveDeathHold()).toBeFalse()
      expect(ran).toBe(1)
    end)
  end)

  it("no hold without the boon, or inside its hour", function()
    setup()
    run(function()
      mnemWrathRighteousness = nil
      expect(S.deathHold("basher", function() end)).toBeFalse()
      mnemWrathRighteousness = true
      S._rfAt = clock - 100
      expect(S.deathHold("basher", function() end)).toBeFalse()
      expect(ataxiaTemp.rfDeathHold).toBeNil()
    end)
  end)

  -- Review, v4.7.512: this line used to open a second hold, judged 1.5 s later on "95% health";
  -- a hit in those seconds turned the save into a death and everything went off.
  it("the slain line of a save we already saw does nothing: no hold, no handler, ever", function()
    setup()
    run(function()
      S._prevHp = 20
      gmcp.Char = { Vitals = { hp = "10000", maxhp = "10000" } }
      expect(S._checkRighteousFire(100)).toBeTrue() -- the jump in health came first
      clock = clock + 1
      local ran = 0
      gmcp.Char = { Vitals = { hp = "7000", maxhp = "10000" } } -- hit since the save
      expect(S.deathHold("basher", function() ran = ran + 1 end)).toBeTrue()
      expect(ataxiaTemp.rfDeathHold).toBeNil()
      expect(ataxiaTemp.rfDeathHoldT).toBeNil()
      mock.fire_timers()
      expect(ran).toBe(0)
      expect(#defups).toBe(1)
      expect(attacks).toBe(1)
    end)
  end)

  it("a death in the seconds after a save is real: no health, so it is not swallowed", function()
    setup()
    run(function()
      S._prevHp = 20
      expect(S._checkRighteousFire(100)).toBeTrue()
      clock = clock + 1
      gmcp.Char = { Vitals = { hp = "0", maxhp = "10000" } }
      expect(S.deathHold("basher", function() end)).toBeFalse() -- the boon is spent: act now
    end)
  end)

  -- Review, v4.7.512: the hold was kept on S, which is saved to disk. It came back from a save
  -- with no timer and no functions, and then held every death for ever.
  it("the hold is session state, and a hold that lost its timer is replaced, not reused", function()
    setup()
    run(function()
      S.deathHold("basher", function() end)
      expect(S._deathHold).toBeNil()
      local first = ataxiaTemp.rfDeathHold
      expect(type(first)).toBe("table")
      mock.active_timers = {}            -- the timer is lost (a reload)
      ataxiaTemp.rfDeathHoldT = nil
      clock = clock + 4
      local ran = 0
      expect(S.deathHold("basher", function() ran = ran + 1 end)).toBeTrue()
      expect(ataxiaTemp.rfDeathHold ~= first).toBeTrue()
      expect(mock.active_timers[ataxiaTemp.rfDeathHoldT].delay).toBe(1.5)
      gmcp.Char = { Vitals = { hp = "0", maxhp = "10000" } }
      mock.fire_timers()
      expect(ran).toBe(1)                -- a real death still stops the systems
    end)
  end)

  it("the jump in health proves the save: a held handler never runs", function()
    setup()
    run(function()
      local ran = 0
      S.deathHold("basher", function() ran = ran + 1 end)
      S._prevHp = 20
      expect(S._checkRighteousFire(100)).toBeTrue()
      expect(ataxiaTemp.rfDeathHold).toBeNil()
      expect(ataxiaTemp.rfDeathHoldT).toBeNil()
      expect(S._resolveDeathHold()).toBeNil()
      expect(ran).toBe(0)
    end)
  end)

  it("a starburst is a real death: the held handlers run at once", function()
    setup()
    run(function()
      local ran = 0
      S.deathHold("basher", function() ran = ran + 1 end)
      expect(S.deathIsReal("starburst")).toBeTrue()
      expect(ran).toBe(1)
      expect(S.deathIsReal("starburst")).toBeFalse() -- nothing is held now
    end)
  end)

  -- The real ataxiaBasher_onDeath, cut from its file (the file registers event handlers at load).
  it("the basher's death handler waits for the hold, then stops the basher on a real death", function()
    setup()
    local realOnDeath, realSafe, realEnabled = ataxiaBasher_onDeath, ataxiaBasher_getAreaSafeRoom, ataxiaBasher.enabled
    local realMmp, realRaise, realEcho = mmp, raiseEvent, ataxiaEcho
    run(function()
      local ok, err = pcall(function()
        raiseEvent = function() end -- "basher disabled" has listeners in other files' state
        ataxiaEcho = function() end
        local f = io.open("src_new/scripts/levi_ataxia/levi/ataxia/genrunning/001_Bashing_API.lua")
        local src = f:read("*a"); f:close()
        local body = src:match("(function ataxiaBasher_onDeath%(verified%).-\nend)\n")
        expect(body ~= nil).toBeTrue()
        assert((loadstring or load)(body))()
        ataxiaBasher_getAreaSafeRoom = function() return nil end
        mmp = nil
        ataxiaBasher.enabled = true
        ataxiaBasher_onDeath("player death")  -- the event passes its name: not `true`, so held
        expect(ataxiaBasher.enabled).toBeTrue()
        expect(count("cq all")).toBe(0)
        gmcp.Char = { Vitals = { hp = "0", maxhp = "10000" } }
        S._resolveDeathHold()
        expect(ataxiaBasher.enabled).toBeFalse()
        expect(count("cq all")).toBe(1)
        -- and a caller that knows the death is real is never held
        ataxiaBasher.enabled = true
        ataxiaTemp.rfDeathHold = nil
        ataxiaBasher_onDeath(true)
        expect(ataxiaBasher.enabled).toBeFalse()
        expect(ataxiaTemp.rfDeathHold).toBeNil()
      end)
      ataxiaBasher_onDeath, ataxiaBasher_getAreaSafeRoom, ataxiaBasher.enabled = realOnDeath, realSafe, realEnabled
      mmp, raiseEvent, ataxiaEcho = realMmp, realRaise, realEcho
      if not ok then error(err, 0) end
    end)
  end)

  it("the Mnemosyne slain trigger holds the death report and the sweep stop", function()
    setup()
    local realReport, realStop, realInRun, realMatches = M.reportDeath, M.exploreOnDeath, M._inRun, matches
    run(function()
      local reports, stops = 0, 0
      local ok, err = pcall(function()
        M._inRun = function() return true end
        M.reportDeath = function() reports = reports + 1 end
        M.exploreOnDeath = function() stops = stops + 1 end
        matches = { "You have been slain by an ormyrr guard.", "an ormyrr guard" }
        dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/007_Death.lua")
        expect(reports).toBe(0)
        expect(stops).toBe(0)
        gmcp.Char = { Vitals = { hp = "0", maxhp = "10000" } }
        S._resolveDeathHold()
        expect(reports).toBe(1)
        expect(stops).toBe(1)
        -- without the boon the trigger acts at once, as before
        mnemWrathRighteousness = nil
        dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/007_Death.lua")
        expect(reports).toBe(2)
        expect(stops).toBe(2)
      end)
      M.reportDeath, M.exploreOnDeath, M._inRun, matches = realReport, realStop, realInRun, realMatches
      if not ok then error(err, 0) end
    end)
  end)
end)

-- =====================================================================================
-- v4.7.378, from a Monk death: an escape landed in a quiet room and the sweep walked on, blind and
-- chased, into a monstrosity of flesh; the last-resort exit picked doors alphabetically; a pull
-- overwrote an unjudged pursuit record; a leap refused for broken legs left a false "funnel" and
-- 8s of "escape under way"; and the retreat line said "LOW HP (100%)" for a damage-rate escape.
describe("v4.7.378 -- after an escape, and when the legs give out", function()
  send = function(cmd) table.insert(sent, moveNorm(cmd)) end -- the leaked `send` (see v4.7.370)
  local function cnt(pat)
    local n = 0
    for _, c in ipairs(sent) do if c:find(pat, 1, true) then n = n + 1 end end
    return n
  end
  local function said(fn)
    local out, real = {}, S._echo
    S._echo = function(m) out[#out + 1] = tostring(m) end
    local ok, err = pcall(fn)
    S._echo = real
    if not ok then error(err, 0) end
    return table.concat(out, "\n")
  end
  local function dyingFast(fn)
    local rx, rt = ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive
    ataxiaBasher_isDamageRateExtreme = function() return true end
    ataxiaBasher_secondsToLive = function() return 4.4 end
    local ok, err = pcall(fn)
    ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive = rx, rt
    if not ok then error(err, 0) end
  end
  local function escapeOut()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    S.onVitals()
    expect(S.state).toBe("pulling")
  end

  -- 1. an escape heals where it lands
  it("an escape that lands somewhere new heals there instead of handing back to the sweep", function()
    escapeOut()
    MAP.current, mobs = 300, 0
    ataxia.vitals = { hpp = 40 }
    local out = said(function() S.onTick() end)
    expect(S.state).toBe("recovering")
    expect(S.recoverGround).toBeTrue()
    expect(S.recoverTarget).toBe(85)
    expect(out:find("lost mid-pull", 1, true)).toBeNil()
    expect(S.onTick()).toBeTrue()            -- and the tick stays consumed: no sweep step
  end)

  it("...unless we are already fit to go on", function()
    escapeOut()
    MAP.current, mobs = 300, 0
    ataxia.vitals = { hpp = 90 }
    ataxia.afflictions = {}
    S.onTick()
    expect(S.state).toBe("idle")
  end)

  it("a planned pull that ends up in a third room still just resets", function()
    fixture(4)
    S.onTick()                               -- the pull, not an escape
    expect(S.state).toBe("pulling")
    MAP.current, mobs = 300, 0
    ataxia.vitals = { hpp = 40 }
    S.onTick()
    expect(S.state).toBe("idle")
  end)

  -- 2. the last resort ranks its doors
  it("the last resort prefers a cleared room to an unexplored one", function()
    fixture(4)
    M.explore.fromRoom = nil                 -- no validated back route
    MAP.rooms[200].exits = { south = 100, east = 300 }
    MAP.rooms[300] = nil                     -- east: never seen
    expect(S._panicDir()).toBe("s")          -- alphabetically it was "e"
    expect(S._exitRankLabel("s")).toBe("a cleared room")
    expect(S._exitRankLabel("e")).toBe("unexplored")
  end)

  it("a room we just fled ranks below a cleared one, above the unknown", function()
    fixture(4)
    M.explore.fromRoom = nil
    MAP.rooms[200].exits = { south = 100, east = 300, west = 400 }
    MAP.rooms[300] = { visited = true, exits = {} }
    MAP.rooms[400] = nil
    S._fled = { room = 100, at = clock }
    expect(S._panicDir()).toBe("e")          -- 300: cleared
    MAP.rooms[300] = nil
    expect(S._panicDir()).toBe("s")          -- 100 (just fled) still beats unexplored 400
    -- and a cleared room that sorts LATER still beats the room we just fled
    MAP.rooms[200].exits = { east = 100, south = 300 }
    MAP.rooms[300] = { visited = true, exits = {} }
    expect(S._panicDir()).toBe("s")
  end)

  it("pulling out of a room is never 'arriving in the funnel' of that same room", function()
    fixture(4)
    S.state, S.swarmRoom, S.funnelRoom = "pulling", 200, 200
    local out = said(function() S.onTick() end)
    expect(out:find("in the funnel room", 1, true)).toBeNil()
    expect(S.state).toBe("pulling")
  end)

  it("the escape line says which kind of door it took", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    M.explore.fromRoom = nil
    MAP.rooms[200].exits = { south = 100, east = 300 }
    gmcp.Char = { Vitals = { hp = "8000", maxhp = "10000" } }
    local out
    dyingFast(function() out = said(function() S.onVitals() end) end)
    expect(out:find("taking the best exit: a cleared room", 1, true) ~= nil).toBeTrue()
    expect(cnt("leap s")).toBe(1)
  end)

  -- 4 (part): a last resort has no funnel room
  it("a last resort has no funnel room -- a refused leap is never 'arriving in the funnel'", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    M.explore.fromRoom = 200                 -- what an earlier pull's arm leaves behind
    M.explore.fromDir = nil
    MAP.rooms[200].exits = { south = 100 }
    gmcp.Char = { Vitals = { hp = "8000", maxhp = "10000" } }
    dyingFast(function() S.onVitals() end)
    expect(S.state).toBe("pulling")
    expect(S.funnelRoom).toBeNil()
    local out = said(function() S.onTick() end) -- still standing in 200: the leap never went
    expect(out:find("in the funnel room", 1, true)).toBeNil()
    expect(S.state).toBe("pulling")
  end)

  -- 3. keep the pursuit judgement
  it("a pull does not overwrite a retreat that has landed but not been judged", function()
    fixture(4)
    S._retreat = { from = 100, at = clock, landedAt = clock }
    S._noteRetreat(200)
    expect(S._retreat.from).toBe(100)
    -- Not landed yet, so replaced as before. It must leave from the room we stand in: a record
    -- from another room IS a landing (v4.7.483).
    S._retreat = { from = 200, at = clock - 5 }
    S._noteRetreat(200)
    expect(S._retreat.at).toBe(clock)
  end)

  -- 4. both legs broken
  -- v4.7.513: the tumble needs no legs (ABADMIN Tumbling #1393 "Requires legs: 0"; the user).
  -- v4.7.378 waited here for a mend, and the Seasone death (2026-11-23) died in that wait.
  it("both legs broken: tumble out at once, no wait for a mend", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    ataxia.afflictions = { brokenleftleg = true, brokenrightleg = true }
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    local out = said(function() S.onVitals() end)
    expect(cnt("leap")).toBe(0)
    expect(cnt("tumble s")).toBe(1)
    expect(out:find("both legs are broken", 1, true)).toBeNil()
  end)

  it("both legs broken: disengage tumbles, it does not refuse", function()
    escapeOut()
    ataxia.afflictions = { brokenleftleg = true, mangledrightleg = true }
    S._lastDisengageAt = nil
    local ok, why = S.disengage("test")
    expect(why).toBeNil()
    expect(ok).toBeTrue()
    expect(cnt("tumble s")).toBe(1)
  end)

  it("outdoors the hover still flies on broken legs", function()
    fixture(4)
    ataxia.afflictions = { brokenleftleg = true, damagedrightleg = true }
    gmcp.Char = { Vitals = { hp = "3000", maxhp = "10000" } }
    S.onVitals()
    expect(S.state).toBe("recovering")
    expect(S.flying).toBeTrue()
  end)

  it("a leap refused for broken legs is re-sent at once as a tumble (v4.7.513)", function()
    escapeOut()
    ataxia.afflictions = { brokenleftleg = true, brokenrightleg = true }
    S.onMoveRefusedBound("both legs broken")
    S.onVitals()
    expect(cnt("leap s")).toBe(1)   -- the leap that the game refused
    expect(cnt("tumble s")).toBe(1) -- re-sent on the next prompt, both legs still out
  end)

  it("the leg-refusal line does not park a swarm tumble on its way (v4.7.513)", function()
    -- kb/raw/live/mnemosyne-tumble-loop_2026-11-09.txt 12:52:30: the stand's refusal, then the tumble
    local real, why = S.onMoveRefusedBound, nil
    S.onMoveRefusedBound = function(w) why = w end
    ataxia.afflictions = { brokenleftleg = true, damagedrightleg = true }
    ataxiaTemp.swarmTumbleSentAt = clock
    local ok, err = pcall(dofile, "src_new/triggers/levi_ataxia/for_levi/leviticus/345_Broken_Legs_Block.lua")
    S.onMoveRefusedBound = real
    ataxiaTemp.swarmTumbleSentAt = nil
    if not ok then error(err, 0) end
    expect(why).toBeNil()
  end)

  it("disengage names its refusal: the explorer is off (Seasone death, 2026-11-23)", function()
    escapeOut()
    M.explore.on = false
    local ok, why = S.disengage("test")
    M.explore.on = true
    expect(ok).toBeFalse()
    expect(why).toBe("the explorer is off")
  end)

  it("the leg-refusal trigger tells the swarm when both legs are out", function()
    local real, why = S.onMoveRefusedBound, nil
    S.onMoveRefusedBound = function(w) why = w end
    ataxia.afflictions = { brokenleftleg = true, damagedrightleg = true }
    local ok, err = pcall(dofile, "src_new/triggers/levi_ataxia/for_levi/leviticus/345_Broken_Legs_Block.lua")
    S.onMoveRefusedBound = real
    if not ok then error(err, 0) end
    expect(why).toBe("both legs broken")
  end)

  it("with ONE bad leg the line is STAND's refusal, so the move is not parked (v4.7.416)", function()
    -- Mystor's logs: 10 of 10 with a single damaged leg, in the STAND slot, the kick still landed
    local real, why = S.onMoveRefusedBound, nil
    S.onMoveRefusedBound = function(w) why = w end
    ataxia.afflictions = { damagedrightleg = true }
    local ok, err = pcall(dofile, "src_new/triggers/levi_ataxia/for_levi/leviticus/345_Broken_Legs_Block.lua")
    S.onMoveRefusedBound = real
    if not ok then error(err, 0) end
    expect(why).toBeNil()
  end)

  -- 5. the real reason
  it("a damage-rate escape says DYING FAST at the real health, not LOW HP from stale vitals", function()
    fixture(4)
    gmcp.Room.Info.details = { "indoors" }
    ataxia.vitals = { hpp = 100 }            -- the shared table, behind the gmcp payload
    gmcp.Char = { Vitals = { hp = "8000", maxhp = "10000" } }
    local out
    dyingFast(function() out = said(function() S.onVitals() end) end)
    expect(out:find("DYING FAST (80%)<reset> -- retreating to recover", 1, true) ~= nil).toBeTrue()
    expect(out:find("LOW HP (100%)", 1, true)).toBeNil()
  end)
end)

-- ============================================================================
-- SECLUSION (Jester boon, v4.7.385): fling the hermit home at the panic floor.
-- ============================================================================
describe("Seclusion -- the hermit fling at the panic floor", function()
  local out, moves
  local realSend, realMove = send, M._exploreMove
  local function setup(hp)
    fixture(3)
    out, moves = {}, {}
    send = function(c) table.insert(out, moveNorm(c)) end
    M._exploreMove = function(d) table.insert(moves, d) end
    mnemSeclusion, mnemRollHide = true, false
    M._hermitRipple = true
    ataxiaTemp.seclusionRoom = 1
    gmcp.Char = { Vitals = { hp = tostring(hp or 3000), maxhp = "10000" } }
  end
  local function flung()
    for _, c in ipairs(out) do if c:find("fling hermit at ground", 1, true) then return true end end
    return false
  end
  local function teardown()
    send, M._exploreMove = realSend, realMove
    mnemSeclusion, mnemRollHide, M._hermitRipple = false, false, nil
    if S._seclusionT then pcall(killTimer, S._seclusionT); S._seclusionT = nil end
  end
  local function run(fn) local ok, err = pcall(fn); teardown(); if not ok then error(err, 0) end end

  it("flings at the panic floor", function() run(function()
    setup(3000)
    S.onVitals()
    expect(flung()).toBeTrue()
    expect(ataxiaTemp.seclusionUsed).toBeTrue()
    expect(ataxiaTemp.swarmHold).toBeTrue()
  end) end)

  it("does not fling above the panic floor", function() run(function()
    setup(5000)
    S._maybeSeclusion(50)
    expect(flung()).toBeFalse()
  end) end)

  it("needs the hermit activated this ripple", function() run(function()
    setup(3000); M._hermitRipple = nil
    expect(S._maybeSeclusion(30)).toBeFalse()
  end) end)

  it("needs the boon", function() run(function()
    setup(3000); mnemSeclusion = false
    expect(S._maybeSeclusion(30)).toBeFalse()
  end) end)

  it("is once per ripple", function() run(function()
    setup(3000)
    expect(S._maybeSeclusion(30)).toBeTrue()
    ataxiaTemp.seclusionSentAt = nil -- landed or timed out
    expect(S._maybeSeclusion(30)).toBeFalse()
  end) end)

  it("is refused while bound", function() run(function()
    setup(3000); ataxia.afflictions = { webbed = true }
    expect(S._maybeSeclusion(30)).toBeFalse()
    ataxia.afflictions = nil
  end) end)

  it("is refused in the holding room itself", function() run(function()
    setup(3000); MAP.current = 1
    expect(S._maybeSeclusion(30)).toBeFalse()
  end) end)

  it("outranks the Roll Hide tumble", function() run(function()
    setup(3000); mnemRollHide = true
    MAP.rooms[200].exits.east = 60
    S.onVitals()
    expect(flung()).toBeTrue()
    for _, c in ipairs(out) do expect(c:find("tumble", 1, true)).toBeNil() end
  end) end)

  it("the landing walks straight back down", function() run(function()
    setup(3000)
    S.onVitals()
    MAP.current = 1 -- the holding room
    expect(S.onSeclusionRoom()).toBeTrue()
    expect(moves[1]).toBe("down")
    expect(ataxiaTemp.seclusionSentAt).toBeNil()
    expect(ataxiaTemp.swarmHold).toBeNil()
  end) end)

  it("a room event before we moved is not the landing", function() run(function()
    setup(3000)
    S.onVitals()
    expect(S.onSeclusionRoom()).toBeFalse() -- still in room 200
    expect(#moves).toBe(0)
  end) end)

  it("is inert with nothing in flight", function() run(function()
    setup(3000)
    expect(S.onSeclusionRoom()).toBeFalse()
  end) end)
end)

-- v4.7.389 -- live: "NOT going back in at 92% and still afflicted -- healing here first." and then
-- nothing until the explorer's 30s watchdog. User: "We should never be 30 seconds and not doing
-- anything."
describe("v4.7.389 -- a recovery never sits silent", function()
  local function groundRecovery(hp, affs)
    fixture(3); ataxiaBasher.inMnemosyne = true
    mobs = 0
    S.state = "recovering"
    S.recoverGround = true
    S.recoverStarted = clock
    S.recoverTarget = 85
    ataxia.vitals.hpp = hp
    ataxia.afflictions = affs or {}
  end
  local function tick(n)
    local out = ""
    for _ = 1, n do
      clock = clock + 2
      out = out .. capture(function() S.onTick() end) .. "\n"
    end
    return out
  end

  it("_blockingAffs and _afflicted agree, and skip kept defences and leeches", function()
    fixture(3)
    ataxia.afflictions = { blindness = true, manaleech = true, weariness = true, unknown = 2 }
    local list = S._blockingAffs()
    expect(#list).toBe(2)
    expect(list[1]).toBe("unknown(2)")
    expect(list[2]).toBe("weariness")
    expect(S._afflicted()).toBeTrue()
    ataxia.afflictions = { blindness = true }
    expect(S._afflicted()).toBeFalse()
    ataxia.afflictions = {}
  end)

  -- v4.7.495: Sprightly's clumsiness never clears, so it must not hold a recovery.
  it("_blockingAffs skips a boon's permanent affliction and keeps the rest", function()
    fixture(3)
    local saved = ataxia_permanentAff
    ataxia_permanentAff = function(k) if k == "clumsiness" then return "Sprightly" end end
    ataxia.afflictions = { clumsiness = true, weariness = true }
    local list = S._blockingAffs()
    expect(#list).toBe(1)
    expect(list[1]).toBe("weariness")
    ataxia.afflictions = { clumsiness = true }
    expect(S._afflicted()).toBeFalse()
    -- Without the boon, the same clumsiness holds the recovery as before.
    ataxia_permanentAff = function() return nil end
    expect(S._afflicted()).toBeTrue()
    ataxia_permanentAff = saved
    ataxia.afflictions = {}
  end)

  it("HP met and an affliction not clearing -> names it and goes back in", function()
    groundRecovery(92, { weariness = true })
    local said = tick(6) -- record +2 (diagnose), re-diagnose +10, release +12 on the settled answer
    expect(S.state).toBe("idle")
    expect(said:find("afflictions not clearing", 1, true) ~= nil).toBeTrue()
    expect(said:find("weariness", 1, true) ~= nil).toBeTrue()
    expect(ataxiaTemp.swarmHold).toBeNil()
    ataxia.afflictions = {}
  end)

  it("an affliction that clears mid-wait restarts the stall clock", function()
    groundRecovery(92, { weariness = true, clumsiness = true })
    tick(3)                                  -- 6s
    ataxia.afflictions = { weariness = true } -- clumsiness cured: progress
    tick(3)                                  -- 12s total, only 6s since the cure
    expect(S.state).toBe("recovering")
    tick(2)                                  -- now 8s since the cure, diagnose from +10 settled
    expect(S.state).toBe("idle")
    ataxia.afflictions = {}
  end)

  it("HP below the bar keeps healing, and says so", function()
    groundRecovery(60, { weariness = true })
    local said = tick(6)
    expect(S.state).toBe("recovering")
    expect(said:find("healing: 60%/85%, waiting on weariness", 1, true) ~= nil).toBeTrue()
    ataxia.afflictions = {}
  end)

  it("HP rising above the bar is not progress", function()
    groundRecovery(86, { weariness = true })
    for _ = 1, 6 do
      ataxia.vitals.hpp = ataxia.vitals.hpp + 2
      tick(1)
    end
    expect(S.state).toBe("idle")
    ataxia.afflictions = {}
  end)

  it("a ground recovery quicklooks every 5s; a hover does not", function()
    groundRecovery(60, { weariness = true })
    tick(9) -- 18s: the first tick records, quicklooks at +6s and +12s from it
    expect(count("ql") >= 2).toBeTrue()
    groundRecovery(60, { weariness = true })
    S.recoverGround = nil
    S.flying, S.flightConfirmed = true, true
    sent = {}
    tick(6)
    expect(count("ql")).toBe(0)
    S.flying, S.flightConfirmed = nil, nil
    ataxia.afflictions = {}
  end)

  it("no quicklook while a tumble is in flight", function()
    groundRecovery(60, { weariness = true })
    ataxiaTemp.tumbleDir = "e"
    S._recoverWatch(S._cfg())      -- record
    clock = clock + 6
    S._recoverWatch(S._cfg())
    expect(count("ql")).toBe(0)
    expect(count("diagnose")).toBe(0) -- v4.7.390: nothing sent can cancel a tumble
    ataxiaTemp.tumbleDir = nil
    ataxia.afflictions = {}
  end)
end)

-- v4.7.390 -- user: "When we leave a room because of a swarm, etc. We can always use DIAGNOSE".
-- DIAGNOSE costs no balance and the server answers with a full Char.Afflictions.List, which
-- rebuilds ataxia.afflictions from scratch -- the cure for a phantom that holds a recovery.
describe("v4.7.390 -- diagnose whenever we leave", function()
  local function groundRecovery(hp, affs)
    fixture(3); ataxiaBasher.inMnemosyne = true
    mobs = 0
    S.state = "recovering"
    S.recoverGround = true
    S.recoverStarted = clock
    S.recoverTarget = 85
    ataxia.vitals.hpp = hp
    ataxia.afflictions = affs or {}
  end
  local function tick(n)
    for _ = 1, n do
      clock = clock + 2
      capture(function() S.onTick() end)
    end
  end

  it("diagnoses on entering the funnel room", function()
    fixture(3)
    capture(function() S._enterFunnel() end)
    expect(count("diagnose")).toBe(1)
    S.reset("test")
  end)

  it("diagnoses when a ground recovery starts", function()
    fixture(3)
    capture(function() S._recoverHere("escaped") end)
    expect(count("diagnose")).toBe(1)
    S.reset("test")
  end)

  it("diagnoses when the re-entry gate refuses for afflictions", function()
    fixture(3)
    ataxia.vitals.hpp = 92
    ataxia.afflictions = { weariness = true }
    capture(function() S._beginReenter() end)
    expect(S.state).toBe("recovering")
    expect(count("diagnose")).toBe(1)
    ataxia.afflictions = {}
    S.reset("test")
  end)

  it("re-diagnoses every 8s while something still holds us", function()
    groundRecovery(60, { weariness = true })
    tick(9) -- 18s: diagnoses at +2, +10, +18
    expect(count("diagnose")).toBe(3)
    ataxia.afflictions = {}
  end)

  it("a phantom the diagnose clears ends the recovery as healed, not as a stall", function()
    groundRecovery(92, { weariness = true })
    tick(1)                       -- record + diagnose
    ataxia.afflictions = {}       -- the List answer: weariness was never there
    local said = ""
    for _ = 1, 3 do clock = clock + 2; said = said .. capture(function() S.onTick() end) end
    expect(S.state).toBe("idle")
    expect(said:find("fully recovered", 1, true) ~= nil).toBeTrue()
    expect(said:find("not clearing", 1, true) == nil).toBeTrue()
  end)

  it("never stall-releases on a diagnose that has not answered yet", function()
    groundRecovery(92, { weariness = true })
    tick(5) -- +10: the cadence re-diagnoses this very tick
    expect(S.state).toBe("recovering")
    tick(1) -- +12: that answer has had time
    expect(S.state).toBe("idle")
    ataxia.afflictions = {}
  end)
end)

describe("v4.7.431 -- greater elementals one at a time", function()
  local realOwn = ataxiaBasher_isOwnDenizen
  local function room(names)
    ataxia.denizensHere = {}
    for i, n in ipairs(names) do ataxia.denizensHere[1000 + i] = n end
  end
  local function setup(names)
    fixture(#names)
    room(names)
  end
  local function done()
    ataxia.denizensHere = nil
    ataxiaBasher_isOwnDenizen = realOwn
  end

  it("matches any 'greater <kind> elemental', not a lesser one", function()
    fixture(0)
    expect(S._isGreater("a greater earth elemental")).toBeTrue()
    expect(S._isGreater("A greater fire elemental")).toBeTrue()
    expect(S._isGreater("a lesser earth elemental")).toBeFalse()
    expect(S._isGreater("an unbound frost elemental")).toBeFalse()
    done()
  end)

  it("two greaters below the threshold start the isolation pull", function()
    local ok, e = pcall(function()
      setup({ "a greater earth elemental", "a greater earth elemental" })
      expect(S.threshold()).toBe(3)
      expect(S.onTick()).toBeTrue()
      expect(S.state).toBe("pulling")
      expect(ataxiaTemp.swarmPullDir).toBe("s")
    end)
    done()
    if not ok then error(e, 0) end
  end)

  it("one greater and one lesser are fought in place", function()
    local ok, e = pcall(function()
      setup({ "a greater earth elemental", "a lesser earth elemental" })
      S.onTick()
      expect(S.state).toBe("idle")
      expect(ataxiaTemp.swarmPullDir).toBeNil()
    end)
    done()
    if not ok then error(e, 0) end
  end)

  it("our own denizen is not counted as a greater", function()
    local ok, e = pcall(function()
      setup({ "a greater earth elemental", "a greater earth elemental" })
      ataxiaBasher_isOwnDenizen = function(n) return n == "a greater earth elemental" end
      expect(S._greaterCount()).toBe(0)
      S.onTick()
      expect(S.state).toBe("idle")
    end)
    done()
    if not ok then error(e, 0) end
  end)

  it("`greater off` turns the rule off; an added name joins it", function()
    local ok, e = pcall(function()
      setup({ "a greater earth elemental", "a greater fire elemental" })
      cfg.swarm.greater = false
      S.onTick()
      expect(S.state).toBe("idle")
      cfg.swarm.greater = nil
      room({ "a colossal magma elemental", "a colossal magma elemental" })
      expect(S._greaterCount()).toBe(0)
      cfg.swarm.greaterExtra = { "colossal magma" }
      expect(S._greaterCount()).toBe(2)
    end)
    done()
    if not ok then error(e, 0) end
  end)

  it("both greaters follow: pursued, so no second pull -- we fight both there", function()
    local ok, e = pcall(function()
      setup({ "a greater earth elemental", "a greater earth elemental" })
      S._retreat, S.pursuedAt = nil, nil
      S._noteRetreat(200)
      MAP.current = 100 -- both followed us into the funnel room
      S._checkPursuit() -- stamps the landing
      clock = clock + 2
      S._checkPursuit() -- judges it, past PURSUIT_SETTLE
      expect(S._pursued()).toBeTrue()
      S.state = "idle"
      S.onTick()
      expect(S.state).toBe("idle")
      expect(ataxiaTemp.swarmPullDir).toBeNil()
    end)
    done()
    if not ok then error(e, 0) end
  end)

  it("one greater fewer refunds the pull budget", function()
    local ok, e = pcall(function()
      setup({ "a greater earth elemental", "a greater earth elemental", "a lesser earth elemental" })
      S.onTick()
      expect(S.pulls[200]).toBe(1)
      expect(S.entrySnap[200].g).toBe(2)
      S.reset("test")
      -- re-entry: a greater died, a new lesser walked in -- the SAME head count, so only the
      -- greater count shows progress
      room({ "a greater earth elemental", "a lesser earth elemental", "a lesser earth elemental" })
      S.onTick()
      expect(S.pulls[200]).toBe(1) -- refunded to 0, then this pull counts 1 (2 without the refund)
    end)
    done()
    if not ok then error(e, 0) end
  end)
end)

-- =====================================================================================
-- v4.7.482, from a death (kb/raw/live/mnemosyne-tumble-loop_2026-11-09.txt): seven retreats in 35
-- seconds between a room of three and a room of one. User: "we should only tumble once. That is
-- it. If there is a mob in that room. We have to kill it."
describe("v4.7.482 -- one retreat, then we fight", function()
  local function dyingFast(fn)
    local rx, rt = ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive
    ataxiaBasher_isDamageRateExtreme = function() return true end
    ataxiaBasher_secondsToLive = function() return 4.4 end
    local ok, err = pcall(fn)
    ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive = rx, rt
    if not ok then error(err, 0) end
  end
  local function hurt(hp)
    lowHp(hp * 100)
    ataxia.vitals = { hpp = hp }
  end
  local function indoors()
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt, S._lastPanicAt = nil, nil
  end
  -- The log's escape: indoors, no validated route, dying fast, and the best door is room 100.
  local function escapeSent()
    fixture(3)
    indoors()
    M.explore.fromRoom = 200
    M.explore.fromDir = nil
    hurt(72)
    dyingFast(function() S.onVitals() end)
    expect(S.state).toBe("pulling")
    expect(count("leap s")).toBe(1)
  end
  local function land(n)
    MAP.current = 100
    mobs = n or 0
    S._checkPursuit()
    sent = {}
  end
  local function pullLanded(n)
    fixture(3)
    indoors()
    mnemRollHide = true
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = n or 0; S.onTick()
    expect(S.state).toBe("funnel")
    expect(S._retreatSpent()).toBeTrue()
  end

  it("replays the death: one retreat, heal, then kill what arrives", function()
    escapeSent()
    expect(S._retreatSpent()).toBeFalse()    -- sent is not landed
    mnemRollHide = true
    land(0)                                  -- 12:52:34, an empty room
    expect(S._retreatSpent()).toBeTrue()
    clock = clock + 3
    hurt(32)
    S.onVitals()                             -- 12:52:35, where the panic went back in
    expect(count("tumble")).toBe(0)
    expect(S.onTick()).toBeTrue()            -- heals where it landed
    expect(S.state).toBe("recovering")
    expect(S.recoverTarget).toBe(85)
    clock = clock + 5
    mobs = 1                                 -- 12:52:39, the detective walks in
    expect(S.onTick()).toBeFalse()           -- the basher has it
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(count("tumble")).toBe(0)
    clock = clock + 3
    hurt(30)
    sent = {}
    local said = capture(function() S.onVitals() end)
    expect(said:find("already left one room", 1, true) ~= nil).toBeTrue()
    expect(S.disengage("incoming damage")).toBeFalse()
    expect(count("tumble") + count("leap") + count("cq all")).toBe(0)
    expect(S.state).toBe("idle")
  end)

  it("a retreat that never left spends nothing", function()
    escapeSent()
    for _ = 1, S.PULL_RETRIES + 1 do S.onMoveFailed() end
    expect(S.state).toBe("idle")
    expect(S._retreat).toBeNil()
    MAP.current = 100                        -- a later walk out of the room is not a landing
    S._checkPursuit()
    expect(S._retreatSpent()).toBeFalse()
  end)

  it("a panic's own landing spends it, and the next panic is refused", function()
    fixture(3)
    indoors()
    mnemRollHide = true
    hurt(30)
    expect(S._maybePanic(30)).toBeTrue()
    expect(count("tumble s")).toBe(1)
    land(1)
    expect(S._retreatSpent()).toBeTrue()
    S.state = "idle"                         -- the recovery handed back
    clock = clock + 60
    S._lastPanicAt = nil
    expect(S._maybePanic(20)).toBeFalse()
    expect(count("tumble")).toBe(0)
  end)

  it("no pull from the landing room, even a crowded one", function()
    escapeSent()
    land(4)
    S.state, S._escaping = "idle", nil
    local said = capture(function() S.onTick() end)
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmPullDir).toBeNil()
    expect(said:find("no pull", 1, true) ~= nil).toBeTrue()
  end)

  it("a pull's landing counts: no panic out of the funnel room", function()
    pullLanded(2)
    MAP.rooms[100].exits.west = 50
    hurt(30)
    S._lastPanicAt = nil
    sent = {}
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("funnel")
    expect(count("tumble")).toBe(0)
  end)

  it("a fit re-entry is a new engagement: the hit-and-run keeps its next pull", function()
    pullLanded(0)
    clock = clock + 3
    S.onTick()
    expect(S.state).toBe("reenter")
    expect(S._retreatSpent()).toBeFalse()
    MAP.current = 200; mobs = 3
    S.onTick()
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmPullDir).toBe("s")
  end)

  it("an unfit re-entry keeps it spent", function()
    pullLanded(0)
    hurt(50)
    clock = clock + 3
    S.onTick()
    expect(S.state).toBe("recovering")
    expect(S._retreatSpent()).toBeTrue()
  end)

  it("an empty room heals an unfit character first, and the heal gives it back", function()
    escapeSent()
    land(0)
    S.state, S._escaping = "idle", nil
    hurt(30)
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(S.recoverTarget).toBe(85)
    expect(S._retreatSpent()).toBeTrue()
    hurt(90)
    S.onTick()                               -- clean at 90: one DIAGNOSE to confirm
    S.onTick()
    expect(S.state).toBe("idle")
    expect(S._retreatSpent()).toBeFalse()
    expect(S._retreatBlock("s")).toBeNil()
  end)

  it("an empty room and a fit character give it back at once", function()
    escapeSent()
    land(0)
    S.state, S._escaping = "idle", nil
    hurt(90)
    expect(S.onTick()).toBeFalse()
    expect(S._retreatSpent()).toBeFalse()
  end)

  it("a recovery that hits the cap gives it back", function()
    fixture(3)
    ataxiaBasher.inMnemosyne = true
    mobs = 0
    S.state, S.recoverGround, S.recoverStarted, S.recoverTarget = "recovering", true, clock, 85
    S.retreatSpentAt = clock
    ataxia.vitals.hpp = 30
    clock = clock + 61
    S.onTick()
    expect(S.state).toBe("idle")
    expect(S._retreatSpent()).toBeFalse()
  end)

  it("a stalled recovery gives it back", function()
    fixture(3)
    ataxiaBasher.inMnemosyne = true
    mobs = 0
    S.state, S.recoverGround, S.recoverStarted, S.recoverTarget = "recovering", true, clock, 85
    S.retreatSpentAt = clock
    ataxia.vitals.hpp = 92
    ataxia.afflictions = { weariness = true }
    for _ = 1, 6 do clock = clock + 2; S.onTick() end
    expect(S.state).toBe("idle")
    expect(S._retreatSpent()).toBeFalse()
    ataxia.afflictions = {}
  end)

  it("a new ripple gives it back", function()
    fixture(3)
    S.retreatSpentAt = clock
    S.onRipple()
    expect(S._retreatSpent()).toBeFalse()
  end)

  it("Righteous Fire gives it back and stays to fight (v4.7.512)", function()
    fixture(3)
    indoors()
    S.retreatSpentAt = clock
    local realAttack = ataxiaBasher_attack
    ataxiaBasher_attack = function() end
    local ok, err = pcall(function()
      S.onRighteousFire("test")
      expect(S._retreatSpent()).toBeFalse()
      expect(count("leap s")).toBe(0)
    end)
    ataxiaBasher_attack = realAttack
    if not ok then error(err, 0) end
  end)

  it("the sky is not a retreat: outdoors, the hover still flies", function()
    fixture(4)
    S.retreatSpentAt = clock
    hurt(30)
    S.onVitals()
    expect(S.state).toBe("recovering")
    expect(S.flying).toBeTrue()
    expect(count("tumble")).toBe(0)
  end)

  it("...on the tick path as well", function()
    fixture(4)
    S.retreatSpentAt = clock
    hurt(30)
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(S.flying).toBeTrue()
  end)

  it("a spent retreat mid-kite becomes the hover, never a tumble", function()
    fixture(3)
    S.onTick(); S.decorate("attack", ";")
    MAP.current = 100; mobs = 0; S.onTick()
    mobs = 3; S.onTick()
    expect(S.flying).toBeTrue()
    MAP.rooms[100].exits.west = 50
    mnemRollHide = true
    hurt(30)
    S._lastPanicAt = nil
    sent = {}
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(S.flying).toBeTrue()
    expect(count("tumble")).toBe(0)
  end)

  -- The re-tumble this replaced hid a gap: the panic waits in the queue for balance, the move lock
  -- only arms on "You begin to tumble", and the denizens in the list are the ones we are leaving.
  local function panicQueued()
    fixture(3)
    indoors()
    mnemRollHide = true
    hurt(30)
    expect(S._maybePanic(30)).toBeTrue()
    sent = {}
  end

  it("a panic tumble still in the queue is not handed back to the basher", function()
    panicQueued()
    clock = clock + 2
    expect(S.onTick()).toBeTrue()
    expect(S.state).toBe("recovering")
    expect(ataxiaTemp.swarmHold).toBeTrue()
    expect(count("tumble")).toBe(0)
  end)

  it("...and is given up on after TUMBLE_ARM, with nothing spent", function()
    panicQueued()
    clock = clock + S.TUMBLE_ARM + 1
    expect(S.onTick()).toBeFalse()
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.swarmHold).toBe(nil)
    expect(ataxiaTemp.escapeMode).toBe(nil)
    expect(S._retreat).toBeNil()
    expect(S._retreatSpent()).toBeFalse()
  end)

  -- v4.7.483, from a second death (kb/raw/live/mnemosyne-tumble-back-in_2026-11-09.txt). User: "We
  -- tumble out, successfully and then tumble back IN????" A landing's GMCP comes BEFORE its text:
  -- gmcp.Room.Info moves the map and lifts escape mode, and the basher's gmcp.Char.Vitals handler
  -- (registered before ours) runs its danger check. So the disengage was the FIRST reader of the
  -- latch after the landing, ahead of the _checkPursuit that armed it.
  -- A PULL, not an escape: an escape also records S._fled, whose U-turn test would refuse the door
  -- by itself and hide the hole. The log's disengage went through, so its door was not refused.
  local function tumbleLanding()
    fixture(3)
    indoors()
    mnemRollHide = true
    S.onTick(); S.decorate("attack", ";")
    expect(S.state).toBe("pulling")
    expect(S._fled).toBeNil()
    S.onTumbleStart("s")                     -- "You begin to tumble": the move lock arms
    clock = clock + 3.5
    MAP.current = 100                        -- gmcp.Room.Info; "You tumble out" is not read yet
    mobs = 3                                 -- the denizen list still names the room we left
    S.escapeCheckRoom()
    hurt(12)
    S._lastDisengageAt, S._lastPanicAt, S._lastEmergencyAt = nil, nil, nil
    sent = {}
  end

  it("replays the U-turn: the basher's disengage runs before our vitals handler", function()
    tumbleLanding()
    dyingFast(function()
      S.disengage("incoming damage")
      S.onVitals()
    end)
    expect(count("tumble") + count("leap") + count("cq all")).toBe(0)
    expect(S._retreatSpent()).toBeTrue()
    expect(S._retreat.from).toBe(200)
  end)

  it("...and then heals in the landing room instead of going back in", function()
    tumbleLanding()
    dyingFast(function()
      S.disengage("incoming damage")
      S.onVitals()
    end)
    S.onTumbleDone()                         -- "You tumble out of the room."
    clock = clock + 0.5
    mobs = 0                                 -- the list catches up: the room is empty
    S.onVitals()
    for _ = 1, 4 do                          -- the funnel window passes; 12% is not fit to go back
      clock = clock + 2
      S.onTick()
    end
    expect(S.state).toBe("recovering")
    expect(count("tumble") + count("leap")).toBe(0)
  end)

  it("a leap's landing is seen by a disengage that asks first (no move lock to hide behind)", function()
    escapeSent()
    clock = clock + 1
    MAP.current = 100
    mobs = 3
    hurt(12)
    S._lastDisengageAt = nil
    sent = {}
    dyingFast(function() expect(S.disengage("incoming damage")).toBeFalse() end)
    expect(count("tumble") + count("leap") + count("cq all")).toBe(0)
    expect(S._retreatSpent()).toBeTrue()
    expect(S._retreat.from).toBe(200)
    expect(S.state).toBe("pulling")          -- the disengage tore nothing down
  end)

  it("a disengage while a tumble is in the air does not cancel the tumble", function()
    escapeSent()
    S.onTumbleStart("s")
    clock = clock + 2
    S._lastDisengageAt = nil
    hurt(12)
    sent = {}
    expect(S.disengage("incoming damage")).toBeTrue()
    expect(count("tumble") + count("leap") + count("cq all")).toBe(0)
    expect(S.moveLocked()).toBeTrue()
    expect(S.state).toBe("pulling")
  end)

  it("a new record cannot overwrite a landing that nobody has read yet", function()
    escapeSent()
    MAP.current = 100
    S._noteRetreat(100)
    expect(S._retreat.from).toBe(200)
    expect(S._retreatSpent()).toBeTrue()
  end)

  it("forgetting an unlanded retreat does not forget a landing that nobody has read yet", function()
    escapeSent()
    MAP.current = 100
    S._forgetUnlandedRetreat()
    expect(S._retreat ~= nil).toBeTrue()
    expect(S.retreatSpentAt ~= nil).toBeTrue()
  end)

  it("a retreat that waited long in the queue still counts when it lands", function()
    escapeSent()
    clock = clock + 14
    S.onTumbleStart("s")                     -- it finally began
    clock = clock + 3
    S._checkPursuit()
    expect(S._retreat ~= nil).toBeTrue()
    MAP.current = 100
    expect(S._retreatSpent()).toBeTrue()
  end)

  it("a pull refused by MAX_PULLS leaves no record", function()
    fixture(4)
    S.pulls[200] = 3
    S.onTick()
    expect(S.noTactics[200]).toBeTrue()
    expect(S._retreat).toBeNil()
  end)
end)

-- v4.7.486 -- PREY: "All denizens are trackers and will chase should you flee." From a death
-- (2026-11-10, run 223): both tash'la followed our leap inside 0.6s, into a room whose blood pool
-- healed them. Under Prey a ground retreat shakes no one, so it does not start.
describe("v4.7.486 -- Prey: a ground retreat cannot shake a tracker", function()
  -- The real registry (017), in a table of its own. `old`: the run has seen it, and this ripple does not have it.
  local REG, real = {}, ataxia.mnemosyne
  ataxia.mnemosyne = REG
  local okR, errR = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/017_Affix_Registry.lua")
  ataxia.mnemosyne = real
  if not okR then error(errR, 0) end
  local savedHistory, savedHas
  local function prey(name, old)
    savedHistory, savedHas = M.history, M.runHasAffix
    local row = { run = 7, name = name or "Prey",
      description = "All denizens are trackers and will chase should you flee." }
    M.history = { run = 7, affixes = { row } }
    M.runHasAffix = function(n) -- fixture() makes a new ataxiaTemp
      ataxiaTemp.mnemAffixes = old and {} or { [row.name] = row.description }
      return REG.runHasAffix(n)
    end
  end
  local function restore() M.history, M.runHasAffix = savedHistory, savedHas; mnemRollHide = false; mnemTerrorSkies = false
    mnemMaklaksPromise = nil end
  local function dyingIndoors()
    fixture(3)
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt, S._lastPanicAt, S._lastEmergencyAt = nil, nil, nil
    lowHp(3000)
  end

  it("does not leave: no leap, no cq all, and says why", function()
    prey()
    local ok, err = pcall(function()
      dyingIndoors()
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(count("leap")).toBe(0)
      expect(count("cq all")).toBe(0)
      expect(S.state).toBe("idle")
      expect(said:find("Prey", 1, true) ~= nil).toBeTrue()
    end)
    restore()
    if not ok then error(err, 0) end
  end)

  it("the same room without Prey still retreats (the control)", function()
    prey("Steel Skin")
    local ok, err = pcall(function()
      dyingIndoors()
      S.onVitals()
      expect(S.state).toBe("pulling")
      expect(count("leap s")).toBe(1)
    end)
    restore()
    if not ok then error(err, 0) end
  end)

  it("matches the affix name whole, and only this ripple's", function()
    prey("Preyed Upon")
    expect(S._preyTracks()).toBeFalse()
    restore()
    prey("Prey", true)
    expect(S._preyTracks()).toBeFalse()
    restore()
    prey("PREY")
    expect(S._preyTracks()).toBeTrue()
    restore()
  end)

  -- v4.7.581, user: "Prey is canceled out by specific boons like roll hide, maklak's promise, etc."
  local function guarded(fn)
    local ok, err = pcall(fn)
    restore()
    if not ok then error(err, 0) end
  end
  local function aliasSent(part)
    for _, c in ipairs(sent) do if c:gsub(";", "/"):find(part, 1, true) then return true end end -- alias or raw
    return false
  end
  it("Maklak's Promise: the escape walls the door and leaps it", function()
    prey()
    guarded(function()
      dyingIndoors()
      S.wallRaised = {}
      mnemMaklaksPromise = true
      S.onVitals()
      expect(S.state).toBe("pulling")
      expect(S.mode).toBe("wall")
      expect(aliasSent("stand/point " .. S._bracers("frost") .. " south/leap s")).toBeTrue()
      -- a lost move is re-sent as the leap over the wall we raised, not a second wall
      sent = {}
      S._tacticalGo("s")
      expect(aliasSent("stand/leap s")).toBeTrue()
      expect(aliasSent("point")).toBeFalse()
      S.wallRaised = {}
    end)
  end)

  it("Maklak's Promise does not hold a boss, and a broken leg cannot leap the wall: both stay, with the reason", function()
    prey()
    guarded(function()
      dyingIndoors()
      S.wallRaised = {}
      mnemMaklaksPromise = true
      ataxia.afflictions.brokenleftleg = true
      expect(S._retreatBlock():find("Maklak's Promise: a broken leg", 1, true) ~= nil).toBeTrue()
      ataxia.afflictions.brokenleftleg = nil
      expect(S._retreatBlock()).toBeNil()
      local was, dz = M.run.boss, ataxia.denizensHere
      M.run.boss, ataxia.denizensHere = "Seasone", { ["1"] = "Seasone" }
      local said = S._retreatBlock()
      M.run.boss, ataxia.denizensHere = was, dz
      expect(said:find("Maklak's Promise: a boss", 1, true) ~= nil).toBeTrue()
    end)
  end)

  it("Maklak's Promise without Prey: the escape is the bare leap, as before", function()
    prey("Steel Skin")
    guarded(function()
      dyingIndoors()
      S.wallRaised = {}
      mnemMaklaksPromise = true
      S.onVitals()
      expect(S.mode).toBe("pull")
      expect(aliasSent("stand/leap s")).toBeTrue()
    end)
  end)

  it("Roll Hide under Prey: the ladder's escape tumbles, because a leap is followed", function()
    prey()
    guarded(function()
      dyingIndoors()
      S.wallRaised = {}
      mnemRollHide = true
      expect(S._beginEscape()).toBeTrue()
      expect(aliasSent("stand/tumble s")).toBeTrue()
    end)
    prey("Steel Skin")
    guarded(function()
      dyingIndoors()
      mnemRollHide = true
      expect(S._beginEscape()).toBeTrue()
      expect(aliasSent("stand/leap s")).toBeTrue()
    end)
  end)

  it("Roll Hide and Terror of the Skies shed trackers, so they still go", function()
    prey()
    mnemRollHide = true
    expect(S._preyTracks()).toBeFalse()
    mnemRollHide, mnemTerrorSkies = false, true
    expect(S._preyTracks()).toBeFalse()
    restore()
  end)

  it("the hover is not a ground retreat: outdoors it still flies", function()
    prey()
    local ok, err = pcall(function()
      fixture(4)
      lowHp(3000)
      S.onVitals()
      expect(S.state).toBe("recovering")
      expect(S.flying).toBeTrue()
    end)
    restore()
    if not ok then error(err, 0) end
  end)
end)

-- 2026-11-20, manifested nightmare death: recklessness hid our health (prompt and GMCP read full).
-- FITNESS cured it ("Prudence rules your psyche once again.", the cure line in
-- kb/afflictions/afflictions.json), the first true reading was 17%, and the swarm printed "NOT
-- leaving: we already left one room -- what is in this one we kill." User: "Once we cure
-- recklessness and see our health is critical we need to leave."
describe("2026-11-20 -- a recklessness cure at critical health lifts the one-retreat limit once", function()
  local TL = dofile("src_new/tests/trigger_lib.lua")
  local TRIGGER = "src_new/triggers/levi_ataxia/for_levi/leviticus/804_Recklessness_Cured.lua"
  local CURE_LINE = "Prudence rules your psyche once again."
  local realCritical = ataxiaBasher_lastStandCritical
  local function install()
    -- The basher's definition (escapeAt % or panicHp) is tested in test_basher_noflee; here only
    -- its answer matters.
    ataxiaBasher_lastStandCritical = function(hpp) return (tonumber(hpp) or 100) <= 35 end
  end
  local function hurt(hp)
    lowHp(hp * 100)
    ataxia.vitals = { hpp = hp }
  end
  -- Escaped once out of room 200 into room 100 (which has a second door west), the retreat landed
  -- and is spent; the nightmare is in room 100 with us.
  local function spentInRoom100()
    fixture(1)
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt, S._lastPanicAt = nil, nil
    MAP.rooms[100].exits.west = 50
    MAP.rooms[50] = { visited = true, exits = { east = 100 } }
    MAP.current = 100
    M.explore.fromRoom, M.explore.fromDir = 50, "e"
    S.retreatSpentAt = clock
    S.state = "idle"
  end
  local function cureLine()
    expect(TL.anyMatches(TL.patterns(TRIGGER), CURE_LINE)).toBeTrue()
    dofile(TRIGGER)
  end
  local function run(fn)
    install()
    local ok, err = pcall(fn)
    ataxiaBasher_lastStandCritical = realCritical
    MAP.rooms[50] = nil
    if MAP.rooms[100] then MAP.rooms[100].exits.west = nil end
    if not ok then error(err, 0) end
  end

  it("replays the death: refused before the cure line, leaves after it", function()
    run(function()
      spentInRoom100()
      hurt(17)
      sent = {}
      local said = capture(function() S.onVitals() end)       -- 13:08:43, the GMCP 17% reading
      expect(said:find("already left one room", 1, true) ~= nil).toBeTrue()
      expect(count("leap") + count("tumble")).toBe(0)
      cureLine()                                               -- the cure line of the same packet
      expect(ataxiaTemp.recklessCuredAt).toBe(clock)
      clock = clock + 2.5                                      -- the next emergency evaluation
      said = capture(function() S.onVitals() end)
      expect(said:find("RECKLESSNESS hid our health", 1, true) ~= nil).toBeTrue()
      expect(count("leap w")).toBe(1)
      expect(ataxiaTemp.recklessCuredAt).toBeNil()            -- used once
    end)
  end)

  it("is used once: the next refusal stands", function()
    run(function()
      spentInRoom100()
      hurt(17)
      cureLine()
      expect(S._retreatBlock("w")).toBeNil()
      expect(S._spendExemption("w")).toBeTrue()
      expect(S._retreatBlock("w")).toBe("we already left one room -- what is in this one we kill")
    end)
  end)

  it("needs a fresh cure and critical health", function()
    run(function()
      spentInRoom100()
      hurt(17)
      expect(S._retreatBlock("w")).toBe("we already left one room -- what is in this one we kill")
      cureLine()
      clock = clock + 6
      expect(S._retreatBlock("w")).toBe("we already left one room -- what is in this one we kill")
      cureLine()
      hurt(60)
      expect(S._retreatBlock("w")).toBe("we already left one room -- what is in this one we kill")
    end)
  end)

  it("the Roll Hide panic tumble may go once, too", function()
    run(function()
      spentInRoom100()
      mnemRollHide = true
      hurt(17)
      expect(S._maybePanic(17)).toBeFalse()
      cureLine()
      sent = {}
      expect(S._maybePanic(17)).toBeTrue()
      expect(count("tumble")).toBe(1)
      expect(ataxiaTemp.recklessCuredAt).toBeNil()
      mnemRollHide = false
    end)
  end)

  it("a swarm that follows still keeps us here", function()
    run(function()
      spentInRoom100()
      hurt(17)
      cureLine()
      S.pursuedAt = clock
      expect(S._retreatBlock("w")).toBe("the swarm follows every retreat -- fighting here")
      S.pursuedAt = nil
    end)
  end)

  -- The explorer tick's own ladder gate (noLadder) reads the same exemption, so the tick leaves
  -- by the ground escape -- not by a pull, which a spent retreat still forbids.
  it("the explorer tick leaves too, by the escape and not a pull", function()
    run(function()
      spentInRoom100()
      mobs = 4
      hurt(17)
      cureLine()
      sent = {}
      local said = capture(function() S.onTick() end)
      expect(said:find("RECKLESSNESS hid our health", 1, true) ~= nil).toBeTrue()
      expect(count("leap w")).toBe(1)
      expect(ataxiaTemp.swarmPullDir).toBeNil()
    end)
  end)
end)

-- v4.7.514, the oryx death (2026-11-24). An ochre-necked oryx and a diamond-back rattlesnake; the
-- one retreat was spent and the only door led back into the room we fled. The oryx's charge was one
-- attack of 1020 + 2502 = 3522 at 10:09:06 and 1328 + 2879 = 4207 at 10:09:22, which killed us from
-- 4207. Between them: "LOW HP -- 24% -- NOT leaving: we already left one room -- what is in this one
-- we kill." and "Both arms broken -- weapon attack refused". The hit record and the weapon refusal
-- live in basher/001 and are tested there with their real triggers (test_basher_noflee); here only
-- their answers matter, so both are stand-ins that are restored after each case.
describe("v4.7.514 -- a lethal hit or a refused weapon lifts the spent retreat", function()
  local real = {}
  local biggest, refused
  local function install()
    real.big, real.ref, real.safe = ataxiaBasher_biggestHitHere, ataxiaBasher_weaponRefused, ataxiaBasher_safeHp
    real.crit = ataxiaBasher_lastStandCritical
    biggest, refused = nil, false
    ataxiaBasher_biggestHitHere = function()
      if biggest then return biggest, 2 end
      return nil, "no hit recorded"
    end
    ataxiaBasher_weaponRefused = function()
      if refused then return true end
      return false, "no weapon refusal seen"
    end
    ataxiaBasher_safeHp = function() return tonumber(ataxia.vitals and ataxia.vitals.hp) end
    ataxiaBasher_lastStandCritical = function() return false end -- no reckless reveal here
  end
  local function hurt(pct, hp)                               -- max health 16986, as in the log
    gmcp.Char = { Vitals = { hp = tostring(hp), maxhp = "16986" } }
    ataxia.vitals = { hpp = pct, hp = hp, maxhp = 16986 }
  end
  -- Room 200, fled from 100: the only door (s) is the U-turn, and the one retreat is spent.
  local function oryxRoom()
    fixture(2)
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt, S._lastPanicAt = nil, nil
    S._fled = { room = 100, at = clock }
    S.retreatSpentAt = clock
    S.state = "idle"
  end
  -- Room 100 with a second door west to a cleared room 50 (no U-turn), the retreat spent.
  local function spentWithDoor()
    fixture(2)
    ataxiaBasher.inMnemosyne = true
    gmcp.Room.Info.details = { "indoors" }
    S._lastDisengageAt, S._lastPanicAt = nil, nil
    MAP.rooms[100].exits.west = 50
    MAP.rooms[50] = { visited = true, exits = { east = 100 } }
    MAP.current = 100
    M.explore.fromRoom, M.explore.fromDir = 50, "e"
    S.retreatSpentAt = clock
    S.state = "idle"
  end
  local function run(fn)
    install()
    local ok, err = pcall(fn)
    ataxiaBasher_biggestHitHere, ataxiaBasher_weaponRefused = real.big, real.ref
    ataxiaBasher_safeHp, ataxiaBasher_lastStandCritical = real.safe, real.crit
    MAP.rooms[50] = nil
    if MAP.rooms[100] then MAP.rooms[100].exits.west = nil end
    S._fled, S.pursuedAt = nil, nil
    if not ok then error(err, 0) end
  end
  local SPENT = "we already left one room -- what is in this one we kill"

  it("replays the death: health below the oryx's charge leaves, back through the fled door", function()
    run(function()
      oryxRoom()
      biggest = 3522                                         -- the 10:09:06 charge
      hurt(24, 4100)                                         -- 10:09:08.3, above one charge
      expect(S._retreatBlock("s")).toBe(SPENT)
      hurt(15, 2598)                                         -- 10:09:10, below it
      expect(S._spentRefuses()).toBeFalse()
      expect(S._retreatBlock("s")).toBeNil()                 -- the U-turn is lifted too
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(said:find("LETHAL HIT", 1, true) ~= nil).toBeTrue()
      expect(count("leap s")).toBe(1)
    end)
  end)

  it("a hit at exactly our health counts; a swarm that follows and Prey still refuse", function()
    run(function()
      oryxRoom()
      biggest = 4207
      hurt(24, 4207)
      expect(S._retreatBlock("s")).toBeNil()
      S.pursuedAt = clock
      expect(S._retreatBlock("s")).toBe("the swarm follows every retreat -- fighting here")
      S.pursuedAt = nil
      local realAffix = M.runHasAffix
      M.runHasAffix = function(n) return n == "Prey" end
      local okp, errp = pcall(function()
        expect(S._retreatBlock("s")).toBe("Prey -- every denizen tracks a retreat, so we fight here")
      end)
      M.runHasAffix = realAffix
      if not okp then error(errp, 0) end
    end)
  end)

  it("bound: the line says we stay when free, unless the next hit kills us", function()
    run(function()
      oryxRoom()
      ataxia.afflictions = { transfixation = true }
      hurt(24, 4100)
      biggest = 3522
      S._said = nil
      local said = capture(function() S.onVitals() end)
      expect(said:find("free we still stay: " .. SPENT, 1, true) ~= nil).toBeTrue()
      expect(said:find("leaving the moment we are free", 1, true) == nil).toBeTrue()
      hurt(15, 2598)
      S._said = nil
      said = capture(function() S.onVitals() end)
      expect(said:find("leaving the moment we are free", 1, true) ~= nil).toBeTrue()
      ataxia.afflictions = {}                                -- free: we go
      sent = {}
      S._lastEmergencyAt = nil
      S.onVitals()
      expect(count("leap s")).toBe(1)
    end)
  end)

  it("both arms out lifts the spent retreat, says so, and leaves by the other door", function()
    run(function()
      spentWithDoor()
      hurt(30, 3000)
      expect(S._retreatBlock("w")).toBe(SPENT)
      refused = true
      expect(S._retreatBlock("w")).toBeNil()
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(said:find("BOTH ARMS OUT", 1, true) ~= nil).toBeTrue()
      expect(count("leap w")).toBe(1)
    end)
  end)

  it("both arms out does not lift the U-turn; a lethal hit does", function()
    run(function()
      oryxRoom()
      hurt(30, 3000)
      refused = true
      expect(S._retreatBlock("s"):find("the only way out is back", 1, true) ~= nil).toBeTrue()
      biggest = 3522
      expect(S._retreatBlock("s")).toBeNil()
    end)
  end)
end)

-- =====================================================================================
-- v4.7.515 -- the malagma death (2026-11-24, profile v4.7.513). A swarm escape never left the
-- room for 8.7 s. Three `stand;leap ne` sends, no game answer on screen, "the escape already under
-- way has it" while nothing was under way, and a retry only at the explorer's 5 s move timeout.
-- (1) the move is ONE queue entry (alias lvmove), (2) a lost move is re-sent a second after we
-- could move, (3) the refusals the gags delete are said in our words.
describe("v4.7.515 -- an escape move is one queue entry, found lost in a second, refusals shown", function()
  local mock = require("mock_mudlet")
  local TL = dofile("src_new/tests/trigger_lib.lua")
  local T114 = "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/114_Escape_Move_Answer.lua"
  local T800 = "src_new/triggers/levi_ataxia/for_levi/leviticus/800_Gag_Round_Alias.lua"

  -- Run fn with Mudlet's own splitting `send` (the mock splits `;` as Host::send does) and return
  -- what reached the "game", one row per command.
  local function wire(fn)
    local realSend = send
    send = _mockSend
    mock.sent_commands = {}
    local ok, err = pcall(fn)
    send = realSend
    if not ok then error(err, 0) end
    local rows = {}
    for i, c in ipairs(mock.sent_commands) do rows[i] = c end
    return rows
  end
  local function said(fn)
    local out, realEcho = {}, S._echo
    S._echo = function(m) out[#out + 1] = tostring(m) end
    local ok, err = pcall(fn)
    S._echo = realEcho
    if not ok then error(err, 0) end
    return table.concat(out, "\n")
  end
  local function vitals(bal, eq) gmcp.Char = { Vitals = { hp = "3000", maxhp = "12100", bal = bal, eq = eq } } end
  local function moves(rows)
    local n = 0
    for _, c in ipairs(rows) do if c == "queue addclear free lvmove" then n = n + 1 end end
    return n
  end

  -- FIX 1 ------------------------------------------------------------------------------------
  it("the tactical move reaches the game as an alias and ONE queue line, no raw jump", function()
    fixture(3)
    local rows = wire(function() S._tacticalGo("ne", nil) end)
    expect(rows[1]).toBe("cq all")
    expect(rows[2]).toBe("setalias lvmove stand/leap ne")
    expect(rows[3]).toBe("queue addclear free lvmove")
    expect(#rows).toBe(3)
    for _, c in ipairs(rows) do expect(c == "leap ne").toBeFalse() end -- never raw
  end)

  it("in lava the move still goes by alias, with no flush", function()
    fixture(3)
    local realLava = M.roomLava
    M.roomLava = function() return true end
    local ok, err = pcall(function()
      local rows = wire(function() S._tacticalGo("s", nil) end)
      expect(rows[1]).toBe("setalias lvmove stand/leap s")
      expect(rows[2]).toBe("queue addclear free lvmove")
    end)
    M.roomLava = realLava
    if not ok then error(err, 0) end
  end)

  it("the pull's wall + leap ride the attack as ONE entry queued AFTER the attack's addclearfull", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    S.onTick()
    expect(S.mode).toBe("wall")
    local rows = wire(function()
      local cmd = S.decorate("garrote malagma;whip malagma", ";")
      send("queue addclearfull freestand stand;" .. cmd) -- what ataxiaBasher_assembleAttack sends
    end)
    expect(rows[1]).toBe("setalias lvmove stand/point bracers417868 south/leap s")
    expect(rows[2]).toBe("queue addclearfull freestand stand")
    expect(rows[3]).toBe("garrote malagma")
    expect(rows[4]).toBe("whip malagma")
    expect(rows[5]).toBe("queue addclear free lvmove") -- after the wipe, so the wipe cannot take it
    expect(#rows).toBe(5)
  end)

  it("the helper: one entry, a raw fallback with its reason, and the round shim leaves it alone", function()
    local rows = wire(function() expect(ataxia_queueChain("free", "lvmove", { "stand", "tumble w" })).toBeTrue() end)
    expect(table.concat(rows, " | ")).toBe("setalias lvmove stand/tumble w | queue addclear free lvmove")
    local ok, why
    rows = wire(function() ok, why = ataxia_queueChain("free", "lvmove", { "stand", "say a/b" }) end)
    expect(ok).toBeFalse()
    expect(why).toBe("a command holds / % or {")
    expect(rows[1]).toBe("queue addclear free stand") -- the old split, said by its caller
    expect(ataxia_queueChain("free", "lvfree", { "stand", "n" })).toBeFalse() -- not a chain name
    -- A slowed Monk round (ataxia/003) must not put our alias NAME inside lvfree.
    local saved = { ataxia.settings.roundDelivery, ataxia.retardation, retardDropDetectionTimer,
                    gmcp.Char, ataxiaBasher.enabled }
    ataxia.settings.roundDelivery = { monk = "alias" }
    ataxia.retardation, retardDropDetectionTimer = true, 1
    gmcp.Char = { Status = { class = "Monk" } }
    ataxiaBasher.enabled = false
    local out = ataxia_roundDeliver("queue addclear free lvmove")
    ataxia.settings.roundDelivery, ataxia.retardation, retardDropDetectionTimer, gmcp.Char,
      ataxiaBasher.enabled = saved[1], saved[2], saved[3], saved[4], saved[5]
    expect(out).toBe("queue addclear free lvmove")
  end)

  it("trigger 800 gags the game's echo of the lvmove alias", function()
    expect(TL.anyMatches(TL.patterns(T800), 'Alias "lvmove" will now execute: "stand/leap ne"')).toBeTrue()
  end)

  -- FIX 2 ------------------------------------------------------------------------------------
  -- The malagma timeline: the escape goes out off balance, a stun comes and goes, and the move
  -- has not started. The old code found it only at the 5 s move timeout (29.39 in the log).
  it("replays the malagma escape: re-sent ~1 s after we could move, not at the 5 s timeout", function()
    fixture(3)
    vitals("0", "1")                                   -- 24.92: the escape, off balance
    local rows = wire(function() S._tacticalGo("ne", "DYING FAST (72%) -- retreating to recover") end)
    expect(moves(rows)).toBe(1)
    clock = clock + 0.2; vitals("1", "1"); ataxia.afflictions.stun = true -- 25.13: stunned
    expect((S._checkMoveWatch())).toBe("waiting")
    expect(select(2, S._checkMoveWatch())).toBe("stunned")
    clock = clock + 0.6; ataxia.afflictions.stun = nil -- 25.73: no longer stunned
    expect((S._checkMoveWatch())).toBe("pending")
    clock = clock + 0.5
    expect((S._checkMoveWatch())).toBe("pending")      -- able 0.5 s: still its grace
    clock = clock + 0.6                                -- 26.83: able 1.1 s, nothing moved
    local msg
    rows = wire(function() msg = said(function() expect((S._checkMoveWatch())).toBe("resent") end) end)
    expect(moves(rows)).toBe(1)
    expect(rows[2]).toBe("setalias lvmove stand/leap ne")
    expect(msg:find("escape move lost", 1, true) ~= nil).toBeTrue()
    expect(msg:find("re-sending 1/2", 1, true) ~= nil).toBeTrue()
    expect(S._moveWatch.resends).toBe(1)               -- the count carried into the new watch
    gmcp.Char = nil
  end)

  -- The 2026-12-07 death (ripple 26): `tumble nw` queued on a broken right leg at 22.675, the leg
  -- healed at 23.101 off balance, and the tumble still went at 23.985: 4 s more in the room.
  it("replays the 2026-12-07 death: a leg tumble whose leg mended goes out as a leap", function()
    fixture(3)
    vitals("0", "1")                                   -- 22.675: off balance, right leg broken
    ataxia.afflictions.brokenrightleg = true
    local rows = wire(function() S._tacticalGo("nw", "DYING FAST (68%) -- retreating to recover") end)
    expect(rows[2]).toBe("setalias lvmove stand/tumble nw")
    clock = clock + 0.25
    expect((S._checkMoveWatch())).toBe("waiting")      -- the leg is still out: the tumble stays
    clock = clock + 0.2; ataxia.afflictions.brokenrightleg = nil -- 23.101: the leg healed
    local st
    rows = wire(function() st = S._checkMoveWatch() end)
    expect(st).toBe("resent")
    expect(rows[1]).toBe("cq all")
    expect(rows[2]).toBe("setalias lvmove stand/leap nw")
    expect(moves(rows)).toBe(1)
    expect(S._moveWatch.resends).toBe(0)               -- not a lost move: no re-send spent
    clock = clock + 0.25
    expect(moves(wire(function() S._checkMoveWatch() end))).toBe(0) -- once only
    -- An icy room's tumble is not the leg's: it stays when the leg mends.
    fixture(3)
    vitals("0", "1")
    local realIcy = S.icyRooms
    S.icyRooms = { [MAP.current] = true }
    ataxia.afflictions.brokenrightleg = true
    local ok, err = pcall(function()
      S._tacticalGo("nw", nil)
      ataxia.afflictions.brokenrightleg = nil
      clock = clock + 0.25
      expect(moves(wire(function() expect((S._checkMoveWatch())).toBe("waiting") end))).toBe(0)
    end)
    S.icyRooms = realIcy
    if not ok then error(err, 0) end
    gmcp.Char = nil
  end)

  it("arrival ends the watch: nothing is re-sent after we left", function()
    fixture(3)
    vitals("1", "1")
    S._tacticalGo("s", nil)
    MAP.current = 100
    S.escapeCheckRoom()
    expect(S._moveWatch).toBeNil()
    expect(S._moveWatchEnd).toBe("arrived")
    clock = clock + 5
    expect(moves(wire(function() S._checkMoveWatch() end))).toBe(0)
    gmcp.Char = nil
  end)

  it("a started tumble owns the move; reset and 'basher disabled' stop the watch", function()
    fixture(3)
    vitals("1", "1")
    S._tacticalGo("s", nil)
    ataxiaTemp.tumbleDir = "s"
    expect((S._checkMoveWatch())).toBe("moved")
    expect(S._moveWatch).toBeNil()
    ataxiaTemp.tumbleDir = nil
    S._tacticalGo("s", nil)
    S.reset("test")
    expect(S._moveWatch).toBeNil()
    S._tacticalGo("s", nil)
    S.state = "idle"                                   -- the tactic is already over
    local fired = 0
    for _, h in pairs(mock.named_handlers["basher disabled"] or {}) do
      if type(h) == "function" then h("basher disabled"); fired = fired + 1 end
    end
    expect(fired > 0).toBeTrue()
    expect(S._moveWatch).toBeNil()
    gmcp.Char = nil
  end)

  it("bounded: after MOVE_RESENDS the move is LOST and no longer owns the ladder", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    ataxia.vitals = { hpp = 20 }
    expect(S.onTick()).toBeTrue()                      -- the low-HP retreat
    expect(S.state).toBe("pulling")
    expect(S._escapeOwns()).toBeTrue()
    vitals("1", "1")
    local total = 0
    for _ = 1, 5 do
      clock = clock + 0.1; S._checkMoveWatch()         -- able starts
      clock = clock + 1.1
      local st = S._checkMoveWatch()
      if st == "resent" then total = total + 1 end
    end
    expect(total).toBe(S.MOVE_RESENDS)
    expect((S._escapeMoveState())).toBe("lost")
    expect(S._escapeOwns()).toBeFalse()                -- inside ESCAPE_OWN, but it owns nothing
    gmcp.Char = nil
  end)

  it("the 'under way' line says what the move is doing, and a lost move says LOST", function()
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    ataxia.vitals = { hpp = 20 }
    local realRate, realTTL = ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive
    ataxiaBasher_isDamageRateExtreme = function() return true end
    ataxiaBasher_secondsToLive = function() return 3.0 end
    local ok, err = pcall(function()
      expect(S.onTick()).toBeTrue()
      clock = clock + 3
      gmcp.Char = { Vitals = { hp = "6600", maxhp = "12100", bal = "1", eq = "1" } }
      ataxia.afflictions.stun = true
      local msg = said(function() S.onVitals() end)
      expect(msg:find("the escape already under way has it (waiting: stunned)", 1, true) ~= nil).toBeTrue()
      ataxia.afflictions.stun = nil
      S._moveWatch.resends = S.MOVE_RESENDS             -- the re-sends are spent
      S._checkMoveWatch(); clock = clock + 1.1; S._checkMoveWatch()
      S._said = nil
      clock = clock + 2.1
      msg = said(function() S.onVitals() end)
      expect(msg:find("under way has it", 1, true)).toBeNil()
      expect(msg:find("escape move is LOST", 1, true) ~= nil).toBeTrue()
    end)
    ataxiaBasher_isDamageRateExtreme, ataxiaBasher_secondsToLive = realRate, realTTL
    gmcp.Char = nil
    if not ok then error(err, 0) end
  end)

  -- FIX 3 ------------------------------------------------------------------------------------
  it("trigger 114 matches each answer the gags delete, and calls the swarm", function()
    local pats = TL.patterns(T114)
    for _, l in ipairs({ "You must regain balance first.", "You must regain equilibrium first.",
        "You are recovering equilibrium and cannot move yet.",
        "[System]: Running queued free command: LVMOVE", "[System]: Added LVMOVE to your free queue.",
        "leap ne was added to your balance queue." }) do
      expect(TL.anyMatches(pats, l)).toBeTrue()
    end
    expect(TL.anyMatches(pats, "[System]: Running queued free command: LVFREE")).toBeFalse()
    local real, got = S.onMoveLine, nil
    S.onMoveLine = function(t) got = t end
    local realLine = line
    line = "You must regain equilibrium first."
    local ok, err = pcall(dofile, T114)
    S.onMoveLine, line = real, realLine
    if not ok then error(err, 0) end
    expect(got).toBe("You must regain equilibrium first.")
  end)

  it("a refusal of the watched move is said in our words and re-sent 0.3 s after we can move", function()
    fixture(3)
    vitals("1", "0")
    S._tacticalGo("ne", nil)
    mock.active_timers = {}
    expect(S.onMoveLine("You must regain equilibrium first.")).toBeTrue()
    local msg = said(function() mock.fire_timers() end)
    expect(msg:find("escape move refused", 1, true) ~= nil).toBeTrue()
    expect(msg:find("must regain equilibrium", 1, true) ~= nil).toBeTrue()
    vitals("1", "1")
    expect((S._checkMoveWatch())).toBe("pending")
    clock = clock + 0.35
    local rows = wire(function() said(function() expect((S._checkMoveWatch())).toBe("resent") end) end)
    expect(moves(rows)).toBe(1)
    gmcp.Char = nil
  end)

  -- GRAVEHANDS (v4.7.593): the step ran and failed by chance, so it is no lost move.
  it("gravehands: the watched move goes out again at once and no re-send is spent", function()
    fixture(3)
    vitals("0", "1")
    S._tacticalGo("ne", nil)
    S._moveWatch.resends = 1
    for i = 1, 6 do
      local rows
      local msg = said(function() rows = wire(function() expect(S.onGraveGrab()).toBeTrue() end) end)
      expect(moves(rows)).toBe(1)
      expect(msg:find("the hands of the grave held us", 1, true) ~= nil).toBeTrue()
      expect(S._graveGrabs).toBe(i)
      expect(S._moveWatch.resends).toBe(1)
      expect(S._moveWatch.dir).toBe("ne")
    end
    -- The seventh is not ours: M.onGraveGrab hands it back as a failed move.
    expect(#wire(function() expect(S.onGraveGrab()).toBeFalse() end)).toBe(0)
    S.reset("test")
    expect(S._graveGrabs).toBeNil()
    gmcp.Char = nil
  end)

  it("gravehands: an old watch does not take a sweep step, another room's move or a lost one", function()
    fixture(3)
    vitals("0", "1")
    S._tacticalGo("ne", nil)
    local e, realMoving, realTactical = M.explore, M.explore.moving, M.explore.tacticalMove
    e.moving, e.tacticalMove = true, false
    expect(S.onGraveGrab()).toBeFalse()
    e.moving, e.tacticalMove = realMoving, realTactical
    local room = S._moveWatch.room
    S._moveWatch.room = -1
    expect(S.onGraveGrab()).toBeFalse()
    S._moveWatch.room, S._moveWatch.lost = room, "refused"
    expect(S.onGraveGrab()).toBeFalse()
    S.reset("test")
    expect(S.onGraveGrab()).toBeFalse()
    gmcp.Char = nil
  end)

  it("a held piece is waiting, not lost; the run line is said; nothing is claimed with no watch", function()
    fixture(3)
    vitals("1", "1")
    S._tacticalGo("ne", nil)
    expect(S.onMoveLine("You must regain balance first.")).toBeTrue()
    expect(S.onMoveLine("leap ne was added to your balance queue.")).toBeTrue()
    expect(S._moveWatch.held).toBe("balance")
    clock = clock + 0.5
    expect((S._checkMoveWatch())).toBe("pending")       -- held: the full second, not 0.3
    mock.active_timers = {}
    expect(S.onMoveLine("[System]: Running queued free command: LVMOVE")).toBeTrue()
    local msg = said(function() mock.fire_timers() end)
    expect(msg:find("escape move fired from the free queue", 1, true) ~= nil).toBeTrue()
    expect(S.onMoveLine("garrote x was added to your balance queue.")).toBeFalse()
    S.reset("test")
    expect(S.onMoveLine("You must regain balance first.")).toBeFalse()
    gmcp.Char = nil
  end)
end)

-- v4.7.519: a room of shield-safe denizens gets the shield instead of the retreat. The real
-- ataxiaBasher_safeStandBegin is tested in test_shield_safe.lua; here a spy stands in for it, so this
-- file tests only the ladder's side: it asks first, and on "yes" it leaves nothing in motion.
describe("v4.7.519 -- the low-HP ladder asks for a shield-safe stand before it retreats", function()
  local function said(fn)
    local out, realEcho = {}, S._echo
    S._echo = function(m) out[#out + 1] = tostring(m) end
    local ok, err = pcall(fn)
    S._echo = realEcho
    if not ok then error(err, 0) end
    return table.concat(out, " | ")
  end
  local function findLeap()
    for _, c in ipairs(sent) do if c == "queue addclear free lvmove <stand/leap s>" then return true end end
    return false
  end
  local function withSpy(ok, why, fn)
    local real = ataxiaBasher_safeStandBegin
    local calls = {}
    ataxiaBasher_safeStandBegin = function(hp, cause) calls[#calls + 1] = { hp = hp, cause = cause }; return ok, why end
    local good, err = pcall(fn, calls)
    ataxiaBasher_safeStandBegin = real
    gmcp.Room.Info.details = {}
    gmcp.Char = nil
    if not good then error(err, 0) end
  end

  it("a shield-safe room: no retreat, and the line says why", function()
    withSpy(true, "every denizen here is shield-safe (savage boar) -- shielding instead", function(calls)
      fixture(2)
      gmcp.Room.Info.details = { "indoors" }
      gmcp.Char = { Vitals = { hp = "2600", maxhp = "11400" } }
      local msg = said(function() S.onVitals() end)
      expect(#calls).toBe(1)
      expect(calls[1].hp).toBe(22) -- 2600 of 11400, floored
      expect(S.state).toBe("idle")
      expect(findLeap()).toBeFalse()
      expect(msg:find("NOT leaving: every denizen here is shield-safe (savage boar)", 1, true) ~= nil).toBeTrue()
    end)
  end)

  it("any refusal: the retreat runs as before", function()
    withSpy(false, "fearsome lion is not known shield-safe (0 of 2 blocks seen)", function(calls)
      fixture(2)
      gmcp.Room.Info.details = { "indoors" }
      gmcp.Char = { Vitals = { hp = "2600", maxhp = "11400" } }
      S.onVitals()
      expect(#calls).toBe(1)
      expect(S.state).toBe("pulling")
      expect(findLeap()).toBeTrue()
    end)
  end)
end)

-- 2026-12-01, the lock retreat. User: "Please try and leave the room when getting close to hard lock
-- and true lock (before this). Heal up and then go back in." The log: Dyissan archers, the prompt at
-- 91% read `Locks: PRE-LOCK 2/3` (asthma, slickness), the one retreat was spent, and the swarm said
-- "cannot leave this room -- we already left one room -- what is in this one we kill"; the next
-- volley's anorexia made it `Locks: soft, hard`.
describe("2026-12-01 -- the lock retreat: leave at PRE-LOCK, heal, go back in", function()
  -- The REAL lock stage (can(x)/003), loaded into its own environment so none of its globals land in
  -- the shared Lua state; only ataxia_lockStage / ataxia_lockComponents are lent to 009 per test.
  local env = setmetatable({}, { __index = _G })
  do
    local chunk = assert(loadfile("src_new/scripts/levi_ataxia/levi/ataxia/can(x)/003_Lock_breakers.lua"))
    setfenv(chunk, env)
    chunk()
  end
  local saved = { affed = affed, stage = ataxia_lockStage, comps = ataxia_lockComponents }
  local function install()
    -- affed as 004 defines it (a number counts above 0).
    affed = function(what)
      local v = ataxia.afflictions[what:lower()]
      if v == nil or v == false then return false end
      if type(v) == "number" then return v > 0 end
      return true
    end
    ataxia_lockStage, ataxia_lockComponents = env.ataxia_lockStage, env.ataxia_lockComponents
  end
  local function uninstall()
    affed, ataxia_lockStage, ataxia_lockComponents = saved.affed, saved.stage, saved.comps
  end
  local function at(hp)
    gmcp.Char = { Vitals = { hp = tostring(hp * 100), maxhp = "10000" } }
    ataxia.vitals = { hpp = hp }
  end
  -- Room 200 holds the archers; room 100 (south, cleared) is where we came from. `spent`: the one
  -- retreat has already landed (the log's case).
  local function archers(affs, spent)
    fixture(3)
    gmcp.Room.Info.details = { "indoors" }
    ataxiaTemp.class = "Magi"
    S._lastDisengageAt, S._lastPanicAt, S._dyingFastAt, S._leftAt = nil, nil, nil, nil
    ataxia.afflictions = affs
    at(91)
    if spent then S.retreatSpentAt = clock end
  end
  local function run(fn)
    install()
    local okR, errR = pcall(fn)
    uninstall()
    S._lockLeaving, S._lockReturn = nil, nil
    if not okR then error(errR, 0) end
  end
  local PRE = function() return { asthma = true, slickness = true } end

  it("replays the log: PRE-LOCK 2/3 at 91%, the one retreat spent -- leaves anyway, with a way back", function()
    run(function()
      archers(PRE(), true)
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(count("leap s")).toBe(1)
      expect(S.state).toBe("pulling")
      expect(said:find("PRE-LOCK 2/3 (ast sli)", 1, true) ~= nil).toBeTrue()
      expect(said:find("leaving although we already left one room (the lock retreat", 1, true) ~= nil).toBeTrue()
      expect(said:find("then go back in", 1, true) ~= nil).toBeTrue()
      expect(S._lockReturn.from).toBe(200)
      -- The exemption lived only for that one disengage: every other path still reads the latch.
      expect(S._lockLeaving).toBeNil()
      S.state = "idle"
      expect(S._retreatBlock("s")).toBe("we already left one room -- what is in this one we kill")
    end)
  end)

  it("the log's own prompt: DYING FAST 7.6 s ago and PRE-LOCK -- the lock retreat, not 'NOT leaving'", function()
    run(function()
      archers(PRE(), true)
      S._dyingFastAt = clock - 7.6
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(count("leap s")).toBe(1)
      expect(said:find("NOT leaving", 1, true)).toBeNil()
      expect(said:find("leaving before the lock closes", 1, true) ~= nil).toBeTrue()
    end)
  end)

  it("one lock affliction is no lock coming: nothing moves, nothing is said", function()
    run(function()
      archers({ asthma = true }, true)
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(count("leap")).toBe(0)
      expect(said).toBe("")
      expect(S.state).toBe("idle")
    end)
  end)

  it("a lock already closed (soft, hard) leaves too", function()
    run(function()
      archers({ asthma = true, slickness = true, anorexia = true, sandfever = true }, false)
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(count("leap s")).toBe(1)
      expect(said:find("HARD LOCK (ast sli ano)", 1, true) ~= nil).toBeTrue()
    end)
  end)

  it("a room with nobody in it is not left", function()
    run(function()
      archers(PRE(), false)
      mobs = 0
      sent = {}
      S.onVitals()
      expect(count("leap")).toBe(0)
    end)
  end)

  it("bound: it cannot move, says so, and leaves the first free prompt", function()
    run(function()
      archers({ asthma = true, slickness = true, webbed = true }, true)
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(count("leap")).toBe(0)
      expect(said:find("PRE-LOCK 2/3 (ast sli)<reset> at 91% -- NOT leaving: bound.", 1, true) ~= nil).toBeTrue()
      expect(S._lockReturn).toBeNil()
      ataxia.afflictions.webbed = nil
      clock = clock + 1
      S.onVitals()
      expect(count("leap s")).toBe(1)
    end)
  end)

  it("both legs broken: the lock retreat tumbles (v4.7.513)", function()
    run(function()
      local a = PRE(); a.brokenleftleg, a.brokenrightleg = true, true
      archers(a, true)
      sent = {}
      S.onVitals()
      expect(count("tumble s")).toBe(1)
    end)
  end)

  it("the bound: two landed lock retreats out of a room per ripple, then it fights and says why", function()
    run(function()
      archers(PRE(), true)
      S._lockRetreats[200] = 2
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(count("leap")).toBe(0)
      expect(said:find("NOT leaving: 2 lock retreats out of this room this ripple (the limit is 2)", 1, true) ~= nil).toBeTrue()
      S.onRipple()
      expect(S._lockRetreats[200]).toBeNil()
    end)
  end)

  it("a lost move spends nothing: the bound counts landings", function()
    run(function()
      archers(PRE(), true)
      S.onVitals()
      expect(S._lockReturn.from).toBe(200)
      S._noteLockTrip() -- still in 200: not landed
      expect(S._lockRetreats[200]).toBeNil()
      MAP.current = 100
      S._noteLockTrip()
      expect(S._lockRetreats[200]).toBe(1)
      S._noteLockTrip()
      expect(S._lockRetreats[200]).toBe(1) -- counted once
    end)
  end)

  it("the landing room is fought: no second lock retreat before we have gone back", function()
    run(function()
      archers(PRE(), true)
      S.onVitals()
      MAP.current = 100 -- landed; an archer followed
      S.state = "idle"
      MAP.rooms[100].exits.west = 50
      MAP.rooms[50] = { visited = true, exits = { east = 100 } }
      sent = {}
      local said = capture(function() S.onVitals() end)
      MAP.rooms[50], MAP.rooms[100].exits.west = nil, nil
      expect(count("leap")).toBe(0)
      expect(said:find("this is where the last lock retreat landed", 1, true) ~= nil).toBeTrue()
    end)
  end)

  it("the round trip: leave, the funnel, heal to 85% and cured, then back into the room we left", function()
    run(function()
      archers(PRE(), true)
      S.onVitals()
      expect(S.state).toBe("pulling")
      MAP.current, mobs = 100, 0                     -- landed in the cleared room; nobody followed
      S.onTick()
      expect(S.state).toBe("funnel")
      clock = clock + 3                              -- the follow window is over
      S.onTick()
      expect(S.state).toBe("recovering")             -- still afflicted: heal here first
      ataxia.afflictions = {}                        -- the cures land
      at(90)
      clock = clock + 2; S.onTick()                  -- healed by our tracking: one DIAGNOSE confirms
      expect(count("diagnose") >= 1).toBeTrue()
      sent = {}
      local said
      clock = clock + 2
      said = capture(function() S.onTick() end)      -- confirmed: walk back in
      expect(S.state).toBe("reenter")
      expect(count("leap n")).toBe(1)
      expect(said:find("healed after the lock retreat", 1, true) ~= nil).toBeTrue()
      MAP.current, mobs = 200, 3                     -- back among the archers
      said = capture(function() S.onTick() end)
      expect(said:find("back in the room we left for the lock", 1, true) ~= nil).toBeTrue()
      expect(S._lockReturn).toBeNil()
      expect(S._lockRetreats[200]).toBe(1)
    end)
  end)

  it("not cured when the recovery ends: the way back is dropped, and says why", function()
    run(function()
      archers(PRE(), true)
      S._lockReturn = { from = 200, at = clock, label = "PRE-LOCK 2/3 (ast sli)", landed = true }
      MAP.current = 100
      sent = {}
      local said = capture(function() expect(S._lockGoBack()).toBeFalse() end)
      expect(said:find("not going back in after the lock retreat", 1, true) ~= nil).toBeTrue()
      expect(said:find("still afflicted", 1, true) ~= nil).toBeTrue()
      expect(S._lockReturn).toBeNil()
      expect(count("leap")).toBe(0)
    end)
  end)

  it("outdoors it hovers in place, and that counts against the bound at once", function()
    run(function()
      archers(PRE(), true)
      gmcp.Room.Info.details = {}                    -- outdoors: the hover, no ground retreat
      sent = {}
      local said = capture(function() S.onVitals() end)
      expect(count("fly")).toBe(1)
      expect(S.state).toBe("recovering")
      expect(said:find("flying up to heal and cure, then landing here", 1, true) ~= nil).toBeTrue()
      expect(S._lockRetreats[200]).toBe(1)
      expect(S._lockReturn).toBeNil()
    end)
  end)

  it("never back through lava", function()
    run(function()
      archers({}, false)
      S._lockReturn = { from = 200, at = clock, label = "x", landed = true }
      MAP.current = 100
      M.explore.lavaRooms[200] = true
      local said = capture(function() expect(S._lockGoBack()).toBeFalse() end)
      M.explore.lavaRooms[200] = nil
      expect(said:find("lava", 1, true) ~= nil).toBeTrue()
    end)
  end)
end)

-- v4.7.345: the mount module was loaded above for the mountjump tests.
ataxiaBasher_isMounted, ataxiaBasher_mountVerb = nil, nil
ataxiaBasher_mountedSet, ataxiaBasher_jumpSent = nil, nil
ataxiaBasher_jumpRefusedMounted, ataxiaBasher_mountjumpLanded = nil, nil
ataxiaBasher_jumpRefusedOnFoot, ataxiaBasher_mountForget = nil, nil
ataxiaBasher_onMountsHeader, ataxiaBasher_onMountRow = nil, nil
ataxiaBasher_isMount, ataxiaBasher_mountIdByName, ataxiaBasher_vaultedOnto = nil, nil, nil
ataxiaBasher_mountsReport, ataxiaBasher_mountsClear = nil, nil
