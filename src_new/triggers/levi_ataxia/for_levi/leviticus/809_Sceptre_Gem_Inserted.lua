--[[mudlet
type: trigger
name: Sceptre Gem Inserted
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
- pattern: '^You insert (.+) into the sceptre'
  type: 1
]]--

-- "You insert a scintillating gem of the River into the sceptre, it snapping into place with a satisfying
-- click." (user's paste, 2026-12-03). With a longer environment the line is over one row, so only its start
-- counts. `levi sceptre insert` then sends the next gem (misc_scripts/046).
if ataxiaSceptre_inserted then ataxiaSceptre_inserted(matches[2]) end
