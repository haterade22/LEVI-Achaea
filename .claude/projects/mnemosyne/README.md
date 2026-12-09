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

## The boon advisor's kind bands (v4.7.644)

`014_Boon_Advisor.lua` ranks an offer screen in one of two orders. **Today's sort**: the score of `M.scoreBoon`, highest
first, ties by name. **Kind bands** (decided by the boon debate and approved by the maintainer, 2026-12-08; the plan,
its replay and what was built: [docs/plans/boon-bands.md](../../../docs/plans/boon-bands.md)): the KIND of a boon sets its
band, and the score orders the boons inside one band.

| band | kind | who |
|---|---|---|
| 0 | Dead | conflicts with a held boon, inert, Death's Demise / Gravedigger beside the other, an immunity we already have with no other parsed benefit. Sets `r.blocked`, so it never takes the RECOMMEND |
| 5 | Health | Death's Demise, Gravedigger, their echoes |
| 4.5 | Restoration, hurt | under `restorationLowAt` (50%) health |
| 0.75 | Restoration | not hurt: it restores once |
| 0.5 | Costly | a permanent affliction we are not immune to, no moss/potash healing, lost shields, a bad class fit |
| 4 | Legendary | rarity legendary |
| 3 | Defence | category Defence; Maklak's Promise with its escape-wall part |
| 2 | Immunity | an immunity that we do not have (or one that ends a permanent affliction of this run) |
| 1 | Other | the rest |

The tests run in this order (first match). **Inner** = the score less the category part and the Death's Demise /
Gravedigger top tier; in band 4 also less a legendary/mythical rarity and its cancel. **Moves** (clipped -1..+1, any -1
wins; 0, 0.5, 0.75, 4.5 and 5 never move): our wades' verdict (wade_stats, sure >= 0.90, held in >= 10 wades) good +1,
bad -1 (on band 1, which has no band below: -30 inner and no move, and its -1 still blocks every +1; not when the boon
ends a permanent affliction); Obligate Carnivore not held +1; an
immunity that ends a permanent affliction we carry +1; band 4 never enters band 5 (+30 inner instead). No stat band (the
maintainer, 2026-12-09: a stat boon moves up only through a good verdict).

**How the band is read.** From the `why` texts of the score's parts (`bandTag` in 014): the same texts that the debate's
replay classified. The category part is any of Defence, Offence, Utility, AOE, the empty category `""`, "category
unknown", or the text of the boon's own record category. Only a GAIN (`+N% ...`) is an other benefit; a weakness
(`-N% X weakness`) is not. The Lua and the Python reference agree on 5,426 of 5,442 replayed screens; the 16 others are
the category fix of the review of v4.7.644 (the reference keeps the 10 points of an empty or AOE category inside the band):
`docs/plans/boon-bands.md`, "Parity". A new score part whose text a band depends on needs a row in `bandTag` and a test
in `src_new/tests/test_boon_bands.lua`; the tests there also run the real scorer on real boon texts, one per band.

**The verdicts and pick counts** come from the analysis: `tools/wade_report.py` writes `bstat` into
`<profile>/wades/insights.json`, `020 R.boonStat` reads it. No analysis file: no moves, and no `taken N of M` on the rows.

