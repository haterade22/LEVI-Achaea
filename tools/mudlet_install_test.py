#!/usr/bin/env python3
"""Install and update our package in a REAL Mudlet, apart from the player's own one. Windows, by hand, not in CI.

    python tools/mudlet_install_test.py --new Book.mpackage --old Levi_Ataxia-4.7.577.mpackage [--old ...]

    --new FILE      the package with the new name: muddler_project/build/Book_of_Leviticus.mpackage after ./build.sh
    --old FILE      a package with the name Levi_Ataxia (a release before v4.7.586). Repeat it: each one is an installed copy
                    that updates. The first one must be from v4.7.582 to v4.7.585: the cases "back to the old name" use it
    --mudlet DIR    the folder of Mudlet.exe (default: the newest app-* of this machine)
    --work DIR      where the copy of Mudlet and the profiles go (default: a new folder in TEMP, deleted at the end)
    --keep          keep that folder
    --only TEXT     only the cases whose name has this text
    --old-updater-package FILE
                    a Book_of_Leviticus package from v4.7.586 to v4.7.641 (its updater has no clearLeftover). Only for the
                    case "... the installed copy's updater", which shows that such an updater fails where v4.7.642 gets
                    through; without it that case is skipped, with the reason printed

Why. An installed copy updates itself: it uninstalls the package that its own code came from, and installs a file. Our Lua
tests use a mock, so they cannot show the order of Mudlet's events, what it refuses, or what is left in the profile.

How it stays apart. A copy of Mudlet with its own portable.txt, USERPROFILE and TEMP; a profile without a game; --offline;
Mudlet's own update off; a hidden desktop, so no window comes up. It never gives Mudlet a package on the command line,
because a running Mudlet would take that one.

Each case is a fresh profile. A Lua driver in it installs, updates, waits, and writes what it found to a file.

Exit status: 0 = each case is as expected, 1 = one is not, 2 = NOT RUN.
"""
import argparse
import ctypes
import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

OLD, NEW = "Levi_Ataxia", "Book_of_Leviticus"
LIMIT = 150     # seconds for one start of Mudlet

