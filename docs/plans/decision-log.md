# Decision log: the system says what it chose and why

**Status:** Stage 1 BUILT (core, tab, importer, docs), not released (2026-11-28, branch `decision-log`, worktree `lv-why`, at version
4.7.533): the script, the send-wrapper hook, the `why` command, the live sink and the Magi first users, with tests. Stage
1 still needs its version bump and release, and the live checks (section "Stage 1", "Done and remaining"). The maintainer took
every default of the open questions (2026-11-28).

## The request

The maintainer, 2026-11-28: "I do want to review our code and identify and implement echos from the
system/AI/logic/thinking/brain to me to help me understand what is going on and why is it choosing this action. I want
to understand what the system is thinking while it queues and sends stuff. I want it to explain it to me in echos or
another form I can review with everything. Then we can keep these logs somewhere and learn from them." And: "Its all
about understanding its decision making. So that we can improve it."

His decisions: the scope is bashing, the tower (Mnemosyne: the swarm ladder, the Magi kite, the reflection stand, the
boon abilities) AND PvP offence. The live view is a new chat tab that always receives the lines, plus a command that
also sends them to the main window.

## What exists today (read in this run)

- **No central record.** Reasons are spread over echoes and over helpers that return `false, why`:
  - the swarm: `S._echo` (`mnemosyne/009_Swarm_Tactics.lua:149`), `S._tacticalGo(dirShort, why)` (`:883`), the tick
    (`S.onTick`, `:2463`);
  - the kite: `K.wanted` returns `false, why, say` (`mnemosyne/018_Magi_Kite.lua:277-319`), `K.tryStart` prints
    "not kiting: <why>" once per reason (`:349-358`), `K.stop(why)` (`:369`), `K.flyWhyNot` (`:224`), `K.castReady`
    (`:162`);
  - the reflection stand: `say`/`sayOnce` (`basher/017_Magi_Reflection.lua:71-81`), `ataxiaBasher_magiReflectHolds`
    returns `false, why` (`:197-290`), `ataxiaBasher_magiReflectRound` returns `"hold"|"cast"|"attack", what`
    (`:304-320`), the stop reason kept on `ataxiaTemp.magiReflectCoolWhy` (`:185`);
  - the explorer: `mnem explore why` (`mnemosyne/003_Commands.lua:92`, `:275`);
  - the basher: `ataxiaBasher_shieldRefusedSay` (`basher/001_Bashing_Functions.lua:337`), the `[DBG]` echoes of
    `ataxiaBasher_tryAttack` behind `ataxiaBasher_debug` (`genrunning/004_Autobashing_Functions.lua:114-135`);
  - Magi PvP: `magi.offense.debugEcho` (`levi_scripts/mage/004_Magi_Offense.lua:116`, used at `:927`).
- **The fight log has no "why" column.** The survey said it had one at `misc_scripts/026_Fight_Log.lua:281`. That line
  is the header's last field: the reason the RECORDING started ("started by hand", the attacker), not the reason for an
  action (`:276-286`). The fight log records what we sent (`>` rows from `sysDataSendRequest`, `:191`, `:357`) and
  what the game said, never why.
- **Every command the package sends passes one place.** `misc_scripts/031_Traits.lua:235-250` wraps `send`: the trait
  filter, then the prone-shield filter (`ataxia_proneShieldFilter`, `ataxia/003_Queueing_Related.lua:678`, which DROPS a
  round and returns `""`), then the round shim (`ataxia_roundDeliver`, `:337`), then `ataxia_rawSend`. So "what
  actually went out" and "what a filter dropped, and why" can be read in one place for every system.
- **The basher's decision root is `ataxiaBasher_attack`** (`basher/001_Bashing_Functions.lua:132`). It reads the
  danger level once (`:175`), then flee (`:177`), wait (`:182`), player flee (`:185`), diagnose (`:188-192`), shield
  (`:197-209`), the prone-shield hold (`:215-218`), and the attack (`:221-239`). It has 7 callers besides the attack
  loop (`genrunning/004:208`; `basher/001:425`, `:455`, `:3085`; `basher/015_Two_Hand_Raze.lua:383`; triggers
  `723_Stun_Gone.lua:45`, `362_Shikudo_Bashing_Error.lua:41`), so a record must start inside it, not in one caller.
- **`ataxiaBasher_assembleAttack`** (`basher/001:1881-2100`) holds most of the round's choices: the wand of reflection
  (`:1887-1919`), Maran (`:1926-1945`), the reflection stand (`:1951-1959`), gold, bloodshield (`:1987-2025`), the card
  draw (`:2030-2034`), an affliction gate with NO message when it closes (`:2036`, the `elseif` at `:2090-2096` sends
  only a card), the class cure round (`:2040-2048`), the riders (stare, belch, soulstorm, `:2052-2078`), the class
  round (`:2079`), the swarm decorator (`:2083-2087`) and the send (`:2088`).
- **`ataxiaBasher_dangerLevel`** (`basher/001:626-732`) has 12 returns and returns only the level. It is a query
  with two callers: `basher/001:175` and the Depthswalker keeper (`basher/002_Class_Bashing.lua:1375-1376`), and the
  tests name it on 70 lines. A record goes at the consumer (`:175`), never inside the query, or the keeper's call
  makes a second record.
- **A class round is an if/elseif ladder** that returns one command. The Magi round (`basher/002:2622-2686`) is the
  model: the order of the branches IS the priority. Some rungs are helpers that return `""` when they refuse
  (`ataxiaBasher_magiHellfumes` `:2491`, `_magiMasterOfFour` `:2514`, `_magiQuake` `:2535`,
  `_winterDeepfreeze` `:2474`, `_magiTowerStormhammer` `:2590`); one already returns a reason
  (`ataxiaBasher_magiKiteHit` returns `"", why`, `:2606-2620`). A helper is often called twice (once in the
  condition, once in the body: `:2654`, `:2660`). The class round has one call site (`basher/001:2079`; grep of
  `bashingFuncs` in `scripts/` and `triggers/`).
