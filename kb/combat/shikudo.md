---
topic: shikudo-combat
confidence: mixed (tagged per claim)
sources:
  - kb/raw/logs/2026-10-11_shikudo-vs-runewarden-snb_attacker.txt
  - kb/raw/logs/2026-10-11_runewarden-snb-vs-shikudo_defender.txt
  - kb/raw/logs/2026-10-11_mystor_*.txt (Mystor's six arena fights)
  - kb/raw/wiki/Shikudo.wiki
  - kb/raw/wiki/Telepathy.wiki
  - kb/raw/wiki/Kaido.wiki
  - kb/raw/live/affliction_show/blackout.txt, disrupted.txt
  - the user and Mystor, in game, 2026-10-11 (Telepathy and the mind lock; blackout); kb/raw/guides/shikudo-strategies_2026-01-09.txt (a guide, checked below)
code:
  - src_new/triggers/levi_ataxia/for_levi/leviticus/563-587 (strike triggers, strike-start dedupe reset)
  - src_new/triggers/levi_ataxia/for_levi/leviticus/789 + src_new/scripts/.../levi_scripts/shikudo/010_Shikudo_Strike_Ledger.lua (the strike ledger)
  - src_new/triggers/levi_ataxia/for_levi/leviticus/calls/ (effect-line triggers)
  - src_new/triggers/levi_ataxia/for_levi/leviticus/3rd_person_shikudo/ (effect-line triggers)
  - src_new/triggers/levi_ataxia/for_levi/leviticus/telepathy_tekura/
  - src_new/triggers/levi_ataxia/for_levi/leviticus/164, 165 (kata chain and lapse), 698 (ASSESS), 389 (the target's tree)
  - src_new/scripts/levi_ataxia/levi/ataxia/monk/003_Shikudo_Extras.lua, 004_Kai_And_Kata.lua (kai, kata, ASSESS state)
  - src_new/scripts/levi_ataxia/levi/levi_scripts/shikudo/006_CC_Shikudo_Dispatch.lua, 007_CC_Shikudo_Lock.lua, 011_Shikudo_Telepathy.lua
  - src_new/triggers/levi_ataxia/for_levi/leviticus/166 (SHATTER), 168 (the staff wield), gags/001 (our strike lines), calls/008 (off)
  - src_new/scripts/.../levi_scripts/shikudo/012_Shikudo_Combo_Echo.lua (the [SK] line), 013_Shikudo_Group_Damage.lua (sr), misc_scripts/031_Traits.lua
  - src_new/triggers/levi_ataxia/for_levi/leviticus/792-798 (traits, no staff, the dead, the kai question, reflections)
  - src_new/tests/test_shikudo_group_damage.lua
  - src_new/tests/test_shikudo_tracking.lua, test_shikudo_ledger.lua, test_monk_kai_kata.lua, test_telepathy_tracking.lua, test_target_tree.lua, test_shikudo_offense.lua (007), test_shikudo_dispatch.lua (006), test_shikudo_telepathy.lua (011)
last_verified: 2026-10-12
---

# Shikudo in combat

What a Shikudo monk's attacks look like on screen, from both sides, read from two real fights
(2026-10-11): a Shikudo killing a Runewarden by Dispatch (the monk's own log), and a Runewarden
killing a Shikudo (the Runewarden's log). This is what our tracking triggers have to match, and
what the offense has to plan around. Abilities themselves (syntax, forms, costs) are in
[classes/monk.md](../classes/monk.md); kill routes and locks in `.claude/classes/monk.md`.

Unless marked otherwise, every line below is **CONFIRMED (live)**: it appears in one of the two
logs. `<staff>` is the weapon's description ("a twisted oaken staff"), `<T>` the target,
`<M>` the monk as the victim sees him.

## How a combo works

- **Syntax:** `COMBO <target> <attack> [side|limb] <attack> [side|limb] <attack> [side|limb] [TRANSITION <form>]`.
  Seen: `combo Claes flashheel left kuro left kuro left`, `combo Claes nervestrike livestrike risingkick head`,
  `combo Claes frontkick left kuro left ruku right transition oak`, `combo Claes SHATTER flashheel right hiraku transition rain`.
- **The kick can go anywhere** in the combo (`nervestrike livestrike risingkick head` puts it last).
- **One kata action per attack:** "You are now maintaining a kata chain of 3 actions." after a
  three-attack combo, 6 after the next, and so on. **KAI and MIND commands add nothing** (Mystor's
  prompts): `[Rain]:3` before and after a KAI CRIPPLE (LcJC-rJ5:2700, :2728), `[Willow]:3` through
  three KAI CHOKEs (FceAmb0o:6386-6447), and `[Rain]:9` through a MIND IMPATIENCE and four MIND
  PARALYSEs (FceAmb0o:2593-2739). So a run of kai or MIND rounds lets the chain age toward its lapse.
- **A SWEEP round is two kata actions,** the sweep and its kick. Mystor's `combo Agathon sweep
  flashheel left` (c.iJVmpL:3862): "The staff sweeps the legs out from under Agathon, sending him
  sprawling." (his client appends "Kata is 1"), the flashheel ("Kata is 2"), then "You are now
  maintaining a kata chain of 2 actions." (:3868-3872; the same at LcJC-rJ5:5737-5747). The wiki: a
  sweep "consumes both of your arm balances, so may not be combined with other strike attacks
  (though it may be combined with a kick)" (Shikudo.wiki:149). All four logged sweeps proned the
  target (those two, vNTjvghY:8089, attacker:2456). **One anomaly:** Mystor once put a staff strike
  beside a sweep, `combo Agathon flashheel right sweep hiru light` (vNTjvghY:8081); the hiru printed
  nothing, yet the chain went from 9 to 12 (:8086-8090; the fight write-up flags it). Since v4.7.420
  the dispatch offense (006), which sends only `sweep <kick>`, judges a sweep round's inline
  transition on two strikes.
- **The chain lapses** when no strike comes for a while: "You can no longer maintain your deadly
  kata." (vNTjvghY:5967), about 20 s after the last chain line (10:40:43 at :5377, the lapse at
  10:41:03). The form is kept: the next prompt reads `[Rain]:0` (:5968). It appears once in the
  eight logs, against 55 form changes in Mystor's prompts alone, so a transition does not print it.
  Since v4.7.419 trigger 165 zeroes `ataxia.vitals.kata` on it and stamps `ataxiaTemp.kataLapseAt`;
  trigger 164 writes the chain line's count to `ataxia.vitals.kata` and stamps `ataxiaTemp.kataAt`.
- **`light`:** `kuro light left`, `nervestrike light`. A light strike prints its strike line and
  its effect line but **no damage line**, i.e. it lands the affliction without limb damage. Use:
  keep afflicting through a limb without breaking it before the rest are ready.
- **Balance:** the "Balance used" line prints straight after the combo's KICK, once per combo, so
  only combos with a kick are measured: 2.1 s for 21 combos in Gaital, Rain and Oak, **1.9 s in
  Willow** (all three Willow combos, each with flashheel: the wiki's faster strikes and kicks,
  confirmed), and 2.8 s for the one Gaital combo with dawnkick. The four combos without a kick (two
  in Oak, two in Gaital) printed no reading. ADOPT took 4.1 s and a leap 1.0 s. Rain does not change
  balance. These are log 1's monk (another player). Our own logs print "Balance used: 2.1s" x115 and
  "1.9s" x13, the same figures, so our Nimble trait shows in none of them yet; we have no dawnkick
  (2.8 s) or ADOPT reading.
- **Transitions:** `TRANSITION <form>` inline at the end of a combo works (the form's line prints
  right after the combo's kata line), and so does a separate `TRANSITION TO RAIN FORM`, which **cost
  no balance and went through while paralysed** (twice in log 1). **A kata of at least 5 is
  required:** "A kata of at least 5 must be performed in order to flow from the Willows Shaken by the
  Wind to another." (also seen for Gaital). A refused transition **keeps** the chain (kata 3 stayed
  3, and the next combo made 6). Seen: Gaital to Rain at kata 12 and 10, Rain to Oak at 6 and 18,
  Oak to Willow at 6, Willow to Rain at 9, Oak to Gaital at 13. A new form starts the kata again at
  0, and **every strike sent counts**: fumbled, parried, light and SHATTER alike. An INLINE
  transition is judged after the combo's strikes: in log 1 (attacker:960-961) the chain line ("3")
  prints, then the refusal. Since v4.7.419 a real form change zeroes our `ataxia.vitals.kata` too
  (`shikudo_checkForms(true)`, `monk/003`), because charstats may not report the new chain until
  the next strike. **Mystor puts `transition to <form> form` FIRST in the same command**
  (`parry torso/transition to gaital form/combo Agathon flashheel right ruku right ruku right/assess
  Agathon`, vNTjvghY:418), 56 times in his six logs, so the combo behind it already strikes in the new
  form; one sent first is judged on the chain BEFORE the combo. **Since v4.7.420 the lock offense
  (007) sends that wording first too.** Until then it sent `;transition to the <form> form` AFTER its
  combo, the wiki's detail wording (Shikudo.wiki:116; its syntax line, :112, has no THE), which no log
  here shows: "transition to the" occurs 0 times in kb/raw/logs. The PvE basher sent the same wording
  until v4.7.68 and the game answered it with the kata refusal (CHANGELOG v4.7.68 and commit
  9064ca04, from a live log not kept in kb/raw), so the game reads it as a TRANSITION; whether it
  succeeds at kata 5+ is unseen, and no live code sends it now. It remains only in switched-off code
  (the aliases `shikudo/001_Group_Flow_Attack` and `002_Crescent_Kill`, and 009) and in two active
  scripts nothing reaches: `004_Levi_Dispatch`'s `levishikudodispatch()`, which 006 redefines
  (006:1424), and `005_Shikudo_Needle_Logic`'s `levishikudoneedle()`, which nothing calls.
- **ADOPT <form> FORM** reaches a form that is not on the current form's list, and **costs balance
  (4.1 s)**: "You clumsily transition from the form of Willows in Rain Storm into the form of Gaital."
  (the monk was clumsy at the time, so "clumsily" may come from the affliction). Others see: "<M>
  falters, his flowing motions becoming jerky for a moment as he abruptly transitions into a new
  series of kata."
- **How long a chain can run:** the wiki gives no number (Rain allows "twice the normal length",
  and Tykonos is exempt), and a stumble is a chance that grows the longer a chain runs. Log 1: Oak
  reached 13 and Rain 18 with no stumble. That rules out only a certain stumble at 12, which is how
  006's comments put it until v4.7.420 ("Must transition before kata 12 stumble"); it does not rule
  out a 12/24 limit. The stumble line has never been captured. Per the wiki a stumble resets the kata
  AND drops you into Tykonos.
  - **Our policy (v4.7.419), not a game limit:** `ataxia_KATA` in `ataxia/monk/004_Kai_And_Kata.lua`
    leaves a form once the chain AFTER the combo reaches 12 (Rain 15; Tykonos as soon as a
    transition is legal, at 5), from how Mystor fights (no chain past 12 outside Rain; Rain to 15 in
    11 of 19 stints, 16 at most). `ataxia_kataShouldLeave(form, kata, strikes)` judges it, and
    the alias `skata` shows the caps or saves an override (it warns past the longest chains seen
    without a stumble, 13 and Rain 18). **Both offenses read it since v4.7.420** (their own 12/24
    tables are gone). 006 judges its inline transition on the chain after the combo's strikes
    (`strikes` 3, or 2 for a sweep round), and keeps Gaital past the cap while the target is prone or
    on the round that sweeps her; 007 sends its transition first and so judges the chain before the
    combo (`strikes` 0). Leaving at the cap, either way the chain has reached 12 (Rain 15) in the old
    form; each offense also has its own earlier exits (`.claude/classes/monk.md`). The PvE basher
    keeps its own literals (`SHIKUDO_BASH_ROTATION`, `basher/002`), which `skata` deliberately never
    changes.
  - **A probable stumble is recorded** (v4.7.419, `monk/003` `shikudo_formChanged`): a move into
    Tykonos that we did not ask for, while a chain was alive (a chain line in the last 30 s, and no
    lapse line or earlier form change since it, in an earlier round), goes into
    `ataxiaTemp.shikudoStumbles` and echoes "[Shikudo] probable STUMBLE from <form> at kata <n> --
    keep the line above". "Asked for" means a TRANSITION, ADOPT or DISPATCH/INCAPACITATE naming
    Tykonos, or a CRESCENT, sent in the last 6 s (the `sysDataSendRequest` watcher in monk/004). A
    combo's inline transition to any other form (`transition rain`) does not count: a long chain
    carrying its transition is exactly when a stumble is likeliest. It decides nothing; it is how the first stumble line gets kept
    ([CONFLICTS.md](../CONFLICTS.md) #8).
- **ASSESS gives the target's health,** which Crescent needs (it requires 50% or less):
  "You glance over <T> and see that her health is at 4463/5460 [81%]." The monk in log 1 ran
  `assess` after every combo. `698_Assess` stores the floored percentage in `ataxiaTemp.lastAssess`,
  which 006's Crescent read in v4.7.417. Since v4.7.419 it also keeps the raw numbers and whom they
  were for (`lastAssessHp`, `lastAssessMax`, `lastAssessAt`, `lastAssessWho`), and
  `ataxia_assessAtMostHalf()` (monk/004) reads them: floored, 3540/7000 (50.57%) reads 50. **Since
  v4.7.420 every Crescent gate calls it** (006's Maelstrom kick, 007's `crescentReady`, and vv's
  kill-window gate in 011), at most 5 s old, of this target, with the target prone. And the rounds
  of 006 and 007 (and vv's MIND rounds) end with `;assess <target>` by default
  (`shikudo.config.assessEachRound`, `shikudoLock.config.assessEachRound`), as both players' aliases
  do (attacker:53, vNTjvghY:418): that keeps the reading fresh, and 698 then prints its HP bar every
  round. A Dispatch round carries no ASSESS.

## The lines of each attack

Each strike prints up to three lines: the **strike line** (it carries the staff's name, so it is
long: up to 147 columns), the **damage line** (only when the blow does limb damage), and an
**effect line** when the affliction lands. Most attacks print a different strike line when they
are the **first** attack of a combo and when they **follow** another one.

| Attack | Strike line, first in the combo | Strike line, later in the combo | Effect line | Gives | Limb damage |
|---|---|---|---|---|---|
| kuro | Dropping into a lower stance, you sweep <staff> at the left thigh of <T>. | Falling back into a low crouch, you lash out with a swift strike at the left thigh of <T>. | The staff cracks across the left thigh of <T>. | weariness; lethargy if already weary | 8.4% leg |
| ruku | You whip <staff> at <T> in a controlled arc, bringing its length to crack against her torso. | You spin a full rotation, bringing <staff> around in a blur of motion to smash into the torso of <T>. (or "the right arm of <T>") | torso: <T> staggers as the staff cracks across her ribs, sweat breaking out upon her forehead. arm: The staff connects to the right arm with a resounding crack, the limb flopping uselessly. | torso: slickness. arm: clumsiness; healthleech if already clumsy | 8.4% |
| nervestrike | You whip <staff> at the side of <T>'s neck. | (not seen) | "Horror overcomes the face of <T> as his body locks in paralysis." (Mystor's logs; recorded since v4.7.415) | paralysis | 12.3% head |
| livestrike | Lunging forward, you drive the end of <staff> viciously into the solar plexus of <T>. | Turning with the motion, you channel the momentum of your previous strike into a thrust at the solar plexus of <T> with <staff>. | The breath of <T> leaves her in an explosive gasp as the end of the staff smashes home. | asthma | 12.3% torso |
| hiru | Whirling <staff> in a tight arc, you bring the weapon around to crash into the side of the head of <T>. (ASSUMED: our trigger 575) | Snapping back into a ready stance, you whirl <staff> in a long sweep at the head of <T>. | The staff connects to the side of <T>'s head with a resounding crack. | dizziness; confusion too if prone (WIKI) | 8.6% head |
| hiraku | Stepping forward, you drive <staff> at the face of <T>. (ASSUMED: our trigger 178) | Bracing your back foot, you lunge forward with <staff> at the face of <T>. | The staff smashes into the face of <T> with a sickening crunch. | anorexia, stuttering; a stun too if prone (WIKI) | 8.6% head |
| needle | With pinpoint precision, you drive <staff> at the throat of <T>. (ASSUMED: our trigger 564) | Reversing your grip on <staff>, you drive the top of the weapon into the throat of <T>. | The end of the staff smashes into the exposed throat of <T>, crushing cartilage. | crushed throat (the windpipe Dispatch needs) | 13.4% head |
| jinzuku | Stepping to the side of <T>, you drive <staff> at her kidneys. (ASSUMED: our trigger 566) | You flow around <T>, <staff> lashing out in a swift strike at her kidneys. | The end of the staff drives viciously into the kidneys of <T>. | addiction | 8.4% torso |
| flashheel | Snapping your leg out to its full extent, you drive a heel into the left knee of <T>. | (same) | You feel the satisfying crunch of bone under the impact of your heel. | **breaks the leg** | 8.4% leg |
| frontkick | You lash out with a straight kick at the left shoulder of <T>. | (same) | The instep of your foot smashes into the left underarm of <T>, throwing her from her feet and sending her spinning to the ground. | prone | 8.4% arm |
| risingkick | You drive your foot up in a rising kick at the head of <T>. (or "the torso") | (same) | head: Your foot catches <T> under the chin, snapping her head back. torso: Your foot drives into the solar plexus of <T>. | a stun on a prone head or a torso with trauma (WIKI) | 8.4% |
| dawnkick | Springing off your back foot, the heel of your foot smashes into the temple of <T> with flawless precision. | (not seen) | epilepsy about 2 s later; that line was deleted by the logger's system, so it is still **wanted** | epilepsy | 8.9% head |
| sweep | Taking a firm hold of <staff> you whip it in a wide sweep at the legs of <T>. | | The staff sweeps the legs out from under <T>, sending her sprawling. | prone | none |
| SHATTER | Bracing your feet, you drive <staff> towards <T>. | | The end of your staff smashes the magical shield surrounding <T> in an explosion of translucent shards. | breaks the shield tattoo | none |

The damage line is always "As your blow lands with a crunch, you perceive that you have dealt
8.4% damage to <T>'s left leg." The limb damage per attack above is what one monk dealt one
Runewarden; it will vary with the monk and the target.

**Flashheel breaks the leg in one blow.** The 8.4% is the limb damage it does as well; the
Runewarden applied salve to her legs after every flashheel.

### How a strike can fail, and what that looks like

- **Parried:** the strike line prints, then "<T> parries the attack with a deft manoeuvre." No
  damage line, no effect line. **A strike line on its own does not prove a hit.**
- **Fumbled** (the monk is clumsy): the strike line, then "You fumble your strike, the attack going wide."
- **Dodged:** the strike line, then "Averine dexterously dances aside, evading your blow." No damage line, no effect line
  (CONFIRMED, one sample: `kb/raw/logs/2026-11-03_shikudo-group-alias.txt:11215`). Other dodge wordings may exist. The ledger reads
  this one since v4.7.475.
- **Absorbed:** against a Shield of Absorption the damage line can be missing while the effect
  line and the affliction still land. The victim sees "Your shield completely absorbs the damage."
- **Light** strikes print no damage line by design (above).
- **Rebounded off a shield tattoo:** "A dizzying beam of energy strikes you as your attack rebounds
  off of Agathon's shield." The WHOLE combo bounces and costs equilibrium (`[Eq Spent: 1.44s]` on
  Mystor's client, FceAmb0o:2416; ours is not measured). All six such lines in Mystor's logs follow a COMBO command (LcJC-rJ5:203-207,
  FceAmb0o:2411-2415, c.iJVmpL:218-222 and :1821-1827, vNTjvghY:4420-4424 and :5990-5996).
  **Whether a MIND command rebounds off a shield has never been seen.** Both offenses, and vv,
  shatter a shield first either way.

**What the `[SK]` line says about this (`shikudo/012`, v4.7.475).** `HIT` needs a damage, effect or arm line for at least one strike.
`MISS` needs a miss line for every strike. Zero hits with a strike that has no outcome line prints a yellow `UNSEEN`, because that strike
may have landed. In the 32 combo lines of the 2026-11-03 group log, one strike had no line we read, and that was the dodge above.
**KAI HEAL is not a strike:** "You whip your hands through the air, and a red haze formed of your Kai energy forms about you."
(`kb/raw/logs/2026-11-01_elmer_shikudo-vs-runewarden_win_2N1HTSWZ.txt:1099`, five times in that log) opens with the same words as nervestrike and
ruku, so trigger 587 fires on it. Until v4.7.475 each kai heal printed a `MISS 0/1` and ended the strike in flight. The ledger now skips it.

### A strike at a denizen (CONFIRMED, live: `kb/raw/live/shikudo-bash_2026-11-03.txt`)

The strike lines are the same as in PvP, but each hit prints `Damage dealt: 5988 (physical blunt).` Our one sample has no
"you have dealt 9.2% damage to ..." line and no effect line ("Horror overcomes the face of ..."), so nothing that trigger 789 reads
printed. That is why the strike ledger cannot tell a hit from a miss at a denizen, and why the `[SK]` combo line is PvP only (v4.7.473).
The inline `transition willow` prints its form line after the kata line. This transition out of Oak came at a chain of 12, and the
comment on `SHIKUDO_BASH_ROTATION` expects 9. A charstats lag is the likely reason (UNCONFIRMED, one sample).

### What the victim sees (log 2)

| Attack | Line | Then |
|---|---|---|
| kuro, first | Dropping into a lower stance, <M> sweeps <staff> at your right thigh. | The staff cracks across your right thigh, the muscles suddenly becoming weak. |
| kuro, later | Dropping back into a low crouch, <M> whips <staff> at your right thigh. | (same) |
| nervestrike | <M> whips <staff> at the side of your neck. | Your body locks in paralysis as numbness overtakes your body below the neck. |
| livestrike, later | Bleeding off the momentum of his previous strike, <M> turns and brings <staff> around in a thrust at your solar plexus. | Your breath exits your lungs in an explosive gasp as the end of the staff smashes home. |
| hiru, first | <M> whips <staff> in a tight arc, sweeping it at your head. | Stars explode in front of your eyes as the staff cracks you across the side of the head. |
| hiraku | Bracing his back foot, <M> lunges forward with <staff> at your face. | The staff drives into your face, your jaw shattering under the blow. |
| flashheel | Snapping his leg out to its full extent, <M> drives a heel into your left knee. | You feel your knee crunch under the force of the kick, nausea and pain racking you. |
| frontkick | <M> lashes out with a straight kick at you. | Pain blossoms as the instep of <M>'s foot smashes into the vulnerable cluster of nerves beneath your left arm, sending you spinning to the ground. (prone; once also a broken left arm) |
| risingkick | <M> lashes out with a high kick at your torso. | The foot of <M> drives into your solar plexus. |
| damage | As <M>'s blow crunches into you, you perceive that he has dealt 9.2% damage to your right leg. | |

Our own limb counter reads that damage line through an unanchored `dealt N% damage to your
<limb>` temp trigger (`self_limb_tracking/002_Track_The_Damage.lua`), so it works whenever the
line fits on one row (log 2's 96-column wrap split it; this user's 119-124 does not).

## Forms

| Form | The monk sees | Others see |
|---|---|---|
| Rain | Dropping into a lower stance, you snap your weapon into an offensive position, tensing your muscles in preparation for the form of Willows in Rain Storm. | <M> drops into a lower stance, his weapon snapping up into an aggressive guard. |
| Oak | Rising onto the balls of your feet, you prepare to begin the deadly form of the Live Oak. | <M> rises onto the balls of his feet, a look of grim certainty overcoming his face. |
| Willow | Twirling your staff, you sink into the calm required for the form of Willows Shaken by the Wind. | <M> twirls his staff, a look of serene calm overcoming him. |
| Gaital | You let your eyes fall closed and instinct guide you as you flow into the form of Gaital. | The eyes of <M> fall closed, a look of tranquility coming over him. |

**GMCP shows the new form before the block's lines (CONFIRMED, one sample: `kb/raw/live/shikudo-bash_2026-11-03.txt`).** After an inline
transition, `ataxia.vitals.form` read Willow at the kata line of an Oak combo, one row above the Willow form line. So a trigger that reads
the form in the middle of a block can see the form at the END of that block. The `[SK]` label keeps its own value for this reason: a form
line since the last prompt, else the form GMCP gave at the last prompt. It does not use `shikudostance` alone, because a stumble changes the
form with no line we know.

**What each form gives** (wiki, Shikudo): **Tykonos** diverts damage more easily, and a chain there
never stumbles. **Willow**: faster strikes and kicks (confirmed above). **Rain**: chains twice as
long, damage that grows with the chain, and **"your equilibrium recovery shall be significantly
increased"**, which is why monks do their Telepathy there. **Oak**: more damage. **Gaital**: strikes
slide through parries. **Maelstrom**: kai from damaging strikes inside a kai trance, and resistance
that grows with kai. **SHATTER** works in every form ("it can be performed in the flow of any one of
the forms").

## Telepathy

**A mind lock is needed only to reach a target outside your room, and for certain skills such as
Radiance and Sapience** (the user and Mystor, in game, 2026-10-11). Those two are lock skills by
nature (wiki): RADIANCE, the instant kill, builds up for a while and cannot be used on a target in
your room, and SAPIENCE shows you everything a locked target does. The user: most Telepathy needs
only the target in the room. The wiki agrees for its 15 abilities marked (*), all of which take a
target: impatience, paralyse, batter, confuse, stupidity, epilepsy, fear, amnesia, deadening,
disrupt, strip, crush, drain, divine and hallucinate. It puts a lock on the rest, **blackout** and
**scythe** included: no (*), and neither `MIND BLACKOUT` nor `MIND SCYTHE` names a target, where every
(*) ability takes one (blackout's "your locked target" wording is no guide alone: MIND IMPATIENCE, a
(*) ability, says the same). The players' rule is the working rule in the same room, but for
blackout and scythe it disagrees with the wiki and is untested; see [CONFLICTS.md](../CONFLICTS.md)
#7. Log 1 cannot test it, because the monk held a lock all fight, and Mystor's one scythe was cast
with a lock held (below, "Conflicts and open questions").

**Rain is where Telepathy is cheapest.** Rain's "equilibrium recovery shall be significantly
increased" (wiki), and the user says Shikudo monks also use telepathy in Rain for that reason. It is
not Rain-only: log 1 cast its two afflictions in Willow. In log 1 a Telepathy round took the place
of that round's combo (the alias swapped the combo out for the MIND command), and **Mystor never
paired the two**: 274 of his commands carry a combo, and none of them a MIND affliction command (11
carry MIND LOCK and 3 KAI BOOST beside the combo); he sent 87 MIND commands alone (counts in
"Mystor's lock route, counted", below). Whether a monk CAN send both in one round is still open
(log 2's blackout, below); HELP 4.6 says an equilibrium ability usually needs balance as well
(`kb/mechanics/balance-and-queueing.md`). So since v4.7.420 our MIND rounds go out alone (007, and
vv through 011).

| Command | Line | Equilibrium used (form) | Wiki |
|---|---|---|---|
| MIND TRAVEL <T> | You drift on the waves of telepathy, allowing your mental power to carry you to your subject. | 0.85 s (Gaital); **0.72 s (Rain)** | 1.00 s |
| MIND LOCK <T> while locked | You must dissolve your current lock before attempting another. | | none listed |
| MIND IMPATIENCE <T> | You fill the mind of <T> with an impatient feeling. | 1.27 s (Willow) | 1.50 s |
| MIND PARALYSE <T> | You reach out with your mind and paralyse <T>. | 1.70 s (Willow) | 2.00 s |
| (the target died) | You have lost your telepathic lock upon <T>. | | |

These readings are log 1's monk, another player: outside Rain every reading was 0.85 of the wiki's
figure and the one Rain reading was 0.72. Their cause for that monk is not known. **Ours are the same
ratios, and for us the cause is known:** the Aldar Diadem (`faster_eq` level 2, x0.85 in every form),
and Rain about x0.85 more. Our logs print "Equilibrium used: 1.07s" x46 and "1.27s" x11 for MIND
IMPATIENCE (wiki 1.50). The factors and every reading: `kb/mechanics/balance-and-queueing.md`, "Our
speed factors"; the code: `ataxia_eqFactor` (`misc_scripts/033_Artefacts.lua`). No victim-side line
of any MIND ability has been captured yet.

### Blackout

The user: **"Blackout is a CRITICAL affliction to give (you give it once, they usually touch tree to
cure and we give it again). Under blackout they cannot see what we do to them."** Mystor
(`.claude/classes/monk.md`): "Also if you arent using blackout at all in the rest of your attacks.
Blackout in rain is basically a no brainer. You can blackout, and then combo 1 time. And the combo is
hidden."
- **MIND BLACKOUT** (wiki): 800 mana and 4.00 s of equilibrium. Ours is predicted at 3.40 s (the Aldar
  Diadem) and about 2.89 s in Rain, by the factors in `kb/mechanics/balance-and-queueing.md`; no reading
  yet.
- **The game's record** (`AFFLICTION SHOW blackout`): it lasts **4 seconds** and is cured by **time**.
  The victim gets no line when it lands, and "Your senses return to you as the blackout ends." when it
  expires. It "obscures your prompt and prevents you from seeing many things happening". It is not
  marked NoRandomCure, and in log 2 the **tree** cured it.
- **Seen live** (log 2, the victim's side): their prompt read BLACKOUT; the lines of their own
  actions ("You take a drink...", "You eat...", "You touch the tree...") and the bloodroot's cure line
  vanished while their curing kept firing, but "The elixir heals and soothes you." and their balance,
  ready, stun-ended and ferocity lines still printed; a stun ended with no visible cause; and they
  still saw the monk eat ("Dominius eats an aurum flake."). They touched the tree 1.85 s in, and it
  ended.
- **Why it matters:** a blackout they tree away is a tree (about 14 s cooldown, log 2) not spent on
  the lock, and the combo behind it is hidden. Give it again after the tree.
- **Not captured yet:** our own MIND BLACKOUT success line. Mystor never sent it in his six logs
  ("blackout" occurs nowhere in them), though he calls it "basically a no brainer" in Rain (players
  file:33). vv (`shikudo/011`) has it wired and OFF (`shikudo.tele.blackout = false`) until three
  things are settled live: that line, the lock question ([CONFLICTS.md](../CONFLICTS.md) #7), and
  whether the game takes `mind blackout` or `mind blackout <target>` (the wiki's syntax names no
  target).

## Dispatch, as it was done

"Placing one foot on the chest of <T> to hold her in place, you drive your staff down with all
your strength into her weakened throat. The gurgling death rattle is the only sound to herald her
death as she gives a single great convulsion beneath your heel, then falls still." Then "You have
slain <T>."

The last minute (Gaital form): `sweep flashheel left` put her down at 13:17 ("The staff sweeps
the legs out from under Claes, sending her sprawling.") and **she never stood again**. Each round
the monk broke a leg again (`flashheel left ruku right ruku left`, `flashheel right ...`,
`flashheel left needle jinzuku`) and she spent her turns mending her legs; no "stands up" line
follows the sweep (that the broken leg is what kept her down is ASSUMED). The final needle pushed
the head over 100% and crushed the throat, and `dispatch Claes` followed at once. The logger's
limb tracker read head 110, torso 112, left arm 42, right arm 50, left leg 8, right leg 101.

**DISPATCH works outside Gaital, and can name a form.** Mystor's Apostate kill (LcJC-rJ5, his
client's summary lines): at `[Gaital]:5` (:5834) one command sent `transition to rain form/dispatch
Agathon oak` (:5847); "You: Rain Form" (:5851), "You: Dispatch -> Agathon" (:5852), then "You have
slain Agathon." (:5859). So the Dispatch landed from Rain, as the wiki allows ("may be used
regardless of your form", Shikudo.wiki:369), with Oak named as the form to flow into. Before it,
Mystor finished the head with SPINKICK on the prone target: `combo Agathon needle spinkick kuro
right` (:5797), the needle +6.7% to 95.2% and the spinkick +15% to 100% (:5801-5803, his client's
summary lines).

**What the dispatch offense (006) takes from these kills (v4.7.420):** the kill check is the game's
three conditions, with no leg; ONE needle crushes the throat (`flashheel left needle jinzuku`,
attacker:2566, :2662), so a second needle goes in the same combo only while the head would still be
short of 100 after the first (and after a spinkick in that combo), and otherwise the slot gives
slickness (ruku torso) or addiction (jinzuku); a flashheel that keeps her down (the leg not yet
broken, never into her parry, pushed to 100% on the sweep round and while she is down); and
spinkick on a prone head when she stays down and one needle would not finish it. The code:
`.claude/classes/monk.md`.

## The two fights

**Log 1, the Shikudo's (86 s, a win).** Every combo round, and the Dispatch, sent one server alias:
`dismount`, `stand`, `wield staff`, `mind lock`, `parry <limb>`, the combo (or `dispatch Claes`),
`assess`. MIND IMPATIENCE went through the same alias with the combo swapped out for it. MIND
PARALYSE (`mp`) and both MIND TRAVELs (`mt`) went out as bare queued commands
(`queue addclearfull eb mind paralyse Claes`), without the alias's dismount, lock, parry or assess.
The plan, in order:
1. **Gaital:** dawnkick and kuro kuro, then flashheel and two kuros on one leg, over and over (the
   leg broke each time and was mended each time), then TRANSITION TO RAIN FORM at kata 12.
2. **Rain:** frontkick, kuro, ruku to the arm (prone, weariness or lethargy, clumsiness or healthleech).
3. **Oak** (at kata 18): nervestrike, livestrike, risingkick to the head; nervestrike, ruku torso,
   risingkick, then on to Willow.
4. **Willow:** flashheel, hiru, hiraku while she was prone (she mended her legs and stood up
   right after). MIND IMPATIENCE and MIND PARALYSE between combos, and SHATTER when she raised a
   shield.
5. Back through Rain and Oak (livestrike, kuro, risingkick to the torso) to **Gaital** at kata 13.
6. Gaital to Rain at kata 10, then ADOPT Gaital (4.1 s of balance); sweep and flashheel; flashheel
   and two rukus to the arms; flashheel, needle, jinzuku; **Dispatch**.

The Runewarden cured with kelp, goldenseal, ginseng, bloodroot, moss and her elixir, mending on
her legs after every flashheel, the tree tattoo, FOCUS, a shield tattoo, sileris, and a Dagaz
rune on the ground that cured afflictions periodically. See [runewarden-snb.md](runewarden-snb.md).

**Log 2, the Runewarden's (a loss for the monk).** Dominius opened in Rain (kuro, kuro,
frontkick), mixed in nervestrike, livestrike, hiru, hiraku, risingkick and flashheel, and cured
paralysis with magnesium again and again. Claes was blacked out once (15:04:39; the source is not
shown, most likely MIND BLACKOUT) and touched the tree 1.85 s later. It came inside one of his Oak
combo rounds: "[AFF]: Blackout" printed after his nervestrike and livestrike, before the prompt, and
no third attack printed (each of his other seven Oak rounds had a rising kick to the torso). The
unexplained "You are no longer stunned." may be that hidden kick. If the source was MIND BLACKOUT
(equilibrium), it went out in the same round as a combo (balance), which log 1's alias never did.
Settle it on our first MIND BLACKOUT. Claes sliced the torso to 104%, razed his shield and
rebounding, then impaled and disembowelled him.

## Mystor's six arena fights (2026-10-11, first pass)

Mystor's own logs: `kb/raw/logs/2026-10-11_mystor_*` (how to read his client's output:
`kb/raw/logs/README.md`). In five of the six he ran MIND SAPIENCE on the opponent, so the logs show
the opponent's own typed commands (`--> Agathon: dsl Mystor left leg epteth epteth`). His plan, in
his words (`kb/raw/players/shikudo-2026-10-11.txt`): Rain to 10 kata with two rounds of arm prep
(frontkick to the arm, kuro, ruku: damage, prone, clumsiness, healthleech, weariness, lethargy),
then Oak (asthma, slickness), then Willow for the lock.

| Log | Opponent | Result | How it ended |
|---|---|---|---|
| EveP2TVe | Belaziel, Depthswalker | lost, about 49 s | SHADOW DICTATE: "Belaziel leans forward and whispers a single word into your ear: "Die"." |
| FceAmb0o | Agathon, Infernal with two scimitars | won | three KAI CHOKEs took him to 249/7281 (3%); he died moments later |
| LcJC-rJ5 | Agathon, Apostate | won | SPINKICK to the head (100%), then DISPATCH |
| c.iJVmpL | Agathon, Infernal | won | MIND SCYTHE |
| t54WWU6b | Agathon (first read: Shaman, from his curses and jinxes; no Sapience in this log) | lost, truelocked | "A roar of triumph bursts from Agathon and with horrified realization, you watch as he brings his whirling scimitar towards your neck, severing your head from your body." |
| vNTjvghY | Agathon, Infernal | won | KAI CHOKE, then "Agathon collapses to the ground, his life snuffed out like a candle." |

**Measured by his client** (`[Bal Spent]` / `[Eq Spent]` lines, all six logs; script output in the
session scratchpad, `timings2.py`):
- **Balance:** 2.1 s for every combo except in Willow (1.9 s, flashheel + hiraku + hiru, 15 times),
  with dawnkick (2.8 s) and with spinkick (needle + spinkick + kuro, 3.7 s). A transition at the front
  of a combo and a SHATTER inside one cost nothing extra. His commonest combos: Rain frontkick + kuro
  + ruku (29 times; also frontkick + ruku + kuro/ruku), Oak nervestrike + risingkick + ruku / livestrike /
  kuro, Gaital flashheel + kuro/ruku + ruku/jinzuku, Maelstrom risingkick + jinzuku + ruku.
- **Equilibrium: on Mystor's client Rain takes 0.72 of the wiki's figure and every other form 0.85.**
  The "Ours" column is from our own logs (the game's "Equilibrium used:" lines, `kb/raw/logs/ours/`);
  blank = no reading of ours.

  | Ability | Mystor, Rain | Mystor, other forms | Wiki | Ours |
  |---|---|---|---|---|
  | MIND IMPATIENCE | 1.07 s (20) | 1.27 s (12) | 1.50 s | 1.07 s (46), 1.27 s (11) |
  | MIND PARALYSE | 1.44 s (26) | 1.70 s (2) | 2.00 s | |
  | MIND CONFUSE | 1.44 s (1) | 1.70 s (2) | 2.00 s | 1.44 s (3) |
  | MIND HALLUCINATE | | 1.70 s (2) | 2.00 s | |
  | MIND THROW | 2.16 s (2) | | 3.00 s | |
  | MIND DISRUPT | 2.89 s (10) | 3.40 s (3) | 4.00 s | |
  | MIND SAPIENCE | 2.89 s (13) | 3.40 s (1) | 4.00 s | |
  | MIND SCYTHE | 2.89 s (1) | | 4.00 s | |
  | MIND BATTER | 2.70 s (1) | | 4.00 s | |
  | CURSEWARD | 2.89 s (12) | | | |
  | KAI CHOKE | | 3.40 s (4) | 4.00 s | 2.60 s (4, `ours/2026-11-03_081532_Tabethys.log`:2959-3276) |
  | KAI CRIPPLE | 2.89 s (1) | | | |

  **Whose speed-up is it?** For Mystor the cause is NOT known: he is quick-witted
  (`.claude/classes/monk.md`:1517-1519), and a 15% Aldar Diadem fits his 0.85 exactly
  (`docs/artefacts-reference.md`:106); either, or both, can be the cause. For US it is known: we are
  Nimble, not quick-witted (the user's TRAIT LIST KNOWN, below), and we wear the Aldar Diadem at all times (the
  user, 2026-11-13), so our 0.85 is the Diadem and Rain takes about another 15% (0.72 / 0.85). Our
  factors: `kb/mechanics/balance-and-queueing.md`, "Our speed factors". Open: BATTER's single 2.70 s
  (Mystor's) and our KAI CHOKE 2.60 s fit neither ratio.
- **Kata:** outside Rain no chain of his went past 12 (Oak, Gaital, Willow and Maelstrom each reached
  exactly 12 in FceAmb0o); Rain reached 16 (LcJC-rJ5). Log 1's monk reached 13 in Oak, so 12 is his
  habit or a soft limit, not a hard cap (CONFLICTS #8). Over his six logs his prompts show 19 Rain
  stints, 11 of them ending at 15 or 16, and no other form past 12: our kata policy (above) is
  taken from this.
- **Kai costs, measured from his prompt's `K:` (kai is a percentage, 0-100), all equal to the
  wiki:** KAI BOOST 11 (`K:12%` to `K:1%`, LcJC-rJ5:546-575), KAI CRIPPLE 41 (`K:100%` to `K:59%`,
  LcJC-rJ5:2700-2728), KAI CHOKE 10 (`K:95%`, 85, 75, 65 over three chokes, FceAmb0o:6386-6447). No
  log has a KAI SURGE. Its cost is 31 by the game's record 899, not the wiki's 45 (CONFLICTS, was #9). BOOST went out in the same
  command as a combo (`parry left leg/kai boost/combo Agathon ...`, LcJC-rJ5:561).
- **"Doubleaff" is his client's annotation, not game text.** His client tags each strike line with
  `Kata is N`, and adds `Doubleaff` after a ruku to the ARM from the 10th action of a chain and after
  a kuro from the 12th: every one at or above those counts in his six logs, none below, and never
  a ruku to the torso (which gives only slickness, with nothing to double). It fits what he told
  us: "I try to achieve 9/10 kata for the double up on kuro and ruku" (transcript in
  `.claude/classes/monk.md`) and "shooting for 10 kata in rain with 2x arm prep"
  (`kb/raw/players/shikudo-2026-10-11.txt:22`). Nothing in our code reads it, and AB SHIKUDO RUKU /
  KURO have not been checked for it.

**New lines (not in this page before):**
- **Nervestrike does have a line naming the target:** "Horror overcomes the face of <T> as his body
  locks in paralysis." (48 times, each right after his nervestrike, light ones included). This page
  said it had none. Since v4.7.415 `3rd_person_shikudo/008` records paralysis from it.
- **KAI CHOKE:** "<T> gasps and stumbles as an unseen force crushes the life breath out of him." It
  was his finisher in two fights; in vNTjvghY the kill line followed: "<T> collapses to the ground, his
  life snuffed out like a candle."
- **KAI CRIPPLE** (LcJC-rJ5:2726): his client showed all four of the target's limbs at level 1 right
  after (its own model, not game text).
- **The Infernal's death aura:** "You feel sickened and weak by the aura of death emanating from <T>."
  then "You take 547 magical, damage." (40 times). Before his attack he wipes his scimitar: "<T>
  carefully wipes all the venoms off of a Scimitar of Eagles." and, as he attacks, "<T>'s aura of
  weapons rebounding disappears.".

**What the opponents typed** (Sapience; grouped per prompt, script `sapience.py`):
- **Infernal** (FceAmb0o): `stand / wield scimitar<id> scimitar<id> / wipe scimitar<id> / dsl Mystor
  left leg <venom> <venom> / assess Mystor`. The venom pairs were epteth + epteth, xentio + curare and
  epseth + epseth, all on the left leg. Between attacks he cured with `eat aurum` (often after
  `outr aurum`), `fitness`, `eat magnesium`, `smoke malachite`, `sip health`, `apply quicksilver` and
  `touch tree`.
- **Apostate** (LcJC-rJ5): `stand`, then `touch mercy / order loyals kill Mystor / g body / truestare /
  deadeyes Mystor <aff> <aff> / contemplate Mystor`. The pairs were breach + sensitivity, impatience +
  paralysis, stupid + paralysis and clumsy + paralysis. He cured with `eat aurum`, `eat magnesium`,
  `outr potash / eat potash`, `focus mind`, `touch tree` and `sip health`. He also told his party what
  Mystor had (`pt Mystor: impatience paralysis`).
- **Depthswalker** (EveP2TVe):
  - Opening: `touch amnesia / stand / wield shield scythe / chrono assert / chrono loop boost / chrono
    dilation`, and a monolith (`artefact recall`, `chrono distortion`).
  - Every attack: `touch amnesia / stand / put bomb in pack / get body / wipe scythe / wield shield
    scythe / shadow attune Mystor to degeneration / shadow instill scythe with
    <retribution|madness|depression> / chrono assert / shadow reap Mystor <venom> / assess Mystor /
    contemplate Mystor`.
  - The kill: `wield scythe dagger / unwield right / unwield left / intone tooros / shadow dictate
    Mystor`.
  - He cured with `eat kelp`, `touch tree` and `sip health`.

Full write-up of each fight (timeline, the opponent's rotation and curing order, every distinct game
line, lessons): [fights/](fights/README.md).

## Mystor's lock route, counted (v4.7.420)

The lock offense (`shikudo/007`, `sr`) is built on these counts since v4.7.420, and its comments cite
them. **How they were counted** (scripts in the session scratchpad): transitions from his client's
form lines (`You: <Form> Form`), with the kata from the prompt before each (`[<Form>]:N`); his
commands from his `[Zax]:` lines. His commands put the transition FIRST, so that kata is the chain the
transition was judged on. **His target model** (the prompt's second row: `AST(99%)`, `SLCK(99%)`,
`ANO(66%)` and so on) is his client's belief, not game text; the findings that rest on it say so.

**56 transitions, none into Tykonos, none below a chain of 5:**

| From | To | Times | Chain on the prompt before |
|---|---|---|---|
| Rain | Oak | 17 | 15 ten times, 16 once, 12 twice, 14, 10, and 6 twice (vNTjvghY:8285, :8789, his last lock cycle) |
| Oak | Gaital | 13 | 12 every time |
| Gaital | Rain | 11 | 12 nine times; 5 twice (LcJC-rJ5:5851, the round that dispatched; c.iJVmpL:4060) |
| Oak | Willow | 6 | 12, 6, 9, 6, 6, 6 |
| Willow | Rain | 5 | 12 four times, 6 once |
| Gaital | Maelstrom | 2 | 6 and 9 (FceAmb0o:5856, vNTjvghY:7558) |
| Maelstrom | Oak | 2 | 12 both times |

- **Rain is where the arm prep happens:** "me shooting for 10 kata in rain with 2x arm prep" (players
  file:22); his Rain combo is frontkick, kuro and ruku ("frontkick arm kuro ruku", players file:23),
  with the frontkick and the ruku on one arm (`combo Agathon frontkick right ruku right ruku right`,
  vNTjvghY:928-938).
- **Oak to Willow only with asthma AND slickness on and anorexia OFF** (his model). At all six moves
  his model showed AST and SLCK and no ANO: the rows vNTjvghY:7968 and :8437, FceAmb0o:4600 and
  :6223, LcJC-rJ5:1054 and :2234, each followed by its Willow form line (:7980, :8448, :4611, :6234,
  :1065, :2245). No Oak prompt at kata 5+ in the six logs has all three in his model. So anorexia
  comes LAST, from Willow's hiraku: `flashheel right hiraku light hiru light` (vNTjvghY:7976;
  FceAmb0o:4607, :6230). Willow has no kuro and no nervestrike (DART, SWEEP, HIRU, FLASHHEEL, HIRAKU:
  Shikudo.wiki:89).
- **The Oak half alone does not send him to Willow:** in c.iJVmpL (the MIND SCYTHE fight) his model
  had asthma and slickness on in Oak at kata 6 and 9 in two stints (from :1083 and :3519), and he
  stayed, leaving for Gaital at 12 (:1275, :3866).
- **Oak's lock-window combo puts asthma and slickness on together:** `risingkick torso livestrike
  light ruku torso` (vNTjvghY:8281, FceAmb0o:6124), with nervestrike and kuro around it
  (vNTjvghY:7918, :8390; FceAmb0o:6162). His Oak kick there is RISINGKICK TORSO. KAI CHOKE deals
  increased damage to a target with a damaged or mangled torso (or head, or a mind clamp; any one of
  them, Kaido.wiki:289), so the torso kicks raise the choke only once the torso is damaged (the game's
  mild internal trauma). That this is why he kicks the torso is our reading, not his words.
- **Both lock fights ran Oak -> Gaital -> Maelstrom -> Oak -> Willow** (FceAmb0o:5721-6234,
  vNTjvghY:7333-7980). FceAmb0o's kill followed in Willow; vNTjvghY went round Willow -> Rain -> Oak
  twice more (:8116-8789) and killed in Oak.

**Telepathy is a round of its own** (his `[Zax]:` lines): 274 commands carry a combo; 11 of them also
carry MIND LOCK and 3 KAI BOOST, and none a MIND affliction command. 87 MIND commands went out alone:
impatience 32, paralyse 29, disrupt 13, sapience 7, confuse 2, hallucinate 2, batter 1, scythe 1.
Counted from his `You: Mind <ability>` lines instead, by the form at that moment (a transition at the
front of the round counts as the new form): **79 affliction MIND rounds besides the scythe, 58 of
them in Rain** (paralyse 26, impatience 20, disrupt 10, confuse 1, batter 1) and 21 elsewhere
(impatience 12, disrupt 3, paralyse 2, confuse 2, hallucinate 2). In Rain they came in bursts:
FceAmb0o:2600-2964 is one impatience and seven paralyses, every one at `[Rain]:9`, then a combo. He
sent impatience BEFORE hiraku: in Maelstrom (FceAmb0o:5937), and in the very round that went into
Willow (`transition to willow form/mind lock Agathon/wield shield/mind impatience Agathon`,
vNTjvghY:8444). **MIND BLACKOUT: 0.**

**The kill: confuse and disrupt, then KAI CHOKE every round** (both lock wins; health from his
client's ASSESS bar):
- **FceAmb0o**, in Willow at kata 3, his model showing the truelock (:6301): MIND CONFUSE (:6309),
  MIND DISRUPT (:6361), then `kai choke Agathon` three rounds running (:6394, :6419, :6439). Health
  87.30% (:6368), 53.39% (:6401), 24.47% (:6426), 3.42% (:6446); kai K:95% before the first choke and
  K:65% after the third (:6382, :6447). He lost the lock at :6462, then "You have slain Agathon."
  (:6467).
- **vNTjvghY**, in Oak at kata 3 from 49.92% (:8799): his model had the softlock, weariness and
  confusion (:8827), so MIND IMPATIENCE (:8840) and MIND PARALYSE (:8883) closed the truelock, MIND
  DISRUPT followed (:8916), then `kai choke Agathon` at :8956 (42.07% to 11.63%, :8923, :8963) and at
  :9016. "Agathon gasps and stumbles as an unseen force crushes the life breath out of him." (:8961,
  :9021), "Agathon collapses to the ground, his life snuffed out like a candle." (:9028), "You have
  slain Agathon." (:9029).
- No combo went out between the chokes in either fight, so the chain sat at 3 through them.

**What 007 takes, and what it leaves** (v4.7.420; the code is in `.claude/classes/monk.md`):
- Takes: the route (Rain -> Oak at a chain of 10 with weariness and clumsiness on, at 15, or at once
  mid-lock; Oak -> Willow only with the Oak half on and anorexia off; Oak -> Gaital at 12; Willow ->
  Rain once the Oak half drops, or at 12; never Tykonos); the transition first, worded as he words
  it; a MIND round instead of the combo, impatience before anorexia; RISINGKICK TORSO in Oak; and the
  kill: confuse, disrupt, then KAI CHOKE alone every round.
- Leaves: 007 goes from Gaital to Rain as soon as a transition is legal (he stayed to 12 in 9 of
  11), and never goes to Maelstrom on its own; its Rain filler alternates one MIND round with one
  combo (his bursts ran to eight); and it sends neither his MIND LOCK nor his shield wield on MIND
  rounds (vv can wield one: `shikudo.tele.shield`).

## What our triggers record (CONFIRMED-in-code, test_shikudo_tracking.lua, test_shikudo_dispatch.lua)

Our queued attacks open the "Affs Post Queue - Gated" and "3rd Person Shikudo" trigger groups
until the next prompt (`misc_scripts/001_Queue_Scanning.lua`, `318_Prompt_Trigger.lua`).

- **Strike triggers (563-585)** pair a strike line with the damage line one or two rows later and
  record the affliction. The strike line is matched by its **start** (v4.7.413), because a full
  line with a long staff wraps at this user's 119-124 columns. They record nothing when no damage
  line prints: parried strikes (right), light strikes and absorbed blows (the effect lines and the
  strike ledger record those; see below).
- **Any staff, and our strike lines gagged in PvP only** (v4.7.420). The patterns that named one
  staff ("a twisted oaken staff") now take any, as early fragments: 166 (the SHATTER line,
  `^Bracing your feet, you drive .+ towards`; attacker:1109), `calls/008` (nervestrike, still switched
  off) and the ten staff patterns of `gags/001` (our own strike lines, gagged; its eleventh, the
  frontkick's `...a straight kick at the shoulder of (\w+)\.$`, never matches the real "You lash out
  with a straight kick at the left shoulder of Claes.", attacker:360). Most end before the target's
  name; `calls/008` (`...at the side of (\w+)'s neck`) and two of the gags (ruku's `...at \w+ in a
  controlled arc`, jinzuku's `^Stepping to the side of \w+, ...`) still read a one-word name. Staves
  differ: Dominius wields "a dark ash wood staff" (defender:136). Whole lines could
  not survive the wrap anyway: ruku to the arm is 121 columns with that staff ("You spin a full
  rotation, bringing a twisted oaken staff around in a blur of motion to smash into the right arm of
  Claes.", attacker:374), two rows at a 119-column wrap; `gags/001` now also gags the tail row of a
  wrapped line (`tempLineTrigger(1, 1, ...)`, the highlighting/071 idiom). **A fragment that ends
  before the name matches a denizen too** (the old patterns ended in a one-word name), so 166 and
  `gags/001` act only in PvP: they return when the target is not a name or the basher is on, the two
  facts the basher's own triggers 337/338 test. Without it, bashing as a Shikudo hid our own strike
  lines, and every shatter round of the basher cleared the PvP target's shield through `erAff`. 168,
  which answers the game's refusal to adopt a form without a staff (its pattern; no capture in
  kb/raw), wields `shikudo.staffRef()`: the `skstaff` setting, else the bare keyword `staff`.
- **Effect-line triggers** (`3rd_person_shikudo/`, `calls/`) record from the effect line, which
  prints whenever the affliction lands. They are the only record of livestrike and hiru as a later
  strike, and of light and absorbed blows other than ruku to the arm (the strike ledger, below).
  v4.7.419 deleted two duplicates: 586, a copy of `3rd_person_shikudo/004` that recorded slickness
  a second time after every ruku to the torso, and the switched-off `calls/004`, an arm-line
  recorder with no target check.
- **Dedupe:** a strike trigger sets `ignoreThirdPerson`, and the effect-line trigger for the same
  hit skips once and clears it, so kuro does not step from weariness to lethargy twice. **587
  clears the flag at every strike line** (v4.7.414); before that, a strike with no effect-line
  partner (nervestrike, frontkick, risingkick, spinkick, ruku to the arm) left it set, and the
  next absorbed or light blow's effect line was skipped. Log 1 has the case at 12:14: a combo
  ended with ruku to the arm, and the next kuro's damage line never printed. Since v4.7.419
  `3rd_person_shikudo/001` (livestrike) skips once too, so a damaged livestrike records asthma
  once (576 already recorded it from the damage line); before, it recorded asthma twice.
- **The strike ledger** (phase 3a, v4.7.419: `levi_scripts/shikudo/010_Shikudo_Strike_Ledger.lua`,
  the global `shikudoLedger`, and trigger 789) records **ruku to the arm**, whose effect line names
  no target: "The staff connects to the right arm with a resounding crack, the limb flopping
  uselessly." That line prints on light, absorbed and damaged hits alike (after all 47 rukus to
  the arm in vNTjvghY). 587 opens an entry at every strike line (and reads up to two more rows when
  the strike line wraps); 789 hands the ledger every line that can end a strike; the prompt (318)
  expires the entry. An arm line counts only for the strike in flight, and only when that strike
  is a ruku to the same arm, at our target, under 2 s old and not dropped: then it records
  clumsiness, or healthleech once the target is clumsy, with 578's party relay, once per strike. A
  parry by the target, "You fumble your strike, the attack going wide." and a shield's rebound
  ("A dizzying beam of energy strikes you as your attack rebounds off of ...") DROP the strike.
  **Nothing is recorded without a line:** in Mystor's six logs all 202 strikes with no damage line
  were followed at once by an outcome line (174 effect lines, 17 parries, 8 fumbles, 3 damage
  lines; the counts are in the `010` header), so a strike that ends with no line is counted, never
  committed. Diagnostics: `shikudoLedger.unresolved` (strikes that ended with no outcome line,
  text in `lastUnresolved`) and `shikudoLedger.refused` (arm lines the strike in flight did not fit,
  with `lastRefused = { why, text }`; why is `unfinished` (the wrapped tail never came), `stale`,
  `not a ruku to that arm` or `other target`). With `shikudoLedger.debug = true` both echo the
  strike's text, which is how an unseen outcome line or wording gets captured. **Not yet checked
  live.** The FIRST-strike ruku to the arm line ("You whip <staff> at <T> in a controlled arc,
  bringing its length to crack against her right arm.") is ASSUMED from trigger 584's older pattern:
  no log has it (the torso form is at attacker:1807). If the game words it differently, the ledger
  refuses it as `not a ruku to that arm` and reports the text.
- **Telepathy** (`telepathy_tekura/`, the same gated window): confuse, batter, paralyse, stupidity,
  disrupt and impatience have triggers; blackout, epilepsy, amnesia, strip, deadening, scythe, fear,
  pacify, daze, isolate and clamp do not. A MIND affliction sent outside the server queue is never
  seen by them. No alias does that today: `mba`, `mp`, `mi` and `md` queue, and the unqueued `min`,
  `ml`, `mu`, `mhl`, `mha` and `mhd` send LOCK, UNLOCK and HALLUCINATE, which these triggers do not
  match (the lock line, 701, is ungated). Since v4.7.419 `mp` sends `mind paralyse`, the spelling the
  game accepted (attacker:1063-1064 sent, :1067 "You reach out with your mind and paralyse Claes."),
  not `paralyze`; `mrap`, which read an `affstrack` nothing assigns and threw on every use, is gone.
- **Blackout on the target:** nothing records MIND BLACKOUT (our own success line has never been
  captured). The two blackout recorders, Psion LIGHTSTEAL (525) and Knight CONCUSS (`snb/008`), both
  only on a prone target, record it since v4.7.419 through `ataxia_tarAffTimed("blackout")` for the
  game's 4 s (`ataxia_TARGET_AFF_SECONDS` in 017); a repeat restarts the clock. Before, each used a
  raw 3.5 s timer that a second blackout never cancelled, so the first timer erased the second
  blackout early. 525 now calls "blackout" to the party only when it lands, and names the person
  struck rather than the global `target`. A tree also cures it (below).
- **The target's tree is one charge** (v4.7.419, every class). Blackout has been in the tree pool
  since v4.7.416. With V3 on, trigger 389 calls `ataxia_targetTreeV3()` (`curing/002`), which lets
  `onTargetTreeV3` branch over the pool, then clears from tAffs (through `ataxia_tarAffFaded`, so
  blackout's 4 s clock stops too) every pool affliction that was present before the tree and is
  below 0.01 after it. When nothing branch-tracked in the pool was present and V3 accepted the tree
  (not an illusion), it also takes ONE level-1 broken limb, the first present (left leg, right leg,
  left arm, right arm): V3 tracks limbs simply and cannot branch them. `tSingleRandom({ noErase =
  true })` then erases nothing. Before, `tSingleRandom()` erased its own pick on top of the
  branching, so one tree on asthma, slickness and blackout summed to 4/3 afflictions where the truth
  is 2, and a real lock piece was lost. With V3 off, `tSingleRandom()` still erases one. 389 also
  stamps `ataxiaTemp.targetTreeAt` (the target's last tree); a target switch resets `tBals.tree` but
  not the stamp, so read it only while `tBals.tree` is false.
- **Telepathy in the offense** (v4.7.420; v4.7.417 chained MIND IMPATIENCE / BATTER / PARALYSE after
  the lock's combo, gated on equilibrium at the press). Every MIND command goes out as a round of its
  own (`queue addclear free`, which waits for equilibrium AND balance), never after a combo, with no
  mind lock first and no equilibrium gate:
  - **the lock (007, `sr`)**: MIND IMPATIENCE as soon as asthma, slickness or anorexia is on without
    it, and MIND PARALYSE to close softlock + impatience (both critical); a Rain filler (impatience,
    paralyse, disrupt; no filler paralyse on an Apostate); at most two MIND rounds in a row; then its
    kill: MIND CONFUSE, MIND DISRUPT, KAI CHOKE. No MIND BATTER.
  - **`vv` (011, `shikudo.dispatchMind`)**: the dispatch offense with MIND rounds between its combos
    (impatience to close a softlock, disrupt on a confused target, a Rain burst from kata 9). MIND
    BLACKOUT and MIND SCYTHE (with the MIND BATTER that sets it up) are wired and switched off
    (`shikudo.tele.blackout`, `shikudo.tele.scythe`).
  - `zz`, `xx` and `sk` (006) send none. The PvE basher's `aconfig monk` MIND CRUSH is separate.
    `disruptmind()` (`levi_scripts/telepathy/001_DISRUPT.lua`), which nothing called, was deleted in
    v4.7.419.
  Both 007 and 011 count a round when the game's run line shows it RAN, not when the key is pressed
  (`.claude/classes/monk.md`): the line is the package's queue pattern, `[System]: Running queued
  <q> command: <cmd>` (`clean-up/001_Queue_Scanning.lua`:34), which no capture in kb/raw shows.
- **A refused transition keeps our kata count** (v4.7.417): `shikudo/002_Reset_Failsafe` still
  matches "A kata of at least N must be performed" but no longer zeroes `ataxia.vitals.kata`. The
  basher comments that assumed a reset are corrected (`basher/002_Class_Bashing.lua` 2620 in
  v4.7.417, 2361 in v4.7.419).
- **Nervestrike's own effect line** (`3rd_person_shikudo/008`, v4.7.415) records paralysis, so a light
  or absorbed nervestrike is recorded too; with a damage line, 563 records it and sets the dedupe flag.
- **The target's CONCENTRATE** ("<T>'s eyes lose their focus suddenly.", trigger 788, v4.7.415) clears
  `disrupted`, its only cure (AFFLICTION SHOW: "Cure(s): Concentrate", no duration). Since v4.7.419
  MIND DISRUPT (`telepathy_tekura/007`) gives it through `ataxia_tarAffTimed("disrupted", 10)`, a
  10 s backstop for a concentrate we miss that a re-disrupt restarts, and 788 clears it through
  `ataxia_tarAffFaded`, which also cancels that clock.
- **Still not recorded:** **dawnkick**'s epilepsy (line not captured); target **stuns** (no duration
  is known); MIND BLACKOUT (line not captured); what KAI CRIPPLE does to the target's limbs (no
  trigger); a target's **mangled head** (632 records `damagedhead` once the head reads 100-199% and
  `concussion` at 200%+, but only when no leg, arm or torso reads 100-199%, or 200%+, at the same time:
  its checks are one elseif chain, legs first and the head last, so the leg the dispatch offense pushes
  to 100% hides the head; 581's spinkick no longer records one since v4.7.413), so vv's MIND SCYTHE
  could not fire even switched on. 006's Dispatch check is not affected: `shikudo.headDamaged()` also
  reads the head's damage (006:163-165). Which head level the game calls mangled is uncaptured: Mystor's
  client showed `H3` after a spinkick took the head to 100% (c.iJVmpL:3966-3981, before his scythe at
  :4227). Light and absorbed ruku to the arm is recorded since v4.7.419 (the strike ledger,
  above), which expires a pending strike at the prompt and never commits it.

## Group combat: the 2026-10-27 Mhaldor fight (v4.7.456)

Source: `kb/raw/logs/2026-10-27_shikudo-group-mhaldor.txt` (the user's screen, converted from the
Mudlet HTML export, blank rows removed; line numbers below are that file's). The user fought in a
party of six against four (Sadey, Kutcher, Akri, Crixos) with `sr`, the lock offense (007), in
Rain and Oak.

**What the log shows (CONFIRMED, live):**
- **A bare `wield staff` can take another staff.** On most balance recoveries: "You cease to wield
  a twisted oaken staff." / "You start to wield a Shar'ilian lightspire in your right hand." / "You
  may not carry out a combination utilising Shikudo strikes without the required staff." (281-284,
  595-597, 1443-1445, 1976-1978, 2124-2126, 2493-2495, 2596-2598, 2761-2763). The lightspire is an
  illusion staff (`docs/my-artefacts.md:130`) and answers to "staff". Every round now names the
  staff's item id (`shikudo.staffRef`, `shikudo/006`).
- **ASSESS costs balance without HEALTH INSPECTOR.** "You glance over Akri and see that her health
  is at 7171/7171 [100%]." (2709) printed on a balance recovery where a combo should have gone
  (the user: ASSESS only with Health Inspector, CONTEMPLATE only with Mind Warden). The user's
  TRAIT LIST KNOWN (2026-10-27, pasted): Racial Child of Ceylon; 20 Nimble, 30 Fully fit, 40
  Marksman, 50 Improved physique, 60 Master contemplator, 70 Decorated, 80 Lucky, 90 In service,
  100 Clean freak. So neither is free for this user. The list's rows are `Racial:   <trait>` and
  `Level <n>: <trait>`, between two dashed rules (`misc_scripts/031`, triggers 792/793).
- **A dead target keeps getting rounds.** After "You have slain Sadey." (935) the queue answered
  "Your mental abilities have no power over the dead." about ten times in three seconds, with
  "Nothing can be seen here by that name.", "You detect nothing here by that name.", "I do not
  recognise anything called that here.", "Ahh, I am truly sorry, but I do not see anyone by that
  name here." and "You cannot see that being here." (967-1121). A refused command costs no balance,
  so each press failed at once.
- **The reflection lines of our strikes:** "A reflection of Akri blinks out of existence." took the
  risingkick, and "The attack harmlessly passes through one of Akri's reflections." took the two
  strikes after it (2605-2610). No trigger matched the second line before v4.7.456 (797/798).
- **A starburst tattoo revives a target** right after the kill line ("A starburst tattoo flares and
  bathes Sadey in red light.", 531), so a dead target can stand in the room again within seconds.
- **"How are you wanting to use the Kai power?"** eight times (2152-2310), at kai 41-51, with no
  sender in the package that builds a bare KAI. Unsettled: trigger 796 now names the last command
  that carried KAI.
- **Kai in a group fills fast:** 0 to 51 in about 40 s with five enemies acting (the [LOCK] status
  lines, 279-2433), against one KAI CHOKE sent (1863).

**The group damage route (`shikudo/013`, alias `srd`; `sr` is the lock):** since 2026-11-02 it sends MIND CRUSH in Rain, and KAI
CHOKE if a crush cannot go, with no combos (the user, `kb/raw/players/shikudo-2026-11-02.txt`). Out of Rain it sends `adopt rain form`
alone. **A combo needs equilibrium up, and MIND CRUSH and KAI CHOKE need balance up, so they cannot share a flush in either
order** (CONFIRMED live for the crush, player for the choke; `kb/raw/live/probes_2026-11-01.txt`). MIND CRUSH passes a shield (player).
The full order is in `.claude/classes/monk.md`. **UNCONFIRMED:** that `combo <t> crescent` (one attack) is accepted, and the line a
target holding its breath prints. A choke with no landing line in 1.2 s is taken as held breath for 10 s.

**Impatience and batter (`sr`, `vv`, 2026-11-02):** impatience goes only with 2 or more afflictions on the target, and batter goes while
under that, in Rain. Batter sticks something and spends the target's tree and herb balance (player). Not yet tested in a fight.

## Group combat: the 2026-11-03 alias fight (fixes in v4.7.474)

Sources: `kb/raw/logs/ours/2026-11-03_080944_Lauryyn.log`, `081009_Froedine.log`, `081532_Tabethys.log` (row numbers below are `081009_Froedine`'s unless named), and
`kb/raw/logs/2026-11-03_shikudo-group-alias.txt`, the screen. A party led by Tabethys, 19 minutes, `sr` and `srd`, on v4.7.471 with `aconfig rounds alias`.

**What worked (CONFIRMED, live):** no death for us, no Lua error, 0 alias echoes on screen. `srd` sent no combos. MIND CRUSH landed 3 of 3 (rows 2222, 2418; `Tabethys` 3552), 2.45 s of
equilibrium. KAI CHOKE landed 4, and 1 did not. Impatience: 18 rounds and 1 batter. Of 6 recasts on one target, 4 had a cure seen first.

**What broke, and what changed:**
- **`touch tentacle` left stale attacks** (rows 428-433, 546-550). It now ends the round ([balance-and-queueing.md](../mechanics/balance-and-queueing.md)).
- **An alias keeps its target until the next press** (rows 550, 3838). A new target now clears the queue.
- **Retardation lost the transition,** and the combo behind it was refused from the old form, 3 of 3 (runs at rows 2152, 2736, 2765). A slowed round is now one command.
- **A leader's repeat call wiped the tracker.** 18 of 49 calls named the target we held, and each ran the whole switch, `tAffs.shield` and `tAffs.rebounding` included. Example: two
  impatience rounds at Mizik with no cure seen between them (screen rows 13195, 13320). The repeat now does nothing. 6 more repeats had no party line near them, so they are likely our own `t`,
  and a typed `t` still resets.
- **The curing set followed the called target:** 77 `curingset switch` sends in 19 minutes, each with a defence list reset. In a party it now stays on `normal` (`classDetect.inParty`).

**Not tested by this fight:** no asthma + weariness window on us and no `fitness` send, so the FITNESS hold has not run. **None of the fixes above has run in a fight yet.**

## Group combat: the second 2026-11-03 fight, and our death (v4.7.471)

Sources: `kb/raw/logs/ours/2026-11-03_102138_Tabethys.log`, `2026-11-03_102828_Harkon.log`, and `kb/raw/logs/2026-11-03_shikudo-group-alias-2.txt`, the screen. These ran before v4.7.474 was published (10:33 CST), so **they do not test the
v4.7.474 fixes.** They are the baseline: 21 set switches in under 5 minutes, 18 of 33 repeat calls, 21 `avoid` refusals, 2 of 45 attacks at an old target. Alias rewrites: 39 fired new text, 0 old, 7 did not show.

**We died to two Depthswalkers (`102138_Tabethys`, rows 8749-9313). Alias rounds did not cause it:** the last combo landed 0.88 s before death. The route is in [docs/kill-paths.md](../../docs/kill-paths.md). v4.7.476 adds a
display-only alert (`class_detect/002`): a box at the attune, a box when the shadow is taken, and `SHADOW(name)` beside the locks on the prompt.

## A strategy guide of 2026-01-09, checked against the records (2026-12-02)

Source: `kb/raw/guides/shikudo-strategies_2026-01-09.txt`, a text file from the maintainer's workspace. The author is not
known. **It is not a second witness for most of what it says.** Its Dispatch phases, its kata limits and its "advanced
tactics" repeat `.claude/classes/monk.md` as that page was one day earlier (commit `a8f87ea4`, 2026-01-08), with the errors
that were corrected since. So do not cite it to support that page. The group and utility parts were not in the page then.

**Wrong in the guide** (the game's record wins, `kb/raw/abadmin/`):

| The guide says | The record or the logs |
|---|---|
| DISPATCH needs one broken leg | Prone, a damaged head and a damaged windpipe (`shikudo_dispatch_2513`). A broken leg only keeps the target down |
| Never break a leg before the head is prepped | FLASHHEEL breaks a leg in one blow, and the recorded kill used that every round ("Dispatch, as it was done", above) |
| Phase 3, combo 1: SWEEP + KURO, which breaks both legs | A sweep uses both arm balances, so only a kick goes with it (`shikudo_sweep_2495`). The guide's own example, `sweep flashheel left`, is correct and breaks one leg |
| `frontkick left kuro left kuro right ruku torso` | Four attacks. A combo holds three, and one kick at most (`shikudo_combo_2486`). The legal form is `kuro left kuro right ruku torso` |
| A stumble at 12 kata, and at 24 in Rain | No number is in any record. The chance grows with the chain, and Rain allows twice the normal length (`shikudo_kata_2493`, `shikudo_rain_2497`). Our limits are a policy ("Conflicts and open questions", below) |
| A stumble costs the kata | It also puts the monk back into Tykonos (`shikudo_kata_2493`) |
| A mind lock is required for other Telepathy | Only outside the room and for certain skills ("Telepathy", above) |
| The target sees nothing in a blackout | "Many things", not all (AFFLICTION SHOW blackout) |
| MIND RADIANCE is a defence strip | It is the instant kill (`telepathy_radiance_943`). The strip is MIND STRIP (`telepathy_strip_937`) |
| HYPERFOCUS costs 3.4 s of balance | 3.7 s, twice, for ANOTHER PLAYER (Elmer, artefacts not known: 3ys7NuHA:2301-2306, 2N1HTSWZ:1315-1320). The record lists no cost. Ours is not captured |
| "KAI yourself and other monks" | KAI BOOST and KAI HEAL work on yourself only (`kaido_kaiboost_900`, `kaido_kaiheal_898`) |
| SWK, BBT and JPK in the group part | Tekura commands (sweep, backbreaker, jumpkick). A Shikudo monk does not have them |

**What it adds** (confidence: guide. No log shows these as group tactics. Our lock offense, 007, already sends BATTER, IMPATIENCE
and PARALYSE in a duel. The costs are BASE, from the records):

- **With affliction classes beside us:** MIND BATTER (stupidity, epilepsy and dizziness in one cast, 4.00 s, 500 mana), then MIND
  IMPATIENCE (1.50 s), in Rain. MIND PARALYSE (2.00 s) puts the lock classes ahead. Why it can work (our reasoning): all four
  mental afflictions are cured by goldenseal or plumbum, on the same eating balance that the partner's asthma and paralysis need.
  The classes named are Serpent, Apostate and Occultist.
- **KAI CRIPPLE (4.00 s, 41 kai) when the target is already under pressure,** on the opponent who is hardest to hold: all four
  limbs then compete with the lock afflictions for the target's attention. It is the one kai spend to save for a group kill.
- **In a large group: damage from range.** KAI CHOKE reaches any adventurer in line of sight (4.00 s, 10 kai, 50 mana) and does more to a
  damaged or mangled head or torso, or to a clamped mind. MIND CRUSH reaches five rooms or line of sight, with a lock when the
  target is not in the room (3.40 s, 150 mana). **Our order is the user's, not the guide's:** crush in Rain, and choke
  when the crush cannot go (`srd`, v4.7.456; `kb/raw/players/shikudo-2026-11-02.txt`).
- **MIND BATTER, then MIND DISRUPT on a priority target.** Confusion doubles the recovery of equilibrium (AFFLICTION SHOW), so a
  disrupt after a confusion is the stronger one; our lock offense already sends CONFUSE before DISRUPT.
- **MIND THROW takes one target out of their group** before the fight (3.00 s, 150 mana). The record adds the price: it breaks every
  mind lock that we hold.
- **MIND SAPIENCE on the enemy leader** shows what that person does, so also the orders typed to the group. It needs a lock, costs 4.00 s and 500 mana,
  and then drains mana and willpower. Mystor's logs show how much it gives ("What the opponents typed", above).
- **RADIANCE from a distance:** MIND CLOAK ON (the lock is harder to notice and to reject), lock, MIND ISOLATE (no communication from
  outside the target's room), then MIND RADIANCE. We may do nothing else while it builds, and the target breaks it
  by walking into our room. The record and the wiki differ on the time: 4.00 s and 20.00 s of equilibrium.
- **A hidden strip:** two blackouts (the tree takes the first one), MIND STRIP under the second, a new blackout after two or
  three strips. The goal is the cloak tattoo, and then a throw into a room where the target can be summoned. UNCONFIRMED: no source
  here says that MIND STRIP can take the cloak tattoo.

## Conflicts and open questions

- **Blackout, MIND SCYTHE and the mind lock:** the wiki marks the abilities that need no lock with
  (*) (Telepathy.wiki:6); BLACKOUT and SCYTHE have none, and neither syntax names a target
  (`MIND BLACKOUT`, :418; `MIND SCYTHE`, :429). The players' rule (a lock only for out-of-room targets and
  certain skills such as Radiance and Sapience) says neither needs one in the same room. The one
  scythe in the logs was cast with a lock held (`You: Mindlock (finish)` at c.iJVmpL:1715, `mind
  scythe Agathon` at :4227, the lock lost only after the kill, :4233-4234). Settle each on its first
  live use without a lock. The likely refusal is "You require a mindlock to perform that ability.",
  the line Mystor got for MIND PRINT and SAPIENCE without a lock (LcJC-rJ5:7-10); no trigger gags or
  reads it, so a refused MIND command changes nothing our offense reads and would be picked again on
  every press. That is why vv (011) ships both switched off. "You do not possess a mindlock." is the
  other candidate: trigger `allies_enemies/012` matches it, no log has it, and since v4.7.419 012 no
  longer deletes it.
- **Does a MIND command rebound off a shield?** Every rebound in the logs followed a combo (above,
  "How a strike can fail"). Settle it with one MIND IMPATIENCE into a fresh shield in a spar, with
  `fightlog` on. Our offenses shatter first either way.
- **Does the queue's run line print for a round that runs at once?** 007 and vv count a round when
  "[System]: Running queued <q> command: ..." shows it ran (the package's pattern; no capture in
  kb/raw), and the gated tracking groups already open on it (`queue_Scan`). Whether it prints when
  equilibrium and balance are already up as the round is queued is not stated by HELP 4.6.1, whose
  `CONFIG SHOWQUEUEALERTS` turns these "system messages" on and off. If it does not print, such a
  round is never counted: the next press replaces its pending record. Check once with `fightlog` and
  queue alerts on.
- **Kata limits:** no game number (the wiki: Rain allows twice the normal length, Tykonos never
  stumbles). Since v4.7.420 both offenses read our written policy (monk/004: leave at 12 after the
  combo, Rain 15); their own 12/24 tables are gone. Log 1's Oak 13 and Rain 18 without a stumble rule
  out only a certain stumble at 12, since a stumble is a chance that grows. The stumble recorder
  (monk/003) flags the first probable stumble so its line can be kept.
- **Kai Surge cost: 31**, by the game's own record (`raw/abadmin/kaido_surge_899.txt`) and a player's report
  (classlead #347). The wiki's 45 is old; the code used it from v4.7.419 to v4.7.559
  (`ataxia_KAI_COST`, monk/004). No log has a surge. TK6 sends its KAI SURGE / KAI CRIPPLE dismount only when
  `ataxia_kaiAfford` says it can pay (unknown kai is not enough), and the `ks` alias warns when kai
  is known short and sends anyway. Since v4.7.420 007 reads kai through `ataxia_kai()` and no longer mentions the surge: its kill
  is KAI CHOKE (10 kai), and its status shows "KAI CHOKE READY" once that is affordable. The surge's
  no-remount window (trigger `monk/002`, 15 s) is the code's own guess: the wiki says only "The
  effect will fade over time." (Kaido.wiki:322).
- **Prone extras (hiru's confusion, hiraku's and risingkick's stun):** the wiki has them; neither
  log shows a different line when they apply (hiru and hiraku hit a prone target at 12:29).
- **First-in-combo lines for hiru, hiraku, needle and jinzuku** come from our older triggers, not
  from these logs. Thrust, dart, dawnkick on a prone target and Crescent are in no log. Spinkick's
  strike line is in none either (Mystor's client gags it); after it, on a prone head, "You feel
  something give way under your blow." printed twice (LcJC-rJ5:5804, c.iJVmpL:3973).
- See [CONFLICTS.md](../CONFLICTS.md) for the open items.
