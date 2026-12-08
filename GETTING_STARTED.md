# Getting Started with The Book of Leviticus

## Quick Start

### 1. Build and Install

See [README.md](README.md) for full build instructions. The short version:

```bash
# One-command build (recommended)
./build.sh

# Or step by step:
python tools/convert_to_muddler.py --src ./src_new --output ./muddler_project
set JAVA_HOME=C:\Path\To\Java
cd muddler_project
/path/to/muddler/bin/muddle.bat
```

**VS Code**: Press `Ctrl+Shift+B` to build. **Claude Code**: Type `/build`.

Output: `muddler_project/build/Book_of_Leviticus.mpackage`

Install in Mudlet via Package Manager. **One-time:** add a saved variable `_ataxia_backup` (type: table) in Mudlet's Variables panel — it's the profile-backup fallback the resilient loader uses if a disk save goes missing. Installing loads your settings automatically; reconnect to Achaea for GMCP.

### 2. Verify GMCP is Enabled

The system relies heavily on GMCP for real-time game data. In Mudlet:
1. Go to Settings > Protocols
2. Ensure "Enable GMCP" is checked
3. Reconnect to Achaea if needed

### 3. First-Time Setup (In-Game)

> **The quick way: type `atut`.** The tutorial walks you through the install, your first hunt, the
> Mnemosyne, duels and group fights, one short lesson at a time. It asks you once by itself after the
> install. The same lessons are a page: [docs/tutorial.md](docs/tutorial.md).

The setup wizard has every setting:

```
levi setup
```

#### Step 1: Install the subsystems

```
atinstall          -- Core system (type twice within 5s to confirm). Run it ONCE: it resets your settings
abinstall          -- Basher (hunting system). It fills in what is missing and keeps your own values
```

The name database makes itself on the first load. `aninstall` **erases** it and starts an empty one, so
you need that command only if you want to throw the names away.

Or use `levi setup install` for a guided walkthrough that explains each step.

#### Step 2: Configure your settings

The setup wizard has individual pages for each area:

```
levi setup class           -- Set your class (auto-detects via GMCP)
levi setup separator       -- Command separator (default ;)
levi setup weapons         -- Weapon IDs for your class
levi setup basher          -- Flee thresholds, gold pack, shield swap
levi setup sipping         -- Health/mana sip percentages
levi setup tracking        -- Affliction tracking settings
levi setup combat          -- Party relay, auto-loot, gag clot, Serpent attack first
levi setup gui             -- Toggle the GUI on/off
levi setup ndb             -- City highlight colours, enemy formatting
```

#### Step 3: Learn what's configurable

For a full walkthrough of every option in each subsystem:

```
levi setup guide           -- Overview of all three guides
levi setup guide core      -- Core: separator, prompt, defences, highlights, priorities
levi setup guide basher    -- Hunting: targets, flee, danger, gold, shields, rageraze
levi setup guide ndb       -- Players: city colours, enemy format, notes, whois
```

#### Step 4: Check your settings

```
levi setup status          -- One-page overview of all current values
```

### 4. Updating the System

The system checks for updates automatically on every login (5 seconds after load). If a new version is available, you'll see a notification.

To update:
```
sysupdate
```

This downloads the latest package from GitHub, replaces the old installation, and cleans up automatically. No manual download or reinstall needed.

