# Depthswalker

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction | Damage | Mana Kill
- **Difficulty**: Hard
- **Lock Affliction**: Recklessness (blocks Accelerate passive cure)

## Skills
```
Aeonics: Time manipulation, retardation, aeon, timeloop
Shadowmancy: Shadow manipulation, instills, affliction delivery
Terminus: Death/void powers, mutilate, dictate, room hinders
```

## Core Combat Mechanics

### Attack Pattern
The standard DW attack sequence:
```
shadow attune <target> to <attune>
shadow instill scythe with <instill>
chrono assert|chrono loop [boost]
shadow reap <target> [venom]
```

### Dual-Slot System
Unlike some classes, DW has **two independent affliction delivery methods per attack**:
- **Instill slot**: Delivers DW-specific stacking afflictions
- **Venom slot**: Delivers standard venom afflictions via shadow reap

When using **chrono loop**, the venom slot is sacrificed for double instill application (timeloop aff + doubled instill effect).

### Instill System
```yaml
description: "Primary DW affliction delivery via weapon instill"
syntax: "shadow instill <weapon> with <instill_type>"

valid_instills:
  - degeneration
  - depression
  - retribution
  - madness
  - leach

IMPORTANT: "timeloop is NOT an instill - it comes from chrono loop command"
NOT_AN_INSTILL: "impatience -- the game REFUSES `shadow instill scythe with impatience` (live spar, reported 2026-09-29), leaving the previous instill on the scythe. Removed from the offense in v4.7.365; `depthswalker.validInstill()` guards every send. Earlier versions of this doc listed it as valid, with no capture behind it."
```

### Instill Stacks (Affliction Progression)
Each instill type gives afflictions in a specific order. If target already has an affliction, the next one in the stack is applied. **The application after the full stack is THAT Instill's capstone** -- capstones are per Instill, never a count of DW afflictions across Instills (v4.7.365; code: `depthswalker.INSTILL_STACKS`, `instillStage`, `capstoneReady(instill)` in `015_CC_Depthswalker.lua`). None of these stacks is from a captured AB; the order matches what the rung triggers 468/469/472/473/474 apply.

The ladders are **MIXED-LANE**: each rung has its own cure. The cures below are the game's own WHATCURES output, captured by the outside DW audit (v1.1, 2026-10-01). They replace this doc's old one-cure-per-Instill claims, several of which were wrong (manaleech is NOT kelp, and the madness ladder is not single-lane).

```yaml
degeneration:
  stack: [clumsiness, weariness, paralysis]
  cures: "clumsiness, weariness = kelp/aurum; paralysis = bloodroot/magnesium"
  capstone: "Damage burst"
  notes: "Capstone damage is HALVED without shadow claimed"

depression:
  stack: [depression, nausea, hypochondria]
  cures: "depression = goldenseal/plumbum; nausea = ginseng/ferrum; hypochondria = lobelia/argentum. Capstone's anorexia = epidermal (or focus); masochism = lobelia/argentum."
  capstone: "depression + anorexia + masochism (all three)"
  notes: "Masochism causes self-damage when target cures. HYPOCHONDRIA IS THE DEPTHSWALKER'S IMPATIENCE SOURCE -- see Impatience below."

retribution:
  stack: [justice, retribution]
  cures: "justice, retribution = bellwort/cuprum (as is timeloop -- the bellwort phase is genuine same-balance pressure)"
  capstone: "Mana sap; the burn increases with depression, madness, retribution and parasite on the target"
  notes: "Two rungs, strongly supported by triggers, ability text and logs; a live AB capture would close provenance"

madness:
  stack: [shadowmadness, vertigo, hallucinations]
  cures: "shadowmadness = goldenseal/plumbum; vertigo = lobelia/argentum; hallucinations = ash/stannum"
  capstone: "Stun (duration UNMEASURED; the code assumes 3s)"
  notes: "Stun provides window for depression capstone. Aconite (stupidity) adds goldenseal pressure against the FIRST rung only."

leach:
  stack: [parasite, healthleech, manaleech]
  cures: "parasite, healthleech = kelp/aurum; manaleech = SMOKE valerian/realgar"
  capstone: "The capstone strike CLAIMS the shadow"
  notes: "Shadow acquisition crosses herb AND smoke resources. With parasite+healthleech up, a BOOSTED-loop leach lands manaleech and then the capstone on the same reap (live Ulvin and Mumin captures); the code requires 0.7 confidence in healthleech before spending that loop (v4.7.372)."
```

### Impatience: from hypochondria, never from an instill
```yaml
source: "HYPOCHONDRIA's symptoms fire on their own, in order nausea -> lethargy -> impatience (official Classleads #154, 31 July 2025). So a target holding hypochondria from the depression ladder gets impatience LATER, without any instill. Live: Ulvin and Mumin captures show the boredom line arriving after a depression reap."
not_an_instill: "`shadow instill ... with impatience` is refused by the game (see NOT_AN_INSTILL above)."
lock_selector: "selectInstillLock (v4.7.372): while impatience is missing, keep hypochondria up -- if it is cured before the symptom lands, the depression ladder rebuilds it; while it is up, the wait goes to paralysis (degeneration). Once paralysis is up too, it cycles depression -- never degeneration capstones (fixed in the v4.7.372 deep review: a full degeneration ladder used to fire a capstone every round)."
trigger_414: "The boredom line ('<t> shuffles his feet in boredom.') records IMPATIENCE ONLY. Until v4.7.372 it also back-filled hypochondria, nausea, addiction and lethargy for a Depthswalker; addiction is not in the current order, and the parent and earlier symptoms may already be cured, so the back-fill corrupted tracking."
```

### Chrono Commands
```yaml
chrono_assert:
  effect: "Standard attack timing"
  usage: "Default when not using timeloop"

chrono_loop:
  effect: "Applies timeloop affliction + doubles instill effect"
  requirement: "Age < 250 years (unboosted)"
  usage: "Fast affliction stacking"

chrono_loop_boost:
  effect: "Same as chrono loop but works at any age"
  requirement: "None (boosted version)"
  usage: "Critical for healthleech→manaleech transition"
  notes: "Costs 10 lessons in Aeonics to unlock"
```

