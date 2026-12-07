# Pariah

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction | Damage
- **Difficulty**: Hard
- **Lock Affliction**: Voyria (blocks immunity elixir sip)

## Skills
```
Memorium: Memory manipulation and mental powers
Pestilence: Disease and plague abilities
Charnel: Death and corpse manipulation
```

## Shields, from the game's records (2026-11-13)
`kb/classes/shield.md`: FISSURE 2863 breaks a shield and says it bypasses one. VIRULENCE 2883, LATENCY 2891,
BURROW 2886, STING 2887 and INFEST 2888 also say they bypass a shield; most other Memorium, Pestilence and Charnel
records say a shield blocks them. The shield branch (`pariah/001_Pariah_Logic.lua`:224-231) sends FISSURE first, even
when LATENCY (:254) or VIRULENCE (:257) is ready. A candidate, not a change: no log we hold shows a Pariah attack into
a shield. Test it in a spar: `virulence <target>` and `swarm latency pyramides` at a shielded target, keep the lines.
63 of the 81 Pariah records say `Requires arms: 1` (`abadmin-vs-wiki.md`, "The `Requires arms` field"): the
attacker needs at least one unbroken arm (the user, 2026-11-13). So two broken arms stop most Pariah attacks: every
Memorium record (TRACE, CRUX, BLOOD) and the swarm commands STING, BURROW, INFEST, SCOURGE and LATENCY.
VIRULENCE 2883 states `Requires arms: 0` with Pre checks, so its 0 is a statement, and it bypasses a shield.
Since v4.7.500, with both of OUR arms out (`ataxia_selfArmsOut`, `self_limb_tracking/002`:182: broken, damaged or
mangled on each side), `pariah.dispatch` (`pariah/001`:200) sends `virulence <target>` alone when `pariah.canVirulence()`
holds and `pariah.state.virulenceTimer` (the 10 s delay, trigger `plague_swarm_related/009`) is clear. Otherwise it
sends nothing and says why, at most once in 3 s (`pariah.armsOutEcho`, :175). One arm out changes nothing.
Test: `test_pariah_arms.lua`. The VIRULENCE record names pairs of plagues (Pyramides + Flushings = Healthleech, and
five more), while `canVirulence` asks for 3 of rebbies, sandfever, flushings and pyramides: a stricter gate, unchanged.

## Kill Routes

### Primary Kill: Pestilence Kill
```yaml
type: affliction
summary: Stack diseases and plagues to overwhelm target

prerequisites:
  - Must accumulate disease stacks on target
  - Diseases spread and worsen over time

steps:
  1: "Apply initial diseases through Pestilence"
  2: "Stack diseases to increase severity"
  3: "Apply voyria to block immunity sipping"
  4: "Let diseases compound and spread"
  5: "Target dies from overwhelming plague"

notes: "Diseases can spread to max severity if uncured"
```

### Alternative Kill: Affliction Lock
```yaml
type: affliction
summary: Use Memorium and Pestilence for affliction stacking

steps:
  1: "Apply mental afflictions through Memorium"
  2: "Apply physical afflictions through Pestilence"
  3: "Stack toward true lock"
  4: "Apply voyria to block immunity"
  5: "Damage to death through lock"

required_afflictions:
  - asthma: "blocks smoking"
  - anorexia: "blocks eating"
  - slickness: "blocks applying"
  - paralysis: "blocks tree"
  - impatience: "blocks focus"
  - voyria: "blocks immunity elixir (class-specific)"
```

### Alternative Kill: Charnel Damage
```yaml
type: damage
summary: Use death-based damage abilities

steps:
  1: "Apply sensitivity"
  2: "Use Charnel damage abilities"
  3: "Combine with disease pressure"
  4: "Kill through accumulated damage"
```

