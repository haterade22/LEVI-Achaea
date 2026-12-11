# The decision log (`ataxiaWhy`, the `why` command, the "Why" tab)

User, 2026-11-28: "Its all about understanding its decision making. So that we can improve it." The system says what it
chose and why, in one place, so a log or a live fight answers "why did it do that?" without reading code.
Plan, with the stages and the build's deviations: `docs/plans/decision-log.md`. Stage 1 is built (v4.7.535); Stage 2 (the
basher's shared decisions and the swarm ladder) is built, not yet released; Stage 3+ wires every class's basher round and
PvP.

## Architecture

| Piece | Where |
|---|---|
| The core: frames, de-dup, ring, file, fault rule, `why` command body | `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/034_Decision_Log.lua` (its header comment holds the rules and the file format) |
| The send wrapper hook: `whyHook` fills `sent` and `dropped` | `misc_scripts/031_Traits.lua:244` (`onSent` `:269`; `onDropped` at the trait filter `:253`, the prone-shield hold `:260`, round delivery `:266`) |
| The command | `src_new/aliases/levi_ataxia/for_levi/levi_062424/configs/038_Why.lua` -> `ataxiaWhy.command` (`034:793`) |
| The "Why" tab | `gui_stuff/002_Map_and_Chat.lua:139` and `gui_stuff/005_Small_Map___Small_Chat.lua:117` (the tab list); the loop builds the console `ataxiagui.Chat.Whycenter` (the old `ataxiagui` layout). The default profile (`ataxia.usegui = false`) builds the chat of `build_windows/012_buildChat.lua`, which has a Why tab since v4.7.617 (`ataxia.chat.whychat`). `W.tabConsole()` takes the old console when it exists, else the new tab; `W.emit` marks the new tab unread. The lines never go to All |
| The importer | `tools/decision_import.py`, test `tools/test_decision_import.py` (CI step `decision-import-test`) |
| Tests | `src_new/tests/test_decision_log.lua` (34), and decision-log cases in `test_magi_reflection.lua`, `test_magi_tower_kite.lua`, `test_prone_shield_hold.lua`; Stage 2: `test_decision_log_stage2.lua` (21, each wiring broken back, log on vs off) |

A **frame** is one round of one system. It is opened, filled with `skip` / `pick` / `hold`, and closed. The wrapper
adds what was really sent or dropped. At close the frame becomes a **record** (a ring of 200 for `why`, a row in the
file, a line in the tab). The record never says "sent" because a caller said so: only the wrapper fills `sent`.

The tab lines go to the "Why" tab ONLY. `gui_stuff/003_Chat_Capture_Things.lua` feeds the "All" tab for a named game
channel (`:74`, `:85`) and no code loops over the tab list, so nothing mirrors Why into All (pinned in
`test_decision_log.lua`, "both GUI builders list the Why tab ...").

**The tab list is not persisted.** `ataxiagui.Chat` (tabs, widths, consoles) is built from code on each load
(`ataxiagui_createChat`, `ataxiagui_createSmallChat`) and is an unsaved GUI table (`docs/adrs/001`), so the new tab
reaches existing saves with no migration. The settings that ARE saved are `ataxia.settings.why` (`on`, `main`, `file`, and since 2026-11-30 `repeatGap`,
read through `cfg()` with `or` defaults: on, off, on, 10 s). Session state is `ataxiaTemp.why`, built with its full shape at
load (`034`, `SHAPE`).

## The API (all no-ops when off, all in `pcall`)

```lua
local W = ataxiaWhy
W.open("basher")                          -- a frame for this system (one per system, at most 4 open)
W.skip("erode", "no denizen shield up")   -- a choice that was looked at and not taken
W.skip("quake", "on its 30 s cooldown: %d s left", 12)   -- a pattern with arguments: formatted only while recording
W.pick("hellfumes", "the proc is ready, %d denizens here", n)
W.hold("the danger level says flee")      -- the round chose to send nothing
W.useLadder("basher.Magi", LADDER)        -- optional: the rungs in priority order; a rung above the pick with no skip shows as "not taken"
W.close()                                 -- or leave it: one tempTimer(0) closes every frame at the end of the Mudlet pass
```

