--[[mudlet
type: trigger
name: Ashbeast Summoned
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
- pattern: ^You channel Fire, a stifling heat filling your surroundings
  type: 1
]]--

-- ELEMENTAL SUMMON ASHBEAST worked (user, 2026-12-03, kb/raw/live/ashbeast_summon_2026-12-03.txt). The game
-- wraps the text, so the pattern is its start. The word "Ashbeast" comes rows later; if the efreeti's
-- summon has the same start, the next surge is refused again and the round summons the ashbeast.
if ataxiaBasher_magiAshbeastSummoned then ataxiaBasher_magiAshbeastSummoned() end
