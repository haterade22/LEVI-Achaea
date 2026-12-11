---
topic: mnemosyne-boons
confidence: mixed (tagged per claim)
sources:
  - kb/raw/live/2026-12-10_boon_lines.txt
  - kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt
  - kb/raw/live/boon_claim_refused_2026-12-03.txt
  - kb/raw/live/vampire_death_2026-12-03.txt
  - kb/raw/live/survey_silence_death_2026-12-03.txt
  - kb/raw/live/2026-12-04_boon-library_arcane-mastery.txt
  - kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt
  - kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt
  - the user's Mnemosyne history file (27,286 offers and 6,466 claims, read live through Mudlet MCP, 2026-12-03)
  - the maintainer, 2026-12-03 (the Season 3 date)
code:
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/015_Boon_Combos.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/010_Boon_Seed.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/011_Bonuses.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/014_Boon_Advisor.lua
last_verified: 2026-12-04
---

# Mnemosyne boons: what `Unlocked By` means, and what a pause keeps

The recipes are in `M.BOON_COMBO_RECIPES` (`010_Boon_Seed.lua`) and in the player's own catalogue; `mnem combos`
lists them. This page holds what the game does with them.

## `Unlocked By` prints on two kinds of boon

| Parts in the recipe | What happens when we hold them | Count in our history |
|---|---|---|
| Two or more (25 rewards) | The game GIVES the reward at once: "With every required boon now in hand, the mist of the Mnemosyne parts and bestows upon you another: <name>." It costs no pick | 0 of 27,286 offers named one; 20 were given |
| One (Power Up, Renegotiate, Dose of Slike, Dose of Voyria) | The reward is only OPENED: later boon screens can offer it, and it costs a pick | 742 offers; 24 claims, each one offered before |

**CONFIRMED (our history)** for the split. The part must be held first: 657 of the 742 offers came in a climb that had
claimed it, and Power Up was offered 364 times, always after Training Arc, which only 16 of 193 climbs had claimed. The
other 85 offers (Renegotiate) are in runs 142 to 145, whose ripples were recorded as 0, so they cannot be joined to a climb.

- It All Ogre Now ("Your critical strikes deal 100% more damage.", legendary) needs THREE boons: Ogre's Defence, Ogre's
  Speed and Ogre's Strike. **CONFIRMED (contemplate block, `010_Boon_Seed.lua`; given to us once, in
  run 156)**
- 45 boons say `Combo Boon?: Yes` and are in no recipe we know (Indomitable, Elder Wisdom, Plasmatic and others). A recipe
  prints only on the reward's own block, so those rewards are **UNKNOWN**, not absent.

## How often each part is offered

The number of our 145 climb records that reached ripple 20 in which the part was on a boon screen at least once. A part with a
low number is the one that decides if the combo can be finished. **COUNTED (our history, 2026-12-03)**, with two limits: the
record has no class, and a climb that was split by a pause (before v4.7.564) counts as two or more records, so the true
share for a whole climb is higher.

| Final boon | Parts, and the records (of 145) that offered them |
|---|---|
| Flame Soul | Crimson Scales 82, Fire Mastery 44, Flameheart 78 |
| Lightning Soul | Argent Scales 82, Electric Mastery 45, Energetic 87 |
| Frost Soul | Azure Scales 87, Cold Mastery 43, Nightwalker 75 |
| Psychic Soul | Aurum Scales 84, Hyperfixate 71, Psychic Mastery 39 |
| Vapour Soul | Asphyxiation Mastery 48, Iron Throat 90, Oxygenated 53 |
| Ivory Scales | Argent 82, Aurum 84, Azure 87, Crimson 82, Onyx 65, Verdant 86 |
| Mirror Calm | Ashaxei's Mirror 74, Crystal Blue Protection 80, Shattered Glass 75 |
| Mental Stimulant | Expansive Mind 71, Sharp Mind 85, Thirst for Power 67 |
| Luck of Spades | Hidden Gem 88, Lady Luck's Legacy 56, Prodigy 68 |
| Alacrity of the Genesis | Alacritous 57, Temporal Anomaly 68, Timeless Speed 80 |
| Lifebloom | Abundance 73, Font of Life 58, Vigorous 33 |
| Ancient Will | Arcane Will 39, Earthen Will 70 |
| Murderous | Conqueror 63, Revel in Slaughter 76, Violent Impulse 37 |
| Trainwreck | Meathead 81, Poindexter 58, Snowflake 65, Sprightly 37 |
| Ragestrike | Battle Frenzy 50, Rage Within 39, Rage-Fuelled 56, Reckless Rage 71 |
| Bloodsworn Gods | Candour 52, Wrath and Righteousness 24 |
| It All Ogre Now | Ogre's Defence 30, Ogre's Speed 38, Ogre's Strike 39 |
| Sea and Sky | Furious Speed 23, Impetuous 18 |

