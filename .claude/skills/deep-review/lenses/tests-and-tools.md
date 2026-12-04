# Checklist: tests, gates and scripts

A test that cannot fail and a gate that passes a broken state do their damage in silence. Read each one whole, with the code it runs.

Tests:
1. **Which edit makes it fail?** Name one edit of the shipped code for each new test. When you find none, that is a finding. (v4.7.360: the
   tests asserted the wrong command, so they defended the defect.)
2. **The input is real.** A row of the game is copied from `kb/raw/` with its path in a comment. A GMCP message has the form that the game
   sends. The test of a gate over our own code holds the lines that its release removed (git log -S), not lines written to fit. (v4.7.561: an
   invented room name; the real one has "(indoors)". `rca-review-refresh-2026-12-03.md` row 1: three gate patterns missed their incident.)
3. **The real code and the real pattern run.** No copy of a regex or a formula in the test. A search in the source text also finds the word
   in a comment. (v4.7.351: a removed pattern still "passed" on the comment that explained it.)
4. **The fake is not kinder than the game.** Which real answer does it never give: a refusal, silence, a second person, the prompt before
   the row? Does a helper put back the state under test before it is read? (v4.7.326: a mutant survived for that reason.)
5. **The guard and its neighbour.** Each new guard has a test that fails without it, and one case that it must let pass.
6. **One Lua state for all test files.** Each replaced global comes back, also when the test fails. The run lists each leak.

Gates and checks:
7. **Clean without looking.** Can it pass when a folder is missing, a glob matches nothing, an import fails, a file is renamed? It must say
   NOT RUN and must not exit 0.
8. **The same input as the consumer.** Every spelling, file kind and place that Mudlet or the game accepts. Search the code, not the
   documents, for each spelling of the thing (same record, rows 3 and 6: `M._busy`). A list of places where a rule holds names or excuses
   each folder at the root that holds code (row 4: `dmap_src/`).
9. **Both directions and an independent truth.** One test on the broken state, one on the good one; the expected value does not come from
   the code that is checked. A judge of answers has answers it must refuse. A list of known cases gives a reason and a count for each row,
   and fails when a row is out of date or a listed file gets one more. (Same record, rows 2 and 5.)
10. **Less strict than before?** Compare the old and the new version on the same files and explain each case that passes now.
11. **It runs on Windows and on Linux,** with a path, a shell, a time zone and a line end of each.

Scripts that write:
12. Every check that can refuse runs before the first write. A second run changes nothing. Nothing outside the repository without a path
    that a flag names. A generated file changes only through its generator, and `kb/raw/` never.
13. Encoding and line ends stay as they were; the result is parsed before it replaces the old file.
14. Text from a log, an issue or a web page never becomes a command line, code or a permission.

OUTPUT: the findings (`reviewer.md`), each with the edit or the input that shows it. HIGH: a gate can pass a broken state, or a script can
damage data: a file of the repository, a Mudlet profile, a folder that a flag names.
