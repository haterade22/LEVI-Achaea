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
local realTableContains = table.contains -- ET2: a stub on the shared `table`, restored at the end of the file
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
local loadTargetInfoH = ataxiaTemp.mnemTargetInfoH -- S6: the handler id the load left on ataxiaTemp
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
-- the event the game raises when it sends one (009 S._noteTargetInfo). The Target.Info fixture is
-- MODELLED ON the GMCP IRE.Target.Info shape (id a string, hpperc a string WITH the percent sign) as the
-- other tests of this repository build it (test_basher_battlerage.lua:484 "live shape"). Neither kb/ nor
-- kb/raw holds a captured IRE.Target.Info line (grep "hpperc", 2026-12-07), so no capture is cited.
-- `stale`: the value stays what it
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
  mnemBravado, mnemRimewrought = nil, nil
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
    expect(S.escapeBoundLimits().progressMin).toBe(5)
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
    expect(echoed("was at 100% when we came back")).toBe(true) -- the entry's reading, not the live 30% (C3)
    expect(echoed("it healed while we were away")).toBe(true)  -- 30 -> 100: the reading rose (S5)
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

  it("(f) a return by any path is judged: the panic's escape record, then a walk back", function()
    world()
    settle()
    S._noteEscape(200)                                -- the Roll Hide tumble records its room (009 _maybePanic)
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

  it("(E2) a Target.Info with no id is not a fresh reading of our target", function()
    staleReturn()
    local id = rec().id
    clock = clock + 1
    gmcp.IRE.Target.Info = { id = "", hpperc = "100%" }
    S._noteTargetInfo()
    local fresh = S._readingFresh(id)
    expect(fresh).toBe(false)
    S.onVitals()
    expect(stalls()).toBe(1)
  end)
end)

describe("the escape bound and the lock retreat", function()
  local function lockPrompt()
    local oldStage, oldComps = ataxia_lockStage, ataxia_lockComponents
    ataxia_lockStage = function() return 1 end
    ataxia_lockComponents = function() return { "asthma", "slickness" } end
    clock = clock + 10
    setRaw(8500)                                      -- 90%: no HP emergency, a lock forming
    local okL, errL = pcall(S.onVitals)
    ataxia_lockStage, ataxia_lockComponents = oldStage, oldComps
    if not okL then error(errL, 0) end
  end

  it("(S1) the PRE-LOCK lock retreat is not refused by the escape bound: it has its own bound", function()
    world()
    S._entryStall(200); S._entryStall(200); S._entryStall(200)
    expect(stalls()).toBe(2)
    lockPrompt()
    expect(S.state).toBe("pulling")
    expect(sentHas("cq all")).toBe(true)
    expect(echoed("NOT leaving: 2 stalled returns into room 200")).toBe(false)
  end)

  it("(S1) the lock retreat's own bound (LOCK_RETREAT_MAX) still refuses in a bounded room", function()
    world()
    S._entryStall(200); S._entryStall(200); S._entryStall(200)
    S._lockRetreats[200] = 2
    lockPrompt()
    S._lockRetreats = {}
    expect(S.state).toBe("idle")
    expect(sentHas("cq all")).toBe(false)
    expect(echoed("lock retreats out of this room this ripple")).toBe(true)
  end)
end)

-- ---------------------------------------------------------------------------
-- THE REVIEW FIXES (2026-12-07 batch: C1-C6, S1-S6)
-- ---------------------------------------------------------------------------
-- Two stalled returns into room 200 (the troll at 100% each time): the bound is armed.
local function bounded(opts)
  world(opts)
  S._entryStall(200); S._entryStall(200); S._entryStall(200)
  expect(stalls()).toBe(2)
end

