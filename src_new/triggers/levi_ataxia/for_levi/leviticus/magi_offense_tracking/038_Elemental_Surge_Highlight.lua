--[[mudlet
type: trigger
name: Elemental Surge Highlight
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
- pattern: ^A blazing ashbeast lets out a terrible howl as a wave of
  type: 1
- pattern: ^Kkractle's flames roar with violent abandon, ravaging
  type: 1
]]--

-- THE ELEMENTAL SURGE LINES, HIGHLIGHTED (user, 2026-12-03: "This deserves a highlight also").
-- CAPTURED, OURS (kb/raw/live/ashbeast_summon_2026-12-03.txt), one surge with Aspect of Kkractle:
--   A blazing ashbeast lets out a terrible howl as a wave of consuming flame surges outward from it to
--   devour the hated foe.
--   Kkractle's flames roar with violent abandon, ravaging the surroundings without mercy in a holocaustic
--   inferno of Elemental Fire.
-- It also tells the surge round that the surge works (ataxiaBasher_magiSurgeLanded). Each line is longer than one row, so the next rows are painted until the sentence ends
-- (the same way as 032).
if ataxiaBasher_magiSurgeLanded then ataxiaBasher_magiSurgeLanded() end
-- One count for each surge, on the second line: blind, the first one (the howl) is not shown.
if type(line) == "string" and line:find("^Kkractle") then
  if ataxiaBasher_magiSurgeCast then ataxiaBasher_magiSurgeCast() end
  -- The kite (mnemosyne/018) steps out on our cast line, as for stormhammer (022) and the staffcast (023).
  if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.magiKite and ataxia.mnemosyne.magiKite.onCast then
    pcall(ataxia.mnemosyne.magiKite.onCast, "elemental surge")
  end
end
local function surgeDisplay()
  if type(line) ~= "string" or not selectString or not tempLineTrigger then return end
  local function paint(row)
    if selectString(row, 1) ~= -1 then
      fg("white"); bg("firebrick"); setBold(true)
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
pcall(surgeDisplay)
