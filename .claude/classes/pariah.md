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

## Group round (`sr`)

### Design

Choose damage with plague support on the called target. WRACK's game record says
"The suffering is increased for each of the plagues" and "Does damage"
(`kb/raw/abadmin/memorium_wrack_2856.txt:8`, `:11`). STING's record describes pain
and delivery of the swarm's plague (`kb/raw/abadmin/pestilence_sting_2887.txt:7`).
VIRULENCE lists healthleech, slickness, darkshade and anorexia conversions
(`kb/raw/abadmin/pestilence_virulence_2883.txt:12`). These support a damage round
without building the solo latency or scourge setup. This is a design choice, not
evidence that this round wins group fights. The operational facts remain UNVERIFIED
below. Use these records rather than the older generic ability examples above.

The implementation is
`src_new/scripts/levi_ataxia/levi/levi_scripts/pariah/002_Pariah_Group.lua`.
In this section, `pariah/002` means that file. Its public entry is
`pariah_groupDispatch` (`pariah/002:138`). The alias branch is supplied for the
maintainer; the existing `sr` alias was not edited. Add the branch before
`ataxia_pvpEnd("sr")` in
`src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua`.

### Rungs, first match wins

| Rung | Why and command | Code |
|---|---|---|
| Shield | `trace fissure <target>` clears the shield before damage or conversion. With both arms out, hold with a reason. No epitaph or prepared-blade gate. | `pariah/002:109` |
| Virulence | When `pariah.canVirulence()` allows it and the existing `virulenceTimer` is clear, send `virulence <target>` alone. Convert accumulated plagues into support afflictions. This is also the available attack with both arms out and no shield. | `pariah/002:114`, `pariah/002:119` |
| Sting | Below the existing helper threshold, `swarm sting <plague> <target>` adds damage and a missing plague. Get the plague from `pariah.doVirulence()`. | `pariah/002:124` |
| Wrack | With the threshold met and Virulence on delay, `blood wrack <target>` uses the accumulated plagues for damage. | `pariah/002:128` |

The existing helper requires three of rebbies, sandfever, flushings and pyramides
(`src_new/scripts/levi_ataxia/levi/ataxia/ataxia/007_Pariah_things.lua:153`). This is
a conservative code threshold, not a claim that the game requires three plagues.
The game's record describes pair conversions (`kb/raw/abadmin/pestilence_virulence_2883.txt:12`).
The picker uses `pairs` over its missing-plague list; the group round does not
promise a fixed order (`007_Pariah_things.lua:161`). The solo selectors are local
(`src_new/scripts/levi_ataxia/levi/levi_scripts/pariah/001_Pariah_Logic.lua:43`,
`:136`). They are neither exposed nor copied here.

`haveAff` delegates to V3 (`src_new/scripts/levi_ataxia/levi/ataxia/017_Affliction_Management.lua:255`).
`checkAffList` also reads through `haveAff`
(`src_new/scripts/levi_ataxia/levi/ataxia/ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua:130`).
The arm check is the existing `ataxia_selfArmsOut`
(`src_new/scripts/levi_ataxia/levi/ataxia/self_limb_tracking/002_Track_The_Damage.lua:183`).
There are no new venom picks or limb counters in `pariah/002:105`.

### Guards, queue and state

The guard order is class, target, aeon, balance and equilibrium, target presence,
rebound hold, prone-shield hold, then `combatQueue()` (`pariah/002:138`).
The class gate compares directly with Pariah. After `combatQueue`, Deliverance or
a changed target holds the whole round. Paralysis, missing helpers and unusable
arms also hold with a reason (`pariah/002:164`, `:167`, `:110`, `:116`).
Every hold echoes even when recording is off (`pariah/002:58`).

Every pick records its rung, reason and commands. A choice made by `combatQueue`
is retained as a TAKEN skip (`pariah/002:83`). Each queued command has its own
send. The first uses `queue addclearfull free`; the rest use `queue add free`
(`pariah/002:179`). The raw `combatQueue` prefix is sent separately
(`pariah/002:175`). The knife setup follows solo's `wield left knife` and
`unwield right` (`001_Pariah_Logic.lua:391`), except Virulence needs no wield
entries (`pariah/002:121`).

One attack per round avoids treating an equilibrium attack as a free rider:
the captured HELP says Free waits for Eqbal, unbound, not paralysed and not
stunned (`kb/raw/help/4.6.1_queueing.txt:78`). ADDCLEARFULL removes all queued
commands (`kb/raw/help/4.6.1_queueing.txt:65`). The cost of this smaller design
is no solo logograph chain or latency/scourge finisher. Undo integration by
removing the proposed alias branch; no saved settings or session ledger need
migration (`pariah/002:105`, `:138`).

