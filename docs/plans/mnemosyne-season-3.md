# Mnemosyne Season 3 (2026-12-18)

The maintainer, 2026-12-03: "on the 18th of December Season 3 of the Mnem is coming out so there will be new boons and
boons that change". The game facts and their confidence: `kb/mechanics/mnemosyne-boons.md`, "Seasons".

| Step | What | State |
|---|---|---|
| 1 | The live history file holds only the open climb; closed climbs go to an archive file | Done, v4.7.599 |
| 2 | Each climb records its season; one archive for each season; the wade report scores boons by season | Done, v4.7.599 |
| 3 | A change detector for boons, `mnem season`, marks on the offer screen, `tools/boon_facts.py` | Done, v4.7.599 |
| 3a | The fixes from the review of v4.7.599 (detector a day early, archive guards; `CHANGELOG.md`) | Done, v4.7.602 |
| 3b | Before the day: contemplate every boon, so that the base is the game's Season 2 text | OPEN: on or before 2026-12-16 |
| 4 | On the day: the game's own text, and each hard-coded Season 2 fact of a changed boon | OPEN: needs the live game on or after 2026-12-18 |

How steps 1 to 3 work: `.claude/projects/mnemosyne/06-history.md` ("The archive", "Seasons and the change detector") and
`.claude/projects/mnemosyne/10-wade-log.md`.

## Step 3b: before the day (on or before 2026-12-16)

The detector starts at 2026-12-17 00:00, local time: a day early, because the game can change a boon before our
midnight. From then on, the first text of a boon becomes its base. A boon that only the seed describes has the seed's
text as its base, and 93 seed texts were never contemplated (the maintainer's catalogue, 2026-12-03). A seed text that
differs from the game's Season 2 text would then show as a Season 3 change.

1. Run `mnem boonfill all`, outside a fight (about 0.6 s for each boon). Each contemplate puts the game's text in the catalogue.
2. Run `mnem season unseen`. Before 2026-12-17 it says that the detector starts a day before the next season.

## Step 4: the day

Send only commands that ask the game, and none in a fight, in the tower or while the explorer moves (skill `/ask-the-game`).

1. Before the first climb of the day, run `mnem season`. It says "season 3 (from the date)" from midnight, local time.
   If you climb on 2026-12-18 before the game starts the season, run `mnem season 2` first, and `mnem season auto` after the start.
   That keeps a Season 2 climb out of the Season 3 archive and statistics. `auto` does not move the open climb: a climb
   that started in Season 2 stays in it, and the next climb takes the date's season. If you forget `auto`, each climb
   start says that the climb is in Season 2 by hand. `mnem season 2` does not stop the detector: it compares from
   2026-12-17 in any case.
   If the game starts Season 3 before your midnight (on 2026-12-17, local time, or earlier), run `mnem season 3` at
   the start; the setting ends by itself at the first climb on 2026-12-18, and until then each climb start says that
   the climb is in Season 3 by hand. Before 2026-12-17 it also starts the detector, which otherwise starts on 2026-12-17. Until the climb's season comes, an unknown boon is not
   NEW: one line says "is a boon we do not know", and the boon is NEW at its first sighting in the season.
2. Ask the game about the season: `HELP MNEMOSYNE`, and each topic that its index names for seasons and boons.
   File each answer verbatim in `kb/raw/live/` (for example `mnemosyne_season3_help_2026-12-18.txt`).
   If the game gives a different start date, correct `SEASON_STARTS` (a file local) in `mnemosyne/007_History.lua`, and release it.
3. Contemplate every known boon once: `mnem boonfill all`, outside a fight (about 0.6 s for each boon). Each contemplate is a whole record, so the detector
   compares the text, rarity, maximum echoes, recipe and conflicts, and removes a conflict that the game removed.
   `mnem season unseen` lists the boons that no screen or contemplate showed yet in Season 3.
4. Run `python -B tools/boon_facts.py --changed --profile "<Mudlet profile folder>"`. For each boon it prints what changed,
   its seed line, and each code line that names it. Then, for each boon:
   - the seed entry in `mnemosyne/010_Boon_Seed.lua` (text, rarity, maximum echoes, recipe, conflicts): a new install starts with it;
   - the combo recipes (`M.BOON_COMBO_RECIPES`, 010) and `mnemosyne/015_Boon_Combos.lua`;
   - the advisor (`mnemosyne/014`): weights, class weights and notes;
   - each other code line in the list (immunities, swarm tactics, lock breakers, affliction gains);
   - each `kb/` and `.claude/` page that names it (`git grep -n "<boon>" -- kb .claude`).
   - a combo boon (`M.BOON_COMBO_RECIPES`, or a catalogue record with `unlocksFrom`): does its contemplate still show
     "Unlocked By"? The client does not remove a recipe that the game dropped (a whole contemplate removes only a
     conflict), and whether the game ever drops one is not known (review of v4.7.602).
   A common word (Restoration, Grace) gives noise in the list. Read each hit before you change it.
5. A NEW boon: add it to the seed and to the advisor weights; a combo boon also gets its recipe.
6. Replace the "Seasons" list in `kb/mechanics/mnemosyne-boons.md` with the game's facts and their sources.
7. Release the changes as one version, with a `CHANGELOG.md` entry that names each boon.

The wade report (`tools/wade_report.py`) shows boon statistics of the current season only, from 20 finished wades
(`MIN_SEASON_WADES` in `tools/wade_stats.py`). Until then it says how many Season 3 wades it has.

## Season 4 and later

Add the start to `SEASON_STARTS` (a file local in 007) when it is known. The detector, the archive and the report need no other change.
A season set by hand moves the detector only up to the highest season in that list, so a season that starts before
the release that adds it needs that release first: `mnem season 4` without it puts the climbs in Season 4, but the
detector stays in Season 3.
