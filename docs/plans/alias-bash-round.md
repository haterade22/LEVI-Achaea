# Plan: the bash round as one server alias (2026-12-07)

Owner: achaea-22 (claim `alias-bash-round`). Source: the outside review of AchaeaBashingScript v1.10 (MIT),
item 1 (`docs/plans/outside-basher-review-2026-12-07.md`, on main with v4.7.620). Design by an Opus plan
agent on HEAD 7a98d95d (v4.7.618); paths are under `src_new/scripts/levi_ataxia/levi/ataxia/`.

## Why
Each rebuild (at most every 0.3 s) sends `queue addclearfull freestand stand;<round>` (`basher/001:3190`).
Mudlet splits the `;` (CONFLICTS #53). Our logs (`kb/mechanics/balance-and-queueing.md`:128-135,
240-245): on this raw path 15.8% (Monk, 112717) to 33.3% (Infernal, 135412) of queued attacks fired
outdated, and the game refused 0.77 commands per recovery; on the alias path, 1 in 110 and 0.09. The
`addclearfull` also deletes a queued shield, rider or DIAGNOSE (`.claude/projects/basher/README.md`:150-181).

## Today (read before you change it)
- Callers: `ataxiaBasher_patterns` (genrunning/004:306, prompt), `ataxiaBasher_gmcpDispatch` (:290,
  vitals), `ataxiaBasher_requeueNow` (:277), direct triggers (:107-111). `tryAttack` (:137) gates, calls
  `ataxiaBasher_attack()` (:246), arms the 0.3 s timer (:250-255).
- `ataxiaBasher_attack` (basher/001:355) -> `attackRound` (:171) -> `ataxiaBasher_assembleAttack` (:2856)
  -> send at :3190.
- Send wrapper `misc_scripts/031:261-298`: trait filter, silence, `ataxia_proneShieldFilter` (003:818),
  `ataxia_roundDeliver` (003:467-515), `shieldQueuedAt` reset, `ataxia_rawSend`.
- The Monk round alias mode: `roundPlan` (003:427-463, `stand` first, a stand round on `free`, 138-char
  cap :314, refuses `/ % {`), setalias only when the text changed (003:508-509). `ataxia_roundMode`
  returns "raw" while the basher is on (003:402). Reuse the splitter, the text cache and the `rs.aliases`
  registry (`ataxia_roundRan` :552, `ataxia_roundSentText` :561 match `lv%a+`). Do NOT reuse its cadence
  (requeue each press), its `lv<type>` names, or `ataxia_CHAIN_ALIASES` (`proneHoldIsMove` 003:807 would
  treat `lvbash` as a move).

## Consumers of the `addclearfull` wipe
Rule under the alias path: a hold sets the `lvbash` body to a no-op and stops queuing it; any line that
clears the queue resets our "queued" flag.
| Consumer | Needs |
|---|---|
| `swarmHold` (009:1321, 2591, 3160, 3331, 3613, 4883; gates genrunning/004:187, basher/001:177) | no requeue while set; the gate return writes the idle body |
| Escape `cq all` (009:1383, 2162 `_tacticalGo`, 2571, 3139, 3326, 3815, 5394, 5553 `S.reset`) | the wrapper sees the clear and resets the flag |
| Lava (009:5561; `_tacticalGo` skips `cq all` in lava, :2162) | write the idle body, else `lvbash` takes balance before the lava escape |
| Pull decoration (009:2643 `command..sep.."queue addclear free lvmove"`) | a separate `queue add free lvmove` after `lvbash`; never inside the body |
| escapeMode, bard/phial/dissect holds (001:184-201, genrunning/004:195), Magi kite (001:207, 018:867), explorer (008:1290) | idle body on the gate return |
| Prone-shield hold (003:818-833, 001:286) | idle body at :286; the filter also drops `queue add free lvbash` while the hold runs |
| Last stand (001:989, :1159-1195, `queueShield(flush)` :454-458), spike-guard shield without flush | idle body before the shield line |
| DIAGNOSE wait (`diagnoseAsk` :1386, parser :1426-1433, :3191) | `queue add free lvbash` does not count as deleting the DIAGNOSE |
| Bloodshield and riders (REPLAY rule :2632-2638, :2750; `bloodshieldNotSent` :3080) | a replay = body byte-identical, no setalias |
| Class replays (basher/002:1768, 1887, 2318, 2854, 2922, 3002, 4181, 4402, 4860), legend deck (010:259, 321) | none, while the body stays byte-stable |
| Raze requeue (001:537-549), `requeueNow` (genrunning/004:270) | rewrite the body now |
| Own `addclearfull`/`cq all` senders: wand, Maran (:2893, :2926), mounts (013:504), PvP offences, trigger-348 DIAGNOSE (:1552) | the wrapper resets the flag |

