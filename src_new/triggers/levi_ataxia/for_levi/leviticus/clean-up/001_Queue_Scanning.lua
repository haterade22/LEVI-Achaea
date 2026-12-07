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
- pattern: '^\[System\]\: Running queued \w+ command: (.+)'
  type: 1
]]--

-- The bash alias (ataxia/003, stage A): our `lvbash` ran, so the next rebuild queues it again (never here).
if ataxiaBasher_bashRan then ataxiaBasher_bashRan(matches[2]) end
queue_Scan(matches[2]:lower())
-- The wade log (mnemosyne/020) stamps the pick of a basher round on the line that runs its command.
if ataxiaWades and ataxiaWades.onRan then ataxiaWades.onRan(matches[2]) end