### Timeloop Mechanics
```yaml
description: "Timeloop doubles the instill affliction delivery"

when_to_use:
  - "CRITICAL: When healthleech stuck but not manaleech - use chrono loop boost"
  - "LOCK/DICTATE/MADPRESSION: when the selected Instill still needs 2+ rungs before its capstone (v4.7.365)"
  - "NEVER on a capstone hit -- there is no rung left to double"
  - "Bellwort phase to apply timeloop affliction"

important: |
  Timeloop is NOT an instill. It comes from chrono loop command.
  When chrono loop fires, target gets timeloop affliction AND
  the instill effect is doubled (2 afflictions from the stack).
```

### Bellwort Stack Strategy
```yaml
description: "Bury target with bellwort-cured afflictions"

bellwort_affs:
  - timeloop: "From chrono loop"
  - justice: "From instill retribution (first stack)"
  - retribution: "From instill retribution (second stack)"

strategy: |
  All three are bellwort-cured. Target can only eat bellwort once
  per balance, so with 3 bellwort affs, 2 remain stuck at all times.
  This creates massive DW aff pressure toward capstone.

how_to_apply:
  - "Use chrono loop to apply timeloop"
  - "Use instill retribution to get justice (first)"
  - "Use instill retribution again to get retribution (second)"
```

### Shadow Resource
```yaml
description: "Critical resource for Mutilate and for the full degeneration capstone"

how_to_claim:
  - "Stack leach afflictions: parasite → healthleech → manaleech"
  - "When all 3 are present, the NEXT leach is the leach capstone"
  - "The leach capstone strike ITSELF claims the shadow -- keep leach instilled and reap again. There is NO `SHADOW CLAIM` command (live-tested by an outside auditor, 2026-08-30)."
  - "History: the offense carried a synthetic `shadow claim <target>` packet behind canClaimShadow. It was dead until v4.7.365 wired it (so v4.7.365 could SEND it); v4.7.366 deleted the claim path entirely. Trigger 478 (the claim line) is the only authority for `haveshadow`."

trigger_pattern: "^You claim the shadow of (\\w+), storing it within your phylactery.$"
trigger_message: "You claim the shadow of <target>, storing it within your phylactery."

usage:
  - "Required for Mutilate (a health and mana damage attack that consumes the shadow, AB MUTILATE)"
  - "Enhances damage (degeneration capstone HALVED without shadow)"

global_variable: "haveshadow -- set by trigger 478 (isTargeted-gated since v4.7.372), cleared by mutilate (488), login, target death (401) and any target change in dispatch (v4.7.372; it used to survive a kill or switch, so the next target skipped its shadow phase and could be mutilated with no shadow)"
```

## Kill Routes

### Lock Route
```yaml
type: affliction
summary: "Build toward truelock with bellwort stack + standard lock affs"

phases:
  1_kelp:
    description: "Stick clumsiness for kelp pressure"
    instill: degeneration
    venom: curare
    chrono: assert
    notes: "They must cure paralysis (curare) instead of clumsiness"

  2_shadow:
    description: "Build leach stack toward shadow claim"
    instill: leach
    venom: curare
    chrono: "loop boost when healthleech stuck"
    notes: "parasite/healthleech are kelp-cured (kelp pressure first!); manaleech is valerian SMOKE"

  3_bellwort:
    description: "Bury target with bellwort affs"
    instill: retribution (for justice, then retribution)
    venom: varies
    chrono: "loop when timeloop missing"
    notes: "3 bellwort affs = 2 always stuck"

  4_lock:
    description: "Standard lock progression"
    instill: "depression ladder -> its capstone (anorexia + masochism); then degeneration toward paralysis"
    venom: kalmia → gecko → curare → slike
    notes: "LOCK takes the shadow phase since v4.7.365 (it used to skip it and never converted pressure into a shadow)"

required_afflictions:
  - asthma: "blocks smoking"
  - anorexia: "blocks eating"
  - slickness: "blocks applying"
  - paralysis: "blocks tree"
  - impatience: "blocks focus -- NOT deliverable by instill (the game refuses it); arrives as a delayed HYPOCHONDRIA symptom, which LOCK keeps up until it lands (v4.7.372)"
  - recklessness: "blocks Accelerate passive cure"
```

### Damage Route
```yaml
type: damage
summary: "Claim shadow, then spam degeneration for capstone damage"

IMPORTANT: "Degeneration capstone damage is HALVED without shadow!"

phases:
  1_kelp:
    description: "Spam degeneration + curare for kelp pressure"
    instill: degeneration
    venom: curare
    chrono: assert
    notes: "Need clumsiness stuck before going for leach"

  2_shadow:
    description: "Build leach stack toward shadow claim"
    instill: leach
    venom: "curare (default) / kalmia (when healthleech stuck)"
    chrono: "loop boost when healthleech stuck"
    notes: |
      Critical timing: When healthleech stuck, switch to kalmia.
      Asthma blocks herb cure, so manaleech will stick.
      Use chrono loop boost to double-apply leach.

  3_damage:
    description: "Shadow claimed - spam degeneration"
    instill: degeneration
    venom: curare
    chrono: assert
    notes: "Full capstone damage with shadow. At health 40% or less, Mutilate (consumes the shadow), unless Dictate is possible (Kill Routes priority: Dictate > Mutilate > Cull)"

venom_strategy: |
  - Default: curare for paralysis pressure
  - When healthleech stuck: kalmia to block herb cure for manaleech
```

**Never curare on a blade with depression or madness (v4.7.560).** The game's INSTILL record (ABADMIN 2384): "the curare
venom and depression/madness instillations cannot exist upon the same weapon at once". The refusal is "The depression
instillation cannot take hold of <scythe> while the venom curare remains upon the blade." Until v4.7.559 every mode of
`selectVenomSpecial` ended in curare. Now `bladeVenom()` gives the first venom whose affliction is missing: kalmia, gecko,
slike, xentio, vernalius, eurypteria, euphorbia, aconite. The cull round instills degeneration first, because the blade can
still hold the depression of the round before. Trigger `dw/003` wipes our own scythe on the refusal, whatever its name.
Not known: what `reap <target> curare` does on a blade with depression (one spar round settles it).

