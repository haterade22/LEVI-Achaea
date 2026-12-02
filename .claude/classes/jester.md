# Jester

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction
- **Difficulty**: Medium
- **Lock Affliction**: Paralysis (already in lock - no special blocker needed)

## Skills
```
Puppetry: Puppet manipulation for combat
Pranks: Tricks, traps, and mischief
Tarot: Card-based abilities (shared with Occultist)
```

## Kill Routes

### Primary Kill: Puppet Lock
```yaml
type: affliction
summary: Use puppets to stack afflictions faster than target can cure

prerequisites:
  - Must have target's puppet fashioned
  - Puppet must have hair/blood binding

steps:
  1: "FASHION PUPPET FOR <target>"
  2: "BIND <target> TO PUPPET (requires hair or blood)"
  3: "CURSE PUPPET WITH <affliction>"
  4: "Stack toward true lock: asthma, anorexia, slickness"
  5: "Apply paralysis to block tree"
  6: "Apply impatience to block focus"
  7: "Damage to death through lock"

required_afflictions:
  - asthma: "blocks smoking"
  - anorexia: "blocks eating"
  - slickness: "blocks applying"
  - paralysis: "blocks tree"
  - impatience: "blocks focus"

notes: "Jester doesn't need extra lock aff - paralysis in lock is sufficient"
```

### Liberate (the tongue)
```yaml
type: execute
summary: Stuttering, four observed communications, LIBERATE
source: "Records 2823 (LIBERATE) and 2824 (TONGUETIE), kb/raw/abadmin/pranks_liberate_2823.txt and puppetry_tonguetie_2824.txt; classlead #247. No Jester fight is filed"
how: "While the victim has stuttering, 'each time they communicate' the Jester learns more. 'Any form of communication triggers this, as well as the puppet tickle ability.' After four: 'Yes, they die'"
lock: "TONGUETIE: 'unable to cure the stuttering affliction by any means' while tongue-tied"
clock: "INFERRED from the records: VENT 2.00 s, TONGUETIE 1.90 s (20 fashions), four tickles at 1.75 s each (BASE): about 11 s against a silent victim, much less against one who talks"
developer: "Looks at it (#247, closed); a player calls the route 'easily defeated and gimmicky'"
```

### Alternative Kill: Tarot Lock
```yaml
type: affliction
summary: Use tarot cards for affliction pressure

steps:
  1: "INSTILL cards with afflictions"
  2: "FLING cards at target"
  3: "Use aeon for slowing"
  4: "Stack toward true lock"
  5: "Damage to death"
```

### Alternative Kill: Pranks Damage
```yaml
type: damage
summary: Use prank abilities for damage and harassment

steps:
  1: "Set up traps and prank items"
  2: "Apply sensitivity"
  3: "Use damaging pranks"
  4: "Kill through accumulated damage and pressure"
```

## Offensive Abilities
```yaml
# Puppetry
fashion:
  skill: Puppetry
  balance: eq
  effect: "Create a puppet for target"
  syntax: "FASHION PUPPET FOR <target>"
  notes: "Required before puppet attacks"

bind_puppet:
  skill: Puppetry
  balance: eq
  effect: "Bind target to puppet using hair or blood"
  syntax: "BIND <target> TO PUPPET"
  notes: "Must have their hair/blood"

curse_puppet:
  skill: Puppetry
  balance: eq
  effect: "Apply affliction through puppet"
  syntax: "CURSE PUPPET WITH <affliction>"
  afflictions_available:
    - asthma
    - anorexia
    - slickness
    - paralysis
    - impatience
    - many_more

pincushion:
  skill: Puppetry
  balance: eq
  effect: "Damage through puppet"
  syntax: "PINCUSHION PUPPET"

# Pranks
blackjack:
  skill: Pranks
  balance: bal
  effect: "Knock target unconscious"
  syntax: "BLACKJACK <target>"
  notes: "From behind only"

handspring:
  skill: Pranks
  balance: bal
  effect: "Acrobatic attack"
  syntax: "HANDSPRING <target>"

trip:
  skill: Pranks
  balance: bal
  effect: "Trip target, causes prone"
  syntax: "TRIP <target>"

concertina:
  skill: Pranks
  balance: eq
  effect: "Play concertina for effects"
  syntax: "PLAY CONCERTINA"

mice:
  skill: Pranks
  notes: "Since 2026-10-23 (Pranks 9, 264): used SUICIDEMICE return to the owner when the owner's part in an arena match ends (killed ones do not), and MICE shows each mouse's strapped bomb type. No code of ours"

# Tarot (shared with Occultist)
instill:
  skill: Tarot
  balance: eq
  effect: "Instill a card with affliction"
  syntax: "INSTILL <card> WITH <affliction>"

fling:
  skill: Tarot
  balance: eq
  effect: "Throw card at target"
  syntax: "FLING <card> AT <target>"

aeon:
  skill: Tarot
  balance: eq
  effect: "Apply aeon (slows all actions)"
  syntax: "FLING AEON AT <target>"
```

