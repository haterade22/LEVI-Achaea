--- test_settings_damaged_file.lua -- a settings file that exists but does not load (2026-12-03).
---
--- Before: the loader took a file because it existed. A cut or empty file then gave defaults, and the next
--- save copied the bad file over the good `.bak` and wrote the defaults over the file: both copies gone.
--- Now a file that does not load falls back to its `.bak`, the save never copies it over the `.bak`, and
--- it is kept as `<name>.damaged`.
---
--- The real settings save and loader (001) run here, on real files in a temporary folder. `table.save`
--- and `table.load` work like Mudlet's (mudlet-lua Other.lua): the file is `return {<table>, ...}`,
--- the load is a dofile, so a cut file raises and an empty one loads nothing without an error.

require("mock_mudlet")

local SCRIPT = "src_new/scripts/levi_ataxia/levi/ataxia/001_Save_Load_Settings.lua"
local SAVED = {}
local function setGlobal(name, value)
  if SAVED[name] == nil then SAVED[name] = { v = _G[name] } end
  _G[name] = value
end
local realSave, realLoad, realExists, realOpen = table.save, table.load, io.exists, io.open

-- A writable place on every runtime (test_fight_log.lua): lua5.1's os.tmpname() can name the drive root.
local BASE = os.tmpname()
if BASE:sub(1, 1) == "\\" and BASE:sub(2, 2) ~= "\\" then
  local d = os.getenv("TEMP") or os.getenv("TMP")
  if d then BASE = d .. BASE end
