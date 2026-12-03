# Mnemosyne Architecture

## Namespace & Modules

Everything hangs off `ataxia.mnemosyne` (aliased `local M` in each script file):

| Table | Owner | Purpose |
|-------|-------|---------|
| `ataxia.mnemosyne` | 001–004 | HTTP client, reporter API, commands, parsers |
| `ataxia.mnemosyne.run` | 002 | In-memory per-run state (see below) |
| `ataxia.mnemosyne.map` | 005–006 | Per-ripple room graph + widget (own state) |

### Run-state model (`M.run`)

Initialised in `002_Reporter_API.lua` and reset by `M._resetRun()`:

| Field | Type | Meaning |
|-------|------|---------|
| `active` | bool | A run is in progress (gates `_inRun()`) |
| `publicId` | string/nil | Server-assigned run id (from `/run_start` response) |
| `ripple` | number | Highest ripple level reported so far (monotonic guard) |
| `pendingMonsters` | table | Buffered mob spawn lines, flushed after `/ripple_level` |
| `lastOffered` | table | Canonical boon names from the last boons-offered block |
| `paused` | bool/nil | Set when the run was *paused* (beseeched still), consumed on the next wade to resume instead of restart (see below) |

`M._resetRun()` zeroes `ripple`, clears `publicId`, empties `pendingMonsters`/`lastOffered`, and nils `paused`. It is called **synchronously** at run start and end so a fast first `GO!`/`WADE STATUS` can never hit a stale ripple guard or flush a previous run's monsters.

## Gating Model

Two predicates decide whether a trigger handler actually reports. This is the core safety mechanism — Mnemosyne game phrases ("Ongoing effects:", boon offers) are generic enough to fire outside a run.

| Predicate | Definition | Gates |
|-----------|-----------|-------|
| `M._auto()` | `cfg.enabled` AND token set | The POSTs of run-establishing events: run start, ripple, GO! |
| `M._inRun()` | `M._auto()` AND `run.active == true` | Every other POST: monsters, effects, boons, boss, death |
| `M.run.active` alone | a run is TRACKED, reported or not (v4.7.568) | Our own record of the run: number, depth, offers, claims, affixes |

**A run is tracked with reporting off too (v4.7.568).** Until then a player with no token (the shipped default) had no run at all: `M.run.ripple` stayed 0 for the whole climb, so hit and run "from wade 30" never started and the depth-scaled swarm threshold never moved; no claim was recorded, so the advisor, the conflict warnings and the combo counts judged each boon as if none was held; and the advisor's block, which was printed at the end of the report's chain, never came. Now `onRunStart` starts (`M._startLocal`) or resumes a run, `onRipple` writes the depth from the game's own line, `onBoonsOffered` and `onBoonClaim` record, `onEffectsHeader` records the affixes, and `onRunEnd` closes it (`M._endLocal`). Nothing is sent. With reporting off, `run.active` also follows the place: WADE STILL, a wade that broke off (trigger 118) and `ataxiaBasher_mnemLeft` set it false, because `MAP.inMnem()` and the held boons read it and the player stands outside of the tower; WADE STATUS of a stilled climb outside leaves it false; the next ripple line or boon screen inside sets it true again. `mnem start` and `mnem end` work on our own record without a token. `mnem on` in the middle of such a climb starts it on the server at our depth (`M._reportLocalRun`) and our number and boons stay; before, the answer "no run" switched our own record off. Tests: `test_combo_progress.lua` (the block "with reporting off"), `test_affix_registry.lua`.

Reporter API functions themselves only check `M._hasToken()` — so manual `mnem` commands work even with auto-reporting off. The **triggers** enforce `_auto`/`_inRun`; the API is just the mechanism.

The ripple map (`ataxia.mnemosyne.map`) uses a separate gate `MAP.inMnem()` — true when `ataxiaBasher.inMnemosyne` is set OR a telemetry run is active — so the map works even with reporting disabled.

## Event Flow (one run)

