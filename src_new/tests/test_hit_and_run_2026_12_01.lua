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
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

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
local SWARM_LOAD_H = ataxiaTemp.mnemSwarmLoadH -- kept: world() makes a new ataxiaTemp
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
  -- hitRunRate = 0: this file tests the big-hit rule alone. The room rate (2026-12-04: 30% of our health
  -- in 6 s) would start the cycle on every flare here (4995 of 9400 = 53%); test_wade_map_escape_2026_12_04
  -- tests it.
  cfg.swarm = { enabled = true, threshold = 3, hitRunRate = 0 }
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
  mnemMaklaksPromise = nil
  S.pursuedAt, S.wallRaised, S.icyRooms, M.run.boss = nil, {}, {}, nil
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

-- ---------------------------------------------------------------------------------------------
-- The user's second word on it, 2026-12-01: "Denizens can follow us out, but if we have specific
-- boons it will work out well. Roll Hide, Maklak's Promise, etc. Our hit lands first if you queue it
-- like this, go directional;hit;go back out. However we have to monitor the go back out because we
-- might get paralysed, entangled, etc. So we may have to keep trying to go out. Try reflections and
-- stand, but if we are taking too much damage (they attack faster than our reflections) you can also
-- try activate bloodshield (any class it is a talisman we have)."
-- ---------------------------------------------------------------------------------------------

-- A hard hit taken a while ago (no DYING FAST), health we can spend: the cycle starts on the prompt.
local function hardRoom(opts)
  world(opts)
  flare()
  clock = clock + 10
  setRaw(9000)
end

describe("hit and run: followers and the boons that shed them", function()
  it("followed, no boon: the cycle does not start (as before), and says why", function()
    hardRoom()
    S.pursuedAt = clock
    S.onVitals()
    expect(S.state).toBe("idle")
    expect(echoed("the swarm follows every retreat")).toBe(true)
  end)

  it("followed, with Roll Hide: the cycle starts, and the step out is the tumble that sheds them", function()
    hardRoom()
    S.pursuedAt = clock
    mnemRollHide = true
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(S._hitRun.shedBy).toBe("Roll Hide")
    S.decorate("attack", ";", "kill 9001")
    expect(sentHas("setalias lvmove stand/tumble s")).toBe(true)
    expect(row("swarm", "hit and run", "Roll Hide sheds them") ~= nil).toBe(true)
  end)

  it("followed, with Maklak's Promise: one denizen, and still the door is walled (the wall holds them)", function()
    hardRoom()
    S.pursuedAt = clock
    mnemMaklaksPromise = true
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(S.mode).toBe("wall")                      -- one denizen: without the boon this is a plain step
    expect(S._hitRun.shedBy).toBe("Maklak's Promise")
    S.decorate("attack", ";", "kill 9001")
    expect(sentHas("setalias lvmove stand/point bracers417868 south/leap s")).toBe(true)
  end)

  it("Prey with Maklak's Promise: the cycle starts and walls the door (v4.7.581)", function()
    hardRoom()
    M.runHasAffix = function(n) return n == "Prey" end
    mnemMaklaksPromise = true
    S.onVitals()
    M.runHasAffix = function() return false end
    expect(S.state).toBe("pulling")
    expect(S.mode).toBe("wall")
    expect(S._hitRun.shedBy).toBe("Maklak's Promise")
  end)

  it("Maklak's Promise, not followed: one denizen still gets the wall", function()
    hardRoom()
    mnemMaklaksPromise = true
    S.onVitals()
    expect(S.mode).toBe("wall")
  end)

  it("Maklak's Promise does not hold a boss: followed by the boss, no cycle", function()
    hardRoom()
    S.pursuedAt = clock
    mnemMaklaksPromise = true
    M.run.boss = "lesser fire elemental"
    S.onVitals()
    expect(S.state).toBe("idle")
    expect(echoed("the swarm follows every retreat")).toBe(true)
  end)

  it("Maklak's Promise, out first (no hit, no new wall): a followed swarm still refuses", function()
    world()
    flare()
    setRaw(4263)                                     -- the next flare kills: out first
    S.pursuedAt = clock
    mnemMaklaksPromise = true
    S.onVitals()
    expect(S._hitRun).toBeNil()
    expect(row("swarm", "hold", "the swarm follows every retreat") ~= nil).toBe(true)
  end)
end)

