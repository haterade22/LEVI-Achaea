# Basher / Autobashing System

## Overview

Automated PvE hunting system for Achaea. Handles target selection, auto-learning of area denizens (with own-denizen exclusion for pets/allies), attack dispatch, pathfinding, danger detection, flee-heal-return loops (with no-flee areas that shield instead), and 22+ class-specific attack implementations.

## Key Files

| File | Purpose |
|------|---------|
| `basher/001_Bashing_Functions.lua` | Attack dispatch, danger levels, flee/recovery, battlerage, emergencies |
| `basher/002_Class_Bashing.lua` | 22+ class-specific attack commands |
| `basher/003_Bash_Stats_Functions.lua` | Session kill/XP statistics |
| `basher/005_Falcon_Cooldowns.lua` | Knight pet cooldowns: Infernal hyena maul + Runewarden falcon rake (~30s each) |
| `basher/006_Pariah_Cooldown.lua` | Pariah swarm devour cooldown |
| `basher/007_Mob_Damage_DB.lua` | SQLite per-mob damage tracking |
| `basher/008_Denizen_State.lua` | Per-denizen combat state (`ataxiaTemp.denizenState[id]`) + `ataxiaBasher_BR_AFFS` battlerage-affliction model; PvP-inert. Fed by `denizen_attacks_misc_lines/011-020` (charm/recklessness/aeon/weakness/stun applied+ended), the `010` HP feed / `003` sync. Drives the `ataxiaBasher_blademasterBattlerage` rotation (in `001`). Stages 1-2 of the [basher overhaul](denizen-lines-catalog.md) |
| `basher/013_Mounts.lua` | Our mounts: learned by ID from the mounts listing and skipped as targets (never by name -- "a massive dire wolf" is also a real denizen); VAULT makes that mount active; the MOUNTED belief (`ataxiaTemp.mounted`) and the jump verb (`mountjump` vs `leap`), with both refusal recoveries (v4.7.335-351); the jump over a wall on our own walk, for trigger `766_Wall` (v4.7.558) |
| `basher/014_Dead_Breath.lua` | The necromancy boon riders: BELCH (Dead Breath) and SOULSTORM (Deathtempest), each its own round on any class (v4.7.336-343; rounds since v4.7.553) |
| `genrunning/001_Bashing_API.lua` | Path generation, death/PvP handlers, events; `onDeath` also forgets the mount belief (v4.7.351) |
| `genrunning/002_search_targets.lua` | Target selection, stormhammer, legend deck |
| `genrunning/003_Engaged_Disengage.lua` | Enable/disable handlers, auto-rotation |
| `genrunning/004_Autobashing_Functions.lua` | Attack gates, throttle, patterns loop, manual/areabash toggle; `ataxiaBasher_requeueNow` re-queues the round when the state it was built from changes (v4.7.352) |
| `010_Prompt_Running.lua` | Prompt dispatch (calls basher functions) |
| `update_stuff/002_ataxia_Room_Update.lua` | Room change handler, flee return detection, Mnemosyne no-flee flag clear |
| `update_stuff/003_ataxia_RoomContents_Update.lua` | Denizen list population, auto-learn (skips own denizens) |

All paths relative to `src_new/scripts/levi_ataxia/levi/ataxia/`.

**Decision log (v4.7.535).** `ataxiaBasher_attack` (`001:262`) opens a `basher` frame and records its holds; the Magi ladder (`002:2666`) and the reflection stand (`017:87`) record picks and skips. `why` / the "Why" tab: `.claude/projects/decision-log/README.md`.

## Rider rounds (v4.7.553)

