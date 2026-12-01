--[[mudlet
type: script
name: Mnemosyne Ripple Map Window
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    ============================================================================
    MNEMOSYNE RIPPLE MAP - widget (Adjustable.Container grid)
    ============================================================================
    Draggable grid mini-map for the per-ripple room graph built in 005. Shows
    only while in Mnemosyne; wipes each ripple. Current room is green, rooms with
    unexplored exits are gold-bordered, others grey. Click a room to auto-walk
    there through the recorded graph. Position auto-persists (name-keyed
    Adjustable.Container); the on/off toggle lives in ataxia.settings.reporting.

    Depends on 005_Ripple_Map.lua and 001_HTTP_Client.lua (for echo/_cfg).
    ============================================================================
]]--

ataxia.mnemosyne = ataxia.mnemosyne or {}
ataxia.mnemosyne.map = ataxia.mnemosyne.map or {}
local MAP = ataxia.mnemosyne.map

local LEVEL = 4 -- every Mnemosyne ripple is a fixed 4x4 room grid; render that whole frame

local STYLE = {
  empty = "background-color: rgba(0,0,0,0); border: 0px;",
  placeholder = "background-color: rgba(45,45,45,120); border: 1px solid #2b2b2b;", -- unvisited slot
  room = "background-color: rgba(70,70,70,255); border: 1px solid #303030; qproperty-alignment: AlignCenter; color: #bbbbbb; font-size: 7pt;",
  unexplored = "background-color: rgba(95,80,20,255); border: 2px solid #d4b000; qproperty-alignment: AlignCenter; color: #ffffff; font-size: 7pt;",
  lava = "background-color: rgba(120,25,5,255); border: 2px solid #ff5a00; qproperty-alignment: AlignCenter; color: #ffd0a0; font-size: 7pt;",
  current = "background-color: rgba(0,150,0,255); border: 2px solid #33ff33; qproperty-alignment: AlignCenter; color: #ffffff; font-size: 7pt;",
}

function MAP._enabled()
  local c = (ataxia.mnemosyne._cfg and ataxia.mnemosyne._cfg()) or {}
  if c.mapEnabled == nil then c.mapEnabled = true end
  return c.mapEnabled == true
end

local function inMnem()
  return ataxiaBasher ~= nil and ataxiaBasher.inMnemosyne == true
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------

function MAP.build()
  if MAP.window then return end
  local ok = pcall(function()
    MAP.window = Adjustable.Container:new({
      name = "ataxia.mnemosyne.map.window",
      x = "72%", y = "6%", width = "22%", height = "26%",
      adjLabelstyle = "background-color:rgba(0,0,0,235); border: 1px solid #404040;",
      buttonstyle = [[QLabel{ border-radius: 4px; background-color: rgba(140,140,140,100%);}
                      QLabel::hover{ background-color: rgba(160,160,160,100%);}]],
      titleText = "Ripple Map",
      titleStyle = "color: gray; font-size: 8pt;",
      lockStyle = "border: 1px solid #404040;",
    }, main)
    MAP.window:changeMenuStyle("dark")
    MAP.container = Geyser.Container:new({
      name = "ataxia.mnemosyne.map.back", x = 2, y = 2, width = "100%-4", height = "100%-4",
    }, MAP.window)
    MAP.cells = {}
    MAP.window:hide()
  end)
  if not ok then MAP.window = nil end
end

function MAP._cell(id)
  if MAP.cells[id] then return MAP.cells[id] end
  local lbl = Geyser.Label:new({ name = "ataxia.mnemosyne.map.cell." .. id }, MAP.container)
  MAP.cells[id] = lbl
  return lbl
end

-- ---------------------------------------------------------------------------
-- Render
-- ---------------------------------------------------------------------------