- **PvP has no shared send helper, but it has three shared points** (section "PvP dispatch" below).
- **Chat tabs are data.** `gui_stuff/002_Map_and_Chat.lua:138-144` and `gui_stuff/005_Small_Map___Small_Chat.lua:116-122`
  list `{"All", "City", "Clans", "Misc", "Order", "Party", "Tells"}`; the loop at `002:180-211` builds a tab label,
  a window and a MiniConsole `ataxiagui.Chat[<tab>.."center"]` for each. The header is an HBox (`002:151-155`), so an
  eighth tab narrows the others. `ataxiagui` is not saved (ADR 001). With `ataxia.usegui == false` the consoles may not
  exist (`003_Chat_Capture_Things.lua:56`).
- **The fight log is the model for the file.** It buffers rows and appends them every 2 s with `io.open(path, "a")`
  (`026:104-129`), creates its folder with `lfs.mkdir` (`:265`), keeps state and handler ids on `ataxiaTemp`
  (`:70-75`, `:347-366`), and has an importer, `tools/fightlog_import.py`, with a test (`tools/test_fightlog_import.py`,
  CI row `fightlog-test` in `tools/ci_steps.json:28`).
- **Load order.** `misc_scripts` loads before the basher, the tower and the class scripts (`src_new/scripts/_groups.yaml:136-137`
  against `:289` onward), so a new `misc_scripts` file is defined before any caller runs. Callers still call it
  nil-safe (the "nil callee" trap).

## The design

### 1. Names

CLAUDE.md, "Code Conventions": a public function is `<prefix>_camelCase`, a module table is camelCase. So:

- the module table **`ataxiaWhy`** (functions only; never saved: only `ataxia` and `ataxiaBasher` are saved);
- the one-shot entry **`ataxia_decision(system, action, why, opts)`** for a decision that is one line;
- the session state **`ataxiaTemp.why`**;
- the saved settings **`ataxia.settings.why`**;
- the script `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/034_Decision_Log.lua` (034 is free; the folder
  ends at 033).

The outline's `ataxiaDecision(...)` does not fit the naming rule; `ataxia_decision` does the same job.

### 2. The record

| Field | What | Example |
|---|---|---|
| `id` | a counter for this session | `412` |
| `t` | `getEpoch()` when the frame opened | `1764345678.123` |
| `sys` | who decided: `basher`, `danger`, `swarm`, `kite`, `reflect`, `explore`, `cure`, `pvp` | `basher` |
| `pick` | the option chosen and why (one) | `hellfumes: the Evocation of Fire proc is ready, 4 denizens here` |
| `skip` | the options passed over, each with its reason, in ladder order | `masteroffour: on cooldown 12s; quake: no boon` |
| `hold` | set instead of `pick` when the decision is to send nothing, with the reason | `a reflection stands: no attack until a blow takes it` |
| `sent` | what the send wrapper let out while the frame was open (filled by the wrapper, not by the caller) | `queue addclearfull freestand stand;cast hellfumes` |
| `dropped` | what a filter removed, with the filter's reason | `prone-shield hold: a stand is queued ahead of the shield` |
| `facts` | a small snapshot taken when the record is NEW | `hp=62 mp=80 eq=1 bal=1 den=4 tgt=12345 room=91234 shield=0 prone=0 class=Magi` |
| `n`, `last` | how many times the same decision repeated, and when it was last seen | `n=14 last=+9.2s` |

`sent` comes from the wrapper on purpose. "A status display that prints BEFORE the send is not evidence of a send"
(`.claude/AGENTS.md`, "Silent gates", rule 1): the `[BM ...]` block reported 89 preps while 10 commands went out. So
the record never says "sent X" because the caller said so; it says what the wrapper saw. A frame that closes with no
`sent`, no `dropped` and no `hold` is written as `hold: nothing was sent and no reason was given`. That turns every
silent `return` into a visible gap that names its system ("Zero is an answer; silence is not").

### 3. The API (one line at each call site)

```lua
-- A frame: one round of one system. Opening a frame closes a stale one of the same system.
ataxiaWhy.open(system, facts)        -- facts: optional table of extra facts (kite phase, swarm state, ...)
ataxiaWhy.skip(name, why)            -- an option passed over
ataxiaWhy.pick(name, why)            -- the option chosen
ataxiaWhy.hold(why)                  -- the decision is to send nothing
ataxiaWhy.close()                    -- optional: a frame also closes at the end of the Mudlet pass
-- One line, for a decision that is not a ladder (the kite starts, a stand ends, a flee):
ataxia_decision(system, action, why, opts)   -- opts.skip = { {name, why}, ... }, opts.facts = {...}
-- From the send wrapper only:
ataxiaWhy.onSent(line)               -- after every filter, before ataxia_rawSend
ataxiaWhy.onDropped(filter, why, line)
```

Rules for the API:

1. **No-op when off, and never throws.** Each function starts with `local w = ataxiaTemp and ataxiaTemp.why; if not
   (w and w.on) then return end` and runs its body in `pcall`. A fault in the log prints once per session
   ("decision log fault: <err>; the log is off until `why on`"), turns the log off, and never reaches the round.
