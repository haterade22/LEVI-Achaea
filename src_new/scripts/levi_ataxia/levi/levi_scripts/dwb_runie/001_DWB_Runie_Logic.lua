--[[mudlet
type: script
name: DWB Runie Logic
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- RuneWarden
- DWB Runie
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
===============================================================================
                    RUNEWARDEN DWB UNIFIED OFFENSE
===============================================================================

KILL PATHS:

  TORSO DAMAGE (rwtorso):
    Prep legs + torso → break legs (expend → prone) → assault torso (flails)
    → morningstar pressure → assault torso again → repeat until dead
    FORK: If target RESTOREs torso → pivot to skull fractures → pulp

  HEAD PULP (rwpulp):
    Prep head + legs → break legs (expend → prone) → break head
    → assault head (7 mom, mangles) → skull fractures → pulp

  GROUP (rwgroup):
    Prone + torso damage for team coordination

RUNE SETUP (per weapon):
  sketch nairat on each morningstar and each flail
  sketch configuration wielded isaz wunjo sowulu (on each weapon)
  empower priority set isaz wunjo sowulu (sent before each attack)

PARRY HANDLING (all modes):
  A. 2+ momentum → doublewhirl torso/head expend left_arm expend
  B. 1 momentum  → doublewhirl left_arm expend <unprepped non-parried limb>
  C. 0 momentum  → doublewhirl (untargeted, generate momentum)
===============================================================================
]]--

DWBWhirlDamage = DWBWhirlDamage or 0

dwbRunie = dwbRunie or {}

-------------------------------------------------------------------------------
-- CONFIG (editable)
-------------------------------------------------------------------------------

dwbRunie.config = dwbRunie.config or {
  -- { morningstar = { left = <item>, right = <item> }, flail = ... } overrides the two weapons. With none here they
  -- are the player's own (ataxia_bluntWeapons, misc_scripts/038; `ataxia setup weapons set mstar1 <id>`).
  weapons = {},
  empower = {
    morningstar = "isaz wunjo sowulu",
    flail       = "isaz wunjo sowulu",
  },
  prepThreshold       = 99.9,
  breakThreshold      = 100,
  bisectThreshold     = 34,
  skullFracturesForPulp = 5,
}

-------------------------------------------------------------------------------
-- STATE (per-fight, auto-reset on target change)
-------------------------------------------------------------------------------

dwbRunie.state = dwbRunie.state or {
  mode       = "torso",
  lastTarget = nil,
}

-------------------------------------------------------------------------------
-- MODE SWITCHING
-------------------------------------------------------------------------------

function dwbRunie.setMode(mode)
  if dwbRunie.state.mode ~= mode then
    dwbRunie.state.mode = mode
    ataxiaEcho("DWB Runie mode: " .. mode:upper())
  end
end

function dwbRunie.status()
  local st = dwbRunie.state
  local mom = dwbRunie.getMomentum()
  local sp = ataxia.settings.separator

  ataxiaEcho("=== DWB Runie Status ===")
  ataxiaEcho("Mode: " .. (st.mode or "torso"):upper())
  ataxiaEcho("Momentum: " .. mom)

  if target and lb and lb[target] and lb[target].hits then
    local limbs = {"left leg", "right leg", "head", "torso", "left arm", "right arm"}
    for _, limb in ipairs(limbs) do
      local dmg = dwbRunie.getLimbDamage(limb)
      local status = ""
      if dwbRunie.isBroken(limb) then status = " [BROKEN]"
      elseif dwbRunie.isPrepped(limb) then status = " [PREPPED]"
      elseif dwbRunie.isDWPrepped(limb) then status = " [DW-PREPPED]"
      end
      ataxiaEcho(string.format("  %-10s %5.1f%%%s", limb, dmg, status))
    end
    if ataxiaTemp.fractures then
      ataxiaEcho("  Skull fractures: " .. (ataxiaTemp.fractures.skullfractures or 0))
      ataxiaEcho("  Cracked ribs:    " .. (ataxiaTemp.fractures.crackedribs or 0))
    end
  else
    ataxiaEcho("  No target or no limb data")
  end
end

-------------------------------------------------------------------------------
-- DIAGNOSTIC ECHO
-------------------------------------------------------------------------------

