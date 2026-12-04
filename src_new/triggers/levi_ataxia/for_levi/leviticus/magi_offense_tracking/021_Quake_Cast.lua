--[[mudlet
type: trigger
name: Quake Cast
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
- pattern: ^Calling upon Garash, you summon a quake to sunder the ground beneath your feet\.
  type: 1
]]--

-- Evocation of Earth CAST clock, stamped on the game's cast line (user log 2026-11-27). The 30 s proc
-- clock is trigger 027 (evocationEarthAt). Read by the no-proc hold in basher/002 ataxiaBasher_magiQuake
-- and by the lapse check in mnemosyne/018_Magi_Kite.lua.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.quakeCastAt = getEpoch()
-- THE MAGI KITE'S ONE CAST (2026-12-04): any AoE in the kite's cast phase steps us out (mnemosyne/018 K.onCast).
if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.magiKite and ataxia.mnemosyne.magiKite.onCast then
  pcall(ataxia.mnemosyne.magiKite.onCast, "quake")
end

-- HIGHLIGHTED LIKE THE OTHER AOE BOON PROCS (the maintainer, 2026-12-04: "This needs to be highlighted like the rest of the AOE
-- boons"): chartreuse bold, as the Cleave splash (denizen_attacks_misc_lines/026) and Timequake (highlighting/048). Last, so
-- that a failure here cannot skip the clock above. Test: tests/test_magi_evocations.lua.
selectString(line, 1)
setBold(true)
fg("chartreuse")
deselect()
resetFormat()
