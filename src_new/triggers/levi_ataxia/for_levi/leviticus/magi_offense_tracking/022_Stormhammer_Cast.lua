--[[mudlet
type: trigger
name: Stormhammer Cast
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
- pattern: ^The sky above grows dark as you call upon powerful magics\.
  type: 1
]]--

-- OUR STORMHAMMER WENT OUT. The line, from Tabethys's own log (another player, a Magi, PvP, one
-- target; kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt:547-548 and 732-733):
--   The sky above grows dark as you call upon powerful magics. Raising your hands balefully, you cause
--   lightning bolts, the hammer of the storm, to shoot from your hands and slam into Kalys.
-- The first sentence is matched: it holds no name, so it fits one wrapped row for any target list.
-- CONFIRMED for one player target (Tabethys) and for three denizens, OURS: kb/raw/live/stormhammer_denizens_2026-11-28.txt
-- (the cast line names the first denizen; each further one gets "The bolts ricochet off and slam into
-- <denizen>.", on the same row after a space or on its own line). The Magi kite (mnemosyne/018) steps out of the fight room on this line, and stops itself if our
-- equilibrium goes twice with no cast line (K.MISS_MAX), so a different wording cannot wedge it.
if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.magiKite and ataxia.mnemosyne.magiKite.onCast then
  pcall(ataxia.mnemosyne.magiKite.onCast, "stormhammer")
end

-- The Magi routes' stormhammer exit (mage/004 noteStormCast): the names the send recorded are stamped on THIS line,
-- not at the send, so a round the queue replaced blocks nothing.
if magi and magi.offense and magi.offense.noteStormCast then
  pcall(magi.offense.noteStormCast)
end

-- HIGHLIGHT AND ECHO (v4.7.532, user 2026-11-28: "highlight and echo stormhammer so it is noticeable").
-- The whole cast is ~196 characters, so the server wraps it and THIS row ends before the target's
-- name. The rows that follow are read by a line trigger (the next 6 rows): a row is taken when it
-- continues an unfinished sentence, or starts "The bolts ricochet" (a further target on its own
-- line). The names are cut from the joined text ("slam into <name>."), the rows are painted, and one
-- echo lists every target after the burst (a short timer: an echo inside the pass splits at each
-- line feed). Display only: the kite call above is unchanged. 025 is not needed -- a ricochet row is
-- collected here, so no second trigger can echo it again.
local function stormDisplay()
  if type(line) ~= "string" or not selectString or not tempLineTrigger or not tempTimer then return end
  local function paint(row)
    if selectString(row, 1) ~= -1 then
      fg("white"); bg("blue"); setBold(true)
    end
    deselect(); resetFormat()
  end
  local buf = line
  paint(line)
  tempLineTrigger(1, 6, function()
    local row = line
    if type(row) ~= "string" then return end
    local done = buf:match("%.%s*$") ~= nil
    if done and not row:find("^The bolts ricochet") then return end
    buf = buf .. " " .. row
    paint(row)
  end)
  tempTimer(0.3, function()
    local names = {}
    for name in buf:gmatch("slam into ([^%.]+)%.") do
      name = name:gsub("^an? ", ""):gsub("^the ", "")
      names[#names + 1] = name
    end
    local text = #names > 0 and (": " .. table.concat(names, ", ")) or ""
    if type(ataxiaEcho) == "function" then ataxiaEcho("<< STORMHAMMER" .. text .. " >>") end
  end)
end
pcall(stormDisplay)
