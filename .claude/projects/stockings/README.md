# Stocking tracker (`ataxiaStockings`)

A running total of what the Fallen Elders stockings give, and of the talisman pieces awarded when one
opens. Added in v4.7.551 at the maintainer's request (2026-12-01).

## Use

- Open a stocking with `OPEN STOCKING<id> FALLENELDERS`. A plain `OPEN STOCKING` asks for the owner
  (logosmas or fallenelders) and opens nothing.
- `stocklog` shows the totals and the number of stockings opened.
- `stocklog last` shows what the last stocking gave, with its talisman pieces.
- `stocklog reset` clears the totals.
- `stocklog extras` lists the duplicates we hold and do not need, with ids (v4.7.570, below).
- `stocklog keep <item>`, `stocklog extra <item>`, `stocklog auto <item>` mark an item: more than one is
  fine, one is enough, no mark.
- The alias is not `stockings`: `STOCKINGS` is a game command (v4.7.552 renamed it).

## How it works

| Part | File |
|---|---|
| Parser, totals, save, display | `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/035_Stockings.lua` |
| Open line (first row) | `src_new/triggers/levi_ataxia/for_levi/leviticus/806_Stocking_Opened.lua` |
| Talisman award line | `src_new/triggers/levi_ataxia/for_levi/leviticus/807_Stocking_Talisman_Award.lua` |
| Duplicates (`ataxiaDuplicates`) | `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/045_Duplicate_Items.lua` |
| `stocklog` alias | `src_new/aliases/levi_ataxia/for_levi/levi_062424/204_Stocklog.lua` |
| Tests | `src_new/tests/test_stockings.lua`, `test_duplicate_items.lua` |

- The open line is several hundred columns. The server wraps it at 119-124, so trigger 806 matches only
  `You open a(n) ... stocking and find`. `ataxiaStockings_more` reads each next row with
  `tempLineTrigger` until a row ends with `inside!`, at most 20 rows. A line it cannot read is reported,
  never counted.
- Items split at commas (and at the one ` and ` of a two-item list). A count in digits drops a final `s`
  (the game also writes `1 raffle tickets`), so `25 raffle tickets` and `a raffle ticket` add to one row, `raffle ticket`.
- The award lines come before the open line. They are stored and attached to the next stocking as
  `last.talismans`.
- The totals are saved to `<profile>/levi_stockings.lua` after each stocking and talisman, outside the
  `ataxia` save, so a reimport or a settings restore does not touch them.

## Duplicates (`stocklog extras`)

The maintainer (2026-12-03) wants the extras highlighted and decides on each trade. So nothing is traded without
two clicks. Since v4.7.585 each extra has `[probe]` and `[trade]`. `[trade]` reads the inventory again (2 s at most,
because an old report stays on the screen after the copy to keep is gone), sends `ARTEFACT <id> TRADEIN` (without CONFIRM the game only names the credits) and shows
`[CONFIRM]`. That one sends `ARTEFACT <id> TRADEIN CONFIRM`, for that item, once, within 60 s. An item that you decide on has
`[keep them all]` and `[one is enough]`. The lines: `kb/raw/live/artefact_tradein_2026-12-03.txt`. How to trade: `kb/raw/help/19.10.13_artefact-tradein.txt` (`ARTEFACT <id> VALUE`, then
`ARTEFACT <id> TRADEIN [CONFIRM]`, two thirds of the price in bound credits; `PROMO TRADEIN` for promo items).
A renamed copy can give its look to the one we keep: `ARTEFACT <copy> DESCRIPTION MERGE INTO <keep>` trades the
copy in for the same credits and costs 25.

- **What we hold:** GMCP `Char.Items.Inv`, then `Char.Items.Contents <id>` for each item with the flag `c`.
  A container answers as a `Char.Items.List` with location `rep<id>` (live, 2026-12-03: 12 of 14 answered, each
  in about 0.05 s). **A closed container does not answer** (PROBE: "It is closed"), so the report names it.
  **Packs do not count** (the maintainer, 2026-12-03): no pack is an extra, and no pack is read, so an artefact inside one is not compared. A top
  hat never answers (HELP: you see only if it is empty), so it is not asked. A newline follows each request, because the game can hold a GMCP
  answer until the next input. After 5 s the report comes with what arrived.
- **Another name** (v4.7.582): a stocking gives the Logosmas version of an artefact, with its own name in our
  hands: `Ironbeard's armband` is an Armband of Celerity, `a halfling's hood` is Anake's Hood, `a shimmering
  multitude of silver Mayan bracelets` is a pair of Mayan Bracelets. The "Originally" column of `ARTEFACT LIST`
  proves it. `itemCatalog.items[id].originalName` has it after `catalog quick`; `D.THEMED` has the four we saw.
  The name in our hands decides first, then the original.
- **Extra:** grouped by artefact power (`D.POWERS`, the game's 74 names in `kb/raw/artefacts/`), through the
  item catalog's EXACT name, never its partial match. Only the SAME power at the SAME level is a copy (the maintainer,
  2026-12-03, v4.7.588): level 1 bracelets are no extra because we hold level 3. The one to keep holds a
  power in the game's list (`misc_scripts/033`), then is worn or wielded, then is the oldest. A holder in
  that list is never an extra, whatever its name. Also an extra: a second copy of a `D.UNIQUE` item (the
  Lasallian lyre, the Explorer's Tome) or of an item marked `extra`. Source of the rule: `docs/artefacts-reference.md`, "Note
  About Stacking".
- **Weapons** (the maintainer, 2026-12-03; `D.WEAPONS`): two of each flail, morningstar, scimitar, stiletto
  and battleaxe; one of each longsword, bastard sword, warhammer, rapier, dagger, daegger, scythe, bow, fang,
  blackjack and lash. Counted for each item NAME, so two different scimitars are never compared. `D.NAMED`
  gives the kind of a weapon whose name does not say it. A staff is for one class, so the player decides.
  Only weapons that the catalog or the stocking totals know: a forged weapon is never reported.
- **You decide:** a duplicate that the catalog or the stocking totals know, and that is not in `D.STACKS`
  (gems, tickets, vials, crowns, sigils, the lanterns and the boxes of parts, which are used up).
- **The levels** come from `itemCatalog.kb`, which since v4.7.582 has the game's own names, powers and prices
  (`kb/raw/help/19.10.*`; test `test_item_catalog_help.lua`).
- **Many copies:** more than five of one item are one row with a count.
- **After a stocking** (3 s after the last one) the scan runs when a stocking gave such an item, and reports
  only those items.
- The marks are in the stocking save (`data.marks`); `stocklog reset` keeps them.

The game text: `kb/raw/events/2026-12-01_fallen-elders-stocking.txt`. What each talisman does:
`kb/items/talismans-fallenelders.md`.
