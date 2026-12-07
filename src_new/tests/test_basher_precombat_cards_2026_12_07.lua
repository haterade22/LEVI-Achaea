--- test_basher_precombat_cards_2026_12_07.lua -- the area card rules ride the round (2026-12-07)
--
-- genrunning/002 ataxiaBasher_preCombatLdeck drew the cards of `ataxiaBasher.ldeckRules` (Maran and Matic
-- in a room of mhun keepers) with `queue add free ldeck draw <card>`. A `free` entry waits for balance
-- and equilibrium (kb/mechanics/balance-and-queueing.md), and the basher's next round sends
-- `queue addclearfull ...`, which clears every queue: the draws were deleted before they ran
-- (.claude/AGENTS.md, "Anything queued that is NOT an attack must hold the dispatcher").
--
-- Now the picks wait on ataxiaTemp and each card is a rider round of its own (basher/001
-- ataxiaBasher_riderRound, the shape of the Nicator card): one queued command, replayed until the
-- card's line confirms it (ataxiaBasher_mnemLdeckConfirm, fed by legenddeck_cards/001 and /006) or
-- 4 s pass; then the next card, then the swing.
--
-- The REAL basher/001 round, basher/010 confirm and genrunning/002 rules run here. Every global this
-- file changes is restored at the end (one shared Lua state).

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local LEVI = "src_new/scripts/levi_ataxia/levi/ataxia/"
local clock = 900000

local ok, err = pcall(function()

getEpoch = function() return clock end
ataxiaEcho = function() end
get_Battlerage = function() end
tAttack = function() return "bash 77001" end
haveDef = function(d) return ataxia.defences[d] and true or false end
ataxia = { settings = { separator = ";" }, vitals = {}, afflictions = {}, defences = {} }
ataxiaBasher = {}
ataxiaTemp = {}
ataxiaTables = {}
battleRage_Timers = {}
target = 77001
gmcp = {
  Room = { Info = { area = "", num = 1234 } },
  Char = { Status = { class = "Serpent", level = "80 " }, Vitals = { maxmp = 6000 } },
  IRE = { Target = { Info = {} } },
}
ldm = nil -- the matchFullName fallback below names the key without the deck manager

for _, f in ipairs({
  "basher/001_Bashing_Functions.lua",
  "basher/010_Mnemosyne_Legend_Deck.lua",
  "genrunning/002_search_targets.lua",
}) do
  local okL, errL = pcall(dofile, LEVI .. f)
  if not okL then error("Failed to load " .. f .. ": " .. tostring(errL)) end
end
ataxiaBasher_bashingFuncs = setmetatable({}, { __index = function() return "tAttack" end })
ataxia_escapeOwnsEq = function() return false end
ataxia_loadCureRound = function() return nil end

local function reset(denizens)
  mock.reset()
  clock = clock + 1000
  ataxia.afflictions = {}
  ataxia.defences = {}
  ataxia.vitals = { bal = true, eq = true, mp = 5000, hpp = 100 }
  ataxia.denizensHere = denizens
  ataxia.mnemosyne = { _denizenCount = function() return 0 end, run = {}, map = {} }
  ataxiaTemp = {}
  ataxiaBasher.enabled = true
  ataxiaBasher.inMnemosyne = false
  ataxiaBasher.shielded = false
  ataxiaBasher.nicator = nil
  ataxiaBasher.ldeckDrawnRoom = nil
  gmcp.Room.Info.num = 1234
  target, secondTarget = 77001, nil
end

local function round()
  mock.sent_commands = {}
  ataxiaBasher_assembleAttack()
  return table.concat(mock.sent_commands, " | ")
end

local SWING = "queue addclearfull freestand stand | bash 77001"
local KNIGHTS = { [101] = "a mhun knight", [102] = "a mhun knight", [103] = "a mhun knight" }
local KEEPERS = { [201] = "an elite mhun keeper", [202] = "an elite mhun keeper", [203] = "an elite mhun keeper" }

describe("the area card rules: each card is its own round, until its line", function()
  it("sends nothing on the free queue, where the next round would delete it", function()
    reset(KNIGHTS)
    expect(ataxiaBasher_preCombatLdeck()).toBeTrue()
    expect(#mock.sent_commands).toBe(0)
  end)

  it("Maran goes as the round, is replayed until its line, then the swing", function()
    reset(KNIGHTS)
    ataxiaBasher_preCombatLdeck()
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    clock = clock + 0.3
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran") -- the replay: not run yet
    ataxiaBasher_mnemLdeckConfirm("Maran") -- what the draw line and the charge line call
    expect(round()).toBe(SWING)
  end)

  it("two cards: Maran, then Matic, then the swing", function()
    reset(KEEPERS)
    ataxiaBasher_preCombatLdeck()
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    ataxiaBasher_mnemLdeckConfirm("Maran")
    clock = clock + 2.6
    expect(round()).toBe("queue addclearfull freestand ldeck draw matic")
    ataxiaBasher_mnemLdeckConfirm("Matic")
    expect(round()).toBe(SWING)
  end)

  it("a card with no line in 4 s is given up, and the swing goes", function()
    reset(KNIGHTS)
    ataxiaBasher_preCombatLdeck()
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    clock = clock + 3.9
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    clock = clock + 0.2
    expect(round()).toBe(SWING)
  end)

  it("the refusal (no charge) ends the card as well", function()
    reset(KNIGHTS)
    ataxiaBasher_preCombatLdeck()
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    ataxiaBasher_mnemLdeckRejected("Maran") -- legenddeck_cards/008: "... currently lacks the power ..."
    expect(round()).toBe(SWING)
  end)

  it("a new room drops the picks of the old one", function()
    reset(KNIGHTS)
    ataxiaBasher_preCombatLdeck()
    gmcp.Room.Info.num = 1235
    expect(round()).toBe(SWING)
  end)

  it("once per room: a second call in the same room picks nothing", function()
    reset(KNIGHTS)
    ataxiaBasher_preCombatLdeck()
    ataxiaBasher_mnemLdeckConfirm("Maran")
    expect(ataxiaBasher_preCombatLdeck()).toBeFalse()
    expect(round()).toBe(SWING)
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
mock.reset()
if not ok then error(err, 0) end
