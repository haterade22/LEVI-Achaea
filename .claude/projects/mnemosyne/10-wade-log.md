# The wade log and the wade analysis

The maintainer, 2026-12-03: *"I want a system to track our wades, our race, stats, class and tracks the boons selected,
tracks how many levels we got through, what did we die on (ripples), what did we die to? [...] We need to keep this in a
database locally [...] This process/system should be as automatic as possible and even on a timer to conduct analysis every
maybe 1 to 2 days automatically conduct analysis and recommend better solutions either to our system, our boon selections,
we died to this mob every time and maybe we need a different strategy."* And: *"when we die in the wade [...] automatically
capture the log from mudlet and then analysis why we died and fix the system. Automatic as possible."*

Five parts. Nothing has to be started by hand, except the release of a fix.

| Part | Where | What it does |
|---|---|---|
| The recorder | `mnemosyne/020_Wade_Log.lua` (global `ataxiaWades`), in the package | Writes facts, one JSON row per event, to `<profile>/wades/<start>.jsonl`. Concludes nothing |
| The database | `tools/wade_db.py` | Joins the rows into wades, adds the older history (`mnemosyne_history.lua` and the season archives `mnemosyne_archive_s<N>.jsonl`), writes `<repo>/../.wades/wades.db` (SQLite, beside the worktrees, outside git). Always rebuilt from its sources |
| The analysis | `tools/wade_stats.py`, `tools/wade_report.py` | The numbers, the advice, `report.html` and `insights.json` in `<profile>/wades/`, and a review by Claude |
| The deaths | `tools/wade_death.py` | For each death: its log, the cause against our code, and, when our code can be better, a tested fix on a local branch |
| The denizens | `tools/denizen_deaths.py` | One record per denizen that killed us or hurt us: its attacks, afflictions, timing, damage types and counter-play (section "The denizens that kill us") |

## Commands

