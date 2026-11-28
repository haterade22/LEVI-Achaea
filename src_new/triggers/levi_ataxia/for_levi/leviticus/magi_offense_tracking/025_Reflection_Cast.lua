--[[mudlet
type: trigger
name: Reflection Cast
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Mage
- Magi Offense Tracking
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
mFgColor: ''
mBgColor: ''
mSoundFile: ''
colorTriggerFgColor: ''
colorTriggerBgColor: ''
patterns:
- pattern: You cast a spell of reflection over yourself.
  type: 3
]]--

-- OUR reflection is up (kb/raw/live/reflection_attack_2026-11-28.txt, the user's own client: the cast
-- line, then "Equilibrium used: 2.34s."). The Magi reflection stand (basher/017) holds the attacks
-- from here until the reflection is gone.
if ataxiaBasher_magiReflectionUp then ataxiaBasher_magiReflectionUp() end
