--[[mudlet
type: trigger
name: Mnemosyne Go Wade No Focus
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
- pattern: ^Your city is not focusing upon an astronomical body\.$
  type: 1
]]--

-- ASTRONOMY EMPOWER refused: our city's orrery has no focus (mnemosyne/019). An empower by hand counts too.
-- Verbatim: kb/raw/live/gowade_refusals_2026-12-04.txt.
if ataxiaGoWade_onNoFocus then ataxiaGoWade_onNoFocus() end
