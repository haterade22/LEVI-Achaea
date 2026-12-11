--[[mudlet
type: trigger
name: Player Class
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Ataxia NDB
- Additional Information NDB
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
- pattern: ^(He|She|Fae) is a member of the (.+) class\.$
  type: 1
]]--

-- HONOURS names the class since 2026-12-11, also a race class (Dragon, Elemental Lord).
-- 002 Close Capturing writes it. The ataxiaNDB API answer (006 Success) can come later and
-- replace the record; it keeps the HONOURS fields (kb/raw/live/honours-2026-12-11.txt).
if not ataxiaNDB._honoursPerson then return end -- only an HONOURS the NDB asked for
ataxiaNDB._class = ataxiaNDB_honoursClass(matches[3])
