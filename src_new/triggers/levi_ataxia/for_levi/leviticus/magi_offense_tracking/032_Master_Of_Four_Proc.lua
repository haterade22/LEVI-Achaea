--[[mudlet
type: trigger
name: Master of Four Proc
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
- pattern: ^The elements converge around you in a flawless display of arcane supremacy
  type: 1
]]--

-- THE MAGI KITE'S ONE CAST (2026-12-04, review): the proc's damage line is the AoE, so it steps us out
-- (mnemosyne/018 K.onCast). Not the SIMULTANEITY line (general/012): that one also comes for a channel
-- re-open and the defence set-up.
if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.magiKite and ataxia.mnemosyne.magiKite.onCast then
  pcall(ataxia.mnemosyne.magiKite.onCast, "master of four")
end
-- The wade log (mnemosyne/020): one proc of the boon, counted per ripple (`out.procs`).
if ataxiaWades and ataxiaWades.onProc then pcall(ataxiaWades.onProc, "Master of Four") end

-- THE MASTER OF FOUR PROC LINE, HIGHLIGHTED (v4.7.540, user 2026-11-29: "Also highlight this").
-- CAPTURED, OURS (kb/raw/live/master_of_four_proc_2026-11-29.txt), after SIMULTANEITY with the boon:
--   The elements converge around you in a flawless display of arcane supremacy, annihilating all that
--   stand near with a blazing cataclysm of Fire, Water, Earth, and Air merged as one.
-- Display only. The 30 s clock of ataxiaBasher_magiMasterOfFour stays on the cast line
-- (general/012_Fortify -> simultaneityCastAt). The line is longer than one row, so the next two rows
-- are painted too until the sentence ends (the same way as 024).
local function fourDisplay()
  if type(line) ~= "string" or not selectString or not tempLineTrigger then return end
  local function paint(row)
    if selectString(row, 1) ~= -1 then
      fg("black"); bg("orange"); setBold(true)
    end
    deselect(); resetFormat()
  end
  local buf = line
  paint(line)
  if not buf:match("%.%s*$") then
    tempLineTrigger(1, 2, function()
      local row = line
      if type(row) ~= "string" or buf:match("%.%s*$") then return end
      buf = buf .. " " .. row
      paint(row)
    end)
  end
end
pcall(fourDisplay)
