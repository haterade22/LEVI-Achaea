--[[mudlet
type: trigger
name: Prompt Trigger
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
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
- pattern: ''
  type: 7
]]--

-- The wade log (mnemosyne/020): damage since the last cost line was passive. First, so a fault below cannot skip it.
if ataxiaWades and ataxiaWades.onPrompt then ataxiaWades.onPrompt() end

ataxia_promptCommands()

if haveDef("speed") == true then
jestercheese = false
end

if gmcp.Char and gmcp.Char.Status then
-- Monk/Blademaster DEAF + BLIND keepers (v4.7.315). The class gate, the GMCP defence
-- check and the in-flight hold all live in `deffing/007_Sense_Keepers.lua` -- a guard
-- inside a trigger is a guard the test suite cannot see (v4.7.260).
--
-- What used to be here re-sent on EVERY prompt until the game's attempt echo came back
-- and set `incomingdeafness`: six DEAF for one trance in a live log. And the blind half
-- was unreachable outright -- it read `incommingblindness` (two m's), which is assigned
-- nowhere, and `nil == false` is FALSE -- while also reading `ataxia.afflictions.blindness`
-- where trigger 762 writes `ataxia.defences.blindness`. Two names wrong, one table wrong,
-- silent in both directions.
if ataxia_senseKeepTick then ataxia_senseKeepTick() end
if gmcp.Char.Status.class == "Magi" then
get_resonance()
-- The burns and, since v4.7.429, the stage word ("Target: Burns 2 [burn 2/5]", mage/004).
if magi and magi.offense and magi.offense.promptEcho then
  magi.offense.promptEcho()
else
  cecho("Target: Burns " ..tostring(tburns))
end
end
end

if ataxiaTables and ataxiaTables.limbData then
  mylimbattackpercentage = tonumber(ataxiaTables.limbData.dwcSlash)
end


if ataxia_preRestore then ataxia_preRestore() end

if ataxiaBasher.enabled then
profile = ataxia.settings.defences.current
  if ataxia.settings.defences.defup[profile].rebounding ~= nil and ataxia.settings.defences.keepup[profile].rebounding ~= nil then
    ataxia.settings.defences.defup[profile].rebounding = nil
    ataxia.settings.defences.keepup[profile].rebounding = nil
    ataxia_sendCuringPriority("curing priority defence rebounding reset", false)
  end
end

if not ataxiaBasher.enabled then
local targetClass = ataxia_facingClass()
if targetClass == "Apostate" or targetClass == "Pariah" or targetClass == "Occultist" or targetClass == "Sentinel" or targetClass == "Psion" or targetClass == "Shaman" or targetClass == "Depthswalker" or targetClass == "Jester" or targetClass == "Alchemist" or targetClass == "Magi" or targetClass == "Sylvan" then
  if myrebounding == true then
    profile = ataxia.settings.defences.current
    if ataxia.settings.defences.defup[profile].rebounding ~= nil and ataxia.settings.defences.keepup[profile].rebounding ~= nil then
    ataxia.settings.defences.defup[profile].rebounding = nil
    ataxia.settings.defences.keepup[profile].rebounding = nil
    ataxia_sendCuringPriority("curing priority defence rebounding reset", false)
    ataxiaTemp.reboundingPrioSent = nil
    end
  end
elseif myrebounding == false then
  if not ataxiaTemp.reboundingPrioSent then
    ataxiaTemp.reboundingPrioSent = true
    ataxia_sendCuringPriority("curing priority defence rebounding 25")
    addToKeepup("rebounding")
  end
end

end

if lb[target] then
if lb[target].hits["torso"] >= 100 and lb[target].hits["torso"] < 200 and not tAffs.mildtrauma then
  tarAffed("mildtrauma")
end
end

ataxiaTemp.ignoreCrits = false
ignoreThirdPerson = false

if sylvan_overcharge then sylvan_overcharge = nil end
if dslAff then dslAff = nil end

-- A passive's random cure. Every trigger that sets randomCure (passive_active/) has already charged
-- it in V3 (onClassCureV3 -> onPassiveCureV3), so erasing here as well charged one cure twice: the
-- double charge trigger 389 had on trees. With V3 on (v4.7.420): tSingleRandom({ noErase = true })
-- only returns its pick, and tMultipleRandom (curing/002) has no such form, so it is not called.
-- What the erase also did, onPassiveCureV3 does now (008): it takes a level-1 broken limb, which no
-- branch holds, and reports a cure it made certain; the sync (007) takes out of tAffs what V3 no
-- longer holds, or now holds under 30%. V3 off: as before.
if ataxiaTemp.randomCure and ataxiaTemp.randomCure > 0 then
  if onPassiveCureV3 and affConfigV3 and affConfigV3.enabled then
    if ataxiaTemp.randomCure == 1 then tSingleRandom({ noErase = true }) end
  elseif ataxiaTemp.randomCure == 1 then
    tSingleRandom()
  else
    tMultipleRandom(ataxiaTemp.randomCure)
  end
  ataxiaTemp.randomCure = nil
end



-- v4.7.419: the prompt ends the Shikudo strike in flight (shikudo/010) before the window that
-- queue_Scan opened closes. It is expired, never recorded: an outcome line proves a hit, the prompt
-- does not. One field read when nothing is pending.
-- A combo the kata line did not close (refused, all parried) gets its [SK] line here (shikudo/012).
if shikudoEcho and shikudoEcho.prompt then shikudoEcho.prompt() end
if shikudoLedger and shikudoLedger.flush then shikudoLedger.flush() end
disableTrigger("Affs Post Queue - Gated")
disableTrigger("3rd Person Shikudo")

if isActive("Alertness (Achaea+Imperian)", "trigger") then
  disableTrigger("Alertness (Achaea+Imperian)")
end
if gmcp.Room and gmcp.Room.Info and string.find(gmcp.Room.Info.name,"Flying above") then
ataxia_Echo("YOU ARE FLYING ")
end
