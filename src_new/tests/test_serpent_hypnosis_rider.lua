--- test_serpent_hypnosis_rider.lua -- the hypnosis chain that rides on zz and vv (v4.7.563)
---
--- Classlead finding "serpent-hypnosis-in-every-mode": the enemy Serpents of the 2026-11-01 duels give HYPNOTISE,
--- SUGGEST, SEAL and SNAP beside their DSTABs (18 SNAPs), and our zz and vv gave none. Builds whole rounds with the REAL
--- offence (serpent/002) on the REAL tracker (017, 007, 008), and answers each step with the game's line through the
--- trigger that 002 registers. Every global that the loaded files create or change is restored at the end.

local mock = require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end
local savedContains = table.contains

for _, k in ipairs({ "serpent", "Algedonic", "lastImpulsed", "lastReboundingFlay", "lastImpatienceAttempt",
  "serpOffenseMode", "serpStrategy", "attackMode", "ekaneliaReady", "affTimers", "hSuggRequest", "hSuggActive",
  "afflictionStatesV3", "affConfigV3", "simpleAffsV3", "affCacheV3", "targetBurningLevelV3", "affLastConfirmedV3",
  "targetDefensesV3", "cureBalancesV3", "cureBalanceTimerIDsV3", "passiveCooldownsV3", "negativeConfirmTimersV3",
  "curingTable" }) do
  _G[k] = nil
end
ataxia = { settings = { separator = "::" }, playersHere = { "Agathon", "Claes" }, afflictions = {} }
ataxiaTemp, tAffs, affTimers = {}, {}, {}
Algedonic = {}
table.contains = table.contains or function(t, v)
  for _, x in pairs(t) do if x == v then return true end end
  return false
end

for _, f in ipairs({
  "src_new/scripts/levi_ataxia/levi/ataxia/017_Affliction_Management.lua",
  "src_new/scripts/levi_ataxia/levi/ataxia/affliction_tracking_core/007_Branching_State_Tracker.lua",
  "src_new/scripts/levi_ataxia/levi/ataxia/affliction_tracking_core/008_V3_Integration.lua",
  "src_new/scripts/levi_ataxia/levi/levi_scripts/serpent/002_Serpent_Offense.lua",
}) do
  local ok, err = pcall(dofile, f)
  if not ok then error("Failed to load " .. f .. ": " .. tostring(err)) end
end

local TL = dofile("src_new/tests/trigger_lib.lua")

-- The triggers that 002 registered, by a piece of their pattern (world() resets the mock).
local TRIG = {}
for key, part in pairs({ start = "You prepare yourself to hypnotise", trance = "with an entrancing stare",
  given = "You issue the suggestion", already = "something quite similar", sealed = "your suggestions indelibly printed",
  snapped = "You snap your fingers in front of", held = "was added to your equilibrium queue",
  stepheld = "was added to your balance queue", lost = "You feel your control over", noticed = "noticed your attempt at hypnosis",
  perceptive = "too perceptive for your" }) do
  for _, t in pairs(mock.active_triggers) do
    if t.pattern:find(part, 1, true) then TRIG[key] = t end
  end
end
local LINE = {
  start = "You prepare yourself to hypnotise your victim, Agathon.",
  trance = "You fix Agathon with an entrancing stare, and smile in satisfaction as you realise that his mind is yours.",
  given = "You issue the suggestion, concealing it deep within Agathon's mind.",
  already = "Agathon's mind is already holding something quite similar to that suggestion.",
  sealed = "You draw Agathon out of his hypnotic daze, your suggestions indelibly printed on his mind.",
  snapped = "You snap your fingers in front of Agathon.",
  held = "dstab Agathon kalmia vernalius was added to your equilibrium queue.",   -- the form: 2026-11-11_102108_Mizik.log:7541
  stepheld = "suggest Agathon hypochondria was added to your balance queue.",
  lost = "You feel your control over Agathon's mind fade.",
  noticed = "Agathon has noticed your attempt at hypnosis!",
  perceptive = "Agathon is too perceptive for your hypnotic skill. ",
}
local function game(key, who)
  local t = assert(TRIG[key], "002 registered no trigger for: " .. key)
  assert(TL.matches(t.pattern, 1, LINE[key]), "002's pattern no longer takes: " .. LINE[key])
  matches = { (LINE[key]:gsub("Agathon", who or "Agathon")), who or "Agathon" }
  assert((loadstring or load)(t.callback))()
