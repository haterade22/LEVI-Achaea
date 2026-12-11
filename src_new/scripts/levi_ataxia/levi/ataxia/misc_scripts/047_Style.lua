--[[mudlet
type: script
name: Style
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Misc Scripts
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- The style module: the code home of the tables of the UI style manual (.claude/projects/gui/style-guide.md).
-- The manual says what the look IS; this file holds its values, and tools/check_style_guide.py checks that
-- the two agree (the role lines, the state words, the tags of leviEcho, the families of leviHighlight).
-- Every table is a constant that is assigned again at each load. Builders return strings and never print.
-- A GUI object never goes under `ataxia`: this table is `ataxiagui.style`, which is not saved.
-- Every colour name here must exist in 007_Custom_Colour_Table.lua (it REPLACES Mudlet's palette, so a
-- missing name throws at render time) and none is of the orange family.

ataxiagui = ataxiagui or {}
ataxiagui.style = ataxiagui.style or {}
local S = ataxiagui.style

-- Section 2: one line per role. fill/border/text are Qt strings; hover/on are the button fills;
-- echo is the cecho tag; word is the mark the player reads.
S.ROLE = {
  safe = {fill = "rgba(0,90,110,255)", border = "#00e5ff", text = "#ffffff", bold = true, echo = "dark_turquoise", word = "SAFE"},
  new = {fill = "rgba(80,30,110,255)", border = "#c080ff", text = "#ffffff", echo = "medium_purple", word = "NEW"},
  here = {fill = "rgba(0,150,0,255)", border = "#33ff33", text = "#ffffff", echo = "green"},
  open = {fill = "rgba(95,80,20,255)", border = "#d4b000", text = "#ffffff", echo = "gold", word = "?"},
  danger = {fill = "rgba(110,20,20,255)", border = "#ff6060", text = "#ffffff", bold = true, hover = "rgba(150,30,30,255)", on = "rgba(220,40,40,255)", onText = "#ffffff", echo = "indian_red", word = "ESCAPE"},
  caution = {fill = "rgba(100,70,10,255)", border = "#ffb000", text = "#ffffff", bold = true, hover = "rgba(140,100,15,255)", on = "rgba(220,150,0,255)", onText = "#000000", echo = "goldenrod", word = "HIT AND RUN"},
  hazard = {fill = "rgba(120,25,5,255)", border = "#ff5a00", text = "#ffd0a0", echo = "indian_red", word = "~"},
  plain = {fill = "rgba(70,70,70,255)", border = "#303030", text = "#bbbbbb", echo = "grey"},
  slot = {fill = "rgba(45,45,45,120)", border = "#2b2b2b"},
  none = {fill = "rgba(0,0,0,0)"},
}

-- Section 2: the window chrome (the strings of 006_Ripple_Map_Window.lua).
S.CHROME = {
  adjLabelstyle = "background-color:rgba(0,0,0,235); border: 1px solid #404040;",
  lockStyle = "border: 1px solid #404040;",
  titleStyle = "color: gray; font-size: 8pt;",
  buttonstyle = [[QLabel{ border-radius: 4px; background-color: rgba(140,140,140,100%);}
                      QLabel::hover{ background-color: rgba(160,160,160,100%);}]],
  onBorder = "2px solid #ffffff",
  darkText = "#000000",
}

-- Section 2: the four tab states.
S.TAB = {
  idle = {fill = "rgba(30,30,30,255)", border = "1px solid #303030", text = "#bbbbbb"},
  hover = {fill = "rgba(50,50,50,255)"},
  open = {fill = "rgba(70,70,70,255)", border = "1px solid #303030", bottom = "2px solid #33ff33", text = "#ffffff"},
  unread = {fill = "rgba(30,30,30,255)", border = "1px solid #c080ff", text = "#bbbbbb"},
}

-- Section 5: text roles (cecho names).
S.TEXT = {command = "cyan", value = "white", plain = "grey", body = "NavajoWhite", tag = "grey",
  prefixBracket = "cadet_blue", prefixName = "orchid", banner = "red", safe = "dark_turquoise",
  new = "medium_purple", here = "green", open = "gold", danger = "indian_red", caution = "goldenrod"}

-- Section 5: the state words.
S.STATE = {
  ON = "green", YES = "green", DONE = "green", READY = "green", SET = "green",
  OFF = "grey", NO = "grey", NONE = "grey",
  MISSING = "indian_red", FAILED = "indian_red", ERROR = "indian_red", FULL = "indian_red", REFUSED = "indian_red", DOWN = "indian_red",
  WAIT = "goldenrod", HOLD = "goldenrod", QUEUED = "goldenrod", PAUSED = "goldenrod",
  NEW = "medium_purple",
}

-- Section 4: the HUD bar and section.
S.HUD = {high = "green", mid = "goldenrod", low = "indian_red", target = "white", label = "grey", value = "white",
  empty = {48, 48, 48}}

-- Section 12, "Vitals": our own four vitals, Rage and XP in the Limb Counter. rgb triples (decho). Each is
-- always beside its word; the danger of a low value is the percent in DANGER text with the word LOW.
S.VITAL = { HP = {200, 50, 50}, MP = {50, 110, 230}, WP = {150, 80, 220}, EP = {215, 170, 40} }
S.RAGE = {235, 125, 55}
S.XP = {95, 200, 235}

-- Section 4, "Framed table": the head line, the body rows and the strip at the left edge (rgb triples).
S.PANEL = { head = {38, 38, 52}, body = {16, 16, 22}, edge = {70, 70, 95} }
-- Section 4, "Section heads" (the maintainer, 2026-12-11: "color code the headers of the table so I can see
-- them better"): each framed table of the Limb Counter has its own hue, a dark head fill under the white title
-- and a bright edge strip of the same hue. A hue names the TABLE, nothing else. A title not listed here keeps
-- S.PANEL.head and S.PANEL.edge.
S.PANEL.sections = {
  ["DPS"]        = { head = {25, 55, 105}, edge = {70, 130, 220} },  -- blue: what we deal
  ["TAKEN"]      = { head = {95, 28, 28},  edge = {200, 70, 70} },   -- red: what we take
  ["SESSION"]    = { head = {25, 75, 45},  edge = {70, 170, 100} },  -- green: the tally
  ["MOB DAMAGE"] = { head = {90, 65, 15},  edge = {200, 150, 40} },  -- amber: what the target hits for
  ["WADE"]       = { head = {65, 30, 100}, edge = {150, 90, 220} },  -- violet: the tower run
  ["EFFECTS"]    = { head = {20, 75, 85},  edge = {60, 170, 190} },  -- teal: the ripple's rules
}

-- Section 6: the eight highlight families.
S.HL = {
  landed = {colour = "chartreuse", bold = true},
  ours = {colour = "DodgerBlue"},
  good = {colour = "medium_sea_green"},
  loud = {colour = "goldenrod", bold = true},
  danger = {colour = "red"},
  alert = {colour = "magenta", bold = true},
  info = {colour = "NavajoWhite"},
  quiet = {colour = "slate_grey"},
}

-- Section 11: the Bash Log tag families.
S.BASHTAG = {
  ATK = "chartreuse", PEW = "chartreuse",
  DEN = "indian_red",
  TGT = "white",
  CURE = "medium_sea_green", SIP = "medium_sea_green", MOSS = "medium_sea_green", HERB = "medium_sea_green",
  BRG = "DodgerBlue", CAPE = "DodgerBlue",
  ["$$$$"] = "white", HAR = "white", MIN = "white", ANT = "white", FISH = "white",
  BAL = "grey", HELL = "grey",
}

-- Section 12: the one damage-type table. The keys are lower case: the boon window's eight types, then
-- the Limb Counter's extra types (cutting and blunt are Physical; the word says which).
S.DAMAGE = {
  physical = "light_grey", magical = "medium_orchid", fire = "firebrick", cold = "light_blue",
  poison = "lime_green", asphyxiation = "dim_grey", electric = "yellow", psychic = "medium_purple",
  cutting = "light_pink", blunt = "burlywood", unblockable = "white", shifting = "aquamarine",
  excorable = "khaki", raw = "rosy_brown",
}

-- ---------------------------------------------------------------------------
-- Echo
-- ---------------------------------------------------------------------------

-- "(LEVI): " and, with a tag, "[tag] "; a debug line has "[tag:debug] ", or "[debug] " with no tag.
function S.prefix(tag, debug)
  local T = S.TEXT
  local out = "<" .. T.prefixBracket .. ">(<" .. T.prefixName .. ">LEVI<" .. T.prefixBracket .. ">):<reset> "
  local label = tag
  if debug then label = tag and (tag .. ":debug") or "debug" end
  if label then
    out = out .. "<" .. T.tag .. ">[" .. label .. "]<reset> "
  end
  return out
end

function leviEcho(tag, text)
  cecho("\n" .. S.prefix(tag) .. "<" .. S.TEXT.body .. ">" .. tostring(text))
end

function leviDebug(tag, text)
  cecho("\n" .. S.prefix(tag, true) .. "<" .. S.TEXT.plain .. ">" .. tostring(text))
end

-- ---------------------------------------------------------------------------
-- Text builders (status screens)
-- ---------------------------------------------------------------------------

function S.stateWord(word)
  local w = tostring(word)
  local tag = S.STATE[w:upper()]
  if tag then return "<" .. tag .. ">" .. w:upper() .. "<reset>" end
  return "<" .. S.TEXT.value .. ">" .. w .. "<reset>"
end

function S.bool(v)
  return S.stateWord(v and "ON" or "OFF")
end

function S.cmd(text)
  return "<" .. S.TEXT.command .. ">" .. text .. "<reset>"
end

function S.value(v)
  return "<" .. S.TEXT.value .. ">" .. tostring(v) .. "<reset>"
end

function S.rule(width)
  return "<" .. S.TEXT.plain .. ">" .. string.rep("-", width or 56) .. "<reset>"
end

function S.section(title)
  return "<" .. S.TEXT.plain .. ">" .. tostring(title):upper() .. "<reset>"
end

function S.row(label, value, hint, cmd, width)
  local pad = math.max(1, (width or 17) - #label)
  local shown
  if type(value) == "boolean" then
    shown = S.bool(value)
  elseif type(value) == "string" and S.STATE[value:upper()] then
    shown = S.stateWord(value)
  else
    shown = S.value(value)
  end
  local part = ""
  if hint or cmd then
    part = " <" .. S.TEXT.plain .. ">(" .. (hint or "") .. ((hint and cmd) and " " or "")
      .. (cmd and ("<" .. S.TEXT.command .. ">" .. cmd .. "<" .. S.TEXT.plain .. ">") or "") .. ")<reset>"
  end
  return "  <" .. S.TEXT.plain .. ">" .. label .. string.rep(" ", pad) .. shown .. part
end

function leviStatusHeader(tag, what, width)
  cecho("\n" .. S.prefix(tag) .. "<" .. S.TEXT.plain .. ">STATUS<reset><" .. S.TEXT.body .. ">" .. (what ~= nil and (" -- " .. tostring(what)) or ""))
  cecho("\n" .. S.rule(width))
end

-- ---------------------------------------------------------------------------
-- HUD (decho strings)
-- ---------------------------------------------------------------------------

local function rgbOf(name)
  local c = color_table and color_table[name]
  if not c then return 255, 255, 255 end
  return c[1], c[2], c[3]
end

function S.hudBar(label, pct, opts)
  opts = opts or {}
  local H = S.HUD
  pct = tonumber(pct) or 0
  if pct < 0 then pct = 0 elseif pct > 100 then pct = 100 end
  local filled = 0
  if pct > 0 then filled = math.max(1, math.floor(pct / 10 + 0.5)) end
  local fill
  if opts.target then fill = H.target
  elseif pct >= 66 then fill = H.high
  elseif pct >= 33 then fill = H.mid
  else fill = H.low end
  local fr, fg, fb = rgbOf(fill)
  local er, eg, eb = H.empty[1], H.empty[2], H.empty[3]
  local lr, lg, lb = rgbOf(H.label)
  local vr, vg, vb = rgbOf(H.value)
  local out = string.format("<%d,%d,%d>%-4s<r> ", lr, lg, lb, label)
  for i = 1, 10 do
    if i <= filled then
      out = out .. string.format("<0,0,0:%d,%d,%d> ", fr, fg, fb)
    else
      out = out .. string.format("<0,0,0:%d,%d,%d> ", er, eg, eb)
    end
  end
  out = out .. string.format("<r> <%d,%d,%d>%d%%", vr, vg, vb, math.floor(pct + 0.5))
  if pct < 33 and not opts.target then
    local dr, dg, db = rgbOf(H.low)
    out = out .. string.format(" <%d,%d,%d>LOW", dr, dg, db)
  end
  return out .. "<r>"
end

-- Section 4, "Certainty": a belief of 90% or more is sure, a likely one carries a "?".
function S.belief(text, p, floor)
  if p < (floor or 0) then return "" end
  if p >= 0.9 then return "<" .. S.TEXT.here .. ">" .. text .. "<reset>" end
  return "<" .. S.TEXT.open .. ">" .. text .. "?<reset>"
end

-- ---------------------------------------------------------------------------
-- Qt stylesheets (the form of 006_Ripple_Map_Window.lua STYLE and BUTTON)
-- ---------------------------------------------------------------------------

function S.cellStyle(role)
  local r = S.ROLE[role]
  if not r then return "" end
  if role == "none" then return "background-color: " .. r.fill .. "; border: 0px;" end
  local width = (role == "plain" or role == "slot") and 1 or 2
  local out = "background-color: " .. r.fill .. "; border: " .. width .. "px solid " .. r.border .. ";"
  if r.text then
    out = out .. " qproperty-alignment: AlignCenter; color: " .. r.text .. "; font-size: 7pt;"
    if r.bold then out = out .. " font-weight: bold;" end
  end
  return out
end

function S.buttonStyle(role, on)
  local r = S.ROLE[role]
  if not r then return "" end
  local shape = " border-radius: 3px; color: "
  local font = "; font-size: 8pt; font-weight: bold; qproperty-alignment: AlignCenter; }"
  if on then
    return "QLabel{ background-color: " .. (r.on or r.fill) .. "; border: " .. S.CHROME.onBorder .. ";"
      .. shape .. (r.onText or "#ffffff") .. font
  end
  return "QLabel{ background-color: " .. r.fill .. "; border: 1px solid " .. r.border .. ";"
    .. shape .. (r.text or "#ffffff") .. font
    .. (r.hover and (" QLabel::hover{ background-color: " .. r.hover .. "; }") or "")
end

-- A Geyser.Label tab: "idle", "open" or "unread". The container sets the 20 px height.
function S.tabStyle(state)
  local T = S.TAB
  local t = T[state]
  if not t or state == "hover" then t = T.idle; state = "idle" end
  local out = "QLabel{ background-color: " .. t.fill .. "; border: " .. t.border
    .. "; border-top-left-radius: 3px; border-top-right-radius: 3px; border-bottom-left-radius: 0px; border-bottom-right-radius: 0px;"
  if t.bottom then out = out .. " border-bottom: " .. t.bottom .. ";" end
  out = out .. " color: " .. t.text .. "; font-size: 8pt;"
  if state == "open" then out = out .. " font-weight: bold;" end
  out = out .. " qproperty-alignment: AlignCenter; }"
  if state == "idle" then
    out = out .. " QLabel::hover{ background-color: " .. T.hover.fill .. "; }"
  end
  return out
end

-- ---------------------------------------------------------------------------
-- Highlights (acts on the current trigger line)
-- ---------------------------------------------------------------------------

function leviHighlight(family, text)
  local f = S.HL[family]
  if not f then return false, "unknown highlight family " .. tostring(family) end
  if text then
    local pos = selectString(text, 1)
    if not pos or pos < 0 then return false, "text not in the line: " .. tostring(text) end
  else
    selectCurrentLine()
  end
  fg(f.colour)
  if f.bold then setBold(true) end
  deselect()
  resetFormat()
  return true
end
