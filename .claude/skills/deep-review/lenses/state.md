# Checklist: what we believe, and the line that says so

Most defects of this repository are a belief that the game never confirmed, or that outlived its reason. Take each value that the change
writes or reads and that says something about the game: a flag, a count, a clock, a cooldown, a list, a room. Fill the table first; the
empty cells are the findings.

| value | set at | the game's line or GMCP event behind it | taken back at (refused) | cleared at | read at |

1. **The write sits on the game's answer,** not where the round is built or the key is pressed. A confirmation, a refusal and a lapse each
   have a handler, and the refusal takes back what the send assumed. (v4.7.595: a boon counted at the send; the game refused it, and we
   "held" a boon with its immunities.)
2. **What else prints that line?** A refused command, another cause, or the moment before the effect. A clock starts on the line that only
   the real event prints. (v4.7.541: the cast clock hung on a line that does not prove the cast.)
3. **One event, one recorder.** The game often prints two rows for one event, and GMCP reports it too. Find every handler that counts it.
   (v4.7.430: one mending, two rows, two burns gone.)
4. **One fact, one source.** Two variables for one fact drift. Name the newer one and who still reads the other. (v4.7.594: the escape read
   its own note of the way back while the map knew the way: 21 of 24 "no route" lines came during a pull.)
5. **Names that meet.** Search each name, key and text value in scripts, triggers, aliases and string callbacks. Is there a writer that
   runs? The same spelling, capital letters and type (number or `true`)? A field that nobody writes is nil, and its guard then always or
   never lets pass. (v4.7.479: `tarClass` had no writer, so the class gate always said yes.)
6. **Every end of its truth clears it:** the ripple, the wade, the room, a new target, the kill, our death, a class change, a logout, a
   reimport. Name which of them end this value, and the line that clears it there. The tower uses room numbers again in later ripples.
   (v4.7.597: each affix stayed on for the whole wade; a false Prey refused 123 retreats in one ripple.)
7. **The game's full list replaces ours.** What the list does not name goes away; an empty or cut answer changes nothing. (v4.7.488: a scan
   left the old partner of an earring in the table.)
8. **No answer is its own case.** nil, 0, an empty table, a timeout, a blackout and "not known yet" each take which branch? (v4.7.566: one
   SURVEY with no answer counted as "we left the tower" in the middle of a fight.)
9. **A value that the game falsifies.** Recklessness shows full health, and a NUMB hides damage. A safety decision reads
   `ataxiaBasher_safeHp` or says why not. (v4.7.506: 15696 on the prompt, about 2743 real.)
10. **The change wakes code.** When an input that was dead now works, each consumer runs for the first time: read them all. (v4.7.562: the
    stack decoder; the rules behind it needed three corrections.)

OUTPUT: the table; then each finding as `path:line`, the quoted line, the case (what the game prints, what we then believe, what we do),
severity, the smallest correction, and the test that fails without it. Name the checks that the change does not reach.
