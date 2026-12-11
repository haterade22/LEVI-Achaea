--[[mudlet
type: trigger
name: Enemy Status
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Ataxia NDB
- Additional Information NDB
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
- pattern: ^(He|She|Fae) is an enemy of your (.+)\.$
  type: 1
]]--

-- "She is an enemy of your city." (yellow; HONOURS since 2026-12-11). The game names
-- house, city and/or order; we keep its words as they are.
if not ataxiaNDB._honoursPerson then return end -- only an HONOURS the NDB asked for
ataxiaNDB._enemyOf = matches[3]
