---
topic: caravans
confidence: mixed (tagged per claim)
sources:
  - kb/raw/live/2026-12-07_caravan_army_line.txt
  - kb/raw/logs/2026-11-03_shikudo-group-alias.txt
  - kb/raw/logs/2026-11-03_shikudo-group-alias-2.txt
code:
  - src_new/triggers/levi_ataxia/for_levi/leviticus/misc_alerts/010_Caravan.lua
last_verified: 2026-12-07
---

# Caravans

Caravans are a new game system. A city or a house sends a caravan of resources along a road, and players escort
it or attack it. So a caravan announcement means PvP (the maintainer, 2026-12-07). HELP for the system is not
captured yet: ask the game (`HELP CARAVANS`) when Mudlet is open and no wade runs.

## Lines

- **Departure** [CAPTURED, 2 lines]: `(Army): A caravan bearing 33 rawbone, 48 obsidian, 54 silverore, and 7 goldore
  has departed from the Barony of Dun Valley, awaiting escort at A small winding path.` The prefix is the
  channel of our organisation; `(Army)` is the maintainer's.
- **Border crossing** [CAPTURED, 1 line]: `(Army): Our caravan from the Halls of Blackrock has crossed into the
  Northern Vashnar Mountains!`
- **Preparation** [CAPTURED, 1 line]: `The industrious bustle of workers in Tir Murann echoes across Sapience as
  they prepare a caravan.` It names another city: the line tells all players that a caravan comes soon.
- **In the room** [CAPTURED]: `The rumble of burdened caravan wheels carries across the area.` opens the room
  text, and `A large cart rests here, stacked high with assorted containers secured with thick rope.` is the
  caravan in the room. `<name> begins to push the caravan south.` and `The caravan rumbles off to the south.`
  are its moves. We do not act on these lines.
- Not captured: how a caravan ends (it arrives, or it is raided).

## Our code

`misc_alerts/010_Caravan.lua` (v4.7.621) highlights the departure, crossing and preparation lines in the ALERT
family (`magenta`, bold; `.claude/projects/gui/style-guide.md`, section 6). A departure and a preparation also
print the red banner (`ataxia_boxEcho`) and one `[caravan]` echo with the place. Test: `test_caravan_alert.lua`.
