# Stocking tracker (`ataxiaStockings`)

A running total of what the Fallen Elders stockings give, and of the talisman pieces awarded when one
opens. Added in v4.7.551 at the maintainer's request (2026-12-01).

`levi sceptre` is here too: the gems for the Sceptre of Environments come from the same stockings.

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

## Sceptre gems (`levi sceptre`, v4.7.593)

The maintainer, 2026-12-03, with 249 gems: "That is a lot of gems to put in one by one, I would like to
automate this". The rules of the game: `kb/items/environment-sceptre.md`.

| Command | What it does |
|---|---|
| `levi sceptre` | Asks the game and shows a table: in the sceptre, held, what goes in, what is spare. Clicks for the next two. Nothing goes in |
| `levi sceptre insert` | Puts each gem into its own environment, up to six |
| `levi sceptre fill` | The same. Then spare gems of other environments lose their attunement and fill what is short |
| `levi sceptre stop` | Stops |

| Part | File |
|---|---|
| All logic | `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/046_Sceptre_Gems.lua` |
| The rows and the end of `SCEPTRE INFO` | `src_new/triggers/levi_ataxia/for_levi/leviticus/808_Sceptre_Info.lua` |
| The insert line | `.../leviticus/809_Sceptre_Gem_Inserted.lua` |
| Alias | `src_new/aliases/levi_ataxia/for_levi/levi_062424/205_Sceptre_Gems.lua` |
| Tests | `src_new/tests/test_sceptre_gems.lua` |

- **No memory.** Each command makes its plan from two fresh answers: `SCEPTRE INFO` (it must end with its row
  of dashes, or nothing is planned) and GMCP `Char.Items.Inv`. So a run that stopped goes on with the same command.
- **An insert cannot be undone.** Never more than six for one environment, because a seventh gives nothing
  and is worth 2 bound credits. A spare gem goes only where it reaches the next power.
- **One gem at a time**, by its number, on the `free` queue. The game's insert line sends the next one. No
  line in 6 s: once more, then it stops and names the gem. A gem put in by hand in between is not counted.
- **An unattuned gem must show in the inventory** before it goes in. The answer to `SCEPTRE UNATTUNE` was never
  seen, and an attuned gem would go into its own, full environment. Two tries, then it stops.
- **It costs balance** (2 s for each gem, OURS), so it does not start and does not go on while the explorer
  sweeps, while the basher is on with a denizen here, or below 90% health.
- At the end it asks the game for the new list: that is the proof.
- **Live, 2026-12-03:** `levi sceptre insert` put 145 of 145 gems in, in 289 s, with no retry (`kb/raw/live/sceptre_insert_run_2026-12-03.txt`).
  `levi sceptre fill` put the last 7 in (Storm 2, Trees 2, Vessel 2, Tundra 1): all 37 environments are full, and 97 gems
  stay, none of them unattuned (`kb/raw/live/sceptre_after_fill_2026-12-04.txt`). Mudlet started again before we read
  that run's rows, so the answer to `SCEPTRE UNATTUNE` is still not captured; the code does not need it.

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
  item catalog's EXACT name, never its partial match. The SAME power at the SAME level is a copy. **This REPLACES the
  v4.7.588 rule** ("only the same level is a copy": the maintainer, 2026-12-03, "I dont want to trade in level 3 health
  bracelets for a level 1 bracelet"). His decision of 2026-12-07, chosen answer "Lower level = extra, all": on every
  artefact line a lower level next to a higher one is an extra, the Mayan bracelets and a second Pixie's Boots
  included. **A LOWER level is an extra when we hold a HIGHER level of the same line** (the maintainer,
  2026-12-07: "our lupine is already level 3 bow and ranger is level 1"; "We have a level 2 staff of illusion so this
  is extra"); the higher level is never named. The row says why (`row.why`): "an elegantly appointed ranger's bow:
  level 1 of the bow line; you hold a Lupine bow (level 3), which is better". The level of a power item comes from the
  game's power list (`misc_scripts/033`), else the catalog's `tier`; a power with no tier is level 1. An
  upgraded artefact keeps its name, so a copy that has the holder's name, while the holder's game level differs from
  the catalog's tier, has an UNKNOWN level: it is never named, and with a higher level held the row goes under "you
  decide" with "level not known (PROBE it)". Ladder rows get a keep-them-all mark on the rung's name. The one to keep holds a
  power in the game's list (`misc_scripts/033`), then is worn or wielded, then is the oldest. A holder in
  that list is never an extra, whatever its name. Also an extra: a second copy of a `D.UNIQUE` item (the
  Lasallian lyre, the Explorer's Tome) or of an item marked `extra`. Source of the rule: `docs/artefacts-reference.md`, "Note
  About Stacking".
- **Ladders by name** (`D.LINES`, `ataxiaDuplicates_tier`, vNEXT): lines the game's HELP states, matched as whole
  words in the lower-case name, so decorated names count: bow (ranger's 7%, Velocity 14%, Lupine 22%:
  `kb/raw/help/19.10.2_offensive-artefacts.txt:68-78`), quiver (dragonskin, Atlantian, moon-bright, :80-90), wings
  (eagle's, atavian, :240-245). Not included: stilettos and javelins (:92-110; paired throwing weapons, a mix may be
  wanted). Pendants, sticks, staves and collars share a power, so the power rule above covers them.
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
