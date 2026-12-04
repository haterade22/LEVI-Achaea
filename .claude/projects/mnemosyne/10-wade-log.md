# The wade log and the wade analysis

The maintainer, 2026-12-03: *"I want a system to track our wades, our race, stats, class and tracks the boons selected,
tracks how many levels we got through, what did we die on (ripples), what did we die to? [...] We need to keep this in a
database locally [...] This process/system should be as automatic as possible and even on a timer to conduct analysis every
maybe 1 to 2 days automatically conduct analysis and recommend better solutions either to our system, our boon selections,
we died to this mob every time and maybe we need a different strategy."* And: *"when we die in the wade [...] automatically
capture the log from mudlet and then analysis why we died and fix the system. Automatic as possible."*

Four parts. Nothing has to be started by hand, except the release of a fix.

| Part | Where | What it does |
|---|---|---|
| The recorder | `mnemosyne/020_Wade_Log.lua` (global `ataxiaWades`), in the package | Writes facts, one JSON row per event, to `<profile>/wades/<start>.jsonl`. Concludes nothing |
| The database | `tools/wade_db.py` | Joins the rows into wades, adds the older history (`mnemosyne_history.lua` and the season archives `mnemosyne_archive_s<N>.jsonl`), writes `<repo>/../.wades/wades.db` (SQLite, beside the worktrees, outside git). Always rebuilt from its sources |
| The analysis | `tools/wade_stats.py`, `tools/wade_report.py` | The numbers, the advice, `report.html` and `insights.json` in `<profile>/wades/`, and a review by Claude |
| The deaths | `tools/wade_death.py` | For each death: its log, the cause against our code, and, when our code can be better, a tested fix on a local branch |

## Commands

In the client: `wadelog` (is it recording, which file, how old is the analysis), `wadelog report` (opens the page in the
browser), `wadelog advice` (the advice again), `wadelog on` / `wadelog off` (saved). It is on by default and needs no
tracker token.

In the repository:

```bash
python tools/wade_report.py                  # rebuild, write the report, print the advice
python tools/wade_report.py review           # the same, and ask Claude now
python tools/wade_report.py deaths           # the same, explain each new death now, and make one fix now
python tools/wade_report.py done 2026-12-03_141240 "v4.7.587: ..."    # the change that this death asked for is released
python tools/wade_report.py fixes off        # the timer explains deaths, and changes no code
python tools/wade_report.py reviews off      # the timer asks Claude nothing at all (the report goes on)
python tools/wade_report.py install-task     # the Windows task "LEVI wade analysis"; remove-task takes it away
python tools/wade_db.py sql "select class, count(*), avg(last_ripple) from wades group by class"
```

The task runs `wade_report.py auto` of the MAIN checkout every 15 minutes. Most runs find nothing to do, and end in a moment without a
word. A new death is explained at once. When the log has new rows, only the numbers are made again (2 s, no word in `auto.log`): the boon screen
has the counts of the running wade, and the advice is not said again. The report is made once a day, from 07:40 on (`install-task --at`). The review is made when the
last one is two days old AND the log has three more finished wades. What a run did is in `.wades/auto.log`; the reviews are in
`.wades/reviews/`, the last one also in the report. One run at a time (`.wades/lock`).

## What comes back into the game

`020` reads `insights.json` (at most once in five minutes):

