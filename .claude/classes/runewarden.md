# Runewarden

## Metadata
- **Type**: Knight
- **Combat Style**: Limb | Affliction (depends on spec)
- **Difficulty**: Medium
- **Lock Affliction**: Weariness (blocks Fitness passive cure)

## Skills
```
Runelore: Mystical runes for combat and utility
Discipline: Passive abilities and combat enhancements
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
  new_2026_10_23: |
    RETALIATE (Weaponmastery, AB id 3288, AB captured 2026-10-28). Syntax DEFEND <target>.
    You take much of the damage from blows aimed at the adventurer you defend, and you hit back
    at anyone who attacks them, "so long as you are able". A group ability: it does nothing in a
    1v1. Not wired. Its start/stop lines and whether DEF shows it (the cleaner already knows a
    `retaliation` defence key, deffing/004:103) are not captured.
```

> **Implementation note**: Only **Dual Blunt (DWB)** has an implemented dispatch offense
> (`dwbRunie`, `dwb_runie/001_DWB_Runie_Logic.lua`). The `zz`/attack aliases gate it on
> `ataxia.vitals.knight == "Dual Blunt"`
> (`aliases/.../152_First_Attack_(All_Classes).lua:23-26`). **`ataxia.vitals.knight` is the
> canonical weapon-spec read** (parsed unprefixed by `ataxia_Vitals_Update` from `charstats`);
> the old positional `gmcp.Char.Vitals.charstats[3] == "Spec: Dual Blunt"` was replaced in v4.7.102
> because charstats order isn't guaranteed (RW Spec at `[3]`, Infernal at `[4]`). **Two Handed**
> has its own offence since v4.7.465 (`rw2h`, `rw_2h/001_RW_2H_Logic.lua`, see "Two Handed offence"
> below), on `zz`, and a group round on `sr` since 2026-12-08 ("Two Handed group round" below). SnB has no
> RW-specific offense. `dwc/003_Runewarden_Group_Lock.lua` (`runeGroupLockAttack`, 2026-02-12) is a DWC venom
> lock that no alias calls: its header names an alias `rwgl` that was never written. DWC's solo alias `xxx` runs
> `dwcpriosheadprep()` (`dwc_runie/004_Head_Prep.lua`), see "DWC: the head route" below. The new
> `rwdwcGroup_dispatch()` runs on `sr` through the installed Runewarden Dual Cutting branch in
> `src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua:154`. See "Group round (`sr`)".

## Kill Routes (DWB — `dwbRunie`)

The implemented offense (`dwb_runie/001_DWB_Runie_Logic.lua`) has **three modes**, selected via
`dwbRunie.setMode(...)` (aliases `rwtorso` / `rwpulp` / `rwgroup`). All kills are momentum-fuelled
damage, not disembowel/behead. Shared finishers (checked in `dispatch()` before mode routing):
**BISECT** at low health and **PULP** on a mangled head or 5+ skull fractures while prone.

### Mode: Torso Damage (`rwtorso`, default)
```yaml
type: limb + damage
summary: Break both legs (expend → prone) + torso, then assault the torso with flails
steps:
  1: "Prep left leg, right leg, torso (doublewhirl, lower-damage limb first)"
  2: "whirl right leg expend  → prone"
  3: "doublewhirl left leg torso  → break both"
  4: "assault <target> torso (flails) when he is PRONE and momentum ≥3, doubled at ≥6"
  5: "morningstar doublewhirl torso pressure to rebuild momentum between assaults, and while he stands"
fork: "If target RESTOREs torso while legs still broken → pivot to skull fractures → PULP"
evidence: "dwb_runie:552-611"
```

### Mode: Head Pulp (`rwpulp`)
```yaml
type: limb + execute
summary: Break legs (prone) + head, assault head to mangle, build skull fractures, PULP
steps:
  1: "Prep left leg, right leg, head, torso (torso prepped for fork options)"
  2: "whirl right leg expend → prone; doublewhirl left leg head → break both"
  3: "assault <target> head at momentum ≥7 (mangles head)"
  4: "skull-fracture loop (doublewhirl head head [expend]) toward 5 fractures"
  5: "dismount;pulp <target> once head mangled OR 5+ skull fractures + prone"
fork: "Tumble fork — if target escapes prone → morningstars to the torso (already prepped); no ASSAULT until he is prone"
evidence: "dwb_runie:617-686"
```

### Mode: Group (`rwgroup`)
```yaml
type: limb + damage (team)
summary: Prone + torso damage with party callouts for pile-on coordination
notes: "Same break/execute shape as torso; sends 'pt <target> PRONE + TORSO BROKEN - PILE ON' via partyrelay"
evidence: "dwb_runie:692-728"
```

### Shared finishers (dispatch, all modes)
```yaml
bisect:  "assess <= 34 (config.bisectThreshold) and no shield → wield bastard;bisect <target>"
pulp:    "prone + (head mangled: 200% or concussion) OR skull fractures >= 5 → dismount;pulp <target>"
evidence: "dwb_runie:230-232,205-212,716-728"
```

## Momentum (core resource)
```yaml
# dwbRunie.getMomentum() = tonumber(ataxia.vitals.class)  (dwb_runie:189-204)
source: ataxia.vitals.class
thresholds:
  assault_torso:        ">= 3   (canAssaultTorso)"
  double_assault_torso: ">= 6   (canDoubleAssaultTorso — two torso assaults in one action)"
  assault_head:         ">= 7   (canAssaultHead — mangles head instantly)"
notes: |
  Momentum drives every mode. Morningstar doublewhirl builds it; flail assault spends it.
  Parry response and skull-fracture loops branch on 2+ / 1 / 0 momentum.
```

## Mode Aliases
```yaml
# aliases/.../dwb_runie/001_DWB_Runie_Mode.lua (regex ^rw(torso|pulp|group|status)$). Until v4.7.591 its group was switched
# off, so none of the four did anything
rwtorso:  "dwbRunie.setMode('torso')"
rwpulp:   "dwbRunie.setMode('pulp')"
rwgroup:  "dwbRunie.setMode('group')"
rwstatus: "dwbRunie.status()  — echoes mode, momentum, per-limb damage, skull fractures/cracked ribs"
# attack keys (152_First_Attack): zz → setMode('torso') + dispatch(); gated on ataxia.vitals.knight == "Dual Blunt"
```

## Offensive Abilities (DWB — actual fire commands)
```yaml
# These are the commands dwbRunie actually issues (dwb_runie:442-448,485-488,566,718,725,732)
whirl:
  effect: "Single-weapon limb hit (e.g. break a leg with 'expend')"
  syntax: "whirl <target> <limb> [expend]"

doublewhirl:
  effect: "Both weapons; prep or break one/two limbs. 'expend' consumes momentum"
  syntax: "doublewhirl <target> <limb> [expend] [<limb2> [expend]]"
  expend_relapse: "Since 2026-10-23 (Weaponmastery 93) the attacker gets ONE uniform message when an expended
    affliction relapses, and the stray paralysis message on an asthma relapse is gone. Our code reads no relapse
    line: blind 2.5 s timers in `expend_afflictions/006-012` re-add the affliction (kb/CONFLICTS.md #42).
    v4.7.451 fixed `007`'s key (`clumsiness`) and `011`'s pattern type, which never matched"

assault:
  effect: "Flail/morningstar momentum-damage strike; torso ≥3 mom (≥6 doubled), head ≥7 mom (mangles)"
  syntax: "assault <target> torso | head"
  # ABADMIN 2102: a PRONE target only, 2.80 s of balance (longer on the head). HEAD: the damage level goes up one
  # full level. TORSO: no limb damage, but cracked ribs: 2 with no trauma, 3 with mild, 4 with serious (trigger 197).
  # The developer made the torso damage scale with the trauma (classlead 260, live); the scale is not known.
  # To capture: one ASSAULT at no, mild and serious trauma, with the damage lines.

pulp:
  effect: "Head execute — mangled head or 5+ skull fractures while prone"
  syntax: "dismount;pulp <target>"

bisect:
  effect: "Low-health finish (assess <= 34, no shield); wields a bastard sword first"
  syntax: "wield bastard;bisect <target>"
  # AB (2026-07-31): "BISECT <target> [venom]" | works on adventurers AND DENIZENS |
  # 4.00s of BALANCE. Requires an edged runeblade with HUGALAZ sketched on the blade.
  # Multi-typed: lightning first, then cutting. Bypasses rebounding/reflections but
  # LEAVES THEM INTACT. The "slain outright at <=20% health" clause is ADVENTURERS ONLY.
  # SnB does NOT need the bastard re-wield -- an edged longsword qualifies (live: Valafar).
  # PvE: see the Thunderclap boon below.

fracture:
  effect: "Used in the raze/strip path to remove rebounding/shield"
  syntax: "falcon track <target>;falcon slay <target>;fracture <target>"

falcon:
  effect: "Falcon companion - slay (prepended to assaults), track/rake, plus 'falcon rake' bash pet hit"
  syntax: "falcon slay | track | rake <target>"
  # Rake has TWO landing animations, both matched since v4.7.178 (trigger 370):
  #   "A razor-beaked falcon dives at <t>, raking his face with its talons."
  #   "A razor-beaked falcon rips out a chunk of <t>'s flesh with its beak."
  # They re-arm the 30s cooldown from the LANDED moment, not from the order. Negative
  # lookaheads (?!you,) / (?!your flesh) keep the turned-on-us forms out -- counting those
  # would put the rake on cooldown for a hit we never ordered. Trigger 376 owns the at-us
  # case and sends `order falcon passive` (free, no balance).
  # Highlighted like the Infernal hyena maul: order = dark_sea_green, landing = chartreuse
  # bold, refusal = dim_grey. Never the orange family (user-reserved).

# Runes are applied as WEAPON EMPOWERMENT, not standalone sketches (see below)
empower:
  effect: "Sets the rune empower priority on wielded weapons before attacking"
  syntax: "empower priority set isaz wunjo sowulu"
```

