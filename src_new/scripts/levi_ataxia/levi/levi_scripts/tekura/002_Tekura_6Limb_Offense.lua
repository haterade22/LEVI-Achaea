--[[mudlet
type: script
name: Tekura 6-Limb Offense
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- MONK
- Tekura
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- Tekura 6-Limb Backbreaker Dispatch System
-- Kill Route: Prep ALL 6 limbs -> Break Arms+Torso (HRS) -> WRT Torso + Break Legs (BRS) -> BBT
--
-- Phases:
--   1. PREP:        All 6 limbs to 86%+ (one punch from break)
--   2. BREAK_UPPER: combo tar mnk <arm> spp <arm> hkp;hrs
--   3. BREAK_LOWER: combo tar wrt torso hfp left hfp right;brs
--      (one arm cured before that round: wrt <the broken arm> arm, tekura6.oneBrokenArm)
--   4. KILL:        bbt tar (Bear stance)
--
-- Parry Avoidance:
--   - During PREP: skip parried limb, target others
--   - Last limb parried: kai surge (dismount) -> sweep (prones) -> punch last limb
--     The dismount goes out only with the kai to pay for it (tekura6.kaiDismount); without
--     it a sweep cannot prone a rider, so that round preps instead -- unless the mount flag
--     is not known to be this target's (tekura6.mountConfirmed), when it sweeps anyway. A
--     flag trigger 265 recorded for another target is no mount at all (tekura6.isMounted).
--   - A rider we cannot pay to dismount: jbp arms, then the punch on the parried limb
--     (buildJabThroughParry).

--------------------------------------------------------------------------------
-- NAMESPACE & STATE
--------------------------------------------------------------------------------

tekura6 = tekura6 or {}
tekura6.dispatch = tekura6.dispatch or {}

tekura6.state = {
  lastAttackTime = 0,
  kickDamage = 25,       -- default, updated dynamically from combat
  punchDamage = 14,      -- default, updated dynamically from combat
  attackInFlight = false,     -- Anti-desync: true while off-balance (DWC pattern)
  lastTarget = nil,           -- Target-change detection (DWB pattern)
  lastEchoTime = nil,         -- Debounced echo timestamp (DWB pattern)
  lastKickLimb = nil,         -- Direct parry tracking: stores kick target for parry trigger
  kaiShortfall = nil,         -- kaiMode (+"?" if sweeping anyway) last echoed short (kaiDismount)
  learned = nil,              -- { who, kick = {limb = %}, punch = {limb = %} }: our hits on each limb of this target
  mount = nil,                -- { who, carried }: an ownerless mount flag's view (tekura6.mountConfirmed)
  groupKai = {},              -- [ability] = { who, at }: when our last KAI ENFEEBLE / CRIPPLE of the group round was answered
  groupKaiSent = nil,         -- { ability, who, at, kai }: our kai ability sent and not yet answered (runGroup)
}

tekura6.config = {
  breakThreshold = 100,
  debugEcho = true,
  -- "surge" (31 kai, 3.2s eq) or "cripple" (41 kai, 4s eq, L1 breaks all). Costs from
  -- ataxia_KAI_COST (monk/004); the wiki's 45 for the surge is old (kb/CONFLICTS.md, was #9).
  kaiMode = "surge",
  -- The group round (`sr`, `srd`; runGroup below). POLICY, not game numbers: a KAI ENFEEBLE or KAI CRIPPLE
  -- of ours goes to the same target at most once in groupKaiGap seconds (both leave an aura that blocks the
  -- next of their kind for a time nobody has measured, classlead #170).
  groupEnfeeble = true,
  groupCripple = true,
  groupKaiGap = 8,
  -- How long a sent kai ability of the group round waits for its answer (the enfeeble line, or our kai falling)
  -- before it counts as eaten or refused. POLICY: the queue waits for balance and equilibrium (a combo about 3 s)
  -- and the ability then takes 3-4 s of equilibrium.
  groupKaiAnswer = 5,
}

tekura6.PHASES = {
  PREP = 1,
  BREAK_UPPER = 2,
  BREAK_LOWER = 3,
  KILL = 4,
}

tekura6.PHASE_NAMES = {
  [1] = "PREP (6-Limb)",
  [2] = "BREAK UPPER",
  [3] = "BREAK LOWER",
  [4] = "*** KILL ***",
}

-- The filler punch. ARMS must be named: JBP takes HEAD or ARMS, and only the arm jab stops the
-- target's parry "for a very short time" (the game's record, kb/raw/abadmin/tekura_jab_842.txt).
tekura6.JAB = "jbp arms"

-- Maps each limb to its kick and punch abbreviation
tekura6.LIMB_ATTACKS = {
  head           = { kick = "wwk",       punch = "ucp" },
  torso          = { kick = "sdk",       punch = "hkp" },
  ["left arm"]   = { kick = "mnk left",  punch = "spp left" },
  ["right arm"]  = { kick = "mnk right", punch = "spp right" },
  ["left leg"]   = { kick = "snk left",  punch = "hfp left" },
  ["right leg"]  = { kick = "snk right", punch = "hfp right" },
}

-- All 6 limb names for iteration
tekura6.ALL_LIMBS = {
  "head", "torso", "left arm", "right arm", "left leg", "right leg"
}

--------------------------------------------------------------------------------
-- AFFLICTION TRACKING HELPERS (V3 compatible)
--------------------------------------------------------------------------------

-- Helper to check if target has an affliction (V3/V2/V1 routing)
function tekura6.hasAff(aff)
  if affConfigV3 and affConfigV3.enabled then
    if haveAffV3 then
      return haveAffV3(aff)
    end
  end
  -- V1 fallback
  if tAffs and tAffs[aff] then
    return true
  end
  return false
end

function tekura6.getAffProb(aff)
  if affConfigV3 and affConfigV3.enabled and getAffProbabilityV3 then
    return getAffProbabilityV3(aff)
  end
  return tekura6.hasAff(aff) and 1.0 or 0
end

function tekura6.getTrackingSystem()
  if affConfigV3 and affConfigV3.enabled then return "V3" end
  return "V1"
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
local wNote = nil   -- why buildPrepAttack built what it built (a constant, set at each return)

--------------------------------------------------------------------------------
-- SEND ATTACK (centralized: freestand + attackInFlight)
--------------------------------------------------------------------------------

function tekura6.sendAttack(cmd)
  if not cmd or cmd == "" then return end

  if ataxia_needLockBreak and ataxia_needLockBreak() then
    wHold("tekura6.sendAttack: a lock must be broken first, ataxia_lockBreak ran instead of the attack")
    if ataxia_lockBreak then ataxia_lockBreak() end
    return
  end

  if ataxia and ataxia.playersHere and not table.contains(ataxia.playersHere, target) then
    wHold("tekura6.sendAttack: %s is not in ataxia.playersHere, nothing sent", target)
    return
  end

  tekura6.state.attackInFlight = true
  send("queue addclear free " .. cmd)
  -- This send replaced the queue entry, so a kai ability of the group round that waited there is gone: it is no
  -- longer "sent and unanswered" (runGroup keeps its own resend; second review, 2026-12-08).
  tekura6.state.groupKaiSent = nil
  return true
end

--------------------------------------------------------------------------------
-- ECHO DEBOUNCE (0.3s guard prevents spam on rapid mashing)
--------------------------------------------------------------------------------

function tekura6.shouldEcho()
  local now = getEpoch()
  if not tekura6.state.lastEchoTime or (now - tekura6.state.lastEchoTime) > 0.3 then
    tekura6.state.lastEchoTime = now
    return true
  end
  return false
end

--------------------------------------------------------------------------------
-- WOULD-BREAK GUARD (DWC pattern: prevents accidental breaks during PREP)
--------------------------------------------------------------------------------

function tekura6.wouldBreakLimb(limb, attackDamage)
  local damage = tekura6.getLimbDamage(limb)
  if damage <= 0 then return false end
  attackDamage = attackDamage or tekura6.punchOn(limb)
  return (damage + attackDamage) >= tekura6.config.breakThreshold
end

--------------------------------------------------------------------------------
-- HELPER FUNCTIONS
--------------------------------------------------------------------------------

-- One kick or punch of ours on this limb, in %: what it last did to that limb of this target, or the
-- last one on any limb. They differ: our strike triggers hold the side kick (torso) at 1.2 times the
-- other kicks and the uppercut (head) at 1.05 times the other punches (kicks/004, punches/002), and the
-- developers normalised "some of them but not all" (classlead #85).
local function learnedOn(kind, limb)
  local l = tekura6.state.learned
  if l and limb and type(target) == "string" and l.who == target:lower() then return l[kind][limb] end
  return nil
end
function tekura6.kickOn(limb) return learnedOn("kick", limb) or tekura6.state.kickDamage end
function tekura6.punchOn(limb) return learnedOn("punch", limb) or tekura6.state.punchDamage end

-- Dynamic prep threshold based on actual punch damage (of this limb, when one is named)
function tekura6.getPrepThreshold(limb)
  return tekura6.config.breakThreshold - tekura6.punchOn(limb)
end

-- Is one hit of `amount` % a kick or a punch? The damage line (limb/004) does not name the attack,
-- so the hit goes to the learned value it is nearer: above the midpoint of the learned kick and
-- punch, a kick. The old fixed split (16%) took a punch through spiked knuckles for a kick: that
-- artefact (hand_to_hand, level 3) adds 35% to Tekura punch damage (docs/artefacts-reference.md:16),
-- and 14 x 1.35 = 18.9. Whether our measured 14% already includes the knuckles is not known, so the
-- split follows what we measure, for any player's gear (v4.7.494).
function tekura6.classifyHit(amount)
  local kick = tonumber(tekura6.state.kickDamage) or 25
  local punch = tonumber(tekura6.state.punchDamage) or 14
  return (amount > (kick + punch) / 2) and "kick" or "punch"
end

-- Event handler: capture actual kick/punch damage from combat
function tekura6.onLimbHitUpdated(event, name, limb, amount)
  if not target or type(target) ~= "string" or name:lower() ~= target:lower() then return end
  if not amount or type(amount) ~= "number" or amount <= 0 then return end
  local kind = tekura6.classifyHit(amount)
  tekura6.state[kind .. "Damage"] = amount
  if tekura6.LIMB_ATTACKS[limb] then
    local l = tekura6.state.learned
    if not l or l.who ~= target:lower() then -- a % is of this target's limb: nothing carries over
      l = { who = target:lower(), kick = {}, punch = {} }
      tekura6.state.learned = l
    end
    l[kind][limb] = amount
  end
end

if tekura6._eventHandler then killAnonymousEventHandler(tekura6._eventHandler) end
tekura6._eventHandler = registerAnonymousEventHandler("limb hits updated", "tekura6.onLimbHitUpdated")

-- Get limb damage from lb[target].hits
function tekura6.getLimbDamage(limb)
  if not target or target == "" then return 0 end
  lb = lb or {}
  if not lb[target] then return 0 end
  if not lb[target].hits then return 0 end
  return lb[target].hits[limb] or 0
end

-- Check if a specific limb is prepped (one punch from break, dynamic threshold)
function tekura6.isLimbPrepped(limb)
  return tekura6.getLimbDamage(limb) >= tekura6.getPrepThreshold(limb)
end

-- Check if a specific limb is broken (100%+)
function tekura6.isLimbBroken(limb)
  return tekura6.getLimbDamage(limb) >= tekura6.config.breakThreshold
end

-- Check if ALL 6 limbs are prepped (86%+)
function tekura6.checkAllSixPrepped()
  for _, limb in ipairs(tekura6.ALL_LIMBS) do
    if not tekura6.isLimbPrepped(limb) then
      return false
    end
  end
  return true
end

-- Get list of unprepped limbs (below 86%)
function tekura6.getUnpreppedLimbs()
  local unprepped = {}
  for _, limb in ipairs(tekura6.ALL_LIMBS) do
    if not tekura6.isLimbPrepped(limb) then
      table.insert(unprepped, limb)
    end
  end
  return unprepped
end

-- Get parried limb from existing tracking
function tekura6.getParried()
  ataxiaTemp = ataxiaTemp or {}
  return ataxiaTemp.parriedLimb or "none"
end

-- Check if target can parry (cannot parry while prone or paralyzed)
function tekura6.canTargetParry()
  if tekura6.hasAff("prone") or tekura6.hasAff("paralysis") then
    return false
  end
  return true
end

-- Get effective parried limb (accounts for prone/paralysis)
function tekura6.getEffectiveParry()
  if not tekura6.canTargetParry() then
    return "none"
  end
  return tekura6.getParried()
end

-- Check if target has shield (V1 fallback for GMCP timing gap)
function tekura6.checkShield()
  return tekura6.hasAff("shield") or (tAffs and tAffs.shield) or false
end

-- Check if target has rebounding (V1 fallback for GMCP timing gap)
function tekura6.checkRebounding()
  return tekura6.hasAff("rebounding") or (tAffs and tAffs.rebounding) or false
end

-- A target as the ownerless check keys it (tekura6.mountConfirmed): lowercase, or a denizen's
-- number as text.
local function mountKey(who)
  if who == nil then return nil end
  return type(who) == "string" and who:lower() or tostring(who)
end

-- Whose mount the flag is: trigger 265 records the target it printed against
-- (ataxiaTemp.mountedWho, since v4.7.420), and 016's updateTarget completes a part of a name
-- along with the target's. nil when no 265 line has recorded one, e.g. a flag set before that:
-- tmounted is a bare global, so it outlives a package reinstall.
local function mountOwner()
  return ataxiaTemp and ataxiaTemp.mountedWho
end

-- Is the flag's owner this target? Names compared lowercased, one person when either starts the
-- other. That is this function's own rule: 016's isTargeted takes only a longer name on a line, and
-- only while the target is still part of a name. `t aga` targets "Aga" until a line naming Agathon
-- completes it (updateTarget, with no switchTarget), so 265 can record either spelling of one
-- rider, and an exact match read a rider 265 had just seen as unmounted. A denizen's number matches
-- only itself.
local function ownsMount(owner, who)
  if type(owner) ~= "string" or type(who) ~= "string" then
    return owner ~= nil and who ~= nil and tostring(owner) == tostring(who)
  end
  local x, y = owner:lower(), who:lower()
  if x == "" or y == "" then return false end
  return x:sub(1, #y) == y or y:sub(1, #x) == x
end

-- Check if target is mounted. tmounted is one global for whoever we fight (trigger 265 sets it,
-- 264 clears it) that no target change resets (016 switchTarget does not); a flag 265 recorded
-- for someone else is not this target's mount, and one with no owner recorded counts, as before.
function tekura6.isMounted()
  if tekura6.hasAff("mounted") then return true end
  if not tmounted then return false end
  local owner = mountOwner()
  return owner == nil or ownsMount(owner, target)
end

-- Is the mount flag about THIS target? When trigger 265 recorded whose it is (mountOwner), it is
-- this target's exactly when that owner is this target (ownsMount). An ownerless one is trusted
-- for this target once TK6 has seen it false while this target was ours: a later true is then a
-- 265 line about them, while a true carried over from an earlier target says nothing about this
-- one. run() looks on every round, so the first look is the target's first round. A "mounted"
-- target affliction needs none of this: 016 resets those per target.
function tekura6.mountConfirmed()
  local who = mountKey(target)
  local m = tekura6.state.mount
  if not m or m.who ~= who then
    m = { who = who, carried = tmounted and true or false }
    tekura6.state.mount = m
  end
  if not tmounted then m.carried = false end
  if tekura6.hasAff("mounted") then return true end
  if not tmounted then return false end
  local owner = mountOwner()
  if owner ~= nil then return ownsMount(owner, target) end
  return not m.carried
end

-- True while our KAI SURGE window is open on THIS target (trigger monk/002 records whom the surge
-- landed on): it put them on the ground, and they cannot remount (Kaido.wiki:322). The window
-- itself is not per target, and a surge on someone else proves nothing about this one.
function tekura6.surgeHoldsTarget()
  local t = ataxiaTemp
  if not (t and t.kaiSurgeWindow) then return false end
  return type(t.kaiSurgeWho) == "string" and type(target) == "string"
    and t.kaiSurgeWho:lower() == target:lower()
end

-- The dismount that opens a parry bypass on a mounted target, "kai <kaiMode> <target>;", or nil
-- when we cannot pay for it. monk/004 owns kai: surge 31, cripple 41 (the game's own records), and
-- an unknown kai is not enough -- a dismount the game refuses leaves the round's sweep aimed at a
-- rider. The shortfall is echoed once, not on every press, until a dismount is affordable again.
-- `confirmed` (tekura6.mountConfirmed) is what the caller does without it: no sweep, or a sweep.
function tekura6.kaiDismount(confirmed)
  local mode = tekura6.config.kaiMode
  local ok, have, need = ataxia_kaiAfford(mode, nil, target)
  if ok then
    tekura6.state.kaiShortfall = nil
    return "kai " .. mode .. " " .. target .. ";"
  end
  local key = mode .. (confirmed and "" or "?")
  if tekura6.state.kaiShortfall ~= key then
    tekura6.state.kaiShortfall = key
    tekura6.echo(tostring(mode):upper() .. " needs " .. tostring(need) .. " kai, have "
      .. (have and tostring(have) or "unknown") .. (confirmed and " -- no sweep, prepping instead"
        or " -- sweeping without it (not seen mounted since targeting " .. tostring(target) .. ")"))
  end
  return nil
end

-- Echo helper with tag
function tekura6.echo(text)
  cecho("\n<yellow>[TK6]<reset> " .. text)
end

--------------------------------------------------------------------------------
-- PHASE DETECTION
--------------------------------------------------------------------------------

-- Check if we're in Bear stance (set after BREAK_LOWER via ;brs)
function tekura6.isInBearStance()
  return ataxia and ataxia.vitals and ataxia.vitals.stance == "Bear"
end

-- "left" or "right" when exactly one arm is broken, else nil.
function tekura6.oneBrokenArm()
  local l, r = tekura6.isLimbBroken("left arm"), tekura6.isLimbBroken("right arm")
  if l == r then return nil end
  return l and "left" or "right"
end

-- One arm was cured before the wrench. WRT TORSO prones only with BOTH arms broken, but WRT on one
-- broken arm throws the target down too (kb/raw/abadmin/tekura_wrench_861.txt), so the legs can still
-- go. A wrench beside two punches needs the Horse stance (tekura_horse_840.txt).
function tekura6.canWrenchArm()
  return tekura6.oneBrokenArm() ~= nil
    and tekura6.isLimbPrepped("left leg") and tekura6.isLimbPrepped("right leg")
    and ataxia and ataxia.vitals and ataxia.vitals.stance == "Horse" or false
end

function tekura6.dispatch.getPhase()
  local armsBroken = tekura6.isLimbBroken("left arm") and tekura6.isLimbBroken("right arm")
  local torsoBroken = tekura6.isLimbBroken("torso")
  local bothLegsBroken = tekura6.isLimbBroken("left leg") and tekura6.isLimbBroken("right leg")

  -- KILL: In Bear stance AND target is prone → BBT
  -- Bear stance means we already completed break phases
  if tekura6.isInBearStance() and tekura6.hasAff("prone") then
    return tekura6.PHASES.KILL
  end

  -- BREAK_LOWER: Both arms + torso broken (from BREAK_UPPER), legs NOT yet both broken
  if armsBroken and torsoBroken and not bothLegsBroken then
    return tekura6.PHASES.BREAK_LOWER
  end
  if torsoBroken and not bothLegsBroken and tekura6.canWrenchArm() then
    return tekura6.PHASES.BREAK_LOWER
  end

  -- BREAK_UPPER: All 6 prepped (86%+), need to break arms + torso
  if tekura6.checkAllSixPrepped() then
    return tekura6.PHASES.BREAK_UPPER
  end

  -- PREP: Default
  return tekura6.PHASES.PREP
end

function tekura6.dispatch.getPhaseName(phase)
  return tekura6.PHASE_NAMES[phase] or "UNKNOWN"
end

--------------------------------------------------------------------------------
-- COMBO BUILDERS
--------------------------------------------------------------------------------

-- PREP: Dynamic combo builder with parry avoidance and overflow prevention
-- RULE: Never break a limb before all 6 are prepped.
-- Priority: non-parried unprepped > parried unprepped > non-parried prepped (safe overflow) > parried prepped
-- SPREAD: Kick and punches target different limbs when possible (opponent can only parry 1 of 3)
function tekura6.dispatch.buildPrepAttack()
  -- Use raw parry (not effective parry) during PREP — always avoid the parried limb
  -- regardless of prone/paralysis tracking. Zero cost: we just prep a different limb instead.
  local parried = tekura6.getParried()
  local unprepped = tekura6.getUnpreppedLimbs()
  local kickOn, punchOn = tekura6.kickOn, tekura6.punchOn
  local breakAt = tekura6.config.breakThreshold

  -- KAI SURGE WINDOW: target can't remount for 15s -- sweep + double-punch the parried limb
  -- Parry bypassed because sweep prones them; use the window to prep the stuck limb.
  ataxiaTemp = ataxiaTemp or {}
  if ataxiaTemp.kaiSurgeWindow and parried ~= "none" then
    local bypass = tekura6.dispatch.buildParryBypassAttack(parried)
    if bypass then wNote = "kai surge window is open and a limb is parried: sweep and double-punch it"; return bypass end
  end

  -- EDGE CASE: Only 1 unprepped limb and it's parried
  -- No bypass (a rider we cannot pay to dismount): a jab at the arms opens the parry for one punch.
  if #unprepped == 1 and unprepped[1] == parried then
    local bypass = tekura6.dispatch.buildParryBypassAttack(unprepped[1])
    if bypass then wNote = "one unprepped limb is left and it is the parried one: sweep and punch it"; return bypass end
    wNote = "one unprepped limb is left, a rider parries it and no dismount is paid for: jab the arms, then punch it"
    return tekura6.dispatch.buildJabThroughParry(parried)
  end

  -- EDGE CASE: No unprepped limbs (shouldn't reach here, phase would be BREAK)
  if #unprepped == 0 then
    wNote = "no unprepped limb left: filler combo"
    return "combo " .. target .. " sdk hkp hkp"
  end

  -- Build TWO candidate lists + simulated damage for ALL non-broken limbs
  local unprepCandidates = {}   -- unprepped limbs (priority targets)
  local overflowCandidates = {} -- prepped-but-not-broken limbs (safe overflow)
  local simDmg = {}
  for _, limb in ipairs(tekura6.ALL_LIMBS) do
    if not tekura6.isLimbBroken(limb) then
      simDmg[limb] = tekura6.getLimbDamage(limb)
      if not tekura6.isLimbPrepped(limb) then
        table.insert(unprepCandidates, limb)
      else
        table.insert(overflowCandidates, limb)
      end
    end
  end

  -- Helper: find the best safe limb for an attack (damageOn(limb) = its damage to that limb)
  -- Searches preferred list first, then fallback list
  -- Within each list: non-parried first, then parried
  -- skipLimb: optional limb to deprioritize (for attack spread)
  local function findSafeLimb(preferred, fallback, damageOn, skipLimb)
    -- Sort both lists by simulated damage ascending (lowest first)
    -- Tiebreaker: prefer right limbs when damage is equal (right gets prepped last,
    -- so restoration heals left first and right stays broken longer)
    local function limbSort(a, b)
      local da, db = (simDmg[a] or 0), (simDmg[b] or 0)
      if da == db then
        return a:find("right") and not b:find("right")
      end
      return da < db
    end
    table.sort(preferred, limbSort)
    table.sort(fallback, limbSort)

    -- Pass 1: non-parried, non-skipped preferred (best targets)
    for _, limb in ipairs(preferred) do
      if limb ~= parried and limb ~= skipLimb and (simDmg[limb] or 0) + damageOn(limb) < breakAt then
        return limb
      end
    end
    -- Pass 2: non-parried, skipped preferred (spread failed, same limb is ok)
    if skipLimb then
      for _, limb in ipairs(preferred) do
        if limb ~= parried and limb == skipLimb and (simDmg[limb] or 0) + damageOn(limb) < breakAt then
          return limb
        end
      end
    end
    -- Pass 3: parried preferred (better to waste on parried than break)
    for _, limb in ipairs(preferred) do
      if limb == parried and (simDmg[limb] or 0) + damageOn(limb) < breakAt then
        return limb
      end
    end
    -- Pass 4: non-parried, non-skipped overflow (prepped, safe waste)
    for _, limb in ipairs(fallback) do
      if limb ~= parried and limb ~= skipLimb and (simDmg[limb] or 0) + damageOn(limb) < breakAt then
        return limb
      end
    end
    -- Pass 5: non-parried, skipped overflow
    if skipLimb then
      for _, limb in ipairs(fallback) do
        if limb ~= parried and limb == skipLimb and (simDmg[limb] or 0) + damageOn(limb) < breakAt then
          return limb
        end
      end
    end
    -- Pass 6: parried overflow
    for _, limb in ipairs(fallback) do
      if limb == parried and (simDmg[limb] or 0) + damageOn(limb) < breakAt then
        return limb
      end
    end
    return nil
  end

  -- KICK: Find safe kick target
  local kickStr
  local kickLimb = findSafeLimb(unprepCandidates, overflowCandidates, kickOn)
  if kickLimb then
    kickStr = tekura6.LIMB_ATTACKS[kickLimb].kick
    simDmg[kickLimb] = (simDmg[kickLimb] or 0) + kickOn(kickLimb)
    tekura6.state.lastKickLimb = kickLimb  -- Direct parry tracking (bypasses queue)
  else
    -- No safe kick target (all limbs would break) — use RHK as filler (no limb damage)
    kickStr = "rhk"
    tekura6.state.lastKickLimb = nil
  end

  -- PUNCHES: Find two safe punch targets, spread across different limbs than kick
  -- skipLimb = kickLimb forces punches to different limbs when alternatives exist
  local punchA, punchB  -- raw targets (nil = filler)

  local punchALimb = findSafeLimb(unprepCandidates, overflowCandidates, punchOn, kickLimb)
  if punchALimb then
    punchA = tekura6.LIMB_ATTACKS[punchALimb].punch
    simDmg[punchALimb] = (simDmg[punchALimb] or 0) + punchOn(punchALimb)
  end

  -- Second punch also tries to avoid kick limb AND first punch limb for max spread
  local skipForPunchB = kickLimb
  if punchALimb and punchALimb ~= kickLimb then
    -- First punch already spread from kick — try to spread from punch1 too
    skipForPunchB = punchALimb
  end
  local punchBLimb = findSafeLimb(unprepCandidates, overflowCandidates, punchOn, skipForPunchB)
  if punchBLimb then
    punchB = tekura6.LIMB_ATTACKS[punchBLimb].punch
  end

  -- Order: the jab filler always goes first (disables parry for the following real punch)
  local punch1Str, punch2Str
  if punchA and punchB then
    -- Both real punches — no reorder needed
    punch1Str, punch2Str = punchA, punchB
  elseif punchA and not punchB then
    -- One real, one filler — jbp first, real punch second (benefits from parry disable)
    punch1Str, punch2Str = tekura6.JAB, punchA
  elseif not punchA and punchB then
    punch1Str, punch2Str = tekura6.JAB, punchB
  else
    -- Both fillers
    punch1Str, punch2Str = tekura6.JAB, tekura6.JAB
  end

  wNote = "prep: the lowest-damage limbs that stay under the break threshold, kick and punches spread, the parried limb last"
  return "combo " .. target .. " " .. kickStr .. " " .. punch1Str .. " " .. punch2Str
end

-- JAB THROUGH THE PARRY: the one unprepped limb is parried by a rider we cannot dismount. The jab
-- leaves time for ONE punch (players, classleads #89 and #391; the developers there: "put in to solve
-- the singular case of a mounted opponent"), so one jab and one punch. Two punches would both meet the
-- parry. The kick comes before the jab, so it goes to another limb that it does not break. With none, it
-- tries the parried limb itself while kick and punch together do not break it (the parry can have
-- moved), else it is a roundhouse, which breaks nothing. Not seen in a log yet.
function tekura6.dispatch.buildJabThroughParry(limb)
  local breakAt = tekura6.config.breakThreshold
  local kickLimb
  for _, l in ipairs(tekura6.ALL_LIMBS) do
    if l ~= limb and not tekura6.isLimbBroken(l) and tekura6.getLimbDamage(l) + tekura6.kickOn(l) < breakAt
       and (not kickLimb or tekura6.getLimbDamage(l) < tekura6.getLimbDamage(kickLimb)) then
      kickLimb = l
    end
  end
  if not kickLimb and tekura6.getLimbDamage(limb) + tekura6.kickOn(limb) + tekura6.punchOn(limb) < breakAt then
    kickLimb = limb
  end
  tekura6.state.lastKickLimb = kickLimb
  return "combo " .. target .. " " .. (kickLimb and tekura6.LIMB_ATTACKS[kickLimb].kick or "rhk")
    .. " " .. tekura6.JAB .. " " .. tekura6.LIMB_ATTACKS[limb].punch
end

-- PARRY BYPASS: Kai surge (dismount) + sweep (prone) + punch last limb
-- Break guard: if 2 punches would break, use 1 real punch + overflow/filler
-- Returns nil when there is no bypass this round: the target rides (tekura6.mountConfirmed), a
-- sweep cannot prone a rider, and we cannot pay for the dismount (tekura6.kaiDismount). The
-- callers prep instead.
function tekura6.dispatch.buildParryBypassAttack(parriedLimb)
  -- A parried jab or sweep is recorded as "arms" or "legs" (tekura.parry.parseCombo): no single limb.
  if not tekura6.LIMB_ATTACKS[parriedLimb] then return nil end
  local cmd = ""
  local punchDmg = tekura6.punchOn(parriedLimb)
  local breakAt = tekura6.config.breakThreshold
  local currentDmg = tekura6.getLimbDamage(parriedLimb)

  -- Kai dismount if mounted (required for sweep) -- but not while our surge holds this target down
  -- (tekura6.surgeHoldsTarget), though tmounted still says mounted: only trigger 264 ever clears
  -- it. Another dismount there would re-spend kai on a target already down or, since the window
  -- opens just after a surge spent its kai, drop the window's sweep for want of it.
  -- A flag 265 recorded for someone else is no mount here (isMounted). An unpaid dismount costs
  -- the sweep only when the mount is THIS target's (mountConfirmed): an ownerless flag carried
  -- over from an earlier target sweeps anyway, as every bypass did before the gate.
  if tekura6.isMounted() and not tekura6.surgeHoldsTarget() then
    local confirmed = tekura6.mountConfirmed()
    local dismount = tekura6.kaiDismount(confirmed)
    if dismount then
      cmd = dismount
    elseif confirmed then
      return nil
    end
  else
    tekura6.state.kaiShortfall = nil -- no dismount needed: a later shortfall is a new one
  end

  tekura6.state.lastKickLimb = nil  -- Sweep doesn't target a specific limb

  local punch = tekura6.LIMB_ATTACKS[parriedLimb].punch

  -- Check if TWO punches would break the limb
  if (currentDmg + 2 * punchDmg) >= breakAt then
    -- Only 1 punch on the parried limb; find overflow for 2nd punch
    local overflow = nil
    for _, limb in ipairs(tekura6.ALL_LIMBS) do
      if limb ~= parriedLimb and not tekura6.isLimbBroken(limb)
         and (tekura6.getLimbDamage(limb) + tekura6.punchOn(limb)) < breakAt then
        overflow = limb
        break
      end
    end

    if overflow then
      -- Sweep prones (no parry), so real punch first, overflow second
      cmd = cmd .. "combo " .. target .. " swk " .. punch .. " " .. tekura6.LIMB_ATTACKS[overflow].punch
    else
      -- No safe overflow — use filler for 2nd punch
      cmd = cmd .. "combo " .. target .. " swk " .. punch .. " " .. tekura6.JAB
    end
  else
    -- Safe to double-punch (won't break)
    cmd = cmd .. "combo " .. target .. " swk " .. punch .. " " .. punch
  end

  return cmd
end

-- BREAK_UPPER: Break torso + both arms in Scorpion stance, then switch to Horse
-- SDK (torso kick) + SPP left + SPP right: all 3 upper limbs break in one combo.
-- Stay in Scorpion stance for the combo — hrs fires after to transition.
function tekura6.dispatch.buildBreakUpperAttack()
  tekura6.state.lastKickLimb = "torso"
  return "combo " .. target .. " sdk spp left spp right;hrs"
end

-- BREAK_LOWER: Wrench torso (prones) + break both legs, switch to Bear stance
function tekura6.dispatch.buildBreakLowerAttack()
  -- WRT torso (Horse stance, prones a target with both arms broken) + HFP left + HFP right (break both legs)
  -- One broken arm: wrench that arm. No bruised ribs then, so the kill needs four backbreakers, not three.
  local arm = tekura6.oneBrokenArm()
  local limb = arm and (arm .. " arm") or "torso"
  tekura6.state.lastKickLimb = limb
  return "combo " .. target .. " wrt " .. limb .. " hfp left hfp right;brs"
end

-- KILL: Backbreaker in Bear stance
function tekura6.dispatch.buildKillAttack()
  tekura6.state.lastKickLimb = nil  -- No combo kick
  return "bbt " .. target
end

-- Safe raze punches: during PREP, pick punch targets that won't break any limb
function tekura6.dispatch.safeRazePunches()
  if tekura6.dispatch.getPhase() ~= tekura6.PHASES.PREP then
    return "hkp", "hkp"
  end
  local breakAt = tekura6.config.breakThreshold
  local simDmg = {}
  for _, limb in ipairs(tekura6.ALL_LIMBS) do
    simDmg[limb] = tekura6.getLimbDamage(limb)
  end
  local function safePunch()
    for _, limb in ipairs(tekura6.ALL_LIMBS) do
      if not tekura6.isLimbBroken(limb) and (simDmg[limb] + tekura6.punchOn(limb)) < breakAt then
        simDmg[limb] = simDmg[limb] + tekura6.punchOn(limb)
        return tekura6.LIMB_ATTACKS[limb].punch
      end
    end
    return tekura6.JAB
  end
  return safePunch(), safePunch()
end

--------------------------------------------------------------------------------
-- MAIN DISPATCH FUNCTION
--------------------------------------------------------------------------------

-- What every round looks at first (run and runGroup): a new target resets the parry tracking, and the
-- mount flag is looked at every round, so the first look at a new target is its first round, before
-- any line about them: tekura6.mountConfirmed trusts a later true for this target only.
function tekura6.newRoundLook()
  -- Target-change detection: auto-reset on new target (DWB pattern)
  if tekura6.state.lastTarget ~= target then
    if tekura and tekura.parry and tekura.parry.clear then
      tekura.parry.clear()
    end
    tekura6.state.attackInFlight = false
    tekura6.state.lastTarget = target
  end
  tekura6.mountConfirmed()
end

function tekura6.dispatch.run()
  -- The group round (runGroup) hands its combo rounds to this one: its pick is this round's.
  wOpen({ "tekura6.dispatch.run", "tekura6.dispatch.runGroup" })
  wNote = nil
  -- Initialize globals
  ataxia = ataxia or {}
  ataxia.vitals = ataxia.vitals or {}
  ataxiaTemp = ataxiaTemp or {}
  tAffs = tAffs or {}

  -- Safety check (the placeholder is in capitals: cecho reads any <word> as a colour tag, and a
  -- name missing from our palette, misc_scripts/007, makes the echo throw)
  if not target or target == "" then
    wHold("tekura6.dispatch.run: no target set")
    cecho("\n<red>[TK6] No target set! Use: tar NAME")
    return
  end

  -- Aeon check: don't dispatch under aeon (DWB pattern)
  if ataxia.afflictions and ataxia.afflictions.aeon then
    wHold("tekura6.dispatch.run: in aeon")
    cecho("\n<yellow>[TK6] <red>AEON - skipping dispatch")
    return
  end

  tekura6.newRoundLook()

  -- Get current phase
  local phase = tekura6.dispatch.getPhase()
  local phaseName = tekura6.dispatch.getPhaseName(phase)

  -- Get parry status (raw parry — always show what opponent is parrying)
  local parried = tekura6.getParried()

  -- Debounced echo (0.3s guard prevents spam on rapid mashing)
  if tekura6.config.debugEcho and tekura6.shouldEcho() then
    local h  = tekura6.getLimbDamage("head")
    local t  = tekura6.getLimbDamage("torso")
    local la = tekura6.getLimbDamage("left arm")
    local ra = tekura6.getLimbDamage("right arm")
    local ll = tekura6.getLimbDamage("left leg")
    local rl = tekura6.getLimbDamage("right leg")

    cecho("\n<yellow>[TK6 " .. phaseName .. "]<reset> ")
    cecho("H:<cyan>" .. string.format("%.0f", h) .. "%<reset> ")
    cecho("T:<cyan>" .. string.format("%.0f", t) .. "%<reset> ")
    cecho("LA:<cyan>" .. string.format("%.0f", la) .. "%<reset> ")
    cecho("RA:<cyan>" .. string.format("%.0f", ra) .. "%<reset> ")
    cecho("LL:<cyan>" .. string.format("%.0f", ll) .. "%<reset> ")
    cecho("RL:<cyan>" .. string.format("%.0f", rl) .. "%<reset> ")
    cecho("Prone:<" .. (tekura6.hasAff("prone") and "green>YES" or "red>NO") .. "<reset>")
    cecho(" K:<yellow>" .. string.format("%.1f", tekura6.state.kickDamage) .. "<reset>")
    cecho(" P:<yellow>" .. string.format("%.1f", tekura6.state.punchDamage) .. "<reset>")
    if parried ~= "none" then
      cecho(" <red>PARRY:" .. parried .. "<reset>")
    end
  end

  -- Build command with combatQueue prefix
  local cmd = ""
  if combatQueue then
    cmd = combatQueue()
  end

  -- SHIELD CHECK: raze with RHK (break-guarded punches during PREP; monk bypasses rebounding)
  if tekura6.checkShield() then
    local p1, p2 = tekura6.dispatch.safeRazePunches()
    if wTop() then
      wPick("raze shield", "the target has a shield or rebounding up (checkShield): rhk %s %s razes it, phase %s is on hold", p1, p2, phaseName)
    end
    cmd = cmd .. "unwield all;dismount;combo " .. target .. " rhk " .. p1 .. " " .. p2
    tekura6.state.lastKickLimb = nil  -- RHK raze, no limb target
    tekura6.sendAttack(cmd)
    if tekura6.shouldEcho() then
      cecho("\n<yellow>[TK6] RAZING SHIELD")
    end
    return
  end

  if wTop() then
    wSkip("raze shield", "no shield or rebounding up (checkShield is false)")
  end

  -- Build attack based on phase
  local attack
  if phase == tekura6.PHASES.PREP then
    attack = tekura6.dispatch.buildPrepAttack()
  elseif phase == tekura6.PHASES.BREAK_UPPER then
    attack = tekura6.dispatch.buildBreakUpperAttack()
  elseif phase == tekura6.PHASES.BREAK_LOWER then
    attack = tekura6.dispatch.buildBreakLowerAttack()
  elseif phase == tekura6.PHASES.KILL then
    attack = tekura6.dispatch.buildKillAttack()
  else
    attack = tekura6.dispatch.buildPrepAttack()
  end

  if wTop() then
    local P = tekura6.PHASES
    local limbs = {}
    for _, l in ipairs(tekura6.ALL_LIMBS) do limbs[#limbs + 1] = l .. " " .. string.format("%.0f", tekura6.getLimbDamage(l)) .. "%" end
    if phase ~= P.KILL then
      wSkip("KILL", "needs Bear stance (%s) and the target prone (%s)", tostring(tekura6.isInBearStance()), tostring(tekura6.hasAff("prone")))
    end
    if phase ~= P.KILL and phase ~= P.BREAK_LOWER then
      wSkip("BREAK_LOWER", "needs the torso and both arms broken (or one arm, with both legs prepped, in the Horse stance) and not both legs broken")
    end
    if phase == P.PREP then
      wSkip("BREAK_UPPER", "needs all six limbs prepped, %d are not (prep threshold %s%%)", #tekura6.getUnpreppedLimbs(), tekura6.getPrepThreshold())
    end
    local why = {
      [P.PREP] = "all six limbs must be prepped before any break",
      [P.BREAK_UPPER] = "all six are prepped: break both arms and the torso, then the horse stance",
      [P.BREAK_LOWER] = tekura6.oneBrokenArm()
        and "the torso and one arm are broken and the legs are not: wrench that arm (a torso wrench prones only with both arms broken), break both legs, then the bear stance"
        or "arms and torso are broken and the legs are not: wrench the torso, break both legs, then the bear stance",
      [P.KILL] = "in the bear stance with the target prone: backbreaker until dead",
    }
    wPick(phaseName, "%s | limbs %s | parried %s, prone %s%s | attack %s", why[phase] or "unknown phase", table.concat(limbs, ", "),
      parried, tekura6.hasAff("prone"), wNote and (" | " .. wNote) or "", attack)
  end

  -- Parse combo for parry detection (reuse existing tekura.parry system)
  if tekura and tekura.parry and tekura.parry.parseCombo then
    tekura.parry.parseCombo(attack)
  end

  -- Construct full command
  if phase == tekura6.PHASES.KILL then
    cmd = cmd .. attack
  else
    cmd = cmd .. "unwield all;dismount;" .. attack
  end

  -- Queue command via centralized send
  tekura6.sendAttack(cmd)

  -- Update state
  tekura6.state.lastAttackTime = os.time()
end

--------------------------------------------------------------------------------
-- GROUP ROUND (`sr` and `srd` on a Tekura monk, 2026-12-08)
--
-- Until 2026-12-08 `sr` and `srd` refused a Tekura monk ("Tekura has no group route"). The maintainer asked
-- for a group offence on `sr` for every class, "using logic to damage them out or lock them". Our recorded
-- group deaths were burst damage, no lock kill is in our group logs (kb/mechanics/foundations.md, "Limits"),
-- and Tekura has no lock kit. So this round is damage and control, ONE spender per press: a combo spends
-- balance, a kai ability equilibrium, and the two cannot share a flush (kb/mechanics/balance-and-queueing.md,
-- the live test of 2026-11-02 with a Shikudo combo and MIND CRUSH; the user: KAI CHOKE does the same). The
-- first that applies:
--   1. a shield or rebounding up: the combo round, which razes it (rhk)
--   2. the target prone (by anyone) and 61 kai: KAI ENFEEBLE. It halves the current health and mana of a
--      prone target, a quarter standing (kb/classes/monk.md, Enfeeble; WIKI). Tekura's biggest hit.
--   3. 41 kai: KAI CRIPPLE, to keep the target down and slowed. Mystor's client showed all four limbs at
--      level 1 after one (.claude/classes/monk.md, kai cripple: the client's model, not game text), and a
--      broken leg refuses the stand (kb/afflictions/limb-damage.md). On a prone target short of 61 kai it keeps
--      them down for the enfeeble. Its cost: kai the next enfeeble would have used (groupCripple = false
--      keeps the kai for the enfeebles).
--   4. else the zz round: tekura6.dispatch.run(), kaiMode surge (its dismount in the parry bypass).
-- Each kai ability goes to the same target at most once in config.groupKaiGap seconds: an aura blocks a
-- second of its kind for a time nobody measured (classlead #170). That gap is a send throttle, not a belief
-- about the target: nothing here marks the target crippled or enfeebled. An unknown kai is not enough
-- (ataxia_kaiAfford): the combo goes.
-- The gap starts at the ANSWER, not at our send (deep review 2026-12-08): the enfeeble line (trigger
-- mnemosyne/080, tekura6.groupKaiAnswered), else our kai reading falling below its value at the send (the
-- only answer for CRIPPLE: its line is not captured). Until then a press sends the SAME ability again: the
-- queue keeps one entry, and kai that still reads full must not buy the other ability, which would replace
-- the queued one. No answer in groupKaiAnswer seconds: the send was eaten or refused, and the gap starts then.
--------------------------------------------------------------------------------

local function groupWho()
  return type(target) == "string" and target:lower() or tostring(target)
end

-- One player in two spellings of ours? A target can hold part of a name ("tab" after `t tab`) until 016 completes
-- it, so a prefix either way, as isTargeted and the mount owner (ownsMount) match names.
local function sameWho(a, b)
  if a == nil or b == nil then return false end
  a, b = tostring(a):lower(), tostring(b):lower()
  if a == "" or b == "" then return false end
  return a:sub(1, #b) == b or b:sub(1, #a) == a
end

-- Did our last `ability` of the group round reach this target less than groupKaiGap seconds ago?
function tekura6.groupKaiLately(ability)
  local s = tekura6.state.groupKai and tekura6.state.groupKai[ability]
  if not s or not sameWho(s.who, groupWho()) then return false end
  return getEpoch() - s.at < (tekura6.config.groupKaiGap or 8)
end

-- The game answered our kai `ability` on `who` (nil: whoever our sent one named): the gap starts now.
function tekura6.groupKaiAnswered(ability, who)
  local p = tekura6.state.groupKaiSent
  if not p or p.ability ~= ability then return false end
  if who and not sameWho(who, p.who) then return false end
  tekura6.state.groupKai = tekura6.state.groupKai or {}
  tekura6.state.groupKai[ability] = { who = p.who, at = getEpoch() }
  tekura6.state.groupKaiSent = nil
  return true
end

-- Our sent kai ability, still waiting for its answer on this target; nil when there is none. Answers: our kai
-- falling by about the ability's cost from the highest reading since the send (KAI_DROP_MARGIN; a smaller drop
-- is another spend such as kai heal 21 or kai boost 11, and the peak keeps kai gained before the ability fired
-- from hiding the drop), or the end of groupKaiAnswer seconds (eaten or refused). The drop is read BEFORE a
-- target switch drops the wait, so a cripple that landed keeps its gap on the old target.
local KAI_DROP_MARGIN = 5
function tekura6.groupKaiPending()
  local p = tekura6.state.groupKaiSent
  if not p then return nil end
  local kai = ataxia_kai and ataxia_kai()
  if kai then p.peak = math.max(p.peak or p.kai or kai, kai) end
  local cost = ataxia_kaiCost and ataxia_kaiCost(p.ability, target) or 0
  if kai and p.peak and cost > KAI_DROP_MARGIN and p.peak - kai >= cost - KAI_DROP_MARGIN then
    tekura6.groupKaiAnswered(p.ability)
    return nil
  end
  if not sameWho(p.who, groupWho()) then tekura6.state.groupKaiSent = nil; return nil end
  if getEpoch() - p.at >= (tekura6.config.groupKaiAnswer or 5) then
    tekura6.groupKaiAnswered(p.ability)
    return nil
  end
  return p
end

-- The kai ability for this group round ("enfeeble", "cripple") or nil, and why each was not taken.
function tekura6.groupKaiPick()
  local c = tekura6.config
  local why = {}
  local p = tekura6.groupKaiPending()
  if p then
    local other = p.ability == "enfeeble" and "cripple" or "enfeeble"
    why[other] = string.format("our KAI %s went %.1fs ago and is not answered yet: the queue keeps it",
      p.ability:upper(), getEpoch() - p.at)
    return p.ability, why
  end
  local function can(ability, on)
    if on == false then
      why[ability] = "switched off (tekura6.config.group" .. ability:sub(1, 1):upper() .. ability:sub(2) .. ")"
      return false
    end
    if tekura6.groupKaiLately(ability) then
      why[ability] = string.format("ours went to %s %.1fs ago (groupKaiGap %ss)", tostring(target),
        getEpoch() - tekura6.state.groupKai[ability].at, tostring(c.groupKaiGap))
      return false
    end
    if not ataxia_kaiAfford then
      why[ability] = "no kai reader (ataxia_kaiAfford, monk/004, is not loaded)"
      return false
    end
    local ok, have, need = ataxia_kaiAfford(ability, nil, target)
    if not ok then
      why[ability] = have and string.format("needs %s kai, have %s", tostring(need), tostring(have))
        or string.format("needs %s kai, and our kai is not read this session", tostring(need))
      return false
    end
    return true
  end
  if not tekura6.hasAff("prone") then
    why.enfeeble = "the target is not prone (standing it takes a quarter, not half)"
  elseif can("enfeeble", c.groupEnfeeble) then
    return "enfeeble", why
  end
  if can("cripple", c.groupCripple) then return "cripple", why end
  return nil, why
end

function tekura6.dispatch.runGroup()
  wOpen({ "tekura6.dispatch.runGroup", "tekura6.dispatch.run" })
  tekura6.config.kaiMode = "surge"
  ataxia = ataxia or {}
  ataxia.vitals = ataxia.vitals or {}
  ataxiaTemp = ataxiaTemp or {}
  tAffs = tAffs or {}

  if not target or target == "" then
    wHold("tekura6.dispatch.runGroup: no target set")
    cecho("\n<red>[TK6] No target set! Use: tar NAME")
    return
  end
  if ataxia.afflictions and ataxia.afflictions.aeon then
    wHold("tekura6.dispatch.runGroup: in aeon")
    cecho("\n<yellow>[TK6] <red>AEON - skipping dispatch")
    return
  end
  if ataxia.playersHere and not table.contains(ataxia.playersHere, target) then
    wHold("tekura6.dispatch.runGroup: %s is not in ataxia.playersHere, nothing sent", tostring(target))
    tekura6.echo("group: " .. tostring(target) .. " is not here, nothing sent")
    return
  end
  tekura6.newRoundLook()

  if tekura6.checkShield() then
    wSkip("kai enfeeble", "a shield or rebounding is up: the combo round razes it first")
    wSkip("kai cripple", "a shield or rebounding is up: the combo round razes it first")
    return tekura6.dispatch.run()
  end

  local ability, why = tekura6.groupKaiPick()
  if not ability then
    wSkip("kai enfeeble", "%s", tostring(why.enfeeble))
    wSkip("kai cripple", "%s", tostring(why.cripple))
    return tekura6.dispatch.run()
  end
  if ability == "cripple" then wSkip("kai enfeeble", "%s", tostring(why.enfeeble)) end

  local prone = tekura6.hasAff("prone")
  local cmd = (combatQueue and combatQueue() or "") .. "kai " .. ability .. " " .. target
  wPick("kai " .. ability, "group round: %s | prone %s, kai %s | the combo waits for the next press (a combo spends balance, kai equilibrium)",
    ability == "enfeeble" and "the target is prone: KAI ENFEEBLE halves health and mana"
      or "KAI CRIPPLE keeps the target down and slowed", tostring(prone), tostring(ataxia_kai and ataxia_kai()))
  local p = tekura6.state.groupKaiSent   -- sendAttack clears it: the resend of the same ability keeps its clock
  if tekura6.sendAttack(cmd) then
    if p and p.ability == ability then
      tekura6.state.groupKaiSent = p
    else
      local kai = ataxia_kai and ataxia_kai()
      tekura6.state.groupKaiSent = { ability = ability, who = groupWho(), at = getEpoch(), kai = kai, peak = kai }
    end
    tekura6.state.lastKickLimb = nil  -- no kick in this round: the parry trigger must not read the last one
    tekura6.echo("group: <white>KAI " .. ability:upper() .. "<reset> " .. target .. (prone and " (prone)" or ""))
  end
end

--------------------------------------------------------------------------------
-- STATUS DISPLAY
--------------------------------------------------------------------------------

function tekura6.dispatch.status()
  ataxiaTemp = ataxiaTemp or {}

  local phase = tekura6.dispatch.getPhase()
  local phaseName = tekura6.dispatch.getPhaseName(phase)

  -- Progress bar helper
  local function progressBar(pct, width)
    width = width or 15
    local filled = math.floor((pct / 100) * width)
    if filled > width then filled = width end
    if filled < 0 then filled = 0 end
    return string.rep("#", filled) .. string.rep("-", width - filled)
  end

  -- Prep status helper (dynamic threshold)
  local prepThresh = tekura6.getPrepThreshold()
  local function prepStatus(pct, limb)
    if pct >= 100 then
      return "<green>BROKEN "
    elseif pct >= tekura6.getPrepThreshold(limb) then
      return "<yellow>PREPPED"
    else
      return "<red>       "
    end
  end

  cecho("\n<yellow>+================================================+")
  cecho("\n<yellow>|       <white>TEKURA 6-LIMB BACKBREAKER DISPATCH<yellow>       |")
  cecho("\n<yellow>+================================================+")
  cecho("\n<yellow>| <white>Target: <cyan>" .. string.format("%-16s", tostring(target or "None")))
  cecho("<white>Phase: <green>" .. phaseName)
  cecho("\n<yellow>+------------------------------------------------+")
  cecho("\n<yellow>| <white>Kick: <cyan>" .. string.format("%.1f%%", tekura6.state.kickDamage))
  cecho("  <white>Punch: <cyan>" .. string.format("%.1f%%", tekura6.state.punchDamage))
  cecho("  <white>Prep@: <cyan>" .. string.format("%.1f%%", prepThresh))
  cecho("\n<yellow>+------------------------------------------------+")
  cecho("\n<yellow>| <white>LIMB STATUS (prepped = 1 punch from break):<yellow>")

  for _, name in ipairs(tekura6.ALL_LIMBS) do
    local dmg = tekura6.getLimbDamage(name)
    local label = string.format("%-10s", name:sub(1, 1):upper() .. name:sub(2))
    cecho("\n<yellow>|   <white>" .. label .. " " .. prepStatus(dmg, name)
      .. string.format("%5.1f%%", dmg) .. "<reset> [<cyan>"
      .. progressBar(dmg) .. "<reset>]")
  end

  cecho("\n<yellow>+------------------------------------------------+")
  cecho("\n<yellow>| <white>CONDITIONS:<yellow>")
  cecho("\n<yellow>|   <white>Prone: " .. (tekura6.hasAff("prone") and "<green>YES" or "<red>NO"))
  cecho("      <white>Parried: <cyan>" .. (ataxiaTemp.parriedLimb or "none"))
  -- YES? = the flag is up with no owner recorded and predates this target (mountConfirmed): the
  -- bypass sweeps anyway. NO also when 265 recorded the flag for someone else (isMounted).
  local mounted = not tekura6.isMounted() and "<green>NO"
    or (tekura6.mountConfirmed() and "<red>YES" or "<yellow>YES?")
  cecho("\n<yellow>|   <white>Mounted: " .. mounted)
  cecho("    <white>Shield: " .. (tekura6.checkShield() and "<red>YES" or "<green>NO"))
  cecho("\n<yellow>|   <white>Tracking: <cyan>" .. tekura6.getTrackingSystem())
  cecho("\n<yellow>+------------------------------------------------+")
  cecho("\n<yellow>| <white>ALL 6 PREPPED: " .. (tekura6.checkAllSixPrepped() and "<green>YES" or "<red>NO"))
  local unprepped = tekura6.getUnpreppedLimbs()
  if #unprepped > 0 then
    cecho("  <white>Remaining: <cyan>" .. #unprepped)
  end
  cecho("\n<yellow>+------------------------------------------------+")
  cecho("\n<yellow>| <white>STRATEGY:<yellow>")
  cecho("\n<yellow>|   " .. (phase == 1 and "<white>" or "<grey>") .. "1. PREP: All 6 limbs to 86%+ (kick+punch+punch)")
  cecho("\n<yellow>|   " .. (phase == 2 and "<white>" or "<grey>") .. "2. BREAK UPPER: MNK arm + SPP arm + HKP torso -> HRS")
  cecho("\n<yellow>|   " .. (phase == 3 and "<white>" or "<grey>") .. "3. BREAK LOWER: WRT torso + HFP left + HFP right -> BRS")
  cecho("\n<yellow>|   " .. (phase == 4 and "<green>" or "<grey>") .. "4. KILL: BBT until dead (Bear Stance)")
  cecho("\n<yellow>+================================================+\n")
end

--------------------------------------------------------------------------------
-- ALIAS FUNCTIONS
--------------------------------------------------------------------------------

function tk6()
  tekura6.dispatch.run()
end

function tk6status()
  tekura6.dispatch.status()
end

function tk6reset()
  tekura6.state.lastAttackTime = 0
  tekura6.state.attackInFlight = false
  tekura6.state.lastTarget = nil
  if tekura and tekura.parry and tekura.parry.clear then
    tekura.parry.clear()
  end
  cecho("\n<yellow>[TK6] State reset (parry tracking cleared)<reset>")
end

function tk6debug()
  tekura6.config.debugEcho = not tekura6.config.debugEcho
  cecho("\n<yellow>[TK6] Debug: " .. (tekura6.config.debugEcho and "<green>ON" or "<red>OFF") .. "<reset>")
end

-- Set target and clear parry
function tk6tar(newTarget)
  if newTarget and newTarget ~= "" then
    target = newTarget
    if tekura and tekura.parry and tekura.parry.clear then
      tekura.parry.clear()
    end
    cecho("\n<yellow>[TK6] Target set to: <cyan>" .. target .. "<reset>")
  end
end
