--[[mudlet
type: script
name: Infernal Group Lock
hierarchy:
- Levi_Ataxia
- LEVI
- Levi Scripts
- Leviticus
- INFERNAL
- DWC
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
===============================================================================
                        INFERNAL GROUP LOCK OFFENSE
===============================================================================

KILL CONDITION:
    TRUE LOCK = Target cannot cure any afflictions without external help.

    Required afflictions (6 total):
    - Asthma (kalmia)       - Blocks smoke cures
    - Slickness (gecko)     - Blocks salve cures
    - Anorexia (slike)      - Blocks eating herbs
    - Paralysis (curare)    - Blocks tree tattoo escape
    - Impatience            - Blocks focus escape. AN INFERNAL CANNOT GIVE IT: no venom gives
                              impatience, and infestation no longer does (user, 2026-10-11). It
                              only counts when a teammate supplies it.
    - Class Lock Aff        - Blocks class-specific escape (via getLockingAffliction)

-------------------------------------------------------------------------------
DESIGN PRINCIPLES:
-------------------------------------------------------------------------------

    1. NO LIMB TARGETING - Pure `dsl target v1 v2` for maximum speed
    2. ALWAYS CURARE ON V2 - Paralysis survives clumsiness miss (v1 can miss)
    3. SIMPLE CONDITIONAL LOGIC - Clear "if X, then Y" priority chain
    4. V3 PROBABILITY SUPPORT - Routes through existing tracking infrastructure
    5. MINIMAL STATE - Group combat needs fast, stateless execution
    6. HELLFORGE EXPLOIT - Use for 2-aff pressure when pushing weariness
    7. CLASS-AWARE - getLockingAffliction("name") gives the lock aff; LOCK_DELIVERY says what gives it

-------------------------------------------------------------------------------
VENOM PRIORITY CHAIN:
-------------------------------------------------------------------------------

    V1 Selection (Primary Affliction):
        Priority 1: If NO asthma        -> kalmia      (blocks smoke)
        Priority 2: If NO slickness     -> gecko       (blocks salve)
        Priority 3: If NO anorexia      -> slike       (blocks eat)
        Priority 4: If NO class lock    -> LOCK_DELIVERY[class lock aff] (venom or Hellforge)
        Priority 5: If all stuck        -> kalmia      (reinforce, first to drop)
        (There is no impatience step: an Infernal has no way to give it. Until 2026-10-11 this
        step sent euphorbia, which gives NAUSEA, so a group lock without a teammate supplying
        impatience re-sent euphorbia forever and never reached the class lock affliction.)

    V2 Selection (Always Paralysis):
        Always: curare (paralysis)

    Hellforge Integration:
        The class lock affliction is delivered by LOCK_DELIVERY: a Hellforge investment for
        weariness (`exploit`, weariness + paranoia) and haemophilia (`torture`), a venom otherwise.
        Psion's confusion has no delivery, so the step reinforces asthma instead.

    Rebounding/Shield Override:
        If rebounding OR shield -> RSL with curare (raze + apply paralysis)

-------------------------------------------------------------------------------
CLASS-SPECIFIC LOCK AFFLICTIONS:
-------------------------------------------------------------------------------

    Class                                          | Affliction    | Venom
    -----------------------------------------------|---------------|------------
    Blademaster, Druid, Infernal, Monk, Paladin,  | weariness     | vernalius
    Runewarden, Sentinel                          |               |
    Apostate, Pariah, Bard, Priest                | voyria        | voyria
    Magi, Sylvan                                  | haemophilia   | (no weapon venom: notechis cannot envenom a weapon; INVEST TORTURE)
    Alchemist                                     | stupidity     | aconite
    Depthswalker                                  | recklessness  | eurypteria
    Psion                                         | confusion     | aconite_ash
    Jester, Occultist, Shaman                     | paralysis     | curare

-------------------------------------------------------------------------------
LOCK PROGRESSION:
-------------------------------------------------------------------------------

    NONE      -> No lock afflictions present
    SOFTLOCK  -> asthma + anorexia + slickness (blocks smoke, eat, salve)
    VENOMLOCK -> softlock + paralysis (blocks tree)
    HARDLOCK  -> venomlock + impatience (blocks focus)
    TRUELOCK  -> hardlock + class lock aff (no escape without help)

-------------------------------------------------------------------------------
COMMANDS:
-------------------------------------------------------------------------------

    infernalGroupLockAttack()       -- Main attack function (alias: grplock/gl)
    infernalGroupLockStatus()       -- Show current state and lock progress
    infernalGroupLock.hasTruelock() -- Check if true locked
    infernalGroupLock.getLockLevel() -- Get current lock level string

-------------------------------------------------------------------------------
CONFIGURATION:
-------------------------------------------------------------------------------

    infernalGroupLock.config = {
        weapon1 = "scimitar405403",  -- Right hand weapon ID (v1)
        weapon2 = "scimitar405398",  -- Left hand weapon ID (v2 = curare)
    }

===============================================================================
]]--

