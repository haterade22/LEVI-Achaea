-- Priest defence timing. Load the real script, as test_facing_class.lua does.
-- All test files share one Lua state: restore replaced globals even on error.
local mock = require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end

local SCRIPT = "src_new/scripts/levi_ataxia/levi/levi_scripts/algedonic_defense_1.0/001_Anti_Priorities.lua"
local priorities, echoes, commands, lockComponents, shieldHeld, releases, handlers, nextId, facing
local function fresh(affs, limbs)
  priorities, echoes, commands, lockComponents, shieldHeld = {}, {}, {}, {}, false
  releases, handlers, nextId, facing = {}, {}, 0, "Priest"
  ataxia = { afflictions = affs or {}, defences = {} }
  ataxiaTemp = {}
  selfLimbDamage = limbs or { config = { enabled = true } }
  Algedonic = {}
  registerAnonymousEventHandler = function(event, fn)
    nextId = nextId + 1
    handlers[nextId] = { event = event, fn = fn }
    return nextId
  end
  killAnonymousEventHandler = function(id) handlers[id] = nil end
  ataxia_facingClass = function() return facing end
  getEpoch = function() return 1000 end
  affed = function(aff) return ataxia.afflictions[aff] end
  ataxia_lockComponents = function() return lockComponents end
  ataxia_needLockBreak = function() return false end
  ataxia_shieldWaitsForLockBreak = function() return shieldHeld end
  ataxia_preRestoreHeld = function() error("Priest gate must read limb damage directly") end
  send = function(command) commands[#commands + 1] = command end
  dofile(SCRIPT)
  -- Isolate the existing mana rule; run AntiPriest, priestLegs and lockGrows unchanged.
  Algedonic.priestMana = function() return false end
  Algedonic.Echo = function(message) echoes[#echoes + 1] = message end
  ataxia_prioAff = function(aff) priorities[#priorities + 1] = aff end
  local release = ataxia_prioRelease
  ataxia_prioRelease = function(aff)
    releases[#releases + 1] = aff
    return release(aff)
  end
end

local function prep(leg)
  -- The next measured hit breaks at 100: 001_Pre_Apply.lua:71-74.
  return { [leg or "left leg"] = { damage = 80, lastHit = 20 } }
end

local function gate(expected, reason)
  local open, why = Algedonic.priestCanUseInquisition()
  expect(open).toBe(expected)
  expect(why).toBe(reason)
end

local ok, err = pcall(function()
describe("Priest guilt and spiritburn timing", function()
  it("does not prioritize either affliction without prep", function()
    fresh({ guilt = true, spiritburn = true })
    Algedonic.AntiPriest()
    expect(#priorities).toBe(0)
    ataxia.afflictions.guilt = nil
    Algedonic.AntiPriest()
    expect(#priorities).toBe(0)
  end)

  for _, leg in ipairs({ "left leg", "right leg" }) do
    it("prioritizes guilt with " .. leg .. " prepped at the boundary", function()
      fresh({ guilt = true, spiritburn = true }, prep(leg))
      gate(true, leg .. " prepped")
      Algedonic.AntiPriest()
      expect(table.concat(priorities, ",")).toBe("guilt")
    end)
  end

  for _, aff in ipairs({ "prone", "inquisition" }) do
    it("prioritizes guilt under " .. aff .. " without prep", function()
      fresh({ guilt = true, [aff] = true })
      gate(true, aff)
      Algedonic.AntiPriest()
      expect(table.concat(priorities, ",")).toBe("guilt")
    end)
  end

  for _, side in ipairs({ "left", "right" }) do
    for _, level in ipairs({ "damaged", "broken", "mangled" }) do
      it("prioritizes guilt with a " .. level .. " " .. side .. " leg", function()
        fresh({ guilt = true, [level .. side .. "leg"] = true })
        gate(true, side .. " leg " .. level)
        Algedonic.AntiPriest()
        expect(table.concat(priorities, ",")).toBe("guilt")
      end)
    end
  end

  it("prioritizes spiritburn alone with prep", function()
    fresh({ spiritburn = true }, prep())
    Algedonic.AntiPriest()
    expect(table.concat(priorities, ",")).toBe("spiritburn")
  end)

  it("still prioritizes tenderskin alone without prep", function()
    fresh({ tenderskin = true })
    Algedonic.AntiPriest()
    expect(table.concat(priorities, ",")).toBe("tenderskin")
  end)

  it("skips guilt and spiritburn to reach tenderskin without prep", function()
    fresh({ guilt = true, spiritburn = true, tenderskin = true })
    Algedonic.AntiPriest()
    expect(table.concat(priorities, ",")).toBe("tenderskin")
  end)

  it("keeps hellsight plus asthma ahead with the gate closed or open", function()
    for _, limbs in ipairs({ {}, prep() }) do
      fresh({ hellsight = true, asthma = true, guilt = true }, limbs)
      Algedonic.AntiPriest()
      expect(table.concat(priorities, ",")).toBe("asthma")
    end
  end)

  it("keeps the shield and lockGrows return with the gate closed or open", function()
    for _, limbs in ipairs({ {}, prep() }) do
      fresh({ guilt = true, spiritburn = true }, limbs)
      lockComponents = { "asthma", "slickness" }
      Algedonic.AntiPriest()
      expect(table.concat(commands, ",")).toBe("touch shield")
      expect(#priorities).toBe(0)
    end
  end)

  it("keeps the shield hold and already-shielded checks", function()
    fresh({ guilt = true, spiritburn = true })
    shieldHeld = true
    Algedonic.AntiPriest()
    expect(#commands).toBe(0)
    shieldHeld, ataxia.defences.shield = false, true
    Algedonic.AntiPriest()
    expect(#commands).toBe(0)
  end)

  it("requires a positive measured hit and enough damage on a leg", function()
    fresh({ guilt = true }, { ["left leg"] = { damage = 73, lastHit = 20 } })
    gate(false, "no leg prepped, not prone, no inquisition")
    selfLimbDamage["left leg"] = { damage = 100, lastHit = 0 }
    gate(false, "no leg prepped, not prone, no inquisition")
    selfLimbDamage["left leg"] = { damage = 100 }
    gate(false, "no leg prepped, not prone, no inquisition")
    selfLimbDamage = { ["left arm"] = { damage = 80, lastHit = 20 } }
    gate(false, "no leg prepped, not prone, no inquisition")
  end)

  it("does not use pre-restore settings or freshness as gates", function()
    fresh({ guilt = true }, prep())
    selfLimbDamage.config = { enabled = true, preRestore = false }
    selfLimbDamage.lasthitAt = 1
    gate(true, "left leg prepped")
  end)

  it("fails open with a reason when affliction and limb data are absent", function()
    fresh()
    ataxia, selfLimbDamage = nil, nil
    gate(true, "limb tracking off")
  end)

  for _, leg in ipairs({ "left leg", "right leg" }) do
    it("allows a Fragility-boosted break on the " .. leg, function()
      -- kb/raw/abadmin/zeal_fragility_2761.txt:11-12: about 30% more limb damage.
      fresh({ guilt = true }, { [leg] = { damage = 74, lastHit = 20 } })
      gate(true, leg .. " prepped")
      Algedonic.AntiPriest()
      expect(table.concat(priorities, ",")).toBe("guilt")
      selfLimbDamage[leg].damage = 73.99
      gate(false, "no leg prepped, not prone, no inquisition")
    end)
  end

  it("fails open for disabled tracking and keeps the old affliction order", function()
    fresh({ guilt = true, spiritburn = true }, { config = { enabled = false } })
    gate(true, "limb tracking off")
    Algedonic.AntiPriest()
    ataxia.afflictions.guilt = nil
    Algedonic.AntiPriest()
    expect(table.concat(priorities, ",")).toBe("guilt,spiritburn")
  end)

  it("reports tracking off even when another gate would also open", function()
    fresh({ prone = true }, { config = { enabled = false } })
    gate(true, "limb tracking off")
    ataxia.afflictions, selfLimbDamage = { inquisition = true }, nil
    gate(true, "limb tracking off")
  end)

  it("fails open for missing tracking with guilt or spiritburn", function()
    for _, aff in ipairs({ "guilt", "spiritburn" }) do
      fresh({ [aff] = true })
      selfLimbDamage = nil
      gate(true, "limb tracking off")
      Algedonic.AntiPriest()
      expect(table.concat(priorities, ",")).toBe(aff)
    end
  end)

  it("refreshes prep through Prioritize and its shared slot checks on limb damage", function()
    for _, aff in ipairs({ "guilt", "spiritburn" }) do
      fresh({ [aff] = true }, { ["left leg"] = { damage = 73, lastHit = 20 } })
      local checked = {}
      Algedonic.loyalFirst = function() checked[#checked + 1] = "loyal" end
      Algedonic.skullGuard = function() checked[#checked + 1] = "skull" end
      Algedonic.Prioritize()
      expect(#priorities).toBe(0)
      checked = {}
      selfLimbDamage["left leg"].damage = 74
      local h = handlers[ataxiaTemp.priestLimbHandler]
      expect(h.event).toBe("self limb damaged")
      h.fn(h.event, "left leg", 74)
      expect(table.concat(priorities, ",")).toBe(aff)
      expect(table.concat(checked, ",")).toBe("loyal,skull")
    end
  end)

  it("refuses limb events outside Priest or without either affliction with a reason", function()
    fresh({ guilt = true }, prep())
    local called = 0
    Algedonic.Prioritize = function() called = called + 1 end
    local h = handlers[ataxiaTemp.priestLimbHandler]
    for _, class in ipairs({ "Magi", "" }) do
      facing = class
      local ran, why = h.fn(h.event)
      expect(ran).toBeFalse()
      expect(type(why)).toBe("string")
      expect(#why > 0).toBeTrue()
    end
    facing, ataxia.afflictions = "Priest", {}
    local ran, why = h.fn(h.event)
    expect(ran).toBeFalse()
    expect(type(why)).toBe("string")
    expect(#why > 0).toBeTrue()
    expect(called).toBe(0)
  end)

  it("kills the old limb handler before registering its replacement on reload", function()
    fresh({ guilt = true }, prep())
    local old = ataxiaTemp.priestLimbHandler
    expect(type(old)).toBe("number")
    local register = registerAnonymousEventHandler
    registerAnonymousEventHandler = function(event, fn)
      if event == "self limb damaged" then expect(handlers[old]).toBeNil() end
      return register(event, fn)
    end
    dofile(SCRIPT)
    local count = 0
    for _, h in pairs(handlers) do
      if h.event == "self limb damaged" then count = count + 1 end
    end
    expect(count).toBe(1)
    expect(ataxia.priestLimbHandler).toBeNil()
  end)

  it("releases both candidates once when the gate closes, even with a growing lock", function()
    for _, aff in ipairs({ "guilt", "spiritburn" }) do
      fresh({ [aff] = true, prone = true })
      Algedonic.AntiPriest()
      ataxiaTemp.prioSlot = { aff = aff, ours = true }
      ataxia.afflictions.prone = nil
      lockComponents = { "asthma", "slickness" }
      Algedonic.AntiPriest()
      Algedonic.AntiPriest()
      expect(table.concat(releases, ",")).toBe("guilt,spiritburn")
      expect(table.concat(commands, ",")).toBe("curing prioaff none")
      expect(ataxiaTemp.prioSlot).toBeNil()
    end
  end)

  it("leaves player-owned and unrelated slots alone when the gate closes", function()
    for _, slot in ipairs({ { aff = "guilt" }, { aff = "spiritburn" }, { aff = "asthma", ours = true } }) do
      fresh({ guilt = true, prone = true })
      Algedonic.AntiPriest()
      ataxiaTemp.prioSlot = slot
      ataxia.afflictions.prone = nil
      Algedonic.AntiPriest()
      expect(table.concat(releases, ",")).toBe("guilt,spiritburn")
      expect(#commands).toBe(0)
      expect(ataxiaTemp.prioSlot).toBe(slot)
    end
  end)

  it("does not release slots on first closed observation or while the gate stays open", function()
    fresh({ guilt = true })
    Algedonic.AntiPriest()
    expect(#releases).toBe(0)
    ataxia.afflictions.prone = true
    Algedonic.AntiPriest()
    Algedonic.AntiPriest()
    expect(#releases).toBe(0)
  end)

  it("echoes once per open or closed state, including first observation", function()
    fresh({ guilt = true })
    Algedonic.AntiPriest()
    Algedonic.AntiPriest()
    expect(#echoes).toBe(1)
    expect(echoes[1]).toBe("PRIEST: no leg prepped, not prone, no inquisition - guilt and spiritburn wait")
    expect(ataxiaTemp.priestInquisitionGate).toBeFalse()
    selfLimbDamage = prep()
    Algedonic.AntiPriest()
    Algedonic.AntiPriest()
    expect(#echoes).toBe(2)
    expect(echoes[2]).toBe("PRIEST: left leg prepped - guilt and spiritburn cured first")
    expect(ataxiaTemp.priestInquisitionGate).toBeTrue()
    ataxia.afflictions.prone = true
    Algedonic.AntiPriest()
    expect(#echoes).toBe(2) -- a different reason is still the same open state
    ataxia.afflictions.prone, selfLimbDamage = nil, {}
    Algedonic.AntiPriest()
    Algedonic.AntiPriest()
    expect(#echoes).toBe(3)
    expect(echoes[3]).toBe(echoes[1])
    expect(ataxiaTemp.priestInquisitionGate).toBeFalse()
    expect(ataxia.priestInquisitionGate).toBeNil()
    for _, message in ipairs(echoes) do
      expect(message:find("[^%z\1-\127]")).toBeNil()
    end
  end)
end)
end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
