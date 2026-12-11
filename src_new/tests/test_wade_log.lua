-- test_wade_log.lua -- the wade log (mnemosyne/020, `wadelog`).
--
-- Feeds game lines, one physical line at a time, to the REAL trigger files (pattern and body), to the
-- REAL mnemosyne scripts behind them and to the real 020, and reads the rows that would be in the file
-- (io.open mocked: nothing reaches the disk). What Python makes of the rows: tools/test_wade_analysis.py.
-- One shared Lua state: every global this file creates or replaces is restored at the end.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realIo = io
-- The boon text of Arcane Will, as the game gave it (kb/raw/live/2026-12-04_boon-library_arcane-will.txt).
local function arcaneWillText()
  local f = assert(realIo.open("kb/raw/live/2026-12-04_boon-library_arcane-will.txt", "r"))
  local text
  for l in f:lines() do text = text or l:gsub("\r$", ""):match("^Arcane Will: (.+)$") end
  f:close()
  return assert(text, "no Arcane Will row")
end

local ok, err = pcall(function()

local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
local TRG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local TL = dofile("src_new/tests/trigger_lib.lua")

local clock, timers, temps, echoes, sent, files, buffer, handlers, opened = 0, {}, {}, {}, {}, {}, {}, {}, {}

getEpoch = function() return clock end
tempTimer = function(d, fn) timers[#timers + 1] = { at = clock + d, fn = fn }; return #timers end
killTimer = function(id) if timers[id] then timers[id].fn = nil end end
tempRegexTrigger = function(pat, fn) temps[#temps + 1] = { pat = pat, fn = fn }; return #temps end
tempExactMatchTrigger = function(pat, fn) temps[#temps + 1] = { exact = pat, fn = fn }; return #temps end
killTrigger = function(id) if temps[id] then temps[id].fn = nil end end
registerAnonymousEventHandler = function(ev, fn) handlers[#handlers + 1] = { ev = ev, fn = fn }; return #handlers end
killAnonymousEventHandler = function(id) handlers[id] = { ev = "", fn = function() end } end
raiseEvent = function(ev) for _, h in ipairs(handlers) do if h.ev == ev and type(h.fn) == "function" then h.fn(ev) end end end
getMudletHomeDir = function() return "/home/levi" end
ataxiaEcho = function(m) echoes[#echoes + 1] = tostring(m) end
cecho, echo, decho = function() end, function() end, function() end
for _, name in ipairs({ "fg", "bg", "selectString", "resetFormat", "deselect", "replace", "deleteLine", "moveCursor", "insertText", "setBold" }) do
  _G[name] = function() return 0 end
end
send = function(c) if c ~= "wade status" then sent[#sent + 1] = c end end -- `wade status` is the explorer's and the reporter's
openUrl = function(u) opened[#opened + 1] = u end
getLineNumber = function() return #buffer end
getLineCount = function() return #buffer end
getTimestamp = function(_, n) return ("10:21:%02d.500 "):format(n % 60) end
getLines = function(win, from, to)
  if type(win) ~= "string" then from, to = win, from end
  local out = {}
  for i = from + 1, to do out[#out + 1] = buffer[i] end
  return out
end
lfs = nil
ataxia_saveSettings = function() end
local json -- what yajl.to_value gives for insights.json
yajl = { to_value = function() if json == nil then error("bad json") end return json end, to_string = function() return "{}" end }
io = setmetatable({
  open = function(path, mode)
    if path:find("^src_new/") then return realIo.open(path, mode) end
    if mode == "a" then
      if files.refuse then return nil, "disk full" end
      files[path] = files[path] or ""
      return { write = function(_, ...) files[path] = files[path] .. table.concat({ ... }) end, close = function() end }
    end
    if mode == "w" then
      files[path] = ""
      return { write = function(_, ...) files[path] = files[path] .. table.concat({ ... }) end, close = function() end }
    end
    if not files[path] then return nil, "no such file" end
    return { read = function() return files[path] end, close = function() end }
  end,
}, { __index = realIo })

-- What the trigger bodies call in other systems: not under test here.
for _, name in ipairs({ "ataxiaGoWade_onWadeStart", "ataxiaGoWade_onEntered", "ataxiaGoWade_onDeath", "ataxiaGoWade_coinLeft",
  "ataxiaGoWade", "ataxiaBasher_mnemHere", "bashStats_recordIncoming", "ataxiaBasher_lastStandHit", "ataxiaWhy", "resetBashingStats",
  "ataxiaBasher_berserkersEdgeRevert", "ataxia_isClass", "systemDefup",
  -- the other readers of trigger 350 (basher/002, /003, /009) and of the cost line: another test file can leave them defined
  "bashStats_recordDamage", "ataxiaBasher_magiSurgeHit", "ataxiaBasher_rageProbeHit", "ataxiaBasher_bardBackHit", "ataxia_noteRecovery" }) do _G[name] = nil end

local function world()
  clock, timers, temps, echoes, sent, files, buffer, handlers, opened, json = 1000, {}, {}, {}, {}, {}, {}, {}, {}, nil
  -- mnemBandRank = false: a boon screen inside the tower (inMnemosyne) now draws the trial arm even with run.active unset (014); these tests pin today's sort.
  ataxia = { settings = { mnemBandRank = false }, defences = {}, afflictions = {}, denizensHere = {}, vitals = {} }
  ataxiaTemp = {}
  ataxiaBasher = { inMnemosyne = true, enabled = false, targetList = {} }
  bashStats = { totalDamage = 5000, combatTime = 10 }
  ataxiaVersion = "9.9.9"
  ataxiaWades = nil
  target = nil
  gmcp = { Char = { Status = { class = "Magi", race = "Horkval", level = "101 (50.5%)", gold = "2000", name = "Leviticus" },
                    Vitals = { hp = "6000", maxhp = "6000", maxmp = "5000", eq = "1", bal = "1" } }, Room = { Info = { num = 1, name = "a dune" } } }
  for _, f in ipairs({ "001_HTTP_Client", "002_Reporter_API", "004_Parsers", "007_History", "015_Boon_Combos", "020_Wade_Log" }) do
    dofile(SCR .. "mnemosyne/" .. f .. ".lua")
  end
  return ataxia.mnemosyne
end

-- The real attack-line reader and the real "who hit us" (basher/001), once.
world()
dofile(SCR .. "basher/001_Bashing_Functions.lua")

local FILES = { "340_Slain", "351_Health_Lost_By_Type", "mnemosyne/001_Run_Start", "mnemosyne/002_Ripple_Level", "mnemosyne/003_Effects",
  "mnemosyne/004_Boons_Offered", "mnemosyne/006_Go", "mnemosyne/007_Death", "mnemosyne/008_Objective", "mnemosyne/009_Run_End",
  "mnemosyne/013_Boons_List_Row", "mnemosyne/016_Run_Pause", "mnemosyne/076_Remaining_Lives", "mnemosyne/077_Boon_Claim_Confirmed", "mnemosyne/126_Boon_Claim_Refused", "mnemosyne/095_Boon_Combo_Granted",
  "mnemosyne/123_Wade_Difficulty", "mnemosyne/124_Immunity_Stopped_It", "mnemosyne/132_Revel_In_Slaughter",
  "715_Got_Unknown_Aff", "038_Limb_Broken_L1", "highlighting/027_Parry_Success" }
local TRIGGERS = {}
for _, f in ipairs(FILES) do TRIGGERS[#TRIGGERS + 1] = { path = TRG .. f .. ".lua", pats = TL.patterns(TRG .. f .. ".lua") } end

-- Patterns that trigger_lib's small evaluator cannot judge, with the same match in Lua. Keyed by the whole
-- pattern: when a trigger's pattern changes, its row here no longer applies and the evaluator raises.
local BY_HAND = {
  [ [[^You have been slain by (.+?)\.?$]] ] = function(l)
    local k = l:match("^You have been slain by (.+)$")
    return k and { l, (k:gsub("%.$", "")) }
  end,
  [ [[^(\S.*?)\s\s+(\d+)\s\s+(common|uncommon|rare|legendary|mythical)\s*$]] ] = function(l)
    local name, n, r = l:match("^(%S.-)%s%s+(%d+)%s%s+(%a+)%s*$")
    return name and ({ common = 1, uncommon = 1, rare = 1, legendary = 1, mythical = 1 })[r] and { l, name, n, r } or nil
  end,
  [ [[Remaining lives:\s*(\d+)]] ] = function(l) local n = l:match("Remaining lives:%s*(%d+)"); return n and { l, n } end,
  [ [[flickers of power that may aide you]] ] = function(l) return l:find("flickers of power that may aide you", 1, true) and { l } or nil end,
  [ [[A fulgent eddy falls still]] ] = function(l) return l:find("A fulgent eddy falls still", 1, true) and { l } or nil end,
}
local function captures(pats, ln)
  for _, p in ipairs(pats) do
    local m
    if BY_HAND[p.pat] then m = BY_HAND[p.pat](ln) else m = TL.captures({ p }, ln) end
    if m then return m end
  end
end

local function wait(sec)
  local stop = clock + sec
  while true do
    local nxt
    for i, t in ipairs(timers) do if t.fn and t.at <= stop and (not nxt or t.at < timers[nxt].at) then nxt = i end end
    if not nxt then break end
    local t = timers[nxt]
    clock = math.max(clock, t.at)
    local fn = t.fn
    t.fn = nil
    fn()
  end
  clock = stop
end

-- One physical line: the temporary captures first, then each trigger file whose own pattern matches.
local function feed(text)
  for ln in (text .. "\n"):gmatch("([^\n]*)\n") do
    buffer[#buffer + 1] = ln
    line = ln
    for i = 1, #temps do
      local t = temps[i]
      if t.fn and (t.exact == ln or t.pat == "^.*$" or (t.pat and t.pat:find("received message", 1, true) and ln:find("^You just received message #%d+ from Achaea%.$"))) then t.fn() end
    end
    for _, tr in ipairs(TRIGGERS) do
      local m = captures(tr.pats, ln)
      if m then matches = m; dofile(tr.path) end
    end
  end
end

local function vitals(hp) gmcp.Char.Vitals.hp = tostring(hp); raiseEvent("gmcp.Char.Vitals") end

local function leftLine() ataxiaBasher.inMnemosyne = false; raiseEvent("mnemosyne left") end
local function left() leftLine(); wait(121) end

local function text()
  for path, t in pairs(files) do if path ~= "refuse" and path:find("%.jsonl$") then return t end end
  return ""
end
local function rows(kind)
  local out = {}
  for ln in text():gmatch("[^\n]+") do if not kind or ln:find('"e":"' .. kind .. '"', 1, true) then out[#out + 1] = ln end end
  return out
end
local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function echoed(part) for _, e in ipairs(echoes) do if has(e, part) then return true end end return false end

-- kb/raw/live/gowade_session_2026-12-02.txt:178 (the row as it wraps)
local START = "You begin to wade out into the depths of the Mnemosyne, Creation shivering around you as that which was and that which "
-- kb/raw/live/2026-11-21_wade-status_ricketts-splinterbark-abbadon.txt, the effects shortened to two
local function status(n, effects)
  return "You wade " .. n .. " ripples deep into the tides of memory:\n" .. ("-"):rep(80) .. [[

Remaining lives:              2
Rerolls:                      0
Wave progress:                0%
Objective:                    defeat 1 waves of enemies (0/1)
Reward:                       a fulgent eddy
Denizen levels increased by:  330
Denizen speed increased by:   8
]] .. (effects and ([[
Ongoing effects:
--------------------------------------------------------------------------------
Suffering of Abbadon:    Slaying a denizen has a chance to evoke a memory of the Suffering God and spawn either a thornwall or gravehands in your location.
Ricketts:                Attacking a denizen causes some of your limbs to break.
]]) or "") .. ("-"):rep(80)
end
-- Modelled on kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt (the offer screen)
local function screen(...)
  local t = { "As the Mnemosyne stretches ever on, you see flickers of power that may aide you:", ("-"):rep(80) }
  for _, b in ipairs({ ... }) do t[#t + 1] = b .. ":                  It does something." end
  t[#t + 1] = ("-"):rep(80)
  return table.concat(t, "\n")
end
-- kb/raw/live/mnemosyne-tashla-prey_2026-11-10.txt:296-340, our death and the end of that wade
local DEATH = [[
Bending his arm, a tash'la warrior leaps into the air and brings his geode-encrusted elbow down upon you with a sickening crunch.
Health lost: 2495 (physical blunt).
Crying with outrage, a tash'la interceptor whips his crystalline hair at you, its hard lengths raking across your face and drawing blood.
Health lost: 1367 (physical blunt).
Health lost: 730 (physical cutting).]]
local SLAIN = "You have been slain by a tash'la interceptor."
local THREADS = "The Mnemosyne releases its hold, weaving 33 shimmering threads into your possession."
local MESSAGE = "You just received message #74 from Achaea."

describe("wade log: a wade from the first line to the last", function()
  it("writes the status, the boons, the fight and the death", function()
    local M = world()
    feed(START)
    feed(screen("Songstep", "Iron Throat"))
    wait(4)
    M.onBoonClaim("songstep")
    feed("A fulgent eddy falls still.")
    feed(status(43))
    feed("GO!")
    feed(status(43, true))
    wait(3)
    ataxia.denizensHere = { ["1"] = "a tash'la warrior", ["2"] = "a tash'la interceptor", ["3"] = "a tash'la warrior" }
    ataxia.afflictions = { paralysis = true, asthma = false }
    vitals(3000)
    feed("You have slain a tash'la miner, retrieving the corpse.")
    feed(DEATH)
    vitals(0)
    ataxia.denizensHere = {} -- GMCP comes before the text: the room can be empty at the line
    ataxia.afflictions = {}
    wait(1)
    feed(SLAIN)
    feed(THREADS)
    feed(MESSAGE)

    expect(has(rows("open")[1], '"ver":"9.9.9"')).toBeTrue()
    expect(#rows("start")).toBe(1)
    expect(has(rows("offer")[1], '"b":["Songstep","Iron Throat"]')).toBeTrue()
    expect(has(rows("claim")[1], '"b":"Songstep"')).toBeTrue()
    expect(has(rows("claim")[1], '"ok":true')).toBeTrue()
    local st = rows("status")
    expect(#st).toBe(1) -- two blocks inside 2 s are one row, and it has the effects of the second
    for _, part in ipairs({ '"n":43', '"lives":2', '"dlevel":330', '"dspeed":8', '"affixes":["Ricketts","Suffering of Abbadon"]', '"go":true',
        '"class":"Magi"', '"race":"Horkval"', '"lvl":101.5', '"gold":2000', '"mhp":6000', '"objective":"defeat 1 waves of enemies (0/1)"' }) do
      if not has(st[1], part) then error(part .. " is not in " .. st[1], 0) end
    end
    local d = rows("death")
    expect(#d).toBe(1)
    for _, part in ipairs({ '"killer":"a tash\'la interceptor"', '"n":43', '"den":{"a tash\'la interceptor":1,"a tash\'la warrior":2}',
        '"aff":["paralysis"]', '[-1,2495,"physical blunt","tash\'la warrior"', '[-1,730,"physical cutting","tash\'la interceptor"', '"hp":[[-1,50]' }) do
      if not has(d[1], part) then error(part .. " is not in " .. d[1], 0) end
    end
    local r = rows("rip")
    expect(#r).toBe(1)
    for _, part in ipairs({ '"done":false', '"deaths":1', '"minhp":0', '"nk":1', '"kills":{"tash\'la miner":1}', '"din":4592',
        '["tash\'la warrior","physical blunt",1,2495,2495]', '["tash\'la interceptor","physical blunt",1,1367,1367]' }) do
      if not has(r[1], part) then error(part .. " is not in " .. r[1], 0) end
    end
    expect(has(rows("end")[1], '"threads":33')).toBeTrue()
    expect(echoed("Wade log")).toBeFalse()
  end)

  it("with no status at the boon screen each ripple still gets its own number", function()
    -- no tracker token: nobody asks for the status there, so the first one of a ripple comes after GO!
    world()
    feed(START); feed(screen("A boon", "B boon")); wait(4); feed("GO!"); wait(1); feed(status(1)); wait(60)
    feed(screen("C boon", "D boon")); wait(4); feed("GO!"); feed("Health lost: 10 (fire)."); wait(1); feed(status(2)); wait(50)
    feed(screen("E boon", "F boon")); wait(4); feed("GO!"); wait(40) -- and this one has no status at all
    left()
    local r = rows("rip")
    expect(#r).toBe(3)
    expect(has(r[1], '"n":1') and has(r[1], '"sec":61') and has(r[1], '"done":true')).toBeTrue()
    expect(has(r[2], '"n":2') and has(r[2], '"sec":51') and has(r[2], '"din":10') and has(r[2], '"done":true')).toBeTrue()
    expect(has(r[3], '"n":3') and has(r[3], '"sec":40') and not has(r[3], "partial")).toBeTrue()
    local o = rows("offer")
    expect(has(o[1], '"at":0') and has(o[2], '"at":1') and has(o[3], '"at":2')).toBeTrue()
  end)

  it("a resume with no status before GO! takes the number from the status after it", function()
    local M = world()
    feed(status(5)); feed("GO!"); wait(3)
    M.run.active = true
    feed("You whisper to the Mnemosyne and beseech that it grow still for a time.")
    vitals(3000); leftLine() -- the row after the pause line is no ripple, and after a pause nothing is in doubt
    expect(#rows("rip")).toBe(1)
    expect(#rows("left")).toBe(1)
    feed(SLAIN)
    expect(#rows("death")).toBe(0)
    feed(START); feed("GO!"); wait(1); feed(status(6)); wait(20); left()
    expect(#rows("rip")).toBe(2)
    expect(has(rows("rip")[2], '"n":6') and has(rows("rip")[2], '"sec":21')).toBeTrue()
  end)

  it("a reroll and a second pick belong to the ripple that was beaten", function()
    local M = world()
    feed(status(5)); feed("GO!"); wait(30)
    feed(screen("A boon", "B boon")); wait(4)
    feed(status(6)); wait(3) -- the number has moved on
    feed(screen("Songstep", "Iron Throat")); wait(4)
    M.onBoonClaim("songstep"); feed("A fulgent eddy falls still.")
    for _, r in ipairs({ rows("offer")[1], rows("offer")[2], rows("claim")[1] }) do expect(has(r, '"at":5')).toBeTrue() end
    expect(has(rows("claim")[1], '"n":6')).toBeTrue()
  end)

  it("needs no telemetry and sends only STAT", function()
    local M = world()
    feed(status(5)); feed("GO!"); feed(status(5)); wait(3)
    expect(M._inRun() and true or false).toBe(false) -- nothing is reported (our own record of the run goes on, v4.7.568)
    expect(table.concat(sent, "|")).toBe("stat")
    local function nextRipple(n) feed(screen("A boon", "B boon")); wait(4); feed(status(n)); feed("GO!"); feed(status(n)); wait(3) end
    -- The boon screen asks about a boon that was never contemplated (mnemosyne/004, v4.7.589): not the recorder.
    local function own()
      local out = {}
      for _, c in ipairs(sent) do if not c:find("^boon contemplate [AB] boon$") then out[#out + 1] = c end end
      return table.concat(out, "|")
    end
    nextRipple(6); nextRipple(14)
    expect(own()).toBe("stat")
    nextRipple(15)
    expect(own()).toBe("stat|stat") -- once in ten ripples
  end)

  it("a re-read of the old reward message ends nothing", function()
    world()
    feed(status(5)); wait(3)
    feed(THREADS); wait(3); feed("You can see nothing else here.")
    expect(#rows("end")).toBe(0)
  end)

  it("two ripples are two rows, and the time between GO! and the screen is the ripple's", function()
    world()
    feed(status(7)); feed("GO!"); wait(60)
    bashStats.totalDamage, bashStats.combatTime = 905000, 55
    feed(screen("A boon", "B boon")); wait(30)
    feed(status(8)); feed("GO!"); wait(10)
    left()
    local r = rows("rip")
    expect(#r).toBe(2)
    for _, part in ipairs({ '"n":7', '"sec":60', '"done":true', '"dout":900000', '"cbt":45', '"waves":1' }) do
      if not has(r[1], part) then error(part .. " is not in " .. r[1], 0) end
    end
    expect(has(r[2], '"n":8') and has(r[2], '"done":false') and has(r[2], '"sec":10')).toBeTrue()
    expect(#rows("left")).toBe(1)
  end)

  it("a hit at the boon screen belongs to no ripple", function()
    world()
    feed(status(7)); feed("GO!"); feed("Health lost: 10 (fire).")
    feed(screen("A boon", "B boon")); feed("Health lost: 999 (fire)."); wait(4)
    feed(status(8)); feed("GO!"); left()
    expect(has(rows("rip")[1], '"din":10')).toBeTrue()
    expect(has(rows("rip")[2], '"din":0')).toBeTrue()
  end)

  it("a death after a false 'left the tower' is in the log, and the wade ends with it", function()
    -- the wade of 2026-12-03, 10:36:48 to 10:37:33: stunned, no answer to SURVEY, the tower flag went off
    world()
    feed(status(41)); feed("GO!"); wait(60)
    leftLine(); wait(40)
    feed("Health lost: 1835 (cold)."); feed("You have been slain by a manifested nightmare."); wait(1)
    feed(THREADS); feed(MESSAGE); wait(10)
    feed(SLAIN)                          -- out of the tower now, and no doubt is left
    expect(#rows("death")).toBe(1)
    wait(200)
    expect(#rows("left")).toBe(0)
    expect(has(rows("death")[1], '"killer":"a manifested nightmare"') and has(rows("death")[1], '"n":41')).toBeTrue()
    expect(has(rows("rip")[1], '"sec":101') and has(rows("rip")[1], '"deaths":1')).toBeTrue()
    expect(#rows("end")).toBe(1)
    expect(text():find('"log":"deaths/', 1, true) ~= nil).toBeTrue()
  end)

  it("a pause from earlier in the wade does not make a later doubtful exit a sure one", function()
    local M = world()
    feed(status(40)); feed("GO!"); wait(3)
    M.run.active = true
    feed("You whisper to the Mnemosyne and beseech that it grow still for a time.")
    leftLine(); wait(60)
    feed(START); feed("GO!"); wait(1); feed(status(41)); wait(20)
    leftLine(); wait(5); feed(SLAIN)
    expect(#rows("death")).toBe(1)
  end)

  it("a status after a false 'left the tower' keeps the wade open", function()
    world()
    feed(status(41)); feed("GO!"); wait(60)
    leftLine(); wait(40); feed(status(41)); wait(200)
    expect(#rows("left")).toBe(0)
    feed(screen("A boon", "B boon"))
    expect(has(rows("rip")[1], '"n":41') and has(rows("rip")[1], '"done":true')).toBeTrue()
  end)

  it("a real exit with no end line closes the wade at the moment that we left", function()
    world()
    feed(status(41)); feed("GO!"); wait(60); left()
    expect(has(rows("rip")[1], '"sec":60')).toBeTrue()
    expect(#rows("left")).toBe(1)
    feed("You have slain a rat, retrieving the corpse."); feed(SLAIN)
    expect(#rows("rip")).toBe(1)
    expect(#rows("death")).toBe(0)
  end)

  it("a start that is a resume we did not know of: the status corrects the number", function()
    world()
    feed(START); feed("GO!"); wait(1); feed(status(36)); wait(20); left()
    expect(#rows("rip")).toBe(1)
    expect(has(rows("rip")[1], '"n":36') and has(rows("rip")[1], '"sec":21')).toBeTrue()
  end)

  it("outside the tower nothing is written", function()
    world()
    ataxiaBasher.inMnemosyne = false
    feed("You have slain a rat, retrieving the corpse."); feed("Health lost: 10 (fire)."); vitals(50); feed(SLAIN)
    feed("Songstep                       1          common")
    wait(5)
    expect(text()).toBe("")
  end)
end)

describe("wade log: pause, resume, death that is none", function()
  it("a resume says that it is one", function()
    local M = world()
    feed(START); feed(status(5)); wait(3)
    M.run.active = true
    feed("You whisper to the Mnemosyne and beseech that it grow still for a time.")
    expect(#rows("pause")).toBe(1)
    feed(START)
    expect(has(rows("start")[1], '"paused":false')).toBeTrue()
    expect(has(rows("start")[2], '"paused":true')).toBeTrue()
  end)

  it("a death that the Wrath and Righteousness save undoes is no death", function()
    local M = world()
    local held
    M.swarm = { deathHold = function(_, fn) held = fn; return true end }
    feed(status(5)); feed("GO!"); feed("Health lost: 10 (fire).")
    feed(SLAIN)
    expect(#rows("death")).toBe(0)
    held()
    expect(#rows("death")).toBe(1)
    expect(has(rows("death")[1], '"hits":[[0,10,"fire"')).toBeTrue()
  end)
end)

describe("wade log: boons", function()
  it("a claim that the game does not confirm is written as not ok", function()
    local M = world()
    feed(status(5)); feed(screen("Songstep", "Iron Throat")); wait(4)
    M.onBoonClaim("iron throat")
    M.onBoonClaim("songstep")
    feed("A fulgent eddy falls still.")
    M.onBoonClaim("iron throat")
    feed("GO!")
    local c = rows("claim")
    expect(#c).toBe(3)
    expect(has(c[1], '"b":"Iron Throat"') and has(c[1], '"ok":true')).toBeTrue()
    expect(has(c[2], '"b":"Songstep"') and has(c[2], '"ok":false')).toBeTrue()
    expect(has(c[3], '"b":"Iron Throat"') and has(c[3], '"ok":false')).toBeTrue()
  end)

  it("a combo reward is a claim", function()
    world()
    feed(status(5))
    feed("With every required boon now in hand, the mist of the Mnemosyne parts and bestows upon you another: Pack Tactics.")
    expect(has(rows("claim")[1], '"b":"Pack Tactics"') and has(rows("claim")[1], '"how":"combo"')).toBeTrue()
  end)

  it("the BOONS list is one row, and the same list again is none", function()
    world()
    feed(status(5))
    -- kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt
    local list = "Heavy Carapace                 1          common\nThirst for Power               1          uncommon"
    feed(list); wait(2)
    expect(#rows("held")).toBe(1)
    expect(has(rows("held")[1], '"b":[["Heavy Carapace",1,"common"],["Thirst for Power",1,"uncommon"]]')).toBeTrue()
    feed(list); wait(2)
    expect(#rows("held")).toBe(1)
  end)
end)

describe("wade log: the fight", function()
  it("a hit that no denizen owns is filed under its line", function()
    world()
    ataxia.denizensHere = { ["1"] = "a rat", ["2"] = "a cat" }
    feed(status(5)); feed("GO!")
    feed("Lava from 12 vents burns you."); feed("Health lost: 40 (fire)."); feed("Lava from 9 vents burns you."); feed("Health lost: 50 (fire).")
    left()
    expect(has(rows("rip")[1], '["~Lava from # vents burns you.","fire",2,90,50]')).toBeTrue()
  end)

  it("the sources of damage are in order, the largest first, whatever their names are", function()
    -- Live, 2026-12-03 12:18, at a boon screen: "stopped for this session after a fault in onScreen: [...]:224: attempt to index local 'b' (a nil value)".
    -- With equal sums the name decides. The order function let the name decide also when the sums differ, and table.sort ran past the end.
    world()
    ataxiaWades.MAX_SOURCE = 99
    feed(status(5))
    for round = 1, 40 do
      feed("GO!")
      for i = 1, 12 + round do
        local n = (i * 7 + round * 5) % 23
        feed(("%s burns you."):format(string.char(65 + (i * 11 + round) % 26) .. string.char(97 + i % 26) .. "x")); feed("Health lost: " .. (10 + n) .. " (fire).")
      end
      feed(screen("A boon", "B boon"))
    end
    expect(echoed("stopped for this session")).toBeFalse()
    expect(#rows("rip")).toBe(40)
    for _, row in ipairs(rows("rip")) do
      local last, name
      for who, sum in row:match('"hit":(%b[])'):gmatch('%["([^"]*)","fire",%d+,(%d+),%d+%]') do
        sum = tonumber(sum)
        if last and (sum > last or (sum == last and who < name)) then error(who .. " " .. sum .. " comes after " .. name .. " " .. last, 0) end
        last, name = sum, who
      end
      expect(last ~= nil).toBeTrue()
    end
  end)

  it("a choice that repeats counts once, a refusal is counted apart", function()
    world()
    feed(status(5)); feed("GO!")
    for _ = 1, 4 do ataxiaWades.onTactic("hold", "tumble", "<red>prone<reset>"); wait(1) end
    ataxiaWades.onTactic("shield", nil, "health 30%")
    feed(SLAIN)
    left()
    expect(has(rows("rip")[1], '"refused":{"tumble":1}')).toBeTrue()
    expect(has(rows("rip")[1], '"tac":{"shield":1}')).toBeTrue()
    expect(has(rows("death")[1], '"tac":[[-4,"hold|tumble","prone",-1],[0,"shield|","health 30%",0]]')).toBeTrue() -- first and last time
  end)

  it("parries, hits with limb damage and broken limbs are counted for each limb", function()
    world()
    local parried
    ataxia.parrying = { limb = "right leg" }
    ataxia_parrySuccess = function(l) parried = l end
    feed(status(5)); feed("GO!")
    -- kb/raw/live/mnemosyne-tumble-loop_2026-11-09.txt:552, and the wade of 2026-12-03
    feed("You parry the assault to your head with a deft manoeuvre.")
    feed("Your left leg breaks with a loud crack.")
    feed("Your right leg breaks with a loud crack.")
    for _, h in ipairs(handlers) do if h.ev == "self limb damaged" then h.fn(h.ev, "torso", 30, 30) end end
    feed(screen("A boon", "B boon")); feed("Your left leg breaks with a loud crack.") -- between two ripples: not counted
    expect(has(rows("rip")[1], '"limb":{"aim":{"torso":1},"broke":{"left leg":1,"right leg":1},"parry":{"head":1},"through":{"right leg":1}}')).toBeTrue()
    expect(parried).toBe("head")
    ataxia_parrySuccess = nil
  end)

  local function affs(what, v) gmcp.Char.Afflictions = { [what] = v }; raiseEvent("gmcp.Char.Afflictions." .. what) end

  it("afflictions: landed, stopped by an immunity, how long, and the venoms with no name", function()
    world()
    local keepBold = setBold
    gotUnknownAff, setBold = function() end, function() end
    feed(status(5))
    affs("Add", { name = "clumsiness" })                       -- before GO!: a boon's own, it did not come in the ripple
    feed("GO!"); wait(10)
    affs("Add", { name = "confusion" }); wait(5)
    affs("Remove", { "confusion" }); affs("Add", { name = "confusion" }); wait(5)
    affs("Add", { name = "burning (1)" }); wait(2)
    affs("Remove", { "burning (1)" }); affs("Add", { name = "burning (2)" }); wait(2)   -- a higher stack is not a new burn
    affs("Remove", { "burning (2)" }); wait(1); affs("Add", { name = "burning (1)" })
    affs("Add", { name = "blindness" })                        -- our defence
    -- kb/raw/live/vampire_death_2026-12-03.txt:52-58
    feed("Your immunity shields you from clumsiness."); feed("You are confused as to the effects of the venom.")
    feed("Your immunity shields you from haemophilia."); feed("Your immunity shields you from that which would bring you harm.")
    affs("List", { { name = "clumsiness" }, { name = "burning (1)" }, { name = "Nausea" }, { name = "deafness" } })   -- a DIAGNOSE: the venom was nausea
    wait(5)
    feed(screen("A boon", "B boon"))
    feed("Your immunity shields you from haemophilia."); feed("You are confused as to the effects of the venom."); affs("Add", { name = "asthma" })
    expect(rows("rip")[1]:match('"aff":(%b{})')).toBe('{"burning":[2,0,9],"clumsiness":[0,1,30],"confusion":[2,0,15],"haemophilia":[0,1,0],'
      .. '"nausea":[1,0,5],"not named":[0,1,0]}')
    expect(has(rows("rip")[1], '"hid":1')).toBeTrue()
    feed(status(6)); feed("GO!"); wait(3); leftLine(); affs("List", {}); wait(121)   -- the next ripple: what we still have, and nothing that came
    expect(rows("rip")[2]:match('"aff":(%b{})')).toBe('{"asthma":[0,0,3],"burning":[0,0,3],"clumsiness":[0,0,3],"nausea":[0,0,3]}')
    expect(has(rows("rip")[2], '"hid":0')).toBeTrue()
    gotUnknownAff, setBold = nil, keepBold
  end)

  it("a death saves the window's text from GO! on, without the talk of other players", function()
    world()
    feed("an old line"); feed(status(41)); feed("GO!"); feed("Two nascent vampires are here.")
    -- the wade of 2026-12-03 (the channel line shortened; the second one wraps)
    feed('(Holocaust Inc): Ysindrolir says, "Lol."')
    feed('(Holocaust Inc): Sprucebruce says, "Was this the long line that the server\nhad to wrap?"')
    feed('Sprucebruce tells you, "Secret."'); feed('You tell Sprucebruce, "Secret too."')
    feed("(MNEM): [explore] [swarm] DYING FAST -- 76%.")
    feed("A scribe says, \"Fear the tide.\"") -- a denizen's own line can be a warning: it stays
    feed("Health lost: 4225 (psychic).")
    feed(SLAIN); wait(2); feed("You have lost 1750 experience."); wait(2)
    local log, path
    for p, t in pairs(files) do if type(p) == "string" and p:find("/wades/deaths/.*%.txt$") then path, log = p, t end end
    expect(has(rows("death")[1], '"log":"' .. path:match("deaths/.*$") .. '"')).toBeTrue()
    expect(log:sub(1, 12)).toBe("# ripple 41,")
    local lines = {}
    for l in log:gmatch("[^\n]+") do lines[#lines + 1] = l:gsub("^10:21:%d%d%.500 ", "") end
    expect(table.concat(lines, "|", 2)).toBe("GO!|Two nascent vampires are here.|(MNEM): [explore] [swarm] DYING FAST -- 76%.|"
      .. 'A scribe says, "Fear the tide."|Health lost: 4225 (psychic).|' .. SLAIN .. "|You have lost 1750 experience.")
    expect(log:find("10:21:%d%d%.500 GO!")).toBe(#log:match("^[^\n]*\n") + 1)
  end)

  it("the last 30 s only", function()
    world()
    feed(status(5)); feed("GO!")
    feed("Health lost: 11 (fire)."); wait(31); feed("Health lost: 22 (fire)."); feed(SLAIN)
    expect(has(rows("death")[1], "[0,22,")).toBeTrue()
    expect(has(rows("death")[1], ",11,")).toBeFalse()
    feed("Health lost: 33 (fire)."); wait(31); feed(SLAIN) -- the next life: not the hits of the last one, nor an old hit
    expect(has(rows("death")[2], '"hits"')).toBeFalse()
    feed("Health lost: 44 (fire)."); feed(SLAIN); feed("Health lost: 55 (fire)."); feed(SLAIN)
    expect(has(rows("death")[4], '"hits":[[0,55,')).toBeTrue()
  end)
end)

-- Game lines: kb/raw/live/mnemosyne-tashla-prey_2026-11-10.txt:296-340 (DEATH, SLAIN above), as in the tests before.
describe("wade log: our defences and mana at a death, and a death outside the tower", function()
  local function deathFiles()
    local found = {}
    for p, t in pairs(files) do if type(p) == "string" and p:find("/wades/deaths/") then found[p] = t end end
    return found
  end

  it("a death in the tower keeps our defences (sorted, only those up) and our mana", function()
    world()
    ataxia.defences = { shield = true, frostshield = true, speed = false }
    gmcp.Char.Vitals.mp = "3100"
    feed(status(5)); feed("GO!"); feed("Health lost: 2495 (physical blunt)."); feed(SLAIN)
    local d = rows("death")[1]
    expect(has(d, '"defs":["frostshield","shield"]')).toBeTrue()
    expect(has(d, '"mp":3100')).toBeTrue()
  end)

  it("no defences up and no mana reading: the keys are left out", function()
    world()
    gmcp.Char.Vitals.mp = nil
    feed(status(5)); feed("GO!"); feed("Health lost: 2495 (physical blunt)."); feed(SLAIN)
    expect(has(rows("death")[1], '"defs"')).toBeFalse()
    expect(has(rows("death")[1], '"mp"')).toBeFalse()
  end)

  it("a death outside the tower writes a log with a #json row, and no journal row", function()
    world()
    ataxiaBasher.inMnemosyne = false
    ataxia.defences = { shield = true, rebounding = true }
    ataxia.afflictions = { paralysis = true, unknown = true }
    ataxia.denizensHere = { 11, "a tash'la warrior", "a tash'la warrior" }
    gmcp.Char.Vitals.hp, gmcp.Char.Vitals.mp = "0", "2500"
    gmcp.Room.Info.area = "the Tundra"
    feed("Crying with outrage, a tash'la interceptor whips his crystalline hair at you.")
    feed('(Holocaust Inc): Ysindrolir says, "Lol."')
    feed(SLAIN)
    expect(next(deathFiles())).toBe(nil) -- not before the game has printed its own lines about it
    wait(4)
    local path, log
    for p, t in pairs(deathFiles()) do path, log = p, t end
    expect(path ~= nil and path:find("/wades/deaths/out_%d%d%d%d%-%d%d%-%d%d_%d%d%d%d%d%d%.txt$") ~= nil).toBeTrue()
    local rowsOut = {}
    for l in log:gmatch("[^\n]+") do rowsOut[#rowsOut + 1] = l end
    expect(rowsOut[1]).toBe("# outside the tower, slain by a tash'la interceptor, Magi, v9.9.9")
    expect(rowsOut[2]:sub(1, 6)).toBe("#json ")
    expect(has(rowsOut[2], '"killer":"a tash\'la interceptor"') and has(rowsOut[2], '"room":"a dune"')).toBeTrue()
    expect(has(rowsOut[2], '"area":"the Tundra"') and has(rowsOut[2], '"defs":["rebounding","shield"]')).toBeTrue()
    expect(has(rowsOut[2], '"aff":["paralysis"]') and has(rowsOut[2], '"mp":2500') and has(rowsOut[2], '"class":"Magi"')).toBeTrue()
    expect(has(rowsOut[2], '"den":{"a tash\'la warrior":2}') and has(rowsOut[2], '"version":"9.9.9"')).toBeTrue()
    expect(has(log, "whips his crystalline hair")).toBeTrue()   -- the window text follows
    expect(has(log, "Ysindrolir")).toBeFalse()                                            -- the talk of others is left out
    expect(#rows("death")).toBe(0)
    expect(text()).toBe("")
  end)

  it("a death outside the tower takes the last R.OUT_LINES lines, with no cut at a GO! row", function()
    world()
    ataxiaBasher.inMnemosyne = false
    local keep = ataxiaWades.OUT_LINES
    ataxiaWades.OUT_LINES = 5
    for i = 1, 3 do feed("filler " .. i) end; feed("GO!"); feed("filler 4"); feed("filler 5")
    feed(SLAIN); wait(4)
    ataxiaWades.OUT_LINES = keep
    local log
    for _, t in pairs(deathFiles()) do log = t end
    local body = {}
    for l in log:gmatch("[^\n]+") do body[#body + 1] = (l:gsub("^10:21:%d%d%.500 ", "")) end
    expect(table.concat(body, "|", 3)).toBe("filler 3|GO!|filler 4|filler 5|" .. SLAIN)
  end)

  it("a death in the tower still cuts at the LAST GO! row, through the shared line loop", function()
    world()
    feed("before"); feed(status(7)); feed("GO!"); feed("first wave"); feed("GO!"); feed("second wave")
    feed(SLAIN); wait(4)
    local log
    for _, t in pairs(deathFiles()) do log = t end
    local body = {}
    for l in log:gmatch("[^\n]+") do body[#body + 1] = (l:gsub("^10:21:%d%d%.500 ", "")) end
    expect(table.concat(body, "|", 2)).toBe("GO!|second wave|" .. SLAIN)
    expect(log:find("first wave", 1, true)).toBe(nil)
    expect(log:find("# outside", 1, true)).toBe(nil)
  end)

  it("a cured stack (the count 0 that 004 leaves) is not on the death record, in the tower or outside", function()
    world()
    ataxia.afflictions = { horror = 0, paralysis = true }
    feed(status(5)); feed("GO!"); feed("Health lost: 2495 (physical blunt)."); feed(SLAIN)
    expect(has(rows("death")[1], '"aff":["paralysis"]')).toBeTrue()
    world()
    ataxiaBasher.inMnemosyne = false
    ataxia.afflictions = { horror = 0, paralysis = true }
    feed(SLAIN); wait(4)
    local log
    for _, t in pairs(deathFiles()) do log = t end
    expect(has(log, '"aff":["paralysis"]')).toBeTrue()
  end)

  it("a death in the tower writes no out_ log", function()
    world()
    local opened = {}
    local real = io.open
    io.open = function(p, m) opened[#opened + 1] = p; return real(p, m) end
    local okRun, e = pcall(function() feed(status(5)); feed("GO!"); feed("Health lost: 2495 (physical blunt)."); feed(SLAIN); wait(4) end)
    io.open = real
    assert(okRun, e)
    local tower, out = 0, 0
    for _, p in ipairs(opened) do
      if p:find("/deaths/out_", 1, true) then out = out + 1 elseif p:find("/wades/deaths/", 1, true) then tower = tower + 1 end
    end
    expect(tower).toBe(1)
    expect(out).toBe(0)
  end)

  it("the client keeps the newest R.OUT_KEEP (50) out_ logs and never removes a tower log", function()
    world()
    ataxiaBasher.inMnemosyne = false
    local names = {}
    for i = 1, 52 do names[#names + 1] = ("out_2026-11-%02d_100000.txt"):format(i) end   -- sorted = oldest first
    names[#names + 1] = "2026-11-01_100000.txt"; names[#names + 1] = "2026-11-02_100000.txt"
    local removed = {}
    local realLfs, realRemove = lfs, os.remove
    lfs = { dir = function() local i = 0; return function() i = i + 1; return names[i] end end }
    os.remove = function(p) removed[#removed + 1] = p; return true end
    local okRun, e = pcall(function() feed(SLAIN); wait(4) end)
    lfs, os.remove = realLfs, realRemove
    assert(okRun, e)
    expect(#removed).toBe(2)
    expect(removed[1]).toBe("/home/levi/wades/deaths/out_2026-11-01_100000.txt")
    expect(removed[2]).toBe("/home/levi/wades/deaths/out_2026-11-02_100000.txt")
  end)

  it("a log that cannot be written is said, not dropped", function()
    world()
    ataxiaBasher.inMnemosyne = false
    local real = io.open
    io.open = function(p, m) if p:find("/deaths/out_", 1, true) then return nil, "disk full" end return real(p, m) end
    local okRun, e = pcall(function() feed(SLAIN); wait(4) end)
    io.open = real
    assert(okRun, e)
    expect(echoed("was not written: disk full")).toBeTrue()
  end)
end)

describe("wade log: the hooks in the swarm ladder, the stat box and the advisor", function()
  it("a choice of the swarm ladder is counted, also with the decision log off", function()
    local M = world()
    dofile(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
    feed(status(5)); feed("GO!")
    M.swarm._why("hold", "<red>prone<reset>", "tumble")
    M.swarm._why("kite", "3 denizens")
    left()
    expect(has(rows("rip")[1], '"refused":{"tumble":1}') and has(rows("rip")[1], '"tac":{"kite":1}')).toBeTrue()
  end)

  it("one STAT box is one row", function()
    local M = world()
    dofile(SCR .. "mnemosyne/011_Bonuses.lua")
    feed(status(5))
    -- mnemosyne/011_Bonuses.lua, the box in the comment of M.onStatLine
    M.onStatLine("| Health  : 13215/13231 Willpower: 32495/32495 Strength : 16 Intelligence: 15 |")
    M.onStatLine("| Mana    : 7714/7714   Endurance: 40305/40355 Dexterity: 14 Constitution: 19 |")
    wait(1)
    expect(#rows("stat")).toBe(1)
    for _, part in ipairs({ '"n":5', '"str":16', '"dex":14', '"con":19', '"int":15' }) do
      if not has(rows("stat")[1], part) then error(part .. " is not in " .. rows("stat")[1], 0) end
    end
  end)

  it("the offer summary says what our wades say, and the score does not change", function()
    local M = world()
    dofile(SCR .. "mnemosyne/011_Bonuses.lua")
    dofile(SCR .. "mnemosyne/014_Boon_Advisor.lua")
    local out, keep = {}, cecho
    cecho = function(t) out[#out + 1] = tostring(t) end
    local list = { { name = "Songstep", description = "Your dances are free." }, { name = "Iron Throat", description = "Gain 25% resistance to asphyxiation damage." } }
    local okA, e1 = pcall(M.offerSummary, list)
    local plain = table.concat(out)
    files["/home/levi/wades/insights.json"], json, out = "{}", { boons = { Songstep = "wade ends: 20% fewer while held (12 wades)" } }, {}
    clock = clock + 1000
    local okB, e2 = pcall(M.offerSummary, list)
    local full = table.concat(out)
    cecho = keep
    if not (okA and okB) then error(tostring(e1) .. " / " .. tostring(e2), 0) end
    local row = "\n      <cadet_blue>wade ends: 20% fewer while held (12 wades)<reset>"
    expect(has(full, row)).toBeTrue()
    expect((full:gsub(row:gsub("%p", "%%%0"), ""))).toBe(plain)
  end)
end)

describe("boon advisor: an immunity counts as often as its affliction comes", function()
  local function score(insights)
    local M = world()
    dofile(SCR .. "mnemosyne/011_Bonuses.lua")
    dofile(SCR .. "mnemosyne/014_Boon_Advisor.lua")
    if insights then files["/home/levi/wades/insights.json"], json = "{}", insights end
    local out, keep, by = {}, cecho, {}
    cecho = function(t) out[#out + 1] = tostring(t) end
    local text = { Hyperfixate = "You are immune to the confusion affliction.", Plasmatic = "You are immune to the haemophilia affliction.",
      Alacritous = "You are immune to the aeon affliction.", Lithe = "You are immune to the paralysis affliction.",
      ["Mind Palace"] = "While protected by a curseward, you are immune to mental afflictions.",
      Plaguewalker = "Your mhun heritage renders you immune to the effects of nausea." }
    M.boonInfo = function(name) return text[name] and { description = text[name] } end
    local list = {}
    for name in pairs(text) do list[#list + 1] = { name = name } end
    local okA, r = pcall(M.offerSummary, list)
    cecho = keep
    if not okA then error(r, 0) end
    for _, b in ipairs(r) do for _, p in ipairs(b.parts) do if p.why:find("^immune to") then by[b.name] = p.pts end end end
    return by, table.concat(out)
  end
  local function tower(n)
    -- wade_report.insights: [the long text, the rate that scores, the share of ripples that the screen shows]. Paralysis came in 60%
    -- of the ripples and scores by its rate past ripple 30 (75%); haemophilia is a row of a file older than the share.
    return { affn = n, affw = 3, affs = { confusion = { "came in 2 of 40 recorded ripples (5%), 9 times", 0.05, 0.05 }, haemophilia = { "came in 8 of 40", 0.2 },
                                aeon = { "never came in 40 recorded ripples", 0, 0 }, paralysis = { "came in 24 of 40 recorded ripples (60%)", 0.75, 0.6 } } }
  end

  it("rare counts less, common counts more, and the reason is on the screen", function()
    local by, out = score(tower(40))
    expect(by.Hyperfixate).toBe(5)     -- 20 x 0.25
    expect(by.Alacritous).toBe(5)
    expect(by.Plasmatic).toBe(20)
    expect(by.Lithe).toBe(30)          -- 20 x 1.5, and no more
    expect(by["Mind Palace"]).toBe(20)  -- "mental" is no affliction that the analysis can count
    expect(by.Plaguewalker).toBe(20)
    -- One short line a fact (the maintainer, 2026-12-04): the name, the share of ripples (never the rate), the ripples.
    expect(has(out, "\n      <cadet_blue>confusion: 5% of ripples (40)<reset>")).toBeTrue()
    expect(has(out, "\n      <cadet_blue>paralysis: 60% of ripples (40)<reset>")).toBeTrue()
    expect(has(out, "\n      <cadet_blue>aeon: 0% of ripples (40)<reset>")).toBeTrue()
    expect(has(out, "\n      <cadet_blue>haemophilia: came in 8 of 40<reset>")).toBeTrue()   -- no share in an older row: its text
    expect(has(out, "mental:")).toBeFalse()
    expect(has(out, "your wades")).toBeFalse()
  end)

  it("with few ripples the count is shown and the score waits; with none nothing changes", function()
    local by, out = score(tower(29))
    expect(by.Hyperfixate).toBe(20)
    expect(has(out, "confusion: 5% of ripples (29)")).toBeTrue()
    local two = tower(40)
    two.affw = 2                                             -- the ripples of two wades
    by, out = score(two)
    expect(by.Hyperfixate).toBe(20)
    expect(has(out, "confusion: 5% of ripples (40)")).toBeTrue()
    two.affw = nil                                           -- a file older than v4.7.600
    two.affs.confusion = { "came in 2 of 40 recorded ripples (5%), 9 times", 0.05 }   -- and older than the share: read from the text
    by, out = score(two)
    expect(by.Hyperfixate).toBe(20)
    expect(has(out, "confusion: 5% of ripples (40)")).toBeTrue()
    by, out = score(nil)
    expect(by.Hyperfixate).toBe(20)
    expect(has(out, "of ripples")).toBeFalse()
    by, out = score({ affn = "x", affs = "y" })
    expect(by.Hyperfixate).toBe(20)
    expect(has(out, "of ripples")).toBeFalse()
  end)
end)

describe("boon advisor: a resistance counts as much as its type hurts us", function()
  -- The parts of each offered boon, by boon name: { [why] = pts }, and what the screen printed.
  local function score(insights, ripple, setup)
    local M = world()
    dofile(SCR .. "mnemosyne/011_Bonuses.lua")
    dofile(SCR .. "mnemosyne/014_Boon_Advisor.lua")
    dofile(SCR .. "mnemosyne/017_Affix_Registry.lua")
    if insights then files["/home/levi/wades/insights.json"], json = "{}", insights end
    M.run.ripple = ripple
    if setup then setup(M) end
    local out, keep, by = {}, cecho, {}
    cecho = function(t) out[#out + 1] = tostring(t) end
    -- The real texts (mnemosyne/010_Boon_Seed.lua).
    local text = { ["Corrupted Flesh"] = "Your fire resistance is increased by 66% but you suffer permanent itching.",
      ["Battle-Scarred"] = "The memory of the War Veil grants 10% physical resistance.",
      -- not a seed boon: a resistance to all damage, the form that 014 reads ("N% resistance to all")
      ["All Guard"] = "You gain 10% resistance to all damage.",
      ["Shin Enhanced"] = "While in the Shin trance you gain an additional 10% resistance to fire, cold, electric, and magic damage.",
      ["Rose of Pain"] = "Your intelligence is increased by 3, and your equilibrium recovers 15% faster, but you suffer from permanent hallucinations, and your fire resistance is reduced by 20%.",
      Outlaw = "You are immune to the justice and guilt afflictions.", Demagogue = "You are immune to the disloyalty affliction.",
      -- the boon library (`mnem boonfill`, 2026-12-04): kb/raw/live/2026-12-04_boon-library_arcane-will.txt
      ["Arcane Will"] = arcaneWillText() }
    M.boonInfo = function(name) return text[name] and { description = text[name] } end
    local list = {}
    for name in pairs(text) do list[#list + 1] = { name = name } end
    local ok, r = pcall(M.offerSummary, list)
    cecho = keep
    if not ok then error(r, 0) end
    for _, b in ipairs(r) do
      by[b.name] = {}
      for _, p in ipairs(b.parts) do by[b.name][p.why] = p.pts end
    end
    return by, table.concat(out)
  end
  local function row(from, n, fire, w, physical)
    return { from = from, n = n, w = w, share = { Fire = fire, Physical = physical or 0.5, Magical = 0.01, Cold = 0.09 },
             text = { Fire = "was " .. math.floor(fire * 100 + 0.5) .. "% of the damage from ripple " .. from .. " on",
                      Physical = "was physical", Magical = "was 1%", Cold = "was 9%" } }
  end
  local function tower(n, deep, w) return { dmg = { row(1, n, 0.16, w or 3), row(21, deep or 23, 0.04, w or 3) } } end

  it("each type by its share, inside the bounds, with the reason on the screen", function()
    local by, out = score(tower(46), 5)
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 16% of our damage, our no. 2 type"]).toBe(95) -- 66 x 0.16 / (1/3) x 3: top 4, 10% or more
    expect(by["Battle-Scarred"]["+10% Physical resistance, 50% of our damage, our no. 1 type"]).toBe(45) -- x1.5 x3
    expect(by["Shin Enhanced"]["+10% Fire resistance, 16% of our damage, our no. 2 type"]).toBe(14)
    expect(by["Shin Enhanced"]["+10% Cold resistance, 9% of our damage"]).toBe(3)       -- x0.27; no. 3, but under 10%: no x3
    expect(by["Shin Enhanced"]["+10% Magical resistance, 1% of our damage"]).toBe(3)    -- x0.25, the least
    expect(by["Shin Enhanced"]["+10% Electric resistance"]).toBe(10)                    -- a type with no row keeps the weight
    expect(by["Rose of Pain"]["-20% Fire weakness, 16% of our damage, our no. 2 type"]).toBe(-43) -- -20 x 1.5 x 0.48 x 3
    expect(has(out, "\n      <cadet_blue>fire: 16% of damage taken (46 ripples)<reset>")).toBeTrue()   -- short: the long text is not shown
    expect(has(out, "was 16%")).toBeFalse()
    -- The rank (the maintainer, 2026-12-07: "top 3 or 4"): by share in the same row; a tie goes to the first name.
    expect(ataxiaWades.dmgRank("Physical", 5, 30, 3)).toBe(1)
    expect(ataxiaWades.dmgRank("Fire", 5, 30, 3)).toBe(2)
    expect(ataxiaWades.dmgRank("Magical", 5, 30, 3)).toBe(4)
    expect(ataxiaWades.dmgRank("Psychic", 5, 30, 3)).toBeNil()                          -- no row names it
    score({ dmg = { row(1, 46, 0.5, 3, 0.5) } }, 5)
    expect(ataxiaWades.dmgRank("Fire", 5, 30, 3)).toBe(1)
    expect(ataxiaWades.dmgRank("Physical", 5, 30, 3)).toBe(1)                          -- equal shares share a rank
    by = score({ dmg = { row(1, 46, 0.16, 3, 0.9) } }, 5)
    expect(by["Battle-Scarred"]["+10% Physical resistance, 90% of our damage, our no. 1 type"]).toBe(60) -- 2.7, 2.0 is the most; x3
  end)

  -- Review 2026-12-07 of the x3 for our top types.
  local function total(parts) local n = 0 for _, v in pairs(parts or {}) do n = n + v end return n end
  it("the x3 for our top types: only the top 4, never buys a cost, and a resistance to all takes it too", function()
    -- five types at 10% or more: the 5th gets no x3
    local five = { from = 1, n = 46, w = 3, share = { Physical = 0.3, Fire = 0.2, Cold = 0.15, Poison = 0.12, Magical = 0.11 },
                   text = { Physical = "p", Fire = "f", Cold = "c", Poison = "po", Magical = "m" } }
    local by = score({ dmg = { five } }, 5)
    expect(ataxiaWades.dmgRank("Magical", 5, 30, 3)).toBe(5)
    expect(by["Shin Enhanced"]["+10% Magical resistance, 11% of our damage"]).toBe(3)    -- no. 5: 10 x 0.33, no x3
    expect(by["Shin Enhanced"]["+10% Cold resistance, 15% of our damage, our no. 3 type"]).toBe(14)
    -- a cost we are not immune to: the x3 is taken back, so Corrupted Flesh stays below zero (the rule of v4.7.600)
    by = score(tower(46), 5)
    expect(by["Corrupted Flesh"]["no x3 for our top types: a cost you are not immune to"]).toBe(-63)
    expect(total(by["Corrupted Flesh"]) < 0).toBeTrue()
    -- a resistance to all covers our top types: it outscores the same percent of one of them
    by = score({ dmg = { row(1, 46, 0.16, 3, 0.4) } }, 5)
    expect(by["All Guard"]["+10% resistance to all damage, our top types too"]).toBe(90)
    expect(total(by["All Guard"]) > total(by["Battle-Scarred"])).toBeTrue()
  end)

  -- Live 2026-12-04, ripple 44: Arcane Will scored 48 with its physical loss charged as a flat 10, and
  -- the screen named only the magical side. The loss is a weakness, by our share, charged once.
  it("a resistance a boon takes away is a weakness by its share, shown and charged once (Arcane Will)", function()
    local by, out = score({ dmg = { row(1, 46, 0.16, 3, 0.43) } }, 44)
    expect(by["Arcane Will"]["-10% Physical weakness, 43% of our damage, our no. 1 type"]).toBe(-58) -- -10 x 1.5 x 1.29 x 3
    expect(by["Arcane Will"]["costs 10% physical resistance"]).toBeNil()              -- not a second charge
    expect(by["Arcane Will"]["+25% Magical resistance, 1% of our damage"]).toBe(6)      -- 25 x 0.25, the least
    expect(has(out, "\n      <cadet_blue>physical: 43% of damage taken (46 ripples)<reset>")).toBeTrue()
  end)

  it("deep in the wade the deeper row counts, once it has enough ripples; before it, never", function()
    local by, out = score(tower(46, 40), 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 4% of our damage"]).toBe(17)     -- 0.04 x 3 < 0.25
    expect(has(out, "fire: 4% of damage taken (40 ripples from ripple 21)")).toBeTrue()
    by = score(tower(46, 40), 5)
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 16% of our damage, our no. 2 type"]).toBe(95) -- a boon taken at 5 pays from 5 on
    by = score({ dmg = { row(1, 46, 0.16, 3), row(21, 40, 0.04, 2) } }, 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 16% of our damage, our no. 2 type"]).toBe(95) -- the deep row has two wades: the next one counts
    by, out = score(tower(46, 23), 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 16% of our damage, our no. 2 type"]).toBe(95)
    expect(has(out, "fire: 16% of damage taken (46 ripples)")).toBeTrue()
    expect(ataxiaWades.dmgShare("Fire", 0, 30, 3)).toBe("was 16% of the damage from ripple 1 on")   -- the long text stays in the data
    expect(select(5, ataxiaWades.dmgShare("Fire", 25, 30, 3))).toBe(1)
  end)

  it("with few ripples or few wades the share is shown and the score waits; with none or a broken file nothing changes", function()
    local by, out = score(tower(29, 5), 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance"]).toBe(66)
    expect(has(out, "fire: 4% of damage taken (5 ripples from ripple 21)")).toBeTrue()
    by, out = score(tower(46, 40, 2), 25)                  -- the ripples of two wades: two towers, not a sample
    expect(by["Corrupted Flesh"]["+66% Fire resistance"]).toBe(66)
    expect(has(out, "fire: 4% of damage taken (40 ripples from ripple 21)")).toBeTrue()
    by = score({ dmg = { { from = 1, n = 46, share = { Fire = 0.16 }, text = { Fire = "x" } } } }, 25)   -- a file older than v4.7.600
    expect(by["Corrupted Flesh"]["+66% Fire resistance"]).toBe(66)
    by, out = score(nil, 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance"]).toBe(66)
    expect(has(out, "of damage taken")).toBeFalse()
    for _, bad in ipairs({ { dmg = "x" }, { dmg = { { from = "a" }, 7 } }, { dmg = { { from = 1, n = 50, w = 5, share = 3, text = { Fire = "x" } } } } }) do
      by = score(bad, 25)
      expect(by["Corrupted Flesh"]["+66% Fire resistance"]).toBe(66)
    end
    by = score({ dmg = { { from = 1, n = 50, w = 5, share = { Fire = "x" }, text = { Fire = {} } } } }, 25)   -- a share that is no number is 0
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 0% of our damage"]).toBe(17)
  end)

  it("an immunity that ends a boon's permanent affliction counts in full; an affix's ends with its ripple", function()
    local by = score(nil, 25, function(M)
      M.history.run, M.history.claims = 7, { { run = 7, name = "Corrupted Mind",
        description = "Your psychic resistance is increased by 66% but you suffer permanent guilt." } }
      M.onAffixesSeen({ { name = "Outcast", description = "You suffer from permanent disloyalty." } })   -- kb/raw/live/2026-11-23_mnemosyne-affix-library.txt
    end)
    expect(by.Outlaw["ends the permanent guilt of Corrupted Mind"]).toBe(35)
    expect(by.Outlaw["immune to justice"]).toBe(20)
    expect(by.Demagogue["immune to disloyalty"]).toBe(20)
    expect(by.Demagogue["ends the permanent disloyalty of Outcast"]).toBe(nil)
    by = score(nil, 25)
    expect(by.Outlaw["immune to justice, guilt"]).toBe(40)
  end)
end)

describe("boon advisor: legendary and immunity boons weigh more (the maintainer, 2026-12-08)", function()
  local function rank(rows, insights, mod)
    local M = world()
    dofile(SCR .. "mnemosyne/011_Bonuses.lua")
    dofile(SCR .. "mnemosyne/014_Boon_Advisor.lua")
    files["/home/levi/wades/insights.json"], json = "{}", insights
    M.boonInfo = function(name) return rows[name] end
    M.boonClass = function() return "serpent" end   -- Blood Pact is a penalty for a magi (014 BOON_CLASS_SYNERGY)
    M.offenceClass = function() return "serpent" end
    local out, keep, by = {}, cecho, {}
    cecho = function(t) out[#out + 1] = tostring(t) end
    local names = {}
    for name in pairs(rows) do names[#names + 1] = name end
    local ctx = M._advisorContext()
    if mod then mod(ctx) end
    local ok, r = pcall(M.rankOffer, names, ctx)
    cecho = keep
    if not ok then error(r, 0) end
    for _, o in ipairs(r) do
      by[o.name] = o.score
    end
    return by, M
  end
  -- the screen of the live wade: impatience came in 8% of 186 recorded ripples, over 3 wades
  local tower = { affn = 186, affw = 3, affs = { impatience = { "came in 15 of 186 recorded ripples (8%)", 0.08, 0.08 } } }
  local rows = {
    Unhurried = { description = "You are immune to the impatience affliction.", rarity = "legendary", category = "Utility" },
    ["Blood Pact"] = { description = "You deal 25% more damage but all mana costs now cost health.", rarity = "uncommon", category = "Offence" },
  }

  it("Unhurried (legendary, immune to impatience at 8%) outscores Blood Pact (uncommon, +25% damage)", function()
    local by = rank(rows, tower)
    expect(by.Unhurried).toBe(60)         -- utility 12 + legendary 40 + immunity 20 x 0.4 (8% / 20%)
    expect(by["Blood Pact"]).toBe(40)     -- offence 15 + uncommon 5 + 25% x 0.8
    expect(by.Unhurried > by["Blood Pact"]).toBeTrue()
  end)

  it("an immunity is W.immunityNew times how often its affliction comes", function()
    local by, M = rank({ Calm = { description = "You are immune to the impatience affliction.", rarity = "common", category = "Utility" } }, tower)
    expect(M.BOON_WEIGHTS.immunityNew).toBe(20)
    expect(M.BOON_WEIGHTS.focusCure).toBe(8)
    expect(by.Calm).toBe(12 + 20 * 0.4)   -- utility + immunityNew x rate
  end)

  -- v4.7.638 review: the cost cut kept half of the legendary 40, so Trainwreck scored +12 (above Restoration's 8).
  it("a legendary with a cost we are not immune to keeps no rarity: Trainwreck scores below Restoration", function()
    local by = rank({ Restoration = {}, Trainwreck = { description = "You gain 2% bonus damage for each point of strength, "
      .. "intelligence and dexterity you have, but you suffer from permanent stuttering.", rarity = "legendary", category = "Offence" } }, tower)
    expect(by.Trainwreck).toBe(-28)  -- stats unknown: no flat damage credit; 15 - round(15/2) - 35
    expect(by.Restoration).toBe(8)
  end)

  it("Maklak's Promise with no Bracers of Frost keeps no rarity", function()
    local S = ataxia.mnemosyne.swarm
    local savedS, savedG = S and S._bracers, ataxia_bracers
    if S then S._bracers = function() return nil end end
    ataxia_bracers = function() return nil end
    local ok, by = pcall(rank, { ["Maklak's Promise"] = { description = "Non-boss denizens can now be impeded by icewalls.",
      rarity = "rare", category = "Utility" } }, tower)
    if S then S._bracers = savedS end
    ataxia_bracers = savedG
    expect(ok).toBeTrue()
    expect(by["Maklak's Promise"]).toBe(12)   -- utility 12 + rare 12, rarity taken back: no bracers, no wall
  end)

  it("Restoration at 30% health outranks a plain legendary Defence boon and Unhurried", function()
    local by = rank({ Restoration = {}, ["Plain Legend"] = { description = "d", rarity = "legendary", category = "Defence" },
                      Unhurried = rows.Unhurried }, tower, function(ctx) ctx.hp = 30 end)
    expect(by.Restoration).toBe(78)        -- 8 + restorationLowHealth 70
    expect(by["Plain Legend"]).toBe(70)    -- defence 30 + legendary 40
    expect(by.Unhurried).toBe(60)
  end)

  it("a boon that gives us nothing keeps no rarity points", function()
    local by = rank({ Unhurried = rows.Unhurried }, tower, function(ctx) ctx.immune.impatience = true end)
    expect(by.Unhurried).toBe(12 + 40 - 20 - 40)   -- utility, legendary, nothing new, rarity taken back
    local fresh = rank({ Gravedigger = { description = "Your death cape can now stack up to 200% of your health.", rarity = "legendary", category = "Defence" } }, tower)
    local beside = rank({ Gravedigger = { description = "Your death cape can now stack up to 200% of your health.", rarity = "legendary", category = "Defence" } },
      tower, function(ctx) ctx.held["Death's Demise"] = true end)
    expect(beside.Gravedigger).toBe(30)            -- defence 30; the legendary 40 is taken back
    expect(fresh.Gravedigger - beside.Gravedigger).toBe(150 + 40)   -- topTier and the rarity
  end)
end)

describe("wade log: it never hurts the fight", function()
  it("a fault costs one ripple, not the session", function()
    world()
    feed(status(5)); feed("GO!"); feed("Health lost: 10 (fire).")
    local good = bashStats
    bashStats = setmetatable({}, { __index = function() error("boom") end })
    feed(screen("A boon", "B boon"))
    bashStats = good
    vitals(600)
    expect(echoed("it goes on after a fault in onScreen")).toBeTrue()
    expect(echoed("stopped")).toBeFalse()
    feed("GO!"); feed(status(6)); feed("Health lost: 20 (fire)."); wait(5)
    feed(screen("C boon", "D boon"))
    expect(#rows("rip")).toBe(1)
    expect(has(rows("rip")[1], '"n":6') and has(rows("rip")[1], '"din":20') and has(rows("rip")[1], '"sec":5')).toBeTrue()
    expect(has(rows("rip")[1], "partial")).toBeFalse()
    expect(#rows("offer")).toBe(2)
    expect(has(rows("offer")[1], '"at":5')).toBeTrue()
  end)

  it("after a stop and a reimport at a boon screen the old ripple number is gone", function()
    world()
    feed(status(7)); feed("GO!"); feed("Health lost: 10 (fire)."); wait(3)
    ataxiaTemp.wadeLog.dead = "onScreen: a fault"        -- and then five ripples that nobody recorded
    dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    vitals(600); feed(screen("A boon", "B boon")); vitals(700)
    for _, kind in ipairs({ "rip", "offer" }) do
      for _, row in ipairs(rows(kind)) do expect(has(row, '"n":')).toBeFalse() end
    end
    feed("GO!"); feed(status(13)); feed("Health lost: 20 (fire)."); wait(5); feed(screen("C boon", "D boon"))
    local last = rows("rip")[#rows("rip")]
    expect(has(last, '"n":13') and has(last, '"sec":5')).toBeTrue()
    expect(has(last, "partial")).toBeFalse()
    ataxiaTemp.wadeLog.dead = "onScreen: a fault"        -- again, and now the screen is up already: no new screen before GO!
    dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    vitals(600); wait(30)
    feed("GO!"); feed(status(16)); feed("Health lost: 20 (fire)."); wait(4); feed(screen("E boon", "F boon"))
    last = rows("rip")[#rows("rip")]
    expect(has(last, '"n":16') and has(last, '"sec":4')).toBeTrue()
    expect(has(last, "partial")).toBeFalse()
  end)

  it("a fault that stays turns it off once, and `wadelog on` starts it again", function()
    world()
    files.refuse = true
    feed(status(5)); feed("GO!"); feed("Health lost: 10 (fire)."); wait(5); feed(SLAIN); feed(THREADS); feed(MESSAGE)
    expect(echoed("stopped for this session")).toBeFalse() -- a file can be locked for a moment
    for _ = 1, 30 do feed(status(5)); wait(3) end
    local n = 0
    for _, e in ipairs(echoes) do if has(e, "stopped for this session after a fault") and has(e, "disk full") then n = n + 1 end end
    expect(n).toBe(1)
    files.refuse = nil
    feed(status(6)); wait(3)
    expect(text()).toBe("")
    ataxiaWades.command("on")
    feed(status(6)); wait(3)
    expect(#rows("death")).toBe(1) -- what could not be written comes first
    expect(has(rows("status")[#rows("status")], '"n":6')).toBeTrue()
  end)

  it("what could not be written is written with the next row", function()
    world()
    files.refuse = true
    feed(status(5)); wait(3)
    expect(text()).toBe("")
    files.refuse = nil
    feed(status(5)); wait(3)
    expect(#rows("open")).toBe(1)
    expect(#rows("status")).toBe(2)
  end)

  it("`wadelog off` is kept in the settings and writes nothing", function()
    world()
    ataxiaWades.command("off")
    expect(ataxia.settings.wadelog.on).toBe(false)
    feed(START); feed(status(5)); feed("GO!"); wait(3); feed(SLAIN)
    expect(text()).toBe("")
    expect(#sent).toBe(0)
  end)

  it("an update in the middle of a ripple: the older version did not count afflictions", function()
    world()
    feed(status(5)); feed("GO!"); feed("Health lost: 10 (fire).")
    ataxiaTemp.wadeLog.rip.aff, ataxiaTemp.wadeLog.rip.hid, ataxiaTemp.wadeLog.aff, ataxiaTemp.wadeLog.restack = nil, nil, nil, nil
    dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    feed("Your immunity shields you from clumsiness.")
    gmcp.Char.Afflictions = { Add = { name = "asthma" } }; raiseEvent("gmcp.Char.Afflictions.Add")
    ataxiaWades.onHidden()
    left()
    expect(echoed("stopped for this session")).toBeFalse()
    expect(has(rows("rip")[1], '"aff":{"asthma":[1,0,0],"clumsiness":[0,1,0]}')).toBeTrue()
    expect(has(rows("rip")[1], '"hid":1')).toBeTrue()
  end)

  it("a reload keeps the ripple and does not register twice", function()
    world()
    feed(status(5)); feed("GO!"); wait(3)
    dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    local live = 0
    for _, h in ipairs(handlers) do if h.ev == "gmcp.Char.Vitals" then live = live + 1 end end
    expect(live).toBe(1)
    vitals(600); left()
    expect(has(rows("rip")[1], '"minhp":10') and has(rows("rip")[1], '"n":5')).toBeTrue()
  end)

  it("a row is always ASCII JSON on one line", function()
    world()
    expect(ataxiaWades._enc({ a = 'x"\\\n\t\195\169', b = { 1, 2.5, 0.004 }, c = {}, d = true, e = 1 / 0, f = -3 }))
      .toBe('{"a":"x\\"\\\\  ??","b":[1,2.5,0],"c":{},"d":true,"e":null,"f":-3}')
  end)
end)

describe("wade log: the analysis comes back", function()
  local function with(data)
    local M = world()
    files["/home/levi/wades/insights.json"] = "{}"
    json = data
    return M
  end
  local DATA = { made = 77, head = "analysis of 9 wades", top = { "shield on wyrms" }, boons = { Songstep = "20% fewer wades end" },
    waves = { ["Grave-soil erupts."] = "this wave killed you 2 times" } }

  it("the advice is said at the start of a wade, once per report", function()
    with(DATA)
    feed(START)
    expect(echoed("analysis of 9 wades")).toBeTrue()
    expect(echoed("shield on wyrms")).toBeTrue()
    echoes = {}
    feed(START)
    expect(#echoes).toBe(0)
    ataxiaWades.command("advice")
    expect(echoed("shield on wyrms")).toBeTrue()
  end)

  it("what the analysis says about the last death is said once, at the next boon screen", function()
    with({ made = 5, news = { id = "2026-12-03_102117 ready 1", lines = { "your death at ripple 41 (a nascent vampire): no shield", "a tested fix is ready: shield first" } } })
    feed(status(41)); feed("GO!"); feed("Health lost: 10 (fire).")
    expect(echoed("your death at ripple 41")).toBeFalse() -- not in a fight
    feed(screen("A boon", "B boon"))
    expect(echoed("your death at ripple 41")).toBeTrue()
    expect(echoed("a tested fix is ready")).toBeTrue()
    echoes = {}
    feed(status(42)); feed("GO!"); feed(screen("C boon", "D boon"))
    expect(echoed("your death")).toBeFalse()
    ataxiaWades.command("advice")
    expect(echoed("your death at ripple 41")).toBeTrue()
    expect(echoed("no advice yet")).toBeFalse()
  end)

  it("a boon has its line, an echo of it too, and an unknown one has none", function()
    with(DATA)
    expect(ataxiaWades.boonLine("Songstep")).toBe("20% fewer wades end")
    expect(ataxiaWades.boonLine("(ECHO) Songstep")).toBe("20% fewer wades end")
    expect(ataxiaWades.boonLine("Iron Throat")).toBeNil()
  end)

  it("a wave that killed us is named at GO!", function()
    local M = with(DATA)
    feed(status(5))
    M._mobCandidate = "Grave-soil erupts."
    feed("GO!")
    expect(echoed("this wave killed you 2 times")).toBeTrue()
  end)

  it("with no file, or a broken one, nothing is said and nothing fails", function()
    world()
    feed(START)
    expect(ataxiaWades.boonLine("Songstep")).toBeNil()
    files["/home/levi/wades/insights.json"] = "{"
    clock = clock + 1000
    expect(ataxiaWades.boonLine("Songstep")).toBeNil()
    feed(START); feed("GO!")
    expect(#echoes).toBe(0)
    ataxiaWades.command("report")
    expect(echoed("no report yet")).toBeTrue()
    files["/home/levi/wades/report.html"] = "x"
    ataxiaWades.command("report")
    expect(opened[1]).toBe("file:////home/levi/wades/report.html")
  end)
end)

-- OUR HITS (020 `out`, 2026-12-04). The REAL triggers 350 (Damage Dealt), 334 (Crits), curing_bals/014 (Recovery Used) and the
-- proc triggers; the hook line of the REAL prompt trigger 318 (a type-7 trigger has no pattern to feed, so its line is read
-- from the file and run as the prompt would run it); the REAL decision log 034 for the pick.
local HIT_FILES = { "350_Damage_Dealt", "334_Crits", "curing_bals/014_Recovery_Used", "denizen_attacks_misc_lines/021_Denizen_Stun_Boon_AoE",
  "denizen_attacks_misc_lines/026_Cleave_Splash", "highlighting/057_Barons_Bro_Proc", "clean-up/001_Queue_Scanning",
  "highlighting/078_Fae_Lapse_Proc", "highlighting/079_Oracle_Foresight", "351_Health_Lost_By_Type",
  "balances/009_Focus_Balance_Lost", "highlighting/080_Focus_Extra_Cure" }
local HITS = {}
for _, f in ipairs(HIT_FILES) do HITS[#HITS + 1] = { path = TRG .. f .. ".lua", pats = TL.patterns(TRG .. f .. ".lua") } end
local PROMPT_HOOK
do
  local f = realIo.open(TRG .. "318_Prompt_Trigger.lua")
  local src = f:read("*a")
  f:close()
  local hook = src:match("\n(if ataxiaWades and ataxiaWades%.onPrompt then [^\n]*)")
  PROMPT_HOOK = hook and assert(loadstring(hook))
end
local function prompt()
  if not PROMPT_HOOK then error("318_Prompt_Trigger.lua has no wade-log hook line", 0) end
  PROMPT_HOOK()
end
local function hit(text)
  line = text
  for _, tr in ipairs(HITS) do
    local m = TL.captures(tr.pats, text)
    if m then matches = m; dofile(tr.path) end
  end
end
local function fresh()
  world()
  ataxiaBasher.enabled = true          -- the basher fights the tower: its line triggers (021, 024, 026) are on
  bashStats.criticals = { ["2x"] = 0, ["4x"] = 0, ["8x"] = 0, ["16x"] = 0, ["32x"] = 0, ["64x"] = 0 }
  bashStats.crits = 0
  feed(status(45)); feed("GO!")
end
local function ours() return (rows("rip")[1] or ""):match('"out":(%b{})') end

describe("wade log: our hits", function()
  it("an attack is its damage rows up to the cost line; damage that the prompt closes is passive", function()
    fresh()
    -- kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt rows 79, 93 and 104 (the quake round), the clock time cut off
    hit("Damage dealt: 41234 (physical blunt).")
    hit("Damage dealt: 207 (physical blunt).")
    hit("Equilibrium used: 2.49s.")
    prompt()
    -- DERIVED, not captured: kb/raw/logs/ours/2026-12-01_091132_Aegoth.log:6462 "Saibel has scored a CRUSHING CRITICAL hit!"
    -- with "Saibel has" made "You have". No first-person crit row is in kb/raw: 334 deletes ours while the basher runs.
    hit("You have scored a CRUSHING CRITICAL hit!")
    hit("Damage dealt: 64574 (cold).")          -- raw 136
    hit("Equilibrium used: 1.56s.")             -- raw 139
    hit("Damage dealt: 61088 (unblockable).")   -- raw 65: the culling blade, no cost line before the prompt (raw 76)
    prompt()
    hit("Balance used: 1.0s.")                  -- raw 232: no damage before it, no attack
    bashStats.combatTime = bashStats.combatTime + 7
    left()
    expect(ours()).toBe('{"atk":2,"bal":0,"cdmg":64574,"crit":1,"dmg":{"cold":64574,"physical blunt":41441},"eq":2,'
      .. '"lines":{"4":"You have scored a CRUSHING CRITICAL hit!"},"pas":{"unblockable":61088},"pcrit":0,"pdmg":41441,'
      .. '"pk":{"other":[2,106015,1]},"procs":{},"sec":7,"tier":{"4":1}}')
    expect(bashStats.criticals["4x"]).toBe(1)                       -- 334 counts on
    expect(bashStats.damageByType["physical blunt"]).toBe(41441)    -- a two-word type reaches the DPS (350's pattern)
  end)

  it("without cost lines (CONFIG SEEBALANCES off) a ripple with damage writes no out; with one it does", function()
    fresh()
    -- kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt rows 79, 93, 136 with their cost lines left out (the game prints no
    -- "Equilibrium used" without CONFIG SEEBALANCES), each closed by the prompt
    hit("Damage dealt: 41234 (physical blunt)."); hit("Damage dealt: 207 (physical blunt)."); prompt()
    hit("Damage dealt: 64574 (cold)."); prompt()
    left()
    expect(ours()).toBeNil()
    expect((rows("rip")[1] or ""):find('"dout":', 1, true) ~= nil).toBeTrue()       -- the ripple itself is written
    fresh()
    hit("Balance used: 1.0s.")                  -- raw 232: a cost line with no damage before it is no attack, but proves them on
    hit("Damage dealt: 61088 (unblockable)."); prompt()
    left()
    expect(has(ours(), '"atk":0') and has(ours(), '"pas":{"unblockable":61088}')).toBeTrue()
  end)

  it("a crit takes the highest tier of its attack, and the first line of each tier is kept once a session", function()
    fresh()
    -- DERIVED as above: Tabethys.log:861 "Sinit has scored a CRITICAL hit!", Tabethys.log:776 "Tabethys has scored an
    -- ANNIHILATINGLY POWERFUL CRITICAL hit!" (kb/raw/logs/ours/2026-10-28_073547_Tabethys.log)
    hit("You have scored an ANNIHILATINGLY POWERFUL CRITICAL hit!")   -- two hits in one attack (a cleave): the higher counts
    hit("You have scored a CRITICAL hit!")
    hit("Damage dealt: 3844 (cold).")           -- raw 145
    hit("Equilibrium used: 1.56s.")
    hit("You have scored a CRITICAL hit!")
    hit("Damage dealt: 3528 (cold).")           -- raw 214
    hit("Equilibrium used: 1.56s.")
    left()
    local o = ours()
    expect(has(o, '"tier":{"16":1,"2":1}')).toBeTrue()
    expect(has(o, '"lines":{"16":"You have scored an ANNIHILATINGLY POWERFUL CRITICAL hit!","2":"You have scored a CRITICAL hit!"}')).toBeTrue()
    expect(has(o, '"crit":2') and has(o, '"cdmg":7372')).toBeTrue()
  end)

  it("the pick of the last basher round that sent names the attack (the real decision log); with the log off: other", function()
    local keep = { cecho = cecho, echo = echo, decho = decho, hecho = hecho }
    fresh()
    dofile(SCR .. "misc_scripts/034_Decision_Log.lua")
    ataxiaWhy.open("basher"); ataxiaWhy.pick("quake", "test"); ataxiaWhy.onSent("queue addclearfull freestand cast quake"); ataxiaWhy.close("basher")
    hit("Damage dealt: 41234 (physical blunt)."); hit("Equilibrium used: 2.49s.")
    ataxiaWhy.open("basher"); ataxiaWhy.hold("no target here"); ataxiaWhy.close("basher")   -- sent nothing: the last that sent counts
    hit("Damage dealt: 3844 (cold)."); hit("Equilibrium used: 1.56s.")
    ataxiaWhy.open("basher"); ataxiaWhy.pick("freeze", "test"); ataxiaWhy.onSent("queue addclearfull freestand cast freeze"); ataxiaWhy.close("basher")
    hit("Damage dealt: 64574 (cold)."); hit("Equilibrium used: 1.56s.")
    left()
    expect(has(ours(), '"pk":{"freeze":[1,64574,0],"quake":[2,45078,0]}')).toBeTrue()
    fresh()
    ataxia.settings.why = { on = false }
    ataxiaWhy.open("basher"); ataxiaWhy.pick("quake", "test"); ataxiaWhy.onSent("cast quake"); ataxiaWhy.close("basher")
    hit("Damage dealt: 41234 (physical blunt)."); hit("Equilibrium used: 2.49s.")
    left()
    expect(has(ours(), '"pk":{"other":[1,41234,0]}')).toBeTrue()
    ataxiaWhy = nil
    for k, v in pairs(keep) do _G[k] = v end
  end)

  it("the pick is stamped when the game runs its command, not when a round is sent; an old label is other", function()
    local keep = { cecho = cecho, echo = echo, decho = decho, hecho = hecho, queue_Scan = queue_Scan }
    queue_Scan = function() end                 -- clean-up/001's own reader: not under test here
    fresh()
    dofile(SCR .. "misc_scripts/034_Decision_Log.lua")
    local function round(pick, sent)
      ataxiaWhy.open("basher"); ataxiaWhy.pick(pick, "test"); ataxiaWhy.onSent(sent); ataxiaWhy.close("basher")
    end
    local STORM = "queue addclearfull freestand stand;wield left staff569815;wield right shield45368;;cast stormhammer at 682060"
    local STAFF = "queue addclearfull freestand staffcast horripilation at Boulden"   -- kb/raw/logs/ours/2026-12-02_105932_Aegoth.log:344
    local RAN = "[System]: Running queued freestand command: STAFFCAST HORRIPILATION AT BOULDEN"   -- the same log, :349, verbatim
    -- Stormhammer is sent with equilibrium up: the game runs it at once. Its packet starts with GMCP (equilibrium down), and the
    -- basher's next round, the staffcast, is sent before the packet's text: it waits in the queue for the next equilibrium.
    round("stormhammer", STORM)
    gmcp.Char.Vitals.eq = "0"
    round("staffcast", STAFF)
    hit("Damage dealt: 3844 (cold)."); hit("Equilibrium used: 1.56s.")              -- bravado raw 145
    gmcp.Char.Vitals.eq = "1"
    hit(RAN)
    hit("Damage dealt: 3528 (cold)."); hit("Equilibrium used: 1.56s.")              -- bravado raw 214
    -- A label holds R.PICK_TTL seconds: damage long after the last round ran is no pick's.
    wait(6)
    hit("Damage dealt: 64574 (cold)."); hit("Equilibrium used: 1.56s.")             -- bravado raw 136
    left()
    expect(has(ours(), '"pk":{"other":[1,64574,0],"staffcast":[1,3528,0],"stormhammer":[1,3844,0]}')).toBeTrue()
    -- The run line of the round in flight comes in its packet, after the next round was sent: it names that round, not the newest.
    fresh()
    round("stormhammer", STORM)
    gmcp.Char.Vitals.eq = "0"
    round("staffcast", STAFF)
    hit("[System]: Running queued freestand command: CAST STORMHAMMER AT 682060")   -- modelled on the same log, :349
    hit("Damage dealt: 3844 (cold)."); hit("Equilibrium used: 1.56s.")
    gmcp.Char.Vitals.eq = "1"
    hit(RAN)
    hit("Damage dealt: 3528 (cold)."); hit("Equilibrium used: 1.56s.")
    left()
    expect(has(ours(), '"pk":{"staffcast":[1,3528,0],"stormhammer":[1,3844,0]}')).toBeTrue()
    expect(ataxiaWades.lastCmd("queue addclearfull freestand stand;get gold + queue addclearfull freestand stand;;STAFF  CAST x")).toBe("staff cast x")
    expect(ataxiaWades.lastCmd("queue addclearfull freestand stand;;cast quak...")).toBeNil()   -- 034 cut it
    ataxiaWhy = nil
    for k, v in pairs(keep) do _G[k] = v end
  end)

  it("a proc counts once in an attack, also from two lines or after its cost line; in a passive block not at all", function()
    fresh()
    local BARD = "An echo of the Great Bard forms in the wake of your strike, ensnaring all presence with His stunning charisma."  -- raw 412
    local CLEAVE = "Your vicious attack cleaves to a nearby enemy."                                                             -- raw 414
    -- The comment of highlighting/057 (captured 2026-08-20; no copy in kb/raw): the line as it wraps, in two rows.
    local BRO1 = "A distant rumble sets the ground to quaking as, bursting in from without, a squad of ogre goons rushes forward, their"
    local BRO2 = 'bellowing cries of "THAT HIM!" shaking the earth as each brandish fists and clubs and mauls of all kinds to batter and  bruise the fool that would bring you harm.'
    -- kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt rows 136-139 (an attack with its cleave line), a second cleave line in it as
    -- rows 66 and 72 have in one block, and Baron's Bro after the cost line, before the prompt (modelled: no capture of its place)
    hit("Damage dealt: 64574 (cold)."); hit(CLEAVE); hit(CLEAVE); hit("Damage dealt: 93 (poison)."); hit("Equilibrium used: 1.56s.")
    hit(BRO1); hit(BRO2)
    prompt()
    -- Rows 411-414: the culling blade with a Great Bard line and a cleave, closed by the prompt: a passive block, no attack
    hit("Damage dealt: 17858 (unblockable)."); hit(BARD); hit(CLEAVE)
    prompt()
    -- An attack with the Great Bard line (modelled on rows 145-149 and 412)
    hit("Damage dealt: 3844 (cold)."); hit(BARD); hit("Equilibrium used: 1.56s.")
    prompt()
    hit(BRO1)                                  -- after the prompt, with no attack: no one's
    left()
    expect(has(ours(), '"atk":2') and has(ours(), '"procs":{"Baron\'s Bro":1,"Cleave/Hammer and Nail":1,"Legacy":1}')).toBeTrue()
    expect(ataxiaWades.procCounted("Cleave")).toBeTrue()
    expect(ataxiaWades.procCounted("Hammer and Nail")).toBeTrue()
    expect(ataxiaWades.procCounted("Haskor's Bravado")).toBeFalse()
  end)

  -- kb/raw/live/2026-12-07_fae_lapse_oracle_lines.txt: the nine Fae-Lapse rows and the four Oracle rows, verbatim
  local FAE = { "A sleek dirangi blinks his eyes as he forgets what he was doing.", "A wild kelpie blinks his eyes as he forgets what he was doing.",
    "A giant honey bee blinks his eyes as he forgets what he was doing.", "The wizard Hycanthus blinks his eyes as he forgets what he was doing.",
    "A vampire blinks his eyes as he forgets what he was doing.", "A muscular angelic razer blinks his eyes as he forgets what he was doing.",
    "An inquisitor angel blinks her eyes as she forgets what she was doing.", "A lithe angelic razer blinks her eyes as she forgets what she was doing.",
    "Terias, the Observer blinks his eyes as he forgets what he was doing." }
  local ORACLE = "Foresight alerts you to an imminent assault, and by the moon's will, the attack no longer is."
  local function ripRow() return rows("rip")[1] or "" end

  it("Fae-Lapse: each of the nine captured rows, in its own attack, counts once", function()
    fresh()
    for _, row in ipairs(FAE) do
      hit("Damage dealt: 100 (cold)."); hit(row); hit("Equilibrium used: 1.56s."); prompt()
    end
    left()
    expect(has(ours(), '"atk":9') and has(ours(), '"procs":{"Fae-Lapse":9}')).toBeTrue()
    expect(ataxiaWades.procCounted("Fae-Lapse")).toBeTrue()
  end)

  it("Fae-Lapse: a line in a passive block counts nothing, two lines in one attack count once", function()
    fresh()
    hit("Damage dealt: 100 (cold)."); hit(FAE[1]); hit(FAE[2]); hit("Equilibrium used: 1.56s."); prompt()
    hit("Damage dealt: 100 (cold)."); hit(FAE[3]); prompt()
    left()
    expect(has(ours(), '"atk":1') and has(ours(), '"procs":{"Fae-Lapse":1}')).toBeTrue()
  end)

  it("Oracle: the four captured lines count as `dodge` in the ripple, beside the hits that landed", function()
    fresh()
    for i = 1, 4 do hit(ORACLE) end
    hit("Health lost: 2495 (physical blunt)."); hit("Health lost: 730 (physical cutting).")
    left()
    expect(has(ripRow(), '"dodge":4')).toBeTrue()
    expect(has(ripRow(), '"hit":[[')).toBeTrue()
    expect(ataxiaWades.procCounted("Oracle")).toBeTrue()
    expect(has(ours() or "", "Oracle")).toBeFalse()      -- it is no on-attack proc
  end)

  it("Oracle: a ripple with no dodge writes 0, and a line between the boon screen and GO! counts for no ripple", function()
    fresh()
    left()
    expect(has(ripRow(), '"dodge":0')).toBeTrue()
    world()
    hit(ORACLE)                                  -- no wade, no ripple
    feed(status(45)); feed("GO!"); left()
    expect(has(ripRow(), '"dodge":0')).toBeTrue()
  end)

  -- kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt:103-105 and :197-199 (that wade held Sohtanate's Suffering), verbatim
  local FOCUS = "You focus your mind intently on curing your mental maladies."
  local EXTRA = "Your intense focus lifts another malady from your mind."

  it("Sohtanate's Suffering: each FOCUS and each extra cure of the captured lines counts in the ripple", function()
    fresh()
    hit(FOCUS); hit("You can handle the idea of open spaces again."); hit(EXTRA)
    hit(FOCUS); hit("Your hallucinations cease to plague you."); hit(EXTRA)
    hit(FOCUS)                                   -- a FOCUS with no extra cure: the boon is not held, or one affliction was left
    left()
    expect(has(ripRow(), '"focus":3')).toBeTrue()
    expect(has(ripRow(), '"focusx":2')).toBeTrue()
    expect(ataxiaWades.procCounted("Sohtanate's Suffering")).toBeTrue()
    expect(ataxia.vitals.focusbal).toBe(false)   -- the old trigger still does its own work
  end)

  it("a ripple with no FOCUS writes 0 and 0, and a FOCUS between the boon screen and GO! counts for no ripple", function()
    fresh()
    left()
    expect(has(ripRow(), '"focus":0') and has(ripRow(), '"focusx":0')).toBeTrue()
    world()
    hit(FOCUS); hit(EXTRA)                       -- no wade, no ripple
    feed(status(45)); feed("GO!"); left()
    expect(has(ripRow(), '"focus":0') and has(ripRow(), '"focusx":0')).toBeTrue()
  end)

  it("an attack made with the basher off is counted in nb: the base of the folder-gated procs leaves it out", function()
    fresh()
    hit("Damage dealt: 64574 (cold)."); hit("Equilibrium used: 1.56s."); prompt()        -- bravado raw 136, 139
    ataxiaBasher.enabled = false                                                         -- 021, 024, 026 are off now
    hit("Damage dealt: 3844 (cold)."); hit("Equilibrium used: 1.56s."); prompt()         -- raw 145, 149
    left()
    expect(has(ours(), '"atk":2') and has(ours(), '"nb":1')).toBeTrue()
  end)

  it("the Timequake line is seen whole or wrapped (highlighting/048 has no end anchor)", function()
    local pats = TL.patterns(TRG .. "highlighting/048_Aeonic_Distortion_Proc.lua")
    -- Modelled on the comment of highlighting/048 (captured live 2026-08-12; no copy in kb/raw): the sentence whole, as a client
    -- that does not wrap at 120 columns gets it, and its first row as the server wraps it.
    local WHOLE = "Your surroundings crack like broken glass as your aeonic distortion shakes reality, violently wracking everything within the fracture's reach."
    expect(#WHOLE).toBe(142)
    expect(TL.captures(pats, WHOLE) ~= nil).toBeTrue()
    expect(TL.captures(pats, (WHOLE:gsub(" the fracture's reach%.$", ""))) ~= nil).toBeTrue()
  end)

  it("no ripple, no count: hits between the boon screen and GO! are no one's", function()
    world()
    hit("Damage dealt: 41234 (physical blunt)."); hit("Equilibrium used: 2.49s."); prompt()
    hit("An echo of the Great Bard forms in the wake of your strike, ensnaring all presence with His stunning charisma.")
    feed(status(45)); feed("GO!"); left()
    expect(ours()).toBe('{"atk":0,"bal":0,"cdmg":0,"crit":0,"dmg":{},"eq":0,"lines":{},"pas":{},"pcrit":0,"pdmg":0,"pk":{},"procs":{},"sec":0,"tier":{}}')
  end)

  -- kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt, rows A and C from 09:40:37 to 09:47:35, the clock time cut off, each row to
  -- the hooked triggers (a prompt row to 318's hook). Counted on their own by a script that knows nothing of 020 (the rule of the
  -- task: an attack is the damage rows before a cost line, the rest before a prompt is passive): 42 attacks, all of them by
  -- equilibrium; 4 Great Bard lines (Legacy); 43 cleave lines. The culling blade (no cost line) is all of the unblockable damage.
  -- One proc per boon per attack, none in a passive block (review of v4.7.610; counted the same way by a separate script): Legacy
  -- in 2 attacks (its other 2 lines came with the culling blade), the cleave in 29 of the 42.
  it("the bravado wade (kb/raw): 42 attacks, Legacy in 2 and the cleave in 29, the quake's physical blunt counted", function()
    fresh()
    local f = assert(realIo.open("kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt"))
    local section
    for raw in f:lines() do
      raw = raw:gsub("\r$", "")
      local s = raw:match("^== (%u)%. ")
      if s then
        section = s
      elseif section == "A" or section == "C" then
        local h, m, sec, ms, text = raw:match("^(%d%d):(%d%d):(%d%d)%.(%d%d%d) (.*)$")
        local t = h and (h .. ":" .. m .. ":" .. sec)
        if t and t >= "09:40:37" and t <= "09:47:35" then
          clock = 50000 + tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(sec) + tonumber(ms) / 1000
          if text:match("^%d%d:%d%d:%d%d:%d%d%d %[") then prompt() else hit(text) end
        end
      end
    end
    f:close()
    left()
    expect(ours()).toBe('{"atk":42,"bal":0,"cdmg":0,"crit":0,"dmg":{"cold":380713,"fire":239692,"physical blunt":499064,"poison":15330},"eq":42,'
      .. '"lines":{},"pas":{"poison":19540,"psychic":39324,"unblockable":448452},"pcrit":0,"pdmg":1134799,"pk":{"other":[42,1134799,0]},'
      .. '"procs":{"Cleave/Hammer and Nail":29,"Legacy":2},"sec":0,"tier":{}}')
  end)
end)

describe("boon advisor: what an offence boon does to our hits (shown, never scored)", function()
  -- The real texts (mnemosyne/010_Boon_Seed.lua).
  local TEXT = { ["Lady Luck's Legacy"] = "The memory of Luckbinder grants you 3% increased critical strike chance.",
    ["Fulcrum's Legacy"] = "Your equilibrium recovers 20% faster.",
    ["Boon of the Lord Dragon"] = "Your firelash deals 100% increased damage against denizens.",
    Legacy = "Your attacks have a 5% chance to invoke the dazzling charisma of the Great Bard, stunning all denizens in the location for 2 seconds. This can only occur once every 5 seconds.",
    ["Haskor's Bravado"] = "Your attacks have a 5% chance to afflict the target with recklessness. This may only occur every 5 seconds.",
    ["Baron's Bro"] = "When you critically strike, there is a low chance that your attack will invoke Baron Balam Agab, summoning a squad of ogre goons to lay waste to your enemies. This may only occur once every 20 seconds.",
    ["Iron Throat"] = "Gain 25% resistance to asphyxiation damage." }
  -- An analysis (wade_report.hits_export) of 45 Magi ripples: 41 attacks a ripple, 3.2 a kill, a crit in 41.7% of attacks at 13x,
  -- 69% of our damage from attacks, 95% of them by equilibrium, fights 48% of a ripple; of the damage that we dealt 20% fire and
  -- 8% magical (`magic`, the share given or the one in the file).
  local function file(n, magic)
    return { off = { Magi = { { from = 1, n = n, w = 4, atk = 41, kills = 12.8, apk = 3.2, p = 0.417, m = 13, a = 0.69, eq = 0.95, f = 0.48,
                                share = { Cold = 0.23, Fire = 0.2, Physical = 0.3, Magical = magic or 0.08 } } } },
             abil = { Magi = { ["Boon of the Lord Dragon"] = { text = "FIRELASH: 4.2 uses a ripple while held (45)",
                                                               share = 0.12, picks = { "firelash" }, boost = 100 } } },
             procs = { Magi = { Legacy = "Legacy: 9.5% of our attacks (42)" } } }
  end
  -- The boon screen for `text` (TEXT when nil): the rows our wades print, the scores, each boon's parts { [why] = pts }, and the
  -- grey effect rows.
  local function offer(insights, text, class, setup, ripple)
    local M = world()
    if class then gmcp.Char.Status.class = class end
    if setup then setup() end
    dofile(SCR .. "mnemosyne/011_Bonuses.lua")
    dofile(SCR .. "mnemosyne/014_Boon_Advisor.lua")
    if insights then files["/home/levi/wades/insights.json"], json = "{}", insights end
    M.run.ripple = ripple or 5
    text = text or TEXT
    M.boonInfo = function(name) return text[name] and { description = text[name] } end
    local list = {}
    for name in pairs(text) do list[#list + 1] = { name = name } end
    table.sort(list, function(a, b) return a.name < b.name end)
    local out, keep, score, parts = {}, cecho, {}, {}
    cecho = function(t) out[#out + 1] = tostring(t) end
    local ok, r = pcall(M.offerSummary, list)
    cecho = keep
    gmcp.Char.Status.class = "Magi"
    if not ok then error(r, 0) end
    for _, b in ipairs(r) do
      score[b.name], parts[b.name] = b.score, {}
      for _, p in ipairs(b.parts) do parts[b.name][p.why] = p.pts end
    end
    local shown, grey = {}, {}
    for _, t in ipairs(out) do
      local row = t:match("^\n      <cadet_blue>(.*)<reset>$")
      if row then shown[#shown + 1] = row end
      local g = t:match("^\n      <grey>(.*)<reset>$")
      if g then grey[#grey + 1] = g end
    end
    return shown, score, parts, grey
  end
  local function find(shown, row) for _, t in ipairs(shown) do if t == row then return true end end return false end

  it("Fae-Lapse and Oracle: each row shows its count, or says that none is recorded yet", function()
    local text = { ["Fae-Lapse"] = "There is a 5% chance you give the denizen you are attacking amnesia. This may only occur every 5 seconds.",
                   ["Oracle"] = "The Moon grants you the gift of foresight: attacks against you have a 3% chance to fully miss." }
    local ins = file(45)
    ins.procs.Magi = { ["Fae-Lapse"] = "Fae-Lapse: 4.8% of our attacks (42)", Oracle = "Oracle: dodged 4 of 212 hits and dodges (1.9%, 12 ripples)" }
    local shown = offer(ins, text)
    expect(find(shown, "Fae-Lapse: 4.8% of our attacks (42)")).toBeTrue()
    expect(find(shown, "Oracle: dodged 4 of 212 hits and dodges (1.9%, 12 ripples)")).toBeTrue()
    expect(find(shown, "estimate: no paired attack and incoming-hit records for this class")).toBeTrue()
    expect(find(shown, "denial model: one proc replaces one incoming hit (UNVERIFIED)")).toBeTrue()
    ins.procs.Magi = {}
    shown = offer(ins, text)
    expect(find(shown, "Fae-Lapse: no count yet (never held in a recorded ripple)")).toBeTrue()
    expect(find(shown, "Oracle: no count yet (never held in a recorded ripple)")).toBeTrue()
  end)

  it("Sohtanate's Suffering: the FOCUS line, or the words that none is recorded yet", function()
    local text = { ["Sohtanate's Suffering"] = "Focusing your mind cures an additional mental affliction, but all stupidity you labour under shall be muddled further." }
    local ins = file(45)
    ins.procs.Magi = { ["Sohtanate's Suffering"] = "Sohtanate's Suffering: we FOCUS 2.7 times a ripple (304 in 112 ripples); it cured 2 more in 2 FOCUS while held" }
    local shown = offer(ins, text)
    expect(find(shown, "Sohtanate's Suffering: we FOCUS 2.7 times a ripple (304 in 112 ripples); it cured 2 more in 2 FOCUS while held")).toBeTrue()
    ins.procs.Magi = {}
    shown = offer(ins, text)
    expect(find(shown, "Sohtanate's Suffering: no FOCUS count yet (no ripple recorded with it)")).toBeTrue()
  end)

  -- THE SCORE (the maintainer, 2026-12-07: "Does that impact the weight, I think it should"). Our data: stupidity landed in 47 of 114
  -- ripples (a share of 0.41); we FOCUS 2.7 times a ripple over 112 ripples of 5 wades. immunityShare 0.2, so stupidity counts
  -- min(1.5, 0.41 / 0.2) = 1.5 times: cost 15 x 1.5 = 22.5. Gain 8 x 2.7 = 21.6. A part is rounded (add): +22 and -22.
  local SOH = { ["Sohtanate's Suffering"] = "Focusing your mind cures an additional mental affliction, but all stupidity you labour under shall be muddled further." }
  local function sohIns(rate, stupid, held)
    local ins = file(45)
    ins.focus = rate and { Magi = { rate = rate, n = 112, w = 5, x = held and { ["Sohtanate's Suffering"] = held } or nil } } or nil
    ins.affn, ins.affw = 114, 5
    ins.affs = stupid and { stupidity = { "came in 47 of 114 recorded ripples (41%), 215 times", stupid, 0.41 } } or nil
    return ins
  end

  it("Sohtanate's Suffering with data: the gain is our FOCUS rate, the cost is how often stupidity comes", function()
    local _, score, parts = offer(sohIns(2.7, 0.41), SOH)
    local p = parts["Sohtanate's Suffering"]
    expect(p["we FOCUS 2.7 times a ripple, an extra cure in 50% (estimate)"]).toBe(11)   -- 2.7 x 0.5 x 8 = 10.8: no FOCUS while held yet
    expect(p["stupidity is muddled further: it comes in 41% of ripples"]).toBe(-22)
    expect(p["costs stupidity and you are not immune"]).toBeNil()     -- the flat charge is not made as well
    expect(score["Sohtanate's Suffering"]).toBe(10 + 11 - 22)    -- categoryUnknown 10
  end)

  it("Sohtanate's Suffering: the share of FOCUS that got an extra cure is measured from 20 FOCUS held, else estimated", function()
    local _, _, parts = offer(sohIns(2.7, 0.41, { focus = 40, extra = 10 }), SOH)          -- 10 / 40 = 25%: 2.7 x 0.25 x 8 = 5.4
    expect(parts["Sohtanate's Suffering"]["we FOCUS 2.7 times a ripple, an extra cure in 25% (measured)"]).toBe(5)
    _, _, parts = offer(sohIns(2.7, 0.41, { focus = 19, extra = 19 }), SOH)               -- 19 FOCUS held: below the floor of 20
    expect(parts["Sohtanate's Suffering"]["we FOCUS 2.7 times a ripple, an extra cure in 50% (estimate)"]).toBe(11)
    _, _, parts = offer(sohIns(2.7, 0.41, { focus = 20, extra = 20 }), SOH)               -- exactly 20, all with an extra: 100%
    expect(parts["Sohtanate's Suffering"]["we FOCUS 2.7 times a ripple, an extra cure in 100% (measured)"]).toBe(22)
  end)

  it("Sohtanate's Suffering held already (an echo of it): no gain again", function()
    local _, _, parts = offer(sohIns(2.7, 0.41), SOH, nil, function()
      ataxia.mnemosyne._heldBoons = function() return { ["Sohtanate's Suffering"] = true } end
    end)
    for why in pairs(parts["Sohtanate's Suffering"]) do expect(why:find("we FOCUS", 1, true)).toBeNil() end
  end)

  it("Sohtanate's Suffering with no data scores as any boon with a cost: half and a flat charge", function()
    local _, score, parts = offer(sohIns(nil, nil), SOH)
    local p = parts["Sohtanate's Suffering"]
    expect(p["costs stupidity and you are not immune"]).toBe(-(5 + 35))   -- half of the 10, and 35
    expect(score["Sohtanate's Suffering"]).toBe(10 - 40)
    local thin = sohIns(2.7, 0.41)
    thin.affn = 20                                                      -- stupidity has a row, but of 20 ripples: below the 30 that count
    local _, thinScore, thinParts = offer(thin, SOH)
    expect(thinParts["Sohtanate's Suffering"]["costs stupidity and you are not immune"]).toBe(-46)   -- half of 10 + 11 = 21 is 11 (10.5 rounds up), and 35
    expect(thinParts["Sohtanate's Suffering"]["we FOCUS 2.7 times a ripple, an extra cure in 50% (estimate)"]).toBe(11)   -- its n is 112
    local _, _, parts2 = offer(sohIns(2.7, nil), SOH)                  -- a FOCUS rate, no stupidity row: gain, and the flat cost
    expect(parts2["Sohtanate's Suffering"]["costs stupidity and you are not immune"] ~= nil).toBeTrue()
  end)

  -- RECKLESS RAGE (the maintainer's rule for boon scores: count first, then weigh by usage). Wade 198 died at ripple 40 after the advisor
  -- recommended it at ripple 4 and charged nothing for the lost shields. The charge is 20 + rate x 200, at most 90; below 20 recorded
  -- ripples of the class it is the guess 50 (Magi and Runewarden together, 15%: 17 of 116 ripples, 4 wades).
  local RAGE = { ["Reckless Rage"] = "Deal 10% more damage but you can no longer benefit from shields, prismatic barriers, or blood barriers." }
  local PLAIN = { ["Reckless Rage"] = "Deal 10% more damage." }
  local function shieldIns(rate, n)
    local ins = file(45)
    ins.shields = rate and { Magi = { rate = rate, n = n, w = 6, u = 28 } } or nil
    return ins
  end

  it("Reckless Rage: the charge is 20 + our shield rate x 200, and it names the count", function()
    local _, withScore, parts = offer(shieldIns(0.15, 184), RAGE)
    local _, plainScore = offer(shieldIns(0.15, 184), PLAIN)
    expect(parts["Reckless Rage"]["no shields: we used one in 15% of ripples (28 of 184, 6 wades)"]).toBe(-50)
    expect(plainScore["Reckless Rage"] - withScore["Reckless Rage"]).toBe(50)
  end)

  it("Reckless Rage: the charge is capped at 90, and too few ripples use the guess of 50", function()
    local _, _, parts = offer(shieldIns(0.5, 184), RAGE)
    expect(parts["Reckless Rage"]["no shields: we used one in 50% of ripples (28 of 184, 6 wades)"]).toBe(-90)
    local _, thinScore, thinParts = offer(shieldIns(0.5, 5), RAGE)
    local _, plainScore = offer(shieldIns(0.5, 5), PLAIN)
    expect(thinParts["Reckless Rage"]["no shields: our measured 15% of ripples (Magi and Runewarden, 2026-12-08)"]).toBe(-50)
    expect(plainScore["Reckless Rage"] - thinScore["Reckless Rage"]).toBe(50)
    local _, noScore, noParts = offer(shieldIns(nil), RAGE)                  -- no row at all: the guess as well
    expect(noParts["Reckless Rage"]["no shields: our measured 15% of ripples (Magi and Runewarden, 2026-12-08)"]).toBe(-50)
  end)

  it("Reckless Rage: too few wades use the guess; an echo of the held boon is not charged again", function()
    local function wadeIns(w) local ins = shieldIns(0.5, 184); ins.shields.Magi.w = w; return ins end
    local _, _, parts = offer(wadeIns(2), RAGE)
    expect(parts["Reckless Rage"]["no shields: our measured 15% of ripples (Magi and Runewarden, 2026-12-08)"]).toBe(-50)
    _, _, parts = offer(wadeIns(3), RAGE)
    expect(parts["Reckless Rage"]["no shields: we used one in 50% of ripples (28 of 184, 3 wades)"]).toBe(-90)
    _, _, parts = offer(shieldIns(0.15, 184), RAGE, nil, function()
      ataxia.mnemosyne._heldBoons = function() return { ["Reckless Rage"] = true } end
    end)
    for why in pairs(parts["Reckless Rage"]) do expect(why:find("no shields", 1, true)).toBeNil() end
  end)

  it("R.shieldRate reads the exported row (rate, ripples, wades, used) and is nil without one", function()
    offer(shieldIns(0.15, 184), RAGE)
    local rate, n, w, u = ataxiaWades.shieldRate("Magi")
    expect(rate).toBe(0.15)
    expect(n).toBe(184)
    expect(w).toBe(6)
    expect(u).toBe(28)
    expect(ataxiaWades.shieldRate("Bard")).toBeNil()
    offer(file(45), RAGE)
    expect(ataxiaWades.shieldRate("Magi")).toBeNil()
  end)

  it("a crit chance, a speed and an ability boon: our numbers, the gain, and what it assumes", function()
    local shown = offer(file(45))
    -- One short line a fact (the maintainer, 2026-12-04): the name, the one number, its base in brackets.
    expect(find(shown, "attacks a kill: 3.2 (45 ripples)")).toBeTrue()
    -- +3 points on p = 0.417 at M = 13, a = 0.69: dD = 0.69 x 0.03 x 12 / 6.004 = 4.1%; fights 1 - 1/1.041 = 4.0% shorter; x 0.48 = 1.9%
    expect(find(shown, "crits: 42% of our attacks (45 ripples)")).toBeTrue()
    expect(find(shown, "with it: ripples 2% faster (+4.1% dps, if it adds 3 points)")).toBeTrue()
    -- +20% equilibrium for 95% of attacks: dS = 0.69 x 0.95 x 0.20 = 13.1%; fights 11.6% shorter; x 0.48 = 5.6%
    expect(find(shown, "equilibrium: 95% of our attacks (45 ripples)")).toBeTrue()
    expect(find(shown, "with it: ripples 6% faster (+13% dps, if the rate is x1.20)")).toBeTrue()
    -- +100% firelash at 12% of our damage: dD = 12%; fights 1 - 1/1.12 = 10.7% shorter; x 0.48 = 5.1%
    expect(find(shown, "FIRELASH: 4.2 uses a ripple while held (45)")).toBeTrue()
    expect(find(shown, "FIRELASH: 12% of our damage (45 ripples)")).toBeTrue()
    expect(find(shown, "with it: ripples 5% faster (+12% dps: 100% of 12%)")).toBeTrue()
    local kills = 0
    for _, t in ipairs(shown) do
      if #t > 60 then error("not short: " .. t, 0) end
      if t:find("your wades", 1, true) or t:find("wades", 1, true) then error("a ripple count called wades: " .. t, 0) end
      if t == "attacks a kill: 3.2 (45 ripples)" then kills = kills + 1 end
    end
    expect(kills).toBe(3)                                  -- once under each of the three boons
  end)

  -- SLOW AND STEADY (the maintainer's screen, 2026-12-07, Runewarden; text: kb/raw/live/2026-12-07_boon_screen_slow_and_steady.txt): "+25% damage" was read,
  -- the "5% slower" was not, and with no Runewarden ripples the screen had no dps at all. "calculate how much they increases our DPS"
  local SLOW = { ["Slow And Steady"] = "You deal 25% bonus damage but your balance and equilibrium recover 5% slower.",
    ["Lady Luck's Legacy"] = "The memory of Luckbinder grants you 3% increased critical strike chance." }

  it("a slower speed is read as a loss: Slow And Steady with our numbers", function()
    -- dD = 0.25; dS = 0.69 x 1 x -0.05 = -0.0345; dR = 1.25 x 0.9655 - 1 = 20.7%; fights 1 - 1/1.207 = 17.1% shorter; x 0.48 = 8%
    local shown = offer(file(45), SLOW)
    expect(find(shown, "with it: ripples 8% faster (+21% dps, if the rate is x0.95)")).toBeTrue()
  end)

  it("no ripples of this class: the dps from the text, a crit with the crits of the class that has them", function()
    local shown = offer(file(45), SLOW, "Runewarden")
    expect(find(shown, "our hits: not recorded (aconfig seebalances on)")).toBeTrue()
    -- 1.25 x 0.95 - 1 = 18.75%: no data needed
    expect(find(shown, "with it: +19% dps (+25% damage, -5% speed, if the rate is x0.95; from the text)")).toBeTrue()
    -- the Magi's crits, all damage as attacks: 0.03 x 12 / (1 + 0.417 x 12) = 6.0%
    expect(find(shown, "with it: +6.0% dps (+3% crit chance, if it adds 3 points; Magi crits: 42% at x13.0, 45 ripples)")).toBeTrue()
  end)

  -- The review of 2026-12-07: what the text alone cannot give stays off the screen.
  it("no ripples of this class: an equilibrium-only speed and a type mastery give no dps row", function()
    local shown = offer(file(45), { ["Fulcrum's Legacy"] = TEXT["Fulcrum's Legacy"],
      -- the real text, mnemosyne/010_Boon_Seed.lua
      ["Fire Mastery"] = "Your fire damage dealt is increased by 15% and you gain 10% fire resistance." }, "Runewarden")
    expect(find(shown, "our hits: not recorded (aconfig seebalances on)")).toBeTrue()
    for _, t in ipairs(shown) do
      if t:find("with it:", 1, true) or (t:lower():find("fire", 1, true)
          and t ~= "fire: no damage share for this class yet") then error("a number the text cannot give: " .. t, 0) end
    end
  end)

  -- The lender is the class with the most ripples recorded in all, not the deepest row with the most; a tie goes to the first
  -- name. Bard: 60 ripples, 12 of them from ripple 11 on; Magi: 45, all from ripple 1. At ripple 15 the old rule took Magi.
  local function twoClasses(bardFrom11)
    local f = file(45)
    local row = function(from, n) return { from = from, n = n, w = 4, atk = 41, kills = 12, apk = 3, p = 0.5, m = 5, a = 0.7,
                                           eq = 0.9, f = 0.5, share = {} } end
    f.off.Bard = bardFrom11 and { row(1, 60), row(11, 12) } or { row(1, 45) }
    return f
  end
  it("a crit lends from the class with the most ripples in all", function()
    -- 0.03 x 4 / (1 + 0.5 x 4) = 4.0%
    local shown = offer(twoClasses(true), SLOW, "Runewarden", nil, 15)
    expect(find(shown, "with it: +4.0% dps (+3% crit chance, if it adds 3 points; Bard crits: 50% at x5.0, 12 ripples)")).toBeTrue()
  end)
  it("a tie of ripples lends from the first class name", function()
    local shown = offer(twoClasses(false), SLOW, "Runewarden")
    expect(find(shown, "with it: +4.0% dps (+3% crit chance, if it adds 3 points; Bard crits: 50% at x5.0, 45 ripples)")).toBeTrue()
  end)

  it("no ripples anywhere: a crit has no number, a damage still has one", function()
    local shown = offer(file(6), SLOW, "Runewarden")
    expect(find(shown, "with it: +19% dps (+25% damage, -5% speed, if the rate is x0.95; from the text)")).toBeTrue()
    for _, t in ipairs(shown) do
      if t:find("crit chance", 1, true) then error("a crit number with no crits recorded: " .. t, 0) end
    end
  end)

  it("a proc boon: its count, no count yet, or no trigger to count it", function()
    local shown = offer(file(45))
    expect(find(shown, "Legacy: 9.5% of our attacks (42)")).toBeTrue()
    expect(find(shown, "Baron's Bro: no count yet (never held in a recorded ripple)")).toBeTrue()
    expect(find(shown, "Haskor's Bravado: no count (its proc line is not captured)")).toBeTrue()
    local n = 0
    for _, t in ipairs(shown) do if t:find("proc line", 1, true) or t:find("no count yet", 1, true) then n = n + 1 end end
    expect(n).toBe(2)
  end)

  it("below 10 recorded ripples: the count; no analysis of our hits: nothing; the score never moves", function()
    local shown, score = offer(file(6))
    expect(find(shown, "our hits: 6 ripples recorded (10 needed)")).toBeTrue()
    local none, base = offer({ boons = {} })
    expect(find(none, "uses recklessness: CAST FIREFALL AT (our battlerage)")).toBeTrue()
    for name, s in pairs(base) do expect(score[name]).toBe(s) end
    local _, full = offer(file(45))
    for name, s in pairs(base) do expect(full[name]).toBe(s) end
    expect(find(offer(file(45)), "attacks a kill: 3.2 (45 ripples)")).toBeTrue()
  end)

  it("none recorded: the screen names the setting that records them, unless it is on", function()
    local shown = offer({ off = {}, boons = {} })               -- wade_report.hits_export with no ripple: "off": {}
    expect(find(shown, "our hits: not recorded (aconfig seebalances on)")).toBeTrue()
    shown = offer({ off = {}, boons = {} }, nil, nil, function() ataxia.settings.seebalances = true end)
    expect(find(shown, "our hits: 0 ripples recorded (10 needed)")).toBeTrue()
  end)

  -- ARCANE MASTERY (the maintainer, 2026-12-04: "Pay attention to these, they also BOOST our magic damage ... these should state that
  -- and be prioritized based on the class we currently are and the damage we do"). Arcane: kb/raw/live/2026-12-04_boon-library_arcane-
  -- mastery.txt; Fire: the seed (010). The v4.7.606 screen read only "+10% Magical resist" (score 28): the damage half was never read.
  local MASTERY = { ["Arcane Mastery"] = "Your magic damage is increased by 15% and you gain 10% magic resistance.",
    ["Fire Mastery"] = "Your fire damage dealt is increased by 15% and you gain 10% fire resistance." }

  it("a mastery: its damage half is read, shown and scored by our share of that type for this class", function()
    local shown, _, parts, grey = offer(file(45), MASTERY)
    -- +15% of 8% = 1.2% dps; fights 1 - 1/1.012 = 1.2% shorter; x 0.48 = 0.6%. Scored as 1.2% always-on damage: 1.2 x 0.8 = 1.
    expect(find(shown, "magical: 8% of our damage (45 ripples): +1.2% damage for magi")).toBeTrue()
    expect(find(shown, "with it: ripples 1% faster (+1.2% dps: 15% of 8%)")).toBeTrue()
    expect(parts["Arcane Mastery"]["+15% Magical damage, 8% of the damage that we deal"]).toBe(1)
    expect(parts["Arcane Mastery"]["+10% Magical resistance"]).toBe(10)          -- the resistance half, as before
    -- +15% of 20% = 3.0% dps: 3.0 x 0.8 = 2.4 -> 2
    expect(find(shown, "fire: 20% of our damage (45 ripples): +3.0% damage for magi")).toBeTrue()
    expect(find(shown, "with it: ripples 1% faster (+3.0% dps: 15% of 20%)")).toBeTrue()
    expect(parts["Fire Mastery"]["+15% Fire damage, 20% of the damage that we deal"]).toBe(2)
    local said = table.concat(grey, " | ")
    expect(said:find("+15% Magical damage", 1, true) ~= nil).toBeTrue()          -- the screen states the damage half
  end)

  it("a mastery: a class that deals none of the type keeps the resistance half; too few ripples: the flat weight, and says so", function()
    local _, score, parts = offer(file(45, 0), MASTERY)
    expect(parts["Arcane Mastery"]["+15% Magical damage, 0% of the damage that we deal"]).toBeNil()   -- 0 points: no part
    local resist = 0
    for _, pts in pairs(parts["Arcane Mastery"]) do resist = resist + pts end
    expect(score["Arcane Mastery"]).toBe(resist)
    local _, _, before = offer(nil, MASTERY)
    expect(score["Arcane Mastery"] + 5).toBe((function() local t = 0; for _, p in pairs(before["Arcane Mastery"]) do t = t + p end; return t end)())
    local shown, _, few = offer(file(6), MASTERY)
    expect(few["Arcane Mastery"]["+15% Magical damage"]).toBe(5)                 -- 15 x 0.3 = 4.5, the weight before the data
    expect(find(shown, "our hits: 6 ripples recorded (10 needed)")).toBeTrue()
    local _, _, bard = offer(file(45), MASTERY, "Bard")                           -- the shares are the Magi's, not ours now
    expect(bard["Fire Mastery"]["+15% Fire damage"]).toBe(5)
  end)

  local VENOM = { ["Venom Mastery"] = "Your poison damage is increased by 15% and you gain 10% poison resistance." }
  local function serpentMix()
    local ins = file(14)
    local row = ins.off.Magi[1]
    row.share = { Poison = .05, Asphyxiation = .95 }
    row.mix = { base = { n = 14, share = row.share },
      ["bite/Poison"] = { n = 2, share = { Poison = .92, Asphyxiation = .08 } },
      ["bite/Unblockable"] = { n = 1, share = { Poison = .03 } } }
    ins.off = { Serpent = { row } }
    return ins
  end
  local function holdVenom(maw)
    ataxia.mnemosyne._heldBoons = function()
      return { Toxicologist = true, ["Serpent's Maw"] = maw or nil }
    end
  end

  it("Venom Mastery scores and shows the BITE mix, even with only two matching ripples", function()
    local shown, _, parts = offer(serpentMix(), VENOM, "Serpent", holdVenom)
    expect(find(shown, "poison: 5% of our damage (14 ripples); with BITE 92% (2 ripples)")).toBeTrue()
    expect(parts["Venom Mastery"]["+15% Poison damage, 92% of the damage that we deal with BITE (2 ripples)"]).toBe(11)
    expect(table.concat(shown, " | "):find("+14% dps", 1, true) ~= nil).toBeTrue()
    local noSwitch = offer(serpentMix(), VENOM, "Serpent")
    expect(find(noSwitch, "poison: 5% of our damage (14 ripples): +0.8% damage for serpent")).toBeTrue()
  end)

  it("Maw's unblockable bite never borrows Toxicologist's poison mix", function()
    local shown = offer(serpentMix(), VENOM, "Serpent", function() holdVenom(true) end)
    expect(find(shown, "poison: 5% of our damage (14 ripples); with BITE 3% (1 ripples)")).toBeTrue()
    local ins = serpentMix()
    ins.off.Serpent[1].mix["bite/Unblockable"] = nil
    shown = offer(ins, VENOM, "Serpent", function() holdVenom(true) end)
    expect(find(shown, "poison: 5% of our damage (14 ripples); no bite ripples yet")).toBeTrue()
    expect(table.concat(shown, " | "):find("dps", 1, true)).toBeNil()
  end)

  it("Warmarch uses the Bard refrain's measured mix for a psychic boost", function()
    local ins = file(14)
    local row = ins.off.Magi[1]
    row.share = { Psychic = .1 }
    row.mix = { base = { n = 14, share = row.share }, ["flick paean/Psychic"] = { n = 2, share = { Psychic = .8 } } }
    ins.off = { Bard = { row } }
    local shown, _, parts = offer(ins, { ["Psychic boost"] = "Your psychic damage is increased by 15%." }, "Bard", function()
      ataxia.mnemosyne._heldBoons = function() return { Warmarch = true } end
    end)
    expect(find(shown, "psychic: 10% of our damage (14 ripples); with FLICK PAEAN 80% (2 ripples)")).toBeTrue()
    expect(parts["Psychic boost"]["+15% Psychic damage, 80% of the damage that we deal with FLICK PAEAN (2 ripples)"]).toBe(10)
  end)

  it("a switch with no matching records says so and invents no type gain", function()
    local ins = serpentMix()
    ins.off.Serpent[1].mix = nil -- an older insights file
    local shown, _, parts = offer(ins, VENOM, "Serpent", holdVenom)
    expect(find(shown, "poison: 5% of our damage (14 ripples); no bite ripples yet")).toBeTrue()
    expect(parts["Venom Mastery"]["+15% Poison damage"]).toBeNil()
    expect(table.concat(shown, " | "):find("dps", 1, true)).toBeNil()
    shown = offer(nil, VENOM, "Serpent", holdVenom)
    expect(table.concat(shown, " | "):find("no bite ripples yet", 1, true) ~= nil).toBeTrue()
  end)

  it("the offered switch is applied to all boosted types without mutating the insight", function()
    offer(serpentMix(), VENOM, "Serpent")
    local M = ataxia.mnemosyne
    local shares = M.dealtShares("Serpent", 17, {}, "Toxicologist")
    expect(shares.Poison).toBe(.92)
    expect(shares.Asphyxiation).toBe(.08)
    expect(ataxiaWades.offence("Serpent", 17, 10).share.Poison).toBe(.05)
    local rows = M.offenceRows({ name = "Toxicologist", desc = "Your asphyxiation damage is increased by 15%." },
      { held = {}, ripple = 17 }, "Serpent")
    expect(table.concat(rows, " | "):find("with BITE 8% (2 ripples)", 1, true) ~= nil).toBeTrue()
  end)

  local function liveBite()
    local M = ataxia.mnemosyne
    M._heldBoons = function() return {} end
    ataxiaWades.onStart(false)
    ataxiaWades.onRipple(1); ataxiaWades.onGo("Rats!")
    hit("Damage dealt: 95 (asphyxiation)."); hit("Balance used: 1.90s.")
    hit("Damage dealt: 5 (poison)."); prompt()
    clock = clock + 10; ataxiaWades.onScreen()
    holdVenom()
    ataxiaWades.onRipple(2); ataxiaWades.onGo("Rats!")
    hit("Damage dealt: 80 (poison)."); hit("Balance used: 1.90s.")
    hit("Damage dealt: 12 (poison)."); hit("Damage dealt: 8 (asphyxiation)."); prompt()
    clock = clock + 10; ataxiaWades.onScreen()
  end

  it("this wade's completed recorder rows beat stale history and work without insights", function()
    for _, ins in ipairs({ serpentMix(), false }) do
      local shown, _, parts = offer(ins or nil, VENOM, "Serpent", liveBite)
      expect(find(shown, "poison: 5% of our damage (1 ripples); with BITE 92% (1 ripples)")).toBeTrue()
      expect(parts["Venom Mastery"]["+15% Poison damage, 92% of the damage that we deal with BITE (1 ripples)"]).toBe(11)
      expect(table.concat(shown, " | "):find("+14% dps", 1, true) ~= nil).toBeTrue()
    end
    expect(ataxiaTemp.wadeLog.mixRows ~= nil).toBeTrue()
    ataxiaWades.onStart(true) -- a pause keeps the same run's rows
    expect(#ataxiaTemp.wadeLog.mixRows).toBe(2)
    ataxiaWades.onStart(false)
    expect(#ataxiaTemp.wadeLog.mixRows).toBe(0)
    local shares, info = ataxia.mnemosyne.dealtShares("Serpent", 17, { Toxicologist = true })
    expect(shares).toBeNil()
    expect(info.reason).toBe("no bite ripples yet")
  end)

  it("live mixes reject partial and uncounted damage and never borrow another class", function()
    local M = world()
    gmcp.Char.Status.class = "Serpent"
    dofile(SCR .. "mnemosyne/014_Boon_Advisor.lua")
    holdVenom()
    -- No GO!: this is a partial ripple and cannot supply a measured mix.
    ataxiaWades.onStart(false); ataxiaWades.onRipple(1)
    ataxiaTemp.wadeLog.between = false
    hit("Damage dealt: 100 (poison)."); hit("Balance used: 1.90s."); prompt()
    clock = clock + 10; ataxiaWades.onScreen()
    expect(M.dealtShares("Serpent", 17, { Toxicologist = true })).toBeNil()
    -- A complete ripple without cost lines also supplies no mix.
    ataxiaWades.onRipple(2); ataxiaWades.onGo("Rats!")
    hit("Damage dealt: 100 (poison)."); prompt()
    clock = clock + 10; ataxiaWades.onScreen()
    expect(M.dealtShares("Serpent", 17, { Toxicologist = true })).toBeNil()
    liveBite()
    expect(M.dealtShares("Magi", 17, { Toxicologist = true })).toBeNil()
    ataxiaWades.onEnd()
    expect(#ataxiaTemp.wadeLog.mixRows).toBe(0)
  end)

  it("Forgeweaver shows the current class's model and range without changing its score", function()
    local desc = { Forgeweaver = "You may wear any armour regardless of class, but you lose 10% magic resistance." }
    local ins = { armour = { Serpent = { { from = 1, n = 17, armour = "scale mail", measured = false,
      rows = { { now = { ["physical cutting"] = 0 }, shield = "none", change = -.31508 },
               { now = { ["physical cutting"] = .2 }, shield = "none", change = -.23815 },
               { now = { ["physical cutting"] = .51 }, shield = "none", change = .0052 } } } },
      Magi = { { from = 1, n = 112, armour = "cloth", measured = false,
        rows = { { now = { ["physical cutting"] = .2 }, shield = "kept", change = -.18 } } } } } }
    local shown, withScore = offer(ins, desc, "Serpent")
    expect(find(shown, "full plate: -24% damage taken if scale mail stops 20% (17 ripples)")).toBeTrue()
    expect(table.concat(shown, " | "):find("-32% to +1%", 1, true) ~= nil).toBeTrue()
    expect(table.concat(shown, " | "):find("NOT CAPTURED", 1, true) ~= nil).toBeTrue()
    local _, beforeScore = offer(nil, desc, "Serpent")
    expect(withScore.Forgeweaver).toBe(beforeScore.Forgeweaver)
    shown = offer(ins, desc, "Magi")
    expect(find(shown, "full plate: -18% damage taken if cloth stops 20% (112 ripples)")).toBeTrue()
    shown = offer(ins, desc, "Bard")
    expect(find(shown, "full plate: no recorded hits for Bard")).toBeTrue()
  end)

  it("Forgeweaver: a plate class, a null row, a captured armour with no cutting, no armour model", function()
    local desc = { Forgeweaver = "You may wear any armour regardless of class, but you lose 10% magic resistance." }
    local keepArmour = ataxia.armour
    local shown = offer({ off = {} }, desc, "Serpent")
    expect(find(shown, "full plate: no armour model yet (tools/wade_report.py writes it)")).toBeTrue()
    -- a JSON null in Mudlet is truthy userdata: `true` stands for it here (no table, no number)
    local ins = { armour = { Serpent = { { from = 1, n = 9, armour = true, measured = true,
      rows = { true, { now = true, change = -.5 }, { now = { ["physical cutting"] = .3 }, shield = "none", change = -.2 } } } } } }
    ins.armour.Serpent[1].measured = "null"
    shown = offer(ins, desc, "Serpent")
    expect(find(shown, "full plate: -20% damage taken if armour stops 30% (9 ripples)")).toBeTrue()
    expect(table.concat(shown, " | "):find("range: -20% to -20%", 1, true) ~= nil).toBeTrue()
    ins = { armour = { Serpent = { { from = 1, n = 9, armour = "scale mail", measured = true,
      rows = { { now = {}, shield = "none", change = -.31 } } } } } }
    shown = offer(ins, desc, "Serpent")
    expect(find(shown, "full plate: -31% damage taken from measured scale mail (9 ripples)")).toBeTrue()
    shown = offer(ins, desc, "Runewarden", function() ataxia.armour = { classArmourType = { Runewarden = "fullplate" } } end)
    ataxia.armour = keepArmour
    expect(find(shown, "full plate: you wear full plate already: only the 10% magic resistance is lost")).toBeTrue()
  end)

  it("with no switch held the share is the ripples without a switch, not the pooled share", function()
    local ins = serpentMix()
    ins.off.Serpent[1].share = { Poison = .66, Asphyxiation = .34 } -- pooled with the bite ripples
    offer(ins, VENOM, "Serpent")
    local shares = ataxia.mnemosyne.dealtShares("Serpent", 17, {})
    expect(shares.Poison).toBe(.05)
  end)

  it("a leave without a pause ends the wade's attack rows; a reload in an attack keeps that ripple out", function()
    local M = world()
    gmcp.Char.Status.class = "Serpent"
    dofile(SCR .. "mnemosyne/014_Boon_Advisor.lua")
    liveBite()
    expect(#ataxiaTemp.wadeLog.mixRows).toBe(2)
    ataxiaTemp.wadeLog.paused = nil
    ataxiaBasher.inMnemosyne = false
    ataxiaWades.leave()
    expect(#ataxiaTemp.wadeLog.mixRows).toBe(0)
    ataxiaBasher.inMnemosyne = true
    ataxiaWades.onStart(false); ataxiaWades.onRipple(1); ataxiaWades.onGo("Rats!")
    hit("Damage dealt: 95 (poison).")
    expect(ataxiaTemp.wadeLog.blk ~= nil).toBeTrue()
    dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    hit("Damage dealt: 5 (poison)."); hit("Balance used: 1.90s."); prompt()
    clock = clock + 10; ataxiaWades.onScreen()
    expect(#ataxiaTemp.wadeLog.mixRows).toBe(0)
  end)

  it("a proc boon whose line is only inferred says no count, though its trigger exists", function()
    -- kb/raw/live/evocation_water_boon_2026-11-29.txt row 3, verbatim (its text names no chance: M.procLike says no)
    local WATER = "Your elementalism flood ability now deals cold damage to all denizens in your location and afflicts them with clumsiness for 5 seconds. This can only occur once every 30 seconds."
    local shown = offer(file(45), { ["Evocation of Water"] = WATER })
    expect(find(shown, "Evocation of Water: no count (its proc line is not captured)")).toBeTrue()
    expect(ataxiaWades.procCounted("Evocation of Water")).toBeFalse()
    expect(ataxiaWades.procCounted("Evocation of Air")).toBeFalse()
  end)

  it("an Elemental Lord's rows come from its analysis key (002 M._charInfo: Earth Lord is Earth)", function()
    local ins = file(45)
    ins.off = { Earth = ins.off.Magi }                                  -- the wade log writes the class as M._charInfo gives it
    local shown = offer(ins, nil, "Earth Lord")
    expect(find(shown, "attacks a kill: 3.2 (45 ripples)")).toBeTrue()
  end)

  it("the two offence constants are not kept in the saved table", function()
    local M = world()
    M.OFFENCE_LEAST, M.OFFENCE_WIDTH = 10, 118                          -- a save of the unreleased first draft
    dofile(SCR .. "mnemosyne/011_Bonuses.lua")
    dofile(SCR .. "mnemosyne/014_Boon_Advisor.lua")
    expect(ataxia.mnemosyne.OFFENCE_LEAST).toBeNil()
    expect(ataxia.mnemosyne.OFFENCE_WIDTH).toBeNil()
  end)

  it("a boon with no boost (a JSON null, a userdata in Mudlet) gets no with-it row", function()
    -- The real text (010): "You take 20% reduced damage" is no boost to the ability. An analysis older than the review fix wrote
    -- "boost": null, and Mudlet's yajl gives a userdata for it, which is TRUE.
    local ins = file(45)
    ins.abil.Magi = { ["Bladed Reflexes"] = { text = "SHINDO: 2.0 uses a ripple while held (12)", share = 0.1, picks = { "shindo" },
                                              boost = newproxy(true) } }
    local shown = offer(ins, { ["Bladed Reflexes"] = "You take 20% reduced damage while your reflexes are augmented with Shin energy via your Shindo augment ability." })
    expect(find(shown, "SHINDO: 2.0 uses a ripple while held (12)")).toBeTrue()
    for _, t in ipairs(shown) do
      if t:find("^with it:") or t:find("^SHINDO: %d+%% of our damage") then error("a boost read from a null: " .. t, 0) end
    end
  end)

  it("keeps existing attack and proc rows alongside the new stat and pool measurements", function()
    local ins = file(45)
    ins.procs.Magi["Sharp Mind"] = "Sharp Mind: 40% of our attacks (45)"
    local shown = offer(ins, { ["Rose of Pain"] = "Your intelligence is increased by 3, and your equilibrium recovers 15% faster, but you suffer from permanent hallucinations, and your fire resistance is reduced by 20%.",
      ["Sharp Mind"] = "Critical strikes restore 5% of your mana." })
    expect(find(shown, "mana per point: not measured yet")).toBeTrue()
    expect(find(shown, "equilibrium: 95% of our attacks (45 ripples)")).toBeTrue()
    expect(find(shown, "Sharp Mind: 40% of our attacks (45)")).toBeTrue()
  end)

  it("Revel uses the existing proc insight even without offence data, and says no data yet otherwise", function()
    local boon = "Revel in Slaughter"
    local desc = { [boon] = "When you slay a denizen, a random affliction will be cured." }
    local line = "cured 3 of 12 afflictions landed (25%) in 2 ripples"
    local ins = { procs = { Magi = { [boon] = "Revel in Slaughter: 1.50 cures per ripple held (2)\n" .. line
      .. "\nlethargy: 50% of ripples (2); 2 cures\nRevel lines with no paired cure: 1 of 4" } } }
    local shown = offer(ins, desc)
    expect(find(shown, line)).toBeTrue()
    expect(find(shown, "lethargy: 50% of ripples (2); 2 cures")).toBeTrue()
    expect(find(shown, "Revel lines with no paired cure: 1 of 4")).toBeTrue()
    for _, data in ipairs({ {}, { off = {} }, { procs = { Bard = ins.procs.Magi } } }) do
      expect(find(offer(data, desc), boon .. ": no data yet")).toBeTrue()
    end
    expect(find(offer(nil, desc), boon .. ": no data yet")).toBeTrue()
  end)

  it("the readers take the deepest row with enough ripples, any case of the class, and refuse a bad file", function()
    world()
    files["/home/levi/wades/insights.json"] = "{}"
    json = { off = { magi = { { from = 1, n = 45 }, { from = 21, n = 12 }, { from = 31, n = 4 } } }, abil = { Magi = { X = { text = 7 } } },
             procs = { MAGI = { Legacy = "fired" } } }
    local row, all = ataxiaWades.offence("Magi", 35, 10)
    expect(row.from).toBe(21)
    expect(all).toBe(45)
    row, all = ataxiaWades.offence("Magi", 15, 10)
    expect(row.from).toBe(1)
    row, all = ataxiaWades.offence("Magi", 35, 50)
    expect(row).toBeNil()
    expect(all).toBe(45)
    expect(ataxiaWades.offence("Bard", 35, 10)).toBeNil()
    expect(ataxiaWades.ability("Magi", "X")).toBeNil()          -- a text that is no string
    expect(ataxiaWades.procLine("magi", "Legacy")).toBe("fired")
    expect(ataxiaWades.procLine("magi", "Sharp Mind")).toBeNil()
  end)
end)

describe("Revel in Slaughter cure records", function()
  local LINE = "Slaughter drives impurity from your body."
  local function start()
    world()
    ataxiaWades.onRipple(1)
    ataxiaWades.onGo()
  end
  local function remove(names)
    gmcp.Char.Afflictions = { Remove = names }
    raiseEvent("gmcp.Char.Afflictions.Remove")
  end
  local function counts(lines, cured, none)
    local r = assert(ataxiaTemp.wadeLog.rip.revel, "no Revel record")
    expect(r.lines).toBe(lines); expect(r.cured).toBe(cured); expect(r.none).toBe(none)
    return r
  end

  it("pairs a preceding GMCP remove and writes its affliction in the rip JSON", function()
    start(); remove({ "Lethargy" }); wait(0.1); feed(LINE)
    expect(counts(1, 1, 0).affs.lethargy).toBe(1)
    ataxiaWades.onScreen()
    expect(rows("rip")[1]:find('"revel":{"affs":{"lethargy":1},"cured":1,"lines":1,"none":0}', 1, true) ~= nil).toBeTrue()
  end)

  it("a line with no remove records none, and the trigger matches only the whole line", function()
    start(); feed("prefix " .. LINE); feed(LINE .. " extra"); feed(LINE:sub(1, -2))
    counts(0, 0, 0)
    feed(LINE); counts(1, 0, 1)
  end)

  it("two removes before two lines in one packet pair oldest first, once each", function()
    start(); remove({ "lethargy", "asthma" }); feed(LINE)
    local r = counts(1, 1, 0)
    expect(r.affs.lethargy).toBe(1); expect(r.affs.asthma).toBeNil()
    feed(LINE); expect(counts(2, 2, 0).affs.asthma).toBe(1)
    feed(LINE); counts(3, 2, 1)
  end)

  it("repeated removes of the same name are separate events", function()
    start(); remove({ "lethargy" }); remove({ "lethargy" }); feed(LINE .. "\n" .. LINE)
    expect(counts(2, 2, 0).affs.lethargy).toBe(2)
  end)

  it("uses lostAff's real shared normaliser for a stacked affliction", function()
    start()
    local register = registerAnonymousEventHandler
    registerAnonymousEventHandler = function() return 0 end -- load 004's helper without attaching its combat handlers
    local loaded, why = pcall(dofile, SCR .. "004_Aff_gains_losses.lua")
    registerAnonymousEventHandler = register
    assert(loaded, why)
    remove({ "Burning (3)" }); feed(LINE)
    local r = counts(1, 1, 0)
    expect(r.affs.burning).toBe(1); expect(r.affs["burning (3)"]).toBeNil()
  end)

  it("a remove a second before the line is too old, and the 0.25 second boundary is inclusive", function()
    start(); remove({ "asthma" }); wait(1); feed(LINE); counts(1, 0, 1)
    wait(1) -- past the window in which that line waits for a later remove
    remove({ "lethargy" }); wait(0.25); feed(LINE)
    expect(counts(2, 1, 1).affs.lethargy).toBe(1)
    remove({ "asthma" }); wait(0.251); feed(LINE); counts(3, 1, 2)
  end)

  it("pairs a remove that comes after the text within 0.25 s, and not one 0.3 s later", function()
    start(); feed(LINE); remove({ "asthma" })
    expect(counts(1, 1, 0).affs.asthma).toBe(1)
    feed(LINE); wait(0.3); remove({ "lethargy" })
    local r = counts(2, 1, 1)
    expect(r.affs.lethargy).toBeNil()
  end)

  it("nothing outside a run or at the boon screen leaks into the next ripple", function()
    world(); ataxiaBasher.inMnemosyne = false
    remove({ "asthma" }); feed(LINE)
    expect(ataxiaTemp.wadeLog.rip).toBeNil()
    ataxiaBasher.inMnemosyne = true; ataxiaWades.onGo(); feed(LINE); counts(1, 0, 1)
    remove({ "asthma" }); ataxiaWades.onScreen(); remove({ "lethargy" }); feed(LINE)
    expect(ataxiaTemp.wadeLog.rip).toBeNil()
    ataxiaWades.onGo(); feed(LINE); counts(1, 0, 1)
  end)

  it("reload replaces the remove handler and leaves the package trigger counting once", function()
    start(); remove({ "asthma" })
    dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    feed(LINE); counts(1, 0, 1) -- a reload clears pending pairs
    remove({ "lethargy" }); feed(LINE .. "\n" .. LINE)
    expect(counts(3, 1, 2).affs.lethargy).toBe(1)
    local n = 0
    for _, h in ipairs(handlers) do if h.ev == "gmcp.Char.Afflictions.Remove" then n = n + 1 end end
    expect(n).toBe(1)
  end)

  it("a remove or line on a fresh boon screen never creates a ripple", function()
    world()
    expect(ataxiaTemp.wadeLog.between).toBeNil()
    remove({ "asthma" })
    expect(ataxiaTemp.wadeLog.rip).toBeNil()
    world(); feed(LINE)
    expect(ataxiaTemp.wadeLog.rip).toBeNil()
  end)

  it("neither order counts while between ripples or outside the tower", function()
    for _, gate in ipairs({ "between", "outside" }) do
      start()
      if gate == "between" then ataxiaTemp.wadeLog.between = true else ataxiaBasher.inMnemosyne = false end
      remove({ "asthma" }); feed(LINE); remove({ "lethargy" })
      counts(0, 0, 0)
      expect(ataxiaTemp.wadeLog.revelRemoves).toBeNil()
      expect(ataxiaTemp.wadeLog.revelOpen).toBeNil()
    end
  end)

  it("prunes stale open lines and pairs after the 34th line", function()
    start()
    for _ = 1, 33 do feed(LINE); wait(1) end
    feed(LINE); wait(0.01); remove({ "asthma" })
    expect(counts(34, 1, 33).affs.asthma).toBe(1)
    expect(#ataxiaTemp.wadeLog.revelOpen).toBe(0)
  end)

  it("drops the oldest open line at capacity while keeping fresh lines", function()
    start()
    for _ = 1, 33 do feed(LINE); wait(0.001) end
    local open = ataxiaTemp.wadeLog.revelOpen
    expect(#open).toBe(32) -- REVEL_KEEP in 020
    expect(open[1] > 1000).toBeTrue()
    expect(open[#open] > 1000.03).toBeTrue()
    feed(LINE); remove({ "asthma" })
    expect(counts(34, 1, 33).affs.asthma).toBe(1)
  end)

  it("excluded defence names never pair in either order", function()
    for _, name in ipairs({ "Blindness", "deafness", "insomnia", "deathsickness" }) do
      start(); remove({ name }); feed(LINE); counts(1, 0, 1)
      start(); feed(LINE); remove({ name }); counts(1, 0, 1)
    end
  end)

  it("a backward clock step does not pair a future line", function()
    start(); feed(LINE); clock = clock - 1; remove({ "asthma" })
    counts(1, 0, 1)
    expect(#ataxiaTemp.wadeLog.revelOpen).toBe(1)
  end)

  it("reverse pairing includes the window boundary but excludes older lines", function()
    start(); feed(LINE); wait(0.25); remove({ "asthma" })
    expect(counts(1, 1, 0).affs.asthma).toBe(1)
    feed(LINE); wait(0.251); remove({ "lethargy" }); counts(2, 1, 1)
  end)

  it("the now fallback still pairs and marks every removed affliction off", function()
    start()
    local s = ataxiaTemp.wadeLog
    s.aff.asthma, s.aff.lethargy = clock, clock
    local epoch, wall = getEpoch, os.time
    getEpoch, os.time = nil, function() return clock end
    local ran, why = pcall(function() feed(LINE); remove({ "asthma", "lethargy" }); feed(LINE) end)
    getEpoch, os.time = epoch, wall
    assert(ran, why)
    expect(s.faults).toBeNil()
    counts(2, 2, 0)
    expect(s.aff.asthma).toBeNil(); expect(s.aff.lethargy).toBeNil()
  end)

  it("multi-name removes mark each affliction off and pair once in both orders", function()
    for _, reverse in ipairs({ false, true }) do
      start()
      for _, name in ipairs({ "asthma", "lethargy", "burning (2)" }) do
        gmcp.Char.Afflictions = { Add = { name = name } }
        raiseEvent("gmcp.Char.Afflictions.Add")
      end
      wait(0.1)
      if reverse then feed(LINE) end
      remove({ "asthma", "lethargy", "burning (2)" })
      local s = ataxiaTemp.wadeLog
      for _, name in ipairs({ "asthma", "lethargy", "burning" }) do
        expect(s.aff[name]).toBeNil()
        expect(s.rip.aff[name][3] > 0).toBeTrue()
      end
      expect(s.restack.burning).toBe(clock)
      if not reverse then feed(LINE) end
      expect(counts(1, 1, 0).affs.asthma).toBe(1)
      feed(LINE .. "\n" .. LINE)
      local r = counts(3, 3, 0)
      expect(r.affs.lethargy).toBe(1); expect(r.affs.burning).toBe(1)
      feed(LINE); counts(4, 3, 1)
    end
  end)

  it("reload clears open lines before later removes", function()
    start(); feed(LINE)
    expect(#ataxiaTemp.wadeLog.revelOpen).toBe(1)
    dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    expect(ataxiaTemp.wadeLog.revelOpen).toBeNil()
    remove({ "asthma" }); counts(1, 0, 1)
    feed(LINE); expect(counts(2, 1, 1).affs.asthma).toBe(1)
  end)

  it("wadelog revel on: one timed line per remove and per Revel line; off: none, and the counts are the same", function()
    local savedDebug, savedTemp = leviDebug, ataxiaTemp and ataxiaTemp.revelEcho
    local ran, why = pcall(function()
      local shown = {}
      leviDebug = function(tag, text) shown[#shown + 1] = tag .. "|" .. text end
      start()
      echoes = {}
      ataxiaWades.command("revel on")
      expect(ataxiaTemp.revelEcho).toBe(true)
      expect(tostring(echoes[#echoes]):find("Revel pairing lines are on", 1, true) ~= nil).toBeTrue()
      remove({ "Lethargy" }); wait(0.1); feed(LINE); feed(LINE); wait(0.05); remove({ "asthma" })
      counts(2, 2, 0)
      local all = table.concat(shown, "\n")
      expect(all:find("wade|Revel %d%d:%d%d:%d%d%.%d%d%d remove lethargy: no line waiting; kept 0.25 s for one") ~= nil).toBeTrue()
      expect(all:find("line: paired with remove lethargy 0.100 s before", 1, true) ~= nil).toBeTrue()
      expect(all:find("line: no remove in the last 0.25 s; waiting 0.25 s for one", 1, true) ~= nil).toBeTrue()
      expect(all:find("remove asthma: paired with the line 0.050 s before", 1, true) ~= nil).toBeTrue()
      expect(#shown).toBe(4)
      -- with no leviDebug the line goes through ataxiaEcho
      leviDebug = nil
      echoes = {}
      remove({ "prone" })
      expect(tostring(echoes[#echoes]):find("Revel %d%d:%d%d:%d%d%.%d%d%d remove prone: no line waiting") ~= nil).toBeTrue()
      leviDebug = function(tag, text) shown[#shown + 1] = tag .. "|" .. text end
      start()
      ataxiaTemp.revelEcho = true
      echoes = {}
      ataxiaWades.command("revel off")
      expect(ataxiaTemp.revelEcho).toBeNil()
      expect(tostring(echoes[#echoes]):find("Revel pairing lines are off", 1, true) ~= nil).toBeTrue()
      shown = {}
      remove({ "Lethargy" }); feed(LINE)
      counts(1, 1, 0)
      expect(#shown).toBe(0)
    end)
    leviDebug = savedDebug
    if ataxiaTemp then ataxiaTemp.revelEcho = savedTemp end
    assert(ran, why)
  end)

  it("uses the guarded package entry without a temporary Revel trigger", function()
    start()
    expect(type(ataxiaWades.onRevel)).toBe("function")
    for _, trigger in ipairs(temps) do expect(trigger.exact == LINE and trigger.fn ~= nil).toBeFalse() end
    ataxia.settings.wadelog.on = false
    local result, why = ataxiaWades.onRevel()
    expect(result).toBeNil(); expect(why).toBe("recorder off")
    feed(LINE); counts(0, 0, 0)
  end)

  it("does not backfill a ripple that began before this counter or count with the recorder off", function()
    start(); ataxiaTemp.wadeLog.rip.revel = nil
    dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    remove({ "asthma" }); feed(LINE); ataxiaWades.onScreen()
    expect(rows("rip")[1]:find('"revel"', 1, true)).toBeNil()
    start(); ataxia.settings.wadelog.on = false; remove({ "asthma" }); feed(LINE)
    counts(0, 0, 0)
  end)
end)

describe("tagged boon lines", function()
  local cases = {
    { "Master of Harmony", "133_Master_Of_Harmony", "Your victory conjures a shell of absolute serenity about your body." },
    { "Tireless", "134_Tireless", "Your kill infuses your bones with vigour and vitality, your mind and body refreshed for the next hunt." },
    { "Expansive Mind", "135_Expansive_Mind", "Your triumph instills you with greater reserves of mana." },
    { "Bodybuilder", "136_Bodybuilder", "Your triumph instills you with greater reserves of health." },
    { "Rage-Fuelled", "137_Rage_Fuelled", "Triumph suffuses you with incredible rage." },
    { "Shattered Glass", "138_Shattered_Glass", "A magical shield springs up around you in the wake of your triumph." },
    { "Dulled Senses", "139_Dulled_Senses", "You simply ignore the blow, dulled to the pain as you are." },
    { "Miracle", "140_Miracle", "As if by miracle, you lift another affliction from yourself." },
    { "Ankh's Blessing", "141_Ankhs_Blessing", "A pleasant warmth fills your belly as your vitality increases significantly." },
  }
  local function start(boon)
    world()
    ataxia.mnemosyne._heldBoons = function() return { [boon] = true } end
    ataxiaWades.onStart(false); ataxiaWades.onRipple(1); ataxiaWades.onGo("Rats!")
    return ataxiaTemp.wadeLog.rip
  end
  local function fire(row, suffix)
    local path = TRG .. "mnemosyne/" .. row[2] .. ".lua"
    local pats = TL.patterns(path)
    expect(#pats).toBe(1); expect(pats[1].type).toBe(3)
    local ln = row[3] .. (suffix or "")
    local m = TL.captures(pats, ln)
    if m then line, matches = ln, m; dofile(path) end
    return m
  end

  it("every new exact trigger counts each line without an attack or a cost line, in every class", function()
    for _, class in ipairs({ "Magi", "Runewarden" }) do
      for _, row in ipairs(cases) do
        local r = start(row[1]); gmcp.Char.Status.class = class
        expect(ataxiaWades.BOON_LINES[row[1]] ~= nil).toBeTrue()
        expect(fire(row) ~= nil).toBeTrue(); fire(row)
        expect(r.out.procs[row[1]]).toBe(2)
        expect(fire(row, " extra")).toBeNil()
        expect(r.out.procs[row[1]]).toBe(2)
        wait(1); ataxiaWades.onScreen()
        expect(has(rows("rip")[1], '"' .. row[1] .. '":2')).toBeTrue()
      end
    end
  end)

  it("new lines need the boon held, an active counted ripple and an enabled recorder", function()
    for _, row in ipairs(cases) do
      local r = start("another boon"); fire(row)
      expect(r.out.procs[row[1]]).toBeNil()
      r = start(row[1]); ataxia.settings.wadelog.on = false; fire(row)
      expect(r.out.procs[row[1]]).toBe(0)
      ataxia.settings.wadelog.on = true; ataxiaWades.onScreen(); fire(row)
      expect(r.out.procs[row[1]]).toBe(0)
      expect(ataxiaTemp.wadeLog.rip).toBeNil()
      r = start(row[1]); ataxiaBasher.inMnemosyne = false; fire(row)
      expect(r.out.procs[row[1]]).toBe(0)
      ataxiaTemp.wadeLog.leaving = true; fire(row)
      local result, reason = ataxiaWades.onProc(row[1])
      expect(result).toBeNil(); expect(reason).toBe("outside tower")
      expect(r.out.procs[row[1]]).toBe(0)
      r = start(row[1]); r.out.procs[row[1]] = nil; fire(row)
      expect(r.out.procs[row[1]]).toBeNil()
    end
    local _, reason = ataxiaWades.onProc("not in the table")
    expect(reason).toBe("unknown boon line")
  end)

  it("Ankh is probable only from GO through five seconds, never from an inferred ripple start", function()
    local row = cases[9]
    local r = start(row[1]); fire(row)
    wait(5); fire(row); expect(r.out.procs[row[1]]).toBe(2)
    wait(0.001); fire(row); expect(r.out.procs[row[1]]).toBe(2)
    ataxiaWades.onGo("More rats!"); fire(row); expect(r.out.procs[row[1]]).toBe(3)
    r.goAt = nil; fire(row); expect(r.out.procs[row[1]]).toBe(3)
    r.goAt = clock + 1; fire(row); expect(r.out.procs[row[1]]).toBe(3)
  end)

  it("retains tagged counts when damage has no cost line", function()
    local row = cases[1]
    start(row[1]); fire(row)
    ataxiaWades.onDealt(100, "cold"); ataxiaWades.closePrompt()
    wait(1); ataxiaWades.onScreen()
    expect(has(rows("rip")[1], '"Master of Harmony":1')).toBeTrue()
    expect(#(ataxiaTemp.wadeLog.mixRows or {})).toBe(0)
  end)

  it("Rage-Fuelled banks its charge from its own line even with recording off", function()
    local row = cases[5]
    start(row[1]); mnemRageFuelled = true
    ataxia.settings.wadelog.on = false
    fire(row); expect(ataxiaTemp.brFreeCharge).toBeTrue()
    ataxiaTemp.brFreeCharge = nil
    mnemRageFuelled = false; fire(row)
    expect(mnemRageFuelled).toBeTrue(); expect(ataxiaTemp.brFreeCharge).toBeTrue()
    ataxiaTemp.brFreeCharge = nil
    mnemRageFuelled = nil; fire(row)
    expect(mnemRageFuelled).toBeTrue(); expect(ataxiaTemp.brFreeCharge).toBeTrue()
    ataxiaTemp.brFreeCharge = nil
    mnemRageFuelled = true; ataxiaBasher.inMnemosyne = false
    fire(row); expect(ataxiaTemp.brFreeCharge).toBeNil()
    mnemRageFuelled = nil
  end)

  it("a slain line cannot rearm a Rage-Fuelled charge that has been spent", function()
    local row = cases[5]
    start(row[1]); mnemRageFuelled = true
    fire(row); expect(ataxiaTemp.brFreeCharge).toBeTrue()
    ataxiaTemp.brFreeCharge = nil -- the existing battlerage consumer spent it
    target = 123; ataxiaBasher.enabled = true; ataxiaBasher.manual = true; bashStats.slain = 0
    local oldEcho, oldContains, oldAdd = bashConsoleEcho, table.contains, ataxiaBasher_addmob
    local oldIsClass = ataxia_isClass -- other slain-line scripts ask the class (class_things/005)
    ataxia_isClass = function() return false end
    bashConsoleEcho = function() end
    ataxiaBasher_addmob = function() end
    table.contains = function(items, value)
      for _, item in pairs(items) do if item == value then return true end end
      return false
    end
    local ran, why = pcall(feed, "You have slain a rat, retrieving the corpse.")
    bashConsoleEcho, table.contains, ataxiaBasher_addmob = oldEcho, oldContains, oldAdd
    ataxia_isClass = oldIsClass
    assert(ran, why)
    expect(ataxiaTemp.brFreeCharge).toBeNil()
    mnemRageFuelled = nil
  end)

  it("uncaptured legacy lines are tagged but refused with a reason", function()
    start("Timequake")
    for _, boon in ipairs({ "Timequake", "Necrotic Aura", "Full Mettle Alchemist" }) do
      expect(ataxiaWades.BOON_LINES[boon] ~= nil).toBeTrue()
      local result, reason = ataxiaWades.onProc(boon)
      expect(result).toBeNil(); expect(reason).toBe("boon line is uncaptured")
      expect(ataxiaWades.procCounted(boon)).toBeFalse()
    end
  end)
end)

describe("wade resource pools and confirmed claim measurements", function()
  local function start(mp, wp, ep)
    world()
    local v = gmcp.Char.Vitals
    v.mp, v.maxmp, v.wp, v.maxwp, v.ep, v.maxep = mp or 100, 100, wp or 100, 100, ep or 100, 100
    ataxiaWades.onStart(false); ataxiaWades.onRipple(1); ataxiaWades.onGo("Rats!")
    return v, ataxiaTemp.wadeLog.rip
  end

  it("VR1 rejects intervening sends and confirmations even across a vitals packet", function()
    local v = start()
    local M = ataxia.mnemosyne
    ataxiaWades.onScreen()
    M.run.lastOffered = { "Indomitable", "Elder Wisdom" }
    M.onBoonClaim("Indomitable"); wait(0.1); M.onBoonClaim("Elder Wisdom")
    M.onBoonClaimConfirmed(); v.maxhp = "6200"; raiseEvent("gmcp.Char.Vitals")
    wait(0.1); M.onBoonClaimConfirmed(); v.maxmp = "120"; raiseEvent("gmcp.Char.Vitals")
    local samples = rows("claim_pools")
    expect(#samples).toBe(2)
    for _, row in ipairs(samples) do expect(has(row, '"reason":"overlapping claims"')).toBeTrue() end
    -- A send alone invalidates an already confirmed claim waiting for its after-snapshot.
    M.onBoonClaim("Indomitable"); M.onBoonClaimConfirmed()
    M.onBoonClaim("Elder Wisdom"); raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[3], '"reason":"overlapping claims"')).toBeTrue()
    M.onBoonClaimRefused()
    -- An isolated claim still measures string-valued GMCP maxima.
    M.onBoonClaim("Indomitable"); M.onBoonClaimConfirmed()
    v.maxhp = "6400"; raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[4], '"reason"')).toBeFalse()
    expect(has(rows("claim_pools")[4], '"maxhp":6400')).toBeTrue()
  end)

  it("VR2 clears every claim boundary and rejects vitals during the leave grace period", function()
    for _, action in ipairs({ "onStart", "onEnd", "onPause", "leave", "rearm", "reload" }) do
      local v = start()
      local M = ataxia.mnemosyne
      ataxiaWades.onScreen(); ataxiaWades.onPrompt()
      M.run.lastOffered = { "Indomitable", "Elder Wisdom" }
      M.onBoonClaim("Indomitable"); M.onBoonClaimConfirmed(); M.onBoonClaim("Elder Wisdom")
      local s = ataxiaTemp.wadeLog
      if action == "reload" then dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
      elseif action == "rearm" then s.dead = "test faults"; ataxiaWades.command("on")
      elseif action == "leave" then ataxiaBasher.inMnemosyne = false; ataxiaWades.leave()
      else ataxiaWades[action](false) end
      for _, key in ipairs({ "poolClaims", "claimRequests", "pending", "pendingMax", "pendingMaxAt",
        "promptMax", "promptMaxAt", "promptClass", "killPools" }) do
        assert(s[key] == nil, action .. " left " .. key)
      end
      local samples = rows("claim_pools")
      expect(#samples).toBe(1); expect(has(samples[1], '"reason"')).toBeTrue()
      ataxiaBasher.inMnemosyne = false; v.maxhp = "9000"; raiseEvent("gmcp.Char.Vitals")
      expect(#rows("claim_pools")).toBe(#samples)
    end
    start(); ataxiaWades.onClaim("Indomitable"); ataxiaWades.onClaimed()
    ataxiaBasher.inMnemosyne = false; ataxiaWades.onLeft()
    raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[1], '"reason":"outside tower"')).toBeTrue()
    expect(has(rows("claim_pools")[1], '"after":{}')).toBeTrue()
  end)

  it("VR3 discards refusals, trims sends, uses FIFO identity and never borrows a prompt", function()
    start()
    local M = ataxia.mnemosyne
    ataxiaWades.onScreen(); M.run.lastOffered = { "Indomitable" }
    M.onBoonClaim("   ")
    expect(#(ataxiaTemp.wadeLog.claimRequests or {})).toBe(0)
    M.onBoonClaim(" indom "); M.onBoonClaimRefused()
    expect(#(ataxiaTemp.wadeLog.claimRequests or {})).toBe(0)
    ataxiaWades.onGo("Rats!")
    expect(#rows("claim")).toBe(0)
    ataxiaWades.onPrompt(); M.onBoonClaimConfirmed(); raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[1], '"reason"')).toBeTrue()
    expect(has(rows("claim_pools")[1], '"before":{}')).toBeTrue()
    -- Different offer arrays cannot change the send's name or cause a prompt fallback.
    ataxiaWades.onOffer({ { name = "Elder Wisdom" } })
    M.onBoonClaim(" indom "); M.onBoonClaimConfirmed(); raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[2], '"b":"Indomitable"')).toBeTrue()
    expect(has(rows("claim_pools")[2], '"reason"')).toBeFalse()
    -- Two identical names at the same epoch must retain their own before-snapshot.
    M.onBoonClaim("Indomitable"); gmcp.Char.Vitals.maxhp = "6100"; M.onBoonClaim("Indomitable")
    M.onBoonClaimConfirmed(); raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[3], '"before":{"maxep":100,"maxhp":6000,')).toBeTrue()
    M.onBoonClaimConfirmed(); raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[4], '"before":{"maxep":100,"maxhp":6100,')).toBeTrue()
    M.onBoonClaim("Indomitable"); dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    ataxiaWades.onPrompt(); M.onBoonClaimConfirmed(); raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[5], '"reason"')).toBeTrue()
    expect(has(rows("claim_pools")[5], '"before":{}')).toBeTrue()
    -- A grant has no send of its own, even if a recent prompt exists.
    ataxiaWades.onGranted("Providence"); raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[6], '"reason"')).toBeTrue()
    expect(has(rows("claim_pools")[6], '"before":{}')).toBeTrue()
    M.onBoonClaim("Indomitable"); wait(M.CLAIM_CONFIRM_WINDOW + 0.2)
    expect(#(ataxiaTemp.wadeLog.claimRequests or {})).toBe(0)
    M.onBoonClaimConfirmed(); raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[7], '"reason"')).toBeTrue()
  end)

  it("records exact pool lows and only combat time below 90, including the closing interval", function()
    local v, r = start(100, 80, 90)
    wait(30); bashStats.combatTime = 12
    v.mp, v.wp, v.ep = 89.9, 100, 89
    raiseEvent("gmcp.Char.Vitals")
    wait(70); bashStats.combatTime = 15
    ataxiaWades.onScreen()
    local row = rows("rip")[1]
    expect(has(row, '"cbt":5')).toBeTrue()
    expect(has(row, '"mp":{"below90":3,"low":true,"min":89.9,"observed":5}')).toBeTrue()
    expect(has(row, '"wp":{"below90":2,"low":true,"min":80,"observed":5}')).toBeTrue()
    expect(has(row, '"ep":{"below90":3,"low":true,"min":89,"observed":5}')).toBeTrue()
  end)

  it("uses the previous prompt for kill estimates when GMCP precedes the kill text", function()
    local v, r = start(85, 99, 70)
    ataxiaWades.onPrompt()
    v.mp, v.wp, v.ep = 100, 100, 100
    raiseEvent("gmcp.Char.Vitals")
    ataxiaWades.onKill("a rat")
    expect(r.tireless.wp).toBe(1); expect(r.tireless.ep).toBe(2)
    expect(r.tireless.kills).toBe(1)
    expect(r.thirst.deficit).toBe(15)
    ataxiaWades.onPrompt(); ataxiaWades.onKill("a rat")
    expect(r.tireless.wp).toBe(1); expect(r.tireless.ep).toBe(2)
    expect(r.tireless.kills).toBe(2); expect(r.thirst.kills).toBe(2)
    ataxiaWades.onScreen()
    expect(has(rows("rip")[1], '"thirst":{"deficit":15,"kills":2}')).toBeTrue()
  end)

  it("does not turn missing or invalid vitals into full pools, even without health", function()
    local v, r = start()
    v.hp, v.wp, v.maxep, v.mp = nil, nil, 0, 80
    bashStats.combatTime = 11; raiseEvent("gmcp.Char.Vitals")
    ataxiaWades.onPrompt(); ataxiaWades.onKill("a rat")
    expect(r.tireless.wpKills).toBe(0); expect(r.tireless.epKills).toBe(0)
    expect(r.pools.mp.missing).toBeNil()
    expect(r.pools.wp.missing).toBeTrue(); expect(r.pools.ep.missing).toBeTrue()
    ataxiaWades.onScreen()
    local row = rows("rip")[1]
    expect(has(row, '"min":80')).toBeTrue()
    expect(has(row, '"missing":true')).toBeTrue()
  end)

  it("does not backfill old ripples, and marks combat clock resets as unknown time", function()
    local v, r = start(70)
    bashStats.combatTime = 15; raiseEvent("gmcp.Char.Vitals")
    bashStats.combatTime = 0; raiseEvent("gmcp.Char.Vitals")
    ataxiaWades.onScreen()
    expect(has(rows("rip")[1], '"missing":true')).toBeTrue()
    v, r = start(); r.pools, r.tireless, r.thirst = nil, nil, nil
    dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
    raiseEvent("gmcp.Char.Vitals"); ataxiaWades.onKill("a rat"); ataxiaWades.onScreen()
    expect(has(rows("rip")[1], '"pools"')).toBeFalse()
    expect(ataxiaTemp.wadeLog.faults).toBeNil()
  end)

  it("captures each confirmed claim at the next vitals, including a GMCP change before its line", function()
    local v = start()
    ataxiaWades.onScreen()
    ataxiaWades.onClaim("Indomitable")
    v.maxhp = 6200; raiseEvent("gmcp.Char.Vitals") -- updated before the confirmation text
    ataxiaWades.onClaimed()
    wait(0.5); raiseEvent("gmcp.Char.Vitals")
    local row = rows("claim_pools")[1]
    expect(has(row, '"b":"Indomitable"')).toBeTrue()
    expect(has(row, '"before":{"maxep":100,"maxhp":6000,"maxmp":100,"maxwp":100}')).toBeTrue()
    expect(has(row, '"after":{"maxep":100,"maxhp":6200,"maxmp":100,"maxwp":100}')).toBeTrue()
    expect(has(row, '"dt":0.5')).toBeTrue()
    expect(has(row, '"class":"Magi"')).toBeTrue()
    expect(has(row, '"reason"')).toBeFalse()
    ataxiaWades.onClaim("Elder Wisdom") -- sent but never confirmed
    wait(0.5); raiseEvent("gmcp.Char.Vitals")
    expect(#rows("claim_pools")).toBe(1)
  end)

  it("keeps late and overlapping claim snapshots with reasons, without measuring them", function()
    local v = start()
    ataxiaWades.onScreen()
    ataxiaWades.onClaim("Indomitable"); ataxiaWades.onClaimed()
    wait(2.01); v.maxhp = 7000; raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[1], '"reason":"next vitals outside 2 s"')).toBeTrue()
    ataxiaWades.onClaim("Indomitable"); ataxiaWades.onClaimed()
    ataxiaWades.onClaim("Snowflake"); ataxiaWades.onClaimed()
    raiseEvent("gmcp.Char.Vitals")
    expect(#rows("claim_pools")).toBe(3)
    expect(has(rows("claim_pools")[2], '"reason":"overlapping claims"')).toBeTrue()
    -- The second send follows the first confirmation. No other send/confirmation interrupts its own window.
    expect(has(rows("claim_pools")[3], '"reason"')).toBeFalse()
  end)

  it("names queued confirmations from the parser queue and does not attribute a refused claim", function()
    local v = start()
    local M = ataxia.mnemosyne
    ataxiaWades.onScreen()
    M.run.lastOffered = { "Indomitable", "Elder Wisdom" }
    ataxiaWades.onOffer({ { name = "Indomitable" }, { name = "Elder Wisdom" } })
    M.onBoonClaim("Indomitable"); wait(0.1); M.onBoonClaim("Elder Wisdom")
    M.onBoonClaimConfirmed(); M.onBoonClaimConfirmed()
    raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[1], '"b":"Indomitable"')).toBeTrue()
    expect(has(rows("claim_pools")[2], '"b":"Elder Wisdom"')).toBeTrue()
    M.onBoonClaim("Indomitable"); M.onBoonClaimRefused()
    wait(0.1); M.onBoonClaim("Elder Wisdom"); M.onBoonClaimConfirmed()
    raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[3], '"b":"Elder Wisdom"')).toBeTrue()
  end)

  it("does not turn a class change before confirmation into a stat boon gain", function()
    local v = start()
    ataxiaWades.onScreen(); ataxiaWades.onClaim("Indomitable")
    gmcp.Char.Status.class = "Serpent"; v.maxhp = 9000
    ataxiaWades.onClaimed(); raiseEvent("gmcp.Char.Vitals")
    expect(has(rows("claim_pools")[1], '"reason":"class changed"')).toBeTrue()
  end)
end)

end)
if not ok then
  it("wade log suite loads", function() error(err, 0) end)
end

-- Restore the shared Lua state.
io = realIo
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