-------------------------------------------------------------------------------
-- NAMESPACE AND STATE
-------------------------------------------------------------------------------

infernalGroupLock = infernalGroupLock or {}

-- Configuration
infernalGroupLock.config = {
    weapon1 = (ataxia.settings.weapons and ataxia.settings.weapons.weapon1) or "scimitar",
    weapon2 = (ataxia.settings.weapons and ataxia.settings.weapons.weapon2) or "scimitar",
}

-- Refresh weapons from ataxia.settings after settings are loaded (fixes load-order race)
function infernalGroupLock.refreshWeapons()
  if ataxia.settings and ataxia.settings.weapons then
    local w = ataxia.settings.weapons
    if w.weapon1 then infernalGroupLock.config.weapon1 = w.weapon1 end
    if w.weapon2 then infernalGroupLock.config.weapon2 = w.weapon2 end
  end
end

registerAnonymousEventHandler("ataxia system loaded", "infernalGroupLock.refreshWeapons")

-- State tracking (minimal for group combat)
infernalGroupLock.state = {
    lastLockLevel = nil,  -- Track lock level changes for debug output
}

-- (infernalGroupLock.lockVenomMap was removed 2026-10-11: nothing read it -- getClassLockAff asks
-- getLockingAffliction -- and two entries were wrong against the wiki's Venom (Skill) page:
-- recklessness = "sumac" (sumac only does damage; recklessness is eurypteria) and
-- haemophilia = "eurypteria" (that gives recklessness; notechis gives haemophilia but cannot
-- envenom a weapon). An unused wrong table is an invitation to start using it.)

-------------------------------------------------------------------------------
-- AFFLICTION TRACKING HELPER
-------------------------------------------------------------------------------

-- Route through V3 -> V2 -> V1 tracking systems
function infernalGroupLock.hasAff(aff)
    -- V3 (probability-based) - highest priority
    if affConfigV3 and affConfigV3.enabled then
        return haveAffV3(aff)
    end
    -- V1 (boolean) - fallback
    return tAffs and tAffs[aff]
end

-------------------------------------------------------------------------------
-- CLASS-SPECIFIC LOCK AFFLICTION
-------------------------------------------------------------------------------

-- What an Infernal can use to give each class's lock affliction (2026-10-11). Hellforge
-- investments are named like venoms in the DSL ("hellforge invest X;dsl <t> X curare").
-- Sources: the wiki's Venom (Skill) page, our venom_to_aff, and the Hellforge table in CLAUDE.md.
infernalGroupLock.LOCK_DELIVERY = {
    weariness = "exploit",      -- Hellforge: weariness + paranoia
    haemophilia = "torture",    -- Hellforge. notechis gives haemophilia but cannot envenom a weapon
    voyria = "voyria",
    stupidity = "aconite",
    recklessness = "eurypteria",
    paralysis = "curare",
    -- confusion (Psion): no venom or investment gives it, so there is no delivery
}
infernalGroupLock.HELLFORGE = { exploit = true, torture = true, torment = true }

