# Agent Instructions for LEVI-Achaea Combat System

- **A boon line is tagged to its boon, or it is lost data**. `tools/check_boon_lines.py` checks the registry, trigger callers and filed raw lines.

## A review that nothing starts does not run (2026-12-03)

The skill `deep-review` existed from 2026-04-10. In 59 sessions with a transcript it ran zero times, and it always asked the same four lists,
which named neither this file nor `kb/`. In the same time a new sender broke a rule that an older release had made (v4.7.566, the rule
of v4.7.543), and the maintainer found most defects in a log or a death. Two rules follow:

- **A duty needs a place where each session passes.** `tools/ci_local.py` runs before each push, so its last rows name the review that the
  branch owes (`tools/review_scope.py`). When you add a duty, name the command that says it. A skill alone is an offer.
- **A checklist is fed by our own defects, or it goes stale.** A check in `.claude/skills/deep-review/lenses/` names the release that paid
  for it; a check without one is the first that a refresh cuts. `docs/ai-includes/review-refresh.md` says how they stay up to date.

## Pitfalls learned 2026-09-19 -- 2026-09-25 (v4.7.326 -- v4.7.356)

- **Count a game line before you anchor on it.** The author's server wraps at 119-124 columns;
  a longer line reaches Mudlet as separate rows, and a pattern that runs past the break -- or a
  SHORT fragment that happens to straddle it -- never matches, silently. Three triggers from one week
  did it (the gravehands confirmation cast every Apostate room's summon twice). **Chat pastes arrive
  UNWRAPPED**, so a paste is not evidence of a line's length. Match an early phrase;
  `tools/check_wrap.py` (CI) and `tests/test_trigger_wrap.lua` now guard it.
  **Since v4.7.441 the game does not split lines (`CONFIG SCREENWIDTH 0` at login), so the one-row rule is
  defence in depth. Do not cut a working whole-line pattern to its first words:** the game names a victim
  late in a denizen's line, and a phrase that stops before it also matches a hit on a groupmate (v4.7.603 to
  v4.7.609 did this to 10 patterns; v4.7.611 put them back).
- **Assert on the pattern, not the file.** A test that searches a trigger FILE for a phrase passes on
  the comment -- the gravehands test kept passing on the comment that explained its own fix.
- **A helper named for one class, whose body is not, is gated by its CALL SITE.**
  `ataxiaBasher_infGravehands` had the Apostate branch from day one and only the Infernal round
  called it; `ataxiaBasher_infDeathaura` likewise. Two boons were inert on a class for months. Grep
  the callers, not the branch.
- **A seeded default is not a backfill.** A default list only runs on a fresh install; the backfill
  is what reaches existing saves. `baalzadeen` sat in the default for months and no user got it -- and
  its absence inflated the swarm count.
- **A table whose comment names two sources, with a caller for one, reads as complete from either
  end.** `M.BOON_FLAGS` "latched from the claim and the BOONS list" -- only the claim was wired, so 15
  boons were lost on every reimport.
- **Latch state in the context it belongs to.** The row latch had no in-tower check and 19 of 20
  consumers do not check either; gate at the latch.
- **One equilibrium-spending action per queued round** -- the chain runs back to back. And an action
  that REQUIRES equilibrium without spending it must go BEFORE the ones that spend it.
- **A cost nobody captured is not a free cost (v4.7.550).** ACTIVATE BLOODSHIELD rode FIRST in the
  basher's round, the Magi reflection cast and the hit and run's alias for its whole life on the note
  "cost UNVERIFIED, so treated as free"; one screen showed `Equilibrium used: 0.78s.`, and everything
  behind it had waited for that (`kb/defences/README.md`, "Bloodshield"). Until a cost is captured,
  place the action as if it costs both balance and equilibrium: alone, or last.
- **An equilibrium rider is not free, in either order (v4.7.553).** Death Stare, the belch, the
  soulstorm and the card rode in front of the basher's swing on "3s of eq rides free beside every
  balance swing"; the game held the swing behind an equilibrium action and an equilibrium action
  behind a swing (`kb/mechanics/balance-and-queueing.md`, "An equilibrium rider is not free"), and a
  card draw costs balance. A rider costs its time before the next swing; decide whether it is worth
  that, then send it as its own round (`ataxiaBasher_riderRound`). Gate:
  `src_new/tests/test_basher_eq_riders_2026_12_01.lua`.
  Measured for the Serpent (same kb page, v4.7.563): HYPNOTISE in front of a DSTAB holds nothing, and SUGGEST, SEAL and SNAP do, so they go after it.
  It was found by a count of what enemy Serpents do in our logs, and one of our own logs refuted our first order.
- **A flag that nothing downstream reads is tested by nothing.** A Psion keeper never marked the
  round's equilibrium spent; harmless until shatter came after it.
- **If one refusal recovers the lost move, its mirror must too.** The mounted refusal re-sent the jump;
  the "no mount" refusal did not, so a stale mounted belief lost an escape.
- **A move that failed by chance is not a lost move.** A dizzy throw (or the hands of the grave) ran the
  move and spent its balance; the kite treated it as lost and re-sent it as a 6.3 s tumble, and died in
  the room (2026-12-04, the fire elementals death). Re-send the SAME move (`S.onMoveTripped`,
  `mnemosyne/009`); keep the costly fallback for a move the game really lost.
- **A plan's next step must sit above the ladder's opportunistic rungs.** The kite's one cast came back
  in on a round whose Hot Springs bloodboil rung sat above it, so the heal replaced the cast, no cast
  line came, and the kite never stepped out (2026-12-04). When a multi-round plan owns the round, the
  rungs above its step skip with a reason (`kiteCast`, `basher/002`).
- **Mudlet's global `command` is the last line the player TYPED, not the last line we SENT.** The wall
  handler used it as the walked direction and sent `leap t Kushy`, `leap follow Tabethys` and `leap l`,
  each with an `addclearfull`. A step of the mapper, a trigger or a script never sets it. Take what went
  out from `sysDataSendRequest`, with its room and time (v4.7.558, `ataxiaBasher_walkSent`).
- **Trust the captured behaviour (and the player) over the wiki -- and over the AB block.** The wiki
  says the free transcendence action works "while off equilibrium"; in game it requires equilibrium.
  Gravehands' AB block says "3.00 seconds of equilibrium"; in game it takes BALANCE, so the Apostate
  summon collided with the deadeyes swing for seven releases (v4.7.354). The AB block said shatter was
  a 3.10s-equilibrium action usable any time; the package had only ever used it at full transcendence.
- **An AB or wiki cost is a BASE cost, and another player's reading is theirs (2026-11-13).** Our
  equilibrium is the base x `ataxia_eqFactor` (the Aldar Diadem x0.85, Rain about x0.85 more). The KB
  cited Mystor's 0.85 table as our speed-up with the cause "unknown". Name whose number a doc gives, and
  read an artefact size in code only through `misc_scripts/033_Artefacts.lua`, from the player's own list
  (`kb/mechanics/balance-and-queueing.md`, "Our speed factors").
- **A retreat must check that it worked.** The escape ladder retreated from a swarm that followed
  every time, and each retreat held the attacks while it tried to leave -- half the fight spent
  attack-held, while the fighting that did happen was winning (v4.7.370). An action whose premise
  is "this gets us somewhere better" has to look at where it got us, and stop repeating when it
  didn't.
- **A status line printed before its gates is a lie on every prompt a gate stops it.** "DYING FAST
  ... leaving." printed five times with nothing leaving (v4.7.370; the same shape as v4.7.314's
  escape banner). Print after the decision, or say what stopped it.
- **A boon's name is not an ability's syntax.** The Psion heal sent `enact roth` for its whole life
  -- Roth is the Mnemosyne boon; the ability is WRATH, and the package's own alias said so. Every test
  asserted `enact roth`, so every test agreed with the bug (v4.7.360). When a command comes from a
  boon or wiki text, check it against the AB block's Syntax line or an existing alias.
- **A per-cast damage comparison is not a rotation comparison.** v4.7.352 made a paid Psion shatter
  "the main tool" on every idle equilibrium because one Mindbreak shatter out-hit single deathblows.
  But the queued round waits for equilibrium AND balance, so the 3.10s shatter held every weave back
  -- and the weaves are what BUILD transcendence, which paid for the free shatters. The user: *"you
  keep using Psi shatter when we should be using weavings"* (reversed v4.7.356). Before adding an
  action to the round, count what it delays and what the delayed action was feeding.
- **A belief that must not survive a reload lives in `ataxiaTemp`.** `ataxiaBasher` and `ataxia` are
  saved; a saved `mounted = true` would outlive the reload that dismounted us.
- **Pick a free version number AFTER fetching main.** A concurrent PR took v4.7.336 while a feature was
  in flight; merging the duplicate published a package without the feature (fixed as v4.7.337).

## Pitfalls learned 2026-07-31 / 2026-08-02

- **Do not overload an existing flag key with a second meaning.** `control` already meant
  "BANK rage until affordable" in two rotations; reusing it for "prioritise this ability"
  silently restored banking that v4.7.145 had MEASURED and rejected (aeon ~5.6s against a 35s
  cooldown). A new meaning gets a new key (`slows`). The existing test caught it in one run --
  which is the argument for writing the behaviour-pinning test when you make the measurement.
- **An ordering test must exercise a case where the order actually differs.** Chrono Curse is
  second in its table, so at full rage it fires with or without the new priority -- the test
  proved nothing until it was rewritten around the Rage-Fuelled descending-cost sort, which is
  the only thing that reorders that table. Before asserting on priority, check the baseline
  would genuinely have picked something else.

- **Clearing the state does not retract the COMMAND.** `queue addclearfull` means the basher's
  attack is already sitting server-side waiting on balance. Setting the flag that produced it
  (`ataxiaBasher.shielded = false`) only changes the NEXT rebuild -- and the rebuild is
  prompt-driven, so the stale command gets a full balance round to fire. A wasted raze into a
  dead shield costs a swing and 17+ rage. Anywhere a conditional action is pre-queued (raze,
  shield-swap, card draw), the condition changing mid-flight needs an explicit re-send. Send it
  through `ataxiaBasher_attack`, never `assembleAttack` -- the gates (swarm hold, danger level,
  player-flee) live in the former, and a swarm pull chain is one queue entry that any
  `addclearfull` would wipe.
  **A flush also deletes the prerequisites other code queued (v4.7.521).** The prone handler queued
  ONE `queue prepend eqbal stand`; the last stand's `cq all` deleted it, and the `freestand` shield
  then waited for a stand that never came (two tries, the stand gave up at critical health;
  `kb/raw/live/shield-touch-prone_2026-11-24.txt`). Whoever clears the queue re-queues what its own
  command needs, after the clear: `ataxiaBasher_queueShield` sends the stand itself.

- **A `;` chain is NOT one queue entry (corrected 2026-11-01).** Mudlet splits `;` before sending, so
  `queue addclearfull stand;<a>;<b>` queues only `stand`; `<a>` and `<b>` go raw and the game's
  auto-queue re-adds refusals (`kb/mechanics/balance-and-queueing.md`, CONFLICTS #53). One spender per
  round is still the rule: `<b>` gating on "do I have equilibrium / word balance / shin *right now*?"
  is reading a moment before `<a>` ran. Both pass, only the first
  pays, the second is REJECTED -- after stamping its cooldown. Three live instances (Blademaster
  shin, Depthswalker word, and the shin arithmetic that fails even when the eq would not). When
  you add an ability to a rotation: name its resource, then grep the same function for anything
  else spending it. Helper-by-helper correctness proves nothing. Fix by passing a flag
  (`wordUsed`, `shinSpent`) -- no current-state read can substitute.
- **In one alias, a failed move leaves the rest of the alias running in the wrong room (2026-12-01).**
  The hit and run's way back in is one entry, `stand/<in>/<hit>/stand/<out>`: if `<in>` fails (a wall, a
  slip), `<out>` still runs, from the room we never left, through a door that may lead anywhere. So the
  entry is sent only when that door leads nowhere or to a cleared room, and never with a tumble in it
  (any later move cancels a tumble). Before putting a move and anything after it in one alias, ask
  where the rest runs if the move does not go (`mnemosyne/009` `S._hitRunEntry`).
- **Skip the CALL, not the result.** When a helper stamps its own cooldown, discarding its
  return value still burns the stamp. `bmThunderstorm` bought a 4s lockout on rounds whose
  output was thrown away.
- **A helper that STAMPS must refuse on exactly the conditions its caller refuses on.**
  `infGravehands` latched `infTyrannyRoom` and was then discarded by the shielded branch dozens
  of lines later -- and that latch is only overwritten by a different room, never reset, so one
  shielded first contact killed Tyranny in that room for the session. Its four sibling helpers
  all self-guard on `shielded`; the exception is what breaks.
- **Store the KEY in a replay record, never the command.** `basher/011` releases a held pick on
  `pend.verb == <map key>`. Psion stored `"weave barbedblade"` and was never released; Golden
  Dragon works only by the coincidence that its commands equal its keys. A coincidental match
  between identifier and display string is a latent bug in whichever twin lacks it.
- **Guard on the property that makes the cache wrong, not a correlated one.** The legend-deck
  replay goes stale only for cards whose TEMPLATE contains `<t>`; keying the guard on the
  `target` field (which every pending record carries, for `stampAff` attribution) also dropped
  the four untargeted cards.
- **A sweep finds the sites that LOOK like the others.** "The seven culling gates" were eight;
  the missed one compares raw rage instead of calling `rageAfford`, which is exactly why the
  shape-based sweep skipped it. Third count error this arc (37 not 40, 29 not 28, 8 not 7).
  Count call sites, do not estimate them -- and expect the outlier to be the one that matters.

- **Mudlet `type: 3` is EXACT WHOLE LINE.** A type-3 pattern that is a FRAGMENT never fires,
  silently. Two triggers shipped dead this way, one of them a boss safety inert for 60+
  releases. Fragments are `type: 2` (line start) or `type: 0` (anywhere). Enum: 0 substring,
  1 regex, 2 begin-of-line, 3 exact, 4 lua, 5 spacer, 6 colour, 7 prompt.
- **When you make a READ global, audit the WRITE globally.** Rage-Fuelled put its check in one
  predicate used by 37 call sites, but wired the spend only where an existing line happened to
  be replaced -- seven rotations then read a charge they never cleared. **A migration that
  works by replacing an existing line silently skips every site that never had that line.**
- **Spend/consume logic belongs at a wrapped consumption point, not at each `return`.**
  Multi-exit functions guarantee an eventual miss.
- **Transient state goes on `ataxiaTemp`, never `ataxia`.** `ataxia` is serialized wholesale
  and `deepMerge` lets a disk value overwrite unconditionally, so a run-scoped guard stored
  there survives a reload while the non-persisted globals it guards do not -- defeating itself
  on exactly the path it exists for.
  **A handler id there does worse: `killAnonymousEventHandler` takes a number, and after a load the number is from an earlier session, so it
  removes a handler of another script.** The updater did this at each update until v4.7.585. For a handler that a reload replaces, use
  `registerNamedEventHandler(user, name, event, fn)`: Mudlet keeps the id and replaces the old one. (`tools/check_orphans.py`, check 3, lists the other sites.)
- **A passing test in the wrong `describe` is invisible.** It inflates the count, exercises the
  right function, and proves nothing about the block it claims to cover. When a helper name
  recurs across blocks in a file, anchor edits on something unique to the block.
- **Appending to a test file means moving the teardown.** Several files end with shared-state
  restoration; describes appended after it run with the teardown already applied.
- **Unit-testing primitives in isolation proves nothing about composition.** `brFree`,
  `rageAfford` and `brSent` each had passing tests while the callers leaked the charge.
- **Check the resource type first for any new AoE.** Equilibrium / word-balance / pet-order /
  free-queue abilities RIDE alongside the swing; balance ones REPLACE it. Two crowd abilities
  shipped days apart are wired oppositely for exactly this reason.
- **Look for an existing damage-type branch before building a new one.** A suppression affix is
  the same question a mob-resistance toggle already asks.
- **Match the effect TEXT, not the affix NAME -- but pin only the frame.** Affix names vary per
  member; the sentence carries the datum. The sentence varies too ("damage you deal" vs
  "damage dealt"), so leave the middle loose.
- **Verify counts, never `grep -c` them.** Claimed 40 rageAfford sites (really 37) and 28 boon
  flags (really 29 -- the naive grep returns 31 because two `mnem*` flags are affixes).

## Before Coding Offensive Systems

**You MUST read these files first:**

0. **[../kb/afflictions/README.md](../kb/afflictions/README.md)** - How afflictions and cures work from both sides, the cure catalog (joined to our code), class cures with their blockers and fire lines. `kb/CONFLICTS.md` lists known mismatches.
1. **[classes/lock_types.md](classes/lock_types.md)** - All lock type definitions (Softlock, Venomlock, Truelock, Focuslock, Riftlock, Salvelock, Sleeplock, Aeonlock)
2. **[classes/<target_class>.md](classes/)** - Class-specific kill routes, gating requirements, lock afflictions
3. **[classes/README.md](classes/README.md)** - Affliction stacking by herb, class-specific lock affliction table

