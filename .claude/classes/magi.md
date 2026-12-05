# Magi

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction | Damage (Hybrid)
- **Difficulty**: Hard
- **Lock Affliction**: Haemophilia (prevents clotting, disrupts cure system)
- **Offense System**: `magi.offense` namespace (`004_Magi_Offense.lua`)
- **Dispatch**: `zz` (salve), `xx` (fire), `vv` (water: Pharaus's glaciate route since v4.7.616), `cc` (lock) and `sr` (group) each set a mode and call `magi.offense.dispatch()`; `mm <mode>` sets the mode without attacking
- **Players' practice**: Tabethys's core rotation (opener, mudslide, focus lock, water finisher) is curated in its own section below. Since v4.7.421 the `ww` key runs it (mode `waterroute`; see "The water route (ww, v4.7.421)"). Pharaus's fire, glaciate and lock routes run `xx`, `vv` and `cc` since v4.7.616 ("Pharaus's routes").

**Confidence tags** on text corrected or added on 2026-10-12: **WIKI** = `kb/raw/wiki/*.wiki` (in-game `AB` wins where they differ); **CONFIRMED** = the game's own record (`AFFLICTION SHOW` in `kb/raw/live/affliction_show/`, HELP in `kb/raw/help/`) or a logged line; **PLAYER** = Tabethys (`kb/raw/players/magi-tabethys-2026-10-12.txt`) or Pharaus (`kb/raw/players/magi-pharaus-*-2026-12-04.txt`); **UNVERIFIED** = nothing in `kb/` backs it yet. Untagged rows in the older reference tables were not re-checked, and not all of them come from the wiki: on 2026-10-12 the Firelash, Shalestorm, Stormhammer, Magmasphere, Scintilla and Horripilation rows were found to give figures or effects that `kb/raw/wiki` does not (corrected below). Treat any other untagged row as UNVERIFIED.

## Skills

### Elementalism
Elemental magic channelling fire, water, air, and earth. Core offensive skill. Requires opening channels to elemental planes (200 mana each, willpower maintenance cost). Channels can be attacked — protect with Fortification or Binding.

### Crystalism
Vibrational crystal magic using refined crystal shapes embedded in rooms. Provides room control, afflictions, and utility. Requires a Master Crystal (in House/City hall) to refine shapes. Vibrations persist in rooms for a lifetime, or until dampened or destroyed; the silver tuning fork (`tuning`, which we own) doubles that lifetime (docs/artefacts-reference.md:350). Every equilibrium cost in this file is the BASE: ours is x0.85 with the Aldar Diadem (`kb/mechanics/balance-and-queueing.md`, "Our speed factors"; v4.7.494).

### Artificing
Staff creation and crystal enhancement. The Magi staff is the primary combat weapon — holds up to 4 crystals that modify staffcast behavior. Also includes elemental summoning treaties.

---

## Resonance System

The core combat mechanic. **Certain** Elementalism spells (not all) build resonance with the planes they channel: none, minor, moderate, major (our code counts 0-3). The wiki files ten of them under "Resonant Spells" (Gust, Firelash, Freeze, Geyser, Dehydrate, Fulminate, Bombard, Mudslide, Magma, Transfix; Elementalism.wiki:269) and says the resonant spells "are listed under AB ELEMENTALISM" (:62). AB ELEMENTALISM has not been captured and nothing in `kb/` gives the step, so the step is not CONFIRMED. Tabethys's log of a kill (`kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt`) supports **one level per channelled plane per cast** for earth, fire and water (PLAYER: read from their system's echoes of lines it gags; air, the starting levels and any fade are not shown). As a plane grows into a level, "the last target of the spell you cast to cause that increase" suffers that level's effect (WIKI :62): the effect lands on whoever the raising spell hit, which need not be `target`. EMANATION needs major resonance with one plane and clears that plane (WIKI :242). ERODE lowers all resonance a level when it strips a defence, unless MAINTAIN is given (WIKI :74), and SHALESTORM drains earth (WIKI :194).

Two limits, both WIKI (:62): resonance "is fleeting and will fade over time", and it is "only generated if your spell is targeted against an adventurer who is directly within your location when it resolves", so there is none in PvE and none from a ranged firelash. `RESONANCE VERBOSITY <NONE|LOW|HIGH>` (default low) sets which resonance messages you see. Our resonance triggers (`general/022`) read those lines, so NONE would blind them; which lines each setting shows is UNVERIFIED.

**How fast it fades (our logs, 2026-12-01 and 2026-12-02): each plane loses ONE level 8.4 to 8.7 s after the last cast that drew on it** (47 fades; a cast at a capped plane restarts the clock too; a shalestorm on its way can hold earth longer, 12.4 and 14.6 s). The planes have separate clocks. So four rounds of 1.8 to 1.9 s fit, and one late round loses the first one's level.

### Resonance Levels & Passive Effects
```yaml
# WIKI (Elementalism.wiki:62). Each effect lands as the plane GROWS into that level.
# "ablaze" and "burning" are one affliction (CONFIRMED: AFFLICTION SHOW ablaze answers "Burning").
air:
  1 (minor): "asthma"
  2 (moderate): "sensitivity"
  3 (major): "healthleech"
  emanation: "paralysis + dizziness + a short stun; asthma instead of dizziness if already dizzy"

earth:
  1 (minor): "breaks a random limb (always an unbroken one)"
  2 (moderate): "a short stun + paralysis"
  3 (major): "cracked ribs (the base affliction only; never adds to the count)"
  emanation: "calcified torso; slain outright if the target has serious internal trauma"

fire:
  1 (minor): "strips temperance and stops it being raised again"
  2 (moderate): "scalded; if already scalded, ablaze + damage"
  3 (major): "blistered; if already blistered, a stack of ablaze"
  emanation: "two stacks of ablaze"

water:
  1 (minor): "frostbite; if already frostbitten, damage"
  2 (moderate): "stuttering + cold damage"
  3 (major): "anorexia"
  emanation: "a level of freeze (or the insulation defence stripped) + disrupted + stuttering"

# Every emanation deals damage (WIKI :242).
# What our emanation triggers record (enamation/001-004; all four fire on this user's wrap since
# v4.7.420): the afflictions above, except the air stun, the earth emanation's calcified torso
# (only 026_Calcify's own torso line records one) and, in V3, the fire emanation's second stack.
# See Trigger Architecture.
# Corrected 2026-10-12: this block had fire one level off (scalded at minor, blistered at
# moderate, "burning +2" at major), water emanation as "hypothermia setup" and earth
# emanation as calcified skull. Our trigger (general/022_Resonance_Afflictions.lua) already
# followed the wiki's fire ladder. Minor fire's temperance strip is most likely
# general/014_Temperance.lua, judged by its wording: its line is uncaptured, and ERODE, the other
# temperance stripper (WIKI :74), has its own line (magi_offense_tracking/015_Erode.lua).
```

