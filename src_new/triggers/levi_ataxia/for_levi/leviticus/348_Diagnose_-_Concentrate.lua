--[[mudlet
type: trigger
name: Diagnose - Concentrate
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Basher
- Bashing
- Basher Lines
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
- pattern: You are already concentrating on regaining equilibrium.
  type: 3
]]--

-- 2026-11-30 (the Tsol'dasi death): the decision is ataxiaBasher_onConcentrateLine (basher/001). It
-- sends nothing while an escape or a last stand's shield owns the equilibrium, and says why either way.
if ataxiaBasher and ataxiaBasher.enabled then
  deleteFull()
  if ataxiaBasher_onConcentrateLine then
    ataxiaBasher_onConcentrateLine()
  else
    cecho("\n<red>[CONCENTRATE]<reset> no handler loaded (basher/001): nothing sent.")
  end
end 