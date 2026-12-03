--[[mudlet
type: trigger
name: Ashbeast Already Called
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
- pattern: You have already called up a blazing ashbeast.
  type: 3
]]--

-- ELEMENTAL SUMMON ASHBEAST refused: we have one (user, 2026-12-03,
-- kb/raw/live/ashbeast_not_by_your_side_2026-12-03.txt). The round goes back to the surge, with a call first.
if ataxiaBasher_magiAshbeastExists then ataxiaBasher_magiAshbeastExists() end
