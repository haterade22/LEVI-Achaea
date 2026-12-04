--- test_decision_log_echoes.lua -- the echo tap of the decision log (misc_scripts/034, 2026-12-04).
-- The maintainer: "implement all of those callouts/echos" into the wade analysis. Every echo our code
-- prints in the MAIN window is an E row of the decision file, with its time; a repeat is an e row.
--
-- Loads the REAL 034 over mocked cecho/decho/hecho/echo (they record what reaches the window) and a
-- mocked io.open (nothing reaches the disk). Pins: the tags of each echo kind, non-ASCII, the line
-- split and its 20-row cap, the 240 cut, the repeat run and its e row, a nested call recorded once,
-- another window not recorded, the log's own main-window lines not recorded, the setting, a reload
-- that never wraps a wrapper, every return value passed through, and a fault in the record that does
-- not stop the echo. One shared Lua state: every global this file creates or replaces is restored.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realIo = io

local LOG = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/034_Decision_Log.lua"

local clock = 1764345600.25
local timers, files, shown = {}, {}, {}
getEpoch = function() return clock end
tempTimer = function(d, fn) timers[#timers + 1] = { d = d, fn = fn, live = true }; return #timers end
killTimer = function(id) if timers[id] then timers[id].live = false end end
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end
getMudletHomeDir = function() return "/home/levi" end
-- The window: each mock keeps what it was given (kind, window, text).
local function window(kind)
  return function(a, b)
    shown[#shown + 1] = { kind = kind, a = a, b = b }
  end
end
cecho, decho, hecho, echo = window("cecho"), window("decho"), window("hecho"), window("echo")
ataxiaEcho = function(m) cecho("\n<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <NavajoWhite>" .. tostring(m)) end
ataxiaVersion = "test"
lfs = nil
ataxia_saveSettings = function() end
io = setmetatable({
  open = function(path)
    files[path] = files[path] or ""
    return { write = function(_, data) files[path] = files[path] .. data end, close = function() end }
  end,
}, { __index = realIo })
ataxia = { settings = {}, vitals = {}, defences = {}, afflictions = {}, denizensHere = {} }
ataxiaTemp = {}
ataxiagui = nil
gmcp = { Char = { Status = { class = "Magi" }, Vitals = {} }, Room = { Info = { num = 1 } } }

local MOCK_CECHO = cecho
local okLoad, errLoad = pcall(dofile, LOG)
local W = ataxiaWhy

local function fire(d)
  for _, t in ipairs(timers) do
    if t.live and (d == nil or t.d == d) then
      t.live = false
      t.fn()
    end
  end
end
local function fileText()
  local all = {}
  for _, data in pairs(files) do all[#all + 1] = data end
  return table.concat(all)
end
-- The text of each row of `kind` ("E", "e", "D"), in file order.
local function rows(kind)
  W.flush()
  local out = {}
  for line in fileText():gmatch("[^\n]+") do
    local k, rest = line:match("^%d%d:%d%d:%d%d%.%d%d%d (%S+) (.*)$")
    if k == kind then out[#out + 1] = rest end
  end
  return out
end
local function fresh()
  clock = 1764345600.25
  timers, files, shown = {}, {}, {}
  ataxiaTemp = {}
  ataxia.settings = {}
  return W.state()
end

local ok, err = pcall(function()
if not okLoad then error("034 failed to load: " .. tostring(errLoad), 0) end

describe("echo tap: the text of an E row", function()
  it("cecho: <name>, <r,g,b>, <:r,g,b>, <b> and </b> are removed", function()
    fresh()
    cecho("<red>Hello <255,0,0>world<:0,0,0> <b>bold</b><reset>")
    expect(rows("E")[1]).toBe("Hello world bold")
    expect(shown[1].a).toBe("<red>Hello <255,0,0>world<:0,0,0> <b>bold</b><reset>") -- the window got it unchanged
  end)

  it("decho: <r,g,b:r,g,b>, <r> and <b> are removed, a colour name is plain text", function()
    fresh()
    decho("<255,0,0:0,0,0>Red<r> <b>x</b> <red>stays")
    expect(rows("E")[1]).toBe("Red x <red>stays")
  end)

  it("hecho: #RRGGBB, #RRGGBB,RRGGBB, |cRRGGBB, |r, #r and #b/#/b are removed", function()
    fresh()
    hecho("#ff0000Red#r |c00ff00Green|r #ff0000,0000ffBoth#r #bB#/b")
    expect(rows("E")[1]).toBe("Red Green Both B")
  end)

  it("echo reads no tags: the text stays as written", function()
    fresh()
    echo("hold <- not kiting <red>")
    expect(rows("E")[1]).toBe("hold <- not kiting <red>")
  end)

  it("ataxiaEcho's line (cecho with a leading line break) is one trimmed row", function()
    fresh()
    ataxiaEcho("[CURE] 3 afflictions: cast bloodboil")
    local e = rows("E")
    expect(#e).toBe(1)
    expect(e[1]).toBe("(LEVI): [CURE] 3 afflictions: cast bloodboil")
  end)

  it("each non-ASCII byte is '?'", function()
    fresh()
    echo("caf\195\169 \226\128\148 x")
    expect(rows("E")[1]).toBe("caf?? ??? x")
  end)

  it("each non-empty line is its own row; 20 rows, then '(<n> more lines)'", function()
    fresh()
    local lines = {}
    for i = 1, 25 do lines[#lines + 1] = "line " .. i; lines[#lines + 1] = "   " end
    echo(table.concat(lines, "\n"))
    local e = rows("E")
    expect(#e).toBe(21)
    expect(e[1]).toBe("line 1")
    expect(e[20]).toBe("line 20")
    expect(e[21]).toBe("(5 more lines)")
  end)

  it("a text over 240 characters is cut to 240, ending in '...'", function()
    fresh()
    echo(string.rep("a", 300))
    local e = rows("E")[1]
    expect(#e).toBe(240)
    expect(e).toBe(string.rep("a", 237) .. "...")
  end)

  it("an empty echo (line breaks, tags, blanks) writes nothing", function()
    fresh()
    cecho("\n<red><reset>\n  \n")
    echo("")
    expect(#rows("E")).toBe(0)
  end)
end)

describe("echo tap: the repeat run", function()
  it("the same text within repeatGap is counted; the next text writes 'e x3 2.5s' first", function()
    fresh()
    echo("same"); clock = clock + 1
    echo("same"); clock = clock + 1.5
    echo("same"); clock = clock + 1
    echo("other")
    expect(#rows("E")).toBe(2)
    expect(rows("e")[1]).toBe("x3 2.5s")
    local order = {}
    for line in fileText():gmatch("[^\n]+") do
      local k, rest = line:match("^%d%d:%d%d:%d%d%.%d%d%d (%S+) (.*)$")
      if k then order[#order + 1] = k .. " " .. rest end
    end
    expect(order[1]).toBe("E same")
    expect(order[2]).toBe("e x3 2.5s")
    expect(order[3]).toBe("E other")
    expect(W.state().echoRepeats).toBe(2)
  end)

  it("the e row is stamped at the last occurrence", function()
    fresh()
    echo("same"); clock = clock + 2.5
    echo("same")
    local last = os.date("%H:%M:%S", math.floor(clock)) .. string.format(".%03d", 750)
    echo("other")
    W.flush()
    expect(fileText():find(last .. " e x2 2.5s", 1, true) ~= nil).toBeTrue()
  end)

  it("a twin older than repeatGap is a new E row and a run of 1 writes no e row", function()
    fresh()
    echo("same"); clock = clock + 11
    echo("same")
    W.flush(true)
    expect(#rows("E")).toBe(2)
    expect(#rows("e")).toBe(0)
  end)

  it("the flush clock ends a run older than repeatGap, not a younger one; a final flush ends it", function()
    fresh()
    echo("tick"); clock = clock + 1
    echo("tick")
    fire(W.FLUSH)
    expect(#rows("e")).toBe(0)
    clock = clock + 11
    W.flush()
    expect(rows("e")[1]).toBe("x2 1.0s")
    fresh()
    echo("tick"); clock = clock + 1
    echo("tick")
    W.command("off")
    expect(rows("e")[1]).toBe("x2 1.0s")
  end)
end)

describe("echo tap: what is recorded", function()
  it("a nested call (cecho that calls echo) is recorded once", function()
    fresh()
    local inner = 0
    local nested = function(a, b)
      inner = inner + 1
      echo(b or a) -- the wrapped echo, as Mudlet's Lua cecho calls echo
    end
    cecho = nested
    W.installEchoTap()
    cecho("<red>one call")
    local e = rows("E")
    expect(inner).toBe(1)
    expect(#e).toBe(1)
    expect(e[1]).toBe("one call")
    expect(ataxiaWhyEchoTap.depth).toBe(0)
    cecho = MOCK_CECHO
    W.installEchoTap()
  end)

  it("another window is not recorded; nil and 'main' are the main window", function()
    fresh()
    cecho("Whycenter", "<red>tab line")
    echo("someConsole", "gui line")
    cecho("main", "<red>main named")
    echo(nil, "main nil")
    local e = rows("E")
    expect(#e).toBe(2)
    expect(e[1]).toBe("main named")
    expect(e[2]).toBe("main nil")
    expect(#shown).toBe(4)
  end)

  it("the log's own main-window copy of a record and the why command write no E row", function()
    fresh()
    W.command("main on")
    ataxia_decision("kite", "hold", "not kiting: Prey")
    fire(0)
    W.command("status")
    expect(#shown > 0).toBeTrue()
    expect(#rows("D")).toBe(1)
    expect(#rows("E")).toBe(0)
  end)

  it("why echoes off: no E row, and status says so; why echoes on: rows again", function()
    fresh()
    W.command("echoes off")
    expect(ataxia.settings.why.echoes).toBeFalse()
    echo("hidden")
    expect(#rows("E")).toBe(0)
    shown = {}
    W.command("status")
    local said = false
    for _, s in ipairs(shown) do if tostring(s.a):find("echoes off", 1, true) then said = true end end
    expect(said).toBeTrue()
    W.command("echoes on")
    echo("seen")
    expect(rows("E")[1]).toBe("seen")
  end)

  it("why off and why file off: no E row", function()
    fresh()
    W.command("off")
    echo("a")
    W.command("on")
    W.command("file off")
    echo("b")
    expect(fileText():find(" E ", 1, true)).toBeNil()
  end)

  it("an existing save without the setting records (the default is on)", function()
    fresh()
    ataxia.settings.why = { on = true, file = true }
    echo("old save")
    expect(rows("E")[1]).toBe("old save")
  end)
end)

describe("echo tap: the wrapper", function()
  it("a reload never wraps a wrapper: one call is one E row and one window line", function()
    fresh()
    local first = cecho
    dofile(LOG)
    W = ataxiaWhy
    dofile(LOG)
    W = ataxiaWhy
    expect(cecho ~= first).toBeTrue() -- rebuilt around the stored original
    expect(ataxiaWhyEchoTap.orig.cecho).toBe(MOCK_CECHO)
    shown = {}
    cecho("<red>after reload")
    expect(#shown).toBe(1)
    expect(#rows("E")).toBe(1)
  end)

  it("every return value of the original comes back, nils included", function()
    fresh()
    local saved = echo
    echo = function() return true, nil, 3 end
    W.installEchoTap()
    local n = select("#", echo("x"))
    local a, b, c = echo("x")
    expect(n).toBe(3)
    expect(a).toBeTrue()
    expect(b).toBeNil()
    expect(c).toBe(3)
    echo = saved
    W.installEchoTap()
  end)

  it("a fault in the record does not stop the echo: the window gets it, the log goes off once", function()
    local w = fresh()
    ataxia.settings.why = setmetatable({}, { __index = function() error("boom") end })
    echo("still printed")
    expect(shown[#shown].kind).toBe("echo")
    expect(shown[#shown].a).toBe("still printed")
    expect(w.dead).toBeTrue()
    local faults = 0
    for _, s in ipairs(shown) do if tostring(s.a):find("decision log fault", 1, true) then faults = faults + 1 end end
    expect(faults).toBe(1)
    echo("again")
    expect(shown[#shown].a).toBe("again")
    expect(ataxiaWhyEchoTap.depth).toBe(0)
  end)

  it("an error of the original reaches the caller and the depth comes back to 0", function()
    fresh()
    local saved = echo
    echo = function() error("window gone", 0) end
    W.installEchoTap()
    local okE, errE = pcall(echo, "x")
    expect(okE).toBeFalse()
    expect(errE).toBe("window gone")
    expect(ataxiaWhyEchoTap.depth).toBe(0)
    echo = saved
    W.installEchoTap()
    echo("recorded again")
    expect(rows("E")[2]).toBe("recorded again")
  end)
end)

describe("echo tap: the prompt is not an E row, and E rows have their own budget", function()
  local PROMPT = "src_new/scripts/levi_ataxia/levi/ataxia/012_Prompt_Substitution.lua"
  local saved = {}
  local names = { "selectCurrentLine", "replace", "affed", "color_table", "ataxia_paused", "ataxiaPromptSub",
    "ataxiaPromptTags", "ataxiaPromptColours", "ataxiaPrompt_getColour", "ataxiaPrompt_getTag", "alertnessDisplay",
    "ataxiaNDB_getColour" }
  local function stash()
    for _, k in ipairs(names) do saved[k] = _G[k] end
    saved.starts, saved.contains = string.starts, table.contains
  end
  local function unstash()
    for _, k in ipairs(names) do _G[k] = saved[k] end
    string.starts, table.contains = saved.starts, saved.contains
    ataxia.vitals = {}
  end
  local function loadPrompt()
    selectCurrentLine = function() end
    replace = function() end
    affed = function() return false end
    ataxia_paused = function() return false end
    string.starts = string.starts or function(s, p) return s:sub(1, #p) == p end
    table.contains = table.contains or function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
    color_table = { red = true, white = true, green = true, grey = true, gold = true, cyan = true }
    ataxiaPromptColours = ataxiaPromptColours or {}
    dofile(PROMPT)
    ataxia.vitals = { hp = 4000, mp = 3000, hpp = 100, mpp = 100 }
    ataxia.settings.customprompt = "<grey>12:00 <white>[<green>@health<white>] <white>[<cyan>@percentmana<white>] <gold>|<red>x<white>|<green>y"
  end

  it("the real ataxiaPromptSub paints the prompt in several cechos and none is an E row", function()
    fresh()
    stash()
    loadPrompt()
    local okRun, errRun = pcall(function()
      for _ = 1, 10 do ataxiaPromptSub() end
    end)
    unstash()
    if not okRun then error("prompt run: " .. tostring(errRun), 0) end
    expect(#shown >= 10 * 4).toBeTrue() -- the window got every piece (12 for each prompt)
    expect(#rows("E")).toBe(0)
    expect(W.state().echoPromptSkips).toBe(#shown)
  end)

  it("the same cecho from another function is still an E row", function()
    fresh()
    cecho("<red>not a prompt piece")
    expect(#rows("E")).toBe(1)
  end)

  it("the Magi's 'Target: Burns' piece (magi.offense.promptEcho) is not an E row", function()
    fresh()
    local savedMagi = magi
    magi = { offense = {} }
    magi.offense.promptEcho = function() cecho("Target: Burns 2") end
    magi.offense.promptEcho()
    magi = savedMagi
    expect(#rows("E")).toBe(0)
  end)

  it("a full E budget stops E rows only: a D row still reaches the file", function()
    local w = fresh()
    w.echoDay, w.echoBytes = os.date("%Y-%m-%d", math.floor(clock)), W.ECHO_DAY_CAP - 10
    cecho("<red>this E row does not fit in the budget")
    cecho("<red>and this one neither")
    expect(#rows("E")).toBe(0)
    expect(w.echoDropped).toBe(2)
    local txt = fileText()
    expect(select(2, txt:gsub("the echo budget", ""))).toBe(1) -- the note, once
    -- a D row: a frame that records a decision
    local before = #txt
    W._row(w, "00:00:01.000 D test decision row", clock)
    W.flush()
    local after = fileText()
    expect(after:find("D test decision row", 1, true) ~= nil).toBeTrue()
    expect(w.fileStop).toBeFalse()
  end)

  it("E bytes count against the E budget; a new day resets it", function()
    local w = fresh()
    cecho("<red>one row")
    expect(w.echoBytes > 0).toBeTrue()
    w.echoDay, w.echoBytes = os.date("%Y-%m-%d", math.floor(clock)), W.ECHO_DAY_CAP
    clock = clock + 86400 * 2
    cecho("<red>next day")
    expect(#rows("E") >= 2).toBeTrue()
  end)
end)

end)
if not ok then
  it("decision log echo suite loads", function() error(err, 0) end)
end

-- Restore the shared Lua state.
io = realIo
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
