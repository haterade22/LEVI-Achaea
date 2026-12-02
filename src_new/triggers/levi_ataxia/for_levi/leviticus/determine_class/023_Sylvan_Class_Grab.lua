--[[mudlet
type: trigger
name: Sylvan Class Grab
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Curing Stuff
- Priority Management
- Determine Class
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
- pattern: ^The thorny vines of the Viridian (\w+) lash out and rip into your
  type: 1
- pattern: ^(\w+) gestures and thorny vines erupt from the ground
  type: 1
- pattern: ^(\w+) calls upon the power of the weather
  type: 1
- pattern: ^(\w+) propagates the growth around you
  type: 1
]]--

classDetect.setAttackerClass(matches[2], "Sylvan")