- the advice, once per new report, when a wade starts;
- `your wades: ...` under an option of the boon screen. Three kinds:
  - `confusion came in 2 of 40 recorded ripples (5%), 9 times`: how often the tower gives us what an immunity boon stops (below). It is shown
    from 10 recorded ripples on, and **from 30 ripples of 3 wades on it is scored** (the wades since v4.7.600: the ripples of one wade are one tower,
    not a sample of it): the +8 for a new immunity is multiplied by the rate / 20%, at least 0.25 and at most 1.5 (`immunityShare` and its neighbours
    in `M.BOON_WEIGHTS`, 014). An immunity to an affliction that a BOON of this run gives us for good (`M.runPermanentAffs`, 004: Outlaw after
    Corrupted Mind) does not use the rate: it gets `immunityEndsPermanent`, 35, the same as the charge for taking that cost (v4.7.600). An affix's
    permanent affliction (Outcast, Tenderised Flesh) is left out: the affix ends with its ripple. NOT SEEN LIVE: that an immunity claimed later ends
    a permanent affliction that we already carry. The class cure assumes it too (v4.7.495). To settle it: hold Corrupted Mind, claim Outlaw, and
    read guilt in the prompt through the next ripple;
  - `fire was 17% of the damage that we took from ripple 1 on (46 ripples), a whole health bar in 5 of them`: how much of our damage a resistance
    type is (`damage_types` in `wade_stats.py`, v4.7.600). Each ripple counts in health bars of its wade, so a heavy ripple weighs more; unblockable
    and raw damage count only in the total. It is shown from 10 recorded ripples on, and **from 30 ripples of 3 wades on it is scored**: the per-% weight of a
    resistance or a weakness is multiplied by the share / (1/3), at least 0.25 and at most 2.0 (`resistShare` and its neighbours). Three types of
    a third each make all damage, so the scale stays that of `resistAllPerPct` (3). There is one row for each start ripple (1, 11, 21, 31); the screen
    takes the deepest one at or below its ripple that has 30 ripples of 3 wades, because a boon taken now pays from now on. The share is what came
    through our resistances: a resistance that we held makes its type look smaller, and 014 also cuts a type that we resist 30% or more
    (`resistSaturated`), so such a type counts low twice;
  - `they end 24% MORE often for each "..." boon that you hold`, or `... while you hold it`: only with a verdict (below). It is shown and **not
    scored**: a link in our own data is not a proof of a cause;
- one line at `GO!` when the wave that comes has killed us before;
- what killed us in the last death, what we can do, and whether a fix is ready: once, at the next boon screen or start, never in a
  fight (`news`). `wadelog advice` says it again.

## A death, from the log to a fix

1. **The log.** Three seconds after a real death, `020` saves the text of the main window from the last `GO!` (at most 4,000 lines), with
   the clock time of each line, in `<profile>/wades/deaths/<date>.txt`. The death row names the file. Channels, tells and shouts
   are left out: they are other people's words. A line that a denizen says stays. The newest 200 logs are kept.
2. **The cause, for every death.** "The limit should be 1, we should investigate every death and understand why it happened, how do we improve?" (the
   maintainer, 2026-12-03). So there is no number for each day (until then 4 in 24 hours, and the fifth death of that day was not examined).
   `claude -p` gets the log, the recorded last 30 seconds, the boons, the affixes, the decision log, the way to this fight (`way` in `wade_death.py`: the last
   boon screens with what was offered and taken, the last ripples, the damage types of this ripple with the boons against them, what this ripple and this
   killer did in our other wades), and the verdicts of the earlier
   deaths. It can read our code and do nothing else. It writes the time line, the first moment where another choice would have
   saved the wade, the code that made the choice (`path:line`), and one `VERDICT` line: the cause, its kind (`code`, `tactic`, `boon`, `player`,
   `chance`), whether a change of our code would help, and `improve`.
   - **`improve` is never empty**: one to three changes, each with who makes it (our code, a boon pick, the player) and a proof (a time or a
     number of this log, or "not proven" and what to measure). An answer without one is no answer. `chance` needs numbers that show that no choice in
     the ripple would have saved us; its improvement is then before the fight.
   - A call with no answer (a usage limit) is made again after 1, 2, 4, 8 and 16 hours. A death that is not explained says why in the report. A log that is
     older than 14 days is explained only with `tools/wade_report.py deaths`, so that a lost `state.json` does not start 200 calls.
   - **Where to read it:** the report, "Why we died, and how we improve": first the changes, with the number of deaths that each one covers (an explanation
     repeats the text of an earlier change word for word when it would have helped too), then each death. In the game, the cause and the changes of the last death
     (`wadelog advice` says them again). The whole text is in `.wades/deaths/<date>.md`.
