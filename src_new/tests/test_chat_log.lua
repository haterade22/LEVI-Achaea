-- Loads the real logger, dispatches its real event and writes to an isolated temp profile.
require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end
local SCRIPT = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/048_Chat_Log.lua"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/206_Chat_Log.lua"
local windows = package.config:sub(1, 1) == "\\"
local dir = os.tmpname()
if windows and dir:sub(1, 1) == "\\" then dir = (os.getenv("TEMP") or os.getenv("TMP")) .. dir end
os.remove(dir)
local directories = {}
local function shellPath(path)
  return windows and path:gsub("/", "\\") or path
end
local function mkdir(path)
  if directories[path] then return true end
  local status = os.execute((windows and 'mkdir "' or 'mkdir -p "') .. shellPath(path) .. '"')
  assert(status == 0 or status == true, "cannot create test profile " .. path)
  directories[path] = true
  return true
end
local handlers, nextId, echoes, mkdirCalls, now, made
local realIO = io
local function fresh(settings)
  for _, path in ipairs(made or {}) do os.remove(path) end
  handlers, nextId, echoes, mkdirCalls, made = {}, 0, {}, 0, {}
  now = 1796853600 -- A fixed test clock; expected UTC stamps are derived with os.date below.
  ataxia, ataxiaTemp = { chatlog = settings }, {}
  gmcp = { Comm = { Channel = {} } }
  getEpoch = function() return now end
  getMudletHomeDir = function() return dir end
  ataxiaEcho = function(msg) echoes[#echoes + 1] = msg end
  lfs = { mkdir = function(path) mkdirCalls = mkdirCalls + 1; return mkdir(path) end }
  io = {}
  for k, v in pairs(realIO) do io[k] = v end
  registerAnonymousEventHandler = function(event, fn)
    nextId = nextId + 1
    handlers[nextId] = { event = event, fn = fn }
    return nextId
  end
  killAnonymousEventHandler = function(id) handlers[id] = nil end
  dofile(SCRIPT)
end
local function path()
  local p = dir .. "/chatlog/" .. os.date("!%Y-%m-%d", math.floor(now)) .. ".log"
  made[#made + 1] = p
  return p
end
local function read()
  local f = realIO.open(path(), "r")
  if not f then return "" end
  local s = f:read("*a"); f:close(); return s
end
local function fire(channel, text)
  path() -- Track every possible write for cleanup, including writes not read by a test.
  gmcp.Comm.Channel.Text = { channel = channel, talker = "Alice", text = text or "asthma" }
  for _, h in pairs(handlers) do
    if h.event == "gmcp.Comm.Channel.Text" then h.fn(h.event) end
  end
end
local function command(arg)
  matches = { "levi chatlog " .. (arg or ""), arg }
  dofile(ALIAS)
end

local ok, err = pcall(function()
mkdir(dir)
describe("chat log", function()
  it("records the exact event as one UTC TSV row with ANSI removed", function()
    fresh()
    fire("clt", "\27[31masthma\27[0m\tand\nmore\rtext")
    expect(read()).toBe(os.date("!%Y-%m-%dT%H:%M:%SZ", now) .. "\tclt\tAlice\tasthma and more text\n")
  end)
  it("defaults to enabled with tells and says off", function()
    fresh()
    expect(ataxia.chatlog.enabled).toBeTrue()
    expect(ataxia.chatlog.tells).toBeFalse()
    fire("tell"); fire("tell Agathon"); fire("says"); fire("market")
    expect(read()).toBe("")
  end)
  it("does not lose chat between ANSI OSC sequences with different terminators", function()
    fresh()
    fire("clt", "\27]8;;https://example.invalid\27\\asthma\27]8;;\7")
    expect(read()).toBe(os.date("!%Y-%m-%dT%H:%M:%SZ", now) .. "\tclt\tAlice\tasthma\n")
  end)
  it("takes one clock reading so a UTC midnight cannot put a row in the wrong day", function()
    fresh()
    local dayEnd = math.floor(now / 86400) * 86400 + 86399
    now = dayEnd
    local calls = 0
    getEpoch = function() calls = calls + 1; return dayEnd + calls - 1 end
    fire("clt")
    expect(read()).toBe(os.date("!%Y-%m-%dT%H:%M:%SZ", dayEnd) .. "\tclt\tAlice\tasthma\n")
  end)
  it("records clan prefixes, party, city, guild and the house names in our code", function()
    fresh()
    for _, ch in ipairs({ "clt1", "party", "ct", "gt", "ht", "hnt" }) do fire(ch) end
    local _, n = read():gsub("\n", "")
    expect(n).toBe(6)
    expect(mkdirCalls).toBe(1)
  end)
  it("kills the old event id before reload and appends only once", function()
    fresh()
    fire("clt")
    local old = ataxiaTemp.chatlog.handler
    dofile(SCRIPT)
    expect(handlers[old]).toBeNil()
    local n = 0
    for _ in pairs(handlers) do n = n + 1 end
    expect(n).toBe(1)
    fire("clt")
    local _, rows = read():gsub("\n", "")
    expect(rows).toBe(2)
    expect(mkdirCalls).toBe(1)
  end)
  it("the alias controls on, off and tells without enabling says", function()
    fresh()
    command("off"); fire("clt"); expect(read()).toBe("")
    command("on"); command("tells on"); fire("tell"); fire("says")
    -- The existing chat colour test uses the incoming channel "tell Agathon".
    fire("tell Agathon"); fire("armytell"); fire("teller")
    command("tells off"); fire("tell"); fire("tell Agathon")
    local _, rows = read():gsub("\n", "")
    expect(rows).toBe(2)
    expect(ataxia.chatlog.tells).toBeFalse()
  end)
  it("fills a partial saved setting without resetting disabled logging", function()
    fresh({ enabled = false })
    expect(ataxia.chatlog.enabled).toBeFalse()
    expect(ataxia.chatlog.tells).toBeFalse()
    fire("clt"); expect(read()).toBe("")
  end)
  it("status counts existing disk rows across reload and UTC midnight", function()
    fresh()
    fire("clt"); fire("clt")
    dofile(SCRIPT)
    command()
    expect(table.concat(echoes, "\n")).toContain("2 lines today")
    expect(table.concat(echoes, "\n")).toContain(dir .. "/chatlog")
    now = now + 86400
    command()
    expect(echoes[#echoes]).toContain("0 lines today")
    fire("clt")
    expect(read()).toContain("\tclt\tAlice\tasthma\n")
  end)
  it("a failed open echoes once and another event handler still runs", function()
    fresh()
    io.open = function() return nil, "denied" end
    local other = 0
    registerAnonymousEventHandler("gmcp.Comm.Channel.Text", function() other = other + 1 end)
    fire("clt"); fire("clt")
    expect(other).toBe(2)
    expect(#echoes).toBe(1)
    expect(echoes[1]).toContain("cannot write")
  end)
  it("rebuilds session state after either session table is reset", function()
    for _, reset in ipairs({ "session", "chatlog", "missing" }) do
      fresh()
      if reset == "session" then ataxiaTemp = {}
      elseif reset == "chatlog" then ataxiaTemp.chatlog = nil
      else ataxiaTemp = nil end
      fire("clt")
      expect(read()).toContain("\tclt\tAlice\tasthma\n")
      expect(type(ataxiaTemp.chatlog)).toBe("table")
      expect(ataxiaTemp.chatlog.folderMade).toBeTrue()
      expect(ataxiaTemp.chatlog.writeFailed).toBeNil()
    end
  end)
  it("contains write failures after session reset and warns once", function()
    fresh()
    ataxiaTemp = nil
    io.open = function() return nil, "denied" end
    fire("clt"); fire("clt")
    expect(#echoes).toBe(1)
    expect(ataxiaTemp.chatlog.writeFailed).toBeTrue()
  end)
  it("contains a failed profile path lookup and a missing echo function", function()
    fresh()
    getMudletHomeDir = function() error("profile unavailable") end
    gmcp.Comm.Channel.Text = { channel = "clt", talker = "Alice", text = "asthma" }
    local ok, why = ataxia_chatlogCapture()
    expect(ok).toBeFalse()
    expect(why).toContain("profile unavailable")
    fresh()
    ataxiaEcho = nil
    io.open = function() return nil, "denied" end
    fire("clt")
    expect(ataxiaTemp.chatlog.writeFailed).toBeTrue()
  end)
  it("retries mkdir after failure instead of latching folderMade", function()
    fresh()
    local create = lfs.mkdir
    lfs.mkdir = function() mkdirCalls = mkdirCalls + 1; return nil, "denied" end
    io.open = function() return nil, "folder missing" end
    fire("clt")
    expect(ataxiaTemp.chatlog.folderMade == true).toBeFalse()
    lfs.mkdir, io.open = create, realIO.open
    fire("clt")
    expect(mkdirCalls).toBe(2)
    expect(ataxiaTemp.chatlog.folderMade).toBeTrue()
    expect(read()).toContain("\tclt\tAlice\tasthma\n")
  end)
  it("accepts an existing directory when mkdir reports it already exists", function()
    fresh()
    mkdir(dir .. "/chatlog")
    lfs.mkdir = function() mkdirCalls = mkdirCalls + 1; return nil, "exists" end
    lfs.attributes = function(p, name)
      expect(p).toBe(dir .. "/chatlog")
      expect(name).toBe("mode")
      return "directory"
    end
    fire("clt"); fire("clt")
    expect(ataxiaTemp.chatlog.folderMade).toBeTrue()
    expect(mkdirCalls).toBe(1)
    local _, rows = read():gsub("\n", "")
    expect(rows).toBe(2)
  end)
  it("reads the status count in binary mode including rows after Ctrl-Z", function()
    fresh()
    fire("clt", "before\26after"); fire("clt", "next row")
    io.open = function(p, mode)
      expect(mode).toBe("rb")
      return realIO.open(p, mode)
    end
    command()
    expect(echoes[#echoes]).toContain("2 lines today")
  end)
  it("status reports an unreadable log instead of claiming it is empty", function()
    fresh()
    fire("clt")
    io.open = function() return nil, "permission denied", 13 end
    command()
    expect(echoes[#echoes]).toContain("line count unavailable")
  end)
  it("a thrown write or failed close is contained and the file is closed", function()
    fresh()
    local closed = 0
    io.open = function() return {
      write = function() error("disk full") end,
      close = function() closed = closed + 1; return true end,
    } end
    fire("clt")
    expect(closed).toBe(1)
    expect(#echoes).toBe(1)
    fresh()
    io.open = function() return { write = function() return true end,
      close = function() return nil, "close failed" end } end
    fire("clt")
    expect(#echoes).toBe(1)
  end)
  it("malformed GMCP gives a reason and never breaks dispatch", function()
    fresh()
    gmcp = {}
    local ok, why = ataxia_chatlogCapture()
    expect(ok).toBeFalse()
    expect(type(why)).toBe("string")
    expect(read()).toBe("")
  end)
  it("restores globals and cleans its profile when describe itself throws", function()
    fresh()
    local savedDescribe, savedOs, savedAtaxia, savedIo = describe, os, ataxia, io
    local madeDirs, removedDirs = {}, {}
    os = {}
    for k, v in pairs(savedOs) do os[k] = v end
    os.execute = function(cmd)
      local p = cmd:match('^mkdir[^\"]*"(.-)"')
      if p then madeDirs[#madeDirs + 1] = p end
      p = cmd:match('^rmdir "(.-)"')
      if p then removedDirs[#removedDirs + 1] = p end
      return savedOs.execute(cmd)
    end
    describe = function()
      ataxia, io = {}, {}
      error("forced describe failure")
    end
    local ran, why = pcall(dofile, "src_new/tests/test_chat_log.lua")
    local restored = ataxia == savedAtaxia and io == savedIo
    describe, os, ataxia, io = savedDescribe, savedOs, savedAtaxia, savedIo
    -- Also clean up when testing the broken version of this file.
    if not restored then
      for _, p in ipairs(madeDirs) do savedOs.execute('rmdir "' .. p .. '"') end
    end
    expect(ran).toBeFalse()
    expect(tostring(why)).toContain("forced describe failure")
    expect(restored).toBeTrue()
    expect(#removedDirs > 0).toBeTrue()
  end)
end)
end)

local cleaned, cleanupError = pcall(function()
  for _, p in ipairs(made or {}) do os.remove(p) end
  for _, p in ipairs({ dir .. "/chatlog", dir }) do
    if directories[p] then os.execute('rmdir "' .. shellPath(p) .. '"') end
  end
end)
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
if not cleaned then error(cleanupError, 0) end
