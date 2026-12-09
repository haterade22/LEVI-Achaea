# Psion

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction | Damage | Mana Kill
- **Difficulty**: Hard
- **Lock Affliction**: Confusion (blocks EXPUNGE); a mangled head blocks it too (classlead #79, live, "this limits the block to just the Scythe kill"; record 2707 of 2026-11-13 does not show it yet)

## Skills
```
Weaving: Aldar magic thread manipulation and attacks
Psionics: Mental powers, Psi Blast, Psi Excise
Emulation: Copy and replicate abilities
```

## Core Combat Mechanics
```yaml
combat_style: "Fast momentum-based hybrid class with multiple simultaneous kill routes"

weave_mechanics:
  parry: "Psions do NOT get parried"
  rebounding: "Psions DO rebound (recent change)"
  rebound_bypass: "Unweaves, Entwine, and Finishers go through rebounding"
  miss_rate: "Psions do NOT miss naturally"
  clumsiness: "~30% miss rate with clumsiness (weave misses, prep still lands)"
  incisive_prep: "Guarantees weave doesn't miss, but no affliction delivery"

unweaving_system:
  types: [mind, body, spirit]
  mechanic: "If not cured, increases level by 1 every 4 seconds automatically"
  kill_condition: "Any TWO unweaves at level 3+ = Deconstruct instant kill"
  blocking_afflictions:
    spirit: "Asthma (smoke cure blocked)"
    mind: "Impatience/Plumbum afflictions (goldenseal blocked)"
    body: "Ferrum afflictions (ferrum blocked)"

transcendence:
  description: "Resource spent every balance via `psi transcend <blast|excise|muddle|shatter> <target>`"
  spend_types: "blast (mind ravaged), excise (mana kill), muddle (muddled), shatter (fallback/flurry setup)"
  note: "Shield is NOT a transcend function — it is stripped via `weave cleave <target>`"

impatience_delivery:
  requirement: "Target must be PRONE or have DAMAGED HEAD"
  note: "They will hit you with both simultaneously"
```

## Modes & Commands (our offense)
```yaml
# psion namespace — psion/001_Levi_Psion_Logic.lua
modes:
  mind:   "Primary — unweave pressure + mana kill via psi blast/excise (default)"
  flurry: "Damage — invert unweaves to spirit, then flurry for burst damage"

aliases:
  psmind:   "Set mind mode + dispatch"
  psflurry: "Set flurry mode + dispatch"
  psstatus: "Status display (unweave/critical levels, kill conditions, transcendence, target mana)"
  psreset:  "Reset combat state"
  psvar:    "Bring out the Varthiis servitor (enact companion varthiis)"
  psact:    "servitor act: the Varthiis strikes ALL in the room (record 2731). By hand only"
  psdebug:  "Toggle debug echoes"
dispatch: "zz — main attack dispatch (152_First_Attack); psion.setMode() / psion.dispatch()"

attack_wrapper:
  prefix: "wield right shield"
  suffix: "enact lightbind <target> (if not active) :: assess <target> :: contemplate <target>"
  note: "contemplate feeds target mana% into the `pm` global gating psi excise at 30%"

filler_afflictions:  # once both unweaves (mind+body) applied
  sever:   "clumsiness"
  puncture: "weariness"
  priority: "Priest/Occultist/Pariah get weariness first (blocks Fitness); others get clumsiness first"
```

## Kill Routes

### Primary Kill: Psi Excise (Mana Kill)
```yaml
type: execute
summary: Mana drain via Mind Ravaged + Unweaving Mind, instant kill at 30% mana

prerequisites:
  psi_blast_condition:
    description: "Need 3 of these afflictions to enable Psi Blast"
    afflictions: [unweavingmind, blackout, epilepsy, stupidity, impatience, dizziness]
  mind_ravaged:
    effect: "Every hit you take saps your mana"
    source: "Applied by Psi Blast"

steps:
  1: "Stack plumbum afflictions (stupidity, impatience, dizziness, epilepsy)"
  2: "Apply Unweaving Mind"
  3: "Once 3+ plumbum affs present, PSI BLAST (gives mind ravaged)"
  4: "Continue attacking - each hit drains mana while mind ravaged"
  5: "Unweaving Mind also drains mana as it levels"
  6: "When target at 30% mana, PSI EXCISE for instant kill"

notes: |
  Most common Psion kill path.
  Mind ravaged makes every hit sap mana significantly.
  Combined with unweaving mind for massive mana pressure.
```

### Alternative Kill: Deconstruct (Unweave Execute)
```yaml
type: execute
summary: Get any two unweave types to level 3+, then Deconstruct for instant kill

mechanics:
  unweave_leveling: "Increases by 1 level every 4 seconds automatically if not cured"
  kill_condition: "TWO unweaves at level 3+ = death"
  type_switching: "Psion can change your unweave type, must adapt dynamically"

unweave_types:
  mind:
    cure: "Eat (goldenseal/plumbum)"
    blocking: [impatience, stupidity, dizziness, epilepsy]
    note: "33% chance to cure if multiple plumbum affs"

  body:
    cure: "Eat (ferrum)"
    blocking: [addiction, haemophilia, lethargy, etc.]
    note: "More reliable cure than mind if ferrum clear"

  spirit:
    cure: "Smoke (valerian)"
    blocking: [asthma]
    special: "Cures ONE LEVEL at a time, not all at once"
    example: "Level 5 = needs 7+ smokes to fully clear (levels up while curing)"

steps:
  1: "Track unweave levels on target"
  2: "Apply blocking afflictions for chosen unweave types"
  3: "Let unweaves auto-level while target can't cure"
  4: "When any TWO reach level 3+, DECONSTRUCT for instant kill"

counter_note: |
  Don't always cure highest unweave first.
  Example: UWMind4 + Impatience + Stupidity + UWBody2
  Better to eat ferrum (guarantee body cure) than gamble on 33% mind cure.
  If plumbum cure fails, body might hit 3 and you die.
```

### Alternative Kill: High Damage Burst (Flurry)
```yaml
type: damage
summary: High Unweaving Spirit level + Flurry = percent-based damage burst

mechanics:
  flurry_damage: "Multiplies based on spirit unweave level"
  scaling: "Level 5 spirit unweave flurry = ~90% max health damage"
  damage_type: "Percent health based"

prerequisites:
  - High level Unweaving Spirit on target
  - Asthma to block smoking cures

steps:
  1: "Apply asthma to block smoke cure"
  2: "Apply Unweaving Spirit (or invert an existing critical mind/body unweave to spirit)"
  3: "Let UWS level up (auto-levels every 4s)"
  4: "At high level (4-5), FLURRY for massive burst"
  5: "Follow up with damage to finish"

flurry_mode_mechanics: |
  In flurry mode the system converts critical unweaves to spirit before flurrying:
  - `weave invert <target> mind spirit` (when criticalmind, no criticalspirit)
  - `weave invert <target> body spirit` (when criticalbody, no criticalspirit)
  Once inverted + spirit unweave present: `psi transcend shatter <target>` then
  `weave flurry <target>`.

counters:
  - "Shield"
  - "Reflections"
  - "Hinder"
  - "Cure asthma"
  - "Fly (shield while flying prevents Weave Launch pulldown)"
  - "Run away (UWS will tick down)"
```

### Alternative Kill: Bloodfire Lock
```yaml
type: affliction
summary: Special lock variant using Bloodfire mechanic

required_afflictions:
  - bloodfire: "Special Psion affliction"
  - haemophilia: "Prevents clotting effectively"
  - bleeding: "200+ bleeding"
  - impatience: "Blocks focus"
  - anorexia: "Blocks eating"

notes: |
  Alternative lock route.
  Bloodfire synergizes with bleeding and haemophilia.
```

## Group Combat Tactics
```yaml
role: "Fast affliction and mana pressure"

primary_tactics:
  - "Psi Blast targets to give mind ravaged"
  - "Unweave pressure while group damages"
  - "Lightbind to hinder escape"
  - "Mana drain assists lockdown"

notes: "Very fast class that can pressure multiple kill routes"
```

## Group round (`sr`)
`sr` on a Psion runs `psionGroup.dispatch` (`src_new/scripts/levi_ataxia/levi/levi_scripts/psion/002_Psion_Group.lua`; the
branch is in `src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua`; test `src_new/tests/test_psion_group.lua`).
`zz`, `xx` and `vv` stay the solo round (`001`). One `free` queue, each command its own send (the first `queue addclearfull free`,
the rest `queue add free`; never a `;` or `::` inside an entry). Guards (each a held round with a decision-log reason): not Psion,
no target, aeon, balance or equilibrium down, target not in `ataxia.playersHere`, rebound hold, prone-shield hold, and
`combatQueue()` (run first; a new target or Deliverance holds the round; its raw commands go as their own send).

| Rung | Main action | Source |
|---|---|---|
| 0 | both arms out: ONE psionic, no shield wield, no riders a and b. At transcendence 100 `psi transcend <x> <t>`; below 100 the direct `psi <x> <t>` (record 2723: the argument works at full transcendence only). x = excise (fresh reading strictly under 30), blast, muddle, shatter; no excise without a fresh reading. Solo (`001` Priority 0): the same test on `pm` (excise at 30 or under), one psionic, never two excises | `001` `buildAttack`; records 2720, 2715, 2750, 2725 |
| 1 | target shield: `weave cleave` | record 2360 (strips shield and rebounding, knocks prone) |
| 2 | fresh mana reading of THIS target strictly BELOW 30% (the reading is not floored): `psi excise`; skipped when the transcend rider already excises | record 2725 ("Requires below 30% of mana") |
| 3 | `psion.canDeconstruct()`: `weave deconstruct` | `001` |
| 4 | rebounding, no shield, `config.cleaveRebounding` (default true): `weave cleave` | record 2360 |
| 4b | `config.lightbind` (default false) and not lightbound: `enact lightbind` | `001` suffix |
| 5 | target standing: `weave overhand` | record 2361 (knocks down, stupidity) |
| 6 | prone, no impatience: `weave overhand` | record 2361 ("already knocked to the ground ... impatient") |
| 7 | default: `weave deathblow` | record 2371 (asthma, bleeding, more when prone) |

Riders, in queue order: (a) `psi transcend excise|blast|shatter <t>` only at `ataxiaTemp.transcendence` 100 (excise at a fresh reading
strictly under 30, blast when `psion.canPsiBlast()` and not mind ravaged, else shatter); (b) `weave prepare <x>` only when x differs
from the game's last "You prepare to alter future creations to possess the <x> modification." line (global `tprepare`, trigger
`prepare/001_Prepare_Capture.lua`; record 2365: a preparation lasts until changed; no send-time stamp, so a refused prepare goes again):
`insubstantial` while the target reflects, or has rebounding when the main action is not a cleave (it bypasses both and strips
neither, record 2365: NEVER under a cleave), else the first the target lacks of paralysis/disruption, asthma/vapours (skipped when the
main action is deathblow), haemophilia/laceration, clumsiness/dazzle, epilepsy/rattle; (c) `assess` and `contemplate`, each at most
once per 4 s per target, only with the trait that makes it free (`ataxia_assessFree`, `ataxia_contemplateFree`, `031_Traits`), and
BEFORE the main action (queued after it they wait in `free` for balance/eq and the next press wipes them). The rider goes before
overhand and deathblow too: 517's pattern ("into the face of") may not match our line (the captured row says "into the head of"),
and 522's line is not captured (live-check rows 72-73). A paralysed Psion holds the round (every weave and psionics record:
"Useable paralysed: No"), but only AFTER `combatQueue()`, whose commands go out: it sends the lock escape `psi manipulate touch tree`. No flurry, no exsanguinate in v1.

