# RCA: remweap armour and the end of an empowerment (v4.7.649), 2026-12-10

Codex wrote the change from the maintainer's screen and our live probes of 2026-12-10; Gemini reviewed it. One HIGH was
confirmed at its line and fixed before any push, with a test that fails without the fix. The Opus checklist reviews did not run
(the outside-model mode of 2026-12-09: outside models do the first share, Claude checks each claim at its line).

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | The armour probe step ended only on "It will reset to you." An armour that does not reset prints no such line, so the probe timed out and `R.finish` stopped the whole job, the weapons too: the fault the maintainer reported ("the system just stops and doesnt continue onto the next weapon") in a new place | The only armour capture was our own fullplate, which resets; the test drove that one shape | The armour probe's timeout decides on what it saw: a months line or a verify probe decides; a probe with no answer leaves the armour alone and the job goes on. Tests: "armour that does not reset ...", "armour with no probe answer at all ..." |

Also fixed: `No items were shown.` now ends `ii armour` (MEDIUM); the probe's prompt trigger is killed at a step end and at
`remweap stop` (MEDIUM); the changelog named a generated kb file that the change must not edit (MEDIUM); the worn-row pattern
takes letters then digits only, and a stale colour tag (LOW). Open, LOW: a reload of the script in the middle of a job runs the
old closures until the job ends.

Lesson: when a step waits for one game line, ask which items never print it. A timeout that stops a whole job is right only
when nothing after the step can still be done safely.