describe("hit and run: in, hit, out as one queue entry", function()
  -- The first cycle: the round carries the hit (kept) and the step out; we land next door, one sip.
  local function cycleToSip(opts)
    hardRoom(opts)
    if opts and opts.maklak then mnemMaklaksPromise = true end
    S.onVitals()
    expect(S.state).toBe("pulling")
    S.decorate("attack", ";", "kill 9001")
    at(100)
    ataxia.denizensHere = {}
    S.onTick()
    expect(S.state).toBe("funnel")
    clock = clock + 2.5
    sip()
    setRaw(7000)
    sent, rows, echoes, armed = {}, {}, {}, {}
  end

  it("back in: step in, the hit, then the step out -- one alias, one queue entry", function()
    cycleToSip()
    S.onTick()
    expect(S.state).toBe("pulling")
    expect(S._hitRun.inHit).toBe(true)
    expect(sentHas("setalias lvmove stand/n/kill 9001/stand/s")).toBe(true)
    expect(sent[#sent]).toBe("queue addclear free lvmove")
    for _, c in ipairs(sent) do                      -- never a `;` chain Mudlet would split
      expect(has(c, "n;kill")).toBe(false)
    end
    expect(ataxiaTemp.swarmHold).toBe(true)          -- no attack round may wipe it
    expect(ataxiaTemp.escapeMode).toBe(true)
    expect(S.pulls[200]).toBe(2)
    expect(row("swarm", "in, hit, out", "in, hit, out as one queue entry") ~= nil).toBe(true)
  end)

  it("in the room: the step out is watched and armed; next door again, the next heal decides", function()
    cycleToSip()
    S.onTick()
    at(200)
    ataxia.denizensHere = { ["9001"] = "a lesser fire elemental" }
    S.onVitals()                                     -- the prompt after the room change
    expect(S._hitRun.arrivedIn ~= nil).toBe(true)
    expect(S._moveWatch ~= nil and S._moveWatch.dir).toBe("s")
    expect(armed[#armed].dir).toBe("s")
    expect(ataxiaTemp.swarmHold).toBe(true)
    at(100)
    ataxia.denizensHere = {}
    S.onTick()
    expect(S.state).toBe("funnel")
    expect(S._hitRun ~= nil).toBe(true)
    expect(S._hitRun.inHit).toBeNil()
  end)

  it("KEEP TRYING TO GET OUT: paralysed after the hit -- said, then re-sent the moment we can move", function()
    cycleToSip()
    S.onTick()
    at(200)
    ataxia.denizensHere = { ["9001"] = "a lesser fire elemental" }
    S.onVitals()
    ataxia.afflictions.paralysis = true
    local st, why = S._checkMoveWatch()
    expect(st).toBe("waiting")
    expect(why).toBe("bound (paralysis)")
    expect(row("swarm", "hold", "move s held") ~= nil).toBe(true)
    ataxia.afflictions.paralysis = nil
    expect((S._checkMoveWatch())).toBe("pending")
    clock = clock + 1.1
    sent = {}
    expect((S._checkMoveWatch())).toBe("resent")
    expect(sentHas("cq all")).toBe(true)
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
  end)

  it("KEEP TRYING: entangled -- the refusal parks the step out until we are free", function()
    cycleToSip()
    S.onTick()
    at(200)
    ataxia.denizensHere = { ["9001"] = "a lesser fire elemental" }
    S.onVitals()
    ataxia.afflictions.entangled = true
    S.onMoveRefusedBound()                           -- "You are too tangled up to do that." (trigger 107)
    expect(S._pendingFree ~= nil and S._pendingFree.dir).toBe("s")
    ataxia.afflictions.entangled = nil
    sent = {}
    S._resendWhenFree()
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
  end)

  it("the entry never took us in: next door again, the cycle refunded, counted once", function()
    cycleToSip()
    S.onTick()
    S.onMoveFailed()                                 -- the explorer's timeout, still next door
    expect(S.state).toBe("funnel")
    expect(S._hitRun.inHitLost).toBe(1)
    expect(S.pulls[200]).toBe(1)
    expect(ataxiaTemp.swarmHold).toBeNil()
    expect(row("swarm", "hold", "in, hit, out lost") ~= nil).toBe(true)
  end)

  it("the real Magi round: its staffcast is the hit the way back in carries", function()
    world({ class = "Magi", n = 2 })
    flare()
    clock = clock + 10
    setRaw(9000)
    S.onVitals()
    ataxiaBasher_assembleAttack()
    at(100)
    ataxia.denizensHere = {}
    S.onTick()
    clock = clock + 2.5
    sip()
    setRaw(7000)
    sent = {}
    S.onTick()
    -- The class's part is what the round sent: the Magi wield rule rides every cast (basher/002).
    expect(sentHas("setalias lvmove stand/n/wield left staff569815/wield right shield45368/staff cast horripilation at 9001/stand/s")).toBe(true)
  end)

  it("with Maklak's Promise: the first cycle walls the door; back in, leap in over it, hit, leap out", function()
    cycleToSip({ maklak = true })
    expect(S.wallRaised[200]).toBe("south")          -- the first cycle's `point bracers417868 south`
    S.onTick()
    expect(sentHas("setalias lvmove stand/leap n/kill 9001/stand/leap s")).toBe(true)
  end)

  -- v4.7.550: ACTIVATE BLOODSHIELD costs equilibrium (0.78 s OURS, the maintainer's screen 2026-12-01,
  -- filed by the parent session as kb/raw/live/bloodshield_eq_2026-12-01.txt). Inside the alias it held
  -- the step in, the hit and the step out behind it. Now it goes alone, just before the queue line.
  it("a Blood Maiden charge ready: the bloodshield goes alone before the entry, never inside it", function()
    cycleToSip()
    ataxiaBasher.bloodMaiden, ataxiaTemp.bloodshieldReady = true, true
    ataxiaBasher.targetList = ataxiaBasher.targetList or {} -- the live basher always has one
    S.onTick()
    expect(sentHas("setalias lvmove stand/n/kill 9001/stand/s")).toBe(true)
    for _, c in ipairs(sent) do                      -- never a piece of the alias, never in a chain
      if has(c, "bloodshield") then expect(c).toBe("activate bloodshield") end
    end
    local iCq, iShield, iQueue
    for i, c in ipairs(sent) do
      if c == "cq all" then iCq = i end
      if c == "activate bloodshield" then iShield = i end
      if c == "queue addclear free lvmove" then iQueue = i end
    end
    expect(iShield ~= nil and iCq ~= nil and iQueue ~= nil).toBe(true)
    expect(iCq < iShield and iShield < iQueue).toBe(true) -- after the clear, before the entry
    expect(ataxiaTemp.bloodshieldReady).toBe(true)        -- spent by the raise line, not the send
    expect(ataxiaTemp.bloodshieldSentAt ~= nil).toBe(true)
    expect(row("swarm", "in, hit, out", "a bloodshield first") ~= nil).toBe(true)
  end)

  it("the old way when the target died before we left (said)", function()
    hardRoom()
    S.onVitals()
    S.decorate("attack", ";", "kill 9001")
    ataxia.denizensHere = { ["9002"] = "a lesser fire elemental" } -- 9001 slain, another came
    S.onTick()                                       -- still in the room, the step out pending
    at(100)
    ataxia.denizensHere = {}
    S.onTick()
    clock = clock + 2.5
    sip()
    setRaw(7000)
    sent = {}
    S.onTick()
    expect(S.state).toBe("reenter")
    expect(sentHas("setalias lvmove stand/leap n")).toBe(true)
    expect(row("swarm", "hold", "was not in the room when we left") ~= nil).toBe(true)
  end)

  it("the old way when a failed step in would send the step out into an unexplored room", function()
    cycleToSip()
    MAP.rooms[100].exits.south = 300                 -- room 300: never visited
    S.onTick()
    expect(S.state).toBe("reenter")
    expect(row("swarm", "hold", "would go into unexplored") ~= nil).toBe(true)
  end)

  it("the old way when the hits are no longer hard (no attack of the bar in 30 s)", function()
    cycleToSip()
    clock = clock + 30
    S.onTick()
    expect(S.state ~= "pulling").toBe(true)
    expect(row("swarm", "hold", "the hits are no longer hard") ~= nil).toBe(true)
  end)
end)

-- ---------------------------------------------------------------------------------------------
-- v4.7.550: ACTIVATE BLOODSHIELD COSTS EQUILIBRIUM. The maintainer's screen, 2026-12-01 (Leviticus,
-- Magi; filed by the parent session as kb/raw/live/bloodshield_eq_2026-12-01.txt):
--   A crimson shield springs into existence around you, encasing your entire body.
--   (LEVI): BLOODSHIELD up -- blocks the NEXT attack.
--   Equilibrium used: 0.78s.
-- A command behind it in the same send waits for that equilibrium (a balance attack too: our
-- `touch tentacle` -> "You must regain equilibrium first." for the combo behind it,
-- kb/raw/logs/ours/2026-11-03_081009_Froedine.log:428-433). So the shield goes ALONE, and the charge
-- is spent by the raise line through the REAL trigger highlighting/038.
-- ---------------------------------------------------------------------------------------------
local TL = dofile("src_new/tests/trigger_lib.lua")
local RAISED_FILE = TRIG .. "highlighting/038_Bloodshield_Raised.lua"
local RAISED_LINE = "A crimson shield springs into existence around you, encasing your entire body."
local REFLECT_FILE = TRIG .. "magi_offense_tracking/025_Reflection_Cast.lua"
local REFLECT_LINE = "You cast a spell of reflection over yourself."
local SHIELD_ROUND = "queue addclearfull freestand activate bloodshield"
fg = fg or function() end
bg = bg or function() end
deselect = deselect or function() end

local function body(file)
  local fh = assert(io.open(file, "r"))
  local src = fh:read("*a"); fh:close()
  return assert((loadstring or load)(assert(src:match("%]%]%-%-\r?\n(.*)$"), "no header: " .. file), file))
end
-- One game line through a REAL trigger's pattern (wrapped as the server does) and body.
local function deliver(file, text)
  local hit = false
  for _, r in ipairs(TL.wrap(text, 119)) do
    if TL.anyMatches(TL.patterns(file), r) then
      line, matches = r, { r }
      body(file)()
      hit = true
    end
  end
  return hit
end
local function charge()
  ataxiaBasher.bloodMaiden, ataxiaTemp.bloodshieldReady = true, true
  ataxiaBasher.targetList = ataxiaBasher.targetList or {} -- the live basher always has one
end
-- The round that went out: the last `queue addclearfull` line.
local function lastRound()
  for i = #sent, 1, -1 do
    if has(sent[i], "queue addclearfull") then return sent[i] end
  end
  return nil
end

describe("the bloodshield costs equilibrium: it goes alone (v4.7.550)", function()
  it("a hard-hit room: the round is the shield ALONE -- no attack behind it; the charge stays until the raise line", function()
    world({ class = "Magi", n = 2 })                 -- two: no reflection stand (bash reflect max 1)
    flare()
    clock = clock + 10
    setRaw(9000)
    charge()
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(lastRound()).toBe(SHIELD_ROUND)
    expect(sentHas("staff cast")).toBe(false)        -- the eq attack is not behind it
    for _, c in ipairs(sent) do                      -- in no chain at all
      if has(c, "bloodshield") then expect(c).toBe(SHIELD_ROUND) end
    end
    expect(ataxiaTemp.bloodshieldReady).toBe(true)
    expect(ataxiaTemp.bloodshieldSentAt ~= nil).toBe(true)
  end)

  it("REPLAY: the next rebuild before the raise line sends the same line again (the queue keeps it)", function()
    world({ class = "Magi", n = 2 })
    flare()
    clock = clock + 10
    setRaw(9000)
    charge()
    ataxiaBasher_assembleAttack()
    local first = ataxiaTemp.bloodshieldSentAt
    clock = clock + 0.3
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(lastRound()).toBe(SHIELD_ROUND)
    expect(ataxiaTemp.bloodshieldSentAt).toBe(first) -- one clock for the run
  end)

  it("the real raise line spends the charge; the next round is the attack, with no shield", function()
    world({ class = "Magi", n = 2 })
    flare()
    clock = clock + 10
    setRaw(9000)
    charge()
    ataxiaBasher_assembleAttack()
    expect(deliver(RAISED_FILE, RAISED_LINE)).toBe(true)
    expect(ataxiaTemp.bloodshieldUp).toBe(true)
    expect(ataxiaTemp.bloodshieldReady).toBeNil()
    expect(ataxiaTemp.bloodshieldSentAt).toBeNil()
    expect(echoed("BLOODSHIELD<reset> up")).toBe(true)
    sent = {}
    ataxiaBasher_assembleAttack()
    local r = lastRound() or ""
    expect(has(r, "staff cast")).toBe(true)
    expect(has(r, "bloodshield")).toBe(false)
  end)

  it("no raise line in 8 s of sends: the charge is given up, said, and the attack goes", function()
    world({ class = "Magi", n = 2 })
    flare()
    clock = clock + 10
    setRaw(9000)
    charge()
    for _ = 1, 16 do                                 -- a rebuild every 0.5 s, the same line each time
      sent = {}
      ataxiaBasher_assembleAttack()
      expect(lastRound()).toBe(SHIELD_ROUND)
      clock = clock + 0.5
    end
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(ataxiaTemp.bloodshieldReady).toBeNil()
    expect(echoed("never rose")).toBe(true)
    expect(has(lastRound() or "", "staff cast")).toBe(true)
  end)

  it("a round without the shield (the room calmed) restarts the clock: a queued one was wiped", function()
    world({ class = "Magi", n = 2 })
    flare()
    clock = clock + 10
    setRaw(9000)
    charge()
    ataxiaBasher_assembleAttack()
    expect(ataxiaTemp.bloodshieldSentAt ~= nil).toBe(true)
    clock = clock + 31                               -- the hard hit leaves the 30 s window
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(has(lastRound() or "", "bloodshield")).toBe(false)
    expect(ataxiaTemp.bloodshieldSentAt).toBeNil()
    expect(ataxiaTemp.bloodshieldReady).toBe(true)   -- the charge is kept for the next big blow
  end)

  it("four target denizens (any class): the same -- the shield's own round, not a rider", function()
    world({ n = 4 })
    charge()
    ataxiaBasher.targetList = { [""] = { "a lesser fire elemental" } }
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(lastRound()).toBe(SHIELD_ROUND)
  end)

  it("hits that are not hard: the charge is kept", function()
    world({ class = "Magi", n = 2 })
    healthLost("Health lost: 2000 (fire).")
    clock = clock + 10
    setRaw(9000)
    charge()
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(sentHas("activate bloodshield")).toBe(false)
    expect(ataxiaTemp.bloodshieldReady).toBe(true)
  end)

  it("prone: the charge is kept (the cloak can eat it prone)", function()
    world({ class = "Magi", n = 2 })
    flare()
    clock = clock + 10
    setRaw(9000)
    ataxia.afflictions.prone = true
    charge()
    expect((ataxiaBasher_bloodshieldReady())).toBe(false)
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(sentHas("activate bloodshield")).toBe(false)
  end)

  it("a pull's hit waits (its step out rides it): no shield round in front of it (v4.7.543)", function()
    hardRoom({ class = "Magi", n = 2 })
    S.onVitals()                                     -- the hit and run's first cycle: a pull is pending
    expect(S.pullHitPending()).toBe(true)
    charge()
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(sentHas("activate bloodshield")).toBe(false)
    expect(sentHas("queue addclear free lvmove")).toBe(true) -- the pull went with its hit
    expect(ataxiaTemp.bloodshieldReady).toBe(true)
  end)

  it("the Magi stand outpaced: the reflection goes FIRST and alone; the shield follows in its hold", function()
    world({ class = "Magi" })
    setRaw(4000)                                     -- 42%: the stand starts
    charge()
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(sentHas("cast reflection at me")).toBe(true)
    expect(sentHas("activate bloodshield")).toBe(false) -- nothing outpaced it yet
    clock = clock + 1
    healthLost("Health lost: 1500 (fire).")
    expect(ataxiaBasher_magiReflectOutpaced()).toBeNil() -- one blow in the gap is the design
    clock = clock + 1
    healthLost("Health lost: 1500 (fire).")
    expect(ataxiaBasher_magiReflectOutpaced() ~= nil).toBe(true)
    sent = {}
    ataxiaBasher_assembleAttack()                    -- still the cast phase: outpaced
    local r = lastRound() or ""
    expect(has(r, "cast reflection at me")).toBe(true)
    expect(has(r, "bloodshield")).toBe(false)        -- never in front of the cast
    expect(ataxiaTemp.bloodshieldReady).toBe(true)
    -- The reflection rises (the real trigger 025): the gap it closed was outpaced.
    clock = clock + 1
    expect(deliver(REFLECT_FILE, REFLECT_LINE)).toBe(true)
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    expect(ataxiaBasher_magiReflectOutpaced()).toBeNil() -- counted afresh from this rise
    expect(ataxiaBasher_magiReflectLastGap() ~= nil).toBe(true)
    sent = {}
    ataxiaBasher_assembleAttack()                    -- the hold: our equilibrium idles
    expect(lastRound()).toBe(SHIELD_ROUND)
    expect(sentHas("staff cast")).toBe(false)        -- the hold sends no attack
    expect(deliver(RAISED_FILE, RAISED_LINE)).toBe(true)
    sent = {}
    ataxiaBasher_assembleAttack()                    -- shield up, reflection up: nothing goes out
    expect(sentHas("activate bloodshield")).toBe(false)
    expect(sentHas("staff cast")).toBe(false)
  end)

  it("a reflection standing over a gap that was NOT outpaced: no bloodshield", function()
    world({ class = "Magi" })
    flare()
    clock = clock + 10
    setRaw(9000)
    ataxiaTemp.magiReflect = { phase = "up", since = clock, phaseAt = clock, upAt = clock }
    expect(ataxiaBasher_bloodshieldWanted()).toBeNil()
    ataxiaTemp.magiReflect = nil
  end)
end)

-- ---------------------------------------------------------------------------------------------
-- BRAVADO HAS NO HIT RECORD (the death of 2026-12-04, wade 45). "Perpetually reckless": the game
-- printed no `Health lost:` line and every prompt read 100%, so the bar of 4000 was never met. One
-- boss (Celepharn) was fought in place from 09:45:22.7 ("clearing this room (1 denizen(s))" at 23.2)
-- to the death at 09:45:43.4. Now 10 s of fighting in the room stand for the bar.
-- Review 2026-12-07: `S` is saved, and the saved file merges back on sysLoadEvent, after the clear at load. The cycle of the
-- last session then came back, and the side panel said "HIT AND RUN" for the rest of the session.
describe("hit and run: a load forgets the last session's cycle", function()
  it("sysLoadEvent clears _hitRun and _hitRunLeaving", function()
    S._hitRun, S._hitRunLeaving = { room = 1 }, { why = "x" }
    mock.named_handlers["sysLoadEvent"][SWARM_LOAD_H]("sysLoadEvent") -- the id lives on ataxiaTemp (escape bound)
    expect(S._hitRun).toBeNil()
    expect(S._hitRunLeaving).toBeNil()
  end)
end)

describe("hit and run: Bravado, blind, a lone boss", function()
  local function bravadoRoom(stampRoom)
    world({ ripple = 45 })
    ataxia.denizensHere = { ["9001"] = "Celepharn, High Priest of Life" }
    mnemBravado = true
    M.explore.fightingRoom, M.explore.fightingAt = stampRoom or 200, clock
  end
  local function done()
    mnemBravado = false
    M.explore.fightingRoom, M.explore.fightingAt = nil, nil
  end

  it("no hit recorded, a false 100%: 9 s nothing, at 10 s the cycle starts and says why", function()
    bravadoRoom()
    clock = clock + 9
    S.onVitals()
    expect(S.state).toBe("idle")
    clock = clock + 1
    local applies, _, _, why = S._hitRunApplies()
    expect(applies).toBe(true)
    expect(has(why, "Bravado: health unknown, 10s in the room")).toBe(true)
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmPullDir).toBe("s")          -- the next round carries the hit, then the step out
    expect(row("swarm", "hit and run", "Bravado: health unknown") ~= nil).toBe(true)
    done()
  end)

  it("without Bravado the same 10 s change nothing (the bar still decides)", function()
    bravadoRoom()
    mnemBravado = false
    clock = clock + 10
    S.onVitals()
    expect(S.state).toBe("idle")
    expect((S._hitRunApplies())).toBe(false)
    done()
  end)

  it("the stamp is another room's: no clock here", function()
    bravadoRoom(100)
    clock = clock + 10
    expect((S._hitRunApplies())).toBe(false)
    done()
  end)

  -- Next door (S._hitRunGoIn asks S._hitRunStill): no hit is recorded under Bravado, so "the hits are no longer hard" cannot
  -- be read. The room that the explorer fought in stays a cycle (merged into v4.7.619 on top of the room-rate rule).
  it("next door, the fought room still calls for the cycle under Bravado, and not without it", function()
    bravadoRoom()
    local still, why = S._hitRunStill(200)
    expect(still).toBe(true)
    expect(why).toBe("Bravado: health unknown")
    expect((S._hitRunStill(100))).toBe(false)         -- another room
    mnemBravado = false
    expect((S._hitRunStill(200))).toBe(false)
    done()
  end)
end)

end)

if K and K.active and K.active() then pcall(K.stop, "test end") end
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