describe("the escape bound stands down when no survival floor can catch us (S1)", function()
  -- 21% health is under the escape line (35): the last stand or the panic would be the floor.
  local function critical() setRaw(2000) end

  it("with a floor (the last stand can shield) the bound still holds at 21%", function()
    bounded()
    critical()
    expect(S._escapeBoundWhy() ~= nil).toBe(true)
    expect(S._escapeRouteReady()).toBe(false)
  end)

  it("Rimewrought: no tattoo, no shield -> the escape goes at 21% (_escapeRouteReady)", function()
    bounded()
    mnemRimewrought = true
    critical()
    expect(S._escapeBoundWhy()).toBeNil()
    expect(S._escapeRouteReady()).toBe(true)
  end)

  it("Rimewrought through the real ladder: the low-HP prompt leaves", function()
    bounded()
    mnemRimewrought = true
    mob(30)
    lowHp()
    expect(S.state).toBe("pulling")
  end)

  it("Bravado: no shield -> the escape goes at 21%", function()
    bounded()
    mnemBravado = true
    critical()
    expect(S._escapeBoundWhy()).toBeNil()
    expect(S._escapeRouteReady()).toBe(true)
  end)

  it("a shield breaker here -> the escape goes at 21%", function()
    bounded()
    ataxia.denizensHere["9100"] = "a firestorm elemental"
    critical()
    expect(S._escapeBoundWhy()).toBeNil()
  end)

  it("hits passed our shield in this room -> the escape goes at 21%", function()
    bounded()
    ataxiaTemp.shieldPassRoom = 200
    critical()
    expect(S._escapeBoundWhy()).toBeNil()
  end)

  it("prone on a bad leg (the stand is refused) -> the escape goes at 21%", function()
    bounded()
    ataxia.afflictions = { prone = true, brokenleftleg = true }
    critical()
    expect(S._escapeBoundWhy()).toBeNil()
  end)

  it("`bash laststand off` -> the escape goes at 21%", function()
    bounded()
    ataxiaBasher.lastStand = false
    critical()
    expect(S._escapeBoundWhy()).toBeNil()
  end)

  it("Rimewrought with Roll Hide: the panic tumble is the floor, so the bound holds", function()
    bounded()
    mnemRimewrought = true
    mnemRollHide = true
    critical()
    expect(S._escapeBoundWhy() ~= nil).toBe(true)
  end)

  it("Rimewrought with Terror of the Skies (a plain step sheds them): the panic floor catches us, the bound holds", function()
    bounded()
    mnemRimewrought = true
    mnemTerrorSkies = true
    critical()
    expect(S._escapeBoundWhy() ~= nil).toBe(true)
  end)

  it("the edge: Rimewrought at 36% holds the bound, at 35% (the escape line) it stands down", function()
    bounded()
    mnemRimewrought = true
    setRaw(3384)                                      -- 36%, raw hp above the panic floor 3000
    expect(S._escapeBoundWhy() ~= nil).toBe(true)
    setRaw(3290)                                      -- exactly 35%: ataxiaBasher_lastStandCritical is <=
    expect(S._escapeBoundWhy()).toBeNil()
  end)

  it("Rimewrought above the escape line: no floor is needed yet, so the bound holds", function()
    bounded()
    mnemRimewrought = true
    setRaw(8500)
    expect(S._escapeBoundWhy() ~= nil).toBe(true)
  end)

  it("DYING FAST (the damage watchdog's memory) is not refused", function()
    bounded()
    S._dyingFastAt = clock
    expect(S._escapeBoundWhy()).toBeNil()
  end)
end)

describe("the escape bound's exemptions match the latch's (C1)", function()
  it("a lethal hit here: no refusal", function()
    bounded()
    local old = ataxiaBasher_biggestHitHere
    ataxiaBasher_biggestHitHere = function() return 99999, 2 end
    local why = S._escapeBoundWhy()
    ataxiaBasher_biggestHitHere = old
    expect(why).toBeNil()
  end)

  it("both arms out (the weapon refused): no refusal", function()
    bounded()
    local old = ataxia_selfArmsOut
    ataxia_selfArmsOut = function() return true end
    ataxiaTemp.armsRefusedAt = clock
    local why = S._escapeBoundWhy()
    ataxia_selfArmsOut = old
    expect(why).toBeNil()
  end)
end)

describe("the escape bound's comparator (S2, S3, S5)", function()
  it("(S2) 80 -> 76 -> 72 with no regen is progress, not two stalls", function()
    world({ mobHp = 80 })
    S._entryStall(200)
    mob(76)
    S._entryStall(200)
    mob(72)
    local stall, n, why = S._entryStall(200)
    expect(stall).toBe(false)
    expect(why).toBe("progress")
    expect(n).toBe(0)
    expect(S._escapeBoundWhy()).toBeNil()
  end)

  it("(S2) a hit and run's progress (S._pullProgress) resets the count", function()
    world({ mobHp = 80 })
    S._entryStall(200); S._entryStall(200)
    expect(stalls()).toBe(1)
    S.pulls[200] = 1
    S.entrySnap[200] = { n = 1, id = 9001, hp = 80, g = 0 }
    mob(70)
    expect(S._pullProgress(200, 1, 0)).toBe(true)
    expect(stalls()).toBe(0)
  end)

  it("(S3) a judged return reads the Target.Info the game sent, not the prompt's copy", function()
    world({ mobHp = 80 })
    settle()                                          -- the baseline: 80
    S._expectReturn(200)
    mob(50)                                           -- we left it at 50
    at(100)
    ataxia.denizensHere = {}
    settle()
    clock = clock + 1
    at(200)
    troll()
    -- the game sends 85% on our return; the denizen state still holds 50 until the next prompt copy
    gmcp.IRE.Target.Info = { id = "9001", hpperc = "85%" }
    S._noteTargetInfo()
    settle()
    expect(rec().hp).toBe(85)
    expect(stalls()).toBe(1)
  end)

  it("(S5) a stall with no rise says no progress, not that it healed", function()
    world({ mobHp = 60 })
    S._entryStall(200)
    mob(58)
    S._entryStall(200)
    expect(echoed("no progress since we came back")).toBe(true)
    expect(echoed("it healed while we were away")).toBe(false)
  end)
end)

