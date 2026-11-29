--[[mudlet
type: trigger
name: Bloodboil Cast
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
- pattern: '^\[System\]: Running queued \w+ command: .*CAST BLOODBOIL'
  type: 1
]]--

-- The Hot Springs heal clock (Mnemosyne boon: "Casting bloodboil heals you for 25% of your maximum
-- health and restore 5% of your willpower. This effect has a 30 seconds cooldown before it can trigger
-- again.", kb/raw/live/hot_springs_boon_2026-11-29.txt), stamped on the game's queue run line: NO
-- first-person bloodboil cast line and NO heal line is captured (no match in kb/ or src_new/triggers;
-- "Perspiration suddenly breaks out on X's forehead." is the third-person line, passive_active/004).
-- The run line proves the command RAN, not that the heal happened. The single-command form
-- ("[System]: Running queued eq command: CAST BLOODBOIL") has the shape of the captured
-- "[System]: Running queued free command: TOUCH SHIELD" (kb/raw/live/shield-touch-prone_2026-11-24.txt,
-- an entry added while able runs at once and prints it); the whole-chain form of the basher round
-- ("...command: FREESTAND STAND;CAST BLOODBOIL") is INFERRED. 006_GAG deletes every [System] line on
-- screen; deleteLine does not stop this trigger (030 and mnemosyne/114 match the same gagged lines).
-- Read by ataxiaBasher_magiHotSpringsHeal (basher/001) and the Magi kite's lapse check (mnemosyne/018).
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.bloodboilCastAt = getEpoch()
