-- test_magi_reflection.lua -- the Magi reflection stand (basher/017).
-- User, 2026-11-28: "when taking too much damage from a denizen we can cast reflection at me and heal
-- up", and "reflection up, got to pause attacking until they attack you". Our own attack ends our
-- reflection (kb/raw/live/reflection_attack_2026-11-28.txt), so the cycle is: cast, hold while it
-- stands, one attack when it is gone, cast again -- until the heal line.
--
-- The REAL code runs: basher/001 (danger level, round), basher/002, basher/017, mnemosyne/009 (swarm),
-- mnemosyne/018 (kite), deffing/001 (gmcp defences), and the two game lines go through the REAL trigger
-- patterns (magi_offense_tracking/025 and 026). One shared Lua state: every global is restored.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local TL = dofile("src_new/tests/trigger_lib.lua")
local LEV = "src_new/triggers/levi_ataxia/for_levi/leviticus/magi_offense_tracking/"
local CAST_FILE, WINK_FILE = LEV .. "025_Reflection_Cast.lua", LEV .. "026_Reflections_Wink_Out.lua"
local CAST_LINE = "You cast a spell of reflection over yourself."
local WINK_LINE = "All your reflections wink out of existence!"

local clock = 70000
getEpoch = function() return clock end

local echoes = {}
function ataxiaEcho(m) echoes[#echoes + 1] = tostring(m) end
function get_Battlerage() end
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
local sent = {}
send = function(c) sent[#sent + 1] = tostring(c) end

gmcp = { Room = { Info = { area = "", num = 7200, details = { "indoors" } } },
         Char = { Status = { class = "Magi" }, Vitals = { hp = 8000, maxhp = 20000, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 }, defences = { current = "" } },
           vitals = { hpp = 40, hp = 8000, maxhp = 20000, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, ownDenizens = { "ashbeast" },
                 fleeThresholdPct = 25, shieldThresholdPct = 40 }
ataxiaTemp = {}
target = 101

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
  map = MAP, run = { ripple = 1 },
  explore = { on = true, fromRoom = 100, fromDir = "n" },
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
}

local function load(path)
  local okL, errL = pcall(dofile, path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
load(SCR .. "ataxia/003_Queueing_Related.lua")
load(SCR .. "basher/001_Bashing_Functions.lua")
load(SCR .. "basher/002_Class_Bashing.lua")
load(SCR .. "basher/017_Magi_Reflection.lua")
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
load(SCR .. "mnemosyne/018_Magi_Kite.lua")
trueDef = function(d) return tostring(d):lower() end
load(SCR .. "deffing/001_Defence_API.lua")
local M = ataxia.mnemosyne
local S, K = M.swarm, M.magiKite
function ataxiaBasher_assembleBattlerage() return "BRAGE" end
ataxiaBasher_magiStormPrep = function() end
ataxiaBasher_magiShouldBloodboil = function() return false end
ataxiaBasher_validTargets = function() return 0 end

local function body(file)
  local fh = assert(io.open(file, "r"))
  local src = fh:read("*a"); fh:close()
  return assert((loadstring or load)(assert(src:match("%]%]%-%-\r?\n(.*)$"), "no header: " .. file), file))
end
local function deliver(file, line)
  local hit = false
  for _, row in ipairs(TL.wrap(line, 119)) do
    if TL.anyMatches(TL.patterns(file), row) then body(file)(); hit = true end
  end
  return hit
end
local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function sentHas(part)
  for _, c in ipairs(sent) do if has(c, part) then return true end end
  return false
end
local function echoed(part)
  for _, e in ipairs(echoes) do if has(e, part) then return true end end
  return false
end
local function setHp(pct)
  ataxia.vitals.hpp = pct
  ataxia.vitals.hp, ataxia.vitals.maxhp = pct * 200, 20000
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = pct * 200, 20000
end
local function mobs(n)
  ataxia.denizensHere = {}
  for i = 1, n do ataxia.denizensHere[tostring(100 + i)] = "a witch " .. i end
end

local function world(n, hp, opts)
  opts = opts or {}
  clock = 70000
  if K.active() then K.stop("fixture") end
  S.onRipple()
  sent, echoes = {}, {}
  ataxiaTemp = {}
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  S._lastEmergencyAt, S._lastDisengageAt = nil, nil
  S.state = "idle"
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end
  cfg.swarm = { enabled = true, threshold = 3 }
  MAP.current = 200
  MAP.rooms = {
    [100] = { visited = true, exits = { north = 200 } },
    [200] = { visited = true, exits = { south = 100 } },
  }
  M.explore.on, M.explore.fromRoom, M.explore.fromDir = true, 100, "n"
  gmcp.Room.Info.num, gmcp.Room.Info.area, gmcp.Room.Info.details = 7200, "", { "indoors" }
  gmcp.Char.Status.class = "Magi"
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = opts.outside ~= true, ownDenizens = { "ashbeast" },
                   fleeThresholdPct = 25, shieldThresholdPct = 40, shielded = false }
  if opts.outside then gmcp.Room.Info.area = "Test Bashing Area" end
  ataxia.afflictions, ataxia.defences = {}, {}
  ataxia.vitals.mp, ataxia.vitals.maxmp = 10000, 10000
  mnemEvocationFire, mnemEvocationEarth, mnemMasterOfFour = false, false, false
  mnemWintersHeart, magiKkractle = false, false
  target = 101
  mobs(n or 1)
  setHp(hp or 40)
end

local function round()
  sent = {}
  ataxiaBasher_assembleAttack()
  return sent[#sent]
end

local ok, err = pcall(function()

describe("the stand starts on too much damage from one denizen", function()
  it("40% with one denizen: the round is the reflection alone (no battlerage: ours would end it)", function()
    world(1, 40)
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(ataxiaBasher_magiReflectPhase()).toBe("cast")
    expect(round()).toBe("queue addclearfull freestand stand;cast reflection at me")
    expect(echoed("STAND")).toBe(true)
  end)
  it("70%: no stand, the normal staffcast", function()
    world(1, 70)
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(has(round(), "staff cast horripilation at 101")).toBe(true)
  end)
  it("two denizens (max 1): no stand, and the reason is said at low health", function()
    world(2, 40)
    local holds, why = ataxiaBasher_magiReflectHolds()
    expect(holds).toBe(false)
    expect(has(why, "cannot outpace 2 attackers")).toBe(true)
    expect(echoed("no stand")).toBe(true)
  end)
  it("bash reflect max 2: two denizens stand", function()
    world(2, 40)
    ataxiaBasher.magiReflectMax = 2
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
  end)
  it("switched off: no stand", function()
    world(1, 40)
    ataxiaBasher.magiReflect = false
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
  end)
end)

describe("the reflection is believed on the game's line, never on the key press", function()
  it("building the round many times does not make one stand", function()
    world(1, 40)
    ataxiaBasher_dangerLevel()
    round(); round(); clock = clock + 1; round()
    expect(ataxiaBasher_magiReflectPhase()).toBe("cast")
    expect(sent[#sent]).toBe("queue addclearfull freestand stand;cast reflection at me")
  end)
  it("the cast line: attacks held, nothing goes out", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    expect(deliver(CAST_FILE, CAST_LINE)).toBe(true)
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    expect(round()).toBeNil()
  end)
  it("gmcp Char.Defences.Add reflections does the same", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    gmcp.Char.Defences.Add = { name = "reflections" }
    gotDef()
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    expect(ataxia.defences.reflections).toBe(true)
  end)
  it("one already standing at the start (gmcp): hold from the first round, no cast", function()
    world(1, 40)
    ataxia.defences.reflections = true
    ataxiaBasher_dangerLevel()
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    expect(round()).toBeNil()
  end)
  it("no reflection rises in 8 s of casting: the stand yields, the reason is said", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    clock = clock + 8.5
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
    expect(echoed("no reflection rose")).toBe(true)
  end)
end)

describe("the cycle: hold until a blow takes it, one attack, cast again", function()
  it("wink out -> one attack (the class round) -> equilibrium spent -> cast again", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    clock = clock + 2
    expect(round()).toBeNil()
    expect(deliver(WINK_FILE, WINK_LINE)).toBe(true)
    expect(ataxiaBasher_magiReflectPhase()).toBe("hit")
    expect(has(round(), "staff cast horripilation at 101")).toBe(true)
    gmcp.Char.Vitals.eq = "0" -- the attack took our equilibrium
    expect(ataxiaBasher_magiReflectPhase()).toBe("hit")
    expect(has(round(), "cast reflection at me")).toBe(true)
    expect(ataxiaBasher_magiReflectPhase()).toBe("cast")
  end)
  it("gmcp Remove reflections also counts as used", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    gmcp.Char.Defences.Remove = { "reflections" }
    lostDef()
    expect(ataxiaBasher_magiReflectPhase()).toBe("hit")
  end)
  it("a denizen that never hits holds us at most 8 s, and says so", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    clock = clock + 7
    expect(round()).toBeNil()
    clock = clock + 1.5
    expect(has(round(), "staff cast horripilation")).toBe(true)
    expect(echoed("no blow on the reflection")).toBe(true)
  end)
  it("health back at 80%: the stand ends, normal bashing", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    setHp(82)
    expect(has(round(), "staff cast horripilation")).toBe(true)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(echoed("stand over")).toBe(true)
  end)
  it("paralysed: no cast is queued, the reason is said", function()
    world(1, 40)
    ataxiaBasher_dangerLevel()
    ataxia.afflictions.paralysis = true
    expect(round()).toBeNil()
    expect(echoed("not usable paralysis")).toBe(true)
  end)
end)

describe("order: before the flee and the kite, never over a lethal hit", function()
  it("outside the tower at 20% (flee line 25): the stand, not the flee", function()
    world(1, 20, { outside = true })
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(ataxiaBasher_magiReflectActive()).toBe(true)
  end)
  it("in the tower at 30% with one denizen: the swarm does not leave and no kite starts", function()
    world(1, 30)
    S.onVitals()
    expect(K.active()).toBe(false)
    expect(ataxiaBasher_magiReflectActive()).toBe(true)
    expect(S.state).toBe("idle")
    expect(sentHas("lvmove")).toBe(false)
  end)
  it("three denizens at 30%: no stand, the kite as before", function()
    world(3, 30)
    S.onVitals()
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(K.active()).toBe(true)
  end)
  it("a lethal hit here and no reflection: no stand, the flee runs", function()
    world(1, 20, { outside = true })
    ataxiaBasher_noteAttackHit(5000, clock - 2)
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(echoed("LETHAL")).toBe(true)
  end)
  it("a lethal hit while casting: the stand yields to the flee", function()
    world(1, 30, { outside = true })
    ataxiaBasher_dangerLevel(); round()
    setHp(20)
    ataxiaBasher_noteAttackHit(5000, clock)
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
    expect(echoed("STAND ENDED: LETHAL")).toBe(true)
  end)
  it("health at the floor (15%): the stand yields to the flee", function()
    world(1, 30, { outside = true })
    ataxiaBasher_dangerLevel()
    setHp(14)
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
    expect(echoed("not outpacing")).toBe(true)
  end)
end)

describe("nobody else", function()
  it("a Runewarden at 40% gets no stand", function()
    world(1, 40)
    gmcp.Char.Status.class = "Runewarden"
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
  end)
  it("a Runewarden outside the tower at 20% still flees", function()
    world(1, 20, { outside = true })
    gmcp.Char.Status.class = "Runewarden"
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
  end)
  it("the lines do nothing without a stand", function()
    world(1, 70)
    deliver(CAST_FILE, CAST_LINE); deliver(WINK_FILE, WINK_LINE)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
  end)
end)

end)

if K and K.active and K.active() then pcall(K.stop, "test end") end
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
