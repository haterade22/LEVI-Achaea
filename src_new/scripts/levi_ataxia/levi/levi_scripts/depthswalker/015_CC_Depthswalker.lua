--[[mudlet
type: script
name: CC_Depthswalker
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- DEPTHSWALKER
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--------------------------------------------------------------------------------
-- CC_Depthswalker: Unified Depthswalker Offensive System (V3 Integration)
--
-- Replaces old 001_Attack.lua (depthswalker_damageroute / depthswalker_lockroute)
-- with a single namespace-based system. Backward-compat wrappers live in
-- 014_Levi_Depthswalker.lua.
--
-- Integrates with Affliction Tracker V3 (probability-based), V2, or V1.
--
-- Kill Routes (4 modes + group):
--   1. Lock        - Instill + venom toward truelock, recklessness to block Accelerate
--   2. Damage      - Claim shadow via leach, degeneration attune/capstone, mutilate
--   3. Dictate     - Stack DW affs to lower threshold, retribution for mana sap
--   4. Madpression - Madness capstone (stun) -> Depression capstone (anorexia+masochism)
--   5. Group       - Simplified damage-focused for group fights
--
-- Each attack delivers TWO afflictions from independent pools:
--   Instill slot: 1 DW-specific aff (depression, madness, retribution, etc.)
--   Venom slot:   1 standard venom aff (curare=paralysis, kalmia=asthma, etc.)
--   With Timeloop: 2 DW affs but NO venom (trades venom for double instill)
--
-- Capstones are PER INSTILL (v4.7.365). Each Instill has its own ladder: the
-- first three applications give its three afflictions in order, the next one
-- gives THAT Instill's capstone. So "is the depression capstone ready?" is
-- "does the target carry every rung of the depression ladder?" -- never a
-- total of unrelated DW afflictions (the old `5 DW affs` rule fired capstones
-- that were not ready and missed ones that were). See INSTILL_STACKS.
--
-- Dictate threshold (AB DICTATE): 40% mana + 5% for EACH of depression,
--   madness, retribution and parasite -- those four only (v4.7.366).
-- Mutilate: a shadow held and target health <= config.mutilateHealthThreshold
--   (40), no mana condition; tested after Dictate and before Cull. AB MUTILATE
--   (kb/raw/abadmin/shadowmancy_mutilate_2400.txt) is a damage attack, not a
--   kill at a threshold: "significant health and mana damage", it consumes the
--   shadow, the target must be in the room. The 40 is OUR choice (the
--   maintainer, 2026-11-29: "Health burst"), not a game number; the size of the
--   damage is not measured.
-- The shadow is claimed by the leach CAPSTONE strike itself: there is no
--   SHADOW CLAIM command (live-tested by the auditor, v4.7.366).
--------------------------------------------------------------------------------

depthswalker = depthswalker or {}

--------------------------------------------------------------------------------
-- STATE & CONFIG
--------------------------------------------------------------------------------

depthswalker.state = {
    mode = "lock",              -- "lock", "damage", "dictate", "madpression", "group"
    haveShadow = false,         -- shadow claimed from target
    madCapAt = nil,             -- when the madness capstone landed (trigger 483)
    attunedTo = nil,            -- directive last sent to lastTarget (attuneEvery off)
    attunedAt = nil,            -- when it was sent
    distorted = false,          -- distort active in room
    partyrelay = true,          -- relay to party
    bellwortComplete = false,   -- bellwort phase done (timeloop applied), skip to finisher
    lastTarget = nil,           -- track target changes to reset state
}

depthswalker.config = {
    highConfidence = 0.7,           -- V3 threshold for high-confidence decisions
    scytheId = nil,                 -- `dwscythe <id>`; with none set ataxia_scythe() answers (misc_scripts/038)
    cullHealthThreshold = 35,       -- hp% below which to cull
    mutilateHealthThreshold = 40,   -- hp% at or below which a held shadow is mutilated (our choice, not a game number)
    debugEcho = false,              -- echo debug info per attack
    -- Seconds after the madness capstone line (trigger 483) during which
    -- MADPRESSION treats the target as stunned. UNCONFIRMED: the stun's
    -- length has never been measured.
    madStunWindow = 3,
    -- Append `assess <target>` to every attack. ASSESS is balanceless only
    -- with the HEALTH INSPECTOR trait; without it, every attack pays for it.
    -- Cull/Mutilate read the target's health (php) from these assesses.
    -- Toggle with `dwassess on|off`.
    assess = true,
    -- Re-send `shadow attune` on every attack. Free with Gattan'lier; without
    -- it ATTUNE costs ~2.2s of equilibrium (audit, Oloi capture). When false,
    -- attune is sent only when the target or the wanted directive changes, or
    -- attuneRefresh seconds have passed (a backstop: nothing confirms a
    -- non-Gattan'lier attune landed). Toggle with `dwattune on|off`.
    attuneEvery = true,
    attuneRefresh = 30,
}

-- Current attack selections (set each dispatch cycle)
depthswalker.selections = {
    instill = nil,
    venom = nil,
    attune = "degeneration",
    useTimeloop = false,
    phase = "init",       -- "shadow", "bellwort", or mode name (set by selectInstill)
}

-- Each Instill's ladder, in application order. The rung triggers (468/469/472/
-- 473/474, 479 under timeloop) apply the FIRST MISSING rung, so the stage is
-- read from the target's afflictions by the same rule -- the offense and the
-- tracker agree by construction. Once every rung is up, the NEXT application
-- of that Instill is its capstone.
--   degeneration -> damage burst (halved without a shadow)
--   depression   -> depression + anorexia + masochism
--   madness      -> stun
--   leach        -> claims the target's shadow (the capstone strike IS the
--                   claim; there is no SHADOW CLAIM command)
--   retribution  -> mana sap (its ladder is two rungs, per the class doc)
-- This table is also the whitelist of valid instills: "impatience" is NOT one
-- (the game refuses `shadow instill scythe with impatience`, leaving the old
-- instill on the scythe).
depthswalker.INSTILL_STACKS = {
    degeneration = { "clumsiness", "weariness", "paralysis" },
    depression   = { "depression", "nausea", "hypochondria" },
    madness      = { "shadowmadness", "vertigo", "hallucinations" },
    leach        = { "parasite", "healthleech", "manaleech" },
    retribution  = { "justice", "retribution" },
}
depthswalker.INSTILL_ORDER = { "depression", "degeneration", "madness", "leach", "retribution" }

-- DW-specific afflictions on the target: the "is this a fresh fight?" reset
-- and the status readout. Neither capstones nor Dictate use this list.
depthswalker.DW_AFFS = {
    "depression", "retribution", "parasite", "healthleech",
    "manaleech", "justice", "timeloop", "shadowmadness",
}

-- The four afflictions AB DICTATE names as raising its threshold, 5% each
-- (v4.7.366; captured AB via the auditor). "madness" there is our first
-- madness rung, which the tracker records as shadowmadness. Before this, the
-- threshold counted seven affs (healthleech/manaleech/justice/timeloop too)
-- and could reach 75% where the real cap is 60% -- Dictate fired early.
depthswalker.DICTATE_AFFS = { "depression", "shadowmadness", "retribution", "parasite" }

-- The pressure foundation the opening builds (kelp + bellwort). The
-- opening-complete latch holds only while at least FOUNDATION_MIN of these are
-- still up (v4.7.366); below that the route rebuilds instead of finishing.
depthswalker.FOUNDATION_AFFS = { "clumsiness", "justice", "retribution", "timeloop" }
depthswalker.FOUNDATION_MIN = 2

--------------------------------------------------------------------------------
-- THE DECISION LOG (misc_scripts/034_Decision_Log.lua; docs/plans/decision-log.md, Stage 4b).
-- Each round says, in the `pvp` frame the attack key opened (or one dispatch opens when none is
-- open: a rebound-hold replay, the DW alias), what it chose and why: the finisher (shield strip,
-- Dictate, Mutilate, Cull) or the reap, with the Instill and its phase (kelp, shadow, bellwort,
-- the mode's finisher) and ladder stage, the venom and the affliction it gives, the chrono choice
-- (loop or assert) and its reason, each finisher, phase, Instill and venom it looked at and
-- refused, and every guard return as a hold.
-- THE INVARIANT: nothing here changes a return value, a send or a state (V3 included): it only
-- reads. Nothing is formatted while the log is off or no frame is open (whyLive), and each record
-- body runs in pcall. Instill and venom refusals are buffered and written after the finisher
-- skips (the 16-skip cap drops them first; an Instill refused once and chosen later is left out).
--------------------------------------------------------------------------------
local why = { inst = nil, loop = nil, act = nil, buf = {}, n = 0 }

local function whyLive()
    local W = ataxiaWhy
    return W ~= nil and W.live ~= nil and W.live() == true
end

local function whyOpenBody()
    local W = ataxiaWhy
    if not W.on() then return end
    local w = W.state()
    if w and w.frames and w.frames.pvp ~= nil then return end
    W.open("pvp", { press = "other", via = "depthswalker.dispatch" })
end
-- A round not started by a key: open a `pvp` frame when the log is on and none is open.
local function whyOpen()
    local W = ataxiaWhy
    if W and W.on and W.state and W.open then pcall(whyOpenBody) end
end

-- "depthswalker.dispatch (zz, mode lock)": the key comes from the frame the alias opened.
local function whyHead()
    local W = ataxiaWhy
    local w = W.state and W.state()
    local f = w and w.frames and w.frames.pvp
    local key = (f and f.facts and f.facts.press) or "other"
    return string.format("depthswalker.dispatch (%s, mode %s)", tostring(key), tostring(depthswalker.state.mode))
end

local function whyPct(aff)
    local p = getAffProbabilityV3 and getAffProbabilityV3(aff)
    if p == nil then p = depthswalker.hasAff(aff) and 1 or 0 end
    return math.floor(p * 100 + 0.5)
end

local function holdBody(fmt, ...)
    ataxiaWhy.hold("%s: " .. fmt, whyHead(), ...)
end
-- A guard return that sends nothing.
local function dHold(fmt, ...)
    if not whyLive() then return end
    pcall(holdBody, fmt, ...)
end

-- A phase, Instill or venom looked at and refused, buffered until the pick.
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
-- A venom refused because the target has its affliction.
local function vHas(venom, aff)
    if not whyLive() then return end
    cSkip(venom, "the target has %s (%d%%)", aff, whyPct(aff))
end
-- "leach 2/3" or "leach 3/3, capstone next".
local function stageText(instill)
    local stack = depthswalker.INSTILL_STACKS[instill]
    if not stack then return tostring(instill) end
    local st = depthswalker.instillStage(instill)
    return string.format("%s %d/%d%s", instill, st, #stack, st == #stack and ", capstone next" or "")
end
-- Why this Instill (the phase and its reason), noted at the selector's return.
local function iWhyBody(fmt, ...) why.inst = string.format(fmt, ...) end
local function iWhy(fmt, ...)
    if not whyLive() then return end
    pcall(iWhyBody, fmt, ...)
end
-- Why chrono loop or chrono assert (shouldTimeloop's own return).
local function tWhy(text) if whyLive() then why.loop = text end end
-- The group round (016) calls the selectors without `dispatch`: it clears this round's notes first, as dispatch does.
function depthswalker.whyReset() why.n, why.inst, why.loop, why.act = 0, nil, nil, nil end

-- The venoms: what each one gives (the reason is read from that affliction).
local VENOM_AFF = { curare = "paralysis", kalmia = "asthma", gecko = "slickness", slike = "anorexia",
    euphorbia = "nausea", aconite = "stupidity", eurypteria = "recklessness", voyria = "voyria",
    prefarar = "sensitivity", xentio = "clumsiness" }
local function venomWhy(v)
    local aff = VENOM_AFF[v]
    if not aff then return tostring(v) end
    if v == "xentio" and depthswalker.hasAff("clumsiness") then aff = "weariness" end
    if depthswalker.hasAff(aff) then
        return string.format("%s: the fallback (%s %d%%)", v, aff, whyPct(aff))
    end
    return string.format("%s: %s is missing (%d%%)", v, aff, whyPct(aff))
end

-- The finishers, in the order dispatch and buildAttack test them, each read from its condition.
local FINISHERS = { "shadow strike", "dictate", "mutilate", "cull" }
local function finisherWhy(f)
    if f == "shadow strike" then
        return string.format("shield %s", depthswalker.hasAff("shield") and "up: strip it first" or "down")
    elseif f == "dictate" then
        local n = 0
        for _, aff in ipairs(depthswalker.DICTATE_AFFS) do
            if depthswalker.hasAffConfident(aff) then n = n + 1 end
        end
        return string.format("target mana %s%%, threshold %d%% (40 + 5 x %d amplifiers at 70%%)", tostring(pm),
            depthswalker.getDictateThreshold(), n)
    elseif f == "mutilate" then
        if not depthswalker.state.haveShadow then return "no shadow claimed" end
        return string.format("shadow held, health %s%% (wants %d or less)", tostring(php),
            depthswalker.config.mutilateHealthThreshold)
    elseif f == "cull" then
        return string.format("health %s%% (wants %d or less)", tostring(php), depthswalker.config.cullHealthThreshold)
    end
    return ""
end

-- The pick, after the send: the finishers above it, then the buffered refusals (minus the
-- Instill and venom this round sends).
local function pickBody(act)
    local W = ataxiaWhy
    local sel = depthswalker.selections
    for _, f in ipairs(FINISHERS) do
        if f == act then break end
        W.skip(f, "%s", finisherWhy(f))
    end
    if act ~= "reap" then
        W.pick(act, "%s: %s", whyHead(), finisherWhy(act))
        return
    end
    local venom = (not sel.useTimeloop) and sel.venom or nil
    for i = 1, why.n do
        local name = why.buf[2 * i - 1]
        if name ~= sel.instill and name ~= venom then W.skip(name, "%s", why.buf[2 * i]) end
    end
    local st = depthswalker.state
    local attune = st.attunePending and ("attune " .. tostring(sel.attune))
        or ("no attune: attuned to " .. tostring(st.attunedTo) .. " within " .. tostring(depthswalker.config.attuneRefresh) .. " s")
    W.pick("reap " .. tostring(sel.instill) .. " " .. (venom or "(timeloop)"),
        "%s: phase %s; %s (%s); %s; %s: %s; %s", whyHead(), tostring(sel.phase), tostring(why.inst),
        stageText(sel.instill), venom and venomWhy(venom) or "no venom: the loop doubles the Instill",
        depthswalker.getChronoCommand(), tostring(why.loop), attune)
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

--------------------------------------------------------------------------------
-- V3 ROUTING HELPERS
--------------------------------------------------------------------------------

-- Check if target has an affliction (V3 is always on, routes through global haveAff)
function depthswalker.hasAff(aff)
    return haveAff(aff)
end

-- Affliction present at a STRICTER confidence than haveAff's 30% default.
-- For decisions that commit something -- the Dictate kill threshold, the
-- opening-complete latch -- a 30% V3 branch is not enough (v4.7.366). With no
-- V3 probability available it falls back to haveAff.
function depthswalker.hasAffConfident(aff)
    if getAffProbabilityV3 then
        return getAffProbabilityV3(aff) >= depthswalker.config.highConfidence
    end
    return depthswalker.hasAff(aff)
end

-- Get affliction probability (0.0-1.0).
function depthswalker.getAffProb(aff)
    return getAffProbabilityV3 and getAffProbabilityV3(aff) or 0
end

-- Check which tracking system is active
function depthswalker.getTrackingSystem()
    return "V3"
end

-- Get lock status with probabilities
function depthswalker.getLocks()
    if affConfigV3 and affConfigV3.enabled and getLockStatusV3 then
        return getLockStatusV3()
    end
    local hasAll = function(affs)
        for _, aff in ipairs(affs) do
            if not depthswalker.hasAff(aff) then return 0 end
        end
        return 1.0
    end
    return {
        softlock = hasAll({"anorexia", "asthma", "slickness"}),
        hardlock = hasAll({"anorexia", "asthma", "slickness", "impatience"}),
        truelock = hasAll({"anorexia", "asthma", "slickness", "impatience", "paralysis"}),
    }
end

--------------------------------------------------------------------------------
-- DW-SPECIFIC HELPERS
--------------------------------------------------------------------------------

-- Count DW afflictions on target (V3-weighted for probability accuracy)
function depthswalker.countDWAffs()
    local count = 0
    for _, aff in ipairs(depthswalker.DW_AFFS) do
        if affConfigV3 and affConfigV3.enabled then
            count = count + depthswalker.getAffProb(aff)
        else
            if depthswalker.hasAff(aff) then
                count = count + 1
            end
        end
    end
    return count
end

-- Integer count for thresholds and display
function depthswalker.countDWAffsInt()
    local count = 0
    for _, aff in ipairs(depthswalker.DW_AFFS) do
        if depthswalker.hasAff(aff) then
            count = count + 1
        end
    end
    return count
end

-- Is this a real Shadowmancy instill?
function depthswalker.validInstill(instill)
    return instill ~= nil and depthswalker.INSTILL_STACKS[instill] ~= nil
end

-- Rungs of this Instill already on the target, counted up to the first missing
-- one (the rung triggers' own rule). 0..#stack; nil for an invalid instill.
function depthswalker.instillStage(instill)
    local stack = depthswalker.INSTILL_STACKS[instill]
    if not stack then return nil end
    for i, aff in ipairs(stack) do
        if not depthswalker.hasAff(aff) then return i - 1 end
    end
    return #stack
end

-- True when the NEXT application of this Instill is its capstone. The
-- argument is required: capstones are per Instill, never a global count.
function depthswalker.capstoneReady(instill)
    local stack = depthswalker.INSTILL_STACKS[instill]
    if not stack then return false end
    return depthswalker.instillStage(instill) == #stack
end

-- Applications of this Instill needed to land its capstone (1 = next hit).
function depthswalker.hitsToCapstone(instill)
    local stack = depthswalker.INSTILL_STACKS[instill]
    if not stack then return nil end
    return #stack - depthswalker.instillStage(instill) + 1
end

-- Compact per-Instill readout for the echoes: "Dep 2/3 Degen 3/3* ..."
-- (* = capstone on the next application).
depthswalker.INSTILL_SHORT = {
    depression = "Dep", degeneration = "Degen", madness = "Mad",
    leach = "Leach", retribution = "Ret",
}
function depthswalker.stageSummary()
    local parts = {}
    for _, instill in ipairs(depthswalker.INSTILL_ORDER) do
        local stage = depthswalker.instillStage(instill)
        local n = #depthswalker.INSTILL_STACKS[instill]
        parts[#parts + 1] = depthswalker.INSTILL_SHORT[instill] .. " " .. stage .. "/" .. n
            .. (stage == n and "*" or "")
    end
    return table.concat(parts, " ")
end

-- Dictate threshold: 40% base + 5% per DW affliction on target
-- Only the four AB-named afflictions count, each at high confidence: an
-- overestimated threshold sends Dictate while their mana is still too high.
function depthswalker.getDictateThreshold()
    local n = 0
    for _, aff in ipairs(depthswalker.DICTATE_AFFS) do
        if depthswalker.hasAffConfident(aff) then n = n + 1 end
    end
    return 40 + (n * 5)
end

-- Check if dictate conditions are met
function depthswalker.canDictate()
    if not pm then return false end
    return pm <= depthswalker.getDictateThreshold()
end

-- Get character age from ataxiaTables or GMCP fallback
function depthswalker.getAge()
    if ataxiaTables and ataxiaTables.depthswalker then
        return ataxiaTables.depthswalker.age or 0
    end
    if gmcp and gmcp.Char and gmcp.Char.Vitals and gmcp.Char.Vitals.charstats then
        local charstat = gmcp.Char.Vitals.charstats[4]
        if charstat then
            local ageStr = string.sub(charstat, 6)
            return tonumber(ageStr) or 0
        end
    end
    return 0
end

-- Timeloop availability checks
function depthswalker.canUnboostedLoop()
    return depthswalker.getAge() <= 250
end

function depthswalker.canBoostedLoop()
    -- Boosted timeloop works at any age (requires the skill)
    return haveWord and haveWord("boost") or false
end

function depthswalker.canTimeloop()
    return depthswalker.canUnboostedLoop() or depthswalker.canBoostedLoop()
end

-- Timeloop decision: trade venom for double instill?
-- Key timing: when healthleech stuck, use chrono loop boost to get manaleech in same hit
function depthswalker.shouldTimeloop()
    if not depthswalker.canTimeloop() then tWhy("cannot loop: past age 250 and no boost") return false end

    -- Don't timeloop if target already has the timeloop aff
    if depthswalker.hasAff("timeloop") then tWhy("the target has timeloop") return false end

    local mode = depthswalker.state.mode
    local phase = depthswalker.selections.phase
    local instill = depthswalker.selections.instill

    -- Never loop a capstone hit: the loop trades the venom for a second rung,
    -- and a capstone application has no rung left to double.
    if depthswalker.capstoneReady(instill) then tWhy("a capstone hit: no rung to double") return false end

    -- CRITICAL: When healthleech stuck but not manaleech, use chrono loop boost
    -- ONLY during shadow phase - double-apply leach to get manaleech before they cure healthleech
    -- Don't let this trigger during bellwort/lock phases!
    -- The loop spends the venom slot (and boost, age), so require HIGH
    -- confidence that healthleech is really up (v4.7.371): a 30% V3 branch is
    -- too speculative to commit the conversion on.
    if phase == "shadow" and depthswalker.hasAffConfident("healthleech") and not depthswalker.hasAff("manaleech") then
        tWhy("shadow: healthleech up (70%+), manaleech missing: loop the leach for manaleech")
        return true
    end

    -- KELP and SHADOW phases: no other loop (v4.7.372, deep review). The
    -- generic "two rungs to go" rule below used to fire here from the very
    -- first round -- looping degeneration put timeloop on a fresh target, the
    -- opening latch then read clumsiness + timeloop as a standing foundation,
    -- and LOCK/DICTATE/MADPRESSION skipped the shadow and bellwort phases.
    -- It also spent the one loop the leach conversion above exists for.
    if phase == "kelp" or phase == "shadow" then
        tWhy("kelp or shadow phase: no loop (it would fake the opening latch)")
        return false
    end

    -- DAMAGE/GROUP MODE: only use timeloop for the healthleech->manaleech transition (above)
    -- All other damage situations: chrono assert (keep venom pressure)
    if mode == "damage" or mode == "group" then
        tWhy("damage/group: only the leach conversion loops")
        return false
    end

    -- BELLWORT PHASE: Only use chrono loop AFTER first bellwort aff is CONFIRMED stuck
    -- Strategy: (1) retribution+curare → justice, (2) retribution+chrono loop → retribution+timeloop
    -- This maximizes bellwort pressure: all 3 bellwort affs stuck, they can only cure 1 per balance
    if phase == "bellwort" then
        -- Use probability threshold to ensure bellwort aff is actually stuck (not just V3 branching)
        local justiceProb = depthswalker.getAffProb("justice")
        local retribProb = depthswalker.getAffProb("retribution")
        local hasBellwortConfirmed = justiceProb >= depthswalker.config.highConfidence
                                  or retribProb >= depthswalker.config.highConfidence

        if hasBellwortConfirmed and not depthswalker.hasAff("timeloop") then
            tWhy("bellwort: justice or retribution is confirmed (70%+): loop for timeloop")
            return true
        end
        tWhy("bellwort: no bellwort affliction confirmed yet (70%)")
        return false  -- Don't use chrono loop until first bellwort aff is CONFIRMED stuck
    end

    -- LOCK/DICTATE/MADPRESSION: loop when the selected Instill still needs two
    -- or more rungs before its capstone, so the doubled instill lands two rungs
    -- instead of one. (Replaces the old "3-4 of 5 DW affs" rule, which counted
    -- unrelated afflictions toward a capstone that does not exist.)
    local toCap = depthswalker.hitsToCapstone(instill)
    if whyLive() then
        tWhy((toCap ~= nil and toCap >= 3) and "two or more rungs before the capstone: the loop lands two"
            or "one rung before the capstone: keep the venom")
    end
    return toCap ~= nil and toCap >= 3
end

-- Get the chrono command based on timeloop decision
function depthswalker.getChronoCommand()
    if depthswalker.selections.useTimeloop then
        -- CRITICAL: For healthleech->manaleech transition, MUST use boost to double-apply leach
        -- Boost doubles the instill effect, which is what gets manaleech in one hit
        -- Only in the shadow phase: a loop chosen for another reason (bellwort,
        -- a finisher ladder) with half-built leach affs must not burn boost.
        if depthswalker.selections.phase == "shadow"
            and depthswalker.hasAff("healthleech") and not depthswalker.hasAff("manaleech") then
            return "chrono loop boost"
        end
        -- Otherwise prefer unboosted if available (saves age resource)
        if depthswalker.canUnboostedLoop() then
            return "chrono loop"
        else
            return "chrono loop boost"
        end
    end
    return "chrono assert"
end

--------------------------------------------------------------------------------
-- INSTILL PRIORITY CHAINS
--
-- Strategy: Universal opening phase -> Mode-specific finisher
--
-- DAMAGE/GROUP MODE: Completely different strategy (kelp pressure first)
--   1. Spam degeneration + curare to build kelp stack (clumsiness, weariness)
--   2. Once kelp stuck, build leach toward shadow (kalmia when healthleech stuck)
--   3. Shadow claimed = spam degeneration for capstone damage
--
-- LOCK/DICTATE/MADPRESSION: Use universal opening (kelp -> shadow -> bellwort)
--   1. KELP: Stick clumsiness with degeneration (parasite/healthleech are kelp-cured;
--      manaleech is VALERIAN SMOKE -- shadow acquisition spans herb and smoke)
--   2. SHADOW: Instill leach until shadow claimed (parasite/healthleech/manaleech)
--   3. BELLWORT STACK: Stick timeloop -> retribution -> justice
--      All 3 are bellwort-cured. Target can only eat bellwort once per balance,
--      so with 3 bellwort affs, 2 remain stuck at all times.
--   4. MODE-SPECIFIC: After opening completes, enter mode finisher
--
-- Capstone note: capstones are PER INSTILL -- the application after an
-- Instill's full ladder is its capstone (depthswalker.capstoneReady(instill)).
-- Mode finishers pick which Instill to finish.
--------------------------------------------------------------------------------

-- How much of the kelp/bellwort foundation is still on the target.
function depthswalker.foundationCount()
    local n = 0
    for _, aff in ipairs(depthswalker.FOUNDATION_AFFS) do
        if depthswalker.hasAff(aff) then n = n + 1 end
    end
    return n
end

-- Universal opening: kelp pressure -> shadow -> bellwort stack
-- Returns the next instill for the opening phase, or nil if opening is complete.
--
-- ALL modes need kelp pressure first! parasite/healthleech are kelp-cured,
-- so without clumsiness stuck, they just cure the leach affs immediately.
-- (Manaleech is cured by SMOKING valerian/realgar, not kelp -- WHATCURES.)
--
-- CRITICAL: Once bellwort phase is complete (timeloop applied), we NEVER go back
-- to opening phases. The bellwortComplete flag ensures we move to finisher (depression)
-- even if target cures bellwort affs. This prevents the kelp->bellwort loop.
function depthswalker.selectInstillOpening()
    -- BELLWORT COMPLETE: skip the opening and go to the mode finisher -- but
    -- only while the foundation it built still stands. The latch used to be
    -- permanent once timeloop was seen, so a target that cured the kelp/
    -- bellwort stack down kept eating finishers with no pressure behind them
    -- (v4.7.366). Below FOUNDATION_MIN the latch drops and the opening rebuilds.
    -- The latch also requires the SHADOW (v4.7.372, deep review): the opening
    -- is kelp -> shadow -> bellwort, so it cannot be complete without its
    -- middle phase, whatever the foundation count says.
    if depthswalker.state.bellwortComplete then
        if depthswalker.state.haveShadow
            and depthswalker.foundationCount() >= depthswalker.FOUNDATION_MIN then
            if whyLive() then cSkip("opening", "done (latched): shadow claimed, %d of 4 foundation afflictions up", depthswalker.foundationCount()) end
            return nil
        end
        if whyLive() then
            cSkip("finisher", "the opening latch dropped: shadow %s, %d of 4 foundation afflictions (wants 2)",
                tostring(depthswalker.state.haveShadow), depthswalker.foundationCount())
        end
        depthswalker.state.bellwortComplete = false
    end

    -- Timeloop present (at high confidence -- this latches a phase change)
    -- with the shadow taken and the foundation standing: the bellwort phase
    -- is complete.
    if depthswalker.state.haveShadow
        and depthswalker.hasAffConfident("timeloop")
        and depthswalker.foundationCount() >= depthswalker.FOUNDATION_MIN then
        depthswalker.state.bellwortComplete = true
        if whyLive() then cSkip("opening", "done: timeloop up (70%%+), shadow claimed, %d of 4 foundation afflictions up", depthswalker.foundationCount()) end
        return nil
    end

    -- Phase 1: KELP PRESSURE - must stick clumsiness before going for leach
    -- Without kelp pressure, healthleech/manaleech get cured instantly
    if not depthswalker.hasAff("clumsiness") then
        depthswalker.selections.phase = "kelp"
        if whyLive() then iWhy("kelp: clumsiness is missing (%d%%), degeneration until it sticks", whyPct("clumsiness")) end
        return "degeneration"
    end
    if whyLive() then cSkip("kelp phase", "clumsiness is up (%d%%)", whyPct("clumsiness")) end

    -- Phase 2: SHADOW - climb the leach ladder and fire its capstone; the
    -- capstone strike IS the claim (there is no SHADOW CLAIM command), and
    -- trigger 478 confirms it (kelp is now pressured, so the kelp-cured leach
    -- affs stick). EVERY mode takes it, LOCK included (v4.7.365): LOCK used
    -- to skip this phase, and in live spars it built kelp/bellwort pressure
    -- indefinitely without ever converting it into a shadow.
    if not depthswalker.state.haveShadow then
        depthswalker.selections.phase = "shadow"
        -- Rungs 1-3 and then the capstone are all the same instill.
        iWhy("shadow: not claimed, climb leach (its capstone strike claims it)")
        return "leach"
    end
    cSkip("shadow phase", "the shadow is claimed")

    -- Phase 3: BELLWORT STACK - bury target with bellwort affs
    -- justice and retribution both come from instill retribution (justice first, retribution second)
    -- timeloop comes from chrono loop (handled by shouldTimeloop())
    depthswalker.selections.phase = "bellwort"
    if not depthswalker.hasAff("justice") then
        if whyLive() then iWhy("bellwort: justice is missing (%d%%)", whyPct("justice")) end
        return "retribution"
    end
    if not depthswalker.hasAff("retribution") then
        if whyLive() then iWhy("bellwort: retribution is missing (%d%%)", whyPct("retribution")) end
        return "retribution"
    end
    -- timeloop is applied via chrono loop when shouldTimeloop() returns true

    -- Opening complete: all bellwort affs stuck
    cSkip("bellwort phase", "justice and retribution are up (timeloop comes from the loop)")
    return nil
end

-- Lock finisher: the depression capstone (depression + anorexia + masochism)
-- is the lock's Shadowmancy contribution, so LOCK climbs the depression ladder
-- and fires its capstone -- the application AFTER its three rungs, never on a
-- total of unrelated DW affs. Once anorexia is stuck, the next ladder worth
-- climbing is degeneration, whose rungs and capstone include paralysis.
--
-- IMPATIENCE comes from HYPOCHONDRIA, the depression ladder's third rung: its
-- symptoms are nausea -> lethargy -> impatience (Classleads #154), so
-- impatience arrives LATER, on its own, while hypochondria is up. "impatience"
-- is not an instill (the game refuses it). So while impatience is missing, the
-- route must keep hypochondria on the target -- if they cure it before the
-- symptom lands, the only impatience source is gone and depression rebuilds
-- it (v4.7.371). While hypochondria IS up, the wait is spent on paralysis.
function depthswalker.selectInstillLock()
    if not depthswalker.hasAff("anorexia") then
        if whyLive() then iWhy("lock: anorexia is missing (%d%%), the depression capstone gives it", whyPct("anorexia")) end
        return "depression"   -- a rung, or the capstone when capstoneReady
    end
    if not depthswalker.hasAff("impatience") and not depthswalker.hasAff("hypochondria") then
        if whyLive() then iWhy("lock: no impatience and no hypochondria (its source, %d%%): rebuild depression", whyPct("hypochondria")) end
        return "depression"   -- rebuild the impatience source
    end
    if not depthswalker.hasAff("paralysis") then
        cSkip("depression", "anorexia is up and so is an impatience source")
        if whyLive() then iWhy("lock: paralysis is missing (%d%%): degeneration", whyPct("paralysis")) end
        return "degeneration"
    end
    if whyLive() then cSkip("degeneration", "paralysis is up (%d%%)", whyPct("paralysis")) end
    iWhy("lock: anorexia and paralysis up: keep the depression ladder armed")
    -- Anorexia and paralysis both stuck: keep the depression ladder cycling so
    -- its capstone is re-armed for the moment they cure anorexia. (Until the
    -- v4.7.372 deep review this branch was unreachable: a full degeneration
    -- ladder made LOCK fire degeneration CAPSTONES every round -- a damage
    -- burst, halved without a shadow, that does nothing for the lock.)
    return "depression"
end

-- Damage route: kelp pressure first -> leach for shadow -> degeneration capstone
-- DIFFERENT from other modes: does NOT use universal opening, has its own strategy
--
-- Goal: Claim shadow to amplify degeneration damage (halved without shadow)
-- Strategy:
--   1. Spam degeneration + curare until clumsiness sticks (establishes kelp pressure)
--   2. Once clumsiness stuck, switch to leach for shadow (parasite/healthleech are kelp-cured)
--   3. When healthleech stuck: use kalmia venom or chrono loop boost to get manaleech
--   4. Shadow claimed = spam degeneration for full capstone damage
function depthswalker.selectInstillDamage()
    -- Priority 1: Spam degeneration until clumsiness sticks
    -- Clumsiness is the first degeneration aff - once it sticks, kelp is pressured
    -- We don't wait for weariness because that comes automatically from continued degeneration
    if not depthswalker.hasAff("clumsiness") then
        depthswalker.selections.phase = "kelp"
        if whyLive() then iWhy("kelp: clumsiness is missing (%d%%), degeneration until it sticks", whyPct("clumsiness")) end
        return "degeneration"
    end
    if whyLive() then cSkip("kelp phase", "clumsiness is up (%d%%)", whyPct("clumsiness")) end

    -- Priority 2: Clumsiness stuck, now climb the leach ladder toward shadow.
    -- With all three rungs up (capstoneReady("leach")) the next leach IS the
    -- capstone, and that strike claims the shadow (478 confirms it).
    -- Continue degeneration pressure (weariness/paralysis) via the venom slot
    if not depthswalker.state.haveShadow then
        depthswalker.selections.phase = "shadow"
        iWhy("shadow: clumsiness is up, the shadow is not claimed: climb leach")
        return "leach"
    end
    cSkip("shadow phase", "the shadow is claimed")

    -- Priority 3: Shadow claimed = spam degeneration for capstone damage
    depthswalker.selections.phase = "damage"
    iWhy("damage: the shadow is claimed, the degeneration capstone hits at full damage")
    return "degeneration"
end

-- Dictate finisher. The same four afflictions -- depression, madness
-- (shadowmadness), parasite, retribution -- raise Dictate's kill threshold 5%
-- each AND increase the retribution capstone's mana burn. So the finisher keeps
-- all four up and cashes the retribution capstone only once they are
-- (v4.7.372; it used to send retribution every round, leaving both bonuses on
-- the table whenever one fell off). Each instill applies its FIRST missing
-- rung, which for depression, madness and leach is exactly the amplifier;
-- retribution's ladder is justice -> retribution -> capstone.
-- "Up" here is haveAff's 30%, the SAME test the rung triggers use to decide
-- which rung a hit applied. The deep review caught the first cut using 0.7:
-- an amplifier at 30-70% was re-sent, and the trigger -- seeing it present --
-- recorded the NEXT rung (nausea, then hypochondria, then a phantom capstone
-- with anorexia + masochism). The kill THRESHOLD still counts at 0.7.
depthswalker.DICTATE_MAINTAIN = {
    { aff = "depression",    instill = "depression" },
    { aff = "shadowmadness", instill = "madness" },
    { aff = "parasite",      instill = "leach" },
}
function depthswalker.selectInstillDictate()
    for _, m in ipairs(depthswalker.DICTATE_MAINTAIN) do
        if not depthswalker.hasAff(m.aff) then
            if whyLive() then iWhy("dictate: the amplifier %s is missing (%d%%)", m.aff, whyPct(m.aff)) end
            return m.instill
        end
        if whyLive() then cSkip(m.instill, "the amplifier %s is up (%d%%)", m.aff, whyPct(m.aff)) end
    end
    iWhy("dictate: depression, shadowmadness and parasite are up: retribution, then its mana-burn capstone")
    return "retribution"   -- climbs justice/retribution, then the capstone
end

-- Is the target inside the stun window of our madness capstone? Stamped by
-- trigger 483 (the capstone line); nothing records "stun" as an affliction.
function depthswalker.madnessStunned()
    local at = depthswalker.state.madCapAt
    if not at then return false end
    return (getEpoch() - at) <= depthswalker.config.madStunWindow
end

function depthswalker.onMadnessCapstone()
    depthswalker.state.madCapAt = getEpoch()
end

-- Madpression finisher: madness capstone (stun), then the depression capstone
-- (anorexia + masochism) while they are stunned. Each fires only when ITS
-- ladder is complete; the two ladders are climbed together so both capstones
-- are armed at once.
function depthswalker.selectInstillMadpression()
    local madReady = depthswalker.capstoneReady("madness")
    local depReady = depthswalker.capstoneReady("depression")

    -- Stunned by our madness capstone: cash in depression while it lasts.
    if depthswalker.madnessStunned() then
        if whyLive() then iWhy("madpression: the target is in our madness stun (%.1f s since the capstone): cash depression", getEpoch() - depthswalker.state.madCapAt) end
        return "depression"
    end
    -- Both armed: open with the madness stun.
    if madReady and depReady then
        iWhy("madpression: both capstones armed: open with the madness stun")
        return "madness"
    end
    -- Arm whichever ladder is not yet complete (the one further behind first;
    -- depression on a tie).
    if depReady then iWhy("madpression: depression is armed, arm madness") return "madness" end
    if madReady then iWhy("madpression: madness is armed, arm depression") return "depression" end
    if depthswalker.instillStage("madness") < depthswalker.instillStage("depression") then
        iWhy("madpression: the madness ladder is behind")
        return "madness"
    end
    iWhy("madpression: the depression ladder is behind (or tied)")
    return "depression"
end

-- Unified instill selector: damage skips opening, others use opening first
function depthswalker.selectInstill()
    local mode = depthswalker.state.mode

    -- DAMAGE/GROUP: Skip universal opening, use dedicated damage logic
    -- Damage route has its own kelp pressure -> leach -> degeneration strategy
    if mode == "damage" or mode == "group" then
        return depthswalker.selectInstillDamage()
    end

    -- LOCK/DICTATE/MADPRESSION: Universal opening takes priority (kelp -> shadow -> bellwort)
    -- Note: selectInstillOpening() sets depthswalker.selections.phase internally
    local opening = depthswalker.selectInstillOpening()
    if opening then
        return opening
    end

    -- Opening complete: route to mode-specific finisher
    depthswalker.selections.phase = mode
    if mode == "lock" then return depthswalker.selectInstillLock()
    elseif mode == "dictate" then return depthswalker.selectInstillDictate()
    elseif mode == "madpression" then return depthswalker.selectInstillMadpression()
    end
    return "degeneration"
end

--------------------------------------------------------------------------------
-- VENOM PRIORITY CHAINS
--
-- Venoms deliver standard afflictions via weapon strike (shadow reap).
-- When timeloop is active, venom slot is empty (no venom applied).
--
-- RULE: Use curare ALWAYS unless:
--   1. Target already has paralysis
--   2. Instill is madness or depression (use mode-specific logic)
--------------------------------------------------------------------------------

-- NEVER CURARE ON A BLADE WITH DEPRESSION OR MADNESS (v4.7.560). The game's INSTILL record (2384): "the curare
-- venom and depression/madness instillations cannot exist upon the same weapon at once". The refusal: "The
-- depression instillation cannot take hold of <scythe> while the venom curare remains upon the blade." All three
-- mode branches below ended in curare, so the next round lost its instill. In the one log of a Depthswalker who
-- plays this (EveP2TVe) both instills ride with euphorbia, gecko, kalmia and aconite, never with curare.
-- The fallback is the first venom whose affliction is missing. With all of them up it is kalmia again.
local BLADE_VENOMS = {
    { "kalmia", "asthma" }, { "gecko", "slickness" }, { "slike", "anorexia" }, { "xentio", "clumsiness" },
    { "vernalius", "weariness" }, { "eurypteria", "recklessness" }, { "euphorbia", "nausea" }, { "aconite", "stupidity" },
}
local function bladeVenom()
    for _, v in ipairs(BLADE_VENOMS) do
        if not depthswalker.hasAff(v[2]) then return v[1] end
        vHas(v[1], v[2])
    end
    return "kalmia"
end

-- Special venom selection for madness/depression instills
-- These instills are used when building toward capstone, so we want to stack
-- afflictions that support the kill route
function depthswalker.selectVenomSpecial()
    local mode = depthswalker.state.mode
    local locks = depthswalker.getLocks()
    local instill = depthswalker.selections.instill

    -- INSTILL-SPECIFIC VENOM PAIRING (takes priority over mode logic)
    -- Depression: euphorbia (nausea) to progress the depression stack faster
    -- Depression stack: depression → nausea → hypochondria → capstone
    if instill == "depression" then
        if not depthswalker.hasAff("nausea") then return "euphorbia" end
        vHas("euphorbia", "nausea")
        -- Nausea present: fall through to mode-specific logic
    end

    -- Madness: aconite (stupidity) for goldenseal stacking. The madness
    -- ladder is MIXED-lane (WHATCURES): shadowmadness is goldenseal, vertigo
    -- lobelia, hallucinations ash -- so aconite stacks goldenseal against the
    -- first rung only. Kept as goldenseal pressure; the old "all madness affs
    -- are goldenseal" rationale was wrong (v4.7.371).
    if instill == "madness" then
        if not depthswalker.hasAff("stupidity") then return "aconite" end
        vHas("aconite", "stupidity")
        -- Stupidity present: fall through to mode-specific logic
    end

    -- Lock mode: build toward lock afflictions
    if mode == "lock" then
        -- Truelock achieved: apply class-specific lock aff
        if locks.truelock >= depthswalker.config.highConfidence then
            if getLockingAffliction then
                local lockAff = getLockingAffliction(target)
                if lockAff == "reckless" and not depthswalker.hasAff("recklessness") then
                    return "eurypteria"
                elseif lockAff == "weariness" and not depthswalker.hasAff("weariness") then
                    return "xentio"
                elseif lockAff == "plague" and not depthswalker.hasAff("voyria") then
                    return "voyria"
                elseif lockAff == "stupid" and not depthswalker.hasAff("stupidity") then
                    return "aconite"
                end
            end
            if not depthswalker.hasAff("recklessness") then return "eurypteria" end
            vHas("eurypteria", "recklessness")
        end
        -- Lock progression
        if not depthswalker.hasAff("asthma") then return "kalmia" end
        vHas("kalmia", "asthma")
        if not depthswalker.hasAff("slickness") then return "gecko" end
        vHas("gecko", "slickness")
        if not depthswalker.hasAff("anorexia") then return "slike" end
        vHas("slike", "anorexia")
        return bladeVenom()
    end

    -- Madpression: sensitivity for masochism damage boost
    if mode == "madpression" then
        if not depthswalker.hasAff("sensitivity") then return "prefarar" end
        vHas("prefarar", "sensitivity")
        if not depthswalker.hasAff("asthma") then return "kalmia" end
        vHas("kalmia", "asthma")
        return bladeVenom()
    end

    -- Dictate/Damage: asthma to block curing
    if not depthswalker.hasAff("asthma") then return "kalmia" end
    vHas("kalmia", "asthma")
    return bladeVenom()
end

-- Secondary venom when paralysis already present (and not madness/depression instill)
function depthswalker.selectVenomSecondary()
    local mode = depthswalker.state.mode

    -- Damage mode: special healthleech timing
    if mode == "damage" or mode == "group" then
        if depthswalker.hasAff("healthleech") and not depthswalker.hasAff("asthma") then
            return "kalmia"
        end
    end

    -- Lock mode: continue lock progression
    if mode == "lock" then
        local locks = depthswalker.getLocks()
        if locks.truelock >= depthswalker.config.highConfidence then
            if not depthswalker.hasAff("recklessness") then return "eurypteria" end
            vHas("eurypteria", "recklessness")
        end
        if not depthswalker.hasAff("asthma") then return "kalmia" end
        vHas("kalmia", "asthma")
        if not depthswalker.hasAff("slickness") then return "gecko" end
        vHas("gecko", "slickness")
        if not depthswalker.hasAff("anorexia") then return "slike" end
        vHas("slike", "anorexia")
    end

    -- Default secondary: asthma if missing, else kelp stacking
    if not depthswalker.hasAff("asthma") then return "kalmia" end
    vHas("kalmia", "asthma")
    if not depthswalker.hasAff("clumsiness") then return "xentio" end
    vHas("xentio", "clumsiness")
    if not depthswalker.hasAff("weariness") then return "xentio" end
    vHas("xentio", "weariness")

    return "curare"
end

-- Unified venom selector
-- RULE: curare ALWAYS unless paralysis present OR instill is madness/depression
function depthswalker.selectVenom()
    local instill = depthswalker.selections.instill

    -- Madness/depression instills: use mode-specific smart selection
    if instill == "madness" or instill == "depression" then
        return depthswalker.selectVenomSpecial()
    end

    -- Default: curare unless paralysis present
    if not depthswalker.hasAff("paralysis") then
        return "curare"
    end
    vHas("curare", "paralysis")

    -- Paralysis present: use secondary choice based on mode/situation
    return depthswalker.selectVenomSecondary()
end

--------------------------------------------------------------------------------
-- KILL CONDITION CHECKERS
--------------------------------------------------------------------------------

function depthswalker.needDictate()
    return depthswalker.canDictate()
end

-- A health burst, not an execute: no mana condition, so it is reachable when
-- Dictate is not (the old "and mana <= 30" sat inside Dictate's 40% and never fired).
function depthswalker.needMutilate()
    if not depthswalker.state.haveShadow then return false end
    if not php then return false end
    return php <= depthswalker.config.mutilateHealthThreshold
end

function depthswalker.needCull()
    if not php then return false end
    return php <= depthswalker.config.cullHealthThreshold
end

function depthswalker.needShieldStrip()
    return depthswalker.hasAff("shield")
end


--------------------------------------------------------------------------------
-- ATTACK BUILDER
--
-- Priority: Dictate > Mutilate > Cull > Shield Strip > Normal
-- Dictate is the kill at 40% mana (AB DICTATE, shadowmancy_dictate_2402.txt).
-- Mutilate (AB MUTILATE, shadowmancy_mutilate_2400.txt) is damage: with a
-- shadow held and Dictate not possible it fires at health <= 40 (our choice),
-- with no mana condition, before Cull.
-- (No claim step: the leach capstone strike claims the shadow. v4.7.365 wired
-- a synthetic `shadow claim <target>`, which is not a command.)
--
-- Normal attack pattern:
--   shadow attune <target> to <attune>;
--   shadow instill scythe with <dw_aff>;
--   chrono assert|chrono loop [boost];
--   shadow reap <target> [venom];
--   [assess <target>;]   (config.assess -- Health Inspector makes it free)
--   contemplate <target>
--------------------------------------------------------------------------------

-- The info tail every packet ends with. ASSESS only when configured (it is
-- balanceless only with the Health Inspector trait); CONTEMPLATE always, since
-- Dictate reads the target's mana (pm) from it.
function depthswalker.infoTail(sp)
    local tail = ""
    if depthswalker.config.assess then
        tail = "assess " .. target .. sp
    end
    return tail .. "contemplate " .. target
end

-- `shadow attune <target> to <directive>;` -- or "" when attuneEvery is off
-- and this target was attuned to this directive within attuneRefresh seconds.
-- The attune is only BELIEVED once the packet carrying it executed: building a
-- packet proves nothing, because dispatch rebuilds and `queue addclear`
-- replaces it before it fires -- stamping here would let the next rebuild drop
-- an attune that never went out. So the build records it as pending and
-- onReapLanded (trigger 481, our reap executing) commits it.
function depthswalker.attuneCmd(sp)
    local st, cfg = depthswalker.state, depthswalker.config
    local want = depthswalker.selections.attune
    if not cfg.attuneEvery and st.attunedTo == want and st.attunedAt
        and (getEpoch() - st.attunedAt) < cfg.attuneRefresh then
        st.attunePending = nil
        return ""
    end
    st.attunePending = want
    return "shadow attune " .. target .. " to " .. want .. sp
end

-- Our reap landed, so the packet it rode in (attune included) executed.
function depthswalker.onReapLanded()
    local st = depthswalker.state
    if st.attunePending then
        st.attunedTo, st.attunedAt = st.attunePending, getEpoch()
        st.attunePending = nil
    end
end

function depthswalker.buildAttack()
    local sp = ataxia.settings.separator
    local atk = depthswalkerQueue()
    local sel = depthswalker.selections
    local scythe = ataxia_scythe()

    -- 1. Dictate (mana kill) - highest priority
    if depthswalker.needDictate() then
        why.act = "dictate"
        atk = atk .. "shadow dictate " .. target
        return atk
    end

    -- 2. Mutilate (shadow health burst: shadow held, health <= 40, no mana condition)
    -- Mutilate and cull carry CURARE, not the selected venom: record what is
    -- actually sent, since the cull/reap triggers tarAffed envenomList[1].
    if depthswalker.needMutilate() then
        why.act = "mutilate"
        envenomList = { "curare" }
        atk = atk .. "wield right dagger" .. sp
            .. "shadow mutilate " .. target .. " curare" .. sp
            .. depthswalker.infoTail(sp)
        return atk
    end

    -- 3. Cull (low HP finisher)
    if depthswalker.needCull() then
        why.act = "cull"
        envenomList = { "curare" }
        sel.instill = "degeneration" -- what this packet puts on the blade (below)
        atk = atk .. depthswalker.attuneCmd(sp)
            .. "intone tooros" .. sp
            .. "chrono assert" .. sp
            -- The blade can still hold the depression or madness of the round before, and neither goes
            -- with curare (BLADE_VENOMS above). Degeneration does.
            .. "shadow instill scythe with degeneration" .. sp
            .. "shadow cull " .. target .. " curare" .. sp
            .. depthswalker.infoTail(sp)
        return atk
    end

    -- 5. Normal attack: attune + instill + chrono + reap [+ venom]
    -- Never send an instill the game will refuse: a refused instill leaves the
    -- previous one on the scythe and the rung/venom triggers fall out of step.
    if not depthswalker.validInstill(sel.instill) then
        if ataxiaEcho then
            ataxiaEcho("[DW] Refusing invalid instill '" .. tostring(sel.instill) .. "' -- using degeneration")
        end
        cSkip(tostring(sel.instill), "not a Shadowmancy Instill (the game refuses it): degeneration instead")
        sel.instill = "degeneration"
    end
    why.act = "reap"
    local chrono = depthswalker.getChronoCommand()

    atk = atk .. depthswalker.attuneCmd(sp)
        .. "shadow instill scythe with " .. sel.instill .. sp
        .. chrono .. sp

    if sel.useTimeloop then
        -- Timeloop: reap without venom (double instill instead)
        atk = atk .. "shadow reap " .. target .. sp
    else
        -- Normal: reap with venom
        atk = atk .. "shadow reap " .. target .. " " .. sel.venom .. sp
    end

    atk = atk .. depthswalker.infoTail(sp)

    return atk
end

-- Shield strip: shadow strike to remove shield
function depthswalker.handleShield()
    local sp = ataxia.settings.separator
    local atk = depthswalkerQueue()
    atk = atk .. "shadow strike " .. target .. sp
        .. depthswalker.infoTail(sp)
    return atk
end

--------------------------------------------------------------------------------
-- MAIN DISPATCH
-- Entry point called by aliases. Validates target, selects instill/venom/attune,
-- builds attack, sends.
--------------------------------------------------------------------------------

function depthswalker.dispatch()
    -- The decision log: a `pvp` frame for a round no key opened; this round's notes start empty.
    whyOpen()
    if whyLive() then why.n, why.inst, why.loop, why.act = 0, nil, nil, nil end

    -- Validate target exists
    if not target then dHold("no target set") return end

    -- Check target is in room
    if ataxia and ataxia.playersHere and not table.contains(ataxia.playersHere, target) then
        dHold("the target %s is not in the room: NT (the next target)", tostring(target))
        expandAlias("nt")
        return
    end

    -- Don't act under aeon
    if ataxia and ataxia.afflictions and ataxia.afflictions.aeon then dHold("we have aeon: no attack") return end

    -- Don't act if paralysed
    if ataxia and ataxia.afflictions and ataxia.afflictions.paralysis then dHold("we are paralysed: no attack") return end

    -- Rebound hold gate
    if reboundHold and reboundHold.gate(depthswalker.dispatch) then
        if whyLive() then pcall(reboundBody) end
        return
    end

    -- RESET STATE: Clear bellwortComplete when target changes or new fight detected
    if depthswalker.state.lastTarget ~= target then
        depthswalker.state.bellwortComplete = false
        depthswalker.state.lastTarget = target
        depthswalker.state.madCapAt = nil
        depthswalker.state.attunedTo = nil   -- an attunement belongs to one target
        -- A shadow, and the mana/health readings, belong to one target too.
        -- haveshadow used to survive a kill or a switch (only mutilate and
        -- login cleared it), so the next target skipped its shadow phase and
        -- could be MUTILATED with no shadow taken (v4.7.372, deep review).
        haveshadow = false
        php, pm = 100, 100
    end
    -- Also reset if no DW affs on target (fresh fight, they reset or new target)
    if depthswalker.countDWAffsInt() == 0 then
        depthswalker.state.bellwortComplete = false
    end

    -- Initialize defaults
    if not php then php = 100 end
    if not pm then pm = 100 end

    -- Initialize envenomList global (triggers read this to know which venom was applied)
    envenomList = {}

    -- Sync shadow state from global (set by triggers)
    depthswalker.state.haveShadow = haveshadow or false
    depthswalker.state.distorted = depdistort or false

    -- Check locks
    if checkTargetLocksV3 then
        checkTargetLocksV3()
    elseif checkTargetLocks then
        checkTargetLocks()
    end

    -- Select instill, venom, timeloop, attune
    depthswalker.selections.instill = depthswalker.selectInstill()
    depthswalker.selections.venom = depthswalker.selectVenom()
    depthswalker.selections.useTimeloop = depthswalker.shouldTimeloop()

    -- Populate envenomList for triggers (unless using timeloop = no venom)
    if not depthswalker.selections.useTimeloop and depthswalker.selections.venom then
        table.insert(envenomList, depthswalker.selections.venom)
    end

    -- Attune selection by mode
    if depthswalker.state.mode == "madpression" then
        depthswalker.selections.attune = "madness"
    else
        depthswalker.selections.attune = "degeneration"
    end

    -- Attack echo (always shows) and debug echo (if enabled)
    depthswalker.attackEcho()
    depthswalker.debugEcho()

    -- Shield check: strip shield instead of attacking
    if depthswalker.needShieldStrip() then
        local cmd = depthswalker.handleShield()
        send("wield left " .. ataxia_scythe() .. ";wield right dagger;wipe " .. ataxia_scythe() .. ";queue addclear free " .. cmd)
        if whyLive() then pcall(pickBody, "shadow strike") end
        return
    end

    -- Build and send attack
    local atk = depthswalker.buildAttack()
    send("wield left " .. ataxia_scythe() .. ";wield right shield;wipe " .. ataxia_scythe() .. ";queue addclear free " .. atk)
    -- The decision log: the pick, with the finishers, phases, Instills and venoms it looked at.
    if whyLive() then pcall(pickBody, why.act or "reap") end
end

--------------------------------------------------------------------------------
-- MODE SETTERS
--------------------------------------------------------------------------------

function depthswalker.setMode(mode)
    local validModes = {lock = true, damage = true, dictate = true, madpression = true, group = true}
    if not validModes[mode] then
        if ataxiaEcho then
            ataxiaEcho("[DW] Invalid mode: " .. tostring(mode) .. ". Valid: lock, damage, dictate, madpression, group")
        end
        return
    end
    depthswalker.state.mode = mode
    if ataxiaEcho then
        ataxiaEcho("[DW] Mode set to: " .. mode)
    end
end

--------------------------------------------------------------------------------
-- DEBUG / STATUS
--------------------------------------------------------------------------------

-- Attack echo - ALWAYS shows attack info (like Infernal/Shikudo offenses)
function depthswalker.attackEcho()
    local sel = depthswalker.selections
    local inst = sel.instill or "?"
    local ven = sel.venom or "?"
    local chrono = sel.useTimeloop and "<magenta>LOOP<reset>" or "assert"
    local phase = sel.phase or depthswalker.state.mode
    local mode = depthswalker.state.mode:upper()

    -- Phase color
    local phaseColor = "<cyan>"
    if phase == "kelp" then phaseColor = "<green>"
    elseif phase == "shadow" then phaseColor = "<yellow>"
    elseif phase == "bellwort" then phaseColor = "<magenta>"
    elseif phase == "damage" then phaseColor = "<red>"
    end

    -- DW affs summary for damage mode
    local dwInfo = ""
    if depthswalker.state.mode == "damage" or depthswalker.state.mode == "group" then
        local clum = depthswalker.hasAff("clumsiness") and "<green>C<reset>" or "<red>c<reset>"
        local wear = depthswalker.hasAff("weariness") and "<green>W<reset>" or "<red>w<reset>"
        local para = depthswalker.hasAff("paralysis") and "<green>P<reset>" or "<red>p<reset>"
        local par = depthswalker.hasAff("parasite") and "<green>p<reset>" or "<red>-<reset>"
        local hl = depthswalker.hasAff("healthleech") and "<green>h<reset>" or "<red>-<reset>"
        local ml = depthswalker.hasAff("manaleech") and "<green>m<reset>" or "<red>-<reset>"
        local shad = depthswalker.state.haveShadow and "<green>SHADOW<reset>" or "<red>no shadow<reset>"
        dwInfo = " | Degen:[" .. clum .. wear .. para .. "] Leach:[" .. par .. hl .. ml .. "] " .. shad
    else
        -- Per-Instill ladders (* = capstone next) for the capstone routes
        dwInfo = " | " .. depthswalker.stageSummary()
    end

    cecho("\n<cyan>[DW:" .. mode .. "]<reset> " .. phaseColor .. phase:upper() .. "<reset>"
        .. " | <green>" .. inst .. "<reset>/" .. ven
        .. " | " .. chrono
        .. dwInfo .. "\n")
end

-- Verbose debug echo - shows full details (toggle with dwd)
function depthswalker.debugEcho()
    if not depthswalker.config.debugEcho then return end

    local sys = depthswalker.getTrackingSystem()
    -- Per-Instill ladders; * = that Instill's capstone is the next application
    local capStr = depthswalker.stageSummary()

    -- Key lock affs
    local lockAffs = {"asthma", "slickness", "paralysis", "impatience", "anorexia", "recklessness"}
    local stuck = {}
    for _, aff in ipairs(lockAffs) do
        if depthswalker.hasAff(aff) then
            stuck[#stuck + 1] = aff
        end
    end
    local stuckStr = #stuck > 0 and table.concat(stuck, ", ") or "none"

    cecho("<cyan>[DW DEBUG]<reset> Cap: <yellow>" .. capStr
        .. "<reset> | Stuck(<cyan>" .. sys .. "<reset>): <red>" .. stuckStr .. "<reset>\n")
end

function depthswalker.status()
    local sys = depthswalker.getTrackingSystem()
    local locks = depthswalker.getLocks()
    local dwCount = depthswalker.countDWAffsInt()
    local dictThresh = depthswalker.getDictateThreshold()
    local age = depthswalker.getAge()

    echo("\n=== Depthswalker Offense Status ===\n")
    echo("  Mode: " .. depthswalker.state.mode .. "\n")
    echo("  Tracking: " .. sys .. "\n")
    echo("  Age: " .. age .. "\n")
    echo("  Shadow: " .. tostring(depthswalker.state.haveShadow) .. "\n")
    echo("  DW Affs: " .. dwCount .. "\n")
    echo("  Assess per attack: " .. tostring(depthswalker.config.assess) .. " (dwassess on|off)\n")
    echo("  Attune per attack: " .. tostring(depthswalker.config.attuneEvery) .. " (dwattune on|off)\n")
    echo("  Instill ladders (* = capstone next): " .. depthswalker.stageSummary() .. "\n")
    echo("  Dictate Threshold: " .. dictThresh .. "% (target mana: " .. (pm or "?") .. "%)\n")
    echo("  Can Dictate: " .. tostring(depthswalker.canDictate()) .. "\n")
    echo("  Softlock: " .. string.format("%.0f%%", locks.softlock * 100) .. "\n")
    echo("  Hardlock: " .. string.format("%.0f%%", locks.hardlock * 100) .. "\n")
    echo("  Truelock: " .. string.format("%.0f%%", locks.truelock * 100) .. "\n")
    echo("  Scythe ID: " .. ataxia_scythe() .. "\n")
    echo("  Can Timeloop: " .. tostring(depthswalker.canTimeloop()) .. "\n")

    -- DW afflictions on target
    echo("\n  DW Afflictions on target:\n")
    local anyDW = false
    for _, aff in ipairs(depthswalker.DW_AFFS) do
        if depthswalker.hasAff(aff) then
            local prob = depthswalker.getAffProb(aff)
            echo("    " .. aff .. ": " .. string.format("%.0f%%", prob * 100) .. "\n")
            anyDW = true
        end
    end
    if not anyDW then
        echo("    (none)\n")
    end

    -- Current selections
    local sel = depthswalker.selections
    echo("\n  Phase: " .. (sel.phase or "init") .. "\n")
    if sel.instill then
        echo("  Last Instill: " .. sel.instill .. "\n")
    end
    if sel.venom then
        echo("  Last Venom: " .. sel.venom .. "\n")
    end
    echo("====================================\n")
end
