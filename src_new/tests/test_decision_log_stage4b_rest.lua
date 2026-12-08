--- test_decision_log_stage4b_rest.lua -- the decision log, Stage 4b, the remaining PvP classes.
--
-- Each class dispatcher explains ITS choice inside the `pvp` frame the key alias (or the dispatcher itself,
-- for a prompt- or timer-started round) opened: the pick with its reason, the options it refused, and a
-- hold for every guard return that sends nothing. Magi, Tekura 6-limb and 5-phase, Blademaster, Psion,
-- Infernal DWC (vivisect, 2L, group lock), Runewarden DWB runie and 2H, Bard and Pariah are driven here
-- through their REAL dispatchers, the REAL log (034), the REAL send wrapper (031) and the REAL combatQueue.
-- For each class: log on, log off and log not loaded send the same lines (THE INVARIANT), and one pick
-- with its skips or one silent-guard hold is read back. Not wired, with the reason in the plan notes:
-- Serpent, Shikudo, Apostate, Shaman, Depthswalker (other agents); dwb/001 (no caller in src_new), dwc_runie
-- (no caller of its entry points), 038 Dragon (no caller of levidragongroup).
-- One shared Lua state: every global this file replaces is restored at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realIo = io

local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
local LS = "src_new/scripts/levi_ataxia/levi/levi_scripts/"
local AL = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"

local function slurp(p) local f = assert(io.open(p, "r")); local s = f:read("*a"); f:close(); return s end
local function body(p)
  return assert((loadstring or load)(assert(slurp(p):match("%]%]%-%-\r?\n(.*)$"), "no header: " .. p), "=" .. p))
end
local zzAlias = body(AL .. "152_First_Attack_(All_Classes).lua")