**An update replaces every edit you made inside `Book_of_Leviticus`.** It uninstalls the whole package and installs the new one, so it cannot keep a changed trigger, alias or script. See [Keeping Your Own Changes](#keeping-your-own-changes).

### 5. Test Basic Functionality

```lua
-- Test mapper
mconfig

-- Check that the core is loaded
display(ataxia)

-- Create GUI
ataxiagui_Create()
```

---

## System Overview

### Mudlet Mapper (mmp)

Navigation and pathfinding with speedwalking, fast travel, and balance-aware movement.

```lua
mconfig                      -- Configure mapper
mmp.gotoRoom(12345)          -- Speedwalk to room
mmp.gotoArea("Ashtan")       -- Go to area entrance
```

### The combat core

The engine (in Lua: the table `ataxia`): affliction tracking, curing, defense management, limb tracking.

**Location**: `src_new/scripts/levi_ataxia/levi/ataxia/`

```lua
display(ataxia.afflictions)  -- View current afflictions
display(ataxia.defences)     -- View active defenses
ataxia.target                -- Current combat target
```

### Class Offense Modules

Automated combat for 18+ classes. Each class has its own subdirectory under `src_new/scripts/levi_ataxia/levi/levi_scripts/`.

| Class | Command | Kill Route |
|-------|---------|------------|
| Serpent | `zz`/`vv`/`xx`, `sr` in a group | Ekanelia lock, darkshade, scytherus. `aconfig serpent attackfirst on\|off` sends the attack as each round's first command (off by default) |
| Shaman | `zz` | Tzantza, affliction locks, bleed |
| Blademaster | `bmd`/`bmbs`, `sr` in a group | Limb prep, brokenstar |
| Infernal DWC | `zz` | Vivisect, damage kill |
| Apostate | `zz`/`xx`, `vv` or `sr` in a group | Lock, corrupt, vivisect |
| Monk (Shikudo) | `zz`/`xx`, `sr`/`srd` in a group | Limb prep, spinkick |
| Monk (Tekura) | `zz`/`vv`, `sr` or `srd` in a group | Backbreaker; kai enfeeble and cripple in a group |
| Magi | `xx`/`vv`/`ww`/`zz`/`cc`, `sr` in a group | Fire burns, glaciate, water freeze, salve push, lock. The tutorial teaches this class: `atut duel`, `atut group` |

### Automated Basher

PvE hunting system with 20+ class support, area pathing, and safety features.

**Location**: `src_new/scripts/levi_ataxia/levi/ataxia/basher/` and `genrunning/`

| Key or command | What it does |
|---|---|
| **F3** | Manual hunt on or off: you walk, it fights, and each denizen you meet joins the area's target list |
| **F1** | Area hunt on or off: it walks the area and fights. It needs a target list and the mapper (below) |
| `bash pause` | Hold, and go on |
| `why` | What it chose last, and why it waits |

The area hunt, `goto` and the walks away from danger use the Mudlet **mapper**, which is a package of its
own (Package Manager > mudlet-mapper). The lessons of `atut hunt` go through all of it.

```lua
-- The same from Lua, for your own scripts
ataxiaBasher_manual()         -- F3
ataxiaBasher_areabash()       -- F1

-- Configure
ataxiaBasher.goldPack = "pack12345"
ataxiaBasher.shieldTimers = { ["a mhun knight"] = 4.7 }
ataxiaBasher.ldeckRules = {
  { mob = "an elite mhun keeper", count = 3, cards = {"maran", "matic"} },
}
```

### Gear Management

Audit your gear inventory and find Best-in-Slot items for PvE.

```lua
gearaudit            -- Scan all gear (GEAR LIST ALL + GEAR PROBE)
gearaudit show       -- Full table of every item and what it does
gearaudit detail 1667 -- Every raw effect line for one item
gearaudit bis        -- PvE Best-in-Slot analysis (per set + overall)
gearaudit bis head   -- BiS for a specific slot
gearaudit score 1667 -- Detailed score breakdown for an item
gearaudit scrap      -- Items to scrap -- AUTO-SENDS the GEAR SCRAP commands
```

Scoring prioritizes: damage % > celerity > burst > resistance penetration > crit > survivability. Weights are configurable via `gearAudit.config.bisWeights`.

`gearaudit show` and `gearaudit bis` never truncate — columns size themselves to your data and long effect text wraps onto continuation rows, fitted to your console width. If an effect prints as a full raw game sentence rather than a short summary, that is a wording the summarizer has no pattern for yet.

> **Warning:** `gearaudit scrap` is destructive and has no confirmation prompt. It queues `GEAR SCRAP <id> CONFIRM` for every recommendation and sends them, one per balance. Review `gearaudit bis` before running it.

### Custom GUI (ataxiagui)

Health/mana gauges, map display, tabbed chat, balance indicators.

```lua
ataxiagui_Create()  -- Create the GUI
```

### Player Database (ataxiaNDB)

Tracks player information via the Achaea API.

```lua
ataxiaNDB_isEnemy("PlayerName")
ataxiaNDB_getCitizenship("PlayerName")
ataxiaNDB_getColour("PlayerName")
```

---

## Source Code Layout

### File Organization

Each `.lua` file has a YAML metadata header and uses numbered prefixes for load order:

```
src_new/
├── scripts/levi_ataxia/levi/
│   ├── ataxia/                    # Core combat system
│   │   ├── 017_Affliction_Management.lua
│   │   ├── affliction_tracking_v2/  # V2 (deactivated, stubs route to V3)
│   │   ├── affliction_tracking_core/ # V3 probability engine (single source of truth)
│   │   ├── basher/                  # Bashing attack builders
│   │   ├── genrunning/              # Basher API and automation
│   │   ├── deffing/                 # Defense tracking
│   │   └── ...
│   └── levi_scripts/              # Class offense modules
│       ├── serpent/
│       ├── shaman/
│       ├── blademaster/
│       ├── dwc/
│       ├── apostate/
│       └── ...  (18+ class dirs)
├── triggers/                      # 1800+ game text triggers
├── aliases/                       # Command aliases
├── timers/                        # Timer definitions
└── keys/                          # Key bindings
```

### Finding Code

- **Affliction tracking**: `scripts/.../ataxia/017_Affliction_Management.lua`
- **V3 tracker**: `scripts/.../ataxia/affliction_tracking_core/007_Branching_State_Tracker.lua` + `008_V3_Integration.lua`
- **Class offense**: `scripts/.../levi_scripts/<class>/`
- **Basher**: `scripts/.../ataxia/basher/` and `genrunning/`
- **GUI**: search `scripts/` for GUI creation files
- **Triggers**: `triggers/levi_ataxia/` organized by subsystem

### Group Hierarchy

Each item type has a `_groups.yaml` defining the folder tree in Mudlet. The conversion script uses these to build the JSON hierarchy that Muddler consumes.

---

## Common Tasks

### Updating the Package

**For users**: Just type `sysupdate` in-game. It replaces edits inside `Book_of_Leviticus`: see [Keeping Your Own Changes](#keeping-your-own-changes).

**For developers releasing a new version**:
1. Bump version: `/version-bump <new_version>` in Claude Code, or manually update `version.txt`, `muddler_project/mfile`, and `ataxiaVersion` in `_groups.yaml`
2. Build: `./build.sh` or press `Ctrl+Shift+B` in VS Code
3. Commit, tag, and push: `git tag v<version>` → `git push && git push origin v<version>`
4. CI/CD automatically creates a GitHub Release with the `.mpackage`

> **Run `git config core.hooksPath .githooks` once** (see [CONTRIBUTING.md](CONTRIBUTING.md), "One-time setup"): the pre-push hook then refuses the mistakes below.
>
> **Push the one tag by name — never `git push --tags`.** It pushes every stale local tag too,
> and each one fires the release workflow against *that tag's old source*. GitHub picks
> "Latest" by publish time rather than version number, so a stale release published last
> hijacks `releases/latest/download/Book_of_Leviticus.mpackage` — the URL `sysupdate` installs from.

### Rebuild After Editing

After modifying files in `src_new/`, rebuild:

```bash
./build.sh                 # Full build
./build.sh --convert-only  # Convert only (skip Muddler)
./build.sh --dry-run       # Preview without writing
```

Or press `Ctrl+Shift+B` in VS Code, or use `/build` in Claude Code.

Then reinstall the `.mpackage` in Mudlet.

### Run Tests

```bash
python -B tools/ci_local.py                                # every step of CI's validate job; push only on "Ready to push: YES"
python tools/run_lua_tests.py [src_new/tests/test_x.lua]   # the Lua suite only, or one file
```

Use a Python that has `lupa` (it embeds Lua 5.1, the Lua that Mudlet runs) and `pyyaml`. A bare `lua` is often 5.4 and gives false failures. Tests use `src_new/tests/mock_mudlet.lua` to stub the Mudlet API so combat logic can run outside the client.

`python -B tools/ci_local.py --list` prints each CI step and what it proves (see [CONTRIBUTING.md](CONTRIBUTING.md), "CI").

### Build a Separate Package

```bash
python tools/convert_to_muddler.py --src ./src_new --output ./my_project \
  --package-name My_Package --package-title "My Package" --include-roots My_Package
```

See `python tools/convert_to_muddler.py --help` for all options.

---

## Dependencies and Load Order

1. **mmp** loads first (navigation foundation)
2. **ataxia** loads second (combat core)
3. **ataxiagui** needs ataxia
4. **ataxiaBasher** needs ataxia
5. **ataxiaNDB** is independent

Load order within each group is controlled by the numbered file prefixes.

---

## Extending the System

### Keeping Your Own Changes

`sysupdate` uninstalls the package, `Book_of_Leviticus`, and installs the new version. Before v4.7.586 the package was called `Levi_Ataxia`: `sysupdate` removes that one too.

| What you changed | After `sysupdate` |
|---|---|
| A trigger, alias, script, timer or key inside `Book_of_Leviticus` | Replaced |
| A new item that you put in a `Book_of_Leviticus` folder | Removed |
| Items in your own top-level folder, outside `Book_of_Leviticus` | Kept |
| Settings in the saved files (`ataxia`, `basher`, `basherpaths`, `andb`, `slcconfig` in your profile folder) | Kept |

**Put your own items in your own top-level folder.** To change how a package trigger behaves, turn nothing off inside the package: add your own trigger or alias in your folder. If you must edit a package item, keep a copy of the edit in your folder too, because the update replaces it.

**Backups (since v4.7.478).** Before it uninstalls the package, `sysupdate` saves your settings and your whole profile to `<profile>/sysupdate_backups/`. `backup_1.xml` is the newest, and the last 3 stay. The update prints the path when it finishes, or a red line if the backup failed. The update continues if the backup fails.

To get an edit back:
1. Open `backup_1.xml` in a text editor. Do not import it: it holds the whole profile, and importing it would add a second copy of everything.
2. Search for the name of your item.
3. Copy your code into a new item in your own folder.

### Custom Aliases

```lua
-- Alias: ^target (.+)$
ataxia.target = matches[2]
echo("Target set to: " .. ataxia.target)
```

### Event Handlers

```lua
registerAnonymousEventHandler("gmcp.Char.Vitals", "myVitalsHandler")

function myVitalsHandler()
    -- Your code here
end
```

### Adding Functions

```lua
function ataxia.myCustomFunction()
    -- Your code here
end
```

---

## Troubleshooting

### Scripts Won't Load
1. Check Mudlet's error console for syntax errors
2. Verify GMCP is enabled (Settings > Protocols)
3. Ensure the package installed correctly (Package Manager shows it)

### Finding Functions
Use your editor's search across `src_new/`:
```bash
grep -r "functionName" src_new/
```

---

## Development Tools

| Tool | Purpose |
|------|---------|
| `build.sh` | One-command build: `./build.sh [--dry-run] [--convert-only]` |
| `.vscode/tasks.json` | VS Code build/test tasks (`Ctrl+Shift+B`) |
| `.luacheckrc` | Lua 5.1 linter config (run with `luacheck src_new/`) |
| `stylua.toml` | Lua formatter config (run with `stylua src_new/path/to/file.lua`) |
| `.github/workflows/build.yml` | CI/CD: syntax check, version check, tests, release builds |
| `.claude/skills/` | Slash commands for Claude Code (`/build`, `/version-bump`, `/verify`, `/kb-ingest` and others) |
| `.claude/agents/` | Custom subagents for offense development, builds, and team work |
| `.claude/hooks/` | Hook scripts for Claude Code (they do not run today; see below) |

## Claude Code Hooks

Eight hook scripts live in `.claude/hooks/` and are registered in `.claude/settings.local.json`. **None of them runs today.** Claude Code reads settings only from the folder a session starts in, and sessions start in the parent folder. Three of them (`block-git-bypass.sh`, `lint-before-commit.sh`, `protect-config.sh`) also read `$TOOL_INPUT`, while hook input arrives on stdin, so they could not block. The facts and their sources are in `docs/reference/harness-facts.md`. Do not rely on a hook. The gates that work are `tools/ci_local.py` before a push and CI after it.

## Further Documentation

| Document | Purpose |
|----------|---------|
| [README.md](README.md) | Project overview, build instructions, repo structure |
| [CLAUDE.md](CLAUDE.md) | Rules for every change (build, test, release, conventions) and the index ("Where Things Are") to the system, class and game documents |
| [CHANGELOG.md](CHANGELOG.md) | Detailed change history |
| [docs/tutorial.md](docs/tutorial.md) | The in-game tutorial (`atut`) as a page: setup, hunting, the Mnemosyne, duels, group fights, tools |
| [docs/legend-deck.md](docs/legend-deck.md) | Legend Deck card effects and PVE guide |
