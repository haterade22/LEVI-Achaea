-- test_nightmare_2026_12_11.lua -- a better plan to beat manifested nightmares (the maintainer, 2026-12-11)
--
-- "We need a better plan to beat nightmares." Ripple 48 (Serpent), affixes Dreambound, Famine and Haemophiliac, three
-- deaths; the death record is the profile's wades/deaths/2026-12-11_144044.txt (not filed in kb/raw). Four changes:
--   1. the spawn first: under Dreambound a manifested nightmare is attacked before a normal denizen
--      (mnemosyne/017 M.spawnHere, genrunning/002 search_targets), explorer on or off;
--   2. Echo of Nemuritoaure held: the escape line is 55% (mnemosyne/009 S.escapeLine), and the last stand acts there;
--   3. a manifested nightmare's hits pass the shield, known by name (basher/001 ataxiaBasher_shieldPasserHere);
--   4. trigger 344 says "Transfixed", not "Both arms broken", while we are transfixed.
-- The advisor's score of Echo of Nemuritoaure is in test_boon_maintainer.lua.
--
-- Game lines: "You cannot do that because both of your arms must be whole and unbound." and "You are transfixed and
-- cannot do that. You must writhe to escape." are kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt:246-247 (also seen
-- live 2026-12-11). The Dreambound sentence is kb/raw/live/2026-11-23_mnemosyne-affix-library.txt:16. Denizen names
-- ("a spectral shipmate", "a manifested nightmare") are the room names of the 2026-12-11 death record; the ids are
-- test values.
--
-- REAL code: basher/001, 018, genrunning/002, can(x)/002, mnemosyne/004, 008, 009, 017 and trigger 344. One shared Lua
-- state: every global is restored at the end.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realContains = table.contains
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end

local TL = dofile("src_new/tests/trigger_lib.lua")
local T_ARMS = "src_new/triggers/levi_ataxia/for_levi/leviticus/344_Broken_Arms.lua"
local L_ARMS = "You cannot do that because both of your arms must be whole and unbound."   -- raw :247
local L_TRANSFIX = "You are transfixed and cannot do that. You must writhe to escape."   -- raw :246
local DREAMBOUND = "Defeating a denizen has a chance to summon forth a nightmarish spirit from the Dreamrealm."
local SHIPMATE, NIGHTMARE = "a spectral shipmate", "a manifested nightmare"
local MAX = 18086                                                                       -- our maximum health

