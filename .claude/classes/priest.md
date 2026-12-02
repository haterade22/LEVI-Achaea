# Priest

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction | Damage
- **Difficulty**: Medium
- **Lock Affliction**: Voyria (blocks immunity elixir sip)

## Skills
```
Spirituality: Spirit-based healing and abilities
Devotion: Divine devotion powers
Zeal: Holy combat abilities with guardian angel
```

## Kill Routes

### Primary Kill: Angel Kill
```yaml
type: execute
summary: Use guardian angel to execute at low health

prerequisites:
  - Must have guardian angel summoned
  - Target must be at low health threshold

steps:
  1: "Summon guardian angel"
  2: "Apply afflictions to pressure target"
  3: "Use angel attacks for damage"
  4: "When health low enough, ANGEL EXECUTE <target>"

notes: "Angel execute requires specific health threshold"
```

### Alternative Kill: Affliction Lock
```yaml
type: affliction
summary: Use Devotion and Zeal for affliction stacking

steps:
  1: "Apply afflictions through devotion abilities"
  2: "Stack toward true lock"
  3: "Apply voyria to block immunity"
  4: "Use angel for additional pressure"
  5: "Damage to death through lock"

required_afflictions:
  - asthma: "blocks smoking"
  - anorexia: "blocks eating"
  - slickness: "blocks applying"
  - paralysis: "blocks tree"
  - impatience: "blocks focus"
  - voyria: "blocks immunity elixir (class-specific)"
```

### Alternative Kill: Holy Damage
```yaml
type: damage
summary: Use devotion and angel for sustained holy damage

steps:
  1: "Apply sensitivity"
  2: "Use smite and holy damage abilities"
  3: "Command angel attacks"
  4: "Kill through accumulated damage"
```

## Offensive Abilities
```yaml
# Spirituality
healing:
  skill: Spirituality
  balance: eq
  effect: "Heal self or allies"
  syntax: "HEAL <target>"

cleanse:
  skill: Spirituality
  balance: eq
  effect: "Cleanse afflictions"
  syntax: "CLEANSE <target>"

# Devotion
smite:
  skill: Devotion
  balance: eq
  effect: "Holy damage attack"
  damage_type: holy
  syntax: "SMITE <target>"

piety:
  skill: Devotion
  balance: eq
  effect: "Apply piety effects"
  syntax: "PIETY <target>"

damnation:
  skill: Devotion
  balance: eq
  effect: "Mark for damnation"
  syntax: "DAMNATION <target>"

# Zeal
angel_summon:
  skill: Zeal
  balance: eq
  effect: "Summon guardian angel"
  syntax: "ANGEL SUMMON"

angel_attack:
  skill: Zeal
  balance: free
  effect: "Command angel to attack"
  syntax: "ANGEL ATTACK <target>"
  notes: "Angel orders are free balance"

angel_execute:
  skill: Zeal
  balance: eq
  effect: "Angel instant kill at low health"
  syntax: "ANGEL EXECUTE <target>"
  notes: "Requires target at health threshold"

angel_afflict:
  skill: Zeal
  balance: free
  effect: "Angel applies affliction"
  syntax: "ANGEL <affliction> <target>"

angel_panic:
  skill: Spirituality   # the 2026-10-23 post files it under Spirituality; this page files the ANGEL abilities under Zeal
  effect: "Gives fear; since 2026-10-23 it gives SLICKNESS instead if the target has hellsight (Spirituality 53)"
  syntax: "ANGEL PANIC <target>"   # ASSUMED from the ANGEL <affliction> pattern
  notes: "With a hellsight source (an Apostate ally), panic becomes a salve-lock piece. No trigger of ours records fear from it"

heresy:
  skill: Spirituality
  effect: "Since 2026-10-23 (Spirituality 253): while HERESY is active, finishing a prayer of 2+ verses forces one extra ablaze tick on every ablaze enemy in the room (the next tick's timer is not reset)"
```

## Defensive Abilities
```yaml
healing:
  skill: Spirituality
  effect: "Self and ally healing"
  syntax: "HEAL"

angel_cure:
  skill: Zeal
  effect: "Angel can cure afflictions"
  syntax: "ANGEL CURE"

sanctuary:
  skill: Devotion
  effect: "Protective sanctuary"
  syntax: "SANCTUARY"
```

## Passive Cures
```yaml
# Priest has active cure through angel and spirituality
# Voyria blocks their immunity elixir use
```

## Limb Strategy
```yaml
enabled: false
notes: "Priest is affliction/damage-based, not limb-based"
```

