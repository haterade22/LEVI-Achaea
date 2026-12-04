--- test_history_file.lua -- the run history is in its own file only, and that file has a backup (v4.7.596).
---
--- The user, 2026-12-03: "aconfig artefact scan froze mudlet". The list reader saved the profile once for
--- each row, and each save wrote the whole run history (6.5 MB) a second time, into the `ataxia` file.
---
--- The real settings save and loader (001) and the real history module (007) run here, on real files in a
--- temporary folder. `table.save` and `table.load` do what Mudlet's do: the whole text is made first, the
--- file is opened with "w", and a file that does not parse is an error.

require("mock_mudlet")

local LEVI = "src_new/scripts/levi_ataxia/levi/ataxia/"
local SAVED = {}
local function setGlobal(name, value)
  if SAVED[name] == nil then SAVED[name] = { v = _G[name] } end
  _G[name] = value
end
local realSave, realLoad, realExists = table.save, table.load, io.exists

local HOME = os.tmpname():gsub("\\", "/"):gsub("%.+$", "") .. "_levi_hist"
local FILES = { "ataxia", "ataxia.bak", "mnemosyne_history.lua", "mnemosyne_history.lua.bak", "mnemosyne_boons.lua" }
local function path(name) return HOME .. name end -- a prefix, not a folder: Lua cannot make one

