---
topic: talismans-fallenelders
confidence: mixed (tagged per claim)
sources:
  - kb/raw/talismans/fallenelders_talisman_info_2026-12-01.txt
  - kb/raw/events/2026-12-01_fallen-elders-stocking.txt
  - kb/raw/live/gowade_session_2026-12-02.txt
code:
  - src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/035_Stockings.lua
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/019_Go_Wade.lua
last_verified: 2026-12-02
---

# The Fallen Elders talisman set

Eleven talismans, one for each Fallen Elder. Pieces come from Fallen Elders stockings
(`OPEN STOCKING<id> FALLENELDERS`) and from trades; a stocking prints one award line per piece
before its open line. A completed talisman is an item with a passive effect or a command. Five
affect bashing or PvP: the coin, the horn, the diamond, the spool and the map.

The cost of each talisman, its game lines and when our systems use it (built or proposed) are in
[cards.json](cards.json) (page [cards.md](cards.md)), one record per talisman by keyword. This page keeps the set,
its pieces and the TALISMAN INFO text. The piece column below has no raw source; conflict #94.

## Facts

All effects, values and cooldowns are the game's `TALISMAN INFO` text: **CONFIRMED (game text)**,
`kb/raw/talismans/fallenelders_talisman_info_2026-12-01.txt`. No use line (the success, refusal or
cooldown message of any command) is captured yet, except the coin's refusal and its heads ("For our code", below):
each other one is **UNCAPTURED** until a use is pasted.

| Talisman | INFO name | Value | Command | Effect | Cooldown | Ours (2026-12-01) |
|---|---|---|---|---|---|---|
| smoke-filled hourglass | AEON | 50 cr | `MEMORY ...` | MEMORY commands anywhere, not only at Uphimmin's Crown | -- | **yes** |
| spool of living mana | AEYR | 400 cr | passive | our critical hits on denizens restore 2% mana | -- | pieces: essence, winding |
| black diamond | AGATHEIS | 75 cr | `CRACK` (10 uses, consumed) | summons a random elemental; killing it gives 100 renown and much more experience | not stated | **yes** |
| coral gauntlet | CASPIAN | 200 cr | `BUY PASSAGE` as normal | ferry journeys complete at once | 15 min | pieces: plates, straps |
| set of silver scales | DAEDALUS | 500 cr | `BALANCE` | endurance and willpower both set to their average | 24 h | no pieces |
| crumpled map | KHALAS | 1200 cr | `UNFURL` | makes a universe map in the room, with the universe limits, plus an exit to Tomacula | 1 h | **yes** |
| Lupine hunting horn | LUPUS | 1000 cr | `BLOW HORN AT <type>` | a group we LEAD does 5% more damage to that denizen type for 30 min; a denizen of that type must be in the room; it counts for us only while we lead | 1 h | **yes** |
| ceremonial blade of the Magistrar | MATSUHAMA | 250 cr | passive | a blood spatter for one Achaean month where we win single combat | -- | pieces: hilt, pommel |
| gavel of the First Judge | MIRAMAR | 350 cr | `POINT` at a player | shows every adventurer who has declared that player an enemy | not stated | piece: sounding block |
| faceless coin | RACLAWICE | 1600 cr | `FLIP` | needs a "location suitable for gossip" (a tavern or similar). Heads: +10% experience for 1 h. Tails: +2% critical hit chance for 1 h. 2% chance of both. Stacks with similar bonuses | 24 h | **yes** |
| desiccated willow branch | THOTH | 800 cr | passive | a player we slay is soul-muted (like telepathy isolation) until they return to life | 5 min between procs | pieces: bark, silence, wood |

- The item names differ from the INFO text: our list shows "a horn of the Hunt" for LUPUS (INFO: "A
  Lupine hunting horn"). The maintainer's held list says `falleneld <name>` for each talisman.
  **CONFIRMED (game text)**, the held list in the raw file.
- **Pieces per talisman: UNCAPTURED.** The award lines name a part ("the core for a black diamond").
  The black diamond had four parts (core, darkness, facet, setting) and is now complete, so it needs at
  most four. **INFERRED.**

## For our code

- **The map is a universe.** Our mapper's universe tarot route sends `fling universe at ground`, waits
  4 s and then sends `touch <place>` (`src_new/scripts/mudlet-mapper/mudlet_mapper/wings_and_other_fast_travel/002_Achaea.lua`).
  The INFO text says the map has "identical limitations" to other universe methods. So an escape with
  it takes at least the UNFURL plus a TOUCH, and probably the same wait. **INFERRED**: a capture of
  UNFURL and TOUCH must give the real lines and timing before any PvP escape uses it.
- **The coin needs a gossip location.** The refusal is captured: "There is nobody here whose fortunes are
  worth the gamble. Seek out somewhere gossip flows freely before flipping a faceless coin."
  (`kb/raw/live/gowade_session_2026-12-02.txt`). Three places in and next to the Ace of Spades Casino in New
  Thera gave it. **The bar of the Brass Lantern Inn (room 30417) accepts the coin: CONFIRMED (live)**, 2026-12-02.
  A Mnemosyne room is probably not one: **UNCONFIRMED**.
- **Heads, captured** (`kb/raw/live/coin_flip_2026-12-02.txt`), 2.0 s of balance: "You flip a faceless coin high into the
  air, its blank faces winking as it spins and lands showing the Crown of Yggdrasil." Then: "A sense of destiny settles
  upon you: your deeds will teach you more than they otherwise might." DEF shows the time that is left
  (`kb/mechanics/mnemosyne-entry.md`). The lines of tails and the edge are **UNCAPTURED**.
- **The cooldown, captured** (`kb/raw/live/gowade_refusals_2026-12-04.txt`): "Fate will not be tempted twice so soon, and a
  faceless coin lies inert in your palm." It came three times in the bar of the Brass Lantern Inn, 18.6 h after our last
  flip (2026-12-03 14:52:22 by our clock), with no "Balance used" row. So the cooldown is longer than 18.6 h, which fits
  24 h. The line names no time left. **CONFIRMED (live)**, 2026-12-04.
- **`gowade` flips the coin** on the way to a wade (the maintainer, 2026-12-02): it tries taverns in order,
  reads the side from the flip line (also of a flip by hand), and keeps that line in `<profile>/levi_gowade.lua`.
- **The horn needs a group that we lead,** and a denizen of the named type in the room. The valid type
  names (`UNDEAD` is the example) are **UNCAPTURED**.
- **The diamond summons a denizen into our room.** It is a fight that we start. **UNCAPTURED**: whether
  CRACK costs balance or equilibrium, and how long a summon takes.

- **Our rules (2026-12-07, `basher/019`, `bash cards`).** The diamond is cracked in a clear room of an area hunt and the basher
  takes the first new denizen; the horn is blown while we lead (a player who began to follow us is in our room); the map is
  only `lvmap <place>` plus a `MAP READY` echo when softlocked. Each runs without a captured use line, so a try ends on our
  balance or equilibrium falling, or on a bound: `.claude/projects/basher/README.md`, "Card and talisman rules". The lines to
  capture: `docs/live-checks.md` rows 18-20.

## Conflicts

None yet.