-- The target's class lock affliction, and what delivers it (nil when nothing can).
-- getLockingAffliction("name") returns the AFFLICTION. Called any other way it returns a
-- shorthand ("plague", "reckless", "stupid", "paralyse"), which this function used to send AS THE
-- VENOM -- so against a Priest, Bard, Apostate or Pariah the group lock envenomed with "plague".
function infernalGroupLock.getClassLockAff()
    if not target then return "weariness", "exploit" end
    local aff = getLockingAffliction and getLockingAffliction("name")
    if type(aff) ~= "string" or aff == "" then aff = "weariness" end
    return aff, infernalGroupLock.LOCK_DELIVERY[aff]
end

-------------------------------------------------------------------------------
-- LOCK DETECTION FUNCTIONS
-------------------------------------------------------------------------------

function infernalGroupLock.hasSoftlock()
    return infernalGroupLock.hasAff("asthma")
       and infernalGroupLock.hasAff("anorexia")
       and infernalGroupLock.hasAff("slickness")
end

function infernalGroupLock.hasVenomlock()
    return infernalGroupLock.hasSoftlock()
       and infernalGroupLock.hasAff("paralysis")
end

function infernalGroupLock.hasHardlock()
    return infernalGroupLock.hasVenomlock()
       and infernalGroupLock.hasAff("impatience")
end

function infernalGroupLock.hasTruelock()
    if not infernalGroupLock.hasHardlock() then return false end
    -- Check class-specific lock affliction
    local lockAff = infernalGroupLock.getClassLockAff()
    return infernalGroupLock.hasAff(lockAff)
end

function infernalGroupLock.getLockLevel()
    if infernalGroupLock.hasTruelock() then return "TRUELOCK" end
    if infernalGroupLock.hasHardlock() then return "HARDLOCK" end
    if infernalGroupLock.hasVenomlock() then return "VENOMLOCK" end
    if infernalGroupLock.hasSoftlock() then return "SOFTLOCK" end
    return "NONE"
end

-- Count how many of the 6 lock afflictions are present (for progress display)
function infernalGroupLock.countLockAffs()
    local count = 0
    local hasAff = infernalGroupLock.hasAff
    if hasAff("asthma") then count = count + 1 end
    if hasAff("slickness") then count = count + 1 end
    if hasAff("anorexia") then count = count + 1 end
    if hasAff("paralysis") then count = count + 1 end
    if hasAff("impatience") then count = count + 1 end
    local lockAff = infernalGroupLock.getClassLockAff()
    if hasAff(lockAff) then count = count + 1 end
    return count
end

-------------------------------------------------------------------------------
-- VENOM SELECTION
-------------------------------------------------------------------------------