```
"You begin to wade out into the depths of the Mnemosyne"   [trig 001]
  └─ onRunStart() → _auto?
       ├─ run.paused, or history.climb.paused (v4.7.564: survives a restart)?
       │                  → runExists() → POST /run_exists  (RESUME, same history.run;
       │                    /run_start only if the server no longer has the run)
       └─ else            startRun()
                            └─ POST /run_start → run.active=true, _resetRun(), publicId set

──────────────  per wave/ripple loop  ──────────────

countdown "0"                                              [trig 005]
  └─ onCountdownZero() → arm one-shot capture of the NEXT line → M._mobCandidate
<mob spawn line>            (captured into _mobCandidate, not yet reported)
"GO!"                                                      [trig 006]
  └─ onGo()
       ├─ commit _mobCandidate: onMonsters(_extractMob(cand) or cand)  → buffered
       └─ send("wade status")     (auto-issued to pull the status block)

WADE STATUS output:
  "You wade N ripples deep into the tides of memory:"      [trig 002]
    └─ onRipple(N)
         ├─ map.onRipple(N)  (reset mini-map on level change)
         ├─ setRipple(N)     → POST /ripple_level  (guarded: only if N > run.ripple)
         └─ _flushMonsters() → POST /monsters   (AFTER ripple, ordering holds)
  "Objective:  defeat <X>"                                 [trig 008]
    └─ onObjective → boss case only → POST /boss
  "Ongoing effects:"                                       [trig 003]
    └─ onEffectsHeader() → capture block → POST /effects

boons offer: "...flickers of power that may aide you..."   [trig 004]
  └─ onBoonsOffered() → capture block → lastOffered set
       └─ POST /boons_offered IMMEDIATELY (name+description off the offer screen;
          v4.7.91 — no longer gated behind the slow per-boon BOON CONTEMPLATE chain,
          which raced the _capturing slot and could stall + drop the whole report)
"BOON CLAIM <name>"                          [alias 002, user command]
  └─ onBoonClaim(name, arm) → match against lastOffered, wait for the game's answer
"A fulgent eddy falls still."                 [trig 077] → record, arm the flags, POST /boons_selected
"No such echo of power lingers for you to claim." [trig 126] → nothing is claimed

──────────────  pause (suspend, not end)  ──────────────

"You whisper to the Mnemosyne and beseech that it grow still   [trig 016]
 for a time."
  └─ onRunPause() → run.paused = true   (set UNconditionally, like the boon
       flags; the server run keeps living. The NEXT wade's onRunStart consumes
       it → RESUME via /run_exists instead of a fresh /run_start, so the paused
       run's progress isn't orphaned under a new public_id.)
                     → POST /run_pause  (v4.7.298; gated on _auto(), NOT
       _inRun() — `run.active` is our belief about the server and is false in
       exactly the window that matters, right after a reload mid-run.)

──────────────  end conditions  ──────────────

"You have been slain by <killer>."                         [trig 007]
  └─ _inRun? → reportDeath(killer) → POST /death   (run CONTINUES — Mnemosyne
                                                    death loses a life, not the run)
"The Mnemosyne releases its hold, weaving N ... threads..."[trig 009]
  └─ onRunEndMaybe() → arm 2s wait for "You just received message #N from Achaea."
       └─ (confirmed) onRunEnd() → clears the boon flags bardWarmarch /
                                    bmShatteredStar / magiKkractle / magiHotSprings /
                                    mnemHammerAnvil / bmBladedReflexes /
                                    mnemSleuth / mnemRollHide /
                                    mnemBloodscent / mnemKaiUnleashed /
                                    mnemSenselessFlurry / psionPanoply, the affix
                                    flag mnemHaemophiliac, the ataxiaTemp stamps
                                    (kaiUnleashedAt, kaiChokePendingAt, elementalSurgeRefusedAt),
                                    releases any boss tree-reserve
                                    (releaseTreeReserve), + run.paused (all
                                    UNconditionally); then if _inRun(): endRun() →
                                    _flushMonsters() → POST /run_end →
                                    run.active=false, _resetRun()
```

### Key ordering guarantees

- **Monsters after ripple.** Spawn lines arrive just before `GO!`, which triggers `WADE STATUS`; monsters are buffered and only flushed inside `onRipple()` *after* `setRipple()` enqueues `/ripple_level`. Because the HTTP queue is serial (see [02-reporting.md](02-reporting.md)), `/ripple_level` lands before `/monsters`.
- **Boss/effects after ripple.** `Objective:` and `Ongoing effects:` are lines *within* the same `WADE STATUS` output, printed after the ripple line, so `/boss` and `/effects` naturally follow `/ripple_level`.
- **Offered before selected.** `/boons_offered` is enqueued when the offer block closes; `/boons_selected` only on the user's `BOON CLAIM`, necessarily later.
- **The queue outlives a reload, and is resumed (v4.7.336).** `M._queue`/`M._busy` are on the saved namespace, so a restart brings them back. `M._resumeQueue` (end of 001, and `ataxia_loadSettings` after the merge) clears the restored `_busy` and sends the queue in order -- at-least-once. Before this, a save that caught a POST in flight wedged the queue permanently and silently (711 requests in the live save). Timer and handler ids live on `ataxiaTemp.mnemHttp`, never on `ataxia`. See [02-reporting.md](02-reporting.md).