### Dictate Route (Mana Kill)
```yaml
type: execute
summary: "Drain mana with retribution capstone, execute with dictate"

threshold_formula: "40% + 5% for EACH of depression, madness, retribution, parasite (AB DICTATE -- those four only; cap 60%)"
code: "depthswalker.DICTATE_AFFS = {depression, shadowmadness, retribution, parasite} -- 'madness' is the first madness rung, recorded as shadowmadness. Counted at config.highConfidence (0.7), not haveAff's 30%, since it gates a kill (v4.7.366)."
history: "Until v4.7.366 the code counted healthleech, manaleech, justice and timeloop as well (up to 75%), so Dictate fired while mana was still too high."

threshold_examples:
  0_affs: "40% mana"
  2_affs: "50% mana"
  4_affs: "60% mana (maximum)"

strategy:
  1: "Build the retribution ladder (justice -> retribution); retribution counts"
  2: "Keep depression, madness and parasite up -- each raises the threshold 5%"
  3: "Use retribution capstone for mana sap -- only once all four amplifiers are up"
  4: "When mana below threshold: SHADOW DICTATE <target>"

selector: "selectInstillDictate (v4.7.372): depression, then madness (for shadowmadness), then leach (for parasite) -- whichever is not up by haveAff (30%, the same test the rung triggers use; the first cut used 0.7 and made the triggers record the NEXT rung on a re-send) -- else retribution (its rungs, then the capstone). The same four afflictions raise the kill threshold AND the retribution capstone's mana burn, so letting one fall off loses both. It used to send retribution every round."
```

### Madpression Route
```yaml
type: combo
summary: "Madness capstone (stun) → Depression capstone (anorexia + masochism)"

strategy:
  1: "Complete BOTH the madness and depression stacks (each capstone is armed by its own full stack)"
  2: "Fire madness capstone → target stunned"
  3: "Fire depression capstone → target gets masochism"
  4: "Target cures while stunned → takes masochism damage"
  5: "Continue pressure or finish with damage/execute"

notes: |
  Very effective burst strategy.
  Masochism causes damage when target cures.
  Stun provides free window to apply depression capstone.
```

## Offense Implementation (015_CC_Depthswalker.lua)

### Namespace Structure
```lua
depthswalker = depthswalker or {}

depthswalker.state = {
    mode = "lock",           -- lock/damage/dictate/madpression/group
    haveShadow = false,      -- synced from global 'haveshadow'
    distorted = false,       -- synced from global 'depdistort'
}

depthswalker.config = {
    lockThreshold = 0.3,             -- V3 probability threshold
    highConfidence = 0.7,            -- for truelock detection
    scytheId = nil,                  -- `dwscythe <id>`; with none set, ataxia_scythe() (misc_scripts/038) answers
    cullHealthThreshold = 35,        -- HP% for cull
    mutilateHealthThreshold = 40,    -- HP% for mutilate (with a shadow; no mana condition since 2026-11-29)
    debugEcho = false,               -- show debug info
}

depthswalker.DW_AFFS = {
    "depression", "retribution", "parasite", "madness",
    "degeneration", "healthleech", "manaleech", "justice", "timeloop"
}
```

**Artefacts and the kill numbers (2026-11-13; Mutilate corrected 2026-11-29).** MUTILATE is not an execute: AB MUTILATE (`kb/raw/abadmin/shadowmancy_mutilate_2400.txt`, ABADMIN) says it shreds a held shadow "causing significant health and mana damage", consumes the shadow, and needs the target in the room. It kills only when that damage is enough (its death line "...the mutilated shadow of <name> dissipates as its owner is ripped from life.": Akri's in `kb/raw/logs/ours/2026-10-27_112717_Tabethys.log:7284`, Silver Sentry Vrox's in `2026-11-03_102828_Harkon.log:1333`); the size of the damage is not measured. Our offense (`depthswalker/015`, `needMutilate`) fires it with a shadow held at health 40% or less, any mana, after Dictate and before Cull: the 40 is OUR choice (the maintainer, 2026-11-29, "Health burst"), not a game number. Until then it also wanted mana 30% or less, inside Dictate's 40%, so it never fired. Which artefacts move its damage is not known. CULL (35%) is a damage attack ("deals high damage but is somewhat slow", WIKI); its 35 came with the first script (c0568335, 2026-02-02) with no log, so it counts no artefact. Our Stygian pendant can move it, and the Logosian Gauntlets (+3 STR) can if scythe damage scales with strength (not confirmed). `docs/my-artefacts.md`, "The damage-kill thresholds".

### V3 Integration
```lua
-- Routes to V3 when enabled, falls back to V2/V1
function depthswalker.hasAff(aff)
    if affConfigV3 and affConfigV3.enabled and haveAffV3 then
        return haveAffV3(aff)
    end
    -- V2/V1 fallback...
end

-- Get probability from V3 (for threshold decisions)
function depthswalker.getAffProb(aff)
    if affConfigV3 and affConfigV3.enabled and getAffProbabilityV3 then
        return getAffProbabilityV3(aff)
    end
    return depthswalker.hasAff(aff) and 1.0 or 0.0
end
```

### Key Functions
```lua
-- Main entry point
depthswalker.dispatch()

-- Mode setter
depthswalker.setMode(mode)  -- "lock", "damage", "dictate", "madpression", "group"

-- Status display
depthswalker.status()

-- Selection functions
depthswalker.selectInstill()     -- returns instill type
depthswalker.selectVenom()       -- returns venom name
depthswalker.shouldTimeloop()    -- returns true/false
depthswalker.getChronoCommand()  -- returns "chrono assert"/"chrono loop"/"chrono loop boost"
```

### Aliases
```
dw          - depthswalker.dispatch()
dwm <mode>  - depthswalker.setMode(matches[2])
dws         - depthswalker.status()
dwd         - toggle debugEcho
dwscythe <id>        - set the scythe item id (config.scytheId)
dw setup [force|stop] - intone the one-time Terminus buffs, one per word balance
dwassess [on|off]    - append `assess <t>` to every attack (free only with Health Inspector)
dwattune [on|off]    - re-send `shadow attune` every attack (free only with Gattan'lier)
```

### Global Variables Used
```lua
target          -- current target name
haveshadow      -- shadow claimed (set by triggers)
depdistort      -- distort active (set by triggers)
envenomList     -- populated by dispatch() with selected venom
php             -- target health %
pm              -- target mana %
```

