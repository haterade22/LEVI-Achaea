# Walls across an exit, and the jumps over them

A wall stops a walk. A LEAP crosses it on foot and a MOUNTJUMP crosses it from the saddle. Our handler is
trigger `766_Wall` with `ataxiaBasher_wallBlocked` (`basher/013`); the explorer has its own
(`.claude/projects/mnemosyne/07-explorer.md`, "Wall-leap navigation").

| Fact | Source |
|---|---|
| A walk into a wall prints `A wall blocks your way.` The exit stays in the exit list | LOG, OURS: `raw/live/wall_mountjump_2026-12-02.txt` (wall of stone); `raw/logs/ours/2026-10-27_135412_Tabethys.log`, 14:00:03 (icewall) |
| LEAP is refused from the saddle: `You cannot do that while mounted.` | LOG, OURS: the same file, 11:06:07, 11:06:18 and 11:06:19 |
| MOUNTJUMP (short form MJ) crosses a wall of stone: `You pull back the reins on your mount and jump off to the north.` | LOG, OURS: the same file, 11:06:20 |
| MOUNTJUMP costs 1.0 s of balance, and it needs no arms and no legs | LOG, OURS: `Balance used: 1.0s.` (11:06:20); ABADMIN: `raw/abadmin/riding_mountjump_1521.txt` |
| LEAP on foot crosses an icewall: `You bunch your powerful muscles and launch yourself in a majestic leap westwards.` | LOG, OURS: `2026-10-27_135412_Tabethys.log`, 14:00:03 |
| Our own icewall (`point <Bracers of Frost> south`) prints `You raise your hands dramatically and summon an icewall to the south.` and costs 2.45 s of equilibrium. Trigger `281_Auto_Tumble` reads the line | LOG, OURS: `raw/live/icewall_pull_death_2026-12-03.txt`, 10:24:12.582. The cost is OURS (Aldar Diadem worn), not a base cost |
| A jump over a wall is refused on one hurt leg, from the saddle too: `Both of your legs must be free and unhindered to do that.` A TUMBLE (`Balance used: 8.1s.`) goes out on that leg. Treat the refusal as hurt-leg evidence even when our tracker misses it; `ll1` covers both crippledleftleg and brokenleftleg | LOG, OURS: the same file, 10:24:12.582 and 10:24:14.791; `raw/live/2026-12-10_airborne_leap_death.txt:546`; prompt keys: `src_new/scripts/levi_ataxia/levi/ataxia/008_Affliction_Colouring.lua:91`, `:96`; ABADMIN `raw/abadmin/survival_tumbling_1393.txt:19`: `Requires legs: 0` |
| A river current that pushes us against an icewall prints the SAME wall line. We did not walk | LOG, OURS: `2026-10-27_135412_Tabethys.log`, 13:59:17, 13:59:26, 13:59:39 and 13:59:49 |

Not known: whether a wall of any kind also stops a MOUNTJUMP, and which line it prints then.
