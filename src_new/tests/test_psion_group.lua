--- test_psion_group.lua -- the Psion group round on `sr` (levi_scripts/psion/002, 2026-12-09)
--
-- `sr` on a Psion runs psionGroup.dispatch(): one `free` queue, each command its own send (no `;` and no `::` inside an
-- entry), the first with ADDCLEARFULL. Main action by rung (0 arms out, 1 shield, 2 fresh mana BELOW 30, 3 deconstruct,
-- 4 rebounding, 5 stand, 6 prone and no impatience, 7 deathblow); riders: transcend at 100 only, the prepare only when it
-- differs from the game's last "You prepare" line (tprepare), ASSESS/CONTEMPLATE by trait, BEFORE the main action and
-- no contemplate before overhand or deathblow (triggers 517/522 send it on the hit). The mana reading is trigger 645's ataxiaTemp.manaReading (real pattern and body).
-- The REAL scripts, alias and trigger run here. Every global this file changes is restored at the end.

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
checkAffList = function(list, n) local c = 0 for _, a in ipairs(list) do if TAFFS[a] then c = c + 1 end end return c >= n end
reboundHold = nil
local ARMS, ASSESS_FREE, CONTEMPLATE_FREE = false, true, true
ataxia_selfArmsOut = function() return ARMS end
ataxia_assessFree = function() return ASSESS_FREE end
ataxia_contemplateFree = function() return CONTEMPLATE_FREE end
ataxia_isClass = function(c) return c == "psion" end
ataxia_boxEcho = function() end
deleteLine, cecho = function() end, function() end
ataxia_paused = function() return false end
ataxia_resetTargetBals, twohanded_resetFractures = function() end, function() end
ataxiaToggle, expandAlias, resetStatesV3 = function() end, function() end, nil
isTargeted = function(w) return type(w) == "string" and type(target) == "string" and w:lower() == target:lower() end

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
  pm, lightbind = 100, false
  ARMS, ASSESS_FREE, CONTEMPLATE_FREE = false, false, false
  reboundHold, ataxia_proneShieldHolding, ataxia_proneShieldHeldSay = nil, nil, nil
  tprepare = nil
  ataxiaTemp = {}
  tdeliverance = nil
  ataxia = { settings = { separator = ";" }, playersHere = { "Bob", "Ada" }, vitals = {}, afflictions = {} }
  gmcp = { Char = { Vitals = { bal = "1", eq = "1" }, Status = { class = "Psion" } } }
  combatQueue = function() return "" end
  ataxiaWhy = nil
  psionGroup = nil
  psion = nil
  dofile(LEVI .. "levi_scripts/psion/001_Levi_Psion_Logic.lua")
  dofile(LEVI .. "levi_scripts/psion/002_Psion_Group.lua")
end

local function sr() sent = {}; body(A)() end
local function count(word) local n = 0 for _, c in ipairs(sent) do if c:find(word, 1, true) then n = n + 1 end end return n end
local function at(cmd) for i, c in ipairs(sent) do if c == "queue add free " .. cmd or c == "queue addclearfull free " .. cmd then return i end end return nil end
-- The game's "You prepare ..." line through the REAL trigger (it sets tprepare).
local function youPrepare(x)
  local text = "You prepare to alter future creations to possess the " .. x .. " modification."
  local m = TL.captures(TL.patterns(T .. "prepare/001_Prepare_Capture.lua"), text)
  assert(m, "prepare trigger does not take: " .. text)
  line, matches = text, m
  body(T .. "prepare/001_Prepare_Capture.lua")()
end
local function fire(file, who, text)
  line, matches = text or "", { text or "", who }
  body(T .. file)()
end
local function aff(...) for _, a in ipairs({ ... }) do TAFFS[a] = true end end
-- Our CONTEMPLATE line through the REAL trigger 645.
local function contemplate(who, cur, max)
  local text = who .. "'s mana stands at " .. cur .. "/" .. max .. "."
  local m = TL.captures(TL.patterns(T .. "645_Contemplate.lua"), text)
  assert(m, "645 does not take: " .. text)
  line, matches = text, m
  body(T .. "645_Contemplate.lua")()
end