## Stage A (this branch): behind a flag, default raw
Status 2026-12-07: built on 7d17495b, not released, no fight run (CHANGELOG `vNEXT`; `.claude/projects/basher/README.md`,
"Alias round"). Departures from the text below: a hold while a pull's hit waits keeps the body (the pull's own round arms
`swarmHold` and escape mode, `mnemosyne/009` `S._onPullSent`); the body comes from its own splitter (no slowed-round
pick); the target change is the `changed target` event (PvE: `genrunning/002`), not only `switchTarget`.
- Setting `ataxia.settings.bashDelivery[class] = "alias"|"raw"` (nil = raw, never written), command
  `aconfig bashround [alias|raw]` beside `ataxia_roundCommand` (003:570). State on `ataxiaTemp.bashSend`
  (`body`, `queued`, `queuedAt`, `idleWhy`, `clearsOwed`; the full list is the comment above `bashState` in 003).
- `ataxiaBasher_bashRound(chain, who)`: trait filter; roundPlan split (`stand` first, type `free`); body
  changed -> `setalias lvbash <body>` (through `send`, so the decision log sees it); not queued -> `queue
  add free lvbash`; register `rs.aliases.lvbash`; over the cap or `/ % {` -> raw for that round.
- `ataxiaBasher_bashIdle(why)`: no-op body once, no queue line, a why-hold record.
- `ataxiaBasher_bashRan()`: on `Running queued free command: LVBASH` clear the flag; the NEXT rebuild
  requeues (never inside the trigger: a double swing).
- The wrapper resets the flag on `cq all`, `clearqueue all|free`, `queue addclearfull *`, `queue addclear
  free <not lvbash>`, and on `[System]: Your queue is full` after our add.
- Watchdog: queued, balance and equilibrium up, no gating affliction, no run line for 1.5 s -> one requeue,
  recorded.
- Commit at the end of `ataxiaBasher_attack` (no round this cycle -> `bashIdle(last hold)`), and in each
  `tryAttack` hold return except the cooldown gate. Basher disable and `aconfig bashround raw` write the
  idle body and reset state (guarded start and stop).
- `S.decorate` returns the `lvmove` line as a separate `queue add free lvmove`.
- Target change: `switchTarget` (016:121) -> `requeueNow` rewrites the body; a held piece naming the old
  target -> `clearqueue all` (as `ataxia_roundTargetChanged` 003:531). NOT BUILT: the first review removed the clear and
  the requeue (`docs/reviews/rca-alias-bash-round-2026-12-07.md`, row 1); the held piece is owed line 9 below.
- Trigger 800 gags the `lvbash` echo; `tools/kb_timing.py:1020` adds `lvbash` to `ROUND_ALIAS`.
- Tests: `src_new/tests/test_bash_alias_round.lua` (style of `test_round_send.lua`): flag_off_byte_identical,
  first_round_setalias_then_add, same_text_sends_nothing_x5, changed_text_setalias_only,
  run_line_requeues_once, clears_reset_flag, holds_write_idle_no_requeue, disable_idles,
  pull_uses_queue_add_lvmove, lvbash_not_a_move, trait_filter_on_body, cap_and_slash_fall_back_raw,
  watchdog_requeues_once, queue_full_resets, target_change_never_clears, roundRan_maps_LVBASH,
  diagnose_not_deleted_by_add, rider_replay_no_setalias, gag800_has_lvbash.

