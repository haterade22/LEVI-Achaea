--[[mudlet
type: trigger
name: Ashbeast Not Here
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
- pattern: A blazing ashbeast is not by your side.
  type: 3
]]--

-- ELEMENTAL SURGE refused: our ashbeast is in another room (user, 2026-12-03,
-- kb/raw/live/ashbeast_not_by_your_side_2026-12-03.txt). The next surge round calls it first.
if ataxiaBasher_magiAshbeastAway then ataxiaBasher_magiAshbeastAway() end
