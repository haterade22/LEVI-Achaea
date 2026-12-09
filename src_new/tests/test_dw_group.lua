--- test_dw_group.lua -- the Depthswalker group round on `sr` (levi_scripts/depthswalker/016, 2026-12-09)
--
-- `sr` on a Depthswalker runs depthswalkerGroup.dispatch(): one `free` queue, each command its own send (no `;` and no
-- `::` inside an entry), the first with ADDCLEARFULL. Rungs: 1 shield -> dagger + shadow strike, 2 fresh mana at or under
-- the dictate threshold -> shadow dictate (once per reading), 3 fresh health at or under the cull number -> degeneration
-- + assert + shadow cull, 4 the damage instill + chrono + shadow reap. `intone tooros` is never sent.
-- The REAL scripts (015, 016), alias and trigger 645 run here. Every global this file changes is restored at the end.

require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains

local fileOk, fileErr = pcall(function()

local now = 1000
getEpoch = function() return now end
local sent, echoed = {}, {}
send = function(cmd) sent[#sent + 1] = cmd end
tempTimer = function() return 1 end
selectString, fg, resetFormat = function() end, function() end, function() end
function ataxiaEcho(t) echoed[#echoed + 1] = t end
leviEcho = function(_, t) echoed[#echoed + 1] = t end
table.contains = table.contains or function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end

local TAFFS = {}
haveAff = function(a) return TAFFS[a] == true end
getAffProbabilityV3 = function(a) return TAFFS[a] and 1 or 0 end
affConfigV3 = nil
getLockStatusV3 = nil
reboundHold = nil
local BOOST = false
haveWord = function(w) return BOOST and w == "boost" end
ataxia_scythe = function() return "scythe9" end
depthswalkerQueue = function() return "" end
isTargeted = function(w) return type(w) == "string" and type(target) == "string" and w:lower() == target:lower() end
ataxia_assessFree, ataxia_contemplateFree = nil, nil
calculateDictate = function() end

local LEVI = "src_new/scripts/levi_ataxia/levi/"
local A = "src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua"
local T = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end
local function body(p) return assert((loadstring or load)(read(p):match("%]%]%-%-\r?\n(.*)$"), "=" .. p)) end

local function reset()
  sent, echoed = {}, {}
  now = now + 100
  target = "Bob"
  TAFFS = {}
  tAffs = {}
  pm, php, haveshadow = 100, 100, false
  BOOST = false
  envenomList = {}
  ataxiaTemp = {}
  tdeliverance = nil
  ataxia = { settings = { separator = ";" }, playersHere = { "Bob", "Ada" }, vitals = {}, afflictions = {} }
  gmcp = { Char = { Vitals = { bal = "1", eq = "1" }, Status = { class = "Depthswalker" } } }
  combatQueue = function() return "" end
  ataxiaWhy = nil
  depthswalker = nil
  depthswalkerGroup = nil
  dofile(LEVI .. "levi_scripts/depthswalker/015_CC_Depthswalker.lua")
  dofile(LEVI .. "levi_scripts/depthswalker/016_DW_Group.lua")
  depthswalker.state.lastTarget = "Bob"
end

local function sr() sent = {}; body(A)() end
local function aff(...) for _, a in ipairs({ ... }) do TAFFS[a] = true end end
-- Our CONTEMPLATE line through the REAL trigger 645.
local function contemplate(who, cur, max)
  local text = who .. "'s mana stands at " .. cur .. "/" .. max .. "."
  local m = TL.captures(TL.patterns(T .. "645_Contemplate.lua"), text)
  assert(m, "645 does not take: " .. text)
  line, matches = text, m
  body(T .. "645_Contemplate.lua")()
  pm = 100 -- the solo global must not matter to a rung
end
-- A health reading as ASSESS (trigger 698 / ataxia_targetHealthCalled) leaves it.
local function assessed(who, pct)
  ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = pct, who, now
end

local Q1, QN = "queue addclearfull free ", "queue add free "
-- The entries of the round without the three wields and the riders.
local function mainEntries()
  local out = {}
  for _, c in ipairs(sent) do
    local e = c:gsub("^queue addclearfull free ", ""):gsub("^queue add free ", "")
    if not (e:find("^wield ") or e:find("^wipe ") or e:find("^assess ") or e:find("^contemplate ")) then out[#out + 1] = e end
  end
  return out
end
local function joined() return table.concat(mainEntries(), " | ") end

describe("dw group: routing and guards", function()
  it("sr on a Depthswalker sends through depthswalkerGroup; first entry is ADDCLEARFULL", function()
    reset()
    sr()
    expect(sent[1]).toBe(Q1 .. "wield left scythe9")
    expect(sent[2]).toBe(QN .. "wield right shield")
    expect(sent[3]).toBe(QN .. "wipe scythe9")
  end)

  it("sr on another class never calls depthswalkerGroup", function()
    reset()
    gmcp.Char.Status.class = "Magi"
    local called = false
    magi = { offense = { setMode = function() end, dispatch = function() end } }
    local real = depthswalkerGroup.dispatch
    depthswalkerGroup.dispatch = function() called = true end
    local ok, e = pcall(sr)
    depthswalkerGroup.dispatch, magi = real, nil
    if not ok then error(e) end
    expect(called).toBeFalse()
  end)

  it("sr on a Depthswalker with depthswalkerGroup not loaded says so and sends nothing", function()
    reset()
    depthswalkerGroup = nil
    sr()
    expect(#sent).toBe(0)
    expect(echoed[#echoed]:find("depthswalker/016", 1, true) ~= nil).toBeTrue()
  end)

  local function held(name, mutate)
    it("guard: " .. name .. " holds with a reason and sends nothing", function()
      reset()
      local log = {}
      ataxiaWhy = {
        live = function() return true end, on = function() return true end, open = function() end,
        state = function() return { stack = { "pvp" }, frames = { pvp = {} } } end,
        hold = function(why, ...) log[#log + 1] = string.format(why, ...) end,
        skip = function() end, pick = function() end,
      }
      mutate()
      sent = {}
      depthswalkerGroup.dispatch()
      expect(#sent).toBe(0)
      expect(#log).toBe(1)
    end)
  end
  held("not a Depthswalker", function() gmcp.Char.Status.class = "Magi" end)
  held("no target", function() target = "" end)
  held("aeon", function() ataxia.afflictions.aeon = true end)
  held("we are paralysed", function() ataxia.afflictions.paralysis = true end)
  held("balance down", function() gmcp.Char.Vitals.bal = "0" end)
  held("equilibrium down", function() gmcp.Char.Vitals.eq = "0" end)
  held("target not here (no nt)", function() ataxia.playersHere = { "Ada" } end)
  held("rebound hold", function() reboundHold = { gate = function() return true end } end)
  held("prone-shield hold", function() ataxia_proneShieldHolding = function() return true end end)
  held("Deliverance", function() combatQueue = function() tdeliverance = true; return "cq all;" end end)
  held("combatQueue changed the target", function() combatQueue = function() target = "Ada"; return "nt;" end end)

  it("an absent target never expands the nt alias", function()
    reset()
    local expanded = false
    local realExpand = expandAlias
    expandAlias = function() expanded = true end
    ataxia.playersHere = { "Ada" }
    sr()
    expandAlias = realExpand
    expect(expanded).toBeFalse()
    expect(#sent).toBe(0)
  end)

  it("after the guard tests: restore", function()
    reboundHold, ataxia_proneShieldHolding = nil, nil
  end)
end)

describe("dw group: queue shape", function()
  it("combatQueue's raw commands go first as their own send; no separator inside a queue entry", function()
    reset()
    combatQueue = function() return "g body;g gold;stand;" end
    sr()
    expect(sent[1]).toBe("g body;g gold;stand")
    expect(sent[2]).toBe(Q1 .. "wield left scythe9")
    for i = 3, #sent do
      expect(sent[i]:sub(1, #QN)).toBe(QN)
      expect(sent[i]:find(";", 1, true)).toBeNil()
      expect(sent[i]:find("::", 1, true)).toBeNil()
    end
    expect(sent[#sent]).toBe(QN .. "contemplate Bob")
    expect(sent[#sent - 1]).toBe(QN .. "assess Bob")
  end)

  it("exactly one addclearfull per round, and it is the first queue line", function()
    reset()
    sr()
    local n = 0
    for _, c in ipairs(sent) do if c:find("addclearfull", 1, true) then n = n + 1 end end
    expect(n).toBe(1)
    expect(sent[1]:sub(1, #Q1)).toBe(Q1)
  end)

  it("a round sets envenomList for triggers 481/486 and the instill selection", function()
    reset()
    sr()
    expect(envenomList[1]).toBe("curare")
    expect(depthswalker.selections.instill).toBe("degeneration")
  end)
end)

describe("dw group: the rungs", function()
  it("1. shield: dagger wield, wipe, shadow strike; nothing else of the main", function()
    reset()
    aff("shield")
    contemplate("Bob", 10, 100)
    assessed("Bob", 10)
    sr()
    expect(sent[1]).toBe(Q1 .. "wield left scythe9")
    expect(sent[2]).toBe(QN .. "wield right dagger")
    expect(sent[3]).toBe(QN .. "wipe scythe9")
    expect(joined()).toBe("shadow strike Bob")
    expect(#envenomList).toBe(0)
  end)

  it("2. fresh mana at or under the dictate threshold: shadow dictate", function()
    reset()
    contemplate("Bob", 40, 100)
    sr()
    expect(joined()).toBe("shadow dictate Bob")
    reset()
    contemplate("Bob", 41, 100)
    sr()
    expect(joined():find("dictate", 1, true)).toBeNil()
  end)

  it("2. the threshold is solo's: 5 more for each amplifier at 70 percent", function()
    reset()
    aff("depression", "shadowmadness")
    contemplate("Bob", 50, 100)
    sr()
    expect(joined()).toBe("shadow dictate Bob")
  end)

  it("2. dictate once per reading; a new reading dictates again", function()
    reset()
    contemplate("Bob", 30, 100)
    sr()
    expect(joined()).toBe("shadow dictate Bob")
    now = now + 1
    sr()
    expect(joined():find("dictate", 1, true)).toBeNil()
    now = now + 1
    contemplate("Bob", 28, 100)
    sr()
    expect(joined()).toBe("shadow dictate Bob")
  end)

  it("2. a stale (over 8 s) or another person's reading does not dictate", function()
    reset()
    contemplate("Bob", 25, 100)
    now = now + 9
    sr()
    expect(joined():find("dictate", 1, true)).toBeNil()
    reset()
    contemplate("Ada", 25, 100)
    sr()
    expect(joined():find("dictate", 1, true)).toBeNil()
  end)

  it("2. a solo pm of 10 with no reading of this target does not dictate", function()
    reset()
    pm = 10
    sr()
    expect(joined():find("dictate", 1, true)).toBeNil()
  end)

  it("3. fresh health at or under the cull number: degeneration, assert, shadow cull with the first venom", function()
    reset()
    assessed("Bob", 35)
    sr()
    expect(joined()).toBe("shadow instill scythe with degeneration | chrono assert | shadow cull Bob curare")
    expect(envenomList[1]).toBe("curare")
    reset()
    assessed("Bob", 36)
    sr()
    expect(joined():find("cull", 1, true)).toBeNil()
  end)

  it("3. a stale or another person's health reading does not cull; the solo php does not matter", function()
    reset()
    assessed("Bob", 10)
    now = now + 9
    sr()
    expect(joined():find("cull", 1, true)).toBeNil()
    reset()
    assessed("Ada", 10)
    sr()
    expect(joined():find("cull", 1, true)).toBeNil()
    reset()
    php = 5
    sr()
    expect(joined():find("cull", 1, true)).toBeNil()
  end)

  it("3. the cull number is solo's depthswalker.config.cullHealthThreshold", function()
    reset()
    depthswalker.config.cullHealthThreshold = 20
    assessed("Bob", 25)
    sr()
    expect(joined():find("cull", 1, true)).toBeNil()
    assessed("Bob", 20)
    sr()
    expect(joined():find("shadow cull Bob", 1, true) ~= nil).toBeTrue()
  end)

  it("dictate comes before cull; a shield before both", function()
    reset()
    contemplate("Bob", 10, 100)
    assessed("Bob", 10)
    sr()
    expect(joined()).toBe("shadow dictate Bob")
  end)

  it("4. no clumsiness: degeneration, assert, reap curare", function()
    reset()
    sr()
    expect(joined()).toBe("shadow instill scythe with degeneration | chrono assert | shadow reap Bob curare")
  end)

  it("4. clumsiness up and no shadow: the leach instill; the shadow claimed: degeneration again", function()
    reset()
    aff("clumsiness")
    sr()
    expect(joined()).toBe("shadow instill scythe with leach | chrono assert | shadow reap Bob curare")
    reset()
    aff("clumsiness")
    haveshadow = true
    sr()
    expect(joined()).toBe("shadow instill scythe with degeneration | chrono assert | shadow reap Bob curare")
  end)

  it("4. chrono loop boost only on the leach conversion with the boost, and then no venom", function()
    reset()
    aff("clumsiness", "healthleech", "parasite")
    BOOST = true
    sr()
    expect(joined()).toBe("shadow instill scythe with leach | chrono loop boost | shadow reap Bob")
    expect(#envenomList).toBe(0)
    -- without the boost word: assert
    reset()
    aff("clumsiness", "healthleech", "parasite")
    sr()
    expect(joined()).toBe("shadow instill scythe with leach | chrono assert | shadow reap Bob curare")
    -- manaleech already up: the next leach is the capstone, no loop
    reset()
    aff("clumsiness", "healthleech", "parasite", "manaleech")
    BOOST = true
    sr()
    expect(joined()).toBe("shadow instill scythe with leach | chrono assert | shadow reap Bob curare")
    -- timeloop already on the target
    reset()
    aff("clumsiness", "healthleech", "parasite", "timeloop")
    BOOST = true
    sr()
    expect(joined()).toBe("shadow instill scythe with leach | chrono assert | shadow reap Bob curare")
    -- a degeneration round never loops, boost or not
    reset()
    aff("clumsiness", "healthleech")
    haveshadow = true
    BOOST = true
    sr()
    expect(joined()).toBe("shadow instill scythe with degeneration | chrono assert | shadow reap Bob curare")
  end)

  it("never `intone tooros`, in any rung", function()
    local cases = {
      function() aff("shield") end,
      function() contemplate("Bob", 10, 100) end,
      function() assessed("Bob", 5) end,
      function() contemplate("Bob", 10, 100); assessed("Bob", 5) end,
      function() aff("clumsiness", "healthleech", "parasite"); BOOST = true end,
      function() aff("clumsiness"); haveshadow = true end,
      function() end,
    }
    for i, setup in ipairs(cases) do
      reset()
      setup()
      sr()
      expect(#sent > 0).toBeTrue()
      for _, c in ipairs(sent) do
        if c:find("tooros", 1, true) or c:find("intone", 1, true) then error("case " .. i .. " sent: " .. c) end
      end
    end
  end)
end)

describe("dw group: the venom order", function()
  local function venomAfter(...)
    reset()
    aff(...)
    sr()
    return joined():match("shadow reap Bob (%a+)$")
  end
  it("curare, kalmia, prefarar, gecko, slike, vernalius: the first the target lacks", function()
    expect(venomAfter()).toBe("curare")
    expect(venomAfter("paralysis")).toBe("kalmia")
    expect(venomAfter("paralysis", "asthma")).toBe("prefarar")
    expect(venomAfter("paralysis", "asthma", "sensitivity")).toBe("gecko")
    expect(venomAfter("paralysis", "asthma", "sensitivity", "slickness")).toBe("slike")
    expect(venomAfter("paralysis", "asthma", "sensitivity", "slickness", "anorexia")).toBe("vernalius")
    expect(venomAfter("paralysis", "asthma", "sensitivity", "slickness", "anorexia", "weariness")).toBe("kalmia")
  end)

  it("every venom of the list gives the affliction venom_to_aff says (the existing helper)", function()
    local ok = pcall(dofile, LEVI .. "ataxia/ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua")
    expect(ok and venom_to_aff ~= nil).toBeTrue()
    for _, row in ipairs(depthswalkerGroup.VENOMS) do
      expect(venom_to_aff(row[1])).toBe(row[2])
    end
  end)

  it("curare is never picked with a depression or madness instill", function()
    reset()
    expect(depthswalkerGroup.pickVenom("depression")).toBe("kalmia")
    expect(depthswalkerGroup.pickVenom("madness")).toBe("kalmia")
    expect(depthswalkerGroup.pickVenom("leach")).toBe("curare")
    expect(depthswalkerGroup.pickVenom("degeneration")).toBe("curare")
  end)
end)

describe("dw group: assess and contemplate riders", function()
  it("contemplate once per 4 s per target, and not while the reading of this target is fresh", function()
    reset()
    sr()
    expect(sent[#sent]).toBe(QN .. "contemplate Bob")
    now = now + 2
    sr()
    expect(sent[#sent]:find("contemplate", 1, true)).toBeNil()
    now = now + 3
    sr()
    expect(sent[#sent]).toBe(QN .. "contemplate Bob")
    -- a reading younger than 4 s: no contemplate even when the throttle is open
    reset()
    contemplate("Bob", 90, 100)
    now = now + 1
    sr()
    for _, c in ipairs(sent) do expect(c:find("contemplate", 1, true)).toBeNil() end
    now = now + 4
    sr()
    expect(sent[#sent]).toBe(QN .. "contemplate Bob")
  end)

  it("assess once per 4 s per target, and only with config.assess (solo's dwassess)", function()
    reset()
    sr()
    expect(sent[#sent - 1]).toBe(QN .. "assess Bob")
    now = now + 2
    sr()
    for _, c in ipairs(sent) do expect(c:find("assess", 1, true)).toBeNil() end
    now = now + 3
    sr()
    expect(sent[#sent - 1]).toBe(QN .. "assess Bob")
    reset()
    depthswalker.config.assess = false
    sr()
    for _, c in ipairs(sent) do expect(c:find("assess", 1, true)).toBeNil() end
  end)

  it("the target switch resets the throttles by name (Ada is her own)", function()
    reset()
    sr()
    target = "Ada"
    sr()
    expect(sent[#sent]).toBe(QN .. "contemplate Ada")
  end)
end)

describe("dw group: decision log and solo untouched", function()
  it("every pick writes the rung and the reason", function()
    reset()
    local picks = {}
    ataxiaWhy = {
      live = function() return true end, on = function() return true end, open = function() end,
      state = function() return { stack = { "pvp" }, frames = { pvp = {} } } end,
      hold = function() end, skip = function() end,
      pick = function(name, fmt, ...) picks[#picks + 1] = { name = name, text = string.format(fmt, ...) } end,
    }
    contemplate("Bob", 30, 100)
    sr()
    local mine = {}
    for _, p in ipairs(picks) do if p.name:find("^rung ") then mine[#mine + 1] = p end end
    picks = mine
    expect(#picks).toBe(1)
    expect(picks[1].name).toBe("rung 2 dictate")
    expect(picks[1].text:find("dictate threshold", 1, true) ~= nil).toBeTrue()
  end)

  it("solo dispatch still builds the old chain (zz is not changed)", function()
    reset()
    aff("clumsiness")
    depthswalker.state.mode = "damage"
    depthswalker.selections.instill, depthswalker.selections.venom = "degeneration", "curare"
    local atk = depthswalker.buildAttack()
    expect(atk:find("shadow reap Bob", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("dw group: trigger 645", function()
  it("writes the reading of the line's person", function()
    reset()
    contemplate("Ada", 40, 80)
    expect(ataxiaTemp.manaReading.who).toBe("ada")
    expect(ataxiaTemp.manaReading.pct).toBe(50)
  end)
end)

end)

-- Restore every global this file changed or made, also after an early failure.
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do
  if _G[k] ~= v then _G[k] = v end
end
table.contains = tableContains
if not fileOk then error("test_dw_group.lua stopped early: " .. tostring(fileErr)) end
