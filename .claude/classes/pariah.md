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

### Design and installed route

The installed `sr` Pariah branch calls `pariah_groupDispatch` and records the
route as "damage and plague support". If the function is absent, it reports
"sr: the Pariah group script (pariah/002) is not loaded"
(`src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua:143-151`).

In this section, `pariah/002` means
`src_new/scripts/levi_ataxia/levi/levi_scripts/pariah/002_Pariah_Group.lua`.
The public entry is `pariah_groupDispatch` (`pariah/002:147`). The round chooses
damage and plague support. WRACK's record describes damage that increases with
plagues (`kb/raw/abadmin/memorium_wrack_2856.txt:8-12`). STING's record describes
pain and delivery of the swarm's plague (`kb/raw/abadmin/pestilence_sting_2887.txt:7-10`).
VIRULENCE lists plague-pair conversions (`kb/raw/abadmin/pestilence_virulence_2883.txt:12-18`).
These records support the design, but do not prove that it wins group fights.

### Rungs, first match wins

| Rung | Decision and command | Code |
|---|---|---|
| Shield | Hold if both arms are out. Otherwise send `trace fissure <target>` before damage or conversion, whatever `bladePrepared` says. | `pariah/002:113-120` |
| Virulence | When `pariah.canVirulence()` allows it and `virulenceTimer` is clear, send `virulence <target>` alone. This branch also works with both arms out in the code. | `pariah/002:123-132` |
| Sting | Below the helper threshold, send `swarm sting <plague> <target>` using `pariah.doVirulence()`. | `pariah/002:133-136` |
| Wrack | With the threshold met and Virulence on its existing delay, send `blood wrack <target>`. | `pariah/002:138-139` |

The solo round uses `crux ensorcell <target>` when `bladePrepared` is false, but
only AFTER its shield branch. It supplies no preparation action for the shielded,
clean-blade case (`src_new/scripts/levi_ataxia/levi/levi_scripts/pariah/001_Pariah_Logic.lua:313-327`).
The group round therefore traces as solo does and lets the game decide: with a clean knife the
game refuses the trace, and trigger `767_Pariah_Let.lua` lets blood (`crux let me`, 3 s of
equilibrium: `kb/raw/abadmin/memorium_let_2855.txt`). The round does not gate on `bladePrepared`:
a reload resets it to false while the knife can still hold blood, and the line that sets it
(`misc/001_Blade_Prepared.lua`) has no capture, so a gate on it could send `crux let me` on every
press (Gemini fix review, 2026-12-09). The refusal trigger matches "A bone and willow handled knife must have been bloodied
if you wish to trace a logograph."
(`src_new/triggers/levi_ataxia/for_levi/leviticus/767_Pariah_Let.lua:32`). The captured
Trace record describes tracing in adventurer blood (`kb/raw/abadmin/memorium_trace_2860.txt:7-10`).

The existing helper requires three of rebbies, sandfever, flushings and pyramides
(`src_new/scripts/levi_ataxia/levi/ataxia/ataxia/007_Pariah_things.lua:153-158`). This is
a code threshold, not a claim that the game requires three plagues. The picker
uses `pairs` over its missing-plague list, so no fixed order is promised
(`007_Pariah_things.lua:161-172`). `haveAff` delegates to V3
(`src_new/scripts/levi_ataxia/levi/ataxia/017_Affliction_Management.lua:255`).
`checkAffList` reads through `haveAff`
(`src_new/scripts/levi_ataxia/levi/ataxia/ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua:130`).
The arm check uses `ataxia_selfArmsOut`
(`src_new/scripts/levi_ataxia/levi/ataxia/self_limb_tracking/002_Track_The_Damage.lua:183`).

### Guards, queue and state

The guard order is class, target, aeon, balance and equilibrium, target presence,
rebound hold, prone-shield hold, then `combatQueue()` (`pariah/002:147-171`).
Deliverance and changed-target holds discard its prefix (`pariah/002:173-174`).
Otherwise the prefix is stripped of its trailing separator and sent before the
paralysis, missing-helper, arm or blade hold. The helper guard includes
`checkAffList` (`pariah/002:177-187`). Balance, equilibrium and rebound holds only
record through `wHold`; holds requiring player action still echo
(`pariah/002:58-66`, `:154-165`, `:180-187`).

Each pick records the rung, reason and commands, preserving a `combatQueue`
choice as a TAKEN skip (`pariah/002:87-104`). Each queue entry has its own send:
`queue addclearfull free` first, then `queue add free` (`pariah/002:189-190`).
The knife setup follows solo's `wield left knife` and `unwield right`
(`001_Pariah_Logic.lua:391`, `pariah/002:143`). Virulence has no wield entries
(`pariah/002:131-132`).

