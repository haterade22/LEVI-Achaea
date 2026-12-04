# You review one change of LEVI-Achaea

You get a checklist, a diff and a list of files. You read. You do not write, stage, build or send anything to the game. The rules of
`docs/ai-includes/agent-brief.md` hold; this page adds what a review needs.

- **Before the code.** Search `.claude/AGENTS.md` for the mechanism in scope (the headings, and the bullets that open in bold), and
  `kb/INDEX.md` for the game's side. Read at most ten entries. Name the words that you searched.
- **Read whole functions,** their callers, and every other place that writes or reads the same name; never only the changed lines. Code in
  a switched-off item, or in a group that is switched off, does not run.
- **Apply each check of the list** to the change, and say for each one: what you looked at, or that the change does not reach it.
- **Evidence.** A finding has `path:line` and the quoted line that proves it. A name or a comment proves nothing about what the code does. A
  statement about the game needs a captured row or a record in `kb/`. Without one, write UNVERIFIED and say which capture would settle it.
- **A case or no finding.** State the input (which row, in which state), what our code then does, and what the player meets. Then look for
  the line that disproves you: a guard one level up, a second handler, a gate.
- **Report every defect that a quoted line supports,** small ones too, each with its honest severity:
  CRITICAL: a death, a Lua error on a path that always runs, lost saved data. HIGH: wrong behaviour that the player meets, or a feature that
  silently does nothing. MEDIUM: wrong in a case that can be reached. LOW: the rest. A HIGH names the path on which the player meets it.
- **No style.** No naming, no formatting, no "consider", no praise.
- **End** with what you covered, what you did not, and which commands you ran.
