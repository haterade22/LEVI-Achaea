# Outside basher review: AchaeaBashingScript Bashing v1.10 and BashingPlugins (2026-12-07)

The maintainer, 2026-12-07: "we should deeply review both of these things, in its entirely to see what we can
incorporate into our own systems. Like what do they do better, more effective, more efficent overall".

- Bashing core: https://github.com/AchaeaBashingScript/Bashing/releases/tag/v1.10 (`script.lua`, 2,617 lines;
  `Bashing.xml`; the release `Bashing.mpackage`, whose `script.lua` is the same as the tag).
- BashingPlugins: https://github.com/AchaeaBashingScript/BashingPlugins/tree/257e44c89cbf01143ae352bf2f204e4920a8fb59
  (10 files).

Read in full by an Opus subagent; none of their code was run. Their line numbers are at that tag and commit. Our
line numbers are at main 7d17495b. Each UNVERIFIED item needs a game capture before it is built.

## Licenses

- Bashing core: MIT, (c) 2013-2014 Florian Scheel. BashingPlugins: MIT, (c) 2015 keneanung.
- MIT lets us copy their code if each copy keeps their copyright line and the MIT text. Ideas and game lines need
  no notice. Almost everything worth taking is an idea, because their code is built on their own tables.

## What to adopt, ranked

1. **Send the bashing round as one server alias** (large; high risk in one step, medium in stages behind a flag).
   They queue the alias name once per swing (`script.lua`:806-823); the game's "Running queued freestand command"
   line queues the next one (`:860-891`). Between swings they rewrite only the alias body, and only when its text
   changed (`:2099-2113`). An idle round is `echo Bashing idle` (`:492-506`), not a cleared queue. A shield breaker
   goes in front with `queue prepend freestand` (`:845-851`).
   Ours: each rebuild (at most every 0.3 s) sends `queue addclearfull freestand stand;<round>` (`basher/001`:3190;
   `genrunning/004`:35, 248-255). Mudlet splits the `;`, so only `stand` is queued (CONFLICTS #53). Our alias mode
   is off while the basher runs (`ataxia/003`:400).
   Why theirs is better, from our own logs (`kb/mechanics/balance-and-queueing.md`:128-135, 240-245): on the raw
   path an outdated attack fired in 15% (Monk) to 33% (Infernal) of queued attacks, and the game refused 0.77
   commands per recovery; on the alias path, 1 in 110 and 0.09. With no `addclearfull` between swings, a queued
   shield, rider or DIAGNOSE is no longer deleted (the cause behind `basher/README.md`:150-181).
2. **Dragon: incantation instead of gut when the target resists cutting** (small, low risk).
   Theirs: `DragonAttackStrategy.lua`:149-159, 73-103. Ours: we record resistances from CONSIDER
   (`basher/001`:3340-3419, trigger 771), but the Dragon round (`basher/002`:100-129) never reads them; only the
   Psion (`:1080`) and the Bard (`:1465`) do. Check first: incantation's damage type is not in `kb/` (UNVERIFIED);
   ask `AB DRAGONCRAFT INCANTATION`.
3. **Handle `gmcp.Char.Items.Update` for the room** (small, low risk). Theirs merges each update into the stored
   item and drops a target that becomes invalid (`script.lua`:1549-1574, 1609-1647). Ours handles List, Add and
   Remove only (`update_stuff/003`:15-18; no match for `Char.Items.Update` in `update_stuff/`). Check first: that
   the game sends such updates (UNVERIFIED; no match in our logs).
4. **Read the room's denizen list together with its room** (small to medium, medium risk). They hold the list until
   the next `Room.Info` (`:1655-1674`, `:1850-1900`). Ours reads the area name when the list arrives
   (`update_stuff/003`:119-131); if the list comes first, the first room of a new area is learned into the old
   area. Check first: the GMCP order at an area border (UNVERIFIED).
5. **Battlerage readiness from `IRE.Display.ButtonActions`** (medium, low risk; a backstop that clears a stale
   cooldown belief). They read `highlight == 1` (`:2440-2456`, `:626-627`). Ours uses the "You can use X again"
   lines and timestamps (`basher/011`, trigger 329); we subscribe to `IRE.Display 1` (`039`:51) but never read it.
   Check first: capture the payload while bashing (UNVERIFIED).
6. **Read battlerage records from the game at login** (`Char.Skills.Get`, `:2375-2438`) as a warning when the
   game's rage or cooldown differs from our tables (`basher/001`:3426-3437, the `*_BR` tables in `basher/002`; two
   costs were wrong until 2026-11-13). Medium, low risk.
7. **Export and import of target lists** (`:2543-2590`; no match in `basher/`, `genrunning/` or `aliases/`). Small;
   useful for other players.
8. **Learn a target only after a kill, as an option** (`Bashing.xml`:36-55). Ours learns every denizen in sight
   (`update_stuff/003`:119-131). Small; the maintainer's choice, not a fix.
9. **A named hunting trip with its own clock** (`ktrip start/stop`, `:2458-2500`). Small, low value.

Not worth taking: their flee logic, battlerage strategies, affliction timers (ours: `basher/008`:56-81), runaway
attack resync and per-room target order.

## Where we are already better

Flee and danger handling (time to death, the shield ladder, last stand, numbness debt, hidden health); the whole
tower (explorer, swarm, pulls, kite, legend deck, wade database); walking (area bash, paths, walls, mounts); 22+
class rotations with riders and AoE; battlerage per class from the denizen affliction model; resistances kept by
name; gold, DPS and damage statistics, the mob damage database, the decision log and the test suite.

Bugs in their v1.10 not to copy: `setThreshold` ignores its argument (`:1482-1487`); `exits ~= {}` is always true
(`:1883`); `rageAvailable` has no nil check (`:2443`).

## Not covered

Their wiki, issues and pull requests; any live game check; all of `basher/001` (4,337 lines) and `basher/002`
(5,573 lines) on our side; whether our party-follow stops between the leader's target calls.