function dwbRunie.diagnosticEcho(phase)
  local mom = dwbRunie.getMomentum()
  local ll = dwbRunie.getLimbDamage("left leg")
  local rl = dwbRunie.getLimbDamage("right leg")
  local t = dwbRunie.getLimbDamage("torso")
  local h = dwbRunie.getLimbDamage("head")
  local mode = (dwbRunie.state.mode or "torso"):upper()
  local prone = dwbRunie.isProne() and " PRONE" or ""
  local sf = (ataxiaTemp.fractures and ataxiaTemp.fractures.skullfractures or 0)
  local cr = (ataxiaTemp.fractures and ataxiaTemp.fractures.crackedribs or 0)
  local fracInfo = ""
  if sf > 0 or cr > 0 then
    fracInfo = string.format(" SF:%d CR:%d", sf, cr)
  end

  cecho(string.format("\n<yellow>[%s]<reset> <cyan>%s<reset>%s Mom:<white>%d<reset> | LL:<white>%.0f%%<reset> RL:<white>%.0f%%<reset> T:<white>%.0f%%<reset> H:<white>%.0f%%<reset>%s",
    mode, phase, prone, mom, ll, rl, t, h, fracInfo))
end

-------------------------------------------------------------------------------
-- HELPERS: LIMB DAMAGE
-------------------------------------------------------------------------------

function dwbRunie.getLimbDamage(limb)
  if not target or not lb or not lb[target] or not lb[target].hits then return 0 end
  return tonumber(lb[target].hits[limb]) or 0
end

function dwbRunie.getWhirlDamage()
  return tonumber(DWBWhirlDamage) or 0
end

-- One whirl hit would break this limb (single weapon hit)
function dwbRunie.isPrepped(limb)
  local dmg = dwbRunie.getLimbDamage(limb)
  local whirl = dwbRunie.getWhirlDamage()
  if whirl <= 0 then return false end
  return (dmg + whirl >= dwbRunie.config.prepThreshold) and not dwbRunie.isBroken(limb)
end

-- Doublewhirl (both weapons on same limb) would break this limb
function dwbRunie.isDWPrepped(limb)
  local dmg = dwbRunie.getLimbDamage(limb)
  local whirl2 = dwbRunie.getWhirlDamage() * 2
  if whirl2 <= 0 then return false end
  return (dmg + whirl2 >= dwbRunie.config.prepThreshold) and not dwbRunie.isBroken(limb)
end

function dwbRunie.isBroken(limb)
  local dmg = dwbRunie.getLimbDamage(limb)
  if dmg >= dwbRunie.config.breakThreshold then return true end
  local affName = "damaged" .. limb:gsub(" ", "")
  return dwbRunie.hasAff(affName)
end

function dwbRunie.isMangled(limb)
  if dwbRunie.getLimbDamage(limb) >= 200 then return true end
  if limb == "head" then return dwbRunie.hasAff("concussion") end
  return false
end

-------------------------------------------------------------------------------
-- HELPERS: COMBAT STATE
-------------------------------------------------------------------------------

function dwbRunie.getMomentum()
  return tonumber(ataxia.vitals.class) or 0
end

function dwbRunie.canAssaultHead()
  return dwbRunie.getMomentum() >= 7
end

function dwbRunie.canAssaultTorso()
  return dwbRunie.getMomentum() >= 3
end

function dwbRunie.canDoubleAssaultTorso()
  return dwbRunie.getMomentum() >= 6
end

function dwbRunie.canPulp()
  if not dwbRunie.hasAff("prone") then return false end
  if dwbRunie.isMangled("head") then return true end
  if ataxiaTemp.fractures and (ataxiaTemp.fractures.skullfractures or 0) >= dwbRunie.config.skullFracturesForPulp then
    return true
  end
  return false
end

function dwbRunie.isProne()
  return dwbRunie.hasAff("prone")
end

function dwbRunie.isParried()
  return ataxiaTemp.parriedLimb and ataxiaTemp.parriedLimb ~= "none"
end

function dwbRunie.getParriedLimb()
  return ataxiaTemp.parriedLimb or "none"
end

function dwbRunie.isParryDisabled()
  return dwbRunie.hasAff("numbedleftarm")
end

function dwbRunie.useBisect()
  return ataxiaTemp.lastAssess and ataxiaTemp.lastAssess <= dwbRunie.config.bisectThreshold
end

-------------------------------------------------------------------------------
-- HELPERS: AFFLICTION TRACKING (V3 → V1)
-------------------------------------------------------------------------------

function dwbRunie.hasAff(aff)
  -- V3 system (highest priority - probability-based)
  if affConfigV3 and affConfigV3.enabled then
    return haveAffV3(aff)
  end
  -- V1 fallback
  if tAffs and tAffs[aff] then
    return true
  end
  return false
end

-- THE DECISION LOG (misc_scripts/034; docs/plans/decision-log.md, Stage 4b). The pvp frame the key alias
-- opened (a round no key started: a prompt, a timer: opens its own here, as combatQueue does) gets this
-- dispatcher's choice and the options it refused. All of it is a no-op with the log off or no pvp frame on
-- top. THE INVARIANT: a record call never changes a return value, a send or a state.
local wHead, wMine, wRoute = nil, nil, nil