-- Clock, timers (fired by hand), echoes, files.
local clock = 1764345600.25
local timers, echoes, raw = {}, {}, {}
getEpoch = function() return clock end
tempTimer = function(d, fn) timers[#timers + 1] = { d = d, fn = fn, live = true }; return #timers end
killTimer = function(id) if timers[id] then timers[id].live = false end end
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end
getMudletHomeDir = function() return "/home/levi" end
ataxiaEcho = function(m) echoes[#echoes + 1] = tostring(m) end
cecho = function(m) echoes[#echoes + 1] = tostring(m) end
echo = function(m) echoes[#echoes + 1] = tostring(m) end
decho = function() end
expandAlias = function() end
ataxiaVersion = "test"
lfs = nil
ataxia_saveSettings = function() end
io = setmetatable({ open = function() return { write = function() end, close = function() end } end },
  { __index = realIo })
table.contains = table.contains or function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end

-- The target's afflictions: haveAff / V3 probability / tAffs all read this table.
local HELD = {}
haveAff = function(a) return HELD[a] and true or false end
haveAffV3 = haveAff
getAffProbabilityV3 = function(a) return HELD[a] and (type(HELD[a]) == "number" and HELD[a] or 1) or 0 end
getStateProbabilityV3 = function() return 0 end
checkAffList = function(list, n)
  local c = 0
  for _, a in ipairs(list) do if HELD[a] then c = c + 1 end end
  return c >= n
end
getLockingAffliction = function() return nil end
checkTargetLocks = function() end
affed = function(a) return ataxia.afflictions[a] end
canBals = function() return true end

ataxia = { settings = { separator = ";", use = {} }, vitals = { hpp = 90, mp = 4000, maxmp = 5000 }, afflictions = {},
  denizensHere = {}, parrying = {}, playersHere = { "Bob" } }
ataxiaTemp = {}
tAffs = {}
lb = {}
target = "Bob"
gmcp = { Char = { Status = { class = "Magi" }, Vitals = { eq = "1", bal = "1" } }, Room = { Info = { num = 1 } } }

assert(pcall(dofile, SCR .. "misc_scripts/034_Decision_Log.lua"))
assert(pcall(dofile, SCR .. "ataxia/003_Queueing_Related.lua"))
local W = ataxiaWhy
assert(pcall(dofile, SCR .. "can(x)/001_Various__can_do__stuff.lua"))
assert(pcall(dofile, SCR .. "can(x)/003_Lock_breakers.lua"))
local combatQueueReal = combatQueue

-- tables the classes read at load or in a round
ataxiaTables = ataxiaTables or {}
ataxiaTables.limbData = ataxiaTables.limbData or {}
ataxiaTables.limbData.dwcSlash = 12
ataxiaTables.limbData.bardRapier = 20

local function load(path)
  local ok, err = pcall(dofile, path)
  if not ok then error("failed to load " .. path .. ": " .. tostring(err), 0) end
end

load(SCR .. "self_limb_tracking/002_Track_The_Damage.lua")
magi = nil
load(LS .. "mage/004_Magi_Offense.lua")
load(SCR .. "monk/004_Kai_And_Kata.lua")
load(LS .. "tekura/001_Tekura_Offense.lua")
load(LS .. "tekura/002_Tekura_6Limb_Offense.lua")
load(LS .. "blademaster/005_CC_BM_Ice.lua")
load(LS .. "psion/001_Levi_Psion_Logic.lua")
load(LS .. "dwc/001_Infernal_DWC_Vivisect.lua")
load(LS .. "dwc/002_Infernal_DWC_Vivisect_2L.lua")
load(LS .. "dwc/002_Infernal_Group_Lock.lua")
load(LS .. "dwb_runie/001_DWB_Runie_Logic.lua")
load(LS .. "rw_2h/001_RW_2H_Logic.lua")
load(LS .. "bard/001_LeviBard.lua")
pariah = nil
load(SCR .. "ataxia/007_Pariah_things.lua")
load(LS .. "pariah/001_Pariah_Logic.lua")

-- ---------------------------------------------------------------------------------------------------
local function fire(d)
  for _, t in ipairs(timers) do
    if t.live and (d == nil or t.d == d) then t.live = false; t.fn() end
  end
end
local function pass() fire(0) end
local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function skipNamed(r, name)
  for i = 1, (r.nSkip or #r.sn) do if r.sn[i] == name then return r.sw[i] end end
  return nil
end

local function loadWrapper()
  ataxia_sendWrapped, ataxia_rawSend = nil, nil
  ataxia_proneShieldFilter, ataxia_roundDeliver = nil, nil
  send = function(c, e) raw[#raw + 1] = tostring(c); return "raw-ret" end
  dofile(SCR .. "misc_scripts/031_Traits.lua")
  ataxiaTemp.traitGateSaid = true
end

local function fresh(class)
  clock = clock + 100
  timers, echoes, raw = {}, {}, {}
  ataxiaTemp = {}
  ataxia.settings = { separator = ";", use = {} }
  ataxia.vitals = { hpp = 90, mp = 4000, maxmp = 5000 }
  ataxia.afflictions = {}
  ataxia.parrying = {}
  ataxia.playersHere = { "Bob" }
  ataxiagui = nil
  HELD, tAffs, lb = {}, {}, {}
  target = "Bob"
  gmcp.Char.Status.class = class
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  tdeliverance, havebomb, jestercheese, myaeon, preventriftlock, stoplatency = nil, nil, nil, nil, nil, nil
  tChaseTimer, targetIshere, dir_left, engaged = nil, true, nil, true
  reboundHold = nil
  combatQueue = combatQueueReal
  loadWrapper()
  return W.state()
end

-- One round as a key alias runs it (the alias opens the frame and names the dispatcher), or with no key
-- (a prompt or timer start: the dispatcher opens its own frame).
local function keyRound(route, detail, fn)
  ataxia_pvpPress("zz")
  ataxia_pvpRoute(route, detail)
  local ok, err = pcall(fn)
  ataxia_pvpEnd("zz")
  pass()
  if not ok then error(route .. " threw: " .. tostring(err), 2) end
end
local function bareRound(fn)
  local ok, err = pcall(fn)
  pass()
  if not ok then error("round threw: " .. tostring(err), 2) end
end
local function rec() return W._records(nil, 1)[1] end

-- The same world with the log on, off and not loaded: the sent lines must be the same.
local function triple(setup, run)
  local out = {}
  for _, mode in ipairs({ "on", "off", "none" }) do
    local w = fresh(setup.class)
    setup.fn()
    if mode == "off" then ataxia.settings.why = { on = false } end
    local saved, savedDecision = ataxiaWhy, ataxia_decision
    if mode == "none" then ataxiaWhy, ataxia_decision = nil, nil end
    run()
    ataxiaWhy, ataxia_decision = saved, savedDecision
    out[mode] = table.concat(raw, "\n")
    if mode == "off" or mode == "none" then expect(w.records).toBe(0) end
  end
  expect(out.off).toBe(out.on)
  expect(out.none).toBe(out.on)
  expect(#out.on > 0).toBeTrue()
  return out.on
end

local ok, err = pcall(function()

-- ===================================================================================================
describe("stage 4b: Magi", function()
  local function magiWorld(mode, reso, hp)
    gmcp.Char.Status.class = "Magi"
    magi.resonance = { air = 0, fire = 0, water = 0, earth = 0 }
    for k, v in pairs(reso or {}) do magi.resonance[k] = v end
    get_resonance = nil
    magi.offense.state.mode = mode
    magi.offense.state.scalded, magi.offense.state.conflagrated, magi.offense.state.calcifiedTorso = true, false, false
    magi.offense.state.shalestorm, magi.offense.state.burns = false, 0
    targetHealth = hp or 100
    magi.offense.state.lockWho, magi.offense.state.lockSince = nil, nil   -- cc's lock clock: each world is a new press
  end
  local function press() keyRound("magi.offense.dispatch", "mode salve", magi.offense.dispatch) end

  it("salve mode at earth 3: the pick names the spell, the mode and the alias's key text; the refused rungs are skips", function()
    fresh("Magi")
    magiWorld("salve", { earth = 3 })
    press()
    local r = rec()
    expect(r.pick).toBe("emanation earth")
    expect(has(r.pickWhy, "pressed zz, class Magi, mode salve")).toBeTrue()
    expect(has(r.pickWhy, "salve mode: earth is at its cap, 3")).toBeTrue()
    expect(has(r.pickWhy, "resonance air 0 fire 0 water 0 earth 3")).toBeTrue()
    expect(r.sn[1]).toBe("destroy")
    expect(has(r.sw[1], "P1: needs conflagrated (false), a reading of this target low enough for its age")).toBeTrue()
    expect(skipNamed(r, "stormhammer") ~= nil).toBeTrue()
    expect(has(r.sent, "cast emanation at Bob earth")).toBeTrue()
    print("TAB LINE Magi: " .. W._liveBody(r))
  end)

  it("the water route records its step and reason", function()
    fresh("Magi")
    magiWorld("waterroute", { water = 0 })
    keyRound("magi.offense.dispatch", "mode water", magi.offense.dispatch)
    local r = rec()
    expect(r.pick).toBe("dehydrate")
    expect(has(r.pickWhy, "water route opener: water 0 of 2")).toBeTrue()
  end)

  it("the silent guard (balance down) is a hold with the numbers", function()
    fresh("Magi")
    magiWorld("salve")
    gmcp.Char.Vitals.bal = "0"
    press()
    local r = rec()
    expect(has(r.hold, "balance 0, equilibrium 1")).toBeTrue()
    expect(r.sent).toBeNil()
    expect(#raw).toBe(0)
  end)

  it("a round no key started opens its own pvp frame", function()
    local w = fresh("Magi")
    magiWorld("fire", { earth = 3 })
    bareRound(magi.offense.dispatch)
    expect(w.records).toBe(1)
    local r = rec()
    expect(r.sys).toBe("pvp")
    expect(has(r.facts, "press=other")).toBeTrue()
    expect(r.pick ~= nil).toBeTrue()
  end)

  it("pickSpell with no frame asked for (the prompt's stage word) records nothing", function()
    local w = fresh("Magi")
    magiWorld("fire", { earth = 3 })
    W.open("basher")
    local spell = magi.offense.pickSpell()
    expect(spell ~= nil).toBeTrue()
    local f = w.frames.basher
    expect(f.nSkip).toBe(0)
    expect(f.pick).toBeNil()
    W.close("basher")
  end)

  it("log on, off and not loaded send the same round", function()
    local sent = triple({ class = "Magi", fn = function() magiWorld("lock", { earth = 1 }, 60) end }, function()
      keyRound("magi.offense.dispatch", "mode lock", magi.offense.dispatch)
    end)
    expect(has(sent, "queue addclearfull freestand")).toBeTrue()
  end)
end)

-- ===================================================================================================
describe("stage 4b: Tekura", function()
  local function tk6World(limbs)
    gmcp.Char.Status.class = "Monk"
    ataxia.vitals.stance = nil
    tekura6.state.lastTarget, tekura6.state.attackInFlight = "Bob", false
    tmounted = false
    local hits = {}
    for _, l in ipairs(tekura6.ALL_LIMBS) do hits[l] = (limbs and limbs[l]) or 30 end
    lb = { Bob = { hits = hits } }
  end

  it("6-limb PREP: the pick is the phase with the limbs, the attack and the note; KILL and BREAK rungs are skips", function()
    fresh("Monk")
    tk6World()
    keyRound("tekura6.dispatch.run", "kai surge", tekura6.dispatch.run)
    local r = rec()
    expect(r.pick).toBe("PREP (6-Limb)")
    expect(has(r.pickWhy, "pressed zz, class Monk, kai surge")).toBeTrue()
    expect(has(r.pickWhy, "all six limbs must be prepped before any break")).toBeTrue()
    expect(has(r.pickWhy, "attack combo Bob")).toBeTrue()
    expect(has(r.pickWhy, "prep: the lowest-damage limbs")).toBeTrue()
    expect(has(skipNamed(r, "KILL") or "", "needs Bear stance (false)")).toBeTrue()
    expect(skipNamed(r, "BREAK_UPPER") ~= nil).toBeTrue()
    expect(skipNamed(r, "raze shield") ~= nil).toBeTrue()
    expect(has(r.sent, "combo Bob")).toBeTrue()
    print("TAB LINE Tekura6: " .. W._liveBody(r))
  end)

  it("6-limb with a shield up: the raze is the pick", function()
    fresh("Monk")
    tk6World()
    HELD.shield = true
    tAffs.shield = true
    keyRound("tekura6.dispatch.run", nil, tekura6.dispatch.run)
    expect(rec().pick).toBe("raze shield")
  end)

  it("6-limb silent guard: aeon is a hold", function()
    fresh("Monk")
    tk6World()
    ataxia.afflictions.aeon = true
    keyRound("tekura6.dispatch.run", nil, tekura6.dispatch.run)
    expect(has(rec().hold, "tekura6.dispatch.run: in aeon")).toBeTrue()
    expect(#raw).toBe(0)
  end)

  it("6-limb: the target gone from the room is a hold from sendAttack", function()
    fresh("Monk")
    tk6World()
    ataxia.playersHere = { "Someone" }
    keyRound("tekura6.dispatch.run", nil, tekura6.dispatch.run)
    local r = rec()
    expect(r.pick).toBe("PREP (6-Limb)")
    expect(has(r.hold, "Bob is not in ataxia.playersHere")).toBeTrue()
  end)

  it("5-phase: the phase pick and the aeon hold", function()
    fresh("Monk")
    tk6World()
    tekura.state.lastTarget = "Bob"
    keyRound("tekura.dispatch.run", nil, tekura.dispatch.run)
    local r = rec()
    expect(r.pick).toBe("TORSO PREP")
    expect(has(r.pickWhy, "the torso is not prepped yet")).toBeTrue()
    fresh("Monk")
    tk6World()
    ataxia.afflictions.aeon = true
    keyRound("tekura.dispatch.run", nil, tekura.dispatch.run)
    expect(has(rec().hold, "tekura.dispatch.run: in aeon")).toBeTrue()
  end)

  it("log on, off and not loaded send the same round", function()
    triple({ class = "Monk", fn = function() tk6World() end }, function()
      keyRound("tekura6.dispatch.run", "kai surge", tekura6.dispatch.run)
    end)
  end)

  -- The group round (`sr`, `srd`; 2026-12-08). Prone with the kai: KAI ENFEEBLE is the pick.
  local function kaiWorld(kai)
    tk6World()
    tekura6.state.groupKai, tekura6.state.groupKaiSent = {}, nil
    HELD.prone, tAffs.prone = true, true
    ataxia.vitals.kai = kai
    ataxiaTemp.kaiAt = kai and clock or nil
  end

  it("group round, prone, 80 kai: the pick is KAI ENFEEBLE with its reason", function()
    fresh("Monk")
    kaiWorld(80)
    keyRound("tekura6.dispatch.runGroup", "Tekura stance: the Tekura group round, kai surge", tekura6.dispatch.runGroup)
    local r = rec()
    expect(r.pick).toBe("kai enfeeble")
    expect(has(r.pickWhy, "the target is prone: KAI ENFEEBLE halves health and mana")).toBeTrue()
    expect(has(r.pickWhy, "kai 80")).toBeTrue()
    expect(has(r.sent, "kai enfeeble Bob")).toBeTrue()
    print("TAB LINE Tekura group: " .. W._liveBody(r))
  end)

  it("group round, no kai read: the combo phase is the pick, each kai ability a skip with its reason", function()
    fresh("Monk")
    kaiWorld(nil)
    keyRound("tekura6.dispatch.runGroup", nil, tekura6.dispatch.runGroup)
    local r = rec()
    expect(r.pick).toBe("PREP (6-Limb)")
    expect(has(skipNamed(r, "kai enfeeble") or "", "needs 61 kai, and our kai is not read this session")).toBeTrue()
    expect(has(skipNamed(r, "kai cripple") or "", "needs 41 kai")).toBeTrue()
    expect(has(r.sent, "combo Bob")).toBeTrue()
  end)

  it("group round: the aeon guard is a hold", function()
    fresh("Monk")
    kaiWorld(80)
    ataxia.afflictions.aeon = true
    keyRound("tekura6.dispatch.runGroup", nil, tekura6.dispatch.runGroup)
    expect(has(rec().hold, "tekura6.dispatch.runGroup: in aeon")).toBeTrue()
    expect(#raw).toBe(0)
  end)

  it("group round: log on, off and not loaded send the same kai round and the same combo round", function()
    triple({ class = "Monk", fn = function() kaiWorld(80) end }, function()
      keyRound("tekura6.dispatch.runGroup", nil, tekura6.dispatch.runGroup)
    end)
    triple({ class = "Monk", fn = function() kaiWorld(nil) end }, function()
      keyRound("tekura6.dispatch.runGroup", nil, tekura6.dispatch.runGroup)
    end)
  end)
end)

-- ===================================================================================================
describe("stage 4b: Blademaster", function()
  local function bmWorld(mode)
    gmcp.Char.Status.class = "Blademaster"
    blademaster.state.mode = mode or "double"
    blademaster.state.attackInFlight = false
    blademaster.state.lastTarget = "Bob"
    local hits = { ["left leg"] = 10, ["right leg"] = 10, ["left arm"] = 10, ["right arm"] = 10, head = 10, torso = 10 }
    lb = { Bob = { hits = hits } }
    ataxiaTemp.targetHP = 100
    engaged = true
  end

  it("double mode, leg prep: the pick is the phase with the legs and the combo; the higher phases are skips", function()
    fresh("Blademaster")
    bmWorld("double")
    keyRound("bmd", nil, bmd)
    local r = rec()
    expect(r.pick).toBe("leg_prep")
    expect(has(r.pickWhy, "pressed zz, class Blademaster")).toBeTrue()
    expect(has(r.pickWhy, "double mode: both legs are not prepped")).toBeTrue()
    expect(has(r.pickWhy, "combo ")).toBeTrue()
    expect(has(skipNamed(r, "mangle") or "", "needs the target prone")).toBeTrue()
    expect(skipNamed(r, "leg_break") ~= nil).toBeTrue()
    print("TAB LINE Blademaster: " .. W._liveBody(r))
  end)

  it("prone target: mangle", function()
    fresh("Blademaster")
    bmWorld("double")
    HELD.prone = true
    keyRound("bmd", nil, bmd)
    expect(rec().pick).toBe("mangle")
  end)

  it("a retry (no key) opens its own frame; attackInFlight is a hold", function()
    local w = fresh("Blademaster")
    bmWorld("double")
    blademaster.state.attackInFlight = true
    bareRound(blademaster.run)
    expect(w.records).toBe(1)
    local r = rec()
    expect(has(r.facts, "press=other")).toBeTrue()
    expect(has(r.hold, "attackInFlight")).toBeTrue()
  end)

  it("a suppressed attack (aeon) is a hold with the same reason the echo gives", function()
    fresh("Blademaster")
    bmWorld("double")
    ataxia.afflictions.aeon = true
    keyRound("bmd", nil, bmd)
    expect(has(rec().hold, "attack suppressed: aeon")).toBeTrue()
  end)

  it("group mode: the strike is the pick", function()
    fresh("Blademaster")
    bmWorld("group")
    keyRound("blademaster.run", "mode double", blademaster.run)
    local r = rec()
    expect(has(r.pick, "pommelstrike hamstring")).toBeTrue()
    expect(has(r.pickWhy, "group mode")).toBeTrue()
  end)

  it("log on, off and not loaded send the same round", function()
    triple({ class = "Blademaster", fn = function() bmWorld("quad") end }, function()
      keyRound("bmdq", nil, bmdq)
    end)
  end)

  it("the group round (sr, bmsr): leg prep is the pick, the finisher phases are skips with their needs", function()
    fresh("Blademaster")
    bmWorld("double")
    keyRound("bmsr", "mode groupdmg", bmsr)
    local r = rec()
    expect(r.pick).toBe("leg_prep")
    expect(has(r.pickWhy, "groupdmg mode: the group round preps the legs: hamstring")).toBeTrue()
    expect(has(r.pickWhy, "hamstring false, paralysis false")).toBeTrue()
    expect(has(skipNamed(r, "impale") or "", "the target prone (by anyone) or both legs broken")).toBeTrue()
    expect(skipNamed(r, "brokenstar") ~= nil).toBeTrue()
    expect(skipNamed(r, "leg_break") ~= nil).toBeTrue()
    print("TAB LINE Blademaster group: " .. W._liveBody(r))
  end)

  it("the group round, prone: impale", function()
    fresh("Blademaster")
    bmWorld("double")
    HELD.prone = true
    keyRound("bmsr", "mode groupdmg", bmsr)
    expect(rec().pick).toBe("impale")
    expect(has(rec().sent, "impale Bob")).toBeTrue()
  end)

  it("the group round: log on, off and not loaded send the same round", function()
    triple({ class = "Blademaster", fn = function() bmWorld("double"); HELD.prone = true end }, function()
      keyRound("bmsr", "mode groupdmg", bmsr)
    end)
  end)
end)

-- ===================================================================================================
describe("stage 4b: Psion", function()
  local function psWorld()
    gmcp.Char.Status.class = "Psion"
    psion.state.mode = "mind"
    pm = 100
    lightbind = false
  end

  it("the normal round: the weave is the pick, the higher priorities are skips with their conditions", function()
    fresh("Psion")
    psWorld()
    keyRound("psion.dispatch", "mode mind", psion.dispatch)
    local r = rec()
    expect(has(r.pick, "weave ")).toBeTrue()
    expect(has(r.pickWhy, "priority 4, the normal round")).toBeTrue()
    expect(has(r.pickWhy, "target mana 100%")).toBeTrue()
    expect(skipNamed(r, "weave cleave") ~= nil).toBeTrue()
    expect(has(skipNamed(r, "psi excise"), "30% or under (it is 100%)")).toBeTrue()
    print("TAB LINE Psion: " .. W._liveBody(r))
  end)

  it("a shield up: cleave", function()
    fresh("Psion")
    psWorld()
    HELD.shield = true
    keyRound("psion.dispatch", nil, psion.dispatch)
    expect(rec().pick).toBe("weave cleave")
  end)

  it("silent guards: balance and aeon are holds", function()
    fresh("Psion")
    psWorld()
    gmcp.Char.Vitals.bal = "0"
    keyRound("psion.dispatch", nil, psion.dispatch)
    expect(has(rec().hold, "balance is 0, not 1")).toBeTrue()
    fresh("Psion")
    psWorld()
    ataxia.afflictions.aeon = true
    keyRound("psion.dispatch", nil, psion.dispatch)
    expect(has(rec().hold, "psion.dispatch: in aeon")).toBeTrue()
  end)

  it("log on, off and not loaded send the same round", function()
    triple({ class = "Psion", fn = psWorld }, function()
      keyRound("psion.dispatch", "mode mind", psion.dispatch)
    end)
  end)
end)

-- ===================================================================================================
describe("stage 4b: Infernal DWC", function()
  local function dwcWorld()
    gmcp.Char.Status.class = "Infernal"
    infernalDWC.state.attackInFlight, infernalDWC2L.state.attackInFlight = false, false
    infernalDWC.state.riftlockMode, infernalDWC2L.state.riftlockMode = false, false
    local hits = { ["left leg"] = 10, ["right leg"] = 10, ["left arm"] = 10, ["right arm"] = 10, head = 10, torso = 10 }
    lb = { Bob = { hits = hits } }
    ataxiaTemp.lastAssess = 90
  end

  it("vivisect dispatcher, PREP: dsl is the pick; vivisect, damage kill, riftlock and undercut are skips", function()
    fresh("Infernal")
    dwcWorld()
    keyRound("infernalDWCVivisect", nil, infernalDWCVivisect)
    local r = rec()
    expect(has(r.pick, "dsl ")).toBeTrue()
    expect(has(r.pickWhy, "priority 5, phase PREP")).toBeTrue()
    expect(has(skipNamed(r, "vivisect") or "", "needs all four limbs broken")).toBeTrue()
    expect(has(skipNamed(r, "quash + arc") or "", "needs the last assess at 40% or under (it is 90)")).toBeTrue()
    expect(skipNamed(r, "riftlock") ~= nil).toBeTrue()
    expect(skipNamed(r, "undercut") ~= nil).toBeTrue()
    print("TAB LINE DWC: " .. W._liveBody(r))
  end)

  it("low health: quash + arc", function()
    fresh("Infernal")
    dwcWorld()
    ataxiaTemp.lastAssess = 30
    keyRound("infernalDWCVivisect", nil, infernalDWCVivisect)
    local r = rec()
    expect(r.pick).toBe("quash + arc")
    expect(has(r.pickWhy, "last assess 30% is at or under 40%")).toBeTrue()
  end)

  it("a rebounding target: raze first", function()
    fresh("Infernal")
    dwcWorld()
    HELD.rebounding = true
    keyRound("infernalDWCVivisect", nil, infernalDWCVivisect)
    expect(rec().pick).toBe("raze rebounding")
  end)

  it("silent guards: attackInFlight and no target are holds; knightSendAttack names a target not in the room", function()
    fresh("Infernal")
    dwcWorld()
    infernalDWC.state.attackInFlight = true
    keyRound("infernalDWCVivisect", nil, infernalDWCVivisect)
    expect(has(rec().hold, "attackInFlight")).toBeTrue()
    fresh("Infernal")
    dwcWorld()
    ataxia.playersHere = { "Other" }
    keyRound("infernalDWCVivisect", nil, infernalDWCVivisect)
    expect(has(rec().hold, "Bob is not in ataxia.playersHere")).toBeTrue()
  end)

  it("the 2L dispatcher: pick and the both-arms-broken hold", function()
    fresh("Infernal")
    dwcWorld()
    keyRound("infernalDWC2LVivisect", nil, infernalDWC2LVivisect)
    expect(has(rec().pick, "dsl ")).toBeTrue()
    fresh("Infernal")
    dwcWorld()
    local saved = ataxia_selfLimbBroken
    ataxia_selfLimbBroken = function() return true end
    keyRound("infernalDWC2LVivisect", nil, infernalDWC2LVivisect)
    ataxia_selfLimbBroken = saved
    expect(has(rec().hold, "both our arms are broken")).toBeTrue()
  end)

  it("the group lock: the venom pick with the lock facts, and the shield raze", function()
    fresh("Infernal")
    dwcWorld()
    keyRound("infernalGroupLockAttack", nil, infernalGroupLockAttack)
    local r = rec()
    expect(r.pick).toBe("dsl kalmia/curare")
    expect(has(r.pickWhy, "lock NONE")).toBeTrue()
    fresh("Infernal")
    dwcWorld()
    HELD.shield = true
    tAffs.shield = true
    keyRound("infernalGroupLockAttack", nil, infernalGroupLockAttack)
    expect(rec().pick).toBe("rsl curare")
  end)

  it("log on, off and not loaded send the same round", function()
    triple({ class = "Infernal", fn = dwcWorld }, function()
      keyRound("infernalDWCVivisect", nil, infernalDWCVivisect)
    end)
  end)
end)

-- ===================================================================================================
describe("stage 4b: Runewarden", function()
  local function rwWorld()
    gmcp.Char.Status.class = "Runewarden"
    dwbRunie.state.atkCooldown = false
    dwbRunie.state.mode = "torso"
    dwbRunie.state.lastEmpowerType = nil
    local hits = { ["left leg"] = 10, ["right leg"] = 10, ["left arm"] = 10, ["right arm"] = 10, head = 10, torso = 10 }
    lb = { Bob = { hits = hits } }
    ataxia.getWeapon = function() return "w" end
    ataxia_facingClass = function() return "Magi" end
    ataxia_shieldWaitsForLockBreak = function() return false end
    ataxiaTemp.fractures = nil
  end

  it("dwbRunie torso mode, PREP: the pick is the mode and phase with momentum and limbs", function()
    fresh("Runewarden")
    rwWorld()
    keyRound("dwbRunie.dispatch", "mode torso", dwbRunie.dispatch)
    local r = rec()
    expect(r.pick).toBe("torso PREP")
    expect(has(r.pickWhy, "mode torso, phase PREP")).toBeTrue()
    expect(has(r.pickWhy, "left leg 10%")).toBeTrue()
    expect(skipNamed(r, "bisect") ~= nil).toBeTrue()
    expect(skipNamed(r, "pulp") ~= nil).toBeTrue()
    expect(skipNamed(r, "raze") ~= nil).toBeTrue()
    print("TAB LINE dwbRunie: " .. W._liveBody(r))
  end)

  it("dwbRunie: low health bisects; the cooldown and balance are holds", function()
    fresh("Runewarden")
    rwWorld()
    ataxiaTemp.lastAssess = 20
    keyRound("dwbRunie.dispatch", nil, dwbRunie.dispatch)
    expect(rec().pick).toBe("bisect")
    fresh("Runewarden")
    rwWorld()
    dwbRunie.state.atkCooldown = true
    keyRound("dwbRunie.dispatch", nil, dwbRunie.dispatch)
    expect(has(rec().hold, "anti-spam cooldown")).toBeTrue()
    fresh("Runewarden")
    rwWorld()
    gmcp.Char.Vitals.bal = "0"
    keyRound("dwbRunie.dispatch", nil, dwbRunie.dispatch)
    expect(has(rec().hold, "balance is 0, not 1")).toBeTrue()
  end)

  it("rw2h: the first press perceives (a pick), the perceive answer decides (a bare round with its own frame)", function()
    local w = fresh("Runewarden")
    rwWorld()
    rw2h.state = { mode = "impale", dmg = {} }
    keyRound("rw2h.dispatch", nil, rw2h.dispatch)
    local r = rec()
    expect(r.pick).toBe("perceive")
    expect(has(r.pickWhy, "no perceive answer for Bob yet")).toBeTrue()
    local n = w.records
    bareRound(function()
      rw2h.state.awaiting = true
      rw2h.onPerceiveHeader("Bob")
      rw2h.onPerceiveDone()
    end)
    expect(w.records).toBe(n + 1)
    r = rec()
    expect(has(r.facts, "press=other")).toBeTrue()
    expect(r.pick ~= nil and r.pick ~= "perceive").toBeTrue()
    expect(has(r.pickWhy, "mode impale")).toBeTrue()
    expect(skipNamed(r, "disembowel") ~= nil).toBeTrue()
    print("TAB LINE rw2h: " .. W._liveBody(r))
  end)

  it("rw2h: a pending perceive is a hold", function()
    fresh("Runewarden")
    rwWorld()
    rw2h.state = { mode = "impale", dmg = {}, awaiting = true }
    keyRound("rw2h.dispatch", nil, rw2h.dispatch)
    expect(has(rec().hold, "perceive answer is still awaited")).toBeTrue()
  end)

  it("log on, off and not loaded send the same round", function()
    triple({ class = "Runewarden", fn = rwWorld }, function()
      keyRound("dwbRunie.dispatch", "mode torso", dwbRunie.dispatch)
    end)
  end)
end)

-- ===================================================================================================
describe("stage 4b: Bard and Pariah", function()
  local function bardWorld()
    gmcp.Char.Status.class = "Bard"
    bladefinale, bardsunset, bardsunrise = false, false, false
    bardtempo, bardtempostance, bardtemposequence = nil, "none", 0
    local hits = { ["left leg"] = 10, ["right leg"] = 10, ["left arm"] = 10, ["right arm"] = 10, head = 10, torso = 10 }
    lb = { Bob = { hits = hits } }
    tAffs.crescendo = 1
  end
  local function parWorld()
    gmcp.Char.Status.class = "Pariah"
    ataxia.vitals.epitaph = 0
    tAffs.bleed = 0
    taccelerates = 0
    pariah.state.bladePrepared = true
    pariah.state.virulenceTimer = nil
    pariah.state.expose = false
  end

  it("bard dispatchOne: the blade pick quotes the chain's own condition and the prepped limbs", function()
    fresh("Bard")
    bardWorld()
    HELD.shield = true
    tAffs.shield = true
    keyRound("bard.dispatchOne", nil, bard.dispatchOne)
    local r = rec()
    expect(r.pick).toBe("blade punctuate")
    expect(has(r.pickWhy, "bard.hasShield() or bard.hasRebounding()")).toBeTrue()
    expect(has(r.pickWhy, "prepped head false")).toBeTrue()
    print("TAB LINE Bard: " .. W._liveBody(r))
  end)

  it("bard dispatchTwo: no shield means a skip for the punctuate", function()
    fresh("Bard")
    bardWorld()
    keyRound("bard.dispatchTwo", nil, bard.dispatchTwo)
    local r = rec()
    expect(r.pick ~= nil).toBeTrue()
    expect(has(skipNamed(r, "blade punctuate") or "", "needs the target shield or rebounding up")).toBeTrue()
  end)

  it("bard: log on, off and not loaded send the same round", function()
    triple({ class = "Bard", fn = bardWorld }, function() keyRound("bard.dispatchOne", nil, bard.dispatchOne) end)
  end)

  it("pariah: a shield and epitaph 0 picks the fissure trace; no branch fitting is a hold", function()
    fresh("Pariah")
    parWorld()
    HELD.shield = true
    keyRound("pariah.dispatch", nil, pariah.dispatch)
    local r = rec()
    expect(r.pick).toBe("trace fissure")
    expect(has(r.pickWhy, "the target has a shield, epitaph is 1 or under")).toBeTrue()
    expect(has(r.pickWhy, "epitaph 0")).toBeTrue()
    print("TAB LINE Pariah: " .. W._liveBody(r))
    fresh("Pariah")
    parWorld()
    ataxia.vitals.epitaph = 3
    keyRound("pariah.dispatch", nil, pariah.dispatch)
    r = rec()
    expect(r.pick).toBe("pariah.dispatch")   -- the alias's own pick stays: the ladder chose nothing
    expect(has(r.hold, "no branch of the ladder fits")).toBeTrue()
  end)

  it("pariah: both arms out and no virulence is a hold with its reason", function()
    fresh("Pariah")
    parWorld()
    ataxia.afflictions.brokenleftarm, ataxia.afflictions.brokenrightarm = true, true
    keyRound("pariah.dispatch", nil, pariah.dispatch)
    expect(has(rec().hold, "both our arms are out and virulence is not ready")).toBeTrue()
  end)

  it("pariah: log on, off and not loaded send the same round", function()
    triple({ class = "Pariah", fn = function() parWorld(); HELD.shield = true end }, function()
      keyRound("pariah.dispatch", nil, pariah.dispatch)
    end)
  end)
end)

end)
if not ok then
  it("stage 4b suite loads", function() error(err, 0) end)
end

-- Restore the shared Lua state.
io = realIo
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
