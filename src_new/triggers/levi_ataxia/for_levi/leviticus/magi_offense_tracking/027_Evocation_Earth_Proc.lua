--[[mudlet
type: trigger
name: Evocation of Earth Proc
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
- pattern: ^Elemental Earth manifests in a seismic wave of Garash's wrath
  type: 1
]]--

-- The Evocation of Earth boon fired (once per 30 s): stamp its clock on the game's line.
-- Read by basher/002 ataxiaBasher_magiQuake.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.evocationEarthAt = getEpoch()
