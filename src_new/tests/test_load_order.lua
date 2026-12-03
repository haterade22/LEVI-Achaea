--- test_load_order.lua -- what the scripts that raised an error at load do now (v4.7.590)
--
-- Mudlet runs each script once, when the package is installed and at each start, before a login and before the scripts
-- after it. Nine scripts read something that was not there yet, and Mudlet skipped the rest of each one.
-- tools/check_load.py proves that they all load. These tests run the real files and look at what the rest of them does.

require("mock_mudlet")

local LEVI = "src_new/scripts/levi_ataxia/levi/"
local LEVICHAT = "src_new/aliases/levi_ataxia/for_levi/levi_062424/zgui_redux/006_(ZCHAT)_Toggle_Chat_Command_Line.lua"

-- A clean profile: the file sees Lua, Mudlet's functions from `world`, and nothing of ours that another test file left.
local LUA = {}
for name in ("assert error ipairs next pairs pcall select setmetatable string math tonumber tostring type unpack"):gmatch("%S+") do
  LUA[name] = _G[name]
end

local function profile(world)
  local w = { handlers = {}, sent = {}, said = {}, timers = {}, cleared = 0 }
  local env = setmetatable({
    table = setmetatable({ contains = function(t, what)
      for k, v in pairs(t) do if k == what or v == what then return true end end
      return false
    end }, { __index = table }),
    gmcp = {},
    send = function(s) w.sent[#w.sent + 1] = s end,
    cecho = function(a, b) w.said[#w.said + 1] = b or a end,
    clearWindow = function() w.cleared = w.cleared + 1 end,
    tempTimer = function(_, f) w.timers[#w.timers + 1] = f end,
    registerAnonymousEventHandler = function(event, f) w.handlers[#w.handlers + 1] = { event, f } return #w.handlers end,
    killAnonymousEventHandler = function(id) error("killed handler " .. tostring(id)) end,
  }, { __index = LUA })
  for k, v in pairs(world or {}) do env[k] = v end
  w.env = env
  function w.load(path)
    local f = assert(loadfile(path))
    setfenv(f, env)()
    return w
  end
  return w
end

describe("the room items lists are kept without the window", function()
  local PENTAGRAM = { id = "7", name = "a floating silver pentagram" }
  local function items()
    return profile().load(LEVI .. "levi_scripts/room_items/001_buildRoomItems.lua").load(LEVI .. "levi_scripts/room_items/002_showRoomItems.lua")
  end

  it("a room change fills them, and no window is touched", function()
    local w = items()
    w.env.gmcp.Char = { Items = { List = { location = "room", items = {
      PENTAGRAM, { id = "8", name = "a rat", attrib = "m" }, { id = "9", name = "a gold coin", attrib = "t" } } } } }
    w.env.zgui.updateroomitems()
    expect(w.env.zgui.roomItemList["7"]).toBe("a floating silver pentagram")
    expect(w.env.zgui.roomDenizenList["8"]).toBe("a rat")
    expect(w.env.zgui.roomGetItemList["9"]).toBe("a gold coin")
    expect(w.cleared).toBe(0)
    expect(#w.said).toBe(0)
  end)

  it("an item that comes or goes before the first room change raises no error", function()
    local w = items()
    w.env.gmcp.Char = { Items = { Add = { location = "room", item = PENTAGRAM }, Remove = { location = "room", item = PENTAGRAM } } }
    w.env.zgui.addroomitem()
    expect(w.env.zgui.roomItemList["7"]).toBe("a floating silver pentagram")
    w.env.zgui.removeroomitem()
    expect(w.env.zgui.roomItemList["7"]).toBe(nil)
  end)

  it("the window shows them when it is built, and zshow all finds its function", function()
    local w = items()
    local box = { new = function() return { changeMenuStyle = function() end, setTitle = function() end, show = function() end } end }
    w.env.Adjustable, w.env.Geyser, w.env.setFontSize = { Container = box }, { Container = box, MiniConsole = box }, function() end
    w.env.zgui.modules = {}
    w.env.zgui.roomItemList["7"] = PENTAGRAM.name
    w.env.zgui.buildRoomitems()
    w.env.zgui.buildRoomitems()
    expect(#w.env.zgui.modules).toBe(1)
    expect(type(w.env.zgui[w.env.zgui.modules[1]])).toBe("function")
    expect(w.cleared).toBe(2)
    expect(w.said[1]:find("a floating silver pentagram", 1, true) ~= nil).toBe(true)
  end)
end)

describe("the Apostate sees the pentagram after a normal start", function()
  local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/apostate/"
  local RESUMMON = ";summon daegger;wield daegger shield;dispel pentagram;summon "
  local w
  local function post(daemon, pentagram)
    w.env.ataxia.denizensHere = { [1] = "a baalzadeen", [2] = daemon }
    w.env.zgui.roomItemList = { ["7"] = pentagram ~= false and "a floating silver pentagram" or nil }
    w.env.apostate.hasAff = function() return false end
    return w.env.apostate.buildPostAttack()
  end
  local function start()
    w = profile({ ataxia = {} }).load(LEVI .. "levi_scripts/room_items/002_showRoomItems.lua").load(LEVI .. "levi_scripts/apostate/015_CC_Apostate.lua")
  end

  it("another daemon in it is replaced, and the wanted one stays", function()
    start()
    expect(post("a razor fiend")).toBe(RESUMMON .. "nightmare")
    expect(post("a fiendish nightmare")).toBe(nil)
    expect(post("a razor fiend", false)).toBe(nil)
  end)

  it("no daemon in sight dispels nothing", function()
    start()
    expect(post(nil)).toBe(nil)
  end)

  it("fie, mare and dae choose the wanted one", function()
    start()
    w.env.ataxia_boxEcho = function() end
    w.load(ALIAS .. "002_FIEND.lua")
    expect(post("a razor fiend")).toBe(nil)
    expect(post("a fiendish nightmare")).toBe(RESUMMON .. "fiend")
    w.load(ALIAS .. "004_DAEMO.lua")
    expect(post("a razor fiend")).toBe(RESUMMON .. "daemonite")
    w.load(ALIAS .. "003_MARE.lua")
    expect(post("a fiendish nightmare")).toBe(nil)
  end)
end)

describe("the command lines of the chat tabs", function()
  it("levichat gives each tab its channel, after its command line is there", function()
    local open, action = {}, {}
    local chat = {}
    for _, name in ipairs({ "allchat", "citychat", "housechat", "orderchat", "partychat", "marketchat" }) do
      chat[name] = {
        enableCommandLine = function() open[name] = true end,
        -- Mudlet refuses an action for a console without a command line.
        setCmdAction = function(_, f, channel) if open[name] then action[name] = function(text) f(channel, text) end end end,
      }
    end
    local w = profile({ ataxia = {} }).load(LEVI .. "levi_scripts/build_windows/013_Chat_Cmd_Prompt.lua")
    w.env.ataxia.buildChat = function() w.env.ataxia.chat = chat end
    w.load(LEVICHAT)
    for _, name in ipairs({ "citychat", "housechat", "orderchat", "partychat", "marketchat" }) do action[name]("hello") end
    expect(table.concat(w.sent, ", ")).toBe("ct hello, ht hello, ot hello, pt hello, market hello")
    expect(action.allchat).toBe(nil)
  end)
end)

describe("the other scripts", function()
  it("Global sets its last values before a login, when tAffs is nil", function()
    local env = profile().load(LEVI .. "levi_scripts/global_script/001_Global.lua").env
    expect(env.need_raze).toBe(false)
    expect(env.need_dwcempower).toBe(true)
    expect(env.need_falcon).toBe(true)
    expect(env.rtiwaz).toBe(false)
    expect(profile({ tAffs = { shield = true } }).load(LEVI .. "levi_scripts/global_script/001_Global.lua").env.need_raze).toBe(true)
  end)

  it("Highlighting registers its handler by name, with no ataxiaNDB, and keeps no id in the saved table", function()
    local path = LEVI .. "ataxia/ataxia_ndb/004_ataxiaNDB_Highlighting.lua"
    local w = profile().load(path)
    expect(w.handlers[1][1]).toBe("ataxiaNDB Check Highlight")
    expect(w.handlers[1][2]).toBe("ataxiaNDB_addHighlight")
    expect(type(w.env.ataxiaNDB_addHighlight)).toBe("function")
    expect(w.env.ataxiaNDB).toBe(nil)
    -- An id from a save names another handler after a restart: `killAnonymousEventHandler` raises an error here.
    profile({ ataxiaNDB = { _highlightHandlerId = 3 } }).load(path)
  end)

  it("the Spirit Table asks for the bindings of a Shaman, and of nobody else", function()
    local function sent(class)
      local w = profile().load(LEVI .. "ataxia/shaman_system/001_Spirit_Table.lua")
      expect(#w.sent).toBe(0)
      w.load(LEVI .. "ataxia/misc_scripts/002_System_Class_Functions.lua")
      w.env.shecho = function() end
      if class then w.env.gmcp.Char = { Status = { class = class } } end
      for _, f in ipairs(w.timers) do f() end
      return table.concat(w.sent, ", ")
    end
    expect(sent("Shaman")).toBe("spirit bindings")
    expect(sent("Magi")).toBe("")
    expect(sent(nil)).toBe("")
  end)
end)
