# Local History & Reports

A local, persisted mirror of what each run parses — boons offered, boons claimed, and ongoing-effect "affixes" — so runs can be reviewed in-client and an all-time affix catalogue is kept. It is entirely separate from the remote run tracker ([02-reporting.md](02-reporting.md)): the same parser points that POST to the server also feed this store, but the history functions never talk to the network and never gate on a token themselves. All of it lives in `007_History.lua` under `ataxia.mnemosyne` (aliased `local M`).

## Data model

Everything hangs off a single table, `M.history`, seeded on load:

```lua
M.history = { run = 0, claims = {}, offers = {}, affixes = {}, library = {}, boonLibrary = {}, runSeasons = {} }
```

| Key | Type | Meaning |
|-----|------|---------|
| `run` | number | Local run counter; bumped once per run (see below). Tags every record so reports can filter to "this run" |
| `offers` | array | Every boon seen offered, one record per boon per offer. **Only the open climb since v4.7.599**: the closed ones are in the archive (see "Persistence") |
| `claims` | array | Every boon the player claimed, one record per claim (the open climb only) |
| `affixes` | array | Ongoing effects seen active, de-duped per run (the open climb only) |
| `library` | map | All-time affix catalogue: `[affixName] = description` |
| `boonLibrary` | map | The boon catalogue: `[boonName] = record` (see "The catalogue record", below). Also written to its own file |
| `runSeasons` | map | `[run] = season` for the runs still in this file (v4.7.599). A run without an entry is `M.seasonBefore()` (2) |
| `seasonSet` | number or nil | The season set by `mnem season <n>`; nil = from the date (v4.7.599) |

`claims`, `offers`, and `affixes` are **flat per-record lists** — not nested per run — so each record carries its own `run` field and reports scan-and-filter. The record shapes differ:

| Field | offer | claim | affix |
|-------|:-----:|:-----:|:-----:|
| `run` | ✓ | ✓ | ✓ |
| `ripple` | ✓ | ✓ | — |
| `name` | ✓ | ✓ | ✓ |
| `description` | ✓ | ✓ | ✓ |
| `rarity` | ✓ | ✓ | — |
| `echoes` | — | ✓ | — |

`library` is the one non-list structure: keyed by affix name, valued by the description captured the **first time that name is ever seen** (`if not library[name] then library[name] = desc or "" end` — key-presence only, so the value can be `""` and is never updated afterwards). It is **never scoped to a run** — it only grows.

## Persistence

State is written to `<profile>/mnemosyne_history.lua` via Mudlet's `table.save` / `table.load`. `histFile()` builds the path from `getMudletHomeDir()`; both load and save are guarded so the module still loads clean in a bare or test environment where those globals are absent:

```
histFile():
  if getMudletHomeDir is not a function: return nil     -- bare/test env
  return getMudletHomeDir() .. "/mnemosyne_history.lua"

_historyLoad():                                          -- runs once at module load (end of the file)
  fn = histFile(); if not fn or table.load absent: return
  pcall(table.load, fn, M.history)
  read fn .. ".bak" once; bakStamp = its stamp          -- seeds the backup guard (v4.7.602)
    (run, saves, offers of its open climb)
  if _historyEmpty(), or this file is OLDER than the .bak: -- v4.7.596; older v4.7.602
    (a lower run; or the same run with fewer saves; with no save count, fewer offers of the open climb)
    keep this file as fn .. ".older" when it has bytes, use the .bak, and say so
    carry the closed climbs of this file that the archive and the .bak lack (before the open climb's rows)
  coerce M.history.run -> number; default claims/offers/affixes/library to {}
  (end of the file) _historyTidy(swapped, true)          -- after a swap the file is written at once

_historySave():                                          -- called after every mutation
  fn = histFile(); if not fn or table.save absent: return
  history.saves = history.saves + 1                      -- which of two files is older (v4.7.602)
  pcall(table.save, fn, M.history)                       -- a failure is said (v4.7.596)
  copy the file to fn .. ".bak"                          -- after a good save, at most once in 5 minutes

_historyTidy(force, say):                                -- at load (end of the file) and in _historyNewRun
  _archiveFloor(): a history not above the archive's highest run goes on above it (said)
  _historyArchive(): rows of each run below history.run -> mnemosyne_archive_s<season>.jsonl
  a failed append is said; the rows then stay here, and the next try is at the next start of Mudlet
  save when rows moved, when the floor raised the run, or when `force`
```

