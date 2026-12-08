--[[mudlet
type: trigger
name: Group Follower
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
- pattern: ^([A-Z][a-z]+) begins to follow you\.$
  type: 1
]]--

-- "Valkael begins to follow you." (ANOTHER PLAYER, Tabethys:
-- kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt:166). One capitalised word: a player. A denizen
-- has an article ("A menacing boomslang snake begins to follow you.", kb/raw/logs/ours/2026-11-11_101431_Mizik.log:1274)
-- and does not match. A denizen with a one-word name ("Grubnik begins to follow you.") would match: a known
-- risk, left as it is (review of 2026-12-07); it counts only with the 811 line and that name in playersHere. Feeds "we lead a group" for the horn of the Hunt (basher/019 ataxiaBasher_weLead).
if ataxiaBasher_noteFollower then ataxiaBasher_noteFollower(matches[2]) end
