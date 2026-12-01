# Stocking tracker (`ataxiaStockings`)

A running total of what the Fallen Elders stockings give, and of the talisman pieces awarded when one
opens. Added in v4.7.551 at the maintainer's request (2026-12-01).

## Use

- Open a stocking with `OPEN STOCKING<id> FALLENELDERS`. A plain `OPEN STOCKING` asks for the owner
  (logosmas or fallenelders) and opens nothing.
- `stocklog` shows the totals and the number of stockings opened.
- `stocklog last` shows what the last stocking gave, with its talisman pieces.
- `stocklog reset` clears the totals.
- The alias is not `stockings`: `STOCKINGS` is a game command (v4.7.552 renamed it).

## How it works

| Part | File |
|---|---|
| Parser, totals, save, display | `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/035_Stockings.lua` |
| Open line (first row) | `src_new/triggers/levi_ataxia/for_levi/leviticus/806_Stocking_Opened.lua` |
| Talisman award line | `src_new/triggers/levi_ataxia/for_levi/leviticus/807_Stocking_Talisman_Award.lua` |
| `stocklog` alias | `src_new/aliases/levi_ataxia/for_levi/levi_062424/204_Stocklog.lua` |
| Test | `src_new/tests/test_stockings.lua` |

- The open line is several hundred columns. The server wraps it at 119-124, so trigger 806 matches only
  `You open a(n) ... stocking and find`. `ataxiaStockings_more` reads each next row with
  `tempLineTrigger` until a row ends with `inside!`, at most 20 rows. A line it cannot read is reported,
  never counted.
- Items split at commas (and at the one ` and ` of a two-item list). A count above one drops a final `s`,
  so `25 raffle tickets` and `a raffle ticket` add to one row, `raffle ticket`.
- The award lines come before the open line. They are stored and attached to the next stocking as
  `last.talismans`.
- The totals are saved to `<profile>/levi_stockings.lua` after each stocking and talisman, outside the
  `ataxia` save, so a reimport or a settings restore does not touch them.

The game text: `kb/raw/events/2026-12-01_fallen-elders-stocking.txt`. What each talisman does:
`kb/items/talismans-fallenelders.md`.
