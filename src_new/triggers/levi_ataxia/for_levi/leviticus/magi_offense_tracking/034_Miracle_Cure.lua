--[[mudlet
type: trigger
name: Miracle Cure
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
- pattern: ^As if by miracle, you lift another affliction from yourself\.
  type: 1
]]--

-- THE MIRACLE BOON'S EXTRA CURE (Mnemosyne boon), highlighted (user 2026-11-29: "could use a nice loving
-- highlight"). CAPTURED, OURS (kb/raw/live/bloodboil_miracle_hot_springs_2026-11-29.txt): after the
-- bloodboil's "Your shyness has been cured." comes
--   As if by miracle, you lift another affliction from yourself.
-- The line is CLASS-AGNOSTIC (the boon rides any class's active cure), so it sits in this folder only because
-- the folder is active for every class: src_new/triggers/_groups.yaml gives Magi, Mage and Magi Offense
-- Tracking no isActive override, and no script enables or disables them by class (grep of src_new, 2026-11-29).
-- Display only: black on hot_pink.
local function paintLine()
  if type(line) ~= "string" or not selectString then return end
  if selectString(line, 1) ~= -1 then
    fg("black"); bg("hot_pink"); setBold(true)
  end
  deselect(); resetFormat()
end
pcall(paintLine)
