-- test_ui_map.lua -- the Map window and the Wilderness console, stage 2 of docs/plans/ui-look-migration.md
-- (manual section 11, row Map and the fault "The Wilderness console names four colours that our colour table
-- does not have"). The real 007 colour table, the real 047 module, the real 002_buildMap.lua and the real
-- 001_WildernessCoords.lua run; Geyser and the Mudlet console are stand-ins. Every global is put back at the end.

local before = {}
for k, v in pairs(_G) do before[k] = v end
require("mock_mudlet")
local MISC = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/"
local LS = "src_new/scripts/levi_ataxia/levi/levi_scripts/"
local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end

local ok, err = pcall(function()

color_table = nil
ataxiagui = nil
dofile(MISC .. "007_Custom_Colour_Table.lua")
dofile(MISC .. "047_Style.lua")

-- ---------------------------------------------------------------------------
-- The Map window
-- ---------------------------------------------------------------------------
local container, titles = nil, {}
local function dummy()
  return setmetatable({}, { __index = function() return function() end end })
end
Adjustable = { Container = {} }
function Adjustable.Container:new(args, parent)
  container = args
  local w = dummy()
  w.setTitle = function(_, text, colour) titles[#titles + 1] = { text, colour } end
  return w
end
Geyser = {}
for _, n in ipairs({ "Container", "HBox", "Label", "Mapper", "MiniConsole" }) do
  Geyser[n] = { new = function() return dummy() end }
end
main = {}
setBackgroundColor, showWindow, hideWindow, setFontSize = function() end, function() end, function() end, function() end
zgui = { modules = {}, adjLabelstyle = "OLD FRAME" }
local savedContains = table.contains
table.contains = function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
dofile(LS .. "zulahgui_-_saonji_edit/002_buildMap.lua")

describe("the Map window has the chrome of section 2 and the title Map", function()
  it("takes the frame, buttons, title style and lock border from the style module", function()
    container, titles = nil, {}
    zgui.buildMap()
    expect(container.name).toBe("zgui.map.window")
    expect(container.adjLabelstyle).toBe("background-color:rgba(0,0,0,235); border: 1px solid #404040;")
    expect(container.lockStyle).toBe("border: 1px solid #404040;")
    expect(container.titleText).toBe("Map")
    expect(container.titleStyle).toBe("color: gray; font-size: 8pt;")
    expect(container.buttonstyle).toBe(ataxiagui.style.CHROME.buttonstyle)
    expect(#titles).toBe(0)        -- the title is the container's own, with the chrome's style
  end)

  it("keeps the old frame and the old title while the style module is missing", function()
    local saved = ataxiagui
    ataxiagui = nil
    container, titles = nil, {}
    local ok2, e2 = pcall(zgui.buildMap)
    ataxiagui = saved
    if not ok2 then error(e2, 0) end
    expect(container.adjLabelstyle).toBe("OLD FRAME")
    expect(container.titleText).toBe("Map")
    expect(container.titleStyle).toBe(nil)
    expect(titles[1][1]).toBe("Map")
    expect(titles[1][2]).toBe("gray")
  end)

  it("the Mapper container itself is unchanged: the Mudlet mapper keeps its own room colours", function()
    local src = read(LS .. "zulahgui_-_saonji_edit/002_buildMap.lua")
    expect(src:find("Geyser.Mapper:new", 1, true) ~= nil).toBeTrue()
    expect(src:find("setBackgroundColor(\"Wilderness\", 0,0,0,255)", 1, true) ~= nil).toBeTrue()
  end)
end)

-- ---------------------------------------------------------------------------
-- The Wilderness console
-- ---------------------------------------------------------------------------
dofile(LS .. "wildwalker/007_pairsByKeys.lua")
dofile(LS .. "wildwalker/001_WildernessCoords.lua")

local drawn = {}
local savedCecho, savedChunk = cecho, chunk
-- Like Mudlet: cecho(window, text), and a colour name that is not in color_table throws.
local function strictCecho(win, text)
  assert(win == "Wilderness", "every line goes to the Wilderness console, not '" .. tostring(win) .. "'")
  for name in tostring(text):gmatch("<([%a_][%w_]*)>") do
    if name ~= "reset" and not color_table[name] then error("unknown colour name: " .. name, 0) end
  end
  drawn[#drawn + 1] = text
end

local function draw()
  drawn = {}
  cecho = strictCecho
  gmcp = { Room = { Info = { ohmap = true, environment = "Wilderness", num = "7120130" } } }
  wildernessExits = {
    Alpha = { name = "Alpha Town", x = 620, y = -380 },
    Beta = { name = "Beta Keep", x = 650, y = -300 },
    Gamma = { name = "Far Gamma", x = 5000, y = -5000 },
  }
  wildernessWhere = "Alpha"
  directionsTo = function(k) if k == "Alpha" then return "enter" end return "north" end
  local ok2, e2 = pcall(WildernessCoords)
  cecho = savedCecho
  if not ok2 then error(e2, 0) end
  return drawn
end

describe("the Wilderness console", function()
  it("frame and labels grey, values white, the room we are in green, a direction cyan", function()
    local d = draw()
    expect(#d).toBe(5)
    expect(d[1]).toBe("<grey>-----[ Wilderness Coords ]----")
    expect(d[2]).toBe("\n<grey>-- Chunk: <white>7")
    expect(d[3]).toBe("<grey> : X:<white>620<grey> Y:<white>-380 <grey>--\n")
    expect(d[4]).toBe("\n<green>Alpha Town<grey> is <green>all around you!")
    expect(d[5]).toBe("\n<white>Beta Keep<grey> is <grey>to the <cyan>north")
  end)

  it("a room far away is left out, and the room we are in is always listed", function()
    local d = draw()
    expect(table.concat(d):find("Far Gamma", 1, true)).toBe(nil)
    wildernessWhere = "Gamma"
    local saved = cecho
    drawn = {}
    cecho = strictCecho
    local ok2, e2 = pcall(WildernessCoords)
    cecho = saved
    if not ok2 then error(e2, 0) end
    expect(table.concat(drawn):find("<green>Far Gamma<grey> is <grey>to the <cyan>north", 1, true) ~= nil).toBeTrue()
  end)

  it("draws the same with no style module, and every name is in 007", function()
    local saved = ataxiagui
    ataxiagui = nil
    local ok2, d = pcall(draw)
    ataxiagui = saved
    if not ok2 then error(d, 0) end
    expect(d[5]).toBe("\n<white>Beta Keep<grey> is <grey>to the <cyan>north")
  end)

  it("a name that 007 lacks throws, as it does in Mudlet (the check can fail)", function()
    local ok2 = pcall(strictCecho, "Wilderness", "<ansiLightRed>x")
    expect(ok2).toBeFalse()
  end)

  it("the file writes no ansi name outside a comment, and each name it can write is in 007", function()
    local src = read(LS .. "wildwalker/001_WildernessCoords.lua")
    local code = {}
    for l in src:gmatch("[^\n]+") do
      if not l:match("^%s*%-%-") then code[#code + 1] = l end
    end
    local text = table.concat(code, "\n")
    expect(text:find("ansi", 1, true)).toBe(nil)
    local used = {}
    for name in text:gmatch('or "([%a_][%w_]*)"') do used[name] = true end
    for name in text:gmatch("<([%a_][%w_]*)>") do used[name] = true end
    local n = 0
    for name in pairs(used) do
      n = n + 1
      expect(color_table[name] ~= nil).toBeTrue()
    end
    expect(n).toBe(4)   -- grey, white, green, cyan
  end)
end)

cecho, chunk = savedCecho, savedChunk
table.contains = savedContains
end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
