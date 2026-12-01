---
topic: defences
confidence: CONFIRMED (live list); the mismatches below are unverified
sources:
  - kb/raw/live/def_all-defences_2026-10-10.txt
  - kb/raw/live/curing-priority-defence-list_normal_2026-10-10.txt
code:
  - src_new/scripts/_groups.yaml          # ataxiaTables.defences (client name -> server name)
  - src_new/scripts/levi_ataxia/levi/ataxia/deffing/002_Deffing_Up.lua   # systemDefup
last_verified: 2026-10-10
---

# Defences

Defences are the other half of curing. SSC keeps a defence up when it holds a
`CURING PRIORITY DEFENCE <name> <1-25>` (the game sets no default, see
[../curing/server-side-curing.md](../curing/server-side-curing.md)). Opponents strip defences,
and several curatives raise them (see [../curing/curatives.md](../curing/curatives.md)).

## The game's defence names (live, 279)

These are the server-side names the game listed on 2026-10-10. A few fight lines that were mixed
into the paste have been left out. Any name we send in `curing priority defence <name> ...` should
be one of these.

accursedresolve, acrobatics, affinity, agithtailegend, aiming, airpocket, alertness, alligatorlegend, amamaalierlegend, antiforce, arcaneshield, arctar, aria, arrowcatching, astralform, astronomy, auroragrace, avoid, balancing, barkskin, basking, battlesong, bedevilaura, belltattoo, blackboarlegend, blackwind, bladefire, blademastery, blessingofthegods, blindness, blocking, bloodquell, bloodscent, bloodshield, blunder, blur, boartattoo, bodyaugment, bodyblock, boostedregeneration, brains, bulk, chameleon, chargeshield, circling, circulate, clinging, cloak, cohesion, coldresist, consciousness, constitution, curseward, dawnhand, deafness, deathaura, deathsight, deflect, deliverance, demonarmour, demonfury, density, devilmark, devour, diamondskin, disassociate, disperse, distortedaura, dodging, dragonarmour, dragonbreath, dreyvoslegend, drunkensailor, durability, dustform, eaglelegend, earthshield, eavesdropping, electricresist, elementalpurity, elusiveness, embattled, encircling, enduranceblessing, endure, enhancedform, epitomise, evadeblock, evasion, extispicy, extrusion, eyes, faith, fangbarrier, fervour, firefly, fireresist, fireshroud, firstaid, flailingstaff, fleetness, freedom, frenzied, frostshield, fury, ghost, golgothagrace, greased, gripping, grookbubble, groundwatch, guidedstrike, guisecurse, harmony, haste, hawkstep, heads, heartsfury, heldbreath, heresy, hiding, hyperfocus, hypersense, hypersight, immunity, incandescence, indomitability, insomnia, inspiration, insufflate, insulation, ironform, ironwill, joints, kaiboost, kaitrance, karthweatherweaving, karthwisdom, knightsvigil, kola, laelegend, lament, lay, leechlogograph, levitating, lifebond, lifegiver, lifesteal, lifevision, lipreading, magicresist, maticlegend, megalithtattoo, mentalclarity, mercury, metawake, mindcloak, mindnet, mindseye, mindtelesense, mistral, moontattoo, morph, mosstattoo, mouths, nicatorlegend, nightsight, numbness, oxtattoo, pacing, painshift, panacea, phased, pinchblock, placement, poisonresist, potentiate, preachblessing, precision, prismatic, projectiles, promosurcoat, psibreakthrough, psicomprehend, psitranscend, psivanish, putrefaction, rebounding, reflections, reflexes, regeneration, resistance, retaliation, retribution, ruin, rupturesight, satiation, scales, scholasticism, scouting, seasonelegend, secondsight, secondskin, seleucarianinspiration, seleucarianmight, selfishness, setweapon, shadowveil, shield, shieldlogograph, shikudoform, shinbinding, shinclarity, shinperfection, shinrejoinder, shintrance, shipwarning, shroud, skysight, skywatch, slippery, softfocusing, songbird, soulbleedarmour, soulbleedcling, soulcage, speed, spinning, spinningstaff, spiritbonded, spiritwalk, splitmind, standingfirm, starburst, stealth, stonefist, stoneskin, strata, sulphur, susurrating, swiftcurse, sympathy, tekurastance, telesense, temperance, tempest, tempo, tentacles, thermalshield, thirdeye, tin, tongues, toughness, treewatch, tremorsense, truestare, tumors, tune, twoartsstance, unbowed, undeathvisage, unnamablepresence, vengeance, venomsacks, vigilance, vigour, viridian, vitality, ward, waterwalking, wavedance, weakvigour, weathering, weaving, wildgrowth, willpowerblessing, wisdomofages, wolflegend, xporb

