--[[mudlet
type: trigger
name: Immunity Stopped It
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
- pattern: ^Your immunity shields you from (.+)\.$
  type: 1
]]--

-- Counted for the wade log (020): which afflictions the tower tries on us, and what an immunity boon stops.
-- Captured 2026-12-03 (kb/raw/live/vampire_death_2026-12-03.txt:52-97):
--   Your immunity shields you from haemophilia.
--   Your immunity shields you from that which would bring you harm.
if ataxiaWades then ataxiaWades.onImmune(matches[2]) end
