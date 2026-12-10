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

### Primary Kill: both legs, SAP, SAP, ABSOLVE (mana)
```yaml
type: execute
summary: Drain the target under half of its mana while both legs are broken, then ANGEL ABSOLVE
source: "The game's records (kb/raw/abadmin/spirituality_*.txt) and the players in classlead #252. No Priest fight is filed"

prerequisites:
  - "ABSOLVE (1039): the target is on less than HALF of its maximum mana. That is the only condition. 50 angel power, 4.40 s of equilibrium (BASE)"

steps:
  1: "Prep both legs with SMITE <target> <limb> CHASTEN <body|mind|affliction> (1006: 2.90 s of balance; the CHASTEN is free after a smite)"
  2: "Break both legs. With inquisition on the target, the smite carries ANGEL PUSH (1020: 'throw a heretic to the ground') in place of the chasten"
  3: "ANGEL SAP twice (1030: 2.75 s in the record; the developer agreed to 2.5 s BASE against a prone target, #252). RECITE WRATH beside it (2771: 3.00 s of its own prayer balance)"
  4: "ANGEL ABSOLVE"

what_makes_the_drain_larger: "SAP and WRATH: each affliction; guilt, ablaze, spiritburn and tenderskin more; inquisition most of all (1030, 2771)"
clock: "PLAYER (#252, from their own figures): 8.6 s from the first leg to the absolve with the old sap, 8.2 s with the new one, one second more when the victim tumbled over a wall. With ONE leg it is one smite and one sap, 4.1 s"
how_it_fails: "A victim who cures well ends on 52 to 58% mana after two saps and a wrath. A tree or a class cure of one leg lets the victim 'stand and shield before the absolve'. 'Tumbling a wall' gives the same time"
```
This page named ANGEL EXECUTE, a kill at low HEALTH, until v4.7.562. No record of Spirituality, Devotion or Zeal has that name.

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

angel_absolve:
  skill: Spirituality
  balance: eq
  effect: "Kills a target on less than half of its maximum MANA (record 1039)"
  syntax: "ANGEL ABSOLVE <target>"

angel_sap:
  skill: Spirituality
  balance: eq
  effect: "Takes mana, more for each affliction (record 1030)"
  syntax: "ANGEL SAP <target>"

angel_push:
  skill: Spirituality
  balance: eq
  effect: "Throws the target down (record 1020). With a smite it needs inquisition"
  syntax: "ANGEL PUSH <target>"

angel_afflict:
  skill: Zeal
  balance: free
  effect: "Angel applies affliction"
  syntax: "ANGEL <affliction> <target>"

