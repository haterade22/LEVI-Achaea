--[[mudlet
type: script
name: Tutorial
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

-- THE TUTORIAL: `levi tutorial` (short: `atut`).
--
-- User, 2026-12-03: "a walk through tutorial of all of the main features and key aliases during PvE, PvP
-- and Utility" for the people who install the package from GitHub, and "players can opt into the tutorial
-- when they install or on a timer every 20 to 30 days, because we do update quite often".
--
--   * This file is the engine: pages, progress, the offer. The lessons are data, in the files
--     NNN_Tutorial_<chapter>.lua after it (the name matters: tools/tutorial_pages.py finds them by it).
--   * NOTHING HERE SENDS A COMMAND TO THE GAME. A click on a command writes it on the command line, and the
--     player presses Enter.
--   * The offer is three rows, and it is shown at login (or right after the install), never in a fight or a
--     hunt: once to a player who has never seen it, then every `every` days (20 to 30, default 25) while a
--     lesson is unread or CHANGED. With nothing new to read it stays silent.
--   * "Changed" needs no one to remember a version number: a lesson is changed when the commands it
--     teaches are not the ones the player saw (`fingerprint`).
--   * `docs/tutorial.md` is generated from the same lessons by tools/tutorial_pages.py. Its --check also
--     fails CI when a lesson names a command that no ACTIVE alias takes.
--
-- MARKUP in a lesson's text: {bash on} is a command of this package (CI checks it against the aliases);
-- {!boon claim} is a command of the game (not checked); {F3} is a key (CI checks the active keys).
--
-- STATE is `ataxia.tutorial`, saved with the other settings. It is not under `ataxia.settings`, because
-- `atinstall` (a step of the tutorial itself) replaces that whole table. It holds data only: functions
-- live on `ataxiaTutorial`, which is not saved.

ataxia = ataxia or {}
ataxiaTemp = ataxiaTemp or {}
ataxiaTutorial = ataxiaTutorial or {}

-- Rebuilt by the lesson files on each load, so a reload does not double them.
ataxiaTutorial.chapters = {}
ataxiaTutorial.byKey = {}

local DAY = 86400
local EVERY_MIN, EVERY_MAX, EVERY_DEFAULT = 20, 30, 25
local OFFER_DELAY = 12        -- after the login burst and the version check (5 s)
local OFFER_RETRY = 300       -- the player hunts or fights: look again after this
local WIDTH = 92              -- columns of text, so a page fits an ordinary window

local H, HL, V, G, R, W, D, Y =
  "<dark_orchid>", "<light_slate_blue>", "<NavajoWhite>", "<green>", "<red>", "<white>", "<dim_grey>", "<gold>"

local function now() return getEpoch() end
local function save() if ataxia_saveSettings then ataxia_saveSettings(false) end end

-- ---------------------------------------------------------------------------------------------
-- Lessons
-- ---------------------------------------------------------------------------------------------

-- Called by the lesson files. A chapter: { key, title, blurb, lessons = { ... } }. A lesson:
--   id      stable name; progress is saved under it
--   title   one line
--   text    paragraphs (markup above)
--   steps   what to type now, in order: { command, what it does }. `game = true` for a game command.
--   cmds    the commands to know, same form
--   check   { label, function() return true|false end } rows, shown as [done] / [to do]
--   warn    paragraphs shown in red, BEFORE the steps
function ataxiaTutorial.addChapter(chapter)
  local list = ataxiaTutorial.chapters
  if ataxiaTutorial.byKey[chapter.key] then
    for i, c in ipairs(list) do
      if c.key == chapter.key then list[i] = chapter end
    end
  else
    list[#list + 1] = chapter
  end
  ataxiaTutorial.byKey[chapter.key] = chapter
end

-- Every lesson in reading order: { chapter =, lesson =, n = its number in the chapter }.
function ataxiaTutorial.all()
  local out = {}
  for _, c in ipairs(ataxiaTutorial.chapters) do
    for n, l in ipairs(c.lessons) do out[#out + 1] = { chapter = c, lesson = l, n = n } end
  end
  return out
end

-- A number for the commands a lesson teaches. A corrected sentence does not change it; a new, removed or
-- renamed command does.
function ataxiaTutorial.fingerprint(lesson)
  local sum = 5381
  local function add(s)
    for i = 1, #s do sum = (sum * 33 + s:byte(i)) % 2147483648 end
  end
  for _, part in ipairs({ lesson.steps or {}, lesson.cmds or {} }) do
    for _, c in ipairs(part) do add(c[1] .. "\n") end
  end
  return sum
end

-- ---------------------------------------------------------------------------------------------
-- Progress
-- ---------------------------------------------------------------------------------------------
local function state()
  if type(ataxia.tutorial) ~= "table" then ataxia.tutorial = {} end
  local s = ataxia.tutorial
  if type(s.seen) ~= "table" then s.seen = {} end
  return s
end
ataxiaTutorial.state = state

function ataxiaTutorial.every()
  local n = tonumber(state().every) or EVERY_DEFAULT
  return math.max(EVERY_MIN, math.min(EVERY_MAX, math.floor(n)))
end

-- "unread", "changed" or "read".
function ataxiaTutorial.status(lesson)
  local mark = state().seen[lesson.id]
  if mark == nil then return "unread" end
  return mark == ataxiaTutorial.fingerprint(lesson) and "read" or "changed"
end

-- How many lessons are read / unread / changed, and the first one that is not read.
function ataxiaTutorial.progress()
  local p = { read = 0, unread = 0, changed = 0, total = 0 }
  for _, e in ipairs(ataxiaTutorial.all()) do
    local st = ataxiaTutorial.status(e.lesson)
    p[st] = p[st] + 1
    p.total = p.total + 1
    if st ~= "read" and not p.first then p.first = e end
  end
  return p
end

local function position(id)
  for i, e in ipairs(ataxiaTutorial.all()) do
    if e.lesson.id == id then return i end
  end
end

-- ---------------------------------------------------------------------------------------------
-- Printing
-- ---------------------------------------------------------------------------------------------

-- Break text into rows of at most `width` columns. A {command} is never broken, and its braces and "!"
-- take no column.
local function wrapRows(text, width)
  local words = {}
  for word in text:gsub("%b{}", function(c) return (c:gsub(" ", "\1")) end):gmatch("%S+") do
    words[#words + 1] = (word:gsub("\1", " "))
  end
  local rows, row, len = {}, "", 0
  for _, word in ipairs(words) do
    local n = #(word:gsub("{!?([^}]*)}", "%1"))
    if len > 0 and len + 1 + n > width then
      rows[#rows + 1], row, len = row, "", 0
    end
    row = len > 0 and (row .. " " .. word) or word
    len = len > 0 and (len + 1 + n) or n
  end
  if len > 0 then rows[#rows + 1] = row end
  return rows
end
ataxiaTutorial.wrapRows = wrapRows

-- cecho and cechoLink read "<...>" as a colour, so a placeholder prints in brackets.
local function brackets(cmd) return (cmd:gsub("<", "["):gsub(">", "]")) end

local function colour(row, base)
  return base .. row:gsub("{!?([^}]*)}", function(cmd) return G .. brackets(cmd) .. base end)
end

local function para(text, base, indent)
  indent = indent or "  "
  for _, row in ipairs(wrapRows(text, WIDTH - #indent)) do
    cecho("\n" .. indent .. colour(row, base or V))
  end
end

-- Write a command on the command line. A <placeholder>, an [option] and an on|off choice are for the player to
-- fill in, so the text stops in front of them. A key cannot be written there: the row says to press it.
local function isKey(cmd) return cmd:match("^F%d+$") ~= nil end

function ataxiaTutorial.type(cmd)
  if isKey(cmd) then
    ataxiaEcho("Press the " .. W .. cmd .. V .. " key.")
    return
  end
  local out = {}
  for word in cmd:gmatch("%S+") do
    if word:find("[<%[|]") then
      out[#out + 1] = ""
      break
    end
    out[#out + 1] = word
  end
  clearCmdLine()
  appendCmdLine(table.concat(out, " "))
end

local function commandRow(c, number)
  local cmd, what = c[1], c[2]
  local lead = number and (" " .. number .. ". ") or "  "
  cecho("\n" .. W .. "  " .. lead)
  local shown = isKey(cmd) and ("press " .. cmd) or brackets(cmd)
  cechoLink(G .. shown, string.format("ataxiaTutorial.type(%q)", cmd),
    isKey(cmd) and ("a key: press " .. cmd)
    or c.game and "a game command: click to write it on the command line" or "click to write it on the command line", true)
  local used = 2 + #lead + #shown
  local col = 34
  local rows = wrapRows(what, WIDTH - col)
  for i, row in ipairs(rows) do
    if i == 1 and used < col - 1 then
      cecho(string.rep(" ", col - used) .. colour(row, V))
    else
      cecho("\n" .. string.rep(" ", col) .. colour(row, V))
    end
  end
end

local function bar() cecho("\n" .. H .. string.rep("-", WIDTH)) end

local function link(text, cmd, tip)
  cecho("  ")
  cechoLink(Y .. "[" .. text .. "]", string.format("ataxiaTutorial.dispatch(%q)", cmd), tip or ("atut " .. cmd), true)
end

local function checkRows(lesson)
  for _, row in ipairs(lesson.check or {}) do
    local ok, done = pcall(row[2])
    done = ok and done
    cecho("\n  " .. (done and (G .. "[done]  ") or (Y .. "[to do] ")) .. V .. row[1])
  end
end

-- Print lesson number i of all() and mark it read.
function ataxiaTutorial.show(i)
  local list = ataxiaTutorial.all()
  local e = list[i]
  if not e then return false end
  local l, c = e.lesson, e.chapter
  cecho("\n")
  bar()
  cecho("\n  " .. HL .. c.title .. "  " .. W .. e.n .. "/" .. #c.lessons .. "  " .. l.title)
  bar()
  for _, t in ipairs(l.text or {}) do para(t); cecho("\n") end
  if l.warn then
    for _, t in ipairs(l.warn) do para(t, "<orange_red>") end
    cecho("\n")
  end
  if l.steps then
    cecho("\n  " .. HL .. "Do this now")
    for n, s in ipairs(l.steps) do commandRow(s, n) end
    cecho("\n")
  end
  if l.cmds then
    cecho("\n  " .. HL .. "Commands to know")
    for _, s in ipairs(l.cmds) do commandRow(s) end
    cecho("\n")
  end
  if l.check then
    cecho("\n  " .. HL .. "Where you are")
    checkRows(l)
    cecho("\n")
  end
  bar()
  cecho("\n")
  if i > 1 then link("back", "back") end
  if i < #list then link("next: " .. list[i + 1].lesson.title, "next") end
  link("again", "again", "print this page again (the [done] rows are read again)")
  link("menu", "")
  cecho("\n")
  local s = state()
  s.seen[l.id] = ataxiaTutorial.fingerprint(l)
  s.at = l.id
  save()
  return true
end

function ataxiaTutorial.menu()
  local p = ataxiaTutorial.progress()
  cecho("\n")
  bar()
  cecho("\n  " .. HL .. "The Book of Leviticus: tutorial  " .. W .. p.read .. "/" .. p.total .. " lessons read"
    .. (p.changed > 0 and (Y .. "  " .. p.changed .. " changed since you read it") or ""))
  bar()
  for _, c in ipairs(ataxiaTutorial.chapters) do
    cecho("\n  ")
    cechoLink(G .. "atut " .. c.key, string.format("ataxiaTutorial.dispatch(%q)", c.key), c.blurb, true)
    cecho(string.rep(" ", math.max(1, 14 - #c.key)) .. W .. c.title .. D .. "  " .. c.blurb)
    for n, l in ipairs(c.lessons) do
      local st = ataxiaTutorial.status(l)
      local mark = st == "read" and (G .. "x") or st == "changed" and (Y .. "!") or (D .. " ")
      cecho("\n      " .. D .. "[" .. mark .. D .. "] ")
      cechoLink((st == "read" and D or V) .. n .. "  " .. l.title,
        string.format("ataxiaTutorial.dispatch(%q)", c.key .. " " .. n), "atut " .. c.key .. " " .. n, true)
    end
  end
  cecho("\n\n  " .. D .. "Type " .. G .. "atut next" .. D .. ", " .. G .. "atut back" .. D .. ", "
    .. G .. "atut [chapter] [number]" .. D .. " or " .. G .. "atut sheet [chapter]" .. D .. " (only the commands).")
  cecho("\n  " .. D .. "Green text is a link. A command that you click goes to the command line; nothing is sent for you.")
  cecho("\n  " .. D .. "Reminder: " .. V .. (state().off and "off" or ("every " .. ataxiaTutorial.every() .. " days, when a lesson is unread or changed"))
    .. D .. "  (" .. G .. "atut remind [20-30]|on|off" .. D .. ")")
  bar()
  cecho("\n")
  if p.first then link("start: " .. p.first.lesson.title, "start") end
  cecho("\n")
end

-- Only the commands: one chapter, or all of them.
function ataxiaTutorial.sheet(key)
  local any = false
  for _, c in ipairs(ataxiaTutorial.chapters) do
    if not key or c.key == key then
      any = true
      cecho("\n")
      bar()
      cecho("\n  " .. HL .. c.title .. W .. "  command sheet")
      bar()
      for _, l in ipairs(c.lessons) do
        local shown = {}
        for _, part in ipairs({ l.steps or {}, l.cmds or {} }) do
          for _, s in ipairs(part) do
            if not shown[s[1]] then
              if next(shown) == nil then cecho("\n  " .. W .. l.title) end
              shown[s[1]] = true
              commandRow(s)
            end
          end
        end
      end
      cecho("\n")
    end
  end
  return any
end

-- ---------------------------------------------------------------------------------------------
-- The offer
-- ---------------------------------------------------------------------------------------------

-- Is an offer due? Returns false and the reason, or true.
function ataxiaTutorial.due(t)
  local s = state()
  if s.off then return false, "off" end
  if #ataxiaTutorial.chapters == 0 then return false, "no lessons" end
  local p = ataxiaTutorial.progress()
  if p.unread + p.changed == 0 then return false, "everything is read" end
  if not s.offered then return true end
  local left = s.offered + ataxiaTutorial.every() * DAY - (t or now())
  if left > 0 then return false, "not yet" end
  return true
end

-- A hunt, a tower run or a fight is no moment for three rows of text.
local function busy()
  if ataxiaBasher and (ataxiaBasher.enabled or ataxiaBasher.inMnemosyne) then return true end
  return ataxiaDanger ~= nil and ataxiaDanger.attackers ~= nil and #ataxiaDanger.attackers(60) > 0
end

function ataxiaTutorial.offer()
  local s = state()
  local p = ataxiaTutorial.progress()
  local first = p.read + p.changed == 0
  if first then
    ataxiaEcho("New here? There is a walkthrough of this package: setup, hunting, the Mnemosyne, group fights and duels.")
  else
    local names = {}
    for _, e in ipairs(ataxiaTutorial.all()) do
      if ataxiaTutorial.status(e.lesson) ~= "read" and #names < 3 then names[#names + 1] = e.lesson.title end
    end
    ataxiaEcho("The tutorial: " .. W .. p.read .. "/" .. p.total .. V .. " lessons read, "
      .. W .. p.changed .. V .. " changed since. Open: " .. W .. table.concat(names, V .. ", " .. W) .. V .. ".")
  end
  cecho("\n     ")
  link(first and "start" or "continue", "start")
  link("in " .. ataxiaTutorial.every() .. " days", "later")
  link("never again", "never")
  cecho("\n       " .. D .. "or type " .. G .. "atut start" .. D .. ", " .. G .. "atut later" .. D .. ", "
    .. G .. "atut never" .. D .. ". Nothing happens if you ignore this.\n")
  s.offered = now()
  save()
end

-- One pending look at a time, so a login that fires several events makes one offer.
function ataxiaTutorial.schedule(delay)
  if ataxiaTemp.tutorialTimer then killTimer(ataxiaTemp.tutorialTimer) end
  ataxiaTemp.tutorialTimer = tempTimer(delay or OFFER_DELAY, function()
    ataxiaTemp.tutorialTimer = nil
    ataxiaTutorial.tick()
  end)
end

-- `atinstall` just ran (003_Install_System): offer again after its scans, also when an offer was made before.
-- A player who said "never" is not asked.
function ataxiaTutorial.installed()
  state().offered = nil
  ataxiaTutorial.schedule(30)
end

function ataxiaTutorial.tick()
  if not (ataxia.loaded and gmcp and gmcp.Char and gmcp.Char.Name) then return false, "not logged in" end
  local due, why = ataxiaTutorial.due()
  if not due then return false, why end
  if busy() then
    ataxiaTutorial.schedule(OFFER_RETRY)
    return false, "busy"
  end
  ataxiaTutorial.offer()
  return true
end

-- ---------------------------------------------------------------------------------------------
-- The command
-- ---------------------------------------------------------------------------------------------
function ataxiaTutorial.dispatch(args)
  args = (args or ""):lower():match("^%s*(.-)%s*$")
  local cmd, rest = args:match("^(%S*)%s*(.*)$")
  local s = state()

  if cmd == "" or cmd == "menu" or cmd == "list" then
    ataxiaTutorial.menu()
  elseif cmd == "start" or cmd == "continue" then
    local p = ataxiaTutorial.progress()
    ataxiaTutorial.show(p.first and position(p.first.lesson.id) or 1)
  elseif cmd == "next" or cmd == "back" or cmd == "again" then
    local at = s.at and position(s.at)
    if not at then
      ataxiaTutorial.show(1)
    elseif not ataxiaTutorial.show(at + (cmd == "next" and 1 or cmd == "back" and -1 or 0)) then
      ataxiaEcho(cmd == "next" and ("That was the last lesson. " .. G .. "atut" .. V .. " shows the menu.")
        or "This is the first lesson.")
    end
  elseif cmd == "sheet" then
    if not ataxiaTutorial.sheet(rest ~= "" and rest or nil) then
      ataxiaEcho("No chapter named " .. W .. rest .. V .. ". " .. G .. "atut" .. V .. " lists them.")
    end
  elseif cmd == "later" then
    s.off, s.offered = nil, now()
    save()
    ataxiaEcho("The tutorial asks again in " .. W .. ataxiaTutorial.every() .. V .. " days. " .. G .. "atut" .. V .. " opens it at any time.")
  elseif cmd == "never" then
    s.off = true
    save()
    ataxiaEcho("The tutorial does not ask again. " .. G .. "atut" .. V .. " opens it at any time; " .. G .. "atut remind on" .. V .. " brings the question back.")
  elseif cmd == "remind" then
    local n = tonumber(rest)
    if rest == "off" then
      ataxiaTutorial.dispatch("never")
      return
    elseif rest == "on" then
      s.off = nil
    elseif n and n >= EVERY_MIN and n <= EVERY_MAX then
      s.off, s.every = nil, math.floor(n)
    elseif rest ~= "" then
      ataxiaEcho("Give a number of days from " .. EVERY_MIN .. " to " .. EVERY_MAX .. ", or on, or off.")
      return
    end
    save()
    ataxiaEcho("Tutorial reminder: " .. W .. (s.off and "off" or ("every " .. ataxiaTutorial.every() .. " days")) .. V
      .. ", and only when a lesson is unread or changed.")
  elseif ataxiaTutorial.byKey[cmd] then
    local n = tonumber(rest) or 1
    local l = ataxiaTutorial.byKey[cmd].lessons[n]
    if l then
      ataxiaTutorial.show(position(l.id))
    else
      ataxiaEcho("Chapter " .. W .. cmd .. V .. " has " .. #ataxiaTutorial.byKey[cmd].lessons .. " lessons.")
    end
  else
    ataxiaEcho("The tutorial has no " .. W .. cmd .. V .. ". " .. G .. "atut" .. V .. " shows the menu.")
  end
end

-- ---------------------------------------------------------------------------------------------
-- When to look: at each login (gmcp.Char.Name comes at login and at reconnect), and when the settings are
-- loaded while the player is already in the game (an install or a SYSUPDATE).
-- ---------------------------------------------------------------------------------------------
if ataxiaTemp.tutorialLoginHandler then killAnonymousEventHandler(ataxiaTemp.tutorialLoginHandler) end
if ataxiaTemp.tutorialLoadHandler then killAnonymousEventHandler(ataxiaTemp.tutorialLoadHandler) end
ataxiaTemp.tutorialLoginHandler = registerAnonymousEventHandler("gmcp.Char.Name", function() ataxiaTutorial.schedule() end)
ataxiaTemp.tutorialLoadHandler = registerAnonymousEventHandler("ataxia system loaded", function() ataxiaTutorial.schedule() end)
