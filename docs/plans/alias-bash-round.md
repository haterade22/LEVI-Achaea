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
  (`body`, `queued`, `queuedAt`, `idleWhy`).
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
  target -> `clearqueue all` (as `ataxia_roundTargetChanged` 003:531).
- Trigger 800 gags the `lvbash` echo; `tools/kb_timing.py:1020` adds `lvbash` to `ROUND_ALIAS`.
- Tests: `src_new/tests/test_bash_alias_round.lua` (style of `test_round_send.lua`): flag_off_byte_identical,
  first_round_setalias_then_add, same_text_sends_nothing_x5, changed_text_setalias_only,
  run_line_requeues_once, clears_reset_flag, holds_write_idle_no_requeue, disable_idles,
  pull_uses_queue_add_lvmove, lvbash_not_a_move, trait_filter_on_body, cap_and_slash_fall_back_raw,
  watchdog_requeues_once, queue_full_resets, target_change_held_clears_all, roundRan_maps_LVBASH,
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

## Unrelated, PLAUSIBLE
genrunning/004:166 says prone is handled by `queue addclearfull freestand stand`, but a `freestand` entry
waits while prone (balance-and-queueing.md, the 2026-11-24 capture). Stage A puts `lvbash` on `free`.