end
os.remove(BASE)
local HOME = BASE:gsub("%.+$", "") .. "_levi_dmg"
-- The script asks for <home><sep><name>; the files are <HOME><name>, so the test needs no folder.
local function flat(p)
  if p:sub(1, #HOME) == HOME then
    local rest = p:sub(#HOME + 1)
    if rest:sub(1, 1) == "/" or rest:sub(1, 1) == "\\" then return HOME .. rest:sub(2) end
  end
  return p
end
local function path(name) return HOME .. name end
local SEP = HOME:sub(1, 1) == "/" and "/" or "\\" -- the script's own rule

local NAMES = { "ataxia", "basher", "basherpaths", "andb", "extractLocations", "slcconfig" }
local function clean()
  for _, n in ipairs(NAMES) do
    for _, ext in ipairs({ "", ".bak", ".damaged", ".bak.bak", ".damaged.bak" }) do os.remove(path(n .. ext)) end
  end
end

local function text(v)
  if type(v) ~= "table" then return type(v) == "string" and string.format("%q", v) or tostring(v) end
  local o = {}
  for k, x in pairs(v) do
    if type(x) ~= "function" then o[#o + 1] = "[" .. text(k) .. "]=" .. text(x) end
  end
  return "{" .. table.concat(o, ",") .. "}"
end
local cutSave -- a name: table.save writes only the first half of that file (a client stopped in the write)
local emptySave -- a name: table.save writes an EMPTY file (a write that never got its bytes out)
table.save = function(p, t)
  local s = "return {" .. text(t) .. "}"
  if cutSave and p:find(cutSave, 1, true) then s = s:sub(1, math.floor(#s / 2)) end
  if emptySave and p:sub(-#emptySave) == emptySave then s = "" end
  local f = assert(realOpen(flat(p), "w"))
  f:write(s)
  f:close()
  return true
end
-- copied from Mudlet 5.1.1 Other.lua (table.unpickle); restored at the end of the file
local realUnpickle = table.unpickle
local function mudletUnpickle( t, tables, tcopy, pickled )
  pickled = pickled or {}
  pickled[t] = tcopy
  for i, v in pairs( t ) do
    local i2 = i
    if type( i ) == "table" then
      local pointer = tables[ i[1] ]
      if pickled[pointer] then
        i2 = pickled[pointer]
      else
        i2 = {}
        mudletUnpickle( pointer, tables, i2, pickled )
      end
    end
    local v2 = v
    if type( v ) == "table" then
      local pointer = tables[ v[1] ]
      if pickled[pointer] then
        v2 = pickled[pointer]
      else
        v2 = {}
        mudletUnpickle( pointer, tables, v2, pickled )
      end
    end
    tcopy[i2] = v2
  end
end
-- Mudlet's: `local tables = dofile(sfile); if tables then table.unpickle(tables[1], ...) end`
table.load = function(p, into)
  local tables = dofile(flat(p))
  if tables then
    for k, v in pairs(tables[1]) do into[k] = v end
  end
end
io.exists = function(p)
  local f = realOpen(flat(p), "r")
  if f then f:close() end
  return f ~= nil
end
io.open = function(p, mode) return realOpen(type(p) == "string" and flat(p) or p, mode) end
-- The verdict reads as dofile does (loadfile, text mode): the same file, through the test's flat path.
local realLoadfile = loadfile
setGlobal("loadfile", function(p) return realLoadfile(type(p) == "string" and flat(p) or p) end)

local function read(name)
  local f = realOpen(path(name), "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end
local function write(name, s)
  local f = assert(realOpen(path(name), "wb"))
  f:write(s)
  f:close()
end
local function disk(name) return dofile(path(name))[1] end
local function cut(name) local s = read(name); write(name, s:sub(1, math.floor(#s / 2))) end

local said = {}
local function heard(s) return table.concat(said, "\n"):find(s, 1, true) ~= nil end
setGlobal("getMudletHomeDir", function() return HOME end)
setGlobal("ataxia_Echo", function(m) said[#said + 1] = m end)
setGlobal("ataxiaEcho", function(m) said[#said + 1] = m end)
setGlobal("ataxiaNDB_Install", function() ataxiaNDB = { installed = true, players = {}, fresh = true } end)
setGlobal("deepcopy", function(src)
  local function copy(s)
    if type(s) ~= "table" then return s end
    local d = {}
    for k, v in pairs(s) do d[copy(k)] = copy(v) end
    return d
  end
  return copy(src)
end)
for _, n in ipairs({ "ataxia", "ataxiaBasher", "ataxiaBasherPaths", "ataxiaNDB", "ataxiaExtraction", "selfLimbDamage",
                     "itemCatalog", "ldm", "_ataxia_backup", "ataxiaTemp", "ataxia_saveSettings", "ataxia_loadSettings",
                     "ataxia_defaultSettings", "ataxia_mapperStub", "ataxiaBasher_berserkersEdgeRevert" }) do
  setGlobal(n, nil)
end

-- What the profile held: every file and its `.bak` are good, and they hold this.
local function goodProfile()
  ataxia = { settings = { class = "Magi", defences = { current = "", defup = { magi = { "x" } }, keepup = {} } } }
  ataxiaBasher = { marker = "basher" }
  ataxiaBasherPaths = { marker = "paths" }
  ataxiaNDB = { installed = true, players = { Keeper = { city = "Mhaldor" } } }
  ataxiaExtraction = { marker = "extraction" }
  selfLimbDamage = { config = { marker = "slc" } }
  _ataxia_backup = {}
  ataxia_saveSettings(false)
  ataxia_saveSettings(false) -- the second save makes each `.bak`
end

-- Mudlet starts: the scripts load (nothing is loaded yet), then the loader runs and saves at its end.
local function start()
  said = {}
  ataxia = { settings = nil }
  ataxiaBasher, ataxiaBasherPaths, ataxiaNDB, ataxiaExtraction = nil, nil, nil, nil
  selfLimbDamage = { config = {} }
  _ataxia_backup = {}
  dofile(SCRIPT)
  ataxia_loadSettings()
end

local ok, err = pcall(function()
describe("a settings file that exists but does not load", function()
  it("a cut settings file: the .bak is read, the bad file is kept, and the .bak stays good", function()
    clean(); dofile(SCRIPT); goodProfile()
    cut("ataxia")
    local bad = read("ataxia")
    start()
    expect(ataxia.settings.class).toBe("Magi")                 -- the .bak was read
    expect(ataxia.settings.defences.defup.magi[1]).toBe("x")
    expect(heard("Save file " .. HOME .. SEP .. "ataxia does not load")).toBeTrue()
    expect(heard("using backup: " .. HOME .. SEP .. "ataxia.bak")).toBeTrue()
    -- the loader's own save: the bad file is kept, not copied over the .bak
    expect(read("ataxia.damaged")).toBe(bad)
    expect(disk("ataxia.bak").settings.class).toBe("Magi")
    expect(disk("ataxia").settings.class).toBe("Magi")         -- the file is good again
    ataxia_saveSettings(false)
    expect(disk("ataxia.bak").settings.defences.defup.magi[1]).toBe("x")
  end)

  it("an empty settings file: the .bak is read (it loaded nothing before, without a word)", function()
    clean(); dofile(SCRIPT); goodProfile()
    write("ataxia", "")
    start()
    expect(ataxia.settings.class).toBe("Magi")
    expect(heard("it is empty")).toBeTrue()
    ataxia_saveSettings(false)
    ataxia_saveSettings(false)
    expect(disk("ataxia.bak").settings.class).toBe("Magi")
  end)

  it("each file of this script: basher, paths, name database, extraction, SLC config", function()
    clean(); dofile(SCRIPT); goodProfile()
    for _, n in ipairs({ "basher", "basherpaths", "andb", "extractLocations", "slcconfig" }) do cut(n) end
    start()
    expect(ataxiaBasher.marker).toBe("basher")
    expect(ataxiaBasherPaths.marker).toBe("paths")
    expect(ataxiaNDB.players.Keeper.city).toBe("Mhaldor")
    expect(ataxiaNDB.fresh).toBeNil()
    expect(ataxiaExtraction.marker).toBe("extraction")
    expect(selfLimbDamage.config.marker).toBe("slc")
    ataxia_saveSettings(false)
    expect(disk("basher.bak").marker).toBe("basher")
    expect(disk("basherpaths.bak").marker).toBe("paths")
    expect(disk("andb.bak").players.Keeper.city).toBe("Mhaldor")
    expect(disk("extractLocations.bak").marker).toBe("extraction")
    expect(disk("slcconfig.bak").marker).toBe("slc")
    for _, n in ipairs({ "basher", "basherpaths", "andb", "extractLocations", "slcconfig" }) do
      expect(read(n .. ".damaged") ~= nil).toBeTrue()
    end
  end)

  it("a cut file with no .bak: kept as .damaged, and the save writes what the session has", function()
    clean(); dofile(SCRIPT); goodProfile()
    cut("ataxia")
    os.remove(path("ataxia.bak"))
    local bad = read("ataxia")
    start()
    expect(read("ataxia.damaged")).toBe(bad)
    expect(type(disk("ataxia").settings)).toBe("table")
    expect(heard("It is kept as " .. HOME .. SEP .. "ataxia.damaged")).toBeTrue()
  end)

  it("a sound profile: nothing is said about a backup, and no .damaged file is made", function()
    clean(); dofile(SCRIPT); goodProfile()
    start()
    expect(ataxia.settings.class).toBe("Magi")
    expect(heard("backup")).toBeFalse()
    expect(heard("does not load")).toBeFalse()
    expect(read("ataxia.damaged")).toBeNil()
  end)

  it("a save cut short: the profile backup keeps what it had, and the save does not stop", function()
    clean(); dofile(SCRIPT); goodProfile()
    cutSave = SEP .. "ataxia"
    local done = pcall(ataxia_saveSettings, false)
    cutSave = nil
    expect(done).toBeTrue()
    expect(_ataxia_backup.ataxia.settings.class).toBe("Magi")
    expect(heard("Profile backup 'ataxia' not updated")).toBeTrue()
    expect(_ataxia_backup.ndb.players.Keeper.city).toBe("Mhaldor") -- the files after it were still read
  end)
end)

-- The review of 2026-12-03, second pass: the verdict must use the loader's reader, the read-back the
-- loader's verdict, and the restore must say what it found.
describe("the loader's own reader decides (2026-12-03)", function()
  -- A %q string keeps a raw 0x1A. Read in text mode (dofile, loadfile) on Windows that byte ends the
  -- file; read "rb" (the old verdict) it does not. Written here in text mode, as table.save does.
  local function writeText(name, s)
    local f = assert(realOpen(path(name), "w"))
    f:write(s)
    f:close()
  end
  local BAD = 'return {{["settings"]={["class"]="Bad"},["note"]="ab\26cd"}}'
  local function textModeCuts()
    writeText("probe1a", BAD)
    local fn = realLoadfile(path("probe1a"))
    os.remove(path("probe1a"))
    return fn == nil
  end

  it("a primary with a raw 0x1A in a string: the .bak is read, and the .bak is not overwritten", function()
    if not textModeCuts() then
      -- This Lua runtime does not end a text-mode read at 0x1A (not the MSVC runtime): the case cannot
      -- be made here. Say so in the run instead of passing on nothing.
      print("  NOTE: this runtime reads 0x1A in text mode; the 0x1A case is NOT RUN here")
      return
    end
    clean(); dofile(SCRIPT); goodProfile()
    writeText("ataxia", BAD)
    local bad = read("ataxia")
    start()
    expect(ataxia.settings.class).toBe("Magi")       -- the .bak was read, not the file dofile cannot read
    expect(heard("using backup: " .. HOME .. SEP .. "ataxia.bak")).toBeTrue()
    expect(read("ataxia.damaged")).toBe(bad)         -- kept, byte for byte
    expect(disk("ataxia.bak").settings.class).toBe("Magi") -- rotateBackup left the .bak alone
  end)

  -- 2026-12-04: the save itself no longer writes such a file. %q (Lua 5.1, and the fake table.save above)
  -- leaves the 0x1A raw; the save escapes it to \026, the same byte inside the string literal.
  it("a saved string with a 0x1A: written as \\026, it loads whole, and the .bak follows the save", function()
    clean(); dofile(SCRIPT); goodProfile()
    ataxia.settings.note = "a\26b"
    ataxia_saveSettings(false)
    ataxia_saveSettings(false)
    for _, n in ipairs({ "ataxia", "ataxia.bak" }) do
      expect(read(n):find("\26", 1, true)).toBeNil()     -- no raw byte on disk
      local chunk = assert(loadfile(path(n)))          -- the text-mode read of table.load
      expect(chunk()[1].settings.note).toBe("a\26b")   -- the byte comes back
    end
    expect(read("ataxia.damaged")).toBeNil()
  end)

  -- An older Mudlet wrote long brackets: there `\026` would be four characters, so such a file stays as written.
  it("a file with a long bracket is not rewritten", function()
    clean(); dofile(SCRIPT); goodProfile()
    local save = table.save
    table.save = function(p, t)
      local f = assert(realOpen(flat(p), "wb"))
      f:write("return {{note=[[a\26b]]}}")
      f:close()
      return true
    end
    ataxia_saveSettings(false)
    table.save = save
    expect(read("ataxia")).toBe("return {{note=[[a\26b]]}}")
  end)

  it("an EMPTY file after the save: the profile backup keeps what it had", function()
    clean(); dofile(SCRIPT); goodProfile()
    expect(_ataxia_backup.ataxia.settings.class).toBe("Magi")
    said = {}
    emptySave = SEP .. "ataxia"
    local done = pcall(ataxia_saveSettings, false)
    emptySave = nil
    expect(done).toBeTrue()
    expect(_ataxia_backup.ataxia.settings ~= nil).toBeTrue() -- it was set to {} before
    expect(_ataxia_backup.ataxia.settings.class).toBe("Magi")
    expect(heard("Profile backup 'ataxia' not updated")).toBeTrue()
    expect(heard("it is empty")).toBeTrue()
  end)

  local function startWithProfileBackup()
    said = {}
    ataxia = { settings = nil }
    ataxiaBasher, ataxiaBasherPaths, ataxiaNDB, ataxiaExtraction = nil, nil, nil, nil
    selfLimbDamage = { config = {} }
    _ataxia_backup = { ataxia = { settings = { class = "Magi" } } }
    dofile(SCRIPT)
    ataxia_loadSettings()
  end

  it("a save and a .bak that do not load: the restore says the file is there, and to reload", function()
    clean(); dofile(SCRIPT); goodProfile()
    cut("ataxia"); cut("ataxia.bak")
    startWithProfileBackup()
    expect(ataxia.settings.class).toBe("Magi")
    expect(heard("Disk save found, but neither it nor its .bak loads")).toBeTrue()
    expect(heard("Disk save not found")).toBeFalse()
    expect(heard("Reload Mudlet after this restore")).toBeTrue()
  end)

  it("no save on disk at all: 'not found', and to reload", function()
    clean(); dofile(SCRIPT)
    startWithProfileBackup()
    expect(heard("Disk save not found")).toBeTrue()
    expect(heard("Reload Mudlet after this restore")).toBeTrue()
  end)

  it("the old saved ids (ataxia.bals.handler, ataxiaBasher.swarmDevourTimerId) are cleared by the load", function()
    clean(); dofile(SCRIPT)
    ataxia = { settings = { class = "Magi", defences = { current = "", defup = {}, keepup = {} } },
               bals = { handler = 7, get = { "bal" } } }
    ataxiaBasher = { marker = "basher", swarmDevourTimerId = 9 }
    ataxiaBasherPaths, ataxiaNDB, ataxiaExtraction = nil, nil, nil
    selfLimbDamage = { config = {} }
    _ataxia_backup = {}
    ataxia_saveSettings(false)
    expect(disk("ataxia").bals.handler).toBe(7) -- an old save holds them
    expect(disk("basher").swarmDevourTimerId).toBe(9)
    start()
    expect(ataxia.bals.get[1]).toBe("bal")       -- the rest of the table came back
    expect(ataxia.bals.handler).toBeNil()
    expect(ataxiaBasher.marker).toBe("basher")
    expect(ataxiaBasher.swarmDevourTimerId).toBeNil()
  end)
end)

-- Third pass (2026-12-03): valid Lua that table.load rejects. checkSaveFile must call it damaged.
-- The files here are in Mudlet's real pickled format ({N} = the Nth table of the list), and
-- table.unpickle / table.load are Mudlet's (copied from Mudlet 5.1.1 Other.lua).
describe("a primary that is valid Lua but that table.load rejects (2026-12-03)", function()
  local GOOD = 'return {{["settings"]={2}},{["class"]="Magi"}}'
  local function withMudletLoad(fn)
    local saveLoad = table.load
    table.unpickle = mudletUnpickle
    table.load = function(p, into)
      local tables = dofile(flat(p))
      if tables then table.unpickle(tables[1], tables, into) end
    end
    local okR, errR = pcall(fn)
    table.load, table.unpickle = saveLoad, realUnpickle
    if not okR then error(errR, 0) end
  end
  local function case(bad)
    clean(); dofile(SCRIPT)
    write("ataxia", bad)
    write("ataxia.bak", GOOD)
    withMudletLoad(function()
      said = {}
      ataxia = { settings = nil }
      ataxiaBasher, ataxiaBasherPaths, ataxiaNDB, ataxiaExtraction = nil, nil, nil, nil
      selfLimbDamage = { config = {} }
      _ataxia_backup = {}
      dofile(SCRIPT)
      ataxia_loadSettings()
    end)
    expect(ataxia.settings.class).toBe("Magi")
    expect(heard("using backup: " .. HOME .. SEP .. "ataxia.bak")).toBeTrue()
    expect(read("ataxia.bak")).toBe(GOOD)
  end

  it("a dangling {N} reference: the .bak is loaded and stays", function()
    case('return {{["settings"] = {9},},\n}')
  end)

  it("an outer [1] that is no table: the .bak is loaded and stays", function()
    case("return {5}")
  end)
end)
end)

cutSave = nil
clean()
os.remove(BASE)
io.open, io.exists, table.save, table.load = realOpen, realExists, realSave, realLoad
table.unpickle = realUnpickle
for name, s in pairs(SAVED) do _G[name] = s.v end
if not ok then error(err, 0) end
