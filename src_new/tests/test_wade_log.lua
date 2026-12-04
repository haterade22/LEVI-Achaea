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
killTrigger = function(id) if temps[id] then temps[id].fn = nil end end
registerAnonymousEventHandler = function(ev, fn) handlers[#handlers + 1] = { ev = ev, fn = fn }; return #handlers end
killAnonymousEventHandler = function(id) handlers[id] = { ev = "", fn = function() end } end
raiseEvent = function(ev) for _, h in ipairs(handlers) do if h.ev == ev and type(h.fn) == "function" then h.fn(ev) end end end
getMudletHomeDir = function() return "/home/levi" end
ataxiaEcho = function(m) echoes[#echoes + 1] = tostring(m) end
cecho, echo, decho = function() end, function() end, function() end
for _, name in ipairs({ "fg", "bg", "selectString", "resetFormat", "deselect", "replace", "deleteLine", "moveCursor", "insertText" }) do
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
  "ataxiaBasher_berserkersEdgeRevert", "ataxia_isClass", "systemDefup" }) do _G[name] = nil end

local function world()
  clock, timers, temps, echoes, sent, files, buffer, handlers, opened, json = 1000, {}, {}, {}, {}, {}, {}, {}, {}, nil
  ataxia = { settings = {}, defences = {}, afflictions = {}, denizensHere = {}, vitals = {} }
  ataxiaTemp = {}
  ataxiaBasher = { inMnemosyne = true, enabled = false, targetList = {} }
  bashStats = { totalDamage = 5000, combatTime = 10 }
  ataxiaVersion = "9.9.9"
  ataxiaWades = nil
  target = nil
  gmcp = { Char = { Status = { class = "Magi", race = "Horkval", level = "101 (50.5%)", gold = "2000", name = "Leviticus" },
                    Vitals = { hp = "6000", maxhp = "6000", maxmp = "5000" } }, Room = { Info = { num = 1, name = "a dune" } } }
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
  "mnemosyne/123_Wade_Difficulty", "mnemosyne/124_Immunity_Stopped_It", "715_Got_Unknown_Aff", "038_Limb_Broken_L1", "highlighting/027_Parry_Success" }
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
      if t.fn and (t.pat == "^.*$" or (t.pat:find("received message", 1, true) and ln:find("^You just received message #%d+ from Achaea%.$"))) then t.fn() end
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
    expect(has(c[1], '"b":"Iron Throat"') and has(c[1], '"ok":false')).toBeTrue()
    expect(has(c[2], '"b":"Songstep"') and has(c[2], '"ok":true')).toBeTrue()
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
    gotUnknownAff, setBold = nil, nil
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
    files["/home/levi/wades/insights.json"], json, out = "{}", { boons = { Songstep = "20% fewer wades end" } }, {}
    clock = clock + 1000
    local okB, e2 = pcall(M.offerSummary, list)
    local full = table.concat(out)
    cecho = keep
    if not (okA and okB) then error(tostring(e1) .. " / " .. tostring(e2), 0) end
    local row = "\n      <cadet_blue>your wades: 20% fewer wades end<reset>"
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
    return { affn = n, affw = 3, affs = { confusion = { "came in 2 of 40 recorded ripples (5%), 9 times", 0.05 }, haemophilia = { "came in 8 of 40", 0.2 },
                                aeon = { "never came in 40 recorded ripples", 0 }, paralysis = { "came in 30 of 40", 0.75 } } }
  end

  it("rare counts less, common counts more, and the reason is on the screen", function()
    local by, out = score(tower(40))
    expect(by.Hyperfixate).toBe(2)     -- 8 x 0.25
    expect(by.Alacritous).toBe(2)
    expect(by.Plasmatic).toBe(8)
    expect(by.Lithe).toBe(12)          -- 8 x 1.5, and no more
    expect(by["Mind Palace"]).toBe(8)  -- "mental" is no affliction that the analysis can count
    expect(by.Plaguewalker).toBe(8)
    expect(has(out, "\n      <cadet_blue>your wades: confusion came in 2 of 40 recorded ripples (5%), 9 times<reset>")).toBeTrue()
    expect(has(out, "your wades: aeon never came in 40 recorded ripples")).toBeTrue()
    expect(has(out, "your wades: mental")).toBeFalse()
  end)

  it("with few ripples the count is shown and the score waits; with none nothing changes", function()
    local by, out = score(tower(29))
    expect(by.Hyperfixate).toBe(8)
    expect(has(out, "your wades: confusion came in 2 of 40")).toBeTrue()
    local two = tower(40)
    two.affw = 2                                             -- the ripples of two wades
    by, out = score(two)
    expect(by.Hyperfixate).toBe(8)
    expect(has(out, "your wades: confusion came in 2 of 40")).toBeTrue()
    two.affw = nil                                           -- a file older than v4.7.600
    by = score(two)
    expect(by.Hyperfixate).toBe(8)
    by, out = score(nil)
    expect(by.Hyperfixate).toBe(8)
    expect(has(out, "your wades:")).toBeFalse()
    by, out = score({ affn = "x", affs = "y" })
    expect(by.Hyperfixate).toBe(8)
    expect(has(out, "your wades:")).toBeFalse()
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
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 16% of our damage"]).toBe(32)   -- 66 x 0.16 / (1/3)
    expect(by["Battle-Scarred"]["+10% Physical resistance, 50% of our damage"]).toBe(15) -- x1.5
    expect(by["Shin Enhanced"]["+10% Fire resistance, 16% of our damage"]).toBe(5)
    expect(by["Shin Enhanced"]["+10% Cold resistance, 9% of our damage"]).toBe(3)       -- x0.27
    expect(by["Shin Enhanced"]["+10% Magical resistance, 1% of our damage"]).toBe(3)    -- x0.25, the least
    expect(by["Shin Enhanced"]["+10% Electric resistance"]).toBe(10)                    -- a type with no row keeps the weight
    expect(by["Rose of Pain"]["-20% Fire weakness, 16% of our damage"]).toBe(-14)        -- -20 x 1.5 x 0.48
    expect(has(out, "\n      <cadet_blue>your wades: fire was 16% of the damage from ripple 1 on<reset>")).toBeTrue()
    by = score({ dmg = { row(1, 46, 0.16, 3, 0.9) } }, 5)
    expect(by["Battle-Scarred"]["+10% Physical resistance, 90% of our damage"]).toBe(20) -- 2.7, and 2.0 is the most
  end)

  -- Live 2026-12-04, ripple 44: Arcane Will scored 48 with its physical loss charged as a flat 10, and
  -- the screen named only the magical side. The loss is a weakness, by our share, charged once.
  it("a resistance a boon takes away is a weakness by its share, shown and charged once (Arcane Will)", function()
    local by, out = score({ dmg = { row(1, 46, 0.16, 3, 0.43) } }, 44)
    expect(by["Arcane Will"]["-10% Physical weakness, 43% of our damage"]).toBe(-19)   -- -10 x 1.5 x 1.29
    expect(by["Arcane Will"]["costs 10% physical resistance"]).toBeNil()              -- not a second charge
    expect(by["Arcane Will"]["+25% Magical resistance, 1% of our damage"]).toBe(6)      -- 25 x 0.25, the least
    expect(has(out, "\n      <cadet_blue>your wades: physical was physical<reset>")).toBeTrue()
  end)

  it("deep in the wade the deeper row counts, once it has enough ripples; before it, never", function()
    local by, out = score(tower(46, 40), 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 4% of our damage"]).toBe(17)     -- 0.04 x 3 < 0.25
    expect(has(out, "your wades: fire was 4% of the damage from ripple 21 on")).toBeTrue()
    by = score(tower(46, 40), 5)
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 16% of our damage"]).toBe(32)   -- a boon taken at 5 pays from 5 on
    by = score({ dmg = { row(1, 46, 0.16, 3), row(21, 40, 0.04, 2) } }, 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 16% of our damage"]).toBe(32)   -- the deep row has two wades: the next one counts
    by, out = score(tower(46, 23), 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance, 16% of our damage"]).toBe(32)
    expect(has(out, "your wades: fire was 16% of the damage from ripple 1 on")).toBeTrue()
    expect(ataxiaWades.dmgShare("Fire", 0, 30, 3)).toBe("was 16% of the damage from ripple 1 on")
  end)

  it("with few ripples or few wades the share is shown and the score waits; with none or a broken file nothing changes", function()
    local by, out = score(tower(29, 5), 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance"]).toBe(66)
    expect(has(out, "your wades: fire was 4% of the damage from ripple 21 on")).toBeTrue()
    by, out = score(tower(46, 40, 2), 25)                  -- the ripples of two wades: two towers, not a sample
    expect(by["Corrupted Flesh"]["+66% Fire resistance"]).toBe(66)
    expect(has(out, "your wades: fire was 4% of the damage from ripple 21 on")).toBeTrue()
    by = score({ dmg = { { from = 1, n = 46, share = { Fire = 0.16 }, text = { Fire = "x" } } } }, 25)   -- a file older than v4.7.600
    expect(by["Corrupted Flesh"]["+66% Fire resistance"]).toBe(66)
    by, out = score(nil, 25)
    expect(by["Corrupted Flesh"]["+66% Fire resistance"]).toBe(66)
    expect(has(out, "your wades:")).toBeFalse()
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
    expect(by.Outlaw["immune to justice"]).toBe(8)
    expect(by.Demagogue["immune to disloyalty"]).toBe(8)
    expect(by.Demagogue["ends the permanent disloyalty of Outcast"]).toBe(nil)
    by = score(nil, 25)
    expect(by.Outlaw["immune to justice, guilt"]).toBe(16)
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
