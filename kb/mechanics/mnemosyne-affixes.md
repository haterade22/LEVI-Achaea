---
topic: mnemosyne-affixes
confidence: mixed (tagged per claim)
sources:
  - kb/raw/live/mnemosyne-tashla-prey_2026-11-10.txt
  - kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt
  - kb/raw/live/vampire_death_2026-12-03.txt
  - kb/raw/live/affixes_each_ripple_2026-12-03.txt
  - kb/raw/live/mnemosyne-abbadon-thornwall-gravehands_2026-12-03.txt
  - the user's Mnemosyne history file (run 223 affix list, read live through Mudlet MCP, 2026-11-10)
code:
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/009_Swarm_Tactics.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/basher/001_Bashing_Functions.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/007_History.lua
last_verified: 2026-12-03
---

# Mnemosyne affixes that change a fight

**An affix belongs to ONE ripple, not to the wade** (CONFIRMED, OURS: 34 ripples of two wades, 2026-12-03,
`kb/raw/live/affixes_each_ripple_2026-12-03.txt`). Each ripple draws its own list: one affix at the ripples 5 to 9, two at 10 to 14, three from
15 on. In one wade Prey came at 13, 20, 21, 24 and 28, and at none between them. WADE STATUS after `GO!` shows the whole list of the
ripple. At the boon screen before it, the list is empty.

This ripple's affixes are in `ataxiaTemp.mnemAffixes` with telemetry on or off (the affix
registry, `mnemosyne/017_Affix_Registry.lua`, v4.7.511). `M.affixesOver` (004) ends them all when the ripple number changes
(v4.7.597). The history file (`M.history.affixes`) holds every affix that the run has seen, with no ripple number, so no decision reads it. `M.runHasAffix(name)` matches a whole name; `M.hasAffix(name)`
(`007_History.lua`) matches a SUBSTRING. What our code does about each affix is in
`M.AFFIX_REGISTRY`; the game's sentence for each of the 46 affixes we have seen is in
`raw/live/2026-11-23_mnemosyne-affix-library.txt`. This page holds the affixes whose effect on a
fight we have seen in a log.

## Facts

### Prey: "All denizens are trackers and will chase should you flee."
- In the 2026-11-10 death, a tash'la warrior and a tash'la interceptor followed our leap. The leap
  landed at 12:47:15.977 and both arrived by 12:47:16.541, about 0.6 s later.
- So a ground retreat (leap, tumble, walk) gains nothing. It costs a balance, and the escape holds
  the attacks while it runs.
