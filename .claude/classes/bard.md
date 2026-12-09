# Bard

## Metadata
- **Type**: Base Class
- **Combat Style**: Affliction | Damage
- **Difficulty**: Medium
- **Lock Affliction**: Voyria (blocks immunity elixir sip)

## Skills
```
Composition: Song-based abilities and harmonics
Bladedance: Combat dancing with rapier
Sagas: Storytelling abilities and effects (default)
  -OR-
Woe: Alternative Cyrene-exclusive skill
```

## Specializations
```yaml
Sagas:
  description: "Default storytelling abilities"
  style: "Narrative-based combat effects"
  unlock: "Default for most bards"

Woe:
  description: "Cyrene-exclusive variant"
  style: "Alternative to Sagas"
  unlock: "Cyrene city exclusive"
```

## Kill Routes

> Implemented in `bard/001_LeviBard.lua` via `bard.dispatchOne()` / `bard.dispatchTwo()`
> (backward-compat globals `levibardone()` / `levibardtwo()`). There is NO "resonance"
> mechanic anywhere in the offense code — the routes below are what the dispatch chain
> actually does with rapier `blade <move>` attacks.

### Primary Kill: Limb-Prep Sunrise / Sunset
```yaml
type: limb
summary: Prep all four limb groups with rapier hits, then fire sunrise/sunset

prerequisites:
  - head + arm + torso + leg all "prepped" (bard.calcPreps: hits + rapierdamage >= 100)
  - rapierdamage = ataxiaTables.limbData.bardRapier

steps:
  1: "Progressive limb prep — highsun (head/arm), jab (torso), heelsnap (legs)"
  2: "Each blade move also delivers a refrain (see selectRefrain priority table)"
  3: "Once head+arm+torso+leg prepped: 'blade sunrise <target> <left|right> <refrain>'"
  4: "bardsunset flag routes to 'blade sunset <target> <side>' (envenom-fang variant)"

notes: "dispatchOne owns the sunrise kill chain; dispatchTwo is tempo-gated sunset."
```

### Alternative Kill: Crescendo / Finale Burst
```yaml
type: damage
summary: Build crescendo, then trigger finale for the burst kill

prerequisites:
  - tAffs.crescendo built on target (crescendo is a Bard aff, cured by ash)
  - bladefinale flag set (finale is ready)

steps:
  1: "Attacks build crescendo (tracked via tAffs.crescendo)"
  2: "When bladefinale == true, dispatchOne fires 'blade flick <target>;finale <target>'"
  3: "dispatchTwo fires 'finale <target>' directly"

notes: "combatEcho shows [CRES:n] while building, [FINALE] when bladefinale set."
```

### Alternative Kill: Affliction Lock
```yaml
type: affliction
summary: Deliver refrains via blade moves to stack afflictions toward a lock

steps:
  1: "Each blade move carries a refrain from the priority table (selectRefrain)"
  2: "Use bladedance venoms for additional pressure"
  3: "Stack toward true lock"
  4: "Apply voyria to block immunity sip"
  5: "Damage to death through lock"

required_afflictions:
  - asthma: "blocks smoking"
  - anorexia: "blocks eating"
  - slickness: "blocks applying"
  - paralysis: "blocks tree"
  - impatience: "blocks focus"
  - voyria: "blocks immunity elixir (class-specific)"
```

## Offensive Abilities

The offense uses a single command family — `blade <move> <target> [<limb>] <refrain>` — plus
`finale <target>`. There is no SING/TUNE/SLASH/THRUST/RIPOSTE/RECITE in the code.

```yaml
# Bladedance — the one attack family (bard/001_LeviBard.lua)
blade:
  skill: Bladedance
  balance: bal
  effect: "Rapier strike; also delivers a refrain and preps a limb"
  syntax: "blade <move> <target> [<limb>] <refrain>"
  moves:
    - highsun: "head / arm prep"
    - jab: "torso prep"
    - heelsnap: "leg prep"
    - flick: "refrain delivery / crescendo build (default PvE attack)"
    - punctuate: "shield/rebounding bypass (used when target shielded or rebounding)"
    - sunset: "limb finisher (bardsunset routes to envenom-fang jab variant)"
    - sunrise: "kill finisher once head+arm+torso+leg prepped"
    - flourish: "NO damage; advances TWO dance positions (front->back, side->front, back->side). 2.10s balance, adventurers-only. Unused in PvP; the Deadly Flourish boon is what makes it a PvE attack (see below)"

finale:
  skill: Composition
  effect: "Crescendo burst kill"
  syntax: "finale <target>"
  gate: "fires when bladefinale flag is set (tAffs.crescendo built)"

# Refrain -> affliction priority table (selectRefrain, REFRAIN_AFFS)
# First entry whose aff the target LACKS is chosen; fallback = paean.
refrains:
  - paean: paralysis
  - ode: asthma
  - ghazal: slickness
  - elegy: lethargy
  - prosodion: sensitivity
  - bhajan: dizziness
  - gusheh: addiction
  fallback: paean

# Dispatch / commands (bard/001_LeviBard.lua)
dispatch:
  entry_points:
    - "bard.dispatchOne()  (alias/global: levibardone) — sunrise kill route"
    - "bard.dispatchTwo()  (alias/global: levibardtwo) — tempo-gated sunset route"
  offense_aliases:
    - bardstatus: "status display (preps, tempo, crescendo, refrain)"
    - bardreset: "reset dispatch state + bare globals"
    - barddebug: "toggle bard.config.debug echo"
    - bardecho: "toggle bard.config.echoStrategy per-attack echo"

# Rebounding / shield counter
punctuate_gate:
  effect: "Both dispatchers switch to 'blade punctuate <target> <refrain>' when the target has shield or rebounding — punctuate bypasses rebound (bard.hasShield()/bard.hasRebounding())"

# Bardflick gate
bardflick:
  effect: "Each dispatch sets global bardflick via checkAffList(FLICK_AFF_LIST, FLICK_AFF_THRESHOLD): true when target has >=3 of the 14-aff FLICK_AFF_LIST"

# Sunset envenom mechanic
sunset_envenom:
  effect: "When bardsunset set, dispatchOne wields a fang, envenoms with slike, and jabs (queues 'slike' into envenomList) instead of the lyre/rapier prefix"
```