In the client: `wadelog` (is it recording, which file, how old is the analysis), `wadelog report` (opens the page in the
browser), `wadelog advice` (the advice again), `wadelog on` / `wadelog off` (saved). It is on by default and needs no
tracker token. `wadelog revel on` / `wadelog revel off` (this session only): the Revel pairing lines, below.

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
- short lines in cadet blue under an option of the boon screen. **One short line a fact** (the maintainer, 2026-12-04: "We can be short
  and concise"): the name, the one number, and its base in brackets; a count of ripples is never called wades. The details (how many times,
  past ripple 30, a whole health bar, the aimed hits) stay out of the screen: they are in the report's tables, and for the afflictions and
  the damage types also in the long texts of `insights.json` (`affs[aff][1]`, `dmg[i].text`), which the screen no longer prints. Four kinds:
  - `confusion: 5% of ripples (40)`: the share of the recorded ripples in which the tower gave us what an immunity boon stops (below; the
    third value of `affs[aff]`, read from the long text in a file older than it). The score uses the rate, the second value: the higher of all
    ripples and the ripples past 30, so the number on the screen can be lower than the one that scores. It is shown
    from 10 recorded ripples on, and **from 30 ripples of 3 wades on it is scored** (the wades since v4.7.600: the ripples of one wade are one tower,
    not a sample of it): the +20 for a new immunity (`immunityNew`; 8 until 2026-12-08, the maintainer: "immunity boons should be weighted higher, they are very important") is multiplied by the rate / 20%, at least 0.25 and at most 1.5 (`immunityShare` and its neighbours
    in `M.BOON_WEIGHTS`, 014). Rarity weighs 0/5/12/20/40/50 (common to mythical) since 2026-12-08: a legendary outweighs every category (defence 30). `focusCure` stays 8.
    Each immunity boon held in 3+ wades also has its own wade-end line on the screen (`wade_report.insights`, "not sure" without a verdict). An immunity to an affliction that a BOON of this run gives us for good (`M.runPermanentAffs`, 004: Outlaw after
    Corrupted Mind) does not use the rate: it gets `immunityEndsPermanent`, 35, the same as the charge for taking that cost (v4.7.600). An affix's
    permanent affliction (Outcast, Tenderised Flesh) is left out: the affix ends with its ripple. NOT SEEN LIVE: that an immunity claimed later ends
    a permanent affliction that we already carry. The class cure assumes it too (v4.7.495). To settle it: hold Corrupted Mind, claim Outlaw, and
    read guilt in the prompt through the next ripple;
  - `fire: 17% of damage taken (46 ripples)`, or `(23 ripples from ripple 21)` for a deeper row: how much of our damage a resistance
    type is (`damage_types` in `wade_stats.py`, v4.7.600). Each ripple counts in health bars of its wade, so a heavy ripple weighs more; unblockable
    and raw damage count only in the total. It is shown from 10 recorded ripples on, and **from 30 ripples of 3 wades on it is scored**: the per-% weight of a
    resistance or a weakness is multiplied by the share / (1/3), at least 0.25 and at most 2.0 (`resistShare` and its neighbours). Three types of
    a third each make all damage, so the scale stays that of `resistAllPerPct` (3). A type that ranks in our top 4 by share in the same row (`ataxiaWades.dmgRank`) and is 10% of our damage or more counts 3 times on top (`resistTopN`, `resistTopLeast`, `resistTop`; the maintainer, 2026-12-07: a reduction to our top types "reduces the most damage we take ... a lot throughout a wade"). Battle-Scarred (10% physical, physical 40%) went from 12 points to 36. There is one row for each start ripple (1, 11, 21, 31); the screen
    takes the deepest one at or below its ripple that has 30 ripples of 3 wades, because a boon taken now pays from now on. The share is what came
    through our resistances: a resistance that we held makes its type look smaller, and 014 also cuts a type that we resist 30% or more
    (`resistSaturated`), so such a type counts low twice;
  - `wade ends: 24% MORE per "..." boon held (310 wades)` (its kind; the base is the wades of the analysis), or `wade ends: 20% fewer while
    held (12 wades)` (the boon; the base is the wades that held it): only with a verdict (below); and `parried: 9% of hits (22 hits, 31
    ripples)` for Legacy of the Scrula. Built in `wade_report.insights`. It is shown and **not scored**: a link in our own data is not a proof
    of a cause;
  - our hits under an offence boon, how often we used the skill that a boon changes, and how often a proc boon fired: [Our hits](#our-hits)
    (2026-12-04). Shown and **not scored**;
- one line at `GO!` when the wave that comes has killed us before;
- what killed us in the last death, what we can do, and whether a fix is ready: once, at the next boon screen or start, never in a
  fight (`news`). `wadelog advice` says it again.

## Resource pools and stat claims

`020_Wade_Log.lua` reads `gmcp.Char.Vitals` for mana (`mp/maxmp`), willpower (`wp/maxwp`) and
endurance (`ep/maxep`). Each `rip.pools` entry has `min` (lowest sampled percent), `low` (a sample
strictly below 90%), `below90` (combat seconds below that threshold), and `observed` (combat
seconds covered by valid samples). The clock is `bashStats.combatTime`, the same counter as `cbt`.
The preceding reading holds until the next reading or the end of the ripple. It is an estimate
between GMCP samples. Exactly 90% is not below 90%. Missing vitals or a reset of the combat clock
mark the pool `missing`; they never become full pools or zero time. Old ripples are not backfilled.

The kill hook that counts `nk` also sums `tireless = {wp, ep, kills, wpKills, epKills}`.
Each valid pool sample contributes `min(2, 100 - pct)`, in percentage points of a full pool.
The stated amount comes from `010_Boon_Seed.lua:342`. `wpKills` and `epKills` count sampled kills;
`kills` counts all kills. The pre-kill estimate uses the last completed prompt, or the GO! snapshot
before the first prompt. GMCP can precede the kill text, so reading its current value there can
see the refill already. Kills before the same prompt share a sample. This is useful refill
capacity, whether the boon was held or not. It is not a measured proc or a simulation of a whole
wade with Tireless removed. Exact pre-kill ordering and batches remain a live check.

`thirst = {deficit, kills}` holds the sum of mana deficits at sampled kills. Thirst for Power
states damage above 90% mana, with no refill amount (`010_Boon_Seed.lua:336`). There is no invented
mana refill. Sharp Mind's stated critical-strike refill is separate (`010_Boon_Seed.lua:298`);
its screen gets mana exposure, not a refill estimate from kill counts.

`tools/wade_db.py` writes `resources` per class, ripple and pool. Its `migrate` command adds empty
resource tables to an old database without changing its records. Old JSONL still imports, with
unknown resource coverage. A resumed ripple with any unrecorded piece is excluded for that pool.
`wade_stats.resource_pools` uses complete, non-partial sampled ripples of the current season.
It excludes a ripple with no combat time and no kills, even if GO started it.
It gives the share below 90%, the median lowest percentage, and mean and median combat seconds
below 90% per ripple. Tireless also gets useful, empty-pool potential and wasted refill per kill
and per ripple. Per-kill rates use sampled kills. Per-ripple refill uses only ripples whose kills
were all sampled. Those denominators travel with the numbers in `insights.json.resources` and
the report. No sample is reported as zero use.

Each confirmed claim records its own send's maximum pools and boon name. `claim_pools` records
the next vitals and time since confirmation. No other claim may be sent or confirmed between
those snapshots. Each send and confirmation invalidates other waiting samples. Vitals between
confirmations do not make an older send's snapshot valid again. The after-snapshot must be inside
the tower; the death logger's leave grace period does not qualify.

`004_Parsers.lua:onBoonClaim` trims the name and skips blank input before notifying the logger.
It passes the resolved name and the queue object. The logger matches that object, so equal names
sent in the same epoch tick keep their own snapshots. Refusals and timeouts remove their requests.
A confirmation without its own send snapshot records a reason and no measured gain. Combo grants
also have no send snapshot. Neither path borrows maximum pools from a prompt.

The pre-command reading allows GMCP to arrive before confirmation text. Claims without confirmation
have no measurement. `020_Wade_Log.lua:finishClaims` requires a send no older than 2 s at confirmation
and next vitals within 2 s after it. These windows are recorder rules, not game cooldowns.
Overlaps, class changes and late samples retain rejection reasons. Missing maxima exclude that pool.
Start, end, pause, leave, rearm and reload clear all logger claim state and cached pool readings.
Pending confirmations get rejected rows before the lifecycle row closes the wade. No later vitals
can finish those samples in another wade.

`wade_stats.stat_boons` reads signed stat amounts from `010_Boon_Seed.lua`, including
conditional and multi-stat boons. `stat_pool_claims` reports the median maximum-pool change per
stated point, per boon and class, in `insights.json.stat_pools`. Echo amounts use the extra points
above the base text, following `011_Bonuses.lua`'s replacement wording. Each pool uses its own stat:
constitution for maximum health and recorded maximum endurance, intelligence for maximum mana.
Strength and dexterity have no pool row (HELP 4.20, `kb/raw/help/4.20_character-statistics.txt:10-14`).
Elusive Foolery's constitution loss uses its signed constitution amount (`010_Boon_Seed.lua:379`).
Dual constitution/intelligence boons show both pools. An echo with no extra constitution shows no
health row. Dividing a pool loss by a negative stat amount gives the change per positive stat point;
the display multiplies by the offered signed amount to show the loss.
The cape and other percentage-health effects can change the same maxima inside the window.
These are measured associations, not a formula for constitution or intelligence.

`014_Boon_Advisor.lua` shows pool exposure under Tireless, Thirst for Power and Sharp Mind, even
without attack data. These rows are added to the existing offence and proc rows, including the proc
fallback and line-width limit. Missing measurements say `no data yet`. Pool-stat boons show the measured
change at the offered point amount, its percentage of the current GMCP maximum, and the claim
count. With no claims they say `health per point: not measured yet` (mana for intelligence).
Strength/dexterity-only boons say `no pool effect`.
These rows do not change any score.

UNVERIFIED: no willpower or endurance refusal line was found in `kb/raw` or `kb/afflictions`,
including `kb/raw/help`. No trigger was added. Capture the actual refusal before adding a counter.
UNVERIFIED: the event order and stat attribution need the live check in `docs/live-checks.md`.

## A death, from the log to a fix

1. **The log.** Three seconds after a real death, `020` saves the text of the main window from the last `GO!` (at most 4,000 lines), with
   the clock time of each line, in `<profile>/wades/deaths/<date>.txt`. The death row names the file. Channels, tells and shouts
   are left out: they are other people's words. A line that a denizen says stays. The newest 200 logs of each kind (tower, outside) are kept. The death row also keeps our
   defences (`defs`, the names that were up) and our mana (`mp`) at the last hit. A death outside the tower writes only a log (`wade_death.py` does not explain it; `denizen_deaths.py` reads it),
   `deaths/out_<date>.txt` (the last 600 lines; the client keeps the newest 50 of them, `R.OUT_KEEP`), with a `#json` header row (killer, room, area, denizens, afflictions, defences, vitals), and no journal row.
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

### Reviewed deaths: Serpent, Airborne, 2026-12-10 (vNEXT)

These explanations accompany the deaths list described above. The source is our own client,
Leviticus, Serpent, v4.7.651. Both saved logs name ripple 38. The excerpts and original line
ranges are in `kb/raw/live/2026-12-10_airborne_leap_death.txt:1`; the original death headers are at `:8` and `:585`.

- **13:23:06.985, errant magma elemental, file `2026-12-10_132307.txt`. HIGH: an untreated leg
  refusal.** The game says "Both of your legs must be free and unhindered to do that."
  beside `ll1`, then repeats the refusal; the death follows (`raw:48`, `:49`, `:204`, `:246`).
  This has the same missed-refusal failure as the later death. The old `legOut` omitted
  `crippled*`, and trigger 345 required both legs to appear in its broken/damaged/mangled
  lookup (HEAD `009:599`, `345:78`, quoted in `.tmp/sw/air_head_source.log:1`).
  The prompt cannot prove which internal key was present: both left-leg aliases print `ll1`
  (`008_Affliction_Colouring.lua:91`, `:96`). That exact tracker cause is UNVERIFIED.
- **13:25:22.251, unbound magma elemental, file `2026-12-10_132522.txt`. HIGH: unsafe flight,
  followed by another untreated leg refusal.** Airborne says "All denizens gain the ability
  to fly" (`raw:26`). The client chooses FLY-KITE (`raw:365`), the ring takes us up (`raw:461`),
  the game prints `Balance used: 2.0s.` (`raw:465`), and the elemental flies up after us
  (`raw:476`). The later southward escape prints its decision (`raw:504`), receives the leg
  refusal beside `ll1` (`raw:546`, `:548`), and the elemental kills us (`raw:564`).
  HEAD `_canFly` checked Deluge, binding, configuration and the grounded latch, but not Airborne
  (`009:4066`, quoted in `.tmp/sw/air_head_source.log`).

Here `raw` means `kb/raw/live/2026-12-10_airborne_leap_death.txt`; source filenames beginning
`009` and `008_Affliction` are under `src_new/scripts/levi_ataxia/levi/ataxia/` (009 in
`mnemosyne/`), and `345` is under `src_new/triggers/levi_ataxia/for_levi/leviticus/`.

The capture corrects the supplied decision-log account: the northward DISENGAGE is followed
by a successful leap, not a leg refusal (`raw:273`, `:307`). Its later "we already left one
room" therefore has a real landing behind it (`raw:330`). A landing after the failed hover
is not confirmed: the prompt still says `YOU ARE FLYING` after the late leg refusal (`raw:549`).
UNVERIFIED: the exact queued command text and the first flight's prone/webbed state. The saved
window logs and excerpts were checked; the separate decision log was not supplied. Whether
the new tumble would have saved either life is also UNVERIFIED; neither log contains that run.

**How we improve:** our code rejects Airborne before choosing flight (`009:4167`), recognises
the crippled-leg aliases (`009:599`), and lets the game's refusal replace a watched leap at
once (`009:2924`). The mend or the 10-second bound clears the temporary evidence (`009:613`,
`:2958`), and the own-icewall guard stays in place. The regression scenarios are in
`src_new/tests/test_mnemosyne.lua:11621`; their before/after execution is pending because the
runner cannot import `lupa` (`.tmp/sw/air_regressions_head.log:1`). The maintainer's next
live check is the `vNEXT (Airborne and escape legs)` row in `docs/live-checks.md`.

## The denizens that kill us

The maintainer, 2026-12-07: *"Make a local system that captures and stores the denizens we die to and why so that we can analysis how to play
against these denizens. Annotate their typicaly attacks, afflictions, given, timing, etc."* `tools/denizen_deaths.py` does this. `wade_report.py`
calls it after `wade_db.build`, so the task of 15 minutes keeps it current. A fault in it prints `denizens: failed: ...` and the report goes on.

```bash
python tools/denizen_deaths.py                          # build .wades/denizens.db and .wades/denizens.md
python tools/denizen_deaths.py --show "undead colonel"  # one denizen's section
python tools/denizen_deaths.py --json "undead colonel"  # its record as JSON (for a danger model)
```

- **What it reads.** The `deaths` and `hits` rows of `wades.db`, every death log (`deaths/<date>.txt` in the tower, `deaths/out_<date>.txt`
  outside it), the explanation of each death (`.wades/deaths/<date>.md`, its bold first line) and the game's affliction records
  (`kb/afflictions/afflictions.json`, `afflicted_msg` and `cures`).
- **An attack** is a game row that names a known denizen and says "you" or "your". The rows after it, up to the next attack or our prompt, belong
  to it: damage and its type, the afflictions whose game line shows, an immunity that stopped one, a hidden venom, limb damage ("has dealt 30.0%
  damage to your head"). Not attacks: our own actions ("As you point ...", "your attack ..."), a corpse in our inventory, a blow on our
  reflection (counted as `reflected`). Our own pets are no denizens: the tool reads their keywords from the basher code
  (`ataxiaBasher.ownDenizens` seed and `ataxiaBasher_CLASS_PETS`).
- **A death** keeps the last 30 s (`--window`): each attack, our health at each prompt, what our system echoed, the worst 5 s of damage
  (`burst5`), the damage of the last 10 s, the game's list "You were afflicted with ... when you died", and our defences (the `- ( def X ) -`
  rows of the log, else the death row's `defs`). Our maximum health is the highest prompt of that log: boons raise it in the tower, so
  `wades.maxhp` is only the fallback.
- **It grows.** `denizens.db` keeps the events and deaths of a log that is gone (the client keeps the newest 200 logs of each kind); a log
  that is there is read again. Each denizen's record (its deaths, top attacks, afflictions given, immunity stops, limb damage, median gap between
  its attacks, damage by type over every ripple, counter-play) is made new from the stored events at each run.
- **Counter-play** is INFERRED from our numbers, never the game's word: the share of its main damage type (no resistance cuts unblockable or
  raw), health to keep above its worst 5 s, the cure of each affliction it gives, the immunities that held, a limb it hits 3 times or more,
  how often it attacks, and the summary of each death it caused.