**A rider is not free.** A balance swing needs equilibrium up and an equilibrium action needs balance
up, so a rider in front of the swing (or after it) costs its own time before the next swing
(`kb/mechanics/balance-and-queueing.md`, "An equilibrium rider is not free"). The basher's own riders
are therefore the round, ALONE: `queue addclearfull freestand <rider>` (one command, no `;`, so the
server holds it until balance and equilibrium are back). `ataxiaBasher_riderRound` (basher/001) sends
it; `ataxiaBasher_riderGate` refuses it while a flee runs, the attack gate is shut, we are prone (a
freestand entry would wait and nothing stands us) or an escape owns the equilibrium
(`ataxia_escapeOwnsEq`, v4.7.543: a pull's step out rides the next swing). Each rider replays its round
on every 0.3 s rebuild until its own line lands or its bound passes; then the swing round goes.

| Order | Rider | Cost | Why it is worth the swing it delays | Replay until | Bound |
|---|---|---|---|---|---|
| 1 | Legend deck card (basher/010) | BALANCE, 2.6 s ANOTHER PLAYER | every pick is a user rule (Maran 20%, Seasone 35%, Morimbuul bound, Matic crowd, Covenant/Xylthus) | `ldm.onDraw` | `PENDING_WINDOW` |
| 2 | Nicator card (`nicator` toggle) | BALANCE, as above | the user's toggle | the `nicatorlegend` defence | 4 s, then 30 s rest |
| -- | Class cure (3 afflictions) | the cure's | unchanged; the card no longer rides it | its use line | -- |
| 3 | Death Stare (`consider <t>`) | 3.00 s eq BASE, 2.55 s OURS | one non-boss denizen dies outright, once per ripple | the kill line (mnemosyne/086) | 4 s on that target |
| 4 | Belch (Dead Breath) | 4.00 s eq BASE, 3.40 s OURS | a room hit at 2+ denizens (the user's log: three dead in one belch) | the belch or foul line | 4 s, same room, crowd and mana still there |
| 5 | Soulstorm (Deathtempest) | eq "greatly reduced" against a denizen; size not captured | the user asked for it, once per soul: +10% damage on that soul | the profane line | 4 s on that target, rest to 6 s |
| 6 | Deepfreeze (Winter's Heart), Infernal only (2026-12-01) | 4.00 s eq BASE, 3.40 s OURS | a cold hit on every denizen at 2+ (`deepfreezeAt`) | our equilibrium falls after the send (no first-person line is captured) | 4 s, then a 6 s gap so the swing has the next recovery |

Gold handling still rides the swing round (its cost is not captured).

**Deepfreeze, the landing (2026-12-01).** `ataxiaBasher_deepfreezeRider` (basher/002) starts a cast only
with our equilibrium up (`gmcp.Char.Vitals.eq`, which `update_stuff/004` copies to `ataxia.vitals.eq`;
the dispatch rebuilds on every vitals change, `genrunning/004`), and the round is the cast alone, so the
first fall of the equilibrium after the send is the cast. A false landing (another action took the
equilibrium) costs one deepfreeze. A crowd under the line, a denizen shield or a move ends the replay.
Magi keeps deepfreeze as its own round pick (`ataxiaBasher_winterDeepfreeze`); the rider refuses Magi.

**The class riders** (inside basher/002) still go in front of, or behind, their class's swing, and each
comment names the wait it costs. **While an escape owns the equilibrium they stand down** (2026-12-01):
each asks `ataxiaBasher_classRiderHeld` (basher/001: the reason from `ataxia_escapeOwnsEq(true)`, or nil)
through the local `riderHeld` before its helper is called (helpers stamp their holds when they pick),
records a skip for each rider, and the swing goes alone with the pull's step out that rides it
(`swarm.decorate`). With no escape the rounds are unchanged. The gated sites (basher/002):

| Class | Rider(s) | Cost (source) |
|---|---|---|
| Alchemist | wrack behind the educe | 2.00 s balance (AB) |
| Apostate | deathaura | 3.50 s eq (AB) |
| Bard | the shield punctuate in front of the flick | 2.00 s eq (WIKI) |
| Blademaster | shin augment; shin storm | 4 s to activate (user); 4.00 s eq (AB) |
| Depthswalker | chrono blur; a PLAIN distortion (`dwDistortBoost` off) | eq (AB); eq (AB) |
| Infernal | deathaura and fury; quash (shielded rounds) | 3.50 s eq; 2.00 s eq (WIKI); 4.00 s eq (AB) |
| Jester | badjoke on an unshielded round | 3.00 s eq (AB) |
| Monk (Tekura, Shikudo) | Spirit Rend, Kai Choke, NUMB | 3.00 / 4.00 / 3.00 s eq (AB) |
| Priest | angel power behind the smite | 2.75 s eq (WIKI) |
| Psion | enact wrath, psi transcend, the emulation keepers, upheaval | 1.30 / 3.00 / eq / 2.30 s eq (AB) |
| Runewarden | uruz, fury, sowulu | 5.00 s balance, 2.00 s eq, 2.00 s balance (WIKI; the code's note calls the runes "free queue": UNCONFIRMED which is right) |
| Serpent | the Searing Light lightwall (the backstab round and the garrote round) | 4.00 s eq (AB) |

Not gated: pet orders (hyena maul, falcon rake), battlerage, `battlefury focus` (its own battlefury
balance), a BOOSTED distortion (no eq), the Psion's foresight and free shatter (no eq spent), the monk's
transmute (requires balance, does not spend it), the Pariah's swarm devour (its own 40 s cooldown), and
abilities that ARE the round (Tyranny, arc, bisect, the int monk's round, the Magi casts, the shield
breakers that replace the swing). Not gated because the cost is not recorded: Shin Phoenix (and it is
the full heal at 10% health), the Jester's slippery, the infuse in its two-command form, the monk's DRS.
Tests: `src_new/tests/test_class_riders_2026_12_01.lua`.

## Documentation

| Doc | Contents |
|-----|----------|
| [01-architecture.md](01-architecture.md) | State machine, dispatch chain, gate sequence |
| [02-configuration.md](02-configuration.md) | All settings, thresholds, safe rooms, target lists |
| [03-flee-heal-return.md](03-flee-heal-return.md) | Flee-heal-return loop, state vars, edge cases |
| [04-pathfinding.md](04-pathfinding.md) | Area bash, path generation, stuck detection |
| [05-safety-systems.md](05-safety-systems.md) | Danger levels, PvP detection, death handling, circuit breakers, the numbness debt, hidden health (the estimate while recklessness hides our health) |
| [00-reference-from-claude-md.md](00-reference-from-claude-md.md) | The basher, `bashStats` and mob damage sections of `CLAUDE.md` until 2026-11-13, moved verbatim (44 KB). Not yet reconciled with the files here: where they disagree, check the code |
| [battlerage-pve.md](battlerage-pve.md) | **Battlerage for PvE** — rage mechanics + global cooldown, all 10 denizen afflictions (what each does + tactical value, mitigation-first), how the rotation uses them, Blademaster's kit |
| [denizen-lines-catalog.md](denizen-lines-catalog.md) | Better-Blademaster-basher overhaul: our-attack / battlerage / denizen-affliction line catalog + BR spec; per-denizen state model; staged rollout |

## The "Denizen Attacks / Misc Lines" folder is gated (v4.7.425)

`triggers/.../denizen_attacks_misc_lines/` (001-026) ships with its folder **OFF**. `basher_engaged`
("basher enabled") turns it on and `basher_disengaged` turns it off. Because `ataxiaBasher.enabled`
is saved, a reload or reimport used to bring the basher back ON with the folder still OFF and no
event, so every line in it (denizen state 011-021, inhibit 023-024, thrall disruption 025, the
cleave splash 026, the clean-up gags) was dead while bashing. `ataxiaBasher_syncLineTriggers`
(`genrunning/003`) now runs from `ataxiaBasher_gmcpDispatch` on every vitals update while the
basher is on: it asks Mudlet `isActive(...)` (never a cached flag, which survives the reimport) at
most once per 2 s and re-enables the folder and "Gold Dropped". A new trigger added to this folder
fires only while the basher is on.
