# Druid

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction | Limb (depends on morph)
- **Difficulty**: Medium
- **Lock Affliction**: Weariness (blocks Fitness passive cure)

## Skills
```
Groves: Forest grove creation and manipulation
Metamorphosis: Shapeshifting into various forms
Reclamation: Nature reclamation and restoration powers
```

## Metamorph Forms
```yaml
# Druid-Exclusive Forms
hydra:
  description: "Multi-headed serpent"
  style: "Multiple attack heads, high damage"
  strength: "Multiple simultaneous attacks"
  druid_only: true

wyvern:
  description: "Winged serpent"
  style: "Flight, aerial attacks"
  strength: "Mobility, aerial advantage"
  druid_only: true

# Shared Forms (with Sentinel)
basilisk:
  description: "Petrifying gaze serpent"
  style: "Gaze attacks, petrification"
  strength: "Crowd control, instant kill potential"
  shared: true

wolf:
  description: "Pack predator"
  style: "Fast attacks, pack tactics"
  strength: "Speed, tracking"
  shared: true

bear:
  description: "Powerful predator"
  style: "High damage, resilience"
  strength: "Raw power, tankiness"
  shared: true

eagle:
  description: "Aerial predator"
  style: "Flight, aerial attacks"
  strength: "Mobility, vision"
  shared: true
```

## Kill Routes

### Primary Kill: Maul (Bear Form)
```yaml
type: damage
summary: High damage maul attack in bear form

prerequisites:
  - Must be in bear form
  - Target should have low health

steps:
  1: "Morph into bear"
  2: "Apply sensitivity"
  3: "Use bear attacks to damage"
  4: "MAUL <target> for high damage finish"
```

### Alternative Kill: Petrify (Basilisk Form)
```yaml
type: execute
summary: Gaze attack to petrify target

prerequisites:
  - Must be in basilisk form
  - Target must meet petrification conditions

steps:
  1: "Morph into basilisk"
  2: "Use gaze attacks to build petrification"
  3: "When conditions met, PETRIFY <target>"
  4: "Target turns to stone (instant kill)"
```

### Alternative Kill: Grove Entangle Lock
```yaml
type: affliction
summary: Use grove abilities and morphs for affliction lock

steps:
  1: "Create and empower grove"
  2: "Use grove abilities for entanglement"
  3: "Apply afflictions through morph attacks"
  4: "Work toward true lock"
  5: "Damage to death through lock"

required_afflictions:
  - asthma: "blocks smoking"
  - anorexia: "blocks eating"
  - slickness: "blocks applying"
  - paralysis: "blocks tree"
  - impatience: "blocks focus"
  - weariness: "blocks Fitness"
```

## Offensive Abilities
```yaml
# Groves
vinetangle:
  skill: Groves
  balance: eq
  effect: "Tangle target in vines"
  syntax: "VINETANGLE <target>"
  notes: "Grove must be active"

wildgrowth:
  skill: Groves
  balance: eq
  effect: "Cause wild growth in grove"
  syntax: "WILDGROWTH"

# Metamorphosis
morph:
  skill: Metamorphosis
  balance: eq
  effect: "Transform into a form"
  syntax: "MORPH <form>"
  forms: [hydra, wyvern, basilisk, wolf, bear, eagle]

attack:
  skill: Metamorphosis
  balance: bal
  effect: "Attack in current morph form"
  syntax: "ATTACK <target>"
  notes: "Varies by form"

# Reclamation
reclaim:
  skill: Reclamation
  balance: eq
  effect: "Reclaim area for nature"
  syntax: "RECLAIM"

sap:
  skill: Reclamation
  balance: eq
  effect: "Sap target's energy"
  syntax: "SAP <target>"

embrace:
  skill: Reclamation
  balance: "3.00 seconds of balance, 100 mana (WIKI)"
  syntax: "RECLAMATION EMBRACE <target>"
  effect: "Vines tear apart a target whose four limbs are all at least damaged"
  changed_2026_10_23: "No longer requires vines (Reclamation 324). Our 'run' response is gone since v4.7.560: one healthy limb stops the kill, so we heal a limb first ("Fighting Against This Class"). The filed record 2162 is older than the change and still names a reclaimed location"

# Changed 2026-10-23 (kb/changes/2026-10-23_classleads.md, part 2)
groves_changes: "LASTHARVEST removed; VIGOUR and similar drain sunlight only when there is enough to cast"
wyvern_fire_changes:
  wreathe: "Adds burning stacks; WYVERN FRENZY can now be wreathed"
  incinerate: "Kills below 40% health, rising with burning stacks: 50% at one, 55% at two, 60% at three (WIKI + announcement)"
  flame: "After a morph, re-SUMMON FLAME within 30 s to get the old flame level back after a short delay; otherwise backlash damage and the flame clears"
```

