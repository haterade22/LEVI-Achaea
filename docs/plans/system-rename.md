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
| 2 | The package file and the Mudlet folder `Levi_Ataxia` | open |
| 3 | The names inside the code | open, last |

**Until stage 2 and stage 3 are released:** do not rename `Levi_Ataxia` or an `ataxia*` name in other work. A half of a rename is worse than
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

The new name of the package is `Book_of_Leviticus`.

**Why it is not a search and replace:**

1. **An installed copy downloads one fixed URL**, `releases/latest/download/Levi_Ataxia.mpackage` (`021_Auto_Update.lua`, `UPDATE_URL`), then runs
   `uninstallPackage("Levi_Ataxia")` and installs the file. A release without that asset stops the update of every player for good.
2. **A player with both packages runs each trigger twice.** So the new package must remove the old one, also when a player installs it by hand.
3. **Two handlers know our package by the word "Ataxia"** in its name: `ataxia_updateApplied` (`003_Install_System.lua`) and
   `ataxia.updater.onInstalled` (`021_Auto_Update.lua`). With the new name they do nothing: the settings do not load after an update, and the updater
   says that the install did not complete. `system_packageName` takes that name too.

**The order:**

1. **A release that knows both names** (still called `Levi_Ataxia`): the two handlers accept both, the swap removes whichever is installed, and the updater
   reads its asset name from one constant. Nothing else changes. A copy older than this release cannot do step 2 cleanly, so this release must be out for
   some weeks.
2. **The release with the new name.** `build.yml` publishes the same content as both assets, `Book_of_Leviticus.mpackage` and `Levi_Ataxia.mpackage`. Mudlet takes the
   name of a package from its `config.lua`, not from the file name (check this first), so a very old copy that downloads the old asset also gets the new package.
   At its first load the new package removes `Levi_Ataxia` when that is installed.
3. **The old asset stays** in each release until we know that nobody needs it.

**What names the package today:** `tools/convert_to_muddler.py` (`PACKAGE_NAME`, `INCLUDE_ROOTS`), `muddler_project/mfile`, `build.sh`, `.github/workflows/build.yml`,
`.github/workflows/dmap.yml` (a comment), `.vscode/tasks.json`, `tools/release.py` and its test, the skills `build` and `version-bump`, `021_Auto_Update.lua`, the
`hierarchy` row and the `packageName` of each item in `src_new/`, the folders `src_new/*/levi_ataxia/`, and the documents. The `hierarchy` rows and the folders change with a script, in the
quiet time of stage 3; until then the converter can map the root name.

**The test that only the maintainer can do:** on a spare Mudlet profile, install the last `Levi_Ataxia` release, type `sysupdate`, and look: one package in the package manager,
the settings are there, a trigger fires once. Our tests cannot show this, because the order of Mudlet's install events is not in our mock.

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
