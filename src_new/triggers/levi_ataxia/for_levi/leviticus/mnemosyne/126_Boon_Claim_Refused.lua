--[[mudlet
type: trigger
name: Boon Claim Refused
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
- pattern: ^No such echo of power lingers for you to claim\.$
  type: 1
]]--
-- The game refuses a BOON CLAIM: no option on the screen has that name. The screen stays open, and
-- nothing may count as claimed (M.onBoonClaimRefused, mnemosyne/004, v4.7.595). Three captures:
-- kb/raw/live/boon_claim_refused_2026-12-03.txt. The confirmation is trigger 077.
if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.onBoonClaimRefused then
	ataxia.mnemosyne.onBoonClaimRefused()
end

selectString(line, 1)
setBold(true)
fg("indian_red")
deselect()
resetFormat()