3. **The fix.** Only when a change of our code would have helped, it breaks no rule of the maintainer and no earlier fix covers it. It waits until
   the wade log was quiet for 10 minutes, because the tests take the processor. A second `claude -p` edits a fresh worktree
   (`lv-auto-death-<date>`, from origin/main). It has no shell, no web and no MCP. The tool then checks:
   - only files of the package, its tests and its documents changed (`ALLOWED`), and no added line reaches outside the client (`OUTSIDE`);
   - the new test passes with the change and FAILS without it (the tool puts the old code back and runs it);
   - `tools/ci_local.py` says "Ready to push: YES".

   What fails goes back with its output, at most twice. What passes is one commit on the local branch `death/<date>`; the worktree is deleted. What
   does not pass is thrown away, and its diff is in `.wades/deaths/<date>.failed.diff`. With three fixes waiting, no more are made.

**It never pushes and never releases.** A release goes to every player, the log holds text that the game and other people wrote, and a wrong
escape rule costs a wade. That step is one sentence of the maintainer: "release the wade fixes".

### Release a fix

For the session that gets that sentence:

1. `git branch --list "death/*"`, then for each: read `.wades/deaths/<date>.md` and `git show death/<date>`. The commit message is the writer's own
   claim: read the changed function and the rule comments around it, and the log (`<profile>/wades/deaths/<date>.txt`) at the cited times.
2. Two fixes for one cause, or a fix that fights a rule: take the better one, or none. Delete the branch of a fix that you do not take.
3. In your own worktree: `git cherry-pick death/<date>` for each one that you take, correct the document that the message names, then the normal
   release (version, change log, full check, push, tag: `docs/ai-includes/git-and-release.md`).
4. Read the list "Why we died, and how we improve" in the report. An `[open]` change of our code has no branch: the tool could not prove it with a
   test, or a rule of the maintainer is in the way. Examine the first ones (they cover most deaths), make those that are right, and ask the maintainer
   about a rule. After the release, close each one: `tools/wade_report.py done <date> "v<version>: <what>"`. Do the same for a change that you made outside
   this list, because a later analysis reads what was released.
5. `git branch -D death/<date>`. When the branch is gone, the game stops to say "a fix is ready", and the state of that fix is `done` (`settle`): a later
   death knows that the change was released or dropped, and the analysis reads the code that is there.

The first run (2026-12-03) explained the three deaths of one wade. It made one fix (one silent SURVEY is not "we left"), which is in v4.7.566
after a review: the review corrected one comment and no code. From the third explanation came a second fix, made by hand.

## The rows

The list of rows and fields is in the header of `020`. The points that are not visible there:

- **One wade can be several pieces.** A pause, a restart of the client or a missed start line cuts it. The recorder does not
  try to join them: a wrong join there would be in the record for good. `wade_db.continues` joins: a piece goes on with
  the open wade when its first ripple is not below the last one (and is above 1, unless we paused on ripple 1).
  Without a start line only a WADE STATUS row with a lower number opens a new wade; any other row can only be late.
- **The end.** `died`: an end line within 120 s of a recorded death. `left`: an end line without one. `not seen`: the next
  wade began and we saw no end. `open`: the last wade, still going. A death that costs a life and not the wade is a row in
  `deaths`, and the wade goes on.
- **"mnemosyne left" with no end line is in doubt for 120 s** (`R.LEAVE_WAIT`), except after a pause. The basher can be wrong in the middle of a
  fight: on 2026-12-03 a SURVEY that we sent while stunned had no answer, the tower flag went off, and a manifested nightmare killed us
  45 s later. In that time hits and a death still go into the wade. If nothing comes, the ripple ends at the moment of the event.
