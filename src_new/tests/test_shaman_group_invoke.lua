-- test_shaman_group_invoke.lua -- the Shaman group strategy's order (shamanOffense.buildAttack, strategy "group")
--
-- The maintainer's rule (2026-11-29): when soulrend or coagulation is ready, the regular curse + that invoke
-- goes first (a regular curse charges jinx; swiftcurse does not), and the jinx then fires. Bloodlet never
-- counts. Soulrend counts only with a doll of this target (it has no cooldown flag and works through the doll
-- link), so in group mode, which never fashions a doll, it never counts. Every other round is swiftcurse-first.
-- Before this, swiftcurse (charge > 1) and the bare recharge (charge <= 1) between them took every round with
-- a numeric curseCharge, so no invoke went out and jinx was never charged in group mode.
--
-- Loads the real 028_Shaman_Offense.lua. Files share ONE Lua state: every global touched here is saved at the
-- top and restored at the bottom (including the globals the file itself defines).

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local saved = {
  target = target, shaman = shaman, ataxiaTemp = ataxiaTemp, tAffs = tAffs, tBals = tBals,
  curseCharge = curseCharge, combatQueue = combatQueue, haveAff = haveAff,
  haveAffV3 = haveAffV3, affConfigV3 = affConfigV3, shamanOffense = shamanOffense,
  getLockingAffliction = getLockingAffliction,
}

shamanOffense = nil -- load the file fresh
local ok, err = pcall(dofile, "src_new/scripts/levi_ataxia/levi/levi_scripts/shaman/028_Shaman_Offense.lua")
if not ok then error("Failed to load 028_Shaman_Offense.lua: " .. tostring(err)) end

local affs
-- opts: affs, bound (spirits), charge, jinx, mode (default group), doll (true = dollTarget is the target),
-- bleed, coagulate (cooldown flag), bloodlet (cooldown flag)
local function reset(opts)
  opts = opts or {}
  target = "Nikolais"
  affs = {}
  for k, v in pairs(opts.affs or {}) do affs[k] = v end
  tAffs = { bleed = opts.bleed or 0 }
  tBals = {}
  affConfigV3, haveAffV3 = nil, nil
  haveAff = function(a) return affs[a] and true or false end
  getLockingAffliction = function() return "weariness" end
  combatQueue = function() return "" end
  curseCharge = opts.charge
  ataxiaTemp = { canJinx = opts.jinx or false, coagulate = opts.coagulate or false,
    bloodlet = opts.bloodlet or false }
  local bound = opts.bound or {}
  shaman = { spiritisbound = function(s) return bound[s] and true or false end }
  shamanOffense.state.mode = opts.mode or "group"
  shamanOffense.state.strategy = "group"
  shamanOffense.state.dollTarget = opts.doll and "Nikolais" or "Someone"
  shamanOffense.state.swiftFired = false
  shamanOffense.state.jinxUsedThisCycle = false
  shamanOffense.state.relapseTarget = nil
end

-- Coagulation ready: haemophilia up, aspar bound, bleeding 200 or more, off cooldown.
local COAG = { affs = { haemophilia = true }, bound = { aspar = true }, bleed = 250 }
local function with(base, extra)
  local t = {}
  for k, v in pairs(base) do t[k] = v end
  for k, v in pairs(extra or {}) do t[k] = v end
  return t
end

