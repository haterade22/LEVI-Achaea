--[[mudlet
type: trigger
name: Mnemosyne Go Wade Rune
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
- pattern: ^With a flourish, you finish sketching an? (jera|algiz|berkana) rune\.$
  type: 1
]]--

-- One of the three runes gowade keeps on us is finished (mnemosyne/019). No run: nothing happens.
if ataxiaGoWade_onRune then ataxiaGoWade_onRune(matches[2]) end
