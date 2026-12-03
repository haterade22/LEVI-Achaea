# Unnamable

## Metadata
- **Type**: Knight
- **Combat Style**: Limb | Affliction (depends on spec)
- **Difficulty**: Hard
- **Lock Affliction**: Weariness (blocks Fitness passive cure)

## Skills
```
Dominion: Chaos-based powers and mutations
Anathema: Curses and entropy manipulation
Weaponmastery: Combat with various weapon specializations (DWC, DWB, SnB, 2H)
```

## Specializations (Weaponmastery)
```yaml
DWC (Dual Wield Cutting):
  weapons: [scimitar, scimitar] or [longsword, longsword]
  style: Fast attacks, double venom application
  strength: Speed, venom stacking

DWB (Dual Wield Blunt):
  weapons: [mace, mace] or [flail, flail]
  style: Limb breaking, double breaks per attack
  strength: Best limb prep, breaks through parry

SnB (Sword and Board):
  weapons: [longsword, shield] or [broadsword, shield]
  style: Impale/stun combos, defensive
  strength: Damage mitigation, reliable disembowel

2H (Two-Handed):
  weapons: [bastard sword] or [warhammer]
  style: High damage, strip defenses
  strength: Best damage, passive para cure, strips rebounding/shield
```

## Kill Routes

### Primary Kill: Disembowel (Limb-Based)
```yaml
type: limb
summary: Break both legs and an arm, then disembowel for instant kill

prerequisites:
  - Target must be prone
  - Both legs broken (level 2)
  - One arm broken (level 2)

steps:
  1: "Prep limbs - focus legs first, then arm"
  2: "Knock target prone"
  3: "DISEMBOWEL <target>"

required_limbs:
  left_leg: 2
  right_leg: 2
  left_arm: 2  # or right_arm
```

### Catastrophe (two mangled limbs)
```yaml
type: execute
summary: Horror makes the limbs break further. An arm and a limb that is no arm, both mangled, and UNNAMABLE CATASTROPHE kills
source: "The game's records (kb/raw/abadmin/anathema_extinction_3064.txt, anathema_catastrophe_3075.txt) and classlead #51, #45. No Unnamable fight is filed"

prerequisites:
  - "CATASTROPHE (3075): at least two fully mangled limbs. 'One must be an arm, and the other must not be.' 5.00 s of equilibrium (BASE), one arm of their own, and a SHIELD BLOCKS IT"
  - "EXTINCTION (3064): CROON EXTINCTION <target> <limb1> <limb2>. Each named limb that needs restoration takes 'around 25% per stack' more limb damage, 'increased substantially for each stack of the horror affliction'. It goes THROUGH a shield, cannot name the torso, and has a cooldown of 1 minute (45 s of immunity for the target)"

steps:
  1: "Bring an arm and one other limb near the break, and horror to 3 or more"
  2: "Break both"
  3: "CROON EXTINCTION on both: level 2 becomes level 3"
  4: "UNNAMABLE CATASTROPHE"

horror: "PLAYER (#51): it comes from presence, the fear tick and any fear affliction, and is back at 4 or 5 before the next eat. With 4 stacks EXTINCTION does the whole 100%"
developer: "'the two limb execute here is too good' for sword and shield (#51, maybe)"
```

### Alternative Kill: Behead (Limb-Based)
```yaml
type: limb
summary: Break head to level 3 (mangled), then behead

steps:
  1: "Focus all damage on head"
  2: "Get head to 200% (level 3 mangled)"
  3: "BEHEAD <target>"

required_limbs:
  head: 3
```

### Alternative Kill: Chaos Mutations + Lock
```yaml
type: hybrid
summary: Use Dominion mutations and Anathema curses to enhance combat

steps:
  1: "Apply chaos mutations for combat bonuses"
  2: "Use Anathema curses for affliction pressure"
  3: "Stack venoms toward lock (DWC) or limbs (DWB/2H)"
  4: "Execute with disembowel or damage through lock"

notes: "Dominion provides unique mutation-based enhancements"
```

