--[[mudlet
type: trigger
name: Recovery Used
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Curing Stuff
- Curing Bals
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
- pattern: '^(Equilibrium|Balance) used: ([\d.]+)s\.$'
  type: 1
]]--

if ataxia_noteRecovery then ataxia_noteRecovery(matches[2], matches[3]) end
-- The wade log (mnemosyne/020): this cost line ends one of our attacks. Its entries run in pcall.
if ataxiaWades and ataxiaWades.onUsed then ataxiaWades.onUsed(matches[2]) end