## Defensive Abilities
```yaml
backflip:
  skill: Pranks
  effect: "Acrobatic dodge"
  syntax: "BACKFLIP"

fool_card:
  skill: Tarot
  effect: "Escape using fool tarot"
  syntax: "FLING FOOL"
```

## Passive Cures
```yaml
# Jester relies on standard curing
# No notable passive cures
```

## Limb Strategy
```yaml
enabled: false
notes: "Jester is affliction-based, not limb-based"
```

## Bashing (PvE)
Code: `ataxiaBasher_jesterBashing` (`basher/002_Class_Bashing.lua`). Tests: `tests/test_basher_jester.lua`.

```yaml
round: "<slippery;>wield blackjack;wield shield;<badjoke;><battlerage>;<swing> <target>"
swing:
  bop: "AB 661 -- BOP <target>, 3.00s BALANCE, needs a wielded blackjack"
  gallowshumour: "AB 2680 -- psychic, no puppet, 2.10s balance; extra damage under 50% and 25% target HP"
  rule: "bop at 50%+ target HP, gallowshumour below (ataxiaBasher_jesterAttack)"
shielded: "rage raze if rageraze, else BADJOKE (AB 681: NO target, 3.00s eq, 100 mana, strips shield + rebounding)"
```

### Ability captures
| AB | Ability | Syntax | Cost | Notes |
|----|---------|--------|------|-------|
| 661 | Bop (Pranks) | `BOP <target>` | 3.00s balance | blackjack wielded; vs adventurers also amnesia/stupidity/epilepsy |
| 605 | Priestess (Tarot) | `FLING PRIESTESS AT <target>` | 3.00s **balance** | heals by default; same balance as bop, so it can only REPLACE the swing |
| 608 | Hermit (Tarot) | `ACTIVATE HERMIT [tag]` / `FLING HERMIT AT GROUND [tag]` / `SNIFF HERMIT` / `HERMITS` | activate 2.00s eq; fling 3.00s balance | fling teleports to the activation room, refused if adventurers are there |
| 681 | Badjoke (Pranks) | `BADJOKE` | 3.00s eq, 100 mana | room effect, takes no target |
| 2680 | Gallowshumour | `GALLOWSHUMOUR <target>` | 2.10s balance | |

### Mnemosyne boons
| Boon | Flag | Handling |
|------|------|----------|
| Tough Crowd | `mnemToughCrowd` | badjoke becomes AoE psychic but stuns+stupefies us: 2+ denizens, 12s cd, 300 mana floor, never while escaping/recovering/in lava/at escapeAt (`jesterJokeSafe`) |
| Elusive Foolery | `mnemElusiveFoolery` | keep `slippery` up (10s attempt-hold) |
| Apostatic | `mnemApostatic` | priestess damages denizens. **Off by default** (user, 2026-10-07: "just account for it, dont use it for now"); `ataxiaBasher.jesterPriestess = true` opts in, and the fling then REPLACES the bop on its round (20s cd, `jesterPriestessCd`). Whether a fling consumes an inscribed card is unconfirmed |
| Motley Bop (v4.7.385) | `mnemMotleyBop` | bop 50% splashes to a second denizen, so with 2+ denizens (`jesterMotleyAt`) we keep bopping below 50% instead of switching to gallowshumour |
| Seclusion (v4.7.385) | `mnemSeclusion` | returning to a hermit cures all + 200% max health, once per ripple, not in the same location. The explorer sends `activate hermit` with the holding room's first `down` (`mnemosyne/008`); at the PANIC FLOOR (`panicAt`% or `panicHp`) the swarm module flings `fling hermit at ground` ahead of Roll Hide (`S._maybeSeclusion`, `mnemosyne/009`), and the landing walks straight back down (`S.onSeclusionRoom`) |

