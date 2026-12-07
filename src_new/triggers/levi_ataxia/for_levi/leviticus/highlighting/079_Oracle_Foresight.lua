--[[mudlet
type: trigger
name: Oracle Foresight
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Highlighting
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
- pattern: ^Foresight alerts you to an imminent assault, and by the moon's will
  type: 1
]]--

-- ORACLE: an attack against us stopped (3% to fully miss). Captured 2026-12-07 (kb/raw/live/2026-12-07_fae_lapse_oracle_lines.txt).
-- The wade log (mnemosyne/020) counts it per ripple as `dodge` against the hits that landed. LOUD family: goldenrod, bold.
if ataxiaWades and ataxiaWades.onForesight then pcall(ataxiaWades.onForesight) end
selectString(line, 1)
fg("goldenrod")
setBold(true)
deselect()
resetFormat()
