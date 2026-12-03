--[[mudlet
type: trigger
name: Behead two
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Misc Tracking
- Warnings
- Warnings
- Instakills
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
- pattern: ^([A-Z][a-z]+) begins to bear down on you with (?:his|her) whirling \w+\.$
  type: 1
]]--

ataxia_setWarning(matches[2].." beheading you", 2)
-- The second of the three rows of a BEHEAD. Our Two Handed knight can stop it (003_Kill_Alarms).
if Algedonic and Algedonic.distractChannel then Algedonic.distractChannel(matches[2]) end	