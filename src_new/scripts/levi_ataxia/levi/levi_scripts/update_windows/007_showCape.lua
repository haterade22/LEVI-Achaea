--[[mudlet
type: script
name: showCape
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- ZulahGUI - Saonji Edit
- zGUI Redux
- Update Windows
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- The cape window (built by build_windows/002_buildCape) and the vital bar's cape gauge
-- (build_windows/016 ataxia.bars.updateCape) SHOW the death cape; they do not count it. The one owner
-- is ataxiaCape (mnemosyne/021): the kills, the time since the last one, and the reset time (180 s
-- told, or the measured one: kb/items/talisman-deathcape.md, conflict #87). Until 2026-12-04 this file
-- counted on its own, a tick to a fixed 240 s, and no trigger fed it: the kill line wraps.

local FULL_STYLE = [[
		    border-width: 2px;
		    border-color: darkred;
		    border-style: solid;
		    border-radius: 7;
		    padding: 3px;
	    ]]
local COUNT_STYLE = [[
	  	  background-color: QLinearGradient( x1: 0, y1: 0, x2: 0, y2: 1, stop: 0 #555555, stop: 0.1 #555555, stop: 0.49 #333333, stop: 0.5 #333333, stop: 1 #555555);
		    border-width: 1px;
		    border-color: black;
		    border-style: solid;
		    border-radius: 7;
		    padding: 3px;
	    ]]
local EMPTY_STYLE = [[
		  background-color:rgba(20,20,20,50%);
		  border-width: 1px;
		  border-color: black;
		  border-style: solid;
		  border-radius: 7;
		  padding: 3px;
	  ]]

-- What the owner says now: { count, left, reset, full }, or nil before 021 is loaded.
function zgui.capeView()
  if ataxiaCape and ataxiaCape.view then
    local ok, v = pcall(ataxiaCape.view)
    if ok and type(v) == "table" then return v end
  end
  return nil
end

-- The text of the bar: "FULL - 41 seconds" or "12/50 - 41 seconds". Shared with the vital bar (016).
function zgui.capeText(v)
  if not (v and v.left and v.left > 0) then return nil end
  if v.count >= (v.full or 50) then return "FULL - " .. v.left .. " seconds" end
  return v.count .. "/" .. (v.full or 50) .. " - " .. v.left .. " seconds"
end

function zgui.showCape()
  local v = zgui.capeView()
  local text = zgui.capeText(v)
  if not text then return zgui.clearCape() end
  local bar = zgui.cape and zgui.cape.capebar
  if bar then
    bar:setValue(v.left, v.reset)
    bar.back:setStyleSheet(v.count >= (v.full or 50) and FULL_STYLE or COUNT_STYLE)
    bar:echo("<center>" .. text)
  end
  -- Update movable cape bar if enabled
  if ataxia.bars and ataxia.bars.updateCape then ataxia.bars.updateCape() end
end

-- A kill (ataxiaCape.onKill): show it, and tick once a second until the time is out.
function zgui.renewCape()
  zgui.showCape()
  if enableTimer then enableTimer("Deathcape Timer") end
end

function zgui.clearCape()
  if disableTimer then disableTimer("Deathcape Timer") end
  local bar = zgui.cape and zgui.cape.capebar
  if bar then
    local v = zgui.capeView()
    bar:setValue(0, (v and v.reset) or 180)
    bar:echo("")
    bar.back:setStyleSheet(EMPTY_STYLE)
  end
  -- Update movable cape bar if enabled
  if ataxia.bars and ataxia.bars.updateCape then ataxia.bars.updateCape() end
end