**The setting.** `ataxia.settings.mnemBandRank`: `true` = bands, `false` = today's sort, unset = **the live trial**,
but only where the wade analysis runs: `M.bandRankOn` returns `false, "default"` (today's sort; no draw, no counter, no
`band` row, no "Boon bands trial" line) unless `insights.json` holds `bstat`; that test decides only a NEW draw, a wade's stored arm is read first; a wade whose first screen was "default" stays default (`history.bandNoTrial`, one decision a wade) (the maintainer's decision, 2026-12-08; only
his machine writes it, and another player who installs the package from GitHub has none). `mnem bands on|off|trial`;
`mnem bands` says which. Unset is the shipped state, so existing saves join the trial with no migration. In the
trial each wade draws its arm at its first offer screen, in pairs inside (class, season): on, off; then off, on (draws
0, 3, 4, 7, ... are on). ONE WADE, ONE ARM: the counters (`history.bandTrial`) and the wade's arm (`history.bandArm =
{ run, arm, rippled }`) are in the run history, and a draw writes the history file at once, so a crash or a reimport at
the first screen finds the same arm and counter. The arm belongs to the local run number. When that number changes with
no start line (004 `onRipple`: a resume whose pause ran out, a missed start line), 007 `_historyNewRun` asks
`M.bandArmCarry`, which moves the arm to the new number if this session's screen used it or if no ripple was seen under
the old number (`rippled`, set by `_climbMark`); a start line (002 `_startLocal`) never carries it. A resume (004
`onRunStart`) clears `M.run.bandRankRun`, so a screen of the paused climb does not count as `used`. `M.run.bandRank` is
the screen's copy (`_resetRun` clears it). The trial never writes the setting. The screen says the arm once a wade, and again after a reload
(`Boon bands trial: ...`). A cape claim (021) that runs before the summary draws the arm itself. A screen inside the tower with `run.active` still false (after a reload) is a wade too, and writes its row. `mnem advise` draws no arm, writes no band row and does not replace `M._lastAdvice` (the cape's path 1 reads it), and the wade database keeps a screen's first row and none after its claim. A summary writes its row only when its list is the open screen (`run.lastOffered`), so a summary that a BOON REROLL outlived writes none. The CONFIRMED end line (004 `onRunEnd` calls 014 `M.bandArmEnd`; `mnem end` / `_endLocal` and a WADE STILL are no end; `_endLocal` keeps `bandRankRun` through its reset, so the next ripple carries the arm) marks its arm `ended`: it is then absent, and the next screen with the same number (a start line missed) draws a new one. KNOWN, NOT FIXED (older than v4.7.644, open): with reporting off, a WADE STILL before the first GO!, then a restart, gives the same climb a second arm. The other way round, a pause at ripple 0 (before the first GO!) followed by a WADE after the pause ran out, or after a missed start line, can file the new climb under the old run number, with reporting ON as well as OFF, and in the same session (`M.run.paused`), not only after a restart. A climb mark at ripple 0 would fix the first case but breaks the resume: `mnemResumedAt = 0` and `deep < 0` is never true, so a new climb is filed under the old (even an ended) run number and inherits its held boons (tried in e183acac, reverted) A resume whose pause ran out, with a screen before the shallower ripple, keeps the old climb's
arm for the new wade and draws nothing (no counter moves): one arm still, one pair slightly uneven. This holds with reporting OFF, where the screen comes before the ripple line and sets `bandRankRun` again; with reporting on the clear at the resume (above) draws a new arm.

**The record.** Each judged screen in a wade writes a `band` row to the wade log (arm, the band RECOMMEND, today's
RECOMMEND, trial or setting); `tools/wade_db.py` keeps the wade's arm (`wades.band_arm`) and `band_screens`, and
`tools/wade_stats.py band_trial` with the report's "Boon bands trial" section compare the arms: wade ends per 100
ripples (a death, or a WADE LEAVE end, whose ripple counts as faced), quits, override rates on trial screens where the
two RECOMMENDs differ (followed when ANY pick of the screen is the arm's RECOMMEND; an all-dead side is skipped), a bootstrap over wades,
and the looks at 40 and 80 wades. A look is the FIRST 40 (or 80) trial wades by their start, a fixed sample with its own
intervals; EVERY look that the count has reached is evaluated (`looks`, each with `per100_ci`, `override_ci`, `stop`), `stop` is
true if any of them stops and `stop_look` says which, so a stop at 40 does not vanish at 80. The table's other intervals are
the running numbers of all wades (shown, they decide nothing). The maintainer decides from that page; the client changes nothing by itself.

**The cape pick** (021) calls `M.rankOffer` with no order: it follows the arm that the screen drew. With bands on and every option band 0 there is
no RECOMMEND, but the cape does not give up its stack. THE CLAIM'S RULES (the release session, 2026-12-09; they are for the cape's
automatic claim only, the RECOMMEND on the screen stays as the advisor ranks it): an automatic claim never takes a permanent harm
or ends the cape's life-steal when a harmless option is on the screen. (1) With no clean RECOMMEND it claims the first option in
band order whose block is a band block only (`r.bandBlocked`; 021 `bandZeroPick`), never one that `scoreBoon` blocked (a conflict
with a boon we hold), and says "every option is band 0; <name> keeps the cape stack". (2) `bandZeroPick` skips a harmful option:
a band-0 reason "pointless beside ..." (Death's Demise beside Gravedigger or the reverse: Death's Demise ends the cape's
life-steal) or a cost that we are not immune to (a part "costs ... and you are not immune", or the Costly tag: Inflammable with
burning immunity held is band 0 by "nothing new" and still gives permanent shivering). (3) When the chosen name is band 0.5
(Costly) and a harmless band-0 option exists, the cape claims that option, with the reason. With only conflicts or harmful
options it claims nothing, as before. (4) The armed notice ("claims ... in N s") shows that pick and reason before the claim, or "no claim -- <reason>" with the time
left. The rules read what `scoreBoon` writes (a flag "pointless beside", a part "costs ... and you are not immune"), so they hold
with the band ranking OFF too (the cape claimed Death's Demise beside Gravedigger in that order, also before v4.7.644). The pick is
the RECOMMEND if it is neither blocked nor harmful, else the first row that is neither, else (bands on) a harmless band-0 option,
else no claim. The summary's advice (`_lastAdvice`, stamped with `getEpoch`) is used only when it is not older than the open
screen (it is saved with `ataxia` and comes back at load), and only when it was made in the order that is on now, by the same source (`_lastAdvice.bands` and `.how`; `mnem bands on` after the summary, or `off` then `trial` before a draw). A cost cures (`r.costCurable`) only on a positive sign, "muddled further" (Tainted Grail, Sohtanate's Suffering), with none of "permanent", "perpetual", "incurable", "uncurable": every other wording is harm (Creville's Legacy, Matter Over Mind, and any new Season 3 text). The held boons (004 `_heldBoons`, test `M._heldRunOn`, also read by 015) count also in the reload gap (inside the tower, `run.active` false, the climb open and not paused), so Death's Demise keeps its "pointless beside Gravedigger" flag after a reload. The harm test is ONE function, 014 `M.harmOf` (part texts as `bandTag` reads them; a bad class fit and a cost that still cures, `r.costCurable`, are no harm); `bandNoTrial` is `{ run, ended, rippled }` and follows the arm's rules; `_endLocal` keeps the arm only inside the tower.

**Known rare cases of the trial arm (not coded; each needs two or more rare events; reviews of 38886b46).** (1) `mnem end` OUTSIDE the
tower does not end the history's arm or `bandNoTrial` (only the confirmed end line does): if the next wade's start line is also missed,
its number is the same, and the ended wade's arm carries into it. (2) A "default" wade (no analysis at its first screen) that has
ripples, then `mnem end` inside the tower or a pause that runs out, then a new number: `bandNoTrial` has no "used" flag, so it stays
behind, and if the analysis file appears in that wade the next screen draws a trial arm mid-wade. (3) A pause at ripple 0 also with
reporting on, in the same session (the trial paragraph above). (4) The held boons in the reload gap (`M._heldRunOn`): a climb whose
end line was missed (a disconnect at the final death) stays open, so a new wade whose start line is ALSO missed sees the old boons
until its first ripple; and a reload outside the tower with the saved `inMnemosyne` lists the climb's boons until SURVEY answers
(no boon screen is open then, so only `mnem combos`/`mnem goals` show it). Older gaps of the run state (write paths that read `run.active`,
`climb.paused` after a resume and a reload, a ripple-0 claim with no climb record, `run.active` true outside while paused with
reporting on) are issue #180, not yet verified. The cost of each: one wade with the other arm's order, or one wade
counted in the wrong arm; the trial's verdict uses 40 or more wades a side.
The Restoration band reads `ataxiaBasher_safeHpp()` (the health the safeties read, without recklessness and the numbness debt)
and the raw GMCP health only when that gives no number (0 is "unknown" there too).
