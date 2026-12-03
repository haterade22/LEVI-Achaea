--[[mudlet
type: trigger
name: Boon Claim Confirmed
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Mnemosyne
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
- pattern: A fulgent eddy falls still
  type: 1
]]--
-- `A fulgent eddy falls still.` -- the game confirms a boon claim, and only now does it count:
-- history, combat flags, bonuses panel, tracker (M.onBoonClaimConfirmed, mnemosyne/004, v4.7.595).
-- The refusal is trigger 126. First adopted from MediaRes' standalone tracker (2026-08-20); our own
-- captures: kb/raw/live/boon_claim_refused_2026-12-03.txt.
if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.onBoonClaimConfirmed then
	ataxia.mnemosyne.onBoonClaimConfirmed()
end

selectString(line, 1)
setBold(true)
fg("spring_green")
deselect()
resetFormat()