### Rune / weapon setup
```yaml
# dwb_runie:36-44,56-69,254-281 — runes here are weapon empowerment, NOT ground sketches / touch effects
loadout: "Dual morningstar + dual flail (the player's slots mstar1, mstar2, flail1, flail2 through ataxia_bluntWeapons, misc_scripts/038; dwbRunie.config.weapons overrides)"
per_weapon: "sketch nairat on each weapon; sketch configuration wielded isaz wunjo sowulu"
empower:    "'empower priority set isaz wunjo sowulu' sent once on weapon-type switch (anti-spam)"
switching:  "morningstar for prep/breaks/head; flail for torso assault"
```

## Defensive Abilities
```yaml
fitness:
  skill: Weaponmastery
  effect: "Passively cures asthma"
  cures: [asthma]
  blocked_by: [weariness]
  trigger: "Automatic when asthma is gained"

sowulu:
  skill: Runelore
  effect: "Weapon-empower rune in this system (part of the isaz/wunjo/sowulu empower set), not a self-heal"
  syntax: "empower priority set isaz wunjo sowulu"
  note: "isaz, wunjo and nairat are likewise applied here as offensive weapon runes, not touch/ground effects"

thurisaz:
  skill: Runelore
  effect: "OFFENSIVE line-of-sight damage, not a barrier (740_Rune_Found.lua:64 = 'LoS damage').
           The alias sends it targeted -- you do not sketch a defensive barrier FOR someone."
  syntax: "sketch thurisaz on ground for <target>   (aliases/.../137_thurisaz.lua:17)"
  note: "Corrected v4.7.171; this file previously called it a defensive barrier rune."

dagaz:
  skill: Runelore
  effect: "THE passive heal -- cures one affliction on its own timer. See the Dagaz section below."
  line:   "A rune like a rising sun upon the ground flares, bathing you with healing magic."
```

### Dagaz - the passive heal (v4.7.171)
```yaml
# Ground rune (Runelore). Fires on its own timer and cures ONE affliction for free.
line:      "A rune like a rising sun upon the ground flares, bathing you with healing magic."
effect:    "cures affs" (740_Rune_Found.lua:62)
interval:  "12s (user-confirmed 2026-07-30). passiveCooldownTimingsV3.passive_dagaz,
            affliction_tracking_core/007:1136. This is a GAME CONSTANT shared by 23 of the 27
            tracked passives -- the table groups them under a literal '-- 12s cooldowns'
            comment, dagaz and fitness among them. Only hallelujah (14s) and the tarot
            passives suntarot/panacea/fool (20s) differ. An earlier note here called the
            number an enemy-side model of unknown applicability to us; that was wrong."
trigger:   "passive_active/027_Dagaz_(Runewarden).lua -- ONE trigger, BOTH sides. The capture
            is (\w+): an enemy's rune yields their name and feeds the V3 target tracker; ours
            yields the literal 'you'."
gotcha:    "Until v4.7.171 only the enemy branch existed. isTargeted('you') is false, so on our
            own proc the trigger fired and did NOTHING -- not even its highlight. The self
            branch now highlights the line medium_sea_green (deliberately not spring_green,
            which already means parry-success)."
not_tracked: "We still have no idea whether OUR dagaz is ready -- passiveCooldownsV3 is
            entirely enemy-side, and no ground rune in the package is tracked as a state
            (sowulu/raido/thurisaz are all send-only with room/ripple latches)."
```

### Thunderclap (Mnemosyne boon) -- bisect becomes the crowd swing
```yaml
# ataxiaBasher_rwBisect, basher/002. Flag mnemThunderclap (trigger mnemosyne/052).
boon:      "Your bisect ability now strikes a third time, dealing bonus electric damage
            to all denizens in your location."
effect:    "BISECT stops being a single-target finisher and becomes a ROOM hit."
gate:      "ataxiaBasher.bisectAt denizens (default 2). Over a 4s window combination lands
            2 swings on ONE mob; bisect lands 1 empowered strike on the target PLUS electric
            on EVERY denizen -- twice the balance for room-wide coverage. At 1 denizen there
            is nothing to splash to, the only case the gate excludes; from 2 upward bisect
            covers ground combination cannot, widening with each extra mob. bisectAt tunes
            UPWARD only -- 2 is a CLAMPED FLOOR, not a default (user rule): at one denizen
            the third strike has nothing to splash to, so no setting makes it correct.
            Same SHAPE of trade as Arc, but a much better price -- see below."
replaces:  "the swing (both spend balance) -- but the FREE falcon rake still rides"
outranks:  "ARC (Indiscriminate boon), when both are held. Both are crowd-gated BALANCE
            swaps, so at most one lands per round. Bisect buys room-wide reach for the
            price of an ORDINARY swing; arc buys the same reach for 4.75s, more than two
            normal swings. Taking the cheap one is free money, so bisect wins and arc is
            the answer only when Thunderclap is not held (v4.7.244)."
skips:     "shielded rounds (bisect bypasses rebounding, NOT shields); non-numeric target"
execute:   "the <=20% slain-outright clause is ADVENTURERS ONLY in the base ability -- but the
            STORMCLEAVER boon drops that qualifier and turns it on for denizens. See below."
prereq:    "an edged runeblade with HUGALAZ on the blade -- NOT managed by the system.
            Nothing here knows hugalaz and the blade-sketch syntax was never captured."
fire_line: "Lightning follows the path of <weapon> as you sweep it at <target>, a clap of
            thunder heralding your strike.  -> highlighting/035, chartreuse bold"
```

### Uruz on the ground -- crowd healing (v4.7.248)
```yaml
# ataxiaBasher_rwUruz, basher/002. NOT boon-gated -- base Runelore.
user:      "in rooms of 3 or more denizens, the first thing we should do is sketch uruz on
            ground for healing of health" (2026-08-11)
command:   "sketch uruz on ground"
effect:    "health regeneration. Corroborated in-tree: the rune identification tables
            (triggers 738/740, totem/001) map uruz -> 'hp regen' from its totem description
            'like a lightning bolt'."
gate:      "3+ denizens (ataxiaBasher.uruzAt). A DEFAULT, not a clamped rule -- unlike
            bisect's floor of 2 there is no count at which regeneration is wrong, only counts
            at which it is not worth the prefix."
once:      "per ROOM, latched on the room number like sowulu. The rune sits on this room's
            ground; a new room needs its own and re-entering re-sketches. No expiry line has
            ever been captured, so no duration-based refresh -- that would be invented timing."
position:  "FIRST in the assembled round: uruz -> sowulu -> battlerage -> swing."
shielded:  "RIDES a shielded round, unlike sowulu. Sowulu skips one because splash damage is
            pointless while razing; uruz heals US, so the target's shield is irrelevant to it,
            and a crowded room whose opener is a raze is exactly when we want it down."
```

### Stormcleaver (Mnemosyne boon) -- bisect EXECUTES a nearly-dead denizen
```yaml
# ataxiaBasher_rwBisect, basher/002. Flag mnemStormcleaver (trigger mnemosyne/062).
boon:      "Your bisect attack now executes denizens with less than 20% of their maximum
            health."
mechanic:  "Switches on a clause bisect ALREADY HAS. AB 3107: 'If your target is an ADVENTURER
            and at 20% of their health or lower when the cutting damage would be applied, they
            will be slain outright instead.' The boon drops the adventurer qualifier."
gate:      "ONE denizen at or under ataxiaBasher.bisectExecuteAt (default 20). Deliberately NOT
            crowd-gated: the Thunderclap floor exists because splash needs somewhere to splash,
            and a kill does not."
priority:  "checked BEFORE the crowd gate, and outranks ARC -- both spend balance, so only one
            lands, and a guaranteed instant kill beats spread damage. It also denies the
            self-healing denizens ('...ceases tending to his wounds') any chance to recover."
independence: "Thunderclap and Stormcleaver are INDEPENDENT and pull opposite ways. rwBisect no
            longer head-gates on Thunderclap -- doing so made Stormcleaver silently inert for
            anyone holding it alone (v4.7.246)."
hp_read:   "bisectTargetHp() -- gmcp.IRE.Target.Info.hpperc, falling back to denizen state.
            A MISSING READING MEANS NO EXECUTE (hpperc is '-1' when the server has said
            nothing). Opposite default from the legend deck's targetNearlyDead: there a wrong
            guess withholds a card, here it spends 4s of balance on a finisher that cannot
            finish anything."
threshold: "`<=`. The boon says 'less than 20%', the AB says 'at 20% or lower'; hpperc is
            LAST-PROMPT data on a mob we are actively hitting, so the real figure when the
            cutting damage lands is already lower -- the boundary errs in the safe direction."
skips:     "shielded rounds -- a shield stops the strike before any damage type is applied"
```