local clock = 70000
getEpoch = function() return clock end
local echoes, decisions = {}, {}
function ataxiaEcho(m) echoes[#echoes + 1] = tostring(m) end
function leviEcho(_, m) echoes[#echoes + 1] = tostring(m) end
cecho = function() end
send = function() end
expandAlias = function() end
affed = function(a) return ataxia.afflictions[a] and true or false end
tempTimer = function() return 1 end
killTimer = function() end
ataxia_decision = function(sys, action, why) decisions[#decisions + 1] = { sys = sys, action = action, why = why } end
ataxiaWhy = setmetatable({ on = function() return false end, live = function() return false end },
  { __index = function() return function() end end })
mmp = { speedWalkCounter = 0, paused = false, pause = function() end }

gmcp = { Room = { Info = { area = "", num = 300, details = { "indoors" } } },
         Char = { Status = { class = "Serpent" }, Vitals = { hp = MAX, maxhp = MAX, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = {}, defences = { current = "" } },
           vitals = { hpp = 100, hp = MAX, maxhp = MAX, mp = 7788, maxmp = 7788, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = false, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40,
                 targetList = { [""] = { SHIPMATE, NIGHTMARE } }, noShieldBreak = { mobs = {} } }
ataxiaTemp = {}
bashStats = {}
target, secondTarget = nil, nil

local cfg = { swarm = { enabled = true, threshold = 3 } }
ataxia.mnemosyne = {
  map = { current = 300, rooms = {} }, run = { ripple = 48, active = true },
  explore = { on = false, lavaRooms = {}, lavaEdges = {} },       -- the explorer was off in the fight
  _cfg = function() return cfg end,
  _scheduleTick = function() end,
  echo = function(m) echoes[#echoes + 1] = tostring(m) end,
  _quiet = function() return false end,
}

local function load(path)
  local okL, errL = pcall(dofile, path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
load(SCR .. "004_Aff_gains_losses.lua")
load(SCR .. "basher/001_Bashing_Functions.lua")
load(SCR .. "basher/018_Hidden_Health.lua")
load(SCR .. "genrunning/002_search_targets.lua")
load(SCR .. "can(x)/002_Misc_CanDo.lua")
load(SCR .. "mnemosyne/004_Parsers.lua")
load(SCR .. "mnemosyne/008_Explorer.lua")
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
load(SCR .. "mnemosyne/017_Affix_Registry.lua")
load(SCR .. "self_limb_tracking/002_Track_The_Damage.lua")          -- ataxia_selfArmsOut, for trigger 344
local M = ataxia.mnemosyne
local S = M.swarm

local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function echoCount(part)
  local n = 0
  for _, e in ipairs(echoes) do if has(e, part) then n = n + 1 end end
  return n
end

local function reset()
  clock = clock + 100
  echoes, decisions = {}, {}
  ataxiaTemp = {}
  ataxia.afflictions, ataxia.defences = {}, {}
  ataxia.vitals.hp, ataxia.vitals.hpp = MAX, 100
  gmcp.Char.Vitals.hp = MAX
  ataxiaBasher.enabled, ataxiaBasher.inMnemosyne = true, true
  ataxiaBasher.lastStand, ataxiaBasher.lastStandRelease = nil, nil
  ataxiaBasher.shieldBreakers, ataxiaBasher.shieldRecord = nil, nil
  ataxiaBasher.targetList = { [""] = { SHIPMATE, NIGHTMARE } }
  M.history = { run = 77, claims = {}, affixes = {} }
  M.run = { ripple = 48, active = true }
  M.affixReset(true)
  target, secondTarget = nil, nil
  ataxia.denizensHere = {}
  ataxia.vitals.maxhp, gmcp.Char.Vitals.maxhp = MAX, MAX
  mnemNemuritoaure, mnemLastWord = nil, nil                       -- nil: never set since Mudlet started
end

local function holdBoon(name)
  M.history.claims[#M.history.claims + 1] = { run = M.history.run, name = name }
end

local ok, err = pcall(function()

describe("2026-12-11 nightmares: 1. the spawn first under Dreambound", function()
  local function dreambound() M.onAffixesSeen({ { name = "Dreambound", description = DREAMBOUND } }) end

  it("a nightmare formed by a kill takes the target from a living normal denizen, explorer off", function()
    reset()
    dreambound()
    ataxia.denizensHere = { [679527] = SHIPMATE, [679682] = SHIPMATE }
    search_targets()
    expect(target).toBe(679527)                                   -- the target list: a shipmate first
    -- 14:34:57.567 "A twisted nightmare forms in the wake of fresh death": a nightmare is in the room.
    ataxia.denizensHere[681400] = NIGHTMARE
    search_targets()
    expect(target).toBe(681400)
    expect(secondTarget).toBe(NIGHTMARE)
    expect(decisions[#decisions].sys).toBe("target")
    expect(decisions[#decisions].action).toBe(NIGHTMARE)
    expect(has(decisions[#decisions].why, "Dreambound: a kill here can make another manifested nightmare")).toBeTrue()
    expect(echoCount("SPAWN FIRST -- a manifested nightmare (#681400)")).toBe(1)
    search_targets()                                              -- on a spawn already: no new switch
    expect(target).toBe(681400)
    expect(echoCount("SPAWN FIRST")).toBe(1)
  end)

  it("two nightmares: it stays on the one it fights", function()
    reset()
    dreambound()
    ataxia.denizensHere = { [679527] = SHIPMATE, [681400] = NIGHTMARE, [681500] = NIGHTMARE }
    target, secondTarget = 681500, NIGHTMARE
    search_targets()
    expect(target).toBe(681500)
    expect(#decisions).toBe(0)
  end)

  it("no spawn affix this ripple: the nightmare waits its turn on the list", function()
    reset()
    ataxia.denizensHere = { [679527] = SHIPMATE, [681400] = NIGHTMARE }
    target, secondTarget = 679527, SHIPMATE
    search_targets()
    expect(target).toBe(679527)
    expect(M.spawnHere()).toBeNil()
  end)

  it("a shield swap in progress keeps its target until its timer brings the spawn back", function()
    reset()
    dreambound()
    ataxia.denizensHere = { [679527] = SHIPMATE, [681400] = NIGHTMARE }
    target, secondTarget = 679527, SHIPMATE
    ataxiaTemp.retarget, ataxiaTemp.retargetsecond = 681400, NIGHTMARE
    search_targets()
    expect(target).toBe(679527)
  end)

  -- Review of v4.7.662 (LOW): with no tower list yet, the second prompt on the spawn read found_target false.
  it("on the spawn with no tower target list: the spawn stays found", function()
    reset()
    dreambound()
    ataxiaBasher.targetList = {}
    ataxia.denizensHere = { [681400] = NIGHTMARE }
    search_targets()
    expect(target).toBe(681400)
    search_targets()
    expect(found_target).toBeTrue()
    expect(target).toBe(681400)
  end)

  -- Review of v4.7.662 (LOW): a target set as a numeric string is the same denizen.
  it("a numeric-string target on the spawn stays on it", function()
    reset()
    dreambound()
    ataxia.denizensHere = { [679527] = SHIPMATE, [681400] = NIGHTMARE }
    target, secondTarget = "681400", NIGHTMARE
    search_targets()
    expect(target).toBe("681400")
    expect(found_target).toBeTrue()
    ataxiaBasher.targetList = { [""] = { SHIPMATE } }
    local realSpawnHere = ataxia.mnemosyne.spawnHere
    ataxia.mnemosyne.spawnHere = function() return nil end      -- the list path alone, as outside a spawn affix
    local okS, errS = pcall(search_targets)
    ataxia.mnemosyne.spawnHere = realSpawnHere
    if not okS then error(errS, 0) end
    expect(target).toBe("681400")                                  -- found as the current target, not replaced
  end)
end)

describe("2026-12-11 nightmares: 2. Echo of Nemuritoaure raises the escape line", function()
  it("held: the escape line is 55%; not held: the saved 35%; the rule is said once, when the boon is armed", function()
    reset()
    expect(S.escapeLine()).toBe(35)
    expect(S.escapeLineWhy()).toBeNil()
    M.latchBoonFlag("Echo of Nemuritoaure")                       -- the claim (004 claimCounts) or the BOONS list
    expect(mnemNemuritoaure).toBeTrue()
    expect(S.escapeLine()).toBe(55)
    expect(S.escapeLine()).toBe(55)
    M.latchBoonFlag("Echo of Nemuritoaure")                       -- known already: quiet
    expect(echoCount("Echo of Nemuritoaure: below 35% it transfixes us for 7 s, so the escape and the last stand act at 55% (without it the line is 35%).")).toBe(1)
    expect(decisions[#decisions].sys).toBe("swarm")
    expect(decisions[#decisions].action).toBe("escape line 55%")
    expect(cfg.swarm.escapeAt).toBe(35)                           -- the saved line is not changed
  end)

  it("reading the line says nothing (its readers are side-effect-free)", function()
    reset()
    mnemNemuritoaure = true
    for _ = 1, 3 do expect(S.escapeLine()).toBe(55) end
    expect(#echoes).toBe(0)
    expect(#decisions).toBe(0)
  end)

  -- Review of v4.7.662 (MEDIUM): stale and missing.
  it("only in the tower; a run start's false flag ignores the old run's claims; after a restart the claims answer", function()
    reset()
    mnemNemuritoaure = true
    ataxiaBasher.inMnemosyne = false                              -- a paused climb, then the World Tree
    expect(S.escapeLine()).toBe(35)
    ataxiaBasher.inMnemosyne = true
    M.clearBoonFlags()                                            -- run start (trigger 001) or the confirmed end
    expect(mnemNemuritoaure).toBeFalse()
    holdBoon("Echo of Nemuritoaure")                              -- the old run's claim, history not yet moved on
    expect(S.escapeLine()).toBe(35)
    mnemNemuritoaure = nil                                        -- Mudlet restarted in the middle of the run
    expect(S.escapeLine()).toBe(55)
  end)

  it("held: the last stand starts at 50%, and its echo names the boon", function()
    reset()
    ataxia.denizensHere = { [679527] = SHIPMATE }
    expect(ataxiaBasher_lastStandCritical(50)).toBeFalse()
    mnemNemuritoaure = true
    expect(ataxiaBasher_lastStandCritical(50)).toBeTrue()
    expect(ataxiaBasher_lastStandCritical(56)).toBeFalse()
    expect(ataxiaBasher_lastStand(50)).toBe("shield")
    expect(echoCount("LAST STAND: 50% and no way out -- shielding, attacks held until 70% (Echo of Nemuritoaure")).toBe(1)
  end)

  -- Review of v4.7.662 (HIGH): Last Word adds one explosion (2050 of 13,000 = 16 points): 55 + 16 = 71 reached the
  -- stand's release (70), so the stand ended and started again on every prompt.
  it("with Last Word the raised line stays 15 points under the release, and the stand does not restart at release", function()
    reset()
    ataxia.vitals.maxhp, gmcp.Char.Vitals.maxhp = 13000, 13000
    mnemLastWord = true
    ataxia.denizensHere = { [679527] = SHIPMATE, [679682] = SHIPMATE }
    expect(S.escapeLine()).toBe(51)                               -- 35 + 16, no boon
    mnemNemuritoaure = true
    expect(S.escapeLine()).toBe(55)                               -- min(55 + 16, 70 - 15)
    ataxiaBasher.lastStandRelease = 80
    expect(S.escapeLine()).toBe(65)                               -- min(71, 80 - 15)
    ataxiaBasher.lastStandRelease = 60
    expect(S.escapeLine()).toBe(51)                               -- the cap never lowers the plain line
    ataxiaBasher.lastStandRelease = nil
    ataxia.vitals.hp, ataxia.vitals.hpp, gmcp.Char.Vitals.hp = 7150, 55, 7150
    expect(ataxiaBasher_lastStand(55)).toBe("shield")
    ataxia.defences.shield = true
    clock = clock + 2
    ataxia.vitals.hp, ataxia.vitals.hpp, gmcp.Char.Vitals.hp = 9100, 70, 9100
    expect(ataxiaBasher_lastStand(70)).toBeNil()                  -- released at 70, and no new stand
    expect(ataxiaTemp.lastStandAt).toBeNil()
    expect(echoCount("LAST STAND: ")).toBe(1)
  end)

  -- v4.7.663: the same loop without the boon. Hidden health raises the line to 50, Last Word adds 16 at 13,000 health:
  -- 66. The escape line keeps that reserve; only the stand's start is capped 15 points under the release.
  it("without the boon, hidden health plus Last Word: the line stays 66, a stand starts only at 55 or below", function()
    reset()
    ataxia.vitals.maxhp, gmcp.Char.Vitals.maxhp = 13000, 13000
    mnemLastWord = true
    mnemNemuritoaure = false
    ataxia.denizensHere = { [679527] = SHIPMATE, [679682] = SHIPMATE }
    local hidden = ataxia_healthHidden
    ataxia_healthHidden = function() return true end
    local ok, err = pcall(function()
      expect(S.escapeLine()).toBe(66)                             -- 50 + 16: the ladder's reserve is not cut
      expect(ataxiaBasher_lastStandCritical(60)).toBe(true)       -- the other readers see the full line
      expect((ataxiaBasher_lastStandWanted(60))).toBe(false)      -- 60 > 70 - 15: no stand this near the release
      expect((ataxiaBasher_lastStandWanted(55))).toBe(true)
    end)
    ataxia_healthHidden = hidden
    assert(ok, err)
  end)
end)

describe("2026-12-11 nightmares: 3. a manifested nightmare passes the shield from the start", function()
  it("no last stand and no shield with a nightmare here, and the reason names it", function()
    reset()
    ataxia.denizensHere = { [679527] = SHIPMATE }
    ataxiaBasher.targetList = { [""] = {} }                       -- so ataxiaBasher_canShield reads the room only
    expect(ataxiaBasher_canShield()).toBeTrue()
    expect(ataxiaBasher_lastStandWanted(30)).toBeTrue()
    ataxia.denizensHere[681400] = NIGHTMARE
    expect(ataxiaBasher_canShield()).toBeFalse()
    local wanted, why = ataxiaBasher_lastStandWanted(30)
    expect(wanted).toBeFalse()
    expect(why).toBe("a manifested nightmare: its hits pass the shield")
    expect(ataxiaBasher_lastStand(30)).toBeNil()
    expect(echoCount("NO SHIELD: no last stand -- a manifested nightmare: its hits pass the shield.")).toBe(1)
  end)

  it("a stand ends when a nightmare comes in, unless the shield blocked another denizen here in the last 10 s", function()
    reset()
    ataxia.denizensHere = { [679527] = SHIPMATE }
    ataxia.vitals.hp, ataxia.vitals.hpp = 5426, 30
    gmcp.Char.Vitals.hp = 5426
    expect(ataxiaBasher_lastStand(30)).toBe("shield")
    ataxia.defences.shield = true
    expect(ataxiaBasher_lastStandHolding()).toBeTrue()
    ataxiaBasher_onShieldBlocked("A spectral shipmate")          -- the shield is working on the shipmate
    ataxia.denizensHere[681400] = NIGHTMARE
    clock = clock + 2
    expect(ataxiaBasher_lastStandHolding()).toBeTrue()
    clock = clock + 9                                             -- 11 s after the block
    expect(ataxiaBasher_lastStandHolding()).toBeFalse()
    expect(ataxiaTemp.lastStandAt).toBeNil()
    expect(echoCount("LAST STAND over (a manifested nightmare: its hits pass the shield; no shield in this room) -- attacking.")).toBe(1)
  end)

  -- Review of v4.7.662 (MEDIUM): the shipmate the shield blocked died (and its death made the nightmare).
  it("the blocked denizen is gone: the stand ends at once, not after 10 s", function()
    reset()
    ataxia.denizensHere = { [679527] = SHIPMATE }
    ataxia.vitals.hp, ataxia.vitals.hpp = 5426, 30
    gmcp.Char.Vitals.hp = 5426
    expect(ataxiaBasher_lastStand(30)).toBe("shield")
    ataxia.defences.shield = true
    expect(ataxiaBasher_lastStandHolding()).toBeTrue()
    ataxiaBasher_onShieldBlocked("A spectral shipmate")
    ataxia.denizensHere = { [681400] = NIGHTMARE }
    clock = clock + 1
    expect(ataxiaBasher_shieldBlockedHere()).toBeFalse()
    expect(ataxiaBasher_lastStandHolding()).toBeFalse()
    expect(echoCount("LAST STAND over (a manifested nightmare: its hits pass the shield; no shield in this room)")).toBe(1)
  end)
end)

describe("2026-12-11 nightmares: 4. trigger 344 while transfixed", function()
  local function fire(text)
    line = text
    matches = { text }
    local okT, errT = pcall(dofile, T_ARMS)
    line, matches = nil, nil
    if not okT then error(errT, 0) end
  end

  it("both lines are patterns of the trigger", function()
    expect(TL.anyMatches(TL.patterns(T_ARMS), L_ARMS)).toBeTrue()
    expect(TL.anyMatches(TL.patterns(T_ARMS), L_TRANSFIX)).toBeTrue()
  end)

  it("transfixed by the tracker: 'Transfixed', and the arms are not marked refused", function()
    reset()
    ataxia.afflictions = { transfixation = true }
    fire(L_ARMS)
    expect(echoCount("Transfixed")).toBe(1)
    expect(echoCount("broken<reset> --")).toBe(0)
    expect(echoCount("Both arms broken")).toBe(0)
    expect(ataxiaTemp.armsRefusedAt).toBeNil()
  end)

  it("the transfix line just before the arms line says 'Transfixed' with no tracked affliction", function()
    reset()
    fire(L_TRANSFIX)
    expect(#echoes).toBe(0)
    clock = clock + 0.001
    fire(L_ARMS)
    expect(echoCount("Transfixed")).toBe(1)
    expect(ataxiaTemp.armsRefusedAt).toBeNil()
  end)

  -- Review of v4.7.662 (HIGH): both arms broken AND transfixed.
  it("both arms broken and transfixed: both facts, and the refusal stamp", function()
    reset()
    ataxia.afflictions = { brokenleftarm = true, brokenrightarm = true, transfixation = true }
    fire(L_ARMS)
    expect(echoCount("Both arms broken<reset> and <red>transfixed")).toBe(1)
    expect(echoCount("arms whole")).toBe(0)
    expect(ataxiaTemp.armsRefusedAt).toBe(clock)
  end)

  -- Review of v4.7.662 (LOW): the transfix line alone refused the round, so the battlerage replay is dropped.
  it("the transfix line drops the in-flight battlerage replay", function()
    reset()
    ataxiaTemp.rwBrPending = { cmd = "test" }
    fire(L_TRANSFIX)
    expect(ataxiaTemp.rwBrPending).toBeNil()
    expect(ataxiaTemp.transfixRefusedAt).toBe(clock)
  end)

  it("broken arms, no transfix: the old 'Both arms broken' and the refusal stamp", function()
    reset()
    fire(L_TRANSFIX)
    clock = clock + 2                                             -- an old transfix line does not count
    fire(L_ARMS)
    expect(echoCount("Both arms broken")).toBe(1)
    expect(echoCount("Transfixed")).toBe(0)
    expect(ataxiaTemp.armsRefusedAt).toBe(clock)
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
table.contains = realContains
if not ok then error(err) end
