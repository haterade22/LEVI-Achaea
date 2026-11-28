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
- pattern: ^You point .+ staff.* at
  type: 1
]]--

-- EVERY STAFFCAST LINE OF OURS, HIGHLIGHTED AND ECHOED (v4.7.532, user 2026-11-28: "same with all
-- staffcast lines"). Display only: 023 keeps the kite, 013 the PvP horripilation, 012 the lightning
-- relay. Those three stay as they are; this one is the only trigger that paints or echoes, so no
-- line is shown twice.
--
-- CAPTURED, OURS (kb/raw/live/staffcast_denizen_2026-11-28.txt): horripilation
--   You point a primordial staff at a horkval guard and he screams in pain as his skin begins to freeze and crack.
-- NOT CAPTURED in the first person: scintilla, immolation and every other crystal spell (lightning is
-- matched by 012 on a pattern that has no capture of ours either). The staff is named in every
-- staffcast line we have seen ("an exquisite Mhaldorian staff of sterling silver", "a primordial
-- staff"), so the opening "You point ... staff ... at " is the pattern; a spell whose result words we
-- do not know is echoed as "spell not named". Add a result phrase to SPELLS when a line is pasted.
--
-- A long staff plus a long denizen name wraps the line before the result words, so the next two rows
-- are read when this row does not end the sentence.
local SPELLS = {
  { "freeze and crack", "horripilation" },
  { "bolt of lightning", "lightning" },
}

local function staffDisplay()
  if type(line) ~= "string" or not selectString or not tempLineTrigger or not tempTimer then return end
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
  tempTimer(0.3, function()
    local who = buf:match(" staff.-%f[%w]at (.-),? and ") or buf:match(" staff.-%f[%w]at (.+)$") or "?"
    who = who:gsub("^an? ", ""):gsub("^the ", "")
    local spell = "spell not named"
    for _, s in ipairs(SPELLS) do
      if buf:find(s[1], 1, true) then spell = s[2]; break end
    end
    if type(ataxiaEcho) == "function" then ataxiaEcho("<< STAFFCAST: " .. who .. " (" .. spell .. ") >>") end
  end)
end
pcall(staffDisplay)
