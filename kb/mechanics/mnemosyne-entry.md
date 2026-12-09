---
topic: mnemosyne-entry
confidence: mixed (tagged per claim)
sources:
  - kb/raw/live/gowade_session_2026-12-02.txt
  - kb/raw/abadmin/alchemy_astronomy_16.txt
  - kb/raw/abadmin/attainment_multiclass_2686.txt
  - maintainer's verbatim live paste, 2026-12-09 (aggression refusal; .tmp/bp/fix_gw.md)
code:
  - src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/019_Go_Wade.lua
last_verified: 2026-12-09
---

# Before the wade: the way in, the channel, and buffs from another class

All timings are OURS (class Magi, the Aldar Diadem worn). "Session" is
`kb/raw/live/gowade_session_2026-12-02.txt`.

## The wade is a 5 s channel

- `WADE MNEMOSYNE` at "A shattered statue" (room 68155, the ruins of Seleucar). Cost: 3.0 s of balance.
  "You begin to wade out into the depths of the Mnemosyne, ...", then 5.0 s later "You silently slip
  beneath the water and the world is as it once was." and the boon screen. **CONFIRMED (live)**, session,
  10:31:44.949 to 10:31:49.946.
- **It breaks off:** "You cease wading into the depths of the Mnemosyne." Seen twice. The first time, our
  elemental channels went up during it. The second time curing was off; the cause is not in the text.
  **CONFIRMED (live)** that it breaks; **INFERRED** that an action of ours is the cause.
- `WADE` with no argument gives the syntax list: MNEMOSYNE, INSPECT <person>, STATUS, LEAVE, SKIP <stone>,
  INVADE <target>.

## The way to the statue

- Room 21722 (Sea Lion Cove) holds a portal. `TOUCH PORTAL` moves us to room 1226 (Rageteeth Beach): "As
  your fingertips break through the swirling mist of a shimmering portal, ...". The artefact reference names
  the enchanted pebble for this portal (`docs/artefacts-reference.md`). **CONFIRMED (live)** that it takes us.
- From 1226, `SAY DUANATHAR` (eagle wings) lifts us to "On the clouds", room 51188 in "Meropis skies". GMCP gives
  the name as "On the clouds (indoors)". This is NOT room 3885, the clouds of Sapience: it has no `in` exit.
  `WEST` from it is the statue. **CONFIRMED (live)**, `kb/raw/live/coin_flip_2026-12-02.txt`
- Room 68155 and its neighbours are not in the Mudlet map (2026-12-02), so no speedwalk leads there.
- The walk from near the Sapience clouds to 21722 took 12.2 s.

## Buffs that stay when we change class

- `CLASS SWITCH <class>` costs 4.0 s of balance: "You are now a member of the <class> class." With our stone
  of the lesser lorewarden we went to Alchemist and back in 7.4 s (10:10:54.886 to 10:11:02.264). The AB text
  gives 12 hours without an artefact. The ordinary switch cooldown refusal line is **UNCAPTURED**. **CONFIRMED (live)**
- **Aggression refusal:** "You have been aggressive too recently to switch class." **CONFIRMED (live)**,
  the maintainer's verbatim paste, 2026-12-09 (`.tmp/bp/fix_gw.md`, TASK). The aggression duration is **UNKNOWN**.
  This line gives no remaining time and does not establish that the lorewarden switch cooldown measures aggression.
  `gowade` waits on this line only during a pending switch. Its retry interval (`G.SWITCH_RETRY = 8` s) and wait
  limit (`G.AGGRESSIVE_WAIT = 300` s) are OUR policy in `mnemosyne/019_Go_Wade.lua`, not game timings.
  The normal `G.SWITCH_LIMIT = 100` s does not run during this wait. At the wait limit it stops for both buff
  and return switches. On success it echoes the observed refusal-to-success wait; no duration is saved.
- A switch drops the defences of the old class (diamondskin, shroud and stoneskin were seen), and the game
  says "All your defence priorities have been reset to defaults."
- **Astronomy** (Alchemist, `ASTRONOMY EMPOWER ME`, 3.12 s of equilibrium) and the three runes
  (Runewarden, `SKETCH <rune> ON ME`) stay on us after the switch back. The GMCP defence is `astronomy`.
  Astronomy needs the city's orrery: three alchemists must focus it, and it resets each Sarapin.
  **CONFIRMED (live)** that they stay; the orrery rule is AB text.
- **No focus, no empower.** Without the focus, `ASTRONOMY EMPOWER ME` answers "Your city is not focusing upon an
  astronomical body.", and no "Equilibrium used" row follows. Our own `ASTRONOMY FOCUS ETHIAN` at Mhaldor's orrery (OURS:
  "Equilibrium used: 6.25s.") did not change the answer less than 10 s later, which fits the AB rule of three
  alchemists. **CONFIRMED (live)**, 2026-12-04 (`kb/raw/live/gowade_refusals_2026-12-04.txt`). `gowade` skips astronomy
  on that line (v4.7.604).
- **A rune that is on us already:** `SKETCH` answers "There is no need to duplicate runes.", and no "Balance used" row
  follows. **CONFIRMED (live)**, same file. The runeblade job (`gear_system/003`) reads the same line as "already there".
- **The runes are no GMCP defence.** Only `LOOK ME` shows them: "A rune shaped like a mighty oak" (jera),
  "A rune resembling an elk" (algiz), "A rune like a lion" (berkana), each "has been sketched onto him."
  The server wraps that text anywhere. Balance: jera 1.8 s, algiz and berkana 0.9 s. **CONFIRMED (live)**

## DEF shows the experience and critical bonus

`DEF` prints "You are benefitting from a 15% bonus to experience gain." and "You are benefitting from a 12%
bonus to critical hits." Heads of the faceless coin moved the first row from 5% to 15%, and added a row of its own:
"You have an experience bonus from a faceless coin lasting another 59 minutes." The row drops the seconds (2 s after the
flip it said 59). **CONFIRMED (live)**, `kb/raw/live/coin_flip_2026-12-02.txt`