The mana reading is `ataxiaTemp.manaReading = { who, pct, at }`, written by trigger `645_Contemplate.lua` for the person on the
line (unfloored percent, `cm / mm * 100`); fresh = same person as `target` and at most 8 s old. The triggers that reset `pm` for a
person (401, 405, 485, apostate 006, the enemy crystal tattoo) clear it for that person. It is NOT `ataxiaTemp.contemplate`: `apostate/002_Deadeyes` reads
`not ataxiaTemp.contemplate` as "no reading", and 645 clears that key on each line. The global `pm` (solo) is unchanged.

## Hindering Psions
```yaml
most_effective:
  clumsiness:
    effect: "~30% miss rate on weave attacks"
    note: "Weave prep still lands, but weave attack misses"

  paralysis:
    effect: "Standard hinder"
    priority: "High"

  lethargy:
    effect: "Slows them down"
    priority: "Medium"

shield:
  effect: "Significantly slows their offense"
  weakness: "Stripped with `weave cleave <target>` (prioritized when shielded), not transcend"
  records: "The game's records (2026-11-13, `kb/classes/shield.md`): CLEAVE 2360 and nine Psionics records
    (BLAST, MUDDLE, SHATTER and six more) say they bypass a shield; the other Weaving and all Emulation attacks say a
    shield blocks them. EXCISE 2725 says `non-aggressive`, and no log we hold shows an EXCISE. At 30% mana or less
    the shield round already sends `psi transcend excise <target>` before the cleave (`psion.buildAttack`, priority 1),
    so no change is needed. Every Weaving record but PREPARE, and every Emulation record, says `Requires arms: 1`: the attacker
    needs at least one unbroken arm (the user, 2026-11-13). No Psionics record states an arm. So two broken arms
    stop a Psion's weaves and Emulation, and since v4.7.499 our offence then sends the transcend alone, with no
    shield wield and no lightbind (`psion.armsOut`, which reads the shared `ataxia_selfArmsOut`
    in `self_limb_tracking/002` since v4.7.500; a broken, damaged or mangled arm counts as out;
    test `test_psion_arms.lua`). Against a Psion, breaking both arms leaves only Psionics."

reflections:
  effect: "TREMENDOUSLY shuts down their offense"
  mechanics: |
    Reflection hits give them:
    - No limb prep
    - No damage
    - No afflictions
    - NOT EVEN the weave prep
  bypass: "WEAVE PREPARE INSUBSTANTIAL: 'your attacks bypass auras of rebounding and reflections (but do not strip them)'
    (record 2365, kb/raw/abadmin/weaving_prepare_2365.txt). It takes the place of the free affliction"
  our_offense: "psion.targetReflects: for 5 s after a row about the target's reflections (triggers 797 and 798, anyone's
    strike; kept for each name, so a row about another person does not end it) every round prepares insubstantial. In our fight logs the next such row about one person came within 4.3 s in
    32 of 35 gaps. Not seen live"
  developers: "Reflections stay; the Varthiis servitor is their answer for the Psion (classleads #77, #82). Open: does
    one ACT take a reflection, and what does it cost (record 2731 gives one 4.00 s of equilibrium for the whole ability)"
  note: "Use liberally if you have reflections"

rebounding:
  effect: "Slows them down"
  weakness: "Unweaves, entwine, finishers bypass rebounding (players); the other weaves with INSUBSTANTIAL prepared (record
    2365). Our offense reads the target's shield only, not its rebounding"
```