## Offensive Abilities
```yaml
# Weaponmastery
slash:
  skill: Weaponmastery
  balance: bal
  effect: "Basic attack with cutting weapon"
  damage_type: cutting
  syntax: "SLASH <target>"

raze:
  skill: Weaponmastery
  balance: bal
  effect: "Strip shield or rebounding"
  syntax: "RAZE <target>"

impale:
  skill: Weaponmastery
  balance: bal
  effect: "Impale target, prevents movement"
  syntax: "IMPALE <target>"
  notes: "SnB spec"

disembowel:
  skill: Weaponmastery
  balance: bal
  effect: "Instant kill if legs and arm broken, target prone"
  syntax: "DISEMBOWEL <target>"

# Dominion
mutate:
  skill: Dominion
  balance: eq
  effect: "Apply chaos mutations for combat bonuses"
  syntax: "MUTATE <mutation>"

frenzy:
  skill: Dominion
  balance: eq
  effect: "Enter frenzied state for increased damage"
  syntax: "FRENZY"

# Anathema
curse:
  skill: Anathema
  balance: eq
  effect: "Apply curse afflictions"
  syntax: "CURSE <target> <curse>"

entropy:
  skill: Anathema
  balance: eq
  effect: "Entropy-based damage over time"
  syntax: "ENTROPY <target>"
```

## Defensive Abilities
```yaml
fitness:
  skill: Weaponmastery
  effect: "Passively cures asthma"
  cures: [asthma]
  blocked_by: [weariness]
  trigger: "Automatic when asthma is gained"

mutation_defenses:
  skill: Dominion
  effect: "Various defensive mutations available"
  notes: "Specific mutations provide different benefits"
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
enabled: true
target_order: [left_leg, right_leg, left_arm]  # for disembowel
break_requirements:
  left_leg: 2
  right_leg: 2
  left_arm: 2
finisher: "DISEMBOWEL <target>"
```

## Bashing (PvE)
```yaml
attack_command: "BATTLERAGE SLASH <target>" or spec-specific
attack_skill: Weaponmastery
battlerage_abilities:
  - slash: "Basic damage"
  - rend: "Additional damage"
```

## Fighting Against This Class
```yaml
priority_cures:
  - paralysis: "Prevents tree, allows them to continue attacking"
  - weariness: "Restores your Fitness if you have it"
  - broken_limbs: "Prevent disembowel setup"
  - curses: "Anathema curses can stack"

dangerous_abilities:
  - catastrophe: "Kills at once with an arm and a non-arm limb mangled. A shield blocks it"
  - extinction: "Turns two broken limbs into two mangled ones, through a shield. Horror makes it stronger"
  - disembowel: "Instant kill if limbs broken"
  - impale: "Locks you in place (SnB)"
  - frenzy: "Increased damage output"
  - pulp: "Two blunt weapons: kills when we are prone with a mangled head or five skull fractures (record 2103). Numbers and our reaction: infernal.md, vs_dwb_spec"
  - mutations: "Various combat enhancements"

avoid:
  - "Letting both legs get broken"
  - "Being prone with broken limbs"
  - "Ignoring limb damage"
  - "Letting curse stacks build up"

our_reaction: |  # Algedonic.AntiUnnamable (algedonic_defense_1.0/003_Kill_Alarms), v4.7.562. Not yet seen in a fight
  Horror 3 or more, and an arm AND one other limb each at least one hit from a break: `curing prioaff horror`, one lobelia.
  It gives way to paralysis and to two of asthma, slickness and anorexia. Both broken: a box, EXTINCTION is next.
  An arm and another limb mangled (a serious trauma counts as the other): shield, a red box, and the salve goes to the side with
  fewer mangled limbs (two arms and only the torso: the torso). The box says LEAVE when no shield can go up, also when we are bound.
  When the limbs are safe again, the slot goes back. Under aeon the cure of aeon goes first.
  The stored priorities are horror 9, 6 at four stacks and 5 at five (it was 9 at every count). They go to the `normal` set at the next
  login; the class set `unnamable` keeps its own list, so against a known Unnamable the order above is what changes. The margins are our choice.

recommended_strategy: |
  Never let an arm and another limb break together while horror is 3 or more.
  Focus on keeping limbs healthy with restoration/mending.
  Parry legs to slow their prep.
  If they're 2H spec, watch for high damage and passive para cure.
  If they're DWC spec, prioritize curing venoms quickly.
  Watch for frenzy - they'll deal increased damage.
  Track their mutations for active defensive/offensive bonuses.
  Unnamable is considered difficult due to chaos mechanics.
```

## Implementation Notes
```
Triggers to watch for:
- "You have been impaled" - need to writhe
- "Your * is damaged/broken/mangled" - track limb state
- Venom messages for DWC tracking
- Mutation activation messages
- Curse application messages
- "enters a frenzy" - increased damage incoming

GMCP considerations:
- Track gmcp.Char.Vitals for limb percentages if available
- Otherwise parse damage messages
- Track curse afflictions separately

Edge cases:
- 2H spec cures paralysis passively when attacking
- SnB has shield bash that can give random afflictions
- Mutations may have duration/toggle states
- Frenzy state increases damage but may have drawbacks
- Chaos-based abilities can be unpredictable
```