2. **Frames close by themselves.** `open` arms one `tempTimer(0, ...)` closer if none is armed, so every frame closes at
   the end of the current pass. A function with 15 returns needs no `close` at each one ("Spend/consume logic belongs
   at a wrapped consumption point, not at each `return`", `.claude/AGENTS.md`). A frame left open by an error is closed
   by the next `open` of the same system as `hold: the round stopped before it finished (an error?)`.
3. **One frame per system, at most 4 open.** `skip`/`pick`/`hold` go to the newest open frame. A helper called with no
   frame open records nothing. A frame for a fifth system is refused and counted, never allocated.
4. **Within a frame a name appears once.** A helper called twice (the condition and the body, `basher/002:2654`,
   `:2660`) overwrites its own entry. The skip list keeps at most 16 entries.
5. **A pure query never records.** `ataxiaBasher_dangerLevel` gets a second return value, the reason; its consumer
   (`basher/001:175`) records. Lua drops a second return in `local x = f()` and in any argument but the last, so the
   tests' calls do not change (check: `git grep -n "dangerLevel()" src_new/tests` before the change; a call in the LAST
   argument position passes the reason as an extra argument).
6. **The ladder above the pick.** A rung tested in an inline condition (`if ataxiaBasher.shielded then`) records nothing
   when it is false. A class registers its ladder once, at load: `ataxiaWhy.ladder("basher.Magi", {"bloodboil",
   "erode", "masteroffour", "hellfumes", "quake", "flood", "gust", "kite", "deepfreeze", "elemental surge", "tower stormhammer",
   "stormhammer", "horripilation"})`. The record and `why` then show each rung above the pick with its skip reason, or
   `not taken (no reason recorded)`. That is honest about the gap, and it costs nothing per prompt.

### 4. De-duplication

The basher re-builds and re-sends `queue addclearfull` on each prompt and every 0.3 s (`genrunning/004:116-135`).

- At close, the frame gets a key: `sys | pick-or-hold name | skip names | sent text | dropped filter`. The reasons and
  the facts are NOT in the key: they hold numbers (health, seconds) that change on every prompt.
- Same key as the last record of that system: `n = n + 1`, `last = now`, the newest reasons replace the stored ones (so
  `why` shows the current numbers). Nothing is written, nothing is printed. Since 2026-11-30 only within `repeatGap`
  seconds (setting, default 10) of the last repeat: an older twin is a new key's record (the README has the incident).
- A new key: the old run is written as `R <id> x<n> <seconds>s` (when `n > 1`), and the new record is written and
  printed.
- The facts snapshot is built only for a new key, so a repeat costs one string compare.
- A flapping pair (A, B, A, B) is not merged: each flip is a decision, and a flip loop is exactly what the log is for.
  The file cap (section 6) bounds it.

### 5. The live view

- **The "Why" tab.** Add `"Why"` to both tab lists (`gui_stuff/002_Map_and_Chat.lua:139`,
  `gui_stuff/005_Small_Map___Small_Chat.lua:117`). The loop builds it like the others. Decision lines go ONLY to
  `ataxiagui.Chat.Whycenter`, never to `All` (they would bury the chat). Writes are nil-safe: no GUI, no tab, no line.
- **One line per new record**, pure ASCII, cut to the tab's width (about 60 characters at font 8 in a 411-px window;
  measure in game):
  `14:02:11 basher  hellfumes <- proc ready, 4 here | skip: master of four (cd 12s)`
  `14:02:14 kite    HOLD <- health 41% is above the escape line 35%`
  `14:02:19 basher  DROPPED by prone-shield hold <- a stand is queued ahead of the shield`
  Colour per system with cecho tags; the text stays ASCII (non-ASCII is replaced with `?` at record time).