The round submits one attack per press (`pariah/002:113-144`). Captured HELP says
Free waits for Eqbal, unbound, not paralysed and not stunned
(`kb/raw/help/4.6.1_queueing.txt:78`). ADDCLEARFULL removes all queued commands
(`kb/raw/help/4.6.1_queueing.txt:65`). The round reads existing state without
marking an attack as landed (`pariah/002:109-144`, `:186-192`). The existing
Virulence confirmation trigger owns its ten-second timer
(`src_new/triggers/levi_ataxia/for_levi/leviticus/plague_swarm_related/009_Virulence_Used.lua:45-46`).
That duration is existing code, not an observed game cooldown.

### Captured game facts and remaining live checks

The logs contain third-person shield removal: "Crimson fire trails the knife"
through "shield explodes into translucent shards."
(`kb/raw/logs/2026-11-01_claes_runewarden-vs-pariah_loss_WKuEakBZ.txt:1116-1119`).
They also contain a Sting hit: "A great black cloud of buzzing humming bodies"
through "plunge stingers into your flesh", followed by a Pyramides tracker line
(`kb/raw/logs/2026-11-01_claes_runewarden-vs-pariah_loss_4c_SeyaA.txt:120-122`).
These captures correct the former claim that no combat execution lines exist.
They do not show this group dispatcher executing or establish its swarm setup.

| ID | Remaining UNVERIFIED fact and evidence limit | Live check |
|---|---|---|
| P1 | Fissure with this knife setup and no epitaph. Shield removal is captured at `kb/raw/logs/2026-11-01_claes_runewarden-vs-pariah_loss_WKuEakBZ.txt:1116-1119`; that passage does not establish initial blade or epitaph state. The code always traces; trigger 767 lets blood after a refusal. | Capture a trace with a clean knife: the refusal line, 767's `crux let me`, the blade-prepared line, then the next Fissure and the shield removal. |
| P2 | The required swarms exist, have the plague names used by the picker, contain suitable insects and carry the matching plague. The Sting hit at `kb/raw/logs/2026-11-01_claes_runewarden-vs-pariah_loss_4c_SeyaA.txt:120-122` does not establish our swarm names. Syntax takes a swarm, not a plague name (`kb/raw/abadmin/pestilence_sting_2887.txt:5-10`). | Inspect SWARMS and SWARM SHOW for the picker names. Capture each queued Sting, damage, target plague and V3 update. |
| P3 | Virulence converts pairs without exposure or blade preparation. The record lists conversions (`kb/raw/abadmin/pestilence_virulence_2883.txt:12-18`), but its cooldown field is empty (`:20`). The trigger uses ten seconds (`plague_swarm_related/009_Virulence_Used.lua:46`). | Capture conversion without preparation, confirmation, recovery and repeat refusal/success. Verify the trigger starts and clears its timer. |
| P4 | Wrack damage scaling and use without prior ensorcell in this round. The record states scaling and Sanguinehand (`kb/raw/abadmin/memorium_wrack_2856.txt:8-12`); it is not an execution capture. | Compare Wrack with and without plagues under the same conditions. Capture a clean-knife attempt without ensorcell. |
| P5 | Live arm and paralysis restrictions for these attacks. The ability records give the fields, not execution proof (`kb/raw/abadmin/memorium_fissure_2863.txt:17-20`, `pestilence_sting_2887.txt:18-21`, `memorium_wrack_2856.txt:18-21`, `pestilence_virulence_2883.txt:28-31`). | Capture the arm refusals, Virulence with both arms disabled, and paralysis refusals. Verify hold reasons and no knife commands for Virulence. |

### Verification and review

The regression tests are in `src_new/tests/test_pariah_group.lua`. They cover the
prepared-blade gate, retained defensive prefix, quiet recovery/rebound holds,
missing `checkAffList`, real alias route/refusal, and these documentation claims.
The alias test reads the actual Mudlet file, strips its header and executes it
with `loadstring`. The file restores replaced globals and `table.contains`.

Run the focused tests with
`python -B tools/run_lua_tests.py src_new/tests/test_pariah_group.lua` and the suite
with `python -B tools/run_lua_tests.py`. The runner uses Lua 5.1 through Lupa
(`tools/run_lua_tests.py:1-9`, `:43-49`). This checkout's current Python lacks that
module, so the baseline, focused run after the repair, and full suite could not
execute. No observed failing or passing result is claimed for this repair.
The tests were changed before the
production script; their break-back comments identify the failures they target.

The repair keeps the requested guard order and uses the existing preparation
state. Its cost is one refused trace, then 767's `crux let me` (3 s of equilibrium), for a
shielded target with a clean knife (`pariah/002:113-120`). Undo by reverting this repair's changes to the group
script, test and this section. No saved-state migration is introduced
(`pariah/002:109-144`, `:147-193`).
