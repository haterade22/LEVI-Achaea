--[[mudlet
type: trigger
name: Elemental Surge Refused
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
- pattern: I'm sorry, I don't know what "elemental" does.
  type: 3
]]--

-- ELEMENTAL SURGE refused (user, 2026-11-28, kb/raw/live/elemental_surge_refused_2026-11-28.txt): with the
-- Aspect of Kkractle boon but no ashbeast summoned the game answers "I'm sorry, I don't know what
-- "elemental" does." -- the ability does not exist for us without the beast. Stamp it (session state) so
-- ataxiaBasher_magiBashing skips the Kkractle rung and the round falls through. NOT gagged on purpose.
-- Ends: a run start/end (M.clearBoonFlags), a reload (ataxiaTemp), an ashbeast seen in the room.
ataxiaTemp = ataxiaTemp or {}
local first = not ataxiaTemp.elementalSurgeRefusedAt
ataxiaTemp.elementalSurgeRefusedAt = getEpoch()
if first then
  ataxiaEcho("Elemental surge refused: no ashbeast here. Surge is off until an ashbeast is seen or the next run.")
end
