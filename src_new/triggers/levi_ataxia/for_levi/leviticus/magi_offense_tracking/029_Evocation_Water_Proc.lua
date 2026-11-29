--[[mudlet
type: trigger
name: Evocation of Water Proc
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
- pattern: ^Elemental Water manifests in
  type: 1
]]--

-- The Evocation of Water boon fired (once per 30 s): stamp its clock on the game's line.
-- UNCONFIRMED: this wording is INFERRED from the two captured siblings ("Elemental Fire manifests in
-- a searing plume of Kkractle's wrath", "Elemental Earth manifests in a seismic wave of Garash's
-- wrath"); no Water proc line is captured. Paste the line to confirm. Read by basher/002
-- ataxiaBasher_magiFlood, whose 8 s backstop covers a pattern that never matches.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.evocationWaterAt = getEpoch()