The round reads existing state and does not mark an attack as landed. The existing
Virulence confirmation trigger owns its timer, currently ten seconds
(`src_new/triggers/levi_ataxia/for_levi/leviticus/plague_swarm_related/009_Virulence_Used.lua:45`).
That duration is existing code, not an observed game cooldown. No new clock or
session state is introduced (`pariah/002:105`, `:172`).

### Game facts and live checks

ABADMIN captures document the rules but do not prove execution. A search of
`kb/raw/logs/` and `kb/raw/live/` for `blood wrack`, `trace fissure`, `swarm sting`,
and the Virulence trigger's `You send an arcane pulse` found ability-record text
in `kb/raw/live/captures/kb_capture_2026-11-13_172842.txt:50105`, `:50279`, `:50897`;
it found no matching combat execution lines. Each operational assumption below
is therefore UNVERIFIED. These rows are supplied for `docs/live-checks.md`, which
this task does not edit. Release: pending. Filed by: Pariah group packet.

| ID | UNVERIFIED operational fact and source | Live check and required evidence |
|---|---|---|
| P1 | Fissure breaks a shield with this knife setup and without a prepared blade or epitaph. Shield removal is stated at `kb/raw/abadmin/memorium_fissure_2863.txt:8`; setup is inherited from `001_Pariah_Logic.lua:391`. | On a shielded spar target with no preparation, run the round. Capture the Fissure execution and shield removal or refusal. It must precede any damaging attack. |
| P2 | Sting damages and applies the selected plague. The required swarms exist, have matching names, contain stinging/flying insects and carry the matching plague. The ability takes a swarm, not a plague name (`kb/raw/abadmin/pestilence_sting_2887.txt:5`, `:7`); the naming convention is inherited from solo's `001_Pariah_Logic.lua:136`. | Inspect SWARMS and SWARM SHOW for rebbies, sandfever, flushings and pyramides. Capture a queued Sting, damage, the target plague and V3 update for each selected swarm. A missing swarm is an unmet setup requirement, not proof of a successful attack. |
| P3 | Virulence converts plague pairs without exposure or blade preparation. The record lists the pairs and an equilibrium cost (`kb/raw/abadmin/pestilence_virulence_2883.txt:12`, `:32`). The exact repeat delay is not given there (`:20`); the trigger uses ten seconds (`plague_swarm_related/009_Virulence_Used.lua:46`). | Capture Virulence with no exposure or prepared blood, the conversion afflictions, its confirmation line, recovery, and repeat refusal/success. Verify the trigger starts and clears its delay. |
| P4 | Wrack damages more with plagues and works without prior ensorcell. Damage scaling and Sanguinehand are stated at `kb/raw/abadmin/memorium_wrack_2856.txt:8`, `:11`, `:12`. | Compare Wrack on the same target with and without tracked plagues; hold other conditions fixed. Capture damage, balance recovery, and a clean-knife attempt without ensorcell. |
| P5 | Both arms out prevent Fissure, Sting and Wrack, but permit Virulence; paralysis blocks these attacks. Arm/paralysis fields: `kb/raw/abadmin/memorium_fissure_2863.txt:17`, `pestilence_sting_2887.txt:18`, `memorium_wrack_2856.txt:18`, `pestilence_virulence_2883.txt:28`. | In a spar capture each arm restriction/refusal and Virulence success with both arms disabled, then each paralysis refusal. Verify the group hold reason and absence of knife commands in the Virulence case. |

### Verification and review

Tests were written before the new script. The baseline attempt did not execute:
the required Python has no `lupa` module. The requested focused run and whole
suite were attempted after implementation with the same result. No failing
baseline or passing test result is claimed. This work is PARTIAL until those
checks can run. No dependency was installed outside the allowed files.

Commands:
`C:/Python314/python.exe -B tools/run_lua_tests.py src_new/tests/test_pariah_group.lua`
and `C:/Python314/python.exe -B tools/run_lua_tests.py`.
Each printed:

```text
NOT RUN: run_lua_tests needs lupa with Lua 5.1, and C:\Python314\python.exe has none (python -m pip install lupa, or use the interpreter that has it)
```

The new tests specify the rungs, guards, shield priority, V3 wrapper/helper use,
target switches, separate queue sends, decision logs, real Virulence timer body,
reload state and the proposed alias branch (`src_new/tests/test_pariah_group.lua:1`).
Each case has a break-back note. The test restores globals and `table.contains`
on exit. The alias test executes the proposed branch, not the unchanged alias.

Source review found no further defect in the new round's guard order, queue
construction, helper calls or logging (`pariah/002:103`, `:138`, `:179`, `:83`).
This is a source review only. Runtime behavior and live combat remain unverified.
Open work: supply Lupa with Lua 5.1, demonstrate the failing baseline, run the
focused tests and suite, then perform P1-P5. Alias wiring, changelog text and live
check registration remain a maintainer handoff under this packet's file limits.
