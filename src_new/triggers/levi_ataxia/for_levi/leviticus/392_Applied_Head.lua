--[[mudlet
type: trigger
name: Applied Head
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Remove Afflictions
- Groups
attributes:
  isActive: 'yes'
  isFolder: 'no'
  isTempTrigger: 'no'
  isMultiline: 'no'
  isPerlSlashGOption: 'no'
  isColorizerTrigger: 'no'
  isFilterTrigger: 'no'
  isSoundTrigger: 'no'
  isColorTrigger: 'no'
  isColorTriggerFg: 'no'
  isColorTriggerBg: 'no'
triggerType: 0
conditonLineDelta: 0
mStayOpen: 0
mCommand: ''
packageName: ''
mFgColor: '#ff0000'
mBgColor: '#ffff00'
mSoundFile: ''
colorTriggerFgColor: '#000000'
colorTriggerBgColor: '#000000'
patterns:
- pattern: ^(\w+) takes some salve from a vial and rubs it on \w+ head.$
  type: 1
]]--

if isTargeted(matches[2]) then
    if passiveFailsafe then restorePassiveCure() end
    -- Before the erase, which would leave the branches this proof rules out standing (007).
    if proveAffAbsentV3 then proveAffAbsentV3("slickness", "salve") end
    erAff("slickness")

    -- A row inside a restoration is probably a bluff (target_salveBluff, limb_management/007): no
    -- throat and no second restoration. The tracker still takes its small share of a real cure.
    if target_salveBluff and target_salveBluff() then
        if onSalveCureV3 then onSalveCureV3("head") end
        erAff("bloodfire")
        targetIshere = true
        return
    end

    -- ==== CRUSHEDTHROAT TRACKING ====
    -- getEpoch(), not os.clock(): Lua 5.1 defines os.clock as CPU time, which matches wall
    -- time only under Windows' C runtime (v4.7.419).
    local now = getEpoch()
    if ataxiaTemp.crushedCheck.pending then
        if now - ataxiaTemp.crushedCheck.lastApply < 1.2 then
            -- confirmed mending, cure crushedthroat
            if haveAff("crushedthroat") then
                erAff("crushedthroat")
            end
            -- cancel pending timer
            if ataxiaTemp.crushedCheck.timer then killTimer(ataxiaTemp.crushedCheck.timer) end
            ataxiaTemp.crushedCheck.pending = false
            ataxiaTemp.crushedCheck.timer = nil
            target_salveBal(1.1)
        end
    end

    -- record this head apply as pending
    ataxiaTemp.crushedCheck.pending = true
    ataxiaTemp.crushedCheck.lastApply = now
    if ataxiaTemp.crushedCheck.timer then killTimer(ataxiaTemp.crushedCheck.timer) end
    ataxiaTemp.crushedCheck.timer = tempTimer(1.5, function()
        ataxiaTemp.crushedCheck.pending = false
        ataxiaTemp.crushedCheck.timer = nil
    end)

    -- ==== HEAD BREAK HANDLING ====
    -- The head's damage from the limb counter (lb, limb/002), read before this application
    -- changes it: lb.salve (trigger limb/003) resets a broken head 4.0 s after the line. This read
    -- the global tLimbs, which nothing defines since it was removed, so every head application
    -- raised an error here and the head cure below never ran.
    local L = lb and lb[target] and lb[target].hits
    local head = (L and L.head) or 0
    local salvetimer = false
    if head >= 100 then
        salvetimer = 4 * (target_salveSlow and target_salveSlow() or 1)
        local who, level = target, head >= 200 and "lvl 3 -> lvl 2" or "lvl 2"
        if ataxiaTemp.headRestore then killTimer(ataxiaTemp.headRestore) end
        -- target_salveBluff takes this timer away when the row after this one says that it was a mending.
        -- 3.7 of the 4 s, as the limbs' timer: a real next row must find this one done.
        ataxiaTemp.headRestore = tempTimer(salvetimer * 0.925, function()
            ataxiaTemp.headRestore = nil
            if target ~= who then return end
            erAff("mangledhead")
            ataxia_boxEcho("they cured Head Damage (" .. level .. ")", "DodgerBlue")
        end)
    end

    if salvetimer then
        target_salveBal(salvetimer)
        -- With a short head cure to make as well (epidermal, mending), it can have been that one.
        local short = haveAff("crushedthroat") or haveAff("slashedthroat") or haveAff("stuttering")
            or haveAff("dazzled")
        if target_restorationStarted then target_restorationStarted(short or nil) end
    end

    -- ==== EVERYTHING ELSE A HEAD APPLICATION CURES (v4.7.404) ====
    -- This trigger never called the tracker, so a target curing stuttering, concussion, a slashed
    -- or lacerated throat, dazzled, tonguetied or calcified skull on the head was never seen
    -- (salveCureTableV3.head held those cures, but nothing read it). Skipped when this
    -- application is already accounted for above -- a head-damage restoration (salvetimer) or a
    -- crushed throat being mended -- so one application is one cure.
    if not salvetimer and not haveAff("crushedthroat") then
        if onSalveCureV3 then onSalveCureV3("head") end
    end

    erAff("bloodfire")
    targetIshere = true
end