describe("the escape bound: stable reason and counted returns (C3, C4)", function()
  it("(C3) the refusal text does not change with the live hp, so a dedupe holds", function()
    bounded()
    mob(40)
    local a = S._escapeBoundWhy()
    mob(37, nil, true)
    local b = S._escapeBoundWhy()
    expect(a ~= nil).toBe(true)
    expect(a).toBe(b)
  end)

  it("(C4) a hit and run's step out and back is not a counted return", function()
    world()
    settle()
    S._noteRetreat(200)                               -- the hit and run's step out (009 _hitRunArrived)
    at(100)
    ataxia.denizensHere = {}
    settle()
    at(200)
    troll()
    mob(100)
    settle()
    expect(stalls()).toBe(0)
  end)

  it("(C4, ET1) the REAL hit and run arrival (S._hitRunArrived) notes a retreat: back in at 100%, no stall", function()
    world()
    at(100); ataxia.denizensHere = {}                 -- we stand in the cleared room, the fight room is 200
    S.state, S.swarmRoom, S.backShort = "pulling", 200, "s"
    S._hitRun = { room = 200, inHit = true, inHitAt = clock }
    at(200); troll(); mob(100)                        -- the queued entry lands in the fight room
    expect(S._hitRunArrived()).toBe(true)             -- the real step out's record (009 _hitRunArrived)
    settle()
    at(100); ataxia.denizensHere = {}; settle()       -- the step out
    at(200); troll(); mob(100); settle()              -- and back in, the target as it was
    local n = stalls()
    S._hitRun, S.state = nil, "idle"
    S._stopMoveWatch("fixture")
    expect(n).toBe(0)
  end)

  it("(C4) a judged return disarms the room: a later walk back is not judged again", function()
    world()
    settle()
    S._noteEscape(200)
    at(100); ataxia.denizensHere = {}; settle()
    at(200); troll(); mob(100); settle()
    expect(stalls()).toBe(1)
    at(100); ataxia.denizensHere = {}; settle()       -- a walk of the sweep, no escape
    at(200); troll(); mob(100); settle()
    expect(stalls()).toBe(1)
  end)
end)

describe("the escape bound and the Magi kite (C5)", function()
  local function magi()
    gmcp.Char.Status.class = "Magi"
  end

  it("a bounded room starts no kite, and says the bound's reason", function()
    bounded()
    magi()
    setRaw(2000)
    local started = K.tryStart(21)
    gmcp.Char.Status.class = "Runewarden"
    expect(started).toBe(false)
    expect(K.active()).toBe(false)
    expect(has(ataxiaTemp.magiKiteWhyNot, "stalled returns")).toBe(true)
  end)

  it("the kite's step out arms the room (a counted return), and a bound reached mid-kite stops its leave", function()
    world()
    settle()
    magi()
    setRaw(2000)
    local started = K.tryStart(21)
    expect(started).toBe(true)
    expect(K.active()).toBe(true)
    local left = K.leaveNow(nil, "test: after the cast")
    expect(left).toBe(true)
    expect(rec().armed).toBe(true)
    -- now the room is bounded: the next leave is refused and the kite ends
    S._entryStall(200); S._entryStall(200)
    expect(stalls()).toBe(2)
    local again = K.leaveNow(nil, "test: the next cast")
    expect(again).toBe(false)
    expect(K.active()).toBe(false)
    expect(echoed("NOT leaving -- the escape bound")).toBe(true)
    expect(K.tryStart(21)).toBe(false)
    gmcp.Char.Status.class = "Runewarden"
  end)
end)

