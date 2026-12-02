# Occultist

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction | Instakill
- **Difficulty**: Hard
- **Lock Affliction**: Paralysis (already in lock - no special blocker needed)

## Skills
```
Domination: Entity summoning and control
Tarot: Card-based abilities and afflictions
Occultism: Esoteric powers and instakill mechanics
```

## Kill Routes

Rewritten 2026-12-02 from the game's records (`kb/raw/abadmin/occultism_*.txt`, `domination_*.txt`, `tarot_*.txt`; the number in
brackets is the record) and from `kb/classes/occultist.md` (WIKI) for the ruinated cards. Until then this page taught ABSOLVE by karma
on the target. That is a Priest's kill, and karma is the Occultist's own resource. No filed log has an Occultist duel, so the
order of a real fight is not known. All times are BASE.

### Primary Kill: ENLIGHTEN, then UNRAVEL
```yaml
type: execute
needs: "Six of 14 insanities, five with whispering madness (980): claustrophobia, agoraphobia, lovers, dementia, epilepsy,
  hallucinations, confusion, stupidity, paranoia, vertigo, shyness, addiction, recklessness, masochism"
steps:
  1: "One insanity, then WHISPERINGMADNESS <target> (976; 2.30 s eq): each focus takes far longer to recover from"
  2: "More insanities: FLING MOON AT <target> [affliction] (623; 2.10 s bal with a named one), DEVOLVE (970: disloyalty and
     shyness), UNNAMABLE SPEAK or VISION (969: several, to the whole room), COMMAND HUMBUG (994: addiction), FLING LOVERS (610)"
  3: "COMMAND SYCOPHANT (984): the next focus takes much longer"
  4: "ENLIGHTEN <target> (980; 4.00 s eq): the insanities become permanent until death"
  5: "UNRAVEL MIND OF <target> (981; 5.00 s eq, 500 mana) kills at once. COMMAND MINION AT <target> (989, Dameron) does the same
     without that equilibrium, so do not count on 4 s between ENLIGHTEN and the kill"
in_the_players_words: "The momentum enlighten route 'relies on sticking whisperingmadness on the target to be effective', and it is
  'too easily countered with a single priority swap' (classlead #374, no decision yet)"
```

### Alternative Kill: the Death card and the Destroyer
```yaml
type: execute
steps:
  1: "RUB DEATH ON <target> seven times (624; 3.20 s eq each). A rub counts more for each of stun, aeon, entangled, shivering, paralysed"
  2a: "FLING DEATH AT <target>: a channel; the Occultist can do nothing else until it resolves"
  2b: "RUINATE CREATOR AT <target> (WIKI): uses up the charged Death card and kills shortly after, on a target who is blacked out
      AND shivering"
```

### Alternative Kill: lock, with entities beside the spells
```yaml
type: affliction
sources:
  - "INSTILL <target> WITH asthma, clumsiness, healthleech, sensitivity, slickness, paralysis or darkshade (975; 2.50 s eq)"
  - "COMMAND BUBONIS (996): asthma; slickness when the target already has asthma. 2.20 s of ENTITY balance, beside the spell"
  - "COMMAND SLIME (991): the next tree takes longer; paralysis too when the target has asthma"
  - "COMMAND FIRELORD <affliction> (988): whispering madness becomes recklessness, manaleech becomes anorexia"
  - "REGRESS (3110; 2.50 s eq): prone; anorexia when the target is prone already"
  - "COMMAND HOUND (1000): weariness. COMMAND STORM (998): clumsiness. COMMAND BLOODLEECH (987): haemophilia"
  - "FLING AEON (619; 3.70 s bal), UTTER TRUENAME (978: damage and aeon), COMPEL <target> ENTROPY (3109: aeon on haemophilia and addiction)"
freeze: "RUINATE JUSTICE (WIKI) turns paralysis, sensitivity, healthleech, haemophilia, weariness, asthma and clumsiness into broken
  limbs, and freezes the target at four or more"
```