Uncaptured (landing is inferred from the first room event after the fling): the hermit activate/fling/arrival lines and the no-card refusal.

Highlights: `highlighting/069` (bop) and `070` (gallowshumour), bold chartreuse like the Serpent bite.

## Fighting Against This Class
```yaml
priority_cures:
  - aeon: "SMOKE ELM - slows all actions"
  - asthma: "Restore smoking ability"
  - slickness: "Restore salve application"
  - anorexia: "Restore eating ability"
  - paralysis: "Restore tree usage"

dangerous_abilities:
  - liberate: "While we stutter, each word that we say brings the kill one step nearer: party calls, says, tells, all of it"
  - puppet: "Remote affliction application"
  - aeon: "Slows ALL actions"
  - blackjack: "Unconsciousness from behind"
  - traps: "Various prank traps"

avoid:
  - "Letting them get your hair/blood for puppet"
  - "Letting aeon stick"
  - "Being approached from behind (blackjack)"
  - "Standing on their prank traps"

our_reaction: |  # Algedonic.AntiJester + ataxia_silenceFilter (algedonic_defense_1.0/003_Kill_Alarms), v4.7.562. Not yet seen in a fight
  While we stutter and a Jester is on us, the send wrapper (misc_scripts/031) drops every automatic communication: pt, ct, gt, say,
  tell, yell, clan lines and the rest, also out of a chain. The words that call the wings (duanathar, duanatharan) go out, and
  so do `tell <our mount> come here` and orders such as PARTY JOIN (whether LIBERATE counts them is not known). What the
  player types in the input line is not touched, so a box says DO NOT TALK.
  `curing prioaff stuttering`, and tonguetied first when it is up. It gives way to two of asthma, slickness and anorexia.

recommended_strategy: |
  Stuttering: be silent until it is gone.
  Destroy or steal their puppet if possible.
  Don't give them hair/blood for binding.
  Prioritize curing aeon immediately.
  Cure lock afflictions quickly.
  Keep vigilance up to prevent blackjack.
  Watch for trap locations.
```

## Implementation Notes
```
Triggers to watch for:
- "fashions a small puppet" - they created a puppet
- "binds * to the puppet" - puppet now linked
- "curses the puppet" - affliction incoming
- "jabs pins into" - pincushion damage
- "flings * at you" - tarot card incoming
- "slows down" - aeon applied
- Various prank messages

GMCP considerations:
- Track gmcp.Char.Afflictions for afflictions
- No direct GMCP for puppet status
- Aeon in afflictions

Edge cases:
- Puppet must be fashioned and bound to work
- Hair/blood can be obtained various ways
- Blackjack requires being behind target
- Aeon is very dangerous, cure immediately
- Pranks can set up traps
- Puppet can be destroyed or stolen
```

## Timings and our artefacts (v4.7.494)

Every equilibrium cost in this file is a BASE cost (AB or wiki) unless a line says whose. Ours is that
base x0.85 (the Aldar Diadem, worn at all times); the factors and our readings are in
`kb/mechanics/balance-and-queueing.md`, "Our speed factors", and the code reads them through
`ataxia_eqFactor` (`misc_scripts/033_Artefacts.lua`). Server-queued rounds already wait for the real
equilibrium, so only a comment, a doc or a timer that sizes a wait needs the factor.
