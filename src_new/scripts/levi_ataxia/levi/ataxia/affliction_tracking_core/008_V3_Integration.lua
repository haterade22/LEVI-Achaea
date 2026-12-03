--[[mudlet
type: script
name: V3 Integration
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- Affliction Tracking Core
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[mudlet
type: script
name: Affliction Tracking V3 - Integration
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- Combat
- Affliction Tracking V3
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    Affliction Tracking V3 - Integration Layer

    V3 is now the sole tracking system. This module provides:
    - Backward-compatible wrapper functions (delegate to V3)
    - Verification signal handlers (smoke, fumble, etc.)
    - Probabilistic lock detection
    - V2 compatibility stubs
    - Debug/display functions
]]--

-- ============================================
-- WRAPPER FUNCTIONS (Backward Compatibility)
-- ============================================

-- Main wrapper for herb cure detection
function targetAteWrapper(herb)
    -- Eating any herb proves no anorexia (erAff now calls removeAffV3 internally)
    erAff("anorexia")
    onHerbCureV3(herb)
end

-- Wrapper for adding afflictions (delegates to tarAffed which calls applyAffV3)
function tarAffedWrapper(...)
    tarAffed(...)
end

-- Wrapper for removing afflictions (delegates to erAff which calls removeAffV3)
function erAffWrapper(aff)
    erAff(aff)
end

-- Wrapper for checking afflictions (delegates to haveAff which calls haveAffV3)
function haveAffWrapper(aff)
    return haveAff(aff)
end

-- ============================================
-- VERIFICATION SIGNAL HANDLERS
-- ============================================

-- The line for a cure the tracker refuses as an illusion: the target's clock for that cure is
-- still running. These calls went to ataxia.decho, which nothing defines, so no ILLUSION line
-- ever printed. Shown under the same switch as the other [V3] lines (affConfigV3.debugEcho).
local function illusionEcho(msg)
    if ataxiaEcho and affConfigV3 and affConfigV3.debugEcho then
        ataxiaEcho("[V3] ILLUSION: " .. msg)
    end
end

-- Target smoked - proves asthma is ABSENT (can't smoke with asthma)
function onTargetSmokeV3()
    if canTargetCureV3 and not canTargetCureV3("pipe") then
        illusionEcho("target smoked while on pipe balance")
        return
    end
    collapseAffAbsentV3("asthma")
    killNegativeConfirmV3()
end

-- Target fumbled - proves clumsiness is PRESENT
function onTargetFumbleV3()
    collapseAffPresentV3("clumsiness")
    killNegativeConfirmV3()
end

-- Target vomited - proves nausea is PRESENT
function onTargetVomitV3()
    collapseAffPresentV3("nausea")
    killNegativeConfirmV3()
end

-- Target slipped on slickness - proves slickness is PRESENT
function onTargetSlickFailV3()
    collapseAffPresentV3("slickness")
    killNegativeConfirmV3()
end

-- Target couldn't act due to paralysis - proves paralysis is PRESENT
function onTargetParalysisBlockV3()
    collapseAffPresentV3("paralysis")
end

-- Target stumbled (dizziness) - proves dizziness is PRESENT
function onTargetStumbleV3()
    collapseAffPresentV3("dizziness")
end

-- Target had a seizure - proves epilepsy is PRESENT
function onTargetSeizureV3()
    collapseAffPresentV3("epilepsy")
end

-- Target acted stupidly - proves stupidity is PRESENT
function onTargetStupidActionV3()
    collapseAffPresentV3("stupidity")
end

-- Target fled randomly (paranoia) - proves paranoia is PRESENT
function onTargetParanoiaFleeV3()
    collapseAffPresentV3("paranoia")
end

-- Target applied salve successfully - proves slickness is ABSENT
-- Trigger 396 calls this for every application line. On a body, skin, head, arms or legs line,
-- 391, 392 or 395 ran first in the same pass and onSalveCureV3 (007) has charged it already:
-- slickness, the pending guess, the salve clock. That clock is this application's own, so it is
-- not one on salve balance (salveChargedAtV3, set there). Only what they leave (a torso line, a
-- restoration under hypothermia, a calcified torso or a damaged head) is charged here.
function onTargetApplySalveV3()
    if salveChargedAtV3 and getEpoch() - salveChargedAtV3 < 0.1 then return end
    if target_salveBluff and target_salveBluff() then return end
    if canTargetCureV3 and not canTargetCureV3("salve") then
        illusionEcho("target applied salve while on salve balance")
        return
    end
    collapseAffAbsentV3("slickness")
    killNegativeConfirmV3()
    startCureBalanceV3("salve")
end

-- Target applied restoration successfully - proves slickness is ABSENT
function onTargetApplyRestorationV3()
    if canTargetCureV3 and not canTargetCureV3("restoration") then
        illusionEcho("target applied restoration while on restoration balance")
        return
    end
    collapseAffAbsentV3("slickness")
    killNegativeConfirmV3()
    startCureBalanceV3("restoration")
end

-- Target ate something - proves anorexia is ABSENT
function onTargetAteV3()
    if canTargetCureV3 and not canTargetCureV3("herb") then
        -- Target ate while on herb balance — likely illusion
        illusionEcho("target ate while on herb balance")
        return
    end
    collapseAffAbsentV3("anorexia")
    killNegativeConfirmV3()
    startCureBalanceV3("herb")
end

-- Target showed impatience - proves impatience is PRESENT
function onTargetImpatienceV3()
    collapseAffPresentV3("impatience")
end

-- Target showed dementia signs - proves dementia is PRESENT
function onTargetDementiaV3()
    collapseAffPresentV3("dementia")
end

-- Target showed confusion - proves confusion is PRESENT
function onTargetConfusionV3()
    collapseAffPresentV3("confusion")
end

-- Target writhed - start writhe balance timer
function onTargetWritheV3()
    if startCureBalanceV3 then startCureBalanceV3("writhe") end
end

-- ============================================
-- PROBABILISTIC LOCK DETECTION
-- ============================================

-- Check for locks with probability display
function checkTargetLocksV3()
    -- Calculate lock probabilities
    local softlockAffs = {"anorexia", "asthma", "slickness"}
    local softlockProb = getStateProbabilityV3(softlockAffs)

    local hardlockAffs = {"anorexia", "asthma", "slickness", "impatience"}
    local hardlockProb = getStateProbabilityV3(hardlockAffs)

    local truelockAffs = {"anorexia", "asthma", "slickness", "impatience", "paralysis"}
    local truelockProb = getStateProbabilityV3(truelockAffs)

    -- Display based on thresholds
    local threshold = 0.3  -- 30% to show

    if truelockProb >= threshold then
        if truelockProb >= 0.9 then
            cecho("\n<red>[TRUELOCK: " .. math.floor(truelockProb * 100) .. "%]<reset>")
        else
            cecho("\n<orange>[TRUELOCK: " .. math.floor(truelockProb * 100) .. "%]<reset>")
        end
    elseif hardlockProb >= threshold then
        if hardlockProb >= 0.9 then
            cecho("\n<orange>[HARDLOCK: " .. math.floor(hardlockProb * 100) .. "%]<reset>")
        else
            cecho("\n<yellow>[HARDLOCK: " .. math.floor(hardlockProb * 100) .. "%]<reset>")
        end
    elseif softlockProb >= threshold then
        if softlockProb >= 0.9 then
            cecho("\n<yellow>[SOFTLOCK: " .. math.floor(softlockProb * 100) .. "%]<reset>")
        else
            cecho("\n<yellow>[SOFTLOCK: " .. math.floor(softlockProb * 100) .. "%]<reset>")
        end
    end
end

-- Get detailed lock status
function getLockStatusV3()
    return {
        softlock = getStateProbabilityV3({"anorexia", "asthma", "slickness"}),
        hardlock = getStateProbabilityV3({"anorexia", "asthma", "slickness", "impatience"}),
        truelock = getStateProbabilityV3({"anorexia", "asthma", "slickness", "impatience", "paralysis"}),
    }
end

-- ============================================
-- ALIAS COMMANDS (for user convenience)
-- ============================================

-- Show current V3 state
function v3status()
    showBranchesV3()

    local locks = getLockStatusV3()
    if locks then
        echo("\nLock Probabilities:\n")
        echo(string.format("  Softlock: %.1f%%\n", locks.softlock * 100))
        echo(string.format("  Hardlock: %.1f%%\n", locks.hardlock * 100))
        echo(string.format("  Truelock: %.1f%%\n", locks.truelock * 100))
    end
end

-- Show affliction probabilities
function v3probs()
    showAffProbsV3()
end

-- ============================================
-- TREE / FOCUS HANDLING
-- ============================================

-- Canonical tree-curable affliction list (was treeCurableAffsV2, now owned by V3)
-- The pool is every affliction that the tracker can hold and that the game's AFFLICTION SHOW marks
-- "NoRandomCure: No" (kb/raw/live/affliction_show/<aff>.txt). Order matters only for the broken
-- limbs (ataxia_targetTreeV3, curing/002). onTargetTreeV3 gives each candidate an equal share.
-- Out of the pool:
--   every affliction that the game marks NoRandomCure, and the damaged (level-2) limbs among them;
--   burning and the fractures (crackedribs, wristfractures, ...): they come in levels or stacks,
--   and V3 holds each as one affliction, so it cannot take off one level.
treeCurableAffsV3 = {
    "paralysis", "slickness", "anorexia", "asthma", "sensitivity",
    "clumsiness", "weariness", "epilepsy", "haemophilia", "nausea",
    "dizziness", "shyness", "stupidity", "confusion", "dementia",
    "paranoia", "hallucinations", "impatience", "hypersomnia", "addiction",
    "darkshade",
    -- v4.7.416: the tree cured these in Mystor's logs (healthleech, a level-1 broken limb) and in a
    -- Runewarden's (blackout), and the game's AFFLICTION SHOW does not mark any of them NoRandomCure.
    -- Damaged (level-2) limbs ARE NoRandomCure, so they stay out.
    "healthleech", "brokenleftleg", "brokenrightleg", "brokenleftarm", "brokenrightarm", "blackout",
    -- 2026-11-07 Serpent spar: the 50 below were missing. Saibel's tree at 16:47:26.296
    -- (kb/raw/logs/ours/2026-11-07_164635_Saibel.log:422) most likely took recklessness (INFERRED, CONFLICTS #65), her only affliction
    -- then: paralysis was eaten 0.2 s before, and pinshot is NoRandomCure. The tracker kept the
    -- recklessness for 5 more rounds. Grouped by the cure the game gives.
    -- Lobelia/argentum (several also focus):
    "recklessness", "masochism", "hypochondria", "vertigo", "fratricide", "agoraphobia",
    "claustrophobia", "loneliness", "guilt", "spiritburn", "tenderskin",
    -- Goldenseal/plumbum:
    "depression", "sandfever", "fulminated", "mycalium", "shadowmadness",
    -- Ginseng/ferrum, kelp/aurum, bloodroot/magnesium:
    "lethargy", "flushings", "scytherus", "parasite", "rebbies", "pyramides",
    -- Bellwort/cuprum (lovers, pacified and peace also focus):
    "timeloop", "justice", "retribution", "generosity", "lovers", "pacified", "peace",
    "indifference", "diminished",
    -- Smoke (valerian/realgar, elm/cinnabar):
    "disloyalty", "manaleech", "hellsight", "aeon", "deadening", "tension", "dazed", "earworm",
    "unweavingspirit",
    -- Salves (mending, epidermal, caloric) and the immunity sip:
    "crushedthroat", "dazzled", "slashedthroat", "stuttering", "itching", "selarnia",
    "frozen", "shivering", "frostbite", "voyria"
}
-- Backward compat alias
treeCurableAffsV2 = treeCurableAffsV3

-- Canonical focus-curable affliction list (was focusCurableAffsV2, now owned by V3)
-- What FOCUS can cure, per the game's WHATCURES (v4.7.371). Removed:
-- impatience (it BLOCKS focus -- a focus that happened proves it absent, which
-- onTargetFocusV3 settles before it branches, instead of letting impatience soak
-- up a share of the cure), addiction (ginseng), hypersomnia (ash) and feeble
-- (not in the game's list). Added: agoraphobia, claustrophobia, lovers,
-- pacified, peace. The first entries keep their old order.
focusCurableAffsV3 = {
    "stupidity", "anorexia", "epilepsy", "masochism",
    "recklessness", "dizziness", "shyness", "confusion", "dementia",
    "paranoia", "hallucinations", "loneliness", "vertigo", "stuttering",
    "agoraphobia", "claustrophobia", "lovers", "pacified", "peace",
}
-- Backward compat alias
focusCurableAffsV2 = focusCurableAffsV3

-- Handle target using tree tattoo (cures random physical aff)
function onTargetTreeV3()
    if canTargetCureV3 and not canTargetCureV3("tree") then
        illusionEcho("target used tree while on tree balance")
        return
    end
    -- Paralysis blocks the tree (kb/afflictions/cure-channels.md:24), so a tree that happened
    -- proves it absent, as a focus does impatience: the branches that hold it are ruled out, and it
    -- is not one of the things the tree cured. Done here whatever tAffs says: the sync clears
    -- tAffs.paralysis once V3 drops under 30%, and a 22% paralysis used to take a share of the cure.
    proveAffAbsentV3("paralysis")
    local treeCurable = treeCurableAffsV3

    local newStates = {}

    for _, state in ipairs(afflictionStatesV3) do
        local candidates = {}
        for _, aff in ipairs(treeCurable) do
            if state.affs[aff] then
                table.insert(candidates, aff)
            end
        end

        if #candidates == 0 then
            table.insert(newStates, state)
        elseif #candidates == 1 then
            state.affs[candidates[1]] = nil
            table.insert(newStates, state)
        else
            local probEach = state.prob / #candidates
            for _, aff in ipairs(candidates) do
                local branch = {affs = {}, prob = probEach}
                for k, v in pairs(state.affs) do branch.affs[k] = v end
                branch.affs[aff] = nil
                table.insert(newStates, branch)
            end
        end
    end

    afflictionStatesV3 = newStates
    deduplicateStatesV3()
    pruneStatesV3()
    rebuildCacheV3()
    syncToOldSystemV3()
    updateAffDisplayV3()

    if ataxiaEcho and affConfigV3.debugEcho then
        ataxiaEcho("[V3] Tree used - branched to " .. #afflictionStatesV3 .. " states")
    end

    startCureBalanceV3("tree")
    killNegativeConfirmV3()
end

-- Handle target using focus (cures random mental aff)
function onTargetFocusV3()
    if canTargetCureV3 and not canTargetCureV3("focus") then
        illusionEcho("target focused while on focus balance")
        return
    end
    -- Focus is blocked by confirmed impatience: every branch holds it. Not a probability >= 1.0
    -- compare, which a sum a few ulps under 1 failed (isAffCertainV3, 007), so the focus then
    -- stripped a certain impatience and took a cure as well.
    if isAffCertainV3 and isAffCertainV3("impatience") then
        return
    end
    -- Impatience blocks focus, so a focus that happened proves it absent: the branches that hold it
    -- are ruled out, and it is not one of the things the focus cured.
    collapseAffAbsentV3("impatience")
    local focusCurable = focusCurableAffsV3

    local newStates = {}

    for _, state in ipairs(afflictionStatesV3) do
        local candidates = {}
        for _, aff in ipairs(focusCurable) do
            if state.affs[aff] then
                table.insert(candidates, aff)
            end
        end

        if #candidates == 0 then
            table.insert(newStates, state)
        elseif #candidates == 1 then
            state.affs[candidates[1]] = nil
            table.insert(newStates, state)
        else
            local probEach = state.prob / #candidates
            for _, aff in ipairs(candidates) do
                local branch = {affs = {}, prob = probEach}
                for k, v in pairs(state.affs) do branch.affs[k] = v end
                branch.affs[aff] = nil
                table.insert(newStates, branch)
            end
        end
    end

    afflictionStatesV3 = newStates
    deduplicateStatesV3()
    pruneStatesV3()
    rebuildCacheV3()
    syncToOldSystemV3()
    updateAffDisplayV3()

    if ataxiaEcho and affConfigV3.debugEcho then
        ataxiaEcho("[V3] Focus used - branched to " .. #afflictionStatesV3 .. " states")
    end

    startCureBalanceV3("focus")
    killNegativeConfirmV3()
end

-- ============================================
-- PASSIVE CURE HANDLING
-- ============================================

-- Pool of afflictions curable by passive abilities: the tree's pool above (the game's random-
-- curable set), voyria first. It was the old tSingleRandom/tMultipleRandom list, which missed 25
-- random-curable afflictions the tree pool took in after the 2026-11-07 spar (masochism,
-- fratricide, shadowmadness, dementia and more) and named "pacifism", which is no affliction
-- (the key is "pacified"). A passive over masochism and asthma then always took the asthma. The
-- broken limbs keep the tree's order (left leg, right leg, left arm, right arm), which
-- onPassiveCureV3's limb fallback reads. A literal, not a copy of the tree's table:
-- tools/kb_affliction_db.py reads both pools from this file's text.
passiveCurableAffsV3 = {
    "voyria",  -- Highest priority: passive cures cure voyria FIRST if present
    "paralysis", "slickness", "anorexia", "asthma", "sensitivity",
    "clumsiness", "weariness", "epilepsy", "haemophilia", "nausea",
    "dizziness", "shyness", "stupidity", "confusion", "dementia",
    "paranoia", "hallucinations", "impatience", "hypersomnia", "addiction",
    "darkshade",
    "healthleech", "brokenleftleg", "brokenrightleg", "brokenleftarm", "brokenrightarm", "blackout",
    "recklessness", "masochism", "hypochondria", "vertigo", "fratricide", "agoraphobia",
    "claustrophobia", "loneliness", "guilt", "spiritburn", "tenderskin",
    "depression", "sandfever", "fulminated", "mycalium", "shadowmadness",
    "lethargy", "flushings", "scytherus", "parasite", "rebbies", "pyramides",
    "timeloop", "justice", "retribution", "generosity", "lovers", "pacified", "peace",
    "indifference", "diminished",
    "disloyalty", "manaleech", "hellsight", "aeon", "deadening", "tension", "dazed", "earworm",
    "unweavingspirit",
    "crushedthroat", "dazzled", "slashedthroat", "stuttering", "itching", "selarnia",
    "frozen", "shivering", "frostbite"
}

-- Handle passive ability curing N random afflictions (branching model)
function onPassiveCureV3(numCures)
    if not numCures or numCures < 1 then return end

    local pool = passiveCurableAffsV3
    local allCandidates = {}

    -- v4.7.420: with V3 on, trigger 318 no longer erases the passive's cure, so this is its only
    -- charge, and it does the two other things that erase did. (1) The four level-1 broken limbs
    -- are in the pool but simple-tracked (007), so no branch holds them: a cure round that finds
    -- no candidate in any branch takes the first present limb in the pool's order (left leg, right
    -- leg, left arm, right arm, the order the erase took them in). Beside a branch candidate the
    -- limb stays, as on the tree (ataxia_targetTreeV3, curing/002), since V3 cannot branch it.
    -- (2) What the cure made certain is reported, below. With V3 off, 318 still erases and does
    -- both, so neither is done here.
    -- held: the tracker believed it (tAffs, or 30% or more), so its cure is one to report. One
    -- it only guessed at, a 1-2% branch the split pushed under 1%, is dropped without a report,
    -- as on the tree (ataxia_targetTreeV3, curing/002).
    local had, held, limbs, taken = {}, {}, {}, {}
    if affConfigV3.enabled then
        for _, aff in ipairs(pool) do
            if simpleAffsV3[aff] then
                limbs[#limbs + 1] = aff
            elseif getAffProbabilityV3(aff) > 0 then
                had[#had + 1] = aff
                held[aff] = (tAffs and tAffs[aff] == true) or getAffProbabilityV3(aff) >= 0.3
            end
        end
    end

    for cure = 1, numCures do
        local newStates = {}
        local roundCandidates = {}

        for _, state in ipairs(afflictionStatesV3) do
            local candidates = {}
            for _, aff in ipairs(pool) do
                if state.affs[aff] then
                    table.insert(candidates, aff)
                    roundCandidates[aff] = true
                end
            end

            if #candidates == 0 then
                table.insert(newStates, state)
            elseif #candidates == 1 then
                state.affs[candidates[1]] = nil
                table.insert(newStates, state)
            else
                local probEach = state.prob / #candidates
                for _, aff in ipairs(candidates) do
                    local branch = {affs = {}, prob = probEach}
                    for k, v in pairs(state.affs) do branch.affs[k] = v end
                    branch.affs[aff] = nil
                    table.insert(newStates, branch)
                end
            end
        end

        for aff, _ in pairs(roundCandidates) do
            allCandidates[aff] = true
        end
        if not next(roundCandidates) and limbs[#taken + 1] then
            taken[#taken + 1] = limbs[#taken + 1]
            allCandidates[taken[#taken]] = true
        end

        afflictionStatesV3 = newStates

        if cure < numCures then
            deduplicateStatesV3()
            -- Each round expands every branch. Past the cap, trim before the next one: a second
            -- Dragonheal over 14 + 4 afflictions took about 0.5 s in Lua 5.1, in one trigger. Only
            -- past the cap, so the 1% floor does not run mid-expansion on a board that fits.
            if #afflictionStatesV3 > affConfigV3.maxStates then pruneStatesV3() end
        end
    end

    deduplicateStatesV3()
    pruneStatesV3()
    rebuildCacheV3()
    syncToOldSystemV3()
    updateAffDisplayV3()
    killNegativeConfirmV3()

    -- Through the public API (017), as the tree does: a candidate this cure took from every branch
    -- raises "target cured aff" (the fight log's feed of target cures) and stops a timed clock, and
    -- a taken limb leaves simpleAffsV3 the same way. A cure V3 only branched over is a guess and is
    -- not reported; the old erase reported its guess.
    if ataxia_tarAffFaded then
        for _, aff in ipairs(had) do
            if getAffProbabilityV3(aff) < 0.01 then
                if held[aff] then ataxia_tarAffFaded(aff) else removeAffV3(aff) end
            end
        end
        for _, limb in ipairs(taken) do ataxia_tarAffFaded(limb) end
    end

    if ataxiaEcho and affConfigV3.debugEcho then
        local candList = {}
        for aff, _ in pairs(allCandidates) do
            table.insert(candList, aff)
        end

        if #candList == 0 then
            ataxiaEcho("[V3] Passive cure (" .. numCures .. ") - no curable affs tracked")
        elseif #candList == 1 then
            ataxiaEcho("[V3] Passive cure (" .. numCures .. ") - cured: " .. candList[1])
        else
            local candStr = table.concat(candList, ", ")
            ataxiaEcho("[V3] Passive cure (" .. numCures .. ") - candidates: " .. candStr .. " (branched to " .. #afflictionStatesV3 .. " states)")
        end
    end
end

-- ============================================
-- V2 COMPATIBILITY STUBS
-- Route straggler V2 calls to V3
-- ============================================

function addAffV2(aff) if applyAffV3 then applyAffV3(aff) end end
function removeAffV2(aff) if removeAffV3 then removeAffV3(aff) end end
function haveAffV2(aff) return haveAffV3 and haveAffV3(aff) or false end
function confirmAffV2(aff) if aff and applyAffV3 then applyAffV3(aff) end end
function haveConfirmedAffV2(aff) return haveAffV3 and haveAffV3(aff) or false end
function stackAffV2(aff) if applyAffV3 then applyAffV3(aff) end end
function getStackCountV2(aff) return haveAffV3 and haveAffV3(aff) and 1 or 0 end
function hasMultipleStacksV2(aff) return false end
function targetAteV2(herb) if onHerbCureV3 then onHerbCureV3(herb) end end
function onTargetTreeV2(t) onTargetTreeV3() end
function onTargetFocusV2(t) onTargetFocusV3() end
function resetAffsV2() resetStatesV3() end
function debugAffsV2() showBranchesV3() end
function backtrackCureV2(a) return false end
function clearPendingGuessesV2() end
function updateAffDisplayV2() updateAffDisplayV3() end
function reduceCureTypeAffCertaintyV2() end
function reduceRandomAffCertaintyV2() end
function onBloodrootApplyConfirmV2() end
tAffsV2 = tAffsV2 or {}
tAffStacksV2 = tAffStacksV2 or {}

-- Legacy toggle stubs (V3 is always on)
function isV3Active() return true end
function getCurrentTrackingSystem() return "V3" end
function enableV3() end
function disableV3() end
function toggleV3() end

-- ============================================
-- DIAGNOSE HANDLER
-- ============================================

-- Collapse all branches into a single verified state from DIAGNOSE output
function onDiagnoseV3(diagnosedAffs)
    if not afflictionStatesV3 then return end
    -- diagnosedAffs is a table like {"paralysis", "asthma", "clumsiness"}
    -- or a set like {paralysis = true, asthma = true}

    -- Build the verified state
    local verifiedAffs = {}
    if diagnosedAffs then
        -- Handle both array and set formats
        if #diagnosedAffs > 0 then
            -- Array format
            for _, aff in ipairs(diagnosedAffs) do
                verifiedAffs[aff] = true
            end
        else
            -- Set format
            for aff, val in pairs(diagnosedAffs) do
                if val then verifiedAffs[aff] = true end
            end
        end
    end

    -- Collapse to single branch
    afflictionStatesV3 = {{affs = verifiedAffs, prob = 1.0}}

    -- Rebuild cache
    if rebuildCacheV3 then rebuildCacheV3() end
    if syncToOldSystemV3 then syncToOldSystemV3() end
    if updateAffDisplayV3 then updateAffDisplayV3() end

    -- Kill any pending negative confirmations since we now have ground truth
    if killNegativeConfirmV3 then killNegativeConfirmV3() end
end

-- ============================================
-- DISCONNECTION HANDLER
-- ============================================

registerAnonymousEventHandler("sysDisconnectionEvent", function()
    if resetStatesV3 then resetStatesV3() end
    if resetCureBalancesV3 then resetCureBalancesV3() end
    if killNegativeConfirmV3 then killNegativeConfirmV3() end
    if resetBurningLevelV3 then resetBurningLevelV3() end
    if resetTargetDefensesV3 then resetTargetDefensesV3() end
    if resetAffTimestampsV3 then resetAffTimestampsV3() end
    if resetPassiveCooldownsV3 then resetPassiveCooldownsV3() end
end)
