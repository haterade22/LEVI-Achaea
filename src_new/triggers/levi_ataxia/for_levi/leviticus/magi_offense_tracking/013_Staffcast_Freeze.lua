--[[mudlet
type: trigger
name: Staffcast Freeze
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Mage
- Magi Offense Tracking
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
mFgColor: ''
mBgColor: ''
mSoundFile: ''
colorTriggerFgColor: ''
colorTriggerBgColor: ''
patterns:
- pattern: ^You point .+ at (\w+) and \w+ screams in pain as \w+ skin begins to freeze and crack\.$
  type: 1
]]--

local tgt = matches[2]
if not tgt or tgt ~= target then return end

tarAffed("horripilation")

magi.offense = magi.offense or {}
-- No party call: nobody reads "Staffcast freeze (horripilation)" (12 calls on 2026-12-02), and the waterbond
-- it can give has its own call.
if magi.offense.debugEcho then
  magi.offense.debugEcho("Staffcast freeze -> horripilation")
end