## Defensive Abilities
```yaml
fitness:
  skill: Metamorphosis
  effect: "Passively cures asthma"
  cures: [asthma]
  blocked_by: [weariness]

morph_defenses:
  skill: Metamorphosis
  effect: "Various defenses based on form"
  notes: "Bear has resilience, eagle has flight, etc."

grove_protection:
  skill: Groves
  effect: "Protection while in grove"
  notes: "Grove provides various benefits"
```

## Passive Cures
```yaml
fitness:
  cures: [asthma]
  blocked_by: [weariness]
  trigger: "Passive, automatic on asthma gain"
```

## Limb Strategy
```yaml
enabled: partial
notes: "Some morphs (bear) can do limb damage but not primary focus"
```

## Bashing (PvE)
```yaml
attack_command: "ATTACK <target>" (in morph form)
attack_skill: Metamorphosis
battlerage_abilities:
  - attack: "Basic damage in form"
  - maul: "Bear form damage"
```

## Fighting Against This Class
```yaml
priority_cures:
  - weariness: "Restores your Fitness"
  - entanglement: "WRITHE out of vines"
  - paralysis: "Restore tree usage"
  - petrification: "Cure before full petrify"

dangerous_abilities:
  - incinerate: "Wyvern kill below 40% health, up to 60% with three burning stacks (2026-10-23): cure burning early and stay above 60% when white fire is up"
  - embrace: "Needs no vines since 2026-10-23: all four limbs at level 2 (restoration) is enough, in any room. One healthy limb stops it"
  - petrify: "Basilisk instant kill"
  - maul: "High bear form damage"
  - vinetangle: "Entanglement"
  - hydra_attacks: "Multiple simultaneous attacks"

avoid:
  - "Standing in their grove"
  - "Ignoring entanglement"
  - "Letting petrification build"
  - "Low health against bear form"

our_reaction: |  # Algedonic.AntiDruid (algedonic_defense_1.0/001), v4.7.560. Not yet seen in a fight
  Counts our damaged and mangled arms and legs (a level 1 break does not count; mending heals it).
  Two or more: `curing prioaff` for one of them, a leg before an arm, and it keeps that limb until it is healed.
  Restoration heals one limb in 4 s, so the limb must go before every other salve.
  Slick: no salve works, so slickness goes first. With asthma up too, the pre-lock rule (`ataxia_preLockEscalate`) owns the slot.
  Anorexia with asthma: two hurt limbs wait for the lock, three do not, because one more hit then allows the kill.
  Three: a box names the one limb that is left and says LEAVE. Four: "EMBRACE NOW".
  It does not move us and it does not set the parry: the SLC owns the parry.
  INCINERATE (v4.7.562, 003_Kill_Alarms): the kill line is 50, 55 and 60% of our health at one, two and three stacks of burning
  (record 396). When we burn and our health is 15 points or less above that line, `curing prioaff burning` goes out and a box names
  the line; under it the box is red. Three hurt limbs still go first (EMBRACE). The check also runs on each change of our health.
  It needs a Druid on us or our Druid target in the room: a fire of a Magi is not this kill. The 15 is our choice.
  When another class is the one in front of us, the box comes and the order does not. Under aeon no order goes out.
  The slot goes back when our health is more than 25 points above the line.

recommended_strategy: |
  Leave their grove if possible - they're stronger in it.
  Writhe out of entanglement quickly.
  Track which morph form they're in.
  Apply weariness to block their Fitness.
  Use selarnia venom to force them out of morph.
  Watch for petrification buildup in basilisk form.
```

## Implementation Notes
```
How we see that a Druid is on us (class grab 021, since v4.7.562; each row is real):
- "In a furor of gnashing teeth and toxic bile, Lauryyn tears at your left arm with two of her serpentine heads."
- "Lauryyn's many serpentine heads lunge towards your left arm." (kb/raw/logs/ours/2026-11-06_120238_Aegoth.log, ..._094536_Ficus.log)
Before that the class came only from the player database: none of the older patterns is in any log that we hold.
The old parry trigger for the hydra is gone: its pattern had "serpentineheads", and the auto parry knows the Druid as a limb class.

Triggers to watch for:
- "morphs into a *" - form change
- "You are tangled" - entanglement
- "Your body stiffens" - petrification building
- Various form-specific attack messages
- Grove activation messages

GMCP considerations:
- Track gmcp.Char.Afflictions for afflictions
- Morph form may need message parsing
- Entanglement in afflictions

Edge cases:
- Selarnia venom forces them out of morph
- Grove provides bonuses in that room
- Different morphs have very different abilities
- Hydra can attack multiple times per balance
- Petrification has buildup before instant kill
- Wyvern/eagle can fly
```
