--[[mudlet
type: script
name: Chat Log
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

-- Local chat only. tools/chat_import.py and tools/chat_lessons.py keep their files in .chat beside the worktrees, outside git.
-- House names: update_windows/001_showChat.lua maps ht and hnt to House.
ataxia = ataxia or {}
ataxia.chatlog = ataxia.chatlog or { enabled = true, tells = false }
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.chatlog = ataxiaTemp.chatlog or {}

local function config()
  ataxia.chatlog = ataxia.chatlog or { enabled = true, tells = false }
  local c = ataxia.chatlog
  if c.enabled == nil then c.enabled = true end
  if c.tells == nil then c.tells = false end
  return c
end
config() -- Fill the whole saved setting at load, including an older partial setting.

local function folder()
  return getMudletHomeDir() .. "/chatlog"
end

local function today()
  return os.date("!%Y-%m-%d", math.floor(getEpoch()))
end

local function clean(text)
  -- CSI colours, OSC labels/hyperlinks (BEL or ST), and other ANSI escapes.
  return (text:gsub("\27%][^\7\27]*\7", ""):gsub("\27%][^\7\27]*\27\\", "")
    :gsub("\27[P^_].-\27\\", ""):gsub("\27%[[0-?]*[ -/]*[@-~]", "")
    :gsub("\27[@-_]", ""):gsub("[\t\r\n]", " "))
end

local function wanted(channel, c)
  if channel:sub(1, 3) == "clt" then return true end
  if channel == "party" or channel == "ct" or channel == "gt"
    or channel == "hnt" or channel == "ht" then return true end
  -- Incoming tells use "tell <name>" in tests/test_chat_colours.lua; outgoing uses "tell".
  if c.tells and (channel == "tell" or channel:sub(1, 5) == "tell ") then return true end
  return false, "channel is not enabled for chat logging"
end

function ataxia_chatlogCapture()
  local c = config()
  if not c.enabled then return false, "chat logging is off" end
  local message = gmcp and gmcp.Comm and gmcp.Comm.Channel and gmcp.Comm.Channel.Text
  if type(message) ~= "table" or type(message.channel) ~= "string"
    or type(message.talker) ~= "string" or type(message.text) ~= "string" then
    return false, "chat message needs channel, talker and text strings"
  end
  local keep, why = wanted(message.channel:lower(), c)
  if not keep then return false, why end
  ataxiaTemp = ataxiaTemp or {}
  local state = ataxiaTemp.chatlog or {}
  ataxiaTemp.chatlog = state
  local file, path
  local ok, err = pcall(function()
    local stamp = os.date("!%Y-%m-%dT%H:%M:%SZ", math.floor(getEpoch()))
    local directory = folder()
    path = directory .. "/" .. stamp:sub(1, 10) .. ".log"
    if not state.folderMade then
      local made = lfs and lfs.mkdir and lfs.mkdir(directory)
      if made == true or (lfs and lfs.attributes and lfs.attributes(directory, "mode") == "directory") then
        state.folderMade = true
      end
    end
    file = assert(io.open(path, "ab"))
    assert(file:write(stamp .. "\t" .. clean(message.channel) .. "\t" .. clean(message.talker)
      .. "\t" .. clean(message.text) .. "\n"))
    local closed, closeError = file:close()
    file = nil
    assert(closed, closeError)
  end)
  if file then pcall(function() file:close() end) end
  if not ok then
    if not state.writeFailed then
      state.writeFailed = true
      if ataxiaEcho then
        pcall(ataxiaEcho, "Chat log: cannot write " .. (path or "the profile chat log") .. ". Check the folder and disk space.")
      end
    end
    return false, "chat log write failed: " .. tostring(err)
  end
  return true
end

local function countToday()
  local file, _, code = io.open(folder() .. "/" .. today() .. ".log", "rb")
  if not file then
    if code == 2 then return 0, "no chat log exists for today" end
    return nil, "cannot read today's log"
  end
  local count = 0
  for _ in file:lines() do count = count + 1 end
  file:close()
  return count
end

function ataxia_chatlogCommand(arg)
  local c = config()
  arg = (arg or ""):lower():match("^%s*(.-)%s*$")
  if arg == "on" then
    c.enabled = true
  elseif arg == "off" then
    c.enabled = false
  elseif arg == "tells on" then
    c.tells = true
  elseif arg == "tells off" then
    c.tells = false
  elseif arg ~= "" then
    ataxiaEcho("Usage: levi chatlog [on|off|tells on|tells off]")
    return false, "unknown chatlog command"
  end
  local count, why = countToday()
  local summary = count and (count .. " lines today (UTC).") or ("line count unavailable: " .. why)
  ataxiaEcho("Chat log: " .. (c.enabled and "on" or "off") .. "; tells " .. (c.tells and "on" or "off")
    .. "; says off; " .. folder() .. "; " .. summary)
  return true
end

-- Session ids survive script reloads, but are never saved in ataxia.
local state = ataxiaTemp.chatlog
if state.handler then killAnonymousEventHandler(state.handler) end
state.handler = registerAnonymousEventHandler("gmcp.Comm.Channel.Text", ataxia_chatlogCapture)
