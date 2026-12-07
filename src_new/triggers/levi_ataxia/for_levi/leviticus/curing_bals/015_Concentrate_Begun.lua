--[[mudlet
type: trigger
name: Concentrate Begun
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
- pattern: You begin intense concentration to restore your equilibrium.
  type: 3
]]--

-- CONCENTRATE has begun (ours, SSC's or by hand; kb/raw/live/2026-12-07_disrupted_eq_stuck_margam.txt, Part A
-- and Part B). The equilibrium watch (ataxia/014_Balance_Timers) sends nothing while it runs: a second
-- CONCENTRATE gets "You are already concentrating on regaining equilibrium." and trigger 348.
if ataxia_eqWatchConcentrating then ataxia_eqWatchConcentrating() end