## Before Coding Defensive Systems

Read the **`kb/afflictions/`** (cure channels, catalog with our SSC priorities, class cures) and the **attacker's class documentation** in `.claude/classes/<class>.md` for kill routes to counter, gating requirements, priority cure recommendations, and class-specific lock afflictions to prevent.

---

## Combat Systems Quick Reference

| System | Namespace | Dispatch | Key File(s) |
|--------|-----------|----------|-------------|
| **Serpent** | `serp_*` globals | `zz`/`xx`/`vv`/`sr`/`srd` set a mode and attack; `ek` → `serp_ekanelia_offense()` | `serpent/002_Serpent_Offense.lua` |
| **Shaman** | `shamanOffense` | `zz`/`sr` → `shamanOffense.dispatch()` | `shaman/028_Shaman_Offense.lua` |
| **DWC Infernal** | `infernalDWC` | `zz` → `infernalDWCVivisect()` | `dwc/001_Infernal_DWC_Vivisect.lua` |
| **Blademaster** | `blademaster` | `bmd`/`bmdq`/`bmbs` → `blademaster.run()` | `blademaster/005_CC_BM_Ice.lua` |
| **Apostate** | `apostate` | `zz`/`xx`/`vv`/`sr` → `apostate.dispatch()` (`ll` and `corr` are no aliases: checked 2026-12-03 against the active ones) | `apostate/015_CC_Apostate.lua` |
| **Psion** | `psion` | `zz` → `psion.dispatch()` | `psion/001_Levi_Psion_Logic.lua` |
| **Shikudo Dispatch** | `shikudo` | `sk`, and `zz`/`xx`/`vv` with no Tekura stance → `shikudo.dispatch()` | `shikudo/006_CC_Shikudo_Dispatch.lua` (the old 008 ran in its place until v4.7.591) |
| **Shikudo Lock** | `shikudoLock` | `sr` → `shikudoLock.dispatch()` (`shikudolock()` only wraps it) | `shikudo/007_CC_Shikudo_Lock.lua` |
| **DWB Runie** | `dwbRunie` | `dwbRunie.dispatch()` | `dwb_runie/001_DWB_Runie_Logic.lua` |
| **Magi** | `magi.offense` | `zz`/`xx`/`vv`/`cc`/`sr`/`mm` | `mage/004_Magi_Offense.lua` |
| **Tekura 6L** | `tekura6` | `tk6()` | `tekura/002_Tekura_6Limb_Offense.lua` |
| **Snipe** | `snipe` | `snt` → `snipe.fire()` | `snipe/001_Snipe_System.lua` |
| **Basher** | `ataxiaBasher` | Prompt-driven | `genrunning/004_Autobashing_Functions.lua` |

All script paths relative to `src_new/scripts/levi_ataxia/levi/levi_scripts/`.

**For detailed system docs**, see the corresponding memory files:
- Serpent → `memory/serpent.md` | Shaman → `memory/shaman.md` | Magi → `memory/magi.md`
- Apostate → `memory/apostate.md` | Blademaster → `memory/blademaster.md` | Tekura → `memory/tekura.md`
- Snipe → `memory/snipe.md` | DWB Runie → `memory/dwb-runie.md` | SLC → `memory/slc.md`
- Basher → `memory/basher.md` | Basher Overhaul → `memory/basher-overhaul.md` | Affliction Tracking → `memory/affliction-tracking.md`
- Bug Patterns → `memory/bug-patterns.md` | Codebase Structure → `memory/codebase-structure.md`

---

## Class-Specific Lock Afflictions

| Classes | Lock Aff | Blocks |
|---------|----------|--------|
| Knights, Monk, Serpent, Sentinel, Blademaster, Elemental Lords | Weariness | Passive cures |
| Apostate, Pariah, Bard, Priest | Voyria | Sip healing |
| Magi, Sylvan | Haemophilia | Blood cures |
| Alchemist | Stupidity | Transmutation |
| Depthswalker | Recklessness | Shadow cures |
| Psion | Confusion | Mental cures |

---

## Lock Types Quick Reference

| Lock | Afflictions | Escape |
|------|-------------|--------|
| **Softlock** | asthma + anorexia + slickness | Focus → eat bloodroot → eat kelp |
| **Venomlock** | + paralysis | Focus → eat bloodroot |
| **Truelock** | + impatience + class aff | None without help |
| **Focuslock** | mental aff stacking | Hope Focus cures anorexia |
| **Aeonlock** | aeon + asthma + kelp stack | Must cure asthma first |

---

## Code Header Template

When creating/modifying offensive Lua files, include:

```lua
--[[
  OFFENSIVE SYSTEM - <Class Name>

  REQUIRED READING before modifying:
  - .claude/classes/lock_types.md (lock definitions)
  - .claude/classes/<class>.md (class mechanics)

  Lock progression: Softlock → Venomlock → Truelock
  See lock_types.md for affliction requirements and escape routes.
]]--
```

---

## Setup Wizard Coding Conventions

When modifying `leviSetup` (misc_scripts/020_Setup_Wizard.lua):
- Follow the existing `cecho()` color pattern (dark_orchid headers, green values, light_slate_blue labels)
- Namespace: `leviSetup` — all functions under this table
- Dispatch: `leviSetup.dispatch(cmd, rest)` from `ataxia setup` alias

---

## Key Files Reference

| Path | Purpose |
|------|---------|
| `.claude/classes/lock_types.md` | Comprehensive lock definitions |
| `.claude/classes/README.md` | Class index and combat concepts |
| `.claude/classes/<class>.md` | Per-class kill routes and mechanics (26 classes) |
| `CLAUDE.md` | Main project documentation |
| `docs/ai-includes/agent-teams.md` | Multi-agent team coordination guide |

---

## Basher Pitfalls (learned the hard way)

### Reload-safety: login-only globals crash the always-live path
Many combat globals are created **only inside `levilogin()`** (`login/001_Login_Function.lua`), which fires on the "logged in" event. A **package reinstall/reload (SYSUPDATE) does NOT re-fire login**, so those globals stay nil — and always-live code (prompt triggers, `gmcp.Char.Vitals` handlers, the attack loop) then indexes/arithmetics them and crashes. Confirmed victims: `bashStats`, `battleRage_Timers`, `tBals`, `shape` (an Earth Lord magma-seethe trigger did `shape = shape + 1`).

**Rule:** any global a prompt/combat trigger or the bashing path reads must have a **load-time (module-scope) idempotent init** — `X = X or <default>` at the top of a script that loads at package load (see the block at the top of `basher/001_Bashing_Functions.lua`). Use `or` so a live value survives mid-session; use the **full shape** when subfields are indexed (`tBals.timers`), not bare `{}`. To find siblings, grep `levilogin` for its assignments and check each against unguarded index/arith on an always-live path — don't trust that "it's set at login."

### Battlerage double-call: pre-call arming eats the real fire
`ataxiaBasher_magiBashing` (and any class whose autobash loop pre-calls its bashing function for setup) is invoked **twice per cycle** — once discarded (stormhammer/GUI prep in `genrunning/004`), once for the real send. This was harmless while the class used `standardBattlerage` (a pure read), but a **custom `*Battlerage` that ARMS cooldowns on fire** will arm them on the discarded pre-call, so the real call returns `""` and **no battlerage is ever sent**. Fix: the pre-call must run setup ONLY (e.g. `ataxiaBasher_magiStormPrep()`), never the battlerage.

### eq/balance timers: nil stopwatch aborts the EQUILIBRIUM trigger
`stopStopWatch(nil)` throws. On a fresh session the eq/bal stopwatch globals are nil, so `endEQTimer`/`endBalTimer` threw and aborted the EQUILIBRIUM trigger **before `EQHighlight()` ran** — the on-screen eq/bal bars silently vanished. Guard stopwatch stops with `if <id> then ... end`.