local function wTop()
  local W = ataxiaWhy
  if not (W and W.live and W.live()) then return nil end
  local ok, top = pcall(function() local w = W.state(); return w.stack[#w.stack] end)
  if ok and top == "pvp" then return W end
  return nil
end

local function wOpen(route)
  wHead, wMine, wRoute = type(route) == "table" and route[1] or route, nil, nil
  local W = ataxiaWhy
  if not (W and W.on and W.live and W.open) then return end
  pcall(function()
    if W.on() and not W.live() then W.open("pvp", { press = "other" }) end
  end)
  if wTop() then
    pcall(function()
      local f = ataxiaWhy.state().frames.pvp
      local names = type(route) == "table" and route or { route }
      for _, nm in ipairs(names) do
        if f and f.pick == nm then
          wRoute = nm
          if f.pickWhy then wHead = nm .. ": " .. f.pickWhy end
          break
        end
      end
    end)
  end
end

local function wSkip(name, why, ...)
  local W = wTop()
  if not W then return end
  local n = select("#", ...)
  local args = { ... }
  for i = 1, n do args[i] = tostring(args[i]) end
  W.skip(name, why, unpack(args, 1, n))
end

local function wHold(why, ...)
  local W = wTop()
  if not W then return end
  local n = select("#", ...)
  local args = { ... }
  for i = 1, n do args[i] = tostring(args[i]) end
  W.hold(why, unpack(args, 1, n))
end

-- The pick. A pick another system already made in this frame (combatQueue's) stays; ours then becomes a
-- TAKEN skip, as combatQueue does it.
local function wPick(name, why, ...)
  local W = wTop()
  if not W then return end
  local n = select("#", ...)
  local args = { ... }
  for i = 1, n do args[i] = tostring(args[i]) end
  pcall(function()
    local text = tostring(wHead) .. " | " .. string.format(why, unpack(args, 1, n))
    local f = W.state().frames.pvp
    if f and f.pick and f.pick ~= wRoute and f.pick ~= wMine then
      W.skip(name, "TAKEN: %s", text)
    else
      wMine = name
      W.pick(name, "%s", text)
    end
  end)
end

-------------------------------------------------------------------------------
-- HELPERS: COMMAND BUILDING
-------------------------------------------------------------------------------

function dwbRunie.wield(weaponType)
  if weaponType ~= "morningstar" and weaponType ~= "flail" then return "" end
  local w = dwbRunie.config.weapons[weaponType]
  local left, right = ataxia_bluntWeapons(weaponType)
  if w then left, right = w.left, w.right end
  return "wield left " .. left .. ";wield right " .. right
end

function dwbRunie.empower(weaponType)
  local emp = dwbRunie.config.empower[weaponType]
  if not emp then return "" end
  -- Only send empower when switching weapon types (prevents spam)
  if dwbRunie.state.lastEmpowerType == weaponType then return "" end
  dwbRunie.state.lastEmpowerType = weaponType
  return "empower priority set " .. emp
end

function dwbRunie.wieldAndEmpower(weaponType)
  local emp = dwbRunie.empower(weaponType)
  if emp ~= "" then
    return dwbRunie.wield(weaponType) .. ";" .. emp
  else
    return dwbRunie.wield(weaponType)
  end
end

-- Build prefix: combatQueue + wield + empower
function dwbRunie.buildPrefix(weaponType)
  return combatQueue() .. dwbRunie.wieldAndEmpower(weaponType) .. ";"
end

function dwbRunie.sendAttack(atk)
  if not atk or atk == "" then return end
  if not table.contains(ataxia.playersHere, target) then
    wHold("dwbRunie.sendAttack: %s is not in ataxia.playersHere, nothing sent", target)
  end
  if table.contains(ataxia.playersHere, target) then
    if not engaged then
      send("queue addclearfull free " .. atk .. ";engage " .. target)
      engaged = true
    else
      send("queue addclearfull free " .. atk)
    end
    -- Anti-spam cooldown (0.3s)
    dwbRunie.state.atkCooldown = true
    if dwbRunie.state.atkTimer then killTimer(dwbRunie.state.atkTimer) end
    dwbRunie.state.atkTimer = tempTimer(0.3, function()
      dwbRunie.state.atkCooldown = false
      dwbRunie.state.atkTimer = nil
    end)
  end
end

-------------------------------------------------------------------------------
-- HELPERS: LIMB SELECTION
-------------------------------------------------------------------------------

-- Returns the limb with lower damage (prep that one first)
function dwbRunie.lowerDamageLimb(limbA, limbB)
  return dwbRunie.getLimbDamage(limbA) <= dwbRunie.getLimbDamage(limbB) and limbA or limbB
end

-- Get list of limbs from the prep set that still need prep (not prepped, not broken)
function dwbRunie.getUnpreppedLimbs(prepLimbs)
  local unprepped = {}
  for _, limb in ipairs(prepLimbs) do
    if not dwbRunie.isPrepped(limb) and not dwbRunie.isBroken(limb) then
      table.insert(unprepped, limb)
    end
  end
  return unprepped
end

-- Check if all prep targets are prepped or broken
function dwbRunie.allPrepped(prepLimbs)
  for _, limb in ipairs(prepLimbs) do
    if not dwbRunie.isPrepped(limb) and not dwbRunie.isBroken(limb) then
      return false
    end
  end
  return true
end

-- Pick unprepped limb that isn't the parried one
function dwbRunie.pickUnparriedUnprepped(prepLimbs)
  local parried = dwbRunie.getParriedLimb()
  local unprepped = dwbRunie.getUnpreppedLimbs(prepLimbs)
  for _, limb in ipairs(unprepped) do
    if limb ~= parried then return limb end
  end
  -- All unprepped limbs are parried — fall back to any unprepped
  if #unprepped > 0 then return unprepped[1] end
  -- All prepped — pick a safe limb (never hit prepped)
  return dwbRunie.pickSafeLimb()
end

-- Pick a safe limb to hit (not prepped, not broken, not parried)
function dwbRunie.pickSafeLimb(avoidLimbs)
  local parried = dwbRunie.getParriedLimb()
  local candidates = {"right arm", "left arm", "head", "torso", "left leg", "right leg"}
  for _, limb in ipairs(candidates) do
    if not dwbRunie.isPrepped(limb) and not dwbRunie.isBroken(limb) and limb ~= parried then
      local avoid = false
      if avoidLimbs then
        for _, al in ipairs(avoidLimbs) do
          if al == limb then avoid = true; break end
        end
      end
      if not avoid then return limb end
    end
  end
  return "right arm"
end

-------------------------------------------------------------------------------
-- SHARED: PARRY RESPONSE (used by all modes during PREP)
-------------------------------------------------------------------------------

function dwbRunie.buildParryResponse(prepLimbs, primaryExpendLimb)
  local mom = dwbRunie.getMomentum()
  local sp = ";"
  local pre = dwbRunie.buildPrefix("morningstar")

  if mom >= 2 then
    -- Case A: 2+ momentum → expend primary limb + expend left arm (disable parry)
    return pre .. "doublewhirl " .. target .. " " .. primaryExpendLimb .. " expend left arm expend;sizeup " .. target .. ";assess " .. target
  elseif mom >= 1 then
    -- Case B: 1 momentum → left arm expend + unprepped non-parried limb
    local fillLimb = dwbRunie.pickUnparriedUnprepped(prepLimbs)
    return pre .. "doublewhirl " .. target .. " left arm expend " .. fillLimb .. ";sizeup " .. target .. ";assess " .. target
  else
    -- Case C: 0 momentum → untargeted doublewhirl to generate momentum
    return pre .. "doublewhirl " .. target .. ";sizeup " .. target .. ";assess " .. target
  end
end

-------------------------------------------------------------------------------
-- SHARED: PREP PHASE (used by torso + pulp modes)
-------------------------------------------------------------------------------

function dwbRunie.buildPrepAttack(prepLimbs, primaryExpendLimb)
  local pre = dwbRunie.buildPrefix("morningstar")

  -- Handle parry
  if dwbRunie.isParried() then
    return dwbRunie.buildParryResponse(prepLimbs, primaryExpendLimb)
  end

  -- Normal prep: pick 2 limbs that need work
  local unprepped = dwbRunie.getUnpreppedLimbs(prepLimbs)

  if #unprepped >= 2 then
    -- Two limbs need prep — hit both, lower damage first
    local limb1 = dwbRunie.lowerDamageLimb(unprepped[1], unprepped[2])
    local limb2 = (limb1 == unprepped[1]) and unprepped[2] or unprepped[1]
    return pre .. "doublewhirl " .. target .. " " .. limb1 .. " " .. limb2 .. ";sizeup " .. target .. ";assess " .. target
  elseif #unprepped == 1 then
    local limb = unprepped[1]
    local dmg = dwbRunie.getLimbDamage(limb)
    local whirl = dwbRunie.getWhirlDamage()
    if dmg + (whirl * 2) >= dwbRunie.config.breakThreshold then
      -- Double up would break — pair with safe filler to avoid breaking during prep
      local safeLimb = dwbRunie.pickSafeLimb({limb})
      return pre .. "doublewhirl " .. target .. " " .. limb .. " " .. safeLimb .. ";sizeup " .. target .. ";assess " .. target
    else
      -- Safe to double up
      return pre .. "doublewhirl " .. target .. " " .. limb .. " " .. limb .. ";sizeup " .. target .. ";assess " .. target
    end
  else
    -- All prepped (shouldn't reach here if allPrepped check is done first)
    return nil
  end
end

-------------------------------------------------------------------------------
-- SHARED: BREAK PHASE (legs + disable parry)
-------------------------------------------------------------------------------

function dwbRunie.buildBreakSequence(targetLimb)
  local pre = dwbRunie.buildPrefix("morningstar")
  local mom = dwbRunie.getMomentum()

  -- Step 1: Disable parry if needed (pair with safe limb — never hit a prepped limb)
  if not dwbRunie.isParryDisabled() and mom >= 1 then
    local safeLimb = dwbRunie.pickSafeLimb({"left arm"})
    return pre .. "doublewhirl " .. target .. " left arm expend " .. safeLimb .. ";sizeup " .. target .. ";assess " .. target
  end

  -- Step 2: Double break legs (parry disabled or no momentum for it)
  local legsNeedBreak = not dwbRunie.isBroken("left leg") or not dwbRunie.isBroken("right leg")
  if legsNeedBreak then
    -- Handle clumsiness
    local disciplineCmd = ataxia.afflictions.clumsiness and "discipline;" or ""
    return pre .. disciplineCmd .. "doublewhirl " .. target .. " right leg expend left leg;sizeup " .. target .. ";assess " .. target
  end

  -- Step 3: Break target limb (head or torso) — target should be prone now
  if not dwbRunie.isBroken(targetLimb) then
    local safeLimb = dwbRunie.pickSafeLimb({targetLimb})
    return pre .. "doublewhirl " .. target .. " " .. targetLimb .. " " .. safeLimb .. ";sizeup " .. target .. ";assess " .. target
  end

  return nil -- All broken, proceed to execute
end

-------------------------------------------------------------------------------
-- SHARED: SKULL FRACTURE LOOP
-------------------------------------------------------------------------------

function dwbRunie.buildSkullFractureAttack()
  local pre = dwbRunie.buildPrefix("morningstar")
  local mom = dwbRunie.getMomentum()

  if mom >= 2 then
    return pre .. "doublewhirl " .. target .. " head expend head expend;sizeup " .. target .. ";assess " .. target
  elseif mom >= 1 then
    return pre .. "doublewhirl " .. target .. " head expend head;sizeup " .. target .. ";assess " .. target
  else
    return pre .. "doublewhirl " .. target .. " head head;sizeup " .. target .. ";assess " .. target
  end
end

-------------------------------------------------------------------------------
-- MODE: TORSO DAMAGE
-------------------------------------------------------------------------------

function dwbRunie.buildTorsoAttack()
  local prepLimbs = {"left leg", "right leg", "torso"}
  local mom = dwbRunie.getMomentum()

  -- EXECUTE: torso already broken — stay in execute, never go back to prep
  if dwbRunie.isBroken("torso") then

    -- ASSAULT TORSO (flails, highest priority when momentum allows). A prone target only (AB ASSAULT,
    -- weaponmastery_assault_2102): on a standing one the round goes into the morningstars below.
    if dwbRunie.isProne() and dwbRunie.canDoubleAssaultTorso() then
      local pre = dwbRunie.buildPrefix("flail")
      return pre .. "falcon slay " .. target .. ";assault " .. target .. " torso;assault " .. target .. " torso;sizeup " .. target .. ";assess " .. target
    elseif dwbRunie.isProne() and dwbRunie.canAssaultTorso() then
      local pre = dwbRunie.buildPrefix("flail")
      return pre .. "falcon slay " .. target .. ";assault " .. target .. " torso;sizeup " .. target .. ";assess " .. target
    end

    -- MORNINGSTAR PRESSURE (build momentum between assaults)
    local pre = dwbRunie.buildPrefix("morningstar")
    if mom >= 2 then
      return pre .. "doublewhirl " .. target .. " torso expend torso expend;sizeup " .. target .. ";assess " .. target
    elseif mom >= 1 then
      return pre .. "doublewhirl " .. target .. " torso expend torso;sizeup " .. target .. ";assess " .. target
    else
      return pre .. "doublewhirl " .. target .. " torso torso;sizeup " .. target .. ";assess " .. target
    end
  end

  -- RESTORATION FORK: torso was broken but target restored it, legs still broken → skull fractures → pulp
  if not dwbRunie.isBroken("torso") and dwbRunie.isBroken("left leg") and dwbRunie.isBroken("right leg") then
    return dwbRunie.buildSkullFractureAttack()
  end

  -- PREP: not all 3 prepped yet
  if not dwbRunie.allPrepped(prepLimbs) then
    return dwbRunie.buildPrepAttack(prepLimbs, "torso")
  end

  -- BREAK SEQUENCE (torso-specific: whirl right leg expend → dwhirl left leg torso)
  local pre = dwbRunie.buildPrefix("morningstar")

  -- Disable parry before breaking (if parried and momentum available)
  if dwbRunie.isParried() and not dwbRunie.isParryDisabled() and mom >= 1 then
    local safeLimb = dwbRunie.pickSafeLimb({"left arm"})
    return pre .. "doublewhirl " .. target .. " left arm expend " .. safeLimb .. ";sizeup " .. target .. ";assess " .. target
  end

  -- Step 1: Break right leg with expend (single whirl → fast, prone)
  if not dwbRunie.isBroken("right leg") then
    return pre .. "whirl " .. target .. " right leg expend;sizeup " .. target .. ";assess " .. target
  end

  -- Step 2: Break left leg + torso simultaneously (target should be prone now)
  if not dwbRunie.isBroken("left leg") or not dwbRunie.isBroken("torso") then
    return pre .. "doublewhirl " .. target .. " left leg torso;sizeup " .. target .. ";assess " .. target
  end

  -- Fallback: doublewhirl torso for momentum
  return pre .. "doublewhirl " .. target .. " torso torso;sizeup " .. target .. ";assess " .. target
end

-------------------------------------------------------------------------------
-- MODE: HEAD PULP
-------------------------------------------------------------------------------

function dwbRunie.buildPulpAttack()
  local prepLimbs = {"left leg", "right leg", "head", "torso"}
  local mom = dwbRunie.getMomentum()

  -- EXECUTE: head already broken — stay in execute, never go back to prep
  if dwbRunie.isBroken("head") then

    -- TUMBLE FORK: target escaped prone → pivot to torso (already prepped)
    if not dwbRunie.isProne() then
      if not dwbRunie.isBroken("torso") then
        local pre = dwbRunie.buildPrefix("morningstar")
        local safeLimb = dwbRunie.pickSafeLimb({"torso"})
        return pre .. "doublewhirl " .. target .. " torso " .. safeLimb .. ";sizeup " .. target .. ";assess " .. target
      end
      -- No ASSAULT here: the target stands, and it needs a prone one (AB ASSAULT).
      local pre = dwbRunie.buildPrefix("morningstar")
      return pre .. "doublewhirl " .. target .. " torso torso;sizeup " .. target .. ";assess " .. target
    end

    -- ASSAULT HEAD (7 momentum → mangles head instantly)
    if not dwbRunie.isMangled("head") then
      if dwbRunie.canAssaultHead() then
        local pre = dwbRunie.buildPrefix("morningstar")
        return pre .. "falcon slay " .. target .. ";assault " .. target .. " head;sizeup " .. target .. ";assess " .. target
      end
    end

    -- SKULL FRACTURE LOOP (build to 5 skull fractures or head already mangled)
    return dwbRunie.buildSkullFractureAttack()
  end

  -- RESTORATION FORK: head was broken but target restored it while prone → pivot to torso
  -- (checked here because head is NOT broken, but torso IS — means we were in execute and they restored head)
  if dwbRunie.isBroken("torso") and dwbRunie.isProne() then
    if dwbRunie.canAssaultTorso() then
      local pre = dwbRunie.buildPrefix("flail")
      return pre .. "falcon slay " .. target .. ";assault " .. target .. " torso;sizeup " .. target .. ";assess " .. target
    else
      local pre = dwbRunie.buildPrefix("morningstar")
      return pre .. "doublewhirl " .. target .. " torso torso;sizeup " .. target .. ";assess " .. target
    end
  end

  -- PREP: not all 4 prepped yet (legs + head + torso — torso prepped for fork options)
  if not dwbRunie.allPrepped(prepLimbs) then
    return dwbRunie.buildPrepAttack(prepLimbs, "head")
  end

  -- BREAK SEQUENCE (pulp-specific: whirl right leg expend → dwhirl left leg head)
  local pre = dwbRunie.buildPrefix("morningstar")

  -- Disable parry before breaking (if parried and momentum available)
  if dwbRunie.isParried() and not dwbRunie.isParryDisabled() and mom >= 1 then
    local safeLimb = dwbRunie.pickSafeLimb({"left arm"})
    return pre .. "doublewhirl " .. target .. " left arm expend " .. safeLimb .. ";sizeup " .. target .. ";assess " .. target
  end

  -- Step 1: Break right leg with expend (single whirl → prone)
  if not dwbRunie.isBroken("right leg") then
    return pre .. "whirl " .. target .. " right leg expend;sizeup " .. target .. ";assess " .. target
  end

  -- Step 2: Break left leg + head simultaneously (target should be prone now)
  if not dwbRunie.isBroken("left leg") or not dwbRunie.isBroken("head") then
    return pre .. "doublewhirl " .. target .. " left leg head;sizeup " .. target .. ";assess " .. target
  end

  -- Fallback: doublewhirl head for momentum
  return pre .. "doublewhirl " .. target .. " head head;sizeup " .. target .. ";assess " .. target
end

-------------------------------------------------------------------------------
-- MODE: GROUP
-------------------------------------------------------------------------------

function dwbRunie.buildGroupAttack()
  -- Group mode: focus on prone + torso damage, party callouts
  local prepLimbs = {"left leg", "right leg", "torso"}

  -- Prep
  if not dwbRunie.allPrepped(prepLimbs) then
    return dwbRunie.buildPrepAttack(prepLimbs, "torso")
  end

  -- Break
  if not dwbRunie.isBroken("left leg") or not dwbRunie.isBroken("right leg") or not dwbRunie.isBroken("torso") then
    return dwbRunie.buildBreakSequence("torso")
  end

  -- Execute: same as torso but with party callout
  if partyrelay and not ataxia.afflictions.aeon then
    if ataxia_partyCallAllowed(target) then send("pt " .. target .. " PRONE + TORSO BROKEN - PILE ON") end
  end

  -- Assault or morningstar pressure
  if dwbRunie.isProne() and dwbRunie.isBroken("torso") then
    if dwbRunie.canAssaultTorso() then
      local pre = dwbRunie.buildPrefix("flail")
      return pre .. "falcon slay " .. target .. ";assault " .. target .. " torso;sizeup " .. target .. ";assess " .. target
    end
  end

  local pre = dwbRunie.buildPrefix("morningstar")
  local mom = dwbRunie.getMomentum()
  if mom >= 2 then
    return pre .. "doublewhirl " .. target .. " torso expend torso expend;sizeup " .. target .. ";assess " .. target
  elseif mom >= 1 then
    return pre .. "doublewhirl " .. target .. " torso expend torso;sizeup " .. target .. ";assess " .. target
  else
    return pre .. "doublewhirl " .. target .. " torso torso;sizeup " .. target .. ";assess " .. target
  end
end

-------------------------------------------------------------------------------
-- MAIN DISPATCH
-------------------------------------------------------------------------------

function dwbRunie.dispatch()
  wOpen("dwbRunie.dispatch")
  -- Balance gate: don't compute/send when off balance
  if gmcp.Char.Vitals.bal ~= "1" then
    wHold("dwbRunie.dispatch: balance is %s, not 1", gmcp.Char.Vitals.bal)
    return
  end

  -- Anti-spam: 0.3s cooldown prevents duplicate sends during network round-trip
  if dwbRunie.state.atkCooldown then
    wHold("dwbRunie.dispatch: the 0.3 s anti-spam cooldown after the last send is running")
    return
  end

  -- Target change detection
  if dwbRunie.state.lastTarget ~= target then
    dwbRunie.state.lastTarget = target
  end

  -- Safety checks
  if not target or target == "" then
    wHold("dwbRunie.dispatch: no target set")
    ataxiaEcho("No target set!")
    return
  end

  if not table.contains(ataxia.playersHere, target) then
    wHold("dwbRunie.dispatch: %s is not in ataxia.playersHere", target)
    return
  end

  -- Rebound hold gate
  if reboundHold and reboundHold.gate(dwbRunie.dispatch) then
    wHold("dwbRunie.dispatch: rebound hold (waiting for our rebounding to drop)")
    return
  end

  -- Initialize limb counter if needed
  if not lb[target] then lb[target] = { hits = {} } end
  if not lb[target].hits then lb[target].hits = {} end
  for _, limb in ipairs({"left leg", "right leg", "left arm", "right arm", "head", "torso"}) do
    lb[target].hits[limb] = lb[target].hits[limb] or 0
  end

  -- Initialize fractures if needed
  if not ataxiaTemp.fractures then
    ataxiaTemp.fractures = { skullfractures = 0, wristfractures = 0, torntendons = 0, crackedribs = 0 }
  end

  -- Lock/aff tracking
  getLockingAffliction()
  checkTargetLocks()

  local atk = nil

  -- Emergency: instant shield
  if myinstantcath == true then
    atk = combatQueue() .. "touch shield"
    wPick("touch shield", "emergency: myinstantcath is set, the instant shield goes instead of an attack")
    dwbRunie.sendAttack(atk)
    return
  end
  wSkip("touch shield", "emergency needs myinstantcath (it is not set)")

  -- Anti-serpent: hold behind the shield on impatience until cured. An attack drops our own
  -- shield ("Your action causes the nearly invisible magical shield around you to fade away.",
  -- kb/raw/logs/2026-11-01_elmer_alchemist-vs-serpent_loss_Z5cyffxx.txt:78), so while impatience
  -- lasts the round sends no attack. With our shield already up (GMCP Char.Defences, deffing/001)
  -- the round has nothing to add: only the prioaff goes, not a second `touch shield`.
  -- Attacking through impatience instead is an open strategy question for the user.
  if ataxia.afflictions.impatience and ataxia_facingClass() == "Serpent" then
    send("curing prioaff impatience", false)
    if ataxia.defences and ataxia.defences.shield then
      wHold("dwbRunie.dispatch: anti-serpent, impatience is on and our shield is already up: only the prioaff impatience went, no attack")
      return
    end
    if ataxia_shieldWaitsForLockBreak() then
      wHold("dwbRunie.dispatch: anti-serpent, impatience is on, the shield waits for the lock-break")
      return
    end
    atk = combatQueue() .. "touch shield"
    wPick("touch shield", "anti-serpent: impatience is on and the target is a Serpent, an attack would drop our shield, so the shield goes up and no attack")
    dwbRunie.sendAttack(atk)
    return
  end
  wSkip("anti-serpent hold", "needs impatience on us and a Serpent target")

  -- Bisect: low health finish
  if not dwbRunie.hasAff("shield") and dwbRunie.useBisect() then
    atk = combatQueue() .. "sizeup " .. target .. ";wield bastard;bisect " .. target .. ";assess " .. target
    wPick("bisect", "low health finish: the target has no shield and the last assess is %s%% (30 or under)", tostring(ataxiaTemp.lastAssess))
    dwbRunie.sendAttack(atk)
    return
  end
  wSkip("bisect", "needs no shield (%s) and the last assess at 30%% or under (it is %s)", tostring(dwbRunie.hasAff("shield")), tostring(ataxiaTemp.lastAssess))

  -- Pulp: shared across all modes (mangled head or 5+ skull fractures + prone)
  if not dwbRunie.hasAff("shield") and dwbRunie.canPulp() then
    atk = combatQueue() .. dwbRunie.wieldAndEmpower("morningstar") .. ";dismount;pulp " .. target .. ";sizeup " .. target .. ";assess " .. target
    wPick("pulp", "the head is mangled or the skull has 5 or more fractures, the target is prone and has no shield")
    dwbRunie.sendAttack(atk)
    return
  end
  wSkip("pulp", "needs canPulp (mangled head or 5+ skull fractures, and prone) with no shield")

  -- Raze: strip rebounding/shield (V1 fallback: GMCP balance fires before text triggers)
  if dwbRunie.hasAff("rebounding") or (tAffs and tAffs.rebounding) or dwbRunie.hasAff("shield") or (tAffs and tAffs.shield) then
    atk = combatQueue() .. dwbRunie.wieldAndEmpower("morningstar") .. ";falcon track " .. target .. ";falcon slay " .. target .. ";fracture " .. target .. ";sizeup " .. target .. ";assess " .. target
    wPick("raze (falcon slay + fracture)", "the target has rebounding or a shield up (shield %s, rebounding %s)", tostring(dwbRunie.hasAff("shield")), tostring(dwbRunie.hasAff("rebounding")))
    dwbRunie.sendAttack(atk)
    return
  end
  wSkip("raze", "no rebounding or shield up")

  -- Diagnostic echo: show phase, momentum, limb percentages
  local mode = dwbRunie.state.mode or "torso"
  local phase = "PREP"
  if mode == "torso" then
    if dwbRunie.isBroken("torso") then phase = "EXECUTE"
    elseif dwbRunie.allPrepped({"left leg", "right leg", "torso"}) then phase = "BREAK"
    end
  elseif mode == "pulp" then
    if dwbRunie.isBroken("head") then phase = "EXECUTE"
    elseif dwbRunie.allPrepped({"left leg", "right leg", "head", "torso"}) then phase = "BREAK"
    end
  end
  -- Debounce diagnostic echo (at most once per 0.3s to avoid spam when mashing)
  local now = getEpoch()
  if not dwbRunie.state.lastEchoTime or (now - dwbRunie.state.lastEchoTime) > 0.3 then
    dwbRunie.state.lastEchoTime = now
    dwbRunie.diagnosticEcho(phase)
  end

  -- Mode routing
  if mode == "torso" then
    atk = dwbRunie.buildTorsoAttack()
  elseif mode == "pulp" then
    atk = dwbRunie.buildPulpAttack()
  elseif mode == "group" then
    atk = dwbRunie.buildGroupAttack()
  else
    atk = dwbRunie.buildTorsoAttack()
  end

  if wTop() then
    local D = dwbRunie
    wPick(mode .. " " .. phase, "mode %s, phase %s (PREP until the limbs are prepped, BREAK, then EXECUTE once the %s is broken) | momentum %s | head %.0f%% torso %.0f%% left leg %.0f%% right leg %.0f%% | prone %s, parried %s | attack %s",
      mode, phase, mode == "pulp" and "head" or "torso", D.getMomentum(), D.getLimbDamage("head"), D.getLimbDamage("torso"),
      D.getLimbDamage("left leg"), D.getLimbDamage("right leg"), tostring(D.isProne()), tostring(D.getParriedLimb()), tostring(atk))
    if not atk then wHold("dwbRunie.dispatch: the %s builder built no attack, everything is broken", mode) end
  end
  if atk then
    dwbRunie.sendAttack(atk)
  end
end