## Offensive Abilities
```yaml
# Weaving
weave:
  skill: Weaving
  balance: eq
  effect: "Primary attack with weave prep affliction"
  syntax: "weave prepare <prep> :: weave <attack> <target>"
  notes: |
    Split into two queued sub-commands: `weave prepare <prep>` (free aff)
    then `weave <attack> <target>` (attack = overhand/backhand/deathblow/
    unweave/deconstruct/flurry/cleave). Prep is the free affliction on
    every attack.
  weave_prepare_affs:
    disruption: paralysis
    laceration: haemophilia/bleed
    vapours: asthma
    rattle: epilepsy
    insubstantial: none (passes reflections and rebounding)
  prepare_priority: |
    insubstantial while the target has reflections, else: laceration if mind-ravaged (bleed pressure) → disruption (paralysis)
    → laceration (haemophilia) → vapours (asthma) → rattle (epilepsy/fallback).
    Flurry mode: rattle when impatience present but no epilepsy.
  head_attacks:
    overhand: "Break head + deliver impatience (needs damaged head OR prone)"
    backhand: "Break head + deliver stupidity/dizziness"
    deathblow: "Break head + deliver asthma + bleed"

weave_launch:
  skill: Weaving
  balance: eq
  effect: "Pull flying target down"
  syntax: "WEAVE LAUNCH <target>"
  blocked_by: "Shield while flying"

lightbind:
  skill: Weaving
  balance: eq
  effect: "Hinder target from leaving"
  syntax: "enact lightbind <target>"
  applied_as: "Suffix on every attack when lightbind not already active"
  range: "Works 1 room away - must move 2 rooms to escape"
  cooldown: "~4 second window after falling before can reapply"
  note: "Watch for when it falls to escape"

entwine:
  skill: Weaving
  balance: eq
  effect: "Binding attack"
  syntax: "ENTWINE <target>"
  notes: "Goes through rebounding"

flurry:
  skill: Weaving
  balance: eq
  effect: "Burst damage scaled by spirit unweave level"
  syntax: "weave flurry <target>"
  setup: "Preceded by `psi transcend shatter <target>`; flurry mode inverts unweaves to spirit first (weave invert <target> mind|body spirit)"
  damage: "Level 5 UWS = ~90% max health (source not recorded; our platinum hand mirror, weaving_mastery 3, adds to weaving damage and our Collar of Agatheis, magic_damage 3, to magical damage, so a figure from our fights already holds both)"

# Psionics
psi_pulse:
  skill: Psionics
  balance: "1.00 seconds of equilibrium (the AB 3292 text, kb/raw/ab/psionics_pulse_2026-10-23.txt; no reading in a log; ours about 0.85 s with the Aldar Diadem)"
  effect: "Sense exactly how heavily the target is bleeding; no affliction"
  syntax: "PSI PULSE <target>"
  notes: "New 2026-10-23 (kb/raw/ab/psionics_pulse_2026-10-23.txt). Adventurers only, 2974 lessons. A bleeding readout for a damage plan; the output line is uncaptured and our code does not use it"

psi_blast:
  skill: Psionics
  balance: eq
  effect: "Apply mind ravaged (every hit saps mana)"
  syntax: "psi transcend blast <target>"
  requirement: "3 of: unweavingmind, blackout, epilepsy, stupidity, impatience, dizziness"
  notes: "Key to mana kill route. Blast is one of the psi transcend spend types."

psi_excise:
  skill: Psionics
  balance: eq
  effect: "Instant kill at 30% mana"
  syntax: "psi excise <target>"
  requirement: "Target at 30% mana or below (target mana% tracked via `contemplate` suffix → `pm` global)"
  notes: "Main mana execute; transcend spends `psi transcend excise <target>` when mana <= 30%"

# Unweaving
unweave_mind:
  skill: Weaving
  balance: eq
  effect: "Apply unweaving mind (auto-levels, mana drain)"
  syntax: "weave unweave <target> mind"
  cure: "Eat goldenseal/plumbum herb"
  blocked_by: [impatience, stupidity, dizziness, epilepsy]

unweave_body:
  skill: Weaving
  balance: eq
  effect: "Apply unweaving body (auto-levels)"
  syntax: "weave unweave <target> body"
  cure: "Eat ferrum herb"
  blocked_by: [addiction, haemophilia, lethargy]

unweave_spirit:
  skill: Weaving
  balance: eq
  effect: "Apply unweaving spirit (auto-levels, setup for flurry)"
  syntax: "weave unweave <target> spirit"
  cure: "Smoke valerian (ONE level at a time)"
  blocked_by: [asthma]
  special: "Cures one level per smoke, not all at once"

deconstruct:
  skill: Weaving
  balance: eq
  effect: "Instant kill when 2 unweaves at level 3+"
  syntax: "weave deconstruct <target>"
  requirement: "Any TWO unweave types at level 3+ (readiness detected via the criticalmind/criticalbody/criticalspirit afflictions, >= 2 present)"

psi_transcend:
  skill: Psionics
  balance: eq
  effect: "Resource spend, chosen every balance"
  syntax: "psi transcend <blast|excise|muddle|shatter> <target>"
  types:
    excise: "Mana execute (<= 30% mana)"
    blast: "Apply mind ravaged (psi blast condition met, not yet ravaged)"
    muddle: "Apply muddled (when not already muddled)"
    shatter: "Fallback / flurry setup"
  note: "There is no bare TRANSCEND command. Shield is stripped separately via `weave cleave <target>`."

weave_cleave:
  skill: Weaving
  balance: eq
  effect: "Strip target's shield"
  syntax: "weave cleave <target>"
  note: "Prioritized when target is shielded"
```

