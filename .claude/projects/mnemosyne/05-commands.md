# Commands & Boon-Claim Intercept

The `mnem` alias is the operator surface for the run tracker: config toggles, a map control, and a manual override for every reporter endpoint. A second alias silently intercepts the player's own `BOON CLAIM` and auto-reports the selection.

That "every reporter endpoint" claim was **false between v4.7.298's first cut and its deep review**: `/run_pause` shipped with no manual override. It matters more here than elsewhere — the pause is driven by a *single exact trigger line*, so it is the endpoint most exposed to a wording change, and the override is the documented fallback for exactly that. `mnem pause` calls `onRunPause()` rather than `reportRunPause()` directly, so a manual pause also sets the local resume flag and therefore behaves identically to the trigger. Run lifecycle and payloads live in [01-architecture.md](01-architecture.md) and [02-reporting.md](02-reporting.md); this doc is just the command layer.

## The alias layer

Alias `001_Mnemosyne.lua` (regex `^mnem(?:osyne)?(?:\s+(.*))?$`) matches `mnem` or `mnemosyne` and forwards the captured remainder into the dispatcher:

```lua
ataxia.mnemosyne.command(matches[2])
```

`M.command(rest)` (in `003_Commands.lua`) trims the line, splits it into `<cmd> <arg>` via `^(%S*)%s*(.-)$`, lowercases `cmd`, and runs one big `if/elseif` chain. Bare `mnem` (or `mnem status`) shows status; any unrecognised subcommand falls through to `M.help()`.

## `mnem` subcommands

Every row below is a branch that `M.command` actually dispatches — nothing else is a command.

### Config

| Command | Effect |
|---------|--------|
| `mnem status` (or bare `mnem`) | `M.status()` — echoes URL, token set?, auto on/off, contemplate on/off, the tracker **Queue** (pending, what is in flight and for how long, red when stale, backlog replay progress -- v4.7.336), and current run state (active, ripple, id) |
| `mnem token <token>` | Save `cfg.token`; persists via `ataxia_saveSettings(false)`. Empty arg prints usage |
| `mnem on` | `cfg.enabled = true`, save, then `M.runExists()` to resync in case you enabled mid-run |
| `mnem off` | `cfg.enabled = false`, save |
| `mnem contemplate` | Toggle `cfg.contemplate` (boon enrichment via `BOON CONTEMPLATE`), save |
| `mnem debug` | Toggle `cfg.debug` (verbose `M.decho` echoes) — **not persisted** |
| `mnem quiet [on\|off]` | Toggle/force `cfg.quiet` (silences the automatic boon/affix history echoes; still records), save. See [06-history.md](06-history.md) |
| `mnem test` (or `mnem health`) | `M.testHealth()` — ping `GET /health` for connectivity |
| `mnem queue [clear]` | `M.queueInfo()`/`M.queueCounts()` — unsent tracker requests grouped by endpoint; `clear` → `M.queueClear()` drops them all and says how many (v4.7.336). A reload RESUMES the queue by default ([02-reporting.md](02-reporting.md)); `clear` is for a backlog you would rather not send |
| `mnem help` | Any unknown subcommand also lands here — prints the command reference |

`on`/`off`/`quiet` (and the map/explore toggles below) resolve their argument through `M._toggleState(arg, current)` — `"on"→true`, `"off"→false`, anything else → a plain toggle — so `mnem quiet off` genuinely forces off rather than toggling.

### Ripple map

Guarded by `if ataxia.mnemosyne.map then`; see [04-ripple-map.md](04-ripple-map.md).

| Command | Effect |
|---------|--------|
| `mnem map` | `map.toggle(nil)` — flip the mini-map |
| `mnem map on` / `mnem map off` | `map.toggle(true)` / `map.toggle(false)` — force state (persists `mapEnabled`) |
| `mnem map status` | `map.status()` — diagnostic echo |
| The window's ESCAPE and HIT AND RUN buttons (2026-12-04) | the same as `mnem out` and `mnem swarm hitrun now` (the auto-explorer table below) |

