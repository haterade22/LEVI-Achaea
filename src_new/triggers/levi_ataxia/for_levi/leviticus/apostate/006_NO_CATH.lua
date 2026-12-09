--[[mudlet
type: trigger
name: NO CATH
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Add Afflictions
- Classes A-J
- Apostate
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
- pattern: ^You give your Baalzadeen the order to bring an end to the life of (\w+), and though it tries, the stink of failure
    hangs heavy over its head.$
  type: 1
]]--

if isTargeted(matches[2]) then
pm = 100
end
-- The reading belongs to the person the line names: a reset of this person's mana drops it (group rounds read it).
if type(ataxiaTemp) == "table" and type(ataxiaTemp.manaReading) == "table" and ataxiaTemp.manaReading.who == string.lower(matches[2]) then
  ataxiaTemp.manaReading = nil
end