- **Not a denizen:** "misadventure", and a player (a death outside the tower by one capitalised word). A death to a player is listed
  under "Deaths to players" and stays out of the records.
- **Known gaps.** The three Celepharn logs of 2026-12-04 09:45 to 09:49 have no `Health lost` rows, so those deaths have no damage per
  attack. Deaths recorded before the release that added `defs` (claim denizen-deaths, 2026-12-07) have none in the death row; only some logs have the `def` rows. Several
  denizens of one name in a room make its gap shorter; the record says how many were there.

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
- **The boon bands trial** (v4.7.644): a `band` row for each screen that the advisor judged (arm, the band RECOMMEND, today's RECOMMEND, `how`
  trial or setting). Like an offer, the first screen's row waits for the wade's first number. The wade's arm is its first row's
  (`wades.band_arm`, `band_how`); `band_screens` keeps one row a screen (the last, when a screen is judged twice); the pick is
  `offers.taken`. The report's "Boon bands trial" section compares the arms: [README.md](README.md), "The boon advisor's kind bands".
  `band_trial` counts the ripple of a WADE LEAVE as faced (a quit in ripple 1 is one end in one ripple), and an override
  only on a trial screen whose two tops differ, are both alive, and where no pick is the arm's own RECOMMEND.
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

## Revel in Slaughter

The captured line is `Slaughter drives impurity from your body.` (`kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt:91,103,842`).
It names no affliction. The adjacent text at `:86-106` and `:836-848` gives no named cure to pair with it.
`020_Wade_Log.lua` registers an exact whole-line trigger at load. Its existing exact `gmcp.Char.Afflictions.Remove` handler
is the sole owner of the ordered remove buffer, `ataxiaTemp.wadeLog.revelRemoves`. The trigger and event IDs are on the same
session state and are killed before replacement on reload. `004_Aff_gains_losses.lua:490-492` has only the latest stamp per
name, so it cannot preserve repeated removes or their order. Names use its `ataxia_stackAff(raw) or raw:lower()` rule.

Each new ripple has `revel = {lines = 0, cured = 0, none = 0, affs = {}}`. The `rip` JSONL row writes that field beside `aff`
and `out`. Each exact line adds to `lines`. It consumes the oldest unused remove in the preceding `REVEL_WINDOW` (0.25 s,
`020`, next to `revelRemove`), adding to `cured` and `affs[name]`. With no match it adds to `none` and waits in
`revelOpen`: a remove within the next 0.25 s pairs with it and moves the count from `none` to `cured`. So both orders pair. Separate lines stay separate
even in one packet. The buffer holds at most `REVEL_KEEP` (32) entries, an implementation limit. The recorder uses the normal
ripple gate, so nothing counts outside a run or between the boon screen and `GO!`. Pending pairs clear at ripple boundaries
and reload. An active ripple begun before this counter stays without `revel`.