### Keeping the catalogue current (v4.7.295)

A description is shown once, on a screen gone a second later, so the catalogue cannot be rebuilt.

| Command | Effect |
|---|---|
| `mnem boonfill` | contemplate `BOON_FILL_BATCH` (8) boons: undescribed ones first, then the rest of the catalogue, never-contemplated first then STALEST (v4.7.324: a cycle -- the game keeps changing boons). A whole contemplate updates text, combo status, quote and category and echoes `<name> changed`. Offered boons are contemplated automatically after every offer screen. Every contemplate -- these, the automatic ones, or one typed by hand -- gets a one-line call-out beneath it: COMBO boon, can echo (max N), conflicts (v4.7.326). Refused while another contemplation is running (one chain at a time) |
| `mnem boonfill all` | all of them -- opt-in, for a quiet moment (~350 on a mature catalogue) |
| `mnem boonfill gaps` | name what is missing and count the contemplate cycle, spending no command |
| `mnem boonfill recheck` | restart the contemplate cycle; answers already learned are kept |

`M.boonGaps()` unions the SEED (which carries every name-only hole), the LIBRARY and the last BOONS
list, then dedupes and sorts. The old version read `boonsOwned` alone, which could only ever reach
boons we were already holding -- the opposite of where the holes are.

**One gap fills itself per boon screen.** The trickle runs only after the offer has been flushed,
waits `BOON_FILL_IDLE` (4s), and refuses if `_captureLines`' single global slot is taken -- the
v4.7.93 / v4.7.279 race. One per screen, never a batch.

### Bonuses panel (`mnemosyne/011_Bonuses.lua` + `012_Bonuses_Window.lua`, v4.7.287)

Guarded by `if B then`, and **not gated on being in the tower** -- unlike the map. Boons persist for
the whole run, so the panel is as useful on the riverbank deciding whether to dive again as it is
mid-ripple; gating it on `inMnem()` would blank it exactly when you are reading it to plan.

| Command | Effect |
|---------|--------|
| `mnem bonuses` | `B.report()` -- **REPORTS to the console**, it does NOT toggle |
| `mnem bonuses on` / `mnem bonuses off` | `B.toggle(true)` / `B.toggle(false)` -- force the panel, persists `bonusesEnabled` (default **off**) |
| `mnem bonuses stat` | `M._statCheck(true)` -- send `STAT` now, so the per-unit boons are re-scaled (v4.7.427) |

**Why bare `mnem bonuses` reports rather than toggling** (the one place this diverges from
`mnem map`): the console fallback keeps the aggregation readable with the panel off, and in a
client where Geyser failed to build it is the only surface there is. One source, two surfaces --
`B.report()` and `B.render()` both walk `M.bonusSections()`, so they cannot disagree.

Sections, in render order: AFFIXES, BOONS (rarity-coloured, `INERT` when a Shaman attunement is
missing), STATS, **OFFENSE**, RESISTANCES, DMG BOOSTS, **AUDIT (measured)**, IMMUNE TO,
ON-HIT PROCS, COSTS -- ten of them. AUDIT sits last of the numeric blocks because it is the check,
not the headline; see the AUDIT section above.

**OFFENSE** (v4.7.289) prints `TOTAL +N% damage` followed by the boons that make it up, so the
figure is auditable rather than asserted. Only ALWAYS-ON generic bonuses reach the total:
conditional ones are listed below it with their clause and excluded, and ability-specific ones
(Warmarch's paean +200%, Blossom of Pain's sternum +300%) do not match the parser at all -- they
fire on one ability, not every swing. **RESISTANCES** collapses to one `All types +N%` row when
every type carries the same number, and prints per type otherwise. An empty section is omitted rather
than printed as a bare heading, and a wholly empty panel **says why** -- a blank panel and a broken
panel look identical, and this one is legitimately blank for most of a session.

