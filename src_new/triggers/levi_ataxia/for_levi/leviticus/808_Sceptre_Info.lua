--[[mudlet
type: trigger
name: Sceptre Info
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
- pattern: '^(\w[\w ]*\w)\s\s+([0-3])\s+(\d+/\d+|n/a)\s*$'
  type: 1
- pattern: '^----------------------------------------'
  type: 1
]]--

-- SCEPTRE INFO: a row "River   1   1/2" or "Forest   3   n/a", and the dashes that end the list. Read only
-- while `levi sceptre` waits for the list (misc_scripts/046).
if not ataxiaSceptre_row then return end
if matches[4] then
  ataxiaSceptre_row(matches[2], matches[3], matches[4])
else
  ataxiaSceptre_rule()
end
