# Magi bashing decisions, reviewed against the logs (2026-12-04)

The maintainer, 2026-12-04: "look at the class, the class bashing logic and review the logs to determine did we
make the best decision in this situation, if not, how do we build it to be a smarter, more effective, efficent
logic". A read-only review read three wades (2026-12-03 morning on v4.7.563, afternoon on v4.7.584, 2026-12-04 on
v4.7.602), their decision files (`<profile>/decisions/`), journals (`<profile>/wades/*.jsonl`), `.wades/wades.db`
and the death screen logs. Every finding was traced to code that v4.7.602 still had. Timings: BASE = AB/wiki,
OURS = our logs (our equilibrium is base x 0.85, `kb/mechanics/balance-and-queueing.md`).

| # | Finding | Cost in the logs | Status |
|---|---|---|---|
| 1 | Bravado's "perpetually reckless" is not read as a permanent affliction (`M._permanentAffsFrom`, 004:2166, matches only "permanent <aff>"), so each recovery waits about 10.6 s for recklessness to clear (`S._blockingAffs`, 009:358) | 10 recover/go-back pairs in ripple 45: 114 s of 307 s | Built (v4.7.606): "perpetual" is read as permanent (`M._permanentAffsFrom`); the cure order no longer moves recklessness to the top under Bravado |
| 2 | Hot Springs waits for "75% or lower" while recklessness shows 100% (`ataxiaBasher_magiHotSpringsHeal`, 001:3840) | 41 rows; the heal ready and unsent for the 52 s before the boss | Built (v4.7.606): while health is hidden, Hot Springs is due after any hit or burn in the last 30 s; the health estimate (`basher/018`) feeds every health read of the basher and the tower |
| 3 | A reflection stand stops at its heal line, then the 8 s "dying fast" memory (`S._dyingFast`, 009:3329) fires a panic tumble at 80-100% health | 20 of 53 panics in wade 195 within 0.5 s of a stand stop; 258 s of cycles | QUESTION for the maintainer: two rules meet ("stand and heal" against one hard hitter; "dying fast -> leave") |
| 4 | DIAGNOSE replaces a round every few seconds when 2+ afflictions are unknown (001:299-309, 3 s re-arm); SSC cures hidden afflictions anyway | 294 rounds on 2026-12-03, 15% followed by a class cure within 6 s; about 250 s of equilibrium | Built (v4.7.606): the cause was the next round's `queue addclearfull` deleting the queued DIAGNOSE (284 of 294 picks); now one per 8 s, only when the answer can change the class cure or the lock stage, and the rounds hold for the answer (`ataxiaBasher_diagnoseAsk`, `basher/001`). The class-cure share was 6%, not 15% |
| 5 | In recovery and funnel waits Hot Springs waits for 75% while the recovery waits for 85% or 95% (001:3842 via `S._hotSpringsWait`, 009:3191) | 16 spans at 76-84%, about 120 s | To build: heal below the recovery's own target |
| 6 | Under the Iceproof affix ("All cold damage you deal is reduced by 33%") the default hit stays the cold staffcast (horripilation, 002:3462); the Blademaster already switches type (`M.damageNulled`) | 216 horripilation picks in 4 Iceproof ripples | QUESTION, game facts missing: the staff's crystals (`PROBE staff569815`) and one scintilla staffcast's damage next to a horripilation |
| 7 | A class-cure bloodboil at 90%+ health spends the Hot Springs clock | 49 such cures; in 6 the heal was wanted within 30 s and its clock was spent | To build, small: hold the cure at high health while the heal clock is free, unless 4+ afflictions or a lock affliction |

What the logs lacked (now or soon recorded): real health while reckless (the Bravado fix adds the estimate to the
decision facts), what each DIAGNOSE revealed, whether a stand cast a reflection before it stopped, the ripple number
on each decision row (the wade database now joins rows to ripples by time: `tools/wade_db.py`, table `decisions`).

Not covered by the review: the explorer's walking time ("no target here", 2,300 s and 4,739 s of the two 2026-12-03
logs), pull-cycle kill rates, the live game.
