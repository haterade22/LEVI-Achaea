# Afflictions, locks and server-side curing: the reference that was in CLAUDE.md

> Moved verbatim from `CLAUDE.md` on 2026-11-13 (`docs/adrs/002-knowledge-delivery-tiers.md`). Until then every session loaded this text. It is not yet reconciled with the other documents of this subject: where they disagree, check the code or the game source, then correct the wrong one.

### Afflictions
- Negative status effects applied during combat (~55+ different afflictions)
- Must be cured in correct order (priority-based)
- Some afflictions hide or fake others (diagnosis required)
- GMCP provides: `gmcp.Char.Afflictions.List`, `.Add`, `.Remove`
- **A stack comes as `burning (1)`, `burning (2)`, also at one** (`crackedribs (1)`, `unweavingmind (1)`; 21 gains in our fight logs,
  which record the raw name). A change is a Remove of the old level and an Add of the new one
  (`kb/raw/logs/ours/2026-12-02_105932_Aegoth.log`, rows 3804-3866). `ataxia_stackAff` (`ataxia/004`) is the one decoder; it also reads
  `burning5`, the form of CURING PRIORITY. From v4.7.276 to v4.7.561 it read only that second form, so no count of ours
  was ever set and every rule on a count was dead: crescendo, pressure, the humours, the unweavings, burning and pyre in the
  Damnation alarm, horror. **So none of these rules has run in a real fight yet.**
- **0 is a cured stack, and 0 is true in Lua.** Ask `affed("burning")`, not `ataxia.afflictions.burning`. A new target does not touch
  our counts (`setafflictionstackslevi` fills in what is missing; it cleared them until v4.7.562).

