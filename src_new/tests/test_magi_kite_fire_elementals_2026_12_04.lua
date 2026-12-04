-- test_magi_kite_fire_elementals_2026_12_04.lua -- ONE CAST PER VISIT (mnemosyne/018, 2026-12-04).
--
-- The death: kb/raw/live/fire_elementals_kite_death_2026-12-04.txt (the game text, OURS), and the decision
-- log of the same seconds, rows D 3597 to D 3617 (<profile>/decisions/2026-12-04_093150_Magi.log). Magi,
-- the explorer off, manual mode, mounted on a phantom donkey, Poindexter's permanent dizziness. Room of 3
-- lesser fire elementals, a phantom grizzly bear and our ashbeast, health 14909 of 14909.
--   49.088 D 3599 quake (100%)       49.624 D 3600 the surge queued behind it, it ran at 51.65
--   53.679 D 3604 the kite starts at 67% and leaves first (mountjump e, "Balance used: 1.0s.")
--   56.642 D 3610 back in at 79% ("equilibrium up, back in", mountjump w, "Balance used: 1.0s.")
--   56.788 D 3611 the kite's surge queued, waiting for that balance
--   57.389 D 3612 two clouds took 5922; the bloodboil at 39% replaced the surge (queue addclearfull)
--   57.448 D 3613 LETHAL: the step out waits for balance; 57.67 dizziness throws us from the saddle
--          ("Balance used: 2.1s."); 60.19 the re-send is a tumble ("Balance used: 6.3s."); slain.
-- The maintainer: "1 AOE, run, and then return, 1 aoe, would've worked here".
--
-- This replays the same room and the same health through the REAL code (basher/001, basher/002,
-- ataxia/003, mnemosyne/009, mnemosyne/018) and the REAL trigger patterns (021 quake, 038 surge). It
-- must show: one AoE, out; heal up next door; back in only when healed, by a walk; the cast first on
-- arrival; out on its line; a dizzy throw answered with the same move, not a tumble.
-- One shared Lua state: every global is restored at the end (and table.contains, a field).
local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realContains = table.contains
ataxia_isMaintainer = function() return true end

local TL = dofile("src_new/tests/trigger_lib.lua")
local LEV = "src_new/triggers/levi_ataxia/for_levi/leviticus/magi_offense_tracking/"
local QUAKE_FILE, SURGE_FILE = LEV .. "021_Quake_Cast.lua", LEV .. "038_Elemental_Surge_Highlight.lua"
local FOUR_FILE = LEV .. "032_Master_Of_Four_Proc.lua"
local GEN = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local SIM_FILE, DIZZY_FILE = GEN .. "general/012_Fortify.lua", GEN .. "mnemosyne/109_Dizzy_Fall.lua"
local DISMOUNT_FILE = GEN .. "736_Dismounted.lua"
-- The game's lines, from the raw file.
local QUAKE_LINE = "Calling upon Garash, you summon a quake to sunder the ground beneath your feet."
local SURGE_LINE = "Kkractle's flames roar with violent abandon, ravaging the surroundings without mercy in a holocaustic inferno of Elemental Fire."
local CLOUD = "As a lesser fire elemental flares brightly, the area is blanketed with a thick cloud of ash and smoke, making it hard to breathe and causing your eyes to water."
-- 13:14:59.259 (raw file rows 167-176): a swipe and a cloud of two elementals in one packet, with the
-- earth's heave between them (it names no denizen, so no denizen gets it).
local SWIPE = "A lesser fire elemental swipes at you viciously, burning and cutting deep gashes across your torso."
local HEAVE = "The earth heaves, violently launching you skyward where your head collides painfully with the ceiling."
local TRAUMA = "The massive trauma to your head has damaged your skull and brain considerably."
local THROWN = "The world spins dizzyingly around you and you sway upon a phantom donkey, before tumbling in a sprawl from your mount's back."
local PURCHASE = "You lose purchase on a phantom donkey."
local SIM_LINE = "You forge a channel through to the elemental skein of the universe."
local FOUR_LINE = "The elements converge around you in a flawless display of arcane supremacy, annihilating all that stand near with a blazing cataclysm of Fire, Water, Earth, and Air merged as one."

local clock = 0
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
-- The quake trigger paints its line (display only; tests/test_magi_evocations.lua owns that).
for _, f in ipairs({ "selectString", "setBold", "fg", "bg", "deselect", "resetFormat" }) do
  _G[f] = function() end
end

local MAXHP = 14909
gmcp = { Room = { Info = { area = "", num = 62174, details = { "indoors" } } },
         Char = { Status = { class = "Magi" }, Vitals = { hp = MAXHP, maxhp = MAXHP, bal = "1", eq = "1" } } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 } },
           vitals = { hpp = 100, hp = MAXHP, maxhp = MAXHP, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, ownDenizens = { "ashbeast" },
                 fleeThresholdPct = 25, shieldThresholdPct = 40, shielded = false }
ataxiaTemp = {}
target = 333268

