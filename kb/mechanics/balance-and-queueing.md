---
topic: balance-and-queueing
confidence: CONFIRMED (HELP 4.6 / 4.6.1)
sources:
  - kb/raw/help/4.6_equilibrium-and-balance.txt
  - kb/raw/help/4.6.1_queueing.txt
  - kb/raw/live/mnemosyne-tumble-back-in_2026-11-09.txt
last_verified: 2026-12-01
---

# Balance, equilibrium and the server queue

## Balance and equilibrium (HELP 4.6)

- **Balance** is physical: after a swing, punch or kick you must recover it before the next.
- **Equilibrium** is mental: after a spell or mental ability you must recover it.
- **Usually you need both.** "In most cases, not having balance prevents you from using an
  ability that requires equilibrium, and vice versa. There are many exceptions." So an
  equilibrium "rider" beside a balance attack is NOT free in either order: the second command waits
  for the first one's cost ("An equilibrium rider is not free", below).
- Recovery is generally **2-5 seconds**, varying by ability, race and artefacts.
- Other balances exist: per limb, sipping, salves, voice.
- Equilibrium can be lost for longer than it should be. **CONCENTRATE** regains it (see the
  confused + disrupted fix, `curing/004`).

## Our speed factors (2026-11-13, v4.7.494)

A player reported that our docs and code did not count the artefacts we own. **Every AB or wiki cost
is a BASE cost.** What we spend is that base times the factors below. Every other page links here
instead of repeating them. A timing on any page names its source: BASE (AB or wiki), ANOTHER PLAYER
(name the logger; their artefacts are not known), or OURS (our logs).

| Factor | Size | Whose | Source | Confidence |
|---|---|---|---|---|
| Aldar Diadem (385702, `faster_eq` level 2) | x0.85 on every equilibrium cost, in every form | ours, worn at all times (the user, 2026-11-13) | `docs/artefacts-reference.md`:106; our readings below | CONFIRMED |
| Circlet of the Wise (`faster_eq` level 1) | x0.93 | not ours | `docs/artefacts-reference.md`:105 | WIKI |
| Shikudo Rain form | about x0.85 more (x0.72 in all, with the Diadem) | ours | our readings below | CONFIRMED (the ratio) |
| Nimble (trait) | balance; size not known | ours (`kb/combat/shikudo.md`:740) | no balance reading shows it yet: our combos print "Balance used: 2.1s" x115 and "1.9s" x13, as other monks' do | OPEN |
| quick-witted (trait) | equilibrium; size not known | **not ours**: `trait select quick-witted` was refused, "You have no free trait slots" (`kb/raw/logs/ours/2026-11-07_164635_Saibel.log`:9, refused at :19) | `ataxia_eqFactor` names it but does not count it | OPEN |

**Another player's floor (since 2026-11-24).** Each race now has one artefact power at level 1 for free. A Grook has at least `faster_eq` level 1 (x0.93) with no artefacts; honourable duels have none. The race table: [`changes/2026-11-24_racial-artefact-bonuses.md`](../changes/2026-11-24_racial-artefact-bonuses.md).

**Our equilibrium readings** (ours unless named):

| Ability | Base | Ours, not Rain | Ours, Rain | Source |
|---|---|---|---|---|
| Shield tattoo | 4.00 (Claes, no diadem, 23 readings) | 3.40 | 2.89 | `clocks.md`:281 (2.89 x2, 3.40 x1) |
| MIND IMPATIENCE | 1.50 (wiki) | 1.27 | 1.07 | the game's "Equilibrium used:" lines in `kb/raw/logs/ours/` (2026-11-02 and 11-03 Monk logs): 1.07s x46, 1.27s x11 |
| MIND CRUSH | 3.40 (wiki) | 2.89 (predicted) | 2.45 | `balance-and-queueing.md`, the `srd` rows below |
| IMPULSE (Serpent) | 1.70 (AB) | 1.44 (13) | -- | `clocks.md`:292 |
| DIAGNOSE | 1.00 (AB 1380) | 0.85 | -- | `kb/raw/live/mnemosyne-tumble-loop_2026-11-09.txt`:13-16 |
| KAI CHOKE | 4.00 (AB 896) | -- | 2.60 (x4) | `kb/raw/logs/ours/2026-11-03_081532_Tabethys.log`; fits neither 3.40 nor 2.89: OPEN |
| CAST REFLECTION (Magi) | 3.00 (ABADMIN 703) | 2.34 (x1) | -- | `kb/raw/live/reflection_attack_2026-11-28.txt`; one reading, x0.78, below the Diadem's 2.55: OPEN |
| CAST STORMHAMMER (Magi) | 6.00 (ABADMIN 741) | 4.69 (x0.78) | -- | `kb/raw/live/stormhammer_cleave_2026-11-28.txt` ("Equilibrium used: 4.69s"); one reading |
| ELEMENTAL SURGE (Magi ashbeast) | 3.60 (ABADMIN 2058) | 2.81 (x0.78, 874 readings) | -- | `kb/raw/live/ashbeast_summon_2026-12-03.txt`, the live buffer of 2026-12-03 |
| TOUCH MINDSEYE (any class) | 3.00 (ABADMIN 1477) | 2.34 (x0.78, Magi) | -- | `kb/raw/live/blind_empty_room_surge_2026-12-03.txt` |
| ACTIVATE BLOODSHIELD (Blood Maiden cloak, any class) | not filed; derived 0.92 (x0.85) or 1.00 (x0.78) | 0.78 (x1, Magi) | -- | `kb/raw/live/bloodshield_eq_2026-12-01.txt` ("Equilibrium used: 0.78s."); one reading; [../defences/README.md](../defences/README.md), "Bloodshield" |
| STAFF CAST HORRIPILATION (Magi) | not recorded (ABADMIN 732 lists 4.00 for the staff entry; unclear that it is the STAFFCAST) | 1.56 | -- | `kb/raw/live/cleave_hit_2026-11-28.txt` ("Equilibrium used: 1.56s"); one reading |

