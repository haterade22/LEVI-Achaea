# Plan: what one stat point, or one boon, is worth to us

Status: planned 2026-12-04. Stage 1 ships with v4.7.610. The other stages are open.

## Goal

The maintainer, 2026-12-04, at the boon screen ("Poindexter ... +5 intelligence"):

> I'd be curious to track this data and show it. How much does 1 point or 5 points increase our damage and
> skills (skills scale off damage). Long project probably. But there is also diminishing returns, etc as you
> go higher. But would be cool to show if you take this boon it increases your damage or damage reduction or
> health by X amount

So each boon on the screen should say what it gives in our own units: damage, damage taken, health, mana.
The numbers come from our recorded wades, per class, never from a guess.

## What the game says (BASE)

`kb/raw/help/4.20_character-statistics.txt` (HELP 4.20, asked 2026-12-04):

- Strength: "relates to the physical damage you can deal out".
- Dexterity: "your ability to avoid getting hit in combat along with speed of performing some actions".
- Constitution: "your maximum health and endurance".
- Intelligence: "affects your maximum mana and magical damage".
- "There is a point of diminishing returns on stats, and stacking more points does not benefit you
  endlessly."

The help gives no sizes and no point where the returns fall. We must measure both.

## What we record already

- The four stats: the `stat` row of the wade log (`mnemosyne/020_Wade_Log.lua`, the `write(s, "stat", ...)`
  call), from GMCP; and the `visits` table of `tools/wade_db.py` (from the experience database).
- Maximum health and mana on each ripple row (`mhp`, `mmp`, 020).
- The boons held per ripple (`boons` table). A boon such as Poindexter states its stat change ("+5
  intelligence"), so the stats of each ripple are known even between two `stat` rows.
- From v4.7.610: our attacks per ripple, their damage per type and per ability, and the crits
  (`.claude/projects/mnemosyne/10-wade-log.md`).

## Stages

1. **Record (v4.7.610).** Our hits per ripple, per ability, with the crits. Done in that release.
2. **Health and mana per point.** Per class, fit maximum health against constitution and maximum mana against
   intelligence over the ripples. A stat changes inside a wade when a boon adds points, so the data holds
   pairs. Show the slope per point at our current value. A bend in the fit is the diminishing return.
3. **Damage per point.** Per class and ability, fit the damage of a non-crit attack against intelligence
   (magical types) or strength (physical types). Control for the start band of the ripple (1, 11, 21, 31),
   because deeper denizens resist more. Report a value only when the stat took 3 or more values with 30 or
   more attacks each, with its range. "Skills scale off damage" is measured directly: each ability has its
   own fit.
4. **Avoidance.** Dexterity against the share of denizen attacks that miss or are dodged. This needs the
   captured miss and dodge lines first; a stage of its own.
5. **The screen.** Each boon with a stat or a damage effect gets one line, for example
   `your wades: +5 intelligence = about +410 mana and +3% magical damage (measured, 120 ripples, +-1%)`.
   With too little spread in the stat, the line says so. The score changes only after the maintainer has
   seen these numbers (the same rule as the offence lines of v4.7.610).

## Open

- Whether a stat changes the crit rate or the speed of an action (HELP: "may affect other things"). The
  per-ripple data of stage 1 can show it.
- Where the diminishing return starts. The fit of stages 2 and 3 shows it only where our stats have been.