## Defensive Abilities
```yaml
expunge:
  skill: Psionics
  effect: "Active heal - cures any mental affliction"
  syntax: "EXPUNGE"
  priority: "Cures impatience FIRST if present"
  blocked_by: [confusion]
  notes: "Confusion is their class-specific lock affliction"

secondskin:
  skill: Weaving
  effect: "Weave defense - decent protection"
  syntax: "WEAVE SECONDSKIN"
  notes: "Main defensive buff (cloth armor class)"

wavesurge:
  skill: Weaving
  effect: "Move 1-3 rooms in random direction"
  syntax: "WAVESURGE"
  cooldown: "2 minutes"
  notes: "Can go around corners - slippery escape"

psi_projection:
  skill: Psionics
  effect: "Set projection point to swap with"
  syntax: "PSI PROJECTION"
  blocked_by: "Monolith"
  notes: "Can teleport back to projection"
```

## Passive Cures
```yaml
expunge:
  cures: [mental_afflictions]
  priority: "Impatience cured FIRST"
  blocked_by: [confusion]
  trigger: "Active ability"
  notes: |
    Confusion is their class-specific lock affliction.
    Serpents need to modify typical approach.
    Classes with on-demand confusion fare better.
```

## Limb Strategy
```yaml
enabled: partial
primary_targets: [head]

limb_mechanics:
  head_damage:
    level_1: "Allows impatience delivery"
    usage: "Setup for mana kill route"

notes: |
  Psions use head damage to enable impatience delivery.
  Not a traditional limb class but head prep matters.
  Impatience only given if prone OR damaged head.
```

