--[[mudlet
type: script
name: Stockings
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

-- STOCKING TRACKER (v4.7.551): a running total of what the Fallen Elders stockings give.
--
-- User: "we need to inventory this and keep a running inventory so we know what we get each time
-- and it adds up." The game text (user's paste, 2026-12-01):
--
--   You have been awarded with the parchment for a crumpled map talisman piece!
--   You open an extravagant stocking and find 25 raffle tickets, a scintillating gem of the Beach,
--   ..., an Anklet of Dashing, and 2 racetrack tickets inside!
--
-- The open line runs to several hundred columns and the server wraps it at 119-124, so trigger
-- 806 matches only its opening words and the rows after it are read with tempLineTrigger until one
-- ends with "inside!" (at most MAX_ROWS rows). Talisman awards are counted by trigger 807.
--
-- The totals are saved to their own file, <profile>/levi_stockings.lua, after each opening, so
-- they survive a restart and a package reimport. `stocklog` shows them; see alias 204.

ataxiaStockings = ataxiaStockings or {}
local S = ataxiaStockings

local MAX_ROWS = 20

local function file()
  return getMudletHomeDir() .. "/levi_stockings.lua"
end

local function blank()
  return { opened = 0, items = {}, talismans = {}, last = nil }
end

function ataxiaStockings_load()
  local t = {}
  local ok = pcall(table.load, file(), t)
  if ok and type(t.items) == "table" then
    S.data = t
    S.data.talismans = S.data.talismans or {}
    S.data.opened = S.data.opened or 0
  else
    S.data = blank()
  end
end

function ataxiaStockings_save()
  pcall(table.save, file(), S.data)
end

if not S.data then ataxiaStockings_load() end

-- The game also writes "1 raffle tickets". Until v4.7.570 that made a second row, "raffle tickets",
-- beside "raffle ticket". Add such a row to its singular.
function ataxiaStockings_fold(items)
  for _, k in ipairs((function() local ks = {} for k in pairs(items) do ks[#ks + 1] = k end return ks end)()) do
    local one = k:match("^(.*[^s])s$")
    if one and items[one] then
      items[one] = items[one] + items[k]
      items[k] = nil
    end
  end
end
ataxiaStockings_fold(S.data.items)

-- "25 raffle tickets" -> 25, "raffle ticket"; "an Anklet of Dashing" -> 1, "Anklet of Dashing".
-- A count in digits drops a final "s" (also "1 raffle tickets", which the game sends), so the
-- singular and plural of one item add up together.
function ataxiaStockings_parseItem(text)
  text = text:gsub("^%s+", ""):gsub("%s+$", ""):gsub("^and ", "")
  if text == "" then return nil end
  local n, rest = text:match("^(%d+) (.+)$")
  if n then
    n = tonumber(n)
    if rest:sub(-1) == "s" and rest:sub(-2) ~= "ss" then rest = rest:sub(1, -2) end
    return n, rest
  end
  rest = text:gsub("^an? ", ""):gsub("^the ", "")
  return 1, rest
end

-- `body` is the text between "find " and " inside!".
function ataxiaStockings_record(kind, body)
  local got = {}
  -- "X, Y, and Z" splits on the commas; a two-item list "X and Y" has no comma.
  if not body:find(",") then body = body:gsub(" and ", ",", 1) end
  for part in (body .. ","):gmatch("([^,]+),") do
    local n, name = ataxiaStockings_parseItem(part)
    if n then
      got[name] = (got[name] or 0) + n
      S.data.items[name] = (S.data.items[name] or 0) + n
    end
  end
  S.data.opened = S.data.opened + 1
  S.data.last = { kind = kind, items = got, talismans = S.pendingTalismans or {} }
  S.pendingTalismans = nil
  ataxiaStockings_save()
  local count = 0
  for _, n in pairs(got) do count = count + n end
  ataxiaEcho(string.format("Stocking #%d logged: %d items. STOCKLOG shows the totals.", S.data.opened, count))
  if ataxiaDuplicates_afterStocking then ataxiaDuplicates_afterStocking(got) end   -- misc_scripts/045
end

-- Trigger 807: "You have been awarded with the <part> for <talisman> talisman piece!"
function ataxiaStockings_talisman(part, talisman)
  local key = talisman .. " (" .. part .. ")"
  S.data.talismans[key] = (S.data.talismans[key] or 0) + 1
  S.pendingTalismans = S.pendingTalismans or {}
  S.pendingTalismans[#S.pendingTalismans + 1] = key
  ataxiaStockings_save()
end

local function finish()
  local text = S.buf
  S.buf, S.rows = nil, nil
  local kind, body = text:match("^You open an? (.-) stocking and find (.+) inside!$")
  if not kind then
    ataxiaEcho("Stocking tracker: could not read the stocking line; nothing counted.")
    return
  end
  ataxiaStockings_record(kind, body)
end

-- Each row after the first. Exposed so the test can feed rows without tempLineTrigger.
function ataxiaStockings_more(row)
  if not S.buf then return end
  S.buf = S.buf .. " " .. (row or ""):gsub("^%s+", "")
  S.rows = S.rows + 1
  if S.buf:find("inside!%s*$") then
    finish()
  elseif S.rows >= MAX_ROWS then
    S.buf, S.rows = nil, nil
    ataxiaEcho("Stocking tracker: no 'inside!' in " .. MAX_ROWS .. " rows; nothing counted.")
  elseif tempLineTrigger then
    tempLineTrigger(1, 1, function() ataxiaStockings_more(line) end)
  end
end

-- Trigger 806, on the first row of the open line.
function ataxiaStockings_open(row)
  S.buf, S.rows = (row or ""):gsub("%s+$", ""), 1
  if S.buf:find("inside!$") then
    finish()
  elseif tempLineTrigger then
    tempLineTrigger(1, 1, function() ataxiaStockings_more(line) end)
  end
end

local function sorted(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return a:lower() < b:lower() end)
  return keys
end

local function show(title, t)
  cecho("\n<gold>" .. title .. "\n")
  local keys = sorted(t)
  if #keys == 0 then cecho("<grey>  (none)\n") end
  for _, k in ipairs(keys) do
    cecho(string.format("<white>  %-50s <green>x%d\n", k, t[k]))
  end
end

-- Alias 204: `stocklog`, `stocklog last`, `stocklog reset` (not `stockings`, a game command).
function ataxiaStockings_show(arg)
  if arg == "reset" then
    local marks = S.data.marks   -- the player's keep/extra marks (045) are not totals
    S.data = blank()
    S.data.marks = marks
    ataxiaStockings_save()
    ataxiaEcho("Stocking totals cleared.")
    return
  end
  if arg == "last" then
    local last = S.data.last
    if not last then ataxiaEcho("No stocking opened yet.") return end
    show("Last stocking (" .. last.kind .. "):", last.items)
    for _, k in ipairs(last.talismans or {}) do cecho("<white>  talisman piece: " .. k .. "\n") end
    return
  end
  show(string.format("Stocking items, %d stockings opened:", S.data.opened), S.data.items)
  show("Talisman pieces awarded:", S.data.talismans)
end