end

local clock, sends, echoes = 100, {}, {}
local lockBreak, preLock, canActive = false, false, true
local function world()
  mock.reset()
  clock, sends, echoes = 100, {}, {}
  lockBreak, preLock, canActive = false, false, true
  getEpoch = function() return clock end
  send = function(c) sends[#sends + 1] = c end
  raiseEvent = function() end
  target = "Agathon"
  isTargeted = function(n) return n == target end
  checkTargetLocks = function() end
  combatQueue = function() return "" end
  rTabSize = function(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end
  ataxia_wantClumsiness = function() return false end
  getLockingAffliction = function() return "paralyse" end
  ataxiaNDB_getClass = function() return "Serpent" end
  ataxia_needLockBreak = function() return lockBreak end
  ataxia_needPreLockCure = function() return preLock end
  ataxia_canActive = function() return canActive end
  ataxiaEcho, zgui, cecho = function() end, nil, function() end
  Algedonic.Echo = function(m) echoes[#echoes + 1] = m end
  ataxiaTemp, tAffs, affTimers = { tarAffTimers = {} }, {}, {}
  tBals = { tree = true, focus = true, timers = {} }
  ataxia.afflictions = {}
  gmcp = { Char = { Vitals = { bal = "1", eq = "1" } } }
  Rebounding, Shielded, reboundHold, classDetect, tarClass = false, false, nil, nil, ""
  hypSeal2, snapped = nil, nil
  resetStatesV3()
  serpOffenseMode, serpStrategy = "lock", "lock"
  lastImpulsed, lastImpatienceAttempt, lastReboundingFlay = {}, 0, 0
  hSuggRequest, hSuggActive = "", ""
  serpent.config.hypnosisRider, serpent.config.hypnotiseFirst = true, nil
  serpent.hypnosis.mode = "fratricide"
  serpent.hypnosis.reset()
  serpent.cureTracking = { kelpCures = 0, ginsengCures = 0, bloodrootCures = 0, focusCures = 0, lastReset = 0, trackingWindow = 6 }
  local s = serpent.state
  s.attackInFlight, s.firstAttack, s.dispelSent = false, false, true
  s.impatienceDelivered, s.relapsePhase, s.stupidityImpulseSent, s.voyriaSent = false, false, false, false
  s.geckoStripAttempted, s.postGeckoLockdown, s.lastRebounding, s.groupPress = false, false, false, false
end
local function round()
  sends = {}
  serpent.state.attackInFlight = false
  serp_ekanelia_offense()
  return table.concat(sends, "\n")
end
local function has(s, needle) return s:find(needle, 1, true) ~= nil end
local function pos(s, needle) return s:find(needle, 1, true) or 0 end
-- Fires the timers that are due within dt seconds of being armed, the earliest first.
local function elapse(dt)
  clock = clock + dt
  local due = {}
  for id, t in pairs(mock.active_timers) do if t.delay <= dt then due[#due + 1] = { id = id, t = t } end end
  table.sort(due, function(a, b) return a.t.delay < b.t.delay end)
  for _, d in ipairs(due) do
    mock.active_timers[d.id] = nil
    if type(d.t.callback) == "function" then d.t.callback() else assert((loadstring or load)(d.t.callback))() end
  end
end
local function echoed(part)
  for _, m in ipairs(echoes) do if has(m, part) then return true end end
  return false
end
-- The chain up to its snap, each step answered by the game.
local function chainToSnap()
  round(); game("start"); game("trance")
  round(); game("given")
  round(); game("sealed")
  round(); game("snapped")
end

local ok, err = pcall(function()

describe("the chain on zz: each step goes with a DSTAB", function()
  it("hypnotise, one suggestion, seal 3 and snap, in rounds that each hold a dstab", function()
    world()
    local r = round()
    expect(has(r, "hypnotise Agathon::dstab Agathon")).toBeTrue()
    game("start")
    r = round()                                     -- the trance is not there yet: a plain dstab
    expect(has(r, "dstab Agathon")).toBeTrue()
    expect(has(r, "hypnotise") or has(r, "suggest") or has(r, "seal")).toBeFalse()
    game("trance")
    -- A DSTAB waits for equilibrium (ours/2026-11-11_102108_Mizik.log:7537-7541), so a step that costs some goes after it.
    expect(has(round(), "::suggest Agathon hypochondria")).toBeTrue()
    expect(pos(sends[1], "dstab") < pos(sends[1], "suggest")).toBeTrue()
    game("given")
    expect(has(round(), "::seal Agathon 3")).toBeTrue()
    expect(pos(sends[1], "dstab") < pos(sends[1], "seal")).toBeTrue()
    game("sealed")
    r = round()
    expect(has(r, "dstab Agathon")).toBeTrue()
    expect(has(r, "snap Agathon")).toBeTrue()
    expect(pos(r, "dstab") < pos(r, "snap")).toBeTrue()   -- the attack first, as the enemy Serpents do
    game("snapped")
    expect(has(round(), "snap")).toBeFalse()
  end)

  it("vv (darkshade) carries it too; bite, scytherus and group do not", function()
    world(); serpOffenseMode = "darkshade"
    expect(has(round(), "hypnotise Agathon")).toBeTrue()
    for _, mode in ipairs({ "group", "scytherus", "bitepayload" }) do
      world(); serpOffenseMode = mode
      expect(has(round(), "hypnotise")).toBeFalse()
    end
  end)

  it("no chain on a group press, in the opening round, or with srhypno off", function()
    world(); serpent.state.groupPress = true
    expect(getEqAction()).toBeNil()
    world(); serpent.state.firstAttack = true
    expect(getEqAction()).toBeNil()
    world(); serpent.config.hypnosisRider = false
    expect(has(round(), "hypnotise")).toBeFalse()
    world()
    expect((getEqAction())).toBe("hypnotise Agathon")
  end)

  it("a flay and a bite carry the step in the same order", function()
    world(); Shielded = true
    local r = round()
    expect(has(r, "hypnotise Agathon::flay Agathon shield")).toBeTrue()
    game("start"); game("trance")
    r = round()
    expect(has(r, "flay Agathon shield") and pos(r, "flay") < pos(r, "suggest")).toBeTrue()
  end)

  it("a bite takes the step of a chain that another key began", function()
    world(); round(); game("start"); game("trance"); round(); game("given"); round(); game("sealed")
    clock = clock + 10
    serpOffenseMode, serpStrategy = "scytherus", "scytherus_attack"
    tarAffed("addiction", "nausea", "asthma", "scytherus")
    local eligible = checkImpulseEligible
    checkImpulseEligible = function() return true end
    local r = round()
    checkImpulseEligible = eligible
    expect(has(r, "bite Agathon scytherus::snap Agathon")).toBeTrue()
  end)
end)

describe("the impulses go first", function()
  it("an impulse that is ready goes without the step, and the chain waits where it is", function()
    world(); tarAffed("asthma", "weariness", "slickness")
    local r = round()
    expect(has(r, "impulse Agathon masochism monkshood")).toBeTrue()
    expect(has(r, "hypnotise")).toBeFalse()
    world(); round(); game("start"); game("trance")
    tarAffed("asthma", "weariness", "slickness")
    r = round()
    expect(has(r, "impulse Agathon masochism monkshood")).toBeTrue()
    expect(has(r, "suggest")).toBeFalse()
    expect(serpent.hypnosis.phase).toBe("hypnotised")
    world(); round(); game("start"); game("trance"); round(); game("given"); round(); game("sealed")
    tarAffed("asthma", "weariness", "slickness")
    r = round()                                     -- also before a SNAP: it is still there next round
    expect(has(r, "impulse Agathon masochism monkshood")).toBeTrue()
    expect(has(r, "snap")).toBeFalse()
    expect(serpent.hypnosis.sealed).toBeTrue()
  end)

  it("equilibrium down: the same round, because a DSTAB waits for equilibrium as an impulse does", function()
    for _, eq in ipairs({ "1", "0" }) do
      world(); tarAffed("asthma", "weariness", "slickness")
      gmcp.Char.Vitals.eq = eq
      expect(has(round(), "impulse Agathon masochism monkshood")).toBeTrue()
      world(); round(); game("start"); game("trance"); round(); game("given"); round(); game("sealed")
      gmcp.Char.Vitals.eq = eq                      -- the SEAL's 2.00 s end after our balance is back
      expect(has(round(), "::snap Agathon")).toBeTrue()
    end
  end)

  -- The game holds about five refused commands and drops the rest without a word: with "g body" and "g gold" in front
  -- it dropped the wield and the DSTAB (ours/2026-11-11_102108_Mizik.log, 10:26:28.953).
  it("equilibrium down: nothing in the round that can push the attack out of the game's five places", function()
    local sp = "::"
    local function raw(eq, opts)
      world()
      opts = opts or {}
      combatQueue = function() return "g body" .. sp .. "g gold" .. sp .. "stand" .. sp .. (opts.parry and "parry head" .. sp or "") end
      serpent.adderHere = function() return true end
      ataxia.settings.serpentattackfirst = opts.first
      if opts.prone then ataxia.afflictions.prone = true end
      if not opts.idle then round(); game("start"); game("trance"); round(); game("given"); round(); game("sealed") end
      gmcp.Char.Vitals.eq = eq
      local out = {}
      for p in (round() .. sp):gmatch("(.-)::") do out[#out + 1] = p end
      return out
    end
    local here = serpent.adderHere
    for _, first in ipairs({ false, true }) do
      local r = raw("0", { first = first })
      expect(r[1]).toBe("queue addclear freestand purge")
      expect(r[2]).toBe("wield shield dirk")
      expect(has(r[3], "dstab Agathon")).toBeTrue()
      expect(r[4]).toBe("snap Agathon")
      expect(#r).toBe(4)
    end
    local r = raw("0", { prone = true, parry = true })
    expect(table.concat({ r[2], r[3], r[4] }, ",")).toBe("stand,parry head,wield shield dirk")
    expect(#r).toBe(6)                                    -- the queued purge and five more
    r = raw("0", { idle = true })
    expect(table.concat({ r[2], r[3] }, ",")).toBe("wield shield dirk,hypnotise Agathon")
    expect(#r).toBe(4)
    r = raw("1")
    expect(table.concat({ r[2], r[3], r[4], r[5] }, ",")).toBe("order adder kill Agathon,g body,g gold,stand")
    serpent.adderHere, ataxia.settings.serpentattackfirst = here, nil
  end)

  it("our own SHRUGGING keeps the equilibrium while a lock is near and it is ready", function()
    world(); lockBreak = true
    expect(has(round(), "hypnotise")).toBeFalse()
    world(); preLock = true
    expect(has(round(), "hypnotise")).toBeFalse()
    world(); lockBreak = true; ataxiaTemp.activeCureUsed = true
    expect(has(round(), "hypnotise Agathon")).toBeTrue()
    world(); lockBreak = true; canActive = false              -- our weariness stops SHRUGGING (can(x)/003)
    expect(has(round(), "hypnotise Agathon")).toBeTrue()
    world(); lockBreak = true; serpOffenseMode = "hypnolock"; serpent.hypnosis.mode = "lock"
    expect(has(round(), "hypnotise Agathon")).toBeTrue()      -- xx owes the chain: it goes all the same
  end)
end)

describe("the suggestions on the tracker", function()
  it("hypochondria is on the target 3 s after our SNAP, and a new chain starts then", function()
    world(); chainToSnap()
    expect(haveAff("hypochondria")).toBeFalse()
    expect(serpent.hypnosis.phase).toBe("cooldown")
    expect(has(round(), "hypnotise")).toBeFalse()
    elapse(3)
    expect(haveAff("hypochondria")).toBeTrue()
    expect(serpent.hypnosis.phase).toBe("idle")
    expect(has(round(), "hypnotise Agathon")).toBeTrue()
  end)

  it("three suggestions: 3, 6.5 and 10 s, and disrupt is not recorded", function()
    world()
    serpOffenseMode = "hypnolock"; serpent.hypnosis.mode = "lock"
    serpent.hypnosis.targetSuggestions = { "hypochondria", "disrupt", "anorexia" }
    round(); game("start"); game("trance")
    for _ = 1, 3 do round(); game("given") end
    round(); game("sealed"); round(); game("snapped")
    elapse(3)
    expect(haveAff("hypochondria")).toBeTrue()
    elapse(6.5)
    expect(haveAff("disrupt") or haveAff("disrupted")).toBeFalse()
    expect(haveAff("anorexia")).toBeFalse()
    expect(serpent.hypnosis.phase).toBe("cooldown")
    elapse(10)
    expect(haveAff("anorexia")).toBeTrue()
    expect(serpent.hypnosis.phase).toBe("idle")
  end)

  it("not one tenth of a second before", function()
    world()
    serpOffenseMode = "hypnolock"; serpent.hypnosis.mode = "lock"
    serpent.hypnosis.targetSuggestions = { "hypochondria", "clumsiness", "anorexia" }
    round(); game("start"); game("trance")
    for _ = 1, 3 do round(); game("given") end
    round(); game("sealed"); round(); game("snapped")
    for _, x in ipairs({ { 2.9, 3, "hypochondria" }, { 6.4, 6.5, "clumsiness" }, { 9.9, 10, "anorexia" } }) do
      elapse(x[1])
      expect(haveAff(x[3])).toBeFalse()
      elapse(x[2])
      expect(haveAff(x[3])).toBeTrue()
    end
  end)

  it("a new target makes the timers void", function()
    world(); chainToSnap()
    target = "Claes"
    elapse(3)
    expect(haveAff("hypochondria")).toBeFalse()
    world(); chainToSnap()
    serpent.hypnosis.reset()                    -- what a target change does
    serpent.hypnosis.phase = "suggesting"       -- a new chain, under way
    elapse(3)
    expect(haveAff("hypochondria")).toBeFalse()
    expect(serpent.hypnosis.phase).toBe("suggesting")
  end)
end)

describe("a chain that gets no answer", function()
  it("HYPNOTISE with no trance after 12 s starts again", function()
    world(); round(); game("start")
    clock = clock + 11
    expect(has(round(), "hypnotise")).toBeFalse()
    clock = clock + 2
    expect(has(round(), "hypnotise Agathon")).toBeTrue()
    expect(echoed("the chain starts again")).toBeTrue()
  end)

  it("a step that went four times with no answer starts the chain again", function()
    world(); round(); game("start"); game("trance")
    for _ = 1, 4 do expect(has(round(), "suggest Agathon hypochondria")).toBeTrue() end
    expect(has(round(), "hypnotise Agathon")).toBeTrue()
  end)

  it("each answer starts the count again", function()
    world(); round(); game("start"); game("trance")
    for _ = 1, 3 do round() end
    game("given")
    for _ = 1, 3 do expect(has(round(), "seal Agathon 3")).toBeTrue() end
    game("sealed")
    for _ = 1, 3 do expect(has(round(), "snap Agathon")).toBeTrue() end
    game("snapped")
    expect(serpent.hypnosis.tries).toBe(0)
    round(); round(); round()                       -- a HYPNOTISE by hand in the middle of a chain
    serpent.hypnosis.tries = 3
    game("start"); game("trance")
    expect(has(round(), "suggest Agathon hypochondria")).toBeTrue()
    expect(has(round(), "suggest Agathon hypochondria")).toBeTrue()
  end)

  it("a HYPNOTISE that the game refuses eight times waits 12 s, and xx repeats a step as before", function()
    world()
    for _ = 1, 8 do expect(has(round(), "hypnotise Agathon")).toBeTrue() end
    for _ = 1, 3 do expect(has(round(), "hypnotise")).toBeFalse() end
    clock = clock + 12.1
    expect(has(round(), "hypnotise Agathon")).toBeTrue()
    expect(echoed("the chain starts again")).toBeFalse()
    world(); serpOffenseMode = "hypnolock"; serpent.hypnosis.mode = "lock"
    serpent.hypnosis.targetSuggestions = { "hypochondria" }
    for _ = 1, 10 do expect(has(round(), "hypnotise Agathon")).toBeTrue() end
    game("start"); game("trance")
    for _ = 1, 6 do expect(has(round(), "suggest Agathon hypochondria")).toBeTrue() end
  end)

  it("a target who is too perceptive gets no HYPNOTISE for 12 s, the next target does", function()
    world(); round(); game("perceptive")
    expect(has(round(), "hypnotise")).toBeFalse()
    serpent.hypnosis.reset()                        -- what a target change does
    expect(has(round(), "hypnotise")).toBeTrue()
  end)

  it("a SNAP with no answer does not go for ever", function()
    world(); round(); game("start"); game("trance"); round(); game("given"); round(); game("sealed")
    for _ = 1, 4 do expect(has(round(), "snap Agathon")).toBeTrue() end
    expect(has(round(), "hypnotise Agathon")).toBeTrue()
  end)

  it("'already holding something quite similar' counts as given", function()
    world(); round(); game("start"); game("trance")
    round(); game("already")
    expect(has(round(), "seal Agathon 3")).toBeTrue()
  end)

  it("the game holds the attack behind HYPNOTISE: it goes after the attack from then on", function()
    world(); round(); game("held")
    expect(echoed("It goes after the attack now")).toBeTrue()
    expect(serpent.config.hypnosisRider).toBeTrue()
    serpent.hypnosis.reset()
    local r = round()
    expect(has(r, "::hypnotise Agathon") and pos(r, "dstab") < pos(r, "hypnotise")).toBeTrue()
  end)

  it("an attack that waits for another reason changes nothing: an old step, a step behind it, our equilibrium was down", function()
    world(); round(); clock = clock + 1; game("held")
    expect(serpent.config.hypnotiseFirst).toBeNil()
    world(); gmcp.Char.Vitals.eq = "0"; round(); game("held")
    expect(serpent.config.hypnotiseFirst).toBeNil()
    world(); round(); game("start"); game("trance"); round(); game("held")
    expect(serpent.config.hypnotiseFirst).toBeNil()
    expect(serpent.config.hypnosisRider).toBeTrue()
    expect(has(round(), "suggest Agathon hypochondria")).toBeTrue()
  end)

  it("a step that the game holds for our balance: the chain goes off and says so, in zz and vv only", function()
    world(); round(); game("start"); game("trance"); round(); game("stepheld")
    expect(serpent.config.hypnosisRider).toBeFalse()
    expect(echoed("does not take this step off balance")).toBeTrue()
    expect(has(round(), "suggest")).toBeFalse()
    world(); round(); clock = clock + 1; game("stepheld")          -- one typed by hand
    expect(serpent.config.hypnosisRider).toBeTrue()
    world(); serpOffenseMode = "hypnolock"; serpent.hypnosis.mode = "lock"; round(); game("stepheld")
    expect(serpent.config.hypnosisRider).toBeTrue()
  end)

  it("srhypno off stops the chain that runs, and leaves the one of xx", function()
    local fh = assert(io.open("src_new/aliases/levi_ataxia/for_levi/levi_062424/serpent/008_Hypnosis_Rider.lua", "r"))
    local body = fh:read("*a"):match("%]%]%-%-\r?\n(.*)$"); fh:close()
    local function srhypno(w) matches = { "srhypno", w }; assert((loadstring or load)(body))() end
    world(); round(); game("start"); game("trance")
    srhypno("off")
    expect(has(round(), "suggest")).toBeFalse()
    srhypno("on")
    expect(has(round(), "hypnotise Agathon")).toBeTrue()
    world(); serpOffenseMode = "hypnolock"; serpent.hypnosis.mode = "lock"
    serpent.hypnosis.targetSuggestions = { "hypochondria" }
    round(); game("start"); game("trance"); srhypno("off")
    expect(has(round(), "suggest Agathon hypochondria")).toBeTrue()
    -- After the SNAP the word still fires, and the tracker must see it.
    for _, how in ipairs({ "off", "held" }) do
      world(); round(); game("start"); game("trance"); round(); game("given"); round(); game("sealed"); round(); game("snapped")
      if how == "off" then srhypno("off") else game("stepheld") end
      expect(serpent.config.hypnosisRider).toBeFalse()
      elapse(3.2)
      expect(haveAff("hypochondria")).toBeTrue()
    end
  end)
end)

describe("the rows of the last target", function()
  it("move nothing in the chain of the new one", function()
    world(); round(); game("start")
    target = "Claes"; serpent.hypnosis.reset()
    game("trance")                                  -- Agathon's trance, after the change
    expect(serpent.hypnosis.phase).toBe("idle")
    expect(has(round(), "hypnotise Claes")).toBeTrue()
    game("start", "Claes"); game("trance", "Claes")
    for _, row in ipairs({ "lost", "noticed", "perceptive", "start", "sealed", "snapped", "given", "already" }) do
      game(row)
      expect(serpent.hypnosis.phase).toBe("hypnotised")
      expect(serpent.hypnosis.sealed).toBeFalse()
      expect(#serpent.hypnosis.suggestions).toBe(0)
    end
    expect(has(round(), "suggest Claes hypochondria")).toBeTrue()
    target = "claes"                                -- the same person in other letters
    game("given", "Claes")
    expect(#serpent.hypnosis.suggestions).toBe(1)
    game("lost", "Claes")
    expect(serpent.hypnosis.phase).toBe("idle")
  end)
end)

describe("a SNAP on us", function()
  it("says what comes and when (trigger 721; its old body asked for a swap that is gone)", function()
    world()
    local path = "src_new/triggers/levi_ataxia/for_levi/leviticus/721_Got_snapped.lua"
    local line = "Thato snaps her fingers in front of you."   -- azbErKcK.txt:275
    expect(TL.anyMatches(TL.patterns(path), line)).toBeTrue()
    local fh = assert(io.open(path, "r"))
    local src = fh:read("*a"); fh:close()
    local said
    ataxiaEcho = function(m) said = m end
    matches = { line, "Thato" }
    assert((loadstring or load)(src:match("%]%]%-%-\r?\n(.*)$")))()
    expect(said ~= nil and has(said, "SNAPPED by Thato") and has(said, "3, 6.5 and 10 s")).toBeTrue()
  end)
end)

describe("srhypno", function()
  local function alias(arg)
    local fh = assert(io.open("src_new/aliases/levi_ataxia/for_levi/levi_062424/serpent/008_Hypnosis_Rider.lua", "r"))
    local src = fh:read("*a"); fh:close()
    expect(src:find("regex: ^srhypno(?: (on|off))?$", 1, true) ~= nil).toBeTrue()
    local out = {}
    cecho = function(m) out[#out + 1] = m end
    matches = { "srhypno", arg }
    assert((loadstring or load)(src:match("%]%]%-%-\r?\n(.*)$")))()
    return table.concat(out)
  end
  it("sets and shows the chain", function()
    world()
    expect(has(alias("off"), "OFF")).toBeTrue()
    expect(serpent.config.hypnosisRider).toBeFalse()
    expect(has(alias(nil), "OFF")).toBeTrue()
    expect(has(alias("on"), "ON")).toBeTrue()
    expect(serpent.config.hypnosisRider).toBeTrue()
  end)
end)

end)

-- Restore the shared Lua state.
table.contains = savedContains
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