The combos of class boons (Elementalist, Coda, Graveborn, Roth, Roaring Laughter, Spiritborn, Chiliad) are not in the table: only
some of the records are of that class, so a count over all of them says nothing.

## A paused climb (WADE STILL) keeps everything

- The wade resumes at the same ripple: "You silently slip beneath the water and the world is as it once was.", then the
  boon screen at once, before any wade status. Lives, rerolls and all boons are still there: the list had 41 rows at
  ripple 36, of claims from ripple 1 on. **CONFIRMED (live)**
- `Stilled time remaining` was "30 hours and 24 minutes" after two pauses of a 48-hour budget. **CONFIRMED (live)** that the
  row goes down. What happens at zero is **UNKNOWN**.
- `BOON CLAIMED` prints the echo count in the second column: "Death's Demise   2   common". **CONFIRMED (live)**

## BOON CLAIM: two answers, and the name that the game wants

From `kb/raw/live/boon_claim_refused_2026-12-03.txt` and the wade log of that day (48 claims: 45 taken, 3 refused, none without an answer).

- Taken: `A fulgent eddy falls still.`, at once. With a second pick, `Claim another boon.` follows, and no new screen: the next claim takes another option of the same screen (`kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt:170-176`). **CONFIRMED (live)**. Trigger `mnemosyne/130` reads the line for the death cape's pick.
- Two picks at ripple 1 and each fifth ripple: **OURS (our database, 2026-12-09)**, `.wades/wades.db`, `offers`: at ripple 1, 185 of 206 screens with a claim had 2 claims; on ripples divisible by 5 without Negotiator, 631 of 771 had 2 and 19 had 3. The advisor uses two picks for those ripples; it does not predict Negotiator's extra pick.
- Refused: `No such echo of power lingers for you to claim.` The screen stays open and nothing is spent. **CONFIRMED (live)**, for a wrong name.
- An option `(ECHO) Legacy` is claimed as `legacy`. **CONFIRMED (live)**
- The beginning of a name (`phys`) is refused. **INFERRED** from one refused claim that our code read as Physical Mastery; the typed text is not kept.
  Our alias sends the full name for it since v4.7.595.
- **Our history has no claim of an echo before v4.7.595** (938 echo offers, 0 claims). A count of how often a boon was taken misses them, also in the
  numbers of this page.

## An immunity boon prints each affliction that it stops

`Your immunity shields you from clumsiness.` comes right after the attack that would have given it, one line for each affliction. **CONFIRMED (live)**,
Magi, 2026-12-03 (`vampire_death_2026-12-03.txt:52-103`, `survey_silence_death_2026-12-03.txt:71`). It also comes when a shield took the damage: the affliction was
tried. One line has no name in it: `Your immunity shields you from that which would bring you harm.` What it stops is **UNKNOWN**. The wade log counts
both (trigger `mnemosyne/124`), so we know how often each affliction comes in the tower: `.claude/projects/mnemosyne/10-wade-log.md`.

## Echo of Nemuritoaure: the transfix below 35%

The catalogue text (`010_Boon_Seed.lua`): "You take 25% less physical damage, but falling below 35% health causes you to
become transfixed and lose the benefit for 7 seconds. This can only occur once every 7 seconds." (uncommon).

