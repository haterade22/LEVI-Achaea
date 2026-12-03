--- test_salve_bluff.lua -- a salve applied inside a restoration cures nothing (classlead 167)
--
-- The REAL scripts (the V3 tracker, the affliction API, limb_management/007, the limb counter) and the REAL patterns and
-- bodies of the salve triggers run here, on rows with the times of the logs that are named. Every global this file
-- changes is restored at the end (one shared Lua state).

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains

local ATAXIA = "src_new/scripts/levi_ataxia/levi/ataxia/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
-- Mudlet runs the Groups folder in this order on one row. limb/003 is in another folder.
local GROUPS = { "391_Applied_Body_Skin.lua", "392_Applied_Head.lua", "393_Applied_Torso.lua", "395_Applied_Limbs.lua",
                 "396_Salves.lua" }
local now, timers

local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return (s:gsub("\r\n", "\n")) end

local function run(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  if not m then return end
  line, matches = text, m
  assert((loadstring or load)(read(TRIG .. file):match("%]%]%-%-\n(.*)$"), "=" .. file))()
end

-- Move the clock and run each timer that ends on the way, in order.
local function at(t)
  while true do
    local best
    for id, x in pairs(timers) do if x.at <= t and (not best or x.at < timers[best].at) then best = id end end
    if not best then break end
    local x = timers[best]
    timers[best], now = nil, x.at
    if type(x.f) == "string" then assert((loadstring or load)(x.f))() else x.f() end
  end
  now = t
end

-- One application of the target's: the game's row at time t, through every trigger that reads it.
local function rub(t, spot, counterFirst)
  at(t)
  local text = target .. " takes some salve from a vial and rubs it on his " .. spot .. "."
  if counterFirst then run("limb/003_limb_salve.lua", text) end
  for _, f in ipairs(GROUPS) do run(f, text) end
  if not counterFirst then run("limb/003_limb_salve.lua", text) end
end

local function load_all()
  for _, f in ipairs({ ATAXIA .. "curing/002_Wide_Groups.lua", ATAXIA .. "017_Affliction_Management.lua",
      ATAXIA .. "affliction_tracking_core/007_Branching_State_Tracker.lua",
      ATAXIA .. "affliction_tracking_core/008_V3_Integration.lua",
      ATAXIA .. "limb_management/007_Target_Applied_Somewhere.lua",
      "src_new/scripts/levi_ataxia/levi/levi_scripts/limb/001_limb_init.lua",
      "src_new/scripts/levi_ataxia/levi/levi_scripts/limb/002_limb_management.lua" }) do dofile(f) end
end

local function fresh(who, affs, hits)
  mock.reset()
  now, timers = 1000, {}
  target, tAffs, affTimers = who, {}, {}
  tBals = { salve = true, timers = {} }
  ataxia = { settings = {}, afflictions = {} }
  ataxiaTemp = { crushedCheck = { pending = false, timer = nil, lastApply = 0 } }
  resetStatesV3(); resetCureBalancesV3()
  simpleAffsV3, salveChargedAtV3, salveShortV3 = {}, nil, nil
  lb[who] = nil
  lb.initTarget(who)
  for k, v in pairs(hits or {}) do lb[who].hits[k] = v end
  for _, a in ipairs(affs) do tarAffed(a) end
end

local P = function(a) return getAffProbabilityV3(a) end
local nop = function() end

local ok, err = pcall(function()

getEpoch = function() return now end
tempTimer = function(t, f) timers[#timers + 1] = { at = now + t, f = f }; return #timers end
killTimer = function(id) timers[id] = nil end
isTargeted = function(n) return n == target end
cecho, ataxiaEcho, ataxia_Echo, ataxia_boxEcho, selectCurrentLine, fg, cinsertText = nop, nop, nop, nop, nop, nop, nop
checkTargetLocks, displayTargetAffs, registerAnonymousEventHandler = nop, nop, nop
zgui, shikudoEcho, partyrelay, mylimbattackpercentage, passiveFailsafe = nil, nil, nil, nil, nil
onTargetSalveBodyV2, onTargetSalveSkinV2, onTargetSalveLimbsV2 = nil, nil, nil
lb = nil
table.contains = function(t, x) for _, v in pairs(t) do if v == x then return true end end return false end
load_all()
affConfigV3.debugEcho = false

describe("a salve inside a restoration is a bluff (general-salve-bluff-fools-our-tracker)", function()
  -- kb/raw/logs/2026-11-01_unknown_earthlord-vs-sentinel_loss_JDvzR7j7.txt: Vothaec's left leg breaks at 22:14.88. He
  -- rubs legs (:2684), arms (:2703), legs (:2731), legs (:2742), and the next real one is 4.05 s after the first (:2788).
  -- That one is followed by arms 1.09 s later (:2824), another bluff, which this test leaves out.
  for _, counterFirst in ipairs({ false, true }) do
    it("Vothaec: three extra rows leave the first restoration alone" .. (counterFirst and " (limb counter first)" or ""), function()
      fresh("Vothaec", { "damagedleftleg" }, { ["left leg"] = 105, ["right leg"] = 63 })
      rub(1014.94, "legs", counterFirst)
      rub(1016.08, "arms", counterFirst)
      rub(1017.14, "legs", counterFirst)
      rub(1018.19, "legs", counterFirst)
      expect(haveAff("damagedleftleg")).toBeTrue()
      lb.addHit("Vothaec", "right leg", 43); tarAffed("damagedrightleg")   -- 22:18.43, :2758
      at(1018.98)
      expect(haveAff("damagedleftleg")).toBeFalse()
      expect(haveAff("brokenleftleg")).toBeTrue()      -- one level better, not whole
      expect(lb.Vothaec.hits["left leg"]).toBe(0)
      expect(lb.Vothaec.hits["right leg"] >= 100).toBeTrue()
      rub(1018.99, "legs", counterFirst)               -- the real second one
      at(1022.60)
      expect(haveAff("damagedrightleg")).toBeTrue()    -- no old timer takes it early
      expect(lb.Vothaec.hits["right leg"] >= 100).toBeTrue()
      at(1023.05)
      expect(haveAff("damagedrightleg")).toBeFalse()
      expect(lb.Vothaec.hits["right leg"]).toBe(0)
    end)
  end

  -- The times are Nikita's (kAQnlFAW.txt:1372, 1427, 1499: arms, +1.57 s, +2.71 s); the spot of the bluff is ours.
  it("a bluff on the body leaves anorexia, but not as a certain one", function()
    fresh("Nikita", { "damagedleftarm", "anorexia" })
    rub(1047.77, "arms")
    expect(P("anorexia")).toBe(1)
    rub(1049.34, "body")
    expect(haveAff("anorexia")).toBeTrue()
    expect(P("anorexia") > 0.85 and P("anorexia") < 0.95).toBeTrue()
    rub(1050.48, "body")
    expect(haveAff("anorexia")).toBeTrue()
    expect(tAffs.anorexia).toBe(true)
    rub(1051.80, "body")                               -- the balance is back: a real one
    expect(haveAff("anorexia")).toBeFalse()
  end)

  it("a bluff leaves the burning level", function()
    fresh("Nikita", { "damagedleftarm", "burning" })
    rub(1047.77, "arms")
    rub(1049.34, "body")
    expect(getBurningLevelV3()).toBe(1)
    expect(haveAff("burning")).toBeTrue()
  end)

  it("a bluff starts no salve clock", function()
    fresh("Nikita", { "damagedleftarm", "anorexia" })
    rub(1047.77, "arms")
    local clock = cureBalancesV3.salve
    rub(1049.34, "body")
    expect(cureBalancesV3.salve).toBe(clock)
    rub(1050.48, "torso")                              -- of the V3 calls only 396's reads a torso row
    expect(cureBalancesV3.salve).toBe(clock)
  end)

  -- kAQnlFAW.txt:1668, 1690, 1710: head, +1.72 s, +2.74 s; the balance came back 3.99 s after the first (:1737).
  it("head: the extra rows start no second restoration", function()
    fresh("Nikita", { "anorexia" }, { head = 110 })
    rub(1054.72, "head")
    local salveBack = tBals.timers.salve
    expect(salveBack ~= nil).toBeTrue()
    rub(1056.44, "head")
    rub(1057.46, "head")
    expect(tBals.timers.salve).toBe(salveBack)
    at(1058.73)
    expect(lb.Nikita.hits.head).toBe(0)
    lb.addHit("Nikita", "head", 100)
    at(1062)                                           -- a bluff's own timer ended here and took the new break
    expect(lb.Nikita.hits.head).toBe(100)
  end)

  -- kAQnlFAW.txt:3040 (body), 3097, 3162 (torso, +1.85 s and +3.19 s).
  it("torso: the extra rows start no second restoration", function()
    fresh("Nikita", {}, { torso = 104 })
    rub(1025.57, "body")
    local salveBack = tBals.timers.salve
    expect(salveBack ~= nil).toBeTrue()
    rub(1027.42, "torso")
    expect(tBals.timers.salve).toBe(salveBack)
  end)
end)

describe("a real application is still one", function()
  -- 2026-11-01_elmer_shikudo-vs-airlord_win_3ys7NuHA.txt:4460, 4633, 4649, 4812: both of Astarod's legs are broken. Legs,
  -- legs 3.9 s later (a mending of the level that was left), legs 1.1 s later (the other leg), head 4.0 s later.
  it("Astarod: a mending, then at once the restoration of the other leg", function()
    fresh("Astarod", { "damagedleftleg", "damagedrightleg" }, { ["left leg"] = 106, ["right leg"] = 106 })
    rub(1034.46, "legs")
    at(1038.36)
    expect(haveAff("damagedleftleg")).toBeFalse()
    expect(haveAff("brokenleftleg")).toBeTrue()
    rub(1038.37, "legs")
    rub(1039.50, "legs")
    expect(haveAff("brokenleftleg")).toBeFalse()       -- the row of 1038.37 was the mending
    at(1042.5)
    expect(haveAff("damagedrightleg")).toBeTrue()      -- and its timer (1042.07) is gone
    at(1043.3)
    expect(haveAff("damagedrightleg")).toBeFalse()
  end)

  it("the limb counter's clock of the mending row is gone too", function()
    for _, spot in ipairs({ "legs", "body" }) do
      for _, counterFirst in ipairs({ false, true }) do
        fresh("Astarod", { "brokenleftleg", "damagedrightleg", "anorexia" }, { ["right leg"] = 106 })
        rub(1000, "legs", counterFirst)
        rub(1001.1, spot, counterFirst)
        at(1004.5)                                       -- the old clock ended at 1004.0
        expect(lb.Astarod.hits["right leg"]).toBe(106)
        at(1005.2)
        expect(lb.Astarod.hits["right leg"]).toBe(spot == "legs" and 0 or 106)
      end
    end
  end)

  -- A mangled leg that was restored once is damaged and broken. A mending does not reach the break under the damage.
  it("a break on the SAME leg is nothing for a mending: the next row is a bluff", function()
    fresh("Astarod", { "brokenleftleg", "damagedleftleg", "anorexia" }, { ["left leg"] = 106 })
    rub(1000, "legs")
    rub(1001.1, "body")
    expect(haveAff("anorexia")).toBeTrue()
    expect(haveAff("brokenleftleg")).toBeTrue()
    at(1003.8)
    expect(haveAff("damagedleftleg")).toBeFalse()
    fresh("Astarod", { "brokenleftleg", "damagedleftleg", "brokenrightleg", "damagedrightleg" }, { ["left leg"] = 106, ["right leg"] = 106 })
    rub(1000, "legs")
    rub(1001.1, "legs")
    expect(haveAff("brokenleftleg")).toBeTrue()
    expect(haveAff("brokenrightleg")).toBeTrue()
    at(1003.8)
    expect(haveAff("damagedleftleg")).toBeFalse()
  end)

  it("the mending took the break of the other leg, not the one under the damage", function()
    fresh("Astarod", { "brokenleftleg", "damagedleftleg", "brokenrightleg" }, { ["left leg"] = 106 })
    rub(1000, "legs")
    rub(1001.1, "legs")
    expect(haveAff("brokenrightleg")).toBeFalse()
    expect(haveAff("brokenleftleg")).toBeTrue()
    expect(haveAff("damagedleftleg")).toBeTrue()
  end)

  it("the second leg row after 1.4 s is a bluff also when a mending was possible", function()
    fresh("Nikita", { "brokenleftleg", "damagedrightleg" }, { ["right leg"] = 106 })
    rub(1038.37, "legs")
    rub(1039.94, "legs")
    expect(haveAff("brokenleftleg")).toBeTrue()
    at(1042.2)
    expect(haveAff("damagedrightleg")).toBeFalse()
  end)

  -- Made up, with the gap of the mending rows above (0.84-1.23 s).
  it("a mending on the leg and then a body row: the leg's restoration timer is gone", function()
    fresh("Astarod", { "brokenleftleg", "damagedrightleg", "anorexia" }, { ["right leg"] = 106 })
    rub(1000, "legs")
    rub(1001.1, "body")
    expect(haveAff("brokenleftleg")).toBeFalse()
    expect(haveAff("anorexia")).toBeFalse()
    at(1003.9)
    expect(haveAff("damagedrightleg")).toBeTrue()
  end)

  it("a head row that can have been the throat's mending does not make the next row a bluff", function()
    fresh("Astarod", { "crushedthroat", "anorexia" }, { head = 110 })
    rub(1000, "head")
    rub(1001.1, "body")
    expect(haveAff("anorexia")).toBeFalse()
  end)

  it("and that mending restores no head: not in the tracker, not in the counter", function()
    for _, second in ipairs({ true, false }) do
      fresh("Astarod", { "crushedthroat", "mangledhead", "anorexia" }, { head = 110 })
      rub(1000, "head")
      if second then
        rub(1001.1, "body")
        expect(tBals.salve).toBeFalse()
        at(1002.2)
        expect(tBals.salve).toBeTrue()                 -- a short salve, not the four seconds
      end
      at(1004.2)
      expect(haveAff("mangledhead")).toBe(second)
      expect(lb.Astarod.hits.head).toBe(second and 110 or 0)
    end
  end)

  it("the balance after that mending is a short one, also when the second row has no balance of its own", function()
    fresh("Astarod", { "crushedthroat", "mangledhead" }, { head = 110 })
    rub(1000, "head")
    rub(1001.3, "torso")                               -- past the 1.2 s of the crushed throat's own check
    at(1002.3)
    expect(tBals.salve).toBeTrue()
  end)

  it("a second real head row finds the first restoration done", function()
    fresh("Astarod", { "mangledhead" }, { head = 210 })
    rub(1000, "head")
    rub(1003.85, "head")
    expect(haveAff("mangledhead")).toBeFalse()
  end)

  it("a head's restoration does not reach the next target", function()
    fresh("Astarod", { "mangledhead" }, { head = 110 })
    rub(1000, "head")
    target, tAffs = "Saibel", {}
    resetStatesV3()
    simpleAffsV3 = {}
    tarAffed("mangledhead")
    at(1004.2)
    expect(haveAff("mangledhead")).toBeTrue()
  end)

  -- ours/2026-11-02_122916_Antoninus.log:3059: anorexia and a trauma, body, then legs 2.55 s later.
  it("Titonus: a body row that took the anorexia is no restoration", function()
    fresh("Titonus", { "anorexia", "brokenleftleg" }, { torso = 104 })
    rub(1000, "body")
    expect(haveAff("anorexia")).toBeFalse()
    rub(1002.55, "legs")
    expect(haveAff("brokenleftleg")).toBeFalse()
    at(1004.5)
    expect(lb.Titonus.hits.torso).toBe(104)            -- and the limb counter keeps the torso
    rub(1010, "body")                                  -- nothing short is left: this is the restoration
    at(1014.1)
    expect(lb.Titonus.hits.torso).toBe(0)
    fresh("Titonus", { "anorexia" }, { torso = 104 })
    rub(1000, "body")
    tarAffed("hypothermia")                            -- trigger 391 leaves a body row under hypothermia alone
    rub(1010, "body")
    at(1014.1)
    expect(lb.Titonus.hits.torso).toBe(0)
  end)

  -- profile fightlogs/2026-11-11_100548_Akri.log:7117, 7170: a burst of late rows, arms and body 0.010 s apart.
  it("two rows of one late burst both count", function()
    fresh("Mizik", { "brokenleftarm", "anorexia" })
    rub(1000, "arms")
    rub(1000.01, "body")
    expect(haveAff("brokenleftarm")).toBeFalse()
    expect(haveAff("anorexia")).toBeFalse()
  end)

  it("one restoration resets one leg of the counter, not both", function()
    fresh("Astarod", { "damagedleftleg", "damagedrightleg" }, { ["left leg"] = 106, ["right leg"] = 106 })
    rub(1034.46, "legs")
    at(1039)
    expect(lb.Astarod.hits["left leg"]).toBe(0)
    expect(lb.Astarod.hits["right leg"]).toBe(106)
  end)

  it("a restoration before the break still resets the leg that broke after it", function()
    fresh("Astarod", {}, { ["left leg"] = 90 })
    rub(1000, "legs")
    at(1002); lb.addHit("Astarod", "left leg", 20)
    at(1004.1)
    expect(lb.Astarod.hits["left leg"]).toBe(0)
  end)

  it("a new target gets nothing from the old one's restoration", function()
    fresh("Vothaec", { "damagedleftleg" }, { ["left leg"] = 105 })
    rub(1000, "legs")
    target, tAffs = "Saibel", {}
    resetStatesV3()
    simpleAffsV3 = {}
    lb.Saibel = nil
    lb.initTarget("Saibel")
    lb.Saibel.hits["left leg"] = 90
    tarAffed("anorexia")
    rub(1001.6, "body")
    expect(haveAff("anorexia")).toBeFalse()
    at(1005)
    expect(haveAff("brokenleftleg")).toBeFalse()
    expect(lb.Saibel.hits["left leg"]).toBe(90)
  end)

  -- Our own scalded restorations: the damaged head and the trauma went after 5.95 and 6.12 s (Harkon.log:2151, Aegoth.log:3132).
  it("a scalded target's restoration cures later too", function()
    for _, x in ipairs({ { "damagedleftleg", "left leg", "legs" }, { "mangledhead", "head", "head" } }) do
      fresh("Harkon", { "scalded", x[1] }, { [x[2]] = 105 })
      rub(1000, x[3])
      at(1005.4)
      expect(haveAff(x[1])).toBeTrue()
      expect(lb.Harkon.hits[x[2]]).toBe(105)
      expect(tBals.salve).toBeFalse()
      at(1006.1)
      expect(haveAff(x[1])).toBeFalse()
      expect(lb.Harkon.hits[x[2]]).toBe(0)
      expect(tBals.salve).toBeTrue()
    end
    fresh("Harkon", { "scalded" }, { torso = 105 })
    rub(1000, "torso")
    at(1004.5)
    expect(tBals.salve).toBeFalse()
    at(1005.1)
    expect(tBals.salve).toBeTrue()
  end)

  it("the torso salve that takes 6.5 s (hypothermia with timeflux) is one for that long", function()
    fresh("Harkon", { "hypothermia", "timeflux", "anorexia" })
    rub(1000, "torso")
    rub(1005, "legs")
    at(1006)                                           -- a mending at 1005 would have its balance back by now
    expect(tBals.salve).toBeFalse()
    at(1006.6)
    expect(haveAff("hypothermia")).toBeFalse()
    expect(tBals.salve).toBeTrue()
  end)

  it("hypothermia on a scalded target: the cure comes later too, and not to the next target", function()
    fresh("Harkon", { "hypothermia", "scalded" })
    rub(1000, "torso")
    at(1004.5)
    expect(haveAff("hypothermia")).toBeTrue()
    expect(tBals.salve).toBeFalse()
    at(1005.3)
    expect(haveAff("hypothermia")).toBeFalse()
    expect(tBals.salve).toBeTrue()
    for _, x in ipairs({ { "hypothermia" }, { "hypothermia", "timeflux" }, { "calcifiedtorso" }, { "calcifiedtorso", "scalded" },
      { "calcifiedtorso", torso = 210 }, { "calcifiedtorso", "scalded", torso = 210 } }) do
      fresh("Harkon", { x[1], x[2] }, { torso = x.torso or 0 })
      rub(1000, "torso")
      target, tAffs = "Saibel", {}
      resetStatesV3()
      simpleAffsV3 = {}
      tarAffed(x[1])
      at(1006.6)
      expect(haveAff(x[1])).toBeTrue()
    end
  end)

  it("a scalded target's restoration holds the balance longer", function()
    fresh("Harkon", { "scalded", "damagedleftleg", "anorexia" }, { ["left leg"] = 105 })
    rub(1000, "legs")
    rub(1004.5, "body")
    expect(haveAff("anorexia")).toBeTrue()
    rub(1005.9, "body")
    expect(haveAff("anorexia")).toBeFalse()
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
table.contains = tableContains
mock.reset()
if not ok then error(err, 0) end
