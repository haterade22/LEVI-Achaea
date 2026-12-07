# Stats panel, choice C: the build plan (2026-12-07)

The maintainer's look chose nothing yet; the PM decided on his standing word ("proceed with your best
recommendations ... so we can get them into the game and review them"): build choice C of
`stats-panel-2026-12-07.png`. Nothing ships to players before his look in Mudlet.

Target file: `src_new/scripts/levi_ataxia/levi/levi_scripts/windows/001_Limb_Counter_Window.lua` (`tarc.write`).
Style module: `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/047_Style.lua`. Manual:
`.claude/projects/gui/style-guide.md`. Tests: `src_new/tests/test_ui_limb_counter.lua`, `test_style_module.lua`.

## 1. The style module and the manual (first)

- Add to 047 (S = ataxiagui.style), as rgb triples, read at draw time like the rest:
  - `S.VITAL = { HP = {200,50,50}, MP = {50,110,230}, WP = {150,80,220}, EP = {215,170,40} }`
  - `S.RAGE = {235,125,55}`, `S.XP = {95,200,235}`
  - `S.PANEL = { head = {38,38,52}, body = {16,16,22}, edge = {70,70,95} }` (the framed tables)
- Add a row to the closed tables of section 12 of the manual: "Vitals" (home `S.VITAL`, `S.RAGE`, `S.XP` in
  047): HP red, MP blue, WP purple, EP gold, Rage orange, XP cyan; each always beside its word; the danger
  of a low value is the percent in DANGER text with the word `LOW` (under 33%), not the bar colour. These
  colours are not used for other meanings. Also say in section 4 ("HUD bar") that our own four vitals use
  the closed table, and the ramp stays for every other HUD bar (the Mob bar keeps the target form).
- Add the framed table to section 4: a head line on `S.PANEL.head` with a 1-column `S.PANEL.edge` strip at
  the left, body rows on `S.PANEL.body` with the same strip, padded to the panel width.
- Run `tools/check_style_guide.py` and `tools/check_colours.py <changed files>`; both must pass.

## 2. The panel (tarc.write)

- Font: `font = "Consolas"` (was Bitstream Vera Sans Mono), size 12 stays.
- Panel width for the padded rows: `local PW = 32`; if `getColumnCount` exists, use
  `math.max(24, math.min(40, getColumnCount("tarc") or 32))`. A padded row never exceeds PW (no wrap).
- Our four vitals: a new `_vitalBarC(word, pct)` (decho): the word (3 columns) in the vital colour +40 per
  channel (capped 255), a space, `BAR_W` cells: filled cells with background = vital colour, the rest
  `S.HUD.empty`; then the percent in white, or in DANGER (`S.TEXT.danger` as rgb, or {255,96,96}) followed
  by ` LOW` when under 33. One blank line after each bar (the gap). Nil pct -> no row, as today.
  `_vitalRow` and `S.hudBar` stay for the Mob bar and every other user.
- Rage and XP: the line stays, the values in `S.RAGE` and `S.XP` (decho), the labels grey.
- A new `Doing:` line right under the target line, only while the basher or the Mnemosyne explorer is on:
  `tarc.doing()` returns (word, rgb, detail) or nil, first match wins:
  1. `ataxiaTemp.mnemOut` with `.stage` (leaving/out/back): `ESCAPE` in DANGER, detail = the stage.
  2. `ataxiaTemp.magiKite` with `.phase`: `KITE` in CAUTION (`#ffb000`), detail = the phase.
  3. the swarm's hit and run cycle (`ataxia.mnemosyne.swarm._hitRun` set): `HIT AND RUN` in CAUTION,
     detail = the swarm state (`S.state`: pulling / funnel / reenter / recovering).
  4. swarm `S.state` == "pulling" or "funnel": `PULL` in CAUTION; "recovering": `RECOVER` in CAUTION.
  5. the basher has a target: `FIGHT` in HERE green (`#33ff33`).
  Verify each variable name at its source before use (`mnemosyne/006:146`, `009:142`, `009:1178`,
  `018_Magi_Kite.lua:634`); every read is nil-safe (the panel draws on every prompt).
- DPS, Taken, Session, Mob Dmg: the `_heading` line becomes a framed head (`_tableHead(title, right)`),
  each row a framed body row (`_tableRow(cells)`), padded to PW. Columns as in the render:
  key/value rows: label 7 left, value 12 right, two spaces, the unit grey. Taken rows: name 16 left in its
  colour, amount 6 right in its colour, percent 5 right grey; the head's right side is
  `<total> / <hits> hits`. Session: `Kills <n>  crits <n>`, `Gold`, `Time <t>  <kph> kills/h`. Keep every
  number and every source as today; no new data, no new timer, no new handler.
- Cost per draw: the same number of lines plus 4 blank lines and padding spaces. Say so in the CHANGELOG.

## 3. Tests first

Rewrite the assertions of `test_ui_limb_counter.lua` that pin the old bar and heading strings to the new
strings, as literals (the exact decho text of one HP row at 100% and one at 20% with LOW; one framed head;
one Taken row). Add a test of `tarc.doing()` for each of the five cases and for nil. Break each new
behaviour back once and see a test fail. Run the full Lua suite: `Passed: N  Failed: 0`.

## 4. The buttons

Check (read only) that `MAP.buildButtons` (`mnemosyne/006_Ripple_Map_Window.lua:100-124`) runs whenever the
ripple map window is built and shown, and that the button bar is inside the window's visible height.
Report what you find; do not change 006 unless a defect is proven, and then say so.

## 5. Not in this branch

No version bump and no release: the PM releases after the maintainer's look. A CHANGELOG entry with the
heading `## 2026-12-07 - vNEXT: the side panel: four coloured vitals, framed tables, a Doing line`.
