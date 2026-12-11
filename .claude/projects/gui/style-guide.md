# The LEVI look: the UI style manual

> "One of the most important things about our system is the concept/style/color scheme and UI. I would love
> for you to come up with those for our system so that it is a SOP/Manual moving forward for all sessions to
> follow. This really drew my eyes and it was so helpful!" -- the maintainer, 2026-12-04, with a screenshot of
> the Mnemosyne wade map (the SAFE and NEW cells, the ESCAPE and HIT AND RUN buttons).

**This manual binds every session.** Read it before you add or change a window, a button, a map cell, a bar,
an echo colour, a banner or a highlight. The model is the wade map, `mnemosyne/006_Ripple_Map_Window.lua`
(`STYLE` and `BUTTON`, lines 36-55), documented in `.claude/projects/mnemosyne/04-ripple-map.md`. The gate
`tools/check_style_guide.py` checks the palette below against the code (section 8).

## 1. The concept

The player reads the screen in a fight. One look must answer five questions: where am I, where is safe, what
is new, what can kill me, and what can I press. Four rules serve that look.

1. **One colour, one meaning.** The meaning comes first, and the colour follows from the table in section 2.
   A new meaning gets a row in that table before it gets code. A screen where every word has a colour says
   nothing.
2. **Dark fill, lit border.** A marked thing is a dark fill of its hue, a bright border of the same hue, and
   white text. The bright border carries the meaning. The dark fill keeps the white text readable on the dark
   window.
3. **Grey is the default.** A thing that asks for nothing (a room we saw, a plain status line) is grey. Spend
   colour only on what the player must notice or act on.
4. **A word, not only a colour.** Each marked thing also shows a short upper-case word (SAFE, NEW, ESCAPE) or
   a symbol (`?`, `~`), and it has a tooltip. Colour is never the only signal. Section 3 shows why this is a
   measured need, not a taste.

## 2. The palette

Each row is one meaning. "On" is the state while the order runs or the toggle is on: a bright fill of the
same hue and a 2px white border. "Hover" is the idle fill, one step lighter. The echo tag is the cecho name
for the same meaning in text; it must exist in `misc_scripts/007_Custom_Colour_Table.lua`.

<!-- palette:start -->
| Role | Means | Fill | Border | Text | Hover / On fill | Word or symbol | Echo tag | In the code |
|---|---|---|---|---|---|---|---|---|
| SAFE | where to go to be safe: the room the escape runs to | `rgba(0,90,110,255)` | `#00e5ff` | `#ffffff`, bold | - | `SAFE` | `dark_turquoise` | `STYLE.safe` |
| NEW | a place or a thing we never saw | `rgba(80,30,110,255)` | `#c080ff` | `#ffffff` | - | `NEW` | `medium_purple` | `STYLE.new` |
| HERE | where we are; also "done", "healed", "back in" | `rgba(0,150,0,255)` | `#33ff33` | `#ffffff` | - | the room's own text | `green` | `STYLE.current` |
| OPEN | a question still open: a door we did not walk | `rgba(95,80,20,255)` | `#d4b000` | `#ffffff` | - | `?` | `gold` | `STYLE.unexplored` |
| DANGER | leave now; this can kill us | `rgba(110,20,20,255)` | `#ff6060` | `#ffffff`, bold | `rgba(150,30,30,255)` / `rgba(220,40,40,255)` | `ESCAPE`, `LETHAL` | `indian_red` | `BUTTON.escape`, `BUTTON.escapeOn` |
| CAUTION | a planned risk: an action that goes out and comes back; a hold | `rgba(100,70,10,255)` | `#ffb000` | `#ffffff`, bold; On: `#000000` | `rgba(140,100,15,255)` / `rgba(220,150,0,255)` | `HIT AND RUN` | `goldenrod` | `BUTTON.hitrun`, `BUTTON.hitrunOn` |
| HAZARD | the place itself hurts us (lava) | `rgba(120,25,5,255)` | `#ff5a00` | `#ffd0a0` | - | `~`, `~?` | `indian_red` (a kind of DANGER in text) | `STYLE.lava` |
| PLAIN | seen, nothing to do | `rgba(70,70,70,255)` | `#303030` | `#bbbbbb` | - | - | `grey` | `STYLE.room` |
| SLOT | a cell of the frame that is not a room yet | `rgba(45,45,45,120)` | `#2b2b2b` | - | - | - | - | `STYLE.placeholder` |
| NONE | outside the frame | `rgba(0,0,0,0)` | none | - | - | - | - | `STYLE.empty` |

