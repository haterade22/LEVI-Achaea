--[[mudlet
type: script
name: buildVitalBars
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- ZulahGUI - Saonji Edit
- zGUI Redux
- Build Windows
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-------------------------------------------------
--  ataxia.bars — Configurable Movable Vital Bars
--
--  Each bar is an Adjustable.Container with a
--  Geyser.Gauge inside. Positions auto-save.
--
--  The bars are built when they are wanted, never for a player who did not ask (a build for everybody would
--  change every screen): after the settings load, when the saved `levibars on` is true (handler on
--  "ataxia system loaded" at the end of this file); otherwise on the first `levibars on`, `levibars off`,
--  `levibars <name>` or `levibars reset`. A saved `off` builds nothing at the load.
--
--  Alias: levibars          — show status
--         levibars on/off   — master toggle
--         levibars <name>   — toggle individual bar
--         levibars reset    — reset all positions
--
--  THE LOOK (UI manual sections 2 and 4, style module ataxiagui.style, read at CALL time): the window
--  frame is the chrome; the filled part follows the HUD ramp by percent (66 and up green, 33 to 65
--  goldenrod, under 33 indian_red) in the Qt colours of those roles; the empty part is #303030. A bar
--  has no title (it is 35 px high); its 4-letter label is on the gauge.
--
--  `ataxia.bars.<name>` holds Geyser objects under the SAVED `ataxia` table. The save drops each object
--  (001_Save_Load_Settings.lua, sanitizeForSave: a table with a metatable is not written), but leaves an
--  empty `ataxia.bars.<name>` table, so "built" is `bar.window ~= nil`, never `bar ~= nil`.
-------------------------------------------------

ataxia.bars = ataxia.bars or {}
ataxia.bars.config = ataxia.bars.config or {}

-- Bar definitions: order, label, and the 4-letter word on the gauge (a colour is never the only signal)
local barDefs = {
  health = { order = 1, label = "Health", short = "HP" },
  mana = { order = 2, label = "Mana", short = "MP" },
  willpower = { order = 3, label = "Willpower", short = "WP" },
  endurance = { order = 4, label = "Endurance", short = "EP" },
  cape = { order = 5, label = "Cape", short = "CAPE" },
}

-- Ordered list of bar names
local barOrder = {"health", "mana", "willpower", "endurance", "cape"}

-------------------------------------------------
-- Save / Load config
-------------------------------------------------
local function getConfigPath()
  return getMudletHomeDir() .. "/ataxia_bars_config.lua"
end

function ataxia.bars.saveConfig()
  local save = {}
  save.enabled = ataxia.bars.config.enabled or {}
  save.masterEnabled = ataxia.bars.config.masterEnabled
  table.save(getConfigPath(), save)

  -- Profile backup (re-read from file to avoid circular ref issues)
  _ataxia_backup = _ataxia_backup or {}
  _ataxia_backup.bars_config = {}
  table.load(getConfigPath(), _ataxia_backup.bars_config)
end

function ataxia.bars.loadConfig()
  local path = getConfigPath()
  if io.exists(path) then
    local save = {}
    table.load(path, save)
    ataxia.bars.config.enabled = save.enabled or {}
    if save.masterEnabled ~= nil then
      ataxia.bars.config.masterEnabled = save.masterEnabled
    end
  elseif _ataxia_backup and _ataxia_backup.bars_config then
    local save = _ataxia_backup.bars_config
    ataxia.bars.config.enabled = save.enabled or {}
    if save.masterEnabled ~= nil then
      ataxia.bars.config.masterEnabled = save.masterEnabled
    end
  end

  -- Defaults: health, mana, cape on; wp/ep off
  if ataxia.bars.config.masterEnabled == nil then
    ataxia.bars.config.masterEnabled = false
  end
  if not ataxia.bars.config.enabled then ataxia.bars.config.enabled = {} end
  if ataxia.bars.config.enabled.health == nil then ataxia.bars.config.enabled.health = true end
  if ataxia.bars.config.enabled.mana == nil then ataxia.bars.config.enabled.mana = true end
  if ataxia.bars.config.enabled.willpower == nil then ataxia.bars.config.enabled.willpower = false end
  if ataxia.bars.config.enabled.endurance == nil then ataxia.bars.config.enabled.endurance = false end
  if ataxia.bars.config.enabled.cape == nil then ataxia.bars.config.enabled.cape = true end
end

-------------------------------------------------
-- The look: the HUD ramp by percent, from the style module
-------------------------------------------------
-- The band of a percent, the same limits as the HUD bar of the style module (S.hudBar).
function ataxia.bars.band(pct)
  pct = tonumber(pct) or 0
  if pct >= 66 then return "high" end
  if pct >= 33 then return "mid" end
  return "low"
end

-- Each band is the role of the manual whose border hue is the ramp colour: green is HERE, goldenrod is
-- CAUTION, indian_red is DANGER. The Qt strings come from the module; there is none in this file.
local BAND_ROLE = { high = "here", mid = "caution", low = "danger" }

local function chromeOf()
  local S = ataxiagui and ataxiagui.style
  return S and S.CHROME or {}
end

local function frontStyle(band)
  local S = ataxiagui and ataxiagui.style
  local role = S and S.ROLE and S.ROLE[BAND_ROLE[band]]
  if not role then return nil end
  return "background-color: " .. role.border .. "; border: 1px solid " .. role.border .. "; border-radius: 3px;"
end

local function backStyle()
  local S = ataxiagui and ataxiagui.style
  local role = S and S.ROLE and S.ROLE.plain
  if not role then return nil end
  return "background-color: " .. role.border .. "; border: 1px solid " .. role.border .. "; border-radius: 3px;"
end

-- Set the colour of a bar's filled part for a percent. The band of each bar is kept in `ataxiagui.barBand`
-- (not saved), so the stylesheet is set only when the band changes. Returns true, or false and the reason.
local function applyBand(name, pct)
  local bar = ataxia.bars[name]
  if not (bar and bar.gauge and bar.gauge.front and bar.gauge.front.setStyleSheet) then
    return false, "no gauge for the " .. tostring(name) .. " bar"
  end
  local band = ataxia.bars.band(pct)
  ataxiagui = ataxiagui or {}
  ataxiagui.barBand = ataxiagui.barBand or {}
  if ataxiagui.barBand[name] == band then return true end
  local css = frontStyle(band)
  if not css then return false, "the style module is not loaded" end
  bar.gauge.front:setStyleSheet(css)
  ataxiagui.barBand[name] = band
  return true
end

-------------------------------------------------
-- Build a single bar (fresh = true: the default position, not the saved one)
-------------------------------------------------
local function buildBar(name, fresh)
  local def = barDefs[name]
  if not def then return end
  local chrome = chromeOf()

  local bar = {}
  ataxia.bars[name] = bar
  ataxiagui = ataxiagui or {}
  ataxiagui.barBand = ataxiagui.barBand or {}
  ataxiagui.barBand[name] = nil

  local opts = {
    name = "ataxia.bars." .. name .. ".window",
    x = 0, y = (def.order - 1) * 37,
    width = 250, height = 35,
    adjLabelstyle = chrome.adjLabelstyle,
    buttonstyle = chrome.buttonstyle,
    lockStyle = chrome.lockStyle,
    buttonFontSize = 5,
    buttonsize = 10,
  }
  if fresh then opts.autoLoad = false end
  -- `main` is nil in Mudlet (nil parent = the main window); never guard on it
  bar.window = Adjustable.Container:new(opts, main)

  bar.container = Geyser.Container:new({
    name = "ataxia.bars." .. name .. ".back",
    x = 0, y = 0,
    width = "100%", height = "100%",
  }, bar.window)

  bar.gauge = Geyser.Gauge:new({
    name = "ataxia.bars." .. name .. ".gauge",
    x = "2%", y = "2%",
    width = "96%", height = "96%",
  }, bar.container)

  local back = backStyle()
  if back then bar.gauge.back:setStyleSheet(back) end
  applyBand(name, 0)
  bar.gauge:setValue(0, 100)

  setFontSize("ataxia.bars." .. name .. ".gauge", 9)

  if ataxia.bars.config.masterEnabled and ataxia.bars.config.enabled[name] then
    bar.window:show()
  else
    bar.window:hide()
  end
end

-------------------------------------------------
-- Build all bars. Returns the number built, or nil and the reason.
-------------------------------------------------
function ataxia.bars.buildAll()
  if not (Adjustable and Adjustable.Container and Geyser and Geyser.Gauge and Geyser.Container) then
    return nil, "Geyser is not ready"
  end
  ataxia.bars.loadConfig()
  for _, name in ipairs(barOrder) do
    buildBar(name)
  end
  return #barOrder
end

-- Is any bar built? `bar.window`, not `bar`: a loaded save leaves an empty table for each name.
function ataxia.bars.isBuilt()
  for _, name in ipairs(barOrder) do
    local bar = ataxia.bars[name]
    if type(bar) == "table" and bar.window then return true end
  end
  return false
end

-- Build the bars on first use. Returns "built" (just now), "present" (already there), or nil and the reason.
function ataxia.bars.ensure()
  if ataxia.bars.isBuilt() then return "present" end
  local n, reason = ataxia.bars.buildAll()
  if not n then return nil, reason end
  return "built"
end

-- The saved choices, read once: toggles and the status line index `config.enabled`.
local function ensureConfig()
  if not ataxia.bars.config.enabled then ataxia.bars.loadConfig() end
end

-- "health, mana, cape" or "none": the bars that are switched on.
local function enabledList()
  ensureConfig()
  local on = {}
  for _, name in ipairs(barOrder) do
    if ataxia.bars.config.enabled[name] then on[#on + 1] = name end
  end
  return #on > 0 and table.concat(on, ", ") or "none"
end

-------------------------------------------------
-- Show / Hide helpers
-------------------------------------------------
function ataxia.bars.showAll()
  for _, name in ipairs(barOrder) do
    if ataxia.bars[name] and ataxia.bars[name].window then
      if ataxia.bars.config.enabled[name] then
        ataxia.bars[name].window:show()
      end
    end
  end
end

function ataxia.bars.hideAll()
  for _, name in ipairs(barOrder) do
    if ataxia.bars[name] and ataxia.bars[name].window then
      ataxia.bars[name].window:hide()
    end
  end
end

-------------------------------------------------
-- Toggle master on/off
-------------------------------------------------
function ataxia.bars.toggle(state)
  ensureConfig()
  if state == "on" then
    ataxia.bars.config.masterEnabled = true
    ataxia.bars.showAll()
  elseif state == "off" then
    ataxia.bars.config.masterEnabled = false
    ataxia.bars.hideAll()
  else
    ataxia.bars.config.masterEnabled = not ataxia.bars.config.masterEnabled
    if ataxia.bars.config.masterEnabled then
      ataxia.bars.showAll()
    else
      ataxia.bars.hideAll()
    end
  end
  ataxia.bars.saveConfig()
end

-------------------------------------------------
-- Toggle individual bar
-------------------------------------------------
function ataxia.bars.toggleBar(name, built)
  if not barDefs[name] then
    ataxiaEcho("Unknown bar: " .. tostring(name) .. ". Valid: health, mana, willpower, endurance, cape")
    return
  end
  ensureConfig()
  ataxia.bars.config.enabled[name] = not ataxia.bars.config.enabled[name]
  if ataxia.bars[name] and ataxia.bars[name].window then
    if ataxia.bars.config.masterEnabled and ataxia.bars.config.enabled[name] then
      ataxia.bars[name].window:show()
    else
      ataxia.bars[name].window:hide()
    end
  end
  local status = ataxia.bars.config.enabled[name] and "<green>ON" or "<grey>OFF"
  local note = ""
  if built then note = note .. " -- built the bars" end
  if not ataxia.bars.config.masterEnabled then note = note .. " -- hidden until levibars on" end
  ataxiaEcho(barDefs[name].label .. " bar: " .. status .. "<reset>" .. note)
  ataxia.bars.saveConfig()
end

-------------------------------------------------
-- Reset all positions
-------------------------------------------------
function ataxia.bars.resetPositions()
  if not (Adjustable and Adjustable.Container and Geyser and Geyser.Gauge and Geyser.Container) then
    ataxiaEcho("Vital bars: <indian_red>FAILED<reset> -- Geyser is not ready")
    return
  end
  ensureConfig()
  for _, name in ipairs(barOrder) do
    if ataxia.bars[name] and ataxia.bars[name].window then
      ataxia.bars[name].window:hide()
      ataxia.bars[name].window = nil
    end
  end
  -- Rebuild with default positions (autoLoad = false)
  for _, name in ipairs(barOrder) do
    buildBar(name, true)
  end
  ataxiaEcho("Vital bar positions reset to defaults")
end

-------------------------------------------------
-- Status display
-------------------------------------------------
function ataxia.bars.status()
  ensureConfig()
  local master = ataxia.bars.config.masterEnabled and "<green>ON" or "<grey>OFF"
  local built = ataxia.bars.isBuilt() and "built" or "not built yet: levibars on builds them"
  ataxiaEcho("Vital Bars: " .. master .. "<reset> (" .. built .. ")")
  for _, name in ipairs(barOrder) do
    local enabled = ataxia.bars.config.enabled[name]
    local status = enabled and "<green>ON" or "<grey>OFF"
    ataxiaEcho("  " .. barDefs[name].label .. ": " .. status)
  end
  ataxiaEcho("Commands: <cyan>levibars on/off<reset> | <cyan>levibars <name><reset> | <cyan>levibars reset")
end

-------------------------------------------------
-- Update function — called from ataxiagui_updateVitals
-------------------------------------------------
function ataxia.bars.update()
  if not ataxia.bars.config.masterEnabled then return end
  if not ataxia.vitals or not ataxia.vitals.hp then return end

  -- Health
  if ataxia.bars.health and ataxia.bars.health.gauge and ataxia.bars.config.enabled.health then
    ataxia.bars.health.gauge:setValue(ataxia.vitals.hpp, 100)
    applyBand("health", ataxia.vitals.hpp)
    ataxia.bars.health.gauge:echo("<center><b>" .. barDefs.health.short .. " " .. ataxia.vitals.hp .. "</b>")
  end

  -- Mana
  if ataxia.bars.mana and ataxia.bars.mana.gauge and ataxia.bars.config.enabled.mana then
    ataxia.bars.mana.gauge:setValue(ataxia.vitals.mpp, 100)
    applyBand("mana", ataxia.vitals.mpp)
    ataxia.bars.mana.gauge:echo("<center><b>" .. barDefs.mana.short .. " " .. ataxia.vitals.mp .. "</b>")
  end

  -- Willpower
  if ataxia.bars.willpower and ataxia.bars.willpower.gauge and ataxia.bars.config.enabled.willpower then
    ataxia.bars.willpower.gauge:setValue(ataxia.vitals.wpp, 100)
    applyBand("willpower", ataxia.vitals.wpp)
    ataxia.bars.willpower.gauge:echo("<center><b>" .. barDefs.willpower.short .. " " .. ataxia.vitals.wp .. "</b>")
  end

  -- Endurance
  if ataxia.bars.endurance and ataxia.bars.endurance.gauge and ataxia.bars.config.enabled.endurance then
    ataxia.bars.endurance.gauge:setValue(ataxia.vitals.epp, 100)
    applyBand("endurance", ataxia.vitals.epp)
    ataxia.bars.endurance.gauge:echo("<center><b>" .. barDefs.endurance.short .. " " .. ataxia.vitals.ep .. "</b>")
  end

  -- Cape is updated by zgui.showCape/zgui.renewCape, not here
end

-------------------------------------------------
-- Cape bar update — called from zgui.showCape
-------------------------------------------------
function ataxia.bars.updateCape()
  if not ataxia.bars.config.masterEnabled then return end
  if not ataxia.bars.cape or not ataxia.bars.cape.gauge then return end
  if not ataxia.bars.config.enabled.cape then return end

  -- The owner of the cape is ataxiaCape (mnemosyne/021), read through zgui.capeView (update_windows/007):
  -- the reset time is 180 s told or the measured one, never a fixed 240. Until 2026-12-04 this read
  -- zgui.cape, which only the cape WINDOW makes, so with the window closed the bar never moved.
  local v = zgui and zgui.capeView and zgui.capeView()
  local text = v and zgui.capeText and zgui.capeText(v)
  if text then
    ataxia.bars.cape.gauge:setValue(v.left, v.reset)
    applyBand("cape", (tonumber(v.reset) or 0) > 0 and (v.left / v.reset * 100) or 0)
    ataxia.bars.cape.gauge:echo("<center><b>" .. text .. "</b>")
  else
    ataxia.bars.cape.gauge:setValue(0, (v and v.reset) or 180)
    ataxia.bars.cape.gauge:echo("")
  end
end

-------------------------------------------------
-- Dispatch for alias
-------------------------------------------------
function ataxia.bars.dispatch(args)
  args = type(args) == "string" and args:match("^%s*(.-)%s*$") or args
  if not args or args == "" then
    ataxia.bars.status()
  elseif args == "reset" then
    ataxia.bars.resetPositions()
  elseif args == "on" or args == "off" or barDefs[args] then
    -- First use builds the bars; every later use finds them and builds nothing.
    local how, reason = ataxia.bars.ensure()
    if not how then
      ataxiaEcho("Vital bars: <indian_red>FAILED<reset> -- they could not be built (" .. tostring(reason) .. ")")
      return
    end
    local built = (how == "built")
    if args == "on" then
      ataxia.bars.toggle("on")
      ataxiaEcho("Vital Bars: <green>ON<reset> -- showing " .. enabledList() .. (built and " (built just now)" or ""))
    elseif args == "off" then
      ataxia.bars.toggle("off")
      ataxiaEcho("Vital Bars: <grey>OFF<reset> -- hidden" .. (built and " (built just now)" or "")
        .. "; levibars on shows them")
    else
      ataxia.bars.toggleBar(args, built)
    end
  else
    ataxiaEcho("Unknown: " .. args .. ". Use: on, off, reset, health, mana, willpower, endurance, cape")
  end
end

-------------------------------------------------
-- After the settings load: build the bars when the saved `levibars on` is true
-------------------------------------------------
-- The handler id lives on ataxiaTemp (a session value, never saved) and is killed before it is registered
-- again, so a reimport leaves one handler.
function ataxia.bars.onSettingsLoaded()
  ataxia.bars.loadConfig()
  if ataxia.bars.config.masterEnabled ~= true then return "off" end
  local how, reason = ataxia.bars.ensure()
  if not how then return nil, reason end
  ataxia.bars.update()
  return how
end

ataxiaTemp = ataxiaTemp or {}
if ataxiaTemp.barsLoadHandler and killAnonymousEventHandler then
  killAnonymousEventHandler(ataxiaTemp.barsLoadHandler)
end
ataxiaTemp.barsLoadHandler = registerAnonymousEventHandler("ataxia system loaded", function()
  if ataxia and ataxia.bars and ataxia.bars.onSettingsLoaded then ataxia.bars.onSettingsLoaded() end
end)
