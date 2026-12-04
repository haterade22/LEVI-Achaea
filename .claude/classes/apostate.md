# Apostate

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction | Damage
- **Difficulty**: Medium
- **Lock Affliction**: Voyria (blocks immunity elixir sip, cured first by Demon Syphon)

## Skills
```
Evileye: Gaze-based affliction application (delivers ALL lock afflictions)
Necromancy: Death magic, corpse manipulation, and Daegger Hunt
Apostasy: Demon summoning (Baalzadeen) and unholy powers
```

Costs on this page are BASE (the game's records, `kb/raw/abadmin/`) unless a line names a player. Ours in equilibrium: base x `ataxia_eqFactor` (the Aldar
Diadem x0.85): FEED 5.00 -> 4.25 s, BELCH 4.00 -> 3.40 s, DISFIGURE 3.00 -> 2.55 s.

## Core Combat Mechanics
```yaml
combat_style: "Affliction-heavy momentum-based class"

evileye_afflictions:
  description: "Can deliver ALL lock afflictions via Evileye alone"
  lock_affs: [asthma, anorexia, paralysis, impatience]
  slickness_note: "Only SICKEN gives it, and only with manaleech up: manaleech first, then slickness, then damage (record 102)"
  kelp_curses: [asthma, clumsy, weariness, sensitivity]   # only an eaten kelp or aurum cures these; focus does not
  goldenseal_curses: [impatience, stupid, dizzy, epilepsy]  # focus also cures all but impatience, and impatience blocks focus
  balance: "BALANCE, not equilibrium: STARE 1.90 s, DEADEYES 2.30 s for two. It needs equilibrium UP, so an equilibrium spend delays it"
  shields: "TRUESTARE: a magical shield does not stop an evileye (record 113). CURSEWARD does, until BREACH"

instakill:
  name: "Catharsis"
  condition: "Target at 50% mana or below"
  counter: "Prioritize sipping mana over health"

passive_cure:
  name: "Demon Syphon"
  tick: "Every 12 seconds (Mystor's log, 2026-10-11)"
  priority: "Always cures voyria FIRST if present"
  counter: "Time voyria application to land right after syphon tick"
```

## Daemonic Entities
```yaml
baalzadeen:
  description: "Primary demon companion, always with Apostate"
  abilities:
    syphon: "Passive cure every 12 seconds (exactly 12 in Mystor's log, 2026-10-11; passive_syphon = 12.0)"
    restore: "Heal Apostate's health and mana (uses balance)"
    apathy: "Apostate takes no damage for 10 s, then 60% of the total in one blow (record 190)"
    trace: "Track target's movements (useful vs serpents)"
    strip: "Remove defenses"
    sear: "Fire damage"
    beckon: "Pull targets from adjacent rooms"
    catharsis: "Instakill at 50% mana"
  notes: "All abilities consume Baalzadeen's health"

bloodworms:
  description: "Summoned in room and adjacent rooms"
  afflictions: [masochism, dizziness, damage]
  trigger: "Activates when you are UNDEAF"
  counter: "Keep deafness up"

fiend:
  description: "Bleeding-focused entity (mutually exclusive with Nightmare/Daemonite)"
  effects:
    - "Applies bleeding"
    - "Applies haemophilia"
  synergy: "Combines with Daegger Hunt for massive bleed"
  danger: |
    Low bleeding builds up, then haemophilia applied.
    When you cure haemophilia, you've built up 600+ bleeding.
    Clotting drains mana significantly -> Catharsis range.
  counter: "Curseward or leave room when bleeding exceeds 500"

nightmare:
  description: "Sleep-focused entity (mutually exclusive with Fiend/Daemonite)"
  afflictions: [hypersomnia, dementia, hellsight]
  kill_route: "Opens sleep lock potential (rarely used, unreliable)"
  counter: |
    Put metawake up when afflicted with hypersomnia (if not low mana).
    Drop metawake when hypersomnia cured.
    Warning: Metawake has high mana drain.

daemonite:
  description: "Hinder-focused entity (mutually exclusive with Fiend/Nightmare)"
  effect: "Throws you off balance periodically"
  usage: "Mostly used as group combat hinder"
  counter: "Leave room"
```

## Kill Routes

### Primary Kill: Catharsis (Mana Kill)
```yaml
type: execute
summary: Drain mana to 50%, then Catharsis for instant kill

prerequisites:
  - Target must be at 50% mana or below
  - Baalzadeen must be present

steps:
  1: "Apply afflictions via Evileye to pressure curing"
  2: "Use Fiend + Daegger Hunt for bleeding pressure"
  3: "Target clots bleeding, draining mana"
  4: "Apply manaleech for additional mana drain"
  5: "When target at 50% mana, CATHARSIS <target>"

notes: "Primary kill method - always watch target's mana"
```

### Alternative Kill: Affliction Lock
```yaml
type: affliction
summary: Use Evileye to deliver all lock afflictions

steps:
  1: "Apply asthma via Evileye (blocks smoking)"
  2: "Apply anorexia via Evileye (blocks eating)"
  3: "Apply manaleech (required for slickness delivery)"
  4: "SICKEN again: slickness (blocks applying). With anorexia in the same round, as Pharaus did"
  5: "Apply paralysis via Evileye (blocks tree)"
  6: "Apply impatience via Evileye (blocks focus)"
  7: "Apply voyria for class-specific lock"
  8: "Damage to death or Catharsis"

required_afflictions:
  - asthma: "blocks smoking"
  - anorexia: "blocks eating"
  - slickness: "blocks applying (needs manaleech first)"
  - paralysis: "blocks tree"
  - impatience: "blocks focus"
  - voyria: "blocks immunity, but cured first by Syphon"
```

