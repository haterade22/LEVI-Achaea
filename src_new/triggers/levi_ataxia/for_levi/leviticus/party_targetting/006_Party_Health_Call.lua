--[[mudlet
type: trigger
name: Party Health Call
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
- pattern: '^\(Party\): (\w+) says, "(\w+): (\d+)% \((\d+)/(\d+)\)\.?"$'
  type: 1
]]--

-- "Ada: 41% (2351/5612)." from a party member (Titonus, 23 times in the fights of 2026-12-02). We send no
-- ASSESS in PvP without the Health Inspector trait, so this call is our only reading of the target's
-- health, and destroy (35%) and stormhammer (25%, 50% in group mode) wait for one.
if ataxia_targetHealthCalled then
  ataxia_targetHealthCalled(matches[3], matches[5], matches[6])
end
