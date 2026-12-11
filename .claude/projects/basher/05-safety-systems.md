# Safety Systems

## Danger Level Assessment

Function: `ataxiaBasher_dangerLevel()` in `basher/001_Bashing_Functions.lua`

Returns one of: `"attack"`, `"shield"`, `"flee"`, `"wait"`

### Decision Tree

```
1. bashFlee == true?                    → "wait"
2. hpp == 0?                            → "wait" (invalid state)
3. aeon, paralysis, or peace?           → "wait" (can't act)
3b. SHIELD-SAFE ROOM (v4.7.519, any area): a stand that replaced a
     retreat, or any stand in a shield-safe room → ataxiaBasher_lastStand
     ("shield"/"wait"); no stand, hpp ≤ fleePct or damage spike, and every
     denizen shield-safe → shield sent, "wait" (no disengage, no flee)
3c. MAGI REFLECTION STAND (basher/017, any area): a Magi, 1 denizen (max
     setting), health <= 50% or the rate alarm -> "attack"; the round is
     the reflection, or nothing while one stands, or one attack after a
     blow took it (with the Hot Springs boon the hold casts bloodboil:
     ../../classes/magi.md, "The Hot Springs heal"). One more blow too
     many (ataxiaBasher_blowMargin, 2026-11-30): the kite takes the room
     if it can, else RECAST, NO ATTACK. Yields (floor 15%, a lethal hit,
     no reflection rising) only to a path that can act (see "The
     reflection stand yields only to a path that can act" below)
     to the steps below. A greater elemental here (name `greater %a+
     elemental`, table REFLECT_PASSERS) means no stand and no hold, and a
     running stand ends: its attacks pass a reflection (UNCONFIRMED why). A denizen that attacks faster
     than every 1.17 s (half of our cast) means the same (v4.7.587, ataxiaBasher_magiReflectTooFast).
     See ../../classes/magi.md, "The reflection stand"
4. No-flee area (World Tree/Mnemosyne)?
     ├─ MAGI KITE (v4.7.530): a Magi in the tower below escapeAt
     │    → "attack" (the round is the kite's hit; its steps, and outdoors
     │    its fly and land (v4.7.531), hold the dispatcher by
     │    ataxiaTemp.magiKiteHold). See
     │    ../mnemosyne/08-magi-kite.md. The explorer is not needed
     │    (2026-11-30); a kite holding a queued move answers "wait".
     ├─ PANIC FIRST (2026-11-30): at the panic floor or dying fast, a ready
     │    Roll Hide / Terror shed tumbles now (S.panicFirst) → "wait"
     ├─ hpp ≤ fleePct OR damage spike OR dying fast within the swarm's
     │    dyingFastMemory (2026-11-30):
     │    ├─ swarm.disengage() worked → "wait"  (spend the round LEAVING THE ROOM)
     │    ├─ refused → a Magi kite with this danger as its cause (2026-11-30):
     │    │    started → "wait" (its first move is the way out); not → its
     │    │    reason joins "DANGER: cannot leave this room -- <why>; no kite: <why>"
     │    └─ refused (no route back)  → fall through: fighting in place is the answer
     ├─ LAST STAND (v4.7.486): critical + no retreat + no known
     │    shield-breaker or shield-pass here (a manifested nightmare is one
     │    by name, v4.7.662) → "shield", attacks held until 70%
     │    (85% and cured in a shield-safe room, v4.7.519)
     │    (ends early if hits pass the shield, v4.7.506, unless the shield
     │    blocked another denizen here in the last 10 s, v4.7.514)
     ├─ damage spike + can shield       → "shield" (one-cycle guard, keep attacking)
     └─ else                            → skip both flee checks below
5. hpp ≤ fleeThresholdPct (25%)?        → "flee"
6. Extreme damage rate detected?        → "flee"
7. hpp ≤ shieldThresholdPct (40%)?      → "shield" (if can shield)
8. Otherwise                            → "attack"
```

**Step 4's HP branch did not exist until v4.7.243.** `hpp <= fleePct` lived *only* in the
non-no-flee arm, so at 5% HP in Mnemosyne this function returned `"attack"` — which is how we
came to swing Valafar at 1024 HP of an ~18,700 pool. The area is what cannot be fled; the ROOM
can be left, and that is what the swarm ladder is for. A refusal falls through deliberately:
no validated route back means fighting in place is genuinely the best available answer, and
muting the basher there would be lethal.

**`canShield()` no longer gates the alarm**, only the shielding. It returns false whenever a
room denizen is on the area target list — i.e. every real tower fight — so gating the alarm on
it made the whole branch unreachable.

### The last stand (v4.7.486, rebuilt v4.7.490)

`ataxiaBasher_lastStand(hpp)` (`basher/001`:781) decides the round in step 4, after the disengage
(001:650-667). It returns `"shield"`, `"wait"` (build no round) or nil (no last stand). A new stand
starts when `ataxiaBasher_lastStandWanted(hpp)` (001:763, no side effects) is true.

From a death (2026-11-10, `kb/raw/live/mnemosyne-tashla-prey_2026-11-10.txt`): Prey
made both tash'la follow our one retreat, the retreat back was refused, and `canShield()` was
false, so from 28% to 15% health the only action was another attack. Sips and potash healed about
1,030 HP/s against about 2,000 in; the last round was 4,592 into 4,592 health. A shield stops the
2,000. A new stand starts when all of these hold:

- a no-flee area, `ataxiaBasher.lastStand ~= false` (`bash laststand on|off`), no Bravado, no Rimewrought, no Reckless Rage (v4.7.635);
- no shield up yet, and no cooldown (`ataxiaTemp.lastStandCoolUntil`, 10 s after a stand that gave up or whose shield broke);
- critical health: HP% at or below the swarm's `escapeAt` (35), or raw HP at or below its `panicHp`
  (3000) -- the two lines the escape ladder uses (`ataxiaBasher_lastStandCritical`, 001:733);
- no denizen in the room that breaks shields (`ataxiaBasher_breaksShields`): on the saved
  `ataxiaBasher.shieldBreakers`, or built in (`SHIELD_BREAKERS`: the firestorm elementals, v4.7.587). The reason is printed;
- the swarm cannot take us out: it is off, or `S._escapeRouteReady()` is false, and no recovery or
  tumble is under way;
