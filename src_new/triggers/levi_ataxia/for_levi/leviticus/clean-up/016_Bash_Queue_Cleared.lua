--[[mudlet
type: trigger
name: Bash Queue Cleared
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Misc Triggers
- Clean-up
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
- pattern: '[System]: Queued free commands cleared.'
  type: 3
- pattern: '[System]: All queued commands cleared.'
  type: 3
]]--

-- The bash alias (ataxia/003, stage A): the game says the free queue was emptied, by a `cq all` typed by
-- hand or by any clear that bypassed our send wrapper (kb/mechanics/balance-and-queueing.md, "Answered by
-- the first alias fight"). Our `lvbash` entry is gone with it: the next rebuild queues it again. The game
-- answers each clear of OURS with one of these lines too; ataxiaBasher_bashQueueCleared counts those
-- (`bashSend.clearsOwed`) and lets them pass. Both lines are deleted by 006_GAG (`[System]`, begin of line,
-- deleteFull), and the free one also by clean-up/002 (`Queued \w+ commands cleared.`); a trigger still runs
-- for a deleted line.
if ataxiaBasher_bashQueueCleared then ataxiaBasher_bashQueueCleared() end
