--[[mudlet
type: trigger
name: Faceless Coin Flipped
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
- pattern: ^You flip a faceless coin high into the air
  type: 1
]]--

-- "You flip a faceless coin high into the air, its blank faces winking as it spins and lands showing the
-- Crown of Yggdrasil." Two rows; mnemosyne/019 joins them. kb/raw/live/coin_flip_2026-12-02.txt.
if ataxiaGoWade_onFlip then ataxiaGoWade_onFlip() end
