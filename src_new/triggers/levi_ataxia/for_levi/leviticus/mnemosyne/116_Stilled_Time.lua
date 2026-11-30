--[[mudlet
type: trigger
name: Stilled Time Remaining
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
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
- pattern: ^Stilled time remaining:\s+(.+)$
  type: 1
]]--
-- WADE STATUS: `Stilled time remaining:       48 hours` (the game added the row 2026-11-30).
-- Anchored: the captured block (kb/raw/live/mnemosyne_wade_status_stilled_2026-11-30.txt) starts
-- the row at column 0. The line is short, far inside one wrapped row. Captured and surfaced,
-- NOT wired into any decision. See the notes on M.onStilledTime.
if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.onStilledTime then
	ataxia.mnemosyne.onStilledTime(matches[2], matches[1])
end