## Satiation (Healing Metabolism)

`satiation` (in the list above) is raised by the Survival ability SATIATION alone. It is NOT a full
stomach, and it needs no food. Sources: AB 1390,
[../raw/ab/survival_satiation_1390.txt](../raw/ab/survival_satiation_1390.txt) (CONFIRMED: 4.00 s of
equilibrium, 100 mana), and the user's screen, 2026-10-26 (CONFIRMED):

```
+ ( def satiation ) +
You begin concentrating on efficient digestion.
...
- ( def satiation ) -
Your digestive efficiency returns to normal.
```

GMCP adds the defence with the activation line, before any eat. It is timed: about 11.3 s
(12:22:21.449 to 12:22:32.744, no food eaten). Whether eating in the window lengthens it is UNKNOWN.
The Mnemosyne boon Healing Metabolism ("health elixirs 50% more effective while you possess the
satiation defence") is what makes it worth casting; `ataxia_satiationTick`
(`misc_scripts/022_Horn_Of_Plenty.lua`) casts it below an HP threshold (v4.7.454).

## Reflections (Magi CAST REFLECTION)

`reflections` (in the list above) is the defence of CAST REFLECTION AT ME (Elementalism, ABADMIN 703,
[../raw/abadmin/elementalism_reflection_703.txt](../raw/abadmin/elementalism_reflection_703.txt):
air and fire, BASE 3.00 s of equilibrium, 50 mana, "absorb one attack before being destroyed. You may
only have one reflection at a time", not usable paralysed or entangled). The wand of reflection and
some boons (Icosse's Favour: 8 at the start of each ripple) give the same defence.

- **Cast line, OURS** (CONFIRMED, the user's client 2026-11-28,
  [../raw/live/reflection_attack_2026-11-28.txt](../raw/live/reflection_attack_2026-11-28.txt)):
  `You cast a spell of reflection over yourself.` then `Equilibrium used: 2.34s.` (OURS; see
  [../mechanics/balance-and-queueing.md](../mechanics/balance-and-queueing.md), "Our speed factors").
- **OUR OWN ATTACK ENDS IT** (CONFIRMED, same capture): `All your reflections wink out of existence!`
  comes just before our own Stormbolt (a battlerage) lands. So a reflection protects only while we do
  not attack, battlerage included. The same line ends all of them on a dispel (other players' logs).
- **A blow it absorbed**: another player's client shows `One of your reflections has been destroyed!
  You have 0 left.` against an adventurer's attack
  (`kb/raw/logs/2026-11-01_nikita_depthswalker-vs-serpent_win_X8pRorzR.txt`:714). The line for a
  DENIZEN's blow on our reflection is NOT captured.
- **gmcp**: another player's system prints `Defense gained: reflections` / `Defense lost: reflections`
  (same log, :693 and :713, the loss ahead of the text line), which reads as Char.Defences.Add/Remove
  with the name `reflections`. PLAUSIBLE: our own gmcp for it is not captured.

How the basher uses it: the Magi reflection stand, `.claude/classes/magi.md` ("The reflection stand").

## Bloodshield (the Blood Maiden cloak, ACTIVATE BLOODSHIELD)

`bloodshield` (in the list above) is the defence of ACTIVATE BLOODSHIELD, a power of the cloak of the
Blood Maiden (a talisman, so any class can use it). TALISMAN INFO QUISALISCLOAK, as quoted in
`basher/001` (the raw text is not filed in `kb/raw`): "Once it has drunk in enough blood (5 deaths,
player kills are worth double) the cloak will allow the owner to ACTIVATE BLOODSHIELD, providing a
shield that will block THE NEXT ATTACK against you", and "failing to make a kill within 3 minutes will
cause the blood reserves to deplete".

- **It costs EQUILIBRIUM: 0.78 s OURS** (CONFIRMED, one reading, the maintainer's screen 2026-12-01,
  Magi, [../raw/live/bloodshield_eq_2026-12-01.txt](../raw/live/bloodshield_eq_2026-12-01.txt)): the
  raise line, then `Equilibrium used: 0.78s.`; our client's equilibrium stopwatch read 0.767 s for the
  same spend. No `Balance used:` line. BASE derived, not read: 0.92 s at the Aldar Diadem's x0.85, or
  1.00 s if the x0.78 that our two Magi readings show (CAST REFLECTION 2.34 of 3.00, STORMHAMMER 4.69 of
  6.00) holds here too. No AB or wiki cost is filed. The factors:
  [../mechanics/balance-and-queueing.md](../mechanics/balance-and-queueing.md), "Our speed factors".
- **So nothing that needs equilibrium can follow it in one send.** A balance attack needs equilibrium
  too: our `touch tentacle` took it, and `wield` and the balance `combo` behind it drew `You must regain
  equilibrium first.` and were held (`../raw/logs/ours/2026-11-03_081009_Froedine.log`:428-433); a move
  draws `You are recovering equilibrium and cannot move yet.`
  (`../raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt`:125). No log holds a refusal right
  after a bloodshield (our screen gags those lines, and `kb/raw` has no other activation), so that it
  holds back a balance attack is inferred from those captures, not seen.
- **Raise line, OURS** (CONFIRMED, same capture): `A crimson shield springs into existence around you,
  encasing your entire body.` **Loss line:** `The crimson shield surrounding you winks out of
  existence.` (trigger `highlighting/039`; its source is not filed).
- **NOT captured:** what the cloak says with no charge or when refused; whether the shield survives a
  room change; how long it lasts with no attack (TALISMAN INFO names no end but "the next attack").
  UNVERIFIED (the code's comment in `basher/001`): prone, under an aggression aura, the cloak refuses or
  eats the charge half the time.

How the basher uses it: `.claude/projects/basher/05-safety-systems.md`, "Blood Maiden Cloak".

## Our names that are not in this list

`ataxiaTables.defences` (inline in `_groups.yaml`) maps a client-side name to the SERVER-SIDE name
(`.claude/projects/basher/00-reference-from-claude-md.md`, "Defence tables"). Checked against the list above, 9 of its 153 values are missing:

| Client name | Our server-side value | Game list has | Likely meaning |
|---|---|---|---|
| tune | `blade tune` | tune | A command, not a name |
| acrobatics | `acrobatics on` | acrobatics | A command, not a name |
| harrying | `dance harrying` | (absent) | A command; also not an SSC defence |
| avoid | `avoid ` (trailing space) | avoid | A typo |
| boostedregeneration | `boosting` | boostedregeneration | Wrong name |
| parrying | `parrying` | (absent) | Not an SSC defence |
| compoundmask | `compoundmask` | (absent) | Not an SSC defence |
| simultaneity | `simultaneity` | (absent) | Not an SSC defence |
| clarity | `clarity` | (absent) | Not an SSC defence |

**Traced: none of these values reaches SSC.** The table is MIXED: most values are server
names, but four are the commands that raise the defence (`blade tune`, `acrobatics on`,
`dance harrying`, `avoid <type>`). Every reader tries the client KEY first:
`supportedDefence` matches either side, and `ashow defs` checks `ataxia.defences[key] or
ataxia.defences[value]`. `systemDefup` builds its `curing priority defence ... 25` command from
the defup PROFILE's keys. So the values above are harmless.

**Tested 2026-10-10: one bad name does not sink the batch.** The defup command is ONE batched
command, and some keys our tables accept are not SSC defences (parrying, compoundmask,
simultaneity, clarity, harrying). `curing priority defence harrying 25 grookbubble 25` answered
"You may not set a priority for the 'harrying' defence." and still set grookbubble
(`kb/raw/live/defence-batch-test_2026-10-10.txt`). That refusal line is how to spot a bad name.