**This file is the only copy (v4.7.596).** Until then `ataxia_saveSettings` wrote the whole history into the `ataxia` file too, because everything under `ataxia` is saved: 6.5 of its 7.4 MB after 266 climbs, with each settings change, and merged over this file at each start. `sanitizeForSave` (001) now leaves `M.history` out. `mergeLoad` drops the copy of an older settings file, unless this file and its backup gave nothing; then the copy is taken, written here at once and tidied (`ataxia_loadSettings`, 001). The `.bak` replaces what that copy did by accident. It is written after the good save, so a client that dies in the middle leaves one of the two whole.

**The backup guard (v4.7.599).** The file now shrinks each time climbs go to the archive, so the old guard ("a file of less than half the size does not replace the backup") would have kept a stale backup for good. Now a history with no run (`_historyEmpty`) never replaces the backup. A history OLDER than the backup does not replace it either, and that is said: a LOWER run number, or the same run with fewer saves (`history.saves`, counted up by each `_historySave`); a file from before v4.7.602 has no count, and then the same run with fewer offers of its open climb (`stamp` and `olderThan`, v4.7.602, the second review: a sync within one climb puts back the same run, and the run alone said nothing). The save count covers the offers, the claims, the affixes and the climb's pause mark. The offers of the open climb only grow: one insert (`_recordOffers`), and the archive takes only runs below the open one. The claims cannot order two files: `onOwnedRow` removes claims of the open climb when the game's list shows fewer. `bakAt` and `bakStamp` are locals, because everything on `M` is saved.

**A file older than its backup (v4.7.602).** `_historyLoad` reads the `.bak` once, at load, and seeds `bakStamp` with it. When the file is OLDER than the backup (above; first only a LOWER run) (a file sync put an older file back while Mudlet was closed), the backup is used, one line says so, and the older file is kept as `mnemosyne_history.lua.older` (a copy, never read). This must happen at load, BEFORE the tidy: the archive floor (below) raises an older file to the run after the archive's highest, which in real play is the run of the open climb, the one that only the backup still holds. The first cut of v4.7.602 read the backup's run only at the first save, after that raise, so the guard (`run < bakRun`) passed and the open climb was in no file (its review, saved-data F1; `test_history_file.lua`, "a history that a sync put back is older than its backup"). Until v4.7.602 only a backup of the same session counted.

The second review of v4.7.602 added three things to this swap:

- **Older** is the stamp, as in the guard above. A sync within one climb puts back the same run; the run alone kept that file. A third review of the release found that the offers alone missed a claim or a pause mark (MEDIUM), and the save count replaced them; the offers decide only for a file from before the count.
- **The file is written at once.** The tidy at load gets `force` after a swap (`historySwapped`, a file local). Before, the older file stayed on the disk until the next save, and a second sync or a crash could bring it back. So a file that could not be read (cut short) is now also kept as `.older` when it has bytes.
- **Closed climbs that the archive lacks are carried.** A sync can put the archive back too. A row of the older file with a run below the backup's goes with the backup when the archive does not have that run (`_archiveMaxRun` now also gives the set of runs in the archive) and the backup does not hold that run in the same list (an append that failed leaves the rows in both files). Its `runSeasons` entry comes along. The carried rows go BEFORE the rows of the open climb, because a reader takes the last text of a boon (`_histBoonInfo`); that matters only while the archive cannot take them. The tidy then archives them. A run that only the archive had before the sync is lost; nothing on the disk has it.

### The archive (v4.7.599)