Mystor's client shows the same 0.85 / 0.72 ratios (`kb/combat/shikudo.md`, "Measured by his client"),
but the cause for him is not known: he is quick-witted (`.claude/classes/monk.md`:1517-1519), and he may
also wear a diadem. Do not read another player's figure as ours.

**Code:** `ataxia_eqFactor(form)` and `ataxia_eqSeconds(base, form)` in
`src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/033_Artefacts.lua` give the factor and a reason
line, from the player's OWN artefact list (`ARTEFACT POWER LIST OWNED`, read by triggers 802/803 and
saved; the first login with nothing saved asks for it once), never from a fixed list: the package goes
to other players. Never scanned, the item catalog (`catalog scan`) stands in. `ataxia_artefact(power)`,
`ataxia_artefactLevel(power)` and `ataxia_artefactSize(power, field, default)` answer for the other
powers (`A.EFFECTS` in the same file names the source of each size). `aconfig artefact` lists what we
own and what each one changes; `aconfig artefact <power> off|on [level]|auto` overrides one, and
`aconfig artefact scan` reads the list again. Server-queued rounds (`free`, `eq`) already wait for the
real equilibrium, so no queue timing needs the factor; a comment or a timer that sizes a wait does.

## The server queue (HELP 4.6.1)

**Automatic queueing** (`CONFIG USEQUEUEING ON|OFF`): a command tried off balance/eq is queued
and runs on recovery. `CONFIG SHOWQUEUEALERTS ON|OFF` toggles the queue messages.

| Command | Effect |
|---|---|
| `QUEUE ADD <q> <cmd>` | Append to that queue |
| `QUEUE ADDCLEAR <q> <cmd>` | Clear **that** queue, then add |
| `QUEUE ADDCLEARFULL <q> <cmd>` | Clear **every** queue, then add at the front |
| `QUEUE INSERT <q> <i> <cmd>` / `PREPEND` / `REPLACE` / `REMOVE <i>` | Positional edits |
| `QUEUE LIST`, `CLEARQUEUE <q>`, `CLEARQUEUE ALL` (= `QUEUE CLEAR`) | Inspect and clear |

**Limits that matter to our code:**
- **At most 10 queued commands across ALL queues together**, not 10 per queue. INSERT or
  PREPEND past the limit **drops the last queued command, from any queue**. ADDCLEAR **fails**
  if clearing its own queue still leaves no room.
- **ADDCLEARFULL wipes everything**, every queue type included. That is why the basher's
  `queue addclearfull` round deletes anything else we queued, and why balanceless commands
  (lily drops, corpse eats, CONSIDER, the LAND after a launch into the sky) are sent directly
  instead (see CLAUDE.md and [launched-into-sky.md](launched-into-sky.md)).

**Queue types:**

| Type | Waits for |
|---|---|
| `eq`, `bal`, `eqbal` | equilibrium / balance / both |
| `class` | any class balance |
| `ship` | ship command balance |
| `para` / `unbound` / `stun` | not paralysed / not bound / not stunned |
| `free` | eqbal, unbound, not paralysed, not stunned |
| `freestand` | free, plus standing |
| `full` | freestand, plus class balance |

**Custom types** combine flags, with `!` to negate: `e` eq, `b` balance, `c` class balance,
`s` ship balance, `p` paralysis, `w` bound, `u` upright, `t` stunned. HELP's own examples:
`QUEUE ADD c!p!tu <cmd>` (class balance, not paralysed, not stunned, standing) and
`QUEUE ADD eb!w!p!t <cmd>` (the same as `free`).

**`freestand` needs you STANDING. CONFIRMED live (OURS, 2026-11-24, `raw/live/shield-touch-prone_2026-11-24.txt`):**
sitting, `queue addclear freestand touch shield` was added and held for 9.5 s; a `free` entry of the same
command ran at once and was refused "You must be standing first."; after `stand` ("You stand up.") the held
`freestand` entry ran on the same tick ("[System]: Running queued freestand command: TOUCH SHIELD"). So a
`freestand` entry waits while you are down, until you stand or the next `addclear` of that type replaces it,
and nothing stands you for it: a `stand` must be queued or sent too. TOUCH SHIELD itself needs you standing
([../afflictions/limb-damage.md](../afflictions/limb-damage.md), "Moving on bad legs"). **`queue clear` is
not valid syntax:** it prints "Unknown queue specified." and clears nothing (same file); use `cq all` or
`clearqueue <type>`.

## Taking from the horn needs balance (2026-12-11, OURS)

