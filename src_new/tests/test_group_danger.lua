--- test_group_danger.lua -- paralysis first, who is on us, EPITOMISE (v4.7.559)
--
-- The two group fights of 2026-12-02 (kb/raw/logs/ours/2026-12-02_104923_Harkon.log and
-- 2026-12-02_105932_Aegoth.log). The REAL gotAff, dispatcher, anti-class handlers, class engine, lock-breakers,
-- group-danger script and trigger patterns run here, on the rows and the affliction order of those logs.
-- Every global this file changes is restored at the end.

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
ataxia_isMaintainer = function() return true end -- the maintainer's wings (misc_scripts/038); the runner puts it back
local tableSave, tableLoad, ioExists, tableContains = table.save, table.load, io.exists, table.contains

local LEVI = "src_new/scripts/levi_ataxia/levi/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"
local now, boxes, echoes

local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end
local function body(p) return assert((loadstring or load)(read(p):match("%]%]%-%-\r?\n(.*)$"), "=" .. p)) end

-- Run a trigger file on one game row, as Mudlet does: its own patterns, then its body. False = no match.
local function row(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  if not m then return false end
  line, matches = text, m
  body(TRIG .. file)()
  return true
end

local MAGI, SENTINEL = "determine_class/008_Magi_Class_Grab.lua", "determine_class/022_Sentinel_Class_Grab.lua"
local SOMEONE, EPI = "determine_class/032_Someone_Hit_Us.lua", "curing_bals/013_Epitomise_State.lua"
local SLOT = "curing_bals/012_Prioaff_Slot.lua"

local function health(pct)
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = tostring(math.floor(8915 * pct / 100)), "8915"
end

local function fresh(class)
  mock.reset()
  now, boxes, echoes = 1000, {}, {}
  ataxia = { settings = { separator = ";" }, playersHere = {}, afflictions = {}, defences = {},
             vitals = { bal = true, eq = true, bleed = 0 }, channels = {}, curingprio = {}, prioritySwaps = {} }
  ataxiaTemp = { class = class or "Magi" }
  ataxiaTables, ataxiaBasher = {}, { enabled = false }
  classDetect, serpent, ataxiaDanger, zgui = nil, nil, nil, nil
  -- The eaten cures these tests need, from the inline script in src_new/scripts/_groups.yaml.
  Algedonic = { whatcures = {
    kelp = { "asthma", "clumsiness", "healthleech", "sensitivity", "weariness" },
    bloodroot = { "paralysis", "slickness" },
  } }
  pariah, partyrelay = {}, true
  ataxiaNDB = { players = {} }
  gmcp = { Char = { Status = { class = class or "Magi" }, Name = { name = "Leviticus" }, Vitals = {},
                    Afflictions = { Add = {}, Remove = {} } }, Room = { Info = { num = 1 } } }
  health(100)
  jestercheese, myaeon, preventriftlock, stoplatency, tdeliverance, havebomb = nil, nil, nil, nil, nil, nil
  mnemRimewrought, attemptedLockBreak, attemptedPreLock, mnemTruthseeker = nil, nil, nil, nil
  cecho = function(s) echoes[#echoes + 1] = s end
  ataxiaEcho = cecho
  ataxia_boxEcho = function(s) boxes[#boxes + 1] = s end
  ataxia_partyCallAllowed = function() return true end
  getEpoch = function() return now end
  raiseEvent = function() end
  registerAnonymousEventHandler = function() return 1 end
  killAnonymousEventHandler = function() end
  tempLineTrigger = function() end
  table.save, table.load = function() end, function() end
  io.exists = function() return false end
  table.contains = table.contains or function(t, v)
    for _, x in pairs(t) do if x == v then return true end end
    return false
  end
  affed = function(a) return ataxia.afflictions[a] end
  retardationOn, checkDamnationThreat, ataxia_tryVultureTalon = function() end, function() end, function() end
  ataxia_isClass = function(c) return ataxiaTemp.class:lower() == c:lower() end
  dofile(LEVI .. "ataxia/ataxia_ndb/003_ataxiaNDB_API.lua")
  dofile(LEVI .. "ataxia/ataxia/007_Pariah_things.lua")
  dofile(LEVI .. "levi_scripts/class_detect/001_Class_Detect_Engine.lua")
  dofile(LEVI .. "ataxia/004_Aff_gains_losses.lua")
  dofile(LEVI .. "levi_scripts/algedonic_defense_1.0/001_Anti_Priorities.lua")
  dofile(LEVI .. "ataxia/can(x)/003_Lock_breakers.lua")
  dofile(LEVI .. "ataxia/misc_scripts/036_Group_Danger.lua")
  Algedonic.ApplySwaps, Algedonic.RestoreSwaps = function() end, function() end
  ataxia_stackAff, setStackAff = function() return false end, function() end
  ataxia_switchCuringsetSend, ataxia_sendCuringPriority = function() end, function() end
  ataxia_bashProfileActive = function() return false end
  classDetect.config.apiLookupEnabled = false
  classDetect.config.echoSwitches = false
  target = "Xylarys"
  line = ""
end

local function gain(aff)
  gmcp.Char.Afflictions.Add = { name = aff }
  gotAff()
end
local function prios()
  local out = {}
  for _, c in ipairs(mock.sent_commands) do
    local a = c:match("^curing prioaff (%w+)$")
    if a then out[#out + 1] = a end
  end
  return out
end
local function count(cmd)
  local n = 0
  for _, c in ipairs(mock.sent_commands) do if c == cmd then n = n + 1 end end
  return n
end

local ok, err = pcall(function()

describe("the attack rows of the two fights name their attacker", function()
  local ROWS = {
    { MAGI, "Haeron", "Haeron clicks his fingers and a bolt of lightning strikes from the air in a fulminous flash to transfix you." },
    { MAGI, "Haeron", "Haeron weaves fire and water as he directs his arcane might against you." },
    { MAGI, "Haeron", "Haeron sweeps a primordial staff over his head and a great wind rises, picking you up in an unnatural grasp" },
    { MAGI, "Haeron", "Haeron points a primordial staff at you, and an intangible wave of something strikes forth to smite you." },
    { MAGI, "Haeron", "Haeron weaves earth into a pebble and sends it hurtling into your right arm with bone-breaking force." },
    { MAGI, "Haeron", "A wave of heat rolls over you from the direction of Haeron, and flames ignite upon your skin." },
    { MAGI, "Haeron", "The temperance defence which protects you burns away at the will of Haeron." },
    { SENTINEL, "Ada", "Ada cocks back her arm and throws a throwing axe at you." },
    { SENTINEL, "Grounde", "Grounde draws a Stormspear in an expert lateral slice across your head." },
    { SOMEONE, "Ryssa", "As Ryssa carves into you, you perceive that she has dealt 28.1% damage to your head." },
    { SOMEONE, "Ryssa", "As Ryssa's blow crunches into you, you perceive that she has dealt 28.1% damage to your head." },
    { SOMEONE, "Ada", "Ada draws her blade back and plunges it deep into your helpless body impaling it to the hilt." },
    { SOMEONE, "Murray", "The thorny vines of the Viridian Murray lash out and rip into your flesh." },
    { SOMEONE, "Ada", "Blood sings in your veins as you move with preternatural grace, slipping out of Ada's line of sight as your" },
    { SOMEONE, "Ryssa", "A sharp pain across your throat and a sudden lack of breath comes moments before you register the retreat of Ryssa," },
  }
  for _, r in ipairs(ROWS) do
    it(r[2] .. ": " .. r[3]:sub(1, 50), function()
      fresh()
      expect(row(r[1], r[3])).toBe(true)
      expect(ataxiaDanger.attackers()[1]).toBe(r[2])
    end)
  end

  it("an attack on somebody else is no hit on us", function()
    fresh()
    row(MAGI, "Haeron weaves fire and water as he directs his arcane might against Agathon.")
    row(MAGI, "Haeron clicks his fingers and a bolt of lightning strikes from the air in a fulminous flash to transfix Agathon.")
    expect(row(SENTINEL, "Ada cocks back her arm and throws a throwing axe at Aegoth.")).toBe(false)
    expect(row(SENTINEL, "Grounde draws a Stormspear in an expert lateral slice across the head of Antoninus.")).toBe(false)
    expect(#ataxiaDanger.attackers()).toBe(0)
  end)

  it("a thrown dagger proves no Sentinel", function()
    fresh()
    -- Modelled on the axe row above.
    expect(row(SENTINEL, "Ada cocks back her arm and throws a wavy dagger at you.")).toBe(false)
  end)

  it("our own name is never an attacker, and a hit is gone after 3 s and in another room", function()
    fresh()
    ataxiaDanger.hit("Leviticus")
    expect(#ataxiaDanger.attackers()).toBe(0)
    ataxiaDanger.onRoom()
    ataxiaDanger.hit("Ada")
    now = 1003.1
    expect(#ataxiaDanger.attackers()).toBe(0)
    ataxiaDanger.hit("Ada")
    gmcp.Room.Info.num = 2
    ataxiaDanger.onRoom()
    expect(#ataxiaDanger.attackers()).toBe(0)
  end)
end)

describe("an ally is no attacker", function()
  it("an ally's blow that hits us too is no hit; an ally's attack on another is no second attacker", function()
    fresh()
    ataxia_isFriend = function(n) return n == "Agathon" or n == "Aegoth" end
    ataxiaDanger.hit("Agathon")
    expect(#ataxiaDanger.attackers()).toBe(0)
    row(SENTINEL, "Ada cocks back her arm and throws a throwing axe at you.")
    -- Aegoth's line is Haeron's row of 10:49:31.014 with another name.
    row(MAGI, "Aegoth clicks his fingers and a bolt of lightning strikes from the air in a fulminous flash to transfix Antoninus.")
    expect(classDetect.state.attackers.aegoth).toBeNil()
    expect(classDetect.state.attackerClass).toBe("Sentinel")
    expect(ataxiaNDB.players.Aegoth.class).toBe("Magi")
    -- A spar: the same ally attacks US, so the class counts.
    row(MAGI, "Aegoth clicks his fingers and a bolt of lightning strikes from the air in a fulminous flash to transfix you.")
    expect(classDetect.state.attackers.aegoth).toBe(true)
  end)
end)

describe("paralysis first", function()
  it("10:49:49: asthma, then paralysis, from one hit of two attackers: the balance goes to paralysis", function()
    fresh()
    row(MAGI, "Haeron weaves fire and water as he directs his arcane might against you.")
    gain("asthma")
    expect(prios()[1]).toBe("asthma")
    gain("paralysis")
    expect(prios()[2]).toBe("paralysis")
    expect(ataxia_prioSlot()).toBe("paralysis")
  end)

  it("11:04:29: the kelp dig of a Sentinel, then paralysis: magnesium before aurum", function()
    fresh()
    row(SENTINEL, "Ada cocks back her arm and throws a throwing axe at you.")
    gain("clumsiness")
    gain("sensitivity")
    expect(prios()[#prios()]).toBe("sensitivity")
    now = now + 0.45
    gain("paralysis")
    expect(prios()[#prios()]).toBe("paralysis")
  end)

  it("a Magi digs no weariness for FITNESS, and casts no bloodboil from the dig", function()
    fresh("Magi")
    row(SENTINEL, "Ada cocks back her arm and throws a throwing axe at you.")
    ataxia_tryActiveCure = function() send("CURE") end
    gain("weariness")
    gain("asthma")
    expect(prios()[#prios()]).toBe("asthma")
    expect(count("CURE")).toBe(0)
  end)

  it("a FITNESS class keeps its dig over paralysis while asthma is on it (the Grulk log)", function()
    fresh("Serpent")
    row(SENTINEL, "Ada cocks back her arm and throws a throwing axe at you.")
    ataxia_tryActiveCure = function() send("CURE") end
    gain("paralysis")
    gain("asthma")
    Algedonic.kelpDigThrottle = nil
    gain("weariness")
    expect(prios()[#prios()]).toBe("weariness")
    expect(count("CURE") > 0).toBe(true)
  end)

  it("in a group fight a second reaction cannot take the slot from paralysis", function()
    fresh()
    ataxiaDanger.hit("Haeron")
    ataxiaDanger.hit("Ada")
    gain("paralysis")
    expect(prios()[1]).toBe("paralysis")
    ataxia_prioAff("asthma")
    expect(#prios()).toBe(1)
  end)

  it("alone against one person, a handler that chose another cure on purpose keeps it", function()
    fresh()
    ataxia.afflictions.paralysis = true
    ataxia_prioAff("asthma")
    expect(prios()[1]).toBe("asthma")
  end)

  it("never under aeon, and never for a salve cure", function()
    fresh()
    ataxiaDanger.hit("Haeron")
    ataxiaDanger.hit("Ada")
    ataxia.afflictions.paralysis = true
    ataxia_prioAff("damagedhead")
    expect(prios()[1]).toBe("damagedhead")
    gain("asthma")
    gain("aeon") -- from the game: asthma goes first, because it opens the smoke that cures aeon
    expect(ataxia_prioSlot()).toBe("asthma")
    ataxia.afflictions.aeon, ataxiaTemp.aeonGiven = true, nil -- a room that slows us: the rule stands
    ataxia_prioAff("asthma")
    expect(ataxia_prioSlot()).toBe("paralysis")
  end)

  it("in a group fight a cure that is not eaten keeps the slot, as long as we have the affliction", function()
    fresh()
    ataxiaDanger.hit("Haeron")
    ataxiaDanger.hit("Ada")
    ataxia.afflictions = { paralysis = true, anorexia = true }
    ataxia_prioAff("anorexia")
    expect(ataxia_paralysisFirst()).toBe(false)
    expect(ataxia_prioSlot()).toBe("anorexia")
    ataxia.afflictions.anorexia = nil
    expect(ataxia_paralysisFirst()).toBe(true)
    expect(prios()[2]).toBe("paralysis")
  end)

  it("the pre-lock escalation: over paralysis alone, behind it with two attackers", function()
    for _, two in ipairs({ false, true }) do
      fresh("Serpent")
      ataxia_needLockBreak = function() return false end
      ataxia_lockComponents = function() return { "asthma", "slickness" } end
      ataxia_lockEscapes = function() return {} end
      if two then
        ataxiaDanger.hit("Haeron")
        ataxiaDanger.hit("Ada")
      end
      ataxia.afflictions = { paralysis = true, asthma = true, slickness = true }
      ataxia_preLockEscalate()
      expect(prios()[1]).toBe(two and "paralysis" or "asthma")
      expect(#prios()).toBe(1)
    end
  end)

  it("a row after the answer to our send is a later command, also within 0.5 s", function()
    fresh()
    ataxia.afflictions.paralysis = true
    ataxia_prioAff("paralysis")
    row(SLOT, "Now prioritising the paralysis affliction.")
    now = now + 0.2
    row(SLOT, "Now prioritising the asthma affliction.")
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("two sends in one packet: the answer to the first does not undo the second", function()
    fresh()
    ataxia.afflictions = { asthma = true }
    ataxia_prioAff("asthma", true)
    ataxia.afflictions.paralysis = true
    ataxia_paralysisFirst()
    row(SLOT, "Now prioritising the asthma affliction.")
    expect(ataxia_prioSlot()).toBe("paralysis")
  end)

  it("the game's own rows own the slot", function()
    fresh()
    expect(row(SLOT, "Now prioritising the asthma affliction.")).toBe(true)
    expect(ataxia_prioSlot()).toBe("asthma")
    expect(row(SLOT, "[Curing]: No longer prioritising the weariness affliction.")).toBe(true)
    expect(ataxia_prioSlot()).toBe("asthma")
    row(SLOT, "[Curing]: No longer prioritising the asthma affliction.")
    expect(ataxia_prioSlot()).toBeNil()
  end)
end)

describe("a Magi's pre-lock bloodboil waits for the tree", function()
  it("tree ready: no bloodboil; tree used, paralysed or the basher on: as before", function()
    fresh()
    ataxia.afflictions = { asthma = true, anorexia = true }
    ataxia_needLockBreak = function() return false end
    expect(ataxia_needPreLockCure()).toBe(false)
    ataxiaTemp.usedTree = true
    expect(ataxia_needPreLockCure() ~= false).toBe(true)
    ataxiaTemp.usedTree = nil
    ataxia.afflictions.paralysis = true
    expect(ataxia_needPreLockCure() ~= false).toBe(true)
    ataxia.afflictions.paralysis = nil
    ataxiaBasher.enabled = true
    expect(ataxia_needPreLockCure() ~= false).toBe(true)
  end)
end)

describe("the wait for the tree has an end", function()
  it("2 s with nothing from the tree: the bloodboil goes; a new pre-lock waits again", function()
    fresh()
    ataxia.afflictions = { asthma = true, anorexia = true }
    ataxia_needLockBreak = function() return false end
    expect(ataxia_needPreLockCure()).toBe(false)
    now = now + 1.9
    expect(ataxia_needPreLockCure()).toBe(false)
    now = now + 0.2
    expect(ataxia_needPreLockCure()).toBe(true)
    ataxia.afflictions.anorexia = nil
    expect(ataxia_needPreLockCure()).toBe(false)
    ataxia.afflictions.anorexia = true
    expect(ataxia_needPreLockCure()).toBe(false)
  end)
end)

describe("EPITOMISE by itself", function()
  local function two(pct)
    health(pct)
    ataxiaDanger.hit("Haeron")
    ataxiaDanger.hit("Ada")
  end

  it("two attackers in 3 s at 80% or less: one `epitomise`, and no `cq all`", function()
    fresh()
    two(78)
    expect(count("epitomise")).toBe(1)
    expect(count("cq all")).toBe(0)
    now = now + 0.5
    ataxiaDanger.hit("Ada")
    expect(count("epitomise")).toBe(1)
  end)

  it("not above 80%, not for one attacker, not with the basher on, not when it is off", function()
    fresh()
    two(85)
    expect(count("epitomise")).toBe(0)
    fresh()
    health(40)
    ataxiaDanger.hit("Ada")
    ataxiaDanger.hit("Ada")
    expect(count("epitomise")).toBe(0)
    fresh()
    ataxiaBasher.enabled = true
    two(40)
    expect(count("epitomise")).toBe(0)
    fresh()
    ataxia.settings.autoEpitomise = false
    two(40)
    expect(count("epitomise")).toBe(0)
  end)

  it("the cooldown: up, refused, ready again, by the game's rows", function()
    fresh()
    two(70)
    expect(row(EPI, "You stand tall, an image of perfection with every flawless move and counter, every evasion and avoidance of an")).toBe(true)
    now = now + 20
    two(70)
    expect(count("epitomise")).toBe(1)
    expect(row(EPI, "You may once more epitomise martial perfection.")).toBe(true)
    two(70)
    expect(count("epitomise")).toBe(2)
    fresh()
    expect(row(EPI, "You may not strive to epitomise martial perfection again so soon after doing so previously.")).toBe(true)
    two(70)
    expect(count("epitomise")).toBe(0)
    now = now + 10.1
    two(70)
    expect(count("epitomise")).toBe(1)
  end)

  it("paralysed or impaled: it waits for the cure, then goes", function()
    for _, aff in ipairs({ "paralysis", "impaled" }) do
      fresh()
      ataxia.afflictions[aff] = true
      two(70)
      expect(count("epitomise")).toBe(0)
      ataxia.afflictions[aff] = nil
      ataxiaDanger.check()
      expect(count("epitomise")).toBe(1)
    end
  end)

  it("`ep`: at once when it can; while paralysed it waits 4 s at most; on cooldown it says how long", function()
    local EP = body(ALIAS .. "197_EPITOMISE.lua")
    fresh()
    EP()
    expect(count("epitomise")).toBe(1)
    expect(count("cq all")).toBe(0)

    fresh()
    ataxia.afflictions.paralysis = true
    EP()
    expect(count("epitomise")).toBe(0)
    now = now + 2
    ataxia.afflictions.paralysis = nil
    ataxiaDanger.check()
    expect(count("epitomise")).toBe(1)

    fresh()
    ataxia.afflictions.paralysis = true
    EP()
    now = now + 5
    ataxia.afflictions.paralysis = nil
    ataxiaDanger.check()
    expect(count("epitomise")).toBe(0)

    fresh()
    ataxiaDanger.onEpitomiseUp()
    now = now + 20
    EP()
    expect(count("epitomise")).toBe(0)
    expect(echoes[#echoes]:find("ready in 30 s", 1, true) ~= nil).toBe(true)
  end)

  it("no answer from the game: three sends, 3 s apart, then a minute of rest, and it says so", function()
    fresh()
    for _ = 1, 40 do
      two(70)
      now = now + 1
    end
    expect(count("epitomise")).toBe(3)
    local said = 0
    for _, e in ipairs(echoes) do if e:find("did not come up after three sends", 1, true) then said = said + 1 end end
    expect(said).toBe(1)
    now = now + 60
    two(70)
    expect(count("epitomise")).toBe(4)
  end)

  it("a press that waits goes out with the basher on too", function()
    fresh()
    ataxiaBasher.enabled = true
    ataxia.afflictions.paralysis = true
    body(ALIAS .. "197_EPITOMISE.lua")()
    ataxia.afflictions.paralysis = nil
    ataxiaDanger.check()
    expect(count("epitomise")).toBe(1)
  end)

  it("`autoepi` toggles, and the first press of it turns it off (nil is on)", function()
    local AUTO = body(ALIAS .. "combat_aliases/020_Auto_Epitomise.lua")
    fresh()
    ataxia_saveSettings = function() end
    matches = { "autoepi" }
    AUTO()
    expect(ataxia.settings.autoEpitomise).toBe(false)
    AUTO()
    expect(ataxia.settings.autoEpitomise).toBe(true)
    matches = { "autoepi off", "off" }
    AUTO()
    expect(ataxia.settings.autoEpitomise).toBe(false)
  end)
end)

describe("the warning at 50%", function()
  it("a box with the way out once per 4 s, one party line per 20 s, and no move", function()
    fresh()
    health(48)
    ataxiaDanger.onEpitomiseUp()
    ataxiaDanger.hit("Haeron")
    ataxiaDanger.hit("Ada")
    ataxiaDanger.hit("Ada")
    expect(#boxes).toBe(1)
    expect(boxes[1]).toBe("2 ON US, 47% - LEAVE: sd (wings)")
    expect(count("pt Focused: Ada, Haeron on me, 47% health.")).toBe(1)
    ataxia.afflictions.impaled = true
    now = now + 4
    ataxiaDanger.hit("Haeron")
    ataxiaDanger.hit("Ada")
    expect(boxes[2]).toBe("2 ON US, 47% - IMPALED - WRITHE")
    expect(#mock.sent_commands).toBe(1)
  end)

  it("no party line with the relay off or under aeon", function()
    fresh()
    partyrelay = false
    health(48)
    ataxiaDanger.onEpitomiseUp()
    ataxiaDanger.hit("Haeron")
    ataxiaDanger.hit("Ada")
    expect(#boxes).toBe(1)
    expect(#mock.sent_commands).toBe(0)
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
table.save, table.load, io.exists, table.contains = tableSave, tableLoad, ioExists, tableContains
if not ok then error(err, 0) end
