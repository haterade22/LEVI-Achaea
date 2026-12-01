-- test_hit_and_run_2026_12_01.lua -- hit and run where the denizens hit hard (mnemosyne/009,
-- S._maybeHitRun; the danger level's hook in basher/001).
--
-- User, 2026-12-01: "Starting around level 30 (wades), the denizens start hitting very hard depending
-- on your boons, when we see that it is better to do hit and run tactics. Hit, run, heal quickly, go
-- back in hit, run, heal. Time for one sip and go back in." The bar: "I mean 4K a hit here", on the
-- user's screenshot (2026-12-01, Leviticus, Magi; to be filed under kb/raw/live/ by the parent session):
--   As a lesser fire elemental flares brightly, the area is blanketed with a thick cloud of ash and
--   smoke, making it hard to breathe and causing your eyes to water.
--   Health lost: 2364 (fire).
--   Health lost: 2631 (asphyxiation).
--   11:44:37:504 [4263] [100] |(632219|73%)|[ [ hal AST burning (1) ]]
-- One attack of 4995 that left us at 4263 health.
--
-- REAL code: ataxia/003, basher/001, 002, 003 (bash stats), 017, mnemosyne/009, 018; the `Health lost:`
-- lines through the REAL trigger 351, the sip line through the REAL trigger balances/002 ("The elixir
-- heals and soothes you.", ours: kb/raw/logs/ours/2026-11-03_081009_Froedine.log:3517). One shared
-- Lua state: every global is restored at the end.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local HEALTH = TRIG .. "351_Health_Lost_By_Type.lua"
local SIP = TRIG .. "balances/002_Sip_Used.lua"
local SIP_LINE = "The elixir heals and soothes you."

local clock = 70000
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
-- The decision log is on (S._why records), with no frame open; any other field is a no-op.
ataxiaWhy = setmetatable({ on = function() return true end, live = function() return false end },
  { __index = function() return function() end end })

gmcp = { Room = { Info = { area = "", num = 200, details = { "indoors" } } },
         Char = { Status = { class = "Runewarden" }, Vitals = { hp = 9400, maxhp = 9400, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 }, defences = { current = "" } },
           vitals = { hpp = 100, hp = 9400, maxhp = 9400, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40 }
ataxiaTemp = {}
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
local armed = {}
ataxia.mnemosyne = {
  map = MAP, run = { ripple = 30 },
  explore = { on = true, fromRoom = 100, fromDir = "n", lavaRooms = {}, lavaEdges = {} },
  _navRefusal = function() return nil end,
  _cfg = function() return cfg end,
  _roomHasDenizens = function() return count() > 0 end,
  _denizenCount = count,
  _scheduleTick = function() end,
  _tacticalArm = function(dir, timeout) armed[#armed + 1] = { dir = dir, timeout = timeout } end,
  _disarmMove = function() end,
  _exploreEcho = function(m) echoes[#echoes + 1] = tostring(m) end,
  echo = function(m) echoes[#echoes + 1] = tostring(m) end,
  runHasAffix = function() return false end,
  roomIsLava = function(k) return k ~= nil and ataxia.mnemosyne.explore.lavaRooms[k] == true end,
  edgeIsLava = function(num, dir)
    local nd = MAP.normDir(dir)
    local r = MAP.rooms[num]
    local dest = nd and r and r.exits and r.exits[nd]
    return type(dest) == "number" and ataxia.mnemosyne.explore.lavaRooms[dest] == true
  end,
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
load(SCR .. "basher/017_Magi_Reflection.lua")
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
load(SCR .. "mnemosyne/018_Magi_Kite.lua")
local M = ataxia.mnemosyne
local S, K = M.swarm, M.magiKite
function ataxiaBasher_assembleBattlerage() return "" end
ataxiaBasher_magiStormPrep = function() end
ataxiaBasher_magiShouldBloodboil = function() return false end
ataxiaBasher_validTargets = function() return 0 end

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

-- Our health, raw, against a 9,400 maximum (OURS: the Tsol'dasi death, as test_tsoldasi_death reads it).
local function setRaw(hp)
  ataxia.vitals.hp, ataxia.vitals.maxhp = hp, 9400
  ataxia.vitals.hpp = math.floor(hp * 100 / 9400)
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = hp, 9400
end
-- One game line through the real trigger 351.
local function healthLost(text)
  local n, t = text:match("^Health lost: (%d+) %(([^)]+)%)%.?$")
  assert(n, "not a Health lost line: " .. text)
  matches, line = { text, n, t }, text
  dofile(HEALTH)
end
-- The screenshot's attack: the two lines of one flare (one packet: the same clock).
local function flare()
  healthLost("Health lost: 2364 (fire).")
  healthLost("Health lost: 2631 (asphyxiation).")
end
-- The sip line through the real trigger balances/002.
-- (No basher target next door: the trigger's bash-window echo is not this test's.)
local function sip()
  local t = target
  target = nil
  matches, line = { SIP_LINE }, SIP_LINE
  dofile(SIP)
  target = t
end
local function at(room)
  MAP.current = room
  gmcp.Room.Info.num = room
end

-- The fight room 200 (one denizen unless `opts.n`), the cleared room 100 south of it (we came north).
local function world(opts)
  opts = opts or {}
  clock = clock + 1000 -- every test far from the last one's samples
  if K.active() then K.stop("fixture") end
  S.onRipple()
  sent, echoes, rows, armed = {}, {}, {}, {}
  -- denizenState: basher/008 (loaded by an earlier test file in the shared Lua state) indexes it from
  -- the target pick; the live package creates it at load and never replaces ataxiaTemp.
  ataxiaTemp = { denizenState = {} }
  bashStats = {}
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  S._lastEmergencyAt, S._lastDisengageAt, S._lastPanicAt, S._dyingFastAt, S._leftAt = nil, nil, nil, nil, nil
  S.state = "idle"
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end
  cfg.swarm = { enabled = true, threshold = 3 }
  if opts.from then cfg.swarm.hitRunFrom = opts.from end
  if opts.off then cfg.swarm.hitRun = false end
  MAP.rooms = {
    [100] = { visited = opts.unexplored ~= true, exits = { north = 200 } },
    [200] = { visited = true, exits = { south = 100 } },
  }
  at(200)
  M.run.ripple = opts.ripple or 30
  M.explore.on, M.explore.moving, M.explore.settling = true, nil, nil
  M.explore.fromRoom, M.explore.fromDir = 100, "n"
  M.explore.lavaRooms = {}
  gmcp.Room.Info.area = ""
  gmcp.Room.Info.details = { "indoors" }
  gmcp.Char.Status.class = opts.class or "Runewarden"
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40 }
  ataxia.afflictions, ataxia.defences = {}, {}
  mnemRollHide, mnemTerrorSkies, mnemDeluge, magiHotSprings = false, false, nil, nil
  S.grounded, S.flying, S.flightConfirmed = nil, nil, nil
  ataxia.denizensHere = { ["9001"] = "a lesser fire elemental" }
  for i = 2, (opts.n or 1) do ataxia.denizensHere[tostring(9000 + i)] = "a lesser fire elemental" end
  target = 9001
  setRaw(opts.hp or 9400)
end

local ok, err = pcall(function()

describe("hit and run: when it starts", function()
  it("replays the screenshot: one flare of 4995 into 4263 at wade 30 -- out first, no hit (the next one kills)", function()
    world()
    flare()
    setRaw(4263)
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(S._hitRun ~= nil).toBe(true)
    expect(S._hitRun.big).toBe(4995)
    expect(ataxiaTemp.swarmPullDir).toBeNil()        -- no hit rides a round
    expect(sentHas("cq all")).toBe(true)
    expect(sentHas("setalias lvmove stand/s")).toBe(true)
    expect(ataxiaTemp.escapeMode).toBe(true)        -- attacks held until we are out
    expect(row("swarm", "hit and run", "one attack here took 4995") ~= nil).toBe(true)
    expect(row("swarm", "hit and run", "out first, no hit") ~= nil).toBe(true)
  end)

  it("a hard hit we can take twice, no alarm: the next round carries the hit, then the step out", function()
    world()
    flare()
    clock = clock + 10                               -- the 5 s rate window is past: no DYING FAST
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmPullDir).toBe("s")
    local cmd = S.decorate("attack", ";")
    expect(cmd).toBe("attack;queue addclear free lvmove")
    expect(sentHas("setalias lvmove stand/s")).toBe(true)
    expect(row("swarm", "hit and run", "hit once and step out") ~= nil).toBe(true)
  end)

  it("no alarm, but the next flare kills (4995 against 4500): out first, no hit, LETHAL said", function()
    world()
    flare()
    clock = clock + 10                               -- the rate window is past: no DYING FAST
    setRaw(4500)                                     -- 47%: above the escape line
    expect(ataxiaBasher_isDamageRateExtreme()).toBe(false)
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmPullDir).toBeNil()
    expect(row("swarm", "hit and run", "LETHAL") ~= nil).toBe(true)
  end)

  it("below the wade: nothing changes (wade 29, the default bar 30)", function()
    world({ ripple = 29 })
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("idle")
    expect(row("swarm", "hit and run") == nil).toBe(true)
  end)

  it("the wade is a setting: from 29, wade 29 starts it", function()
    world({ ripple = 29, from = 29 })
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("pulling")
  end)

  it("hits that are not hard: one attack of 3500 at wade 30 changes nothing", function()
    world()
    healthLost("Health lost: 2000 (fire).")
    healthLost("Health lost: 1500 (asphyxiation).")
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("idle")
  end)

  it("two separate attacks of 2500 are not one hard hit (the sum is per attack)", function()
    world()
    healthLost("Health lost: 2500 (fire).")
    clock = clock + 1
    healthLost("Health lost: 2500 (fire).")
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("idle")
  end)

  it("switched off: nothing", function()
    world({ off = true })
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("idle")
  end)

  it("at the escape line it is the ladder's, not the cycle's", function()
    world()
    flare()
    clock = clock + 10
    setRaw(3000)                                     -- 31%
    expect(S._maybeHitRun(31)).toBe(false)
    expect(S.hitRunOwnsAlarm(31)).toBe(false)
    expect(row("swarm", "hold", "the escape ladder owns it") ~= nil).toBe(true)
  end)
end)

describe("hit and run: the cycle", function()
  local function startAndLand(hp)
    world()
    flare()
    clock = clock + 10
    setRaw(hp or 9000)
    S.onVitals()
    S.decorate("attack", ";")
    at(100)
    ataxia.denizensHere = {}
    S.onTick()                                       -- pulling -> funnel
    expect(S.state).toBe("funnel")
  end

  it("one sip next door, then straight back in -- not 85% and cured", function()
    startAndLand()
    setRaw(5000)                                     -- 53%
    clock = clock + 2.5                              -- the follow window is over, no heal yet
    S.onTick()
    expect(S.state).toBe("funnel")                   -- waits for one heal
    expect(echoed("waiting for one heal")).toBe(true)
    clock = clock + 0.5
    sip()                                            -- "The elixir heals and soothes you."
    setRaw(6100)                                     -- 64%: far below 85
    sent = {}
    S.onTick()
    expect(S.state).toBe("reenter")
    expect(sentHas("setalias lvmove stand/leap n")).toBe(true)
    expect(row("swarm", "back in", "one health sip") ~= nil).toBe(true)
    at(200)
    ataxia.denizensHere = { ["9001"] = "a lesser fire elemental" }
    S.onTick()                                       -- back in: the cycle ends, the assess starts the next
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmPullDir).toBe("s")
  end)

  it("no sip comes: one sip clock (4.4 s) is the heal", function()
    startAndLand()
    setRaw(7000)                                     -- 74%: the ordinary bar (85%) would heal on
    clock = clock + 4.5
    S.onTick()
    expect(S.state).toBe("reenter")
    expect(row("swarm", "back in", "one sip clock") ~= nil).toBe(true)
  end)

  it("after the sip one blow would still kill: wait, then the ordinary recovery decides", function()
    startAndLand()
    clock = clock + 2.5
    sip()
    setRaw(4500)                                     -- below the 4995 attack
    S.onTick()
    expect(S.state).toBe("funnel")
    expect(echoed("one blow would kill")).toBe(true)
    clock = clock + 12                               -- HIT_RUN_WAIT_MAX
    S.onTick()
    expect(S.state).toBe("recovering")
    expect(S._hitRun).toBeNil()
    expect(row("swarm", "hold", "hit and run ends here") ~= nil).toBe(true)
  end)

  it("at the escape line next door: the ordinary recovery at once", function()
    startAndLand()
    setRaw(3000)
    clock = clock + 2.5
    S.onTick()
    expect(S.state).toBe("recovering")
    expect(row("swarm", "hold", "the escape ladder owns it") ~= nil).toBe(true)
  end)

  it("a Hot Springs heal counts as the one heal", function()
    startAndLand()
    setRaw(7000)
    clock = clock + 2.5
    ataxiaTemp.hotSpringsHealAt = clock
    S.onTick()
    expect(S.state).toBe("reenter")
    expect(row("swarm", "back in", "one Hot Springs heal") ~= nil).toBe(true)
  end)

  it("a new ripple drops the cycle", function()
    startAndLand()
    S.onRipple()
    expect(S._hitRun).toBeNil()
    expect(S.state).toBe("idle")
  end)
end)

describe("hit and run: the one-retreat latch and the refusals", function()
  it("the one retreat already spent: it steps out anyway, says so, and the exemption lives only for that start", function()
    world()
    flare()
    clock = clock + 10
    setRaw(9000)
    S.retreatSpentAt = clock - 1
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(echoed("stepping out although we already left one room (hit and run")).toBe(true)
    expect(S._hitRunLeaving).toBeNil()
    S.reset("test")
    S.retreatSpentAt = clock
    expect(S._retreatBlock("s")).toBe("we already left one room -- what is in this one we kill")
  end)

  it("Prey: no step out, and it says why", function()
    world()
    M.runHasAffix = function(n) return n == "Prey" end
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    M.runHasAffix = function() return false end
    expect(S.state).toBe("idle")
    expect(echoed("NOT stepping out: Prey")).toBe(true)
  end)

  it("bound: no step out, and it says why", function()
    world()
    ataxia.afflictions.webbed = true
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("idle")
    expect(echoed("NOT stepping out: bound")).toBe(true)
  end)

  it("the room behind us was never cleared: no step out into it", function()
    world({ unexplored = true })
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("idle")
    expect(echoed("not a room we cleared")).toBe(true)
  end)

  it("the room behind us is lava: no way back, said", function()
    world()
    M.explore.lavaRooms[100] = true
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("idle")
    expect(echoed("no validated way back")).toBe(true)
  end)

  it("the Magi kite running owns the room: the cycle does not start", function()
    world({ class = "Magi" })
    flare()
    clock = clock + 10
    setRaw(9000)
    ataxiaTemp.magiKite = { phase = "cast", fight = 200, cycles = 0, follows = 0, misses = 0 }
    expect(S._maybeHitRun(95)).toBe(false)
    ataxiaTemp.magiKite = nil
    expect(row("swarm", "hold", "the Magi kite owns the room") ~= nil).toBe(true)
  end)
end)

describe("hit and run: the dying-fast alarm is the cycle's above the escape line", function()
  it("the danger level: the flare trips DYING FAST at 4263 -- the cycle steps out, not the disengage", function()
    world()
    flare()
    setRaw(4263)
    expect(ataxiaBasher_isDamageRateExtreme()).toBe(true)
    local lvl, why = ataxiaBasher_dangerLevel()
    expect(lvl).toBe("wait")
    expect(has(why, "the hit and run steps out first")).toBe(true)
    expect(S._hitRun ~= nil).toBe(true)
    expect(row("swarm", "disengage") == nil).toBe(true)
  end)

  it("one 4995 attack at full health still trips the watchdog (why the cycle must own it)", function()
    world()
    flare()
    setRaw(9400) -- 4995 / 3 s = 1665 a second; 9400 / 1665 = 5.6 s, under the 6 s dangerTTL
    expect(ataxiaBasher_isDamageRateExtreme()).toBe(true)
  end)

  it("below the wade the same alarm is the disengage's, as before", function()
    world({ ripple = 29 })
    flare()
    setRaw(4263)
    local lvl = ataxiaBasher_dangerLevel()
    expect(lvl).toBe("wait")
    expect(S._hitRun).toBeNil()
    expect(row("swarm", "disengage") ~= nil).toBe(true)
  end)

  it("the alarm on the prompt (S.onVitals): the cycle, not the ladder's retreat", function()
    world()
    flare()
    setRaw(6000)                                     -- 63%: one more flare does not kill
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(S._hitRun ~= nil).toBe(true)
    expect(ataxiaTemp.swarmPullDir).toBeNil()        -- dying fast: out first
    expect(row("swarm", "hit and run", "DYING FAST") ~= nil).toBe(true)
  end)

  it("DYING FAST after the hit went: the cycle keeps stepping out; no ladder reset, no 85% retreat", function()
    world()
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    S.decorate("attack", ";")                        -- the hit and the step out are queued
    flare()                                          -- the elemental answers before we are out
    setRaw(5500)
    sent = {}
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(S._hitRun ~= nil).toBe(true)
    expect(sentHas("cq all")).toBe(false)            -- the queued step is not flushed
    expect(row("swarm", "disengage") == nil).toBe(true)
    expect(row("swarm", "hold", "already stepping out") ~= nil).toBe(true)
  end)

  it("DYING FAST while the cycle's hit is still armed: the hit is dropped, out first", function()
    world()
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(ataxiaTemp.swarmPullDir).toBe("s")
    flare()                                          -- another flare before our round went
    setRaw(5000)
    local owns = S.hitRunOwnsAlarm(53)
    expect(owns).toBe(true)
    expect(ataxiaTemp.swarmPullDir).toBeNil()
    expect(sentHas("setalias lvmove stand/s")).toBe(true)
  end)
end)

describe("hit and run: the Magi's hit is the pull's hit", function()
  it("two denizens: the staffcast rides the round, then the step out", function()
    world({ class = "Magi", n = 2 })
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    expect(S.state).toBe("pulling")
    sent = {}
    ataxiaBasher_assembleAttack()
    local last = sent[#sent] or ""
    expect(has(last, "staff cast horripilation")).toBe(true)
    expect(has(last, "queue addclear free lvmove")).toBe(true)
  end)
end)

end)

if K and K.active and K.active() then pcall(K.stop, "test end") end
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
