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

## 5. Echo text

- **Pure ASCII** (CLAUDE.md, Code Conventions): `--`, `->`, `...`, `'`.
- **One line = prefix, headline, reason.** The headline is one or two upper-case words in the role colour;
  `--` separates it from the reason; the reason is in the body colour.
  `[kite] MAGI KITE -- 67% (one cast per visit: ...): one cast, step out, heal up, come back.`
- **Prefixes.** `(LEVI):` through `ataxiaEcho` for the whole system. A tower subsystem adds its bracket after
  the `(MNEM):` prefix: `[explore]`, `[swarm]`, `[kite]`. A new subsystem gets its prefix written here first.
- **Text roles** (in addition to the role colours of section 2):

  | Text | Echo tag |
  |---|---|
  | a command the player can type, a direction, an object | `cyan` |
  | a value: a number, a percent, a count | `white` |
  | plain status, a quiet reason | `grey` |
  | the body of an `ataxiaEcho` line | `NavajoWhite` (set by `ataxiaEcho`) |

- **Decision screens show our own numbers** (the maintainer, 2026-12-04): one fact per line, in the form
  `lethargy: 5% of ripples (55)` -- the name, a colon, the value in `white`, the base in parentheses.
- **Width.** Keep one line under 110 characters, so that it fits one row of the main window. Split a longer
  fact into two lines; do not cut a fact.
- **Say it once.** A reason that repeats on each prompt is said once per change (a key without digits), and the
  decision log (`ataxiaWhy`) holds the rest.
- **Banner** (`ataxia_boxEcho`): only for an alarm that needs action now, in the DANGER colour `red`.

## 6. Highlights of game lines

These meanings are in use and stay. A new highlight takes one of them, or a new row here first.

| Highlight | Means | Examples |
|---|---|---|
| `chartreuse`, bold | our attack LANDED on the target | Bisect, Flourish, Spirit Rend (`highlighting/035`:46-56) |
| `DodgerBlue` | our defence is up, or our own proc | shield, paragon, transcendence |
| `medium_sea_green` | a good effect landed on us (restoration) | `058_Human_Spirit_Proc.lua`:47 |
| `goldenrod`, bold | loud but not alarming: a boon rider fired | `064_Belch_Highlight.lua`:48-52 (the same meaning as CAUTION) |
| `red` | damage to us, danger | |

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

Two closed tables keep their own colours, and each always shows its legend word: the damage-type and rarity
colours of the boon window (`011_Bonuses.lua`:682-692), and the system tags of the Why tab
(`034_Decision_Log.lua`:127). Do not use their colours for other meanings.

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
a colour set with `setBackgroundColor(r, g, b)` is not seen.

<!-- follows:start -->
- `src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/006_Ripple_Map_Window.lua`
<!-- follows:end -->

## 9. What drew praise

- **2026-12-04, the wade map** (quote at the top). What worked: a dark grid with lit borders; one word per cell
  (SAFE, NEW) on the two cells that matter for the next move; the room we are in, in green; two big buttons
  with the state in the label; the same colours in the buttons as in the cells they act on (the ESCAPE button
  runs to the SAFE cell).

## 10. Not built yet

- **One shared style module.** Today each window copies the style strings (006 and `012_Bonuses_Window.lua`
  hold the same chrome). A module with the roles and a stylesheet builder would let the gate check every
  window, not only the files in the list. It ships Lua, so it is a release of its own.
- The echo roles are not checked by a machine: a cecho tag cannot be told from placeholder text such as
  `<name>` (`tools/check_colours.py`, "NOT CI-ENFORCED").
