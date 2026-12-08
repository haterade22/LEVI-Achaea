# Live checks: what only the live game can prove

**The rule (the maintainer, 2026-12-07):** "Any leftover tasks for in game runs should flow to you to monitor and track as
requirements so that the session can close down. That should be a standing rule."

So a session that ends with work that only the live game can prove does not stay open for it. Before it closes, it adds
one row below (or sends the row to the PM session, which adds it), and then it may close. The PM session watches the
maintainer's wades and fights (the wade log, `tools/wade_report.py`, the live window through Mudlet's MCP, read-only),
moves a row to **Done** with its evidence, and opens a fix when a check fails.

A row says: what to see, where it shows (the game line, the echo, the screen row), the release, and who filed it.
Evidence for a done row is a quoted game line or log path, never "it looked fine".

## Open

| # | Check | Where it shows | Release | Filed by |
|---|---|---|---|---|
| 1 | One Step Ahead stops **webbed** (the game calls webbed "Entanglement by webs"; the boon says "shrug off entanglement and ropes"). Hold the boon and get webbed. | `affs` rows for `webbed` in a ripple with the boon held; or the boon's shrug-off line | no code yet | PM, 2026-12-07 |
| 2 | The equilibrium watch: equilibrium down past its cost + 3 s (30 s with no cost line) sends CONCENTRATE, at most 3 tries, `EQ STUCK` echo, then asks for `diagnose`; never fires in a normal fight | `[cure] EQ STUCK` echo; the game's answer to CONCENTRATE when not disrupted (not captured) | v4.7.628 | PM |
| 3 | The explorer leaps our own icewall after a melt gave up; the room-description icewall pattern fires in Mudlet | `leap <dir>` after "wall didn't melt"; no "A wall blocks your way." | v4.7.628 | PM |
| 4 | A step waiting for equilibrium says so once and yields when a denizen enters | `WAIT ... waits in the queue for our equilibrium` echo | v4.7.628 | PM |
| 5 | FOCUS and Sohtanate's Suffering's extra cure are counted per ripple and shown on the boon screen | the boon row `we FOCUS ... a ripple`; `ripples.focus`/`focusx` after the analysis | v4.7.628 | PM |
| 6 | Fae-Lapse amnesia and Oracle dodges are counted and shown | boon rows `Fae-Lapse: ...% of our attacks`, `Oracle: dodged N of M hits and dodges`; `ripples.dodge` | v4.7.626 | PM |
| 7 | Maklak's Promise scores +50 with Bracers of Frost, icewall and leap on | boon row "icewall escape: non-boss denizens cannot follow" | v4.7.626 | PM |
| 8 | `LDECK LIST` updates the card charges (header row with trailing spaces); Ugrach not shown as spent | `ldm` card charges after `LDECK LIST` | v4.7.624 | achaea-22 |
| 9 | The legend deck draw line is read; names with an article resolve; area cards ride the round after the class cure | the draw echo; no stuck card replay | v4.7.627 | achaea-22 |
| 10 | The bash round as one server alias (`aconfig bashround alias`, off by default): the 10 game lines in `docs/plans/alias-bash-round.md` must be captured before any class uses it | `setalias lvbash`, `queue add free lvbash` lines | v4.7.625 | achaea-22 |
| 11 | `stocklog extras` lists a lower level of an artefact line (ranger's bow next to the Lupine bow; a staff of illusion) and never the higher one; an upgraded copy goes to "check" | the `stocklog extras` rows | v4.7.629 | PM |
| 12 | The side panel fits its window at the maintainer's width; cutting and blunt colours | the panel | v4.7.623 | PM |
| 13 | Battlefury inline: an attack with no limb word, sent as `overhand <t> <venom> speed` (also `slaughter`, `carve`, `splinter`), uses battlefury: its game line, the focus line of trigger 695 (it feeds the PRECISION fracture count), and the battlefury cost | the game's battlefury line after the attack; `ataxiaTemp.thfocus` set | v4.7.631 | PM (from achaea-22, closed) |
| 14 | Before HEW and PULVERISE go inline: the word order after a limb (`hew <t> left leg precision`?) and whether a focus off battlefury balance still lets the hit go (classlead #209). Until then they send `battlefury focus` separately | `AB WEAPONMASTERY HEW` and one test hit | v4.7.631 | PM |
| 15 | A death outside the tower writes `<profile>/wades/deaths/out_<date>.txt`, and `tools/denizen_deaths.py --show` lists it with outside=1 | the file and the tool row | v4.7.622 | achaea-37 |
| 16 | A joker draw on a full card is read and does not stall the round | the draw echo; no stuck card replay | v4.7.627 | achaea-37 |
| 17 | The boon offer screen shows each rarity as a bold upper-case badge on its colour, in front of the name; LEGENDARY stands out from RARE and COMMON; also on the combo-goal lines, `mnem goals` and each BOONS list row (v4.7.633) | the next boon screen; `BOONS` | v4.7.632, v4.7.633 | PM |
| 18 | The black diamond: `CRACK DIAMOND` is the right command; capture its lines (success, refusal, what comes), whether it costs balance or equilibrium, how long the summon takes, and that the basher takes and kills the elemental; UNVERIFIED: the summoned denizen's name holds "elemental" (only such a name is taken) | `[bash] DIAMOND -- ... came` echo; the elemental's name; `bash cards` shows the crack count | v4.7.634 (card rules) | achaea-cards subagent |
| 19 | The horn of the Hunt while we lead: `BLOW HORN AT <type>` with a type that the game takes; capture the success, refusal and cooldown lines and the valid type names; that it is sent once with balance and equilibrium up, only after GROUP showed "You are leading a group" in the last 30 min | `[bash] HORN -- blown at ...`; the game's lines | v4.7.634 (card rules) | achaea-cards subagent |
| 20 | `lvmap <place>`: `UNFURL MAP` is the right command, the universe map forms, and `TOUCH <place>` 4 s later moves us; capture the lines and the cooldown text; the `MAP READY` echo when softlocked | the game's lines; the `[lock] MAP READY` echo | v4.7.634 (card rules) | achaea-cards subagent |
| 21 | Death's Call (`bash cards deathscall on`): `BLOW BUGLE` at the end of an area path revives the area, and the path runs again; capture the lines | `[bash] DEATH'S CALL -- ...`; denizens back on the second pass | v4.7.634 (card rules) | achaea-cards subagent |
| 22 | A joker refill: Icosse or Matic at 0, `ldeck draw boulder icosse` / `ldeck draw alcibiades matic` in a clear room; what the game prints for the refilled card; `ldm` shows it at 1 | `[bash] JOKER -- ... gave ... one charge`; `ldc` | v4.7.634 (card rules) | achaea-cards subagent |
| 23 | Telar (`bash cards telar on`): drawn once in the first clear room of an area hunt; its draw line | the draw echo | v4.7.634 (card rules) | achaea-cards subagent |
| 24 | Matic / Seasone / Xylthus / Covenant outside the tower (each `bash cards <card> on`): drawn as its own round under the tower's rules; Matic counts only denizens of the area's target list | the `ldeck draw ...` round; the card's charge line | v4.7.634 (card rules) | achaea-cards subagent |
| 25 | Icosse in the tower (`bash cards icosse on`): drawn when a big blow comes (hit-and-run room, outpaced reflection) and no bloodshield is ready; whether our next attack ends a card reflection | the draw round; the reflection line | v4.7.634 (card rules) | achaea-cards subagent |
| 26 | A joker in the tower: with Matic (or Icosse) wanted by the tower card round and at 0, and Alcibiades (or the boulder) shown by `ldeck list` this session, the round sends `ldeck draw alcibiades matic`; capture the answer line and that Matic is drawn after it. After the refill Matic still waits its own 45 s gap from its last draw or refusal (left as is): see whether that wait costs a Matic in the fight | the `ldeck draw alcibiades matic` round; `[bash] JOKER -- Alcibiades gave Matic one charge` | v4.7.634 (card rules) | achaea-cards subagent |
| 27 | Reckless Rage in a wade: with the boon claimed, a shield-safe or critical moment shows "Reckless Rage: a shield does nothing" and the escape ladder leaves; no `touch shield` and no bloodshield is sent. Also capture once whether `touch shield` raises a shield under the boon at all (if it does, the fix is too strict) | the stand refusal echo; the decision log; a `touch shield` answer line | v4.7.635 (wade fixes) | achaea-cf |
| 28 | A leg tumble whose leg mends while we are off balance: the move watch sends the move again as `leap <dir>` (or the mountjump), once | the queued `stand/leap <dir>` after the leg's cure line | v4.7.635 (wade fixes) | achaea-cf |
| 29 | Runewarden, rage under the gear floor (40) while DYING FAST or at the escape line: `bulwark` goes out at 28+ rage | the BULWARK line; the decision log row | v4.7.635 (wade fixes) | achaea-cf |
| 30 | Two Handed `sr` in a group fight: the round order (disembowel/bisect/raze, prone -> IMPALE, 6 tendons -> DEVASTATE + UPSET, broken leg -> UPSET + head, then 1 skull, 1 ribs, one leg with SPEED) and the `[2H] group: ...` echo | the `[2H] group:` echo; the decision log rows | vNEXT (Two Handed `sr`) | rw2h-group subagent |
| 31 | FALCON SLAY: trigger 301's line ("Through the bond with your falcon, you ask it to attack X.") is the game's answer to `falcon slay X`, and sets `falconattack`; one slay per target; capture the answer once | the 301 line after the round; no second `falcon slay` | vNEXT (Two Handed `sr`) | rw2h-group subagent |
| 32 | FALCON SLAY's cost and queue: what balance or equilibrium it uses when it follows ENGAGE (2.50 s of equilibrium, ABADMIN), and whether it waits in the equilibrium queue. If it waits, the next round's `queue addclearfull` deletes it, and `falconPending` then blocks a resend for 10 s | the slay's game line, or none, after a round that sent `;engage X;falcon slay X` | vNEXT (Two Handed `sr`) | rw2h-group subagent |
| 33 | The falcon's refusal line when we have no falcon (no trigger reads it today: each round then says "waits for the game's answer" for 10 s and sends again); and whether the falcon keeps attacking after its target dies | the refusal line; the falcon's lines after the kill | vNEXT (Two Handed `sr`) | rw2h-group subagent |
| 34 | Our UPSET line reaches trigger 602 (now in the always-on "Classes Other" folder) in a fight, also after a prompt: the target is marked prone and, with party relay on, `pt <t>: prone` goes out | the `pt <t>: prone` line; `tAffs.prone` | vNEXT (Two Handed `sr`) | rw2h-group subagent |
| 35 | Our IMPALE (trigger 552) sends `pt <t>: impaled` with party relay on, for our target only (any class whose impale shows that line) | the `pt <t>: impaled` line | vNEXT (Two Handed `sr`) | rw2h-group subagent |
| 36 | A leader's target call during a PERCEIVE: the next `sr` drops the old wait and perceives the new target at once | `battlefury perceive <new>` right after the call | vNEXT (Two Handed `sr`) | rw2h-group subagent |
| 37 | BISECT never fires on a new target after the old one was assessed at 20% or under (the reading must name this target and be at most 8 s old) | the decision log's `bisect` skip row (names the reading's target and age) | vNEXT (Two Handed `sr`, also `zz`) | rw2h-group subagent |
| 38 | Alchemist `sr`: the queued entries fire in order on one tick (temper, then truewrack, with no wait), and in a shield round the truewrack waits for equilibrium after EDUCE COPPER | `Running queued free command:` rows after one `sr`; the temper and ripple lines; `Balance used` | vNEXT (Alchemist group round) | group-alch subagent |
| 39 | Alchemist: capture our INUNDATE line (trigger 447's pattern `^You inundate \w+'s <humour> humour(.+).$` is not captured); until then the run line counts it (decision log GUESS) | the line after `Running queued free command: INUNDATE` | vNEXT (Alchemist group round) | group-alch subagent |
| 40 | Alchemist: does `evaluate <target>` cost equilibrium on our seat (ABADMIN 30 says 1.00 s; another player's log shows its own recovery line and no `Equilibrium used`)? Also capture the per-humour line of EVALUATE | `Equilibrium used` after EVALUATE; the lines after "Looking over <t>, you see that:" | vNEXT (Alchemist group round) | group-alch subagent |
| 41 | Alchemist: the size of the balance penalty for wracking an untempered humour (asthma on phlegmatic 0) in a TRUEWRACK | `Balance used` after `truewrack <t> asthma sensitivity` with no phlegmatic temper | vNEXT (Alchemist group round) | group-alch subagent |
| 42 | Alchemist: how long a temper lasts on a target, and whether the attacker sees a line when it fades (the tracker does not model fading) | EVALUATE after 30 s with no temper | vNEXT (Alchemist group round) | group-alch subagent |
| 43 | Alchemist: AURIFY on a target at 60% or under health and mana: the success line and the refusal line | the AURIFY answer | vNEXT (Alchemist group round) | group-alch subagent |

## Done

| # | Check | Evidence | Release |
|---|---|---|---|
