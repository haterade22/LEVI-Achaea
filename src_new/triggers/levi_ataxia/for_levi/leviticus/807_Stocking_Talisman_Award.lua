--[[mudlet
type: trigger
name: Stocking Talisman Award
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
- pattern: ^You have been awarded with the (.+) for (.+) talisman piece!
  type: 1
]]--

-- "You have been awarded with the parchment for a crumpled map talisman piece!" (user's paste,
-- 2026-12-01, before a stocking opens). Counted by misc_scripts/035.
ataxiaStockings_talisman(matches[2], matches[3])
