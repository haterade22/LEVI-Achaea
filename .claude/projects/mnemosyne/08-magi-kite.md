# The Magi kite: cast, get out, come back (v4.7.530; the fly out v4.7.531)

> Decision log (v4.7.535): the kite records its start, stop, holds and the step-or-fly choice through `ataxia_decision("kite", ...)` (`018_Magi_Kite.lua:132`); read them with `why kite` or the "Why" tab: `.claude/projects/decision-log/README.md`.

Code: `src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/018_Magi_Kite.lua` (`ataxia.mnemosyne.magiKite`, `K` below).
Tests: `src_new/tests/test_magi_tower_kite.lua`; the explorer off, the tumble and the reflection's hand-off: `src_new/tests/test_tsoldasi_death_2026_11_30.lua`. The class page: `.claude/classes/magi.md`, PvE item 2e.

## The rule

> "Cooldown Abilities via Boons > Stormhammer if not in danger (health) > Run if in danger (health) > hit and run with stormhammer" — user, 2026-11-27

- **Hit and run** is "Cast, step out, return": cast, step to a near room, come back when equilibrium is up, cast again (user, 2026-11-27).
- **Outdoors it flies** (v4.7.531): "both flying and moving rooms should hit and run. Fly, sip health, eat cure, land, hit, fly, sip, land, etc" (user, 2026-11-27). When the sky is open the out is a FLY in the same room, not a step; indoors, or when flight is refused, the step out below, unchanged.
- **Danger** is the escape line the tower retreat already uses: `escapeAt` (`mnem swarm escapeat`, default 35%), health minus the numbness debt.
- **The hit**: "stormhammer only for denizens 3 plus, not 1 or 2. Staffcast is better usage there." (user, 2026-11-27). At 3+ non-own denizens with 1200 mana above the `manause` floor: `cast stormhammer at A and B and C`. Otherwise `staff cast horripilation at <target>` (the round's normal last branch). `ataxiaBasher_magiKiteHit`, `basher/002:2600`.
- **Who**: a Magi (gmcp class) in the tower (`ataxiaBasher.inMnemosyne`), with the kite able to move (`K.movable`, `018`: swarm tactics on, the basher on, manual movement). **The explorer is not needed** since 2026-11-30 (below). `mnem swarm magikite on|off` (saved `swarm.magiKite`, on by default).
- **Started by a danger** (2026-11-30): besides the health line, the reflection stand's hand-off (`K.handOff`: no reflection stands and one more blow is too many) and the danger level's "the swarm cannot leave" (the disengage refused, `basher/001`) start a kite at any health, with that danger as its cause (`K.wanted(hp, cause)`). Its first move is the way out, with no cast (`K.leaveNow`).

## The cycle

State is session state, `ataxiaTemp.magiKite` (never saved; a reload clears it, `018`:117). A reload while we are up leaves no kite to land us; the swarm's stray-flight backstop at the top of `S.onTick` lands us (idle, not hovering, gmcp "Flying above").

At each cast line `K.onCast` (`018`:491) picks the out: **the fly** when `K.flyWhyNot` (`018`:224) is nil, else **the step**.

| Phase | Where | What happens | Ends when |
|---|---|---|---|
| `cast` | the fight room | The round carries the kite's hit (`basher/002:2648`, after the 30 s procs, before deepfreeze and surge). Attacks are not held. | The game's cast line (`K.onCast`, `018`:491): the step out is queued. |
| `out` | still the fight room | `cq all`, then one queue entry `stand/<verb> <dir>` (`S._queueMove`, the alias `lvmove`), the swarm's move watch (`S._watchMove`, re-sends a lost move), the explorer armed for `K.MOVE_MAX` 12 s, and `ataxiaTemp.magiKiteHold` holding the dispatcher (`basher/001:168`). | The room changes. |
| `away` | the near room | Hold kept. After `K.SETTLE` 1.5 s (the denizen list lags the room change): denizens here = they followed (or lived here): this is the fight room now, `cast`. Empty: if `K.healthPermits` and `S._moveAble` (balance, equilibrium, not bound), step back, held the same way. | The step back is queued, or the kite stops. |
| `back` | the near room | As `out`. | We are in the fight room: `cast`, hold released. |

**The Hot Springs heal (2026-11-29).** With the boon, in the `away` phase and in the `air` phase below, the kite casts bloodboil once per phase when `ataxiaBasher_magiHotSpringsHeal` (`basher/001`) says the heal is worth a cast, and the step back and the land wait for its equilibrium (`boilOnce` and `K.landReady`, `018`). Not before the step out or the fly: they wait for the cast's equilibrium already, and a bloodboil there keeps us 3.4 s longer in the fight room. The rule, the clock and every other site: `.claude/classes/magi.md`, "The Hot Springs heal". The lapse check (below) counts a bloodboil cast line (`bloodboilCastAt`, stamped in trigger `curing_bals/006`) as a cast, so a ladder bloodboil in the cast phase is not a missed kite cast.

### The fly out (v4.7.531)

`K.flyWhyNot` uses the swarm's own gates, so the kite and the hover never disagree about the sky: indoors (`S._indoors`), Deluge, the ripple latch `S.grounded` (a dragger or a flyer lives on this ripple), bound (`S._canFly`), an ablaze room whose air burns (`S._canHover`), or a fly already refused in this kite. Outdoors, a reason other than "indoors" is said in the step's echo: `(no fly: <why>)`.

| Phase | What happens | Ends when |
|---|---|---|
| `up` (`018`:679) | On the cast line: `cq all`, then one queue entry `stand/fly` (`S._queueMove`, as the hover sends it), the dispatcher held (`ataxiaTemp.magiKiteHold`). The fly goes when the cast's equilibrium is back. Re-queued once we have been able (`S._moveAble`) for `K.FLY_RESEND` 2 s and still are not up (an eaten command). | **Airborne, on the game's evidence**: gmcp's room name "Flying above ..." (`S._gmcpFlying`), or the ring's line after this fly (`022` -> `S.onFlightUp`, `S.flightUpAt`). Never the key press. **Refused**: flight became impossible, or no evidence by `S.FLY_CONFIRM_MAX` 10 s: `cq all` (the queued fly must not lift us later), no more flying this kite, and the step out instead; no cleared room next door: the kite stops. |
| `air` (`018`:719) | Hold refreshed. SSC sips and eats on its own; the kite sends neither. A ground denizen cannot reach us: "While airborne, melee cannot reach us" (live 2026-07-26, `07-explorer.md`, the ring of flying). After `K.SETTLE` 1.5 s up: seen up by gmcp and now on the ground = **knocked down** (the cast phase on foot, `S.grounded` latched: the hover's rule); a denizen in the sky list = **a flyer** (land, latch `S.grounded`). | `K.landReady` (`018`:473) and `K.healthPermits`: land. Not safe to land, or not ready after `K.AIR_MAX` 20 s: the kite ends and **the recovery hover takes the flight** (`S._convertToHover`; it lands at `recoverAt` and cured). |
| `down` (`018`:758) | `land` sent directly (we hold balance and equilibrium, so it goes whether or not LAND costs either), again every `K.LAND_RESEND` 1.5 s. | The land line ("You land easily, back on the ground again.", `022` -> `S.onFlightDown`, stamped `S.flightDownAt` since v4.7.531) or gmcp naming the ground (not under dementia, not when gmcp names no room): the cast phase, its settle from now (the sky's denizen list lags). Not landed by `K.MOVE_MAX` 12 s: the hover takes the flight. |

**The landing rule, and why.** Land when balance and equilibrium are back and nothing binds us (`S._moveAble`), we have been up at least one eat clock (`K.EAT_WINDOW` 1.5 s), and either a health sip came since takeoff or one sip clock has passed (`K.SIP_WINDOW` 4.4 s). The user's cycle is "fly, sip health, eat cure, land": one sip and one eat per cycle, not a hover to full health (the hover does that, and holds every attack). The sip is the game's line: `balances/002_Sip_Used` stamps `ataxiaTemp.healthSipAt` on "The elixir heals and soothes you." (v4.7.531; the mana line is not counted). Without a sip (SSC above its sip line, or the sip balance spent on the ground) the sip clock bounds the wait. Both clocks are the medians of ALL LOGS, mostly other players (`kb/mechanics/foundations.md`: Sip 4.40, Eat 1.50); cure clocks are not equilibrium, so the Diadem factor does not apply, and ours are not measured separately. In practice the cast's equilibrium (stormhammer BASE 6.00 s) and the fly's balance are the longer waits.

**Does FLY or LAND cost balance?** The Metamorphosis FLY is "Cooldown: 4.00 seconds of balance", "Useable entangled: No", "Useable paralysed: No" (ABADMIN 338, `kb/raw/live/captures/kb_capture_2026-11-13_172842.txt`:739-757). The tower's fly is the **ring of flying** (`07-explorer.md`, live 2026-07-26), whose cost is NOT captured. LAND's cost and its refusal lines are not captured (`kb/mechanics/launched-into-sky.md`, "Open"). The kite survives either way: the fly is queued (it waits for whatever it needs) and judged only on the evidence, with a 10 s budget; the land is sent only with balance and equilibrium up and re-sent until the evidence comes.

**Every stop while up lands us** (`018`:383): any phase `up`/`air`/`down` or gmcp "Flying above" with evidence of flight sends `land` and opens the explorer's settle; a stop with the fly still queued and no evidence sends `cq all` instead; a stop that must stay up (`opts.hover`) sets the swarm's mode flag `S.flying` and calls `S._convertToHover`, so the hover owns the flight and lands at its own end. A swarm reset (`S.reset`) stops the kite first, so its land goes too.

**The step out is stamped on the game's line** (`.claude/AGENTS.md`, "Stamp on the confirmation line"), never when the round is built or the key is pressed. It cannot go "at once": the game refuses movement off equilibrium ("You are recovering equilibrium and cannot move yet.", `kb/mechanics/balance-and-queueing.md`), so the queued step goes when the cast's equilibrium returns (stormhammer: BASE 6.00 s; ours about 5.1 s with the Diadem, not measured).

**The cast lines.**

| Hit | Trigger | Pattern | Evidence |
|---|---|---|---|
| stormhammer | `magi_offense_tracking/022_Stormhammer_Cast.lua` | `^The sky above grows dark as you call upon powerful magics\.` | CONFIRMED for one player target, from another Magi's own log (Tabethys, `kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt`:547, 732). CONFIRMED by us for three denizens (2026-11-28, `kb/raw/live/stormhammer_denizens_2026-11-28.txt`): the cast line names the first target, and each further target gets a "The bolts ricochet off and slam into <denizen>." line. Since v4.7.532 022 also paints the cast row and the rows that carry the targets (white on blue) and echoes `<< STORMHAMMER: a, b, c >>` once, 0.3 s after the cast: the ~196-character line wraps at 119, so the names are cut from the joined rows ("slam into <name>."), a ricochet on its own line is taken by the same line trigger (the next 6 rows). Display only: the kite call is unchanged. `tests/test_magi_cast_highlights.lua`. |
| staffcast | `magi_offense_tracking/023_Staffcast_Horripilation_Cast.lua` | `^You point .+ at .+ and \w+ screams in pain` | CONFIRMED by us (2026-11-28, `kb/raw/live/staffcast_denizen_2026-11-28.txt`): "You point a primordial staff at a horkval guard and he screams in pain as his skin begins to freeze and crack." (earlier derived from Tabethys's third-person line, `kb/raw/logs/ours/2026-10-28_073547_Tabethys.log`:761). Kite only. |
| staffcast display | `magi_offense_tracking/024_Staffcast_Highlight.lua` | `^You point .+ staff.* at` | (v4.7.532) every staffcast line of ours, any spell: paints it (black on cyan); it makes NO echo (the `<< STAFFCAST: ... >>` echo was removed in v4.7.534, user 2026-11-28: "You can remove this echo."). No spell has a captured first-person line except horripilation. 013 (PvP horripilation, a one-word target), 012 (lightning relay) and 023 (kite) match the same lines and do their own work; only 024 paints. |

**A lapse is not a confirmation.** If our equilibrium goes in the cast phase and no kite cast line (and no Master of Four, Hellfumes, Quake or Flood cast line, and no bloodboil run line) comes within `K.CAST_GRACE` 1 s, that counts once; `K.MISS_MAX` 2 in a row stop the kite, which says the line is UNCONFIRMED (`watchLapse`, `018`:528). A lapse never moves us. So a wrong pattern costs two rounds standing, then the ladder, never a wedge.

**The end**: in the cast phase, `S._mayReturn()`: `returnAt` (85%) and cured. That is the bar the U-turn rule and the ground recovery use for going back into a room we fled, and the kite goes back into its fight room every cycle, so it reuses the one definition rather than a second opinion ("Nothing followed is not we are ready", `.claude/AGENTS.md`). The band 35% to 85% is the hysteresis: the kite does not restart and stop on every heal.

## The explorer off (2026-11-30)

The Tsol'dasi death (`kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt`): bashing by hand in the tower, the explorer off, one mystic at 40% a blow. The kite refused with "not kiting: the explorer is off" (decision row 5930), the disengage with "cannot leave this room -- the explorer is off", and the ladder attacked from 39% to 13%. What the kite takes from where, now:

| Need | From | With the explorer off |
|---|---|---|
| The room graph, a cleared room next door (`K.outDir`, `S._exitRank` 1: visited, not just fled) | the ripple map (`mnemosyne/005`, its own `gmcp.Room.Info` handler) | kept: the map records every room we walk, explorer or not. `S._backDir` reads the explorer's last walked edge and is usually nil; the sorted exits decide |
| The way back (the opposite of the step out, `k.dir`) | the kite's own state | unchanged |
| A driver for `K.step` | `S.onVitals`, `S.onTick` (the explorer's tick), the kite's own `K.TICK` clock, and since 2026-11-30 the danger level (`K.owns` takes a look) | `S.onVitals` drives a running kite even when the swarm is off (`009`), plus the clock and the danger level |
| The explorer's move arm (`M._tacticalArm`) | `mnemosyne/008` | not armed: nothing would clear `moving`, and its timeout calls `S.onMoveFailed` |
| The move, the move watch, the verbs, the flight evidence, the tumble lock | `009` (`S._queueMove`, `S._watchMove`, `S.moveVerb`, `S._gmcpFlying`, `S.moveLocked`) | none needs the explorer |
| The ladder (a lethal hit in the cast phase), the ground recovery (`S._recoverHere`), the hover (`S._convertToHover`) | `009`, driven by the explorer's tick | **cannot act**, so the kite hands them nothing: a lethal hit in the cast phase -> leave now, no cast; going back in not safe -> wait next door (said once); landing not safe -> stay up (said once); a stop that would recover -> "no recovery loop runs with the explorer off" |
| The panic tumble (Roll Hide / Terror) | `009`, explorer-driven | the kite does not defer to it (`K.wanted` refuses for a shedding boon only while the ladder is live) |

**The tumble** (the maintainer: "Hit and Run using tumbling, flying, reflections, etc"). The step out's verb is still `S.moveVerb` (leap; tumble on ice or a bad leg; mountjump mounted), because the leap is instant and a tumble takes about 4 s between "You begin to tumble agilely to the <dir>." and "You tumble out of the room." (`009`, the movement lock). A leap that has not started once we could move (the swarm's move watch, `S.MOVE_LOST_AFTER` 1 s) is re-sent as `stand/tumble <dir>`: the tumble needs no legs (ABADMIN Tumbling 1393, "Requires legs: 0") and goes from the saddle (v4.7.346). While it is in flight `S.moveLocked` holds every other move and `K.step` waits; `S._tumbleRetry` re-sends a cancelled tumble. Without Roll Hide a tumble sheds no pursuer; a follower is hit in the next room, as before.

## The reflection and the kite (2026-11-30)

One owner of the room at a time: the reflection stand (`basher/017`) in the fight room while it can work alone, the kite once one more blow is too many. The margin is `ataxiaBasher_blowMargin` (`basher/001`): `lethal` (the biggest attack here in 30 s >= our health), `exposed` (two of them >= our health). YOUR choice (the agent's, 2026-11-30): the kite's hit does not run under a reflection. A reflection costs 2.34 s (OURS) in the fight room before the hit, and the kite's hit is followed by leaving, so it is exposed to at most one blow; coming back in is gated on that one blow not leaving the next one lethal.

| Where | State | Margin | What happens | Next |
|---|---|---|---|---|
| fight room, stand | no reflection (`cast`) | none | `cast reflection at me` alone, ALWAYS (v4.7.550: the bloodshield costs equilibrium, 0.78 s OURS, and never rides the cast). Outpaced (two attacks landed since the last reflection rose, `ataxiaBasher_magiReflectOutpaced`, 2026-12-01) with a Blood Maiden charge ready: the shield follows in the hold (next row) | `up` on the cast line |
| fight room, stand | no reflection | exposed / lethal | the kite takes the room if it can (`K.handOff`): step out or fly, no hit. Else `lethal`: the flee (outside) or the swarm's retreat when it can act. Else the reflection | kite `out`/`up`, or `up` |
| fight room, stand | reflection up (`up`) | any | hold; SSC heals. With a margin the 8 s limit does not end the hold. The gap before it was outpaced and a Blood Maiden charge is ready: `queue addclearfull freestand activate bloodshield` alone, once, our idle equilibrium (v4.7.550, `ataxiaBasher_magiReflectLastGap`), before the Hot Springs heal | `hit` when a blow takes it |
| fight room, stand | reflection taken (`hit`) | none | one attack (the class round; outpaced with a charge ready, the bloodshield's own round takes the attack's place: the stand reads its equilibrium as the attack gone), then `cast` | `cast` |
| fight room, stand | reflection taken | exposed / lethal | as the second row: the kite leaves, or RECAST, NO ATTACK | kite `out`/`up`, or `cast` |
| fight room, stand | health at the floor (15%) | any | the kite, the flee, the swarm's retreat or the last stand, if one can act; else the stand holds ("nothing else can act") | that path, or the stand |
| fight room, kite `cast` | — | none / exposed | the kite's hit; the step out (or fly) on the cast line | `out` / `up` |
| fight room, kite `cast` | — | lethal | the ladder live: stop, the ladder leaves (as before). The explorer off: leave now, no cast | `out` / `up` |
| next room, kite `away` | — | lethal or dying fast | the ladder live: stop, ground recovery (as before). The explorer off: wait here | `away` |
| next room, kite `away` | — | exposed | wait here (an empty room; SSC heals; the hit leaves the 30 s window) | `away` |
| next room, kite `away` | — | none | step back when balance and equilibrium are up | `back` |
| in the air, kite `air` | — | landing not safe | the ladder live: the hover takes the flight. The explorer off: stay up | `air` |
| any, the kite cannot act (no cleared room, no flight) | — | — | the stand's rows above (reflection, then the floor's last stand); the reason ("not kiting: ...") is a `kite hold` row and joins the danger line "no kite: <why>" | — |

## Where it meets the swarm (mnemosyne/009)

The hooks: `S.onVitals` (`009`:3087 runs an active kite each prompt, after the tincture and Seclusion; `009`:3132 starts one at the escape point, health only, not on the damage-rate alarm alone), `S.onTick` (`009`:2471 the kite owns the tick; `009`:2671 starts one before the low-HP ladder), `S.reset` (`009`:3396, every swarm teardown stops it), and the basher's danger level (`basher/001`:656: while the kite owns the room it answers `attack`, so neither the disengage nor the last stand runs).

| Rule | With the kite |
|---|---|
| One retreat, then we fight (v4.7.482) | Replaced while in danger. The kite's steps are neither read nor spent as retreats (`S.retreatSpentAt` is untouched): it leaves and re-enters the SAME fight, which is what "kill what is in this room" asked for. The ping-pong that rule stopped is stopped by `K.FOLLOW_MAX`. |
| The U-turn rule (85% and cured to go back) | Replaced: the return is the cycle. Its safety part stays as `K.healthPermits`: not dying fast (`S._dyingFast`: the damage watchdog, since 2026-11-30 also within `swarm.dyingFastMemory` 8 s of its last DYING FAST, or raw health at `panicHp` 3000), and no single attack of the last 30 s as big as our health (`ataxiaBasher_biggestHitHere(30, true)`, any room). Not safe: the kite stops and `S._recoverHere` heals here. |
| Pursuit (`S._pursued`) | No start while a retreat was followed. In the kite, followers are hit in the new room the same way (user); after 2 followed steps in a row the kite stops, stamps `S.pursuedAt`, and we fight there. |
| Prey | No start (`S._preyTracks`). |
| Roll Hide / Terror of the Skies | No start while the ladder is live (the explorer on): leaving ends the fight there, so the panic tumble and the ladder own it. With the explorer off neither runs, so the kite starts (2026-11-30). |
| The equilibrium predicate (2026-11-30) | While the kite runs, `ataxia_escapeOwnsEq` does not answer `dying` or `panic` (the kite owns its own casts and moves); escape mode, a tumble, a queued retreat or a queued last-stand shield still own the equilibrium. The kite's Hot Springs casts go through the helper, which asks it. `07-explorer.md`, "An escape waits for the equilibrium". |
| Lethal hit (v4.7.514) | While the ladder is live (the explorer on): no start, and a running cast phase stops: the ladder leaves now, with its lethal exemption, instead of standing for a cast. With the explorer off, or with a cause (2026-11-30): the kite starts or runs, and leaves first with no cast. |
| Reckless reveal, both arms out | Not read: those lift the spent retreat, which the kite never reads. Stormhammer and the staffcast show "Requires arms: 0" (ABADMIN 741; an ABADMIN flag is data, not proof of enforcement). |
| Broken legs, prone, ice, mounted | `S.moveVerb` picks the verb (tumble on a bad leg or ice, mountjump mounted, else leap); `stand` leads the queue entry. A tumble in flight is waited on (`S.moveLocked`). |
| The last stand | No start while one holds. While the kite owns the room the danger level does not reach it. When the kite stops, it is there again. |
| Shield-safe stand (v4.7.519) | Ahead of the kite in `onVitals` and in the danger level. |
| Magi reflection stand (basher/017) | Ahead of the kite in `onVitals`, `onTick` and the danger level, with 1 denizen (`bash reflect max`): reflection, hold, one attack, again. It does not start while a kite runs. Since 2026-11-30 it hands the room to the kite when one more blow is too many (`K.handOff`, the state table above), and it yields (floor, a lethal hit) only to a path that can act. `.claude/classes/magi.md`, "The reflection stand". |
| The swarm's hit and run (2026-12-01) | A different rule, for every class: from wade 30, in a room where one attack took 4000 health or more, hit, step out to a cleared room, ONE heal, back in (user: "Time for one sip and go back in"); `S._maybeHitRun`, `07-explorer.md`, "Hit and run where the denizens hit hard". It needs the explorer on, and it works ABOVE the escape line, where the kite does not start. While the kite or the reflection stand is active the hit and run refuses quietly (`S._hitRunRefusal`, 009:967), so they never share a room: below the escape line the kite starts as before, and a hit-and-run cycle next door ends at that line. Both kinds of run work with the explorer on; only the kite works with it off. |
| Lava | No start; the lava escape owns the queue, and the kite never sends `cq all` in lava. |
| No path, a refused or lost move | `K.outDir` takes only a CLEARED room next door (`S._exitRank` 1; the walked back edge first, then sorted exits; never lava or our own icewall). None: no start, or a stop at the cast line. A step not landed by `K.MOVE_MAX`, or that the move watch calls lost: stop. |
| The hover (outdoors) | The kite flies instead (v4.7.531, the user's "fly, sip health, eat cure, land"): its start sits before the ladder in both paths, so outdoors a Magi casts, flies, heals one sip and one eat, lands and casts again, where the hover would stay up holding every attack until 95% and cured. The hover stays the fallback: when landing is not safe, or the kite cannot land, it takes the flight. |

Every stop echoes `MAGI KITE ends -- <why>`. A failure stop (no exit, a lost step, the lapse, a lethal hit, followed) leaves the room to the ladder for `K.COOL` 10 s (followed: `S.PURSUIT_MEMORY` 45 s). A stop that would hand us to the ground recovery says instead, with the explorer off, "no recovery loop runs with the explorer off" and we heal where we stand (2026-11-30). A start that is refused for a reason that is news says `not kiting: <why>` (throttled 5 s); the context gates (another class, outside the tower, above the line) are kept in `ataxiaTemp.magiKiteWhyNot` and shown by `mnem swarm magikite`.

## Not covered

The live game, and in it the whole of the explorer-off path (2026-11-30): the tumble re-send, the hand-off from the reflection stand, and whether a mystic-class denizen follows a step out. Whether a reflection survives a step out and back (not captured). Both cast lines with denizens. A bloodboil while flying (not captured whether a cast works up there). Whether a leap costs balance (the kite uses the swarm's verb). The fly out in the live game: the ring's fly cost, LAND's cost and refusal lines, whether a ground denizen's ranged attack reaches us in the air, and whether Char.Items re-pushes inside `K.SETTLE` after a landing (the hover relies on the same). Dementia: the rooms are the map's keys, as in the swarm, and the lethal check reads any room.