- **The main window, by switch.** `why main on|off` (saved, default off). The line goes to the main window through
  `ataxiaEcho`, deferred to one `tempTimer(0)` batch per pass. Reason: an echo inside a trigger pass that also calls
  `deleteLine()` and `send()` printed as one row since Mudlet 5.1.0 (memory `bug-patterns.md`, "deleteLine() + echo +
  send() in one trigger pass"), and the prompt pass sends.
- **Existing alerts stay where they are** (section 9).

### 6. The file

- Folder `getMudletHomeDir() .. "/decisions"`, made with `lfs.mkdir` as `026:265` does.
- One file per session: `<YYYY-MM-DD>_<HHMMSS>_<Class>.log`, opened at the first record after load. A reload
  (SYSUPDATE) keeps `ataxiaTemp.why.path` and writes `# reloaded, version <v>`. A login, a class change or a new day
  starts a new file.
- Rows, in the fight log's shape (`<HH:MM:SS.mmm> <kind> <text>`, `026:24-31`) so one reader handles both:
  ```
  # LEVI decision log | version 4.7.540 | started 2026-11-28 14:02:00 | class Magi
  # rows: D record, R repeat run, # note. D fields: id sys | pick|hold | skip | sent | dropped | facts
  14:02:11.204 D 412 basher | pick hellfumes: the proc is ready, 4 denizens here | skip masteroffour: on cooldown 12s; quake: no Quake boon | sent queue addclearfull freestand stand;cast hellfumes | facts hp=62 mp=80 eq=1 bal=1 den=4 tgt=12345 room=91234 class=Magi
  14:02:20.410 R 412 x14 9.2s
  ```
  Fields are split on ` | `; a `|` inside a reason becomes `/`, a line break becomes a space.
  Since 2026-12-04 the file also has `E` (one main-window echo line) and `e` (an echo repeat run) rows, and the
  second header row names them; their format's home is `.claude/projects/decision-log/README.md`, "The echo rows".
- Rows are buffered and appended every 2 s by one re-armed timer, armed only while the buffer is not empty (a guarded
  start with its guarded stop: "A guarded start with an unguarded stop is not a pair", `.claude/AGENTS.md`).
- **Caps.** 5 MB per file, then a new part (`..._part2.log`); 20 MB per day in all, then the file stops with a `#`
  row and one echo, and the tab keeps running. The ring for `why` keeps the last 200 records (a fixed array, index
  modulo 200). No table on `ataxiaTemp.why` grows without a bound: the frames (4), the ring (200), the skip list (16 per
  frame), the buffer (flushed every 2 s; dropped with a note past 2000 rows).
- `why file off` (saved) stops the file; the tab and `why` still work.

### 7. The `why` command

New alias `src_new/aliases/levi_ataxia/for_levi/levi_062424/configs/038_Why.lua`, regex `^why(?: (.+))?$` (no alias
with `^why` exists in `src_new/aliases`; whether the game has a WHY command is UNVERIFIED: check `HELP WHY` before Stage 1).

| Command | Does |
|---|---|
| `why` | the newest record of each system that decided in the last 60 s, in full: pick, every skip with its reason, the rungs not taken, sent or dropped, the facts, the repeat count |
| `why <n>` | the last n records (n up to 50), one line each |
| `why <system>` | the last 10 records of that system, in full |
| `why on` / `why off` | the whole log (saved; default on) |
| `why main on|off` | copy the lines to the main window (saved; default off) |
| `why file on|off` | the file (saved; default on) |
| `why status` | on/off of each part, the file path and size, records this session, frames refused, faults |

Output is printed with `ataxiaEcho`; the alias runs outside a trigger pass, so no deferral is needed.

### 8. The importer

`tools/decision_import.py`, built like `tools/fightlog_import.py` (`:1-40`):

- finds `<profiles>/*/decisions/*.log`, copies new ones to `kb/raw/logs/decisions/` (copy, never move; the same content
  is skipped), `--dry-run` copies nothing;
- prints a summary per file: records per system, the 10 most frequent picks and holds, the longest repeat runs, every
  `dropped` row, every "no reason was given" hold;
- `--fight <fightlog>` prints one time-ordered view of a fight log and the decision rows of the same minutes, matching
  on the date in the file names and the `HH:MM:SS.mmm` stamps (both come from `getEpoch()`), so a decision is read next
  to the game lines around it. It writes nothing.

Decision rows are NOT written into the fight log. `tools/kb_timing.py:606` reads "the next row" (`log[j + 1].kind ==
"line"`), so an extra row kind between a line and its neighbour would change what it finds in new logs.

### 9. Which existing echoes go through the new function

One voice means: every echo that ANNOUNCES A CHOICE also makes a record. An alert that needs the player's eyes now
stays in the main window as well.

| Echo | What happens |
|---|---|
| `K.tryStart` "not kiting: <why>" (`018:349-358`), `K.start` banner (`:331-346`), `K.stop(why)` (`:369`) | record (`kite`); the banner stays in the main window, the "not kiting" line moves to the tab only |
| reflection `say` / `sayOnce` (`017:71-81`), "STAND ENDED" (`:186`) | record (`reflect`); STAND ENDED stays in the main window |
| `S._tacticalGo(dir, why)` (`009:883`) | record (`swarm`), action = the move |
| `S._echo` (`009:149`) | unchanged in Stage 1; Stage 2 sorts its call sites into choices (record) and status (stay) |
| `ataxiaBasher_shieldRefusedSay` (`001:337`), `ataxia_proneShieldHeldSay` (`003:650`) | record (`danger` / dropped); the main-window line stays (it is a defence failing) |
| `[DBG]` lines of `ataxiaBasher_tryAttack` (`genrunning/004:116-135`) | record as holds (`basher`) and remove the `[DBG]` echoes in Stage 2: the log replaces the hidden switch. Open question 6 |
| `magi.offense.debugEcho` (`mage/004:116`) | record into the `pvp` frame in Stage 4 |
| EMERGENCY wand, CLASS CHEESE INCOMMING, MAGI KITE banner, flee messages | stay in the main window AND record |
| `mnem explore why` (`003_Commands.lua:275`) | stays: it answers "why is the sweep not moving NOW", a query, not a record |

## PvP dispatch (what the survey asked for)

There is no shared PvP send helper (`ataxia_queueChain`, `ataxia/003:539`, is for movement; `ataxia_setChainAlias`,
`:520`, builds its alias). `addclearfull` in `levi_scripts` is in 6 class folders only (apostate, bard, dwb_runie,
mage x2, pariah, rw_2h); the other classes send `queue addclear ...` or raw. But a PvP round has three shared points:

1. **The press.** The six attack aliases call a per-class dispatcher by `gmcp.Char.Status.class`:
   `zz` (`aliases/.../152_First_Attack_(All_Classes).lua`), `xx` (`155_Second_Attack`), `cc` (`156_Third_Attack`),
   `vv` (`153_Fourth_Attack`), `sr` (`154_Group`), `srr` (`157_Scytherus`).
2. **`combatQueue()`** (`ataxia/003_Queueing_Related.lua:17-98`), the prefix most rounds start with, called from 45
   files in `levi_scripts` (grep -l `combatQueue()`). It makes four choices itself: Deliverance (`:22-31`), the cheese
   shield (`:38-62`), parry (`:72-76`), the chase step (`:78-95`).
3. **The send wrapper** (`misc_scripts/031:237-249`), which every class's line passes.

The dispatchers (the entry of each class's offence):

| Class | Entry | File |
|---|---|---|
| Apostate | `apostate.dispatch()` | `levi_scripts/apostate/015_CC_Apostate.lua:696` |
| Blademaster | `bmd()`, `bmdq()`, `bmbs()`, `blademaster.run()` | `blademaster/005_CC_BM_Ice.lua:1026`, `:1308`, `:1648`, `:776` |
| Depthswalker | `depthswalker.dispatch()` | `depthswalker/015_CC_Depthswalker.lua:938` |
| Runewarden DWB | `dwbRunie.dispatch()` | `dwb_runie/001_DWB_Runie_Logic.lua:660` |
| Runewarden 2H | `rw2h.dispatch()` | `rw_2h/001_RW_2H_Logic.lua:426` |
| Infernal DWC | `infernalDWCVivisect()`, `infernalDWC2LVivisect()`, `infernalGroupLockAttack()` | `dwc/001_Infernal_DWC_Vivisect.lua:955`, `dwc/002_Infernal_DWC_Vivisect_2L.lua:914`, `dwc/002_Infernal_Group_Lock.lua:282` |
| Magi | `magi.offense.dispatch()`, sends in `magi.offense.sendAttack` | `mage/004_Magi_Offense.lua:934`, `:921-928` |
| Psion | `psion.dispatch()` | `psion/001_Levi_Psion_Logic.lua:394` |
| Serpent | `serp_ekanelia_offense(groupPress)` | `serpent/002_Serpent_Offense.lua:2809` |
| Shaman | `shamanOffense.dispatch()` | `shaman/028_Shaman_Offense.lua:1083` |
| Monk Shikudo | `shikudo.dispatch()`, `shikudo.dispatchMind()`, `shikudoLock.dispatch()` | `shikudo/006_CC_Shikudo_Dispatch.lua:1616`, `011_Shikudo_Telepathy.lua:338`, `007_CC_Shikudo_Lock.lua:596` |
| Monk Tekura | `tekura.dispatch.run()`, `tekura6.dispatch.run()` | `tekura/001_Tekura_Offense.lua:528`, `tekura/002_Tekura_6Limb_Offense.lua:682` |

Not covered: rounds that start from a prompt or a timer rather than a press (`blademaster.retryTick` is named in a
comment at `ataxia/003:42-44`; I did not list the others), and Bard, Pariah, Alchemist, Occultist, Sylvan, Jester PvP
(no row in the six aliases). Stage 4a lists them before it starts.

**Least intrusion for PvP (Stage 4a, every class at once, no class file touched):**

- each of the six aliases opens a frame at its top: `if ataxiaWhy then ataxiaWhy.open("pvp", {press = "zz"}) end`;
- `combatQueue()` opens a `pvp` frame when none is open (the prompt- and timer-driven rounds), and records its own four
  choices (Deliverance, cheese, parry, chase) as skips or picks;
- the send wrapper fills `sent` / `dropped`; the frame closes at the end of the pass.

That alone gives, for every class: "pressed zz -> sent <round>", or "pressed zz -> nothing was sent and no reason was
given". The second line is the one that finds a silent guard, such as `magi.offense.dispatch` returning with no word
when balance or equilibrium is down (`mage/004:940-945`).

**Stage 4b, class by class:** the dispatcher's guard returns become `ataxiaWhy.hold(<reason>)`, the chosen
affliction, venom, limb or mode becomes `pick`, and the selection helpers record `skip` at their refusals.

## Stages

Every stage is one version, released by the release order in CLAUDE.md. Every stage has the same invariant: **a record
call never changes a return value, a send or a state.** Each stage's tests include an equivalence test: the same round
with the log on and off sends the same text.

### Stage 1: the core, and the Magi tower as its first user

**Tier:** Opus/high for `034_Decision_Log.lua` and the send-wrapper hook (it sits on every send; a throw there stops all
play; project default for the shared core). Sonnet/medium for the tab, the alias, the importer and the docs, from this
plan.

Order:
1. `misc_scripts/034_Decision_Log.lua`: `ataxiaWhy`, `ataxia_decision`, frames, de-dup, ring, file, caps, settings
   (`cfg()` with `or` defaults, as `026:61-68`), handler ids on `ataxiaTemp` killed on reload (as `026:347-353`), the
   full shape of `ataxiaTemp.why` at load ("login-only globals").
2. `misc_scripts/031_Traits.lua:237-249`: `ataxiaWhy.onSent(out)` before `ataxia_rawSend`; `onDropped` where a filter
   returns `""` (trait filter: "no trait"; prone-shield filter: its hold reason). Each call nil-safe and in `pcall`.
3. `gui_stuff/002_Map_and_Chat.lua:139`, `gui_stuff/005_Small_Map___Small_Chat.lua:117`: the `"Why"` tab.
4. `aliases/.../configs/038_Why.lua`: the `why` command.
5. First users (Magi in the tower):
   - `basher/001:132` `ataxiaBasher_attack`: `open("basher")`; `hold` at the flee, wait, player-flee, diagnose, shield
     and prone-hold returns (`:177-218`), with the danger reason (step 5 of the API rules).
   - `basher/001:1951-1959`: the reflection stand's `hold` / `pick` with its reason.
   - `basher/002:2622-2686` `ataxiaBasher_magiBashing`: `ataxiaWhy.ladder("basher.Magi", ...)` at load, `pick` in each
     branch, `skip` at each `return ""` of the five helpers named above (each helper's comment already states the
     reason).
   - `basher/017`: `ataxiaBasher_magiReflectStop` (`:179`) and the `false, why` returns of `_magiReflectHolds`
     (`:197-290`) become `ataxia_decision("reflect", ...)`.
   - `mnemosyne/018`: `K.tryStart` (`:349`), `K.start` (`:331`), `K.stop` (`:369`), `K.onCast` (`:491`) and the
     fly-or-step choice in `K.step` (`:690`).
6. `tools/decision_import.py`, `tools/test_decision_import.py`, a row in `tools/ci_steps.json`.
7. Tests (below). 8. Docs (below). 9. CHANGELOG, version bump.

**Risks:** a fault in the wrapper hook stops every send (so `pcall` plus a one-time off switch); the eighth tab looks
cramped (check in game; fallback: a tab label "?" or a smaller font); `ataxiaBasher_attack` runs on every prompt (the
off path is one table read; the on path allocates nothing on a repeat).

#### Done and remaining (2026-11-28)

DONE (not released, no version yet):

- `misc_scripts/034_Decision_Log.lua`: `ataxiaWhy`, `ataxia_decision`, frames (open / skip / pick / hold / close /
  useLadder, closed by one `tempTimer(0)`), de-dup, the 200-record ring, the facts, the file with its caps, the fault
  rule, reload safety, `cfg()` with `or` defaults. Its header comment holds the rules and the file format.
- `misc_scripts/031_Traits.lua`: `whyHook` in the wrapper (`:269` `onSent`; `onDropped` at each filter's `""`).
- `aliases/.../configs/038_Why.lua`: the command. No `WHY` game command was found in `kb/` (a grep of the word in
  `kb/`; only prose in `kb/raw/` logs); the game itself is UNVERIFIED (`HELP WHY` in game).
- `ataxiaWhy.emit(head, body, colour)`: the live sink. It writes to `ataxiagui.Chat.Whycenter` when that exists.
- First users: `basher/001` `ataxiaBasher_attack` (`:262`, body in `attackRound` `:144`) and the reflection stand in
  `assembleAttack` (`:1984`); `basher/002` the Magi ladder (`:2657`) and the `refuse(...)` skips of its helpers;
  `basher/017` (`:187` stop, `:207` holds); `mnemosyne/018` (`K.start` `:337`, `K.tryStart` `:358`, `K.stop` `:381`,
  `K.onCast` `:506`, the step instead of the fly `:715`).
- Tests: `src_new/tests/test_decision_log.lua` (33), and decision-log cases added to `test_magi_reflection.lua` (the
  REAL round through the REAL wrapper, log on vs off), `test_magi_tower_kite.lua`, `test_prone_shield_hold.lua`. Each
  was broken back.

DONE since (2026-11-28, still not released; version v4.7.535 is named in the CHANGELOG entry):

- Step 3, the tab: `"Why"` is the eighth entry of `ataxiagui.Chat.tabs` in `gui_stuff/002_Map_and_Chat.lua:139` and
  `005_Small_Map___Small_Chat.lua:117`; the existing loop builds `ataxiagui.Chat.Whycenter`. Nothing mirrors it to "All"
  (`003` feeds All per named channel). The tab list is built from code on each load and is not saved, so no migration.
- Step 6, `tools/decision_import.py`, `tools/test_decision_import.py` (8 tests), CI row `decision-import-test`.
- Step 8, the docs: `.claude/projects/decision-log/README.md`, `kb/README.md` (Capture tools), `README.md` (`why`
  commands), one row in the CLAUDE.md "Where Things Are" table, pointers in `.claude/classes/magi.md`, the basher README
  and `mnemosyne/08-magi-kite.md`. Step 9, the CHANGELOG entry (the version bump itself is not done).
- A Lua test that the Why console receives the line and that a missing tab throws nothing (already in the live-view
  tests of `test_decision_log.lua`), and that both GUI builders list the tab.

REMAINING for Stage 1: the version bump and the release (`/version-bump`, the release order in CLAUDE.md). Then the live
checks: the tab's width (eight tabs in the HBox), the colours, `HELP WHY`.

FOR STAGE 2 (deviation 6): the "not kiting" echo stays in the main window next to the record, as built. When Stage 2
sorts the call sites of `S._echo` into choices and status, move that echo to the tab only, now that the tab exists.

Where the build differs from the design above (each is the build's choice; the sections above are not rewritten):

1. **The key** holds the pick's or the hold's reason with its digits masked, not the names alone. A hold has no name,
   and one `ataxia_decision("kite", "hold", ...)` covers about 15 reasons; with names only, "not kiting: Prey" and
   "not kiting: a recovery owns it" would be one record. Skip reasons stay out of the key.
2. **The ladder** is passed where it is used, `ataxiaWhy.useLadder("basher.Magi", MAGI_LADDER)` (a table local to
   `basher/002`), not registered at load: no load-order dependency on 034. Skips below the pick are dropped and the
   rest are sorted into ladder order at close. The inline rungs (erode, elemental surge, the old stormhammer branch,
   bloodboil) record their reasons at the top of the round, so the Magi round has no "not taken" gaps.
3. **The main window** prints a coloured head through `cecho` and the body through `echo`, not `ataxiaEcho`:
   `ataxiaEcho` reads `<...>` as colour tags and ate the `<-` of a line. Still one `tempTimer(0)` per pass. `why`
   prints the same way.
4. **The tab line is not cut** (`ataxiaWhy.TAB_WIDTH = 0`): a cut loses the skip reasons, and a MiniConsole wraps.
   Set it after the in-game look.
5. **The reflection stand** records its start, its end (`stop`, or `yield` with the cool) and the refusals made while
   health is under the line. The other `false, why` returns of `ataxiaBasher_magiReflectHolds` (not a Magi, no
   denizen, health above the line) are asked by three callers on every prompt and decide nothing: not recorded.
6. **"not kiting" stays in the main window** as well as the record, until the tab exists to carry it.
7. **The danger reason (API rule 5) is Stage 2.** Stage 1's holds say "the danger level says flee / wait / shield";
   `ataxiaBasher_dangerLevel` is not changed.
8. **`ataxiaBasher_attack` closes its own frame**: its body is the local `attackRound`, and the global opens the
   `basher` frame, runs it, and closes the frame, so a send of a later handler in the same pass is not counted as the
   round's. Its early holds (swarm, bard compose, phial, dissect, escape mode, the kite's step) are recorded too.
9. **A fault** turns the log off for the session (not the saved setting); `why on` or a reload turns it on again.
10. **A drop with no frame open** (a PvP round today) is not recorded: the wrapper records only into a frame.

### Stage 2: the basher's shared decisions and the swarm ladder

**Tier:** Sonnet/medium for the basher (the sites are named here); Opus/high for the swarm ladder (`S.onTick`,
`009:2463` onward, about 500 lines of exemptions and owners; combat mechanics).

- `basher/001:626-732` `ataxiaBasher_dangerLevel`: a reason as the second return at each of its 12 returns.
- `basher/001:1881-2100` `ataxiaBasher_assembleAttack`: wand, Maran, bloodshield, card, cure round, the affliction
  gate (today silent at `:2036`/`:2090`: it becomes `hold("gated: <the affliction>")`), riders as skips/picks, swarm
  decorator.
- `basher/001:317` `queueShield`, `:1744` `executeFlee`, `:1811` `checkFleeRecovery`, `:1858` `checkPlayerFlee`.
- `genrunning/004:116-235` `tryAttack` gates as holds; remove the `[DBG]` echoes (open question 6).
- `genrunning/002:99` `search_targets`: the target chosen and the ones passed over (one `ataxia_decision("target", ...)`
  per change of target, not per prompt).
- `mnemosyne/009`: `S._tacticalGo` (`:883`), the ladder's steps in `S.onTick`, panic (`:1662`), seclusion (`:1773`),
  tincture (`:1647`), re-entry (`:1426`), pull (`:1196`), last stand; and sort `S._echo`'s call sites.
- `can(x)/003_Lock_breakers.lua:546` `ataxia_loadCureRound`: the class cure at 3 afflictions, as `cure`.

**Risks:** the swarm has many early returns and owners ("A pause is three questions, not one", `.claude/AGENTS.md`);
a misplaced call that is not a pure statement could change flow. Every change is one added statement; the review
checks that no `return` moved.

### Stage 3: every other class's basher round

**Tier:** Sonnet/medium, one class per commit, following the Magi pattern; Haiku/low is too weak here because each
helper's refusal reason must be read from its code.

`basher/002_Class_Bashing.lua`: Dragon (`:31`), the elementals (`:403-440`), Alchemist (`:477`), Apostate (`:510`), Bard
(`:842`), Blademaster (`:903`), Depthswalker (`:1654`), Infernal (`:2052`), Jester (`:2277`), Monk (`:3052`),
Occultist (`:3173`), Pariah (`:3182`), and the rest of the file after `:3182` (not read in this run). Order: the classes
the maintainer bashes with first (open question 7).

**Risks:** all classes are in one 4497-line file, so parallel sessions conflict on rebase (different regions; small).

### Stage 4: PvP offence

- **4a, every class at once** (Sonnet/medium): the six aliases, `combatQueue()` (`ataxia/003:17-98`), the lock-breakers
  (`can(x)/003:158` `ataxia_lockBreak`, `:375` `ataxia_breakLock`), and the list of prompt- or timer-driven rounds.
- **4b, class by class**: Opus/high for the lock classes whose choice of affliction is the whole decision (Serpent,
  Shikudo, Apostate, Shaman, Depthswalker); Sonnet/medium for the others. Each: guard returns as holds, the pick, the
  helpers' skips.

**Risks:** PvP rounds fire within tight timing; the record must not delay a send (it runs after the wrapper's filters
and before `ataxia_rawSend`; keep it at a few table writes and no string building on a repeat). A `pvp` frame opened by
`combatQueue()` from a non-PvP path (it is called by `algedonic_defense_1.0/001_Anti_Priorities.lua`) would record that
too; Stage 4a checks each caller.

### What can run in parallel

- Stage 1 first, alone: everything after it calls its API.
- After Stage 1: Stage 2 (basher/001, genrunning, mnemosyne/009), Stage 3 (basher/002) and Stage 4a (aliases,
  ataxia/003, can(x)/003) touch different files and can run in three sessions. Stage 2 and Stage 4a both touch
  `can(x)/003` (the cure round and the lock-breakers, different functions); a rebase handles it.
- Stage 4b classes can run in parallel with each other (different folders) once 4a is on main.
- Each stage takes its own version; the release order's tag checks (CLAUDE.md, step 2) settle the numbers.

## Tests

All Lua test files share one Lua state: each file restores every global it replaces (`CONTRIBUTING.md`, "Tests"; the
before/after `_G` pattern of `src_new/tests/test_fight_log.lua:9-10`). Each test is broken back: revert the change and
see it fail.

- **`src_new/tests/test_decision_log.lua`** (Stage 1), loading the real `034_Decision_Log.lua`, with `getEpoch`,
  `tempTimer`, `io` folder mocked as `test_fight_log.lua:12-50` does:
  off: no record, no table growth, no timer; a frame gives one record with pick, skips, facts; the same decision 20
  times gives one `D` row and one `R x20` row; a changed reason with the same names is a repeat; a fifth system is
  refused; a frame left open is closed as "stopped before it finished"; a caller error inside a frame does not throw
  out of `skip`/`pick`; a fault in the log turns it off once with one echo; the ring keeps 200; the file cap writes the
  `#` row and stops; non-ASCII becomes `?`; `|` in a reason becomes `/`; the tab line goes to `Whycenter` only and
  nowhere when the GUI is absent; `why main on` defers to `tempTimer(0)`.
- **Send-wrapper tests:** load the real `031_Traits.lua` (as `test_round_send.lua` and `test_prone_shield_hold.lua` do):
  `sent` carries the line after the filters; a prone-shield drop gives `dropped` with its reason; with `ataxiaWhy` nil
  the wrapper sends exactly as today.
- **Equivalence tests** for each user: the existing Magi tests (`test_magi_hellfumes.lua`, `test_magi_tower_storm.lua`,
  `test_magi_tower_kite.lua`, `test_magi_reflection.lua`) run unchanged; one new case per file runs the round with the
  log on and checks the pick and the skips.
- **Stage 2:** `dangerLevel` returns the same level and a reason at each branch; the gate's silent `elseif` now holds
  with the affliction named.
- **Importer:** `tools/test_decision_import.py` with an inline fixture: parse `D`, `R`, `#` rows; the summary counts;
  `--fight` interleaves a fight-log fixture by time; `--dry-run` writes nothing; a file already filed is skipped.

Proof before each push: `/c/Python314/python -B tools/ci_local.py` with `Ready to push: YES`.

## Docs (each fact in its one home)

- `.claude/projects/decision-log/README.md` (new): the record, the API, the frame rules, the file format, the caps, the
  command, the importer, the list of instrumented sites (kept current by each stage).
- `kb/README.md`, "Capture tools": the decision log and `tools/decision_import.py`, next to `fightlog`.
- `.claude/projects/basher/README.md`, `.claude/projects/mnemosyne/README.md`, `.claude/projects/gui/README.md`: one
  line each pointing at the new README (the Why tab, the instrumented sites).
- `CHANGELOG.md` per stage. `CLAUDE.md`: one row in "Where Things Are" only if the byte budget allows
  (`tools/check_context_budget.py`).
- This plan: each stage marked DONE with its version when it ships.

## Open questions for the maintainer (with the default used if there is no answer)

1. **The command name.** `why` (default). If the game has a WHY command, the alias hides it. Alternative: `lwhy`.
2. **On for every player who installs the package?** Default: the log and the tab on, the file on, the main window
   off. Other players get a `decisions/` folder too.
3. **How long to keep the files.** Default: keep them all on disk; the importer files every new file and prints its
   size. Alternative: file only the sessions that overlap a fight log or a tower run, to keep the repository small.
4. **Repeats in the tab.** Default: not printed; `why` shows the count. Alternative: print "(x14, 9.2 s)" when a run
   ends.
5. **The eighth tab.** Default: add "Why" after "Tells". Alternative: replace a tab you do not use.
6. **The basher's hidden `[DBG]` echoes** (`ataxiaBasher_debug`, `genrunning/004:114`). Default: remove them in Stage 2,
   since the log shows the same gates. Alternative: keep the switch.
7. **Order of classes** in Stage 3 (bashing) and Stage 4b (PvP). Default: Magi, Monk, Serpent, Blademaster, Psion,
   then the rest.
8. **Curing choices.** Default: the class cure round (Stage 2) and the lock-breakers (Stage 4a) are recorded; SSC's own
   cures are the server's and are not.
9. **What "learn from them" should produce.** Default: the importer's summary and the fight-log view. A later step
   could join decisions with deaths, damage taken (`mob_damage_db`) and fight results, to rank decisions by outcome.
   That is not in these stages.

## Not covered by this plan

- The live game: tab width, colours and whether WHY is a game command are not checked.
- `basher/002` after `:3182`, the Bard, Pariah, Alchemist, Occultist, Sylvan and Jester PvP entry points, and every
  prompt- or timer-driven PvP round other than `blademaster.retryTick`.
- Performance in Mudlet is estimated, not measured.

## Unrelated, one line each

- `levi_scripts/build_windows/012_buildChat.lua:17-26` builds GUI objects under the saved `ataxia.chat` (ADR 001); the
  `ZCHAT` alias reaches it (`aliases/.../zgui_redux/006_(ZCHAT)_Toggle_Chat_Command_Line.lua:16`).
- `.claude/AGENTS.md`, "Battlerage double-call", says the autobash loop calls a class's bashing function twice per
  cycle; a grep of `bashingFuncs` in `src_new/scripts` and `src_new/triggers` finds one call site
  (`basher/001:2079`), so that entry may be stale.

## Status log (newest last)

- 2026-11-28, v4.7.537: Stage 4a DONE and released: the six attack aliases, `combatQueue`, `ataxia_lockBreak` and `ataxia_breakLock`. For Stage 4b, rounds not started by a key: `blademaster.retryTick` (`ataxia/010_Prompt_Running.lua:74-76`), `reboundHold.fire` (`ataxia/deffing/006_Rebound_Hold.lua:141-147`, replays the held dispatcher of every rebound-gated class); Bard (`bard/001_LeviBard.lua:271`, `:382`) and Pariah (`pariah/001_Pariah_Logic.lua:189`) dispatchers have no caller in `src_new` (UNVERIFIED: probably a key outside the repo); Alchemist, Occultist, Sylvan and Jester have no PvP offence file under `levi_scripts`. A Stage 4b dispatcher that makes its own pick replaces the alias's pick: keep the dispatcher name in its reason text.
- 2026-11-28, v4.7.537: Stage 2 DONE and released: `basher/001` (danger reason, `attackRound`, `assembleAttack` with the silent gate, flee, player flee, last and safe stands), `genrunning/004` (gates; `[DBG]` removed, open question 6 resolved), `genrunning/002` (target), `can(x)/003` (cure reasons and records), `mnemosyne/009` (ladder choices and refusals, `S._sayOnce`), `mnemosyne/018` (deviation 6 done). Deviations: swarm records use `ataxia_decision` with no frame (the ladder also runs inside the basher's frame); riders are skips named `+name`; `ataxia/002_Prio_Management.lua:90` still reads the removed `ataxiaBasher_debug` (always nil now).
- 2026-11-28, v4.7.537: Stage 3 DONE and released: all classes in `basher/002` (Magi as built in Stage 1). One ladder per class, 34 tests in `test_decision_log_stage3.lua`, each class broken back. Remaining after this release: Stage 4b (the reasons inside each PvP class), and the live look at a tab line per class.
- 2026-11-28, v4.7.538: Stage 4b DONE and released: Serpent, Shikudo, Apostate, Shaman, Depthswalker, Magi, Tekura, Blademaster, Psion, Infernal DWC, dwbRunie, rw2h, Bard, Pariah. All planned stages are done. Remaining: the reasons of the Shikudo staff strikes; `dwb/001`, `dwc_runie` and the Dragon group function (no caller in `src_new`); the live look at the tab and `HELP WHY`; the bugs listed in the CHANGELOG entry of v4.7.538.
- 2026-11-29, v4.7.539: two of the bugs the log found are fixed: Depthswalker Mutilate (health burst at 40% with a shadow, after Dictate) and the Shaman group curse + priority invoke. Still open: the rebound-hold replay argument, `reboundHold.config.enabled` at load, the Apostate paralysis guard order.
