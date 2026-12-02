--[[mudlet
type: trigger
name: Epitomise State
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
- pattern: '^You stand tall, an image of perfection'
  type: 1
- pattern: '^You may once more epitomise martial perfection\.$'
  type: 1
- pattern: '^You may not strive to epitomise martial perfection again so soon'
  type: 1
]]--

-- Our own EPITOMISE: it went up, it is ready again, it was refused (misc_scripts/036_Group_Danger).
if not ataxiaDanger then return end
if matches[1]:find("once more", 1, true) then
  ataxiaDanger.onEpitomiseReady()
elseif matches[1]:find("so soon", 1, true) then
  ataxiaDanger.onEpitomiseRefused()
else
  ataxiaDanger.onEpitomiseUp()
end
