--- test_prerestore.lua -- restoration to the legs before a double break (v4.7.562)
--
-- The REAL limb counter (self_limb_tracking/002), the REAL reactions (004) and the REAL rule (defence/001) run on game
-- rows. The rule was dead before: it read `slc.percentages`, which nothing in this package fills.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local mockSend = send

local LEVI = "src_new/scripts/levi_ataxia/levi/"
local now, boxes, said, handler

local function fresh(facing)
  mock.reset()
  send = mockSend
  now, boxes, said, handler = 1000, {}, {}, nil
  target = "Murray"
  ataxia = { settings = { separator = ";" }, afflictions = {}, defences = {}, bals = { used = {} }, parrying = {} }
  ataxiaTemp, ataxiaBasher = {}, { enabled = false }
  ataxiaDanger, classDetect, zgui = nil, nil, nil
  getEpoch = function() return now end
  cecho = function() end
  ataxiaEcho = function(s) said[#said + 1] = s end
  ataxia_boxEcho = function(s) boxes[#boxes + 1] = s end
  tempTimer, killTimer = function() return 1 end, function() return true end
  killAnonymousEventHandler = function() end
  registerAnonymousEventHandler = function(e, f)
    if e == "self limb threshold" then handler = f end
    return 1
  end
  raiseEvent = function(e, ...)
    if e == "self limb threshold" and handler then handler(e, ...) end
  end
  affed = function(a) local v = ataxia.afflictions[a]; return v and v ~= 0 or false end
  ataxia_facingClass = function() return facing end
  ataxia_partyCallAllowed = function() return false end
  ataxia_updateSelfLimbWindow, partyrelay, ataxia_heartseedFake = function() end, false, function() end
  selfLimbDamage = { config = { guiWindow = false, criticalAlerts = false, warningAlerts = false, bothArmsFlee = false } }
  Algedonic = { whatcures = { kelp = { "weariness", "asthma" } } }
  dofile(LEVI .. "levi_scripts/algedonic_defense_1.0/001_Anti_Priorities.lua")
  dofile(LEVI .. "ataxia/self_limb_tracking/002_Track_The_Damage.lua")
  dofile(LEVI .. "ataxia/self_limb_tracking/004_Defensive_Reactions.lua")
  dofile(LEVI .. "levi_scripts/defence/001_Pre_Apply.lua")
end

-- Modelled on kb/raw/logs/2026-11-01_unknown_earthlord-vs-blademaster_loss_OwkA-G99.txt ("you perceive that").
local function hit(limb, pct)
  ataxia_parseLimbDamageLine("As Murray strikes you, you perceive that he has dealt " .. pct .. "% damage to your " .. limb .. ".")
end
local function bothLegs()
  for _ = 1, 5 do hit("left leg", "16.8"); hit("right leg", "16.8") end -- 84% each, and the next hit breaks
  mock.sent_commands = {}
end
local INSERT, REMOVE = "curing queue insert 1 restoration to legs", "curing queue remove restoration to legs"
local TL = dofile("src_new/tests/trigger_lib.lua")
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local function body(file)
  local f = assert(io.open(TRIG .. file))
  local src = f:read("*a"):gsub("\r\n", "\n")
  f:close()
  return assert((loadstring or load)(src:match("%]%]%-%-\n(.*)$"), "=" .. file))
end
-- The two triggers of the salve balance, on the rows of our logs. 312 rows; the old wording matched none of them, and these
-- tests set the flag by hand, so they passed.
local function row(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  assert(m, "no match: " .. text)
  matches = m
  body(file)()
end
local function salveOn(where) row("curing_bals/010_Salve_Bal_Lost.lua", "You take out some salve and quickly rub it on your " .. where .. ".") end
local function salveBack() row("curing_bals/005_Salve_Bal.lua", "You may apply another salve to yourself.") end
local function count(cmd)
  local n = 0
  for _, c in ipairs(mock.sent_commands) do if c == cmd then n = n + 1 end end
  return n
end
local function prompts(seconds)
  for _ = 1, seconds * 4 do ataxia_preRestore(); now = now + 0.25 end
end

local ok, err = pcall(function()

describe("restoration to the legs goes on when both are one hit from a break", function()
  it("on the new install the rule is on, and both legs at 84% send it once", function()
    fresh("Blademaster")
    bothLegs()
    expect(ataxia_preRestore()).toBe(true)
    expect(count(INSERT)).toBe(1)
    expect(#boxes).toBe(1)
    salveOn("legs") -- the server used it: the salve balance is gone
    prompts(3)
    expect(count(INSERT)).toBe(1)
    expect(count(REMOVE)).toBe(0)
  end)

  it("one leg one hit away is not enough, and neither is a leg that nobody hit", function()
    fresh("Blademaster")
    for _ = 1, 5 do hit("left leg", "16.8") end
    expect(ataxia_preRestore()).toBe(false)
    for _ = 1, 4 do hit("right leg", "16.8") end -- 67.2%: two hits
    expect(ataxia_preRestore()).toBe(false)
    hit("right leg", "16.8")
    expect(ataxia_preRestore()).toBe(true)
  end)

  it("a leg at 100% with no measured hit does not count", function()
    fresh("Blademaster")
    bothLegs()
    selfLimbDamage["left leg"].damage, selfLimbDamage["left leg"].lastHit = 100, 0
    expect(ataxia_preRestore()).toBe(false)
    selfLimbDamage["left leg"].lastHit = nil
    expect(ataxia_preRestore()).toBe(false)
  end)

  it("a salve that went on is not taken out of the queue when the balance is back", function()
    fresh("Blademaster")
    bothLegs()
    ataxia_preRestore()
    salveOn("legs")
    now = now + 0.25
    ataxia_preRestore()
    salveBack()
    now = now + 4
    ataxia_preRestore()
    expect(count(REMOVE)).toBe(0)
    expect(#said).toBe(0)
  end)

  it("a salve on another place is not ours: our entry still waits, and it goes out after 2 s", function()
    fresh("Blademaster")
    bothLegs()
    ataxia_preRestore()
    salveOn("skin")
    prompts(3)
    expect(count(REMOVE)).toBe(1)
  end)

  it("the entry of another rule with the same cure stays in the queue", function()
    for _, x in ipairs({ { "Druid", "entangled", 0 }, { "Blademaster", "internalbleeding", 0 }, { "Blademaster", "entangled", 1 } }) do
      fresh(x[1])
      bothLegs()
      ataxia_preRestore()
      ataxia.afflictions[x[2]], ataxia.afflictions.slickness = true, true
      prompts(3)
      expect(count(REMOVE)).toBe(x[3])
    end
  end)

  it("a used salve that an old session saved does not hold it", function()
    fresh("Blademaster")
    ataxia.bals.used.salve = false -- from the disk, with no time beside it
    bothLegs()
    expect(ataxia_preRestoreHeld()).toBeNil()
  end)

  it("the Vulture's Talon goes while the salve is used, and not before or after", function()
    fresh("Magi")
    dofile(LEVI .. "ataxia/swaps/005_Vulture_Talon.lua")
    ataxia.getArtefact = function(slot) return slot == "talon" end
    ataxia.afflictions.shivering = true
    ataxia_tryVultureTalon()
    expect(count("scratch myself with talon")).toBe(0)
    salveOn("body")
    ataxia_tryVultureTalon()
    expect(count("scratch myself with talon")).toBe(1)
    ataxiaTemp.vultureTalonAt = nil
    salveBack()
    ataxia_tryVultureTalon()
    expect(count("scratch myself with talon")).toBe(1)
    salveOn("body")
    now = now + 9 -- "You may apply another salve" was lost
    ataxia_tryVultureTalon()
    expect(count("scratch myself with talon")).toBe(1)
  end)

  it("a lost row of the salve balance holds it for 8 s, not for ever", function()
    fresh("Blademaster")
    salveOn("body")
    bothLegs()
    now = now + 7.5
    expect(ataxia_preRestoreHeld()).toBe("salve balance")
    now = now + 1
    expect(ataxia_preRestoreHeld()).toBeNil()
  end)

  it("not while the fire of a Druid is near its kill line", function()
    fresh("Druid")
    bothLegs()
    Algedonic.fireClose = function() return true end
    expect(ataxia_preRestoreHeld()).toBe("burning")
    Algedonic.fireClose = function() return false end
    expect(ataxia_preRestoreHeld()).toBeNil()
  end)

  it("the prompt trigger asks on each prompt", function()
    fresh("Blademaster")
    bothLegs()
    ataxia_promptCommands, haveDef = function() end, function() end
    ataxiaTables, lb, gmcp, myrebounding, shikudoLedger = {}, {}, {}, nil, nil
    ataxiaNDB_getClass, tAffs, line = function() end, {}, ""
    body("318_Prompt_Trigger.lua")()
    expect(count(INSERT)).toBe(1)
  end)

  it("again after 8 s while it lasts, after 12 s when we are scalded", function()
    for _, x in ipairs({ { nil, 8 }, { true, 12 } }) do
      fresh("Blademaster")
      ataxia.afflictions.scalded = x[1]
      bothLegs()
      ataxia_preRestore()
      salveOn("legs")
      now = now + x[2] - 0.5
      salveBack()
      ataxia_preRestore()
      expect(count(INSERT)).toBe(1)
      now = now + 0.6
      selfLimbDamage.lasthitAt = now
      ataxia_preRestore()
      expect(count(INSERT)).toBe(2)
    end
  end)

  it("not while something else needs the salve, stops it, or comes next", function()
    for _, aff in ipairs({ "slickness", "anorexia", "damagedleftleg", "brokenrightarm", "mangledrightleg", "damagedhead",
                           "mildtrauma", "heartseed", "hypothermia", "calcifiedskull", "frozen", "aeon", "blackout" }) do
      fresh("Blademaster")
      bothLegs()
      ataxia.afflictions[aff] = true
      expect(ataxia_preRestore()).toBe(false)
      expect(ataxia_preRestoreHeld()).toBe(aff)
      ataxia.afflictions[aff] = nil
      expect(ataxia_preRestore()).toBe(true)
    end
    fresh("Blademaster")
    bothLegs()
    ataxia.afflictions.burning = 4
    expect(ataxia_preRestore()).toBe(false)
    ataxia.afflictions.burning = 3
    ataxia.afflictions.asthma, ataxia.afflictions.impatience = true, true
    expect(ataxia_preRestore()).toBe(false)
    ataxia.afflictions.impatience = nil
    expect(ataxia_preRestore()).toBe(true)
  end)

  it("not off salve balance, not while bashing, not without a player, not when the last hit is old, not when it is off", function()
    local cases = {
      function() salveOn("body") end,
      function() ataxiaBasher.enabled = true end,
      function() ataxia_facingClass = function() return nil end end,
      function() now = now + 13 end,
      function() selfLimbDamage.config.preRestore = false end,
      function() selfLimbDamage.config.enabled = false end,
    }
    for _, f in ipairs(cases) do
      fresh("Blademaster")
      bothLegs()
      f()
      expect(ataxia_preRestore()).toBe(false)
      expect(#mock.sent_commands).toBe(0)
    end
  end)

  it("an entry that the server did not use in 2 s goes out of its queue, and the silence is said once", function()
    fresh("Blademaster")
    bothLegs()
    prompts(3)
    expect(count(INSERT)).toBe(1)
    expect(count(REMOVE)).toBe(1)
    expect(#said).toBe(1)
    prompts(10)
    expect(count(INSERT)).toBe(2)
    expect(count(REMOVE)).toBe(2)
    expect(#said).toBe(1)
  end)

  it("an answered entry that was not used goes out without a word", function()
    fresh("Blademaster")
    bothLegs()
    ataxia_preRestore()
    -- The row of the trigger; no log of ours has it, because the old rule never ran.
    local pats = TL.patterns(TRIG .. "pre_apply/001_Pre_Apply_Legs.lua")
    expect(TL.anyMatches(pats, 'You have inserted the "restoration to legs" cure to the queue.')).toBeTrue()
    body("pre_apply/001_Pre_Apply_Legs.lua")()
    prompts(3)
    expect(count(REMOVE)).toBe(1)
    expect(#said).toBe(0)
  end)
end)

describe("a warning for a limb does not take the priority slot from an affliction that we have", function()
  local function prios()
    local out = {}
    for _, c in ipairs(mock.sent_commands) do out[#out + 1] = c:match("^curing prioaff (%w+)$") end
    return table.concat(out, ",")
  end

  it("a free slot takes the limb, as before", function()
    fresh("Blademaster")
    for _ = 1, 5 do hit("head", "16.8") end
    expect(prios()).toBe("damagedhead")
    expect(ataxia_prioSlot()).toBe("damagedhead") -- the slot's one door knows it
  end)

  it("weariness keeps the slot while we have it (2026-12-02, 10:49:57)", function()
    fresh("Blademaster")
    ataxia.afflictions.weariness = true
    ataxia_prioAff("weariness")
    for _ = 1, 4 do hit("head", "16.8") end
    expect(prios()).toBe("weariness")
    ataxia.afflictions.weariness = nil
    hit("head", "16.8")
    expect(prios()).toBe("weariness,damagedhead")
  end)

  it("under aeon the elm goes first, and the limb asks again after it", function()
    fresh("Blademaster")
    ataxia.afflictions.aeon, ataxiaTemp.aeonGiven = true, true
    for _ = 1, 4 do hit("head", "16.8") end
    expect(prios()).toBe("aeon")
    ataxia.afflictions.aeon, ataxiaTemp.aeonGiven = nil, nil
    hit("head", "16.8")
    expect(prios()).toBe("aeon,damagedhead")
  end)

  it("a stack that is cured (the count is 0) does not keep the slot", function()
    fresh("Blademaster")
    ataxia.afflictions.burning = 0
    ataxia_onPrioSlot("burning", true)
    for _ = 1, 5 do hit("head", "16.8") end
    expect(prios()).toBe("damagedhead")
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