describe("the escape bound: saved state (S6)", function()
  it("the handler id is on ataxiaTemp, not on the saved S", function()
    expect(S._targetInfoH).toBeNil()
    expect(loadTargetInfoH ~= nil).toBe(true)
  end)

  it("a saved S.ESCAPE_STALL_MAX from an old profile does not change the bound", function()
    bounded()
    S.ESCAPE_STALL_MAX = 9                           -- what a save of the old code brings back
    local why = S._escapeBoundWhy()
    S.ESCAPE_STALL_MAX = nil
    expect(why ~= nil).toBe(true)
    expect(S.escapeBoundLimits().stallMax).toBe(2)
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

describe("the swarm's event handler ids are on ataxiaTemp, not on the saved S (SD2)", function()
  it("a saved foreign id on S._vitalsH is not killed, and exactly one swarm vitals handler stays live", function()
    local realReg, realKill = registerAnonymousEventHandler, killAnonymousEventHandler
    local live, killed, nextId = {}, {}, 5000
    local function foreign() end
    registerAnonymousEventHandler = function(ev, fn)
      nextId = nextId + 1
      live[nextId] = { ev = ev, fn = fn }
      return nextId
    end
    killAnonymousEventHandler = function(id) killed[#killed + 1] = id; live[id] = nil end
    local function liveOf(ev, ours)
      local n = 0
      for _, h in pairs(live) do
        if h.ev == ev and ((h.fn == foreign) ~= ours) then n = n + 1 end
      end
      return n
    end
    -- a cold start: the save's merge brought four ids of an earlier session onto S; ataxiaTemp is empty
    live[701], live[702], live[703], live[704] = { ev = "gmcp.Char.Vitals", fn = foreign },
      { ev = "gmcp.Room", fn = foreign }, { ev = "basher disabled", fn = foreign }, { ev = "sysLoadEvent", fn = foreign }
    S._vitalsH, S._roomH, S._bashOffH, S._loadH = 701, 702, 703, 704
    ataxiaTemp = {}
    local okL, errL = pcall(load, SCR .. "mnemosyne/009_Swarm_Tactics.lua")
    local killedAfterFirst = #killed
    local vitalsAfterFirst = liveOf("gmcp.Char.Vitals", true)
    local okL2 = pcall(load, SCR .. "mnemosyne/009_Swarm_Tactics.lua") -- a re-run in the same session
    local vitalsAfterSecond = liveOf("gmcp.Char.Vitals", true)
    local foreignLive = liveOf("gmcp.Char.Vitals", false) + liveOf("gmcp.Room", false)
      + liveOf("basher disabled", false) + liveOf("sysLoadEvent", false)
    local sFields = { S._vitalsH, S._roomH, S._bashOffH, S._loadH }
    registerAnonymousEventHandler, killAnonymousEventHandler = realReg, realKill
    expect(okL).toBe(true)
    expect(okL2).toBe(true)
    expect(killedAfterFirst).toBe(0)                  -- 701..704 are not ours to kill
    expect(foreignLive).toBe(4)
    expect(vitalsAfterFirst).toBe(2)                 -- ours on gmcp.Char.Vitals: the swarm onVitals + the escape out-watch (009:4715)
    expect(vitalsAfterSecond).toBe(2)                -- the re-run killed our own, not left a second copy
    expect(#sFields).toBe(0)                          -- the four old S fields are cleared
    expect(ataxiaTemp.mnemSwarmVitalsH ~= nil).toBe(true)
  end)
end)

describe("the escape bound and the Seasone phial disengage (C2)", function()
  it("the phial's disengage is not refused by the bound", function()
    bounded()
    setRaw(8500)
    load(SCR .. "mnemosyne/004_Parsers.lua")
    M._quiet = function() return false end
    M._treeCuringOff = true                           -- no tree watcher in this test
    ataxiaTemp.phialBursts = 0
    M.onSeasonePhials()                               -- tainted: leave on the first burst
    expect(S.state).toBe("pulling")
    expect(echoed("DISENGAGING")).toBe(true)
    expect(echoed("NO ESCAPE ROUTE")).toBe(false)
    M._treeCuringOff = nil
  end)

  it("a refused phial disengage prints the refusal's reason", function()
    bounded()
    setRaw(8500)
    cfg.swarm.enabled = false
    M._quiet = function() return false end
    M._treeCuringOff = true
    ataxiaTemp.phialBursts = 0
    M.onSeasonePhials()
    M._treeCuringOff = nil
    expect(echoed("swarm tactics are off")).toBe(true)
    expect(echoed("NO ESCAPE ROUTE")).toBe(false)
  end)
end)

end)

if K and K.active and K.active() then pcall(K.stop, "test end") end
table.contains = realTableContains
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
