--- test_history_file.lua -- the run history is in its own file only (v4.7.596), that file has a backup,
--- and it holds only the open climb: the closed ones go to an archive for each season (v4.7.599).
---
--- The user, 2026-12-03: "aconfig artefact scan froze mudlet". The list reader saved the profile once for
--- each row, and each save wrote the whole run history (6.5 MB) a second time, into the `ataxia` file.
--- After that the history file itself was still 7.1 MB, written whole at each boon screen (0.42 s).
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
local FILES = { "ataxia", "ataxia.bak", "mnemosyne_history.lua", "mnemosyne_history.lua.bak", "mnemosyne_boons.lua",
  "mnemosyne_archive_s2.jsonl", "mnemosyne_archive_s3.jsonl", "andb", "andb.bak", "andb.damaged", "ataxia.damaged" }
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
  -- The settings files (ataxia, ataxia.bak) are Mudlet's list of tables: the loader wants [1] a table.
  local s = (p:match("ataxia$") or p:match("ataxia%.bak$")) and ("return {" .. text(t) .. "}") or ("return " .. text(t))
  local f = assert(io.open(flat(p), "w"))
  f:write(s)
  f:close()
  return true
end
table.load = function(p, into)
  local d = dofile(flat(p)) or {}
  if p:match("ataxia$") or p:match("ataxia%.bak$") then d = d[1] or {} end
  for k, v in pairs(d) do into[k] = v end
end
io.exists = function(p)
  local f = io.open(flat(p), "r")
  if f then f:close() end
  return f ~= nil
end
local realOpen = io.open
local failOpen -- a part of a path that cannot be opened for appending
io.open = function(p, mode)
  if failOpen and type(p) == "string" and p:find(failOpen, 1, true) and tostring(mode):sub(1, 1) == "a" then
    return nil, p .. ": Permission denied"
  end
  return realOpen(type(p) == "string" and flat(p) or p, mode)
end
-- The loader's verdict reads as dofile does (loadfile, 001_Save_Load_Settings checkSaveFile): the same files.
local realLoadfile = loadfile
setGlobal("loadfile", function(p) return realLoadfile(type(p) == "string" and flat(p) or p) end)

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