One line, for a decision that is not a ladder (`034:718`): `ataxia_decision("kite", "hold", "not kiting: Prey")`;
`ataxia_decision("reflect", "start", "health 30%", { skip = { {"stop", "..."} }, facts = { k = v } })`. Callers test
`ataxiaWhy.live()` (`034:626`: a frame is open) before they build a costly reason.

**Call-site example** (`mnemosyne/018_Magi_Kite.lua:132`):
`local function decide(action, why, opts) if ataxia_decision then ataxia_decision("kite", action, why, opts) end end`.
Guard the global: the file may load later than the caller, or be switched off.

**First users (Stage 1):** `basher/001_Bashing_Functions.lua` (`ataxiaBasher_attack` `:262`, `attackRound` `:144`, the
reflection stand in `assembleAttack`), `basher/002_Class_Bashing.lua` (the Magi ladder `:2666`, the `refuse(...)` skips
of its helpers), `basher/017_Magi_Reflection.lua:87`, `mnemosyne/018_Magi_Kite.lua:132` (start, tryStart, stop, onCast,
the step instead of the fly).

**Stage 2 (the basher's shared decisions and the swarm ladder):**

| System | Where | Records |
|---|---|---|
| `basher` frame | `basher/001` `attackRound` | the danger level's reason on its flee pick and wait / shield holds; a shield the danger level asked for under Bravado or Rimewrought is a `shield` skip; the player flee names the player |
| `basher` frame | `basher/001` `ataxiaBasher_assembleAttack` | wand of reflection (pick, or the hold until its recovery line), Maran (pick), the rider rounds (since v4.7.553 each is its own round, never a rider: a `card`, `nicator`, `death stare`, `belch` or `soulstorm` pick that names its cost and says the swing waits for it; a `card` skip "the pick waits: <why>" or a `riders` skip "no rider round: <why>" while the rider gate is shut), the `+swarm pull` skip (it rides the swing, the `+` says so), the bloodshield (since v4.7.550 its own round, never a rider: it costs equilibrium; a `bloodshield` pick with the reason it is wanted, 4+ targets, a boss, a big next blow or an outpaced Magi stand in its hold, or a `bloodshield` skip with why not), the class cure (pick, or a skip with its refusal), and THE SILENT GATE: an afflicted round that sends nothing is `hold: gated: <affliction>` |
| query | `basher/001` `ataxiaBasher_dangerLevel` | returns `level, reason`; it records nothing (the Depthswalker keeper asks it too). A reason with numbers is formatted only while a frame is open (`whyText`): asked with the log off, the second value is the bare pattern |
| `danger` | `basher/001` | the flee's route (safe room, previous room, any exit, shield, nothing), the wait for 100% after a flee, the return; the last stand's start, resend and end; the shield-safe stand; every "no shield" (`ataxiaBasher_shieldRefusedSay`); the hit and run taking a dying-fast alarm (`hit and run`, 2026-12-01: the level answers `wait`) |
| `basher` frame per gate | `genrunning/004` `ataxiaBasher_tryAttack` | each gate as a hold with its reason (flee, paused, system paused, the hard affliction by name, skip room, swarm hold, escape / compose / phial / dissect, no target and its move on, the throttle, a stuck re-queue flag). The 0.3 s re-queue cooldown between two rounds is NOT recorded. The hidden `[DBG]` echoes and `ataxiaBasher_debug` are gone (plan, open question 6); `ataxia/002_Prio_Management.lua:90` still reads that global, now always nil |
| `target` | `genrunning/002` `search_targets` | one record per CHANGE of target: the denizen, its rank on the area's list, the old target, the denizens here that are off the list (skips). The spawn first (v4.7.662): the spawn, with "<affix>: a kill here can make another <spawn>, so the spawn goes before normal denizens (<old target> waits)" |
| `cure` | `can(x)/003` | the first offer of the class cure and the give-up after no answer. `ataxia_loadCureCommand` / `Ready` / `Round` return a reason second when a cure was wanted (3+ afflictions) and refused; the basher records it as a `class cure` skip |
| `swarm` | `mnemosyne/009` | `S._why(action, msg, refused)` / `S._decide(...)` (echo + record): every choice of the ladder (pull, funnel, reenter, recover here, hover, panic, seclusion, tincture, disengage, fly-kite, land, the tactical move by its verb, the move resends, the wall melt, Righteous Fire, the lock retreat (`lock retreat`, `retreat anyway` on its exemption) and its way back (`back in`, the `reenter` move), 2026-12-01; the hit and run, 2026-12-01: `hit and run` at each cycle's start, `retreat anyway` on its latch exemption, `back in` after its one heal, `hold` when it ends next door; its way back in, 2026-12-01: `in, hit, out` when the one entry goes, `hit and run` (skip `in, hit, out`) on arrival, `hold` (skip `in, hit, out`) for the old way in with its reason and for an entry lost) and every refusal (no pull route, pulls spent, followed, the one retreat spent, bound, cooldowns, a tumble in flight, the escape blocked, the panic refused after its floor, the lock retreat refused (`hold`, skip `lock retreat`: the bound, the landing room, the disengage's reason) and its way back dropped (`hold`, skip `go back in`), the hit and run refused or waiting (`hold`, skip `hit and run`), an alarm the hit and run took (`hold`, skip `escape`), and a watched move held by a binding, a stun or sleep (`hold`, skip `move`, once per reason, 2026-12-01)). `S._sayOnce(key, msg, action, refused)` records on EVERY call, while its echo stays once per 5 s, so the repeat count is real. Status echoes (queue reports, "healing: x/y", recon, escape mode expired) stay echoes |
| `kite` | `mnemosyne/018` `K.tryStart` | "not kiting: <why>" goes to the Why tab only while the log is on; with the log off it is printed in the main window, as before (plan deviation 6) |
| `brazier` | `mnemosyne/008` `M.tryBrazier` (2026-12-04) | the Convocation pull, one line, no frame: the sent `touch brazier <key>` with "<caller>: the tattoo is ready and the room is empty", or `hold` with "<caller>: <reason>"; the caller is the explorer's tick or the room clear (the basher's no-target branch, on every prompt in an empty room, so its repeats fold; the ready line sends nothing since the 2026-12-04 review). With the explorer off, the holds' own releases are `brazier` too: `release` (the hidden-health stall) and `hold` "no bloodboil before the brazier pull". Nothing without the boon. White (no entry in `W.COLOURS`). `.claude/projects/mnemosyne/07-explorer.md`, "The Convocation brazier step" |