The order behind asthma that killed (Pharaus, ANOTHER PLAYER): impatience, manaleech, then anorexia with SICKEN, 7.1 s from asthma to the softlock. See
"Tempo" below.

### Alternative Kill: Corrupt Burst
```yaml
type: damage
summary: Stack afflictions then Corrupt for massive damage

prerequisites:
  - Target must have many afflictions
  - Works best with Int spec (Grook Apostates)

steps:
  1: "Stack afflictions via Evileye and entities"
  2: "Include afflictions from allies if in group"
  3: "CORRUPT <target>"
  4: "Damage scales with TOTAL afflictions (not just Evileye)"
  5: "Follow up with Catharsis if not dead"

mechanics:
  - "Removes only Evileye-given afflictions"
  - "Damage scales based on ALL afflictions target has"
  - "Example: 5 Evileye affs + 3 entity affs = damage scales on 8"

notes: "Risky but viable, especially for Int spec Grook Apostates"
```

### Alternative Kill: Bleed Out (Fiend + Daegger)
```yaml
type: damage
summary: Stack bleeding through Fiend and Daegger Hunt

steps:
  1: "Summon Fiend"
  2: "Use Daegger Hunt for additional bleeding"
  3: "Fiend applies haemophilia to prevent clotting"
  4: "Bleeding builds rapidly"
  5: "Target dies to bleed or mana drain from clotting -> Catharsis"

notes: "Synergy between Fiend and Daegger Hunt is very effective"
```

## Tempo

**The maintainer's rule (2026-12-03, PLAYER, `kb/raw/players/apostate-tempo-user-2026-12-03.txt`): paralysis is the SECOND curse,** "so it slows down their
offense to cure, everything in Achaea is timing and correct decision making, if I can slow you down just .01 I may throw off your kill path". Our engine does
so (`apostate.selectSecondaryCurse`), and it stays so.