local FIGHT, NEXT, EARLIER = 200, 100, 300 -- 62174, 64432, and a room of the 13:12 fights
local cfg = { swarm = { enabled = true, threshold = 3 } }
local MAP = {
  current = FIGHT, rooms = {},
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
  map = MAP, run = { ripple = 40 },
  explore = { on = false },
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

-- The decision log's one entry point: each row as "system|action|why".
local rows = {}
function ataxia_decision(sys, action, why) rows[#rows + 1] = tostring(sys) .. "|" .. tostring(action) .. "|" .. tostring(why) end

local function load(path)
  local okL, errL = pcall(dofile, path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
load(SCR .. "ataxia/003_Queueing_Related.lua")
load(SCR .. "basher/001_Bashing_Functions.lua")
load(SCR .. "basher/002_Class_Bashing.lua")
load(SCR .. "basher/013_Mounts.lua") -- the real mounted belief (ataxiaTemp.mounted)
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
load(SCR .. "mnemosyne/018_Magi_Kite.lua")
local M = ataxia.mnemosyne
local S, K = M.swarm, M.magiKite
function ataxiaBasher_assembleBattlerage() return "BRAGE" end
ataxiaBasher_magiStormPrep = function() end
ataxiaBasher_validTargets = function() return 0 end
local assembled = 0
ataxiaBasher_assembleAttack = function() assembled = assembled + 1 end
local boilWanted = false -- D 3612: "the Hot Springs heal: health 39% is under 60%"
ataxiaBasher_magiShouldBloodboil = function()
  if boilWanted then return true, "heal", "health 39% is under 60%" end
  return false, nil, "no heal"
end
-- mnemosyne/008's M.onDizzyFall asks the swarm first (its first line, tested in test_mnemosyne.lua); the
-- explorer is not loaded here.
M.onDizzyFall = function() if S.onDizzyFall() then return end end

local function body(file)
  local fh = assert(io.open(file, "r"))
  local src = fh:read("*a"); fh:close()
  return assert((loadstring or load)(assert(src:match("%]%]%-%-\r?\n(.*)$"), "no header: " .. file), file))
end
local function deliver(file, text)
  local hit = false
  for _, row in ipairs(TL.wrap(text, 119)) do
    if TL.anyMatches(TL.patterns(file), row) then
      local was = _G.line
      _G.line = row
      local ok, err = pcall(body(file))
      _G.line = was
      assert(ok, err)
      hit = true
    end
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
local function sentExact(c) for _, x in ipairs(sent) do if x == c then return true end end return false end
local function rowHas(part) for _, r in ipairs(rows) do if has(r, part) then return true end end return false end
local function phase() return ataxiaTemp.magiKite and ataxiaTemp.magiKite.phase end
local function setHp(hp)
  ataxia.vitals.hp, ataxia.vitals.hpp = hp, math.floor(hp * 100 / MAXHP)
  gmcp.Char.Vitals.hp = hp
end
local function bal(b, e) gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = b, e end
-- The room of 13:14:49: three lesser fire elementals, a phantom grizzly bear, our ashbeast.
local function fightRoom()
  ataxia.denizensHere = { ["333268"] = "a lesser fire elemental", ["333269"] = "a lesser fire elemental",
    ["333270"] = "a lesser fire elemental", ["340001"] = "a phantom grizzly bear", ["340002"] = "a blazing ashbeast" }
end
local function enter(room)
  MAP.current = room
  gmcp.Room.Info.num = room
  S.onRoomInfo() -- 009's gmcp.Room.Info handler
  if room == FIGHT then fightRoom() else ataxia.denizensHere = {} end
end

local function world()
  clock = 1049.000 -- 13:14:49.000 as 1000 + seconds of the minute
  if K.active() then K.stop("fixture") end
  S.onRipple()
  sent, echoes, assembled, rows = {}, {}, 0, {}
  ataxiaTemp = { mounted = true } -- "(LEVI): Mounted (vaulted on) -- jumps use mountjump."
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  S.state = "idle"
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end
  cfg.swarm = { enabled = true, threshold = 3 }
  MAP.rooms = {
    [FIGHT] = { visited = true, exits = { east = NEXT } },
    [NEXT] = { visited = true, exits = { west = FIGHT } },
    [EARLIER] = { visited = true, exits = {} },
  }
  M.explore.on = false
  M.run.ripple = 40
  gmcp.Room.Info.details, gmcp.Room.Info.name = { "indoors" }, "A smouldering corridor"
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, ownDenizens = { "ashbeast" },
                   fleeThresholdPct = 25, shieldThresholdPct = 40, shielded = false }
  ataxia.afflictions, ataxia.defences = {}, {}
  mnemEvocationFire, mnemEvocationEarth, mnemMasterOfFour, mnemWintersHeart = false, true, false, false
  magiKkractle, mnemRollHide, mnemTerrorSkies, magiHotSprings = true, false, false, nil
  boilWanted, target = false, 333268
  bal("1", "1")
  setHp(MAXHP)
  -- WHAT THE WADE TAUGHT BEFORE THIS ROOM. The same session fought lesser fire elementals at 12:57-12:59
  -- and 13:12-13:13 (decision log rows 5108-5223; at 13:12:05 and 13:12:50 one of them took us from 100%
  -- to 69% and 62%). Their exact lines are not in the evidence, so the record here is the size of one
  -- cloud of this log (894 fire + 2137 asphyxiation = 3031), laid on the one denizen of a room by the
  -- swarm's real attribution (S.noteRoomHit -> S._roomHitSource -> K.noteBlow).
  enter(EARLIER)
  ataxia.denizensHere = { ["326640"] = "a lesser fire elemental" }
  clock = 1020 -- an earlier fight of the session
  S.noteRoomHit(894, "fire", CLOUD, clock)
  S.noteRoomHit(2137, "asphyxiation", CLOUD, clock + 0.001) -- the second row of the same attack
  clock = 1049.088 -- D 3599
  enter(FIGHT)
end

local ok, err = pcall(function()

describe("the record: one attack per denizen, summed from its rows", function()
  it("a cloud's two rows are one attack of 3031; a second cloud in the same packet is another attack", function()
    world()
    expect(K.knownBlow("lesser fire elemental")).toBe(3031)
    -- 57.393: two clouds in one packet, 770 + 2108 and 830 + 2214 (5922): each is one attack, not one of 5922
    K.noteBlow("lesser fire elemental", 770, "fire", 57.393)
    K.noteBlow("lesser fire elemental", 2108, "asphyxiation", 57.393)
    K.noteBlow("lesser fire elemental", 830, "fire", 57.393)
    K.noteBlow("lesser fire elemental", 2214, "asphyxiation", 57.393)
    expect(K.knownBlow("lesser fire elemental")).toBe(3044)
  end)
  it("a deeper ripple's record does not speak for a shallower one", function()
    world()
    M.run.ripple = 10
    expect(K.knownBlow("lesser fire elemental")).toBeNil()
    M.run.ripple = 40
  end)
  it("13:14:59.259: a swipe and a cloud of two elementals in one packet are two attacks (2819, not 3467)", function()
    world()
    M.run.ripple = 41
    local t = clock
    S.noteRoomHit(648, "physical cutting", SWIPE, t)
    S.noteRoomHit(265, "physical blunt", HEAVE, t + 0.001)
    S.noteRoomHit(856, "fire", TRAUMA, t + 0.002)
    S.noteRoomHit(932, "fire", CLOUD, t + 0.003)
    S.noteRoomHit(1887, "asphyxiation", CLOUD, t + 0.004)
    expect(K.knownBlow("lesser fire elemental")).toBe(2819)
  end)
  it("the most recent ripple speaks, not the biggest of all (a Tenderised Flesh ripple stays there)", function()
    world()
    M.run.ripple = 38; K.noteBlow("ashen husk", 5000, "fire", clock)
    M.run.ripple = 39; K.noteBlow("ashen husk", 2000, "fire", clock + 5)
    M.run.ripple = 40
    local b, at = K.knownBlow("ashen husk")
    expect(b).toBe(2000)
    expect(at).toBe(39)
  end)
  it("no ripple known: nothing is filed (it would speak for every ripple after it)", function()
    world()
    M.run.ripple = 0
    local n, why = K.noteBlow("ashen husk", 4000, "fire", clock)
    expect(n).toBeNil()
    expect(why).toBe("no ripple known")
    M.run.ripple = 40
    expect(K.knownBlow("ashen husk")).toBeNil()
  end)
  it("the two new limits are not fields of the saved kite table", function()
    expect(K.HEAL_MAX).toBeNil()
    expect(K.ATTACK_GAP).toBeNil()
  end)
end)

describe("13:14:49, 100%: the room decides -- one cast, then out", function()
  it("the danger level starts the kite before the first cast, and the round is ONE AoE", function()
    world()
    local hot, why = K.roomHot()
    expect(hot).toBe(true)
    expect(has(why, "3 lesser fire elemental 3031")).toBe(true)
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(K.active()).toBe(true)
    expect(ataxiaTemp.magiKite.phase).toBe("cast")
    expect(echoed("one cast per visit")).toBe(true)
    expect(sentHas("lvmove")).toBe(false) -- full health, nothing cast yet: the cast goes first
    -- D 3599: the quake proc is the round, and the kite's own hit waits below it
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast quake")
  end)
  it("the quake's line steps us out; the round at 49.624 is held, so no second AoE is queued", function()
    world()
    ataxiaBasher_dangerLevel()
    expect(deliver(QUAKE_FILE, QUAKE_LINE)).toBe(true)
    expect(ataxiaTemp.magiKite.phase).toBe("out")
    expect(sentHas("setalias lvmove stand/mountjump e")).toBe(true)
    clock = 1049.624; bal("1", "0") -- D 3600: the surge was queued here behind the quake
    sent = {}
    ataxiaBasher_attack()
    expect(assembled).toBe(0)
    expect(sentHas("elemental surge")).toBe(false)
  end)
  it("nothing known of the denizens: no start above the escape line (the old start stands)", function()
    world()
    ataxiaTemp.magiKiteBlows = nil
    local okW, why = K.wanted(100, nil, { room = true })
    expect(okW).toBe(false)
    expect(has(why, "nothing known of the 4 denizen(s) here")).toBe(true)
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(K.active()).toBe(false)
  end)
  it("two of them (6062 twice is under 14909): not a one-cast room, we fight standing", function()
    world()
    ataxia.denizensHere = { ["333268"] = "a lesser fire elemental", ["333269"] = "a lesser fire elemental" }
    expect((K.roomHot())).toBe(false)
    ataxiaBasher_dangerLevel()
    expect(K.active()).toBe(false)
  end)
  it("a start after a cast already went in this room leaves first, with no second cast", function()
    world()
    ataxiaTemp.magiKiteCastAt, ataxiaTemp.magiKiteCastRoom = clock + 0.1, FIGHT -- the quake's line, in this room
    clock = clock + 2.5
    expect(ataxiaBasher_dangerLevel()).toBe("wait")
    expect(ataxiaTemp.magiKite.phase).toBe("out")
    expect(sentHas("setalias lvmove stand/mountjump e")).toBe(true)
  end)
  it("a re-push of the same room after the cast (a QL) is no new visit: no second AoE", function()
    world()
    cfg.swarm.magiKite = false
    expect(deliver(QUAKE_FILE, QUAKE_LINE)).toBe(true) -- stamps the cast, this room
    cfg.swarm.magiKite = nil
    clock = clock + 0.5
    S.onRoomInfo() -- "You detect nothing here by that name." then QL: gmcp names the same room again
    expect(ataxiaBasher_dangerLevel()).toBe("wait")
    expect(phase()).toBe("out")
    expect(sentHas("setalias lvmove stand/mountjump e")).toBe(true)
  end)
  it("an equilibrium spent with no cast line (a DIAGNOSE) is not the visit's cast: the cast goes", function()
    world()
    bal("1", "0")
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(phase()).toBe("cast")
    expect(sentHas("lvmove")).toBe(false)
  end)
  it("the room's later refusals are quiet: kept for `mnem swarm magikite`, not said every round", function()
    world()
    ataxiaTemp.magiKiteCoolUntil, ataxiaTemp.magiKiteCoolWhy = clock + 9, "a lost step"
    ataxiaBasher_dangerLevel()
    clock = clock + 6
    ataxiaBasher_dangerLevel()
    expect(K.active()).toBe(false)
    expect(echoed("not kiting")).toBe(false)
    expect(has(ataxiaTemp.magiKiteWhyNot, "the kite stopped (a lost step)")).toBe(true)
  end)
end)

-- Out after the quake, next door at 61%, then 79% (D 3609, D 3610), then healed.
local function cycleToNextDoor()
  world()
  ataxiaBasher_dangerLevel()
  deliver(QUAKE_FILE, QUAKE_LINE)
  clock = 1051.7
  enter(NEXT)
  setHp(9127)
  K.step()
  expect(ataxiaTemp.magiKite.phase).toBe("away")
  sent = {}
  clock = clock + 2
end

describe("next door: heal up, then back in by a walk", function()
  it("79% with equilibrium up (D 3610 went back in here): we wait and say why, once", function()
    cycleToNextDoor()
    setHp(11794)
    K.step(); K.step()
    expect(ataxiaTemp.magiKite.phase).toBe("away")
    expect(sentHas("lvmove")).toBe(false)
    local n = 0
    for _, e in ipairs(echoes) do if has(e, "healing up here") then n = n + 1 end end
    expect(n).toBe(1)
  end)
  it("healed up (96%, cured): back in by a WALK, one row and one echo that name what was sent", function()
    cycleToNextDoor()
    setHp(14313)
    rows = {}
    K.step()
    expect(ataxiaTemp.magiKite.phase).toBe("back")
    expect(sentHas("setalias lvmove stand/w")).toBe(true)
    expect(sentHas("mountjump w")).toBe(false)
    expect(rowHas("kite|step w|healed up")).toBe(true)
    expect(echoed("<cyan>w<reset>")).toBe(true)
    expect(echoed("walk w")).toBe(false)
  end)
  it("the bar is returnAt (85%), not recoverAt: 93% and above 1.5 rounds of the blows goes back in", function()
    cycleToNextDoor()
    setHp(13866) -- 93%; 1.5 x 9093 = 13639
    K.step()
    expect(phase()).toBe("back")
  end)
  it("86% and cured, but not above 1.5 rounds of the known blows (13639): we wait, and say so", function()
    cycleToNextDoor()
    setHp(12822)
    K.step()
    expect(phase()).toBe("away")
    expect(echoed("not above 1.5 rounds of the known blows (13639)")).toBe(true)
  end)
  it("still afflicted at 96%: wait (asthma); Poindexter's dizziness is no reason to wait", function()
    cycleToNextDoor()
    setHp(14313)
    ataxia.afflictions = { asthma = true }
    K.step()
    expect(ataxiaTemp.magiKite.phase).toBe("away")
    ataxia.afflictions = { dizziness = true }
    ataxia_permanentAff = function(a) return a == "dizziness" and "Poindexter" or nil end
    K.step()
    ataxia_permanentAff = nil
    expect(ataxiaTemp.magiKite.phase).toBe("back")
  end)
  it("after 60 s, above one round of the known blows (79% = 11794 > 9093): back in", function()
    cycleToNextDoor()
    setHp(11794)
    K.step()
    clock = clock + 61
    K.step()
    expect(phase()).toBe("back")
  end)
  it("after 60 s and still under one round (8200 < 9093): we keep waiting, said once", function()
    cycleToNextDoor()
    setHp(8200)
    K.step()
    clock = clock + 61
    K.step(); K.step()
    expect(K.active()).toBe(true)
    expect(phase()).toBe("away")
    local n = 0
    for _, e in ipairs(echoes) do if has(e, "not above one round of the known blows (9093)") then n = n + 1 end end
    expect(n).toBe(1)
  end)
end)

describe("back in the fight room: the one cast first, then out on its line", function()
  local function arrive()
    cycleToNextDoor()
    setHp(14313)
    K.step()
    clock = clock + 0.2
    enter(FIGHT)
    K.step()
  end
  it("the cast phase on arrival, balance and equilibrium up", function()
    arrive()
    expect(ataxiaTemp.magiKite.phase).toBe("cast")
    expect(ataxiaTemp.magiKiteHold).toBeNil()
    expect(gmcp.Char.Vitals.bal).toBe("1")
  end)
  it("a heal the round wants (D 3612) does not replace the cast: the surge goes", function()
    arrive()
    boilWanted = true
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;elemental surge")
  end)
  it("outside a kite the heal still comes first", function()
    world()
    boilWanted = true
    mnemEvocationEarth = false
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast bloodboil")
  end)
  it("the surge's line steps us out, and the kite stays (a one-cast room at any health)", function()
    arrive()
    clock = clock + 0.1
    K.step() -- the first look in the fight room (the next prompt)
    expect(K.active()).toBe(true) -- 96% and cured: a room that is not one-cast would end the kite here
    expect(deliver(SURGE_FILE, SURGE_LINE)).toBe(true)
    expect(ataxiaTemp.magiKite.phase).toBe("out")
    expect(sentHas("setalias lvmove stand/mountjump e")).toBe(true)
  end)
  it("a denizen shield up in the cast phase: no erode (a second equilibrium), the AoE goes", function()
    arrive()
    ataxiaBasher.shielded = true
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;elemental surge")
  end)
  it("walked in while the list is not this room's yet (a straggler only): the kite does not end", function()
    cycleToNextDoor()
    setHp(14313)
    K.step()
    clock = clock + 0.2
    MAP.current = FIGHT; gmcp.Room.Info.num = FIGHT; S.onRoomInfo()
    ataxia.denizensHere = { ["340001"] = "a phantom grizzly bear" }
    K.step(); K.step()
    expect(K.active()).toBe(true)
    clock = clock + 1.6
    fightRoom()
    K.step()
    expect(K.active()).toBe(true)
    expect(phase()).toBe("cast")
  end)
  it("a cast line before the room's list is in keeps the room's verdict: next door we still heal up", function()
    arrive()
    ataxia.denizensHere = {}
    expect(deliver(SURGE_FILE, SURGE_LINE)).toBe(true)
    expect(phase()).toBe("out")
    expect(ataxiaTemp.magiKite.hot ~= nil).toBe(true)
    expect(ataxiaTemp.magiKite.hotSum).toBe(9093)
  end)
  it("a scald's DIAGNOSE in the cast phase is held: its `cq all` would delete the queued cast", function()
    arrive()
    sent = {}
    local okD, why = ataxiaBasher_cqDiagnose("the scald")
    expect(okD).toBe(false)
    expect(why).toBe("the Magi kite's one cast is due in the fight room")
    expect(sentHas("cq all")).toBe(false)
  end)
  it("SIMULTANEITY's line (also a channel re-open) does not step us out; the Master of Four's does", function()
    arrive()
    expect(deliver(SIM_FILE, SIM_LINE)).toBe(true)
    expect(phase()).toBe("cast")
    expect(deliver(FOUR_FILE, FOUR_LINE)).toBe(true)
    expect(phase()).toBe("out")
  end)
end)

describe("a dizzy throw from the saddle: the same move again, not a 6.3 s tumble", function()
  it("57.67: thrown on the step out; the re-send waits for the balance and is a leap on foot", function()
    cycleToNextDoor()
    setHp(14313); K.step()
    clock = clock + 0.2; enter(FIGHT); K.step()
    deliver(SURGE_FILE, SURGE_LINE)
    expect(sentHas("setalias lvmove stand/mountjump e")).toBe(true) -- still in the saddle
    sent = {}
    -- The game's order (raw rows 142-143): the throw, THEN "You lose purchase", through the real triggers.
    expect(deliver(DIZZY_FILE, THROWN)).toBe(true)
    expect(deliver(DISMOUNT_FILE, PURCHASE)).toBe(true)
    expect(sentHas("setalias lvmove stand/leap e")).toBe(true)
    expect(sentHas("mountjump")).toBe(false)
    expect(sentHas("tumble")).toBe(false)
    expect(ataxiaTemp.magiKite.phase).toBe("out")
  end)
  it("throws again and again: each re-send starts the step's clock again, so no stop deletes it", function()
    cycleToNextDoor()
    setHp(14313); K.step()
    clock = clock + 0.2; enter(FIGHT); K.step()
    deliver(SURGE_FILE, SURGE_LINE)
    ataxiaTemp.mounted = false
    bal("0", "1") -- each throw takes the balance ("Balance used: 2.1s.")
    sent = {}
    for _ = 1, 4 do
      clock = clock + 4
      expect(S.onDizzyFall()).toBe(true)
      K.step()
    end
    expect(K.active()).toBe(true) -- 16 s after the cast line, past K.MOVE_MAX 12
    expect(phase()).toBe("out")
    expect(sentHas("cq all")).toBe(false)
  end)
  it("a move that never started is still re-sent as the tumble (unchanged)", function()
    cycleToNextDoor()
    setHp(14313); K.step()
    clock = clock + 0.2; enter(FIGHT); K.step()
    deliver(SURGE_FILE, SURGE_LINE)
    sent = {}
    S._checkMoveWatch()  -- able now: the watch's 1 s grace starts
    clock = clock + 1.1
    S._checkMoveWatch()  -- still in the fight room: lost, re-sent
    expect(sentHas("setalias lvmove stand/tumble e")).toBe(true)
  end)
  it("the walk back in that did not start is walked again, not tumbled", function()
    cycleToNextDoor()
    setHp(14313); K.step()
    expect(phase()).toBe("back")
    sent = {}
    S._checkMoveWatch()
    clock = clock + 1.1
    S._checkMoveWatch()
    expect(sentHas("setalias lvmove stand/w")).toBe(true)
    expect(sentHas("tumble")).toBe(false)
  end)
  it("the verb back in: a walk on one leg and with `leap off`; the tumble on ice, both legs, or prone on a leg", function()
    world()
    ataxiaTemp.mounted = false
    ataxia.afflictions = { brokenleftleg = true }
    expect((K.backVerb("w"))).toBe("walk")
    ataxia.afflictions = { brokenleftleg = true, prone = true }
    expect((K.backVerb("w"))).toBe("tumble")
    ataxia.afflictions = { brokenleftleg = true, brokenrightleg = true }
    expect((K.backVerb("w"))).toBe("tumble")
    ataxia.afflictions = {}
    cfg.swarm.leap = false
    expect((K.backVerb("w"))).toBe("walk")
    S.icyRooms = { [FIGHT] = true }
    expect((K.backVerb("w"))).toBe("tumble")
    S.icyRooms = nil
  end)
  it("a fall on a watch with no re-send function, or an old one, is not ours to re-send", function()
    world()
    S._moveWatch = { dir = "e", room = FIGHT, sentAt = clock, resends = 0 } -- as restored from disk
    expect(S.onDizzyFall()).toBe(false)
    S._moveWatch = { dir = "e", room = FIGHT, sentAt = clock - 20, resends = 0, resend = function() end }
    expect(S.onDizzyFall()).toBe(false)
    S._moveWatch = nil
  end)
end)

describe("outdoors: the old rule for a room that is not one-cast; above a one-cast room, land healed", function()
  local function upAt(hp)
    world()
    gmcp.Room.Info.details, gmcp.Room.Info.name = {}, "A scorched plain"
    ataxiaBasher_dangerLevel()
    expect(deliver(QUAKE_FILE, QUAKE_LINE)).toBe(true)
    expect(phase()).toBe("up")
    gmcp.Room.Info.name = "Flying above A scorched plain"
    ataxia.denizensHere = {} -- the sky's list
    K.step()
    expect(phase()).toBe("air")
    setHp(hp)
    bal("1", "1")
    clock = clock + 5
    sent = {}
    K.step()
  end
  it("airborne at 60% with equilibrium up 5 s above a one-cast room: still up, no land", function()
    upAt(8945)
    expect(phase()).toBe("air")
    expect(sentExact("land")).toBe(false)
    expect(echoed("a one-cast room is below")).toBe(true)
  end)
  it("healed up (96%): it lands", function()
    upAt(14313)
    expect(sentExact("land")).toBe(true)
    expect(phase()).toBe("down")
  end)
  it("a kite from the escape line in a room that is not one-cast: fly, sip, land as before", function()
    world()
    ataxiaTemp.magiKiteBlows = nil -- nothing known: not a one-cast room
    gmcp.Room.Info.details, gmcp.Room.Info.name = {}, "A scorched plain"
    setHp(4400) -- 29%, under the escape line
    ataxiaBasher_dangerLevel()
    expect(K.active()).toBe(true)
    expect(deliver(QUAKE_FILE, QUAKE_LINE)).toBe(true)
    gmcp.Room.Info.name = "Flying above A scorched plain"
    ataxia.denizensHere = {}
    K.step()
    clock = clock + 5
    sent = {}
    K.step()
    expect(sentExact("land")).toBe(true)
  end)
end)


-- ===========================================================================
-- THE FIX REVIEW OF 2026-12-04 (the coordinator's fixes to 018, basher/002, trigger 335, 004, trigger 014).
-- Game lines: kb/raw/live/fire_elementals_kite_death_2026-12-04.txt unless a comment says otherwise.
-- ===========================================================================
local FIVE_FILE = GEN .. "335_Mob_Razed.lua"
local DEEP_FILE = LEV .. "014_Deepfreeze.lua"
-- kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt row 159 (our erode, 09:40:43.767; the time is the log's)
local ERODE_LINE = "You cast a spell of erosion at an acolyte of Life."
-- No capture of this line exists in kb/raw: the exact line of trigger magi_offense_tracking/014 (type 3, the
-- whole line), so "modelled on" that pattern.
local DEEP_LINE = "You drain the heat from the air around your enemies"
-- Trigger 335 paints and tallies: the pieces it calls that the fixture does not have.
bashConsoleEcho = function() end

local function fiveRoom()
  ataxia.denizensHere = { ["333268"] = "a lesser fire elemental", ["333269"] = "a lesser fire elemental",
    ["333270"] = "a lesser fire elemental", ["333271"] = "a lesser fire elemental",
    ["333272"] = "a lesser fire elemental", ["340001"] = "a phantom grizzly bear", ["340002"] = "a blazing ashbeast" }
end
-- Out after the quake, next door (as cycleToNextDoor), the fight room being five elementals.
local function cycleFive()
  world()
  fiveRoom()
  ataxiaBasher_dangerLevel()
  deliver(QUAKE_FILE, QUAKE_LINE)
  clock = 1051.7
  enter(NEXT)
  setHp(9127)
  K.step()
  expect(phase()).toBe("away")
  sent = {}
  clock = clock + 2
end

describe("fix 1: the heal-up wait has an end (K.healedUp third value `never`)", function()
  it("(a) five elementals, 5 x 3031 = 15155 against 14909: next door the kite stops at once, before any heal", function()
    cycleFive()
    expect(ataxiaTemp.magiKite.hotSum).toBe(15155)
    boilWanted = true -- the Hot Springs heal wants to go: the stop comes BEFORE it
    sent = {}
    K.step()
    expect(K.active()).toBe(false)
    expect(has(ataxiaTemp.magiKiteLastStop, "maximum health")).toBe(true)
    expect(has(ataxiaTemp.magiKiteLastStop, "going back in cannot be made safe by waiting here")).toBe(true)
    expect(sentHas("bloodboil")).toBe(false)
  end)
  it("K.healedUp itself: the sum at or above maxhp is `never` at 0 s waited; one under is not", function()
    world()
    local ok1, _, never1 = K.healedUp({ hotSum = 14909 }, 0)
    expect(ok1).toBe(false)
    expect(never1).toBe(true)
    local _, _, never2 = K.healedUp({ hotSum = 14908 }, 0)
    expect(never2).toBeNil()
  end)
  it("(b) one round under maxhp, health never above it: waiting at 119 s, stopped at 121 s", function()
    cycleToNextDoor()
    setHp(8200) -- under one round (9093) of the 3 x 3031
    K.step()
    local arrived = ataxiaTemp.magiKite.arrivedAt
    clock = arrived + 119
    K.step()
    expect(K.active()).toBe(true)
    expect(phase()).toBe("away")
    clock = arrived + 121
    K.step()
    expect(K.active()).toBe(false)
    expect(has(ataxiaTemp.magiKiteLastStop, "not healed up after 120s")).toBe(true)
  end)

  local function upFive(explorerOn)
    world()
    fiveRoom()
    gmcp.Room.Info.details, gmcp.Room.Info.name = {}, "A scorched plain"
    M.explore.on = explorerOn
    ataxiaBasher_dangerLevel()
    expect(deliver(QUAKE_FILE, QUAKE_LINE)).toBe(true)
    expect(phase()).toBe("up")
    gmcp.Room.Info.name = "Flying above A scorched plain"
    ataxia.denizensHere = {} -- the sky's list
    K.step()
    expect(phase()).toBe("air")
    expect(ataxiaTemp.magiKite.hotSum).toBe(15155)
    setHp(14313)
    bal("1", "1")
    clock = clock + 5
    sent = {}
    K.step()
  end
  it("(c) in the air, explorer on: `never` hands to the hover at once (5 s up, not 60)", function()
    upFive(true)
    expect(K.active()).toBe(false)
    expect(has(ataxiaTemp.magiKiteLastStop, "not healed up in the air")).toBe(true)
    expect(has(ataxiaTemp.magiKiteLastStop, "maximum health")).toBe(true)
    expect(echoed("the hover holds the air")).toBe(true)
    expect(sentExact("land")).toBe(false)
    M.explore.on = false
  end)
  it("(d) in the air, explorer off: stays up, says once how to land by hand", function()
    upFive(false)
    expect(K.active()).toBe(true)
    expect(phase()).toBe("air")
    expect(echoed("Land by hand, or <cyan>mnem swarm magikite off<reset>.")).toBe(true)
    clock = clock + 130
    K.step(); K.step()
    expect(K.active()).toBe(true)
    local n = 0
    for _, e in ipairs(echoes) do if has(e, "mnem swarm magikite off") then n = n + 1 end end
    expect(n).toBe(1)
  end)
end)

describe("fix 2: a shield on our target in the kite's cast phase (basher/002 magiKiteHit)", function()
  local function armed(ids)
    cycleToNextDoor()
    setHp(14313)
    K.step()
    clock = clock + 0.2
    enter(FIGHT)
    K.step()
    expect(phase()).toBe("cast")
    ataxia.denizensHere = ids
    magiKkractle = false -- no surge: the staffcast is the kite's hit (2 denizens, under the 3 of stormhammer)
    ataxiaBasher.shielded = true
  end
  it("two denizens, our target (333268) shielded: the staffcast goes at the other one", function()
    armed({ ["333268"] = "a lesser fire elemental", ["333269"] = "a lesser fire elemental" })
    expect(ataxiaBasher_magiKiteHit("")).toBe("staff cast horripilation at 333269")
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;staff cast horripilation at 333269")
  end)
  it("one denizen, our target, shielded: no kite hit and the reason; the round is the erode", function()
    armed({ ["333268"] = "a lesser fire elemental" })
    local cmd, why = ataxiaBasher_magiKiteHit("")
    expect(cmd).toBe("")
    expect(why).toBe("our target's shield is up and no other denizen is here: the erode goes first")
    local round = ataxiaBasher_magiBashing()
    expect(has(round, "cast erode at 333268")).toBe(true)
    expect(has(round, "staff cast horripilation")).toBe(false)
  end)
  it("no shield: the staffcast still goes at our own target", function()
    armed({ ["333268"] = "a lesser fire elemental", ["333269"] = "a lesser fire elemental" })
    ataxiaBasher.shielded = false
    expect(ataxiaBasher_magiKiteHit("")).toBe("staff cast horripilation at 333268")
  end)
end)

describe("fix 3: our erode's equilibrium in the cast phase is a known spend, not a missed cast line", function()
  local function spend(withLine)
    cycleToNextDoor()
    setHp(14313)
    K.step()
    clock = clock + 0.2
    enter(FIGHT)
    K.step() -- the landing: the cast phase, the settle clock starts
    clock = clock + K.SETTLE + 0.1 -- the list is this room's: the lapse watch runs
    K.step() -- eq up: lastEq "1"
    expect(phase()).toBe("cast")
    bal("1", "0")
    K.step() -- the spend is seen
    clock = clock + 0.1
    if withLine then expect(deliver(FIVE_FILE, ERODE_LINE)).toBe(true) end
    clock = clock + K.CAST_GRACE + 0.5
    K.step()
  end
  it("the erode line seen: no miss counted", function()
    spend(true)
    expect(ataxiaTemp.erodeCastAt ~= nil).toBe(true)
    expect(ataxiaTemp.magiKite.misses).toBe(0)
    expect(echoed("equilibrium spent with no cast line seen")).toBe(false)
  end)
  it("control: the same spend with no line at all is a miss", function()
    spend(false)
    expect(ataxiaTemp.magiKite.misses).toBe(1)
    expect(echoed("equilibrium spent with no cast line seen")).toBe(true)
  end)
end)

describe("fix 4: a new run forgets the blow record", function()
  it("M.onRunStart clears the record: knownBlow is nil", function()
    world()
    expect(K.knownBlow("lesser fire elemental")).toBe(3031)
    -- 004 is not loaded by this file: load it over a snapshot of the module table, call it, put the table back.
    local snap = {}
    for k2, v2 in pairs(M) do snap[k2] = v2 end
    M._auto = function() return false end
    M._startLocal = function() end
    load(SCR .. "mnemosyne/004_Parsers.lua")
    local was = { resetBashingStats = _G.resetBashingStats }
    resetBashingStats = nil
    local okR, errR = pcall(M.onRunStart)
    for k2 in pairs(M) do if snap[k2] == nil then M[k2] = nil end end
    for k2, v2 in pairs(snap) do M[k2] = v2 end
    resetBashingStats = was.resetBashingStats
    assert(okR, errR)
    expect(K.knownBlow("lesser fire elemental")).toBeNil()
    expect(ataxiaTemp.magiKiteBlowNow).toBeNil()
  end)
end)

describe("fix 5: another attack line splits an attack only when two of the kind are here", function()
  it("one elemental, 13:14:58.149: fire 808 (the cloud) then asphyxiation 1771 (the trauma line) is ONE attack of 2579", function()
    world()
    ataxia.denizensHere = { ["333268"] = "a lesser fire elemental" }
    M.run.ripple = 42
    K.noteBlow("lesser fire elemental", 808, "fire", clock, CLOUD)
    K.noteBlow("lesser fire elemental", 1771, "asphyxiation", clock + 0.25, TRAUMA)
    expect(K.knownBlow("lesser fire elemental")).toBe(2579)
    M.run.ripple = 40
  end)
  it("two elementals, the same rows: two attacks, the biggest 1771 (the split stands)", function()
    world()
    ataxia.denizensHere = { ["333268"] = "a lesser fire elemental", ["333269"] = "a lesser fire elemental" }
    M.run.ripple = 42
    K.noteBlow("lesser fire elemental", 808, "fire", clock, CLOUD)
    K.noteBlow("lesser fire elemental", 1771, "asphyxiation", clock + 0.25, TRAUMA)
    expect(K.knownBlow("lesser fire elemental")).toBe(1771)
    M.run.ripple = 40
  end)
end)

describe("fix 6: deepfreeze is a kite cast; a start in a hot room has its blow sum at once", function()
  it("the deepfreeze line stamps the cast (ataxiaTemp.magiKiteCastAt)", function()
    world()
    ataxiaTemp.magiKiteCastAt = nil
    clock = clock + 3
    expect(deliver(DEEP_FILE, DEEP_LINE)).toBe(true)
    expect(ataxiaTemp.magiKiteCastAt).toBe(clock)
  end)
  it("the deepfreeze line in the cast phase steps us out (it is the visit's one cast)", function()
    world()
    ataxiaBasher_dangerLevel()
    expect(phase()).toBe("cast")
    expect(deliver(DEEP_FILE, DEEP_LINE)).toBe(true)
    expect(phase()).toBe("out")
  end)
  it("K.start(hp, nil, sentence) in the known hot room: hotSum is 9093 right away", function()
    world()
    expect(K.start(100, nil, "one cast per visit: modelled sentence")).toBe(true)
    expect(ataxiaTemp.magiKite.hotSum).toBe(9093)
  end)
end)
end)

if K and K.active and K.active() then pcall(K.stop, "test end") end
if S then S._moveWatch, S.icyRooms = nil, nil end
table.contains = realContains
-- Restore every global this file created or replaced.
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
