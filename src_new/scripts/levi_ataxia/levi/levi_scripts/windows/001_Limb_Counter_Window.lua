--[[mudlet
type: script
name: Limb Counter Window
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- Windows
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- Limb Counter Window — uses Adjustable.Container for drag/resize/position-save
-- The look is the UI style manual (.claude/projects/gui/style-guide.md, sections 2, 4, 11, 12). The window is
-- built at load and takes its chrome strings from ataxiagui.style.CHROME: the style module (misc_scripts/047)
-- loads before this script (`tools/check_load.py --order`). With no module the window gets Adjustable's own
-- defaults. Everything that is DRAWN reads the module at draw time (see tarc.write).
tarc = tarc or {}
local CHROME = (ataxiagui and ataxiagui.style and ataxiagui.style.CHROME) or {}

tarc.window = Adjustable.Container:new({
  name = "tarc.window",
  x = "0%", y = "-50%",
  width = "14%", height = "30.4%",
  adjLabelstyle = CHROME.adjLabelstyle,
  buttonstyle = CHROME.buttonstyle,
  titleText = "Limb Counter",
  titleStyle = CHROME.titleStyle,
  lockStyle = CHROME.lockStyle,
}, main)
tarc.window:changeMenuStyle("dark")

tarc.container = Geyser.Container:new({
  name = "tarc.back",
  x = 0, y = 0,
  width = "100%",
  height = "100%",
}, tarc.window)

tarc.console = Geyser.MiniConsole:new({
  name = 'tarc',
  color = 'black',
  x = '4', y = '4',
  width = '100%-8', height = '100%-8',
  fontSize = 12,
  font = "Consolas",
  autoWrap = true,
}, tarc.container)

tarc.window:show()

-- Forward tarc:cecho() and tarc:clear() to the console.
--
-- The line COUNT is tracked here so the panel can be pushed to the top of the window
-- (v4.7.214). A Mudlet MiniConsole scrolls: a buffer shorter than the window renders
-- BOTTOM-anchored, so short content floats downward and leaves a dead band above it --
-- which is what the panel had been doing all along. Counting newlines as they are written
-- is the cheap way to know how much to pad, and it costs one gsub per cecho on a render
-- that already does dozens.
function tarc:cecho(text)
  tarc._lines = (tarc._lines or 0) + select(2, tostring(text):gsub("\n", ""))
  tarc.console:cecho(text)
end
-- The same for decho: the HUD bars and the bold target line are decho strings.
function tarc:decho(text)
  tarc._lines = (tarc._lines or 0) + select(2, tostring(text):gsub("\n", ""))
  tarc.console:decho(text)
end
function tarc:clear()
  tarc._lines = 0
  tarc.console:clear()
end

-- Pad below the content so the panel sits at the TOP of the window rather than floating at
-- the bottom (user, 2026-08-04: "can we move this a bit up as we have the space").
--
-- Derived from the console's actual row count, so it is correct at any window size and after
-- a resize -- a fixed number of blank lines would be wrong the moment the panel is dragged
-- taller. pcall-guarded and a no-op on failure: getRowCount is the kind of API that returns
-- nil for a console that is not laid out yet, and a HUD that errors is worse than one that
-- sits low.
function tarc:padToTop()
  local ok, rows = pcall(getRowCount, "tarc")
  if not ok or type(rows) ~= "number" or rows <= 0 then return end
  local pad = rows - (tarc._lines or 0) - 1
  if pad > 0 then tarc.console:cecho(string.rep("\n", pad)) end
end

-- ── HUD helpers (manual section 4: HUD bar, HUD section, Certainty) ─────────
-- `S` is the style module (ataxiagui.style). It is read at the start of EACH DRAW (tarc.write) and never at
-- load: this script sits under levi_scripts and can load before misc_scripts/047_Style.lua.
local S
local BAR_W = 10
local _noStyleSaid = false

-- The module, when it is there with the parts this window uses; nil otherwise.
local function _style()
  local s = ataxiagui and ataxiagui.style
  if type(s) == "table" and s.hudBar and s.belief and s.TEXT and s.HUD and s.STATE and s.DAMAGE
     and s.VITAL and s.RAGE and s.XP and s.PANEL then
    return s
  end
  return nil
end

local function _clampPct(p)
  p = tonumber(p) or 0
  if p < 0 then return 0 elseif p > 100 then return 100 else return p end
end
-- % from cur/max, nil-safe (nil when it can't be computed -> caller skips the row)
local function _pct(cur, max)
  cur, max = tonumber(cur), tonumber(max)
  if not (cur and max and max > 0) then return nil end
  return math.floor(cur / max * 100)
end
local function _rgb(name)
  local c = color_table and color_table[name]
  if not c then return 255, 255, 255 end
  return c[1], c[2], c[3]
end
-- cecho pieces: a grey label, a white value, a grey unit (section 4, "HUD section")
local function _lbl(text) return "<" .. S.HUD.label .. ">" .. text .. "<reset>" end
local function _val(text) return "<" .. S.HUD.value .. ">" .. tostring(text) .. "<reset>" end
-- a heading line "-- DPS ------------" in grey: 19 columns, at least three dashes
local function _heading(name)
  local dashes = math.max(3, 19 - #name - 4)
  return "<" .. S.HUD.label .. ">-- " .. name .. " " .. string.rep("-", dashes) .. "<reset>"
end
-- one labelled vital bar (decho): "   HP   [ten cells] 63%" (nil pct -> nil so the caller can skip)
local function _vitalRow(label, pct, opts)
  if pct == nil then return nil end
  return "   " .. S.hudBar(label, _clampPct(pct), opts)
end
-- the Mob row when the server gives no live reading: an empty bar and "??", never a hidden row
local function _unknownBar(label)
  local lr, lg, lb = _rgb(S.HUD.label)
  local er, eg, eb = S.HUD.empty[1], S.HUD.empty[2], S.HUD.empty[3]
  local out = string.format("   <%d,%d,%d>%-4s<r> ", lr, lg, lb, label)
  for _ = 1, BAR_W do out = out .. string.format("<0,0,0:%d,%d,%d> ", er, eg, eb) end
  return out .. string.format("<r> <%d,%d,%d>??<r>", lr, lg, lb)
end
-- integer with thousand separators: 9737013 -> "9,737,013"
local function _fmtNum(n)
  local s = string.format("%d", math.floor(tonumber(n) or 0))
  local sign = ""
  if s:sub(1, 1) == "-" then sign = "-"; s = s:sub(2) end
  s = s:reverse()
  s = s:gsub("(%d%d%d)", "%1,")
  s = s:reverse()
  s = s:gsub("^,", "")
  return sign .. s
end
-- Compact magnitude for narrow columns: 691 -> "691", 866964 -> "867k", 2193713 -> "2.2M".
-- The comma'd _fmtNum is right for a single headline figure but far too wide for a ten-row
-- table in a panel this narrow -- "866,964" alone is most of the available width.
--
-- Rounds rather than truncates: 866,964 is 867k, and flooring would under-report every row by
-- up to a thousand for no reason.
local function _fmtShort(n)
  n = math.floor(tonumber(n) or 0)
  if n >= 10000000 then return string.format("%dM", math.floor(n / 1000000 + 0.5)) end
  if n >= 1000000 then return string.format("%.1fM", n / 1000000) end
  if n >= 1000 then return string.format("%dk", math.floor(n / 1000 + 0.5)) end
  return tostring(n)
end

-- Damage type -> the key of ataxiagui.style.DAMAGE (manual section 12: ONE table of damage-type colours;
-- the colours themselves live in the module). Ordered, and matched as a SUBSTRING, because the game names a
-- category and a subtype together: "physical cutting" has to hit `cutting` before `physical`, and
-- "magical" has to hit `magic`. First match wins, so the specific entries come first. `physical` is last:
-- a bare category word, after every subtype.
local TAKEN_KEY = {
  { "cutting",     "cutting"      },
  { "blunt",       "blunt"        },
  { "fire",        "fire"         },
  { "burn",        "fire"         },
  { "cold",        "cold"         },
  { "ice",         "cold"         },
  { "frost",       "cold"         },
  { "electric",    "electric"     },
  { "lightning",   "electric"     },
  { "psychic",     "psychic"      },
  { "magic",       "magical"      }, -- also matches "magical"
  { "poison",      "poison"       },
  { "venom",       "poison"       },
  { "asphyx",      "asphyxiation" },
  { "unblockable", "unblockable"  },
  { "shifting",    "shifting"     },
  { "excorable",   "excorable"    },
  { "raw",         "raw"          },
  { "physical",    "physical"     },
}

-- Unknown types keep `indian_red`: it still reads as damage, and being the one row without a distinctive
-- colour is itself the signal that we have not seen this type before. Every colour comes from S.DAMAGE,
-- and its names exist in misc_scripts/007_Custom_Colour_Table, which WHOLESALE REPLACES Mudlet's table -- a
-- name that is absent makes the render throw, and in a per-prompt render that means the whole HUD dies.
local function _takenColour(dtype)
  dtype = tostring(dtype or ""):lower()
  for _, row in ipairs(TAKEN_KEY) do
    if dtype:find(row[1], 1, true) then return S.DAMAGE[row[2]] or "indian_red" end
  end
  return "indian_red"
end

-- seconds -> compact duration: "45s", "8m03s", "1h02m"
local function _fmtTime(sec)
  sec = math.floor(tonumber(sec) or 0)
  if sec < 60 then return sec .. "s" end
  local m = math.floor(sec / 60)
  if m < 60 then return string.format("%dm%02ds", m, sec % 60) end
  return string.format("%dh%02dm", math.floor(m / 60), m % 60)
end

-- ── Choice C of the stats panel (docs/design/stats-panel-plan.md): four coloured vitals, framed tables, the
-- Doing line. Every colour is a table of the style module (S.VITAL, S.RAGE, S.XP, S.PANEL; manual sections 4, 12).
local DANGER_RGB = {255, 96, 96} -- the DANGER border #ff6060 (manual section 2): the percent of a low vital

-- Panel width in columns for the padded rows: getColumnCount("tarc"), or the window's wrap width when that is narrower
-- (the maintainer's window, 2026-12-07: 33 columns, wrap 32, so a 33-column row wrapped at its last word), clamped to
-- 24..40, 32 when unknown.
local function _panelWidth()
  local n
  if type(getColumnCount) == "function" then
    local ok, c = pcall(getColumnCount, "tarc")
    if ok and type(c) == "number" then n = c end
  end
  if type(getWindowWrap) == "function" then
    local ok, w = pcall(getWindowWrap, "tarc")
    if ok and type(w) == "number" and w > 0 and (not n or w < n) then n = w end
  end
  return math.max(24, math.min(40, n or 32))
end

-- one decho cell: text in fg on bg (rgb triples). An empty text gives no tag.
local function _cell(text, fg, bg)
  if text == "" then return "" end
  return string.format("<%d,%d,%d:%d,%d,%d>%s", fg[1], fg[2], fg[3], bg[1], bg[2], bg[3], text)
end
local function _rgbTriple(name)
  local r, g, b = _rgb(name)
  return {r, g, b}
end

-- One of our four vitals (decho): " HP " in the vital colour + 40 per channel, BAR_W cells (the vital colour
-- filled, S.HUD.empty after), the percent in white; under 33 the percent and " LOW" are DANGER text.
-- No blank line follows (v4.7.623). nil pct -> nil, the caller skips the row.
local function _vitalBarC(word, pct)
  if pct == nil then return nil end
  local c = S.VITAL[word]
  if not c then return nil end
  pct = _clampPct(pct)
  local filled = 0
  if pct > 0 then filled = math.max(1, math.floor(pct / 10 + 0.5)) end
  local e = S.HUD.empty
  local out = string.format(" <%d,%d,%d>%-3s<r> ", math.min(255, c[1] + 40), math.min(255, c[2] + 40),
    math.min(255, c[3] + 40), word)
  for i = 1, BAR_W do
    local f = (i <= filled) and c or e
    out = out .. string.format("<0,0,0:%d,%d,%d> ", f[1], f[2], f[3])
  end
  if pct < 33 then
    out = out .. string.format("<r> <%d,%d,%d>%3d%% LOW<r>", DANGER_RGB[1], DANGER_RGB[2], DANGER_RGB[3], pct)
  else
    out = out .. string.format("<r> <255,255,255>%3d%%<r>", pct)
  end
  return out .. "\n"
end

-- A framed head (decho): the edge strip, then " TITLE" and the right-hand figure on S.PANEL.head, PW wide.
local function _tableHead(title, right)
  local pw = _panelWidth()
  local white = {255, 255, 255}
  right = right and tostring(right) or ""
  if right ~= "" then right = right .. " " end
  local text = " " .. title
  if #text + #right > pw - 1 then right = right:sub(1, math.max(0, pw - 1 - #text)) end
  local fill = string.rep(" ", math.max(0, pw - 1 - #text - #right))
  -- The table's own hue (style manual section 4, "Section heads"); an unlisted title keeps the plain head.
  local sec = S.PANEL.sections and S.PANEL.sections[title]
  local edge, head = (sec and sec.edge) or S.PANEL.edge, (sec and sec.head) or S.PANEL.head
  return _cell(" ", white, edge) .. _cell(text .. fill .. right, white, head) .. "<r>"
end

-- A framed body row (decho): the edge strip, the cells ({text, rgb} each, on S.PANEL.body), then spaces up to PW.
-- A cell that would pass PW is cut, so that a row never wraps.
local function _tableRow(cells)
  local pw = _panelWidth()
  local white = {255, 255, 255}
  local left = pw - 1
  local out = _cell(" ", white, S.PANEL.edge)
  for _, c in ipairs(cells) do
    local t = tostring(c[1])
    if #t > left then t = t:sub(1, left) end
    out = out .. _cell(t, c[2], S.PANEL.body)
    left = left - #t
  end
  return out .. _cell(string.rep(" ", left), white, S.PANEL.body) .. "<r>"
end

-- a key/value row: label 7 left, value up to 12 right, two spaces, the unit grey. The value cell gives up its spare columns
-- to the unit, so a narrow panel cuts neither (review 2026-12-07: "crits 1,234" read "crits 1,2" at 32 columns).
local function _kvRow(label, value, unit)
  local v, u = tostring(value), "  " .. (unit or "")
  local w = math.max(#v, math.min(9, _panelWidth() - 1 - 8 - #u)) -- 9: "8,982,986" (the maintainer, 2026-12-07: "too spaced out")
  return _tableRow({
    { string.format(" %-7s", label), _rgbTriple(S.HUD.label) },
    { string.format("%" .. w .. "s", v), _rgbTriple(S.HUD.value) },
    { u, _rgbTriple(S.HUD.label) },
  })
end

local function _hex(role, fallback)
  local r = ataxiagui and ataxiagui.style and ataxiagui.style.ROLE and ataxiagui.style.ROLE[role]
  local h = r and r.border
  if type(h) == "string" and #h == 7 and h:sub(1, 1) == "#" then
    local a, b, c = tonumber(h:sub(2, 3), 16), tonumber(h:sub(4, 5), 16), tonumber(h:sub(6, 7), 16)
    if a and b and c then return {a, b, c} end
  end
  return fallback
end

-- What the basher or the explorer is doing now: (word, rgb, detail) or nil. First match wins. Every read is
-- nil-safe: the panel draws on every prompt. Sources: ataxiaTemp.mnemOut.stage (mnemosyne/009:4194,4206),
-- ataxiaTemp.magiKite.phase (mnemosyne/018:634), ataxia.mnemosyne.swarm._hitRun and .state (009:142,1178).
-- THE WADE SECTION (the maintainer, 2026-12-11: "give me the wade level, lives, rerolls (boons), time
-- remaining and ongoing effects" in the empty space under the Mob bar). Inside the tower only. Every
-- figure is the game's own WADE STATUS row, as the parsers keep it (mnemosyne/004, 017, trigger 123):
-- ripple M.run.ripple, lives M.run.lives, rerolls M.run.rerolls (also the boon screen footer), stilled
-- time M.run.stilled.raw, effects the affix names of THIS ripple (ataxiaTemp.mnemAffixes). A figure
-- the game has not sent yet shows "?", never a guess. The last life is said with LAST in DANGER text
-- (style manual section 4, "A value with its own limit").
function tarc.wadeRows()
  local M = ataxia and ataxia.mnemosyne
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return nil, "not in the tower" end
  if type(M) ~= "table" or type(M.run) ~= "table" then return nil, "no Mnemosyne run state" end
  local run = M.run
  local function num(v) v = tonumber(v); return v and tostring(math.floor(v)) or "?" end
  local raw = type(run.stilled) == "table" and run.stilled.raw or nil
  local stilled = (type(raw) == "string" and raw ~= "") and raw or nil
  local ripple = tonumber(run.ripple)
  local affs = type(ataxiaTemp) == "table" and type(ataxiaTemp.mnemAffixes) == "table" and ataxiaTemp.mnemAffixes or {}
  local effects = {}
  for name in pairs(affs) do
    if type(name) == "string" and name ~= "" then effects[#effects + 1] = name end
  end
  table.sort(effects)
  -- Each effect with the game's own sentence and what it means for us (tarc.effectUs).
  local rows = {}
  for _, name in ipairs(effects) do
    local text = affs[name]
    rows[#rows + 1] = { name = name, text = type(text) == "string" and text or nil, us = tarc.effectUs(name, text) }
  end
  return {
    -- Ripple 0 is the reset value before the first WADE STATUS, not a ripple: "?".
    ripple = (ripple and ripple > 0) and num(ripple) or "?", lives = num(run.lives), last = tonumber(run.lives) == 1,
    rerolls = num(run.rerolls), stilled = stilled and tostring(stilled) or "?", effects = effects, rows = rows,
  }
end

-- WHAT AN EFFECT MEANS FOR US (the maintainer, 2026-12-11: "give more context on the effects").
-- A damage cut ("All fire damage you deal is reduced by 33%."): the type's share of OUR damage in this
-- class (M.dealtShares, the wade log's measured mix) and the loss it makes. Any other effect: what our
-- code does about it (M.AFFIX_REGISTRY `does`, without its file notes). Cached per ripple, class and
-- sentence: the panel redraws each combat round.
function tarc.effectUs(name, text)
  local M = ataxia and ataxia.mnemosyne
  if type(M) ~= "table" then return nil end
  local class = tostring(gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class or "?")
  local run = type(M.run) == "table" and M.run or nil
  local ripple = run and run.ripple or nil
  if tarc._effUsRipple ~= ripple or tarc._effUsClass ~= class or tarc._effUsRun ~= run then
    tarc._effUs = {}
    tarc._effUsRipple, tarc._effUsClass, tarc._effUsRun = ripple, class, run
  end
  local key = table.concat({ tostring(name), tostring(text) }, "|")
  tarc._effUs = tarc._effUs or {}
  if tarc._effUs[key] ~= nil then return tarc._effUs[key] or nil end
  local us, cacheable = nil, true
  local dtype, pct -- two captures: an `and` in front of the match would keep only the first
  -- Trigger 053 accepts lowercase filler here: Steel Skin says "damage dealt", the others "damage you deal".
  if type(text) == "string" then dtype, pct = text:match("All (%a+) damage[a-z ]* is reduced by (%d+)%%") end
  if dtype then
    local share
    local kind = type(M.DEALT_TYPES) == "table" and M.DEALT_TYPES[dtype:lower()] or nil
    if kind and type(M.dealtShares) == "function" then
      local ok, sh = pcall(M.dealtShares, class, ripple)
      if ok and type(sh) == "table" then
        share = sh[kind] == nil and 0 or tonumber(sh[kind]) -- a known type absent from a measured mix is zero
      end
    end
    if not kind then
      us = dtype:lower() .. " dealt -" .. pct .. "%; type not in our damage mix"
      cacheable = false -- the shared mapping may not have loaded yet
    elseif share then
      local loss = share * tonumber(pct)
      us = string.format("%s is %d%% of our damage: %s", dtype:lower(), math.floor(share * 100 + 0.5),
        loss < 0.5 and "no loss" or string.format("about %d%% less damage", math.floor(loss + 0.5)))
    else
      us = dtype:lower() .. " dealt -" .. pct .. "%; our damage mix is not measured yet"
      cacheable = false -- retry when the advisor loads or a live ripple supplies a mix
    end
  else
    local row = type(M.AFFIX_REGISTRY) == "table" and M.AFFIX_REGISTRY[name] or nil
    local does = type(row) == "table" and type(row.does) == "string" and row.does or nil
    if does then
      does = does:gsub("%s*%b()", ""):gsub("^%s+", ""):gsub("%s+$", "")
      us = does ~= "" and does or nil
    end
    us = us or "no special handling in our code"
  end
  if cacheable then tarc._effUs[key] = us or false end
  return us
end

-- Words of `text` in lines of at most `width` columns; split long words without losing their tails.
local function _wrap(text, width)
  width = math.max(1, math.floor(tonumber(width) or 1))
  local lines, cur = {}, ""
  for word in tostring(text):gmatch("%S+") do
    if #word > width then
      if cur ~= "" then lines[#lines + 1] = cur; cur = "" end
      while #word > width do
        lines[#lines + 1] = word:sub(1, width)
        word = word:sub(width + 1)
      end
    end
    if cur == "" then cur = word
    elseif #cur + 1 + #word <= width then cur = cur .. " " .. word
    else lines[#lines + 1] = cur; cur = word end
  end
  if cur ~= "" then lines[#lines + 1] = cur end
  return lines
end

local function _wadeSection()
  local w = tarc.wadeRows()
  if not w then return end
  tarc:cecho("\n")
  tarc:decho(_tableHead("WADE", "ripple " .. w.ripple) .. "\n")
  tarc:decho(_kvRow("Ripple", w.ripple) .. "\n")
  if w.last then
    tarc:decho(_tableRow({
      { string.format(" %-7s", "Lives"), _rgbTriple(S.HUD.label) },
      { string.format("%9s", w.lives), _rgbTriple(S.HUD.value) },
      { "  LAST", DANGER_RGB },
    }) .. "\n")
  else
    tarc:decho(_kvRow("Lives", w.lives) .. "\n")
  end
  tarc:decho(_kvRow("Rerolls", w.rerolls) .. "\n")
  tarc:decho(_kvRow("Stilled", w.stilled, "left") .. "\n")
  tarc:cecho("\n")
  tarc:decho(_tableHead("EFFECTS", tostring(#w.effects)) .. "\n")
  if #w.effects == 0 then
    tarc:decho(_tableRow({ { " none seen yet", _rgbTriple(S.HUD.label) } }) .. "\n")
  end
  -- Each effect: its name (white); the game's sentence (grey), wrapped; "us:" and what it means for us (white).
  local width = math.max(10, _panelWidth() - 1 - 3)
  for _, r in ipairs(w.rows or {}) do
    tarc:decho(_tableRow({ { " " .. r.name, _rgbTriple(S.HUD.value) } }) .. "\n")
    if r.text then
      for _, ln in ipairs(_wrap(r.text, width)) do
        tarc:decho(_tableRow({ { "   " .. ln, _rgbTriple(S.HUD.label) } }) .. "\n")
      end
    end
    if r.us then
      for i, ln in ipairs(_wrap(r.us, width - 4)) do
        tarc:decho(_tableRow({
          { i == 1 and "   us: " or "       ", _rgbTriple(S.HUD.label) },
          { ln, _rgbTriple(S.HUD.value) },
        }) .. "\n")
      end
    end
  end
end

function tarc.doing()
  local danger = _hex("danger", {255, 96, 96})
  local caution = _hex("caution", {255, 176, 0})
  local here = _hex("here", {51, 255, 51})
  local T = ataxiaTemp
  local o = type(T) == "table" and T.mnemOut or nil
  if type(o) == "table" and o.stage then return "ESCAPE", danger, tostring(o.stage) end
  local k = type(T) == "table" and T.magiKite or nil
  if type(k) == "table" and k.phase then return "KITE", caution, tostring(k.phase) end
  local mn = type(ataxia) == "table" and type(ataxia.mnemosyne) == "table" and ataxia.mnemosyne or nil
  local sw = mn and mn.swarm or nil
  -- The swarm's states only while the basher or the explorer is on (the plan, section 2; review 2026-12-07: a stopped basher
  -- left PULL or RECOVER on the panel, as S.reset does not run on "basher disabled" from idle).
  local busy = (type(ataxiaBasher) == "table" and ataxiaBasher.enabled) or (mn and type(mn.explore) == "table" and mn.explore.on)
  if busy and type(sw) == "table" then
    if sw._hitRun then return "HIT AND RUN", caution, sw.state ~= nil and tostring(sw.state) or nil end
    if sw.state == "pulling" or sw.state == "funnel" then return "PULL", caution, nil end
    if sw.state == "recovering" then return "RECOVER", caution, nil end
  end
  if type(ataxiaBasher) == "table" and ataxiaBasher.enabled and type(target) == "number" then
    return "FIGHT", here, nil
  end
  return nil
end

function tarc.write()
  tarc:clear()
  -- The style module is read HERE, at draw time. Without it nothing is drawn, and that is said once.
  S = _style()
  if not S then
    if not _noStyleSaid then
      _noStyleSaid = true
      cecho("\n(LEVI): Limb Counter -- not drawn: the style module (ataxiagui.style) is not loaded.\n")
    end
    return
  end
  _noStyleSaid = false

  --if target and target ~= "" and target ~= "None" and target ~= "none" and lb[target] then
  if target and target ~= "" and target ~= "None" and target ~= "none" then
   local _dz = ataxia.denizensHere
   local _tname = (type(target) == "number" and type(_dz) == "table" and _dz[target]) or nil
   if _tname then
     tarc:cecho("   " .. _val(_tname) .. " " .. _lbl("#" .. target) .. "\n")
   else
     tarc:cecho("   " .. _lbl("Target:") .. " " .. _val(target) .. "\n")
   end
   local okD, dWord, dRgb, dDetail = pcall(tarc.doing)
   if okD and dWord then
     local gr = _rgbTriple(S.HUD.label)
     -- built apart from the call: check_colours reads a decho `<r>` as a cecho name
     -- One row of the panel (v4.7.623): " Doing: WORD, detail", the detail cut to the width.
     local room = _panelWidth() - 8 - #tostring(dWord) - 2
     local detail = dDetail and room > 0 and tostring(dDetail):sub(1, room) or nil
     local doingLine = string.format(" <%d,%d,%d>Doing: <r><%d,%d,%d>%s<r>", gr[1], gr[2], gr[3], dRgb[1], dRgb[2], dRgb[3], dWord)
       .. (detail and string.format("<%d,%d,%d>, %s<r>", gr[1], gr[2], gr[3], detail) or "") .. "\n"
     tarc:decho(doingLine)
   end

    -- V3 Affliction Display (probability-based) -- PvP targets only; a denizen (numeric id) gets
    -- the clean bashing panel below instead of the lock/aff readout.
    -- Certainty (manual section 4): sure (90%+) green, likely gold with a "?", under the line not shown.
    if type(target) ~= "number" and affConfigV3 and affConfigV3.enabled then
      local lockAffs = {"anorexia", "slickness", "asthma", "paralysis"}
      local shortNames = {
        anorexia = "ANO", slickness = "SLI", asthma = "AST", paralysis = "PAR",
        clumsiness = "CLU", nausea = "NAU", weariness = "WEA", stupidity = "STU",
        sensitivity = "SEN", healthleech = "HLE", haemophilia = "HAE",
        addiction = "ADD", impatience = "IMP", rebounding = "REB", shield = "SHD",
        prone = "PRONE", confusion = "CON", dementia = "DEM", paranoia = "PNO",
        hallucinations = "HAL", dizziness = "DIZ", epilepsy = "EPI", recklessness = "REC",
        shyness = "SHY", lethargy = "LET", darkshade = "DAR",
      }

      -- Show lock probability (under 30% it is not shown)
      local lockProb = getStateProbabilityV3(lockAffs)
      local affStr = "   "
      local lockBelief = S.belief("LOCK " .. math.floor(lockProb * 100) .. "%", lockProb, 0.3)
      if lockBelief ~= "" then affStr = affStr .. lockBelief .. " " end

      -- Show individual affs with probabilities
      local allProbs = getAllAffProbabilitiesV3()
      local sorted = {}
      local ignoreAffs = {curseward = true, blindness = true, deafness = true}
      for aff, prob in pairs(allProbs) do
        if prob >= 0.5 and not ignoreAffs[aff] then  -- Only show when likely present (50%+)
          table.insert(sorted, {aff = aff, prob = prob})
        end
      end
      table.sort(sorted, function(a, b) return a.prob > b.prob end)

      for _, entry in ipairs(sorted) do
        local aff, prob = entry.aff, entry.prob
        local shortName = shortNames[aff] or string.sub(aff, 1, 3):upper()

        -- Format: "AST:67" or "AST" for 100%; S.belief colours it (green sure, gold + "?" likely)
        local display = shortName
        if prob < 1.0 then
          display = shortName .. ":" .. math.floor(prob * 100)
        end
        affStr = affStr .. S.belief(display, prob, 0.5) .. " "
      end

      tarc:cecho(affStr .. "\n")
      tarc:cecho("   " .. _lbl("[V3: " .. #afflictionStatesV3 .. " branches]") .. "\n")

    -- V2 Affliction Display (binary system - fallback)
    elseif type(target) ~= "number" and tAffsV2 then
      local lockAffs = {"anorexia", "slickness", "asthma", "paralysis", "stupidity"}
      local shortNames = {
        anorexia = "ANO", slickness = "SLI", asthma = "AST", paralysis = "PAR", stupidity = "STU",
        nausea = "nau", clumsiness = "clu", weariness = "WEA", impatience = "IMP", confusion = "con",
        dementia = "dem", paranoia = "pnoia", hallucinations = "hal", dizziness = "diz", epilepsy = "epi",
        recklessness = "rec", shyness = "shy", prone = "PRONE", sensitivity = "sen", healthleech = "hleech",
        haemophilia = "hae", lethargy = "let", darkshade = "dar", addiction = "add", rebounding = "REB", shield = "SHD",
      }

      local lockCount = 0
      for _, aff in ipairs(lockAffs) do
        if tAffsV2[aff] then
          lockCount = lockCount + 1
        end
      end

      local affStr = "   "
      if lockCount >= 5 then
        affStr = affStr .. S.belief("LOCK", 1) .. " "
      elseif lockCount >= 1 then
        affStr = affStr .. _val("[" .. lockCount .. "/5]") .. " "
      end

      local ignoreAffs = {curseward = true, blindness = true, deafness = true}
      for aff, present in pairs(tAffsV2) do
        if present and not ignoreAffs[aff] then
          -- The binary system knows the aff is there: sure, so green. A stack shows as xN.
          local stackCount = getStackCountV2 and getStackCountV2(aff) or 0
          local shortName = shortNames[aff] or string.sub(aff, 1, 3)
          local display = shortName
          if stackCount >= 2 then
            display = shortName .. "x" .. stackCount
          end
          affStr = affStr .. S.belief(display, 1) .. " "
        end
      end

      tarc:cecho(affStr .. "\n")
    end
    tarc:cecho("\n")

    if ataxiaBasher.enabled then
      local v = ataxia.vitals or {}
      -- Our vitals as bars, read STRAIGHT from GMCP (Char.Vitals) so they're always the live
      -- values, never the derived ataxia.vitals copy. Nil-safe: skip any bar we can't compute.
      local gv = (gmcp.Char and gmcp.Char.Vitals) or {}
      -- (the ramp stays for the Mob bar; our own four vitals are the closed table "Vitals", manual section 12)
      for _, w in ipairs({"HP", "MP", "WP", "EP"}) do
        local row = _vitalBarC(w, _pct(gv[w:lower()], gv["max" .. w:lower()]))
        if row then tarc:decho(row) end -- no blank line between the bars (the maintainer, 2026-12-07: "too spaced out")
      end
      -- Rage (charstats-parsed into ataxia.vitals) + XP-to-level (GMCP nl), one compact line: Rage orange, XP cyan.
      local gl, rg, xp = _rgbTriple(S.HUD.label), S.RAGE, S.XP
      local line = string.format("    <%d,%d,%d>Rage <r><%d,%d,%d>%s<r>", gl[1], gl[2], gl[3], rg[1], rg[2], rg[3],
        tostring(v.rage or 0))
      if gv.nl then
        line = line .. string.format("      <%d,%d,%d>XP <r><%d,%d,%d>%s<r>", gl[1], gl[2], gl[3], xp[1], xp[2], xp[3],
          tostring(gv.nl) .. "%")
      end
      tarc:decho(line .. "\n")
      -- Class-specific resource (willpower is already the WP bar above)
      if gmcp.Char.Status.class == "Shaman" then
        tarc:cecho("   " .. _lbl("SwiftC") .. " " .. _val(tostring(curseCharge or 0)) .. "\n")
      elseif gmcp.Char.Status.class == "Pariah" then
        tarc:cecho("   " .. _lbl("Epitaph") .. " " .. _val(tostring(v.epitaph or 0)) .. "\n")
      elseif gmcp.Char.Status.class == "Infernal" then
        -- Life essence is the Necromancy resource TYRANNY spends (3% a summon), so it
        -- belongs on the panel where the cost is visible before it is paid. Hyena maul
        -- readiness sits beside it -- it is a free hit we otherwise only learn about by
        -- watching the combat spam. The value is white; under 20% the word LOW (indian_red) warns,
        -- as the HUD bar does under 33%.
        local ess = tonumber(v.essence)
        if ess then
          local low = (ess < 20) and (" <" .. S.TEXT.danger .. ">LOW<reset>") or ""
          tarc:cecho("   " .. _lbl("Essence") .. " " .. _val(string.format("%d%%", ess)) .. low)
        else
          tarc:cecho("   " .. _lbl("Essence") .. " " .. _lbl("??"))
        end
        tarc:cecho("   " .. _lbl("Maul") .. " " ..
          (ataxiaBasher.hyenaMaulReady and ("<" .. S.STATE.READY .. ">READY<reset>") or _lbl("cd")) .. "\n")
        if infArmyOfDead or infDaemonJaws then
          -- a buff that stands is ON: green
          local bits = {}
          if infArmyOfDead then bits[#bits + 1] = "<" .. S.STATE.ON .. ">Army of the Dead<reset>" end
          if infDaemonJaws then bits[#bits + 1] = "<" .. S.STATE.ON .. ">Daemon Jaws<reset>" end
          tarc:cecho("   " .. table.concat(bits, " " .. _lbl("|") .. " ") .. "\n")
        end
      elseif gmcp.Char.Status.class == "Depthswalker" then
        -- Age + word balance are the two DW resources the basher actually spends, and
        -- the buff chips answer "am I getting my damage?" at a glance: green = standing,
        -- grey = down, DOWN in indian_red = down while a boon is paying us to have it up.
        local dw = (ataxiaTables and ataxiaTables.depthswalker) or {}
        local age = tonumber(dw.age) or 0
        -- the value is white; the old colour ramp is now a word: HIGH goldenrod over 400, indian_red over 600
        local ageWord = ""
        if age > 600 then ageWord = " <" .. S.TEXT.danger .. ">HIGH<reset>"
        elseif age > 400 then ageWord = " <" .. S.TEXT.caution .. ">HIGH<reset>" end
        tarc:cecho("   " .. _lbl("Age") .. " " .. _val(string.format("%d", age)) .. ageWord ..
          "   " .. _lbl("Word") .. " " ..
          ((dw.wordBal == false) and _lbl("spent") or ("<" .. S.STATE.READY .. ">READY<reset>")) .. "\n")

        local defs = ataxia.defences or {}
        -- Blur is ordinary upkeep normally, but Flashforward pays +20% damage for it --
        -- so when that boon is claimed and blur is DOWN, shout about it.
        local chips = {
          { label = "Blur", def = "blur", boon = dwFlashforward },
          { label = "Trusad", def = "precision" },
          { label = "Tsuura", def = "durability" },
          { label = "Mainaas", def = "bodyaugment" },
        }
        local line = "   "
        for _, c in ipairs(chips) do
          if defs[c.def] then
            line = line .. "<" .. S.STATE.ON .. ">" .. c.label .. "<reset> "
          elseif c.boon then
            line = line .. _lbl(c.label) .. " <" .. S.STATE.DOWN .. ">DOWN<reset> "
          else
            line = line .. _lbl(c.label) .. " "
          end
        end
        tarc:cecho(line .. "\n")
        if dwFlashforward then
          tarc:cecho("   " .. _lbl("Flashforward") .. " " .. _val("+20%") .. " " .. _lbl("dmg while Blur") .. "\n")
        end
      end
      if bashStats and bashStats_getDPS then
        if not bashStats.totalDamage then bashStats.totalDamage = 0 end
        if not bashStats.damageByType then bashStats.damageByType = {} end
        if not bashStats.dpsSessionStart then bashStats.dpsSessionStart = getEpoch() end
        if not bashStats.lastBalanceTime then bashStats.lastBalanceTime = 0 end
        if not bashStats.lastBalanceDamage then bashStats.lastBalanceDamage = 0 end
        if not bashStats.currentBalanceDamage then bashStats.currentBalanceDamage = 0 end
        local sDPS, bDPS = bashStats_getDPS()
        tarc:cecho("\n")
        tarc:decho(_tableHead("DPS") .. "\n")
        -- "Now" is a rolling 10s window and "Avg" is per ACTIVE combat second (v4.7.207) --
        -- not one balance sample and not wall-clock. The labels say which, because the two
        -- numbers now mean something different from what they used to, and a stale reading of
        -- either is worse than no reading.
        tarc:decho(_kvRow("Now", tostring(bDPS) .. "/s", "10 s") .. "\n")
        tarc:decho(_kvRow("Avg", tostring(sDPS) .. "/s", "fighting") .. "\n")
        tarc:decho(_kvRow("Total", _fmtNum(bashStats.totalDamage)) .. "\n")

        -- What is actually hurting us this session. The most useful part is WHICH TYPE, not
        -- how much: it is what picks the resistance paragon, the Blademaster infuse to keep
        -- up, and which curing priorities matter -- and it is invisible in the scroll, where
        -- every "Health lost" line is one of hundreds.
        if bashStats_topIncoming then
          -- TOP N BY TYPE (user request 2026-08-04: "should be tracking at least top 10").
          -- One line each, compact magnitudes. The single worst offender only tells you what
          -- to armour against; the SHAPE of the list tells you whether one thing dominates
          -- (worth a resistance paragon) or the damage is spread across five types, where no
          -- single resistance helps and the answer is to kill faster or take fewer rounds.
          -- That distinction is invisible when only the leader is shown.
          local ranked = bashStats_incomingRanked and bashStats_incomingRanked() or {}
          if #ranked > 0 then
            local total = bashStats.incomingTotal or 0
            -- EVERY type, not a top-N (user, 2026-08-05: "expand that all of the way"). The
            -- tail is where the surprises live: a 1% type that should be 0% means something is
            -- hitting us we did not know was in the room, and "+1 more" hid exactly that. The
            -- list is self-limiting -- it can only be as long as the types actually dealt to
            -- us this session, and Achaea has under twenty.
            -- `takenTop` survives as a cap for anyone who wants one; 0 (the default) is all.
            local top = tonumber(ataxiaBasher and ataxiaBasher.takenTop) or 0
            if top <= 0 then top = #ranked end
            tarc:cecho("\n")
            tarc:decho(_tableHead("TAKEN", _fmtNum(total) .. " / " .. _fmtNum(bashStats.incomingHits or 0) .. " hits") .. "\n")
            -- Only rows that exist: early in a session this is one or two lines, not ten blanks.
            for i = 1, math.min(top, #ranked) do
              local dtype, amt = ranked[i][1], ranked[i][2]
              local pct = (total > 0) and math.floor((amt / total) * 100 + 0.5) or 0
              -- Names run to ~16 chars ("physical cutting"); clip rather than wrap, since a
              -- wrapped row would break the column alignment the table exists for.
              if #dtype > 16 then dtype = dtype:sub(1, 15) .. "." end
              -- Colour the row by DAMAGE TYPE (user request 2026-08-04; the colours are the one table
              -- of manual section 12). Name and amount share the colour so a row reads as one unit
              -- and the table can be scanned by colour alone -- which is the point: you are usually
              -- looking for "is the blue one growing", not reading numbers. The name is the legend
              -- word. The percentage stays grey so it never competes.
              local col = _takenColour(ranked[i][1])
              local crgb = _rgbTriple(col)
              tarc:decho(_tableRow({
                { string.format(" %-16s", dtype), crgb },
                { string.format("%6s", _fmtShort(amt)), crgb },
                { string.format("%5s", pct .. "%"), _rgbTriple(S.HUD.label) },
              }) .. "\n")
            end
            if #ranked > top then
              tarc:decho(_tableRow({ { " " .. string.format("+%d more", #ranked - top), _rgbTriple(S.HUD.label) } }) .. "\n")
            end
          end
        end

        -- Session summary (kills / crits / gold / time + kills-per-hour)
        local elapsed = getEpoch() - (bashStats.dpsSessionStart or getEpoch())
        local kph = (elapsed > 60) and math.floor((bashStats.slain or 0) / elapsed * 3600) or 0
        tarc:cecho("\n")
        tarc:decho(_tableHead("SESSION") .. "\n")
        tarc:decho(_kvRow("Kills", _fmtNum(bashStats.slain or 0), "crits " .. _fmtNum(bashStats.crits or 0)) .. "\n")
        tarc:decho(_kvRow("Gold", _fmtNum(bashStats.gainedGold or 0)) .. "\n")
        tarc:decho(_kvRow("Time", _fmtTime(elapsed), tostring(kph) .. " kills/h") .. "\n")
      end
      -- Mob damage records for current target
      if secondTarget and secondTarget ~= "" and ataxia.data and ataxia.data.db and ataxia.data.db.mobdmgdb then
        local class = gmcp.Char.Status.class or ""
        local statName, statValue = ataxia.data.db.getPrimaryStat()
        local stat = statName .. " " .. statValue
        local rows = db:fetch(ataxia.data.db.mobdmgdb.hits,
          db:AND(
            db:eq(ataxia.data.db.mobdmgdb.hits.class, class),
            db:eq(ataxia.data.db.mobdmgdb.hits.stat, stat),
            db:eq(ataxia.data.db.mobdmgdb.hits.mob, secondTarget)
          )
        )
        if rows and #rows > 0 then
          local row = rows[1]
          tarc:cecho("\n")
          tarc:decho(_tableHead("MOB DAMAGE") .. "\n")
          tarc:decho(_kvRow("Min", row.min_damage) .. "\n")
          tarc:decho(_kvRow("Max", row.max_damage) .. "\n")
          tarc:decho(_kvRow("Hits", row.hit_count) .. "\n")
        end
      end
    end

   else
    tarc:cecho("   " .. _lbl("Target:") .. " " .. _val("Sartan") .. "\n\n")
   end
   if ataxiaNDB.players[target] and lb and lb[target] and lb[target].hits then
    tarc:cecho("   " .. _heading("Limb Counter") .. "\n")
    for _, ln in ipairs({"head", "torso", "left arm", "right arm", "left leg", "right leg"}) do
      tarc:cecho(_lbl(string.format("%11s", ln)) .. ": " .. _val(lb[target].hits[ln] or 0) .. "\n")
    end
    end
    if gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class == "Monk" then
    tarc:cecho("\n   " .. _lbl("Kai") .. " " .. _val(tostring(ataxia.vitals.class or 0)) ..
      "   " .. _lbl("Kata") .. " " .. _val(tostring(katachain or 0)) .. "\n")
    local flabel = ataxia.vitals.form and "Form" or "Stance"
    local fval = ataxia.vitals.form or ataxia.vitals.stance or "unknown"
    tarc:cecho("   " .. _lbl(flabel) .. " " .. _val(tostring(fval)) .. "\n")
    end
    if gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class == "Blademaster" then
    local shin = blademaster and blademaster.getShin and blademaster.getShin() or (ataxia.vitals.class or 0)
    tarc:cecho("\n   " .. _lbl("Shin") .. " " .. _val(tostring(shin)))
    if ataxia.vitals.stance then
      tarc:cecho("   " .. _lbl("Stance") .. " " .. _val(tostring(ataxia.vitals.stance)))
    end
    tarc:cecho("\n")
    end
    if gmcp.Char and gmcp.Char.Status and (gmcp.Char.Status.class == "Runewarden" or gmcp.Char.Status.class == "Infernal") and ataxia.vitals and ataxia.vitals.knight == "Dual Blunt" then
    tarc:cecho("\n   " .. _lbl("Momentum") .. " " .. _val(tostring(mymomentum or 0)) .. "\n")
    end

    -- Players in Room
    if ataxia.playersHere and #ataxia.playersHere > 0 then
      tarc:cecho("\n   " .. _heading("Players Here") .. "\n")
      for _, player in ipairs(ataxia.playersHere) do
        tarc:cecho("     " .. player .. "\n")
      end
    end

    -- Denizens in Room (only when basher enabled)
    if ataxiaBasher and ataxiaBasher.enabled and ataxia.denizensHere then
      -- Our own beasts (the ashbeast, the falcon, ...) are no denizens to us (user, 2026-12-03).
      local shown, count = {}, 0
      for id, name in pairs(ataxia.denizensHere) do
        if not (ataxiaBasher_isOwnDenizen and ataxiaBasher_isOwnDenizen(name)) then
          shown[id] = name
          count = count + 1
        end
      end
      if count > 0 then
        tarc:cecho("\n   " .. _heading("Denizens (" .. count .. ")") .. "\n")
        for id, name in pairs(shown) do
          if id == target then
            -- the current target: bold white (decho, which has a bold tag), the others grey
            local wr, wg, wb = _rgb(S.HUD.value)
            -- built apart from the call: check_colours reads a decho tag as a cecho name, and `<r>`
            -- (the decho reset) is not one
            local bold = string.format("   <b><%d,%d,%d>> %s<r>\n", wr, wg, wb, name)
            tarc:decho(bold)
          else
            tarc:cecho("     " .. _lbl(name) .. "\n")
          end
        end
      end
    end

    -- Players in Area (mindnet)
    if ataxia.playersInArea and #ataxia.playersInArea > 0 then
      tarc:cecho("\n   " .. _heading("Players in Area") .. "\n")
      for _, player in ipairs(ataxia.playersInArea) do
        -- the player's own NDB highlight colour (manual section 12: the player's choice)
        local color = "white"
        if ataxiaNDB_getColour then color = ataxiaNDB_getColour(player) or "white" end
        tarc:cecho("     <" .. color .. ">" .. player .. "<reset>\n")
      end
    end

    -- Mob health bar, anchored at the BOTTOM of the panel. Data: denizen-state hpp (fed
    -- each prompt from gmcp.IRE.Target.Info by 010_Prompt_Running, id-guarded) with a
    -- live-GMCP fallback for a fresh target the prompt hasn't fed yet. hpperc "-1" / a
    -- negative hpp means "no live reading" (dead or no server target), not 0% -- render
    -- the row as "??" then, never hide it: an always-?? bar is the visible symptom that
    -- the server target isn't set (settarget) and hp data isn't streaming.
    -- The target's health is the white form with no LOW (manual section 4): a low value is good news.
    if ataxiaBasher and ataxiaBasher.enabled and type(target) == "number" then
      local mobPct
      if ataxiaBasher_dsGet then
        local ds = ataxiaBasher_dsGet(target)
        if ds and ds.hpp and ds.hpp >= 0 then mobPct = ds.hpp end
      end
      if not mobPct and gmcp.IRE and gmcp.IRE.Target and gmcp.IRE.Target.Info
         and gmcp.IRE.Target.Info.hpperc then
        local raw = tostring(gmcp.IRE.Target.Info.hpperc):gsub("%%", "")
        if raw ~= "-1" then mobPct = raw end
      end
      tarc:cecho("\n")
      if mobPct then
        tarc:decho(_vitalRow("Mob", _clampPct(mobPct), {target = true}) .. "\n")
      else
        tarc:decho(_unknownBar("Mob") .. "\n")
      end
    end

  -- The wade, under the Mob bar (inside the tower only). A fault here must not cost the panel.
  local okWade, wadeErr = pcall(_wadeSection)
  if okWade then
    tarc._wadeErrSaid = nil
  elseif not tarc._wadeErrSaid then
    tarc._wadeErrSaid = true
    local msg = "WADE HUD FAILED -- the Limb Counter could not draw it: " .. tostring(wadeErr)
    if leviEcho then leviEcho("wade", msg) else cecho("\n(LEVI): " .. msg .. "\n") end
  end

  -- Last thing in every render: push what we just wrote to the top of the window.
  tarc:padToTop()
end

-- Refresh the HUD on room/target changes AND on live target-info pushes: the server sends
-- gmcp.IRE.Target.Info (with the mob's hpperc) each combat round -- it's what we compose the
-- prompt's |(id|hp%)| from -- so refreshing on it makes the Mob bar track the fight live, not
-- just jump on room changes. Wrappers call the current tarc.write (late-bound via the persistent
-- tarc table); the flag stops handlers stacking up each time this file re-sources on a reload.
if not tarc._refreshHandlers then
  tarc._refreshHandlers = true
  registerAnonymousEventHandler("targets updated", function() tarc.write() end)
  registerAnonymousEventHandler("gmcp.IRE.Target.Info", function() tarc.write() end)
end
