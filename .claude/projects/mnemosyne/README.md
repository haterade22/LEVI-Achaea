# Mnemosyne Mod System

## Overview

Mnemosyne (the "tides of memory") is an endless tower-climb PvE mod in Achaea: each *ripple* is a fresh 4×4 room layout you fight through, choosing *boons* between waves, until you die or `WADE LEAVE` (there is no victory). This subsystem does four things as you play: (1) **reports run telemetry** — ripple depth, monsters, boss, ongoing effects, boons offered/selected, deaths — to an external community run tracker via HTTP POST; (2) draws a **per-ripple mini-map** built from the room exit graph, with click-to-walk; (3) keeps a **local run history** you can review in-client, plus an all-time affix library; and (4) can **auto-sweep the 4×4** — clearing each room and *pausing* (not stopping) at the boon screen with the basher left on, then **auto-resuming on `GO!`** once you pick a boon and wade, so a full climb runs hands-free. Everything lives under the `ataxia.mnemosyne` namespace and is driven by triggers on the game's Mnemosyne text.

This is distinct from the basher's Mnemosyne handling: the basher treats Mnemosyne as a **no-flee bashing area** (`ataxiaBasher.inMnemosyne`, trigger `351_Mnemosyne_Survey`), covered in the [basher safety-systems doc](../basher/05-safety-systems.md#no-flee-areas). This subsystem is the telemetry + mapping + history + auto-explore layer; the auto-explorer *drives* the basher (in manual mode) rather than replacing it.

## Key Files

| File | Purpose |
|------|---------|
| `mnemosyne/001_HTTP_Client.lua` | Serial POST queue, config helpers, gating (`_auto`/`_inRun`), health check |
| `mnemosyne/002_Reporter_API.lua` | One function per endpoint + in-memory run state (buffers, ripple, offered boons) |
| `mnemosyne/003_Commands.lua` | `mnem` command dispatch (config + manual endpoint overrides) |
| `mnemosyne/004_Parsers.lua` | Game-text parsers: block capture (force-finishes a wedged prior capture instead of dropping the new one), run pause/resume, `_extractMob`, monster capture, immediate boon-offer posting + enrichment |
| `mnemosyne/005_Ripple_Map.lua` | Per-ripple room graph (data model + movement/room hooks) |
| `mnemosyne/006_Ripple_Map_Window.lua` | Draggable grid widget, render, click-to-walk |
| `mnemosyne/007_History.lua` | Local per-run history + reports (boons/affixes/library) |
| `mnemosyne/017_Affix_Registry.lua` | `M.AFFIX_REGISTRY` (what our code does about each affix), the ripple's affixes with telemetry off, the spawn-on-kill hold, affix permanent afflictions (v4.7.511) |
| `mnemosyne/018_Magi_Kite.lua` | The Magi kite (v4.7.530): cast, step out (outdoors: fly, v4.7.531), come back below the escape line ([08-magi-kite.md](08-magi-kite.md)) |
| `mnemosyne/019_Go_Wade.lua` | `gowade` (v4.7.556): buffs from two other classes, the faceless coin, the portal and the wade, in one command ([09-go-wade.md](09-go-wade.md)) |
| `mnemosyne/020_Wade_Log.lua` | `wadelog` (v4.7.566): records each wade (class, stats, boons, ripples, limbs, what hit and killed us, the window's text of each death) for the analysis in `tools/wade_report.py` and `tools/wade_death.py` ([10-wade-log.md](10-wade-log.md)) |
| `mnemosyne/021_Death_Cape.lua` | `ataxiaCape` (2026-12-04): the death cape's last kill, count, stack (from GMCP `maxhp`) and reset time (180 s told, or measured); the `cape:` line on the boon screen; the pick that claims the RECOMMEND 60 s before the reset (`mnem capepick`). Rules and evidence: [kb/items/talisman-deathcape.md](../../../kb/items/talisman-deathcape.md) |
| `mnemosyne/008_Explorer.lua` | Auto-sweep the 4×4 (drives the basher in manual mode); pauses at the boon screen with the basher left on, auto-resumes on `GO!` |

Script paths relative to `src_new/scripts/levi_ataxia/levi/ataxia/`. Triggers live in `src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/` (`001`–`016`, incl. `011_Ice_Slip` and `016_Run_Pause`); aliases in `src_new/aliases/levi_ataxia/for_levi/levi_062424/mnemosyne/` (`001`–`002`).

## Documentation

| Doc | Contents |
|-----|----------|
| [01-architecture.md](01-architecture.md) | Run lifecycle, event flow, run-state model, gating (`_auto`/`_inRun`) |
| [02-reporting.md](02-reporting.md) | HTTP client (serial queue, watchdog, error recovery) + Reporter API endpoints and payloads |
| [03-parsing-triggers.md](03-parsing-triggers.md) | Trigger→handler table, block capture, deterministic monster capture, `_extractMob`, boon claim/contemplate |
| [04-ripple-map.md](04-ripple-map.md) | Room graph build, grid placement, BFS pathfinding, the widget + click-to-walk |
| [05-commands.md](05-commands.md) | `mnem` subcommands and the `BOON CLAIM` intercept |
| [06-history.md](06-history.md) | Local run history, the affix library, and the `mnem boons/affixes/library/quiet` reports |
| [07-explorer.md](07-explorer.md) | The `mnem explore` auto-sweep: state machine, navigation, basher integration |
| [08-magi-kite.md](08-magi-kite.md) | The Magi kite (v4.7.530): below the escape line a Magi casts (stormhammer at 3+, staffcast at 1-2), steps out on the cast line (outdoors flies, sips, eats and lands, v4.7.531) and comes back; how it replaces the one-retreat rule and what it still obeys |
| [09-go-wade.md](09-go-wade.md) | `gowade`: the steps, the quiet wait before the 5 s wade, how curing comes back, the coin |
| [10-wade-log.md](10-wade-log.md) | The wade log, the local wade database, the report, the scheduled task, the review, and the way from a death to a tested fix (with "Release a fix"): what each row means, how pieces become one wade, what the numbers do not say |
| [11-class-synergy.md](11-class-synergy.md) | Boons that fit a class (GENERATED by `tools/boon_synergy.py` from `class-synergy.json`): the score part `fits <class>` of the boon screen, every row with its evidence, Forgeweaver by armour |
| [00-reference-from-claude-md.md](00-reference-from-claude-md.md) | The 180 KB reference that was the Mnemosyne section of `CLAUDE.md` until 2026-11-13, moved verbatim. Not yet reconciled with the files above: where they disagree, check the code |

## Persistence

Config lives in `ataxia.settings.reporting` (`enabled`, `contemplate`, `token`, `url`, `debug`, `mapEnabled`, `quiet`) — saved inside the main `ataxia` settings file via `ataxia_saveSettings()`, no new disk file. **Run state is in-memory only** (`ataxia.mnemosyne.run`); on load it re-syncs via `/run_exists` (the server is the source of truth). That was aspirational until v4.7.299 — the table sits under `ataxia`, which is saved wholesale, so it really did come back from disk; `M._clearStaleRun()` (called from `ataxia_loadSettings`) is what makes the sentence true. The **local history** (`ataxia.mnemosyne.history`) is persisted to its own file, `<profile>/mnemosyne_history.lua`, which since v4.7.599 holds only the open climb: the closed climbs go to `<profile>/mnemosyne_archive_s<season>.jsonl`, one file for each season (see [06-history.md](06-history.md), "The archive"). The boon catalogue has its own file too, `mnemosyne_boons.lua`.
