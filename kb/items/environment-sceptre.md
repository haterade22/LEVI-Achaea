---
topic: environment-sceptre
confidence: mixed (tagged per claim)
sources:
  - kb/raw/help/19.25.6_environment-sceptre.txt
  - kb/raw/live/sceptre_gems_2026-12-03.txt
  - kb/raw/live/sceptre_insert_run_2026-12-03.txt
code:
  - src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/046_Sceptre_Gems.lua
last_verified: 2026-12-03
---

# The Sceptre of Environments

A "lavishly bejewelled sceptre" that takes gems, each for one of 37 environments (Beach, Magma Caves, Urban
and so on). It has no command of its own: a power works while its owner stands in that environment. The
gems come from stockings.

## Facts

**CONFIRMED (HELP 19.25.6)** unless a row says something else.

| Subject | Fact |
|---|---|
| Level 1 | 1 gem, which must be attuned to that environment: +5% experience there |
| Level 2 | 3 gems in total: +1% critical hit chance there |
| Level 3 | 6 gems in total: +5% damage to denizens and 5% resistance to their damage there. The last power: more gems give nothing |
| `SCEPTRE FORM <gem>` | Makes the sceptre from the first attuned gem. Use the gem's number: plain `gem` took our gem of cloaking ("You cannot form a sceptre from a gem of cloaking!", OURS) |
| `SCEPTRE INSERT <gem> [env]` | Puts a gem in. It cannot be undone. An attuned gem goes to its own environment; an unattuned one needs the environment in the command |
| `SCEPTRE UNATTUNE <gem>` | Takes the attunement away. After the first gem, an environment also takes unattuned ones |
| `SCEPTRE INFO` | A table: environment, level, progress to the next level. `1  1/2` = 2 gems in, `2  2/3` = 5 in, `3  n/a` = full |
| Cost of an insert | **2.0 s of balance** (OURS, 146 of 146 readings: "Balance used: 2.0s."). It ran while equilibrium was not back |
| The insert line | "You insert a scintillating gem of the River into the sceptre, it snapping into place with a satisfying click." (OURS) |
| The line of a new power | "A lavishly bejewelled sceptre grows warm in your hands as it blazes with light.", right after the insert line of the third and the sixth gem (OURS: 59 times in 145 inserts, and 59 powers were reached) |
| Trade | A gem is worth 2 bound credits. The sceptre itself cannot be traded in |

**Not known:** the answer to `SCEPTRE UNATTUNE`, its cost, the name of an unattuned gem, and whether
`SCEPTRE INFO` lists an environment with no gem. Ours had at least one in each of the 37. The first
`levi sceptre fill` (2026-12-03 or 04) saw the answer, but Mudlet started again before we read its rows.

**Known from that run (OURS):** a gem of another environment, after `SCEPTRE UNATTUNE`, goes into an
environment that is short. Seven did: Storm, Trees, Vessel and Tundra became full, and no unattuned gem stayed
in the inventory (`kb/raw/live/sceptre_after_fill_2026-12-04.txt`).

## Ours, 2026-12-03

Before (17:22 to 17:28):

Five environments were full (Catacombs, Constructed underground, Forest, Freshwater, Urban), Path was at
level 2, and the other 31 at level 1. We held 249 gems. 145 of them fit into their own environments. Then 7
are missing: Storm 2, Trees 2, Vessel 2 and Tundra 1. Seven spare gems can fill them, and 97 stay over,
worth 194 bound credits.

After `levi sceptre insert` (18:00): 33 environments are full. Storm, Trees and Vessel have 4 gems and Tundra has 5.
We hold 104 gems, all of them spare.

After `levi sceptre fill` (2026-12-04, 09:21 to 09:23): all 37 environments are full (`3  n/a`), and we
hold 97 gems: 104 - 7. All of them are spare, worth 194 bound credits. A second `levi sceptre fill` sends
nothing ("Sceptre: no gem to insert."): `kb/raw/live/sceptre_after_fill_2026-12-04.txt`.

## For our code

`levi sceptre` (v4.7.593) shows that plan and puts the gems in: `.claude/projects/stockings/README.md`,
"Sceptre gems".
