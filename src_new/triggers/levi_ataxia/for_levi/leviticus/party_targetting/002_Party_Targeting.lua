--[[mudlet
type: trigger
name: Party Targeting
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- PARTY TARGETTING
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
- pattern: '^\(Party\): (\w+) says, "Target: (\w+)."$'
  type: 1
- pattern: '^\(Party\): (\w+) says, "Target (\w+)."$'
  type: 1
- pattern: '^\(Party\): (\w+) says, "TARGET: (\w+)."$'
  type: 1
- pattern: '^\(Party\): (\w+) says, "Target changed to (\w+)."$'
  type: 1
]]--

-- A leader repeats a call often. In the 2026-11-03 group fight, 18 of 49 calls named the target we
-- already held, and each one ran the whole switch: it wiped the tracker for that target, and also
-- shield and rebounding. A typed `t NAME` is ataxia_typedTarget (ataxia/016): twice means a reset.
if partyleader and partyleader == matches[2] then
if type(target) == "string" and target:lower() == matches[3]:lower() then return end
-- The switch goes to party too (the maintainer, 2026-12-02: "When I have a pl we should relay our
-- targets to party"). The `t` alias sends it, so `relay` off and the PvE call switch still stop it.
-- A leader's call is not a typing error: ataxia_typedTarget (ataxia/016) lets it pass.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.leaderCall = true
pcall(expandAlias, "t "..matches[3])
ataxiaTemp.leaderCall = nil
end