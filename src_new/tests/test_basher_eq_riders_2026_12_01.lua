--- test_basher_eq_riders_2026_12_01.lua -- a rider is not free: it is its own round (v4.7.553)
--
-- The maintainer, 2026-12-01: "yes fix the riders too". The legend deck card, the Nicator card,
-- Death Stare, the belch and the soulstorm rode IN FRONT of the class swing in one `;` chain, on the
-- note "3s of eq rides free beside every balance swing". The game holds a balance swing behind an
-- equilibrium action ("You must regain equilibrium first.", kb/raw/logs/ours/
-- 2026-11-03_081009_Froedine.log:428-433) and an equilibrium action behind a balance swing ("You must
-- regain balance first.", kb/raw/logs/ours/2026-11-02_122916_Antoninus.log:2685-2686), so no order is
-- free. Since v4.7.553 each rider is the round, alone and replayed until its line; the swing follows.
--
-- These tests run the real basher/001 round (ataxiaBasher_assembleAttack) and the real basher/014
-- riders. Files share ONE Lua state: every global replaced here is restored at the end.

local mock = require("mock_mudlet")

-- Every name replaced below, restored at the end even when it was nil (pairs() skips a nil value,
-- so the names are listed, not the table walked).
local NAMES = {
  "target", "secondTarget", "ataxia", "ataxiaBasher", "ataxiaTemp", "ataxiaTables", "gmcp", "getEpoch",
  "mnemDeathStare", "mnemDeadBreath", "mnemDeathtempest", "ataxia_escapeOwnsEq", "ataxiaBasher_mnemLdeck",
  "ataxia_loadCureRound", "ataxiaBasher_bashingFuncs", "tAttack", "get_Battlerage", "ataxiaEcho", "haveDef",
  "battleRage_Timers", "ataxia_paused",
}
local saved = {
  target = target, secondTarget = secondTarget, ataxia = ataxia, ataxiaBasher = ataxiaBasher,
  ataxiaTemp = ataxiaTemp, ataxiaTables = ataxiaTables, gmcp = gmcp, getEpoch = getEpoch,
  mnemDeathStare = mnemDeathStare, mnemDeadBreath = mnemDeadBreath, mnemDeathtempest = mnemDeathtempest,
  ataxia_escapeOwnsEq = ataxia_escapeOwnsEq, ataxiaBasher_mnemLdeck = ataxiaBasher_mnemLdeck,
  ataxia_loadCureRound = ataxia_loadCureRound, ataxiaBasher_bashingFuncs = ataxiaBasher_bashingFuncs,
  tAttack = tAttack, get_Battlerage = get_Battlerage, ataxiaEcho = ataxiaEcho, haveDef = haveDef,
  battleRage_Timers = battleRage_Timers, ataxia_paused = ataxia_paused,
}

local clock = 900000
getEpoch = function() return clock end
function ataxiaEcho() end
function get_Battlerage() end
function tAttack() return "bash 77001" end
function haveDef(d) return ataxia.defences[d] and true or false end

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

for _, f in ipairs({
  "src_new/scripts/levi_ataxia/levi/ataxia/basher/001_Bashing_Functions.lua",
  "src_new/scripts/levi_ataxia/levi/ataxia/basher/014_Dead_Breath.lua",
}) do
  local ok, err = pcall(dofile, f)
  if not ok then error("Failed to load " .. f .. ": " .. tostring(err)) end
end
ataxiaBasher_bashingFuncs = setmetatable({}, { __index = function() return "tAttack" end })

local escapeOwns = nil -- nil, or the kind ("pull") an escape holds the equilibrium for
function ataxia_escapeOwnsEq() if escapeOwns then return true, "test escape", escapeOwns end return false end
local card = nil       -- the legend deck's pick, as basher/010 returns it
function ataxiaBasher_mnemLdeck(sp) return card and (card .. sp) or "" end
local cure = nil       -- the class cure's command, as can(x)/003 returns it
function ataxia_loadCureRound() return cure end

local denizens = 2
local function reset()
  mock.reset()
  clock = clock + 1000
  target = 77001
  secondTarget = nil -- no resistance recon
  card, cure, escapeOwns, denizens = nil, nil, nil, 2
  mnemDeathStare, mnemDeadBreath, mnemDeathtempest = false, false, false
  ataxia.afflictions = {}
  ataxia.defences = {}
  ataxia.vitals = { bal = true, eq = true, mp = 5000, hpp = 100 }
  ataxia.settings = { separator = ";" }
  ataxiaTemp = {}
  ataxiaTables = {}
  ataxiaBasher.enabled = true
  ataxiaBasher.inMnemosyne = true
  ataxiaBasher.shielded = false
  ataxiaBasher.nicator = nil
  ataxia.mnemosyne = {
    _denizenCount = function() return denizens end,
    run = { ripple = 3 }, map = { _ripple = 3 },
  }
  gmcp.Room.Info.num = 1234
end

local function round()
  mock.sent_commands = {}
  ataxiaBasher_assembleAttack()
  return table.concat(mock.sent_commands, " | ")
end

-- The mock splits `;` as Mudlet does: the swing round is two sends, a rider round is one.
local SWING = "queue addclearfull freestand stand | bash 77001"

describe("the Maran barrier outside the tower", function()
  it("is drawn at low health without a charge count, and not again within 65 s", function()
    reset()
    ataxiaBasher.inMnemosyne = false
    ataxia.vitals.hpp = 20
    expect(round()).toBe("cq all | ldeck draw maran")
    clock = clock + 64
    expect(round()).toBe(SWING)
    clock = clock + 2
    expect(round()).toBe("cq all | ldeck draw maran")
  end)
end)

describe("each rider is the round, alone; the swing follows (v4.7.553)", function()
  it("no rider: the round is the swing", function()
    reset()
    expect(round()).toBe(SWING)
  end)

  it("the belch: its own queued command, replayed until its line, then the swing", function()
    reset()
    mnemDeadBreath = true
    expect(round()).toBe("queue addclearfull freestand belch")      -- no swing behind it
    clock = clock + 0.3
    expect(round()).toBe("queue addclearfull freestand belch")      -- the replay: not run yet
    ataxiaBasher_belchLanded(true)
    expect(round()).toBe(SWING)
  end)

  it("the soulstorm: its own round after the belch's, once per soul", function()
    reset()
    mnemDeadBreath, mnemDeathtempest = true, true
    expect(round()).toBe("queue addclearfull freestand belch")
    ataxiaBasher_belchLanded(true)
    expect(round()).toBe("queue addclearfull freestand soulstorm 77001")
    ataxiaBasher_soulstormLanded()
    expect(round()).toBe(SWING)
  end)

  it("Death Stare: its own round on a crowd, replayed until the kill line", function()
    reset()
    mnemDeathStare = true
    expect(round()).toBe("queue addclearfull freestand consider 77001")
    clock = clock + 0.3
    expect(round()).toBe("queue addclearfull freestand consider 77001")
    ataxiaBasher_deathStareConfirm()
    expect(round()).toBe(SWING)
  end)

  it("one rider per round, in order: card, Death Stare, belch, soulstorm", function()
    reset()
    card, mnemDeathStare, mnemDeadBreath, mnemDeathtempest = "legenddeck draw matic", true, true, true
    expect(round()).toBe("queue addclearfull freestand legenddeck draw matic")
    card = nil
    expect(round()).toBe("queue addclearfull freestand consider 77001")
    ataxiaBasher_deathStareConfirm()
    expect(round()).toBe("queue addclearfull freestand belch")
    ataxiaBasher_belchLanded(true)
    expect(round()).toBe("queue addclearfull freestand soulstorm 77001")
    ataxiaBasher_soulstormLanded()
    expect(round()).toBe(SWING)
  end)

  it("the card no longer rides the class cure: it goes first, alone, then the cure", function()
    reset()
    card, cure = "legenddeck draw maran", "shrugging"
    expect(round()).toBe("queue addclearfull freestand legenddeck draw maran")
    card = nil
    expect(round()).toBe("queue addclearfull freestand stand | shrugging")
  end)

  it("the Nicator card: its own round until the defence, bounded by 4 s, then 30 s of rest", function()
    reset()
    ataxiaBasher.nicator = true
    expect(round()).toBe("queue addclearfull freestand legenddeck draw nicator")
    clock = clock + 1
    expect(round()).toBe("queue addclearfull freestand legenddeck draw nicator")
    clock = clock + 4                     -- no defence line: an empty deck must not hold the swing
    expect(round()).toBe(SWING)
    clock = clock + 30
    expect(round()).toBe("queue addclearfull freestand legenddeck draw nicator")
    ataxia.defences.nicatorlegend = true
    expect(round()).toBe(SWING)
  end)
end)

describe("no rider round while the gate is shut", function()
  it("an escape that owns the equilibrium (a pull): the swing goes, and the riders are not even asked", function()
    reset()
    mnemDeathStare, mnemDeadBreath = true, true
    escapeOwns = "pull"
    expect(round()).toBe(SWING)
    expect(ataxiaTemp.deathStareTries or 0).toBe(0) -- no try of the ripple's one kill was spent
    expect(ataxiaTemp.belchAt).toBeNil()
    escapeOwns = nil
    expect(round()).toBe("queue addclearfull freestand consider 77001")
  end)

  it("a card that cannot go does not ride the class cure either", function()
    reset()
    card, cure, escapeOwns = "legenddeck draw maran", "shrugging", "pull"
    expect(round()).toBe("queue addclearfull freestand stand | shrugging")
  end)

  it("prone: a freestand entry would wait for good, so the swing round (with its stand) goes", function()
    reset()
    mnemDeadBreath = true
    ataxia.afflictions.prone = true
    expect(round()).toBe(SWING)
    ataxia.afflictions.prone = nil
    expect(round()).toBe("queue addclearfull freestand belch")
  end)
end)

describe("the decision log names the rider round and its cost", function()
  it("the pick says the swing waits for it", function()
    local src = assert(io.open("src_new/scripts/levi_ataxia/levi/ataxia/basher/001_Bashing_Functions.lua")):read("*a")
    expect(src:find("its own round, at %s; the swing waits for it", 1, true) ~= nil).toBeTrue()
    -- and no rider is concatenated in front of the class swing any more
    expect(src:find("stareCmd..belchCmd", 1, true)).toBeNil()
    expect(src:find('"legenddeck draw nicator"..sp', 1, true)).toBeNil()
  end)
end)

-- Restore shared state for whoever runs after us.
pcall(function()
  for _, k in ipairs(NAMES) do _G[k] = saved[k] end
end)