**UNVERIFIED:** the window is a pairing allowance, not a game cooldown. `.claude/AGENTS.md` ("Do not depend on the order of
GMCP and text") saw GMCP first in one log and warns against depending on the order, so the code pairs both orders. A normal cure or a stack change in the window can be attributed to Revel. A late or missing remove
can leave a real cure unpaired. Whether the line comes when no affliction is present is also UNVERIFIED. `none` therefore
means **no paired cure**, not proof that no cure happened. Cures of afflictions already present at `GO!` need not have a landed
event in that ripple (`aff`, above), so the cure/landed ratio is a comparison of totals, not proof of which gains were cured.

**The proof lines (`wadelog revel on`, v4.7.658, live check 85).** A Mudlet log has no GMCP, so the pairing cannot be read
from it. With `wadelog revel on` the recorder writes one `[wade:debug]` line per counted remove and per Revel line, with
the client time in ms: `Revel 13:40:02.114 remove prone: no line waiting; kept 0.25 s for one`, `Revel 13:40:02.201 line:
paired with remove prone 0.087 s before`, `line: no remove in the last 0.25 s; waiting 0.25 s for one`, `remove asthma:
paired with the line 0.050 s before`. A remove that no line takes is a cure by something else (SSC, a sip, a stack change).
The flag is `ataxiaTemp.revelEcho`, so a restart turns it off; it changes no count. The first wade log with GMCP times
(2026-12-11 07:51, 71 ripples): 799 lines, 252 paired (32%); we held an affliction for at most 51% of the combat time, so the
rate is inside the bound and not yet shown to be a pairing fault.

`tools/wade_db.py` stores `ripples.revel_lines`, `revel_cured`, `revel_none` and `revel(wade, ripple, aff, n)`. Pieces of one
ripple add up. A ripple with any piece lacking the field stays unknown (nullable counters, no `revel` rows), so its full
landed total is not compared with a partial cure count. Old JSONL still imports. The normal rebuild writes the new schema;
`python -B tools/wade_db.py migrate --out <database-folder>` adds it to an existing DB without replacing rows. It can run again.
The report can also read an old DB without migrating it.

`wade_stats.revel_rates` uses the current season's complete, counted ripples in which the boon was held. Zero-count ripples
are included; missing and partial records are excluded. The same ripples supply cures and afflictions landed, excluding
immunity stops. `wade_report.revel_lines` shows cures per ripple held, cured versus landed, and kills with no paired cure.
It lists the most-cured afflictions with the share of those ripples containing a cure and the number of cures. The report
also gives totals per wade over the counted ripples. `insights.json` uses the existing `procs[class]["Revel in Slaughter"]`
text path, read by `020`'s `procLine` and `014`'s `offenceRows`. The offer row says `Revel in Slaughter: no data yet` when that
class has no number, even without an insights file or recorded attacks. These counts do not change the boon score.

Tests: `src_new/tests/test_wade_log.lua`, "Revel in Slaughter cure records" and its offer-screen case;
`C:/Python314/python.exe -B tools/run_lua_tests.py src_new/tests/test_wade_log.lua`.
Python: `C:/Python314/python.exe -B tools/test_wade_analysis.py Revel` (import, migration, report, old DB, season).
The live check is in `docs/live-checks.md`, "Revel in Slaughter", filed for vNEXT.

A better way to validate the window is the existing Fight Log: it writes text (`misc_scripts/026_Fight_Log.lua:140-143`)
and GMCP removes (`:215-221`) together. Cost: log space and a live capture to inspect. Undo: `fightlog off` (`:326-335`).
This needs no extra recorder or schema. The requested vNEXT live check tracks that capture.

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
  recorded ripples its counts are also the `parried:` line of that boon on the boon screen.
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
ripples 36 to 41) were about 320 hits: 6 had limb damage, and none was parried. The advisor (014) still ranks it as a rare defence boon (52 points since v4.7.638; 46 before, with the rare weight 6 instead of 12): one log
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
boon: guilt (Outlaw), nausea (Plaguewalker, Mhun only) and dehydration (Fluid Form). Itching, tenderskin, manaleech, indifference and fulmination (the affliction `fulminated`) have none.
SSC seems not to cure a permanent affliction ([class-cures.md](../../../kb/afflictions/class-cures.md), INFERRED), so the price is the effect:
itching takes balance at random, guilt makes FOCUS give a mental affliction, tenderskin makes each salve cost mana, manaleech drains mana
([database.md](../../../kb/afflictions/database.md)). With the shares above, +66% fire is worth 33 points (not 66), psychic 17, cold 20, the others
16: without the immunity each Corrupted boon scores below zero, and Corrupted Mind with Outlaw held about 45. These counts come from 2 wades, so the
score uses them only from the third (v4.7.600). Not measured: how much balance
itching takes, how resistances add up, and what a permanent affliction costs in a wade (no recorded wade held a Corrupted boon; history: Corrupted
Flesh offered 155 times and taken 0, Corrupted Mind 160 and 9).

**Forgeweaver and full plate** (updated 2026-12-10). The maintainer: *"we will always switch to fullplate with this boon"*
(`.tmp/am/fix_mix.md:26`). Forgeweaver permits that armour and costs 10% magic resistance. Our captured full plate stops 51% of
physical cutting and blunt (WP ARMOUR, [armour.md](../../../kb/mechanics/armour.md)). `wade_stats.armour_swap` now returns a block
per class with recorded hits. The report, "Forgeweaver: full plate against what we wear", and `insights.json.armour/<class>`
carry those blocks. Advisor 014 uses the current class's block, independently of whether it has recorded outgoing attacks.

`ARMOUR_NOW` is per class. Serpent scale mail is captured (28% cutting, 25% blunt, WP ARMOUR of 2026-12-10, armour.md): its
block is one measured row, about 19% less damage over 30 ripples and 16% from ripple 21. Magi cloth is `None`, NOT CAPTURED:
each of its columns is an assumed resistance, not a reading. `NOW_RANGE` gives the range while a capture is missing. Magi keeps its Shield of Absorption; Serpent has no shield
on either side in this model (INFERRED, not an equipment capture). Other classes have an unknown armour and an unchanged shield
assumption, labelled UNVERIFIED. No class borrows Magi's damage mix. The layers and magic-loss model remain assumptions in armour.md.

Magi, historical snapshot: 15 wades with recorded hits, 112 ripples on 2026-12-07. Change of the damage that we take:

| from ripple | ripples | physical share | magical share | cloth 0% | cloth 10% | cloth 20% | cloth 30% | cloth 40% |
|---|---|---|---|---|---|---|---|---|
| 1 | 112 | 48% | 3% | -24% | -21% | -18% | -14% | -9% |
| 21 | 50 | 43% | 3% | -22% (-2.0 bars a ripple) | -19% | -16% (-1.5) | -13% | -8% (-0.7) |
| 31 | 21 | 39% | 1% | -20% (-2.0 bars) | -18% | -15% | -11% | -7% |
| the ripples we died in | 4 | 20% | 2% | -10% (-2.2 bars) | -9% | -8% | -6% | -4% |

Serpent, OURS: wade 203 through ripple 17, 2026-12-10. Source: `../.wades/wades.db`, `hits`, normalised by this wade's max health
16,126; the bounded calculation is in `.tmp/am/fix_mix_ripple17.log`. Physical cutting is 38.2%, physical blunt 24.6%, magical 5.2%.
The database now extends past that cutoff; this table deliberately uses only the task's first 17 ripples.

| ripples | scale mail 0% | scale mail 10% | scale mail 20% | scale mail 30% | scale mail 40% | scale mail 51% |
|---|---|---|---|---|---|---|
| 17 | -31% | -28% | -24% | -18% | -11% | +1% |

The screen's example is `full plate: -24% damage taken if scale mail stops 20% (17 ripples)`, followed by the range and
NOT CAPTURED. The 20% column is a named scenario, not a default resistance. After a WP capture it shows the measured baseline
instead of the range. Serpent's paragon paste is described in armour.md; its absorption effect supplies no resistance percentage.

**Score rule supported, not implemented:** value the net fraction of incoming damage prevented on this class's own mix,
`-change` from `armour_swap`, on the same score scale as other damage reduction. This includes the magic penalty once. A future
score that uses that net number must replace the separate Forgeweaver magic-loss charge, not charge it again. Until the baseline
armour and resistance stacking are captured, report the range rather than invent a single measured value. `M.forgeweaverSynergy`
and the rest of the Forgeweaver score are unchanged. Owed: each class's WP ARMOUR outside a wade, the target suit after the swap,
how the layers stack, and the existing magic resistance used to price the loss.

## Our hits

