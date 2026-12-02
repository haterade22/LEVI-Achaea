--- test_classlead_fixes.lua -- the first batch of fixes from the classlead database (v4.7.560)
--
-- Each block names the finding in kb/classleads/findings.json. The REAL scripts, trigger patterns and trigger
-- bodies run here. Every global this file changes is restored at the end (one shared Lua state).

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains, mockSend = table.contains, send

local LEVI = "src_new/scripts/levi_ataxia/levi/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local now, boxes, curing

local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return (s:gsub("\r\n", "\n")) end

-- Run a trigger file on one game row, as Mudlet does: its own patterns, then its body. False = no match.
local function row(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  if not m then return false end
  line, matches = text, m
  assert((loadstring or load)(read(TRIG .. file):match("%]%]%-%-\n(.*)$"), "=" .. file))()
  return true
end

-- The herb table is an inline script in _groups.yaml: a double-quoted YAML scalar, folded with "\" at the row ends.
local function herbTable()
  local s = read("src_new/scripts/_groups.yaml")
  local from = assert(s:find("Algedonic.whatcures\\\n", 1, true), "the whatcures table moved")
  local to = assert(s:find("Algedonic.mystack = ", from, true))
  s = s:sub(from, to - 1):gsub("\\\n%s*", ""):gsub("\n%s*", " "):gsub("\\n", "\n"):gsub('\\"', '"'):gsub("\\ ", " ")
  local env = { Algedonic = {} }
  local chunk = assert((loadstring or load)(s, "=whatcures"))
  if setfenv then setfenv(chunk, env) end
  chunk()
  return env.Algedonic.whatcures
end
local HERBS = herbTable()

local function vitals(hp, mp)
  gmcp.Char.Vitals = { hp = tostring(hp * 50), maxhp = "5000", mp = tostring(mp * 40), maxmp = "4000", bal = "1", eq = "1" }
end

local function fresh(facing, class, affs)
  mock.reset()
  send = mockSend
  now, boxes, curing = 1000, {}, {}
  target = "Murray"
  ataxia = { settings = { separator = ";" }, playersHere = {}, afflictions = affs or {}, defences = {},
             vitals = { bal = true, eq = true, bleed = 0 }, curingprio = {}, prioritySwaps = {} }
  ataxiaTemp = { class = class or "Blademaster" }
  ataxiaBasher, ataxiaDanger, classDetect, zgui = { enabled = false }, nil, nil, nil
  gmcp = { Char = { Vitals = {}, Status = { class = class or "Blademaster" } } }
  deleteLine = function() end
  vitals(100, 100)
  tAffs, matches, line = {}, {}, ""
  getEpoch = function() return now end
  cecho, ataxiaEcho = function() end, function() end
  ataxia_boxEcho = function(s) boxes[#boxes + 1] = s end
  registerAnonymousEventHandler = function() return 1 end
  killAnonymousEventHandler = function() end
  table.contains = table.contains or function(t, v)
    for _, x in pairs(t) do if x == v then return true end end
    return false
  end
  affed = function(a) return ataxia.afflictions[a] end
  Algedonic = { whatcures = HERBS }
  dofile(LEVI .. "levi_scripts/algedonic_defense_1.0/001_Anti_Priorities.lua")
  dofile(LEVI .. "ataxia/can(x)/003_Lock_breakers.lua")
  ataxia_facingClass = function() return facing end
  ataxia_targetClass = function() return (facing or ""):lower() end
  ataxia_tryVultureTalon = function() end
  -- The game answers a sip order with a row, and trigger 720 writes the setting from it.
  ataxia_sendCuringPriority = function(cmd)
    curing[#curing + 1] = cmd
    local first = cmd:match("^curing priority (%a+)$")
    if first then row("720_Health_Mana_Prio.lua", "Curing will now prioritise " .. first .. " over " .. (first == "mana" and "health" or "mana") .. ".") end
    return "sent"
  end
  Algedonic.mystack = {}
  for aff in pairs(ataxia.afflictions) do Algedonic.Stack_My_Affs(true, aff) end
end

-- The live path: the game's event, the REAL gotAff / lostAff of ataxia/004, and the prompt heartbeat.
local timers
local function live()
  attemptedPreLock, attemptedLockBreak = nil, nil
  timers = {}
  tempTimer = function(t, f) timers[#timers + 1] = { at = now + t, f = f }; return #timers end
  killTimer = function(i) if timers[i] then timers[i].at = math.huge end; return true end
  raiseEvent = function() end
  ataxia_partyCallAllowed = function() return false end
  dofile(LEVI .. "ataxia/004_Aff_gains_losses.lua")
end
local function wait(dt)
  now = now + dt
  for _, x in ipairs(timers) do
    if x.at <= now then
      x.at = math.huge
      if type(x.f) == "string" then (loadstring or load)(x.f)() else x.f() end
    end
  end
end
local function gain(...)
  for _, aff in ipairs({ ... }) do
    gmcp.Char.Afflictions = { Add = { name = aff } }
    gotAff()
  end
end
local function lose(aff)
  gmcp.Char.Afflictions = { Remove = { aff } }
  lostAff()
end
-- A prompt each half second, `n` times.
local function prompts(n)
  for _ = 1, n do
    ataxia_lockBreakHeartbeat()
    wait(0.5)
  end
end

local function prios()
  local out = {}
  for _, c in ipairs(mock.sent_commands) do
    local a = c:match("^curing prioaff (%w+)$")
    if a then out[#out + 1] = a end
  end
  return table.concat(out, ",")
end

local ok, err = pcall(function()

describe("the herb table is the game's (Algedonic.whatcures, _groups.yaml)", function()
  -- { affliction = the game's cure text }, from kb/afflictions/afflictions.json (AFFLICTION SHOW).
  local game = {}
  for cures, key in read("kb/afflictions/afflictions.json"):gmatch('"cures": "([^"]*)".-"key": "([%w_]+)"') do
    game[key] = cures:lower()
  end

  it("each affliction in it is cured by that herb", function()
    local n = 0
    for herb, list in pairs(HERBS) do
      for _, aff in ipairs(list) do
        local cures = game[aff] or "no such affliction"
        expect(aff .. ": " .. (cures:find("eat " .. herb, 1, true) and herb or cures)).toBe(aff .. ": " .. herb)
        n = n + 1
      end
    end
    expect(n > 50).toBeTrue()
  end)

  it("no eaten cure of the game is missing from it, except insomnia (we want that one)", function()
    local inTable = { insomnia = true }
    for _, list in pairs(HERBS) do for _, aff in ipairs(list) do inTable[aff] = true end end
    local missing = {}
    for aff, cures in pairs(game) do
      local herb = cures:match("eat (%a+)")
      if herb and HERBS[herb] and not inTable[aff] then missing[#missing + 1] = aff end
    end
    table.sort(missing)
    expect(table.concat(missing, ",")).toBe("")
  end)
end)

describe("runewarden-isaz-strips-engage", function()
  local ROW = "As Murray turns away from you, you draw upon the power of isaz and deliver a vicious blow with your runeblade, sending him staggering."

  it("the first row of the wrapped line ends the engage, and the next round carries ENGAGE", function()
    fresh()
    engaged = true
    ataxia.playersHere = { "Murray" }
    wHold = function() end
    dofile(LEVI .. "levi_scripts/dwc/001_Infernal_DWC_Vivisect.lua")
    knightSendAttack("dsl Murray")
    expect(mock.was_sent("queue addclear freestand dsl Murray")).toBeTrue()
    expect(row("193_ISAZ.lua", TL.wrap(ROW, 120)[1])).toBeTrue()
    expect(engaged).toBeFalse()
    knightSendAttack("dsl Murray")
    expect(mock.was_sent("queue addclear freestand dsl Murray;engage Murray")).toBeTrue()
  end)

  it("somebody else who turns away keeps our engage", function()
    fresh()
    engaged = true
    row("193_ISAZ.lua", (ROW:gsub("Murray", "Ada")))
    expect(engaged).toBeTrue()
  end)
end)

describe("infernal-2h-missing-separator", function()
  it("each two-handed round keeps PERCEIVE and FOCUS as two commands", function()
    local src, n = read(LEVI .. "levi_scripts/025_Infernal_Two_Hand.lua"), 0
    for rest in src:gmatch('battlefury perceive "%.%.target%.%."([^"]*)') do
      expect(rest:sub(1, 1)).toBe(";")
      n = n + 1
    end
    expect(n >= 15).toBeTrue()
  end)

  it("the round at five torn tendons, as the game gets it", function()
    fresh()
    local sent
    send = function(c) sent = c end
    combatQueue = function() return "" end
    ataxiaTables = { limbData = { twoHander = 20 } }
    ataxiaNDB_getClass = function() return "Serpent" end
    lb = { Murray = { hits = { ["left leg"] = 0, ["right leg"] = 0, ["left arm"] = 0, ["right arm"] = 0 } } }
    ataxiaTemp.fractures = { torntendons = 5, skullfractures = 0, crackedribs = 0, wristfractures = 0 }
    engaged = true
    dofile(LEVI .. "levi_scripts/025_Infernal_Two_Hand.lua")
    infernaltwohand()
    local parts = {}
    for p in sent:gmatch("[^;]+") do parts[p:match("^%s*(.-)%s*$")] = true end
    expect(parts["battlefury perceive Murray"]).toBeTrue()
    expect(parts["battlefury focus speed"]).toBeTrue()
  end)
end)

describe("druid-embrace-run-is-obsolete", function()
  it("one damaged limb asks for nothing; level 1 breaks do not count", function()
    fresh("Druid", nil, { damagedleftarm = true, brokenleftleg = true, brokenrightleg = true, brokenrightarm = true })
    Algedonic.AntiDruid()
    expect(#mock.sent_commands).toBe(0)
    expect(#boxes).toBe(0)
  end)

  it("two: a leg goes first, and the slot is not sent again while we have it", function()
    fresh("Druid", nil, { damagedleftarm = true, damagedrightleg = true })
    Algedonic.AntiDruid()
    Algedonic.AntiDruid()
    expect(prios()).toBe("damagedrightleg")
    expect(#boxes).toBe(0)
    -- An arm holds the slot and a leg comes: the restoration for the arm is not given up.
    fresh("Druid", nil, { damagedleftarm = true, damagedrightarm = true })
    Algedonic.AntiDruid()
    ataxia.afflictions.damagedleftleg = true
    Algedonic.AntiDruid()
    expect(prios()).toBe("damagedleftarm")
  end)

  it("three: the box names the healthy limb; four: it says now", function()
    fresh("Druid", nil, { damagedleftarm = true, mangledrightleg = true, damagedleftleg = true })
    Algedonic.AntiDruid()
    Algedonic.AntiDruid()
    expect(#boxes).toBe(1)
    expect(boxes[1]).toContain("RIGHT ARM")
    ataxia.afflictions.damagedrightarm = true
    Algedonic.AntiDruid()
    expect(boxes[2]).toContain("ALL FOUR LIMBS")
  end)

  it("slick, no salve works: slickness goes first, and with asthma the pre-lock rule owns the slot", function()
    fresh("Druid", nil, { damagedleftleg = true, damagedrightleg = true, slickness = true })
    Algedonic.AntiDruid()
    Algedonic.AntiDruid()
    expect(prios()).toBe("slickness")
    fresh("Druid", nil, { damagedleftleg = true, damagedrightleg = true })
    live()
    ataxiaTemp.activeCureUsed = true
    gain("slickness", "asthma")
    prompts(8)
    gain("nausea") -- the next event must not give the slot back to slickness
    expect(prios():find("leg")).toBeNil()
    expect(ataxia_prioSlot()).toBe("asthma")
    gain("damagedleftarm") -- the third limb changes nothing while no salve works
    prompts(8)
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("the dispatcher reaches it against a Druid", function()
    fresh("Druid", nil, { damagedleftarm = true, damagedrightarm = true })
    Algedonic.Prioritize()
    expect(prios()).toBe("damagedleftarm")
  end)
end)

describe("bard-diminished-blocks-class-cure", function()
  it("no class cure is ready under diminished, for every class that has one", function()
    for _, class in ipairs({ "Alchemist", "Blademaster", "Magi", "Monk", "Serpent", "Shaman", "Silver Dragon", "Earth Elemental Lord" }) do
      fresh("Bard", class)
      expect(class .. tostring(ataxia_canActive())).toBe(class .. "true")
      ataxia.afflictions.diminished = true
      expect(class .. tostring(ataxia_canActive())).toBe(class .. "false")
      expect(ataxia_activeCureBlocker()).toBe("diminished")
    end
  end)

  it("a shield does not wait for a lock-breaker that diminished refuses", function()
    fresh("Bard", "Blademaster", { asthma = true, slickness = true, anorexia = true, impatience = true, diminished = true })
    expect(ataxia_shieldWaitsForLockBreak()).toBeFalse()
    ataxia.afflictions.diminished = nil
    expect(ataxia_shieldWaitsForLockBreak()).toBeTrue()
  end)

  it("AntiBard eats for diminished when it alone holds the class cure and the kelp stack is two", function()
    local function run(affs)
      affs.diminished = true
      fresh("Bard", "Blademaster", affs)
      Algedonic.AntiBard()
      return prios()
    end
    expect(run({ asthma = true, clumsiness = true, slickness = true })).toBe("diminished")
    expect(run({ asthma = true, slickness = true })).toBe("")                                     -- one kelp is the same price
    expect(run({ asthma = true, clumsiness = true })).toBe("")                                    -- no lock grows
    expect(run({ asthma = true, clumsiness = true, slickness = true, anorexia = true })).toBe("") -- we cannot eat it
    expect(run({ asthma = true, weariness = true, slickness = true })).toBe("")                   -- weariness holds FITNESS too
    expect(run({ asthma = true, clumsiness = true, slickness = true, paralysis = true })).toBe("") -- paralysis first
    expect(run({ crescendo = 4 })).toBe("crescendo")                                              -- the old rule stays
  end)

  it("a seat whose cure would not be ready anyway eats no bellwort for it", function()
    for _, class in ipairs({ "Apostate", "Bard", "Pariah", "Psion", "Priest", "Sylvan", "Earth Elemental Lord", "Silver Dragon", "Blademaster" }) do
      fresh("Bard", class, { asthma = true, clumsiness = true, impatience = true, diminished = true, weariness = true, recklessness = true })
      Algedonic.AntiBard()
      expect(class .. " " .. prios()).toBe(class .. " ")
    end
    fresh("Bard", "Blademaster", { asthma = true, clumsiness = true, impatience = true, diminished = true })
    ataxiaTemp.activeCureUsed = true
    Algedonic.AntiBard()
    expect(prios()).toBe("")
  end)

  it("the prompt heartbeat does not take the slot back for asthma", function()
    fresh("Bard", "Blademaster")
    live()
    gain("asthma", "clumsiness", "diminished", "slickness")
    prompts(8)
    expect(ataxia_prioSlot()).toBe("diminished")
    ataxiaTemp.activeCureUsed = true -- FITNESS went out when diminished left
    lose("diminished")
    prompts(8)
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("paralysed, the heartbeat keeps its own choice, against a Bard and against a Magi", function()
    for _, class in ipairs({ "Bard", "Magi" }) do
      fresh(class, "Blademaster")
      live()
      gain("paralysis", "asthma", "clumsiness", "diminished", "slickness")
      prompts(8)
      expect(class .. " " .. tostring(ataxia_prioSlot())).toBe(class .. " asthma")
    end
  end)

  it("crescendo at four, and an unweaving at two, keep the slot in a group fight while paralysed", function()
    for _, x in ipairs({ { "Bard", "crescendo", 4, 3 }, { "Psion", "unweavingmind", 2, 1 }, { "Psion", "unweavingbody", 2, 1 } }) do
      fresh(x[1], nil, { paralysis = true })
      ataxiaDanger = { groupFight = function() return true end }
      ataxia.afflictions[x[2]] = x[3]
      Algedonic.Prioritize()
      ataxia_paralysisFirst()
      expect(prios()).toBe(x[2])
      ataxia.afflictions[x[2]] = x[4] -- one fewer: paralysis takes it back
      ataxia_paralysisFirst()
      expect(prios()).toBe(x[2] .. ",paralysis")
    end
  end)
end)

describe("magi-antimagi-digs-kelp-while-slick", function()
  local function run(affs)
    fresh("Magi", nil, affs)
    Algedonic.AntiMagi()
    return prios()
  end

  it("slick with two or more kelp afflictions: bloodroot first", function()
    expect(run({ asthma = true, healthleech = true, sensitivity = true, slickness = true })).toBe("slickness")
    expect(run({ asthma = true, slickness = true })).toBe("asthma") -- one kelp opens the pipe
    expect(run({ asthma = true, healthleech = true })).toBe("asthma")
  end)

  it("with anorexia up we cannot eat the bloodroot", function()
    expect(run({ asthma = true, healthleech = true, slickness = true, anorexia = true })).toBe("asthma")
  end)

  it("the prompt heartbeat does not take the slot back for asthma (classlead #48, the whole path)", function()
    fresh("Magi", "Magi")
    live()
    ataxiaTemp.activeCureUsed = true
    gain("asthma", "clumsiness", "slickness")
    prompts(8)
    expect(ataxia_prioSlot()).toBe("slickness")
    -- Another class: asthma, as before.
    fresh("Serpent", "Magi")
    live()
    ataxiaTemp.activeCureUsed = true
    gain("asthma", "clumsiness", "slickness")
    prompts(8)
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("the herb stack counts the affliction of this event, on the gain and on the loss", function()
    fresh("Magi", "Blademaster")
    live()
    ataxiaTemp.activeCureUsed = true
    gain("asthma", "slickness")
    expect(ataxia_prioSlot()).toBe("asthma")
    gain("clumsiness") -- the second kelp affliction makes the stack
    expect(ataxia_prioSlot()).toBe("slickness")
    lose("clumsiness")
    expect(ataxia_prioSlot()).toBe("asthma")
    expect(Algedonic.stackOf("kelp")).toBe(1)
  end)

  it("FOCUS goes out with fulminated up only when we are paralysed already", function()
    run({ fulminated = true, slickness = true })
    expect(mock.was_sent("focus")).toBeFalse()
    expect(prios()).toBe("fulminated")
    run({ fulminated = true, slickness = true, paralysis = true })
    expect(mock.was_sent("focus")).toBeTrue()
  end)
end)

describe("priest-absolve-needs-only-low-mana", function()
  local SAP = "Ada's guardian angel casts a piercing glance at you."
  local MANA, HEALTH = "curing priority mana", "curing priority health"

  local hhBody = assert((loadstring or load)(read("src_new/aliases/levi_ataxia/for_levi/levi_062424/toggles_settings_etc/009_Toggle_Health_Mana_Sipping.lua"):match("%]%]%-%-\n(.*)$")))
  local function hh() hhBody() end

  -- A Priest (Murray) is our target and stands here.
  local function priest(class)
    fresh(class or "Priest")
    ataxia.playersHere = { "Murray" }
    ataxia.settings.priohealth = true
  end
  local function tick(hp, mp, dt)
    now = now + (dt or 1)
    vitals(hp, mp)
    Algedonic.priestMana()
    return table.concat(curing, ",")
  end

  it("a sap puts mana first without inquisition, whoever hit us last and whoever our target is", function()
    for _, facing in ipairs({ "Priest", "Serpent", "" }) do
      fresh(facing)
      local class = {}
      classDetect = { setAttackerClass = function(n, c) class[#class + 1] = n .. " " .. c end }
      ataxia.settings.priohealth = true
      vitals(90, 85)
      expect(row("768_Priest_Mana_Prio.lua", SAP)).toBeTrue()
      expect(table.concat(curing, ",")).toBe(MANA)
      expect(tick(90, 80)).toBe(MANA)
      expect(class[1]).toBe("Ada Priest")
    end
  end)

  it("our own order does not become the player's saved choice, and health comes back", function()
    priest()
    expect(tick(90, 70)).toBe(MANA)
    expect(ataxia.settings.priohealth).toBeTrue()
    expect(tick(90, 85, 15)).toBe(MANA) -- between the two numbers nothing changes
    expect(tick(90, 92)).toBe(MANA .. "," .. HEALTH)
    expect(ataxia.settings.priohealth).toBeTrue()
    expect(ataxia.settings.sipOurs).toBeNil()
  end)

  it("a player who switches during the fight keeps the own choice", function()
    priest()
    tick(90, 70)
    now = now + 10
    ataxia.settings.priohealth = false -- the toggle alias, and the game's answer to it
    row("720_Health_Mana_Prio.lua", "Curing will now prioritise mana over health.")
    expect(ataxia.settings.priohealth).toBeFalse()
    expect(tick(90, 95, 15)).toBe(MANA)
    priest() -- typed straight at the game, 10 s after our order: the row is not the answer to ours
    tick(90, 70)
    now = now + 10
    row("720_Health_Mana_Prio.lua", "Curing will now prioritise mana over health.")
    expect(ataxia.settings.priohealth).toBeFalse()
  end)

  it("only the answer to our own order is ours: one row for each order", function()
    local ROW = "Curing will now prioritise mana over health."
    priest()
    tick(90, 70) -- answered
    row("720_Health_Mana_Prio.lua", ROW) -- the player types the same order a moment later
    expect(ataxia.settings.priohealth).toBeFalse()

    local function mute() ataxia_sendCuringPriority = function(cmd) curing[#curing + 1] = cmd end end
    priest()
    mute()
    tick(90, 70) -- never answered: it goes out three times in all, 10 s apart
    for _ = 1, 60 do
      tick(90, 70)
      Algedonic.sipCheck()
    end
    expect(table.concat(curing, ",")).toBe(table.concat({ MANA, MANA, MANA }, ","))
    row("720_Health_Mana_Prio.lua", ROW) -- nothing of ours is open: the player typed it
    expect(ataxia.settings.priohealth).toBeFalse()

    priest()
    local answer = ataxia_sendCuringPriority
    mute()
    tick(90, 70) -- lost
    ataxia_sendCuringPriority = answer
    tick(90, 95, 15) -- our health order is answered
    now = now + 11
    row("720_Health_Mana_Prio.lua", ROW) -- too late for the lost one: the player typed it
    expect(ataxia.settings.priohealth).toBeFalse()
  end)

  it("the link drops with our order on its way: it goes out again, and the answer ends that", function()
    priest()
    local answer = ataxia_sendCuringPriority
    tick(90, 70)
    ataxia_sendCuringPriority = function(cmd) curing[#curing + 1] = cmd end
    tick(90, 95, 15) -- health again, and the link drops
    tick(90, 95, 60) -- back
    ataxia_sendCuringPriority = answer
    expect(Algedonic.sipCheck()).toBeTrue()
    expect(table.concat(curing, ",")).toBe(table.concat({ MANA, HEALTH, HEALTH }, ","))
    now = now + 30
    expect(Algedonic.sipCheck()).toBeFalse() -- one answer is enough
    expect(#curing).toBe(3)
    expect(ataxia.settings.priohealth).toBeTrue()

    -- Only late: both rows come, and both are ours.
    priest()
    ataxia_sendCuringPriority = function(cmd) curing[#curing + 1] = cmd end
    tick(90, 70)
    now = now + 11
    expect(Algedonic.sipCheck()).toBeTrue()
    for _ = 1, 2 do
      now = now + 1
      row("720_Health_Mana_Prio.lua", "Curing will now prioritise mana over health.")
      expect(ataxia.settings.priohealth).toBeTrue()
    end

    -- Lost, sent again and answered. The lost one must not claim a row of the player half a minute later.
    priest()
    ataxia_sendCuringPriority = function(cmd) curing[#curing + 1] = cmd end
    tick(90, 70)
    now = now + 11
    Algedonic.sipCheck()
    row("720_Health_Mana_Prio.lua", "Curing will now prioritise mana over health.")
    tick(90, 95, 30)
    row("720_Health_Mana_Prio.lua", "Curing will now prioritise health over mana.")
    now = now + 1
    row("720_Health_Mana_Prio.lua", "Curing will now prioritise mana over health.")
    expect(ataxia.settings.priohealth).toBeFalse()
  end)

  it("an order that waits long in the queue is still ours when the answer comes", function()
    priest()
    ataxia_sendCuringPriority = function(cmd)
      curing[#curing + 1] = cmd
      ataxia.prioThrottle = { commands = { { cmd = cmd, silent = false } } }
      return "queued"
    end
    tick(90, 70)
    now = now + 25 -- no vitals in this time
    expect(Algedonic.sipCheck()).toBeFalse() -- not sent yet: no second one
    expect(#curing).toBe(1)
    ataxia.prioThrottle.commands = {}
    now = now + 9
    expect(Algedonic.sipCheck()).toBeFalse() -- the time starts when it leaves the queue
    row("720_Health_Mana_Prio.lua", "Curing will now prioritise mana over health.")
    expect(ataxia.settings.priohealth).toBeTrue()

    priest()
    ataxia_sendCuringPriority = function(cmd) curing[#curing + 1] = cmd end
    tick(90, 70)
    tick(90, 95, 25) -- the first order still waits in the queue: both answers are ours
    now = now + 12
    row("720_Health_Mana_Prio.lua", "Curing will now prioritise mana over health.")
    expect(ataxia.settings.priohealth).toBeTrue()
    row("720_Health_Mana_Prio.lua", "Curing will now prioritise health over mana.")
    expect(ataxia.settings.priohealth).toBeTrue()
    now = now + 30
    expect(Algedonic.sipCheck()).toBeFalse() -- answered
  end)

  it("hh while mana first is ours gives health back, and the saved choice stays", function()
    priest()
    tick(90, 60)
    hh()
    expect(table.concat(curing, ",")).toBe(MANA .. "," .. HEALTH)
    expect(ataxia.settings.priohealth).toBeTrue()
    expect(ataxia.settings.sipOurs).toBeNil()
    -- For 60 s no order of ours, also when the reason ends and starts again.
    expect(tick(90, 95, 15)).toBe(MANA .. "," .. HEALTH)
    expect(tick(90, 60)).toBe(MANA .. "," .. HEALTH)
    expect(tick(90, 95, 15)).toBe(MANA .. "," .. HEALTH)
    expect(tick(90, 60, 40)).toBe(MANA .. "," .. HEALTH .. "," .. MANA)
  end)

  it("hh a second time is the player's own choice of mana, and the end of the fight leaves it", function()
    priest()
    tick(90, 60)
    hh()
    hh()
    expect(curing[3]).toBe(MANA)
    expect(ataxia.settings.priohealth).toBeFalse()
    tick(90, 95, 15)
    expect(#curing).toBe(3)
    expect(ataxia.settings.priohealth).toBeFalse()
    hh() -- after the fight it is the plain switch again
    expect(curing[4]).toBe(HEALTH)
    expect(ataxia.settings.priohealth).toBeTrue()
    hh()
    expect(curing[5]).toBe(MANA)
    expect(ataxia.settings.priohealth).toBeFalse()
  end)

  it("a player on mana who takes health in the fight gets no order of ours at its end", function()
    priest()
    ataxia.settings.priohealth = false
    tick(90, 60)
    hh()
    expect(table.concat(curing, ",")).toBe(HEALTH)
    expect(tick(90, 95, 15)).toBe(HEALTH)
    expect(ataxia.settings.priohealth).toBeTrue()
  end)

  it("the vitals event checks the open order", function()
    priest()
    local f
    registerAnonymousEventHandler = function(e, g)
      if e == "gmcp.Char.Vitals" then f = g end
      return 1
    end
    dofile(LEVI .. "levi_scripts/algedonic_defense_1.0/001_Anti_Priorities.lua")
    local n, real = 0, Algedonic.sipCheck
    Algedonic.sipCheck = function()
      n = n + 1
      return real()
    end
    f()
    expect(n).toBe(1)
  end)

  it("off and on again inside one round trip: the three answers leave the choice alone", function()
    priest()
    local q = {}
    ataxia_sendCuringPriority = function(cmd)
      curing[#curing + 1] = cmd
      q[#q + 1] = cmd:match("%a+$")
    end
    tick(90, 60, 0)
    tick(20, 60, 0)
    tick(90, 60, 0)
    expect(table.concat(curing, ",")).toBe(table.concat({ MANA, HEALTH, MANA }, ","))
    for _, first in ipairs(q) do
      row("720_Health_Mana_Prio.lua", "Curing will now prioritise " .. first .. " over " .. (first == "mana" and "health" or "mana") .. ".")
    end
    expect(ataxia.settings.priohealth).toBeTrue()
    tick(90, 95, 15)
    expect(curing[4]).toBe(HEALTH)
  end)

  it("a group fight does not change the order each second", function()
    priest()
    ataxia.playersHere = {}
    classDetect = { state = { hits = { ada = { class = "Priest", seq = 1 }, rook = { class = "Serpent", seq = 2 } } } }
    for i = 1, 10 do
      classDetect.state.hits.ada.seq, classDetect.state.hits.rook.seq = i % 2, 1 - i % 2
      tick(80, 70)
    end
    expect(table.concat(curing, ",")).toBe(MANA)
    -- The Priest leaves: health comes back 20 s later, not at once.
    classDetect.state.hits.ada = nil
    expect(tick(80, 70, 15)).toBe(MANA)
    expect(tick(80, 70, 6)).toBe(MANA .. "," .. HEALTH)
  end)

  it("health: 60% for an early switch, 35% when mana is 65% or less", function()
    priest()
    expect(tick(59, 74)).toBe("")
    expect(tick(60, 74)).toBe(MANA)
    expect(tick(52, 74)).toBe(MANA)
    expect(tick(49, 74)).toBe(MANA .. "," .. HEALTH)
    priest()
    expect(tick(34, 60)).toBe("")
    expect(tick(35, 60)).toBe(MANA)
    expect(tick(31, 60)).toBe(MANA)
    expect(tick(29, 60)).toBe(MANA .. "," .. HEALTH)
  end)

  it("inquisition alone starts it", function()
    priest()
    ataxia.afflictions.inquisition = true
    expect(tick(100, 100)).toBe(MANA)
  end)

  it("another class, an absent Priest, and a player who sips mana first by choice, get no command", function()
    priest("Serpent")
    expect(tick(100, 40)).toBe("")
    expect(#boxes).toBe(0)
    priest()
    ataxia.playersHere = { "Rook" }
    expect(tick(100, 40)).toBe("")
    expect(#boxes).toBe(0)
    priest()
    ataxia.settings.priohealth = false
    expect(tick(100, 70)).toBe("")
    expect(tick(100, 95, 15)).toBe("")
  end)

  it("the box comes once at 60% mana, and under 50% every 8 s", function()
    priest()
    tick(100, 70)
    expect(#boxes).toBe(0)
    tick(100, 58)
    for _ = 1, 30 do tick(100, 57) end
    expect(#boxes).toBe(1)
    tick(100, 49)
    expect(boxes[2]).toContain("ABSOLVE RANGE: MANA 49%")
    for _ = 1, 7 do tick(100, 48) end
    expect(#boxes).toBe(2)
    tick(100, 48)
    expect(#boxes).toBe(3)
    tick(100, 57) -- back over 55: the next fall is news again
    tick(100, 49)
    expect(#boxes).toBe(4)
  end)

  it("after a restart in the fight the server's order goes back to the player's choice, once", function()
    priest()
    tick(90, 70)
    expect(ataxia.settings.sipOurs).toBeTrue()
    expect(Algedonic.sipPutBack()).toBeFalse() -- no restart: the reason is still there
    expect(table.concat(curing, ",")).toBe(MANA)
    local saved = ataxia.settings
    fresh("Serpent")
    ataxia.settings = saved
    expect(Algedonic.sipPutBack()).toBeTrue()
    expect(ataxia.settings.sipOurs).toBeNil()
    expect(Algedonic.sipPutBack()).toBeFalse()
    expect(table.concat(curing, ",")).toBe(HEALTH)
    expect(ataxia.settings.priohealth).toBeTrue()
  end)

  it("mindravaged shares the door: the end of one reason does not end the other", function()
    priest()
    ataxia.prioritySwaps = { ravaged = { active = true } }
    ataxia.afflictions.mindravaged = true
    Algedonic.ApplySwaps("mindravaged")
    tick(90, 70)
    expect(table.concat(curing, ",")).toBe(MANA)
    ataxia.afflictions.mindravaged = nil
    Algedonic.RestoreSwaps("mindravaged")
    expect(table.concat(curing, ",")).toBe(MANA)
    expect(tick(90, 95, 15)).toBe(MANA .. "," .. HEALTH)
  end)

  it("before login, and with no vitals yet, it does nothing", function()
    priest()
    gmcp.Char.Vitals = nil
    expect(Algedonic.priestMana()).toBeFalse()
    vitals(50, 50)
    ataxia = {}
    expect(Algedonic.priestMana()).toBeFalse()
    expect(Algedonic.sipPutBack()).toBeFalse()
  end)
end)

describe("occultist-whisperingmadness-first", function()
  local function run(affs)
    fresh("Occultist", nil, affs)
    ataxiaTemp.aeonGiven = affs.aeon -- the game's event for aeon sets both
    Algedonic.AntiOccultist()
    return prios()
  end

  it("with three insanities it goes before the asthma", function()
    expect(run({ whisperingmadness = true, asthma = true, stupidity = true, dementia = true, vertigo = true })).toBe("whisperingmadness")
    expect(run({ whisperingmadness = true, asthma = true, stupidity = true, dementia = true })).toBe("asthma")
    expect(run({ whisperingmadness = true, stupidity = true })).toBe("whisperingmadness")
  end)

  it("aeon with asthma, and a growing lock, still come first", function()
    expect(run({ whisperingmadness = true, aeon = true, asthma = true, stupidity = true, dementia = true, vertigo = true })).toBe("asthma")
    expect(run({ whisperingmadness = true, asthma = true, slickness = true, impatience = true, stupidity = true, dementia = true, vertigo = true })).toBe("slickness")
  end)

  it("paralysis goes first: the cure is eaten, so it yields", function()
    expect(run({ whisperingmadness = true, paralysis = true, stupidity = true, dementia = true, vertigo = true })).toBe("")
  end)

  it("asthma with slickness is two of three lock afflictions: that goes first", function()
    expect(run({ whisperingmadness = true, asthma = true, slickness = true, stupidity = true, dementia = true, vertigo = true })).toBe("asthma")
  end)

  it("paralysed and slick: endure and paralysis, as without whispering madness", function()
    expect(run({ whisperingmadness = true, paralysis = true, slickness = true, stupidity = true, dementia = true, vertigo = true })).toBe("paralysis")
    expect(mock.was_sent("endure")).toBeTrue()
  end)

  it("aeon keeps the slot, paralysed or not (the whole path)", function()
    for _, para in ipairs({ true, false }) do
      fresh("Occultist", "Magi", { whisperingmadness = true, stupidity = true, dementia = true, vertigo = true, paralysis = para or nil })
      live()
      ataxiaTemp.activeCureUsed = true
      retardationOn = function() ataxia.retardation = true end
      gain("aeon")
      expect(prios()).toBe("aeon")
    end
  end)

  it("whispering madness without asthma sends no FITNESS (it cures only asthma)", function()
    fresh("Occultist", "Blademaster", { whisperingmadness = true })
    expect(ataxia_needLockBreak()).toBeFalse()
    ataxia.afflictions.asthma = true
    expect(ataxia_needLockBreak()).toBeTrue()
    fresh("Occultist", "Serpent", { whisperingmadness = true }) -- SHRUGGING takes it
    expect(ataxia_needLockBreak()).toBeTrue()
  end)

  it("the box comes one insanity before ENLIGHTEN: five with whispering madness, six without", function()
    run({ whisperingmadness = true, stupidity = true, dementia = true, vertigo = true })
    expect(#boxes).toBe(0)
    run({ whisperingmadness = true, stupidity = true, dementia = true, vertigo = true, paranoia = true })
    expect(boxes[1]).toBe("ENLIGHTEN: 4 OF 5 INSANITIES")
    run({ stupidity = true, dementia = true, vertigo = true, paranoia = true })
    expect(#boxes).toBe(0)
    run({ stupidity = true, dementia = true, vertigo = true, paranoia = true, addiction = true })
    expect(boxes[1]).toBe("ENLIGHTEN: 5 OF 6 INSANITIES")
  end)

  it("the target's prone is not ours", function()
    fresh("Occultist", nil, { paralysis = true, slickness = true, asthma = true, impatience = true, clumsiness = true })
    tAffs.prone = true
    Algedonic.AntiOccultist()
    expect(mock.was_sent("endure")).toBeFalse()
  end)

  it("the 14 insanities are the ones that the game's records flag for ENLIGHTEN", function()
    local list = {}
    for flag, key in read("kb/afflictions/afflictions.json"):gmatch('"Enlighten": (%a+),.-"key": "([%w_]+)"') do
      if flag == "true" then list[#list + 1] = key end
    end
    table.sort(list)
    local ours = {}
    for _, a in ipairs(Algedonic.INSANITIES) do ours[#ours + 1] = a end
    table.sort(ours)
    expect(table.concat(ours, ",")).toBe(table.concat(list, ","))
  end)
end)

-- One slot on the server, and two writers: the class handler (on each affliction) and the prompt heartbeat. In a steady
-- state they must agree. Each order of two (alone and in a group) or three afflictions, then a neutral one comes and goes.
describe("the class handler and the prompt heartbeat do not take the slot from each other", function()
  local LOCK = { "asthma", "slickness", "anorexia", "impatience", "paralysis", "clumsiness" }
  local SETS = {
    { "Bard", { "diminished", "crescendo" }, {} },
    { "Magi", { "fulminated", "healthleech" }, {} },
    { "Druid", { "prone" }, { "damagedleftleg", "damagedrightleg" } },
    { "Druid", { "prone" }, { "damagedleftleg", "damagedrightleg", "damagedleftarm" } },
    { "Occultist", { "whisperingmadness", "aeon", "prone" }, { "stupidity", "dementia", "vertigo" } },
  }
  local function steady(facing, pre, seq, group)
    fresh(facing, "Blademaster")
    live()
    ataxiaTemp.activeCureUsed = true
    retardationOn, retardationOff = function() end, function() end
    getdirectionn, expandAlias = function() random_direction = "n" end, function() end
    if group then ataxiaDanger = { groupFight = function() return true end } end
    for _, a in ipairs(pre) do gain(a) end
    for _, a in ipairs(seq) do
      gain(a)
      if a == "crescendo" then ataxia.afflictions.crescendo = 4 end
      prompts(4)
    end
    mock.sent_commands = {}
    gain("scytherus")
    prompts(4)
    lose("scytherus")
    prompts(4)
    local seen, n = {}, 0
    for a in prios():gmatch("%w+") do
      if not seen[a] then seen[a], n = true, n + 1 end
    end
    return n, prios()
  end

  for _, set in ipairs(SETS) do
    it(set[1] .. (#set[3] > 0 and " with " .. table.concat(set[3], ", ") or ""), function()
      local pool, bad, count = {}, {}, 0
      for _, a in ipairs(LOCK) do pool[#pool + 1] = a end
      for _, a in ipairs(set[2]) do pool[#pool + 1] = a end
      local function go(seq, used)
        if #seq >= 2 then
          for _, group in ipairs(#seq == 2 and { false, true } or { false }) do
            local n, what = steady(set[1], set[3], seq, group)
            count = count + 1
            if n > 1 then bad[#bad + 1] = table.concat(seq, ">") .. ": " .. what end
          end
        end
        if #seq == 3 then return end
        for _, a in ipairs(pool) do
          if not used[a] then
            used[a], seq[#seq + 1] = true, a
            go(seq, used)
            used[a], seq[#seq] = nil, nil
          end
        end
      end
      go({}, {})
      expect(count > 250).toBeTrue()
      expect(bad[1]).toBeNil()
    end)
  end

  it("what the heartbeat sent for the class yields to a paralysis that comes later", function()
    for _, x in ipairs({ { "Bard", "diminished" }, { "Magi", "slickness" } }) do
      fresh(x[1], "Blademaster")
      live()
      ataxiaTemp.activeCureUsed = x[1] == "Magi" or nil
      gain("asthma", "clumsiness", "diminished", "slickness")
      ataxiaTemp.prioSlot = nil -- the game took the slot's affliction; only the prompt asks again
      prompts(4)
      expect(ataxia_prioSlot()).toBe(x[2])
      mock.sent_commands = {}
      gain("paralysis")
      expect(prios()).toBe("paralysis")
    end
  end)

  it("two hurt limbs wait for the lock, three do not (EMBRACE is the kill)", function()
    for _, x in ipairs({ { { "damagedleftleg", "damagedrightleg" }, "anorexia" },
                         { { "damagedleftleg", "damagedrightleg", "damagedleftarm" }, "damagedleftleg" } }) do
      fresh("Druid", "Magi")
      live()
      ataxiaTemp.activeCureUsed = true
      for _, a in ipairs(x[1]) do gain(a) end
      gain("asthma", "anorexia")
      prompts(8)
      gain("clumsiness")
      prompts(8)
      expect(ataxia_prioSlot()).toBe(x[2])
    end
  end)

  it("the handler itself sends the limb at three, with no wait for the prompt", function()
    fresh("Druid", nil, { damagedleftleg = true, damagedrightleg = true, damagedleftarm = true, asthma = true, anorexia = true })
    Algedonic.AntiDruid()
    expect(prios()).toBe("damagedleftleg")
  end)

  it("crescendo at four waits for two lock afflictions, not for one", function()
    for _, x in ipairs({ { { asthma = true, slickness = true, crescendo = 4 }, "" }, { { asthma = true, crescendo = 4 }, "crescendo" } }) do
      fresh("Bard", nil, x[1])
      Algedonic.AntiBard()
      expect(prios()).toBe(x[2])
    end
  end)

  it("Occultist: what the heartbeat sends with slickness is the handler's own choice", function()
    for _, x in ipairs({
      { { "asthma", "slickness", "impatience" }, "slickness" },
      { { "asthma", "clumsiness", "slickness", "impatience" }, "asthma" },
      { { "asthma", "slickness", "paralysis" }, "paralysis" },
      { { "whisperingmadness", "slickness", "anorexia" }, "anorexia" },
      { { "asthma", "anorexia", "aeon" }, "anorexia" },
      { { "slickness", "anorexia", "paralysis" }, "anorexia" },
      { { "slickness", "anorexia", "paralysis", "prone" }, "anorexia" },
      { { "asthma", "slickness", "impatience", "aeon" }, "asthma" },
      { { "asthma", "bloodfire", "impatience" }, "asthma" },
      { { "asthma", "slickness", "impatience", "paralysis" }, "slickness" },
      { { "asthma", "clumsiness", "slickness", "impatience", "paralysis" }, "asthma" },
      { { "prone", "asthma", "slickness", "impatience", "paralysis" }, "paralysis" },
    }) do
      fresh("Occultist", "Blademaster")
      live()
      ataxiaTemp.activeCureUsed = true
      retardationOn = function() end
      gain(unpack(x[1]))
      prompts(8)
      mock.sent_commands = {}
      gain("scytherus")
      prompts(8)
      expect(prios():gsub(x[2], ""):gsub(",", "")).toBe("") -- nothing else is sent
      expect(table.concat(x[1], "+") .. " " .. tostring(ataxia_prioSlot())).toBe(table.concat(x[1], "+") .. " " .. x[2])
    end
  end)

  it("paralysed, slick and with anorexia against an Occultist: ENDURE still goes out", function()
    fresh("Occultist", "Blademaster", { paralysis = true, slickness = true, anorexia = true })
    Algedonic.AntiOccultist()
    expect(mock.was_sent("endure")).toBeTrue()
    expect(prios()).toBe("")
  end)
end)

describe("depthswalker-curare-refused-with-depression-madness", function()
  local has = {}
  local function load()
    fresh()
    haveAff = function(a) return has[a] == true end
    getAffProbabilityV3 = function(a) return has[a] and 1 or 0 end
    getLockingAffliction, affConfigV3, haveWord = nil, nil, nil
    depthswalkerQueue = function() return "" end
    dofile(LEVI .. "levi_scripts/depthswalker/015_CC_Depthswalker.lua")
  end

  it("no mode and no affliction state puts curare on a depression or madness blade", function()
    load()
    local AFFS = { "asthma", "slickness", "anorexia", "sensitivity", "nausea", "stupidity", "recklessness", "clumsiness", "weariness", "paralysis" }
    local n = 0
    for _, instill in ipairs({ "depression", "madness" }) do
      for _, mode in ipairs({ "lock", "damage", "dictate", "madpression", "group" }) do
        for bits = 0, 2 ^ #AFFS - 1 do
          has = {}
          local b = bits
          for _, a in ipairs(AFFS) do
            if b % 2 == 1 then has[a] = true end
            b = math.floor(b / 2)
          end
          depthswalker.state.mode, depthswalker.selections.instill = mode, instill
          if depthswalker.selectVenom() == "curare" then error(instill .. " " .. mode .. " gave curare") end
          n = n + 1
        end
      end
    end
    expect(n).toBe(10240)
    has = {}
    depthswalker.selections.instill = "degeneration"
    expect(depthswalker.selectVenom()).toBe("curare") -- the rule for the other instills stays
  end)

  it("the cull takes the old instill off the blade before it brings curare", function()
    load()
    has = {}
    php, pm = 30, 100
    depthswalker.state.haveShadow = false
    depthswalker.selections.instill, depthswalker.selections.venom = "madness", "aconite"
    local atk = depthswalker.buildAttack()
    local instill, cull = atk:find("shadow instill scythe with degeneration", 1, true), atk:find("shadow cull Murray curare", 1, true)
    expect(instill ~= nil and cull ~= nil and instill < cull).toBeTrue()
    expect(depthswalker.selections.instill).toBe("degeneration")
  end)

  it("the refusal is read for any scythe", function()
    load()
    for _, scythe in ipairs({ "Agith'maal's ire", "Adchachel's lament", "an ancient shadowed scythe" }) do
      mock.reset()
      expect(row("dw/003_Wipe_Scythe.lua", "The depression instillation cannot take hold of " .. scythe .. " while the venom curare remains upon the blade.")).toBeTrue()
      expect(mock.was_sent("wipe " .. depthswalker.config.scytheId)).toBeTrue()
    end
  end)
end)

describe("two counts on the target, against the game's records", function()
  local has = {}
  local function load()
    fresh()
    has = {}
    haveAff = function(a) return has[a] == true end
    dofile(LEVI .. "ataxia/ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua")
  end

  it("ENLIGHTEN needs six of the 14, five with whispering madness (record 980)", function()
    load()
    for n, aff in ipairs(Algedonic.INSANITIES) do
      has[aff] = true
      has.whisperingmadness = nil
      expect(checkEnlighten()).toBe(n >= 6)
      has.whisperingmadness = true
      expect(checkEnlighten()).toBe(n >= 5)
    end
  end)

  it("TZANTZA counts each affliction of record 1375, and whispering madness is none of them", function()
    load()
    local text = read("kb/raw/abadmin/curses_tzantza_1375.txt"):match("Valid afflictions are:(.-)Useable on")
    local n = 0
    for name in text:gmatch("%a+") do
      n = n + 1
      has = { [name:lower()] = true }
      if getTzantzaAffs() ~= 1 then error(name .. " is not counted") end
    end
    expect(n).toBe(14)
    has = { whisperingmadness = true }
    expect(getTzantzaAffs()).toBe(0)
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
table.contains = tableContains
mock.reset()
if not ok then error(err, 0) end