-- The blocks of an archive file: { run, season, rows, lines }.
local function blocks(season)
  local out, cur = {}, nil
  local f = io.open(path("mnemosyne_archive_s" .. season .. ".jsonl"), "rb")
  if not f then return out end
  for line in f:lines() do
    local rows, run, s = line:match('^{"at":%d+,"block":"run","rows":(%d+),"run":(%d+),"season":(%d+)}$')
    if rows then
      cur = { rows = tonumber(rows), run = tonumber(run), season = tonumber(s), lines = {} }
      out[#out + 1] = cur
    elseif cur then
      cur.lines[#cur.lines + 1] = line
    end
  end
  f:close()
  return out
end

local function disk() return dofile(path("mnemosyne_history.lua")) end

-- One row in the open climb, as the parsers record it.
local function offer(name) M.history.offers[#M.history.offers + 1] = { run = M.history.run, ripple = 1, name = name } end

local ok, err = pcall(function()
describe("the settings save leaves the run history to its own file", function()
  it("the settings file has the other tower settings, and no history", function()
    clean(); start()
    climbs(50)
    M._historySave()
    M.marker = "kept"
    ataxia_saveSettings(false)
    local d = dofile(path("ataxia"))[1]
    expect(d.mnemosyne.marker).toBe("kept")
    expect(d.settings.class).toBe("Magi")
    expect(d.mnemosyne.history).toBeNil()
    expect(size("ataxia") < size("mnemosyne_history.lua") / 5).toBeTrue()
    expect(#M.history.offers).toBe(50)          -- the live table is untouched
  end)
end)

describe("the history file holds the open climb; the closed ones go to the archive", function()
  it("the first start moves every closed climb, once, and says so", function()
    clean(); start()
    climbs(50)
    M._historySave()
    start()
    expect(M.history.run).toBe(50)
    expect(#M.history.offers).toBe(1)
    expect(#M.history.claims).toBe(1)
    expect(#disk().offers).toBe(1)
    local b = blocks(2)
    expect(#b).toBe(49)
    expect(b[1].run).toBe(1)
    expect(b[1].rows).toBe(2)
    expect(#b[1].lines).toBe(2)
    expect(b[1].lines[1]).toContain('"kind":"offer"')
    expect(b[1].lines[2]).toContain('"kind":"claim"')
    expect(heard("49")).toBeTrue()
    start()                                     -- nothing more to move
    expect(#blocks(2)).toBe(49)
    expect(#said).toBe(0)
  end)

  it("a new climb moves the one before it, into the file of its season", function()
    clean(); start()
    M.SEASON_STARTS = { { season = 3, year = 2099, month = 1, day = 1 } }
    M._historySave()
    M._historyNewRun(); offer("A")              -- run 1, season 2 by the date
    M._historyNewRun(); offer("B")              -- run 2: run 1 goes to s2
    expect(#blocks(2)).toBe(1)
    expect(#M.history.offers).toBe(1)
    M.history.seasonSet = 3
    M._historyNewRun(); offer("C")              -- run 3, season 3: run 2 (season 2) goes to s2
    M._historyNewRun()                          -- run 4: run 3 goes to s3
    expect(#blocks(2)).toBe(2)
    local s3 = blocks(3)
    expect(#s3).toBe(1)
    expect(s3[1].run).toBe(3)
    expect(s3[1].season).toBe(3)
    expect(s3[1].lines[1]).toContain('"name":"C"')
    expect(M.history.runSeasons[4]).toBe(3)
    expect(M.history.runSeasons[3]).toBeNil()   -- archived: its season is in the block
    expect(#M.history.offers).toBe(0)
  end)

  it("an archive that cannot be written keeps the rows here, and says so", function()
    clean(); start()
    M.SEASON_STARTS = { { season = 3, year = 2099, month = 1, day = 1 } }
    M._historySave()
    M._historyNewRun(); offer("A")
    failOpen = "mnemosyne_archive"
    M._historyNewRun(); offer("B")
    failOpen = nil
    expect(heard("were not archived")).toBeTrue()
    expect(#M.history.offers).toBe(2)
    expect(disk().run).toBe(2)                  -- the new run number is saved all the same
    M._historyNewRun()
    expect(#blocks(2)).toBe(2)
    expect(#M.history.offers).toBe(0)
  end)

  it("a client that dies between the two writes appends the block again: a reader keeps the last", function()
    clean(); start()
    climbs(3)
    M._historySave()
    failSave = "mnemosyne_history.lua"          -- the archive is written, this file is not
    M._historyTidy(true)
    failSave = nil
    expect(#blocks(2)).toBe(2)
    start()
    local b = blocks(2)
    expect(#b).toBe(4)
    expect(b[3].run).toBe(1)
    expect(#b[3].lines).toBe(b[3].rows)
    expect(#M.history.offers).toBe(1)
  end)

  it("a row is plain JSON with sorted keys", function()
    start()
    expect(M._json({ run = 7, name = 'Say "hi"\n\\ \1', echoes = 2, fromList = true, ripple = 1.5 }))
      .toBe('{"echoes":2,"fromList":true,"name":"Say \\"hi\\"\\n\\\\ \\u0001","ripple":1.5,"run":7}')
  end)

  it("a boon offered in a closed climb still has its text, from the catalogue", function()
    clean(); start()
    M.history.boonLibrary["Hawk Eyes"] = { description = "See far.", rarity = "rare" }
    local r, d = M._histBoonInfo("Hawk Eyes")
    expect(r).toBe("rare")
    expect(d).toBe("See far.")
  end)
end)

describe("a settings file from before v4.7.596 holds an old copy of the history", function()
  it("the copy does not take the run number or the climb back", function()
    clean(); start()
    climbs(3)
    M.history.climb = { run = 3, ripple = 36, paused = true }
    M._historySave()
    write("ataxia", "return {" .. text({ settings = { class = "Bard" }, mnemosyne = { history =
      { run = 2, climb = { run = 2, ripple = 5 }, claims = { { run = 2, name = "Old" } }, offers = {} } } }) .. "}")
    start()
    expect(ataxia.settings.class).toBe("Bard")  -- the file was read
    expect(M.history.run).toBe(3)
    expect(M.history.climb.ripple).toBe(36)
    expect(M.history.climb.paused).toBeTrue()
    expect(M.history.claims[1].name).toBe("Hawk Eyes")
  end)

  it("with no history file the copy is taken: its closed climbs to the archive, the rest to the file", function()
    clean()
    write("ataxia", "return {" .. text({ settings = {}, mnemosyne = { history =
      { run = 2, claims = { { run = 1, name = "Older" }, { run = 2, name = "Old" } }, offers = {}, affixes = {},
        library = {}, boonLibrary = {} } } }) .. "}")
    start()
    expect(M.history.run).toBe(2)
    expect(#M.history.claims).toBe(1)
    expect(M.history.claims[1].name).toBe("Old")
    expect(disk().run).toBe(2)
    local b = blocks(2)
    expect(#b).toBe(1)
    expect(b[1].lines[1]).toContain('"name":"Older"')
  end)
end)

describe("the history file has a backup", function()
  it("a file cut short by a power failure: the backup is read, and said", function()
    clean(); start()
    climbs(4)
    M._historySave()
    start()                                     -- the closed climbs go; the backup is the small file
    expect(size("mnemosyne_history.lua.bak")).toBe(size("mnemosyne_history.lua"))
    for _, broken in ipairs({ "return {[\"run\"]=4,[\"offers\"]={[1]=", "", string.rep("\0", 400) }) do
      write("mnemosyne_history.lua", broken)
      start()
      expect(M.history.run).toBe(4)
      expect(#M.history.offers).toBe(1)
      expect(heard("Its backup is in use")).toBeTrue()
    end
  end)

  it("a sound file is read, and nothing is said about a backup", function()
    clean(); start()
    climbs(4); M._historySave()
    start()
    expect(M.history.run).toBe(4)
    expect(heard("backup")).toBeFalse()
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

  it("a history with no climb does not replace the backup", function()
    clean(); start()
    climbs(3); M._historySave()
    local full = size("mnemosyne_history.lua.bak")
    M.history = { run = 0, offers = {}, claims = {}, affixes = {}, library = {}, boonLibrary = {}, runSeasons = {} }
    clock = clock + 400; M._historySave()
    expect(size("mnemosyne_history.lua.bak")).toBe(full)
  end)

  it("an older run number than the last backup does not replace it, and is said", function()
    clean(); start()
    climbs(5); M._historySave()
    local full = size("mnemosyne_history.lua.bak")
    M.history.run = 3
    clock = clock + 400; M._historySave()
    expect(size("mnemosyne_history.lua.bak")).toBe(full)
    expect(heard("older run number")).toBeTrue()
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

failSave, failOpen = nil, nil
clean()
os.remove((HOME:gsub("_levi_hist$", "")))
io.open, io.exists, table.save, table.load = realOpen, realExists, realSave, realLoad
for name, s in pairs(SAVED) do _G[name] = s.v end
if not ok then error(err, 0) end