The swarm records are frame-free on purpose: the ladder also runs inside the basher's frame (the disengage asked by
the danger check), and a `W.skip` there would land in the basher's record.

## The rules (each pinned by a test)

- **The invariant: a record call never changes a return value, a send or a state.** The equivalence tests run the same
  round with the log on and off and compare the sent text (`test_decision_log.lua`, `test_magi_reflection.lua`).
- **The fault rule.** Every entry runs its body in `pcall`. A fault turns the log off for the session (not the saved
  setting) with ONE echo ("decision log fault: ..."), and never reaches the round. `why on` or a reload turns it on again.
  The wrapper hook is in `pcall` too: a fault there would stop every send.
- **Silence is an answer.** A frame with no pick, no hold, nothing sent and nothing dropped is recorded as
  "hold: nothing was sent and no reason was given". A frame still open when its system opens again is closed as "the
  round stopped before it finished (an error?)". The importer counts both: they are the code paths that still decide
  without saying why.
- **De-duplication.** The same key as the system's last record is a repeat (`n + 1`, nothing written or printed). The key
  is the system, the pick or hold with its digits masked, the skip names, the sent text and the dropped filter (skip
  reasons stay out). A new key writes the old run as an R row and the new record as a D row. A repeat counts only
  within `ataxia.settings.why.repeatGap` seconds (default 10) of the last one; an older twin is a new D row
  (2026-11-30: the class-cure bloodboil of the Dyissan death was keyed like `cure` #377, 67 minutes older, and
  folded into it, so it had no row; the R row waits for a different record of the system, which never came).
