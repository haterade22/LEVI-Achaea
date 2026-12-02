--[[mudlet
type: trigger
name: Wipe Scythe
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- DW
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
- pattern: ^The (\w+) instillation cannot take hold of .+ while the venom
  type: 1
]]--

-- Any scythe, not only Agith'maal's ire (v4.7.560): the refusal names the weapon, and another name never
-- matched. The line is ours: it answers our own SHADOW INSTILL.
send("wipe " .. (depthswalker and depthswalker.config and depthswalker.config.scytheId or "scythe20431"))