function MAP.render()
  if not MAP.window then return end

  -- Visited rooms by grid position.
  local at, hasAny = {}, false
  for _, r in pairs(MAP.rooms or {}) do
    if r.x ~= nil and r.visited then
      at[r.x .. "," .. r.y] = r
      hasAny = true
    end
  end
  if not hasAny then
    for _, lbl in pairs(MAP.cells or {}) do lbl:hide() end
    return
  end

  -- Extent = visited rooms plus the "frontier" (grid positions of unvisited rooms
  -- we know exist because a visited room has an unwalked exit pointing there), so
  -- the fixed frame lines up with where real rooms are rather than padding blind.
  local minx, maxx, miny, maxy
  local function span(x, y)
    minx = math.min(minx or x, x); maxx = math.max(maxx or x, x)
    miny = math.min(miny or y, y); maxy = math.max(maxy or y, y)
  end
  for _, r in pairs(at) do span(r.x, r.y) end
  for _, r in pairs(MAP.rooms or {}) do
    if r.x ~= nil and r.visited then
      for _, d in ipairs(MAP.unexploredExits(r.num)) do
        local off = MAP.OFFSETS[d]
        if off and not at[(r.x + off[1]) .. "," .. (r.y + off[2])] then
          span(r.x + off[1], r.y + off[2])
        end
      end
    end
  end

  -- Fixed LEVELxLEVEL frame: pad the extent up to 4 cells per side; if somehow
  -- larger (graph loop/inconsistency), window on the current room instead.
  local cur = MAP.current and MAP.rooms[MAP.current]
  local cx = (cur and cur.x) or math.floor((minx + maxx) / 2)
  local cy = (cur and cur.y) or math.floor((miny + maxy) / 2)
  local function fit(lo, hi, c)
    local n = hi - lo + 1
    if n < LEVEL then
      local addHi = math.ceil((LEVEL - n) / 2)
      lo = lo - (LEVEL - n - addHi); hi = hi + addHi
    elseif n > LEVEL then
      lo = c - math.floor(LEVEL / 2); hi = lo + LEVEL - 1
    end
    return lo, hi
  end
  minx, maxx = fit(minx, maxx, cx)
  miny, maxy = fit(miny, maxy, cy)
  local cols, rows = maxx - minx + 1, maxy - miny + 1

  local cw, ch = 100 / cols, 100 / rows
  for _, lbl in pairs(MAP.cells or {}) do lbl:hide() end
  for row = 1, rows do
    for col = 1, cols do
      local gx = minx + (col - 1)
      local gy = maxy - (row - 1) -- invert so north (higher y) is at the top
      local r = at[gx .. "," .. gy]
      local lbl = MAP._cell(row .. "_" .. col)
      lbl:move((col - 1) * cw .. "%", (row - 1) * ch .. "%")
      lbl:resize(cw .. "%", ch .. "%")
      if r then
        -- LAVA MARKER (v4.7.546): ask the explorer at render time (008 loads after this file).
        local mn = ataxia and ataxia.mnemosyne
        local isLava = (mn and mn.roomIsLava and mn.roomIsLava(r.num)) and true or false
        local unexp = MAP.hasUnexplored(r.num)
        local st = STYLE.room
        if r.num == MAP.current then
          st = STYLE.current
        elseif isLava then
          st = STYLE.lava
        elseif unexp then
          st = STYLE.unexplored
        end
        lbl:setStyleSheet(st)
        lbl:echo((isLava and "~" or "") .. (unexp and "?" or ""))
        lbl:setClickCallback(function() MAP.walkTo(r.num) end) -- direct fn, always resolves
        pcall(function() lbl:setToolTip(tostring(r.name or ("#" .. tostring(r.num))) .. (isLava and " -- LAVA" or "")) end)
      else
        lbl:setStyleSheet(STYLE.placeholder) -- unvisited slot in the 4x4
        lbl:echo("")
        lbl:setClickCallback(function() end)
        pcall(function() lbl:setToolTip("unexplored") end)
      end
      lbl:show()
    end
  end
end

-- ---------------------------------------------------------------------------
-- Click-to-walk
-- ---------------------------------------------------------------------------

function MAP.onCellClick(num)
  MAP.walkTo(num)
end

