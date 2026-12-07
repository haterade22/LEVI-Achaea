-- test_style_module.lua -- the style module (misc_scripts/047_Style.lua), stage 1 of docs/plans/ui-look-migration.md.
-- The real 007 colour table, the real 047 module and the real root inline script of _groups.yaml (the text of its
-- ataxiaEcho is cut out of the YAML and unescaped here) run. Every global this file changes is restored at the end.

local before = {}
for k, v in pairs(_G) do before[k] = v end

local MISC = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/"
local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end

local out
local function load047()
  color_table = nil
  ataxiagui = nil
  leviEcho, leviDebug, leviStatusHeader, leviHighlight = nil, nil, nil, nil
  dofile(MISC .. "007_Custom_Colour_Table.lua")
  dofile(MISC .. "047_Style.lua")
end

-- The two echo functions of the root inline script, as Lua source: the YAML string is double-quoted, so undo
-- its line folding (backslash, newline, spaces, backslash, char) and its escapes.
local function rootEchoSource()
  local y = read("src_new/scripts/_groups.yaml")
  local from = y:find("function ataxia_Echo(text)", 1, true)
  local tail = "\\nend\\n\\n\\n\""
  local to = select(2, y:find(tail, from, true))
  local raw = y:sub(from, to - #tail + #"\\nend")
  raw = raw:gsub("\\\r?\n%s*\\ ", " "):gsub("\\\r?\n%s*", "")
  raw = raw:gsub("\\(.)", function(c)
    if c == "n" then return "\n" elseif c == "t" then return "\t" end
    return c
  end)
  return raw
end

local function strip(s) return (s:gsub("<[%w_]+>", "")) end

local ok, err = pcall(function()

describe("the prefix and the echo", function()
  local saved = cecho
  local function reset() out = {}; cecho = function(s) out[#out + 1] = s end; load047() end

  it("leviEcho with no tag prints the one prefix, the same visible text as the old (LEVI): line", function()
    reset()
    leviEcho(nil, "x")
    expect(#out).toBe(1)
    expect(out[1]).toBe("\n<cadet_blue>(<orchid>LEVI<cadet_blue>):<reset> <NavajoWhite>x")
    expect(strip(out[1])).toBe("\n(LEVI): x")
  end)

  it("a tag follows the prefix; a debug line has :debug and a grey body", function()
    reset()
    leviEcho("mnem", "x")
    expect(strip(out[1])).toBe("\n(LEVI): [mnem] x")
    leviDebug("swarm", "t")
    expect(strip(out[2])).toBe("\n(LEVI): [swarm:debug] t")
    expect(out[2]:sub(-#"<grey>t")).toBe("<grey>t")
    leviDebug(nil, "u")
    expect(strip(out[3])).toBe("\n(LEVI): [debug] u")
    leviDebug("x", "v")
    expect(strip(out[4])).toBe("\n(LEVI): [x:debug] v")
  end)

  it("leviStatusHeader prints the prefix, STATUS and a grey rule", function()
    reset()
    leviStatusHeader("setup", "The Book", 10)
    expect(#out).toBe(2)
    expect(strip(out[1])).toBe("\n(LEVI): [setup] STATUS -- The Book")
    expect(out[2]).toBe("\n<grey>----------<reset>")
  end)

  it("leviStatusHeader with no description prints no ' -- ' part", function()
    reset()
    leviStatusHeader("setup", nil, 10)
    expect(strip(out[1])).toBe("\n(LEVI): [setup] STATUS")
    leviStatusHeader("setup", 5, 10)
    expect(strip(out[3])).toBe("\n(LEVI): [setup] STATUS -- 5")
  end)

  it("ataxiaEcho and ataxia_Echo of the root script delegate to leviEcho, with no tag", function()
    reset()
    local src = rootEchoSource()
    local saveE, saveE2 = ataxiaEcho, ataxia_Echo
    local f = assert(loadstring(src, "=root"))
    f()
    ataxiaEcho("hello")
    ataxia_Echo("again")
    ataxiaEcho, ataxia_Echo = saveE, saveE2
    expect(out[1]).toBe("\n<cadet_blue>(<orchid>LEVI<cadet_blue>):<reset> <NavajoWhite>hello")
    expect(out[2]).toBe("\n<cadet_blue>(<orchid>LEVI<cadet_blue>):<reset> <NavajoWhite>again")
  end)

  it("without leviEcho ataxiaEcho prints the plain fallback and does not error", function()
    reset()
    leviEcho = nil
    local saveE, saveE2 = ataxiaEcho, ataxia_Echo
    assert(loadstring(rootEchoSource(), "=root"))()
    ataxiaEcho("hello")
    ataxiaEcho, ataxia_Echo = saveE, saveE2
    expect(out[1]).toBe("\n(LEVI): hello")
  end)

  cecho = saved
end)

describe("every colour name exists in the colour table and none is orange", function()
  load047()
  local S = ataxiagui.style
  local names = {}
  local function add(where, n) names[#names + 1] = { where = where, name = n } end
  for k, v in pairs(S.TEXT) do add("TEXT." .. k, v) end
  for k, v in pairs(S.STATE) do add("STATE." .. k, v) end
  for k, v in pairs(S.HUD) do if type(v) == "string" then add("HUD." .. k, v) end end
  for k, v in pairs(S.HL) do add("HL." .. k, v.colour) end
  for k, v in pairs(S.BASHTAG) do add("BASHTAG." .. k, v) end
  for k, v in pairs(S.ROLE) do if v.echo then add("ROLE." .. k, v.echo) end end
  for k, v in pairs(S.DAMAGE) do add("DAMAGE." .. k, v) end

  it("each name is in color_table", function()
    expect(#names > 40).toBeTrue()
    for _, n in ipairs(names) do
      if color_table[n.name] == nil then error(n.where .. " uses " .. n.name .. ", which color_table lacks") end
    end
  end)

  it("no name is of the orange family", function()
    for _, n in ipairs(names) do
      if n.name:lower():find("orange", 1, true) then error(n.where .. " uses " .. n.name) end
    end
  end)
end)

describe("the damage-type table of section 12", function()
  load047()
  local S = ataxiagui.style
  it("holds the boon window's eight types and the Limb Counter's extra types", function()
    local want = { physical = "light_grey", magical = "medium_orchid", fire = "firebrick", cold = "light_blue",
      poison = "lime_green", asphyxiation = "dim_grey", electric = "yellow", psychic = "medium_purple",
      cutting = "light_grey", blunt = "light_grey", unblockable = "white", shifting = "aquamarine",
      excorable = "khaki", raw = "rosy_brown" }
    local n = 0
    for k, v in pairs(S.DAMAGE) do n = n + 1; expect(want[k]).toBe(v) end
    expect(n).toBe(14)
  end)
end)

describe("the Vitals table and the framed-table colours (sections 4 and 12)", function()
  load047()
  local S = ataxiagui.style
  local function same(a, b) expect(a[1]).toBe(b[1]); expect(a[2]).toBe(b[2]); expect(a[3]).toBe(b[3]) end
  it("HP red, MP blue, WP purple, EP gold, as rgb triples", function()
    same(S.VITAL.HP, {200, 50, 50})
    same(S.VITAL.MP, {50, 110, 230})
    same(S.VITAL.WP, {150, 80, 220})
    same(S.VITAL.EP, {215, 170, 40})
  end)
  it("Rage orange and XP cyan", function()
    same(S.RAGE, {235, 125, 55})
    same(S.XP, {95, 200, 235})
  end)
  it("the framed table: head, body and edge", function()
    same(S.PANEL.head, {38, 38, 52})
    same(S.PANEL.body, {16, 16, 22})
    same(S.PANEL.edge, {70, 70, 95})
  end)
end)

describe("text builders", function()
  load047()
  local S = ataxiagui.style

  it("stateWord", function()
    expect(S.stateWord("ON")).toBe("<green>ON<reset>")
    expect(S.stateWord("missing")).toBe("<indian_red>MISSING<reset>")
    expect(S.stateWord("WAIT")).toBe("<goldenrod>WAIT<reset>")
    expect(S.stateWord("Magi")).toBe("<white>Magi<reset>")
  end)

  it("bool, cmd, value, rule, section", function()
    expect(S.bool(true)).toBe("<green>ON<reset>")
    expect(S.bool(false)).toBe("<grey>OFF<reset>")
    expect(S.cmd("aconfig")).toBe("<cyan>aconfig<reset>")
    expect(S.value(5)).toBe("<white>5<reset>")
    expect(S.rule()).toBe("<grey>" .. string.rep("-", 56) .. "<reset>")
    expect(S.rule(3)).toBe("<grey>---<reset>")
    expect(S.section("class")).toBe("<grey>CLASS<reset>")
  end)

  it("row: a state word, a boolean, a plain value, a hint and a command, a long label", function()
    expect(S.row("curingset", "MISSING", nil, "aconfig curingset magi")).toBe(
      "  <grey>curingset        <indian_red>MISSING<reset> <grey>(<cyan>aconfig curingset magi<grey>)<reset>")
    expect(S.row("offense", true)).toBe("  <grey>offense          <green>ON<reset>")
    expect(S.row("class", "Magi")).toBe("  <grey>class            <white>Magi<reset>")
    expect(S.row("offense", "on")).toBe("  <grey>offense          <green>ON<reset>")
    expect(S.row("x", 4, "a hint")).toBe("  <grey>x                <white>4<reset> <grey>(a hint)<reset>")
    expect(S.row("a very long label here", "OFF")).toBe("  <grey>a very long label here <grey>OFF<reset>")
    expect(S.row("ab", "Magi", nil, nil, 5)).toBe("  <grey>ab   <white>Magi<reset>")
  end)

  it("belief", function()
    expect(S.belief("LOCK", 0.2, 0.3)).toBe("")
    expect(S.belief("LOCK", 0.95, 0.3)).toBe("<green>LOCK<reset>")
    expect(S.belief("LOCK", 0.6, 0.3)).toBe("<gold>LOCK?<reset>")
  end)
end)

describe("hudBar", function()
  load047()
  local S = ataxiagui.style
  local function count(s, pat) local n = 0; for _ in s:gmatch(pat) do n = n + 1 end; return n end
  local GREEN = "<0,0,0:0,255,0> "
  local MID = "<0,0,0:218,165,32> "
  local LOW = "<0,0,0:205,92,92> "
  local WHITE = "<0,0,0:255,255,255> "
  local EMPTY = "<0,0,0:48,48,48> "

  it("100 is ten high cells and no LOW", function()
    local s = S.hudBar("HP", 100)
    expect(count(s, "<0,0,0:0,255,0> ")).toBe(10)
    expect(count(s, "<0,0,0:48,48,48> ")).toBe(0)
    expect(s:find("LOW", 1, true)).toBeNil()
    expect(s:sub(-3)).toBe("<r>")
  end)
  it("55 is six mid cells and four empty", function()
    local s = S.hudBar("HP", 55)
    expect(count(s, MID)).toBe(6)
    expect(count(s, EMPTY)).toBe(4)
    expect(s:find("LOW", 1, true)).toBeNil()
    expect(s:find("55%", 1, true) ~= nil).toBeTrue()
  end)
  it("20 is two low cells and LOW", function()
    local s = S.hudBar("HP", 20)
    expect(count(s, LOW)).toBe(2)
    expect(s:find("LOW", 1, true) ~= nil).toBeTrue()
  end)
  it("0 has no filled cell", function()
    local s = S.hudBar("HP", 0)
    expect(count(s, EMPTY)).toBe(10)
    expect(count(s, LOW)).toBe(0)
  end)
  it("a target bar is white, one cell at 3%, and has no LOW", function()
    local s = S.hudBar("Mob", 3, { target = true })
    expect(count(s, WHITE)).toBe(1)
    expect(s:find("LOW", 1, true)).toBeNil()
  end)
  it("140 clamps to 100 and -5 to 0", function()
    local hi, lo = S.hudBar("HP", 140), S.hudBar("HP", -5)
    expect(count(hi, GREEN)).toBe(10)
    expect(hi:find("100%", 1, true) ~= nil).toBeTrue()
    expect(count(lo, EMPTY)).toBe(10)
    expect(lo:find("0%", 1, true) ~= nil).toBeTrue()
  end)
  it("the label is padded to 4", function()
    expect(S.hudBar("HP", 100):find("HP  <r> ", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("stylesheets", function()
  load047()
  local S = ataxiagui.style

  it("a cell has the form of 006 STYLE", function()
    expect(S.cellStyle("safe")).toBe("background-color: rgba(0,90,110,255); border: 2px solid #00e5ff; qproperty-alignment: AlignCenter; color: #ffffff; font-size: 7pt; font-weight: bold;")
    expect(S.cellStyle("plain")).toBe("background-color: rgba(70,70,70,255); border: 1px solid #303030; qproperty-alignment: AlignCenter; color: #bbbbbb; font-size: 7pt;")
    expect(S.cellStyle("new")).toBe("background-color: rgba(80,30,110,255); border: 2px solid #c080ff; qproperty-alignment: AlignCenter; color: #ffffff; font-size: 7pt;")
    expect(S.cellStyle("slot")).toBe("background-color: rgba(45,45,45,120); border: 1px solid #2b2b2b;")
    expect(S.cellStyle("none")).toBe("background-color: rgba(0,0,0,0); border: 0px;")
  end)

  it("a button has the form of 006 BUTTON", function()
    expect(S.buttonStyle("danger")).toBe("QLabel{ background-color: rgba(110,20,20,255); border: 1px solid #ff6060; border-radius: 3px; color: #ffffff; font-size: 8pt; font-weight: bold; qproperty-alignment: AlignCenter; } QLabel::hover{ background-color: rgba(150,30,30,255); }")
    expect(S.buttonStyle("danger", true)).toBe("QLabel{ background-color: rgba(220,40,40,255); border: 2px solid #ffffff; border-radius: 3px; color: #ffffff; font-size: 8pt; font-weight: bold; qproperty-alignment: AlignCenter; }")
    expect(S.buttonStyle("caution", true)).toBe("QLabel{ background-color: rgba(220,150,0,255); border: 2px solid #ffffff; border-radius: 3px; color: #000000; font-size: 8pt; font-weight: bold; qproperty-alignment: AlignCenter; }")
  end)

  it("every cell and button string equals the model window's own STYLE and BUTTON entry", function()
    -- 006 keeps STYLE and BUTTON local, so read its text. Stage 2 moves 006 onto the module; then this
    -- test still holds the module to the look the maintainer praised.
    local src = read("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/006_Ripple_Map_Window.lua")
    local function block(name)
      local from = assert(src:find("local " .. name .. " = {", 1, true), name)
      local to = assert(src:find("\n}", from, true), name)
      local t = {}
      for k, v in src:sub(from, to):gmatch('\n%s*([%w_]+)%s*=%s*"(.-)",') do t[k] = v end
      return t
    end
    local STYLE, BUTTON = block("STYLE"), block("BUTTON")
    local cells = { safe = "safe", new = "new", here = "current", open = "unexplored", hazard = "lava",
      plain = "room", slot = "placeholder", none = "empty" }
    local n = 0
    for role, key in pairs(cells) do
      expect(STYLE[key] ~= nil).toBeTrue()
      expect(S.cellStyle(role)).toBe(STYLE[key])
      n = n + 1
    end
    expect(n).toBe(8)
    expect(S.buttonStyle("danger")).toBe(BUTTON.escape)
    expect(S.buttonStyle("danger", true)).toBe(BUTTON.escapeOn)
    expect(S.buttonStyle("caution")).toBe(BUTTON.hitrun)
    expect(S.buttonStyle("caution", true)).toBe(BUTTON.hitrunOn)
  end)

  it("the chrome strings are those of the model window", function()
    local src = read("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/006_Ripple_Map_Window.lua")
    expect(src:find(S.CHROME.adjLabelstyle, 1, true) ~= nil).toBeTrue()
    expect(src:find(S.CHROME.lockStyle, 1, true) ~= nil).toBeTrue()
    expect(src:find(S.CHROME.titleStyle, 1, true) ~= nil).toBeTrue()
  end)

  it("tabs: idle has a hover rule, open has the green bottom border, unread the violet border", function()
    local idle, open, unread = S.tabStyle("idle"), S.tabStyle("open"), S.tabStyle("unread")
    expect(idle:find("QLabel::hover{ background-color: rgba(50,50,50,255); }", 1, true) ~= nil).toBeTrue()
    expect(idle:find("rgba(30,30,30,255)", 1, true) ~= nil).toBeTrue()
    expect(open:find("border-bottom: 2px solid #33ff33", 1, true) ~= nil).toBeTrue()
    expect(open:find("font-weight: bold", 1, true) ~= nil).toBeTrue()
    expect(open:find("QLabel::hover", 1, true)).toBeNil()
    expect(unread:find("border: 1px solid #c080ff", 1, true) ~= nil).toBeTrue()
    expect(idle:find("border-top-left-radius: 3px", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("leviHighlight", function()
  load047()
  local calls
  local saved = { selectCurrentLine = selectCurrentLine, selectString = selectString, fg = fg, setBold = setBold,
                  deselect = deselect, resetFormat = resetFormat }
  local function mock()
    calls = {}
    selectCurrentLine = function() calls[#calls + 1] = "line" end
    selectString = function(t, n) calls[#calls + 1] = "str:" .. t .. ":" .. n; return 0 end
    fg = function(c) calls[#calls + 1] = "fg:" .. c end
    setBold = function(b) calls[#calls + 1] = "bold:" .. tostring(b) end
    deselect = function() calls[#calls + 1] = "deselect" end
    resetFormat = function() calls[#calls + 1] = "reset" end
  end
  local function restore() for k, v in pairs(saved) do _G[k] = v end end

  it("landed is chartreuse and bold; info is NavajoWhite and not bold", function()
    mock()
    local r = pcall(function()
      expect(leviHighlight("landed")).toBeTrue()
      expect(table.concat(calls, ",")).toBe("line,fg:chartreuse,bold:true,deselect,reset")
      calls = {}
      expect(leviHighlight("info")).toBeTrue()
      expect(table.concat(calls, ",")).toBe("line,fg:NavajoWhite,deselect,reset")
    end)
    restore()
    assert(r)
  end)

  it("the text form selects that text", function()
    mock()
    local r = pcall(function()
      leviHighlight("danger", "Firestorm")
      expect(table.concat(calls, ",")).toBe("str:Firestorm:1,fg:red,deselect,reset")
    end)
    restore()
    assert(r)
  end)

  it("text that is not in the line returns false and a reason, and sets no format", function()
    mock()
    selectString = function(t, n) calls[#calls + 1] = "str:" .. t .. ":" .. n; return -1 end
    local ok2, why
    local r = pcall(function()
      ok2, why = leviHighlight("danger", "Firestorm")
      expect(table.concat(calls, ",")).toBe("str:Firestorm:1")
    end)
    restore()
    assert(r)
    expect(ok2).toBe(false)
    expect(why).toBe("text not in the line: Firestorm")
  end)

  it("an unknown family returns false and a reason, and touches nothing", function()
    mock()
    local ok2, why
    local r = pcall(function()
      ok2, why = leviHighlight("rainbow")
      expect(#calls).toBe(0)
    end)
    restore()
    assert(r)
    expect(ok2).toBe(false)
    expect(why).toBe("unknown highlight family rainbow")
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