Until v4.7.599 one history save was the whole file: 0.42 s for 7.1 MB after 266 climbs (outside the game, 2026-12-03), with each offer screen, claim and affix block. Every reader in the client wants only the open climb (`c.run == h.run`: `_heldBoons`, `runImmunities` and `runPermanentAffs` in 004, `_claimedBoons` in 011), so the closed climbs left the file:

- **When.** `_historyTidy` runs at load (after the catalogue merge, under `pcall`) and in `_historyNewRun`. Every run below `history.run` moves. The open climb, paused or not, is always `history.run` (`_climbOpen`).
- **Where.** `<profile>/mnemosyne_archive_s<season>.jsonl`, one file for each season (`M.runSeason(run)`). Only when `mnemosyne_history.lua` exists: a new install and the tests have nothing to move.
- **Format.** One JSON object per line, with sorted keys (`M._json`). A block is a header `{"at":..,"block":"run","rows":K,"run":N,"season":S}` and then its K rows, each with `kind` = `offer`, `claim` or `affix`. A block is appended (`"ab"`), never changed.
- **Order of the writes.** The rows leave this file only AFTER the append went through. A client that dies between the two writes appends the same block again at the next start. Of the complete blocks of one run, the reader keeps the one with the most rows, the first on a tie, and notes two complete blocks that differ (`tools/wade_db.py`, `read_archive`). Review of v4.7.599: the reader kept the last block, and a second block that comes from an older file (the backup) has fewer rows.
- **A cut last line.** A client that dies in the middle of an append leaves a last line with no line end. The next append then starts with a line end (`lead`), so its header is a line of its own and the reader sees the block (review of v4.7.599).
- **No run number twice** (`_archiveFloor`, review of v4.7.599). A history file that was lost, or that a sync or its backup put back, can be at or below a run that the archive already has. Its next climb would take that number, and a reader would keep only one of the two. So the tidy and `_historyNewRun` first ask for the highest run in the archive (`_archiveMaxRun`); when the history is not above it, the run becomes that run + 1, the paused-climb mark goes, and one line says so.
- **The highest run in the archive** is read once in a session, from every `"run":` key of every archive file in full, and kept in a local (`archiveTop`); an append raises it. The files: each `mnemosyne_archive_s<N>.jsonl` that a listing of the profile folder shows (Mudlet's `lfs.dir`), and seasons 1 to the highest known + 1, `seasonSet` and `runSeasons` (v4.7.599 took any number for `mnem season <n>`). Measured outside the game (Lua 5.1, 2026-12-04): 0.035 s for 7.56 MB. The first cut read only the last 256 KB of seasons 1 to 4, and missed a block longer than that, an old file archived a second time at the end, and a season set above 4 (its review, saved-data F2).
- **A failed append is tried once in a session** (`archiveFailed`, a local). Each try encodes every closed climb again, and a full disk fails each time. The line that says so names the next start of Mudlet as the next try.
- **Who reads it.** Nothing in the client. `tools/wade_db.py` joins the archives and this file (`combine_history`); [10-wade-log.md](10-wade-log.md).
- **Measured** on a copy of the maintainer's profile (2026-12-03, outside the game): the first start archived 245 closed climbs in 0.79 s, the file went from 7.1 MB to 186 KB, and one save then took 0.010 s. The archive and the live file gave the same 27,632 offers, 6,543 claims and 4,755 affixes as the old file, row for row, and `wade_db.build` gave the same 195 wades.

`_histBoonInfo` (the rarity and text of a claim) reads the offers of this file first and the catalogue (`boonLibrary`) after them, because the offers of an earlier climb are in the archive now.

Every recording function calls `M._historySave()` on its way out, so the on-disk file always reflects the latest parse. Both I/O calls are wrapped in `pcall`, so a save failure never bubbles up into the parser that triggered it. Unlike the remote run state (in-memory only, re-synced from the server), the history file is the source of truth for local review and survives reloads.

## The run counter

`M.history.run` is bumped by `M._historyNewRun()`, which increments it and saves. It is called from **two** places so that every genuine run gets its own bucket:

| Bump site | File | Condition |
|-----------|------|-----------|
| `M.startRun()` | `002_Reporter_API.lua` | The normal path — `startRun` bumps right after its optimistic local reset (it has already bailed if there's no token) |
| `M.onRipple(n)` bootstrap | `004_Parsers.lua` | Only when `not M.run.active` and we're in-Mnemosyne context — a run whose start line was missed still gets a fresh bucket the first time WADE STATUS reports a ripple |

```lua
-- onRipple, after the context guard:
if not M.run.active and M._historyNewRun then M._historyNewRun() end  -- bootstrapped run gets its own bucket
```

Because the counter only ever increments (and is coerced back to a number on load), run numbers are stable across reloads and monotonic across the life of the profile.

## Recording

Three functions do the recording, each called from a parser hook in `004_Parsers.lua` right beside the matching remote report:

| Function | Called from | Alongside |
|----------|-------------|-----------|
| `M._recordOffers(list, ripple)` | `M._reportBoonsOfferedEnriched` (contemplate off) and `M._contemplateNext` (contemplate on, once enrichment finishes) | `M.reportBoonsOffered` |
| `M._recordClaim(name)` | `M.onBoonClaimConfirmed`, or `M.checkClaimVerify` with no answer (the plain name of the option, v4.7.595) | `M.reportBoonsSelected` |
| `M._recordAffixes(list)` | `M.onEffectsHeader` | `M.reportEffects` |

```
onBoonsOffered (_inRun) -> _parseNamedBlock -> _reportBoonsOfferedEnriched
    contemplate off:  _recordOffers(list)                 ; reportBoonsOffered
    contemplate on :  _contemplateNext(list,1) ...
                      (at completion) _recordOffers(list) ; reportBoonsOffered   -- list now enriched with rarity

onBoonClaim -> _resolveClaim ; the game's answer -> _recordClaim(plain name) ; reportBoonsSelected

onEffectsHeader (_inRun) -> _parseNamedBlock -> _recordAffixes(list) ; reportEffects
```

Wiring the calls into `_recordOffers` at **both** contemplate paths means offer records carry rarity whenever enrichment ran, and still get recorded (name + description only) when it didn't.

### Offers

`_recordOffers(list, ripple)` appends one record per named boon. `ripple` defaults to `M.run.ripple` (then `0`) when the caller passes none, which is the usual case. Offers are the authoritative carrier of `rarity` and `description`; claims borrow from them.

### Claims — echo counting and info borrowing

`_recordClaim(name)` does two things a raw claim line can't:

- **Borrows rarity + description** via `M._histBoonInfo(name)`, which scans `M.history.offers` (the open climb) for that name and returns the latest non-empty `rarity`/`description`, and fills a field that is still empty from the catalogue, `boonLibrary[name]` (v4.7.599: the offers of earlier climbs are in the archive). A claim line itself carries neither, so without this the claim record would be bare.
- **Counts echoes within the run** — it walks existing claims, and for each one matching `run == M.history.run` and the same `name`, increments `echoes` (starting at 1). So claiming the same boon a second time this run records `echoes = 2`, and so on.

```
_recordClaim(name):
  rarity, description = _histBoonInfo(name)          -- from recorded offers
  echoes = 1
  for c in history.claims:
    if c.run == history.run and c.name == name: echoes += 1
  append { run, ripple, name, rarity, echoes, description }
  save
  if not _quiet(): echo  Claimed <name> (rarity) -- now <echoes> echo(es)
```

### Affixes — per-run de-dupe + growing library

**Telemetry only.** `M.onEffectsHeader` calls `_recordAffixes` only when `M._inRun()` is true. Since
v4.7.511 it reads the block in the tower with telemetry off as well, and passes it to the affix
registry (`017_Affix_Registry.lua`, `ataxiaTemp.mnemAffixes`); combat code reads that set, not this
history.

`_recordAffixes(list)` handles the "Ongoing effects:" block. Each named affix is recorded **at most once per run** (it scans `M.history.affixes` for a matching `run` + `name` before inserting), and independently seeds the all-time library the first time a name is ever seen:

```
_recordAffixes(list):
  run = history.run
  for a in list:
    if not already recorded this run (run + name match):
      append { run, name, description }
      if not _quiet(): echo  Affix <name>
    if not library[a.name]:                          -- all-time, never run-scoped
      library[a.name] = a.description or ""
  save
```

The per-run de-dupe keeps a re-read of the status block from spamming duplicate affix rows and echoes, while the library grows the first time each distinct affix appears — even if the same affix was already logged for a previous run.

## Reports

Three read-only `mnem` subcommands print the store. They are dispatched by `M.command` in `003_Commands.lua` and covered as commands in [05-commands.md](05-commands.md); the rendering lives in `007_History.lua`.

| Command | Function | Shows |
|---------|----------|-------|
| `mnem boons` | `M.reportBoons()` | This run's claimed boons — each with rarity, echo count (`xN`), the ripple it was claimed at, and its borrowed description |
| `mnem affixes` | `M.reportAffixRegistry()` (017) | This RIPPLE's affixes, each with what our code does. `M.reportAffixes()` (every affix that the run has seen) runs only when 017 is missing |
| `mnem library` | `M.reportLibrary()` | The all-time affix catalogue — every `library` name sorted alphabetically, with its description and a total count |

`reportBoons` and `reportAffixes` both filter the flat lists to the current `M.history.run`; `reportLibrary` ignores runs entirely and sorts `library`'s keys. Each prints a `(none recorded yet)` / `(empty)` placeholder when there's nothing to show.

## Quiet toggle

`_recordClaim` and `_recordAffixes` echo a one-line confirmation as they record (`Claimed ...` / `Affix ...`). `mnem quiet [on|off]` silences those automatic echoes **without** stopping the recording:

```lua
-- 003_Commands.lua
c.quiet = M._toggleState(arg, M._quiet())
ataxia_saveSettings(false)
```

`M._quiet()` reads `M._cfg().quiet == true` — i.e. `ataxia.settings.reporting.quiet`, persisted in the same reporting settings block as `enabled`/`token`. When it's on, both recorders skip their `M.echo` but still `table.insert` + save, so history keeps accruing silently. The manual reports (`mnem boons` / `affixes` / `library`) are never affected by quiet.

## Recording needs a tracked run, not a token (v4.7.568)

(The wade log, [10-wade-log.md](10-wade-log.md), needs no tracker and also has class, stats, times, hits and deaths. Analyse wades there, not here.)

Offers, claims and affixes are written while `M.run.active` is set, and that is a run the game let us see start (or a ripple line inside the tower). Reporting can be off: only the POSTs need `_auto()` / `_inRun()`. Before v4.7.568 this store was a mirror of the tracker, so a player with no token had an empty history, and everything that asks "what do we hold" answered "nothing". With no run (`active` false) nothing is written, because it would land in the last run's bucket.

## One climb, one run number (v4.7.564)

`history.run` is the bucket for claims, offers and affixes, and everything that asks "what do we hold" reads the claims of the CURRENT bucket: `_heldBoons` (conflicts, combo progress, the advisor), `runImmunities`, `runPermanentAffs` (the class cure) and the bonuses panel. Until v4.7.564 a paused climb got a new number each time it was resumed after a restart. Live, 2026-12-03 (`kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt`): one climb was run 260 (ripples 1-18), 263 (19-35) and 264 (36), so at ripple 36 we "held" nothing while the game listed 41 boons.

- **`history.climb = { run, ripple, paused }`**: the climb that the game has not ended. `_climbMark` writes it on each ripple line and on WADE STILL, `_climbEnd` removes it on the confirmed end and on `mnem end`, and `_historyNewRun` starts with none. It is in this file because `M.run` is wiped on every load (`_clearStaleRun`).
- **Resume** (`onRunStart`): `climb.paused` counts like `M.run.paused`. The flag stays until the next ripple line, because a wade can break off (trigger 118) and the second attempt is the same resume. A ripple line with no wade before it (WADE STATUS typed outside) does not use it up.
- **A shallower ripple after the resume** is a new climb: the old one ended where we did not see it. `onRipple` then takes a new number.
- **A reload in the middle of a climb:** `onRipple` goes on under the same number while the ripple is not shallower than `climb.ripple`.
- **No second copy (v4.7.596).** The `ataxia` settings file held this history too, and the loader merged it over ours, so an older copy could take `run` and `climb` back. See "Persistence" above.
- **The game's list is the authority (`onOwnedRow`, trigger 013).** `boon claimed` goes out once for each wade. A boon on the list that the claims do not have is added: `fromList = true`, the game's echo count, and no `ripple`, because the list does not say when we took it. The echo count of a boon on the list is the game's, up and down; down since v4.7.595, because a refused claim had been counted. A boon that is not on the list stays. This also repairs a climb that was split before v4.7.564.
- **Old data is still split.** To join it: the next run goes on with the last one when its first ripple is not lower than the last ripple of the one before.

**The offer screen's combo lines** (`M.comboOfferLines`, 015; printed by `_echoBoonCallouts`, 004). Under each combo boon, one line for each reward it is part of, closest first: how many parts we hold, how many with this one, the names still to get, and the reward's text. A missing part that is on the same screen is yellow; one that a held boon rules out says so. A combo boon with no known recipe says that. With no run tracked the parts are named and no count is given.

**The goals of the climb** (`M.comboGoals(held)`, `M.echoComboGoals(held, offered)`, 015; v4.7.565). The lines above are about one offered boon each. The goals are the STARTED chains (one part or more held), with the final boon's effect beside the missing names, ordered by held/needed, then by fewest missing. `M.offerSummary` (014) prints them between the options and RECOMMEND, in a `pcall`, so a failure cannot cost the recommendation. **On the screen only a chain with a missing part on that screen is printed (v4.7.592), in full, the part marked `(on this screen)`; with none the block is absent.** The user, at a screen with seven started chains and a part of none of them: "should only show if the still to get is listed IN the current boon options. If not, dont worry about showing it as I cannot get it anyways!" Until then the nearest six were printed, and the others shared one line. A chain that a held boon rules out is left out. `mnem goals` passes no `offered` and prints all of them in full, the ruled-out ones last.

---

See also: [01-architecture.md](01-architecture.md) (run lifecycle, `_auto`/`_inRun` gating), [02-reporting.md](02-reporting.md) (the remote endpoints these calls sit beside), [03-parsing-triggers.md](03-parsing-triggers.md) (the block parsers that feed the recorders), [05-commands.md](05-commands.md) (the `mnem` command surface).

## The catalogue record (v4.7.298)

`M.history.boonLibrary[name]` learned `description`, `rarity` and `maxEchoes`. A `BOON CONTEMPLATE`
block prints more than that, and `_boonFillNext` was reading `info.quote` and `info.meta` and
passing **neither** on — so the only way to learn a boon's quote or category was to spend the same
contemplate a second time, which nothing was ever going to do. *A contemplate is a command spent and
a capture slot held; take everything it printed.*

`_learnBoon(name, description, rarity, maxEchoes, extra)` now takes a fifth **table** argument
carrying `quote`, `category`, `unlockedBy`, `conflictsWith`. A table rather than four more
positional parameters: all four existing call sites pass 2–4 args positionally and stay correct
untouched, and the next field added shifts nothing. Same fill-never-blank contract as before — each
source (offer screen, BOONS list, CONTEMPLATE) fills what it knows and never erases what another
already supplied. `conflictsWith` is **copied, not aliased**: the caller's table is a parse result
that may be reused, and the catalogue is persisted, so it must own its storage.

**`_boonDbMerge` is now field-driven (`M.BOON_DB_FIELDS`), and that is a correctness change rather
than tidying.** The old body named its three fields inline on both the add and the enrich path, so
the four fields added in the same release would have been silently dropped — a saved catalogue would
round-trip through `_boonDbSave`/`_boonDbLoad` **losing them**. A merge that enumerates its fields
inline is a merge that goes stale the next time the record grows.

**...but a field-driven loop must still respect the fields' types (deep review, v4.7.298).**
`conflictsWith` is the only entry in `M.BOON_DB_FIELDS` that is a *table*, and making the merge
generic put it through a loop written for strings. Two bugs came with that:

- A plain `cur[f] = rec[f]` **aliases** the source table instead of copying it — the exact hazard
  `_learnBoon` guards against, for this same field, two functions above. The seed is merged at load
  time, so aliasing would hand the persisted catalogue a reference to a literal that lives for the
  whole session.
- **A table is never `== ""`**, so an empty `{}` passed the "is there anything here" test, merged as
  though it were data, and then permanently passed the "already filled" test. Nothing would ever
  refill it: `boonGaps` selects on a missing *description* alone.

`mergeValue()` now copies list values and treats an empty list as no information at all.

## Seasons and the change detector (v4.7.599)

The maintainer, 2026-12-03: "on the 18th of December Season 3 of the Mnem is coming out so there will be new boons and boons that change". The date is in `kb/mechanics/mnemosyne-boons.md` ("Seasons"); the checklist for the day is `docs/plans/mnemosyne-season-3.md`.

**The season** (`007_History.lua`, block "SEASONS"):

- `SEASON_BEFORE = 2` is every climb before the first start in `SEASON_STARTS` (when Season 2 began is not known). `M.seasonByDate(t)` counts a start from midnight, local time.
- Both are FILE LOCALS, read through `M.seasonBefore()` and `M.seasonStarts()`; the tests swap the list with `M._setSeasonStarts(list)`, which returns the old one. v4.7.599 kept them on `M`, and everything on `M` is saved: `deepMerge` (001) would have put the first release's dates back over each later release. `_historyNewRun` deletes the copies that v4.7.599 saved (`M.SEASON_STARTS`, `M.SEASON_BEFORE`).
- `M.season()` gives the season and how it is known: `history.seasonSet` ("set by hand", by `mnem season <n>`) wins over the date ("from the date").
- The hour of the start is not known. From midnight until the real start the date says 3 too early. A climb in that time is put in Season 3: `mnem season 2` moves the OPEN climb back.
- `mnem season <n>` takes 1 to the highest known season + 1 (`M.seasonMax() + 1`) and puts the open climb (`M.run.active` or `_climbOpen()`) in that season. `mnem season auto` only clears the hand setting: the open climb keeps the season it started in, and a new climb takes the date's. A closed climb always keeps its season.
- **A hand setting ends by itself** (`_historyNewRun`, review of v4.7.602): at a climb start it is cleared when the date has reached it, and while it differs from the date (below or above) each climb start says so in one line. Before, it stayed for good, and a forgotten `mnem season 2` put every later climb in Season 2.
- `_historyNewRun` writes `runSeasons[run]`. The archive file and the wade report (`tools/wade_stats.py`) go by it.

**The detector** (`M._seasonCheck(name, rec, new)`, called by `_learnBoon` BEFORE it overwrites anything). The offer screen and a CONTEMPLATE always replace a boon's text and rarity, so the catalogue follows the game; what nobody saw was THAT a boon changed.

- **Its season S is `M.detectSeason()`**: the date of TOMORROW (`seasonByDate(now + 1 day)`). A day early, because the game can change a boon before our midnight (a player west of the launch). A hand setting BELOW it does not move it: `mnem season 2` on the day does not switch it off (review of v4.7.599: it went by `M.season()`). A hand setting ABOVE it raises S, but only up to `M.seasonMax()`, the highest season whose start the code knows (the second review of v4.7.602). So a game that starts a season days before its date has a lever (`mnem season 3`), and `mnem season 4` in Season 3 does not take the changed values as a new base (the first review of v4.7.602: after `auto` the CHANGED mark went, and the old text was lost). A start of a season that is not in `SEASON_STARTS` needs a release.
- **`live`** = the climb's season (`M.season()`) has reached S. Before that (the eve, or after `mnem season 2`), a change is caught, but a boon is not marked NEW and not "seen in the season", because the text can still be the old one.
- It does nothing in a season at or below `SEASON_BEFORE`, and nothing for a name that starts with `(ECHO)` (an echo offer has its own key; its boon carries the season).
- The first call of season S on a known boon keeps its values as the boon before the season: `baseDescription`, `baseRarity`, `baseUnlockedBy`, `baseUnlocksFrom` (the recipe as a sorted list), `baseMaxEchoes` (not an echo floor), `baseConflicts`, and `baseConflictsKnown` (only when a contemplate filled the list: `contemplatedAt`). `baseSeason = S` marks that this is done, and clears `unknownSeason` (the second review of v4.7.602: a boon first seen on the eve that a release then names as old kept the eve mark, and `mnem season` listed it as "seen before the climb's season came" for good). A boon gets a new base only when S is HIGHER than its `baseSeason`: a release that moves a start later must not make the changed values the base.
- **Known** = the catalogue has its text or its rarity, or it is a boon of the seasons before: in the seed (`M.BOON_SEED`), or one of the 59 names that the maintainer's catalogue had and the seed has not (`M.boonOfSeason2`, 010). Without that list a new install, which knows only the seed, would call those 59 NEW.
- An unknown boon is `newSeason = S`, with one line, "is a NEW boon", only when `live`. Before that it gets `unknownSeason = S` and one line, once: "is a boon we do not know. If Season S has begun, type `mnem season S`", because an unknown boon is the first sign that the season has begun. A record with `unknownSeason == S` does not count as known, so its first sighting in the season makes it NEW (review of v4.7.602: the text stored on the eve made the boon known for good, and it was never NEW). `mnem season` lists such boons, and `tools/boon_facts.py --changed` shows them as `NEW?`. The cost: a boon of an older season that the catalogue, the seed and `M.boonOfSeason2` all lack, and that is first seen on the eve, is NEW at its first sighting in the season. Before, it was NEW in the same way when it was first seen on the day.
- The seed fills the catalogue through `_boonDbMerge`, not `_learnBoon`, so a seeded boon is known, with the SEED's text as the base when the catalogue has nothing newer. The seed is not checked against the game: 93 of its texts were never contemplated in the maintainer's catalogue (2026-12-03). So the checklist runs `mnem boonfill all` before the season (`docs/plans/mnemosyne-season-3.md`).
- Each later value is compared with the base AND with the current value. A value that differs from both sets `changedSeason = S` and gives one line: what changed, and for a text the old and the new one. So a text learned in the hours before the real start cannot hide a change later that day. A text compares without case, spaces and marks. The recipe compares as a list when both sides have one: the `unlockedBy` string is kept only to 60 characters (`META_VALUE_MAX`), so a long recipe has no string.
- **The mark goes back.** When every value is again as before the season (a hotfix, or a wrong text that a later screen corrected), `_learnBoon` clears `changedSeason` (`M._boonDifferences(rec)` is empty). Only when the base is of the same season (`baseSeason == changedSeason`): a base that a later season took is the changed values, and would clear the mark with nothing changed back (the second review of v4.7.602).
- **A removed conflict.** `_learnBoon` replaces a conflict list only with a list that is not empty, so a conflict that the game removed stayed for good. In a new season, a whole CONTEMPLATE block (`extra.whole = true`, set only by the contemplate parser in 004) with no conflicts clears `conflictsWith`. The offer screen is not a whole record.
- `seenSeason = S` when a text came in season S and the climb's season has reached S. `mnem season unseen` lists the known boons without it.
- The fields are in `M.BOON_DB_FIELDS` and `FIELD_TYPE`, so they survive the catalogue file (`mnemosyne_boons.lua`).

**Where it shows.** The offer screen (`_echoBoonCallouts`, 004) marks a boon `NEW in Season S` or `CHANGED in Season S`. `mnem season` prints the season and how it is known, the next start, the season of the current run, each changed boon with what changed and both texts, the new boons, and how many known boons are not seen yet. `tools/boon_facts.py --changed --profile <profile>` lists, for each changed or new boon, what changed, its seed line, and every code line that names it.
