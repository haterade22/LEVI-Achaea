--[[mudlet
type: trigger
name: Faceless Coin In Def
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
- pattern: ^You have an? (.+) bonus from a faceless coin lasting another (\d+) (hour|minute|second)
  type: 1
]]--

-- DEF: "You have an experience bonus from a faceless coin lasting another 59 minutes." The prompt can be
-- glued to its end, so the pattern has no end anchor.
if ataxiaGoWade_onCoinDef then ataxiaGoWade_onCoinDef(matches[2], matches[3], matches[4]) end