## Group round (`sr`)
`sr` on a Depthswalker runs `depthswalkerGroup.dispatch` (`src_new/scripts/levi_ataxia/levi/levi_scripts/depthswalker/016_DW_Group.lua`;
the branch is in `src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua`; test `src_new/tests/test_dw_group.lua`).
`zz`, `xx`, `cc` and `dw` stay the solo round (`015`). One `free` queue, each command its own send (the first `queue addclearfull free`,
the rest `queue add free`; never a `;` or `::` inside an entry). The first three entries are solo's wields: `wield left <scythe>`,
`wield right shield` (`dagger` on the strip), `wipe <scythe>`. Guards (each a held round with a decision-log reason): not Depthswalker,
no target, aeon, paralysed (REAP, CULL, DICTATE and STRIKE are "Useable paralysed: No"), balance or equilibrium down, target not in
`ataxia.playersHere` (no automatic `nt`), rebound hold, prone-shield hold, and `combatQueue()` (run first; a new target or Deliverance
holds the round; its raw commands go as their own send).

| Rung | Main action | Source |
|---|---|---|
| 1 | target shield: `shadow strike <t>` | solo's strip |
| 2 | fresh mana reading of THIS target strictly BELOW `depthswalker.getDictateThreshold()` (the reading is not floored): `shadow dictate <t>`. No send-time stamp: the game's refusal line (trigger `485_Dictate_Mana_Thres.lua`) clears the reading, so a refused dictate is not sent again on it; an unexecuted one is | record 2402 ("below 40%", + 5% per depression, madness, retribution, parasite) |
| 3 | fresh health reading of THIS target <= `depthswalker.config.cullHealthThreshold` (35): `shadow instill scythe with degeneration`, `chrono assert`, `shadow cull <t> <venom>` | solo's `needCull` number |
| 4 | `depthswalker.selectInstillDamage()` instill, `chrono assert` (`chrono loop boost` only on the leach conversion: leach, healthleech at 70%+, no manaleech, no timeloop, `canBoostedLoop()`; then no venom), `shadow reap <t> <venom>` | solo's damage/group mode |

Venom, first the target lacks: curare (paralysis), kalmia (asthma), prefarar (sensitivity), gecko (slickness), slike (anorexia),
vernalius (weariness); all held: kalmia (solo's fallback). Curare is skipped with a depression or madness instill (record 2384;
`BLADE_VENOMS` in `015`); this round's instills (degeneration, leach) are neither. The venom goes into `envenomList` (triggers 481 and
486 read it). `intone tooros` is NEVER sent (record 2455: it strikes everyone in the room). No mutilate, attune, bahar or kneel in v1.
Riders, BEFORE the main action (after it they wait in `free` for balance/eq and the next press wipes them), each only with its trait
(`ataxia_assessFree`, `ataxia_contemplateFree`): `assess <t>` when `depthswalker.config.assess` (`dwassess`), `contemplate <t>` when the
mana reading of the target is over 4 s old; each at most once per 4 s per target. The cull rung has them too: trigger `486_Cull.lua`
says "a vicious blow", the captured rows say "a terrible blow" (live-check row 73). 486 records the venom's affliction through
`venom_to_aff`, as `481_Reap.lua` does. The round's `addclearfull` replaces
any solo packet, so it clears `depthswalker.state.attunePending` (015 commits it on the next reap confirmation).

The readings are ours, for THIS target, at most 8 s old: mana = `ataxiaTemp.manaReading` (trigger 645), health = `ataxiaTemp.lastAssess`
with `lastAssessWho` and `lastAssessAt` (ASSESS or a party call, `ataxia/016`). The solo globals `pm` and `php` are any person's
last reading and are not used for a rung. Live questions: `docs/live-checks.md` rows 67 to 69.

## Trigger Integration

### envenomList Pattern
The offense populates `envenomList` before attacking. Triggers read this to know which venom was applied:

```lua
-- In dispatch():
envenomList = {}
if not depthswalker.selections.useTimeloop and depthswalker.selections.venom then
    table.insert(envenomList, depthswalker.selections.venom)
end

-- In triggers:
local venomName = (envenomList and envenomList[1]) or "unknown"
```

### V3 Tracking in Triggers
Triggers should call both V1/V2 tracking AND V3:
```lua
tarAffed("affliction")
if applyAffV3 then applyAffV3("affliction") end
```

## Capstones
```yaml
description: "PER INSTILL: 3 applications give that Instill's 3 afflictions, the next application gives its capstone (retribution: 2 + capstone)"

trigger_condition: "depthswalker.capstoneReady(instill) -- true when every rung of THAT Instill's stack is on the target (v4.7.365)"

history: "Before v4.7.365 this read 'when 5+ DW afflictions present' across all Instills. That fired capstones that were not ready (five unrelated DW affs) and missed ones that were (a full ladder with a global count under 5)."

capstone_type: "Matches the instill type being used"

madness_stun: "Trigger 483 stamps depthswalker.onMadnessCapstone(); MADPRESSION treats the target as stunned for config.madStunWindow (3s, UNCONFIRMED)"

capstones:
  degeneration: "Damage burst (HALVED without shadow!)"
  depression: "depression + anorexia + masochism"
  madness: "Stun"
  retribution: "Mana sap"
  leach: "Enables shadow claim"
```

## Route state and packet (v4.7.366, from the outside audit)
```yaml
opening_latch: "bellwortComplete (skip the kelp/shadow/bellwort opening, go to the finisher) now holds only while 2+ of FOUNDATION_AFFS (clumsiness, justice, retribution, timeloop) are up. It used to latch for good once timeloop was seen, so a target that cured the foundation kept eating finishers with nothing behind them. The latch is SET only on a high-confidence (0.7) timeloop, and setting OR holding it requires the SHADOW (v4.7.372 deep review: with the kelp-phase timeloop, clumsiness + timeloop alone used to latch on round 2 and skip the shadow and bellwort phases). No timeloop fires in the kelp or shadow phase except the boosted leach conversion."
confidence: "depthswalker.hasAffConfident(aff) = V3 probability >= config.highConfidence. Used where a decision commits something: the Dictate threshold and the opening latch. Everything else still uses haveAff's 30%."
assess: "Every packet used to end `assess <target>;contemplate <target>`. ASSESS is balanceless only with the HEALTH INSPECTOR trait (every PvP trait set in this package selects it). config.assess (default true) / `dwassess on|off` turns it off for a character without the trait; contemplate always stays, since Dictate/Mutilate read mana from it. Without assess, cull/mutilate have no fresh health reading."
attune: "Every attack re-sends `shadow attune <t> to <directive>`. Free with Gattan'lier (trigger 487's line is the Gattan'lier one); otherwise ATTUNE costs ~2.2s of equilibrium (audit, Oloi capture). config.attuneEvery (default true) / `dwattune on|off`. Off: re-attune only when the target or the directive changes, or every attuneRefresh (30s). The attune is believed only once our reap LANDS (trigger 481 -> onReapLanded), never when a packet is built -- dispatch rebuilds and `queue addclear` replaces the packet before it fires (v4.7.372)."
timing_baselines: "From an outside auditor's captures (another player; their artefacts are not known; our equilibrium costs are x0.85 of base with the Aldar Diadem, kb/mechanics/balance-and-queueing.md): reap ~2.10s balance; contemplate ~1.00s eq; non-free attune ~2.20s eq; target herb balance ~1.5s; focus 2.5s with Survival Efficiency (5.0s base); tree 14.0s with Survival Efficiency (28s base). These are the GAME's timings; the tracker's cure-balance windows are deliberately padded and must not be replaced with them."
```

