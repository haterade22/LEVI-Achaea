--- test_knight_classleads.lua -- three Knight facts from the developers' classleads (2026-12-02)
--
--   * AGONY (52): the healthleech that an Infernal gave cures him of one affliction, at most once in 12 s.
--   * ASSAULT (260): a prone target only. The head goes up one damage level; the torso takes 2, 3 or 4 cracked ribs.
--   * KENA (201): the "impatience is coming" flag ends after 5 s.
--
-- The REAL scripts (V3 tracker, affliction API, dwbRunie) and the REAL patterns and bodies of the triggers run here.
-- Every global this file changes is restored at the end (one shared Lua state).

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains

local ATAXIA = "src_new/scripts/levi_ataxia/levi/ataxia/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local now, timers

local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return (s:gsub("\r\n", "\n")) end

-- One row of the game through one trigger: true when the pattern matches and the body ran.
local function run(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  if not m then return false end
  line, matches = text, m
  assert((loadstring or load)(read(TRIG .. file):match("%]%]%-%-\n(.*)$"), "=" .. file))()
  return true
end

local function pass(seconds)
  now = now + seconds
  for id, x in pairs(timers) do
    if x.at <= now then
      timers[id] = nil
      if type(x.f) == "string" then assert((loadstring or load)(x.f))() else x.f() end
    end
  end
end

local function fresh(who, affs, hits)
  mock.reset()
  now, timers = 1000, {}
  target, tAffs, affTimers = who, {}, {}
  tBals = { salve = true, timers = {} }
  ataxia = { settings = { separator = ";" }, afflictions = {}, vitals = { class = 0 }, getWeapon = function() return "w" end }
  ataxiaTemp = { crushedCheck = { pending = false } }
  resetStatesV3(); resetCureBalancesV3()
  simpleAffsV3 = {}
  local h = { head = 0, torso = 0, ["left arm"] = 0, ["right arm"] = 0, ["left leg"] = 0, ["right leg"] = 0 }
  for k, v in pairs(hits or {}) do h[k] = v end
  lb = { [who] = { hits = h } }
  for _, a in ipairs(affs) do tarAffed(a) end
end

local function count(s, part) local n = 0; for _ in s:gmatch(part) do n = n + 1 end; return n end

local ok, err = pcall(function()
  local nop = function() end
  selectString, fg, resetFormat, cecho, ataxiaEcho, ataxia_boxEcho = nop, nop, nop, nop, nop, nop
  confirmAffV2, predictBal, checkTargetLocks = nop, nop, nop
  combatQueue = function() return "" end
  partyrelay, pariah, gmcp = false, nil, { Char = { Status = { class = "Runewarden" } } }
  table.contains = table.contains or function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
  getEpoch = function() return now end
  tempTimer = function(d, f) local id = #timers + 1; while timers[id] do id = id + 1 end; timers[id] = { at = now + d, f = f }; return id end
  killTimer = function(id) timers[id] = nil; return true end
  isTargeted = function(n) return n == target end
  for _, f in ipairs({ "curing/002_Wide_Groups.lua", "017_Affliction_Management.lua",
      "affliction_tracking_core/007_Branching_State_Tracker.lua", "affliction_tracking_core/008_V3_Integration.lua" }) do
    dofile(ATAXIA .. f)
  end
  dofile("src_new/scripts/levi_ataxia/levi/levi_scripts/dwb_runie/001_DWB_Runie_Logic.lua")

  describe("AGONY cures the Infernal of one affliction", function()
    local AGONY = "passive_active/030_Agony_(Infernal).lua"
    -- kb/raw/logs/2026-10-11_mystor_shikudo-vs-infernal-dwc_win_vNTjvghY.txt:610
    local MIST = "The sanguine mist surrounding Agathon billows and writhes exultantly."

    it("one random cure, in the tracker as well, and the 12 s clock starts", function()
      fresh("Agathon", { "asthma", "clumsiness" })
      expect(run(AGONY, MIST)).toBeTrue()
      expect(ataxiaTemp.randomCure).toBe(1)
      local left = getAffProbabilityV3("asthma") + getAffProbabilityV3("clumsiness")
      expect(math.abs(left - 1) < 0.01).toBeTrue()
      pass(11.9)
      expect(canTargetPassiveV3("passive_agony")).toBeFalse()
      pass(0.2)
      expect(canTargetPassiveV3("passive_agony")).toBeTrue()
    end)

    it("voyria goes first, like with every passive", function()
      fresh("Agathon", { "asthma", "voyria" })
      run(AGONY, MIST)
      expect(haveAff("voyria")).toBeFalse()
      expect(getAffProbabilityV3("asthma")).toBe(1)
    end)

    it("another Infernal's mist cures nothing on our target", function()
      fresh("Crixos", { "asthma" })
      expect(run(AGONY, MIST)).toBeTrue()
      expect(getAffProbabilityV3("asthma")).toBe(1)
      expect(ataxiaTemp.randomCure).toBeNil()
    end)

    it("the row of the strike (from 100 bleeding on, where it only heals) does not match", function()
      expect(TL.anyMatches(TL.patterns(TRIG .. AGONY), "a sanguine mist engulfing its wielder.")).toBeFalse()
    end)
  end)

  describe("ASSAULT: the head takes a damage level, the torso takes ribs", function()
    -- No log holds our own ASSAULT: the row is the one that trigger 197 matched before.
    local function assault(limb)
      return run("197_ASSAULT.lua", "Whirling both of your weapons above your head, you unleash a vicious assault at the "
        .. limb .. " of Agathon.")
    end
    local function ribs() return ataxiaTemp.fractures.crackedribs end

    it("2 ribs with no trauma, and the torso stays at its damage", function()
      fresh("Agathon", {}, { torso = 40 })
      expect(assault("torso")).toBeTrue()
      expect(ribs()).toBe(2)
      expect(lb.Agathon.hits.torso).toBe(40)
      expect(haveAff("mildtrauma")).toBeFalse()
    end)

    it("3 with mild trauma, by the limb counter or by the affliction", function()
      fresh("Agathon", {}, { torso = 120 })
      assault("torso")
      expect(ribs()).toBe(3)
      expect(lb.Agathon.hits.torso).toBe(120)
      fresh("Agathon", { "mildtrauma" })
      assault("torso")
      expect(ribs()).toBe(3)
      expect(haveAff("serioustrauma")).toBeFalse()
    end)

    it("4 with serious trauma, and the ribs add up", function()
      fresh("Agathon", {}, { torso = 200 })
      assault("torso")
      expect(ribs()).toBe(4)
      fresh("Agathon", { "serioustrauma" })
      ataxiaTemp.fractures = { crackedribs = 1 }
      assault("torso")
      expect(ribs()).toBe(5)
    end)

    it("the head goes up one level", function()
      fresh("Agathon", {}, { head = 105 })
      assault("head")
      expect(lb.Agathon.hits.head).toBe(205)
      expect(haveAff("concussion")).toBeTrue()
      fresh("Agathon", {}, { head = 10 })
      assault("head")
      expect(haveAff("damagedhead")).toBeTrue()
      expect(haveAff("concussion")).toBeFalse()
    end)
  end)

  describe("dwbRunie sends ASSAULT at a prone target only", function()
    local BROKEN = { ["left leg"] = 110, ["right leg"] = 110, torso = 110, head = 110 }
    local function round(build, momentum, prone)
      fresh("Agathon", prone and { "prone" } or {}, BROKEN)
      ataxia.vitals.class = momentum
      return dwbRunie[build]()
    end

    it("torso mode: two at 6 momentum, one at 3, none when he stands", function()
      expect(count(round("buildTorsoAttack", 6, true), "assault Agathon torso")).toBe(2)
      expect(count(round("buildTorsoAttack", 3, true), "assault Agathon torso")).toBe(1)
      for _, momentum in ipairs({ 3, 6 }) do
        local atk = round("buildTorsoAttack", momentum, false)
        expect(count(atk, "assault")).toBe(0)
        expect(count(atk, "doublewhirl Agathon torso expend torso expend")).toBe(1)
      end
    end)

    it("pulp mode: a target that got up takes morningstars to the torso, with no ASSAULT", function()
      local atk = round("buildPulpAttack", 5, false)
      expect(count(atk, "assault")).toBe(0)
      expect(count(atk, "doublewhirl Agathon torso torso")).toBe(1)
      expect(count(round("buildPulpAttack", 7, true), "assault Agathon head")).toBe(1)
    end)
  end)

  describe("the KENA flag ends by itself", function()
    -- No log holds KENA. A bystander sees "The sleizak rune flashes bright upon an iron blade in the hand of
    -- Vothaec."; the row of our own blade is the one that trigger 019 matched before.
    local KENA = "The kena rune flashes upon a Scimitar of Eagles as you channel energy into it."
    local F = "runie_dom/019_Incomming_Impatience.lua"

    it("after 5 s without the hit", function()
      fresh("Agathon", {})
      inc_imp = false
      expect(run(F, KENA)).toBeTrue()
      expect(inc_imp).toBeTrue()
      pass(4)
      expect(inc_imp).toBeTrue()
      pass(1.1)
      expect(inc_imp).toBeFalse()
    end)

    it("a second flash gets its own 5 s", function()
      fresh("Agathon", {})
      run(F, KENA); pass(3)
      run(F, KENA); pass(3)
      expect(inc_imp).toBeTrue()
      pass(2.1)
      expect(inc_imp).toBeFalse()
    end)
  end)
end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
table.contains = tableContains
mock.reset()
if not ok then error(err, 0) end
