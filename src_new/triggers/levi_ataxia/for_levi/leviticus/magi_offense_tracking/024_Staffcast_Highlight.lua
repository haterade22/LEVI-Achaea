--[[mudlet
type: trigger
name: Staffcast Highlight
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
- pattern: ^(?:As you|You) point .+ staff.* at
  type: 1
]]--

-- EVERY STAFFCAST LINE OF OURS, HIGHLIGHTED (v4.7.532, user 2026-11-28: "same with all staffcast
-- lines"). The echo `<< STAFFCAST: target (spell) >>` that came with it was removed in v4.7.534 at the
-- user's word ("You can remove this echo."); the trigger stays for the highlight. Display only: 023
-- keeps the kite, 013 the PvP horripilation, 012 the lightning relay. Those three stay as they are;
-- this one is the only trigger that paints, so no line is painted twice.
--
-- CAPTURED, OURS (kb/raw/live/staffcast_denizen_2026-11-28.txt): horripilation
--   You point a primordial staff at a horkval guard and he screams in pain as his skin begins to freeze and crack.
-- CAPTURED, OURS (kb/raw/live/staffcast_scintilla_2026-11-29.txt): scintilla opens with "As you point"
--   As you point a primordial staff at an Arcadian archer, a scintilla of bright, burning light shoots out, ...
-- (v4.7.540: the pattern took only "You point", so this line was not painted.)
-- NOT CAPTURED in the first person: immolation and every other crystal spell. The staff is
-- named in every staffcast line we have seen ("an exquisite Mhaldorian staff of sterling silver", "a
-- primordial staff"), so the opening "You point ... staff ... at " is the pattern, whatever the spell.
--
-- A long staff plus a long denizen name wraps the line before the result words, so the next two rows
-- are painted too when this row does not end the sentence.
local function staffDisplay()
  if type(line) ~= "string" or not selectString or not tempLineTrigger then return end
  local function paint(row)
    if selectString(row, 1) ~= -1 then
      fg("black"); bg("cyan"); setBold(true)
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
pcall(staffDisplay)
