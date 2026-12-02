--[[mudlet
type: trigger
name: Prioaff Slot
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Curing Stuff
- Curing Bals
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
- pattern: '^Now prioritising the (\w+) affliction\.$'
  type: 1
- pattern: '^\[Curing\]: No longer prioritising the (\w+) affliction\.$'
  type: 1
]]--

-- The game's own word on its ONE `curing prioaff` slot (algedonic_defense_1.0/001, PARALYSIS FIRST).
if ataxia_onPrioSlot then
  ataxia_onPrioSlot(matches[2], matches[1]:sub(1, 3) == "Now")
end
