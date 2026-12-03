-- test_magi_hot_springs.lua -- the Hot Springs heal (Mnemosyne boon, 2026-11-29).
-- Boon: "Casting bloodboil heals you for 25% of your maximum health and restore 5% of your willpower.
-- This effect has a 30 seconds cooldown before it can trigger again." User: "When having this boon we
-- should be using this in all situations that we can because of how powerful that is".
--
-- The REAL code runs: basher/001 (the predicate ataxiaBasher_magiHotSpringsHeal, the cast helper, the
-- danger level, the round and the reflection stand's hold), basher/002 (the Magi ladder), basher/017
-- (the stand), mnemosyne/009 (the swarm's recovery and funnel wait), mnemosyne/018 (the kite in the air
-- and in the next room), and, in its own world at the end, mnemosyne/008 (the cleared room). The cast
-- line goes through the REAL trigger (curing_bals/006, 007, 008), the heal line through magi_offense_tracking/033,
-- as do the reflection lines
-- (025, 026) and SSC's sip (balances/002). One shared Lua state: every global is restored at the end.
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local TL = dofile("src_new/tests/trigger_lib.lua")
local LEV = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local MOT = LEV .. "magi_offense_tracking/"
local BOIL_FILE, FLOOD_FILE = LEV .. "curing_bals/006_Active_Used.lua", MOT .. "030_Flood_Cast.lua"
local READY_FILE, COOLDOWN_FILE = LEV .. "curing_bals/007_Active_Ready.lua", LEV .. "curing_bals/008_Active_On_Cooldown.lua"
local HEAL_FILE = MOT .. "033_Hot_Springs_Heal.lua"
local CAST_FILE, WINK_FILE = MOT .. "025_Reflection_Cast.lua", MOT .. "026_Reflections_Wink_Out.lua"
local STORM_FILE = MOT .. "022_Stormhammer_Cast.lua"
local SIP_FILE = LEV .. "balances/002_Sip_Used.lua"
-- CAPTURED (kb/raw/live/bloodboil_miracle_hot_springs_2026-11-29.txt, reflection_greater_elemental_2026-11-29.txt).
-- The heal line is INFERRED by its position and wording, not confirmed by the game.
local RUN_LINE = "You summon spirits of fire to burn off that which afflicts you."
local HEAL_LINE = "Warmth floods your veins, lifting the pain that plagues you in body and mind."
local READY_LINE = "You may boil your blood once again."
local REFUSED_LINE = "You have not recovered enough to boil your blood again as of yet."
local CAST_LINE = "You cast a spell of reflection over yourself."
local WINK_LINE = "All your reflections wink out of existence!"
local STORM_LINE = "The sky above grows dark as you call upon powerful magics. Raising your hands balefully, you cause "
local BOIL_SEND = "queue addclear eq wield left staff569815;wield right shield45368;cast bloodboil"

local clock = 90000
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
-- The paint calls of the real triggers (006, 033) and 007's lock-breaker hook: recorders, nothing else.
local painted = {}
selectCurrentLine = function() end
selectString = function(t) painted[#painted + 1] = tostring(t); return 0 end
fg, bg, setBold, deselect, resetFormat = function() end, function() end, function() end, function() end, function() end
ataxia_lockBreak = function() end

gmcp = { Room = { Info = { area = "", num = 7200, details = { "indoors" } } },
         Char = { Status = { class = "Magi" }, Vitals = { hp = 8000, maxhp = 20000, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 }, defences = { current = "" } },
           vitals = { hpp = 50, hp = 10000, maxhp = 20000, mp = 10000, maxmp = 10000, rage = 0 },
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
ataxiaBasher_validTargets = function() return 0 end
ataxia_loadCureReady = nil -- the class cure's rule (can(x)/003) is not loaded: only the heal decides

local function body(file)
  local fh = assert(io.open(file, "r"))
  local src = fh:read("*a"); fh:close()
  return assert((loadstring or load)(assert(src:match("%]%]%-%-\r?\n(.*)$"), "no header: " .. file), file))
end
-- Deliver a line the way it reaches Mudlet: wrapped, each row on its own, through the real patterns.
local function deliver(file, l)
  local hit = false
  for _, row in ipairs(TL.wrap(l, 119)) do
    line = row
    if TL.anyMatches(TL.patterns(file), row) then body(file)(); hit = true end
  end
  line = nil
  return hit
end
local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function sentHas(part)
  for _, c in ipairs(sent) do if has(c, part) then return true end end
  return false
end
local function sentExact(cmd)
  for _, c in ipairs(sent) do if c == cmd then return true end end
  return false
end
local function boils()
  local n = 0
  for _, c in ipairs(sent) do if c == BOIL_SEND then n = n + 1 end end
  return n
end
local function setHp(pct)
  ataxia.vitals.hpp = pct
  ataxia.vitals.hp, ataxia.vitals.maxhp = pct * 200, 20000
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = pct * 200, 20000
end
local function mobs(n, base)
  ataxia.denizensHere = {}
  for i = 1, n do ataxia.denizensHere[tostring((base or 100) + i)] = "a witch " .. i end
end
local function land(room, n)
  MAP.current = room
  gmcp.Room.Info.num = 7000 + room
  mobs(n or 0)
end
local GROUND = "A windswept plain"
local function outdoors() gmcp.Room.Info.details = {}; gmcp.Room.Info.name = GROUND end
local function goUp() gmcp.Room.Info.name = "Flying above " .. GROUND; mobs(0) end
local function sip()
  local t = target
  target = nil
  line = "The elixir heals and soothes you."
  local hit = deliver(SIP_FILE, line)
  target, line = t, nil
  return hit
end

-- boon: the Hot Springs flag. Room 100 (cleared) is south of the fight room 200.
local function world(n, hp, boon)
  clock = 90000
  if K.active() then K.stop("fixture") end
  S.onRipple()
  sent, echoes = {}, {}
  ataxiaTemp = {}
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  S._lastEmergencyAt, S._lastDisengageAt, S._hsSaid = nil, nil, nil
  S.state = "idle"
  S.recoverGround, S.recoverTarget, S.recoverStarted = nil, nil, nil
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end
  if S._clearHold then S._clearHold() end
  cfg.swarm = { enabled = true, threshold = 3 }
  MAP.current = 200
  MAP.rooms = {
    [100] = { visited = true, exits = { north = 200 } },
    [200] = { visited = true, exits = { south = 100 } },
  }
  M.explore.on, M.explore.fromRoom, M.explore.fromDir = true, 100, "n"
  gmcp.Room.Info.num, gmcp.Room.Info.area, gmcp.Room.Info.details = 7200, "", { "indoors" }
  gmcp.Room.Info.name = nil
  gmcp.Char.Status.class = "Magi"
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, ownDenizens = { "ashbeast" },
                   fleeThresholdPct = 25, shieldThresholdPct = 40, shielded = false }
  ataxia.afflictions, ataxia.defences = {}, {}
  ataxia.vitals.mp, ataxia.vitals.maxmp = 10000, 10000
  mnemEvocationFire, mnemEvocationEarth, mnemMasterOfFour, mnemEvocationWater = false, false, false, false
  mnemWintersHeart, magiKkractle, mnemRollHide, mnemTerrorSkies, mnemDeluge = false, false, false, false, nil
  S.grounded, S.flying, S.flightConfirmed, S.flightUpAt, S.flightDownAt = nil, nil, nil, nil, nil
  magiHotSprings = boon ~= false
  target = 101
  mobs(n or 1)
  setHp(hp or 50)
end

local function round()
  sent = {}
  ataxiaBasher_assembleAttack()
  return sent[#sent]
end

local ok, err = pcall(function()

describe("the predicate: is the Hot Springs heal worth a cast now?", function()
  local heal = function() return ataxiaBasher_magiHotSpringsHeal() end
  it("no boon, another class, haemophilia, mana under 75: no", function()
    world(1, 40, false)
    local yes, why = heal()
    expect(yes).toBe(false); expect(why).toBe("no Hot Springs boon")
    world(1, 40); gmcp.Char.Status.class = "Runewarden"
    yes, why = heal(); expect(yes).toBe(false); expect(why).toBe("not a Magi")
    world(1, 40); ataxia.afflictions.haemophilia = true
    yes, why = heal(); expect(yes).toBe(false); expect(has(why, "haemophilia")).toBe(true)
    world(1, 40); ataxia.vitals.mp = 74
    yes, why = heal(); expect(yes).toBe(false); expect(has(why, "mana 74")).toBe(true)
    ataxia.vitals.mp = 75
    expect((heal())).toBe(true)
  end)
  it("under 60% with no clock proven: yes (the floor, the old rule)", function()
    world(1, 59)
    local yes, why = heal()
    expect(yes).toBe(true)
    expect(why).toBe("health 59% is under 60%: the Hot Springs heal")
  end)
  it("60 to 75% with no clock proven: no, and the reason says so", function()
    world(1, 70)
    local yes, why = heal()
    expect(yes).toBe(false)
    expect(has(why, "the heal's clock is not proven yet")).toBe(true)
    world(1, 60)
    expect((heal())).toBe(false)
  end)
  it("60 to 75% with the clock proven (a cast line seen over 30 s ago): yes; 76%: no", function()
    world(1, 70)
    ataxiaTemp.bloodboilCastAt = clock - 31
    local yes, why = heal()
    expect(yes).toBe(true)
    expect(has(why, "no heal wasted")).toBe(true)
    setHp(75); expect((heal())).toBe(true)
    setHp(76)
    yes, why = heal()
    expect(yes).toBe(false); expect(why).toBe("health 76% is above 75%")
  end)
  it("the heal's 30 s clock running: no, even at 20%", function()
    world(1, 20)
    ataxiaTemp.bloodboilCastAt = clock - 10
    local yes, why = heal()
    expect(yes).toBe(false)
    expect(why).toBe("the heal's 30 s clock (from the cast line): 20 s left")
    clock = clock + 20
    expect((heal())).toBe(true)
  end)
  it("the lines are settings: magiHotSpringsAt and magiHotSpringsFloor", function()
    world(1, 55)
    ataxiaBasher.magiHotSpringsFloor = 50
    expect((heal())).toBe(false) -- 55 is not under 50, and no clock is proven
    ataxiaTemp.bloodboilCastAt = clock - 40
    ataxiaBasher.magiHotSpringsAt = 54
    expect((heal())).toBe(false) -- above 54
    ataxiaBasher.magiHotSpringsAt = 80
    setHp(79); expect((heal())).toBe(true)
  end)
end)

describe("the clock: the first-person cast line (006) and the heal line (033)", function()
  it("the cast line stamps bloodboilCastAt and the cure-used flag; no other cure line stamps it", function()
    world(1, 50)
    expect(deliver(BOIL_FILE, RUN_LINE)).toBe(true)
    expect(ataxiaTemp.bloodboilCastAt).toBe(clock)
    expect(ataxiaTemp.activeCureUsed).toBe(true)
    world(1, 50)
    expect(deliver(BOIL_FILE, "You let out a great keening, and cast the impurities from your form.")).toBe(true)
    expect(ataxiaTemp.bloodboilCastAt).toBeNil()
    expect(ataxiaTemp.activeCureUsed).toBe(true)
  end)
  it("the heal line stamps hotSpringsHealAt; other lines do not match", function()
    world(1, 50)
    expect(deliver(HEAL_FILE, HEAL_LINE)).toBe(true)
    expect(ataxiaTemp.hotSpringsHealAt).toBe(clock)
    expect(TL.anyMatches(TL.patterns(HEAL_FILE), "Warmth floods your veins.")).toBe(false)
    expect(TL.anyMatches(TL.patterns(HEAL_FILE), "[System]: Running queued eq command: CAST BLOODBOIL")).toBe(false)
    expect(TL.anyMatches(TL.patterns(BOIL_FILE), "[System]: Running queued eq command: CAST BLOODBOIL")).toBe(false)
    expect(TL.anyMatches(TL.patterns(FLOOD_FILE), RUN_LINE)).toBe(false)
  end)
  it("the heal line is the clock when seen: a later cast line without a heal does not restart it", function()
    world(1, 50)
    deliver(HEAL_FILE, HEAL_LINE)
    clock = clock + 31
    deliver(BOIL_FILE, RUN_LINE) -- a cast 0 s ago: with only the cast clock this would block
    deliver(READY_FILE, READY_LINE)
    expect(ataxiaTemp.activeCureUsed).toBeNil()
    local yes, why = ataxiaBasher_magiHotSpringsHeal()
    expect(yes).toBe(true); expect(has(why, "Hot Springs heal")).toBe(true)
    world(1, 50)
    deliver(HEAL_FILE, HEAL_LINE)
    clock = clock + 10
    local y2, w2 = ataxiaBasher_magiHotSpringsHeal()
    expect(y2).toBe(false); expect(w2).toBe("the heal's 30 s clock (from the heal line): 20 s left")
  end)
  it("the cast line is the fallback clock when no heal line was seen", function()
    world(1, 50)
    deliver(BOIL_FILE, RUN_LINE)
    deliver(READY_FILE, READY_LINE)
    local yes, why = ataxiaBasher_magiHotSpringsHeal()
    expect(yes).toBe(false); expect(why).toBe("the heal's 30 s clock (from the cast line): 30 s left")
    clock = clock + 30
    expect((ataxiaBasher_magiHotSpringsHeal())).toBe(true)
    -- either stamp proves the clock for the 75% line
    world(1, 70)
    deliver(BOIL_FILE, RUN_LINE); deliver(READY_FILE, READY_LINE)
    clock = clock + 31
    expect((ataxiaBasher_magiHotSpringsHeal())).toBe(true)
    world(1, 70)
    deliver(HEAL_FILE, HEAL_LINE)
    clock = clock + 31
    expect((ataxiaBasher_magiHotSpringsHeal())).toBe(true)
  end)
end)

describe("bloodboil's own cooldown (006, 007, 008) blocks every site", function()
  it("the predicate says why, even at 20%", function()
    world(1, 20)
    deliver(COOLDOWN_FILE, REFUSED_LINE)
    expect(ataxiaTemp.activeCureUsed).toBe(true)
    local yes, why = ataxiaBasher_magiHotSpringsHeal()
    expect(yes).toBe(false)
    expect(why).toBe("bloodboil is on its own cooldown: the game would refuse it")
    deliver(READY_FILE, READY_LINE)
    expect((ataxiaBasher_magiHotSpringsHeal())).toBe(true)
  end)
  it("the ladder, the stand's hold and the cast helper send nothing while it is set", function()
    world(1, 40)
    ataxiaTemp.activeCureUsed = true
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;staff cast horripilation at 101")
    local cast, cwhy = ataxiaBasher_magiHotSpringsCast("test")
    expect(cast).toBe(false); expect(has(cwhy, "own cooldown")).toBe(true)
    round(); deliver(CAST_FILE, CAST_LINE)
    ataxiaTemp.activeCureUsed = true
    expect(round()).toBeNil() -- the hold: no bloodboil
    expect(boils()).toBe(0)
  end)
  it("the kite in the next room and the swarm's recovery send nothing", function()
    world(3, 30)
    S.onVitals(); deliver(STORM_FILE, STORM_LINE)
    land(100, 0); S.onVitals()
    ataxiaTemp.activeCureUsed = true
    clock = clock + 1.6; sent = {}
    K.step()
    expect(boils()).toBe(0)
    expect(sentHas("setalias lvmove stand/leap n")).toBe(true)
    world(0, 50)
    S._recoverHere("test")
    ataxiaTemp.activeCureUsed = true
    sent = {}
    S.onTick()
    expect(boils()).toBe(0)
  end)
end)

describe("the ladder: the heal branch uses the predicate; the cure branch is unchanged", function()
  it("50% with the boon: bloodboil; without it: the staffcast (as before)", function()
    world(1, 50)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast bloodboil")
    local yes, kind, why = ataxiaBasher_magiShouldBloodboil()
    expect(yes).toBe(true); expect(kind).toBe("heal")
    expect(why).toBe("health 50% is under 60%: the Hot Springs heal")
    world(1, 50, false)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;staff cast horripilation at 101")
  end)
  it("70%: the staffcast until the clock is proven, then bloodboil once it is up", function()
    world(1, 70)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;staff cast horripilation at 101")
    deliver(BOIL_FILE, RUN_LINE); deliver(READY_FILE, READY_LINE)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;staff cast horripilation at 101") -- clock running
    clock = clock + 30
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast bloodboil")
  end)
  it("40% with the clock running: no heal cast (the old rule cast it); the cure branch still can", function()
    world(1, 40)
    ataxiaTemp.bloodboilCastAt = clock - 5
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;staff cast horripilation at 101")
    ataxia_loadCureReady = function() return true end
    local yes, kind, why = ataxiaBasher_magiShouldBloodboil()
    expect(yes).toBe(true); expect(kind).toBe("cure")
    expect(has(why, "the class cure")).toBe(true)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast bloodboil")
    ataxia_loadCureReady = nil
  end)
end)

describe("the reflection stand's hold casts it", function()
  it("a reflection stands: bloodboil goes in the hold with the boon; nothing without it", function()
    world(1, 40, false)
    expect(round()).toBe("queue addclearfull freestand stand;wield left staff569815;wield right shield45368;cast reflection at me")
    deliver(CAST_FILE, CAST_LINE)
    expect(round()).toBeNil() -- the hold: nothing, as before
    world(1, 40)
    expect(round()).toBe("queue addclearfull freestand stand;wield left staff569815;wield right shield45368;cast reflection at me")
    deliver(CAST_FILE, CAST_LINE)
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    expect(round()).toBe(BOIL_SEND)
    expect(ataxiaBasher_magiReflectPhase()).toBe("up") -- the cast is not a blow: still held
    -- the next prompt, before gmcp shows the equilibrium spent: no second send
    clock = clock + 0.3
    expect(round()).toBeNil()
    gmcp.Char.Vitals.eq = "0"
    clock = clock + 1
    expect(round()).toBeNil()
  end)
  it("the cast line stamps the clock: the next hold casts nothing", function()
    world(1, 40)
    round(); deliver(CAST_FILE, CAST_LINE)
    expect(round()).toBe(BOIL_SEND)
    deliver(BOIL_FILE, RUN_LINE); deliver(READY_FILE, READY_LINE)
    clock = clock + 4
    expect(round()).toBeNil()
  end)
  it("if our cast winks the reflection out (UNCONFIRMED), the stand goes on: one attack, then cast", function()
    world(1, 40)
    round(); deliver(CAST_FILE, CAST_LINE)
    expect(round()).toBe(BOIL_SEND)
    deliver(BOIL_FILE, RUN_LINE)
    deliver(WINK_FILE, WINK_LINE)
    expect(ataxiaBasher_magiReflectPhase()).toBe("hit")
    expect(has(round(), "staff cast horripilation at 101")).toBe(true)
    expect(ataxiaBasher_magiReflectActive()).toBe(true)
  end)
  it("in the cast phase (no reflection yet) the reflection still comes first", function()
    world(1, 40)
    expect(round()).toBe("queue addclearfull freestand stand;wield left staff569815;wield right shield45368;cast reflection at me")
  end)
end)

describe("the kite: in the air and in the next room", function()
  it("fly mode with the boon: bloodboil up there, and the land waits for its equilibrium", function()
    world(3, 30); outdoors()
    S.onVitals()
    expect(K.active()).toBe(true)
    sent = {}
    deliver(STORM_FILE, STORM_LINE)
    expect(ataxiaTemp.magiKite.phase).toBe("up")
    expect(boils()).toBe(0) -- not before the fly: the fly waits for the cast's equilibrium
    goUp(); K.step()
    expect(ataxiaTemp.magiKite.phase).toBe("air")
    sent = {}
    K.step()
    expect(boils()).toBe(1)
    expect(sentExact("land")).toBe(false)
    sip()
    clock = clock + 1.6 -- past one eat clock, inside the send's 2 s: gmcp still shows the equilibrium up
    K.step()
    expect(sentExact("land")).toBe(false)
    expect(boils()).toBe(1)
    gmcp.Char.Vitals.eq = "0"; clock = clock + 0.5; K.step()
    expect(sentExact("land")).toBe(false)
    gmcp.Char.Vitals.eq = "1"; clock = clock + 3; K.step()
    expect(sentExact("land")).toBe(true)
    expect(boils()).toBe(1) -- once per phase
  end)
  it("fly mode without the boon: the sends are those of the kite before (no bloodboil, land on the sip)", function()
    world(3, 30, false); outdoors()
    S.onVitals()
    deliver(STORM_FILE, STORM_LINE)
    goUp(); K.step()
    sent = {}
    clock = clock + 2; gmcp.Char.Vitals.eq = "0"; K.step()
    expect(#sent).toBe(0)
    gmcp.Char.Vitals.eq = "1"; K.step()
    expect(#sent).toBe(0)
    sip(); K.step()
    expect(table.concat(sent, "|")).toBe("land")
  end)
  it("room mode with the boon: bloodboil in the next room, the step back after its equilibrium", function()
    world(3, 30)
    S.onVitals()
    deliver(STORM_FILE, STORM_LINE)
    sent = {}
    land(100, 0)
    S.onVitals()
    expect(ataxiaTemp.magiKite.phase).toBe("away")
    clock = clock + 1.6
    K.step()
    expect(boils()).toBe(1)
    expect(sentHas("lvmove")).toBe(false)
    K.step() -- the send is fresh, gmcp still shows equilibrium: wait
    expect(sentHas("lvmove")).toBe(false)
    gmcp.Char.Vitals.eq = "0"; clock = clock + 0.5; K.step()
    expect(sentHas("lvmove")).toBe(false)
    gmcp.Char.Vitals.eq = "1"; clock = clock + 3; K.step()
    expect(sentHas("setalias lvmove stand/leap n")).toBe(true)
    expect(boils()).toBe(1)
    expect(ataxiaTemp.magiKite.phase).toBe("back")
  end)
  it("room mode without the boon: the step back goes at once, as before", function()
    world(3, 30, false)
    S.onVitals()
    deliver(STORM_FILE, STORM_LINE)
    land(100, 0)
    S.onVitals()
    clock = clock + 1.6
    sent = {}
    K.step()
    expect(boils()).toBe(0)
    expect(sentHas("setalias lvmove stand/leap n")).toBe(true)
  end)
  it("the heal's clock running: no bloodboil in the next room, the step back at once", function()
    world(3, 30)
    S.onVitals()
    deliver(STORM_FILE, STORM_LINE)
    land(100, 0)
    S.onVitals()
    ataxiaTemp.bloodboilCastAt = clock - 5
    clock = clock + 1.6
    sent = {}
    K.step()
    expect(boils()).toBe(0)
    expect(sentHas("setalias lvmove stand/leap n")).toBe(true)
  end)
  it("the lapse check: an equilibrium spent on a bloodboil is not a missed kite cast", function()
    world(3, 30)
    S.onVitals()
    local k = ataxiaTemp.magiKite
    k.arrivedAt = clock - 5
    k.lastEq = "1"
    gmcp.Char.Vitals.eq = "0"
    K.step()
    deliver(BOIL_FILE, RUN_LINE)
    clock = clock + 1.1
    K.step()
    expect(k.misses).toBe(0)
  end)
end)

describe("the swarm: the recovery and the funnel's wait", function()
  it("a ground recovery casts it with the boon; without the boon nothing", function()
    world(0, 50, false)
    S._recoverHere("test")
    sent = {}
    S.onTick()
    expect(boils()).toBe(0)
    world(0, 50)
    S._recoverHere("test")
    sent = {}
    S.onTick()
    expect(boils()).toBe(1)
    expect(S.state).toBe("recovering")
    clock = clock + 1; S.onTick()
    expect(boils()).toBe(1) -- the send stamp: not again before gmcp shows the equilibrium
  end)
  it("not while a tumble is landing, and not in a hover whose fly is not up", function()
    world(0, 50)
    S._recoverHere("test")
    ataxiaTemp.tumbleDir = "s" -- S.moveLocked: a tumble of ours is landing
    expect(S.moveLocked()).toBe(true)
    sent = {}
    S.onTick()
    expect(boils()).toBe(0)
    ataxiaTemp.tumbleDir = nil
    S.onTick()
    expect(boils()).toBe(1)
    world(0, 50)
    S._recoverHere("test")
    S.recoverGround = nil
    S.flying = true
    sent = {}
    S.onTick()
    expect(boils()).toBe(0)
    gmcp.Room.Info.name = "Flying above " .. GROUND
    S.onTick()
    expect(boils()).toBe(1)
  end)
  it("the funnel's empty wait casts it; with followers here it does not", function()
    world(0, 50)
    S.state, S.funnelRoom, S.funnelAt, S.mode = "funnel", MAP.current, clock, nil
    sent = {}
    S.onTick()
    expect(boils()).toBe(1)
    world(2, 50)
    S.state, S.funnelRoom, S.funnelAt, S.mode = "funnel", MAP.current, clock, nil
    sent = {}
    S.onTick()
    expect(boils()).toBe(0)
  end)
end)

describe("the decision log: the cast and its reason; the same sends on and off", function()
  load(SCR .. "misc_scripts/034_Decision_Log.lua")
  local function last(sys) return ataxiaWhy._records(function(r) return r.sys == sys end, 1)[1] end
  it("the hold's cast is a bloodboil record and the basher's pick", function()
    world(1, 40)
    ataxia.settings.why = { on = true, file = false }
    sent = {}
    ataxiaBasher_attack()
    deliver(CAST_FILE, CAST_LINE)
    sent = {}
    ataxiaBasher_attack()
    expect(sent[#sent]).toBe(BOIL_SEND)
    local r = last("bloodboil")
    expect(r.pick).toBe("cast")
    expect(r.pickWhy).toBe("the reflection stand's hold: health 40% is under 60%: the Hot Springs heal")
    local b = last("basher")
    expect(b.pick).toBe("bloodboil")
    expect(has(b.pickWhy, "the reflection stand holds the attacks")).toBe(true)
  end)
  it("the ladder's pick names the heal and its reason", function()
    world(1, 50)
    ataxia.settings.why = { on = true, file = false }
    ataxiaBasher.magiReflect = false
    ataxiaBasher_attack()
    local b = last("basher")
    expect(b.pick).toBe("bloodboil")
    expect(b.pickWhy).toBe("the Hot Springs heal: health 50% is under 60%: the Hot Springs heal")
    world(1, 70)
    ataxia.settings.why = { on = true, file = false }
    ataxiaBasher.magiReflect = false
    ataxiaBasher_attack()
    b = last("basher")
    local skips = {}
    for i, name in ipairs(b.sn) do skips[name] = b.sw[i] end
    expect(has(skips.bloodboil, "the heal's clock is not proven yet")).toBe(true)
  end)
  it("on and off: the same sends through the stand and the kite", function()
    local function run(on)
      world(1, 40)
      ataxia.settings.why = { on = on, file = false }
      local out = {}
      sent = {}; ataxiaBasher_attack(); out[#out + 1] = table.concat(sent, "|")
      deliver(CAST_FILE, CAST_LINE)
      sent = {}; ataxiaBasher_attack(); out[#out + 1] = table.concat(sent, "|")
      world(3, 30); outdoors()
      ataxia.settings.why = { on = on, file = false }
      S.onVitals(); deliver(STORM_FILE, STORM_LINE); goUp()
      sent = {}; K.step(); K.step(); out[#out + 1] = table.concat(sent, "|")
      return table.concat(out, "\n")
    end
    local a, b = run(true), run(false)
    expect(a).toBe(b)
    expect(has(a, BOIL_SEND)).toBe(true)
  end)
end)

end)

if K and K.active and K.active() then pcall(K.stop, "test end") end

-- THE CLEARED ROOM (mnemosyne/008), in its own world: the real explorer chain, as test_mnem_brazier.lua
-- loads it. The heal cast once per room, and the sweep waits for the cast's equilibrium.
local ok2, err2 = true, nil
if ok then
  ok2, err2 = pcall(function()
    yajl = yajl or { to_string = function() return "JSON" end, to_value = function() return nil end }
    postHTTP = postHTTP or function() end
    getHTTP = getHTTP or function() end
    ataxia = { settings = { reporting = {}, separator = ";" } }
    ataxiaTemp = {}
    for _, f in ipairs({ "001_HTTP_Client", "002_Reporter_API", "003_Commands", "004_Parsers",
                         "005_Ripple_Map", "007_History", "008_Explorer" }) do
      dofile(SCR .. "mnemosyne/" .. f .. ".lua")
    end
    local ME = ataxia.mnemosyne
    local ticks, steps = {}, 0
    local function setup(boon, hp)
      clock = 95000
      ataxia.denizensHere = {}
      ataxia.vitals = { bal = true, eq = true, hpp = hp or 50, mp = 10000, maxmp = 10000 }
      ataxia.afflictions = {}
      ataxiaBasher = { inMnemosyne = true }
      ataxiaTemp = {}
      magiHotSprings = boon
      mnemConvocation = false
      gmcp.Char.Status.class = "Magi"
      gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
      ME.map.current = 5
      sent, ticks, steps = {}, {}, 0
      ME._scheduleTick = function(d) ticks[#ticks + 1] = d end
      ME._nextExploreStep = function() steps = steps + 1; return nil, "stub" end
      ME._haemoHold = function() return false end
      ME.swarm = { state = "idle" }
      ME.explore.on, ME.explore.moving, ME.explore.pausedAtBoon = true, false, false
      ME.explore._boil = nil
    end
    local function tick() ME.explore.on = true; ME._exploreTick() end

    describe("the cleared room before the sweep walks on (mnemosyne/008)", function()
      it("no boon: the sweep goes on at once and nothing is sent", function()
        setup(false, 50)
        tick()
        expect(steps).toBe(1)
        expect(boils()).toBe(0)
      end)
      it("the boon at 50%: one bloodboil, the sweep waits for its equilibrium, then goes on", function()
        setup(true, 50)
        tick()
        expect(boils()).toBe(1)
        expect(steps).toBe(0)
        tick() -- gmcp still shows equilibrium up: the cast has not taken it yet
        expect(steps).toBe(0)
        gmcp.Char.Vitals.eq = "0"; clock = clock + 1; tick()
        expect(steps).toBe(0)
        gmcp.Char.Vitals.eq = "1"; clock = clock + 3; tick()
        expect(steps).toBe(1)
        expect(boils()).toBe(1)
        -- the same room again: no second cast
        clock = clock + 40; tick()
        expect(boils()).toBe(1)
      end)
      it("the boon at 90%: nothing, the sweep goes on", function()
        setup(true, 90)
        tick()
        expect(boils()).toBe(0)
        expect(steps).toBe(1)
      end)
      it("off equilibrium with the heal due: it waits up to 6 s for it, then gives up", function()
        setup(true, 50)
        gmcp.Char.Vitals.eq = "0"
        tick()
        expect(steps).toBe(0)
        clock = clock + 7; tick()
        expect(steps).toBe(1)
        expect(boils()).toBe(0)
      end)
      it("a fight in the room resets it: the next clear casts again", function()
        setup(true, 50)
        tick()
        gmcp.Char.Vitals.eq = "0"; clock = clock + 1; tick()
        gmcp.Char.Vitals.eq = "1"; clock = clock + 3; tick()
        expect(boils()).toBe(1)
        ataxia.denizensHere = { [11] = "a witch" }; tick()
        ataxia.denizensHere = {}
        clock = clock + 40; tick()
        expect(boils()).toBe(2)
      end)
    end)
  end)
end

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
if not ok2 then error(err2) end