## Bashing (PvE)
```yaml
attack_command: "ANGEL ATTACK <target>"
attack_skill: Zeal
battlerage_abilities:
  - angel_attack: "Angel damage"
  - smite: "Holy damage"
```

## Fighting Against This Class
```yaml
priority_cures:
  - asthma: "Restore smoking ability"
  - slickness: "Restore salve application"
  - anorexia: "Restore eating ability"
  - damnation: "Remove damnation mark"
  - voyria: "SIP IMMUNITY to cure"

dangerous_abilities:
  - absolve: "ANGEL ABSOLVE kills when our MANA is under half of its maximum (ABADMIN 1039: that is the only condition; 50 angel power, 4.40 s of equilibrium, base). The developers want it so: 'absolve should be a mana based instakill' (classlead #147). It is not a health kill, and it does not need inquisition; inquisition makes the sap larger (ABADMIN 1030)"
  - angel_sap: "Takes our mana. Players give the route as: break both legs, then sap until absolve (classlead #252). A victim who cures well still ends on 52 to 58% mana after two saps and a wrath"
  - angel_attacks: "Free balance attacks"
  - smite: "Holy damage"
  - healing: "They can heal themselves and allies"

avoid:
  - "Mana under 60%: one more sap can end it"
  - "Both legs broken: there is no way out while the saps come"
  - "Ignoring angel (can be killed)"
  - "Letting voyria stick"
  - "Fighting in their sanctuary"

our_reaction: |  # Algedonic.priestMana (algedonic_defense_1.0/001) + trigger 768, v4.7.560. Not yet seen in a fight
  A Priest is on us for 20 s after a sap, after a moment with a Priest among those who hit us, or with our Priest target in the room.
  It does not matter who hit us last: in a group fight that changes every second.
  `curing priority mana` goes out at mana 65% or less with health 35% or more. It goes out earlier with health 60% or more: at
  mana 75% or less, after a sap in the last 10 s with mana 90% or less, or under inquisition.
  Health comes back when no Priest is on us, when health is under 30% (under 50% while mana is above 65%), or at mana 90% or
  more with no sap and no inquisition. A player who sips mana first by choice gets no command. `hh` gives health back and stops
  the rule for 60 s. The order and the player's own
  choice: `.claude/projects/curing/README.md`, "A sip order for one fight". A box at 60% mana, and under 50% every 8 s.
  Our server sips mana only at 75% or less (`kb/raw/live/curing-status_2026-10-10.txt`), so mana first costs no health sip above that.
  Until v4.7.559 only a sap WITH inquisition did this. The numbers are our choice: no Priest fight is filed.

shield_records: |
  The game's records (2026-11-13, `kb/classes/shield.md`): 22 of the 28 Zeal records say they bypass a shield,
  WRATH 2771, ASH 2765 (spiritburn) and REBUKE 2777 (HERESY gives inquisition) among them; only Devotion
  CONGREGATION 2670 and PURIFY 2672 say a shield blocks them. Our `Algedonic.AntiPriest`
  (`algedonic_defense_1.0/001_Anti_Priorities.lua`) still raises a shield at 2 or more of guilt,
  spiritburn and tenderskin. No log we hold has a Priest fight, so this is open (`kb/CONFLICTS.md` #84).

recommended_strategy: |
  Keep MANA above 60% (ABSOLVE kills under 50%): sip mana first from the first sap, not at 50%.
  Heal a broken leg early: the way out is the second defence against the saps.
  Kill their angel if it's doing significant damage.
  Don't let voyria stick - need immunity sips.
  Prioritize curing lock afflictions.
  Disrupt their healing if possible.
  Pressure them before they can set up.
```

## Implementation Notes
```
Fixed 2026-11-08, not yet run in Mudlet: the target's dazzle is tracked as 'dazzled', the game's name, so a tree or a
herb can take it (priest/003; 017's rename of "dazzle" stays as a tolerance). An enemy Priest's smite highlight no
longer throws on a misspelt helper (attacks/009).

Triggers to watch for:
- "A guardian angel appears" - angel summoned
- "angel attacks you" - angel attack
- "angel executes" - instant kill attempt
- "smites you" - holy damage
- Damnation application messages
- Healing messages

GMCP considerations:
- Track gmcp.Char.Afflictions for afflictions
- Angel presence via room items/messages
- Voyria in afflictions

Edge cases:
- Voyria is their class-specific lock aff
- Angel orders are FREE balance
- Angel execute has health threshold
- Angel can be killed/dismissed
- Healing can be used on allies
- Sanctuary provides room protection
```
