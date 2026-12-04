-- test_ui_bars.lua -- `levibars` (manual section 11, fault 2) and the look of the vital bars, stage 2 of
-- docs/plans/ui-look-migration.md. The real 007, the real 047, the real 016_buildVitalBars.lua and the real
-- alias script run; Geyser is a stand-in that records what is built. Every global is put back at the end.

local before = {}
for k, v in pairs(_G) do before[k] = v end
require("mock_mudlet")
local MISC = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/"
local LS = "src_new/scripts/levi_ataxia/levi/levi_scripts/"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/zgui_redux/007_(LEVIBARS)_Vital_Bars.lua"
local savedContains = table.contains

local ok, err = pcall(function()

color_table = nil
ataxiagui = nil
dofile(MISC .. "007_Custom_Colour_Table.lua")
dofile(MISC .. "047_Style.lua")

-- What the fake Geyser records
local made, gauges, said = {}, {}, {}
local function reset()
  made, gauges, said = {}, {}, {}
  ataxiagui.barBand = nil
end
local function sheet(owner)
  return { calls = {}, setStyleSheet = function(self, css) self.calls[#self.calls + 1] = css end }
end
Adjustable = { Container = {} }
function Adjustable.Container:new(args, parent)
  local w = { args = args, visible = nil }
  function w:show() self.visible = true end
  function w:hide() self.visible = false end
  made[#made + 1] = w
  return w
end
Geyser = { Container = {}, Gauge = {} }
function Geyser.Container:new(args, parent) return { args = args } end
function Geyser.Gauge:new(args, parent)
  local g = { args = args, front = sheet(), back = sheet(), values = {}, text = nil }
  function g:setValue(a, b) self.values[#self.values + 1] = { a, b } end
  function g:echo(t) self.text = t end
  gauges[args.name] = g
  return g
end
main = nil   -- Mudlet has no global `main`; the parent is nil (the main window)
setFontSize = function() end
getMudletHomeDir = function() return "E:/Temp/levibars-test-no-such-folder" end
local savedSave, savedLoad = table.save, table.load
table.save = function() end
table.load = function() end
local savedExists = io.exists
io.exists = function() return false end
ataxiaEcho = function(t) said[#said + 1] = t end

ataxia = { vitals = { hp = 900, hpp = 90, mp = 500, mpp = 50, wp = 100, wpp = 20, ep = 100, epp = 100 } }
_ataxia_backup = nil
local mock = require("mock_mudlet")
local LOADED = "ataxia system loaded"
local savedHandlers = mock.named_handlers[LOADED]
mock.named_handlers[LOADED] = {}              -- only our own handler runs when a test raises the event
local savedTemp = ataxiaTemp
local savedKill = killAnonymousEventHandler
ataxiaTemp = {}
dofile(LS .. "build_windows/016_buildVitalBars.lua")

local function alias(text)
  matches = { "levibars" .. (text and (" " .. text) or ""), text }
  dofile(ALIAS)
end

local function fresh()
  reset()
  ataxia.bars.config = {}
  for _, n in ipairs({ "health", "mana", "willpower", "endurance", "cape" }) do ataxia.bars[n] = nil end
end

describe("levibars builds the bars on first use, and only once", function()
  it("no bars exist after the load: nothing is built at login", function()
    fresh()
    expect(#made).toBe(0)
    expect(ataxia.bars.isBuilt()).toBeFalse()
  end)

  it("levibars (status) builds nothing and says so in one block", function()
    fresh()
    alias(nil)
    expect(#made).toBe(0)
    expect(said[1]).toBe("Vital Bars: <grey>OFF<reset> (not built yet: levibars on builds them)")
  end)

  it("levibars on: builds the five windows, shows the three that are switched on, says it in ONE line", function()
    fresh()
    alias("on")
    expect(#made).toBe(5)
    expect(made[1].args.name).toBe("ataxia.bars.health.window")
    expect(made[5].args.name).toBe("ataxia.bars.cape.window")
    expect(made[1].visible).toBe(true)
    expect(made[2].visible).toBe(true)
    expect(made[3].visible).toBe(false)   -- willpower is off by default
    expect(made[4].visible).toBe(false)
    expect(made[5].visible).toBe(true)
    expect(#said).toBe(1)
    expect(said[1]).toBe("Vital Bars: <green>ON<reset> -- showing health, mana, cape (built just now)")
  end)

  it("a second levibars on builds nothing again", function()
    alias("on")
    expect(#made).toBe(5)
    expect(#said).toBe(2)
    expect(said[2]).toBe("Vital Bars: <green>ON<reset> -- showing health, mana, cape")
  end)

  it("levibars off hides them, in one line, and builds nothing", function()
    alias("off")
    expect(#made).toBe(5)
    expect(made[1].visible).toBe(false)
    expect(#said).toBe(3)
    expect(said[3]).toBe("Vital Bars: <grey>OFF<reset> -- hidden; levibars on shows them")
  end)

  it("levibars <name> as the first command builds the bars, toggles the bar and says both in one line", function()
    fresh()
    alias("willpower")
    expect(#made).toBe(5)
    expect(#said).toBe(1)
    expect(said[1]).toBe("Willpower bar: <green>ON<reset> -- built the bars -- hidden until levibars on")
  end)

  it("levibars off as the first command builds them hidden and says so", function()
    fresh()
    alias("off")
    expect(#made).toBe(5)
    expect(said[1]).toBe("Vital Bars: <grey>OFF<reset> -- hidden (built just now); levibars on shows them")
  end)

  it("a loaded save leaves an EMPTY table for each bar: that is not built", function()
    fresh()
    for _, n in ipairs({ "health", "mana", "willpower", "endurance", "cape" }) do ataxia.bars[n] = {} end
    expect(ataxia.bars.isBuilt()).toBeFalse()
    alias("on")
    expect(#made).toBe(5)
    expect(said[1]:find("(built just now)", 1, true) ~= nil).toBeTrue()
  end)

  it("when Geyser is not ready it says FAILED with the reason and builds nothing", function()
    fresh()
    local saved = Adjustable
    Adjustable = nil
    local ok2, e2 = pcall(alias, "on")
    Adjustable = saved
    if not ok2 then error(e2, 0) end
    expect(#made).toBe(0)
    expect(said[1]).toBe("Vital bars: <indian_red>FAILED<reset> -- they could not be built (Geyser is not ready)")
  end)

  it("levibars reset builds fresh windows with autoLoad off", function()
    fresh()
    alias("reset")
    expect(#made).toBe(5)
    expect(made[1].args.autoLoad).toBe(false)
    expect(said[1]).toBe("Vital bar positions reset to defaults")
  end)
end)

describe("the look of a bar: the chrome and the HUD ramp", function()
  it("the window frame is the chrome, with the style module's strings", function()
    fresh()
    alias("on")
    local a = made[1].args
    expect(a.adjLabelstyle).toBe("background-color:rgba(0,0,0,235); border: 1px solid #404040;")
    expect(a.lockStyle).toBe("border: 1px solid #404040;")
    expect(a.buttonstyle).toBe(ataxiagui.style.CHROME.buttonstyle)
    expect(a.autoLoad).toBe(nil)          -- a first build loads the saved position
  end)

  it("the empty part is #303030 and a new bar starts in the low band", function()
    local g = gauges["ataxia.bars.health.gauge"]
    expect(g.back.calls[1]).toBe("background-color: #303030; border: 1px solid #303030; border-radius: 3px;")
    expect(g.front.calls[1]).toBe("background-color: #ff6060; border: 1px solid #ff6060; border-radius: 3px;")
  end)

  it("the bands are 66 and up, 33 to 65, under 33", function()
    expect(ataxia.bars.band(100)).toBe("high")
    expect(ataxia.bars.band(66)).toBe("high")
    expect(ataxia.bars.band(65)).toBe("mid")
    expect(ataxia.bars.band(33)).toBe("mid")
    expect(ataxia.bars.band(32)).toBe("low")
    expect(ataxia.bars.band(nil)).toBe("low")
  end)

  it("update: green at 90 percent, amber at 50, indian_red at 20; the style is set only when the band changes", function()
    ataxia.bars.config.masterEnabled = true
    ataxia.bars.config.enabled = { health = true, mana = true, willpower = true, endurance = true, cape = true }
    ataxia.bars.update()
    local h, m, w, e = gauges["ataxia.bars.health.gauge"], gauges["ataxia.bars.mana.gauge"],
      gauges["ataxia.bars.willpower.gauge"], gauges["ataxia.bars.endurance.gauge"]
    expect(h.front.calls[#h.front.calls]).toBe("background-color: #33ff33; border: 1px solid #33ff33; border-radius: 3px;")
    expect(m.front.calls[#m.front.calls]).toBe("background-color: #ffb000; border: 1px solid #ffb000; border-radius: 3px;")
    expect(w.front.calls[#w.front.calls]).toBe("background-color: #ff6060; border: 1px solid #ff6060; border-radius: 3px;")
    expect(e.front.calls[#e.front.calls]).toBe("background-color: #33ff33; border: 1px solid #33ff33; border-radius: 3px;")
    local n = #h.front.calls
    ataxia.bars.update()
    expect(#h.front.calls).toBe(n)       -- same band: no second stylesheet
    expect(h.values[#h.values][1]).toBe(90)
  end)

  it("the 4-letter word and the value are on the gauge", function()
    expect(gauges["ataxia.bars.health.gauge"].text).toBe("<center><b>HP 900</b>")
    expect(gauges["ataxia.bars.mana.gauge"].text).toBe("<center><b>MP 500</b>")
  end)

  it("the cape bar is coloured by the time left (green with 80 of 100 s left), and its text is the cape window's", function()
    local saved = zgui
    zgui = {
      capeView = function() return { left = 80, reset = 100 } end,
      capeText = function(v) return "11/50 - 80 seconds" end,
    }
    local ok2, e2 = pcall(ataxia.bars.updateCape)
    zgui = saved
    if not ok2 then error(e2, 0) end
    local c = gauges["ataxia.bars.cape.gauge"]
    expect(c.front.calls[#c.front.calls]).toBe("background-color: #33ff33; border: 1px solid #33ff33; border-radius: 3px;")
    expect(c.text).toBe("<center><b>11/50 - 80 seconds</b>")
  end)

  it("a gauge with no front (a test stand-in, or a half-built bar) is skipped, not thrown", function()
    ataxia.bars.health.gauge.front = nil
    local ok2 = pcall(ataxia.bars.update)
    expect(ok2).toBeTrue()
  end)

  it("no stylesheet string of the file holds a literal colour: all come from the module", function()
    local f = io.open(LS .. "build_windows/016_buildVitalBars.lua", "r")
    local code = {}
    for l in f:lines() do if not l:match("^%s*%-%-") then code[#code + 1] = l end end
    f:close()
    local src = table.concat(code, " ")
    expect(src:find("#%x%x%x%x%x%x")).toBe(nil)
    expect(src:find("rgba?%(")).toBe(nil)
  end)
end)


describe("L9: zstyle says that the chat and the bars follow the LEVI style manual", function()
  it("one leviEcho line with the setup tag, pure ASCII", function()
    local savedEcho, savedZgui, savedCecho, savedMatches = leviEcho, zgui, cecho, matches
    local lines = {}
    leviEcho = function(tag, text) lines[#lines + 1] = { tag, text } end
    zgui = { styles = {} }
    cecho = function() end
    matches = { "zstyle" }
    local ok2, e2 = pcall(dofile, "src_new/aliases/levi_ataxia/for_levi/levi_062424/zgui_redux/004_(ZSTYLE)_Style_Windows.lua")
    leviEcho, zgui, cecho, matches = savedEcho, savedZgui, savedCecho, savedMatches
    if not ok2 then error(e2, 0) end
    expect(#lines).toBe(1)
    expect(lines[1][1]).toBe("setup")
    expect(lines[1][2]).toBe("zstyle changes the old zgui windows only; the chat and the vital bars follow the LEVI style manual.")
  end)
end)

describe("review fixes of v4.7.617: no global main, the real vitals caller, the saved choice, the first positions", function()
  it("H1: the global main does not exist (as in Mudlet) and levibars on builds 5 windows", function()
    fresh()
    expect(main).toBe(nil)
    alias("on")
    expect(#made).toBe(5)
    expect(said[1]).toBe("Vital Bars: <green>ON<reset> -- showing health, mana, cape (built just now)")
  end)

  it("H1: levibars reset works with no global main", function()
    fresh()
    alias("reset")
    expect(#made).toBe(5)
    expect(said[1]).toBe("Vital bar positions reset to defaults")
  end)

  it("M2: the five bars start under each other: y is 0, 37, 74, 111, 148", function()
    fresh()
    alias("on")
    expect(made[1].args.y).toBe(0)
    expect(made[2].args.y).toBe(37)
    expect(made[3].args.y).toBe(74)
    expect(made[4].args.y).toBe(111)
    expect(made[5].args.y).toBe(148)
  end)

  it("M2: a reset puts them under each other too", function()
    fresh()
    alias("reset")
    expect(made[5].args.y).toBe(148)
  end)

  it("H2: the real ataxiagui_updateVitals fills the health gauge for a default player (usegui false, no zgui panel)", function()
    fresh()
    alias("on")
    dofile("src_new/scripts/levi_ataxia/levi/ataxia/gui_stuff/004_Vitals_Related.lua")
    ataxia.usegui = false
    ataxiagui.balIdentifier = nil
    ataxia.vitals = { hp = 777, hpp = 77, mp = 400, mpp = 40, wp = 100, wpp = 20, ep = 100, epp = 100 }
    ataxiagui_updateVitals()
    local h = gauges["ataxia.bars.health.gauge"]
    expect(h.text).toBe("<center><b>HP 777</b>")
    expect(h.values[#h.values][1]).toBe(77)
    expect(gauges["ataxia.bars.mana.gauge"].text).toBe("<center><b>MP 400</b>")
    ataxia.usegui = nil
    ataxia.vitals = { hp = 900, hpp = 90, mp = 500, mpp = 50, wp = 100, wpp = 20, ep = 100, epp = 100 }
  end)

  it("H2: with the bars off or not built the real caller changes nothing and does not throw", function()
    fresh()
    ataxia.usegui = false
    ataxiagui.balIdentifier = nil
    local ok2 = pcall(ataxiagui_updateVitals)
    expect(ok2).toBeTrue()
    expect(#made).toBe(0)
  end)

  it("fix review M1: an error in the bars never stops the real caller (the flee path calls it), and is said once", function()
    fresh()
    alias("on")
    dofile("src_new/scripts/levi_ataxia/levi/ataxia/gui_stuff/004_Vitals_Related.lua")
    ataxia.usegui = false
    ataxiagui.balIdentifier = nil
    local realUpdate = ataxia.bars.update
    ataxia.bars.update = function() error("gauge gone", 0) end
    ataxiaTemp.barsUpdateError = nil
    reset()
    local ok1 = pcall(ataxiagui_updateVitals)
    local ok2 = pcall(ataxiagui_updateVitals)
    ataxia.bars.update = realUpdate
    local kept = ataxiaTemp.barsUpdateError
    ataxiaTemp.barsUpdateError = nil
    ataxia.usegui = nil
    expect(ok1).toBeTrue()
    expect(ok2).toBeTrue()
    expect(#said).toBe(1)
    expect(said[1]).toBe("Vital bars: <indian_red>FAILED<reset> -- gauge gone (said once; levibars reset rebuilds them)")
    expect(kept).toBe("gauge gone")
  end)

  it("M1: a saved levibars on builds the bars after the settings load, and fills them", function()
    fresh()
    local se, sl = io.exists, table.load
    io.exists = function() return true end
    table.load = function(path, t) t.masterEnabled = true; t.enabled = {} end
    local ok2, e2 = pcall(raiseEvent, LOADED)
    io.exists, table.load = se, sl
    if not ok2 then error(e2, 0) end
    expect(ataxia.bars.isBuilt()).toBeTrue()
    expect(#made).toBe(5)
    expect(gauges["ataxia.bars.health.gauge"].text).toBe("<center><b>HP 900</b>")
  end)

  it("M1: a saved levibars off builds nothing at the load", function()
    fresh()
    local se, sl = io.exists, table.load
    io.exists = function() return true end
    table.load = function(path, t) t.masterEnabled = false; t.enabled = {} end
    local ok2, e2 = pcall(raiseEvent, LOADED)
    io.exists, table.load = se, sl
    if not ok2 then error(e2, 0) end
    expect(ataxia.bars.isBuilt()).toBeFalse()
    expect(#made).toBe(0)
  end)

  it("M1: no saved file builds nothing at the load (the default is off)", function()
    fresh()
    local ok2, e2 = pcall(raiseEvent, LOADED)
    if not ok2 then error(e2, 0) end
    expect(#made).toBe(0)
  end)

  it("M1: loading the script again kills the old handler id (on ataxiaTemp) and leaves one", function()
    local kills = {}
    killAnonymousEventHandler = function(id) kills[#kills + 1] = id end
    local firstId = ataxiaTemp.barsLoadHandler
    expect(firstId).toBe(1)
    dofile(LS .. "build_windows/016_buildVitalBars.lua")
    killAnonymousEventHandler = savedKill
    expect(#kills).toBe(1)
    expect(kills[1]).toBe(1)
    expect(ataxiaTemp.barsLoadHandler).toBe(2)
  end)
end)

table.save, table.load = savedSave, savedLoad
mock.named_handlers[LOADED] = savedHandlers
ataxiaTemp = savedTemp
killAnonymousEventHandler = savedKill
table.contains = savedContains
io.exists = savedExists
end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
