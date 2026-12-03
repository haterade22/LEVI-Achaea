--[[mudlet
type: trigger
name: Incomming Impatience
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Runie
- RUNIE DOM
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
- pattern: ^The kena rune flashes upon (.+) as you channel energy into it\.$
  type: 1
]]--

-- Impatience comes with the next hit (runie_dom/008 ends the flag then), or not at all. The timer wrote
-- `inc_timp` until 2026-12-02, so a flag whose hit missed stayed up for the rest of the session.
inc_imp = true
ataxiaTemp = ataxiaTemp or {}
if ataxiaTemp.incImpTimer then killTimer(ataxiaTemp.incImpTimer) end
ataxiaTemp.incImpTimer = tempTimer(5,[[inc_imp = false]])