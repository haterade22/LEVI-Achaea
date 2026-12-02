# EPITOMISE

A defence of AVOIDANCE (a general skill, 60,000 skillpoints), so every class can have it. The game's record
(`kb/raw/abadmin/avoidance_epitomise_3261.txt`): "Nine seconds duration", "Fifty seconds cooldown", "When multiple attackers
attempt to assault you, they will find that many of their attacks outright miss." No balance or equilibrium cost is
named. Not while paralysed, not while entangled.

## What it does

**While it is up, the user's attacks can miss it, with the line** (PLAYER: the user, 2026-11-11,
"'preternatural grace' - this means he used Epitomise which is why we missed"):

    <name> moves with preternatural grace, confounding <attacker> with <his|her> perfect footwork.

- In the 2026-11-11 Serpent group log (the user's screen log, not filed: it holds party chat)
  Crixos took 9 of our 34 DSTABs this way. Layta did the same to Crixos and to Akri (rows 1173,
  1213). The attack is lost; the line names no venom and no affliction.
- An earlier note of ours called the line "not a class skill", because a Magi printed it too.
  That was wrong: it is the defence, whoever has it.

## Its own lines (Mystor's logs, 2026-10-11)

- Up: "<T> moves with the grace of the wind, <his|her> stance the epitome of perfection beneath the
  flurry of blows." ([fight FceAmb0o](../combat/fights/2026-10-11_mystor_shikudo-vs-infernal-dwc_win_FceAmb0o.md):77)
- Down: "<T> no longer moves with such sublime alacrity.", 8-9 s later (same page).
- A second send while it is up printed nothing.

## OURS (two group fights, 2026-12-02)

Source: `kb/raw/logs/ours/2026-12-02_104923_Harkon.log` (first use 10:49:54.53) and `kb/raw/logs/ours/2026-12-02_105932_Aegoth.log` (second use 11:04:17.43).

- **Our rows.** Up: "You stand tall, an image of perfection with every flawless move and counter, ...". Ready: "You may once more
  epitomise martial perfection." On its cooldown: "You may not strive to epitomise martial perfection again so soon after doing so
  previously." Impaled: "You are impaled and must writhe off before you may do that."
- **An attack it avoided:** "Blood sings in your veins as you move with preternatural grace, slipping out of Ada's line of sight as
  your instincts scream a warning." Seven of them in the two uses, from Ada (Sentinel) and Murray.
- **Times:** up 8.1 to 9.0 s, ready again 49.3 to 49.9 s after it went up. Xylarys: 8.6 s.
- **Weapon attacks only, as far as we saw (a small sample).** The attacks it avoided came from Ada, Murray, Aegoth and Makaeyla. No
  spell of Haeron (Magi) was avoided, and the one meteorite of ours that arrived while Xylarys's was up landed (11:04:15.47). So
  a Magi stays on a target with EPITOMISE up.
- **What our code does:** `.claude/projects/defense/README.md`, "Group danger". Trigger `703_Epitome` announces an enemy's.

## Open

- The miss chance, and whether any spell can miss.
- Whether our weapon offences should hold or switch while it is up (8-9 s). Only the box says so today.
