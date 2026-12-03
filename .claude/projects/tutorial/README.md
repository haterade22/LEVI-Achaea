# The tutorial (`atut`), and what belongs to whom (v4.7.568)

The maintainer, 2026-12-03: "There are quite a few people who also use this system from out github. [...] We should
incorporate a walk through tutorial of all of the main features and key aliases during PvE, PvP and Utility. Pick one
class [...] Spend a lot of time in the PvE autobasher setup and controls and the wading. Then spend a lot of time going
over PvP group combat and single combat for one class that is confirmed flushed out enough to show." And: "players can
opt into the tutorial when they install or on a timer every 20 to 30 days, because we do update quite often."

The class is the **Magi**: its PvE rounds, tower rules, duel routes and group round are the most complete ones, and real
group logs stand behind them (`.claude/classes/magi.md`). Serpent is the other candidate; its keys are the same ones.

## The parts

| Part | What it is |
|---|---|
| `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/037_Tutorial.lua` | The engine (`ataxiaTutorial`): pages, progress, the offer, the command |
| `039_Tutorial_Start` to `044_Tutorial_Tools` in the same folder | The lessons, as data. One file is one chapter: `setup`, `hunt`, `wade`, `duel`, `group`, `tools` |
| `src_new/aliases/levi_ataxia/for_levi/levi_062424/toggles_settings_etc/022_Tutorial.lua` | The alias: `atut` or `ataxia tutorial`. `ataxia setup tutorial` leads there too |
| `tools/tutorial_pages.py` | The gate (`--check`, CI step `tutorial`) and the generator of `docs/tutorial.md` |
| `docs/tutorial.md` | The same lessons as a page for GitHub. **Generated: edit the lesson, then run the tool** |
| `038_Own_Items.lua` in the same folder | "Whose item is this?": see the last section |
| `src_new/tests/test_tutorial.lua`, `test_other_players.lua`, `tools/test_tutorial_pages.py` | The tests |

## Commands

| Command | What it does |
|---|---|
| `atut` | The menu: each chapter with its lessons, read / unread / `!` changed, and where you are |
| `atut start` (`continue`) | The first lesson that is not read |
| `atut next`, `atut back`, `atut again` | Move |
| `atut <chapter> [n]` | One lesson, for example `atut wade 5` |
| `atut sheet [chapter]` | Only the commands |
| `atut later`, `atut never`, `atut remind <20-30\|on\|off>` | The reminder |

**Nothing in the tutorial sends a command to the game.** A click on a command writes it on the command line
(`clearCmdLine`, `appendCmdLine`), and the player presses Enter. `test_tutorial.lua` clicks every link of every lesson and
counts the sends.

## The offer

Three rows, at login or after the settings load, 12 s after the event (the login burst and the version check come first).

- **Once** to a player who was never asked, and once more 30 s after `atinstall` (the install; a player who said "never"
  is not asked).
- Then **every 20 to 30 days** (`s.every`, default 25), and only while a lesson is unread or changed. A player who read
  everything hears nothing until a lesson changes.
- Never while the basher is on, in the tower, or within 60 s of an attack by a player: the timer looks again after 5 minutes.

**"Changed" is a fingerprint** of the commands that a lesson teaches (`ataxiaTutorial.fingerprint`). A corrected sentence
does not make a lesson new. A new, removed or renamed command does. Nobody must remember to raise a number.

**State** is `ataxia.tutorial = { seen = { [lesson id] = fingerprint }, at, offered, every, off }`. It is data only, and it
is not under `ataxia.settings`, because `atinstall` (a step of the tutorial itself) replaces that table.

## How to write a lesson

The form is in `037_Tutorial.lua` above `addChapter`. In the text, `{bash on}` is a command of this package, `{!boon claim}`
is a command of the game, and `{F3}` is a key. A placeholder is `<n>`; it prints as `[n]`, in the game and on the page,
because `cecho` reads `<...>` as a colour. So there is no mark for "can be left out": say it in the text of the row.

The gate fails when a lesson or the setup wizard names a command that no **active** alias takes (an alias with no script and
no command does not count: `ashow prios` is one), a word that the dispatcher
of `mnem`, `ataxia setup`, `slc` and the like does not know, or a key that no active script is on. It fails on a lesson that
is longer than one screen (44 rows) and on an old `docs/tutorial.md`. **It cannot say that a command does what the lesson
says.** So read the code of each command that you teach, with the eyes of a player who is not Leviticus: no wings, no
bracers, no city, no tracker token, an empty target list, no mapper. That reading found every fault in the next section.

