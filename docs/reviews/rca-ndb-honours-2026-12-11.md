# Root causes: the NDB HONOURS lines, first cut of v4.7.656, 2026-12-11

For the next refresh of the checklists. The change was the branch `ndb-honours` (four triggers for the HONOURS lines
that the game added on 2026-12-11). One outside reviewer (Gemini) read it before the push; Claude confirmed each finding
at its line. The fault was corrected before the push and reached no player.

| # | Severity | What was wrong | Why it was missed | What prevents it now |
|---|---|---|---|---|
| 1 | HIGH | The class from HONOURS went into `class` and into a second field `honoursClass`. The API answer (`006_ataxiaNDB_Success`) rebuilt `class` from its own value with `:title()`: a blank API class became `Unknown`, a dragon became `Silver dragon`, so the HONOURS class was lost and `honoursClass` was never read | The author kept the HONOURS-only fields across the API answer, but treated the class as an API field. No test sent an API answer with a blank or a race class after an HONOURS | One spelling for both sources, `ataxiaNDB_honoursClass` (`003`): `Dragon`, `Airlord`/`Earthlord`/`Firelord`/`Waterlord` as the class lists use, other words capitalised. A blank API class keeps the class we have. `honoursClass` is gone. Test: `test_ndb_honours.lua`, "an API answer: a blank class keeps the class we have, a dragon is Dragon" |

## Why each checklist missed this

`state.md` asks who writes a value and who reads it. Two writers of `class` (HONOURS and the API) with two spellings
is that question; the author answered it for the new fields and not for the old one that the change also wrote.