## Bashing (PvE) — v4.7.128 overhaul
```yaml
attack_command: "weave deathblow <target>"
attack_skill: Weaving
panoply_boon: "weave flurry <target> replaces deathblow while psionPanoply (Mnemosyne, v4.7.126 — flurry damage scales 60-200% per strike landed)"
psi_shatter: "ONLY at full transcendence, free, first in the round (v4.7.356) -- see 'The round today' below"

shielded: |
  rageraze + rage>=17: "weave pulverise <t>;<weave>" — pulverise breaks on RAGE (no
  balance), so the damage weave lands the SAME round. Otherwise: "weave cleave <t>"
  always (the pre-128 branch could build an EMPTY command without rageraze, or
  double-break with it).

battlerage: |
  Psion OWNS its battlerage (ataxiaBasher_psionBattlerage, 002) — triggers 330-332
  have no Psion fire-lines, so the old assembler branch (gated on
  battleRage_Timers.special) was Regrowth-only forever. Timer-free send-side epoch
  stamps (ataxiaTemp.psionBrAt) with wiki cooldowns. Priority:
    reap (culling, 36 rage) > psi devastate (36, 23s) > weave whirlwind (25, 23s)
    > weave barbedblade (14, 16s filler).
  Regrowth (anti-heal vines, 24 rage, 35s): OPT-IN via ataxiaBasher.psionRegrowth
  (lua-set flag, no alias yet) — priority when enabled; for self-healing denizen
  areas ("tending his wounds" mobs).
  v4.7.129 hardening (found by the Golden Dragon review of this same pattern):
  (1) a pick stays PENDING (ataxiaTemp.psionBrPending, ~3s) and replays verbatim
  across the basher's 0.3s addclearfull re-queue loop — stamping per rebuild burned
  the rotation phantom-style (only the last rebuild's pick ever fired); the rotation
  advances only after the hold expires. (2) psionBashing computes the battlerage
  LAZILY after the shielded early-return — the shielded branch sends no battlerage,
  so the eager call burned the pick's cooldown stamp unsent every shielded round.

eq_riders: |
  ONE equilibrium-SPENDING action per round (v4.7.351), in this order -- see below:
  enact wrath — below 50% HP (75% with the Roth boon), 120s send stamp (30s with Roth; user, v4.7.361);
                fires even on shielded rounds (heal first). Grants clarity+rupture. It sent
                `enact roth` -- the BOON's name -- until v4.7.360, and never fired.
  psi transcend — re-upped when the GMCP psitranscend defence drops (10s TIMESTAMP hold,
                v4.7.351; it was a tempTimer-cleared flag that could wedge).
  enact rupture / enact clarity — boon keepers (Bloodletter's Fury / Razor Clarity).
  (no paid shatter since v4.7.356 -- shatter goes out free at full transcendence only)

keepers: |
  weave secondskin — re-woven when the defence drops; BALANCE-based (3.0s) so it
  REPLACES that round's swing; skipped while shielded (break the shield first).
  Defence name map (v4.7.128) also recognizes indomitability + clarity now.
```

### The round today (v4.7.356)

**Chain order** (one queued `freestand` entry; the commands run back to back):

0. **Foresight** -- with Prophet of Creation (v4.7.359): `psi foresight <t>` first, whenever it is off
   its ~30s cooldown and the target is at 50%+ health. Free; the denizen's next attack misses.
1. **Free shatter** -- at FULL transcendence, unshielded: `psi shatter <t>` FIRST. It costs no
   equilibrium but REQUIRES equilibrium and balance to execute (user, 2026-09-25: *"it does need EQ
   and Balance to execute but costs no EQ. Just requires it"* -- the wiki's "while off equilibrium"
   is wrong). Anything ahead of it that spent equilibrium would leave it none, so it goes first.
2. **At most one equilibrium-spending action**, the first that applies: `enact wrath` (below 50% HP; 75% and every ~35s with Roth)
   > `psi transcend` (defence dropped) > one boon keeper (`enact rupture` for Bloodletter's Fury, then
   `enact clarity` for Razor Clarity). **No paid shatter** (v4.7.356) -- see below. If none of
   those went and **Earthquake** is held: `enact upheaval` (v4.7.357; 2+ denizens, 50%+ HP,
   unshielded).
3. Battlerage (`ataxiaBasher_psionBattlerage`) -- its own resource.
4. The weave: `weave flurry` with Panoply, else `weave deathblow` (2.20s, the fastest weave).
   Shielded: `weave pulverise` (rage) + the weave, else `weave cleave`. Secondskin down: `weave
   secondskin` replaces the weave, and the free shatter and upheaval still ride (secondskin spends
   balance).

