--[[mudlet
type: trigger
name: Caravan
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Misc Tracking
- Warnings
- Misc Alerts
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
- pattern: '^\([^)]+\): A caravan bearing '
  type: 1
- pattern: '^\([^)]+\): Our caravan from '
  type: 1
- pattern: '^The industrious bustle of workers in '
  type: 1
]]--

-- CARAVANS, a new game system: a caravan on the road means PvP (the maintainer, 2026-12-07: "We need a highlight and huge echo
-- for the caravan announcements"). The lines, verbatim: kb/raw/live/2026-12-07_caravan_army_line.txt. The patterns match an
-- early phrase (the wrap rule); the rest of the line is read here. ALERT highlight (style guide section 6); a departure or a
-- city that prepares one gets the banner (section 5: an alarm that needs action now), a border crossing only the highlight.
local from, at = line:match("has departed from (.-), awaiting escort at (.-)%.$")
local city = line:match("^The industrious bustle of workers in (.-) echoes .- as they prepare a caravan%.$")
local crossed = line:find("^%([^)]+%): Our caravan from ")
if not (from or city or crossed) then return end -- another line with the same opening: not a caravan
if leviHighlight then leviHighlight("alert") end
if from then
  ataxia_boxEcho("Caravan - PvP", "red")
  leviEcho("caravan", "Departed from " .. from .. ", awaiting escort at " .. at .. ".")
elseif city then
  ataxia_boxEcho("Caravan soon - PvP", "red")
  leviEcho("caravan", city .. " prepares a caravan.")
end
