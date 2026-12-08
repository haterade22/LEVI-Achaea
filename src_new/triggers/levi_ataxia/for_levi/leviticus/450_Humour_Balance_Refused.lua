--[[mudlet
type: trigger
name: Humour Balance Refused
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Add Afflictions
- Classes A-J
- Alchemist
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
- pattern: You are unable to manipulate another's humours at this time.
  type: 3
]]--

-- Our TEMPER or INUNDATE was refused: humour balance was not back (Elmer's log
-- kb/raw/logs/2026-11-01_elmer_alchemist-vs-serpent_loss_Z5cyffxx.txt:270, after a TEMPER; that an INUNDATE gets
-- the same line is UNVERIFIED). A pending INUNDATE keeps its humour's count (class_things/006).
if alchemistGroup and alchemistGroup.onHumourRefused then alchemistGroup.onHumourRefused() end
