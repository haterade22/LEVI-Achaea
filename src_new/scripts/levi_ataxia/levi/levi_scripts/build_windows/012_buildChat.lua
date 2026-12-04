--[[mudlet
type: script
name: buildChat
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

-- The Chat window (style manual sections 2, 4 and 11): the window chrome, the title "Chat", one row of
-- equal 20 px tabs (idle, hover, open, unread). The look comes from the style module (ataxiagui.style,
-- misc_scripts/047_Style.lua), read at call time: this script can load before 047.
-- The lines keep the game's text and CONFIG COLOUR (update_windows/001_showChat.lua): never repainted.
-- The unread counts are SESSION state: `ataxiagui.chatUnread` (made by ataxia.buildChat, never saved) and
-- the last painted state of each tab, `ataxiagui.chatTabState`. `ataxia.chat` is the saved table.

local TAB_HEIGHT = 20

-- The tab label: the name, and the unread count after it ("Party 3"). Pure.
function ataxiagui_chatTabLabel(name, count)
  count = tonumber(count) or 0
  if count > 0 then return name .. " " .. math.floor(count) end
  return name
end

-- The state of one tab: "open" (the tab we are in), "unread" (lines we did not read) or "idle". Pure.
-- All shows every line, so it never counts as unread (a count there would only repeat the others).
function ataxiagui_chatTabState(name, current, count)
  if name == current then return "open" end
  if name ~= "All" and (tonumber(count) or 0) > 0 then return "unread" end
  return "idle"
end

-- Paint one tab from its state and count. Returns true, or false and the reason.
function ataxiagui_chatRefreshTab(name)
  local C = ataxia and ataxia.chat
  if not (C and C.window) then return false, "the chat window is not built" end
  local label = C[name .. "tab"]
  if not label then return false, "no tab named " .. tostring(name) end
  local S = ataxiagui and ataxiagui.style
  if not (S and S.tabStyle and S.TAB) then return false, "the style module is not loaded" end
  local unread = ataxiagui.chatUnread or {}
  local state = ataxiagui_chatTabState(name, C.current, unread[name])
  local text = (S.TAB[state] or S.TAB.idle).text
  -- The stylesheet is set only when the state of the tab changes; the label (the count) is set each time.
  ataxiagui.chatTabState = ataxiagui.chatTabState or {}
  if ataxiagui.chatTabState[name] ~= state then
    label:setStyleSheet(S.tabStyle(state))
    ataxiagui.chatTabState[name] = state
  end
  label:echo(ataxiagui_chatTabLabel(name, unread[name]), text, "c")
  return true, state
end

-- A line went to tab `name`. A tab that is not open gets one more unread line. Returns true when the tab
-- shows a new count, or false and the reason.
function ataxiagui_chatNoteLine(name)
  local C = ataxia and ataxia.chat
  if not (C and C.window) then return false, "the chat window is not built" end
  if name == C.current then return false, "the tab is open" end
  if name == "All" then return false, "All shows every line and never counts as unread" end
  if not C[name .. "tab"] then return false, "no tab named " .. tostring(name) end
  if not (ataxiagui and ataxiagui.chatUnread) then
    return false, "chat built by an older version; zgui rebuilds it"
  end
  C.unread = nil -- a count of v4.7.616 in the saved table is dead
  ataxiagui.chatUnread[name] = (ataxiagui.chatUnread[name] or 0) + 1
  ataxiagui_chatRefreshTab(name)
  return true, ataxiagui.chatUnread[name]
end

function ataxia.buildChat()
  local S = ataxiagui and ataxiagui.style
  if not (S and S.CHROME and S.tabStyle) then
    if ataxiaEcho then ataxiaEcho("The chat window is not built: the style module is not loaded.") end
    return false, "the style module is not loaded"
  end
  ataxia.chatSize = ataxia.chatSize or 9
  ataxia.chat = {}
  ataxia.chat.tabs = {"All","City","House","Order","Party","Clans","Tells","Market","Misc","Why"}
  ataxia.chat.width = "100%"
  ataxia.chat.height = "100%"
  ataxia.chat.current = ataxia.chat.tabs[1]
  ataxiagui.chatUnread = {}
  ataxiagui.chatTabState = {}
  ataxia.chat.useCmdLine = false

  --Create the main container: the window chrome of the style manual, with its title.
  ataxia.chat.window = Adjustable.Container:new({
    name = "ataxia.chat.window",
    x = 0, y = 0,
    width = "50%",
    height = "50%",
    adjLabelstyle = S.CHROME.adjLabelstyle,
    buttonstyle = S.CHROME.buttonstyle,
    titleText = "Chat",
    titleStyle = S.CHROME.titleStyle,
    lockStyle = S.CHROME.lockStyle,
    buttonFontSize = 10,
    buttonsize = 15,
  },main)
  ataxia.chat.window:changeMenuStyle("dark")

  ataxia.chat.container = Geyser.Container:new({
    name = "ataxia.chat.back",
    x = 2, y = 2,
    width = "100%-4",
    height = "100%-4",
  },ataxia.chat.window)

  --An HBox at the top of the container: the tabs are equal and TAB_HEIGHT high.
  ataxia.chat.header = Geyser.HBox:new({
    name = "ataxia.chat.header",
    x = 0, y = 0,
    width = "100%",
    height = TAB_HEIGHT,
  },ataxia.chat.container)

  --This label holds the console of each tab. It sits right underneath the tabs.
  ataxia.chat.footer = Geyser.Label:new({
    name = "ataxia.chat.footer",
    x = 0, y = TAB_HEIGHT,
    width = "100%",
    height = "100%-" .. TAB_HEIGHT,
  },ataxia.chat.container)

  --Each tab actually has two labels.
  ataxia.chat.center = Geyser.Label:new({
    name = "ataxia.chat.center",
    x = 0, y = 0,
    width = "100%",
    height = "100%",
  },ataxia.chat.footer)

  ataxia.chat.click = function(tab)
    local old = ataxia.chat.current
    ataxia.chat[old]:hide()
    ataxia.chat.current = tab
    if ataxiagui.chatUnread then ataxiagui.chatUnread[tab] = nil end -- opening a tab clears its count
    ataxia.chat[tab]:show()
    ataxiagui_chatRefreshTab(old)
    ataxiagui_chatRefreshTab(tab)
  end

  for _, v in ipairs(ataxia.chat.tabs) do
    ataxia.chat[v.."tab"] = Geyser.Label:new({
      name = "ataxia.chat."..v.."tab",
    },ataxia.chat.header)
    ataxia.chat[v.."tab"]:setClickCallback("ataxia.chat.click",v)

    ataxia.chat[v] = Geyser.Label:new({
      name = "ataxia.chat."..v,
      x = 0, y = 0,
      width = "100%",
      height = "100%",
    },ataxia.chat.footer)

    ataxia.chat[v.."center"] = Geyser.Label:new({
      name = "ataxia.chat."..v.."center",
      x = 0, y = 0,
      width = "100%",
      height = "100%",
    },ataxia.chat[v])

    -- One console for each channel; its Mudlet name is the tab's name (decho("City", ...)).
    -- The Why tab's console is the one the decision log writes to (034_Decision_Log.lua, W.tabConsole).
    ataxia.chat[v:lower().."chat"] = Geyser.MiniConsole:new({
      name = v,
      x = 0, y = 0,
      autoWrap = true,
      width = "100%",
      height = "100%",
      color="black",
    },ataxia.chat[v.."center"])
    hideWindow(v)
    setFontSize(v, ataxia.chatSize)

    ataxia.chat[v]:hide()
    ataxiagui_chatRefreshTab(v)
  end

  -- The first tab is open.
  ataxia.chat[ataxia.chat.current]:show()
  ataxiagui_chatRefreshTab(ataxia.chat.current)

  ataxia.chat.window:show()

  if not table.contains(zgui.modules, "buildChat") then
    table.insert(zgui.modules, "buildChat")
  end
  return true
end

-- Shim so zgui.modules dispatch (zgui["buildChat"]()) still finds this function
zgui.buildChat = ataxia.buildChat