## Abilities that matter to a defender
```yaml
entity_balance: "A COMMAND uses entity balance, not equilibrium (except the hound on a denizen, and the gremlin 985, 2.75 s eq). So one
  round is a spell or a card AND an entity. No command while the Occultist is off balance from AEON or HANGEDMAN"
shield: "COMMAND GREMLIN (985) breaks a magical shield. A primebonded hound does it by itself now and then"
glaaki: "CLEANSEAURA needs the target's mana at 40% or lower (972). Then COMMAND ABOMINATION (2342) gives a truename of a living person, and COMPEL needs one"
feed: "PRIMEBOND FEED <lord> (3243): one entity acts twice as fast for 18 s and then is gone; once per minute"
karma: "KARMA (960) shows the Occultist's OWN karma. ENLIGHTEN costs 2% of it"
cure: "FLING FOOL AT ME (606): throws off three afflictions, 35 s cooldown"
syntax_note: "The full list with costs: kb/classes/occultist.md"
```

## Passive Cures
```yaml
# No passive cure is in the records. The active one is the Fool card (three afflictions, 35 s)
```

## Limb Strategy
```yaml
enabled: partial
notes: "SHRIVEL (958), the crone (1002) and BODYWARP <target> <limb> (3114) break or damage limbs. Four broken limbs also let COMPEL POTENTIAL give a short blackout, which the Destroyer needs"
```

## Bashing (PvE)
```yaml
attack_command: "ORDER <entity> ATTACK <target>"
attack_skill: Domination
battlerage_abilities:
  - entity_attack: "Basic damage"
  - warp: "Magic damage"
```

## Fighting Against This Class
```yaml
priority_cures:
  - aeon: "SMOKE ELM - extremely important, slows all actions"
  - asthma: "Restore smoking ability"
  - slickness: "Restore salve application"
  - anorexia: "Restore eating ability"
  - paralysis: "Restore tree usage"
  - impatience: "Restore focus ability"
  - whisperingmadness: "EAT LOBELIA (AFFLICTION SHOW; not smoked). Each focus costs 60% more while it is up, and ENLIGHTEN needs one insanity less"

dangerous_abilities:
  - enlighten_unravel: "The kill. ENLIGHTEN (ABADMIN 980, 4.00 s of equilibrium, base) needs SIX of 14 insanities on us, five with whispering madness: claustrophobia, agoraphobia, lovers, dementia, epilepsy, hallucinations, confusion, stupidity, paranoia, vertigo, shyness, addiction, recklessness, masochism. It makes them permanent until death. Then UNRAVEL (ABADMIN 981) kills"
  - aeon: "Slows all your actions significantly"
  - lust: "Forces you to follow them"
  - entities: "Additional damage and afflictions"

avoid:
  - "Four or more of the 14 insanities with whispering madness up, or five without it"
  - "Ignoring aeon (cure immediately)"
  - "Being lusted into bad situations"
  - "Ignoring entities (can be killed)"

our_reaction: |  # Algedonic.AntiOccultist (algedonic_defense_1.0/001), v4.7.560. Not yet seen in a fight
  Algedonic.insanities() counts the 14. With whispering madness and three or more of them, whispering madness is eaten
  before asthma ("too easily countered with a single priority swap", a player on this kill, classlead #374). Aeon, paralysis,
  asthma with slickness and the other lock rules stay above it. With anorexia and asthma or slickness we can eat nothing, so the
  prompt heartbeat asks for anorexia and the handler is silent. A box says "ENLIGHTEN: 4 OF 5 INSANITIES" one piece before the kill, once per 5 s.
  Until v4.7.559 asthma switched the rule off, and the code read whispering madness as a smoked cure. It also made a class with
  FITNESS send it for whispering madness alone, which cures nothing and costs 2.8 s of balance (ataxia_needLockBreak).

recommended_strategy: |
  Cure whispering madness first when the insanities grow, then the insanities that FOCUS takes.
  ALWAYS prioritize curing aeon - it cripples your ability to fight.
  Cure lust quickly to avoid being dragged.
  Rebounding helps slow tarot flings.
```

## Implementation Notes
```
Own offense: checkEnlighten() (ataxia/001_Miscellaneous_Aff_Tracking_Methods) counts the 14 on the target. Since v4.7.560 it needs six, or
five with whispering madness, as the record says. Before, the line "TARGET CAN BE ENLIGHTENED" came one insanity too early.
Not captured: the line that WE get when somebody enlightens us. Trigger 507 has only the third-person shout. A fight log must supply it.
```
