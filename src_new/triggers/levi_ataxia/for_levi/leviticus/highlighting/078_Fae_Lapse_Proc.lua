--[[mudlet
type: trigger
name: Fae-Lapse Proc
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
- pattern: ^.+ blinks (?:his|her|its) eyes as (?:he|she|it) forgets what 
  type: 1
]]--

-- FAE-LAPSE: we gave the denizen amnesia (5% per attack, once in 5 s). Captured live 2026-12-07, 9 rows:
-- kb/raw/live/2026-12-07_fae_lapse_oracle_lines.txt ("A sleek dirangi blinks his eyes as he forgets what he was doing.").
-- The pattern stops before "he was doing" so a long denizen name still matches its first wrapped row.
-- The wade log (mnemosyne/020) counts it once per attack (`out.procs`). LOUD family (style guide, section 6): goldenrod, bold.
if ataxiaWades and ataxiaWades.onProc then pcall(ataxiaWades.onProc, "Fae-Lapse") end
selectString(line, 1)
fg("goldenrod")
setBold(true)
deselect()
resetFormat()
