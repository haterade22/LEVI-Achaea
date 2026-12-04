--[[mudlet
type: trigger
name: Mnemosyne Go Wade Rune Already On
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
- pattern: ^There is no need to duplicate runes\.$
  type: 1
]]--

-- SKETCH refused: the rune is on us already (mnemosyne/019). No run: nothing happens. The runeblade job
-- (gear_system/003) reads the same line with a trigger of its own, and only while it runs.
-- Verbatim: kb/raw/live/gowade_refusals_2026-12-04.txt.
if ataxiaGoWade_onRuneThere then ataxiaGoWade_onRuneThere() end