**Window chrome** (one style for every window; not a meaning):

| Part | Value | In the code |
|---|---|---|
| Window frame | `rgba(0,0,0,235)`, 1px solid `#404040` | `adjLabelstyle` (006:78) |
| Lock border | 1px solid `#404040` | `lockStyle` |
| Title | `gray`, 8pt | `titleStyle` |
| Menu button | `rgba(140,140,140,100%)`, hover `rgba(160,160,160,100%)`, radius 4px | `buttonstyle` (006:79-80) |
| "On" border | 2px solid `#ffffff` | `BUTTON.escapeOn`, `BUTTON.hitrunOn` |
| Dark text on a bright fill | `#000000` | `BUTTON.hitrunOn` |
| Tab, idle | fill `rgba(30,30,30,255)`, 1px solid `#303030`, text `#bbbbbb` 8pt, radius 3px on the top corners | not built yet (section 11, Chat) |
| Tab, hover | fill `rgba(50,50,50,255)` | not built yet |
| Tab, open | fill `rgba(70,70,70,255)`, a 2px `#33ff33` bottom border (HERE: the tab we are in), text `#ffffff` bold | not built yet |
| Tab, unread | the idle tab with a 1px `#c080ff` border (NEW: lines we did not read) and the count in the label (`Party 3`) | not built yet |
<!-- palette:end -->

## 3. What the colours cannot do alone (measured)

The border hues were measured with the dataviz validator (`validate_palette.js`, dark mode, surface
`#000000`, all pairs, 2026-12-04). ΔE is the OKLab distance x100: under 15 is hard to tell apart even with
full colour vision, and under 8 is hard for a colour-blind reader.

| Pair | ΔE | What keeps them apart |
|---|---|---|
| OPEN `#d4b000` and CAUTION `#ffb000` | 2.3 (protan), near equal for everyone | Shape and word: OPEN is only a map cell with `?`; CAUTION is only a button or a headline word |
| HAZARD `#ff5a00` and DANGER `#ff6060` | 6.3 (normal vision) | Shape and word: HAZARD is only a map cell with `~`; DANGER is the ESCAPE button and the word LETHAL |
| CAUTION `#ffb000` and HERE `#33ff33` | 5.3 (deutan) | Shape: a button, and a map cell |
| SAFE, NEW, HERE, CAUTION, DANGER | worst 20.1 (normal vision) | Distinct for normal vision |

So:
- Never put OPEN and CAUTION in the same kind of element, and never HAZARD and DANGER.
- Each mark keeps its word or symbol (rule 4). A new role needs a hue that the validator puts at ΔE 15 or more
  from every role here, or a shape of its own.

In echo text the same limit applies to `cyan` (a command, section 5) and `dark_turquoise` (SAFE): the word
`SAFE` is always written out in upper case, so the colour is not needed to read it.

## 4. Shapes, sizes and states

- **Map cell.** No radius. 2px border for a marked cell, 1px for a plain one. Text 7pt, centred. Bold only on
  the cell that the player acts on (SAFE). No gap between cells: the borders separate them.
- **Button.** A full-width bar under the content, 26 px high (`BUTTON_BAR`); two buttons side by side with a
  2px gap. Radius 3px. Text 8pt, bold, upper case, centred.
- **The label says the state.** `ACTION` when idle, `ACTION: STATE` while it runs (`ESCAPE: HEALING`,
  `HIT AND RUN: ON`). The player must not need to remember what a colour change meant.
- **Three states.** Idle: dark fill, 1px border of the hue. Hover: the idle fill one step lighter. On: a
  bright fill of the hue and a 2px white border; text white, or `#000000` on a light fill (amber).
- **Tooltip.** Every cell and every button has one: what it is, and what a click does
  (`<name> -- SAFE: the escape runs here (<dir>)`).
- **Window.** An `Adjustable.Container` with the window chrome above, `changeMenuStyle("dark")`, consoles with
  `color = "black"` at 8 or 9 pt. A GUI object lives in an unsaved table such as `ataxiagui.*`, never under
  `ataxia` (`docs/adrs/001-no-gui-objects-in-saved-state.md`).
- **Every window has a title** that names what it shows (`Chat`, `Map`, `Bash Log`, `Limb Counter`,
  `Bonuses`, `Ripple Map`), set with `titleText` and the chrome's `titleStyle`.
- **Tab.** A row of equal tabs, 20 px high, at the top of the window. Idle, hover, open and unread are rows of
  the Window chrome table. The open tab is HERE (where you are), so it has the green bottom border. A tab with
  lines you did not read is NEW: violet border and the count in its label (`Party 3`). Opening it clears both.
