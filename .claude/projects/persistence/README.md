# Data persistence and the profile backup: the reference that was in CLAUDE.md

> Moved verbatim from `CLAUDE.md` on 2026-11-13 (`docs/adrs/002-knowledge-delivery-tiers.md`). Until then every session loaded this text. It is not yet reconciled with the other documents of this subject: where they disagree, check the code or the game source, then correct the wrong one.

### Data Persistence & Profile Backup

All system state is saved to disk files in `getMudletHomeDir()` via `table.save()`/`table.load()`. A profile backup system provides redundancy by also storing data in the `_ataxia_backup` global (Mudlet saved variable).

**Save flow**: Every save rotates a `.bak` (only from a file that loads: see "A FILE THAT EXISTS BUT DOES NOT LOAD"
below), writes to disk, AND copies into `_ataxia_backup` (a file that does not load back leaves its key as it was). `ataxia` is
passed through `sanitizeForSave()` first — it strips **live GUI/runtime objects** (Geyser windows, Mudlet
`db` proxies) so they never hit disk. Detection is `getmetatable`/`rawget` only — **never index
`.hide`/`.show`** (a `db` proxy's `__index` errors "access sheet 'hide'"). This matters because GUI objects
are — as a known TODO — stored under the saved `ataxia` namespace (`ataxia.mnemosyne.map.window`,
`ataxia.data.hunter.window`, vital bars, chat).

**Transient state must NOT ride the saved namespace (v4.7.192/193/194).** Because the save is
wholesale and `deepMerge` ends in an unconditional `dst[k] = v`, any flag that is *set true on
use and cleared only by a `tempTimer`* comes back from disk stuck ON -- the timer that would
clear it does not survive a relog or SYSUPDATE. The feature is then permanently disabled,
silently. Four were built this way and are now reload-safe TIMESTAMPS on `ataxiaTemp`: the
emergency wand of reflection (`wandReflectAt`, **1 hour** -- at that length an interrupted
cooldown is the normal case), the Maran barrier (`maranAt`, 65s; since 2026-12-07 also stamped by every
confirmed Maran draw, `basher/010` Confirm), the vulture talon
(`vultureTalonAt`, 300s since 2026-12-07: HELP 19.24.2 says 5 minutes; it was a guess of 180s; the saved
180 moves to 300 at the first read, `ataxia_vultureTalonReady`, because a script's load runs before the
save is merged) and the darkshade auto-prioritise (`darkshadeTimer` /
`darkshadePrioritized`). A missing stamp reads READY, so the failure direction is one early
re-use rather than a lockout. Never serialize a `tempTimer` **id** either -- after a reload it
names whatever timer inherited that integer, and `killTimer` cancels a stranger's. CONFIG
(thresholds, durations, ids) does belong on `ataxia`; only the transient half moves.

**A NAMESPACE UNDER `ataxia` IS PERSISTED WHETHER OR NOT YOU MEANT IT (v4.7.299).**
`ataxia_saveSettings` does `table.save(file, sanitizeForSave(ataxia))` -- WHOLESALE -- and
`sanitizeForSave` strips only FUNCTIONS, METATABLED objects and GUI snapshots. A table of ordinary
scalars goes straight to disk, and `deepMerge` ends in an unconditional `dst[k] = v` for non-tables,
so **the stored value WINS on load**. `ataxia.mnemosyne.run` was built on the belief that it was
"in-memory only" -- its header said so -- and `active`, `ripple`, `publicId`, `lastOffered`, `lives`
and `waveProgress` all came back from the previous session. **The telemetry was the least of it:**
the only thing that clears run state is `_resetRun`, reached through `startRun`/`endRun`, both
BELOW the `_auto()` gate -- so with reporting off (the shipped default) nothing ever cleared it,
while consumers that are NOT gated on reporting read it: `run.boss` makes the Bard pick WAVEDANCE
on an ordinary ripple and the legend deck WITHHOLD Xylthus (a card cannot bind a boss) and the
explorer patrol for a boss that is not there, and `run.ripple` drives the Bard's hawkstep gate and
the swarm's depth-scaled thresholds. `M._clearStaleRun()` fixes it, called from
`ataxia_loadSettings` -- **not** from a second `sysLoadEvent` handler, because ORDERING is the
subtle half: a separate handler's order relative to the loader is undefined, so it could run BEFORE
the merge and be undone by it, whereas inside the loader it is ordered by construction. `active`
and `boss` are cleared there but deliberately NOT folded into `_resetRun` (`startRun` sets `active`
true and then calls `_resetRun`; `boss` is re-learned from each ripple's Objective line), and a
test pins that so a future tidy-up cannot merge them. **Before parking any transient flag under
`ataxia`, decide whether it should be on `ataxiaTemp` instead** -- that is the same v4.7.192-194
rule, and this is the third system caught by it.

**A BIG TABLE UNDER `ataxia` MAKES EVERY SAVE LONG (v4.7.596).** The same wholesale save took `ataxia.mnemosyne.history`,
which has its own file: 6.5 of the 7.4 MB of `ataxia`. One `ataxia_saveSettings` took 1.04 s on the maintainer's data
(outside the game, with Mudlet's own `table.save`), and 0.18 s without that copy. It blocks the client, and it runs with each
settings command, each end of a hunt and each logout. `sanitizeForSave` now leaves the history out (`ownFile`), and
`mergeLoad` drops the copy of an older file. **A store that grows gets its own file, its own `.bak`, and a line beside `ownFile`.**
**And a list that the game prints is ONE save:** each row moves a timer, and the timer saves (`misc_scripts/033`, `031`;
`_historySaveSoon` in mnemosyne/007). One save for each of 75 artefact rows froze Mudlet for minutes.
**And a store that grows WITHOUT END keeps only its open part in the file that is rewritten (v4.7.599).** Its own file was
still the whole history: 7.1 MB, 0.42 s at each boon screen, claim and affix block. The closed climbs now go to
`mnemosyne_archive_s<N>.jsonl`, appended once and never rewritten, and the live file is 186 KB (0.010 s a save). The rows
leave the live file only after the append went through. A backup guard by size then becomes wrong, because the file
shrinks: the guard is now the run number and a count of saves (a lower run, or the same run with fewer saves, is older;
a file from before the count compares the offers of its open climb). The load reads both from the `.bak`, and a file older than its `.bak` (a sync put an older file
back) gives way to the `.bak`, BEFORE anything else moves the run; the file is then written at once, and a closed climb
of the older file that the archive lacks is carried to the archive. And a history that is not
above the archive's highest run goes on above it, so that no run number is used twice
(`.claude/projects/mnemosyne/06-history.md`, "The archive").

**THE FOURTH: THE TRACKER'S OWN HTTP QUEUE (v4.7.336).** `ataxia.mnemosyne._busy` and `_queue` sat
on the same saved namespace, beside the run state v4.7.299 fixed, and nobody looked. One save caught
a POST in flight; the next start restored `_busy = true` with no request on the wire and no watchdog
to clear it, so `_pump` returned early FOREVER and every report after it queued without a sound --
**711 requests, about nine runs**, in the live save, nothing sent, nothing failed, nothing echoed.
Each save wrote the wedge out again, so it survived every restart (and every XML reimport, which
reaches the same loader). Two general rules come out of it: **a busy flag restored without the timer
that clears it is a permanent livelock** -- a flag only a live timer can clear must never be
trusted after a reload -- and **never serialize a timer or event-handler id** (the v4.7.192 rule
again: `_watchdog` came back naming a stranger's timer, and the restored handler ids made the next
reinstall kill the wrong handlers and leave ours registered twice; the same holds for any saved id:
`deepMerge` writes the saved id over the live one, so after the first start the field names an id of an
EARLIER session). v4.7.598 moved `ataxia.bals.handler` and `ataxiaBasher.swarmDevourTimerId` to `ataxiaTemp`;
an old save still holds them, so the load (after the merge) and the scripts' own load CLEAR them and never
kill them. `M._resumeQueue` (end of 001 AND
`ataxia_loadSettings` after the merge) clears the flag and REPLAYS the queue in order --
at-least-once, the user's choice over dropping it; the ids moved to `ataxiaTemp.mnemHttp`; `_pump`
refuses a busy flag with no send stamp from this session; and `mnem status` shows the queue, because
the only tell for nine runs was `ripple 0` on an active run.

**KNOWN DEFECT, UNFIXED: THE PROFILE-BACKUP RESTORE DESTROYS LIVE NAMESPACES (found 2026-09-09).**
`ataxia_loadSettings`'s backup branch is `for k, v in pairs(_ataxia_backup.ataxia) do ataxia[k] = v
end` -- a RAW WHOLESALE REPLACE that bypasses every protection `mergeLoad` has (the cycle-safe
`deepMerge`, `stripGui`, and the live-runtime-object guard whose ten-line comment sits directly
above it). Since `sanitizeForSave` strips FUNCTIONS, the backup's copy of a namespace is DATA ONLY
-- so assigning it over the live one **deletes that namespace's functions**: `ataxia.mnemosyne`
(the whole run tracker, map, explorer and swarm API), `ataxia.armour`, `ataxia.updater`,
`ataxia.bars`, `ataxia.defense`. It also re-introduces exactly the live-GUI-object corruption that
comment exists to prevent. Found because a test asserting the v4.7.299 reset runs on the backup
path FAILED -- the reset was unreachable, because the function it calls no longer existed by then.
The fix is to give that branch the file branch's merge semantics (hoist `deepMerge`/`stripGui` out
of `mergeLoad`); it changes disaster recovery for EVERY namespace under `ataxia`, so it wants its
own change and its own testing. **Until then a profile-backup restore needs a reload**, and the
`KNOWN DEFECT` comment at the site says so; since 2026-12-03 its echo tells the player to reload.

**Load flow** (`ataxia_loadSettings`, on `sysLoadEvent` **and** `sysInstallPackage`): fault-isolated — the
main-settings load and each sub-load (basher/paths/extraction/NDB/SLC/itemCatalog/ldm) are `pcall`-wrapped
so one corrupt file can't strand the rest; `ataxia.loaded` is set only at the end (an interrupted load
retries); and `deepMerge` is **cycle-safe** (`seen` set) and **GUI-safe** (`stripGui(loaded)` recursively
drops serialized GUI snapshots before merge, and it never merges into a live runtime object). Each file
of `001_Save_Load_Settings.lua` (`ataxia`, `basher`, `basherpaths`, `andb`, `extractLocations`, `slcconfig`)
falls back primary → `.bak` → `_ataxia_backup` when the primary is missing OR does not load.

**A FILE THAT EXISTS BUT DOES NOT LOAD (2026-12-03).** Mudlet's `table.load` (mudlet-lua `Other.lua`) is
`local tables = dofile(sfile); if tables then table.unpickle(tables[1], ...) end`: a cut or garbled file
RAISES, and an empty file loads NOTHING without an error. A client stopped during a save leaves a cut file
(`.claude/AGENTS.md`, "A save in a row trigger"). Until then `findFile` took the primary because it existed,
the session ran on defaults, and the next save copied the bad file over the good `.bak` (and, for an empty
file, the save after that copied the defaults over it): one bad file cost both copies. Now `checkSaveFile`
(top of `001_Save_Load_Settings.lua`) compiles the file with `loadfile`, runs it with no globals, and
wants a table back, and (third pass) that `table.load` would take it: `t[1]` is a table and `table.unpickle(t[1], t, {})` does not raise (an outer `[1]` that is no table, a `{N}` reference to nothing). `loadfile` is the reader of `dofile`, so the check reads as `table.load` does: Lua 5.1
opens the file in TEXT mode, and on Windows a 0x1A byte ends a text-mode read there, while `table.save`'s
`%q` leaves a raw 0x1A in a string. The first version compiled the bytes read `"rb"`, so such a file
passed the check, failed the load, and was again copied over the `.bak` (review of 2026-12-03, second
pass). The save no longer writes such a file (2026-12-04): `saveTable` runs `table.save` and then rewrites
each raw 0x1A as `\026`. `table.save` writes every string with `%q` and every other token in ASCII, so the
byte can only stand inside a string literal, where `\026` is the same byte. Before, a saved 0x1A made the
file "damaged" at every save, so the `.bak` was never brought up to date. Only the six files of
`ataxia_saveSettings` go through it; `ldm.save` and `itemCatalog.save` do not. A file with a long bracket
(`[[` or `[=`) anywhere is not rewritten: an older Mudlet's `table.save` may write strings in long brackets,
where `\026` is four characters. Mudlet 5.1.1 (`mudlet-lua/lua/Other.lua`) writes `%q`. The `"rb"` bytes are kept only for the copies (`.bak`, `.damaged`). The profile backup asks the same
check after each save (`readBack`): an EMPTY file loads with no error and set its key to `{}` before. The loader (`findFile`) takes the `.bak` when the primary fails that check and echoes
the file and the reason; the save (`rotateBackup`) copies a file to `.bak` only when it passes, and keeps a
file that fails as `<name>.damaged` (one copy, overwritten by the next one). `slcconfig` has a `.bak` since
then. Not covered: a load that raises in our own merge code (it still gives defaults).
The check costs one parse of each file per save (about 50 ms for 2.3 MB under Lua 5.1, measured outside
Mudlet). Test: `src_new/tests/test_settings_damaged_file.lua`. The OneDrive conflict copies are a different
case: there the file is MISSING (renamed), and the old fallback already applied. When neither the file nor
its `.bak` gives the main settings, the profile-backup restore (issue #177, below) says which it was:
"Disk save found, but neither it nor its .bak loads" or "Disk save not found", each with "Reload Mudlet
after this restore".

**Disk Files** (all relative to `getMudletHomeDir()`):

| File | Variable | Data | Save Source |
|------|----------|------|-------------|
| `ataxia` | `ataxia` | Main settings, vitals, curing priorities (not the run history) | `001_Save_Load_Settings.lua` |
| `mnemosyne_history.lua` + `.bak` | `ataxia.mnemosyne.history` | Tower runs: offers, claims, affixes of the open climb (no profile backup) | `mnemosyne/007_History.lua` |
| `mnemosyne_archive_s<N>.jsonl` | none (written, never read by the client) | The closed climbs of season N, appended once each (v4.7.599); read by `tools/wade_db.py` | `mnemosyne/007_History.lua` (`_historyArchive`) |
| `basher` | `ataxiaBasher` | Basher state, targets, shield timers | `001_Save_Load_Settings.lua` |
| `basherpaths` | `ataxiaBasherPaths` | Hunting route paths | `001_Save_Load_Settings.lua` |
| `andb` | `ataxiaNDB` | Player database | `001_Save_Load_Settings.lua` |
| `extractLocations` | `ataxiaExtraction` | Extraction zones | `001_Save_Load_Settings.lua` |
| `slcconfig` | `selfLimbDamage.config` | Self-Limb Tracking config | `001_Save_Load_Settings.lua` |
| `shaman_profile.lua` | `shaman` | Shaman offense config | `shaman_system/002_Save_Load_functions.lua` |
| `legenddeck` | `ldm.deck` | Card charges/timers | `legend_deck/004_Legend_Deck_Save_Load.lua` |
| `legenddeck_config` | `ldm.config/favorites/enabled` | Card config | `legend_deck/004_Legend_Deck_Save_Load.lua` |
| `classDetect_config.lua` | `classDetect.config/curingsetMap` | Class detection settings | `class_detect/001_Class_Detect_Engine.lua` |
| `gearaudit` | `gearAudit.data` | Gear inventory | `gear_system/001_Gear_Audit.lua` |
| `armourconfig` | `ataxia.armour.config` | Armour profiles, paragons, morph state | `gear_system/002_Armour_Paragons.lua` |
| `itemcatalog` | `itemCatalog.items/config` | Cataloged items, user notes, config | `item_catalog/004_Item_Catalog_Save_Load.lua` |
| `ataxia_bars_config.lua` | `ataxia.bars.config` | Vital bar toggles | `build_windows/016_buildVitalBars.lua` |
| `mapper.options.lua` | `mmp.locked/settings` | Mapper options | `mudlet-mapper` (no profile backup) |

**Profile Backup Keys** (in `_ataxia_backup`):
`ataxia`, `basher`, `basherpaths`, `ndb`, `extraction`, `slcconfig`, `shaman`, `legenddeck`, `legenddeck_config`, `classDetect`, `gearaudit`, `armourconfig`, `itemcatalog`, `bars_config`

**Other Storage**: SQLite `exp_db` (hunting stats via Mudlet `db` API), SQLite `mob_damage_db` (per-mob non-crit damage tracking via `db` API), `ataxiaNDB/*.json` (temp API downloads).

**Event Hooks**: `sysDisconnectionEvent` → `ataxia_saveSettings()`, `sysLoadEvent` → `ataxia_loadSettings()`, and `sysInstallPackage` → `ataxia_updateApplied()` which calls `ataxia_loadSettings()` when not already loaded (so install/self-update loads settings without needing a reconnect). `ataxia_loadSettings()` is fault-isolated: the main-settings load and each sub-load (basher/paths/extraction/NDB/SLC/itemCatalog/ldm) are `pcall`-wrapped, its `deepMerge` is cycle-safe, and `ataxia.loaded` is set only at the very end.

**Setup**: User must add `_ataxia_backup` as a saved variable in Mudlet's Variables panel (one-time, type: table).

---