OURS, one death record (`<profile>/wades/deaths/2026-12-11_144044.txt`, Serpent, ripple 48; not yet filed in `kb/raw/`):
- The line: `You are transfixed by the horror of Nemuritoaure.` (CONFIRMED, e.g. 14:35:15.524, 14:36:33.793, 14:39:03.201),
  right after a hit that took us below 35%. The prompt then shows `TFX`; we writhe ("You begin trying to wrest your
  mind free of that which has transfixed it."), and every action is refused with `You are transfixed and cannot do
  that. You must writhe to escape.`, followed for a weapon round by `You cannot do that because both of your arms must
  be whole and unbound.` with both arms whole.
- In ripple 48 it held us transfixed 21.65 s and stopped the escape tumble 3 s before death 3 (the analysing session's
  figures, INFERRED from the record).
- For us it is a liability: the 25% cut is of physical damage only, and the nightmares of that ripple hit mostly with
  cold and psychic. Our code (v4.7.662): the advisor scores it Costly (`014` `M.scoreBoon`), and while we hold it the
  escape line and the last stand act at 55% in the tower (`009` `S.escapeLine`; the flag `mnemNemuritoaure`). `.claude/projects/mnemosyne/00-reference-from-claude-md.md`.
- UNVERIFIED: whether a shield or another defence keeps the transfix away; whether the 7 s count from the line or from
  the drop below 35%.

## Revel in Slaughter: the cure line

**CAPTURED:** `Slaughter drives impurity from your body.` The line appears at
`kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt:91` and `:103`, stamped `09:40:37.802` and `09:40:37.803`.
It appears again at `:842`. It names no affliction. The adjacent text at `:86-106` and `:836-848` contains no named cure.
This supports counting each line separately, including closely spaced kills.

**UNVERIFIED:** whether this line appears with no affliction to cure. These text excerpts contain no GMCP remove payloads
or affliction snapshots that settle it. The general GMCP ordering note (`.claude/AGENTS.md:1337-1339`) says GMCP came first
in one log and warns against depending on that order. It is not a capture of Revel's own remove and line together.

The recorder in `src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/020_Wade_Log.lua` pairs each exact line with the oldest
unused `Char.Afflictions.Remove` in its preceding 0.25 s (`REVEL_WINDOW`, an implementation choice, UNVERIFIED live).
Both orders pair: a line with no preceding remove waits for a later remove within the same window.
It writes `revel.lines`, `cured`, `none` and `affs` per ripple. `none` means no paired remove. Other cures or stack changes
within that window can be wrongly attributed, and late removes can miss the match. The report and offer row use these
paired counts; `.claude/projects/mnemosyne/10-wade-log.md`, "Revel in Slaughter", defines their denominator and limits.
The live check remains open in `docs/live-checks.md`.

## The masteries

Eight boons, one for each damage type, each with two halves: more damage that WE DEAL of that type, and resistance to it.

| Boon | Text | Source |
|---|---|---|
| Arcane Mastery | "Your magic damage is increased by 15% and you gain 10% magic resistance." Utility, common, a combo part | **CONFIRMED**, the maintainer's paste, 2026-12-04 (`raw/live/2026-12-04_boon-library_arcane-mastery.txt`) |
| Fire Mastery | "Your fire damage dealt is increased by 15% and you gain 10% fire resistance." | **SECOND-HAND** (the seed, `010_Boon_Seed.lua`) |
| Venom Mastery | "Your poison damage dealt is increased by 15% and you gain 10% poison resistance." | **SECOND-HAND** |
| Asphyxiation Mastery | "Your asphyxiation damage dealt is increased by 15% and you gain 10% asphyxiation resistance." | **SECOND-HAND** |
| Physical, Cold, Electric, Psychic Mastery | not captured (`M.BOON_UNDESCRIBED`); the same shape is **not** assumed | -- |

Arcane's text differs from the others: no "dealt", and "magic" where its name says "arcane". The parser (`_dmgBoostFrom`, 011) reads both
forms since 2026-12-04; before that the boon screen read only its resistance half (v4.7.606: "+10% Magical resist", score 28).

**The words of the texts, and the types that the game prints on our hits** ("Damage dealt: N (<type>)"; every type seen in `kb/raw`:
poison, unblockable, psychic, physical blunt, cold, electricity, fire, asphyxiation, physical cutting, magical):

| Word in a boon | Our dealt type | Confidence |
|---|---|---|
| magic | `magical` (the Magi staffcast's acid stream: `raw/live/tsoldasi_mystic_death_2026-11-30.txt:100-101`) | **INFERRED**: the game never names the two together |
| electric | `electricity` | **INFERRED** (the only electric type) |
| venom, poison | `poison` | **CONFIRMED** for venom by Venom Mastery's own text ("poison damage") |
| physical | `physical blunt` and `physical cutting` | **INFERRED** |
| fire, cold, psychic, asphyxiation | the same name | by name |
| arcane | none: no boon text says "arcane damage"; 011 keeps an Arcane row of its own | -- |

`unblockable` has no mastery. The code maps the dealt types in `wade_stats.DEALT_KIND` and the words in 011 `RESIST_TYPES`.

**How the advisor weighs the damage half (2026-12-04).** The maintainer: "they also BOOST our magic damage and some classes use these
... these should state that and be prioritized based on the class we currently are and the damage we do." A boost of x% to one type is
worth x% of that type's share of the damage that we deal, for the class that we play now, from 10 recorded ripples of that class (the
wade log, `.claude/projects/mnemosyne/10-wade-log.md`, "Our hits"): one rule, `M.typeDamageGain` in `014_Boon_Advisor.lua`. A class
that deals none of the type gets only the resistance half.

## Resource boons and measured stat pools

The seed gives these effects. These are source texts, not measured refill results:

| Boon | Stated effect | Source |
|---|---|---|
| Tireless | Defeating a denizen restores 2% willpower and 2% endurance | `src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/010_Boon_Seed.lua:342` |
| Thirst for Power | Deal 10% more damage above 90% mana. It states no refill | `010_Boon_Seed.lua:336` |
| Sharp Mind | Critical strikes restore 5% mana; the echo text says 15% | `010_Boon_Seed.lua:298` |
| Indomitable | Gain 1 constitution; the echo text says 2 | `010_Boon_Seed.lua:191` |
| Elder Wisdom | Gain 1 intelligence; the echo text says 2 | `010_Boon_Seed.lua:127` |
| Strength of Lessers | Gain 5 constitution in lesserform, excluding Dragon and Elemental Lord | `010_Boon_Seed.lua:322` |

`raw/help/4.20_character-statistics.txt:13-16` relates constitution to maximum health and endurance,
and intelligence to maximum mana and magical damage. It gives no amount of health per point.
Its lines 31-32 also warn of diminishing returns. A fixed health formula is **UNVERIFIED**.

The recorder now measures pool minima and combat seconds below 90% per ripple. At each kill,
Tireless's useful capacity is `min(2, 100 - percent at the pre-kill prompt)` for each of willpower
and endurance. The difference from its stated 2% is waste. This is an estimate from available
samples, not a captured restoration. Several kills before a prompt share a sample. Mana records
the deficit only; Thirst for Power supplies no refill to model. Strictly below 90% is exposure,
not exact Thirst downtime: exactly 90% also fails the boon's stated above-90% condition.

Confirmed claims record maximum health, mana, willpower and endurance before the command and at
the next vitals after the claim line. Analysis accepts only a recent baseline and next vitals
within 2 s of confirmation. This is an attribution window chosen for the recorder, not a game
timing claim. It excludes overlapping claims and class changes. It measures every positive-stat
boon named in the seed, by class and boon. For boons that change several stats, change per point
means one point of all those stats together. The cape and other percentage-health boons can still
change maximum health in that same window. A causal stat-only effect is **UNVERIFIED**.

The boon screen uses these measured medians and the current GMCP maximum. Without observations it
says `health per point: not measured yet`, or `no data yet` for resource exposure. Scores stay as
they are. See `.claude/projects/mnemosyne/10-wade-log.md`, "Resource pools and stat claims", for
fields, coverage, denominators and echo increments.

**UNVERIFIED:** no action refusal for insufficient willpower or endurance was found in `kb/raw`
or `kb/afflictions`, including `kb/raw/help`. No refusal trigger was added. The next live check
must capture those lines and verify the vitals/kill/claim ordering before treating estimates as
exact refill or isolated health gain.

## Seasons

- **Season 3 starts on 2026-12-18**, with new boons and boons that change. **UNCONFIRMED**: the maintainer's word, 2026-12-03 ("on the 18th of
  December Season 3 of the Mnem is coming out so there will be new boons and boons that change"). No game text of ours says it yet.
- The hour of the start is **UNKNOWN**. Our code counts the season from midnight, local time, and lets the player set it (`mnem season`).
- The boons we know are Season 2 boons. **INFERRED** from the same words. When Season 2 began is **UNKNOWN**, so every climb in our history is
  counted as Season 2.
- What changes, and whether a season keeps any boon, a recipe or a conflict as it was: **UNKNOWN** until the day. How our code finds a change,
  and the checklist for the day: `.claude/projects/mnemosyne/06-history.md` ("Seasons and the change detector") and
  `docs/plans/mnemosyne-season-3.md`. File the game's own text about the season in `kb/raw/` and replace this list with it.

## Tagged boon lines (2026-12-10)

Source: our own client, Leviticus. The raw file preserves one clocked occurrence
from each profile death log. These are the TASK L mappings supplied by the lead,
checked against the death logs and boon holdings in `../boon-review/boon-lines.html`.
The recorded words are evidence of the line; the attribution is the lead's mapping.
Ankh's Blessing is PROBABLE because another vitality source prints the same words.

| Boon | Verbatim game line | Filed source |
|---|---|---|
| Master of Harmony | Your victory conjures a shell of absolute serenity about your body. | `kb/raw/live/2026-12-10_boon_lines.txt:10` (2026-12-03_194152.txt:108) |
| Tireless | Your kill infuses your bones with vigour and vitality, your mind and body refreshed for the next hunt. | `kb/raw/live/2026-12-10_boon_lines.txt:14` (2026-12-03_194152.txt:106) |
| Expansive Mind | Your triumph instills you with greater reserves of mana. | `kb/raw/live/2026-12-10_boon_lines.txt:18` (2026-12-03_194152.txt:105) |
| Bodybuilder | Your triumph instills you with greater reserves of health. | `kb/raw/live/2026-12-10_boon_lines.txt:22` (2026-12-03_194152.txt:107) |
| Rage-Fuelled | Triumph suffuses you with incredible rage. | `kb/raw/live/2026-12-10_boon_lines.txt:26` (2026-12-03_102442.txt:882) |
| Shattered Glass | A magical shield springs up around you in the wake of your triumph. | `kb/raw/live/2026-12-10_boon_lines.txt:30` (2026-12-03_141240.txt:1502) |
| Dulled Senses | You simply ignore the blow, dulled to the pain as you are. | `kb/raw/live/2026-12-10_boon_lines.txt:34` (2026-12-03_102117.txt:56) |
| Miracle | As if by miracle, you lift another affliction from yourself. | `kb/raw/live/2026-12-10_boon_lines.txt:38` (2026-12-07_095040.txt:918) |
| Ankh's Blessing (PROBABLE) | A pleasant warmth fills your belly as your vitality increases significantly. | `kb/raw/live/2026-12-10_boon_lines.txt:42` (2026-12-07_090217.txt:46) |

The exact whole-line triggers are `mnemosyne/133` through `141`, in the same
order as this table. `020_Wade_Log.lua` tags them in `R.BOON_LINES` and records
individual lines per ripple held. Ankh counts only from GO through the
`R.ANKH_WINDOW = 5` seconds in that file; this is an attribution rule, not a
measured game cooldown. It can still include vitality from another source inside
that window. Miracle uses the common Mnemosyne folder for all classes.

`tools/check_boon_lines.py` checks the registry, trigger calls and raw patterns.
Necrotic Aura, Full Mettle Alchemist and Timequake have old trigger comments
claiming captures but no matching line found in `kb/raw/` or the profile's death
logs. They are UNVERIFIED here and listed in `R.PROC_UNCAPTURED`, alongside the
inferred Evocation of Water and Air lines. They are not counted until filed.