- **HUD bar** (a value in a text window). Ten cells after a 4-letter label. The filled cells are a background
  colour of the ramp: `green` at 66% or more, `goldenrod` (CAUTION) from 33% to 65%, `indian_red` (DANGER)
  under 33%. The empty cells are `#303030`. The value follows in `white`, and under 33% the word `LOW` follows
  in `indian_red`. Write the cells as spaces with a background colour (`decho`), so the line stays ASCII. A
  bar of the target's health (the Limb Counter's `Mob` row) has its filled cells in `white` and no `LOW`: a low
  value there is good news for us, so it takes no warning colour. A bar that is a Geyser gauge (`levibars`) has
  no cells: its filled part takes the border hue of the same band (HERE `#33ff33`, CAUTION `#ffb000`, DANGER
  `#ff6060`), the empty part `#303030`, and a short word on the gauge (`HP 900`) so that the colour is not the
  only mark.
- **Our own four vitals** (HP, MP, WP, EP in the Limb Counter) use the closed table "Vitals" of section 12, not
  the ramp: the word (3 columns) in the vital colour + 40 per channel, a space, ten cells, the percent in `white`.
  Under 33% the percent and the word `LOW` are DANGER text (`#ff6060`); the bar colour does not change. One blank
  line follows each bar. The ramp above stays for every other HUD bar, and the Mob bar keeps the target form.
- **Framed table** (a HUD section with columns: DPS, TAKEN, SESSION, MOB DAMAGE). A head line on `S.PANEL.head`
  with a 1-column strip of `S.PANEL.edge` at the left, the title upper case in `white`, and a right-hand figure
  when it has one. The body rows are on `S.PANEL.body` with the same strip, padded with spaces to the panel width
  (`getColumnCount("tarc")` clamped to 24..40, 32 when unknown), never wider, so that no row wraps. A label is
  `grey`, a value `white`, a unit `grey`; a damage-type row keeps its type colour.
