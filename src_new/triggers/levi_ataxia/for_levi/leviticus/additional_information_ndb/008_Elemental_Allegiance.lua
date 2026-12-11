--[[mudlet
type: trigger
name: Elemental Allegiance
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
- pattern: ^(He|She|Fae) is sworn to (\w+), with the rank of (.+)\.$
  type: 1
]]--

-- "She is sworn to Air, with the rank of Prime Minister." (HONOURS since 2026-12-11)
if not ataxiaNDB._honoursPerson then return end -- only an HONOURS the NDB asked for
ataxiaNDB._element = matches[3]:title()
ataxiaNDB._elementRank = matches[4]
