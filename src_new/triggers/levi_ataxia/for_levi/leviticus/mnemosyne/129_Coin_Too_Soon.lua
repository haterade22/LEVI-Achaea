--[[mudlet
type: trigger
name: Mnemosyne Go Wade Coin Too Soon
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
- pattern: ^Fate will not be tempted twice so soon, and a faceless coin lies inert in your palm\.$
  type: 1
]]--

-- FLIP COIN refused: the coin is on its cooldown (mnemosyne/019). A flip by hand counts too.
-- Verbatim: kb/raw/live/gowade_refusals_2026-12-04.txt.
if ataxiaGoWade_onTooSoon then ataxiaGoWade_onTooSoon() end