**Tempo / footwork also drives PvP routing:** `bardtempo` (back/side), `bardtempostance`
(Adagio/Moderato/Allegro), and `bardtemposequence` select `sunset` vs `flick` inside
`dispatchTwo` — not just the bashing footwork loop (see Bashing).

**Symphony / harmonics:** when `ataxia.bardStuff.symphony` is set and `bardHarmsInRoom`, the
system wields the instrument and sends `play symphony`; missing harmonics trigger
`call harmonics` / `whistle for songbird`. Toggles live under `ataxia.bardStuff`
(`instrument`, `symphony`, etc.) -- see `bard/001_LeviBard.lua` and `010_Prompt_Running.lua`.

## Defensive Abilities
```yaml
fitness:
  skill: Bladedance
  effect: "Passively cures asthma"
  cures: [asthma]
  blocked_by: [weariness]

harmonic_shield:
  skill: Composition
  effect: "Song-based damage absorption"
  syntax: "SING HARMONY"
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
notes: "The PRIMARY kill route is limb-based. bard.calcPreps() marks a limb 'prepped' when
  hits + rapierdamage (ataxiaTables.limbData.bardRapier) >= 100. Prep head+arm+torso+leg,
  then 'blade sunrise' / 'blade sunset' finishes. Refrains ride along each blade move."
```

## Bashing (PvE)
```yaml
attack_command: "blade flick <target> nomos"   # default; 'blade punctuate <target> nomos' when the bashPunctuate toggle is on (psychic-resistant denizens); 'blade flick <target> paean' while the Warmarch boon is active; 'blade flourish <target>' REPLACES the swing once every 15s while the Deadly Flourish boon is held (v4.7.301, see below)
attack_skill: Bladedance
warmarch: "Mnemosyne 'Warmarch' boon makes the paean refrain hit denizens (+100% psychic). While bardWarmarch is set, flick becomes 'blade flick <target> paean'. Set on boon claim / seeing it in the BOONS list; cleared on Mnemosyne run start/end (triggers 001/009/010)."
mechanic:
  position_tracking: "bardtempo (front/side/back) is set by tempo/001-003 off the game's position lines. UNTIL v4.7.313 THOSE PATTERNS TOOK `\\w+` FOR THE PARTNER'S NAME -- a player's one word, never a denizen's 'a royal guard of Zanzibaar' -- so in PvE the position was NEVER updated: Shadow Tempo's back-bonus rule (v4.7.241) never saw 'back', and the footwork flourish, seeing a 'front' that never changed, flourished on every balance in a live log (back -> side -> front -> back, no attack ever landing). Now `.+?`. The pick also latches ONCE PER VISIT TO THE FRONT, released only when the position is seen to leave it, so a stuck flag costs one balance rather than every balance."
  footwork_tempo: "The dance auto-cycles front -> side -> back -> loop as you attack. Tempo/stance sets attacks-per-position before you're carried onward: Adagio 4/4/3, Moderato 3/2/2, Allegro 2/1/1, VIVACE 1/6/3 (ABADMIN 3159), none 5/2/1. Tracked by bardtempo/bardtempostance/bardtemposequence (tempo triggers; Vivace's line captured live 2026-09-16, tempo/008)."
  back_bonus: "Bladedance attacks vs denizens deal BONUS DAMAGE from the back position (AB FOOTWORK). The bashing goal is to maximize back-position uptime."
battlerage: "ataxiaBasher_bardBattlerage() (basher/001). Priority: culling blade (reap, off cooldown + >=36 rage; Bard is excluded from the global culling check and owns it here) > charm 2nd denizen (2+ denizens, >=32 rage) > trill target (2+ denizens, >=28, off ~42s cd) > howlslash (>=36) > moulinet (>=14)."
lifecycle:
  bash_start: "basher_engaged() (genrunning/003) sets tempo (bashTempo) and calls ataxiaBasher_bardCompose() ONCE."
  compose: "ataxiaBasher_bardCompose() (basher/002) wields the lyre (required to perform), composes bashCompose, and arms the 15-min 'Bard Performance' timer. Compose is NOT done per attack, and only ever runs when not performing (bash start / timer expiry / 'not performing' trigger), so no 'performance end' is needed. Debounced to one compose per 2s."
  refresh: "The performance lasts 15 min. On timer expiry the Bard Performance timer (timers/004) re-runs ataxiaBasher_bardCompose(); disengage disables the timer so it never fires while idle. If it lapses early, the 'You can hardly manipulate a grand performance...' line (performance_tracking/005) also re-composes while bashing."
config:
  bashTempo: "ataxia.bardStuff.bashTempo (default 'vivace' since v4.7.311; a saved 'moderato' is migrated once). Sent as 'TEMPO <name>' at bash start. Alias: 'bashtempo <vivace|adagio|moderato|allegro|none>'. 'none' = unmanaged."
  footworkFlourish: "ataxia.bardStuff.footworkFlourish (default TRUE since v4.7.312, user: 'We should flourish from the front to get to the back'; a v4.7.311 save's false is migrated once). 'bashflourish on|off|always': BLADE FLOURISH at every return to FRONT (front -> back), boon or no boon. ON does it when the numbers of 'Tempo: the numbers' say that the lost balance pays (ataxiaBasher_bardDanceRates, from the GAME's tempo line and the measured back bonus; v4.7.562); ALWAYS drops the rule (every return to front, whatever the tempo); OFF leaves flourish to the boon (ataxiaBasher_bardFootworkFlourishPays, basher/002)."
  bashCompose: "ataxia.bardStuff.bashCompose (default 'paean prelude scherzo sonata maqam') = paean song + prelude/scherzo(regen)/sonata(cleanse)/maqam(crit)."
  bashPunctuate: "ataxia.bardStuff.bashPunctuate (default false). Toggle with the 'bashpunctuate' alias; true -> attack becomes 'blade punctuate <target> nomos' for psychic-resistant denizens (002_Class_Bashing.lua:876)."
tempo_choice:
  vivace: "DEFAULT since v4.7.311. 3 of every 10 hits from the back (30%) alone, 3 of every 4 balances with a flourish at each return to front. Weakness: alone, its first back hit is hit #8, so on mobs dead in <8 hits it is no better than no-tempo. First by about 1% over Moderato. See 'Tempo: the numbers'."
  moderato: "The old default (2 of every 7 hits, first back at hit #6). 1% behind Vivace; flourish pays on it from a back bonus of 88% (Shadow Tempo)."
  allegro: "Reaches back fastest (hit #4) -> best ONLY on very short kills (~5 hits) with a big back bonus. Flourish never pays on it."
```