## Room Hinder Abilities
```yaml
distort:
  skill: Terminus
  effect: "Room-wide hinder"
  syntax: "DISTORT"
  notes: "Slows enemy movement/actions in room"

preempt:
  skill: Terminus
  effect: "Prevents fleeing"
  syntax: "PREEMPT"
  notes: "Keeps target in room for kills"

retardation:
  skill: Aeonics
  effect: "Create retardation field - extreme action slow"
  syntax: "RETARDATION"
  notes: "Room-wide slow effect, dangerous for everyone"
```

## Defensive Abilities
```yaml
accelerate:
  skill: Aeonics
  effect: "Passive cure for DW"
  blocked_by: [recklessness]
  notes: "Class-specific passive cure. Our lock-breaker sends `chrono accelerate boost`, and plain `chrono accelerate` while prone and paralysed: 'being prone will make boosting the process impossible' (kb/raw/wiki/Aeonics.wiki:106; can(x)/003_Lock_breakers.lua, ataxia_activeCureCommand, 2026-11-08, not yet run in Mudlet). While bashing (v4.7.484, not yet run in Mudlet), 3 afflictions that a random cure can take send it too, plain while prone or above ataxiaBasher.dwAgeCap (400), because a boost adds 340 years (see kb/afflictions/class-cures.md)"

shift:
  skill: Shadowmancy
  effect: "Shadow movement ability"
  syntax: "SHIFT <direction>"
  notes: "Escape mechanism"

rewind:
  skill: Aeonics
  effect: "Revert to previous state"
  syntax: "REWIND"
  notes: "Powerful defensive reset"
```

## Fighting Against This Class
```yaml
priority_cures:
  - aeon: "SMOKE ELM - extremely important!"
  - asthma: "Restore smoking for aeon cure"
  - timeloop: "Doubles their affliction output"
  - recklessness: "Restores Accelerate if you're DW"
  - paralysis: "Maintain ability to tree/act"
  - masochism: "Prevents self-damage when curing"

dangerous_abilities:
  - mutilate: "A burst of health AND mana damage with a held shadow (AB MUTILATE: 'significant health and mana damage', consumes the shadow, the target must be in the room). Not a kill at a threshold: it kills when its damage is enough, and the size is not measured. Leaving the room is a possible exit (no log shows it tried). Our own offense fires it at 40% health or less with a shadow, after Dictate and before Cull (our choice, 2026-11-29; until then a 30% mana condition inside Dictate's 40% kept it from ever firing)."
  - dictate: "Mana kill at 40% + 5% each for depression/madness/retribution/parasite (max 60%)"
  - aeon: "Slows ALL actions significantly"
  - chrono_loop_boost: "Doubles affliction application"
  - madness_capstone: "Stun on the 4th madness application"
  - depression_capstone: "Anorexia + masochism on the 4th depression application"

watch_for:
  - "A full stack of one Instill = that capstone is next"
  - "Shadow claimed = Mutilate possible. Since v4.7.476 the package shows it: a box at the attune, a box at `your shadow clings to the blade`, and SHADOW(name) on the prompt (display only, levi_scripts/class_detect/002). **A taken shadow has no known end (v4.7.560)**: the phylactery keeps it until its owner releases one (ABADMIN 2383), a kill "sometime in the past" is enough (classlead #242), and a true death to a reap or a cull gives it too (#197). So a holder stays through our death and after 60 s; then the prompt shows the name only while that person is here or is our target. Our death on 2026-11-03: attune 8.5 s before, shadow 3.9 s and 2.2 s before"
  - "Depression/madness/retribution/parasite up = Dictate kills at higher mana (cure these to push it back to 40%)"
  - "Bellwort stack (timeloop+justice+retribution) = sustained pressure"
```

## Limb Strategy
```yaml
enabled: false
notes: "Depthswalker is affliction-based, not limb-based"
```

## Bashing (PvE) — v4.7.142 overhaul

The old entry here ("BATTLERAGE SHADOWSTRIKE") was wrong; the basher has always swung
`shadow reap`. Rewritten from a wiki audit (Depthswalker / Aeonics / Shadowmancy /
Terminus) + a code audit, 2026-07-29.

```yaml
primary_swing: "shadow reap <target>"     # fast/low damage; `shadow cull` is slow/high
alternate_swing: "shadow cull <target>"   # `bash dw cull on` -- UNMEASURED, see A/B note
entry_point: ataxiaBasher_depthswalkerBashing   # basher/002_Class_Bashing.lua
```

### The whole battlerage kit is denizen-legal

Unusual among classes: **all six** DW battlerage abilities read "Works on: Denizens"
(AB), so nothing in the kit is wasted in PvE.

| Ability | Cmd | Rage | CD | PvE effect |
|---|---|---|---|---|
| Curse | `chrono curse <t>` | 24 | 35s | **denizen AEON** — every mob action slowed |
| Erasure | `chrono erasure <t>` | 25 | 23s | CONSUMES weakness/amnesia for a damage spike |
| Boinad | `intone boinad <t>` | 32 | 38s | **denizen CHARM** 5s — mob fights its allies |
| Lash | `shadow lash <t>` | 36 | 23s | big direct damage |
| Drain | `shadow drain <t>` | 14 | 16s | DoT filler |
| Nakail | `intone nakail <t>` | 17 | — | **shield break** (needs Terminus) |

### Rotation (`ataxiaBasher_dwBattlerage`, DW_BR — timer-free, the Psion/GDragon pattern)