- **A death is read at the slain line and written when it is real.** Trigger 007 can hold a death for the Wrath and
  Righteousness save (`S.deathHold`). GMCP comes before the text, so at the line the room can be empty already: the denizens and
  afflictions in the row are the snapshot of the last hit. The row has the last 30 s: hits with their lines, health, and
  each choice and refusal of the swarm ladder (`S._why`, also with `why off`), with the first and the last time of it.
- **A claim counts when the game confirms it** ("A fulgent eddy falls still."). The sent command alone is `ok: false`.
- **The number of WADE STATUS moves on at the boon screen.** A reroll or a second pick after that has the next number and still belongs to the
  ripple that was beaten. `at` on a screen and on a claim is that ripple (0 at the start of a wade). With no tracker token nobody asks for
  the status there, so `GO!` counts up by itself and the next status corrects it.
- **Only a ripple that we stood in counts** (`apply_row`: a `rip` row, a death, a status after `GO!`). `wades.last_end` says what became of the last
  one: `lost`, `beaten`, or nothing (WADE LEAVE in the middle, an end that we did not see, a wade that goes on). Only `lost` is a failure.
- **Limbs.** `parry`: the parry line. `aim`: a hit with limb damage that we did not parry. `broke`: "Your left leg breaks with a loud crack.", which
  venoms and bites also cause. `through`: `aim` or `broke` on the limb that we were parrying at that moment.