## Offensive Abilities
```yaml
# Memorium
memory:
  skill: Memorium
  balance: eq
  effect: "Manipulate target's memories"
  syntax: "MEMORY <ability> <target>"

forget:
  skill: Memorium
  balance: eq
  effect: "Force target to forget"
  syntax: "FORGET <target>"
  affliction: amnesia

implant:
  skill: Memorium
  balance: eq
  effect: "Implant false memory"
  syntax: "IMPLANT <target>"

# Pestilence
infect:
  skill: Pestilence
  balance: eq
  effect: "Infect target with disease"
  syntax: "INFECT <target> <disease>"
  diseases:
    - plague: "General weakening"
    - consumption: "Drains health"
    - fever: "Confusion and weakness"
    - many_more: "Various diseases"

spread:
  skill: Pestilence
  balance: eq
  effect: "Spread diseases to others"
  syntax: "SPREAD <target>"

worsen:
  skill: Pestilence
  balance: eq
  effect: "Worsen existing disease"
  syntax: "WORSEN <target>"

# Charnel
drain:
  skill: Charnel
  balance: eq
  effect: "Drain life from target"
  syntax: "DRAIN <target>"
  damage_type: magic

corpse:
  skill: Charnel
  balance: eq
  effect: "Manipulate corpses"
  syntax: "CORPSE <ability>"

deathaura:
  skill: Charnel
  balance: eq
  effect: "Emanate death aura"
  syntax: "DEATHAURA"
```

## Defensive Abilities
```yaml
disease_resistance:
  skill: Pestilence
  effect: "Resistance to diseases"
  notes: "Pariahs are resistant to their own plagues"

corpse_shield:
  skill: Charnel
  effect: "Use corpse for defense"
  syntax: "CORPSE SHIELD"
```

## Passive Cures
```yaml
# Pariah relies on standard curing
# Voyria blocks their immunity elixir use as well
```

## Limb Strategy
```yaml
enabled: false
notes: "Pariah is disease/affliction-based, not limb-based"
```

## Bashing (PvE)
```yaml
# The round that the basher sends (ataxiaBasher_pariahBashing, basher/002_Class_Bashing.lua:4079; corrected 2026-12-07:
# this block said "BATTLERAGE DRAIN <target>", which the code does not send). A ladder of three, battlerage first in each:
attack_round:
  - shielded: "trace fissure <target>"      # a denizen shield is up: fissure strips it
  - devour_ready: "unwield shield;swarm devour flushings <target>;<battlerage>epitaph advance <target>"
  - default: "wield shield;<battlerage>epitaph advance <target>"
attack_skill: Charnel (epitaph advance); swarm devour; trace fissure
battlerage: "ataxiaBasher_assembleBattlerage(); its raze is ataxiaBasher.battlerage.Pariah.raze"
```

## Fighting Against This Class
```yaml
priority_cures:
  - diseases: "Cure diseases before they worsen"
  - asthma: "Restore smoking ability"
  - slickness: "Restore salve application"
  - anorexia: "Restore eating ability"
  - amnesia: "From Memorium"
  - voyria: "SIP IMMUNITY to cure"

dangerous_abilities:
  - diseases: "Stack and worsen over time"
  - spread: "Can spread diseases"
  - drain: "Life drain damage"
  - memory_manipulation: "Mental afflictions"

avoid:
  - "Letting diseases stack and worsen"
  - "Ignoring voyria (can't sip immunity)"
  - "Standing near diseased allies"
  - "Letting lock afflictions stack"

recommended_strategy: |
  Cure diseases quickly before they worsen.
  Don't let voyria stick - need immunity sips.
  Track disease severity levels.
  Prioritize curing lock afflictions.
  Stay away from diseased allies to prevent spread.
  Pressure them to prevent disease stacking.
```

## Implementation Notes
```
Triggers to watch for:
- "infects you with" - disease applied
- "Your * worsens" - disease severity increased
- "spreads" - disease spreading
- "drains life from" - charnel damage
- Memory manipulation messages
- Amnesia application

GMCP considerations:
- Track gmcp.Char.Afflictions for afflictions
- Disease severity may need message parsing
- Voyria in afflictions

Edge cases:
- Voyria is their class-specific lock aff
- Diseases worsen over time if uncured
- Disease spread can affect multiple targets
- Corpse abilities require corpses
- Death aura is room-wide effect
- Memory manipulation causes mental affs
```