**Then let somebody who did not write it check each sentence against the code.** On 2026-12-03 the gate was green and two
fresh readers still found about thirty wrong statements in the 51 lessons: `ataxiadmg` "what each denizen hit you for" (it
is the damage that we deal), a check that is always done, a health call in a form that no trigger reads, "a class without a
route says so" (only `why` does). A [done] mark must be false on a fresh profile, or it says nothing.

A release that adds or renames a command a player types also changes the lesson about it. The `!` in the menu then tells
each player where to look.

## What belongs to the maintainer, and what everybody gets

The package was written on one character. Until v4.7.568 some of that character's things were constants in the code, and for another
player each was a refused command or a walk to a foreign city. `038_Own_Items.lua` now answers each question. The order is
always: what the player has set, then (for Leviticus only) the constant from before, then a word that fits everybody.

| Question | Set with | Nobody set it |
|---|---|---|
| `ataxia_magiHands()`: staff, shield. Also the start of a hunt and the mage tower (trigger 506) | `ataxia setup weapons set staff\|shield <id>`; `none` leaves that hand alone | the words `staff`, `shield` |
| `ataxia_scythe()`: the Depthswalker's scythe | `dwscythe <id>`, or the weapon slot `scythe` | the word `scythe` |
| `ataxia_bluntWeapons(kind)`: the Dual Blunt Runewarden's round, and what trigger 213 puts back in the hands | the weapon slots `mstar1`, `mstar2`, `flail1`, `flail2` | the words `morningstar`, `flail` |
| `ataxia_goldPack()` | `ataxia setup basher goldpack <id>` | `pack` |
| `ataxia_goldGrab()`, `ataxia_goldCommand()`: gold outside a round | `aconfig goldgrab <commands>`. The text that every new profile gets there counts as "not set" | `get gold`, then into `ataxia_goldPack()` |
| `ataxia_homeCity()`: the flee from a player, the "citizen here" rule | the game (`gmcp.Char.Status.city`) | none: stay, and say so |
| `ataxia_wings()`: `sd`, the group danger box | the mapper (`mconfig duanathar on`, `mconfig duanatharan on`) | `sd` says `duanathar`; the box says LEAVE THE ROOM |
| `ataxia_bracers("frost"\|"flame")`: the swarm's icewall | the artefact list (`aconfig artefact scan`) | no wall |

**For Leviticus the two Magi items come before the weapon slots**, because the weapon scan puts the staff with the most damage
in the slot `staff`, and the maintainer's rule is to hold those two always. And for everybody else Leviticus's two ids in
`magi.staff` / `magi.shield` mean "not set": the version before wrote them, and they stay in memory over a SYSUPDATE.

**Without the mapper package** `ataxia_mapperStub()` gives the two things of `mmp` that the basher uses in each step
(`mmp.pause`, `mmp.speedWalkCounter`), when the settings are loaded and at login. Before, F3 stopped with a Lua error. It
does nothing when a mapper is there (`mmp.startup`).

**Do not write an item ID or a city into a new script. Add a question here.** In a test, every profile is a stranger: a test
file that needs the maintainer's items sets `ataxia_isMaintainer = function() return true end`, and `test_runner.lua` loads
038 again before the next file.

Two things that a player can lack are settings of the swarm (`mnem swarm leap off`, `mnem swarm fly off`), because nothing in
the code can see them: `.claude/projects/mnemosyne/05-commands.md`.

**The Infernal and the old Shikudo scripts (v4.7.573).** `ataxia_bluntWield(left, right, sp)` gives the two wields of a Dual Blunt round
(`levi_scripts/dwb/001`, the aliases in `dual_blunt/`), and `ataxia_twoHandWield("bastard"|"warhammer", wipe)` the one of the two-handed Infernal
(`levi_scripts/025`), `ataxia_ownWeapon("longsword")` the one of the alias `gm`: the weapon slot, then Leviticus's, then the word. `shikudo/004`, `005` and `008` ask `shikudo.staffRef()`, as the route keys do.
In 10,000 random rounds the old and the new scripts sent the same bytes for Leviticus. **Nothing in the package calls these rounds:** no alias or key
names `idwb_*`, `infernaltwohand` or `levishikudoneedle`; `levishikudodispatch` is replaced by 006; `shikudo/008` and the alias folder `Dual Blunt` are off, and those
aliases join their commands with `|` and need two names (`hellf`, `infdwblogic`) that nothing defines. They can still be called from a player's own alias.

**Known leftovers, all in things that a player types or that nothing calls:** the aliases `levi_062424/081_Icewall`, `083_Firelash`, `094_Reflections` and `095_Portal`
(the maintainer's bracers and wands), and `depthswalker/001_Attack.lua` (the route keys use 015).

## Not seen live

No part of this has run in a live game yet: not the click on a command, not the offer at a login, not a hunt on another
character. What is tested is the code under the mock client.