The maintainer, 2026-12-04: "It would be cool to understand the impact of stacking critical hit, chance, etc. We average X number of hits,
and this would make a Y increase in damage or critical hit or even this boon would clear the wades X percent faster." Then: "HOW many times
do we actually use this skill in a wade? Is it worth it?", "Expand out to all skills", and "How many times ... have these boons activated?
In how many attacks?" The path: `020` (`out` on a `rip` row) -> `wade_db.py` (tables `offence`, `picks`; `decisions.sent`) ->
`wade_stats.py` (`offence`, `crit_check`, `abilities`, `procs`) -> `insights.json` (`off`, `abil`, `procs`, `wade_report.hits_export`) ->
`020` (`R.offence`, `R.ability`, `R.procLine`) -> `014` (`M.offenceRows`). The crit tiers and the open crit question:
`kb/mechanics/critical-hits.md`.

**The recorder** (`020_Wade_Log.lua`, the header "OUR HITS" and the entries from `onDealt`; in the tower only, between `GO!` and the end of
the ripple):

- **An attack** is the damage rows (trigger 350, "Damage dealt: 41234 (physical blunt).") and a crit line (334) up to a cost line (trigger
  `curing_bals/014`, "Equilibrium used: 2.49s." / "Balance used: 1.0s."). Damage that the prompt (318) closes with no cost line is
  **passive**: burn ticks, pets, and every battlerage or boon strike, which costs no balance. A cost line with no damage before it (a
  miss, a heal, a move) is no attack. A crit line comes before its damage rows; an attack with several crits counts its highest tier.
- **The cost lines need CONFIG SEEBALANCES** (`aconfig seebalances on`; the package default is off, `.claude/projects/defense/README.md`).
  Without them every damage row reads as passive: a ripple with damage and no cost line writes no `out` (`finish`;
  `wade_stats.recorded` also drops an offence row with damage and 0 attacks), and the boon screen says `our hits: not recorded (aconfig
  seebalances on)` while no ripple is recorded and the setting is off. The game keeps its own setting: off here can be on there.
- **The pick** of an attack is stamped when the game RUNS the round's command, not when the round is sent (review of v4.7.610). `034` `closeF`
  calls `R.onRound(pick, sent)`: a round sent with equilibrium and balance up (`gmcp.Char.Vitals`) labels at once, because the game runs
  it at once; every round also waits in `s.rounds` (at most `R.MAX_ROUNDS`, 4) for the game's `[System]: Running queued <kind> command:
  <CMD>` (trigger `clean-up/001`, after `queue_Scan`, calls `R.onRan`), which labels it when CMD is the last command of its chain (the
  attack; the game prints one run line for each command of a chain, `kb/mechanics/balance-and-queueing.md`). The first round that matches
  wins and the rounds before it are done. Why: GMCP comes before the text of its packet, so a round that the vitals start is sent before
  the rows of the attack that is landing, and `queue addclearfull` runs it only at the next equilibrium: the first draft of v4.7.610 (never released) gave that attack the
  new round's pick. A label older than `R.PICK_TTL` (5 s) is dropped, and `newRip` clears it. With the decision log off (`why off`) no
  round comes: every attack is `other`.
- **A proc** is one call of `R.onProc("<boon>")` from the boon's own trigger (`R.BOON_LINES`, kind `proc`; `R.PROC_LINES` is its derived view), and **counts once an attack**
  (review of v4.7.610; its first draft counted each line: Sharp Mind printed 3 in one stormhammer, the cleave line came 43 times in 42 attacks). The line is
  held in the open block and counts when a cost line closes the block as an attack, or at once when it comes after that cost line and
  before the prompt. A proc in a passive block (the culling blade, a battlerage strike) is not counted. For kind `proc`, the counter is the number of attacks
  in which the boon fired, at most `atk`. The kill/cure/ripple kinds below count individual lines. Baron's Bro's line wraps into two rows, a pattern each: one block, one proc.
- **Fae-Lapse** (`highlighting/078`): "<denizen> blinks his|her|its eyes as he|she|it forgets what he|she|it was doing." (9 rows
  in `kb/raw/live/2026-12-07_fae_lapse_oracle_lines.txt`; "5% to give the denizen we attack amnesia, once in 5 s"). An on-attack proc, so it
  counts in `out.procs` over our attacks like the others. UNVERIFIED: that no other denizen line prints "forgets what he was doing".
  Known limit (review of v4.7.626, PLAUSIBLE, not captured): the pattern matches the line for any denizen, so a
  groupmate's Fae-Lapse proc that arrives inside our attack block counts as ours (at most 1 per attack). The count is an
  upper bound in a group.
- **Oracle** (`highlighting/079`, `R.onForesight`, `R.DODGE_LINES`): "Foresight alerts you to an imminent assault, and by the moon's will,
  the attack no longer is." ("3% for an attack against us to fully miss"). It is NOT an on-attack proc: its base is the attacks that came at
  us. The rip row has `dodge` (always, 0 too; the database column `ripples.dodge` is null for an older client's ripple, and
  `wade_stats.dodges` leaves such a ripple out). The base is `dodge` plus the ripple's landed hits (the sum of its `hits` rows: every
  "Health lost:" line with damage, a burn tick too), so the rate is a floor of the true share. The screen row (014 `procRow` through
  `R.procLine`, the `procs` key of `insights.json`) reads `Oracle: dodged 4 of 212 hits and dodges (1.9%, 12 ripples)`.
- **Sohtanate's Suffering** (`R.FOCUS_BOONS`; the maintainer, 2026-12-07: "How many times have we focused overall and cured two
  afflictions? Whats the usuage of this boon? Does that impact the weight, I think it should"; "How many times regardless of the
  negatives did that boons conditional(s) trigger"). Two lines, both captured (`kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt:103-105`
  and `:197-199`, a wade that held the boon): "You focus your mind intently on curing your mental maladies." is one FOCUS (the existing
  trigger `balances/009` calls `R.onFocus`; no second trigger has this pattern), and "Your intense focus lifts another malady from your
  mind." is the boon's extra cure (`highlighting/080`, `R.onFocusExtra`). The rip row has `focus` and `focusx` (always, 0 too; the
  database columns `ripples.focus` and `ripples.focusx` are null for an older client's ripple, and `wade_stats.focus_rates` leaves it
  out). Screen row: `Sohtanate's Suffering: we FOCUS 2.7 times a ripple (304 in 112 ripples); it cured 2 more in 2 FOCUS while held`
  (the second half: the ripples in which we held it). **It scores** (014, `W.focusCure` = 8 for each extra cure a ripple, `W.focusStupidity` = 15
  at a stupidity share of `immunityShare`): the gain is the FOCUS rate times 8; the cost "stupidity" is not the flat charge of a
  permanent affliction but 15 times how often stupidity comes (`ataxiaWades.affRate`, the immunity rule, 0.25 to 1.5 times), both from
  30 recorded ripples of 3 wades (`R.focusRate`, the `focus` key of `insights.json`). The gain counts only the FOCUS that got the
  extra cure: the boon cures one more only when a second mental affliction is there. The share is `focusx / focus` of the ripples that
  held it (`R.focusHeld`) from 20 FOCUS held (`W.focusHeldLeast`), else a fixed `W.focusShareGuess` = 0.5, UNMEASURED, and the reason
  says "estimate". A boon already held (an echo) gets no gain. Without the data the score is as for any boon with a cost.
  **The limit:** the count is on the FOCUS line, not on its outcome; the variants (Scrambledbrains, Fulminated) are UNVERIFIED.
  Also UNVERIFIED: the size of both weights, and what "muddled further" does to stupidity.
