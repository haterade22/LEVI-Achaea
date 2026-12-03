# The rename to The Book of Leviticus, in stages

**The decision (the maintainer, 2026-12-03).** The system is not called "Ataxia" any more. Its name is **The Book of Leviticus**
(the same day's first choice, The Leviticus Code, is in v4.7.577 only). The short
name is **LEVI**, and the message prefix `(LEVI):` was there already. The reason: the system is the maintainer's own work now, and the
old name gave the credit to somebody else. The README keeps a credit for the system that this one started from, and for the GUI.

**The size (v4.7.575, `git grep` in `src_new/`).** 952 different names start with `ataxia`, used about 35,000 times. `ataxia` alone is
in 843 files, `ataxiaTemp` in 780, `ataxiaEcho` in 423, `ataxiaBasher` in 382. The package name `Levi_Ataxia` is in about 3,170 files, because each
item names its folder path. So this is done in stages. Each stage is its own release, and the game can be played between two stages.

| Stage | What | State |
|---|---|---|
| 1 | What a player sees and types, and the documents for players | v4.7.577; the final name v4.7.578 |
| 2 | The package file and the Mudlet folder: `Levi_Ataxia` became `Book_of_Leviticus` | step 1 (a release that knows both names) v4.7.582; step 2 v4.7.586 |
| 3 | The names inside the code | open, last |

**Until stage 3 is released:** do not rename an `ataxia*` name, the `Levi_Ataxia` in the `hierarchy` rows, or a folder `levi_ataxia/` in other work. A half of a rename is worse than
the old name. New code uses the names that are there.

## Stage 1: what a player sees and types (v4.7.577)

- The commands are `levi setup`, `levi tutorial`, `levibars`, `levichat`, `levidmg`. The aliases also take the old words, because players have them in
  their own aliases and keys. `atut`, `atinstall`, `abinstall`, `aninstall` and `aconfig` did not change.
- `levi setup guide core` and `levi setup install core` replace the word `ataxia` there. `ataxia` and `at` still work.
- The headings, the update messages, the tutorial page, the README, the title of the package and the title of a GitHub release have the new name.
- The gate: `tools/tutorial_pages.py --check` (CI step `tutorial`) fails when a text in the Lua files, the README or `GETTING_STARTED.md` has the old
  name or an old command. It does not read the inline scripts in `_groups.yaml`.

(The commands were `levi ...` once before. They were renamed to `ataxia ...` "for consistency with the system name"; see the changelog.)

## Stage 2: the package file

The name of the package is `Book_of_Leviticus` since v4.7.586. Before, it was `Levi_Ataxia`.

**Why it was not a search and replace:**

1. **A copy from before v4.7.586 downloads one fixed URL**, `releases/latest/download/Levi_Ataxia.mpackage` (`021_Auto_Update.lua`, `UPDATE_URL`), then runs
   `uninstallPackage("Levi_Ataxia")` and installs the file. A release without that asset stops the update of every player for good.
2. **A player with both packages runs each trigger twice.** So the new package must remove the old one, also when a player installs it by hand.
3. **Two handlers know our package by its name**: `ataxia_updateApplied` (`003_Install_System.lua`) and `ataxia.updater.onInstalled` (`021_Auto_Update.lua`). Until
   v4.7.582 they looked for the word "Ataxia". With another name they did nothing: no settings after an update, and "Update install did NOT complete!".

**Step 1, a release that knows both names: v4.7.582.** The package was still `Levi_Ataxia`. The two handlers ask `ataxia.updater.isOurs`. The swap of `sysupdate` removes whichever is
installed. `ataxia.updater.removeOther` removes the other name after an install by hand (the last install wins) and at the start of Mudlet (the new name stays).

**Step 2, the release with the new name: v4.7.586.** `PACKAGE_NAME` of the converter and the `mfile` have the new name. `build.yml` publishes the same content as two assets, `Book_of_Leviticus.mpackage`
and `Levi_Ataxia.mpackage`, and fails when one is missing. `UPDATE_URL` takes the first one. **The old asset stays in each release:** every copy from before step 2 downloads it, for as long as
somebody has one. `tools/test_release.py` (CI) compares the five places that have the name, and `tools/release.py post` looks at the assets of the release.

**A tree that was built before step 2 gave each item twice.** The converter deleted `muddler_project/src/<type>/<its own package name>/` only, and Muddler packs each folder there. Now it deletes the
whole type first. `muddler_project/build/` keeps its old files: `tools/release.py post` names them.

**Facts about Mudlet, read in its source (5.1.1, `Host.cpp`) and seen in the test below:**

- The name of a package is the `mpackage` of its `config.lua`. The name of the file does not matter. So an old copy that downloads `Levi_Ataxia.mpackage` gets the new package.
- The scripts of the new package run before `sysInstallPackage`. They replace the handlers of the old copy. So **also a copy older than step 1 updates cleanly**, and step 2 does not have to
  wait for weeks, as the first version of this plan said.
- Mudlet refuses to install a name that is installed, and it refuses to uninstall while a profile save runs.

**The test: `tools/mudlet_install_test.py`.** It starts a copy of the real Mudlet with its own data folder on a hidden desktop, and lets an installed package update itself. Run it for each
change of the updater. The results for v4.7.586:

| Case | From | Result |
|---|---|---|
| `sysupdate` to the new name | v4.7.582, .577, .400, .208, .100 | each time one package, `Book_of_Leviticus`; each alias once; the settings stay; no failure message |
| The new package installed by hand over the old one | the same five | the same, and the old package is removed |
| Back to the old name, with `sysupdate` and by hand | `Book_of_Leviticus` to v4.7.582 | one package, `Levi_Ataxia`; the settings stay |
| Both in the profile when Mudlet starts | v4.7.582 and the new name | the old one is removed |
| `sysupdate` with the real download from GitHub, after the release | v4.7.577 and .400 (the old asset), v4.7.586 (the new one) | the same as the first row |
| The loose XML imported by hand over the old package | v4.7.582, installed from its mpackage and from its XML | the same as the second row |
| `sysupdate` on a copy of the maintainer's own profile (by a script that is not in the repository) | v4.7.583 | one package before and after a restart; the settings, the hunting lists, 2,430 names and 80 areas are the same; the 14 items of other packages and the maintainer's own are byte for byte the same |

**It found a fault that every older release has.** The updater judged the install 6 seconds after the uninstall. On this fast PC Mudlet's install event came 0.3 s before that, and 3 of 4 runs of one case said
"Update install did NOT complete!" although the update was good. Since v4.7.582 the updater waits for the event, up to 30 seconds.

**The copy of the real profile found a second one.** The updater kept the ids of its event handlers in `ataxia.updater`, which is saved to disk. After a start of Mudlet those ids are from an earlier session, and each
update killed the handlers with these numbers: handlers of other scripts, until the next restart. Since v4.7.586 they are named handlers (`registerNamedEventHandler`). The new package does this work, so the
update to it is already safe.

Not covered: another version of Mudlet, a Mac or Linux, and a person at a real profile (the copy had no connection to the game).

**What still has the old name, until stage 3:** the `hierarchy` row and the `packageName` of each item in `src_new/`, `INCLUDE_ROOTS` in the converter, the folders `src_new/*/levi_ataxia/`, and
the group "Levi_Ataxia Init" inside the package. A player does not see these, except for that group in the script editor.

## Stage 3: the names inside the code

`ataxia`, `ataxiaTemp`, `ataxiaBasher`, `ataxiaNDB`, `ataxiaTables`, `ataxiagui`, `ataxiaEcho` and about 950 more, the event `ataxia system loaded`, the saved files, the folder names.
A player does not see them. It is the biggest change with the smallest gain, so it comes last.

**What must hold:**

- **Saved files.** `<profile>/ataxia`, `basher`, `basherpaths`, `andb`, `slcconfig`, `ataxiaNDB/` and `ataxia_bars_config.lua` hold each player's settings. The new code reads the old file when the
  new one is not there, and it does not delete the old one. Fix issue #177 (the restore from a backup deletes functions) before this stage.
- **Players' own code.** A player's alias can call `ataxiaEcho` or read `ataxia.afflictions`. The old global names stay as the same table for a long time (`ataxia = levi`), and the old event is raised
  beside the new one. A name that is a number or a string cannot be shared like that: list those first.
- **Other sessions.** Up to five sessions have branches. A rename of 35,000 places conflicts with each of them. So the rename is a script in `tools/`, which gives the same result each time, and
  which another session can run on its own branch before it rebases. It runs on a day when no other branch is open.
- **Never in the script's reach:** `tools/sim/forward.lua` and `tools/sim/gates_whole.json` (their bytes are hashed), `kb/raw/` (evidence), `CHANGELOG.md` (history), the log files of players.
- **Generated pages.** Several `kb/` pages and tools read the Lua sources by name (`kb_rules.py`, `kb_catalog.py`, `kb_sim.py`, `check_orphans.py`). Regenerate them in the same commit.
- **The proof.** The build before and the build after, with the names mapped back, must be the same bytes. That check is cheap, and it shows each place where the script did more than a rename.

**The order inside stage 3:** functions first (an old name that calls the new one is simple), then the tables that are not saved (`ataxiaTemp`, `ataxiaTables`, `ataxiagui`), then the saved ones, then the files and folders.

## Open decision

The repository is still called `LEVI-Achaea`. GitHub redirects a renamed repository, but the version check reads `raw.githubusercontent.com`, and it is not verified that this address redirects. Test that before anybody renames the repository.
