--[[mudlet
type: trigger
name: Wade Difficulty
hierarchy:
- Levi_Ataxia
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
- pattern: ^(Denizen levels increased by|Denizen speed increased by|Rerolls|Reward):\s+(.+)$
  type: 1
]]--

-- WADE STATUS rows for the wade log (020), captured 2026-12-03 at ripple 36:
--   Rerolls:                      3
--   Reward:                       a fulgent eddy
--   Denizen levels increased by:  280
--   Denizen speed increased by:   7
-- The recorder keeps them only inside the tower.
if ataxiaWades then ataxiaWades.onStatusRow(matches[2], matches[3]) end
-- Rerolls left, for the HUD's WADE section (Limb Counter window): per run, like lives.
local M = ataxia and ataxia.mnemosyne
if matches[2] == "Rerolls" and M and tonumber(matches[3]) then
  M.run = M.run or {}
  M.run.rerolls = tonumber(matches[3])
end
