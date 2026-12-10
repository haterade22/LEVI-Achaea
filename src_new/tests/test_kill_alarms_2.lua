--- test_kill_alarms_2.lua -- the defences of v4.7.563: PULP, CALCIFY, the MUDSLIDE, disloyalty, the brand, DISTRACT, WRENCH
---
--- As test_kill_alarms.lua: the REAL scripts, trigger patterns and trigger bodies on the live path (the game's affliction
--- event, gotAff / lostAff, the class handler, the paralysis rule, the prompt heartbeat, the health event). Each block names
--- the finding in kb/classleads/findings.json. Every global this file changes is restored at the end (one shared Lua state).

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

-- A stack changes in two events: the old level goes, then the new one comes (ours/2026-12-02_105932_Aegoth.log:3805).
local function stack(aff, from, to)
  if from then lose(aff .. " (" .. from .. ")") end
  gain(aff .. " (" .. to .. ")")
end
local function at(hp) vitals(hp); onVitals() end

local ok, err = pcall(function()

describe("general-dwb-pulp-fracture-threshold", function()
  local INSERT, REMOVE = "curing queue insert 1 health to head", "curing queue remove health to head"
  local function dwb(hp)
    fresh("Infernal")
    classDetect.state.attackerSpec = "DWB"
    vitals(hp)
    stack("skullfractures", nil, 2)
  end

  it("at three fractures, and under the 70% where the server stops, one application goes into its queue", function()
    dwb(60)
    expect(sent(INSERT)).toBe(0)
    stack("skullfractures", 2, 3)
    prompts(3)
    expect(sent(INSERT)).toBe(1)
    expect(boxed("SKULL FRACTURES 3 OF 5: ONE COMBO TO PULP")).toBe(1)
    expect(prios()).toBe("")
  end)

  it("above 70% the server does it, and under 40% the sip goes first", function()
    for _, x in ipairs({ { 71, 0 }, { 69, 1 }, { 41, 1 }, { 39, 0 } }) do
      dwb(x[1])
      stack("skullfractures", 2, 4)
      expect(sent(INSERT)).toBe(x[2])
    end
  end)

  it("an order that waits goes out when our health falls under the floor: the elixir is for the sip", function()
    for _, x in ipairs({ { 4, 39 }, { 5, 24 } }) do
      dwb(60)
      stack("skullfractures", 2, x[1])
      at(x[2] + 2)
      expect(sent(REMOVE)).toBe(0)
      lose("skullfractures (" .. x[1] .. ")")        -- the half of a stack change: the floor stays that of the last count
      expect(sent(REMOVE)).toBe(0)
      gain("skullfractures (" .. x[1] .. ")")
      at(x[2])
      expect(sent(REMOVE)).toBe(1)
      prompts(3)
      expect(sent(REMOVE)).toBe(1)
      expect(sent(INSERT)).toBe(1)
    end
  end)

  it("at five it goes out down to 25%", function()
    for _, x in ipairs({ { 30, 1 }, { 24, 0 } }) do
      dwb(x[1])
      stack("skullfractures", 2, 5)
      expect(sent(INSERT)).toBe(x[2])
      expect(boxed("PULP KILLS WHEN YOU FALL")).toBe(1)
    end
  end)

  it("our health alone can start it, without a new affliction", function()
    dwb(90)
    stack("skullfractures", 2, 3)
    expect(sent(INSERT)).toBe(0)
    at(65)
    expect(sent(INSERT)).toBe(1)
  end)

  -- A tree or a class cure can take the fracture, and then the order still waits in the server's queue.
  it("one fracture less: the order goes out, and the next one is a new order", function()
    dwb(60)
    stack("skullfractures", 2, 4)
    stack("skullfractures", 4, 3)
    expect(sent(REMOVE)).toBe(1)
    expect(sent(INSERT)).toBe(2)
    expect(mock.sent_commands[#mock.sent_commands]).toBe(INSERT)
    stack("skullfractures", 3, 2)
    expect(sent(REMOVE)).toBe(2)
    prompts(20)
    expect(sent(REMOVE)).toBe(2)
    expect(sent(INSERT)).toBe(2)
  end)

  it("one more hit while the order waits does not hide that the server used it", function()
    dwb(60)
    stack("skullfractures", 2, 3)
    stack("skullfractures", 3, 5)
    stack("skullfractures", 5, 4)
    expect(sent(INSERT)).toBe(2)
    expect(sent(REMOVE)).toBe(1)
  end)

  it("the order goes out of the queue when our health is back, or when it is old", function()
    dwb(60)
    stack("skullfractures", 2, 3)
    for _, hp in ipairs({ 71, 69, 74, 68 }) do at(hp) end -- around the 70%: no back and forth
    expect(sent(REMOVE)).toBe(0)
    expect(sent(INSERT)).toBe(1)
    at(75)
    expect(sent(REMOVE)).toBe(1)
    dwb(60)
    stack("skullfractures", 2, 3)
    wait(6.5)
    onVitals()
    expect(sent(REMOVE)).toBe(1)
  end)

  it("prone with five fractures, or with a mangled head: the red box", function()
    for _, x in ipairs({ { "skullfractures (5)", "5 SKULL FRACTURES" }, { "mangledhead", "HEAD MANGLED" } }) do
      fresh("Infernal")
      classDetect.state.attackerSpec = "DWB"
      gain(x[1])
      expect(boxed("PULP: PRONE")).toBe(0)
      gain("prone")
      expect(boxed("PULP: PRONE, " .. x[2] .. " - STAND")).toBe(1)
    end
  end)

  it("a Two Handed knight and other classes cannot PULP; a knight of an unknown kind can", function()
    for _, x in ipairs({ { "Infernal", "2H", 0 }, { "Infernal", false, 1 }, { "Serpent", false, 0 } }) do
      fresh(x[1])
      classDetect.state.attackerSpec = x[2] or nil
      vitals(60)
      gain("skullfractures (4)")
      expect(sent(INSERT)).toBe(x[3])
      expect(#boxes).toBe(x[3])
    end
  end)

  it("not under aeon: each order costs us a second", function()
    dwb(60)
    retardationOn = function() end
    gain("aeon")
    stack("skullfractures", 2, 4)
    expect(sent(INSERT)).toBe(0)
  end)
end)

describe("earthlord-hold-restoration-for-calcify", function()
  local INSERT, REMOVE = "curing queue insert 1 restoration to head", "curing queue remove restoration to head"
  local function earth(headHits)
    fresh("Earthlord")
    ataxia.bals = { used = {} }
    dofile(LEVI .. "levi_scripts/defence/001_Pre_Apply.lua")
    hits.head = headHits
  end
  local function salveOn(where)
    row("curing_bals/010_Salve_Bal_Lost.lua", "You take out some salve and quickly rub it on your " .. where .. ".")
  end

  it("a leg breaks with the head one hit from a break: the salve goes on the head", function()
    earth(1)
    gain("damagedleftleg")
    expect(sent(INSERT)).toBe(1)
    expect(boxed("SALVE ON THE HEAD FIRST")).toBe(1)
    prompts(2)
    expect(sent(INSERT)).toBe(1)
  end)

  it("also with a damaged head, and not with a healthy or a mangled one", function()
    for _, x in ipairs({ { "damagedhead", 8, 1 }, { "clumsiness", 2, 0 }, { "mangledhead", 8, 0 } }) do
      earth(x[2])
      gain(x[1])
      gain("damagedrightleg")
      expect(sent(INSERT)).toBe(x[3])
    end
  end)

  it("not for a leg that broke before the head was in danger, and once for each leg", function()
    earth(8)
    gain("damagedleftleg")
    wait(2)
    hits.head = 1
    gain("clumsiness")
    expect(sent(INSERT)).toBe(0)
    gain("damagedrightleg")
    expect(sent(INSERT)).toBe(1)
    gain("nausea")
    expect(sent(INSERT)).toBe(1)
  end)

  it("a mangled leg that heals to damaged is no new break, in either order of the two events", function()
    for _, first in ipairs({ "lose", "gain" }) do
      earth(8)
      gain("mangledleftleg")
      wait(8)
      hits.head = 1
      gain("clumsiness")
      if first == "lose" then lose("mangledleftleg"); gain("damagedleftleg") else gain("damagedleftleg"); lose("mangledleftleg") end
      prompts(2)
      expect(sent(INSERT)).toBe(0)
      gain("damagedrightleg")                         -- this one broke
      expect(sent(INSERT)).toBe(1)
      wait(5)
      lose("damagedleftleg")
      wait(5)
      gain("damagedleftleg")                          -- and the healed one broke again
      expect(sent(INSERT)).toBe(2)
    end
  end)

  it("a leg that was mangled earlier breaks again: the salve goes on the head, also when nobody looked in between", function()
    earth(8)
    gain("mangledleftleg")
    wait(8)
    classDetect.state.hits.murray.class = "Monk"         -- another one is in front, so the Earth Lord's handler does not run
    ataxia_facingClass = function() return "Monk" end
    ataxia_targetClass = function() return "monk" end
    lose("mangledleftleg")
    wait(8)
    classDetect.state.hits.murray.class = "Earthlord"
    ataxia_facingClass = function() return "Earthlord" end
    ataxia_targetClass = function() return "earthlord" end
    hits.head = 1
    gain("damagedleftleg")
    expect(sent(INSERT)).toBe(1)
  end)

  it("a leg that becomes mangled calls the salve too", function()
    earth(8)
    gain("damagedleftleg")
    wait(6)
    hits.head = 1
    gain("mangledleftleg")
    expect(sent(INSERT)).toBe(1)
    prompts(2)
    expect(sent(INSERT)).toBe(1)
  end)

  it("not while we are slick, under aeon, or while a salve works already", function()
    for _, aff in ipairs({ "slickness", "aeon" }) do
      earth(1)
      retardationOn = function() end
      gain(aff, "damagedleftleg")
      expect(sent(INSERT)).toBe(0)
    end
    earth(1)
    salveOn("torso")
    gain("damagedleftleg")
    expect(sent(INSERT)).toBe(0)
  end)

  it("the order goes out of the queue after 3 s, but not when the salve went on the head", function()
    earth(1)
    gain("damagedleftleg")
    prompts(5)
    expect(sent(REMOVE)).toBe(0)
    prompts(5)
    expect(sent(REMOVE)).toBe(1)
    earth(1)
    gain("damagedleftleg")
    salveOn("head")
    prompts(10)
    expect(sent(REMOVE)).toBe(0)
  end)

  it("a salve on the legs does not end our order for the head", function()
    earth(1)
    gain("damagedleftleg")
    salveOn("legs")
    prompts(8)
    expect(sent(REMOVE)).toBe(1)
  end)

  it("the box says what the calcify on us does", function()
    for _, x in ipairs({ { "clumsiness", "KEEP THE SALVE FOR THE HEAD" }, { "damagedhead", "AN AVALANCHE NOW KILLS" },
      { "mangledhead", "YOU DIE WHEN IT ENDS" } }) do
      earth(8)
      gain(x[1], "calcifiedskull")
      expect(boxed(x[2])).toBe(1)
    end
  end)
end)

describe("magi-shield-inside-the-opener", function()
  it("scalded, nausea, weariness and fulminated: one shield, then none for 20 s", function()
    fresh("Magi")
    gain("scalded", "nausea", "weariness")
    expect(sent(SHIELD)).toBe(0)
    gain("fulminated")
    expect(sent(SHIELD)).toBe(1)
    expect(boxed("MUDSLIDE IS NEXT - SHIELD SENT")).toBe(1)
    wait(10)
    gain("clumsiness")
    expect(sent(SHIELD)).toBe(1)
    wait(11)
    gain("sensitivity")
    expect(sent(SHIELD)).toBe(2)
  end)

  it("not while we bash", function()
    fresh("Magi")
    local basher = ataxiaBasher
    ataxiaBasher = { enabled = true }
    gain("scalded", "nausea", "weariness", "fulminated")
    expect(sent(SHIELD)).toBe(0)
    expect(boxed("MUDSLIDE")).toBe(0)
    ataxiaBasher = basher
  end)

  it("asthma in the place of the fulminate is the same moment", function()
    fresh("Magi")
    gain("scalded", "nausea", "weariness", "asthma")
    expect(sent(SHIELD)).toBe(1)
  end)

  it("too late with slickness or paralysis, and nothing for a window with a piece missing", function()
    for _, set in ipairs({ { "slickness", "scalded", "nausea", "weariness", "fulminated" },
      { "paralysis", "scalded", "nausea", "weariness", "fulminated" }, { "nausea", "weariness", "fulminated" },
      { "scalded", "weariness", "fulminated" }, { "scalded", "nausea", "fulminated" } }) do
      fresh("Magi")
      gain(unpack(set))
      expect(sent(SHIELD)).toBe(0)
      expect(boxed("MUDSLIDE")).toBe(0)
    end
  end)

  it("in a group, or with a balance down, only the box; the shield follows when the balance is back", function()
    fresh("Magi")
    ataxiaDanger = { groupFight = function() return true end }
    gain("scalded", "nausea", "weariness", "fulminated")
    expect(sent(SHIELD)).toBe(0)
    expect(boxed("MUDSLIDE IS NEXT - SHIELD")).toBe(1)
    fresh("Magi")
    ataxia.vitals.eq = false
    gain("scalded", "nausea", "weariness", "fulminated")
    expect(sent(SHIELD) + sent("QUEUED SHIELD")).toBe(0)
    ataxia.vitals.eq = true
    gain("clumsiness")
    expect(sent(SHIELD)).toBe(1)
  end)

  it("the balance comes back with no new affliction: our next vitals send the shield, once", function()
    fresh("Magi")
    ataxia.vitals.eq = false
    gain("scalded", "nausea", "weariness", "fulminated")
    onVitals()
    expect(sent(SHIELD)).toBe(0)
    ataxia.vitals.eq = true
    onVitals(); onVitals()
    expect(sent(SHIELD)).toBe(1)
    fresh("Serpent")
    gain("scalded", "nausea", "weariness", "fulminated")
    onVitals()
    expect(sent(SHIELD)).toBe(0)
  end)

  it("the shield is up: say so, and send nothing", function()
    fresh("Magi")
    ataxia.defences.shield = true
    gain("scalded", "nausea", "weariness", "fulminated")
    expect(sent(SHIELD)).toBe(0)
    expect(boxed("KEEP THE SHIELD")).toBe(1)
  end)
end)

describe("general-disloyalty-breaks-loyal-classes", function()
  local writes
  local function seat(class, facing, prio)
    fresh(facing)
    writes = {}
    ataxia_isClass = function(c) return c == class end
    ataxia_getPrio = function(aff) return aff == "disloyalty" and (prio or 15) or 5 end
    ataxia_defaultPrioAff = function(aff) return aff == "disloyalty" and 15 or 5 end
    ataxia_setAffPrio = function(aff, n) writes[#writes + 1] = aff .. n end
    ataxia_restorePrio = function(aff) writes[#writes + 1] = aff .. " back" end
  end
  local function wrote() return table.concat(writes, ",") end

  it("an Alchemist and an Apostate raise it to 4 against a person, and put it back when it is cured", function()
    for _, x in ipairs({ { "alchemist", "disloyalty4" }, { "apostate", "disloyalty4" }, { "serpent", "" } }) do
      seat(x[1], "Serpent")
      gain("disloyalty")
      expect(wrote()).toBe(x[2])
    end
    seat("alchemist", "Serpent", 4)
    gain("disloyalty")
    expect(wrote()).toBe("")
    lose("disloyalty")
    expect(wrote()).toBe("disloyalty back")
  end)

  it("not while we bash, and not with no person on us", function()
    seat("alchemist", "Serpent")
    ataxiaBasher.enabled = true
    gain("disloyalty")
    expect(wrote()).toBe("")
    seat("alchemist", nil)
    gain("disloyalty")
    expect(wrote()).toBe("")
  end)

  it("asthma holds the valerian: the kelp goes first, when nothing else holds the slot", function()
    seat("alchemist", "Runewarden")
    gain("asthma", "disloyalty")
    expect(prios()).toBe("asthma")
    prompts(3)
    expect(prios()).toBe("asthma")
    seat("serpent", "Runewarden")
    gain("asthma", "disloyalty")
    expect(prios()).toBe("")
    seat("alchemist", "Priest")
    selfLimbDamage["left leg"] = { damage = 80, lastHit = 25 } -- prepped: the Priest gate is open (v4.7.650)
    gain("guilt", "asthma", "disloyalty")
    expect(prios()).toBe("guilt,guilt,guilt") -- the class handler's own choice stands
  end)

  it("not while we are paralysed or cannot eat", function()
    for _, aff in ipairs({ "paralysis", "anorexia" }) do
      seat("alchemist", "Runewarden")
      gain(aff, "asthma", "disloyalty")
      expect(prios()).toBe("")
    end
  end)
end)

describe("firelord-brand-levels-and-empty-handler", function()
  it("sensitivity goes first, once, and not before paralysis or while we cannot eat", function()
    fresh("Firelord")
    gain("clumsiness", "sensitivity", "nausea")
    prompts(3)
    expect(prios()).toBe("sensitivity")
    for _, aff in ipairs({ "paralysis", "anorexia" }) do
      fresh("Firelord")
      gain(aff, "sensitivity")
      expect(prios()).toBe("")
    end
  end)

  -- No log has a brand on us. The form "<name> (<level>)" is the one of every other stack (ataxia/004).
  it("the brand counts: a box at two and a red one at three, none at one", function()
    for _, x in ipairs({ { 1, 0, 0 }, { 2, 1, 0 }, { 3, 1, 1 } }) do
      fresh("Firelord")
      gain("kkractlebrand (" .. x[1] .. ")")
      expect(ataxia.afflictions.kkractlebrand).toBe(x[1])
      expect(boxed("EXPLOSION GIVES BLACKOUT")).toBe(x[2])
      expect(boxed("AND A STUN")).toBe(x[3])
    end
    fresh("Firelord")
    gain("kkractlebrand") -- a bare name is one
    expect(ataxia.afflictions.kkractlebrand).toBe(1)
  end)

  -- Each sip takes the brand down, so trigger 003 sips again when the balance is back. A count that is gone stays at 0.
  it("the sip balance comes back: a sip only while the brand is up", function()
    local function back()
      row("balances/003_Sip_Gained.lua", "You may drink another health or mana elixir.")
      return sent("sip health")
    end
    fresh("Firelord")
    dofile("src_new/scripts/levi_ataxia/levi/ataxia/015_Set_Affliction_Stacks_to_Zero.lua")
    setafflictionstackslevi()
    expect(ataxia.afflictions.kkractlebrand).toBe(0)
    expect(back()).toBe(0)
    gain("kkractlebrand (2)")
    expect(back()).toBe(1)
    lose("kkractlebrand (2)")
    expect(back()).toBe(1)
    gain("latched")
    expect(back()).toBe(2)
  end)
end)

describe("priest-hellsight-is-the-slickness-gate", function()
  -- v4.7.650: guilt goes first only once a Priest can use inquisition (a leg prepped, prone, inquisition).
  local function prepped() selfLimbDamage["left leg"] = { damage = 80, lastHit = 25 } end

  it("with no leg prepped the guilt waits", function()
    fresh("Priest")
    gain("guilt")
    expect(prios()).toBe("")
  end)

  it("hellsight behind asthma: the kelp goes before guilt", function()
    fresh("Priest")
    prepped()
    gain("guilt")
    expect(prios()).toBe("guilt")
    gain("hellsight", "asthma")
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("hellsight alone is smoked by the server, and paralysis goes before the asthma", function()
    fresh("Priest")
    gain("hellsight")
    expect(prios()).toBe("")
    fresh("Priest")
    prepped()
    gain("paralysis", "hellsight", "asthma")
    expect(prios()).toBe("")
    gain("guilt") -- alone against a Priest the guilt goes over paralysis, as before
    expect(prios()).toBe("guilt")
  end)
end)

describe("general-2h-distract-stops-channels", function()
  local BEHEAD = "659_Behead_two.lua"
  local REAVE = "692_Reave_started.lua"
  -- kb/raw/logs/2026-10-11_mystor_shikudo-vs-shaman_loss_t54WWU6b.txt:3732
  local BEHEAD_ROW = "Agathon begins to bear down on you with his whirling scimitar."
  local warned
  local function knight(spec, facing, class)
    fresh(facing)
    warned = {}
    ataxia.vitals.knight = spec
    ataxia_isClass = function(c) return c:lower() == (class or "Runewarden"):lower() end
    ataxia_setWarning = function(s) warned[#warned + 1] = s end
  end

  it("a behead on our Two Handed knight: DISTRACT at once, once", function()
    knight("Two Handed", "Runewarden")
    expect(row(BEHEAD, BEHEAD_ROW)).toBeTrue()
    expect(sent("battlefury distract Agathon")).toBe(1)
    expect(warned[1]).toBe("Agathon beheading you")
    row(BEHEAD, BEHEAD_ROW)
    expect(sent("battlefury distract Agathon")).toBe(1)
    wait(2.5)
    row(BEHEAD, BEHEAD_ROW)
    expect(sent("battlefury distract Agathon")).toBe(2)
  end)

  it("no knight now: the old weapon of `vitals.knight` sends nothing", function()
    for _, x in ipairs({ { "Magi", 0 }, { "Infernal", 1 }, { "Paladin", 1 }, { "Unnamable", 1 } }) do
      knight("Two Handed", "Runewarden", x[1])
      row(BEHEAD, BEHEAD_ROW)
      expect(sent("battlefury distract Agathon")).toBe(x[2])
      expect(#warned).toBe(1)
    end
  end)

  it("another weapon or another class only warns", function()
    for _, spec in ipairs({ "Dual Blunt", "" }) do
      knight(spec, "Runewarden")
      row(BEHEAD, BEHEAD_ROW)
      expect(#mock.sent_commands).toBe(0)
      expect(#warned).toBe(1)
    end
  end)

  -- No log has the row of a REAVE: the text is the old pattern of trigger 692. With a name in it the row has 126 columns
  -- or more, so the game wraps it.
  it("a reave: the name is on the row only when the window is wide", function()
    local head = "A sudden nausea and lightheadedness takes hold of your body, and you struggle to hold on to consciousness"
    for _, x in ipairs({ { head .. " under Proficy's assault.", "Alchemist", "Proficy" }, { head .. " under", "Alchemist", "Murray" },
      { head, "Alchemist", "Murray" }, { head .. " under", "Serpent", false } }) do
      knight("Two Handed", x[2])
      expect(row(REAVE, x[1])).toBeTrue()
      expect(#mock.sent_commands).toBe(x[3] and 1 or 0)
      if x[3] then expect(mock.sent_commands[1]).toBe("battlefury distract " .. x[3]) end
      expect(warned[1]).toBe((x[3] or "Somebody") .. " reaving you")
    end
  end)

  it("the Alchemist who hit us last, else our target when it is one", function()
    knight("Two Handed", "Alchemist")
    classDetect.state.hits = { murray = { class = "Alchemist", seq = 3 }, proficy = { class = "Alchemist", seq = 7 },
      ada = { class = "Magi", seq = 9 } }
    expect(Algedonic.reaver()).toBe("Proficy")
    classDetect.state.hits = {}
    expect(Algedonic.reaver()).toBe("Murray")
  end)
end)

describe("sentinel-wrench-scales-with-bleeding", function()
  it("impaled, prone and bleeding with haemophilia: the ginseng goes first, after paralysis", function()
    fresh("Sentinel")
    ataxia.vitals.bleed = 180
    gain("prone", "impaled", "haemophilia", "clumsiness", "sensitivity")
    expect(ataxia_prioSlot()).toBe("haemophilia")
    expect(boxed("WRENCH RANGE: IMPALED, BLEEDING 180, HEALTH 100%")).toBe(1)
    gain("paralysis")
    expect(ataxia_prioSlot()).toBe("paralysis")
  end)

  it("impaled: before impatience and before the kelp stack", function()
    fresh("Sentinel")
    ataxia.vitals.bleed = 180
    gain("impatience", "impaled", "clumsiness", "sensitivity", "prone")
    gain("haemophilia")
    expect(ataxia_prioSlot()).toBe("haemophilia")
  end)

  it("also when we are only prone, and not when haemophilia is not on us", function()
    fresh("Sentinel")
    ataxia.vitals.bleed = 180
    gain("prone", "haemophilia")
    expect(ataxia_prioSlot()).toBe("haemophilia")
    fresh("Sentinel")
    ataxia.vitals.bleed = 180
    gain("clumsiness")
    expect(prios()).toBe("")
  end)
end)

describe("one owner of the slot while two lock afflictions are up", function()
  -- How many different afflictions the slot changes between, while one harmless affliction comes and goes.
  local function owners(facing, set, class)
    fresh(facing)
    if class then ataxiaTemp.class, ataxiaTemp.activeCureUsed = class, nil end
    ataxia_lockBreak, ataxia_tryActiveCure = function() end, function() end
    gain(unpack(set))
    prompts(8)
    mock.sent_commands = {}
    for _ = 1, 5 do gain("dizziness2x"); prompts(2); lose("dizziness2x"); prompts(2) end
    local seen, n = {}, 0
    for a in prios():gmatch("%a+") do
      if not seen[a] then seen[a], n = true, n + 1 end
    end
    return n, prios()
  end

  it("Apostate, Depthswalker, Pariah, Sentinel and Shaman do not take it from the heartbeat", function()
    for _, x in ipairs({ { "Apostate", { "anorexia", "asthma", "manaleech" } }, { "Depthswalker", { "anorexia", "asthma", "timeloop" } },
      { "Depthswalker", { "asthma", "slickness", "hypochondria" } }, { "Pariah", { "asthma", "slickness", "sandfever" } },
      { "Pariah", { "anorexia", "asthma", "pyramides", "flushings", "rebbies" } },
      { "Sentinel", { "anorexia", "asthma", "sensitivity", "prone" } }, { "Shaman", { "asthma", "slickness", "epilepsy", "impatience" } } }) do
      local n, list = owners(x[1], x[2])
      if n ~= 1 then error(x[1] .. " with " .. table.concat(x[2], ",") .. ": " .. list) end
    end
  end)

  it("they still do what is not a prioaff: the shield against timeloop, the ginseng against the scourge", function()
    fresh("Depthswalker")
    gain("asthma", "slickness", "timeloop")
    expect(sent("shield")).toBe(1)
    fresh("Pariah")
    ataxia.vitals.bleed = 200
    gain("asthma", "slickness", "haemophilia")
    expect(sent("curing queue insert 1 ginseng")).toBe(1)
  end)

  it("Sentinel: weariness before the asthma while FITNESS is ready, and the heartbeat asks for the same", function()
    local n, list = owners("Sentinel", { "asthma", "slickness", "weariness" }, "Blademaster")
    if n ~= 1 then error(list) end
    expect(list:match("^%a+")).toBe("weariness")
    fresh("Sentinel") -- FITNESS is used here: the asthma itself
    gain("asthma", "slickness", "weariness")
    prompts(4)
    expect(ataxia_prioSlot()).toBe("asthma")
  end)

  it("Sentinel, alone against us: the weariness goes over paralysis, as the dig always did", function()
    fresh("Sentinel")
    ataxiaTemp.activeCureUsed = nil
    gain("asthma", "slickness", "weariness", "paralysis")
    prompts(4)
    expect(ataxia_prioSlot()).toBe("weariness")
  end)

  it("Sentinel without a lock: one choice in each pass", function()
    local n, list = owners("Sentinel", { "impatience", "prone", "clumsiness", "weariness" })
    if n ~= 1 then error(list) end
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
table.contains = tableContains
mock.reset()
if not ok then error(err, 0) end
