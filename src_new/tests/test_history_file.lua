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
  "mnemosyne_archive_s2.jsonl", "mnemosyne_archive_s3.jsonl", "andb", "andb.bak", "andb.damaged", "ataxia.damaged",
  "mnemosyne_archive_s33.jsonl", "mnemosyne_archive_s40.jsonl", "mnemosyne_history.lua.older" }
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
    M._setSeasonStarts({ { season = 3, year = 2099, month = 1, day = 1 } })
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
    expect(M._archiveMaxRun()).toBe(3)          -- read once at load (0), then raised by each append
    local _, runs = M._archiveMaxRun()          -- and the set of runs in the archive, the same way
    expect(runs[1] and runs[2] and runs[3]).toBeTrue()
    expect(runs[4]).toBeNil()
  end)

  it("an archive that cannot be written keeps the rows here, and says so", function()
    clean(); start()
    M._setSeasonStarts({ { season = 3, year = 2099, month = 1, day = 1 } })
    M._historySave()
    M._historyNewRun(); offer("A")
    failOpen = "mnemosyne_archive"
    M._historyNewRun(); offer("B")
    failOpen = nil
    expect(heard("were not archived")).toBeTrue()
    expect(heard("next start of Mudlet")).toBeTrue()
    expect(#M.history.offers).toBe(2)
    expect(disk().run).toBe(2)                  -- the new run number is saved all the same
    said = {}
    M._historyNewRun()                          -- the same session: no second try (each try encodes every climb)
    expect(#blocks(2)).toBe(0)
    expect(#M.history.offers).toBe(2)
    expect(#said).toBe(0)
    start()                                     -- the next start of Mudlet tries again
    expect(#blocks(2)).toBe(2)
    expect(#M.history.offers).toBe(0)
  end)

  it("an archive whose last line was cut gets the next block on a line of its own", function()
    clean()
    write("mnemosyne_archive_s2.jsonl", '{"at":1,"block":"run","rows":2,"run":0,"season":2}\n{"kind":"offer","na')
    start()
    climbs(3)
    M._historySave()
    start()
    local b = blocks(2)
    expect(#b).toBe(3)
    expect(b[2].run).toBe(1)
    expect(#b[2].lines).toBe(b[2].rows)
    expect(b[3].run).toBe(2)
  end)

  it("a history older than the archive goes on above the archive's highest run", function()
    clean()
    write("mnemosyne_archive_s2.jsonl",
      '{"at":1,"block":"run","rows":1,"run":7,"season":2}\n{"kind":"offer","name":"A","ripple":1,"run":7}\n')
    start()                                     -- no history file: it was lost, and the archive has run 7
    expect(M.history.run).toBe(8)
    expect(heard("older than its archive")).toBeTrue()
    expect(disk().run).toBe(8)                  -- saved at once
    said = {}
    M._historyNewRun()
    expect(M.history.run).toBe(9)
    expect(#said).toBe(0)
  end)

  -- The review of v4.7.602: the floor read only the last 256 KB of seasons 1 to the highest known + 1.
  it("the floor finds the highest run behind a block longer than its last 256 KB", function()
    clean()
    local rows = {}
    for i = 1, 1400 do
      rows[i] = '{"description":"' .. string.rep("x", 200) .. '","kind":"offer","name":"A","ripple":' .. i .. ',"run":7}'
    end
    write("mnemosyne_archive_s2.jsonl",
      '{"at":1,"block":"run","rows":1400,"run":7,"season":2}\n' .. table.concat(rows, "\n") .. "\n")
    expect(size("mnemosyne_archive_s2.jsonl") > 256 * 1024).toBeTrue()
    start()
    expect(M.history.run).toBe(8)
  end)

  it("the floor finds a high run before an old file that was archived a second time at the end", function()
    clean()
    local parts = { '{"at":1,"block":"run","rows":1,"run":9,"season":2}', '{"kind":"offer","name":"A","ripple":1,"run":9}' }
    for run = 1, 4 do                         -- an old history came back, and its climbs went to the end again
      parts[#parts + 1] = '{"at":2,"block":"run","rows":400,"run":' .. run .. ',"season":2}'
      for i = 1, 400 do
        parts[#parts + 1] = '{"description":"' .. string.rep("y", 200) .. '","kind":"offer","name":"B","ripple":' .. i
          .. ',"run":' .. run .. '}'
      end
    end
    write("mnemosyne_archive_s2.jsonl", table.concat(parts, "\n") .. "\n")
    expect(size("mnemosyne_archive_s2.jsonl") > 300 * 1024).toBeTrue()
    start()
    expect(M.history.run).toBe(10)
  end)

  it("the floor finds an archive of a season set by hand, and one that only the folder lists", function()
    clean()
    write("mnemosyne_archive_s33.jsonl",   -- v4.7.599 took any number for `mnem season <n>`
      '{"at":1,"block":"run","rows":1,"run":9,"season":33}\n{"kind":"offer","name":"A","ripple":1,"run":9}\n')
    write("mnemosyne_history.lua", "return " .. text({ run = 3, seasonSet = 33,
      offers = { { run = 3, ripple = 1, name = "Hawk Eyes" } } }))
    start()
    expect(M.history.run).toBe(10)
    write("mnemosyne_archive_s40.jsonl",   -- no climb and no setting names it any more
      '{"at":1,"block":"run","rows":1,"run":11,"season":40}\n{"kind":"offer","name":"A","ripple":1,"run":11}\n')
    setGlobal("lfs", { dir = function()
      local names, i = { ".", "..", "mnemosyne_archive_s40.jsonl", "mnemosyne_history.lua" }, 0
      return function() i = i + 1; return names[i] end
    end })
    local okStart, errStart = pcall(start)
    _G.lfs = SAVED.lfs.v -- before anything can stop the test
    if not okStart then error(errStart, 0) end
    expect(M.history.run).toBe(12)
  end)

  it("a client that dies between the two writes appends the block again: the reader keeps one", function()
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
      os.remove(path("mnemosyne_history.lua.older"))
      write("mnemosyne_history.lua", broken)
      start()
      expect(M.history.run).toBe(4)
      expect(#M.history.offers).toBe(1)
      expect(heard("Its backup is in use")).toBeTrue()
      -- the load writes the file at once, so a cut file is kept for a person to look at (review of v4.7.602)
      expect(size("mnemosyne_history.lua.older")).toBe(#broken > 0 and #broken or nil)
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
    expect(heard("The run history is older than its backup (run 3, save ")).toBeTrue()
    expect(heard("; the backup: run 5, save ")).toBeTrue()
  end)

  -- The second review of v4.7.602: a sync within one climb puts back the same run. Each save counts up
  -- `history.saves`; of two files of one run, the one with fewer saves is older.
  it("the same run with fewer saves does not replace the backup, and is said", function()
    clean(); start()
    M._setSeasonStarts({ { season = 3, year = 2099, month = 1, day = 1 } })
    M._historyNewRun(); offer("A")
    clock = clock + 400; M._historySave()
    local full = size("mnemosyne_history.lua.bak")
    M.history.saves = 0                                           -- the next save is save 1
    clock = clock + 400; M._historySave()
    expect(size("mnemosyne_history.lua.bak")).toBe(full)
    expect(heard("The run history is older than its backup (run 1, save 1, 1 offer(s) in its climb; the backup: run 1, save ")).toBeTrue()
  end)

  it("a sync within one climb that took only a claim back: the file with fewer saves gives way", function()
    clean(); start()
    M._setSeasonStarts({ { season = 3, year = 2099, month = 1, day = 1 } })
    M._historyNewRun(); offer("A"); M._historySave()
    local f = assert(io.open(path("mnemosyne_history.lua"), "rb")); local earlier = f:read("*a"); f:close()
    M.history.claims[#M.history.claims + 1] = { run = M.history.run, ripple = 1, name = "A", echoes = 1 }
    clock = clock + 400; M._historySave()                         -- the backup has the claim
    write("mnemosyne_history.lua", earlier)                       -- the same run and the same offers
    start()
    expect(#M.history.claims).toBe(1)
    expect(heard("The run history file is older than its backup")).toBeTrue()
  end)

  it("a backup with no run does not stop the load (the rest of the script runs)", function()
    clean(); start()
    write("mnemosyne_history.lua.bak", "return " .. text({ offers = { { ripple = 1, name = "X" } } }))
    write("mnemosyne_history.lua", "return " .. text({ run = 0, offers = { { ripple = 1, name = "Y" } } }))
    local ok2, err2 = pcall(start)
    expect(err2).toBeNil()
    expect(ok2).toBeTrue()
    expect(M.history.offers[1].name).toBe("Y")                    -- a backup with no run is not newer
  end)

  it("a sync within one climb: the backup with more offers is in use, and the file is written at once", function()
    clean(); start()
    M._setSeasonStarts({ { season = 3, year = 2099, month = 1, day = 1 } })
    M._historyNewRun(); offer("A"); M._historySave()
    offer("B"); clock = clock + 400; M._historySave()             -- the backup: run 1, A and B
    write("mnemosyne_history.lua", "return " .. text({ run = 1, offers = { { run = 1, ripple = 1, name = "A" } } }))
    start()
    expect(#M.history.offers).toBe(2)
    -- this file is from before the save count: the offers of the open climb decide
    expect(heard("older than its backup (run 1, 1 offer(s) in its climb; the backup: run 1, save ")).toBeTrue()
    expect(#disk().offers).toBe(2)                                -- written at the load, not at the next save
    expect(dofile(path("mnemosyne_history.lua.older")).offers[1].name).toBe("A")
  end)

  -- The second review of v4.7.602: a sync that puts back the archive too. A closed climb of the older file
  -- that the archive lacks goes with the backup into the archive; it was in no file before.
  it("a closed climb of the older file that the archive lacks is carried to the archive", function()
    clean(); start()
    M._setSeasonStarts({ { season = 3, year = 2099, month = 1, day = 1 } })
    M._historySave()
    local archive2
    for i = 1, 5 do
      M._historyNewRun(); offer("Climb " .. i)
      if i == 3 then                                              -- the archive has runs 1 and 2
        local f = assert(io.open(path("mnemosyne_archive_s2.jsonl"), "rb")); archive2 = f:read("*a"); f:close()
      end
    end
    clock = clock + 400; M._historySave()                         -- the backup has run 5
    write("mnemosyne_archive_s2.jsonl", archive2)
    write("mnemosyne_history.lua", "return " .. text({ run = 3, runSeasons = { [3] = 3 },
      offers = { { run = 3, ripple = 1, name = "Climb 3" } } }))
    start()
    expect(M.history.run).toBe(5)
    expect(M.history.offers[1].name).toBe("Climb 5")
    expect(#M.history.offers).toBe(1)                             -- run 3 went on to the archive
    expect(heard("1 rows of closed climbs that the archive did not have")).toBeTrue()
    local runs = {}
    for _, b in ipairs(blocks(2)) do runs[#runs + 1] = b.run end
    expect(table.concat(runs, ",")).toBe("1,2")
    expect(#blocks(3)).toBe(1)                                    -- in the season that the older file names
    expect(blocks(3)[1].run).toBe(3)
    expect(blocks(3)[1].lines[1]:find('"name":"Climb 3"', 1, true) ~= nil).toBeTrue()
  end)

  it("carried rows go before the open climb's rows while the archive cannot take them", function()
    clean(); start()
    M._setSeasonStarts({ { season = 3, year = 2099, month = 1, day = 1 } })
    M._historySave()
    for i = 1, 2 do M._historyNewRun(); offer("Climb " .. i) end
    clock = clock + 400; M._historySave()                         -- the backup: run 2; the archive: run 1
    write("mnemosyne_archive_s2.jsonl", "")
    write("mnemosyne_history.lua", "return " .. text({ run = 1, offers = { { run = 1, ripple = 1, name = "Climb 1" } } }))
    failOpen = "mnemosyne_archive"
    local ok2, err2 = pcall(start)
    failOpen = nil
    if not ok2 then error(err2, 0) end
    expect(#M.history.offers).toBe(2)
    expect(M.history.offers[1].name).toBe("Climb 1")              -- a reader takes the last text of a boon
    expect(M.history.offers[2].name).toBe("Climb 2")
  end)

  it("a closed climb that the backup holds too (an archive that could not be written) is not carried twice", function()
    clean(); start()
    M._setSeasonStarts({ { season = 3, year = 2099, month = 1, day = 1 } })
    M._historySave()
    failOpen = "mnemosyne_archive"
    for i = 1, 3 do M._historyNewRun(); offer("Climb " .. i) end -- runs 1 and 2 stay in the file and the backup
    clock = clock + 400; M._historySave()                         -- the backup: run 3, three offers
    write("mnemosyne_history.lua", "return " .. text({ run = 2, offers = {
      { run = 1, ripple = 1, name = "Climb 1" }, { run = 2, ripple = 1, name = "Climb 2" } } }))
    local ok2, err2 = pcall(start)
    failOpen = nil
    if not ok2 then error(err2, 0) end
    expect(M.history.run).toBe(3)
    expect(#M.history.offers).toBe(3)
    expect(heard("rows of closed climbs")).toBeFalse()
  end)

  -- The review of v4.7.602: the archive floor raised an older file to the run of its backup, so the guard
  -- (`run < bakRun`) passed, and the open climb, which only the backup still held, was in no file.
  it("a history that a sync put back is older than its backup: the backup is in use, and no climb is lost", function()
    clean(); start()
    M._setSeasonStarts({ { season = 3, year = 2099, month = 1, day = 1 } })
    M._historySave()
    for i = 1, 5 do M._historyNewRun(); offer("Climb " .. i) end -- run 5 is open; runs 1 to 4 are in the archive
    clock = clock + 400; M._historySave()                         -- the backup has run 5
    write("mnemosyne_history.lua", "return " .. text({ run = 3, offers = { { run = 3, ripple = 1, name = "Climb 3" } } }))
    start()                                                       -- Mudlet was closed while the sync ran
    expect(M.history.run).toBe(5)
    expect(M.history.offers[1].name).toBe("Climb 5")
    expect(heard("older than its backup")).toBeTrue()
    expect(heard("older than its archive")).toBeFalse()
    expect(dofile(path("mnemosyne_history.lua.older")).run).toBe(3) -- the older file is kept, not deleted
    clock = clock + 400; M._historySave()
    expect(dofile(path("mnemosyne_history.lua.bak")).offers[1].name).toBe("Climb 5")
    expect(#blocks(2)).toBe(4)                                    -- run 3 is not archived twice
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
