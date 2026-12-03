---
topic: defences
confidence: CONFIRMED (our logs, each row below with its log)
sources:
  - kb/raw/logs/ours/2026-12-02_105932_Aegoth.log
  - kb/raw/logs/ours/2026-10-27_112717_Tabethys.log
code:
  - src_new/triggers/levi_ataxia/for_levi/leviticus/other_things_fading/010_Shield_Broken_By_Another.lua
  - src_new/triggers/levi_ataxia/for_levi/leviticus/400_Rebounding_Strip.lua
last_verified: 2026-12-02
---

# A shield or an aura that ANOTHER player breaks

In a group an ally often breaks the target's shield before we do. Our own breaks have their triggers (228, 400 and the class ones).
These are the rows for somebody else's. `<A>` is the breaker, `<T>` the one who loses the defence.

## The magical shield

| Row | Who |
|---|---|
| `<A> razes <T>'s magical shield with <weapon>.` | a weapon class, RAZE |
| `<A> whirls <weapon> above <his> head, before delivering a single terrible blow to <T>'s magical shield.` | Two Handed Knight (Agathon, 2026-12-02 11:04:08.20 and 12.11) |
| `The shadow of <A> suddenly comes alive, leaping forward to hammer at the magical shield surrounding <T> in a silent frenzy of blows. ...` | Akri, Vrox, Morduck: the player's own shadow. The class is not checked. Longer than one row |
| `The magical shield surrounding <T> suddenly shatters for no visible reason, flames spontaneously igniting upon <her> skin.` | no name |
| `The magical shield surrounding <T> is torn apart from within as the black cloud struggles free.` | no name |
| `<A> summons a blade of condensed air and shears cleanly through the magical shield surrounding <T>.` | Jakiro, a Magi that day |
| `A massive, translucent hammer rises out of <A>'s tattoo and smashes <T>'s magical shield.` | the hammer tattoo, any class |

A new shield comes fast: Xylarys had one 2.5 to 3.0 s after each break (11:04:08 to 11:04:18).

## The aura of rebounding

| Row | Who |
|---|---|
| `<A> razes <T>'s aura of rebounding with <weapon>.` | a weapon class, RAZE |
| `<A> swings <weapon> in a single, powerful blow at <T>, shattering <his> aura of rebounding.` | a flail (8 rows in our logs, all an aura, none a shield) |

A break of the aura means that no shield is in front of it, so trigger 400 clears both.

## Why it matters

On 2026-12-02 three of our five meteorites went at Xylarys's shield after an ally had broken it. The game's answer is "You sense your
arcane work unravel as no wards are found to shatter." (`general/024_Meteorite`). Each cost 1.87 s of equilibrium (OURS), but none was an empty round: the cast itself grows the resonance and gives its afflictions, also through a shield (`.claude/classes/magi.md`, "Meteorite Shield Breaking"). A meteorite arrives 3.4 to 4.0 s after the cast, so one that is cast at a shield can
also arrive after an ally broke it. ERODE breaks a shield at once; our Magi uses it when a kill waits behind the shield.