- **Legacy, Necrotic Aura and the cleave see only the basher's attacks**: their triggers (`denizen_attacks_misc_lines/021`, `024`, `026`)
  sit in the folder "Denizen Attacks / Misc Lines", which is on only while the basher is (`genrunning/003`). An attack made with the
  basher off counts in `nb`, and `wade_stats.procs` takes their base as `atk - nb` (`FOLDER_GATED`).
- **Evocation of Water and Air count nothing** (`R.PROC_UNCAPTURED`, v4.7.610): their triggers (`magi_offense_tracking/029`, `035`) match a
  wording INFERRED from Fire and Earth, and still paint it and stamp the basher's 30 s clock. A count from a guessed line is no data; the
  screen and the report say `no count (its proc line is not captured)`. A filed capture removes the boon from `R.PROC_UNCAPTURED` and enables its `R.BOON_LINES` row.
- **`lines`**: the first crit line of each tier in a client session, as the game wrote it. Our logs have none: 334 deletes the line while
  the basher runs. Read the `lines` column to capture "shattering" and "plane".
- **Cost**: each damage row and each prompt does a few table reads; the prompt does one read when no block is open. Every entry runs in
  `pcall` (the fault rule above).
- **Trigger 350 read no two-word type before 2026-12-04** (`\((\w+)\)`): "physical blunt" and "physical cutting", 70 of the 626 dealt rows in
  kb/raw, our quake among them, never reached `bashStats`, the DPS or this recorder. Now `\(([^)]+)\)`, as 351 reads its types.

**The data contract** (`out`, keys as `enc` sorts them): `atk`, `eq`, `bal` (attacks, and those that a cost line of equilibrium / balance
ended); `dmg` {type: damage of the attacks}; `crit`, `cdmg`, `pdmg` (crit attacks, their damage, the damage of the others); `tier`
{"2".."64": crit attacks by highest tier}; `pas` {type: passive damage}; `pcrit` (crit lines in passive blocks); `sec` (fight seconds,
the growth of `bashStats.combatTime`); `pk` {pick: [attacks, damage, crits]}, at most `R.MAX_PICKS` (24) names; `lines` {tier: line};
`procs` {boon: attacks in which it fired}; `nb` (attacks made with the basher off; only when there is one). A ripple that an older
version began has no `out` after a reload.

**The database** (`wade_db.py`): `offence` (one row per wade and ripple: the numbers above, `t2`..`t64`, `passive`, `fight`, and JSON in
`types`, `ptypes`, `lines`, `procs`, and `nb`; several rows of one ripple, cut by a reimport, add up) and `picks` (wade, ripple, pick, atk,
dmg, crit).
The database is rebuilt from its sources on each run, so a new table needs no migration.

