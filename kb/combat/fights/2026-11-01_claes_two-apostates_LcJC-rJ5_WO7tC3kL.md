# Two Apostates against the same Runewarden: one won in 49 s, one lost in 403 s

> Sources, both Claes's own logs (Runewarden, sword and board):
> - **Pharaus** (Apostate) beats Claes: `kb/raw/logs/2026-11-01_claes_runewarden-vs-apostate_loss_LcJC-rJ5.txt`, cited **Lc**.
> - **Proficy** (Apostate) loses to Claes: `kb/raw/logs/2026-11-01_claes_runewarden-vs-apostate_win_WO7tC3kL.txt`, cited **WO**.
>
> Written and measured 2026-12-03. Row numbers here are FILE LINES, from 1 ([foundations](../../mechanics/foundations.md) counts Claes's logs from 0).
> Each time is ANOTHER PLAYER's, and their artefacts are not known. Afflictions are what Claes's prompt shows.

## Why this pair is worth a page

The victim, the victim's class and the victim's curing system are the same, and both attackers are Apostates. So the difference shows how the class is played.
It is one fight for each player. Claes also moved more and raised more cursewards against Proficy, so it is no clean experiment.

## The numbers

All values are from the first stare to the death.

| | Pharaus (Lc) | Proficy (WO) |
|---|---|---|
| Result | won: truelock, sleep, two tramples, VIVISECT | lost: impale, disembowel |
| Time | 48.9 s | 403.4 s |
| DEADEYES rounds (always two stares) | 20 | 130 |
| Time from one round to the next, under 10 s | median 1.95 s (n=19) | median 2.04 s, mean 2.28 s (n=125) |
| Afflictions on Claes, mean over time | 6.7 | 2.1 |
| Asthma on Claes | 63% of the time | 16% |
| Paralysis on Claes | 66% | 32% |
| Impatience on Claes | 83% | 39% |
| Asthma episodes | 2: 10.6 s and 16.8 s | 17: median 2.7 s, longest 13.7 s |
| Softlock (asthma, anorexia, slickness) | 46% of the time | never |
| Slickness or anorexia on any prompt | yes | never, in 130 rounds |
| Rounds in which a paralysis landed | 14 of 20 | 109 of 130 |
| Paralysis as the first curse / as the second | 10 / 4 | 30 / 79 |
| First curse lost to clumsiness | 1 | 19, of them 6 in the 21 rounds that began with asthma on Claes |
| DISFIGURE | 0 | 3 |
| Cursewards that Claes raised | 1 | 5 |
| Room descriptions that Claes saw | 2 | 21 |

## What Pharaus did with the asthma

The order, with the time from the first stare:

| Time | The two curses, in the order they landed | Row (Lc) |
|---|---|---|
| 20.6 s | paralysis, **asthma** | 535-539 |
| 24.2 s | paralysis, impatience | 593-596 |
| 26.3 s | paralysis, **manaleech** | 631-635 |
| 27.7 s | **anorexia, slickness** (SICKEN with manaleech up) | 671-675 |
| 32.2 s | weariness, asthma again (Claes had cured it) | 787-791 |
| 34.4 s | breach (Claes's curseward was up for one round), impatience | 846-858 |
| 40.6 s | sleep, and Claes falls | 931-941 |
| after it | two ankheg tramples break four limbs, then VIVISECT | 960-997, 1050-1060 |

From asthma to the softlock it took 7.1 s and four rounds. Our own lock mode uses the same order behind asthma
(`apostate.selectPrimaryCurse`): manaleech, impatience, sicken, anorexia.

## What Proficy did with the asthma

Claes had asthma at the start of 21 rounds. These rounds landed impatience 6 times, weariness 5 times, stupidity 3 times and manaleech 3 times, and
clumsiness took the first curse 6 times. No round brought slickness or anorexia. The longest chance was 302.8-313.1 s (WO 5040-5254), six rounds in a
row with asthma on: two failed first curses, impatience twice, weariness, and manaleech only in the last one.

So in this fight asthma did not stay, and when it stayed the next lock piece came too late. Both happened. The log cannot say how much is the system, the
clumsiness, or Claes's movement and runes.

## What the pair shows about tempo

- **A clumsy Apostate lost the FIRST curse, and never the second: 20 of 20 here** (Lc 303; WO 356, 1884, 1935, 2102, 2566, 3530, 3562, 3606, 3695, 3735,
  4532, 4779, 4818, 5042, 5122, 5975, 6115, 6609, 6702), and 5 of 5 in [Mystor's fight against Agathon](2026-10-11_mystor_shikudo-vs-apostate_win_LcJC-rJ5.md).
  The victim sees the stare line, then "A frustrated frown crosses the face of X.", then the second stare line with its affliction.
- **So the second place is the safe one, and the three Apostates used it in two ways.**
  - Agathon typed paralysis second in 104 of 114 sends and never first. Proficy landed it second 79 times and first 30 times. Clumsiness then took the
    lock piece and left the paralysis: 5 of 5 times for Agathon and 14 of 19 for Proficy.
  - Pharaus landed it first 10 times and second 4 times. From the asthma to the softlock, each lock piece came in the second place or with no paralysis
    in the round. The one failed first curse left a weariness (Lc 302-306).
  - The maintainer's rule is paralysis second, because it slows the other player down (`kb/raw/players/apostate-tempo-user-2026-12-03.txt`). These logs do
    not decide between the two: Pharaus lost one curse in 20 rounds, so the order cost and gained almost nothing in that fight.
- **What paralysis did to Claes:** Claes's next attack came 1.09 s after balance (median, n=35) while paralysed, and at once (0.00 s, n=68) while free, in WO.
- **What Claes's paralysis did to Proficy:** Proficy ate a magnesium in 83 of the 125 gaps. Those gaps had a median of 2.06 s against 2.00 s, which looks like nothing.
  Their slow end was different: p90 3.15 s against 2.24 s.
- **What a slow round gave Claes:** two or more herbs in 18 of 27 rounds when the gap was over 2.6 s, against 19 of 84 when it was 2.15 s or less.
- **DISFIGURE moved the next round:** 2.65 s (WO 1888) and 2.83 s (WO 5126) to the next stare. After the third (WO 603) the fight stopped for 24 s.

The general rule from these numbers is in [foundations, "Tempo"](../../mechanics/foundations.md#tempo-what-a-delay-buys). How we play it is in
`.claude/classes/apostate.md`, "Tempo".

## Method and limits

- A round is two stare lines less than 0.4 s apart. A gap is the time between the first stares of two rounds, and gaps of 10 s or more are left out (the fight had stopped).
- A row's time is the stamp of the next prompt. Margins under 0.5 s are not resolved for a single event, so read the medians and the counts, not one case.
- Shares of time use the intervals between prompts up to 3 s long (44 s of Lc, 385 s of WO).
- "Landed" counts the game's gain line or the logger's `[AFF]` row after the stare. A few stares printed neither, and are not assigned (four of Proficy's
  260). An `[AFF]` row stands for a gain and for a cure, so the count reads only the rows directly after a stare.
- "First" and "second" are the order of the two stares. DEADEYES delivers in the order that was typed (`kb/CONFLICTS.md`, Resolved 2026-10-11).
- Not known: the date of the fights, the artefacts of all three, and what Pharaus and Proficy typed (no MIND SAPIENCE in these logs).