**PLAUSIBLE (OURS, the live scrollback of 2026-12-11, not filed in `raw/`):** a `get <id> from horn`
sent on a kill (off balance) did not take the item at once. The same "potpie516292" was listed again
at the next three probes (14:34:57, 14:36:33, 14:38:17), the EAT sent with the GET printed "What do
you want to eat?", and when "You take a turkey potpie from a horn of plenty." came, it came right
after balance returned (13:57:47, 13:59:07): the automatic queueing above ran it. The refusal or the
queue message itself is not seen: `006_GAG` hides "You must regain balance first." and the
`[System]` lines. "What do you want to eat?" is the game's answer to EAT of an item we do not hold
(`raw/logs/ours/2026-12-02_104923_Harkon.log:2315-2318`: a garbled OUTR POTASH, then EAT POTASH).
Since v4.7.661 the horn feed sends the EAT on the take line (`misc_scripts/022`, `hornTakeThenEat`).
A corpse EAT needs no balance: it went down right after a kill's "Balance used: 1.9s." (same
scrollback, 14:38:17).

## A `;` chain is not one queue entry (2026-11-01, CONFLICTS #53)

**Older docs said `queue addclear free a;b;c` stores one entry that runs back to back. The logs say otherwise.** Mudlet's
own command separator is `;`, so the client splits the line before it sends it. Only `queue addclear free a` reaches
the queue. `b` and `c` go out as plain commands, and the game's auto-queue (`config usequeueing yes`) catches them if
they are refused. CONFIRMED (live): 615 `Added` and 650 `Running queued` rows hold no `;`. Sample: `G BODY` is added,
and then four refusals (`ours/2026-10-27_112717_Tabethys.log`:111-125).

