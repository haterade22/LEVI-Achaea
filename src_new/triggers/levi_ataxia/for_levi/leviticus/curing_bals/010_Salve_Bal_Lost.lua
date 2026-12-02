--[[mudlet
type: trigger
name: Salve Bal Lost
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
- pattern: ^You take out some salve and (?:quickly )?rub it on your (.+)\.$
  type: 1
]]--

-- The two rows of the salve balance had old wording until v4.7.562 ("rub it", "salve or balm"): 0 matches in 312 rows of our
-- logs, so this flag was always true and the two readers (the talon, the restoration before a break) never saw a used salve.
ataxia.bals.used.salve = false
if ataxia_salveWentOn then ataxia_salveWentOn(matches[2]) end
