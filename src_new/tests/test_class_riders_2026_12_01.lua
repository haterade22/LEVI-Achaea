--- test_class_riders_2026_12_01.lua -- three open rider items after v4.7.553 (the maintainer, 2026-12-01)
--
-- 1. The Infernal's Winter's Heart DEEPFREEZE left the class round: it is its own rider round from the
--    assembler (basher/001), replayed until our equilibrium falls (the landing: no first-person line is
--    captured), bounded at 4 s, then held 6 s so the swing has the next recovery.
-- 2. The Depthswalker's Timequake DISTORTION is cast BOOSTED (AB 2426: "boosting this ability removes
--    the eq cost"), unless `ataxiaBasher.dwDistortBoost` is false.
-- 3. A CLASS RIDER does not delay a pull's step out: while `ataxia_escapeOwnsEq(true)` says an escape
--    owns the equilibrium, every equilibrium (or balance) rider inside a class round stands down and the
--    swing is unchanged (basher/001 ataxiaBasher_classRiderHeld). With no escape the rounds are as before.
--
-- REAL code: basher/001 (ataxiaBasher_assembleAttack, the rider gate and round), basher/002 (every class
-- round), basher/014 (loaded by its neighbours; not needed here). One shared Lua state: every global
-- present before this file is restored at the end, and every global it created is removed.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local ok, err = pcall(function()

local clock = 800000
getEpoch = function() return clock end
function ataxiaEcho() end
function get_Battlerage() end
function tAttack() return "bash 42" end
function haveDef(d) return ataxia.defences[d] and true or false end
tempTimer = function() return 1 end
killTimer = function() end
ataxiaWhy = nil

ataxia = { settings = { separator = ";" }, vitals = {}, afflictions = {}, defences = {} }
ataxiaBasher = {}
ataxiaTemp = {}
ataxiaTables = {}
battleRage_Timers = {}
target = 42
gmcp = {
  Room = { Info = { area = "", num = 1234 } },
  Char = { Status = { class = "Infernal", level = "80 " }, Vitals = { maxmp = 6000, eq = "1", bal = "1", ep = 100, maxep = 100 } },
  IRE = { Target = { Info = { hpperc = "100" } } },
}

for _, f in ipairs({
  "src_new/scripts/levi_ataxia/levi/ataxia/basher/001_Bashing_Functions.lua",
  "src_new/scripts/levi_ataxia/levi/ataxia/basher/002_Class_Bashing.lua",
}) do
  local okL, errL = pcall(dofile, f)
  if not okL then error("Failed to load " .. f .. ": " .. tostring(errL)) end
end
-- The class swing in the assembler tests is a stand-in; the class rounds are called directly below.
ataxiaBasher_bashingFuncs = setmetatable({}, { __index = function() return "tAttack" end })
function ataxiaBasher_assembleBattlerage() return "" end

local escapeOwns = nil -- nil, or the kind ("pull") an escape holds the equilibrium for
function ataxia_escapeOwnsEq() if escapeOwns then return true, "test escape", escapeOwns end return false end
ataxiaBasher_mnemLdeck, ataxia_loadCureRound = nil, nil

local denizens = 3
local function reset(class)
  mock.reset()
  clock = clock + 1000
  target = 42
  secondTarget = nil
  escapeOwns, denizens = nil, 3
  mnemDeathStare, mnemDeadBreath, mnemDeathtempest, mnemWintersHeart = false, false, false, false
  ataxia.afflictions = {}
  ataxia.defences = {}
  ataxia.vitals = { bal = true, eq = true, mp = 5000, maxmp = 6000, hpp = 100, hp = 5000, maxhp = 5000,
    rage = 0, knight = "Dual Cutting", wpp = 100 }
  ataxia.settings = { separator = ";" }
  ataxiaTemp = {}
  ataxiaTables = {}
  ataxiaBasher = { enabled = true, inMnemosyne = true, shielded = false, rageraze = false,
    battlerage = setmetatable({}, { __index = function() return { raze = "raze 42", small = "", large = "" } end }) }
  ataxia.mnemosyne = {
    _denizenCount = function() return denizens end,
    run = { ripple = 3 }, map = { _ripple = 3 },
  }
  gmcp.Room.Info.num = 1234
  gmcp.Char.Status.class = class or "Infernal"
  gmcp.Char.Vitals = { maxmp = 6000, eq = "1", bal = "1", ep = 100, maxep = 100 }
end

local function round()
  mock.sent_commands = {}
  ataxiaBasher_assembleAttack()
  return table.concat(mock.sent_commands, " | ")
end
local SWING = "queue addclearfull freestand stand | bash 42"
local FREEZE = "queue addclearfull freestand cast deepfreeze"

-- ---------------------------------------------------------------------------------------------
describe("FIX 1: the Infernal's deepfreeze is its own rider round", function()
  it("the Infernal round itself no longer carries deepfreeze", function()
    reset()
    mnemWintersHeart = true
    local cmd = ataxiaBasher_infernalBashing()
    expect(cmd:find("deepfreeze", 1, true)).toBeNil()
    expect(cmd:find("dsl 42", 1, true) ~= nil).toBeTrue()
  end)

  it("sends deepfreeze alone, replays it while it waits, and ends on the fall of our equilibrium", function()
    reset()
    mnemWintersHeart = true
    expect(round()).toBe(FREEZE)
    clock = clock + 0.3
    expect(round()).toBe(FREEZE)              -- the replay: the rebuild's addclearfull wiped the last one
    clock = clock + 1
    expect(round()).toBe(FREEZE)
    gmcp.Char.Vitals.eq = "0"                  -- the cast ran: our equilibrium fell
    expect(round()).toBe(SWING)                -- landed: the swing round, no second cast
    gmcp.Char.Vitals.eq = "1"
    clock = clock + 3.5
    expect(round()).toBe(SWING)                -- the gap: the swing has the next recovery
    clock = clock + 3
    expect(round()).toBe(FREEZE)               -- the gap is over: one deepfreeze, then a swing, again
  end)

  it("a cast that never shows a landing is dropped after 4 s, then the gap holds", function()
    reset()
    mnemWintersHeart = true
    expect(round()).toBe(FREEZE)
    clock = clock + 3.9
    expect(round()).toBe(FREEZE)
    clock = clock + 0.2
    expect(round()).toBe(SWING)                -- the bound
    clock = clock + 5
    expect(round()).toBe(SWING)                -- still the gap (6 s from the bound)
    clock = clock + 1.1
    expect(round()).toBe(FREEZE)
  end)

  it("refuses under 2 denizens, on a shielded denizen, and while our equilibrium is down", function()
    reset()
    mnemWintersHeart = true
    denizens = 1
    expect(round()).toBe(SWING)
    denizens = 3
    ataxiaBasher.shielded = true
    expect(round()).toBe(SWING)
    ataxiaBasher.shielded = false
    gmcp.Char.Vitals.eq = "0"
    expect(round()).toBe(SWING)                -- the landing is read off the fall, so it starts with eq up
    expect(ataxiaTemp.deepfreezePendingAt).toBeNil()
    gmcp.Char.Vitals.eq = "1"
    expect(round()).toBe(FREEZE)
  end)

  it("a crowd that thins while it waits ends the replay", function()
    reset()
    mnemWintersHeart = true
    expect(round()).toBe(FREEZE)
    denizens = 1
    expect(round()).toBe(SWING)
    expect(ataxiaTemp.deepfreezePendingAt).toBeNil()
  end)

  it("not without the boon, not for another class, not while an escape owns the equilibrium", function()
    reset()
    expect(round()).toBe(SWING)
    reset("Serpent")
    mnemWintersHeart = true
    expect(round()).toBe(SWING)
    reset()
    mnemWintersHeart = true
    escapeOwns = "pull"
    expect(round()).toBe(SWING)
    expect(ataxiaTemp.deepfreezePendingAt).toBeNil()
    escapeOwns = nil
    expect(round()).toBe(FREEZE)
  end)

  it("Magi keeps its own deepfreeze pick (the helper is unchanged)", function()
    reset("Magi")
    mnemWintersHeart = true
    expect(ataxiaBasher_winterDeepfreeze(";")).toBe("cast deepfreeze;")
    expect(ataxiaBasher_deepfreezeRider(";", "Magi")).toBe("")
  end)
end)

-- ---------------------------------------------------------------------------------------------
describe("FIX 2: the Timequake distortion is boosted", function()
  local function dw()
    reset("Depthswalker")
    dwTimequake, dwFlashforward = true, false
    ataxiaTables.depthswalker = { age = 0 }
    ataxiaBasher.dwKeepers = false
  end

  it("sends `chrono distortion boost` by default (an unset save)", function()
    dw()
    expect(ataxiaBasher_dwTimequake(";")).toBe("chrono distortion boost;")
  end)

  it("sends it plain when dwDistortBoost is false", function()
    dw()
    ataxiaBasher.dwDistortBoost = false
    expect(ataxiaBasher_dwTimequake(";")).toBe("chrono distortion;")
  end)

  it("a boosted distortion spends no equilibrium, so it still goes while an escape owns it; a plain one does not", function()
    dw()
    escapeOwns = "pull"
    expect(ataxiaBasher_depthswalkerBashing()).toBe("chrono distortion boost;shadow reap 42")
    dw()
    ataxiaBasher.dwDistortBoost = false
    escapeOwns = "pull"
    expect(ataxiaBasher_depthswalkerBashing()).toBe("shadow reap 42")
    expect(ataxiaTemp.dwDistortRoom).toBeNil()  -- not even asked: no once-per-room stamp spent
    escapeOwns = nil
    expect(ataxiaBasher_depthswalkerBashing()).toBe("chrono distortion;shadow reap 42")
  end)
end)

-- ---------------------------------------------------------------------------------------------
-- FIX 3. Each case builds its round twice from the same state: with no escape (the rider is there) and
-- with an escape that owns the equilibrium (the rider is gone and the rest of the round is unchanged).
local function without(s, part)
  local i, j = s:find(part, 1, true)
  if not i then return s end
  return s:sub(1, i - 1) .. s:sub(j + 1)
end

local function heldCase(setup, fn, rider)
  setup()
  escapeOwns = nil
  local free = fn()
  setup()
  escapeOwns = "pull"
  local held = fn()
  escapeOwns = nil
  expect(free:find(rider, 1, true) ~= nil).toBeTrue()
  expect(held:find(rider, 1, true)).toBeNil()
  expect(held).toBe(without(free, rider))
  return free, held
end

describe("FIX 3: a class rider stands down while an escape owns the equilibrium", function()
  it("the helper: the reason while an escape owns it, nil otherwise", function()
    reset()
    expect(ataxiaBasher_classRiderHeld()).toBeNil()
    escapeOwns = "pull"
    expect(ataxiaBasher_classRiderHeld()).toBe("the escape owns the equilibrium: test escape")
  end)

  it("Infernal: deathaura and fury", function()
    local function s() reset(); infNecroticAura, infFuryOfAges = true, true end
    heldCase(s, ataxiaBasher_infernalBashing, "deathaura;fury on;")
    infNecroticAura, infFuryOfAges = false, false
  end)

  it("Infernal: quash on a shielded round (the raze still strips it)", function()
    local function s() reset(); ataxiaBasher.shielded = true end
    heldCase(s, ataxiaBasher_infernalBashing, "quash 42;")
  end)

  it("Apostate: deathaura", function()
    local function s() reset("Apostate"); infNecroticAura = true end
    heldCase(s, ataxiaBasher_apostateBashing, "deathaura;")
    infNecroticAura = false
  end)

  it("Alchemist: the wrack behind the educe", function()
    local function s() reset("Alchemist"); mnemPavonian = true end
    heldCase(s, ataxiaBasher_alchemistBashing, ";wrack 42 paralysis")
    mnemPavonian = false
  end)

  it("Bard: the shield punctuate in front of the flick", function()
    local function s() reset("Bard"); ataxiaBasher.shielded = true; ataxia.bardStuff = {} end
    heldCase(s, ataxiaBasher_bardBashing, "wield right rapier;wield left shield;blade punctuate 42 paean;")
  end)

  it("Jester: the joke on an unshielded round", function()
    local function s() reset("Jester"); mnemToughCrowd = true end
    heldCase(s, ataxiaBasher_jesterBashing, "badjoke;")
    mnemToughCrowd = false
  end)

  it("Depthswalker: chrono blur", function()
    local function s()
      reset("Depthswalker"); dwFlashforward, dwTimequake = true, false
      ataxiaTables.depthswalker = { age = 0 }; ataxiaBasher.dwKeepers = false
    end
    heldCase(s, ataxiaBasher_depthswalkerBashing, "chrono blur;")
    dwFlashforward = false
  end)

  it("Monk (Tekura): Kai Choke in front of the combo", function()
    local function s()
      reset("Monk"); mnemKaiUnleashed = true
      ataxia.vitals.stance = "Dragon"; ataxiaBasher.monkMindCrush = "off"
    end
    heldCase(s, ataxiaBasher_monkBashing2, "kai choke 42; ")
    mnemKaiUnleashed = false
  end)

  it("Monk (Shikudo Rain): Kai Choke in front of the combo", function()
    local function s()
      reset("Monk"); mnemKaiUnleashed = true
      ataxia.vitals.stance = nil; ataxia.vitals.form = "Rain"; ataxia.vitals.kata = 0
      ataxiaBasher.monkMindCrush = "off"
    end
    heldCase(s, ataxiaBasher_monkBashing2, "kai choke 42; ")
    mnemKaiUnleashed = false
  end)

  it("Psion: the transcend keeper", function()
    local function s() reset("Psion"); ataxia.defences.secondskin = true end
    heldCase(s, ataxiaBasher_psionBashing, "psi transcend;")
  end)

  it("Runewarden: uruz in a crowd", function()
    local function s() reset("Runewarden") end
    heldCase(s, ataxiaBasher_runewardenBashing, "sketch uruz on ground;")
  end)

  it("Priest: angel power behind the smite", function()
    local function s() reset("Priest"); empathyTick = 2 end
    heldCase(s, ataxiaBasher_priestBashing, ";angel power")
    empathyTick = nil
  end)

  it("Serpent: the Searing Light lightwall in front of the garrote", function()
    local function s()
      reset("Serpent"); mnemSearingLight = true
      ataxia.mnemosyne.map = { _ripple = 3, current = 7, rooms = { [7] = { exits = { north = 8 } } },
        OFFSETS = { north = true }, normDir = function(d) return d end, shortDir = function() return "n" end }
    end
    heldCase(s, ataxiaBasher_serpentBashing, "conjure lightwall n;")
    mnemSearingLight = false
  end)

  it("Blademaster: the shin storm in front of the slash", function()
    local function s()
      reset("Blademaster"); mnemDivineThunder = true
      blademaster = { getShin = function() return 50 end }
    end
    heldCase(s, ataxiaBasher_blademasterBashing, "shin thunderstorm;")
    mnemDivineThunder = false
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