### Indiscriminate (Mnemosyne boon) -- ARC becomes a denizen AoE
```yaml
# ataxiaBasher_knightArc, basher/002. Flag infIndiscriminate (trigger mnemosyne/041).
boon:      "Your Arc is now effective against denizens."
ability:   "ARC -- WEAPONMASTERY, general, all four specs. So this is a Runewarden ability
            as much as an Infernal one; it was wired for Infernal only from v4.7.145 to
            v4.7.243 because Infernal was the class in the tower when the boon was first
            captured (corrected v4.7.244)."
effect:    "Normally reads 'Works on: Adventurers and room' -- dead weight in PvE. The boon
            is what makes it hit denizens."
form:      "UNTARGETED (room-wide), 4.75s balance. Naming a target is 3.00s and hits only
            them -- we always want the room form."
gate:      "ataxiaBasher.arcAt denizens (default 3; legacy ataxiaBasher.infArcAt still read
            as a fallback). 4.75s against a ~2s dsl is 2.375 normal swings, so at TWO
            denizens arc lands 2 hits where focused swinging lands ~2.4 -- a loss. Three is
            where it starts paying. User-directed: 'if denizens is more than 2'."
replaces:  "the swing (balance) -- the battlerage still rides, and so does the falcon rake"
skips:     "shielded rounds (break the shield first)"
loses_to:  "BISECT under Thunderclap -- same coverage, ordinary-swing price"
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
# DWB prep set depends on mode (dwb_runie:476,540,620)
prep_set:
  torso_mode: [left leg, right leg, torso]
  pulp_mode:  [left leg, right leg, head, torso]
break_sequence: "whirl right leg expend (→ prone), then doublewhirl left leg + <torso|head>"
finisher: "assault torso / PULP head / BISECT (see Kill Routes) — no DISEMBOWEL exists in code"

## Parry Handling (dwb_runie:218-228,367-383)
parried_limb_source: "ataxiaTemp.parriedLimb ('none' when clear)"
disable_parry: "doublewhirl ... left arm expend  → applies 'numbedleftarm' (isParryDisabled)"
parry_response_by_momentum:
  "2+": "doublewhirl <primary> expend left arm expend  (disable + progress)"
  "1":  "doublewhirl left arm expend <unprepped non-parried limb>"
  "0":  "untargeted doublewhirl to generate momentum"

## Restoration forks
torso_mode: "torso RESTOREd while legs broken → pivot to skull fractures → PULP (dwb_runie:580-583)"
pulp_mode:  "head RESTOREd while prone → torso assault (dwb_runie:648-658); target stands (tumble) → torso with morningstars (:624-634)"

## Misc gates (dwb_runie:441,708-720,730-735)
clumsiness: "auto-cured with 'discipline' before breaking legs"
anti_serpent: "vs a Serpent with impatience the round holds behind the shield until impatience is cured. Any attack drops our own shield (kb/raw/logs/2026-11-01_elmer_alchemist-vs-serpent_loss_Z5cyffxx.txt:78). With the shield already up (GMCP Char.Defences) it sends only `curing prioaff impatience` and no longer re-queues a redundant `touch shield`. An attack queued before impatience landed is no longer cleared by the hold (2026-11-08, not yet run in Mudlet)"
anti_serpent_open: "OPEN STRATEGY ITEM, the user decides: hold behind the shield or attack through impatience (Z5cyffxx.txt:78, 4c_SeyaA.txt:1931; the shield's 3.40 s of equilibrium, kb/raw/live/probes_2026-11-01.txt:55: ours, with the Aldar Diadem; 4.00 s without one). The code holds"
instant_cath: "myinstantcath → touch shield"
raze_path: "rebounding/shield → falcon track;falcon slay;fracture <target>"
```

## Bashing (PvE)
```yaml
# ataxiaBasher_runewardenBashing() is spec-branched on ataxia.vitals.knight
# (basher/002_Class_Bashing.lua:3807-3845)
attack_skill: Weaponmastery
spec_branches:
  Dual Cutting: { raze: "razeslash <target>",                    bash: "dsl <target>" }
  Two Handed:   { raze: "carve <target> speed" (splinter when a warhammer is wielded, v4.7.452, basher/015), bash: "[wield <weapon>;]slaughter <target> speed" }   # SPEED inline since 2026-12-07 (battlefury_focus below)
  # v4.7.455: bisect/arc rounds send "wield bastard;" first (bisect needs an edged runeblade,
  # arc a sword) unless GMCP shows the bastard in hand. Normal rounds wield the weapon with the
  # higher measured DPS (ataxiaBasher_twoHandPick, basher/015; `bash twohand`). Since v4.7.457 crits
    # are taken out: a crit hit counts as an average non-crit hit of that weapon. Since v4.7.460
    # `(2H)` echoes report the pick, its reason and the sampling (ataxiaBasher_twoHandSay).
  Dual Blunt:   { raze: "fracture <target>",                     bash: "doublewhirl <target>" }
  else (SnB):   { raze: "combination <target> raze smash",       bash: "combination <target> slice smash" }
  # `razeslash` is spelled out (v4.7.151, 002:1535) -- `rsl` is a personal server-side
  # alias, not a game command. Corrected across every knight DWC branch in the basher.
battlerage:
  raze: "ataxiaBasher.battlerage.Runewarden.raze (used when shielded + rageraze + rage >= 17)"
  # There is no 'slash'/'rend' battlerage — that was fictional.
  # PvE rotation is OWNED (RW_BR, basher/002) — timer-free, real AB cooldowns:
  owned_rotation:
    bulwark:   { rage: 28, cd: 45, target: self, note: "25% damage negation, 15s -- NOT mob-count gated" }
    etch:      { rage: 25, cd: 23, uses: "aeon or stun: extra damage, not needed (ABADMIN 2278)" }
    # Etch with aeon or stun on the denizen fires in its turn. Without one it is the LAST RESORT
    # (2026-11-13, basher/002:3711): only when nothing else fired, and only with rage for its 25 AND
    # onslaught's 36 (plus the rage floor), so it never delays onslaught; never on a Rage-Fuelled
    # charge. Before, etch never fired without the affliction: the old note "it consumes one"
    # had no source, and the game's record says only "extra damage if the target is unable to
    # dodge the attack because of aeon or stun". Whether etch takes the aeon or stun away is open.
    onslaught: { rage: 36, cd: 23 }
    collide:   { rage: 14, cd: 16 }
  # Fire lines -- each calls ataxiaBasher_rwConfirm(key) (002:1467-1473), which restamps
  # ataxiaTemp.rwBrAt[key] from the LANDED moment and releases the in-flight replay:
  fire_lines:
    collide:   "330:47 -- You charge at <t>, slamming into him and throwing him back."
    onslaught: "331:47 -- You unleash a ferocious onslaught on <t>..."
    bulwark:   |
      332:37 -- "The runes on your armour flare brightly as you adopt a defensive stance."
      The Runewarden branch (332:99-113) calls rwConfirm("bulwark") and bolds the line in
      gold -- 25% negation for 15s is the thing most worth SEEING land mid-bash.
    etch:      |
      375_Runewarden_Etch_Landed.lua (captured live 2026-07-30) -- "You trace the outline
      of a rune in the air with <weapon>. The edges catch fire as it hurtles towards
      <target>, clipping him slightly as it dissipates." Matched as a SUBSTRING on the
      opening clause (375:34, type 3), because the weapon name and the target both vary.
      Etch was the ONE ability in RW_BR with no fire line, so
      its in-flight replay had nothing to release it: after the queued etch fired, the
      next two rebuilds re-queued the SAME etch and the server rejected both ("You must
      wait a short time before you can use a battlerage ability again"). Two wasted
      cycles back to back, live.
    bulwark_end: |
      "The runes on your armour cease to glare as your bulwark ends." -- captured from the
      log but NOT handled anywhere (no trigger matches it as of v4.7.169). It marks the end
      of the 15s DURATION, not the 45s cooldown, so nothing in the rotation needs it today;
      it is the line to wire if we ever want true bulwark uptime measurement.
  # Legend deck: XYLTHUS plants a battlerage-style STUN, which is what Etch cashes in --
  # Etch's needsAff is {aeon, stun} (002:3652) and stun carries dur = 4s in
  # ataxiaBasher_BR_AFFS (basher/008:60-62). The Mnemosyne card layer (basher/010) draws it
  # only when 25 rage is affordable AND Etch is off cooldown (010:97-99, CARD_EXPLOIT), and
  # records the stun only once the draw is CONFIRMED -- an optimistic stamp is what let Etch
  # spend 25 rage on a phantom stun, twice, in the v4.7.165 live log.

# Falcon rake (ataxiaBasher)
# Free pet attack prepended to the bash when off cooldown (mirrors Infernal hyena maul).
falcon_rake:
  command: "FALCON RAKE <target>"
  cooldown: "30s (ataxiaBasher.falconRakeCooldownSec)"
  behavior: "Prepended to the spec bash string when ataxiaBasher.falconRakeReady is true"
  tracking: "basher/005_Falcon_Cooldowns.lua (triggers 370/371, timer fallback)"
```

### Battlerage READY lines — the cooldown feed we were discarding (v4.7.167)

The game names the exact ability coming off cooldown, and it does so in two wordings:

> You can use Collide again.
> Your Collide ability could be used again but you lack the necessary Rage.

The second is the *same event* seen through an empty rage bar — the cooldown expired, we
simply cannot pay for it yet. Both mean READY NOW. Trigger `328_Battlerage_Ready.lua:34-37`
captures the verb from either form and hands it to `ataxiaBasher_brReady`
(`basher/011_Battlerage_Ready_Lines.lua:136-161`), which lower-cases it, looks it up in
`BR_READY_MAP` (`011:60-81`) and clears the owning rotation's send-side stamp — for
Runewarden that is `ataxiaTemp.rwBrAt`, keyed `bulwark` / `etch` / `onslaught` / `collide`
(`011:62-65`). It also drops the in-flight replay if the pending pick is that same verb
(`011:110-113`): an ability the game just declared ready is by definition not still in flight,
so replaying it would re-send a pick whose cooldown was already reset.

Why this matters more than it sounds: until v4.7.167 `RW_BR` *guessed*, stamping an epoch at
send time and comparing against a hardcoded `cd` (`002:1501`). That guess is wrong in both
directions — too slow when a boon or gear shortens the real cooldown (the ability idles after
it was actually available), and too fast when a stamped pick never executed (queue cleared,
round refused for broken arms, target died), leaving the rotation believing an ability is
spent that never fired. The server settles it for free. The handler is class-agnostic and an
unknown verb is simply ignored, so it costs nothing for classes without an owned rotation.

