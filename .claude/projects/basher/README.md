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
| `basher/019_Card_Talisman_Rules.lua` | The card and talisman rules of the census (2026-12-07, `bash cards`): the clear-room tries (black diamond, jokers, Telar, Death's Call), the horn's rider, `lvmap` and its lock echo. Section "Card and talisman rules" below |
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
| 1 | Legend deck card (basher/010) | BALANCE, 2.6 s ANOTHER PLAYER | every pick is a user rule (Maran 20%, Seasone 35% unless `aconfig seasone` is off, Morimbuul bound, Matic crowd, Covenant/Xylthus) | the draw line (`legenddeck_cards/006`, `ldm.onDraw`) or the charge line (`/001`) | `PENDING_WINDOW` |
| 2 | Nicator card (`nicator` toggle) | BALANCE, as above | the user's toggle | the `nicatorlegend` defence | 4 s, then 30 s rest |
| 2a | Horn of the Hunt (basher/019; ON for the maintainer only) | not captured | a boss or a mob of the danger list while we lead a group: +5% group damage to its type, once an hour | none: sent ONCE as a direct `send` with balance and equilibrium up, the hour stamped at the send; the swing goes on in the same round | no replay (a queued entry would be wiped by the round's `addclearfull`) |
| -- | Class cure (3 afflictions) | the cure's | unchanged; the card no longer rides it | its use line | -- |
| 2b | Area card (`ataxiaBasher.ldeckRules`, genrunning/002, since 2026-12-07) | BALANCE, as above | the area rule's card for this room (Maran, Matic among mhun keepers), one at a time; a default of every install, so after the class cure, never at 0 charges, given up for the session after one silent hold (`docs/legend-deck.md`) | the card's draw line, charge line or refusal (`ataxiaTemp.mnemLdeckAt`), or our balance falls after the draw | 4 s; a silent hold ends the room's list; a new room drops it |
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

Not gated: pet orders (hyena maul, falcon rake), battlerage, the Two Handed SPEED (since 2026-12-07 the
last word of SLAUGHTER / CARVE / SPLINTER, `slaughter <t> speed`, no separate `battlefury focus`: these have no
limb word, like the game's example; it costs battlefury balance only), a BOOSTED distortion (no eq), the Psion's foresight and free shatter (no eq spent), the monk's
transmute (requires balance, does not spend it), the Pariah's swarm devour (its own 40 s cooldown), and
abilities that ARE the round (Tyranny, arc, bisect, the int monk's round, the Magi casts, the shield
breakers that replace the swing). Not gated because the cost is not recorded: Shin Phoenix (and it is
the full heal at 10% health), the Jester's slippery, the infuse in its two-command form, the monk's DRS.
Tests: `src_new/tests/test_class_riders_2026_12_01.lua`.

## Card and talisman rules (basher/019, 2026-12-07)

The facts of each item, and which rule uses it, are in `kb/items/cards.json`; this is how the code runs them.
`bash cards` (aliases `configs/040`) lists the rules; `ataxiaBasher.cardRules` holds the switches (nil = default: jokers ON;
diamond, horn and map echo ON only for the maintainer's character, `ataxia_isMaintainer`; the rest OFF), `ataxiaBasher.cardRuleAt` the saved stamps (horn, bugle, map, cracks used).

- **A try has no line to wait for.** No use line of the diamond, horn, bugle or map is captured. A try ends on its answer
  (a card's draw, charge or refusal line via basher/010 Confirm/Rejected, which stamps `ataxiaTemp.cardRejectedAt`; a new
  denizen whose name holds "elemental" for the diamond), on our balance or equilibrium falling after we saw it up, or on its bound (4 s; diamond 10 s).
  At the bound with our balance up nothing ran: that rule stops for the session, said once.
- **The clear room** (`ataxiaBasher_clearRoomHold`, called by `genrunning/004` tryAttack where no target is left, before
  `nextRoom`): one try at a time on `ataxiaTemp.cardIdle`, sent ONCE as `queue add freestand <cmd>` (it deletes nothing in
  the queue; nothing is attacked here, so no `addclearfull` follows), and the walk waits. Order: joker, Telar, diamond; the rider gate is asked only when one of them wants to go. A joker
  goes only after LDECK LIST showed it this session (`ataxiaTemp.ldeckListed`, set by `ldm.deckLine`); a joker draw with
  no answer line stops it for the session. In
  manual mode a try is sent but nothing waits (there is no walk). The diamond's elemental is `ataxiaTemp.diamondPrey` (never while another player is in the room);
  `search_targets` (genrunning/002) takes it before the target list.
- **The spawn first (v4.7.662, 2026-12-11).** Under a spawn-on-kill affix whose spawn has a room name (`spawnName` in
  `mnemosyne/017` `M.AFFIX_REGISTRY`: Dreambound and Dreamcursed, `manifested nightmare`), `search_targets` attacks the
  spawn (`M.spawnHere()`, the lowest id) before any normal denizen, even while the old normal target lives, explorer on
  or off. It keeps a spawn it already fights, and leaves a shield swap (`ataxiaTemp.retarget`) alone. Each switch is a
  `target` decision row and one `SPAWN FIRST -- ...` echo. Target order only: no killing blow is held. Why: each normal
  kill can make another nightmare ([kb](../../../kb/mechanics/mnemosyne-affixes.md), "The manifested nightmare").
- **The Death's Call** is asked at the end of the path (`ataxiaBasher_nextRoom`, path empty): "hold" while its try runs,
  then "rerun" (`ataxiaBasher_generatePath` and on), else the hunt ends as before. `ataxiaBasher_areaoff` clears the
  rerun and any clear-room try.
- **The horn** (table above, row 2a). "We lead" = the 811 line ("You are leading a group consisting of: ...") seen in
  the last 30 min (`ataxiaTemp.leadingAt`; the player types GROUP) AND a player from 810/811 in our room; a follower
  alone is not leading. Besides the round's rider gate, the horn asks the full `ataxia_escapeOwnsEq()` (dying fast, the
  player's escape waiting). The type is `cardRules.hornTypes[<name lower>]`.
- **The map** is never sent by a rule. `ataxia_mapEscapeEcho` rides `ataxia_lockBreakHeartbeat` (can(x)/003).
- **The tower layer outside the tower** (`basher/010`): `mnemLdeck.outside.<card>` switches Matic, Seasone, Xylthus and
  Covenant on outside Mnemosyne, in the same pick; outside, Matic counts only denizens of the area's target list and
  Xylthus's boss check reads `ataxiaBasher.bloodMaidenBosses`. Icosse is a tower row behind `mnemLdeck.icosse`.
- **The jokers in the tower** (the maintainer, 2026-12-07: "Turn the jokers on in the tower too"): when a tower row wants
  Matic or Icosse and that card is at 0, the pick asks `ataxiaBasher_towerJoker` (basher/019) and draws the joker in the
  same round (the row's pending replay; the joker keeps the row's gap on its own stamp). A joker draw counts as sent only
  when its rider round or free-queue send went (`ataxiaBasher_mnemLdeckSent`); a lapse before that drops it unstamped, so
  a shut rider gate does not stop the joker. Confirm, Lapse and Rejected of
  basher/010 report the end to `ataxiaBasher_towerJokerDone`. The clear-room joker rule stays out of the tower: manual
  mode ignores its hold.
- Test: `src_new/tests/test_card_talisman_rules_2026_12_07.lua`. Live checks: `docs/live-checks.md` rows 18-26.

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

## The bashing DIAGNOSE (2026-12-04)

Two senders ask DIAGNOSE while bashing, at two or more hidden afflictions (`ataxia.afflictions.unknown`, raised
by trigger 715 "You are confused as to the effects of the venom." through `confirmedUnknownAff`): the round
(`attackRound`, `basher/001`) and `confirmedUnknownAff` itself (`004_Aff_gains_losses`). Both ask one rule,
`ataxiaBasher_diagnoseAsk` (`basher/001`), in this order:

1. The queue rule `ataxiaBasher_queueOwnedWhy`: the escape owns the equilibrium, a stand or a shield is queued.
2. One DIAGNOSE per `ataxiaBasher_DIAG_GAP` (8 s), stamped on `ataxiaTemp.diagAskedAt` by either sender.
3. `ataxiaBasher_diagnoseWorth`: the answer can change a decision. Either the class cure (can(x)/003
   `ataxia_loadCureCommand`: it can be used now, fewer than `ataxia_loadCureMin()` (3) known afflictions a
   random cure can take, and known + hidden reach 3), or the lock (one or two of asthma, slickness and
   anorexia known: a hidden venom can raise `ataxia_lockStage`, which starts the lock retreat at PRE-LOCK and
   the lock break at soft lock).
4. The round only: not prone. Its `freestand` entry waits while we are down, and the round that stands us
   would be held behind it. 004's `free` entry does not wait for standing.

After either sends (`ataxiaBasher_diagnoseSent`, `basher/001`:1395, which stores the queue: `freestand` for the
round, `free` for 004), an ORDINARY round HOLDS until the answer, until a send deletes the DIAGNOSE, or until
`ataxiaBasher_DIAG_WAIT_MAX` (4 s). The answer is the game's full `Char.Afflictions.List`: `afflictionList`
rebuilds our afflictions (the hidden count goes) and calls `ataxiaBasher_diagnoseAnswered`. Every hold is a
`skip diagnose` (round) or `diagnose hold` (004) row with its reason; 004's sends are recorded too.

**What the wait holds (the review of 2026-12-04).** The hold is `ataxiaBasher_diagnoseRoundHold` (001:1465),
asked by `ataxiaBasher_assembleAttack` (001:2972) BELOW its rescues. Until then `attackRound` asked it first,
so a 4 s wait held the wand of reflection, the Maran barrier and the Magi reflection stand, and every pull:
the pull's arm gives up after 2.5 s (`PULL_ARM_TIMEOUT`, `mnemosyne/009`) and steps out with no hit. Now:

- The wand, Maran and the reflection stand go whatever the wait says.
- A round that carries a pull's hit (`S.pullHitPending`) is never held.
- The escapes are not rounds: the swarm sends them, and the wait never holds them.

**A send that deletes the DIAGNOSE ends the wait.** A deleted DIAGNOSE never answers, and the rounds waited
the whole 4 s for nothing. `ataxiaBasher_diagnoseLineDeletes` (001:1413) says whether a line deletes it:
`cq all`, `clearqueue all`, `queue addclearfull`, or `queue addclear <q>` of the DIAGNOSE's own queue (ADDCLEAR
empties only its own queue: `queue addclear eq ...` leaves it). Each sender in `basher/001` and `mnemosyne/009`
calls `ataxiaBasher_diagnoseNoteSent(line, who)` (001:1436) after its send, and the wait ends with the record
"the DIAGNOSE wait ends: <who> deleted the queued DIAGNOSE (<line>)". At death `ataxiaBasher_onDeath`
(`genrunning/001`) ends it too.

- In 001: the shield (flush and send), `ataxiaBasher_cqDiagnose`, trigger 348's `cq all`, the flee, the
  player flee, the wand, Maran, the Magi reflection cast, the bloodshield and rider rounds, the mindseye
  round, the class cure round and the class round.
- In 009 (through the file's `sendNoted`): the hit and run's way in, the tactical move, `S._queueMove`
  (its raw path, and its `ataxia_queueChain` path), the pull with no swing, the panic tumble, the Seclusion
  fling, the escape's hover, the compromised hover, the icewall melt and `S.reset`.

**Senders that do not note it.** A grep of `src_new/scripts` (2026-12-04) for `send(` lines with `cq all`,
`addclearfull`, `addclear freestand` or `clearqueue all` found 48. The 11 in 001 are noted. The other 37
are not: `ataxia/003` (6), `mnemosyne/018` (5), blademaster/005, bard/001 and algedonic/001 (3 each),
rw_2h, pariah, dwc, dwb_runie and `genrunning/001` (2 each), and one each in `mnemosyne/004`,
misc_scripts/020, mage/005, apostate/015, algedonic/003, `basher/013` and 010_Prompt_Running. Also not noted:
`ataxia_queueChain` (`ataxia/003`, `queue addclear free ...`), called from `mnemosyne/008` and 013, and
about 108 sending lines in 97 trigger, alias and key files. For these the 4 s bound ends the wait.
The one place that would cover them all is the send wrapper (misc_scripts/031).

**Why.** The Magi's decision logs of 2026-12-03 had 294 round DIAGNOSE picks, a median 3.46 s apart, and only
17 (6%) were followed by a class cure within 6 s. 190 came with equilibrium down, and 284 had a round with
`queue addclearfull` within 3 s (median 0.54 s), which deleted the queued DIAGNOSE before it could run. So
no answer came, the hidden count was never reset, and the round asked again 3 s later: of 205 picks within
15 s of the one before, the count rose in 110, stayed in 76 and fell in 19. In that day's death records, 22
of 37 picks had no `You are:` answer within 3.5 s. When one did run, the prompt's `??` went at the answer
(`wades/deaths/2026-12-03_194152.txt`, 19:40:37.254). Server-side curing also cures a hidden affliction
without naming it, so the count only goes up until an answer comes.

**Not in the rule, and why.** The recovery's wait (`mnemosyne/009` `S._blockingAffs` reads the hidden count)
runs only while the swarm recovers, and `S._diagnose` asks for itself then (every `S.RECOVER_DIAG` s). The
escapes (`S._legsOut`, `S._bound`, `S._armsOut`) read limb breaks, webs and binds, which come with their own
lines, or the game's refusal line. Trigger 348 (`ataxiaBasher_onConcentrateLine`), `ataxiaBasher_cqDiagnose`
(the fire elemental triggers) and `S._diagnose` keep their own rules. No class offense reads the round's
DIAGNOSE or its stamp (grep of `src_new/` for `sent_diagnose`, now gone, and `diagAskedAt`).

Tests: `src_new/tests/test_basher_diagnose_gate.lua` (with "the wait ends when a send deletes its
DIAGNOSE"); the shield and escape order in `src_new/tests/test_basher_diagnose_shield.lua`. The wand and
Maran through the real `ataxiaBasher_assembleAttack`, and the pull's hit, in
`src_new/tests/test_wade_map_escape_2026_12_04.lua` ("items 7, 8 and C").

## Alias round (stage A, flag off by default)

The plan, its consumer table and the game lines still owed: `docs/plans/alias-bash-round.md`. Stage A is built
and OFF: `ataxia.settings.bashDelivery[<class>]` is nil (raw) until `aconfig bashround alias` (alias
`configs/039_Bash_Round.lua`). With the flag nil or `raw`, every send is byte-identical to before
(`src_new/tests/test_bash_alias_round.lua`, "flag_off_byte_identical"). No fight has run it.

On the alias path the attack round (`ataxiaBasher_assembleAttack`, `basher/001`) goes through
`ataxiaBasher_bashRound` (`ataxia/003`, the last section): `setalias lvbash stand/<round>` only when the text
changed, and `queue add free lvbash` only when no entry of ours waits (`ataxiaTemp.bashSend.queued`). It is
queued again after the run line (trigger `clean-up/001` -> `ataxiaBasher_bashRan`, never inside the trigger),
after a line that empties the free queue (the send wrapper `misc_scripts/031` -> `ataxiaBasher_bashSendSeen`:
`cq`/`clearqueue`/`queue clear` all|free, any `queue addclearfull`, `queue addclear free <not lvbash>`), after
`[System]: Your queue is full.` (trigger `general/003`), and once per 1.5 s by the watchdog when balance and
equilibrium are up and no run line came. A hold writes the no-op body once and queues nothing
(`ataxiaBasher_bashIdle`): every hold return of `tryAttack`, and at its 0.3 s cooldown gate a hold already set, a cycle of `ataxiaBasher_attack`
that sent no attack round, and the shield (`ataxiaBasher_queueShield`). Not while a pull's hit waits: that round
armed the swarm hold and escape mode itself (`mnemosyne/009` `S._onPullSent`), and its step out goes after it as
`queue add free lvmove` (`S.decorate`). A round with `/ % {`, a move, a clearing queue line or over 138
characters goes raw for that round. The basher off and `aconfig bashround raw` write the no-op body, send
`clearqueue free` when our entry waits (a re-enable would queue a second one), and drop the state; `raw` on a class
that was on alias writes the no-op body with no state too (after a restart). A login drops the state (`login/001`).
`bound` and `daeggerimpale` stop a `free` entry, so the watchdog does not count that wait. Everything else that sends `addclearfull` or `cq all` (the class cure, riders, the bloodshield, the
reflection cast, the flee, the swarm, PvP) stays raw and is read by the wrapper. Records: the decision log,
system `bashround`.

Review fixes (`docs/reviews/rca-alias-bash-round-2026-12-07.md`):
- **A target change clears nothing** (`ataxiaBasher_bashTargetChanged`): riders in the body are held nearly every swing,
  so a `clearqueue all` there deleted a queued shield, prone stand, a pull's `lvmove`, a phial or a DIAGNOSE. The next
  rebuild rewrites the body. A piece the game refused and HELD still runs at the next recovery, at the old target
  (owed game line 9 of the plan). No requeue is called (it dispatched a swing from inside `search_targets` during a
  speedwalk tick, `genrunning/002:159-162`).
- **The run line says LVBASH**, so `ataxiaBasher_bashRan` reads the body that ran: `cast flood` or a body ending in
  `cast gust` calls `ataxiaBasher_onFloodCast` / `_onGustCast`, the same functions the Magi triggers
  (`magi_offense_tracking` 030, 036) call for a raw run line (cast clocks, the kite's one-AoE call).
- **The queued flag also drops** on the game's `Queued free commands cleared.` / `All queued commands cleared.`
  (trigger `clean-up/016` -> `ataxiaBasher_bashQueueCleared`: a `cq all` typed by hand bypasses the wrapper), and the
  watchdog runs from a 1.5 s `tempTimer` armed when `lvbash` is queued (`ataxiaTemp.bashSend.timer`; killed by the run
  line and each reset; when it fires and the entry is lost it calls `ataxiaBasher_requeueNow`). The game's reply to
  a clear of OURS must not reset a re-queued entry: the wrapper adds one to `bashSend.clearsOwed` for each clear the
  game answers, and that many `cleared` lines pass, however late (why-row "reply to our own clear, already re-queued");
  the next resets. Until the second review batch a 2 s window decided it.
- **Mode is per class, `bashSend` is global:** `bashOff`, `bashSendSeen` and the clear handler drop a leftover state
  when `ataxiaBasher_bashMode()` is not alias, and write the no-op body if the game's body is an attack. `aconfig
  bashround raw` on a class that was on alias passes `leaving = true` to `bashOff`. `aconfig bashround alias|raw`
  refuses before GMCP names the class.
- **The wade log** (`mnemosyne/020`) maps our alias on the send side too (`setalias lv<x> <body>` is its body), so an
  alias round gets its pick on the LVBASH run line. The second batch, with the limits that stay: the plan, "Review
  fixes, second batch" and "Known limits of stage A".
