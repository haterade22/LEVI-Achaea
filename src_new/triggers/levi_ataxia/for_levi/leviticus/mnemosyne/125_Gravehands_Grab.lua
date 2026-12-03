--[[mudlet
type: trigger
name: Mnemosyne Gravehands Grab
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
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
- pattern: ^The hands of the grave grasp at your ankles
  type: 1
]]--

-- GRAVEHANDS (v4.7.593): "The hands of the grave grasp at your ankles and throw you off balance." A move
-- failed and cost 1.0 s of balance; the exit is good. In the tower they come from the affix Suffering of
-- Abbadon. Send the move again. The logic is in ataxia.mnemosyne.onGraveGrab (008), where the tests see it;
-- it does nothing when the explorer and the swarm have no move out (a fight with an Apostate).
if ataxia.mnemosyne and ataxia.mnemosyne.onGraveGrab then ataxia.mnemosyne.onGraveGrab() end
