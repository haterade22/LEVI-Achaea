--[[mudlet
type: trigger
name: Mnemosyne Go Wade Class Switch Aggressive
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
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
- pattern: You have been aggressive too recently to switch class.
  type: 3
]]--

-- Verbatim maintainer paste, 2026-12-09; kb/mechanics/mnemosyne-entry.md.
-- A whole game line, not a fragment. Only a pending gowade switch may start the wait.
if ataxiaGoWade_onAggressive then ataxiaGoWade_onAggressive() end