**Weaves are the rotation; shatter is the reward** (user, v4.7.356: *"you keep using Psi shatter
when we should be using weavings. Therefore, we should only use PSI Shatter when at 100 transcendence!
PSI Shatter target;Weave deathblow target"*). v4.7.352-355 also spent idle equilibrium on a PAID
shatter (AB 2750: 3.10s of equilibrium) -- but the queued round needs equilibrium AND balance, so
that held every weave back to shatter's equilibrium, and weaves are what build transcendence. The
full-transcendence spend lives in `psionTranscendSpend(sp)` (basher/002): shatter, or radiate with
Psiwave.

**Boons** (Mnemosyne; all latched by BOONS row, claim line, and the generic row re-latch):

| Boon | Flag | Effect on the round |
|---|---|---|
| Panoply | `psionPanoply` | `weave flurry` replaces `weave deathblow` |
| Bloodletter's Fury | `psionBloodletter` | keep rupture up (`enact rupture`) "every time it is available": weaves unblockable, +50% base, 20% faster balance. Since v4.7.361 the keeper believes the game's lines -- up "Your vision sharpens, allowing you to perceive the locations of every vein...", already "Your blows will already rupture veins and arteries." (psion/007), down "Distractions reassert themselves, your mental clarity returning to mundane levels." (psion/008; reads like clarity's, but the user confirmed "It is rupture dropping") -- down clears the hold so the next round re-enacts; the belief expires after 20s. All three are highlighted bold `deep_pink` (highlighting/067, v4.7.364) |
| Razor Clarity | `psionRazorClarity` | keep `clarity` up (`enact clarity`): +50% damage, +2% crit; clarity also speeds equilibrium |
| Mindbreak | `psionMindbreak` | none -- multiplies the one free shatter per full transcendence (+500%) |
| Psiwave | `psionPsiwave` | **`psi radiate` replaces `psi shatter`** as the full-transcendence action (v4.7.355; no target, hits every denizen with magic damage). Wins over Mindbreak by the user's word |
| Roth (combo: Razor Clarity + Bloodletter's Fury) | `psionRoth` | `enact wrath` below **75%** HP (not 50%) on a 30s lockout instead of 120s (v4.7.360; lockouts set by the user in v4.7.361). Wrath grants clarity and rupture, so with Roth the keepers rarely need to buy them |
| Earthquake | `psionEarthquake` | **`enact upheaval`** (AB 2730, 2.30s eq) on idle equilibrium: blunt damage to every denizen "when it summons rubble" (v4.7.357). Only with 2+ denizens (`ataxiaBasher.upheavalAt`), at 50%+ HP, unshielded -- the rubble blocks our own exits. Costs a deathblow round 0.10s, flurry nothing |
| Prophet of Creation | `psionProphet` | **`psi foresight <target>` first in the round** (v4.7.359; no tree/shield -- "that is optional") whenever off cooldown and the target is at 50%+ HP (a denizen that dies before it swings would leave the prediction unfulfilled, which the AB says stuns). The cast line starts the 30s cooldown (psion/005), the refusal retries in 5s (psion/006); building a round only takes a 2s hold, because a rebuilt round replaces the queued one. v4.7.358 had it latch-only: `psi foresight <t> <tree|shield>` works on denizens and makes the next attack against us miss, but a prediction that does not come true STUNS us, and denizens only ever SHIELD. Free, per the user. **Tested in game:** the prediction is the denizen's next attack -- "Your prediction comes to pass, and you effortlessly avoid the attack from <denizen>." -- came true in under 0.3s, no stun. **Cooldown ~30s** (user's estimate), refused with "Your mind has not yet recovered enough to pierce the fabric of time once again." -- one avoided attack per ~30s. Unknown: what happens when the denizen dies or never swings (the AB's stun), and the window |

**Earthquake and our own rubble.** Leaving over rubble is a slow clamber ("You begin to slowly clamber
over the rubble that blocks your way."). The explorer's 5s move timeout used to read that as a failed
move; trigger `mnemosyne/104` now calls `M.onClamber()`, which gives the move 10s instead (once per
move). Still unknown: the cast and damage lines, and whether a cast with every exit already rubbled
does anything.

Keeper holds are TIMESTAMPS (`ataxiaTemp.psionKeepAt[def]`): clarity 12s, rupturesight 4s (rupture's
AB text is "your next four blows", so it reads like a charge and gets the shorter guard). A keeper that fires marks the round's
equilibrium spent -- it did not until v4.7.352, which would have chained keeper + shatter.

**Transcendence tracking** (`ataxiaTemp.transcendence`): `psion/001` reads the build line ("...you are
N percent of the way to full transcendence.", 94 chars) and the decay line ("Your inaction causes...
only N percent of the way to transcendence.", **128 chars -- the server wraps it**; matched on its
first row since v4.7.349); `psion/002` sets 100 and **re-queues the round at once**
(`ataxiaBasher_requeueNow`, v4.7.352 -- the queued entry was built before the line, so the shatter
came a round late); `psion/003` zeroes it ("fall out of their transcendent state" / "no longer in
harmony"); `psion/004` gags the decay line's wrapped tail. Tests: `test_basher_psion.lua`,
`test_basher_psion_boons.lua`, `test_trigger_wrap.lua`.

## PvE Ability Audit (2026-07-27, full wiki review: Psion/Weaving/Psionics/Emulation)

Four-page sweep, every ability categorized for denizen hunting. Wiki caveats: no skill
ranks or mana/willpower costs render on any page (only balance/eq times); `PSI SHATTER`
and the Panoply boon post-date the wiki entirely (shatter is presumably the newer
transcendence-100 spender). Weaving costs BALANCE (2.2–2.6s); Psionics/Emulation cost
EQUILIBRIUM — the two channels interleave, and at transcendence 100 one psionics action
fires off-eq at zero cost.

### In use by the basher today
| Ability | Why |
|---|---|
| `WEAVE DEATHBLOW` (2.20s bal) | Fastest single-target damage weave — the default bash |
| `WEAVE FLURRY` (2.60s bal) | The bash under the Panoply boon (60–200% per strike) |
| `WEAVE CLEAVE` (2.30s bal) | Strips shield AND rebounding, prones — the shield answer |
| `PSI TRANSCEND` / `PSI SHATTER` | Weaves charge transcendence; at FULL transcendence `psi shatter <t>` goes out free, first in the round (costs no eq but REQUIRES it), and ONLY then (v4.7.356 -- a paid shatter every round held the weaves back) |
| Battlerage raze | Shielded targets only |

### Should wire next (priority order)

**Status 2026-09-25:** ROTH, SECONDSKIN and the battlerage rotation shipped in v4.7.128; the Emulation
keepers (clarity, rupture) ship boon-gated since v4.7.349. Still open: PSI EXPAND (idle-equilibrium
mana top-up -- now competes with shatter for that equilibrium), WEAVE RALLY (second heal behind
roth), PSI SPLINTER (equilibrium shieldbreak -- test first), and the test-first list below.
| Ability | Cost | PvE case |
|---|---|---|
| `ENACT ROTH` | 1.30s eq (base; ours x0.85 with the Aldar Diadem), 3-min cd, needs HP<50% | Emergency heal + free clarity/rupture defs — belongs in the danger/heal ladder before any flee |
| `WEAVE SECONDSKIN` | 3.00s bal, defence | Resistance to ALL damage types — belongs in defence keepup |
| Battlerage rotation | rage | Barbedblade 14 (DoT opener) → Whirlwind 25 → Devastate 36 (nuke); **Pulverise 17 = rage-cost shieldbreak** (saves the cleave balance); Regrowth 24 vs self-healing denizens ("tending his wounds"!); skip Terror (fear scatters mobs) |
| `WEAVE RALLY` | 2.30s bal | Self-heal that OVERHEALS — costs a swing, so: pre-pull overheal + low-HP alternative to fleeing |
| `PSI EXPAND` | 3.00s eq (base; ours about 2.55s) | Mana top-up between pulls (big under Haemophiliac's +20% mana costs) |
| `PSI MANIPULATE` | 3.30s eq | Act THROUGH paralysis — synergy with the basher's attack-gate (paralysing denizens) |

### Test in game before wiring
| Ability | Question |
|---|---|
| `WEAVE MIRIAD` | Copies mirror every attack at 50% damage onto RANDOM room targets — free cleave in Mnemosyne swarm rooms IF they hit denizens without pulling extra aggro |
| `ENACT INDOMITABILITY` | Absorb-images (3 hits each), Self-targeted with no adventurers-only flag — if they block denizen swings, refresh between pulls |
| `PSI SPLINTER` (2.00s eq, denizen-legal) | Eq-based shieldbreak — as the transcendence-100 spender it could strip shields for FREE without touching weave balance |
| `ENACT GUIDEDSTRIKE` | Crit buff — but does NOT stack with a paragon artefact; redundant for us (armour system runs paragons) unless a profile drops them |
| `ENACT CLARITY` | Faster eq recovery — helps the eq-side utility cadence; Roth grants it free |
| `WEAVE PREPARE INSUBSTANTIAL` | Passes rebounding and reflections, strips neither (record 2365). Open: does it help against denizens |

### Utility (situational)
`PSI PROJECTION` (safe-room anchor: pre-place, swap back after a flee — 3 swaps),
`ENACT COMPANION` Aklan (remote room-content scouting — recon synergy with Bloodscent),
`ENACT BARTER` (gold → endurance on marathons), `ENACT WAVESURGE` (random-direction
panic teleport — last resort only), `PSI EXPUNGE` (self mental-cure, impatience first),
`PSI VANISH` (slip past aggro — unverified vs denizens).

### PvP-only (no PvE value — do not wire into the basher)
All affliction weaves (overhand, backhand, hamstring, entwine, lightsteal, puncture,
sever, exsanguinate, launch, prepare's affliction modes), the entire unweave kill route
(unweave, invert, deconstruct, sensitivity), the mana-kill chain (psi blast, excise,
contemplation), psi combustion/foresight (see Prophet of Creation above)/muddle/radiate/link/perception/insertion/
ironwill/breakthrough, and Emulation's destruction/imposition/painshift (all flagged
adventurers-only), lightbind, lifebond, soulmark, reprise, discordance, upheaval
(blocks our own escape routes -- EXCEPT with the Earthquake boon, v4.7.357, which makes it room-wide
damage; see the boons table), rupture (denizen bleed value marginal; Roth grants it
free anyway).

## Fighting Against This Class
```yaml
priority_cures:
  - impatience: "EAT GOLDENSEAL - blocks focus, enables psi blast condition"
  - asthma: "EAT KELP - blocks smoke cure for spirit unweave"
  - unweaving_spirit: "SMOKE VALERIAN - cures ONE level at a time"
  - unweaving_mind: "EAT GOLDENSEAL - 33% chance with other plumbum"
  - unweaving_body: "EAT FERRUM - more reliable cure"
  - stupidity: "EAT GOLDENSEAL - slows curing, psi blast condition"
  - prone: "STAND - they need prone/head damage for impatience"

dangerous_abilities:
  - psi_excise: "Instant kill at 30% mana"
  - deconstruct: "Instant kill with 2 unweaves at level 3+"
  - flurry: "~90% HP damage at high spirit unweave"
  - psi_blast: "Mind ravaged = every hit drains mana"
  - lightbind: "Movement hinder, works 1 room away"

avoid:
  - "Having 3+ plumbum afflictions (enables psi blast)"
  - "Letting any TWO unweaves reach level 3 (deconstruct)"
  - "High spirit unweave (flurry burst)"
  - "Being mind ravaged while low mana"
  - "Standing in lightbind range (need 2 rooms away)"
  - "Letting mana drop to 30% (psi excise)"

lightbind_escape:
  window: "~4 seconds after lightbind falls"
  range: "Works 1 room away - move 2 rooms to escape"
  note: "Have loud reflexes for when lightbind falls"

reflection_note: |
  If you have reflections, USE THEM LIBERALLY.
  Reflection hits = no limb prep, no damage, no afflictions, not even weave prep.
  They have a bypass prep but it's costly.

unweave_curing_priority: |
  Don't always cure highest unweave first.
  Example: UWMind4 + Impatience + Stupidity + UWBody2
  - Eating ferrum = guaranteed body cure
  - Eating goldenseal = 33% chance to cure mind (might get stupidity/impatience)
  Choose the GUARANTEED cure to prevent second unweave hitting 3.

recommended_strategy: |
  MANA SIP PRIORITY when mind ravaged or near psi blast condition.
  Track unweave levels - TWO at 3+ = death.
  Apply CLUMSINESS for ~30% miss rate on weaves.
  Apply CONFUSION to block their Expunge cure.
  Shield often - slows them down significantly.
  Use REFLECTIONS liberally if you have them.
  Get back on feet FAST - prone + head damage = impatience.
  Cure impatience, then drop priority when prone to avoid pin.
  When lightbind falls, you have ~4 seconds to run.
  Need to move 2 ROOMS away to escape lightbind range.
  Can hinder them after leaving (gravehands/leg break/iceground).
```

## Implementation Notes
```
Triggers to watch for:
- "weaves at you" - weave attack incoming
- "unweaves your mind/body/spirit" - unweave applied
- "psi blasts you" - mind ravaged incoming
- "mind ravaged" - every hit now drains mana
- "psi excise" - mana kill attempt (30% threshold)
- "deconstructs" - unweave kill attempt
- "flurry" - burst damage incoming
- "lightbinds you" - movement hinder active
- "lightbind fades" - 4 SECOND WINDOW TO RUN
- Unweave level messages
- Mana drain messages

GMCP considerations:
- Track gmcp.Char.Afflictions for afflictions
- Track gmcp.Char.Vitals.mp CRITICALLY (30% = death)
- Unweave levels need message parsing
- Track plumbum affliction count for psi blast condition

Edge cases:
- Psions don't get parried
- Psions DO rebound (unweaves/entwine/finishers bypass)
- Psions don't miss naturally (~30% miss with clumsiness)
- Incisive prep = no miss but no affliction
- Unweaves auto-level every 4 seconds
- Spirit unweave cures ONE level at a time (not all)
- Deconstruct = instant kill at TWO level 3+ unweaves
- Psi Excise = instant kill at 30% mana
- Impatience only delivered if prone OR head damaged
- Lightbind works 1 room away - need 2 rooms to escape
- ~4 second window after lightbind falls to run
- Expunge cures impatience FIRST (blocked by confusion, and by a mangled head: classlead #79)
- Reflections almost completely shut them down
- Transcend = resource spent every balance (blast/excise/muddle/shatter); shield stripped via weave cleave
- Wavesurge = 1-3 rooms random direction (2 min CD)
- Psi Projection blocked by monolith

Psi Blast Condition (need 3 of):
- Unweaving Mind
- Blackout
- Epilepsy
- Stupidity
- Impatience
- Dizziness

Unweave Cure Methods:
- Mind: Eat (goldenseal/plumbum) - shared with other plumbum affs
- Body: Eat (ferrum) - more reliable if ferrum clear
- Spirit: Smoke (valerian) - ONE level per smoke

Kill Thresholds:
- Psi Excise: 30% mana
- Deconstruct: TWO unweaves at level 3+
- Flurry: High spirit unweave (~90% HP at level 5)
```


## PvE: the battlerage replay record stores the KEY (v4.7.193)

`ataxiaTemp.psionBrPending` must be `{ verb = ab.key, cmd = <full command> }`. The ready-line
feed (`basher/011`) releases a held pick by comparing `pend.verb` against the `BR_READY_MAP`
key (`barbedblade`, `whirlwind`, `devastate`, `regrowth`). Storing the command string
(`"weave barbedblade"`) there -- as this rotation did until v4.7.193 -- means the release never
matches and a stale pick is replayed for the rest of its 3s window after the game has already
said the ability is ready.

## Defending the unweave kill (package side, v4.7.276)

`ataxia_defaultCuringPrios()` prices all three families identically, because the kill condition is
**any two unweaves at level 3+** -- so pricing two of them leaves the third as the cheap way through:

```
unweavingbody / unweavingmind / unweavingspirit = 25   (BASE -- levels 1-2, deliberately parked)
                              3 / 4 / 5         = 2    (3+ is critical, 5 is near-kill)
```

**`unweavingspirit` had no entry at all** until v4.7.276 and ran on the server's own default while
body and mind were tuned -- and it is the one cured on a *different* balance (smoke valerian, one
level at a time), so it was both the cheapest to leave and the slowest to clear.

The low levels are parked on purpose: `Algedonic.AntiPsion` prioaffs mind and body at 2+ stacks, and
`CURING PRIOAFF` is a TEMPORARY prioritisation that writes nothing stored -- so the parked base and
the prioaff are not in conflict, they are the two halves of "ignore it until it matters".

Since v4.7.562 that rule can run: the game sends `unweavingmind (2)`, and our decoder did not read that form. With two of the three at
2 or more the higher of mind and body goes before the lock, because DECONSTRUCT needs two at 3
(`Algedonic.unweavingFirst`, also in `_preLock`). With one, two of asthma, slickness and anorexia go first. Not yet seen in a fight.

---

> Moved verbatim from `CLAUDE.md` on 2026-11-13 (`docs/adrs/002-knowledge-delivery-tiers.md`). Until then every session loaded this text. It is not yet reconciled with the other documents of this subject: where they disagree, check the code or the game source, then correct the wrong one.

## Psion Combat System

Weave-based combat with 2 modes (mind/flurry) and 3 simultaneous kill routes: Psi Excise (mana kill), Deconstruct (unweave execute), Flurry (damage burst). Unified `psion` namespace with V3 integration and rebounding handling.

**Full documentation**: See `memory/psion.md` (kill routes, weave selection priority, rebounding bypass rules, V3 integration, config)

**Key file:** `psion/001_Levi_Psion_Logic.lua`. **Namespace:** `psion`. **Class docs:** `.claude/classes/psion.md`