## Stage B: `queue prepend` for shield breakers and riders
Prepend a second alias name (`lvbreak`, `lvrider`), stamped at send, released on its run line, a clear or
its release line; `shieldDropped` or a rider bound rewrites it to the no-op. Tests: rider_prepended_once_x5,
shield_drop_noops_lvbreak, cq_all_rearms_prepend, queue_full_no_prepend_loop.

## Stage C: default on, per class
After 3+ recordings and 100+ recoveries per class pass every bar. Pin the 20 test files that assert the
literal `addclearfull freestand stand` to raw; update balance-and-queueing.md, `.claude/AGENTS.md`
("`queue addclearfull` decides between a HOLD and a REPLAY") and basher README :150-181.

## Measure (kb_timing scoreboard)
Outdated attacks per queued attack <= 5% (raw: 15.8% Monk, 33.3% Infernal); refusals per recovery <= 0.1
(raw 0.77); `was added` <= 2; LVBASH run lines per `queue add` 0.95-1.0; watchdog requeues <= 1 per 100
recoveries; two LVBASH runs in one flush: 0; rounds per minute >= the class's raw baseline.

## Game lines owed before any class runs `alias` (UNVERIFIED, none in kb/raw)
1. `Running queued free command: LVBASH` (only LVFREE is captured; `kb_timing.py:1061` calls that form unproven).
2. The idle no-op body: does `echo` work as a player command, what does it print, does it print a run line?
3. `queue prepend free <alias>` reply, and whether it runs before an earlier `free` entry.
4. Order across `freestand` and `free` when both can run.
5. A second `queue add free lvbash` while one is queued.
6. Does a room move or death clear the queue?
7. The alias length limit (the 250-char probe, 003:311-314).
8. `[System]: Your queue is full` in kb/mechanics (22 raw rows, not written up).
9. Does `CLEARQUEUE BAL` / `CLEARQUEUE EQ` remove a HELD (refused) command? The reason: a piece the game refused off
   balance is held and runs before the alias at the next recovery (kb/mechanics/balance-and-queueing.md, "Answered by
   the group fight"), and `queue addclear` does not remove it. The raw round's addclearfull wiped it; the alias path
   clears nothing. A held `combo A` after a shield retarget to B runs into A's shield, and a held tentacle spent
   equilibrium at a target that was gone (rows 3239-3244 there). `CLEARQUEUE ALL` removes one (CONFIRMED there), but it
   deletes a queued shield, stand, `lvmove`, phial or DIAGNOSE too (review row 1); `clearqueue bal` would delete
   Extispicy's `queue addclear bal dissect`. With the answer, a target change could clear the held piece; it then needs
   a stamp of a held command that names the target (the deleted `bs.heldAt`, see the second batch below) as its gate.
10. `Alias "lvbash" will now execute: "<body>"` (the setalias echo; only the lvfree form is captured,
   ours/2026-11-02_122916_Antoninus.log:1951). With it, `bashSend.body` can be what the game HAS, not what we sent:
   see "Known limits", the server body.

## Unrelated, PLAUSIBLE
genrunning/004:166 says prone is handled by `queue addclearfull freestand stand`, but a `freestand` entry
waits while prone (balance-and-queueing.md, the 2026-11-24 capture). Stage A puts `lvbash` on `free`.

## Review fixes, second batch (2026-12-07, five reviews of 68d13d53)
Fixed, each with a test in `src_new/tests/test_bash_alias_round.lua` (or the named tools test):
- F1 (HIGH): the wade log's send side maps our alias as the run side does (`mnemosyne/020` aliasSent before lastCmd):
  `wade_log_pick_on_alias_run_line`, which loads the real decision log (034) and wade log (020).
- F2: `levilogin()` drops `ataxiaTemp.bashSend` (`login/001`): `login_drops_bash_state`. The fuller fix (also F4) is not
  built: record the server body from the `Alias "lvbash" will now execute:` echo (trigger 800, gagged today), so a lost
  setalias is seen at once and `ataxiaBasher_bashRan` stamps the Magi flood and gust clocks from the body the game ran,
  not the latest we sent. It waits for owed line 10.
- F3: `bound` and `daeggerimpale` in `BASH_FREE_STOPS`: `bound_stops_the_watchdog` (15 s bound: no add, no watchdog;
  paralysis as the control).
- T3 and L1: the 2 s reply window is gone. The wrapper counts each clear of ours that the game answers
  (`bashSend.clearsOwed`); `ataxiaBasher_bashQueueCleared` lets that many `cleared` lines pass and resets on the next.
  Every counted clear is answered: `queue addclearfull` and `cq all` with `All queued commands cleared.`
  (ours/2026-10-27_135412_Tabethys.log rows 7324-7328), `clearqueue free` and `queue addclear free` with `Queued free
  commands cleared.` (kb/mechanics/balance-and-queueing.md:224-226). Test `cleared_reply_counted`.
- L2: `ataxiaBasher_bashHeld`, `bs.heldAt` and `bs.ranAt` deleted (no reader). `bs.idleWhy` stays: the frozen hold's
  record reads it (003 `ataxiaBasher_bashIdle`), so its dedupe says it once.
- L3: a leftover state after a class change writes the no-op body: `stale_state_writes_idle`, `class_change_leftover_state`.
- A-1: `aconfig bashround alias|raw` refuses before GMCP names the class: `bashround_needs_a_class`.
- A-2: `aconfig bashround raw` on a class that was on alias writes the no-op body with no state: `raw_after_restart_writes_idle`.
- CM2: the basher off sends `clearqueue free` when our entry waits: `basher_off_clears_our_entry`, `disable_idles`.
- CM3: the DIAGNOSE wait's reason names owed line 4 on the alias path (behaviour unchanged): `diagnose_wait_reason`.
- CM5: `tryAttack`'s cooldown gate writes the no-op body for a hold already set: `cooldown_gate_idles_a_hold`.
- TT5: `tools/fightlog_import.py` counts `lvbash` (`test_the_bash_alias_is_a_round`); `tools/test_kb_timing.py`
  `test_the_bash_alias_splits_and_its_echo_counts`. TT6 and TT8: labels on the modelled game lines, `table.contains`
  restored. T5: the comment of trigger `clean-up/016` names 006_GAG.
- Skipped: TT7 (a negative case for `cast flood at 1 north`): FLOOD has no target form ("Syntax: CAST FLOOD", "Useable
  on: room", kb/raw/abadmin/elementalism_flood_726.txt:5,8); the targeted GUST case is in the test already.
- A-3: `aconfig bashround` stays out of the setup wizard (`misc_scripts/020_Setup_Wizard.lua`, item 15 lists only
  `aconfig rounds`) until the owed game lines are captured: a wizard item invites players to a path no fight has run.

## Known limits of stage A (documented, not built)
- The server body is a belief (F2, F4): `bashSend.body` is what we SENT. A setalias that never arrived is seen only at
  a login; the Magi cast clocks read our latest body. Owed line 10.
- A held piece survives a target change (CM1): owed line 9.
- A shield queued by the spike guard without a flush (`basher/001` `ataxiaBasher_queueShield(false)`) while a pull's
  hit waits (L4): the hold keeps the pull's body (`bashIdle`, "frozen"), so the hit stays in `free`. If `freestand`
  runs before `free` (owed line 4) the shield goes up and the pull's hit then drops it. UNVERIFIED.
- The watchdog never fires during a hold (L5): `ataxiaBasher_bashIdle` resets `readySince` on every held prompt, so
  1.5 s of ready time is counted only between holds. An entry lost during a long hold is queued again by the first
  round after it, only when that round's watchdog sees 1.5 s ready.
- The safety throttle (CM4, `genrunning/004`, `bashIdle("the safety throttle")`) writes the no-op body, so a queued
  swing runs nothing for the throttle's 2 s pause (`ataxiaBasher_throttleCheck`, `tempTimer(2.0, ...)`).
- Our clear's reply never comes (a dropped link): one reply stays owed, the next hand-typed `cq all` is taken as ours,
  and the watchdog queues the entry again after 1.5 s ready. A hand-typed `cq all` sent just BEFORE one of ours has its
  reply taken as ours and ours as the hand's: one extra `queue add` (owed line 5).
- The basher re-enabled within the reply time of its own `clearqueue free` (about 60 ms): that reply finds a new state
  with nothing owed and resets the new entry: one extra `queue add`.
