--[[mudlet
type: trigger
name: Group Leading
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Misc Triggers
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
- pattern: ^You are leading a group consisting of: (.+)$
  type: 1
]]--

-- "You are leading a group consisting of: Agathon, Ryzant, and Valkael." (ANOTHER PLAYER, Tabethys:
-- kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt:200). Each name is a follower: "we lead a group"
-- for the horn of the Hunt (basher/019 ataxiaBasher_noteLeading).
if ataxiaBasher_noteLeading then ataxiaBasher_noteLeading(matches[2]) end
