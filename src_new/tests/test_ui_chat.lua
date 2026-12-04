-- test_ui_chat.lua -- the Chat window look (stage 2 of docs/plans/ui-look-migration.md, package A):
-- the tab label with its unread count, the tab state, the unread change when a line arrives, the click that
-- clears it, and where a Why line goes (the old ataxiagui layout, or the new chat's Why tab).
-- The REAL 007 colour table, 047 style module, 012 chat builder, 001 showChat and 034 decision log run.
-- All test files share ONE Lua state: every global this file adds or replaces is restored at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local beforeStarts, beforeContains = string.starts, table.contains

local SCR = "src_new/scripts/levi_ataxia/levi/"
local ok, err = pcall(function()

color_table = nil
ataxiagui = nil
dofile(SCR .. "ataxia/misc_scripts/007_Custom_Colour_Table.lua")
dofile(SCR .. "ataxia/misc_scripts/047_Style.lua")

zgui = { modules = {} }
ataxia = { settings = { separator = ";" }, chat = nil }
ataxiaTemp = {}
dofile(SCR .. "levi_scripts/build_windows/012_buildChat.lua")

-- A tab label that records what it is told.
local function fakeLabel()
  local l = { sheet = nil, text = nil }
  l.setStyleSheet = function(self, s) self.sheet = s end
  l.echo = function(self, t, colour, fmt) self.text = t; self.colour = colour end
  return l
end

-- A chat window that is "built": the tabs of the live chat, an open tab, no unread.
local function fakeChat(current)
  local C = { window = true, current = current or "All", unread = {} }
  C.tabs = { "All", "City", "House", "Order", "Party", "Clans", "Tells", "Market", "Misc", "Why" }
  for _, t in ipairs(C.tabs) do C[t .. "tab"] = fakeLabel() end
  ataxia.chat = C
  return C
end

describe("chat tabs: the label", function()
  it("a tab with unread lines shows the count after its name", function()
    expect(ataxiagui_chatTabLabel("Party", 3)).toBe("Party 3")
  end)
  it("a tab with no unread lines shows its name only", function()
    expect(ataxiagui_chatTabLabel("Party", 0)).toBe("Party")
    expect(ataxiagui_chatTabLabel("Party", nil)).toBe("Party")
  end)
end)

describe("chat tabs: the state", function()
  it("the open tab is open, whatever its count", function()
    expect(ataxiagui_chatTabState("City", "City", 4)).toBe("open")
  end)
  it("a closed tab with a count is unread; with none it is idle", function()
    expect(ataxiagui_chatTabState("Party", "All", 2)).toBe("unread")
    expect(ataxiagui_chatTabState("Party", "All", 0)).toBe("idle")
    expect(ataxiagui_chatTabState("Party", "All", nil)).toBe("idle")
  end)
  it("All is never unread", function()
    expect(ataxiagui_chatTabState("All", "City", 9)).toBe("idle")
  end)
end)

describe("chat tabs: a line arrives", function()
  it("a closed tab becomes unread: count 1, then 2, label 'Party 2', violet border", function()
    local C = fakeChat("All")
    local a, b = ataxiagui_chatNoteLine("Party")
    expect(a).toBe(true)
    expect(b).toBe(1)
    ataxiagui_chatNoteLine("Party")
    expect(C.unread.Party).toBe(2)
    expect(C.Partytab.text).toBe("Party 2")
    expect(C.Partytab.sheet:find("1px solid #c080ff", 1, true) ~= nil).toBeTrue()
    expect(C.Partytab.sheet:find("rgba(30,30,30,255)", 1, true) ~= nil).toBeTrue()
  end)
  it("the open tab takes no count, and says why", function()
    local C = fakeChat("City")
    local a, why = ataxiagui_chatNoteLine("City")
    expect(a).toBe(false)
    expect(why).toBe("the tab is open")
    expect(C.unread.City).toBe(nil)
  end)
  it("All takes no count, and says why", function()
    fakeChat("City")
    local a, why = ataxiagui_chatNoteLine("All")
    expect(a).toBe(false)
    expect(why).toBe("All shows every line and never counts as unread")
  end)
  it("with no chat window it says why and changes nothing", function()
    ataxia.chat = nil
    local a, why = ataxiagui_chatNoteLine("Party")
    expect(a).toBe(false)
    expect(why).toBe("the chat window is not built")
  end)
  it("opening a tab clears its count and the violet border; the open tab has the green bottom border", function()
    local C = fakeChat("All")
    ataxiagui_chatNoteLine("Party")
    -- what ataxia.chat.click does to the counts and the paint (the click needs the real windows)
    C.current = "Party"
    C.unread.Party = nil
    ataxiagui_chatRefreshTab("Party")
    expect(C.Partytab.text).toBe("Party")
    expect(C.Partytab.sheet:find("border-bottom: 2px solid #33ff33", 1, true) ~= nil).toBeTrue()
    expect(C.Partytab.sheet:find("#c080ff", 1, true) == nil).toBeTrue()
  end)
end)

describe("chat tabs: showChat marks the tab of a line", function()
  local saved = { decho = decho, cecho = cecho, enableTrigger = enableTrigger, gmcp = gmcp,
    ataxiaNDB = ataxiaNDB, ataxiaNDB_Exists = ataxiaNDB_Exists, muteList = muteList,
    ataxiaBasher_alert = ataxiaBasher_alert, only_to_misc = only_to_misc }
  it("a party line while All is open: Party unread 1, All not", function()
    decho = function() end
    cecho = function() end
    enableTrigger = function() end
    ataxiaNDB = { divine = {} }
    ataxiaNDB_Exists = function() return true end
    muteList = {}
    ataxiaBasher_alert = function() end
    string.starts = string.starts or function(s, p) return s:sub(1, #p) == p end
    table.contains = table.contains or function(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
    gmcp = { Char = { Status = { name = "Levi" } }, Comm = { Channel = {} } }
    dofile(SCR .. "levi_scripts/update_windows/001_showChat.lua")
    local C = fakeChat("All")
    gmcp.Comm.Channel.Text = { channel = "party", talker = "Agathon", text = "\27[0;37m(Party): hi" }
    zgui.showChat()
    local r = { C.unread.Party, C.unread.All }
    decho, cecho, enableTrigger, gmcp = saved.decho, saved.cecho, saved.enableTrigger, saved.gmcp
    ataxiaNDB, ataxiaNDB_Exists, muteList = saved.ataxiaNDB, saved.ataxiaNDB_Exists, saved.muteList
    ataxiaBasher_alert, only_to_misc = saved.ataxiaBasher_alert, saved.only_to_misc
    expect(r[1]).toBe(1)
    expect(r[2]).toBe(nil)
  end)
end)

describe("the Why tab: where a line goes", function()
  local saved = { getEpoch = getEpoch, tempTimer = tempTimer, killTimer = killTimer, ataxiaEcho = ataxiaEcho }
  local function loadLog()
    getEpoch = function() return 1764345600 end
    tempTimer = function() return 1 end
    killTimer = function() end
    ataxiaEcho = function() end
    dofile(SCR .. "ataxia/misc_scripts/034_Decision_Log.lua")
    ataxia.settings = { separator = ";" }
    ataxiaTemp = {}
    return ataxiaWhy
  end
  local function console()
    local c = { lines = {} }
    c.cecho = function(self, t) self.lines[#self.lines + 1] = t end
    c.echo = function(self, t) self.lines[#self.lines + 1] = t end
    return c
  end
  local function restore()
    getEpoch, tempTimer, killTimer, ataxiaEcho = saved.getEpoch, saved.tempTimer, saved.killTimer, saved.ataxiaEcho
  end

  it("the new chat only: the line goes to ataxia.chat.whychat and the Why tab is unread", function()
    local W = loadLog()
    ataxiagui = ataxiagui and { style = ataxiagui.style } or nil
    local C = fakeChat("All")
    C.whychat = console()
    local con, layout = W.tabConsole()
    W.emit("12:00 basher", "hellfumes <- ready", "tan")
    restore()
    expect(layout).toBe("new")
    expect(con == C.whychat).toBeTrue()
    expect(#C.whychat.lines).toBe(2)
    expect(C.whychat.lines[1]).toBe("<tan>12:00 basher<reset> ")
    expect(C.whychat.lines[2]).toBe("hellfumes <- ready\n")
    expect(C.unread.Why).toBe(1)
    expect(C.Whytab.text).toBe("Why 1")
  end)

  it("the old layout wins when it exists: the line goes to ataxiagui.Chat.Whycenter, no unread", function()
    local W = loadLog()
    local C = fakeChat("All")
    C.whychat = console()
    local old = console()
    ataxiagui.Chat = { Whycenter = old }
    local con, layout = W.tabConsole()
    W.emit("12:00 basher", "x", "tan")
    ataxiagui.Chat = nil
    restore()
    expect(layout).toBe("old")
    expect(#old.lines).toBe(2)
    expect(#C.whychat.lines).toBe(0)
    expect(C.unread.Why).toBe(nil)
  end)

  it("no chat at all: no console, a reason, and emit does not fail", function()
    local W = loadLog()
    ataxia.chat = nil
    local con, why = W.tabConsole()
    local fine = pcall(W.emit, "12:00 basher", "x", "tan")
    restore()
    expect(con).toBe(nil)
    expect(why).toBe("no Why tab: neither the old ataxiagui chat nor the new chat is built")
    expect(fine).toBe(true)
  end)

  it("the basher keeps its own colour in the Why tab: tan, not orange", function()
    local W = loadLog()
    restore()
    expect(W.COLOURS.basher).toBe("tan")
    expect(color_table.tan ~= nil).toBeTrue()
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
string.starts, table.contains = beforeStarts, beforeContains
if not ok then error(err, 0) end
