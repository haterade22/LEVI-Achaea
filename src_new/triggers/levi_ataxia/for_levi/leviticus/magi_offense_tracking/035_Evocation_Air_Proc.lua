--[[mudlet
type: trigger
name: Evocation of Air Proc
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
- pattern: ^Elemental Air manifests in
  type: 1
]]--

-- No count in the wade log: the line below is INFERRED, and a count from a guessed line is no data (020 R.PROC_UNCAPTURED,
-- review of v4.7.610). When the line is captured, call ataxiaWades.onProc("Evocation of Air") here again.

-- The Evocation of Air boon fired (once per 30 s): stamp its clock on the game's line.
-- UNCONFIRMED: this wording is INFERRED from the captured Fire and Earth siblings ("Elemental Fire
-- manifests in a searing plume of Kkractle's wrath", "Elemental Earth manifests in a seismic wave of
-- Garash's wrath"); no Air proc line is captured. Paste the line to confirm. Read by basher/002
-- ataxiaBasher_magiGust, whose 8 s backstop covers a pattern that never matches.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.evocationAirAt = getEpoch()

-- HIGHLIGHTED LIKE THE OTHER AOE BOON PROCS (the maintainer, 2026-12-04: "This needs to be highlighted like the rest of the AOE
-- boons"): chartreuse bold, as the Cleave splash (denizen_attacks_misc_lines/026) and Timequake (highlighting/048). Last, so
-- that a failure here cannot skip the clock above. Test: tests/test_magi_evocations.lua.
selectString(line, 1)
setBold(true)
fg("chartreuse")
deselect()
resetFormat()
