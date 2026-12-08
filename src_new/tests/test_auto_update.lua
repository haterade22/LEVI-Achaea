--- test_auto_update.lua -- SYSUPDATE keeps a copy of what it removes
--
-- Player report, 2026-11-03: an update removed their edits, and they stopped updating. An update
-- uninstalls the package, so it saves the settings and the profile first. Mudlet refuses the
-- uninstall while that save runs, and the save runs on a background thread.

local mock = require("mock_mudlet")

local TMP = (os.getenv("TEMP") or os.getenv("TMP") or ".") .. "/levi_test_update_" .. os.time()
  .. tostring({}):gsub("%W", "") -- two sessions can start the suite in the same second
local DIR = TMP .. "/sysupdate_backups"
-- Windows' mkdir makes the parents, and has no -p. Everywhere else needs -p.
if package.config:sub(1, 1) == "\\" then
  os.execute('mkdir "' .. DIR:gsub("/", "\\") .. '"')
else
  os.execute('mkdir -p "' .. DIR .. '"')
end

local realHome = getMudletHomeDir
getMudletHomeDir = function() return TMP end
function ataxia_Echo() end
ataxia = ataxia or {}
ataxiaVersion = "1.0.0"

dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/021_Auto_Update.lua")

-- Named after the package since vNEXT (Mike, 2026-12-08): see ataxia.updater.downloadPath.
local PACKAGE = TMP .. "/Book_of_Leviticus.mpackage"

local calls, timers, saveResult, uninstallResults, echoes
local realCecho, realTimer = cecho, tempTimer

local function write(path, text)
  local f = assert(io.open(path, "w"))
  f:write(text)
  f:close()
end