- **Afflictions** (`aff`, since v4.7.572): `[landed, stopped, seconds]` for each. Landed: the game's own list (GMCP `Char.Afflictions`), so also what a
  DIAGNOSE finds. Stopped: "Your immunity shields you from haemophilia." (trigger 124). One line of that kind has no name in it ("...from that which would
  bring you harm."); it is `not named`. Seconds: how long we had it in this ripple. One that was there at `GO!` has seconds and did not land: a boon's
  own permanent affliction never counts as the tower's. A higher stack ("burning (1)" goes, "burning (2)" comes) is not a new one. `hid`: venoms with
  no name ("You are confused as to the effects of the venom."). A row without `hid` is from an older client, and is not in any rate.
- **Who hit us** is the one denizen that the line before `Health lost:` names (`ataxiaBasher_shieldHitWho`, the shield
  ledger's own reading). With none, the line itself is the source, with `~` before it and the digits masked: room
  hazards and affixes show up by name that way. When that line is our own text (the prompt, an echo), the database says `not named` (`OURS` in `wade_db.py`).
- **Between the boon screen and `GO!`** nothing is counted for a ripple.
- **STAT** is sent once in ten ripples, after `GO!`. It is the only command the recorder sends, and it costs no balance.
- **The fault rule.** Each entry runs in `pcall`, so a fault never reaches the fight. It costs the row that it hit and is said ("it goes on after a fault in ...");
  the fifth one in a session turns the recorder off (`R.MAX_FAULTS`), until a reimport or `wadelog on`. Until v4.7.579 the first one did, and the wade of
  2026-12-03 has no fight rows for the ripples 7 to 15. After a stop the old ripple number is forgotten: picks wait for the next WADE STATUS.
  Session state is `ataxiaTemp.wadeLog`; saved is only `ataxia.settings.wadelog = { on, seen, news }`.
- **A partial ripple** (a reimport in the middle) keeps its hits and kills, and is in no rate. One with no fight at all is a boon screen: only "beaten" counts.

## The old wades (before 2026-12-03)

The run history has each boon offered and claimed since July 2026. It is in two kinds of file.
`mnemosyne_history.lua` (007) holds the runs that are not archived yet, normally the current run.
`mnemosyne_archive_s<N>.jsonl` holds the closed runs of season N, one block for each run, and it only grows.
`wade_db.read_archive` and `combine_history` join them: a run with a complete archive block comes from the archive only.
`wade_db.history_wades` makes wades of the result, and the two sources do not overlap (`cut`).
Each wade has a season: the season of its run, or 2 when the run has no season. It is `wades.season`.
The boon statistics of the report cover the current season only, from 20 finished wades of it on (`wade_stats.analyse`, `season`; `MIN_SEASON_WADES`). The parries use the current season without that minimum.
`tools/boon_facts.py` lists where the code names a boon. What the old data cannot say: **why a wade ended, what killed us, times and stats.**

- **Class and race are inferred** from boons that only one class or race gets. The tracker's public list
  (`/boons/export`, read once, then kept in `.wades/boons_export.json`) says which classes each boon was offered to.
  `wades.class_src` is `log` or `boons`. 189 of the 193 wades got a class.
- **The ripple of a claim changed its meaning.** The screen after ripple n has the stamp n. Its claim has n in the oldest runs
  and n + 1 in later ones, because the number had moved on by then. `history_wades` finds out which of the two a run uses.
  In the database `offers.ripple` is the ripple that was beaten, and `boons.ripple` is the first ripple faced with the boon.
  The screen at the start and the screen after ripple 1 both have the stamp 1.
- Hours, kills and gold per class come from the experience database of the client (`Database_expdb.db`, rows with an empty
  area name). Its experience column is wrong for tower visits and is not used.

## The numbers, and what they do not say

- **Class.** The depth of a wade, corrected for the trend over time, and pulled toward the average as much as the class has
  few wades (empirical Bayes). The range is 80%. We did not choose a class by lot: a class that we played with better gear, or only
  on good days, looks better than it is.
- **Boons.** "Wades with boon X went deeper" is true of almost every boon, because deep wades hold more of them. So the unit
  is a ripple faced: did the wade end in it, with the boon against without it, at the same class and the same ripple. (The
  first version compared inside bands of five ripples. The last ripples of a band hold more boons and are more dangerous, so
  every boon looked worse than it is.) The spread of all boons says how much is chance, and each boon is pulled to "no effect" by
  that. A verdict needs 90%. Checked on made-up wades where the truth is known (`many` in the test file, 12 sets): a boon that
  triples the risk was found 12 times, a harmless boon that only deep wades can hold never got a verdict, and harmless boons
  got a false one in 14 of 240 cases. With 341 boons, some verdicts in the report are still chance.
- **Kinds of boon** (`KINDS`, by the boon's own text). One boon has few wades behind it, its kind has many. The number is the
  change of the risk for each boon of the kind that we hold. The table also has the last 50 wades alone: our code and our
  choices change, and an old effect can be gone.
- **A boon that only does something in one situation** needs a count of that situation. Example: Legacy of the Scrula (a parry covers all
  limbs). The maintainer, 2026-12-03: *"How many times do we actually parry a mob in a wade?"* The table "Parries and broken limbs" answers it from now on; with 10
  recorded ripples its counts are also the `your wades:` line of that boon.
- **Afflictions** (`wade_stats.afflictions`, the table "which immunity is worth a pick"). An affliction came in a ripple when it landed or when an immunity
  stopped it, so to hold the boon does not hide the rate. The rate for the score is the higher one of two: all ripples, and the ripples past 30 (from ten
  of them on), because most wades end there. The maintainer, 2026-12-03, at a screen that recommended Hyperfixate and showed "24% MORE wades end"
  below it: *"How many times did we actually get delivered confusion or haemophilia? Maybe it was 2 percent out of all of our wades and we need
  to pick a better boon?"* The rate says nothing about how bad an affliction is: paralysis and shyness count the same.
- **The wall** is the span of four ripples in which the largest share of the wades that reach it ends.
- **Killers, waves, affixes, damage** come from the log only. The rules of the advice have minimum counts
  (`wade_report.advice`), and the page shows the counts.

**First reading, 2026-12-03, 193 wades** (a snapshot: run the report for today's numbers). Runewarden reaches about ripple 33
(28 wades, best 54), Blademaster 31 (39), Monk and Bard 30 (29 and 22), Magi 23 (10), Serpent 22 (23). Of 44 wades that reached
ripple 40, 29 ended before ripple 44; ripples 41 and 42 took the most (11 of 37, and 9 of 26). The old data does not say if
that is a death or WADE LEAVE.

**Legacy of the Scrula has no effect that we can see.** 1,083 ripples were faced with it and 64 wades ended there, where the same class and
ripple predict 64.4. At ripple 40 and above: 26 ends in 116 ripples, 25.3 predicted. In the window of one Magi wade (2026-12-03,
ripples 36 to 41) were about 320 hits: 6 had limb damage, and none was parried. The advisor (014) still ranks it as a rare defence boon (46 points): one log
of one class is not enough to change a weight, and the new counter will say more.

**Boons that make us immune to one affliction go with worse wades:** 24% more wade ends for each one held (32 boons, z = 4.8).
It stays when only the same ripple is compared, inside each of 4, 8 and 16 periods of the data, in each of the six classes with
the most wades, and at the same total number of boons. In the last 50 wades it is 12%. All other kinds are neutral or slightly
good (constitution and health -16%, speed -14%, damage -8% for each one held; none of them is certain). The likely reason is
what we did not take: each immunity is a pick that was no health, damage or resistance. The advisor (014) already scores
them low (Statuesque 12 + 6 + 8 = 26 points, a 25% resistance 55), so no weight was changed for this.

**The first count of afflictions**, from the text of the main window (2026-12-03, 09:36 to 11:28, Magi, 15 ripples: 36 to 41 of one wade, 1 to 9 of the
next; the recorder did not count yet, so these numbers are not in the database). Confusion came in 2 of 15 ripples (12 landed, 8 stopped), haemophilia
in 4 (28 stopped). Others: paralysis 4, anorexia 3, asthma 3, stupidity 5 (33 landed, 40 stopped), sensitivity 3 (21 stopped), darkshade 2,
clumsiness 2 (26 stopped). Prone came in each ripple. Of 448 venoms with no name, 396 came in ripple 41 alone: the tower gives most of its
afflictions in a few deep waves.

**Afflictions grow faster than damage, and the elemental types come in spikes** (2026-12-03, 46 recorded ripples of two Magi wades; the
maintainer: "Do we receive more specific damage type or get more impacted by affliction over the course of a wade?"). Afflictions landed for each
ripple of wade 195: 29 at ripples 1 to 10, 29 at 11 to 20, 63 at 21 to 30, 97 at 31 to 43 (x3.3). Damage for each ripple, in health bars: 2.1, 6.6,
4.4, 5.5 (x2.7, and not steady). Physical is the steady base: 43% of all damage, and 40% to 44% from each start ripple on. The other types come
from one denizen kind at a time: at ripple 17 the firestorm elementals did 89% fire and the frost elementals 82% cold, at ripple 40 a ripple was 49%
psychic. In the hardest quarter of the ripples fire was 20% and cold 14%; in the mean ripple 7% to 8%. Two of the three recorded deaths were fire.
From ripple 21 on, psychic is 12% to 14%, poison 7% to 10%, and fire and cold 4% to 6% (13 to 23 ripples: not yet scored).

**The Corrupted boons** (+66% to one type, and a permanent affliction; texts in `010_Boon_Seed.lua`). Only three of their costs have an immunity
boon: guilt (Outlaw), nausea (Plaguewalker, Mhun only) and dehydration (Fluid Form). Itching, tenderskin, manaleech and fulmination have none.
SSC seems not to cure a permanent affliction ([class-cures.md](../../../kb/afflictions/class-cures.md), INFERRED), so the price is the effect:
itching takes balance at random, guilt makes FOCUS give a mental affliction, tenderskin makes each salve cost mana, manaleech drains mana
([database.md](../../../kb/afflictions/database.md)). With the shares above, +66% fire is worth 33 points (not 66), psychic 17, cold 20, the others
16: without the immunity each Corrupted boon scores below zero, and Corrupted Mind with Outlaw held about 45. These counts come from 2 wades, so the
score uses them only from the third (v4.7.600). Not measured: how much balance
itching takes, how resistances add up, and what a permanent affliction costs in a wade (no recorded wade held a Corrupted boon; history: Corrupted
Flesh offered 155 times and taken 0, Corrupted Mind 160 and 9).

## What the system decided: the decision log in the database

`wade_db.py` reads every `<profile>/decisions/*.log` (copied to `.wades/decisions/`, like the journal) and joins each row to the wade whose
time holds it: from the wade's first row to its last row + `TAIL` (30 s, for the death's last rows). Inside the wade a row goes to the ripple with
the latest start <= t (the first ripple when none has started). A row in no wade is dropped; `meta` keeps `decision_rows`/`decision_joined` and
`echo_rows`/`echo_joined`. The parser is `decision_import.parse` (D, R, E, e and # rows; `seq` has them in file order).

- **The clock.** The date is the day in the header (`started`, local time, as `getEpoch()` is on this machine). A row more than 12 hours before
  the row before it is on the next day. A small step back is not: an R row is written after the row that follows its run, so the times are
  not strictly in order (a strict "earlier = next day" put 33,000 rows in the wrong months). Part files go on from one another.
- **`decisions`** (wade, ripple, t, sys, kind, what, why, n, sec): one row per D record. `kind` is `pick`, `hold`, or `none`. `what` is the text before the first
  ": " outside brackets (`afflicted: webbed (no action is possible)` -> `afflicted` / `webbed (...)`; `no target here (manual mode: staying)` has no
  split); swarm holds are one sentence and stay in `what`. `n` is the rounds in all (R `x14` is 14, not 15); `sec` is the span of that R row, 0 without one.
- **`skips`** (wade, ripple, sys, name, why, n): the skip fields summed, `why` with digits masked, `n` counts R repeats.
- **`echoes`** (wade, ripple, t, text, n, sec): one row per E row, with its `e` run. Empty until a client of the release that writes E rows has run.
- **`wade_stats.decisions`** (`analyse()["decisions"]`): `held` (system, what, why masked: rounds, sec, per band of `DMG_FROM`), `aff_cost` (rounds and seconds
  held by `afflicted`, rounds that the danger hold waited on it, times landed in the same wades from `affs`, rounds per landing; stun, impaled and
  transfixation are not in `affs`, so they have no landing count), `key` (per wade, the swarm and basher picks of `KEY_PICKS`), `silent` (skips whose reason starts "not taken": the
  gaps in our callouts), `echoes` (counts by prefix and the 20 top texts). Seconds are only the repeat runs, so they undercount.
- **The report section** "What the system decided, and what held us" (`wade_report.decision_section`) shows every row and says how many records and wades
  it comes from. Without decision rows in a wade it says so.
- First numbers (2026-12-03 and -04, 2 recorded wades): the biggest holds were "no target here (manual mode)", "swarm hold: a pull chain is queued",
  and "DYING FAST but an emergency started 0.0 s ago"; webbed held 958 rounds (102 s) for 46 landings.

## The review by Claude

`claude -p --restricted --strict-mcp-config --tools Read,Grep,Glob --permission-prompts none` (`wade_death.ask`), in the main checkout, with a
budget and a time limit (the constants at the top of `wade_death.py`). It can read the repository, the raw rows and the
decision log, and the explanation of each death. It has no shell, no web and no MCP, and it writes nothing: the tool stores its text. The
prompt names the captured game text as data. It gets the last review too, and says whether the numbers moved. Its two `TOP:`
lines go into the game's advice with `review:` before them. A change of our code stays a decision of the maintainer and a
normal session.

**A finding of the review is a hypothesis.** The first one (2026-12-03, 44 seconds) found the immunity pattern above in the
numbers, which the tool did not test as a group at that time. The same finding said that the advisor gives Statuesque about 44 points,
because it took the boon for a defence boon. Read the cited line before you act on it.

Tests: `src_new/tests/test_wade_log.lua` (real triggers, real lines), `tools/test_wade_analysis.py` (in CI).

See also: [06-history.md](06-history.md) (the older history), [the decision log](../decision-log/README.md) (every round of the same minutes).
