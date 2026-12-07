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
-- The review of 2026-12-07 (docs/reviews/rca-card-faults-2026-12-07.md): the rules are a default of every
-- install, so a player without the card or without a deck had each card replayed for 4 s with no answer
-- (8.4 s with no swing and no class cure in a keeper room). Now: a card with 0 charges is skipped; one
-- silent hold gives that card up for the session and ends the room's list; a hold ends when our balance
-- falls after the pick (the draw ran); the area card waits behind an owed class cure; a confirmed Maran
-- stamps the emergency Maran's 65 s gap (ataxiaTemp.maranAt).
--
-- The REAL basher/001 round, basher/010 confirm, genrunning/002 rules and the REAL deck manager
-- (legend_deck/001-003) run here. Every global this file changes is restored at the end (one shared Lua state).

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local LEVI = "src_new/scripts/levi_ataxia/levi/ataxia/"
local clock = 900000
local echoes = {}

local ok, err = pcall(function()

getEpoch = function() return clock end
ataxiaEcho = function(t) echoes[#echoes + 1] = tostring(t) end
leviEcho = function(_, t) echoes[#echoes + 1] = tostring(t) end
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
-- The real deck manager (R5 of the review: with ldm = nil its matchFullName path never ran).
ldm = nil
for _, f in ipairs({ "001_Legend_Deck_Init", "002_Legend_Deck_DB", "003_Legend_Deck_Functions" }) do
  local okL, errL = pcall(dofile, LEVI .. "legend_deck/" .. f .. ".lua")
  if not okL then error("failed to load " .. f .. ": " .. tostring(errL)) end
end
ldm.save = function() end -- 004 writes a file; nothing here may touch the disk
ldm.config.echoDraws = false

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
  echoes = {}
  ldm.deck = {}
  ldm.initDeck() -- every card at its max, as on a deck never LDECK LISTed
  ataxia_loadCureRound = function() return nil end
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

describe("the review of 2026-12-07: a deck that does not answer, or has no charge", function()
  it("R1: the game never answers: the swing within 4.5 s, and the next room draws no Maran", function()
    reset(KEEPERS)
    ataxiaBasher_preCombatLdeck()
    local t0 = clock
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    clock = t0 + 2.0
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    clock = t0 + 4.1 -- the hold ran out with our balance up all the time: no draw ran
    expect(round()).toBe(SWING)
    expect(#echoes).toBe(1)
    expect(echoes[1]:find("Maran", 1, true) ~= nil).toBeTrue()
    clock = t0 + 4.4
    expect(round()).toBe(SWING)
    expect(#echoes).toBe(1) -- said once
    -- The next keeper room: Maran is given up for the session, Matic gets its one try.
    gmcp.Room.Info.num = 1235
    ataxia.denizensHere = { [301] = "an elite mhun keeper", [302] = "an elite mhun keeper", [303] = "an elite mhun keeper" }
    expect(ataxiaBasher_preCombatLdeck()).toBeTrue()
    expect(round()).toBe("queue addclearfull freestand ldeck draw matic")
    clock = clock + 4.1
    expect(round()).toBe(SWING)
    expect(#echoes).toBe(2)
    -- A third keeper room: both given up, nothing to draw.
    gmcp.Room.Info.num = 1236
    expect(ataxiaBasher_preCombatLdeck()).toBeFalse()
    expect(round()).toBe(SWING)
  end)

  it("R1: a card at 0 charges sends no draw", function()
    reset(KNIGHTS)
    ldm.deck.Maran.charges = 0
    ataxiaBasher_preCombatLdeck()
    expect(round()).toBe(SWING)
  end)

  it("R1: without the deck manager no area card is drawn (unknown charges never authorise a draw)", function()
    reset(KNIGHTS)
    local saved = ldm
    ldm = nil
    ataxiaBasher_preCombatLdeck()
    local r = round()
    ldm = saved
    expect(r).toBe(SWING)
  end)

  it("R1: an owed class cure goes first; the area card's hold starts only after it", function()
    reset(KNIGHTS)
    local owed = true
    ataxia_loadCureRound = function() if owed then return "fitness" end return nil end
    ataxiaBasher_preCombatLdeck()
    expect(round()).toBe("queue addclearfull freestand stand | fitness")
    clock = clock + 5 -- the cure took longer than the card's hold
    expect(round()).toBe("queue addclearfull freestand stand | fitness")
    owed = false -- the cure's use line
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    expect(#echoes).toBe(0)
  end)

  it("R4: the draw spent our balance: the hold ends, the next card goes, nothing is given up", function()
    reset(KEEPERS)
    ataxiaBasher_preCombatLdeck()
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    ataxia.vitals.bal = false -- the draw ran (no line we know): balance used
    clock = clock + 0.3
    expect(round()).toBe("queue addclearfull freestand ldeck draw matic")
    clock = clock + 2.3
    ataxia.vitals.bal = true -- balance back: the queue runs Matic
    expect(round()).toBe("queue addclearfull freestand ldeck draw matic")
    ataxia.vitals.bal = false
    clock = clock + 0.3
    expect(round()).toBe(SWING)
    expect(#echoes).toBe(0)
    -- Not given up: the next knight room draws Maran again.
    ataxia.vitals.bal = true
    gmcp.Room.Info.num = 1235
    expect(ataxiaBasher_preCombatLdeck()).toBeTrue()
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
  end)

  it("R6: a confirmed area Maran holds the emergency Maran off for its 65 s", function()
    reset(KNIGHTS)
    ataxiaBasher_preCombatLdeck()
    expect(round()).toBe("queue addclearfull freestand ldeck draw maran")
    ataxiaBasher_mnemLdeckConfirm("Maran")
    expect(ataxiaTemp.maranAt).toBe(clock)
    clock = clock + 10
    ataxia.vitals.hpp = 20 -- under the emergency threshold (25)
    expect(round()).toBe(SWING)
    clock = clock + 56 -- 66 s after the barrier: the emergency may draw again
    expect(round()).toBe("cq all | ldeck draw maran")
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
mock.reset()
if not ok then error(err, 0) end
