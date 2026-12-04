--[[mudlet
type: trigger
name: Evocation of Fire Proc
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Mage
- Magi Offense Tracking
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
mFgColor: ''
mBgColor: ''
mSoundFile: ''
colorTriggerFgColor: ''
colorTriggerBgColor: ''
patterns:
- pattern: ^Elemental Fire manifests in a searing plume of Kkractle's wrath
  type: 1
]]--

-- The wade log (mnemosyne/020): one proc of the boon, counted per ripple (`out.procs`).
if ataxiaWades and ataxiaWades.onProc then pcall(ataxiaWades.onProc, "Evocation of Fire") end

-- The Evocation of Fire boon fired (once per 30 s): stamp its clock on the game's line.
-- Read by basher/002 ataxiaBasher_magiHellfumes.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.evocationFireAt = getEpoch()

-- HIGHLIGHTED LIKE THE OTHER AOE BOON PROCS (the maintainer, 2026-12-04: "This needs to be highlighted like the rest of the AOE
-- boons"): chartreuse bold, as the Cleave splash (denizen_attacks_misc_lines/026) and Timequake (highlighting/048). Last, so
-- that a failure here cannot skip the count and the clock above. Test: tests/test_magi_evocations.lua.
selectString(line, 1)
setBold(true)
fg("chartreuse")
deselect()
resetFormat()
