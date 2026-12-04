# Checklist: a row of the game, and what we do with it

Covers trigger patterns, GMCP handlers, decoders and parsers. Before you read the code, put a real row beside each pattern that the change
adds or edits: copied from `kb/raw/` or a log in `kb/raw/logs/`, with its path. A pattern without a captured row is a finding, unless the
code says that the row is not captured and what happens when it never matches.

1. **Run the pattern on the row,** with its type: 0 a part of the row, 1 a regex, 2 the beginning, 3 the whole row exactly. Then the other
   wordings: with and without `(indoors)`, a number, `(ECHO)`, a title, a plural, him, her and it. (v4.7.562: the game sends `burning (2)`,
   we read "burning2"; the salve triggers fitted 0 of 312 rows.)
2. **Rows, not lines.** Since v4.7.441 we send `CONFIG SCREENWIDTH 0`, so the game sends each line whole: this check is defence in
   depth for a width other than 0. Never cut a working whole-line pattern to its first words: the game names a victim late in a
   denizen's line, and the short phrase also matches a hit on a groupmate (v4.7.611 put 10 such patterns back). With a width other
   than 0, the game breaks a line at 119 to 124 columns. `tools/check_wrap.py` finds a pattern that can never fit; it does not
   find a short piece that the break can cut. Where does the piece begin with the longest name? (v4.7.351: a piece that began at column 88
   never matched, and each room cast its summon twice.) `src_new/tests/test_trigger_wrap.lua` wraps known lines.
3. **Whom does the row name?** Us, our target, a bystander, our pet, a target of somebody else. The handler checks it (`isTargeted`) before
   it writes. `gotAff` writes OUR afflictions, `tarAffed` the target's. (v4.7.470: a bystander's focus started the target's clock.
   v4.7.479: 18 refusals "not here" counted as "the target left".)
4. **Who else reads this row?** Search its words in `src_new/triggers` and `src_new/aliases`. Two active items with the same row both run.
   Does one of them delete the row, or count the same event? (v4.7.456: each call of the party leader ran twice.)
5. **Does the item run at all?** `isActive` in its header and in each `_groups.yaml` above it (a script: `reviewer.md`); no class or setting that is never true.
6. **What arrives first?** GMCP can come before its text, the rows come before the prompt, and `tempTimer(0)` after both. Does the handler read a
   value that a later row or event writes?
7. **`matches` belongs to the running callback.** In a timer, a closure or an event handler it holds another row: copy the capture into a
   local first. `command` is the last line that was typed, not the last that was sent. (v4.7.558: a jump in the direction of the
   last typed word.)
8. **Lua 5.1.** A capture is text: `"5" == 5` is false, and `3,522` is no number. `0` is true. `a and b or c` gives `c` when `b` is false.
   `string.format("%s", true)` raises. `A or B and C` without brackets. (v4.7.451: any damaged right arm sent the special case.)
9. **A list on several rows.** What starts and ends the capture? What with an empty list, a row of another system in between, a cut row, a
   pager, and a game that never prints the end? (v4.7.433: the capture ended only after silence and took 2659 rows of a fight.)
10. **Events.** The exact event and not its prefix; a reimport registers it once; the payload can be nil or belong to the old room.
11. **A gag or a highlight** leaves the rows that another trigger or the player needs. (v4.7.515: every answer to a lost escape was deleted
    from the screen.)

OUTPUT: each pattern or handler with its captured row and MATCHES, DOES NOT MATCH or NO CAPTURE; then the findings (`reviewer.md`), each
with the row that proves it and what the player meets; the test uses that row.
