--- test_wade_food_banner.lua -- the boon screen says "still the wade and get food" after we pass out, starve
--- or find the horn empty in a climb.
---
--- The maintainer, 2026-12-07: "If we are falling unconscious in a wade, it means we need food and on the BOON
--- options pause we need to recommend wade stilling, wade leaving to stock up on food. Make it big so I can see
--- it while mutlitasking". The paste: kb/raw/live/2026-12-07_wade_unconscious_paste.txt (the prompt shows UNC,
--- the affliction from GMCP).
---
--- Real code here: misc_scripts/003 (the banner) and 022 (the signs, and its GMCP handler); mnemosyne/001-004,
--- 007, 010, 014 and 015 (the boon screen and the run's start, pause and end); the real pause trigger
--- (mnemosyne/016) and the real hunger trigger 374 on the SCORE row.

local mock = require("mock_mudlet")
local L = dofile("src_new/tests/trigger_lib.lua")

local DIR = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
-- WADE STILL's answer, as trigger 016 matches it (the same row as test_death_cape_pick.lua).
local PAUSE_ROW = "You whisper to the Mnemosyne and beseech that it grow still for a time."
local PAUSE_TRIG = TRIG .. "mnemosyne/016_Run_Pause.lua"
-- The SCORE hunger row, modelled on kb/raw/logs/2026-11-03_shikudo-group-alias.txt:12531 (the state word changed).
local HUNGER_ROW = "| Hunger  : starving to death                 Sobriety : completely sober    |"
local HUNGER_TRIG = TRIG .. "374_Starving.lua"

local SAVED = {}
local function setGlobal(name, value)
  if SAVED[name] == nil then SAVED[name] = { v = _G[name] } end
  _G[name] = value
end

local clock = 10000
setGlobal("getEpoch", function() return clock end)
setGlobal("yajl", { to_string = function() return "JSON" end, to_value = function() return {} end })
setGlobal("postHTTP", function() end)
setGlobal("getHTTP", function() end)
setGlobal("ataxia", { settings = { separator = ";", reporting = { enabled = false } } })
setGlobal("ataxiaBasher", { inMnemosyne = true })
setGlobal("ataxiaTemp", {})
setGlobal("ataxiaWades", nil)
setGlobal("ataxiaCape", nil)
setGlobal("ataxiaEcho", function() end)
setGlobal("ataxia_saveSettings", function() end)
setGlobal("ataxia_decision", function() end)
setGlobal("mnemObligateCarnivore", false)
setGlobal("mnemFamine", false)
setGlobal("zgui", {})
setGlobal("gmcp", { Char = { Vitals = {}, Status = { class = "Magi" } } })
setGlobal("matches", nil)
setGlobal("line", nil)
for _, f in ipairs({ "selectString", "setBold", "fg", "bg", "deselect", "resetFormat", "enableTimer", "disableTimer" }) do
  setGlobal(f, function() end)
end
-- Every global the loaded files define goes back at the end.
local before = {}
for k, v in pairs(_G) do before[k] = v end
local realSave, realLoad = table.save, table.load
table.save, table.load = nil, nil
-- Mudlet's string.split, which ataxia_boxEcho uses; the mock has none.
local realSplit = string.split
string.split = function(str, sep)
  local out = {}
  for piece in (str .. sep):gmatch("(.-)" .. sep:gsub("%p", "%%%0")) do out[#out + 1] = piece end
  return out
end

mock.reset() -- one handler per event: only the ones the files below register
for _, f in ipairs({ "001_HTTP_Client.lua", "002_Reporter_API.lua", "003_Commands.lua", "004_Parsers.lua", "007_History.lua",
                     "010_Boon_Seed.lua", "014_Boon_Advisor.lua", "015_Boon_Combos.lua" }) do
  dofile(DIR .. f)
end
dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/003_Box_Echo.lua")
dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/022_Horn_Of_Plenty.lua")
for k, v in pairs(_G) do
  if before[k] ~= v and SAVED[k] == nil then SAVED[k] = { v = before[k] } end
end
local M = ataxia.mnemosyne
M._historySave = function() end

local OFFER = { "Argent Scales", "Adroit", "Acrobat", "Restoration" }

local function reset()
  mock.sent_commands, mock.echoed_lines, mock.active_timers, mock.active_triggers = {}, {}, {}, {}
  clock = 10000
  ataxiaTemp = {}
  ataxia.settings.hornAuto = nil
  ataxia.afflictions = {}
  ataxiaBasher.inMnemosyne = true
  gmcp.Char.Afflictions = nil
  M._capturing, M._captureForceFinish, M._lastAdvice = false, nil, nil
  M.history = M.history or {}
  M.history.claims, M.history.offers = {}, {}
  M.run = { active = true, ripple = 5, pendingMonsters = {}, lastOffered = {} }
end

-- The offer list as the screen capture leaves it, with the seed's descriptions.
local function offer()
  local list = {}
  for _, n in ipairs(OFFER) do
    list[#list + 1] = { name = n, description = M.BOON_SEED[n] and M.BOON_SEED[n].description or "A boon." }
  end
  return list
end

local function printed()
  return (table.concat(mock.echoed_lines, "\n"):gsub("<[%w_:, ]+>", ""))
end

-- GMCP Char.Afflictions.Add, through the event the scripts registered (GMCP comes before the text).
local function affAdd(name)
  gmcp.Char.Afflictions = { Add = { name = name, cure = "" } }
  raiseEvent("gmcp.Char.Afflictions.Add")
end

local function fireRow(path, row)
  local caps = L.captures(L.patterns(path), row)
  if not caps then error("the row did not match " .. path .. ": " .. row) end
  matches, line = caps, row
  dofile(path)
  matches, line = nil, nil
end

-- The SCORE row through the real trigger 374. trigger_lib cannot read its lazy regex `(.+?)`, so `matches`
-- is set as Mudlet's regex gives it: the row, then the state words.
local function hungerRow()
  local state = HUNGER_ROW:match("^|%s+Hunger%s+:%s+(.-)%s%s+")
  matches, line = { HUNGER_ROW, state }, HUNGER_ROW
  dofile(HUNGER_TRIG)
  matches, line = nil, nil
end

local BANNER = "STILL THE WADE - GET FOOD"

describe("the boon screen after we pass out in a climb", function()
  it("prints the DANGER banner, the count and the steps, after the RECOMMEND", function()
    reset()
    affAdd("unconsciousness")
    M.offerSummary(offer())
    local out = printed()
    local rec = out:find("RECOMMEND", 1, true)
    local ban = out:find(BANNER, 1, true)
    expect(rec ~= nil).toBeTrue()
    expect(ban ~= nil).toBeTrue()
    expect(ban > rec).toBeTrue()
    expect(out:find("FOOD -- passed out: 1 (this climb, since it started or was stilled)", 1, true) ~= nil).toBeTrue()
    expect(out:find("Type WADE STILL, leave the tower, restock food and the horn, then WADE again.", 1, true) ~= nil).toBeTrue()
  end)

  it("counts each pass-out", function()
    reset()
    affAdd("unconsciousness")
    clock = clock + 30
    affAdd("unconsciousness")
    M.offerSummary(offer())
    expect(printed():find("passed out: 2", 1, true) ~= nil).toBeTrue()
  end)

  it("says nothing without a sign, or for another affliction", function()
    reset()
    affAdd("paralysis")
    M.offerSummary(offer())
    expect(printed():find(BANNER, 1, true)).toBeNil()
    expect(printed():find("RECOMMEND", 1, true) ~= nil).toBeTrue()
  end)

  it("does not count a pass-out outside of a climb", function()
    reset()
    M.run.active = false
    ataxiaBasher.inMnemosyne = false
    affAdd("unconsciousness")
    expect(ataxiaTemp.foodTrouble).toBeNil()
  end)

  it("counts a pass-out in the tower while the run record is off (a reload mid-ripple)", function()
    reset()
    M.run.active = false
    affAdd("unconsciousness")
    expect(ataxiaTemp.foodTrouble.passedOut).toBe(1)
  end)

  it("prints the banner also when the ranking above it fails", function()
    reset()
    affAdd("unconsciousness")
    local realRank = M.rankOffer
    M.rankOffer = function() error("ranking broke") end
    local ok = pcall(M.offerSummary, offer())
    M.rankOffer = realRank
    expect(ok).toBeFalse()
    expect(printed():find(BANNER, 1, true) ~= nil).toBeTrue()
  end)
end)

describe("the other signs", function()
  it("a starving SCORE row counts once per 5 s episode", function()
    reset()
    hungerRow()
    hungerRow() -- inside the 5 s throttle
    clock = clock + 6
    hungerRow()
    M.offerSummary(offer())
    expect(printed():find("FOOD -- starving: 2", 1, true) ~= nil).toBeTrue()
  end)

  it("a starving row counts also with the horn switched off", function()
    reset()
    ataxia.settings.hornAuto = false
    hungerRow()
    expect(ataxiaTemp.foodTrouble.starving).toBe(1)
    expect(#mock.sent_commands).toBe(0)
  end)

  it("a probe that lists an item counts nothing", function()
    reset()
    ataxia_hornFeed("test", true)
    -- Snapshot first: the listing's callback arms the take-line trigger (v4.7.661), and a table may not
    -- gain a key while `pairs` walks it.
    local listing = {}
    for _, t in pairs(mock.active_triggers) do
      if type(t.callback) == "function" then listing[#listing + 1] = t.callback end
    end
    for _, cb in ipairs(listing) do
      matches = { '"loaf545957"            a small loaf of waybread', "loaf545957", "a small loaf of waybread" }
      cb()
      matches = nil
    end
    local due = {}
    for id, t in pairs(mock.active_timers) do due[#due + 1] = t; mock.active_timers[id] = nil end
    for _, t in ipairs(due) do if t.callback then t.callback() end end
    expect(ataxiaTemp.foodTrouble).toBeNil()
  end)

  it("a silent probe while unconscious is no horn-empty sign (the game refuses the probe)", function()
    reset()
    ataxia.afflictions = { unconsciousness = true }
    ataxia_hornFeed("test", true)
    for id, t in pairs(mock.active_timers) do
      mock.active_timers[id] = nil
      if t.callback then t.callback() end
    end
    expect(ataxiaTemp.foodTrouble).toBeNil()
  end)

  it("a horn probe that lists nothing counts as horn empty", function()
    reset()
    ataxia_hornFeed("test", true)
    for id, t in pairs(mock.active_timers) do
      mock.active_timers[id] = nil
      if t.callback then t.callback() end
    end
    M.offerSummary(offer())
    expect(printed():find("horn empty: 1", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("WADE STILL, the end and the next start clear it", function()
  it("WADE STILL (the real trigger 016) clears the count", function()
    reset()
    affAdd("unconsciousness")
    fireRow(PAUSE_TRIG, PAUSE_ROW)
    expect(ataxiaTemp.foodTrouble).toBeNil()
    mock.echoed_lines = {}
    M.run.active = true
    M.offerSummary(offer())
    expect(printed():find(BANNER, 1, true)).toBeNil()
  end)

  it("the run's end and the next run's start clear it", function()
    reset()
    affAdd("unconsciousness")
    M.onRunEnd()
    expect(ataxiaTemp.foodTrouble).toBeNil()
    reset()
    affAdd("unconsciousness")
    M.onRunStart()
    expect(ataxiaTemp.foodTrouble).toBeNil()
  end)
end)

-- Teardown: every replaced global back, whatever failed above.
pcall(function()
  table.save, table.load = realSave, realLoad
  string.split = realSplit
  for name, s in pairs(SAVED) do _G[name] = s.v end
  for k in pairs(_G) do if before[k] == nil and SAVED[k] == nil then _G[k] = nil end end
end)