## Death vs. Run End

Mnemosyne is an endless climb with **no win condition**. A "slain by" line (trigger 007) is an in-run life loss and reports `/death` but keeps `run.active` true. The run only closes on the reward line *"The Mnemosyne releases its hold, weaving N shimmering threads into your possession."* (trigger 009), which fires on true death or `WADE LEAVE`.

**Run-end false-positive guard.** That reward line *also* prints verbatim when you re-read the stored Achaea message mid-run, so trigger 009 routes to `onRunEndMaybe()`, which arms a 2s window for the follow-up `"You just received message #N from Achaea."` and only calls `onRunEnd()` (the real end) if it fires — a mid-run re-read otherwise times out harmlessly. `bardWarmarch` (and the Blademaster `bmShatteredStar` multislash boon) is cleared inside the confirmed `onRunEnd()` (not eagerly in the trigger), so a re-read can't drop a boon bonus. `onRunEnd()` **also clears `M.run.paused` unconditionally** (alongside the boon flags), not only via the `_inRun()`-gated `endRun()` → `_resetRun()`: with telemetry off (the shipped default) that gated path never runs, so a paused-then-ended run would leave `paused = true` and hijack the *next* fresh wade into a `runExists()` resume that never `/run_start`s the new run. `onRunEnd()` fires only on the confirmed end (never between a pause and its same-wade re-wade), so the unconditional clear can't break a legitimate resume. See [03-parsing-triggers.md](03-parsing-triggers.md).

## Pause vs. Restart (beseech still)

The message *"You whisper to the Mnemosyne and beseech that it grow still for a time."* (trigger 016) **suspends** the run without ending it server-side — the next wade re-enters the *same* run. `onRunPause()` sets `M.run.paused = true` unconditionally (like the boon flags, so it's set even with telemetry off) **and posts `/run_pause`** (v4.7.298 — see [02-reporting.md](02-reporting.md); before that the server was never told, so a deliberate pause was indistinguishable from a player who simply stopped mid-dive). The next *"You begin to wade…"* line routes through `onRunStart()`, which — under the `_auto()` gate — branches on `paused`: if set, it clears the flag and calls `runExists()` (`POST /run_exists`, which re-syncs `active`+`ripple`) instead of `startRun()` (`POST /run_start`). With reporting off the same two branches run without a request (v4.7.568). Resuming rather than restarting avoids orphaning the paused run's accumulated progress under a brand-new `public_id`. A genuine run end (`onRunEnd`, above) or start/end reset (`_resetRun`) clears `paused` so a stale flag can never redirect a later fresh wade.

**Start-failure recovery.** `startRun()` sets `run.active = true` optimistically; its `onError` callback resets it if `/run_start` fails (500 or timeout), so the client never keeps posting at a run the server never created — see [02-reporting.md](02-reporting.md).

## Resume-on-load

`002_Reporter_API.lua` registers a `sysLoadEvent` handler that waits 6s (mirroring `ataxia.updater`) then, if `_auto()`, calls `runExists()` → `POST /run_exists`. If the server says a run is live, it restores `run.active` and syncs `run.ripple`. This is why run state need not be persisted to disk.

Two things are the exception, because no server can give them back: **which local run number a climb is recorded under, and that we paused it.** They are in `history.climb` (v4.7.564, [06-history.md](06-history.md), "One climb, one run number").

### Boon notes (game text)

- **Cleave** (rare, BOONS list, `kb/raw/live/boon_cleave_2026-11-28.txt`): "Your attacks deal a small amount of splash damage to another random denizen in the location." Cast line: "Your vicious attack cleaves to a nearby enemy." Analysis: `.claude/classes/magi.md`, item 2d.
- **Aspect of Kkractle**: "Commanding a summoned ashbeast to surge now deals fire damage to all denizens in your location." It needs a summoned ashbeast: without one `elemental surge` is answered `I'm sorry, I don't know what "elemental" does.` (`kb/raw/live/elemental_surge_refused_2026-11-28.txt`). Trigger `magi_offense_tracking/028` stamps `ataxiaTemp.elementalSurgeRefusedAt`; the Magi round then sends `elemental summon ashbeast` until the summon line (trigger 037), an ashbeast in the room or the end of the run clears the stamp (`.claude/classes/magi.md`, "The round summons the ashbeast").
