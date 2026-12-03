# Setup wizard (leviSetup): the reference that was in CLAUDE.md

> Moved verbatim from `CLAUDE.md` on 2026-11-13 (`docs/adrs/002-knowledge-delivery-tiers.md`). Until then every session loaded this text. It is not yet reconciled with the other documents of this subject: where they disagree, check the code or the game source, then correct the wrong one.

### Setup Wizard (leviSetup)
In-game configuration wizard accessed via `levi setup`.

**Key File**: `src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/020_Setup_Wizard.lua`

**Namespace**: `leviSetup` — all functions under this table, dispatched via `leviSetup.dispatch(cmd, rest)`. The alias takes `levi setup` and `ataxia setup` (the name before v4.7.577, `docs/plans/leviticus-code.md`); the texts print `levi setup` only, and `tools/tutorial_pages.py --check` fails on the old one.

**Commands**:
| Command | Purpose |
|---------|---------|
| `levi setup` | Main menu |
| `levi setup class` | Set/auto-detect class |
| `levi setup separator` | Command separator |
| `levi setup weapons` | Weapon IDs. Slots `staff` and `shield` are also what a Magi holds (`ataxia_magiHands`); `none` leaves that hand alone. The scan does not list shields |
| `levi setup basher` | Basher settings (flee, gold pack, shield swap). `flee <hp>` and `bash threshold <hp>` set the percentage that the basher reads (`ataxiaBasher_setFleeHp`, v4.7.568: before, the number did nothing after the first load) |
| `levi setup sipping` | Health/mana sip thresholds |
| `levi setup tracking` | Affliction tracking status (V3 is always on) |
| `levi setup combat` | Party relay, auto-loot, gag clot |
| `levi setup gui` | Toggle GUI on/off |
| `levi setup ndb` | NDB highlight colours |
| `levi setup install` | Guided install walkthrough (atinstall/abinstall). The page `ndb` and `all` do not run `aninstall` while the database holds names (v4.7.568: both erased a full one with no question) |
| `levi setup save` | Save now |
| `levi setup tutorial` | The tutorial, the same as `atut` ([../tutorial/README.md](../tutorial/README.md)) |
| `levi setup status` | One-page settings overview |
| `levi setup guide` | Configuration guides (core/basher/ndb; `ataxia` and `at` still lead to `core`) |
| `levi setup reporting` | Mnemosyne run tracker (token, auto on/off, test) |
| `levi setup earrings [auto]` | Travel earrings: `auto` sends EARRINGS and saves every partner |

**The guides are checked.** Until v4.7.568 `levi setup guide` told new players to type commands that no alias takes
(`bash on`, `bash danger <mob>`, `defadd`, `an <name>`). `tools/tutorial_pages.py --check` now tries each command that this
file prints in its command colours against the active aliases, so a new row must name a real one.

**`atinstall` asks each time.** The alias keeps the question open for 5 seconds and then forgets it. Before v4.7.568 the
first "yes" stayed for the session, and a second `atinstall` erased the settings with no question.

**Earrings are paired with PLAYERS, and pairings change (v4.7.488).** `levi setup earrings auto`
saves every `Earring#N ... is paired with <Name>.` row (with or without `(M)`) as
`ataxia.settings.user.artefacts.earrings[<name>] = "earringN"`, and REPLACES the table:
`leviSetup.earringMerge` drops an entry whose earring has a new partner or whose partner is not
listed; an empty scan changes nothing. A fixed list of 9 names dropped 5 of 11 earrings before.
The travel aliases are temporary aliases made by `leviSetup.earringAliases()` (at
`ataxia system loaded`, and after each scan or manual set): `h` + the first 3 letters of a
partner, never for a prefix two partners share or one in `leviSetup.EARRING_RESERVED` (`orn`,
the horn alias). There is no catch-all `^h...$` alias, because it would take words other
aliases own. Test: `test_earring_auto.lua`.
