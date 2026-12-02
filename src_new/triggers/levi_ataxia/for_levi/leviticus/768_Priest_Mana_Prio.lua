--[[mudlet
type: trigger
name: Priest Mana Prio
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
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
- pattern: ^(\w+)'s guardian angel casts a piercing glance at you\.$
  type: 1
]]--

-- ANGEL SAP. The rule is in Algedonic.priestMana (algedonic_defense_1.0/001, ABSOLVE): the sap starts the mana
-- priority with or without inquisition (v4.7.560). Only a Priest has the angel, so the line also proves the class.
if classDetect and classDetect.setAttackerClass then classDetect.setAttackerClass(matches[2], "Priest") end
if Algedonic and Algedonic.priestSapped then Algedonic.priestSapped() end