- **Bounds.** 4 frames open, 32 skips per frame (more are counted and shown as one `(more)` entry; 16 until v4.7.538), a ring of 200, 2000 rows waiting for a write (flush every 2 s), 5 MB per
  file part, 20 MB per day (then the file stops; the tab keeps running), 400 characters of `sent`, 50 main-window lines
  per pass.

## The file

`<profile>/decisions/<YYYY-MM-DD>_<HHMMSS>_<Class>.log`, then `_part2.log`, `_part3.log` past 5 MB. Rows are
`<HH:MM:SS.mmm> <kind> <text>`, the fight log's shape, pure ASCII:

```
# LEVI decision log | version 4.7.535 | started 2026-11-28 14:02:00 | class Magi [| part 2]
14:02:11.204 D 412 basher | pick hellfumes: <why> | skip erode: <why>; quake: <why> | sent <text> | facts hp=62 mp=80 ...
14:02:20.410 R 412 x14 9.2s
14:02:21.300 E (LEVI): [CURE] 3 afflictions: cast bloodboil
14:02:29.800 e x6 8.5s
14:03:00.000 # reloaded, version 4.7.535
```

The second header row names the kinds: `# rows: D record, R repeat run, E echo, e echo repeat run, # note. ...`.

`D <id> <sys>`, then labelled fields split on " | ": `pick <name>: <why>` or `hold <why>`, `skip <name>: <why>; ...`,
`sent`, `dropped <filter>: <why> (<line>)`, `facts` (hp, mp, eq, bal, den, tgt, room, shield, prone, class, plus the
caller's). An empty field is left out. In a reason `|` becomes `/`, `;` becomes `,` (skip field) and a non-ASCII byte
`?`. `R <id> x<n> <seconds>`: that record was repeated, n rounds in all, first to last. Decision rows are NEVER put in a
fight log (`fightlog`, `026_Fight_Log.lua`, records the game; this records our choices). The reader is
`tools/decision_import.py` (`parse_d`, `parse`).

### The echo rows (`E`, `e`, since 2026-12-04)

The maintainer, 2026-12-04: "implement all of those callouts/echos" into the analysis. Every line our code prints in
the MAIN window (`[CURE] 3 afflictions: cast bloodboil`, `(MNEM): [explore] [swarm] HIT AND RUN -- ...`) is a row of
the file with its time, so the wade analysis can join it to a wade and a ripple. There are about 3,400 echo call sites,
so the capture is one wrapper (the echo tap, `034`: `W.installEchoTap`, `makeWrapper`, `recordEcho`), not a change at
each site.

- `E <text>`: one echo line. `text` is the echo with its colour tags removed, by function: `cecho` `<name>`,
  `<r,g,b>`, `<:r,g,b>`, `</b>`; `decho` `<r,g,b:r,g,b>`, `<r>`, `<b>`; `hecho` `#RRGGBB`, `#RRGGBB,RRGGBB`,
  `#,RRGGBB`, `|cRRGGBB`, `|r`, `#r`, `#b`/`#/b`...; `echo` reads no tags, so its text stays as written. Each
  non-ASCII byte is `?`, white space at both ends is trimmed, `|` stays. Each non-empty line of one call is its own E
  row; at most `ECHO_ROWS` (20) from one call, then one row `E (<n> more lines)`. A text over `ECHO_WIDTH` (240)
  characters is cut to 237 and ends in `...`. An empty echo (only line breaks, blanks or tags) writes nothing.
- `e x<n> <sec>s`: an echo repeat run. An E text equal to the LAST written E text, within `repeatGap` seconds (the
  setting the D rows use, default 10) of its last occurrence, is not written; it is counted. The run ends at a
  different E text, at a flush after the run is older than `repeatGap`, at `why off`, `why file off`, `why echoes off`,
  a connect or a disconnect, and when a new file starts (its e row goes into the old file's buffer, before the new
  header). Then one e row, stamped at the last occurrence: n counts every occurrence, the written one included; sec is
  last minus first, one decimal (the R row's shape). A run of 1 writes no e row. A D row between two equal echoes
  does not end the run.

**The wrapper.** The globals `cecho`, `decho`, `hecho` and `echo` are wrapped at load (`W.ECHO_FUNCS`).

- Only the main window: a call with one argument, or a first argument `nil` or `"main"`. Another window (the Why tab,
  a GUI console: `Geyser.MiniConsole:cecho` passes its name) is not recorded.
- One call is recorded once: a depth counter (`ataxiaWhyEchoTap.depth`) records only at depth 1, so Mudlet's own
  `cecho`, which can be Lua that calls `echo`, gives one row. The depth comes back down on every exit, also when the
  original raises (the original runs in `pcall` and its error is raised again unchanged).
- The decision log's own main-window lines (`mainLine`: the `why main on` copy of a D record, which is already a D
  row, and the `why` command's output) run one level deep (`quiet`), so they are never E rows.
- The record runs in `pcall` BEFORE the original; the original gets the same arguments and returns all its values. A
  fault in the record follows the fault rule (the log goes off for the session with one echo) and the echo still prints.
- Reload: the global `ataxiaWhyEchoTap` (outside `ataxia`/`ataxiaBasher`, which are saved, and outside `ataxiaTemp`)
  keeps `orig` (the true originals) and `wrappers` (weak keys: each wrapper -> the function it wraps). A reload builds
  new wrappers around the function the current wrapper wraps and never wraps a wrapper; a function someone else put in
  the global after us is wrapped as the original.
- Records only while the log is on (and not dead), the file is on and not stopped, and `ataxia.settings.why.echoes` is
  not false (default on; an existing save needs no migration). Bounds: the file buffer (`MAX_BUF`, flushed every
  `FLUSH` s), `FILE_CAP` and `DAY_CAP`, so an echo storm cannot grow memory without bound.
- **What is NOT an E row: the prompt (2026-12-04).** The prompt line is painted by `ataxiaPromptSub`
  (`ataxia/012_Prompt_Substitution.lua`, one `cecho` for each colour segment, 12 for the test prompt, about 16 for the
  example prompt) and, for a Magi, `magi.offense.promptEcho` (`mage/004`, "Target: Burns N"). Recorded, they were about
  16 E rows and 300 bytes for each prompt: about 2.5 MB an hour at 2.3 prompts a second. `recordEcho` skips a call that
  has no line break when `paintsPrompt` finds one of those two functions on the call stack
  (`misc_scripts/034_Decision_Log.lua:506`, used at `:534`; `debug.getinfo` up to 8 levels). Why the stack and not a
  wrapper: no edit of 012, any load order, any reload. The window still gets every piece. A line break in the text (a
  `
` in front or behind) makes it a real line and it is recorded. `w.echoPromptSkips` counts the skips. Not covered:
  the fallback `cecho("Target: Burns ...")` in trigger 318 (the Magi branch when `magi.offense.promptEcho` is absent).
- **E rows have their own day budget (2026-12-04).** `W.ECHO_DAY_CAP` (4 MB of E rows a day, `:116`; `w.echoBytes`,
  reset when the day changes, `:485`) is checked in `echoRow` (`:487`). When it is full, one `#` note row is written, the
  later E rows are counted in `w.echoDropped` and not written, and the D rows go on: they have the rest of the shared
  `DAY_CAP` (20 MB), which an E storm can no longer fill. Tests: `test_decision_log_echoes.lua`, the describe "the
  prompt is not an E row, and E rows have their own budget".
- The ripple map's buttons (`mnemosyne/006` `MAP.refreshButtons`) redraw only when their shown state changes
  (`G.shown`); `src_new/tests/test_ripple_button_cache.lua`.

**Not covered.** A script that copied an echo function into a local before 034 loads keeps the true original: at
2026-12-04 no `local cecho = cecho` (or the same for decho, hecho, echo) in `src_new` outside the tests; one table
field, the mapper's `proxyTable.disp = echo` (`mudlet-mapper/002_Create_Option_Table.lua:64`). After a reload a script
before 034 would copy the old wrapper, which still records. Not wrapped: `insertText`, `cinsertText`, `echoLink`,
`cechoLink`, `print`, `display`, and any echo to another window. Tests: `src_new/tests/test_decision_log_echoes.lua`.

## The `why` command

`why` (the newest record of each system active in the last 60 s, with its skips), `why <n>`, `why <system>`,
`why on|off` (saved), `why main on|off` (also print to the main window, one `tempTimer(0)` per pass: an echo inside a
trigger pass that also sends printed as one row since Mudlet 5.1.0), `why file on|off`, `why echoes on|off` (the E and e
rows, saved, default on), `why status` (it shows the echoes setting and the counts of echo rows and repeats). The main window
prints a coloured head through `cecho` and the body through `echo`: `ataxiaEcho` reads `<...>` as colour tags and ate
the `<-` of a line. Whether the game has its own `WHY` command is UNVERIFIED (`HELP WHY` in game; no hit in `kb/`).

## The importer

`python tools/decision_import.py` copies `<profile>/decisions/*.log` unedited into `kb/raw/logs/decisions/` (a file
already filed with the same content is skipped; `--dry-run` copies nothing) and prints, per session and system: records
and repeated rounds, picks by name, holds, skips by reason (digits masked), "nothing was sent and no reason was given"
counts, rounds stopped early, drops and sends. `--fight <fight log>` prints that fight's rows and the decision rows of
its time span, merged in time order (`[fight]` and `[why]` prefixes), and copies nothing. Part files are one session.

## How to wire a new system

1. Pick the system's name (`"basher"`, `"kite"`, `"swarm"` ...; a colour in `W.COLOURS`, `034:84`, or white).
2. At the top of the decision code: `W.open(sys)` (a ladder: `useLadder`; every rung it lists needs its skip on every
   round it is not taken: the Magi `pull hit` had none and gave 4,634 rows "not taken (no reason recorded)" on
   2026-12-03, now `ataxiaBasher_magiPullHitWhyNot`, `basher/002`); at every refusal a `skip(name, reason)`; at the
   choice a `pick`; at a guard return that sends nothing a `hold(reason)`. The reason says WHY (the number, the state),
   not the name again.
3. Record a reason at the return that makes it, not later: a later reader should not have to re-derive it.
4. Guard every call (`if ataxiaWhy then ... end`), pass numbers as `string.format` arguments and build no string when
   `W.live()` is false.
5. Add an equivalence test (same round, log on and off, same sent text) and break the wiring back.

## PvP (`pvp` records, Stage 4a, v4.7.537)

Every PvP key press and every `combatQueue()` round is one `pvp` record. No class file is touched.

- The six aliases (`zz xx cc vv sr srr`, `aliases/.../15[2-7]_*`) call `ataxia_pvpPress(key)` at the top, `ataxia_pvpRoute(dispatcher, mode)`
  before each dispatcher call and `ataxia_pvpEnd(key)` at the bottom (all three in `ataxia/003_Queueing_Related.lua`, nil-safe, in `pcall`).
  The pick is the dispatcher; `ataxia_pvpEnd` restates it with what the send wrapper filled in: `pressed zz, class Magi, mode salve -> sent <round>`,
  `-> dropped by <filter>`, or `-> nothing was sent and no reason was given` (plus the silent hold the importer counts). A press no branch routed
  is a hold `zz has no route for class X (knight Y)`; an alias refusal (`sr` on a Monk with no form) is a hold with its reason.
  A pick or hold a dispatcher made itself (Stage 4b) is left alone by `ataxia_pvpEnd`.
- `combatQueue()` opens a `pvp` frame (`press=other`: a prompt, a timer, a rend key) only when NO frame is open. Its four choices (Deliverance, the
  cheese shield, parry, the chase step; also the Jester bomb and the Psion tree) are the pick when the frame has none, else a `TAKEN:` skip; a
  refusal (throttle with the seconds, lock-breaker first, parry already right, no `dir_left`) is a skip with its reason.
- The lock-breakers (`can(x)/003`: `ataxia_lockBreak`, `ataxia_breakLock`) make one-line `lockbreak` records: the break (pick `break`), or a hold with
  its blocker, the cooldown or the equilibrium wait. No lock needed, or the 1.5 s throttle, records nothing.
- Tests: `src_new/tests/test_decision_log_stage4a.lua` (real alias bodies, real `combatQueue`, real wrapper; log on, off and not loaded send the same lines).

## PvP, Stage 4b: the class dispatchers (v4.7.538)

A class dispatcher's own pick replaces the alias's pick (`ataxia_pvpEnd` then leaves it alone), so its reason starts with the dispatcher and the key. A dispatcher opens a `pvp` frame itself when none is open, so the rebound-hold replay and prompt or timer rounds get a record. Every guard return that sends nothing is a hold with its reason. Each class keeps its helpers local to its file; nothing is formatted while the log is off. A record call never changes a send, a return value or a state: each test file runs the round with the log on, off and not loaded and compares the sends (and the state, V3 included, where the class has one).

| Class | Files | Records | Test |
|---|---|---|---|
| Serpent | `serpent/002_Serpent_Offense.lua` | ladder `pvp.Serpent` (flay, execute, rebound pre-empt, the impulses, bite, gecko strip, dstab); mode, strategy, lock stage, each venom with its affliction and probability; riders as `+` skips | `test_decision_log_stage4b_serpent_shikudo.lua` (46) |
| Shikudo | `shikudo/006`, `007`, `011`, `013` (`shikudo.why*` helpers in 006) | kill, shatter, MIND, choke or combo with form, kata, kick limb and reason, transition and reason; what Dispatch waits for. Not recorded: why each staff strike was chosen | same file |
| Apostate | `apostate/015_CC_Apostate.lua` | deadeyes curses with the curse route and lock stage, or the finisher; refused finishers, curses and riders | `test_decision_log_stage4b_apo_sham_dw.lua` (22) |
| Shaman | `shaman/028_Shaman_Offense.lua` | the delivery (doll, breach, relapse, jinx, swiftcurse, curse + invoke) with strategy; refused deliveries, invokes and curses | same file |
| Depthswalker | `depthswalker/015_CC_Depthswalker.lua` | the finisher or the reap with the Instill's phase and ladder stage, venom and chrono choice | same file |
| Magi, Tekura, Blademaster, Psion, Infernal DWC, dwbRunie, rw2h, Bard, Pariah | `mage/004`, `tekura/001`, `002`, `blademaster/005`, `psion/001`, `dwc/001`, `002` (both), `dwb_runie/001`, `rw_2h/001`, `bard/001`, `pariah/001` | the pick by phase or priority with the limbs and afflictions read, refused higher rungs, guard holds. Magi records only through `pickSpell(true)` (from `selectSpell`, never from the prompt's `stageWord`) | `test_decision_log_stage4b_rest.lua` (40) |

Not wired, because nothing in `src_new` calls them: `dwb/001` (`idwb_*`), `dwc_runie` (`dwcprioslimb`), the Dragon group function (`038`). `blademaster.retryTick`'s pre-checks are not recorded (a poll; its real round goes through `blademaster.run`, which opens a frame). Lesson: in Lua 5.1 `string.format("%s", true)` raises; the core's `fmt` now converts such arguments (v4.7.538), and class helpers also `tostring` theirs.

## Open

Live checks still to do: the tab's width and colours, `HELP WHY`. Stage 3+ (every other
class's basher round, the PvP classes, aliases): the plan.