Culling reap (36, owned, floor-exempt) → **Erasure** (only when the mob carries
weakness/amnesia) → **Curse** (skipped if aeon is already up; BANKS rage when off
cooldown but unaffordable) → **Boinad** (opt-in) → **Lash** → **Drain**.

- **Erasure is group-only by construction.** It consumes weakness or amnesia and DW can
  apply neither, so solo it never fires and costs nothing; it lights up beside a
  Blademaster's Nerveslash (weakness) or a Golden Dragon's Psidaze (amnesia).
- **Boinad charms the mob we are NOT killing** (`stormhammerTargets[2]`, the Bard rule)
  and records `ataxiaTemp.brCharmTgt` so the denizen-state layer attributes the charm to
  the right id.
- Send-side epoch stamps in `ataxiaTemp.dwBrAt`, a 3s in-flight pick replay in
  `ataxiaTemp.dwBrPending` (the 0.3s `queue addclearfull` re-queue loop would otherwise
  burn cooldowns unsent), the shared ~1s global BR gate, and `ataxiaBasher_rageAfford`
  on everything except reap.

### Shielded denizens: never spend rage (v4.7.143)

**Rage is for damage, not shields** — the same doctrine that keeps Magi off Disintegrate
(it casts the free `erode`) and Monk off Splinterkick (shatter is free). Depthswalker's
only razer is **Nakail, a 17-rage battlerage**, so the default answer to a shielded
denizen is to keep swinging and let the shield lapse. Nothing stalls: trigger 336 sets
`ataxiaBasher.shielded` with a ~3.1s self-clearing timer and, when `shieldswap` is on with
another mob available, retargets outright instead. `bash rageraze on` is the explicit
opt-in for spending the rage (and even then nakail needs 17 rage *and* a free word
balance).

> Correction to the v4.7.142 note: that release called the missing razer a "shield stall"
> and made nakail unconditional. That was wrong on both counts — the shield flag
> self-clears, so there was never an infinite bounce, and firing a battlerage at a shield
> is exactly what `rageraze` exists to prevent by default.

### What was actually broken (two defects, both fixed)

