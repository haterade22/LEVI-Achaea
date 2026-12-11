--[[mudlet
type: script
name: Bashing Functions
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Basher
- Bashing
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[mudlet
type: script
name: Bashing Functions
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Basher
- Bashing
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- unnamed > For Levi > Levi_062424 > leviticus > LeviAtaxia > Ataxia-DownloadThis > Basher > Bashing > Bashing Functions

-- Load-time (reload-safe) inits for combat globals that are otherwise created ONLY inside
-- levilogin() (login/001). A package reinstall/reload (e.g. SYSUPDATE) does NOT re-fire the
-- "logged in" event, so these stay nil, and always-live code -- prompt triggers, gmcp.Char.Vitals
-- handlers, the attack loop -- then indexes/arith them and crashes. Each is idempotent (`or`), so a
-- live value is preserved mid-session (cooldowns/counts not wiped) and only a genuine nil is
-- seeded. This file loads at package load, before any trigger fires. Same pattern as bashStats
-- (basher/003). Confirmed sinks:
--   battleRage_Timers.small/large/special  -- every battlerage rotation (crashed live, v4.7.87)
--   tBals.tree/plant/focus/timers          -- prompt @tarbals tag (012), focus-knock.
--                                             FULL shape required -- tBals.timers is indexed. (Note:
--                                             Magi's Bloodboil gate uses ataxiaTemp.usedTree, NOT tBals.)
--   shape (Earth Lord)                     -- 121_SHAPE_PLUS does `shape = shape + 1` unguarded
battleRage_Timers = battleRage_Timers or {}

-- ---------------------------------------------------------------------------
-- GEAR BATTLERAGE COOLDOWN REDUCTION (v4.7.229)
-- ---------------------------------------------------------------------------
-- User: "now I am wearing the actual gear for 40 BR at 23 percent damage bonus."
--
-- Every battlerage cooldown in this system is a hardcoded tempTimer at the ability's BASE
-- duration -- moulinet 17s, the large slot 24s, specials 32-46s, culling blade 24s, cyclone
-- 23s. Gear that reduces battlerage cooldowns does not change any of them, so at 40% we hold
-- moulinet for 17s when the game frees it at ~10.2s: seven seconds of dead air per cycle,
-- every cycle, for the entire run.
--
-- The game DOES tell us ("You can use Moulinet again.") but that line only clears the OWNED
-- rotations and culling blade -- the shared small/large/special timers have no name mapping,
-- so for Bard the line is parsed and then dropped. Scaling the timers fixes every ability at
-- once, including the ones whose ready line we cannot match.
--
-- Set from the gear audit: `bashset brcd 40`. Zero (the default) leaves every existing
-- duration exactly as it was, so this cannot change behaviour for anyone who has not measured
-- their own reduction.
--
-- CLAMPED to 90%: a mis-typed 400 would otherwise produce a negative delay, and tempTimer with
-- a negative delay is not a fast cooldown, it is an undefined one.
function ataxiaBasher_brCd(base)
  base = tonumber(base) or 0
  local pct = tonumber(ataxiaBasher and ataxiaBasher.brCooldownPct) or 0
  if pct <= 0 then return base end
  if pct > 90 then pct = 90 end
  local scaled = base * (1 - pct / 100)
  -- Never below a floor: the server is the real gate, and a client timer that expires long
  -- before the ability is usable just spams refusals.
  if scaled < 1 then scaled = 1 end
  return scaled
end
tBals = tBals or {tree = true, focus = true, plant = true, salve = true, timers = {}, passive = true}
shape = shape or 0

-- One-release scrub of the transient keys that used to live on the SERIALIZED `ataxia`
-- table (v4.7.194). Both were set true on use and cleared only by a tempTimer, which does
-- not survive a relog or SYSUPDATE reload -- so a save taken mid-cooldown reloaded with the
-- emergency permanently suppressed. They are no longer read (see ataxiaBasher_assembleAttack,
-- which now uses ataxiaTemp.wandReflectAt / ataxiaTemp.maranAt timestamps); this clears the
-- stale values already sitting in people's save files so nothing inspects them and believes
-- the wand or the barrier is still on cooldown.
if ataxia then
  ataxia.wandReflectionActive, ataxia.wandReflectionCooldown = nil, nil
  ataxia.maranCooldown = nil
end

-- Dispatch table: initialized once at script load time instead of every attack
ataxiaBasher_bashingFuncs = {
  --Elementals
  ["Air Elemental"] = "ataxiaBasher_aEleBashing",
  ["Fire Elemental"] = "ataxiaBasher_fEleBashing",
  ["Water Elemental"] = "ataxiaBasher_wEleBashing",
  ["Earth Elemental"] = "ataxiaBasher_eEleBashing",
  --Dragons
  ["Blue Dragon"] = "ataxiaBasher_dragonBashing",
  ["Black Dragon"] = "ataxiaBasher_dragonBashing",
  ["Green Dragon"] = "ataxiaBasher_dragonBashing",
  ["Golden Dragon"] = "ataxiaBasher_dragonBashing",
  ["Red Dragon"] = "ataxiaBasher_dragonBashing",
  ["Silver Dragon"] = "ataxiaBasher_dragonBashing",
  --Standard Classes
  Alchemist = "ataxiaBasher_alchemistBashing",
  Apostate = "ataxiaBasher_apostateBashing",
  Bard = "ataxiaBasher_bardBashing",
  Blademaster = "ataxiaBasher_blademasterBashing",
  Depthswalker = "ataxiaBasher_depthswalkerBashing",
  Infernal = "ataxiaBasher_infernalBashing",
  Jester = "ataxiaBasher_jesterBashing",
  Magi = "ataxiaBasher_magiBashing",
  Monk = "ataxiaBasher_monkBashing2",
  Occultist = "ataxiaBasher_occultistBashing",
  Paladin = "ataxiaBasher_paladinBashing",
  Pariah = "ataxiaBasher_pariahBashing",
  Priest = "ataxiaBasher_priestBashing",
  Psion = "ataxiaBasher_psionBashing",
  Runewarden = "ataxiaBasher_runewardenBashing",
  Sentinel = "ataxiaBasher_sentinelBashing",
  Serpent = "ataxiaBasher_serpentBashing",
  Shaman = "ataxiaBasher_shamanBashing",
  Sylvan = "ataxiaBasher_sylvanBashing",
  Unnamable = "ataxiaBasher_knightBashing",
}

-- The decision log (misc_scripts/034): a hold or a pick with its reason, for the `basher` frame that
-- ataxiaBasher_attack opens. A no-op when the log is off; it returns nothing, so `return why(...)`
-- returns what a bare `return` did.
local function whyHold(reason, ...)
  local W = ataxiaWhy
  if W then W.hold(reason, ...) end
  -- The bash alias (ataxia/003) names the cycle's hold when it writes its no-op body. Only while it is
  -- in use: with the flag off there is no state.
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if bs then
    local ok, s = pcall(string.format, tostring(reason), ...)
    bs.lastHold = ok and s or tostring(reason)
  end
end
local function whyPick(name, reason, ...)
  local W = ataxiaWhy
  if W then W.pick(name, reason, ...) end
end
local function whySkip(name, reason, ...)
  local W = ataxiaWhy
  if W then W.skip(name, reason, ...) end
end
-- True while the log records into an open frame: build a reason only then.
local function whyLive()
  local W = ataxiaWhy
  return (W and W.live and W.live()) and true or false
end
-- A reason for a query's second return value (ataxiaBasher_dangerLevel): formatted only while a
-- frame is open, so a query asked with the log off builds no string. Off, it is the bare pattern.
local function whyText(pattern, ...)
  if not whyLive() then return pattern end
  local ok, s = pcall(string.format, pattern, ...)
  return ok and s or pattern
end
-- One frame-free record (ataxia_decision): a choice that is not the round's own, such as the flee's
-- route or a last stand starting. Formatted only while the log is on. Changes no state.
local function whyDecide(sys, action, reason, ...)
  local W = ataxiaWhy
  if not (ataxia_decision and W and W.on and W.on()) then return end
  if select("#", ...) > 0 then
    local ok, s = pcall(string.format, tostring(reason), ...)
    reason = ok and s or reason
  end
  ataxia_decision(sys, action, reason)
end

local function attackRound()
  -- Swarm-tactics hold (mnemosyne/009): a pull chain ("<attack>;<backdir>") is queued
  -- server-side and ANY attack's `queue addclearfull` would wipe it before balance. The
  -- gate lives HERE (not only in tryAttack) because several triggers call this function
  -- directly -- stun-gone (723), the blackout balance branches (006/007), the manual bash
  -- key, the shikudo-error retry -- and every caller must respect the hold.
  if ataxiaTemp.swarmHold then return whyHold("swarm hold: a pull chain is queued") end

  -- Bard compose in flight (v4.7.232): an attack here re-wields the SHIELD and pulls the lyre
  -- out from under the compose, which then fails with "How are you going to perform a song
  -- without your instrument wielded?". Gated in the same place as swarmHold because several
  -- triggers call this function directly. Self-clearing (timer + the performance-duration
  -- line), so it can only ever cost a few seconds of swinging.
  if ataxiaTemp.bardComposeHold then return whyHold("bard compose hold: a compose is in flight") end

  -- Full phial lock (v4.7.235): tree and shield are queued and every attack sends
  -- `queue addclearfull`, which would clear them exactly as it cleared the escape in the
  -- Seasone death log. Bounded by a timer, so at worst it costs a few seconds of swinging --
  -- and swinging is not what was going to save us at IMP SLI AST ANO.
  if ataxiaTemp.phialHold then return whyHold("phial hold: the tree and the shield are queued") end

  -- Extispicy dissect queued (class_things/005): an attack's addclearfull would wipe it.
  if ataxiaTemp.dissectHold then return whyHold("dissect hold: an extispicy dissect is queued") end

  -- ESCAPE MODE (v4.7.243). User: "We should've stopped attacking here and put a priority on
  -- leaving the room." In the death log we swung at 1024 HP of an ~18,700 pool while the escape
  -- machinery was still trying to get us out -- and every attack sends `queue addclearfull`,
  -- which clears the FULL queue and can throw the escape away with it. While we are leaving,
  -- the round is worth more spent leaving. Cleared when the room actually changes, on reset, or
  -- at S.ESCAPE_MODE_MAX, so it cannot mute the basher indefinitely.
  if ataxiaTemp.escapeMode then return whyHold("escape mode: leaving the room outranks the attack") end

  -- THE MAGI KITE'S STEP (v4.7.530, mnemosyne/018). While the kite's step out of the fight room, or
  -- back into it, waits in the free queue for equilibrium, an attack's `queue addclearfull` would
  -- delete it. The kite owns the stamp and clears it when it is back in its cast phase or stops;
  -- the age test is the backstop, so a lost kite cannot mute the basher for longer than that.
  if ataxiaTemp.magiKiteHold then
    local age = ((getEpoch and getEpoch()) or 0) - (tonumber(ataxiaTemp.magiKiteHold) or 0)
    if age >= 0 and age < 15 then return whyHold("the Magi kite's step waits in the queue") end
    ataxiaTemp.magiKiteHold = nil
  end

  -- Determine danger level (flee/shield/attack/wait) — single check, no redundant logic.
  -- The query's second value is its reason (Stage 2 of the decision log); it is recorded here, at
  -- the consumer, never inside the query (the Depthswalker keeper asks it too).
  local danger, dangerWhy = ataxiaBasher_dangerLevel()

  if danger == "flee" then
    whyPick("flee", "the danger level says flee: %s", tostring(dangerWhy))
    ataxiaBasher_executeFlee()
    return
  end

  if danger == "wait" then return whyHold("the danger level says wait: %s", tostring(dangerWhy)) end

  -- Player flee check (per-area configurable)
  -- (It records its own pick, with the player's name.)
  if ataxiaBasher_checkPlayerFlee() then return end

  -- NOTHING SPENDS THE EQUILIBRIUM WHILE AN ESCAPE WAITS (2026-11-30, the Dyissan death). The one
  -- predicate (mnemosyne/009 ataxia_escapeOwnsEq), asked for the escapes already under way only: a
  -- tumble in flight, a retreat queued, a last-stand shield waiting (escape mode and the swarm hold
  -- returned above). A pull's own hit is let through (it carries the step out), and so is the last
  -- stand's own shield. Dying fast and the panic floor are not waited on here: the danger level acted
  -- on them (S.panicFirst, the disengage), and a round held for an escape that never starts would be
  -- the "each defers to the other" silence. Below the danger level, so the flee, the shield and the
  -- panic still decide first; above the diagnose, the shield, the class cure and the round.
  if ataxia_escapeOwnsEq then
    local okE, owns, ownWhy, kind = pcall(ataxia_escapeOwnsEq, true)
    if okE and owns and kind ~= "pull" and not (kind == "stand" and danger == "shield") then
      return whyHold("the escape owns the equilibrium: %s", tostring(ownWhy))
    end
  end

  -- BLIND WITHOUT MINDSEYE: see first (v4.7.576, deffing/007 ataxia_mindseyeRound). Below the flee, the
  -- shield's danger level and the escapes; above the diagnose and the round.
  if ataxia_mindseyeRound and danger == "attack" then
    local see = ataxia_mindseyeRound()
    if see == "send" then
      local sepM = (ataxia.settings and ataxia.settings.separator) or ";"
      whyPick("mindseye", "blind with no mindseye: we cannot see the room")
      local seeLine = "queue addclearfull freestand stand" .. sepM .. "touch mindseye" .. sepM .. "ql"
      send(seeLine, false)
      ataxiaBasher_diagnoseNoteSent(seeLine, "the mindseye round")
      return
    elseif see == "hold" then
      return whyHold("the mindseye touch waits for equilibrium")
    end
  end

  -- Under BRAVADO a shield does nothing (v4.7.206), so spending the action on one is strictly
  -- worse than swinging: it costs a round AND leaves us believing we are covered. Fall
  -- through to the attack -- clearing the room is the only mitigation the affix leaves us.
  if danger == "shield" and not ataxiaBasher_bravado() and not ataxiaBasher_tattoosDead()
      and not ataxiaBasher_recklessRage() then
    -- v4.7.490: a last stand first clears the queue, so a bite or a swing the server already holds
    -- cannot run before the shield and drop it (never in lava: onLava's queued escape lives there).
    -- v4.7.521: one helper sends it, and when prone it queues the stand after the `cq all`.
    local flush = ataxiaTemp.lastStandFlush
    ataxiaTemp.lastStandFlush = nil
    local okShield, whyShield = ataxiaBasher_queueShield(flush)
    if okShield then return whyPick("shield", "the danger level says shield: %s (%s)", tostring(dangerWhy), tostring(whyShield)) end
    if ataxiaWhy then ataxiaWhy.skip("shield", "refused: %s", tostring(whyShield)) end
    -- Prone on a bad leg: no shield can rise (the stand is refused). Say so and fall through to the
    -- attack, as under Bravado. A last stand never gets here in that state (ataxiaBasher_lastStand
    -- ends or refuses it first); this is the spike guard's one-cycle shield.
    ataxiaBasher_shieldRefusedSay(whyShield)
  elseif danger == "shield" and whyLive() then
    whySkip("shield", "the danger level says shield (%s), but %s", tostring(dangerWhy),
      ataxiaBasher_bravado() and "Bravado: a shield does nothing"
        or ataxiaBasher_tattoosDead() and "Rimewrought: the tattoos do nothing"
        or "Reckless Rage: a shield does nothing")
  end

  -- v4.7.524: a prone shield waits in the queue behind a stand (ataxiaBasher_queueShield). The send
  -- wrapper would drop this round anyway; returning here also keeps the round's own bookkeeping (rage
  -- replays, stamps) from recording a send that never happened. After the flee and shield arms, so
  -- neither is held.
  if ataxia_proneShieldHolding and ataxia_proneShieldHolding() then
    if ataxia_proneShieldHeldSay then ataxia_proneShieldHeldSay("the basher's attack round") end
    return whyHold("prone-shield hold: a stand and a shield wait in the queue")
  end

  -- THE PLAYER'S ESCAPE WAITS TO LEAVE (2026-12-04 review; mnemosyne/009 ataxia_playerOutWaits): pressed
  -- while bound, a last stand's shield queued, a Seclusion fling in flight or the phial tree queued. It
  -- holds the ATTACKS only, here: below the danger level's flee, its shield and the last stand's re-send,
  -- which go on. It used escape mode (the hold at the top), which held those too -- a stand's shield sent
  -- once and never again for the order's 10 s -- and stamped the dying-fast memory (S._leftAt) for an
  -- escape that had not started.
  if ataxia_playerOutWaits then
    local okW, outWait = pcall(ataxia_playerOutWaits)
    if okW and outWait then return whyHold("the player's ESCAPE waits to leave: %s", tostring(outWait)) end
  end

  -- THE ROUND'S DIAGNOSE, at two or more hidden afflictions. BELOW THE SHIELD (2026-12-03, the review
  -- record docs/reviews/review-refresh-2026-12-03.md): it stood above it, so on the first round of a
  -- last stand it went out instead of `touch shield`; the stand then waited LAST_STAND_RESEND (3 s)
  -- with no shield queued, and a later `queue addclear freestand diagnose` replaces a queued freestand
  -- `touch shield` (ADDCLEAR empties its own queue, kb/mechanics/balance-and-queueing.md). It also
  -- asks the FULL predicate, as every other DIAGNOSE does (004 confirmedUnknownAff, trigger 348,
  -- S._diagnose), through trigger 348's rule (ataxiaBasher_queueOwnedWhy): the escape check above is
  -- `activeOnly`, which lets a pull's hit and DYING FAST or the panic floor through to the round, but a
  -- DIAGNOSE is optional and spends the equilibrium the escape needs. Held, it is skipped with its
  -- reason and the round goes on; the count stays, so it asks on the first round after the escape.
  -- 2026-12-04: it also asks only when its answer can change a decision, at most once per
  -- ataxiaBasher_DIAG_GAP s, and the ordinary rounds after it HOLD until the answer, so that their
  -- `queue addclearfull` does not delete it (ataxiaBasher_diagnoseAsk and the facts above it). The hold
  -- is in ataxiaBasher_assembleAttack, below the rescues, and a pull's hit is never held
  -- (ataxiaBasher_diagnoseRoundHold, review 2026-12-04): it stood here and held both.
  if (tonumber(ataxia.afflictions.unknown) or 0) >= 2 then
    local diagWhy, diagNot = ataxiaBasher_diagnoseAsk("freestand")
    if diagWhy then
      whyPick("diagnose", "%s hidden afflictions: %s", tostring(ataxia.afflictions.unknown), diagWhy)
      send("queue addclear freestand diagnose", false)
      ataxiaBasher_diagnoseSent("freestand")
      return
    end
    whySkip("diagnose", "%s", tostring(diagNot))
  end

  -- danger == "attack"
  local class = gmcp.Char.Status.class:title():gsub(" Lady", ""):gsub(" Lord", "")

  -- If shielded, wait until HP recovers before dropping shield to attack
  -- Standing/leg checks removed: server-side "freestand stand" handles this in PvE.
  if ataxia.defences.shield then
    -- In no-flee areas (e.g. Mnemosyne) keep attacking through the shield instead
    -- of waiting for HP recovery — the shield drops on the next attack.
    -- v4.7.486: except during a last stand, which holds until health is back.
    local canAttackShielded = (ataxiaBasher_safeHpp() or 0) >= 70 -- minus the numbness debt (v4.7.512)
      or (ataxiaBasher_isNoFleeArea() and not ataxiaBasher_lastStandHolding())
    if canAttackShielded and ataxiaBasher_bashingFuncs[class] then
      ataxiaBasher_assembleAttack()
    elseif not canAttackShielded and ataxiaWhy and ataxiaWhy.live() then
      whyHold("our shield is up: no attack until health is 70%% (now %s%%)", tostring(ataxiaBasher_safeHpp()))
    end
  elseif ataxiaBasher_bashingFuncs[class] then
    ataxiaBasher_assembleAttack()
  elseif not ataxiaBasher_bashingFuncs[class] then
    whyHold("no bashing round for the class %s", class)
    ataxiaEcho(class.." isn't supported yet, sorry!")
  end
end

-- The basher's round. A `basher` frame of the decision log (misc_scripts/034) is open while it runs:
-- the holds and picks above, the class round's ladder (basher/002), and what the send wrapper let out
-- (misc_scripts/031). Closed here, so a send of a later handler in the same pass is not counted.
function ataxiaBasher_attack()
  local W = ataxiaWhy
  if W then W.open("basher") end
  -- The bash alias (ataxia/003, stage A): a cycle that sent no attack round writes its no-op body, so an
  -- entry still queued runs nothing. nil with the flag off: the raw path is as before.
  local cycle = ataxiaBasher_bashCycle and ataxiaBasher_bashCycle()
  attackRound()
  if cycle then ataxiaBasher_bashCommit(cycle) end
  if W then W.close("basher") end
end

-- BRAVADO affix (Mnemosyne, v4.7.206): "You are perpetually reckless and unable to benefit
-- from shields, prismatic barriers, or blood barriers."
--
-- Three of the basher's defensive answers become NO-OPS under this affix, and that is worse
-- than losing them -- the code goes on spending actions and charges on them and goes on
-- believing it is protected:
--   * `touch shield`      the danger-level "shield" response and the escape ladder's fallback
--   * Maran               the emergency 5000hp PRISMATIC barrier (both the out-of-tower draw
--                         and the Mnemosyne card) -- and its charges regenerate ONE PER HOUR
--   * `activate bloodshield`  the Blood Maiden cloak's BLOOD barrier, one charge per 5 kills
--
-- The user's summary is the right mental model: "we will never know our health pool". With
-- every mitigation off, the number on the prompt is all there is -- no shield to absorb the
-- spike, no barrier to eat the burst. Hence their rule to hit-and-run a ripple earlier
-- (2 denizens, not 3): the swarm tactics become the ONLY mitigation left.
-- An affix flag lives until the next ripple number or run start (mnemosyne/004 affixesOver), so it
-- outlives a pause, a SURVEY leave or a death outside. Code outside the tower reads these flags only
-- through the helpers below, which ask it first; the flag still holds when the climb resumes (v4.7.607
-- review findings). Raw reads are allowed only in tower code: test_hidden_health_2026_12_04.lua scans.
local function affixInTower(flag)
  return flag == true and ataxiaBasher ~= nil and ataxiaBasher.inMnemosyne == true
end

function ataxiaBasher_bravado()
  return affixInTower(mnemBravado)
end

-- SHADOW TEMPO (Mnemosyne boon): the back position's bonus is doubled. The flag alone, in the tower.
function ataxiaBasher_shadowTempo()
  return affixInTower(mnemShadowTempo)
end

-- RIMEWROUGHT (v4.7.333): "Perpetual ice coats your body, rendering tattoos ineffective". Same
-- reading as `ataxiaBasher_bravado` above -- a `touch shield` that cannot work is worse than
-- doing nothing, because it costs the action AND leaves us believing we are covered.
function ataxiaBasher_tattoosDead()
  return affixInTower(mnemRimewrought)
end

-- RECKLESS RAGE (Mnemosyne boon, the seed text in mnemosyne/010): "you can no longer benefit from
-- shields, prismatic barriers, or blood barriers". The same reading as Bravado: a shield stand or a
-- bloodshield under it only spends the action. True when this run's claims hold it, in the tower
-- (the 2026-12-07 ripple 40 death: a 6.8 s shield-safe stand, no shield, left at 26% and died).
function ataxiaBasher_recklessRage()
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne == true) then return false end
  local M = ataxia and ataxia.mnemosyne
  if not (M and type(M._claimedBoons) == "function") then return false end
  local ok, list = pcall(M._claimedBoons)
  if not ok or type(list) ~= "table" then return false end
  for _, b in ipairs(list) do
    if b.name == "Reckless Rage" then return true end
  end
  return false
end

-- ============================================================================
-- TOUCH SHIELD NEEDS US STANDING (v4.7.521)
-- ============================================================================
-- Live probe, OURS, 2026-11-24 (kb/raw/live/shield-touch-prone_2026-11-24.txt): sitting, a
-- `queue addclear freestand touch shield` entry is HELD and does not run; a `free` entry runs and is
-- refused "You must be standing first."; after "You stand up." the held freestand entry runs on the
-- same tick and the shield forms. So `freestand` is the right queue, and something must stand us.
-- The prone handler (ataxia/004_Aff_gains_losses.lua) queues ONE `queue prepend eqbal stand` when
-- prone lands, but the last stand's `cq all` deletes it, and the shield then waited for a stand
-- that never came: two tries, the stand gave up, seconds lost at critical health.
--
-- With a damaged, broken or mangled leg the STAND itself is refused ("Both of your legs must be
-- free and unhindered to do that.", kb/afflictions/limb-damage.md, "Moving on bad legs"), so prone
-- on a bad leg means no shield at all: the answer is the retreat (the swarm tumbles, v4.7.513).

local function shieldAffOn(k)
  local v = ataxia and ataxia.afflictions and ataxia.afflictions[k]
  if v == nil or v == false then return false end
  if type(v) == "number" then return v > 0 end
  return true
end

local function shieldLegOut()
  -- The swarm's reader is the one the tumble decision uses (mnemosyne/009, S._oneLegOut); the
  -- local read below is the same three keys per side, for when the swarm script is not loaded.
  local S = ataxia and ataxia.mnemosyne and ataxia.mnemosyne.swarm
  if S and type(S._oneLegOut) == "function" then
    local ok, out = pcall(S._oneLegOut)
    if ok then return out == true end
  end
  for _, side in ipairs({ "left", "right" }) do
    for _, kind in ipairs({ "broken", "damaged", "mangled" }) do
      if shieldAffOn(kind .. side .. "leg") then return true end
    end
  end
  return false
end

-- Prone on a bad leg: the reason no shield can go up, or nil.
function ataxiaBasher_proneNoShield()
  if not shieldAffOn("prone") then return nil end
  if not shieldLegOut() then return nil end
  return "prone on a bad leg: the stand is refused, so no shield"
end

-- THE ONE SEND OF A BASHER SHIELD. `flush` sends `cq all` first (never in lava: onLava's queued
-- escape lives in the queue). Then the shield as a `freestand` entry, and, when prone, a separate
-- `queue prepend eqbal stand` AFTER the `cq all`, so the clear cannot delete it. Two entries, never
-- a `;` chain (Mudlet splits it) and never a shared `lv*` alias (a later press rewrites the alias
-- before the entry runs). Returns true and what it sent, or false and why nothing was sent.
function ataxiaBasher_queueShield(flush)
  local why = ataxiaBasher_proneNoShield()
  if why then return false, why end
  if flush then
    local mnem = ataxia.mnemosyne
    if not (mnem and mnem.roomLava and mnem.roomLava()) then
      send("cq all")
      ataxiaBasher_diagnoseNoteSent("cq all", "the shield's flush")
    end
  end
  -- The bash alias (ataxia/003): a queued `lvbash` waits in `free`, which this line does not clear, and its
  -- attack would drop the shield. Its no-op body goes first. With the flag off this returns at once.
  if ataxiaBasher_bashIdle then ataxiaBasher_bashIdle("a shield is queued") end
  send("queue addclear freestand touch shield")
  -- It replaces the freestand queue, a round's queued DIAGNOSE with it (2026-12-04 review).
  ataxiaBasher_diagnoseNoteSent("queue addclear freestand touch shield", "the shield")
  -- Stamped for ataxiaBasher_queueOwnedWhy (2026-12-04): a STANDING shield waits in the freestand queue
  -- for the equilibrium too, and a `cq all` or a `queue addclear freestand` from a DIAGNOSE sender
  -- deleted it. The prone case has its own hold just below; the stamp covers both.
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.shieldQueuedAt = (getEpoch and getEpoch()) or os.time()
  if shieldAffOn("prone") then
    send("queue prepend eqbal stand")
    -- v4.7.524: the next attack round's `queue addclearfull` would delete both entries, so hold the
    -- rounds until the shield is up (ataxia/003, ataxia_proneShieldHoldStart; the send wrapper gates).
    if ataxia_proneShieldHoldStart then ataxia_proneShieldHoldStart("prone: a stand is queued ahead of the shield") end
    return true, "prone: a stand is queued ahead of the shield"
  end
  return true, "the shield is queued"
end

-- Throttled echo for a refused shield (this runs on the attack path, every prompt). Global: the
-- attack function above this point calls it.
function ataxiaBasher_shieldRefusedSay(why)
  ataxiaTemp = ataxiaTemp or {}
  whyDecide("danger", "hold", "no shield: %s", tostring(why))
  local nowT = (getEpoch and getEpoch()) or 0
  if why ~= ataxiaTemp.shieldRefusedWhy or (nowT - (tonumber(ataxiaTemp.shieldRefusedAt) or 0)) >= 5 then
    ataxiaTemp.shieldRefusedWhy, ataxiaTemp.shieldRefusedAt = why, nowT
    ataxiaEcho("NO SHIELD: " .. tostring(why) .. ".")
  end
end

-- CONTROL-FIRST DENIZENS (v4.7.198, user-directed: "a manifested nightmare -- when facing
-- this denizen we need to use as many battlerages that slow their attacks down as possible").
--
-- Some denizens hit hard enough or fast enough that a battlerage spent on ITS balance is
-- worth more than the same rage spent on our damage. The rotations already know which of
-- their abilities do that -- `ataxiaBasher_BR_AFFS` calls the family `role = "safe"`
-- (aeon, stun, weakness, amnesia, clumsy) -- so this list is only the trigger for
-- REORDERING what already exists, never a new ability.
--
-- Matched by case-insensitive SUBSTRING against the mob's descriptive name, the same rule
-- `bash mine` uses -- so "manifested nightmare" covers "a manifested nightmare". That cuts
-- both ways (see `bash notmine`), so keep entries specific: a bare noun would sweep in half
-- the bestiary.
-- Seeded ONCE in 002_Check_For_Any_Missing_Variables (guarded by `controlMobsSeeded`),
-- not defaulted here: `deepMerge` cannot express "this list shrank", so a default list
-- would resurrect an entry the user had deliberately removed on the very next load.
ataxiaBasher.controlMobs = ataxiaBasher.controlMobs or {}

-- Is the denizen we are fighting one of them?
--
-- Reads `secondTarget` (the descriptive name) rather than `target` (the numeric id), and
-- requires the numeric id anyway so the whole layer is inert in PvP -- the same numId guard
-- the denizen-state layer uses.
function ataxiaBasher_controlFirst()
  if type(target) ~= "number" then return false end
  local nm = secondTarget
  if type(nm) ~= "string" or nm == "" then return false end
  nm = nm:lower()
  for _, key in ipairs(ataxiaBasher.controlMobs or {}) do
    if type(key) == "string" and key ~= "" and nm:find(key:lower(), 1, true) then return true end
  end
  return false
end

-- A denizen's shield just came down -- our raze landed, something else razed it, or it
-- simply expired ("The magical shield surrounding <mob> fades away."). Trigger 335 owns
-- every one of those lines and clears `ataxiaBasher.shielded`; this is the other half.
--
-- CLEARING THE FLAG IS NOT ENOUGH (user report, 2026-08-02: "we tend to waste razing a lot
-- when their shield is down" -- "the problem is an already queued raze"). The flag only
-- decides what the NEXT rebuild looks like. The raze we already sent is sitting in the
-- SERVER-SIDE queue waiting on balance, and it will execute into a shield that is no longer
-- there: a wasted swing, and for the rage-raze classes 17+ rage with it.
--
-- The basher's rebuild is prompt-driven, so between the shield-down line and the next prompt
-- that stale raze has a whole balance window in which to fire. The only thing that can pull
-- it back is another `queue addclearfull`, which REPLACES the queue outright -- so we send a
-- fresh round immediately instead of waiting for the prompt.
--
-- Routed through ataxiaBasher_attack rather than assembleAttack directly, because that is
-- where the safety gates live: swarm hold, danger level (flee/wait/shield) and the
-- player-flee check. A shield dropping in the middle of a swarm pull or a flee must NOT
-- yank us back into attacking. Note that `danger == "wait"` deliberately leaves the stale
-- raze queued -- we are not acting at all in that state, so there is nothing better to put
-- in its place.
--
-- Throttled to one re-send per second: trigger 335 carries ~25 patterns and a single shield
-- can produce more than one of them in a round (our raze landing AND the fade line).
function ataxiaBasher_shieldDropped()
  ataxiaTemp = ataxiaTemp or {}

  -- 336 arms an expiry timer to un-stick `shielded` if we never see the shield go down --
  -- and we just did. Left armed it is worse than redundant: 336 OVERWRITES `removeShield`
  -- on the next shield WITHOUT killing the old one, so this timer would outlive its shield
  -- and clear the flag in the middle of a LATER one.
  if removeShield then
    pcall(killTimer, removeShield)
    removeShield = nil
  end

  if type(target) ~= "number" then return end          -- PvE only; a player's shield is not ours
  if not (ataxiaBasher and ataxiaBasher.enabled) then return end
  if ataxiaBasher.paused then return end
  if ataxiaTemp.swarmHold then return end              -- a pull chain is queued; do not wipe it

  local nowT = (getEpoch and getEpoch()) or 0
  if nowT - (tonumber(ataxiaTemp.shieldReattackAt) or -1e9) < SHIELD_RESEND_GAP then return end
  ataxiaTemp.shieldReattackAt = nowT

  if ataxiaBasher_attack then ataxiaBasher_attack() end
end

-- THE THROTTLE WAS AN EQUALITY TEST (v4.7.469). Both functions compared `getEpoch()` stamps with
-- `==`, but Mudlet's getEpoch() has milliseconds, so two calls almost never match and nothing was
-- throttled. A window is the only throttle a fractional clock can give.
SHIELD_RESEND_GAP = SHIELD_RESEND_GAP or 1

-- A denizen's shield just went UP (v4.7.431, user: "when bashing and this happens, it should
-- prompt us to refresh our attack function, as currently we then hit shield"). The mirror of
-- ataxiaBasher_shieldDropped: trigger 336 sets `ataxiaBasher.shielded`, but that only shapes the
-- NEXT rebuild -- the plain swing already in the server queue hits the shield. Re-send now, so
-- `queue addclearfull` replaces it with the raze round. Same gates and the same 1/sec throttle
-- (its own stamp, so a raise and a drop in one second do not swallow each other).
--
-- ONLY FOR A NEW SHIELD (v4.7.469). 336 also matches every REBOUND line, and called this on each
-- one. A Two Handed Runewarden's log: one shield, then about 200 rebounds in 3 seconds -- each
-- rebound re-sent the round, each re-send was answered by another rebound, about one network
-- round trip apart, and the broken throttle above stopped none of them. A rebound off a shield we
-- already know about brings nothing new: the round already carries the raze. 336 now calls this
-- only when `shielded` goes from false to true.
function ataxiaBasher_shieldRaised()
  ataxiaTemp = ataxiaTemp or {}
  if type(target) ~= "number" then return end
  if not (ataxiaBasher and ataxiaBasher.enabled) then return end
  if ataxiaBasher.paused then return end
  if ataxiaTemp.swarmHold then return end
  local nowT = (getEpoch and getEpoch()) or 0
  if nowT - (tonumber(ataxiaTemp.shieldRaiseAt) or -1e9) < SHIELD_RESEND_GAP then return end
  ataxiaTemp.shieldRaiseAt = nowT
  if ataxiaBasher_attack then ataxiaBasher_attack() end
end

-- ============================================================================
-- Damage tracking for extreme damage rate detection
-- ============================================================================
ataxiaBasher_dmgSamples = ataxiaBasher_dmgSamples or {}
ataxiaBasher_dmgWindowSec = 5
-- Shortest span the incoming-damage rate is willing to be measured over. Below this we are
-- looking at a burst, not a rate, and dividing by the real (tiny) span extrapolates it wildly.
ataxiaBasher_dmgMinSpan = 3

function ataxiaBasher_recordDamage(amount)
  if not ataxiaBasher.enabled then return end
  if amount <= 0 then return end
  table.insert(ataxiaBasher_dmgSamples, {getEpoch(), amount})
  local cutoff = getEpoch() - ataxiaBasher_dmgWindowSec
  while #ataxiaBasher_dmgSamples > 0 and ataxiaBasher_dmgSamples[1][1] < cutoff do
    table.remove(ataxiaBasher_dmgSamples, 1)
  end
end

-- TRUE incoming damage, from `Health lost: N (type).` via bashStats_recordIncoming (v4.7.243).
-- Kept in its own window rather than merged into ataxiaBasher_dmgSamples: the two feeds measure
-- different things (gross damage vs net HP delta) and merging them would double-count every hit
-- that appears in both.
ataxiaBasher_incSamples = ataxiaBasher_incSamples or {}

function ataxiaBasher_recordIncoming(amount)
  amount = tonumber(amount) or 0
  if amount <= 0 then return end
  if not (ataxiaBasher and ataxiaBasher.enabled) then return end
  local nowT = getEpoch()
  table.insert(ataxiaBasher_incSamples, {nowT, amount})
  -- The same hit, grouped into attacks per room (v4.7.514, ataxiaBasher_noteAttackHit below).
  if ataxiaBasher_noteAttackHit then ataxiaBasher_noteAttackHit(amount, nowT) end
  local cutoff = nowT - ataxiaBasher_dmgWindowSec
  while #ataxiaBasher_incSamples > 0 and ataxiaBasher_incSamples[1][1] < cutoff do
    table.remove(ataxiaBasher_incSamples, 1)
  end
end

local function windowSum(samples, cutoff)
  local total, oldest = 0, nil
  for _, s in ipairs(samples) do
    if s[1] >= cutoff then
      total = total + s[2]
      if not oldest or s[1] < oldest then oldest = s[1] end
    end
  end
  return total, oldest
end

-- THE HEALTH THE SAFETIES READ (v4.7.512). While numbness is up our health does not move and
-- every hit is owed (basher/016_Numb_Debt.lua): the safeties below read health MINUS that debt,
-- so they act before the game collects it. With no debt both are the plain readings. 0 and nil
-- keep their meaning ("unknown"), which is why the two fall back and never invent a value.
function ataxiaBasher_safeHp()
  if ataxia_effHp then return ataxia_effHp() end
  return tonumber(ataxia.vitals and ataxia.vitals.hp)
end

function ataxiaBasher_safeHpp()
  if ataxia_effHpp then return ataxia_effHpp() end
  return tonumber(ataxia.vitals and ataxia.vitals.hpp)
end

-- Incoming HP per second over the last ataxiaBasher_dmgWindowSec, from whichever feed reports
-- MORE. The gross feed is the honest one, but it only exists where the game prints the
-- damage-type line; the net-delta feed is the floor that keeps the watchdog working elsewhere.
-- Divided by the ELAPSED span, not the nominal window: a fight three seconds old must read as
-- its real rate rather than three fifths of it -- being late is the failure mode we are fixing.
function ataxiaBasher_incomingRate()
  local nowT = getEpoch()
  local cutoff = nowT - ataxiaBasher_dmgWindowSec
  local gross, gOld = windowSum(ataxiaBasher_incSamples, cutoff)
  local net, nOld = windowSum(ataxiaBasher_dmgSamples, cutoff)
  local total, oldest = gross, gOld
  if net > total then total, oldest = net, nOld end
  if total <= 0 or not oldest then return 0 end
  -- DIVIDE BY A REAL MEASUREMENT WINDOW, NOT BY HOW CLOSE THE HITS HAPPENED TO LAND
  -- (corrected v4.7.253).
  --
  -- v4.7.243 clamped this to a MINIMUM of one second, reasoning that a fight three seconds old
  -- should read at its true rate rather than three fifths of it. That is right for a sustained
  -- fight and badly wrong for a burst: three blows inside 0.3s divided by a 1s floor reports
  -- THREE TIMES the sustained rate, and in a crowded room every round looks like that.
  --
  -- The live log is the result -- "DYING FAST -- 83% and ~5.7s to live" while at 83% health,
  -- fired on essentially every prompt, with the escape ladder thrashing between rooms at
  -- 60-83% HP instead of fighting. The alarm that was built to fire eleven thousand HP earlier
  -- than we died had become one that never stopped firing, which is the same thing as no alarm.
  --
  -- A rate needs TIME. Clamping the divisor UP to a minimum window damps a burst into its
  -- honest contribution instead of extrapolating it: 2,000 damage in 0.2s becomes ~667/s
  -- rather than 2,000/s, while a genuinely sustained 2,150/s still reports 2,150/s because its
  -- samples really do span the window. The original death still trips this comfortably.
  local span = nowT - oldest
  local minSpan = tonumber(ataxiaBasher_dmgMinSpan) or 3
  if span < minSpan then span = minSpan end
  return total / span
end

-- ---------------------------------------------------------------------------
-- THE DANGER ALARM (rewritten v4.7.243)
-- ---------------------------------------------------------------------------
-- The old test was `net HP delta over 5s >= maxhp * 0.6`. Three separate reasons it could not
-- fire in the fight that killed us (caves beneath Kuthalebak, ~2,150 HP/s against an ~18,700
-- pool): healing subtracted from the samples, the bar was an absolute fraction of a large pool,
-- and it was only ever evaluated INSIDE ataxiaBasher_attack after the holds -- so it went quiet
-- exactly while we were escaping.
--
-- Judge TIME TO DEATH instead. `hp / incoming-per-second` is the only figure that means the
-- same thing at every pool size, and against 2,150 HP/s it crosses a 6-second floor while we
-- still have ~13,000 HP -- i.e. near full health, which is where the user wanted the alarm.
-- The old absolute test is kept as an OR so this can only ever be MORE sensitive than before.
function ataxiaBasher_isDamageRateExtreme()
  local rate = ataxiaBasher_incomingRate()
  if rate > 0 then
    local hp = ataxiaBasher_safeHp() or 0
    local ttl = tonumber(ataxiaBasher.dangerTTL) or 6
    if hp > 0 and (hp / rate) <= ttl then return true end
  end
  if #ataxiaBasher_dmgSamples < 2 then return false end
  local cutoff = getEpoch() - ataxiaBasher_dmgWindowSec
  local totalDmg = windowSum(ataxiaBasher_dmgSamples, cutoff)
  local threshold = (ataxia.vitals.maxhp or 5000) * 0.6
  return totalDmg >= threshold
end

-- Seconds of life left at the current incoming rate, or nil when nothing is hitting us.
-- Display/diagnostic use; the alarm above does its own arithmetic.
function ataxiaBasher_secondsToLive()
  local rate = ataxiaBasher_incomingRate()
  if rate <= 0 then return nil end
  local hp = ataxiaBasher_safeHp() or 0
  if hp <= 0 then return nil end
  return hp / rate
end

-- ============================================================================
-- Layered defense: percentage-based thresholds (backward-compatible)
-- ============================================================================
function ataxiaBasher_initThresholds()
  if not ataxiaBasher.fleeThresholdPct then
    if ataxiaBasher.fleeThreshold and ataxiaBasher.fleeThreshold > 100
       and ataxia.vitals.maxhp and ataxia.vitals.maxhp > 0 then
      ataxiaBasher.fleeThresholdPct = math.floor((ataxiaBasher.fleeThreshold / ataxia.vitals.maxhp) * 100)
    else
      ataxiaBasher.fleeThresholdPct = 25
    end
  end
  if not ataxiaBasher.shieldThresholdPct then ataxiaBasher.shieldThresholdPct = 40 end
  -- Seconds of projected life below which the damage watchdog trips (v4.7.243).
  if not ataxiaBasher.dangerTTL then ataxiaBasher.dangerTTL = 6 end
  if not ataxiaBasher.fleeRecoveryPct then ataxiaBasher.fleeRecoveryPct = 70 end
  if not ataxiaBasher.bloodMaidenBosses then
    ataxiaBasher.bloodMaidenBosses = {
      ["Rhuzios, the Mummy Lord"] = true,
      ["Underlord Seroth"] = true,
      ["Underlord Dreyvos"] = true,
    }
  end
  if not ataxiaBasher.safeRooms then
    ataxiaBasher.safeRooms = {
      ["The Alcazar"] = { room = 53454, recoveryPct = 100 },
    }
  end
end

-- `bash threshold <hp>` and `levi setup basher flee <hp>`. The code reads the PERCENTAGE. The health
-- number was read once, to make the first percentage, so a later change of the number did nothing at all
-- (v4.7.568). Both commands come here now and set the two together. Returns the percentage, or nil when
-- our maximum health is not known yet (then the number waits for ataxiaBasher_initThresholds).
function ataxiaBasher_setFleeHp(hp)
  hp = tonumber(hp)
  if not hp or hp <= 0 then return nil end
  ataxiaBasher.fleeThreshold = hp
  local max = tonumber(ataxia.vitals and ataxia.vitals.maxhp) or 0
  ataxiaBasher.fleeThresholdPct = max > 0 and math.max(1, math.min(95, math.floor(hp / max * 100))) or nil
  return ataxiaBasher.fleeThresholdPct
end

-- Returns: "attack", "shield", "flee", or "wait", and the reason (Stage 2 of the decision log,
-- docs/plans/decision-log.md). A QUERY: it records nothing; its consumer (attackRound) records the
-- reason. The reason is formatted only while a decision-log frame is open (whyText). Lua drops a
-- second return in `local x = f()` and in any argument but the last, so callers are unchanged.
function ataxiaBasher_dangerLevel()
  if ataxiaTemp.bashFlee then return "wait", "a flee is under way (waiting for 100% health)" end

  -- Health minus the numbness debt (v4.7.512). 0 is still "unknown": the debt never makes a 0.
  local hpp = ataxiaBasher_safeHpp() or 0
  if hpp == 0 then return "wait", "health unknown (0 on the prompt)" end
  local debtNote = (ataxia_numbDebtNote and ataxia_numbDebtNote()) or ""

  if ataxia.afflictions.aeon or ataxia.afflictions.paralysis or ataxia.afflictions.peace then
    return "wait", (ataxia.afflictions.aeon and "afflicted: aeon") or (ataxia.afflictions.paralysis and "afflicted: paralysis")
      or "afflicted: peace"
  end

  ataxiaBasher_initThresholds()

  -- A ROOM OF SHIELD-SAFE DENIZENS (v4.7.519): shield and hold instead of leaving, in every area.
  -- Before both flee arms, so neither the disengage nor `executeFlee` runs while such a stand holds.
  ataxiaBasher_noteShieldState()
  local safeStand = ataxiaBasher_safeStand(hpp)
  if safeStand then
    return safeStand, safeStand == "shield" and "a shield-safe stand: the shield is sent again"
      or "a shield-safe stand holds (every denizen here only hit the shield)"
  end

  -- THE MAGI REFLECTION STAND (basher/017, user 2026-11-28): one denizen hitting too hard -> cast
  -- reflection at me and heal, ahead of the flee, the swarm's disengage and the kite. It yields on
  -- its own (floor, a lethal hit) only to a path that can act (2026-11-30), or hands the room to the
  -- Magi kite when one more blow is too many, and then this function runs on as before.
  if ataxiaBasher_magiReflectHolds then
    local okR, holds = pcall(ataxiaBasher_magiReflectHolds, hpp)
    if okR and holds then return "attack", "the Magi reflection stand holds the room" end
  end

  local attackWhy = "no danger rule applies" -- the reason of the "attack" at the end (a local only)
  if ataxiaBasher_isNoFleeArea(gmcp.Room.Info.area) then
    -- No-flee area (World Tree, Mnemosyne): never run from the AREA -- but leaving the ROOM is
    -- both possible and the whole point of the swarm ladder.
    --
    -- THE MISSING BRANCH (v4.7.243): `hpp <= fleePct` lived only in the else-arm below, so at 5%
    -- HP in the tower this function returned "attack". That is how we came to swing Valafar at
    -- 1024 HP of an ~18,700 pool. Ask the swarm to leave the room; only if it actually can do we
    -- spend the round on that. A refusal (no validated route back) means fighting in place is
    -- genuinely the best available answer, and muting the basher there would be lethal -- so we
    -- deliberately fall through to the shield/attack tail rather than returning "wait".
    -- THE MAGI KITE (v4.7.530, mnemosyne/018): a Magi in the tower below the escape line casts,
    -- steps out and comes back instead of the disengage and the last stand. While it runs, the round
    -- is its hit; its moves are held by ataxiaTemp.magiKiteHold above. It answers false, with its
    -- reason said by the kite, in every other case, and the branch below runs unchanged.
    local K = ataxia.mnemosyne and ataxia.mnemosyne.magiKite
    if K and K.owns then
      local okK, owns = pcall(K.owns, hpp)
      if okK and owns then
        -- K.owns takes the kite's look first: a move it queued just now must not meet an attack's
        -- `queue addclearfull` on this very round (2026-11-30).
        if ataxiaTemp.magiKiteHold then return "wait", "the Magi kite's move waits in the queue" end
        return "attack", "the Magi kite owns the round"
      end
    end
    local fleePct = ataxiaBasher.fleeThresholdPct or 25
    local spiking = ataxiaBasher_isDamageRateExtreme()
    local noWay = "no swarm tactics loaded"
    local SW = ataxia.mnemosyne and ataxia.mnemosyne.swarm
    -- HIT AND RUN TAKES A DYING-FAST ALARM IN ITS ROOM (2026-12-01, mnemosyne/009 S.hitRunOwnsAlarm).
    -- At wade 30+, in a room where one attack took 4000 or more, one such attack trips the damage
    -- watchdog by itself. Above the escape line and the panic floor the swarm steps out with no hit,
    -- heals once next door and comes back (user: "Time for one sip and go back in"), instead of the
    -- disengage's 85%-and-cured recovery below. Ahead of the shed: the cycle's step out is the Roll
    -- Hide tumble when the boon is up. When the cycle cannot act it says why and this runs on as before.
    if SW and SW.hitRunOwnsAlarm and hpp > fleePct
       and (spiking or (SW.dyingFastRecent and SW.dyingFastRecent())) then
      local okH, owns, hwhy = pcall(SW.hitRunOwnsAlarm, hpp)
      if okH and owns then
        whyDecide("danger", "hit and run", "%s%%: %s", tostring(hpp), tostring(hwhy))
        return "wait", whyText("the hit and run steps out first (%s)", tostring(hwhy))
      end
    end
    -- ONE OWNER AT THE PANIC (2026-11-30, the Dyissan death). This handler runs BEFORE the swarm's
    -- own vitals handler, and an attack round queued with equilibrium up runs at once. At the panic
    -- floor, or dying fast, a ready Roll Hide / Terror shed goes now (S.panicFirst, the swarm's own
    -- _maybePanic) and this round waits; no last stand starts behind it. When the shed is not ready,
    -- the disengage and the last stand below decide as before, and a stand that starts then owns the
    -- moment: the panic refuses while it holds (S.panicTumbleReady).
    if SW and SW.panicFirst then
      local okP, shed, shedWhy = pcall(SW.panicFirst, hpp)
      if okP and shed then
        whyDecide("danger", "panic first", "%s%%: %s -- no last stand and no attack", tostring(hpp), tostring(shedWhy))
        return "wait", whyText("the panic tumble owns the moment (%s)", tostring(shedWhy))
      end
    end
    -- DYING FAST OUTLIVES ONE HEAL (2026-11-30): within the swarm's dying-fast memory the disengage
    -- is still asked, so a heal bounce does not hand the round to an attack that takes the equilibrium.
    local dyingRecent, dyingAgo = false, nil
    if SW and SW.dyingFastRecent then
      local okD, r, ago = pcall(SW.dyingFastRecent)
      if okD and r then dyingRecent, dyingAgo = true, ago end
    end
    if hpp <= fleePct or spiking or dyingRecent then
      local S = SW
      if S and S.disengage then
        local ok, why = false, nil
        local cause = spiking and "incoming damage" or (hpp <= fleePct and ("HP " .. hpp .. "%"))
          or string.format("dying fast %.1fs ago", tonumber(dyingAgo) or 0)
        pcall(function() ok, why = S.disengage(cause .. debtNote) end)
        if ok then return "wait", whyText("the swarm disengages (%s)", tostring(why or "no reason given")) end
        -- SAY WHY (v4.7.513, "Silent gates"). The Seasone death (2026-11-23) printed "no way out"
        -- while the real reason was "the explorer is off". Throttled: this runs on every attack.
        noWay = why or "the swarm refused with no reason"
        -- THE KITE BEFORE "CANNOT LEAVE" (2026-11-30, the Tsol'dasi death). The disengage refused
        -- (there: "the explorer is off") and the round went to 11 staffcasts from 39% to 13%. A Magi
        -- kite needs no explorer: this danger stands in for its health line, and if it can act it owns
        -- the round. When it cannot, its reason joins the line (only a reason that is news: not
        -- "not a Magi").
        local kiteNote = ""
        if K and K.tryStart then
          local okT, started = pcall(K.tryStart, hpp, cause .. ", and the swarm cannot leave (" .. noWay .. ")")
          if okT and started then
            if ataxiaTemp.magiKiteHold then
              return "wait", whyText("the Magi kite leaves first: %s and the swarm cannot leave (%s)", cause, noWay)
            end
            return "attack", whyText("the Magi kite owns the round: %s and the swarm cannot leave (%s)", cause, noWay)
          end
          local kw = ataxiaTemp.magiKiteWhyNot
          local cls = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
          if kw and type(cls) == "string" and cls:lower():find("magi", 1, true) == 1 then
            kiteNote = "; no kite: " .. tostring(kw)
          end
        end
        local nowT = (getEpoch and getEpoch()) or 0
        if noWay ~= ataxiaTemp.disengageNoWhy
            or (nowT - (tonumber(ataxiaTemp.disengageNoAt) or 0)) >= 5 then
          ataxiaTemp.disengageNoWhy, ataxiaTemp.disengageNoAt = noWay, nowT
          ataxiaEcho("DANGER: cannot leave this room -- " .. noWay .. kiteNote .. "." .. debtNote)
        end
      end
      attackWhy = whyText("a no-flee area, %s, and no way out (%s): fighting on",
        spiking and "extreme incoming damage" or ("health " .. tostring(hpp) .. "%"), noWay)
    end
    -- THE LAST STAND (v4.7.486): no way out and one or two rounds from death -- shield and heal.
    local stand = ataxiaBasher_lastStand(hpp) -- v4.7.490: "shield", "wait" or nil
    if stand then
      return stand, stand == "shield"
        and whyText("the last stand: no way out (%s) at %s%%, shielding", noWay, tostring(hpp))
        or whyText("the last stand holds until %s%%", tostring(tonumber(ataxiaBasher.lastStandRelease) or 70))
    end
    -- Shield as a one-cycle guard on a spike. `canShield()` used to gate the ALARM itself, which
    -- made this branch unreachable in every real tower fight: it returns false whenever a room
    -- denizen is on the area target list, i.e. the normal case. It now gates only the shielding.
    if spiking then
      if ataxiaBasher_canShield and ataxiaBasher_canShield() and not ataxia.defences.shield then
        ataxiaEcho("DANGER: Extreme incoming damage in no-flee area! Shielding." .. debtNote)
        return "shield", "extreme incoming damage in a no-flee area"
      end
      -- Throttled: this is evaluated on the attack path, so an unthrottled echo prints for
      -- every round of a fight we have already decided to stand and fight (v4.7.253).
      local nowT = (getEpoch and getEpoch()) or 0
      if (nowT - (tonumber(ataxiaTemp.dangerEchoAt) or 0)) >= 5 then
        ataxiaTemp.dangerEchoAt = nowT
        -- v4.7.514 (the oryx death): with the weapon refused for both arms, "fighting on" was false.
        local armsOut = ataxiaBasher_weaponRefused and ataxiaBasher_weaponRefused()
        local doing = armsOut and "both arms out -- the weapon attack is refused, only battlerage and pet ride"
          or "fighting on"
        ataxiaEcho("DANGER: Extreme incoming damage in no-flee area -- not leaving (" .. noWay .. "), " .. doing .. "." .. debtNote)
      end
    end
  else
    local fleePct = ataxiaBasher.fleeThresholdPct or 25
    if hpp <= fleePct then return "flee", whyText("health %s%% at or under the flee line %s%%", tostring(hpp), tostring(fleePct)) end

    if ataxiaBasher_isDamageRateExtreme() then
      ataxiaEcho("DANGER: Extreme incoming damage rate detected! Fleeing." .. debtNote)
      return "flee", "extreme incoming damage rate"
    end
  end

  local shieldPct = ataxiaBasher.shieldThresholdPct or 40
  if hpp <= shieldPct and ataxiaBasher_canShield and ataxiaBasher_canShield() and not ataxia.defences.shield then
    return "shield", whyText("health %s%% at or under the shield line %s%%", tostring(hpp), tostring(shieldPct))
  end

  return "attack", attackWhy
end

-- ============================================================================
-- THE LAST STAND (v4.7.486)
-- ============================================================================
-- From a death (2026-11-10, tash'la warrior + interceptor, run 223): the Prey affix made every
-- denizen follow our one retreat, the retreat back was refused (85% and cured), and from 28% down
-- to 15% the only action left was another attack. `ataxiaBasher_canShield()` says no whenever a
-- target-list denizen is here and `noShieldBreak` does not name it -- in the tower, that is every
-- fight -- so the shield never went up. Sips and moss healed about 1,000 HP/s against 2,000 in;
-- a shield stops the 2,000. The last round was 4,592 into 4,592 health.
--
-- So: in a no-flee area, with no retreat the swarm can take, at critical health, shield even with
-- denizens here, and HOLD the attacks (an attack drops the shield) until health is back at
-- `lastStandRelease` (70%) or `LAST_STAND_MAX` seconds pass. A denizen that breaks the shield is
-- learned by name (`ataxiaBasher_onShieldLine`, trigger "Shield Broken By Denizen") and never
-- trusted with a last stand again; the denizen still had to spend a round to do it.
--
-- Critical = HP% at or below the swarm's `escapeAt` (35), or raw HP at or below its `panicHp`
-- (3000) -- the same two lines the escape ladder uses, so the shield goes up where the retreat
-- would have gone. `bash laststand off` turns it off.
local LAST_STAND_MAX = 30      -- seconds a last stand may hold the attacks
local LAST_STAND_RESEND = 3    -- seconds before a `touch shield` that did not take is sent again
local LAST_STAND_TRIES = 2     -- sends before a shield that never rises is given up (v4.7.490)
local LAST_STAND_COOLDOWN = 10 -- seconds after a stand gives up, or its shield breaks, before another

local function lastStandNow() return (getEpoch and getEpoch()) or os.time() end

-- A STAND STARTS A SAFE BAND UNDER ITS RELEASE (v4.7.663; review of v4.7.662). A stand starts at the escape line and
-- lets go at `lastStandRelease` (70) with no cooldown. The escape line can come close to the release: while health
-- is hidden it is at least 50, and Last Word adds one explosion (16 points at 13,000 health): 66, and more with a
-- bigger explosion. At or near the release the stand ended and started again on every prompt (`cq all` and
-- `touch shield` each time), and one sip crosses a band of a few points. So the START uses the line capped at
-- release - LAST_STAND_BAND. Only the start: the escape line itself (the ladder, the kite, the hit and run, the
-- tincture) keeps its full reserve, and the raw-health panic floor below is not capped.
local LAST_STAND_BAND = 15

function ataxiaBasher_lastStandCritical(hpp, forStart)
  local S = ataxia.mnemosyne and ataxia.mnemosyne.swarm
  local cfg = (S and S._cfg and S._cfg()) or {}
  local pct = (S and S.escapeLine and S.escapeLine()) or tonumber(cfg.escapeAt) or 35
  if forStart then pct = math.min(pct, (tonumber(ataxiaBasher.lastStandRelease) or 70) - LAST_STAND_BAND) end
  if (tonumber(hpp) or 100) <= pct then return true end
  local floor = (S and S.panicFloor and S.panicFloor()) or tonumber(cfg.panicHp) or 0
  local raw = ataxiaBasher_safeHp() -- minus the numbness debt (v4.7.512)
  return floor > 0 and raw ~= nil and raw > 0 and raw <= floor
end

-- Denizens that every player's copy knows as shield breakers (part of the lower-case name). Both
-- firestorm elementals broke the last stand's shield about 1 s after it rose (v4.7.587,
-- kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt); each cost 3.12 s of equilibrium.
local SHIELD_BREAKERS = { "firestorm elemental" }

-- Does this denizen break shields: built in, or learned (saved)?
function ataxiaBasher_breaksShields(name)
  if type(name) ~= "string" then return false end
  local low = name:lower()
  for _, part in ipairs(SHIELD_BREAKERS) do
    if low:find(part, 1, true) then return true end
  end
  local known = ataxiaBasher.shieldBreakers
  return type(known) == "table" and known[low] ~= nil
end

-- DENIZENS WHOSE HITS PASS THE SHIELD, BY NAME (2026-12-11). A manifested nightmare's hits land through our tattoo
-- shield with no shield-break line (kb/mechanics/mnemosyne-affixes.md, "The manifested nightmare": the death of
-- 2026-11-20, kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt). Learning it from two hits each time
-- (ataxiaBasher_lastStandHit) cost us again on 2026-12-11 (death record 2026-12-11_144044): the stand held our
-- attacks 14:39:02.9-09.7 while the nightmare sat at 62%, and spent two `touch shield` (2.29 s of equilibrium each).
-- A room with one of these is a shield-pass room from the start (ataxiaBasher_shieldPassHere): no stand, no
-- `touch shield`, and a running stand ends when one comes in (ataxiaBasher_lastStandHolding).
local SHIELD_PASSERS = { "manifested nightmare" }

-- Does this denizen's hit pass our shield (by name)?
function ataxiaBasher_passesShield(name)
  if type(name) ~= "string" then return false end
  local low = name:lower()
  for _, part in ipairs(SHIELD_PASSERS) do
    if low:find(part, 1, true) then return true end
  end
  return false
end

-- A denizen in the room whose hits pass our shield, or nil.
function ataxiaBasher_shieldPasserHere()
  if type(ataxia.denizensHere) ~= "table" then return nil end
  for _, name in pairs(ataxia.denizensHere) do
    if ataxiaBasher_passesShield(name) then return name end
  end
  return nil
end

-- A denizen in the room that breaks our shield.
function ataxiaBasher_shieldBreakerHere()
  if type(ataxia.denizensHere) ~= "table" then return nil end
  for _, name in pairs(ataxia.denizensHere) do
    if ataxiaBasher_breaksShields(name) then return name end
  end
  return nil
end

-- Can the swarm still take us out of this room? Then the retreat comes first.
local function lastStandRetreatOpen()
  local S = ataxia.mnemosyne and ataxia.mnemosyne.swarm
  if not (S and S._enabled and S._enabled()) then return false end
  if S.state == "recovering" or (S.moveLocked and S.moveLocked()) then return true end
  local ok, ready = pcall(function() return S._escapeRouteReady and S._escapeRouteReady() end)
  return ok and ready == true
end

-- Should a NEW last stand start? Side-effect-free.
function ataxiaBasher_lastStandWanted(hpp)
  if ataxiaBasher.lastStand == false then return false end
  if not ataxiaBasher_isNoFleeArea() then return false end
  if ataxiaBasher_bravado() or ataxiaBasher_tattoosDead() or ataxiaBasher_recklessRage() then return false end
  if ataxia.defences and ataxia.defences.shield then return false end
  if not ataxiaBasher_lastStandCritical(hpp, true) then return false end -- true: the start's band under the release
  local breaker = ataxiaBasher_shieldBreakerHere()
  if breaker then return false, breaker .. " breaks shields" end
  local passer = ataxiaBasher_shieldPasserHere() -- 2026-12-11: known by name
  if passer then return false, passer .. ": its hits pass the shield" end
  if ataxiaBasher_shieldPassHere() then return false end -- 2026-11-20: hits came through it here
  if lastStandRetreatOpen() then return false end
  local cool = tonumber(ataxiaTemp and ataxiaTemp.lastStandCoolUntil)
  if cool and lastStandNow() < cool then return false end
  -- v4.7.521: last, so its reason is said only when a stand would otherwise start.
  local legs = ataxiaBasher_proneNoShield()
  if legs then return false, legs end
  return true
end

local function lastStandClear()
  ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt = nil, nil
  ataxiaTemp.lastStandSends, ataxiaTemp.lastStandUp = nil, nil
  ataxiaTemp.lastStandUpAt, ataxiaTemp.lastStandPassHits = nil, nil
  ataxiaTemp.lastStandBlockedAt, ataxiaTemp.lastStandBlockedRoom = nil, nil -- v4.7.514
  ataxiaTemp.lastStandBlockedBy, ataxiaTemp.lastStandBlockSaid = nil, nil
  ataxiaTemp.lastStandSafe, ataxiaTemp.lastStandSafeSaid = nil, nil -- v4.7.519
end

local function lastStandEnd(why, cool)
  lastStandClear()
  ataxiaTemp.lastStandCoolUntil = cool and (lastStandNow() + LAST_STAND_COOLDOWN) or nil
  ataxiaEcho("LAST STAND over (" .. why .. ") -- attacking.")
  whyDecide("danger", "last stand over", "%s%s", tostring(why), cool and ("; no new stand for " .. LAST_STAND_COOLDOWN .. " s") or "")
end

-- A DEATH ENDS THE STAND (2026-12-04). Only a basher round called lastStandEnd, and the death path turns
-- the basher off, so the fields stayed until the age bound (30 s, 120 s in a shield-safe room) and every
-- DIAGNOSE sender held for a stand that was over. Called by ataxiaBasher_onDeath (genrunning/001) on a
-- real death. No "attacking" echo: we are dead. Returns true when a stand was on.
function ataxiaBasher_lastStandForget(why)
  ataxiaTemp = ataxiaTemp or {}
  local was = ataxiaTemp.lastStandAt ~= nil
  lastStandClear()
  ataxiaTemp.shieldQueuedAt = nil
  ataxiaTemp.lastStandCoolUntil = nil
  if was then whyDecide("danger", "last stand over", "%s", tostring(why or "forgotten")) end
  return was
end

-- Is a last stand still on? Ends it at the release health, at LAST_STAND_MAX, or when a shield we
-- SAW go up is down again (broken). A shield that never went up is the caller's business
-- (ataxiaBasher_lastStand counts the tries), because until it rises the stand must keep holding.
function ataxiaBasher_lastStandHolding()
  ataxiaTemp = ataxiaTemp or {}
  local at = tonumber(ataxiaTemp.lastStandAt)
  if not at then return false end
  local nowT = lastStandNow()
  -- The same reading that started the stand (v4.7.512): a stand started on health minus the
  -- numbness debt and released on plain health would start and end on every round.
  local hpp = ataxiaBasher_safeHpp() or 0
  local release = tonumber(ataxiaBasher.lastStandRelease) or 70
  local shielded = ataxia.defences and ataxia.defences.shield
  if shielded then
    ataxiaTemp.lastStandUp = true
    ataxiaTemp.lastStandUpAt = ataxiaTemp.lastStandUpAt or nowT -- first seen up (see lastStandHit)
  end
  -- A DENIZEN WHOSE HITS PASS THE SHIELD IS HERE (2026-12-11): a manifested nightmare came in, or a kill made one,
  -- during the stand. The stand would hold our attacks behind a shield that cannot stop it, so it ends now, with
  -- the cooldown -- unless the shield blocked another denizen in this room in the last 10 s (the per-attacker
  -- rule of v4.7.514, as in ataxiaBasher_lastStandHit).
  local passer = ataxiaBasher_shieldPasserHere()
  if passer and not ataxiaBasher_shieldBlockedHere() then
    lastStandEnd(passer .. ": its hits pass the shield; no shield in this room", true)
    return false
  end
  -- IN A SHIELD-SAFE ROOM THE STAND HOLDS TO THE RECOVERY GATE (v4.7.519). The log of 2026-11-24:
  -- a savage boar and a fearsome lion hit only the shield for 6 s, the stand let go at 72%, and
  -- our attack dropped the shield. While every denizen here is shield-safe and no hit passed the
  -- shield in this stand, the release is the explorer's return gate (85% and cured), the cap is
  -- SHIELD_SAFE.STAND_MAX, and a broken shield still ends it. Otherwise the old rules below.
  local safe, safeWhy = ataxiaBasher_standSafeHold()
  if not safe and ataxiaTemp.lastStandSafe then
    -- The stand that REPLACED a retreat: an unsafe denizen came in (or a hit passed). Hand the
    -- round back to the ladder if it can leave; else this is an ordinary last stand from now on.
    ataxiaTemp.lastStandSafe = nil
    if not ataxiaBasher_isNoFleeArea() or lastStandRetreatOpen() then
      lastStandEnd(tostring(safeWhy) .. " -- back to the escape ladder")
      return false
    end
  end
  if safe then
    local ready, gate = ataxiaBasher_shieldSafeRecovered()
    local cap = tonumber(ataxiaBasher_SHIELD_SAFE.STAND_MAX) or LAST_STAND_MAX
    if ready then
      lastStandEnd("recovered in a shield-safe room: " .. gate)
    elseif (nowT - at) >= cap or (nowT - at) < 0 then
      lastStandEnd("held " .. cap .. "s in a shield-safe room")
    elseif ataxiaTemp.lastStandUp and not shielded then
      lastStandEnd("the shield is down", true)
    else
      if hpp >= release and not ataxiaTemp.lastStandSafeSaid then
        ataxiaTemp.lastStandSafeSaid = true
        ataxiaEcho("LAST STAND holds past " .. release .. "%: every denizen here is shield-safe ("
          .. tostring(safeWhy) .. ") -- attacks held until " .. gate .. ".")
      end
      return true
    end
    return false
  end
  if hpp >= release then
    lastStandEnd("health back to " .. hpp .. "%")
  elseif (nowT - at) >= LAST_STAND_MAX or (nowT - at) < 0 then
    lastStandEnd("held " .. LAST_STAND_MAX .. "s")
  elseif ataxiaTemp.lastStandUp and not shielded then
    lastStandEnd("the shield is down", true)
  else
    return true
  end
  return false
end

-- THE LAST STAND DECIDES THE ROUND (v4.7.490). Returns "shield" (send `touch shield`), "wait"
-- (build no attack round), or nil (no last stand: carry on).
--
-- From a death (2026-11-11, two errant frost elementals): v4.7.486 sent the shield and then, for
-- the 3 s resend window, answered "no last stand" -- so the danger check fell through to "attack",
-- and every attack sends `queue addclearfull`, which deleted the queued `touch shield`. The stand
-- printed, the shield never went up, and we bit and culled for 5 s until a 750 vapour killed us.
-- From the first send until the stand ends, nothing else may queue a round.
function ataxiaBasher_lastStand(hpp)
  ataxiaTemp = ataxiaTemp or {}
  local nowT = lastStandNow()
  if ataxiaTemp.lastStandAt and ataxiaBasher_lastStandHolding() then
    if ataxia.defences and ataxia.defences.shield then return "wait" end
    -- PRONE ON A BAD LEG WITH NO SHIELD UP (v4.7.521): the stand is refused, so the resend cannot
    -- work and the resend window would hold the attacks for nothing. End the stand (no cooldown:
    -- once a leg mends or we are up, a new stand may start at once) so the danger check and the
    -- swarm's ladder can move us -- the tumble needs no legs (v4.7.513). A shield that is already
    -- up is kept: being knocked down does not drop it, so that stand holds.
    local legs = ataxiaBasher_proneNoShield()
    if legs then
      lastStandEnd(legs)
      return nil
    end
    local since = nowT - (tonumber(ataxiaTemp.lastStandSentAt) or 0)
    if since >= 0 and since < LAST_STAND_RESEND then return "wait" end
    if (ataxiaTemp.lastStandSends or 0) >= LAST_STAND_TRIES then
      lastStandEnd("the shield did not go up after " .. LAST_STAND_TRIES .. " tries", true)
      return nil
    end
    ataxiaTemp.lastStandSentAt = nowT
    ataxiaTemp.lastStandSends = (ataxiaTemp.lastStandSends or 0) + 1
    ataxiaTemp.lastStandFlush = true
    whyDecide("danger", "last stand: shield again", "the shield is not up after %s s (try %s of %s)",
      tostring(LAST_STAND_RESEND), tostring(ataxiaTemp.lastStandSends), tostring(LAST_STAND_TRIES))
    return "shield"
  end
  local wanted, notWhy = ataxiaBasher_lastStandWanted(hpp)
  if not wanted then
    if notWhy then ataxiaBasher_shieldRefusedSay("no last stand -- " .. notWhy) end
    return nil
  end
  ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt = nowT, nowT
  ataxiaTemp.lastStandSends, ataxiaTemp.lastStandUp = 1, nil
  ataxiaTemp.lastStandBlockedAt, ataxiaTemp.lastStandBlockSaid = nil, nil -- v4.7.514: this stand's own
  ataxiaTemp.lastStandFlush = true
  -- A raised escape line says why (2026-12-11: Echo of Nemuritoaure, mnemosyne/009 S.escapeLineWhy).
  local S = ataxia.mnemosyne and ataxia.mnemosyne.swarm
  local lineWhy = S and S.escapeLineWhy and S.escapeLineWhy()
  ataxiaEcho("LAST STAND: " .. tostring(hpp) .. "% and no way out -- shielding, attacks held until "
    .. (tonumber(ataxiaBasher.lastStandRelease) or 70) .. "%" .. (lineWhy and (" (" .. lineWhy .. ")") or "") .. ".")
  whyDecide("danger", "last stand", "%s%% and no way out: shield, attacks held until %s%%%s", tostring(hpp),
    tostring(tonumber(ataxiaBasher.lastStandRelease) or 70), lineWhy and ("; " .. lineWhy) or "")
  return "shield"
end

-- WHY NO `cq all` AND NO DIAGNOSE MAY GO OUT NOW, or nil. The one rule of every automatic DIAGNOSE the
-- basher owns (trigger 348, ataxiaBasher_onConcentrateLine below; the round's DIAGNOSE in attackRound, ataxiaBasher_cqDiagnose for the
-- fire elemental triggers): the full escape predicate (ataxia_escapeOwnsEq, mnemosyne/009: a DIAGNOSE
-- spends the equilibrium the escape waits for), then the queued commands a `cq all` or an ADDCLEAR of
-- their queue would delete. NOT side-effect-free; each write is an owner's own bound: the prone-shield
-- check ends a hold that is over (ataxia_proneShieldHolding, ataxia/003: that is how its deadline works,
-- with its reason), ataxiaBasher_lastStandLive drops a stale shield-pass marker, and an erroring escape
-- check writes its run counters (`escapeErrSince`, `escapeErrLast`, `escapeErrSaid`; one echo when the
-- bound has passed).
--
-- A STAND IS A HOLD ONLY WHILE IT IS LIVE (2026-12-03): only lastStandEnd clears `lastStandAt`, and it
-- runs only in a basher round. After a death or with the basher off the field stays, and the callers
-- that are not basher rounds (the fire triggers, the auto-follow, 004's DIAGNOSE, which now asks
-- ataxiaBasher_queueOwnedWhy and so this reader) held for nothing.
-- ataxiaBasher_lastStandLive asks the round's own bounds without ending anything.
function ataxiaBasher_lastStandLive()
  local T = ataxiaTemp
  local at = T and tonumber(T.lastStandAt)
  if not at then return false end
  -- No test of ataxiaBasher.enabled: the bash key (keys/.../001_Bash.lua) runs the round with the autobasher
  -- off, and its stand must keep the hold. The age alone bounds a stand that no round ended (a death).
  local cap = LAST_STAND_MAX
  -- A stand in a shield-safe room has its own cap (lastStandHolding takes it from the flag or from
  -- ataxiaBasher_standSafeHold: an ordinary stand in a room where every denizen is shield-safe). The
  -- reader only reads (its one write drops a stale shieldPassRoom marker, which the round does too).
  local safeStand = T.lastStandSafe
  if not safeStand and ataxiaBasher_standSafeHold then
    local okS, s = pcall(ataxiaBasher_standSafeHold)
    safeStand = okS and s == true
  end
  if safeStand then
    cap = tonumber(ataxiaBasher_SHIELD_SAFE and ataxiaBasher_SHIELD_SAFE.STAND_MAX) or LAST_STAND_MAX
  end
  local age = lastStandNow() - at
  return age >= 0 and age < cap
end

ataxiaBasher_ESCAPE_ERROR_HOLD = 30  -- seconds an erroring escape check holds, then the sender goes
ataxiaBasher_ESCAPE_ERROR_GAP = 30   -- seconds between two errors that still count as one run of errors
ataxiaBasher_SHIELD_QUEUED_HOLD = 4  -- seconds a standing queued shield holds (it waits for equilibrium)
function ataxiaBasher_queueOwnedWhy()
  ataxiaTemp = ataxiaTemp or {}
  local T = ataxiaTemp
  local nowT = (getEpoch and getEpoch()) or os.time()
  local standLive = ataxiaBasher_lastStandLive()
  if ataxia_escapeOwnsEq then
    local okE, owns, ownWhy, kind = pcall(ataxia_escapeOwnsEq)
    if not okE then
      -- An error is no answer: hold, and say why (a silent fail-open sent the `cq all`). BOUNDED
      -- (2026-12-04): an escape in flight lasts seconds, but a code fault errors on every call, and
      -- the hold had no end. After ataxiaBasher_ESCAPE_ERROR_HOLD s of errors in a row, one echo,
      -- and the senders go again until the check answers.
      -- In a row: an old first error with a long gap after it is a new run (one error at t=0 and the next
      -- at t=100, in a real escape, failed open at once). The gap is as long as the bound: with a shorter
      -- one, a fault that errors on every call and calls 6 s apart started a new run each time, and the
      -- hold had no end again (second review, 2026-12-04). Once the bound has passed (said), the run
      -- stays over until the check answers.
      if not T.escapeErrSaid and (not T.escapeErrLast or nowT - T.escapeErrLast > ataxiaBasher_ESCAPE_ERROR_GAP) then
        T.escapeErrSince, T.escapeErrSaid = nowT, nil
      end
      T.escapeErrLast = nowT
      if nowT - T.escapeErrSince < ataxiaBasher_ESCAPE_ERROR_HOLD then
        return "the escape check failed: " .. tostring(owns)
      end
      if not T.escapeErrSaid then
        T.escapeErrSaid = true
        ataxiaEcho("The escape check fails for " .. ataxiaBasher_ESCAPE_ERROR_HOLD
          .. " s (" .. tostring(owns) .. "): DIAGNOSE and cq all are no longer held by it.")
      end
      owns = nil
    else
      T.escapeErrSince, T.escapeErrSaid, T.escapeErrLast = nil, nil, nil
    end
    -- A "stand" answer from a stand that is not live is the stale field, not a queued shield.
    if owns and not (kind == "stand" and not standLive) then
      return "the escape owns the equilibrium: " .. tostring(ownWhy)
    end
  end
  -- PRONE: a freestand `stand` and `touch shield` wait in the queue (ataxia/003, the SLC auto-shield or
  -- the spike guard). A `cq all` deletes both, and the rounds then wait up to the hold's 9 s with no shield.
  if ataxia_proneShieldHolding and ataxia_proneShieldHolding() then
    return "a stand and a shield wait in the queue (prone-shield hold)"
  end
  local shielded = ataxia.defences and ataxia.defences.shield
  if standLive and not shielded then
    return "a last stand's shield is queued" -- the same as the predicate's "stand", without the swarm
  end
  local qAt = tonumber(T.shieldQueuedAt)
  if qAt and not shielded and nowT - qAt >= 0 and nowT - qAt < ataxiaBasher_SHIELD_QUEUED_HOLD then
    return "a shield is queued"
  end
  if T.swarmHold then return "a pull chain is queued"
  elseif T.phialHold then return "the phial tree and shield are queued"
  elseif T.dissectHold then return "a dissect is queued"
  elseif T.magiKiteHold then return "the Magi kite's step is queued"
  elseif T.bardComposeHold then return "a compose is in flight"
  end
  -- The Magi kite's cast phase (review 2026-12-04): its one cast waits in the queue for the equilibrium,
  -- and a `cq all` (a DIAGNOSE from the scald trigger, unknown_checks/005) deletes it.
  local K = ataxia and ataxia.mnemosyne and ataxia.mnemosyne.magiKite
  if K and K.castReady then
    local okK, ready = pcall(K.castReady)
    if okK and ready then return "the Magi kite's one cast is due in the fight room" end
  end
  return nil
end

-- THE BASHING DIAGNOSE AT TWO OR MORE HIDDEN AFFLICTIONS (2026-12-04): the round's (attackRound) and 004's
-- (confirmedUnknownAff). Facts, from the Magi's decision logs and death records of 2026-12-03:
--   * 294 round DIAGNOSE picks that day, a median 3.46 s apart; only 17 (6%) were followed by a class cure
--     within 6 s. 190 picks came with equilibrium down and 19 prone, and 284 had a round with
--     `queue addclearfull` within 3 s (median 0.54 s). That round deleted the queued DIAGNOSE before it could
--     run (a `freestand` entry waits for balance, equilibrium and standing, kb/mechanics/balance-and-queueing.md),
--     so no answer came, `ataxia.afflictions.unknown` was never reset (only afflictionList, 004, resets it:
--     the game answers a DIAGNOSE with a full Char.Afflictions.List), and the round asked again after 3 s.
--     Of 205 picks within 15 s of the one before, the hidden count rose in 110, stayed in 76, fell in 19.
--     In the death records of that day, 22 of 37 picks had no "You are:" answer within 3.5 s.
--   * Server-side curing cures a hidden affliction without naming it to us, so the count only goes up
--     until an answer comes.
-- So: (1) ask only when the answer can change a decision (ataxiaBasher_diagnoseWorth); (2) at most one
-- DIAGNOSE per ataxiaBasher_DIAG_GAP s; (3) after a send, the round HOLDS (ataxiaBasher_diagnoseWaiting) until
-- the answer or ataxiaBasher_DIAG_WAIT_MAX s, so its own `queue addclearfull` cannot delete the DIAGNOSE (the
-- dispatcher-hold rule, .claude/AGENTS.md "Anything queued that is NOT an attack must hold the dispatcher").
-- The gap: one DIAGNOSE costs 0.70 to 0.85 s of equilibrium (OURS), a Magi cast 2.1 to 2.8 s (OURS, the same
-- records). At one per 8 s it takes at most about a tenth of our equilibrium, not the quarter it took at
-- 3.46 s; 8 s is also the swarm recovery's own re-ask (mnemosyne/009 S.RECOVER_DIAG). The wait: a queued
-- DIAGNOSE runs when equilibrium is back (at most 2.8 s, OURS) and the answer came 0.14 to 0.71 s after the
-- run in those records; 4 s covers both.
ataxiaBasher_DIAG_GAP = 8
ataxiaBasher_DIAG_WAIT_MAX = 4

local function diagNow() return (getEpoch and getEpoch()) or os.time() end
local function diagAff(k)
  local a = ataxia and ataxia.afflictions
  local v = a and a[k]
  if v == nil or v == false then return false end
  if type(v) == "number" then return v > 0 end
  return true
end

-- The decision that a DIAGNOSE answer can change, or nil and why none can. `hidden` is the hidden count.
-- Two decisions read afflictions that a hidden venom can be:
--   1. THE CLASS CURE (can(x)/003 ataxia_loadCureCommand, bashing only, v4.7.484): it fires at
--      ataxia_loadCureMin() afflictions a random cure can take, counted from the KNOWN ones. A DIAGNOSE helps
--      only when the cure can be used now, the known count is under the line, and known + hidden reaches it.
--   2. THE LOCK (can(x)/003 ataxia_lockStage / ataxia_lockComponents): asthma, slickness and anorexia are
--      venoms. With one or two known, one hidden venom can raise the stage: stage 1 (PRE-LOCK 2/3) starts the
--      lock retreat (mnemosyne/009 S._maybeLockRetreat) and the pre-lock cure order (ataxia_preLockEscalate),
--      stage 2 the lock break. With none known, two hidden would both have to be lock venoms.
-- Not here, and why: the recovery's wait (009 S._blockingAffs reads the hidden count) runs only while the
-- swarm recovers, and S._diagnose asks for itself then; the escapes (009 S._legsOut, S._bound, S._armsOut)
-- read limb breaks, webs and binds, which come with their own lines, or the game's refusal line.
function ataxiaBasher_diagnoseWorth(hidden)
  hidden = tonumber(hidden) or tonumber(ataxia and ataxia.afflictions and ataxia.afflictions.unknown) or 0
  local cureWhy
  local min = (ataxia_loadCureMin and ataxia_loadCureMin()) or 3
  local known = (ataxia_randomCurableCount and ataxia_randomCurableCount()) or 0
  local okA, can = false, false
  if ataxia_canActive then okA, can = pcall(ataxia_canActive) end
  if not (okA and can) then
    cureWhy = "no class cure can be used now"
  elseif known >= min then
    cureWhy = string.format("the class cure is due on %d known afflictions already", known)
  elseif known + hidden < min then
    cureWhy = string.format("%d known + %d hidden stay under the class cure's %d", known, hidden, min)
  else
    return string.format("the class cure: %d known + %d hidden can reach %d", known, hidden, min)
  end
  local comps = 0
  if ataxia_lockComponents then
    local okL, c = pcall(ataxia_lockComponents)
    if okL and type(c) == "table" then comps = #c end
  end
  if comps >= 1 and comps <= 2 then
    return string.format("the lock: %d of asthma, slickness and anorexia known, and a hidden venom can be the next", comps)
  end
  local lockWhy = comps == 0 and "no lock affliction known" or "all three lock afflictions are known"
  return nil, cureWhy .. "; " .. lockWhy
end

-- Why a bashing DIAGNOSE may go now (the decision it serves), or nil and why not (nil, nil below two hidden:
-- nothing is wanted). `queueType` is the queue it goes into: a `freestand` one waits while we are prone, and
-- the round that would stand us is held behind it.
function ataxiaBasher_diagnoseAsk(queueType)
  local hidden = tonumber(ataxia and ataxia.afflictions and ataxia.afflictions.unknown) or 0
  if hidden < 2 then return nil, nil end
  ataxiaTemp = ataxiaTemp or {}
  local held = ataxiaBasher_queueOwnedWhy()
  if held then return nil, string.format("%d hidden afflictions, but %s", hidden, held) end
  local nowT = diagNow()
  local at = tonumber(ataxiaTemp.diagAskedAt)
  if at and nowT - at >= 0 and nowT - at < ataxiaBasher_DIAG_GAP then
    return nil, string.format("%d hidden afflictions, but a DIAGNOSE went out %.1f s ago (one per %d s)",
      hidden, nowT - at, ataxiaBasher_DIAG_GAP)
  end
  local worth, whyNot = ataxiaBasher_diagnoseWorth(hidden)
  if not worth then
    return nil, string.format("%d hidden afflictions, but no answer can change a decision: %s", hidden, tostring(whyNot))
  end
  if queueType == "freestand" and diagAff("prone") then
    return nil, string.format("%d hidden afflictions, but prone: a freestand DIAGNOSE waits until we stand (the round stands us first)", hidden)
  end
  return worth
end

-- A bashing DIAGNOSE went into the queue: stamp the gap and hold the round for its answer. `queueType` is
-- the queue it went into: "freestand" from the round; nil is 004 confirmedUnknownAff's `queue add free
-- diagnose`, so nil means "free". The queue decides which ADDCLEAR deletes it (ataxiaBasher_diagnoseNoteSent).
function ataxiaBasher_diagnoseSent(queueType)
  ataxiaTemp = ataxiaTemp or {}
  local nowT = diagNow()
  ataxiaTemp.diagAskedAt = nowT
  ataxiaTemp.diagWaitUntil = nowT + ataxiaBasher_DIAG_WAIT_MAX
  ataxiaTemp.diagQueue = queueType or "free"
end

-- The answer came (004 afflictionList: the game's full Char.Afflictions.List): the round goes on.
function ataxiaBasher_diagnoseAnswered()
  if ataxiaTemp then ataxiaTemp.diagWaitUntil, ataxiaTemp.diagQueue = nil, nil end
end

-- THE WAIT ENDS WHEN ITS DIAGNOSE IS DELETED (2026-12-04 review). A queued DIAGNOSE that a later line
-- deletes never answers, and the rounds waited the whole ataxiaBasher_DIAG_WAIT_MAX for nothing. A line
-- deletes it when it is `cq all` / `clearqueue all`, a `queue addclearfull`, or a `queue addclear <q>` of
-- the DIAGNOSE's own queue (ADDCLEAR empties only its own queue, kb/mechanics/balance-and-queueing.md;
-- `queue addclear eq ...` leaves a `free` or `freestand` DIAGNOSE alone). Pure.
function ataxiaBasher_diagnoseLineDeletes(line, q)
  if type(line) ~= "string" then return false end
  local low = line:lower()
  if low:find("^%s*cq%s+all") or low:find("^%s*clearqueue%s+all") then return true end
  local full = low:match("^%s*queue%s+addclearfull(.?)")
  if full and (full == "" or full:find("%s")) then return true end
  local aq = low:match("^%s*queue%s+addclear%s+(%a+)")
  return aq ~= nil and aq == (q or "free")
end

-- Ends the wait, with one record (who deleted it, or why it is over). True when a wait was on.
function ataxiaBasher_diagnoseEnd(why)
  local T = ataxiaTemp
  if not (T and T.diagWaitUntil) then return false end
  T.diagWaitUntil, T.diagQueue = nil, nil
  whyDecide("diagnose", "hold", "the DIAGNOSE wait ends: %s -- the rounds go on", tostring(why))
  return true
end

-- Every sender of a line that can delete a queued DIAGNOSE calls this after its send (basher/001 and
-- mnemosyne/009: the round, the shield, the mindseye, the rescues, the flee, the swarm's moves, its
-- reset and its escapes). The senders in other files that do not, and the bound that covers them, are
-- in .claude/projects/basher/README.md, "The bashing DIAGNOSE". True when it ended the wait.
function ataxiaBasher_diagnoseNoteSent(line, who)
  local T = ataxiaTemp
  if not (T and T.diagWaitUntil) then return false end
  if not ataxiaBasher_diagnoseLineDeletes(line, T.diagQueue) then return false end
  return ataxiaBasher_diagnoseEnd(string.format("%s deleted the queued DIAGNOSE (%s)", tostring(who or "a send"), line))
end

-- Why the round waits for a queued DIAGNOSE, or nil. At the bound the wait ends with one record.
function ataxiaBasher_diagnoseWaiting()
  local T = ataxiaTemp
  local u = tonumber(T and T.diagWaitUntil)
  if not u then return nil end
  local nowT = diagNow()
  if nowT < u and nowT >= u - ataxiaBasher_DIAG_WAIT_MAX then
    -- The reason is true on both paths (2026-12-07 review, CM3). The bash alias (ataxia/003) deletes nothing with
    -- its `queue add`, but whether a `free` entry runs before the `freestand` DIAGNOSE is owed game line 4.
    local alias = ataxiaBasher_bashMode and ataxiaBasher_bashMode() == "alias"
    return string.format("a queued DIAGNOSE waits for its answer (%.1f s left): %s", u - nowT,
      alias and "on the alias path whether our free entry runs before it is owed (game line 4)"
        or "a round's addclearfull would delete it")
  end
  T.diagWaitUntil, T.diagQueue = nil, nil
  whyDecide("diagnose", "hold", "no answer to the DIAGNOSE in %d s: the rounds go on", ataxiaBasher_DIAG_WAIT_MAX)
  return nil
end

-- THE WAIT HOLDS ONLY AN ORDINARY ROUND (2026-12-04 review). Asked by ataxiaBasher_assembleAttack BELOW its
-- rescues (the wand of reflection, Maran, the Magi reflection stand), which go whatever the wait says, and
-- never for a round that carries a pull's hit (mnemosyne/009 S.pullHitPending): that round is the pull's,
-- the hit and run's first hit, and its step out rides it. The pull's arm gives up after 2.5 s
-- (PULL_ARM_TIMEOUT, 009) and steps out with no hit, so a 4 s hold turned every pull started inside the
-- wait into a plain step out. Those rounds delete the DIAGNOSE, and their send ends the wait
-- (ataxiaBasher_diagnoseNoteSent). The escapes are not rounds: the swarm sends them, and a DIAGNOSE wait
-- never holds them. The reason an ordinary round waits, or nil.
function ataxiaBasher_diagnoseRoundHold()
  local SW = ataxia and ataxia.mnemosyne and ataxia.mnemosyne.swarm
  if SW and SW.pullHitPending then
    local okP, pull = pcall(SW.pullHitPending)
    if okP and pull then return nil end
  end
  return ataxiaBasher_diagnoseWaiting()
end

-- `cq all` + DIAGNOSE from a trigger (the greater fire elemental's scald and ablaze lines, unknown_checks
-- 005 and 006). They sent the `diag` alias (`cq all;diagnose`) with no look at the queue: in the tower a
-- scald deleted a queued last-stand shield or escape exactly as trigger 348 did in the Tsol'dasi death.
-- Held by ataxiaBasher_queueOwnedWhy, with a decision row and a throttled echo. Returns true when it sent,
-- else false and the reason.
local CQ_DIAGNOSE_SAY_GAP = 5 -- seconds between two echoes of the same hold
function ataxiaBasher_cqDiagnose(source)
  ataxiaTemp = ataxiaTemp or {}
  local T = ataxiaTemp
  local held = ataxiaBasher_queueOwnedWhy()
  if not held then
    send("cq all") -- two sends: a `;` chain is split by Mudlet anyway (trap sheet)
    ataxiaBasher_diagnoseNoteSent("cq all", tostring(source))
    send("diagnose")
    if ataxia_decision then ataxia_decision("diagnose", "sent", tostring(source) .. ": cq all, then DIAGNOSE") end
    return true
  end
  local why = tostring(source) .. ": no cq all and no DIAGNOSE: " .. held
  if ataxia_decision then ataxia_decision("diagnose", "hold", why) end
  local nowT = (getEpoch and getEpoch()) or os.time()
  -- Throttled on the held REASON, not the source: the scald and the ablaze line name themselves
  -- differently, and one hold is one echo per CQ_DIAGNOSE_SAY_GAP whichever line asked.
  if T.cqDiagnoseSaid ~= held or (nowT - (tonumber(T.cqDiagnoseSaidAt) or 0)) >= CQ_DIAGNOSE_SAY_GAP then
    T.cqDiagnoseSaid, T.cqDiagnoseSaidAt = held, nowT
    -- After the trigger pass: the asking line can be deleted in the same pass (trigger 348 deletes its
    -- own line, and the gag Denizen Clean-up 2 deletes the scald and ablaze lines since v4.7.608), and
    -- an echo made during the pass goes with it. Same reason as proneHoldSay (003).
    local text = "DIAGNOSE held -- " .. why .. "."
    if tempTimer then
      tempTimer(0, function() if ataxiaEcho then ataxiaEcho(text) end end)
    elseif ataxiaEcho then
      ataxiaEcho(text)
    end
  end
  return false, held
end

-- "You are already concentrating on regaining equilibrium." (trigger 348, Basher Lines). The game's
-- answer when SSC sends CONCENTRATE (the cure of disrupted) while we already are concentrating: SSC
-- believes we are disrupted. The trigger hides the line and, while bashing, sent `cq all;diagnose`
-- (since the import of 2026-01-30; the commit says no more): the DIAGNOSE corrects SSC's belief, and
-- the `cq all` lets it run first. Kept for that case (YOUR choice, 2026-11-30: the reason is not
-- written anywhere and only the live game can show that a narrower clear works).
--
-- THE TSOL'DASI DEATH (2026-11-30 11:12, kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt). Blackout
-- went, 004_Aff_gains_losses sent `curing predict disrupted` (equilibrium was down), SSC concentrated,
-- and this line came twice, 0.3 and 1.1 s after the last stand queued `touch shield` at 13%: each
-- `cq all` deleted the queued shield, and each DIAGNOSE spent 0.78 s (OURS) of the equilibrium the
-- shield waited for. Slain 1.5 s later, the shield never up.
-- Now: NOTHING while an escape, a tumble, a retreat or a last stand's shield owns the equilibrium
-- (ataxia_escapeOwnsEq, mnemosyne/009), or while a queue hold of the round guards a queued command
-- (the pull chain, the phial tree and shield, the dissect, the kite's step, a compose). Either way
-- one decision row and one echo (throttled: the line can come every half second). Returns what it
-- did: "sent" or "held", and the reason.
local CONCENTRATE_SAY_GAP = 5 -- seconds between two echoes of the same outcome
function ataxiaBasher_onConcentrateLine()
  if not (ataxiaBasher and ataxiaBasher.enabled) then return nil, "the basher is off" end
  ataxiaTemp = ataxiaTemp or {}
  local T = ataxiaTemp
  local held = ataxiaBasher_queueOwnedWhy()
  -- The equilibrium watch's own CONCENTRATE met one already running (2026-12-07, ataxia/014): SSC's belief
  -- is not wrong then, and a `cq all` would wipe the queued step or attack for nothing.
  if not held and ataxia_eqWatchSentRecently and ataxia_eqWatchSentRecently(3) then
    held = "the equilibrium watch sent that CONCENTRATE, SSC has nothing to correct"
  end
  local outcome = held and "held" or "sent"
  if not held then
    send("cq all") -- two sends: a `;` chain is split by Mudlet anyway (trap sheet)
    ataxiaBasher_diagnoseNoteSent("cq all", "the concentrate line (trigger 348)")
    send("diagnose")
  end
  local why = held and ("no cq all and no DIAGNOSE: " .. held)
    or "SSC concentrates while we already are: cq all, then DIAGNOSE corrects its belief"
  if ataxia_decision then ataxia_decision("concentrate", outcome, why) end
  local nowT = (getEpoch and getEpoch()) or os.time()
  if T.concentrateSaid ~= why or (nowT - (tonumber(T.concentrateSaidAt) or 0)) >= CONCENTRATE_SAY_GAP then
    T.concentrateSaid, T.concentrateSaidAt = why, nowT
    -- After the pass: the trigger deleted its own line (the "echo in a deleted line's pass" pitfall).
    local msg = "\n<yellow>[CONCENTRATE]<reset> " .. why .. "."
    if tempTimer then tempTimer(0, function() cecho(msg) end) else cecho(msg) end
  end
  return outcome, why
end

-- A line that names our magical shield. If it starts with the name of a denizen in the room, that
-- denizen broke it: remember the name. Our own actions ("Your movement causes...", "Your action
-- causes..."), a hit that rebounds off it, and players (not in denizensHere) are ignored.
-- Sample: "A small brown lemming rips apart your magical shield defence with its claws."
-- The name can also stand inside the line (v4.7.587), then only with a word that says it broke:
--   "Your shield breaks into shimmering shards as a scorching-hot gale blows out of an unbound firestorm elemental."
--   "Spinning violently, an errant firestorm elemental crashes into you, exploding your magical shield in a burst of"
local SHIELD_BROKE_WORDS = { "explod", "shatter", "shards", "breaks" }
function ataxiaBasher_onShieldLine(text)
  if type(text) ~= "string" or text == "" then return end
  if text:find("rebounds off", 1, true) then return end
  if text:find("^You") and not text:find("^Your shield breaks") then return end
  if type(ataxia.denizensHere) ~= "table" then return end
  local low = text:lower()
  local broke = false
  for _, w in ipairs(SHIELD_BROKE_WORDS) do broke = broke or low:find(w, 1, true) ~= nil end
  local best
  for _, name in pairs(ataxia.denizensHere) do
    if type(name) == "string" and name ~= "" then
      local n = name:lower()
      local named = low:sub(1, #n) == n or (broke and low:find(n, 1, true) ~= nil)
      if named and (not best or #n > #best) then best = n end
    end
  end
  if not best then return end
  -- v4.7.519: the shield record too, so the denizen is never shield-safe (defined below).
  if ataxiaBasher_noteShieldBroke then ataxiaBasher_noteShieldBroke(best, "a shield-break line") end
  ataxiaBasher.shieldBreakers = ataxiaBasher.shieldBreakers or {}
  local first = ataxiaBasher.shieldBreakers[best] == nil
  ataxiaBasher.shieldBreakers[best] = os.time()
  if first then
    ataxiaEcho("Learned: " .. best .. " breaks shields -- no last stand against it ('bash laststand forget "
      .. best .. "' to undo).")
  end
end

-- ============================================================================
-- HITS THROUGH THE SHIELD END THE STAND (2026-11-20, manifested nightmare)
-- ============================================================================
-- The shield rose and the nightmare kept landing: psychic 3413, cutting 1001, cold 2925/2755/2805,
-- psychic 1659 (the kill), each with its `Health lost:` line and no shield-break line at all, so
-- `ataxiaBasher_onShieldLine` learned nothing and the shield read "up" to the end. The stand then
-- held every attack waiting for 70% that ~1,390 HP/s in against ~920 healed could never give, with
-- the nightmare at 37%. A `Health lost` of a blockable type while the shield is up means the
-- shield is not stopping this denizen: after SHIELD_PASS_HITS of them the stand ends (with the
-- cooldown) and the ROOM is remembered, so no new stand and no other `touch shield` is spent here.
-- `unblockable` (our own retching, Health lost: 2086) and `raw` (bleeding) never count: a shield
-- does not stop those from anyone. A hit within SHIELD_SETTLE of first seeing the shield up does
-- not count either: it can be the same packet as the shield line, landed before it rose.
local SHIELD_PASS_HITS = 2
local SHIELD_SETTLE = 0.5
local SHIELD_NEVER_STOPS = { unblockable = true, raw = true }
local SHIELD_BLOCK_WINDOW = 10 -- seconds a blocked attack keeps the shield "useful here" (v4.7.514)

local function roomNum()
  local info = gmcp and gmcp.Room and gmcp.Room.Info
  return info and info.num
end

-- Is this the room where hits passed our shield? Session memory (ataxiaTemp), forgotten when we
-- are in another room or the basher is off -- the read clears it, so a stale entry cannot linger.
-- 2026-12-11: also TRUE (second value: its name) while a denizen whose hits pass the shield by name
-- is here (ataxiaBasher_shieldPasserHere), so every reader -- the last stand, ataxiaBasher_canShield
-- (the danger level's shield), the shield-safe stand and the swarm's bound -- agrees from the start.
function ataxiaBasher_shieldPassHere()
  ataxiaTemp = ataxiaTemp or {}
  local room = ataxiaTemp.shieldPassRoom
  if room ~= nil then
    if not (ataxiaBasher and ataxiaBasher.enabled) or roomNum() ~= room then
      ataxiaTemp.shieldPassRoom = nil
    else
      return true
    end
  end
  local passer = ataxiaBasher_shieldPasserHere()
  if passer then return true, passer end
  return false
end

-- Did our shield block a denizen's attack in this room within SHIELD_BLOCK_WINDOW (v4.7.514), and is that
-- denizen still here? Stamped only during a running stand (ataxiaBasher_onShieldBlocked). Second value: the
-- seconds since the block. THE BLOCKED DENIZEN MUST STILL BE HERE (review of v4.7.662): when it died (a kill
-- that makes a nightmare) or left, the shield blocks nothing in the room, and the stand held our attacks up to
-- 10 s against a lone nightmare. A blocker whose name was not read counts as any denizen here that is not a
-- shield-passer (ataxiaBasher_passesShield).
function ataxiaBasher_shieldBlockedHere()
  local bAt = tonumber(ataxiaTemp and ataxiaTemp.lastStandBlockedAt)
  if not bAt then return false end
  local since = lastStandNow() - bAt
  if not (since >= 0 and since < SHIELD_BLOCK_WINDOW and ataxiaTemp.lastStandBlockedRoom == roomNum()) then
    return false
  end
  local by = ataxiaTemp.lastStandBlockedBy
  local byKey = (type(by) == "string" and by ~= "" and ataxiaBasher_mobKey) and ataxiaBasher_mobKey(by) or nil
  for _, name in pairs(ataxia.denizensHere or {}) do
    if type(name) == "string" and not ataxiaBasher_passesShield(name)
      and (byKey == nil or ataxiaBasher_mobKey(name) == byKey) then
      return true, since
    end
  end
  return false
end

-- Called by trigger "Health Lost By Type" for every `Health lost: N (type).` line. Returns a reason
-- string for every outcome (no silent gates); "ended" when it ended the stand.
function ataxiaBasher_lastStandHit(amount, dtype)
  ataxiaTemp = ataxiaTemp or {}
  if not tonumber(ataxiaTemp.lastStandAt) then return "no last stand" end
  if not (ataxia.defences and ataxia.defences.shield) then return "our shield is not up" end
  local kind = tostring(dtype or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if SHIELD_NEVER_STOPS[kind] then return "a shield never stops " .. kind .. " damage" end
  local nowT = lastStandNow()
  local upAt = tonumber(ataxiaTemp.lastStandUpAt)
  if not upAt then
    ataxiaTemp.lastStandUpAt = nowT
    return "the shield was only now seen up"
  end
  if (nowT - upAt) < SHIELD_SETTLE then return "inside the settle window of the shield" end
  ataxiaTemp.lastStandPassHits = (ataxiaTemp.lastStandPassHits or 0) + 1
  -- v4.7.519: a stand that REPLACED a retreat (a shield-safe room) ends on the first hit through
  -- the shield when the ladder can still leave; the room is barred like any shield-pass room.
  if ataxiaTemp.lastStandSafe then
    ataxiaTemp.lastStandSafe = nil
    if not ataxiaBasher_isNoFleeArea() or lastStandRetreatOpen() then
      ataxiaTemp.shieldPassRoom = roomNum()
      lastStandEnd("a " .. kind .. " hit passed the shield in a shield-safe room -- back to the escape ladder", true)
      return "ended"
    end
  end
  if ataxiaTemp.lastStandPassHits < SHIELD_PASS_HITS then
    return "hit " .. ataxiaTemp.lastStandPassHits .. " of " .. SHIELD_PASS_HITS .. " through the shield"
  end
  -- THE SHIELD IS PER MOB (v4.7.514). The oryx death (2026-11-24): an ochre-necked oryx's charge
  -- passed the shield (1020 + 1207 physical cutting), while the diamond-back rattlesnake in the same
  -- room "hurls itself against your shield in a futile attempt to harm you." Two pass hits ended
  -- the stand, our next attack dropped the shield, and the rattlesnake's trips then landed 1586,
  -- 1254 and 1406. A shield that blocked an attack in this room within SHIELD_BLOCK_WINDOW is still
  -- doing work, so pass hits do not end the stand (the cap, the release health and a broken shield
  -- still do). Stamped by ataxiaBasher_onShieldBlocked (trigger "Shield Blocked By Denizen").
  -- v4.7.662 review: one reader, which also needs the blocked denizen still in the room.
  local blocked, bSince = ataxiaBasher_shieldBlockedHere()
  if blocked then
    local why = kind .. " hits pass the shield, but it blocked "
      .. tostring(ataxiaTemp.lastStandBlockedBy or "a denizen") .. " here "
      .. string.format("%.1f", bSince) .. "s ago -- the stand holds"
    if not ataxiaTemp.lastStandBlockSaid then
      ataxiaTemp.lastStandBlockSaid = true
      ataxiaEcho("LAST STAND holds: " .. why .. ".")
    end
    return why
  end
  ataxiaTemp.shieldPassRoom = roomNum()
  lastStandEnd(kind .. " hits pass the shield; no shield in this room", true)
  return "ended"
end

-- Leaving the room forgets it at once (the read above is the backstop). Killed on reload.
if ataxiaTemp and ataxiaTemp.shieldPassRoomHandler and killAnonymousEventHandler then
  pcall(killAnonymousEventHandler, ataxiaTemp.shieldPassRoomHandler)
end
if registerAnonymousEventHandler then
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.shieldPassRoomHandler = registerAnonymousEventHandler("gmcp.Room.Info", function()
    if ataxiaTemp.shieldPassRoom ~= nil and roomNum() ~= ataxiaTemp.shieldPassRoom then
      ataxiaTemp.shieldPassRoom = nil
    end
  end)
end

-- A DENIZEN'S ATTACK THAT OUR SHIELD STOPPED (v4.7.514). Called by trigger "Shield Blocked By
-- Denizen" on "<denizen> hurls itself against your shield in a futile attempt to harm you." (the
-- line follows `touch shield` in kb/raw/logs/2026-08-19_leviticus_blademaster-vs-sentinel_loss_Sentinel.txt).
-- Since v4.7.519 every such line is learned into the saved shield record first (the line itself
-- proves the shield up and this denizen stopped), stand or not. Only a running last stand with the
-- shield up stamps the room for ataxiaBasher_lastStandHit. Returns a reason for every outcome.
function ataxiaBasher_onShieldBlocked(who)
  ataxiaTemp = ataxiaTemp or {}
  local learned = ataxiaBasher_noteShieldBlock(who)
  ataxiaTemp.shieldUpSeenAt = ataxiaTemp.shieldUpSeenAt or lastStandNow()
  if not tonumber(ataxiaTemp.lastStandAt) then return "no last stand (" .. learned .. ")" end
  if not (ataxia.defences and ataxia.defences.shield) then return "our shield is not up (" .. learned .. ")" end
  ataxiaTemp.lastStandBlockedAt = lastStandNow()
  ataxiaTemp.lastStandBlockedRoom = roomNum()
  ataxiaTemp.lastStandBlockedBy = (type(who) == "string" and who ~= "") and who:lower() or nil
  return "blocked"
end

-- ============================================================================
-- SHIELD-SAFE DENIZENS (v4.7.519)
-- ============================================================================
-- The maintainer (2026-11-24): "there are some mobs who cannot break shields... this has to be
-- tracked so we know when to touch shield instead of running". The log
-- (kb/raw/live/mnemosyne-shield-safe-mobs_2026-11-24.txt): a savage boar and a fearsome lion hurled
-- themselves against our shield for 6 s and did nothing; the stand let go at 72% and our attack
-- dropped the shield.
--
-- THE RECORD, saved with ataxiaBasher: ataxiaBasher.shieldRecord[key] = { blocked = n, broke = n }.
-- `key` is ataxiaBasher_mobKey(name): lower case, trimmed, one leading "a ", "an " or "the " cut,
-- so the trigger's "A savage boar" and the room list's "a savage boar" are one key. A missing table
-- or entry reads as zero, so the new key needs no migration.
--   blocked  +1 per "<denizen> hurls itself against your shield" (trigger 030, ataxiaBasher_onShieldBlocked)
--   broke    +1 per shield-break line naming it (trigger 029, ataxiaBasher_onShieldLine), or per
--            blockable `Health lost:` with our shield up that can be laid on it (ataxiaBasher_shieldHit)
-- SHIELD-SAFE: blocked >= MIN_BLOCKED and broke <= MAX_BROKE, and not on the old shieldBreakers list.
ataxiaBasher_SHIELD_SAFE = {
  MIN_BLOCKED = 2,  -- blocked attacks before a denizen is trusted
  MAX_BROKE = 0,    -- one proven hit through the shield and it is never safe
  STAND_MAX = 120,  -- seconds a stand in a shield-safe room may hold (LAST_STAND_MAX is 30)
  RECOVER_PCT = 85, -- the release health when the swarm is not loaded (its returnAt otherwise)
  LOOK_BACK = 4,    -- buffer lines read back from a `Health lost:` line to find its attack line
}
local SHIELD_SAFE = ataxiaBasher_SHIELD_SAFE

function ataxiaBasher_mobKey(name)
  if type(name) ~= "string" then return nil end
  local k = name:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%.$", "")
  k = k:gsub("^an? ", "", 1):gsub("^the ", "", 1)
  if k == "" then return nil end
  return k
end

local function shieldRec(key)
  if type(ataxiaBasher.shieldRecord) ~= "table" then ataxiaBasher.shieldRecord = {} end
  local r = ataxiaBasher.shieldRecord[key]
  if type(r) ~= "table" then r = {}; ataxiaBasher.shieldRecord[key] = r end
  r.blocked, r.broke = tonumber(r.blocked) or 0, tonumber(r.broke) or 0
  return r
end

-- Is this denizen shield-safe? true and a note, or false and the reason.
function ataxiaBasher_shieldSafe(name)
  local key = ataxiaBasher_mobKey(name)
  if not key then return false, "a denizen with no name" end
  if ataxiaBasher_breaksShields(name) then return false, key .. " breaks shields" end
  for b in pairs(type(ataxiaBasher.shieldBreakers) == "table" and ataxiaBasher.shieldBreakers or {}) do
    if ataxiaBasher_mobKey(b) == key then return false, key .. " broke the shield before" end
  end
  local r = type(ataxiaBasher.shieldRecord) == "table" and ataxiaBasher.shieldRecord[key]
  local blocked = (type(r) == "table" and tonumber(r.blocked)) or 0
  local broke = (type(r) == "table" and tonumber(r.broke)) or 0
  if broke > SHIELD_SAFE.MAX_BROKE then return false, key .. " hurt us through the shield (" .. broke .. "x)" end
  if blocked < SHIELD_SAFE.MIN_BLOCKED then
    return false, key .. " is not known shield-safe (" .. blocked .. " of " .. SHIELD_SAFE.MIN_BLOCKED .. " blocks seen)"
  end
  return true, key
end

local function isOwn(name)
  local ok, r = pcall(ataxiaBasher_isOwnDenizen, name)
  return ok and r == true
end

-- The hostile denizens here, one entry per key: { key = , tail = last word }.
local function denizenKeysHere()
  local out, seen = {}, {}
  local dz = ataxia and ataxia.denizensHere
  if type(dz) ~= "table" then return out end
  for _, name in pairs(dz) do
    local key = type(name) == "string" and not isOwn(name) and ataxiaBasher_mobKey(name)
    if key and not seen[key] then
      seen[key] = true
      out[#out + 1] = { key = key, tail = key:match("(%a+)$") }
    end
  end
  table.sort(out, function(a, b) return a.key < b.key end)
  return out
end

-- Is EVERY hostile denizen here shield-safe? true and their names, or false and the reason.
function ataxiaBasher_shieldSafeRoom()
  local here = denizenKeysHere()
  if #here == 0 then return false, "no denizen here" end
  if ataxiaBasher_shieldPassHere() then return false, "hits passed the shield in this room" end
  local names = {}
  for _, d in ipairs(here) do
    local ok, why = ataxiaBasher_shieldSafe(d.key)
    if not ok then return false, why end
    names[#names + 1] = d.key
  end
  return true, table.concat(names, ", ")
end

-- Does the running stand hold to the recovery gate? Not after a hit passed the shield in it.
function ataxiaBasher_standSafeHold()
  if (tonumber(ataxiaTemp and ataxiaTemp.lastStandPassHits) or 0) > 0 then
    return false, "a hit passed the shield in this stand"
  end
  return ataxiaBasher_shieldSafeRoom()
end

-- The recovery gate of a shield-safe stand: the swarm's bleed-free fit gate (S._fitToEscape: returnAt,
-- 85, and cured) when the swarm is loaded, else RECOVER_PCT. Returns ready, and the gate in words.
-- Not S._mayReturn (2026-12-11): a stand is mid-fight, and that gate runs the bleed hold's stall watch.
function ataxiaBasher_shieldSafeRecovered()
  local S = ataxia.mnemosyne and ataxia.mnemosyne.swarm
  if S and S._fitToEscape and S._cfg then
    local okC, cfg = pcall(S._cfg)
    local pct = tonumber(okC and type(cfg) == "table" and cfg.returnAt) or 85
    local ok, r = pcall(S._fitToEscape)
    if ok then return r == true, pct .. "% and cured" end
  end
  local pct = tonumber(SHIELD_SAFE.RECOVER_PCT) or 85
  return (ataxiaBasher_safeHpp() or 0) >= pct, pct .. "%"
end

function ataxiaBasher_noteShieldBlock(who)
  local key = ataxiaBasher_mobKey(who)
  if not key then return "no denizen name" end
  local was = ataxiaBasher_shieldSafe(key)
  local r = shieldRec(key)
  r.blocked = r.blocked + 1
  if not was and ataxiaBasher_shieldSafe(key) then
    ataxiaEcho("Learned: " .. key .. " cannot break the shield (" .. r.blocked
      .. " blocked, none through) -- a room of such denizens gets the shield instead of a retreat.")
  end
  return key .. " blocked " .. r.blocked .. "x"
end

function ataxiaBasher_noteShieldBroke(who, how)
  local key = ataxiaBasher_mobKey(who)
  if not key then return "no denizen name" end
  local r = shieldRec(key)
  r.broke = r.broke + 1
  if r.broke == 1 then
    ataxiaEcho("Learned: " .. key .. " hurts us through the shield (" .. tostring(how or "?")
      .. ") -- never shield-safe ('bash laststand forget " .. key .. "' to undo).")
  end
  return key .. " broke " .. r.broke .. "x"
end

-- When was our shield first seen up? Stamped on each danger check and by the block line; cleared
-- when it reads down. A hit inside SHIELD_SETTLE of that stamp can share the packet of the shield.
function ataxiaBasher_noteShieldState()
  ataxiaTemp = ataxiaTemp or {}
  if ataxia.defences and ataxia.defences.shield then
    ataxiaTemp.shieldUpSeenAt = ataxiaTemp.shieldUpSeenAt or lastStandNow()
  else
    ataxiaTemp.shieldUpSeenAt = nil
  end
end

-- The nearest line above the current one that is not a `Health lost:` line (one attack can print
-- two of them) and not blank: the attack line. nil when the buffer cannot be read.
local function attackLineBefore()
  if not (getLines and getLineNumber) then return nil end
  local okN, n = pcall(getLineNumber)
  n = okN and tonumber(n)
  if not n then return nil end
  local from = math.max(0, n - (tonumber(SHIELD_SAFE.LOOK_BACK) or 4))
  local ok, lines = pcall(getLines, from, n)
  if not ok or type(lines) ~= "table" then return nil end
  for i = #lines, 1, -1 do
    local t = lines[i]
    if type(t) == "string" and t:find("%S") and not t:find("^%s*Health lost:") then return t end
  end
  return nil
end

ataxiaBasher_attackLineBefore = attackLineBefore -- the wade log reads it too (mnemosyne/020)

local function namesIn(text, d)
  if text:find(d.key, 1, true) then return true end
  local tail = d.tail
  if not tail or #tail < 4 then return false end
  return text:find("%f[%a]" .. tail .. "%f[%A]") ~= nil
end

-- Who landed this hit? The attack line before it names exactly one denizen of the room (its whole
-- name, or the last word of it: "The nightmare convulses..."), or the room holds one denizen.
-- Anything else lays it on no one, and says so: blaming every denizen in the room would mark a
-- denizen the shield stopped (the oryx death: the rattlesnake was blocked while the oryx passed).
function ataxiaBasher_shieldHitWho(prev)
  local here = denizenKeysHere()
  if #here == 0 then return nil, "no denizen in the room" end
  local text = prev
  if text == nil then text = attackLineBefore() end
  if type(text) == "string" and text ~= "" then
    local low, found = text:lower(), {}
    for _, d in ipairs(here) do
      if namesIn(low, d) then found[#found + 1] = d.key end
    end
    if #found == 1 then return found[1], "its line came before the hit" end
    if #found > 1 then return nil, "the line before the hit names " .. #found .. " denizens" end
  end
  if #here == 1 then return here[1].key, "the only denizen in the room" end
  return nil, #here .. " denizens here and the line before the hit names none of them"
end

-- Called by trigger "Health Lost By Type" for every `Health lost: N (type).` line, stand or not.
-- A blockable hit with our shield up and settled is a hit THROUGH the shield: lay it on a denizen
-- (ataxiaBasher_shieldHitWho) as `broke`. Returns a reason for every outcome. `prev` is for tests.
function ataxiaBasher_shieldHit(amount, dtype, prev)
  ataxiaTemp = ataxiaTemp or {}
  if not (ataxiaBasher and ataxiaBasher.enabled) then return "the basher is off" end
  if not (ataxia.defences and ataxia.defences.shield) then
    ataxiaTemp.shieldUpSeenAt = nil
    return "our shield is not up"
  end
  if (tonumber(amount) or 0) <= 0 then return "no damage" end
  local kind = tostring(dtype or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if SHIELD_NEVER_STOPS[kind] then return "a shield never stops " .. kind .. " damage" end
  local nowT = lastStandNow()
  local upAt = tonumber(ataxiaTemp.shieldUpSeenAt)
  if not upAt or nowT < upAt then
    ataxiaTemp.shieldUpSeenAt = nowT
    return "the shield was only now seen up"
  end
  if (nowT - upAt) < SHIELD_SETTLE then return "inside the settle window of the shield" end
  local who, how = ataxiaBasher_shieldHitWho(prev)
  if not who then return "a hit through the shield laid on no one: " .. how end
  return ataxiaBasher_noteShieldBroke(who, kind .. " hit through the shield, " .. how)
end

-- THE SHIELD INSTEAD OF THE RETREAT. Start a last stand that REPLACES a retreat: every denizen
-- here is shield-safe and the shield can go up. Called by the escape ladder (mnemosyne/009,
-- S.onVitals) and by ataxiaBasher_safeStand (the basher's danger check). Sends `cq all` (not in
-- lava) and `touch shield` itself, because the ladder's caller builds no round. Returns true and
-- what it did, or false and why not; the caller's retreat runs unchanged on false.
function ataxiaBasher_safeStandBegin(hpp, cause)
  ataxiaTemp = ataxiaTemp or {}
  if tonumber(ataxiaTemp.lastStandAt) then
    if ataxiaTemp.lastStandSafe or ataxiaBasher_standSafeHold() then
      -- v4.7.521: a stand whose shield is not up, while we lie on a bad leg, can never raise it.
      -- End it, so this caller (the swarm's ladder) tumbles out instead of trusting it.
      local legs = not (ataxia.defences and ataxia.defences.shield) and ataxiaBasher_proneNoShield()
      if legs then
        lastStandEnd(legs .. " -- back to the escape ladder")
        return false, legs
      end
      return true, "the last stand in this shield-safe room holds"
    end
    return false, "an ordinary last stand is on"
  end
  if not (ataxiaBasher and ataxiaBasher.enabled) then return false, "the basher is off" end
  if ataxiaBasher.lastStand == false then return false, "the last stand is off (bash laststand on)" end
  if ataxiaBasher_bravado() then return false, "Bravado: a shield does nothing" end
  if ataxiaBasher_tattoosDead() then return false, "Rimewrought: the tattoos do nothing" end
  if ataxiaBasher_recklessRage() then return false, "Reckless Rage: a shield does nothing" end
  local legs = ataxiaBasher_proneNoShield() -- v4.7.521
  if legs then return false, legs end
  local aff = ataxia.afflictions or {}
  if aff.paralysis or aff.aeon then return false, "paralysed or in aeon: no tattoo now" end
  local nowT = lastStandNow()
  local cool = tonumber(ataxiaTemp.lastStandCoolUntil)
  if cool and nowT < cool then return false, "a last stand gave up " .. string.format("%.1f", LAST_STAND_COOLDOWN - (cool - nowT)) .. "s ago" end
  local S = ataxia.mnemosyne and ataxia.mnemosyne.swarm
  if S and (S.state == "recovering" or (S.moveLocked and S.moveLocked())
      or (S._escapeOwns and S._escapeOwns())) then
    return false, "a retreat is already under way"
  end
  local safe, names = ataxiaBasher_shieldSafeRoom()
  if not safe then return false, names end
  ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt = nowT, nowT
  ataxiaTemp.lastStandSends, ataxiaTemp.lastStandUp = 1, nil
  ataxiaTemp.lastStandUpAt, ataxiaTemp.lastStandPassHits = nil, nil
  ataxiaTemp.lastStandBlockedAt, ataxiaTemp.lastStandBlockSaid = nil, nil
  ataxiaTemp.lastStandSafe, ataxiaTemp.lastStandSafeSaid = true, nil
  ataxiaTemp.lastStandFlush = nil
  local _, gate = ataxiaBasher_shieldSafeRecovered()
  if not (ataxia.defences and ataxia.defences.shield) then
    ataxiaBasher_queueShield(true) -- `cq all` (not in lava), the shield, and a stand when prone
  end
  ataxiaEcho("SHIELD-SAFE ROOM: " .. tostring(cause or ("HP " .. tostring(hpp) .. "%")) .. " -- " .. names
    .. " never got through the shield; shielding instead of leaving, attacks held until " .. gate .. ".")
  whyDecide("danger", "shield-safe stand", "%s: %s never got through the shield; shield instead of a retreat, attacks held until %s",
    tostring(cause or ("HP " .. tostring(hpp) .. "%")), tostring(names), tostring(gate))
  return true, "every denizen here is shield-safe (" .. names .. ") -- shielding instead"
end

-- The basher's danger check asks this first (dangerLevel). A stand that replaced a retreat, or any
-- stand in a shield-safe room, decides the round (ataxiaBasher_lastStand). With no stand, where the
-- danger check would leave (HP at fleeThresholdPct, or the damage watchdog), a shield-safe room
-- starts one. Returns "shield", "wait" or nil (carry on with the old checks).
function ataxiaBasher_safeStand(hpp)
  ataxiaTemp = ataxiaTemp or {}
  if tonumber(ataxiaTemp.lastStandAt) then
    if ataxiaTemp.lastStandSafe or ataxiaBasher_standSafeHold() then return ataxiaBasher_lastStand(hpp) end
    return nil
  end
  local fleePct = tonumber(ataxiaBasher.fleeThresholdPct) or 25
  local spiking = ataxiaBasher_isDamageRateExtreme and ataxiaBasher_isDamageRateExtreme()
  if not ((tonumber(hpp) or 100) <= fleePct or spiking) then return nil end
  local ok = ataxiaBasher_safeStandBegin(hpp, (spiking and "incoming damage" or ("HP " .. tostring(hpp) .. "%")))
  if ok then return "wait" end -- the shield is sent; build no round
  return nil
end

-- ============================================================================
-- THE BIGGEST SINGLE ATTACK IN THIS ROOM (v4.7.514, the oryx death 2026-11-24)
-- ============================================================================
-- One attack of an ochre-necked oryx printed two `Health lost:` lines, 1328 (physical cutting) and
-- 2879 (unblockable): 4207 into 4207 health, and we were slain. Its first charge, 16 s earlier, was
-- 1020 + 2502 = 3522, and for most of the 12 s between them our health was below that. The rate
-- watchdog averages over 3-5 s and so cannot say "the next hit kills us". This record can: every
-- `Health lost:` line (ataxiaBasher_recordIncoming) joins the attack before it when it lands within
-- ATTACK_GAP of it in the same room (the lines of one attack arrive in one packet), else starts a
-- new one. Two denizens that hit in the same packet read as one attack: that errs toward leaving.
-- Session state on ataxiaTemp; attacks older than ATTACK_MEMORY are dropped.
local ATTACK_GAP = 0.25
local ATTACK_MEMORY = 60

function ataxiaBasher_noteAttackHit(amount, nowT)
  amount = tonumber(amount) or 0
  if amount <= 0 then return end
  ataxiaTemp = ataxiaTemp or {}
  nowT = tonumber(nowT) or lastStandNow()
  local list = ataxiaTemp.attackHits
  if type(list) ~= "table" then list = {}; ataxiaTemp.attackHits = list end
  local room = roomNum()
  local last = list[#list]
  local gap = last and (nowT - last.last)
  if last and last.room == room and gap >= 0 and gap <= ATTACK_GAP then
    last.sum, last.last = last.sum + amount, nowT
  else
    list[#list + 1] = { at = nowT, last = nowT, sum = amount, room = room }
  end
  while #list > 0 and (nowT - list[1].last) > ATTACK_MEMORY do table.remove(list, 1) end
end

-- The biggest attack taken in THIS room in the last `window` seconds: its size and age, or nil and
-- the reason there is none.
-- `anyRoom` (v4.7.530): the biggest hit in any room, for the Magi kite, which asks from the room it
-- stepped into whether going back into the fight room is one hit from death.
function ataxiaBasher_biggestHitHere(window, anyRoom)
  ataxiaTemp = ataxiaTemp or {}
  local list = ataxiaTemp.attackHits
  if type(list) ~= "table" or #list == 0 then return nil, "no hit recorded" end
  window = tonumber(window) or 30
  local nowT, room = lastStandNow(), roomNum()
  local best, age
  for _, h in ipairs(list) do
    local since = nowT - h.last
    if (anyRoom or h.room == room) and since >= 0 and since < window and (not best or h.sum > best) then
      best, age = h.sum, since
    end
  end
  if not best then return nil, "no hit in " .. (anyRoom and "any room" or "this room") .. " in " .. window .. "s" end
  return best, age
end

-- HOW CLOSE IS THE NEXT BLOW TO KILLING US? (2026-11-30, the Tsol'dasi death,
-- kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt.) One reader for the Magi reflection stand
-- (basher/017) and the Magi kite (mnemosyne/018). Returns the kind, the biggest hit, our health and
-- its age:
--   "lethal"   the biggest attack of the window is at least our health: the next one kills.
--   "exposed"  two of them are at least our health: one blow taken now leaves the next one lethal.
--              Why two: an attack under the reflection stand leaves the reflection down for the
--              attack's equilibrium and the recast (1.56 s + 2.34 s OURS) and the mystic struck every
--              2.5-3 s (OURS), so one blow lands unshielded; the one after it must not kill.
--   nil        neither (or no hit recorded, or health unknown).
-- Health is minus the numbness debt (ataxiaBasher_safeHp). `anyRoom` as ataxiaBasher_biggestHitHere.
function ataxiaBasher_blowMargin(window, anyRoom)
  local big, age = ataxiaBasher_biggestHitHere(tonumber(window) or 30, anyRoom)
  if not big then return nil end
  local hp = ataxiaBasher_safeHp()
  if not hp or hp <= 0 then return nil end
  if big >= hp then return "lethal", big, hp, age end
  if big * 2 >= hp then return "exposed", big, hp, age end
  return nil, big, hp, age
end

-- OUR WEAPON ATTACK IS REFUSED (v4.7.514). Trigger "Broken Arms" stamps ataxiaTemp.armsRefusedAt on
-- the game's refusal ("You cannot do that because both of your arms must be whole and unbound.").
-- That line is the authority that our round cannot land; ataxia_selfArmsOut (self_limb_tracking/002)
-- says the arms are still out now. A class with an arm-free attack (Psion's Psionics, Pariah's
-- VIRULENCE) never sends the refused swing, so it never gets the line and is not counted here.
-- Returns true, or false and the reason.
local WEAPON_REFUSED_MEMORY = 10
function ataxiaBasher_weaponRefused()
  local at = tonumber(ataxiaTemp and ataxiaTemp.armsRefusedAt)
  if not at then return false, "no weapon refusal seen" end
  local since = lastStandNow() - at
  if since < 0 or since >= WEAPON_REFUSED_MEMORY then
    return false, "the last weapon refusal is " .. string.format("%.1f", since) .. "s old"
  end
  if not ataxia_selfArmsOut then return false, "no arm reader loaded" end
  if not ataxia_selfArmsOut() then return false, "an arm is usable again" end
  return true
end

-- Returns the safe room config for the current area, or nil if none configured
function ataxiaBasher_getAreaSafeRoom(area)
  area = area or (gmcp.Room.Info and gmcp.Room.Info.area)
  if not area or not ataxiaBasher.safeRooms then return nil end
  return ataxiaBasher.safeRooms[area]
end

-- Areas where fleeing is impossible: the World Tree, and the Mnemosyne tower climb,
-- which is an unmapped instance (gmcp.Room.Info.area is "") flagged via its SURVEY
-- line — see the 351_Mnemosyne_Survey trigger and ataxia_Room_Update() for set/clear.
function ataxiaBasher_isNoFleeArea(area)
  area = area or (gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.area) or ""
  if area == "the Fathomless Expanse of the World Tree" then return true end
  if ataxiaBasher.inMnemosyne then return true end
  return false
end

-- ── Mnemosyne presence: verified by SURVEY, never inferred from the area ─────────
-- A non-empty gmcp area is only a HINT that we left the tower, never proof. DEMENTIA
-- hallucinates a real environment/area while we are still inside it, and clearing the flag
-- there drops no-flee mid-climb -- a death in an instance you cannot flee. Conversely the
-- flag is serialized with ataxiaBasher, so it can also be stale-ON in the real world after a
-- logout mid-climb, which suppresses fleeing where we DO want it.
--
-- SURVEY settles both: it costs nothing and still reports the truth while demented --
--   You have no idea where you are.              <- the dementia tell
--   Your environment conforms to that of Forest. <- the lie
--   You are in wading the Mnemosyne.             <- the truth (trigger 351 matches this)
-- So on a suspicious area we ASK rather than believe, and only clear if nothing confirms.
-- Mirrors the proven onRunEndMaybe/onRunEnd confirmation window in the mnemosyne module.
function ataxiaBasher_mnemLeftMaybe()
  if not ataxiaBasher.inMnemosyne then return end
  if ataxiaTemp.mnemLeftTimer then return end -- already asking; don't spam SURVEY
  -- Marks that WE asked, so the survey-reply triggers (351/352) only act on our own answer
  -- and can't be fooled by unrelated "You are in ..." text.
  ataxiaTemp.mnemSurveyPending = true
  ataxiaTemp.mnemSurveyStunned = (ataxia.afflictions and ataxia.afflictions.stun) and true or nil
  send("survey", false)
  ataxiaTemp.mnemLeftTimer = tempTimer(2, [[ ataxiaBasher_mnemLeftConfirm() ]])
end

-- SURVEY named a REAL location (trigger 352): that is the only thing that takes us out of the
-- Mnemosyne. The area can never do it -- the permanent-dementia boon fakes gmcp.Room.Info
-- wholesale (area/num/exits/desc all a plausible real room), so SURVEY is the sole authority.
-- Does a SURVEY reply mean we are still in the tower? (v4.7.260)
--
-- The tower answers "You are in wading the Mnemosyne." -- but "Ruins of Seleucar West of River
-- Mnemosyne" is a REAL area, the riverbank you wade in from, and its name contains the same
-- word. Testing for the bare word pinned ataxiaBasher.inMnemosyne ON for as long as you stood
-- on that bank: 351 fired and killed the "assume we left" timer, 352 refused to clear, and
-- every exit from the flag was closed at once.
--
-- Lives here rather than inside the trigger so there is ONE owner and it can be tested -- the
-- first version of this fix put the check in the trigger, where a unit test calling
-- mnemLeftFor directly sailed straight past it and a deliberate break went unnoticed.
--
-- Plain find (4th arg true): an area name is not a Lua pattern and must not be treated as one.
function ataxiaBasher_mnemSurveySaysTower(where)
  return type(where) == "string" and where:find("wading the Mnemosyne", 1, true) ~= nil
end

function ataxiaBasher_mnemLeftFor(where)
  -- Belt as well as braces: the trigger already declines to call us for a tower reply, but a
  -- real area that merely CONTAINS "Mnemosyne" must never be read as the tower by any path.
  if ataxiaBasher_mnemSurveySaysTower(where) then return end
  if not ataxiaTemp.mnemSurveyPending then return end -- not our survey; ignore
  ataxiaBasher_mnemStillHere() -- close the window; we have a definitive answer
  ataxiaTemp.mnemSurveyPending = nil
  ataxiaBasher_mnemLeft("SURVEY: " .. tostring(where))
end

-- Fallback only: the SURVEY answer never arrived (gagged, swallowed, lost). Trigger 352 is the
-- normal way out. Without this a missed reply would strand the flag ON in the real world.
--
-- Silence is not an answer (kb/raw/live/survey_silence_death_2026-12-03.txt, ripple 41): a stun fell
-- into the window of one SURVEY, no reply came, and this cleared no-flee mid-fight -- the target list
-- moved to the fake area and we stood 45 s without attacking until we died. So a silent window asks
-- AGAIN, up to three windows, and a window that opened or closed while we were stunned is not counted.
function ataxiaBasher_mnemLeftConfirm()
  ataxiaTemp.mnemLeftTimer = nil
  ataxiaTemp.mnemSurveyPending = nil
  if not ataxiaBasher.inMnemosyne then ataxiaTemp.mnemSurveyTries = nil; return end
  local stunned = ataxiaTemp.mnemSurveyStunned or (ataxia.afflictions and ataxia.afflictions.stun)
  ataxiaTemp.mnemSurveyStunned = nil
  if not stunned then ataxiaTemp.mnemSurveyTries = (ataxiaTemp.mnemSurveyTries or 0) + 1 end
  if (ataxiaTemp.mnemSurveyTries or 0) < 3 then
    ataxiaEcho("No SURVEY reply" .. (stunned and " (stunned)" or "") .. " -- asking again ("
      .. tostring(ataxiaTemp.mnemSurveyTries or 0) .. "/3 silent).")
    ataxiaBasher_mnemLeftMaybe()
    return
  end
  ataxiaTemp.mnemSurveyTries = nil
  ataxiaBasher_mnemLeft("no SURVEY reply")
end

-- The single way OUT of the tower. There are three callers -- SURVEY named a real place, the
-- SURVEY reply never came, and the confirmed wade-end (mnemosyne/004 onRunEnd) -- and before
-- this existed each cleared the flag itself, so anything wanting to react to "we left" had
-- three places to hook and no transition guard. Mirrors ataxiaBasher_mnemHere.
--
-- The event is what lets a subsystem hold a tower-only mode for the WHOLE wade rather than for
-- as long as the basher happens to be enabled. That distinction is not cosmetic: a death raises
-- "basher disabled" (twice, via onDeath and the explorer's stop) while we are still standing in
-- a hostile ripple, so anything keyed only to the basher flips back to its out-of-tower profile
-- at the worst possible moment. See ataxia/ataxia/008_Bash_Curing_Profile.lua.
function ataxiaBasher_mnemLeft(why)
  ataxiaTemp.mnemSurveyTries = nil
  if not ataxiaBasher.inMnemosyne then return end
  ataxiaBasher.inMnemosyne = false
  -- A run that only we track is not active outside: the ripple map and the boons we "hold" read it, and the end
  -- of the run can have passed unseen. With reporting on the tracker owns the flag. The next ripple line or
  -- boon screen inside sets it again (v4.7.568).
  local M = ataxia.mnemosyne
  if M and M.run and M._auto and not M._auto() then M.run.active = false end
  ataxiaEcho("Left Mnemosyne (" .. tostring(why) .. ") -- no-flee mode OFF.")
  raiseEvent("mnemosyne left")
end

-- The key a room's denizens are filed under in ataxiaBasher.targetList (auto-learn) and looked
-- up by (search_targets, the list aliases). Normally just the gmcp area -- but the Mnemosyne is
-- an unmapped instance whose real area is "", and the boon "Creville's Legacy" (attack 20%
-- faster, INCURABLE dementia) makes gmcp report a hallucinated REAL area for the whole climb
-- (observed: "the Northern Ithmia"). Keying off that would both scatter tower denizens into a
-- genuine hunting list (persisted to disk) AND make target lookup miss the tower's own list --
-- i.e. the basher finds nothing to attack. Pin it to "" while inside: the key the tower has
-- always used, so existing lists keep working. inMnemosyne is owned by the wade lifecycle.
function ataxiaBasher_areaKey()
  if ataxiaBasher.inMnemosyne then return "" end
  return (gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.area) or ""
end

-- Any UNAMBIGUOUS Mnemosyne marker proves we are inside, whatever gmcp claims: the wade-start
-- line, the wade-status ("You wade N ripples deep..."), the boon screen ("...flickers of power
-- that may aide you..."), or SURVEY. Creville's Legacy (incurable dementia) fakes the room
-- wholesale -- it rewrote the boon-screen room to "Tangled forest" -- but it cannot fake these
-- lines away, so each is a truth source. Asserting from all of them also self-heals a missed
-- run-start (e.g. reconnecting mid-run), which otherwise left the flag off for the whole climb.
function ataxiaBasher_mnemHere(why)
  ataxiaBasher_mnemStillHere() -- an authoritative "yes" closes any pending "did we leave?" ask
  if ataxiaBasher.inMnemosyne then return end
  ataxiaBasher.inMnemosyne = true
  ataxiaEcho("Mnemosyne confirmed (" .. tostring(why) .. ") -- no-flee mode ON (shield, don't flee).")
  raiseEvent("mnemosyne entered")
end

-- SURVEY named the Mnemosyne (trigger 351): we are still inside, whatever the area claims.
-- Also the "answer received" path -- closes the window and consumes the pending ask.
function ataxiaBasher_mnemStillHere()
  ataxiaTemp.mnemSurveyPending = nil
  ataxiaTemp.mnemSurveyTries = nil
  ataxiaTemp.mnemSurveyStunned = nil
  if ataxiaTemp.mnemLeftTimer then
    killTimer(ataxiaTemp.mnemLeftTimer)
    ataxiaTemp.mnemLeftTimer = nil
  end
end

-- "Our" denizens -- pets/allies/summons (falcons, Baalzadeen, etc.) that share the
-- room's denizen list but must never be auto-learned or targeted. Matched by
-- case-insensitive substring so "falcon" covers "a razor-beaked falcon" and any
-- variant. Managed via the `bash mine` alias; seeded in the missing-variables init.
-- Note: unlike ataxiaBasher.mobIgnore this does NOT skip the room — we still bash
-- everything else present.
--
-- THE SUBSTRING MATCH CUTS BOTH WAYS (v4.7.169, user report). "a slope-backed hyena"
-- is a real, killable denizen, and it contains the pet keyword "hyena" -- so it was
-- silently protected from targeting AND purged from the learned target list.
--
-- (CORRECTED v4.7.170: v4.7.169 called this a hard stall. It is not -- the explorer's `_roomHasDenizens` and `_denizenCount` (008_Explorer:97,108) BOTH filter own
-- denizens, so a room holding ONLY the shadowed mob reads as CLEAR and the sweep walks out
-- of it -- leaving a live, aggressive denizen behind us that follows and keeps hitting while
-- we navigate.
-- That is arguably worse than stalling, because it is silent.)
--
-- `ataxiaBasher.notOwnDenizens` is the escape hatch and it WINS: any denizen whose
-- name matches an entry here is a legitimate target no matter which pet keyword it
-- also happens to contain. Managed via `bash notmine`.
-- CLASS PETS (v4.7.379, user: "when I am serpent - a death adder is our mount and shouldnt be
-- targeted"). Creatures that are OURS only while we play that class: the Serpent's death adder is
-- the creature the Serpent offense already orders ("order adder kill <target>", serpent/002). Keyed
-- by class so a wild death adder met on any other class is still a target -- the reason the plain
-- keyword list (which applies to every class) is the wrong home for it. `bash notmine` exceptions
-- still win, and `bash mine` lists these for the current class.
ataxiaBasher_CLASS_PETS = {
  Serpent = { "death adder" },
}

function ataxiaBasher_classPets()
  local c = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  return (c and ataxiaBasher_CLASS_PETS[c]) or {}
end

function ataxiaBasher_isOwnDenizen(name)
  if type(name) ~= "string" then return false end
  local lname = name:lower()
  -- Exceptions first: a real denizen that merely shares a pet's word.
  for _, ex in pairs(ataxiaBasher.notOwnDenizens or {}) do
    if type(ex) == "string" and ex ~= "" and lname:find(ex:lower(), 1, true) then
      return false
    end
  end
  for _, kw in ipairs(ataxiaBasher_classPets()) do
    if lname:find(kw, 1, true) then return true end
  end
  if not ataxiaBasher.ownDenizens then return false end
  for _, kw in pairs(ataxiaBasher.ownDenizens) do
    if type(kw) == "string" and kw ~= "" and lname:find(kw:lower(), 1, true) then
      return true
    end
  end
  return false
end

-- Remove any already-learned target-list entries (across every area) that match an
-- own-denizen keyword. Returns the count removed. The non-numeric "keyword" key on
-- each area list is skipped by the numeric loop.
function ataxiaBasher_purgeOwnFromTargets()
  local removed = 0
  if type(ataxiaBasher.targetList) ~= "table" then return 0 end
  for _, list in pairs(ataxiaBasher.targetList) do
    if type(list) == "table" then
      for i = #list, 1, -1 do
        if ataxiaBasher_isOwnDenizen(list[i]) then
          table.remove(list, i)
          removed = removed + 1
        end
      end
    end
  end
  return removed
end

function ataxiaBasher_addOwnDenizen(kw)
  kw = tostring(kw or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if kw == "" then return end
  ataxiaBasher.ownDenizens = ataxiaBasher.ownDenizens or {}
  if table.contains(ataxiaBasher.ownDenizens, kw) then
    ataxiaEcho("'" .. kw .. "' is already on your own-denizen list.")
    return
  end
  table.insert(ataxiaBasher.ownDenizens, kw)
  local purged = ataxiaBasher_purgeOwnFromTargets()
  ataxiaEcho("Added '" .. kw .. "' to your own denizens -- it won't be auto-added or targeted."
    .. (purged > 0 and (" Removed " .. purged .. " existing match(es) from target lists.") or ""))
  ataxia_saveSettings(false)
end

-- Add a real denizen that a pet keyword would otherwise shadow. Auto-learn re-adds it
-- to the area target list on the next sighting, so no un-purge is needed here.
-- `bash control add/rem <name>` -- see ataxiaBasher_controlFirst.
function ataxiaBasher_addControlMob(name)
  name = tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return false end
  ataxiaBasher.controlMobs = ataxiaBasher.controlMobs or {}
  if table.contains(ataxiaBasher.controlMobs, name) then
    ataxiaEcho("'" .. name .. "' already gets control-first battlerage.")
    return false
  end
  table.insert(ataxiaBasher.controlMobs, name)
  ataxiaEcho("'" .. name .. "' -- battlerage will go on SLOWING it (aeon/stun/weakness) "
    .. "before damage.")
  ataxia_saveSettings(false)
  return true
end

function ataxiaBasher_removeControlMob(name)
  name = tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  ataxiaBasher.controlMobs = ataxiaBasher.controlMobs or {}
  for i, nm in ipairs(ataxiaBasher.controlMobs) do
    if nm == name then
      table.remove(ataxiaBasher.controlMobs, i)
      ataxiaEcho("'" .. name .. "' -- back to the normal damage-first rotation.")
      ataxia_saveSettings(false)
      return true
    end
  end
  ataxiaEcho("'" .. name .. "' was not on the control-first list.")
  return false
end

function ataxiaBasher_addNotOwnDenizen(name)
  name = tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return false end
  ataxiaBasher.notOwnDenizens = ataxiaBasher.notOwnDenizens or {}
  if table.contains(ataxiaBasher.notOwnDenizens, name) then
    ataxiaEcho("'" .. name .. "' is already exempt -- it is treated as a real target.")
    return false
  end
  table.insert(ataxiaBasher.notOwnDenizens, name)
  ataxiaEcho("'" .. name .. "' is a REAL denizen -- it will be targeted even though it "
    .. "matches one of your pet keywords.")
  ataxia_saveSettings(false)
  return true
end

function ataxiaBasher_removeNotOwnDenizen(name)
  name = tostring(name or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local list = ataxiaBasher.notOwnDenizens or {}
  for i = #list, 1, -1 do
    if list[i] == name then
      table.remove(list, i)
      ataxiaEcho("'" .. name .. "' is no longer exempt.")
      ataxia_saveSettings(false)
      return true
    end
  end
  ataxiaEcho("'" .. name .. "' is not on the exemption list.")
  return false
end

function ataxiaBasher_removeOwnDenizen(kw)
  kw = tostring(kw or ""):lower()
  ataxiaBasher.ownDenizens = ataxiaBasher.ownDenizens or {}
  for i, v in ipairs(ataxiaBasher.ownDenizens) do
    if v:lower() == kw then
      table.remove(ataxiaBasher.ownDenizens, i)
      ataxiaEcho("Removed '" .. v .. "' from your own denizens.")
      ataxia_saveSettings(false)
      return
    end
  end
  ataxiaEcho("'" .. kw .. "' is not on your own-denizen list.")
end

-- ============================================================================
-- Flee execution with movement validation
-- ============================================================================
function ataxiaBasher_executeFlee()
  ataxiaTemp.bashFlee = true
  ataxiaBasher.paused = true
  ataxiaTemp.fleeOriginRoom = tonumber(gmcp.Room.Info.num)
  ataxiaBasher_startFleeTimer()
  send("cq all")
  ataxiaBasher_diagnoseNoteSent("cq all", "the flee")
  ataxiagui_updateVitals()

  local cantMove = ataxia.afflictions.paralysis
    or ataxia.afflictions.entangled
    or ataxia.afflictions.webbed
    or ataxia.afflictions.impaled
    or ataxia.afflictions.transfixation
    or ataxia.afflictions.stun

  if cantMove then
    -- Under Rimewrought the shield tattoo is inert (v4.7.333), so there is nothing to send: say
    -- what is actually happening rather than claiming a shield we will not get.
    if ataxiaBasher_tattoosDead() then
      ataxiaEcho("FLEE: Can't move (afflicted) and tattoos are dead (Rimewrought) -- waiting for cures.")
      whyDecide("danger", "flee: wait for cures", "cannot move (afflicted) and the tattoos are dead (Rimewrought)")
    else
      -- v4.7.521: through the helper, so a prone body is stood first (a plain send is refused,
      -- "You must be standing first."). `cq all` went above; the stand is queued after it.
      local okShield, whyShield = ataxiaBasher_queueShield(false)
      if okShield then
        ataxiaEcho("FLEE: Can't move (afflicted). Shielding and waiting for cures.")
        whyDecide("danger", "flee: shield and wait", "cannot move (afflicted): shield, wait for cures")
      else
        ataxiaEcho("FLEE: Can't move (afflicted), and no shield: " .. tostring(whyShield) .. ". Waiting for cures.")
        whyDecide("danger", "flee: wait for cures", "cannot move (afflicted), and no shield: %s", tostring(whyShield))
      end
    end
    return
  end

  if mmp.paused then mmp.pause("off") end

  local safeConfig = ataxiaBasher_getAreaSafeRoom()
  if safeConfig and safeConfig.room then
    ataxiaEcho("FLEE: HP critical! Retreating to area safe room (v" .. safeConfig.room .. ").")
    whyDecide("danger", "flee: safe room", "the area has a safe room, v%s", tostring(safeConfig.room))
    expandAlias("goto " .. safeConfig.room)
  elseif mmp.previousroom then
    ataxiaEcho("FLEE: HP critical! Retreating to previous room.")
    whyDecide("danger", "flee: previous room", "no safe room for this area; back to v%s", tostring(mmp.previousroom))
    expandAlias("goto " .. mmp.previousroom)
  else
    local exits = gmcp.Room.Info and gmcp.Room.Info.exits
    if exits then
      for dir, _ in pairs(exits) do
        ataxiaEcho("FLEE: No previous room. Fleeing " .. dir .. ".")
        whyDecide("danger", "flee: any exit", "no safe room and no previous room; the first exit, %s", tostring(dir))
        send(dir)
        return
      end
    end
    if ataxiaBasher_tattoosDead() then
      ataxiaEcho("FLEE: No escape route, and tattoos are dead (Rimewrought) -- nothing to shield with.")
      whyDecide("danger", "flee: nothing", "no escape route, and the tattoos are dead (Rimewrought)")
    else
      local okShield, whyShield = ataxiaBasher_queueShield(false) -- v4.7.521: stands us when prone
      if okShield then
        ataxiaEcho("FLEE: No escape route. Shielding.")
        whyDecide("danger", "flee: shield", "no escape route (no safe room, no previous room, no exit)")
      else
        ataxiaEcho("FLEE: No escape route, and no shield: " .. tostring(whyShield) .. ".")
        whyDecide("danger", "flee: nothing", "no escape route, and no shield: %s", tostring(whyShield))
      end
    end
  end
end

-- ============================================================================
-- Flee recovery check (called from prompt handler)
-- ============================================================================
function ataxiaBasher_checkFleeRecovery()
  if ataxiaTemp.bashFlee ~= true then return end

  ataxiaBasher_initThresholds()

  -- Wait for 100% HP before returning to the combat room
  local recoveryPct = 100

  local fleeHpp = ataxiaBasher_safeHpp() or 0 -- minus the numbness debt (v4.7.512)
  if fleeHpp < recoveryPct then
    whyDecide("danger", "hold", "fled: the basher waits for %s%% health (now %s%%)", tostring(recoveryPct), tostring(fleeHpp))
  end
  if fleeHpp >= recoveryPct then
    ataxiaTemp.bashFlee = false
    ataxiaBasher.paused = false
    if ataxiaTemp.fleeCircuitBreaker then
      killTimer(ataxiaTemp.fleeCircuitBreaker)
      ataxiaTemp.fleeCircuitBreaker = nil
    end

    -- Navigate back to the room we fled from
    if ataxiaTemp.fleeOriginRoom
       and ataxiaTemp.fleeOriginRoom ~= tonumber(gmcp.Room.Info.num) then
      ataxiaEcho("HP recovered to 100%. Returning to room v" .. ataxiaTemp.fleeOriginRoom .. ".")
      whyDecide("danger", "return after flee", "health back to 100%%: back to the room we fled, v%s", tostring(ataxiaTemp.fleeOriginRoom))
      ataxiaTemp.fleeReturning = true
      if mmp.paused then mmp.pause("off") end
      expandAlias("goto " .. ataxiaTemp.fleeOriginRoom)
      -- Safety timeout for return navigation
      ataxiaTemp.fleeReturnTimer = tempTimer(15, function()
        if ataxiaTemp.fleeReturning then
          ataxiaEcho("Return to flee room timed out. Resuming normal bashing.")
          ataxiaTemp.fleeOriginRoom = nil
          ataxiaTemp.fleeReturning = nil
          ataxiaTemp.fleeReturnTimer = nil
          search_targets()
        end
      end)
    else
      -- Already in the origin room or no origin saved
      ataxiaTemp.fleeOriginRoom = nil
      ataxiaTemp.fleeReturning = nil
      ataxiaEcho("HP recovered to 100%. Resuming bashing.")
      whyDecide("danger", "resume after flee", "health back to 100%%, in the room we fled (or no room was kept)")
      search_targets()
    end
    ataxiagui_updateVitals()
  end
end

-- ============================================================================
-- Player flee check (per-area configurable)
-- ============================================================================
function ataxiaBasher_checkPlayerFlee()
  if not ataxiaBasher.fleeFromPlayers then return false end
  if not ataxiaBasher.fleeFromPlayers[gmcp.Room.Info.area] then return false end
  if type(ataxia.playersHere) ~= "table" then return false end

  for _, player in pairs(ataxia.playersHere) do
    if table.contains(ataxiaBasher.fleeFromPlayers[gmcp.Room.Info.area], player) then
      ataxiaBasher_areaoff()
      ataxiaBasher.paused = true
      expandAlias("mstop")
      send("cq all")
      ataxiaBasher_diagnoseNoteSent("cq all", "the player flee")
      -- inert under Rimewrought; v4.7.521: the helper stands us first when prone
      if not ataxiaBasher_tattoosDead() then
        local okShield, whyShield = ataxiaBasher_queueShield(false)
        if not okShield then ataxiaEcho("No shield: " .. tostring(whyShield) .. ".") end
      end
      ataxiaEcho("Hostile player detected: " .. player .. "! Fleeing and disabling basher.")
      whyPick("player flee", "%s is here, on the flee list of %s: basher off, shield", tostring(player),
        tostring(gmcp.Room.Info.area))
      return true
    end
  end
  return false
end

-- Which affliction (or the flee) closes the attack gate of ataxiaBasher_assembleAttack. The SAME
-- list, in the same order, as that gate's condition; read only to name the reason (decision log).
local ATTACK_GATE_AFFS = { "paralysis", "aeon", "peace", "transfixation", "webbed", "impaled", "constricted",
  "deepsleep", "entangled", "unconsciousness", "snared" }
local function attackGate()
  if ataxiaTemp and ataxiaTemp.bashFlee then return "a flee is under way" end
  local a = ataxia and ataxia.afflictions or {}
  for _, k in ipairs(ATTACK_GATE_AFFS) do
    if a[k] then return k end
  end
  return "unknown"
end

-- ---------------------------------------------------------------------------------------------
-- THE BLOODSHIELD, ONE CHARGE (Blood Maiden cloak, any class: `bmc`; the model of v4.7.167 is in
-- assembleAttack below). Shared by the basher's round, the Magi reflection stand's hold (basher/017)
-- and the hit and run's way back in (mnemosyne/009), so all three spend the one charge the same way.
--
-- IT COSTS EQUILIBRIUM (OURS, 2026-12-01, kb/raw/live/bloodshield_eq_2026-12-01.txt):
--   A crimson shield springs into existence around you, encasing your entire body.
--   Equilibrium used: 0.78s.
-- So nothing that needs equilibrium may come after it in the same send. A balance attack needs it too:
-- after our `touch tentacle` took the equilibrium, `wield` and the balance `combo` behind it drew "You
-- must regain equilibrium first." and were held (kb/raw/logs/ours/2026-11-03_081009_Froedine.log:428-433),
-- and a move draws "You are recovering equilibrium and cannot move yet."
-- (kb/raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt:125). Before v4.7.550 the shield rode
-- FIRST in the round, the reflection cast and the hit and run's alias, so each of those waited 0.78 s
-- behind it (refused, then held by the game) or was wiped with the held command by the next round.
-- The rule since: the bloodshield goes ALONE, as its own queued round, or as its own send before an
-- entry that waits for equilibrium anyway (the hit and run's `free` entry). Never in front of a command.
--
-- THE CHARGE IS SPENT BY THE RAISE LINE, NOT BY THE SEND (trigger highlighting/038 calls
-- ataxiaBasher_bloodshieldRaised). Every rebuild of the round replays the same line until that line
-- comes (the REPLAY rule, .claude/AGENTS.md "`queue addclearfull` decides between a HOLD and a REPLAY"):
-- a send stamped as spent would be wiped by the next round's `queue addclearfull` and the charge lost
-- from our books. Bound: BLOODSHIELD_CONFIRM s of sends with no raise line and the charge is given up.
-- ---------------------------------------------------------------------------------------------
local BLOODSHIELD_CONFIRM = 8
local BLOODSHIELD_RUN_GAP = 3
local BLOODSHIELD_ROUND = "queue addclearfull freestand activate bloodshield"

-- May a bloodshield go now? true, or false and why not. Changes state only to give up a charge whose
-- sends never raised a shield in BLOODSHIELD_CONFIRM s.
function ataxiaBasher_bloodshieldReady()
  ataxiaTemp = ataxiaTemp or {}
  if not (ataxiaBasher and ataxiaBasher.bloodMaiden) then return false, "the Blood Maiden cloak is off (bmc)" end
  if not ataxiaTemp.bloodshieldReady then return false, "no charge (five kills earn one)" end
  if ataxiaTemp.bloodshieldUp then return false, "a bloodshield is already up (it blocks the next attack)" end
  local sentAt = tonumber(ataxiaTemp.bloodshieldSentAt)
  local nowT = (getEpoch and getEpoch()) or 0
  -- A run of sends ends when none came for BLOODSHIELD_RUN_GAP s (a later round wiped the queued one):
  -- the next send starts a new clock instead of giving up a charge that was never tried for 8 s.
  local lastAt = tonumber(ataxiaTemp.bloodshieldLastSentAt)
  if sentAt and (not lastAt or nowT - lastAt >= BLOODSHIELD_RUN_GAP) then
    ataxiaTemp.bloodshieldSentAt, sentAt = nil, nil
  end
  if sentAt and nowT - sentAt >= BLOODSHIELD_CONFIRM then
    ataxiaTemp.bloodshieldReady, ataxiaTemp.bloodshieldSentAt, ataxiaTemp.bloodshieldLastSentAt = nil, nil, nil
    if ataxiaEcho then
      ataxiaEcho("<firebrick>BLOODSHIELD<reset> sent for " .. BLOODSHIELD_CONFIRM
        .. " s and never rose -- the charge is given up until the cloak grows hot again.")
    end
    return false, "sent for " .. BLOODSHIELD_CONFIRM .. " s with no raise line: the charge is given up"
  end
  if ataxiaBasher_bravado and ataxiaBasher_bravado() then return false, "Bravado: a blood barrier does nothing" end
  if ataxiaBasher_recklessRage and ataxiaBasher_recklessRage() then return false, "Reckless Rage: a blood barrier does nothing" end
  if ataxia and ataxia.afflictions and ataxia.afflictions.prone then
    return false, "prone (the cloak can refuse, or eat the charge, prone)"
  end
  return true
end

-- A send went (the round's, the stand's or the hit and run's). The first send of a run starts the
-- BLOODSHIELD_CONFIRM clock; the charge stays until the raise line.
function ataxiaBasher_bloodshieldSent()
  ataxiaTemp = ataxiaTemp or {}
  local nowT = (getEpoch and getEpoch()) or 0
  if not tonumber(ataxiaTemp.bloodshieldSentAt) then ataxiaTemp.bloodshieldSentAt = nowT end
  ataxiaTemp.bloodshieldLastSentAt = nowT
end

-- The raise line (trigger highlighting/038): the shield is up and the charge is spent.
function ataxiaBasher_bloodshieldRaised()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.bloodshieldUp = true
  ataxiaTemp.bloodshieldReady = nil
  ataxiaTemp.bloodshieldSentAt, ataxiaTemp.bloodshieldLastSentAt = nil, nil
end

-- A round went out without the shield: a queued one is wiped, so a later send starts a new clock.
function ataxiaBasher_bloodshieldNotSent()
  if ataxiaTemp then ataxiaTemp.bloodshieldSentAt = nil end
end

-- THE SHIELD'S OWN ROUND: `queue addclearfull freestand activate bloodshield`, nothing after it. The
-- server runs it when we have balance and equilibrium, standing and free; the next round's attack then
-- waits for the equilibrium it took (0.78 s OURS). Not while the attack gate is closed (the queue would
-- wait out the binding while the confirm clock runs) and not while an escape owns the equilibrium
-- (v4.7.543: a pull's step out rides the next round's hit; the shield must not delay it). The caller
-- has checked ataxiaBasher_bloodshieldReady and the reason it is wanted. True, or false and why not.
function ataxiaBasher_bloodshieldRound(why)
  if ataxiaTemp and ataxiaTemp.bashFlee then return false, "a flee is under way" end
  local a = (ataxia and ataxia.afflictions) or {}
  for _, k in ipairs(ATTACK_GATE_AFFS) do
    if a[k] then return false, k .. " (the queue could not run it)" end
  end
  if ataxia_escapeOwnsEq then
    local okE, owns, ownWhy = pcall(ataxia_escapeOwnsEq, true)
    if okE and owns then return false, "the escape owns the equilibrium: " .. tostring(ownWhy) end
  end
  send(BLOODSHIELD_ROUND)
  ataxiaBasher_diagnoseNoteSent(BLOODSHIELD_ROUND, "the bloodshield round")
  ataxiaBasher_bloodshieldSent()
  whyPick("bloodshield", "alone: it costs equilibrium, 0.78 s OURS, and the attack waits for it: %s", tostring(why))
  return true
end

-- ---------------------------------------------------------------------------------------------
-- A RIDER IS NOT FREE: IT GOES ALONE (v4.7.553, the maintainer: "yes fix the riders too").
--
-- The legend deck card, Death Stare, the belch and the soulstorm rode IN FRONT of the class swing on
-- the note "3s of eq rides free beside every balance swing". No order makes an equilibrium action free
-- (kb/mechanics/balance-and-queueing.md, "An equilibrium rider is not free"):
--   * eq first: after `touch tentacle` ("Equilibrium used: 2.14s."), the balance `combo` behind it drew
--     "You must regain equilibrium first." and was held until the equilibrium came back
--     (kb/raw/logs/ours/2026-11-03_081009_Froedine.log:428-433, run at :545-548, 2.04 s later);
--   * balance first: after a combo, `mind crush` drew "You must regain balance first." and was held
--     2.06 s (kb/raw/logs/ours/2026-11-02_122916_Antoninus.log:2685-2686, run at :2715).
-- So the swing waits for the rider's equilibrium either way, and a card draw costs BALANCE (a whole
-- swing: "Balance used: 2.6s.", ANOTHER PLAYER, kb/raw/logs/2026-11-01_unknown_earthlord-vs-
-- blademaster_loss_OwkA-G99.txt:16-21). A rider in front of the swing only hid that wait, and the
-- server could not hold it: our `;` chain goes out as raw commands (the separator is split by the
-- client), so a rider picked off balance was refused, then wiped by the next 0.3 s rebuild.
--
-- Each one now pays its cost openly, as the round, when its value beats the swing time it takes:
--   card        balance (a swing). Every pick is a user rule (basher/010: Maran at 20%, Seasone at 35%,
--               Morimbuul while bound, Matic in a crowd, Covenant/Xylthus for a battlerage). Kept.
--   death stare 3.00 s eq BASE (2.55 OURS x0.85): kills one non-boss denizen outright. Kept.
--   belch       4.00 s eq BASE (3.40 OURS): a room hit on 2+ denizens (the user's log: three dead in one
--               belch). Kept.
--   soulstorm   eq "greatly reduced" against a denizen (ABADMIN 142; size not captured): +10% damage on
--               that soul for its life, once per denizen. The user asked for it ("We should use this
--               once"); kept, and it is the cheapest of the four.
--   deepfreeze  (2026-12-01, the Infernal's Winter's Heart cast) 4.00 s eq BASE (3.40 OURS): a cold hit
--               on every denizen at 2+. It left the Infernal round, where it had no cooldown of its own
--               (basher/002 ataxiaBasher_deepfreezeRider: the landing, the bound and the gap).
-- ONE per round, in that order; the swing follows when the rider has run. The round is one queued
-- command (`queue addclearfull freestand <rider>`, no `;`), so the server holds it until balance and
-- equilibrium are back, and each rider replays it until its own line lands (the REPLAY rule) or its
-- bound passes. Not while a flee runs, the attack gate is shut, we are prone (a freestand entry waits
-- and nothing would stand us) or an escape owns the equilibrium (v4.7.543: a pull's step out rides the
-- next swing). True, or false and why not.
local RIDER_ROUND = "queue addclearfull freestand "

function ataxiaBasher_riderGate()
  if ataxiaTemp and ataxiaTemp.bashFlee then return false, "a flee is under way" end
  local a = (ataxia and ataxia.afflictions) or {}
  for _, k in ipairs(ATTACK_GATE_AFFS) do
    if a[k] then return false, k .. " (the queue could not run it)" end
  end
  if a.prone then return false, "prone: a freestand entry would wait and nothing would stand us" end
  if ataxia_escapeOwnsEq then
    local okE, owns, ownWhy = pcall(ataxia_escapeOwnsEq, true)
    if okE and owns then return false, "the escape owns the equilibrium: " .. tostring(ownWhy) end
  end
  return true
end

-- A CLASS RIDER WAITS FOR A PULL'S STEP OUT (2026-12-01). The riders inside a class's round
-- (basher/002: deathaura, fury, quash, Kai Choke, Spirit Rend, NUMB, the Blademaster storm and
-- augment, chrono blur, the joke, the lightwall, the Psion keepers, the runes, the wrack and the
-- shield punctuate) go in front of the swing, and each costs its equilibrium (or balance) before the
-- swing, and so before the step out that rides it (swarm.decorate, mnemosyne/009). While an escape
-- owns the equilibrium (the same question ataxiaBasher_riderGate asks, `ataxia_escapeOwnsEq(true)`;
-- v4.7.543: nothing spends eq while an escape waits) every such rider stands down and the swing goes
-- alone. The reason, or nil. Side-effect free; a broken predicate holds nothing.
function ataxiaBasher_classRiderHeld()
  if not ataxia_escapeOwnsEq then return nil end
  local okE, owns, ownWhy = pcall(ataxia_escapeOwnsEq, true)
  if okE and owns then return "the escape owns the equilibrium: " .. tostring(ownWhy) end
  return nil
end

-- The rider command as one queued line: the separator and the spaces the rider functions append go.
local function riderBare(cmd, sp)
  local s = tostring(cmd or "")
  sp = sp or ";"
  while true do
    local t = s:gsub("%s+$", "")
    if sp ~= "" and t:sub(-#sp) == sp then t = t:sub(1, -#sp - 1) end
    t = t:gsub(";%s*$", "")
    if t == s then break end
    s = t
  end
  return s
end

function ataxiaBasher_riderRound(name, cmd, cost, why)
  local sp = (ataxia and ataxia.settings and ataxia.settings.separator) or ";"
  local bare = riderBare(cmd, sp)
  if bare == "" then return false, "no command" end
  local ok, no = ataxiaBasher_riderGate()
  if not ok then return false, no end
  send(RIDER_ROUND .. bare)
  ataxiaBasher_diagnoseNoteSent(RIDER_ROUND .. bare, "the " .. tostring(name) .. " round")
  whyPick(name, "its own round, at %s; the swing waits for it: %s", tostring(cost), tostring(why))
  return true
end

-- THE NICATOR CARD (the `nicator` toggle, configs/003). A card draw costs BALANCE, a whole swing (above).
-- Until v4.7.553 it rode in front of every round until the Nicator defence showed (trigger 357), so the
-- swing behind it was refused each time. Now it is a rider round: replayed for NICATOR_HOLD s until the
-- defence shows, then not tried again for NICATOR_RETRY s, so a deck with no charge left cannot hold
-- the swing back for good. The command, or nil.
local NICATOR_HOLD = 4
local NICATOR_RETRY = 30
function ataxiaBasher_nicatorPick()
  if not (ataxiaBasher and ataxiaBasher.nicator) then return nil end
  if haveDef and haveDef("nicatorlegend") then
    if ataxiaTemp then ataxiaTemp.nicatorAt = nil end
    return nil
  end
  ataxiaTemp = ataxiaTemp or {}
  local nowT = (getEpoch and getEpoch()) or 0
  local at = tonumber(ataxiaTemp.nicatorAt)
  if at and (nowT - at) < NICATOR_HOLD then return "legenddeck draw nicator" end
  if at and (nowT - at) < NICATOR_RETRY then return nil end
  ataxiaTemp.nicatorAt = nowT
  return "legenddeck draw nicator"
end

-- IS THE NEXT BLOW BIG? (2026-12-01, user: "Try reflections and stand, but if we are taking too much
-- damage (they attack faster than our reflections) you can also try activate bloodshield (any class
-- it is a talisman we have)".) Why, or nil:
--   a hit-and-run room: one attack here in the last 30 s took the bar (mnemosyne/009 S._hitRunApplies:
--     from the wade, `swarm.hitRunHit`, 4000);
--   a Magi reflection stand the denizens outpace (basher/017 ataxiaBasher_magiReflectOutpaced: two
--     attacks landed since the last reflection rose). While a reflection stands, the gap before it
--     (ataxiaBasher_magiReflectLastGap): the reflection goes first, and the shield is raised in its
--     hold, where our equilibrium idles, so the next gap has a second block (v4.7.550).
function ataxiaBasher_bloodshieldWanted()
  if ataxiaBasher_magiReflectActive and ataxiaBasher_magiReflectActive() then
    if ataxiaBasher_magiReflectPhase and ataxiaBasher_magiReflectPhase() == "up" then
      return ataxiaBasher_magiReflectLastGap and ataxiaBasher_magiReflectLastGap() or nil
    end
    local out = ataxiaBasher_magiReflectOutpaced and ataxiaBasher_magiReflectOutpaced()
    if out then return out end
  end
  local S = ataxia and ataxia.mnemosyne and ataxia.mnemosyne.swarm
  if S and S._hitRunApplies and ataxiaBasher.inMnemosyne then
    local ok, applies, big, bar, bwhy = pcall(S._hitRunApplies)
    if ok and applies == true then
      if bwhy then return tostring(bwhy) end
      return "a big blow: one attack here took " .. tostring(big) .. " (the hit-and-run bar " .. tostring(bar) .. ")"
    end
  end
  return nil
end

function ataxiaBasher_assembleAttack()
  -- Both emergency branches below now keep their transient state here rather than on the
  -- serialized `ataxia` table, and both run before the first pre-existing unguarded read
  -- (`ataxiaTemp.goldInRoom`), so the guard is hoisted to the top of the round.
  ataxiaTemp = ataxiaTemp or {}
  -- The wand and Maran read the health the safeties read (basher/016, /018): the estimate while
  -- recklessness hides our health (2026-12-04), minus a numbness debt. 0 still means unknown.
  local hpNow = ataxiaBasher_safeHpp() or tonumber(ataxia.vitals.hpp) or 0
  -- Wand of Reflection emergency check (requires toggle + wand ID)
  if ataxiaBasher.wandReflection then
    if not ataxia.wandReflectionThreshold then ataxia.wandReflectionThreshold = 10 end
    if not ataxia.wandReflectionRecovery then ataxia.wandReflectionRecovery = 70 end
    local wandId = ataxiaBasher.wandId or "wand"

    -- The ACTIVE latch and the cooldown are transient and live on ataxiaTemp (v4.7.194).
    -- They used to sit on `ataxia`, which is serialized wholesale and deepMerged back with
    -- an unconditional `dst[k] = v` -- while the tempTimer that clears them does not
    -- survive a relog or SYSUPDATE reload. A save taken inside the hour-long cooldown
    -- therefore reloaded with `wandReflectionCooldown = true` and nothing alive to reset
    -- it, permanently disabling the emergency wand; an hour is long enough that being
    -- interrupted mid-cooldown is the NORMAL case, not the edge one. (The `wandreflect off`
    -- alias nils both by hand, which is the tell that this was already being worked around.)
    -- Config -- threshold, recovery, wandId -- correctly stays on the saved namespace.
    local wandReady = ((getEpoch and getEpoch() or 0) - (tonumber(ataxiaTemp.wandReflectAt) or -math.huge)) >= 3600
    if ataxiaTemp.wandReflectActive then
      -- Currently waiting to recover HP
      if hpNow >= ataxia.wandReflectionRecovery then
        ataxiaTemp.wandReflectActive = nil
        ataxiaEcho("HP recovered to " .. ataxia.wandReflectionRecovery .. "%, resuming attacks.")
      else
        -- Keep waiting, don't attack
        return whyHold("wand of reflection: attacks held until %s%% health (now %s%%)",
          tostring(ataxia.wandReflectionRecovery), tostring(hpNow))
      end
    elseif hpNow < ataxia.wandReflectionThreshold
       and hpNow ~= 0
       and wandReady then
      send("cq all;point " .. wandId .. " at me")
      ataxiaBasher_diagnoseNoteSent("cq all", "the wand of reflection")
      ataxiaTemp.wandReflectActive = true
      ataxiaTemp.wandReflectAt = (getEpoch and getEpoch()) or 0 -- 1 hour cooldown (wand is hourly)
      ataxiaEcho("EMERGENCY: HP below 10%! Using wand of reflection, pausing until 70% HP.")
      whyPick("wand of reflection", "health %s%% under %s%%, the wand is off its hour", tostring(hpNow),
        tostring(ataxia.wandReflectionThreshold))
      return  -- Skip attack this cycle
    end
  end

  -- Maran emergency barrier check (OUT-OF-TOWER path only).
  -- In Mnemosyne the card layer in basher/010 owns Maran along with five other
  -- cards, and rides the assembled round instead of returning and forfeiting a
  -- whole attack cycle -- running both would double-draw a 2-charge card.
  local mnemCards = ataxiaBasher.inMnemosyne
    and ataxiaBasher.mnemLdeck and ataxiaBasher.mnemLdeck.enabled
  if not ataxia.maranThreshold then ataxia.maranThreshold = 25 end
  -- Cooldown on ataxiaTemp as a timestamp, same reason as the wand above (v4.7.194):
  -- `ataxia.maranCooldown = true` was serialized, and the tempTimer that clears it is not,
  -- so a save inside the 65s window reloaded with the emergency barrier permanently
  -- suppressed. `ataxia.maranThreshold` is config and correctly stays where it is.
  -- Any confirmed Maran draw stamps it too (basher/010 ataxiaBasher_mnemLdeckConfirm, 2026-12-07): the
  -- area card rules' Maran, a hand draw.
  local maranReady = ((getEpoch and getEpoch() or 0) - (tonumber(ataxiaTemp.maranAt) or -math.huge)) >= 65
  -- BRAVADO kills prismatic barriers (v4.7.206), and Maran charges regenerate ONE PER HOUR --
  -- so drawing one under the affix spends an hour of regeneration on nothing at all.
  -- The Reckless Rage boon names prismatic barriers too (v4.7.635).
  if ataxiaBasher_bravado() or ataxiaBasher_recklessRage() then maranReady = false end
  -- NO CHARGE COUNT HERE. The old count table said 3 at every login and nothing wrote to it, so this never
  -- asked one. The count of the deck manager (ldm) does not grow back by the hour, so an old 0 would keep the
  -- emergency barrier off. An empty card costs one round in 65 s.
  if not mnemCards
     and hpNow < ataxia.maranThreshold
     and hpNow ~= 0
     and maranReady then
    send("cq all;ldeck draw maran")
    ataxiaBasher_diagnoseNoteSent("cq all", "the Maran barrier")
    ataxiaTemp.maranAt = (getEpoch and getEpoch()) or 0 -- 65s cooldown (barrier lasts 60s)
    whyPick("maran", "health %s%% under %s%%: the prismatic barrier", tostring(hpNow),
      tostring(ataxia.maranThreshold))
    return  -- Skip normal attack this cycle
  end

  -- THE MAGI REFLECTION STAND (basher/017): while none stands the round is the reflection ALONE, and
  -- while one stands nothing goes out. Any attack of ours ends our reflection, battlerage included
  -- (our Stormbolt winked it out, kb/raw/live/reflection_attack_2026-11-28.txt), so no battlerage rides.
  -- "attack" (a blow took it) falls through to the class's normal round: one attack, then cast again.
  if ataxiaBasher_magiReflectRound then
    local okR, act, what = pcall(ataxiaBasher_magiReflectRound)
    -- THE HOT SPRINGS HEAL IN THE HOLD (2026-11-29). While a reflection stands no attack goes out and
    -- our equilibrium idles, so bloodboil (a self spell, ataxiaBasher_magiHotSpringsCast) takes it
    -- when the heal is worth a cast. UNCONFIRMED: whether our own self cast ends our reflection. The
    -- captured loss came from our ATTACK (kb/raw/live/reflection_attack_2026-11-28.txt). If it does,
    -- the wink-out line (trigger 026) or gmcp's Remove moves the stand to "hit" as for a blow: one
    -- attack, then a new reflection; the stand goes on, at the cost of one reflection.
    if okR and act == "hold" and ataxiaBasher_magiReflectPhase and ataxiaBasher_magiReflectPhase() == "up" then
      -- THE BLOODSHIELD IN THE HOLD (v4.7.550). The gap before this reflection was outpaced (two attacks
      -- landed past the stand): the reflection went first, and now, while it stands and our equilibrium
      -- idles, the shield is raised (its own round; 0.78 s of equilibrium OURS). The next gap -- our one
      -- attack and the recast -- then has a second block. Before the Hot Springs heal: one charge, a
      -- short cast, and the heal takes the next idle equilibrium. The same UNCONFIRMED as the heal below:
      -- whether our own activation ends our reflection (if it does, the stand moves to "hit").
      local gapWhy = ataxiaBasher_bloodshieldWanted and ataxiaBasher_bloodshieldWanted() or nil
      if gapWhy then
        local okS, noWhy = ataxiaBasher_bloodshieldReady()
        if okS then
          local went, notWhy = ataxiaBasher_bloodshieldRound("the reflection stand's hold: " .. tostring(gapWhy))
          if went then return end
          if whyLive() then whySkip("bloodshield", "%s, but %s", tostring(gapWhy), tostring(notWhy)) end
        elseif whyLive() then
          whySkip("bloodshield", "%s, but %s", tostring(gapWhy), tostring(noWhy))
        end
      end
      local okB, cast, boilWhy = pcall(ataxiaBasher_magiHotSpringsCast, "the reflection stand's hold")
      if okB and cast then
        return whyPick("bloodboil", "the reflection stand holds the attacks; the Hot Springs heal: %s", tostring(boilWhy))
      end
      if okB and whyLive() then whySkip("bloodboil", "%s", tostring(boilWhy)) end
    end
    if okR and act == "hold" then return whyHold("the reflection stand: %s", tostring(what)) end
    if okR and act == "cast" then
      whyPick("reflection", "the reflection stand: no reflection stands, cast one")
      -- The reflection is a Magi cast too: the wield rule (basher/002 ataxiaBasher_magiWield) rides it.
      local wieldC = ataxiaBasher_magiWield and ataxiaBasher_magiWield(ataxia.settings.separator) or ""
      -- THE BLOODSHIELD NEVER RIDES THE CAST (v4.7.550). It costs equilibrium (0.78 s OURS), so in
      -- front of the cast it held the reflection back by that much. The reflection goes first; when this
      -- gap was outpaced, the shield follows in the reflection's hold (above), with idle equilibrium.
      if whyLive() then
        local outWhy = ataxiaBasher_magiReflectOutpaced and ataxiaBasher_magiReflectOutpaced()
        if outWhy then whySkip("bloodshield", "%s: the reflection goes first, the shield in its hold", tostring(outWhy)) end
      end
      ataxiaBasher_bloodshieldNotSent()
      local castLine = "queue addclearfull freestand stand" .. ataxia.settings.separator .. wieldC .. what
      send(castLine)
      ataxiaBasher_diagnoseNoteSent(castLine, "the Magi reflection cast")
      return
    end
  end

  -- THE DIAGNOSE WAIT HOLDS ONLY AN ORDINARY ATTACK (2026-12-04). It stood in ataxiaBasher_attack above
  -- every arm of the round, so a 4 s wait held the escapes, the last stand, a pull's hit (its arm lives
  -- 2.5 s: mnemosyne/009 PULL_ARM_TIMEOUT, so a pull begun in the wait stepped out without a swing), and
  -- the rescues above (wand, Maran, the reflection). Now it sits here, below every rescue, and
  -- ataxiaBasher_diagnoseRoundHold lets a pull's hit through. Each rescue that deletes the queued
  -- DIAGNOSE ends the wait (ataxiaBasher_diagnoseNoteSent), so the wait never outlives its DIAGNOSE.
  local diagHold = ataxiaBasher_diagnoseRoundHold()
  if diagHold then return whyHold("%s", diagHold) end

	get_Battlerage()
	local command = ""
  local class = gmcp.Char.Status.class:title():gsub(" Lady", ""):gsub(" Lord", "")
	local sp = ataxia.settings.separator
	local goldPack = ataxia_goldPack()
	if ataxiaTemp.goldInRoom then
    command = command.."get gold"..sp.."open "..goldPack..sp.."put gold in "..goldPack..sp.."close "..goldPack..sp
  elseif ataxiaTemp.goldinhand then
    command = command.."open "..goldPack..sp.."put gold in "..goldPack..sp.."close "..goldPack..sp
  end
	-- The Nicator card (`nicator` toggle) no longer rides here: it is a rider round (v4.7.553,
	-- ataxiaBasher_nicatorPick).

  -- Blood Maiden cloak (TALISMAN INFO QUISALISCLOAK, corrected v4.7.167):
  --   "Once it has drunk in enough blood (5 deaths, player kills are worth double) the
  --    cloak will allow the owner to ACTIVATE BLOODSHIELD, providing a shield that will
  --    block THE NEXT ATTACK against you."
  --   "failing to make a kill within 3 minutes will cause the blood reserves to deplete"
  --
  -- The old model read that 3 minutes as "the cloak stays active for 3 minutes (free
  -- re-activations)" and dropped the mob threshold from 4 to 3 on the strength of it.
  -- Both halves were wrong: bloodshield is a ONE-SHOT block, and the 3 minutes is the
  -- DEPLETION timer on the blood reserves, not an uptime. So a charge earned over five
  -- kills was being spent, then re-spent every 3s against a cloak that had nothing left
  -- -- and the lowered threshold made that happen sooner.
  --
  -- Correct model: `bloodshieldReady` is a single charge, set by the "grows hot against
  -- your skin" line (trigger 769) and consumed by one ACTIVATE. No active window.
  -- BRAVADO kills blood barriers too (v4.7.206). The cloak's charge costs FIVE kills to earn,
  -- so spending it on an affix that ignores it is the most expensive no-op available here.
  --
  -- ITS OWN ROUND (v4.7.550). ACTIVATE BLOODSHIELD costs equilibrium (0.78 s OURS,
  -- kb/raw/live/bloodshield_eq_2026-12-01.txt), so the attack that rode behind it was refused and held
  -- (or wiped with the held command by the next rebuild). Now the round is the shield alone
  -- (ataxiaBasher_bloodshieldRound), replayed until its raise line, and the next round's attack waits
  -- for the equilibrium. The riders (gold, the card) go with that next round.
  local shieldReady, shieldNo = ataxiaBasher_bloodshieldReady()
  if not shieldReady and ataxiaBasher.bloodMaiden and ataxiaTemp.bloodshieldReady and whyLive() then
    whySkip("bloodshield", "the charge is ready, but %s", tostring(shieldNo))
  end
  if shieldReady then
    -- areaKey(), not gmcp's area: under the incurable-dementia boon gmcp names a hallucinated
    -- real area, so this would read that area's list (or nil) instead of the tower's, never
    -- match a tower denizen, and leave targetCount at 0 -- bloodshield would never fire in
    -- Mnemosyne. areaKey never returns nil, so the `area and` guard is gone with it.
    local area = ataxiaBasher_areaKey()
    local targets = ataxiaBasher.targetList[area]
    local targetCount = 0
    local hasBoss = false
    local bosses = ataxiaBasher.bloodMaidenBosses or {}
    for _, name in pairs(ataxia.denizensHere) do
      if targets then
        for mobKey, mobVal in pairs(targets) do
          local mobName = type(mobKey) == "number" and mobVal or mobKey
          if type(mobName) == "string" and mobName ~= "keyword" and name:lower() == mobName:lower() then
            targetCount = targetCount + 1
            break
          end
        end
      end
      if bosses[name] then hasBoss = true end
    end
    -- One charge, one blocked attack: spend it on a genuinely dangerous room only.
    -- (Also: the cloak refuses while PRONE under aggression aura, and under that aura
    -- has a 50% chance to eat the charge for nothing -- so never burn it while prone:
    -- ataxiaBasher_bloodshieldReady says no.)
    -- 2026-12-01: also when the next blow is big (a hit-and-run room, or a Magi reflection stand the
    -- denizens outpace): ataxiaBasher_bloodshieldWanted.
    local bigWhy = ataxiaBasher_bloodshieldWanted and ataxiaBasher_bloodshieldWanted() or nil
    if targetCount >= 4 or hasBoss or bigWhy then
      local why = hasBoss and "a boss is here"
        or (targetCount >= 4 and (tostring(targetCount) .. " target denizens")) or tostring(bigWhy)
      local went, notWhy = ataxiaBasher_bloodshieldRound(why)
      if went then return end
      if whyLive() then whySkip("bloodshield", "%s, but %s", why, tostring(notWhy)) end
    elseif whyLive() then
      whySkip("bloodshield", "the charge is ready, kept for 4+ target denizens, a boss or a big blow (%s here)",
        tostring(targetCount))
    end
  end
  -- This round goes without the shield: its `queue addclearfull` wipes a queued one.
  ataxiaBasher_bloodshieldNotSent()

  -- Mnemosyne legend deck (basher/010): a state-driven card draw riding the round.
  -- Computed BEFORE the attack gate on purpose -- Morimbuul answers exactly the
  -- bindings that gate closes, so a gated round still has to be able to send it.
  local ldeckCmd = ""
  if ataxiaBasher_mnemLdeck then
    local ok, res = pcall(ataxiaBasher_mnemLdeck, sp)
    if ok and type(res) == "string" then ldeckCmd = res end
  end

  if not ataxiaTemp.bashFlee and not ataxia.afflictions.paralysis and not ataxia.afflictions.aeon and not ataxia.afflictions.peace and not ataxia.afflictions.transfixation and not ataxia.afflictions.webbed and not ataxia.afflictions.impaled and not ataxia.afflictions.constricted and not ataxia.afflictions.deepsleep and not ataxia.afflictions.entangled and not ataxia.afflictions.unconsciousness and not ataxia.afflictions.snared then
    -- THE RIDERS GO ALONE (v4.7.553; ataxiaBasher_riderRound above): one per round, in the order
    -- card, Nicator, (the class cure), area card, Death Stare, belch, soulstorm, deepfreeze (2026-12-01), each its own
    -- queued command. The card goes before the class cure, as it ran before it when it rode that round. While the rider gate is shut (prone, an
    -- escape owns the equilibrium) none goes, and a pick waits in its own replay for the next round.
    local riderOk, riderNo = ataxiaBasher_riderGate()
    if ldeckCmd ~= "" then
      if riderOk then
        local went = ataxiaBasher_riderRound("card", ldeckCmd, "a card draw costs balance, 2.6 s ANOTHER PLAYER",
          "the legend deck's pick")
        if went then
          if ataxiaBasher_mnemLdeckSent then ataxiaBasher_mnemLdeckSent() end
          return
        end
      elseif whyLive() then
        whySkip("card", "the pick waits: %s", tostring(riderNo))
      end
    end
    if riderOk then
      local nic = ataxiaBasher_nicatorPick()
      if nic and ataxiaBasher_riderRound("nicator", nic, "a card draw costs balance, 2.6 s ANOTHER PLAYER",
        "the nicator toggle is on and the Nicator defence is down") then return end
      -- THE HORN OF THE HUNT (basher/019, 2026-12-07, the maintainer's rule of 2026-12-01): BLOW HORN AT <type>
      -- on a boss or a dangerous mob while we lead a group, off its hour. ONE direct send with balance and
      -- equilibrium up, stamped at the send (review of 2026-12-07, M3: no replay); this round's swing follows.
      if ataxiaBasher_hornPick then
        local okH, horn = pcall(ataxiaBasher_hornPick)
        if okH and horn then
          whyPick("horn", "sent once: %s (a boss or a dangerous mob, and we lead a group)", tostring(horn))
        end
      end
    end
    -- CLASS CURE AT 3 AFFLICTIONS (v4.7.484, can(x)/003). It takes the whole round, and the command
    -- stays the same on each re-queue until the game's use line ends it. The swarm decorator is
    -- not called, so a pending pull stays for the next round, which has the swing it needs.
    if ataxia_loadCureRound then
      local okCure, cureCmd, cureWhy = pcall(ataxia_loadCureRound)
      if okCure and type(cureCmd) == "string" and cureCmd ~= "" then
        whyPick("class cure", "%s curable afflictions: %s takes the round",
          tostring(ataxia_randomCurableCount and ataxia_randomCurableCount() or "?"), cureCmd)
        send("queue addclearfull freestand stand"..sp..command..cureCmd)
        ataxiaBasher_diagnoseNoteSent("queue addclearfull freestand stand", "the class cure round")
        return
      end
      if okCure and cureWhy then whySkip("class cure", "%s", tostring(cureWhy)) end
    end
    -- Each rider below is asked only while the gate is open: asking stamps its pick (Death Stare
    -- counts a try), and a pick that cannot go would spend that for nothing.
    if riderOk then
      -- THE AREA CARD RULES (genrunning/002 ataxiaBasher.ldeckRules, 2026-12-07): Maran and Matic in a room
      -- of mhun keepers. They went out as `queue add free` and this round's addclearfull deleted them;
      -- now each is a rider round, replayed until the card's line, our balance's fall or 4 s
      -- (ataxiaBasher_preCombatCardPick). AFTER the class cure (review of 2026-12-07, R1): the pick starts
      -- its 4 s hold when it is asked, like Death Stare's try, so it is asked only when it can go, and an
      -- owed cure never waits behind a card the player may not have. The Mnemosyne card and Nicator above
      -- are the player's own picks; these rules are a default of every install.
      if ataxiaBasher_preCombatCardPick then
        local okP, pc = pcall(ataxiaBasher_preCombatCardPick)
        if okP and pc and ataxiaBasher_riderRound("area card", pc, "a card draw costs balance, 2.6 s ANOTHER PLAYER",
          "the area's card rule for this room (ataxiaBasher.ldeckRules)") then return end
      end
      -- Death Stare (v4.7.306): a guaranteed kill of one non-boss denizen, once per ripple. Its own
      -- round, replayed for DEATH_STARE_HOLD s on the same target until the kill line.
      if ataxiaBasher_deathStare then
        local ok, res = pcall(ataxiaBasher_deathStare, sp)
        if ok and type(res) == "string" and res ~= "" then
          if ataxiaBasher_riderRound("death stare", res, "3.00 s eq BASE, 2.55 s OURS",
            "one non-boss denizen dies outright") then return end
        end
      end
      -- DEAD BREATH (v4.7.337): BELCH is a ROOM attack on EQUILIBRIUM; the boon makes it hit every
      -- denizen (user log: 2121 + 15372 + 18000 asphyxiation, three dead in one belch). Gated on 2+
      -- denizens, where a room attack earns its mana and the 3.40 s the swing waits for it.
      if ataxiaBasher_deadBreathBelch then
        local okB, resB = pcall(ataxiaBasher_deadBreathBelch, sp)
        if okB and type(resB) == "string" and resB ~= "" then
          if ataxiaBasher_riderRound("belch", resB, "4.00 s eq BASE, 3.40 s OURS",
            "a room hit on every denizen here") then return end
        end
      end
      -- DEATHTEMPEST (v4.7.338): SOULSTORM profanes a denizen's soul -- a DEBUFF worth exactly one
      -- cast per mob (+10% from our necromancy, evileye and weaponmastery), tracked by target id and
      -- confirmed by the game's line. The belch does not hold it back (v4.7.343, user: "belch doesnt
      -- matter ... They are two seperate attacks"): it takes the round after the belch's.
      if ataxiaBasher_deathtempestStorm then
        local okS, resS = pcall(ataxiaBasher_deathtempestStorm, sp)
        if okS and type(resS) == "string" and resS ~= "" then
          if ataxiaBasher_riderRound("soulstorm", resS, "eq 'greatly reduced' against a denizen, size not captured",
            "this soul is not profaned yet") then return end
        end
      end
      -- WINTER'S HEART DEEPFREEZE, the Infernal's (2026-12-01; basher/002 ataxiaBasher_deepfreezeRider).
      -- It rode in front of every Infernal swing with no cooldown of its own, so in a crowd it could
      -- hold the swing back at each recovery. Now its own round: replayed until our equilibrium falls
      -- (the landing) or 4 s pass, then held 6 s so the swing has the next recovery. Magi casts it as
      -- its round in basher/002 and is refused here.
      if ataxiaBasher_deepfreezeRider then
        local okF, resF = pcall(ataxiaBasher_deepfreezeRider, sp, class)
        if okF and type(resF) == "string" and resF ~= "" then
          if ataxiaBasher_riderRound("deepfreeze", resF, "4.00 s eq BASE, 3.40 s OURS",
            "Winter's Heart: a cold hit on every denizen here") then return end
        end
      end
    elseif whyLive() then
      whySkip("riders", "no rider round: %s", tostring(riderNo))
    end
    -- Resistance recon: a direct send, never in the chain (CONSIDER is balanceless and would execute
    -- on every rebuild); it stands down while Death Stare is held.
    if ataxiaBasher_considerRecon then pcall(ataxiaBasher_considerRecon) end
    local classCmd = _G[ataxiaBasher_bashingFuncs[class]]()
    command = command..classCmd
    -- Mnemosyne swarm tactics (mnemosyne/009): one-shot decorators ride the assembled
    -- chain (e.g. the pull appends ";<backdir>" so the swing and the step out are ONE
    -- queued line). Consumption also arms the swarmHold gate -- see S.decorate.
    -- The class's own part goes too (2026-12-01): a hit and run keeps it for its way back in.
    local swarm = ataxia.mnemosyne and ataxia.mnemosyne.swarm
    if swarm and swarm.decorate then
      local ok, decorated = pcall(swarm.decorate, command, sp, classCmd)
      if ok and type(decorated) == "string" then
        if decorated ~= command then whySkip("+swarm pull", "the swarm's pull rides the swing: %s", decorated:sub(#command + 1)) end
        command = decorated
      end
    end
    -- THE BASH ALIAS (ataxia/003, stage A, off by default): `setalias lvbash` when the round changed and
    -- `queue add free lvbash` when none waits. `queue add` deletes no queued DIAGNOSE, so the note gets
    -- the line that went out. With the flag off, or a round that cannot be an alias, the raw line as before.
    local viaAlias, aliasLine = false, nil
    if ataxiaBasher_bashRound then viaAlias, aliasLine = ataxiaBasher_bashRound(command, "the attack round") end
    if viaAlias then
      ataxiaBasher_diagnoseNoteSent(aliasLine, "the attack round")
    else
      send("queue addclearfull freestand stand"..sp..command)
      ataxiaBasher_diagnoseNoteSent("queue addclearfull freestand stand", "the attack round")
    end

  elseif ldeckCmd ~= "" and ataxiaBasher_mnemLdeckFree then
    -- Gated (webbed/entangled/aeon/...): no attack goes out, but a card draw is
    -- free and Morimbuul is what BREAKS this gate. Send it alone on the free
    -- queue -- once per pick (the helper de-dupes; `queue add free` accumulates).
    if whyLive() then whyHold("gated: %s (only the card goes, on the free queue)", attackGate()) end
    local bare = ataxiaBasher_mnemLdeckFree()
    if bare then send("queue add free "..bare) end
  elseif whyLive() then
    -- THE SILENT GATE (Stage 2 of the decision log): this round sent nothing and said nothing.
    whyHold("gated: %s", attackGate())
  end

end


-- IS THE CURRENT TARGET THIS RIPPLE'S BOSS? The Objective line names the boss ("defeat Seasone
-- the Industrious"); the mob's short description is worded differently, so match on the boss's
-- leading word (>= 4 letters) -- the rule the legend deck's Xylthus guard and `_fledLineNames`
-- already use. Global so more than one consumer can share it (v4.7.306).
function ataxiaBasher_targetIsBoss()
  local M = ataxia and ataxia.mnemosyne
  local boss = M and M.run and M.run.boss
  if type(boss) ~= "string" or boss == "" then return false end
  local nm = secondTarget
  if type(nm) ~= "string" or nm == "" then return false end
  local first = boss:lower():match("[%a]+")
  if not first or #first < 4 then return false end
  return nm:lower():find(first, 1, true) ~= nil
end

-- DEATH STARE (Mnemosyne boon, v4.7.306, user-directed): "CONSIDER now costs 3 seconds of
-- equilibrium and instantly kills any non-boss denizen target. This can only be used once per
-- ripple." User: "use this when there are two or more in a room to immediately CONSIDER TARGET
-- ... at least once per ripple wave."
--
-- ITS OWN ROUND (v4.7.553). It rode in front of the swing until then, on the note "3s of eq rides
-- free beside every balance swing". It does not: the swing waits for its equilibrium (2.55 s OURS)
-- in either order (ataxiaBasher_riderRound). A guaranteed kill is worth that wait, so it is the
-- round, sent alone; the swing follows on the next target. For Magi it displaces one cast, as before.
--
-- CROWD FIRST, THEN THE RIPPLE FALLBACK. At 2+ denizens it fires at once (one instant kill is
-- worth most in a crowd, and the user's rule). Alone, it holds -- but a charge that expires with
-- the ripple must not go unused, so after `ataxiaBasher.deathStareAfter` seconds into the ripple
-- (default 90) it fires on whatever non-boss target is in front of us.
--
-- ONCE PER RIPPLE, COUNTED FROM THE KILL, NOT THE SEND. The confirm line -- "<mob> freezes for a
-- moment before dying. Instantly." (trigger mnemosyne/086, captured live 2026-09-15) -- marks the
-- charge spent. A send the server ate (stupidity) therefore RETRIES after DEATH_STARE_RETRY
-- rather than forfeiting the ripple's one kill, bounded at DEATH_STARE_MAX_TRIES so a missed line
-- cannot cost an eq spend every few seconds all ripple. The replay across the 0.3s re-queue loop
-- (DEATH_STARE_HOLD) is bound to the TARGET it was sent for: if the target changes mid-hold the
-- replay stops rather than considering a second mob.
--
-- THE RIPPLE KEY IS THE MAP'S, not telemetry's. `M.run.ripple` is stamped behind the `_auto()`
-- gate and never moves with reporting off; `MAP._ripple` is stamped by `M.onRipple` first and
-- unconditionally. Never on a boss: the boon says non-boss, and a wasted consider on the boss is
-- a lost ripple. Never on a shielded target (break it first, every rider's rule).
local DEATH_STARE_HOLD = 4
local DEATH_STARE_RETRY = 8
local DEATH_STARE_MAX_TRIES = 3

function ataxiaBasher_deathStareRipple()
  local M = ataxia and ataxia.mnemosyne
  local MAP = M and M.map
  local r = MAP and MAP._ripple
  if r == nil then r = M and M.run and M.run.ripple end
  return tonumber(r) or 0
end

function ataxiaBasher_deathStare(sp)
  if not mnemDeathStare then return "" end
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return "" end
  if type(target) ~= "number" then return "" end
  if ataxiaBasher.shielded then return "" end
  if ataxiaBasher_targetIsBoss() then return "" end
  ataxiaTemp = ataxiaTemp or {}
  local nowT = (getEpoch and getEpoch()) or os.time()
  local rip = ataxiaBasher_deathStareRipple()
  if ataxiaTemp.deathStareRipple ~= rip then
    ataxiaTemp.deathStareRipple, ataxiaTemp.deathStareRippleAt = rip, nowT
    ataxiaTemp.deathStareUsed, ataxiaTemp.deathStareTries = nil, 0
    ataxiaTemp.deathStarePendingAt, ataxiaTemp.deathStarePendingTarget = nil, nil
  end
  if ataxiaTemp.deathStareUsed then return "" end
  sp = sp or ((ataxia.settings and ataxia.settings.separator) or ";")
  local cmd = "consider "..target..sp

  local pend = tonumber(ataxiaTemp.deathStarePendingAt)
  if pend then
    local since = nowT - pend
    if since < DEATH_STARE_HOLD then
      if ataxiaTemp.deathStarePendingTarget == target then return cmd end
      return "" -- target changed mid-hold: never consider a second mob on one charge
    end
    if since < DEATH_STARE_RETRY then return "" end -- waiting on the confirm line
  end
  if (tonumber(ataxiaTemp.deathStareTries) or 0) >= DEATH_STARE_MAX_TRIES then return "" end

  local M = ataxia.mnemosyne
  local n = (M and M._denizenCount and M._denizenCount()) or 0
  local elapsed = nowT - (tonumber(ataxiaTemp.deathStareRippleAt) or nowT)
  if n < 2 and elapsed < (tonumber(ataxiaBasher.deathStareAfter) or 90) then return "" end

  ataxiaTemp.deathStarePendingAt, ataxiaTemp.deathStarePendingTarget = nowT, target
  ataxiaTemp.deathStareTries = (tonumber(ataxiaTemp.deathStareTries) or 0) + 1
  return cmd
end

-- The kill line (mnemosyne/086). Self-proving -- it only prints with the boon -- so it also
-- (re)latches the flag. Spends the ripple's charge and releases the replay.
function ataxiaBasher_deathStareConfirm()
  mnemDeathStare = true
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.deathStareUsed = true
  ataxiaTemp.deathStarePendingAt, ataxiaTemp.deathStarePendingTarget = nil, nil
end

-- ---------------------------------------------------------------------------------------------
-- DENIZEN RESISTANCE DATABASE (v4.7.306, user-directed). CONSIDER prints, per denizen:
--
--   A stout footsoldier exudes an aura of overwhelming power.
--   Sentience governs this creature's actions.
--   He has 86% health remaining.
--   a stout footsoldier has a significant resistance against physical cutting damage.
--   a stout footsoldier has a significant resistance against physical blunt damage.
--
-- User: "I also didnt know consider showed what they are strong against ... We need to probably
-- make a database of this and consider any mob not in the database."
--
-- `ataxiaBasher.denizenResist[key]` = { resist = { [type] = qualifier }, weak = {...}, aura =
-- "...", seenAt = epoch }. On `ataxiaBasher` because it is KNOWLEDGE, meant to persist across
-- sessions like the target lists -- a mob's resistances do not change between logins. Keyed by
-- the short description lowercased with the leading article stripped, so the Capitalised aura
-- line, the lowercase resistance rows and gmcp's item name ("a stout footsoldier") all land on
-- one row. Trigger 771 parses the lines; nothing CONSUMES the rows yet -- a per-mob damage-type
-- router (the Blademaster infuse element, Bard flick vs punctuate) is the obvious next step, and
-- it wants a database before it wants a rule.
--
-- AUTO-CONSIDER, once per NAME, ever. `ataxiaBasher_considerRecon` sends a plain `consider
-- <target>` for a mob whose name is not in the database -- DIRECTLY, never in the addclearfull
-- chain, because CONSIDER costs nothing and a balanceless command in that chain executes on every
-- 0.3s rebuild (the shin augment lesson, v4.7.270). The row is created ON THE ATTEMPT, so a mob
-- whose consider prints nothing we parse is still never asked twice; `bash resist forget <name>`
-- re-opens one. NEVER while Death Stare is held: with that boon CONSIDER is a 3s-eq instant kill
-- that can be used once per ripple, and the kill's own output feeds the database anyway.
ataxiaBasher = ataxiaBasher or {}
ataxiaBasher.denizenResist = ataxiaBasher.denizenResist or {}

function ataxiaBasher_resistKey(name)
  if type(name) ~= "string" then return nil end
  local k = name:lower():gsub("^%s+", ""):gsub("%s+$", "")
  k = k:gsub("^an? ", ""):gsub("^the ", "")
  if k == "" then return nil end
  return k
end

local function resistRow(name)
  local key = ataxiaBasher_resistKey(name)
  if not key then return nil end
  ataxiaBasher.denizenResist = ataxiaBasher.denizenResist or {}
  local row = ataxiaBasher.denizenResist[key]
  if not row then
    row = { resist = {}, weak = {} }
    ataxiaBasher.denizenResist[key] = row
  end
  row.resist, row.weak = row.resist or {}, row.weak or {}
  row.seenAt = (getEpoch and getEpoch()) or os.time()
  return row, key
end

function ataxiaBasher_considerResist(name, qualifier, dtype)
  local row = resistRow(name)
  if not row or type(dtype) ~= "string" then return false end
  row.resist[dtype:lower()] = (type(qualifier) == "string" and qualifier:lower()) or "significant"
  return true
end

-- Wording never seen; kept symmetrical with the resistance row so a weakness line, whatever it
-- turns out to say, has somewhere to land once its trigger is written.
function ataxiaBasher_considerWeakness(name, qualifier, dtype)
  local row = resistRow(name)
  if not row or type(dtype) ~= "string" then return false end
  row.weak[dtype:lower()] = (type(qualifier) == "string" and qualifier:lower()) or "significant"
  return true
end

function ataxiaBasher_considerAura(name, aura)
  local row = resistRow(name)
  if not row then return false end
  if type(aura) == "string" and aura ~= "" then row.aura = aura:lower() end
  return true
end

function ataxiaBasher_resistKnown(name)
  local key = ataxiaBasher_resistKey(name)
  return (key and ataxiaBasher.denizenResist and ataxiaBasher.denizenResist[key]) and true or false
end

-- THE QUESTION CONSUMERS ASK (user: "when fighting against X denizen and we know their weakness,
-- if we can, use their weakness against them"). Substring in EITHER direction, so a caller may ask
-- in its own vocabulary: the row says "physical cutting", the Bard asks about "cutting"; the row
-- might one day say "cold" while the Blademaster asks about "ice"'s type list. Reads the CURRENT
-- target (`secondTarget`); nil/unknown mob -> false, never a guess.
local function resistLookup(field, dtype)
  if type(dtype) ~= "string" or dtype == "" then return false end
  local key = ataxiaBasher_resistKey(secondTarget)
  local row = key and ataxiaBasher.denizenResist and ataxiaBasher.denizenResist[key]
  if not row or type(row[field]) ~= "table" then return false end
  local want = dtype:lower()
  for t in pairs(row[field]) do
    if t == want or t:find(want, 1, true) or want:find(t, 1, true) then return true end
  end
  return false
end
function ataxiaBasher_targetResists(dtype) return resistLookup("resist", dtype) end
function ataxiaBasher_targetWeakTo(dtype) return resistLookup("weak", dtype) end

function ataxiaBasher_considerRecon()
  if mnemDeathStare then return false end
  if type(target) ~= "number" then return false end
  local key = ataxiaBasher_resistKey(secondTarget)
  if not key then return false end
  if ataxiaBasher_resistKnown(secondTarget) then return false end
  resistRow(secondTarget) -- the attempt is the record: once per name, ever
  send("consider "..target, false)
  return true
end

-- Per-class special rage thresholds for the standard battlerage pattern
-- Classes not listed here use unique logic handled below
-- The rage is the game's record of the class's special (kb/classes/battlerage.md). Two were
-- wrong until 2026-11-13: Blue Dragon AGUE costs 14 (ABADMIN 2309; was 16) and Infernal
-- SOULSHIELD 20 (ABADMIN 2281; was 21).
ataxiaBasher_specialRageThresholds = {
  ["Blue Dragon"] = 14,
  Bard = 28,
  Runewarden = 28,
  Infernal = 20,
  Pariah = 32,
  Blademaster = 26,
  Magi = 35,
  Serpent = 28,
  Apostate = 32,
  Monk = 22,
}

-- RAGE FLOOR (v4.7.141). Some gear pays a flat damage bonus while battlerage is at or
-- above a threshold (live example: "+23% damage so long as you have 40 battlerage or
-- more"). Spending down through that line silently forfeits the bonus on EVERY attack
-- until rage rebuilds, so `ataxiaBasher.rageFloor = N` makes the rotations spend only
-- the SURPLUS: an ability costing C fires only at C + N rage.
--
-- nil/0 = off and provably behaviour-identical to the pre-floor code (the existing
-- battlerage suites run unmodified). Culling reap is deliberately NEVER floored -- an
-- execute that ends the fight outright beats a per-swing multiplier, and flooring it
-- would idle the culling cooldown. Set via `bash floor <n|off>`; persists with
-- ataxiaBasher.
-- RAGE-FUELLED (Mnemosyne boon, v4.7.179): "When slaying a denizen, your next battlerage
-- attack will cost no resource." A kill banks ONE free battlerage; the charge sits there
-- until a battlerage actually goes out, so it is a state to mirror, not a timer.
--
-- `brFreeCharge` lives on ataxiaTemp (transient, survives a SYSUPDATE reload, never
-- serialized). Armed by the Rage-Fuelled game line (mnemosyne/137); spent by
-- ataxiaBasher_brSent below, which is the moment a rotation commits to sending one.
function ataxiaBasher_brFree()
  return (ataxiaTemp and ataxiaTemp.brFreeCharge) == true
end

-- The moment a rotation COMMITS to sending a battlerage: arm the ~1s global cooldown and
-- spend the free charge. Consolidated here so the two facts stay in lockstep -- they were
-- six separate assignments before, and a seventh call site that forgot the charge would
-- have leaked a free battlerage silently.
--
-- Deliberately spent on SEND, not on a confirmed fire line: several battlerage abilities
-- have no fire line at all. The two error directions are not symmetric -- believing the
-- charge is spent when it is not costs us one missed free cast (self-corrects on the next
-- kill), while believing it is still banked costs a rejected command. Both are mild; the
-- former is quieter.
-- Spend the Rage-Fuelled charge if a rotation actually produced a battlerage, and return
-- the command unchanged so this can WRAP a call rather than be threaded through every exit.
--
-- That wrapping is the point. v4.7.179 made the READ side global -- `ataxiaBasher_rageAfford`
-- short-circuits to true for all 37 call sites while a charge is banked -- but wired the
-- SPEND side only where an `ataxiaTemp.brGlobalReadyAt` assignment already existed to be
-- replaced. Seven rotations (standard, crowd-control, bard, monk, the assembleBattlerage
-- fallback, golden dragon, psion) never had one, so they read the charge and never cleared
-- it: one kill made every battlerage free FOR THE REST OF THE RUN, rage floor included.
-- Found by review, v4.7.192.
--
-- Wrapping the CONSUMPTION point rather than each `return` is deliberate -- those rotations
-- have up to six exit points apiece, and patching each is exactly how the spend got missed
-- the first time.
function ataxiaBasher_brCommit(cmd)
  if cmd and cmd ~= "" and ataxiaTemp then ataxiaBasher_brSpendCharge() end
  return cmd
end

-- Spend the banked charge, remembering WHEN, so a battlerage the game then refuses
-- ("You must wait a short time...", trigger 329) can give it back (v4.7.421). The game did
-- not spend it -- the ability never executed -- so forgetting it lost a free cast.
function ataxiaBasher_brSpendCharge()
  ataxiaTemp = ataxiaTemp or {}
  if ataxiaTemp.brFreeCharge then
    ataxiaTemp.brFreeSpentAt = getEpoch and getEpoch() or 0
  end
  ataxiaTemp.brFreeCharge = nil
end

-- Trigger 329: the battlerage just queued was refused by the global cooldown. If it is the
-- one that spent a free charge (within BR_REFUND_WINDOW), the charge is still banked.
ataxiaBasher_BR_REFUND_WINDOW = 2
function ataxiaBasher_brRefused()
  ataxiaTemp = ataxiaTemp or {}
  local spent = tonumber(ataxiaTemp.brFreeSpentAt)
  local nowT = getEpoch and getEpoch() or 0
  if spent and nowT - spent <= ataxiaBasher_BR_REFUND_WINDOW then
    ataxiaTemp.brFreeCharge = true
  end
  ataxiaTemp.brFreeSpentAt = nil
end

-- The game's ~1s GLOBAL battlerage cooldown, from `brGlobalReadyAt`: armed by brSent, by
-- the refusal line (329) and, since v4.7.421, by every CONFIRMED battlerage fire line
-- (330-333, 342). The shared paths below never read it before v4.7.421, so the round right
-- after a battlerage kill queued another one and the game refused it (live Serpent log).
function ataxiaBasher_brGlobalReady()
  local readyAt = tonumber(ataxiaTemp and ataxiaTemp.brGlobalReadyAt) or 0
  return (getEpoch and getEpoch() or 0) >= readyAt
end

-- A battlerage fire line: the global cooldown started at that moment.
function ataxiaBasher_brFired()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.brGlobalReadyAt = (getEpoch and getEpoch() or 0) + 1
end

function ataxiaBasher_brSent()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.brGlobalReadyAt = (getEpoch and getEpoch() or 0) + 1
  ataxiaBasher_brSpendCharge()
end

-- RAGE FLOOR (v4.7.141). Some gear pays a flat damage bonus while battlerage is at or
-- above a threshold. `ataxiaBasher.rageFloor = N` makes the rotations spend only the
-- SURPLUS: an ability costing C fires only at C + N rage. nil/0 = off.
--
-- A banked Rage-Fuelled charge short-circuits BOTH the cost and the floor -- the ability
-- is free, so there is no surplus to preserve and nothing to afford. This one function
-- gates all 37 rotation call sites, so the boon lands on every class at once.
-- CULLING vs THE RAGE FLOOR (v4.7.229). User: "we need to keep 40 battlerage at all times in
-- order to increase our damage by 23 percent."
--
-- Culling has always been exempt from `rageFloor` -- every gate reads `rage >= 36 or brFree()`
-- directly instead of going through rageAfford. That exemption is right for GOLDEN DRAGON,
-- where the ability is `reap`: an EXECUTE, and a kill is worth more than any damage bonus on
-- swings that will never happen.
--
-- It is wrong for the artifact culling blade on a class like Bard, where it is simply a 1505
-- unblockable hit. Firing it at 36 rage drops us under a 40 floor and switches off a 23% bonus
-- on every subsequent swing until rage rebuilds -- and at ~1.8s per swing across culling's own
-- 24s cooldown that is roughly a dozen swings, which comfortably outweighs the one hit.
--
-- So the exemption becomes a SETTING rather than a rule. Default OFF preserves the existing
-- behaviour exactly (and keeps reap unfloored, which is still correct); `bash floor culling`
-- makes culling respect the floor like everything else.
function ataxiaBasher_cullAfford(rage, cost)
  cost = tonumber(cost) or 36
  if ataxiaBasher and ataxiaBasher.floorCulling then
    return ataxiaBasher_rageAfford(rage, cost)
  end
  return (tonumber(rage) or 0) >= cost or ataxiaBasher_brFree()
end

function ataxiaBasher_rageAfford(rage, cost)
  if ataxiaBasher_brFree() then return true end
  local floor = tonumber(ataxiaBasher and ataxiaBasher.rageFloor) or 0
  return (tonumber(rage) or 0) >= ((tonumber(cost) or 0) + floor)
end

-- BERSERKER'S EDGE (Mnemosyne boon, v4.7.296, user-directed): "Your attacks deal 1% extra damage
-- for each point of battlerage you possess, up to a maximum of 100 rage." A static per-swing bonus
-- that SCALES WITH THE RAGE WE ARE SITTING ON, capped at the same 100 the resource itself caps at
-- -- so the boon is worth the most precisely when we do the opposite of what a battlerage rotation
-- normally does, and spending any of it below the cap gives up bonus damage on every ordinary
-- swing until rage rebuilds. User: "we should keep our battlerage and not use it to maximize it."
--
-- THE MECHANISM ALREADY EXISTS. This is exactly the shape `rageFloor` (v4.7.141) was built for --
-- "some gear pays a flat bonus while battlerage is at or above a threshold" -- so Berserker's Edge
-- is not a new system, it is `rageFloor` pinned at the boon's own cap. `ataxiaBasher_rageAfford`
-- already gates all 37 rotation call sites, so setting the floor lands the hold on every class at
-- once with no per-rotation change.
--
-- BYPASSES THE USER ALIAS'S CLAMP ON PURPOSE. `bash floor <n>` caps at `MAX_FLOOR` (46) because
-- above that the priciest gated ability (54 rage) could never fire and a rotation banking for an
-- unaffordable cast would stop producing battlerage entirely -- exactly the outcome this boon
-- WANTS. That clamp is a safety rail for a human typing a number; it does not apply to an
-- automated boon whose whole point is to hold rage at the cap. Written directly to
-- `ataxiaBasher.rageFloor`, not through the alias.
--
-- THE REVERT IS DESIGNED WITH THE EFFECT (the Borrowed Power rule, v4.7.204: "a per-run boon
-- that mutates persistent state needs its revert designed before its effect"). The PRE-BOON floor
-- is saved once -- guarded so a second confirm (BOONS row after the claim, a mid-run re-latch)
-- cannot overwrite a real saved value with the boon's own 100 -- and restored on the confirmed
-- run end, mirroring `M.onRunEnd()`'s Borrowed Power branch exactly.
--
-- A MANUAL `bash floor` COMMAND ALWAYS WINS. If the user sets or clears the floor by hand while
-- the boon is held, `016_Rage_Floor.lua` drops the saved-for-boon bookkeeping -- so our own
-- revert never overwrites a choice the user made afterwards. Without that, a user typing
-- `bash floor off` mid-boon would find their floor mysteriously restored to the OLD value when
-- the run ended.
function ataxiaBasher_berserkersEdgeApply()
  if not ataxiaBasher then return end
  if not ataxiaBasher.rageFloorSavedForBerserkersEdge then
    ataxiaBasher.rageFloorPreBerserkersEdge = ataxiaBasher.rageFloor
    ataxiaBasher.rageFloorSavedForBerserkersEdge = true
  end
  ataxiaBasher.rageFloor = 100
end

function ataxiaBasher_berserkersEdgeRevert()
  if not (ataxiaBasher and ataxiaBasher.rageFloorSavedForBerserkersEdge) then return end
  ataxiaBasher.rageFloor = ataxiaBasher.rageFloorPreBerserkersEdge
  ataxiaBasher.rageFloorPreBerserkersEdge = nil
  ataxiaBasher.rageFloorSavedForBerserkersEdge = nil
end

-- Generic battlerage handler for the standard pattern:
-- With 2+ targets: try special -> small -> large (small/large wait while special is ready but
--   unaffordable: that is banking rage for the special).
-- With <2 targets: try small -> large -> special.
--
-- NEVER IDLE (v4.7.421, user: "We should be using all battle rage abilities if others (damage)
-- are on cooldown for every class"). The single-target branch used to stop after small and
-- large, so with both on cooldown the special (Serpent obliviate, Infernal, Pariah, Apostate,
-- Blue Dragon ...) never fired against one denizen however much rage sat there. It is the
-- last resort now: damage first, then whatever is off cooldown.
local function ataxiaBasher_standardBattlerage(class, specialRage, level, sp)
  local brData = ataxiaBasher.battlerage[class]
  if not brData then return "" end
  if not ataxiaBasher_brGlobalReady() then return "" end
  local rage = ataxia.vitals.rage
  local function can(slot, cost)
    return brData[slot] and not battleRage_Timers[slot] and ataxiaBasher_rageAfford(rage, cost)
  end
  local bigOk = (tonumber(level) or 0) > 35

  if ataxiaBasher_validTargets() >= 2 then
    if can("special", specialRage) then return brData.special..sp end
    if not battleRage_Timers.special and brData.special then return "" end
    if can("small", 14) then return brData.small..sp end
    if bigOk and can("large", 36) then return brData.large..sp end
  else
    if can("small", 14) then return brData.small..sp end
    if bigOk and can("large", 36) then return brData.large..sp end
    if can("special", specialRage) then return brData.special..sp end
  end
  return ""
end

-- Crowd-control battlerage for 3+ targets (Black Dragon dragonfear, Shaman invoke korkma).
-- Below 3 targets the special is the last resort after small and large (v4.7.421).
local function ataxiaBasher_crowdControlBattlerage(class, specialCmd, level, sp, smallRage, bigRage)
  local brData = ataxiaBasher.battlerage[class]
  if not brData then return "" end
  if not ataxiaBasher_brGlobalReady() then return "" end
  local rage = ataxia.vitals.rage
  local function can(slot, cost)
    return not battleRage_Timers[slot] and ataxiaBasher_rageAfford(rage, cost)
  end
  local bigOk = (tonumber(level) or 0) > 35

  if #stormhammerTargets >= 3 then
    if can("special", 29) then return specialCmd..sp end
    if not battleRage_Timers.special then return "" end
    if brData.small and can("small", 14) then return brData.small..sp end
    if brData.large and bigOk and can("large", 36) then return brData.large..sp end
  else
    if brData.small and can("small", smallRage) then return brData.small..sp end
    if brData.large and bigOk and can("large", bigRage) then return brData.large..sp end
    if can("special", 29) then return specialCmd..sp end
  end
  return ""
end

-- Bard battlerage. Bard is excluded from the global culling-blade check below and owns culling
-- here, so it fires at our own 36-rage threshold (not bigRage, which is 54 under rageraze) and
-- doesn't hit the global "culling available but unaffordable -> no battlerage" skip. Priority:
-- culling blade (reap, off cd + >=36) > charm 2nd denizen (2+ denizens, >=32) > trill target
-- (2+ denizens, >=28, off its ~42s cd) > howlslash (>=36) > moulinet (>=14).
-- Charm is intentionally not cooldown-gated (fires whenever eligible; self-limits on rage).
-- Global, like the other OWNED rotations (blademaster/monk/magi). It was the only one of that
-- group still file-local, which meant it could not be unit-tested at all -- and the cyclone
-- branch below is exactly the kind of conditional that wants a test.
-- SHADOW TEMPO (v4.7.241): "Increase the bonus damage when striking denizens from the back
-- position with bladedance attacks to 100%."
--
-- Bladedance already moves us around the target on its own -- "Your deadly dance carries you
-- with lethal promise to the blindspot", "carries you back around to face" -- so the BACK
-- position arrives and leaves without us choosing it. Doubling its bonus makes it worth
-- choosing: while we are behind the target, a battlerage spent moving us off it is a
-- battlerage that costs 100% of a swing.
--
-- So with the boon held AND the position live, the crowd abilities that reposition us yield to
-- plain damage. Gated on the boon -- without it the back bonus is small and the crowd
-- abilities are worth more.
-- Reads `bardtempo`, which the tempo triggers (tempo/001-004) have been maintaining all along
-- -- "back" / "front" / "side" straight off the bladedance lines. Inventing a second position
-- flag would have meant two sources of truth for one fact, and the one nobody looks at is the
-- one that goes stale.
-- Not `ataxiaBasher_bardBackBonus`: that is the SIZE of the bonus (002), a number and so always true.
-- Both had that name from v4.7.562 to v4.7.590, and the bard used neither charm nor trill.
function ataxiaBasher_bardDoubledBack()
  return ataxiaBasher_shadowTempo() and bardtempo == "back"
end

function ataxiaBasher_bardBattlerage(sp)
  local rage = ataxia.vitals.rage

  -- Culling blade first, above everything else: usage toggled on, off cooldown, >=36 rage.
  if ataxiaBasher.cullingBlade and not ataxiaTemp.bladeCooldown
     and gmcp.Room.Info.area ~= "the Fathomless Expanse of the World Tree" and ataxiaBasher_cullAfford(rage, 36) then
    return "reap "..target..sp
  end

  local twoPlus = ataxiaBasher_validTargets() >= 2  -- also refreshes stormhammerTargets
  -- SHADOW TEMPO (v4.7.241): while the boon is held AND we are actually behind the target, the
  -- back-position bonus is 100% -- a doubled swing. `charm` and `trill` are the two abilities
  -- here that reposition us, so spending one now trades a doubled swing for a crowd effect.
  -- Yield to plain damage while the bonus is live; everything else about the rotation is
  -- unchanged, and without the boon this is inert.
  local backBonus = ataxiaBasher_bardDoubledBack()
  if not backBonus and twoPlus and ataxiaBasher_rageAfford(rage, 32) then
    return "play charm at "..(stormhammerTargets[2] or target)..sp
  elseif not backBonus and twoPlus and ataxiaBasher_rageAfford(rage, 28) and not battleRage_Timers.special then
    return "play trill at "..target..sp
  end

  -- CYCLONE on a mob carrying STUN or CLUMSY (user, 2026-08-04). Same shape as Runewarden's
  -- Etch and Blademaster's Headstrike: an ability that CASHES IN an affliction already on the
  -- denizen, so it outranks generic damage but yields to the crowd abilities above -- charm
  -- takes a mob out of the fight entirely, which beats a bonus on one.
  --
  -- Both afflictions come from our own kit and are already tracked per-denizen
  -- (`ataxiaBasher_BR_AFFS`: stun 4s from Daze-likes, clumsy 7s from Mind Scramble), so this
  -- reads the same denizen-state layer every other exploit uses and is PvP-inert via the
  -- numeric-id guard inside dsHasAff.
  --
  -- THREE VALUES BELOW ARE NOT CONFIRMED and are settings rather than constants, because
  -- guessing them silently is how dead config gets written:
  --   * the COMMAND. Bard battlerages in this rotation split between bare verbs (howlslash,
  --     moulinet) and `play <x> at <t>` (charm, trill); which family cyclone belongs to has
  --     not been observed. Default is the bare form.
  --   * the RAGE cost, defaulted to 25 -- the tier every other affliction-cashing battlerage
  --     in this package costs (Headstrike 25, Etch 25, Firefall 25).
  --   * the COOLDOWN, defaulted to 23s, the same tier. Tracked as a send-side TIMESTAMP
  --     because no fire line has been captured; a stale timestamp merely expires, whereas a
  --     stuck timer id would skip the ability forever.
  -- If the command is wrong the game answers with syntax help -- and highlighting/042 now
  -- makes exactly that loud, so this will announce itself rather than failing silently.
  local hasAff = ataxiaBasher_dsHasAff
    and (ataxiaBasher_dsHasAff(target, "stun") or ataxiaBasher_dsHasAff(target, "clumsy"))
  if hasAff and ataxiaBasher_rageAfford(rage, tonumber(ataxiaBasher.bardCycloneRage) or 25)
     and getEpoch() >= (ataxiaTemp.bardCycloneAt or 0) then
    ataxiaTemp.bardCycloneAt = getEpoch() + ataxiaBasher_brCd(tonumber(ataxiaBasher.bardCycloneCd) or 23)
    local cmd = ataxiaBasher.bardCycloneCmd or "cyclone"
    return cmd.." "..target..sp
  end

  if ataxiaBasher_rageAfford(rage, 36) and not battleRage_Timers.large then
    return "howlslash "..target..sp
  elseif ataxiaBasher_rageAfford(rage, 14) and not battleRage_Timers.small then
    return "moulinet "..target..sp
  end
  return ""
end

-- Blademaster owns its own battlerage (like Bard), so it is EXCLUDED from the global
-- culling check in assembleBattlerage and drives culling here. Two goals: (1) actually
-- SPEND rage -- the shared standardBattlerage stranded it (culling suppressed the class
-- rotation below bigRage; small/large were gated behind special being on cooldown), and
-- (2) cash afflictions in for BONUS DAMAGE. Config (get_Battlerage, Blademaster):
--   small = leapstrike (14r/16s)   large = spinslash (36r/23s)   special = shin daze (26r/33s, stun)
--   specialuse = strike ... head (Headstrike, 25r/23s -- BONUS vs reckless/feared)   raze = shin shatter
-- Cooldowns for small/large/special come from the shared battleRage_Timers (triggers
-- 330/331/332 match the fire lines); Headstrike has no fire-line trigger so we use an
-- optimistic client-side timer. Priority (spend the highest value that's affordable and
-- off cooldown, so rage never idles):
--   1. Culling reap (AoE finisher)   2. Headstrike while target is reckless/feared (bonus)
--   3. Spinslash (big)   4. Leapstrike (filler)   5. Daze (spend surplus + stun/mitigate)
function ataxiaBasher_blademasterBattlerage(sp)
  local br = ataxiaBasher.battlerage and ataxiaBasher.battlerage["Blademaster"]
  if not br or type(target) ~= "number" then return "" end
  -- Global ~1s battlerage cooldown (after ANY BR ability): queuing another BR while it is
  -- up gets it rejected ("You must wait a short time...") and that cycle's rage goes unspent,
  -- so skip BR until it clears. TIMESTAMP -> reload-safe (a stale value just expires, never
  -- strands). Armed below on our own fire AND by the reactive "must wait" trigger (which also
  -- catches BR abilities fired outside this function, e.g. a shielded shin-shatter).
  if getEpoch() < (ataxiaTemp.brGlobalReadyAt or 0) then return "" end
  local rage = ataxia.vitals.rage or 0

  local function choose()
    local inMnem = ataxiaBasher.inMnemosyne == true
    -- Control-first denizens (v4.7.198, user: "a manifested nightmare -- use as many
    -- battlerages that slow their attacks down as possible"). This mob's own attacks ARE
    -- the threat, so every battlerage that takes its balance away outranks every battlerage
    -- that deals damage. Strictly stronger than the `inMnem` rule, which promotes only the
    -- single best hit-preventer; see ataxiaBasher_controlFirst.
    local ctrl = (ataxiaBasher_controlFirst and ataxiaBasher_controlFirst()) or false

    -- 1. Culling reap -- AoE; clearing the room is itself the best mitigation. (Owned here;
    -- Blademaster is excluded from the shared culling check.)
    if ataxiaBasher.cullingBlade and not ataxiaTemp.bladeCooldown
       and gmcp.Room.Info.area ~= "the Fathomless Expanse of the World Tree"
       and ataxiaBasher_cullAfford(rage, 36) then
      return "reap "..target..sp
    end

    -- 2. In Mnemosyne (no-flee, dangerous), HIT-PREVENTION beats damage: Daze -> Stun (mob does
    -- nothing 4s). Blademaster's only hit-prevention affliction (Amnesia/Aeon/Clumsy belong to
    -- other classes). Uses the shared `special` cooldown (tracked by trigger 332).
    if (inMnem or ctrl) and br.special and not battleRage_Timers.special and ataxiaBasher_rageAfford(rage, 26) then return br.special..sp end

    -- 2b. Control-first only: Nerveslash -> Weakness (mob deals 66% damage for 7s) ALSO beats
    -- damage here. Deliberately not folded into the `inMnem` rule above: that ordering was
    -- tuned in-game (Daze already fires at its cooldown ceiling, and starving the cheaper
    -- abilities to feed it lost damage for no mitigation), so it is left exactly as measured.
    if ctrl and br.specialafflict and ataxiaBasher_rageAfford(rage, 22)
       and getEpoch() >= (ataxiaTemp.bmNerveslashReadyAt or 0) then
      ataxiaTemp.bmNerveslashReadyAt = getEpoch() + 31
      return br.specialafflict..sp
    end

    -- 3. Damage battlerages: Headstrike (bonus damage on a reckless/feared target) then Spinslash.
    -- Timestamp cooldowns (reload-safe -- a stale timestamp just expires; a stuck timer id would
    -- skip the ability forever); Headstrike/Nerveslash have no fire-line trigger to track them.
    if br.specialuse and ataxiaBasher_rageAfford(rage, 25) and getEpoch() >= (ataxiaTemp.bmHeadstrikeReadyAt or 0)
       and ataxiaBasher_dsExploit and ataxiaBasher_dsExploit(target) == "headstrike" then
      ataxiaTemp.bmHeadstrikeReadyAt = getEpoch() + 23
      return br.specialuse..sp
    end
    if br.large and not battleRage_Timers.large and ataxiaBasher_rageAfford(rage, 36) then return br.large..sp end -- Spinslash

    -- 4. Other afflictions: Daze -> Stun when NOT in Mnemosyne (spends surplus + still mitigates),
    -- and Nerveslash -> Weakness (mob deals 66% damage for 7s). In Mnemosyne, Daze is checked at
    -- tier 2 and fires near its cooldown ceiling on its own -- no need to starve the cheaper
    -- abilities to feed it (verified in-game: Daze fires ~every 33s regardless).
    if not (inMnem or ctrl) and br.special and not battleRage_Timers.special and ataxiaBasher_rageAfford(rage, 26) then return br.special..sp end
    if br.specialafflict and ataxiaBasher_rageAfford(rage, 22) and getEpoch() >= (ataxiaTemp.bmNerveslashReadyAt or 0) then
      ataxiaTemp.bmNerveslashReadyAt = getEpoch() + 31
      return br.specialafflict..sp -- Nerveslash (Weakness)
    end

    -- 5. Small damage: Leapstrike (cheap filler -- spends whatever rage is left, so it never idles).
    if br.small and not battleRage_Timers.small and ataxiaBasher_rageAfford(rage, 14) then return br.small..sp end
    return ""
  end

  local cmd = choose()
  if cmd ~= "" then ataxiaBasher_brSent() end -- arm the ~1s global cooldown, spend any free charge
  return cmd
end

-- Monk battlerage. Kit (AB BATTLERAGE): Spinningbackfist SBP 14 (damage), Scramble MIND
-- SCRAMBLE 22 (Clumsy), Splinterkick SPK 17 (shield break), Mindblast MIND BLAST 25
-- (conditional damage), Ripplestrike RPST 25 (Inhibit), Tornadokick TNK 36 (damage).
--
-- Priority:
--  1. RIPPLESTRIKE -> Inhibit, but ONLY where healing is actually happening. Inhibit stops a
--     denizen healing, so it is dead rage against a mob that never heals -- and gold against
--     the "Sanguine Restoration" affix ("Pools of blood shall heal nearby denizens."). Also
--     fires on a denizen flagged as a healer. Skipped once the mob already has Inhibit.
--  2. Damage: TNK (large) then SBP (small filler), so rage never idles.
--  3. SCRAMBLE -> Clumsy (mob misses 33%) with surplus rage; mitigation on the no-flee climb.
--
-- MIND BLAST is deliberately NOT prioritised: its bonus wants Weakness or Sensitivity, and
-- NOTHING in Monk's own kit applies either (Scramble = Clumsy, Ripplestrike = Inhibit), so it
-- is only a flat 25-rage hit unless a boon/groupmate supplied one. SPK is never used: both
-- specs break shields free (shatter / rhk) -- see ataxiaBasher_monkBashing2.
function ataxiaBasher_monkBattlerage(sp)
  local br = ataxiaBasher.battlerage and ataxiaBasher.battlerage["Monk"]
  if not br or type(target) ~= "number" then return "" end
  local rage = ataxia.vitals.rage or 0

  -- Healing to shut down? The ripple's affix, or this specific denizen being a known healer.
  local healing = false
  local mnem = ataxia.mnemosyne
  if mnem and mnem.hasAffix and ataxiaBasher.inMnemosyne and mnem.hasAffix("Sanguine Restoration") then
    healing = true
  elseif ataxiaBasher.healerDenizens and ataxia.denizensHere then
    local name = ataxia.denizensHere[target]
    if type(name) == "string" then
      for k in pairs(ataxiaBasher.healerDenizens) do
        if name:lower():find(tostring(k):lower(), 1, true) then healing = true break end
      end
    end
  end

  -- 1. Inhibit the healing (skip if already inhibited -- dsHasAff lazily expires).
  -- The cooldown is a reload-safe TIMESTAMP stamped by trigger 023 from the REAL fire-line.
  -- It cannot use battleRage_Timers.specialafflict: nothing ever sets that (330/331/332 cover
  -- only small/large/special), so gating on it never blocks and we would re-fire Ripplestrike
  -- on every attack while healing was up, burning rage against a 27s cooldown we cannot see.
  if healing and br.specialafflict and ataxiaBasher_rageAfford(rage, 25)
     and getEpoch() >= (ataxiaTemp.monkRipplestrikeReadyAt or 0) then
    local already = ataxiaBasher_dsHasAff and ataxiaBasher_dsHasAff(target, "inhibit")
    if not already then return br.specialafflict..sp end
  end

  -- 2. Damage, biggest affordable first.
  if br.large and not battleRage_Timers.large and ataxiaBasher_rageAfford(rage, 36) then return br.large..sp end
  if br.small and not battleRage_Timers.small and ataxiaBasher_rageAfford(rage, 14) then return br.small..sp end

  -- 3. Surplus -> Clumsy (hit-prevention).
  if br.special and not battleRage_Timers.special and ataxiaBasher_rageAfford(rage, 22) then return br.special..sp end
  return ""
end

-- Magi battlerage. Kit (AB BATTLERAGE): Windlash 14 (damage), Dilation 35 (Aeon -- mob 66%
-- speed), Disintegrate 17 (DENIZEN shield break), Squeeze 36 (damage), Firefall 25 (conditional
-- -- bonus vs a clumsy/reckless target), Stormbolt 25 (Sensitivity -- +33% damage taken). Config
-- (get_Battlerage, Magi): small=windlash large=squeeze special=dilation specialafflict=stormbolt
-- specialuse=firefall raze=disintegrate.
--
-- Magi OWNS culling (excluded from the shared check, like Bard/Blademaster). Priority -- spend
-- the highest value that's affordable and off cooldown, so rage never idles:
--   1. Culling reap (>=36, AoE finisher)
--   2. In Mnemosyne: Dilation -> Aeon (mob slower -- mitigation on the no-flee climb)
--   3. Firefall on a clumsy/reckless target (bonus damage, from ANY source)
--   4. Stormbolt -> Sensitivity when not yet sensitive (sets up the burst)
--   5. Squeeze (big damage -- lands harder while the Sensitivity from 4 is up)
--   6. Dilation (surplus, outside Mnemosyne)
--   7. Windlash (cheap filler)
-- Disintegrate is NEVER fired: magiBashing casts the free `erode` shield strip when shielded,
-- so 17 rage on Disintegrate is the worse trade (the Monk shatter-over-spk rule).
--
-- Cooldowns (from AB BATTLERAGE): Windlash 16s, Dilation 35s, Squeeze 23s, Firefall 23s,
-- Stormbolt 27s. Squeeze uses the shared battleRage_Timers.large (trigger 331 tracks "vice-like
-- squeeze"). The rest have NO fire-line trigger (not in 330/332), so they use reload-safe
-- TIMESTAMPS (ataxiaTemp.magi*ReadyAt). Dilation/Stormbolt ALSO gate on their affliction
-- (Aeon via trigger 015 / Sensitivity -- no capture yet) so they skip when the aff is already up
-- from another source (a boon/groupmate). Cast syntax confirmed vs AB: all `cast X at <t>`
-- except Squeeze (`cast squeeze <t>`, no "at").
function ataxiaBasher_magiBattlerage(sp)
  local br = ataxiaBasher.battlerage and ataxiaBasher.battlerage["Magi"]
  if not br or type(target) ~= "number" then return "" end
  -- Global ~1s battlerage cooldown (as Blademaster): skip while it's up so a queued BR isn't
  -- rejected and its rage wasted. Reload-safe timestamp; armed below on our own fire.
  if getEpoch() < (ataxiaTemp.brGlobalReadyAt or 0) then return "" end
  local rage = ataxia.vitals.rage or 0
  local function has(a) return ataxiaBasher_dsHasAff and ataxiaBasher_dsHasAff(target, a) end

  local function choose()
    local inMnem = ataxiaBasher.inMnemosyne == true
    -- Control-first denizens (v4.7.198, user: "a manifested nightmare -- use as many
    -- battlerages that slow their attacks down as possible"). This mob's own attacks ARE
    -- the threat, so every battlerage that takes its balance away outranks every battlerage
    -- that deals damage. Strictly stronger than the `inMnem` rule, which promotes only the
    -- single best hit-preventer; see ataxiaBasher_controlFirst.
    local ctrl = (ataxiaBasher_controlFirst and ataxiaBasher_controlFirst()) or false

    -- 1. Culling reap (owned here; Magi is excluded from the shared culling check).
    if ataxiaBasher.cullingBlade and not ataxiaTemp.bladeCooldown
       and gmcp.Room.Info.area ~= "the Fathomless Expanse of the World Tree"
       and ataxiaBasher_cullAfford(rage, 36) then
      return "reap "..target..sp
    end

    -- 2. Mnemosyne mitigation: Dilation -> Aeon (mob attacks slower). Gate on the aff (no
    -- fire-line cooldown for special) + a short in-flight bridge until the Aeon line lands.
    if (inMnem or ctrl) and br.special and ataxiaBasher_rageAfford(rage, 35) and not has("aeon")
       and getEpoch() >= (ataxiaTemp.magiDilationReadyAt or 0) then
      ataxiaTemp.magiDilationReadyAt = getEpoch() + 35 -- Dilation cd (AB); aff-gate (015) also skips if aeon up
      return br.special..sp
    end

    -- 3. Firefall: bonus damage on a clumsy/reckless target (from ANY source -- Magi's own kit
    -- applies neither, so this only fires off a boon/groupmate). ESTIMATED cooldown.
    if br.specialuse and ataxiaBasher_rageAfford(rage, 25) and getEpoch() >= (ataxiaTemp.magiFirefallReadyAt or 0)
       and (has("clumsy") or has("recklessness")) then
      ataxiaTemp.magiFirefallReadyAt = getEpoch() + 23 -- Firefall cooldown (AB)
      return br.specialuse..sp
    end

    -- 4. Stormbolt -> Sensitivity (+33% dmg taken), when not already sensitive -- sets up Squeeze.
    -- Same aff-gate + bridge as Dilation (prevents re-casting before the Sensitivity line lands).
    if br.specialafflict and ataxiaBasher_rageAfford(rage, 25) and not has("sensitivity")
       and getEpoch() >= (ataxiaTemp.magiStormboltReadyAt or 0) then
      ataxiaTemp.magiStormboltReadyAt = getEpoch() + 27 -- Stormbolt cooldown (AB); no Sensitivity capture yet
      return br.specialafflict..sp
    end

    -- 5. Squeeze (big damage; hits harder while Sensitivity is up). Real cooldown via 331.
    if br.large and not battleRage_Timers.large and ataxiaBasher_rageAfford(rage, 36) then return br.large..sp end

    -- 6. Dilation surplus outside Mnemosyne (spend + Aeon).
    if not (inMnem or ctrl) and br.special and ataxiaBasher_rageAfford(rage, 35) and not has("aeon")
       and getEpoch() >= (ataxiaTemp.magiDilationReadyAt or 0) then
      ataxiaTemp.magiDilationReadyAt = getEpoch() + 35 -- Dilation cd (AB); aff-gate (015) also skips if aeon up
      return br.special..sp
    end

    -- 7. Windlash (cheap filler -- spends whatever rage is left). 16s cooldown, untracked (not
    -- in 330), so a timestamp -- else it re-fires a doomed cast every prompt for 16s.
    if br.small and ataxiaBasher_rageAfford(rage, 14) and getEpoch() >= (ataxiaTemp.magiWindlashReadyAt or 0) then
      ataxiaTemp.magiWindlashReadyAt = getEpoch() + 16
      return br.small..sp
    end
    return ""
  end

  local cmd = choose()
  if cmd ~= "" then ataxiaBasher_brSent() end -- arm the ~1s global cooldown, spend any free charge
  return cmd
end

-- Bloodboil is Magi's ACTIVE self-cure (Elementalism main skill: 75 mana, BASE 4.00 s equilibrium, ours
-- about 3.4 s; clears one affliction, two with major Fire+Water resonance). It is NOT a battlerage -- it
-- takes the equilibrium slot in magiBashing, same as the staff bash (see 002_Class_Bashing). Two
-- independent reasons to fire; everything read here is nil-guarded so the predicate is reload-safe:
--   HEAL -- the Hot Springs boon (ataxiaBasher_magiHotSpringsHeal, below).
--   CURE -- the class-cure rule (v4.7.484, can(x)/003): 3 afflictions that a random cure can take.
--           Until v4.7.484 it also waited for our tree tattoo to be down.
-- Skipped under haemophilia (the cast just fails) and when mana can't cover the 75.
-- The second value names the branch that fired ("heal" or "cure") and the third its reason, for the
-- ladder's decision log (basher/002); a caller that reads only the first value is unchanged.
function ataxiaBasher_magiShouldBloodboil()
  if gmcp.Char.Status.class ~= "Magi" then return false, nil, "not a Magi" end
  local affs = ataxia.afflictions or {}
  if affs.haemophilia then return false, nil, "haemophilia: the cast fails" end
  local mp = tonumber(ataxia.vitals and ataxia.vitals.mp) or 0
  if mp < 75 then return false, nil, "mana " .. mp .. " is below the 75 a bloodboil costs" end

  -- HEAL. The predicate's clock is the game's run line (trigger magi_offense_tracking/031), which comes
  -- when the queued cast RAN. So it cannot turn this branch off while the cast still waits in the
  -- queue: the round is rebuilt and re-queued with `queue addclearfull` on every prompt, and it keeps
  -- sending the same command until the cast runs. (A clock stamped when the round is BUILT would let
  -- the next round's addclearfull replace the waiting cast; that is why this branch had no clock.)
  local heal, healWhy = ataxiaBasher_magiHotSpringsHeal()
  if heal then return true, "heal", healWhy end

  -- CURE: the shared rule. It reads activeCureUsed, so a cure on cooldown no longer costs the round.
  if ataxia.afflictions and ataxia_loadCureReady and ataxia_loadCureReady() then
    return true, "cure", "the class cure: 3 or more afflictions a random cure can take"
  end

  return false, nil, "no heal (" .. tostring(healWhy) .. ") and no class cure due"
end

-- ============================================================================
-- THE HOT SPRINGS HEAL (Mnemosyne boon, 2026-11-29)
-- ============================================================================
-- Boon: "Casting bloodboil heals you for 25% of your maximum health and restore 5% of your willpower.
-- This effect has a 30 seconds cooldown before it can trigger again." (kb/raw/live/
-- hot_springs_boon_2026-11-29.txt). User: "When having this boon we should be using this in all
-- situations that we can because of how powerful that is".
--
-- ONE predicate, read by every site that casts it: the ladder (basher/002, through
-- magiShouldBloodboil), the reflection stand's hold (ataxiaBasher_assembleAttack), the kite in the air
-- and in the next room (mnemosyne/018), the swarm's recovery and funnel wait (009), and the cleared
-- room before the sweep walks on (008). The rule:
--   * the boon (magiHotSprings), a Magi, no haemophilia, 75 mana;
--   * bloodboil has its OWN cooldown: while ataxiaTemp.activeCureUsed is set (trigger curing_bals/006 on
--     the cast line, cleared by 007 "You may boil your blood once again."; 008 sets it on the refusal
--     "You have not recovered enough to boil your blood again as of yet.", CAPTURED
--     kb/raw/live/reflection_greater_elemental_2026-11-29.txt) the game would refuse it -> no;
--   * the heal's 30 s clock: from ataxiaTemp.hotSpringsHealAt when the heal line has been seen this
--     session (trigger magi_offense_tracking/033, "Warmth floods your veins, lifting the pain that plagues
--     you in body and mind.": INFERRED to be the heal line, by its position and wording, not confirmed);
--     otherwise from ataxiaTemp.bloodboilCastAt (trigger 006, the first-person cast line "You summon
--     spirits of fire to burn off that which afflicts you.", CAPTURED). Under 30 s -> no: the heal
--     cannot trigger, so 3.4 s of equilibrium buys only a cure;
--   * health under `magiHotSpringsFloor` (60) -> yes: the old rule, kept as the floor, so the heal
--     still works if neither line ever matches;
--   * health at or under `magiHotSpringsAt` (75; the heal is 25%, so none of it is wasted) -> yes ONLY
--     when the clock is proven this session (either stamp exists): without that, a pattern that never
--     matches would cast every round between 60 and 75.
-- Willpower alone never casts it: 5% willpower is not worth 3.4 s of equilibrium in a fight.
-- Settings on the saved ataxiaBasher with `or` defaults (new keys, so no migration).
-- Returns true/false and the reason. Side-effect free.
function ataxiaBasher_magiHotSpringsCfg()
  local b = ataxiaBasher or {}
  return { at = tonumber(b.magiHotSpringsAt) or 75, floor = tonumber(b.magiHotSpringsFloor) or 60 }
end

function ataxiaBasher_magiHotSpringsHeal()
  if not magiHotSprings then return false, "no Hot Springs boon" end
  local cls = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  if cls ~= "Magi" then return false, "not a Magi" end
  local affs = (ataxia and ataxia.afflictions) or {}
  if affs.haemophilia then return false, "haemophilia: the cast fails" end
  local v = (ataxia and ataxia.vitals) or {}
  local mp = tonumber(v.mp) or 0
  if mp < 75 then return false, "mana " .. mp .. " is below the 75 a bloodboil costs" end
  if ataxiaTemp and ataxiaTemp.activeCureUsed then
    return false, "bloodboil is on its own cooldown: the game would refuse it"
  end
  local nowT = (getEpoch and getEpoch()) or os.time()
  local healAt = tonumber(ataxiaTemp and ataxiaTemp.hotSpringsHealAt)
  local castAt = healAt or tonumber(ataxiaTemp and ataxiaTemp.bloodboilCastAt)
  local clockSrc = healAt and "heal line" or "cast line"
  if castAt and nowT - castAt >= 0 and nowT - castAt < 30 then
    return false, string.format("the heal's 30 s clock (from the %s): %.0f s left", clockSrc, 30 - (nowT - castAt))
  end
  local c = ataxiaBasher_magiHotSpringsCfg()
  -- HIDDEN HEALTH (2026-12-04, basher/018). Reckless, v.hpp reads 100 (kb/afflictions/README.md,
  -- "Recklessness hides our health", CONFIRMED): in ripple 45 the rows skipped it with "health 100% is
  -- above 75%" (11 of them in kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt). The estimate is read
  -- instead, and, because it is a guess, the heal is also due whenever we fought or burned in the last
  -- 30 s (user, 2026-11-29: "we should be using this in all situations that we can"). The clock and
  -- the cooldown above still refuse.
  local hidden = ataxia_healthHidden and ataxia_healthHidden()
  local hp = (ataxiaBasher_safeHpp and ataxiaBasher_safeHpp()) or tonumber(v.hpp) or 100
  if hidden then
    local T = ataxiaTemp or {}
    local lastHit = math.max(tonumber(bashStats and bashStats.lastDamageAt) or -1e9, tonumber(T.infernoLineAt) or -1e9)
    if nowT - lastHit <= 30 then
      return true, "health is hidden (" .. hidden .. "; estimate " .. tostring(hp)
        .. "%), and we fought or burned in the last 30 s: the Hot Springs heal"
    end
  end
  if hp < c.floor then return true, "health " .. hp .. "% is under " .. c.floor .. "%: the Hot Springs heal" end
  if hp <= c.at then
    if castAt then
      return true, "health " .. hp .. "% is at or under " .. c.at .. "% (no heal wasted), the heal's clock is up"
    end
    return false, "health " .. hp .. "% is at or under " .. c.at .. "%, but the heal's clock is not proven yet"
      .. " (no bloodboil cast line or heal line seen this session): only under " .. c.floor .. "%"
  end
  return false, "health " .. hp .. "% is above " .. c.at .. "%"
end

-- BLOODBOIL OUTSIDE THE ROUND: a site where our equilibrium would otherwise idle (the reflection
-- stand's hold, the kite in the air or in the next room, the swarm's recovery and funnel wait, a
-- cleared room before the sweep walks on). Sent only when balance and equilibrium are both up and
-- nothing the spell refuses binds us, so the entry runs at once ("Added ...", then "Running queued eq
-- command: CAST BLOODBOIL": the shape of the captured TOUCH SHIELD probe, kb/raw/live/
-- shield-touch-prone_2026-11-24.txt rows 22-23), and no later `queue addclearfull` round can delete
-- it. ONE queue entry in the `eq` queue: never a `;` chain (Mudlet splits it), and not `free`, whose
-- `addclear` would delete a queued `lvmove` step or fly. A send-side stamp (`bloodboilSentAt`,
-- BOIL_RESEND) stops a second send before gmcp shows the equilibrium spent: this is a direct send once
-- per look, not a re-queued round (.claude/AGENTS.md, "decides between a HOLD and a REPLAY"). `site`
-- names the caller for the decision log. Returns true and the reason, or false and why not. With no
-- boon, or the predicate false, nothing is sent and the caller goes on unchanged.
local BOIL_RESEND = 2 -- seconds: longer than a gmcp round trip, shorter than our 3.4 s equilibrium
local BOIL_BLOCKS = { "paralysis", "entangled", "webbed", "transfixation", "impaled", "bound", "stun",
  "aeon", "unconsciousness", "asleep", "sleeping" }
function ataxiaBasher_magiHotSpringsCast(site)
  local ok, why = ataxiaBasher_magiHotSpringsHeal()
  if not ok then return false, why end
  local gv = gmcp and gmcp.Char and gmcp.Char.Vitals
  if type(gv) ~= "table" or tostring(gv.eq) ~= "1" then return false, "off equilibrium" end
  if tostring(gv.bal) ~= "1" then return false, "off balance" end
  local affs = (ataxia and ataxia.afflictions) or {}
  for _, a in ipairs(BOIL_BLOCKS) do
    if affs[a] then return false, a .. ": no cast" end
  end
  -- NOTHING SPENDS THE EQUILIBRIUM WHILE AN ESCAPE WAITS (2026-11-30, the Dyissan death: a 3.12 s
  -- bloodboil took it 2.5 s before the death, with the shield and the tumble both waiting for it).
  -- Every Hot Springs site comes through here, so the one predicate (mnemosyne/009) gates all five.
  if ataxia_escapeOwnsEq then
    local okE, owns, ownWhy = pcall(ataxia_escapeOwnsEq)
    if okE and owns then return false, "the escape owns the equilibrium: " .. tostring(ownWhy) end
  end
  ataxiaTemp = ataxiaTemp or {}
  local nowT = (getEpoch and getEpoch()) or os.time()
  local sentAt = tonumber(ataxiaTemp.bloodboilSentAt)
  if sentAt and nowT - sentAt >= 0 and nowT - sentAt < BOIL_RESEND then
    return false, string.format("a bloodboil was sent %.1f s ago", nowT - sentAt)
  end
  -- The wield rule rides the same queued line (basher/002 ataxiaBasher_magiWield).
  local wieldB = ataxiaBasher_magiWield and ataxiaBasher_magiWield(ataxia.settings.separator) or ""
  send("queue addclear eq " .. wieldB .. "cast bloodboil")
  ataxiaTemp.bloodboilSentAt = nowT
  whyDecide("bloodboil", "cast", "%s: %s", tostring(site or "?"), tostring(why))
  return true, why
end

-- Was a bloodboil sent at or after `since`, and has gmcp not yet shown its equilibrium spent? For a
-- site that must wait for the cast before it moves: true while the send is under BOIL_RESEND old and
-- gmcp still shows the equilibrium up. After that the caller's own equilibrium test (S._moveAble)
-- waits for the equilibrium to come back.
function ataxiaBasher_magiBloodboilPending(since)
  local sentAt = tonumber(ataxiaTemp and ataxiaTemp.bloodboilSentAt)
  if not sentAt or sentAt < (tonumber(since) or 0) then return false end
  local nowT = (getEpoch and getEpoch()) or os.time()
  if nowT - sentAt < 0 or nowT - sentAt >= BOIL_RESEND then return false end
  local gv = gmcp and gmcp.Char and gmcp.Char.Vitals
  return type(gv) == "table" and tostring(gv.eq) == "1"
end

function ataxiaBasher_assembleBattlerage()
	local command = ""
	local class = gmcp.Char.Status.class:title():gsub(" Lady", ""):gsub(" Lord", "")
	local level = tonumber(string.match(gmcp.Char.Status.level, "%d+ "))
	local sp = ataxia.settings.separator

	local bigRage = (ataxiaBasher.rageraze and 54 or 36)
	local smallRage = (ataxiaBasher.rageraze and 34 or 16)

	-- Mob health-based rage conservation: skip rage abilities if mob is nearly dead
	-- Set ataxiaBasher.rageConserveThreshold (e.g., 15) to enable.
	-- Culling Blade (reap) is exempt since it's a finisher.
	if ataxiaBasher.rageConserveThreshold then
		-- Extra parens truncate gsub's second return (the substitution COUNT): without
		-- them tonumber(str, count) reads count as a BASE -> "base out of range" error
		-- on every prompt, killing the whole attack dispatch (live Psion failure).
		local mobhp = tonumber(((gmcp.IRE.Target.Info.hpperc or "100"):gsub("%%", ""))) or 100
		if mobhp > 0 and mobhp <= ataxiaBasher.rageConserveThreshold then
			return ""
		end
	end

	-- Culling Blade check (applies before class-specific logic). Bard/Blademaster/Magi/
	-- Psion/Depthswalker/Runewarden are excluded -- they own culling inside their own battlerage
	-- functions so it fires at 36 rage, not bigRage (54 under rageraze), and their whole
	-- rotation isn't suppressed below bigRage. (Depthswalker, v4.7.142: this branch WAS
	-- the DW dead-rotation -- with culling on it returned "" every round below 36/54 rage,
	-- so shadow drain and shadow lash never fired. Its fire-lines were fine; this was.) (Psion's old branch here gated Barbedblade/Whirlwind
	-- behind battleRage_Timers.special, which triggers 330-332 NEVER set for Psion --
	-- the rotation was Regrowth-only; ataxiaBasher_psionBattlerage in 002 replaces it
	-- with timer-free send-side cooldown stamps.)
	if ataxiaBasher.cullingBlade and not ataxiaTemp.bladeCooldown
		and gmcp.Room.Info.area ~= "the Fathomless Expanse of the World Tree"
		and gmcp.Char.Status.class ~= "Bard" and gmcp.Char.Status.class ~= "Blademaster"
		and gmcp.Char.Status.class ~= "Magi" and gmcp.Char.Status.class ~= "Psion"
		and gmcp.Char.Status.class ~= "Depthswalker"
		and gmcp.Char.Status.class ~= "Runewarden" then
		-- Rage-Fuelled reaches this branch too (v4.7.193, Codex). The seven OWNED culling
		-- gates got `or ataxiaBasher_brFree()` in v4.7.179; this SHARED one -- the branch
		-- every class that does not own a rotation actually runs -- was not among them,
		-- because it compares raw rage rather than going through ataxiaBasher_rageAfford.
		-- So the majority of classes banked a free charge and then declined the single
		-- best thing to spend it on: a free AoE execute. The charge was not lost (it stays
		-- banked), it was spent on a cheaper battlerage further down this function instead.
		if ataxiaBasher_brGlobalReady() and ataxiaBasher_cullAfford(ataxia.vitals.rage, bigRage) then
			command = command.."reap "..target..sp
		end
	-- Black Dragon: dragonfear on 3rd target when 3+ mobs present
	elseif gmcp.Char.Status.class == "Black Dragon" then
		local specialCmd = " dragonfear "..(stormhammerTargets[3] or target)
		command = ataxiaBasher_crowdControlBattlerage(class, specialCmd, level, sp, smallRage, bigRage)
	-- Shaman: invoke korkma on 3rd target when 3+ mobs present
	elseif gmcp.Char.Status.class == "Shaman" then
		local specialCmd = " invoke korkma "..(stormhammerTargets[3] or target)
		command = ataxiaBasher_crowdControlBattlerage(class, specialCmd, level, sp, smallRage, bigRage)
	-- Bard: charm (2+ denizens, >=32) -> trill (2+ denizens, >=28) -> howlslash (>=36) -> moulinet (>=14)
	elseif gmcp.Char.Status.class == "Bard" then
		command = ataxiaBasher_bardBattlerage(sp)
	-- Blademaster: owns culling; spends rage by value so it never idles; cashes in a
	-- reckless/feared target with Headstrike for bonus damage (see ataxiaBasher_blademasterBattlerage)
	elseif gmcp.Char.Status.class == "Blademaster" then
		command = ataxiaBasher_blademasterBattlerage(sp)

	-- Monk owns its rotation so Ripplestrike -> Inhibit can be spent where healing is actually
	-- happening (the "Sanguine Restoration" affix / known healer denizens) instead of never --
	-- standardBattlerage only ever fires small/large/special, so rpst was dead config.
	elseif gmcp.Char.Status.class == "Monk" then
		command = ataxiaBasher_monkBattlerage(sp)

	-- Magi owns its rotation (excluded from the shared culling check): completes its kit
	-- (Stormbolt/Firefall/Disintegrate were dead config under standardBattlerage), owns culling,
	-- and runs the Stormbolt->Sensitivity->Squeeze combo. See ataxiaBasher_magiBattlerage.
	elseif gmcp.Char.Status.class == "Magi" then
		command = ataxiaBasher_magiBattlerage(sp)
	-- Standard pattern: check if class has a known specialRage threshold
	elseif ataxiaBasher_specialRageThresholds[class] then
		command = ataxiaBasher_standardBattlerage(class, ataxiaBasher_specialRageThresholds[class], level, sp)
	-- Fallback for unknown classes: just use small/large
	elseif ataxiaBasher.battlerage[class] and ataxiaBasher_brGlobalReady() then
		local br = ataxiaBasher.battlerage[class]
		if br.small and not battleRage_Timers.small and ataxiaBasher_rageAfford(ataxia.vitals.rage, smallRage) then
			command = br.small..sp
		elseif br.large and not battleRage_Timers.large and ataxiaBasher_rageAfford(ataxia.vitals.rage, bigRage) and level > 35 then
			command = br.large..sp
		elseif br.special and not battleRage_Timers.special and ataxiaBasher_rageAfford(ataxia.vitals.rage, bigRage) then
			-- the special's cost is unknown for an unlisted class; bigRage is the safe guess
			command = br.special..sp
		end
	end
	-- One wrapper covers every rotation this dispatcher reaches. Blademaster/Magi also spend
	-- via brSent internally; clearing an already-clear flag is a no-op.
	return ataxiaBasher_brCommit(command)
end
-- ---------------------------------------------------------------------------
-- STUN (v4.7.219) -- user: "there is a noticeable lag from this message to
-- actually doing something."
-- ---------------------------------------------------------------------------
-- Two things were costing us time on every stun, and neither was the dispatch itself
-- (723 already calls ataxiaBasher_attack() straight off the line).
--
-- 1. THE THROTTLE OUTLIVED THE STUN. ataxiaBasher_atk is the 0.3s re-queue cooldown, and it
--    is set by the LAST dispatch before the stun latched -- then a tempTimer that has been
--    running the whole time clears it. Meanwhile `affed("stun")` blocked every tryAttack, so
--    the flag went stale mid-stun and could still be set when the stun lifted. 723's direct
--    call is not gated by it, but the follow-up prompt dispatch IS -- so a refused or wiped
--    round waited out a fresh 0.3s window before anything retried. Clear it on the way out.
--
-- 2. THE FLAG HAD NO FAILSAFE. `ataxia.afflictions.stun` is set by 722 -- and two of its
--    three patterns are Vertani-specific, so in practice the setter is the REFUSAL line
--    ("You are too stunned to be able to do anything"), which arrives only because we tried
--    to act. Exactly ONE line clears it, with no timeout behind it. If that line is ever
--    missed -- a different stun source with different wording, a split line, a lost packet --
--    the flag latches TRUE and tryAttack's affliction gate blocks the basher indefinitely,
--    until the next stun cycle happens to print the clear line. That is not lag, it is a
--    stall, and it looks exactly like lag from the chair.
--
--    Achaea stun is bounded at a few seconds, so a self-expiring flag is strictly safer than
--    a latched one: the worst case becomes STUN_FAILSAFE seconds instead of forever. The
--    failsafe dispatches too -- if the clear line never came, nothing else is going to.
--
-- What this does NOT do is pre-queue during the stun. That would need a command sitting on
-- the server so it fires with no round-trip, and the evidence says the server does not hold
-- it: the refusal line exists, and is gagged (011_GAG2), which means queued commands are
-- attempted and burned mid-stun. Re-queuing through the stun to beat that would re-run the
-- whole round assembly each time, spending battlerage charges, deck picks and cooldown
-- stamps on rounds that get refused -- the exact class of bug ataxiaBasher_brCommit exists
-- to prevent. Not worth it without confirming the server's behaviour first.
ataxiaBasher_STUN_FAILSAFE = 5

function ataxiaBasher_stunStart()
  ataxia.afflictions.stun = true
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.stunAt = (getEpoch and getEpoch()) or 0
  if ataxiaBasher_stunT then pcall(killTimer, ataxiaBasher_stunT) end
  -- Timer ID on a script-local, never on ataxiaTemp: a serialized id is meaningless after a
  -- reload and killTimer on it would either no-op or kill an unrelated timer.
  ataxiaBasher_stunT = tempTimer(tonumber(ataxiaBasher_STUN_FAILSAFE) or 5, function()
    ataxiaBasher_stunT = nil
    if not ataxia.afflictions.stun then return end -- the real clear line beat us to it
    ataxiaEcho("Stun flag expired without the clear line -- resuming.")
    ataxiaBasher_stunEnd()
  end)
end

function ataxiaBasher_stunEnd()
  ataxia.afflictions.stun = nil
  if ataxiaTemp then ataxiaTemp.stunAt = nil end
  if ataxiaBasher_stunT then pcall(killTimer, ataxiaBasher_stunT); ataxiaBasher_stunT = nil end
  -- Drop the stale re-queue cooldown and the timer that would have cleared it later, so the
  -- next prompt dispatch is free immediately rather than serving out a window that was armed
  -- before the stun even started.
  if ataxiaBasher_atkTimer then pcall(killTimer, ataxiaBasher_atkTimer); ataxiaBasher_atkTimer = nil end
  ataxiaBasher_atk = false
  if ataxiaBasher and ataxiaBasher.enabled then ataxiaBasher_attack() end
end