**Rage starvation is the live context.** The captured lines are Collide, Bulwark and Etch
(plus Cullingblade, which is not an RW_BR slot) — Onslaught is not among them (`011:42-45`) —
and the ones quoted in the v4.7.166 log are the second, rage-starved form. Which figures:
28 (bulwark) + 36 (onslaught) + 25 (etch) + 14 (collide) is 103 rage for one pass of the
rotation, so it spends long stretches with everything off cooldown and nothing affordable.
Roughly ten free cooldown facts in three minutes, every one of them previously discarded.
This is also why the legend-deck layer's `ataxiaBasher_rageAfford` floor matters: a card drawn
for a payoff we cannot pay for is a wasted hourly charge.

Numbered 328 so it sits immediately before 329 (`Battlerage_Global_Cooldown`, the "You must
wait a short time..." rejection) — the same signal inverted. Together they bracket the true
cooldown window from the server instead of from our client-side arithmetic.

### The falcon turning on us (v4.7.167)

The Runewarden twin of the daemonic hyena flip (Infernal, trigger 372). Trigger
`376_Falcon_Turned_On_Us.lua` matches **both** of the falcon's attack lines in their
second-person form:

```
^A razor-beaked falcon dives at you, raking your face with its talons\.$
^A razor-beaked falcon rips out a chunk of your flesh with its beak\.$
```

Against a real foe those read "...dives at a revolting ghoul, raking **his** face..." and
"...rips out a chunk of **a wraith's** flesh...", so the anchored second-person patterns
cannot fire on a normal rake (`376:34-37`).

The response is `order falcon passive`, sent directly with a 10s debounce (`376:59-67`). It is
**free** — no balance, no equilibrium — so it can go out on any round, including a round we
are attack-gated on. The debounce is the hyena's: a flipped pet keeps clawing every few
seconds and one order is enough, but re-engagement re-issues rather than giving up.

Note the *cause* differs from the hyena's. `falcon` has been on the seeded
`ataxiaBasher.ownDenizens` defaults from the start (`002_Check_For_Any_Missing_Variables:146`
— `{"falcon", "baalzadeen", "ashbeast", "hyena"}`), so the basher never targeted it; something
else flipped it (an AoE clipping it, or a tower effect). The fix is the same either way, which
is why the handler does not try to diagnose. See `infernal.md` for the flip side of that
substring match — the `hyena` keyword shielding a real denizen, and the `notOwnDenizens`
exemption list added in v4.7.169.

### Sword and Board refusal lines (v4.7.167)

SnB is the spec all the live Mnemosyne work was done on, and its `combination` has two hard
prerequisites the game enforces with flat refusals. Both were previously unhandled or handled
destructively — and a refusal costs a whole round, because the basher just re-queues the same
command next prompt.

```yaml
disarmed:
  line:    "You must be wielding both a sword and a shield to execute such an assault."
  trigger: "377_Sword_And_Shield_Lost.lua"
  fix:     "wield <sword>;wield shield;grip   (377:60-68, 5s debounce)"
  why: |
    THE DANGEROUS ONE: nothing in the KNIGHT bashing path re-wields -- basher/002 re-wields
    only for Bard (:332,:349, the lyre swap) and Jester (:840), and the `wield ...;grip`
    recovery prefix lives in the PvP aliases (2h/001_Hew, dwc_runie/006:20),
    never in the RW bash. So once something knocks a weapon loose EVERY
    subsequent round is refused and the failure persists FOREVER -- unlike the broken-arms
    refusal, which at least heals itself as the limb does. GRIP is re-asserted in the
    same breath because it is the defence that resists the disarm in the first place;
    re-wielding without re-gripping just queues up the next disarm. WIELD costs no balance,
    so the recovery rides any round.
    Sent DIRECTLY, not queued -- the basher rebuilds with `queue addclearfull` every prompt,
    which would wipe a queued recovery before it ran (the same reasoning as the pet passive
    orders, triggers 372/376). The sword uses the configured `longsword` slot via
    ataxia.getWeapon, which falls back to the literal "longsword" (022_User_Config:75,81);
    plain "shield" is the idiom already used at login (login/001:147,185).

both_arms_broken:
  line:    "You cannot do that because both of your arms must be whole and unbound."
  trigger: "344_Broken_Arms.lua"
  fix:     "roll back the in-flight replay on every owned rotation (344:61-64)"
  why: |
    SnB combination needs both arms whole and unbound, which makes THE ARMS the limbs that
    gate the entire offence -- and the iron malagma in the tower has TWO arm attacks (the
    pick to the arm, the vice-like bone-snap) against ONE head attack, so a Mnemosyne sweep
    pressures exactly the limbs that switch us off. That is why its parry prediction is
    parked on an arm: self_limb_tracking/005_Denizen_Parry_Patterns.lua:53-66, `fixed` and
    not `cycle` because neither arm line names a SIDE, so an unsynchronised cycle would
    guard the wrong arm half the time. Covering one arm halves the rate at which BOTH break,
    which is the only state that matters here.
    The line is authoritative: "the round we just queued did NOT execute". The rotations stamp
    their cooldown at SEND time and hold the pick for replay, so a refused round would
    otherwise burn a client-side cooldown on an ability that never fired AND keep replaying
    a command the game will refuse again. Same treatment 329 gives the "must wait" rejection.
    The battlerage is a SEPARATE command in the same queued chain and is not necessarily
    lost -- collide/onslaught need no arms. Only the weapon swing dies.
    PRIOR BEHAVIOUR, now deleted: this trigger fired an unthrottled `diag`. Nothing in the
    package parses our own DIAGNOSE output, so the sole effect was six lines of console spam
    at the worst possible moment -- three times in 0.8s in the live log.

both_legs_hindered:
  line:    "Both of your legs must be free and unhindered to do that."
  trigger: "345_Broken_Legs_Block.lua"
  fix:     "same rotation rollback, plus M._disarmMove() (345:60-71)"
  why: |
    Also unhandled before v4.7.167. Its expensive victim is not a swing but LEAP: the
    Mnemosyne swarm module moves with `stand;leap <dir>` (mnemosyne/009_Swarm_Tactics.lua:777
    low-HP retreat, `S._escapeSuffix` the wall-escape decorator, :1071 the re-entry), and a refusal was
    SILENT to that machinery -- the move sat "in flight" until the tactical arm's timeout
    expired, stalling the low-HP escape ladder at the moment it was holding us alive.
    One broken leg does not trip this; Achaea lets you stand and walk on one. The refusal
    means BOTH -- which is also exactly when the swarm most needs to move.
```

## Fighting Against This Class
```yaml
priority_cures:
  - paralysis: "Prevents tree, allows them to continue attacking"
  - weariness: "Restores your Fitness if you have it"
  - broken_limbs: "Prevent disembowel setup"

dangerous_abilities:
  - disembowel: "Instant kill if limbs broken"
  - impale: "Locks you in place (SnB)"
  - runes: "Room control and utility"
  - pulp: "Two blunt weapons: kills when we are prone with a mangled head or five skull fractures (record 2103). Numbers and our reaction: infernal.md, vs_dwb_spec"

avoid:
  - "Letting both legs get broken"
  - "Being prone with broken limbs"
  - "Ignoring limb damage"
  - "Standing on sketched runes (algiz, lagul, wunjo)"

recommended_strategy: |
  Focus on keeping limbs healthy with restoration/mending.
  Parry legs to slow their prep.
  If they're 2H spec, watch for high damage and passive para cure.
  If they're DWC spec, prioritize curing venoms quickly.
  Be aware of runes on the ground - they provide room control.
  Watch for dagaz (the passive heal - cures one aff on a ~12s timer), thurisaz
  (line-of-sight damage) and sowulu (damage/splash). NOTE: this file previously said
  "sowulu (healing) and thurisaz (defense)" - wrong on both counts; the authoritative
  rune->effect table is 740_Rune_Found.lua:45-65 (sowulu = "damage", thurisaz =
  "LoS damage", dagaz = "cures affs").
```

## Limb Tracking
```yaml
# Uses lb[target].hits["limb"] format for limb damage tracking
# NOT tLimbs - use Romaen's limb counter format

access_pattern:
  left_leg: 'lb[target].hits["left leg"]'
  right_leg: 'lb[target].hits["right leg"]'
  left_arm: 'lb[target].hits["left arm"]'
  right_arm: 'lb[target].hits["right arm"]'
  head: 'lb[target].hits["head"]'
  torso: 'lb[target].hits["torso"]'

# dwbRunie thresholds (config, dwb_runie:65-68,179-183)
break_levels:
  prep:    "prepThreshold 99.9 — isPrepped: one/two whirl hits would reach this (not yet broken)"
  break:   "breakThreshold 100 — isBroken: damage >= 100 OR the 'damaged<limb>' aff"
  mangled: "200 — isMangled: damage >= 200 (or 'concussion' aff for head)"

pulp_check: |
  hasAff("prone")
  AND ( isMangled("head")  -- head >= 200% or concussion aff
        OR ataxiaTemp.fractures.skullfractures >= 5 )  -- config.skullFracturesForPulp
  → dismount;pulp <target>

bisect_check: |
  ataxiaTemp.lastAssess <= 34  -- config.bisectThreshold
  AND not hasAff("shield")
  → wield bastard;bisect <target>
```

## Implementation Notes
```
Triggers to watch for:
- "You have been impaled" - need to writhe
- "Your * is damaged/broken/mangled" - track limb state
- Venom messages for DWC tracking
- "sketches a rune" - rune being placed
- Rune activation messages

GMCP considerations:
- Track gmcp.Char.Vitals for limb percentages if available
- lb[target].hits["limb"] - enemy limb damage tracking
- Room items may include runes

Edge cases:
- 2H spec cures paralysis passively when attacking
- SnB has shield bash that can give random afflictions
- Runes persist until triggered or erased
- Some runes affect movement/positioning
```


## Falconry: recall leaves the bird ON YOU (v4.7.283)

`FALCON RECALL` -> `You put your fingers to your lips and utter a shrill whistle.` -> the falcon
returns **to hand, as an item**. It is not deployed again until you **drop** it and order it to
follow:

```
drop falcon
order falcon follow me
```

Both are FREE (no balance, no equilibrium), like `ORDER FALCON PASSIVE`.

The package sent `falcon recall` from the login and from the `pass` alias and never redeployed, so
the falcon sat on us and the basher's free falcon rake had no bird -- fixed by trigger
`runie_dom/021_Pet_Recall_Redeploy.lua`, which reacts to the whistle line, is Runewarden-gated
(other classes whistle for other things) and debounced 10s.

**The Infernal's hyena is the same** (corrected v4.7.284): `hyena recall` -> the same whistle ->
`drop hyena;order hyena follow me`. The four existing `hyena recall;order hyena follow me` pairings
in the tree are INCOMPLETE, not a counter-example -- they order an animal still in inventory. One
trigger covers both classes. **Paladin's eagle is deliberately unhandled**: its item keyword has
never been captured.

Other captured falcon lines: `A razor-beaked falcon wings into the room with an angry cry.`
(trigger 244, tracking), the rake cooldown/ready pair (370/371), and the two second-person attack
lines that mean **our own falcon has turned on us** (376 -> `ORDER FALCON PASSIVE`).


## FURY, and the Fury of Ages boon (v4.7.285)

**Fury is a Runewarden ability**, not just an Infernal one -- the SnB combos in
`aliases/.../snb/003` and `snb/004` have sent `fury on` beside `falcon slay` for as long as they
have existed. Base FURY is +2 strength, 500 willpower after the first daily use, capped at 4 uses
per Achaean day, which is why it is not automated normally.

The Mnemosyne boon changes the economics: 45 minutes of every hour, **+8 more strength and 20%
faster balance**, at the cost of **QUADRUPLED endurance**.

```
Your eyes rage with fury.        -> it went up          (highlighting/055)
You're already raged with fury!  -> it was ALREADY up   (highlighting/056)
```

Both mean the same thing, so one handler takes both -- and that is what makes the wade-entry check
free: `M._furyCheck()` sends `fury on` at every descent without asking whether it is needed,
because if it is not, the refusal tells us the state anyway.

`ataxiaBasher_infFury` (the `inf` prefix is legacy, kept deliberately) is now prefixed to every
Runewarden branch including the shielded one -- fury costs willpower, so it never competes with the
round. It holds fury while EP >= 60% and drops it under 25%, with a 30s anti-flap floor: **the off
switch matters as much as the on**, because quadrupled endurance is what strands a long grind.


## Runeblades and the `remweap` empower job (v4.7.465)

A runeblade is a knight weapon with **LAGUL + LAGUA + LAGUZ** sketched on it (1 Purple Ink each),
then **EMPOWER <weapon>** (2000 mana, about 10 s, works from the inventory, no wield needed). It lasts
100 months. On top of that a runeblade takes ONE core rune, and a **configuration** of 2-3 runes
around the core (`SKETCH CONFIGURATION <runeblade> <r1> <r2> [r3]`). Source: the wiki text in
`kb/classes/runewarden.md` (WIKI confidence).

```yaml
weapon_runes:            # on the blade itself
  lagul:     "base: more bleeding"
  lagua:     "base: edged -> DISEMBOWEL hits harder on internal trauma; blunt -> may numb an arm"
  laguz:     "base: more limb damage"
  pithakhan: "core: may drain mana; ALWAYS on a damaged head (ABADMIN 1137), and more than usual then (classlead 98, live)"
  nairat:    "core: may FREEZE the target"
  eihwaz:    "core: may mask the venom delivered"
  hugalaz:   "core: may add hail damage; REQUIRED for BISECT (edged blade only)"
configuration_runes:     # attune on a condition, then EMPOWER <rune> fires the effect
  kena:    "target <=40% mana -> impatience (was 20%; classlead 201, live, confirmed in 202; the wiki still says 20)"
  fehu:    "target lacks insomnia aff, or prone -> sleep (if no insomnia defence)"
  inguz:   "target paralysed -> 1 cracked rib"
  wunjo:   "target shivering -> damage per cracked rib"
  sowulu:  "hit a damaged limb -> healthleech + every fracture relapses its symptom"
  isaz:    "engage stops an escape / ground isaz unbalances -> epilepsy"
  mannaz:  "target off focus balance -> manaleech (then no mana regen)"
  sleizak: "target weary or lethargic -> nausea (then voyria)"
  tiwaz:   "target off salve balance AND no limb needs restoration -> breaks BOTH arms"
  loshre:  "target addicted -> timed aff: ginseng/ferrum drains health and mana"
```

### DWC: the head route (classleads 98, 201, 202; not captured in a log)

1. The runeblade: core PITHAKHAN, configuration KENA + MANNAZ + SLEIZAK (what `dwc_runie/004` sets before each round).
   Login sets `empower priority set isaz sleizak kena`, so without that round ISAZ goes first.
2. Break the HEAD first. While it is damaged each hit of the runeblade drains mana. Only restoration ends it, about 4 s.
3. At 40% mana KENA attunes on the first hit of the next DSL and gives impatience after that DSL. FOCUS is shut: the
   lock venoms go in now. `inc_imp` (trigger `runie_dom/019`) says impatience is on its way and puts curare, then
   kalmia forward. It ends with the hit or after 5 s (until 2026-12-02 its timer wrote another name and it never ended).
4. The route stays slow on purpose: "We don't want to over do it on the mana pressure" (classlead 268, rejected).

**Against a DWC Runewarden:** cure a damaged head first, and sip mana above 40%.
Open: the drain in numbers, and the lines of KENA (no log holds one). An AB RUNELORE KENA taken in the game
would confirm the 40: the record that we hold (`kb/raw/abadmin/runelore_kena_1134.txt`) has only the ground rune.

### Two Handed PvP: the runeblade and the kill paths (PLAYER, the user 2026-10-28)

This replaces a first draft built from the ability text alone (core hugalaz with tiwaz/sowulu/inguz
on the bastard, and core nairat with fehu/sowulu/sleizak on the hammer). The user corrected it:

```yaml
runeblade_2h:
  core: hugalaz            # damage is needed
  configuration: [sowulu, isaz, sleizak]
  not_for_2h:
    tiwaz: "too slow on balance for 2H"
    inguz: "needs paralysis, and 2H has no way to stick curare (it does not relapse for 2H);
            a DWC / Sword and Board rune"
class_identity: |
  HEALTH PRESSURE. High damage, slow attacks: stack fractures and use DEVASTATE.
  The victim's dilemma: SIP health, or APPLY health to cure the fractures on their limbs.
fracture_relapses:
  torn_tendons:    clumsiness   (HEW / PULVERISE legs)
  wrist_fractures: lethargy     (HEW / PULVERISE arms) -- also attunes SLEIZAK
  skull_fractures: nausea       (OVERHAND)
  cracked_ribs:    sensitivity  (UNDERHAND)
battlefury_focus:          # costs battlefury balance, not balance
  delivery: |             # since 2026-12-07; until then a separate BATTLEFURY FOCUS <f> applied to the NEXT attack
    SPEED or PRECISION is the LAST word of a weaponmastery attack: "overhand <t> speed",
    "slaughter <t> speed". Source: the game, 2026-12-07: "Battlefury speed/precision can now be added inline at the end of a weaponmastery attack (OVERHAND MAKARIOS CURARE SPEED)" (kb/raw/announcements/battlefury_inline_2026-12-07.txt).
    Classlead #209 (the decision behind it): "If the warrior is off battlefury balance, the battlefury
    focus effect is ignored" -- so the hit still goes. UNVERIFIED live: the word order after a limb
    (HEW/PULVERISE), the battlefury cost of the inline form, and whether the focus line of trigger 695
    still prints. We send it inline only on attacks with no limb word (overhand, underhand, carve,
    splinter, slaughter); HEW and PULVERISE still get a separate BATTLEFURY FOCUS first until
    docs/live-checks.md row 13 is confirmed live.
  speed:     "MORE limb damage, 1 fracture (and the attack recovers faster, per AB)"
  precision: "LESS limb damage, 2 fractures"
  choose: |            # ASSUMED -- derived from the two lines above, not stated by the user
    SPEED pushes a limb toward a break (the 100% leg for upset, the head break).
    PRECISION stacks fractures (6 torn tendons for DEVASTATE, 5 skull fractures for OVERWHELM).
kill_paths:
  main_impale_disembowel: |
    6 torn tendons -> DEVASTATE LEGS -> a level-3 restoration break (three restoration applications to cure) -> BATTLEFURY UPSET (prone)
    -> IMPALE -> DISEMBOWEL.
  overwhelm_brain: |
    A TWO-LIMB setup, leg + head. Get prone one of two ways:
      a) 6 torn tendons -> DEVASTATE -> level-3 restoration break -> BATTLEFURY UPSET, or
      b) break the leg (100% limb damage) -> BATTLEFURY UPSET.
    Then break the head (prep it first if it is not prepped). OVERWHELM at 5 skull fractures,
    then BRAIN.
```

**`remweap`** (`gear_system/003_Runeblade_Empower.lua`, alias `149_Empower_Weapons`, vNEXT):
`remweap` runs the job, `remweap list` probes and reports, and `remweap stop` ends it.
It reads WEAPONLIST through `ataxia.weaponDetect.list` (023). It keeps flail, morningstar,
scimitar, longsword, battleaxe, warhammer and bastard. Before planning, `ii armour` selects
exactly one ID from the `You are wearing:` block. No worn row, multiple worn rows or an
unfinished listing skips armour with a reason. It never selects a carried armour row.

The job probes each weapon with `probe <id>` and `wp <id>`. The worn armour gets `probe <id>`;
its `It will reset to you.` line arms the ending prompt. Armour does not need the weapon-only
WP header. Each bare weapon gets LAGUL, LAGUA, LAGUZ, EMPOWER and a verify probe plus WP.
Bare armour gets `sketch gebo on <id>`, `sketch gebu on <id>`, `empower <id>` and a verify
probe. Already empowered armour skips its sketches and EMPOWER. The shield still gets
GEBU then GEBO. All weapon and armour commands use full IDs. List mode and the end report
include the armour row. The job pauses through `ataxiaToggle("off")` for the work, unpauses
only if it paused, and refuses a run while the basher is on. Runtime state is on
`ataxiaTemp.runeblade`; the existing alias entry points remain `ataxia.runeblade.start/list/stop`.

The plan warns: "Empowering armour will render it usable only by he who empowered it".
That is the game's wording in `kb/raw/abadmin/runelore_runicarmour_1165.txt:9`. The record
requires GEBO and GEBU (lines 7-8), gives one hundred months (lines 10-11), and states a base
10.00 seconds of equilibrium and 2000 mana (lines 20-21). The weapon record has the same
base cost (`kb/raw/abadmin/runelore_runeblades_1166.txt:30-31`).

**The WEAPONLIST Months column is item DECAY, not empowerment** (user, 2026-10-28: every row
read `n/a`, an empowered battleaxe included). Empowered means the probe's months line or an
`Empowered` effects line. A bare weapon's PROBE has no effects line (CONFIRMED live 2026-10-29);
it ends with `It will reset to you.` The WP answer's first line arms the weapon's ending prompt.
If WP answered but no prompt came, the probe timeout uses that answer. For armour, the reset
line gives the same fallback. A probe with no terminal answer stops the job.

**Completion fix, vNEXT.** Only the early phrase
`^As the flames fade, you slowly rise to your feet` ends EMPOWER and starts verification.
`When you feel that your concentration is perfect and complete` only notes the step. The job
sends nothing between EMPOWER and its end line or timeout. An EMPOWER timeout now verifies
and continues to the next item. If that probe finds empowerment, the status includes
`no end line seen`; if not, it says `FAILED (no empowerment after EMPOWER)`. The timeout is
client configuration, not a measured channel duration (`003_Runeblade_Empower.lua`,
`R.config.empowerTimeout`). Other unanswered work still stops, except II ARMOUR which skips
armour. The missing-ink refusal is UNVERIFIED; no such line is in these captures.

**INFERRED cause, maintainer's diagnosis dated 2026-12-10.** The old concentration callback
may have sent PROBE plus WP during the channel and interrupted flail343168. The task reports
that this was about 5 s early (`.tmp/rw/fix_rw.md`, CAUSE); the concentration line itself has
no capture. The screen's flail408566 completed, but the old job missed the flames line and
stopped. The follow-up probes below distinguish the completed flail from the runed but
unempowered flail. They do not prove what interrupted flail343168.

Captured lines from the earlier weapon checks:

```text
probe:   This weapon has 100 months of runic empowerment left.
         It will reset to you.
wp:      It is a one-handed weapon.
         Damage: 174  To-hit: 172  Speed: 162
         <desc> has no venoms or magical effects on it.
         <desc> has the following venoms or magical effects on it:
         Empowered
sketch:  You begin sketching a lagul rune on a Logosian battleaxe.
         With a flourish, you finish sketching a lagul rune.
         There is no need to duplicate runes.
```

**CONFIRMED live 2026-12-10.** The maintainer supplied this screen and these Mudlet probe
answers in `.tmp/rw/fix_rw.md`. This records that evidence; it is not a new live run of vNEXT.

```text
With a flourish, you finish sketching a laguz rune.
Using a Braincrusher flail, you lightly inscribe a circle upon the ground around where you stand, turning slowly as you do so. Hands firmly clasped one over the other on the hilt, you raise the weapon high above the centre of the circle, fixing your gaze and your concentration on the runes sketched upon it.
Equilibrium used: 8.50s. (09:41:32)
As the flames fade, you slowly rise to your feet and see your runeblade aglow, its empowerment complete. (09:41:37)

probe flail408566:
This weapon has 100 months of runic empowerment left.

probe flail343168 (quoted lines; other description omitted):
It has the following mystical runes sketched upon it:
It will reset to you.
[No months line; runes were present but empowerment was not.]

probe armour (quoted lines; description and paragon list omitted):
This armour has 3 embrasures.
It will reset to you.
[No runes or empowerment line.]

ii armour:
You are wearing:
   fullplate440047     a shimmering suit of full plate armour
1 items were shown.
```

**UNVERIFIED live:** armour's EMPOWER end wording and its empowered-probe months wording.
The shared pattern accepts `^This (\w+) has (\d+) months? of runic empowerment left\.`;
`This armour has ...` is a synthetic test fixture, not a captured result. The task's screen,
follow-up probes and the Runicarmour ABADMIN record above were checked; none supplies either
armour line. The concentration phrase is also uncaptured and cannot prove completion.
The full `remweap` live check is tracked in `docs/live-checks.md` under vNEXT.

## Two Handed offence -- `rw2h` (v4.7.465)

`rw_2h/001_RW_2H_Logic.lua`, dispatched by the attack alias (152) for a Runewarden whose
`ataxia.vitals.knight` is "Two Handed". Built from the user's model above (PLAYER). Modes:
`rw2h impale` (default) / `rw2h overwhelm`, and `rw2h tendons|break` for how overwhelm gets prone.

**Every round is PERCEIVE -> decide -> attack.** `battlefury perceive <t>` goes out alone; the
header line ("Narrowing your gaze upon X, you take stock of ...") CLEARS the fracture counts and the
parry, because a type with no stacks prints no line; triggers 145 (fractures, chained under the
INFERNAL header 144) and 148 (parry) fill them in; the prompt after it decides. No answer in 1 s ->
decide on the last known state, with an echo.

Decision order: DISEMBOWEL while impaled -> BISECT at <= 20% (no shield; the reading must be of THIS target
and at most `bisectMaxAge` 8 s old, `rw2h.healthKnown`, since 2026-12-08) -> raze (CARVE with the
bastard, SPLINTER in overwhelm mode, both with SPEED inline: `carve <t> speed`) -> the mode.

- impale (all bastard): prone -> IMPALE; 6 tendons -> `devastate <t> legs;battlefury upset <t>`; a
  broken leg -> UPSET (that round's hit has no focus: upset spent battlefury balance); else stack.
- overwhelm (all warhammer): prone + primed -> BRAIN; prone + 5 skull -> `battlefury overwhelm`;
  prone -> break the head, then stack skull fractures; not prone -> tendons route or break route.
- **stack** = head while unparried and below `headMin` (2), one cracked rib, one wrist fracture,
  then the legs; a parried limb is skipped. **Focus (the user's rule): SPEED until the target
  SIPS** -- a sip means they are under the health they want and put health OVER fracture cures --
  then **PRECISION** to stack and keep the fractures up; when they switch to APPLYING health
  (curing fractures), SPEED again until the next sip. The latest event decides: trigger 394 (any
  drink -> `rw2h.onTargetSipped`) and trigger 153 (apply -> `rw2h.onTargetApplied`). The drink
  line does not name the elixir, so a mana sip also counts. A new target starts on SPEED.
- **break** = `rw2h.breakFocus(limb, weapon)`: PRECISION if the recorded precision hit still
  breaks the limb, else SPEED. `limb/004` feeds `rw2h.recordHit` with every PERCEIVE'd hit, keyed
  by the weapon we wielded and the focus the game confirmed (`ataxiaTemp.thfocus`, trigger 695).
- Venoms (bastard only): the first of euphorbia, kalmia, xentio, prefarar, gecko (needs asthma)
  the target lacks -- the Infernal 2H list without curare. A default, not a user decision.
- `empower priority set sowulu isaz sleizak` on each weapon change; ENGAGE on the first attack
  (attunes isaz). **An isaz stop ends the engage** (v4.7.560, every class that reads `engaged`): the line "As X turns away
  from you, you draw upon the power of isaz" clears the flag when X is our target (trigger 193), so the next round sends
  ENGAGE again. Proof: in Dominius's log their own system prints ENGAGE BROKEN on it
  (`kb/raw/logs/2026-10-11_runewarden-snb-vs-shikudo_defender.txt`:1683). The developers may let some stops keep it
  (classlead #99: "We'll discuss if there are contexts in which isaz engage shouldn't clear upon firing").
- `q<limb>` / `a<limb>` = `rw2h.manual` (bastard / warhammer, precision). Until v4.7.465 they
  called `runietwohandlogic()`, `wieldingweapons()`, `bastardweapon()` and `hammerweapon()`, which
  were never defined: every press errored before sending. The stub `twohandedrunie()` (027) was
  removed; nothing called it.

**One wrist fracture is for LETHARGY** (user, 2026-10-28): it slows the victim's balance, and it
also attunes SLEIZAK. Torn tendons give the clumsiness.

**Focus is inline for limb-less attacks** (2026-12-07): `focus()` records the choice and `attack()` writes it as
the last word of OVERHAND, UNDERHAND, CARVE and SPLINTER, after the venom: `wipe <id>;envenom <id> with euphorbia;overhand Bob speed`,
`carve Bob speed`. HEW and PULVERISE keep the old order, `battlefury focus precision;wipe ...;hew Bob left leg`, because
a focus word after the limb (`HEW <target> <LEFT|RIGHT ARM|LEG>`) is not captured, and the PRECISION fracture
count (triggers 574-577, increase_fracture_count/001, `rw2h.recordHit`) reads `ataxiaTemp.thfocus` from trigger 695,
whose lines are not yet seen with the inline form (`docs/live-checks.md` row 13). UPSET and OVERWHELM stay
their own BATTLEFURY commands (they are not a focus). Source: the game, 2026-12-07: "Battlefury speed/precision can now be added inline at the end of a weaponmastery attack (OVERHAND MAKARIOS CURARE SPEED)" (`kb/raw/announcements/battlefury_inline_2026-12-07.txt`).

**Open:** battlefury balance is not tracked. Classlead #209 says a focus off battlefury balance is
ignored and the hit still goes; not yet seen live. Trigger 695 still learns the focus from the game's
focus line; whether the inline form prints that line is not captured.

## Two Handed group round -- `sr` (2026-12-08)

**Why it did not exist.** The maintainer asked on 2026-12-08: "Why dont we have a runewarden two handed group
combat set up?" The group key `sr` (`154_Group_(All_Classes).lua`) got its Runewarden branch for Dual Blunt only
(`dwbRunie` group mode, commit 2755945d, 2026-03-02). The 2H offence came eight months later (v4.7.465,
2026-10-28, commit 9f685953) and was put on `zz` only; nobody added it to `sr`. The one Runewarden group script, `dwc/003_Runewarden_Group_Lock.lua` (2026-02-12), is a
Dual Cutting venom lock that no alias has ever called.

**How it is played.** `sr` runs `rw2h.dispatch("group")`; `zz` runs `rw2h.dispatch("solo")`. A replay (the perceive
answer, the rebound hold) keeps the press that started the round; a press is written only past the holds that drop it,
so a refused `zz` during `sr`'s perceive wait does not turn that round solo (or the reverse). The q/a manual keys never
take the group raze. The solo mode (`rw2h impale|overwhelm`) keeps its order; two rules reach `zz` too: the BISECT
freshness (`rw2h.healthKnown`) and the switch during a perceive. Same PERCEIVE -> decide -> attack round, same delivery, same runeblade and venoms as solo. The target is
the group's: a leader's call runs `t NAME` (`party_targetting/002`), which resets `engaged`, the falcon
(`order falcon passive`, `016_Targeting_Functions`) and the queued round. A switch while the perceive waits drops the
wait and perceives the new target at once.

```yaml
order:                       # rw2h.decideGroup, after decideShared (disembowel, bisect, raze: CARVE, the bastard also in overwhelm mode)
  1: "prone (by anyone)        -> IMPALE (pins the target; DISEMBOWEL next round)"
  2: "6 torn tendons          -> DEVASTATE LEGS + BATTLEFURY UPSET (a stack the solo round left)"
  3: "a broken leg            -> BATTLEFURY UPSET + a hit with no focus: head, else torso, else the other leg"
  4: "skull fractures < 1     -> OVERHAND <t> SPEED   (sips recover slower under everybody's damage)"
  5: "cracked ribs < 1        -> UNDERHAND <t> SPEED  (elixirs heal less)"
  6: "else                    -> HEW the unparried leg until it breaks, SPEED (PRECISION only if a recorded precision hit still breaks it)"
focus: "SPEED; no PRECISION on a sip: in a group the target sips all the time"
falcon: "FALCON SLAY <t>, LAST in the round and after ENGAGE; stamped on the game's answer (trigger 301 -> falconattack); unanswered, again after 10 s; a new target clears the wait; a round without it writes a decision-log skip with the reason"
party_calls: "our UPSET -> 'pt <t>: prone' (trigger 602); our IMPALE -> 'pt <t>: impaled' (trigger 552, for any class whose impale shows the line); both need partyrelay"
config: "rw2h.config.groupHeadMin (1), groupRibsMin (1), groupFalcon (true), bisectMaxAge (8)"
not_built:
  overwhelm_in_group: "warhammer, 5 skull fractures: too slow for a target that the leader switches; no BISECT/IMPALE/venoms"
  venom_lock: "2H hits once per round and cannot stick curare (PLAYER, 2026-10-28)"
  safeguard_retaliate: "SAFEGUARD <ally> (35 rage) and DEFEND <ally> need the player to pick the ally; their lines are not captured"
  ground_runes: "a sketch costs seconds of balance"
  paralysis_impale: "classlead #327 keeps IMPALE on a paralysed target; not tested by us"
```

**Design (2026-12-08).** Gemini made the first design (`docs/outside-models.md`); each claim was read at its source.
Taken from it: the cracked rib (elixirs heal less), SPEED with no sip toggle, the stale BISECT (the stamp survives a target
change, as `mage/004` `targetHPKnown` says), the switch during a perceive, the impale party call, and the list of what not
to build. Not taken: no PERCEIVE before the round (the maintainer's model is PERCEIVE every round, and the fracture counts
and the parry come from its answer); legs only when head and torso are parried (a prone of our own is what turns the
group's damage into IMPALE and DISEMBOWEL); the round as one server alias (`ataxia_roundDeliver` is Monk only and off by
default; the solo 2H round has the same `;` delivery); a 0.4 s press debounce (`queue addclearfull` replaces the round);
resetting `engaged` and the queued round on a switch (`t NAME` and `switchTarget` already do).

**Falcon.** FALCON SLAY sets the bird on the target and it keeps attacking (an enemy falcon "dives at Tabethys" three
times in `kb/raw/logs/2026-10-27_shikudo-group-mhaldor.txt`). The game's answer: "Through the bond with your falcon, you
ask it to attack X." (trigger 301 -> `falconattack`; that this row answers FALCON SLAY is our reading of the trigger, not
a capture). Its cost is not captured, so it goes last, after ENGAGE (2.50 s of equilibrium, `kb/classes/abadmin.json`).
`switchTarget` clears `falconattack` and sends ORDER FALCON PASSIVE on every switch, also the same name typed twice, so the
next group round sends a new SLAY (at most every 10 s while the game does not answer).

**Trigger 602 has one pattern** (2026-12-08). A second one, "tangle a (.+) with", took every line the first takes. Mudlet
runs a trigger's script for each pattern that matches (our reading of its source; not seen in a log), so the prone call
could go out twice. Gemini also asked to cut the pattern before "sending": not done, the trap sheet keeps a working
whole-line pattern (the game sends whole lines since `CONFIG SCREENWIDTH 0`, v4.7.441).

**Trigger 602 is always on** (2026-12-08, deep review). It sat in "Affs Post Queue - Gated", which is off until
"[System]: Running queued ... command" (`misc_scripts/001_Queue_Scanning.lua` turns it on) and off at the next prompt.
`sr` sends `queue addclearfull free <combatQueue>...;battlefury upset`: Mudlet splits the `;` chain, so only the first
command is queued and UPSET goes raw; its line can come after a prompt, with that folder off. The line ("you expertly
tangle") is ours alone, so 602 now sits in "Classes Other" (Add Afflictions), beside the impale (552), whose every
ancestor is on. `test_rw2h_group.lua` reads `_groups.yaml` and fails when 602 or 552 sits under a switched-off folder.

**Not seen live:** none of the group round has run in a fight. What a fight must show goes to `docs/live-checks.md`.

---

> Moved verbatim from `CLAUDE.md` on 2026-11-13 (`docs/adrs/002-knowledge-delivery-tiers.md`). Until then every session loaded this text. It is not yet reconciled with the other documents of this subject: where they disagree, check the code or the game source, then correct the wrong one.

## Runewarden Two Handed Combat System

`rw2h` (v4.7.465): BATTLEFURY PERCEIVE every round, decide after its answer (the header clears the
fracture counts and the parry, because absent types print no line). Fracture stacking head (unparried) >
one cracked rib > one wrist fracture > legs; focus SPEED until the target sips, PRECISION after, SPEED
again when they apply health (triggers 394/153). Kill paths `rw2h impale` (6 tendons -> devastate +
upset -> impale -> disembowel) and `rw2h overwhelm` (break the head, overwhelm at 5 skull, brain).
Runeblades are empowered by `remweap` (`gear_system/003`, WEAPONLIST -> probe -> sketch -> EMPOWER).

**Pitfall:** the old 2H aliases called five globals that NOTHING defines and errored on every press.
`check_orphans` could not see that shape until check 1c (2026-11-08).

**Key file:** `rw_2h/001_RW_2H_Logic.lua`. **Namespace:** `rw2h`. **Class docs:** `.claude/classes/runewarden.md`
(sections "Runeblades" and "Two Handed offence").

---

## Group round (`sr`)

**Status: installed on `sr`.** Entry: `rwdwcGroup_dispatch()` in
`src_new/scripts/levi_ataxia/levi/levi_scripts/dwc_runie/007_Runewarden_Dual_Cutting_Group.lua:135`.
The Runewarden Dual Cutting branch is in
`src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua:154-162`.
It records the route `rwdwcGroup_dispatch`, calls the dispatcher when loaded, and otherwise reports
the missing script through `ataxia_pvpRefuse` and `ataxiaEcho` (`:155-161`).

**Design: damage with group-support afflictions.** Use untargeted DSL and strip defences with RSL.
DSL's optional limb and inline venoms are in `kb/raw/abadmin/weaponmastery_duality_523.txt:5` and
`kb/classes/runewarden.md:27`; the machine copy is `kb/classes/abilities.json` under Weaponmastery,
Duality. Our queued DSL with inline kalmia and curare is captured in
`kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:2043`. Both weapon coatings and hits appear at
`:2044-2052`; the game reports resistance to paralysis at `:2053`.
Our shield RSL is captured at `:9386`, with the shield raze at
`kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:9391`, the jab at `:9395`, and paralysis at `:9398`.
These support a damage route; they do not prove an optimal damage rotation.

The core venom pairs help group curing pressure. They do not justify promising a finished lock:
focus and class cures remain separate channels (`kb/afflictions/README.md:76`, `:79`, `:89`).
The solo head route needs limb preparation (`src_new/scripts/levi_ataxia/levi/levi_scripts/dwc_runie/004_Head_Prep.lua:274`).
This group route needs no limb counts, so it neither copies the limb logic nor changes its state.
It also avoids the solo health-only bisect pick (`004_Head_Prep.lua:191`), which lacks a target/time check there.
This is a deliberate small damage route, not a claim that support venoms alone kill every target.

**Rungs, first match wins.** All source locations below are in
`src_new/scripts/levi_ataxia/levi/levi_scripts/dwc_runie/007_Runewarden_Dual_Cutting_Group.lua`.

| Order | Choice and reason | Source |
|---|---|---|
| 1 | Shield: `rsl <target> <venom>`. The shield flag wins the code's rung label when both flags are set. The command does not choose which defence the game strips. | `007_Runewarden_Dual_Cutting_Group.lua:114`, `:118`, `:120` |
| 2 | Rebounding: `rsl <target> <venom>`. Strip the aura instead of sending DSL into it. | `007_Runewarden_Dual_Cutting_Group.lua:115`, `:118`, `:120` |
| 3 | Otherwise: `dsl <target> <v1> <v2>`. Damage with the existing core-support pairs. | `007_Runewarden_Dual_Cutting_Group.lua:125` |

Each round wields the configured weapon pair and wipes each weapon before its attack (`:103`).
The weapon lookup is the existing `ataxia.getWeapon`, defined in
`src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/022_User_Config.lua:64`.
Every queued command is a separate send: first `queue addclearfull free`, then `queue add free` (`:193-195`).
There are no assessment, engage, falcon or rune riders in this route (`:104`, `:120`, `:129`).

**Reuse and support order.** `runeGroupLock.hasAff` delegates to `haveAffV3` when V3 is enabled
(`src_new/scripts/levi_ataxia/levi/levi_scripts/dwc/003_Runewarden_Group_Lock.lua:123`).
Its `selectVenoms` (`:205`) chooses curare/kalmia when asthma is missing, slike/gecko when slickness
or anorexia is missing, then curare/kalmia when paralysis is missing. Its `selectRSLVenom` (`:233`)
chooses kalmia, gecko, slike or curare in that order. The new round calls those selectors (`007:117`, `:126`).
Once the core is covered it reinforces curare/kalmia, or kalmia for RSL (`007:107`, `:117`, `:126`).
`hasLocked` is only used as a core-affliction predicate, not proof of a lock (`007:106`).

**Guard contract.** Class and Dual Cutting spec, target, aeon, balance and equilibrium, target presence,
rebound hold, prone-shield hold, then `combatQueue()` (`007:135`). Deliverance or a target change after
that call holds the round (`007:162`). Paralysis then sends any raw combatQueue prefix, with its trailing
separator removed, and holds before venom selection, tracking changes or queue entries (`007:167-172`).
Duality, Razeslash and Envenom each state `Useable paralysed: No`
(`kb/raw/abadmin/weaponmastery_duality_523.txt:19`, `weaponmastery_razeslash_534.txt:15`,
`weaponmastery_envenom_539.txt:15`, all in that directory).
Each hold logs and echoes its reason (`007:57`). Missing helpers and a separator in a generated command
also hold before sends (`007:173`, `:180`). The decision record keeps combatQueue's choice as a TAKEN
note (`007:83`). Its raw prefix goes before the queue (`007:189-191`).
No new saved combat state, cooldown or timing estimate is introduced.

**Hit tracking.** The round replaces `envenomList` and `envenomListTwo` after the holds (`007:192`).
DSL supplies both lists; RSL supplies the first only (`007:123`, `:130`). The existing slash trigger
increments the hit count before reading the first list
(`src_new/triggers/levi_ataxia/for_levi/leviticus/double_slash/008_Slash_nolimb.lua:47`, `:57`).
The existing shield and rebound strip triggers do not increment it (`228_Shield_Down_1.lua:42`,
`227_Reb_Down.lua:42`, in that same `leviticus` directory). This establishes the code contract.
The first-person shield RSL sequence is captured (`kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:9386-9398`).
This round's live list consumption remains UNVERIFIED; the capture predates this dispatcher.

**Game evidence and live checks.** The AB records are captured game text, not proof that the stated
behaviour occurs under this round. The rows separate captured behaviour from UNVERIFIED checks of this round.
Search scope: `kb/classes/runewarden.md`, Weaponmastery in `kb/classes/abilities.json`, the cited raw
AB records, and DSL/RSL/raze/slash matches in `kb/raw/logs/`. The defender's log confirms shield and
rebounding removal separately (`2026-11-01_elmer_shikudo-vs-runewarden_win_2N1HTSWZ.txt:1297`, `:893`).
Our log also captures a stacked defence: rebounding is razed at
`kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:8856`, then the follow-up attack rebounds off the shield at
`kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:8863`. RSL does not remove both defences in that capture.

| ID | Captured fact and remaining check | Evidence and live check |
|---|---|---|
| U1 | DSL with inline venoms and both weapon hits is captured. This round's configured wield and tracker order remain UNVERIFIED. | `kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:2043-2053` shows coatings, swing and jab; `:2656-2668` shows gecko/curare and paralysis. Capture this dispatcher with configured weapon IDs and compare list consumption with the game lines. |
| U2 | First-person shield RSL, raze, jab and paralysis are captured. This round's first-list consumption remains UNVERIFIED live. | `kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:9386-9398`. Replay this dispatcher live and inspect its tracker update. |
| U3 | Stacked rebounding plus shield is captured: the raze removes rebounding and the follow-up attack hits the shield. Accurate flags on this round's next press remain UNVERIFIED. | `kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:8856-8863`. Inspect both flags and the next press; do not presume both defences fall. |
| U4 | Curare causing paralysis is captured for DSL and RSL. Delivery by this dispatcher remains UNVERIFIED live. | `kb/raw/abadmin/venom_curare_1285.txt:8`; game paralysis lines in `kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:2668` and `:9398`. Capture this round's command and successful hit. |
| U5 | Kalmia delivered by this DSL/RSL applies asthma: UNVERIFIED live. | `kb/raw/abadmin/venom_kalmia_1282.txt:8`; `2026-10-27_135412_Tabethys.log:2044` captures the coating, but `:2050` is a client tracker annotation, not a game affliction line. Capture the command, successful hit and defender's asthma gain. |
| U6 | Slike delivered by this DSL/RSL applies anorexia: UNVERIFIED live. | `kb/raw/abadmin/venom_slike_1296.txt:8`; capture the command, successful hit and defender's anorexia gain. |
| U7 | Gecko delivered by this DSL/RSL applies slickness: UNVERIFIED live. | `kb/raw/abadmin/venom_gecko_1305.txt:8`; `2026-10-27_135412_Tabethys.log:2657` captures the coating, but `:2663` is a client tracker annotation. Code mapping: `src_new/scripts/levi_ataxia/levi/ataxia/ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua:212`. Capture the command, successful hit and defender's slickness gain. |

**Tests and limits.** The integration record for commit `8217b175` says the tests ran;
the confirmed review also records that correction (`.tmp/w3/gem_rwdwc.md:14`).
`src_new/tests/test_rwdwc_group.lua:68` loads the real alias, checks its route and missing-script refusal,
and uses the `read` helper at `:12`. Guards and paralysis are covered at `:99` and `:146`;
`:177` covers the rungs, V3 and selector reuse; `:225` covers queue entries, decision records and slash tracking.
The dossier regression at `:289` checks integration wording, capture citations and the send-loop citation.
Globals are restored at `:310-312`, including the optional alias hooks and dispatcher.
The paralysis and dossier tests were added before these fixes. They would fail against the old code and
documentation. The alias tests protect an already installed branch; this checkout had no pasted alias test
to replace. Removing its route or refusal would fail those checks.
This revision's baseline and final Lua checks could not execute because `C:/Python314/python.exe` lacks
`lupa.lua51` (`tools/run_lua_tests.py:23-26`, `:42-47`). No runtime pass or observed failing baseline is claimed
for this revision. Commands attempted:

```text
C:/Python314/python.exe -B tools/run_lua_tests.py src_new/tests/test_rwdwc_group.lua
C:/Python314/python.exe -B tools/run_lua_tests.py
```

**Review.** MEDIUM, inherited and avoided: `dwc/003_Runewarden_Group_Lock.lua:153` returns a curse
name as a venom, which the slash tracker's `venom_to_aff` cannot map. With all core afflictions present, no voyria and an Alchemist target, a
`getLockingAffliction` result of `stupid` reaches `selectVenoms` at `:221` as `voyria stupid`.
The definition in `src_new/scripts/_groups.yaml:322` establishes that input. `venom_to_aff` has `aconite`
and `stupidity`, but no `stupid` (`ataxia/ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua:212`), so
the slash trigger skips the affliction gain (`double_slash/008_Slash_nolimb.lua:129`). The new round avoids
this tail (`007:126`). No additional defect found in the static check of the new guard, queue and selector paths.
That static review does not establish the remaining live checks in U1-U7.

**Better follow-up.** Repair the shared selector's curse-to-venom conversion and its lock claims,
then test every class-specific tail. Cost: edits outside this packet's file list and a broader selector
test matrix. Undo: revert that separate helper change; this damage round's core-only selection remains usable.