### GMCP field shapes (2026-07-23 audit — see [[gmcp-backlog]])
- **`gmcp.Char.Name` is an OBJECT `{name, fullname}`, not a string** — compare `gmcp.Char.Name.name`. A string-vs-table compare silently never matches (bug: Stormhammer could self-target; Magi-coord self-check never fired).
- **`Char.Items` item `attrib` is a flag-SET string** (`m`=monster, `d`=dead, `t`=takeable, `x`=should-not-be-targeted/loyal) — test membership (`attrib:find("x")`), never whole-string equality. Brittle exact matches leaked loyal NPCs + corpses into `denizensHere`.
- **Knight weapon spec: use `ataxia.vitals.knight == "X"`** (parsed unprefixed by `ataxia_Vitals_Update`), NOT positional `charstats[3]/[4] == "Spec: X"` (order isn't guaranteed: RW at `[3]`, Infernal at `[4]`). **`levilogin` gotcha:** it resets `ataxia.vitals = {}` and runs wield branches SYNCHRONOUSLY before the parser repopulates `knight` — seed it from live `charstats` first (login does an inline `^Spec: (.+)$` scan). Same trap for any parser-derived `ataxia.vitals.*` read inside `levilogin`.
- **GMCP consumers**: passive server-data handlers live in `misc_scripts/030_GMCP_Consumers.lua` (reload-safe kill-before-register). Register new ones there.

---

## Game Lines vs Optimistic State (learned the hard way)

The v4.7.165–169 legend-deck work and the live-log audit that followed it turned up the same
family of fault over and over: client-side belief running ahead of what the game had actually
said. Each entry below generalises a shipped fix; none of them is a style preference.

### A resource counter that defaults to FULL is not evidence
`ldm.initDeck` seeds every card it has never seen at its **max**, so a deck that has never
been `LDECK LIST`ed reports full charges for everything. The Mnemosyne card layer read
"Xylthus: 3" and drew into a wall, echoing "3 charge(s) left" on a card the game refused in
the same breath. It stayed hidden because the feed that would have corrected the count was
itself broken: `ldm.matchFullName` (`legend_deck/003_Legend_Deck_Functions.lua:579`) took
`fullName:match("^(%S+)")`, so `"Xylthus, the Outcast"` yielded the token `"Xylthus,"` —
with the comma — which matches no key, so `ldm.deck[card].charges` was never updated from
the game at all. Cards whose key is the first bare word (Maran, Matic, Covenant) worked,
which is exactly why nobody noticed.

**Rule:** treat the game's refusal line as ground truth and an optimistic local counter as a
hint. A counter whose unknown state is "full" must never be the sole gate on a spend — wire
the refusal line first and let it zero the counter (`ataxiaBasher_mnemLdeckRejected`,
`basher/010_Mnemosyne_Legend_Deck.lua:379`, off trigger
`legenddeck_cards/008_LDeck_No_Charges.lua`). Corollary: a key-resolution helper that
silently returns nil turns every downstream guard into a no-op, so unit-test it against the
punctuated names, not the easy ones.

### Stamp on the confirmation line — and a lapse is not a confirmation
v4.7.165 recorded the affliction a card plants at *build* time, in the same queued line as
the battlerage that cashes it in. When the draw failed the stamp was a lie and Etch spent 25
rage on a phantom stun — twice in one 90-second log, while the rotation was rage-starved.
The affliction is now recorded in `ataxiaBasher_mnemLdeckConfirm` (`basher/010:317`), fed by
the game's own draw lines, so the exploiting battlerage fires on the *following* round
against a denizen that really carries it.

v4.7.166 then re-opened the same hole from the other end: the pending-window lapse path
called Confirm, so an *unacknowledged* draw stamped the affliction anyway. A lapse means "we
do not know", which is not "it landed" — `ataxiaBasher_mnemLdeckLapse` (`basher/010:335`)
holds the card's interval and releases the replay, and stamps nothing.

**A warning beside a send-time stamp is not the fix (v4.7.595).** A boon claim was recorded, armed and reported when the command went out. v4.7.278 knew that a
refusal leaves a boon that we do not hold, and only warned, because the confirmation line was second-hand. The line then came 45 times in one day and nobody went
back, until a refused claim made "2 echoes" of one boon. When a guard says "until this line is confirmed", the first capture of the line is the task. The same
look at the live data showed the other half: an `(ECHO)` option was never matched by its plain name, 938 offers with 0 claims. A count of zero in a place that
must have some is a fault, and one query finds it.

**Rule:** never let an optimistic state stamp authorise a resource spend in the same round.
Confirmation, lapse and rejection are three different facts about the world and need three
different functions; sharing one is how the fix re-introduces the bug.

### Every owned timer-free rotation needs a fire line AND a refusal line
Runewarden Etch was the one ability in `RW_BR` (`basher/002_Class_Bashing.lua:3635`) with no
fire-line trigger, so its in-flight pick had nothing to release it: after the queued etch
actually fired, the next two rebuilds re-queued the *same* etch and the server rejected both
("You must wait a short time before you can use a battlerage ability again.") — two wasted
cycles back to back. `375_Runewarden_Etch_Landed.lua` captures the fire text and calls
`ataxiaBasher_rwConfirm("etch")`; the mirror is `329_Battlerage_Global_Cooldown.lua`, which
now clears the in-flight hold on **every** owned rotation, because a *rejected* battlerage
did not land and replaying the held pick is exactly wrong.

Better still, the game names the ability coming off cooldown outright — `You can use Collide
again.` and `Your Collide ability could be used again but you lack the necessary Rage.` (the
same event seen through an empty rage bar). Every owned rotation instead *guessed*, with a
send-side epoch stamp plus a hardcoded `cd`, which is wrong in both directions: too slow when
a boon or gear shortens the real cooldown, too fast when a stamped pick never executed. Those
lines are now consumed class-agnostically in `basher/011_Battlerage_Ready_Lines.lua`
(trigger `328`), verb captured from the line, unknown verbs ignored.

**Rule:** an ability holding an in-flight replay needs both a fire line to confirm it and a
refusal line to cancel it. With neither it burns cycles invisibly. Where the server emits a
ready or refusal line, prefer it to any client-side timer.

### Refusal lines are state data, not noise
Three were unhandled or handled destructively in a single log. `You cannot do that because
both of your arms must be whole and unbound.` (`344_Broken_Arms.lua`) fired an *unthrottled*
`diag` — and nothing in the package parses our own DIAGNOSE output, so the only effect was
six lines of console spam at the worst possible moment, three times in 0.8s. What the line is
actually worth is an authoritative "the queued round did not execute", so it now rolls back
every owned rotation's in-flight replay. `Both of your legs must be free and unhindered to do
that.` had no handler at all (`345_Broken_Legs_Block.lua`), and its expensive victim is not a
lost swing but **`leap`**: the swarm escape ladder moves with `stand;leap <dir>`, so a silent
refusal stalled the low-HP escape until the move timeout expired — the handler now rolls the
replay back *and* calls `M._disarmMove()` so the explorer re-decides on the next tick. `You
must be wielding both a sword and a shield to execute such an assault.` was the worst of the
three, because nothing re-wielded and so every subsequent round was refused forever; it is the
one where the rollback alone is not enough, and `377_Sword_And_Shield_Lost.lua` sends the
repair (`wield <sword>;wield shield;grip`, 5s debounce).

**Rule:** for each refusal line, ask two questions — what state does it prove, and who else
was waiting on that command? The answer is usually a rollback plus a wake-up for some other
machine, never a diagnostic dump.

### A convenience-widening match needs an explicit deny list from day one
`ataxiaBasher.ownDenizens` matches by case-insensitive substring, which is precisely what
lets the single keyword `falcon` cover "a razor-beaked falcon" and every variant. The same
widening silently shielded **"a slope-backed hyena"** — a real, killable denizen — behind the
`hyena` keyword seeded for the Infernal pet, and `ataxiaBasher_purgeOwnFromTargets` deleted
it from the learned target list across every area. `ataxiaBasher.notOwnDenizens` is the
escape hatch, checked **first** and winning over the pet keywords
(`basher/001_Bashing_Functions.lua:847`). Note how it was seeded: by **backfill**
(`002_Check_For_Any_Missing_Variables.lua:240`), not a fresh-install default, because
existing saves already carried the bare keyword and a default would have fixed nobody who
actually hit the bug. Narrowing the seed to `daemonic hyena` was rejected for the same
reason — it helps only new installs, and does nothing for the next collision.

**Rule:** any convenience-widening match — substring, prefix, fuzzy, first-word — ships with
an explicit deny list and a user command to extend it. The widening that serves the 95% is
exactly what makes the 5% fail invisibly. And when the bad state is already persisted in
users' saves, fix it with a backfill; a changed default reaches only new installs.

### An optimistic flag needs a third input: "this can never happen"
The Mnemosyne recovery hover keeps `S.flying` optimistically true until a flight line
confirms — a deliberate guard, because stupidity can eat a queued `fly`. Then a denizen
dragged us out of the air ("A tentacle shoots up from the ground, wraps itself around you,
and drags you back to earth.") and the confirmation never arrived, so the hover re-sent `fly`
every tick while the tentacle yanked us straight back down, holding us attack-**gated** at
crash HP with the swarm still on us until `RECOVER_MAX` expired — strictly worse than never
having flown. `S.onDraggedDown` (`mnemosyne/009_Swarm_Tactics.lua:2779`, trigger
`mnemosyne/050_Dragged_From_Sky.lua`) latches `S.grounded`, which `S._canFly` (`009:1688`)
honours alongside `mnemDeluge`, so both the escape ladder's outdoor branch and the fly-kite
fall through to the grounded route.

**Rule:** a flag cleared only by its confirmation line has two inputs (confirm, time-out) and
needs three — the line that says the thing can *never* happen. Scope that third input to the
right lifetime: `grounded` is per-ripple (`S.onRipple` clears it, `009:2895`) because the
denizen that dragged us lives on this ripple, and the next ripple is a different room set.

### Prefer the game's own fire text to an affliction-name lookup
`Your <limb> breaks with a loud crack.` had no handler anywhere — ~25 of them in 90 seconds
of one live log. `ataxia_brokenLimbFound` (`self_limb_tracking/002_Track_The_Damage.lua:353`)
only branches on the `damaged*`/`mangled*` affliction families, so a level-1 break never reset
the accumulator: damage kept climbing past the real break, `ataxia_selfHitsToBreak` pinned at
0, the threshold latched `critical` forever, and every one-shot reaction latch stayed set.
Trigger `038_Limb_Broken_L1.lua` uses the game's own words, which name the limb **and** the
side, and needs no GMCP key, no SSC affliction name and no telemetry.

**Rule:** when the game names the thing directly, capture its fire text rather than inferring
the state from an affliction-name lookup. It sidesteps the whole `crippled*` vs `broken*` vs
`damaged*` naming question instead of picking a side in it.

---

### A flag set by a REFUSAL line needs a failsafe (v4.7.219)

`ataxia.afflictions.stun` gated the whole basher. Two of its three setter patterns were
mob-specific, so the real setter was the refusal line ("You are too stunned...") -- which fires
for ANY stun source, because it only appears when we tried to act. Exactly ONE line cleared it,
with no timeout. Miss that line (different wording, split line, lost packet) and the basher was
blocked until the next stun happened to print it. That is a STALL, and from the keyboard it is
indistinguishable from lag.

**Rule:** when a client-side gate is set by a line whose sources you cannot enumerate, and
cleared by exactly one line, give it a self-expiring timer sized to the game mechanic. Worst
case becomes N seconds instead of forever. Have the failsafe do the same follow-up work the
real clear does -- if the line never came, nothing else is going to.

**Corollary: a throttle armed before a blocking state outlives it.** `ataxiaBasher_atk` (the
0.3s re-queue window) was armed by the last dispatch before the stun latched, and its clearing
timer ran through the stun while nothing consumed it -- so the first dispatch after the stun
could serve out a window armed for an unrelated reason. Clear throttles when LEAVING a blocking
state, and kill their timers too, or a stale timer fires later and clobbers a fresh one.

### Changing a config DEFAULT needs a one-shot migration (v4.7.218)

`_cfg()` WRITES its defaults into the saved settings table, and `ataxia` is serialized
wholesale -- so the old default is already stored literally in every config and changing the
`or 40` to `or 35` changes nothing at all.

Migrate behind a **persisted one-shot marker**:

```lua
if not s.panicAt35 then
  s.panicAt35 = true
  if s.panicAt == 40 then s.panicAt = 35 end
end
```

An UNCONDITIONAL rewrite is wrong whenever the key is user-settable (`mnem swarm panic <n>`):
`_cfg()` runs on every tick, so the old value becomes permanently untypeable -- dragged back
seconds after the user sets it. (The `recoverAt == 75` precedent had no marker only because
that default was short-lived and never typeable.)

**Run it where the value is READ, never at script load (2026-12-07).** A script's top level runs at
the start of Mudlet, BEFORE `sysLoadEvent` merges the save (`001_Save_Load_Settings.lua`, deepMerge
`dst[k] = v`). A migration there spends its marker on the install default, and then the merge brings
the saved old value back, with the marker spent. The vulture talon's 180 -> 300 did that on the branch
(the maintainer's profile still held 180); it now runs in `ataxia_vultureTalonReady`, the one reader.
A test loads the script FIRST, then merges the save, then reads (`test_card_faults_2026_12_07.lua`).

### Read the API schema; do not infer field names from prose (v4.7.220)

Told that "race and class are now optional arguments for the boons_offered endpoint", the
natural guess is that they join `BoonInfo` alongside `name`/`rarity`. They do not -- they are
**top-level on `BoonsOfferedRequest`**, next to `token` and `offered`. `curl`
`http://104.128.56.238:8000/openapi.json` settles it in one call; guessing produces a request
that posts happily and drops the fields.

**And when you send data for someone else to query, decide normalisation deliberately.**
Normalise where a known distortion would fragment the results ("Earth Lord"/"Earth Lady" are
one class and would halve every per-class count). Do NOT normalise against a vocabulary you
cannot verify -- that corrupts data more quietly than leaving it raw. OMIT missing values
rather than sending `"unknown"`, which becomes its own cohort in the queries.

### Anything queued that is NOT an attack must hold the dispatcher (v4.7.232 / v4.7.235)

Every attack sends `queue addclearfull`, which clears the **full** server queue. So any
multi-command setup we queue -- an escape move, tree + shield, an instrument swap -- races the
attack dispatcher and loses. This has now caused two deaths and one silently-broken feature:

* the Bard compose (`remove lyre;wield lyre;compose`) had the lyre pulled back out by the next
  attack re-wielding the shield, and the echo still claimed success;
* `_beginEscape`'s indoor pull queued `stand;<jump> <dir>` with no hold, and a Seasone log shows
  **three complete attack rounds** between the disengage and `pull move lost`.

The fix is always the same shape: one queued line for ordering, plus a bounded hold on
`ataxiaBasher_attack` (gate it THERE, not only in `tryAttack` -- several triggers call
`attack()` directly). **When a queued action "mysteriously" does not happen, check this first.**
When the guarded entry must survive PvP offences too, gate the send wrapper (`misc_scripts/031`),
the one place every line passes: v4.7.524's prone shield (a `freestand` shield + `queue prepend
eqbal stand`) was deleted by the next press of any class, and `ataxia_proneShieldFilter` now drops
rounds that clear those queues until the shield forms or 9 s pass (`queue addclear freestand|eqbal`
clears them as surely as `addclearfull`).
The basher's own DIAGNOSE had the same fault (2026-12-04): a 3 s re-send timer and no hold, so the next
round deleted it while it waited for equilibrium, no answer came, the hidden count never fell, and it was
picked 294 times in one day. A re-send timer is not a hold: `ataxiaBasher_diagnoseWaiting` (basher/001) holds
the round until the answer (.claude/projects/basher/README.md, "The bashing DIAGNOSE").

### "Nothing followed" is not "we are ready" (v4.7.242)

A decision that reads one fact and acts on a different one. `_beginReenter` went back into the
boss room because the follower trickle had stopped -- at 28% HP, still locked. Zero followers
means the retreat *worked*, which it took as permission to undo it.

Before acting on a signal, ask what it actually measures. If the action needs a readiness
condition, gate on the readiness condition -- and prefer REUSING an existing gate (the recovery
hover's `recoverAt`% + affliction-free) over inventing a second opinion that will drift.

### A retry window must outlast the action it guards (v4.7.234)

The tumble-retry shipped with a 2s window against an action that takes **4.0s** -- it would have
re-sent a tumble that was working. Time the action from a log before choosing the number; a
safety net with a shorter fuse than the thing it protects is a second bug. And prefer the game's
own completion line to inferring completion from state.

### A fixed delay is a guess about a fast PC: wait for the client's event, and test in the real client (v4.7.582)
`sysupdate` judged its install 6 seconds after the uninstall. The mock of Mudlet has no such duration, so each test passed. In a real Mudlet the event came, in a good run, 0.3 s
before the judgement, and 3 of 4 runs printed "did NOT complete" after a good update. `tools/mudlet_install_test.py` starts a real, separate Mudlet; use it (or copy its way) for
whatever depends on the order or the duration of Mudlet's own work: an install, a profile save, a load.

### Read the answer of a client call: a dropped return value is a silent failure (v4.7.639)
`sysupdate` called `installPackage` from a string timer and dropped its answer. Mudlet gives a script's install failure only as `nil, reason` (no console
line), and refuses an install while a profile save has not ended. On Mike's 10 MB profile the update uninstalled the package, installed nothing and named
no reason (2026-12-08); which refusal it was is not known, because the answer was gone. The real-client test passed, because its small profile saves at once.
Keep each answer of `installPackage`, `uninstallPackage` and `saveProfile`, retry a refusal that names a "profile save" (a few tries: each one can hold the
screen for 1 s), and show any other reason to the player.

### When a corpus exists, audit against it (v4.7.240)

Five consecutive releases each fixed a boon-parsing gap found when an offer screen happened to
show an unanticipated shape. Running the REAL parser over all 294 boons in the community
catalogue found everything remaining **in one pass**: one under-read grant, three missing
affliction names. Do not wait for the next live example when the whole corpus is fetchable.

### Test the RELATIONSHIP between two pattern sets, not just each one (v4.7.228)

The gear crit-DoT bug lived in the gap between the summariser and the scorer: the audit table
showed the effect, so it looked handled, while the ranker read it as worthless -- and
`gearaudit scrap` destroys what ranks low. Neither pattern set was individually wrong.
The invariant *"any effect the summariser labels must also produce a non-zero score"* catches
the whole class; per-pattern tests cannot.

### Assert what should be ABSENT, not only what should be present

Three times this project has had a test pass on half an answer: a boon reported as a grant while
its cost was silently dropped; a partly-blocked boon reported as "free"; an attack gate with no
coverage at all because the test only checked the flag. **Break the code back after writing a
test** -- if nothing fails, the test is decoration.

## A long action needs a LOCK, not just a retry (v4.7.243)

A tumble takes ~4 seconds and any other movement inside that window cancels it. Five separate
code paths in one module could send one, and the prompt-driven `S.onVitals` did so routinely --
each path individually correct, the combination lethal. When an action spans time and a second
action of the same KIND aborts it, a retry window is not enough: serialise it. Read the state
that already exists (`ataxiaTemp.tumbleDir` was already armed and released by real triggers)
rather than inventing a second lifecycle to keep in sync.

And decide explicitly what is NOT covered: `_maybeTincture` sits outside the lock because
healing is not movement, and mid-tumble at crash HP is when it is worth most.

## A "protect this queued command" flag is not a "we are leaving" flag (v4.7.243)

Three ad-hoc holds existed (`swarmHold` 8s, `bardComposeHold` 3s, `phialHold` 4s), each armed
where someone remembered to and each meaning "do not wipe my one queued line". Two escape paths
armed nothing at all. The general answer is ONE flag with a real lifecycle: armed at the choke
point every instance passes through, cleared by the EVIDENCE the situation ended (the room
number changing), plus a hard cap so it can never wedge.

Watch the arming point, though: escape mode arms at `_onPullSent`, not `_beginPull`, because a
pull's escape RIDES the next attack. Gating attacks at arm time would have starved the very
swing carrying the step-out -- a correct-looking guard that disables the feature it protects.

## A retry must re-send the ACTUAL command, not the generic one (v4.7.243)

The ice-slip recovery re-sent movement via `_exploreMove`, which emits a bare `stand;<dir>`
walk. For a sweep step that is right; for a tactical retreat it silently discarded the
`leap`/`backflip` the move was -- and a walk into our own icewall fails without saying so. The
recovery path must go back to whoever OWNS the action, not re-derive it from the direction.

Budgets need the same treatment: `MAX_ICE_SLIPS = 15` is fine for an idle sweep and is thirteen
seconds of standing still under fire. The same constant serving both contexts is a bug.

## An alarm evaluated inside the thing it guards cannot fire (v4.7.243)

`ataxiaBasher_isDamageRateExtreme` lived inside `ataxiaBasher_attack`, below the holds -- so it
went quiet precisely when an escape was in flight, which is when "is this killing us faster than
we can leave?" matters. Emergency checks belong on an unconditional feed (`gmcp.Char.Vitals`
runs every prompt and reads no holds).

Two more general points from the same rewrite. **A metric computed from a NET figure is not
measuring what its name says**: net HP delta made healing subtract from incoming damage, so the
harder we cured the safer we looked. **An absolute threshold does not survive a changing pool**:
`maxhp * 0.6` in 5s was reachable at 5,000 HP and unreachable at 18,700. Prefer a projection
(time-to-death) whose units mean the same thing at every scale.

## When a source can lie, check the invariant it cannot violate (v4.7.249-251)

Dementia feeds the Mnemosyne map a fake room name, a fake room NUMBER, fake NPCs and fake
exits, all through the same gmcp channel as the truth. There is no field to test for "is this
real". But every ripple is a 4x4, so an exit that would make the layout 5 wide is provably not
an exit of this ripple; and our own movement is something the game cannot fake, so position
dead-reckoned from the directions WE sent is a key nothing can forge.

Three things made it work rather than merely sound clever:
1. **Reject only what is PROVABLE.** Unplaced room, unknown room, non-planar direction, box
   still smaller than the grid -- all pass. A check that rejects on ignorance makes a
   half-mapped ripple refuse its own real exits, which is worse than the bug.
2. **Apply it where the lie ENTERS the model.** Bounding `relayout`'s BFS keeps the fake link
   out of the coordinates entirely; filtering only the navigation choice would have left the
   map corrupt but the sweep polite.
3. **Swap the KEY, do not build a parallel model.** Everything downstream already treated the
   room key as opaque, so dead reckoning cost one function instead of a second navigation layer.

Corollary: the 4x4 was hardcoded in the RENDERER and nowhere else. **A constant that describes
the DOMAIN belongs where decisions are made, not only where pixels are drawn.**

## "Is this the event I am waiting for?" needs a token, not a predicate (v4.7.251)

Two successive releases got the arrival test wrong the same way. "The room number changed" is
useless when the number is re-invented; "any room event while a move is in flight" is useless
when several events land inside one move's window. Both are predicates over current state, and
both fire every time.

The fix is a token that gets SPENT: armed when the move is sent, consumed by the first event
after it. Still armed = not yet credited = this is the one.

Watch for the second-order damage too. Ending the move early was visible (a move loop); the
same events silently advancing the dead reckoning left the map confidently wrong, which is
worse than blank. **When a bug makes something fire N times, check what else that path
increments.**

## A falsy guard carries a REASON -- do not let the fall-through flatten it (v4.7.252)

```lua
local dir = (not S.moveLocked()) and (spent < budget) and mnemRollHide and S._panicDir()
if dir then ... end
-- fall through: "nowhere to go -- hand back and fight"
```

Four conditions collapse into one falsy value and the else-branch gives them all one meaning.
But "a tumble is already in flight" means WAIT while "no route" means GIVE UP -- opposite
actions. The recovery was abandoned and the basher released mid-escape.

When several conditions are `and`-ed into one value and the else-branch does something
irreversible, check whether every one of them really implies that branch. If any means "not
yet" rather than "never", it needs its own early return.

## A burst is not a rate, and an unreadable alarm is not an alarm (v4.7.253)

A damage watchdog divided its window total by the span between oldest and newest sample,
clamped to a MINIMUM of 1s so a young fight would not read low. Blows landing together were
then reported at several times the sustained rate, and the alarm fired at 83% health on every
prompt. **When converting a sum to a rate, the divisor must be a real measurement window, not
the incidental spacing of the samples** -- clamp it UP, which damps a burst while leaving
genuinely sustained damage untouched.

Its echo sat above the action's cooldown, so it printed whenever the condition held rather than
when we acted -- dozens of identical lines burying everything else in the log. **Put the
notification behind the same gate as the action it announces.**

## An affliction whose cost is a DRAIN should not gate WAITING (v4.7.252)

`_afflicted()` gates the Mnemosyne recovery: do not go back in until healed and clean. It
treated manaleech like any other affliction, so a hover with manaleech up could never pass and
always ran to its 60s cap -- while manaleech drained the whole time.

The direction of the cost is the test: blindness or a broken limb is a state that WAITING
fixes; a leech is a state that waiting PAYS FOR. Only the first belongs in a gate whose action
is "stand still longer".

## Assuming a setup command worked is how you corrupt user data (v4.7.247)

`curingset new X` -> `curingset switch X` -> 55 `curing priority` writes, on timers, with no
check between them. At the account's set cap the first two fail and the writes land in whatever
set was already active -- the user's real PvP priorities -- and the installer reported success.

1. **Verify the precondition before the irreversible part**, and re-read to confirm a `create`
   actually took.
2. **Unknown is a third answer.** "Could not read the list" must not collapse into "does not
   exist" (-> create) or "exists" (-> write).
3. **Success flags must mean what they say.** `installed = true` meant "we ran the installer",
   not "the profile exists", so the status screen lied for as long as it was wrong.

Corollary: a command sent with `send(cmd, false)` is invisible, so its rejection is invisible
too. If you silence a command, you owe the user an explicit report of what happened.

## A guard that evaporates on missing config fails in the wrong direction (v4.7.255)

```lua
local esc = s and s.swarm and tonumber(s.swarm.escapeAt)
if esc and hp and hp <= esc then return "too hurt" end   -- no esc -> NO GUARD
```

The "do not chase a fleeing boss at low HP" check silently disappeared when the config lacked
the key, so on a fresh profile it would chase at crash HP. Defaulting the threshold (`or 35`)
rather than conditioning on its existence keeps the guard present always.

When a guard reads a tunable, ask what happens when the tunable is absent. If the answer is
"the guard does not run", default the value instead of guarding on it.

## Mark the EDGE, not the node, when the node id may be unknown (v4.7.256)

A room was recorded as lethal by its room id. Useless from the room next door: the exit table
carries a destination id only for neighbours the server already knows, so for an unvisited
neighbour there is nothing to compare against and the guard silently passed. What we DO know at
the moment of harm is which room we came from and which direction we walked -- an edge
`(fromRoom, dir)` needs no id from anyone.

Two corollaries that cost a death between them:
- **Fix every consumer, not the one you were looking at.** The first pass filtered the
  unexplored-exit chooser; the PATHFINDER, the escape ladder and the panic tumble all still
  routed in. Grep for every place that picks a destination.
  The same fault came back for walls (v4.7.605): `explore.failed` was read by the room's own pick
  only, and `MAP.pathKnown` rebuilt the refused exit from a neighbour's opposite exit, so the
  explorer sent one wall without end. A comment said the mark "self-corrects"; no code read it.
  A claim that a loop ends needs a test that runs the loop twice. And route around only what the
  SERVER refused: the first fix also blocked routes on move-timeout marks, which can stand on a
  real exit; the deep review showed one timeout on a walked edge cutting off part of the grid.
  The root was the inference itself (v4.7.606): a neighbour's report may say where a door leads, but
  only the room's own exit list says which doors exist. And a loop guard that stops and asks the
  player to move by hand is not a fix: read the room again (`ql`) and leave by a real door.
- **A "first step only" check is enough for a re-decided walk.** Each arrival re-plans, so
  refusing to ENTER a hazard is equivalent to refusing to traverse it, and far cheaper than
  filtering whole paths.

Guard the recording too: `explore.fromRoom` is current only after a sweep step. After a tumble
or a chase it is stale, and an edge recorded out of a non-adjacent room refuses a good exit
forever.

## pairs-order roulette hides bugs from your tests (v4.7.254, again v4.7.256)

Two "return the first acceptable X" scans iterated `pairs`. Deliberate breaks of the guards
inside them left the suite GREEN, because which candidate came out first was chance and the
tests happened to get the answer they wanted. Sorting fixed the tests *and* the behaviour: an
unordered choice means the same room picks a different door on different runs, unreproducible
exactly when the log most needs to be readable.

**If a function returns "the first acceptable X" out of an unordered container, sort it.** And
when writing the test, make the WRONG candidate sort first -- otherwise the assertion passes
whether or not the guard exists.

## A counter that only goes UP is a latch with extra steps (v4.7.257)

`ataxia.afflictions.unknown` counts hidden afflictions; nothing decrements it, and a recovery
gate reads `> 0` as "we are afflicted". Under a boon that reveals hidden afflictions every
increment is a phantom, ~20 banked, and the gate was wedged shut for the rest of the run.

- **Refuse bad input at the SOURCE, not at each reader.** Filtering it in the recovery gate, the
  prompt and the diagnose trigger separately would have been three chances to miss one.
- **When a flag can be set LATE** (claimed mid-run, re-latched after a reload), stopping new bad
  data is not enough -- clear what already accumulated, in the flag-setting path too.

## Two test-hygiene faults worth naming (v4.7.257)

**An errored test never reaches its own cleanup.** A deliberate break hit an unmocked API,
threw, skipped `restore()`, and leaked an overridden `send` into every later file: 15 unrelated
failures from one real one. Stub the APIs the path under test touches, and restore defensively
at the START of each test as well as the end.

**Assert on the observable the function actually produces.** `gotUnknownAff` does not increment
its counter -- it ARMS a line trigger that increments later, so asserting on the counter passed
whether or not the guard existed (nil in both worlds at that moment). Count the ARM instead. If
a test cannot distinguish the two worlds, it is not testing the change.

## `queue addclearfull` decides between a HOLD and a REPLAY (v4.7.267)

Every assembled round sends `queue addclearfull ...`, which **wipes the entire server-side queue**.
So the two obvious ways to stop a command being sent twice are not equivalent:

* a **HOLD** ("do not emit this again for N seconds") lets the next rebuild DELETE the queued command
  while the hold prevents re-adding it -- the ability announces and never fires;
* a **REPLAY** (re-emit the same command **byte-for-byte** until a fire line releases it) survives the
  rebuild loop, which is why every owned battlerage rotation is built that way.

Byte-stability is part of the contract: a command that differs between rebuilds is a new queue entry,
not a replay. And **an INSTANT ability in a re-queued round executes on every re-queue** -- there is no
balance for it to wait on -- so for those, only the game's own refusal line can stop a respam. A
send-time flag cannot: `shin augment` was observed refused **five times in 0.45s** behind one.

**READ THAT NARROWLY -- IT IS ABOUT THE QUEUED ROUND, NOT ABOUT SEND-TIME FLAGS (v4.7.315/316).**
The reason a send-time flag could not save `shin augment` is that the command lived INSIDE a round
rebuilt by `queue addclearfull` roughly three times a second: the flag was set once, and the
SERVER re-executed the balanceless command on every rebuild regardless of what the client believed.
The flag was never consulted again. A command sent DIRECTLY, once per prompt, is the opposite case
-- there is no round re-executing it, so a send-time stamp is consulted before every send and does
hold. Monk/Blademaster `DEAF` went out **six times in 0.15s** for one trance precisely because its
only guard was fed by the game's ATTEMPT ECHO, which cannot close until the command has made the
round trip; a send-time stamp fixed it (`deffing/007_Sense_Keepers.lua`). So: **inside a re-queued
round, listen for the game's line; outside one, stamp at send.** Getting this backwards costs you
either a respam or a feature that never fires. (The game's line is still worth capturing where it
exists -- v4.7.271 -- but as the thing that RELEASES a hold, not as the thing that creates it.)

## The game's word outranks our bookkeeping -- and the poll outranks nothing (v4.7.266-271)

Wherever the game states its own state, that line is the authority and anything we derive is the
fallback: the augment refusal over a send-time flag, `You have already distorted time in this
location.` over a room-keyed guard (which dementia renumbers anyway), the legend deck's rejection over
`ldm`'s charge count, `You may augment yourself with shin energy once again.` over a computed cooldown.

Two constraints on doing that:

1. **Never DELETE the derived value -- demote it.** A flag cleared only by a confirmation is a
   livelock the moment the confirmation cannot arrive. Keep the derivation as a backstop and let
   whichever arrives first win.
2. **Where a LINE and a POLL cover the same edge, the poll can UNDO the line.** GMCP still reported
   `bodyaugment` for a prompt after the dissipate line, and the poll read that trailing state as a
   fresh cover starting -- a near-zero sample overwriting the real cooldown. Any line+poll pair needs
   a grace on the poll, sized so it provably cannot hide a real event.

## A script switched off does not switch off its callers (v4.7.261)

`isActive: 'no'` on a script leaves every trigger that calls into it LIVE, calling a nil global once
per matching line -- and where the pattern is `^.*$`, that is every line of game output. **108 such
call sites existed across four superseded scripts.** Every gate was blind by construction: the syntax
check passes (the code is valid, the callee merely does not exist), tests never load triggers, and the
build ships disabled scripts happily. (Since 2026-12-03 we know that Mudlet also RUNS them: "A switched-off script still runs".
Why `SLC_blocked` was nil that day is not known. The rule stays: live code must not need a script that is meant to be dead.)

`tools/check_orphans.py` now fails CI on it. The fix has **two shapes and choosing is the point**: a
trigger that does nothing but call dead code is disabled to match its script; a trigger that does live
work and merely contains one dead call has that CALL guarded (`if NAME then NAME(...) end`) -- 27 of 62
were the second kind, and disabling those would have taken real logic with them.

Sibling case the checker cannot see (v4.7.264): five always-active triggers INDEXED a global (`zgui`)
defined by a group's inline script, so the whole family throws whenever that group is off. The checker
finds *calls* to globals defined by inactive *scripts*, not *indexes* of tables defined in group
scripts.

## A switched-off script still runs (v4.7.590, gate v4.7.591)

**Mudlet reads `isActive` of a script only for the TOP item of a package.** Below it, `isActive: 'no'` stops the script's event
handlers (`TScript::callEventHandler`) and not its code: `TScript::compileAll` runs each child, at the install and at each
start of Mudlet. Read in the source (`TScript.cpp` of 4.20.1 and 5.1.1, `ScriptUnit.cpp` of 5.1.2); seen in 5.1.1, in an empty profile and in the maintainer's
client (2026-12-03: `debug.getinfo(levishikudodispatch, "S").source` is `Script: CC_Shikudo_Offense_ALL`). Until then this
repository said "a disabled script ships, it just never runs". (An alias, a trigger, a timer or a key that is off does not run.)

- **The later definition wins, switched off or not.** `shikudo/008_CC_Shikudo_Offense_ALL` was off, loaded after 006 and 007, and
  replaced 28 of their functions. So the Shikudo dispatch of 006, rebuilt and tested in v4.7.420, never ran in a fight.
  The tests load 006 without 008, so they were green.
- **To retire a script, delete it** (git keeps it; the maintainer's rule of 2026-12-03). `tools/check_load.py` fails on a
  switched-off script. A function of a dead script also makes a guard true: `if NAME then NAME() end` calls it. The same holds for
  an alias whose engine is gone: delete it, do not guard it.
- **To see which script a function comes from:** `debug.getinfo(NAME, "S").source` through the Mudlet MCP.

## One function, one script (v4.7.591)

**A second definition of a global function replaces the first, in silence, and both scripts are switched on.** The whole package
shares one Lua state, so it is the load order that chooses. After the Shikudo case we looked for every other one (the gate is
`tools/check_load.py`). Two of them were live faults, and a test of either file alone was green:

- **`ataxiaBasher_bardBackBonus`.** basher/001 used it as "is the doubled back bonus on?" (true or false). v4.7.562 wrote a new
  function with that name in basher/002, which gives the SIZE of the bonus. A number is true in Lua, so the bard never used charm
  or trill again.
- **The charge count of the Legend Deck.** The old table script loaded last, so its reset replaced the reset of the deck manager and
  wrote a fixed list of counts at each login.

Before you name a global function, `git grep` the name. The gate names the script that loses and the function. A test that loads
one file cannot see this: load both, in the order of the package.

## Nine scripts stopped at load, and no one saw it (v4.7.590)

Mudlet runs each script once, from top to bottom. An error skips the REST of it and the other scripts go on, so the package
looks healthy. Nine scripts read something at their top level that was not there yet, and each did so at every start:

- a table that a LATER script or group makes (`zgui`, `ataxiaNDB`, `blademaster`, `ataxia.chat`), or a later function (`shecho`);
- a value of the login (`tAffs`), or GMCP data (`gmcp.Char.Vitals`).

What it cost: no room items window; `apopentagram()` always false, so the Apostate never replaced a wrong daemon; no channel on the
command lines of the chat tabs; no highlight for a player that the database learned after the login. Five values of the Global
script cost nothing, because the login sets them too.

**An update inside a session hides all of it**, because the tables of the old copy are still there: the functions exist until the
next start of Mudlet. So a check in the live client just after an update proves nothing about a normal start.

**Such a fix also switches code on that never ran.** The pentagram check made a branch of the Apostate live, and that branch was wrong
in two ways: no daemon in sight counted as a wrong one, and the aliases `fie`, `mare` and `dae` set a global that it does not read.
So read each user of what exists now.

Make what you read first (`X = X or {}`), or put the code into a function that runs when the thing is there. The gate is
`tools/check_load.py`; in a real client, the second value of `installPackage` holds each error of the load.

**A handler id in a saved table is a number of another handler after a restart.** For a function NAME as a string,
`registerAnonymousEventHandler` returns the handler that it has, so nothing needs the id or the kill.

## A save in a row trigger freezes the client (v4.7.596)

`ataxia_saveSettings` writes every file of the profile, and Mudlet does nothing else until it returns. The maintainer, 2026-12-03:
"aconfig artefact scan froze mudlet". The row trigger of that list called it 75 times. The comment beside the call said why: the list has no
end marker, so "saved with every row". In November, when it was written, a save was short. The run history grew, and nobody measured it again.

**No end marker does not mean a save for each row.** Each row kills the timer and starts it again, and the timer saves (`misc_scripts/033`).
Memory gets the row at once, so a reader waits for nothing. The sister was found by its comment: `misc_scripts/031` (traits) had the same words.

**A freeze with a busy processor is not always an endless loop.** Look at the write times of the profile files before you stop Mudlet: they moved during
the freeze, so it was work that ends. A client that is stopped in the middle of a save leaves a cut file.

**Size the store, not only the call.** The save was long because a table that has its own file also sits under `ataxia`
(`.claude/projects/persistence/README.md`, "A BIG TABLE UNDER").

## A prefix event is not the event you registered for (v4.7.263)

`gmcp.Room` fires for `Room.Players`, `Room.AddPlayer`, `Room.RemovePlayer` and `Room.WrongDir` too.
Acting on all of them off a stale `Room.Info` meant another player walking in rebuilt our exits, and
`Room.WrongDir` **credited a movement step for a move the server had just refused**. Register on the
specific event (`gmcp.Room.Info`).

**The obvious guard is a trap:** `if not gmcp.Room.Info then return end` tests whether the TABLE
EXISTS, not which event fired -- and that table persists after the first room push, so it is dead code
from the second room onward.

## Zero is an answer; silence is not (v4.7.263)

`There are no obvious exits.` was unparsed, so an empty exit table meant both "none" and "not told"
and the explorer re-asked forever. Two rules came out of it:

* **An empty push is silence, not a denial.** Rebuilding state from a payload that arrives empty
  erases what a better source just supplied -- including the answer to our own question, which is how
  a boon-screen `ql` storm became self-sustaining.
* **Record the told-zero, but keep it INERT.** "No *obvious* exits" is not "no exits" (the holding
  room prints it and still has the `down` we descend by), so the fact stops the asking and nothing
  else reads it.

Corollary from the same version: **capping a loop whose engine still runs is not a fix.** The cap
hides the symptom and the wipe/re-ask cycle continues.

## A pause is three questions, not one (v4.7.263)

`pausedAtBoon` was consulted in 2 of the 8 paths that could still act. Classify every site:
**INITIATION** (start a sweep, a pull, a chase) suspends; **COMPLETION** (a move already in flight
landing, failing, retrying) never does, or you strand the in-flight state; **SELF-PRESERVATION**
(escape, panic, healing, forced disengage) never does. Two traps: the shared `_enabled()` predicate
gates self-preservation *and* initiation together, so guarding it kills the escape ladder; and the
gate's PLACEMENT matters -- above the state-machine delegation it froze the recovery loop, which
self-ticks through the same scheduler.

## A one-spender rule enforced by POSITION breaks when the positions move (v4.7.269)

Blademaster's shin economy allowed one spender per round, and the mechanism was that `shin augment`
happened to be written first: it had no `shinSpent` check (nothing could precede it) and it wrote
`command = "shin augment "..` -- an ASSIGNMENT, destroying whatever was already in the buffer. Both
were correct-by-accident. Inserting SHIN PHOENIX above it broke both at once: the phoenix was built,
then silently overwritten, and the round went out with the augment alone.

**When a rule is implemented as an ordering, adding to the order is a breaking change.** The two tells
are a guard the first element does not need, and an assignment where every later element appends.

## An intent is not a fact, and a witness beats both (v4.7.262)

The explorer recorded the move it **ARMED** and nothing corrected it on arrival, so any unarmed room
change -- a tumble, a drag, a forced move, an escape -- left it naming a room we were not next to, and
the next hazard tick condemned an edge out of THAT room permanently. The map already resolved the
truly-traversed direction for every arrival however caused, and proved adjacency by writing the edge;
it simply never published it. **Read the value the EVENT wrote, not the one the REQUEST wrote** -- and
have the resolver return a REASON when it cannot corroborate, rather than a bare falsy.

## Measure it rather than argue about it (v4.7.270)

When an ability's numbers are not in its AB text and a stated mechanic does not fit the logs, the
answer is a probe, not a better estimate. `basher/009` (rage threshold) and `basher/012` (augment
duration) both accumulate live samples on the SAVED namespace, because a curve needs collecting across
sessions. Two things that made it cheap: **some questions do not need the curve at all** (a cooldown
stated as "equal to the duration" is directly observable), and **capture the EDGES** -- timing from
the send was 4s early, timing from the first prompt that noticed the defence was up to a prompt late.

## Test-hygiene faults, all four found live (v4.7.268-271)

* **A test file that never loads its subject** tests whatever leaked in from the file before it.
* **A file-scope redefinition of a helper** (`dsSetAff`) silently replaces it for every later test.
* **`X = nil` inside a test** deletes the global for the rest of the run -- restore in scope instead.
* **A failing expectation THROWS, skipping the teardown below it** -- so a leaked boon flag turns one
  real failure into three, in a different file. Collect results, reset state, *then* assert.

And a rule about break-backs themselves: **one gate can mask another.** Five deliberate breaks this
session passed on the first attempt because a second guard (a shared cooldown, an earlier `shinSpent`,
a guard living inside a trigger where a unit test cannot see it) already prevented the failure. If a
break passes, find out which gate saved it before believing the code is covered -- and if a change is
genuinely unpinnable, record it as such rather than writing a test that would not fail.

## Before declaring a game line "uncaptured", grep the docs (v4.7.271)

v4.7.270 told the user the augment cooldown-recovery line was uncaptured. It had been in
`.claude/classes/blademaster.md` since 2026-07-26, with a timing beside it, read by no trigger. Third
instance of this shape: `ataxiaTemp.realExits` was captured from v4.7.75 and read by nothing until
v4.7.260; an arc fire-line "next step" sat unwired for versions. **Dead output is indistinguishable
from a missing feature.** Grep `.claude/classes/` and the trigger tree for the wording first -- and
when capturing a line nothing consumes yet, say so where it is written down.

## One example is not a sample -- generalise on the AXIS, not the instance (v4.7.272)

v4.7.255 reasoned correctly that enumerating a denizen's exit VERBS ("strolls out to", "prowls out
to") gives a trigger that works for one boss and misses the next, so it matched the fragment they
share and enumerated the DIRECTIONS instead. Then it took `out to the <direction>` from the single
boss it had seen. The next boss used a different **syntactic frame** -- `departs <direction>` -- and
the trigger designed to survive new wordings did not survive the first one after it.

The lesson is not "be more general". It is that **choosing an invariant from one observation gives you
the shape of a rule with the content of an example.** When you catch yourself writing "this is the
part they all share", say out loud how many you have seen. One means you have a hypothesis.

Corollary, the v4.7.262 rule again: **widening a parser obliges you to say what it must still
refuse** -- and sometimes the honest answer is "nothing new", which still has to be reasoned to rather
than assumed. Here the departure line's NAME looked like a free tightening, until the asymmetry
surfaced: one boss's departure names him, the other's says only "a satyri bard". So the name can only
STRENGTHEN identity, never veto it. Implemented as a veto to check, it failed four tests including the
case the feature was originally built for.

## A test that re-implements a trigger's pattern cannot catch a revert of it (v4.7.272)

Triggers hold perl regexes; the Lua suite cannot execute one, so grammar tests re-implement the
pattern with Lua patterns. That tests the GRAMMAR and pins nothing about the trigger -- the same blind
spot as v4.7.260's guard-inside-a-trigger, which cost a live bug. Where a trigger's pattern IS the
fix, have a test read the file and assert the pattern still contains what matters.

## A write to the wrong key is indistinguishable from one that works (v4.7.276)

Achaea changed `CURING PRIORITY` so a bare `<aff> <n>` sets a BASE that answers any stack count with
no entry of its own. Our table already carried an explicit entry at every level of every stacking
affliction, which meant the bare entries were **unreachable** -- and so was every runtime write that
targeted one. The Damnation defence had been raising `curing priority burning 1` for its entire
existence and had never once taken effect.

Nothing in the package parses a rejected or ineffective `curing priority`: no error, no echo, and
trigger 719 simply never confirms. So the failure had no symptom at all.

Three rules fell out, and they generalise past curing:

- **Never write a bare name to escalate a thing that has levels.** The bare value is the fallback;
  the levels beat it. Write the level.
- **Only escalate a level that has a static entry**, so the restore has an exact value to put back.
  A fallback that *computes* the restore value can mint an entry the design does not want.
- **Put the escalation in the STATIC table, not only in the dynamic swap.** The swap here ran only
  once the target's class was known, so a missed class read cost the entire response. A table entry
  answers with no detection at all.

## A swap that WRITES needs its restore designed with it (v4.7.276)

`Algedonic.AntiPaladin` wrote stored curing priorities for years with no restore anywhere in the
file. That was survivable only because the writes were unreachable (above). The moment they landed,
one Damnation scare would have left burning ahead of paralysis in the active curingset permanently.

A restore has to answer two questions the write never does:

- **Can it actually send right now?** `ataxia_sendCuringPriority` drops stored affliction writes
  while the PvE bash set is active. Clearing the "we escalated" latch anyway strands the escalation.
  Hold the latch until the writes can leave.
- **What happens if the latch is lost?** Transient state belongs on `ataxiaTemp`, which does not
  survive a reload -- so a reload mid-escalation needs a second source of truth. Here it is
  `ataxia.curingprio`, which IS persisted: a recorded value that disagrees with the table is an
  escalation nothing is left to undo. The comment that claimed `ataxia_resetOnLogin` was the
  backstop was wrong; that function has no callers.

## Fixing an argument switches on everything downstream of it (v4.7.276)

`lostAff` had been handing `Algedonic.Stack_My_Affs` the gmcp **table** instead of the affliction
name, so `table.contains` never matched and the herb-counter decrement had **never run**. Correcting
the argument was a one-word change that turned on a code path with years of unexercised assumptions
behind it, and it broke immediately: a `whatcures` herb (`pear`) that `mystack` had no counter for
threw on arithmetic, and the counters could walk negative because `afflictionList` rebuilds the
affliction table wholesale without rebuilding what is derived from it.

**Treat a newly-reachable path as new code**, with the same review it would get if you had written
it today. The same session found `magi_addBurns()` called at two sites and defined nowhere, and a
Sentinel trigger reading `multimatches[1][4]` on a two-group pattern -- both invisible for the same
reason: nothing downstream was ever asked to be correct.

Corollary on the read side: **0 is truthy in Lua.** Zeroing a cured stack rather than nilling it is
right (the prompt renderer and the alarm both want a number), but `affed()` was a bare truthiness
test and began reporting burns we had just put out.

## A priority is a claim on ONE balance (v4.7.276)

`pyre3 = 2` read as a sensible emergency until you notice pyre is bellwort/cuprum -- an **eat** --
and 2 puts it above paralysis at 3, whose own comment in the same table says "Bloodroot has NO herb
competition". The entry's comment said "Salve", inherited verbatim from the line it replaced.

Priorities only mean anything relative to the other afflictions cured on the same balance. **Check
the cure channel from the code (the herb/salve tables, the class doc), never from the neighbouring
comment**, and when a number changes, list what else competes for that balance at that rank.

## A backstop must not overrule the thing it backs up (v4.7.271, v4.7.280)

Where a captured LINE and a polled STATE cover the same edge, the line is the authority and the poll
is the fallback. That obliges two guards, and shipping only one is how the same bug arrives twice
with its sign flipped:

* **The poll must not OPEN what the line already closed.** GMCP kept reporting `bodyaugment` for a
  prompt after the dissipate line, and the poll read that trailing state as a fresh cover starting --
  a near-zero sample written over the real cooldown. Fixed with a grace window (v4.7.271).
* **The poll must not CLOSE what the line just opened.** The cover-starts line opens the cycle
  immediately; the next round polled the defence, GMCP had not caught up, and the poll ended the
  augment 1.2s in -- junk sample, junk cooldown (v4.7.280). Fixed by requiring the poll to have
  OBSERVED the state before it may act on not observing it.

The second form generalises: **before code may act on an absence, make it prove it can perceive the
presence.** If it never can -- if GMCP simply does not report that defence -- the correct behaviour
is for the backstop to stay silent forever, because the line it backs up is already exact.

## `queue addclearfull` is why one command beats two (v4.7.273)

Every assembled round rebuilds the whole server queue, and **a command in that chain that does not
wait on balance executes on EVERY rebuild** rather than once per swing. That is the mechanic behind
`shin augment` being refused five times in 0.45s, and it applied equally to `infuse` -- a separate
command firing on every prompt, whose real consumption nobody had measured.

So when the game offers a way to fold a rider INTO the balance-gated attack (announcement #174:
`drawslash <t> infuselightning sternum`), that is a correctness fix, not tidiness: the rider can now
only happen when the attack happens, by construction.

Two things to check before taking such an offer:
* **The failure modes are rarely symmetric.** A malformed separate command costs the rider; a
  malformed inline attack is rejected WHOLE and costs the swing. That asymmetry is what justifies a
  toggle, and the toggle must be a real alias, not a documented one (v4.7.271).
* **The queue type matters.** The same change was NOT made to the PvP paths, which use
  `queue addclear FREE` -- that accumulates rather than being wiped, so the re-execution argument
  does not transfer.

## Timing IS the attribution when the payload has no field for it (v4.7.279)

`/boons_offered` carries `token`, `offered`, `class`, `race` -- and no ripple. The server files the
offer under whatever the last `/ripple_level` said, so WHEN we post decides WHERE it lands. Ours
posted at the boon screen while `/ripple_level` had last been sent at the start of the wave we had
just finished, and the very first offer of a run posted before any `/ripple_level` at all.

**When an endpoint has no field for a dimension, find out what the server infers it from, and order
the calls accordingly.** The serial queue makes ordering sufficient: enqueue the context first, the
payload behind it.

## A shared single-slot timer cannot hold a deadline (v4.7.282)

`M._scheduleTick` kills the pending timer and arms a new one, so every caller silently assumes it
owns the schedule. A funnel window of 2s measured EIGHT, because unrelated callers re-armed the
shared tick at 1.5s and 3s -- and because the state that owned the deadline never scheduled anything
at birth, relying on an event that a quiet room never produced.

**A state with a timeout must own a clock for that timeout.** Prefer a dedicated timer over changing
shared-tick semantics to "earliest wins": the latter lets an early tick undercut every deliberate
deferral elsewhere in the system.

## The nil callee has four shapes; a gate that knows one is not a gate (v4.7.281, v4.7.419)

1. an ACTIVE trigger calling a global only an INACTIVE script defines (v4.7.261)
   1b. an ACTIVE SCRIPT doing the same (v4.7.419). Check 1 had only ever read triggers, aliases,
   timers and keys as callers. Its first run over scripts found `misc_scripts/001_Queue_Scanning`
   calling `shikudo_findCombo` on every queued monk combo, defined only by the switched-off
   `shikudo/008`, so `queue_Scan` threw and skipped its own later work for monks (the call is
   removed in v4.7.419).
   1c. ACTIVE code calling, or since v4.7.591 INDEXING, a global that NO file defines (2026-11-08). Checks 1 and 1b need an
   inactive definer, so this passed everything; its first run listed 41 names at 59 call sites.
2. a trigger INDEXING a table built by a group script that may be off (v4.7.264)
3. a namespace FIELD called but never assigned anywhere (v4.7.281)
4. a namespace FIELD called from active code that only a SWITCHED-OFF file assigns (v4.7.419).
   The shape-3 check counts a definition in a switched-off file as a definition, so it was blind to
   `vv` calling `shikudo.setMode`, defined only in the switched-off `shikudo/008`: every press on a
   Shikudo threw.

`ataxia.echo` is shape 3 and does not exist -- the helper is the global `ataxiaEcho` -- which left 17
dead call sites, including every echoing branch of `bash shinprobe` and all nine in `ataxiabars`.
`tools/check_orphans.py` covers shapes 1, 1b, 1c, 3 and 4 (checks 1, 1b, 1c, 2 and 2b), and all five
fail CI. 1b, 2b and 1c were built report-only and made strict (`STRICT_SCRIPT_CALLERS`,
`STRICT_INACTIVE_FIELDS`, `STRICT_UNDEFINED_GLOBALS`) once their reports were clean. 1c had a list
(`NEVER_RUN`) of calls in switched-off group folders; v4.7.591 deleted those aliases and the list. The index half found about
twenty places that used the tables of other curing systems (`svo`, `wsys`, `ak`, `affstrack`); most of them threw when they ran. 1b reads a script as long code: it strips comments, reads
`obj.NAME(` as a field call, skips names the file binds itself, and accepts a guard on the line or
the two above. A field check sees only the namespaces listed in `NAMESPACES`, so a new namespace
must be added there before its calls are checked.

What made shape 3 checkable was keeping it quiet: **exclude external packages** (`mmp` alone
produced hundreds of hits), **strip comments** (prose naming a config field parses as a call), and
**widen the guard window to two lines**, because the idiom for optional fields here puts the test on
its own line. Per-line strictness reported six safe sites in one file. **A gate that cries wolf gets
switched off, which is how a guard becomes decoration.**

Corollary: **when writing a helper call, grep for its DEFINITION, not for other callers.** All 17
sites were copied from a sibling that was equally wrong.

## Break-backs that pass: three more shapes (v4.7.279-282)

The rule is already here -- if a deliberate break passes, find out which gate saved it. These are
the shapes that keep recurring:

* **The test never crosses the seam the bug lives in.** Five tests called `_offerAfterRipple`
  directly, so reverting the caller to post immediately -- the exact bug -- passed all of them.
  Closed by driving the real offer screen through the real capture.
* **The assertion checks EXISTENCE, so it cannot see the wrong thing having created it.** Reverting
  the funnel to the shared tick passed, because the birth-armed timer was still pending and the test
  only asked whether *a* timer existed. Compare against the id you expect to be replaced.
* **Another path already clears the state.** Deleting a flag reset passed because every other route
  cleared it anyway; it was load-bearing on exactly one sequence. Find that sequence and pin it.

## Tests can assert the bug (v4.7.280)

Three tests drove the augment poll to close a cycle **without ever letting it see the defence up** --
precisely the sequence that failed live. They passed for years and would have gone on passing.

**A test that never performs the real sequence will happily pin the wrong behaviour.** When fixing a
live bug, check whether the existing tests describe the world as it is or as the bug made it.

## A test that invents the game's input proves only itself (v4.7.562)

Two faults that all tests passed, found by a reviewer who opened the fight logs:
- The stack decoder read `burning3`. The game sends `burning (3)`. v4.7.276 replaced a decoder that was right with a pattern for a form that
  nobody had captured, and wrote tests with the same form. From then to v4.7.561 no stack of ours had a count, and every rule on a
  count was dead. Its changelog said how to see that ("if the prompt shows a raw suffixed word, this rests on a wrong premise"); the
  prompt showed `burning (1)` in a capture that we filed, and nobody compared.
- The salve balance flag came from two patterns with old wording: 0 matches in 312 rows. The tests of a new rule set the flag by hand.

**The input of a test is a row of a log, with its path, through the real trigger or the real event.** Before you write a rule on a flag or a count,
count the rows that set it: `grep -c` in `kb/raw/logs/` for the pattern, or the `+aff` rows of our fight logs for a GMCP name. A count of 0 is the finding.
**When a dead input starts to work, everything behind it wakes up together.** List its readers and test them in the same release: here a target
change cleared our own counts, the handlers on a count took the priority slot from the prompt heartbeat, no order was given back when the
count fell, and the Alchemist's first warning had hidden the rest of that handler. The second reader found the last two.
**One flag for two facts.** A guard "not under aeon" read `ataxia.afflictions.aeon`, which a slowing room sets too, so in that room it stopped every new rule. Before
you guard on a flag, grep every place that SETS it, not only its readers. The third reader found this, in corrections that had tests for each line.
**A test that loads part of the package takes the fallback paths (v4.7.607).** `ataxiaBasher_safeHpp` (basher/001) reads `ataxia_effHpp`
(basher/016) when it exists, and the raw prompt percentage when not. A test that loaded 001 and 018 but not 016 passed alone with the raw 12%,
and failed in the suite, after `test_numb_debt.lua` had loaded 016: the live path (the estimate) read 100%, because the fixture skipped the
prompt's tick. Load each script whose function a guarded call (`if f then f() end`) can reach, and give the fixture the ticks the prompt gives.
To find the file that changes the state, `tools/run_lua_tests.py` takes several files in one argument, one per line.

## Round history moves when the GAME RUNS the round, not on the press (v4.7.420)

A key-driven offense that plans the next round from earlier rounds (the kind of the last round, a run of
MIND rounds, a prelude count, a latch, an alternating side) must move that history when the game RUNS a
round, never when the key is pressed. Each press sends `queue addclear free ...`, which REPLACES a round
still waiting on equilibrium, balance, a binding, paralysis or a stun (HELP 4.6.1), so history kept per
press makes the round that runs depend on how often the key was pressed. Found in review of the rebuilt
Shikudo lock (`shikudo/007`, `sr`): with two presses per recovery, Rain ran the same kind of round every
window; the third press of a critical MIND IMPATIENCE turned it into a combo that landed hiraku first;
and in a truelock the fourth press jumped to KAI CHOKE, so the confuse/disrupt prelude never went out.
It is "Counter Incrementing (Button Spam Issue)" (below, in this file) with the server queue doing the replacing.

How 007 and `vv` (`shikudo/011`) do it:
- the round sent is kept PENDING with what it would change (007: its kind, the sides it alternated to,
  whether it was a prelude round; vv: whether it was a blackout);
- a session temp trigger reads the run line, `[System]: Running queued <q> command: <cmd>`, with the
  pattern `clean-up/001_Queue_Scanning.lua`:34 uses (`queue_Scan` raises no event to subscribe to; no
  capture of the line is in kb/raw), and commits the pending round when the run line's FIRST ROW is a
  prefix of it, both lower-cased with whitespace dropped: a combo's run line is about 134 columns with
  `combatQueue()`'s prefix and wraps at this user's 119-124, so only its first row is ever captured;
- in 007 another command's run line moves nothing; vv also ends its burst on any run line whose first
  row carries a whole-word `combo` (006's, 007's or one typed by hand). A later press replaces the
  pending round, as the server replaced the queued one;
- until a run line has matched one of our rounds (in vv, also any run line carrying a combo), a round
  counts when it is sent, so the caps still hold with queue alerts off (`CONFIG SHOWQUEUEALERTS`);
- the trigger id lives on `ataxiaTemp` (never saved) and a reload kills the old trigger first.

The same root decides the other press-time read: on a `free`-queue round, equilibrium at the press says
nothing about what will run (the queue waits for equilibrium AND balance whatever the round is), so 007
and 011 dropped that gate too; it only swapped a critical MIND round for a combo that ran at the same
moment. Known limits: whether the run line prints for a round that runs at once is unconfirmed (the
package's gated tracking groups already assume it does; if it does not, such a round is never counted,
because the next press replaces its pending record); a press that crosses a run line in flight can lose
one round's count, which the caps bound; and queue alerts turned off mid-session FREEZE the history,
007's until a reload (`shikudoLock.state` is rebuilt when 007 loads) and vv's until the client restarts
(`ataxiaTemp.shikTele` survives a reload). A frozen history no longer moves the caps, so they bound
nothing: frozen below a cap, MIND rounds can go out on every press until the lapse guard or the
afflictions landing stop them; frozen at a cap, none goes out. Test it by feeding the real trigger
callback the run line wrapped at several widths (`trigger_lib.wrap`, as `test_shikudo_offense.lua` does
at 100/119/124/200). 006 needs none of this: the only cross-round state it reads,
`ataxiaTemp.lastFrontkickArm`, changes only when the target parries that arm; `kickTarget` and
`slot1Target` are rebuilt every round, and `lastFlashheelLeg` is written but read by nothing live.

## One event's handlers run in registration order, so a fact needs one recorder (v4.7.482-483)

A latch armed by one reader is only as early as that reader. v4.7.482 armed the one-retreat latch in
`S._checkPursuit`, and the basher's `gmcp.Char.Vitals` handler (`genrunning/004_Autobashing_Functions.lua`,
registered first) runs before the swarm's. At the landing the basher's `S.disengage` read the latch
unarmed, its `S.reset` released the move lock, and its `_noteRetreat` wrote over the record of the tumble
that had just landed. Our own handler then saw no landing, and the panic tumbled back into the room we had
left (`kb/raw/live/mnemosyne-tumble-back-in_2026-11-09.txt`, lines 41-48).

- **Every reader and writer records the fact first.** `S._noteLanding()` is safe to call twice, and
  `_retreatSpent`, `_noteRetreat`, `_forgetUnlandedRetreat` and `_checkPursuit` all call it before they
  do anything else, so the order of the handlers stops mattering.
- **Do not depend on the order of GMCP and text.** In that log the GMCP came first (see
  `kb/mechanics/balance-and-queueing.md`). The swarm's ice code treats the order as open. Either way, a
  reader must detect the fact from the state it can see, and must not wait for a line.
- **Cap the total, not each path.** Three retreat paths with their own gates sent seven retreats in 35 s,
  and the budget on one of them never bounded the sum. A limit on a behaviour lives where every path that
  performs it must read it (`S._retreatBlock`).
- **A replay test can pass for the wrong reason.** The first replay used an escape, and an escape's
  U-turn refusal (`S._fled`) hid the hole. Replayed with a pull, all seven tests failed on the old code.
  Before you trust a replay, run it on the old code and read which guard stopped it.

## Quality Gates

Eight hook scripts live in `.claude/hooks/` and are registered in `.claude/settings.local.json`. **None of them runs today.** Claude Code reads settings only from the folder a session starts in, and sessions start in the parent folder. Three of them (`block-git-bypass.sh`, `lint-before-commit.sh`, `protect-config.sh`) also read `$TOOL_INPUT`, while hook input arrives on stdin, so they could not block. The facts and their sources are in `docs/reference/harness-facts.md`. Do not rely on a hook. The gates that work are `tools/ci_local.py` before a push and CI after it.

Never bypass a gate (`--no-verify`, `git push --force`): correct the cause.

---

> Moved verbatim from `CLAUDE.md` on 2026-11-13 (`docs/adrs/002-knowledge-delivery-tiers.md`). Until then every session loaded this text. It is not yet reconciled with the other documents of this subject: where they disagree, check the code or the game source, then correct the wrong one.

## Lessons Learned (Combat System Development)

### Silent gates: four rules from the 2026-08-19 Grulk death (v4.7.275)

A 123-second PvP loss took two full analysis passes to explain. Both passes were slowed by the
same class of problem, and all four rules generalise well beyond that fight.

**1. A status display that prints BEFORE the send is not evidence of a send.**
The `[BM ...]` block prints inside `runDoublePrep`, after `blademaster.run()`'s guards but before
`sendAttack`'s. It reported healthy prep **89 times while 10 commands reached the server**.
Instrument every `return` in a guard chain — debounced per-*reason*, so a change of reason still
prints immediately (that transition is the interesting part).

**2. `send(cmd, false)` makes a command invisible in the log.**
`ataxia_breakLock` sends `fitness` that way, so a log shows only the server's replies. The first
analysis pass concluded fitness had never been sent; it had fired twice, and the cooldown refusals
were sitting right there in the log. **Before concluding a command was never sent, check the
sender's echo flag.**

**3. Two components can each correctly defer to the other and produce total inaction.**
`blademaster.sendAttack` deferred to `ataxia_lockBreak()`; `ataxia_lockBreak` declines when
`ataxia_canActive()` is false. With weariness up, neither did anything — for 86 seconds, silently.
**When A defers to B, A must verify B can actually run.**

**4. A gate can INVERT — get stricter exactly as the threat gets worse.**
`canParry()` blocked on prone, paralysis and limb damage: every one a state a limb-prep class
manufactures on purpose. The parry froze precisely as the opponent closed in (2 parries in 44
throws). The identical reasoning error had already been found and fixed in the PvE *selection*
path in v4.7.221 and never checked in the *send* gate. **When you fix a reasoning error in one
layer, grep for the same reasoning in the others.**

**Corollary on precedence:** `if A or B and not C` parses as `A or (B and not C)`. This was live in
`Algedonic.AntiSentinel`, making a single damaged left arm trigger a rift-lock panic ~20 times a
fight. Parenthesise mixed `and`/`or` conditions.

**Corollary on affliction decoding:** our prompt abbreviations come from
`ataxia/008_Affliction_Colouring.lua`, and some are one letter apart in meaning. `par` is
**paranoia**; `PAR` is **paralysis**. `dar` is darkshade, `ver` vertigo, `stu` stupidity.
**Never infer an affliction from its abbreviation -- look it up.** Also: the prompt WRAPS across
two lines when the affliction block is long, so a naive log parser silently drops exactly the
most-afflicted (i.e. most interesting) prompts.

**Timed afflictions on the target expire through `ataxia_tarAffTimed(aff[, seconds])` (v4.7.405)**, which adds the affliction and removes it after the game's `Default time` (`ataxia_TARGET_AFF_SECONDS`, `017_Affliction_Management.lua`). A third-person fade line calls `ataxia_tarAffFaded(aff)` to remove it now and cancel the clock. **Never expire a target affliction with `tAffs.x = nil`:** V3 copies its own belief back over `tAffs` on the next sync, so it never expires (hamstring, airfist and voidfist were all broken this way). And make sure the fade line removes the SAME key the add used: `vinewreathe` vs `vinewreathed`, `bonds` vs `waterbond`, and `airfisted` vs `airfist` were all silent no-ops. Lines collected in `kb/afflictions/expiry-lines.md`. Since v4.7.419 blackout uses it (4 s: Psion LIGHTSTEAL 525, Knight CONCUSS `snb/008`), and MIND DISRUPT gives `disrupted` a 10 s BACKSTOP (`telepathy_tekura/007`; the game gives it no duration, only Concentrate cures it) that the target's CONCENTRATE line (788) cancels through `ataxia_tarAffFaded`.

**Enemy salve applications are one cure each (v4.7.404).** "X takes some salve from a vial and rubs it on his <spot>" names the spot, not the salve, so `salveCureTableV3` lists everything a salve at that spot cures (from live WHATCURES) and the tracker BRANCHES to one cure. Only PROOFS are erased outright: an application is impossible while slick or under bloodfire (the slickness proof goes through `proveAffAbsentV3` first since v4.7.479, so the branches it rules out go too). A trigger that owns a cure with its own timing (393's delayed restoration for hypothermia/calcified torso, 392's head damage and crushed throat) keeps it, and the branching is skipped for that application so nothing is cured twice. `test_target_salve_tracking.lua` drives the real triggers through the real tracker.

**Corollary on our own afflictions:** they come from **GMCP `Char.Afflictions.Add`** (`gotAff`
in `004_Aff_gains_losses.lua`), not from text triggers. If an affliction never appears in the
prompt, the question is whether GMCP surfaces it at all -- and adding a text trigger to "fix"
it strands a phantom affliction unless GMCP also sends the matching Remove.

**Corollary on log forensics:** when reading a combat log, count what *didn't* happen. Consumption
totals, cure confirmations per eat, and outbound-command counts are all recoverable from a log and
are usually more informative than the lines that did fire.

### A guarded start with an unguarded stop is not a pair (v4.7.292)

The balance banner printed `BALANCE: 0.000` constantly. **Two triggers stop one stopwatch** --
`balances/001_Limb_Balance` ("...on your legs.") and `balances/006_All_Limbs` ("...on all limbs.")
both call `endBalTimer()` + `balanceHighlight()`, and both lines arrive in the same round. The first
stopped and RESET the watch; the second stopped an already-reset watch, read ~0, and printed it as a
measurement. `timerOnBalUsed` had always refused to start a running watch; nothing ever refused to
stop a stopped one.

Two rules generalise:
- **Guard both ends or neither.** EQ was corrected at the same time despite having only one stopper:
  the asymmetry was the defect, and fixing only the half that bites leaves the other waiting for a
  second trigger to be added.
- **"Zero" and "nothing was running" are different answers.** The fabricated 0.000 was written into
  `bashStats.lastBalanceTime` and zeroed `currentBalanceDamage` a second time, so a round's damage
  was attributed to a balance of no length -- a display bug that was quietly corrupting DPS.

### Mudlet Trigger Patterns

**A trigger never sees our own cecho text (second review, 2026-12-08).** `blademaster/005` had a temp trigger on
`"You observe .+ \\[(\\d+)\\]"` to read the bleed for the BROKENSTAR finisher. The `[N]` on that row is the
`cecho(" [N]")` the DISCERN band triggers (`discern_levels/001-011`) print after the game's line: not game text,
so the trigger never fired, and `bleedingReady` never cleared on a falling bleed. An earlier fix here dropped the
`^` and `$` anchors and called it captured; the anchors were never the cause. The bleed now comes from the band
triggers, which call `blademaster.onBleedingUpdate` with their band's value. Match the game's own words, and test
the real pattern against a captured game line (`src_new/tests/trigger_lib.lua`), never against our display.

### Counter Incrementing (Button Spam Issue)

**Problem**: Incrementing counters in dispatch/combo builder functions causes them to increment on every button press, not just when the action fires.

```lua
-- BAD: In buildComboBrokenstar() - called every button press
blademaster.state.bladetwistCount = blademaster.state.bladetwistCount + 1
combo = "bladetwist;discern " .. target

-- GOOD: Use trigger to increment when action actually fires
blademaster.bladetwistTriggerID = tempRegexTrigger(
  "BLADETWIST \\[\\|\\] BLADETWIST \\[\\|\\] BLADETWIST",
  function()
    blademaster.state.bladetwistCount = blademaster.state.bladetwistCount + 1
  end
)
```

**The server queue does the same to a planner's history (v4.7.420).** An offense key sends `queue addclear
free ...`, which REPLACES a round still waiting on equilibrium or balance, so history kept across rounds (the
last round's kind, a MIND run, a prelude count, a latch, an alternated side) must move when the GAME RUNS the
round. Counted per press, `shikudo/007` (caught in review) ran the same kind of round twice per recovery,
turned a critical MIND IMPATIENCE into a combo and spent its KAI CHOKE prelude unsent. 007 and 011 commit a
pending round on the queue's run line, matched on its FIRST row since it wraps (`.claude/AGENTS.md`).

### Limb Balancing Strategy

**Problem**: When attacking two limbs with asymmetric damage, one limb reaches threshold before the other.

**Solution**: Always hit the **LOWER damage limb as primary** to balance progression.

```lua
function blademaster.getFocusLeg()
  local LL = blademaster.getLL()
  local RL = blademaster.getRL()
  return (LL <= RL) and "left" or "right"
end

function blademaster.getCentreslashDirection()
  local torso = blademaster.getTorso()
  local head = blademaster.getHead()
  return (head <= torso) and "down" or "up"
end
```

### Mounted Target Handling

**Problem**: KNEES on a mounted target DISMOUNTS instead of PRONING.

**Solution**: Dismount on the final prep hit (before double-break), then KNEES on double-break will properly prone.

```lua
if phase == "leg_prep" then
  -- Dismount during final prep hit if mounted + hamstrung
  if tmounted and blademaster.hasAff("hamstring") and blademaster.checkWillPrepBothLegs() then
    return "knees"  -- Dismount now
  end
  return blademaster.selectPrepStrike()
end
```

### Phase Transition Triggers

**Problem**: State-based phase transitions fail when triggers don't capture values correctly.

**Best Practices**:
1. Use simple, robust trigger patterns for critical state updates
2. Log trigger fires during debugging to verify they're matching
3. Have fallback phase logic when triggers miss
4. Always update both state flags and values (e.g., `bleedingReady = true` AND `targetBleeding = value`)

### Writhe/Escape Handling

**Problem**: Target escaping (writhe from impale, standing from prone) should preserve progress.

**Best Practices**:
1. On writhe: Keep `bleedingReady` and `targetBleeding` - don't reset progress
2. Check if target is still prone after writhe (free re-impale!)
3. If bleeding >= 700 and not impaled, can go directly to brokenstar

```lua
function blademaster.onTargetUnimpaled()
  blademaster.state.isImpaled = false
  -- Keep bleedingReady and targetBleeding - we built that progress!

  if blademaster.hasAff("prone") then
    cecho("[BM] Target writhed free but STILL PRONE - FREE RE-IMPALE!")
  elseif blademaster.state.bleedingReady then
    -- Go to brokenstar phase (checked in getPhaseBrokenstar)
  end
end
```

---

---

> Moved verbatim from `CLAUDE.md` on 2026-11-13 (`docs/adrs/002-knowledge-delivery-tiers.md`). Until then every session loaded this text. It is not yet reconciled with the other documents of this subject: where they disagree, check the code or the game source, then correct the wrong one.

## Common Pitfalls & Solutions

### Pitfall: Trusting Combat Messages
```lua
-- BAD: Assuming affliction was applied
if matches[1]:find("You jab") then
  target.affs.paralysis = true  -- They might have shrugging!
end

-- GOOD: Track attempts, confirm with diagnose/death messages
if matches[1]:find("You jab") then
  target.affAttempts.paralysis = true
end
```

### Pitfall: Not Handling Blackout
```lua
-- BAD: Assuming vitals are accurate
if ataxia.vitals.hp < 1000 then
  sip health
end

-- GOOD: Check for blackout first
if not ataxia.afflictions.blackout and ataxia.vitals.hp < 1000 then
  sip health
end
```

### Pitfall: Hardcoded Timing
```lua
-- BAD: Assuming 2s balance
tempTimer(2.0, function() doNextAttack() end)

-- GOOD: Use stopwatches and balance regain events
function ataxia.balance.regained("bal")
  doNextAttack()
end
```

### Pitfall: `os.clock()` is CPU time, not a clock
Lua 5.1 defines `os.clock()` as CPU time; it equals wall time only under Windows' C runtime, so on
Linux and macOS a game timer built on it barely advances. Time game events with `getEpoch()`, and move
every stamp and every comparison of one timer together. v4.7.419 replaced the last `os.clock()` calls
(the rebound-recovery prediction, the crushed-throat apply window, the balance-time display and the
Serpent offense's `now()`); `test_serpent_notes.lua` holds `os.clock` still, so a Serpent timer that
reads it again fails its test.

### Pitfall: a bare weapon keyword can wield the wrong item (v4.7.456)
`wield staff` matches every item that answers to "staff", and artefacts do not look like their
keyword: the user's Shar'ilian lightspire is an illusion staff. In the 2026-10-27 group log the game
took it on about half the Shikudo rounds and refused each combo. Wield by ITEM ID (`staff489282`),
resolved from a setting or from GMCP `Char.Items` by the item's NAME (`shikudo.staffRef`,
`shikudo/006`; the Two Handed basher does the same, `basher/015`). A bare keyword is a last resort,
and it should say so once.

### Pitfall: ASSESS and CONTEMPLATE cost balance without their trait (v4.7.456)
ASSESS is free only with the HEALTH INSPECTOR trait, CONTEMPLATE only with MIND WARDEN (the user).
`misc_scripts/031_Traits.lua` reads TRAIT LIST KNOWN and answers `ataxia_assessFree()` /
`ataxia_contemplateFree()`; an unread trait list answers no. For EVERY class it wraps `send` once:
`ataxia_traitFilter` removes each whole two-word `assess <x>` / `contemplate <x>` command whose
trait we lack (split on our separator and on `;`, a `queue ...` prefix kept, an empty command not
sent). So an offense may keep writing ASSESS into its rounds; it simply does not leave the package.
Read the target's health some other way when it matters. To send one on purpose (the `assess`
alias), call `ataxia_rawSend`. Mnemosyne's "boon contemplate <name>" is three words and passes.

### Pitfall: two triggers on one party line run the action twice (v4.7.456)
`highlighting/011_Party_Leader` had the same four patterns as `party_targetting/002`, and both ran
`t NAME`, so every leader call switched target twice and, through `partyrelay`, said the target back
to the party. Before adding a trigger, grep for one on the same line (the same rule as the cure
triggers in memory affliction-tracking.md).

### A shield that rose is not a shield that blocks (v4.7.506)
The last stand shields at critical health and holds every attack until 70%. It trusted the shield
because no shield-break line came. A manifested nightmare (Mnemosyne, death 2026-11-20,
`kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt`) never prints one: 3413 psychic, 1001
cutting, three colds of 2755-2925 and the killing 1659 psychic landed with the shield up, while the
stand waited for 70%. The game line that proves a shield fails is a `Health lost:` line while it is
up. `ataxiaBasher_lastStandHit` (`basher/001`) counts two blockable ones, ends the stand and bars
shields in that room. **Rule:** a defence that the game confirms up is not confirmed to work. Look
for the line that proves it fails, and do not wait for a line the game may never send.

### A defence judged on one attacker is judged on the wrong unit (v4.7.514)
v4.7.506 ended the last stand on two hits through the shield. In the oryx death (2026-11-24) those
hits were the oryx's, while the shield was blocking the rattlesnake ("hurls itself against your
shield in a futile attempt"); ending the stand dropped the shield and the rattlesnake's trips
landed. The same death had the one-retreat rule hold us below one oryx charge, and the swarm's
"leaving the moment we are free" promise contradicted by the free prompt. **Rule:** weigh a
defence's failure against its successes in the same room, per attacker; and an echo that promises
a later action asks the same reader that later action asks (`ataxiaBasher_lastStandHit`,
`S._retreatBlock`, `S._spentExemption`).

### A defence that works is evidence too: learn whom it stops (v4.7.519)
v4.7.486-514 learned only failures: a shield-break line, hits through the shield. In the 2026-11-24
log (`kb/raw/live/mnemosyne-shield-safe-mobs_2026-11-24.txt`) a boar and a lion hit only the shield
for 6 s, and the stand still let go at 70% and our attack dropped it. **Rule:** count the game's
success line per attacker too (`ataxiaBasher.shieldRecord`, saved), and let a proven-harmless room
change the decision (shield, not retreat; hold to the recovery gate). Never lay one attacker's
failure on the whole room: one wrong mark bars a denizen for good (`ataxiaBasher_shieldHitWho`).

### Vitals read full under recklessness, so every HP gate is blind (v4.7.506)
The same death: the prompt and GMCP read 15696 HP while real health was about 2743, and the game
printed no `Health lost:` lines. The stand, the escape ladder and the flee check all read those
vitals, so none could fire until FITNESS cured it. SSC cured pacifism (bash set priority 3) before
recklessness (6). `ataxia_prioRecklessness` now raises it, and for 6 s after the cure the swarm may
make one more ground retreat at critical health (`mnemosyne/009`, `S._recklessReveal`). **Rule:**
an HP-gated safety needs a "my health reading is not trustworthy" state. While we hold an
affliction that hides health, cure it first. Facts: `kb/afflictions/README.md`, section 5.

### An affliction that cannot be cured hides health for the whole ripple; read health through the helper (2026-12-04)
The rule above assumed that the cure would come. In ripple 45 the affix Bravado ("You are
**perpetually** reckless ...") kept the prompt at 100% for 307 s, and we died three times. These are
the three failures:

1. **The parser missed the word.** `M._permanentAffsFrom` matched only "permanent <aff>", so the
   swarm held each recovery until "afflictions not clearing (recklessness)" (10 times, 114 s).
2. **The heal read the raw reading.** The Hot Springs heal said "health 100% is above 75%" while we
   burned.
3. **Raw reads bypassed the helper.** 17 health reads in 7 files of `basher/` and `mnemosyne/` read
   `ataxia.vitals.hpp` instead of `ataxiaBasher_safeHpp()`, so the numbness debt (v4.7.512) never
   reached them either.

**Rule:**

- Read every health decision through `ataxiaBasher_safeHp/safeHpp`, which apply the debt and the
  hidden-health estimate (`basher/018`). Before you add a health gate, grep
  `vitals\.hpp\|vitals\.hp[^p]` in `basher/` and `mnemosyne/`. Every hit must be a fallback after a
  helper.
- Read an affix's sentence for every word that means "forever", not only "permanent".
- A rule that waits for a `Health lost:` line (the hit and run's 4000 bar, the room rate) never
  fires under Bravado. Give it a trigger that needs no hit: v4.7.619 uses 10 s in the room
  (`S._hitRunApplies`, `mnemosyne/009`), after the third Bravado death fought one boss in place.

Facts: `kb/mechanics/mnemosyne-affixes.md`, "Bravado and Blazing".

---

### A record that only telemetry writes blinds the combat code (v4.7.511)

`M.onEffectsHeader` returned on `not M._inRun()`, and `_inRun()` is false without a tracker token,
which is the default install. So `M.history.affixes` was empty for those players, `M.hasAffix` was
always false, and the Prey retreat block and the Monk's Sanguine Restoration Inhibit never ran. A
test that writes `M.history.affixes` by hand cannot see this. **Rule:** state that combat code reads
is written with telemetry off; gate only the POST and the telemetry history. Grep `_inRun()` and
`_auto()` in a handler before a combat reader depends on what it writes.

---

### A raw split move whose refusal is gagged is a silent escape failure (v4.7.515)

The malagma death (2026-11-24): `queue addclear free stand;leap ne` queued only `stand` (Mudlet
splits `;`), so the leap went out raw, was refused off balance or held where a stun could eat it,
and every answer was deleted by a gag (`006_GAG` takes every `[System]` line and both "must regain"
refusals). Three sends in 8.7 s, nothing on screen, "the escape already under way has it", and the
5 s move timeout as the only detector. **Rule:** a command that must happen goes as ONE queue entry
(`ataxia_queueChain`, alias `lvmove`); anything that waits on it watches for its start with a short,
able-aware deadline (`S._checkMoveWatch`), never only a long timeout; and a gag must not be the only
reader of a refusal of our own critical command (`mnemosyne/114` says it while a move is watched).
Before you call a send "lost", count the answers a gag deleted.

### A curingset switch brings back that set's own defence list (v4.7.520)

2026-11-24: a Blademaster stopped the basher after a wade. The bash profile switched to `normal`,
which still held a Serpent defence list, and SSC sent `lipread`, `weaving` and `scales` on every
prompt. SSC keeps a defence list per curingset, and only `classDetect.switchCuringset` re-applied
ours: the bash profile on and off, `classDetect.resetToNormal` and the login switch did not. Five
sites send `curingset switch`; one was fixed and four were missed. **Rule:** every switch ends with
`ataxia_reapplyDefencePriorities` (`deffing/001`). Before you add a switch, `grep -rn "curingset
switch" src_new` and count the sites. Detail: `.claude/projects/defense/README.md`.

### An escape waits for equilibrium: nothing may spend it while an escape waits (2026-11-30)

Two deaths on 2026-11-30 (`kb/raw/live/dyissan_swarm_death_2026-11-30.txt`,
`kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt`). In both, a last stand's `touch shield` was
queued and never rose. Senders that knew nothing of the escape took the equilibrium it waited for:
the class-cure heartbeat's raw `cast bloodboil` (3.12 s OURS), a swarm DIAGNOSE and trigger 348's
DIAGNOSE (0.78 s OURS), a stormhammer as a pull's hit (4.69 s OURS). Two `cq all` deleted the queued
shield: the panic tumble's, and trigger 348's. The bloodboil left no trace: `send(cmd, false)` prints
nothing, and its decision record folded into a twin 67 minutes older. **Rule:** every optional
equilibrium spender asks the one predicate `ataxia_escapeOwnsEq` (`mnemosyne/009`) before it sends.
No `cq all` goes out while a queued shield or move owns the moment. Every automatic send of a cure
echoes and writes a decision row. Before you add a sender of a spell, a cure or a DIAGNOSE, grep
`ataxia_escapeOwnsEq` and add the new sender to the table in
`.claude/projects/basher/05-safety-systems.md`, "Nothing spends the equilibrium while an escape
waits". Gate: `src_new/tests/test_swarm_death_2026_11_30.lua`.

### A yield to a path that cannot act is an attack (2026-11-30)

The Tsol'dasi death (`kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt`, Magi, the explorer off).
The reflection stand saw a lethal hit and ENDED itself, handing the room to "the flee, the ladder or
the kite". The flee does not run in the tower; the disengage and the kite both refused with "the
explorer is off". Nobody took the room, so the class round attacked: 11 staffcasts from 39% to 13%,
each one with the reflection down. **Rule:** a guard that yields, ends or hands off asks first
whether the receiver can act NOW (`liveEscape` in `basher/017`; `K.movable`, `K.ladderLive` in
`mnemosyne/018`; `S._enabled`, `S._retreatBlock`, `ataxiaBasher_lastStandWanted`). When none can, it
keeps the room and says why ("nothing else can act"); a stand that stops must name who decides next.
Check each receiver's own gates, not its name: a step that "exists" can still need the explorer.
Gate: `src_new/tests/test_tsoldasi_death_2026_11_30.lua`.
The same shape, 2026-12-04 (v4.7.614, ripple 33, live profile): the Convocation brazier had one caller,
the explorer's tick, and the maintainer waded with the explorer off, so the boon was never used. A
feature the player expects in every mode needs a caller in every mode (`mnemosyne/008` `M.tryBrazier`:
the tick and the basher's room-clear point). Gate: `src_new/tests/test_mnem_brazier.lua`.
And its sequel (review 2026-12-04, HIGH): the new caller kept the explorer's per-room stamp, which only
a room change ended. The explorer always moves on; the basher stays, so a room gave one pull per ripple,
and the test the brief asked for asserted it. A new caller re-reads every stamp it inherits: what ends
it, and does that event come in the new mode? `docs/reviews/rca-brazier-2026-12-04.md`.

### The server has one `prioaff` slot, and the newest send wins (v4.7.559)

Two impales and a death on 2026-12-02 (`kb/raw/logs/ours/2026-12-02_104923_Harkon.log`, `kb/raw/logs/ours/2026-12-02_105932_Aegoth.log`). Every
anti-class handler tested "not paralysed" before it sent `curing prioaff asthma`, and every one was still wrong: GMCP sends one
event per affliction, so the handler ran on the asthma 0 ms before the paralysis of the same hit. Nothing took the slot back, and
the eating balance went to the asthma with the paralysis up. **Rule:** a guard that is read once is not a guard on a state that the
server keeps. When a send changes a server slot that stays (prioaff, a queue entry, a curingset), name who takes it back when the
guard turns false, and do it on the event that turns it. Keep one door for the slot. Detail: `.claude/projects/curing/README.md`.

### A count from a pattern list is only as good as the list (v4.7.559)

The class triggers named 6 of about 22 enemy attacks in the second fight of 2026-12-02, and 4 of 51 in the Grulk log of 2026-08-19
(v4.7.275). Nobody saw it, because a trigger that does not match prints nothing. The anti-class defences, the parry, the curing set
and the two-attacker count all read that one list. **Rule:** after a fight log is filed, list the rows with an enemy name and "you" that no
trigger matched, and add them, before you tune anything that reads the count. A row that names an attacker and proves no class goes
into `determine_class/032_Someone_Hit_Us`.

### The game's answer to our own command can rewrite the setting that says whose choice it was (v4.7.560)

The Priest rule (`Algedonic.priestMana`) switches SSC to mana first and must switch back later, but only when the switch was ours.
The first version asked `ataxia.settings.priohealth`: is the player's own choice health first? Our `curing priority mana` makes the
game print "Curing will now prioritise mana over health.", and trigger 720 writes `priohealth = false` on that row. So a moment after
our own switch, the setting said that the player wanted mana first, and the rule never switched back. The second version kept the
owner in session state, and a restart of Mudlet in the fight still left the player on mana first for good, because the setting is saved.
**Rule:** a setting that a game row writes cannot remember who asked. The handler of the row must know which answers are ours
(`Algedonic.sipAnswer`), so that the setting holds the player's choice and nothing else. Play the answer row through the real trigger in the test.
The third version kept the two apart, and then the player's own toggle (`hh`) was wrong: it flips the SAVED choice, which said "health" while the
server was on mana, so the key for health sent mana again and saved it. **Rule:** when a setting and the state of the server can differ, find every
reader of the setting, and let a toggle act on the state that the player sees. A command is done when the game answers it: a link that drops, and a
queue that holds it for 6 s, both broke a fixed time window. A reviewer found this with 4,000 random runs against a small model of the server.

### A rule in a class handler loses to the prompt heartbeat (v4.7.560)

Two new rules put slickness (Magi) and diminished (Bard) into the one `prioaff` slot. Their tests called the handler and passed. In the whole
path `ataxia_preLockEscalate` runs on the next prompt, sees asthma with slickness, and sends asthma 0 ms later and then every 1.5 s. A reviewer
who ran `gotAff`, the prompt and the timers together found it. The same run showed that the herb stacks were counted after the handlers, so each
"two or more" rule was one event late. **Rule:** a test of a curing reaction drives the game's event and some prompts, and then asks which
affliction HOLDS the slot, not which one was sent. Run all short orders of the afflictions, not three chosen ones: the second version still let two
hurt limbs (Druid) and whispering madness (Occultist) change places with anorexia on every affliction. "Who is on us" is not "who hit us last": the first Priest rule changed the sip order each
second in a group fight.

### `send()` does not run an alias (v4.7.560)

`send("cq all;goto 11090")` was our answer to a Druid's EMBRACE until v4.7.560. `goto` is an alias of the mapper, and
`send` writes to the game and does not look at aliases. So the only effect was `cq all`: it cleared our own attack. Nobody saw it,
because a run that does not start looks like a run that was not needed. **Rule:** to walk, call `mmp.gotoRoom(num)`. To use an
alias, call `expandAlias`. A reaction to a rare event needs a test that looks at its effect, not at its send.

### A bystander's row proves the action, not its effect (v4.7.563)

A target can apply a salve while a restoration still runs. The game spends it, cures nothing, and shows us the ordinary row. Our tracker took
each such row as a cure, cleared the limb and cancelled the restoration timer, so one false salve removed afflictions and breaks that were still there.
**Rule:** before a third-person row changes a belief, ask if the same row can come without the effect: a salve inside a restoration, an eat with
nothing to cure, a strike into a reflection. If it can, look for what the bystander DOES know (here: the time since the first salve) and change the belief by how
often the row was real in the logs. Count first: our first idea, "a second row under 0.6 s is false", would have been wrong in each case that we can check,
because the network delivers rows in bursts.

### A wipe at load needs a list of what must survive it (v4.7.564)

`_clearStaleRun` (v4.7.299) empties the whole of `M.run` on load, because a saved ripple or boss is a wrong belief in the next session. The pause flag
was in the same table, and it is the one fact that exists FOR the next session. So each WADE STILL that a restart followed started a new run: one climb was stored as
three, and each reader of "this run's claims" (conflicts, immunities, permanent afflictions, the advisor) began from nothing. No test failed: one test even asked that
the flag be empty after the wipe. Nobody saw it for 265 releases, because an empty list gives no error, only fewer warnings.
**Rule:** when you wipe a table, ask of each field "who needs this after a restart?", and keep that one elsewhere. When a list can be empty for two reasons (we hold nothing; we
forgot), compare it with the game's own list at the first chance. The proof here was on the maintainer's screen: 41 rows from the game, and "1/3" from us 20 rows below.

### A row that is read a second time must undo everything that the first reading started (v4.7.563)

A salve row starts as "probably a restoration", and the next row can show that it was a mending. The correction gave back the salve balance and
the affliction, but three timers of the first reading still ran: the one for the limbs, the one for the head (trigger 392) and the limb counter's own.
Each of them reported a limb as restored that was still broken, 4 s later. Three reviews found them, one timer at a time.
**Rule:** when a guess can be taken back, list what it started (timers, flags, counters in ANOTHER module) and end all of it in the one place that takes it back.
The same list is the test: one case for each entry.

### A model that leaves out one rule of the game can give the opposite answer (v4.7.563)

The first model of the Serpent's hypnosis chain let a DSTAB go out while equilibrium was down, because our own finding said so. It gave a true lock in 69 of 100 fights with
each step IN FRONT of the attack. Our own log (`kb/raw/logs/ours/2026-11-11_102108_Mizik.log`:7537-7541) has the game's answer: the DSTAB "was added to your equilibrium queue".
With that rule in the model the same order gives 0 to 18, worse than no chain (29), and the steps AFTER the attack give 34 to 64. No reviewer saw it, because the code did what the model said.
**Rule:** before a model decides a design, write down each rule of the game that it uses, and find for each one a raw row that shows it, or a row that shows the opposite.
A cost that nobody knows gets several guesses, and the design must be the best one for all of them.
The same holds for the line that the model does not see: its round was "attack + step", and the real one has six to eight pieces. With equilibrium down the game holds about five refused
commands and drops the rest, so "g body" and "g gold" pushed the DSTAB out. Our test had an empty prefix and passed. **Test a round with the real prefix, and count its pieces.**

### A plan from a good player is a hypothesis about each of its parts (v4.7.563)

Our hypnosis mode, and the finding that asked for more hypnosis, had three suggestions before the snap. In the model the plan with ONE word gave a
true lock by 30 s in 53 to 64 of 100 fights, with two words 52 to 57 and with three 25 to 49, because each more word holds the snap back by one round. A second idea
(more lobelia to hide the hypochondria) gave nothing. **Rule:** when the clocks are measured (`kb/mechanics/clocks.md`), run the smallest version of a plan, then add one
part at a time, and keep a part only when it earns its place. Write down that it is a model, and what the first live fight must log.

### A test behind a broader branch never runs (v4.7.563)

The Sentinel's WRENCH does damage by our bleeding, and it needs us impaled, so prone. The rule that cures haemophilia stood in an `elseif` behind
`if prone`, so it was silent in the one state where it counts. Its test called it without prone, and passed. **Rule:** for each branch of a
handler, write the state of the KILL that it stops, with everything else that is true in that moment, and see that the branch runs in that state.

### A flag that becomes a count makes every plain truth test true at 0 (v4.7.563)

The Fire Lord's brand was a flag and is now a stacking affliction, so our table holds a number, and 0 when it is gone. `if ataxia.afflictions.kkractlebrand then`
in `balances/003_Sip_Gained` was right for the flag. With the count it is true for ever, because 0 is true in Lua: the trigger would have sent `sip health` at each elixir balance for
the rest of the session. A census of every reader found it (422 rows, by an outside model, checked by a script). **Rule:** when a value changes its type, list every
reader of the name in scripts, triggers and aliases before the change, and use `affed("name")` for an affliction that can be counted.

### A command past its time limit still runs (v4.7.563)

Three commands of this job (two from subagents) gave `python -` an empty or a nested heredoc. Python then waited or looped without end, the tool call returned at its time limit, and
the process kept one processor core for 2 to 3 hours and kept three worktrees locked. The maintainer had to report it. **Rule:** `CLAUDE.md`, Rule C: write Python to a file and run it with
`</dev/null` and `timeout`, look for what still runs after a time limit, and end a job with a look at your own processes, temp folders and worktrees.

### `x ~= y and x > y or <tie-break>` is no order, and `table.sort` then reads past the end (v4.7.580)

The wade log sorted its damage rows by the sum and, for equal sums, by the name: `a[4] ~= b[4] and a[4] > b[4] or names(a) < names(b)`. When the first sum is
SMALLER, the `and` is false and the line falls through to the names, so `a` comes before `b` and `b` before `a`. Lua 5.1 answers with
"invalid order function for sorting" or, as here, gives the function a nil ("attempt to index local 'b'"), and only for some inputs: the tests had two
rows, the live ripple had a dozen. The recorder also stopped for the whole session at its first fault, so one bad line lost nine ripples. **Rules:**
(1) write `if a.x ~= b.x then return a.x > b.x end return <tie-break>`. (2) Test a sort with many rows in which the two keys disagree, and check the order, not only that it
runs. (3) A guard that switches a recorder off for good must be as rare as the damage it prevents: allow some faults, and say each one.

### The default install is a different program from ours (v4.7.568)

The tutorial had to be true for a player who is not Leviticus, so each command it teaches was followed through the code with that
player's state: no tracker token, no artefacts, no city, an empty target list, no mapper. That reading found about twenty faults, and
no test or fight of ours could show one. With no token a run was never tracked, so the depth was 0 for the whole climb, hit and run
never started and the boon advisor judged each boon as if none was held. Each indoor pull sent `point bracers417868 <dir>`, a refused command.
F1 in a new area did nothing and gave no reason. `bash threshold` set a number that nobody read. `ataxia setup guide` named
commands that did not exist. The flee from a player walked everybody to Mhaldor. Then two fresh readers checked the finished lessons against the
code and found about thirty wrong statements under a green gate. **Rules:** (1) a player's item, city or name is a
question in `misc_scripts/038_Own_Items.lua`, never a constant. (2) Read a new gate with the shipped defaults: reporting off, no
list, no artefact. (3) A text that tells a player what to type is checked by a machine (`tools/tutorial_pages.py --check`). That proves that the
command exists, not that it does what the sentence says: a reader who did not write it checks each sentence. (4) A test profile is a
stranger, and a file that needs the maintainer's items says so.

### A fact with two sources: one consumer moved to the good one, the others stayed (v4.7.594)

`explore.fromRoom` is written when a move is SENT. The lava code found out in v4.7.262 that this is wrong while a move waits, and it got `M._inbound()`, which reads the
arrival that the game confirmed. `S._backDir`, the way back of every retreat, kept the old field for 330 releases. A pull writes the field itself, so 21 of 24 emergencies in seven sessions
said "NO VALIDATED ROUTE" with a cleared room behind us. A comment in the code called this "NORMAL after a pull", and the last resort was built on top of it. The test fixture replaced
`_tacticalArm` with an empty function, so no test could see it. **Rules:** (1) when you write a better source for a fact, list each reader of the old one and move it, or write why not.
(2) A comment that explains why a fallback fires often is a fault report: count how often, and ask why. (3) A fixture that empties a function must not empty the one that writes the state under test.

### An analysis that has no record must say "not known", never "we had none" (v4.7.594)

The death analysis (a model that reads our facts) wrote that a build had no boon against followers. The wade held Maklak's Promise since ripple 28; the
death had no row in the database, so the list of boons was empty. An empty list reads like an answer. **Rule:** a tool that gives facts to a model names each fact
that it does NOT have (`not_recorded` in `tools/wade_death.py`), and the question says that what is not in the facts is not known.

### A state that the game sends again and again needs an OFF as well as an ON (v4.7.597)

WADE STATUS prints the affixes of the ripple after each `GO!`. Six triggers and one table switched an affix ON from its row, and only the end of the run switched it off, because
the first of them was written as "run-wide" and each next one copied its shape. Nobody had compared two lists. The damage-suppression affixes were the one
exception: their game text says "this ripple", so that handler did reset. So at ripple 32 the code believed in 24 affixes when three were up. No flight, no shield, no tree,
no retreat and a wait for 90% health after each room were all possible answers to an affix that was gone for ten ripples, and each one had its own correct reason in the log.
**Rules:** (1) when a block of the game is a full list, what is NOT in it is also a fact: take the old state away at the first line of the block. (2) Before you write how long a state lasts,
compare two captures. (3) When one member of a family is reset at another moment than the others, one of the two is wrong. (4) The recorder showed it in one query: one list for each ripple.

### An average hides a delay that crosses a clock (2026-12-03, Apostate)

A clumsy Apostate can lose the first curse of a DEADEYES. I advised the maintainer to put paralysis there, because I took it for the less valuable of the two, and I called the delay from
a paralysis "only about 0.3 s". The maintainer: "They put paralysis second so it slows down their offense to cure", and "if I can slow you down just .01 I may throw off your kill path". The
logs agree. A cure balance comes back at a fixed time, so a small delay is worth nothing in most rounds and a whole cure in some: the target ate two or more herbs in 23% of the rounds of
2.15 s or less, and in 67% of the rounds over 2.6 s. The median hid it (2.06 s in the rounds where the attacker cured a paralysis, 2.00 s in the others); the p90 did not (3.15 against 2.24 s).
**Rules:** (1) Judge a delay by the cures and the attacks that it lets in, and give the distribution (median, p90), never only the mean. (2) Ask which JOB a move does before you call it the
less valuable one: the second curse never fails, so the move that must land belongs there. (3) Count the order in the data before you write "they all do it". I said it of three
Apostates, and one of them did the opposite (10 of 14 rounds). The measurement: `kb/mechanics/foundations.md`, "Tempo".

### Two fixes of one release can cancel each other: test them in the state the client makes (2026-12-04, v4.7.602)

The review of v4.7.599 asked for two guards of the tower's run history: a floor (a history older than its archive goes on above the archive's highest run) and a backup guard (an older history
does not replace a newer `.bak`). Both were written in one sitting, each with its own passing test. Together they lost the open climb after a file sync: the floor raised the older file to the
run of the backup, and the guard then saw no older run. The guard's test built its history with a helper that never starts a climb, so its archive was empty and the floor never ran.
Two reviewers found it with a probe (`docs/reviews/rca-mnemosyne-history-2026-12-04.md`).
**Rules:** (1) When one change adds two guards on the same value, ask what the second does to the state that the first reads, and test them in one run. (2) Build a test's state through
the calls that the client makes (`_historyNewRun`, not a helper that writes the fields), or say why not. (3) A guard that reads its reference value late can be cancelled by any code that
runs before it: read the reference before anything changes the value.

### An echo in a deleted line's pass (2026-12-04, v4.7.603 and v4.7.608)

- **Incident.** Trigger 348 deletes its own line, and the "SHIELD HOLD ends" echo made in that trigger pass
  never showed (v4.7.603). Then the gag Denizen Clean-up 2 began to delete the fire elemental's scald and
  ablaze lines, whose triggers can print "DIAGNOSE held" in the same pass (v4.7.608).
- **Rule.** An echo that can be made in the pass of a game line that some trigger deletes (`deleteLine`,
  `deleteFull`) is printed after the pass: `tempTimer(0, function() ataxiaEcho(text) end)`. Build the text
  and set any throttle state before the timer. Examples: `proneHoldSay` (`ataxia/003`), `ataxiaBasher_cqDiagnose`
  and `ataxiaBasher_onConcentrateLine` (`basher/001`).
- **Test.** Reset `mock.active_timers`, call, expect no echo, run `mock.fire_timers()`, expect the echo.
  Not seen live: whether Mudlet keeps an echo made in the pass of a deleted line.

### A test that defines a global the client does not have hides a guard that always fails (2026-12-04, v4.7.617)

- **Incident.** `ataxia.bars.buildAll` and `resetPositions` refused unless a global `main` existed. Mudlet has no
  global `main` (a nil parent is the main window; the Limb Counter, Bonuses and chat already pass nil). Four test files
  of the release set `main = {}`, so each guard passed in the suite and `levibars on/off/<name>/reset` failed in every
  real profile. Found by a reviewer who read `type(main) == "nil"` in the live profile
  (`docs/reviews/rca-ui-look-stage2-2026-12-04.md`).
- **Rule.** A test sets only the globals that the client has. Before a guard such as `and main`, grep `src_new` for
  an assignment of that global: none means the guard always fails in Mudlet. A guard on a Mudlet-owned global that the
  client does not set is a fault, whatever the tests say. The tests of the six windows now run with `main = nil`.
- **Test.** The same release made a second miss of this family: `ataxia.bars.update()` was tested by a direct call, and its
  only caller sat inside `if ataxia.usegui ...`, which is false by default. Drive the real caller with the default
  settings (`test_ui_bars.lua`, "H2").

### A worktree branch made from `origin/main` tracks main: one Sync click pushes it (2026-12-04, v4.7.617)

- **Incident.** `git worktree add -b ui-look-stage2 ../lv-uilook2 origin/main` set the branch's upstream to
  `origin/main`. At 23:32:08Z the commit f75b119d reached `origin/main` (reflog: "update by push") while its review
  was still running; the review then found two HIGH defects. No session and no agent ran a push (the four other
  Achaea sessions replied; the agent transcripts have no push). The probable cause is the VS Code "Sync Changes"
  button on the worktree's row in Source Control, which pushes a branch to its upstream. NOT CONFIRMED.
- **Rule.** Make a worktree branch with `--no-track` (`git worktree add --no-track -b <name> ../lv-<name> origin/main`),
  or run `git branch --unset-upstream <name>` at once. Then nothing but `git push origin HEAD:main` sends it to main.
- **Check.** `git config branch.<name>.merge` prints nothing for a branch that tracks no upstream.

### A spec wired on one key only: `zz` had Two Handed, `sr` never did (2026-12-08)

- **Incident.** The maintainer: "Why dont we have a runewarden two handed group combat set up?" The 2H offence (v4.7.465)
  went onto `zz` (152) only. `sr` (154) kept its one Runewarden branch, Dual Blunt, so a Two Handed press of `sr` did
  nothing for six weeks (the `why` record: "sr has no route"). A group script for Runewarden (`dwc/003`) existed since 2026-02-12
  with no alias at all.
- **Rule.** A new class or spec route names which of the keys (`zz xx cc vv sr srr`) it takes and which it does not, in its
  class page. Grep the six aliases for the class before you close.
- **The same release found the stale health read.** A target switch resets `php` but not `ataxiaTemp.lastAssess`
  (`016_Targeting_Functions`, switchTarget), so a finisher that reads `lastAssess` alone can fire on the old target's
  number. `rw2h.healthKnown` and `magi.offense.targetHPKnown` check the name and the age. Not yet: `dwbRunie` bisect
  (`dwb_runie/001`), Infernal QUASH + ARC (`dwc/001`, `002_..._2L`), Apostate corrupt (`apostate/015`).

### Parity with a reference port inherits the reference's bugs (2026-12-08, v4.7.644 boon bands)

- **Incident.** The boon bands (014) matched the debate's Python reference on all 5,442 replayed screens, and a review
  still found two real faults that the Python had too: a bad verdict on band 1 gave no -1 (Obligate Carnivore's +1 won),
  and an AOE or empty category stayed in the inner points. A third (a weakness counted as a benefit) touched no screen.
  The trial's "one wade, one arm" also broke on orders of events that no single test walked (a reimport at the first
  screen, then a new run number).
- **Rule.** Parity proves the port, not the rule. Beside a parity fixture, test each rule of the spec in words on the
  real code path (the real scorer on a real boon text), and for state that must outlive a restart, walk each order of
  start, reload, resume and number change through the real 002/004/007 (`test_combo_progress.lua`, "one arm").

### The CI runner image can lose an apt package overnight (2026-12-10, v4.7.652)

The Build & Validate run of v4.7.652 failed in "Install Lua 5.1" with `E: Unable to locate package lua5.1`. Our code was not the cause: the runner image moved from version 20261129 to 20261207 (`ubuntu-26.04`), and its `apt-get update` fetched only the Microsoft package list. The run one hour before, on the older image, was green.
- **Install through `.github/scripts/install-lua51.sh`.** It tries apt, and if apt has no `lua5.1` it builds Lua 5.1.5 from lua.org, checked against its SHA-256. Both workflows (`build.yml`, `dmap.yml`) call it.
- **Read the runner image first** when an install step fails: `gh run view <id> --log | grep -m3 "Image: \|Version: "` for the red run and the last green run.

### `x and s:match(...)` keeps only the first capture (2026-12-11, v4.7.656)

`local dtype, pct = type(text) == "string" and text:match("All (%a+) damage you deal is reduced by (%d+)%%")`
gave `pct = nil` on every line: an expression with `and` or `or` is cut to ONE value, so the second capture of
the match is lost. The panel's damage-cut line then failed with "arithmetic on a nil value" (caught by its test
before the release). Rule: guard first, then match on its own line: `if type(text) == "string" then a, b =
text:match(...) end`. The same holds for `pcall(f)` and any call with more than one return value behind `and`/`or`.