describe("Shaman group strategy: a ready priority invoke goes before swiftcurse", function()
  it("coagulation ready, 5 charges -> the regular curse + coagulation", function()
    reset(with(COAG, { charge = 5 }))
    expect(shamanOffense.buildAttack()).toBe("curse Nikolais impatience invoke coagulation paralysis")
  end)

  it("coagulation ready while soulrend's gate is met with no doll -> coagulation is not hidden", function()
    reset(with(COAG, { charge = 5, affs = { haemophilia = true, confusion = true },
      bound = { aspar = true, maligus = true } }))
    expect(shamanOffense.canSoulrend()).toBeTrue()
    expect(shamanOffense.selectInvoke("impatience")).toBe("invoke soulrend") -- other strategies: unchanged
    expect(shamanOffense.buildAttack()).toBe("curse Nikolais impatience invoke coagulation paralysis")
  end)

  it("coagulation on cooldown -> swiftcurse", function()
    reset(with(COAG, { charge = 5, coagulate = true }))
    expect(shamanOffense.buildAttack()).toBe("swiftcurse Nikolais impatience")
  end)

  it("soulrend with a doll of this target (mode not group), 5 charges -> the regular curse + soulrend", function()
    reset({ charge = 5, mode = "lock", doll = true, affs = { confusion = true }, bound = { maligus = true } })
    expect(shamanOffense.buildAttack()).toBe("curse Nikolais impatience invoke soulrend")
  end)

  it("soulrend's gate met in group mode (no doll) -> swiftcurse, even with dollTarget left on the target", function()
    reset({ charge = 5, doll = true, affs = { confusion = true }, bound = { maligus = true } })
    expect(shamanOffense.holdsDollOfTarget()).toBeFalse()
    expect(shamanOffense.buildAttack()).toBe("swiftcurse Nikolais impatience")
  end)

  it("only bloodlet ready, 5 charges -> swiftcurse (bloodlet never counts)", function()
    reset({ charge = 5, bound = { teraile = true } })
    expect(shamanOffense.selectInvoke("impatience")).toBe("invoke bloodlet Nikolais")
    expect(shamanOffense.buildAttack()).toBe("swiftcurse Nikolais impatience")
  end)
end)

describe("Shaman group strategy: jinx, swiftcurse, recharge, unknown charge", function()
  it("a charged jinx with 5 charges -> jinx (before swiftcurse)", function()
    reset({ charge = 5, jinx = true })
    expect(shamanOffense.buildAttack():find("^stand;jinx impatience ") ~= nil).toBeTrue()
  end)

  it("nothing ready, 5 charges -> swiftcurse", function()
    reset({ charge = 5 })
    expect(shamanOffense.buildAttack()).toBe("swiftcurse Nikolais impatience")
  end)

  it("1 charge -> a bare swiftcurse recharge", function()
    reset({ charge = 1 })
    expect(shamanOffense.buildAttack()).toBe("swiftcurse")
  end)

  it("nil charge -> the regular curse (with bloodlet when it is ready), as before", function()
    reset({ charge = nil })
    expect(shamanOffense.buildAttack()).toBe("curse Nikolais impatience")
    reset({ charge = nil, bound = { teraile = true } })
    expect(shamanOffense.buildAttack()).toBe("curse Nikolais impatience invoke bloodlet Nikolais")
  end)

  it("the cycle does not repeat: curse + coagulation, then jinx, then swiftcurse", function()
    reset(with(COAG, { charge = 5 }))
    expect(shamanOffense.buildAttack()).toBe("curse Nikolais impatience invoke coagulation paralysis")
    -- the game lines: 006_Coagulate sets the cooldown, 001_Can_Jinx the charge
    ataxiaTemp.coagulate, ataxiaTemp.canJinx = true, true
    expect(shamanOffense.buildAttack():find("^stand;jinx ") ~= nil).toBeTrue()
    -- 002_Can't_Jinx on the jinx's cast line
    ataxiaTemp.canJinx = false
    expect(shamanOffense.buildAttack()).toBe("swiftcurse Nikolais impatience")
  end)
end)

-- Restore
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
target, shaman, ataxiaTemp, tAffs, tBals = saved.target, saved.shaman, saved.ataxiaTemp, saved.tAffs, saved.tBals
curseCharge, combatQueue, haveAff = saved.curseCharge, saved.combatQueue, saved.haveAff
haveAffV3, affConfigV3, shamanOffense = saved.haveAffV3, saved.affConfigV3, saved.shamanOffense
getLockingAffliction = saved.getLockingAffliction
