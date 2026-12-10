---
topic: armour
confidence: mixed (tagged per claim)
sources:
  - kb/raw/live/2026-12-07_forgeweaver_fullplate.txt
  - kb/raw/abadmin/armoursmithing_fullplate_1849.txt
code:
  - tools/wade_stats.py (armour_swap, FULLPLATE, ARMOUR_NOW)
  - src_new/scripts/levi_ataxia/levi/levi_scripts/gear_system/002_Armour_Paragons.lua (classArmourType)
last_verified: 2026-12-10
---

# Armour: what each type stops, and Forgeweaver

## The defences of our full plate

**CONFIRMED** (WP ARMOUR, the maintainer's paste, 2026-12-07, `raw/live/2026-12-07_forgeweaver_fullplate.txt`): our suit of full
plate gives **51% physical cutting and 51% physical blunt**, and no other type. It is Empowered and holds 3 paragons (icosagon,
deltahedral, crucious), so another suit of full plate can give other numbers. The game lists only the two physical types, so we assume
that full plate stops no fire, cold, magical or other damage (INFERRED from the list).

ABADMIN calls full plate "the most protective of all the armour it is possible to forge, wearable only by the greatest of knights"
(`raw/abadmin/armoursmithing_fullplate_1849.txt`). Our armour table (`002_Armour_Paragons.lua`, `classArmourType`) gives full plate to
Infernal, Paladin, Runewarden and Unnamable, and cloth to Magi, Psion, Pariah, the dragons and the elemental lords.

## The Shield of Absorption

**CONFIRMED** (WP, the maintainer's paste, 2026-12-07, `raw/live/2026-12-07_shield_of_absorption.txt`): **11% physical cutting and
11% physical blunt**, no other type. The maintainer: "if the class can wield a shield then they also have this shield damage
reduction". How a shield and an armour combine is NOT DOCUMENTED: our model multiplies them as layers (UNVERIFIED), so full plate and
the shield let 0.49 x 0.89 = 44% of a physical hit through.

Classes that wield a shield in our code or docs (a class not in this list is UNVERIFIED, not "cannot"):

| Class | Evidence |
|---|---|
| Magi | `.claude/classes/magi.md:1092`: "Right hand: shield45368 a Shield of Absorption", in every attack |
| Alchemist | `.claude/classes/alchemist.md:350`: `lead_in: "WIELD SHIELD"`, every attack |
| Jester | `.claude/classes/jester.md:197`: "wield blackjack;wield shield" in the round |
| Psion | `.claude/classes/psion.md:65`: `prefix: "wield right shield"` |
| Bard | `.claude/classes/bard.md:397`: the attack "re-wields the shield into the left" hand |
| Shaman | `.claude/classes/shaman.md:187`: "wield shield;invoke regeneration" |
| Monk (Shikudo, the telepathy round) | `.claude/classes/monk.md:1134`: "[wield <shikudo.tele.shield>;]mind" |
| Infernal | `.claude/classes/infernal.md:989`: "our Shield of Absorption" took two hits |
| Pariah | `src_new/scripts/levi_ataxia/levi/ataxia/basher/002_Class_Bashing.lua:4097`: `"wield shield"..sp..brage.."epitaph advance "` |
| Runewarden, Paladin, Unnamable (Sword and Board) | `.claude/classes/runewarden.md:28` (and the same line in paladin.md, unnamable.md): "SnB (Sword and Board)"; `.claude/AGENTS.md:416`: "You must be wielding both a sword and a shield" |

Two-handed and dual-wielding forms (Blademaster, Runewarden 2H and DWC, Serpent's dirk and whip) have no hand for it: INFERRED from
the weapon forms, not checked in the game.
The Forgeweaver model keeps the Magi shield and assumes no Serpent shield on either side of the swap. This is not an equipment
capture. The Serpent backstab opener actually sends `wield shield dirk` (`.claude/classes/serpent.md`, `assassins_blade`); the shield
state throughout GARROTE and BITE remains UNVERIFIED. Wearing full plate alone does not prove a shield was added.

## The armour that we wear without the boon

| Class | Armour without Forgeweaver | WP ARMOUR | Source |
|---|---|---|---|
| Magi | cloth | NOT CAPTURED; `ARMOUR_NOW["Magi"] = None` | Maintainer, 2026-12-07; full plate paste above |
| Serpent | scale mail | Physical cutting 28%, blunt 25% (OURS, CONFIRMED); `ARMOUR_NOW["Serpent"]` | [raw/live/2026-12-10_serpent_scalemail_wp_armour.txt](../raw/live/2026-12-10_serpent_scalemail_wp_armour.txt) |

The maintainer's 2026-12-10 paste describes **3 paragons** in the Serpent suit: **icosagon**, **aeneaous** ("Absorption effect"),
and **crucious**. The WP ARMOUR of 2026-12-10 confirms them and gives the defences (raw file in the table). An absorption effect
is not a measured physical resistance. Do not copy the full plate's deltahedral paragon or its resistance into the scale mail row.

WP ARMOUR answered inside a wade (ripple 31, 2026-12-10, the raw file above), so a capture does not need to wait for the end of
a wade. Put the captured numbers in that class's `tools/wade_stats.py` `ARMOUR_NOW` entry. Until then, the report and the advisor show
scenarios across `NOW_RANGE`, 0% through 51% physical resistance, labelled NOT CAPTURED. Each class uses only its own recorded hits.

## Forgeweaver

"You may wear any armour regardless of class, but you lose 10% magic resistance." Rare Defence boon (`010_Boon_Seed.lua`; SECOND-HAND,
the seed). The maintainer's rule is "we will always switch to fullplate with this boon" (2026-12-10, `.tmp/am/fix_mix.md:26`).
Which way the armour changes (MORPHARMOUR on the suit that holds the paragons, or another suit) is not recorded. The model's
target remains the captured full plate above; the defences of a different target suit are UNVERIFIED.

**The model** (`wade_stats.armour_swap`; each part an ASSUMPTION, none measured):
- A resistance r to a type lets (1 - r) of it through, so the damage of that type that came through in our armour is scaled by
  (1 - 0.51) / (1 - r_now).
- "Lose 10% magic resistance" adds 10% to the magical damage that came through. This is exact only when our magic resistance is 0.
- How armour stacks with the resistances of boons and defences is not measured (also open in `.claude/projects/mnemosyne/10-wade-log.md`).

**The results** (OURS, by class): `.claude/projects/mnemosyne/10-wade-log.md`, "Forgeweaver and full plate". Serpent, with the
captured scale mail (28% cutting, 25% blunt), 30 ripples with recorded hits: about 19% less total damage, and 16% from ripple 21
(2026-12-10). The resistances are captured; the layer and magic-loss rules of the model are still assumptions. The advisor's Forgeweaver score is unchanged.
