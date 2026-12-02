--- test_kill_alarms.lua -- the defences of v4.7.562 against a kill that is ready or is being built
--
-- Each block names the finding in kb/classleads/findings.json. The REAL scripts, trigger patterns and trigger bodies run
-- here, on the live path: the game's affliction event, gotAff / lostAff (ataxia/004), the class handler, the paralysis
-- rule and the prompt heartbeat. Every global this file changes is restored at the end (one shared Lua state).

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains, mockSend = table.contains, send

local LEVI = "src_new/scripts/levi_ataxia/levi/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local ANTI = LEVI .. "levi_scripts/algedonic_defense_1.0/"
local now, boxes, timers, hits, onVitals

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
  gmcp.Char.Vitals = { hp = tostring(hp * 50), maxhp = "5000", mp = tostring((mp or 100) * 40), maxmp = "4000", bal = "1", eq = "1" }
end

local function fresh(facing)
  mock.reset()
  send = mockSend
  now, boxes, timers, hits, onVitals = 1000, {}, {}, {}, nil
  target = "Murray"
  ataxia = { settings = { separator = ";" }, playersHere = {}, afflictions = {}, defences = {},
             vitals = { bal = true, eq = true, bleed = 0 }, curingprio = {}, prioritySwaps = {} }
  -- The class cure is used already: these tests are about the herb, the salve and the shield, not about FITNESS.
  ataxiaTemp = { class = "Blademaster", activeCureUsed = true }
  ataxiaBasher, ataxiaDanger, zgui = { enabled = false }, nil, nil
  classDetect = { state = { hits = { murray = { class = facing, seq = 1 } } } }
  gmcp = { Char = { Vitals = {}, Status = { class = "Blademaster" } } }
  vitals(100)
  tAffs, matches, line = {}, {}, ""
  getEpoch = function() return now end
  cecho, ataxiaEcho = function() end, function() end
  ataxia_boxEcho = function(s) boxes[#boxes + 1] = s end
  registerAnonymousEventHandler = function(event, f)
    if event == "gmcp.Char.Vitals" then onVitals = f end
    return 1
  end
  killAnonymousEventHandler = function() end
  tempTimer = function(t, f) timers[#timers + 1] = { at = now + t, f = f }; return #timers end
  killTimer = function(i) if timers[i] then timers[i].at = math.huge end; return true end
  raiseEvent = function() end
  ataxia_partyCallAllowed = function() return false end
  table.contains = table.contains or function(t, v)
    for _, x in pairs(t) do if x == v then return true end end
    return false
  end
  affed = function(a) return ataxia.afflictions[a] end
  Algedonic = { whatcures = HERBS }
  attemptedPreLock, attemptedLockBreak = nil, nil
  dofile(ANTI .. "001_Anti_Priorities.lua")
  dofile(ANTI .. "003_Kill_Alarms.lua")
  dofile(LEVI .. "ataxia/can(x)/003_Lock_breakers.lua")
  dofile(LEVI .. "ataxia/004_Aff_gains_losses.lua")
  ataxia_facingClass = function() return facing end
  ataxia_targetClass = function() return (facing or ""):lower() end
  ataxia_tryVultureTalon, ataxia_isClass = function() end, function() return false end
  ataxia_sendCuringPriority = function() return "sent" end
  getdirectionn = function() random_direction = "n" end
  selfLimbDamage = { config = { enabled = true } }
  ataxia_selfHitsToBreak = function(limb) return hits[limb] or 8 end
  ataxiaBasher_queueShield = function() send("QUEUED SHIELD"); return true, "queued" end
  Algedonic.mystack = {}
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
local function lose(...)
  for _, aff in ipairs({ ... }) do
    gmcp.Char.Afflictions = { Remove = { aff } }
    lostAff()
  end
end
-- A prompt each half second, `n` times, with the health event in front of it.
local function prompts(n)
  for _ = 1, n do
    onVitals() -- the handler that the script registered for our health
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
local function sent(cmd)
  local n = 0
  for _, c in ipairs(mock.sent_commands) do if c == cmd then n = n + 1 end end
  return n
end
local function boxed(text)
  local n = 0
  for _, b in ipairs(boxes) do if b:find(text, 1, true) then n = n + 1 end end
  return n
end
local SHIELD = "touch shield" -- the mock divides "cq all;touch shield" at the ";", as Mudlet does

local ok, err = pcall(function()

describe("serpent-scytherus-bomb-defence", function()
  it("addiction and nausea: one ginseng, also over paralysis, while no lock affliction is up", function()
    fresh("Serpent")
    gain("addiction")
    expect(prios()).toBe("")
    gain("nausea")
    expect(prios()).toBe("addiction")
    gain("paralysis", "haemophilia")
    prompts(4)
    expect(prios()).toBe("addiction")
    expect(ataxia_prioSlot()).toBe("addiction")
  end)

  it("the slot goes back when the pair is broken, whichever of the two the herb took", function()
    for _, x in ipairs({ { "nausea", 1 }, { "addiction", 0 } }) do
      fresh("Serpent")
      gain("addiction", "nausea", "paralysis")
      lose(x[1])
      expect(ataxia_prioSlot()).toBeNil()
      expect(sent("curing prioaff none")).toBe(x[2]) -- addiction cured: the game gave the slot back by itself
    end
  end)

  it("with one lock affliction up paralysis goes first, and addiction when it is gone", function()
    fresh("Serpent")
    gain("asthma", "addiction", "nausea")
    expect(prios()).toBe("addiction")
    gain("paralysis")
    expect(prios()).toBe("addiction,paralysis")
    lose("paralysis")
    expect(ataxia_prioSlot()).toBe("addiction")
  end)

  it("a lock affliction that comes after the choice lets paralysis take the slot", function()
    fresh("Serpent")
    gain("addiction", "nausea", "asthma", "paralysis")
    expect(prios()).toBe("addiction,paralysis")
  end)

  it("with one lock affliction, haemophilia and health under 80% the ginseng goes first", function()
    for _, x in ipairs({ { 79, "addiction" }, { 81, "addiction,paralysis" } }) do
      fresh("Serpent")
      vitals(x[1])
      gain("asthma", "addiction", "nausea", "haemophilia", "paralysis")
      expect(prios()).toBe(x[2])
    end
  end)

  it("with one lock affliction and no haemophilia low health changes nothing", function()
    fresh("Serpent")
    vitals(60)
    gain("asthma", "addiction", "nausea", "paralysis")
    expect(prios()).toBe("addiction,paralysis")
  end)

  it("hypochondria and fratricide do not take the slot from it", function()
    for _, aff in ipairs({ "hypochondria", "fratricide" }) do
      fresh("Serpent")
      gain("addiction", "nausea", "scytherus", aff)
      expect(prios()).toBe("addiction")
      lose("nausea")
      expect(ataxia_prioSlot()).toBe(aff)
    end
  end)

  it("two lock afflictions: the lock goes first, and the two rules do not take the slot from each other", function()
    fresh("Serpent")
    gain("asthma", "slickness", "addiction", "nausea")
    prompts(8)
    expect(prios():find("addiction", 1, true)).toBeNil()
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("with anorexia there is no herb", function()
    fresh("Serpent")
    gain("anorexia", "addiction", "nausea")
    expect(prios():find("addiction", 1, true)).toBeNil()
  end)

  it("impatience: the shield still goes up, the herb stays with the bomb", function()
    fresh("Serpent")
    gain("addiction", "nausea", "impatience")
    expect(prios()).toBe("addiction")
    expect(sent(SHIELD)).toBe(1)
    lose("nausea")
    expect(ataxia_prioSlot()).toBe("impatience")
  end)

  it("in a group fight paralysis goes first (v4.7.559)", function()
    fresh("Serpent")
    ataxiaDanger = { groupFight = function() return true end }
    gain("paralysis", "addiction", "nausea")
    expect(prios()).toBe("paralysis")
  end)
end)

describe("serpent-hypochondria-skips-held-steps", function()
  local function swaps(aff)
    fresh("Alchemist")
    ataxia.prioritySwaps = { hypoImp = { active = true } }
    ataxia_getPrio = function() return 5 end
    local set = {}
    ataxia_setAffPrio = function(a, n) set[#set + 1] = a .. n end
    gain(aff, "hypochondria")
    return table.concat(set, ",")
  end
  it("the swap counts nausea and lethargy, not addiction", function()
    expect(swaps("nausea")).toBe("impatience4,hypochondria1")
    expect(swaps("lethargy")).toBe("impatience4,hypochondria1")
    expect(swaps("addiction")).toBe("")
  end)
end)

describe("unnamable-horror-not-flat and unnamable-two-limb-catastrophe", function()
  it("three stacks and no limb in danger: nothing", function()
    fresh("Unnamable")
    gain("horror (3)")
    hits["left arm"] = 1 -- an arm alone is not the kill
    gain("clumsiness")
    expect(prios()).toBe("")
  end)

  it("an arm and one other limb one hit from a break: the herb at three stacks, not at two", function()
    for _, x in ipairs({ { "horror (2)", "" }, { "horror (3)", "horror" }, { "horror (5)", "horror" } }) do
      fresh("Unnamable")
      hits["left arm"], hits.head = 1, 1
      gain(x[1])
      expect(prios()).toBe(x[2])
    end
  end)

  it("two legs are not the kill: one limb must be an arm", function()
    fresh("Unnamable")
    gain("damagedleftleg", "damagedrightleg", "horror (4)")
    expect(prios()).toBe("")
  end)

  it("it yields to paralysis and to two lock afflictions", function()
    fresh("Unnamable")
    gain("damagedleftarm", "damagedleftleg", "paralysis", "horror (4)")
    expect(prios()).toBe("") -- the set eats for paralysis by itself
    lose("paralysis")
    expect(prios()).toBe("horror")
    fresh("Unnamable")
    gain("asthma", "slickness")
    prompts(2)
    gain("damagedleftarm", "damagedleftleg", "horror (4)")
    prompts(6)
    expect(prios():find("horror", 1, true)).toBeNil()
    expect(boxed("EXTINCTION")).toBe(1)
  end)

  it("a mangled arm and a mangled other limb: shield, box, and the limb that stops the kill", function()
    fresh("Unnamable")
    gain("mangledleftleg")
    expect(sent(SHIELD)).toBe(0)
    gain("mangledrightarm")
    expect(sent(SHIELD)).toBe(1)
    expect(boxed("CATASTROPHE: ARM AND LEFT LEG MANGLED - SHIELD, DO NOT ATTACK")).toBe(1)
    expect(prios()).toBe("mangledrightarm")
    gain("clumsiness") -- the next event in the same second sends no second shield
    expect(sent(SHIELD)).toBe(1)
    lose("mangledrightarm")
    expect(Algedonic.catastropheFirst()).toBeNil()
  end)

  it("two mangled arms and one leg: the leg is the shorter way out", function()
    fresh("Unnamable")
    gain("mangledleftarm", "mangledrightarm", "mangledleftleg")
    expect(ataxia_prioSlot()).toBe("mangledleftleg")
  end)

  it("a serious trauma is the other limb", function()
    fresh("Unnamable")
    gain("mangledleftarm", "serioustrauma")
    expect(sent(SHIELD)).toBe(1)
    expect(boxed("ARM AND TORSO MANGLED")).toBe(1)
    expect(prios()).toBe("mangledleftarm")
  end)

  it("when no shield can go up the box says LEAVE", function()
    fresh("Unnamable")
    gain("paralysis", "mangledleftleg", "mangledrightarm")
    expect(sent(SHIELD)).toBe(0)
    expect(boxed("MANGLED - LEAVE")).toBe(1)
  end)

  it("the prompt heartbeat asks for the same limb: no change of the slot in four seconds", function()
    fresh("Unnamable")
    gain("asthma", "anorexia")
    prompts(2)
    gain("mangledleftleg", "mangledrightarm")
    local n = #prios()
    prompts(8)
    for a in prios():sub(n + 1):gmatch("%w+") do expect(a).toBe("mangledrightarm") end
  end)

  it("the stored priorities rise at four and five stacks, and not in the bashing set", function()
    fresh("Unnamable")
    dofile(LEVI .. "ataxia/ataxia/001_Default_Curing_Prios.lua")
    local d = ataxia_defaultCuringPrios()
    expect(d.horror).toBe(9)
    expect(d.horror4).toBe(6)
    expect(d.horror5).toBe(5)
    expect(d.impatience < d.horror5 and d.paralysis < d.horror5).toBeTrue()
  end)
end)

describe("druid-incinerate-burning-line", function()
  it("the line is 50, 55 and 60% at one, two and three stacks (record 396)", function()
    for _, x in ipairs({ { "burning (1)", 50 }, { "burning (2)", 55 }, { "burning (3)", 60 }, { "burning (5)", 60 } }) do
      fresh("Druid")
      vitals(62)
      gain(x[1])
      local gap, at = Algedonic.incinerateGap()
      expect(at).toBe(x[2])
      expect(gap).toBe(62 - x[2])
    end
  end)

  it("health near the line: the fire goes first, when we burn and when the health falls later", function()
    fresh("Druid")
    vitals(80)
    gain("burning (2)")
    prompts(2)
    expect(prios()).toBe("")
    vitals(70) -- 15 above the line
    prompts(6)
    expect(prios()).toBe("burning")
    expect(boxed("INCINERATE KILLS UNDER 55% (BURNING 2)")).toBe(1)
    vitals(54)
    prompts(1)
    expect(boxed("INCINERATE KILLS NOW: UNDER 55% (BURNING 2)")).toBe(1)
  end)

  it("three hurt limbs go before the fire (EMBRACE), two do not", function()
    fresh("Druid")
    vitals(60)
    gain("damagedleftleg", "damagedrightleg", "burning (1)")
    prompts(4)
    expect(ataxia_prioSlot()).toBe("burning")
    mock.sent_commands = {}
    gain("clumsiness") -- the two legs do not take the slot on the next event
    expect(prios()).toBe("")
    gain("damagedleftarm")
    prompts(6)
    expect(ataxia_prioSlot()).toBe("damagedleftleg")
  end)

  it("with two lock afflictions up the heartbeat and the handler ask for the same thing", function()
    fresh("Druid")
    vitals(60)
    gain("asthma", "anorexia", "burning (1)")
    mock.sent_commands = {}
    prompts(8)
    for a in prios():gmatch("%w+") do expect(a).toBe("burning") end
    expect(ataxia_prioSlot()).toBe("burning")
  end)

  it("slick, no salve works: not the fire", function()
    fresh("Druid")
    vitals(60)
    gain("slickness", "burning (1)")
    prompts(2)
    expect(prios():find("burning", 1, true)).toBeNil()
  end)

  it("a fire that no Druid gave is not this kill", function()
    fresh("Magi")
    vitals(50)
    gain("burning (3)")
    prompts(2)
    expect(#boxes).toBe(0)
    expect(Algedonic.fireClose()).toBe(false)
  end)
end)

describe("druid-sylvan-attackers-not-recognised", function()
  local DRUID, SYLVAN = "determine_class/021_Druid_Class_Grab.lua", "determine_class/023_Sylvan_Class_Grab.lua"
  local function class(file, text)
    fresh(nil)
    local got
    classDetect = { setAttackerClass = function(name, c) got = name .. " " .. c end }
    row(file, text)
    return got
  end

  it("the two rows of a hydra on us", function()
    -- kb/raw/logs/ours/2026-11-06_120238_Aegoth.log, 12:04:28.659
    expect(class(DRUID, "In a furor of gnashing teeth and toxic bile, Lauryyn tears at your left arm with two of her serpentine heads.")).toBe("Lauryyn Druid")
    expect(class(DRUID, "Lauryyn's many serpentine heads lunge towards your left arm.")).toBe("Lauryyn Druid")
    -- kb/raw/logs/ours/2026-11-25_094536_Ficus.log, 09:45:47.259
    expect(class(DRUID, "Jakiro's many serpentine heads lunge towards your right leg.")).toBe("Jakiro Druid")
  end)

  it("the row of a Viridian on us", function()
    -- kb/raw/logs/ours/2026-12-02_105932_Aegoth.log
    expect(class(SYLVAN, "The thorny vines of the Viridian Murray lash out and rip into your flesh.")).toBe("Murray Sylvan")
  end)

  it("not when they hit another person", function()
    -- kb/raw/logs/2026-11-03_shikudo-group-alias.txt and -alias-2.txt
    expect(class(DRUID, "In a furor of gnashing teeth and toxic bile, Lauryyn tears at the left arm of Aegoth with two of her serpentine heads.")).toBeNil()
    expect(class(SYLVAN, "The thorny vines of the Viridian Froedine lash out and rip into Aegoth's flesh.")).toBeNil()
  end)
end)

describe("shikudo-dispatch-needs-a-tree-watch", function()
  it("prone, head and throat: the throat first, the tree once, a box", function()
    for _, class in ipairs({ "Shikudo", "Monk" }) do
      fresh(class)
      gain("damagedhead", "prone")
      expect(sent("touch tree")).toBe(0)
      gain("crushedthroat")
      expect(prios()).toBe("crushedthroat")
      expect(sent("touch tree")).toBe(1)
      expect(boxed("DISPATCH")).toBe(1)
      gain("clumsiness")
      expect(sent("touch tree")).toBe(1)
    end
  end)

  it("no tree while we are paralysed, while both arms are broken or while it is used", function()
    for _, f in ipairs({ function() gain("paralysis") end, function() gain("brokenleftarm", "brokenrightarm") end,
                         function() ataxiaTemp.usedTree = true end }) do
      fresh("Shikudo")
      f()
      gain("damagedhead", "prone", "crushedthroat")
      expect(sent("touch tree")).toBe(0)
      expect(ataxia_prioSlot()).toBe("crushedthroat")
    end
  end)

  it("standing it is no kill: no tree, no box, and two lock afflictions go first", function()
    fresh("Shikudo")
    gain("asthma", "anorexia")
    prompts(2)
    gain("damagedhead", "crushedthroat")
    prompts(6)
    expect(sent("touch tree")).toBe(0)
    expect(#boxes).toBe(0)
    expect(prios():find("crushedthroat", 1, true)).toBeNil()
  end)

  it("ready and half locked: the throat holds the slot through the heartbeat", function()
    fresh("Shikudo")
    gain("asthma", "anorexia", "damagedhead", "prone", "crushedthroat")
    expect(ataxia_prioSlot()).toBe("crushedthroat") -- at once, not on the next prompt
    mock.sent_commands = {}
    prompts(8)
    for a in prios():gmatch("%w+") do expect(a).toBe("crushedthroat") end
    expect(ataxia_prioSlot()).toBe("crushedthroat")
  end)
end)

describe("priest-two-leg-sap-absolve-clock", function()
  local function down(mana)
    fresh("Priest")
    vitals(80, mana)
    gain("damagedleftleg", "brokenrightleg", "prone")
    expect(sent(SHIELD)).toBe(0)
    now = now + 4
    lose("damagedleftleg")
  end

  it("up again after both legs, the mana going down: the shield", function()
    down(70)
    lose("prone")
    expect(sent(SHIELD)).toBe(1)
    lose("brokenrightleg")
    now = now + 5 -- the 4 s between two shields are over
    gain("clumsiness")
    expect(sent(SHIELD)).toBe(1)
  end)

  it("a sap that comes after we stood up asks again", function()
    down(90)
    lose("prone")
    vitals(80, 70)
    gain("clumsiness")
    expect(sent(SHIELD)).toBe(1)
  end)

  it("not with the mana high, not after 10 s, not after a fall on one leg", function()
    down(90)
    lose("prone")
    expect(sent(SHIELD)).toBe(0)
    down(70)
    now = now + 11
    lose("prone")
    expect(sent(SHIELD)).toBe(0)
    fresh("Priest")
    vitals(80, 70)
    gain("damagedleftleg", "prone")
    lose("prone")
    expect(sent(SHIELD)).toBe(0)
  end)
end)

describe("jester-liberate-silence", function()
  local function wrapped()
    -- The REAL send wrapper (misc_scripts/031) around the mock's send.
    ataxia_sendWrapped, ataxia_rawSend = nil, nil
    ataxia_assessFree, ataxia_contemplateFree = function() return true end, function() return true end
    dofile(LEVI .. "ataxia/misc_scripts/031_Traits.lua")
  end

  it("stuttering with a Jester on us: no automatic speech leaves the package", function()
    fresh("Jester")
    wrapped()
    gain("stuttering")
    mock.sent_commands = {}
    for _, c in ipairs({ "pt Murray: asthma", "ct Hit 1 of 3", "clt6 Murray has entered", "say Vivisect", "tell Aegoth come" }) do send(c) end
    expect(#mock.sent_commands).toBe(0)
    send("queue addclearfull freestand stand;say BrokenStarrrrrrr;legslash murray left")
    expect(table.concat(mock.sent_commands, "|")).toBe("queue addclearfull freestand stand|legslash murray left")
    mock.sent_commands = {}
    send("queue addclearfull freestand say BrokenStarrrrrrr;legslash murray left") -- speech first: the queue words stay
    expect(table.concat(mock.sent_commands, "|")).toBe("queue addclearfull freestand legslash murray left")
    mock.sent_commands = {}
    send("say BrokenStarrrrrrr;legslash murray left")
    expect(table.concat(mock.sent_commands, "|")).toBe("legslash murray left")
  end)

  it("the wings and everything that is not speech go out", function()
    fresh("Jester")
    wrapped()
    gain("stuttering")
    mock.sent_commands = {}
    ataxia.getMount = function() return "Impastus" end
    for _, c in ipairs({ "say duanathar", "say *mhaldorian Duanatharan.", "touch tree", "curing prioaff stuttering", "party", "pt",
                         "tell Impastus come here", "party join Aegoth", "clan mmc members" }) do send(c) end
    expect(#mock.sent_commands).toBe(9)
    mock.sent_commands = {}
    for _, c in ipairs({ "tell Impastusa come here", "party tell hello", "clan mmc tell Started" }) do send(c) end
    expect(#mock.sent_commands).toBe(0)
  end)

  it("another class, or no stuttering: speech goes out", function()
    for _, x in ipairs({ { "Bard", "stuttering" }, { "Jester", "clumsiness" } }) do
      fresh(x[1])
      wrapped()
      gain(x[2])
      mock.sent_commands = {}
      send("pt Murray: asthma")
      expect(sent("pt Murray: asthma")).toBe(1)
    end
  end)

  it("the stuttering is cured first, and a tied tongue before it", function()
    fresh("Jester")
    gain("stuttering")
    expect(prios()).toBe("stuttering")
    expect(boxed("DO NOT TALK")).toBe(1)
    gain("tonguetied")
    expect(prios()).toBe("stuttering,tonguetied")
    lose("tonguetied")
    expect(ataxia_prioSlot()).toBe("stuttering")
  end)

  it("two lock afflictions keep the slot", function()
    fresh("Jester")
    gain("asthma", "anorexia")
    prompts(2)
    gain("stuttering")
    prompts(6)
    expect(prios():find("stuttering", 1, true)).toBeNil()
  end)
end)

describe("the rules on a count read the form that the game sends (v4.7.562)", function()
  it("a change of the stack is a loss and a gain: the count follows, and the cure ends it", function()
    fresh("Druid")
    gain("burning (1)")
    expect(ataxia.afflictions.burning).toBe(1)
    lose("burning (1)")
    gain("burning (2)")
    expect(ataxia.afflictions.burning).toBe(2)
    lose("burning (2)")
    expect(affed("burning")).toBeFalse()
    expect(Algedonic.incinerateGap()).toBeNil()
  end)

  it("Bard, Air Lord and Psion: the older rules run, and they give way to two lock afflictions", function()
    for _, x in ipairs({ { "Bard", "crescendo (3)", "crescendo (4)", "crescendo" }, { "Airlord", "pressure (2)", "pressure (3)", "pressure" },
                         { "Psion", "unweavingmind (1)", "unweavingmind (2)", "unweavingmind" },
                         { "Psion", "unweavingbody (1)", "unweavingbody (2)", "unweavingbody" } }) do
      fresh(x[1])
      gain(x[2])
      expect(prios()).toBe("")
      lose(x[2])
      gain(x[3])
      expect(prios()).toBe(x[4])
      fresh(x[1])
      gain("asthma", "slickness")
      prompts(2)
      gain(x[3])
      prompts(6)
      expect(prios():find(x[4], 1, true)).toBeNil()
    end
  end)

  it("DECONSTRUCT: two unweavings at two go before the lock, and the heartbeat asks for the same one", function()
    for _, x in ipairs({ { "unweavingmind (3)", "unweavingbody (2)", "unweavingmind" }, { "unweavingmind (2)", "unweavingbody (2)", "unweavingbody" },
                         { "unweavingspirit (2)", "unweavingbody (2)", "unweavingbody" }, { "unweavingspirit (3)", "unweavingmind (2)", "unweavingmind" } }) do
      fresh("Psion")
      gain("asthma", "slickness", x[1], x[2])
      expect(ataxia_prioSlot()).toBe(x[3])
      mock.sent_commands = {}
      prompts(8)
      gain("paralysis") -- two steps from the kill: it keeps the slot (v4.7.560)
      for a in prios():gmatch("%w+") do expect(a).toBe(x[3]) end
      expect(ataxia_prioSlot()).toBe(x[3])
    end
    fresh("Psion")
    gain("anorexia", "unweavingmind (3)", "unweavingbody (3)")
    expect(Algedonic.unweavingFirst()).toBeNil()
  end)

  it("a spirit that was cured is 0, and 0 is not an affliction", function()
    fresh("Psion")
    gain("unweavingspirit (1)")
    lose("unweavingspirit (1)")
    gain("asthma")
    expect(prios()).toBe("")
    gain("unweavingspirit (1)")
    expect(prios()).toBe("asthma")
  end)
end)

describe("one slot: an alarm gives way", function()
  it("a cured stack in the slot does not keep it from paralysis", function()
    fresh("Druid")
    ataxiaDanger = { groupFight = function() return true end }
    vitals(62)
    gain("burning (1)")
    expect(ataxia_prioSlot()).toBe("burning")
    gain("paralysis")
    expect(ataxia_prioSlot()).toBe("burning") -- a salve: another balance
    lose("burning (1)", "paralysis")
    gain("paralysis")
    expect(ataxia_prioSlot()).toBe("paralysis")
  end)

  it("aeon goes first: no alarm takes the slot, and the tree stays", function()
    local cases = {
      { "Unnamable", "mangledleftleg", "mangledrightarm" }, { "Unnamable", "damagedleftarm", "damagedleftleg", "horror (4)" },
      { "Druid", "damagedleftleg", "damagedrightleg", "damagedleftarm" }, { "Druid", "damagedleftleg", "damagedrightleg" },
      { "Druid", "burning (3)" },
      { "Shikudo", "damagedhead", "prone", "crushedthroat" }, { "Jester", "stuttering" },
      { "Psion", "unweavingmind (2)" }, { "Psion", "unweavingbody (2)" }, { "Psion", "unweavingmind (3)", "unweavingbody (2)" },
      { "Bard", "crescendo (4)" }, { "Airlord", "pressure (3)" } }
    for _, x in ipairs(cases) do
      fresh(x[1])
      vitals(62)
      retardationOn = function() end
      gain("aeon")
      expect(prios()).toBe("aeon")
      gain(unpack(x, 2))
      prompts(6)
      expect(prios()).toBe("aeon")
      expect(Algedonic.preLockPick()).toBeNil() -- and the heartbeat gets no pick either
      expect(sent("touch tree")).toBe(0)
      lose("aeon")
      prompts(1)
      expect(prios() ~= "aeon").toBeTrue()
    end
  end)

  it("the heartbeat leaves the slot to aeon while we can smoke, and opens the lungs when we cannot", function()
    fresh("Magi")
    retardationOn = function() end
    gain("slickness", "anorexia", "aeon")
    mock.sent_commands = {}
    prompts(8)
    expect(prios()).toBe("")
    expect(ataxia_prioSlot()).toBe("aeon")
    gain("asthma")
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("a release of the old order does not take away the order for aeon", function()
    fresh("Serpent")
    retardationOn = function() end
    gain("addiction", "nausea")
    ataxia_onPrioSlot("addiction", true)
    now = now + 2
    gain("aeon")
    now = now + 0.3 -- the game has not answered yet
    lose("nausea")
    expect(sent("curing prioaff none")).toBe(0)
    expect(ataxia_prioSlot()).toBe("aeon")
  end)

  it("a level that falls under its line gives the slot back, and one order is enough while it lasts", function()
    for _, x in ipairs({ { "Psion", "unweavingmind", 2 }, { "Psion", "unweavingbody", 2 }, { "Bard", "crescendo", 4 }, { "Airlord", "pressure", 3 } }) do
      local aff, n = x[2], x[3]
      fresh(x[1])
      gain(aff .. " (" .. n .. ")", "clumsiness", "dizziness")
      expect(prios()).toBe(aff)
      now = now + 3
      lose(aff .. " (" .. n .. ")")
      expect(sent("curing prioaff none")).toBe(0)
      gain(aff .. " (" .. (n - 1) .. ")")
      expect(sent("curing prioaff none")).toBe(1)
      expect(ataxia_prioSlot()).toBeNil()
    end
  end)

  it("the fire gives the slot back when our health is 25 points over the line, not at 16", function()
    fresh("Druid")
    vitals(62)
    gain("damagedleftleg", "burning (2)")
    expect(ataxia_prioSlot()).toBe("burning")
    vitals(71)
    prompts(4)
    expect(ataxia_prioSlot()).toBe("burning")
    vitals(81)
    prompts(4)
    expect(ataxia_prioSlot()).toBeNil()
    expect(sent("curing prioaff none")).toBe(1)
  end)

  it("an order that the player typed is not taken back", function()
    fresh("Airlord")
    gain("pressure (1)")
    ataxia_onPrioSlot("pressure", true)
    gain("clumsiness")
    expect(sent("curing prioaff none")).toBe(0)
    expect(ataxia_prioSlot()).toBe("pressure")
  end)

  it("Alchemist: five sanguine tempers warn once, and the defence against the lock goes on", function()
    fresh("Alchemist")
    gain("temperedsanguine (5)", "asthma", "impatience", "clumsiness")
    expect(boxed("SANGUINE 5: LEAVE")).toBe(1)
    expect(prios():find("impatience", 1, true) ~= nil).toBeTrue()
    fresh("Alchemist")
    gain("temperedphlegmatic (6)", "impatience", "clumsiness", "dizziness")
    expect(boxed("PHLEGMATIC 6")).toBe(1)
    expect(prios()).toBe("impatience")
    lose("impatience")
    gain("asthma")
    expect(ataxia_prioSlot()).toBe("asthma")
    fresh("Alchemist")
    gain("asthma", "slickness", "impatience", "temperedphlegmatic (6)")
    prompts(2)
    mock.sent_commands = {}
    for _ = 1, 4 do gain("dizziness"); prompts(2); lose("dizziness"); prompts(2) end
    for a in prios():gmatch("%w+") do expect(a).toBe("asthma") end
  end)

  it("a Paladin is remembered for 60 s after the pyre, not for the rest of the session", function()
    fresh("Priest")
    dofile(ANTI .. "002_Damnation_Defence.lua")
    gain("pyre (1)", "damagedhead")
    expect(boxed("Pyre 1 + head broken")).toBe(1)
    lose("pyre (1)")
    now = now + 59
    gain("guilt", "spiritburn")
    expect(boxed("DAMNATION READY")).toBe(1)
    lose("guilt", "spiritburn")
    now = now + 2
    gain("guilt", "spiritburn")
    expect(boxed("DAMNATION READY")).toBe(1)
    expect(getDamnationPromptWarning()).toBe("")
    gain("burning (5)")
    expect(boxed("DAMNATION")).toBe(2) -- the WARNING for the guilt and the READY for both, and nothing after 60 s
  end)

  -- A Magi's vibration of retardation puts the same `ataxia.afflictions.aeon` up, but no elm cures it. The real trigger and
  -- the real script run here; the row is kb/raw/logs/ours/2026-11-03_081009_Froedine.log:2065.
  local SLOT_ROW = "curing_bals/012_Prioaff_Slot.lua"
  local function nowRow(a) assert(row(SLOT_ROW, "Now prioritising the " .. a .. " affliction.")) end
  local function dropRow(a) assert(row(SLOT_ROW, "[Curing]: No longer prioritising the " .. a .. " affliction.")) end
  local function slowRoom(facing)
    fresh(facing)
    retardDropDetectionTimer, partyrelay = nil, nil
    dofile(LEVI .. "ataxia/misc_scripts/004_Retardation_Management.lua")
  end
  local function slow(n)
    for _ = 1, n do
      assert(row("retardation_detection/003_Sluggish.lua", "You move sluggishly into action."))
      prompts(1)
    end
  end

  it("a room that slows us is not aeon: the heartbeat and every level rule go on", function()
    for _, x in ipairs({ { "Magi", "anorexia", "slickness", "anorexia" }, { "Bard", "crescendo", "crescendo (4)" }, { "Airlord", "pressure", "pressure (3)" },
                         { "Psion", "unweavingmind", "unweavingmind (2)" }, { "Psion", "unweavingbody", "unweavingmind (2)", "unweavingbody (2)" },
                         { "Alchemist", "impatience", "temperedphlegmatic (6)", "impatience" },
                         { "Occultist", "whisperingmadness", "whisperingmadness", "stupidity", "dementia", "vertigo" },
                         { "Serpent", "addiction", "addiction", "nausea" }, { "Shikudo", "crushedthroat", "damagedhead", "prone", "crushedthroat" },
                         { "Druid", "damagedleftleg", "damagedleftleg", "damagedrightleg", "damagedleftarm" },
                         { "Unnamable", "mangledrightarm", "mangledleftleg", "mangledrightarm" } }) do
      slowRoom(x[1])
      slow(1)
      expect(ataxia.afflictions.aeon).toBeTrue()
      gain(unpack(x, 3))
      slow(6)
      expect(x[1] .. " " .. tostring(ataxia_prioSlot())).toBe(x[1] .. " " .. x[2])
      expect(x[1] .. " " .. tostring(Algedonic.aeonUp())).toBe(x[1] .. " false")
    end
  end)

  it("in such a room the heartbeat still gets its pick from each class", function()
    slowRoom("Occultist")
    slow(1)
    gain("slickness", "paralysis")
    expect(Algedonic.preLockPick()).toBe("paralysis")
    slowRoom("Shikudo")
    slow(1)
    gain("damagedhead", "prone", "crushedthroat")
    expect(Algedonic.preLockPick()).toBe("crushedthroat")
    slowRoom("Druid")
    vitals(62)
    slow(1)
    gain("damagedleftleg", "burning (2)")
    expect(Algedonic.preLockPick()).toBe("burning")
    expect(ataxia_prioSlot()).toBe("burning")
  end)

  it("aeon in a room that slows us gets its order, and after its cure the room is only a room again", function()
    slowRoom(nil)
    slow(1)
    gain("aeon")
    expect(prios()).toBe("aeon")
    lose("aeon")
    slow(1)
    expect(ataxia.afflictions.aeon).toBeTrue()
    expect(Algedonic.aeonUp()).toBeFalse()
    gain("aeon")
    ataxia.afflictions = {} -- our own reset, with no event from the game: aeon must not hold the slot for ever
    ataxia_prioAff("asthma")
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("aeon with asthma: a level does not take the slot from the asthma", function()
    fresh("Airlord")
    retardationOn = function() end
    gain("aeon", "asthma", "pressure (3)")
    expect(ataxia_prioSlot()).toBe("asthma")
    fresh("Druid")
    retardationOn = function() end
    gain("aeon", "asthma", "damagedleftleg", "damagedrightleg")
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("slick: no salve goes on, so no mangled limb takes the slot", function()
    fresh("Unnamable")
    gain("slickness", "mangledleftleg", "mangledrightarm")
    expect(Algedonic.catastropheFirst()).toBeNil()
    expect(prios()).toBe("")
  end)

  it("a complete lock: a level that only a herb cures does not take the slot", function()
    fresh("Bard")
    gain("asthma", "slickness", "anorexia")
    mock.sent_commands = {}
    gain("crescendo (4)")
    expect(ataxia_needLockBreak()).toBeTrue()
    expect(prios()).toBe("")
  end)

  it("paralysis goes first in a room that slows us, as elsewhere", function()
    slowRoom("Psion")
    slow(1)
    gain("unweavingspirit (1)", "asthma", "paralysis")
    expect(ataxia_prioSlot()).toBe("paralysis")
  end)

  it("no handler takes the slot from aeon while we can smoke, also in a room that slows us already", function()
    for _, room in ipairs({ false, true }) do
      for _, x in ipairs({ { "Depthswalker", "hypochondria" }, { "Shaman", "impatience", "epilepsy" }, { "Pariah", "scytherus" }, { "Waterlord", "nausea" } }) do
        slowRoom(x[1])
        if room then slow(1) end
        gain("slickness", "anorexia", unpack(x, 2))
        prompts(2)
        gain("aeon")
        expect(x[1] .. " " .. ataxia_prioSlot()).toBe(x[1] .. " aeon")
        mock.sent_commands = {}
        slow(8)
        gain("dizziness")
        expect(prios()).toBe("")
        expect(ataxia_prioSlot()).toBe("aeon")
      end
    end
  end)

  it("asthma cured under aeon: the elm goes first again", function()
    slowRoom("Serpent")
    ataxiaTemp.usedTree = true
    gain("aeon", "asthma", "anorexia")
    slow(3)
    expect(ataxia_prioSlot()).toBe("anorexia")
    lose("asthma")
    expect(ataxia_prioSlot()).toBe("aeon")
    lose("aeon")
    expect(Algedonic.aeonUp()).toBeFalse()
  end)

  it("the game's full list tells of aeon too", function()
    fresh("Magi")
    raiseEvent, sent_diagnose = function() end, nil
    Algedonic.Count_My_Affs = Algedonic.Count_My_Affs or function() return 0 end
    gmcp.Char.Afflictions = { List = { { name = "aeon" }, { name = "burning (2)" } } }
    afflictionList()
    expect(Algedonic.aeonUp()).toBeTrue()
    gmcp.Char.Afflictions = { List = { { name = "burning (2)" } } }
    afflictionList()
    ataxia.afflictions.aeon = true -- the room
    expect(Algedonic.aeonUp()).toBeFalse()
  end)

  it("a handler that asks again for the same affliction says again whether it gives way to paralysis", function()
    fresh("Psion")
    gain("unweavingspirit (1)", "asthma")
    nowRow("asthma")
    gain("slickness")
    prompts(3) -- the heartbeat orders asthma, over paralysis
    lose("slickness")
    gain("paralysis")
    expect(ataxia_prioSlot()).toBe("paralysis")
    fresh("Alchemist")
    gain("impatience")
    nowRow("impatience")
    gain("temperedphlegmatic (6)", "paralysis", "clumsiness")
    expect(prios()).toBe("impatience")
  end)

  it("whispering madness with our class cure used: the heartbeat is silent, so the handler speaks", function()
    for _, x in ipairs({ { "asthma" }, { "impatience", "temperedphlegmatic (6)", "impatience" } }) do
      fresh("Alchemist")
      gain("whisperingmadness", "asthma", "slickness", unpack(x, 2))
      prompts(4)
      gain("clumsiness")
      expect(ataxia_needLockBreak()).toBeTrue()
      expect(ataxia_prioSlot()).toBe(x[1])
    end
  end)

  it("cured and back in one packet: the row of the cure comes last, and the slot is not left empty", function()
    for _, x in ipairs({ { "Airlord", "pressure", "pressure (4)", "pressure (3)" }, { "Alchemist", "impatience", "impatience", "impatience", "temperedphlegmatic (6)" } }) do
      fresh(x[1])
      if x[5] then gain(x[5]) end
      gain(x[3])
      nowRow(x[2])
      now = now + 3
      lose(x[3])
      gain(x[4])
      dropRow(x[2])
      expect(ataxia_prioSlot()).toBe(x[2])
      expect(prios()).toBe(x[2] .. "," .. x[2])
      -- The same row later, with no new affliction in front of it: the player cleared the slot, and it stays clear.
      nowRow(x[2])
      now = now + 3
      dropRow(x[2])
      expect(ataxia_prioSlot()).toBeNil()
    end
  end)

  it("given back and ordered again in one packet: the old answers do not clear the new order, and it stays ours", function()
    fresh("Airlord")
    gain("pressure (3)")
    nowRow("pressure")
    now = now + 3
    lose("pressure (3)"); gain("pressure (2)"); lose("pressure (2)"); gain("pressure (3)")
    now = now + 0.1
    dropRow("pressure"); nowRow("pressure")
    expect(prios()).toBe("pressure,none,pressure") -- and no third order
    expect(ataxia_prioSlot()).toBe("pressure")
    now = now + 2
    lose("pressure (3)"); gain("pressure (1)")
    expect(sent("curing prioaff none")).toBe(2)
    expect(ataxia_prioSlot()).toBeNil()
  end)

  it("answers in the order A, B, A, or later than half a second, leave our order ours", function()
    fresh("Psion")
    gain("unweavingmind (2)", "unweavingbody (2)"); lose("unweavingmind (2)"); gain("unweavingmind (3)")
    now = now + 0.1
    for a in prios():gmatch("%w+") do nowRow(a) end
    expect(ataxia_prioSlot()).toBe("unweavingmind")
    now = now + 3
    lose("unweavingbody (2)"); gain("unweavingbody (1)"); lose("unweavingmind (3)"); gain("unweavingmind (1)")
    expect(sent("curing prioaff none")).toBe(1)
    fresh("Serpent")
    gain("addiction"); ataxia_prioAff("clumsiness"); gain("nausea")
    now = now + 0.7
    nowRow("clumsiness"); nowRow("addiction")
    lose("nausea")
    expect(sent("curing prioaff none")).toBe(1)
    fresh("Firelord")
    ataxia.afflictions.asthma = true
    ataxia_prioAff("asthma", true); ataxia_prioAff("clumsiness", true); ataxia_prioAff("asthma", true)
    nowRow("asthma"); nowRow("clumsiness"); nowRow("asthma")
    gain("paralysis") -- the order still gives way
    expect(ataxia_prioSlot()).toBe("paralysis")
  end)

  it("a row for an order that is not of the last 3 s is the player's", function()
    fresh("Airlord")
    gain("pressure (3)")
    nowRow("pressure")
    now = now + 5
    nowRow("clumsiness"); nowRow("pressure")
    lose("pressure (3)"); gain("pressure (1)")
    expect(sent("curing prioaff none")).toBe(0)
  end)

  it("a Druid who is not the one we defend against: the box, and no order in the slot", function()
    fresh("Serpent")
    classDetect.state.hits.lauryyn = { class = "Druid", seq = 0 }
    vitals(62)
    gain("asthma", "anorexia", "burning (3)")
    prompts(8)
    expect(prios():find("burning", 1, true)).toBeNil()
    expect(boxed("INCINERATE KILLS UNDER 60%")).toBe(1)
  end)

  it("Serpent and Priest: with two lock afflictions up the slot does not change on each event", function()
    for _, x in ipairs({ { "Serpent", "impatience" }, { "Serpent", "hypochondria" }, { "Serpent", "fratricide", "scytherus" },
                         { "Priest", "guilt" }, { "Priest", "spiritburn", "tenderskin" } }) do
      fresh(x[1])
      ataxiaTemp.usedTree = true
      gain("asthma", "slickness", unpack(x, 2))
      prompts(2)
      mock.sent_commands = {}
      for _ = 1, 4 do
        gain("dizziness")
        prompts(2)
        lose("dizziness")
        prompts(2)
      end
      for a in prios():gmatch("%w+") do expect(a).toBe("asthma") end
      expect(ataxia_prioSlot()).toBe("asthma")
    end
  end)

  it("the Priest's shield goes up with two lock afflictions up too", function()
    fresh("Priest")
    ataxia_shieldWaitsForLockBreak = function() return false end
    gain("asthma", "slickness", "guilt", "spiritburn")
    expect(sent(SHIELD) >= 1).toBeTrue()
  end)

  it("two mangled arms and a serious trauma: the torso is the shorter way out", function()
    fresh("Unnamable")
    hits["left leg"] = 1 -- a leg one hit from a break is not mangled
    gain("mangledleftarm", "mangledrightarm", "serioustrauma")
    expect(ataxia_prioSlot()).toBe("serioustrauma")
  end)

  it("the horror order goes back when the limbs are safe, not while a stack changes", function()
    fresh("Unnamable")
    gain("damagedleftarm", "damagedleftleg", "horror (3)")
    expect(ataxia_prioSlot()).toBe("horror")
    lose("horror (3)")
    gain("horror (4)")
    expect(sent("curing prioaff none")).toBe(0)
    expect(prios()).toBe("horror")
    lose("damagedleftarm")
    expect(sent("curing prioaff none")).toBe(1)
    expect(ataxia_prioSlot()).toBeNil()
  end)

  it("the late answer to an order that we took back does not fill the slot", function()
    fresh("Serpent")
    gain("addiction", "nausea")
    lose("nausea")
    ataxia_onPrioSlot("addiction", true) -- "Now prioritising the addiction affliction."
    expect(ataxia_prioSlot()).toBeNil()
    now = now + 0.6
    ataxia_onPrioSlot("addiction", true) -- a later one is an order of the player
    expect(ataxia_prioSlot()).toBe("addiction")
  end)

  it("no shield while something binds us (record 1476): the box says LEAVE", function()
    for _, bind in ipairs({ "entangled", "webbed", "impaled", "transfixation" }) do
      fresh("Unnamable")
      gain(bind, "mangledleftleg", "mangledrightarm")
      expect(sent(SHIELD)).toBe(0)
      expect(select(2, Algedonic.killShield())).toBe(bind)
      expect(boxed("MANGLED - LEAVE")).toBe(1)
    end
  end)
end)

describe("a Blademaster's double leg break does not flip the sip order", function()
  it("prone on two damaged legs: no alias, no tumble", function()
    fresh("Blademaster")
    local run = {}
    expandAlias = function(s) run[#run + 1] = s end
    gain("damagedleftleg", "damagedrightleg", "prone")
    expect(#run).toBe(0)
    expect(sent("tumble n")).toBe(0)
  end)
end)

describe("three small faults of the same sweep", function()
  it("`aeon` and `aeonb` both run (the alias took only `aeonb`, so its other half was dead)", function()
    local src = read("src_new/aliases/levi_ataxia/for_levi/levi_062424/depthswalker/011_Aeon.lua")
    local regex, body = src:match("\nregex: ([^\n]+)\n"), src:match("%]%]%-%-\n(.*)$")
    for _, x in ipairs({ { "aeon", "queue addclear free chrono aeon Murray" }, { "aeonb", "queue addclear free chrono aeon Murray boost" } }) do
      fresh(nil)
      matches = TL.captures({ { pat = regex, type = 1 } }, x[1])
      expect(matches ~= nil and matches ~= false).toBeTrue()
      assert((loadstring or load)(body, "=aeon"))()
      expect(mock.sent_commands[1]).toBe(x[2])
    end
    expect(TL.captures({ { pat = regex, type = 1 } }, "aeons") or false).toBe(false)
  end)

  it("dissonance counts from zero after a reload", function()
    fresh(nil)
    mydissonance = nil
    expect(row("curing_tricks/004_Add_Dissonance.lua", "Your body continues to vibrate with a dissonant hum.")).toBeTrue()
    expect(mydissonance).toBe(1)
  end)

  it("a flail on the head: no second healthleech call for one that we know", function()
    fresh(nil)
    local told = 0
    tarAffed = function() told = told + 1 end
    for _, known in ipairs({ false, true }) do
      tAffs.healthleech = known or nil
      -- modelled on the pattern: no log of ours has the row
      expect(row("expend_afflictions/008_DWB_Head_-_Affliction_-_Flails.lua", "You feel your blow land with a brutal crunch to the side of Murray's head.")).toBeTrue()
    end
    expect(told).toBe(1)
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
table.contains = tableContains
mock.reset()
if not ok then error(err, 0) end
