--[[mudlet
type: trigger
name: Claim Another Boon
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
- pattern: ^Claim another boon\.$
  type: 1
]]--
-- A second pick: the game confirmed a claim (trigger 077, "A fulgent eddy falls still.") and the same
-- screen stays open for another, with no new screen printed. Verbatim:
-- kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt:170-176. The death cape's pick (mnemosyne/021)
-- opens its screen again with the options left, so the stack is kept through the second pick too.
local M = ataxia and ataxia.mnemosyne
if M and M.onAnotherPick then pcall(M.onAnotherPick) end
if ataxiaCape and ataxiaCape.onAnotherPick then pcall(ataxiaCape.onAnotherPick) end