- not prone on a bad leg (v4.7.521, `ataxiaBasher_proneNoShield`, 001:296): checked last, and its
  reason is printed ("NO SHIELD: no last stand -- prone on a bad leg: the stand is refused, so no
  shield."), because then no shield can go up (see "The shield needs us standing", below).

**It ignores `canShield()` on purpose.** That function assumes every target-list denizen breaks
shields; the last stand finds out. Trigger "Shield Broken By Denizen"
(`denizen_attacks_misc_lines/029`, `your magical shield` and `Your shield breaks into shimmering shards`) calls
`ataxiaBasher_onShieldLine` (001:906): a line that starts with the name of a denizen in the room
adds that name, lowercased, to the saved `ataxiaBasher.shieldBreakers`. Our own lines (`You...`),
rebounds and players are ignored. Samples: "A small brown lemming rips apart your magical shield
defence with its claws.", and since v4.7.587 two lines with the name inside them, read only when the line
also says that the shield broke: "Your shield breaks into shimmering shards as a scorching-hot gale blows
out of an unbound firestorm elemental." and "Spinning violently, an errant firestorm elemental crashes
into you, exploding your magical shield in a burst of translucent shards."
(`kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt`). A tash'la raze line is not yet known.

**The hold starts at the first send (v4.7.490).** From a death (2026-11-11, two errant frost
elementals, `kb/raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt`): v4.7.486 sent
`touch shield` at 24% and then, for the 3 s resend window, answered "no last stand". The danger
check fell through to `"attack"`, and every attack round sends `queue addclearfull`, which deleted
the queued shield. A bite the server already held also ran first. The stand printed, no shield went
up, and in the 5.4 s after it we bit twice and culled once; a 750 cold vapour at 750 HP killed us.
Two elementals hit 1,400-3,334 cold plus 950-1,070 blunt (the shadow line) a round. Now:

- From the first send until the stand ends, every round is `"shield"` or `"wait"`, never `"attack"`.
- A send clears the queue first: `ataxiaTemp.lastStandFlush` makes the shield branch of
  `ataxiaBasher_attack` (001:187-200) pass `flush` to `ataxiaBasher_queueShield` (001:307), which
  sends `cq all` before `queue addclear freestand touch shield`, and, when prone,
  `queue prepend eqbal stand` after both (v4.7.521). Not in lava, where `onLava`'s queued escape
  lives in the queue.
- While the shield is down: `"wait"` for `LAST_STAND_RESEND` (3 s) after each send, then send
  again. After `LAST_STAND_TRIES` (2) sends with no shield, the stand ends ("the shield did not go
  up after 2 tries") with the 10 s cooldown, and the basher attacks.
- While the shield is up: `"wait"`. In a no-flee area the attack loop also keeps the HP>=70 gate
  while `ataxiaBasher_lastStandHolding()` (001:794) is true (001:220).

`ataxiaBasher_lastStandHolding()` (001:794) ends the stand at `ataxiaBasher.lastStandRelease` (70%,
`bash laststand release <pct>`), after `LAST_STAND_MAX` (30 s), when a shield it SAW up is down
(broken; 10 s cooldown), or when hits pass the shield (below). Each end prints
`LAST STAND over (<why>) -- attacking.`. The state is `ataxiaTemp.lastStandAt`, `lastStandSentAt`,
`lastStandSends`, `lastStandUp`, `lastStandUpAt`, `lastStandPassHits`, `lastStandCoolUntil`,
`lastStandFlush`, and since v4.7.519 `lastStandSafe` and `lastStandSafeSaid`, never saved. In a
shield-safe room the release is not 70% ("Shield-safe denizens", below).

**A shield that rose does not always block (v4.7.506).** A manifested nightmare (Mnemosyne
denizen, 2026-11-20, `kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt`) landed 3413 psychic,
1001 cutting, three colds of 2755-2925 and the killing 1659 psychic with our shield up. The game
printed no shield-break line, so `ataxiaBasher_onShieldLine` learned nothing, the shield read "up"
to the end, and the stand held every attack waiting for 70% (about 1,390 HP/s in, about 920 healed;
`kb/mechanics/mnemosyne-affixes.md`, "The manifested nightmare"). The line that proves a shield
fails is a `Health lost:` line while it is up. Trigger 351 calls `ataxiaBasher_lastStandHit`
(001:968) for each one:

- Only a blockable type counts. `unblockable` and `raw` never do (a shield stops neither, from
  anyone). A hit within 0.5 s of first seeing the shield up does not count: it can share a packet
  with the shield line.
- The second counting hit ends the stand ("<type> hits pass the shield") with the 10 s cooldown
  and stores the room in `ataxiaTemp.shieldPassRoom`.
- **Unless the shield is still blocking someone (v4.7.514).** The shield is per denizen: in the oryx
  death (2026-11-24) the oryx's charge passed it while the rattlesnake "hurls itself against your
  shield in a futile attempt to harm you.", and ending the stand let the rattlesnake's trips land.
  Trigger `denizen_attacks_misc_lines/030` (`^(.+) hurls itself against your shield`) calls
  `ataxiaBasher_onShieldBlocked` (001:1038), which stamps `ataxiaTemp.lastStandBlockedAt`, the room
  and the denizen while a stand runs with the shield up. If that stamp is under 10 s old and in
  this room, the pass hits do not end the stand (001:1004): it prints "LAST STAND holds: ..." once.
  The cap, the release health and a broken shield still end it.
- `ataxiaBasher_shieldPassHere` (001:955) reads that room. While it holds, `lastStandWanted`
  (001:763) starts no stand and `ataxiaBasher_canShield` (`can(x)/002`:20) refuses every shield, so
  the spike and shield-threshold branches of `dangerLevel` stop shielding there too. The room is
  forgotten on a room change (a `gmcp.Room.Info` handler, with the read as a backstop) and when the
  basher is off. Session state, never saved.
- **Known by name (v4.7.662, 2026-12-11).** Learning the nightmare from two hits each time cost us again in
  ripple 48 (death record `2026-12-11_144044`): the stand held our attacks 14:39:02.9-09.7 with the
  nightmare at 62% and spent two `touch shield` (2.29 s of equilibrium each), then "LAST STAND over (cold
  hits pass the shield; no shield in this room)". `SHIELD_PASSERS` (`basher/001`, beside `SHIELD_BREAKERS`)
  names `manifested nightmare`; `ataxiaBasher_shieldPasserHere()` finds one in the room.
  `ataxiaBasher_shieldPassHere()` is TRUE while one is here (second value: its name), so every reader agrees
  from the start: `lastStandWanted` starts no stand and says why ("NO SHIELD: no last stand -- a manifested
  nightmare: its hits pass the shield."), `ataxiaBasher_canShield` refuses, the shield-safe stand and the
  swarm's bound see a shield-pass room. A stand that is running when one comes in (a kill made it)
  ends in `ataxiaBasher_lastStandHolding` with the 10 s cooldown, unless the shield blocked another denizen
  in this room in the last 10 s (`ataxiaBasher_shieldBlockedHere`, the v4.7.514 rule). Since the review of v4.7.662
  that block counts only while the blocked denizen (by `ataxiaBasher_mobKey`; any non-passer when the block
  line named none) is still in `ataxia.denizensHere`: the kill that made the nightmare is often that denizen's
  death. `ataxiaBasher_lastStandHit` reads the same function.

Tests: `test_basher_noflee.lua`, the shield-pass cases (their denizen is the oryx since v4.7.662);
`test_nightmare_2026_12_11.lua`, part 3.

**The shield needs us standing (v4.7.521).** Live probe, OURS, 2026-11-24
(`kb/raw/live/shield-touch-prone_2026-11-24.txt`): sitting, a `freestand` TOUCH SHIELD is held, a
`free` one is refused "You must be standing first.", and after "You stand up." the held entry runs
on the same tick. The prone handler (`ataxia/004_Aff_gains_losses.lua`, `aff == "prone"`) queues ONE
`queue prepend eqbal stand` when prone lands; the stand's `cq all` deleted it, so the shield waited
for a stand that never came, and after two tries the stand gave up at critical health. Now every
basher shield goes through `ataxiaBasher_queueShield(flush)` (001:307): an optional `cq all` (not in
lava), then `queue addclear freestand touch shield`, then, when `ataxia.afflictions.prone`, a
separate `queue prepend eqbal stand`. Two entries on purpose: a `;` chain is split by Mudlet, and a
shared `lv*` alias (`ataxia_queueChain`) can be rewritten by another press before the entry runs.
Its callers: the shield branch of `ataxiaBasher_attack` (the last stand and the spike guard), its
resend, `ataxiaBasher_safeStandBegin` (001:1277), `ataxiaBasher_executeFlee` (both shield sends,
001:1715) and `ataxiaBasher_checkPlayerFlee` (001:1829); the full phial lock
(`mnemosyne/004_Parsers.lua`, `M._phialLockResponse`) calls it only when prone.

Prone on a bad leg (any damaged, broken or mangled leg: the swarm's `S._oneLegOut`, or the same
three keys per side when the swarm is not loaded) the stand is refused, so the helper sends nothing
and returns the reason. Then: no new last stand starts (`lastStandWanted`, 001:775); a stand already
on whose shield is not up ENDS on its next round (001:872, no cooldown, so a stand may start again
once we are up) and `safeStandBegin` ends a shield-safe one and returns false, so the swarm's ladder
tumbles instead (the tumble needs no legs, v4.7.513). Holding would only keep the attacks and the
ladder parked behind a shield that cannot rise. A stand whose shield is already up keeps holding:
being knocked down does not drop the shield. The spike guard's one-cycle shield says why
("NO SHIELD: ...", throttled to 5 s) and falls through to the attack, as under Bravado. Tests:
`test_prone_shield.lua`.

**The prone shield holds the attack rounds (v4.7.524).** The two entries wait in the server queue
until we stand, and a `queue addclearfull` round removes both; a `queue addclear freestand` round
removes the shield and a `queue addclear eqbal` round the stand (HELP 4.6.1). The last stand alone
was safe (its rounds are `"shield"` or `"wait"`, never `"attack"`), but the other callers (the spike
guard, `executeFlee`, `checkPlayerFlee`, the phial lock, the self limb counter's auto-shield, which
fires in PvP) left the next attack press free to delete the shield. So when the helper queues the
stand, it starts `ataxia_proneShieldHoldStart` (`ataxia/003_Queueing_Related.lua`:592, state on
`ataxiaTemp.proneShieldHold`). The gate is the send wrapper (`misc_scripts/031_Traits.lua`:247,
`ataxia_proneShieldFilter`, 003:663), which every offence's line passes: it drops such a round and
says so ("SHIELD HOLD: ... held", once per 2 s). `ataxiaBasher_attack` also returns before the
attack (001:205), so the round's own bookkeeping records no send. It lets through our own two
entries, `cq all` / `clearqueue` (the flee, Maran and escape paths), `queue addclear free ...`, and a
move (a last word that is a direction, `leap`/`mountjump`/`tumble`/`jump`/`climb`/`swim`, or
`lvmove`), which ends the hold. The hold ends when the shield forms (trigger `022_SHIELDED`'s line,
or `ataxia.defences.shield`), on a bad leg while prone, 1.5 s after we stand with no shield (the held
entry runs on the tick of the stand, so a shield still missing then is gone), after 9 s, or with
`lua ataxia_proneShieldHoldEnd("manual")`; each end prints its reason. The 9 s: the stand waits for
a full balance (5.00 s is the longest common BASE balance in `kb/classes/abilities.json`), and a
re-sent shield then for a full shield equilibrium of ours (3.40 s); 5.0 + 3.4 = 8.4. A re-sent
shield does not stretch a running hold. Tests: `test_prone_shield_hold.lua`.

Open: whether tash'la raze a shield; what the hold does against a pool that heals the denizens
while we wait (Sanguine Restoration). Tests: `test_basher_noflee.lua`, "the last stand".

### Nothing spends the equilibrium while an escape waits (2026-11-30)

Two deaths of 2026-11-30 (`kb/raw/live/dyissan_swarm_death_2026-11-30.txt`,
`kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt`; the story and the swarm's rules:
`.claude/projects/mnemosyne/07-explorer.md`, "An escape waits for the equilibrium"). In both, a last
stand's `touch shield` was queued and never rose: a class-cure bloodboil (3.12 s OURS) and a
DIAGNOSE (0.78 s OURS) took the equilibrium it waited for, and a `cq all` (the panic tumble's, then
trigger 348's) deleted it.

**The one predicate** is `ataxia_escapeOwnsEq(activeOnly)` (`mnemosyne/009`:1873). Its kinds:
`escape`, `pull`, `tumble`, `retreat`, `stand` (a last-stand shield queued, not up), and, unless
`activeOnly`, `dying` (DYING FAST within `swarm.dyingFastMemory`, default 8 s) and `panic` (the panic
floor with the shed ready). It is false while a recovery hover is up, while the Magi kite runs, and
with the swarm off. Every equilibrium sender found, and how it is gated (2026-11-30):

| Sender | Gate |
|---|---|
| The basher's round (`attackRound`, 001:238): the class ladders, the in-round class cure, the reflection cast, wand/maran | `activeOnly`: held for `escape` (also by escape mode above it), `tumble`, `retreat`, and `stand` unless the round IS the stand's shield; a pull's own hit passes. For `dying` and `panic` the danger level acts instead (panic first, the disengage), so no round waits for an escape that never starts |
| The round's DIAGNOSE at two or more hidden afflictions (`attackRound`, 001:289; `queue addclear freestand diagnose`) | `ataxiaBasher_queueOwnedWhy` (001:1169): the full predicate and trigger 348's queue holds; skip `diagnose` with the reason, and the round goes on. It stands BELOW the shield arm and the prone-shield hold (2026-12-03, `docs/reviews/review-refresh-2026-12-03.md`): above them, on the first round of a last stand it went out instead of `touch shield`, the stand then waited its 3 s resend window with no shield queued, and its ADDCLEAR of the freestand queue replaces a queued `touch shield`. Test: `src_new/tests/test_basher_diagnose_shield.lua` |
| The class-cure heartbeat (`ataxia_loadCureHeartbeat`, `can(x)/003`:643) | Full predicate; a `cure hold` row when a cure was wanted. Each send now prints `[CURE] sent <cmd> (the prompt heartbeat, N afflictions).` and writes a `cure | sent <cmd>` row. It was the Dyissan bloodboil's sender |
| The pre-lock cure (`ataxia_lockBreak`) and the free-value cure (`ataxia_tryActiveCure`), via `ataxia_activeCureHeldForEscape` (`can(x)/003`:163) | Full predicate; a `lockbreak hold` row. **A complete lock (`ataxia_needLockBreak`) breaks anyway**: anorexia blocks the eaten paralysis cure, so without the break no escape can ever leave |
| The Hot Springs bloodboil (`ataxiaBasher_magiHotSpringsCast`, 001:3266): all five sites | Full predicate; refuses with "the escape owns the equilibrium: <reason>" |
| The swarm's DIAGNOSE (`S._diagnose`, 009:2613) and the recovery's confirming DIAGNOSE | Full predicate; "no DIAGNOSE yet: <reason>" |
| The DIAGNOSE for the second hidden affliction (`confirmedUnknownAff`, `004_Aff_gains_losses`; `queue add free diagnose`) | `ataxiaBasher_queueOwnedWhy` (the escape check, the prone-shield hold, a live stand, the queue holds; the old escape-only check when that function is missing); a `diagnose hold` row with the reason. **The sweep of 2026-11-30 missed it.** The vampire death of 2026-12-03: DYING FAST, this DIAGNOSE spent 0.52 s (OURS), and the game refused the escape 0.1 s later. The count stays, so the round's own DIAGNOSE asks when we are out |
| The bloodshield's own round (`ataxiaBasher_bloodshieldRound`, 001:2239; 0.78 s OURS, v4.7.550): the round's and the Magi stand's hold | `activeOnly`, every kind, a pull included (its step out rides the next hit); skip `bloodshield` with the reason. The hit and run's own shield, sent next door before its entry, is not gated: the entry is the owner |
| Trigger 348, "You are already concentrating on regaining equilibrium." (`ataxiaBasher_onConcentrateLine`, 001:1245) | `ataxiaBasher_queueOwnedWhy` (001:1169): the full predicate, or the prone-shield hold, a queued last-stand shield, the pull chain, the phial tree, a dissect, the kite's step or a compose: no `cq all` and no DIAGNOSE. Otherwise `cq all` + `diagnose` as before. A `concentrate` row and an echo either way |
| The greater fire elemental's scald and burn (triggers `unknown_checks/005_FIRE_SCALD`, `006_FIRE_ABLAZE`), via `ataxiaBasher_cqDiagnose` (001:1486) | `ataxiaBasher_queueOwnedWhy`: no `cq all` and no DIAGNOSE; a `diagnose hold` row and an echo throttled on the held reason (5 s), whichever line asked, printed after the trigger pass (a `tempTimer(0)`, v4.7.608: the gag Denizen Clean-up 2 deletes these lines). They sent the `diag` alias (`cq all;diagnose`) with no look at the queue (2026-12-03). One scald line is one `cq all` + DIAGNOSE, also in blackout (it was two). The scald's blackout tree keeps its `touch tree` and drops its `cq all` when the DIAGNOSE already sent one or a hold applies (the tree takes no equilibrium) |
| The lost auto-follow (`ataxia_autoFollowLost`, `update_stuff/001`:106): `diagnose` and `queue addclear freestand walkto <leader>` | `ataxiaBasher_queueOwnedWhy`: neither goes, and the echo names why, once for each hold (2026-12-03). A hold arms ONE retry timer (`ataxiaTemp.autoFollowRetryT`, `ataxia_AUTO_FOLLOW_RETRY` = 3 s; killed and armed again, never stacked) that asks again while the auto-follow is set, we do not follow, and the leader is not here; it ends when one of those ends, or after `ataxia_AUTO_FOLLOW_TRIES` (20, 60 s) with one echo that says it gave up (the next `gmcp.Room.Players` starts it again). Nothing in `src_new` sets `ataxiaTemp.autoFollow` (only a hand-typed `lua` line) |

**What `ataxiaBasher_queueOwnedWhy` holds on** (001:1169, second pass of the review, 2026-12-03):
- **The escape predicate**, and an ERROR in it holds too ("the escape check failed: ..."): it failed open in silence before.
  The error hold is BOUNDED (2026-12-04): after `ataxiaBasher_ESCAPE_ERROR_HOLD` (30 s) of errors in a row, one echo, and
  the senders go again, until the check answers. Before the bound has passed, a gap of more than
  `ataxiaBasher_ESCAPE_ERROR_GAP` (30 s, as long as the bound) between two errors starts a new run: one old error must
  not let a later one fail open at once. A shorter gap (5 s) let a fault with calls 6 s apart start a new run each
  time, and the hold had no end. Errors more than 30 s apart hold each call, and each sender echoes its hold. An escape in flight lasts seconds; a code fault
  errors on every call, and the hold had no end.
- **The prone-shield hold** (`ataxia_proneShieldHolding`, `ataxia/003`): prone, the SLC auto-shield or the spike guard queued
  freestand `stand` + `touch shield` with no last stand. A `cq all` deleted both, and the rounds then waited up to the hold's
  9 s prone with no shield. The call ends a hold that is over (its bound, the shield up, standing), with its reason.
- **A last stand only while it is LIVE** (`ataxiaBasher_lastStandLive`, 001:1156): the stand is
  younger than `LAST_STAND_MAX` (30 s; `SHIELD_SAFE.STAND_MAX`, 120 s, for a stand with `lastStandSafe` or in a room where `ataxiaBasher_standSafeHold` holds: the cap the round's `lastStandHolding` takes). Only
  `lastStandEnd` clears `ataxiaTemp.lastStandAt`, and it runs only in a basher round, so after a death or with the
  basher off the field stayed and held every DIAGNOSE that is not a round (the fire triggers, the auto-follow, 004's
  DIAGNOSE) and every move of the swarm. `S._standOwnsMove` (`mnemosyne/009`:1534) and `S._hitRunRefusal`, and with them the predicate's
  `stand` kind, read the same rule. The rule does not ask whether the autobasher is on: the bash key (F2) runs the round with
  it off, and that stand keeps its hold. A stale stand holds at most 30 s after the round that would have ended it.
  A death ends the stand (2026-12-04): `ataxiaBasher_onDeath` (`genrunning/001`) calls `ataxiaBasher_lastStandForget`,
  above its early return (the bash key's stands run with the autobasher off). No "attacking" echo; a decision row.
- **A standing queued shield** (2026-12-04): `ataxiaBasher_queueShield` stamps `ataxiaTemp.shieldQueuedAt`, and while the
  shield is not up the senders hold for `ataxiaBasher_SHIELD_QUEUED_HOLD` (4 s): "a shield is queued". The SLC auto-shield
  and the kill alarm queue a shield while we stand, with no stand and no prone hold, and the lost auto-follow's
  `queue addclear freestand walkto` (or any `cq all`) deleted it. The send wrapper (`misc_scripts/031_Traits.lua`) drops
  the stamp when a line that wipes the whole queue goes out (`queue addclearfull`, `cq all`, `clearqueue all`, not a
  `touch shield`): the shield is gone then, and the hold would protect nothing. `ataxia_roundTargetChanged`
  (`ataxia/003`) sends `clearqueue all` past the wrapper and drops the stamp itself.
- Then the queue holds of the round: the pull chain, the phial tree, a dissect, the kite's step, a compose.

The prone hold's echoes (start, end, held) go out on a `tempTimer(0)` (2026-12-04): trigger 348 deletes its own line,
and the hold can end inside that pass (`queueOwnedWhy` asks `ataxia_proneShieldHolding`), so the end echo went with the line.

Test: `src_new/tests/test_basher_diagnose_shield.lua` (the real `ataxia/003` and `mnemosyne/009` are loaded for the last two).

Not gated, on purpose: the last stand's own shield (it is the owner), the escape moves themselves,
the Seclusion fling (it is an escape), the tincture (a heal, no equilibrium), the wall melt (an
empty, idle room only). Not covered: the PvP keepers and defence keepers outside the basher.

**One owner at the panic.** The danger level asks `S.panicFirst` (001:774) before the disengage and
the last stand: a ready shed tumbles and the round waits, so no stand starts behind it. When a stand
did start, `S._standOwnsMove()` (009:759) refuses the panic and every swarm move until the shield is
up (each opens with `cq all`). The losing path sends nothing.

Tests: `src_new/tests/test_swarm_death_2026_11_30.lua`.

### The reflection stand yields only to a path that can act (2026-11-30)

The Tsol'dasi death (`kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt`; Leviticus, Magi, v4.7.541,
the explorer off). One mystic hit for 3,400-3,900 an attack (about 40% of our ~9,400, OURS) every
2.5-3 s. At 11:12:49.4 its blow fell on our reflection; the stand's rule "one attack, then another
reflection" spent 1.56 s on a staffcast, and the next puff (3,911) landed before the recast (2.34 s,
OURS). At 11:12:52.07 the stand's LETHAL check ENDED the stand, handing the room to "the flee, the
ladder or the kite". All three were off: the flee does not run in the tower, and the disengage and
the kite both refused with "the explorer is off". What was left was the attack: 11 staffcasts from
39% to 13%, then a last stand whose shield never rose.

The rule now (`basher/017`, the maintainer's decisions of 2026-11-30):

| Case | Before | Now |
|---|---|---|
| Reflection gone, `ataxiaBasher_blowMargin` says `exposed` or `lethal` (two blows, or one, kill) | one attack, then the recast | the kite takes the room if it can (`K.handOff`: it leaves now, no hit); else, `lethal` only, the flee (outside) or the swarm's retreat (it can act); else RECAST, NO ATTACK |
| Reflection up, no blow in 8 s (`REFLECT_HOLD_MAX`), with a margin | the attack anyway | still holding (said); the 30 s hit window or the heal ends it |
| Health at the heal line (80%) with a margin | stand over, normal bashing | the stand goes on (said) |
| Health at the floor (15%) | yield to whatever came next | yield to the kite, the flee, the swarm's retreat or the last stand when one can act; with none the stand holds ("nothing else can act") |
| No stand yet, a margin above 50% | no stand | a stand starts (or the kite leaves first) |
| No stand yet, LETHAL | "no stand: LETHAL" | the kite, then the flee or the swarm's retreat; with none, the stand starts |

Why two blows (`exposed`): an attack leaves the reflection down for its equilibrium and the recast
(1.56 s + 2.34 s, OURS) and the mystic struck every 2.5-3 s (OURS), so one blow lands unshielded and
the one after it must not kill. At 11:12:49.4 we had 5,437 against a 3,865 attack: one blow did not
kill, two did.

The tower's escape steps and what each needs: the disengage and the panic tumble need the explorer
(`S._enabled`); the last stand needs critical health, no shield-breaker and no open retreat
(`ataxiaBasher_lastStandWanted`); the kite needs swarm tactics, the basher and manual movement, not
the explorer (`K.movable`, `mnemosyne/018`). The kite's side of it, and the state table:
`.claude/projects/mnemosyne/08-magi-kite.md`, "The reflection and the kite". Lesson:
`.claude/AGENTS.md`, "A yield to a path that cannot act is an attack". Test:
`src_new/tests/test_tsoldasi_death_2026_11_30.lua`.

### Shield-safe denizens (v4.7.519)

The maintainer (2026-11-24): "there are some mobs who cannot break shields... this has to be tracked
so we know when to touch shield instead of running". The log
(`kb/raw/live/mnemosyne-shield-safe-mobs_2026-11-24.txt`, a Prey room): a savage boar and a fearsome
lion "hurls itself against your shield in a futile attempt to harm you." seven times in 6 s and did
nothing; the stand let go at 72% ("LAST STAND over (health back to 72%) -- attacking.") and the
attack dropped the shield. Code: `basher/001`, section "SHIELD-SAFE DENIZENS" (001:1050-1341).

**The record (saved).** `ataxiaBasher.shieldRecord[key] = { blocked = n, broke = n }`, saved with
`ataxiaBasher` (the `basher` row of `.claude/projects/persistence/README.md`). A missing table or
entry reads as zero, so the new key needs no migration. `key` is `ataxiaBasher_mobKey(name)`
(001:1076): lower case, trimmed, a final period and one leading `a `, `an ` or `the ` cut, so the
trigger's "A savage boar" and the room list's "a savage boar" are both `savage boar`.

- `blocked` +1 per line of trigger `denizen_attacks_misc_lines/030` (`^(.+) hurls itself against your
  shield`), stand or not: `ataxiaBasher_onShieldBlocked` (001:1038) calls `ataxiaBasher_noteShieldBlock`
  (001:1166) first. The line itself proves the shield up, so it does not ask `ataxia.defences.shield`.
  The trigger's folder runs only while the basher runs (genrunning/003), which is when the record is in
  scope; shield lines outside the basher are not recorded.
- `broke` +1 (`ataxiaBasher_noteShieldBroke`, 001:1179) for a shield-break line that starts with the
  denizen's name (trigger 029, `ataxiaBasher_onShieldLine`, which also still fills the old
  `ataxiaBasher.shieldBreakers`), or for a hit THROUGH the shield: trigger 351 calls
  `ataxiaBasher_shieldHit` (001:1250) on every `Health lost:` line while the basher runs. It counts when
  the shield is up, the type is blockable (not `unblockable` or `raw`), and the shield was first seen
  up at least 0.5 s earlier (`ataxiaTemp.shieldUpSeenAt`, stamped by every danger check through
  `ataxiaBasher_noteShieldState` (001:1193) and by the block line). `ataxiaBasher_shieldHitWho`
  (001:1230) lays it on a denizen: the nearest line above that is not a `Health lost:` line (read with
  `getLines`, 4 lines back) names exactly one hostile denizen of the room, by its whole key or by its
  last word of 4+ letters ("The nightmare convulses..."); or the room holds one hostile denizen.
  Anything else lays it on no one and returns the reason. **Never on every denizen in the room**: in
  the oryx death the rattlesnake was blocked while the oryx passed, and one wrong `broke` bars a
  denizen for good.
- **SHIELD-SAFE** (`ataxiaBasher_shieldSafe`, 001:1093): `blocked >= ataxiaBasher_SHIELD_SAFE.MIN_BLOCKED`
  (2), `broke <= MAX_BROKE` (0), and no `shieldBreakers` entry with the same key. A room is shield-safe
  (`ataxiaBasher_shieldSafeRoom`, 001:1131) when it holds at least one hostile denizen (own denizens
  left out, `ataxiaBasher_isOwnDenizen`), every one is shield-safe, and it is not the shield-pass room.
- `bash laststand` lists the record ("blocked/through", SAFE marked); `forget <name>` and `forget all`
  clear it along with the breaker list.

**The shield instead of the retreat.** `ataxiaBasher_safeStandBegin(hpp, cause)` (001:1277) starts a
stand that REPLACES a retreat (`ataxiaTemp.lastStandSafe = true`): it sends `cq all` (not in lava) and
`queue addclear freestand touch shield` itself (nothing if the shield is already up), and prints
`SHIELD-SAFE ROOM: <cause> -- <names> never got through the shield; shielding instead of leaving,
attacks held until <gate>.`. It refuses, with a reason, when: the basher is off; `bash laststand off`;
Bravado, Rimewrought or the Reckless Rage boon (v4.7.635); paralysis or aeon; the stand cooldown runs; the swarm is recovering, a tumble
is in flight or its escape owns the moment; or the room is not shield-safe. Two callers:

- the swarm's low-HP ladder, `S.onVitals` (`mnemosyne/009`:3099), before the bound wait, the Roll Hide
  panic and the retreat (`.claude/projects/mnemosyne/07-explorer.md`);
- the danger check, step 3b above: `ataxiaBasher_safeStand(hpp)` (001:1329, called at 001:633) where
  `dangerLevel` would disengage or flee (HP at `fleeThresholdPct`, or the damage watchdog), in every area.

On any refusal the old ladder and the old danger check run unchanged. The resend after 3 s and the
give-up after 2 sends are the last stand's (`ataxiaBasher_lastStand`).

**The release in a shield-safe room.** `ataxiaBasher_lastStandHolding` (001:813) asks
`ataxiaBasher_standSafeHold()` (001:1145): the room is shield-safe and no hit passed the shield in this
stand. While that holds, ANY last stand (also the old one that started because no retreat was left,
the log's case) does not end at 70%. It ends at the recovery gate (`ataxiaBasher_shieldSafeRecovered`,
001:1154: the swarm's bleed-free `S._fitToEscape()`, `returnAt` 85% and cured; without the swarm, `RECOVER_PCT`
85%), at `STAND_MAX` (120 s, not 30), or when the shield is seen down. It prints once "LAST STAND holds
past 70%: every denizen here is shield-safe (...) -- attacks held until 85% and cured.". When the room
stops being safe (an unknown or unsafe denizen comes in) the old rules apply at once: a stand that
replaced a retreat ends ("... -- back to the escape ladder") when the ladder can leave, else it becomes
an ordinary stand. A blockable hit through the shield in a stand that replaced a retreat ends it at
once, with the cooldown and the shield-pass room, when the ladder can leave (001:984).

Limits: a hit whose attack line names no room denizen, in a room of two or more, marks no one (the
stand still ends or loses its safe hold). The shield-up stamp is refreshed only by danger checks, block
lines and `Health lost:` lines, so a shield dropped and raised between two of them can count the first
hit after the rise against a denizen (the safe direction). Records are per name, not per area: two
denizens with one name share one record. Not tested in the game. Tests: `test_shield_safe.lua` (11),
`test_swarm_tactics.lua` ("asks for a shield-safe stand"), each part broken back.

### Extreme Damage Rate Detection (rewritten v4.7.243)

Function: `ataxiaBasher_isDamageRateExtreme()`.

The original test was `net HP delta over 5s >= maxhp * 0.6`. In the caves-beneath-Kuthalebak
death (~2,150 HP/s sustained against an ~18,700 pool) it could not fire, for three independent
reasons:

1. **Healing subtracted from its own samples.** The feed was `ataxia.vitals.oldhealth - hp` per
   prompt, so a prompt that took 2000 and sipped 1500 recorded 500 — and a net-positive prompt
   recorded nothing at all. The harder we cured, the safer we looked.
2. **The bar was an absolute fraction of a large pool** — 11,220 damage inside five seconds.
3. **It was only ever evaluated inside `ataxiaBasher_attack`, below the three holds**, so it fell
   silent precisely while an escape was in flight.

| Piece | Now |
|---|---|
| Feed | `bashStats_recordIncoming` → `ataxiaBasher_recordIncoming` (trigger `351_Health_Lost_By_Type`) — the damage **before** healing |
| Old feed | kept as a floor in its own window (`ataxiaBasher_dmgSamples`), since the type line does not exist everywhere |
| Combination | `ataxiaBasher_incomingRate()` takes whichever window reports MORE, divided by the elapsed span **clamped UP to `ataxiaBasher_dmgMinSpan` (3s)** |
| Test | time to death: `hp / rate <= ataxiaBasher.dangerTTL` (default **6s**) |
| Legacy test | kept as an OR, so this can only be *more* sensitive than before |
| Also called from | `S.onVitals` (`mnemosyne/009`), which runs every prompt and reads no holds |

`ataxiaBasher_secondsToLive()` exposes the projection for display/diagnostics.

**A burst is not a rate (v4.7.253).** v4.7.243 clamped that divisor to a *minimum* of one
second, so a fight three seconds old would read at its true rate rather than three fifths of
it. Correct for sustained damage, badly wrong for a burst: blows landing together were divided
by the 1s floor and reported as several times the sustained rate — and in a crowded room every
round looks like that. Worked against a live round (925 magical + 1384 cold at the same
instant, 13,678 HP):

| Divisor | Rate | Time to live | Result |
|---|---|---|---|
| 1s (old) | 2,309 HP/s | 5.9s | **trips** |
| 3s (new) | 770 HP/s | 17.8s | quiet |

The alarm had become one that fired on essentially every prompt at 60–83% HP, with the escape
ladder thrashing between rooms and, in one log, abandoning a fight we were winning. Clamping
the divisor **up** to a real measurement window damps a burst to its honest contribution while
leaving genuinely sustained damage untouched — its samples really do span the window, so
2,150 HP/s still reports 2,150 HP/s and still trips.

**Both alarms are throttled (v4.7.253).** `DYING FAST` sat *above* the emergency cooldown in
`S.onVitals`, so it printed whenever the condition held rather than when we acted — dozens of
duplicate lines per fight. It now prints only after the cooldown gate passes and only when the
*rate* (not the HP threshold) triggered the escape. The no-flee `DANGER: … fighting on` echo is
(since v4.7.514) "both arms out -- the weapon attack is refused" instead while `ataxiaBasher_weaponRefused()`
holds, and it is throttled to 5s, because it is evaluated on the attack path and otherwise printed every round
of a fight we had already decided to stand and fight. **An alarm nobody can read past is not an
alarm.**

Time-to-death is the only figure that means the same thing at every pool size: against 2,150 HP/s
it trips at ~12,000 HP — roughly eleven thousand HP earlier than we died — and it does not need
retuning when the pool changes.

### No-Flee Areas

Function: `ataxiaBasher_isNoFleeArea(area)` in `basher/001_Bashing_Functions.lua`

Some areas cannot be fled — there is nowhere to `goto`. In these areas the danger
level **never returns `"flee"`**: an extreme-damage spike or low HP shields instead,
and the attack loop keeps swinging through the shield (the HP≥70 re-attack gate in
`ataxiaBasher_attack()` is dropped for no-flee areas, so it guards reactively rather
than pausing). **Except during a last stand (v4.7.486)**, which keeps the gate until health is
back; see "The last stand" above.

**Swarm-retreat is NOT flee.** The Mnemosyne swarm tactics (`mnemosyne/009_Swarm_Tactics.lua`)
deliberately step one room back from a 3+-mob room to funnel followers — a TACTIC, executed
via the explorer's tactical-move machinery (`M._tacticalArm`), never via `executeFlee`.
`dangerLevel()` is untouched: it still never returns `"flee"` in a no-flee area, the shield
ladder still applies, and none of the flee state (`bashFlee`/`fleeOriginRoom`/`fleeReturning`)
is used. The tactic's own gate is `ataxiaTemp.swarmHold` (attack-dispatch hold while a pull
chain is queued), with its own timeout and reload-safety clears.

**At low HP the swarm module also supersedes shield-in-place** (v4.7.114+): at
`swarm.escapeAt`% (default 35, HP-gated only) it flies to hover outdoors / retreats one room
indoors instead of shielding — `touch shield` needs a working arm, which is exactly what a
chip-down death takes first. The shield ladder remains the fallback when no escape route
exists, and SLC's both-arms-broken flee is inert inside the tower (fixed-direction blind
runs; the swarm module owns tower escapes).

| Area | Detection |
|------|-----------|
| the Fathomless Expanse of the World Tree | exact `gmcp.Room.Info.area` match |
| Mnemosyne (tower-climb mod) | `ataxiaBasher.inMnemosyne` flag |

**Mnemosyne detection.** Mnemosyne is an unmapped instance — `gmcp.Room.Info.area`
is `""`, so it cannot be matched from GMCP. Instead the `351_Mnemosyne_Survey`
trigger sets `ataxiaBasher.inMnemosyne = true`, and so does each other line that only the tower prints
(`ataxiaBasher_mnemHere`). Inside the tower `area` is `""`, so the flag persists across floors.

**A room with an area is a question, not an answer.** Dementia shows real areas inside the tower. So `ataxia_Room_Update()` only asks:
`ataxiaBasher_mnemLeftMaybe` sends SURVEY, which tells the truth also when we are demented. The flag goes off when SURVEY names another place
(trigger 352), when the wade ends (`onRunEnd`), or when SURVEY stays silent in THREE windows of 2 s. A window with a stun at its start or its end
does not count. Until v4.7.564 one silent window was enough. On 2026-12-03 a SURVEY that fell into a stun had no answer, and our
code "left" the tower in the middle of a fight: the PvP curing set, no target list, no attack for 45 s, and the death that ended the
wade (`kb/raw/live/survey_silence_death_2026-12-03.txt`). Tests: `test_basher_noflee.lua`, "Mnemosyne presence verification".

**Mitigation-first battlerage supports the no-flee climb.** Since Mnemosyne can't be
fled, hit-prevention matters more than kill speed. When `inMnemosyne` is set, the
Blademaster battlerage rotation reprioritises to fire Daze (→ Stun, mob does nothing
4s) above its damage abilities, reducing incoming damage during the shield-and-swing
survival loop. See [battlerage-pve.md](battlerage-pve.md).

## Flee Execution

Function: `ataxiaBasher_executeFlee()` in `basher/001_Bashing_Functions.lua`

1. Set `bashFlee=true`, `paused=true`
2. Save `fleeOriginRoom` (current room)
3. Start circuit breaker timer (20s)
4. Clear command queue (`cq all`)
5. Check movement-blocking afflictions (paralysis, entangled, webbed, impaled, transfixation, stun)
   - If blocked: shield and wait for cures (through `ataxiaBasher_queueShield`, so a prone body is
     stood first; v4.7.521. TOUCH SHIELD is not usable entangled or paralysed, ABADMIN #1476, so a
     queued shield waits for the cure where a plain send was refused)
   - If mobile: navigate to safe room
6. Navigation priority:
   - Area-specific safe room (`ataxiaBasher.safeRooms[area]`)
   - Previous room (`mmp.previousroom`)
   - Random exit direction
   - Shield if no exit available (the same helper)

## Stun (`ataxiaBasher_stunStart` / `ataxiaBasher_stunEnd`, v4.7.219)

`ataxia.afflictions.stun` gates the affliction check in `ataxiaBasher_tryAttack`, and trigger
723 dispatches straight off `You are no longer stunned.` -- the dispatch was never the slow
part. Two things around it were:

1. **The re-queue cooldown outlived the stun.** `ataxiaBasher_atk` (0.3s) is armed by the last
   dispatch BEFORE the stun latched, and its clearing `tempTimer` runs through the whole stun
   while `affed("stun")` blocks every `tryAttack`, so nothing consumes it. 723's direct call
   ignores the flag, but the follow-up prompt dispatch does not -- a refused or wiped first
   round sat out a window armed for an unrelated reason. `stunEnd` now drops it and kills its
   timer, so that timer cannot fire later and clobber a fresh one.

2. **The flag had one way out and no failsafe.** Two of trigger 722's three patterns are
   Vertani-soldier-specific, so in practice the setter is the REFUSAL line ("You are too
   stunned to be able to do anything") -- which fires for ANY stun source, because it only
   appears when we tried to act. Exactly one line cleared it. Miss that line (different
   wording, split line, lost packet) and the flag latched TRUE and the basher was blocked until
   the next stun happened to print it: a STALL, indistinguishable from lag at the keyboard. The
   flag now self-expires after `ataxiaBasher_STUN_FAILSAFE` (5s) and dispatches on the way out,
   so the worst case is five seconds instead of forever.

**Not done, and why:** pre-queuing during the stun would beat the client round-trip, but the
refusal line exists and is GAGGED in `011_GAG2`, which means queued commands are attempted and
burned mid-stun rather than held. Re-queuing to compensate would re-run the whole round
assembly each time, spending battlerage charges, deck picks and cooldown stamps on rounds that
get refused -- the class of bug `ataxiaBasher_brCommit` exists to prevent. Needs the server's
queue-during-stun behaviour confirmed first.

## PvE Auto-Parry (v4.7.222)

From a Duke Semiro log: over ~20 swings, **two parries landed**. Three separate defects.

1. **Following the LAST hit is the wrong rule** against a mob that spreads. Semiro interleaves
   right leg, torso and head, so focus-follow parked the cover on the limb he had just finished
   with -- permanently one swing behind, actively anti-correlated with an alternating attacker.
   `selfLimbDamage.hitHistory` (rolling 6) already existed and **nothing in the PvE path read
   it**. `ataxia_bashingParryFocus()` now takes the MOST-hit limb, ties broken toward the more
   recent so a genuine focus-switch is still followed rather than outvoted by history.
2. **The broken-limb filter excluded exactly the limb worth covering.** Skipping a limb because
   it is already broken is backwards in PvE: re-hits are how `rl1` becomes `Rl2`, and how BOTH
   legs break -- the state that refuses our own attacks outright. The predictive `fixed` path
   (005) had always parked on broken limbs deliberately; focus-follow now matches.
3. **A 3-second lockout on a mob swinging every 2 seconds.** `parryAttempted` exists to cover
   the round-trip until the server confirms (~100-300ms). Trigger 757 -- the confirm, gagged for
   display but still firing -- now frees it on landing; the timer is the fallback only, cut
   3 -> 1.5s, tracked and killed on re-arm so a stale timer cannot clear a newer guard.

**The trap this created:** a PARRIED swing emits no `dealt N% damage` perceive line, so it never
reaches `ataxia_raiseLimbDamage`. Counting only unparried hits would under-represent exactly the
limb the parry is succeeding on -- the parry would sabotage itself. `ataxia_recordSelfHit` is
shared and `ataxia_parrySuccess` feeds it.

*General shape: when you start scoring an event stream, check which events the SUCCESS case
removes from the stream.*

## Circuit Breaker

Function: `ataxiaBasher_startFleeTimer()` — 20-second timeout (configurable via `ataxiaBasher.fleeTimeout`).

If flee state persists after timeout, calls `ataxiaBasher_areaoff()` to fully disable the basher as a safety measure, preventing zombie bashing loops.

## PvP Detection

Function: `ataxiaBasher_onAttacked()` in `genrunning/001_Bashing_API.lua`

Triggered by `"attacker class detected"` event:
1. Immediately disables basher
2. Clears all queues and flee state
3. Navigates to our own city (`expandAlias("goto " .. ataxia_homeCity())`, from `gmcp.Char.Status.city`; v4.7.568, it was
   Mhaldor for everybody). A character with no city stays and is told so. The rule "a citizen in the room is no reason to
   leave" reads the same city

### Player Flee (Per-Area)

Function: `ataxiaBasher_checkPlayerFlee()` in `basher/001_Bashing_Functions.lua`

- Configured via `ataxiaBasher.fleeFromPlayers[area]` — list of player names
- When hostile player detected: calls `areaoff()`, shields, alerts

## Death Handling

Function: `ataxiaBasher_onDeath()` in `genrunning/001_Bashing_API.lua`

Triggered by `"player death"` event:
1. Save death area (before respawn changes it)
2. Disable basher, clear all modes
3. Kill ALL timers (flee, return, stuck, attack)
4. Pause mapper
5. Raise `"basher disabled"` event
6. After 2s: unpause mapper, navigate to safe room

## Room Skip (scanRoom)

Function: `ataxiaBasher_scanRoom()` in `genrunning/001_Bashing_API.lua`

Sets `ataxiaBasher_skipRoom = true` when:
- Mob in `ataxiaBasher.mobIgnore` is present
- Dangerous mob count exceeds `ataxiaBasher.dangerCount`
- Non-ignored player present (except Mhaldor)

## Own Denizens (pets/allies — never targeted, room NOT skipped)

Function: `ataxiaBasher_isOwnDenizen(name)` in `basher/001_Bashing_Functions.lua`

`ataxiaBasher.ownDenizens` is a list of **case-insensitive substring keywords** for
denizens that belong to you (falcons, Baalzadeen, summons). Unlike `mobIgnore`, a
match does **not** skip the room — the basher keeps killing everything else while
your pet stands there. Matches are excluded from:

- auto-learn (`update_stuff/003_ataxia_RoomContents_Update.lua`)
- slain auto-add (`triggers/.../340_Slain.lua`)
- target selection (`search_targets()` and `shieldedTarget()` in `genrunning/002_search_targets.lua`)
- the `bash add` manual candidate list

Seeded with `{"falcon", "baalzadeen", "ashbeast", "hyena", "homunculus"}`
(`002_Check_For_Any_Missing_Variables.lua:159`; the backfill at :186 adds all five, so
existing saves get them too). Managed via `bash mine` (see configuration doc); adding a
keyword also purges already-learned matches from every target list via
`ataxiaBasher_purgeOwnFromTargets()`.

### The substring match cuts both ways — `notOwnDenizens` (v4.7.169)

Substring matching is what lets one keyword cover a whole family of pet names without
enumerating the variants, and it is also why a **real, killable denizen** whose name merely
contains a pet's word is silently shielded. `a slope-backed hyena` is exactly that: a genuine
mob, protected by the `hyena` keyword seeded for the Infernal pet, and
`ataxiaBasher_purgeOwnFromTargets()` additionally **deleted it from the learned target list
across every area**.

Outside the tower that costs xp. Inside Mnemosyne it stalls the run, because the whole tower
stack agrees with the mistake: the explorer filters own denizens through the same predicate
in both of its room readings (`M._roomHasDenizens`, `mnemosyne/008_Explorer.lua:142`, and
`M._denizenCount`, `008:108`), so a shielded mob is invisible to the sweep as well as
unpickable by `search_targets`. The room reads *clear* while a live denizen stands in it: the
explorer moves on, no boon screen arrives (a ripple ends only when its denizens are dead —
`M.onBoonScreen`, `008:684`), and the grid-swept boss/straggler patrol burns its
`MAX_PATROL_LOOPS` (3, `008:55`) hunting something it cannot see before giving up with
"no boss / straggler found after patrolling; stopping" (`008:532`). The 30s stall watchdog
(`008:52`) does not catch it either: it is re-armed on every progress event and the patrol
keeps arriving in rooms, so it never trips — and when the patrol gives up, `_exploreStop`
kills it outright (`008:643`). Nothing errors and nothing warns; the run simply ends on a
ripple that was never cleared.

`ataxiaBasher.notOwnDenizens` is the exemption list and it **wins**: it is scanned first in
`ataxiaBasher_isOwnDenizen` (`basher/001_Bashing_Functions.lua:859-882`), so the pet
("a daemonic hyena") stays protected while the mob is targetable again. Seeded by backfill
rather than as a default (existing saves already carry the bare keyword), and managed with
`bash notmine [add|rem] <name>`. Narrowing the seeded keyword to `daemonic hyena` was
considered and rejected: it only helps fresh installs, and does nothing for the next
collision. **When adding a pet keyword, prefer the most specific form that still covers the
variants, and expect collisions — the exemption list is the general answer.**

## Attack Gate Afflictions

The basher blocks attacks when any of these afflictions are active:
paralysis, aeon, peace, transfixation, webbed, impaled, constricted, deepsleep, entangled, unconsciousness, snared

## Emergency Systems

### Wand of Reflection
- Threshold: `ataxia.wandReflectionThreshold` (default 10% HP)
- Recovery: `ataxia.wandReflectionRecovery` (default 70% HP)
- Command: `point [wandId] at me`
- Cooldown: 1 hour

- Separate from the Magi spell CAST REFLECTION: the Magi reflection stand (basher/017) is in step 3c
  of the decision tree and in `.claude/classes/magi.md`, "The reflection stand"

### Maran Barrier (Legend Deck)
- Threshold: `ataxia.maranThreshold` (default 25% HP)
- Asks for NO charge count (v4.7.591). It read a table that an old script filled with a fixed number at each login, so the test always
  passed. The live count of the deck manager is not safe here: it stood at 0 and nothing raises it when a charge comes back.
  So an empty card costs one refused command per 65 s, under 25% health
- Command: `ldeck draw maran`
- Cooldown: 65 seconds (the barrier lasts 60)
- **Stands down in Mnemosyne** (v4.7.165, `basher/001_Bashing_Functions.lua:1175-1180`): when
  `inMnemosyne` and `mnemLdeck.enabled`, the tower card layer owns Maran along with five
  other cards. This path `return`s and forfeits the whole attack cycle, the card layer rides
  the assembled round instead — running both would double-draw a 2-charge card.

### Blood Maiden Cloak (model corrected v4.7.167; the big blow, 2026-12-01; its own round, v4.7.550)
- On/off: `bmc` (`ataxiaBasher.bloodMaiden`). A talisman, so any class.
- **It costs equilibrium: 0.78 s OURS** (`kb/defences/README.md`, "Bloodshield"; raw
  `kb/raw/live/bloodshield_eq_2026-12-01.txt`). A command after it in the same send waits for that
  equilibrium (a balance attack and a move too, from the captures cited there). Before v4.7.550 it rode
  FIRST in the round, the Magi reflection cast and the hit and run's alias, so each of those was refused
  and held 0.78 s behind it, or wiped with the held command by the next rebuild.
- **The rule: the bloodshield goes alone, never in front of a command.** Three senders:
  - **The basher's round** (`ataxiaBasher_bloodshieldRound`, `basher/001`:2239): when it is wanted the
    round is `queue addclearfull freestand activate bloodshield` and nothing else (the decision log's
    pick `bloodshield`); the next round's attack waits for the equilibrium. The gold, card and other
    riders go with that next round. Not while the attack gate is closed (bound: the queue could not run
    it) and not while an escape owns the equilibrium (`ataxia_escapeOwnsEq(true)`: a pull's hit carries
    its step out and must not wait behind the shield, v4.7.543); then the round goes as before and says
    why (skip `bloodshield`).
  - **The Magi reflection stand's hold** (`basher/001`:2368): the reflection goes first and alone; the
    cast never carries the shield. When the gap before the reflection that now stands was outpaced
    (`ataxiaBasher_magiReflectLastGap`, `basher/017`:548, kept when it rose), the shield is raised in the
    hold, where our equilibrium idles, before the Hot Springs heal. In the stand's "hit" phase an
    outpaced gap makes the shield the round in place of the one attack (the stand reads its equilibrium
    as the attack gone, then recasts).
  - **The hit and run's way back in** (`S._hitRunSendInHit`, `mnemosyne/009`:1253): `activate
    bloodshield` is sent alone, next door, after `cq all` and the alias and before `queue addclear free
    lvmove`; the `free` entry waits for the equilibrium. UNVERIFIED: that the shield survives the step in.
- Wanted when: 4+ mobs matching the area target list, **or** any mob in
  `ataxiaBasher.bloodMaidenBosses`, **or** (2026-12-01) a big next blow
  (`ataxiaBasher_bloodshieldWanted`, `basher/001`:2264). A big blow is:
  - a hit-and-run room: one attack here in the last 30 s took the bar (`swarm.hitRunHit`, 4000; from
    wade `swarm.hitRunFrom`, 30; `S._hitRunApplies`). The round's shield goes when no pull waits; the
    way back in carries it otherwise (`.claude/projects/mnemosyne/07-explorer.md`, "In, hit, out");
  - a Magi reflection stand the denizens outpace (`ataxiaBasher_magiReflectOutpaced`, `basher/017`:530):
    two attacks (`Health lost:` lines, summed per attack) in this room since the last reflection rose,
    or since the stand began. A reflection absorbs a blow with no `Health lost:` line, so each counted
    attack got past it; one per gap is the stand's design (our attack and the recast leave it down
    1.56 + 2.34 s OURS, the mystic struck every 2.5-3 s OURS). The user, 2026-12-01: "Try reflections
    and stand, but if we are taking too much damage (they attack faster than our reflections) you can
    also try activate bloodshield". The stand stays the first answer for a Magi alone (v4.7.543).
- Never while `prone`, under Bravado or Reckless Rage (v4.7.635), or while a bloodshield is up (`ataxiaTemp.bloodshieldUp`, set by
  trigger `highlighting/038`, "A crimson shield springs into existence around you, ..."; cleared by
  039's "winks out" line): a second shield would wait behind the first.
- Charge: `ataxiaTemp.bloodshieldReady`, one charge, set by `A cloak of the Blood Maiden
  seems to grow hot against your skin.` (trigger `769_Blood_Maiden_Cloak.lua`, which also
  gags the line while bashing). **Spent by the raise line, not by the send** (v4.7.550,
  `ataxiaBasher_bloodshieldRaised`, `basher/001`:2221, called by trigger 038): every rebuild replays the
  same shield round until that line (the REPLAY rule, `.claude/AGENTS.md`, "`queue addclearfull` decides
  between a HOLD and a REPLAY"). Bound: 8 s of sends with no raise line (`BLOODSHIELD_CONFIRM`; a run
  ends after 3 s with no send, `BLOODSHIELD_RUN_GAP`) and the charge is given up, said on screen. The
  old 3 s `bloodshieldCooldown` flag is gone.
- One reader for all three senders: `ataxiaBasher_bloodshieldReady()` (`basher/001`:2183, why not, or
  true); `ataxiaBasher_bloodshieldSent()` stamps each send; `ataxiaBasher_bloodshieldNotSent()` ends the
  run when a round goes without it (its `queue addclearfull` wipes a queued one).
- Tests: `src_new/tests/test_hit_and_run_2026_12_01.lua`, "the bloodshield costs equilibrium: it goes
  alone (v4.7.550)" and "a Blood Maiden charge ready" (the raise line through the real trigger 038).

BLOODSHIELD blocks **the next attack**, once. The code used to read TALISMAN INFO's "failing
to make a kill within 3 minutes will cause the blood reserves to deplete" as *"the cloak
stays active for 3 minutes, so re-activation is free"*, and dropped the mob threshold from 4
to 3 on that basis. Both halves were wrong — the 3 minutes is the depletion timer on the
reserves, not an uptime — so a charge earned over five kills was spent and then re-spent
every 3s against a cloak that had nothing left. One charge, one activation, spent only on a
genuinely dangerous room. The prone exclusion is its own mechanic: under aggression aura the
cloak refuses while prone, and has a 50% chance to eat the charge for nothing.

## Timing Summary

| System | Duration | Configurable |
|--------|----------|-------------|
| Anti-spam delay | 0.3s | No |
| Flee circuit breaker | 20s | `fleeTimeout` |
| Return navigation timeout | 15s | No |
| Stuck detection | 15s | `stuckTimeout` |
| Shield duration (default) | 3.1s | `shieldTimerDefault` |
| Damage rate window | 5s | No (`ataxiaBasher_dmgWindowSec`) |
| Danger time-to-death floor | 6s | Yes (`ataxiaBasher.dangerTTL`) |
| Damage-rate minimum span | 3s | Yes (`ataxiaBasher_dmgMinSpan`) |
| Throttle pause | 2s | No |
| Max attacks/sec | 5 | No |

**Vitals-pinning effects vs the safety ladder (v4.7.124):** the Senseless Flurry numb
keeper is CROWD-GATED because numbness defers damage — HP pins while it is up, and until
v4.7.512 that blinded every HP-based safety until the deferred lump landed as one −40%
blow. In a swarm-threshold room that lump can exceed max HP. The keeper therefore only
numbs in thin rooms (< swarm threshold, no tactic running). The gate stays after v4.7.512,
because the debt below is an estimate. General rule: any effect that pins or fakes vitals
must be gated away from exactly the situations these safeties exist for, or its hidden
cost must be counted where the safeties read.

## The numbness debt (v4.7.512)

`basher/016_Numb_Debt.lua`. The game facts and their source: `kb/defences/numbness.md`.

**The problem, from the log of 2026-11-23.** Numbness defers every hit for about ten seconds
and then takes the total, 40% smaller, in one prompt (seen: up to 11,036 of 20,061 health). The
blow has no `Health lost:` line, so only the net-delta feed saw it, and that feed read 8,591
health in one prompt as a RATE: 8,591 over the 3 s floor is 2,864 a second, 4 s to live,
`DANGER: Extreme incoming damage`. Outside a no-flee area that is a flee, caused by damage ten
seconds old. And for those ten seconds every safety read full health.

**The model.** Each absorbed hit is owed. The debt is session state on `ataxiaTemp.numb`
(`{ upAt, hits, debt, owed, paid, unknown, fadedAt }`).

| Game line (trigger) | Call | Effect |
|---|---|---|
| up line (`highlighting/060`) | `ataxia_numbRaised(true)` | opens a cycle; starts the NUMB recovery |
| absorbed hit (`highlighting/075`) | `ataxia_numbAbsorbed()` | `hits + 1`; adds one estimate to the debt and gives it to `ataxiaBasher_recordIncoming`; opens a cycle when no up line was seen |
| `Health lost: N (type).` | `ataxia_numbNoteTyped(n, type)` from `bashStats_recordIncoming` | a typed hit (not `raw`) is a reading for the estimate; inside a cycle it gives back what its fall of health paid |
| fall of health (Char.Vitals) | `ataxia_numbNoteDrop(n, from, to)` from `update_stuff/004` | pays the debt; returns the part the debt does not explain, and only that goes to `ataxiaBasher_recordDamage` |
| fade line (`highlighting/074`) | `ataxia_numbFaded()` | closes the cycle, learns the blow per hit, echoes `NUMB WORE OFF: -N HP (a -> b, p% of max) from H absorbed hits. Estimate was E.` |
| ready / refusal lines (`highlighting/076`) | `ataxia_numbReady()` / `ataxia_numbRefused()` | end or start the recovery that `ataxia_numbCooling()` reports to the keeper |

**The estimate of one absorbed hit** (`ataxia_numbHitEstimate`): the LARGER of 0.6 x the mean of
our last 12 typed hits and the last blow divided by its absorbed hits, each at most 120 s old.
Too small a debt is the unsafe direction. With neither reading the hit is `unknown`: it adds no
debt, the echo and the alarm text say so, and the blow that pays for it goes to the net feed
whole (the behaviour before v4.7.512).

**The readers.** `ataxia_effHp()` / `ataxia_effHpp()` are health minus the debt (1 at least,
because 0 means "unknown" to every reader; never above the plain reading).
`ataxiaBasher_safeHp()` / `ataxiaBasher_safeHpp()` wrap them, and these read them:
`ataxiaBasher_isDamageRateExtreme`, `ataxiaBasher_secondsToLive`, `ataxiaBasher_dangerLevel`,
`ataxiaBasher_lastStandCritical`, `ataxiaBasher_lastStandHolding`, the shielded-attack check and
the flee recovery check (`basher/001`); the swarm's `hpp()` and `hppFresh()`, `S._panicHpHit` and
`S._dyingFast` (`mnemosyne/009`). One reader keeps the game's own number: the Righteous Fire
detector looks for a jump in health, and a debt that ends would look like one. An alarm that
fires beside a prompt at full health names its reason: `[numb debt ~8200 HP]`.

**Order.** The debt is paid on the fall of health, not on the fade line. In the logged cycle
Char.Vitals came first and the danger level was read between the two; a debt still standing
then would count the same damage twice. When the fade line comes first, the debt stands until
the fall of health arrives (1 s at most). "Has the blow landed?" is answered by the cycle's own
payments: yes when its falls of health paid half of the estimate. A bleeding tick pays almost
nothing, so it is not taken for the blow; the blow reported is the largest fall of the cycle.

**Bounded stops.** A cycle with no fade line ends 12 s after its up line (the longest seen was
10.03 s). A fade with no fall of health settles after 1 s and says so. The recovery ends 14 s
after the up line if the ready line never comes.

**Not covered.** The debt is not shown on the prompt. `bashStats` does not count the blow as
damage taken. The Legend Deck's numbness opens a cycle only from its first absorbed hit.

## Hidden health: the estimate while recklessness hides our health (2026-12-04)

> "We are dying here because the wade ongoing effect gives reckless and we need to be more
> conservative because we cannot see our health." -- the maintainer, 2026-12-04

**The fact.** While we are reckless the prompt and GMCP `Char.Vitals` read full health, and the game
prints no `Health lost:` line (`kb/afflictions/README.md`, "Recklessness hides our health"). The
Mnemosyne affix Bravado keeps us reckless for the whole ripple. In ripple 45 of 2026-12-04 every
decision row read `hp=100` for 307 s and we died three times
(`kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt`).

**The estimate** (`basher/018_Hidden_Health.lua`). Health is hidden (`ataxia_healthHidden()`,
`018:138`) when Bravado is up (`ataxiaBasher_bravado()`, which needs `ataxiaBasher.inMnemosyne`), or
when recklessness is up, confirmed or PREDICTED, and GMCP reads health at its maximum. An episode
(`startEpisode`, `018:211`) starts from the last reading taken while our health was visible, if it is
at most 60 s old (`TRUST_AGE`). Otherwise, under Bravado, it starts from our maximum. Otherwise it
starts from an older reading, or from 50%. It never goes above the maximum or below 1.

**The hit and run does not wait for a hit under Bravado (v4.7.619).** The estimate cannot see one
attack, so the hit and run's bar (one attack of 4000) is never met. Under Bravado, 10 s of fighting in
one room stands for the bar, and the room stays a cycle while the swarm waits next door. The rule and
its reason: `.claude/projects/mnemosyne/07-explorer.md`, "Under Bravado a clock stands for the hit".
The bloodshield's refusal reason (`ataxiaBasher_bloodshieldWanted`, `basher/001`) gives that reason too.

**A predicted recklessness is hidden health (2026-12-04 review).** A hidden affliction at full vitals
makes `gotUnknownAff` (`004_Aff_gains_losses.lua:130`) send `curing predict recklessness`, and no flag
comes back: in the nightmare death the prompt read 15696/100 while real health was about 2743
(`kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt`). So the prediction stamps
`ataxiaTemp.recklessPredictedAt` on the game's hidden-affliction line (`004:135`), and the stamp
counts as recklessness while the reading is full, with the same "why" (`recklessness`), so an episode
that a prediction started goes on when the flag arrives. The stamp ends at the first reading below the
maximum (`018:147`), at a death (`ataxia_hiddenHpReset`, `018:521`), and `PREDICT_KEEP` = 10 s after
the last stamp (`predictLive`, `018:123`). Why 10 s: SSC cures it at the next herb or focus balance,
and `ataxia_prioRecklessness` puts it first; our herb balance came back about every 2 s in the
nightmare log (13:08:41.856 and 13:08:43.900, the cure at 13:08:43.721). A reading still full 10 s
later means the prediction was wrong or the cure is blocked, and each new hidden affliction at full
vitals stamps it again. A full reading while the stamp holds is never stored as trusted: the episode
starts from the last reading below the maximum (`ataxiaTemp.hpBelowMax`, `018:217`, `018:337`).

**Under Bravado a hidden affliction is counted, not predicted (`004:129`).** Bravado keeps the prompt
full for the whole ripple, so "full vitals" says nothing; `gotUnknownAff` takes its normal branch
(the confirming line trigger) instead of predicting recklessness.

**A change of reason keeps the estimate (`018:362`).** At a Bravado ripple start the reason goes from
recklessness to Bravado. Before the review that ended the episode and started a new one: a false
"HEALTH VISIBLE again", and, with no trusted reading (a reconnect), a new start at the maximum, a heal
no line had shown. Now `st.why` changes, `st.hp` stays, and the echo says
`HEALTH HIDDEN (Bravado, was recklessness): the estimate stays at hp/max (p%).`

| What changes it | By how much | Source |
|---|---|---|
| The inferno line (trigger `mnemosyne/049`) | The largest inferno hit measured this session, else 6.5% of max | OURS |
| A `Health lost: N` line (trigger 351) | N exactly. Only the FIRST fire row within 0.5 s of an inferno line replaces the inferno guess and is an inferno reading (`ataxiaTemp.infernoLinkAt`, `018:452`, `018:469`); a second fire row (a fire denizen's hit) set the inferno's size until the review. `infernoLineAt` stays for the room rate in `basher/001` | the game |
| Each second of combat (`bashStats.lastDamageAt` in the last 10 s) | The denizen damage per combat second measured while visible (at least 20 s of it, `RATE_MIN_SEC`), else 4.5% of max. A visible hit counts toward the rate only in combat and not as `raw` (`018:489`): the seconds are combat seconds, so a hit out of combat (a trap, a fall) would inflate it | OURS, ripple 44 |
| A health sip (`balances/002`) | +12% of max; x0.8 under Famine in the tower | OURS, INFERRED, the low end |
| Potash (`balances/004`, the replenished line) | +7.9% of max; x0.8 under Famine in the tower | OURS |
| The Hot Springs heal (`magi_offense_tracking/033`) | +25% of max (Famine does not touch it: a boon, not an elixir, moss or potash) | BASE, the boon's text |
| The sip floor: sip balance up 3 s and no sip (`balances/003` stamps `ataxiaTemp.sipBalAt`), sipping on, no anorexia, curing not paused (`ataxia.settings.paused`) | At least the game's sip line (`floorLine`, `018:290`); no line known, no floor | INFERRED: SSC sips as soon as health is under CURING SIPHEALTH |

**Famine (`018:500`).** "your healing received from elixirs, moss, and potash is reduced by 20%"
(`kb/raw/live/2026-11-23_mnemosyne-affix-library.txt:20`). The flag `mnemFamine` counts only while
`ataxiaBasher.inMnemosyne` is true, because an affix flag outlives a pause.

**The sip line is the game's (2026-12-04 review).** Until then the floor was 80, or 45 while retarded.
But the `rage` alias sends `curing siphealth 30`, install sends 80, the retardation code 45 and 80, and
a player can type any value. Two sources now, the newer wins (on `ataxiaTemp.sipLine` and
`ataxiaTemp.sipping`, this session only):

- the game's `CURING STATUS` rows `Sip health at: 80%` and `Sipping: Yes` (trigger
  `curing/003_Curing_Status_Sip_Line.lua` calls `ataxia_curingStatusRow`, `018:545`; the block:
  `kb/raw/live/2026-12-04_curing-status.txt`, the command: `kb/curing/server-side-curing.md`);
- every `curing siphealth N` and `curing sipping on|off` sent, by any sender or typed (a
  `sysDataSendRequest` handler, `018:602`, calls `ataxia_hiddenHpSent`, `018:529`; its id is on
  `ataxiaTemp.sipLineSendHandler`, replaced at a reload).

With no line known there is no floor. An episode's start asks `curing status` ONCE per session
(`018:238`, `ataxiaTemp.curingStatusAskedAt`) and says so in its echo. Only the answer to that ask
is gagged: the block's title within 5 s of it (`ASK_GAG`), once; the gag deletes each row up to the
block's second rule of dashes, a prompt, or 40 rows (`ataxia_curingStatusGagLine`, `018:581`). A
`CURING STATUS` the player types is shown. `Sipping: No` means no floor.

A death resets the estimate, the trusted readings and the prediction (`ataxiaBasher_onDeath`,
`genrunning/001`, calls `ataxia_hiddenHpReset`); the sip line and the one ask stay. The vitals
handler (`update_stuff/004`) ticks it on every prompt. State lives on `ataxiaTemp`: `hiddenHp`,
`hpTrusted`, `hpBelowMax`, `recklessPredictedAt`, `hiddenRate`, `infernoHits`, `infernoLineAt`,
`infernoLinkAt`, `sipBalAt`, `sipLine`, `sipping`, `curingStatusAskedAt`, `curingStatusGag*` and
`sipLineSendHandler`.

**One reader.** `ataxia_effHp()` / `ataxia_effHpp()` (`basher/016`) start from the estimate. The
numbness debt then applies as before. So every reader of `ataxiaBasher_safeHp/safeHpp` and of the
swarm's `hpp()` reads it (see "The readers" above). These raw reads were switched to the helpers on
2026-12-04:

- `basher/001`: the wand of reflection and Maran, and the Hot Springs heal.
- `basher/002`: the Blademaster shin phoenix, the Jester stun guard, Psion upheaval and enact wrath,
  the Monk transmute, and the Shaman heal.
- `basher/010`: the Legend Deck `hpp()`.
- `mnemosyne/004`: the phial tree gate.
- `mnemosyne/008`: the boss chase, the last-word hold, the haemophilia hold, and two echoes.
- `mnemosyne/017`: the spawn hold.
- `mnemosyne/009`: `hppFresh()`.

Every read of `ataxia.vitals.hp/hpp` left in `basher/` and `mnemosyne/` is a fallback after a
helper, or is inside a helper.

**What it changes.**

- **The escape line.** `S.escapeLine()` (`mnemosyne/009`:513) is at least `HIDDEN_ESCAPE_AT` (50%, a file
  local since the review of 2026-12-04: `S` is saved, and `S.X = S.X or 50` froze the first value on
  the profile) while health is hidden. The Magi kite, the last-stand critical test and the swarm read it.
  While we hold the boon Echo of Nemuritoaure it is at least `NEMURITOAURE_ESCAPE_AT` (55%, a file local;
  v4.7.662): the boon transfixes us for 7 s below 35%, so at the saved 35 the escape and the stand acted at the
  moment we could not act. 55 = 35 + 20: one 4.0 s tumble at about -900 HP/s on 18,086 health; the 7 s
  transfix at -450 HP/s costs about 17%. Only in the tower; "held" is the boon flag `mnemNemuritoaure`
  (`004` `M.BOON_FLAGS`; false after the run start's `M.clearBoonFlags`, so an old run's claims do not count;
  nil only before any claim since Mudlet started, and then the claim history answers). With Last Word
  (`boomPct()`) the raised line is at most `lastStandRelease` - `NEMURITOAURE_RELEASE_MARGIN` (70 - 15 = 55): at
  55 + 16 = 71 a stand released at 70% started again in the same call, on every prompt (review of v4.7.662).
  A stand's START also stays `LAST_STAND_BAND` (15) under the release for every line (v4.7.663,
  `ataxiaBasher_lastStandCritical(hpp, true)`): hidden health (50) plus Last Word (16) is 66, which the escape
  ladder keeps, but a stand starts only at 55 or below. The raw-health panic floor is not capped.
  `S.escapeLineWhy()` gives the reason; `S.escapeLine()` has no side effect. `S.onNemuritoaureHeld()` says it
  (echo and a `swarm` decision row) when `M.latchBoonFlag` arms the flag, and the last stand's start echo
  names it.
  Replayed on death 2, the estimate crosses 50% 4.1 s before the death, and 35% only 2.2 s before
  it.
- **The Hot Springs heal.** While hidden, the heal is due whenever we dealt damage or an inferno tick
  hit us in the last 30 s. Its 30 s clock and cooldown still apply. Before, it waited for "health
  100% is above 75%".
- **The heal bars.** With no heal line the estimate rests at the sip floor (the sip line, 80% by
  default), so a return bar of 85% (`S._mayReturn`) or a recovery bar of 95% (`S._recoverHealed`)
  could never be met, and the recovery landed at its 60 s cap (`RECOVER_MAX`) with no proof at all.
  While the floor holds now (`ataxia_hiddenHpProvenPct()`, `018:380`), `healBar` (`mnemosyne/009`)
  lowers a bar above the floor's line to that line. A line under 80 (`HEAL_BAR_PROOF_MIN`; a player's
  45 or the `rage` alias's 30) is too low to go back in on: the bar stays, and the old wait and cap
  apply. ESCAPE's way back in reads the same two checks. The one public form of this rule is
  `ataxia_hiddenHealBar(bar)` (`018:393`): a bar in, the bar to use and why out.
- **The sweep's 90% holds (2026-12-04 review).** The Last Word, Haemophiliac and spawn-on-kill holds
  waited without end while health was hidden: out of combat the estimate rises only on a heal line,
  and the floor holds it at 80, under the 90 bar, so the 1.5 s re-tick ran forever. Their health
  clause is now one function, `M._hpHoldWaits(bar)` (`mnemosyne/008:2208`; `M._lastWordHold` at
  `:2164`, `M._haemoHold` at `:2298`, `M._spawnHold` at `mnemosyne/017:170`). It reads the bar
  through `ataxia_hiddenHealBar`, and, as the fracture hold does (`FRACTURE_STALL`), it stalls out:
  while health is hidden, `HIDDEN_HOLD_STALL` = 20 s (`008:59`, the fracture hold's figure) with no
  rise of the estimate release the hold for this room, with the echo `Hidden health -- health is
  hidden (why): no line raised the estimate (hp%) toward need% in 20s (barWhy); moving on.` and a
  decision row. Any rise restarts the clock; denizens in the room clear the wait
  (`M._fightResetsWaits`, `008:2366`: the tick, and with the explorer off the "targets updated"
  handler). The same holds gate the Convocation brazier pull with the explorer off (`M._engageHold`,
  `.claude/projects/mnemosyne/07-explorer.md`, "The Convocation brazier step").
- **No Monk transmute while health is hidden** (`basher/002:3925`). Its amount would come from the
  estimate and from a mana reading that is the fake full one, and no line shows the heal, so the
  estimate never rises with it: each round would transmute again. The round says why through
  `W.skip("transmute", "health is hidden (why): ...")`.
- **One more retreat.** `S._spentExemption` returns `hidden` once per episode when the estimate is
  critical (`ataxiaBasher_lastStandCritical`). This has the shape of the reckless reveal (v4.7.506).
  It is asked LAST, after `lethal` and `arms`, which are never used up (`mnemosyne/009`:765; the
  reason is in `.claude/projects/mnemosyne/07-explorer.md`, "One reader").
- **Shields and barriers under Bravado** were already refused before this change
  (`ataxiaBasher_bravado()` in the last stand, the safe stand, bloodshield, Maran and the Legend
  Deck). The Reckless Rage boon gets the same refusals since v4.7.635 (`ataxiaBasher_recklessRage()`).
- **Recklessness counts as permanent under Bravado.** `M._permanentAffsFrom` reads "perpetual(ly)",
  so recoveries no longer wait for it to clear, and `ataxia_prioRecklessness` does not put it first.
- **Echoes.** "HEALTH HIDDEN (why): ... Using an estimate: hp/max (pct%; source; sip line N% (src))."
  prints once when an episode starts (with ", asking CURING STATUS once" on the one ask). A line
  prints at each crossing of a 25% band and none inside a band (`sayBand`, `018:193`), one on a
  change of reason, and "HEALTH VISIBLE again: real (the estimate was E)" prints when the episode
  ends.
- **Decision rows.** The facts carry `reckless=1`, and `hidden=<why> hpEst=<pct>` while health is
  hidden (`misc_scripts/034`).

**Not covered.**

- Leaving a burning room is no help under Blazing, because every room burns.
- Our sip lines are gagged in every log (by the user's own gag, and by `balances/002` and `003`
  while bashing). So a replay can count no sips: it is a lower bound. Death 1 replayed without sips
  reaches 50% 17 s after GO, in a fight we lived through for five minutes.
- The sip floor trusts that SSC sips health whenever it can. It does not know about empty vials. It
  knows that curing is off through `ataxia.settings.paused`, which trigger `317_Paused_Unpaused` sets
  from the game's own lines `Curing disabled.` and `Curing activated.`, and that sipping is off from
  `Sipping: No` or a sent `curing sipping off`.
- The sip line is read from `CURING STATUS` and from our sends only. A `curing siphealth` the server
  takes from somewhere else (another client, a curingset switch that carries its own value) is not
  seen until the next `CURING STATUS`; the one ask per session is at the first episode.
- Under Bravado with no trusted reading (a reconnect in the middle of a ripple) an episode still
  starts at the maximum: there is no other number to start from.
- The `CURING STATUS` gag has not met the live block yet: the test feeds the filed block row by row.
- No live run has used any of this yet.

Tests: `test_hidden_health_2026_12_04.lua` (52 tests: each rule above, the three sweep holds, the
consumers that read the estimate (the wand, the phial tree), the guards `TRUST_AGE`, `STEP_MAX`,
`RATE_MIN_SEC`, the band echo, the inferno window, the `raw` exclusion and the Hot Springs 30 s
check, with the real triggers' patterns), `test_affix_registry.lua` (perpetually reckless, the spawn
hold), `test_reckless_prio.lua` (the prediction stamp), `test_decision_log.lua`.
