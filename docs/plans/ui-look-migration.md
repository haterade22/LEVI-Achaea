# The LEVI look for every system: the migration

**Goal.** Every window, echo line, status screen and highlight follows the style manual
`.claude/projects/gui/style-guide.md` (the maintainer, 2026-12-04: "do this for the UI and all systems involved
not just wading"). The manual says what the look IS; this plan says what is done. Each stage is one release.

**Source of the inventory.** Three surveys of 2026-12-04 (the live windows, the echo text of every system, the
highlight colours of the triggers) and the live profile through Mudlet (v4.7.610: six windows, their places and
sizes). Their findings are in the manual, sections 7 and 11.

**The visual page.** A Design System artifact of the user shows each target look next to today's (the memory
note `ui-style.md` has the link). When a stage changes the look, update that page too.

## Stages

| # | Stage | Files (about) | Tier | State |
|---|---|---|---|---|
| 1 | **The style module.** One unsaved table (`ataxiagui.style`) with the roles, the chrome strings, the tab and HUD helpers, ONE echo helper `leviEcho(tag, text)` with the prefix of section 5, and the status screen helpers (`rule`, `section`, `row`, `stateWord`). `ataxiaEcho` calls `leviEcho` with no tag. The gate learns the module, so a window that uses it is checked. | 1 new script, `_groups.yaml`, the gate | Sonnet, with an Opus review of the API | done, v4.7.615 |
| 2 | **The six live windows.** Chrome and titles on Chat, Map, Bash Log, Limb Counter; Chat tabs (open, unread, the Why tab); the Bash Log tag families; the Limb Counter HUD (bars, sections, certainty, values `white`); the Bonuses colours. Each file joins the follows list. | `012_buildChat.lua`, `001_showChat.lua`, `002_buildMap.lua`, `001_WildernessCoords.lua`, `001_buildBashWindow.lua`, `bashConsoleEcho`, the balance and sip triggers, `001_Limb_Counter_Window.lua`, `011_Bonuses.lua`, `012_Bonuses_Window.lua`, `034_Decision_Log.lua` | Sonnet | done, v4.7.617 |
| 3 | **One prefix.** About 30 echo helpers route through `leviEcho` with their tag (section 5): `M.echo`, `ataxiaBasher_dsAlert`, the probe echo, `ataxia_raidEcho`, the purple family, the `light_cyan` family, `bard.echo`, `psion.echo`, `magi.offense.echo`, both Shaman helpers, `tekura.dispatch.echo`, `snipe.echo`, `totemChecker.echo`, `Algedonic.Echo`, `lb.echo`, `pariah.echo`, `ldm.echo`, the updater, and the raw `[TAG]` lines of the class files | about 60 files | Haiku for the helpers, Sonnet for the raw `[TAG]` lines | not started |
| 4 | **Status screens.** One layout (section 5): `levi setup` and its status, `mnem status`, `mnem goals`, history, the boon advisor, the explorer status, `curingsets`, the bash curing profile, the prio list, the NDB card and settings, `shbs`, the mob damage report, the gear audit table, the item catalog, the armour plan, the vial summary, `stocklog`, the sceptre and duplicate screens, the Serpent and Tekura boxes, the Blademaster state line | about 30 files | Sonnet | not started |
| 5 | **Highlights.** 281 trigger files to the eight families of section 6, by a mapping table per folder (decided first, then applied) | 281 files | Sonnet for the mapping, Haiku to apply | not started |
| 6 | **Closed tables.** One rarity table, one damage-type table, the Why tab without `orange` (section 12) | `007_History.lua`, `011_Bonuses.lua`, `001_Limb_Counter_Window.lua`, `034_Decision_Log.lua` | Sonnet | not started |

**Order.** Stage 1 first: every later stage uses its helpers, and the gate then holds each file that is done.
Stages 2 to 6 can follow in any order; stage 2 is the one the player sees most.

**Three faults found by the survey** (manual, section 11): all three fixed in stage 2 (v4.7.617): the Why tab in
the live chat, `levibars` that could not build a bar, and the four `ansi*` colour names of the Wilderness console.

**Stage 2 also did two parts of stage 6**: the one damage-type table (`S.DAMAGE`, read by the boon window and the
Limb Counter) and the Why tab's basher in `tan`. Stage 6 keeps the one rarity table.

## Rules for each stage

- Read the manual first; a colour that is not in it gets a row there first.
- A UI change is not seen until it is seen in Mudlet: say so, and ask the maintainer for a screenshot of a
  large change (manual, section 8).
- A window that is done joins the follows list (manual, section 8), and `tools/check_style_guide.py` passes.
- Run `tools/check_colours.py <changed files>`: no name of the orange family.
- Every echo string stays pure ASCII.
- A player command that changes also changes its tutorial lesson (`tools/tutorial_pages.py`).
