# Basher Architecture

> **Curing sets are capped and the installer used to assume otherwise (v4.7.247).** The PvE
> bash curing profile switches to `ataxia.settings.bashcuring.setname` on every basher enable.
> `ataxia/009_Curingset_State.lua` parses `CURINGSET LIST` (temp triggers only — a set-name row
> is a bare lowercase word and would be a ruinous permanent trigger) into `ataxia.curingsets`:
> ordered list, per-name **counts** so duplicates stay visible, the `(current)` marker, and
> used/allowed. Queries answer **nil = unknown** as a third state; a caller reading unknown as
> "no" creates a set that already exists (burning one of a hard-capped 22) or refuses one that
> does. `ataxia_bashInstallDecide` returns proceed/create/**abort**, an unreadable list aborts
> rather than falling through to create, and `create` re-reads the list to VERIFY before writing
> ~55 priorities — which at the cap used to land in the user's live PvP set while `installed`
> was set true regardless. Command: `curingsets`. Full detail in `memory/curing.md`.

## State Machine

The basher has 7 states controlled by flag combinations:

| State | `enabled` | `paused` | `manual` | `areabash` | `bashFlee` | `fleeReturning` |
|-------|-----------|----------|----------|------------|------------|-----------------|
| Idle | false | false | false | false | false | false |
| Manual | true | false | true | false | false | false |
| Areabash | true | false | false | true | false | false |
| Paused | true | true | * | * | false | false |
| Fleeing | true | true | * | * | true | false |
| Returning | true | false | * | * | false | true |
| Shielded | true | false | * | * | false | false |

### State Transitions

```
Idle → Manual:    ataxiaBasher_manual()
Idle → Areabash:  ataxiaBasher_areabash()
Any → Idle:       ataxiaBasher_areaoff() or manual() toggle-off
Any → Fleeing:    ataxiaBasher_executeFlee() (HP ≤ 25%)
Fleeing → Returning: ataxiaBasher_checkFleeRecovery() (HP = 100%)
Returning → Manual/Areabash: Room_Update arrival at origin room
Any → Idle:       ataxiaBasher_onDeath() or ataxiaBasher_onAttacked()
```

## Dispatch Chain

```
Prompt (GMCP vitals)
  └─ ataxia_promptCommands()          [010_Prompt_Running.lua:85]
     ├─ ataxiaBasher_scanRoom()       [if need_roomCheck]
     ├─ search_targets()              [genrunning/002:100]
     ├─ ataxiaBasher_checkFleeRecovery() [basher/001:256]
     └─ ataxiaBasher_patterns()       [genrunning/004:162]
        └─ ataxiaBasher_tryAttack()   [genrunning/004:107]
           └─ ataxiaBasher_attack()   [basher/001:70]
              ├─ dangerLevel()        → "flee" → executeFlee()  (never in no-flee areas)
              ├─ dangerLevel()        → "shield" → touch shield
              ├─ dangerLevel()        → "wait" → return
              └─ dangerLevel()        → "attack" → assembleAttack()
                 ├─ Emergency checks  (wand, maran barrier)
                 ├─ assembleBattlerage()  → per-class rotation (e.g. blademasterBattlerage); see battlerage-pve.md
                 ├─ Gold pickup
                 ├─ Legend deck draws
                 ├─ Blood maiden cloak
                 ├─ Rider rounds, ONE per round, each alone (v4.7.553): card, Nicator, class cure,
                 │    Death Stare, belch, soulstorm (README.md, "Rider rounds")
                 └─ Class-specific bashing function (its own riders still go in front of its swing)
```

**The queued round is NOT one entry** (`queue addclearfull freestand stand;<a>;<b>;...`): Mudlet splits `;`
before it sends, so only `stand` is queued; the others go raw and the game's auto-queue re-adds those it
refuses (corrected 2026-11-01; `.claude/AGENTS.md`, "chain is NOT one queue entry"; `kb/CONFLICTS.md` #53).
Each helper's gate is still stale, so only ONE equilibrium-SPENDING action can pay per round -- a second
one is refused after its cooldown was stamped (`00-reference-from-claude-md.md`, "One resource spender per
assembled round"; the Psion keepers repeated it in v4.7.349, fixed v4.7.351). An action
that REQUIRES equilibrium without spending it (the Psion's free transcendence shatter) must go
BEFORE the ones that spend it. And a paid equilibrium action added to
a balance class's round slows every swing to its cooldown -- the Psion's paid shatter did, and was
removed in v4.7.356 (the weaves it delayed were what built transcendence). The same is true of EVERY equilibrium rider in front of a balance swing: the swing waits for it in
either order (`kb/mechanics/balance-and-queueing.md`, "An equilibrium rider is not free", v4.7.553).

**Check the pair, not the rule, when adding a rider.** The rule comes from three live collisions
(shin augment + thunderstorm, intone keeper + boinad, the Psion keepers). But the Apostate's belch and
soulstorm DO land in the same round (user, 2026-09-24) -- soulstorm's equilibrium cost against
denizens is "greatly reduced" -- so the rule holds per ability pair, and a log settles it. And check
the RESOURCE itself, not just the AB block's word for it: Gravehands' AB says "3.00 seconds of
equilibrium", but in game it takes BALANCE (user, v4.7.354) -- so the Apostate summon collided with the
deadeyes swing, not with the belch; it now replaces the swing on its round. (Previously open here: the
Apostate round can also carry `summon hands of the grave` behind a belch;
whether both land is unconfirmed, and the gravehands unconfirmed-summon retry would mask a refusal.

**Re-queue on a state change** (`ataxiaBasher_requeueNow`, genrunning/004, v4.7.352): the round is
rebuilt on prompt/vitals events behind the 0.3s anti-spam flag, so a line that changes what the round
SHOULD be can land after the last rebuild and the stale entry fires. The Psion's full-transcendence
trigger calls it; it clears the flag for one call and goes through `tryAttack`'s gates.

## Mounts and the jump verb (basher/013)

- **Not targets, by ID.** The mounts listing ("Your loyal mounts are:") is parsed passively (triggers
  776/777); `ataxiaBasher_isMount(id)` drops them in the room-contents read. VAULT makes that mount
  the active one (`curing mount <id>`).
- **The jump verb follows the saddle.** `ataxiaTemp.mounted` (session scratch -- a saved flag would
  outlive the reload that dismounted us) is taught by nine lines, each direction by a REFUSAL as well
  as a success. `ataxiaBasher_mountVerb(fallback)` returns `mountjump` from the saddle.
- **Both refusals recover the lost move**: "You cannot do that while mounted." re-sends the jump as
  `mountjump`; "You have no mount on which to jump." re-sends a mountjump as `leap` -- bounded to a
  jump WE sent (`ataxiaTemp.lastJump`), from this room, within 4s, and never during a tumble or in
  lava (they own the move). `S.reset` clears the ledger; death sets the belief to unknown.
- **A wall on a walk of ours is jumped (v4.7.558, user-directed).** Trigger `766_Wall` ->
  `ataxiaBasher_wallBlocked()`: `queue addclearfull freestand <mountjump|leap> <dir>`, recorded with
  `ataxiaBasher_jumpSent` so both refusals above recover it. It covers a walk by hand, by the mapper and
  by a chase; while the explorer sweeps, `M.onWallBlocked` owns the wall. **The direction is what we
  SENT**: a `sysDataSendRequest` handler keeps the first move of each sent line in `ataxiaTemp.lastWalk`
  (a step, a gallop, a chain, an alias text). No step of ours in the last 8 s from this room = no jump,
  because a river current prints the same line. One step gets one jump. With the saddle unknown (fresh
  login) a dragon and the undead leap, everybody else mountjumps. The game facts:
  `kb/mechanics/walls-and-jumps.md`. The mapper ends its path on the wall line (its own trigger), so
  after the jump the walk must be started again.

## Gate Sequence (tryAttack)

All attack requests flow through `tryAttack()`. This is the ONLY function that calls `ataxiaBasher_attack()`.

```
1. ataxiaBasher_atk        → cooldown active (0.3s anti-spam)
2. ataxiaTemp.bashFlee     → currently fleeing
3. ataxiaBasher.paused     → manually paused
4. ataxiaTemp.fleeReturning → navigating back to combat room
5. canBals() + canStand()  → GMCP balance/standing check
6. ataxiaBasher_skipRoom   → room flagged to skip (dangerous mob, player, etc.)
7. found_target            → target exists in room (if not, advance room)
8. throttleCheck()         → max 5 attacks/sec safety valve
```

Step 7 in manual movement is also the room-clear point of the Convocation brazier (2026-12-04): after
its "no target here" hold it calls `ataxia.mnemosyne.onBrazierRoomClear` (004:221), which asks for a
pull only in the tower with the boon held and the explorer off.
`.claude/projects/mnemosyne/07-explorer.md`, "The Convocation brazier step".

## Room Arrival Flow

```
1. gmcp.Room event fires
2. ataxia_Room_Update() runs:
   a. Remove current room from ataxiaBasher_path (areabash)
   b. If fleeReturning + arrived at fleeOriginRoom → clear return state
   c. Else if bashFlee → re-insert previous room into path
3. gmcp.Char.Items.List event → populate ataxia.denizensHere (`003_ataxia_RoomContents_Update.lua`)
   - The item `attrib` field is a flag-SET string, tested by **membership** (not whole-string
     equality): a room item enters `denizensHere` only if attrib lacks `x` (should-not-be-targeted —
     loyal to city/player) and `d` (dead monster/corpse), isn't a plain takeable (`t`), and isn't a
     guard icon. Applies to both the `List` loop and the `Add` path (which also nil-guards attrib).
   - Auto-learn (if enabled): add new denizens to targetList[area], skipping own denizens
     (`ataxiaBasher_isOwnDenizen`) — pets/allies like falcons/Baalzadeen. Because the `x` filter runs
     first, loyal/protected NPCs never reach the persistent targetList.
4. Next prompt:
   a. scanRoom() → clears need_roomCheck, checks for danger/players
   b. search_targets() → finds target in denizensHere (own denizens excluded); in the tower a
      spawn of the ripple's spawn affix (a manifested nightmare under Dreambound) comes first (v4.7.662)
   c. patterns() → tryAttack() → attack()
```

## Reload Safety (Load-Time Inits)

Several combat globals were created **only** inside `levilogin()` (login/001). A package reinstall/reload (e.g. `SYSUPDATE`) does **not** re-fire the "logged in" event, so on a reload they stayed `nil` while always-live code — prompt triggers, `gmcp.Char.Vitals` handlers, the attack loop — indexed or incremented them, crashing on the first prompt/attack. Each is now seeded **idempotently** (`X = X or …`) at script **load**, before any trigger fires, so a genuine `nil` is filled while a live mid-session value is preserved (cooldowns/counts not wiped):

| Global | Seeded in | Crashing sink |
|--------|-----------|---------------|
| `battleRage_Timers` | top of `basher/001` | every battlerage rotation reads `.small`/`.large`/`.special` |
| `tBals` (full shape: `tree`/`focus`/`plant`/`salve`/`timers`/`passive`) | top of `basher/001`; `ataxia_resetTargetBals` (`016`) is the one reset | prompt `@tarbals` tag (012), focus-knock — `tBals.timers` is indexed. It is the TARGET's balances: AntiSerpent and Magi's Bloodboil read `ataxiaTemp.usedTree` for our own tree |
| `shape` | top of `basher/001` | Earth Lord `121_SHAPE_PLUS` does `shape = shape + 1` unguarded |
| `bashStats` (full shape incl. DPS/damage fields) | bottom of `basher/003` | combat/DPS triggers increment `totalDamage`/`slain`/… on the first hit |

## Supported Classes (22+)

All class bashing attack functions in `basher/002_Class_Bashing.lua` (a few classes add custom helpers elsewhere — e.g. Bard's `ataxiaBasher_bardBattlerage` and Blademaster's `ataxiaBasher_blademasterBattlerage` both live in `basher/001`, and Bard's `ataxiaBasher_bardCompose` performance helper in `002`; Magi's `ataxiaBasher_magiShouldBloodboil` (`basher/001`) is a self-cure gate — **not** a battlerage — that `magiBashing` fires from its **EQUILIBRIUM slot** (the staff-bash slot) at 3+ real affs while our own tree tattoo is on balance, or as a low-HP heal under the Hot Springs Mnemosyne boon):

Alchemist, Apostate, Bard, Blademaster, Depthswalker, Druid, Infernal, Jester, Magi, Monk, Occultist, Paladin, Pariah, Priest, Psion, Runewarden, Sentinel, Serpent, Shaman, Sylvan, Unnamable, Air/Fire/Water/Earth Elemental, Blue/Black/Green/Gold/Red/Silver Dragon

## Event Integration

**Events Raised:**
- `"basher enabled"` — after entering manual/areabash mode
- `"basher disabled"` — after any disable path
- `"changed target"` — after target selection
- `"targets updated"` — debounced denizen list change

**Events Listened:**
- `"mmapper failed path"` → `ataxiaBasher_pathFail()`
- `"mmapper arrived"` → `ataxiaBasher_arrived()`
- `"player death"` → `ataxiaBasher_onDeath()`
- `"attacker class detected"` → `ataxiaBasher_onAttacked()`
- `"basher enabled"` → `basher_engaged()` (GUI, armour swap, legend deck)
- `"basher disabled"` → `basher_disengaged()` (GUI, armour swap)

## Live Bashing HUD (`tarc`)

`windows/001_Limb_Counter_Window.lua` (`tarc.write`) doubles as the basher HUD. For a **denizen** target (numeric id) it shows the mob NAME (`ataxia.denizensHere[target]`), colored Mob-health + HP/WP/EP BARS, a Rage + XP line, DPS Now/Avg/Total, and a SESSION block (Kills/Crits/Gold/Time + kills-per-hour, from `bashStats`). The PvP lock/aff readout is suppressed for numeric targets. The whole panel is gated on **`ataxiaBasher.enabled`** (not `gmcp.IRE.Target.Info`, which hid it inside Mnemosyne).

**Gear audit scoring (v4.7.226-228, 240):** two effect families scored **zero** --
`"your battlerage abilities will cool down X% faster"` had no pattern anywhere in the file, and
the crit-on-strike DoT was recognised by the SUMMARISER but had no scoring stat. ~35 of 178
items ranked below a +1% crit trinket, fell outside `keepPerSet`, and would have been listed by
`gearaudit scrap` -- **which destroys gear**. Both are scored now (`brCooldownPct` 2.5,
`critDotPct` 1.5, `manaRegenPct` 1.5). Mnemosyne-locked gear is NAMED but not discounted: other
conditions are places you pass through, the tower is where this character bashes.

**`gearaudit cat` -- BiS per CATEGORY per slot** (Damage / Rage-BR / Defensive). A single score
says which the WEIGHTS prefer, not which to wear: one chest slot holds +23% bonus damage, +16%
rage generation and -21% battlerage cooldown. Each stat belongs to exactly one category, so
category scores are a strict subset of the total.

**The invariant that now guards it:** *any effect the summariser LABELS must also produce a
non-zero score.* The crit-DoT bug lived precisely in the gap between two pattern sets -- the
table showed the effect, so it looked handled, while the ranker read it as worthless. Per-pattern
tests cannot catch that class; a relationship test can.

**Taken table (v4.7.211/216):** below DPS, every damage TYPE dealt to us this session, ranked,
with amount and share -- `bashStats_incomingRanked()` over `bashStats.incomingByType`, fed by
trigger 351 parsing `Health lost: N (physical cutting)`. Rows are coloured **by damage type**
(`TAKEN_COLOUR`, 18 ordered substring rules) so the table can be scanned by colour rather than
read: you are usually looking for whether the blue one is growing, not reading numbers. The
percentage stays grey so it never competes. **All types, not a top-N** (v4.7.216) -- the
leaders are unremarkable (a Bard bashing physical denizens takes physical cutting) and the tail
is where the surprises live: a 1% type that has no business being there means something is
hitting us we did not know was in the room, which `+N more` hid. `ataxiaBasher.takenTop`
survives as an opt-in cap (0 = all, the default) and still renders its `+N more` tail when set.

**Top-alignment (v4.7.214):** a Mudlet MiniConsole SCROLLS, so a buffer shorter than the window
renders BOTTOM-anchored and the panel floats down with dead space above it. There is no padding
to remove -- the behaviour is inherent. `tarc:cecho` counts the newlines it writes into
`tarc._lines`, and `tarc:padToTop()` appends blanks BELOW the content at the end of each
render. Derived from `getRowCount`, never a fixed count (a fixed number is wrong the moment the
window is drag-resized), and `pcall`-guarded, since that API returns nil for a console not yet
laid out and a HUD that errors is worse than one that sits low.

> **This file is NOT unit-tested** -- it needs Geyser, so the suite cannot load it.
> Syntax-check it by hand after every edit. An edit that wrote a literal newline into a Lua
> string literal nearly shipped and would have killed the entire HUD.

**Bar sources:** HP/WP/EP read straight from `gmcp.Char.Vitals` (`hp/maxhp`, `wp/maxwp`, `ep/maxep`; XP from `.nl`) — the live values, not the derived `ataxia.vitals` copy (v4.7.96). The **Mob** bar reads the denizen-state HP `ataxiaBasher_dsGet(target).hpp`, which `010_Prompt_Running` feeds every prompt from `gmcp.IRE.Target.Info.hpperc`, falling back to the live GMCP field for a just-acquired target (v4.7.97) — this is what makes it render reliably in Mnemosyne, where the raw field is briefly nil right after a retarget. **Refresh:** `tarc.write` fires on `"targets updated"` and on `"gmcp.IRE.Target.Info"` (pushed each combat round), so the Mob/vitals bars track the fight live; handlers are registered once behind a `tarc._refreshHandlers` flag to avoid stacking on reload.