- **Confidence:** CONFIRMED for this one pair of denizens (one log).
- **Boons that cancel it (the maintainer, 2026-12-03: "Prey is canceled out by specific boons like roll hide,
  maklak's promise, etc."):** Roll Hide (only when we TUMBLE out), Terror of the Skies (any move, not the boss) and
  Maklak's Promise (only behind our own icewall, not the boss). Not yet seen in a log of ours.
- **Code (v4.7.486):** `S._preyTracks()` (009:574) matches the affix name WHOLE, for this ripple only (until v4.7.597: for the run),
  and returns false with Roll Hide or Terror of the Skies. `S._retreatBlock` then refuses
  every ground retreat, unless Maklak's Promise can wall the door (`S._escapeWall`, v4.7.581). The recovery hover is not a ground retreat and still flies.

### Sanguine Restoration: "Pools of blood shall heal nearby denizens."
- Room prose with a pool: `An ichorous pool of blood sprawls across the ground.`
- The heal, one line per denizen:
  `A tash'la warrior is shrouded by a crimson nimbus as the bloody pool roils with profane intent.`
- In the log the pool healed both denizens twice, 10 s apart (12:47:18.3 and 12:47:28.2). The log
  does not show how much it healed.
- The pool was already there when we leapt into the room. Its source (an earlier kill, or our own
  bleeding) is not known.
- **Confidence:** CONFIRMED lines (one log); the heal amount and the pool's source are UNKNOWN.
- **Code:** only the Monk battlerage reads this affix (Ripplestrike for Inhibit, basher/001). No code
  records pool rooms yet; the user chose not to build that on 2026-11-10.

### Meldscorned: "Denizens cause additional Shadowmancy afflictions on their attacks."
- Each tash'la warrior hit printed `Your own shadow betrays you, leaving your thoughts scattered and
  wan.`, and the next line gave one more affliction: `You feel your strength being leeched away.`,
  `Everything seems so pointless.` (depression), `A terrible sense of unease comes over you.`
  (hypochondria) or `Your sanity begins to escape you.` (`shm` on the prompt). After three of the
  eight hits the prompt also showed stupidity and paralysis (`stu par`).
- Stupidity replaced three of our commands with emotes: `You get down on one knee and serenade the
  world.`, `You pick your nose absently.` and `What do you want to eat?`.
- **Confidence:** CONFIRMED (one log).

### Ricketts: "Attacking a denizen causes some of your limbs to break."
- In the live buffer of 2026-11-23 (OURS, Monk, ripple about 43,
  `raw/live/2026-11-23_ricketts-arm-breaks.txt`) a break prints `Your right arm breaks with a loud
  crack.` In that excerpt both arms broke within 0.2 s, each line after a denizen's bite. So it is
  not clear whether our attack or theirs makes the break. UNCONFIRMED.
- With both arms broken the swing is refused: `You cannot do that because both of your arms must
  be whole and unbound.` Trigger 344 handles it, and a kick-and-uppercut round followed 0.4 s
  later with one arm still broken (`ra1` on the prompt).
- **Confidence:** CONFIRMED lines (one log). **Code:** no Ricketts-specific code; the registry
  row names trigger 344.

### Suffering of Abbadon: a kill can spawn a thornwall or gravehands
- Sentence: "Slaying a denizen has a chance to evoke a memory of the Suffering God and spawn either a
  thornwall or gravehands in your location."
  (`raw/live/2026-11-21_wade-status_ricketts-splinterbark-abbadon.txt`)
- **Sources, OURS:** the maintainer's paste and the live buffer of 2026-12-03 (Magi, maximum health
  11,946, 16:23 to 16:27 and 16:46 to 17:19, with this affix on the wade status; excerpts in
  `raw/live/mnemosyne-abbadon-thornwall-gravehands_2026-12-03.txt`), and the paste of 2026-11-25.
  The numbers below are counts of that buffer.
- **The spawn line** comes after the lines of a kill: "Crimson miasma boils out of the recently slain
  and suffered, evoking a memory of Apollyon to torment and impede." 33 times in 77 kills. It does not
  say which of the two came. The link to this affix is CONFIRMED.
- **Thornwall.** Both rooms that it stands between show it: "A large wall of thorns stands here, barring
  passage to the southwest." It does NOT stop a move. "The vicious thorns rake you as you push through
  the thornwall." follows the text of the new room, in 34 crossings:
  - 27 cost health: 585, 620 or 624 (physical cutting), about 5% of the maximum. So did the one of
    2026-11-25: 975 of 20,031. The size follows the maximum health (INFERRED from the two).
  - 7 cost nothing: "Your shield completely absorbs the damage."
  - A second crossing soon after the first one also bleeds (`bld(107)` to `bld(166)` on the prompt),
    and our clotting takes care of it.
  - Our tower code needs no answer to it: one crossing is cheap, and a way around costs more time.
- **Gravehands.** The room: "Hands of rotting flesh and white bone push up from the ground." Trying to
  leave can fail: "The hands of the grave grasp at your ankles and throw you off balance.", "Balance
  used: 1.0s." We stay in the room. No line shows a fall or damage.
  - **By chance.** We left a room with hands 39 times, and 28 tries before that failed: about 4 of 10.
    One room held us four times in a row. The exit is good, so the answer is the same step again.
  - They hold us although we are of Mhaldor. The Necromancer's hands leave "those who serve Evil in the
    city of Mhaldor" alone (`classes/apostate.md`, Gravehands).
  - Not known: whether they stop a tumble or a leap less often than a step.
- **Code:**
  - The explorer waits for 90% HP after a cleared room (`M._spawnHold`, v4.7.511).
  - Since v4.7.593 a move that the hands stopped goes out again at once, on the `free` queue, which
    waits for the second of balance (trigger `mnemosyne/125`, `M.onGraveGrab` in `008_Explorer.lua`,
    `S.onGraveGrab` in `009_Swarm_Tactics.lua`). Before, the explorer waited for its 5 s timeout in 32
    of the 34 grabs, and after two grabs it put a good exit on its list of failed ones. It then
    said "grid swept" with rooms left, or took a longer way. The one time that the moves went out at once (the
    explorer was off), two grabs and the way out took 2.1 s.
  - On 2026-11-25 the maintainer had said to record these lines only. The 34 grabs of 2026-12-03 show
    the cost, and the fix is to our own timeout: no tactic changes.

### Famine: "Taking damage has a chance to make you more hungry, and your healing received from elixirs, moss, and potash is reduced by 20%."
- Source: `raw/live/2026-11-23_mnemosyne-affix-library.txt:20`. How often damage drains hunger is NOT
  measured; the 40 s check below is OUR choice, not a game fact.
- **Code:**
  - The latch `mnemFamine` is set by trigger `mnemosyne/097` through `M.onFamineSeen` (`004_Parsers.lua`).
  - Hunger is read from the row `| Hunger : <state>` only (`ataxia_hungerSeen`, trigger 374). SCORE and
    STAT show the same row; we ask with STAT (the maintainer's rule: the package may send STAT, the STAT box
    is not gagged; `raw/players/mnemosyne-scaling-boons-2026-10-16.txt`; a SCORE is about 45 rows). Any
    state below "utterly satiated" feeds (`ataxia_hornSatiate`, `misc_scripts/022_Horn_Of_Plenty.lua`).
  - Feeds on a kill (`ataxia_famineTopUp`, trigger 340, on EVERY kill since v4.7.333; the corpse's 45 s
    and the horn's 20 s cooldown and the verify chain keep a room from feeding at each kill). With
    Obligate Carnivore the feed is a corpse only, never the horn (the maintainer, 2026-12-11, v4.7.661), and since 2026-12-07 also during
    the fight: `ataxia_famineHungerCheck` (`022`) sends `stat` on a "Health lost" line (trigger 351 ->
    `ataxia_hiddenHpTyped`, `basher/018_Hidden_Health.lua`) when Famine is up, we are in the tower,
    `hornAuto` is not false, and both the last reading and the last check are 40 s old
    (`FAMINE_CHECK_EVERY`). The first reading after our ask (within 10 s, `ataxiaTemp.famineAskOpen`) in a
    non-emergency state does not start a feed of its own: the next kill feeds. Any later reading, such as the
    post-feed verify STAT, feeds as before. Emergency states (starving, famished, ravenous) feed at once. With `hornAuto` off,
    `basher/018` says so once per ripple.
  - Sips and potash count 0.8 of their measure (`FAMINE_HEAL`, `basher/018`). The TIME waits for one sip
    (`S.HIT_RUN_SIP_CLOCK` 4.4 s in `S._hitRunReady`, `K.SIP_WINDOW` 4.4 s in the kite's `K.landReady`) are
    stretched 1.25 x by `ataxia_famineHealStretch` (`022`) only when NO sip was seen: the sip clock used
    then is 1.25 x as long; a seen sip still counts as one heal. Health-% gates read real health and are not.

### Permanent afflictions: Tenderised Flesh and Outcast
- "You suffer permanent tenderskin and permanent sensitivity." / "You suffer from permanent
  disloyalty." (`raw/live/2026-11-23_mnemosyne-affix-library.txt`)
- **Code (v4.7.511):** `M.runPermanentAffs` (`004_Parsers.lua`) reads this ripple's affix sentences
  as well as the boons, so `ataxia_permanentAff` names the affix and no cure counts them.
  INFERRED that the game never cures them (the word "permanent"); not tested in a log.

### Bravado and Blazing: our health hidden in a burning tower (ripple 45, 2026-12-04)

- **The game's sentences** (`raw/live/2026-11-23_mnemosyne-affix-library.txt`:9-10): Blazing, "All
  rooms are on fire."; Bravado, "You are perpetually reckless and unable to benefit from shields,
  prismatic barriers, or blood barriers."
- **Bravado hides our health for the whole ripple** (OURS, CONFIRMED,
  `raw/logs/2026-12-04_bravado-blazing-deaths.txt`). The prompt read `[15159] [100]` from GO
  (09:40:36) to death 1 (09:45:43). There was not one `Health lost:` line, and every decision row
  read `hp=100`. Recklessness hides health this way (`kb/afflictions/README.md`, "Recklessness hides
  our health"). We died three times. Death 1 was the inferno at 09:45:43 ("You have been slain by
  misadventure."). Deaths 2 and 3 were Celepharn, High Priest of Life, at 09:47:36 and 09:49:19.
  Death 3 is in the wade's death file `2026-12-04_094920.txt`, which is not filed here.
- **"Perpetually" means it never ends.** Our parser read only "permanent", so until 2026-12-04 the
  swarm waited for recklessness to clear before it left a recovery. Recklessness counts as
  permanent under Bravado now (`M._permanentAffsFrom`, `004_Parsers.lua`). INFERRED from the word;
  no cure line for it was seen in the ripple.
- **The inferno ticks every 5.0 s in every room** under Blazing: "The roaring inferno engulfs you as
  you fight to find a way out." (69 lines in the raw file).
  - **A tick is about 6.5% of max health** (OURS). We measured 1351 and 1360 at about 21,000 max on
    2026-12-03 (`raw/live/vampire_death_2026-12-03.txt`:25, "Health lost: 1360 (fire).").
    Ripple 44 of 2026-12-04 had 72 ticks for 72,305 at 15,195 max (wade log). That is about 1004
    each, the largest 1426.
- **Potash heals about 7.9% of max** (OURS, prompt differences: 997 at 12,561, 1212 and 1213 at
  15,159; INFERRED).
- **Denizen damage per combat second, ripple 44** (OURS, wade log): (169,944 taken - 72,305
  inferno) / 142.03 s of combat = 687 HP/s, about 4.5% of max per second.
- **What our code does** while health is hidden: `.claude/projects/basher/05-safety-systems.md`,
  "Hidden health".

### The tash'la pair, for scale
- Warrior: about 2,400-2,800 per hit (physical blunt); the elbow drop breaks a limb.
- Interceptor: about 1,200-2,400 per hit; the spear-butt hit breaks a leg, the chain throw makes us
  prone, the hair whip deals blunt and cutting together.
- One round from each about every 2.5-2.7 s, about 2,000 HP/s together.
- Our healing in the same window (Death's Demise held, so no death-cape life-steal): elixir sips of
  1,600-3,700 and potash of about 1,040, about 1,030 HP/s. The user gags sip lines, so a sip shows
  only as a health jump on the prompt.
- **Confidence:** CONFIRMED (one log), INFERRED for the sip amounts (prompt differences).

### The manifested nightmare (a Mnemosyne denizen)

From the death of 2026-11-20 (`kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt`; OURS, our max
health about 15,696, one log, CONFIRMED). It has three attack lines, and each one also gives us
venom afflictions ("Your blood seethes as deadly venom infects your system.", "You are confused as to
the effects of the venom."):

| Line | Damage seen (OURS) |
|---|---|
| "Cold radiance flares from deep within a manifested nightmare ... leaving you chilled to the core." | cold: 2221, 3353, 2925, 2755, 2805 |
| "A dozen mouths tear open across a manifested nightmare shifting form and unleash a maelstrom of shrieking voices that crashes into you." | psychic: 3413, and 1659 (the killing hit) |
| "The nightmare convulses and a forest of grasping hands erupts from its body ..." | physical cutting: 1001 |

- **Its hits pass the tattoo shield.** After the shield rose (13:08:48:227), 3413 psychic, 1001
  cutting, three colds and the 1659 psychic all landed, each with a `Health lost:` line and no
  shield-break line. The game's own "Health lost: 2086 (unblockable)" in the same fight is our
  retching, not the nightmare.
- **Rate:** about 1,390 HP/s in against about 920 HP/s healed (elixir sips of about 3,200 every
  about 4.5 s and potash of about 1,255 every about 6 s, from prompt differences; INFERRED).
- We stopped attacking with the nightmare at 37%. The fight began while we were reckless, so our
  health read full (`kb/afflictions/README.md`, section 5).
- UNCONFIRMED: a bite ran at 13:08:46:778 after the stand announced "attacks held until 70%" at
  13:08:45:710. The cause is not found (CHANGELOG v4.7.506).

**Dreambound makes it; three deaths in ripple 48 (2026-12-11).** Source: the death record of our own client,
`<profile>/wades/deaths/2026-12-11_144044.txt` (Leviticus, Serpent, v4.7.657, maximum health 18,086, affixes
Dreambound, Famine, Haemophiliac; not yet filed in `kb/raw/`). OURS.

- **The spawn line** (CONFIRMED, one record): after a kill, `A twisted nightmare forms in the wake of fresh death,
  nebulous dreamflames giving way to a haunting melody.` In this record: 6 kills of normal denizens (3 spectral
  shipmates, 3 ghostly deckhands) and 6 spawn lines; 3 nightmares slain and no spawn line after them. The session
  that analysed the day counted 6 of 6 normal kills and 0 of 8 nightmare kills. So a nightmare's death makes no
  nightmare (INFERRED from 8 kills). The spawn is `a manifested nightmare` in the room list. Dreambound's sentence
  says "a chance" (`raw/live/2026-11-23_mnemosyne-affix-library.txt:16`); Dreamcursed's "one or more nightmarish
  spirits" (`:17`) is taken to be the same denizen (INFERRED).
- A nightmare also walks in from another room: `Pale vapour spills across the ground as a manifested nightmare drifts
  silently into view.` (CONFIRMED, two lines in the record).
- **The rates** (the analysing session's figures from the record's prompts, INFERRED): one nightmare cost about
  -100 HP/s net (we won); one nightmare and a kill's bleed (Haemophiliac: about 2,400-2,800 bleeding a normal kill,
  and a bleed tick takes the whole bleed, e.g. `Health lost: 2296 (raw).` at 14:39:02.887) about -450 HP/s; two
  nightmares and the bleed about -1,000 HP/s or worse (dead in about 12 s). Deaths 1 and 3 began with a normal kill
  that made a second nightmare; at 14:34:57 one round (a backstab, then a culling blade) killed both shipmates and two nightmares formed
  (14:34:57.567 and .596).
- **Its hits pass the shield again** (CONFIRMED, second record): the stand shielded at 14:39:06.998 and 14:39:09.271,
  and `Health lost: 2040 (cold).` came at 14:39:09.701 with the shield up; our attacks were held 14:39:02.9-09.7
  while the nightmare sat at 62%.
- **Physical is a small share of its damage** (INFERRED from both records: one physical cutting line of 725-1001
  against cold and psychic hits of 1,674-3,413).
- **Our code (v4.7.662):** under Dreambound or Dreamcursed the basher attacks a manifested nightmare before any normal
  denizen, explorer on or off (`mnemosyne/017` `M.spawnHere`, `genrunning/002` `search_targets`); a room with a
  manifested nightmare is a shield-pass room from the start: no last stand, no `touch shield` (`basher/001`
  `SHIELD_PASSERS`, `ataxiaBasher_shieldPassHere`). Docs: `.claude/projects/basher/README.md`, "The spawn first";
  `.claude/projects/basher/05-safety-systems.md`, "Known by name".

### The nascent vampire and the vampire guard of Cor Triphyn (Mnemosyne denizens, seen at ripple 41)

From three deaths in one wade, 2026-12-03 (OURS, Magi, max health about 21,000, affix Blazing; excerpt:
`kb/raw/live/vampire_death_2026-12-03.txt`; CONFIRMED for the lines and the numbers):

| Line (its start) | Damage seen (OURS) |
|---|---|
| "Scythe and dagger coalesce in a nascent vampire's hands as he hurls himself forward ..." | psychic: 1673 to 4671 (17 hits) |
| "Shadow and blood entwine about the hand of a nascent vampire ..." | psychic: 1725 to 2285 (15 hits) |
| "Doubling over with frame-wracking spasms, the light of reason abruptly vanishes from a nascent vampire's eyes." | physical blunt: 663 to 784 (7), then an unblockable part of about 1,100 to 1,250 |
| "Grabbing your wrist with unnatural speed, a vampire guard of Cor Triphyn yanks you close ..." | physical cutting: 665 to 881 (16), then an unblockable part of about 1,200 to 1,500 |
| "Freeing two rusty hatchets from their loops, a vampire guard of Cor Triphyn ..." | physical cutting: 1392 to 1748 (5) |
| "A vampire guard of Cor Triphyn rushes you with a weathered and dirty dagger in hand ..." | physical cutting: 672 to 812 (5) |

- Each vampire hit also gives venoms: paralysis, recklessness and afflictions that we do not see. Two vampires took about 37,000
  from us in 6 s, and we had no free moment to leave or to attack.
- **The vampire follows.** "Grinning maliciously as his reddening eyes fall on you, a nascent vampire drags himself from the south.": 1.0 s after our
  jump landed. A step out gains nothing.
- Health about 65,000 (INFERRED: one staff hit of 6,580 took it from 100% to 90%).

### Boon: Convocation (the brazier tattoo summons a denizen)

Boon text: "You may now use brazier tattoos on non-boss denizens, but your brazier tattoo incurs a
1 minutes cooldown." Raw lines: `kb/raw/live/2026-11-20_convocation_brazier.txt` (OURS, user paste
2026-11-20, CONFIRMED, one capture):

```
You wave your hand over the brazier tattoo and summon an elderly constable to you.
The colour is leeched from your brazier tattoo as it is greatly taxed.
```

- Command: `touch brazier <keyword>` with a keyword of the denizen; the denizen is pulled to us.
- Cooldown: 60 s (the boon text; not yet timed in a log). Our code starts it on the second line
  (`M.onBrazierTaxed`, 004_Parsers.lua).
- Refusal when the keyword matches a denizen already in our room (OURS, 2026-11-20, one capture,
  `kb/raw/live/2026-11-20_convocation_brazier_already_here.txt`): `That person is already here.`
  The command was `touch brazier halfling`, and the room held only "Ironbeard, the Magnanimous". So a
  denizen keyword can be a word that is NOT in its name (probably its race). UNCONFIRMED that
  Ironbeard was the match. Our pick never sends with a denizen in the room, so it does not expect
  this line; the one-try-per-room gate covers it if the room list is stale.
- Refusal for a keyword the game does not know (OURS, 2026-11-21, one capture,
  `kb/raw/live/2026-11-21_convocation_brazier_unknown_keyword.txt`): `I do not recognise anything
  called that here.` It costs equilibrium: `Equilibrium used: 0.85s.` (OURS; with the Aldar Diadem
  x0.85 that is a 1.00 s BASE, by calculation, not from AB). No taxed line follows, so no cooldown.
  The keyword was `life`, from "an acolyte of Life" and "an haruspex of Life": the last word of a
  name is not always a keyword. Since v4.7.508 our rule takes the head noun (the name cut at its
  first comma and first " of "), and a refused keyword is dropped for the ripple.
- UNCONFIRMED: that the head noun is a keyword for every denizen (seen to work for six names).
- A boss cannot be summoned, even from our own room (OURS, 2026-11-21, Dr. Kortoxian, three tries,
  `kb/raw/live/2026-11-21_convocation_brazier_boss.txt`). The game answers with its ordinary "not
  found" refusal, a different wording each time: `You cannot see that being here.`, `I do not
  recognise anything called that here.`, `You detect nothing here by that name.` Each cost
  `Equilibrium used: 0.85s.` (OURS). These are among the five lines of our shared trigger
  `denizen_attacks_misc_lines/003_Target_Not_Here`, so the v4.7.508 refusal handler sees each of
  them. Since v4.7.509 our keyword rule never learns the ripple boss's name (`M.run.boss`).
- Ready line (OURS, 2026-11-21, five captures, `kb/raw/live/2026-11-21_convocation_brazier_ready.txt`):
  `Power returns to your brazier tattoo in a muted flash.` The cooldown measured 59 to 61 s from the
  taxed line each time (the error is the prompt-timestamp bracket, under 1.2 s), so the boon's
  "1 minutes" holds for us. Our trigger 113 ends the cooldown on this line (v4.7.510). The bracket
  ends of the five give 58.6 to 60.9 s, so our backstop when the line is missed is 62 s, not 60
  (review 2026-12-04: a 60 s count could end before the tattoo was ready).
- The head-noun keyword worked for five more names in the same captures: `archer` (an Arcadian
  archer), `sentry`, `minstrel` (a fairy Minstrel of Sidhe), `knight`, `lady`.
- UNCONFIRMED (no capture): the refusal while on cooldown.
- Our use (since 2026-12-04): sent in an empty room with the explorer on, or with the explorer off and
  the basher on, by the explorer's tick or the basher's room-clear point (the next prompt in an empty
  room); the ready line only ends the cooldown and the room's one try (`M.tryBrazier` and
  `M._brazierPick`, 008_Explorer.lua). One try per room: the taxed line, the ready line, the refusal
  ("I do not recognise anything called that here.", which drops the keyword) and, with the explorer off,
  a new fight end it. With the explorer off, only in a room that cleared around us (denizens seen there
  since we arrived, none now); under the Dementia boon the room key does not change with the explorer off,
  so every room-info message (a look too) ends that until the next fight. Never while we heal,
  kite, escape, retreat or hold a last stand, while a command of ours waits in the queue, while the
  class cure is wanted, within 3 s of a touch with no answer yet, or at a health where the hit and run
  or the Magi kite would not go back in; and, with the explorer off too, never while one of the
  explorer's holds before the next fight applies (the Hot Springs heal, Haemophiliac, Last Word, the
  spawn-on-kill affixes, Death's Demise).
  See `.claude/projects/mnemosyne/07-explorer.md`, "The Convocation brazier step".

## What the death taught

The swarm's one retreat went into a Prey pursuit and a blood pool. After it, every exit was
refused, and `ataxiaBasher_canShield()` (`can(x)/002`:18) is false while any target-list denizen
is in the room and `noShieldBreak` does not name it, which in the tower is every fight. From 28%
to 15% health the only action left was another attack. **The last stand (v4.7.486,
basher/001:658-817)** shields in that case and holds the attacks until 70% health (85% and cured in a room of shield-safe denizens, v4.7.519) (or until hits pass the shield, v4.7.506, unless the shield blocked another denizen in the room in the last 10 s, v4.7.514). **A shield is per denizen (OURS, the oryx death 2026-11-24, maintainer's quote, not yet filed):** an ochre-necked oryx's charge (physical cutting + unblockable) passed our `touch shield` while a diamond-back rattlesnake in the same room printed "A diamond-back rattlesnake hurls itself against your shield in a futile attempt to harm you." The line shape after `touch shield` is CONFIRMED in `raw/logs/2026-08-19_leviticus_blademaster-vs-sentinel_loss_Sentinel.txt` ("A gossamer butterfly hurls itself against your shield in a futile attempt to harm you."). "Your shield completely absorbs the damage." is a Shield of Absorption line, not this shield (`kb/combat/shikudo.md`). **Some denizens never get through it (OURS, CONFIRMED, `raw/live/mnemosyne-shield-safe-mobs_2026-11-24.txt`):** under Prey, a savage boar (4 lines) and a fearsome lion (3 lines) printed only "hurls itself against your shield in a futile attempt to harm you." for 6 s, with no `Health lost:` line between them; "Your action causes the nearly invisible magical shield around you to fade away." is our own attack dropping it. Since v4.7.519 the basher counts each such line per denizen and keeps it in a saved record, and a room of only such denizens gets the shield instead of a retreat (`.claude/projects/basher/05-safety-systems.md`, "Shield-safe denizens"). See
`.claude/projects/basher/05-safety-systems.md`. **v4.7.490:** the v4.7.486 stand let the next
attack round delete its queued shield (two errant frost elementals, 2026-11-11,
`raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt`). A stand now holds every round
from its first `touch shield`, clears the queue first, and gives up after 2 tries. **v4.7.506:** a shield does not stop every denizen (the manifested nightmare, above); two blockable `Health lost` lines while the shield is up end the stand and bar shields in that room. **v4.7.662:** the manifested nightmare is known by name: a room with one bars the stand and the shield from the start.
