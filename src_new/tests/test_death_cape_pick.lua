--- test_death_cape_pick.lua -- the death cape: its kill line, its stack from GMCP maxhp, its reset time
--- (told 180 s, or measured), and the boon screen's pick that claims the RECOMMEND 60 s before the reset.
---
--- The maintainer, 2026-12-04: "we tend to lose our cape stack when we go to the boon options menu ...
--- Automatically pick boons based on your recommendations just to not lose the cape." The facts:
--- kb/items/talisman-deathcape.md (conflict #87).
---
--- Real code here: mnemosyne/001-004, 007, 010, 011, 014, 015 and 021; the real kill trigger 343 on the row the
--- server sends (tests/trigger_lib.lua wraps the line); the real BOON CLAIM alias (002) and the real answer
--- triggers 077, 126 and 130 (a second pick); the real offer screen capture; the real death path (trigger 407
--- and genrunning/001 ataxiaBasher_onDeath); the real pause trigger (mnemosyne/016); the cape window
--- (update_windows/007) and the vital bar (build_windows/016).
---
--- THE GAME'S ORDER. GMCP comes before the text: every event here gets its Char.Vitals first and its line
--- after, as the game sends them (the deep review of 2026-12-04 found the opposite order in this file, and a
--- death raised as an event that nothing in the package raises).

local mock = require("mock_mudlet")
local L = dofile("src_new/tests/trigger_lib.lua")

local DIR = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local CAPE_TRIG = TRIG .. "343_Cape_Stack.lua"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/mnemosyne/002_Boon_Claim.lua"
-- The kill line, verbatim: kb/raw/live/master_of_four_proc_2026-11-29.txt:18 (a paste: unwrapped).
local KILL_LINE = "You feel a surge of energy course through your body as a sycophantic shoulder cape feeds upon the lifeforce of your fallen foe."
-- The two rows of the same line in the live buffer, 2026-12-04, read with the Mudlet MCP (getLines, read-only):
-- kb/raw/live/2026-12-04_deathcape-kill-line-two-rows.txt. The server wraps the line.
local LIVE_ROW1 = "You feel a surge of energy course through your body as a sycophantic shoulder cape feeds upon the lifeforce of your "
local LIVE_ROW2 = "fallen foe."
-- The game's answers to BOON CLAIM, verbatim: kb/raw/live/boon_claim_refused_2026-12-03.txt.
local YES, NO = "A fulgent eddy falls still.", "No such echo of power lingers for you to claim."
-- A second pick, verbatim: kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt:171 (after the YES line).
local ANOTHER = "Claim another boon."
local ANOTHER_TRIG = TRIG .. "mnemosyne/130_Claim_Another_Boon.lua"
-- The slain line, verbatim: kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt:169.
local SLAIN_ROW = "You have been slain by an unbound firestorm elemental."
local SLAIN_TRIG = TRIG .. "407_Player_Slain.lua"
-- WADE STILL's answer, as trigger 016 matches it (no capture in kb/raw: grep "grow still" there is empty).
local PAUSE_ROW = "You whisper to the Mnemosyne and beseech that it grow still for a time."
local PAUSE_TRIG = TRIG .. "mnemosyne/016_Run_Pause.lua"

local SAVED = {}
local function setGlobal(name, value)
  if SAVED[name] == nil then SAVED[name] = { v = _G[name] } end
  _G[name] = value
end

local clock = 10000
local rows = {}
setGlobal("getEpoch", function() return clock end)
setGlobal("yajl", { to_string = function() return "JSON" end, to_value = function() return {} end })
setGlobal("postHTTP", function() end)
setGlobal("getHTTP", function() end)
-- mnemBandRank = false: these tests pin the advisor's score order; unset, a wade would draw the boon bands trial's arm (014).
setGlobal("ataxia", { settings = { separator = ";", reporting = { enabled = false }, mnemBandRank = false } })
setGlobal("ataxiaBasher", { inMnemosyne = true })
setGlobal("ataxiaTemp", {})
setGlobal("ataxiaWades", nil)
setGlobal("ataxiaCape", nil)
setGlobal("resetBashingStats", nil)
setGlobal("ataxiaEcho", function() end)
setGlobal("ataxia_saveSettings", function() end)
setGlobal("ataxia_decision", function(sys, action, why) rows[#rows + 1] = { sys = sys, action = action, why = why } end)
setGlobal("ataxiaGoWade_onWadeCeased", nil)
setGlobal("mnemDeathsDemise", false)
setGlobal("zgui", {})
setGlobal("gmcp", { Char = { Vitals = {}, Status = { class = "Magi" } } })
setGlobal("matches", nil)
setGlobal("line", nil)
for _, f in ipairs({ "selectString", "setBold", "fg", "deselect", "resetFormat", "enableTimer", "disableTimer" }) do
  setGlobal(f, function() end)
end
-- Mudlet's expandAlias runs the alias that takes the line: here, the real BOON CLAIM alias.
setGlobal("expandAlias", function(cmd)
  local arg = cmd:match("^[Bb][Oo][Oo][Nn] [Cc][Ll][Aa][Ii][Mm] (.+)$")
  if not arg then return send(cmd) end
  matches = { cmd, arg }
  dofile(ALIAS)
  matches = nil
end)
local realSave, realLoad = table.save, table.load
table.save, table.load = nil, nil

for _, f in ipairs({ "001_HTTP_Client.lua", "002_Reporter_API.lua", "003_Commands.lua", "004_Parsers.lua", "007_History.lua",
                     "010_Boon_Seed.lua", "011_Bonuses.lua", "014_Boon_Advisor.lua", "015_Boon_Combos.lua", "021_Death_Cape.lua" }) do
  dofile(DIR .. f)
end
dofile("src_new/scripts/levi_ataxia/levi/levi_scripts/update_windows/007_showCape.lua")
dofile("src_new/scripts/levi_ataxia/levi/levi_scripts/build_windows/016_buildVitalBars.lua")
-- The real death path: trigger 407 calls ataxiaBasher_onDeath (genrunning/001). Its other callees are not
-- this test's: pinned to nil, whatever an earlier file left. Every global the file defines goes back at the end.
for _, f in ipairs({ "ataxiaBasher_mountForget", "ataxiaBasher_lastStandForget", "ataxia_hiddenHpReset",
                     "ataxiaBasher_diagnoseEnd", "ataxiaBasher_mnemLeft", "ataxiaBasher_mnemStillHere" }) do
  setGlobal(f, nil)
end
do
  local before = {}
  for k, v in pairs(_G) do before[k] = v end
  dofile("src_new/scripts/levi_ataxia/levi/ataxia/genrunning/001_Bashing_API.lua")
  for k, v in pairs(_G) do
    if before[k] ~= v and SAVED[k] == nil then SAVED[k] = { v = before[k] } end
  end
end
local M = ataxia.mnemosyne
local C = ataxiaCape
M._historySave = function() end

local function copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = copy(x) end
  return o
end
local LIB = copy(M.history.boonLibrary)

local function reset(claims)
  mock.sent_commands, mock.echoed_lines, mock.active_timers, mock.active_triggers = {}, {}, {}, {}
  rows = {}
  clock = 10000
  ataxiaTemp = {}
  ataxia.settings.cape = nil
  ataxiaBasher.inMnemosyne = true
  mnemDeathsDemise = false
  gmcp.Char.Vitals = {}
  M._capturing, M._captureForceFinish, M._lastAdvice = false, nil, nil
  M.history = { run = 260, claims = {}, offers = {}, affixes = {}, library = {}, boonLibrary = copy(LIB) }
  for _, n in ipairs(claims or {}) do
    table.insert(M.history.claims, { run = 260, ripple = 4, name = n, rarity = "", echoes = 1 })
  end
  M.run = { active = true, ripple = 5, pendingMonsters = {}, lastOffered = {} }
  M._boonLibGen = (M._boonLibGen or 0) + 1
end

-- GMCP Char.Vitals, through the event the module registered.
local function vitals(maxhp)
  gmcp.Char.Vitals = { hp = tostring(maxhp), maxhp = tostring(maxhp) }
  raiseEvent("gmcp.Char.Vitals")
end

-- A kill: the prompt's GMCP first (it comes before the text), then the first row of the wrapped line
-- through the real trigger 343.
local function kill(maxhp)
  if maxhp then vitals(maxhp) end
  local row = L.wrap(KILL_LINE, 120)[1]
  local caps = L.captures(L.patterns(CAPE_TRIG), row)
  if not caps then error("the kill row did not match trigger 343") end
  matches, line = caps, row
  dofile(CAPE_TRIG)
  matches, line = nil, nil
end

-- `n` kills, 2 s apart, from the standard `std`, one percent of it each.
local function kills(n, std)
  for i = 1, n do
    clock = clock + 2
    kill(std + i * std / 100)
  end
end

-- The real offer screen: the capture, fed the screen's rows. Modelled on the rows in
-- kb/raw/live/boon_claim_refused_2026-12-03.txt ("Name:   description"), with the seed's descriptions.
local function screen(names)
  M.onBoonsOffered()
  local feed = { "----------------------------------------" }
  for _, n in ipairs(names) do feed[#feed + 1] = n .. ":   " .. (M.BOON_SEED[n] and M.BOON_SEED[n].description or "A boon.") end
  feed[#feed + 1] = "Type BOON CLAIM <name> to choose."
  for _, ln in ipairs(feed) do
    line = ln
    for _, t in pairs(mock.active_triggers) do
      if t.regex and t.pattern == "^.*$" and type(t.callback) == "function" then t.callback() end
    end
  end
  line = nil
end

-- The game's answer through the real trigger 077 or 126. 077's pattern is an unanchored regex of plain
-- words, which trigger_lib does not take: a plain find is the same test for it.
local function game(text)
  local fired = 0
  for _, f in ipairs({ "077_Boon_Claim_Confirmed.lua", "126_Boon_Claim_Refused.lua" }) do
    local p = L.patterns(TRIG .. "mnemosyne/" .. f)[1]
    local hit
    if p.pat:sub(1, 1) == "^" then hit = L.matches(p.pat, p.type, text)
    else hit = text:find(p.pat, 1, true) ~= nil end
    if hit then
      fired = fired + 1
      matches, line = { text }, text
      dofile(TRIG .. "mnemosyne/" .. f)
      matches, line = nil, nil
    end
  end
  if fired ~= 1 then error("the answer '" .. text .. "' fired " .. fired .. " triggers") end
end

local function claimByHand(text)
  matches = { "boon claim " .. text, text }
  dofile(ALIAS)
  matches = nil
end

local function capeTimer()
  local id = ataxiaTemp.cape and ataxiaTemp.cape.timer
  return id and mock.active_timers[id] or nil, id
end

local function fireCapeTimer()
  local t, id = capeTimer()
  if not t then error("no cape timer is armed") end
  mock.active_timers[id] = nil
  t.callback()
end

-- A new reset sample waits C.PENDING s for an edge: the clock moves past it and its timer fires.
local function pendingDone()
  clock = clock + C.PENDING + 1
  local id = ataxiaTemp.cape and ataxiaTemp.cape.pendTimer
  local t = id and mock.active_timers[id]
  if t then
    mock.active_timers[id] = nil
    t.callback()
  end
end

-- A row through its real trigger, as Mudlet runs it: the trigger's own pattern builds `matches`.
local function fireRow(path, row)
  local caps = L.captures(L.patterns(path), row)
  if not caps then error("the row did not match " .. path .. ": " .. row) end
  matches, line = caps, row
  dofile(path)
  matches, line = nil, nil
end
local function slain() fireRow(SLAIN_TRIG, SLAIN_ROW) end
local function another() fireRow(ANOTHER_TRIG, ANOTHER) end

-- Run `fn`, then put back every global that it created or changed (the run's end resets the boon flags).
local function keepGlobals(fn)
  local before = {}
  for k, v in pairs(_G) do before[k] = v end
  local ok, err = pcall(fn)
  for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
  for k, v in pairs(before) do if _G[k] ~= v then _G[k] = v end end
  if not ok then error(err, 0) end
end

local function pct(p, scale) return p and math.floor(p * (scale or 100) + 0.5) or nil end
local function samples() return #C.cfg().samples end

local function claimsSent()
  local out = {}
  for _, c in ipairs(mock.sent_commands) do
    if type(c) == "string" and c:lower():find("^boon claim ") then out[#out + 1] = c end
  end
  return out
end

local function printed()
  return (table.concat(mock.echoed_lines, "\n"):gsub("<[%w_:, ]+>", ""))
end

local function rowWith(text)
  for _, r in ipairs(rows) do
    if r.sys == "cape" and (tostring(r.action) .. " " .. tostring(r.why)):find(text, 1, true) then return r end
  end
  return nil
end

local OFFER = { "Argent Scales", "Adroit", "Acrobat", "Restoration" }

-- =====================================================================================
describe("the kill line reaches the cape: one owner of the stamp and the count", function()
  it("the pattern matches the first row of the wrapped line, as the live buffer shows it", function()
    local pats = L.patterns(CAPE_TRIG)
    expect(#KILL_LINE).toBe(127)      -- past the server's 119-124 columns: it never comes in one row
    expect(L.wrap(KILL_LINE, 120)[2]).toBe(LIVE_ROW2)
    expect(L.anyMatches(pats, LIVE_ROW1)).toBeTrue()
    expect(L.anyMatches(pats, L.wrap(KILL_LINE, 119)[1])).toBeTrue()
    expect(L.anyMatches(pats, L.wrap(KILL_LINE, 124)[1])).toBeTrue()
    expect(L.anyMatches(pats, LIVE_ROW2)).toBeFalse()
  end)

  it("stamps the last kill on ataxiaTemp and counts, at most 50", function()
    reset()
    vitals(10000)
    clock = 10050
    kill(10100)
    expect(ataxiaTemp.cape.lastKill).toBe(10050)
    expect(ataxiaTemp.cape.count).toBe(1)
    kills(60, 10000)
    expect(ataxiaTemp.cape.count).toBe(50)
    expect(ataxia.settings.cape.samples[1]).toBeNil() -- nothing about the cape is saved but the settings
  end)
end)

describe("the stack is measured from GMCP maxhp", function()
  it("the standard is maxhp with no stack; the stack is maxhp / standard - 1", function()
    reset()
    expect(C.stackPct()).toBeNil()
    vitals(10000)
    expect(ataxiaTemp.cape.standard).toBe(10000)
    kills(38, 10000)
    expect(math.floor(C.stackPct() * 100 + 0.5)).toBe(38)
    clock = clock + 139
    expect(C.screenLine()).toBe("cape: +38% health, 41 s left")
  end)

  it("says so when it has no standard yet", function()
    reset()
    C.command("")
    expect(printed():find("cape stack: not measured yet", 1, true) ~= nil).toBeTrue()
  end)

  it("a boon claim moves the standard with maxhp (a constitution boon is not a stack)", function()
    reset()
    vitals(10000)
    kills(38, 10000)                 -- 13800
    screen(OFFER)
    claimByHand("adroit")
    vitals(14490)                    -- the boon: +5% of everything
    expect(ataxiaTemp.cape.standard).toBe(10500)
    expect(math.floor(C.stackPct() * 100 + 0.5)).toBe(38)
  end)
end)

describe("the pick claims the RECOMMEND 60 s before the reset", function()
  it("arms one timer at reset - 60 from the last kill, and claims the advisor's RECOMMEND through BOON CLAIM", function()
    reset()
    vitals(10000)
    kills(38, 10000)
    local last = clock
    clock = last + 10
    screen(OFFER)
    local t = capeTimer()
    expect(t ~= nil).toBeTrue()
    expect(t.delay).toBe(110)        -- 180 - 60 - 10
    expect(rowWith("pick armed") ~= nil).toBeTrue()
    M.offerSummary(M.run.lastOffered) -- the advisor's block, as its timer prints it
    expect(printed():find("RECOMMEND Argent Scales", 1, true) ~= nil).toBeTrue()
    local rk = M.rankOffer(OFFER)   -- with 011 loaded Argent Scales scores for its resistance
    expect(rk[1].name .. " " .. rk[1].score .. " " .. rk[2].name .. " " .. rk[2].score).toBe("Argent Scales 47 Adroit 30")
    expect(printed():find("cape: +38% health, 170 s left", 1, true) ~= nil).toBeTrue()
    expect(#claimsSent()).toBe(0)
    clock = last + 120
    fireCapeTimer()
    expect(#claimsSent()).toBe(1)
    expect(claimsSent()[1]).toBe("boon claim Argent Scales")
    expect(rowWith("boon claim Argent Scales") ~= nil).toBeTrue()
    expect(printed():find("CAPE PICK: claims Argent Scales (the RECOMMEND) -- +38% health, 60 s left (reset 180 s, told, margin 60 s).", 1, true) ~= nil).toBeTrue()
    game(YES)                         -- the claim counts as a claim by hand would
    expect(M.history.claims[1].name).toBe("Argent Scales")
    expect(ataxiaTemp.cape.screen.open).toBeFalse()
  end)

  it("the margin and the told reset come from the saved settings", function()
    reset()
    vitals(10000)
    kills(10, 10000)
    local last = clock
    M.command("capepick at 45")
    M.command("capepick reset 200")
    expect(ataxia.settings.cape.margin).toBe(45)
    expect(C.resetText()).toBe("reset 200 s, told")
    clock = last + 5
    screen(OFFER)
    expect(capeTimer().delay).toBe(150) -- 200 - 45 - 5
  end)
end)

describe("the one timer dies when the screen's reason to wait ends", function()
  it("a claim by hand kills it, and nothing is claimed later", function()
    reset()
    vitals(10000)
    kills(20, 10000)
    clock = clock + 10
    screen(OFFER)
    local _, id = capeTimer()
    expect(id ~= nil).toBeTrue()
    claimByHand("adroit")
    expect(mock.active_timers[id]).toBeNil()
    expect(ataxiaTemp.cape.timer).toBeNil()
    game(YES)
    expect(#claimsSent()).toBe(1)    -- ours, by hand
  end)

  it("a kill kills it and arms one from the new stamp", function()
    reset()
    vitals(10000)
    kills(20, 10000)
    clock = clock + 10
    screen(OFFER)
    local _, id = capeTimer()
    clock = clock + 20
    kill(12100)
    expect(mock.active_timers[id]).toBeNil()
    local t, id2 = capeTimer()
    expect(id2 ~= id).toBeTrue()
    expect(t.delay).toBe(120)
  end)

  it("the screen closing (GO!) kills it", function()
    reset()
    vitals(10000)
    kills(20, 10000)
    clock = clock + 10
    screen(OFFER)
    local _, id = capeTimer()
    M.onGo()
    expect(mock.active_timers[id]).toBeNil()
    expect(ataxiaTemp.cape.timer).toBeNil()
    expect(ataxiaTemp.cape.screen.open).toBeFalse()
  end)

  it("capepick off kills it", function()
    reset()
    vitals(10000)
    kills(20, 10000)
    clock = clock + 10
    screen(OFFER)
    local _, id = capeTimer()
    M.command("capepick off")
    expect(mock.active_timers[id]).toBeNil()
    expect(ataxia.settings.cape.pick).toBeFalse()
  end)
end)

describe("no claim, and the reason, when the cape has nothing to keep or no clean pick", function()
  it("not with Death's Demise", function()
    reset()
    vitals(10000)
    kills(20, 10000)
    mnemDeathsDemise = true
    clock = clock + 10
    screen(OFFER)
    expect(capeTimer()).toBeNil()
    expect(rowWith("Death's Demise is held") ~= nil).toBeTrue()
    expect(C.screenLine()).toBeNil()
  end)

  it("not with a stack of 0", function()
    reset()
    vitals(10500)
    vitals(10000)                     -- a stack seen to end: the standard is known
    for _ = 1, 5 do clock = clock + 2; kill(10000) end -- maxhp never rose
    clock = clock + 10
    screen(OFFER)
    expect(capeTimer()).toBeNil()
    expect(rowWith("the cape has no stack") ~= nil).toBeTrue()
    expect(C.screenLine()).toBeNil()
  end)

  it("not with no clean RECOMMEND: a warning with the reason and the seconds left", function()
    reset({ "Argent Scales" })
    M.history.boonLibrary["Bad One"] = { description = "d", category = "Defence", contemplatedAt = 1, conflictsWith = { "Argent Scales" } }
    M.history.boonLibrary["Bad Two"] = { description = "d", category = "Utility", contemplatedAt = 1, conflictsWith = { "Argent Scales" } }
    vitals(10000)
    kills(20, 10000)
    local last = clock
    clock = last + 10
    screen({ "Bad One", "Bad Two" })
    M.history.boonLibrary["Bad One"].conflictsWith = { "Argent Scales" } -- the screen re-learnt the text
    M.history.boonLibrary["Bad Two"].conflictsWith = { "Argent Scales" }
    clock = last + 120
    fireCapeTimer()
    expect(#claimsSent()).toBe(0)
    expect(printed():find("CAPE PICK: no claim -- no clean RECOMMEND: conflicts with Argent Scales. 60 s left", 1, true) ~= nil).toBeTrue()
    expect(rowWith("no clean RECOMMEND") ~= nil).toBeTrue()
  end)

  it("never two claims for one screen: a refused pick is a warning, not a second try", function()
    reset()
    vitals(10000)
    kills(20, 10000)
    local last = clock
    clock = last + 10
    screen(OFFER)
    clock = last + 120
    fireCapeTimer()
    expect(#claimsSent()).toBe(1)
    game(NO)
    expect(printed():find("CAPE PICK: the game refused the claim of", 1, true) ~= nil).toBeTrue()
    expect(rowWith("the game refused") ~= nil).toBeTrue()
    clock = clock + 5
    kill(12100)                       -- a kill re-plans the open screen
    if capeTimer() then clock = clock + 200; fireCapeTimer() end
    expect(#claimsSent()).toBe(1)
    expect(rowWith("claimed once") ~= nil).toBeTrue()
  end)
end)

describe("the reset time is learnt from maxhp", function()
  -- From the last kill: the first drop of maxhp (a prompt 2 s before it), then the return to the standard,
  -- and no edge for C.PENDING s.
  local function measure(dropAt)
    vitals(10000)
    kills(10, 10000)                  -- 11000
    local last = clock
    clock = last + dropAt - 2
    vitals(11000)
    clock = last + dropAt
    vitals(10500)
    clock = last + dropAt + 2
    vitals(10000)
    pendingDone()
    return last
  end

  it("the measured first drop replaces the told 180 s, and the pick uses it", function()
    reset()
    measure(150)
    local secs, src, n = C.resetSecs()
    expect(secs).toBe(150)
    expect(src).toBe("measured")
    expect(n).toBe(1)
    expect(C.resetText()).toBe("reset 150 s, measured, 1 sample")
    expect(ataxia.settings.cape.samples[1].back).toBe(152)
    expect(ataxiaTemp.cape.count).toBe(0) -- back at the standard: no stack
    kills(10, 10000)
    local last = clock
    clock = last + 10
    screen(OFFER)
    expect(capeTimer().delay).toBe(80)   -- 150 - 60 - 10
  end)

  it("the smallest drop of the samples is the one used", function()
    reset()
    measure(170)
    measure(160)
    measure(175)
    expect(C.resetSecs()).toBe(160)
    expect(C.resetText()).toBe("reset 160 s, measured, 3 samples")
  end)

  it("a drop sooner than 60 s after a kill is not taken as the cape's", function()
    reset()
    measure(50)
    expect(C.resetText()).toBe("reset 180 s, told")
  end)

  it("a wave's start moves the standard with maxhp (an affix), and is no sample: its GMCP comes before GO!", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 98
    vitals(11000)                     -- a prompt
    clock = clock + 2
    vitals(9900)                      -- the affix's GMCP first: 10% less max health, the stack kept
    M.onGo()                          -- then the GO! line
    pendingDone()
    expect(ataxiaTemp.cape.standard).toBe(9000)
    expect(samples()).toBe(0)
    expect(pct(C.stackPct())).toBe(10)
    expect(ataxiaTemp.cape.count).toBe(10)
  end)

  it("a death clears the count and is no sample: the death's GMCP, then the slain row through trigger 407", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 98
    vitals(11000)
    clock = clock + 2
    vitals(10000)                     -- the death's GMCP: the stack gone
    slain()                           -- then the line (trigger 407 -> genrunning/001 ataxiaBasher_onDeath)
    pendingDone()
    expect(ataxiaTemp.cape.count).toBe(0)
    expect(samples()).toBe(0)
    expect(rowWith("but a death came") ~= nil).toBeTrue()
  end)

  it("leaving the tower ends the measurement: the boons' drop of maxhp is no sample", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 98
    vitals(11000)
    clock = clock + 2
    vitals(9000)                      -- GMCP first: the run's boons are gone
    raiseEvent("mnemosyne left")      -- then the leave (basher/001 ataxiaBasher_mnemLeft raises it)
    pendingDone()
    vitals(9000)
    expect(samples()).toBe(0)
    expect(ataxiaTemp.cape.standard).toBe(9000)
  end)

  it("the run's end: the boons' drop of maxhp comes before the run-end line, and is no sample", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 98
    vitals(11000)
    clock = clock + 2
    vitals(9000)                      -- GMCP first: the run's boons are gone
    keepGlobals(function() M.onRunEnd() end) -- then the confirmed end (004)
    pendingDone()
    expect(samples()).toBe(0)
    expect(rowWith("but the run ended came") ~= nil).toBeTrue()
  end)

  it("a pause (WADE STILL, trigger mnemosyne/016) closes the screen and drops a pending sample", function()
    reset()
    vitals(10000)
    kills(20, 10000)                  -- 12000
    clock = clock + 10
    screen(OFFER)
    local _, id = capeTimer()
    clock = clock + 88
    vitals(12000)
    clock = clock + 2
    vitals(10000)                     -- the pause's GMCP: the boons are gone
    fireRow(PAUSE_TRIG, PAUSE_ROW)
    pendingDone()
    expect(mock.active_timers[id]).toBeNil()
    expect(ataxiaTemp.cape.screen.open).toBeFalse()
    expect(samples()).toBe(0)
  end)

  it("a true reset: the fall, and no edge for more than 3 s, is one sample", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 148
    vitals(11000)
    clock = clock + 2
    vitals(10000)
    expect(samples()).toBe(0)         -- held: an edge's line may still come
    pendingDone()
    expect(samples()).toBe(1)
    expect(ataxia.settings.cape.samples[1].drop).toBe(150)
    expect(C.resetText()).toBe("reset 150 s, measured, 1 sample")
  end)

  it("a drop read late (the first reading after a long quiet) is no sample: its time is not known", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 900
    vitals(10000)
    pendingDone()
    expect(samples()).toBe(0)
    expect(C.resetText()).toBe("reset 180 s, told")
    expect(rowWith("the time of the drop is not known") ~= nil).toBeTrue()
    expect(ataxiaTemp.cape.count).toBe(0) -- the stack is gone all the same
  end)

  it("a measured reset that leaves under 30 s to read the screen (margin + 30) is not used", function()
    reset()
    measure(75)                       -- 60 <= 75 < 90: no sample
    expect(samples()).toBe(0)
    expect(C.resetText()).toBe("reset 180 s, told")
    measure(100)
    expect(C.resetText()).toBe("reset 100 s, measured, 1 sample")
    M.command("capepick at 80")       -- a larger margin: 100 s leaves 20 s to read
    expect(C.resetText()).toBe("reset 180 s, told")
  end)

  it("the cape window and the vital bar read the same reset and count", function()
    reset()
    measure(150)
    kills(11, 10000)
    clock = clock + 10
    local set, said = {}, {}
    local bar = { setValue = function(_, a, b) set = { a, b } end, echo = function(_, s) said[#said + 1] = s end,
                  back = { setStyleSheet = function() end } }
    zgui.cape = { capebar = bar }
    local gset, gsaid = {}, nil
    ataxia.bars.config = { masterEnabled = true, enabled = { cape = true } }
    ataxia.bars.cape = { gauge = { setValue = function(_, a, b) gset = { a, b } end, echo = function(_, s) gsaid = s end } }
    zgui.showCape()
    expect(set[1]).toBe(140)
    expect(set[2]).toBe(150)
    expect(said[#said]).toBe("<center>11/50 - 140 seconds")
    expect(gset[1]).toBe(140)
    expect(gset[2]).toBe(150)
    expect(gsaid).toBe("<center><b>11/50 - 140 seconds</b>")
    zgui.cape, ataxia.bars.cape = nil, nil
  end)
end)

describe("the window after a claim or GO!: what is the cape's in it", function()
  it("a kill 2 s after GO!: its GMCP comes before its line, and its rise is the stack's", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 30
    M.onGo()                          -- no maxhp change at this wave
    clock = clock + 2
    kill(11100)                       -- GMCP first, then the row through trigger 343
    clock = clock + 10
    vitals(11100)
    expect(pct(C.stackPct(), 1000)).toBe(110)
  end)

  it("a claim by hand 5 s before the reset: the cape's reset inside the claim's window is the reset", function()
    reset()
    vitals(10000)
    kills(50, 10000)                  -- 15000: full
    screen(OFFER)
    clock = clock + 175
    claimByHand("adroit")             -- the alias -> 004 onBoonClaim -> the claim's window
    game(YES)
    clock = clock + 5
    vitals(10000)                     -- the cape resets at 180 s, inside the window
    clock = clock + 10
    vitals(10000)
    clock = clock + 300
    vitals(10000)
    expect(pct(C.stackPct())).toBe(0)
    expect(ataxiaTemp.cape.count).toBe(0)
  end)
end)

describe("a death is the real death path's, after the Wrath and Righteousness hold", function()
  it("a save holds the slain line: the cape keeps its count until the death is real", function()
    reset()
    vitals(10000)
    kills(10, 10000)
    local held = {}
    local realSwarm = M.swarm
    M.swarm = { deathHold = function(key, fn) held[key] = fn; return true end } -- 009 S.deathHold, holding
    local ok, err = pcall(function()
      slain()
      expect(ataxiaTemp.cape.count).toBe(10)
      held.basher()                   -- the hold found a death (009 S.deathIsReal)
      expect(ataxiaTemp.cape.count).toBe(0)
    end)
    M.swarm = realSwarm
    if not ok then error(err, 0) end
  end)

  it("no pick after a death until a kill: the stamp of the last kill is old", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 5
    slain()                           -- maxhp still shows the stack
    clock = clock + 10
    screen(OFFER)
    expect(capeTimer()).toBeNil()
    expect(rowWith("no cape kill since the stack ended") ~= nil).toBeTrue()
    expect(#claimsSent()).toBe(0)
  end)
end)

describe("a second pick (Claim another boon.) keeps the stack too", function()
  it("the screen opens again with the options left, and the cape claims the advisor's RECOMMEND of those", function()
    reset()
    vitals(10000)
    kills(38, 10000)
    local last = clock
    clock = last + 10
    screen(OFFER)
    M.offerSummary(M.run.lastOffered)
    clock = last + 120
    fireCapeTimer()
    expect(claimsSent()[1]).toBe("boon claim Argent Scales")
    game(YES)
    another()                         -- the real trigger 130 on the game's row
    expect(ataxiaTemp.cape.screen.open).toBeTrue()
    expect(#ataxiaTemp.cape.screen.names).toBe(3)
    local rest = M.recommendOf(M.rankOffer({ "Adroit", "Acrobat", "Restoration" }))
    fireCapeTimer()                   -- the settle second
    expect(#claimsSent()).toBe(2)
    expect(claimsSent()[2]).toBe("boon claim " .. rest.name)
    expect(printed():find("claims " .. rest.name .. " (the RECOMMEND of the options left)", 1, true) ~= nil).toBeTrue()
    game(YES)
    expect(M.history.claims[2].name).toBe(rest.name)
  end)

  it("no clean RECOMMEND among the options left: a warning, and no guess", function()
    reset()
    M.history.boonLibrary["Bad One"] = { description = "d", category = "Defence", contemplatedAt = 1, conflictsWith = { "Adroit" } }
    M.history.boonLibrary["Bad Two"] = { description = "d", category = "Utility", contemplatedAt = 1, conflictsWith = { "Adroit" } }
    vitals(10000)
    kills(20, 10000)
    local last = clock
    clock = last + 10
    screen({ "Adroit", "Bad One", "Bad Two" })
    M.history.boonLibrary["Bad One"].conflictsWith = { "Adroit" } -- the screen re-learnt the text
    M.history.boonLibrary["Bad Two"].conflictsWith = { "Adroit" }
    clock = last + 125
    claimByHand("adroit")
    game(YES)
    another()
    fireCapeTimer()
    expect(#claimsSent()).toBe(1)     -- ours, by hand
    expect(printed():find("CAPE PICK: no claim -- no clean RECOMMEND: conflicts with Adroit", 1, true) ~= nil).toBeTrue()
  end)

  it("'Claim another boon.' with no claimed screen of ours: a row, nothing claimed", function()
    reset()
    vitals(10000)
    another()
    expect(#claimsSent()).toBe(0)
    expect(rowWith("no second pick") ~= nil).toBeTrue()
  end)
end)

describe("a late edge, a death in a window, and Bodybuilder (the review of the fixes)", function()
  it("a leave whose line comes after the sample was saved takes the sample back", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 98
    vitals(11000)
    clock = clock + 2
    vitals(9000)                      -- the boons go (GMCP first)
    pendingDone()                     -- 4 s: saved, and the leave has not come yet
    expect(samples()).toBe(1)
    raiseEvent("mnemosyne left")      -- then the leave (basher/001 ataxiaBasher_mnemLeft)
    expect(samples()).toBe(0)
    expect(rowWith("reset sample taken back") ~= nil).toBeTrue()
    expect(C.resetText()).toBe("reset 180 s, told")
  end)

  it("while a SURVEY ask is open the sample waits; the leave it finds drops it", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 98
    vitals(11000)
    clock = clock + 2
    vitals(9000)                      -- the boons go; the area change opens a SURVEY ask
    ataxiaTemp.mnemLeftTimer = tempTimer(2, function() end) -- as basher/001:2144 (ataxiaBasher_mnemLeftMaybe)
    for _ = 1, 3 do pendingDone() end -- 12 s: three silent windows
    vitals(9000)
    expect(samples()).toBe(0)
    ataxiaTemp.mnemLeftTimer = nil    -- as basher/001:2185; then ataxiaBasher_mnemLeft raises the leave
    raiseEvent("mnemosyne left")
    pendingDone()
    expect(samples()).toBe(0)
  end)

  it("a SURVEY ask that finds the tower lets a real reset be saved", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 148
    vitals(11000)
    clock = clock + 2
    vitals(10000)                     -- the cape resets
    ataxiaTemp.mnemLeftTimer = tempTimer(2, function() end)
    pendingDone()
    expect(samples()).toBe(0)
    ataxiaTemp.mnemLeftTimer = nil    -- the answer names the tower (basher/001:2259, ataxiaBasher_mnemStillHere)
    pendingDone()
    expect(samples()).toBe(1)
  end)

  it("a death 3 s into GO!'s window leaves no stack behind it", function()
    reset()
    vitals(10000)
    kills(10, 10000)                  -- 11000
    clock = clock + 40
    vitals(11000)
    M.onGo()
    clock = clock + 3
    vitals(10000)                     -- the death's GMCP: the stack gone
    slain()
    clock = clock + 20
    vitals(10000)
    expect(ataxiaTemp.cape.count).toBe(0)
    expect(ataxiaTemp.cape.standard).toBe(10000)
    expect(pct(C.stackPct())).toBe(0)
    expect(C.screenLine()).toBeNil()
  end)

  it("Bodybuilder's maximum health per kill moves the standard: the reset still falls onto it", function()
    reset({ "Bodybuilder" })
    vitals(10000)
    for i = 1, 30 do                  -- +3 a kill (Bodybuilder) and +1% of that standard (the cape)
      clock = clock + 2
      kill((10000 + 3 * i) * (1 + i / 100))
    end
    expect(ataxiaTemp.cape.standard).toBe(10090)
    expect(pct(C.stackPct())).toBe(30)
    local last = clock
    clock = last + 148
    vitals(13117)
    clock = last + 150
    vitals(10090)                     -- the cape resets; Bodybuilder's 90 stay
    pendingDone()
    expect(ataxiaTemp.cape.count).toBe(0)
    expect(samples()).toBe(1)
    expect(pct(C.stackPct())).toBe(0)
  end)
end)

describe("what the screen and the pick say with no kill, or after a restart", function()
  it("no cape line on the boon screen with no cape kill this session", function()
    reset()
    vitals(10000)
    vitals(11000)                     -- maxhp rose, but no kill line came: not the cape's
    expect(C.screenLine()).toBeNil()
  end)

  it("Mudlet restarted in a wade with a full stack: the first reading is no 'no stack', the kills decide", function()
    reset()
    vitals(15000)                     -- the first GMCP after the restart; ataxiaTemp.cape is new
    for _ = 1, 5 do clock = clock + 2; kill(15000) end -- full: maxhp stays
    clock = clock + 70
    vitals(15000)                     -- still full, 70 s after the last kill
    expect(ataxiaTemp.cape.count).toBe(5)
    screen(OFFER)
    expect(rowWith("the cape has no stack")).toBeNil()
    expect(capeTimer() ~= nil).toBeTrue()
    expect(C.screenLine()).toBe("cape: 5 kills, stack not measured yet, 110 s left")
    clock = clock + 110
    vitals(10000)                     -- the reset: below the standard, which is known from here
    expect(ataxiaTemp.cape.standard).toBe(10000)
    expect(pct(C.stackPct())).toBe(0)
    expect(ataxiaTemp.cape.count).toBe(0)
  end)
end)

describe("mnem capepick settings", function()
  it("a value out of range names the limit", function()
    reset()
    M.command("capepick at 4000")
    expect(printed():find("the margin is 0 to 3600 s, not '4000'", 1, true) ~= nil).toBeTrue()
    M.command("capepick reset 0")
    expect(printed():find("the told reset is more than 0 and at most 3600 s, not '0'", 1, true) ~= nil).toBeTrue()
    expect(ataxia.settings.cape.margin).toBeNil()
    expect(ataxia.settings.cape.reset).toBeNil()
  end)

  it("the defaults are not written into the save: a later change of the told value reaches every profile", function()
    reset()
    vitals(10000)
    kills(10, 10000)
    screen(OFFER)
    M.command("capepick")
    expect(ataxia.settings.cape.margin).toBeNil()
    expect(ataxia.settings.cape.reset).toBeNil()
    expect(ataxia.settings.cape.pick).toBeNil()
    local realTold = C.TOLD_RESET
    C.TOLD_RESET = 200
    local told = C.resetText()
    C.TOLD_RESET = realTold
    expect(told).toBe("reset 200 s, told")
    M.command("capepick at 45")
    expect(ataxia.settings.cape.margin).toBe(45)
  end)
end)

describe("mnem capepick", function()
  it("is listed in mnem help and reports its state", function()
    reset()
    M.help()
    expect(printed():find("mnem capepick", 1, true) ~= nil).toBeTrue()
    vitals(10000)
    kills(12, 10000)
    mock.echoed_lines = {}
    M.command("capepick")
    local out = printed()
    expect(out:find("cape pick: on, claims 60 s before the reset.", 1, true) ~= nil).toBeTrue()
    expect(out:find("reset 180 s, told", 1, true) ~= nil).toBeTrue()
    expect(out:find("cape: +12% health (standard 10000), 12/50 kills, 180 s left", 1, true) ~= nil).toBeTrue()
  end)
end)

-- The boon bands trial (014, review of vNEXT): a cape claim that runs before the offer summary draws the wade's arm itself,
-- and ranks by it. Before, C.recommendation called M.rankOffer(list) with no arm: false while none was drawn, so in an "on"
-- wade the cape claimed today's top instead of the band order's. M.scoreBoon is stubbed (the real scorer's boons do not give
-- two tops that differ): Leg is a legendary (band 4) with score 55, Def a Defence boon (band 3) with score 60.
describe("the cape's own ranking draws the trial's arm (a claim before the summary)", function()
  it("an 'on' draw: the arm is drawn at the cape's pick, and the RECOMMEND follows the band order", function()
    reset()
    local real = { score = M.scoreBoon, set = ataxia.settings.mnemBandRank, class = gmcp.Char.Status.class,
                   season = M.season, save = M._historySave, lastOffered = M.run.lastOffered, wades = ataxiaWades }
    local function opt(name, parts, rec)
      local r = { name = name, parts = {}, score = 0, rec = rec or {}, conflicts = {}, effects = {}, flags = {}, rates = {} }
      for _, p in ipairs(parts) do
        r.parts[#r.parts + 1] = { pts = p[1], why = p[2] }
        r.score = r.score + p[1]
      end
      return r
    end
    local got = {}
    local ok, err = pcall(function()
      ataxia.settings.mnemBandRank = nil
      ataxiaWades = { insights = function() return { bstat = {} } end }   -- the wade analysis is here (014 M.bandRankOn)
      gmcp.Char.Status.class = "Magi"
      M.season = function() return 3, "from the date" end
      M._historySave = function() end
      M.scoreBoon = function(n)
        if n == "Leg" then return opt("Leg", { { 15, "Offence" }, { 40, "legendary" } }, { rarity = "legendary" }) end
        return opt(n, { { 30, "Defence" }, { 30, "y" } })
      end
      M.run.lastOffered = { "Leg", "Def" }
      M._lastAdvice = nil                              -- the summary has not run: the cape ranks for itself
      M.history.bandTrial = { ["magi|3"] = 3 }         -- the next draw (index 3) is ON
      got.before = M.history.bandArm
      got.name, got.why = C.recommendation()
    end)
    M.scoreBoon, ataxia.settings.mnemBandRank, gmcp.Char.Status.class = real.score, real.set, real.class
    M.season, M._historySave, M.run.lastOffered, ataxiaWades = real.season, real.save, real.lastOffered, real.wades
    assert(ok, err)
    expect(got.before).toBeNil()
    expect(got.name).toBe("Leg")                       -- today's order would say Def (60 against 55)
    expect(M.history.bandArm.run).toBe(260)
    expect(M.history.bandArm.arm).toBe(true)
    expect(M.history.bandTrial["magi|3"]).toBe(4)
  end)
end)


-- Review of the v4.7.644 checklist (A): with bands on, every option in band 0 gave no RECOMMEND, so the cape claimed nothing
-- and its stack was lost (v4.7.643 claimed the best redundant option). A band block ("nothing new") may be claimed; a block
-- from scoreBoon (a conflict with a boon we hold) never.
describe("the cape's claim when every option is band 0", function()
  local function opt(name, pts, why, blocked)
    return { name = name, parts = { { pts = pts, why = "Utility" }, { pts = -20, why = why } }, score = pts - 20, rec = {},
             conflicts = {}, effects = {}, flags = {}, rates = {}, blocked = blocked }
  end
  -- The claim of the cape with bands on over three stubbed options; `summaryFirst`: the summary ran (path 1) or not (path 2).
  local function claim(summaryFirst, scorer)
    reset()
    local real = { score = M.scoreBoon, set = ataxia.settings.mnemBandRank, echo = M.echo, lastOffered = M.run.lastOffered,
                   wades = ataxiaWades }
    local name, why
    local ok, err = pcall(function()
      ataxia.settings.mnemBandRank = true
      ataxiaWades = nil
      M.echo = function() end
      M.scoreBoon = scorer
      M.run.lastOffered = { "Alpha", "Beta", "Gamma" }
      M._lastAdvice = nil
      if summaryFirst then M.offerSummary(M.run.lastOffered) end
      name, why = C.recommendation()
    end)
    M.scoreBoon, ataxia.settings.mnemBandRank, M.echo, M.run.lastOffered = real.score, real.set, real.echo, real.lastOffered
    ataxiaWades = real.wades
    assert(ok, err)
    return name, why
  end
  local redundant = function(n)
    if n == "Beta" then return opt(n, 14, "nothing new") end   -- the best inner of the three
    if n == "Alpha" then return opt(n, 12, "nothing new") end
    return opt(n, 10, "nothing new")
  end
  local conflicts = function(n) return opt(n, 14, "conflicts with Zed", "conflicts with Zed") end

  it("path 1, the summary has run: claims the first of the band order, and says why", function()
    local name, why = claim(true, redundant)
    expect(name).toBe("Beta")
    expect(why).toBe("every option is band 0; Beta keeps the cape stack")
  end)

  it("path 2, the cape ranks for itself: the same claim", function()
    local name, why = claim(false, redundant)
    expect(name).toBe("Beta")
    expect(why).toBe("every option is band 0; Beta keeps the cape stack")
  end)

  it("every option blocked by a real conflict: no claim, with today's reason (both paths)", function()
    for _, first in ipairs({ true, false }) do
      local name, why = claim(first, conflicts)
      expect(name).toBeNil()
      expect(why).toBe("no clean RECOMMEND: conflicts with Zed")
    end
  end)
end)


-- Review of v4.7.644 (I), through the real offer screen (004): a BOON REROLL before the summary of the first screen prints.
-- The summary is a timer: screen 1's wrote its band row under screen 2 (tools/wade_db.py keeps a screen's first row).
describe("a summary of a screen that a reroll replaced writes no band row", function()
  it("screen 1's summary after screen 2 opened: no row; screen 2's: one", function()
    reset()
    local real = { set = ataxia.settings.mnemBandRank, wades = ataxiaWades, echo = M.echo }
    local rows = {}
    local ok, err = pcall(function()
      ataxia.settings.mnemBandRank = true
      ataxiaWades = { onBand = function(arm, b, t, how) rows[#rows + 1] = { arm, b, t, how } end,
                      onScreen = function() end, onOffer = function() end }   -- the wade log (020), as 004 calls it
      M.echo = function() end
      screen({ "Ogre's Speed", "Restoration" })
      local list1 = { M.run.lastOffered[1], M.run.lastOffered[2] }
      screen({ "Cavalry", "Hyperfixate" })
      expect(M.run.lastOffered[1]).toBe("Cavalry")
      M.offerSummary(list1)                  -- the timer of screen 1
      expect(#rows).toBe(0)
      M.offerSummary({ "Cavalry", "Hyperfixate" })
      expect(#rows).toBe(1)
      expect(rows[1][4]).toBe("setting")
    end)
    ataxia.settings.mnemBandRank, ataxiaWades, M.echo = real.set, real.wades, real.echo
    assert(ok, err)
  end)
end)


-- Review of e183acac (4): the cape's AUTOMATIC claim never takes a permanent harm, or ends the cape's life-steal, when a harmless
-- option is on the screen (the release session, 2026-12-09). The shown RECOMMEND stays v6. The REAL scorer and seed run here; the
-- library entries added below ("Test ...") are modelled on the seed's own texts (010: Hyperfixate, Inflammable, Death's Demise).
describe("the cape's claim never takes a harm when a harmless option is there", function()
  local function claimOf(claims, lib, offer, summaryFirst)
    reset(claims)
    for n, rec in pairs(lib or {}) do M.history.boonLibrary[n] = rec end
    local real = { set = ataxia.settings.mnemBandRank, echo = M.echo, lastOffered = M.run.lastOffered, wades = ataxiaWades }
    local name, why
    local ok, err = pcall(function()
      ataxia.settings.mnemBandRank = true
      ataxiaWades = nil
      M.echo = function() end
      M.run.lastOffered = offer
      M._lastAdvice = nil
      if summaryFirst then M.offerSummary(offer) end
      name, why = C.recommendation()
    end)
    ataxia.settings.mnemBandRank, M.echo, M.run.lastOffered, ataxiaWades = real.set, real.echo, real.lastOffered, real.wades
    assert(ok, err)
    return name, why
  end
  local CONFUSION = { ["Test Clarity"] = { description = "You are immune to the confusion affliction." } }
  local FIRE = { ["Test Fireward"] = { description = "You are immune to the burning affliction." } }

  it("4a: Death's Demise beside Gravedigger is never claimed (it ends the cape's life-steal): Hyperfixate is", function()
    for _, first in ipairs({ true, false }) do
      local name = claimOf({ "Gravedigger", "Test Clarity" }, CONFUSION, { "Death's Demise", "Hyperfixate" }, first)
      expect(name).toBe("Hyperfixate")
    end
  end)

  it("4a: with Death's Demise the only band-0 option there is no claim", function()
    for _, first in ipairs({ true, false }) do
      local name, why = claimOf({ "Gravedigger" }, nil, { "Death's Demise" }, first)
      expect(name).toBeNil()
      expect(why:find("no clean RECOMMEND", 1, true) ~= nil).toBeTrue()
    end
  end)

  it("4b/4c: Inflammable (permanent shivering) is the costly RECOMMEND; the cape claims the harmless Hyperfixate", function()
    for _, first in ipairs({ true, false }) do
      local name, why = claimOf({ "Hyperfixate" }, nil, { "Inflammable", "Hyperfixate" }, first)
      expect(name).toBe("Hyperfixate")
      expect(why:find("Inflammable", 1, true) ~= nil).toBeTrue()
    end
  end)

  it("4b: Inflammable with burning immunity held is band 0 by 'nothing new' but still costs shivering: never claimed", function()
    local clash = { ["Test Held"] = { description = "A held boon." },
                    ["Clash One"] = { description = "A boon.", conflictsWith = { "Test Held" } },
                    ["Clash Two"] = { description = "A boon.", conflictsWith = { "Test Held" } } }
    for n, rec in pairs(FIRE) do clash[n] = rec end
    for _, first in ipairs({ true, false }) do
      local name = claimOf({ "Test Fireward", "Test Held" }, clash, { "Inflammable", "Clash One", "Clash Two" }, first)
      expect(name).toBeNil()
    end
  end)

  it("4d: the armed notice names the pick and its reason before the claim", function()
    reset({ "Hyperfixate" })
    local real = { set = ataxia.settings.mnemBandRank, wades = ataxiaWades }
    local ok, err = pcall(function()
      ataxia.settings.mnemBandRank = true
      ataxiaWades = nil
      vitals(10000)
      kills(38, 10000)
      mock.echoed_lines = {}
      screen({ "Inflammable", "Hyperfixate" })      -- the real capture arms the timer (004 onBoonsOffered, 021 onScreen)
    end)
    ataxia.settings.mnemBandRank, ataxiaWades = real.set, real.wades
    assert(ok, err)
    local out = printed()
    expect(out:find("claims Hyperfixate (the RECOMMEND Inflammable is not claimed", 1, true) ~= nil).toBeTrue()
  end)
end)


-- Review of 6da8eeb1 (1): the guards read band fields, which exist only when the bands ran. With the band ranking off (the trial's
-- off arm, `mnem bands off`, a player with no analysis) the cape claimed Death's Demise beside Gravedigger and Corrupted Blood
-- beside Hyperfixate (also before v4.7.644). Same rules in BOTH orders, REAL scorer and seed; entries named "Test ..." are
-- modelled on the seed's texts. The screen of the last case is the fixture "w6 r17 s0" of test_boon_bands.lua.
describe("the cape's claim in both orders (bands on and off)", function()
  local class                                          -- a test's class (gmcp Char.Status); nil leaves it as it is
  local function claimOf(bands, claims, lib, offer, summaryFirst)
    reset(claims)
    for n, rec in pairs(lib or {}) do M.history.boonLibrary[n] = rec end
    local real = { set = ataxia.settings.mnemBandRank, echo = M.echo, lastOffered = M.run.lastOffered, wades = ataxiaWades,
                   class = gmcp.Char.Status.class }
    local name, why
    local ok, err = pcall(function()
      ataxia.settings.mnemBandRank = bands
      ataxiaWades = nil
      if class then gmcp.Char.Status.class = class end
      M.echo = function() end
      M.run.lastOffered = offer
      M._lastAdvice = nil
      if summaryFirst then M.offerSummary(offer) end
      name, why = C.recommendation()
    end)
    ataxia.settings.mnemBandRank, M.echo, M.run.lastOffered, ataxiaWades = real.set, real.echo, real.lastOffered, real.wades
    gmcp.Char.Status.class = real.class
    assert(ok, err)
    return name, why
  end
  local function eachOrder(f)
    for _, bands in ipairs({ false, true }) do
      for _, first in ipairs({ true, false }) do f(bands, first, "bands " .. tostring(bands) .. ", summary first " .. tostring(first)) end
    end
  end
  local CONFUSION = { ["Test Clarity"] = { description = "You are immune to the confusion affliction." } }

  it("Gravedigger held, {Death's Demise, Hyperfixate} with confusion immunity: Hyperfixate", function()
    eachOrder(function(bands, first, tag)
      local name = claimOf(bands, { "Gravedigger", "Test Clarity" }, CONFUSION, { "Death's Demise", "Hyperfixate" }, first)
      expect(tostring(name) .. " (" .. tag .. ")").toBe("Hyperfixate (" .. tag .. ")")
    end)
  end)

  it("Gravedigger held, {Death's Demise}: no claim", function()
    eachOrder(function(bands, first, tag)
      local name = claimOf(bands, { "Gravedigger" }, nil, { "Death's Demise" }, first)
      expect(tostring(name) .. " (" .. tag .. ")").toBe("nil (" .. tag .. ")")
    end)
  end)

  it("Gravedigger held, {Death's Demise, Inflammable}: no claim (the permanent shivering is strict: no other option, no claim)", function()
    eachOrder(function(bands, first, tag)
      local name = claimOf(bands, { "Gravedigger" }, nil, { "Death's Demise", "Inflammable" }, first)
      expect(tostring(name) .. " (" .. tag .. ")").toBe("nil (" .. tag .. ")")
    end)
  end)

  it("Hyperfixate held, {Corrupted Blood, Hyperfixate}: Hyperfixate, not the permanent nausea", function()
    eachOrder(function(bands, first, tag)
      local name = claimOf(bands, { "Hyperfixate" }, nil, { "Corrupted Blood", "Hyperfixate" }, first)
      expect(tostring(name) .. " (" .. tag .. ")").toBe("Hyperfixate (" .. tag .. ")")
    end)
  end)

  -- Review of 3cd86e16 (3): one harm test (014 M.harmOf) in both orders. Reckless Rage's "no shields" is a cost with bands on (Costly)
  -- and was no harm with bands off.
  it("Gravedigger held, {Death's Demise, Reckless Rage}: no claim (no shields is a harm in both orders)", function()
    eachOrder(function(bands, first, tag)
      local name = claimOf(bands, { "Gravedigger" }, nil, { "Death's Demise", "Reckless Rage" }, first)
      expect(tostring(name) .. " (" .. tag .. ")").toBe("nil (" .. tag .. ")")
    end)
  end)

  -- "worse for <class>" is a fit judgment (Costly with bands on), no harm to the cape's stack: with bands on it blocked the claim.
  it("a Dragon, {Strength of Lessers, Corrupted Blood}: Strength of Lessers (worse for dragon is no harm)", function()
    class = "Dragon"
    local ok, err = pcall(function()
      eachOrder(function(bands, first, tag)
        local name = claimOf(bands, { "Hyperfixate" }, nil, { "Strength of Lessers", "Corrupted Blood" }, first)
        expect(tostring(name) .. " (" .. tag .. ")").toBe("Strength of Lessers (" .. tag .. ")")
      end)
    end)
    class = nil
    assert(ok, err)
  end)

  -- Review of 3cd86e16 (4): a cost that still cures (stupidity muddled further) is no permanent affliction.
  it("Gravedigger held, {Death's Demise, Tainted Grail}: Tainted Grail (its cost is curable)", function()
    eachOrder(function(bands, first, tag)
      local name = claimOf(bands, { "Gravedigger" }, nil, { "Death's Demise", "Tainted Grail" }, first)
      expect(tostring(name) .. " (" .. tag .. ")").toBe("Tainted Grail (" .. tag .. ")")
    end)
  end)

  -- Review of eec4b138 (B): a cost cures only on a positive sign; a wording with no bad word ("constant confusion") is harm.
  it("Gravedigger held, {Death's Demise, a boon with 'constant confusion'}: no claim (an unknown wording is no cure)", function()
    local LIBC = { ["Test Constant"] = { description = "You attack 10% faster but you suffer constant confusion.", rarity = "common" } }
    eachOrder(function(bands, first, tag)
      local name = claimOf(bands, { "Gravedigger" }, LIBC, { "Death's Demise", "Test Constant" }, first)
      expect(tostring(name) .. " (" .. tag .. ")").toBe("nil (" .. tag .. ")")
    end)
  end)

  -- Review of eec4b138 (A): after a reload `run.active` is false inside the tower; the held boons came back empty, so Death's
  -- Demise lost its "pointless beside Gravedigger" flag and the cape claimed it.
  it("after a reload (run not active, inside the tower, climb open): Gravedigger is still held, no claim of Death's Demise", function()
    eachOrder(function(bands, first, tag)
      local realReset = reset
      local name
      local ok, err = pcall(function()
        reset = function(claims)
          realReset(claims)
          M.run.active = false
          M.history.climb = { run = M.history.run, ripple = 5 }
        end
        name = claimOf(bands, { "Gravedigger" }, nil, { "Death's Demise", "Corrupted Blood" }, first)
      end)
      reset = realReset
      assert(ok, err)
      expect(tostring(name) .. " (" .. tag .. ")").toBe("nil (" .. tag .. ")")
    end)
  end)

  it("an ended climb (no open climb) inside the tower: its claims are not held", function()
    reset({ "Gravedigger" })
    M.run.active = false
    M.history.climb = nil
    expect(M._heldBoons()["Gravedigger"]).toBeNil()
    M.history.climb = { run = M.history.run - 1, ripple = 9 }     -- an older number's mark is no open climb
    expect(M._heldBoons()["Gravedigger"]).toBeNil()
    M.history.climb = { run = M.history.run, ripple = 9, paused = true }   -- a paused climb (review of 6c0d48bd)
    expect(M._heldBoons()["Gravedigger"]).toBeNil()
    M.history.climb = { run = M.history.run, ripple = 9 }
    expect(M._heldBoons()["Gravedigger"]).toBe(true)
    ataxiaBasher.inMnemosyne = false                                 -- outside the tower: no reload gap
    expect(M._heldBoons()["Gravedigger"]).toBeNil()
    ataxiaBasher.inMnemosyne = true
  end)

  -- Review of 6c0d48bd (4): 015 read `run.active` for "tracked" while `_heldBoons` read the reload gap, so the combo line said
  -- "what you hold is not known" beside a held list.
  it("in the reload gap the combo line knows what we hold (015 uses the same test)", function()
    reset({ "Ogre's Defence", "Ogre's Speed" })
    M.run.active = false
    M.history.climb = { run = M.history.run, ripple = 5 }
    local rows = M.comboOfferLines("Ogre's Strike", M._heldBoons(), {})
    local text = table.concat(rows or {}, "\n")
    expect(text:find("THIS ONE COMPLETES IT", 1, true) ~= nil).toBeTrue()
    expect(text:find("not known", 1, true)).toBeNil()
  end)

  -- Review of 38886b46 (HIGH): "incurable dementia" and "uncurable stupidity" have no "permanent" word; the cost does not cure.
  for _, boon in ipairs({ "Matter Over Mind", "Creville's Legacy" }) do
    it("Gravedigger held, {Death's Demise, " .. boon .. "}: no claim (the cost is incurable)", function()
      eachOrder(function(bands, first, tag)
        local name = claimOf(bands, { "Gravedigger" }, nil, { "Death's Demise", boon }, first)
        expect(tostring(name) .. " (" .. tag .. ")").toBe("nil (" .. tag .. ")")
      end)
    end)
    it("{" .. boon .. "} alone: no claim", function()
      eachOrder(function(bands, first, tag)
        local name = claimOf(bands, { "Hyperfixate" }, nil, { boon }, first)
        expect(tostring(name) .. " (" .. tag .. ")").toBe("nil (" .. tag .. ")")
      end)
    end)
  end

  it("{Corrupted Cold, Corrupted Current, Snowflake, Restoration} (w6 r17 s0): Restoration, no Corrupted boon", function()
    eachOrder(function(bands, first, tag)
      local name = claimOf(bands, { "Acrobat", "Cleave" }, nil, { "Corrupted Cold", "Corrupted Current", "Snowflake", "Restoration" }, first)
      expect(tostring(name) .. " (" .. tag .. ")").toBe("Restoration (" .. tag .. ")")
    end)
  end)
end)


-- Review of 6da8eeb1 (2): the armed notice with no pick said "claims the RECOMMEND"; (3): `_lastAdvice` is saved with `ataxia` and
-- comes back at load, so a later screen with the same options could use an old advice.
describe("the cape's armed notice and the age of the advice", function()
  it("2: with no pick the armed notice says 'no claim' and why, with the time left", function()
    reset({ "Gravedigger" })
    local real = { set = ataxia.settings.mnemBandRank, wades = ataxiaWades }
    local ok, err = pcall(function()
      ataxia.settings.mnemBandRank = false
      ataxiaWades = nil
      vitals(10000)
      kills(38, 10000)
      mock.echoed_lines = {}
      screen({ "Death's Demise" })
    end)
    ataxia.settings.mnemBandRank, ataxiaWades = real.set, real.wades
    assert(ok, err)
    local out = printed()
    expect(out:find("cape pick: no claim -- no clean RECOMMEND", 1, true) ~= nil).toBeTrue()
    expect(out:find("s left", 1, true) ~= nil).toBeTrue()
    expect(out:find("claims the RECOMMEND", 1, true) == nil).toBeTrue()
  end)

  it("3: an advice that is older than the open screen is not used; a fresh one is", function()
    reset()
    local real = { set = ataxia.settings.mnemBandRank, wades = ataxiaWades, lastOffered = M.run.lastOffered }
    local got = {}
    local ok, err = pcall(function()
      ataxia.settings.mnemBandRank = false
      ataxiaWades = nil
      local offer = { "Argent Scales", "Adroit" }
      vitals(10000)
      kills(38, 10000)
      screen(offer)                                       -- the screen opens now (sc.at = clock)
      local rk = M.rankOffer(offer)
      got.top, got.other = rk[1].name, rk[2].name
      local function advice(at)
        return { list = offer, ranked = { rk[2], rk[1] }, at = at, recommend = rk[2].name, bands = false, how = "setting" }
      end
      M._lastAdvice = advice(clock - 500)                 -- from an earlier session or screen
      got.stale = C.recommendation()
      M._lastAdvice = advice(clock + 1)                   -- the summary of this screen
      got.fresh = C.recommendation()
    end)
    ataxia.settings.mnemBandRank, ataxiaWades, M.run.lastOffered = real.set, real.wades, real.lastOffered
    assert(ok, err)
    expect(got.stale).toBe(got.top)
    expect(got.fresh).toBe(got.other)
    expect(got.top ~= got.other).toBeTrue()
  end)
end)

-- Review of 3cd86e16 (5): the advice records the order that made it; the cape uses it only in that order.
describe("the cape does not use an advice that another order made", function()
  it("bands off at the summary, then `mnem bands on`: the old advice is not used; the same order's is", function()
    reset()
    local real = { set = ataxia.settings.mnemBandRank, wades = ataxiaWades, lastOffered = M.run.lastOffered }
    local got = {}
    local ok, err = pcall(function()
      ataxiaWades = nil
      local offer = { "Argent Scales", "Adroit" }
      vitals(10000)
      kills(38, 10000)
      ataxia.settings.mnemBandRank = false
      screen(offer)
      local rkOn = M.rankOffer(offer, nil, nil, true)
      got.honest = rkOn[1].name
      got.other = rkOn[2].name                            -- what a reversed advice would name
      M._lastAdvice = { list = offer, ranked = { rkOn[2], rkOn[1] }, at = clock + 1, recommend = rkOn[2].name, bands = false,
                        how = "setting" }
      ataxia.settings.mnemBandRank = true                 -- `mnem bands on` after the summary
      got.old = C.recommendation()
      M._lastAdvice = { list = offer, ranked = { rkOn[2], rkOn[1] }, at = clock + 1, recommend = rkOn[2].name, bands = true,
                        how = "setting" }
      got.same = C.recommendation()
      M._lastAdvice = { list = offer, ranked = { rkOn[2], rkOn[1] }, at = clock + 1, recommend = rkOn[2].name, bands = true }
      got.noHow = C.recommendation()                      -- an advice saved before vNEXT has no `how`: ranked again
    end)
    ataxia.settings.mnemBandRank, ataxiaWades, M.run.lastOffered = real.set, real.wades, real.lastOffered
    assert(ok, err)
    expect(got.honest ~= got.other).toBeTrue()
    expect(got.old).toBe(got.honest)
    expect(got.same).toBe(got.other)
    expect(got.noHow).toBe(got.honest)
  end)

  -- Review of 38886b46: `bands off` at the summary, then `bands trial` before an arm is drawn. M.bandRankOn(false) reads false
  -- both times (no arm yet: false, "trial"), so the bands test alone kept the off advice; the trial's first draw is on.
  it("bands off at the summary, then `mnem bands trial` with no arm yet: the advice is ranked again, and the arm drawn", function()
    reset()
    local real = { set = ataxia.settings.mnemBandRank, wades = ataxiaWades, lastOffered = M.run.lastOffered, active = M.run.active,
                   arm = M.history.bandArm, trial = M.history.bandTrial, nt = M.history.bandNoTrial }
    local got = {}
    local ok, err = pcall(function()
      ataxiaWades = nil
      local offer = { "Argent Scales", "Adroit" }
      vitals(10000)
      kills(38, 10000)
      M.run.active = true
      M.history.bandArm, M.history.bandTrial, M.history.bandNoTrial = nil, nil, nil
      ataxia.settings.mnemBandRank = false
      screen(offer)
      ataxiaWades = { insights = function() return { bstat = {} } end }   -- the analysis runs here (after the screen's wade log call)
      local rkOn = M.rankOffer(offer, nil, nil, true)
      got.honest, got.other = rkOn[1].name, rkOn[2].name
      M._lastAdvice = { list = offer, ranked = { rkOn[2], rkOn[1] }, at = clock + 1, recommend = rkOn[2].name, bands = false,
                        how = "setting" }
      ataxia.settings.mnemBandRank = nil                  -- `mnem bands trial`
      got.pick = C.recommendation()
      got.arm = M.history.bandArm and M.history.bandArm.arm
    end)
    ataxia.settings.mnemBandRank, ataxiaWades, M.run.lastOffered, M.run.active = real.set, real.wades, real.lastOffered, real.active
    M.history.bandArm, M.history.bandTrial, M.history.bandNoTrial = real.arm, real.trial, real.nt
    assert(ok, err)
    expect(got.honest ~= got.other).toBeTrue()
    expect(got.arm).toBe(true)                            -- the first draw of a cell is on
    expect(got.pick).toBe(got.honest)
  end)
end)

-- Teardown: every replaced global back, whatever failed above.
pcall(function()
  table.save, table.load = realSave, realLoad
  for name, s in pairs(SAVED) do _G[name] = s.v end
end)
