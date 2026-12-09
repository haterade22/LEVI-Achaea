--[[mudlet
type: trigger
name: Queue Scanning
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
- pattern: '^\[System\]\: Running queued [\w! ]+ command: (.+)'
  type: 1
- pattern: '^\[System\]: Queued ([\w! ]+) commands cleared\.'
  type: 1
- pattern: '[System]: All queued commands cleared.'
  type: 3
]]--

-- Observe clears for every queue without dispatching a run or resetting the basher.
-- clean-up/016 owns the basher's free/all-clear callback and keeps its narrow patterns.
local cleared = matches[1]:match("^%[System%]: Queued ([%w! ]+) commands cleared%.")
if matches[1] == "[System]: All queued commands cleared." then cleared = "all" end
if cleared then
  if ataxia_attackQueueCleared then return ataxia_attackQueueCleared(cleared) end
  return false, "queue recorder is unavailable"
end

-- The bash alias (ataxia/003, stage A): our `lvbash` ran, so the next rebuild queues it again (never here).
if ataxia_attackQueueRan then
  ataxia_attackQueueRan(matches[2], matches[1]:match("Running queued ([%w! ]+) command:"))
end
if ataxiaBasher_bashRan then ataxiaBasher_bashRan(matches[2]) end
queue_Scan(matches[2]:lower())
-- The wade log (mnemosyne/020) stamps the pick of a basher round on the line that runs its command.
if ataxiaWades and ataxiaWades.onRan then ataxiaWades.onRan(matches[2]) end
