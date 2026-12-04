--[[mudlet
type: trigger
name: Gust Cast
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
- pattern: '^\[System\]: Running queued \w+ command: .*CAST GUST;?$'
  type: 1
]]--

-- Gust cast clock, stamped on the game's queue run line (no gust cast line is captured). The run
-- line proves the command RAN, not that the spell succeeded. That the run line shows the whole chain
-- in upper case is INFERRED (the confirmed form is `[System]: Running queued eqbal command: LVMOVE`).
-- `;?$` (the chain ends with the cast, as the round builds it): only the ROOM cast is the boon's; `CAST GUST AT <target> <dir>` (a PvP
-- blow of an adventurer) is not, and must not start the no-proc hold. Read by the no-proc hold in
-- basher/002 ataxiaBasher_magiGust and the lapse check in mnemosyne/018_Magi_Kite.lua.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.gustCastAt = getEpoch()
-- THE MAGI KITE'S ONE CAST (2026-12-04): any AoE in the kite's cast phase steps us out (mnemosyne/018 K.onCast).
if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.magiKite and ataxia.mnemosyne.magiKite.onCast then
  pcall(ataxia.mnemosyne.magiKite.onCast, "gust")
end
