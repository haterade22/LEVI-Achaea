--[[mudlet
type: trigger
name: Mnemosyne Run End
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
- pattern: ^The Mnemosyne releases its hold
  type: 1
]]--

-- Confirms via the "received message from Achaea" line before ending; onRunEnd
-- clears bardWarmarch on the confirmed end (not on a mid-run message re-read).
if ataxiaWades then ataxiaWades.onThreads((line:match("weaving ([%d,]+)") or ""):gsub(",", "")) end  -- the wade log (020): the reward
ataxia.mnemosyne.onRunEndMaybe()