### Resonance Budgeting
- EMANATION needs major resonance and **clears** that plane (WIKI :242): the way to spend a capped plane on purpose.
- **A cast at a capped plane is not always waste.** Pharaus casts FIRELASH at fire 3 before the conflagration on purpose: it adds a burn and holds fire 3 for the emanation after the conflagration. `xx` does it only while an efreeti ignited the target in the last 10 s (his "Have efreeti summoned"); without one it emanates fire for two burns at once (plan S, v4.7.616). Tabethys casts FULMINATE at fire 3 on purpose, for the fulminated and the asthma (minor air) it brings (PLAYER, see the rotation section); `cc` (Pharaus's MagiLock) fulminates at any fire level too. P2's meteorite is flaming only at fire 1-2. What a cast at major does to that plane (nothing, the major effect again, or only holding off the fade) is not stated anywhere in `kb/` (UNVERIFIED); our logs show that it restarts the fade clock ("How fast it fades"). The rule this page used to state ("Never waste capped resonance" — "if fire==3, emanate fire before casting more fire spells") was the old fire tree's choice (until v4.7.616), not a game rule.
- A spell builds every plane it channels (magma = earth + fire, mudslide = earth + water, dehydrate = fire + water, fulminate = air + fire, freeze = air + water; channels WIKI). Each cast raises each plane it channels by one level: Tabethys's log of a kill (2026-10-19, `kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt`) shows it from no resonance, magma then dehydrate twice (PLAYER; see "In play" below).
- ERODE without MAINTAIN drops ALL resonance a level on a successful strip (WIKI :74); our meteorite fallback sends `cast erode at <t> maintain`.

### Resonance from GMCP
`get_resonance()` (`mage/001_Resonance.lua`) fills `magi.resonance = {air, fire, earth, water}` with 0-3 on every `gmcp.Char.Vitals` and again in `dispatch()`. Since v4.7.419 it first sets all four planes to 0. Then, for each `gmcp.Char.Vitals.charstats` entry whose **lowercased** text contains `rair` / `rfire` / `rearth` / `rwater`, it reads the text between the first and second colon (`minor` / `moderate` / `major` = 1 / 2 / 3, anything else 0). When charstats is missing it returns with every plane at 0. Before v4.7.419 the match was case-sensitive, nothing reset a plane whose entry was absent, and a missing charstats threw: a capitalised key would have left every plane at 0, and a vanished entry would have kept its last level for good.
**The key format is UNVERIFIED**: no capture of charstats with resonance up exists in `kb/` or the tests, and the other charstats keys our code reads (`Stance`, `Kai`, `Rage`, ... in `update_stuff/004_ataxia_Vitals_Update.lua`) are capitalised. One captured `gmcp.Char.Vitals.charstats` with resonance up settles it (kb/CONFLICTS.md).

---

## Elementalism Spells (Complete Reference)

### Offensive Spells (Resonance-Building)

| Spell | Elements | EQ | Afflictions / Effects | Notes |
|-------|----------|----|-----------------------|-------|
| **Firelash** | Fire | eq (the wiki gives no figure) | Sets the target ablaze when cast in the room (WIKI :292); our trigger adds a burn on its line (`021_Spell_Outcomes`) | Damage from the room or an adjacent one; melts icewalls. Only the in-room cast builds resonance (WIKI :62). `xx` and `vv` cast it since v4.7.616 (Pharaus's routes); before, the offense never did. Its equilibrium is not given anywhere (ABADMIN 704: "Equilibrium"); log one to know it |
| **Freeze** | Air/Water | 3.0s (targeted; ABADMIN 710's Extra info says so, but its Cooldown line says 2.20 s: which one the game spends is open) | Strips insulation if it is up, then shivering, then frozen: one stage per cast (WIKI :304) | Damage when it lands; a heat vibration can stop it. **No limb requirement** in the wiki or from Tabethys: the "requires shivering + 1 broken limb for frozen" this row used to give was our P10 gate (`countMendingAffs() >= 1`, deleted in v4.7.616), not a game rule. Hypothermia is a separate spell |
| **Dehydrate** | Fire/Water | 2.3s | Nausea + weariness + dehydrated (45 s, lowers fire resistance, CONFIRMED). Already weary: a stack of burning. Already nauseous: a stack of freeze. Both: burning only (WIKI :328) | `015_Dehydrate.lua` follows this; until v4.7.419 it also recorded frozen on a weary target |
| **Fulminate** | Air/Fire | 2.4s | fulminated; epilepsy if already fulminated; paralysis if both (WIKI :340) | Lightning bolt; damage. **No burning** (our trigger added a burn per hit until v4.7.419) |
| **Bombard** | Air/Earth | 2.4s | clumsiness | Rock barrage. The wiki's syntax is `CAST BOMBARD <target>` with no AT; we send `cast bombard at <target>` (whether the game accepts both is UNVERIFIED) |
| **Mudslide** | Earth/Water | 2.3s | slickness + prone + damage (WIKI :364) | Knockdown; key lock spell. At earth 1 + water 2 its resonance adds a short stun + paralysis (moderate earth) and anorexia (major water): Tabethys's "par, sli, ano, prone" |
| **Magma** | Earth/Fire | 2.3s | scalded (20 s, CONFIRMED) + damage | "Can't re-magma while scalded" is UNVERIFIED (not in the wiki). Our routes cast magma only at an unscalded target (`cc` tests fire 0, as Pharaus's script does) |
| **Transfix** | Air/Fire | 3.0s | stupidity (if moderate+ resonance) | Mesmerization; removes blindness |
| **Gust** | Air | 3.0s | none (knockback) | Directional push or room clear |
| **Geyser** | Earth/Fire/Water | 3.0s | none (disruption) | Removes flying/treed targets |
| **Pebble** (new 2026-10-23) | Earth | 2.3s, 90 mana | Breaks one HEALTHY limb + damage on a hit; on a target with every limb broken it only wounds, and resonance does not grow (AB 3290, `kb/raw/ab/elementalism_pebble_2026-10-23.txt`) | `CAST PEBBLE AT <target>`, adventurers only, 1336 lessons. A direct limb break with no damaged stage before it. Which limb it picks is not stated, and no line is captured (kb/CONFLICTS.md #40). Our offense does not use it: BOMBARD grows earth as well (and air, and gives clumsiness), we have it, and it costs us the same round (1.87 s). Not the travel "enchanted pebble" |

### Higher-Order Spells

| Spell | Elements | EQ | Requirements | Effects |
|-------|----------|-----|-------------|---------|
| **Hypothermia** | Air/Water | 2.6s | Target frozen | They cannot cure frozen (CONFIRMED: "Prevents curing the freezing affliction."; cured by restoration to the body). Tabethys casts it only when glaciate would not kill |
| **Shalestorm** | Earth | 2.4s | None in the wiki; we cast it at earth ≥ 2 (`xx`, `vv` and group mode) | Pummels the target periodically: damage and a random limb break if unshielded, else it breaks the shield. Every two pummels lower earth a level, and it stops when earth is gone (WIKI :194) |
| **Firestorm** | Air/Fire | 4.0s | None | Room-wide spreading fire; no caster immunity |
| **Conflagrate** | Fire | 2.35s | Two or more ablaze stacks (WIKI :230); our gate also wants fire ≥2 | Sets conflagrated flag; periodic damage until every ablaze stack is gone |
| **Glaciate** | Air/Water | 3.0s | Target already frozen: the only requirement the wiki states (WIKI :218) | "terrible damage upon those that are already frozen": damage, not an execute; no figure or kill clause is recorded. Salve and group mode's P3 also requires hypothermia; every route of ours requires water ≥2 + air ≥2 (kb/CONFLICTS.md #31; Pharaus says the same) |
| **Emanation** | Per element | 2.4s | Major resonance with that plane | Clears that plane; effects in the Resonance block above |
| **Convergence** | All four | 2.9s | Moderate resonance in all 4, dissonance stage 4 | Marks target; bypasses shields |
| **Purity** | Water | 3.0s | Major water resonance | Removes resonance; grants affliction immunity |

### Staffcast Abilities (from Elementalism)

| Ability | Elements | EQ | Requirements | Effects |
|---------|----------|-----|-------------|---------|
| **Destroy** | Fire | 3.6s | Conflagrated + target ≤40% HP | **Instant kill**. Enhanced by ashbeast (bypasses starburst) |
| **Stormhammer** | Air/Fire | 6.0s | 1200 mana | A lightning bolt at one, two or three adventurers or denizens (WIKI :132). Picking them from the target's city is our default (`magi.storm.mode`, `005_Stormhammer_Targeting`) |
| **Holocaust** | Fire | 6.0s | 1500 mana | Delayed explosion (10-60s timer); room-wide |
| **Magmasphere** | Earth/Fire | not given | — | Explodes after the 10-60 s you choose: significant damage, and it may break the limbs of anyone in the room (WIKI :168) |

### Defensive Spells

| Spell | Elements | EQ | Effect |
|-------|----------|-----|--------|
| **Reflection** | Air/Fire | 3.0s (BASE; ours 2.34 s) | Illusion absorbs one attack; OUR OWN attack (battlerage too) ends it. Basher use: "The reflection stand" below |
| **Stonefist** | Earth | 4.0s | Prevents staff disarming |
| **Stoneskin** | Earth | 2.0s | Physical damage reduction (blunt > cutting) |
| **Chargeshield** | Air/Earth | 4.0s | Electric damage resistance |
| **Bloodboil** | Fire/Water | 4.0s | Self-affliction cure; potential double cure at Fire/Water major |
| **Diamondskin** | Earth/Fire/Water | 2.0s | Cutting resistance + modest blunt reduction |

### Terrain Spells

| Spell | Elements | EQ | Effect |
|-------|----------|-----|--------|
| **Firewall** | Fire | 3.0s | Directional fire barrier |
| **Icewall** | Water | 3.0s | Directional ice barrier |
| **Fog** | Air/Water | 4.0s | Obscuring fog (reveals hidden) |
| **Hellfumes** | Air/Earth | 4.0s | Choking noxious cloud |
| **Flood** | Water | 4.0s | Water room coverage |
| **Quake** | Earth | 3.2s | Drains water via earthquake |
| **Hailstorm** | Air/Water | 3.5s | Enemy-exclusive hailstone barrage |

### Utility Spells

| Spell | Elements | EQ | Effect |
|-------|----------|-----|--------|
| **Light** | Fire | 3.0s | Reveals hidden targets |
| **Scry** | Water | 1.0s | Locates adventurers |
| **Erode** | All four | 2.5s | Strips defenses (shield, chargeshield, insulation, temperance); decreases resonance unless MAINTAIN |
| **Illusion** | Air/Fire | 2.0s | Creates room illusion (optional LETHAL variant) |
| **Simultaneity** | — | 4.0s (BASE); OURS 3.27 s, 2026-11-27 | Opens all four channels simultaneously |

---

## Artificing Abilities (Complete Reference)

### Staff & Staffcast
- **Staff**: Primary combat foci. 1000 mana to create, 150 mana per staffcast. 4s EQ. Holds up to 4 crystals
- **Staffcast**: Cast the staff's embedded crystal spell at a target. EQ-based (separate from spell balance)

### Crystal Enhancements (for Staff)

Staff holds up to 4 crystals. **Current loadout: Rapidity, Glacial, Horripilation, Immolation, Scintilla** (5 available, staff holds 4 — swap as needed).

| Crystal | Effect | Notes |
|---------|--------|-------|
| **Scintilla** | "a potent fire spell" (WIKI, Artificing.wiki:49); the wiki says nothing more | Our triggers model two steps: a spark (`010_Scintilla_Spark`, held 4 s, our figure) and an ignition (`011_Scintilla_Ignition`: burning, burns +1). That the spark ignites only on other damage, and that scintilla calcifies (the "calcify pressure" our lock and salve modes cast it for), are this dossier's claims (UNVERIFIED); the wiki's only calcified-torso source is EMANATION earth. The 4 s matches the Immolation crystal's ablaze "four seconds after your staffcast" (:104); which crystal prints those two lines is UNVERIFIED |
| **Horripilation** | "a freezing HORRIPILATION spell" (WIKI, Artificing.wiki:60); what it afflicts is not in the wiki | With the Glacial crystal it binds the target in water bonds (WIKI :82). Our lock mode casts it "for waterbond/blistered" (`selectLockSpell`), but the wiki's only blistered source is major fire resonance (Elementalism.wiki:62), so blistered from horripilation is UNVERIFIED |
| **Glacial** | Enhanced horripilation — binds target with water bonds (15-45s depending on freeze) | Pairs with horripilation crystal |
| **Immolation** | Applies ablaze 4s after staffcast | Delayed fire pressure |
| **Rapidity** | Doubles staffcast speed, halves damage | Speed vs damage tradeoff |
| **Lightning** | Electricity spell — damage | Base staff damage crystal (not in current loadout) |
| **Shock** | Pairs with lightning — inflicts stupidity | Mental affliction delivery (not in current loadout) |

### Elemental Treaties & Summons
Pacts with Elemental Plane denizens. Maximum 2 active elementals (1 per plane):

| Elemental | Plane | Ability | Effect |
|-----------|-------|---------|--------|
| **Waterweird** | Water | — | Water travel/current immunity |
| **Djinn** | Air | ELEMENTAL LEVITATE | 100 mana, 3.6s EQ |
| **Sandling** | Earth | ELEMENTAL DESCEND | 250 mana, 4s EQ |
| **Efreeti** | Fire | Passive | Periodic enemy ignition |
| **Stoneback** | Earth | ELEMENTAL BULWARK | Protective ability, 3.6s EQ |
| **Breath** | Air | ELEMENTAL BREATHMELD | Tracking, 1s EQ, 2min cooldown |
| **Mistfiend** | Water | ELEMENTAL CONDENSE | Water control, 300 mana, 4.2s EQ |
| **Ashbeast** | Fire | ELEMENTAL SURGE | Destroys water constructs, 3.6s EQ. **Enhances Destroy (bypasses starburst)** |

**Treaty run (`treaties`, v4.7.526).** A treaty is formed with `TREATY FORM <denizen>` and only inside our workshop, room **33671** (`kb/raw/abadmin/artificing_treaties_2049.txt`). Ashbeast takes one charcoal (a "small supply of charcoals", `kb/raw/wiki/Artificing.wiki`), Stoneback one block of unworked stone; the user keeps both in the rift, so the run takes them with `outr 1 charcoal` / `outr 1 rawstone` (rift names given by the user 2026-11-27, v4.7.527; one table at the top of `mage/007_Treaty_Run.lua`, `ataxiaTreaty.COMMODITY`).
- **Aliases.** `treaties` (`aliases/.../levi_062424/mage/005_Treaties.lua`) walks to 33671 with `mmp.gotoRoom` unless we stand there (waits for `mmapper arrived`, checks `gmcp.Room.Info.num`, 90 s walk limit, stops on `mmapper failed path`), then forms Ashbeast and Stoneback in turn and stops (no summon). `treaties stop` (`.../006_Treaties_Stop.lua`) ends it. Each treaty has a 60 s limit; an exit always echoes its reason and kills the run's handlers and timers. It refuses to start while `ataxiaBasher.enabled` (autobash) is on. Script: `src_new/scripts/levi_ataxia/levi/levi_scripts/mage/007_Treaty_Run.lua`; test: `src_new/tests/test_magi_treaty.lua`.
- **Captured lines (user paste 2026-11-27; raw: `kb/raw/live/treaty_ashbeast_2026-11-27.txt`, `kb/raw/live/treaty_stoneback_2026-11-27.txt`).** Ashbeast starts "You cast a handful of charcoal out before you as you reach for the fires of Kkractle." and ends "At last you find yourself freed of the Ashbeast's choking shroud as a scouring voice proclaims, "Thus is our agreement written!"" (the capture also shows "Flames lick around you - you are on fire!" and "Health lost: 124 (fire)."). Stoneback starts "You set a block of unworked stone upon the workbench before you and in an act now familiar, reach out to the domain of Garash." and ends "At last, there is a resolute sense of unyielding acceptance. As you withdraw your will from the communication a deep, rumbling voice intones, "Thus is agreement made."". The two end lines differ, so each has its own trigger (`triggers/.../magi_offense_tracking/017_Treaty_Formed_Ashbeast.lua`, `018_Treaty_Formed_Stoneback.lua`). No lapse line is captured, so nothing starts the run on its own.
- **Cost (OURS).** Each treaty shows "Equilibrium used: 5.86s." in our logs. That figure includes the Aldar Diadem (x0.85); the base cost is not stated by the AB text we hold.

### Artefact Abilities (Configurable in System)
These require specific purchased artefacts and are gated behind config toggles:

| Ability | Command | Effect | Config Toggle |
|---------|---------|--------|---------------|
| **Arachnideye Trample** | `arachnideye trample <target>` | Knocks prone + disorientation | `magi.offense.config.useArachnideye` |
| **Webbomb** | `webbomb <target>` | Entangles + grounds (prevents flight escape) | `magi.offense.config.useWebbomb` |

Both are **free actions** (don't consume spell balance) and are prepended to the attack queue when enabled.

---

## Crystalism Abilities (Complete Reference)

### Core Mechanics
- **Refine**: Extract crystal shapes from Master Crystal (50 mana, 1s bal)
- **Fold**: Restore Master Crystal facets using pearls
- **Spin**: Prepare crystals for embedding
- **Embed**: Activate vibration in room (300 mana, 3.1s EQ base; ours about 1.3 s: the gem of haematite, `rapid_resonation`, halves embedding equilibrium, docs/artefacts-reference.md:396, and the Aldar Diadem x0.85; unmeasured)
- **Dampen**: Destroy your own vibrations (4s bal)
- **Focus**: Consolidate all vibes to current room (100 mana, 4s EQ)
- **Destabilise**: Destroy vibrations with potent environmental effects (400 mana). Each vibe type has unique destabilization effect. **Since 2026-10-23 it needs balance AND equilibrium** (was equilibrium only). We never send it; only our own destabilise line is tracked (`502_Destabilise.lua`)
- **Detune** (record 3282): `DETUNE <target>`, 2.50 s of equilibrium, goes through a shield. All vibrations of that Magi in the room then "hit the owner as well as their enemies", and tell every Magi here when they strike someone. Use it when an enemy Magi's set is down before ours. When WE are detuned: do not VIBES FOCUS that set (a player says that it brings the detuned ones along, classlead #355); leave the room and embed a new one. Type it by hand: no alias, and no row is captured from either side
- **Overload** (new 2026-10-23, AB 3289, 3301 lessons): `VIBE DESTABILISE <vibe> <target> <affliction>`. Destroys the vibe (its room effect still fires) and gives a target in the room ONE of paralysis, asthma, slickness, anorexia or stupidity, as chosen. Balance + equilibrium; the equilibrium is the greater of the vibe's destabilise cost and overload's own (not given). Each placed vibe is now a one-shot lock affliction. Its lines and own cost are uncaptured (kb/CONFLICTS.md #39). `ww` uses it after `mm overload on` (The water route). Source: `kb/raw/ab/crystalism_overload_2026-10-23.txt`

### Combat Vibrations

| Vibration | Shape(s) | Effect | Lessons |
|-----------|----------|--------|---------|
| **Dissipate** | Pentagon | Attacks enemy mana pools | 6 |
| **Palpitation** | Cylinder | Heart attack damage | 15 |
| **Tremors** | Disc, Egg | Strips levitation; knocks non-levitating enemies prone | 88 |
| **Oscillate** | Diamond | Periodic amnesia | 555 |
| **Stridulation** | Cylinder, Polyhedron | Destroys enemy equilibrium | 945 |
| **Disorientation** | Spiral | Periodic dizziness | 703 |
| **Forest** | Diamond, Pyramid | Crystal shards causing bleeding | 1152 |
| **Dissonance** | Cylinder, Sphere, Spiral | Damage + periodic defense stripping | 1290 |
| **Plague** | Cube, Pyramid, Spiral | Variety of afflictions | 1394 |
| **Lullaby** | Pyramid | Puts enemies to sleep | 1532 |
| **Retardation** | Disc | Aeon effect to all in room; disables passive vibe effects | 1635 |

### Utility/Defensive Vibrations

| Vibration | Shape(s) | Effect | Lessons |
|-----------|----------|--------|---------|
| **Heat** | Pyramid | Soothing warmth; counters cold effects | 33 |
| **Alarm** | Spiral | Alerts when enemies enter/leave room | 66 |
| **Reverberation** | Disc, Pentagon | Protects vibes from destruction (not Dampen/Retardation) | 133 |
| **Sonicportal** | Sphere, Torus | Opens portal between you and target | 177 |
| **Adduction** | Disc, Polyhedron | Pulls people from adjacent rooms | 222 |
| **Harmony** | Egg, Sphere | Healing vibration (HEALING or RESTORATION mode) | 333 |
| **Creeps** | Torus | Causes shyness/fear in enemies | 377 |
| **Silence** | Egg | Cancels most sound in room | 422 |
| **Revelation** | Cube, Diamond | Reveals concealed adventurers | 466 |
| **Grounding** | Sphere | Roots you; prevents movement | 511 |
| **Energise** | Polyhedron | Drains enemy HP; stored for later (ABSORB ENERGY) | 842 |
| **Gravity** | Egg, Torus | Pulls sky/tree entities down | 1083 |

### Cataclysm (Transcendent)
Requires TWO transcendent Magi spinning all 11 crystal shapes. Enables Elementalism casting through vibration at 3-room radius. Second Magi must IMBUE to complete.

### Default PvP Vibe Set
`mm vibes` calls `magi.offense.setupVibes()`, which only **sets** the wanted list to these eight and prints a reminder to type `evibe`. It embeds nothing, and the offense never checks what is embedded (corrected 2026-10-12: this said "Auto-managed"):
```
dissonance, energise, creeps, palpitation, tremors, disorientation, plague, lullaby
```
**`evibe`** does the embedding: it sends VIBES, drops wanted vibrations already listed in the room (`vibes/003_Vibe_Found`), then queues `embed <vibe>` one at a time, moving on at each embed line (`magiVibes_nextEmbed`, `ataxia/021_Magi_Vibes_Tracking.lua`). `vibe <name>` adds or removes one in the list. `vib` embeds a different fixed five (dissonance, disorientation, creeps, plague, harmony) in one queued line. EMBED costs 300 mana and equilibrium (the wiki gives 3.10 s in the generic row and 4.00 s in each vibration's row, Crystalism.wiki:37 and e.g. :117; ours is about x0.43 of that: the haematite gem halves it and the Aldar Diadem takes 15%).

---

## Kill Routes

### Primary Kill: Fire/Burn Damage
```yaml
type: damage
summary: Stack burns → conflagrate → stormhammer/destroy finisher
mode: "fire" (xx, or mm fire): Pharaus's fire path since v4.7.616, path 2 for a target that cures burns before broken limbs (see "Pharaus's routes")

pipeline:
  1: "Magma → scalded (20 s, CONFIRMED). Our tree mostly skips magma while scalded (two builders do not: see the Magma row); that the game refuses it is UNVERIFIED"
  2: >-
    Burn counter (0-5, st.burns). Up: firelash +1 (021_Spell_Outcomes); the fan line +1
    (022_Increase_Burning, our target only since v4.7.420; since v4.7.429 the only count of a
    dehydrate's stack, which 015 no longer adds); moderate fire on a scalded target +1 and major fire on a blistered one +1 (022);
    conflagrate +2 (019); efreeti +1 (025); fire emanation +2 (enamation/001, which fires on this
    user's wrap since v4.7.420 and gives V3 one burning, not two: see Trigger Architecture); each
    firestorm tick +1 while the target is here (004); a flaming meteorite +1
    (024); scintilla ignition +1 (011). Whether the fan line ALSO prints for these other
    sources (each counts its own stack) is not known: kb/CONFLICTS.md #37.
    Down: 025's fires-diminish line -1 (since v4.7.430 the only count of a mending: 391, the
    application line just before it, also took one, so one mending took two). A tree does not lower
    it since 2026-11-08: the game's lines own the count.
    Zeroed by a failed conflagrate (020, no target check), a target change, a reset (`mm reset`,
    the `res` alias, login), and whenever V3 shows no burning (selectSpell). Fulminate adds none
    (v4.7.419)
  3: "At burns >= 2 + fire >= 2 → CONFLAGRATE (the wiki needs only two ablaze stacks; fire >= 2 is our gate). Fire 3 before it with burns under 2: FIRELASH while an efreeti ignited them in the last 10 s, else EMANATION fire; after it, EMANATION fire at fire 3 (two burns), else firelash (Pharaus, v4.7.616; plan S)"
  4: "Conflagrated + a health reading of THIS target: 40% or less from one at most 2 s old, under 35% from one at most 8 s old → DESTROY (the wiki: a conflagration and 40% or less). No stamped reading: no destroy (destroyHealth, plan S)"
  5: "HP <= 25% → STORMHAMMER (up to 3 targets)"

key_spells:
  magma: "Applies scalded (20 s), builds earth+fire resonance"
  dehydrate: "Nausea + weariness; already weary → a burning stack; already nauseous → a freeze stack; both → burning only. Builds fire+water"
  fulminate: "Builds air+fire. Chain: fulminated → epilepsy → paralysis. No burning. One line, one add: magi_offense_tracking/007 and 420 read the same Horror line, and whichever runs second sees paralysis certain and adds nothing (2026-11-08)"
  priority_switch: "tprio.switchTo (mage/006) bypasses switchTarget, and since 2026-11-08 does what it does: it stops the old target's TargetOutOfRoom chase and reads the new target's presence from GMCP"
  firelash: "Burns +1, builds fire. Sets the target ablaze when cast in the room"
  conflagrate: "Wiki: two or more ablaze stacks. Our gate: burns >= 2, fire >= 2. Sets conflagrated flag"
  destroy: "Execute. Wiki: conflagration + 40% health or less; we cast it at 40% on a reading of the target at most 2 s old, under 35% at most 8 s old (configurable; destroyHealth)"
  stormhammer: "High damage, up to 3 targets; ours picks them from the target's city by default (magi.storm.mode)"
```

### Alternative Kill: Water/Glaciate (vv since v4.7.616)
```yaml
type: damage
summary: "A frozen target → GLACIATE. The wiki asks only that the target is already frozen (Elementalism.wiki:218)"
mode: >-
  "water" (vv, or mm water): Pharaus's glaciate path since v4.7.616 (selectGlaciateRoute; see "Pharaus's routes").
  Until then water mode had no branch and ran the fire tree. ww (waterroute) is Tabethys's water route.

what_the_code_does:   # 004_Magi_Offense.lua, v4.7.616
  setup: "magma if not scalded, bombard under earth 2, shalestorm at earth 2 when down, mudslide at earth 2, ONE firelash at earth 3 with no burn (setupFirelashSpent), emanation earth at earth 3; earth last cast on 6.25 s ago gives a mudslide in place of that firelash (the plane refresh)"
  freeze: "In the salve window (freezeWindow, plan S), opened by what we see: their torso or body application (393) while its salve balance runs (a restoration 3.5 to 6.5 s; any other salve 0.92 s, x1.5 scalded; never re-stamped inside a window), our earth emanation under 8 s old with the torso still calcified (config.calcifyWindow), or slickness once the freeze phase began (freezePhase). Shivering alone opens nothing. Insulation up at water 3: EMANATION water (strip or a freeze level, disrupted); else FREEZE (freezeStep)"
  stall: "two fresh calcifications (config.glaciateStallWindows) on a target never frozen at a round we sent, no window open: the fire route for the rest of the fight with it (glaciateStalled; the review, item 6)"
  out_of_window: "air 3, not frozen: EMANATION air (paralysis, a stun). In the freeze phase with slickness down and water under 3, ONE refresh per emanation (refreshSpent): dehydrate under water 2, else mudslide (slickness, and anorexia at water 2 -> 3). Then the setup again"
  finisher: "frozen: freeze while water or air is under 2; glaciate when hypothermic, when asthma + slickness + anorexia hold, or under 60% on a reading of THIS target (killHP; config.glaciateBelow); else hypothermia (frozenFinisher, shared with cc)"
  torso_kill: "the torso still calcified 10 s after the emanation (torsoUncured): bombard to earth 3, emanation earth again. UNVERIFIED: timed, not tracked (no line shows their torso damage; lb's torso count is fed by weapon classes only)"
  salve_and_group: "P3 (frozen + hypothermic + water/air 2+ → glaciate) and P7 (frozen, not hypothermic → hypothermia) are theirs now; xx keeps P3 as a free glaciate"

what_the_sources_say:
  freeze: "Strips insulation, then shivering, then frozen, one stage per cast (WIKI :304). No limb requirement"
  hypothermia: "On a frozen target, stops them curing frozen; cured by restoration to the body (WIKI :182, CONFIRMED)"
  glaciate: "'terrible damage upon those that are already frozen' (WIKI :218). Damage, not an instant kill. Water and air >= 2: not in the wiki or the record (3147), but two players state it as the game's rule (classlead #205; Pharaus) and the developer does not deny it (kb/CONFLICTS.md #31)"
  tabethys: "Emanate water, freeze, freeze, then GLACIATE; HYPOTHERMIA only when glaciate would not kill (PLAYER). See Tabethys's core rotation below"
  pharaus: "Emanation earth takes their salve (the restoration), then freeze 3x, hypothermia, glaciate x2 (PLAYER). See Pharaus's routes"
```

### Alternative Kill: Affliction Lock
```yaml
type: affliction
summary: "Pharaus's MagiLock (v4.7.616): asthma stuck, then slickness + anorexia, then mentals for their FOCUS, freeze, glaciate"
mode: "lock" (cc, or mm lock); selectLockSpell, translated from kb/raw/players/magi-pharaus-lock-2026-12-04.txt

priorities:   # before the phases, every round
  storm: "health at or under stormhammerThreshold (25; his 35)"
  1: "frozen → the frozen finisher (shared with vv)"
  2: "asthma + slickness + anorexia together (joint V3 probability) and 2 mentals → FREEZE"
  3: "air 3 → EMANATION air (paralysis, dizziness, a stun)"
  4: "earth 3 under 55% (config.lockEarthBelow), or a torso not cured → EMANATION earth"
  5: "epileptic, not paralysed → FULMINATE (fulminated + epilepsy → paralysis)"
phases:
  1: "no asthma: fire 0 magma; water 0 dehydrate; earth under 2 bombard (air 1 asthma, earth 2 stun + paralysis); water under 2 dehydrate; air under 3 fulminate; earth under 3 bombard; else dehydrate"
  2: "asthma, no slickness: dehydrate to water 2, then MUDSLIDE (slickness; water 2 → 3 anorexia). Slick, no anorexia: at water 3 fulminate/bombard while it fades, under 2 dehydrate, at 2 mudslide"
  3: "the lock: fulminate the fulminated to epilepsy; air under 3 fulminate (dehydrate under water 2); earth to 3 by bombard (magma at fire 0); water under 2 dehydrate; fire 0 magma; else fulminate"

required_afflictions:
  - asthma: "blocks smoking (air resonance passive at level 1). First, so slickness cannot be smoked off"
  - slickness: "blocks applying (mudslide, WIKI :364)"
  - anorexia: "blocks eating (water resonance passive at level 3)"
  - paralysis: "blocks tree (earth resonance passive at level 2; the fulminate chain)"
  - impatience: "blocks focus. No known Magi source: the mentals (stuttering, fulminated, epilepsy; not sensitivity since plan S: kelp or aurum cure it, not focus) feed their FOCUS instead"

until_v4_7_615: >-
  selectLockSpell opened with staffcast horripilation "for waterbond/blistered" (both UNVERIFIED), then scintilla for a
  calcify (UNVERIFIED), bombard, fulminate and emanation air. It is deleted.

players_practice: >-
  Tabethys's lock is a FOCUS lock (paralysis + asthma + anorexia + slickness), finished with the water finisher:
  ww. Pharaus's is the same lock with asthma first, finished with freeze and glaciate: cc.
```

### Salve Pressure
```yaml
type: hybrid
summary: Scalded + earth resonance + calcify for salve-curable affliction overload
mode: "salve" (zz, or mm salve)

strategy:
  - "Scalded slows their salve balance: 'Increases the recovery time of applying salves.' (CONFIRMED). It strips nothing. The fire passive that strips a defence is minor fire, and it strips temperance; insulation (taken to be the caloric defence: the game's DEF list names Insulation and no caloric defence, and our defence table maps caloric to insulation, deffing/004; UNVERIFIED in game text) is stripped by FREEZE, EMANATION water and ERODE (WIKI)"
  - "Earth resonance breaks limbs (salve cures)"
  - "Calcified torso spends their restoration salve: it is cured only by 'Apply Restoration To Body', and if calcification completes first the torso takes extreme damage (CONFIRMED). It blocks nothing"
  - "Cracked ribs from major earth resonance (WIKI :62); earth emanation calcifies the torso (WIKI :242), which enamation/004 does not record: only 026_Calcify's own torso line does (Trigger Architecture)"
  - "Scintilla spark → ignition for more burns (salve pressure)"
```

### Group PvP
```yaml
type: damage
summary: Pure damage output, stormhammer multi-target
mode: "group" (mm group)

strategy:
  - "Stormhammer priority at 50% HP (up to 3 targets, by default from the target's city: magi.storm.mode)"
  - "Emanation fire at cap: two ablaze stacks on the target (WIKI :242). EMANATION takes one target (CAST EMANATION AT <target> FIRE, WIKI :237); it is not an area spell"
  - "Shalestorm: periodic damage and a random limb break on one target, or its shield broken (CAST SHALESTORM AT <target>, WIKI :189-194); not the room"
  - "Scintilla auto-fires when shalestorm active"
```

**What two group fights showed (2026-12-02, `kb/raw/logs/ours/2026-12-02_104923_Harkon.log` and `kb/raw/logs/ours/2026-12-02_105932_Aegoth.log`), and what the code does since v4.7.559:**
- **The staffcast stream wins kills.** On each call `Staffcast: <T>` of another Magi we cast `staffcast horripilation at <T>` (1.56 s of
  equilibrium, our fastest attack). Boulden and Grounde died in it. `party_targetting/005`, in the `freestand` queue only, never at a friend.
- **A shield that an ally broke is down.** Read the third-party rows (`other_things_fading/010`); then a real spell goes out in place of a meteorite.
- **The target's health comes from the party** ("Ada: 41% (2351/5612)."), because ASSESS in PvP needs the Health Inspector trait.
  A reading counts for 8 s. Destroy waits for 35%, stormhammer for 25% (50% in group mode).
- **An enemy with EPITOMISE up is still our target:** spells land, weapon attacks miss (`kb/defences/epitomise.md`).
- **An ally Knight's `ARC` without a target hits us too** (`.claude/classes/infernal.md`, `arc`).

---

## Pharaus's routes (players' practice, 2026-12-04)

**Sources** (PLAYER: how one of the best Magi in the game plays, relayed by the user; not game text):
`kb/raw/players/magi-pharaus-paths-2026-12-04.txt` (his written glaciate and fire paths),
`kb/raw/players/magi-pharaus-lock-2026-12-04.txt` (his Lua `MagiLock`) and
`kb/raw/players/magi-pharaus-lockret-2026-12-04.txt` (`MagiLockRet`, the retardation/overload variant). Since
v4.7.616 `xx`, `vv` and `cc` run his routes (`mage/004_Magi_Offense.lua`: `selectFireRoute`,
`selectGlaciateRoute`, `selectLockSpell`). `ww` (Tabethys), `zz` (salve) and `sr` (group) are unchanged. Every pick
reads the live state (resonance, V3, the offense's own lines), never a step counter, so a cure or a fade re-derives
the step; every pick and refusal goes to the decision log (`why`). Tests: `src_new/tests/test_magi_pharaus.lua`, which
also walks each route through a model of the game (below).

### What he says, and what we do now

| His claim | Confidence | What we do (v4.7.616) |
|---|---|---|
| Fire path 1: magma > bombard > shalestorm > scintilla (with immolation) > dehydrate > firelash > conflagrate > emanation fire > firelash > destroy under 40% | PLAYER | `xx`, path 1. One scintilla per shalestorm (the spark line, `scintillaThisStorm`; plan S: "while no burn is up" cast it twice, as a scalded target mends the spark's burn). Conflagrate as soon as burns 2 and fire 2 hold (`burns >= 2 and fire >= 2`), which in our model is often one firelash early: the dehydrate's moderate fire on a scalded target already gives the second burn. Destroy at his 40% from a reading of the target at most 2 s old (every round ends in ASSESS), under 35% from one at most 8 s old, never without one (plan S) |
| Hold fire 3: "em fire gives 2 stacks of burning if you conflagrate then give emanation fire you're at 4 burning, then you just keep pounding on firelash" | PLAYER; two stacks is WIKI :242 | Before the conflagration, fire 3 with burns under 2 casts FIRELASH only while an efreeti ignited the target in the last 10 s (`efreetiAge`, 025's line; his "Have efreeti summoned" is what makes the hold pay); without one EMANATION fire gives the two burns now and the route builds fire back to 2 (plan S: the old tree's move, which won scenarios S2, S4 and S6 in the debate's sim). After it: emanation fire at fire 3, else firelash |
| Fire path 2 (mudslide > firelash > emanation earth > firelash > conflagrate > emanation fire), for a target that "prio[s] burns over broken limbs" | PLAYER | `xx` moves to path 2 after **`config.variantAfterBurnCures` (1; the sim compares 1 and 2) burn mendings (025's "The fires consuming <T> diminish somewhat.") while V3 holds a broken limb, before the conflagration** (`noteBurnCure`; `mm` shows the path; one echo when it switches; a new target starts at path 1). Path 2 conflagrates only once the torso emanation is in (their salve is busy), since this target mends burns and the conflagration ends with the last burn (WIKI :230) |
| Glaciate path: magma > bombard > (shalestorm >) mudslide > firelash > emanation earth > freeze 3x > hypothermia > glaciate x2; the shalestorm variant is his preferred one, because "shalestorm can destroy shield if they shield after emanation earth" | PLAYER | `vv` (mode `water`). Until v4.7.616 water mode had no branch and ran the fire tree. Setup: magma if not scalded, bombard under earth 2, shalestorm at earth 2 when it is down, mudslide at earth 2, ONE firelash at earth 3 with no burn (a target that mended each burn kept planA firelashing for good), emanation earth at earth 3. Then freeze in the salve window, then the frozen finisher |
| "they need to be scalded and need them off salve with emanation earth to get the freeze to stack" | PLAYER. Calcified torso is cured only by restoration to the body (CONFIRMED, AFFLICTION SHOW); scalded slows salves (CONFIRMED) | **The salve window** (`freezeWindow`), opened by what we SEE (plan S): their application to the torso or body (393's row, `noteTargetSalve`) while the salve balance it took runs: 393's restoration balance when the row can be one (a calcified torso, hypothermia, a broken torso: 3.5 s, 6.5 s scalded), else the ordinary 0.92 s (x1.5 scalded), and never stamped again inside an open window, since a second row there is a bluff and the balance counts from the first (`kb/afflictions/cure-channels.md`; the review, item 1); our earth emanation under 8 s old while the torso is still calcified (`config.calcifyWindow`; 393's cure clears it, item 2); or slickness once the freeze phase has begun (`freezePhase`: our emanation in the last 20 s, insulation stripped, or shivering). Shivering alone opens nothing: a free salve cures it with one caloric. Freeze until frozen inside it; insulation up at water 3 gets EMANATION water first. After it, back to the setup (the sim's stall and its fix: "Plan S" below) |
| "Hypothermia requires air2/water2 to do so does glaciate" | PLAYER (a second player; kb/CONFLICTS.md #31) | His script tests `== 2`; we keep `>= 2`, and under 2 we FREEZE (it grows both), as `ww` does |
| "one shield will put you out of time to get freeze to stick so if you have to erode you will fail this" | PLAYER | A shield in the salve window, or on a frozen target, gets ERODE (it breaks the shield at once; a meteorite lands 4 s later). Elsewhere P2's meteorite |
| A target that does not cure the calcified torso: "bombard them till i'm earth 3 emanation earth them, bombard again till earth 3 and emanation earth them and they die"; "if you EM EARTH THEM with t2 torso damage it instant kills them" | PLAYER; WIKI :242: "if cast against someone with serious internal trauma, your foe shall be slain outright"; AFFLICTION SHOW calcifiedtorso: uncured, "your torso shall suffer extreme damage (elevating it to the next level of damage)" (CONFIRMED) | **The torso kill** (`torsoUncured`): the torso still believed calcified 10 s (`config.torsoUncuredAfter`) after the emanation that started it. A restoration ends it 4 s after the application, 6.5 s when scalded (393's figures), so a target that applied for it has lost the belief by then. Then: `vv` bombards to earth 3 and emanates earth again; `xx` and `cc` emanate at earth 3; salve and group mode's P6 too (decision C). We do not track the target's torso damage level: no line for a completed calcification is captured, and `lb[<name>].hits.torso` (limb/002) is fed only by the weapon classes' lines. So the rule is timed, and every pick on it says UNVERIFIED in the decision log (`TORSO_UNVERIFIED`); the loop runs until they cure or die |
| MagiLock: [1] frozen with water and air at 2: glaciate if hypothermic, fully locked or under 60%, else hypothermia; [2] asthma+slickness+anorexia and 2 mentals: freeze; [3] air 3: emanation air; [4] earth 3 under 55%: emanation earth; [5] epileptic, not paralysed: fulminate; then phase 1 (asthma stuck), phase 2 (slickness, then anorexia from water 2 -> 3), phase 3 (pile mentals) | PLAYER (his Lua) | `cc`, translated: his `tAffs` reads are V3 at 0.5, his `magiLockReady` is the joint probability of the three (`lockReadyProb`, `getStateProbabilityV3`), as `ww`'s focus lock is. Frozen under water or air 2 casts freeze (he falls through to the other rules). The same finisher serves `vv` (`frozenFinisher`; `config.glaciateBelow` 60 on a reading of this target, `config.lockEarthBelow` 55). Plan S: his mentals list has SENSITIVITY, which kelp or aurum cure, not focus (`kb/afflictions/catalog.md`), so we do not count it; at water 3 without slickness we fulminate while water fades to 2 (planA mudslid at the capped plane for good); and when the joint lock has not held for 12 s on this target (`config.lockGiveUpAfter`, `lockUnheldFor`) cc runs the glaciate route until it holds again |
| [0] CONVERGENCE at four dissonance stacks | PLAYER | **Not built**: we track no dissonance stacks |
| Stormhammer at 35% (added to the queue every round) | PLAYER | Our `stormhammerThreshold` (25), as before: the 25 is to change only from our own measured kill hits (`docs/my-artefacts.md`) |
| MagiLockRet: at 3 kelp afflictions embed retardation, then VIBE DESTABILISE retardation for aeon + asthma or slickness | PLAYER | **Not built**: OVERLOAD's and the destabilise's lines and costs are not captured (kb/CONFLICTS.md #39), and retardation's aeon hits the whole room. `mm overload` stays off by default and serves `ww` only |
| "Fire Path: Have efreeti summoned" | PLAYER | **A reminder, no summon** (plan S): the first `xx` round on a target with no efreeti line in 30 s echoes once "No efreeti seen: ELEMENTAL SUMMON efreeti (the ashbeast instead lets DESTROY pass a starburst)" (`efreetiRemind`). The summon's syntax is UNVERIFIED (AB 736 gives "Syntax: None"; ELEMENTAL SUMMON is the treaty elementals' command). The treaty run (`treaties`) forms Ashbeast and Stoneback only |

### Where a plane can fade before its gate (theorycraft)

No Magi model exists in `tools/sim` (it is Serpent only). `test_magi_pharaus.lua` walks each route through a small
model: each cast raises each plane it draws on by one level, a plane loses a level 8.5 s after the last cast on it
(OURS: 8.4 to 8.7 s, "How fast it fades"), our equilibrium is BASE x0.85 (the Aldar Diadem; our logs show 1.87 s for
the 2.40 s spells, faster still), and FIRELASH's base is assumed 2.4 s (ABADMIN 704 gives none). The resonance shown
is before the cast. The target cures the torso at once and smokes off asthma.

| t (s) | `vv` cast | air | earth | fire | water | the gate, and the risk |
|---|---|---|---|---|---|---|
| 0.00 | magma | 0 | 0 | 0 | 0 | scalded |
| 1.95 | bombard | 0 | 1 | 1 | 0 | earth under 2 |
| 4.00 | shalestorm | 1 | 2 | 1 | 0 | down at earth 2. Its pummels drain earth (two per level, rate not known) |
| 6.04 | mudslide | 1 | 2 | 1 | 0 | earth 2 |
| 7.99 | firelash | 1 | 3 | 1 | 1 | earth 3, no burn. **Magma's fire fades at about 8.5 s**: a late press makes this fire 1, not 2 (no moderate-fire burn); the firelash's own burn still opens the emanation |
| 10.03 | emanation earth | 1 | 3 | 2 | 1 | earth 3 with a burn. A pummel that took earth to 2 first sends the route back to a mudslide |
| 12.07 | freeze | 0 | 0 | 2 | 1 | the window. **The bombard's air faded at about 10.4 s** (10 s from bombard to the first freeze): the freezes grow it back |
| 14.62 | freeze | 1 | 0 | 2 | 2 | shivering next |
| 17.17 | freeze | 2 | 0 | 1 | 3 | frozen |
| 19.72 | hypothermia | 3 | 0 | 1 | 3 | frozen, water and air 2+. A target frozen after two freezes has air 2 here; at air 1 the finisher freezes once more |
| 21.93, 24.48 | glaciate x2 | 3 | 0 | 1 | 3 | hypothermic |

The salve window is the weak point: a restoration on a scalded target takes 6.5 s by 393's figure (UNVERIFIED), so the
third freeze (about 7 s after the emanation) can land after they have salve balance back and apply caloric. He says
the same: "one shield will put you out of time". Since plan S the window is what we see (their application, an emanation under 8 s, slickness in
the freeze phase), so a freeze no longer goes out 12 s after an emanation they answered at once. With the frostbite
the mudslide's fresh water gives, the next freeze on an insulated target strips AND shivers, which saves a cast:
the walk's `vv` is now emanation earth, freeze, freeze, hypothermia, glaciate x2 (`test_magi_pharaus.lua`).

`xx` path 1: magma 0.00, bombard 1.95, shalestorm 4.00, scintilla 6.04 (its ignition is the first burn), dehydrate
7.60 (magma's fire 1 is still up, so moderate fire on the scalded target is the second burn), **conflagrate 9.55**
(fire 2, burns 2), firelash 11.55 (fire 3), emanation fire 13.59 (two burns, 5), then firelash x3 back to fire 3.
**The risk: the dehydrate at 7.6 s is 0.9 s before magma's fire fades**; one late round and the dehydrate makes fire 1
with no burn, and the route firelashes (fire 2, a burn) before it conflagrates: one round later, no break.
`xx` path 2: magma, bombard, shalestorm, mudslide 6.04, firelash 7.99, emanation earth 10.03 (earth 3 from the
mudslide 4 s before), conflagrate 12.07, firelash, emanation fire 16.11.
`cc` (a target that cures nothing): magma 0.00, dehydrate 1.95, bombard 3.91 (air 1: asthma), dehydrate 5.95 (water
2), mudslide 7.90 (slickness, water 3: anorexia), fulminate 9.86, then the lock and two mentals (stuttering,
sensitivity): freeze 11.90, 14.45, 17.00, glaciate 19.55 (locked). The asthma, once given, stays until cured; the
water the mudslide needs is from 2 s before. These times are from before plan S, which no longer counts sensitivity
as a mental: the walk still ends in glaciate (`test_magi_pharaus.lua`), its exact times are not re-derived here.

### Plan S (the debate's review, 2026-12-04)

A review of the routes above (several models, and a sim of the Magi matrix) asked for seven changes. All are in
v4.7.616. Each pick logs its reason in the decision log.

| Item | What the code does now | Where |
|---|---|---|
| 1. `xx` and the efreeti | 025's efreeti ignition line stamps the target (`noteEfreeti`). Fire 3 before the conflagration with burns under 2: FIRELASH while an ignition on this target is under 10 s old (`config.efreetiHoldFor`), else EMANATION fire and the route builds fire back to 2. Path 2 after `config.variantAfterBurnCures` (1) burn mendings with a limb broken. One scintilla per shalestorm (`scintillaThisStorm`, from 023's start and 010's spark) | `selectFireRoute`, `noteEfreeti`, `firePath`, `scintillaThisStorm` |
| 2. The plane refresh | Our cast lines stamp `magi.resonanceAt[plane]` (`noteCast`; 021, 023, 010, `enamation/004`); 001 stamps a plane it sees grow. A plane the route's gate needs, last cast on 6.25 s ago or more (`config.planeRefreshAfter`), that the planned spell does not channel, gets the route's cheapest spell that does (firelash for fire, mudslide for earth) | `noteCast`, `planeAge`, `staleNeed`, `goBuild`; `mage/001` |
| 3. `vv` | The salve window opens on what we see (`freezeWindow`, below); ONE setup firelash per emanation (`setupFirelashSpent`); the torso kill stays timed and says `TORSO_UNVERIFIED` | `freezeWindow`, `earthSetup`, `torsoUncured` |
| 4. `cc` | No mudslide at water 3 without slickness: fulminate while water fades (`whileWaterFades`). SENSITIVITY is not a mental (kelp or aurum cure it, not focus). The joint lock unheld for 12 s on this target (`config.lockGiveUpAfter`), counted from the last round its pieces rose (the second review, item H): the glaciate route until it holds | `selectLockSpell`, `noteLockRound`, `lockUnheldFor` |
| 5. Destroy and glaciate health | Only a reading stamped for this target (698's ASSESS or a friend's call, `ataxia_targetHealthCalled`): destroy at 40% or less from one at most 2 s old, under 35% from one at most 8 s old, else no destroy. The glaciate kill reads the same (`killHP`). The config defaults merge into the table a reload finds | `destroyHealth`, `killHP`, `_cd` |
| 6. The efreeti reminder | One echo per SESSION in fire mode while no efreeti ignited OUR target in 30 s (the second review, item F, below); no summon | `efreetiRemind` |
| 7. Group | `noteBurnCure` and `noteCalcify` count only our target (`isOurs`) | `isOurs` |

**The sim's stall, and its fix.** The sim found `vv` at 0 kills of 60: once the emanation stamped the torso, the freezes
began, but the victim kept INSULATION up by SSC's defence upkeep (`kb/curing/server-side-curing.md`, "Defence upkeep")
and applied caloric between freezes. Three freezes left only shivering, which caloric cures, so the route started
again, with air at 3 never spent. The facts that decide the order:

- Caloric is a SALVE. It cures frostbite, shivering and frozen, and raises insulation (AFFLICTION SHOW). So a freeze
  sticks only while the salve channel is BUSY (a restoration: 4 s, 6.5 s scalded, 393's figures) or BLOCKED (slickness).
- One restoration window (about 6.3 s from our emanation) does not hold strip, shiver, frozen and hypothermia (about
  9 s of our casts). Frostbite cuts one: the freeze after it on an insulated target strips AND lands the next stage.
- Slickness is cured by eating bloodroot (anorexia stops it) or smoking valerian (asthma stops it); anorexia by the
  epidermal salve (slickness stops it). Water 2 -> 3 gives anorexia (WIKI :62). So a mudslide at water 2 under asthma
  is the block no caloric passes; slickness alone is smoked off at once.
- Emanation water strips insulation or adds a freeze level, and disrupts (WIKI :242). Emanation air gives paralysis,
  dizziness and a short stun. Which defence ERODE strips when several are up is not captured, so it is not used here.

So the route, out of `frozen`: stormhammer; the torso kill; in the window, insulation up at water 3 -> emanation water,
else freeze; out of it, air 3 -> emanation air; in the freeze phase with slickness down and water under 3, ONE refresh
per emanation (dehydrate under water 2, else mudslide); then the setup, whose next emanation earth opens a new window.
The first version of this refreshed every round and mudslid for good against a smoker; one try per emanation and none
at water 3 ended that. The walk test with a target that keeps insulation by SSC, calorics between freezes and smokes
slickness off (`test_magi_pharaus.lua`, "a target that keeps INSULATION up") glaciates on the second torso window.

**Not done, found on the way.** The efreeti summon's syntax is UNVERIFIED (AB 736: "Syntax: None"). The torso kill is
timed: `lb[<name>].hits.torso` is fed only by the weapon classes.

**The review of plan S (Kimi, Grok; each finding read at its line before the fix).**

| Finding | What the code does now | Where |
|---|---|---|
| 1. Any body salve opened the 4 or 6.5 s window, and a bluff row stamped it again | 393 passes the balance it gave the row (`salvetimer`, a restoration's) or nothing (any other salve: `config.salveShort` 0.92 s, x1.5 scalded). An application inside an open window does not stamp it: the balance counts from the first (`kb/afflictions/cure-channels.md`, "A salve inside a restoration is a bluff"); 393's own bluff test returns before the call | `noteTargetSalve`; 393 |
| 2. 393's restoration erased calcifiedtorso from V3 but not the route's torso beliefs, so `torsoUncured` could emanate earth at a cured torso | 393's four cure timers call `noteTorsoCured` (clears `st.calcifiedTorso` and the calcify stamp); the window's emanation branch needs the torso still calcified | `noteTorsoCured`, `freezeWindow`; 393 |
| 3. Stormhammer (P2's shield kill, P4, `xx`, `vv`, `cc`, group mode) and `cc`'s earth kill read `getTargetHP` | All read `killHealth`: a reading stamped for this target (698, or a friend's call) at most `config.killMaxAge` (8) s old; none, no kill branch. Partly refuted at its source: `general/001_Assess` keeps a bystander's glance off our target since v4.7.429 (its line 41); what was true is that a glance at our target is untimed and counted for good | `killHealth` |
| 4. A limb at 30% (`hasAff`) counted for path 2, and one line held it all fight | V3 at 0.5 or more; the count lapses `config.burnCureExpire` (20) s after the last burn mending counted. The send path echoes the switch and the return (`noteFirePath`); every `xx` round logs why it is on its path | `noteBurnCure`, `firePath`, `noteFirePath` |
| 5. Path 2 cast shalestorm only at earth 2; the efreeti stamps outlived a target change | earth 2 or more; `reset()` clears `st.efreetiAt` | `selectFireRoute`, `reset` |
| 6. The sim: the glaciate route stalls against a perfect SSC victim (S-water 0.779: S4 0%, S5 30%, S6 12%, below the fire tree; S-lock about 0%) | Two fresh calcifications (`config.glaciateStallWindows`; a re-emanation at a torso not cured is not one) on a target never frozen at a round we sent, with no window open: the fire route for that target, logged "glaciate stalled: fire" and echoed once. `cc` already goes to the glaciate route after 12 s without the lock, so `cc` runs lock -> glaciate -> fire. A new target starts over; `ww` is not part of it | `glaciateStalled`, `noteGlaciateRound` |
| 7. The sim's trace (vv at eq 0.779, S1 seed 1000005): after the fallback the target reached 25% at 52.4 s, and every round from then was STORMHAMMER (about 4.7 s of equilibrium each) for 38 s: 25 -> 19 -> 27 -> 25 -> 23 -> 21 -> 19 -> 17, no kill, as their sips kept pace | A stormhammer goes again only when it is the first at this target, or the stamped reading taken after our last one is lower than the one before it. Otherwise the route goes on (its setup, conflagrate, destroy, glaciate), and it is tried again `config.stormhammerRetryAfter` (10) s after the last. The skip and the retry log both readings. Every kill site asks it: P2's shield kill, P4, `xx`, `vv`, `cc`, group mode. Since the second review (item D) the send only records the names (`selectSpell`, or `magi.storm.fire` (005), aliases included) and 022's cast line stamps them | `stormOk`, `noteStorm`, `stormSent`, `noteStormCast`; 005; 022 |

**The second review of plan S (2026-12-04; each finding read at its line before the fix).**

| Finding | What the code does now | Where |
|---|---|---|
| A. The route state outlived the target's death: a rematch with the same name gets no "changed target" (016 switchTarget, "Same target"), so `cc` started on the glaciate route and `vv` on the fire route | 401's branch for OUR target's death calls `magi.offense.reset()`. And a cc round more than `config.lockIdleRestart` (20) s after the last one starts the lock clock again | 401:76; `noteLockRound` (004:1566) |
| B. A body MENDING read as a restoration: enamation/004 puts calcifiedtorso in V3, so 393 gave every body row the 4 or 6.5 s restoration and its timer erased the torso. The game says which it was on the next row: "The fires consuming <T> diminish somewhat." (`kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt`:412-413) | That row within `config.mendingPairWithin` (0.3) s of the body row that stamped the salve window makes the window an ordinary salve's (0.92 s, x1.5 scalded) and voids that application's token: 393's six cure timers (the four torso ones and the two hypothermia ones) then erase nothing. `target_salveBal` keeps the length 393 gave it (not changed here) | `noteTargetSalve` (004:843), `noteMendingRow` (004:871), `salveVoided` (004:883); 393:89-158; 025:79 |
| C. `noteBurnCure` counted any burn cure (a tree, a class cure) as "burns over limbs" | Only a burn row at most 0.3 s after our target's torso or body salve row (`salveRowJustBefore`, stamped also for a row inside an open window) | `noteBurnCure` (004:1210), `salveRowJustBefore` (004:858) |
| D. (i) With our target out of the room the routes still picked STORM; 005 cast at the others and nothing stamped our target, so every press repeated it. (ii) The stamp was at the send (`.claude/AGENTS.md`, "Stamp on the confirmation line"): a round that `queue addclearfull` replaced blocked the stormhammer 10 s | (i) `stormOk` first asks `targetHere` (004:1113): gmcp lists the target (005 `magi.storm.targetInRoom`) or a line of theirs set `targetIshere`; else no stormhammer, with the reason, at every kill site (P2, P4, `xx`, `vv`, `cc`, group). (ii) The send records the names (`stormSent`, 004:1096; 005:229-232; `selectSpell`'s fallback); 022's "The sky above grows dark as you call upon powerful magics." stamps them (`noteStormCast`, 004:1100; 022:54), within `config.stormPendingFor` (5) s of the send | `stormOk` (004:1125) |
| E. `vv`'s torso kill had no limit and ran before the stall test | `glaciateStalled` comes first; the torso kill stops after `config.torsoKillMax` (2) earth emanations per calcification stamp (`noteCalcify` counts a re-emanation at a torso still calcified), logged. The same limit holds in `xx`, `cc` [4] and P6 (the same fault at the other consumers) | `torsoKillOk` (004:819), `selectGlaciateRoute` (004:1449) |
| F. The efreeti reminder was once per target, and any name's efreeti hid it | Once per session; "seen" is `efreetiAge()` of OUR target (an enemy's efreeti on our ally no longer counts) | `efreetiRemind` (004:1278) |
| G. `earthEmanatedAt` and `calcifications` had no owner: a target change that skipped `reset()` (the basher on) gave the old target's emanation and windows to the new one | `earthEmanatedWho` and `calcificationsWho`; `freezePhase`, `refreshSpent`, `setupFirelashSpent` and `glaciateStalled` read them only for our target | `earthEmanatedAt` (004:890), `noteCalcify` (004:775), `glaciateStalled` (004:1426) |
| H. `cc`'s 12 s counted from the first press, so one cure of a piece abandoned a lock that was coming | The clock restarts on a round whose lock pieces (asthma, slickness, anorexia at 0.5 or more) are more than the round before. A target that cures each piece as fast as we give it shows no rise and still goes to the glaciate route | `lockPieceCount` (004:1558), `noteLockRound` |

Not changed: the 021 fulminate pattern (no first-person capture) and the double party relay of the earth emanation (026 and `enamation/004` both match it).

### The calcified torso is recorded on the emanation's line (v4.7.616)

Our one logged earth emanation that hit (`kb/raw/logs/ours/2026-12-02_104923_Harkon.log`, 10:50:33.904, "... an
intangible wave of power strikes forth to smite her.") is followed by no "You sense calcification setting in across the
torso of <T>." in the next 500 lines (`general/026_Calcify`, the only trigger that recorded the torso). So
`enamation/004` now records `calcifiedtorso` in V3 and stamps the time (`noteCalcify`, kept from the first emanation
while the torso stays calcified). The target's restoration to the body erases it (393). All readers go through
`magi.offense.torsoCalcified()` (`st.calcifiedTorso` or V3): P5, P6, the meteorite pick, the salve tree, `mm`.
kb/CONFLICTS.md #33 (4).

**The simulator** (`tools/sim/magi/`, tests `tools/test_magi_sim.py`): runs this tree's real 004 and its live triggers per picker over seeded duels. Every damage figure is an assumption tagged in `params.json`, so it ranks routes, it does not predict a fight. The plan S matrix: `/c/Python314/python -B tools/sim/magi/magi_sim.py --preset all --efreeti-rows 6 --sustain-rows 0.6 --set eq_factor=0.779` (and again with `eq_factor=0.85`). The engine does not say the body salve row (393) before a burn mending, so path 2 (`burnsOverLimbs`) never builds in it.

---

## Tabethys's core rotation (players' practice, 2026-10-12)

**Source:** `kb/raw/players/magi-tabethys-2026-10-12.txt`, Tabethys's advice in their own words, relayed by the user. It is **PLAYER** confidence: how a strong Magi plays, not game text. This section checks each claim against the wiki and the game's records, and says where our offense differs. The user adopted it as its own key in v4.7.421 (`ww`, mode `waterroute`); the other keys are unchanged. "Where our offense differs" below still describes them.

**This dossier credits Tabethys with xMagi**, the reference our offense was built from: "Key insight from Tabethys (xMagi author)" (Shalestorm + Scintilla section) and "Aegoth/Tabethys decision tree" (Reference Files). The record does not agree with itself: `004_Magi_Offense.lua`'s header says "Based on xMagi reference (Aegoth/Tabethys)", and the 2026-03-10 CHANGELOG entry that built the offense says "xMagi decision tree + Tabethys triggers". `xMagi.lua` is no longer at the path in Reference Files (checked 2026-10-12), so who wrote which part cannot be checked. It matters because the offense's glaciate gate, in the tree marked "based on xMagi reference", contradicts Tabethys's own finisher (difference 5 below; kb/CONFLICTS.md).

### What they say
1. **Opener:** MAGMA, DEHYDRATE, DEHYDRATE, FULMINATE: the "core rotation" that most people start with, in their words. They say it afflicts scalded, "usually burns tree", knocks the enemy off herb balance, forces them to choose between fulminated and asthma, blisters them ("so walking away is not so simple"), and sets water to 2 and earth to 1.
2. **The bonk:** then CAST MUDSLIDE, "the biggest of all bonks", for "par, sli, ano, prone".
3. **Vibes:** with vibrations running ("and if you don't then you are a fool") this "has a good chance at landing a focus lock".
4. **Finisher:** emanate water ("stuttering + strips caloric"), freeze ("shivering"), freeze ("frozen, stuttering"), then glaciate, "or hypothermia if they are somehow not in glaciate-kills-them-in-one range".

### The one assumption under the numbers
How many levels one cast adds is not in our data: the wiki only says the resonant spells "are listed under AB ELEMENTALISM" (Elementalism.wiki:62), and AB ELEMENTALISM, the most likely place for the step, has not been captured. The table below assumes **each cast raises every plane it channels by exactly one level, and nothing fades in between**. Tabethys's water 2 and earth 1 come out exactly under that model, and their 2026-10-19 log shows it cast by cast for earth, fire and water (PLAYER, see "In play"); a capture of RESONANCE after each cast would make it CONFIRMED. What each level does is WIKI (the Resonance block above). Two more limits from the same text: resonance "is fleeting and will fade over time" (the opener spends 2.30 + 2.30 + 2.30 + 2.40 = 9.30 s of equilibrium, WIKI, so the levels have to last about that long; the fade rate is in "Resonance System"), and only spells "targeted against an adventurer who is directly within your location" build it.

### Resonance after each cast
Levels 0-3 = none, minor, moderate, major; all four planes start at none.

| # | Cast (equilibrium, WIKI) | Channels | Air | Earth | Fire | Water | Resonance effect as a plane grows (WIKI :62) | The spell's own effect (WIKI) |
|---|---|---|---|---|---|---|---|---|
| 1 | MAGMA (2.30 s) | Earth, Fire | 0 | 1 | 1 | 0 | Minor earth: breaks a random unbroken limb. Minor fire: strips temperance and blocks raising it | scalded + damage (:376) |
| 2 | DEHYDRATE (2.30 s) | Fire, Water | 0 | 1 | 2 | 1 | Moderate fire, on a target already scalded: ablaze + damage. Minor water: frostbite | nausea + weariness + dehydrated + damage (:328) |
| 3 | DEHYDRATE (2.30 s) | Fire, Water | 0 | 1 | 3 | 2 | Major fire: blistered. Moderate water: stuttering + cold damage | nausea + weariness again; with both still up, a stack of burning (weariness alone: burning; nausea alone: a stack of freeze) (:328) |
| 4 | FULMINATE (2.40 s) | Air, Fire | 1 | 1 | 3 | 2 | Minor air: asthma. Fire was already major: what a further fire cast does is not recorded (UNVERIFIED) | fulminated + damage; epilepsy if already fulminated, paralysis if both (:340) |
| 5 | MUDSLIDE (2.30 s) | Earth, Water | 1 | 2 | 3 | 3 | Moderate earth: a short stun + paralysis. Major water: anorexia | slickness + prone + damage (:364) |
| 6 | EMANATION AT <t> WATER (2.40 s) | all four; needs major water and clears it | 1 | 2 | 3 | 0 | None assumed: the wiki files EMANATION, GLACIATE and HYPOTHERMIA under "Higher Order Spells", not "Resonant Spells" (:269) (UNVERIFIED) | insulation stripped (a level of freeze if it is already gone) + disrupted + stuttering + damage (:242) |
| 7 | FREEZE (3.00 s) | Air, Water | 2 | 2 | 3 | 1 | Moderate air: sensitivity. Minor water: frostbite | shivering, since insulation is already gone; damage (:304) |
| 8 | FREEZE (3.00 s) | Air, Water | 3 | 2 | 3 | 2 | Major air: healthleech. Moderate water: stuttering + cold damage | frozen + damage (:304) |
| 9 | GLACIATE (3.00 s), or HYPOTHERMIA (2.60 s) | Air, Water | | | | | None assumed (higher order) | glaciate: "terrible damage upon those that are already frozen" (:218). Hypothermia: they can no longer heal their frozen state (:182) |

Fire at 3 from row 5 on is only what the model gives: it has had several casts to fade. After row 8, water is 2 and air 3, so the `water >= 2 and air >= 2` our P3 asks for is met by this sequence anyway.

### What each claim rests on
- **Scalded:** MAGMA gives it (WIKI :376). The game's record (CONFIRMED): "Increases the recovery time of applying salves.", cured only by time, 20 s, NoRandomCure. It slows their SALVE balance, not herbs.
- **The tree** ("usually burns tree"): PLAYER; no game text says it. Under the model the four casts land about a dozen afflictions in about 9 s: scalded, a broken limb, temperance stripped, nausea, weariness, dehydrated, ablaze, frostbite, a burning or freeze stack, blistered, stuttering, fulminated, asthma. Server-side curing can fire the tree at an affliction count or when a curing balance is down (`CURING TREE SCENARIO AFFCOUNT` / `NOBAL`, kb/raw/help/13.7.8), and TOUCH TREE cures one random affliction (kb/afflictions/cure-channels.md). The order is the point: their tree goes on this pile **before** the mudslide's paralysis blocks it. Scalded, dehydrated and blistered are NoRandomCure (CONFIRMED); that the tree cannot take them is our ASSUMED reading (kb/afflictions/database.md). By cast 3 they can also carry two ablaze stacks (moderate fire on a scalded target, then dehydrate on a weary one), which is CONFLAGRATE's requirement; Tabethys mudslides instead.
- **Herb balance** ("knocks the enemy off herb balance"): PLAYER, and right in effect, though no spell strips herb balance directly (WIKI). The opener lands four afflictions cured by eating (CONFIRMED): nausea (ginseng/ferrum), weariness and asthma (kelp/aurum), fulminated (goldenseal/plumbum). EAT cures one per eat (kb/afflictions/cure-channels.md), so their eating balance is busy when the mudslide lands.
- **Fulminated or asthma** ("forces them to choose between fulminated and asthma"): CONFIRMED by the cure records: two different herbs on the one eating balance. If asthma stays, "Asthma makes it impossible to smoke anything or hold your breath.", so the slickness to come can only be eaten off (bloodroot/magnesium), and the mudslide's anorexia then blocks eating. If fulminated stays, "Successful attempts to focus your mind to cure an affliction will cause you to be struck down with paralysis.", and FOCUS is the one cure the focus lock leaves them.
- **Blistered** ("blisters them"): blistered comes only from major fire (WIKI :62); under the model it lands on the second dehydrate. The only game text about movement is its cure line (CONFIRMED): "Your horribly blistered skin has recovered somewhat, your movement no longer so limited." How it limits movement is not recorded; only time cures it, and AFFLICTION SHOW gives no default time.
- **Water 2, earth 1** ("sets your water to 2 and earth to 1"): the table above, under the one-level model.
- **The mudslide, "par, sli, ano, prone":** the spell gives slickness and prone (WIKI :364). The paralysis, with a short stun Tabethys does not mention, is moderate earth as earth grows 1 to 2; the anorexia is major water as water grows 2 to 3 (WIKI :62). **The earth level decides whether the tree is blocked**: at earth 0 the same cast breaks a limb instead, and at earth 2 it gives cracked ribs. The mudslide also takes water to major, which is what EMANATION water needs next.
- **Vibes and the focus lock:** a focus lock is paralysis (blocks the tree), asthma (smoking), anorexia (eating) and slickness (salves), and "In lieu of Impatience, the user afflicts multiple mental afflictions in the hopes that when the opponent uses Focus it cures something other than anorexia" (kb/raw/guides/lock-types.txt; `.claude/classes/lock_types.md`, Focuslock). Anorexia is cured by "Apply Epidermal To Body" or "Focus Mind" (CONFIRMED) and slickness blocks the epidermal, so FOCUS is their only way out. Hostile vibrations feed it focus-curable afflictions: Disorientation "will cause periodic dizziness" and Creeps "will cause shyness" (WIKI, Crystalism.wiki:296, :213); both are cured by goldenseal/plumbum or "Focus Mind" (CONFIRMED). Oscillate "will periodically give amnesia" (:261), but the game's record gives amnesia no cure at all ("Amnesia makes you forget one action that you try to take."), so it may cost them an action but does not compete for FOCUS. The rotation adds stuttering ("Focus Mind" too), and fulminated turns every successful focus into paralysis. How often a vibration fires is not recorded: the texts say only "periodically" (UNVERIFIED). Their "good chance" is a judgement (PLAYER). `kb/afflictions/locks.md` says FOCUS "picks randomly among mentals" (community-guide confidence); no game text in `kb/` says whether FOCUS cures at random or by priority. Do not confuse VIBES FOCUS (Crystalism: calls your vibrations to you) with the FOCUS cure.
- **Emanate water:** `CAST EMANATION AT <target> WATER`, 100 mana, 2.40 s (WIKI :237-242). It needs major water and clears it: "your target will be given a level of freeze (or have the insulation defence stripped), and will be disrupted along with being afflicted with stuttering." Tabethys leaves out disrupted: "Being disrupted will keep you permanently off of equilibrium.", cured only by Concentrate (CONFIRMED). Their "caloric" is the defence the Magi texts call insulation; HELP 13.7.1 calls the caloric salve a "Cure for cold-based afflictions and defence for some cold attacks." That the two are one defence is inferred (UNVERIFIED).
- **Freeze twice:** "you will first strip the insulation defence if the target has it, then cause the target to shiver, and finally freeze him" (WIKI :304). With insulation already gone, the first freeze gives shivering and the second frozen; the second one's stuttering is moderate water as water regrows (the model). Under slickness none of it can be cured: shivering, frozen and frostbite are all "Apply Caloric" (CONFIRMED). A heat vibration in the room can stop a freeze (WIKI :304).
- **Glaciate:** "This higher order spell will inflict terrible damage upon those that are already frozen." (WIKI :218). Frozen is its only stated requirement. It is damage, not an execute: "glaciate-kills-them-in-one range" is Tabethys's (PLAYER), and `kb/` holds no figure: no AB capture, no logged hit, and no trigger of ours records a glaciate (UNVERIFIED).
- **Hypothermia instead:** on a frozen target it removes "their ability to heal their frozen state" (WIKI :182). The game's record: "Prevents curing the freezing affliction.", cured by "Apply Restoration To Body", NoRandomCure (CONFIRMED). Slickness blocks that salve too, so under the lock it holds them frozen until glaciate is in range.

### Where our offense differs (v4.7.419)
This describes `zz`/`xx`/`vv`/`cc`/`sr`, which v4.7.421 left as they were; `ww` runs the route itself (next section). **Since v4.7.616 `xx`, `vv` and `cc` run Pharaus's routes**, so items 1, 2, 4 and 5 below describe their code before then ("Pharaus's routes"); `zz` and `sr` are as described.

1. **No mode runs the opener.** `zz` (salve) casts magma, bombard, then staffcast scintilla while earth is 2+ and the torso is not calcified. `xx` (fire) and `vv` (water) cast magma, then bombard (`selectFallback`, since burns are 0 and earth is under 2), then shalestorm, then scintilla (P5). `cc` (lock) opens with staffcast horripilation, then (once `staffcast/002` records the water bonds, which it cannot on this user's wrap) magma, bombard, fulminate up to air 3, and emanation air. `sr` (group) comes closest: magma, dehydrate, dehydrate, then **emanation fire at fire 3**, exactly where Tabethys fulminates. In fire and water mode the fire tree refuses fulminate at fire 3 (`fireWillBurn` in `selectBurningSpell`; Resonance Budgeting above).
2. **`vv`'s water mode runs the fire tree.** `setMode` accepts "water" and `vv` sets it, but `selectSpell` branches only for lock, salve and group.
3. **The mudslide gate has no earth test.** P8 casts mudslide on `asthma >= 0.5 and r.water == 2`. Nothing ensures earth is 1, so whether our mudslide brings the paralysis depends on wherever earth happens to be (shalestorm drains it, WIKI :194). Lock mode also mudslides a clumsy target at earth under 2 with no water test. P8 runs before the mode branches, so changing it changes all five modes.
4. **No focus-lock state.** The offense never reads fulminated, never tests for paralysis + asthma + anorexia + slickness together, and never moves to a finisher when they are up; in fire mode the pick after a bonk is conflagrate once burns reach 2 with fire at 2+. A joint-probability helper exists (`getStateProbabilityV3`, `affliction_tracking_core/007`), but none of the three locks in `getLockStatusV3` (`008_V3_Integration.lua`) is this set.
5. **Hypothermia always precedes glaciate.** P7 lays hypothermia on a frozen target first; P3 then casts glaciate only on a target V3 shows frozen AND hypothermic, with water and air at 2+. Glaciate has no health test. Outside the calcified-torso path (P11) the tree casts freeze only on a target already shivering with a broken limb, a burn or a calcification (P10, `countMendingAffs`), and only in fire and water mode, so it never walks a target from insulation to frozen on purpose, and emanation water is only the seventh choice of `selectBurningSpell`.
6. **Vibes are never checked.** `dispatch` reads no vibration state; `mm vibes` only sets the wanted list, and embedding is manual (`evibe`, `vib`). `magi.auto_focus` (`001_Resonance.lua`) is set and read nowhere.

**If it is adopted** (the user's call): a `selectWaterSpell()` branch on the unused water mode leaves fire, salve, lock and group untouched. Key it on resonance, not a step counter, so it re-derives after a cure: magma if not scalded, dehydrate while water is under 2, fulminate at air 0 whatever fire is; mudslide at water 2 + earth 1 inside the branch (P8 is shared); a focus-lock test through `getStateProbabilityV3({"paralysis", "slickness", "anorexia", "asthma"})` (four separate probabilities overstate a joint state while V3 is branching); then emanation water at water 3, freeze until frozen, and glaciate below a health threshold measured from logs, else hypothermia. P8 and P3 sit above the mode branches, so the branch must run before them or they will cast first.

**Tracking for this route at v4.7.420.** The mudslide's paralysis and anorexia lines (`general/022`) and the water emanation (`enamation/002`) survive this user's 119-124-column wrap since v4.7.419, and the water emanation records stuttering. Since v4.7.420 the fire, air and earth emanations (`enamation/001`, `003`, `004`), which this route does not cast, fire on the wrap too (Trigger Architecture). The mudslide's own line (slickness + prone, `021_Spell_Outcomes`) is still an anchored full line, which fits a 119-column row only for names of up to 13 letters, and no test delivers it. Not tracked: the moderate-earth stun, the target's dehydrated, and any glaciate hit. Fulminated's focus-paralysis trigger (`magi_offense_tracking/007`) matches a wording no capture in `kb/` shows (UNVERIFIED); the only captured line like it is the Shikudo nervestrike's, "Horror overcomes the face of <T> as his body locks in paralysis." (kb/raw/logs, Mystor's logs), which 007 does not match.

### The water route (ww, v4.7.421)
`ww` sets mode `waterroute` and dispatches (`magi_things/007_Water_Route.lua`); `mm waterroute` (or `mm route`) sets the mode without attacking, and bare `mm` then shows the route step, the joint lock and the glaciate setting. `selectSpell` (`mage/004_Magi_Offense.lua`) branches to `selectWaterRouteSpell` after P1 (destroy) and P2 (the meteorite shield strip) and BEFORE P3-P8, because P3, P7 and P8 are steps of this route under other gates and P4-P6 would cast in its place. `vv`'s `water` mode runs Pharaus's glaciate route since v4.7.616 (before, the fire tree).

Every pick is read from live resonance and the target as V3 holds it (`waterRoutePick`), never from a step counter, so a cure or a second press re-derives the step:
1. **Frozen:** glaciate if the target's health is unknown or at most `magi.offense.config.glaciateKillAt` (default 100, i.e. glaciate first, Tabethys's usual finisher); otherwise hypothermia first, then glaciate. Hypothermia is not required. **With water or air under 2 it casts FREEZE first** (it grows both): if the player's report is right, a glaciate under 2 is refused round after round; if it is wrong, the freeze costs one round (two from 0 and 0) and still gives damage and the resonance afflictions (#31). The normal order has both at 2 by then. `mm glaciate N|off` sets it (not saved); `off` always lays hypothermia first. Health is trigger 698's stamp for THIS target, at most 30 s old (`targetHPKnown`/`routeTargetHP`), never `getTargetHP`, because `general/001_Assess` writes `targetHealth` from anyone's glance.
2. **Exactly one of paralysis, slickness and anorexia is missing, and `mm overload on`:** `vibe destabilise <vibe> <t> <missing>`, with alarm, reverberation, lullaby or tremors (the ones whose destabilising neither hurts us nor heals them, record 2060). One try per bonk: no row is captured, so V3 does not learn that it landed (#39). The overload uses up its vibration, and no row of ours says so: the next bonk takes it out of `vibes_inRoom` and tries another one. Off by default, saved (`ataxia.settings.magiOverload`), because OVERLOAD must be learned.
   **Slick, not frozen (after the bonk):** one re-fulminate per bonk while fulminated is down (`haveAff`) and the lock is not on; emanation water at water 3; else freeze.
3. **Water 3 before any bonk:** emanation water (the opener rebuilds water to 2).
4. **Opener:** magma if not scalded, dehydrate while water < 2, fulminate at air 0 (at any fire level, unlike the fire tree before v4.7.616).
5. **Earth 0: bombard first** (it makes earth 1 and air +1, with a broken limb and clumsiness). The magma's earth lasts 8.4 to 8.7 s and the four rounds before the mudslide take 7.2 s of equilibrium and the key presses, so one late round loses it, and a bonk at earth 0 brings no paralysis.
6. **Bonk:** mudslide at water 2. At earth 2 or 3 it is cast anyway and echoes once that it brings no paralysis.

**The lock is a JOINT probability** (`focusLockProb`, `getStateProbabilityV3({"paralysis","slickness","anorexia"})`): per-affliction tests overstate a branching state. Asthma is left out on purpose (the opener makes them choose between asthma and fulminated); `mm` shows both.

Tests: `src_new/tests/test_magi_shield_and_lock.lua` (the shield, glaciate at 2 and 2, overload) and `src_new/tests/test_magi_water_route.lua`, which loads the real affliction API, V3, resonance, the offense and the `ww`/`mm`/`vv`/help alias bodies.

### In play: Tabethys's log of a group kill (2026-10-19)
**Source:** `kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt` (PLAYER: their own system's echoes beside game lines; see `kb/raw/logs/README.md`). Tabethys leads Agathon, Ryzant, Valkael and Naxx on the World Tree and kills Kalys, a Serpent. The other three logs the user shared are the same player on Apostate.

| Line | Round (their alias) | Kalys after | What the round gave (their echo + the game line) |
|---|---|---|---|
| :243 | `PVP`: magma | 82% | `Earth: Brokenrightarm`; the game's temperance strip (minor fire) |
| :335 | `PVP`: dehydrate | 80% | the game's fan line; `Fire: Scalded > Burning`, `Water: Frostbite` |
| :420 | `PVP`: dehydrate | 44% | the game's fan line; `Fire: Blistered`, `Water: Stuttering` |
| :547 | `STMPVP`: stormhammer | 51% (after a heartwood vial) | lightning; allies keep hitting |
| :732 | `STMPVP`: stormhammer | slain | "You have slain Kalys." |

What it shows, and what we changed (v4.7.429-430):
- **Resonance grows one level per channelled plane per cast**, for earth, fire and water (was `kb/CONFLICTS.md` #26; PLAYER, from their echoes).
- **A weary dehydrate's stack prints one fan line** (:422). Our `general/015_Dehydrate` counted that stack and `022_Increase_Burning` counted it again; 015 no longer counts it. The FIRST dehydrate (:335-338) is not settled: it printed the fan line AND their `Fire: Scalded > Burning` (from a line they gag, almost certainly moderate fire's "should burn"), so either one stack printed two lines or Kalys was weary from something their tracker missed (#37).
- **A mending prints two lines for one stack** (:412-413): the application, then "The fires consuming Kalys diminish somewhat." `391` and `025` each took a burn; since v4.7.430 only `025` does.
- **Group stormhammer at about 50%** finished a Serpent with allies hitting; `sr` already casts it at 50%.
- **Hidden is hittable.** Both stormhammers that hit (:547, :732) went at a Kalys the room shows "here, hidden" (:525, :706). Both misses ("You cannot see that being here.", :482, :683) came after he had LEFT (the scry at :490 finds him elsewhere). Whether gmcp `Room.Players` lists a hidden player is unknown (#38).
- **What not to copy:** the two stormhammers at a target that had left (the first after a hand swap), and their auto-queue replacing the manual finisher.

Found on the same path and fixed in v4.7.429:
- `magi.storm.selectTargets` (`mage/005`) puts our target in slot 1 whenever gmcp lists it, enemied or not, matching the name in any case (v4.7.430); with nobody else to hit it casts at our target even when gmcp does not list it, and lets the game decide (v4.7.430), so the kill round is never empty. `fire()` sends the full round (`magi.offense.buildRound`: stand, staff and shield, the cast, assess).
- `698_Assess` and `703_HYENA_SCENT` called `magi_setDestroy`, which nothing in `src_new` defines (only the retired `levi_test_project`): every Magi assess threw.
- `ataxia_Players_Update` (`update_stuff/001`): a player leaving whom `ataxia.playersHere` did not hold removed the LAST name, often our target (v4.7.430).
- `general/001_Assess` and `014_Temperance` record only our target.

**Copied from their display** (`mm echo [on|off]`, default on, not saved): `You: <Spell> -> <Target>` once per round queued (`magi.offense.castEcho`, `mage/004`; the same round pressed again within 2 s prints nothing, and it prints when the round is queued, not when it lands); `<Plane>: <Stage> -> <Target>` for every resonance that lands on our target (`resoEcho`, from the 13 call sites in the 12 branches of `022_Resonance_Afflictions` and from `014_Temperance`), and `Fire: Burning N/5` on the fan line (`022_Increase_Burning`); and a stage word on the Magi prompt, `Target: Burns 2 [burn 2/5]` (`stageWord`). Since v4.7.430 the word is NAMED FROM THE SPELL `pickSpell` picks, the side-effect-free half of `selectSpell`, so it cannot disagree with the round (v4.7.429 re-implemented the tests and drifted: in group mode it said "storm" over a P7 hypothermia). Words: destroy, shield, storm, glaciate, hypothermia, bonk (mudslide), calcify (scintilla), emanate <plane>, conflagrate, freeze, shalestorm, scald (magma on an unscalded target), burn N/5, build, or the water route's step. The prompt's burn count is `liveBurns()`, the count the next round reads (no burning in V3 reads 0). Tests: `src_new/tests/test_magi_tabethys.lua` (26).

### Open questions (kb/CONFLICTS.md)
- **The fan line (#37):** does it print beside moderate fire's "should burn" on a scalded target (then that stack counts twice), on a dehydrate at a target that is NOT weary (then every such dehydrate counts a phantom burn), and for the other burn sources (firelash, meteorite, firestorm, major fire, efreeti, fire emanation)?
- **A hidden player in gmcp (#38):** does `Room.Players` list one? Stormhammer orders its targets from that list.
- **Resonance per cast: ANSWERED by our logs** (2026-12-01_091132 and 2026-12-02): each cast raises every plane it draws on by one level, air too ("You are now moderately resonant with the Elemental Planes of Air and Earth." after a pure meteorite at air 1 and earth 1, 09:13:07.258). Still unseen: fulminate, freeze and the emanation of water.
- **Glaciate's kill range:** capture AB ELEMENTALISM GLACIATE, and log glaciate hits with the target's health before and after.
- **Vibe interval:** log a disorientation or creeps vibration's affliction lines with timestamps.
- **The xMagi glaciate gate:** recover `xMagi.lua` or ask Tabethys what xMagi gated glaciate on.

---

## Meteorite Shield Breaking

`magi.offense.selectMeteorite()` (P2). The spell: `CAST METEORITE AT <target> <FLAMING|FROZEN|PURE> [4-10]`, 2.40 s of equilibrium (OURS 1.87 s), reaches a shielded target; "If no shield is present when the meteorite resolves then the spell will fail, otherwise the shield is broken and an effect is conveyed": flaming a level of ablaze, frozen a level of freeze, pure a random broken limb (record, `kb/raw/abadmin/elementalism_meteorite_3273.txt`).

**What our 8 casts did (our logs, `kb/raw/logs/ours/2026-12-01_091132_Aegoth.log` and `2026-12-02_105932_Aegoth.log`):**
- **The cast itself grows resonance, through a shield too.** Air and the plane of the variant go up one level each at once, with their afflictions: 15 of the 15 planes that were not at their cap. Two examples: 09:13:05.375 asthma + blistered, 11:04:11.732 sensitivity + blistered, both on a target whose shield was up. The record does not say this.
- **The landing rows are too wide for one row** (122 to 128 columns with a name of seven letters, so the game wraps them). The patterns of `general/024_Meteorite` stop at "in an explosion" since v4.7.563; before that they wanted the whole row, so the pure one can never have matched.
- **It lands 3.4 to 4.0 s after a "4"** (6 answers). One of the 8 found a shield (11:04:15.472), 5 found none because an ally or an earlier meteorite had broken it, and the last 2 gave no row because Dunn had died.
- So a second meteorite while the first is in flight is not a lost round: the route holds nothing for one in flight.

**The rule:**
1. **A kill waits behind the shield: `cast erode at <t> maintain`.** It breaks the shield at once, 2.50 s of equilibrium (record 715; about 1.95 s for us, not yet measured in PvP). The kills: destroy (conflagrated and under `destroyThreshold`; a shield blocks DESTROY, record 3257, so P1 waits for the strip), stormhammer range (25%, 50% in group mode), P3's glaciate, and in the water route a slick or frozen target.
2. **Else a meteorite that grows a plane.** `ww`: frozen while water is under 2, pure at earth 0 on a scalded target, flaming while fire is under 3. `zz`: pure while earth is under 3. All modes after that: flaming at fire 1-2, pure while earth is under 3 (or the torso is calcified and air can grow), frozen while water is under 3.
3. **No plane can grow: erode.** MAINTAIN keeps the resonance (WIKI :74).

`general/024_Meteorite` notes whom each cast is for (`ataxiaTemp.magiMeteors`), because the "no wards are found" row names nobody: a target change in the 4 s does not take the new target's shield. A pure one records no limb: its row names none.

---

## Shalestorm + Scintilla Automation

**Key insight from Tabethys (xMagi author)** (this dossier's attribution; who wrote xMagi is recorded three ways, see Tabethys's core rotation. The claim is in neither `kb/raw/players/magi-tabethys-2026-10-12.txt` nor the wiki, so it is UNVERIFIED: see the Scintilla row): Scintilla creates a spark that only ignites when the target takes OTHER damage. Shalestorm provides constant automatic damage → guarantees spark ignition. This makes scintilla essentially "free" calcify pressure whenever shalestorm is running.

**Implementation**: When shalestorm is active, salve and group mode auto-cast `staffcast scintilla` at priority 5 (`scintillaReady`), after the shield strip and before the emanations. `xx` path 1 casts it once per shalestorm: the spark line (`magi_offense_tracking/010`) after the storm's start line (023) is that one (Pharaus: "scintilla (with immolation)"; plan S). `vv`, `cc`, `ww` and `xx` path 2 do not (v4.7.616).

**Conditions**:
- `st.shalestorm` — shalestorm must be running (guarantees ignition)
- `not st.calcifiedTorso` — don't waste if already calcified
- `not st.scintillaSpark` — don't re-cast if spark is already pending (4s timer)
- `r.earth >= 2` — need moderate+ earth resonance
- `burns < 5`, and not `burns >= 2 and fire >= 2` — so a conflagrate can go out instead

**Scintilla mechanics**:
- Phase 1: `staffcast scintilla at <target>` → applies spark (4s timer)
- Phase 2: If target takes ANY damage during spark window → ignition → burning + burns++
- Shalestorm's periodic earth damage auto-triggers phase 2

Salve mode's scintilla branch (earth>=2) fires even WITHOUT shalestorm. Lock mode casts no scintilla since v4.7.616 (Pharaus's MagiLock has none).

---

## Configurable Utility Abilities (Artefact-Dependent)

Free-action abilities that can be prepended to the attack queue. Require specific purchased artefacts — **default OFF**.

### Arachnideye Trample
- **Command**: `arachnideye trample <target>`
- **Effect**: Knocks target prone + disorientation
- **Gate**: Only fires when target is NOT already prone
- **Toggle**: `mm arach` or `mm arachnideye`
- **Config**: `magi.offense.config.useArachnideye`

### Webbomb
- **Command**: `webbomb <target>`
- **Effect**: Entangles + grounds target (prevents flight escape)
- **Gate**: Only fires when target is NOT already entangled
- **Toggle**: `mm web` or `mm webbomb`
- **Config**: `magi.offense.config.useWebbomb`

### Implementation in buildRound() (`sendAttack` and the stormhammer both use it since v4.7.429)
```lua
-- The utility prefix goes before the two wields. A round that is queued ahead of the recovery has neither.
-- Example output: "arachnideye trample Targname::wield left <staff>::wield right <shield>::queue addclearfull freestand <spell>::assess Targname"
if magi.offense.config.useArachnideye and not haveAff("prone") then
  prefix = "arachnideye trample " .. target .. sep
elseif magi.offense.config.useWebbomb and not haveAff("entangled") then
  prefix = "webbomb " .. target .. sep
end
```

---

## Offensive System Architecture

### Namespace
```lua
magi.offense = {
  state = {         -- runtime combat state
    mode = "fire",
    burns = 0,
    conflagrated = false,
    scalded = false,
    scaldedTimer = nil,
    calcifiedTorso = false,
    calcifiedSkull = false,
    shalestorm = false,
    scintillaSpark = false,
    scintillaTimer = nil,
    firestorm = false,
    hypothermia = false,  -- unused: read by nothing since v4.7.419 (P3, P7, status read V3), set by nothing since v4.7.420
    frozen = false,
    shivering = false,
    partyrelay = true,
    debug = false,
  },
  config = {        -- not saved; since plan S the defaults are MERGED into the table a reload finds, so a value set
                    -- in the session survives a reload (a changed default needs a new key). The full list: _cd in 004
    destroyThreshold = 35, destroyMaxAge = 8, destroyFreshAt = 40, destroyFreshAge = 2,
    stormhammerThreshold = 25,
    scaldedDuration = 20,
    glaciateBelow = 60, lockEarthBelow = 55, torsoUncuredAfter = 10, calcifyWindow = 8,
    variantAfterBurnCures = 1, efreetiHoldFor = 10, efreetiRemindAfter = 30, planeRefreshAfter = 6.25,
    setupFirelashWithin = 10, lockGiveUpAfter = 12,
    killMaxAge = 8, salveShort = 0.92, burnCureExpire = 20, glaciateStallWindows = 2, stormhammerRetryAfter = 10,
    useArachnideye = false,
    useWebbomb = false,
  },
}
```
`st.hypothermia` is dead: its only writer, `magi_offense_tracking/005`, dropped it in v4.7.420. It still has a default in `004_Magi_Offense.lua` (`_sd`, :57) and is still cleared by `magi.offense.reset()` (:169), and two comments there still say 005 sets it (the default's own at :57, and P3's at :241-242); all of these go in a later tidy-up.

### Decision Tree Priority (selectSpell)
```
1.  DESTROY — conflagrated + no shield + a reading of THIS target: 40% or less at 2 s old or less, under 35% at 8 s or less (destroyHealth)
2.  SHIELD STRIP — erode when a kill waits behind the shield, else a meteorite (Meteorite Shield Breaking). vv and cc:
    erode also for a frozen target and in vv's salve window
    THE ROUTES WITH A SELECTOR OF THEIR OWN (they run their own versions of P3-P8, in their own order):
      ww → selectWaterRouteSpell (Tabethys)
      xx → selectFireRoute, vv → selectGlaciateRoute, cc → selectLockSpell (Pharaus, v4.7.616; "Pharaus's routes")
    Salve and group mode only, from here:
3.  GLACIATE — frozen + hypothermia (both V3 >= 0.5) + water>=2 + air>=2
4.  STORMHAMMER — HP <= 25% (stormhammerThreshold)
5.  SHALESTORM+SCINTILLA — scintillaReady: shalestorm up + earth>=2 + no calcified torso + no spark + burns<5 + not (burns>=2 and fire>=2)
6.  EMANATION EARTH — earth==3 + (no calcified torso + (frostbite OR burns>1 OR shivering OR insulation down)), or a torso not cured (torsoUncured, v4.7.616)
7.  HYPOTHERMIA — frozen + not hypothermic (both V3) + water>=2 + air>=2
8.  MUDSLIDE — asthma>=50% + water==2 (no earth test)
    salve / group sub-trees
```
P9-P13 (magma, the P10 freeze, the calcified path, the burning sub-tree, shalestorm and the fallback) ran only in fire
and water mode, and were deleted in v4.7.616 with `selectBurningSpell`, `selectFallback` and `countMendingAffs`.

**Artefacts and the kill numbers (2026-11-13).** DESTROY is a game execute (a conflagration and 40% health or less, WIKI), so no artefact moves it; our 35 is a margin for an old ASSESS. STORMHAMMER's 25% (P4) and the group's 50% are damage finishers. The 25% came with the first script (31595ff4, 2026-03-10) with no log; the 50% matches Tabethys's group kill (ANOTHER PLAYER). Our Collar of Agatheis (+20% magical, reference size) and Stygian pendant can move both, but neither number counts them. Change them only from our own measured kill hits: `docs/my-artefacts.md`, "The damage-kill thresholds".

### Mode-Specific Sub-Trees

**Fire, water and lock mode** (`selectFireRoute`, `selectGlaciateRoute`, `selectLockSpell`): Pharaus's routes, in
their own section and in Kill Routes above.

**Salve Mode** (`selectSalveSpell()`):
1. Emanation earth at cap
2. Magma for scalded (if not scalded)
3. Scintilla at earth>=2 + !calcifiedTorso
4. Build earth (bombard) if earth < 3
5. Emanation fire at cap
6. Fallback: dehydrate

**Group Mode** (`selectGroupSpell()`):
1. Stormhammer at HP <= 50% (higher threshold for group)
2. Emanation fire at cap
3. Emanation earth at cap
4. Shalestorm (if not active + earth >= 2)
5. Magma (if not scalded)
6. Fallback: dehydrate

**The burning sub-tree** (`selectBurningSpell`) was deleted in v4.7.616: `xx` runs Pharaus's fire path.

### Key Files
| File | Purpose |
|------|---------|
| `scripts/.../mage/001_Resonance.lua` | Creates `magi` table; `get_resonance()` reads charstats into `magi.resonance` (zeroes first, any-case key match since v4.7.419; key format UNVERIFIED) |
| `scripts/.../mage/004_Magi_Offense.lua` | Unified offense system (dispatch, decision tree, all modes) |
| `scripts/.../mage/005_Stormhammer_Targeting.lua` | Smart multi-target stormhammer with city filtering. Our target goes in slot 1 when `targetInRoom()` (any case), or alone when nobody else qualifies; `fire()` sends `magi.offense.buildRound` (v4.7.429-430). Self-exclusion compares `person ~= gmcp.Char.Name.name` (v4.7.98 fix — `gmcp.Char.Name` is a `{name, fullname}` object; comparing the whole table never matched, so the caster could be auto-targeted) |
| `triggers/.../general/015_Dehydrate.lua` | Dehydrate landing line: nausea + weariness on a clean target; nausea on a weary one; the next freeze stage (insulation strip, shivering, frozen) on a nauseous one. The burn a weary target takes is counted by the fan line (`022_Increase_Burning`), not here, since v4.7.429. Since v4.7.419 it no longer records frozen on a weary target |
| `triggers/.../general/021_Spell_Outcomes.lua` | Spell success detection (magma, dehydrate cast, fulminate, bombard, firelash, mudslide). Fulminate adds no burn since v4.7.419. Every pattern is an anchored full line; the longest, mudslide (slickness + prone), is 106 columns plus the name, so on a 119-column wrap it matches names of up to 13 letters (18 at 124) |
| `triggers/.../general/021_Freeze.lua` | One freeze stage per line: insulation strip (`nocaloric`), shivering, frozen. With frostbite and insulation, the strip AND the next stage, then frostbite is erased (AFFLICTION SHOW frostbite). No weariness/nausea since v4.7.419. Which spell prints its line is UNVERIFIED (see Trigger Architecture) |
| `triggers/.../general/022_Resonance_Afflictions.lua` | Resonance effects by plane and level (minor fire is most likely `014_Temperance`). Since v4.7.419 the long lines match an opening fragment, and where the name falls past the wrap it is read from the next row (`withName`); the name check stays |
| `triggers/.../general/023_Shalestorm.lua` | Shalestorm state tracking with anti-illusion guard |
| `triggers/.../general/024_Meteorite.lua` | Meteorite shield-break variant detection: erases `shield`; flaming also records burning and burns +1, frozen one level of freeze (`magi.offense.freezeLevel`, shared with `021_Freeze`), pure no limb. The cast row notes whom it is for. On the `check_wrap` allowlist: its three strike patterns are anchored full lines of 116-122 columns with a one-letter name, so on a 119-124 wrap they match only short names. But the flaming one matched Xylarys, 123 columns in one row (our log, 2026-12-02 11:04:15.472), so the wrap was not on then. The no-wards row is short and clears `shield` too |
| `triggers/.../general/025_Burns_Tracking.lua` | Efreeti +1 burn; the fires-diminish line -1 (at 0 it erases burning and clears `conflagrated`); the conflagration tick sets `conflagrated`. Its firestorm pattern only echoes in debug: `004_Firestorm_tick` counts firestorm burns. Every source of the counter: fire route, pipeline step 2 |
| `triggers/.../general/026_Calcify.lua` | Calcified torso/skull detection and fade. Its first pattern is the earth emanation's whole line, anchored (why it is on the `check_wrap` allowlist): it cannot match on this user's wrap, and on a screen wide enough for the whole line it relays `<target>: Emanation Earth` beside 004's `<target>: Emanation Earth (calcifying)`, two relays for one cast. Its skull line is also matched by `002_Calcify_Head_Finish`, which erases `calcifiedskull` (and adds 100.01 head damage) where 026 records it; which wins depends on the order Mudlet runs the two |
| `triggers/.../enamation/001-004` | Emanation fire/water/air/earth triggers. Each matches an opening fragment and reads the target's name once the sentence has closed, so all four fire on this user's wrap (water since v4.7.419; fire, air and earth since v4.7.420). What each records: Trigger Architecture |
| `triggers/.../magi_offense_tracking/001, 005-016` | Staffcast lightning/stupidity/freeze, hypothermia (005), plague both legs, fulminated paralysis (007), transfix, scintilla, deepfreeze, erode, party target priority |
| `aliases/.../magi_things/006_Magi_Mode.lua` | `mm` mode-switch + utility toggle alias |
| `tests/test_magi_tabethys.lua` | 26 tests (v4.7.429-430): the stormhammer slot-1 and alone rules, the full round, the name checks, one mending = one burn, the room list, the echoes and the stage word |
| `tests/test_magi_pharaus.lua` | 64 tests (v4.7.616, plan S and its two reviews): Pharaus's routes through the real V3, offense, aliases, `enamation/004`, `general/021`, `023`, `025`, `magi_offense_tracking/010`, `393` and `mage/001`, with a model of the game that walks `xx` (both paths, with and without an efreeti), `vv` (the torso cured, and not; and a target that keeps insulation up by SSC and calorics between freezes) and `cc` (Pharaus's routes, the theorycraft table) |
| `tests/test_magi_tracking.lua` | 25 tests (v4.7.419, +2 in v4.7.429: dehydrate + fan line = one burn), through the triggers' real patterns. 022's twelve lines and the water emanation (002) are delivered whole and wrapped at 100/119/124 columns, for a 7- and a 12-letter name; 021_Freeze, 015 and the Fire Lord's 493 on one 100-column row (their lines fit); in 021_Spell_Outcomes only fulminate (every width) and firelash (whole). Its magma, bombard, mudslide and dehydrate-cast patterns are untested. Also covered: the P3/P7 order, `mm` status, `get_resonance` |
| `tests/test_magi_emanations.lua` | 13 tests (v4.7.420), through the triggers' real patterns. The fire, air and earth emanation lines, rebuilt from the old patterns (no capture exists), with two staff wordings and a 7- and a 12-letter name, are delivered whole and wrapped at 100/119/124 columns: each fragment matches its own emanation only, on row 1 only; the body records on the closing row, for our target only; a sentence that closes without the name leaves no reader armed; and the old folded patterns match no wrapped row (the bug). Also: what each records, 005's four afflictions without the latch, and a last test through the real V3 (007, 008), 017 and the salve trigger 391, where no burning may outlive two body mendings after a fire emanation. That test fails if 001 gives V3 two burnings |

### Trigger Architecture
- **`general/`**: 001_Assess (target health, read by `getTargetHP()`, which no kill decision reads since the plan S review; our target only since v4.7.429), 014_Temperance (most likely minor fire, by its wording; records `notemperance` for 17 s, a figure with no source; our target only since v4.7.429), 015_Dehydrate, 019/020 Conflagrate, 021_Spell_Outcomes (unified), 021_Freeze, 022_Resonance_Afflictions, 022_Increase_Burning, 023_Shalestorm, 024_Meteorite, 025_Burns_Tracking, 026_Calcify, firestorm (003-005), transfix (009-011). Firestorm's cast line (`005_Firestorm_up`) is an exact-match pattern of 135 columns folded across two YAML lines, so on this user's wrap it never fires: the first tick (`004_Firestorm_tick`) sets `magi.firestorm` instead, and the `firestorm` mark 005 would put on the target is never recorded
- **`magi_offense_tracking/`** (001, 005-016): staffcast and spell outcomes (see Key Files). Cast lines (v4.7.532, display only, `tests/test_magi_cast_highlights.lua`): 022 (stormhammer, with the kite call) paints the cast row and the target rows and echoes `<< STORMHAMMER: a, b, c >>`; 024 paints every `You point .+ staff.* at` line (its `<< STAFFCAST: ... >>` echo was removed in v4.7.534 at the user's word; the stormhammer echo stays); 038 paints both lines of an elemental surge, white on firebrick; 041 and 026 paint a lost reflection, white on magenta (v4.7.576); 023 stays the kite's horripilation line. The quake cast line (021) and the four Evocation proc lines (020 Fire, 027 Earth, 029 Water, 035 Air) are painted chartreuse bold like the other AoE boon procs (Cleave splash, Timequake), after their clock and count, so a failed paint cannot skip them (the maintainer, 2026-12-04: "This needs to be highlighted like the rest of the AOE boons"; `tests/test_magi_evocations.lua`). Captured first-person (ours, 2026-11-28, `kb/raw/live/`): stormhammer at three denizens and horripilation at a denizen; scintilla, immolation and the other crystals have NO first-person capture (painted like any other; the spell was never named once the echo went). Resonance afflictions live in `general/022`, emanations in `enamation/`. 005 (our hypothermia line) calls `tarAffed` for hypothermia, frozen, shivering and nocaloric, on our target only (`isTargeted`). V3 takes `frozen` through its own freeze chain (`applyFrozenInteractionV3`, `affliction_tracking_core/007`), one step per application: if it believes a caloric defence up it strips that and records nothing more; otherwise it records shivering when it does not already believe the target shivering (30%), and frozen only when it does. 005 sends frozen BEFORE shivering, so our hypothermia line adds frozen to V3 only on a target V3 already believed shivering and without a caloric defence; anywhere else V3's frozen belief stays as it was (`tAffs.frozen` is set, but P3 and P7 read V3). The offense's own hypothermia (P7) is cast only at frozen >= 0.5, so V3 keeps that frozen. A hypothermia the offense did not choose (typed by hand, say), at a target V3 did not believe frozen, can leave V3 with hypothermia and shivering and no frozen, although the line proves frozen (hypothermia needs a target "already frozen", WIKI :182), and P3 then will not glaciate until a later freeze records frozen. Since v4.7.420 005 no longer sets the `st.hypothermia` latch: nothing has read it since v4.7.419, and it outlived the target's cure, since only a target change or `mm reset` cleared it.
- **`enamation/`** (001-004): emanation triggers, all four of which fire on this user's 119-124-column wrap. Every emanation line is wider than that (about 150-180 columns with an ordinary name), so each trigger matches an opening fragment of 67-84 columns and highlights that row cyan, then joins as many following rows as it needs (`tempLineTrigger(1, 1, ...)`, at most two) until the sentence has closed, and reads the target's name from the joined text. The name check stays (`tgt == target`): every row of our own cast is highlighted, whoever it hit, but only a cast at our target records. Water (002) has worked this way since v4.7.419, and fire (001), air (003) and earth (004) since v4.7.420. Before, those three were full-line patterns folded across two YAML lines, 135-144 columns even with one-letter names, which `tools/check_wrap.py` cannot see (kb/CONFLICTS.md #2), so none of them ever fired on this wrap. In fire, air and earth the name sits mid-sentence, so it is read with the old pattern's tail (fire: `staff to point at (%w+) and unleash a stream of searing flame%.`). Each fragment is the start of the old pattern and each tail its end, so on a wide screen they accept every line the old patterns accepted (fire and earth also a staff described in more than one word), and if the real tail differs from the old pattern nothing records, as before; no emanation line is captured in `kb/raw`, so the fragments and tails are the old patterns' words. Only air's fragment names the staff, as `an? \w+ staff` (one word before "staff", as the old pattern had); fire's and earth's stop before it. On our target each records:
  - **Water (002):** the freeze stage (insulation strip `nocaloric`, shivering, or frozen), disrupted and stuttering.
  - **Fire (001):** two burns on the offense's counter (capped at 5, mirrored to `tburns`), ONE `tarAffed("burning")`, the relay and the `[n/5]` echo. The wiki's two ablaze stacks go to the counter, and V3 is given one, on purpose (next bullet).
  - **Air (003):** paralysis and dizziness, and since v4.7.420 asthma as well when V3 already believed the target dizzy before this cast (`haveAff("dizziness")`, V3 >= 30%), from the wiki's "If they already have dizziness, they will be given asthma instead" (WIKI :242). The relay then reads `(Paralysis + Asthma)`. Dizziness is recorded either way, since a dizzy target keeps it, and a false dizziness belief gives a phantom asthma (002's freeze ladder has the same exposure). The wiki's short stun is not recorded: no duration is given, stun is not in the game's AFFLICTION LIST, and nothing reads a target's stun.
  - **Earth (004):** `magi.calcifying_head = true`, the relay `<target>: Emanation Earth (calcifying)`, and since v4.7.616 `calcifiedtorso` in V3 with the time the calcification started (`magi.offense.noteCalcify`; Pharaus's routes read it). Our log shows no `026_Calcify` torso line after an earth emanation that hit (2026-12-02 Harkon.log 10:50:33.904), so this line is the record; the target's restoration to the body erases it (393). The flag says head where the wiki says TORSO (WIKI :242), and nothing reads it (the skull line clears it, in 026 and `002_Calcify_Head_Finish`).
- **Why V3 holds one of the fire emanation's two stacks** (a known gap since v4.7.420, handed to the V3 core). V3 raises its burning level by one per application (`applyAffV3`, `affliction_tracking_core/007`, capped at 5). A body mending cures burning only while that level is 1 or less (`onSalveCureV3`), and sets the level back to 0 only when burning was the one body-salve affliction it could cure; when it cures something else, or cures burning in one branch of several, the level stays. Nothing lowers a higher level: `erAff` leaves it (025's erase when its counter reaches 0 among them), and only a full reset of the tracker (`resetStatesV3`: a target change, the target's death, a disconnect, among others) clears it. A second application would therefore leave a burning that outlives every mending. The price of one: after a single body mending (391) on a target whose only body-salve affliction was the emanation's burning, V3 reads no burning and `selectSpell`'s stale-state check zeroes `st.burns`, while a stack may remain. The rule bites burns from every spell: any two burning applications on one target leave V3 a burning that no mending clears, unless in between a body mending cured the first as the only body-salve affliction it could cure. So a burn already on the target when the emanation lands has the same result. The game's records describe ablaze as cured stack by stack: conflagration ends by "curing all stacks of the ablaze affliction present upon you", and "ablaze may not be cured below the intensity of the pyre's own stacks" (AFFLICTION SHOW conflagration and pyre, CONFIRMED); how many stacks one mending removes is not stated (UNVERIFIED). Recording both stacks waits on V3 counting a mending down one level; `test_magi_emanations.lua`'s last test guards it (kb/CONFLICTS.md, "Ablaze stacks in the tracker").
- **`staffcast/`**: 001 water bonds off; 002 water bonds on, recording `waterbond` for 15-45 s by how cold the target is (the Glacial crystal's durations, WIKI Artificing.wiki:82), though it tests `tAffs.shiving`, a misspelling, so the 35 s shivering case never applies; 005 "Immolation Staff", whose pattern is a scintilla staffcast line, sets `timmolation`, which nothing reads. **002 and 005 are folded full-line patterns, 134 and 127 columns with one-letter names, so on this user's 119-124 wrap they cannot match** (kb/CONFLICTS.md #2). Until v4.7.616 lock mode's first branch cast horripilation until V3 showed waterbond, blistered, paralysis or anorexia, so on a wrapping screen `cc` kept casting it; Pharaus's lock casts no horripilation.
- **`vibes/`**: vibration listing and the `evibe` embedding chain
- **Uncaptured lines with open questions.** Apart from the two cast lines in `kb/raw/live/` (2026-11-28: stormhammer, horripilation), no Magi trigger line of OURS is captured in `kb/raw`; Tabethys's log (`kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt`) holds some game lines (the dehydrate, fan, temperance, stormhammer and diminish lines) and gags the resonance ones. Two matter: (1) `021_Freeze`'s `^You rip the heat from (\w+)\.$` is called FREEZE, but the file was "Dehydrate - Frozen" until b48b6603 and `021_Spell_Outcomes`' comment still lists it as a dehydrate outcome; if it is dehydrate's freeze stack, one dehydrate on a nauseous target advances the freeze ladder twice (015 + 021). (2) the fan line: settled for a weary dehydrate in v4.7.429 (one stack, one line, counted once), open for the other sources (#37). Settle (1) by logging one FREEZE and one DEHYDRATE on a nauseous target (kb/CONFLICTS.md #30). Three more since v4.7.420: (3) the fire, air and earth emanation triggers read tails taken from their old patterns (air's, `picking up (%w+) and dashing them violently about before casting them back to the ground%.`, is the longest), which only a capture of each emanation, wrapped, can confirm; (4) whether the earth emanation prints `026_Calcify`'s torso line; (5) 025's fires-diminish line DOES print after a body mending (Tabethys's log :412-413), so since v4.7.430 391 no longer lowers the counter. (3) and (4): kb/CONFLICTS.md, "What the fire, air and earth emanations print"; (5): "Ablaze stacks in the tracker".

### Key Trigger Patterns
- **Burns tracking**: Counter 0-5, `magi.offense.state.burns` + backward-compat `tburns` global. Every trigger that raises, lowers or zeroes it is listed in the fire route's pipeline step 2
- **Fulminate smart chain**: fulminated → epilepsy → paralysis (state-based via `haveAff()`)
- **Scintilla**: Two-phase — spark (4s timer) then ignition (burning + burns++)
- **Scalded**: `ataxia_tarAffTimed("scalded")` (20 s on the shared target clock, `017_Affliction_Management.lua`) plus the offense's own 20 s `st.scalded` timer (`magi.offense.setScalded()`), from the magma line (021_Spell_Outcomes) or moderate fire on an unscalded target (022)
- **Blistered**: `ataxia_tarAffTimed("blistered", 15)` from major fire (022, v4.7.419). The 15 s has no source: AFFLICTION SHOW gives blistered no default time
- **Calcified torso**: Trigger-based clear (026_Calcify fade pattern), not timer-based
- **Erode**: Multiline trigger (015_Erode, `conditonLineDelta: 3`) parses defense name from followup line and erases `shield` regardless. Its name map holds caloric but neither insulation nor temperance (the wiki's ERODE list: shield, chargeshield, insulation, temperance, WIKI :74), and it records no `nocaloric`, the offense's insulation-down flag, for any of them. Which word the strip line prints is UNVERIFIED
- **Freeze**: 021_Freeze.lua — one stage per line (strip, shivering, frozen); frostbite + insulation records the strip and the next stage
- **Long lines**: a pattern must fit on one wrapped row (CLAUDE.md, v4.7.351). 022 and all four emanation triggers match an opening fragment and read a name that falls past the wrap from the following rows with `tempLineTrigger(1, 1, ...)`, at most two more rows (022 and water v4.7.419; fire, air and earth v4.7.420). Where the name sits mid-sentence (fire, air, earth), the rows are joined until the sentence closes and the name is read with the old pattern's tail
- **Emanation triggers**: an opening fragment, the name read from the closed sentence, and the target check kept (`tgt == target`); no staff name is hardcoded (only air's fragment names the staff, as `an? \w+ staff`). What each records, and why the fire emanation gives V3 one burning: Trigger Architecture

### Commands
| Alias | Action |
|-------|--------|
| `zz` | `magi.offense.setMode("salve"); magi.offense.dispatch()` (`152_First_Attack`) |
| `xx` | `magi.offense.setMode("fire"); magi.offense.dispatch()` |
| `vv` | `magi.offense.setMode("water"); magi.offense.dispatch()`. Pharaus's glaciate route since v4.7.616 (before, the fire tree) |
| `cc` | `magi.offense.setMode("lock"); magi.offense.dispatch()`. Pharaus's MagiLock since v4.7.616 |
| `sr` | `magi.offense.setMode("group"); magi.offense.dispatch()` |
| `srr` | Stormhammer direct fire: `magi.storm.selectTargets()` + `magi.storm.fire()`, or a plain `cast stormhammer at <target>` if the storm module is missing (`157_Scytherus`) |
| `mm` | Show full status (mode, resonance, burns, scalded, calcify, shalestorm, hypothermia, frozen, arach, web). Hypothermia and frozen are read from V3, as P3 and P7 read them (v4.7.419; hypothermia used to include the `st.hypothermia` latch, which outlives a cure) |
| `mm fire/water/lock/salve/group` | Set mode (no dispatch) |
| `mm debug` | Toggle debug echo |
| `mm vibes` | Set the wanted vibration list to the default PvP eight. Embeds nothing: use `evibe` |
| `mm reset` | Reset all offense state |
| `mm arach` / `mm arachnideye` | Toggle arachnideye trample prefix |
| `mm web` / `mm webbomb` | Toggle webbomb prefix |
| `mm storm` | Cycle the stormhammer target mode (city / all / priority). In every mode our target goes in slot 1 when gmcp lists it in the room (v4.7.429) |
| `mm overload [on\|off]` | The water route's OVERLOAD step (default off, saved). Turn it on when OVERLOAD is learned |
| `mm echo [on\|off]` | Toggle the compact echoes (`You: <Spell> -> X`, `<Plane>: <Stage> -> X`) and the prompt's stage word (v4.7.429, default on, not saved) |
| `evibe` | Embed the wanted vibrations not already in the room, one at a time |
| `vibe <name>` | Add or remove one vibration in the wanted list |
| `vib` | Embed a fixed five: dissonance, disorientation, creeps, plague, harmony |

### Dispatch Guard Chain
```
1. Class check (gmcp.Char.Status.class == "Magi")
2. Balance + equilibrium gate. With 0.8 s or less to go (config.queueAhead) and the staff and the shield in hand, the round is
   queued ahead instead (v4.7.559). Not while a lock-breaker waits for the same equilibrium. A second press ahead replaces the
   first one, but not in the last 0.25 s: it would arrive after the first one fired, and cast once more.
3. The last round went out under 0.4 s ago at the same target: hold (v4.7.559)
4. Aeon check
5. Target validation
6. Update resonance from GMCP
7. Sync firestorm state from legacy global
8. selectSpell() → sendAttack()
```

### sendAttack() Flow
```lua
-- Output format (v4.7.559), `::` is the client's separator, so each part is one command:
-- [utility_prefix::]wield left <staff>::wield right <shield>::queue addclearfull freestand <spell>::assess target
-- prone:          ...::queue addclearfull free stand::queue add freestand <spell>::assess target
-- queued ahead:   queue addclear freestand <spell>::assess target   (the other queues stay: a shield, a cure)
```
**Why the spell is the queue entry (2026-12-02).** The old line was `queue addclearfull freestand stand::...::<spell>`. The client
splits it, so only `stand` was queued and the spell went out bare. Paralysed, the game refused it; prone, the queued `stand` never ran,
because a `freestand` entry waits until we stand. **A pick is not a cast:** a queued spell can be replaced, so a fact about what we
cast is stamped on the cast line (the water route's one re-fulminate, `general/021`). The measured gain of a queued spell:
`kb/mechanics/balance-and-queueing.md`, "A spell that waits in the queue loses no time". Tests: `test_magi_group_rounds.lua`.

### Backward Compatibility
Old function names still work via wrappers:
- `MagiMain()` → fire mode dispatch
- `MagiLock()` → lock mode dispatch
- `MagiWaterFocus()` → water mode dispatch (Pharaus's glaciate route since v4.7.616)
- `MagiFireNew()` → fire mode dispatch
- `MagiSalveFocus()` → salve mode dispatch

Legacy globals: `tburns`, `tfirelash`, `timmolation`

### V3 Affliction Tracking Integration
| Helper | Purpose |
|--------|---------|
| `magi.offense.hasAff(aff)` | Routes to `haveAff()` → V3 at 30% threshold |
| `magi.offense.getAffProb(aff)` | Routes to `getAffProbabilityV3()` (0.0-1.0) |
| `magi.offense.hasShield()` | V1 fallback for rebounding+shield (GMCP timing gap) |
| `magi.offense.targetShielded()` | V1 fallback for shield only |

### Target Change Reset
Registered via `registerAnonymousEventHandler("changed target", ...)` (the old ID is killed first, so a reload does not stack handlers). It calls `magi.offense.reset()`: burns, conflagrated, scalded, calcify (and since v4.7.616 the torso stamp and `xx`'s burns-over-limbs count), shalestorm, scintilla spark, the hypothermia latch (which nothing sets since v4.7.420), frozen and shivering. `mm reset` calls the same function.

---

## Bashing (PvE) — the basher (`ataxiaBasher_magi*`)

The PvE hunting path is **separate** from the `magi.offense` PvP system above. It runs through the shared `ataxiaBasher` engine, dispatched by class. Resonance is only generated against an adventurer in your room (WIKI, Elementalism.wiki:62), so none of the resonance machinery applies to a denizen. Two layers fire each cycle: the **equilibrium attack** (`ataxiaBasher_magiBashing`, `basher/002_Class_Bashing.lua`) and the **battlerage rotation** (`ataxiaBasher_magiBattlerage`, `basher/001_Bashing_Functions.lua`), which use different balances (eq vs Rage) and so fire together.

### Equilibrium attack — `ataxiaBasher_magiBashing()` (`basher/002`)
Priority order (first match wins; all except Bloodboil append the battlerage prefix `brage`):

0. **The swarm's pull hit** (2026-11-30, the Dyissan death; changed 2026-12-01, v4.7.545) whenever `S.pullHitPending()` (`mnemosyne/009`:1340: a pull's step out rides this round): `elemental surge` at 2+ when it is ready (v4.7.579, "Which AOE" below); `cast stormhammer at <up to 3 ids>` when 3 or more non-own denizens are here, and the mana allows it (`ataxiaBasher_magiStormMana`); else `staff cast horripilation at <target>` (our target when it is here, else the first denizen here). `ataxiaBasher_magiPullHit`, `basher/002`:3012, the same rule as the kite's hit. It outranks every rung below, bloodboil included: the step waits in the free queue for this cast's equilibrium (stormhammer 4.69 s OURS, staffcast 1.56 s OURS). v4.7.543 made the staffcast the pull hit always, because the Dyissan escape waited behind a stormhammer at 65 -> 49%; the user restored the 3+ rule on 2026-12-01 ("We should be stormhammering here at 3 targets in the room"). The Dyissan cause stays covered: no pull starts within the dying-fast memory (`S.dyingFastRecent`). User, 2026-12-01: "if we are dying fast, we should leave, heal up and then stormhammer once and run out of the room again": the escape goes first, the swarm recovers to `swarm.returnAt` (85%), and the next pull's hit is the stormhammer. Test: `test_swarm_death_2026_11_30.lua`, case (b).
1. **Bloodboil** (first after the pull hit, rung 0) — `cast bloodboil` when `ataxiaBasher_magiShouldBloodboil()` holds. It's a **main skill** (Elementalism, 75 mana, 4s eq), NOT a battlerage — it takes the eq slot from the staff bash while battlerage (Rage) still fires; `addclearfull`-queued so it self-dedups until eq returns. Two independent reasons, both requiring mana ≥ 75 and not haemophilic (the cast fails under it):
   - **CURE** (v4.7.484) — the shared class-cure rule, `ataxia_loadCureReady` (`can(x)/003`, `kb/afflictions/class-cures.md`): 3 afflictions that a random cure can take, and bloodboil off cooldown. Until v4.7.484 it also waited for **our own** tree tattoo to be down (`ataxiaTemp.usedTree`), and it did not read the cooldown, so a cast on cooldown cost the round. The user's rule has no tree condition. Other classes' cures take the whole round; the Magi's stays here so that its battlerage rides.
   - **HEAL** — the **Hot Springs boon** (Mnemosyne): `ataxiaBasher_magiHotSpringsHeal` (`basher/001`), the one predicate every bloodboil site reads. The rule, the clock and the other sites: "The Hot Springs heal" below. The ladder's decision log names the branch and its reason ("the Hot Springs heal: health 50% is under 60%: ..." or "the class cure: ...").
2. **Shielded** → `cast erode at <t>` — Erode is Magi's *free* shield strip (all-four utility spell), which is why the battlerage **never fires Disintegrate** (17 Rage on a shield break is the worse trade — the Monk shatter-over-spk rule). Strip FIRST, then battlerage, so a still-up shield doesn't absorb the BR.
2b. **Evocation of Fire boon** (Mnemosyne, v4.7.526) -> `cast hellfumes` at 2+ denizens (`ataxiaBasher_magiHellfumes`, `basher/002:2491`; branch in `magiBashing`, `basher/002:2640`, before Winter's Heart deepfreeze and Kkractle surge). The boon: hellfumes "deals fire damage to all denizens in your location and afflicts them with inhibit for 5 seconds. This can only occur once every 30 seconds." The cast is `CAST HELLFUMES` (Elementalism, ABADMIN 724, channels air and earth, room, 200 mana, **BASE 4.00 s eq; OURS 3.12 s observed**, user log 2026-11-27; raw `kb/raw/live/hellfumes_evocation_2026-11-27.txt`). The 30 s clock is stamped on the game's lines (`magi_offense_tracking/020_Evocation_Fire_Proc.lua`, proc "Elemental Fire manifests in a searing plume of Kkractle's wrath"; `019_Hellfumes_Cast.lua`, cast "You coax an absolutely foul-smelling cloud of air from the bowels of the earth."), not at build time. A cast with no proc after it holds the next cast for 10 s. Channels: the code opens none for Magi (no match in `src_new/scripts/levi_ataxia/levi/levi_scripts/mage`); the game refuses a cast with "You have not opened the elemental channels required to cast that spell." (a trigger exists only for Simultaneity, `general/010_Sim.lua`), so air and earth must already be open. The user opens all four channels with SIMULTANEITY (user 2026-11-27; OURS 3.27 s of equilibrium; the lines "You forge a channel through to the elemental skein of the universe." and one line per plane, raw `kb/raw/live/simultaneity_2026-11-27.txt`), so hellfumes needs no channel step of its own. Test: `src_new/tests/test_magi_hellfumes.lua`.
2c. **Master of Four and Evocation of Earth boons** (Mnemosyne, v4.7.528), both before Hellfumes' neighbours in `magiBashing`: order Master of Four (`basher/002:2635`), Hellfumes, Quake (`basher/002:2646`), then the Magi kite's hit (2e, only while it runs), deepfreeze and the rest; all three are 30 s procs, so the order only matters when two are ready at once. **Master of Four**: `SIMULTANEITY` (ABADMIN 731, Self, BASE 4.00 s eq, OURS 3.27 s, 1000 mana) "deals four elemental bursts of damage to all denizens ... as fire, cold, electric, and blunt damage", 30 s cooldown. `ataxiaBasher_magiMasterOfFour` (`basher/002:2514`) needs 2+ denizens, 30 s since the cast, and mana to stay above the `manause` floor after the 1000. The clock is the CAST line "You forge a channel through to the elemental skein of the universe." (`general/012_Fortify.lua` stamps `ataxiaTemp.simultaneityCastAt`); the proc line "The elements converge around you in a flawless display of arcane supremacy, ..." was captured 2026-11-29 (`kb/raw/live/master_of_four_proc_2026-11-29.txt`; trigger `magi_offense_tracking/032` paints it, v4.7.540) and the clock stays on the cast line. While autobash runs, 012_Fortify no longer queues `fortify all` / `bind all` (two more eq actions every 30 s). **Evocation of Earth**: `CAST QUAKE` (ABADMIN 2039, earth, Room, BASE 3.20 s eq, 250 mana) deals blunt damage and stuns 3 s, once per 30 s. `ataxiaBasher_magiQuake` (`basher/002:2533`); the 30 s clock is the PROC line "Elemental Earth manifests in a seismic wave of Garash's wrath, stunning all around you." (`magi_offense_tracking/027_Evocation_Earth_Proc.lua` -> `ataxiaTemp.evocationEarthAt`; raw `kb/raw/live/evocation_earth_proc_2026-11-28.txt`, OURS), as Hellfumes. The cast line "Calling upon Garash, you summon a quake to sunder the ground beneath your feet." (`021_Quake_Cast.lua` -> `quakeCastAt`) feeds a NO-PROC HOLD: a cast after the last proc that gave none -> no recast for 10 s. A flooded room adds "The water flooding the location rapidly drains away into the cracks in the ground." Raw: `kb/raw/live/evocation_earth_master_of_four_2026-11-27.txt`. Test: `src_new/tests/test_magi_evocations.lua`.
2c2. **Evocation of Water boon** (Mnemosyne, v4.7.539), the fourth 30 s proc, directly after Quake and before the kite hit: boon text "Your elementalism flood ability now deals cold damage to all denizens in your location and afflicts them with clumsiness for 5 seconds. This can only occur once every 30 seconds." `CAST FLOOD` (ABADMIN 726, water, Room, BASE 4.00 s eq, ours about x0.85, 250 mana; raw `kb/raw/live/evocation_water_boon_2026-11-29.txt`). `ataxiaBasher_magiFlood` (`basher/002`, after `ataxiaBasher_magiQuake`): same gates as Quake (boon flag `mnemEvocationWater`, no denizen shield, `ataxiaBasher.floodAt` default 2, 30 s proc clock `evocationWaterAt`, 10 s no-proc hold from `floodCastAt`). **NO flood cast line and NO proc line is captured; both are INFERRED.** Proc: `magi_offense_tracking/029_Evocation_Water_Proc.lua`, pattern `^Elemental Water manifests in` (from the Fire and Earth proc wording). Cast clock: `030_Flood_Cast.lua`, the game queue run line `^\[System\]: Running queued \w+ command: .*CAST FLOOD` (proves the command ran, not that the spell worked; the upper-case whole-chain form is inferred). **Backstop** for the case that neither line matches (flood every round, about 3.4 s of eq each): `ataxiaTemp.floodFirstPickAt` is the first pick of an attempt (new after 30 s). The cast is still returned for 8 s (the round is rebuilt each prompt and queued with addclearfull; suppressing it at build time would replace the queued cast); after 8 s with no cast or proc line newer than the first pick it refuses until 30 s after the first pick. A cast line seen but no proc after it also holds to 30 s after the first pick (a recast inside the boon's own 30 s gives no proc). Delete the backstop once the user pastes the real lines. Test: `src_new/tests/test_magi_evocations.lua`.
2c3. **Evocation of Air boon** (Mnemosyne, v4.7.543), the fifth 30 s proc, directly after Flood and before the kite hit: boon text "Your elementalism gust ability now deals cutting damage to all denizens in your location and afflicts them with sensitivity for 5 seconds. This can only occur once every 30 seconds." `CAST GUST` (ABADMIN 702, air, BASE 3.00 s eq, ours about x0.85, 40 mana; raw `kb/raw/live/evocation_air_boon_2026-11-30.txt`). The boon is the ROOM cast: we never send `CAST GUST AT <target> <direction>` (that blows an adventurer). `ataxiaBasher_magiGust` (`basher/002`, after `ataxiaBasher_magiFlood`): the same gates, 30 s proc clock `evocationAirAt`, 10 s no-proc hold from `gustCastAt` and first-pick backstop (`gustFirstPickAt`, 8 s then hold to 30 s) as Flood (2c2); `ataxiaBasher.gustAt` default 2; boon flag `mnemEvocationAir`. **NO gust cast line and NO proc line is captured; both are INFERRED.** Proc: `magi_offense_tracking/035_Evocation_Air_Proc.lua`, `^Elemental Air manifests in` (from the Fire and Earth wording). Cast clock: `036_Gust_Cast.lua`, the queue run line `^\[System\]: Running queued \w+ command: .*CAST GUST;?$`; the `;?$` ending keeps a PvP `CAST GUST AT ...` send from starting the no-proc hold (the test pattern evaluator has no lookahead, so the pattern ends the chain instead; the round puts the gust last). The kite lapse check (`mnemosyne/018`) counts `gustCastAt`. The wield prefix (v4.7.542) covers this rung like every rung. Test: `src_new/tests/test_magi_evocations.lua`.
2d. **Tower stormhammer at 3+** (v4.7.529; moved below the boon fillers in v4.7.530, user rule 2026-11-27: "elemental surge or any ability on cooldown should be used first and then stormhammer") -> `cast stormhammer at A and B and C` (`ataxiaBasher_magiTowerStormhammer`, `basher/002:2584`; branch in `magiBashing`, `basher/002:2668`). The tower order is now: erode, the 30 s procs (2b, 2c), the kite's hit (2e), Winter's Heart deepfreeze, Kkractle elemental surge, **tower stormhammer**, the old stormhammer branch, horripilation. So with Aspect of Kkractle held, elemental surge (no cooldown, 3.60 s eq) takes every round and the tower stormhammer is not reached; with Winter's Heart, deepfreeze at 2+ does the same. In the tower (`ataxiaBasher.inMnemosyne`, `basher/001`; not `M._inRun()`, which needs the reporting token) with 3+ non-own denizens, not shielded, and 1200 mana above the `manause` floor (`ataxiaBasher_magiStormMana`). Targets come from `ataxia.denizensHere` (`ataxiaBasher_magiRoomIds`, `basher/002:2556`: current target first, then by id, at most 3), not from `stormhammerTargets`, and the `abshuse` toggle is not needed in the tower. **Stormhammer goes out only at 3+ denizens** (user 2026-11-27: "stormhammer only for denizens 3 plus, not 1 or 2. Staffcast is better usage there"). Outside the tower the old branch (toggle, `validTargets() > 2`, `stormhammerTargets`) is unchanged. AB: `kb/raw/abadmin/elementalism_stormhammer_741.txt` (BASE 6.00 s eq). Test: `src_new/tests/test_magi_tower_storm.lua`. **Cleave boon and the line of 3 (user 2026-11-28: "staffcast would still be better at 2 denizens. Stormhammer is clear at 3 plus").** Boon text: "Your attacks deal a small amount of splash damage to another random denizen in the location." (`kb/raw/live/boon_cleave_2026-11-28.txt`); the line is "Your vicious attack cleaves to a nearby enemy." Each stormhammer target triggers its own cleave (two cleave lines for two targets); cleave hits seen 1274, 3185 and 7273, all unblockable (`kb/raw/live/stormhammer_cleave_2026-11-28.txt`, `staffcast_cleave_2026-11-28.txt`, `cleave_hit_2026-11-28.txt`). OURS, in 4.69 s: one stormhammer at 2 denizens = 3065 + 2338 direct and 2 cleaves, against three staffcasts (1.56 s each) = about 3 x 2553 direct and 3 cleaves; so the line stays at 3 with or without Cleave. One sample each, against a large phocine flyer; resistances differ per denizen. **Surge refused (v4.7.536, user 2026-11-28):** with Kkractle but no ashbeast the game answers `elemental surge` with `I'm sorry, I don't know what "elemental" does.` (`kb/raw/live/elemental_surge_refused_2026-11-28.txt`); trigger `magi_offense_tracking/028` stamps `ataxiaTemp.elementalSurgeRefusedAt`, the Kkractle rung is skipped and the round falls to this branch. The belief ends at a run start/end (`M.clearBoonFlags`), a reload, or when an ashbeast is in `ataxia.denizensHere`. Test: `test_magi_surge_refused.lua`.
2e. **The Magi kite, in danger in the tower** (v4.7.530, user rule 2026-11-27: "Cooldown Abilities via Boons > Stormhammer if not in danger (health) > Run if in danger (health) > hit and run with stormhammer"; hit and run = "Cast, step out, return") -> below the escape line (`mnem swarm escapeat`, default 35%) a Magi in the tower casts, steps to a cleared room next door on the game's cast line, steps back when balance and equilibrium are up, and casts again, until 85% and cured. **Outdoors it flies instead** (v4.7.531, user 2026-11-27: "Fly, sip health, eat cure, land, hit, fly, sip, land, etc"): on the cast line it queues `stand/fly`, waits up while SSC sips and eats, and lands when balance and equilibrium are back after one eat clock and a health sip (or one sip clock); indoors, under Deluge, bound, on a ripple where something takes flyers down, in an ablaze room, or after a refused fly, the step out. The hit (`ataxiaBasher_magiKiteHit`, `basher/002:2600`; branch `basher/002:2648`, after the 30 s procs, before the fillers): **stormhammer at 3 when 3+ non-own denizens and the mana allow it, otherwise `staff cast horripilation at <t>`** (1-2 denizens, or no mana). The step out waits for the cast's equilibrium: the game refuses movement off equilibrium. Cast lines: stormhammer "The sky above grows dark as you call upon powerful magics." (`magi_offense_tracking/022`, CONFIRMED for one player target in Tabethys's log, and CONFIRMED by us for three denizens on 2026-11-28: `kb/raw/live/stormhammer_denizens_2026-11-28.txt`. The first target is named on the cast line; each further target gets its own "The bolts ricochet off and slam into <denizen>." line); staffcast `^You point .+ at .+ and \w+ screams in pain` (`023`, UNCONFIRMED: derived from a third-person line). **With the explorer off** (2026-11-30, the Tsol'dasi death): the kite needs only swarm tactics on, the basher on and manual movement (`K.movable`); it starts on the health line, on the reflection stand's hand-off (one more blow too many) and on the danger level's "the swarm cannot leave", and a kite started for a danger, or facing a lethal hit with no ladder, leaves before it hits. A lost leap is re-sent as a tumble. **One cast per visit** (2026-12-04, the fire elementals death, user: "1 AOE, run, and then return, 1 aoe, would've worked here"): above the escape line, a room whose denizens' known attacks (this run, from our own Health lost rows) add up to half our safe health starts the kite on the first round: one cast (no Hot Springs bloodboil before it; a Quake, Hellfumes, Flood, Gust or Deepfreeze cast line, or the Master of Four damage line, counts as the cast; a staffcast avoids a shielded target, or the erode goes first), out, heal up next door (or in the air before landing) to `returnAt` (85%) and cured and above 1.5 rounds of the room's known blows (a wait that cannot pass, or 120 s, stops the kite and the recovery heals), WALK back in (a leap or mountjump costs 1.0 s of balance and holds the cast), cast first. No bloodboil, erode, heartbeat cure or DIAGNOSE takes that cast's equilibrium. A dizzy throw re-sends the same move, not a tumble. The machine and how it meets the swarm's rules: `.claude/projects/mnemosyne/08-magi-kite.md`. `mnem swarm magikite [on|off]`. Tests: `src_new/tests/test_magi_tower_kite.lua`, `src_new/tests/test_tsoldasi_death_2026_11_30.lua`.
3. **Aspect of Kkractle boon** (Mnemosyne) → `elemental surge` at 2+ denizens (one denizen = the staffcast, user 2026-12-03, v4.7.575) — with this boon, Elemental Surge (normally the ashbeast's water-construct destroyer) becomes an **AoE fire nuke on every denizen in the room** (no target). Flag `magiKkractle` set by the BOONS-list trigger + boon-claim alias, reset each run — wired 1:1 with `bmShatteredStar`. Requires a summoned ashbeast.
   - **The round summons the ashbeast** (v4.7.567, user 2026-12-03: "We need to elemental summon ashbeast ... For wades with the boon"; `ataxiaBasher_magiSummonAshbeast`, `kb/raw/live/ashbeast_summon_2026-12-03.txt`). When the game refuses the surge (trigger `magi_offense_tracking/028`), the next round is `elemental summon ashbeast` in place of the surge, in the tower only. "You channel Fire, a stifling heat filling your surroundings..." (trigger 037) ends the refusal and the surge is back. 8 s of tries with no such line = normal attacks for 120 s, then a new try. OURS: the summon 3.12 s of equilibrium, the surge 2.81 s (4978 fire on one denizen). The refusal is the only sign used: the surge worked in a room whose description showed no ashbeast. 
   - **The beast can stay behind, and the round calls it** (v4.7.575, user 2026-12-03: "it wont get past this to attack and keep spaming"; `ataxiaBasher_magiSurge`, `kb/raw/live/ashbeast_not_by_your_side_2026-12-03.txt`). The surge is then answered "A blazing ashbeast is not by your side." at no cost, and a summon "You have already called up a blazing ashbeast.": 710 refusals in 12 minutes. Trigger 039 reads the first line: the next round is `elemental call` + `elemental surge`. Refused again = normal attacks for 10 s, then again. Trigger 040 reads the second: no more summons, a call. **A limit for any refusal:** 8 s of surge rounds with no surge line (trigger 038) = normal attacks for 30 s. `ELEMENTAL CALL` uses no equilibrium and works "only ... every so often" (AB); its lines, its cooldown and whether it works over any distance are not captured.
   - **A surge that hits nothing** (v4.7.576, user 2026-12-03; `ataxiaBasher_magiSurgeCast`): the surge names no target, so an empty room refuses nothing. Two surges with no "Damage dealt" after them = a `ql` and 10 s without the surge (`kb/raw/live/blind_empty_room_surge_2026-12-03.txt`).
   - Not captured: the game's answer to a summon with no treaty, and to a surge with only another elemental (Stoneback) summoned.
4. **Stormhammer AoE** — `cast stormhammer at <t1> and <t2> and <t3>` when `ataxiaBasher_validTargets() > 2` and `#stormhammerTargets >= 3` (3-target cap).
5. **Single target** → `staff cast horripilation at <t>` (default).

`ataxiaBasher_magiStormPrep()` (stormhammer targeting + GUI) is split out and pre-called once by the autobash loop (`genrunning/004`); `magiBashing` is invoked twice per cycle (that pre-call + the real send), so the prep must NOT run the battlerage — see the double-call note in AGENTS.md.

### The reflection stand — `basher/017_Magi_Reflection.lua` (user rule 2026-11-28)

Why it chose a spell, held or stood (v4.7.535): the Magi round, the reflection stand and the kite record their picks, skips and holds in the decision log (`why`, the "Why" tab); `.claude/projects/decision-log/README.md`.
User: "when taking too much damage from a denizen we can cast reflection at me and heal up", and "reflection up, got to pause attacking until they attack you". Our own attack ends our reflection (a Stormbolt winked it out, `kb/defences/README.md`, "Reflections"), so it protects only while we hold. The cycle, ahead of everything in the priority list above:

- **Start** (`ataxiaBasher_magiReflectHolds`): a Magi, bashing, 1 to `magiReflectMax` (1) non-own denizens here, and health (minus the numbness debt) at or below `magiReflectAt` (50%), or the damage-rate alarm below `magiReflectHeal`, or a margin (below: one more blow too many). Against several attackers one reflection per cast cannot keep up.
- **cast** (no reflection): the round is `cast reflection at me` alone (no battlerage: ours would end it). **up** (the cast line, trigger `magi_offense_tracking/025`, or gmcp Add `reflections`): no round at all; SSC heals. **hit** (it is gone: `All your reflections wink out of existence!`, trigger `026`, or gmcp Remove; in the Tsol'dasi death it was gmcp, beside `One of your reflections has been destroyed! You have 0 left.`): with no margin one normal class round, then cast again once our equilibrium is seen spent (gmcp eq), or after 5 s. A denizen that never hits holds us at most 8 s (`REFLECT_HOLD_MAX`, said), then the one attack goes.
- **One more blow too many: recast, no attack** (2026-11-30, the Tsol'dasi death, `kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt`; the maintainer: "Recast, no attack"). The margin is `ataxiaBasher_blowMargin` (`basher/001`): `lethal` = the biggest attack here in 30 s is at least our health; `exposed` = two of them are (an attack leaves the reflection down for its 1.56 s and the 2.34 s recast, OURS, and that mystic struck every 2.5-3 s, OURS, so one blow lands unshielded and the next must not kill). With a margin and no reflection standing: the kite takes the room and leaves at once, with no hit, if it can (`K.handOff`, tower only); a `lethal` margin goes to the flee (outside the tower) or the swarm's retreat (when it can act: the explorer on, not bound, no retreat block), as before; otherwise the "one attack" is skipped and the reflection is cast again. With a margin the 8 s hold does not time out into an attack, the stand does not end at the heal line, and a stand starts above 50%. The full state table (stand and kite): `.claude/projects/mnemosyne/08-magi-kite.md`, "The reflection and the kite".
- **End**: health back at `magiReflectHeal` (80%) with no margin: normal bashing. **Yield** for 10 s, the reason said, and ONLY to a path that can act: health at `magiReflectFloor` (15%) -> the kite, the flee, the swarm's retreat or the last stand (none: the stand holds and says "nothing else can act"); a `lethal` margin -> the flee or the swarm's retreat (above); 8 s of casting and no reflection rose; mana below 50; more denizens than the max. Before 2026-11-30 the lethal hit and the floor yielded to whatever came next, and with the explorer off that was the attack: the death's 11 staffcasts from 39% to 13%.
- **Order**: before the flee and the shield in `ataxiaBasher_dangerLevel` (`basher/001`, after the shield-safe stand), before the kite and the ladder in the swarm's `onVitals` and `onTick` (`mnemosyne/009`); the round is chosen in `ataxiaBasher_assembleAttack` after the wand and Maran emergencies. With 2+ denizens the kite runs as before. No mana floor: 50 mana that blocks a blow is worth more than the `manause` reserve the offensive spells keep.
- **Never against a greater elemental** (2026-11-29, user: "Also doesnt work against greater elementals"): a greater earth elemental's attack ("extends one arm towards you as a mass of writhing vines surge forward...") hit us for 3226 (poison) with our reflection up (`kb/raw/live/reflection_greater_elemental_2026-11-29.txt`). A denizen here whose name matches `greater %a+ elemental` (the table `REFLECT_PASSERS` in `basher/017`; add more names there) means no stand starts, no attack is held, and a running stand ends by its normal path (`stand over: ...`); the reason "a greater elemental is here: its attacks pass a reflection" is a `reflect` hold in the decision log (while health is at the line) and the `Holds` reason. **UNCONFIRMED: WHY it passes** (the attack type, poison, or the denizen); the name list is the user's word, not a captured mechanic. The cast line (`025`) is highlighted gold.
- **Never against a denizen that attacks too fast** (v4.7.587, the firestorm elemental deaths, `kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt`): `ataxiaBasher_magiReflectTooFast` takes the median gap between the attacks in this room in the last 10 s (5 or more; small damage and the Blazing tick do not count). Under 1.17 s, half of our 2.34 s cast (OURS), one cast stops fewer than half of the attacks and we deal no damage meanwhile: no stand starts, a running one ends with no cool-down, the kite is still offered the room, and the normal round (attack, the Hot Springs heal) goes on. The unbound firestorm elemental struck about every 1.0 s for about 1,250 (OURS); in the last 10 s one staffcast went out and it killed us at 2% of its health. The nightmare and the mystic (every 1.5 s and 2.5 to 3 s, OURS) still get the stand.
- **Outpaced: the bloodshield** (user, 2026-12-01: "Try reflections and stand, but if we are taking too much damage (they attack faster than our reflections) you can also try activate bloodshield"). Two attacks in this room since the last reflection rose (`ataxiaBasher_magiReflectOutpaced`, `basher/017`), with a Blood Maiden charge (`bmc`): the reflection still goes first and alone, and the shield is raised in its hold, where our equilibrium idles (`ataxiaBasher_magiReflectLastGap`, the gap that reflection closed). In the "hit" phase an outpaced gap makes the shield's round take the one attack's place. It never rides the cast: ACTIVATE BLOODSHIELD costs equilibrium, 0.78 s OURS (`kb/defences/README.md`, "Bloodshield"), so it held the cast back that long (v4.7.550). Rules: `.claude/projects/basher/05-safety-systems.md`, "Blood Maiden Cloak".
- `bash reflect [on|off|at <pct>|heal <pct>|floor <pct>|max <n>]`. Test: `src_new/tests/test_magi_reflection.lua`. Not captured: the line when a denizen's blow is absorbed (any reflection-gone evidence counts as "used"); our own gmcp for `reflections`.

### The Hot Springs heal — every idle equilibrium (user rule 2026-11-29)

Boon (raw `kb/raw/live/hot_springs_boon_2026-11-29.txt`, with the AB of BLOODBOIL, ABADMIN 717: Self, BASE 4.00 s of equilibrium, ours about 3.4 s with the Diadem, 75 mana, fire and water channels): "Casting bloodboil heals you for 25% of your maximum health and restore 5% of your willpower. This effect has a 30 seconds cooldown before it can trigger again." User: "When having this boon we should be using this in all situations that we can because of how powerful that is".

**The predicate** (`ataxiaBasher_magiHotSpringsHeal`, `basher/001`; true/false and the reason):
- needs the flag `magiHotSprings`, gmcp class `Magi`, no haemophilia, 75 mana;
- `ataxiaTemp.activeCureUsed` set: **no** ("bloodboil is on its own cooldown: the game would refuse it"). Bloodboil has its OWN cooldown, apart from the boon's 30 s: the game answered a cast sent while it was on cooldown with "You have not recovered enough to boil your blood again as of yet." (CAPTURED, `kb/raw/live/reflection_greater_elemental_2026-11-29.txt`). The three lines are `curing_bals/006` (the cast line, sets the flag), `007` ("You may boil your blood once again.", clears it) and `008` (the refusal, sets it);
- the heal's 30 s clock running (from the heal line when one has been seen this session, otherwise from the cast line; the clock below): **no** ("the heal's 30 s clock (from the heal line|cast line): N s left"). The heal cannot trigger, so 3.4 s of equilibrium would buy only a cure;
- health under `ataxiaBasher.magiHotSpringsFloor` (60%): **yes**. This was the whole rule before 2026-11-29; it stays as the floor, so the heal still works if neither line ever matches;
- health at or under `ataxiaBasher.magiHotSpringsAt` (75%; the heal is 25%, so none of it is wasted): **yes only when the clock is proven this session** (a `hotSpringsHealAt` or a `bloodboilCastAt` stamp exists). Without that, a pattern that never matches would cast every round between 60 and 75%;
- above 75%: no. Willpower alone never casts it: 5% willpower is not worth 3.4 s of equilibrium in a fight.
Both lines are settings on the saved `ataxiaBasher` with `or` defaults (new keys: no migration). No alias sets them yet.

**The clock** (2026-11-29, from the captured lines; before it, v4.7.540 stamped the queue run line `[System]: Running queued ... CAST BLOODBOIL`, trigger `031`, now DELETED: a queued cast that the game refuses still prints the run line, so it stamped a cast that did not happen). Captured, OURS (`kb/raw/live/bloodboil_miracle_hot_springs_2026-11-29.txt`, a bloodboil with the Miracle and Hot Springs boons):
```
You summon spirits of fire to burn off that which afflicts you.        (the cast line)
Your shyness has been cured. You can now face the world boldly.
As if by miracle, you lift another affliction from yourself.           (the Miracle boon)
You feel the barrier that separated you from your animal consciousness has dissipated.
Warmth floods your veins, lifting the pain that plagues you in body and mind.   (the heal line: CONFIRMED, see below)
Equilibrium used: 3.12s.
```
- `ataxiaTemp.bloodboilCastAt` is stamped on the cast line INSIDE trigger `curing_bals/006_Active_Used.lua` (the trigger that already owns the line and sets `activeCureUsed`; only when the matched line is the bloodboil line).
- `ataxiaTemp.hotSpringsHealAt` is stamped by `magi_offense_tracking/033_Hot_Springs_Heal.lua` on "Warmth floods your veins, lifting the pain that plagues you in body and mind." That it is the Hot Springs heal line is **CONFIRMED (OURS, kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt): Warmth rows 180, 1199, 1676, 2227, 3402 and 4409 are 40-115 s apart; the bloodboil casts at rows 3532-3534 (09:45:36.628) and 4535-4537 (09:47:31.687) came 10.6 s and 10.2 s after the Warmth rows 3402 (09:45:26.071) and 4409 (09:47:21.530), and printed no Warmth line. The line follows the boon's 30 s cooldown.** (the game text does not name it). It is highlighted spring_green.
- The 30 s clock runs from `hotSpringsHealAt` when a heal line was seen this session, otherwise from `bloodboilCastAt`: the cast line proves the spell ran, the heal line proves the heal triggered. "The clock is proven" (the gate of the 75% line) means either stamp exists. Other readers of `bloodboilCastAt`: the kite's lapse check (`mnemosyne/018`), which asks only "was a bloodboil cast since the equilibrium was spent" and so reads the cast line correctly.
- "Perspiration suddenly breaks out on X's forehead." is the third-person line (`passive_active/004`). `006_GAG` hides `[System]` lines but none of these.
- **The Miracle line** ("As if by miracle, you lift another affliction from yourself.") is class-agnostic (any class's active cure with the Miracle boon); `magi_offense_tracking/034_Miracle_Cure.lua` highlights it (hot_pink, display only). The folder is active for every class (no `isActive` override in `src_new/triggers/_groups.yaml`, no script toggles it).

**The sites.** Outside the round one helper casts it, `ataxiaBasher_magiHotSpringsCast(site)` (`basher/001`): one `queue addclear eq cast bloodboil` entry, sent only with balance and equilibrium up and nothing binding us, so it runs at once and no later `queue addclearfull` round can delete it. Never the `free` queue, whose `addclear` would delete a queued `lvmove` step or fly. A 2 s send stamp (`ataxiaTemp.bloodboilSentAt`) stops a second send before gmcp shows the equilibrium spent. Each cast is a `bloodboil` record in the decision log, with the site and the reason.
1. **The ladder** (`basher/002`, the bloodboil rung): the HEAL branch of `ataxiaBasher_magiShouldBloodboil` is the predicate; the CURE branch is unchanged. It rides the round (`addclearfull`), re-sent byte for byte until it runs.
2. **The reflection stand's hold** (`ataxiaBasher_assembleAttack`, phase `up`): no attack goes out and the equilibrium idles, so the helper casts. **UNCONFIRMED: whether our own self cast ends our reflection** (`kb/raw/live/reflection_attack_2026-11-28.txt`: the captured loss came from our ATTACK, a Stormbolt). If it does, trigger `026` or gmcp's Remove moves the stand to `hit` as for a blow: one attack, then a new reflection. The stand goes on, at the cost of one reflection (tested).
3. **The kite in the air** (`mnemosyne/018`, phase `air`): once per phase, and `K.landReady` waits for its equilibrium (`ataxiaBasher_magiBloodboilPending`, then `S._moveAble`). The loop is then "fly, bloodboil, sip, eat, land, hit". Whether a cast works while flying is not captured (UNVERIFIED; the AB names no such condition).
4. **The kite in the next room** (phase `away`): once per visit, before the step back, which waits for its equilibrium.
5. **The swarm's recovery** (`mnemosyne/009`, `S._hotSpringsWait`, on each recovery tick, hover and ground): the attack is held there anyway. Not while a tumble is landing, a retreat is still queued, in lava, or in a hover whose fly has no airborne evidence (the fly waits for balance and equilibrium).
6. **The funnel's empty wait** (`009`, no follower yet): the same helper and guards.
7. **The cleared room before the sweep walks on** (`mnemosyne/008`, `M._hotSpringsBeforeStep`, before the affix holds): at most one cast per clear of a room (a fight there resets it). The sweep waits for the cast's equilibrium (at most 6 s), and off equilibrium with the heal due it waits up to 6 s for the equilibrium, so `MOVE_TIMEOUT` never times a step that sits behind the cast.
8. **The cleared room before a brazier pull, with the explorer off** (2026-12-04; `mnemosyne/008`, the same `M._hotSpringsBeforeStep` through `M._engageHold`, asked by `M._brazierPick`): a pull starts a fight, so the explorer's holds apply. The cast's site is "in a cleared room before the brazier pull"; the pull waits for its equilibrium. `.claude/projects/mnemosyne/07-explorer.md`, "The Convocation brazier step".

**Not wired, and why:**
- **The last stand and the shield-safe stand** (`touch shield` up, attacks held): whether a self cast drops our shield is not captured ("Your action causes the nearly invisible magical shield around you to fade away." is captured only after our attacks; `non-aggressive` in ABADMIN is a default, not proof: `kb/classes/abadmin-vs-wiki.md`). The shield is what keeps us alive at critical health, so it is not risked. A capture of `cast bloodboil` with the shield up decides it.
- **A move in flight** (the kite's `out`, `back`, `up` and `down`; the swarm's escape, pull and tumble; escape mode): the move waits for the equilibrium the cast would take. Since 2026-11-30 the helper itself asks `ataxia_escapeOwnsEq()` (`mnemosyne/009`), so every site refuses while an escape, a tumble, a queued retreat, a queued last-stand shield, DYING FAST within the memory or a ready panic shed owns the equilibrium (`.claude/projects/basher/05-safety-systems.md`, "Nothing spends the equilibrium while an escape waits").
- **The danger level's `wait`** (aeon, paralysis, peace): it holds the whole basher, and the cast helper refuses paralysis (ABADMIN 717 says "Useable paralysed: No"; a flag is data, not proof of enforcement, `kb/classes/abadmin-vs-wiki.md`), entanglement, aeon and the binds. Not wired.
- **The wand of reflection hold and the Maran draw**: emergencies on the basher's own path, rare, and not part of the tower's waits (not wired, not tested).
- **The class-cure round** of `ataxiaBasher_assembleAttack` (`ataxia_loadCureRound`, 3+ afflictions): its own rule, unchanged. Its cast line stamps the heal clock too (`006`).
- **Willpower**: no site casts it for willpower alone (above).
Test: `src_new/tests/test_magi_hot_springs.lua`.

### Battlerage rotation — `ataxiaBasher_magiBattlerage(sp)` (`basher/001`)
Rage-powered; Magi **owns culling** (excluded from the shared culling check so `reap` fires here, not over the rotation). PvP-inert (`type(target) ~= "number"` early return); respects the ~1s global BR cooldown. Priority:

| # | Ability | Rage | Gate | Cast syntax |
|---|---------|------|------|-------------|
| 1 | **Culling reap** | 36 | `cullingBlade` on, off-cd, not World Tree | `reap <t>` |
| 2 | **Dilation → Aeon** | 35 | in Mnemosyne, target not aeon'd (mitigation — mob attacks slower) | `cast dilation at <t>` |
| 3 | **Firefall** | 25 | target clumsy or recklessness (from ANY source — Magi applies neither) | `cast firefall at <t>` |
| 4 | **Stormbolt → Sensitivity** | 25 | target not already sensitive (+33% dmg taken; sets up Squeeze) | `cast stormbolt at <t>` |
| 5 | **Squeeze** | 36 | off-cd (hits harder while Sensitivity up) | `cast squeeze <t>` |
| 6 | **Dilation surplus** | 35 | outside Mnemosyne, not aeon'd | `cast dilation at <t>` |
| 7 | **Windlash** (filler) | 14 | off-cd — spends leftover Rage so it never idles | `cast windlash at <t>` |

**Cast syntax:** all `cast X at <t>` **except Squeeze** (`cast squeeze <t>`, no "at"). Confirmed vs AB.
**Cooldowns (AB-confirmed):** Windlash 16s, Dilation 35s, Squeeze 23s, Firefall 23s, Stormbolt 27s. Squeeze uses the real shared `battleRage_Timers.large` (trigger 331 tracks "vice-like squeeze"); the rest have no fire-line trigger, so they use reload-safe timestamps `ataxiaTemp.magi*ReadyAt` (Windlash included — without a gate it re-fires a doomed cast every prompt for 16s). Dilation/Stormbolt also gate on their affliction so they skip when it's already up from another source.
**Never fires Disintegrate** (`raze` slot is config-complete but dead — Erode strips shields for free).

### Which AOE: base damage for each second (2026-12-03)

User: "at what point is stormhammering 3 targets more than the other AOEs in damage and overall (balance cost, etc)", "we want base not critical hits". OURS, two wades (`kb/raw/live/magi_aoe_base_2026-12-03.txt`). **Method:** a critical multiplies a hit by a power of 2 (1420, 5680, 11360), so the base is the lowest value of the series. The same hit also comes x1.05, and x0.8 or x1.25 by the denizen's resistance. Spells are compared in the same rooms.

**Wade B (Aspect of Kkractle), base for each denizen:** surge 1353-1420, stormhammer 1153-1211 (x0.85 of the surge in the same rooms: 1153/1353, 1211/1420, 1271/1491, 1033/1155 = x0.89), staffcast 642 where the surge did 1420, and 718 where it did 1291-1355.

| Base damage for each second | Equilibrium | 1 denizen | 2 | 3 | 4 |
|---|---|---|---|---|---|
| Elemental surge (all in the room, no mana in AB) | 2.81 s | 505 | 1011 | 1516 | 2021 |
| Stormhammer (3 at most, 1200 mana) | 4.69 s | 258 | 516 | 775 | 775 |
| Staffcast (one) | 1.56 s | 412-460 | 412-460 | 412-460 | 412-460 |

- **Stormhammer never beats the surge**, at any number: the surge at 2 denizens does more than stormhammer at 3. So with the boon and the beast near, the surge is also the hit of a pull and of the kite (v4.7.579; before, those two cast stormhammer at 3+).
- **Stormhammer beats the staffcast at 3** (+68% to +88% in wade B; +18% in wade A, where our boons raised the staffcast more: 2646 x 3 in 4.22 s against 2235 in 1.40 s). At 2 it is +12% to +25% in wade B and -21% in wade A, for 1200 mana and a 3 times longer wait: the user's line of 3 is right.
- **The 30 s procs go first at 2+.** Wade A, base for each denizen: Hellfumes 3195 in 2.80 s (1141 a second), Flood 4260 in 2.80 s (1521), Quake about 6229 in 2.24 s (2781; its base is the least certain), against stormhammer 2646 in 4.22 s (627). Two denizens under any of them are more than three under stormhammer.
- **One denizen:** the surge is equal to the staffcast or up to 23% better in base damage. The user's rule is the staffcast. It hits 1.8 times as often (Cleave and other effects of each hit) and leaves us free to move after 1.56 s.
- Not measured: Simultaneity (Master of Four), Gust, Deepfreeze, and Cleave's share. Few stormhammers: 11 casts, 33 hits.

### Ashbeast (do-not-kill)
Magi's Artificing fire summon shows in "Denizens Here" as **"a blazing ashbeast"**. It is on the basher `ownDenizens` ignore list (`002_Check_For_Any_Missing_Variables.lua`) so it's never auto-learned or targeted (seeded default + back-filled into old saves).

### Reload-safety
`battleRage_Timers`, `tBals`, and `bashStats` are created only inside `levilogin()`, so a SYSUPDATE/reload that doesn't re-fire login left them nil and crashed the always-live bashing path. All now have load-time idempotent inits at the top of `basher/001` (and `basher/003` for bashStats). See AGENTS.md → "Reload-safety".

### Still needs in-game capture
- **Stormbolt Sensitivity land-line** (apply: `…inciting sensitive nerves across his skin`; fade: `The lightning cracking around <denizen>'s sensitive skin fades away`) — to add the denizen-state capture so the rotation skips Stormbolt when Sensitivity is already up.
- Confirm Dilation prints the existing aeon line (trigger 015) vs a new one.
- **Our own bloodboil**: the first-person cast line and the Miracle line are captured (2026-11-29); the heal line is inferred, not confirmed (a bloodboil whose heal does NOT trigger, within 30 s of the last, would show whether the line is absent). Then: does a bloodboil work while flying, does it end our reflection, does it drop our `touch shield` (see "The Hot Springs heal").

---

## The wield rule (2026-11-30)

The maintainer's rule, verbatim: "For magi we should always be wielding these two things / Wielded:
Left hand: staff569815 a primordial staff / Right hand: shield45368 a Shield of Absorption / For every
attack too!" Every Magi attack carries `wield left <staff>;wield right <shield>;` BEFORE the spell, in
the same send (never a separate one). One exception since v4.7.559: a PvP round that is queued ahead of the
equilibrium leaves them out, and it goes out only when GMCP shows both in hand (`ataxiaTemp.wieldedItems`). Ids:
`ataxia_magiHands()` (`ataxia/misc_scripts/038_Own_Items.lua`, v4.7.568): `magi.staff` / `magi.shield` if somebody set them. Then for
Leviticus the two items above, before the weapon slots (the scan fills the slot `staff` with the staff that does the most damage).
For everybody else the weapon slots `levi setup weapons set staff|shield <id>` (`none` = leave that hand alone), then the words
`staff` and `shield`. The PvP round before 2026-11-30 sent `wield <staff> shield`
(the item word "shield", no hand).

- **Syntax is INFERRED**: `WIELD LEFT|RIGHT <item>`. No help file is captured; our own trigger
  `leviticus/506_Staff_1.lua` already sends `wield left staff569815;wield right shield` and the Bard
  code uses `wield left lyre`. UNVERIFIED in a live round with the two ids.
- **Text**: `magi.wieldPrefix(sep)` (`levi_scripts/mage/004_Magi_Offense.lua`); the basher's helper is
  `ataxiaBasher_magiWield(sp)` (`basher/002`), which calls it and has a fallback with the same defaults
  when `magi` is nil.
- **Sites that carry it**: `magi.offense.buildRound` (PvP, and the stormhammer 005 through it);
  `ataxiaBasher_magiBashing` (basher/002), the ONE return point of every rung (erode, simultaneity,
  hellfumes, quake, flood, kite hit, deepfreeze, elemental surge, both stormhammers, staffcast,
  battlerage-only rounds, and the early bloodboil return), so `ataxiaBasher_magiKiteHit` is covered
  through the round; the reflection stand's `cast reflection at me` (basher/001); the Hot Springs eq
  cast `queue addclear eq <wield>cast bloodboil` (basher/001 `ataxiaBasher_magiHotSpringsCast`); the
  aliases `tr` (transfix), `stc` (staffcast), the manual stormhammer alias and the all-class
  Scytherus alias's Magi fallback.
- **Not changed**: `deffing/002` `simultaneity` and `ataxia/003_Queueing_Related` `cast reflection at
  me` (defence set-up sends, not attacks), `506_Staff_1.lua` (the fix-up reply to the staff refusal).
- Test: `src_new/tests/test_magi_wield.lua`.

## Fighting Against This Class
```yaml
# Cures are CONFIRMED (AFFLICTION SHOW, kb/raw/live/affliction_show/). Corrected 2026-10-12:
# scalded, ablaze and frostbite were given the wrong cures here.
priority_cures:
  - frozen / shivering / frostbite: "APPLY CALORIC (all three). Frozen is all glaciate needs; frostbite makes the next freeze strip your insulation AND land"
  - hypothermia: "APPLY RESTORATION to the body - until then you cannot cure frozen"
  - burning (ablaze): "APPLY MENDING to the body - two stacks is conflagrate's condition"
  - scalded: "Nothing cures it (time, 20 s). It slows your salve recovery, and while it is up their moderate fire sets you ablaze"
  - blistered: "Nothing cures it (time). It limits your movement"
  - fulminated: "EAT GOLDENSEAL/PLUMBUM - while it is up, every successful FOCUS paralyses you"
  - asthma: "EAT KELP/AURUM - while it is up you cannot smoke, so slickness can only be eaten off"
  - slickness: "EAT BLOODROOT before the kelp stack when two or more kelp afflictions are up: one herb opens the salves, and the asthma costs two or more. A Magi player names the other order as the mistake that their lock waits for (classlead #48). Algedonic.AntiMagi and the prompt heartbeat do this since v4.7.560. Before, it sent FOCUS while we were fulminated and slick, and that FOCUS paralyses us"
  - haemophilia: "EAT GINSENG - restore clotting"
  - sensitivity: "EAT KELP - reduce their damage"
  - calcified_torso: "APPLY RESTORATION to the body before it completes, or the torso takes extreme damage"

dangerous_abilities:
  - destroy: "Instant kill when conflagrated + 40% health or less (WIKI)"
  - glaciate: "'terrible damage upon those that are already frozen' (WIKI); frozen is its only stated requirement"
  - mudslide: "At the right resonance one cast gives slickness, prone, a short stun, paralysis and anorexia (Tabethys's 'bonk')"
  - stormhammer: "High damage to up to 3 targets"
  - conflagrate: "Massive burn damage setup (two ablaze stacks)"
  - emanation_earth: "Calcifies your torso; slays you outright if you have serious internal trauma (WIKI)"
  - emanation_water: "Strips insulation (or freezes you a level), disrupts you and gives stuttering (WIKI)"
  - shalestorm: "Persistent earth damage with limb breaks"
  - convergence: "Bypasses shields at dissonance stage 4"

our_reaction: |  # Algedonic.magiOpener (algedonic_defense_1.0/003_Kill_Alarms), v4.7.563. Not yet seen in a duel
  THE WINDOW FOR A SHIELD is between the last piece of the opener and the MUDSLIDE: scalded, nausea, weariness, and fulminated or
  asthma, with no slickness and no paralysis yet. From the magma to the fulminate took 4.1 and 5.3 s, and the next cast came about
  1.8 s later (OURS, `kb/raw/logs/ours/2026-12-02_104923_Harkon.log`, 10:49:51.418 and 10:50:31.420). A shield blocks mudslide,
  magma, dehydrate and glaciate, and not the meteorite (records 3144, 3145, 2050, 3273).
  In a duel with balance and equilibrium ready: one shield, at most once in 20 s (it costs 3.4 s of our equilibrium), and a
  lock breaker that is due goes first. With a balance down: the box "MUDSLIDE IS NEXT", and the shield as soon as the balance is
  back (the vitals event asks again). With two attackers only the box. Nothing while we bash.

avoid:
  - "Letting burns stack to 2+ (conflagrate threshold)"
  - "Staying frozen: glaciate needs nothing else (their water and air resonance is not a stated requirement)"
  - "Standing in rooms with embedded vibrations"
  - "Letting the common opener (magma, dehydrate, dehydrate, fulminate) run to the mudslide on the fifth cast"
  - "Low health when conflagrated (destroy instant kill)"
  - "Letting shalestorm run unchecked (auto-triggers scintilla sparks for calcify pressure)"

recommended_strategy: |
  Apply caloric for frozen, shivering and frostbite, and mending for burning, as early as you can;
  scalded and blistered only wear off.
  Eat kelp for asthma (frostbite is caloric, not kelp).
  Eat goldenseal for fulminated before you rely on FOCUS: while it is up a successful focus paralyses you.
  Leave rooms with embedded crystals when possible.
  The common opener is four casts (about 9.3 s of equilibrium) before the mudslide, and it keeps your
  eating balance busy (nausea, weariness, fulminated, asthma); break it before the fifth cast.
  Watch for meteorite shield-strip variants (they adapt to resonance state).
  Haemophilia is their class lock aff — cure with ginseng.
  Strip shalestorm if possible — it provides free limb breaks and enables scintilla automation.
```

---

## Reference Files
**None of the four files below is at that path any more (checked 2026-10-12).** The game text for this class is in `kb/raw/wiki/Elementalism.wiki`, `Crystalism.wiki` and `Artificing.wiki` (WIKI), `kb/raw/live/affliction_show/` (CONFIRMED) and `kb/raw/players/magi-tabethys-2026-10-12.txt` (PLAYER).
- `C:\Users\mikew\Downloads\xMagi.lua` — Aegoth/Tabethys decision tree (fully implemented). Its authorship is recorded three ways (see Tabethys's core rotation), and its glaciate gate cannot now be checked
- `C:\Users\mikew\Downloads\magi2.mpackage` — State-tracking triggers (fully implemented)
- `C:\Users\mikew\Downloads\magiaddtriggs.mpackage` — Display-only duplicates (no tracking value)
- `C:\Users\mikew\Downloads\ExpertDiagnoser.mpackage` — Generic target cure tracking system (equivalent to V3)
