--[[mudlet
type: trigger
name: ISAZ
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Runie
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
- pattern: ^As (\w+) turns away from you, you draw upon the power of isaz
  type: 1
]]--

-- An ISAZ stop ENDS the engage (v4.7.560). Classlead #99, the developers: "We'll discuss if there are contexts
-- in which isaz engage shouldn't clear upon firing. I don't want this as an always on thing". In Dominius's log
-- (kb/raw/logs/2026-10-11_runewarden-snb-vs-shikudo_defender.txt:1683) their own system prints ENGAGE BROKEN on this
-- line, and they engage again in the next round. Our flag stayed true, so no round sent ENGAGE again and the second
-- escape was free. The body was empty, and the old pattern ran past the row that the server sends (it wraps after
-- "a vicious blow"). When a change post names #99, read it again: some stops may then keep the engage.
if type(target) == "string" and matches[2]:lower() == target:lower() then
  engaged = false
end
