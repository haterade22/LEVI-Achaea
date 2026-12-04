# GUI system (ataxiagui): the reference that was in CLAUDE.md

> Moved verbatim from `CLAUDE.md` on 2026-11-13 (`docs/adrs/002-knowledge-delivery-tiers.md`). Until then every session loaded this text. It is not yet reconciled with the other documents of this subject: where they disagree, check the code or the game source, then correct the wrong one.

### GUI System (ataxiagui)

**The style manual: [style-guide.md](style-guide.md).** Every window, button, map cell, bar, echo colour and highlight follows it (the maintainer, 2026-12-04). Gate: `tools/check_style_guide.py`. Every live window, its place and its target look: section 11 of the manual. The work to bring every system to the look, in stages: `docs/plans/ui-look-migration.md`.

~20 windows using `Adjustable.Container`. Tabbed chat, map, bash stats, afflictions, vital bars, SLC, and more.

**Full documentation**: See `memory/gui-windows.md` (Adjustable.Container patterns, namespace migration status, vital bars, ANSI color handling)

**Chat colours are the GAME'S CONFIG COLOUR (v4.7.375).** `zgui.showChat` (`update_windows/001_showChat.lua`) keeps the ANSI in `Comm.Channel.Text.text` (`ataxiagui_chatAnsiToDecho`), so the chat matches the main window. Clans take CONFIG COLOUR CLANS. Never repaint from a package palette. The channel comes from **`Text.channel`** (`ataxiagui_chatChannel`), never from the deprecated `Comm.Channel.Start`: Start arrives AFTER Text, so on the Text event it names the PREVIOUS message's channel. v4.7.100 read it first, and every line was coloured and routed as the one before it.

## The style module (`ataxiagui.style`)

`misc_scripts/047_Style.lua` is the code home of the tables of the style manual (`style-guide.md`). It is an unsaved
table (`ataxiagui.style`, local `S`); every table is a constant assigned again at each load, and a builder returns a
string and never prints. **Rule: new code echoes with `leviEcho(tag, text)` and takes its colours from the module**
(a tag is one of the tag table of manual section 5). `tools/check_style_guide.py` holds the module against the manual: the roles of `S.ROLE` (colours and echo tag), the `S.STATE` words,
the `S.HL` highlight families (colour and bold), the `S.BASHTAG` Bash Log tags, and the literal tags of `leviEcho`, `leviDebug` and
`leviStatusHeader` calls and the literal families of `leviHighlight` calls. A tag or family passed as a variable is not checked.

- `S.ROLE`, `S.CHROME`, `S.TAB`, `S.TEXT`, `S.STATE`, `S.HUD`, `S.HL`, `S.BASHTAG`: the manual's tables as data.
- `leviEcho(tag, text)`: prints `(LEVI): [tag] text`; with no tag the visible text is the old `(LEVI): ` line.
  `ataxiaEcho` calls it with no tag (a plain fallback runs when the module is not loaded yet).
- `leviDebug(tag, text)`: the same prefix, `[tag:debug]` (`[debug]` with no tag), a grey body. `S.prefix(tag, debug)`: the prefix string.
- `leviStatusHeader(tag, what, width)`: prints the `STATUS -- <what>` line and the grey rule.
- `S.stateWord(word)`, `S.bool(v)`, `S.cmd(text)`, `S.value(v)`, `S.rule(width)`, `S.section(title)`: cecho strings.
- `S.row(label, value, hint, cmd, width)`: one status row (a boolean or a state word is shown as a state word).
- `S.hudBar(label, pct, opts)`: a decho bar of ten cells (`opts.target` = white, no LOW); `S.belief(text, p, floor)`.
- `S.cellStyle(role)`, `S.buttonStyle(role, on)`, `S.tabStyle(state)`: Qt stylesheets in the form of `006_Ripple_Map_Window.lua`.
- `leviHighlight(family, text)`: colours the current trigger line (or `text` in it) with a family of manual section 6;
  an unknown family returns `false, reason`.

Tests: `src_new/tests/test_style_module.lua`. Not seen in Mudlet yet (stage 1 changes no window).