**What this costs.** MEASURED, in logs up to v4.7.450:
- Setup ran before the attack in only 8 of 71 flushes. ([scoreboard.md](scoreboard.md) counts 8 of 68 on the same two logs: a
  flush there ends at a prompt, and KAI CHOKE counts as an attack. The study's grouping is not recorded.)
- The auto-queue stops accepting at about 5 held, so the FIRST press after a flush wins. The attack that fired had been
  added a median 2.19 s earlier (Monk) and 1.52 s earlier (Infernal).
- A superseded attack fired in 15% (Monk) and 33% (Infernal) of queue-run attacks.

**Decisions that read state in a chain are still stale,** so "one resource spender per round" remains a good rule.

**The lead fix: one alias, rewritten until it fires.** Eight logs from one player's system use it:
`setalias pk stand/wield staff/combo T ...`, then `queue addclearfull eb!p!w!t pk` (`2N1HTSWZ` rows 87, 152-154). The
queue stores the NAME, and the game reads the alias body when the entry fires, so a rewrite can change the round after
it is queued. **CONFIRMED live on our seat:** queued while the alias said "one", rewritten to "two" 6 ms later, and "Two."
fired when equilibrium returned (`raw/live/probes_2026-11-01.txt`). With three commands in one alias, the first ran first,
and all three replies came before one prompt. The second and third gave the same say-like refusal, so their order cannot be
seen. The first alias fights answered what an off-balance spender inside an alias does: the game holds it (below).
The logs add two more strict cases, and one rewrite
that lost a race (`3ys7NuHA` rows 2666, 2677). 309 rewrites drew 0 complaints, at up to 9 per second. HELP ALIASES: `/`
separates commands, names are up to 12 characters, and it states no limit on count or length. The game echoes
each rewrite (`Alias "x" will now execute: ...`), so a live use needs a gag; `006_GAG` and `011_GAG2` already gag such
lines for other names. Not proven yet: the method at our higher send rate. Step 3 of the plan tests it behind a flag.

## A spell that waits in the queue loses no time (2026-12-02, OURS)

Source: `kb/raw/logs/ours/2026-12-02_105932_Aegoth.log`, 11:01 to 11:04, Magi, `queue addclearfull freestand staffcast horripilation at Boulden` as ONE command.

| | Recovery row to the next cast |
|---|---|
| The spell was in the `freestand` queue before the recovery (11:01:28.02, 11:01:31.27, 11:04:00.78, 11:04:02.36, 11:04:07.80) | 0 to 2 ms: "You have recovered equilibrium." and "Running queued freestand command" come together |
| We pressed after the recovery (11:04:04.06, 05.75, 09.37, 11.48, 13.61) | 0.13 to 0.28 s: the time to the press, and one trip to the server |

- **The cost row is a clock.** "Equilibrium used: 1.56s." came 1.50 to 1.58 s before the recovery row.
  `ataxia_recoveryLeft()` (`ataxia/014_Balance_Timers.lua`) reads it: seconds until both are back.
- **`freestand` also waits for paralysis, stun, bonds and prone** (HELP 4.6.1). A bare `cast` does not: "You are paralysed and
  cannot do that." 22 times in that day's two logs.
- **The Magi's PvP round uses both since v4.7.559:** `.claude/classes/magi.md`, "sendAttack() Flow". The other classes still
  queue the first command of their chain only, or use the alias below (Monk).

## Our shim: `aconfig rounds` (2026-11-01)

**Shipped in v4.7.470: off by default and Monk only. Its first fight with people attacking us was on 2026-11-03.** `aconfig rounds alias` turns it on for
the class, and the setting is saved per class. With the flag off, every send is byte-identical to before. It never applies while the basher
is on. Bashing is a later step.

`ataxia_roundDeliver` (`ataxia/ataxia/003_Queueing_Related.lua`) sits in the send wrapper (`misc_scripts/031`), after the
trait filter, so ASSESS never reaches an alias without its trait:

    send("queue addclear free g body;stand;combo T a b c")
      -> setalias lvfree stand/g body/combo T a b c      (only if the text changed)
      -> queue addclear free lvfree

| Rule | Why |
|---|---|
| `stand` goes first and once; nothing else moves | A `free` entry has no upright condition, so it can fire while prone. The offence still owns the spender's place |
| `queue addclear freestand stand;x;y` becomes `queue addclear free lvfree` | A `freestand` entry cannot fire while prone, so that chain would wait for ever |
| `full` with a `stand` stays raw | `free` would lose the class balance condition |
| Passes through unchanged: `/`, `%`, `{`; a command ending in a direction (`stand;n`, `stand;tumble sw`); a queue line that names our chain alias (`lvmove`); `queue add`, `insert`, `prepend`; a custom type such as `eb!p!w!t`; one command; text over 138 characters | Movement was left out of the shim by scope (v4.7.470): no log gave a game reason. Since v4.7.515 the movers send their own alias, `lvmove` ([below](#movement-is-one-queue-entry-lvmove-v47515)). 138 is a cautious cap. The longest alias text in our logs is 142 (`2026-10-11_shikudo-vs-runewarden-snb_attacker.txt` rows 1319, 1364, 1400). The 250-character probe is still open |
| A chain with `touch shield`, `curseward` or `reject <name>` stays raw | The next attack press rewrites the alias, and the game reads it when it fires, so a defensive key in that slot would run only if recovery came before that press. Raw, it goes at once or the auto-queue holds it. So `ts` and `cwd` send what they send with the flag off |
| A chain with `mind blackout` stays raw | It must run before the combo it hides, and that combo goes by `queue add`, raw. In an alias, the two would wait in different queues |
| `touch tentacle` ends the round; the next press sends the attack | It spends equilibrium, so the game holds each later command in the alias, past `queue addclear`. The chase lasts about 2.3 s (trigger 640) |
| A new target clears the queue: `clearqueue <type>`, or `clearqueue all` if a held command named the target in the last 6 s | The alias keeps the old name until the next press, and only ALL reaches a held command. A held `touch shield` names no target, so it does not cost a full clear. A repeat of the same name clears nothing |
| In retardation (v4.7.474): one command per round, and a press inside 1.2 s sends nothing | See [Retardation](#retardation-only-the-last-command-happens) |
| A line that replaces the round clears an alias waiting in ANOTHER queue (`clearqueue <type>`) | ADDCLEAR clears only its own queue, so that alias would still fire. A run line does not mark the queue empty, because it cannot say which press it answers: a newer round may wait there. The cost is one extra `clearqueue` when the queue type changes |

**Names:** `lv<type>` for `eq`, `bal`, `eqbal`, `class`, `free`, `freestand`, `full`. The longest, `lvfreestand`, is 11 of the
game's 12 characters. The movement alias is `lvmove` (v4.7.515). Trigger 800 gags exactly these, so a test alias such as `lvprobe` still shows.

**The gag is `deleteLine()`, not `deleteFull()`.** All 371 echoes of `pk` in our logs have a prompt right after them, but that
prompt can close other output too: `Your lungs have recovered enough...`, then the echo, then one prompt
(`3ys7NuHA` rows 1975-1977). `deleteFull` would eat it. The cost is one more prompt on screen per rewrite, and those logs
draw 12.5 prompts per rewrite anyway (4,643 prompts, 371 echoes).

**A hazard to watch in the first alias fight.** A flush has one prompt: three commands in one alias drew one
(`raw/live/probes_2026-11-01.txt`, part 3). `006_GAG` and `011_GAG2` use `deleteFull`, so if the LAST reply of a flush is one of
their refusals (`You must regain balance first.`), that round's prompt goes too. `001_QUEUE_COLOR_BALANCE` and
`007_QUEQUE_COLOR_EQUILIBRIUM` also use `deleteFull`, on `was added to your ... queue`, so an auto-queued rider would eat the
prompt in the same way. A round that ends with its spender does not do this. A round with a rider after the spender (`013` in
Rain) can.

**Readers.** We expect the run line to name the alias, until the first alias fight confirms it. `ataxia_roundRan` gives
`queue_Scan`, `shikudoLock.onQueueRan` and `shikudo.onTeleQueueRan` the chain the offence built. `aconfig rounds alias` clears
007's and 011's `runLine`, so they count a round at the press until a run line matches on this path. If the wording differs,
the MIND cap and the prelude count still move. `ataxia_roundSentText` gives the fight log and monk/004's send watcher
the alias text. The fight log header ends with `rounds raw|alias`, and a `# alias lvfree holds: ...` row gives the text at the start.

**Reload and login.** The text lives on `ataxiaTemp`, so a restart sets the alias again. So does a login: `levilogin()` clears
`ataxiaTemp.roundSend`, because a press during a dropped link records text the server never got. `misc_scripts/031` now
installs a new wrapper on a reload, around Mudlet's own `send`. The old guard kept the old wrapper until a restart.

**Answered by the first alias fight (2026-11-02, `fightlogs/2026-11-02_122916_Antoninus.log`, rows 1949-3190, v4.7.470).** The
target, Titonus, did not fight back: 0 afflictions gained and full health throughout. It tested delivery, not pressure.
- **The run line:** `[System]: Added LVFREE to your free queue.`, then `[System]: Running queued free command: LVFREE`. CONFIRMED
  live, 25 flushes. A new press first prints `[System]: Queued free commands cleared.`
- **`setalias` was never refused:** 22 sent, 22 echoed, 0 complaints. The rate was low, about 1 every 4 s.
- **`clearqueue free` with nothing queued** prints `[System]: Queued free commands cleared.` (row 3148).
- **`queue addclearfull` is answered with `[System]: All queued commands cleared.`**, then its `Added ... to your <type> queue.`
  line, about 60 ms after the send. CONFIRMED (OURS): `ours/2026-10-27_135412_Tabethys.log` rows 7324-7328 and 7436-7440; all 8
  such sends in that log are answered within three rows. So every clear the bash alias counts (`ataxia/003` `bashClears`) draws one line of trigger `clean-up/016`.
- **A manual `touch tree`** prints `You touch the tree of life tattoo.` with no `[Curing]` row. Ready 14.07 s later.
- **An off-balance spender inside an alias is refused and then HELD** (row 2685). A combo spends balance, so the `srd` rider `mind
  crush` drew `You must regain balance first.` and `mind crush Titonus was added to your balance queue.` It ran 2.06 s later, at the
  next recovery (row 2715), and spent 2.45 s of equilibrium (ours in Rain: the wiki's 3.40 x0.72, the Aldar Diadem and Rain, "Our
  speed factors" above). `free` needs equilibrium, so the next combo waited: 4.46 s from combo
  to combo, against about 2.1 s. The balance queue is not cleared by `queue addclear free`, so a held rider can fire after a
  target switch.
- **The other order fails too (live test, 2026-11-02).** With both up, `mind crush <t>;combo <t> ...` spent equilibrium, and the combo
  ran only when equilibrium returned, 2.43 s later. **A Shikudo combo needs equilibrium up, and MIND CRUSH needs balance up**, so a
  balance attack and an equilibrium attack cannot share a flush in either order. A pair takes about 4.5 s (2.1 + 2.45, ours in Rain).
  Evidence: one sample in each order. `vv` already sends mind attacks as separate rounds. The user says KAI CHOKE behaves the same way
  (`raw/players/kai-choke-2026-11-02.txt`); 2 logged rows show it held for equilibrium. So `srd` no longer chains them.

**Answered by the group fight (2026-11-03, `ours/2026-11-03_081009_Froedine.log`, v4.7.471).** People attacked us, and the screen log has 22 `has been slain` rows. All three recordings
are on [scoreboard.md](scoreboard.md). Together: refusals 7 of 76 recoveries (0.09, against 0.77 on the raw path), `was added` 7, setup first 99 of 102, superseded 1 of 110,
no complaint. `setalias` was refused 0 of 98. The 24 s recording reaches only 2 fired rewrites and the 271 s only 3, under that bar's 5; together they make 16.
- **The game holds a command that is off balance inside an alias.** `touch tentacle` spent equilibrium, so `wield` and `combo` drew `You must regain equilibrium first.` and
  `... was added to your equilibrium queue.` (rows 428-433). The tentacle costs equilibrium even at a target that is gone: `Nothing can be seen here by that name.`,
  `Equilibrium used: 1.53s.` (rows 3239-3244).
- **`queue addclear` does not remove a held command.** Six presses cleared the free queue after that hold, and the held commands still ran (rows 434-548).
- **Held commands run BEFORE the alias, and their run line says `free`** although the game added them to the equilibrium queue: `Running queued free command: WIELD
  STAFF489282`, `...: COMBO FROEDINE ...`, `...: LVFREE` (rows 546-550). A balance hold does the same (rows 3136, 3180).
- **`CLEARQUEUE ALL` removes a held command.** The reply is `[System]: All queued commands cleared.` In `ours/`, 82 held commands came before one such row, and 0 ran after it
  unless sent again: 28 never ran, 54 were sent again.
- **An alias keeps its target until the next press.** It fired at the old target 52 ms after a switch (row 550) and 1.35 s after one (row 3838). All 4 wrong-target rows failed
  only because that person had left the room.

**A held `endure` pair costs nothing, and we left it alone (2026-11-03).** `+aff paralysis` sends `endure` and `-aff paralysis` sends `endure stop` (`ataxia/004`). Off balance, the game holds
both and runs them first at the next recovery, in the same millisecond, and the round still fires (`102138_Tabethys` rows 8838-8841). 9 of 19 cycles ended like that, and endure stayed
up for 1.08 to 2.58 s in 5 (all in `ours/2026-10-27_112717_Tabethys.log`). `You drive out the invasive attempt to afflict you with paralysis.` does not prove what endure does: 4 of its 6 rows came with
endure down. So no log shows that endure helps, or that the pair hurts. The pairs make up all 10 `was added` rows of `102138_Tabethys` on [scoreboard.md](scoreboard.md), so read that bar with this in mind.

## An equilibrium rider is not free (2026-12-01, v4.7.553)

**Rule: an equilibrium action and a balance attack sent together cost the sum of their times, in
either order.** The code had called equilibrium "idle" while a balance swing spends balance, and
put equilibrium "riders" in front of the swing as if they cost nothing. Our logs show both orders
held (CONFIRMED, OURS, one sample each way; the rows are above):

| Order | What the game did | Source |
|---|---|---|
| Equilibrium first | `touch tentacle` ("Equilibrium used: 2.14s."), then `wield` and the balance `combo` drew "You must regain equilibrium first." and "... was added to your equilibrium queue."; they ran at "You have recovered equilibrium.", 2.04 s later | `raw/logs/ours/2026-11-03_081009_Froedine.log`:428-433, 545-548 |
| Equilibrium first (live test) | `mind crush <t>;combo <t> ...`: the combo ran when equilibrium came back, 2.43 s later | "Answered by the first alias fight" above |
| Balance first | after a combo, `mind crush Titonus` drew "You must regain balance first." and "... was added to your balance queue."; it ran 2.06 s later, at the balance recovery, and spent 2.45 s of equilibrium | `raw/logs/ours/2026-11-02_122916_Antoninus.log`:2685-2686, 2715-2716 |
| A move after equilibrium | "You are recovering equilibrium and cannot move yet." | `raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt`:125 |

So no order makes a rider free: it always costs its equilibrium time before the next swing. Two
facts make it worse in the basher. Our `;` separator is split by Mudlet, so the rider and the swing
go out as raw commands (section "A `;` chain is not one queue entry"), and a rider picked off balance
is refused, held, and then wiped by the next 0.3 s rebuild's `queue addclearfull`. And a held queue
runs in the order its commands were added, so a rider with no cooldown of its own that is in every
rebuild runs first at each recovery and the swing behind it is refused again (PLAUSIBLE, from the
order seen at Froedine rows 545-548; no basher log shows it).

**A card draw costs BALANCE, a whole swing.** `ldeck draw blackboar` printed "Balance used: 2.6s."
(ANOTHER PLAYER, an unnamed Earthlord, artefacts unknown: `raw/logs/2026-11-01_unknown_earthlord-vs-blademaster_loss_OwkA-G99.txt`:16-21). One reading.

**What the code does since v4.7.553.** The basher's own riders (the legend deck card, the Nicator
card, Death Stare, the belch, the soulstorm) are each the whole round, alone, as one queued command,
replayed until their line: `.claude/projects/basher/README.md`, "Rider rounds". The Infernal's Winter's
Heart deepfreeze joined them on 2026-12-01 (its landing is our equilibrium falling: no first-person line
is captured). The riders inside a class's round (Kai Choke, Searing Light, the Psion keepers and others)
still go in front of the swing, and their comments say what they cost; since 2026-12-01 they stand down
while an escape owns the equilibrium, so a pull's step out does not wait for them. The list is in the
same section. The Depthswalker's Timequake distortion is cast BOOSTED since 2026-12-01: the AB says boost
"removes the eq cost" (`raw/abadmin/aeonics_distortion_2426.txt`).

**Exceptions.** HELP 4.6 says "There are many exceptions". An ABADMIN record with no `Pre checks`
value shows the default flags, so the record does not tell which abilities are exceptions
(`classes/abadmin-vs-wiki.md`). Count an ability as needing both until a log shows otherwise.

**A Serpent's attack waits for equilibrium (CONFIRMED, OURS).** A DSTAB spends balance only, but it needs both. With a
SHRUG's equilibrium still down, our DSTAB drew "You must regain equilibrium first." and "dstab Mizik vardrax euphorbia was added to
your equilibrium queue.", and ran at the recovery (`raw/logs/ours/2026-11-11_102108_Mizik.log`:7537-7541, 7585-7588; also
:7224-7225 and `2026-11-12_133225_Aegoth.log`:248-249). So a hypnosis step that costs equilibrium goes AFTER the attack: there
it runs while the balance comes back. In front, a SEAL adds its 2.00 s to the round. Our offense does this since v4.7.563
(`withStep`, `serpent/002_Serpent_Offense.lua`).

**A round that goes out with equilibrium down can lose its attack (CONFIRMED, OURS).** Each raw piece is refused, the game holds
about five of them, and the rest go without a "was added" row. In the same log, at 10:26:28.953, three commands were held already, "g body" and "g gold"
took the last two places, and "stand", "wield shield dirk" and the DSTAB drew only "You must regain equilibrium first.". That happens after
each SEAL too: its 2.00 s end 0.2 to 0.3 s after a DSTAB's balance. So since v4.7.563 a Serpent round with equilibrium down leaves out "g body", "g gold",
the adder order and a "stand" that is not needed (`buildRound`); the next round has them.

- **Serpent, HYPNOTISE in front of DSTAB or FLAY: no wait (CONFIRMED, ANOTHER PLAYER, Gavai, 3 of 3).** "Gavai is attempting to
  hypnotise X!" and the attack have the same millisecond, in that order, and the next attack came 1.63 and 1.76 s later
  (`raw/logs/ours/2026-11-03_080944_Lauryyn.log`:1583-1585, `2026-11-03_081009_Froedine.log`:1399-1403, 4590-4593). The SNAP goes
  the other way: attack first, then SNAP, also in one millisecond (19 of 19).
- **SEAL needs equilibrium only** (record 3252: "Pre checks: equilibrium and prone"), so it can go off balance, at its full 2.00 s.
  The developers: "serpent can do all its hypno stuff off bal" (classlead #4).

## Movement is one queue entry: `lvmove` (v4.7.515)

**Every move our code sends is one free-queue entry by server alias.** `ataxia_queueChain("free", "lvmove", { "stand", "leap ne" })`
(`ataxia/003_Queueing_Related.lua`) sends `setalias lvmove stand/leap ne`, then `queue addclear free lvmove`. Callers: the
swarm's escapes (`S._queueMove`, `mnemosyne/009`), the explorer's steps, chase, lava escape and wall leap (`M._queueMove`,
`mnemosyne/008`), and the refused-jump re-sends (`basher/013`). The pull's wall and leap ride the attack: `S.decorate` sets the
alias and appends one raw `queue addclear free lvmove` to the attack chain, which Mudlet sends after the attack's own
`queue addclearfull`.

**Why.** The old `queue addclear free stand;leap ne` queued only `stand`; the leap went out raw. MEASURED in one capture: a raw
sweep step drew "You are recovering equilibrium and cannot move yet." (`raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt`
rows 124-125), and the room changed 0.35 s later, at the equilibrium's return (the auto-queue's `[System]` line is gagged, so
which queue held it does not show). The malagma death of 2026-11-24 (no capture filed in `kb/raw`; the maintainer's analysis
quotes the screen lines): three `stand;leap ne` sends in 8.7 s with no game line on screen, stuns in between, and a cleared
queue (`cq all`) before each re-send. The auto-queue holds a refused raw command on the balance or equilibrium queue, which does
not wait for a stun. `free` waits for balance, equilibrium, unbound, not paralysed and not stunned.

**What the screen hides.** `006_GAG` and `clean-up/002` delete "You must regain balance first." and "You must regain equilibrium
first."; `006_GAG` deletes every line that contains `[System]` (so `Added ... to your ... queue` and `Running queued ...` never
show); `001` and `007` delete "... was added to your balance/equilibrium queue." While a swarm move is watched, trigger
`mnemosyne/114` says these in the swarm's words and re-sends a lost move ([07-explorer.md](../../.claude/projects/mnemosyne/07-explorer.md),
"A lost escape move is found in a second").

**Not seen yet (UNVERIFIED).** No capture holds a move inside a server alias. Two things follow from the documented alias
behaviour and are not measured: that a refused move piece inside the alias is HELD like a refused attack (rows 2685 and 428-433
above show it for `mind crush` and `wield`/`combo`), and that the move costs the same. `free` waits for balance too, so a leap
that needs only equilibrium now also waits for balance. LEAP itself costs 1.0 s of balance (OURS, "What a move costs" below);
whether it is refused off balance is not captured.

## Retardation: only the last command happens

MEASURED, 8 runs, 24.2 s, an inference from rows, and no HELP file states it (`ours/2026-11-03_081009_Froedine.log`).

**The cause is a vibration in the room.** `As the retardation vibration embeds itself, time itself appears to slow.` starts it, and `Tabethys claps her hands and the retardation
vibration is dampened.` ends it. In `081009_Froedine`, the sluggish rows stop before each clap (rows 2288, 2993) and start again after the embed (row 2689, then row 2736). In
`102828_Harkon`, the embed at row 6773 comes just before the first sluggish row, 6781. An earlier version of this page pointed at Kaden's deepfreeze: that was a guess, and these rows replace it.
- `You move sluggishly into action.` prints once per command, when the run fires.
- **Only the last command of the last run happens,** about 1.05 s later (1.02 to 1.09): 7 of 8 runs.
- **A new run replaces the waiting one and starts the delay again.** Runs at rows 2059, 2087 and 2099 gave one combo at row 2113, 1.03 s after the last. Balance and equilibrium
  are still up while a command waits, so each press fires at once. A held key could keep an attack from ever happening.
- **`transition to oak form` was lost,** so the Oak combo behind it was refused from the old form, 3 of 3 (runs at rows 2152, 2736, 2765). Outside retardation, the
  transition worked each time a reply showed.
- `setalias` and `queue addclear` print no sluggish line.
- A second sample, `102828_Harkon` row 7017: a run of 5 commands, and no attack followed in 1.7 s. The fight had other interrupts at that moment, so this does not settle anything.

**Our rule (v4.7.474, alias path only).** The shim sends ONE command: `stand` if prone, the staff if GMCP says it is not in hand (with no item id or no GMCP list, it assumes
the staff is in hand), the transition, and then the attack. `g body`, `g gold`, `parry` and `assess` do not take the slot. A press inside 1.2 s (1.05 s plus a send's 0.13 s) sends nothing. A target switch
lifts the gap, and shield keys and movement never wait. `ataxia.retardation` is saved, so the shim also asks for the 5 s timer of `retardationOn`: a restart cannot leave the
rounds slowed. The first slowed run of each spell still goes out whole, because the flag rises on its sluggish lines. The raw path has no such rule. **None of this has run in a fight yet.**

**Not known yet:**
- Whether a rewrite beats recovery reliably. **Group fight: 16 fired the new text, 1 the old, and 12 did not show (2026-11-03).** The first strict case on our seat (`fightlogs/2026-11-02_131934_Titonus.log`, rows 216-231):
  `sr;zz` while balance was down queued `mind impatience`, the rewrite arrived 91 ms before recovery, and `zz`'s combo fired. A press
  with balance UP fires at once, so `sr;zz` then runs `sr` now and `zz` at the next recovery (rows 88-161). That is correct, and the
  scoreboard counts it as superseded (row 95), as it does a recording's first round (row 8). The bar of 5 needs presses with balance down.
- A refused `setalias`: we would record text the server never took, and only a login or a changed round would set it again. None in 120 sends so far.
- Whether the v4.7.474 fixes hold the pass bars in a fight. `python tools/fightlog_import.py --score` prints the bars beside the
  numbers, and [scoreboard.md](scoreboard.md) holds every log. It splits a log at its first `setalias lv...` row or queue line naming a round alias, so one recording scores as a raw part and an alias part.

**Still raw on purpose:** `queue add free <chain>`, and MIND BLACKOUT's whole press with the combo it hides (`011`, off by
default). The plan's shim covers ADDCLEAR only.

**A raw-path fault, pinned and not fixed.** The raw run line shows only the chain's first command (`G BODY`), so `011` sees no
`combo` in it, and a combo that ran does not end vv's burst. Once a run line has matched, `comboQueued` does not end it either,
so at the cap (4) Rain's burst stays over. The alias path reads the whole chain and does not have this fault
(`test_shikudo_telepathy.lua`).

## Moves that fail without leaving the room

Some lines say a move failed although the exit is real. Code that moves us must re-send the move
on these lines, and must not treat the exit as a wall.

| Line | Cause | Balance | Source |
|---|---|---|---|
| `The ground seems to tilt and you fall with a thump.` | dizziness (we fall prone) | the fall TAKES balance; how long is not measured | CONFIRMED (user, 2026-10-15, `kb/raw/players/dizziness-fall-2026-10-15.txt`) |
| `The world spins dizzyingly around you and you sway upon <mount>, before tumbling in a sprawl from your mount's back.` | dizziness, mounted: a queued MOUNTJUMP ran and failed; then `You lose purchase on <mount>.`, prone, on foot | `Balance used: 2.1s.` (one sample, OURS) | CONFIRMED OURS (`kb/raw/live/fire_elementals_kite_death_2026-12-04.txt`, 13:14:57.67). Two other mountjumps of the same dizzy minute went through: the throw is a chance, its rate is not measured |
| `You slip and fall on the ice as you try to leave.` | an icy room | moving needs balance, but a slip does not take it | CONFIRMED (user, 2026-09-30) |

Dizziness can be uncurable (the Mnemosyne boon Poindexter gives "permanent dizziness"), so the fall
can happen on any step of a run. The explorer handles it in `M.onDizzyFall()`
(`src_new/scripts/.../mnemosyne/008_Explorer.lua`, trigger `mnemosyne/109`, v4.7.426): it re-sends
the move and never condemns the exit. Since v4.7.515 the re-send is the one entry `lvmove` = `stand/<dir>`, so the
step waits for the balance. Before, it was `stand;<dir>`: only the stand was queued, and the step went out raw at once.
Since 2026-12-04 trigger 109 also reads the mounted throw, and a WATCHED swarm or kite move takes both lines first
(`S.onDizzyFall` -> `S.onMoveTripped`, `mnemosyne/009`, the same path as gravehands): the same move again into the free
queue, not the tumble that a lost move gets (`.claude/projects/mnemosyne/08-magi-kite.md`, "One cast per visit").

## What a move costs: walk, leap, mountjump, tumble (OURS)

| Move | Its line | Balance | Source |
|---|---|---|---|
| WALK (`<dir>`) | the new room only | no `Balance used:` line; the explorer walked again 0.67 s after a walk | OURS, `kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt`:367-394 (the explorer's walks); no walk in that log shows the line |
| LEAP (`leap <dir>`) | `You bunch your powerful muscles and launch yourself in a majestic leap ...` | `Balance used: 1.0s.` | OURS, the same log :2189 (one sample) |
| MOUNTJUMP (`mountjump <dir>`) | `You pull back the reins on your mount and jump off to the <dir>.` | `Balance used: 1.0s.` | OURS, five samples: `raw/live/fire_elementals_kite_death_2026-12-04.txt` (two), `raw/live/dyissan_swarm_death_2026-11-30.txt`, `raw/live/vampire_death_2026-12-03.txt`, `raw/live/wall_mountjump_2026-12-02.txt` |
| TUMBLE (`tumble <dir>`) | `You begin to tumble agilely to the <dir>.` ... `You tumble out of the room.` about 4 s later | 5.0 s, 6.3 s, 9.0 s (three samples) | OURS: the tumble section below; `raw/live/fire_elementals_kite_death_2026-12-04.txt`; `raw/logs/2026-12-04_bravado-blazing-deaths.txt`:503 |

Every move needs equilibrium ("You are recovering equilibrium and cannot move yet.", above). A cast needs balance and
equilibrium, so a jump INTO a fight room holds the first cast for its 1.0 s, and a walk does not. The Magi kite walks back
into its fight room for that reason (2026-12-04, `.claude/projects/mnemosyne/08-magi-kite.md`). Whether a walk is refused off
balance is not captured.

## A tumble's landing: the GMCP came before the text (2026-11-09)

Source for this section: `kb/raw/live/mnemosyne-tumble-back-in_2026-11-09.txt`, one log.

| Fact | Evidence | Confidence |
|---|---|---|
| A tumble starts with `You begin to tumble agilely to the <dir>.` and uses 5.0 s of balance | The game's own `Balance used: 5.0s.` follows that line (lines 2-6) | CONFIRMED (the game's line, one sample) |
| It lands about 4 s later, with `You tumble out of the room.` | Prompts at 13:21:54.034 and 13:21:58.076 (lines 7 and 53) | MEASURED (one sample) |
| The landing's GMCP reached our handlers before its text | The echoes of code run from `gmcp.Char.Vitals` (lines 41-47) print before `You tumble out of the room.` (line 48) | MEASURED (one log) |
| Roll Hide's effect prints after the room | `Your inelegant departure sends your pursuers reeling in confusion.` (line 52) | CONFIRMED (the game's line, one sample) |

The order of GMCP and text is not proven for every line. The swarm's ice code
(`009_Swarm_Tactics.lua`, `S.noteIce`) treats it as open, and that is the safe rule: code must
not depend on either order. Since v4.7.483, `S._noteLanding()` records a landing from the map
state, and every reader and writer of the retreat record calls it first.