- **Section heads** (the maintainer, 2026-12-11: "color code the headers of the table so I can see them better").
  Each framed table of the Limb Counter has its own hue: a dark head fill under the `white` title, and the edge strip
  of the head in a bright shade of the same hue. The hue names the TABLE and nothing else; the body rows keep
  `S.PANEL.body` and `S.PANEL.edge`. A title not in the table keeps `S.PANEL.head`. The code: `S.PANEL.sections` (047).

  | Table | Head fill | Edge | Why this hue |
  |---|---|---|---|
  | DPS | `25,55,105` | `70,130,220` | blue: what we deal (the Bash Log's `ours` is DodgerBlue) |
  | TAKEN | `95,28,28` | `200,70,70` | red: what we take |
  | SESSION | `25,75,45` | `70,170,100` | green: the tally |
  | MOB DAMAGE | `90,65,15` | `200,150,40` | amber: what the target hits for |
  | WADE | `65,30,100` | `150,90,220` | violet: the tower run |
  | EFFECTS | `20,75,85` | `60,170,190` | teal: the ripple's rules |

  A head is never a state: the words on it (`LOW`, `LAST`) keep their own role colours.
- **A value with its own limit.** A resource that is bad when it is HIGH (Depthswalker Age) shows the value in
  `white` and the word `HIGH` after it: `goldenrod` over the first limit, `indian_red` over the second. A
  resource with a game limit other than 33% (Infernal Essence, under 20%) shows `LOW` at that limit.
- **Bash Log line.** `TAG | message`: the tag padded to four letters, then `| `, both in the tag's family colour
  (section 11), the message in `NavajoWhite`, and a number after it as ` (n)` with grey brackets and a white
  number. Every line goes through `bashConsoleLine(tag, msg, detail)`.
- **HUD section.** A heading line `-- DPS ------------` in `grey`; rows of a `grey` label and a `white` value; a
  unit or a rate in `grey` after the value.
- **Certainty.** A belief that is sure (90% or more) is HERE `green`. A belief that is likely but not sure is
  OPEN `gold` with a `?` after it (`LOCK 60%?`, `para?`). Under the line of interest it is not shown.

## 5. Echo text

- **Pure ASCII** (CLAUDE.md, Code Conventions): `--`, `->`, `...`, `'`.
- **One line = prefix, headline, reason.** The headline is one or two upper-case words in the role colour;
  `--` separates it from the reason; the reason is in the body colour.
  `[kite] MAGI KITE -- 67% (one cast per visit: ...): one cast, step out, heal up, come back.`
- **One prefix for the whole system** (decided 2026-12-04; the style module builds it, stage 1 of section 12: `leviEcho(tag, text)` and `leviDebug(tag, text)`, `ataxiaEcho` now calls `leviEcho` with no tag, and the other echo helpers move in stage 3): `(LEVI):` with the
  brackets in `cadet_blue` and the name in `orchid`, then the subsystem tag in `grey` (`[mnem]`, `[gear]`), then
  the headline. Today the code has six prefix families (section 7); the old `(LEVI):` colours `a_darkcyan` and
  `a_darkmagenta` are 4.40:1 and 2.23:1 on black, under 4.5:1. A new subsystem gets its tag in the list below
  first.

  | Area | Tags |
  |---|---|
  | Tower | `[mnem]`, `[explore]`, `[swarm]`, `[kite]`, `[cape]`, `[wade]` |
  | Hunting and fighting | `[bash]`, `[cure]`, `[def]`, `[slc]`, `[lock]`, `[raid]`, `[why]`, `[fight]`, `[caravan]` |
  | A class offense | the class name in lower case: `[alch]`, `[magi]`, `[serpent]`, `[shaman]`, `[bard]`, `[psion]`, `[tekura]`, `[bm]`, `[dwc]`, `[shikudo]`, `[apostate]`, `[depths]`, `[pariah]`, `[runie]`, `[snipe]`, `[totem]`, `[limb]` |
  | Things we own | `[gear]`, `[armour]`, `[rune]`, `[vials]`, `[catalog]`, `[stock]`, `[sceptre]`, `[art]`, `[ldm]` |
  | The system | `[setup]`, `[tut]`, `[update]`, `[ndb]`, `[kb]`, `[class]`, `[locate]` |

  A debug line has the same prefix, the tag `[<tag>:debug]` (with no tag, `[debug]`), and its whole text in `grey`.
- **Text roles** (in addition to the role colours of section 2):

  | Text | Echo tag |
  |---|---|
  | a command the player can type, a direction, an object | `cyan` |
  | a value: a number, a percent, a count, a name | `white` |
  | plain status, a quiet reason, a label, a hint | `grey` |
  | the body of an `ataxiaEcho` line | `NavajoWhite` (set by `ataxiaEcho`) |

- **State words.** Each state is a word in its role colour, never a colour alone:

  | Word | Echo tag | Role |
  |---|---|---|
  | `ON`, `YES`, `DONE`, `READY`, `SET` | `green` | HERE: done, on |
  | `OFF`, `NO`, `NONE` | `grey` | PLAIN: nothing to do. OFF is not an error, so it is not red |
  | `MISSING`, `FAILED`, `ERROR`, `FULL`, `REFUSED`, `DOWN` | `indian_red` | DANGER: it needs a fix |
  | `WAIT`, `HOLD`, `QUEUED`, `PAUSED` | `goldenrod` | CAUTION: a hold |
  | `NEW` (a new version, a boon never seen) | `medium_purple` | NEW |
  | `?` after a value | `gold` | OPEN: not sure |

- **Status screen** (`levi setup status`, `mnem status`, `curingsets`, the gear audit, every report). One
  layout for all:

  ```
  (LEVI): [setup] STATUS -- The Book of Leviticus v4.7.614
  --------------------------------------------------------   grey rule, as wide as the screen's rows
  CLASS                                                      section title: grey, upper case
    class            Magi                                    label grey, padded; value white
    offense          ON                                      a state word (table above)
    curingset        MISSING (aconfig curingset magi)        fault word; hint grey; command cyan
  ```

  A table has a header row in `grey`, rows in `white`, and no colour per column: a column is told by its
  header, not by its colour. A heat scale (the crits table of `shbs`) is a closed table (section 12).

- **Decision screens show our own numbers** (the maintainer, 2026-12-04): one fact per line, in the form
  `lethargy: 5% of ripples (55)` -- the name, a colon, the value in `white`, the base in parentheses.
- **Width.** Keep one line under 110 characters, so that it fits one row of the main window. Split a longer
  fact into two lines; do not cut a fact.
- **Say it once.** A reason that repeats on each prompt is said once per change (a key without digits), and the
  decision log (`ataxiaWhy`) holds the rest.
- **Banner** (`ataxia_boxEcho`): only for an alarm that needs action now, in the DANGER colour `red`.

## 6. Highlights of game lines

Eight families, one meaning each (decided 2026-12-04). Today 281 trigger files use about 100 colour names
(the survey of 2026-12-04; section 7); each moves to its family when its file changes (section 12). A new
highlight takes one of these families, or a new row here first.

| Family | Highlight | Means | Examples |
|---|---|---|---|
| LANDED | `chartreuse`, bold | our attack or ability LANDED on the target | Bisect, Flourish, Spirit Rend (`highlighting/035`), a staffcast hit; `highlighting/081_Own_Attack_Marker.lua`: our attack line (a hit may still miss or rebound) |
| OURS | `DodgerBlue` | our defence is up, our own proc, our own stance or form | shield, paragon, transcendence, Rain form |
| GOOD | `medium_sea_green` | a good effect landed on us: a cure, a heal, restoration | `058_Human_Spirit_Proc.lua`, herbs |
| LOUD | `goldenrod`, bold | loud but not alarming: a boon rider fired (the same meaning as CAUTION) | `064_Belch_Highlight.lua` |
| DANGER | `red` | damage or danger to us | Spin Spear, Firestorm |
| ALERT | `magenta`, bold | the target or the group needs a reaction from us now: a shield went up, the target tumbles or flees, a group call | `misc_alerts/002_Target_Shielded.lua`, the `calls` folder |
| INFO | `NavajoWhite` | a line worth reading that asks for nothing | passives, illusions |
| QUIET | `slate_grey` | a line that matters little | a failure that changes nothing |

Measured (dataviz validator, dark mode, surface `#000000`, all pairs of the six hues, 2026-12-04): the worst pair
for normal vision is `goldenrod` and `medium_sea_green` at dE 18.2; the worst for a protan reader is the same
pair at 7.3. That is legal only with a second signal: the words of the game line are that signal. `magenta`
replaced the first choice `deep_pink`, which was dE 14.7 from `red`.

**The orange family is reserved by the maintainer.** Do not use the names `orange`, `dark_orange`, `DarkOrange`,
`orange_red` or `OrangeRed` in new code (`tools/check_colours.py`). The HAZARD border `#ff5a00` (v4.7.546) and
the CAUTION amber `#ffb000` are Qt values of their roles, not those names.

## 7. Conflicts we inherit

The survey of 2026-12-04 found these. Do not add a use to them. When you change a file much, move its colours
to their role in this manual.

- `gold` has five meanings: boss panic, form names, the `[explore]` prefix, the epic rarity, and labels in the
  Mnemosyne debug screens (006:399-434). Its role is OPEN.
- `red` is damage, danger, fire damage, the mythic rarity and the BALANCE banner.
- `cyan` is a command or a direction in echoes, the swarm in the Why tab, and "stacked" in the tracker.
- `yellow` is a count in Mnemosyne echoes, electric damage, the legendary rarity and "cure" in the Why tab. A
  new count is `white`.
- The swarm is `orange` as the echo prefix (`009_Swarm_Tactics.lua`:158) and `cyan` in the Why tab; the
  explorer is `gold` and `green`.
- Danger is `indian_red` in the Mnemosyne echoes and `red` or `a_darkred` in banners. Its echo tag is
  `indian_red`; its banner is `red`.
- "Attack landed" is also `royal_blue`, `a_yellow` and `orange_red` in older trigger families.
- `DimGrey` and `dim_grey`, `grey` and `gray`: two spellings each. Write `grey` and `dim_grey`.

The surveys of every window and every system (2026-12-04, second pass) found these too:

- **Six prefix families.** `(LEVI):`/`(MNEM):`/`(BR):`/`(PROBE):` in `a_darkcyan` and `a_darkmagenta`; a
  second `(LEVI):` in `a_cyan`, `a_magenta` and a `DodgerBlue` body (`ataxia_raidEcho`, `013_Raid_Mode_Things`);
  the purple family `[GearAudit]`, `[Armour]`, `[Runeblade]`, `[Vials]`, `[ClassDetect]`, `[Catalog]` in
  `dark_orchid`, `light_slate_blue`, `lavender` and `plum`; `[Snipe]`, `[TotemCheck]`, `[Levi]` in `light_cyan`;
  `[Bard]` and `[Psion]` in `medium_purple` (the NEW tag); and raw `[TAG]` lines whose colour changes with each
  message (`[BM]`, `[INF DWC]`, `[SK]`, `[TKD]`, `[LOCK]`). The one prefix of section 5 replaces them all.
- **`[LOCK]` has five colours**: red in curing, green in the limb window, magenta, cyan and yellow in Shikudo.
- **OFF is red** in the setup wizard, NDB and many screens; the state words of section 5 make it `grey`.
- **Labels and values swap.** Mnemosyne screens write the label in `NavajoWhite` and the value in `grey`; the
  setup wizard writes the label in `NavajoWhite` and the value in `white`. The status screen of section 5 sets
  label `grey`, value `white`.
- **A command is `light_slate_blue`** in the setup wizard and the tutorial, and `white` in the artefacts
  screen; its text role is `cyan`.
- **Two rarity tables disagree**: `M.RARITY_COLOUR` (`007_History.lua`) has legendary `orange` and no epic;
  the boon window (`011_Bonuses.lua`) has legendary `yellow` and epic `gold`.

Stage 2 (v4.7.617) removed four conflicts of this list: the different window frames, the bash window's tag
colours, the Limb Counter's colours and its own damage-type table, and the `orange` basher of the Why tab.

Closed tables keep their own colours, and each always shows its legend word: section 12 lists them. Do not
use their colours for other meanings.

## 8. The procedure for a UI change

1. Name the meaning of each thing that you colour. Find its role in section 2 or its text role in section 5.
2. If no role fits, add a row to section 2 first: the meaning, the colours, the word, the echo tag. Measure the
   new border hue against the others with the dataviz validator (section 3).
3. Copy the style strings from the model (`006` `STYLE` and `BUTTON`). Use the window chrome as it is.
4. Give each mark its word or symbol, and a tooltip.
5. Add the file to the list below when it follows the manual. Run `tools/check_style_guide.py` and
   `tools/check_colours.py <changed files>`.
6. A UI change is not seen until it is seen in Mudlet. Say so in the report, and ask the maintainer for a
   screenshot when the change is large.
7. When the maintainer praises a look, write what worked into section 9.

**Files that follow this manual.** The gate checks that every Qt colour in each file is a colour of section 2:
each `#hex` of 6 or 8 digits and each `rgb(...)` / `rgba(...)`, and in a colour property also a 3-digit `#hex`
and a colour name (a name only when the Window chrome table names it, as `gray`). It also checks that the
first code name of each role (`STYLE.safe`) still carries the role's border. It reads stylesheet strings only:
a colour set with `setBackgroundColor(r, g, b)` is not seen. The gate also checks the style module (`047_Style.lua`, section 10):
its `S.ROLE` entry of each role, its `S.STATE` words, its `S.HL` families (section 6: colour and bold), its `S.BASHTAG` tags
(section 11: colour), the literal tag of each `leviEcho`, `leviDebug` and `leviStatusHeader` call (the tag table of
section 5) and the literal family of each `leviHighlight` call (section 6). A tag passed as a variable is not checked.

<!-- follows:start -->
- `src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/006_Ripple_Map_Window.lua`
- `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/047_Style.lua`
- `src_new/scripts/levi_ataxia/levi/levi_scripts/build_windows/012_buildChat.lua`
- `src_new/scripts/levi_ataxia/levi/levi_scripts/build_windows/001_buildBashWindow.lua`
- `src_new/scripts/levi_ataxia/levi/levi_scripts/build_windows/016_buildVitalBars.lua`
- `src_new/scripts/levi_ataxia/levi/levi_scripts/windows/001_Limb_Counter_Window.lua`
- `src_new/scripts/levi_ataxia/levi/levi_scripts/zulahgui_-_saonji_edit/002_buildMap.lua`
- `src_new/scripts/levi_ataxia/levi/levi_scripts/wildwalker/001_WildernessCoords.lua`
- `src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/011_Bonuses.lua`
- `src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/012_Bonuses_Window.lua`
<!-- follows:end -->

## 9. What drew praise

- **2026-12-04, the wade map** (quote at the top). What worked: a dark grid with lit borders; one word per cell
  (SAFE, NEW) on the two cells that matter for the next move; the room we are in, in green; two big buttons
  with the state in the label; the same colours in the buttons as in the cells they act on (the ESCAPE button
  runs to the SAFE cell).

## 10. Not built yet

- **The style module is built** (stage 1, `misc_scripts/047_Style.lua`, table `ataxiagui.style`; the API is in
  `.claude/projects/gui/README.md`). It holds the tables of this manual (`ROLE`, `CHROME`, `TAB`, `TEXT`, `STATE`, `HUD`,
  `HL`, `BASHTAG`) and the builders (`prefix`, `row`, `hudBar`, `cellStyle`, `buttonStyle`, `tabStyle`, `leviHighlight`).
  Since stage 2 (v4.7.617) the six live windows use it, and it holds the one damage-type table (`DAMAGE`,
  section 12). The echo helpers and the status screens move in stages 3 and 4.
- The echo roles are not checked by a machine: a cecho tag cannot be told from placeholder text such as
  `<name>` (`tools/check_colours.py`, "NOT CI-ENFORCED").

## 11. Every window

The live profile builds six windows (asked through Mudlet on 2026-12-04, v4.7.610, screen 2560 x 1258, main
font Bitstream Vera Sans Mono 14). `zgui.modules` at login is `buildChat`, `buildMap`, `buildBashWindow`.

| Window | Name | Place and size (live) | Built by | Today | Target |
|---|---|---|---|---|---|
| Chat | `ataxia.chat.window` | top right, 728 x 462 | `build_windows/012_buildChat.lua` | the target (v4.7.617). All never counts as unread (it shows every line); our own lines count. `ataxiagui_chatNoteLine(tab)` counts a line | the chrome and the title `Chat`; tabs of section 4; tabs `All City House Order Party Clans Tells Market Misc Why`; the lines keep the game's text and CONFIG COLOUR (`.claude/projects/gui/README.md`): never repaint or reorder them |
| Map | `zgui.map.window` | bottom right, 663 x 506 | `zulahgui_-_saonji_edit/002_buildMap.lua` | the target (v4.7.617). The Wilderness room list is in the Wilderness console (before, each step wrote it to the main window) | the chrome and the title `Map`; the Mudlet mapper keeps its own room colours; the Wilderness console: frame and labels `grey`, values `white` (not `ansiLightRed`), the words `all around you!` (the room we stand in) `green`, a direction `cyan` |
| Bash Log | `zgui.bwindow.window` | top left, 303 x 157 | `build_windows/001_buildBashWindow.lua`, `bashConsoleEcho` in `_groups.yaml` | the target (v4.7.617); the line form is in section 4, "Bash Log line" | the chrome and the title `Bash Log`; a 4-letter tag column in its family colour (table below), the message in `NavajoWhite`, a number `white`, a detail `grey` |
| Limb Counter | `tarc.window` | left, 300 x 1097 | `windows/001_Limb_Counter_Window.lua` | the target (v4.7.617). Its chrome strings are literals: the window is built at load, before the module may exist. Age and Essence: section 4, "A value with its own limit" | the chrome; HUD bars, HUD sections and certainty of section 4; values `white`; damage types from the one table of section 12; the target line `> name` in bold `white`, the others `grey`; ready `green`, cd `grey`, a boon-paid buff that is down `DOWN` in `indian_red`; in the tower, the framed tables WADE (ripple, lives, rerolls, stilled time; the last life `LAST` in DANGER text) and EFFECTS (the ripple's affixes: the name `white`, the game's sentence `grey`, `us:` grey and what it means for us `white`) under the Mob bar (v4.7.653, v4.7.656) |
| Bonuses | `ataxia.mnemosyne.bonuses.window` | 207 x 1258, left of the chat; shown only after `mnem bonuses on` | `mnemosyne/012_Bonuses_Window.lua` | the target (v4.7.617); a boon value not known yet shows `?` in `gold` | section titles `grey` upper case; values `white`; a value not known `gold` with `?`; rarity and damage types from section 12 (a boon row shows its rarity word in `grey` after the name); IMMUNE TO is GOOD `medium_sea_green`; ON-HIT PROCS is OURS `DodgerBlue`; AFFIXES and COSTS `indian_red` |
| Ripple Map | `ataxia.mnemosyne.map.window` | over the map, 496 x 294 | `mnemosyne/006_Ripple_Map_Window.lua` | the model | the model |

**Bash Log tags.** One family per tag, from the highlight families of section 6:

| Tags | Family | Colour |
|---|---|---|
| `ATK`, `PEW` | LANDED: our attack | `chartreuse` |
| `DEN` | DANGER: a denizen hit us or gave us an affliction | `indian_red` |
| `TGT` | the target's state: shielded, slain, gone, defending (`denizen_attacks_misc_lines/001`), charm ended (`012`) | `white` |
| `CURE`, `SIP`, `MOSS`, `HERB` | GOOD: a cure or a heal | `medium_sea_green` |
| `BRG`, `CAPE` | OURS: our own resource (battlerage, a death cape stack) | `DodgerBlue` |
| `$$$$`, `HAR`, `MIN`, `ANT`, `FISH` | a gain: a value | `white` |
| `BAL`, `HELL` | quiet status | `grey` |

Until v4.7.617 `DEN` also tagged the target's state (`Coward shielded!`, `<id> slain!`, `Target is gone!`) and
the gold (`Yoinked their gold!`). They are now `TGT` and `$$$$`: a kill must not look like a hit on us. The live
line `Deathcape Stack Gained` (2026-12-04) has no writer in `src_new`: it may come from the player's own items.
A caught fish is `FISH`.

**Windows that are not built at login** (a player can build them with `zshow <name>`, `zbash` or `slc gui`):
cape gauge, room players, room denizens, affliction lock, afflictions, enemy, ally, prompt, stats, room info,
log, room items, defences, the hunter database, the self limb window, and the old `ataxiagui` layout. When one
is built again or changed, it takes the chrome and the rules above. Three faults that the survey found, all
fixed in v4.7.617:

- **The Why tab did not exist in the live chat.** `034_Decision_Log.lua` wrote only to
  `ataxiagui.Chat.Whycenter`, which only the old `ataxiagui` layout builds. Now `W.tabConsole()` takes the old
  console when it exists, else the new chat's Why tab (`ataxia.chat.whychat`).
- **`levibars` could not create a bar.** `ataxia.bars.buildAll` had no caller. Now the first `levibars on`,
  `off` or `<name>` builds the bars, and a saved `levibars on` builds them after the settings load (event
  `ataxia system loaded`); `levibars` alone (the status) builds nothing, and a player with no saved `on` gets no bar at login.
- **The Wilderness console named four colours that our colour table does not have** (`ansiLightBlack`,
  `ansiLightRed`, `ansiWhite`, `ansiGreen`; asked through Mudlet on 2026-12-04). Our table replaces Mudlet's,
  so such a name makes the render throw. Now the file names only `grey`, `white`, `green` and `cyan`.

## 12. Closed tables and the migration

**Closed tables** keep their own colours, each with its legend word always shown. Their colours are not used
for other meanings.

| Table | Home | Rule |
|---|---|---|
| Rarity | `011_Bonuses.lua` (`common` green, `uncommon` deep_sky_blue, `rare` dark_violet, `epic` gold, `legendary` yellow, `mythic` red) | ONE table: `M.RARITY_COLOUR` in `007_History.lua` takes it (today legendary is `orange` there). The boon offer screen, the combo-goal lines (on the offer screen and in `mnem goals`) and the BOONS list rows (at the start of the game's row, v4.7.633) show the rarity as a BADGE in front of the name: upper case, bold, on the rarity colour, text `white` on `purple` and `black` on the others (`M.rarityBadge`, v4.7.632; the maintainer, 2026-12-07, after a rare was picked over a legendary) |
| Damage types | `S.DAMAGE` in the style module (v4.7.617): Physical light_grey, Magical medium_orchid, Fire firebrick, Cold light_blue, Poison lime_green, Asphyxiation dim_grey, Electric yellow, Psychic medium_purple; cutting `light_pink` and blunt `burlywood`, each its own colour (the maintainer, 2026-12-07: "cutting and blunt should get a color"; they are most of the damage we take); unblockable `white`; shifting `aquamarine`; excorable `khaki`; raw `rosy_brown` | ONE table: the boon window and the Limb Counter read it; an unknown type in the Limb Counter stays `indian_red` |
| Vitals | `S.VITAL`, `S.RAGE`, `S.XP` in the style module: HP red `{200,50,50}`, MP blue `{50,110,230}`, WP purple `{150,80,220}`, EP gold `{215,170,40}`, Rage orange `{235,125,55}`, XP cyan `{95,200,235}` | Each always beside its word (`HP`, `MP`, `WP`, `EP`, `Rage`, `XP`). The danger of a low value is the percent in DANGER text with the word `LOW` (under 33%), not the bar colour. These colours are not used for other meanings. Rage orange is an rgb triple, not a name of the reserved orange family (section 7); it is in the plan of 2026-12-07 and waits for the maintainer's look |
| Why tab systems | `034_Decision_Log.lua` `W.COLOURS` | `basher` is `tan` (`#d2b48c`) since v4.7.617; `orange` is reserved |
| Player names | the player's NDB highlight colours (`ataxiaNDB.highlighting`) | the player's own choice |
| Chat lines | the game's CONFIG COLOUR | the player's own choice |
| Legend deck categories | `001_Legend_Deck_Init.lua` `ldm.cols` | as it is |
| Heat scale of criticals | `shbs` (`003_Show_Bashing_Stats.lua`) | as it is, without `orange` |

**The migration** goes in stages, one release each: `docs/plans/ui-look-migration.md`. A file that is done
joins the follows list of section 8, so the gate holds it.
