--[[mudlet
type: trigger
name: Third Party Transfix
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Mage
- General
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
- pattern: ^With blinding speed, (\w+) weaves a swirling pattern of fire and air\.$
  type: 1
]]--

-- Any Magi in the room who weaves this line, also one who transfixes one of us. Only a Magi who is with
-- us opens our target (2026-12-02).
if gmcp.Char.Status.class == "Magi" and type(target) == "string"
   and ataxia_isFriend and ataxia_isFriend(matches[2]) then
  send("queue addclear freestand staffcast horripilation at " .. target)
end
