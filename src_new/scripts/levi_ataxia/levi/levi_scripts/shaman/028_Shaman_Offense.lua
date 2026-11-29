--[[mudlet
type: script
name: Shaman Offense
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- SHAMAN
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    ============================================================================
    SHAMAN OFFENSE SYSTEM (V3-Aware Rebuild)
    ============================================================================

    Unified shaman offense with V3 affliction tracking.

    DELIVERY METHODS (speed order):
    - SWIFTCURSE (0.8s): Fast single curse. Gated by curseCharge > 1. Filler between CDs.
    - CURSE+INVOKE (2.2s): Standard curse + bonus action. PRIMARY when relapse off CD.
    - JINX (2.3s): 2 curses per balance. Gated by ataxiaTemp.canJinx. Charged by curse.

    GROUP MODE: Swiftcurse-first, except a ready priority invoke (the maintainer, 2026-11-29)
    1. CURSE + PRIORITY INVOKE (2.2s) — coagulation ready, or soulrend with a doll of this target
       (bloodlet never counts); a regular curse charges jinx
    2. JINX (if charged — swiftcurse does NOT charge jinx)
    3. SWIFTCURSE (0.8s) — fastest aff delivery, while curseCharge > 1
    4. SWIFTCURSE RECHARGE (bare swiftcurse when charges <= 1)
    5. CURSE+INVOKE — only when curseCharge is unknown (nil)

    LOCK/BLEED/OTHER MODES: Cooldown-driven curse → jinx cycling
    1. CURSE + INVOKE RELAPSE (relapse off CD) → paralysis relapsed + charges jinx
    2. JINX (charged from curse) → 2 affs on different cure paths
    3. CURSE + INVOKE (charges jinx again) → cycle continues
    → Relapse CD expires → repeat from 1

    INVOKE ABILITIES (bonus action on curse):
    - bloodlet: Apply haemophilia + start bleeding. Cooldown tracked.
    - coagulation: Convert bleed into slickness. Requires aspar spirit + bleed >= 200.
    - relapse: Force affliction to relapse after cure. Requires syvis spirit.
    - soulscourge: Mana damage.
    - soulrend: adds doll fashions (manaleech strongest; ABADMIN #1932). Works through the doll link
      (trigger ataxia/007_Soulrend); no cooldown flag (its 2.00 s is balance).

    MODES:
    - group: Reactive gap-filling for group true lock (PRIMARY)
    - lock: Solo lock progression with invoke support
    - bleed: Haemophilia-first lock — stick haemo, bleed passively via teraile, lock kills
    - damage: Pure haemophilia/bleed pressure
    - tzantza: Mental aff stack for tzantza kill

    ALIASES (via tempAlias):
    - shgroup   : Group lock mode
    - shlock    : Solo lock mode
    - shbleed   : Bleed lock mode (haemo + lock)
    - shdmg     : Damage mode
    - shtz      : Tzantza mode
    - shstatus  : Status display
    - shreset   : Reset state
    - shspirits : Show spirit profile guide

    DOLL HANDLING:
    - First attack on a new target: auto-fashions + wields doll
    - Subsequent attacks: wields doll only
    - Target change or shreset: re-fashions on next attack

    EXTERNAL ALIASES (modified in alias files):
    - zz : Main attack dispatch (152_First_Attack)
    - sr : Group attack dispatch (154_Group_All_Classes)
    ============================================================================
]]--

-- =============================================================================
-- SECTION 1: NAMESPACE & STATE
-- =============================================================================

shamanOffense = shamanOffense or {}
shamanOffense.state = shamanOffense.state or {}
shamanOffense.config = shamanOffense.config or {}

-- Mode: what the player selected
shamanOffense.state.mode = shamanOffense.state.mode or "group"
-- Strategy: computed each balance based on mode + game state
shamanOffense.state.strategy = shamanOffense.state.strategy or "group"

-- Doll tracking: fashion once per target, wield every attack
shamanOffense.state.dollTarget = shamanOffense.state.dollTarget or nil
-- Relapse tracking: skip this aff in curse selection (it's coming back via relapse)
shamanOffense.state.relapseTarget = shamanOffense.state.relapseTarget or nil
-- Swiftcurse tracking: limit to one swiftcurse per curse cycle (prevents infinite swift loop)
shamanOffense.state.swiftFired = shamanOffense.state.swiftFired or false
-- Jinx cycle tracking: swiftcurse only fires AFTER jinx consumed (prevents wasting 0.8s as opener)
shamanOffense.state.jinxUsedThisCycle = shamanOffense.state.jinxUsedThisCycle or false

-- Configuration
shamanOffense.config.debug = shamanOffense.config.debug or false
shamanOffense.config.echoStrategy = true
shamanOffense.config.partyRelay = true

-- =============================================================================
-- SECTION 2: CONSTANTS
-- =============================================================================

-- Group lock priority: swiftcurse speed, no haemophilia (bloodlet handles it)
-- NOTE: Anorexia has conditional priority (inserted by selectGroupCurses when gate met)
-- Static order: impatience > [anorexia if gate] > asthma > paralysis > weariness > clumsiness > classlock > rest
-- Group mode only cares about locking affs — weariness before clumsiness
local GROUP_PRIORITY = {
    {aff = "impatience",  curse = "impatience",  cure = "goldenseal"},
    {aff = "asthma",      curse = "asthma",      cure = "kelp"},
    {aff = "paralysis",   curse = "paralyse",    cure = "bloodroot"},
    {aff = "weariness",   curse = "weariness",   cure = "kelp"},
    {aff = "clumsiness",  curse = "clumsy",      cure = "kelp"},
    -- classlock aff inserted dynamically by selectGroupCurses() after weariness
    {aff = "anorexia",    curse = "anorexia",    cure = "kelp"},
    {aff = "stupidity",   curse = "stupid",      cure = "goldenseal"},
    {aff = "manaleech",   curse = "manaleech",   cure = "smoke"},      -- soulrend gate + mana drain (smoke-cured, gate behind asthma)
    {aff = "confusion",   curse = "confusion",   cure = "ash"},        -- soulrend gate
    {aff = "sensitivity", curse = "sensitivity", cure = "kelp"},
    {aff = "healthleech", curse = "healthleech", cure = "kelp"},
    {aff = "dizziness",   curse = "dizzy",       cure = "goldenseal"},
    {aff = "recklessness",curse = "reckless",    cure = "lobelia"},
    {aff = "masochism",   curse = "masochism",   cure = "lobelia"},
    {aff = "dementia",    curse = "dementia",    cure = "ash"},
    {aff = "vertigo",     curse = "vertigo",     cure = "lobelia"},
}

-- Lock priority: paralysis first (relapse target), no haemophilia (bloodlet handles it)
local LOCK_PRIORITY = {
    {aff = "paralysis",   curse = "paralyse",    cure = "bloodroot"},
    {aff = "impatience",  curse = "impatience",  cure = "goldenseal"},
    {aff = "asthma",      curse = "asthma",      cure = "kelp"},
    {aff = "clumsiness",  curse = "clumsy",      cure = "kelp"},
    {aff = "anorexia",    curse = "anorexia",    cure = "kelp"},
    {aff = "weariness",   curse = "weariness",   cure = "kelp"},
    {aff = "stupidity",   curse = "stupid",      cure = "goldenseal"},
    {aff = "manaleech",   curse = "manaleech",   cure = "smoke"},      -- soulrend gate + mana drain (smoke-cured, gate behind asthma)
    {aff = "confusion",   curse = "confusion",   cure = "ash"},        -- soulrend gate
    {aff = "sensitivity", curse = "sensitivity", cure = "kelp"},
    {aff = "healthleech", curse = "healthleech", cure = "kelp"},
    {aff = "dizziness",   curse = "dizzy",       cure = "goldenseal"},
    {aff = "recklessness",curse = "reckless",    cure = "lobelia"},
    {aff = "masochism",   curse = "masochism",   cure = "lobelia"},
    {aff = "dementia",    curse = "dementia",    cure = "ash"},
    {aff = "vertigo",     curse = "vertigo",     cure = "lobelia"},
}

-- Bleed priority: paralysis first, no haemophilia (bloodlet handles it)
-- Teraile attune = passive bleed on every curse; bloodlet invoke = haemophilia
local BLEED_PRIORITY = {
    {aff = "paralysis",    curse = "paralyse",     cure = "bloodroot"},   -- lock piece + relapse target
    {aff = "impatience",   curse = "impatience",   cure = "goldenseal"},  -- blocks focus
    {aff = "asthma",       curse = "asthma",       cure = "kelp"},        -- kelp stack partner
    {aff = "clumsiness",   curse = "clumsy",        cure = "kelp"},       -- kelp stack
    {aff = "weariness",    curse = "weariness",     cure = "kelp"},       -- kelp competition
    {aff = "anorexia",     curse = "anorexia",     cure = "kelp"},        -- kelp competition
    {aff = "stupidity",    curse = "stupid",         cure = "goldenseal"},
    {aff = "manaleech",    curse = "manaleech",     cure = "smoke"},      -- soulrend gate + mana drain (smoke-cured, gate behind asthma)
    {aff = "confusion",    curse = "confusion",     cure = "ash"},        -- soulrend gate
    {aff = "sensitivity",  curse = "sensitivity",   cure = "kelp"},       -- amplifies bleed damage
    {aff = "healthleech",  curse = "healthleech",   cure = "kelp"},       -- kelp stack
    {aff = "dizziness",    curse = "dizzy",          cure = "goldenseal"},
    {aff = "recklessness", curse = "reckless",       cure = "lobelia"},
    {aff = "masochism",    curse = "masochism",      cure = "lobelia"},
    {aff = "vertigo",      curse = "vertigo",        cure = "lobelia"},
}

-- Core lock afflictions (for truelock detection)
local TRUELOCK_AFFS = {"asthma", "anorexia", "slickness", "impatience", "paralysis"}

-- Focus-curable afflictions: cured by focus (separate channel from herbs)
-- Jinx should NOT pair a herb-only aff with a focus-curable aff (target clears both simultaneously)
local FOCUS_CURABLE = {
    stupidity = true, confusion = true, anorexia = true,
    dementia = true, masochism = true, recklessness = true,
    dizziness = true, impatience = true,
}

-- =============================================================================
-- THE DECISION LOG (misc_scripts/034_Decision_Log.lua; docs/plans/decision-log.md, Stage 4b)
-- Each round says, in the `pvp` frame the attack key opened (or one dispatch opens when none is
-- open: a rebound-hold replay, a sh* alias), what it chose and why: the strategy and the lock
-- stage, the delivery (swiftcurse, jinx, curse + invoke, relapse) with the curse(s), each
-- delivery and invoke it looked at and refused, the curses the target already has, and every
-- guard return as a hold.
-- THE INVARIANT: nothing here changes a return value, a send or a state (V3 included): it only
-- reads. Nothing is formatted while the log is off or no frame is open (whyLive), and each
-- record body runs in pcall. Curse refusals are buffered and written after the delivery skips,
-- so the 16-skip cap of a frame drops curse detail first, and a curse that was chosen (jinx's
-- second slot) is not shown as refused.
-- =============================================================================
local why = { act = nil, actWhy = nil, pass = nil, buf = {}, n = 0 }

local function whyLive()
    local W = ataxiaWhy
    return W ~= nil and W.live ~= nil and W.live() == true
end

local function whyOpenBody()
    local W = ataxiaWhy
    if not W.on() then return end
    local w = W.state()
    if w and w.frames and w.frames.pvp ~= nil then return end
    W.open("pvp", { press = "other", via = "shamanOffense.dispatch" })
end
-- A round not started by a key: open a `pvp` frame when the log is on and none is open.
local function whyOpen()
    local W = ataxiaWhy
    if W and W.on and W.state and W.open then pcall(whyOpenBody) end
end

-- "shamanOffense.dispatch (zz, mode lock)": the key comes from the frame the alias opened.
local function whyHead()
    local W = ataxiaWhy
    local w = W.state and W.state()
    local f = w and w.frames and w.frames.pvp
    local key = (f and f.facts and f.facts.press) or "other"
    return string.format("shamanOffense.dispatch (%s, mode %s)", tostring(key), tostring(shamanOffense.state.mode))
end

local function whyPct(aff)
    local p = getAffProbabilityV3 and getAffProbabilityV3(aff)
    if p == nil then p = shamanOffense.hasAff(aff) and 1 or 0 end
    return math.floor(p * 100 + 0.5)
end

local function holdBody(fmt, ...)
    ataxiaWhy.hold("%s: " .. fmt, whyHead(), ...)
end
-- A guard return that sends nothing.
local function sHold(fmt, ...)
    if not whyLive() then return end
    pcall(holdBody, fmt, ...)
end

-- A delivery or invoke looked at and refused (written at once, before the curse refusals).
local function dSkip(name, fmt, ...)
    if not whyLive() then return end
    ataxiaWhy.skip(name, fmt, ...)
end
-- The same, with the reason from a function (called only while recording).
local function dSkipFn(name, fn, ...)
    if not whyLive() then return end
    local ok, s = pcall(fn, ...)
    ataxiaWhy.skip(name, "%s", ok and s or "?")
end

-- A curse looked at and refused, buffered until the pick.
local function cSkipBody(name, fmt, ...)
    local n = why.n + 1
    why.n = n
    why.buf[2 * n - 1] = name
    why.buf[2 * n] = string.format(fmt, ...)
end
local function cSkip(name, fmt, ...)
    if not whyLive() then return end
    pcall(cSkipBody, name, fmt, ...)
end
-- A priority entry the scan passed: the target has it, or relapse is bringing it back.
local function cPassed(entry, skipAff)
    if not whyLive() then return end
    if skipAff and entry.aff == skipAff then
        cSkip(entry.curse, "relapse brings %s back", entry.aff)
    else
        cSkip(entry.curse, "the target has %s (%d%%)", entry.aff, whyPct(entry.aff))
    end
end
-- The two gates of the priority lists.
local function cAnorexiaGate()
    if not whyLive() then return end
    cSkip("anorexia", "gated: wants asthma, slickness and impatience up (%d%%, %d%%, %d%%)",
        whyPct("asthma"), whyPct("slickness"), whyPct("impatience"))
end
local function cManaleechGate()
    if not whyLive() then return end
    cSkip("manaleech", "no asthma (%d%%): manaleech is smoked off", whyPct("asthma"))
end

-- The round's delivery: its pick name ("curse asthma +bloodlet") and reason, kept until the
-- send (sendAttack). An invoke string becomes "+<invoke>" (its target is left out of the name).
local function setActBody(verb, c1, c2, fmt, ...)
    local name = verb
    if c1 then name = name .. " " .. tostring(c1) end
    if c2 then
        local inv = tostring(c2):match("^invoke (%a+)")
        name = name .. " " .. (inv and ("+" .. inv) or tostring(c2))
    end
    why.act = name
    why.actWhy = string.format(fmt, ...)
end
local function setAct(verb, c1, c2, fmt, ...)
    if not whyLive() then return end
    pcall(setActBody, verb, c1, c2, fmt, ...)
end
-- Why this curse: the affliction it gives is missing, or every listed one is up.
local function curseWhy(curse, aff)
    if aff then return string.format("%s: %s is missing (%d%%)", tostring(curse), tostring(aff), whyPct(aff)) end
    return string.format("%s: every listed affliction is up", tostring(curse))
end

-- Why the strategy is what it is (computeStrategy reads the same flags).
local function strategyWhy()
    local soft, hard, truelock = shamanOffense.checkLock()
    local st = shamanOffense.state
    local s = string.format("strategy %s (lock: %s)", tostring(st.strategy),
        truelock and "truelock" or hard and "hardlock" or soft and "softlock" or "none")
    if st.strategy == "classlock" or st.strategy == "finish" then
        local classAff = getLockingAffliction and getLockingAffliction() or nil
        s = s .. string.format(", class affliction %s %s", tostring(classAff),
            st.strategy == "finish" and "up (or none)" or "missing")
    elseif st.strategy == "tzantza_build" or st.strategy == "tzantza_execute" then
        s = s .. string.format(", %s tzantza afflictions (executes at 6)", tostring(getTzantzaAffs and getTzantzaAffs() or 0))
    end
    return s
end

-- Why the breach + soulrend burst was refused (canBreachRend's own order).
local function breachRendWhy()
    if not (shaman and shaman.spiritisbound and shaman.spiritisbound("maligus")) then return "maligus is not bound" end
    if shamanOffense.state.mode == "group" then return "group mode (no doll)" end
    if shamanOffense.state.dollTarget ~= target then return "no doll on this target" end
    return string.format("wants manaleech and asthma up (%d%%, %d%%)", whyPct("manaleech"), whyPct("asthma"))
end

-- The invokes above the one selectInvoke / selectBleedInvoke chose, refused with their reasons.
local function spirit(name) return shaman and shaman.spiritisbound and shaman.spiritisbound(name) end
-- Why coagulation was refused (coagulationReady's own order).
local function coagWhy()
    if not shamanOffense.hasAff("haemophilia") then return "no haemophilia on the target" end
    if ataxiaTemp and ataxiaTemp.coagulate then return "on cooldown" end
    if not spirit("aspar") then return "aspar is not bound" end
    return string.format("bleeding %s (wants 200)", tostring(tAffs and tAffs.bleed or 0))
end
local function invokeSkipsBody(invoke)
    local W = ataxiaWhy
    local rank = not invoke and 4 or invoke:find("soulrend", 1, true) and 1
        or invoke:find("coagulation", 1, true) and 2 or 3
    if rank > 1 then
        W.skip("soulrend", "%s", not spirit("maligus") and "maligus is not bound"
            or "no manaleech/confusion/shyness/paranoia/dementia on the target")
    end
    if rank > 2 then
        W.skip("coagulation", "%s", coagWhy())
    end
    if rank > 3 then
        W.skip("bloodlet", "%s", (ataxiaTemp and ataxiaTemp.bloodlet) and "on cooldown" or "teraile is not bound")
    end
end
local function invokeSkips(invoke)
    if not whyLive() then return end
    pcall(invokeSkipsBody, invoke)
end
-- Why soulrend is not a group priority invoke (selectPriorityInvoke's own order).
local function soulrendPriorityWhy()
    if not spirit("maligus") then return "maligus is not bound" end
    if not shamanOffense.holdsDollOfTarget() then
        return "no doll on this target (soulrend works through the doll and has no cooldown to wait for)"
    end
    return "no manaleech/confusion/shyness/paranoia/dementia on the target"
end
-- Why the group's regular curse + priority invoke was refused.
local function priorityInvokeWhy()
    return string.format("no priority invoke ready (soulrend: %s; coagulation: %s; bloodlet never counts)",
        soulrendPriorityWhy(), coagWhy())
end

-- Why relapse (PRIORITY 1 of lock and bleed) was refused.
local function relapseWhy()
    if tBals and tBals.tree then return "the target's tree is up: they would tree it off" end
    if ataxiaTemp and ataxiaTemp.relapse then return "on cooldown" end
    return "syvis is not bound"
end
-- Why swiftcurse was refused (curseCharge, and the lock cycle's own rules).
local function swiftWhy(cycle)
    local c = curseCharge or 0
    if cycle and not shamanOffense.state.jinxUsedThisCycle then return "no jinx yet this cycle (no swiftcurse as opener)" end
    if cycle and shamanOffense.state.swiftFired then return "one swiftcurse per cycle: already fired" end
    return string.format("%s curse charge(s): swiftcurse wants 2", tostring(c))
end
local function jinxWhy(primary, secondary)
    if not (ataxiaTemp and ataxiaTemp.canJinx) then return "not charged (a regular curse charges it)" end
    if not primary then return "no curse to send" end
    return string.format("no second curse on %s's cure channel", tostring(primary))
end

-- The pick, after the send: the delivery skips are already in the frame, then the buffered
-- curse refusals (minus the curses this round sends).
local function pickBody()
    local W = ataxiaWhy
    local act = why.act or "?"
    for i = 1, why.n do
        local name = why.buf[2 * i - 1]
        if not (" " .. act .. " "):find(" " .. name .. " ", 1, true) then W.skip(name, "%s", why.buf[2 * i]) end
    end
    W.pick(act, "%s: %s; %s", whyHead(), strategyWhy(), tostring(why.actWhy))
end

local function reboundWhy()
    local rh = reboundHold
    local lost = rh and rh.state and rh.state.reboundLostAt
    local rec = rh and rh.config and rh.config.REBOUND_RECOVERY
    if lost and rec and getEpoch then
        return string.format("rebound hold: our rebounding returns in about %.1f s, the round replays then",
            rec - (getEpoch() - lost))
    end
    return "rebound hold: the round waits for our rebounding and replays then"
end
local function reboundBody() holdBody("%s", reboundWhy()) end

-- =============================================================================
-- SECTION 3: V3-AWARE HELPERS
-- =============================================================================

-- Affliction check routing: V3 → V2 → V1
function shamanOffense.hasAff(aff)
    if affConfigV3 and affConfigV3.enabled and haveAffV3 then
        return haveAffV3(aff)
    end
    -- V1 fallback (haveAff routes V3→V1 when available)
    if haveAff then
        return haveAff(aff)
    end
    return tAffs and tAffs[aff] or false
end

-- Lock detection
function shamanOffense.checkLock()
    local soft = shamanOffense.hasAff("asthma") and shamanOffense.hasAff("anorexia") and shamanOffense.hasAff("slickness")
    local hard = soft and shamanOffense.hasAff("impatience")
    local true_ = hard and shamanOffense.hasAff("paralysis")
    return soft, hard, true_
end

-- Echo helpers
function shamanOffense.echo(text)
    cecho("\n<orange_red>[Shaman]<reset> " .. text)
end

function shamanOffense.decho(text)
    if shamanOffense.config.debug then
        shamanOffense.echo(text)
    end
end

-- =============================================================================
-- SECTION 4: STRATEGY COMPUTATION
-- =============================================================================

function shamanOffense.computeStrategy()
    local mode = shamanOffense.state.mode
    local soft, hard, truelock = shamanOffense.checkLock()

    if mode == "group" then
        if truelock then
            -- Check class-specific lock aff
            local classAff = getLockingAffliction and getLockingAffliction() or nil
            if classAff and not shamanOffense.hasAff(classAff) then
                shamanOffense.state.strategy = "classlock"
            else
                shamanOffense.state.strategy = "finish"
            end
        else
            shamanOffense.state.strategy = "group"
        end

    elseif mode == "lock" then
        if truelock then
            local classAff = getLockingAffliction and getLockingAffliction() or nil
            if classAff and not shamanOffense.hasAff(classAff) then
                shamanOffense.state.strategy = "classlock"
            else
                shamanOffense.state.strategy = "finish"
            end
        else
            shamanOffense.state.strategy = "lock"
        end

    elseif mode == "bleed" then
        if truelock then
            local classAff = getLockingAffliction and getLockingAffliction() or nil
            if classAff and not shamanOffense.hasAff(classAff) then
                shamanOffense.state.strategy = "classlock"
            else
                shamanOffense.state.strategy = "finish"
            end
        else
            shamanOffense.state.strategy = "bleed"
        end

    elseif mode == "damage" then
        shamanOffense.state.strategy = "damage"

    elseif mode == "tzantza" then
        local tzCount = getTzantzaAffs and getTzantzaAffs() or 0
        if tzCount >= 6 then
            shamanOffense.state.strategy = "tzantza_execute"
        else
            shamanOffense.state.strategy = "tzantza_build"
        end
    end
end

-- =============================================================================
-- SECTION 5: CURSE SELECTION
-- =============================================================================

--[[
    Select curses for group mode.
    Returns: primary (string), secondary (string or nil), primaryAff (string or nil)

    For jinx pairing: prefer secondary on SAME cure path + same cure channel.
    E.g. asthma(kelp) + clumsy(kelp) = two kelp affs, target can only cure one per balance.
    Manaleech gated behind asthma (smoke-cured, useless without asthma).
]]--
function shamanOffense.selectGroupCurses()
    local primary, secondary = nil, nil
    local primaryCure = nil
    local hasAsthma = shamanOffense.hasAff("asthma")

    -- Build effective priority list with conditional entries
    -- Order: impatience > [anorexia if gate met] > asthma > paralysis > clumsiness > weariness > classlock > rest
    local effectivePriority = {}

    for _, entry in ipairs(GROUP_PRIORITY) do
        -- After impatience, conditionally insert anorexia
        if entry.aff == "asthma" then
            -- Anorexia gate: only prioritize when asthma + slickness + impatience all present
            if hasAsthma and shamanOffense.hasAff("slickness")
               and shamanOffense.hasAff("impatience") then
                table.insert(effectivePriority, {aff = "anorexia", curse = "anorexia", cure = "kelp"})
            end
        end

        -- After weariness, insert class lock aff dynamically
        -- getLockingAffliction() returns curse name string, getLockingAffliction("name") returns aff name
        if entry.aff == "weariness" then
            local classCurse = getLockingAffliction and getLockingAffliction() or nil
            local classAffName = getLockingAffliction and getLockingAffliction("name") or nil
            if classCurse and classAffName then
                table.insert(effectivePriority, {aff = classAffName, curse = classCurse, cure = "class"})
            end
        end

        -- Skip anorexia (handled conditionally above) and manaleech without asthma
        if entry.aff == "anorexia" then
            if whyLive() and not (hasAsthma and shamanOffense.hasAff("slickness") and shamanOffense.hasAff("impatience")) then cAnorexiaGate() end
            -- already handled above
        elseif entry.aff == "manaleech" and not hasAsthma then
            cManaleechGate()
            -- skip manaleech unless asthma present (smoke-cured, smoked off without asthma)
        else
            table.insert(effectivePriority, entry)
        end
    end

    -- Scan effective priority for primary
    local primaryAff = nil
    for _, entry in ipairs(effectivePriority) do
        if not shamanOffense.hasAff(entry.aff) then
            primary = entry.curse
            primaryCure = entry.cure
            primaryAff = entry.aff
            break
        end
        cPassed(entry)
    end

    -- For jinx secondary: prefer SAME cure path + same cure channel
    if ataxiaTemp and ataxiaTemp.canJinx and primary then
        local primaryIsFocus = FOCUS_CURABLE[primaryAff]
        -- First pass: same cure path AND same cure channel (no herb+focus cross-channel)
        for _, entry in ipairs(effectivePriority) do
            if not shamanOffense.hasAff(entry.aff) and entry.curse ~= primary and entry.cure == primaryCure then
                local entryIsFocus = FOCUS_CURABLE[entry.aff]
                if (primaryIsFocus and entryIsFocus) or (not primaryIsFocus and not entryIsFocus) then
                    secondary = entry.curse
                    why.pass = "same cure, same channel"
                    break
                end
            end
        end
        -- Fallback: any cure path but same cure channel (no herb+focus cross-channel)
        if not secondary then
            for _, entry in ipairs(effectivePriority) do
                if not shamanOffense.hasAff(entry.aff) and entry.curse ~= primary then
                    local entryIsFocus = FOCUS_CURABLE[entry.aff]
                    if (primaryIsFocus and entryIsFocus) or (not primaryIsFocus and not entryIsFocus) then
                        secondary = entry.curse
                        why.pass = "any cure, same channel"
                        break
                    end
                end
            end
        end
    end

    return primary, secondary, primaryAff
end

--[[
    Select curse + relapse target when relapse is off cooldown.
    Returns: curseName (string), relapseTarget (string)

    Paralysis is the #1 relapse target because:
    - Highest priority cure (target eats bloodroot immediately → relapse fires fast)
    - Lock piece (needed for truelock)
    - Bloodroot exclusive (easy to track, no cure competition)
]]--
function shamanOffense.selectRelapseCurse()
    -- If target doesn't have paralysis: curse it + relapse it
    -- relapseTarget uses AFF name ("paralysis") to match entry.aff in selectLockCurses skip
    if not shamanOffense.hasAff("paralysis") then
        return "paralyse", "paralysis"
    end

    -- Target HAS paralysis: curse next missing lock aff + relapse paralysis
    local primary = nil
    for _, entry in ipairs(GROUP_PRIORITY) do
        if not shamanOffense.hasAff(entry.aff) then
            primary = entry.curse
            break
        end
    end
    primary = primary or "plague"

    -- Relapse their existing paralysis (they WILL cure it, then it comes back)
    return primary, "paralysis"
end

-- Bleed variant: uses BLEED_PRIORITY instead of GROUP_PRIORITY for the curse
function shamanOffense.selectRelapseBleedCurse()
    -- If target doesn't have paralysis: curse it + relapse it
    -- relapseTarget uses AFF name ("paralysis") to match entry.aff in selectBleedCurses skip
    if not shamanOffense.hasAff("paralysis") then
        return "paralyse", "paralysis"
    end

    -- Target HAS paralysis: curse next missing bleed-priority aff + relapse paralysis
    local primary = nil
    for _, entry in ipairs(BLEED_PRIORITY) do
        if not shamanOffense.hasAff(entry.aff) then
            primary = entry.curse
            break
        end
    end
    primary = primary or "plague"

    return primary, "paralysis"
end

-- Select curses for bleed mode: paralysis first, no haemophilia (bloodlet handles it)
-- Skips relapseTarget aff (it's coming back via relapse, don't waste a slot)
-- Anorexia gated: only when target has impatience + asthma + slickness
-- Manaleech gated: only when target has asthma (smoke-cured, useless without asthma)
-- Jinx secondary prefers SAME cure path + same cure channel (kelp stacking, no herb+focus)
function shamanOffense.selectBleedCurses()
    local primary, secondary = nil, nil
    local primaryCure = nil
    local primaryAff = nil
    local skipAff = shamanOffense.state.relapseTarget
    -- Anorexia gate: only deliver when imp + asthma + slickness all present
    local anoGate = shamanOffense.hasAff("impatience") and shamanOffense.hasAff("asthma")
                    and shamanOffense.hasAff("slickness")
    local hasAsthma = shamanOffense.hasAff("asthma")

    -- Find primary
    for _, entry in ipairs(BLEED_PRIORITY) do
        if entry.aff == "anorexia" and not anoGate then
            -- skip anorexia unless gate met
            cAnorexiaGate()
        elseif entry.aff == "manaleech" and not hasAsthma then
            -- skip manaleech unless asthma present (smoke-cured, smoked off without asthma)
            cManaleechGate()
        elseif not shamanOffense.hasAff(entry.aff) and entry.aff ~= skipAff then
            primary = entry.curse
            primaryCure = entry.cure
            primaryAff = entry.aff
            break
        else
            cPassed(entry, skipAff)
        end
    end

    -- For jinx secondary: prefer SAME cure path + same cure channel
    if ataxiaTemp and ataxiaTemp.canJinx and primary then
        local primaryIsFocus = FOCUS_CURABLE[primaryAff]
        -- First pass: same cure path AND same cure channel (no herb+focus cross-channel)
        for _, entry in ipairs(BLEED_PRIORITY) do
            if entry.aff == "anorexia" and not anoGate then
                -- skip
            elseif entry.aff == "manaleech" and not hasAsthma then
                -- skip
            elseif not shamanOffense.hasAff(entry.aff) and entry.curse ~= primary
               and entry.aff ~= skipAff and entry.cure == primaryCure then
                local entryIsFocus = FOCUS_CURABLE[entry.aff]
                if (primaryIsFocus and entryIsFocus) or (not primaryIsFocus and not entryIsFocus) then
                    secondary = entry.curse
                    why.pass = "same cure, same channel"
                    break
                end
            end
        end
        -- Fallback: any cure path but same cure channel (no herb+focus cross-channel)
        if not secondary then
            for _, entry in ipairs(BLEED_PRIORITY) do
                if entry.aff == "anorexia" and not anoGate then
                    -- skip
                elseif entry.aff == "manaleech" and not hasAsthma then
                    -- skip
                elseif not shamanOffense.hasAff(entry.aff) and entry.curse ~= primary and entry.aff ~= skipAff then
                    local entryIsFocus = FOCUS_CURABLE[entry.aff]
                    if (primaryIsFocus and entryIsFocus) or (not primaryIsFocus and not entryIsFocus) then
                        secondary = entry.curse
                        why.pass = "any cure, same channel"
                        break
                    end
                end
            end
        end
    end

    return primary, secondary, primaryAff
end

-- Lock curse selection: paralysis first, no haemophilia (bloodlet handles it)
-- Skips relapseTarget aff (it's coming back via relapse, don't waste a slot)
-- Anorexia gated: only when target has impatience + asthma + slickness
-- Manaleech gated: only when target has asthma (smoke-cured, useless without asthma)
-- Jinx secondary prefers SAME cure path + same cure channel (kelp stacking, no herb+focus)
function shamanOffense.selectLockCurses()
    local primary, secondary = nil, nil
    local primaryCure = nil
    local primaryAff = nil
    local skipAff = shamanOffense.state.relapseTarget  -- aff that's pending relapse
    -- Anorexia gate: only deliver when imp + asthma + slickness all present
    local anoGate = shamanOffense.hasAff("impatience") and shamanOffense.hasAff("asthma")
                    and shamanOffense.hasAff("slickness")
    local hasAsthma = shamanOffense.hasAff("asthma")

    -- Find primary
    for _, entry in ipairs(LOCK_PRIORITY) do
        if entry.aff == "anorexia" and not anoGate then
            -- skip anorexia unless gate met
            cAnorexiaGate()
        elseif entry.aff == "manaleech" and not hasAsthma then
            -- skip manaleech unless asthma present (smoke-cured, smoked off without asthma)
            cManaleechGate()
        elseif not shamanOffense.hasAff(entry.aff) and entry.aff ~= skipAff then
            primary = entry.curse
            primaryCure = entry.cure
            primaryAff = entry.aff
            break
        else
            cPassed(entry, skipAff)
        end
    end

    -- For jinx secondary: prefer SAME cure path + same cure channel
    if ataxiaTemp and ataxiaTemp.canJinx and primary then
        local primaryIsFocus = FOCUS_CURABLE[primaryAff]
        -- First pass: same cure path AND same cure channel (no herb+focus cross-channel)
        for _, entry in ipairs(LOCK_PRIORITY) do
            if entry.aff == "anorexia" and not anoGate then
                -- skip
            elseif entry.aff == "manaleech" and not hasAsthma then
                -- skip
            elseif not shamanOffense.hasAff(entry.aff) and entry.curse ~= primary
               and entry.aff ~= skipAff and entry.cure == primaryCure then
                local entryIsFocus = FOCUS_CURABLE[entry.aff]
                if (primaryIsFocus and entryIsFocus) or (not primaryIsFocus and not entryIsFocus) then
                    secondary = entry.curse
                    why.pass = "same cure, same channel"
                    break
                end
            end
        end
        -- Fallback: any cure path but same cure channel (no herb+focus cross-channel)
        if not secondary then
            for _, entry in ipairs(LOCK_PRIORITY) do
                if entry.aff == "anorexia" and not anoGate then
                    -- skip
                elseif entry.aff == "manaleech" and not hasAsthma then
                    -- skip
                elseif not shamanOffense.hasAff(entry.aff) and entry.curse ~= primary and entry.aff ~= skipAff then
                    local entryIsFocus = FOCUS_CURABLE[entry.aff]
                    if (primaryIsFocus and entryIsFocus) or (not primaryIsFocus and not entryIsFocus) then
                        secondary = entry.curse
                        why.pass = "any cure, same channel"
                        break
                    end
                end
            end
        end
    end

    return primary, secondary, primaryAff
end

-- =============================================================================
-- SECTION 6: INVOKE SELECTION
-- =============================================================================

-- Coagulation affliction priority: pick the most useful aff to give the target
-- Slickness if they have asthma (can't smoke to cure it), else first missing from list
local COAGULATION_PRIORITY = {
    "impatience", "paralysis", "asthma", "slickness", "anorexia", "weariness", "lethargy", "clumsiness"
}


function shamanOffense.selectCoagulationAff(skipAff)
    -- Slickness first if they have asthma (can't smoke to cure slickness)
    if shamanOffense.hasAff("asthma") and not shamanOffense.hasAff("slickness") and skipAff ~= "slickness" then
        return "slickness"
    end
    -- Else first missing from priority list (skip the aff being delivered by the curse)
    for _, aff in ipairs(COAGULATION_PRIORITY) do
        if aff ~= skipAff and not shamanOffense.hasAff(aff) then
            return aff
        end
    end
    return "slickness"  -- fallback
end

-- Soulrend mental aff gate: target must have one of these
local SOULREND_GATE_AFFS = {"manaleech", "confusion", "shyness", "paranoia", "dementia"}

function shamanOffense.canSoulrend()
    if not (shaman and shaman.spiritisbound and shaman.spiritisbound("maligus")) then
        return false
    end
    for _, aff in ipairs(SOULREND_GATE_AFFS) do
        if shamanOffense.hasAff(aff) then
            return true
        end
    end
    return false
end

-- Breach + soulrend fashion burst (ANOTHER PLAYER's tip, Zax log mtfwoA4F; unconfirmed by our logs).
-- CURSE <t> BREACH is the fast curse (1.00 s BASE; ours is BASE x ataxia_eqFactor). It charges jinx and
-- carries INVOKE SOULREND. Fashions per rend rise as the target's mana falls (about 10-13 in the log).
-- Gate: maligus bound, a doll on this target (not group mode), manaleech AND asthma up (asthma keeps
-- them from smoking manaleech off). Paralysis is a bonus (blocks tree), not required.
-- A plain false is a choice: the normal curse + invoke rotation runs instead.
-- Do we hold a doll of the current target? Group mode never fashions one (buildAttack), so there it is
-- always false even when dollTarget is left over from a lock fight. canBreachRend and
-- selectPriorityInvoke share this test.
function shamanOffense.holdsDollOfTarget()
    return shamanOffense.state.mode ~= "group" and shamanOffense.state.dollTarget == target
end

function shamanOffense.canBreachRend()
    if not (shaman and shaman.spiritisbound and shaman.spiritisbound("maligus")) then
        return false
    end
    if not shamanOffense.holdsDollOfTarget() then
        return false
    end
    return shamanOffense.hasAff("manaleech") and shamanOffense.hasAff("asthma") and true or false
end

-- Coagulation ready: haemophilia up (without it bleed is not building and the BL figure may be stale),
-- off cooldown (ataxiaTemp.coagulate: set by trigger shaman/006_Coagulate, cleared by 007_Can_coagulate),
-- aspar bound, bleeding 200 or more.
local function coagulationReady()
    return shamanOffense.hasAff("haemophilia")
       and ataxiaTemp and not ataxiaTemp.coagulate
       and shaman and shaman.spiritisbound and shaman.spiritisbound("aspar")
       and (tAffs.bleed or 0) >= 200
end

--[[
    Invoke priority for curse rounds (relapse handled at buildAttack level):
    1. Soulrend — target has manaleech/confusion/shyness/paranoia/dementia + maligus bound
    2. Coagulation — bleeding >= 200 + aspar bound → smart aff selection
    3. Bloodlet — teraile bound → haemophilia + bleed
]]--
function shamanOffense.selectInvoke(primaryAff)
    -- Soulrend: mana pressure when target has mental affs
    if shamanOffense.canSoulrend() then
        return "invoke soulrend"
    end

    -- Coagulation: convert bleed → useful affliction (gate: coagulationReady)
    -- Skip the aff being cursed this round (avoid wasting coagulation on a duplicate)
    if coagulationReady() then
        local coagAff = shamanOffense.selectCoagulationAff(primaryAff)
        return "invoke coagulation " .. coagAff
    end

    -- Bloodlet: haemophilia + bleed (always available fallback)
    if ataxiaTemp and not ataxiaTemp.bloodlet
       and shaman and shaman.spiritisbound and shaman.spiritisbound("teraile") then
        return "invoke bloodlet " .. target
    end

    return nil
end

-- Bleed mode invoke: same priority but bloodlet fires more aggressively
function shamanOffense.selectBleedInvoke(primaryAff)
    -- Soulrend: mana pressure when target has mental affs
    if shamanOffense.canSoulrend() then
        return "invoke soulrend"
    end

    -- Coagulation: convert bleed → useful affliction (gate: coagulationReady)
    -- Skip the aff being cursed this round (avoid wasting coagulation on a duplicate)
    if coagulationReady() then
        local coagAff = shamanOffense.selectCoagulationAff(primaryAff)
        return "invoke coagulation " .. coagAff
    end

    -- Bloodlet: always fire when off cooldown in bleed mode
    if ataxiaTemp and not ataxiaTemp.bloodlet
       and shaman and shaman.spiritisbound and shaman.spiritisbound("teraile") then
        return "invoke bloodlet " .. target
    end

    return nil
end

--[[
    Group strategy: the invoke worth a regular curse (about 2.2 s) over a swiftcurse (about 0.8 s).
    The maintainer's rule (2026-11-29): when soulrend or coagulation is ready, the regular curse + that
    invoke goes first; it also charges jinx, and the jinx then fires. Bloodlet never counts.
    - Soulrend counts ONLY when we hold a doll of this target (holdsDollOfTarget; never in group mode
      today). It has no cooldown flag (ABADMIN #1932: "Cooldown: 2.00 seconds of balance" is its balance
      cost), so without that test it would be "ready" every round a mental affliction is up and swiftcurse
      would never run; and it works through the doll link (trigger ataxia/007_Soulrend: "the link between
      your doll and ..."), so with no doll it adds nothing.
    - Coagulation counts when coagulationReady(); its own cooldown flag (ataxiaTemp.coagulate) stops a
      repeat until the game says it is ready again.
    Unlike selectInvoke, a soulrend with no doll never hides a ready coagulation.
    Returns the invoke string, or nil.
]]--
function shamanOffense.selectPriorityInvoke(primaryAff)
    if shamanOffense.canSoulrend() and shamanOffense.holdsDollOfTarget() then
        return "invoke soulrend"
    end
    if coagulationReady() then
        return "invoke coagulation " .. shamanOffense.selectCoagulationAff(primaryAff)
    end
    return nil
end

-- =============================================================================
-- SECTION 7: ATTACK BUILDING
-- =============================================================================

function shamanOffense.buildAttack()
    local atk = combatQueue and combatQueue() or ""
    local strategy = shamanOffense.state.strategy

    -- Doll: fashion on first attack against new target, skip in group mode
    -- Doll: fashion on first attack against new target, skip in group mode
    local prefix = ""
    if shamanOffense.state.mode ~= "group" and shamanOffense.state.dollTarget ~= target then
        shamanOffense.state.dollTarget = target
        atk = atk .. "fashion doll of " .. target
        if whyLive() then setAct("fashion doll", nil, nil, "first attack on %s: the doll is fashioned, the offence starts next press", tostring(target)) end
        return atk  -- Fashion takes eq; offense starts next press
    end

    -- ==========================================
    -- CURSEWARD CHECK (always top priority)
    -- ==========================================
    if shamanOffense.hasAff("curseward") or (tAffs and tAffs.curseward) then
        setAct("curse breach", nil, nil, "the target has curseward: breach it first")
        atk = atk .. prefix .. "curse " .. target .. " breach"
        return atk
    end

    -- ==========================================
    -- FINISH STRATEGY (truelock + class aff achieved)
    -- ==========================================
    if strategy == "finish" then
        -- Party callout
        if shamanOffense.config.partyRelay and partyrelay and not (ataxia and ataxia.afflictions and ataxia.afflictions.aeon) then
            if ataxia_partyCallAllowed(target) then send("pt TRUELOCK on " .. target .. " -- EXECUTE", false) end
        end
        -- Jinx sleep for prone, or plague + mana damage
        if ataxiaTemp and ataxiaTemp.canJinx then
            setAct("jinx sleep sleep", nil, nil, "truelocked, the class affliction up: jinx sleep (prone)")
            atk = atk .. "stand;" .. prefix .. "jinx sleep sleep " .. target
        elseif shaman and shaman.spiritisbound and shaman.spiritisbound("marak") then
            dSkip("jinx sleep", "not charged (a regular curse charges it)")
            setAct("curse plague", "+soulscourge", nil, "truelocked, no jinx: plague (voyria) with mana damage")
            atk = atk .. prefix .. "curse " .. target .. " plague invoke soulscourge"
        else
            dSkip("jinx sleep", "not charged (a regular curse charges it)")
            dSkip("soulscourge", "marak is not bound")
            setAct("curse plague", nil, nil, "truelocked, no jinx: plague (voyria)")
            atk = atk .. prefix .. "curse " .. target .. " plague"
        end
        return atk
    end

    -- ==========================================
    -- CLASSLOCK STRATEGY (truelock achieved, need class aff)
    -- ==========================================
    if strategy == "classlock" then
        local classAff = getLockingAffliction and getLockingAffliction() or "weariness"

        -- Swiftcurse is fastest, use it if available
        if curseCharge and curseCharge > 1 then
            if whyLive() then setAct("swiftcurse", classAff, nil, "truelocked: the class affliction %s, swiftcurse is fastest (%s charges)", tostring(classAff), tostring(curseCharge)) end
            atk = atk .. prefix .. "swiftcurse " .. target .. " " .. classAff
        elseif ataxiaTemp and ataxiaTemp.canJinx then
            -- Jinx class aff + pressure aff (plague for voyria)
            dSkipFn("swiftcurse", swiftWhy)
            setAct("jinx", classAff, "plague", "truelocked: the class affliction %s and plague on one jinx", tostring(classAff))
            atk = atk .. "stand;" .. prefix .. "jinx " .. classAff .. " plague " .. target
        else
            if shaman and shaman.spiritisbound and shaman.spiritisbound("marak") then
                dSkipFn("swiftcurse", swiftWhy)
                dSkipFn("jinx", jinxWhy, classAff, "plague")
                setAct("curse", classAff, "+soulscourge", "truelocked: the class affliction %s, with mana damage", tostring(classAff))
                atk = atk .. prefix .. "curse " .. target .. " " .. classAff .. " invoke soulscourge"
            else
                dSkipFn("swiftcurse", swiftWhy)
                dSkipFn("jinx", jinxWhy, classAff, "plague")
                dSkip("soulscourge", "marak is not bound")
                setAct("curse", classAff, nil, "truelocked: the class affliction %s", tostring(classAff))
                atk = atk .. prefix .. "curse " .. target .. " " .. classAff
            end
        end
        return atk
    end

    -- ==========================================
    -- GROUP STRATEGY (swiftcurse-first, except a ready priority invoke and the jinx it charges)
    -- The maintainer's rule (2026-11-29): when soulrend (only with a doll of this target) or coagulation
    -- is ready, the regular curse + that invoke goes first; it charges jinx (swiftcurse does NOT), and
    -- the jinx then fires. Every other round is swiftcurse-first.
    -- Order: 1 curse + priority invoke, 2 jinx, 3 swiftcurse (charge > 1), 4 bare swiftcurse recharge
    -- (charge <= 1), 5 regular curse + any invoke (only when curseCharge is nil, as before).
    -- Jinx sits above swiftcurse, or the charge step 1 built would wait while charges remain. That also
    -- spends a charge left over from lock mode at once (before 2026-11-29 swiftcurse went first then);
    -- the same rule. No repeat: the jinx's cast line clears its charge (trigger jinx/002_Can't_Jinx), and
    -- step 1 returns only when coagulation's cooldown flag clears (shaman/007_Can_coagulate).
    -- ==========================================
    if strategy == "group" then
        local primary, secondary, primaryAff = shamanOffense.selectGroupCurses()

        -- If all tracked affs are present, deliver class lock aff or pressure
        if not primary then
            local classAff = getLockingAffliction and getLockingAffliction() or "weariness"
            if not shamanOffense.hasAff(classAff) then
                primary = classAff
                primaryAff = classAff
            else
                primary = "plague"
                primaryAff = nil
            end
        end

        -- ===== PRIORITY 1: REGULAR CURSE + PRIORITY INVOKE (soulrend with a doll, or coagulation) =====
        -- Charges jinx, so PRIORITY 2 fires next. Bloodlet never takes this slot.
        local pinv = shamanOffense.selectPriorityInvoke(primaryAff)
        if pinv then
            local rend = pinv:find("soulrend", 1, true) ~= nil
            if rend and shamanOffense.canBreachRend() then
                setAct("curse breach", "+soulrend", nil, "maligus bound, a doll on this target, manaleech and asthma up: the breach + soulrend burst")
                return atk .. prefix .. "curse " .. target .. " breach invoke soulrend"
            end
            if not rend then dSkipFn("soulrend", soulrendPriorityWhy) end
            if whyLive() then setAct("curse", primary, pinv, "%s ready: a regular curse carries it and charges jinx; %s", rend and "soulrend" or "coagulation", curseWhy(primary, primaryAff)) end
            return atk .. prefix .. "curse " .. target .. " " .. primary .. " " .. pinv
        end
        dSkipFn("priority invoke", priorityInvokeWhy)

        -- ===== PRIORITY 2: JINX (charged by a regular curse, not swiftcurse) =====
        if ataxiaTemp and ataxiaTemp.canJinx and primary and secondary then
            if whyLive() then setAct("jinx", primary, secondary, "charged; %s; partner %s (%s)", curseWhy(primary, primaryAff), tostring(secondary), tostring(why.pass)) end
            atk = atk .. "stand;" .. prefix .. "jinx " .. primary .. " " .. secondary .. " " .. target
            return atk
        end
        dSkipFn("jinx", jinxWhy, primary, secondary)

        -- ===== PRIORITY 3: SWIFTCURSE (0.8s, speed is king in group) =====
        if curseCharge and curseCharge > 1 then
            if whyLive() then setAct("swiftcurse", primary, nil, "swiftcurse in group (%s charges); %s", tostring(curseCharge), curseWhy(primary, primaryAff)) end
            atk = atk .. prefix .. "swiftcurse " .. target .. " " .. primary
            return atk
        end
        dSkipFn("swiftcurse", swiftWhy)

        -- ===== PRIORITY 4: SWIFTCURSE RECHARGE =====
        if curseCharge and curseCharge <= 1 then
            if whyLive() then setAct("swiftcurse (recharge)", nil, nil, "%s curse charge(s): a bare swiftcurse recharges", tostring(curseCharge)) end
            atk = atk .. prefix .. "swiftcurse"
            return atk
        end

        -- ===== PRIORITY 5: REGULAR CURSE + INVOKE (curseCharge unknown; also charges jinx) =====
        -- No breach + soulrend here: canBreachRend implies a doll-held soulrend, which PRIORITY 1 took.
        local invoke = shamanOffense.selectInvoke(primaryAff)
        dSkipFn("breach rend", breachRendWhy)
        invokeSkips(invoke)
        if invoke then
            if whyLive() then setAct("curse", primary, invoke, "%s; %s", curseWhy(primary, primaryAff), tostring(invoke)) end
            atk = atk .. prefix .. "curse " .. target .. " " .. primary .. " " .. invoke
        else
            if whyLive() then setAct("curse", primary, nil, "%s; no invoke ready", curseWhy(primary, primaryAff)) end
            atk = atk .. prefix .. "curse " .. target .. " " .. primary
        end
        return atk
    end

    -- ==========================================
    -- LOCK STRATEGY (cooldown-driven curse → jinx → swift rotation)
    -- Cycle: curse+relapse(2.2s) → jinx(2.3s) → swiftcurse(0.8s) → curse+invoke(2.2s) → jinx → swift → ...
    -- Each regular curse charges jinx AND carries an invoke bonus.
    -- Swiftcurse is a 0.8s filler for +1 aff between jinx and regular curse.
    -- Skip relapse when target has tree (too slow, tree cures it off).
    -- ==========================================
    if strategy == "lock" then
        local primary, secondary, primaryAff = shamanOffense.selectLockCurses()

        -- If all tracked affs are present, deliver class lock aff or pressure
        if not primary then
            local classAff = getLockingAffliction and getLockingAffliction() or "weariness"
            if not shamanOffense.hasAff(classAff) then
                primary = classAff
                primaryAff = classAff
            else
                primary = "plague"
                primaryAff = nil
            end
        end

        -- ===== PRIORITY 1: CURSE + INVOKE RELAPSE (only when tree is down) =====
        -- Forces target to cure the aff TWICE + charges jinx for next balance
        -- Skip if target has tree — relapse is wasted, they just tree it off
        if not (tBals and tBals.tree)
           and ataxiaTemp and not ataxiaTemp.relapse
           and shaman and shaman.spiritisbound and shaman.spiritisbound("syvis") then
            local curseName, relapseAff = shamanOffense.selectRelapseCurse()
            shamanOffense.state.relapseTarget = relapseAff  -- AFF name ("paralysis") for skip matching
            shamanOffense.state.swiftFired = false  -- New curse cycle
            shamanOffense.state.jinxUsedThisCycle = false  -- New cycle starts
            if whyLive() then setAct("curse", curseName, "+relapse", "tree down, relapse ready, syvis bound: relapse %s (they cure it twice); %s", tostring(relapseAff), curseName == "paralyse" and "paralysis is missing" or "paralysis is up, the next missing piece") end
            atk = atk .. prefix .. "curse " .. target .. " " .. curseName .. " invoke relapse " .. relapseAff
            return atk
        end

        dSkipFn("relapse", relapseWhy)
        -- Clear relapse target once relapse has fired (on CD = it already reapplied the aff)
        if ataxiaTemp and ataxiaTemp.relapse then
            shamanOffense.state.relapseTarget = nil
        end

        -- ===== PRIORITY 2: JINX (consume charge from curse, 2 affs) =====
        if ataxiaTemp and ataxiaTemp.canJinx and primary and secondary then
            shamanOffense.state.jinxUsedThisCycle = true  -- Jinx consumed, swiftcurse now eligible
            if whyLive() then setAct("jinx", primary, secondary, "charged; %s; partner %s (%s)", curseWhy(primary, primaryAff), tostring(secondary), tostring(why.pass)) end
            atk = atk .. "stand;" .. prefix .. "jinx " .. primary .. " " .. secondary .. " " .. target
            return atk
        end

        dSkipFn("jinx", jinxWhy, primary, secondary)
        -- ===== PRIORITY 3: SWIFTCURSE (0.8s filler between jinx and regular curse) =====
        -- Only fires AFTER jinx consumed this cycle (prevents wasting 0.8s as opener)
        -- One swiftcurse per cycle: fires after jinx, before next regular curse
        if shamanOffense.state.jinxUsedThisCycle
           and curseCharge and curseCharge > 1
           and not shamanOffense.state.swiftFired then
            shamanOffense.state.swiftFired = true
            if whyLive() then setAct("swiftcurse", primary, nil, "the filler after this cycle's jinx (%s charges); %s", tostring(curseCharge), curseWhy(primary, primaryAff)) end
            atk = atk .. prefix .. "swiftcurse " .. target .. " " .. primary
            return atk
        end

        dSkipFn("swiftcurse", swiftWhy, true)
        -- ===== PRIORITY 4: CURSE + OTHER INVOKE (charges jinx for next balance) =====
        -- Keeps the curse → jinx cycle going while relapse is on CD
        shamanOffense.state.swiftFired = false  -- New curse cycle
        shamanOffense.state.jinxUsedThisCycle = false  -- New cycle starts
        if shamanOffense.canBreachRend() then
            setAct("curse breach", "+soulrend", nil, "maligus bound, a doll on this target, manaleech and asthma up: the breach + soulrend burst")
            return atk .. prefix .. "curse " .. target .. " breach invoke soulrend"
        end
        local invoke = shamanOffense.selectInvoke(primaryAff)
        dSkipFn("breach rend", breachRendWhy)
        invokeSkips(invoke)
        if invoke then
            if whyLive() then setAct("curse", primary, invoke, "%s; %s", curseWhy(primary, primaryAff), tostring(invoke)) end
            atk = atk .. prefix .. "curse " .. target .. " " .. primary .. " " .. invoke
        else
            if whyLive() then setAct("curse", primary, nil, "%s; no invoke ready", curseWhy(primary, primaryAff)) end
            atk = atk .. prefix .. "curse " .. target .. " " .. primary
        end
        return atk
    end

    -- ==========================================
    -- BLEED STRATEGY (cooldown-driven, haemophilia + lock, bleeds via teraile)
    -- ==========================================
    if strategy == "bleed" then
        local primary, secondary, primaryAff = shamanOffense.selectBleedCurses()

        -- If all tracked affs present, deliver class lock aff or pressure
        if not primary then
            local classAff = getLockingAffliction and getLockingAffliction() or "weariness"
            if not shamanOffense.hasAff(classAff) then
                primary = classAff
                primaryAff = classAff
            else
                primary = "plague"
                primaryAff = nil
            end
        end

        -- PRIORITY 1: CURSE + INVOKE RELAPSE (only when tree is down)
        -- Skip if target has tree — relapse is wasted, they just tree it off
        if not (tBals and tBals.tree)
           and ataxiaTemp and not ataxiaTemp.relapse
           and shaman and shaman.spiritisbound and shaman.spiritisbound("syvis") then
            local curseName, relapseAff = shamanOffense.selectRelapseBleedCurse()
            shamanOffense.state.relapseTarget = relapseAff  -- AFF name ("paralysis") for skip matching
            shamanOffense.state.swiftFired = false  -- New curse cycle
            shamanOffense.state.jinxUsedThisCycle = false  -- New cycle starts
            if whyLive() then setAct("curse", curseName, "+relapse", "tree down, relapse ready, syvis bound: relapse %s (they cure it twice); %s", tostring(relapseAff), curseName == "paralyse" and "paralysis is missing" or "paralysis is up, the next missing piece") end
            atk = atk .. prefix .. "curse " .. target .. " " .. curseName .. " invoke relapse " .. relapseAff
            return atk
        end

        dSkipFn("relapse", relapseWhy)
        -- Clear relapse target once relapse has fired (on CD = it already reapplied the aff)
        if ataxiaTemp and ataxiaTemp.relapse then
            shamanOffense.state.relapseTarget = nil
        end

        -- PRIORITY 2: JINX (consume charge from curse, 2 affs)
        if ataxiaTemp and ataxiaTemp.canJinx and primary and secondary then
            shamanOffense.state.jinxUsedThisCycle = true  -- Jinx consumed, swiftcurse now eligible
            if whyLive() then setAct("jinx", primary, secondary, "charged; %s; partner %s (%s)", curseWhy(primary, primaryAff), tostring(secondary), tostring(why.pass)) end
            atk = atk .. "stand;" .. prefix .. "jinx " .. primary .. " " .. secondary .. " " .. target
            return atk
        end

        dSkipFn("jinx", jinxWhy, primary, secondary)
        -- PRIORITY 3: SWIFTCURSE (0.8s filler between jinx and regular curse)
        -- Only fires AFTER jinx consumed this cycle (prevents wasting 0.8s as opener)
        if shamanOffense.state.jinxUsedThisCycle
           and curseCharge and curseCharge > 1
           and not shamanOffense.state.swiftFired then
            shamanOffense.state.swiftFired = true
            if whyLive() then setAct("swiftcurse", primary, nil, "the filler after this cycle's jinx (%s charges); %s", tostring(curseCharge), curseWhy(primary, primaryAff)) end
            atk = atk .. prefix .. "swiftcurse " .. target .. " " .. primary
            return atk
        end

        dSkipFn("swiftcurse", swiftWhy, true)
        -- ===== PRIORITY 4: CURSE + BLEED INVOKE (charges jinx for next balance) =====
        -- Keeps the curse → jinx cycle going while relapse is on CD
        -- Bloodlet fires aggressively here (haemo + bleed pressure)
        shamanOffense.state.swiftFired = false  -- New curse cycle
        shamanOffense.state.jinxUsedThisCycle = false  -- New cycle starts
        if shamanOffense.canBreachRend() then
            setAct("curse breach", "+soulrend", nil, "maligus bound, a doll on this target, manaleech and asthma up: the breach + soulrend burst")
            return atk .. prefix .. "curse " .. target .. " breach invoke soulrend"
        end
        local invoke = shamanOffense.selectBleedInvoke(primaryAff)
        dSkipFn("breach rend", breachRendWhy)
        invokeSkips(invoke)
        if invoke then
            if whyLive() then setAct("curse", primary, invoke, "%s; %s", curseWhy(primary, primaryAff), tostring(invoke)) end
            atk = atk .. prefix .. "curse " .. target .. " " .. primary .. " " .. invoke
        else
            if whyLive() then setAct("curse", primary, nil, "%s; no invoke ready", curseWhy(primary, primaryAff)) end
            atk = atk .. prefix .. "curse " .. target .. " " .. primary
        end
        return atk
    end

    -- ==========================================
    -- DAMAGE STRATEGY
    -- ==========================================
    if strategy == "damage" then
        -- Focus: haemophilia → bloodlet → bleed → coagulate → slickness
        if not shamanOffense.hasAff("haemophilia") then
            if curseCharge and curseCharge > 1 then
                if whyLive() then setAct("swiftcurse", "haemophilia", nil, "damage: haemophilia is missing (%d%%), %s charges", whyPct("haemophilia"), tostring(curseCharge)) end
                atk = atk .. prefix .. "swiftcurse " .. target .. " haemophilia"
            else
                dSkipFn("swiftcurse", swiftWhy)
                if whyLive() then setAct("curse", "haemophilia", nil, "damage: haemophilia is missing (%d%%)", whyPct("haemophilia")) end
                atk = atk .. prefix .. "curse " .. target .. " haemophilia"
            end
        elseif ataxiaTemp and not ataxiaTemp.bloodlet
               and shaman and shaman.spiritisbound and shaman.spiritisbound("teraile") then
            if whyLive() then dSkip("haemophilia", "the target has it (%d%%)", whyPct("haemophilia")) end
            setAct("curse asthma", "+bloodlet", nil, "damage: haemophilia up, bloodlet ready (teraile bound)")
            atk = atk .. prefix .. "curse " .. target .. " asthma invoke bloodlet " .. target
        elseif ataxiaTemp and not ataxiaTemp.coagulate
               and shaman and shaman.spiritisbound and shaman.spiritisbound("aspar")
               and (tAffs.bleed or 0) >= 200 then
            if whyLive() then dSkip("haemophilia", "the target has it (%d%%)", whyPct("haemophilia")) end
            dSkip("bloodlet", "on cooldown or teraile not bound")
            if whyLive() then setAct("curse anorexia", "+coagulation", nil, "damage: bleeding %s (200 or more), aspar bound: coagulation gives slickness", tostring(tAffs.bleed)) end
            atk = atk .. prefix .. "curse " .. target .. " anorexia invoke coagulation slickness"
        else
            -- Pressure curse with mana damage
            if whyLive() then dSkip("haemophilia", "the target has it (%d%%)", whyPct("haemophilia")) end
            dSkip("bloodlet", "on cooldown or teraile not bound")
            if whyLive() then dSkip("coagulation", "on cooldown, aspar not bound, or bleeding %s under 200", tostring(tAffs.bleed)) end
            local primary = shamanOffense.selectGroupCurses()
            primary = primary or "asthma"
            if curseCharge and curseCharge > 1 then
                if whyLive() then setAct("swiftcurse", primary, nil, "damage pressure (%s charges)", tostring(curseCharge)) end
                atk = atk .. prefix .. "swiftcurse " .. target .. " " .. primary
            elseif shaman and shaman.spiritisbound and shaman.spiritisbound("marak") then
                dSkipFn("swiftcurse", swiftWhy)
                setAct("curse", primary, "+soulscourge", "damage pressure with mana damage (marak bound)")
                atk = atk .. prefix .. "curse " .. target .. " " .. primary .. " invoke soulscourge"
            else
                dSkipFn("swiftcurse", swiftWhy)
                dSkip("soulscourge", "marak is not bound")
                setAct("curse", primary, nil, "damage pressure")
                atk = atk .. prefix .. "curse " .. target .. " " .. primary
            end
        end
        return atk
    end

    -- ==========================================
    -- TZANTZA STRATEGIES
    -- ==========================================
    if strategy == "tzantza_execute" then
        if ataxiaTemp and ataxiaTemp.canJinx then
            setAct("jinx amnesia tzantza", nil, nil, "6 or more tzantza afflictions and jinx charged: execute")
            atk = atk .. "stand;" .. prefix .. "jinx amnesia tzantza " .. target
        elseif curseCharge and curseCharge > 1 then
            dSkip("jinx", "not charged (a regular curse charges it)")
            if whyLive() then setAct("swiftcurse tzantza", nil, nil, "execute, no jinx (%s charges)", tostring(curseCharge)) end
            atk = atk .. prefix .. "swiftcurse " .. target .. " tzantza"
        else
            if shaman and shaman.spiritisbound and shaman.spiritisbound("marak") then
                dSkip("jinx", "not charged (a regular curse charges it)")
                dSkipFn("swiftcurse", swiftWhy)
                setAct("curse tzantza", "+soulscourge", nil, "execute, no jinx or swiftcurse: tzantza with soulscourge and vodun bind")
                atk = atk .. prefix .. "curse " .. target .. " tzantza invoke soulscourge vodun bind"
            else
                dSkip("jinx", "not charged (a regular curse charges it)")
                dSkipFn("swiftcurse", swiftWhy)
                dSkip("soulscourge", "marak is not bound")
                setAct("curse tzantza", nil, nil, "execute, no jinx or swiftcurse")
                atk = atk .. prefix .. "curse " .. target .. " tzantza"
            end
        end
        return atk
    end

    if strategy == "tzantza_build" then
        local primary, secondary = shamanOffense.selectGroupCurses()
        primary = primary or "stupid"

        if curseCharge and curseCharge > 1 then
            if whyLive() then setAct("swiftcurse", primary, nil, "tzantza build (%s charges): the first missing curse", tostring(curseCharge)) end
            atk = atk .. prefix .. "swiftcurse " .. target .. " " .. primary
        elseif ataxiaTemp and ataxiaTemp.canJinx and secondary then
            dSkipFn("swiftcurse", swiftWhy)
            if whyLive() then setAct("jinx", primary, secondary, "tzantza build: partner %s (%s)", tostring(secondary), tostring(why.pass)) end
            atk = atk .. "stand;" .. prefix .. "jinx " .. primary .. " " .. secondary .. " " .. target
        else
            dSkipFn("swiftcurse", swiftWhy)
            dSkipFn("jinx", jinxWhy, primary, secondary)
            setAct("curse", primary, nil, "tzantza build: the first missing curse")
            atk = atk .. prefix .. "curse " .. target .. " " .. primary
        end
        return atk
    end

    -- Fallback
    if whyLive() then setAct("curse asthma", nil, nil, "strategy %s has no branch: the fallback", tostring(strategy)) end
    atk = atk .. prefix .. "curse " .. target .. " asthma"
    return atk
end

-- =============================================================================
-- SECTION 8: SEND ATTACK
-- =============================================================================

function shamanOffense.sendAttack(atk)
    if not atk or atk == "" then sHold("the attack is empty: nothing to send") return end

    -- Lock break check
    if ataxia_needLockBreak and ataxia_needLockBreak() then
        sHold("we are locked: the lock-breaker runs instead (its own lockbreak record); %s is not sent", tostring(why.act))
        if ataxia_lockBreak then ataxia_lockBreak() end
        return
    end

    -- Target presence check
    if ataxia and ataxia.playersHere and not table.contains(ataxia.playersHere, target) then
        sHold("the target %s is not in the room", tostring(target))
        shamanOffense.decho("Target " .. target .. " not in room")
        return
    end

    send("queue addclear free " .. atk)
    -- The decision log: the pick, with the deliveries and curses it looked at.
    if whyLive() then pcall(pickBody) end

    -- Combat echo: mode/strategy | delivery | target affs | lock status | cooldowns
    local soft, hard, truelock = shamanOffense.checkLock()

    -- Lock status
    local lockStr = ""
    if truelock then lockStr = " <red>TRUELOCK<reset>"
    elseif hard then lockStr = " <orange>HARDLOCK<reset>"
    elseif soft then lockStr = " <yellow>SOFTLOCK<reset>"
    end

    -- Target afflictions: only show what they have
    local allAffs = {
        {aff = "impatience",  code = "IMP"},
        {aff = "asthma",      code = "AST"},
        {aff = "paralysis",   code = "PAR"},
        {aff = "anorexia",    code = "ANO"},
        {aff = "slickness",   code = "SLI"},
        {aff = "haemophilia",  code = "HAE"},
        {aff = "weariness",    code = "WEA"},
        {aff = "clumsiness",   code = "CLU"},
        {aff = "stupidity",    code = "STU"},
        {aff = "manaleech",    code = "MNL"},
        {aff = "confusion",    code = "CNF"},
        {aff = "shyness",      code = "SHY"},
        {aff = "paranoia",     code = "PRN"},
        {aff = "dementia",     code = "DEM"},
    }
    local affStr = ""
    for _, entry in ipairs(allAffs) do
        if shamanOffense.hasAff(entry.aff) then
            affStr = affStr .. "<green>" .. entry.code .. "<reset> "
        end
    end
    if affStr == "" then affStr = "<red>none<reset> " end

    -- Cooldowns (show what's ready)
    local cdStr = ""
    if ataxiaTemp then
        if not ataxiaTemp.relapse then cdStr = cdStr .. "<green>REL<reset> "
        else cdStr = cdStr .. "<red>REL<reset> " end
        if not ataxiaTemp.bloodlet then cdStr = cdStr .. "<green>BLD<reset> "
        else cdStr = cdStr .. "<red>BLD<reset> " end
        if not ataxiaTemp.coagulate then cdStr = cdStr .. "<green>COA<reset> "
        else cdStr = cdStr .. "<red>COA<reset> " end
        if ataxiaTemp.canJinx then cdStr = cdStr .. "<green>JNX<reset> "
        else cdStr = cdStr .. "<red>JNX<reset> " end
    end
    local chargeStr = "<dim_grey>SC:" .. (curseCharge or 0) .. "<reset>"
    local bleedStr = "<dim_grey>BL:" .. (tAffs.bleed or 0) .. "<reset>"
    local treeStr = (tBals and tBals.tree) and " <sienna>TREE<reset>" or ""

    -- Mode/strategy header
    cecho("\n<cyan>[SHAM]<reset> <yellow>" .. shamanOffense.state.mode .. "/" .. shamanOffense.state.strategy .. "<reset>" .. lockStr .. treeStr)
    -- Affs line
    cecho("\n<cyan>[SHAM]<reset> " .. affStr .. "| " .. cdStr .. "| " .. chargeStr .. " " .. bleedStr)
end

-- =============================================================================
-- SECTION 9: MAIN DISPATCH
-- =============================================================================

function shamanOffense.dispatch()
    -- The decision log: a `pvp` frame for a round no key opened; this round's notes start empty.
    whyOpen()
    if whyLive() then why.n, why.act, why.actWhy, why.pass = 0, nil, nil, nil end

    -- Target validation
    if not target or type(target) ~= "string" or target == "" then
        sHold("no target set")
        shamanOffense.echo("No target set")
        return
    end

    -- Aeon check
    if ataxia and ataxia.afflictions and ataxia.afflictions.aeon then sHold("we have aeon: no attack") return end

    -- Balance gate (prevent stale-state dispatch)
    if gmcp and gmcp.Char and gmcp.Char.Vitals and gmcp.Char.Vitals.bal ~= "1" then
        sHold("no balance (gmcp bal %s): the round waits", tostring(gmcp.Char.Vitals.bal))
        return
    end

    -- Rebound hold gate
    if reboundHold and reboundHold.gate(shamanOffense.dispatch) then
        if whyLive() then pcall(reboundBody) end
        return
    end

    -- One-time spirit binding warning
    if not shamanOffense.state.spiritWarningShown then
        shamanOffense.state.spiritWarningShown = true
        if shaman and shaman.spiritisbound then
            local REQUIRED_SPIRITS = {"marak", "teraile", "aspar", "syvis", "maligus"}
            local missing = {}
            for _, spirit in ipairs(REQUIRED_SPIRITS) do
                if not shaman.spiritisbound(spirit) then
                    table.insert(missing, spirit)
                end
            end
            if #missing > 0 then
                shamanOffense.echo("<red>WARNING: Missing spirit bindings: " .. table.concat(missing, ", ") .. "<reset>")
                shamanOffense.echo("Use: <white>sp create combat binds marak teraile aspar syvis maligus attunes marak teraile maligus tether anthius<reset>")
                shamanOffense.echo("Then: <white>sp combat<reset> to load it")
            end
        end
    end

    -- Initialize tracking vars to safe defaults
    curseCharge = curseCharge or 0
    ataxiaTemp = ataxiaTemp or {}
    ataxiaTemp.canJinx = ataxiaTemp.canJinx or false
    ataxiaTemp.bloodlet = ataxiaTemp.bloodlet or false
    ataxiaTemp.coagulate = ataxiaTemp.coagulate or false
    ataxiaTemp.relapse = ataxiaTemp.relapse or false
    ataxiaTemp.dollFashions = ataxiaTemp.dollFashions or 0
    tAffs = tAffs or {}
    tAffs.bleed = tAffs.bleed or 0

    -- Compute strategy based on current mode + game state
    shamanOffense.computeStrategy()

    -- Build and send attack
    local atk = shamanOffense.buildAttack()
    shamanOffense.sendAttack(atk)
end

-- =============================================================================
-- SECTION 10: MODE SETTERS & UTILITIES
-- =============================================================================

function shamanOffense.setMode(mode)
    local validModes = {group = true, lock = true, bleed = true, damage = true, tzantza = true}
    if not validModes[mode] then
        shamanOffense.echo("Invalid mode: " .. tostring(mode) .. ". Valid: group, lock, bleed, damage, tzantza")
        return
    end
    if shamanOffense.state.mode ~= mode then
        shamanOffense.state.mode = mode
        shamanOffense.echo("Mode: <green>" .. mode .. "<reset>")
    end
end

function shamanOffense.status()
    local soft, hard, truelock = shamanOffense.checkLock()

    shamanOffense.echo("=== Shaman Offense Status ===")
    shamanOffense.echo("Mode: <green>" .. (shamanOffense.state.mode or "?") .. "<reset>")
    shamanOffense.echo("Strategy: <cyan>" .. (shamanOffense.state.strategy or "?") .. "<reset>")

    -- Tracking system
    local tracking = "V1"
    if affConfigV3 and affConfigV3.enabled then tracking = "V3" end
    shamanOffense.echo("Tracking: " .. tracking)

    -- Ability status
    shamanOffense.echo("Swiftcurse: " .. (curseCharge or 0) .. " charges")
    shamanOffense.echo("Jinx: " .. ((ataxiaTemp and ataxiaTemp.canJinx) and "<green>READY" or "<red>NOT READY") .. "<reset>")
    shamanOffense.echo("Bloodlet: " .. ((ataxiaTemp and ataxiaTemp.bloodlet) and "<red>COOLDOWN" or "<green>READY") .. "<reset>")
    shamanOffense.echo("Coagulate: " .. ((ataxiaTemp and ataxiaTemp.coagulate) and "<red>COOLDOWN" or "<green>READY") .. "<reset>")
    shamanOffense.echo("Relapse: " .. ((ataxiaTemp and ataxiaTemp.relapse) and "<red>COOLDOWN" or "<green>READY") .. "<reset>")
    shamanOffense.echo("Bleed: " .. (tAffs and tAffs.bleed or 0))
    shamanOffense.echo("Doll Fashions: " .. (ataxiaTemp and ataxiaTemp.dollFashions or 0))

    -- Lock status
    local lockStr = "NONE"
    if truelock then lockStr = "<red>TRUELOCK<reset>"
    elseif hard then lockStr = "<orange>HARDLOCK<reset>"
    elseif soft then lockStr = "<yellow>SOFTLOCK<reset>"
    end
    shamanOffense.echo("Lock: " .. lockStr)

    -- Missing lock pieces
    local missing = {}
    for _, aff in ipairs(TRUELOCK_AFFS) do
        if not shamanOffense.hasAff(aff) then
            table.insert(missing, aff)
        end
    end
    if #missing > 0 then
        shamanOffense.echo("Missing: <red>" .. table.concat(missing, ", ") .. "<reset>")
    end

    -- Spirits
    if shaman and shaman.spiritisbound then
        local spirits = {}
        local COMBAT_SPIRITS = {"teraile", "aspar", "syvis", "marak", "arayan"}
        for _, spirit in ipairs(COMBAT_SPIRITS) do
            if shaman.spiritisbound(spirit) then
                table.insert(spirits, "<green>" .. spirit .. "<reset>")
            else
                table.insert(spirits, "<red>" .. spirit .. "<reset>")
            end
        end
        shamanOffense.echo("Spirits: " .. table.concat(spirits, ", "))
    end
end

function shamanOffense.reset()
    shamanOffense.state.mode = "group"
    shamanOffense.state.strategy = "group"
    shamanOffense.state.dollTarget = nil
    shamanOffense.state.relapseTarget = nil
    shamanOffense.state.swiftFired = false
    shamanOffense.state.jinxUsedThisCycle = false
    shamanOffense.state.spiritWarningShown = false
    shamanOffense.echo("State reset (group mode)")
end

-- =============================================================================
-- SECTION 11: ALIAS REGISTRATION
-- =============================================================================

-- Clean up old aliases
if shamanOffense.aliases then
    for name, id in pairs(shamanOffense.aliases) do
        if id and killAlias then
            killAlias(id)
        end
    end
end
shamanOffense.aliases = {}

if tempAlias then
    shamanOffense.aliases.shgroup = tempAlias("^shgroup$", [[
        shamanOffense.setMode("group")
        shamanOffense.dispatch()
    ]])

    shamanOffense.aliases.shlock = tempAlias("^shlock$", [[
        shamanOffense.setMode("lock")
        shamanOffense.dispatch()
    ]])

    shamanOffense.aliases.shbleed = tempAlias("^shbleed$", [[
        shamanOffense.setMode("bleed")
        shamanOffense.dispatch()
    ]])

    shamanOffense.aliases.shdmg = tempAlias("^shdmg$", [[
        shamanOffense.setMode("damage")
        shamanOffense.dispatch()
    ]])

    shamanOffense.aliases.shtz = tempAlias("^shtz$", [[
        shamanOffense.setMode("tzantza")
        shamanOffense.dispatch()
    ]])

    shamanOffense.aliases.shstatus = tempAlias("^shstatus$", [[shamanOffense.status()]])
    shamanOffense.aliases.shreset = tempAlias("^shreset$", [[shamanOffense.reset()]])


    shamanOffense.aliases.shspirits = tempAlias("^shspirits$", [[
        shamanOffense.echo("=== Recommended Combat Spirit Profile ===")
        shamanOffense.echo("Bindings (5): teraile, aspar, syvis, marak, arayan")
        shamanOffense.echo("  teraile = invoke bloodlet (haemophilia + bleed)")
        shamanOffense.echo("  aspar   = invoke coagulation (bleed -> slickness)")
        shamanOffense.echo("  syvis   = invoke relapse (aff relapses after cure)")
        shamanOffense.echo("  marak   = invoke soulscourge (mana pressure)")
        shamanOffense.echo("  maligus = invoke soulrend (adds doll fashions)")
        shamanOffense.echo("Attunements (3): marak (+constitution), teraile (bleed on curses), maligus (drain health/mana)")
        shamanOffense.echo("Tether: anthius")
        shamanOffense.echo("")
        shamanOffense.echo("To create: <white>sp create combat binds marak teraile aspar syvis maligus attunes marak teraile maligus tether anthius<reset>")
        shamanOffense.echo("To load:   <white>sp combat<reset>")
        if shaman and shaman.spiritisbound then
            local REQUIRED_SPIRITS = {"marak", "teraile", "aspar", "syvis", "maligus"}
            local bound, missing = {}, {}
            for _, spirit in ipairs(REQUIRED_SPIRITS) do
                if shaman.spiritisbound(spirit) then
                    table.insert(bound, spirit)
                else
                    table.insert(missing, spirit)
                end
            end
            shamanOffense.echo("Currently bound: " .. (#bound > 0 and "<green>" .. table.concat(bound, ", ") .. "<reset>" or "none"))
            if #missing > 0 then
                shamanOffense.echo("Missing: <red>" .. table.concat(missing, ", ") .. "<reset>")
            end
        end
    ]])
end

shamanOffense.echo("<green>Shaman Offense loaded<reset> (mode: " .. shamanOffense.state.mode .. ")")
