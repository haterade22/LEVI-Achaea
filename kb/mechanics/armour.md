---
topic: armour
confidence: mixed (tagged per claim)
sources:
  - kb/raw/live/2026-12-07_forgeweaver_fullplate.txt
  - kb/raw/abadmin/armoursmithing_fullplate_1849.txt
code:
  - tools/wade_stats.py (armour_swap, FULLPLATE, ARMOUR_NOW)
  - src_new/scripts/levi_ataxia/levi/levi_scripts/gear_system/002_Armour_Paragons.lua (classArmourType)
last_verified: 2026-12-07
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

## The armour that we wear without the boon

**NOT CAPTURED.** As Magi we wear cloth. Its WP ARMOUR answer is owed: capture it outside a wade (WP ARMOUR does not work in a wade, the
maintainer 2026-12-07), and put its numbers in `tools/wade_stats.py`, `ARMOUR_NOW`. Until then the wade report shows the result for
0% to 51% physical resistance.

## Forgeweaver

"You may wear any armour regardless of class, but you lose 10% magic resistance." Rare Defence boon (`010_Boon_Seed.lua`; SECOND-HAND,
the seed). With it a Magi can wear full plate in a wade. Which way the maintainer changes the armour (MORPHARMOUR on the suit that
holds the paragons, or another suit) is not recorded.

**The model** (`wade_stats.armour_swap`; each part an ASSUMPTION, none measured):
- A resistance r to a type lets (1 - r) of it through, so the damage of that type that came through in our armour is scaled by
  (1 - 0.51) / (1 - r_now).
- "Lose 10% magic resistance" adds 10% to the magical damage that came through. This is exact only when our magic resistance is 0.
- How armour stacks with the resistances of boons and defences is not measured (also open in `.claude/projects/mnemosyne/10-wade-log.md`).

**The result** (OURS, 15 Magi wades with recorded hits, 2026-12-07): `.claude/projects/mnemosyne/10-wade-log.md`, "Forgeweaver and
full plate".