## Tempo: the numbers (redone 2026-12-02 with the game's cycle for Vivace)

**Vivace is 1, 6, 3** (ABADMIN 3159, captured 2026-11-13; the developer in classlead #265: "Possibly new tempo: 1, 6, 2-3"). The AB
text that was pasted on 2026-09-16 said 1, 6, 5, and the first table here used it.

Model: every attack is one balance (flick 2.10 s, flourish 2.10 s, BASE). A front or side hit does 1.00; a back hit does 1+B, where
**B is the bonus of the back position against denizens. Its base value is not known** (AB Footwork says only "bonus damage"); Shadow Tempo
sets it to 100%. A flourish does 0 and jumps from the front to the back (AB Flourish 3151). A new target starts at the front. Damage per balance:

| tempo | back share | B=50% alone | B=50% +flourish | B=100% alone | B=100% +flourish | flourish pays from B |
|---|---|---|---|---|---|---|
| none 5/2/1 | 12.5% | 1.06 | 0.75 | 1.13 | 1.00 | never |
| allegro 2/1/1 | 25.0% | 1.13 | 0.75 | 1.25 | 1.00 | 200% |
| moderato 3/2/2 | 28.6% | 1.14 | 1.00 | 1.29 | 1.33 | 88% |
| adagio 4/4/3 | 27.3% | 1.14 | 1.13 | 1.27 | 1.50 | 53% |
| **vivace 1/6/3** | **30.0%** | **1.15** | 1.13 | **1.30** | **1.50** | **56%** |

Balances to kill a denizen of H front hits (a simulation of the dance from the front): at B=50% Vivace needs 9 for H=10, 18 for H=20 and 27
for H=30; Moderato needs 9, 18 and 27 too. At B=100% Vivace with flourish needs 7, 14 and 20; Moderato with flourish 8, 15 and 23. At H=5 nobody
gains more than one balance.

**What follows:**
- **Vivace is still first, but by about 1% over Moderato** without flourish. With 1, 6, 5 it looked like 6%.
- **A flourish is a trade, and on Vivace it pays only from B=56%.** So the policy (`ataxiaBasher_bardFootworkFlourishPays`) calculates both
  numbers from the tempo and the bonus. Until v4.7.560 it always did it on Vivace, which cost about 2% at B=50%, and gave 15% with Shadow Tempo.
- **The package measures B (v4.7.562):** `ataxiaBasher_bardBackHit` compares each back hit with the mean of the front and side hits on the same
  denizen (no critical hits, no Shadow Tempo). From 20 back hits on, the measured number decides; before that the guess of 50%. Type
  `bashflourish` to see the number and the two results. The old tempo rule for Adagio, Moderato and Allegro comes out of the same formula.
- **Lessons:** Tempo (703) gives +15% (B=50%) to +30% (B=100%) with Vivace alone. Flourish (1924) adds nothing at B=50% and 15% at B=100%.
  Tempo first.
- **Vivace's tempo line, captured 2026-09-16:** `Your feet move in vivace perfected, speeding
  each step within a new blade's song.` -- exactly the inferred wording, so `bardtempostance`
  reads "Vivace" and the footwork flourish is live on it.
- **The ABs pasted 2026-09-16 show BOTH Tempo and Flourish as Known: No.** Until Tempo is learned
  the character is on no-tempo (5/2/1) and every `TEMPO vivace` at bash start is refused; the
  footwork policy reads the GAME's tempo line and so correctly stays off. A Deadly Flourish claim
  without Flourish learned would send a refused `blade flourish` every 15s -- one wasted balance
  each; the fire line was captured on 2026-09-15, so which character/session that was is worth
  checking.

## Bladedance dances (defences)
```yaml
# Confirmed from AB, 2026-08-06. All dances are DEFENCES: they appear in DEF and are raised
# with DANCE <name>. They are MUTUALLY EXCLUSIVE -- AB HAWKSTEP: "you can only dance one
# thing at a time, so the hawkstep is exclusive with the dance of the harrying, for example."
# Never put two of them in one keepup profile; the system would re-raise each in turn forever.
exclusivity: "one dance at a time -- raising any dance drops the current one"
dances:
  harrying:
    syntax: "DANCE HARRYING"
    cooldown: "2.50 seconds of balance"
    ab_effect: "Swift rapier blows keep the enemy pinned inside your encirclement. The blows typically do no real harm, but the threat of the point makes it hard for even a fleet foe to escape."
    abadmin_id: 3166
  hawkstep:
    syntax: "DANCE HAWKSTEP"
    cooldown: "2.50 seconds of balance"
    ab_effect: "Swift motion and exacting precision. While dancing it, attempts to hinder YOUR escape from a room (rites of piety and the like) are less likely to succeed."
    abadmin_id: 3193
  wavedance:
    syntax: "DANCE WAVEDANCE"
    cooldown: "2.00 seconds of balance"
    ab_effect: "You will NOT be parried while dancing, but you also do NO limb damage."
    abadmin_id: 3242
system_wiring:
  eligibility: "ataxiaTables.classDefences.bard (deffing/004) -- lets defadd/keepadd accept them"
  display: "ataxiaTables.defenceWords.bard (deffing/004) -- renders 'Hawkstep (dance hawkstep)' in `defs valid`"
  gmcp_names: "UNCONFIRMED for hawkstep/wavedance. `harrying` is confirmed GMCP-tracked; the other two are assumed to use the same bare-word naming. A live DEF capture while dancing each would settle it -- if they differ, fix deffing/004 and BARD_DANCES in basher/002."
open_question: |
  The bashing dance-picker (ataxiaBasher_bardWantDance, basher/002) selects wavedance for
  bosses on the stated basis of "ignoring 75% of resistance", and hawkstep for crowds/deep
  ripples on the basis of "25% damage resistance". NEITHER number appears anywhere in the AB
  text above, which describes hawkstep as escape-assurance and wavedance as unparryable /
  no-limb-damage. Those bashing rationales are therefore unverified and possibly wrong; the
  picker's behaviour has not been changed pending confirmation.
```

## Fighting Against This Class
```yaml
priority_cures:
  - asthma: "Restore smoking ability"
  - slickness: "Restore salve application"
  - anorexia: "Restore eating ability"
  - paralysis: "Restore tree usage"
  - dissonance: "Cure song afflictions"
  - diminished: "EAT BELLWORT when it alone holds back our class cure: it stops the active cure of EVERY class (ABADMIN 3165)"

dangerous_abilities:
  - highsun_head_from_behind: "Gives diminished, after paralysis and generosity. 'Diminished prevents the use of any active cures while afflicted with it' (ABADMIN 3165): no FITNESS, SHRUGGING, BLOODBOIL"
  - finale_burst: "Crescendo -> finale high burst damage (cure crescendo with ash)"
  - refrains: "Affliction pressure delivered by blade moves"
  - bladedance: "Rapier limb prep toward sunrise/sunset"

avoid:
  - "Letting crescendo build toward finale"
  - "Ignoring refrain afflictions"
  - "Letting lock afflictions stack"
  - "Letting all four limb groups get prepped (sunrise/sunset kill)"

our_reaction: |  # v4.7.560. Not yet seen in a fight
  ataxia_canActive() is false while we have diminished, for every class, so the lock-breaker sends no cure that the game
  refuses and a shield does not wait for one. Algedonic.diminishedFirst: diminished is eaten first when it ALONE holds the class
  cure, a lock grows, the kelp stack is two or more, we can eat and we are not paralysed. The prompt heartbeat asks the same
  function, so it does not take the slot back for asthma. FINALE needs five stacks of crescendo (ABADMIN 3189): at four,
  crescendo keeps the slot also while we are paralysed in a group fight. Two lock afflictions go before it, because FINALE only
  hinders. No filed log shows a class cure under diminished: the
  block rests on the record and on a player's report (classlead #46). One success line under it disproves the rule.

recommended_strategy: |
  Cure crescendo (ash) before finale lands.
  (Our tracker: an ash eat with crescendo up is charged to crescendo alone. This is measured only with no
  other ash affliction up (kAQnlFAW, L8LSw7xD). With another ash affliction up, which one the eat takes is
  unknown (kb/mechanics/foundations.md #6), and crescendo-first is an assumption, herbs/006.)
  Cure refrain afflictions quickly.
  Prioritize curing lock afflictions.
  Apply weariness to block their Fitness.
  Rebounding helps slow their attacks.
  Don't let voyria stick or you can't sip immunity.
```

## Implementation Notes
```
Fixed 2026-11-08, not yet run in Mudlet: vibrato and tremolo (limb_hits_unorganised/003, 004) called a helper deleted
in 3c312975 and threw before setting ataxiaTemp.tvBal. The parry branch of six blade_dance triggers and of the morningstar
whirl (616) no longer throws on killTimer(numbRight) after a left-arm numb, so the parried limb is recorded.

Offense entry points (bard/001_LeviBard.lua):
- bard.dispatchOne() / levibardone()  — sunrise kill route, sunset tempo
- bard.dispatchTwo() / levibardtwo()  — tempo-gated sunset, shorter chain
- Shared preamble bard.preDispatch(): sets bardflick, clears envenomList, runs calcPreps.

State machine:
- Crescendo builds via tAffs.crescendo; bladefinale flag => finale burst.
- bardflick set when target has >=3 of FLICK_AFF_LIST (14 affs), threshold 3.
- Refrain chosen by bard.selectRefrain() from REFRAIN_AFFS priority list (fallback paean).
- Rebounding/shield => 'blade punctuate' (bypasses rebound).
- Bare globals owned by triggers: bardtempo/bardtempostance/bardtemposequence,
  bardsunset, bardsunrise, bladefinale, rapierdamage, envenomList.

Edge cases:
- Voyria is their class-specific lock aff
- Bladedance allows venom application (sunset envenom-fang jab, slike)
- Crescendo builds and can burst via finale
- Sagas vs Woe have different abilities
```

## Movement in the tower: BACKFLIP, not LEAP (v4.7.217)

User, 2026-08-06: *"when in bard, we should BACKFLIP (direction) instead of Leap as it is
faster balance."* Acrobatics BACKFLIP recovers quicker than the chitin-greaves LEAP, and every
tactical move in Mnemosyne is a retreat made because something is going badly -- the balance we
get back is the balance we spend curing.

Applied in `S._tacticalGo` (`mnemosyne/009_Swarm_Tactics.lua`) via `S.moveVerb(dir)`: the pull
retreat, the low-HP escape, the re-entry and the forced disengage. The normal sweep already
WALKS (`_exploreMove` sends a bare direction), so there was never balance to save there.

**LEAP is kept wherever a wall is known to stand** -- `_escapeSuffix` wall-mode (both
branches), the wall-mode re-entry, and the explorer's "a wall blocks the way". Those jumps
exist to clear our OWN icewall, and greaves-LEAP is the ability confirmed to do that in both
directions (it is why re-entry needs no melt). **Whether BACKFLIP crosses an icewall is not
confirmed**, and guessing wrong is not a slow move -- it is a silent no-op in the indoor low-HP
escape, i.e. the anti-death ladder livelocking at crash HP, the exact failure the LEAP was
introduced to fix. `moveVerb` disambiguates from `wallRaised[room]` and falls back to LEAP when
the wall state cannot be resolved.

*Open:* if backflip does clear icewalls, the wall branch can be dropped and all four sites
converted. One in-game test settles it -- raise a wall with the bracers and backflip that edge.

## Acrobatics defence

The defence is toggled with `acrobatics on` / `acrobatics off` (not `defence acrobatics`).

## The bash performance: the attack eats the lyre (v4.7.232)

`ataxiaBasher_bardCompose` sent `remove lyre;wield left lyre;compose ...` **raw**, and the
basher dispatches an attack on the next prompt -- which **re-wields the shield into the left
hand**. The lyre was pulled out between `wield` and `compose`, so compose failed with *"How are
you going to perform a song without your instrument wielded?"* while the echo still said
*"composed"*. We announced a performance that never started, then bashed unbuffed for 15
minutes.

The fix needs BOTH halves, either alone still loses the race:

1. **One queued line** -- `queue addclear free remove lyre;wield lyre;compose <list>` -- so the
   three run in order and each waits for what it needs.
2. **`ataxiaTemp.bardComposeHold` gates `ataxiaBasher_attack`** (same place as `swarmHold`,
   because several triggers call `attack()` directly). Bounded by a timer AND released by the
   performance-duration line, so it cannot wedge.

*General shape: any multi-command setup that changes what is in our HANDS races the attack
dispatcher, because the attack re-wields. Queue it and hold the attack.*

## Battlerage runs on the SHARED slots (v4.7.230)

Bard owns no rotation table. `moulinet` gates on `battleRage_Timers.small`, `howlslash` on
`.large`, `trill` on `.special`; `cyclone` carries its own epoch stamp
(`ataxiaTemp.bardCycloneAt`) and **`charm` is deliberately not cooldown-gated**.

Those names were missing from `BR_READY_MAP`, so *"You can use Moulinet again."* was matched by
trigger 328, passed to `ataxiaBasher_brReady`, found nothing and was **dropped** -- we then waited
out the rest of a hardcoded 17s timer the game had already ended. Now mapped. **Do not map
`charm`**: clearing a slot on its ready line would free an unrelated ability.

## Shadow Tempo (boon, v4.7.241)

*"Increase the bonus damage when striking denizens from the back position with bladedance
attacks to 100%."*

Bladedance moves us around the target on its own -- *"carries you with lethal promise to the
blindspot"*, *"carries you back around to face"* -- so the back position arrives without being
chosen. Doubling its bonus makes it worth **keeping**: `charm` and `trill` are the two abilities
that reposition us, so while `mnemShadowTempo` is held AND `bardtempo == "back"` they yield to
plain damage.

Reads `bardtempo`, which the tempo triggers (`tempo/001-004`) have maintained all along -- a
second position flag would have been two sources of truth for one fact. Gated on the boon:
without it the back bonus is small and the crowd abilities are worth more.

**The test is `ataxiaBasher_bardDoubledBack()` (basher/001).** It had the name `ataxiaBasher_bardBackBonus` until v4.7.591. Since
v4.7.562 a later script (basher/002) gave that name to the SIZE of the bonus, a number, which is always true in Lua. So for that
time every bard hunt skipped charm and trill, with or without the boon (seen in the live client with `debug.getinfo`).

## Deadly Flourish (boon, v4.7.301)

*"Your bladedance flourish ability now deals additional cutting damage to all denizens in your
location when used on a denizen. This can only occur once every 15 seconds."* User: *"if we have
this boon, we should use flourish every 15 seconds."*

**AB Flourish (Bladedance 3151, in-game AB 2026-09-16):** `BLADE FLOURISH <target>`, **2.10
seconds of balance**, "Works on/against: Adventurers and denizens" (the wiki's "Adventurers"
was stale). *"This elegant flourish with your blade may
not inflict any harm, but it'll certainly give you the opportunity to adjust your footwork while
your partner is spellbound by your peerless grace. In practice, you will advance two positions
through the bladedance immediately (so from front to back, side to front, back to side)."* First
time this ability appears anywhere in the package -- nothing in PvP uses it.

**What the AB dictates** (`ataxiaBasher_bardFlourish`, `basher/002_Class_Bashing.lua`):

| Fact | Source | Handling |
|---|---|---|
| 2.10s of BALANCE, same as flick | AB | it **REPLACES the swing** (the Songstep rule: eq rides, balance replaces); the battlerage still rides. A flourish round has no flick in it -- that is the price the user has accepted for the AoE |
| "Adventurers and denizens" (AB 3151, pasted 2026-09-16 -- the wiki text used on 2026-09-14 said adventurers only) | AB | the boon is NOT the denizen permit; flourish works on denizens natively. The `type(target) == "number"` gate stays because the basher's targets are denizens and a player target is never its business |
| once every 15s | boon | `FLOURISH_CD` 15s, send-side stamp + the v4.7.129 in-flight replay hold (`bardFlourishPendingAt`, 4s), because the flourish fire line is **uncaptured** -- move the stamp to the confirmed line once one is seen |
| "all denizens in your location" | boon | **2+ denizens** (v4.7.313, user: "only use flourish with multiple denizens and the boon, or in the front stance to get to the back stance" -- the later instruction; v4.7.302 had removed the gate at the user's request). The footwork policy covers the lone mob |
| advances TWO positions | AB | **the moment matters for footwork** (below) |
| shielded target | -- | skipped, so the punctuate breaks the shield first (the dance's rule); a Songstep dance switch outranks it for the same balance |

**Footwork is why WHEN matters.** The whole bard basher is built around the back-position bonus
(AB Footwork, doubled by Shadow Tempo), and a flourish moves us two positions:

| From | To | Verdict |
|---|---|---|
| front | back | best case -- straight to the bonus position, skipping every front and side swing the tempo would have charged |
| back | side | forfeits the remaining back swings, but lands two hits from back again where the natural cycle (back -> front) is five away |
| side | front | **the one loss** -- two hits from back becomes five |

So the pick **never fires from `side` while `bardtempo` is readable** (the same flag Shadow Tempo
reads, maintained by `tempo/001-004`). The hold is bounded twice over: the dance itself carries us
out of side within four hits (adagio), and `FLOURISH_SIDE_HOLD_MAX` (10s) caps it in case the
flag goes stale -- a flourish's own two-step jump may not print the position line we track. An
unreadable position (`nil`/`false`) fires: the user's rule is every 15 seconds, and a hold on a
fact we cannot read is a hold we cannot justify.

**Fire line, captured 2026-09-15** (highlighted chartreuse bold, `highlighting/062`):

```
You weave a Soulpiercer through the air in a dazzling display, the music of your bladesong
sweeping forth to wash over Seasone the Industrious while your feet shift to a new stance.
```

Two substring fragments (`through the air in a dazzling display` / `while your feet shift to a
new stance`) because it wraps at the player's width. Neither contains the word "flourish" -- the
only "flourish" lines in the tree are HIGHSUN's (*"With a flourish of <weapon> you step smoothly
into..."*, `blade_dance/005`) and an enemy bard's. It feeds `ataxiaBasher_bardFlourishConfirm`:
the 15s restarts from the LANDED moment (the queued flourish executes a balance after the pick's
send stamp) and the in-flight replay is released. The send-side stamp stays as a floor -- the line
prints with or without the boon, so it does not latch the flag, and a missed confirmation must
cost one window rather than a re-fire every hold. The boon's own AoE line is still unseen.

Flag `mnemDeadlyFlourish`: BOONS row (`mnemosyne/084`), claim intercept, run-start reset,
confirmed run-end reset (+ the three `ataxiaTemp.bardFlourish*` stamps). Seeded in
`010_Boon_Seed.lua` with the description above, no rarity (not shown on the capture).

## Group round (`sr`)

### Design

Entry: `bard_groupDispatch()` in `src_new/scripts/levi_ataxia/levi/levi_scripts/bard/002_Bard_Group.lua:141`.
The installed `sr` alias routes Bard to `bard_groupDispatch` with the reason "damage and support"
(`src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua:132`, `:134`).
If the dispatch function is missing, it logs and echoes the missing-script refusal (`:137`, `:138`).

Choose **damage with group support**. This is a design inference from the following evidence.
Flick lands with damage, crescendo and earworm in
`kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_L8LSw7xD.txt:178`.
Torso Jab lands damage in `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_kAQnlFAW.txt:1337`.
The shared refrain list supplies pressure, but does not contain anorexia or impatience
(`src_new/scripts/levi_ataxia/levi/levi_scripts/bard/001_LeviBard.lua:88`).
Those are cure blockers in `kb/afflictions/README.md:72` and `:76`. This round therefore does not claim a
complete lock. It uses the called target without waiting for the solo limb preparation plan.

The earlier "Finale burst kill" description in this dossier is not a reliable design premise.
The game record says Finale ends the current performance and lists effects that depend on its song
(`kb/raw/abadmin/composition_finale_3189.txt:7`, `:13`). The group round does not consume
`bladefinale`, `bardsunset` or `bardsunrise`; its decision is at
`src_new/scripts/levi_ataxia/levi/levi_scripts/bard/002_Bard_Group.lua:111`.
Both Bard variants share the selected skills according to `kb/classes/bard.md:9` and `:77`.
The implementation requires Bard but no invented specialization field.

### Rungs, first match wins

`<refrain>` is always the existing `bard.selectRefrain()` result. Its definition is
`src_new/scripts/levi_ataxia/levi/levi_scripts/bard/001_LeviBard.lua:172`.
The order is paean, ode, ghazal, elegy, prosodion, bhajan, gusheh, then paean as fallback
(`001_LeviBard.lua:88`, `:97`). The helper reads `haveAff`, which delegates to V3 in
`src_new/scripts/levi_ataxia/levi/ataxia/017_Affliction_Management.lua:255`.

| Rung | Pick and reason | Implementation |
|---|---|---|
| Shield | `blade punctuate <target> <refrain>`. Clear the defence before a damage attack. If rebounding is also up, do not assume this press removes both. | `src_new/scripts/levi_ataxia/levi/levi_scripts/bard/002_Bard_Group.lua:114` |
| Rebounding | `blade punctuate <target> <refrain>`. Remove the aura to help the group. | `src_new/scripts/levi_ataxia/levi/levi_scripts/bard/002_Bard_Group.lua:119` |
| Earworm missing | `blade flick <target> <refrain>`. Damage while seeking Earworm as the dance advances. Do not mark Earworm on a send. | `src_new/scripts/levi_ataxia/levi/levi_scripts/bard/002_Bard_Group.lua:124` |
| Earworm tracked | `blade jab <target> torso <refrain>`. Damage with positional affliction support. | `src_new/scripts/levi_ataxia/levi/levi_scripts/bard/002_Bard_Group.lua:130` |

The defence helpers retain solo's V1 fallback for the text/GMCP gap; ordinary afflictions use V3
(`src_new/scripts/levi_ataxia/levi/levi_scripts/bard/001_LeviBard.lua:111`, `:118`, `:123`).
There is no new venom picker, limb counter, crescendo counter, timer or hit predictor.
Equipment uses the solo keywords, lyre and rapier (`001_LeviBard.lua:605`).

### Guards, queue and records

The checks are class, target, aeon, balance and equilibrium, target present, rebound hold, then prone-shield
hold (`src_new/scripts/levi_ataxia/levi/levi_scripts/bard/002_Bard_Group.lua:144`).
The prone-shield hold calls `ataxia_proneShieldHeldSay("the bard group round")`
(`002_Bard_Group.lua:159`). That helper supplies the throttled remaining-time message
(`src_new/scripts/levi_ataxia/levi/ataxia/ataxia/003_Queueing_Related.lua:791`).
`combatQueue()` runs next. Deliverance or a changed target stops the round before sending its prefix
(`002_Bard_Group.lua:166`, `:168`, `:169`). Otherwise the prefix is trimmed and sent before the
paralysis and both-arms-out holds (`:170`, `:175`, `:177`). Those holds preserve its commands.
The arm guard uses `ataxia_selfArmsOut`, whose definition checks each arm for broken, damaged or mangled
(`src_new/scripts/levi_ataxia/levi/ataxia/self_limb_tracking/002_Track_The_Damage.lua:183`).
Jab's game record states "Requires arms: 1" (`kb/raw/abadmin/bladedance_jab_3150.txt:32`);
Flick and Punctuate state the same (`bladedance_flick_3211.txt:33`, `bladedance_punctuate_3158.txt:16`).
Missing dependencies give a reason (`002_Bard_Group.lua:162`, `:178`). Holds return the reason,
echo it and log it when logging is on (`002_Bard_Group.lua:104`).

The combatQueue prefix is sent separately. The queue is `wield left lyre`, `wield right rapier`, then
the selected blade attack. The first entry uses `queue addclearfull free`; each following entry uses
`queue add free`, with its own send (`002_Bard_Group.lua:137`, `:187`). The old venom metadata is
cleared only for a round that proceeds (`002_Bard_Group.lua:186`). The last proposed round is diagnostic
session state in `ataxiaTemp.bardGroup`, not proof of a landed hit (`002_Bard_Group.lua:191`).

Each pick records its rung, reason, refrain and commands. A combatQueue choice remains as a `TAKEN`
skip, and rejected higher rungs have reasons (`002_Bard_Group.lua:70`, `:82`, `:118`). The log calls
are protected so a log fault cannot cancel the attack (`002_Bard_Group.lua:85`).

### Game evidence and live checks owed

Captured effects are narrow evidence, not proof of the whole rotation:

- Paean precedes a blade hit and applies paralysis:
  `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_L8LSw7xD.txt:125`.
- Flick applies crescendo and Earworm and deals damage:
  `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_L8LSw7xD.txt:178`.
- Ghazal applies slickness:
  `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_kAQnlFAW.txt:3509`.
- Prosodion applies sensitivity without deafness in the shown state:
  `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_kAQnlFAW.txt:3143`.
  It strips deafness in another state: `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_L8LSw7xD.txt:431`.
- Torso Jab deals damage and can be parried:
  `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_kAQnlFAW.txt:1344` and
  `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_L8LSw7xD.txt:290`.
- Earworm is cured by smoking elm or cinnabar: `kb/raw/live/affliction_show/earworm.txt:6`.
  A smoke followed by its cure is captured in
  `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_L8LSw7xD.txt:200`.
- A Bard wears a lute, takes a Shield of Absorption in the left hand, then lands Paean and a blade hit:
  "Anzerloi puts on a court bard's lute" at
  `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_L8LSw7xD.txt:122`, shield at `:123`,
  left hand at `:124`, Paean at `:125`, paralysis at `:127`, blade hit at `:128`.
  This captures a refrain without a wielded lute. It does not verify our lyre keywords or worn-item handling.
- The game's captured Refrain record lists Paean, Bhajan, Gusheh, Ode, Ghazal and Elegy effects
  (`kb/raw/abadmin/composition_refrain_3172.txt:14`, `:15`, `:18`, `:19`, `:20`, `:21`).
  Prosodion's sensitivity is captured in the victim log cited above. The remaining checks below concern
  our live execution, not whether these stated effects have a captured game record.

The following operational facts remain **UNVERIFIED**. ABADMIN is the game's stated rule, not a landed
attack. Evidence checked includes the cited records in `kb/raw/abadmin/`, the cited victim logs in
`kb/raw/logs/`, and the Earworm record in `kb/raw/live/`. These do not show our outbound commands or
confirm our existing triggers. Each row below identifies the live evidence still needed.

| ID | UNVERIFIED fact and source | Check | Where it shows |
|---|---|---|---|
| B1 | Punctuate strips rebounding before shield. `kb/raw/abadmin/bladedance_punctuate_3158.txt:11`; existing tracker `src_new/triggers/levi_ataxia/for_levi/leviticus/blade_dance/003_Raze_Two.lua:41`. | Use the shield rung with shield alone, aura alone, then both. Confirm each remaining defence and refrain delivery. | Our punctuate hit, defence loss and target state after each press. |
| B2 | Flick's full position matrix: crescendo at front, Earworm at side, both at back. `kb/raw/abadmin/bladedance_flick_3211.txt:12`. | Capture our Flick at each position and compare the existing tracker. | Our hit, position and target affliction lines. |
| B3 | Earworm increases blade damage as it persists. `kb/raw/abadmin/bladedance_flick_3211.txt:23`. | Compare the same blade attack before Earworm, while it persists, and after its cure with other conditions held fixed. | Victim health-loss lines and Earworm gain/cure. |
| B4 | Our execution of Torso Jab's full position matrix: nausea, asthma, anorexia. Stated in `kb/raw/abadmin/bladedance_jab_3150.txt:15`, `:19`, `:24`. | Capture each position on a target without the expected affliction, including back-position anorexia. | Our Jab and victim affliction lines. Nausea is already captured at `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_kAQnlFAW.txt:2152`, `:2154`. |
| B5 | Ode refrain applies asthma. `kb/raw/abadmin/composition_refrain_3172.txt:19`. | Select ode with paralysis present and asthma absent. | Our refrain and victim asthma gain. |
| B6 | Elegy refrain applies lethargy. `kb/raw/abadmin/composition_refrain_3172.txt:21`. | Reach elegy in the shared picker and capture its effect. | Our refrain and victim lethargy gain. |
| B7 | Bhajan refrain applies dizziness. `kb/raw/abadmin/composition_refrain_3172.txt:15`. | Reach bhajan and distinguish its refrain from its passive song. | Our refrain and victim dizziness gain. The passive fear line at `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_kAQnlFAW.txt:3140` is not proof. |
| B8 | Gusheh refrain applies addiction. `kb/raw/abadmin/composition_refrain_3172.txt:18`. | Reach gusheh and capture the effect on an unaffected target. | Our refrain and victim addiction gain. |
| B9 | Our fixed `wield left lyre`, `wield right rapier` sequence, keyword resolution, and handling of a worn lyre or an unusable arm remain UNVERIFIED (`src_new/scripts/levi_ataxia/levi/levi_scripts/bard/002_Bard_Group.lua:137`). The songblessed-rapier requirement is captured in `kb/raw/abadmin/bladedance_harmonise_1444.txt:12`. The worn-lute, left-hand-shield, Paean sequence is captured in `kb/raw/logs/2026-11-01_nikita_depthswalker-vs-bard_win_L8LSw7xD.txt:122`, `:124`, `:125`, `:128`. | Keep the current wield sequence for this fix. Check our equipment from worn-instrument and shield states, and with either arm unusable. | Our wield lines and the blade hit or refusal. The other Bard's equipment does not establish how our keywords resolve. |
| B10 | The listed balance/equilibrium checks and paralysis refusal apply to these attacks. `kb/raw/abadmin/bladedance_flick_3211.txt:30`, `:36`; `bladedance_jab_3150.txt:29`, `:35`; `bladedance_punctuate_3158.txt:13`, `:19`. | Capture actual refusals/recoveries. Check that the round holds and resumes on the corresponding state. | Game refusal, GMCP vitals and the decision-log hold. |
| B11 | Our separate free-queue entries execute as intended and feed the existing Bard triggers. Implementation: `src_new/scripts/levi_ataxia/levi/levi_scripts/bard/002_Bard_Group.lua:187`. | Run each rung through the installed alias and switch the called target between rounds. | Queued-command run lines, our hit/refrain lines, V3 state and the next decision. |

### Validation and limits

Tests are in `src_new/tests/test_bard_group.lua:61` (rungs), `:152` (guards), `:265` (queue/log) and
`:331` (real alias). Each case has a break-back note. The real solo helpers and the
real `haveAff` adapter are loaded; V3's answer is stubbed so a cache disagreement can be tested
(`src_new/tests/test_bard_group.lua:38`). The alias loader reads the installed file, strips its Mudlet
header and compiles its body with `loadstring` (`:13`). Its cases assert the route, missing-dispatch
refusal and class gate (`:333`, `:347`, `:359`). Every replaced global, including the alias hooks,
and `table.contains` is restored at the end, even if script loading fails (`:368`).

The integrated commit `8217b175` records "tests run here"; the confirmed review reports that evidence
in `.tmp/w3/gem_bard.md:14`. This supersedes the old packet's validation and alias-integration status.
The new regression cases were added before the dispatch edits: paralysis must preserve the prefix
(`src_new/tests/test_bard_group.lua:192`), both arms out must hold after the prefix (`:214`), and a
prone-shield hold must call the shared reporter (`:232`). Each is designed to fail if its fix is removed.
Runtime confirmation of these new cases is unavailable in this edit session: the attempted runner
stopped at its missing-lupa dependency gate (`tools/run_lua_tests.py:42`). This does not establish
a failing-before or passing-after result for the new cases.

Read-through review covered guard order, queue boundaries, shared helpers, logging faults and global
restoration. No additional implementation defect was found in those paths. This is not a runtime
pass for these new cases. A known tactical limit is the fixed torso choice when Earworm is tracked: the parry case cited
above can defeat that hit. Whether an alternate limb or another Flick is better is not measured here.
A possible follow-up is a target-scoped parry response. Its cost is a new decision rung and captured
hit/miss tests; undo it by returning to the current Jab fallback. Do not add it from an unscoped
last-parried-limb value.