1. **CULLING SUPPRESSION** (the real dead-rotation cause — *not* the Psion/GDragon
   missing-fire-line bug; DW's fire-lines exist at triggers 330:43 and 331:43). The shared
   culling branch in `001_Bashing_Functions` heads the elseif chain and excluded only
   Bard/Blademaster/Magi/Psion, so with culling on DW returned `""` every round below
   36/54 rage and neither drain nor lash ever fired. DW is now excluded there and owns
   culling itself.
2. **SEPARATOR CORRUPTION.** `brage..sp` on a battlerage that already ended in `sp`
   produced `shadow drain 7;;shadow reap 7`, or a leading `;` when empty.

**Do NOT add a `special` key to the Depthswalker config in `_groups.yaml`** — trigger 332
has no Depthswalker block, so `battleRage_Timers.special` is never set and a config
`special` would reproduce the Psion v4.7.128 dead-rotation bug verbatim. New abilities go
in `DW_BR`, which is timer-free.

### Nakail shield-clear (no fire-line exists)

`intone nakail` has no capturable fire-line, and the shielded round deliberately emits no
battlerage, so 330/331/332 never run and `ataxiaBasher.shielded` would never clear —
nakail would re-fire every round, burning 17 rage *and* the word balance. The word-balance
echo (`Imbuing your voice with power, you intone, "nakail".`, trigger
`depthswalker/009_Word_Bal_Used`) is the one line guaranteed to print, so it clears the
flag and emits a `(BR)` alert.

### Terminus buffs — one-time defences (`dw setup` + a drop-only keeper)

**Terminus words are almost all ONE-TIME defences**: intone once and they persist. The
exceptions are the ones with a "Works against" field (Laiad/Hailad target denizens) —
those are repeatable actions, not defences. So raising them is a setup chore, not
something the bashing rotation re-asserts.

`intone` spends the **word balance**, a resource separate from attack balance/equilibrium
— and all words share that one balance, so they can't be batched.

**`dw setup`** (`class_things/003_Depthswalker_Setup.lua`) queues the one-time buffs and
sends **one per word balance**, chained off the game's own
`You may intone another word of power.` line (trigger `depthswalker/010`), so it
self-paces exactly. Denizen-facing buffs go first, so an interrupted run still lands the
ones that matter for bashing. `dw setup force` re-intones even standing defences;
`dw setup stop` clears the queue.

| Word | Effect | Defence flag |
|---|---|---|
| `intone trusad` | **raises critical-hit chance vs DENIZENS** | `precision` |
| `intone tsuura` | **reduces damage taken from DENIZENS** | `durability` (?) |
| `intone mainaas` | augments skin vs cutting/blunt | `bodyaugment` (?) |
| `intone mainaad scythe` | scythe cutting edge (+damage) | none |
| `intone balateth scythe` | scythe speed | none |
| `intone tah'maal` | cloak fire resist + rebirth recovery | none |
| `intone ukhia` | clot without spending willpower | none |
| `intone qamad` | deeper meditation regen | none |
| `intone dalem` | +5 phylactery shadows | none |

Deliberately excluded: **Kail** raises a prismatic barrier, which stops *us* attacking
too (emergency command, not a standing buff); **Laiad/Hailad** are denizen-targeted
actions; **Tooros** damages the caster.

**The bashing keeper** (`ataxiaBasher_dwKeeper`) only re-ups a buff when GMCP reports the
defence actually **dropped** — and therefore only covers the three with defence flags.
The flagless words can't be observed, so re-asserting them mid-bash would be blind spam;
they live in `dw setup` only. The keeper yields the word balance whenever a shield is
standing.

The `(?)` mappings are **inferred** from the AB text, not confirmed against a live `DEF`
— correct them in `ataxiaTables.defenceWords` (`deffing/004`) if wrong. `defs valid` now
prints the raising command beside the protocol name (`Precision (trusad)`) so the mapping
is visible in game.

### Toggles

`bash dw boinad on|off` (default off — 32 rage + the shared word balance for a 5s charm),
`bash dw cull on|off` (default off), `bash dw keepers on|off` (default on),
`bash dw distortboost on|off` (default on: the Timequake distortion is cast boosted, no equilibrium).

### Mnemosyne boon: Flashforward (v4.7.146)

> *"You deal 20% bonus damage while you possess the chrono blur defence."*

`blur` is one of the GMCP-tracked Depthswalker defences, so this is a keep-it-up job --
but `CHRONO BLUR` is an **Aeonics** command paid in **age and equilibrium**, not the word
balance, so it rides beside the balance swing and never competes with nakail or the
Terminus buffs. It is not free: the swing waits for its equilibrium (v4.7.553, `kb/mechanics/balance-and-queueing.md`, "An equilibrium rider is not free"). It fires on shielded rounds too: the buff is on *us*, and a shield round
still ends with a swing.

`ataxiaBasher_dwFlashforward` (basher/002) re-ups only while `dwFlashforward` is set and
`ataxia.defences.blur` is down, with an 8s attempt-hold for the defence line to land, and
capped by `ataxiaBasher.dwAgeCap` (default **400** -- the yellow/orange boundary in
`getAgeColour`) so bashing can never price out the chrono kit. Standard boon lifecycle:
claim intercept, BOONS-row trigger `mnemosyne/038_Flashforward`, cleared on run
start/end.

**On the bashing HUD** (`tarc`): the Depthswalker block shows **Age** (colour-coded on the
same 250/400/600 thresholds as `getAgeColour`) and whether the **Word** balance is ready
or spent, then a row of buff chips -- Blur / Trusad / Tsuura / Mainaas -- **green when the
defence is standing, grey when it is down, and RED when it is down while Flashforward is
paying us to have it up**. A `Flashforward +20% dmg while Blur` line appears while the
boon is claimed.

### Live-log findings (2026-07-29, Mnemosyne, Death Knight + soldier of Osterrych)

**Confirmed fire lines** (all now wired):
- **Chrono Curse** → `Bending your formidable will upon <t>, you slow the passage of time
  about him to a crawl.` — the first confirmed denizen-AEON *apply* line in the whole
  system (`BR_AFFS.aeon.apply` was nil for every class). Trigger
  `denizen_attacks_misc_lines/015`, which also calls `ataxiaBasher_dwConfirm("curse")`.
- **Curse wear-off** → `<t> abruptly begins to move at normal speed again.` (trigger 016).
- **Shadow Drain** → `You command the shadow of <t> to begin siphoning away the life of
  its host.` (already matched by trigger 330); ticks as `<t> grows paler as her shadow
  grows more opaque.`; ends `The shadow of <t> is no longer siphoning away her life.`
  Observed duration ~9s, ticking 239 → 512 → 2048 → 128 → 32 (unblockable).

**MEASURED: denizen aeon lasts ~5.6s** (landed 12:15:14.0, expired 12:15:19.7) against
curse's **35s cooldown** — about 16% uptime. That killed the rage-banking rule: holding 24
rage and skipping the filler to guarantee a 5-second mitigation window loses more damage
than it saves. Curse now fires when affordable and yields otherwise.

**Two intone wordings, one balance.** Outward words print `Imbuing your voice with power,
you intone, "X".`; Augmentation self-buffs print `Taking a steadying breath, you turn your
focus inward and proclaim, "X".` The second was unmatched, so `wordBal` stayed TRUE after
Mainaas and the next word would be sent into a balance we didn't have. Same balance,
confirmed by timing: Mainaas at 12:15:06.4 → `You may intone another word of power.` at
12:15:12.5 = 6.1s ≈ its 6.50s cost.

**Reap damage samples** (Agith'maal's ire, psychic): base non-crit vs the Death Knight
**2515**, with crits at 5030 (2x), 10060 (4x) and one 25180 vs the soldier. A second
cluster of **599/750/786** hits appeared under conditions not yet identified — use
`bash probe on` to separate them rather than guessing.

**The atrophy DoT is gear, not class.** `<t>'s form begins to atrophy as your attack
kindles ethereal mist...` + `Time wreaks ruin upon <t>...` (~178/tick, decaying to 88/92/5)
fired here on Depthswalker, having first been seen on Golden Dragon — so the
`highlighting/029` trigger is correctly class-agnostic.

**Problems seen, worth watching:**
- HP rode at **1-3% for ~15 seconds** while the basher kept swinging. This was a
  Mnemosyne (no-flee) fight, so fleeing was off the table, but nothing shielded either.
- The keeper intoned **Mainaas at 12% HP while prone** — fixed in v4.7.145 by gating the
  keeper on `dangerLevel() == "attack"`.
- **Shield bounces cost ~5 rounds** (`A dizzying beam of energy strikes you as your attack
  rebounds off...`), across three separate shields of ~2.5-3s each. Rage deliberately
  isn't spent on shields; with a second denizen present, `shieldswap` retargeting is the
  lever worth checking.
- Three `You must wait a short time before you can use a battlerage ability again.`
  rejections — trigger 329 arms the global cooldown reactively, so this self-corrects,
  but it means the 1s gate is occasionally optimistic.

### Open questions (live capture needed)

- **reap vs cull**: the wiki gives no damage and no balance figures for either. Use
  `bash probe on` and compare — this is the single biggest DPS unknown.
- **Aeon uptime**: `BR_AFFS.aeon.dur` is 6s against Curse's 35s cooldown. If that is
  accurate the control-banking rule may not pay; capture the aeon wear-off line and
  measure. Dropping `control = true` from the Curse row disables banking with no other
  change.
- **Erasure's inputs**: does *aeon* also satisfy it? The AB text names only weakness and
  amnesia. If aeon counts, Curse → Erasure becomes a self-sufficient solo combo and the
  whole priority order changes.
- **Nakail**: real cooldown (the AB cooldown field is present but empty), and the
  shield-destruction line, to replace the intone-echo proxy.
- **332:53** (`You hold out one hand towards <t> as something made of shadow and ice
  rises...`) is unattributed and shadow-flavoured — likely `chrono curse`. Confirm, then
  wire `ataxiaBasher_dwConfirm("curse")` + `dsSetAff(target, "aeon")`; that would finally
  fill `BR_AFFS.aeon.apply`, which is nil for every class today.
- **Phylactery**: do denizen kills yield shadows? If not, the whole Assimilate/Mutilate
  tier is dead weight in PvE and should be documented as such.
```yaml
deferred_not_worth_wiring:
  chrono_deteriorate: "only Aeonics ability whose works-against names denizens, but the
    effect is -1 INT per affliction + increased depression damage -- an INT debuff and a
    PvP curse multiplier, neither converts to denizen kill speed. 300 age for nothing."
  shadowmancy_instills: "pure affliction ladders (degeneration/depression/madness/
    retribution/leach) -- denizens ignore them"
  dictate_kill_route: "executes below 40% max MANA -- irrelevant to denizens"
  tooros: "AoE that damages the caster too, and Works: Adventurers"
```


## PvE: one word balance, three claimants (v4.7.193)

`NAKAIL` (shield break) > Terminus keepers (`intone trusad`/`tsuura`/`mainaas`) > `BOINAD`
(the crowd charm battlerage). All three intone, and there is exactly one word balance -- and
because the assembled round is a single queue entry, two intones in one chain means the second
is rejected outright. `ataxiaBasher_dwBattlerage(sp, wordUsed)` therefore takes the caller's
answer about what the round already claimed; a current-state read of
`ataxiaTables.depthswalker.wordBal` cannot see it, since the keeper is still only a string in
the buffer. The keeper wins the tie (it fires only when a GMCP-tracked defence actually
dropped, and holds 20s between attempts) and goes quiet once all three defences are up,
handing the word balance back to boinad.


## PvE: the AEONIC CASH-IN (v4.7.265, corrected v4.7.267) -- not boon-gated

Two Aeonics abilities pay off afflictions the rotation is ALREADY APPLYING, and neither needs a
Mnemosyne boon to be worth casting:

| Ability | AB | Age | Fires when the denizen carries |
|---|---|---|---|
| `CHRONO DETERIORATE <t>` | 2425 | **300** | recklessness, charm, fear, **aeon**, amnesia (MIND-ADDLED) |
| `CHRONO DEGENERATE <t>` | 2423 | **700** | inhibit, weakness, sensitivity, clumsiness (PHYSICALLY PLAGUED) |

Both deal significant magical damage; the **Herald of Infirmity** boon only adds 25% on top, so the
coordination stands on its own. All nine afflictions were already modelled by
`basher/008_Denizen_State.lua` (`ataxiaBasher_BR_AFFS`), so nothing new had to be tracked.

**The loop feeds itself.** DW battlerage applies two of the five mental triggers -- `chrono curse`
gives aeon, `intone boinad` gives charm -- so the rotation plants and `ataxiaBasher_dwAeonicCashIn`
collects a round later. Same shape as Blademaster's reckless-denizen Headstrike.

Decisions worth keeping:

* **It REPLACES the swing.** Neither AB states a balance type. If they are balance abilities an
  appended swing would be REJECTED *after* the age was already spent; if they are equilibrium we
  merely lose one `shadow reap`. Replacing is the recoverable error in both directions.
* **Deteriorate is preferred** (300 age vs 700), and **amnesia sorts LAST** because `chrono erasure`
  consumes weakness/amnesia -- otherwise the two cash-ins fight over the same affliction.
* **Never boosted** (both ABs say denizens cannot be), age-capped on `ataxiaBasher.dwAgeCap` like
  chrono blur, PvE-only (`type(target) == "number"`).
* **The off switch is `ataxiaBasher.dwAeonic = false` and has NO ALIAS.** v4.7.265's own notes said
  "`bash dwaeonic off` to disable" -- there is no such command; the field is read at
  `basher/002:1214` and written by nothing. Documented as the gap it is rather than left as an
  instruction that fails silently when typed.

### It was announcing without casting (v4.7.267) -- a REPLAY, not a hold

The v4.7.265 cut echoed the cash-in and then sent nothing. `queue addclearfull` **wipes the whole
server queue every round**, so a 4s in-flight HOLD ("do not emit again") had the command deleted by
the next rebuild while the hold kept it from being re-added. What survives that loop is a **REPLAY**
-- `ataxiaTemp.dwAeonicPending` re-emits the same command verbatim, byte-for-byte, until a fire line
releases it, which is the same mechanism the owned battlerage rotations use.

**The v4.7.265 test was pinning the bug** (it asserted the echo, which fired) and had to be
rewritten. Also fixed there: the separator was stripped with `aeonic:gsub("%s*$","")`, which removes
whitespace -- but the separator is `;`, so every cash-in round shipped a trailing empty command.

## Mnemosyne boon: TIMEQUAKE (v4.7.264)

> "Your aeonics distortion ability now deals magic damage to all denizens when distorting a
> location."

`CHRONO DISTORTION [BOOST]` (AB 2426), works on "Adventurers and room", **300 age**. User-directed
shape: at **2+ denizens, on entrance, once per location.**

* **Boosted (2026-12-01, the maintainer's decision).** The basher sends `chrono distortion boost`.
  AB 2426 (`kb/raw/abadmin/aeonics_distortion_2426.txt`): "boosting this ability removes the eq cost.
  However, the older you are, the less able you are to maintain this spell, resulting in it becoming
  progressively less potent the older you grow." Until then it went out plain on the belief that "an
  eq ability already rides free beside the balance swing" -- FALSE (v4.7.553, `kb/mechanics/balance-and-queueing.md`,
  "An equilibrium rider is not free"). Boost removes the equilibrium the swing waits for; the potency
  penalty grows with age and the cast goes only at age <= `dwAgeCap` (400), so we are young when we
  cast; the escape block's potency is not relied on. UNCONFIRMED: whether the potency also scales the
  Timequake damage, and whether a boosted cast prints the same confirmation line (073). The setting
  `ataxiaBasher.dwDistortBoost` is read as `~= false` (no migration); `bash dw distortboost off` sends
  it plain. A boosted distortion spends no equilibrium, so it still goes while an escape owns the
  equilibrium; a plain one and chrono blur stand down (`.claude/projects/basher/README.md`, "Rider rounds").
* **The refusal is the authority.** `You have already distorted time in this location.` (trigger
  `mnemosyne/074`) is what stops a re-cast -- our own room bookkeeping cannot be trusted across a
  dementia-renumbered room, and the cast line `Bending your considerable will upon the temporal
  flow...` (073) confirms a real one.

## Curse wear-off: the line was already wired (v4.7.268)

`<t> abruptly begins to move at normal speed again.` -- **trigger 016 already handled it.** The
apparent gap was in the TESTS: `test_mnemosyne.lua` never loaded `basher/008_Denizen_State.lua`, so
the aeon-clearing path had nothing to clear and its assertions were measuring a stub. Two sibling
leaks in the same family were fixed with it (a file-scope `dsSetAff` redefinition, and a
`dsHasAff = nil` that leaked out of one test into every later one). **A test file that never loads
its subject tests whatever leaked in from the file before it.**