**The analysis** (`wade_stats.py`; a ripple counts when it has seconds, is not partial, and has an `out` that is not damage with 0
attacks). `speed` takes the damage dealt a fight second only from ripples with an `out` (`dps_n` of them; the report's column says it):
before v4.7.610 trigger 350 read no two-word damage type, so an older ripple's `dout` is short.

- `offence`: per class and start ripple (1, 11, 21, 31): attacks a ripple, kills a ripple (table `kills`), attacks a kill, `p` = crit attacks /
  attacks, the tier counts, `m` = the mean multiplier (`TIER_MULT`: HELP 13.8, plane 64 UNCONFIRMED), `ratio` = mean crit attack / mean plain
  attack (a check of `m`, report only), `a` = the attacks' share of the damage that we dealt, `eq` = the share of attacks that equilibrium
  ended, `f` = fight seconds / ripple seconds, `share` per resistance type of our dealt damage.
- `crit_check`: the crit rate without and with crit-chance points held, and what +points and xfactor predict. In the report from 30 ripples
  on each side (`CRIT_CHECK_LEAST`).
- `ability_map` / `abilities`: a boon's skill comes from the round's own skip reason ("gust: no Evocation of Air boon"; a reason with a
  parenthesis names no boon: "no heal (no Hot Springs boon)"), or, for "Your <skill> deals N% increased damage", from a pick of that name or
  a command word that only one pick sends. Per pick: uses a ripple and a minute (a use is one D record; its R repeats are rounds that
  decided the same again while the queued command waited, not new uses), share of rounds, attacks recorded, share of our damage, damage an
  attack; per boon the same over the ripples where we held it. First numbers (2026-12-04, a database built from the profile; 59 Magi
  ripples with decision rows): QUAKE 4.3 uses a ripple while Evocation of Earth was held (44 ripples), 1.0 a minute; FLOOD 3.8 (Evocation of
  Water, 20 ripples), 0.8 a minute; ELEMENTAL SURGE and SUMMON ASHBEAST 22.2 (Aspect of Kkractle, 5 ripples); BLOODBOIL 8.8 (Hot Springs, 15
  ripples); Evocation of Air, Evocation of Fire, Master of Four and Winter's Heart were never held. Counting the R repeats as uses gave QUAKE
  5.3 and SURGE 60.0: a repeat is not a use. The one Magi boon of that kind in the library, Boon of the Lord Dragon
  (firelash +100%), names a skill that our basher never picks or sends (2026-12-04, all decision logs), so it gets no skill row; others
  name Psion shatter, Depthswalker degenerate and deteriorate, Jester bop, Alchemist wrack and the dragon's blast.
- `procs`: per class and proc boon, over the ripples where we held it: procs, attacks, crit attacks, procs per 100 attacks (per 100 crits
  when only a crit fires it: "When you critically strike"), procs a minute, and the chance and cooldown that its text states. A "/" line
  goes to the boon that we held. `counted` is False for a proc boon with no trigger (`PROC_COUNTED`, which a test keeps equal to
  `R.PROC_LINES`) and for one whose line is inferred (`PROC_UNCAPTURED` = `R.PROC_UNCAPTURED`), also when an older record names it.
  The base of Legacy, Necrotic Aura and the cleave is `atk - nb` (`FOLDER_GATED`, above).
- `focus_rates`: per class the FOCUS cures a ripple, and for each `FOCUS_COUNTED` boon (= `R.FOCUS_BOONS`, a test keeps them equal) the
  ripples that held it, their FOCUS and the extra cures.
- `shield_rates`: per class the ripples with a decision row, the wades, and the ripples with a shield pick (`SHIELD_PICKS`: basher
  shield and bloodshield, danger last stand and shield-safe stand), and the rate. The Maran card has no decision row, so it is not
  counted. Export key `shields` (`n`, `w`, `u`, `rate`), read by `R.shieldRate`. It scores a boon that takes shields away
  (014, `W.shieldsLostBase` 20 + rate x `W.shieldsLostPerShare` 200, at most 90; under 20 ripples or 3 wades of the class the guess 50 =
  Magi and Runewarden together, 17 of 116 ripples (15%), 4 wades, 2026-12-08; not charged for an echo of a boon we hold). The rate
  leaves out the cells where the basher refuses a shield by design (Reckless Rage held, Bravado, Rimewrought) and a wade whose recorded
  ripples have a gap (`join_decisions` folds the decisions of an unrecorded ripple into the latest recorded one). UNVERIFIED size. Why: the advisor recommended Reckless Rage at ripple 4 of wade
  198 for its +10% damage and charged nothing for the shields; the wade died at ripple 40 (2026-12-07).
- `dodges`: per class and dodge boon (`DODGE_COUNTED` = `R.DODGE_LINES`, a test keeps them equal): dodges, landed hits, attacks against us, rate.
- **The export** (`wade_report.hits_export`, `insights.json`) always has `off` (empty when nothing is recorded: the screen then tells "none
  recorded" from "an analysis older than our hits") and **no JSON null anywhere** (`no_null`): Mudlet's yajl reads a null as a userdata,
  which is TRUE in Lua, and the first draft of v4.7.610 (never released) read a missing `boost` as one (014 reads `tonumber(ab.boost)`).

**The screen** (`014`, `M.offenceRows`, under an option; nothing when `insights.json` has no `off`; the class is the wade log's own key,
`M.offenceClass`: 002 `M._charInfo`, so an Elemental Lord's "Earth Lord" reads the rows of "Earth"). One short line a fact, as the
other lines of the boon screen (above, "What comes back into the game"): the attacks a kill always, then each measured number that the
boon's effect acts on, then what the boon does, with its assumptions in the brackets. The ability and proc lines are built in
`wade_report.ability_line` / `proc_line`; the report keeps the long `ability_text` / `proc_text` (a minute, the chance that the text
states). The dps has one decimal below 10%; a gain from one boost to one type or skill says how it comes ("15% of 8%"). Lady Luck's
Legacy, Fulcrum's Legacy, Boon of the Lord Dragon and Arcane Mastery on the test file of 45 Magi ripples, then the other forms:

    attacks a kill: 3.2 (45 ripples)
    crits: 42% of our attacks (45 ripples)
    with it: ripples 2% faster (+4.1% dps, if it adds 3 points)
    equilibrium: 95% of our attacks (45 ripples)
    with it: ripples 6% faster (+13% dps, if the rate is x1.20)
    FIRELASH: 4.2 uses a ripple while held (45)
    FIRELASH: 12% of our damage (45 ripples)
    with it: ripples 5% faster (+12% dps: 100% of 12%)
    magical: 8% of our damage (45 ripples)
    with it: ripples 1% faster (+1.2% dps: 15% of 8%)
    Legacy: 9.5% of our attacks (42)
    Baron's Bro: 0.0% of our crits (3)
    our hits: 6 ripples recorded (10 needed)
    with it: +19% dps (+25% damage, -5% speed, if the rate is x0.95; from the text)
    with it: +6.0% dps (+3% crit chance, if it adds 3 points; Magi crits: 42% at x13.0, 45 ripples)
    our hits: not recorded (aconfig seebalances on)
    GUST: no count yet (never held in 55 ripples)
    Baron's Bro: no count yet (never held in a recorded ripple)
    Haskor's Bravado: no count (its proc line is not captured)
    Evocation of Water: no count (its proc line is not captured)
    while you possess the chrono blur defence: no number (it depends on that)

The model, from the row of the deepest start ripple at or below ours with 10 ripples (`OFFENCE_LEAST`, a local of 014): crit chance +c is **ASSUMED to add
c points**: dD = a (p' - p)(M - 1) / (1 + p(M - 1)), p' = p + c/100 at most 1; p already holds the crit boons that we have, so each further
one gains less. Crit damage +y% is ASSUMED to multiply a crit hit: dD = a p M y / (1 + p(M - 1)). Damage +x% counts only when it holds
always: dD = x/100; one type: x/100 x our share of it; one skill: x/100 x that skill's share. Speed +x% is ASSUMED to be a rate of x
(1 + x/100) for the resource that our attacks wait on: dS = a r x/100, r the share of attacks that it ends. A condition gives no number.
dR = (1 + dD)(1 + dS) - 1; fights are shorter by s = 1 - 1/(1 + dR), a ripple by f s (the `with it:` line), and a kill takes K/(1 + dD)
attacks (in `M.offenceGain`, `apk`; no longer on the screen). A slower speed ("recover 5% slower", Slow And Steady) is x = -5, a
rate of x0.95 (v4.7.621; before, the boon's speed half was not read). **With fewer than 10 ripples of the class we play** (the
maintainer, 2026-12-07: "calculate how much they increases our DPS", on a Runewarden screen with none), `textGain` (014) still gives
the `with it:` dps, from the text: all damage as attacks (a = 1), a speed only when it names both resources, no type or skill share
(those are the class's own), and a crit with the p and M of the class that has the most ripples recorded in all (a tie: the first class name), named on the row (crits come
with our level and gear more than with the class; an ASSUMPTION). No such class: a crit gives no number. **The score does not change** (test "the score never moves"): a score needs one
scale for health saved and time saved, and these numbers are its first half.

**One exception: a boost to one damage type moves the score** (the masteries; the maintainer, 2026-12-04: "these should state that and be
prioritized based on the class we currently are and the damage we do"). `M.typeDamageGain` (014) is the one rule: dD = x/100 x our share
of that type in the damage that we deal, from the row of the class that we play now (`M.offenceClass`) with 10 recorded ripples (`M.dealtShares`).
The screen shows dD on the `with it:` row and `M.scoreBoon` scores it as always-on damage of that size (`damagePerPct`, 0.8 a point:
+15% of 8% = 1.2 points). With fewer ripples of the class the old flat `damageTypePerPct` (0.3 a point: 15% = 4.5) stays, and the screen
says `our hits: N ripples recorded (10 needed)`. A class that deals none of the type keeps only the resistance half. The mastery family and
which boon word is which dealt type: `kb/mechanics/mnemosyne-boons.md`, "The masteries".

**After an attack switch (2026-12-10):** `ATTACK_SWITCHES` in 014 and `wade_stats` maps boon names to class, attack and damage type.
Toxicologist selects poison BITE. Serpent's Maw selects unblockable BITE, even with Toxicologist also held. These are separate
groups; the full measured mix of each group supplies every type boost, not just poison. The basher's proof is
`002_Class_Bashing.lua`, the v4.7.381 branch; `.claude/classes/serpent.md`, `venom_boons`, gives our measured change.
Warmarch also has a row: the Bard branch changes FLICK NOMOS to FLICK PAEAN and names psychic damage. Recorded mixes include
the other attacks in those ripples, including the Bard's punctuate overrides; they do not assume every hit uses the named attack.

020 snapshots the class and held boons when a ripple starts. Its completed `out.dmg` and `out.pas` stay in
`ataxiaTemp.wadeLog.mixRows` for this run, including across a pause, and clear on a fresh start or confirmed end. Partial rows and
damage without recorded attacks supply no mix. 014 uses matching live rows first, otherwise historical `off/<class>/<band>/mix`.
The historical groups come from the held-boon cells and `offence.types + ptypes`; they sum damage before taking shares. Live and
historical counts are not added, since the report may already contain this run. A resumed ripple counts once in the live group.

The score and screen both use `M.dealtShares`, including a switch boon being scored. Matching switch rows need no ten-ripple
wait; their actual count is shown: `poison: 5% of our damage (14 ripples); with BITE 92% (2 ripples)` is the task's example.
With no matching rows, `no bite ripples yet` replaces the gain and the type boost earns no estimated damage points. There is no
assumed BITE percentage. Without a known switch the existing class-wide rule and its minimum remain.

**What it does not say.** `a` is low for a class whose battlerage or boon strikes hit hard: on 2026-12-04 the culling blade was all of our
unblockable damage, 448,452 of 1,642,115 in rows A and C of `kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt` (42 attacks, all by
equilibrium; 25 passive blocks by a separate count, 24 by the coordinator's). Legacy fires "in the wake of your strike", also of the
culling blade: 2 of its 4 lines in that log came with it, and from v4.7.610 those are not counted (the cleave: 29 attacks of 42, from 43
lines). A pick that the round chose but the game refused keeps its label until the next round runs, or `R.PICK_TTL`. Proc boons with no
counted line: Antidexterous, Fae-Lapse, Child of Chaos, Haskor's Bravado, Might of Minia, Singed Flesh,
Siren's Song, Temporal Anomaly, Celestial, Blade of Celestia, Echoing Hydra, the kill procs (Abundance, Paean, Crystal Blue Protection,
Timeless Speed), the dragon blast procs, Organ Piercer, Disembowel, Pustules, Motley Bop, Scar of Creation, The Justice That Is; and
Dulkurio-ma, whose line is captured ("Memories of the hero Matic Ridley flood your thoughts, ...", the bravado log) and has no trigger;
and Evocation of Water and Air, whose lines are INFERRED (above).

## What the system decided: the decision log in the database

`wade_db.py` reads every `<profile>/decisions/*.log` (copied to `.wades/decisions/`, like the journal) and joins each row to the wade whose
time holds it: from the wade's first row to its last row + `TAIL` (30 s, for the death's last rows). Inside the wade a row goes to the ripple with
the latest start <= t (the first ripple when none has started). A row in no wade is dropped; `meta` keeps `decision_rows`/`decision_joined` and
`echo_rows`/`echo_joined`. The parser is `decision_import.parse` (D, R, E, e and # rows; `seq` has them in file order).

- **The clock.** The date is the day in the header (`started`, local time, as `getEpoch()` is on this machine). A row more than 12 hours before
  the row before it is on the next day. A small step back is not: an R row is written after the row that follows its run, so the times are
  not strictly in order (a strict "earlier = next day" put 33,000 rows in the wrong months). Part files go on from one another.
- **`decisions`** (wade, ripple, t, sys, kind, what, why, n, sec, sent): one row per D record. `sent` (2026-12-04): what the round sent,
  digits masked, at most `SENT_CUT` (200) characters; [Our hits](#our-hits) finds a skill by the command word in it. `kind` is `pick`, `hold`, or `none`. `what` is the text before the first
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

## Tagged boon lines (TASK L, 2026-12-10)

A boon line is tagged to its boon, or it is lost data. `020_Wade_Log.lua` owns
`R.BOON_LINES`; `tools/wade_stats.py` has the same names, trigger paths and kinds.
`tools/test_wade_analysis.py` compares them. The old `PROC_LINES`, `DODGE_LINES`
and `FOCUS_BOONS` are derived views, so their callers still work.

| Boon tag | Trigger | Kind | Capture state |
|---|---|---|---|
| Legacy | `denizen_attacks_misc_lines/021` | `proc` | Filed in kb/raw |
| Necrotic Aura | `denizen_attacks_misc_lines/024` | `proc` | UNCAPTURED |
| Cleave/Hammer and Nail | `denizen_attacks_misc_lines/026` | `proc` | Filed in kb/raw |
| Sharp Mind | `highlighting/040` | `proc` | Filed in kb/raw |
| Full Mettle Alchemist | `highlighting/047` | `proc` | UNCAPTURED |
| Timequake | `highlighting/048` | `proc` | UNCAPTURED |
| Baron's Bro | `highlighting/057` | `proc` | Filed in kb/raw |
| The Human Spirit | `highlighting/058` | `proc` | Filed in kb/raw |
| Evocation of Fire | `magi_offense_tracking/020` | `proc` | Filed in kb/raw |
| Evocation of Earth | `magi_offense_tracking/027` | `proc` | Filed in kb/raw |
| Master of Four | `magi_offense_tracking/032` | `proc` | Filed in kb/raw |
| Searing Light | `mnemosyne/088` | `proc` | Filed in kb/raw |
| Fae-Lapse | `highlighting/078` | `proc` | Filed in kb/raw |
| Oracle | `highlighting/079` | `dodge` | Filed in kb/raw |
| Sohtanate's Suffering | `highlighting/080` | `focus` | Filed in kb/raw |
| Revel in Slaughter | `mnemosyne/132` | `kill` | Filed in kb/raw |
| Master of Harmony | `mnemosyne/133` | `kill` | Filed in kb/raw |
| Tireless | `mnemosyne/134` | `kill` | Filed in kb/raw |
| Expansive Mind | `mnemosyne/135` | `kill` | Filed in kb/raw |
| Bodybuilder | `mnemosyne/136` | `kill` | Filed in kb/raw |
| Rage-Fuelled | `mnemosyne/137` | `kill` | Filed in kb/raw |
| Shattered Glass | `mnemosyne/138` | `kill` | Filed in kb/raw |
| Dulled Senses | `mnemosyne/139` | `ripple` | Filed in kb/raw |
| Miracle | `mnemosyne/140` | `cure` | Filed in kb/raw |
| Ankh's Blessing | `mnemosyne/141` | `ripple` | PROBABLE attribution |

`tools/check_boon_lines.py` checks every trigger call to `onProc`, `onRevel`,
`onForesight`, `onFocus` and `onFocusExtra`. A general call must name its boon.
The old no-argument entries are tagged by their registry trigger; `balances/009`
counts the FOCUS denominator for the `focus` kind, but cannot own its boon counter.
Each registry row must have an active trigger whose own file calls a valid counter
entry for that kind. Exact patterns must occur verbatim in a raw physical line;
legacy regex patterns must match a raw physical line. Clocks and ANSI colours are
removed for matching. The gate runs in local CI and the build workflow.

The uncaptured allowance is explicit. Evocation of Air and Water still have no
filed lines. The gate also found no raw capture for Necrotic Aura, Full Mettle
Alchemist or Timequake. Their older trigger comments cite captures, but searches
of `kb/raw/` and the profile's death logs found none. Their registry entries stay
for callers, and `onProc` refuses them with `boon line is uncaptured`. The report
and offer screen say no count. File evidence before removing the exception.

The new lines and their source clocks are in
`kb/raw/live/2026-12-10_boon_lines.txt:1`. The common Mnemosyne triggers count
Miracle for every class; `magi_offense_tracking/034` remains a highlight only.
Kill, cure and ripple kinds count each matching line. They do not use the attack
block or deduplicate simultaneous kills. Their zero counters are seeded only for
boons held when the ripple starts, in `out.procs`. Missing keys remain unknown;
a reload does not backfill an old ripple. When pieces merge, `wade_db.py` drops a
line-counted key if any non-empty piece lacked it, including pieces without `out`.
An explicit zero retains coverage; an empty boon-screen reimport does not remove it.
A partial ripple is excluded. If cost
lines are off, these counters survive in `out`; the existing attack analysis
still excludes a damage-only row with no attacks. `boon_lines()` reads the tagged
counters independently, over the complete recorded ripples held.

Kill rows on the offer screen and report read
`<boon>: N a ripple held (M kills a ripple)`. Both numbers use the same ripples.
Revel keeps its separate GMCP cure pairing and adds this line-rate row beside its
cure details. No new database column is needed: the existing importer preserves
`out.procs`. The client reads the report through the existing `insights.procs`
and `R.procLine` path. The legacy-view readers checked were `014_Boon_Advisor.lua`,
`020_Wade_Log.lua`, `tools/wade_stats.py`, and `tools/test_wade_analysis.py`.

Ankh's Blessing remains PROBABLE. The shared vitality line counts only while the
boon is held and `0 <= getEpoch() - goAt <= R.ANKH_WINDOW`. The window is an
attribution rule, not a measured cooldown (`020` sets `R.ANKH_WINDOW = 5`). A
later GO opens a new window. A vitality from another source inside it is still
indistinguishable; the report labels this limit.

Rage-Fuelled now arms `ataxiaTemp.brFreeCharge` from trigger `mnemosyne/137`,
independent of the recorder setting. Inside the tower, its game line also restores
`mnemRageFuelled = true` even when bookkeeping was false or absent; outside the tower
it refuses with `outside tower`. `340_Slain.lua` no longer guesses the
charge from a kill. The existing battlerage consumer still spends it.

Live verification is tracked in `docs/live-checks.md`, TASK L. Offline pattern
replay does not prove live Mudlet delivery or the vitality source.