local function text(v)
  if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
  local o = {}
  for k, x in pairs(v) do
    if type(x) ~= "function" then o[#o + 1] = "[" .. text(k) .. "]=" .. text(x) end
  end
  return "{" .. table.concat(o, ",") .. "}"
end
-- The modules ask for <home>/<name>; the prefix form keeps the test to files it can remove.
local function flat(p) return (p:gsub("^" .. HOME:gsub("%p", "%%%0") .. "[/\\]", function() return HOME end)) end
local failSave
table.save = function(p, t)
  if failSave and p:find(failSave, 1, true) then return nil, "No space left on device" end
  local s = "return " .. text(t)
  local f = assert(io.open(flat(p), "w"))
  f:write(s)
  f:close()
  return true
end
table.load = function(p, into)
  for k, v in pairs(dofile(flat(p)) or {}) do into[k] = v end
end
io.exists = function(p)
  local f = io.open(flat(p), "r")
  if f then f:close() end
  return f ~= nil
end
local realOpen = io.open
io.open = function(p, mode) return realOpen(type(p) == "string" and flat(p) or p, mode) end

local function size(name)
  local f = io.open(path(name), "rb")
  if not f then return nil end
  local n = f:seek("end")
  f:close()
  return n
end
local function write(name, s)
  local f = assert(io.open(path(name), "wb"))
  f:write(s)
  f:close()
end
local function clean() for _, n in ipairs(FILES) do os.remove(path(n)) end end

local clock, said = 1000, {}
setGlobal("getMudletHomeDir", function() return HOME end)
setGlobal("getEpoch", function() return clock end)
setGlobal("ataxia_Echo", function() end)
setGlobal("ataxiaEcho", function() end)
setGlobal("ataxiaNDB_Install", function() end)
for _, n in ipairs({ "ataxiaBasher", "ataxiaNDB", "ataxiaExtraction", "selfLimbDamage", "itemCatalog", "ldm" }) do
  setGlobal(n, nil)
end
setGlobal("_ataxia_backup", {})
setGlobal("ataxiaTemp", {})
setGlobal("ataxia", {})
setGlobal("ataxia_saveSettings", nil)
setGlobal("ataxia_loadSettings", nil)
for _, n in ipairs({ "ataxiaBasherPaths", "ataxia_sanitizeForSave" }) do setGlobal(n, _G[n]) end

local M
-- Mudlet starts: the scripts load, and then the settings loader runs.
local function start(noLoader)
  ataxiaTemp, _ataxia_backup, said = {}, {}, {}
  ataxia = { settings = { class = "Magi" } }
  ataxiaBasher, ataxiaNDB = nil, { installed = true, players = {} }
  ataxia.mnemosyne = { echo = function(m) said[#said + 1] = m end, run = { active = false } }
  dofile(LEVI .. "001_Save_Load_Settings.lua")
  dofile(LEVI .. "mnemosyne/007_History.lua")
  M = ataxia.mnemosyne
  if not noLoader then ataxia_loadSettings() end
end

local function climbs(n)
  for i = 1, n do
    M.history.run = i
    M.history.offers[i] = { run = i, ripple = 1, name = "Hawk Eyes", description = string.rep("x", 200) }
    M.history.claims[i] = { run = i, ripple = 1, name = "Hawk Eyes", echoes = 1 }
  end
end

local function heard(s) return table.concat(said, "\n"):find(s, 1, true) ~= nil end

local ok, err = pcall(function()
describe("the settings save leaves the run history to its own file", function()
  it("the settings file has the other tower settings, and no history", function()
    clean(); start()
    climbs(50)
    M._historySave()
    M.marker = "kept"
    ataxia_saveSettings(false)
    local disk = dofile(path("ataxia"))
    expect(disk.mnemosyne.marker).toBe("kept")
    expect(disk.settings.class).toBe("Magi")
    expect(disk.mnemosyne.history).toBeNil()
    expect(size("ataxia") < size("mnemosyne_history.lua") / 5).toBeTrue()
    expect(#M.history.offers).toBe(50)          -- the live table is untouched
  end)

  it("the history comes back at the next start", function()
    start()
    expect(M.history.run).toBe(50)
    expect(#M.history.claims).toBe(50)
    expect(M.marker).toBe("kept")
  end)
end)

describe("a settings file from before v4.7.596 holds an old copy of the history", function()
  it("the copy does not take the run number or the climb back", function()
    clean(); start()
    climbs(3)
    M.history.climb = { run = 3, ripple = 36, paused = true }
    M._historySave()
    write("ataxia", "return " .. text({ settings = { class = "Bard" }, mnemosyne = { history =
      { run = 2, climb = { run = 2, ripple = 5 }, claims = { { run = 2, name = "Old" } }, offers = {} } } }))
    start()
    expect(ataxia.settings.class).toBe("Bard")  -- the file was read
    expect(M.history.run).toBe(3)
    expect(M.history.climb.ripple).toBe(36)
    expect(M.history.climb.paused).toBeTrue()
    expect(M.history.claims[1].name).toBe("Hawk Eyes")
  end)

  it("with no history file the copy is taken, and written to the history file at once", function()
    clean()
    write("ataxia", "return " .. text({ settings = {}, mnemosyne = { history =
      { run = 2, claims = { { run = 2, name = "Old" } }, offers = {}, affixes = {}, library = {}, boonLibrary = {} } } }))
    start()
    expect(M.history.run).toBe(2)
    expect(M.history.claims[1].name).toBe("Old")
    expect(dofile(path("mnemosyne_history.lua")).run).toBe(2)
  end)
end)

describe("the history file has a backup", function()
  it("a file cut short by a power failure: the backup is read, and said", function()
    clean(); start()
    climbs(4)
    M._historySave()
    expect(size("mnemosyne_history.lua.bak")).toBe(size("mnemosyne_history.lua"))
    for _, broken in ipairs({ "return {[\"run\"]=4,[\"offers\"]={[1]=", "", string.rep("\0", 400) }) do
      write("mnemosyne_history.lua", broken)
      start()
      expect(M.history.run).toBe(4)
      expect(#M.history.offers).toBe(4)
      expect(heard("Its backup is in use")).toBeTrue()
    end
  end)

  it("a sound file is read, and nothing is said about a backup", function()
    clean(); start()
    climbs(4); M._historySave()
    start()
    expect(M.history.run).toBe(4)
    expect(#said).toBe(0)
  end)

  it("the backup is at most one copy in five minutes", function()
    clean(); start()
    climbs(2); M._historySave()
    local first = size("mnemosyne_history.lua.bak")
    climbs(4); clock = clock + 299; M._historySave()
    expect(size("mnemosyne_history.lua.bak")).toBe(first)
    clock = clock + 2; M._historySave()
    expect(size("mnemosyne_history.lua.bak")).toBe(size("mnemosyne_history.lua"))
  end)

  it("a file that lost most of its runs does not replace the backup", function()
    clean(); start()
    climbs(40); M._historySave()
    local full = size("mnemosyne_history.lua.bak")
    M.history.offers, M.history.claims = {}, {}
    clock = clock + 400; M._historySave()
    expect(size("mnemosyne_history.lua") < full / 2).toBeTrue()
    expect(size("mnemosyne_history.lua.bak")).toBe(full)
    expect(heard("The backup stays")).toBeTrue()
  end)

  it("a save that failed is said, and the backup is not touched", function()
    clean(); start()
    climbs(3); M._historySave()
    local full = size("mnemosyne_history.lua.bak")
    failSave = "mnemosyne_history.lua"
    climbs(9); clock = clock + 400; M._historySave()
    failSave = nil
    expect(heard("The run history was not saved")).toBeTrue()
    expect(heard("No space left on device")).toBeTrue()
    expect(size("mnemosyne_history.lua.bak")).toBe(full)
  end)

  it("an older Mudlet's table.save answers nothing: that is a good save", function()
    clean(); start()
    local s = table.save
    table.save = function(p, t) s(p, t) end
    climbs(3); M._historySave()
    table.save = s
    expect(#said).toBe(0)
    expect(size("mnemosyne_history.lua.bak")).toBe(size("mnemosyne_history.lua"))
  end)
end)
end)

failSave = nil
clean()
os.remove((HOME:gsub("_levi_hist$", "")))
io.open, io.exists, table.save, table.load = realOpen, realExists, realSave, realLoad
for name, s in pairs(SAVED) do _G[name] = s.v end
if not ok then error(err, 0) end