**TRUTHSEEKER makes the `?` markers phantoms (v4.7.257).** The boon (uncommon) reads "The God
of Darkness allows your eyes to perceive the truth of all hidden afflictions that may befall
you" -- so while it is held there are no hidden afflictions and every `?` in the prompt is
false. **The prompt is the least of it**: `ataxia.afflictions.unknown` is a counter that goes UP in
`gotUnknownAff`; only a full `Char.Afflictions.List` (the game's answer to DIAGNOSE, `afflictionList`)
resets it, and `unknown_checks/001` and `003` take one off (a cure of a hidden affliction does not), and the Mnemosyne recovery gate reads
`unknown > 0` as a real affliction -- so a phantom count makes `S._afflicted()` permanently
true, `S._reenterReady()` can never pass, and every hover burns its full 60s cap. A live
screenshot showed ~20 banked. It also spammed `diagnose` via the `>= 2` branch. Refused at the
SOURCE (`gotUnknownAff` returns before even arming the next-line capture) rather than filtered
at each reader, because the boon means the INPUT is wrong; and the flag-setting paths (trigger
`mnemosyne/067`, the `BOON CLAIM` intercept) also CLEAR what is already banked, since they are
how the flag returns after a reload or mid-run re-latch -- by then the phantoms exist and
stopping new ones would leave the old ones forever.

#### Cure Types
| Action | Description | Examples |
|--------|-------------|----------|
| **Eat** | Consume herb or mineral | Bloodroot (paralysis), Kelp (asthma) |
| **Apply** | Apply salve to body part | Epidermal (anorexia), Mending (crippled) |
| **Smoke** | Smoke from pipe | Elm (aeon), Valerian (slickness) |
| **Sip** | Drink elixir | Immunity (voyria) |
| **Writhe** | Escape bindings | Entangled, Transfixed, Webbed |
| **Clot** | Stop bleeding | Bleeding |
| **Focus** | Mental cure | Breaks some locks |
| **Tree** | Tree tattoo | Cures random affliction |

#### Herb/Mineral Groupings
**Authoritative, code-checked version: `kb/afflictions/catalog.md`** (generated from the game's HELP 13.7.2 joined to our cure and priority tables). The lists below are a quick summary.

Each herb has an alchemical mineral equivalent (same cure balance):
- **Ginseng/Ferrum**: Addiction, Haemophilia, Lethargy, Nausea
- **Kelp/Aurum**: Asthma, Clumsiness, Sensitivity, Weariness
- **Goldenseal/Plumbum**: Epilepsy, Impatience, Stupidity, Dizziness
- **Bloodroot/Magnesium**: Paralysis, Slickness (alt)
- **Lobelia/Argentum**: Agoraphobia, Recklessness, Vertigo
- **Bellwort/Cuprum**: Generosity, Pacifism, Peace
- **Prickly Ash/Stannum**: Confusion, Dementia, Paranoia

#### Complete Cure Herb Reference
**Sources:** [Venom (Skill)](https://wiki.achaea.com/Venom_(Skill)), [Oppression](https://wiki.achaea.com/Oppression)

| Herb | Afflictions Cured |
|------|-------------------|
| **kelp** | clumsiness, healthleech, weariness, asthma, sensitivity, parasite |
| **ginseng** | nausea, haemophilia, addiction, darkshade, flushings, lethargy, scytherus |
| **goldenseal** | stupidity, impatience, depression, sandfever, epilepsy, dizziness, dissonance, shyness |
| **lobelia** | recklessness, vertigo, spiritburn, tenderskin, loneliness, claustrophobia, masochism, agoraphobia, hypochondria, horror, whisperingmadness, fratricide |
| **ash** | confusion, hypersomnia, hallucinations, paranoia, dementia, crescendo |
| **bellwort** | timeloop, justice, lovers, peace, pacified, generosity, indifference, diminished |
| **bloodroot** | paralysis |

#### Venom → Affliction → Cure Reference
| Venom | Affliction | Cure | Combat Use |
|-------|------------|------|------------|
| **curare** | paralysis | bloodroot | Venomlock, prevent tree |
| **kalmia** | asthma | kelp | Softlock, block smoking |
| **xentio** | clumsiness | kelp | Kelp stack, 33% miss chance |
| **euphorbia** | nausea | ginseng | Block parry, enable limb prep |
| **gecko** | slickness | bloodroot (or smoke valerian) | Softlock, block salves (smoking valerian only works without asthma) |
| **slike** | anorexia | apply epidermal (or FOCUS) | Softlock, block eating |
| **prefarar** | sensitivity (or removes deafness) | kelp | Damage amplification |
| **vardrax** | addiction | ginseng | Riftlock helper, eating triggers cooldown |
| **delphinium** | sleep | wake/insomnia | Sleeplock, prone via leg break |
| **epseth** | crippled leg (level 1) | mending | Limb pressure |
| **epteth** | crippled arm (level 1) | mending | Limb pressure |
| **voyria** | voyria (sip damage) | antidote | Lock aff for healers |
| **eurypteria** | recklessness | lobelia | Lock aff for Depthswalker |
| **digitalis** | shyness | goldenseal | Mental stack |
| **larkspur** | dizziness | goldenseal | Mental stack |
| **monkshood** | disloyalty | smoke valerian | Hinder loyalty-based abilities. "Disfigurement" is the OLD name: the game still accepts it but answers with Disloyalty, and our code must record `disloyalty` |
| **aconite** | stupidity | goldenseal | Mental stack, focus bait |
| **darkshade** | darkshade (light allergy) | ginseng | Hinder targeting |
| **notechis** | haemophilia | ginseng | Lock aff for Magi/Sylvan, Agony synergy |
| **sumac** | none: DAMAGE only | n/a | Not an affliction venom (wiki Venom (Skill): "minor damage to adventurers and denizens"; it gives no affliction). No venom gives impatience. |
| **vernalius** | weakness | kelp | Hinder physical actions |
| **oleander** | blindness | apply epidermal | Hinder targeting |
| **colocasia** | blindness + deafness | apply epidermal (each) | Full sensory denial |
| **loki** | random affliction | varies | Unpredictable pressure |

#### Hellforge Investments (Infernal Only)
| Investment | Affliction | Cure | Notes |
|------------|------------|------|-------|
| **INVEST TORTURE** | haemophilia | ginseng | Enables Agony passive healing |
| **INVEST EXPLOIT** | weariness + paranoia | kelp + ash | Two affs at once, blocks Fitness |
| **INVEST TORMENT** | healthleech | kelp | Sustained damage, confusion if already has healthleech |
| **INVEST PUNISHMENT** | scaling damage | n/a | More damage on wounded targets |

#### Affliction Locks

**See also**: `.claude/classes/lock_types.md` for comprehensive documentation.

##### Softlock (3 affs)
```yaml
afflictions:
  asthma: "Prevents smoking pipes - cured by eating Kelp"
  anorexia: "Prevents eating herbs - cured by applying Epidermal or Focus"
  slickness: "Prevents applying salves - cured by eating Bloodroot or smoking Valerian"
escape: "FOCUS to cure anorexia, then eat bloodroot, then eat kelp"
```

##### Venomlock (4 affs)
```yaml
afflictions: [paralysis, asthma, anorexia, slickness]
paralysis: "Prevents Tree tattoo - cured by eating Bloodroot"
escape: "FOCUS to cure anorexia, then eat bloodroot (cures para OR slick)"
```

##### Truelock / Hardlock (5 affs)
```yaml
afflictions: [paralysis, asthma, anorexia, slickness, impatience]
impatience: "Prevents using Focus - cured by eating Goldenseal"
escape: "None without external help"
requires: "Class-specific affliction to block passive cures"
```

##### Focuslock (Alternative to Truelock)
```yaml
afflictions: [paralysis, asthma, anorexia, slickness]
strategy: "Stack mental afflictions (goldenseal cures) instead of impatience"
mental_affs: [stupidity, dizziness, epilepsy, shyness, depression]
escape: "Focus may randomly cure anorexia instead of mental aff"
```

##### Riftlock (Limb-based)
```yaml
afflictions:
  broken_arms: "2 broken arms - prevents rifting herbs"
  slickness: "Prevents applying mending salve"
  asthma: "Prevents smoking valerian"
helper: "Addiction (Vardrax) forces eating held items"
escape: "Smoke valerian → mend arms → rift herbs"
```

##### Salvelock (Enhanced Riftlock)
```yaml
afflictions:
  mangled_arms: "Level 2+ breaks - prevents Restore ability"
  slickness: "Prevents applying mending"
  asthma: "Prevents smoking"
escape: "Very difficult - requires multiple mending applications"
```

##### Sleeplock (Timing-based)
```yaml
steps:
  1: "First Sleep/Delphinium strips Insomnia defence"
  2: "Second strips Gypsum/Kola defence"
  3: "Third puts opponent to sleep"
timing: "All three must hit in rapid succession"
```

##### Aeonlock (Time-manipulation)
```yaml
afflictions:
  aeon: "Only one action at a time on lengthy balance"
  asthma: "Prevents smoking Elm to cure aeon"
strategy: "Stack kelp affs to keep asthma stuck"
kelp_stack: [asthma, clumsiness, sensitivity, weariness, healthleech]
```

**`getLockingAffliction()` returns a CURSE NAME, not an affliction (2026-10-11).** It is inline in `_groups.yaml`. Called with `"name"` it returns the target class's lock AFFLICTION (`voyria`, `recklessness`, `haemophilia`, ...). Called any other way it returns the SHAMAN `CURSE <target> <name>` word: `plague`, `reckless`, `stupid`, `weariness`, `paralyse`, `haemophilia` (wiki Curses). An Apostate's DEADEYES takes AFFLICTION words, `paralysis` among them, and SICKEN gives MANALEECH first, then slickness, not paralysis (Mystor's log, 2026-10-11; `kb/CONFLICTS.md`). There is no haemophilia stare, so that word is not valid for every class. The Infernal group lock sent the curse word as a VENOM ("plague") until v4.7.407. Ask for `"name"` and map the affliction to your own class's delivery.

#### Class-Specific Lock Afflictions
| Classes | Extra Affliction | Blocks |
|---------|-----------------|--------|
| Knights, Monk, Serpent, Sentinel, Druid, Blademaster, Elemental Lords | Weariness | Various passive cures |
| Apostate, Pariah, Bard, Priest | Voyria | Sip-based healing |
| Magi, Sylvan | Haemophilia | Blood-based cures |
| Alchemist | Stupidity | Transmutation cures |
| Depthswalker | Recklessness | Shadow cures |
| Psion | Confusion | Mental cures |
| Jester, Occultist, Shaman | Paralysis | Already in base lock |

#### Server-Side Curing (SSC)
Achaea provides built-in curing that simulates average latency. Custom systems can integrate with or replace it.

**Core Commands:**
| Command | Description |
|---------|-------------|
| `CURING ON/OFF` | Enable/disable the system |
| `CURING STATUS` | Show current curing status |
| `CURING AFFLICTIONS ON/OFF` | Toggle affliction curing |
| `CURING DEFENCES ON/OFF` | Toggle defence upkeep |
| `CURING SIPPING ON/OFF` | Toggle health/mana sipping |
| `CURING SIPHEALTH/SIPMANA <percent>` | Set sip thresholds |
| `CURING FOCUS ON/OFF` | Toggle FOCUS ability usage |
| `CURING TREE ON/OFF` | Toggle TREE tattoo usage |
| `CURING BATCH ON/OFF` | Send multiple cures at once |

**Priority Management:**
| Command | Description |
|---------|-------------|
| `CURING PRIORITY LIST` | List affliction cure priority |
| `CURING PRIORITY <aff> <priority>` | Move affliction priority |
| `CURING PRIORITY <aff><N> <priority>` | Priority at exactly N stacks (e.g. `BURNING5`) |
| `CURING PRIORITY RESET` | Reset to default priority |
| `CURING PRIORITY DEFENCE LIST` | List defence upkeep priority |

<a id="prioaff"></a>
**ONE `curing prioaff` SLOT, AND PARALYSIS FIRST (v4.7.559).** HELP CURING: "CURING PRIOAFF <affliction> - Temporarily
prioritise an affliction until said affliction is cured." The game holds one such affliction. The newest command replaces
it, and the replaced one gets no `No longer prioritising` row (OURS, the logs of 2026-12-02). While it is held, the eating
balance goes to it before paralysis, whatever the curingset says. That cost two impales and one death in one day.
- **The one door:** `ataxia_prioAff(aff, yields)` in `algedonic_defense_1.0/001_Anti_Priorities.lua`. Never write a bare
  `send("curing prioaff ...")` for an eaten cure in a new reaction. `yields = true` is for a reaction that its handler sends
  only while we are NOT paralysed: the GMCP events of one hit come one by one, so the paralysis can be the next one.
- **`ataxia_paralysisFirst()`** runs in `gotAff` (`ataxia/004`) after the class handler. It sends `curing prioaff
  paralysis` when a yielding, eaten reaction holds the slot, and always with two or more attackers
  (`ataxiaDanger.groupFight`, 2 people in 6 s).
- **What stays:** alone against one person, a handler that chose another cure over paralysis on purpose keeps it. Under
  aeon (the affliction) nothing changes. A cure that is not eaten (prone, the head, anorexia) keeps the slot while we have that affliction: it uses
  another balance, and the set eats for paralysis by itself then.
- **The stack counts** (`Algedonic.stackOf("kelp")`) read `Algedonic.whatcures` in `scripts/_groups.yaml`. That table must
  name every eaten cure with the game's own affliction name: until v4.7.559 it had "dminished", it kept horror under
  goldenseal, and it missed ten afflictions, so a stack was counted too small. `test_classlead_fixes.lua` compares it with
  `kb/afflictions/afflictions.json`. `gotAff` and `lostAff` count BEFORE the class handler runs (v4.7.560).
- **The prompt heartbeat asks the class handler.** `ataxia_preLockEscalate` runs on every prompt while two of the three lock afflictions are
  up, and its own choice is anorexia when it can be cured, else asthma. `Algedonic.preLockPick()` gives the handler's choice first
  (Bard: diminished; Magi: slickness; Druid: a limb from three hurt limbs on; Occultist: slickness, asthma or paralysis). A new rule that can
  stand beside two lock afflictions belongs in `Algedonic._preLock`, or the heartbeat takes the slot back.
- **With anorexia and one more lock affliction the handler is silent** (`heartbeatHolds()` in `algedonic_defense_1.0/001`): nothing can be eaten,
  and the heartbeat asks for anorexia. `test_classlead_fixes.lua` runs about 300 to 650 orders of two and three afflictions for each of Bard, Magi,
  Druid and Occultist through the game's event and the prompt, and no order lets the two change the slot for ever. Other classes have no such test.
- **To give the slot back:** `ataxia_prioRelease(aff)` (v4.7.562) sends `curing prioaff none` when the danger that a reaction was for is
  over and its affliction is still up. Without it the server goes on with that affliction first. It does nothing when the slot
  is for another affliction, or when the player typed the order (`prioSlot.ours`).
  For 0.5 s after it the game's late `Now prioritising` row for that affliction is not believed.
- **A rule on a level** ("pressure at three") goes through `Algedonic.prioWhile(aff, on, yields)` (v4.7.562). On: one order while the level
  lasts, and none under aeon, whose cure goes first. Off: the slot goes back while some of the affliction is left. Users: pressure 3,
  crescendo 4, an unweaving at 2, the Alchemist's phlegmatic 6, horror, and the orders of the kill alarms. The Druid's fire goes back when our
  health is more than 25 points above the kill line (it starts at 15), so that health at the margin does not turn it on and off.
- **Aeon with free lungs owns the slot** (v4.7.562): whatever a handler or the heartbeat asks for, `ataxia_prioAff` orders aeon. With asthma the
  choice of the heartbeat is the way to the elm, and `lostAff` orders aeon when the asthma goes. Until then the Depthswalker, Shaman, Pariah and Waterlord
  handlers took the slot in the same event that gave it to aeon.
- **Ask `Algedonic.aeonUp()`, not `ataxia.afflictions.aeon`.** A Magi's vibration of retardation slows us too, and `retardationOn()` puts the same flag up,
  but no elm cures a room. `ataxiaTemp.aeonGiven` is the game's own event. In such a room every rule here goes on, paralysis first too.
- **Rows that come late.** GMCP comes before the text, so `No longer prioritising X` can come after X is on us again. `ataxia_onPrioSlot` then keeps an
  order that is on its way, or asks the handler again. An order that we sent in the last 3 s stays ours when its answer is late or the answers cross.
- **Who else is in `_preLock` since v4.7.562:** Druid (a limb from three hurt limbs on, then the fire near INCINERATE), Unnamable (a mangled
  limb, when CATASTROPHE is ready), Monk and Shikudo (the throat, when DISPATCH is ready), Psion (two unweavings at 2 or more: DECONSTRUCT
  needs two at 3). `test_kill_alarms.lua` runs eight prompts for each and checks that the slot does not change.
- **With two lock afflictions up the heartbeat owns the slot** (`Algedonic.lockGrows()`). A handler that sends its own choice on each event takes it,
  and the heartbeat takes it back on the next prompt. It is false while the heartbeat is silent for a lock breaker and a herb still goes down (whispering
  madness or slime with asthma): the handler speaks then. Bard, Air Lord, Alchemist, Psion, Serpent, Priest, Unnamable, Druid, Monk, Jester and Fire Lord ask this, and since v4.7.563
  Apostate, Depthswalker, Pariah, Sentinel and Shaman (`slotFor()`). Those five still do all that is not a prioaff then: CURSEWARD, the shield
  against timeloop, the ginseng against the scourge, ENDURE, FITNESS and the boxes. A Sentinel is also in `_preLock`: weariness before the
  asthma, over paralysis, while FITNESS is ready. Its handler makes one choice in each pass (it made two).
  A random search (25,200 states, 21 classes, with and without events, a second attacker, a group; same seed) found 27 such changes in those
  five on 2026-12-02 before the correction, and none in any class after it.
- **A rule for a slot that nobody holds:** `Algedonic.loyalFirst()` (v4.7.563) runs after the class handler and sends nothing while
  `ataxia_prioSlot()` has an owner, so it cannot fight one.
- **One step from a finisher** a stack keeps the slot while we are paralysed: crescendo 4, unweavingmind 2, unweavingbody 2 (`prioNearFinisher`).
- **The slot's state** is `ataxiaTemp.prioSlot`; trigger `curing_bals/012_Prioaff_Slot` corrects it from the game's rows.
- **Senders outside that file:** `ataxia_preLockEscalate` (`can(x)/003`) uses the door. `ataxia/004` (darkshade, recklessness
  while bashing), `self_limb_tracking/004` (limbs), `curing/004` (confusion) and `dwb_runie/001` still send bare. The slot trigger sees them.
- **The Magi's pre-lock bloodboil** waits for a ready tree tattoo for 2 s at most (`ataxia_needPreLockCure`): it costs 3.12 s of
  equilibrium (OURS), and the tree costs none. A complete lock breaks at once.

**KILL ALARMS (v4.7.562, more in v4.7.563), `algedonic_defense_1.0/003_Kill_Alarms.lua`.** One handler for each instant kill whose conditions are on us, from the
game's own records (`kb/raw/abadmin/`). The kills and what stops them: `docs/kill-paths.md`, "From the game's records". The margins are in
the class pages (`unnamable`, `druid`, `monk`, `jester`, `priest`, `serpent`, `earthlord`, `magi`, `firelord`, `infernal` for the
PULP of every knight), under "our_reaction". The parts that a new alarm can use:
- `Algedonic.killBox(key, text, colour, every)`: one box for each key, at most once in `every` seconds.
- `Algedonic.killShield()`: a shield against a kill that a shield blocks, once in 4 s. It refuses with a reason (paralysis, a binding, aeon, the
  lock breaker goes first, the shield is up), and prone or off balance it goes through the basher's queue helper.
- `Algedonic.classHere(class)`: a person of that class is on us, or is our target in this room.
- `Algedonic.canTree()`, `Algedonic.vitalPct("hp", "maxhp")`.
- `ataxia_silenceFilter(cmd)`: the send wrapper (`misc_scripts/031`) asks it for each command. It drops automatic speech while we stutter with
  a Jester on us. `tell <our mount> ...`, PARTY JOIN and the like pass. It must never throw: every command of the package passes it.
No fight with these kills is recorded, so nothing here has run in a real one.

**A CURE THAT THE SERVER HOLDS BACK (v4.7.563).** `APPLY HEALTH TO HEAD` (and torso, arms, legs) is used only above the health of `CURING
HEALTHAFFSABOVE`, 70% (`kb/raw/live/curing-status_2026-10-10.txt`:28), and no priority changes that. For the one case that kills, skull fractures
against a knight with two blunt weapons, `Algedonic.skullGuard()` puts one `health to head` into the server's queue (`curing queue insert 1 ...`) and takes it
out again at 75% health (in at under 70%, so no back and forth), when one fracture is gone, under 40% health (25% with five fractures: the elixir is for
a sip then) or after 6 s. `Algedonic.AntiEarthlord()` does the same with `restoration to head`. Each order has an end: an
entry that stays in the queue is used at a wrong moment later. The setting itself is not touched, because it stays on the server after the fight.

**Disloyalty (v4.7.563)** is at 15. While WE are an Alchemist or an Apostate, against a person and not while bashing, `ApplySwaps` writes 4 (behind aeon 2 and
slickness 3, the others on the pipe) and `RestoreSwaps` puts it back with the cure.

**The horror levels (v4.7.562).** horror 9, horror4 6, horror5 5 (`001_Default_Curing_Prios.lua`); 25 each in the bash set. It was flat, from the
belief that horror does not get worse with each stack; EXTINCTION says that it does (record 3064).

**A SIP ORDER FOR ONE FIGHT (v4.7.560).** `curing priority mana|health` is one setting on the server, and `ataxia.settings.priohealth` is the
PLAYER's choice, which is saved. Never send the order from a reaction: call `Algedonic.sipMana(reason, true|false)`. It sends when the first
reason starts and when the last one ends, and it sends nothing to a player who sips mana first by choice. Trigger 720 asks
`Algedonic.sipAnswer`, so the game's answer to our own order does not become the player's choice. `settings.sipOurs` is saved on purpose:
the server keeps the order over a restart of Mudlet, and `Algedonic.sipPutBack` then ends it. An order that the game does not answer in 10 s
goes out again, three times in all (`Algedonic.sipCheck`, on the vitals event): the link can drop while it is on its way. The alias `hh` calls
`Algedonic.sipToggle`: while mana first is ours it gives health back, keeps the saved choice and stops our orders for 60 s; at any other
time it is the plain switch. Two users: the Priest rule and the mindravaged swap. Not proven: that the order is one for all curing sets. HELP says that a set holds "curing and defence priority lists", and
CURING STATUS shows one "Health/Mana Priority"; nobody has switched a set with the order changed and looked again.

**BASE + PER-STACK, and a bare write is the BASE (announcement 2026-08-19, v4.7.278).** A bare
`CURING PRIORITY BURNING 8` answers every stack count with no entry of its own; `BURNING5 2`
overrides at exactly five. The two used to conflict, which is why our table carried a value for
EVERY level of every stacking affliction -- and why its bare entries were **unreachable**, along with
every runtime write that targeted them. **The Damnation defence was one of those**: it raised
`curing priority burning 1`, the one value the per-stack entries override, so the response to the
Paladin kill condition had never taken effect. Rules that follow:
- **Never write a bare stack name to escalate** -- a bare write is the base, and the base is what the
  overrides beat. `002_Damnation_Defence.lua` and the anti-Magi/Firelord swaps all write the LEVEL.
- **Only escalate a level that has a static entry** in `ataxia_defaultCuringPrios()`, so
  `ataxia_restorePrio` has an exact value to put back on `normal`. On a class set the value is that set's own, and an
  unknown one writes nothing (v4.7.480, below). `ataxia_defaultPrioAff` falls back to
  the family base for a level with no entry of its own; without it the restore concatenated nil.
- **Escalate the STATIC table, not just the dynamic swap.** `Algedonic.AntiPaladin` only runs once
  the target is KNOWN to be a Paladin, so a missed class read used to cost the entire response.
  `burning5 = 2` in the table answers the same threat with no detection at all.
- **A family's escalation must be re-flattened in the PvE delta whenever the cure shares a contended
  balance.** Burning is salve-cured, so `burning5 = 2` would outbid every limb for mending -- the
  exact failure the bash profile exists to fix. See `008_Bash_Curing_Profile.lua`.
- **A stacking aff with a BARE-ONLY entry is correct** (pressure, the fracture family, `tempered*`):
  one base covers every count. Do not "complete" them. Two of them do kill by the count (skull fractures at five: PULP; pressure),
  and a class rule watches that count.
- Nothing parses a **rejected** `curing priority`. After adding any suffixed name: `reset prios`
  from `normal` (since v4.7.480 it writes nothing on any other set), then `CURING PRIORITY LIST`, and confirm it came back. Silence is not success.
- **Deleting a key from the Lua table does NOT delete the row from the server-side curingset.**
  `ataxia_sendDefaultPrios` only writes what the table holds; it never sends
  `CURING PRIORITY RESET`. Orphaned per-stack rows persist at their old values, so a base changed
  without accounting for them produces a value that never applies -- the same class of bug the
  base/override change fixed.
- **Bulk writes use the MULTI-SET form** (v4.7.403): `curing priority a 1 b 2 ...`, built by `ataxia_prioMassCommands` (20 pairs a command), one command a second. One affliction per command in bursts of 5 sat exactly at Announce #5450's 5-a-second limit, and a live login drew seven "You have exceeded the spam threshold for curing priority" refusals, each a DROPPED write. Trigger 787 now catches that line: `ataxia_prioSpamRejected` forgets the recorded send and retries once (at most once a minute).
- **The throttle counts COMMANDS, not calls** (`ataxia.prioThrottle`, v4.7.276). Semicolon batches
  are charged for every command in them; the server cap is 5/sec and several sites batch three.
- **A swap that WRITES needs a restore designed with it.** `Algedonic.AntiPaladin` wrote stored
  priorities for years with no restore anywhere -- survivable only because the writes were
  unreachable. A restore also has to answer two questions the write does not: can it actually send
  right now (the bash-set guard drops these), and how does it recover if its latch is lost to a
  reload.

**The table only matters once it is SENT (v4.7.397).** Editing `ataxia_defaultCuringPrios()` changes nothing on the server by itself: until v4.7.397 only `reset prios` sent it, and a live capture found the `normal` set two months behind. Now `ataxia_sendDefaultPrios()` stores a fingerprint (`ataxia.settings.prioSentSig`) after its LAST batch, and `ataxia_prioSyncCheck()` (login +20s) re-sends a changed table, after `ataxia_curingsetRefresh` confirms the active set is `normal`; in any other set it only tells the user. Verify with a captured `CURING PRIORITY LIST` and `python tools/kb_prio_diff.py <file>`.

**Curingsets** (save/load priority configurations):
| Command | Description |
|---------|-------------|
| `CURINGSET NEW <name>` | Create new curingset |
| `CURINGSET SWITCH <name>` | Switch to a curingset |
| `CURINGSET LIST` | List all curingsets |
| `CURINGSET CLONE <from>` | Clone into current setup |

**KNOW WHAT SETS EXIST BEFORE TOUCHING THEM (v4.7.247).** `ataxia/009_Curingset_State.lua`
parses `CURINGSET LIST` into `ataxia.curingsets` (ordered list, per-name COUNTS so duplicates
stay visible, the `(current)` marker, used/allowed) via TEMP triggers armed only when we asked
-- a set-name row is a bare lowercase word and would be a catastrophic permanent trigger.
Queries answer **nil = unknown** as a third state; a caller reading unknown as "no" creates a
set that already exists (burning one of a hard-capped 22) or refuses one that does. This exists
because `ataxia_bashProfileInstall` used to send `curingset new`/`switch` and then write ~55
`curing priority` commands on timers ASSUMING both worked -- at the cap (live capture: 22 of 22)
both fail, the PVP set stays active, and those writes rewrote it, while `installed = true` was
set regardless. It is the one path that bypasses `ataxia_sendCuringPriority`'s guard by calling
`send()` directly. Now: `ataxia_bashInstallDecide` (pure, tested) returns proceed/create/abort,
**an unreadable list ABORTS rather than falling through to create**, `create` re-reads the list
to VERIFY the set appeared before writing, `bashProfileOn` refuses a set proven absent, and
`aconfig bashcuring status` reports what the GAME says instead of the old `installed` flag
(which only ever meant "we ran the installer"). `classDetect.setup()` was equally blind --
`curingsetMap` names 27 sets against a cap of 22 and it sent every `curingset new` silently
(`send(..., false)`), so it could never succeed and never said so; it now plans against free
slots (`classDetect.planCuringsets`, pure + sorted so drops are deterministic) and reports what
it could not create. Command: `curingsets`.

**`classDetect` stays on `normal` while in a party (v4.7.474).** `classDetect.inParty` reads `ataxia.channels.party` (GMCP `Comm.Channel.List`). The target is who the leader calls and many people attack us, so one class says little: the 2026-11-03 group fight switched sets 77 times in 19 minutes.

**A target change switches the set only while no one is hitting us** (`classDetect.facingClass`, `class_detect/001`). A hit is a class line that names us (`classDetect.noteHit`).

**An automatic shield waits for a due lock-breaker, for at most 4 s** (`ataxia_shieldWaitsForLockBreak`, `can(x)/003_Lock_breakers.lua`; the user, 2026-11-09: "Lock breaker and then shield"). A new automatic `touch shield` must ask it, unless it answers a blow that lands now.

**CRITICAL: `CURING PRIORITY <aff> <n>` writes a STORED priority into whichever curingset is
ACTIVE.** Any code path that writes priorities while a non-default set is selected mutates
that set permanently. Until v4.7.480 `ataxia_restorePrio()` then wrote the *default* table's value
into the *other* set, rotting it one affliction at a time; it now writes that set's own value (below). Route every priority write through
`ataxia_sendCuringPriority()` (`ataxia/ataxia/002_Prio_Management.lua`), which throttles to
4/sec (server limit 5/sec, Announce #5450) **and** drops stored affliction writes while the
PvE bash set is active. The one exception is the batch at a `classDetect` switch, one `send()` charged to the same window.
A swap we will undo goes through `ataxia_setAffPrio` or `ataxia_sendPrioSwap`, which call it and record the swap. Its classifier matched **letters only** until v4.7.278, so every
stack-suffixed write (`curing priority burning5 9`) slipped the guard into whatever set was
active. The [+]/[-] links in `ataxia_showPrios` write any name in `ataxia.curingprio`. Trigger 717 only fills that cache, and the chain it belongs to could not open on the game's header (716's pattern) since at least the 2026-10-10 capture (fixed v4.7.480), so which names reached those links before then is unproven. `CURING PRIOAFF <aff>` is a *temporary* prioritisation, writes nothing
stored, and is always safe.

**One priority list per curingset (v4.7.480, `ataxia/ataxia/002_Prio_Management.lua`:163-258, tests `src_new/tests/test_curingset_priorities.lua`, on a fake server;
not run in Mudlet; design and limits in `kb/curing/server-side-curing.md`).** The user: "The purpose of curing sets is to set priorities based on the class you are facing. Classes through skills can only give specific afflictions. So we do curing  sets for them. If Infernal can never give impatience. no need for Impatience to be curing priority impatience 2". So a class set's values are its own:
- `ataxia.curingprio` mirrors the ACTIVE set only, once a `classDetect` switch, a login read of a class set or a typed list has refreshed it. It is saved with `ataxia`, and a login that lands on `normal` does not refresh it, so it can then hold another set's values. `ataxiaPrioSets.baseline[set]` holds a class set's values, read from the game, and `ataxiaPrioSets.live[set]` names the swaps the game has not confirmed back.
  `ataxiaPrioSets` is not saved with `ataxia`; a package reload or a connection keeps all but the reads in flight (`ataxia_prioSetsReset`, :234). For a Mudlet restart the names left up and their own values go to `ataxia_curingset_swaps.lua` in the profile folder (:179).
- **The switch is one send** (`ataxia_switchCuringsetSend(name, from)`, :595; `classDetect` calls it through `switchSend`, `class_detect/001`:214): the set we leave goes back to its own values, then
  `curingset switch <name>`, then `curing priority list`. Queued stored writes are dropped, and defence writes are kept. The cache empties, so `ataxia_getPrio` answers 0 until the list arrives. A read lost on a repeat visit or on `normal` is not asked again, so that visit's cache stays empty (Limits in the kb page).
- **The read is hidden.** Trigger 716 now matches the real header (`Your affliction curing priorities for the priority set <name>:`). Its old exact pattern could not match that header, so 716/717/718 could not open on it since at least the 2026-10-10 capture.
  A list the user types still prints the game's own lines and changes no baseline, and it now refreshes the cache and saves.
- **The restore rule.** `ataxia_restorePrio` (:469) on a class set writes that set's baseline value, else the value the file kept for a name left up at a restart, and nothing when neither is known. On `normal` it writes the table in `ataxia_defaultCuringPrios()`. The name stays live until trigger 719 confirms that value, so a refused or dropped restore goes back at the next switch.
- **A swap needs a baseline.** `ataxia_setAffPrio` and `ataxia_sendPrioSwap` (:458) write nothing on a class set whose list has not been read, or on any set while it is unknown; a read that gave way is asked again, up to 3 times.
- **On a class set, a value the user tunes during a visit is adopted** (`ataxia_prioTuned`, :788, from trigger 719). `ataxia_sendDefaultPrios` stops at a `classDetect` switch or bash on (`ataxiaPrioGen`). No write passes the queue, except the one send at a switch, which drops the queued stored writes first.
- **A confirmation line is never adopted by the wrong set.** The line can arrive from the set we left at any lag. `echoes` (:366-409) lists the lines we expect per name: leaving (a name going back at a switch), cancelled (a restore overtaken by a newer swap) and plain (a swap's own line). A line takes a cancelled entry first, then a leaving one, then the oldest plain one; a name's list is trimmed to 8 by dropping its oldest entries that are not leaving. A line with no entry is not adopted during the quiet window while replies are overdue (`quietUntil`).
- **Login does not know which set the server is on.** `ataxia_prioLoginStart` (:812) marks it unknown first: no swap, no restore and no adoption until it is known. A six-class `ataxia_loginCuringsetNormal` (`login/001_Login_Function.lua`:19) makes it known and moves a bash session's `restoreTo` to `normal`. `ataxia_prioLoginRead` (:822), last in `levilogin`, asks with a hidden `CURINGSET LIST` and sends no switch; on a class set it also reads the list, hidden. With the bash profile active the set stays unknown until bash off names it (`ataxia_prioBashReleased`, :862). A link drop sets `offline` (:265): no switch, no restore, and no state change until `levilogin`.
- **`reset prios` asks the game first** (`ataxia_resetPrios`, `001_Default_Curing_Prios.lua`:187): it writes only on `normal`, and otherwise prints one line and writes nothing. While bashing it does not ask and leaves the bash set first, as before, so the global table lands in the set it returns to.

**PvE bashing curing profile** (`ataxia/ataxia/008_Bash_Curing_Profile.lua`, v4.7.172): the
default table (`001_Default_Curing_Prios.lua`) is tuned entirely for PvP, which loses bashers.
Its stated reason named two contended balances that the PvP ordering spends on afflictions that do
nothing to a denizen. **The first is WRONG: potash/moss does NOT share the eating balance.** It has its own
clock (settled 2026-11-07, `kb/CONFLICTS.md` #11, now Resolved): in our Serpent spar all 4 of Saibel's potash
eats fell inside her herb eat-to-eat, one 0.001 s after a magnesium (`kb/raw/logs/ours/2026-11-07_164635_Saibel.log`
rows 415, 418), and her herb eats stayed 1.506 s or more apart around them; Mystor's client already timed moss on its
own `[Moss Recov]`, and an Apostate ate plumbum and potash in the same second. So moss costs the basher no cure-mineral.
The second stands: **mending/restoration shares the SALVE balance with crackedribs/fractures/traumas**. So the PvE table
inverts it — cure-channel blockers (anorexia/slickness/paralysis) > limbs at 4-6 (arms gate
the attack, legs gate every escape) > damage math > salve competitors parked at 20 > junk
mental spray parked at 25. It also **re-flattens the PvP burn escalation** (`burning4`/`burning5`
back to the base): burning is salve-cured, so the PvP `burning5 = 2` -- which exists because broken
head + burning 5 IS Damnation -- would outbid every limb for mending, and a denizen cannot perform
Damnation. Held in a server-side `bash` curingset so the swap is ONE command
rather than ~55 throttled pushes (~15s). Switched on `"basher enabled"` / `"basher disabled"`;
opt-in via `aconfig bashcuring install`. A priority at/above `ataxiaBashProfile.PARKED` (20)
means SSC will not cure it, so it stays up for the whole fight — **anything testing
"affliction-free" must treat a parked aff as not-an-affliction** (see `S._afflicted` in
mnemosyne/009, whose recovery hover would otherwise never land). Full detail in
`memory/curing.md`.

**Manual Queue:**
| Command | Description |
|---------|-------------|
| `CURING QUEUE ADD <cure>` | Add manual cure to queue |
| `CURING QUEUE LIST` | List queue contents |
| `CURING PREDICT <aff>` | Tell system you have an affliction |
| `CURING PRIOAFF <aff>` | Temporarily prioritise an affliction |

**Example Pattern (Ataxia style):**
```lua
ataxia.afflictions = ataxia.afflictions or {}

local function affsAdd()
  local aff = gmcp.Char.Afflictions.Add.name
  ataxia.afflictions[aff] = true
  raiseEvent("aff gained", aff)

  -- Special handling
  if aff == "amnesia" then
    send("touch flaws")
  elseif aff == "aeon" then
    send("curing batch off")
  end
end

registerAnonymousEventHandler("gmcp.Char.Afflictions.Add", affsAdd)
```

#### The equilibrium watch (2026-12-07)

`ataxia_eqWatchTick` (`ataxia/014_Balance_Timers.lua`), called on every GMCP `Char.Vitals`
(`update_stuff/004_ataxia_Vitals_Update.lua`, in `pcall`), in and out of the tower.

- **Why.** In a Mnemosyne wade (`kb/raw/live/2026-12-07_disrupted_eq_stuck_margam.txt`) a blackout ended with
  equilibrium down; `004_Aff_gains_losses` sent `curing predict disrupted` and SSC concentrated once. From 12:35:17
  the equilibrium stayed down three minutes, and nothing of ours noticed. Only the maintainer's own `diag` at
  12:38:18 was followed by "You begin intense concentration to restore your equilibrium." (the line of
  CONCENTRATE; no trigger of ours sends it on "You must regain equilibrium first.", searched in `src_new`, so
  that one is SSC's or the game's, UNVERIFIED which). The maintainer: "We didnt notice EQ never came back and
  didnt try and figure out why". Disrupted "will keep you permanently off of equilibrium"; its only cure is
  CONCENTRATE (`kb/afflictions/database.md`, `disrupted`).
- **When it runs.** Only on a GMCP `Char.Vitals` update (every prompt). It has no timer of its own: when the
  game sends no prompt, it does not run and nothing retries.
- **The bound.** A game cost line of ours ("Equilibrium used: 1.53s.", trigger Recovery Used ->
  `ataxia_noteRecovery`) that ends after the loss began: its time + 3 s. A loss with no such line: 10 s (the
  longest cost line in `kb/raw` is 6.25 s). No cost line seen at all this session: 30 s, because CONFIG
  SEEBALANCES is OFF by default (`002_Check_For_Any_Missing_Variables.lua`, `ataxia.settings.seebalances = false`;
  `login/001` sends `config seebalances yes` only when it is on). A long action of ours (base costs of 10 and
  20 s exist in `kb/classes`) prints its own line and moves the bound.
- **The loss ends on the game's line.** "You have recovered equilibrium." (`balances/007_EQ` ->
  `ataxia_eqWatchRecovered`) ends it, as eq "1" in GMCP does: a queued attack runs right after that line with
  no prompt between (the raw file, Part B), so GMCP may never show eq up between two rounds.
- **What it does.** `concentrate`, at most 3 tries, 5 and 10 s apart; each try one `[cure] EQ STUCK` line and one
  decision row (`eq watch`). The line says "the cure of disrupted" only when `ataxia.afflictions.disrupted` is
  set; else "unexplained, in case we are disrupted". After the third, one line that says to `diagnose`; when
  the equilibrium returns, `EQ BACK` with the time. Paused: no send, one line. Dead: nothing. Every return
  names its reason. It does not DIAGNOSE (that spends the equilibrium an escape may be waiting for). A fault of
  the watch is said once by the vitals handler. The state is `ataxiaTemp.eqWatch`, cleared at load and at each
  login (`gmcp.Char.Name`, handler id `ataxiaTemp.eqWatchLoginH`).
- **Never over a running CONCENTRATE.** "You begin intense concentration to restore your equilibrium."
  (`curing_bals/015_Concentrate_Begun`, ours, SSC's or by hand) holds the watch 4.5 s (its cost, 1.53 s OURS in
  the raw file, + 3). And when trigger 348 ("You are already concentrating on regaining equilibrium.") comes
  within 3 s of the watch's own CONCENTRATE, `ataxiaBasher_onConcentrateLine` holds its `cq all` + DIAGNOSE:
  SSC's belief is not wrong then, and the `cq all` would wipe the queued step or attack.
- **Not seen live yet:** what the game answers to CONCENTRATE when we are not disrupted.
- Tests: `src_new/tests/test_eq_watch_2026_12_07.lua`.
