--[[mudlet
type: script
name: Auto_Update
hierarchy:
- Levi_Ataxia
- Ataxia
- Misc Scripts
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

ataxia.updater = ataxia.updater or {}

local UPDATE_URL = "https://github.com/haterade22/LEVI-Achaea/releases/latest/download/Book_of_Leviticus.mpackage"
-- The names that our package can have: the one before v4.7.586, and the one since then (docs/plans/system-rename.md,
-- stage 2). Mudlet takes the name from the package's config.lua, not from the file: each release also has this
-- package as Levi_Ataxia.mpackage, because an older copy downloads that file.
local OLD_NAME, NEW_NAME = "Levi_Ataxia", "Book_of_Leviticus"
local VERSION_URL = "https://raw.githubusercontent.com/haterade22/LEVI-Achaea/main/version.txt"
-- NOT <profile>/current: Mudlet loads the newest file there at start-up.
local BACKUP_DIR = "sysupdate_backups"
local BACKUP_KEEP = 3
-- Mudlet refuses uninstallPackage while a profile save runs, so the swap retries once a second.
local UNINSTALL_MAX_TRIES = 30
-- Seconds that a good install can take after the first look at it.
local FINISH_MAX_TRIES = 30
-- Mudlet refuses installPackage too while a profile save runs (see installDownload): 15 tries, 2 s apart.
local INSTALL_MAX_TRIES = 15
local INSTALL_RETRY_SECONDS = 2
-- Seconds that clearLeftover waits for a folder that the uninstall left (a file still open on Windows).
local LEFTOVER_MAX_TRIES = 10
-- The file name of the download until v4.7.640. A failed update keeps it in the profile.
local OLD_DOWNLOAD = "Levi_update.mpackage"

-- Mudlet's two refusals for a running save (TLuaInterpreter, 5.1.1): "a profile save is still in progress, try again
-- later" (install) and "a profile save is in progress, try again once it has finished" (uninstall). Not just "save":
-- another reason can hold a path with that word in it.
local function savingRefusal(text)
  return type(text) == "string" and text:lower():find("profile save", 1, true) ~= nil
end

local function installed(name)
  for _, p in ipairs(getPackages and getPackages() or {}) do
    if p == name then return true end
  end
  return false
end

-- Is version `a` newer than version `b`? Number by number: 4.7.1000 is newer than 4.7.583. A text that is
-- not a version number counts as newer when it differs, so a bad answer is shown and not hidden.
function ataxia.updater.isNewer(a, b)
  a, b = tostring(a or ""), tostring(b or "")
  if not (a:match("^%d[%d%.]*$") and b:match("^%d[%d%.]*$")) then return a ~= b end
  local x, y = {}, {}
  for n in a:gmatch("%d+") do x[#x + 1] = tonumber(n) end
  for n in b:gmatch("%d+") do y[#y + 1] = tonumber(n) end
  for i = 1, math.max(#x, #y) do
    local p, q = x[i] or 0, y[i] or 0
    if p ~= q then return p > q end
  end
  return false
end

-- Is this one of our packages? Loose, as it always was: a copy from the loose XML has the name of that file.
function ataxia.updater.isOurs(name)
  local n = tostring(name or ""):lower()
  return n:find("ataxia", 1, true) ~= nil or n:find(NEW_NAME:lower(), 1, true) ~= nil
end

-- The folder that a player sees in Mudlet.
function ataxia.updater.packageName()
  return installed(OLD_NAME) and not installed(NEW_NAME) and OLD_NAME or NEW_NAME
end

-- With both packages installed, each trigger fires twice. `keep` stays, the other name goes. Called from a
-- string timer, because it can remove the package that this function came from.
function ataxia.updater.removeOther(keep, tries)
  tries = tries or 1
  local other = (keep == NEW_NAME and OLD_NAME) or (keep == OLD_NAME and NEW_NAME) or nil
  if not other or not installed(keep) or not installed(other) then
    return
  end
  local _, err = uninstallPackage(other)
  if not installed(other) then
    ataxia_Echo("Removed the package " .. other .. ": " .. keep .. " replaces it. Your settings stay.")
    ataxia_Echo("Restart Mudlet when you can: the old scripts are in memory until then.")
  elseif tries < UNINSTALL_MAX_TRIES then
    tempTimer(1, string.format("ataxia.updater.removeOther(%q, %d)", keep, tries + 1))
  else
    ataxia_Echo("<red>Both " .. keep .. " and " .. other .. " are installed, so each trigger fires twice. Remove "
      .. other .. " in the Package Manager." .. (type(err) == "string" and (" (" .. err .. ")") or ""))
  end
end

-- The download is named after the package, Book_of_Leviticus.mpackage, and no longer Levi_update.mpackage (v4.7.640 and
-- before). Mudlet (Host::installPackage, 5.1.1) takes the name of a package from its FILE first and unpacks it into the
-- folder of that name, and only then reads the name in config.lua and renames the folder to it. A folder of that name in
-- the profile makes the rename fail, and the install is refused: "A folder called "Book_of_Leviticus" is already in the
-- profile, so the package could not be put in place" (Mike, 2026-12-08, the update to v4.7.640). An uninstall can leave
-- that folder: Mudlet's uninstallPackage answers true even when it could not delete it. With the file named after the
-- package, Mudlet knows the folder as the one in its way and moves the new files into it.
function ataxia.updater.downloadPath()
  return getMudletHomeDir() .. "/" .. NEW_NAME .. ".mpackage"
end

-- Files that our package puts in its folder (the build's .mpackage holds the XML and config.lua), and Mudlet's own marks.
local OUR_FILES = {
  ["config.lua"] = true, [NEW_NAME:lower() .. ".xml"] = true, [OLD_NAME:lower() .. ".xml"] = true,
  [".mudlet-unpacking"] = true, [".mudlet-replaced"] = true,
}

-- Is a package of this name installed, case aside? Windows does not tell Book_of_Leviticus from book_of_leviticus, so
-- such a package owns the same folder. Only for the folder; uninstallPackage needs the exact name (installed() above).
-- A MODULE owns its folder too, and getPackages() lists no modules (TLuaInterpreter::getPackages reads mInstalledPackages,
-- getModules mInstalledModules, 5.1.1): a player who loaded our .mpackage as a module keeps its files (Opus review).
local function installedAnyCase(name)
  local wanted = name:lower()
  -- By name, not ipairs({ getPackages, getModules }): a missing first one would end that loop before the second.
  for _, which in ipairs({ "getPackages", "getModules" }) do
    local list = _G[which]
    local ok, names = pcall(list or function() return {} end)
    for _, p in ipairs(ok and type(names) == "table" and names or {}) do
      if tostring(p):lower() == wanted then return true end
    end
  end
  return false
end

-- What a path is, without following a link: a link (a symlink or, on Windows, a junction) to a folder elsewhere must never
-- lead the deletes below into that folder (Gemini review). lfs.attributes follows links; lfs.symlinkattributes does not.
local function ownMode(path)
  if lfs.symlinkattributes then
    local mode = lfs.symlinkattributes(path, "mode")
    if mode ~= nil then return mode end
  end
  return lfs.attributes(path, "mode")
end

local function isConfig(path) return path:sub(-#"/config.lua"):lower() == "/config.lua" end

-- Removes the folder of package `name` when the uninstall left it and it holds only our files. Returns:
--   true                  the folder is not there (any more)
--   false, why            it is still there and may go on a later try (a file that Windows holds open)
--   false, why, "keep"    it is not ours to delete: something else is in it, it is a link, or the package is still installed
-- lfs.dir raises an error for a folder that it cannot open; clearLeftover calls this through pcall.
function ataxia.updater.removeLeftover(name)
  if installedAnyCase(name) then
    return false, name .. " is still installed (as a package or a module)", "keep"
  end
  -- Mudlet has lfs; without it nothing can be checked, and the install goes on as it always did.
  if not (lfs and lfs.attributes and lfs.dir and lfs.rmdir) then
    return true, "LuaFileSystem (lfs) is missing: the folder was not checked"
  end
  local folder = getMudletHomeDir() .. "/" .. name
  local mode = ownMode(folder)
  if mode == nil then
    return true
  end
  if mode ~= "directory" then
    return false, folder .. " is a " .. tostring(mode) .. ", not a folder", "keep"
  end
  local files, config = {}, nil
  for entry in lfs.dir(folder) do
    if entry ~= "." and entry ~= ".." then
      local path = folder .. "/" .. entry
      if ownMode(path) ~= "file" or not OUR_FILES[entry:lower()] then
        return false, "it holds " .. entry .. ", which is not a file of our package", "keep"
      end
      if isConfig(path) then config = path else files[#files + 1] = path end
    end
  end
  -- Our files with no config.lua that names our package: nothing proves the folder is ours. Mudlet's removeDir() takes the
  -- files in name order, so Book_of_Leviticus.xml goes before config.lua, and this updater deletes config.lua last.
  local hasPackageFiles = false
  for _, path in ipairs(files) do
    if not path:lower():find("/.mudlet-", 1, true) then hasPackageFiles = true end
  end
  if config then
    local text = (function()
      local f = io.open(config, "r")
      if not f then return nil end
      local t = f:read("*a")
      f:close()
      return t
    end)()
    if not text then
      return false, "its config.lua cannot be read now"
    end
    if not text:find(name, 1, true) then
      return false, "its config.lua names another package", "keep"
    end
    files[#files + 1] = config
  elseif hasPackageFiles then
    return false, "it has no config.lua that names " .. name, "keep"
  end
  for _, path in ipairs(files) do
    local ok, err = os.remove(path)
    if not ok then
      return false, "could not delete " .. path .. ": " .. tostring(err)
    end
  end
  local ok, err = lfs.rmdir(folder)
  if not ok and ownMode(folder) ~= nil then
    return false, "could not remove the empty folder " .. folder .. ": " .. tostring(err)
  end
  return true
end

function ataxia.updater.checkVersion()
  ataxia.updater.versionFile = getMudletHomeDir() .. "/levi_version_check.txt"
  downloadFile(ataxia.updater.versionFile, VERSION_URL)
end

-- One update at a time: a second run would uninstall what the first one installed. By the time, because `ataxia` is
-- saved to disk and a mark from a session that died must not block the next update.
local BUSY_SECONDS = 180
local function now() return (getEpoch and getEpoch()) or os.time() end

function ataxia.updater.doUpdate()
  if ataxia.updater._busyUntil and now() < ataxia.updater._busyUntil then
    ataxia_Echo("An update runs already. Wait for its result.")
    return
  end
  ataxia.updater._busyUntil = now() + BUSY_SECONDS
  ataxia.updater.packageFile = ataxia.updater.downloadPath()
  ataxia_Echo("Downloading the latest version of The Book of Leviticus...")
  ataxia_Echo("The update replaces every edit inside " .. ataxia.updater.packageName() .. ". Your own folders stay. A backup is saved first.")
  downloadFile(ataxia.updater.packageFile, UPDATE_URL)
end

-- An update uninstalls the package, so an edit inside it is lost (player report, 2026-11-03). This
-- saves the whole profile first. Three are kept because the next update must not overwrite the only
-- copy of an edit. The rotation also means backup_1 exists only if THIS save wrote it.
-- Returns the path of the file Mudlet is writing, or nil and the reason. A failure must not stop the update.
function ataxia.updater.backupProfile()
  local dir = getMudletHomeDir() .. "/" .. BACKUP_DIR
  if lfs and lfs.mkdir then pcall(lfs.mkdir, dir) end
  os.remove(dir .. "/backup_" .. BACKUP_KEEP .. ".xml")
  for i = BACKUP_KEEP - 1, 1, -1 do
    os.rename(dir .. "/backup_" .. i .. ".xml", dir .. "/backup_" .. (i + 1) .. ".xml")
  end
  local called, ok, result = pcall(saveProfile, dir, "backup_1")
  if not called then
    return nil, tostring(ok)
  end
  if not ok then
    return nil, tostring(result)
  end
  return result
end

-- Runs from string-lambda timers: see the note in onDownloadDone.
function ataxia.updater.swapPackage(tries)
  tries = tries or 1
  -- Both names: Mudlet refuses to install a package whose name is there already.
  local busy = false
  for _, name in ipairs({ OLD_NAME, NEW_NAME }) do
    if name == OLD_NAME or installed(name) then
      local removed, err = uninstallPackage(name)
      if not removed and savingRefusal(err) then
        busy = true
      elseif not removed and installed(name) then
        -- Mudlet 5.1.1 refuses an installed package only for a save (TLuaInterpreter::uninstallPackage); an older or
        -- newer one may have another reason. The install then fails on "already installed", so the player sees why here.
        ataxia_Echo("Mudlet did not uninstall " .. name .. ": " .. tostring(err or "no reason given"))
      end
    end
  end
  if busy then
    if tries >= UNINSTALL_MAX_TRIES then
      ataxia.updater._pendingInstall, ataxia.updater._busyUntil = nil, nil
      cecho("\n<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <red>Update stopped: a profile save did not finish.\n")
      cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <yellow>The old version is still installed. Try SYSUPDATE again.\n\n")
      return
    end
    tempTimer(1, "ataxia.updater.swapPackage(" .. (tries + 1) .. ")")
    return
  end
  -- What was installed is gone now, also a copy that the player put in by hand while the uninstall waited for a save: an
  -- event from before this line must not end the update without an install (Opus review, v4.7.639).
  ataxia.updater._installOk = false
  tempTimer(2, [[ if ataxia and ataxia.updater and ataxia.updater.clearLeftover then ataxia.updater.clearLeftover(1) end ]])
end

-- Between the uninstall and the install: a folder of our package that the uninstall left is removed when it holds only
-- our files (Host::uninstallPackage, 5.1.1, ignores the answer of its removeDir() and returns true, and removeDir() stops
-- at the first file that it cannot delete). A file that Windows holds open can be free a moment later, so it tries once a
-- second, for up to LEFTOVER_MAX_TRIES seconds. Then it installs in any case: Mudlet moves the new files into a folder
-- in its way when the download is named after the package (downloadPath), and finishInstall names the folder if not.
function ataxia.updater.clearLeftover(tries)
  tries = tries or 1
  -- No update waits (it stopped, or ended with its own message): nothing to clear for.
  if not ataxia.updater._pendingInstall then
    return
  end
  -- An install by hand while this waited: that folder is the player's new package. installDownload ends the update.
  if ataxia.updater._installOk then
    ataxia.updater.installDownload(1)
    return
  end
  -- Through pcall: lfs.dir raises an error for a folder that it cannot open (delete pending, access denied), and an error
  -- here would end the chain with the package uninstalled and no message (Gemini review). It counts as one more try.
  local called, gone, why, keep = pcall(ataxia.updater.removeLeftover, NEW_NAME)
  if not called then
    gone, why, keep = false, "the folder could not be read: " .. tostring(gone), nil
  end
  if gone then
    if tries > 1 then
      ataxia_Echo("The folder that the uninstall left is removed now. Installing.")
    end
  elseif keep then
    ataxia_Echo("The folder " .. NEW_NAME .. " stayed in the profile after the uninstall, and stays: " .. why
      .. ". Mudlet may still install over it.")
  elseif tries < LEFTOVER_MAX_TRIES then
    if tries == 1 then
      ataxia_Echo("Mudlet's uninstall left the folder " .. NEW_NAME .. " (" .. why .. "). Trying again for up to "
        .. LEFTOVER_MAX_TRIES .. " seconds.")
    end
    tempTimer(1, "if ataxia and ataxia.updater and ataxia.updater.clearLeftover then ataxia.updater.clearLeftover("
      .. (tries + 1) .. ") end")
    return
  else
    ataxia_Echo("The folder " .. NEW_NAME .. " is still in the profile: " .. why .. ". Installing over it.")
  end
  ataxia.updater.installDownload(1)
end

-- Mudlet gives the answer of installPackage only as its return value (TLuaInterpreter::installPackage, 5.1.1): nil and
-- "a profile save is still in progress, try again later" when a save has not reported its end 1 s after its writes, or nil
-- and another reason. Until v4.7.639 the updater dropped that answer: the package was uninstalled, nothing was installed,
-- and the player saw only "did NOT complete" 30 s later, with no reason (Mike, 2026-12-08: "the sysupdate command unstills
-- but doesnt install the latest package"). Which refusal he got is not known: the next one is shown. An older Mudlet
-- returns nothing at all, so `nil` without a reason is no refusal; `false` is one.
-- Each refused try can hold Mudlet's screen for up to 1 s (Host::waitForProfileSave), so the tries are 2 s apart and few.
function ataxia.updater.installDownload(tries)
  tries = tries or 1
  local path = ataxia.updater._pendingInstall
  if not path then
    return
  end
  -- An install by hand while this waited (Mike did one, 37 s after the uninstall): installing the download too would
  -- make a second copy.
  if ataxia.updater._installOk then
    ataxia.updater.finishInstall(FINISH_MAX_TRIES)
    return
  end
  local called, ok, err = pcall(installPackage, path)
  if called and (ok or (ok == nil and err == nil)) then
    if type(err) == "string" and err ~= "" then ataxia.updater._installNote = err end
    tempTimer(1, [[ if ataxia and ataxia.updater and ataxia.updater.finishInstall then ataxia.updater.finishInstall() end ]])
    return
  end
  local why = called and tostring(err or ("installPackage returned " .. tostring(ok))) or tostring(ok)
  if called and savingRefusal(why) and tries < INSTALL_MAX_TRIES then
    if tries == 1 then
      ataxia_Echo("Mudlet is still saving the profile. The install waits for it, up to "
        .. (INSTALL_MAX_TRIES * INSTALL_RETRY_SECONDS) .. " seconds.")
    end
    tempTimer(INSTALL_RETRY_SECONDS, "ataxia.updater.installDownload(" .. (tries + 1) .. ")")
    return
  end
  ataxia.updater._installError = why
  ataxia.updater.finishInstall(FINISH_MAX_TRIES)
end

function ataxia.updater.onDownloadDone(_, filename)
  if filename == ataxia.updater.versionFile then
    local f = io.open(filename, "r")
    if f then
      local latest = f:read("*all"):gsub("%s+", "")
      f:close()
      os.remove(filename)
      ataxia.updater.latestKnown = latest
      if ataxia.updater.isNewer(latest, ataxiaVersion) then
        cecho("\n<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <orange>The Book of Leviticus v" .. ataxiaVersion .. " loaded.\n")
        cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <red>New version available: " .. latest .. "\n")
        cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <yellow>Type SYSUPDATE to update.\n")
        cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <yellow>It replaces edits inside " .. ataxia.updater.packageName() .. ". Keep your own items in your own folder.\n\n")
      else
        cecho("\n<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <green>The Book of Leviticus v" .. ataxiaVersion .. " is up to date.\n\n")
      end
    end
  elseif filename == ataxia.updater.packageFile then
    ataxia_Echo("Download complete. Saving your settings and a backup of your profile...")
    -- Store path in a global so string-lambda tempTimers can reference it.
    -- Function closures get destroyed with uninstallPackage; string lambdas survive.
    ataxia.updater._pendingInstall = ataxia.updater.packageFile
    ataxia.updater._installOk = false
    ataxia.updater._installError, ataxia.updater._installNote = nil, nil
    -- The mark counts from here as well: the chain after the download can take two minutes.
    ataxia.updater._busyUntil = now() + BUSY_SECONDS
    if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
    local backup, why = ataxia.updater.backupProfile()
    ataxia.updater._backupPath = backup
    ataxia.updater._backupError = why
    -- The save runs on a background thread. Give it a second before the first uninstall attempt.
    tempTimer(1, "ataxia.updater.swapPackage(1)")
  end
end

-- Runs after the install, because the file is complete only when the background save ends.
function ataxia.updater.reportBackup()
  local path = ataxia.updater._backupPath
  -- No attempt: an older updater, which makes no backup, ran the install of this version.
  if not path and not ataxia.updater._backupError then
    return
  end
  local f = path and io.open(path, "r")
  if f then
    f:close()
    cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <DimGrey>Your profile from before this update: " .. path .. "\n")
  else
    local why = ataxia.updater._backupError or "the file is not there"
    cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <red>The profile backup failed: " .. why .. "\n")
  end
  ataxia.updater._backupPath, ataxia.updater._backupError = nil, nil
end

-- Runs 1s after installPackage gave no refusal. On success, delete the
-- downloaded mpackage; on failure, keep it as evidence and tell the user --
-- previously the file was deleted blindly and a failed install left the
-- system uninstalled with no message at all.
-- Mudlet reads the package in (about 4s here), saves the profile, and raises its event when it gets to it. A fixed
-- 6s was 0.3s after that event on a fast PC, and a good update said "did NOT complete" when it was a little
-- slower (tools/mudlet_install_test.py, v4.7.582). So it waits for the event.
function ataxia.updater.finishInstall(tries)
  local path = ataxia.updater._pendingInstall
  if not path then
    return
  end
  tries = tries or 1
  if not ataxia.updater._installOk and tries < FINISH_MAX_TRIES then
    tempTimer(1, "ataxia.updater.finishInstall(" .. (tries + 1) .. ")")
    return
  end
  ataxia.updater._pendingInstall, ataxia.updater._busyUntil = nil, nil
  ataxia.updater.reportBackup()
  local why = ataxia.updater._installError or ataxia.updater._installNote
  ataxia.updater._installError, ataxia.updater._installNote = nil, nil
  if ataxia.updater._installOk then
    os.remove(path)
    -- The download of an updater up to v4.7.640, which a failed update kept (Mike's profile has one, 2026-12-08).
    local stale = getMudletHomeDir() .. "/" .. OLD_DOWNLOAD
    if stale ~= path then os.remove(stale) end
    -- Mudlet accepts a package whose Lua failed in part, and says so in the note.
    if why then
      cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <yellow>Mudlet said: " .. why .. "\n")
    end
  else
    cecho("\n<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <red>Update install did NOT complete!\n")
    if why then
      cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <red>Mudlet said: " .. why .. "\n")
    end
    cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <yellow>The package file was kept at: " .. path .. "\n")
    -- The folder that blocks an install by hand as well (Host::installPackage, 5.1.1: "A folder called ... is already in
    -- the profile"): named, so the player knows what to remove first.
    local folder = getMudletHomeDir() .. "/" .. NEW_NAME
    if not installed(NEW_NAME) and lfs and lfs.attributes and lfs.attributes(folder, "mode") == "directory" then
      cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <yellow>First delete or rename the folder " .. folder .. " (close Mudlet if Windows says a file in it is open).\n")
    end
    -- Not "retry SYSUPDATE": that alias went with the package.
    cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <yellow>Install that file by hand: Package Manager, then Install. SYSUPDATE comes back with it.\n\n")
  end
end

-- Confirms the install actually happened (sysInstallPackage only fires on a
-- real, successful install) and cross-checks the version that came in.
function ataxia.updater.onInstalled(_, name)
  if not ataxia.updater.isOurs(name) then
    return
  end
  ataxia.updater._installOk = true
  tempTimer(1, string.format("ataxia.updater.removeOther(%q)", name))
  local latest = ataxia.updater.latestKnown
  -- Only when ours is OLDER: `latestKnown` is from the last check, so after an import by hand of a newer
  -- package it is the old number (the maintainer saw "Installed v4.7.583 but the latest version is v4.7.563").
  if latest and ataxiaVersion and ataxia.updater.isNewer(latest, ataxiaVersion) then
    -- GitHub's releases/latest/download redirect is CDN-cached for a few
    -- minutes after a release publishes, and version.txt can run ahead of
    -- the pushed tags -- either way an old asset installs as "success".
    cecho("\n<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <red>Installed v" .. ataxiaVersion .. " but the latest version is v" .. latest .. ".\n")
    cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <yellow>GitHub may still be propagating the new release. Try SYSUPDATE again in a few minutes.\n\n")
  end
  if ataxia.updater._pendingInstall then
    cecho("<a_darkcyan>(<a_darkmagenta>LEVI<a_darkcyan>): <DimGrey>If the Package Manager window is open, close and reopen it to see the updated package.\n")
  end
end

-- Mudlet's arguments after the message are not the same in every version (a URL, or the local file), so any of them
-- that names our download counts.
function ataxia.updater.onDownloadError(_, errMsg, ...)
  local ours, package = false, false
  for _, v in ipairs({ errMsg, ... }) do
    v = tostring(v or "")
    if v:find("haterade22/LEVI%-Achaea") or v:find("version%.txt") or v:find("levi_version_check", 1, true) then ours = true end
    if v:find("Levi_update.mpackage", 1, true) or v:find("Book_of_Leviticus.mpackage", 1, true) then ours, package = true, true end
  end
  if ours then
    ataxia_Echo("Update check failed: " .. tostring(errMsg))
  end
  -- A failed download ends the update: the next SYSUPDATE must not wait 3 minutes for a result that never comes.
  if package then
    ataxia.updater._busyUntil = nil
  end
end

-- Register event handlers via anonymous handlers so they survive uninstallPackage.
-- The old approach used YAML eventHandlers + a dispatch function named after the script,
-- but those handlers get removed when the package is uninstalled during self-update.
-- By name, and never by a kept id: `ataxia` is saved to disk, so a kept id is from an earlier session, and
-- killAnonymousEventHandler then removes the handler of another script that has this number now. Until v4.7.585
-- each update did that. Mudlet replaces a handler of the same name by itself.
local function on(event, handler)
  if registerNamedEventHandler then
    registerNamedEventHandler("LEVI updater", event, event, handler)
  else
    registerAnonymousEventHandler(event, handler) -- a Mudlet before 4.14
  end
end
on("sysDownloadDone", ataxia.updater.onDownloadDone)
on("sysDownloadError", ataxia.updater.onDownloadError)
on("sysInstallPackage", ataxia.updater.onInstalled)

-- Check for updates on load
registerAnonymousEventHandler("sysLoadEvent", function()
  -- `ataxia` is saved to disk during an update: no update of an earlier session runs now.
  ataxia.updater._busyUntil, ataxia.updater._pendingInstall, ataxia.updater._installOk = nil, nil, nil
  tempTimer(5, function() ataxia.updater.checkVersion() end)
  -- Both there from an earlier session: the new name stays.
  tempTimer(2, string.format("ataxia.updater.removeOther(%q)", NEW_NAME))
end)