local function read(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local text = f:read("*all")
  f:close()
  return text
end

local function reset()
  calls, timers, echoes, uninstallResults = {}, {}, {}, {}
  for i = 1, 4 do os.remove(DIR .. "/backup_" .. i .. ".xml") end
  saveResult = function(folder, name)
    local path = folder .. "/" .. name .. ".xml"
    write(path, "new")
    return true, path
  end
  ataxia_saveSettings = function() calls[#calls + 1] = "settings" end
  saveProfile = function(folder, name)
    calls[#calls + 1] = "profile"
    return saveResult(folder, name)
  end
  uninstallPackage = function(name)
    calls[#calls + 1] = "uninstall " .. name
    local r = table.remove(uninstallResults, 1)
    if r then return nil, r end
    return true
  end
  installPackage = function(path) calls[#calls + 1] = "install " .. path end
  tempTimer = function(delay, code) timers[#timers + 1] = code end
  cecho = function(text) echoes[#echoes + 1] = text end
  ataxia.updater.packageFile = PACKAGE
  ataxia.updater.latestKnown = nil
end

-- Runs every timer in order, as the time passes, including timers that those timers start.
local function runTimers()
  local i = 1
  while i <= #timers do
    assert(loadstring(timers[i]))()
    i = i + 1
  end
end

local function downloaded()
  write(PACKAGE, "package")
  ataxia.updater.onDownloadDone(nil, PACKAGE)
end

local function echoed(fragment)
  for _, text in ipairs(echoes) do
    if text:find(fragment, 1, true) then return true end
  end
  return false
end

describe("SYSUPDATE keeps a copy of what it removes", function()
  it("saves the settings, then the profile, before it uninstalls", function()
    reset()
    downloaded()
    expect(calls[1]).toBe("settings")
    expect(calls[2]).toBe("profile")
    expect(#calls).toBe(2) -- no uninstall in the same pass: the background save has only started
    runTimers()
    expect(calls[3]).toBe("uninstall Levi_Ataxia")
    expect(calls[4]).toBe("install " .. PACKAGE)
  end)

  it("saves to its own folder, never to current/, which Mudlet loads at start-up", function()
    reset()
    local folder, name
    saveResult = function(f, n)
      folder, name = f, n
      write(f .. "/" .. n .. ".xml", "new")
      return true, f .. "/" .. n .. ".xml"
    end
    downloaded()
    expect(folder).toBe(DIR)
    expect(name).toBe("backup_1")
  end)

  it("keeps three backups, so that the next update does not overwrite an edit", function()
    reset()
    write(DIR .. "/backup_1.xml", "newest")
    write(DIR .. "/backup_2.xml", "middle")
    write(DIR .. "/backup_3.xml", "oldest")
    downloaded()
    expect(read(DIR .. "/backup_1.xml")).toBe("new")
    expect(read(DIR .. "/backup_2.xml")).toBe("newest")
    expect(read(DIR .. "/backup_3.xml")).toBe("middle")
    expect(read(DIR .. "/backup_4.xml")).toBe(nil)
  end)

  it("retries the uninstall while Mudlet refuses it for a running save", function()
    reset()
    uninstallResults = {
      "a profile save is in progress, try again once it has finished",
      "a profile save is in progress, try again once it has finished",
    }
    downloaded()
    runTimers()
    local uninstalls, installs = 0, 0
    for _, c in ipairs(calls) do
      if c:find("^uninstall") then uninstalls = uninstalls + 1 end
      if c:find("^install") then installs = installs + 1 end
    end
    expect(uninstalls).toBe(3)
    expect(installs).toBe(1)
  end)

  it("stops with the old version in place if the save never ends", function()
    reset()
    for i = 1, 40 do uninstallResults[i] = "a profile save is in progress" end
    downloaded()
    runTimers()
    for _, c in ipairs(calls) do
      expect(c:find("^install")).toBe(nil)
    end
    expect(ataxia.updater._pendingInstall).toBe(nil)
    expect(echoed("Update stopped")).toBe(true)
  end)

  it("still installs for any other uninstall failure, as it always did", function()
    reset()
    uninstallResults = { "package 'Levi_Ataxia' is not installed" }
    downloaded()
    runTimers()
    expect(calls[#calls]).toBe("install " .. PACKAGE)
  end)

  -- Mike, 2026-12-08: "the sysupdate command unstills but doesnt install the latest package". His decision log
  -- (decisions/2026-12-08_151353_Runewarden.log) has "Download complete" at 15:14:02 and no install until his own import
  -- at 15:14:39. Mudlet's installPackage answers only with its return value (TLuaInterpreter::installPackage, 5.1.1).
  local SAVING = "a profile save is still in progress, try again later"
  local function installs()
    local n = 0
    for _, c in ipairs(calls) do if c:find("^install") then n = n + 1 end end
    return n
  end

  it("retries the install while Mudlet refuses it for a running save, and then installs", function()
    reset()
    local refusals = 3
    installPackage = function(path)
      calls[#calls + 1] = "install " .. path
      if refusals > 0 then refusals = refusals - 1; return nil, SAVING end
      ataxia.updater.onInstalled("sysInstallPackage", "Book_of_Leviticus")
      return true
    end
    downloaded()
    runTimers()
    expect(installs()).toBe(4)
    expect(echoed("did NOT complete")).toBe(false)
    expect(read(PACKAGE)).toBe(nil)
    expect(ataxia.updater._pendingInstall).toBe(nil)
  end)

  it("names Mudlet's reason when it refuses the install for another reason, and keeps the file", function()
    reset()
    installPackage = function(path)
      calls[#calls + 1] = "install " .. path
      return nil, "could not unzip the package"
    end
    downloaded()
    runTimers()
    expect(installs()).toBe(1)
    expect(echoed("did NOT complete")).toBe(true)
    expect(echoed("Mudlet said: could not unzip the package")).toBe(true)
    expect(read(PACKAGE)).toBe("package")
    expect(ataxia.updater._pendingInstall).toBe(nil)
    expect(ataxia.updater._installError).toBe(nil)
  end)

  it("gives up after 15 save refusals, and says why", function()
    reset()
    installPackage = function(path)
      calls[#calls + 1] = "install " .. path
      return nil, SAVING
    end
    downloaded()
    runTimers()
    expect(installs()).toBe(15)
    expect(echoed("Mudlet said: " .. SAVING)).toBe(true)
    expect(echoed("Retry SYSUPDATE")).toBe(false) -- the alias went with the package
    expect(read(PACKAGE)).toBe("package")
    expect(ataxia.updater._pendingInstall).toBe(nil)
  end)

  it("stops trying when the player installs by hand while it waits, so no second copy comes", function()
    reset()
    installPackage = function(path)
      calls[#calls + 1] = "install " .. path
      if installs() == 2 then ataxia.updater.onInstalled("sysInstallPackage", "Book_of_Leviticus") end -- by hand
      return nil, SAVING
    end
    downloaded()
    runTimers()
    expect(installs()).toBe(2)
    expect(echoed("did NOT complete")).toBe(false)
    expect(ataxia.updater._pendingInstall).toBe(nil)
  end)

  it("tries once for a reason that is not a save, also one with 'save' in its path, a throw or a bare false", function()
    for _, case in ipairs({
      { answer = function() return nil, "cannot read C:/saves/Levi_update.mpackage" end, said = "cannot read C:/saves/Levi_update.mpackage" },
      { answer = function() error("boom") end, said = "boom" },
      { answer = function() return false end, said = "installPackage returned false" },
    }) do
      reset()
      installPackage = function(path)
        calls[#calls + 1] = "install " .. path
        return case.answer()
      end
      downloaded()
      runTimers()
      expect(installs()).toBe(1)
      expect(echoed("Mudlet said: ")).toBe(true)
      expect(echoed(case.said)).toBe(true)
      expect(read(PACKAGE)).toBe("package")
    end
  end)

  it("shows the note of an accepted install when its event never comes", function()
    reset()
    installPackage = function(path)
      calls[#calls + 1] = "install " .. path
      return true, "deferred until the save is done"
    end
    downloaded()
    runTimers()
    expect(echoed("did NOT complete")).toBe(true)
    expect(echoed("Mudlet said: deferred until the save is done")).toBe(true)
  end)

  -- A fake clock, downloadFile and ataxia_Echo, put back also when an expect fails (Opus review, v4.7.639).
  local function withClock(body)
    reset()
    local realDownload, realEpoch, realEcho = downloadFile, getEpoch, ataxia_Echo
    local w = { downloads = 0, said = {}, clock = 1000 }
    downloadFile = function() w.downloads = w.downloads + 1 end
    getEpoch = function() return w.clock end
    ataxia_Echo = function(s) w.said[#w.said + 1] = s end
    ataxia.updater._busyUntil = nil
    local ok, err = pcall(body, w)
    ataxia.updater._busyUntil = nil
    downloadFile, getEpoch, ataxia_Echo = realDownload, realEpoch, realEcho
    if not ok then error(err, 0) end
  end

  it("runs one update at a time, and a mark from a dead session does not block", function()
    withClock(function(w)
      ataxia.updater.doUpdate()
      ataxia.updater.doUpdate()
      expect(w.downloads).toBe(1)
      expect(table.concat(w.said, "\n"):find("An update runs already", 1, true) ~= nil).toBe(true)
      w.clock = 1000 + 181 -- the first one died: the mark is old
      ataxia.updater.doUpdate()
      expect(w.downloads).toBe(2)
    end)
  end)

  it("lets the next SYSUPDATE run at once after a failed download, and after a finished update", function()
    withClock(function(w)
      ataxia.updater.doUpdate()
      ataxia.updater.onDownloadError(nil, "404 Not Found", PACKAGE) -- Mudlet names the local file
      ataxia.updater.doUpdate()
      expect(w.downloads).toBe(2)
      downloaded()
      runTimers()                                                  -- a whole update, to its end
      ataxia.updater.doUpdate()
      expect(w.downloads).toBe(3)
    end)
  end)

  it("a failed version check does not clear the mark of a running update", function()
    withClock(function(w)
      ataxia.updater.doUpdate()
      ataxia.updater.onDownloadError(nil, "404 Not Found", TMP .. "/levi_version_check.txt")
      ataxia.updater.doUpdate()
      expect(w.downloads).toBe(1)
    end)
  end)

  it("shows Mudlet's note after a good install too (a package whose Lua failed in part)", function()
    reset()
    installPackage = function(path)
      calls[#calls + 1] = "install " .. path
      ataxia.updater.onInstalled("sysInstallPackage", "Book_of_Leviticus")
      return true, "part of the package failed to load"
    end
    downloaded()
    runTimers()
    expect(echoed("did NOT complete")).toBe(false)
    expect(echoed("Mudlet said: part of the package failed to load")).toBe(true)
  end)

  it("does not wait for a save when an uninstall fails for a reason with 'save' in its path", function()
    reset()
    uninstallResults = { "cannot remove C:/saves/Levi_Ataxia" }
    downloaded()
    runTimers()
    local uninstalls = 0
    for _, c in ipairs(calls) do if c:find("^uninstall") then uninstalls = uninstalls + 1 end end
    expect(uninstalls).toBe(1)
    expect(calls[#calls]).toBe("install " .. PACKAGE)
  end)

  it("still updates if the backup fails, and says so", function()
    reset()
    saveResult = function() return nil, "the disk is full" end
    downloaded()
    runTimers()
    expect(calls[#calls]).toBe("install " .. PACKAGE)
    expect(echoed("the disk is full")).toBe(true)
  end)

  it("still updates if saveProfile throws, as a client without it would", function()
    reset()
    saveProfile = function() error("attempt to call global 'saveProfile' (a nil value)") end
    downloaded()
    runTimers()
    expect(calls[#calls]).toBe("install " .. PACKAGE)
    expect(echoed("profile backup failed")).toBe(true)
  end)

  it("still updates if saving the settings throws", function()
    reset()
    ataxia_saveSettings = function() error("boom") end
    downloaded()
    runTimers()
    expect(calls[#calls]).toBe("install " .. PACKAGE)
  end)

  it("names the backup after the install, when the file is complete", function()
    reset()
    downloaded()
    runTimers()
    expect(echoed(DIR .. "/backup_1.xml")).toBe(true)
  end)

  it("reports a failure if Mudlet accepted the save but the file never came", function()
    reset()
    saveResult = function(f, n) return true, f .. "/" .. n .. ".xml" end
    downloaded()
    runTimers()
    expect(echoed("profile backup failed")).toBe(true)
  end)

  it("waits for a slow install, and reports one that never comes", function()
    for _, case in ipairs({ { late = 9, failed = false }, { late = 1000, failed = true } }) do
      reset()
      local ticks = 0
      installPackage = function() end
      local real = tempTimer
      tempTimer = function(delay, code)
        real(delay, code)
        if tostring(code):find("finishInstall") then
          ticks = ticks + 1
          if ticks == case.late then ataxia.updater._installOk = true end -- Mudlet's event comes now
        end
      end
      downloaded()
      runTimers()
      expect(echoed("did NOT complete")).toBe(case.failed)
      expect(read(PACKAGE) ~= nil).toBe(case.failed)
      expect(ticks < 40).toBe(true)
      expect(ataxia.updater._pendingInstall).toBe(nil)
    end
  end)

  it("says nothing about a backup when an older updater ran the install", function()
    reset()
    ataxia.updater._pendingInstall = PACKAGE
    ataxia.updater._installOk = true
    ataxia.updater._backupPath, ataxia.updater._backupError = nil, nil
    ataxia.updater.finishInstall()
    expect(echoed("backup")).toBe(false)
  end)

  it("warns in the new-version notice that an update replaces edits", function()
    reset()
    ataxia.updater.versionFile = TMP .. "/version.txt"
    write(ataxia.updater.versionFile, "2.0.0")
    ataxia.updater.onDownloadDone(nil, ataxia.updater.versionFile)
    expect(echoed("replaces edits inside Book_of_Leviticus")).toBe(true)
  end)
end)

-- `ataxia` is saved to disk. Until v4.7.585 the handler ids were in it, and an update killed "its" handlers by ids of an earlier
-- session. Mudlet (Other.lua, 5.1.1) removes whatever handler has that number.
describe("the updater's event handlers", function()
  it("takes no handler of another script away, and has one for each event after an update", function()
    local realAnonymous, realNamed, realKill = registerAnonymousEventHandler, registerNamedEventHandler, killAnonymousEventHandler
    local live, named, nextId = {}, {}, 0
    registerAnonymousEventHandler = function(event) nextId = nextId + 1; live[nextId] = event; return nextId end
    killAnonymousEventHandler = function(id) live[id] = nil end
    registerNamedEventHandler = function(user, name, event)
      local key = user .. "|" .. name
      if named[key] then live[named[key]] = nil end
      named[key] = registerAnonymousEventHandler(event)
    end
    local function count(event) local n = 0; for _, e in pairs(live) do if e == event then n = n + 1 end end return n end
    local function load() dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/021_Auto_Update.lua") end

    for _ = 1, 3 do registerAnonymousEventHandler("gmcp.Char.Vitals") end -- other scripts: ids 1 to 3
    load()
    ataxia.updater._downloadHandler, ataxia.updater._errorHandler, ataxia.updater._installHandler = 1, 2, 3 -- from the saved file
    load() -- the scripts of the new package

    expect(count("gmcp.Char.Vitals")).toBe(3)
    for _, event in ipairs({ "sysDownloadDone", "sysDownloadError", "sysInstallPackage" }) do expect(count(event)).toBe(1) end
    ataxia.updater._downloadHandler, ataxia.updater._errorHandler, ataxia.updater._installHandler = nil, nil, nil
    registerAnonymousEventHandler, registerNamedEventHandler, killAnonymousEventHandler = realAnonymous, realNamed, realKill
  end)
end)

-- Stage 2 of the rename (docs/plans/system-rename.md): the package was Levi_Ataxia until v4.7.585 and is Book_of_Leviticus since then.
-- Mudlet's own rules, from its source (Host::installPackage, 5.1.1): the name is the one in config.lua, and a name that is
-- installed is refused.
describe("SYSUPDATE with both names of the package", function()
  local OLD, NEW = "Levi_Ataxia", "Book_of_Leviticus"
  local there, incoming, refuse

  local function names() return table.concat(there, "+") end
  local function mudlet(packages, next_one)
    reset()
    there, incoming, refuse = packages, next_one, 0
    getPackages = function() return { unpack(there) } end
    uninstallPackage = function(name)
      calls[#calls + 1] = "uninstall " .. name
      if refuse > 0 then refuse = refuse - 1; return nil, "a profile save is in progress, try again once it has finished" end
      for i, p in ipairs(there) do
        if p == name then table.remove(there, i); return true end
      end
      return nil, "package '" .. name .. "' is not installed"
    end
    installPackage = function(path)
      calls[#calls + 1] = "install " .. path
      for _, p in ipairs(there) do if p == incoming then return nil, "already installed" end end
      there[#there + 1] = incoming
      ataxia.updater.onInstalled("sysInstallPackage", incoming)
      return true
    end
  end
  local said = {}
  local realEcho = ataxia_Echo
  ataxia_Echo = function(s) said[#said + 1] = s end
  local function heard(part) return table.concat(said, "\n"):find(part, 1, true) ~= nil end

  it("updates from each name to each name, and one package is left", function()
    for _, from in ipairs({ OLD, NEW }) do
      for _, to in ipairs({ OLD, NEW }) do
        mudlet({ "mudlet-mapper", from }, to)
        downloaded()
        runTimers()
        expect(names()).toBe("mudlet-mapper+" .. to)
        expect(echoed("did NOT complete")).toBe(false)
        expect(ataxia.updater._installOk).toBe(true)
        expect(read(PACKAGE)).toBe(nil) -- the download is deleted only after a good install
      end
    end
  end)

  -- Opus review of v4.7.639: the player installs a copy by hand while our uninstall waits for a save; our next try removes it.
  -- Without the reset after the uninstall, its event ended the update with no package left and "success" on screen.
  it("installs the download when the uninstall removed a copy that the player put in by hand while it waited", function()
    mudlet({ NEW }, NEW)
    refuse = 1
    local mudletUninstall = uninstallPackage
    local byHand = false
    uninstallPackage = function(name)
      local removed, err = mudletUninstall(name)
      if not removed and err and err:find("profile save") and not byHand then
        byHand = true
        there[#there + 1] = OLD                          -- the hand install of the old-named file
        ataxia.updater.onInstalled("sysInstallPackage", OLD)
      end
      return removed, err
    end
    downloaded()
    runTimers()
    expect(names()).toBe(NEW)
    local installs = 0
    for _, c in ipairs(calls) do if c:find("^install") then installs = installs + 1 end end
    expect(installs).toBe(1)
    expect(read(PACKAGE)).toBe(nil)
  end)

  it("updates when both are installed", function()
    mudlet({ OLD, NEW }, NEW)
    downloaded()
    runTimers()
    expect(names()).toBe(NEW)
  end)

  it("removes the other one after an install by hand, in both directions, also when a save is running", function()
    for _, case in ipairs({ { OLD, NEW }, { NEW, OLD } }) do
      mudlet({ case[1] }, case[2])
      said, refuse = {}, 3
      installPackage("by hand")
      runTimers()
      expect(names()).toBe(case[2])
      expect(heard("Removed the package " .. case[1] .. ": " .. case[2] .. " replaces it")).toBe(true)
    end
  end)

  it("says what to do when Mudlet never lets the other one go, and does not try for ever", function()
    mudlet({ OLD }, NEW)
    said, refuse = {}, 1000
    installPackage("by hand")
    runTimers()
    expect(#calls < 40).toBe(true)
    expect(heard("each trigger fires twice. Remove Levi_Ataxia in the Package Manager")).toBe(true)
  end)

  it("at the start of Mudlet with both there, the new name stays", function()
    mudlet({ OLD, NEW })
    said = {}
    local realRegister, onLoad = registerAnonymousEventHandler, nil
    registerAnonymousEventHandler = function(event, f) if event == "sysLoadEvent" then onLoad = f end return 1 end
    dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/021_Auto_Update.lua")
    registerAnonymousEventHandler = realRegister
    local realDownload = downloadFile
    downloadFile = function() end
    onLoad()
    for _, code in ipairs(timers) do
      if type(code) == "string" then assert(loadstring(code))() else code() end
    end
    downloadFile = realDownload
    expect(names()).toBe(NEW)
    expect(heard("Restart Mudlet when you can")).toBe(true)
  end)

  it("removes nothing when one of them is alone, or for a package that is not ours", function()
    for _, case in ipairs({ { { OLD }, OLD }, { { NEW }, NEW }, { { OLD }, NEW }, { { NEW }, OLD }, { { OLD, NEW }, "ataxia-fonts" } }) do
      mudlet(case[1], nil)
      ataxia.updater.removeOther(case[2])
      expect(#calls).toBe(0)
    end
    getPackages = nil -- a client without it
    ataxia.updater.removeOther(NEW)
    expect(ataxia.updater.packageName()).toBe(NEW)
  end)

  it("knows our package by both names, and names the folder that the player has", function()
    for name, ours in pairs({ [OLD] = true, [NEW] = true, ["Levi_Ataxia (1)"] = true, ["mudlet-mapper"] = false, Dementia_Mapper = false }) do
      expect(ataxia.updater.isOurs(name)).toBe(ours)
    end
    expect(ataxia.updater.isOurs(nil)).toBe(false)
    mudlet({ OLD, NEW })
    expect(ataxia.updater.packageName()).toBe(NEW)
    for _, name in ipairs({ OLD, NEW }) do
      mudlet({ name })
      ataxia.updater.versionFile = TMP .. "/version.txt"
      write(ataxia.updater.versionFile, "2.0.0")
      ataxia.updater.onDownloadDone(nil, ataxia.updater.versionFile)
      expect(echoed("replaces edits inside " .. name)).toBe(true)
    end
  end)

  it("loads the settings after an install under each name, and not for another package", function()
    local realLoad, realCheck, realAtaxia, realFull = ataxia_loadSettings, ataxiaCheckForMissing, ataxiaEcho, ataxia.loaded
    local loads = 0
    ataxiaEcho = function() end
    ataxia_loadSettings = function() loads = loads + 1 end
    ataxiaCheckForMissing = function() end
    ataxia.loaded = nil
    local before = {}
    for k, v in pairs(_G) do before[k] = v end
    dofile("src_new/scripts/levi_ataxia/levi/ataxia/003_Install_System.lua")
    for _, name in ipairs({ OLD, NEW, "mudlet-mapper" }) do ataxia_updateApplied("sysInstallPackage", name) end
    for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
    for k, v in pairs(before) do _G[k] = v end
    ataxia_loadSettings, ataxiaCheckForMissing, ataxiaEcho, ataxia.loaded = realLoad, realCheck, realAtaxia, realFull
    expect(loads).toBe(2)
  end)

  ataxia_Echo, getPackages = realEcho, nil
end)

describe("the version messages warn only when the published version is newer (v4.7.584)", function()
  local function installedWith(ours, latest)
    reset()
    local was = ataxiaVersion
    ataxiaVersion, ataxia.updater.latestKnown = ours, latest
    ataxia.updater.onInstalled("sysInstallPackage", "Levi_Ataxia")
    ataxiaVersion = was
    return echoed("but the latest version is")
  end
  local function checkedWith(ours, latest)
    reset()
    local was = ataxiaVersion
    ataxiaVersion = ours
    ataxia.updater.versionFile = TMP .. "/levi_version_check.txt"
    write(ataxia.updater.versionFile, latest)
    ataxia.updater.onDownloadDone(nil, ataxia.updater.versionFile)
    ataxiaVersion = was
    return echoed("New version available"), echoed("is up to date")
  end

  it("after an install: an older package warns, the same and a newer one do not", function()
    expect(installedWith("4.7.563", "4.7.583")).toBe(true)
    expect(installedWith("4.7.583", "4.7.583")).toBe(false)
    expect(installedWith("4.7.583", "4.7.563")).toBe(false)
    expect(installedWith("4.7.1000", "4.7.583")).toBe(false) -- numbers, not text
    expect(installedWith("4.7.583", "4.7.1000")).toBe(true)
  end)

  it("the version check: the same rule", function()
    local new, same = checkedWith("4.7.563", "4.7.583")
    expect(new).toBe(true); expect(same).toBe(false)
    new, same = checkedWith("4.7.583", "4.7.563")
    expect(new).toBe(false); expect(same).toBe(true)
  end)

  it("an answer that is not a version number is shown", function()
    expect((checkedWith("4.7.583", "404:NotFound"))).toBe(true)
  end)
end)

-- Mike, 2026-12-08, the update from v4.7.639 to v4.7.640:
--   (LEVI): Mudlet said: A folder called "Book_of_Leviticus" is already in the profile, so the package could not be put in
--   place. Please remove or rename that folder first.
-- Mudlet (Host::installPackage, 5.1.1) unpacks a download into the folder named after its FILE and renames that to the name
-- in config.lua; a folder of that name refuses the rename. Its uninstallPackage returns true even when removeDir() could not
-- delete the folder. The files are real (in TMP); lfs is a fake over them, as the test runner has no LuaFileSystem.
describe("SYSUPDATE and a folder that the uninstall left (Mike, 2026-12-08)", function()
  local FOLDER = TMP .. "/Book_of_Leviticus"
  local XML, CONFIG = FOLDER .. "/Book_of_Leviticus.xml", FOLDER .. "/config.lua"
  local names, gone, rmdirRefusals, locked, links, dirErrors, unreadable
  local rawOpen = io.open

  local function exists(path) local f = rawOpen(path, "r"); if f then f:close() return true end return false end
  local fakeLfs = {
    attributes = function(path, what)
      if path == FOLDER then return (not gone) and "directory" or nil end
      return exists(path) and "file" or nil
    end,
    dir = function(path)
      -- LuaFileSystem raises "cannot open <path>: <reason>" for a folder that it cannot open.
      if dirErrors > 0 then dirErrors = dirErrors - 1; error("cannot open " .. path .. ": Permission denied") end
      local list = { ".", ".." }
      for _, n in ipairs(names) do if exists(path .. "/" .. n) then list[#list + 1] = n end end
      local i = 0
      return function() i = i + 1; return list[i] end
    end,
    rmdir = function(path)
      for _, n in ipairs(names) do if exists(path .. "/" .. n) then return nil, "Directory not empty" end end
      if rmdirRefusals > 0 then rmdirRefusals = rmdirRefusals - 1; return nil, "Permission denied" end
      gone = true
      return true
    end,
  }
  -- Does not follow a link: a path in `links` is one.
  fakeLfs.symlinkattributes = function(path, what)
    if links[path] then return "link" end
    return fakeLfs.attributes(path, what)
  end

  -- `files`: name -> text. Runs `body` with the fake lfs, a capturing ataxia_Echo and an os.remove that refuses a locked
  -- file; puts each back also when an expect fails.
  local function withFolder(files, body)
    reset()
    if package.config:sub(1, 1) == "\\" then os.execute('mkdir "' .. FOLDER:gsub("/", "\\") .. '" 2>NUL')
    else os.execute('mkdir -p "' .. FOLDER .. '"') end
    names, gone, rmdirRefusals, locked, links, dirErrors, unreadable = {}, false, 0, {}, {}, 0, {}
    for name, text in pairs(files) do names[#names + 1] = name; write(FOLDER .. "/" .. name, text) end
    local realLfs, realEcho, realRemove = lfs, ataxia_Echo, os.remove
    lfs = fakeLfs
    io.open = function(path, how)
      if unreadable[path] and unreadable[path] > 0 then
        unreadable[path] = unreadable[path] - 1
        return nil, path .. ": Permission denied"
      end
      return rawOpen(path, how)
    end
    ataxia_Echo = function(s) echoes[#echoes + 1] = s end
    os.remove = function(path)
      if locked[path] and locked[path] > 0 then
        locked[path] = locked[path] - 1
        return nil, path .. ": Permission denied"
      end
      return realRemove(path)
    end
    local ok, err = pcall(body)
    lfs, ataxia_Echo, os.remove, io.open = realLfs, realEcho, realRemove, rawOpen
    for _, n in ipairs(names) do os.remove(FOLDER .. "/" .. n) end
    os.execute('rmdir "' .. (package.config:sub(1, 1) == "\\" and FOLDER:gsub("/", "\\") or FOLDER) .. '"')
    os.remove(TMP .. "/Levi_update.mpackage")
    if not ok then error(err, 0) end
  end
  local OURS = { ["Book_of_Leviticus.xml"] = "<MudletPackage/>", ["config.lua"] = "mpackage = [[Book_of_Leviticus]]\n" }
  local function count(prefix)
    local n = 0
    for _, c in ipairs(calls) do if c:find(prefix, 1, true) == 1 then n = n + 1 end end
    return n
  end
  -- Mudlet's rule, as in its source: a folder of the name in the way refuses the install.
  local function mudletInstall(path)
    calls[#calls + 1] = "install " .. path
    if not gone then
      return nil, 'A folder called "Book_of_Leviticus" is already in the profile, so the package could not be put in place.'
    end
    ataxia.updater.onInstalled("sysInstallPackage", "Book_of_Leviticus")
    return true
  end

  it("names the download after the package, so Mudlet moves it into a folder in its way", function()
    local realDownload, got = downloadFile, nil
    downloadFile = function(path) got = path end
    ataxia.updater._busyUntil = nil
    local ok, err = pcall(ataxia.updater.doUpdate)
    downloadFile, ataxia.updater._busyUntil = realDownload, nil
    if not ok then error(err, 0) end
    expect(got).toBe(TMP .. "/Book_of_Leviticus.mpackage")
    expect(ataxia.updater.packageFile).toBe(got)
  end)

  it("removes a folder that holds only our files before the install, and the install goes in", function()
    withFolder(OURS, function()
      installPackage = mudletInstall
      downloaded()
      runTimers()
      expect(gone).toBe(true)
      expect(count("install ")).toBe(1)
      expect(echoed("did NOT complete")).toBe(false)
      expect(ataxia.updater._pendingInstall).toBe(nil)
    end)
  end)

  it("waits for a file that Windows holds open, then removes the folder and installs", function()
    withFolder(OURS, function()
      installPackage = mudletInstall
      locked[XML] = 3
      rmdirRefusals = 1
      downloaded()
      runTimers()
      expect(gone).toBe(true)
      expect(count("install ")).toBe(1)
      expect(echoed("Trying again for up to 10 seconds")).toBe(true)
      expect(echoed("is removed now. Installing.")).toBe(true)
      expect(echoed("did NOT complete")).toBe(false)
    end)
  end)

  it("installs after 10 tries in any case, and when Mudlet refuses, names the folder to remove", function()
    withFolder(OURS, function()
      installPackage = mudletInstall
      locked[XML] = 1000
      downloaded()
      runTimers()
      expect(#timers < 60).toBe(true)
      expect(count("install ")).toBe(1)
      expect(echoed("is still in the profile: could not delete " .. XML)).toBe(true)
      expect(echoed("did NOT complete")).toBe(true)
      expect(echoed('A folder called "Book_of_Leviticus" is already in the profile')).toBe(true)
      expect(echoed("First delete or rename the folder " .. FOLDER)).toBe(true)
      expect(read(PACKAGE)).toBe("package")
    end)
  end)

  it("never deletes a folder with a file of the player in it, or one whose config.lua names another package", function()
    for _, files in ipairs({
      { ["Book_of_Leviticus.xml"] = "<MudletPackage/>", ["config.lua"] = OURS["config.lua"], ["my_notes.txt"] = "mine" },
      { ["Book_of_Leviticus.xml"] = "<MudletPackage/>", ["config.lua"] = "mpackage = [[Somebody_Else]]\n" },
    }) do
      withFolder(files, function()
        installPackage = mudletInstall
        downloaded()
        runTimers()
        expect(gone).toBe(false)
        expect(read(XML)).toBe("<MudletPackage/>")
        expect(count("install ")).toBe(1) -- Mudlet may still put the files in
        expect(echoed("stayed in the profile after the uninstall, and stays")).toBe(true)
      end)
    end
  end)

  it("touches no folder of a package that is still installed, and says why Mudlet did not uninstall it", function()
    withFolder(OURS, function()
      getPackages = function() return { "Book_of_Leviticus" } end
      uninstallPackage = function(name)
        calls[#calls + 1] = "uninstall " .. name
        if name == "Book_of_Leviticus" then return nil, "the package is busy" end
        return nil, "package '" .. name .. "' is not installed"
      end
      installPackage = mudletInstall
      local ok, err = pcall(function()
        downloaded()
        runTimers()
      end)
      getPackages = nil
      if not ok then error(err, 0) end
      expect(echoed("Mudlet did not uninstall Book_of_Leviticus: the package is busy")).toBe(true)
      expect(echoed("Mudlet did not uninstall Levi_Ataxia")).toBe(false)
      expect(gone).toBe(false)
      expect(read(XML)).toBe("<MudletPackage/>")
    end)
  end)

  -- Gemini review of the fix: five more ways to delete what is not ours, or to end with no message.
  it("never deletes through a link: a linked folder, or a linked file in it", function()
    for _, linked in ipairs({ FOLDER, XML }) do
      withFolder(OURS, function()
        links[linked] = true
        installPackage = mudletInstall
        downloaded()
        runTimers()
        expect(read(XML)).toBe("<MudletPackage/>")
        expect(read(CONFIG)).toBe(OURS["config.lua"])
        expect(echoed("and stays")).toBe(true)
        expect(count("install ")).toBe(1)
      end)
    end
  end)

  it("a folder that cannot be opened is tried again, and the update always ends with an install or a message", function()
    for _, case in ipairs({ { errors = 2, gone = true }, { errors = 1000, gone = false } }) do
      withFolder(OURS, function()
        dirErrors = case.errors
        installPackage = mudletInstall
        downloaded()
        runTimers()
        expect(gone).toBe(case.gone)
        expect(count("install ")).toBe(1)
        expect(echoed("the folder could not be read: ")).toBe(true)
        expect(echoed("did NOT complete")).toBe(not case.gone)
        expect(ataxia.updater._pendingInstall).toBe(nil)
        expect(ataxia.updater._busyUntil).toBe(nil)
      end)
    end
  end)

  it("deletes nothing without a readable config.lua that names our package, and deletes config.lua last", function()
    withFolder(OURS, function()            -- config.lua cannot be read, for every try
      unreadable[CONFIG] = 1000
      installPackage = mudletInstall
      downloaded()
      runTimers()
      expect(read(XML)).toBe("<MudletPackage/>")
      expect(echoed("its config.lua cannot be read now")).toBe(true)
      expect(count("install ")).toBe(1)
    end)
    withFolder({ ["Book_of_Leviticus.xml"] = "<MudletPackage/>" }, function()   -- no config.lua at all
      installPackage = mudletInstall
      downloaded()
      runTimers()
      expect(read(XML)).toBe("<MudletPackage/>")
      expect(echoed("it has no config.lua that names Book_of_Leviticus")).toBe(true)
    end)
    withFolder(OURS, function()            -- the XML stays held: config.lua stays for the next try's check
      locked[XML] = 1000
      installPackage = mudletInstall
      downloaded()
      runTimers()
      expect(read(CONFIG)).toBe(OURS["config.lua"])
    end)
  end)

  it("its retry timer does nothing when the updater is gone", function()
    withFolder(OURS, function()
      locked[XML] = 1
      installPackage = mudletInstall
      downloaded()
      local retry
      for _ = 1, 10 do
        for _, code in ipairs(timers) do if code:find("clearLeftover(2)", 1, true) then retry = code end end
        if retry then break end
        local pending = timers
        timers = {}
        for _, code in ipairs(pending) do assert(loadstring(code))() end
      end
      expect(retry ~= nil).toBe(true)
      local real = ataxia.updater.clearLeftover
      ataxia.updater.clearLeftover = nil
      local ran = pcall(assert(loadstring(retry)))
      ataxia.updater.clearLeftover = real
      ataxia.updater._pendingInstall, ataxia.updater._busyUntil = nil, nil
      expect(ran).toBe(true)
    end)
  end)

  it("knows the folder of an installed package whose name differs only in case", function()
    withFolder(OURS, function()
      getPackages = function() return { "book_of_leviticus" } end
      installPackage = mudletInstall
      local ok, err = pcall(function()
        downloaded()
        runTimers()
      end)
      getPackages = nil
      if not ok then error(err, 0) end
      expect(read(XML)).toBe("<MudletPackage/>")
      expect(echoed("Book_of_Leviticus is still installed")).toBe(true)
    end)
  end)

  -- Opus review: getPackages() lists no modules (TLuaInterpreter::getPackages, 5.1.1), and Mudlet refuses a package whose
  -- name a module has ("A module called ... is already installed", Host::installPackage :3967) after our delete anyway.
  it("keeps the folder of our package loaded as a module, in any case of its name", function()
    for _, moduleName in ipairs({ "Book_of_Leviticus", "BOOK_OF_LEVITICUS" }) do
      withFolder(OURS, function()
        local realModules = getModules
        getModules = function() return { "mudlet-mapper", moduleName } end
        installPackage = mudletInstall
        local ok, err = pcall(function()
          downloaded()
          runTimers()
        end)
        getModules = realModules
        if not ok then error(err, 0) end
        expect(read(XML)).toBe("<MudletPackage/>")
        expect(read(CONFIG)).toBe(OURS["config.lua"])
        expect(echoed("is still installed (as a package or a module)")).toBe(true)
      end)
    end
  end)

  it("still clears the folder when getModules is missing or throws", function()
    for _, modules in ipairs({ false, function() error("no modules here") end }) do
      withFolder(OURS, function()
        local realModules = getModules
        getModules = modules or nil
        installPackage = mudletInstall
        local ok, err = pcall(function()
          downloaded()
          runTimers()
        end)
        getModules = realModules
        if not ok then error(err, 0) end
        expect(gone).toBe(true)
        expect(echoed("did NOT complete")).toBe(false)
      end)
    end
  end)

  it("deletes the Levi_update.mpackage that an older updater kept, after a good install", function()
    withFolder({}, function()
      gone = true
      write(TMP .. "/Levi_update.mpackage", "old")
      installPackage = mudletInstall
      downloaded()
      runTimers()
      expect(read(TMP .. "/Levi_update.mpackage")).toBe(nil)
      expect(read(PACKAGE)).toBe(nil)
    end)
  end)
end)

-- Restore what other test files share.
getMudletHomeDir, cecho, tempTimer = realHome, realCecho, realTimer
saveProfile, uninstallPackage, installPackage, ataxia_saveSettings = nil, nil, nil, nil
for i = 1, 4 do os.remove(DIR .. "/backup_" .. i .. ".xml") end
os.remove(PACKAGE)
-- Both folders are empty now. Without this each run left them in the temp folder (about 700 on 2026-12-03).
for _, d in ipairs({ DIR, TMP }) do os.execute('rmdir "' .. (package.config:sub(1, 1) == "\\" and d:gsub("/", "\\") or d) .. '"') end