What the logs show (three Apostates, no log of ours; the numbers and their rows are in
[the two Apostates](../../kb/combat/fights/2026-11-01_claes_two-apostates_LcJC-rJ5_WO7tC3kL.md) and
[foundations, "Tempo"](../../kb/mechanics/foundations.md#tempo-what-a-delay-buys)):

- **Paralysis is a tempo piece, not a filler.** It costs the target a herb and moves the target's next attack by about 0.9 s (median, nine logs of one Runewarden).
- **The second place is the safe one.** While WE are clumsy, the first curse of a DEADEYES fails and the second never does (25 of 25). With paralysis second, a
  clumsy round still slows the target, and the lock piece is what we lose. Agathon and Proficy played it so. Pharaus, who won, mostly put paralysis FIRST and the lock piece
  in the safe place. That fight had one failed curse in 20 rounds, so it does not prove that order.
- **Cure your own clumsiness before the lock window.** Clumsiness took the first curse in 6 of the 21 rounds that Proficy began with asthma on the target.
- **Asthma opens a short window: send only lock pieces in it.** On Claes it lasted a median of 2.7 s (Proficy, 17 times), so about one round. Pharaus went impatience,
  manaleech, anorexia + slickness and had the softlock in 7.1 s. Proficy sent impatience, weariness and stupidity again, never slickness or anorexia, and lost.
- **Your own delay is worth a herb to the target.** When Proficy's gap to the next DEADEYES was over 2.6 s, Claes ate two or more herbs in 67% of the rounds. At 2.15 s or less
  it was 23%. So each equilibrium rider has a price:

| Command | Equilibrium, BASE / ours | What it does to the next DEADEYES |
|---|---|---|
| DISFIGURE (disloyalty, a smoke cure like manaleech and slickness) | 3.00 / 2.55 s | to 2.65 and 2.83 s in the log (n=2, ANOTHER PLAYER), against about 2.0 s. Worth it with asthma on, once for each asthma. Our engine sends it once, with the asthma |
| DEMON STRIP | 1.80 / 1.53 s | fits inside the 2.30 s |
| BELCH | 4.00 / 3.40 s | costs more than a round. Not in a duel |
| FEED | 5.00 / 4.25 s | costs about two rounds |

**Speed against others.** An Apostate's round is about 10% slower than a Serpent's (DEADEYES 1.95-2.04 s, DSTAB 1.83 s, both ANOTHER PLAYER's medians, [clocks](../../kb/mechanics/clocks.md)), and
paralysis uses one of the two places in most rounds (109 of 130 for Proficy). In return a shield does not stop it (TRUESTARE, record 113), rebounding should not stop it (a gaze is no weapon; inferred, not tested), and most of its other
pressure is passive (nightmare, bloodworms, daegger).

**Against a class that prepares limbs.** Afflictions are gone seconds after the target leaves, and limb damage stays, so the target can hit, leave and come back. It is
no lost matchup: the same sword-and-board Runewarden lost to Pharaus in 49 s and beat Proficy in 403 s. What we have against the walk: DEMON BECKON (next room only) and the hands of the grave.
Finish inside the first asthma window that holds, because a long fight is the other side's plan.

**Open in our engine (seen 2026-12-03, not changed):**
- **Our round is lost while we are paralysed.** `apostate.dispatch` builds it and does not send it, so it waits for the next key press after the cure. Do not only delete that
  guard: the round is a `;` chain, Mudlet splits it, and only its first command is a queue entry. The bare DEADEYES behind it would be refused, without a line. The correction
  is to send the attack as ONE queue entry, as the Magi does since v4.7.559 ([balance-and-queueing](../../kb/mechanics/balance-and-queueing.md), "A spell that waits in the
  queue loses no time"): `freestand` waits for paralysis by itself, and the entry fires 0 to 2 ms after the recovery, where a key press took 0.13 to 0.28 s. No log of ours
  shows an Apostate round, so it needs a spar first. `depthswalker.dispatch` has the same guard and the same kind of chain.
- Our trigger 462 records each curse on our own stare line. The line can also come before a clumsy failure, so the tracker can believe in a lock piece that did not land
  ([CONFLICTS](../../kb/CONFLICTS.md) #86).

## What the developers say
- "apostate just doesn't really have a thing its missing that doesn't also tip it over the edge into crazy territory" (classlead #34, rejected; the same text agrees that the
  daemonite "just isn't very good").
- The nightmare "is very strong" (#240), and DISFIGURE "is very strong against certain classes" and stays (#284).
- So a report that says "Apostate is too slow" has little chance. A narrow one, for example on the daemonite, has more. Three of the four filed reports on its attack
  abilities ask for less (#114, #240, #284), and one asks for more (#34). Look them up with `tools/kb_classleads.py show <number>`.

## Offensive Abilities
```yaml
# Evileye
evileye:
  skill: Evileye
  balance: "balance, 1.90 s (STARE) or 2.30 s (DEADEYES, two curses). Paralysis stops it without a line"
  effect: "Apply affliction via gaze"
  syntax: "STARE <target> <curse> / DEADEYES <target> <curse> <curse>"
  curses:   # the word to type, where it is not the affliction's name
    - asthma, anorexia, paralysis, impatience, manaleech, weariness, sensitivity, vertigo, dementia, epilepsy
    - clumsy: clumsiness
    - stupid: stupidity
    - dizzy: dizziness
    - reckless: recklessness
    - vomiting: nausea
    - plague: voyria
    - sicken: "manaleech, then slickness"
    - sleep: "strips insomnia, then puts the target to sleep"
    - breach: "breaks a curseward"
    - bleed: "bleeding (record 85 names no haemophilia)"

# Necromancy
daegger_hunt:
  skill: Necromancy
  balance: "eq, 4.00 s"
  effect: "Causes bleeding, synergizes with Fiend"
  syntax: "DAEGGER LEVITATE, then DAEGGER HUNT <target>"
  notes: "A pass each 3 s, 12 passes, many miss (Agathon 18 hits of 43). Rebounding hinders this slightly"

soulspear:
  skill: Necromancy
  balance: "balance, 6.00 s"
  effect: "A spear made from an adventurer's corpse, thrown in a direction"
  syntax: "EVOKE SOULSPEAR FROM <target corpse> / THROW SOULSPEAR AT <target> <direction>"

# Apostasy
summon:
  skill: Apostasy
  balance: "eq, 4.00 s each"
  effect: "Summon daemonic entity"
  syntax: "SUMMON <entity>"
  entities: [baalzadeen, bloodworms, fiend, nightmare, daemonite]

catharsis:
  skill: Apostasy
  balance: "eq, 4.40 s, and 1000 Baalzadeen health"
  effect: "Instant kill below 50% mana"
  syntax: "DEMON CATHARSIS <target>"
  notes: "Main execute - watch target mana!"

corrupt:
  skill: Apostasy
  balance: "eq, 3.00 s, and 200 Baalzadeen health"
  effect: "Massive damage based on affliction count"
  syntax: "DEMON CORRUPT <target> [affliction]"
  notes: "Removes Evileye affs, damage scales on ALL affs"

beckon:
  skill: Apostasy
  balance: "eq, 4.00 s, and 300 Baalzadeen health"
  effect: "Pull targets from adjacent rooms"
  syntax: "DEMON BECKON [<target>]"
  blocked_by: [offbalance, prone, being_blocked]
  notes: "Can beckon everyone or specific target"

gravehands:
  skill: Necromancy
  balance: "BALANCE in the game (the maintainer, 2026-09-25), although the record says 3.00 s of equilibrium"
  effect: "Strong movement hinder"
  syntax: "SUMMON HANDS OF THE GRAVE"
  counters: [evade, swing, aerial, "move 2 rooms away"]
```

## Defensive Abilities
```yaml
demon_syphon:
  skill: Apostasy
  effect: "Passive cure every 12 seconds"
  priority: "Always cures voyria FIRST"
  notes: "Time voyria to land right after syphon"

apathy:
  skill: Apostasy
  effect: "Take no damage for 10 s, then 60% of the total when it ends"
  syntax: "DEMON APATHY"
  notes: "Trades immediate damage for reduced total"
```

## Passive Cures
```yaml
demon_syphon:
  cures: [various, voyria_first]
  tick: "Every 12 seconds"
  notes: "Always prioritizes curing voyria first"
```

## Limb Strategy
```yaml
enabled: false
notes: "Apostate is affliction/mana-based, not limb-based"
```

## Bashing (PvE)

The basher's round (`ataxiaBasher_apostateBashing`, basher/002). Since v4.7.553 the belch and the
soulstorm are NOT in it: each is its own round, alone, before it (`ataxiaBasher_riderRound`, basher/001;
`.claude/projects/basher/README.md`, "Rider rounds"):

```
belch                                    <- its own round at 2+ denizens (Dead Breath, basher/014)
soulstorm <t>                            <- its own round, once per soul (Deathtempest)
[deathaura;]                             <- boon-gated (Necrotic Aura)
[<battlerage>;] deadeyes <t> bleed bleed  <- the balance swing -- OR, on its round,
[<battlerage>;] summon hands of the grave <- Army of the Dead, which takes the balance instead
```

**Balance vs equilibrium** (user, 2026-09-24: *"Soulstorm takes eq and deadeyes take balance"*): the
swing spends balance; the belch and the soulstorm spend equilibrium. They rode the same round until
v4.7.553, but that was never free: deadeyes needs equilibrium up, so it waited for them (`kb/mechanics/balance-and-queueing.md`, "An equilibrium rider is not free").
The storm's cost against a denizen is "greatly reduced", which is why the pair looked like one balance.
**Gravehands takes BALANCE** (user, 2026-09-25 -- its AB block says equilibrium, and v4.7.347 believed
it), so on its round the summon REPLACES the swing, exactly like the Infernal's Tyranny. They do
not gate each other either (user: *"belch doesnt matter, shouldnt be a criteria. They are two seperate
attacks"*).

| Boon | Flag | What the basher does |
|---|---|---|
| Dead Breath | `mnemDeadBreath` | `belch` at 2+ denizens, 5s; 200 mana + 10% max, 50% mana floor; a FOULED room ("...cough and sputter...", trigger 779) is held 15s and forgotten on leaving |
| Deathtempest | `mnemDeathtempest` | `soulstorm <t>` ONCE PER DENIZEN (profane is a debuff on the mob); confirmed by 780, "still profanes" (781) = already done |
| Army of the Dead | `infArmyOfDead` | `summon hands of the grave` once per room at 2+ denizens (1 with Resourceful/Graveborn); 350 mana + 40% floor (25% with Graveborn); ONE retry if the cast line (782) never confirmed; the room record is cleared at each ripple (room numbers are reused) |
| Graveborn (combo: AotD + Maliceborn + Necrotic Aura) | `mnemGraveborn` | gravehands in EVERY room: the hands become a 15s engine while we stand in them; essence floor 10% (Maliceborn refunds 5% per kill) |
| Necrotic Aura | `infNecroticAura` | keeps the `deathaura` defence up, every branch (a defence is not an attack) |

**Settled (v4.7.354):** the question here was whether a belch round could also carry the summon.
It can -- they spend different resources. The real collision was the one nobody asked about: the
summon and `deadeyes` both spend balance, so v4.7.347-353 chained the summon ahead of the swing and the
swing was refused on every gravehands round.

**The lines all wrap.** The user's server wraps at 119-124 columns, and three of these lines are
longer: the gravehands cast (148), the belch refusal (128), the soulstorm cast (114 + the mob's name).
Each trigger matches an EARLY first-person phrase (v4.7.351); the gravehands one never fired before
that, so every room's summon was cast twice. Highlights: belch goldenrod, soulstorm medium_orchid,
gravehands cadet_blue, each with a short anchored tail pattern so the wrapped row is coloured too.

**Our Baalzadeen** is an own-denizen (`ataxiaBasher.ownDenizens`) -- it was in the default seed but not
the backfill until v4.7.348, and it inflated the swarm count. Tests: `test_basher_apostate_riders.lua`,
`test_basher_deadbreath.lua`, `test_trigger_wrap.lua`.

## Fighting Against This Class
```yaml
priority_cures:
  - paralysis: "Cure first to maintain offensive pressure: it moves our next attack by about 0.9 s, and it lands in most rounds"
  - asthma: "Critical for smoking ability"
  - manaleech: "Prevents slickness delivery + drains mana"
  - slickness: "Restore salve application"
  - anorexia: "Restore eating ability"
  - haemophilia: "Prevent bleed buildup (cure before 500+ bleeding)"

dangerous_abilities:
  - catharsis: "INSTANT KILL at 50% mana - prioritize mana sipping!"
  - gravehands: "Strong movement hinder"
  - corrupt: "Massive burst damage based on affliction count"
  - fiend_daegger: "Bleed + haemophilia combo"
  - beckon: "Pulls from adjacent rooms"

avoid:
  - "Being below 50% mana (Catharsis range)"
  - "Letting bleeding build above 500 with haemophilia"
  - "Being undeaf near bloodworms"
  - "Standing in gravehands when you can escape"
  - "Having too many mental afflictions vs Int spec Apostate"

slow_them_down: |
  Paralysis stops DEADEYES completely, and the Apostate sees no line for it. Agathon was silent for 2 to 9 s after a nervestrike.
  Clumsiness takes the first curse of the pair, and that is usually the lock piece. Proficy lost 19 of 130 rounds' first curses to it.
  Each extra second between two rounds gives us one more herb: spend it on asthma while asthma is on.

use_instead_of_shield: |
  CURSEWARD is better than shield when close to lock: the evileye goes through a magical shield (TRUESTARE, record 113).
  Shield is not useless but well-timed curseward hinders more.
  Lower paralysis priority when curseward is up.

escape_strategy: |
  Gravehands counter: Evade, Swing up into trees, Aerial, etc.
  Normal movement has low success chance but try anyway.
  Once out, move 2 ROOMS away to avoid Beckon (only works adjacent).

rebounding: "Keep rebounding up - hinders Daegger Hunt slightly"

disloyalty: |
  If stacked properly (behind asthma), disloyalty can disrupt
  their entity-dependent offense significantly. The developers want it so: "the major weakness of all
  powerful passive entities: disloyalty" (classlead #240). When WE are the Apostate, our curing puts it
  right after aeon and slickness (v4.7.563, `alchemist.md`, "when_we_are_the_alchemist").

recommended_strategy: |
  PRIORITIZE SIPPING MANA over health - Catharsis kills at 50% mana!
  Keep deafness up to avoid Bloodworm afflictions.
  Cure paralysis first to maintain pressure.
  Watch for asthma + manaleech combo (slickness incoming).
  Curseward when close to lock instead of shield.
  If bleeding builds with haemophilia active, curseward or flee.
  Move 2 rooms away when escaping gravehands to avoid beckon.
  Time voyria application right after Demon Syphon tick (12 s).
```

## Implementation Notes
```
Triggers to watch for:
- "Summoning up the curse of X, you stare at T" - our own curse (462_NEW_DEADEYES.lua)
- "X stares at you, giving you the evil eye." - Evileye affliction incoming (the line in three logs)
- "A frustrated frown crosses the face of X." - X is clumsy, and the first curse failed (425_Clumsiness_-_Missed_Attacks.lua)
- "X curses you with the visage of a rotting corpse." - DISFIGURE
- "A fiendish * appears" - demon summoned
- "A demonic crimson glow emanates from X." - Syphon, the passive cure tick (12 s cycle)
- "Gravehands burst from the ground" - movement hinder
- "beckons" - being pulled from adjacent room
- "corrupts you" - massive damage incoming
- "catharsis" - instant kill attempt (check mana!)
- "Bloodworms" - keep deafness up
- Fiend bleeding messages
- Daegger Hunt bleeding messages

Deadeyes Curse Mappings (462_NEW_DEADEYES.lua):
- clumsy → clumsiness
- stupid → stupidity
- dizzy → dizziness
- plague → voyria
- sicken → manaleech (first), slickness (if manaleech present)
- vomiting → nausea
- reckless → recklessness
- paralysis → paralysis
- sleep → hypersomnia
- bleed → haemophilia (what the trigger records; the game's record says only bleeding, not confirmed)

GMCP considerations:
- Track gmcp.Char.Afflictions for current affs
- CRITICAL: Track gmcp.Char.Vitals.mp for Catharsis threshold
- Demon presence via room items
- Bleeding amount tracking important

Edge cases:
- Evileye spends balance and needs equilibrium; entity orders vary
- Demon Syphon ALWAYS cures voyria first (12 s tick)
- Slickness requires manaleech to be present first
- Corrupt removes only Evileye afflictions but damage scales on ALL
- Beckon blocked by offbalance, prone, or being blocked
- Beckon only works on adjacent rooms - move 2 away to escape
- Curseward > Shield when near lock
- Apathy: No damage for 10 s, then 60% of total at end
- Fiend/Nightmare/Daemonite mutually exclusive (only one in room)
- Bloodworms only trigger when undeaf

Catharsis Threshold:
- INSTANT KILL at 50% mana
- Always prioritize mana sipping
- Clotting bleeding drains mana significantly
- Watch for Fiend + Daegger bleed -> clot -> mana drain -> Catharsis
```

---

## CC_Apostate System (015_CC_Apostate.lua)

### Architecture
The Apostate offensive system was consolidated into a single `apostate` namespace following the Blademaster pattern. `015_CC_Apostate.lua` is the **sole** file in the apostate script dir — there are no 001-014 files. Everything (namespace, state, V3 routing, curse engine, attack builder, dispatch, backward-compat wrappers, and daemon utilities) lives inside 015.

### File Map
| File | Purpose |
|------|---------|
| `015_CC_Apostate.lua` | Complete unified system — namespace, state, V3 routing, curse engine, attack builder, dispatch, backward-compat wrappers (from `leviclumsapo` on), daemon utilities (from `bloodworm` on). The only file in the dir. This page names functions, not lines: the line anchors of 2026-01 were all wrong by 2026-12. |

### Entry Point
```lua
apostate.dispatch()
-- 1. Validate target exists and is in room
-- 2. Check for aeon (don't act)
-- 3. Rebound hold gate (reboundHold.gate)
-- 4. Initialize pm (target mana) if not set
-- 5. Select curses via dual-slot engine
-- 6. Reset disfigure flag when asthma is no longer a curse
-- 7. Build attack (pre + main + post)
-- 8. Ensure baalzadeen is summoned (dedup via baalzadeenSummoned flag)
-- 9. Check for paralysis (don't send if paralyzed)
-- 10. Assemble and send via queue addclearfull freestand
-- 11. Start asthma confirm timer if manaleech was delivered (V3)
```

### Namespace & State
```lua
apostate = apostate or {}
apostate.state = {
  mode = "lock",              -- "lock", "corrupt", "vivisect", "sleep", "group", "mental"
  corrupted = false,          -- corrupt has been fired (awaiting catharsis)
  lastCorruptTime = 0,        -- corrupt cooldown tracking
  daeggerhere = false,        -- daegger summoned
  freshblood = false,         -- fresh blood available for bloodpact
  fiendthing = "nightmare",   -- preferred lesser daemon
  wantDisloyalty = false,     -- disfigure toggle
  disfigureSent = false,      -- disfigure spam protection (once per asthma round)
  disfigureTrigger = nil,     -- one-shot tempTrigger ID for disfigure on deadeyes text
  pendingDisfigure = false,   -- flag: disfigure should fire with next deadeyes
  asthmaConfirmTimer = nil,   -- timer: confirm asthma if target doesn't smoke after manaleech
  baalzadeenSummoned = false, -- summon sent, awaiting GMCP confirmation (prevents spam)
  partyrelay = true,          -- relay to party
}

apostate.config = {
  corruptThreshold = 0.7,   -- V3 probability threshold for corrupt consideration
  lockThreshold = 0.3,      -- V3 threshold for "has affliction"
  catharsisThreshold = 50,  -- mana % for catharsis execute
  sapThreshold = 60,        -- mana % for sap consideration
  debugEcho = false,        -- enable debug output
}
```

### Kill Routes (6 Modes)
| Mode | Command | Description |
|------|---------|-------------|
| **lock** | `apostate.setMode("lock")` | DEADEYES curse delivery with kelp stack + asthma-conditional branching toward truelock |
| **mental** | `apostate.setMode("mental")` | Flood goldenseal/lobelia mentals: impatience → stupid → dizzy → vertigo (all 25% deliver-once), paralysis-first on curse 2; transitions to lock selectors once `mentalReady()` (impatience 100% + 2 of stupidity/dizziness/vertigo at 25%). `selectPrimaryCurseMental` and `selectSecondaryCurseMental`, routed in `selectCurses` |
| **group** | `apostate.setMode("group")` | Pure lock pieces only — no hinder (clumsiness/weariness), no probability gates |
| **corrupt** | `apostate.setMode("corrupt")` | Stack afflictions → `demon corrupt` for damage / catharsis setup |
| **vivisect** | `apostate.setMode("vivisect")` | Truelock → prone → shrivel 4 limbs → vivisect |
| **sleep** | `apostate.setMode("sleep")` | Wrapper-only mode (`levisleepapo()`); `selectCurses()` has **no** sleep branch, so it falls through to the lock curse selectors (no hypersomnia/sleep-specific curse logic) |

### Dual-Slot Curse Priority Engine
DEADEYES delivers 2 curses per action (2.3s balance). Each slot has an independent priority chain.

**Curse 1 (`selectPrimaryCurse`)** — Truelock chain with asthma-conditional branching:
```
Without asthma (prob < 33%):
  clumsiness (if < 33%) → weariness (if < 33%) → asthma
  Kelp stack: both clumsy + weariness must stick before asthma.
  Both are kelp-cured → forces 2 kelp eats before asthma can be cured.

With asthma (prob >= 33%):
  manaleech → impatience → sicken (slickness, gated by impatience)
  → anorexia (gated by slickness) → weariness
  → class lock affliction → plague (voyria fallback)
  Skip clumsiness entirely — lock speed over hinder pressure.
```

**Curse 2 (`selectSecondaryCurse(c1)`)** — Paralysis-first, fill missing lock pieces:
```
anorexia+sicken pairing (when c1 == "anorexia", pair with sicken
  unless both slickness AND paralysis are confirmed at 100%)
→ paralysis → asthma → manaleech (gated by asthma >= 33%)
→ impatience → sicken (gated by impatience + asthma >= 33%)
→ anorexia (gated by slickness) → weariness
→ class lock affliction → plague fallback
```

**Key rules:**
- Curse 2 never duplicates curse 1 — the `c1` parameter is checked at every step
- Sicken cascade: delivers `paralysis → manaleech → slickness` in order based on what target has
- Manaleech is smoke-cured — only delivered when asthma probability >= 33%
- Anorexia only delivered after slickness (no point blocking eating if they can still apply salves)
- Slickness delivered via sicken, gated behind impatience (blocks focus cure of anorexia)

**Group Mode (`selectPrimaryCurseGroup` / `selectSecondaryCurseGroup`):**
```
Curse 1: impatience → asthma → manaleech → sicken (slickness) → anorexia → class lock → plague
Curse 2: [anorexia+sicken pairing] → paralysis → fill remaining in same order
No probability gates, no hinder afflictions — pure lock pieces for coordinated group combat.
```

**Orchestrator (`selectCurses`):**
- Curseward detected → breach + secondary (all modes)
- Truelock >= 70% → class lock aff + secondary (all modes)
- Group mode → group curse selectors (no hinder)
- Mental mode → mental curse selectors (goldenseal/lobelia flood, then transition to lock: `apostate.mentalReady` wants impatience certain by `isAffCertainV3` and 2 of stupidity, dizziness, vertigo at 25%+)
- Lock mode → lock curse selectors (asthma-conditional branching)
- No `sleep` branch — sleep mode uses the default lock selectors.

**Class-lock curse mapping:** at every class-lock selection point the class affliction from `getLockingAffliction()` is passed through `toEvileyeCurse()` / `EVILEYE_CURSE_MAP`, which translates `paralyse` → `paralysis` (Jester/Occultist/Shaman) to match the Evileye curse name.

### Disfigure Integration
Disfigure is **NOT** inlined with `;`. The code deliberately avoids `;` (a server-side `;` would consume EQ before deadeyes fires: see the comment in `apostate.buildAttack`). Instead, on an asthma round `buildAttack` sets `pendingDisfigure`, and after the queued DEADEYES is sent, `dispatch()` arms a **one-shot `tempTrigger`** on the literal game text `"curse of asthma"` that then sends `disfigure <target>` and self-kills:
- Only in lock (or mental) mode, once per asthma round (`disfigureSent` flag)
- Acts as an **asthma probe**: if target smokes before next balance, asthma was cured → skip manaleech
- If they don't smoke → asthma confirmed → safe to push manaleech next round
- Flag resets and the stale trigger is killed when asthma is no longer selected as a curse (`apostate.dispatch`); trigger is also killed on mode change (`apostate.setMode`)

### Asthma Confirmation Timer (V3)
When manaleech is delivered and asthma probability is between 0 and 1.0:
- Start 2.5s timer
- If target doesn't smoke within 2.5s → `collapseAffPresentV3("asthma")` confirms asthma
- Rationale: manaleech is smoke-cured; if they can't smoke to cure it, asthma is blocking smoke

### Lock Progression
```
softlock  = asthma + anorexia + slickness
hardlock  = softlock + impatience
truelock  = hardlock + paralysis
classlock = truelock + voyria (class lock aff)
```

### Attack Builder Priority
Kill condition checks in order:
1. `needVivisect()` — All 4 limbs broken → vivisect
2. `needShieldStrip()` — Catharsis/corrupt ready but target shielded → demon strip
3. `needTrample()` — Truelocked + target prone → trample
4. `needCatharsis()` — Target mana below `catharsisThreshold` → demon catharsis
5. `needCorrupt()` — Corrupt damage >= assessed health, or pushes mana to catharsis range
6. Corrupt followup — Corrupt already fired + no shield → demon catharsis
7. `needShrivel()` — Vivisect mode, truelocked, prone, limbs remaining → shrivel next limb
8. Default: DEADEYES dual-curse delivery (arms `pendingDisfigure` on asthma rounds — fired later via one-shot trigger, not inline — + contemplate)

**Note:** `needSap()` / `sapThreshold` (60%) are defined but **never consumed** by `buildAttack` — a dead gate.

**Artefacts and the kill numbers (2026-11-13).** CATHARSIS at 50% mana is a game execute, so no artefact moves it. The CORRUPT estimate (`apostate.corruptDmg`: 7 per physical, 8 per mental, 9 per smoke affliction, each times its V3 probability) has no source, and no doc says what CORRUPT's damage scales with. So no artefact is counted in it. Change it only from our own measured CORRUPT hits: `docs/my-artefacts.md`, "The damage-kill thresholds".

### Corrupt Damage Calculator
```lua
function apostate.corruptDmg()
  -- Physical affs × 7 + Mental affs × 8 + Smoke affs × 9
  -- V3 mode: weights each affliction by probability (0.0-1.0)
  -- V1/V2 mode: binary 1.0 or 0 per affliction
end
```

### V3/V2/V1 Tracking Integration
Same routing pattern as Blademaster:
| Helper | Purpose |
|--------|---------|
| `apostate.hasAff(aff)` | Check affliction via V3 → V2 → V1 routing |
| `apostate.getAffProb(aff)` | Get affliction probability (V3: 0.0-1.0, V2/V1: binary) |
| `apostate.getTrackingSystem()` | Returns "V3", "V2", or "V1" |
| `apostate.getLocks()` | Returns `{softlock, hardlock, truelock}` probabilities |

### Commands
The maintainer's keys are the all-class keys `zz`, `xx`, `vv` and `sr`. As Apostate each one sets the mode and then calls `apostate.dispatch()`. The other aliases are older entries to the same engine.

| Alias | Regex | Action |
|-------|-------|--------|
| First Attack (All Classes) | `^zz$` | `setMode("lock")`, then `apostate.dispatch()` |
| Second Attack (All Classes) | `^xx$` | `setMode("mental")`, then `apostate.dispatch()` |
| Fourth Attack (All Classes) | `^vv$` | `setMode("group")`, then `apostate.dispatch()` |
| Group (All Classes) | `^sr$` | `setMode("group")`, then `apostate.dispatch()` |
| `cath` | `^cath$` | `apostate_lock()` → lock mode |
| `KELP STACK` | `^kel$` | class-conditional: `apostate_weari()` vs `apostate_kelp()` (Occultist/Pariah/Priest targets get weari branch) — lock mode |
| `apo` | `^apo$` | class-conditional: `apostate_weari()` vs `apostate_clumsy()` (Occultist/Pariah/Priest → weari) — lock mode |
| `MENTAL AFFS` | `^men$` | `apostate_mental()` → mental mode |
| `Illusion Curse` | `^kee$` | `apostate_clumsyillusion()` → lock mode |
| `Group Attack` | `^yy$` | `apostate_group()` (group mode) — **DISABLED** (`isActive: 'no'`) |
| `VIVISECT` | `^viv$` | `apostate_vivisect()` → vivisect mode (until 2026-11-08 it called `apostate_viviprio()`, deleted in 549c1798, and threw) |

> Note: `^ll$` is the **Monk LEFT LEG** alias (sets `targetlimb` + `dwcprep()`), not an Apostate lock command. No `^slee$` or `^corr$` aliases exist — sleep mode is reachable only via `levisleepapo()`, corrupt mode only via `corruptKill()` / `cathCorrupt()`.

### Backward Compatibility (in 015)
| Legacy Function | Mode Set |
|-----------------|----------|
| `leviclumsapo()` | lock |
| `leviweariapo()` | lock |
| `levisleepapo()` | sleep |
| `apostate_lock()` | lock |
| `apostate_lockattack()` | (current) |
| `apostate_lockImpale()` | lock |
| `apostate_sleepattack()` | sleep |
| `apostate_clumsy()` | lock |
| `apostate_vivisect()` | vivisect |
| `apostate_weari()` | lock |
| `apostate_mental()` | mental (`setMode("mental")`) |
| `apostate_kelp()` | lock |
| `apostate_group()` | group |
| `apostate_clumsyillusion()` | lock |

Legacy global wrappers kept: `corruptDmg()`, `corruptKill()`, `cathCorrupt()`

### Daemon Utilities (in 015)
**Presence-check predicates and a predictor**, not summoners. Global functions called by dispatch, the attack builder, and triggers:

| Function | Purpose |
|----------|---------|
| `bloodworm()` | Presence check: true if a bloodworm is in `ataxia.denizensHere` |
| `baalzadeen()` | Presence check: true if Baalzadeen is in `ataxia.denizensHere` |
| `apopentagram()` | Room-item check: true if "a floating silver pentagram" is in `zgui.roomItemList`. Always false after a normal start of Mudlet until v4.7.590: the script that keeps that list stopped with an error |
| `demon()` | Returns the **current** lesser-daemon type string ("daemonite"/"nightmare"/"fiend", else "") |
| `daemonite()` | Presence check: true if a daemonite is present |
| `fiend()` | Presence check: true if a razor fiend is present |
| `nightmare()` | Timer-based hellsight/dementia affliction **prediction** (not a summon) |

### Pre/Post Attack Actions
**Pre-attack:**
- Bloodpact setup (fresh blood + no pentagram active)
- Daegger summon when catharsis/prone situations require it

**Post-attack:**
- Bloodworm summon (when fresh blood available)
- Daemon resummon (when wrong daemon type present): another lesser daemon is in the room, and a pentagram. No daemon in sight
  sends nothing (v4.7.590). The wanted one is `apostate.state.fiendthing`: `fie`, `mare` and `dae` set it (until v4.7.590 they
  set a global that nothing reads). Not seen in a fight yet
- Disfigure for disloyalty (when asthma is held and `wantDisloyalty` enabled)

**Disfigure (one-shot trigger, NOT inline):**
- On asthma rounds, `buildAttack` sets `pendingDisfigure`; after the queued DEADEYES is sent, `dispatch()` arms a one-shot `tempTrigger("curse of asthma", ...)` that sends `disfigure <target>` (`apostate.dispatch`). A `;` separator is deliberately avoided (it would consume EQ before deadeyes fires).

**Design decision:** Daegger hunt was intentionally removed from commands — it slows offense when seconds matter.

### Filler Afflictions
When all lock pieces are applied, the system falls through to filler curses:
```
stupidity, dizziness, weariness, nausea, confusion, addiction,
epilepsy, dementia, vertigo, recklessness, masochism, agoraphobia,
claustrophobia, paranoia
```
These increase corrupt damage and add curing pressure.

### Baalzadeen Summon Dedup
`baalzadeenSummoned` flag prevents summon spam during GMCP round-trip delay:
- Set `true` on summon send
- Reset `false` on success trigger (025) or failure trigger (014)

### Debug & Status
```lua
apostate.debugEcho()
-- Displays: current curses, stuck lock afflictions, tracking system
-- Format: [APO] Curses: c1 + c2 | Stuck(V3): asthma, impatience, ...

apostate.status()
-- Displays: mode, tracking system, corrupt damage estimate,
-- lock probabilities (soft/hard/true), current curse selections,
-- daemon type, corrupted state, target mana, last assess value
```

### Changelog
- **v1.0** (Jan 2025): Consolidated 14 files → single `015_CC_Apostate.lua`
- Integrated V3 affliction tracker (probability-based decisions)
- Dual-slot curse engine with sicken cascade
- Removed daegger hunt from attack commands
- Added corrupt damage calculator with V3 weighting
- Backward-compat wrappers (in 015) for all legacy function names
- **v1.1** (Mar 2025): Kelp stack + asthma-conditional branching
- Curse 1 rewritten: clumsy+weariness before asthma (kelp stack), skip clumsy once asthma lands
- Anorexia gated behind slickness (no point blocking eating if they can still apply)
- Slickness gated behind impatience (blocks focus cure of anorexia)
- Disfigure fired via one-shot `tempTrigger("curse of asthma")` after the queued deadeyes (probes asthma; `;` deliberately avoided so it doesn't consume EQ before deadeyes)
- Added asthma confirm timer (2.5s V3 collapse after manaleech delivery)
- Added baalzadeen summon dedup (`baalzadeenSummoned` flag)
- Added group mode with pure lock pieces (no hinder, no probability gates)
- Added reboundHold gate to dispatch
- Anorexia+sicken pairing in Curse 2 (fills uncertain slickness/paralysis)

---

> Moved verbatim from `CLAUDE.md` on 2026-11-13 (`docs/adrs/002-knowledge-delivery-tiers.md`). Until then every session loaded this text. It is not yet reconciled with the other documents of this subject: where they disagree, check the code or the game source, then correct the wrong one.

## Apostate Combat System

Dual-slot curse engine via DEADEYES. 6 modes: lock (default), mental, group, corrupt, vivisect, sleep. Consolidated from 14 legacy files into `apostate` namespace with V3 integration.

**Full documentation**: See `memory/apostate.md` (curse priority engine, lock progression, corrupt calculator, kill routes, config)

**Key file:** `apostate/015_CC_Apostate.lua`. **Namespace:** `apostate`. **Class docs:** `.claude/classes/apostate.md`

---