local Q1, QN = "queue addclearfull free ", "queue add free "
local W = QN .. "wield right shield"
-- the round's main line is the entry before the first assess/contemplate; here ASSESS and CONTEMPLATE are off
local function last() return sent[#sent] end

describe("psion group: routing and guards", function()
  it("sr on a Psion sends through psionGroup; first entry is ADDCLEARFULL", function()
    reset()
    aff("paralysis", "asthma", "haemophilia", "clumsiness", "epilepsy", "prone", "impatience")
    sr()
    expect(sent[1]).toBe(Q1 .. "wield right shield")
    expect(last()).toBe(QN .. "weave deathblow Bob")
  end)

  it("sr on another class never calls psionGroup", function()
    reset()
    gmcp.Char.Status.class = "Magi"
    local called = false
    magi = { offense = { setMode = function() end, dispatch = function() end } }
    local real = psionGroup.dispatch
    psionGroup.dispatch = function() called = true end
    local ok, e = pcall(sr)
    psionGroup.dispatch, magi = real, nil
    if not ok then error(e) end
    expect(called).toBeFalse()
  end)

  it("sr on a Psion with psionGroup not loaded says so and sends nothing", function()
    reset()
    psionGroup = nil
    sr()
    expect(#sent).toBe(0)
    expect(echoed[#echoed]:find("psion/002", 1, true) ~= nil).toBeTrue()
  end)

  local function held(name, mutate, reason)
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
      psionGroup.dispatch()
      expect(#sent).toBe(0)
      expect(#log).toBe(1)
      expect(log[1]:find(reason, 1, true) ~= nil).toBeTrue()
    end)
  end
  -- the alias would not route a Magi here: the guard tests call the dispatcher directly
  held("not a Psion", function() gmcp.Char.Status.class = "Magi" end, "not Psion")
  held("no target", function() target = "" end, "no target set")
  held("aeon", function() ataxia.afflictions.aeon = true end, "in aeon")
  held("we are paralysed (P5)", function() ataxia.afflictions.paralysis = true end, "we are paralysed")
  held("balance down", function() gmcp.Char.Vitals.bal = "0" end, "balance 0, equilibrium 1")
  held("equilibrium down", function() gmcp.Char.Vitals.eq = "0" end, "balance 1, equilibrium 0")
  held("target not here", function() ataxia.playersHere = { "Ada" } end, "is not in ataxia.playersHere")
  held("rebound hold", function() reboundHold = { gate = function() return true end } end, "rebound hold")
  held("prone-shield hold", function() ataxia_proneShieldHolding = function() return true end end, "prone-shield hold")
  held("Deliverance", function() combatQueue = function() tdeliverance = true; return "cq all;" end end, "Deliverance on")
  held("combatQueue changed the target", function() combatQueue = function() target = "Ada"; return "nt;" end end, "Deliverance on")
end)

describe("psion group: queue shape", function()
  it("combatQueue's raw commands go first as their own send; no separator inside a queue entry", function()
    reset()
    combatQueue = function() return "g body;g gold;stand;" end
    aff("paralysis", "asthma", "haemophilia", "clumsiness", "epilepsy", "criticalmind", "criticalbody")
    ASSESS_FREE, CONTEMPLATE_FREE = true, true
    sr()
    expect(sent[1]).toBe("g body;g gold;stand")
    expect(sent[2]).toBe(Q1 .. "wield right shield")
    expect(#sent > 2).toBeTrue()
    for i = 3, #sent do
      expect(sent[i]:sub(1, #QN)).toBe(QN)
      expect(sent[i]:find(";", 1, true)).toBeNil()
      expect(sent[i]:find("::", 1, true)).toBeNil()
    end
    expect(sent[3]).toBe(QN .. "assess Bob")
    expect(sent[4]).toBe(QN .. "contemplate Bob")
    expect(sent[#sent]).toBe(QN .. "weave deconstruct Bob")
  end)

  it("assess and contemplate once per 4 s per target, and only with the trait", function()
    reset()
    aff("criticalmind", "criticalbody")
    ASSESS_FREE, CONTEMPLATE_FREE = true, true
    sr()
    expect(count("contemplate Bob")).toBe(1)
    expect(count("assess Bob")).toBe(1)
    now = now + 2
    sr()
    expect(#sent > 0).toBeTrue()
    expect(count("contemplate")).toBe(0)
    expect(count("assess")).toBe(0)
    now = now + 3
    sr()
    expect(count("contemplate Bob")).toBe(1)
    reset()
    aff("criticalmind", "criticalbody")
    sr()
    expect(#sent > 0).toBeTrue()
    expect(count("assess") + count("contemplate")).toBe(0)
    expect(ataxiaTemp.psionGroup.assessAt.bob).toBeNil()
    expect(ataxiaTemp.psionGroup.contemplateAt.bob).toBeNil()
  end)

  it("P7: the riders go BEFORE the main action", function()
    reset()
    aff("criticalmind", "criticalbody")
    ASSESS_FREE, CONTEMPLATE_FREE = true, true
    sr()
    expect(at("wield right shield") < at("assess Bob")).toBeTrue()
    expect(at("assess Bob") < at("contemplate Bob")).toBeTrue()
    expect(at("contemplate Bob") < at("weave deconstruct Bob")).toBeTrue()
  end)

  -- Review of 76cec12d: 517's pattern may never match our overhand line ("head of", not "face of"), and 522's line is not
  -- captured: the round asks itself before overhand and deathblow too.
  it("the contemplate rider also goes before overhand and deathblow (not left to 517/522)", function()
    reset()
    ASSESS_FREE, CONTEMPLATE_FREE = true, true
    sr()
    expect(at("weave overhand Bob") ~= nil).toBeTrue()
    expect(at("contemplate Bob") < at("weave overhand Bob")).toBeTrue()
    expect(at("assess Bob") < at("weave overhand Bob")).toBeTrue()
    reset()
    aff("prone", "impatience")
    ASSESS_FREE, CONTEMPLATE_FREE = true, true
    sr()
    expect(at("weave deathblow Bob") ~= nil).toBeTrue()
    expect(at("contemplate Bob") < at("weave deathblow Bob")).toBeTrue()
    expect(ataxiaTemp.psionGroup.contemplateAt.bob ~= nil).toBeTrue()
  end)

  -- Review of 76cec12d (HIGH): the paralysis hold came before combatQueue, the only sender of the Psion lock escape.
  it("paralysed: combatQueue's commands (the tree escape) still go out; no queue round", function()
    reset()
    ataxia.afflictions.paralysis = true
    combatQueue = function() return "cq all;psi manipulate touch tree;" end
    sr()
    expect(#sent).toBe(1)
    expect(sent[1]).toBe("cq all;psi manipulate touch tree")
  end)
end)

describe("psion group: the rungs", function()
  local function main() return last() end
  it("0. both arms out, under full transcendence: the direct `psi <x>`; no shield wield", function()
    reset()
    ARMS = true
    aff("shield")
    ataxiaTemp.transcendence = 50
    sr()
    expect(#sent).toBe(1)
    expect(sent[1]).toBe(Q1 .. "psi muddle Bob")
    reset()
    ARMS = true
    ataxiaTemp.transcendence = 99
    aff("muddled")
    sr()
    expect(sent[1]).toBe(Q1 .. "psi shatter Bob")
  end)

  it("0. both arms out at transcendence 100: `psi transcend <x>`, one psionic, never two excises", function()
    reset()
    ARMS = true
    ataxiaTemp.transcendence = 100
    sr()
    expect(#sent).toBe(1)
    expect(sent[1]).toBe(Q1 .. "psi transcend muddle Bob")
    reset()
    ARMS = true
    ataxiaTemp.transcendence = 100
    contemplate("Bob", 20, 100)
    sr()
    expect(#sent).toBe(1)
    expect(sent[1]).toBe(Q1 .. "psi transcend excise Bob")
  end)

  it("0. both arms out, the excise follows the FRESH reading of this target, not pm", function()
    reset()
    ARMS = true
    pm = 10
    sr()
    expect(sent[1]).toBe(Q1 .. "psi muddle Bob")
    reset()
    ARMS = true
    contemplate("Bob", 20, 100)
    sr()
    expect(sent[1]).toBe(Q1 .. "psi excise Bob")
    reset()
    ARMS = true
    contemplate("Bob", 30, 100)
    sr()
    expect(sent[1]).toBe(Q1 .. "psi muddle Bob")
    reset()
    ARMS = true
    contemplate("Bob", 20, 100)
    now = now + 9
    sr()
    expect(sent[1]).toBe(Q1 .. "psi muddle Bob")
  end)

  it("1. shield: cleave, before excise and deconstruct", function()
    reset()
    aff("shield", "criticalmind", "criticalbody")
    contemplate("Bob", 10, 100)
    sr()
    expect(main()).toBe(QN .. "weave cleave Bob")
  end)

  it("2. fresh mana strictly BELOW 30 (not floored): psi excise", function()
    reset()
    contemplate("Bob", 25, 100)
    sr()
    expect(main()).toBe(QN .. "psi excise Bob")
    reset()
    contemplate("Bob", 299, 1000)
    sr()
    expect(main()).toBe(QN .. "psi excise Bob")
    reset()
    contemplate("Bob", 30, 100)
    sr()
    expect(main()).toBe(QN .. "weave overhand Bob")
    reset()
    contemplate("Bob", 301, 1000)
    sr()
    expect(main()).toBe(QN .. "weave overhand Bob")
  end)

  it("2. a stale (over 8 s) or another person's reading does not excise", function()
    reset()
    contemplate("Bob", 25, 100)
    now = now + 9
    sr()
    expect(main()).toBe(QN .. "weave overhand Bob")
    reset()
    contemplate("Ada", 25, 100)
    sr()
    expect(main()).toBe(QN .. "weave overhand Bob")
  end)

  it("3. two critical unweaves: deconstruct", function()
    reset()
    aff("criticalmind", "criticalbody")
    sr()
    expect(main()).toBe(QN .. "weave deconstruct Bob")
  end)

  it("4. rebounding without a shield: cleave; with cleaveRebounding false: no cleave", function()
    reset()
    aff("rebounding")
    sr()
    expect(main()).toBe(QN .. "weave cleave Bob")
    reset()
    aff("rebounding")
    psionGroup.config.cleaveRebounding = false
    sr()
    expect(main()).toBe(QN .. "weave overhand Bob")
    psionGroup.config.cleaveRebounding = true
  end)

  it("4b. lightbind rung only when configured and not lightbound", function()
    reset()
    psionGroup.config.lightbind = true
    sr()
    expect(main()).toBe(QN .. "enact lightbind Bob")
    lightbind = true
    sr()
    expect(main()).toBe(QN .. "weave overhand Bob")
    psionGroup.config.lightbind = false
  end)

  it("5. standing target: overhand", function()
    reset()
    sr()
    expect(main()).toBe(QN .. "weave overhand Bob")
  end)

  it("6. prone and no impatience: overhand; with impatience: deathblow (7)", function()
    reset()
    aff("prone")
    sr()
    expect(main()).toBe(QN .. "weave overhand Bob")
    reset()
    aff("prone", "impatience")
    sr()
    expect(main()).toBe(QN .. "weave deathblow Bob")
  end)
end)

describe("psion group: the riders", function()
  it("transcend only at 100: excise when fresh mana is under 30, blast with the affs, else shatter", function()
    reset()
    ataxiaTemp.transcendence = 99
    sr()
    expect(#sent > 0).toBeTrue()
    expect(count("transcend")).toBe(0)
    reset()
    ataxiaTemp.transcendence = 100
    sr()
    expect(sent[2]).toBe(QN .. "psi transcend shatter Bob")
    reset()
    ataxiaTemp.transcendence = 100
    aff("impatience", "stupidity", "blackout")
    sr()
    expect(sent[2]).toBe(QN .. "psi transcend blast Bob")
    reset()
    ataxiaTemp.transcendence = 100
    contemplate("Bob", 20, 100)
    sr()
    expect(sent[2]).toBe(QN .. "psi transcend excise Bob")
  end)

  it("P3: the excise rider means no excise rung in the same round", function()
    reset()
    ataxiaTemp.transcendence = 100
    contemplate("Bob", 20, 100)
    sr()
    expect(count("psi transcend excise Bob")).toBe(1)
    expect(count("psi excise")).toBe(0)
    expect(last()).toBe(QN .. "weave overhand Bob")
    -- without full transcendence the excise rung is the main action
    reset()
    ataxiaTemp.transcendence = 99
    contemplate("Bob", 20, 100)
    sr()
    expect(count("psi excise Bob")).toBe(1)
    expect(last()).toBe(QN .. "psi excise Bob")
  end)

  it("P4: the prepare compares with the game's line (tprepare), not with a send-time stamp", function()
    reset()
    sr()
    expect(sent[2]).toBe(QN .. "weave prepare disruption")
    -- nothing confirmed: the next round sends it again (refused or unexecuted)
    sr()
    expect(sent[2]).toBe(QN .. "weave prepare disruption")
    expect(ataxiaTemp.psionGroup.prepared).toBeNil()
    youPrepare("disruption")
    expect(tprepare).toBe("disruption")
    sr()
    expect(#sent > 0).toBeTrue()
    expect(count("prepare")).toBe(0)
    aff("paralysis")
    sr()
    expect(sent[2]).toBe(QN .. "weave prepare vapours")
    youPrepare("vapours")
    sr()
    expect(count("prepare")).toBe(0)
  end)

  it("prepare: vapours is skipped when the main action is deathblow", function()
    reset()
    aff("paralysis", "prone", "impatience")
    sr()
    expect(last()).toBe(QN .. "weave deathblow Bob")
    expect(sent[2]).toBe(QN .. "weave prepare laceration")
  end)

  it("prepare: none when every aff is on, none with arms out", function()
    reset()
    aff("paralysis", "asthma", "haemophilia", "clumsiness", "epilepsy")
    sr()
    expect(#sent > 0).toBeTrue()
    expect(count("prepare")).toBe(0)
    reset()
    ARMS = true
    sr()
    expect(#sent > 0).toBeTrue()
    expect(count("prepare")).toBe(0)
  end)

  it("P6: insubstantial while the target reflects (main is not a cleave)", function()
    reset()
    psion.onReflection("Bob")
    sr()
    expect(sent[2]).toBe(QN .. "weave prepare insubstantial")
    expect(last()).toBe(QN .. "weave overhand Bob")
  end)

  it("P6: insubstantial on rebounding when the main action is not a cleave (cleaveRebounding off, or an excise)", function()
    reset()
    aff("rebounding")
    psionGroup.config.cleaveRebounding = false
    sr()
    psionGroup.config.cleaveRebounding = true
    expect(sent[2]).toBe(QN .. "weave prepare insubstantial")
    expect(last()).toBe(QN .. "weave overhand Bob")
    reset()
    aff("rebounding")
    contemplate("Bob", 20, 100)
    sr()
    expect(last()).toBe(QN .. "psi excise Bob")
    expect(sent[2]).toBe(QN .. "weave prepare insubstantial")
  end)

  it("P6: never insubstantial under a cleave (it bypasses rebounding and does not strip it)", function()
    reset()
    aff("rebounding")
    sr()
    expect(last()).toBe(QN .. "weave cleave Bob")
    expect(count("insubstantial")).toBe(0)
    expect(sent[2]).toBe(QN .. "weave prepare disruption")
    reset()
    aff("shield", "rebounding")
    psion.onReflection("Bob")
    sr()
    expect(last()).toBe(QN .. "weave cleave Bob")
    expect(count("insubstantial")).toBe(0)
  end)
end)

describe("psion group: trigger 645 (our CONTEMPLATE line)", function()
  it("writes the reading of the line's person and keeps the global pm", function()
    reset()
    contemplate("Ada", 40, 80)
    expect(ataxiaTemp.manaReading.who).toBe("ada")
    expect(ataxiaTemp.manaReading.pct).toBe(50)
    expect(ataxiaTemp.manaReading.at).toBe(now)
    expect(pm).toBe(50)
    expect(ataxiaTemp.contemplate).toBeNil()
  end)

  it("P2: pct is not floored; pm stays floored", function()
    reset()
    contemplate("Ada", 1, 3)
    expect(math.abs(ataxiaTemp.manaReading.pct - 100 / 3) < 1e-9).toBeTrue()
    expect(pm).toBe(33)
  end)

  it("M1: every trigger that resets pm for a person clears that person's reading, and only theirs", function()
    local files = {
      "485_Dictate_Mana_Thres.lua", "target_health/001_Enemy_Crystal_Tattoo.lua", "apostate/006_NO_CATH.lua",
      "401_Target_Has_Died.lua", "405_Starburst!.lua",
    }
    for _, f in ipairs(files) do
      reset()
      contemplate("Bob", 20, 100)
      expect(ataxiaTemp.manaReading ~= nil).toBeTrue()
      fire(f, "Ada", "x")
      expect(ataxiaTemp.manaReading ~= nil).toBeTrue()
      fire(f, "Bob", "x")
      if ataxiaTemp.manaReading ~= nil then error(f .. " left Bob's reading") end
    end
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
if not fileOk then error("test_psion_group.lua stopped early: " .. tostring(fileErr)) end