PROFILE = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE MudletPackage>
<MudletPackage version="1.001">
<ScriptPackage><Script isActive="yes" isFolder="no"><name>test driver</name><packageName></packageName>
<script>dofile([[%s]])</script><eventHandlerList/></Script></ScriptPackage>
</MudletPackage>
"""

# One step runs when the one before it has ended. Nothing here may live in our package, because it goes away.
DRIVER = r"""
local OUT, STEPS = [[%(out)s]], { %(steps)s }
local T0 = getEpoch()
local function log(s) local f = io.open(OUT, "a"); f:write(string.format("%%5.1f ", getEpoch() - T0) .. s .. "\n"); f:close() end
DRV = DRV or { i = 0 }
if not DRV.on then
  DRV.on = true
  local real = cecho
  DRV.said = {}
  cecho = function(a, b)
    local s = tostring(b or a)
    DRV.said[#DRV.said + 1] = s
    if s:find("[Uu]pdate") or s:find("Removed the package") or s:find("twice") or s:find("profile") then
      log("says " .. s:gsub("<[%%w_]+>", ""):gsub("\n", ""))
    end
    return real(a, b)
  end
  registerAnonymousEventHandler("sysLuaError", function(_, e) log("ERROR " .. tostring(e):gsub("\n", " ")) end)
  registerAnonymousEventHandler("sysInstallPackage", function(_, n) log("event install " .. tostring(n)) end)
  registerAnonymousEventHandler("sysUninstallPackage", function(_, n) log("event uninstall " .. tostring(n)) end)
end
function DRV.ours()
  local t = {}
  for _, p in ipairs(getPackages()) do if p == "%(old)s" or p == "%(new)s" then t[#t + 1] = p end end
  table.sort(t)
  return #t > 0 and table.concat(t, "+") or "none"
end
function DRV.look(tag)
  local text = table.concat(DRV.said, "")
  log(string.format("%%s packages=%%s version=%%s copies=%%d marker=%%s loaded=%%s failed=%%s removed=%%s", tag, DRV.ours(), tostring(ataxiaVersion),
    exists("Sysupdate", "alias"), tostring(ataxia and ataxia.settings and ataxia.settings.testMarker), tostring(ataxia and ataxia.loaded),
    tostring(text:find("did NOT complete") ~= nil or text:find("Update stopped") ~= nil), tostring(text:find("Removed the package") ~= nil)))
end
function DRV.install(path) local ok, err = installPackage(path); log("installPackage " .. tostring(ok) .. " " .. tostring(err)) end
-- What SYSUPDATE does after its download: the installed copy's own code, with a file from this disk. The download's name is
-- the installed copy's own (ataxia.updater.downloadPath; Levi_update.mpackage up to v4.7.640), or `name`.
function DRV.update(path, name)
  local copy = name and (getMudletHomeDir() .. "/" .. name)
    or (ataxia.updater.downloadPath and ataxia.updater.downloadPath()) or (getMudletHomeDir() .. "/Levi_update.mpackage")
  local a = assert(io.open(path, "rb")); local b = assert(io.open(copy, "wb")); b:write(a:read("*a")); a:close(); b:close()
  ataxia.updater.packageFile = copy
  ataxia.updater.onDownloadDone("sysDownloadDone", copy)
end
function DRV.next()
  DRV.i = DRV.i + 1
  local s = STEPS[DRV.i]
  if not s then log("DONE"); closeMudlet(); return end
  local ok, err = pcall(s[2])
  if not ok then log("STEP ERROR " .. tostring(err)) end
  tempTimer(s[1], [[DRV.next()]])
end
tempTimer(4, [[DRV.next()]])
"""


class STARTUPINFO(ctypes.Structure):
    _fields_ = [("cb", ctypes.c_uint32), ("r1", ctypes.c_wchar_p), ("lpDesktop", ctypes.c_wchar_p), ("lpTitle", ctypes.c_wchar_p)] + \
               [(n, ctypes.c_uint32) for n in ("x", "y", "xs", "ys", "xc", "yc", "fill", "flags")] + \
               [("show", ctypes.c_uint16), ("cb2", ctypes.c_uint16), ("r2", ctypes.c_void_p), ("i", ctypes.c_void_p), ("o", ctypes.c_void_p), ("e", ctypes.c_void_p)]


class PROCESS(ctypes.Structure):
    _fields_ = [("process", ctypes.c_void_p), ("thread", ctypes.c_void_p), ("pid", ctypes.c_uint32), ("tid", ctypes.c_uint32)]


def not_run(why):
    print("NOT RUN: mudlet_install_test: " + why, file=sys.stderr)
    sys.exit(2)


def start(exe, args, env, cwd, desktop):
    """subprocess cannot name a desktop, so this calls CreateProcessW."""
    k = ctypes.windll.kernel32
    info, proc = STARTUPINFO(), PROCESS()
    info.cb, info.lpDesktop = ctypes.sizeof(info), desktop
    block = ctypes.create_unicode_buffer("".join("%s=%s\0" % kv for kv in sorted(env.items(), key=lambda kv: kv[0].upper())) + "\0")
    line = ctypes.create_unicode_buffer(subprocess.list2cmdline([exe] + args))
    if not k.CreateProcessW(exe, line, None, None, False, 0x400, block, cwd, ctypes.byref(info), ctypes.byref(proc)):
        not_run("Mudlet did not start (Windows error %d)" % k.GetLastError())
    k.CloseHandle(ctypes.c_void_p(proc.thread))
    return proc


class Mudlet:
    def __init__(self, source, work):
        self.work, self.app = work, os.path.join(work, "app")
        self.home, self.temp, self.data = (os.path.join(work, d) for d in ("home", "temp", "data"))
        for d in (self.home, self.temp, self.data):
            os.makedirs(d)
        shutil.copytree(source, self.app)
        with open(os.path.join(self.app, "portable.txt"), "w", encoding="utf-8") as fh:
            fh.write(self.data.replace("\\", "/"))
        with open(os.path.join(self.data, "Mudlet.ini"), "w", encoding="utf-8") as fh:
            fh.write("[General]\nmcpServerEnabled=false\ntelnetHandlerEnabled=false\n\n[DBLSQD]\nautoDownload=false\n")
        self.env = dict(os.environ, USERPROFILE=self.home, HOME=self.home, TEMP=self.temp, TMP=self.temp,
                        APPDATA=os.path.join(self.home, "roaming"), LOCALAPPDATA=os.path.join(self.home, "local"))
        self.env.pop("XDG_CONFIG_HOME", None)
        self.desktop = "levi_install_test"
        u = ctypes.windll.user32
        u.CreateDesktopW.restype = ctypes.c_void_p
        self.handle = u.CreateDesktopW(self.desktop, None, None, 0, 0x10000000, None)
        if not self.handle:
            not_run("no hidden desktop")

    def run(self, name, steps):
        """Start Mudlet with the profile `name` (made at its first start) and the steps; give back what the driver wrote."""
        folder = os.path.join(self.data, "profiles", name)
        saves = os.path.join(folder, "current")
        out = os.path.join(self.work, name + ".log")
        driver = os.path.join(self.work, name + ".lua")
        with open(driver, "w", encoding="utf-8") as fh:
            fh.write(DRIVER % {"out": out.replace("\\", "/"), "steps": ", ".join("{ %d, function() %s end }" % s for s in steps), "old": OLD, "new": NEW})
        if not os.path.isdir(saves):
            os.makedirs(saves)
            with open(os.path.join(saves, "2026-01-01#00-00-00.xml"), "w", encoding="utf-8") as fh:
                fh.write(PROFILE % driver.replace("\\", "/"))
        before = len(open(out, encoding="utf-8").read()) if os.path.exists(out) else 0
        proc = start(os.path.join(self.app, "Mudlet.exe"), ["--profile", name, "--offline"], self.env, self.app, self.desktop)
        k, handle = ctypes.windll.kernel32, ctypes.c_void_p(proc.process)
        ended = k.WaitForSingleObject(handle, LIMIT * 1000) == 0
        if not ended:
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True, stdin=subprocess.DEVNULL)
            k.WaitForSingleObject(handle, 10000)
        k.CloseHandle(handle)
        text = open(out, encoding="utf-8", errors="replace").read()[before:] if os.path.exists(out) else ""
        return text + ("" if ended else "TIMEOUT: Mudlet was stopped after %d s\n" % LIMIT)

    def close(self):
        ctypes.windll.user32.CloseDesktop(ctypes.c_void_p(self.handle))


def lua(path):
    return "[[%s]]" % os.path.abspath(path).replace("\\", "/")


def version(path):
    import zipfile
    return re.search(r"version = \[\[(.*?)\]\]", zipfile.ZipFile(path).read("config.lua").decode()).group(1)


def cases(new, olds, old_updater=None):
    """[(name, [steps of each start], the last `look` must have this)]"""
    out = []
    mark = "ataxia.settings = ataxia.settings or {}; ataxia.settings.testMarker = 'mine'; ataxia_saveSettings(false); DRV.look('start')"
    look = (1, "DRV.look('end')")

    def want(name, v, removed="false"):
        return "end packages=%s version=%s copies=1 marker=mine loaded=true failed=false removed=%s" % (name, v, removed)
    for old in olds:
        v = version(old)
        out.append(("update %s to the new name" % v, [[(8, "DRV.install(%s)" % lua(old)), (3, mark), (20, "DRV.update(%s)" % lua(new)), look]],
                    want(NEW, version(new))))
        out.append(("by hand over %s" % v, [[(8, "DRV.install(%s)" % lua(old)), (3, mark), (12, "DRV.install(%s)" % lua(new)), look]],
                    want(NEW, version(new), "true")))
    # installPackage gives each Lua error of the load as its second value. tools/check_load.py is the fast form, in CI.
    out.append(("fresh install", [[(8, "DRV.install(%s)" % lua(new)), (3, mark), look]], "installPackage true nil"))
    # The usual update since v4.7.586: Book_of_Leviticus over Book_of_Leviticus (Mike, 2026-12-08: "the sysupdate command
    # unstills but doesnt install the latest package").
    out.append(("sysupdate with the same name", [[(8, "DRV.install(%s)" % lua(new)), (3, mark), (25, "DRV.update(%s)" % lua(new)), look]],
                want(NEW, version(new))))
    # Mike, 2026-12-08, the update to v4.7.640: "A folder called "Book_of_Leviticus" is already in the profile, so the package
    # could not be put in place." An uninstall that cannot delete every file leaves the folder, and still answers true
    # (Host::uninstallPackage, 5.1.1). A file held open in it makes that happen: Windows does not delete an open file.
    hold = (2, "DRV.held = assert(io.open(getMudletHomeDir() .. '/%s/held.txt', 'w')); DRV.held:write('x')" % NEW)
    out.append(("sysupdate over a folder left in the way, download named Levi_update",
                [[(8, "DRV.install(%s)" % lua(new)), (3, mark), hold, (30, "DRV.update(%s, 'Levi_update.mpackage')" % lua(new)), look]],
                'is already in the profile, so the package could not be put in place'))
    out.append(("sysupdate over a folder left in the way, download named after the package",
                [[(8, "DRV.install(%s)" % lua(new)), (3, mark), hold, (30, "DRV.update(%s, '%s.mpackage')" % (lua(new), NEW)), look]],
                want(NEW, version(new))))
    # Only our files are left, and the XML is held open for 6 s: Mudlet can neither delete it nor move it aside, so only the
    # updater's clearLeftover (retries for 10 s) gets the install through. "this tree's updater" loads 021_Auto_Update.lua
    # from this tree over the installed copy's, so no build is needed; the other case is the installed copy's own updater.
    updater = lua(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "src_new", "scripts", "levi_ataxia", "levi",
                               "ataxia", "misc_scripts", "021_Auto_Update.lua"))
    held = (2, "DRV.held = assert(io.open(getMudletHomeDir() .. '/%s/%s.xml', 'r'))" % (NEW, NEW))
    free = "tempTimer(6, function() DRV.held:close() end)"
    out.append(("sysupdate while our own XML is held open for 6 s, this tree's updater",
                [[(8, "DRV.install(%s)" % lua(new)), (3, mark), (2, "dofile(%s)" % updater), held,
                  (30, "DRV.update(%s); %s" % (lua(new), free)), look]], want(NEW, version(new))))
    # The contrast needs an updater from before v4.7.642: --new is built from this tree, and its updater gets through.
    if old_updater:
        out.append(("sysupdate while our own XML is held open for 6 s, an updater before v4.7.642",
                    [[(8, "DRV.install(%s)" % lua(old_updater)), (3, mark), held,
                      (30, "DRV.update(%s, '%s.mpackage'); %s" % (lua(new), NEW, free)), look]], "Update install did NOT complete"))
    last = olds[0]
    out.append(("back to the old name with sysupdate", [[(8, "DRV.install(%s)" % lua(new)), (3, mark), (20, "DRV.update(%s)" % lua(last)), look]],
                want(OLD, version(last))))
    out.append(("back to the old name by hand", [[(8, "DRV.install(%s)" % lua(new)), (3, mark), (12, "DRV.install(%s)" % lua(last)), look]],
                want(OLD, version(last), "true")))
    # Both are in the profile when Mudlet starts: an update or an install that did not get to its end.
    out.append(("both there at the start", [
        [(8, "DRV.install(%s)" % lua(last)), (3, mark),
         (8, "REAL = uninstallPackage; uninstallPackage = function() return nil, 'not now' end; DRV.install(%s)" % lua(new)),
         (4, "DRV.look('both'); saveProfile()")],
        [(12, "DRV.look('start')"), look]], want(NEW, version(new), "true")))
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--new", required=True)
    ap.add_argument("--old", action="append", required=True)
    ap.add_argument("--mudlet")
    ap.add_argument("--work")
    ap.add_argument("--keep", action="store_true")
    ap.add_argument("--only", default="")
    ap.add_argument("--old-updater-package")
    a = ap.parse_args()
    if os.name != "nt":
        not_run("this is for Windows")
    source = a.mudlet or max(glob.glob(os.path.join(os.environ["LOCALAPPDATA"], "Mudlet*", "app-*")), default=None, key=os.path.getmtime)
    if not source or not os.path.isfile(os.path.join(source, "Mudlet.exe")):
        not_run("no Mudlet.exe")
    work = os.path.abspath(a.work) if a.work else tempfile.mkdtemp(prefix="levi_mudlet_")
    if os.path.isdir(work) and os.listdir(work):
        not_run("%s is not empty" % work)
    os.makedirs(work, exist_ok=True)
    print("Mudlet  %s\nwork    %s" % (source, work))
    bad = 0
    mudlet = Mudlet(source, work)
    try:
        if not a.old_updater_package:
            print("SKIP  sysupdate while our own XML is held open for 6 s, an updater before v4.7.642: no --old-updater-package")
        for i, (name, starts, want) in enumerate(cases(a.new, a.old, a.old_updater_package)):
            if a.only not in name:
                continue
            at = time.time()
            text = "".join(mudlet.run("case%d" % i, steps) for steps in starts)
            good = want in text and text.count("DONE") == len(starts) and "STEP ERROR" not in text
            bad += not good
            print("%s  %s (%d s)" % ("PASS" if good else "FAIL", name, time.time() - at))
            shown = [r for r in text.split("\n") if r and (not good or r[6:].startswith(("end ", "ERROR")))]
            print("".join("        %s\n" % r[:230] for r in shown[:40]) + ("" if good else "        WANTED: %s\n" % want), end="")
    finally:
        mudlet.close()
        if not a.keep:
            for folder, _, files in os.walk(work):     # Mudlet writes its fonts read-only, and Windows does not delete those
                for f in files:
                    os.chmod(os.path.join(folder, f), 0o600)
            shutil.rmtree(work, ignore_errors=True)
            if os.path.exists(work):
                print("not deleted: " + work)
    print("%d case(s) not as expected" % bad if bad else "each case is as expected")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
