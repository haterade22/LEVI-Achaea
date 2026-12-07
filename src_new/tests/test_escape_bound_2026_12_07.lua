-- test_escape_bound_2026_12_07.lua -- the escape cycle ends after two stalled returns (mnemosyne/009,
-- S._entryStall, S._entryWatch, S._escapeBoundWhy).
--
-- The defect (decided 2026-12-07): in a wade the escape ladder could leave a room, heal, and come back
-- without end while the target regenerated ("tending his wounds") to full, because every way back in
-- gives the one retreat back (S._restoreRetreat). The maintainer's hard limit: "we dont want a situation
-- where we are being so defense that we cannot possibly kill the mob". The pull cycle has MAX_PULLS and
-- the lock retreat LOCK_RETREAT_MAX; the escape cycle had no bound, and outdoors S._retreatBlock returned
-- nil before any latch was read.
--
-- REAL code: ataxia/003, basher/001, 002, 003, 008, 017, mnemosyne/009, 018 (and 005 + 008 for the ripple
-- boundary at the end). One shared Lua state: every global is restored at the end.
ataxia_isMaintainer = function() return true end

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local clock = 90000
getEpoch = function() return clock end

local echoes, sent, rows = {}, {}, {}
function ataxiaEcho(m) echoes[#echoes + 1] = tostring(m) end
cecho = function(m) echoes[#echoes + 1] = tostring(m) end
function get_Battlerage() end
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
send = function(c) sent[#sent + 1] = tostring(c) end
local timers = 0
tempTimer = function() timers = timers + 1; return timers end
killTimer = function() end
ataxia_decision = function(sys, act, why) rows[#rows + 1] = { sys = sys, act = act, why = tostring(why) } end
ataxiaWhy = setmetatable({ on = function() return true end, live = function() return false end },
  { __index = function() return function() end end })

gmcp = { Room = { Info = { area = "", num = 200, name = "A dim hall", details = { "indoors" } } },
         IRE = { Target = { Info = {} } },
         Char = { Status = { class = "Runewarden" }, Vitals = { hp = 9400, maxhp = 9400, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 }, defences = { current = "" } },
           vitals = { hpp = 100, hp = 9400, maxhp = 9400, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40 }
ataxiaTemp = { denizenState = {} }
bashStats = {}
target = nil

local cfg = { swarm = { enabled = true, threshold = 3 } }
local MAP = {
  current = 200, rooms = {},
  OFFSETS = { north = {0,1}, south = {0,-1}, east = {1,0}, west = {-1,0} },
  OPPOSITE = { north = "south", south = "north", east = "west", west = "east", up = "down", down = "up" },
}
local LONG = { n = "north", s = "south", e = "east", w = "west", u = "up", d = "down" }
local SHORT = {}
for s, l in pairs(LONG) do SHORT[l] = s end
function MAP.normDir(d) return LONG[d] or (SHORT[d] and d) or nil end
function MAP.shortDir(d) return SHORT[d] or d end
local function count() local n = 0 for _ in pairs(ataxia.denizensHere) do n = n + 1 end return n end
ataxia.mnemosyne = {
  map = MAP, run = { ripple = 12 },
  explore = { on = true, fromRoom = 100, fromDir = "n", lavaRooms = {}, lavaEdges = {} },
  _navRefusal = function() return nil end,
  _cfg = function() return cfg end,
  _roomHasDenizens = function() return count() > 0 end,
  _denizenCount = count,
  _scheduleTick = function() end,
  _tacticalArm = function() end,
  _disarmMove = function() end,
  _exploreEcho = function(m) echoes[#echoes + 1] = tostring(m) end,
  echo = function(m) echoes[#echoes + 1] = tostring(m) end,
  runHasAffix = function() return false end,
  roomIsLava = function() return false end,
  edgeIsLava = function() return false end,
}

local function load(path)
  local okL, errL = pcall(dofile, path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
load(SCR .. "ataxia/003_Queueing_Related.lua")
load(SCR .. "basher/001_Bashing_Functions.lua")
load(SCR .. "basher/002_Class_Bashing.lua")
load(SCR .. "basher/003_Bash_Stats_Functions.lua")
load(SCR .. "basher/008_Denizen_State.lua")
load(SCR .. "basher/017_Magi_Reflection.lua")
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
load(SCR .. "mnemosyne/018_Magi_Kite.lua")
local M = ataxia.mnemosyne
local S, K = M.swarm, M.magiKite
function ataxiaBasher_assembleBattlerage() return "" end
ataxiaBasher_magiStormPrep = function() end
ataxiaBasher_magiShouldBloodboil = function() return false end
ataxiaBasher_validTargets = function() return 0 end

local TROLL = "a regenerating troll"

local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function sentHas(part)
  for _, c in ipairs(sent) do if has(c, part) then return true end end
  return false
end
local function echoed(part)
  for _, e in ipairs(echoes) do if has(e, part) then return true end end
  return false
end
local function row(sys, act, part)
  for _, r in ipairs(rows) do
    if r.sys == sys and (act == nil or r.act == act) and (part == nil or has(r.why, part)) then return r end
  end
  return nil
end
local function setRaw(hp)
  ataxia.vitals.hp, ataxia.vitals.maxhp = hp, 9400
  ataxia.vitals.hpp = math.floor(hp * 100 / 9400)
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = hp, 9400
end
-- A room change, and the swarm's gmcp.Room handler that notes the arrival (009 S._noteRoomArrival).
local function at(room)
  MAP.current = room
  gmcp.Room.Info.num = room
  if S._noteRoomArrival then S._noteRoomArrival() end
end
-- The target's health, as the prompt feeds it (010: gmcp.IRE.Target.Info into the denizen state), and
-- the event the game raises when it sends one (009 S._noteTargetInfo). `stale`: the value stays what it
-- was and no event comes (the game did not send it again).
local function mob(hp, id, stale)
  id = id or 9001
  target = id
  gmcp.IRE.Target.Info = { id = tostring(id), hpperc = hp .. "%" }
  ataxiaTemp.denizenState = ataxiaTemp.denizenState or {}
  ataxiaTemp.denizenState[id] = { name = TROLL, hpp = hp, affs = {} }
  if not stale and S._noteTargetInfo then S._noteTargetInfo() end
end
local function troll(id) ataxia.denizensHere = { [tostring(id or 9001)] = TROLL } end
local function rec(room) return ataxiaTemp.escapeBound and ataxiaTemp.escapeBound.rooms[room or 200] end
local function stalls(room) local r = rec(room); return (r and r.stalls) or 0 end
-- A settled look at the room we stand in: the watch runs, the arrival settles, the watch runs again.
local function settle()
  S._entryWatch()
  clock = clock + 2
  S._entryWatch()
end

-- The fight room 200 (one troll), the cleared room 100 south of it (we came north).
local function world(opts)
  opts = opts or {}
  clock = clock + 1000
  if K.active() then K.stop("fixture") end
  S.onRipple()
  sent, echoes, rows = {}, {}, {}
  ataxiaTemp = { denizenState = {} }
  bashStats = {}
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  S._lastEmergencyAt, S._lastDisengageAt, S._lastPanicAt, S._dyingFastAt, S._leftAt = nil, nil, nil, nil, nil
  S.state = "idle"
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end
  cfg.swarm = { enabled = true, threshold = 3, hitRunRate = 0 }
  MAP.rooms = {
    [100] = { visited = true, exits = { north = 200 } },
    [200] = { visited = true, exits = { south = 100 } },
  }
  at(200)
  M.run.ripple = opts.ripple or 12
  M.explore.on, M.explore.moving, M.explore.settling = true, nil, nil
  M.explore.fromRoom, M.explore.fromDir = 100, "n"
  gmcp.Room.Info.area = ""
  gmcp.Room.Info.name = "A dim hall"
  gmcp.Room.Info.details = opts.outdoors and {} or { "indoors" }
  gmcp.Char.Status.class = "Runewarden"
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40 }
  ataxia.afflictions, ataxia.defences = {}, {}
  mnemRollHide, mnemTerrorSkies, mnemDeluge, magiHotSprings = false, false, nil, nil
  mnemMaklaksPromise = nil
  S.pursuedAt, S.wallRaised, S.icyRooms, M.run.boss = nil, {}, {}, nil
  S.grounded, S.flying, S.flightConfirmed, S.hoverSeenUpAt, S.recoverGround = nil, nil, nil, nil, nil
  S._fled, S._retreat, S.retreatSpentAt = nil, nil, nil
  S.pulls, S.entrySnap, S.noTactics = {}, {}, {}
  troll()
  mob(opts.mobHp or 100)
  setRaw(9400)
end

-- LOW HP in 200: the ladder decides on this prompt.
local function lowHp()
  clock = clock + 10
  setRaw(2000) -- 21%
  S.onVitals()
end

-- INDOORS: the escape lands in 100, the funnel window passes, healed we go back in (S._beginReenter,
-- the _restoreRetreat caller at 009 "v4.7.482: going back in, fit"), and the troll is at `hp` again.
local function landAndReturn(hp)
  at(100)
  ataxia.denizensHere = {}
  S.onTick()                        -- pulling -> funnel
  expect(S.state).toBe("funnel")
  setRaw(9400)
  clock = clock + 3
  S.onTick()                        -- the window is over: back in
  expect(S.state).toBe("reenter")
  at(200)
  troll()
  mob(hp)
  S.onTick()                        -- arrived: reenter -> idle
  clock = clock + 2
  S.onVitals()                      -- settled: the watch judges the entry
end

-- OUTDOORS: the escape hovers in 200, heals in the air, and lands there (the recovery's end, the
-- _restoreRetreat caller at 009 "a recovery that ended gives the retreat back"); the troll is at `hp`.
local function hoverAndLand(hp)
  expect(S.state).toBe("recovering")
  expect(S.recoverGround).toBeNil()
  gmcp.Room.Info.name = "Flying above A dim hall"
  ataxia.denizensHere = {}          -- airborne, Char.Items is the sky
  setRaw(9400)
  S.onTick()                        -- up; healed by our tracking: one DIAGNOSE confirms
  clock = clock + 2
  S.onTick()                        -- confirmed: land and resume
  expect(S.state).toBe("idle")
  gmcp.Room.Info.name = "A dim hall"
  if S._noteRoomArrival then S._noteRoomArrival() end -- the landing's gmcp.Room message
  troll()
  mob(hp)
  S.onTick()
  clock = clock + 2
  S.onVitals()                      -- settled on the ground: the watch judges the landing
end

local ok, err = pcall(function()

describe("the escape bound: the comparator (S._entryStall)", function()
  it("(a) +2% of regen while we were out is a stall", function()
    world({ mobHp = 40 })
    local first = S._entryStall(200)
    expect(first).toBe(false)                         -- the first reading: the baseline
    mob(42)
    local stall, n, why = S._entryStall(200)
    expect(stall).toBe(true)
    expect(n).toBe(1)
    expect(why).toBe("stall")
    expect(echoed("stalled return 1/2")).toBe(true)
    expect(echoed("42%")).toBe(true)
  end)

  it("(b) a net chip of ESCAPE_PROGRESS_MIN (5) or more is no stall, and the count starts again", function()
    world({ mobHp = 60 })
    S._entryStall(200)
    S._entryStall(200)                                -- 60 again: a stall
    expect(stalls()).toBe(1)
    mob(54)
    local stall, n, why = S._entryStall(200)
    expect(stall).toBe(false)
    expect(n).toBe(0)
    expect(why).toBe("progress")
    expect(stalls()).toBe(0)
  end)

  it("(margin) 60% -> 58% is a stall: less than ESCAPE_PROGRESS_MIN lower", function()
    world({ mobHp = 60 })
    S._entryStall(200)
    mob(58)
    local stall, n = S._entryStall(200)
    expect(stall).toBe(true)
    expect(n).toBe(1)
    expect(S.ESCAPE_PROGRESS_MIN).toBe(5)
  end)

  it("(c) the pull's budget and its 'hit-and-run continues' line are not touched", function()
    world({ mobHp = 80 })
    S.pulls[200] = 2
    S.entrySnap[200] = { n = 1, id = 9001, hp = 80, g = 0 }
    S._entryStall(200)
    mob(70)
    S._entryStall(200)                                -- progress for the bound
    expect(S.pulls[200]).toBe(2)
    expect(S.entrySnap[200].hp).toBe(80)
    expect(echoed("hit-and-run continues")).toBe(false)
    expect(row("swarm", "hit-and-run continues") == nil).toBe(true)
  end)

  it("(h) a different target id is not a stall", function()
    world({ mobHp = 50 })
    S._entryStall(200)
    S._entryStall(200)
    expect(stalls()).toBe(1)
    ataxia.denizensHere = { ["9002"] = "a goblin" }
    mob(100, 9002)
    local stall, n, why = S._entryStall(200)
    expect(stall).toBe(false)
    expect(n).toBe(0)
    expect(why).toBe("another target")
    expect(rec().id).toBe(9002)
  end)

  it("no target in the room: nothing is judged, and it says why", function()
    world()
    ataxia.denizensHere = {}
    local stall, _, why = S._entryStall(200)
    expect(stall).toBeNil()
    expect(has(why, "not in this room")).toBe(true)
  end)
end)

describe("the escape bound: indoors, through the real ladder", function()
  it("(f, e) two stalled returns by the re-entry path, then the third escape fights in place", function()
    world()
    settle()                                          -- the baseline: the troll at 100%
    expect(rec().hp).toBe(100)
    mob(30)
    lowHp()                                           -- escape 1
    expect(S.state).toBe("pulling")
    landAndReturn(100)                                -- tending his wounds: back to 100%
    expect(stalls()).toBe(1)
    expect(S.retreatSpentAt).toBeNil()                -- the re-entry gave the one retreat back, as before
    mob(30)
    lowHp()                                           -- escape 2: the count does not refuse it yet
    expect(S.state).toBe("pulling")
    landAndReturn(100)
    expect(stalls()).toBe(2)
    expect(echoed("ESCAPE BOUND")).toBe(true)
    expect(row("swarm", "hold", "the next escape from this room fights here") ~= nil).toBe(true)
    mob(30)
    sent, echoes = {}, {}
    lowHp()                                           -- escape 3: refused
    expect(S.state).toBe("idle")
    expect(sentHas("cq all")).toBe(false)
    expect(echoed("NOT leaving: 2 stalled returns into room 200")).toBe(true)
    expect(echoed(TROLL)).toBe(true)
    expect(echoed("30%")).toBe(true)
    expect(S._escapeRouteReady()).toBe(false)         -- the basher's disengage and last stand read this
    expect(has(S._routeWhyNot(), "stalled returns")).toBe(true)
    local okD, dwhy = S.disengage("test")
    expect(okD).toBe(false)
    expect(has(dwhy, "stalled returns")).toBe(true)
  end)

  it("progress between the returns keeps the escape open", function()
    world()
    settle()
    mob(30)
    lowHp()
    landAndReturn(90)                                 -- 100 -> 90: chipped
    expect(stalls()).toBe(0)
    mob(30)
    lowHp()
    expect(S.state).toBe("pulling")
    landAndReturn(80)
    expect(stalls()).toBe(0)
    mob(30)
    lowHp()
    expect(S.state).toBe("pulling")
  end)

  it("(d) the escape's own room change keeps the count", function()
    world()
    settle()
    mob(30)
    lowHp()
    landAndReturn(100)
    expect(stalls()).toBe(1)
    mob(30)
    lowHp()
    at(100)
    ataxia.denizensHere = { ["9100"] = "a rat" }      -- another fight next door
    mob(100, 9100)
    settle()
    expect(stalls(200)).toBe(1)                       -- the room we left still holds its count
    expect(rec(200).id).toBe(9001)
    expect(rec(100).id).toBe(9100)                    -- the room next door has its own record
  end)

  it("(f) a return by any path is judged: the panic's retreat record, then a walk back", function()
    world()
    settle()
    S._noteRetreat(200)                               -- the Roll Hide tumble records its room (009 _maybePanic)
    at(100)
    ataxia.denizensHere = {}
    settle()
    at(200)
    troll()
    mob(100)
    settle()
    expect(stalls()).toBe(1)
  end)

  it("(g) the target's death starts a new count", function()
    world()
    settle()
    mob(30); lowHp(); landAndReturn(100)
    mob(30); lowHp(); landAndReturn(100)
    expect(stalls()).toBe(2)
    expect(S._escapeBoundWhy() ~= nil).toBe(true)
    ataxia.denizensHere = { ["9002"] = "a goblin" }   -- the troll died; the basher takes the next
    mob(100, 9002)
    settle()
    expect(stalls()).toBe(0)
    expect(S._escapeBoundWhy()).toBeNil()
  end)

  it("(g) the troll gone with nothing in its place: the bound does not hold", function()
    world()
    settle()
    mob(30); lowHp(); landAndReturn(100)
    mob(30); lowHp(); landAndReturn(100)
    expect(stalls()).toBe(2)
    ataxia.denizensHere = {}
    expect(S._escapeBoundWhy()).toBeNil()
  end)

  it("(g) a new ripple starts a new count (S.onRipple, and a changed ripple number)", function()
    world()
    settle()
    mob(30); lowHp(); landAndReturn(100)
    mob(30); lowHp(); landAndReturn(100)
    expect(stalls()).toBe(2)
    S.onRipple()
    expect(ataxiaTemp.escapeBound).toBeNil()
    expect(S._escapeBoundWhy()).toBeNil()
    S._entryStall(200); S._entryStall(200); S._entryStall(200)
    expect(stalls()).toBe(2)
    M.run.ripple = 13                                 -- the tower reuses room numbers
    expect(S._escapeBoundWhy()).toBeNil()
  end)

  it("the player's ESCAPE is an order: the bound does not refuse it", function()
    world()
    settle()
    S._entryStall(200); S._entryStall(200)
    expect(stalls()).toBe(2)
    mob(30)
    setRaw(2000)
    S.playerOut()
    expect(S.state).toBe("pulling")
  end)
end)

describe("the escape bound: a reading must be fresh", function()
  -- One escape and a stalled return (count 1), a second escape, and the way back in without the
  -- troll's health: the prompt still holds the 30% we left it at.
  local function staleReturn()
    world()
    settle()
    mob(30); lowHp(); landAndReturn(100)
    expect(stalls()).toBe(1)
    mob(30); lowHp()
    expect(S.state).toBe("pulling")
    at(100)
    ataxia.denizensHere = {}
    S.onTick()
    setRaw(9400)
    clock = clock + 3
    S.onTick()
    expect(S.state).toBe("reenter")
    clock = clock + 1
    at(200)
    troll()
    mob(30, nil, true)                                -- no Target.Info since we came back
    S.onTick()
    clock = clock + 2
    S.onVitals()
  end

  it("(stale) a return with no fresh update keeps the count, and after ENTRY_WAIT it is not judged", function()
    staleReturn()
    expect(stalls()).toBe(1)                          -- 30% is NOT progress: it is the value we left
    expect(rec().away).toBe(true)                     -- still waiting for a fresh reading
    clock = clock + 11
    S.onVitals()
    expect(stalls()).toBe(1)
    expect(rec().away).toBe(false)
    expect(row("swarm", "hold", "this return is not judged") ~= nil).toBe(true)
    expect(row("swarm", "hold", "no fresh reading") ~= nil).toBe(true)
  end)

  it("(stale) a fresh lower reading after the arrival resets the count", function()
    staleReturn()
    expect(stalls()).toBe(1)
    clock = clock + 1
    mob(90)                                           -- the game sends it: 100 -> 90
    S.onVitals()
    expect(stalls()).toBe(0)
    expect(rec().hp).toBe(90)
  end)

  it("(stale) a fresh reading of the same 100% after the arrival is a stall", function()
    staleReturn()
    clock = clock + 1
    mob(100)
    S.onVitals()
    expect(stalls()).toBe(2)
  end)
end)

describe("the escape bound and the lock retreat", function()
  it("the lock retreat refused by the escape bound says the bound's reason", function()
    world()
    S._entryStall(200); S._entryStall(200); S._entryStall(200)
    expect(stalls()).toBe(2)
    local oldStage, oldComps = ataxia_lockStage, ataxia_lockComponents
    ataxia_lockStage = function() return 1 end
    ataxia_lockComponents = function() return { "asthma", "slickness" } end
    clock = clock + 10
    setRaw(8500)                                      -- 90%: no HP emergency, a lock forming
    local okL, errL = pcall(S.onVitals)
    ataxia_lockStage, ataxia_lockComponents = oldStage, oldComps
    if not okL then error(errL, 0) end
    expect(S.state).toBe("idle")
    expect(sentHas("cq all")).toBe(false)
    expect(echoed("PRE-LOCK 2/3")).toBe(true)
    expect(echoed("NOT leaving: 2 stalled returns into room 200")).toBe(true)
    expect(row("swarm", "hold", "2 stalled returns into room 200") ~= nil).toBe(true)
  end)
end)

describe("the escape bound: outdoors, the hover", function()
  it("(f, e) two stalled hover landings, then the third trigger does not fly", function()
    world({ outdoors = true })
    settle()
    mob(30)
    lowHp()                                           -- hover 1
    hoverAndLand(100)
    expect(stalls()).toBe(1)
    mob(30)
    lowHp()                                           -- hover 2
    hoverAndLand(100)
    expect(stalls()).toBe(2)
    mob(30)
    sent, echoes = {}, {}
    lowHp()                                           -- hover 3: refused
    expect(S.state).toBe("idle")
    expect(sentHas("fly")).toBe(false)
    expect(echoed("NOT leaving: 2 stalled returns into room 200")).toBe(true)
    expect(S._escapeRouteReady()).toBe(false)
    expect(has(S._routeWhyNot(), "stalled returns")).toBe(true)
  end)
end)

describe("the escape bound: the real ripple boundary (mnemosyne/008 M.onRippleReset)", function()
  it("clears the count", function()
    world()
    S._entryStall(200); S._entryStall(200); S._entryStall(200)
    expect(stalls()).toBe(2)
    load(SCR .. "mnemosyne/005_Ripple_Map.lua")
    load(SCR .. "mnemosyne/008_Explorer.lua")
    M.onRippleReset()
    expect(ataxiaTemp.escapeBound).toBeNil()
  end)
end)

end)

if K and K.active and K.active() then pcall(K.stop, "test end") end
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