function MAP.walkTo(num)
  if not MAP.current then return end
  local steps = MAP.path(MAP.current, num)
  if not steps then
    return ataxia.mnemosyne.echo("<indian_red>No known path to that room<reset> (you may not have walked a route there yet).")
  end
  if #steps == 0 then return end
  -- Queue the moves via the game's free queue (same mechanism the movement
  -- aliases use), so they execute one per balance in order.
  send("queue addclear free " .. steps[1])
  for i = 2, #steps do send("queue add free " .. steps[i]) end
  ataxia.mnemosyne.echo("Walking " .. #steps .. " room(s) to #" .. tostring(num) .. ".")
end

-- ---------------------------------------------------------------------------
-- Show / hide
-- ---------------------------------------------------------------------------

function MAP.autoShow()
  if not MAP.window then return end
  if MAP._enabled() and inMnem() then
    MAP.window:show()
  else
    MAP.window:hide()
  end
end

function MAP.status()
  local n, visited, placed = 0, 0, 0
  for _, r in pairs(MAP.rooms or {}) do
    n = n + 1
    if r.visited then visited = visited + 1 end
    if r.x ~= nil then placed = placed + 1 end
  end
  local minx, maxx, miny, maxy = MAP.bounds()
  ataxia.mnemosyne.echo("<gold>Ripple map:<reset> inMnem=" .. tostring(MAP.inMnem())
    .. " enabled=" .. tostring(MAP._enabled())
    .. " rooms=" .. n .. " visited=" .. visited .. " placed=" .. placed
    .. " current=" .. tostring(MAP.current)
    .. " lastMove=" .. tostring(MAP._lastMoveDir)
    .. " ripple=" .. tostring(MAP._ripple)
    .. " bounds=" .. tostring(minx) .. "," .. tostring(maxx) .. "," .. tostring(miny) .. "," .. tostring(maxy))
  -- Dump the current room's RECORDED exits, each annotated with its dest's
  -- state, so one status after a move explains any miss: a real dest already
  -- `placed` should have anchored us; `unknown` = gmcp still reports 0 (neighbour
  -- not known yet); `nonplanar` (up/down/in/out) can't be gridded.
  local cur = MAP.rooms and MAP.current and MAP.rooms[MAP.current]
  if cur and cur.exits and next(cur.exits) then
    local parts = {}
    for d, dest in pairs(cur.exits) do
      local tag
      if type(dest) ~= "number" or dest <= 0 then
        tag = "unknown"
      else
        local nb = MAP.rooms[dest]
        tag = ((nb and nb.x ~= nil) and "placed" or "unplaced")
          .. ((nb and nb.visited) and ",visited" or "")
          .. (MAP.OFFSETS[d] and "" or ",nonplanar")
      end
      parts[#parts + 1] = d .. "->" .. tostring(dest) .. " [" .. tag .. "]"
    end
    ataxia.mnemosyne.echo("<gold>  exits:<reset> " .. table.concat(parts, ", ")
      .. "  <gold>prev=<reset>" .. tostring(MAP._prev))
  elseif gmcp and gmcp.Room and gmcp.Room.Info and type(gmcp.Room.Info.exits) == "table" then
    local parts = {}
    for d, dest in pairs(gmcp.Room.Info.exits) do
      parts[#parts + 1] = tostring(d) .. "->" .. tostring(dest)
    end
    ataxia.mnemosyne.echo("<gold>  gmcp exits:<reset> " .. (#parts > 0 and table.concat(parts, ", ") or "(none)"))
  else
    ataxia.mnemosyne.echo("<gold>  exits:<reset> (no current room / gmcp exits)")
  end
end

function MAP.toggle(state)
  local c = ataxia.mnemosyne._cfg()
  if state == nil then state = not MAP._enabled() end
  c.mapEnabled = state and true or false
  if ataxia_saveSettings then ataxia_saveSettings(false) end
  MAP.autoShow()
  ataxia.mnemosyne.echo("Ripple map " .. (c.mapEnabled and "<green>ON" or "<grey>off") .. ".")
end

-- Build once at load (and again on sysLoadEvent in case `main` wasn't ready).
MAP.build()
if MAP._buildHandler then killAnonymousEventHandler(MAP._buildHandler) end
MAP._buildHandler = registerAnonymousEventHandler("sysLoadEvent", function()
  if not MAP.window then MAP.build() end
  MAP.autoShow()
end)
