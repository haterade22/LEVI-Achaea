-- test_famine_hunger_2026_12_07.lua -- Famine: read hunger during the fight, stretch the sip clocks
--
-- The maintainer, 2026-12-07: Famine ("Taking damage has a chance to make you more hungry, and your
-- healing received from elixirs, moss, and potash is reduced by 20%", kb/raw/live/2026-11-23_mnemosyne-
-- affix-library.txt:20) means "we need to check our hunger and eat more often!".
--
-- REAL code: misc_scripts/022 (ataxia_famineHungerCheck, ataxia_famineHealStretch), basher/018 (the
-- handler ataxia_hiddenHpTyped), the real trigger 351 on a real "Health lost" line, mnemosyne/009
-- (S._hitRunReady, the sip clock). One shared Lua state: every global is restored at the end.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local T_LOST = TRIG .. "351_Health_Lost_By_Type.lua"
local TL = dofile("src_new/tests/trigger_lib.lua")
local MAX = 15159

local clock = 90000
getEpoch = function() return clock end
local echoes, sent = {}, {}
function ataxiaEcho(m) echoes[#echoes + 1] = tostring(m) end
cecho = function() end
function get_Battlerage() end
local realContains = table.contains
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
send = function(c)
  sent[#sent + 1] = tostring(c)
  raiseEvent("sysDataSendRequest", c)
end
expandAlias = function() end
affed = function(a) return ataxia.afflictions[a] and true or false end
tempTimer = function() return 1 end
killTimer = function() end
ataxia_decision = function() end
deleteLine = function() end
isPrompt = function() return false end
tempLineTrigger = function() return 1 end
killTrigger = function() end
ataxiaWhy = setmetatable({ on = function() return false end, live = function() return false end },
  { __index = function() return function() end end })

gmcp = { Room = { Info = { area = "", num = 200, details = { "indoors" } } },
         Char = { Status = { class = "Magi" }, Vitals = { hp = MAX, maxhp = MAX, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = {}, defences = { current = "" } },
           vitals = { hpp = 100, hp = MAX, maxhp = MAX, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40 }
ataxiaTemp = {}
bashStats = {}
target = nil
mnemFamine = false

local cfg = { swarm = { enabled = true, threshold = 3 } }
ataxia.mnemosyne = {
  map = { current = 200, rooms = {} }, run = { ripple = 45 },
  explore = { on = true, lavaRooms = {}, lavaEdges = {} },
  _cfg = function() return cfg end,
  _scheduleTick = function() end,
  echo = function(m) echoes[#echoes + 1] = tostring(m) end,
  runHasAffix = function() return false end,
  _quiet = function() return false end,
}

local function load(path)
  local okL, errL = pcall(dofile, path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
load(SCR .. "004_Aff_gains_losses.lua")
load(SCR .. "basher/001_Bashing_Functions.lua")
load(SCR .. "basher/002_Class_Bashing.lua")
load(SCR .. "basher/003_Bash_Stats_Functions.lua")
load(SCR .. "basher/016_Numb_Debt.lua")
load(SCR .. "basher/018_Hidden_Health.lua")
load(SCR .. "genrunning/001_Bashing_API.lua")
load(SCR .. "misc_scripts/004_Retardation_Management.lua")
load(SCR .. "misc_scripts/022_Horn_Of_Plenty.lua")
load(SCR .. "mnemosyne/004_Parsers.lua")
load(SCR .. "mnemosyne/008_Explorer.lua")
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
load(SCR .. "mnemosyne/018_Magi_Kite.lua")
local M = ataxia.mnemosyne
local S = M.swarm

local function fire(path, text, m)
  local realFg, realDeselect = fg, deselect
  fg, deselect = function() end, function() end
  line, matches = text, m or { text }
  local ok, err = pcall(dofile, path)
  fg, deselect = realFg, realDeselect
  if not ok then error(err, 0) end
end
local LOST_PATS = TL.patterns(T_LOST)
local function lost(text)
  local m = TL.captures(LOST_PATS, text)
  assert(m, "trigger 351 does not match: " .. text)
  fire(T_LOST, text, m)
end
local function count(cmd)
  local n = 0
  for _, c in ipairs(sent) do if c == cmd then n = n + 1 end end
  return n
end
local function fresh()
  clock = clock + 1000
  ataxiaTemp = { denizenState = {} }
  bashStats = {}
  echoes, sent = {}, {}
  mnemFamine = true
  ataxiaBasher.inMnemosyne = true
  ataxia.settings.hornAuto = true
end

local ok, err = pcall(function()

describe("famine hunger check: the guards each give their reason", function()
  it("no Famine: no SCORE, and the reason", function()
    fresh(); mnemFamine = false
    local r, why = ataxia_famineHungerCheck("t")
    expect(r).toBe(false); expect(why).toBe("no Famine"); expect(count("score")).toBe(0)
  end)
  it("outside the tower: no SCORE, and the reason", function()
    fresh(); ataxiaBasher.inMnemosyne = false
    local r, why = ataxia_famineHungerCheck("t")
    expect(r).toBe(false); expect(why).toBe("not in the tower"); expect(count("score")).toBe(0)
  end)
  it("hornAuto false: no SCORE, and the reason", function()
    fresh(); ataxia.settings.hornAuto = false
    local r, why = ataxia_famineHungerCheck("t")
    expect(r).toBe(false); expect(why).toBe("hornAuto is off"); expect(count("score")).toBe(0)
  end)
end)

describe("famine hunger check: the 40 s clock", function()
  it("both stamps old: one SCORE", function()
    fresh()
    local r = ataxia_famineHungerCheck("t")
    expect(r).toBe(true); expect(count("score")).toBe(1)
    expect(ataxiaTemp.famineCheckAt).toBe(clock)
  end)
  it("no second SCORE inside 40 s, one again after", function()
    fresh()
    ataxia_famineHungerCheck("t")
    clock = clock + 39
    local r, why = ataxia_famineHungerCheck("t")
    expect(r).toBe(false); expect(why:find("SCORE asked", 1, true) ~= nil).toBe(true)
    expect(count("score")).toBe(1)
    clock = clock + 2
    expect(ataxia_famineHungerCheck("t")).toBe(true); expect(count("score")).toBe(2)
  end)
  it("a fresh hunger reading suppresses the check", function()
    fresh()
    ataxiaTemp.hungerSeenAt = clock - 10
    local r, why = ataxia_famineHungerCheck("t")
    expect(r).toBe(false); expect(why:find("hunger read", 1, true) ~= nil).toBe(true)
    expect(count("score")).toBe(0)
  end)
end)

describe("famine hunger check: the real damage-line handler calls it", function()
  it("trigger 351 on a Health lost line sends one SCORE, the next line none", function()
    fresh()
    lost("Health lost: 1360 (fire).")
    expect(count("score")).toBe(1)
    lost("Health lost: 900 (physical cutting).")
    expect(count("score")).toBe(1)
  end)
  it("no Famine: the same line sends none", function()
    fresh(); mnemFamine = false
    lost("Health lost: 1360 (fire).")
    expect(count("score")).toBe(0)
  end)
end)

describe("famine: the sip clock is 1.25 x as long", function()
  local function clockEcho()
    -- one sip clock with no sip: ready only when t - landed >= the clock
    S._hitRun = { landedAt = clock }
    local function at(sec)
      local c0 = clock
      clock = c0 + sec
      local okR, why = S._hitRunReady()
      clock = c0
      return okR, why
    end
    return at
  end
  it("the stretch helper: 1.25 under Famine in the tower, else 1", function()
    fresh()
    expect(ataxia_famineHealStretch()).toBe(1.25)
    mnemFamine = false
    expect(ataxia_famineHealStretch()).toBe(1)
    mnemFamine = true; ataxiaBasher.inMnemosyne = false
    expect(ataxia_famineHealStretch()).toBe(1)
  end)
  it("hit and run: waits 5.5 s under Famine, 4.4 s otherwise", function()
    fresh()
    local at = clockEcho()
    local r5, why5 = at(5.0)
    expect(r5).toBe(false); expect(why5).toBe("waiting for one heal")
    local r6, why6 = at(5.6)
    expect(r6).toBe(true); expect(why6:find("5.5 s", 1, true) ~= nil).toBe(true)
    mnemFamine = false
    local r45, why45 = at(4.5)
    expect(r45).toBe(true); expect(why45:find("4.4 s", 1, true) ~= nil).toBe(true)
  end)
  it("Magi kite: no sip, lands after 5.5 s under Famine, 4.4 s otherwise", function()
    fresh()
    local K = M.magiKite
    local realMove, realBoil = S._moveAble, ataxiaBasher_magiBloodboilPending
    S._moveAble = function() return true end
    ataxiaBasher_magiBloodboilPending = nil
    local k = { upAt = clock }
    local r5, why5 = K.landReady(k, clock + 5.0)
    local r6 = K.landReady(k, clock + 5.6)
    mnemFamine = false
    local r45 = K.landReady(k, clock + 4.5)
    S._moveAble, ataxiaBasher_magiBloodboilPending = realMove, realBoil
    expect(r5).toBe(false); expect(why5).toBe("no health sip yet")
    expect(r6).toBe(true)
    expect(r45).toBe(true)
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
table.contains = realContains
if not ok then error(err) end