angel_panic:
  skill: Spirituality   # the 2026-10-23 post files it under Spirituality; this page files the ANGEL abilities under Zeal
  effect: "Gives fear; since 2026-10-23 it gives SLICKNESS instead if the target has hellsight (Spirituality 53)"
  syntax: "ANGEL PANIC <target>"   # ASSUMED from the ANGEL <affliction> pattern
  notes: "The Priest gives hellsight himself: RECITE REVELATIONS (record 2778, 1.60 s of prayer balance, through a shield). So panic is a salve-lock piece. No trigger of ours records fear from it"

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
  Since v4.7.562 the shield has its moment (`priestLegs`, same file): when we stand again within 10 s after we lay with both
  legs hurt, and our mana is 75% or less. One shield for each such fall. It is not worth its 3.4 s of equilibrium while we are
  down, and not with the mana high.
  Hellsight is the gate to the slickness of ANGEL PANIC (the change post of 2026-10-23 for classlead #53; the game's record 1011 still says only fear, and no log of ours has one), and it is smoked. With asthma up it stays, so the kelp goes first then,
  before guilt, spiritburn and tenderskin (v4.7.563, `AntiPriest`). Not over paralysis, and not with two lock afflictions up.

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

## Defending against a Priest

**CONFIRMED by the game records:** REBUKE HERESY (record #2777) needs a prayer of at least four verses and both guilt and spiritburn on its target: "Gives the inquisition affliction to a target suffering from both the guilt and spiritburn afflictions" (`kb/raw/abadmin/zeal_rebuke_2777.txt:18-20`). This is HERESY as a rebuke, not the HUNT HERESY defence. Inquisition cures only after both guilt and spiritburn are gone and the victim is no longer prone (`kb/raw/live/affliction_show/inquisition.txt:6`: "It cures once the victim has rid themselves of both guilt and spiritburn afflictions, and is no longer prone").

**CONFIRMED by the game records:** ANGEL PUSH (record #1020) throws its target down. It "Requires they have inquisition if combined with smite and no requirement if performed standalone" (`kb/raw/abadmin/spirituality_push_1020.txt:7-10`). A plain PUSH remains possible without inquisition. **PLAYER**, a clanmate: "can't do it off balance, so it isn't enough to finish" (clan chat of 2026-12-10, kept outside git (`.chat/raw/2026-12-10_clan-chat_priest-lobelia.txt` beside the worktrees, line 51)). The record gives equilibrium as its cooldown resource (`kb/raw/abadmin/spirituality_push_1020.txt:19`); the off-balance restriction and whether it can finish the route need a fight capture.

**CONFIRMED by the game records:** RECITE ASH (record #2765) "Delivers spiritburn" (`kb/raw/abadmin/zeal_ash_2765.txt:5-10`). RECITE GUILT (record #2776) makes focus replace its cured affliction with a new mental affliction: "Focus still cures an affliction, but it also gives a new mental affliction in the cured one's place" (`kb/raw/abadmin/zeal_guilt_2776.txt:5-12`).

**PLAYER**, a clanmate advises waiting until prepped to prioritize guilt or spiritburn. The clanmate links denying inquisition to denying the prone on the leg break (clan chat of 2026-12-10, kept outside git (`.chat/raw/2026-12-10_clan-chat_priest-lobelia.txt` beside the worktrees, line 31)). The same clanmate's "second aff" advice puts guilt/spiritburn ahead of asthma or clumsiness, with a follow-up about two-handed fighters (clan chat of 2026-12-10, kept outside git (`.chat/raw/2026-12-10_clan-chat_priest-lobelia.txt` beside the worktrees, line 41-45)). The suggestion to track prayer length is "not as a default" (clan chat of 2026-12-10, kept outside git (`.chat/raw/2026-12-10_clan-chat_priest-lobelia.txt` beside the worktrees, line 37-39)). These are player recommendations, not measured fight results.

**PLAYER**, another clanmate proposes prioritizing the corresponding affliction after these recite lines. Both are quoted from clan chat, not captured in a fight (clan chat of 2026-12-10, kept outside git (`.chat/raw/2026-12-10_clan-chat_priest-lobelia.txt` beside the worktrees, line 33)):

- Spiritburn: `"Return to ash," decrees <priest>, hands outstretched in your direction.`
- Guilt: `"Know the pain which you have caused," <priest> proselytises, finger pointed directly at you.`

**Our code:** `Algedonic.priestCanUseInquisition()` returns a boolean and a reason. It opens the defence gate for inquisition, prone, or either leg damaged, broken or mangled (`src_new/scripts/levi_ataxia/levi/levi_scripts/algedonic_defense_1.0/001_Anti_Priorities.lua:1485-1491`). Missing `selfLimbDamage` or `selfLimbDamage.config.enabled == false` returns `true, "limb tracking off"`, keeping the old cure order (`001_Anti_Priorities.lua:1482-1483`). With tracking on, either leg opens the gate when `lastHit > 0` and `(damage or 0) + lastHit * 1.3 >= 100` (`001_Anti_Priorities.lua:1493-1497`). This allows for FRAGILITY's about 30% boost to the next mace hit's limb damage (`kb/raw/abadmin/zeal_fragility_2761.txt:11-12`). The helper reads limb damage directly without the pre-restore setting or freshness gate. Its name describes our defence timing; it does not establish the attacker's current prayer length.

`Algedonic.AntiPriest` skips the guilt and spiritburn priority branches while that gate is closed. With it open, their existing order remains guilt then spiritburn. Hellsight plus asthma still comes first under its existing condition, and tenderskin remains eligible with the gate closed (`src_new/scripts/levi_ataxia/levi/levi_scripts/algedonic_defense_1.0/001_Anti_Priorities.lua:1535-1547`). The shield at two or more of the counted afflictions and the `lockGrows` return remain (`001_Anti_Priorities.lua:1516-1537`). The gate echoes its reason on first observation and when open/closed changes; its last state lives on `ataxiaTemp.priestInquisitionGate` (`001_Anti_Priorities.lua:1500-1507`).

**UNVERIFIED:** live defence timing awaits the next Priest fight with `fightlog` (`docs/live-checks.md`, Priest defence timing row). Prayer-length tracking is not built. It is stage 2 and needs a captured fight before implementation; the current helper reads only our afflictions and limb damage (`src_new/scripts/levi_ataxia/levi/levi_scripts/algedonic_defense_1.0/001_Anti_Priorities.lua:1481-1496`).

## Implementation Notes
```
Fixed 2026-11-08, not yet run in Mudlet: the target's dazzle is tracked as 'dazzled', the game's name, so a tree or a
herb can take it (priest/003; 017's rename of "dazzle" stays as a tolerance). An enemy Priest's smite highlight no
longer throws on a misspelt helper (attacks/009).

Triggers to watch for:
- "A guardian angel appears" - angel summoned
- "angel attacks you" - angel attack
- The line of ANGEL ABSOLVE is not captured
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
- ABSOLVE has a MANA threshold (50%), no health threshold
- Angel can be killed/dismissed
- Healing can be used on allies
- Sanctuary provides room protection
```