**PER-UNIT damage boons (v4.7.427)** are scaled by a number about us, not read as a flat bonus:
`M._dmgScaledFrom(name, desc)` reads "N% bonus damage for every <step> maximum mana|health" and
"N% ... damage for each point of <stat list>" (Trainwreck names three stats); for an undescribed
name in `M.BOON_STAT_DAMAGE` (Brute Force, Mental Prowess, Deadly Finesse) it uses
`M.STAT_DAMAGE_PER_POINT` = 4 (the user's figure). `M._dmgScaledValue` multiplies: max mana counts
WHOLE thousands (7714 -> 4% x 7 = +28%, user-confirmed), a stat counts every point (16 STR -> +64%).
The row shows the arithmetic (`+28%  Mana Powered  4% x 7 (7714 max mana)`). A boon whose number we
do not have is LISTED dim ("value unknown, type STAT") and NOT summed. `_dmgGenericFrom` stands down
for these sentences, so the advisor (014) no longer reads them as a flat +4% either.

**Where the numbers come from:** max mana/health from `gmcp.Char.Vitals`, live. Stats from the STAT
box: trigger `mnemosyne/110_Stat_Row` (`^\|.*\b(?:Strength|Intelligence|Dexterity|Constitution)\s*:\s*\d+`)
hands the WHOLE line to `M.onStatLine`, because two stats share a row. Stored on
`ataxiaTemp.charStats` (never saved: a claim can change a stat) and copied to `ataxia.data.char`
for the mob-damage DB. `M._statCheck()` sends `stat` (NOT gagged, user's choice) when a claimed
boon scales with a stat and there is no reading, or the reading predates the last claim
(`_recordClaim` -> `M._statInvalidate`); at most once per `M.STAT_ASK_GAP` (20 s), no timed refresh.

`B.refresh()` is called from `onBoonClaim` and `onRipple` in `004_Parsers.lua` (both `pcall`'d), the
combo grant (015) and AUDIT (013): the events that can change the answer. Since v4.7.427 it (and
`B.report()`) first calls `M._statCheck()`, so the STAT request rides the same events.

### AUDIT (`mnemosyne/013_Audit.lua` + trigger `078`, v4.7.290)

The game's own accounting -- the only input to the bonuses panel that is MEASURED rather than
derived from a boon's description, and therefore the only one that can prove the rest of it wrong.

| Command | Effect |
|---|---|
| `mnem audit` | Send `AUDIT` and capture the block |
| `mnem audit report` | Print what we already hold -- no command spent |
| `mnem audit reset` | Drop the baseline, so the next capture becomes one (for a run joined late) |

A **baseline** is taken once per RUN from the explorer's wade entry, beside `_wearArmour` /
`_furyCheck` -- once per run rather than per ripple, since it is a run-scoped fact and re-asking
would put an 18-line block in the log at every boon screen. `current - baseline` is then what the
run's boons actually bought, in the game's numbers. **The delta is reported, never modelled**: how
boon resistances combine is exactly what this exists to measure.

The capture is armed by trigger `078` on the `Audit records:` header -- i.e. by the OUTPUT rather
than by our send -- so a manual AUDIT is captured identically and a wrong send fails visibly. It
deliberately does not use `_captureLines`, which holds one global slot that the `GO!` monster
capture is contending for at the same instant.

### Local history (see [06-history.md](06-history.md))

| Command | Effect |
|---------|--------|
| `mnem boons` | `M.reportBoons()` — this run's claimed boons (rarity, echoes, ripple, description) |
| `mnem affixes` | `M.reportAffixRegistry()` (017, v4.7.511) — this ripple's affixes, each with our response from `M.AFFIX_REGISTRY` or "no response in our code" |
| `mnem library` | `M.reportLibrary()` — the all-time affix catalogue |
| `mnem season [<n>\|auto\|unseen]` | The tower's season (v4.7.599; `M.seasonCommand`, `M.reportSeason`): the season and how it is known, the boons that are new or changed in it with both texts, and how many known boons are not seen in it yet. `<n>` (1 to the highest known season + 1) sets it by hand and moves the open climb to it; `auto` goes back to the date for the next climb (the open climb keeps its season); `unseen` lists the boons not seen yet. The change detector goes by the date, a day early; a hand setting below it does not move it, and one above it raises it only up to the highest season whose start the code knows. A hand setting ends at a climb start when the date reaches it, and while it differs from the date each climb start says so. [06-history.md](06-history.md), "Seasons and the change detector" |
| `mnem boonfill unknown` | Names BOON CONTEMPLATE refused. **Only a name we never saw offered lands here** (v4.7.328): a refusal for a name the game printed on the screen means the screen closed -- you claimed before the chain reached it -- and is not recorded. Says once how many entries the v4.7.328 repair cleared |
| `mnem advise` | The boon ADVISOR on demand (v4.7.327; it also prints by itself after every offer screen's contemplates): each option with category, rarity, combo/echo, what it does in short and red flags, scored against what you hold -- defence first -- a `locks out:` line per option (v4.7.468: every boon taking it rules out, from either side of the pair across the whole catalogue -- red = held, yellow = also offered; `nothing` once contemplated, `unknown (not contemplated)` before), and a RECOMMEND line with the reason and what the pick locks out; a reroll hint when every option is weak and one is left. Never claims |
| `mnem capepick [on\|off\|at <s>\|reset <s>\|forget]` | The death cape's pick (2026-12-04; `ataxiaCape.command`, `mnemosyne/021_Death_Cape.lua`:763). On an open offer screen with a cape stack and no Death's Demise, the RECOMMEND is claimed through the BOON CLAIM alias `at` seconds (default 60) before the stack's reset, so the stack is not lost while the screen waits. `on`/`off` (default on; `off` kills the armed timer), `at <s>` the margin (0 to 3600), `reset <s>` the told reset time (default 180; a measured reset overrides it, and the command says so; a value out of range names its limit; a default is not written into the save until it is set), `forget` drops the measured samples. Bare: the stack, the seconds left, the reset and its source (told or measured, with the samples), the margin and the state of the pick. The boon screen prints `cape: +N% health, N s left` above the RECOMMEND. How the stack and the reset are measured, and every rule of the pick: [kb/items/talisman-deathcape.md](../../../kb/items/talisman-deathcape.md) |
| `mnem goals` | The combos this climb has started (v4.7.565; `M.reportGoals`): held/needed, the final boon, the boons still to get, and what the final boon does, nearest to its end first. A chain with a part that a held boon rules out comes last and says why. The advisor's summary prints on an offer screen only the ones with a missing part on that screen (v4.7.592, see [06-history.md](06-history.md)). Says so when nothing is started or no climb is tracked |
| `mnem combos [filter]` | Boon COMBO recipes (v4.7.328; the OFFER screen prints the same progress under each combo boon since v4.7.564): reward, its components (green = held this run), and progress, closest to done first. Learnt from the REWARD's own `Unlocked By` line; components we have never contemplated ride along with the offer chain, one per screen. Says so when no run is being tracked (progress comes from the run's claims, so nothing counts as held between runs), and flags a reward you hold but never learnt |
| `mnem boonweights` | The advisor's weights for your class: `M.BOON_WEIGHTS`, with `M.BOON_CLASS_WEIGHTS.<class>` merged over it |
| `mnem bands [on\|off\|trial]` | The advisor's order (v4.7.644): kind bands (`on`), today's score (`off`), or the live trial (`trial`, the shipped state: each wade draws one at its first boon screen, but only where the wade analysis runs; else today's order). Sets `ataxia.settings.mnemBandRank` (true / false / nil); bare = status. Design: [README.md](README.md), "The boon advisor's kind bands" |
| `mnem boondb [filter\|export\|import]` | All-time BOON catalogue -- its own file, filter matches name, effect text **or category** (`mnem boondb offence`; v4.7.327 -- each row shows its category and the header counts them, plus how many are not yet contemplated), entries annotated with parsed immunities/costs (v4.7.239); shows combo/contemplated counts, tags combo boons, and lists any description repaired at load (v4.7.322) |

### Auto-explorer (see [07-explorer.md](07-explorer.md))

| Command | Effect |
|---------|--------|
| `mnem explore` | `M.exploreToggle()` — start/stop the 4×4 auto-sweep |
| `mnem explore on` / `mnem explore off` | `M.exploreOn()` / `M.exploreOff()` — force state |
| `mnem explore status` | `M.exploreStatus()` — diagnostic (`inMnem`/denizens/moving/next step, plus a glance-recon line since v4.7.319) |
| `mnem explore why` | `M.exploreWhy()` — **why is the sweep not moving?** Per-exit refusal reasons, grid bounding box, nav-suspension state, the lava ledger with provenance (v4.7.259/262), and the glance state (v4.7.319) |
| `mnem explore glance [on\|off]` | Toggle GLANCE recon (look before stepping into a never-walked room; plans the lava pass-through door). Persisted as `ataxia.settings.reporting.glance`. `status` and `why` both print whether a glance is PENDING -- it holds the step and its send is echo-suppressed (v4.7.318/319) |
| `mnem swarm` | `M.swarm.status()` — swarm-tactics state/threshold/recon |
| `mnem swarm on` / `off` | Toggle multi-mob tactics (persisted, `swarm.enabled`) |
| `mnem swarm assess <n>` | Pull threshold (default 3) |
| `mnem swarm deep <ripple> <n>` / `deep off` | Depth-scaled threshold at/past a ripple |
| `mnem swarm icewall on\|off` / `kite on\|off` / `panic on\|off` / `escape on\|off` | Per-branch toggles (all branches LIVE) |
| `mnem swarm leap on\|off` | v4.7.568. `off` for a player with neither the LEAP skill (Survival) nor chitin greaves: each jump becomes a tumble, and no icewall is raised, because nothing could cross it |
| `mnem swarm fly on\|off` | v4.7.568. `off` for a player with no wings and no flying ring: no escape waits at critical health for a takeoff that the game refuses (`S._canFly`) |
| `mnem swarm panicat <hp%>` | Roll Hide panic threshold (default **35** since v4.7.218; also fires on the absolute `panicHp` floor, 3000, whichever is crossed first). Refused at any HP once a retreat has landed, except one retreat in the 6 s after recklessness is cured at critical health, or once per episode of hidden health at a critical estimate (v4.7.482, v4.7.506, 2026-12-04; see 07-explorer, "One retreat, then we fight") |
| `mnem swarm magikite [on\|off]` | The Magi kite (v4.7.530, default on): below `escapeat` a Magi casts (stormhammer at 3+ denizens, the staffcast at 1-2), steps out on the cast line (outdoors: flies, then lands after one sip and one eat, v4.7.531) and comes back until 85% and cured. Without an argument: its state and the last reason it did not start or stopped ([08-magi-kite.md](08-magi-kite.md)) |
| `mnem swarm hitrun [on\|off\|from <wade>\|hit <health>\|rate <pct>]` | Hit and run (2026-12-01; the room rate 2026-12-04): from wade `from` (30) a room where one attack took `hit` (4000) health, or at any wade a room whose denizens took `rate` % (30) of our maximum health in 6 s, is fought hit, step out, one heal, back in. `rate 0` turns the room rate off; `off` turns both rules off (the press below still works). Without a verb: the settings ([07-explorer.md](07-explorer.md), "Hit and run where the denizens hit hard", "The player's HIT AND RUN and the room rate") |
| `mnem swarm hitrun now` | 2026-12-04, the map's HIT AND RUN button: `S.hitRunToggle()`, this room hit and run whatever the bar, the wade and the rate say; again ends it; leaving the room or a new ripple ends it |
| `mnem out` (`mnem escape`) | 2026-12-04, the map's ESCAPE button: `S.playerOut()`. Attacks stop, the escape ladder takes us to the SAFE room, heal to 85% and cured, back in. Not limited by the one-retreat rule; again cancels ([07-explorer.md](07-explorer.md), "The SAFE room and the player's ESCAPE") |
| `mnem swarm escapeat <hp%>` | Low-HP escape threshold (default 35; at least 50 while our health is hidden, the file local `HIDDEN_ESCAPE_AT` in `mnemosyne/009`:511, 2026-12-04; at least 55 while we hold Echo of Nemuritoaure in the tower, the file local `NEMURITOAURE_ESCAPE_AT`, v4.7.662, capped 15 under the last stand's release when Last Word adds to it; neither changes the saved value). A ground escape is refused once a retreat has landed (v4.7.482); the outdoor hover is not |
| `mnem swarm recoverat <hp%>` | Recovery hover lands at this HP (default 95; also requires aff-free) |
| `mnem sense` | `M.swarm.sense()` — manual fullsense recon (Sleuth boon reveals all denizens; Bloodscent auto-recons every ripple entry unprompted — trigger 028 parses either source's `You sense <mob> (#id) at <room>.` rows into per-room counts) |

### Legend deck auto-draw

The state-keyed legend-deck layer lives in the basher (`basher/010_Mnemosyne_Legend_Deck.lua`, config table `ataxiaBasher.mnemLdeck`) and is driven from the attack build (`ataxiaBasher_mnemLdeck`, called out of `basher/001_Bashing_Functions.lua`); only its **operator surface** is here, since the layer only ever runs in the tower. The whole branch is guarded on that table existing — without it the command echoes `Legend deck layer not loaded.` and does nothing.

| Command | Effect |
|---------|--------|
| `mnem cards` | `ataxiaBasher_mnemLdeckStatus()` — ON/OFF and the three thresholds, then one row per card: charges left (`ldm.getCharges`), its minimum redraw interval, and for the affliction cards whether this class has a battlerage payoff at all (`-- stun, 25 rage`, `(payoff on cooldown)`, or `-- no stun payoff as <class>`) |
| `mnem cards on` / `mnem cards off` | `mnemLdeck.enabled` — the master switch (default on) |
| `mnem cards maran <hp%>` | HP at or below which the 5000hp room barrier is drawn (default `20`; accepted `5`–`90`) |
| `mnem cards seasone <hp%>` | HP at or below which `SEASONE FOR ELIXIR` (+10% health elixir) is drawn (default `35`; accepted `5`–`90`) |
| `mnem cards matic <n>` | Denizen count at or above which the guaranteed-crit card is drawn (default `3`; accepted `n >= 2`) |

Only the master switch and these three thresholds are tunable, because the remaining conditions are fixed by what the card *does*: Morimbuul is drawn while bound (the binding family is the table `ataxiaBasher.mnemLdeckBindings`, edited in code, not by command), and Covenant/Xylthus only when the class has a battlerage that reads the affliction *and* the rage to pay for it. All four setters persist via `ataxia_saveSettings(false)`.

Two departures from the `mnem` house style, both deliberate:

- **`cards` has no toggle form.** Unlike `on`/`off`/`quiet`/`map`/`explore` it does *not* go through `M._toggleState` — `on` and `off` are compared literally — so bare `mnem cards` prints the status block instead of flipping the switch. Status is the thing you actually want to read before spending a charge.
- **An unrecognised sub-word does not reach `M.help()`.** `cards` is a matched top-level command, and anything after it that isn't `on`/`off`/`maran`/`seasone`/`matic` falls into the same status branch as the bare form.

Card economy, the design constraint behind every gate above, is in [`docs/legend-deck.md`](../../../docs/legend-deck.md).

### Manual endpoint overrides

These call the Reporter API directly. The API functions guard only on `M._hasToken()` — **not** `_auto()`/`_inRun()` — so they work as a manual fallback and test tool even when auto-reporting is off (or when game wording drifts and a trigger stops firing). Payload shapes are in [02-reporting.md](02-reporting.md#reporter-api-002_reporter_apilua).

| Command | Dispatch | Endpoint |
|---------|----------|----------|
| `mnem start` | `M.startRun()` | `POST /run_start` |
| `mnem end` | `M.endRun()` | flush monsters + `POST /run_end` |
| `mnem check` | `M.runExists()` | `POST /run_exists` — resync with an in-progress run |
| `mnem pause` | `M.onRunPause()` | `POST /run_pause` + set the local resume flag (v4.7.298) |
| `mnem ripple <n>` | `M.setRipple(tonumber(arg))` | `POST /ripple_level` (guarded: only if `n > run.ripple`; whole numbers only since v4.7.322 -- `ripple` is an integer in the schema) |
| `mnem boss <name>` | `M.reportBoss(arg)` | `POST /boss` |
| `mnem monsters <text>` | `M.reportMonsters(arg)` | `POST /monsters` |
| `mnem death [killer]` | `M.reportDeath(arg)` | `POST /death` (killer defaults to `"unknown"`) |

### Notable behaviours

- **`ripple`/`boss`/`monsters` require an argument** — an empty arg prints a `Usage:` line instead of posting. `death` accepts an empty arg (falls through to the `"unknown"` default).
- **`debug` is session-only.** Unlike `token`/`on`/`off`/`contemplate`, the `debug` toggle does not call `ataxia_saveSettings`, so it resets on reload.
- **`on` and `check` both resync.** Enabling mid-run (`mnem on`) fires `runExists()` so an already-live server run is picked up without restarting it.

## `BOON CLAIM <name>` intercept

Alias `002_Boon_Claim.lua` (regex `^(?i)boon claim (.+)$`) is a passthrough intercept of the player's *own* command, **not** a `mnem` subcommand — so playing normally auto-reports boon choices:

```lua
send("boon claim " .. ataxia.mnemosyne.claimText(matches[2]))  -- the real game command
ataxia.mnemosyne.onBoonClaim(matches[2], arm)                  -- counts when the game says so
```

`M.claimText` sends the full name when the typed text is the beginning of exactly one option (`boon claim phys`), and else what was typed. A number stays a number: the advisor's list is numbered by score and the screen by order, and a claim is for good. `arm(name)` is the alias's own list of combat flags; a refused claim never runs it (v4.7.595). What the answers of the game do: [03-parsing-triggers.md](03-parsing-triggers.md#onboonclaimname-arm).

## `wadelog`

A command of its own (alias `mnemosyne/004_Wade_Log.lua`), not a `mnem` subcommand: `wadelog`, `wadelog report`, `wadelog advice`, `wadelog on`, `wadelog off`. See [10-wade-log.md](10-wade-log.md).

## Setup wizard entry point

`levi setup reporting` (in `misc_scripts/020_Setup_Wizard.lua`, `leviSetup.setupReporting`) is the guided front door to the same controls — token, auto on/off, and the `/health` test — for players who don't want to learn the raw `mnem` verbs.


---

## `mnem status` gained two rows (v4.7.278)

* **`Class/Race`** -- what would actually be sent with `/boons_offered`, showing `unread` in red
  when `gmcp.Char.Status` cannot be read. The fields have ridden that endpoint since v4.7.220, but a
  failed read OMITS the key rather than sending `"unknown"` (right for the data), which made a
  broken read indistinguishable from a working one. **A field that is correct and invisible is
  indistinguishable from one that is broken.**
* **`Lives`** -- `Remaining lives` from the WADE STATUS block, with `Wave progress` beside it. Shown
  in red at 1. It also echoes on CHANGE (never on every wade status: a number reprinted each ripple
  is a number nobody reads).
* **`Stilled:`** -- `Stilled time remaining` from the WADE STATUS block (trigger 116), e.g. `48 h left`; raw text plus "(not parsed)" for an unknown form. Not wired to any decision.

**Still misleading:** the `Contemplate:` row. The enrichment chain it once gated left the offer path
in v4.7.91 (its `M._contemplateNext` was removed in v4.7.322), so the setting no longer affects
offers.