function infernalGroupLock.selectVenoms()
    local hasAff = infernalGroupLock.hasAff

    -- V2 is ALWAYS curare (paralysis)
    local v2 = "curare"
    local v1 = nil
    local useHellforge = false

    -- Priority chain for V1 (if X missing, apply Y)
    if not hasAff("asthma") then
        v1 = "kalmia"       -- Priority 1: Asthma (blocks smoke)
    elseif not hasAff("slickness") then
        v1 = "gecko"        -- Priority 2: Slickness (blocks salve)
    elseif not hasAff("anorexia") then
        v1 = "slike"        -- Priority 3: Anorexia (blocks eat)
    else
        -- Priority 4: Class-specific lock affliction. (No impatience step: see the header.)
        local lockAff, delivery = infernalGroupLock.getClassLockAff()
        if lockAff and delivery and not hasAff(lockAff) then
            v1 = delivery
            useHellforge = infernalGroupLock.HELLFORGE[delivery] or false
        else
            -- Already there, or nothing we have can give it (Psion's confusion).
            v1 = "kalmia"   -- Priority 5: Reinforce asthma (first to drop)
        end
    end

    return v1, v2, useHellforge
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

-- The state the group lock chose its venom from, as one line (read only while recording).
local function glFacts(lockLevel)
    local has = infernalGroupLock.hasAff
    local lockAff, delivery = infernalGroupLock.getClassLockAff()
    return string.format("lock %s (%s/6) | asthma %s, slickness %s, anorexia %s, paralysis %s, impatience %s, class lock %s (%s) %s",
        lockLevel, infernalGroupLock.countLockAffs(), tostring(has("asthma")), tostring(has("slickness")), tostring(has("anorexia")),
        tostring(has("paralysis")), tostring(has("impatience")), tostring(lockAff), tostring(delivery or "no delivery"), tostring(has(lockAff)))
end

-------------------------------------------------------------------------------
-- MAIN ATTACK FUNCTION
-------------------------------------------------------------------------------

function infernalGroupLockAttack()
    wOpen("infernalGroupLockAttack")
    -- Validate target
    if not target or target == "" then
        wHold("infernalGroupLockAttack: no target set")
        cecho("\n<red>[GROUP LOCK]<reset> No target set! Use: t <name>")
        return
    end

    -- Get current lock level
    local lockLevel = infernalGroupLock.getLockLevel()

    -- Announce lock level changes
    if lockLevel ~= infernalGroupLock.state.lastLockLevel then
        if lockLevel == "TRUELOCK" then
            cecho("\n<green>[GROUP LOCK]<reset> TRUE LOCK ACHIEVED! Maintaining pressure...")
        elseif lockLevel == "HARDLOCK" then
            cecho("\n<yellow>[GROUP LOCK]<reset> HARDLOCK! One more aff to true lock...")
        elseif lockLevel == "VENOMLOCK" then
            cecho("\n<cyan>[GROUP LOCK]<reset> VENOMLOCK achieved!")
        elseif lockLevel == "SOFTLOCK" then
            cecho("\n<cyan>[GROUP LOCK]<reset> SOFTLOCK achieved!")
        end
        infernalGroupLock.state.lastLockLevel = lockLevel
    end

    -- Get venoms (v1, v2, and whether to use hellforge)
    local v1, v2, useHellforge = infernalGroupLock.selectVenoms()

    -- Populate envenomList for trigger tracking
    envenomList = envenomList or {}
    envenomListTwo = envenomListTwo or {}
    envenomList = {}
    envenomListTwo = {}
    if v1 and not infernalGroupLock.HELLFORGE[v1] then table.insert(envenomList, v1) end
    if v2 then table.insert(envenomListTwo, v2) end

    -- Build base command
    local w1 = infernalGroupLock.config.weapon1
    local w2 = infernalGroupLock.config.weapon2
    local atk = "wield right " .. w1 .. ";wield left " .. w2
    atk = atk .. ";wipe " .. w1 .. ";wipe " .. w2

    -- Rebounding/Shield check (dual-check pattern for safety)
    local hasRebounding = infernalGroupLock.hasAff("rebounding") or (tAffs and tAffs.rebounding)
    local hasShield = infernalGroupLock.hasAff("shield") or (tAffs and tAffs.shield)

    if hasRebounding or hasShield then
        if wTop() then wPick("rsl " .. tostring(v2), "the target has %s up: razeslash with curare first (hellforge cannot ride an rsl), the venom %s waits | %s",
            hasRebounding and "rebounding" or "a shield", tostring(v1), glFacts(lockLevel)) end
        -- RSL: raze with paralysis (can't use hellforge with RSL)
        atk = atk .. ";rsl " .. target .. " " .. v2
        -- Update envenomLists for RSL (only v2 applies)
        envenomList = {}
        envenomListTwo = {v2}
        cecho("\n<yellow>[GROUP LOCK]<reset> Razing " .. (hasRebounding and "REBOUNDING" or "SHIELD"))
    else
        -- Hellforge invest if needed (exploit = weariness + paranoia, torture = haemophilia).
        -- The investment is also named as the first "venom" of the DSL.
        if wTop() then wSkip("rsl", "no rebounding or shield up") end
        if useHellforge then
            if wTop() then wPick("hellforge " .. tostring(v1) .. "/" .. tostring(v2), "the class lock affliction is delivered by hellforge %s, v2 is always curare (paralysis survives a clumsiness miss) | %s", tostring(v1), glFacts(lockLevel)) end
            atk = atk .. ";hellforge invest " .. v1
            atk = atk .. ";dsl " .. target .. " " .. v1 .. " " .. v2
            envenomList = {v1}
            cecho("\n<magenta>[GROUP LOCK]<reset> HELLFORGE " .. v1 .. "/" .. v2 .. " | Lock: " .. lockLevel .. " (" .. infernalGroupLock.countLockAffs() .. "/6)")
        else
            -- Standard non-limb DSL
            if wTop() then wPick("dsl " .. tostring(v1) .. "/" .. tostring(v2), "priority chain: asthma, slickness, anorexia, the class lock affliction, then reinforce asthma; v2 is always curare (paralysis survives a clumsiness miss) | %s", glFacts(lockLevel)) end
            atk = atk .. ";dsl " .. target .. " " .. v1 .. " " .. v2
            cecho("\n<cyan>[GROUP LOCK]<reset> " .. v1 .. "/" .. v2 .. " | Lock: " .. lockLevel .. " (" .. infernalGroupLock.countLockAffs() .. "/6)")
        end
    end

    -- Execute with assess (knightSendAttack handles engage on first attack)
    knightSendAttack(atk .. ";assess " .. target)
end

-------------------------------------------------------------------------------
-- ALIAS FUNCTION
-------------------------------------------------------------------------------

-- Main alias: grplock or gl
function infernalGroupLock_dispatch()
    infernalGroupLockAttack()
end

-------------------------------------------------------------------------------
-- STATUS DISPLAY
-------------------------------------------------------------------------------

function infernalGroupLockStatus()
    local hasAff = infernalGroupLock.hasAff
    local lockLevel = infernalGroupLock.getLockLevel()
    local lockAff, lockVenom = infernalGroupLock.getClassLockAff()
    local lockCount = infernalGroupLock.countLockAffs()

    cecho("\n<cyan>====== GROUP LOCK STATUS ======<reset>")
    cecho("\n<white>Target:<reset> " .. (target or "None"))
    cecho("\n<white>Lock Level:<reset> <yellow>" .. lockLevel .. "<reset> (" .. lockCount .. "/6)")
    cecho("\n<white>Class Lock:<reset> " .. lockAff .. " (" .. tostring(lockVenom or "no delivery") .. ")")
    cecho("\n")
    cecho("\n<white>Afflictions:<reset>")
    cecho("\n  Asthma:     " .. (hasAff("asthma") and "<green>YES" or "<red>NO") .. "<reset>")
    cecho("\n  Slickness:  " .. (hasAff("slickness") and "<green>YES" or "<red>NO") .. "<reset>")
    cecho("\n  Anorexia:   " .. (hasAff("anorexia") and "<green>YES" or "<red>NO") .. "<reset>")
    cecho("\n  Paralysis:  " .. (hasAff("paralysis") and "<green>YES" or "<red>NO") .. "<reset>")
    cecho("\n  Impatience: " .. (hasAff("impatience") and "<green>YES" or "<red>NO") .. "<reset>")
    cecho("\n  " .. lockAff .. ": " .. (hasAff(lockAff) and "<green>YES" or "<red>NO") .. "<reset> (class)")
    cecho("\n<cyan>===============================<reset>")
end

-------------------------------------------------------------------------------
-- RESET FUNCTION
-------------------------------------------------------------------------------

function infernalGroupLockReset()
    infernalGroupLock.state.lastLockLevel = nil
    cecho("\n<cyan>[GROUP LOCK]<reset> State reset.")
end
