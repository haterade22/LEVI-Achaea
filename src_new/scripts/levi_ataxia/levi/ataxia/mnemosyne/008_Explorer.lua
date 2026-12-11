--[[mudlet
type: script
name: Mnemosyne Explorer
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    ============================================================================
    MNEMOSYNE AUTO-EXPLORER  (mnem explore)
    ============================================================================
    Sweeps the per-ripple 4x4 room grid, clearing denizens in each room, and
    stops when the boon-selection screen appears (ripple complete). MVP: it
    sweeps to the boon screen then hands back -- you pick the boon and wade.

    Division of labour (reuses existing systems, no new combat logic):
      * COMBAT is the autobasher in MANUAL mode. Manual mode attacks whatever is
        in the room but never auto-moves (its auto-move is Mudlet-mapper based and
        can't work in the unmapped tower). Mnemosyne's no-flee/shield behaviour is
        already handled by ataxiaBasher.inMnemosyne.
      * NAVIGATION is this module. "Room clear" = ataxia.denizensHere empty of
        non-own denizens (GMCP ground truth). Movement is `queue addclear free
        <dir>` (the only thing that routes in an unmapped area). The 4x4 graph,
        unexplored-exit detection and BFS pathfinding are reused from the ripple
        map (005_Ripple_Map.lua, namespace MAP).

    Loop (event-driven): on each room-clear, step through an unexplored exit of
    the current room, or the first step toward the nearest visited room that
    still has one -- a DFS sweep with backtracking. Stop on the boon screen,
    leaving Mnemosyne, a fully-swept grid, or `mnem explore off`.

    Depends on 001 (echo), 002 (run state) and 005 (MAP). Loads after them.
    ============================================================================
]]--

ataxia.mnemosyne = ataxia.mnemosyne or {}
local M = ataxia.mnemosyne
local MAP = ataxia.mnemosyne.map

M.explore = M.explore or { on = false, moving = false, failed = {} }

local TICK_DELAY = 0.5 -- on ARRIVAL: let the new room's denizens (Char.Items) load before deciding, so we don't walk past a room whose mobs hadn't arrived yet
local FAST_TICK = 0.15 -- on a DENIZEN change (a kill): denizensHere is already current, so react quickly -- snappier "killed the last mob -> move on"
local MOVE_TIMEOUT = 5 -- a move that produces no arrival -> retry / unstick
local WALL_STREAK_STOP = 3 -- the same refused direction this many times with no arrival -> wallBreak (v4.7.605; no stop since 2026-12-04)
local WALL_REREAD_FOR = 60 -- s after a wall's `ql` in which the next third refusal leaves through a real exit
local WALL_HELD_WAIT = 5 -- s to wait when the only other doors hold greater elementals (v4.7.606)
local WALL_LOOK_SETTLE = 1.0 -- s for the `ql` answer (the exits line) to land before the next pick
local MOVE_RETRIES = 1 -- re-send a stalled move this many times before condemning the exit
local MOVE_QUEUE_WAIT = 30 -- s a step may wait in the server queue for equilibrium before it is re-decided, exit kept (2026-12-07)
local CLAMBER_GRACE = 10 -- a move that started a slow clamber over rubble: wait this long, do not re-send (v4.7.357)
local GLANCE_TIMEOUT = 1.0 -- a glance that yields no exits line (blind, darkness) -> move anyway
local WATCHDOG = 30 -- seconds of no progress (no arrival / no denizen change) before a soft nudge
local HAEMO_MOVE_HP = 90 -- Haemophiliac affix: hold navigation below this HP% (kills bleed thousands)
local BLEED_MOVE = 30 -- ataxia/003_Install_System.lua: curing clotat 30; below 30 SSC stops, so waiting for 0 could never end
local BLEED_STALL = 20 -- seconds without a new lowest bleed: SSC may be out of mana or not clotting
-- File locals, not fields of M: M is the saved ataxia.mnemosyne, and a saved field would outrank the
-- code after the merge (review 2026-12-11; as 018 K's ATTACK_GAP). M._bleedBars() reads them.
function M._bleedBars() return BLEED_MOVE, BLEED_STALL end
local FRACTURE_STALL = 20 -- Death's Demise fracture hold: release after this many seconds with no stack cured
local HIDDEN_HOLD_STALL = 20 -- a 90% hold while health is hidden: release after this many seconds with no rise of the estimate
local MAX_PATROL_LOOPS = 3 -- fruitless full patrol loops (hunting the boss) before giving up
local MAX_ICE_SLIPS = 15 -- re-send a move this many times after slipping on ice before giving up on the exit
-- A TACTICAL move gets a far smaller budget (v4.7.243). 15 re-sends is defensible for an idle
-- sweep that has all day; under fire it is 13 seconds of standing in the room we are trying to
-- flee. The caves-beneath-Kuthalebak death log spent exactly that, slipping, while three
-- infested Vertani did ~2,150 HP/s to an ~18,700 pool.
local MAX_TACTICAL_ICE_SLIPS = 3
-- DIZZINESS (v4.7.426): "The ground seems to tilt and you fall with a thump." fails the move and
-- takes balance. The fall is OURS, not the door's, so it never condemns the exit -- the cap only
-- stops a runaway re-send loop. The grace covers the balance the fall took: the re-sent move waits
-- for it on the free queue, and a 5s timeout under it would cost a retry for nothing.
local MAX_DIZZY_FALLS = 12
local DIZZY_GRACE = 3
-- GRAVEHANDS (v4.7.593): "The hands of the grave grasp at your ankles and throw you off balance." fails
-- the move and takes 1.0 s of balance. They hold us at about 4 of 10 tries, by chance, so the exit is good.
local MAX_GRAVE_GRABS = 12
local GRAVE_GRACE = 1
-- Fields rather than locals so tests can tune them (v4.7.262).
M.LAVA_EPISODE_GAP = 6   -- seconds of silence that end one lava episode (matches M.roomLava)
M.LAVA_STRAY_TICKS = 1   -- mismatched struggle ticks discarded before we believe them

-- Check for STARTING: must be physically in the tower. This used to also require
-- gmcp.Room.Info.area == "" as direct proof, so a telemetry run that outlived your presence
-- (e.g. a missed /run_end) couldn't start a sweep in a real area off a stale map. But DEMENTIA
-- hallucinates a real area while we are still inside the tower, and that blocked the sweep
-- outright -- the explorer simply refused to start. ataxiaBasher.inMnemosyne (= MAP.inMnem) is
-- now SURVEY-verified rather than inferred from the area (see ataxiaBasher_mnemLeftMaybe):
-- SURVEY is free and still tells the truth while demented, and a stale flag now self-clears on
-- the next room change instead of lingering. So the verified flag is the better authority, and
-- the raw-area check only re-introduced the dementia blind spot.
local function canStart()
  return MAP and MAP.inMnem and MAP.inMnem()
end

-- Strict physical check for the RUNNING loop: the room-update clears
-- ataxiaBasher.inMnemosyne the instant you enter any real (mapped) area, so this
-- guarantees the explorer stops walking/fighting the moment you leave the tower.
local function inMnem()
  return ataxiaBasher ~= nil and ataxiaBasher.inMnemosyne == true
end

function M._exploreEcho(msg)
  M.echo("<gold>[explore]<reset> " .. tostring(msg))
end

-- WHY NAVIGATION IS SUSPENDED, or nil when it may proceed (v4.7.263). Reason-string form, like
-- M._stepRefusal and M._chaseRefusal -- a refusal that cannot name itself cannot be diagnosed
-- from a transcript, which is what cost three versions of guesswork on the lava edge.
--
-- The axis is NOT paused/not-paused. It is:
--   INITIATION      -- choosing to move for positional reasons (sweep, patrol, pull, re-entry,
--                      boss chase, map upkeep, wall melt)  ->  SUSPEND
--   COMPLETION      -- a move already in flight landing, failing, slipping, retrying
--                      ->  NEVER suspend; suspending it strands `moving`, swarmHold, S.state
--   SELF-PRESERVATION -- lava, the escape ladder, the panic tumble, the recovery loop, the
--                      tincture, a forced disengage  ->  NEVER suspend
--
-- SUSPENSION, NOT LIVENESS. This answers "is the sweep paused?", not "is the sweep running?".
-- Callers keep their own `explore.on` check: the boss chase deliberately works while the
-- explorer is OFF (manual bashing in the tower is a legitimate chase context), and folding
-- liveness in here would silently kill it.
--
-- Deliberately NOT folded in, each because it already has an owner and a DIFFERENT action:
--   inMnem()       -- leaving the tower must STOP, not suspend; _exploreTick owns it, above.
--   M.roomLava()   -- lava outranks every pause; _chaseRefusal already names it separately.
--   explore.moving -- "a move is in flight" wants WAIT, not refuse.
-- A guard that answers every question is a guard that refuses everything.
function M._navRefusal()
  local e = M.explore
  if e and e.pausedAtBoon then return "paused at the boon screen" end
  return nil
end

-- ---------------------------------------------------------------------------
-- Room state
-- ---------------------------------------------------------------------------

-- True if `name` is one of our own pets/summons (never a kill target). Guarded:
-- ataxiaBasher_isOwnDenizen indexes ataxiaBasher, so skip it if that's absent and
-- never let it error -- an unrecognised name safely counts as a real denizen.
local function isOwnDenizen(name)
  if not (ataxiaBasher and ataxiaBasher_isOwnDenizen) then return false end
  local ok, res = pcall(ataxiaBasher_isOwnDenizen, name)
  return ok and res == true
end

-- Ground truth: does the current room still hold denizens to kill? Own
-- denizens (pets/summons) don't count.
function M._roomHasDenizens()
  local dz = ataxia.denizensHere
  if type(dz) ~= "table" then return false end
  for _, name in pairs(dz) do
    if not isOwnDenizen(name) then return true end
  end
  return false
end

-- Count of killable denizens in the current room (progress echoes + the swarm
-- module's assess threshold -- public so 009 and the tests can read it).
function M._denizenCount()
  local n, dz = 0, ataxia.denizensHere
  if type(dz) == "table" then
    for _, name in pairs(dz) do
      if not isOwnDenizen(name) then n = n + 1 end
    end
  end
  return n
end
local denizenCount = M._denizenCount

-- ---------------------------------------------------------------------------
-- Convocation boon: summon a denizen to us with the brazier tattoo
-- ---------------------------------------------------------------------------
-- "You may now use brazier tattoos on non-boss denizens, but your brazier tattoo incurs a 1
-- minutes cooldown." User rule (2026-11-20): when we hold the boon, touch brazier whenever the
-- tattoo is off cooldown and our room has no denizen. The keyword is the last word of the last
-- non-own denizen we fought in this ripple ("an elderly constable" -> "constable").
-- THE BACKSTOP, not the cooldown (review 2026-12-04): the game's ready line (trigger 113, M.onBrazierReady)
-- ends the cooldown. In five readings it came 58.6 to 60.9 s after the taxed line (OURS, each bracketed by
-- its prompts, kb/raw/live/2026-11-21_convocation_brazier_ready.txt), so a 60 s count could end before the
-- game's tattoo was ready and the touch went for nothing. 62 s is after every reading.
local BRAZIER_COOLDOWN = 62

-- The head noun of a denizen name, lower case; nil when none. The name is cut at its first comma
-- and at its first " of ", then the last word is taken (v4.7.508). The plain last word failed live:
-- "an acolyte of Life" gave `life`, which the game refused ("I do not recognise anything called
-- that here."). Now: "an acolyte of Life" -> acolyte, "Ironbeard, the Magnanimous" -> ironbeard,
-- "an elderly constable" -> constable.
local function brazierKeyword(name)
  if type(name) ~= "string" then return nil end
  local head = name:lower()
  head = head:match("^([^,]*)") or head
  head = head:match("^(.-)%s+of%s") or head
  local word
  for w in head:gmatch("[%a][%a'%-]*") do word = w end
  if not word then return nil end
  word = word:gsub("^[%-']+", ""):gsub("[%-']+$", "")
  if word == "" then return nil end
  return word
end
M._brazierKeyword = brazierKeyword

-- The ripple's boss (`M.run.boss`, from the Objective line)? STRICT: false when the boss is not
-- known, unlike M._isBossName, which allows an unknown boss for the chase. The brazier cannot take
-- a boss: the game answers with a "not found" line (OURS, 2026-11-21, Dr. Kortoxian, three tries,
-- kb/raw/live/2026-11-21_convocation_brazier_boss.txt), so its keyword is never learned (v4.7.509).
local function isRippleBoss(name)
  local boss = M.run and M.run.boss
  if type(boss) ~= "string" or boss == "" or type(name) ~= "string" or name == "" then return false end
  local a, b = name:lower(), boss:lower()
  return a:find(b, 1, true) ~= nil or b:find(a, 1, true) ~= nil
end
M._brazierIsBoss = isRippleBoss

-- Remember the keyword of the first non-own, non-boss denizen in the room.
function M._learnBrazierKey()
  local dz = ataxia.denizensHere
  if type(dz) ~= "table" then return end
  for _, name in pairs(dz) do
    if not isOwnDenizen(name) and not isRippleBoss(name) then
      local k = brazierKeyword(name)
      ataxiaTemp = ataxiaTemp or {}
      local bad = ataxiaTemp.mnemBrazierBadKeys
      if k and not (bad and bad[k]) then
        ataxiaTemp.mnemBrazierKey = k
        return
      end
    end
  end
end

-- WHY A PULL WOULD NOT BE SAFE NOW, or nil (2026-12-04). A pull brings a denizen into our room, so it
-- starts a fight: never while we heal, kite, escape, retreat, hold a last stand or wait to go back in
-- after a lock retreat, and never at a health where the hit and run or the Magi kite would not go back
-- into a fight. Every answer is its owner's own predicate; no number here is ours. Nil-safe: 009 and
-- 018 load after this file, and a test may load without them. NOT side-effect-free: the owners' readers
-- apply their own bounds when asked. S.outActive ends an ESCAPE order that is over (with its own
-- record); ataxiaBasher_queueOwnedWhy ends a prone-shield hold past its end (ataxia_proneShieldHolding,
-- with its echo), drops a stale shield-pass marker (through ataxiaBasher_lastStandLive) and writes the
-- escape-check error counters (`escapeErrSince`, `escapeErrLast`, `escapeErrSaid`).
function M._brazierUnsafe()
  local sw, K = M.swarm, M.magiKite
  -- An escape leaving, a pull's hit due, a tumble or a retreat in flight, a queued last-stand shield,
  -- the player's ESCAPE waiting, DYING FAST, the panic floor with the shed ready: the one predicate that
  -- every optional equilibrium spender asks (009 ataxia_escapeOwnsEq). A touch costs equilibrium (0.85 s
  -- OURS when refused, kb/mechanics/mnemosyne-affixes.md, "Boon: Convocation").
  if ataxia_escapeOwnsEq then
    local okE, owns, why = pcall(ataxia_escapeOwnsEq)
    if okE and owns then return "the escape owns the equilibrium: " .. tostring(why) end
  end
  -- The Magi kite in any phase: the cast, the step out, the wait and heal next door, the way back in,
  -- the fly out (018). It runs with the explorer off.
  if K and K.active and K.active() then
    local k = ataxiaTemp and ataxiaTemp.magiKite
    return "the Magi kite is running (" .. tostring(type(k) == "table" and k.phase or "?") .. ")"
  end
  -- A last stand holds the attacks until health is back (basher/001; the live reader, not the field).
  if ataxiaBasher_lastStandLive and ataxiaBasher_lastStandLive() then return "a last stand holds" end
  -- A command of ours waits in the game's queue for the equilibrium (review 2026-12-04): the prone-shield
  -- hold's stand and shield, a queued shield in its window, a pull chain, the phial tree, a dissect, the
  -- kite's step or cast, a compose (basher/001 ataxiaBasher_queueOwnedWhy, the one list of them). A touch
  -- would take that equilibrium first.
  if ataxiaBasher_queueOwnedWhy then
    local okQ, owned = pcall(ataxiaBasher_queueOwnedWhy)
    if okQ and owned then return "a queued command comes first: " .. tostring(owned) end
  end
  if sw then
    -- The player's ESCAPE: leave, heal next door to 85% and cured, go back in (009).
    if sw.outActive and sw.outActive() then return "the player's ESCAPE is under way" end
    -- A lock retreat waits to go back into the room it left, for at most S.LOCK_RETURN_MAX (009).
    local lr = sw._lockReturn
    if type(lr) == "table" then
      local age = getEpoch() - (tonumber(lr.at) or 0)
      if age >= 0 and age <= (tonumber(sw.LOCK_RETURN_MAX) or 120) then
        return "a lock retreat waits to go back in"
      end
    end
    -- The player pressed HIT AND RUN for this room (009).
    if sw.hitRunForced then
      local forced = sw.hitRunForced()
      if forced then return forced end
    end
    -- The escape line or the panic floor: the hit and run never goes back in there, and the basher's
    -- last stand shields there (009 S._hitRunLadderWhy: the lines of ataxiaBasher_lastStandCritical).
    if sw._hitRunLadderWhy then
      local low = sw._hitRunLadderWhy()
      if low then return "too hurt to pull: " .. tostring(low) end
    end
  end
  -- The Magi kite's gate for going back in (018), read for every class: not dying fast, no attack of
  -- the last K.HIT_MEMORY s as big as our health, and not two of them (ataxiaBasher_blowMargin).
  if K and K.healthPermits then
    local okH, why = K.healthPermits()
    if not okH then return "the kite would not go back in: " .. tostring(why) end
    if ataxiaBasher_blowMargin then
      local kind, big, hp = ataxiaBasher_blowMargin(tonumber(K.HIT_MEMORY) or 30, true)
      if kind == "exposed" then
        return "the kite would not go back in: one hit took " .. tostring(big) .. " and we have "
          .. tostring(hp) .. " (two would kill)"
      end
    end
  end
  -- THE CLASS CURE GOES FIRST (review 2026-12-04): while the prompt heartbeat wants a class cure (three or
  -- more afflictions a random cure can take, the cure usable), a pull would take the balance and the
  -- equilibrium it needs. The heartbeat's own query (can(x)/003 ataxia_loadCureCommand; it records nothing).
  if ataxia_loadCureCommand then
    local okC, cure = pcall(ataxia_loadCureCommand)
    if okC and cure then return "the class cure goes first" end
  end
  return nil
end

-- The command to send, or nil plus the reason (every refusal names itself; shown by
-- `mnem explore why`). A success stamps the room as tried (`mnemBrazierTriedRoom`): without the
-- refusal lines (not yet captured) it is the only stop for a resend loop when no such denizen is near.
-- ONE TRY PER ROOM PER COOLDOWN (review 2026-12-04): the game's taxed line (the pull worked) and its
-- ready line (the cooldown is over) clear the stamp (004 M.onBrazierTaxed, M.onBrazierReady). Before,
-- nothing cleared it, so a room gave one pull per ripple: right for the explorer, which always moves on,
-- wrong for the basher with the explorer off, which stays in its room. Our refusal line ends it too
-- (004 M.onBrazierRefused: the bad key is dropped), and with the explorer off so does a new fight
-- (M.onBrazierTargets). A touch with no answer stops a repeat in this room until one of those.
function M._brazierPick()
  if mnemConvocation ~= true then return nil, "no Convocation boon" end
  -- Rimewrought makes every tattoo inert (v4.7.333): a touch would cost a send for nothing.
  if mnemRimewrought == true then return nil, "Rimewrought: tattoos inert" end
  -- WHO FIGHTS WHAT WE PULL (2026-12-04): the explorer, or the basher in the tower with the explorer
  -- off (the maintainer often wades that way; the kite and the hit and run run without the explorer).
  -- The basher's own flag (genrunning/004 ataxiaBasher_manual). Both off: we move and fight by hand.
  if not M.explore.on then
    local b = ataxiaBasher
    if not (b and b.enabled == true) then return nil, "explorer and basher off: you move by hand" end
    if b.paused then return nil, "explorer off and the basher paused: nothing would fight the pull" end
  end
  if not inMnem() then return nil, "not in Mnemosyne" end
  local nav = M._navRefusal()
  if nav then return nil, nav end
  if M.swarm and M.swarm.state and M.swarm.state ~= "idle" then
    return nil, "swarm " .. tostring(M.swarm.state)
  end
  if M._roomHasDenizens() then return nil, "denizens here" end
  ataxiaTemp = ataxiaTemp or {}
  -- THE ROOM CLEARED AROUND US, with the explorer off (review 2026-12-04). The explorer pulls only after
  -- its arrival settle; by hand, a prompt can come before the room's denizen list loads, or in a room we
  -- only walk through (a map-click walk queues its steps). So a pull needs denizens seen in THIS room
  -- since we arrived (`mnemBrazierFoughtRoom`, stamped by M.onBrazierTargets, dropped on a room change
  -- by M._brazierNoteRoom) and none now.
  if not M.explore.on then
    local fr = ataxiaTemp.mnemBrazierFoughtRoom
    if fr == nil or fr ~= MAP.current then
      return nil, "the room did not clear around us (no denizen seen here since we arrived)"
    end
  end
  local unsafe = M._brazierUnsafe()
  if unsafe then return nil, unsafe end
  local key = ataxiaTemp.mnemBrazierKey
  if not key then return nil, "no denizen fought yet this ripple (no keyword)" end
  local at = ataxiaTemp.mnemBrazierAt
  if at then
    local left = BRAZIER_COOLDOWN - (getEpoch() - at)
    if left > 0 then return nil, "tattoo on cooldown (" .. math.ceil(left) .. "s left)" end
  end
  -- IN FLIGHT (review 2026-12-04): our last touch has neither its taxed line nor its refusal yet. The
  -- same window the refusal trigger reads (004 M.BRAZIER_REFUSE_WINDOW); both answers clear the stamp.
  local sentAt, win = tonumber(ataxiaTemp.mnemBrazierSentAt), tonumber(M.BRAZIER_REFUSE_WINDOW)
  if sentAt and win then
    local age = getEpoch() - sentAt
    if age >= 0 and age < win then return nil, "the last touch has no answer yet" end
  end
  if ataxiaTemp.mnemBrazierTriedRoom == MAP.current then return nil, "already tried in this room" end
  local v = ataxia.vitals
  if not (v and v.bal and v.eq) then return nil, "no balance/equilibrium" end
  -- THE HOLDS BEFORE THE NEXT FIGHT, with the explorer off (2026-12-04: a pull is an engagement). The
  -- tick asks the same list (M._engageHold) before it calls; here it comes last, so the Hot Springs cast
  -- and the holds' stall clocks start only when a pull would otherwise go.
  if not M.explore.on then
    local hold, holdWhy = M._engageHold("in a cleared room before the brazier pull")
    if hold then return nil, holdWhy end
  end
  ataxiaTemp.mnemBrazierTriedRoom = MAP.current
  -- The send stamp lets the shared refusal trigger tell OUR brazier from any other command.
  ataxiaTemp.mnemBrazierSentAt, ataxiaTemp.mnemBrazierSentKey = getEpoch(), key
  return "touch brazier " .. key
end

-- ONE SEND PATH FOR THE BRAZIER (2026-12-04). Two callers ask: the explorer's tick ("explore", after
-- its holds) and, with the explorer off, the basher's room-clear point ("room clear",
-- M.onBrazierRoomClear below). The ready line only clears the stamps (004 M.onBrazierReady, review
-- 2026-12-04): a send from the trigger skipped every hold of the basher above its room-clear point, and
-- the prompt right after the line reaches that point anyway. The send is the one the explorer has
-- always made: a plain `send`, no queue. The pick has checked balance and equilibrium and an empty
-- room, so the command runs at once and the basher has no round queued whose `addclearfull` could
-- delete it. Returns the command, or nil and the reason. Every answer goes to `mnem explore why`
-- (M.explore._brazierWhy) and, while we hold the boon, to the decision log as a `brazier` record (no
-- boon is context, not a refusal: it would fill the log of every player with the explorer on).
local BRAZIER_SOURCES = { explore = "the explorer's tick", ["room clear"] = "the room is clear" }
function M.tryBrazier(source)
  source = tostring(source or "?")
  local label = BRAZIER_SOURCES[source] or source
  local cmd, why
  if source ~= "explore" and M.explore.on then
    -- While the explorer runs, its tick decides: it asks after its holds (the Hot Springs heal,
    -- Haemophiliac, Last Word, the spawn-on-kill affixes, Death's Demise) and never while a move of the
    -- sweep is landing or the room's denizens are still loading. A send from here would skip them.
    why = "the explorer is on: its tick decides, after its holds"
  else
    cmd, why = M._brazierPick()
  end
  M.explore._brazierWhy = why
  if not cmd then
    if mnemConvocation == true and ataxia_decision then
      ataxia_decision("brazier", "hold", label .. ": " .. tostring(why))
    end
    return nil, why
  end
  local key = ataxiaTemp.mnemBrazierKey
  if source == "explore" then
    M._exploreEcho("<cyan>Convocation<reset> -- summoning " .. tostring(key))
  else
    M.echo("<cyan>Convocation<reset> -- summoning " .. tostring(key) .. " (" .. label .. ")")
  end
  send(cmd, false)
  if ataxia_decision then
    ataxia_decision("brazier", cmd, label .. ": the tattoo is ready and the room is empty")
  end
  return cmd
end

-- THE BASHER'S ROOM-CLEAR POINT (2026-12-04): genrunning/004 ataxiaBasher_tryAttack, its "no target
-- here" branch in manual movement. The basher reaches it on every prompt and gmcp.Char.Vitals in an
-- empty room, below its own holds (a flee, a pause, escape mode, a queued pull, the phial and dissect
-- holds). With the explorer off that is the moment the room is clear, and the prompt that brings back
-- the balance and equilibrium of the killing blow asks again. Quiet (no record) without the boon, with
-- the explorer on (its tick asks, after its holds) and outside the tower.
function M.onBrazierRoomClear()
  if mnemConvocation ~= true or M.explore.on or not inMnem() then return nil end
  return M.tryBrazier("room clear")
end

-- A ROOM CHANGE DROPS THE FOUGHT-ROOM STAMP (review 2026-12-04): denizens seen in a room we have left
-- say nothing about the one we are in, also when we walk back into it. Called on every gmcp.Room.Info
-- (M._onExploreRoom, after 005 has set MAP.current; `roomInfo` true) and on every "targets updated".
-- UNDER DEMENTIA WITH THE EXPLORER OFF (second review 2026-12-04): MAP.current is the dead-reckoning
-- key, and only the explorer arms a step (MAP.drArm), so the key never changes ("dr:0,0" in every room)
-- and a room change cannot be seen. Then every gmcp.Room.Info drops the stamp: fail closed. A look after
-- the room cleared also stops the pull until the next fight there.
function M._brazierNoteRoom(roomInfo)
  local T = ataxiaTemp
  if not (T and T.mnemBrazierFoughtRoom ~= nil) then return end
  if T.mnemBrazierFoughtRoom ~= MAP.current then
    T.mnemBrazierFoughtRoom = nil
  elseif roomInfo and not M.explore.on and MAP.drActive and MAP.drActive() then
    T.mnemBrazierFoughtRoom = nil
  end
end

-- THE KEYWORD WITH THE EXPLORER OFF (2026-12-04). The explorer's tick learns it in a room with
-- denizens (M._learnBrazierKey); with the explorer off no tick runs, so the "targets updated" event
-- (the room's denizen list changed, raised on every Char.Items list, add and remove; its handler is at
-- the end of this file) learns it instead. A fight here also starts the holds' clear-room waits again,
-- as the tick does (M._fightResetsWaits), and stamps the room as one that cleared around us (the pick's
-- fought-room rule). A new fight also ends the room's one try (second review 2026-12-04): a touch with
-- no answer, or under dementia (one key for every room) any touch, must not block the pulls of the rooms
-- that clear after it. At most one touch per fight comes of it.
function M.onBrazierTargets()
  M._brazierNoteRoom()
  if mnemConvocation ~= true or M.explore.on or not inMnem() then return end
  if M._roomHasDenizens() then
    ataxiaTemp = ataxiaTemp or {}
    ataxiaTemp.mnemBrazierFoughtRoom = MAP.current
    ataxiaTemp.mnemBrazierTriedRoom = nil
    M._fightResetsWaits()
    M._learnBrazierKey()
  end
end

-- Does the room have any planar (grid) exit? A room with NONE is the ripple's entry
-- holding room (only `down`), not part of the 4x4 -- never a sweep or patrol goal.
local function roomHasPlanarExit(num)
  local room = MAP.rooms and MAP.rooms[num]
  if not (room and room.exits) then return false end
  for d in pairs(room.exits) do
    if MAP.OFFSETS and MAP.OFFSETS[d] then return true end
  end
  return false
end

-- Unexplored exits of `num` the sweep can actually use: reported-but-unwalked,
-- not recorded as failed this session, and PLANAR (n/s/e/w + diagonals) -- the 4x4
-- is flat and there is no `up`/`in`/`out` in Mnemosyne. The ONE non-planar move
-- is the ripple's holding room's `down` into the grid, so `down` is allowed only
-- from a room that has no planar exit at all (the holding room); `up`/`in`/`out`
-- are never used, and a grid room's deeper `down` (alongside planar exits) is not
-- taken either. Used for both the current-room pick and backtrack candidacy.
-- WHY an exit cannot be swept, or nil when it can (v4.7.259).
--
-- The sweep used to refuse silently: four separate conditions collapsed into one boolean, and
-- when the answer came out "nothing to explore" the log said only "grid swept -- nowhere left
-- to patrol". A user hit exactly that in a room whose sole exit was an unwalked northeast, on
-- every ripple, and there was no way to tell WHICH gate had refused without reading the source
-- and guessing. Naming the reason is the same fix the boss chase got in v4.7.255.
--
-- Single source of truth on purpose: `usableUnexplored` and the `mnem explore why` diagnostic
-- both call this, so the explanation can never drift from the behaviour it explains.
function M._stepRefusal(num, d)
  local failed = (M.explore.failed and M.explore.failed[num]) or {}
  if failed[d] then return "condemned -- a previous move that way failed" end
  -- NAME THE SOURCE (v4.7.262). edgeIsLava is the OR of two independent facts with completely
  -- different repair paths -- a remembered inbound EDGE versus a DESTINATION room we burned in
  -- -- and collapsing them into one literal is why the live refusal could not be attributed from
  -- the transcript at all. Nothing branches on this string (callers use truthiness or print it),
  -- so splitting it costs nothing.
  local byEdge = (M.explore.lavaEdges[num] or {})[d]
  if byEdge then
    return "leads into lava (edge remembered"
      .. (type(byEdge) == "table" and (", ripple " .. tostring(byEdge.ripple or "?")) or "") .. ")"
  end
  if M.edgeIsLava and M.edgeIsLava(num, d) then
    return "leads into lava (destination " .. tostring(M._exitTarget and M._exitTarget(num, d))
      .. " is a known lava room)"
  end
  local planar = MAP.OFFSETS and MAP.OFFSETS[d]
  if not planar then
    -- up/in/out are never swept; `down` only from the holding room (no planar exit at all),
    -- which is the ripple entry.
    if d ~= "down" then return "non-planar (never swept)" end
    if roomHasPlanarExit(num) then return "down, but this room has planar exits" end
    return nil
  end
  if MAP.exitFitsGrid and not MAP.exitFitsGrid(num, d) then return "would leave the 4x4 grid" end
  return nil
end

local function usableUnexplored(num)
  local out = {}
  for _, d in ipairs(MAP.unexploredExits(num) or {}) do
    if not M._stepRefusal(num, d) then out[#out + 1] = d end
  end
  return out
end

-- A path step (short dir, e.g. "n"/"u") we're willing to WALK during backtrack /
-- patrol: planar only. The grid is flat and planar-connected; the ONE non-planar
-- walked edge is the holding room's down/up (the ripple entry). MAP.path is BFS over
-- walked edges and happily returns the `up` back to the holding room -- climbing out
-- of the grid. That was the "explorer went up" bug. Reject u/d/in/out here (the
-- forward descent `down` is handled by usableUnexplored, not by a path step).
local function planarStep(shortD)
  local nd = MAP.normDir and MAP.normDir(shortD)
  return nd ~= nil and MAP.OFFSETS ~= nil and MAP.OFFSETS[nd] ~= nil
end

-- THE WALLS THE SERVER NAMED, a session belief (never on the saved `ataxia` table): `noExit[room]
-- [longDir]` from Room.WrongDir only, and the wall count `streak`. Cleared at each ripple reset,
-- resume and `mnem explore`; `noExit` also by the once-per-ripple failed-exit rescue.
local function wallState()
  ataxiaTemp = ataxiaTemp or {}
  local w = ataxiaTemp.mnemWalls
  if type(w) ~= "table" then w = {}; ataxiaTemp.mnemWalls = w end
  if type(w.noExit) ~= "table" then w.noExit = {} end
  return w
end
M._wallState = wallState -- for the tests

-- A SENT MOVE THAT FAILED OR WAS GIVEN UP LEAVES THE DEAD RECKONING UNARMED (v4.7.606). drArm is set
-- when a sweep move is sent and the first room event after it is credited as the step; a refused move
-- then a `ql` (wallBreak, the exits ask) would be credited as one cell INTO the wall, and every later
-- cell is off by one. Called at each give-up: WrongDir, the move timeout, the ice/wall caps, a cap of
-- falls or gravehands. A retry re-sends through _exploreMove, which arms again.
local function disarmReckoning()
  if MAP and MAP.drDisarm then MAP.drDisarm() end
end
M._disarmReckoning = disarmReckoning

-- A real door out of `num`, the refused `dir` and every condemned door aside: a door into a room we
-- have not entered first, else a door into a mapped one; the hazards of M._stepRefusal (lava, the grid
-- edge) count in the first pass only. A door a glance showed 2+ greater elementals behind
-- (M._greaterHeld, v4.7.431) is never taken, in either pass. Short form, or nil when the room lists no
-- other door; the second value is "held" when the only doors left are held ones (v4.7.606).
local function realExitOut(num, dir)
  local r = MAP.rooms and MAP.rooms[num]
  if not r then return nil end
  local nref = (MAP.normDir and MAP.normDir(dir)) or dir
  local heldSeen = false
  for pass = 1, 2 do
    local fresh, known = {}, {}
    for d, dest in pairs(r.exits or {}) do
      local ok = d ~= nref and MAP.OFFSETS and MAP.OFFSETS[d] ~= nil
        and not (wallState().noExit[num] or {})[d]
        and (pass == 2 or not M._stepRefusal(num, d))
        and not (M.edgeIsLava and M.edgeIsLava(num, d))
      if ok and M._greaterHeld(num, d) then ok = false; heldSeen = true end
      if ok then
        local to = (type(dest) == "number" and dest ~= 0) and MAP.rooms[dest] or nil
        if to and to.visited then known[#known + 1] = d else fresh[#fresh + 1] = d end
      end
    end
    table.sort(fresh); table.sort(known)
    local pick = fresh[1] or known[1]
    if pick then return (MAP.shortDir and MAP.shortDir(pick)) or pick end
  end
  return nil, heldSeen and "held" or nil
end
M._realExitOut = realExitOut -- for the tests

-- A STEP THE SERVER REFUSED IS NEVER ROUTED AGAIN (v4.7.605). The current room's own pick
-- (usableUnexplored -> M._stepRefusal) always read `explore.failed`; the backtrack and the patrol
-- took their first step from MAP.path / MAP.pathKnown, which did not. pathKnown also infers a link
-- from a neighbour's reported opposite exit, so the refused exit came back on every call. Live,
-- 2026-12-04, ripple 44: "room clear -> moving n." / "wall (n, server) -> condemned;
-- rerouting." again and again in a room with exits northeast and south only, in fire.
-- Both route functions take this test as `blocked`. It reads ONLY what Room.WrongDir wrote: the
-- server's own word that the exit does not exist. The other marks in `explore.failed` (the move
-- timeout, the wall line, the ice-slip cap) can stand on a real exit -- a queue wipe or lag times
-- a walked edge out -- so they keep their old reach, the room's own pick (deep review of v4.7.605:
-- a timeout on a walked edge cut a part of the grid off for the rest of the ripple).
local function condemnedStep(num, dir)
  local f = wallState().noExit[num]
  if not f then return false end
  local nd = (MAP.normDir and MAP.normDir(dir)) or dir
  return f[nd] == true
end
M._condemnedStep = condemnedStep -- for the tests

-- THE SAME WALL THREE TIMES IS COUNTED (v4.7.605; the maintainer, 2026-12-04: "It should've
-- realized that after sending the message 3 to 5 times"). Each wall the server names (Room.WrongDir)
-- and each pick of an exit that is already condemned here counts, while the direction stays the
-- same and no ARRIVAL AFTER A MOVE comes between them. A look does not clear the count: under dead
-- reckoning a look can re-invent the room's number, and the refused direction is then not
-- condemned in the "new" room, so condemnedStep alone would let the loop through. condemnedStep
-- is the fix; this count (wallStreak, below) is the backstop for that and for any chooser that does
-- not ask condemnedStep: at WALL_STREAK_STOP the caller runs wallBreak. wallStreak returns the count
-- with this one.
-- NO MANUAL MOVE (the maintainer, 2026-12-04: "All you have to do is LOOK or QL, identify the room
-- exits, identify the room you already mapped and move to the room you haven't. There should be no
-- manual movement really required"). v4.7.605 stopped the sweep at the third refusal ("move by
-- hand"). Now the third refusal sends `ql`: the exits line adds the doors the room lists
-- (MAP.onExitsLine only ADDS outside dementia, so a phantom door that gmcp pushes again stays; only
-- noExit keeps the step out from it), the count starts again, and the next tick picks. A third refusal
-- within WALL_REREAD_FOR s of that look leaves through a real door of the room (realExitOut): any
-- door but the refused one moves us on, and the arrival ends the count. The look is keyed on time,
-- not on the room: under dead reckoning a look gives the room a new number, but an ARRIVAL after a move
-- clears it (v4.7.606, so a look in room A never makes room B skip its own). Only a room that lists
-- no other door stops the sweep, with why; a door held for greater elementals waits instead.
-- The phase-2 step runs the tick's gates first (navRefusal, denizens) and keeps the phase when one holds.
-- Returns nothing; the caller returns after it.
local function wallBreak(dir, n, what)
  local w = wallState()
  local t = (getEpoch and getEpoch()) or 0
  local here = MAP and MAP.current
  local at = tonumber(w.rereadAt)
  if not (at and t - at >= 0 and t - at <= WALL_REREAD_FOR) then
    w.streak = nil
    w.rereadAt = t
    M._exploreEcho("<red>" .. what .. " " .. tostring(dir) .. " " .. n .. " times<reset>: reading this room's exits"
      .. " again (<cyan>QL<reset>), then taking a real one.")
    send("ql", false)
    M._scheduleTick(WALL_LOOK_SETTLE)
    return
  end
  local out, why
  if here then out, why = realExitOut(here, dir) end
  if out then
    -- The sweep's own gates first: this step skipped them (v4.7.606). Keep the phase and the count.
    local nav = M._navRefusal()
    local busy = (not nav) and M._roomHasDenizens()
    if nav or busy then
      M._exploreEcho("<yellow>" .. what .. " " .. tostring(dir) .. " again<reset>: not leaving by " .. out .. " yet ("
        .. (nav or "denizens here") .. ").")
      M._scheduleTick()
      return
    end
    w.streak = nil
    w.rereadAt = nil
    M._exploreEcho("<red>" .. what .. " " .. tostring(dir) .. " again<reset> after a fresh look: leaving through "
      .. out .. " (a real exit of this room) to break the loop.")
    M._exploreMove(out)
    return
  end
  if why == "held" then
    M._exploreEcho("<yellow>" .. what .. " " .. tostring(dir) .. " again<reset>: the only other doors hold greater"
      .. " elementals (glance) -- waiting, not stopping.")
    M._scheduleTick(WALL_HELD_WAIT)
    return
  end
  w.streak, w.rereadAt = nil, nil
  local r = here and MAP.rooms and MAP.rooms[here]
  local read = r and (next(r.exits or {}) ~= nil or r.exitsTextZero)
  -- No data is not the same answer as no exits (v4.7.260).
  M._exploreStop("the server refused " .. tostring(dir) .. (read and " and this room lists no other exit"
    or " and no exits were read for this room"))
end

local function wallStreak(dir)
  -- Consecutive refused picks in the SAME ROOM, whatever the direction (v4.7.606): two condemned doors
  -- picked in turn never reached 3 when the count was per direction. The last direction is kept.
  local nd = (MAP.normDir and MAP.normDir(dir)) or tostring(dir)
  local w = wallState()
  local s = w.streak
  local room = MAP and MAP.current
  if s and s.room == room and s.n then
    s.n = s.n + 1
    s.dir = nd
  else
    s = { room = room, dir = nd, n = 1 }
    w.streak = s
  end
  return s.n
end

-- Next single-step short direction to sweep the grid: a usable unexplored exit of
-- the current room, else the first step toward the nearest visited room that has
-- one. nil when the reachable grid is fully swept.
function M._nextExploreStep()
  if not (MAP and MAP.current and MAP.rooms and MAP.rooms[MAP.current]) then return nil end
  local cur = MAP.current

  -- A DOOR A GLANCE SHOWED 2+ GREATER ELEMENTALS BEHIND WAITS (v4.7.431, user: "skip it for now").
  -- Two passes: first everything except those doors, here and as backtrack targets; then, only if
  -- the first pass found nothing, those doors too -- so the rule delays a room and never strands
  -- the sweep (the v4.7.319 lesson: a soft filter must have a way out). Greaters roam, so by the
  -- time we come back the room may hold one; the record expires and the door is glanced again.
  -- A door into a room that panicked us twice this ripple waits the same way (M._panicHeld, 2026-12-04).
  local un = usableUnexplored(cur)
  local free = {}
  for _, d in ipairs(un) do
    if not M._doorHeld(cur, d) then free[#free + 1] = d end
  end
  if #free > 0 then return MAP.shortDir(free[1]) end

  local step = M._backtrackStep(cur, true)
  if step then return step end
  -- Second value "greater" or "panic": the caller (the tick) says why; `mnem explore status` also
  -- calls this, so the function itself stays silent.
  if #un > 0 then
    return MAP.shortDir(un[1]), (M._greaterHeld(cur, un[1]) and "greater" or "panic")
  end
  return M._backtrackStep(cur, false)
end

-- Does this route enter a room that panicked us twice, at any hop we can resolve? Pure.
local function pathAvoidsPanic(fromNum, steps)
  local node = fromNum
  for _, s in ipairs(steps) do
    local r = MAP.rooms and MAP.rooms[node]
    local nd = MAP.normDir and MAP.normDir(s)
    local nxt = r and nd and ((r.edges and r.edges[nd]) or M._exitTarget(node, nd))
    if not nxt then return true end
    if M._panicHeldRoom(nxt) then return false end
    node = nxt
  end
  return true
end

-- Backtrack: BFS (over walked edges) to the nearest room that still has a usable unexplored
-- exit; take the first step of that path -- but never a non-planar step (that would climb `up`
-- out of the grid to the holding room). `skipHeld`: a room whose only unexplored doors are
-- greater-held does not count as a target, nor does a room that panicked us twice this ripple, nor
-- a route through one (M._panicHeld, 2026-12-04).
function M._backtrackStep(cur, skipHeld)
  local function hasTarget(num)
    if skipHeld and M._panicHeldRoom(num) then return false end
    for _, d in ipairs(usableUnexplored(num)) do
      if not (skipHeld and M._doorHeld(num, d)) then return true end
    end
    return false
  end
  local best
  for num, r in pairs(MAP.rooms) do
    -- NEVER TARGET A LAVA ROOM (v4.7.319, deep review, probe-confirmed LIVELOCK). A lava room
    -- with an unwalked exit of its own was a valid backtrack target, refused only at the FIRST
    -- step -- so from two rooms away the sweep walked adjacent, refused, fell into the patrol
    -- (which v4.7.318 taught to skip lava), stepped away, and the sweep step reset the patrol
    -- counters: `E -n-> NE -s-> E -n-> ...` for 24 ticks, no HP lost, no stop, MAX_PATROL_LOOPS
    -- never accruing. v4.7.318's patrol filter made that the ONLY outcome where the patrol used
    -- to walk in and pay once. The lava room's own doors are not the sweep's to finish.
    if r.visited and num ~= cur and hasTarget(num)
       and not (M.roomIsLava and M.roomIsLava(num)) then
      -- Prefer the walked path; fall back to the known-room graph so a walked-graph gap
      -- (dropped edge in the demented tower) can't strand a placed, unexplored room.
      local steps = MAP.path(cur, num, condemnedStep)
        or (MAP.pathKnown and MAP.pathKnown(cur, num, condemnedStep))
      -- REFUSE A PATH THAT WALKS INTO LAVA ANYWHERE (v4.7.256 checked the FIRST step; v4.7.319
      -- checks every step it can resolve). The first-step rule relied on "every step is
      -- re-decided on arrival" -- true, but a target whose only route runs THROUGH lava is
      -- re-selected on every arrival too, which is the same oscillation as above with the lava
      -- one hop further away. Walk the path over the walked edges; a hop that cannot be
      -- resolved is accepted (unknown is not lava), exactly as the old rule accepted it.
      if steps and #steps > 0 and planarStep(steps[1]) and M._pathIsLavaFree(cur, steps)
         and not (skipHeld and not pathAvoidsPanic(cur, steps))
         and (not best or #steps < #best) then best = steps end
    end
  end
  if best then return best[1] end
  return nil
end

-- Does this route cross a known lava edge or enter a known lava room at any hop we can
-- resolve? Pure; used by the sweep backtrack and the patrol.
function M._pathIsLavaFree(fromNum, steps)
  local node = fromNum
  for _, s in ipairs(steps) do
    if M.edgeIsLava and M.edgeIsLava(node, s) then return false end
    local r = MAP.rooms and MAP.rooms[node]
    local nd = MAP.normDir and MAP.normDir(s)
    local nxt = r and nd and ((r.edges and r.edges[nd]) or (M._exitTarget and M._exitTarget(node, nd)))
    if not nxt then return true end -- cannot resolve the next hop; nothing more to check
    if M.roomIsLava and M.roomIsLava(nxt) then return false end
    node = nxt
  end
  return true
end

-- Patrol step (boss hunt). Once the grid is swept there are no unexplored exits,
-- but a boss ripple (every 5th) spawns the boss at the end in some already-cleared
-- room -- so we re-visit visited rooms round-robin (a refilling, sorted queue) and
-- let the basher clear whatever we find. Returns the first walked-edge step toward
-- the next room to re-check, or nil if nothing is reachable. Bumps `patrolLoops`
-- each time the queue refills (a full loop), which caps the fruitless hunt.
function M._nextPatrolStep()
  if not (MAP and MAP.current and MAP.rooms) then return nil end
  local cur = MAP.current
  if not M.explore.patrolQueue or #M.explore.patrolQueue == 0 then
    M.explore.patrolQueue = {}
    for num, r in pairs(MAP.rooms) do
      -- Only re-visit 4x4 grid rooms; skip the pure-vertical holding room (a boss
      -- never spawns there, and pathing to it is what tried to walk `up`).
      if r.visited and num ~= cur and roomHasPlanarExit(num) then
        table.insert(M.explore.patrolQueue, num)
      end
    end
    table.sort(M.explore.patrolQueue)
    M.explore.patrolLoops = (M.explore.patrolLoops or 0) + 1
  end
  while #M.explore.patrolQueue > 0 do
    local t = M.explore.patrolQueue[1]
    if t == cur or not (MAP.rooms[t] and MAP.rooms[t].visited) then
      table.remove(M.explore.patrolQueue, 1) -- reached it / it's gone: advance
    elseif M.roomIsLava and M.roomIsLava(t) then
      -- NEVER PATROL INTO LAVA (v4.7.318). The sweep and the backtrack learned this in
      -- v4.7.256; the patrol never did -- its only filter was `planarStep`, so once the grid was
      -- swept it round-robined every visited room INCLUDING the lava one, and a denizen left
      -- standing in it made that room the one the patrol kept returning to. Each return is
      -- 5,890 unblockable on entry before a single swing. If the boss spawns in a lava room the
      -- patrol cannot reach it -- that is the honest "MOVE MANUALLY" case, not a room to keep
      -- dying in.
      table.remove(M.explore.patrolQueue, 1)
    else
      local steps = MAP.path(cur, t, condemnedStep)
        or (MAP.pathKnown and MAP.pathKnown(cur, t, condemnedStep))
      -- Skip a target whose first step is non-planar: that's the holding room (up
      -- out of the grid). The boss spawns in the 4x4, never the entry holding room.
      -- And skip one whose first step is a known lava EDGE (v4.7.318) -- the same first-step
      -- test the sweep's backtrack applies, for the same reason: every step is re-decided on
      -- arrival, so refusing the first step is enough to never traverse the route.
      -- Whole-path lava test since v4.7.319 (see _pathIsLavaFree): a target whose only route
      -- runs through lava is skipped here rather than walked toward and refused on arrival.
      if steps and #steps > 0 and planarStep(steps[1]) and M._pathIsLavaFree(cur, steps) then
        return steps[1]
      end
      table.remove(M.explore.patrolQueue, 1) -- unreachable / non-planar / lava route: skip
    end
  end
  return nil
end

-- ---------------------------------------------------------------------------
-- A BOSS THAT RUNS AWAY (v4.7.255)
-- ---------------------------------------------------------------------------
-- User, 2026-08-11: "When fighting this boss, we need to follow him out and continue
-- attacking."
--
--   Lyaeus, the travelling bard flails in panic.
--   His fingers plucking a plaintive melody on his lyre, a satyri bard strolls out to the
--   southeast, the sorrowful music gradually fading in his wake.
--
-- Two lines, and they name him DIFFERENTLY: the panic line uses the boss's proper name and the
-- departure line uses the generic denizen description. Neither alone is enough -- the panic
-- line says WHO but not where, the departure line says WHERE but, under its generic name,
-- could be any wandering denizen. So the panic latches the identity and the next departure
-- within PANIC_WINDOW supplies the direction.
--
-- Boss ripples end when the boss dies, so a boss that walks out is not a fight we can decline:
-- leaving him alone means the ripple never closes. That is the opposite of every other "should
-- we move?" decision in this module, which is why it gets its own path rather than a flag on
-- the sweep.
local PANIC_WINDOW = 6   -- seconds a panic stays fresh enough to explain a departure
local MAX_CHASES = 4     -- per ripple; a boss kiting us across the grid is its own hazard

-- Do the panicking name and the ripple's Objective boss refer to the same creature? Loose on
-- purpose: the Objective line and the room line rarely word a denizen identically. When we do
-- not know the boss at all we allow it -- something we were fighting just panicked, and that
-- is the case the user is describing.
function M._isBossName(name)
  local boss = M.run and M.run.boss
  if type(boss) ~= "string" or boss == "" then return true end
  if type(name) ~= "string" or name == "" then return false end
  local a, b = name:lower(), boss:lower()
  return a:find(b, 1, true) ~= nil or b:find(a, 1, true) ~= nil
end

function M.onDenizenPanic(name)
  if not inMnem() then return end
  if not M._isBossName(name) then return end
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.bossPanicAt = (getEpoch and getEpoch()) or 0
  ataxiaTemp.bossPanicName = name
end

-- Should we follow something that just left in `dir`? Split out from the send so the decision
-- is unit-testable, and so every refusal has a nameable reason rather than a silent `return`.
function M._chaseRefusal(dir)
  if not inMnem() then return "not in the tower" end
  if not (ataxiaBasher and ataxiaBasher.enabled) then return "basher off" end
  if not (MAP.normDir and MAP.normDir(dir)) then return "no direction" end
  local at = ataxiaTemp and tonumber(ataxiaTemp.bossPanicAt)
  local nowT = (getEpoch and getEpoch()) or 0
  if not at or (nowT - at) > PANIC_WINDOW then return "nothing panicked recently" end
  -- NEVER chase while leaving. Escape mode, a swarm recovery and lava all mean the room we are
  -- standing in is already losing us the fight; adding a pursuit to that is how a retreat turns
  -- into a death. The boss keeps until we are fit.
  --
  -- NAVIGATION is the first of that group as of v4.7.263. The boon screen IS the ripple ending,
  -- so a boss cannot still be alive and fleeing -- and a chase spends the per-ripple budget,
  -- arms a 5s move lock that then collides with the GO resume, and walks us off the holding
  -- square while the user is reading a menu. Deliberately placed AFTER the panic-freshness check
  -- above so an ordinary wandering denizen still refuses silently.
  local nav = M._navRefusal()
  if nav then return nav end
  if ataxiaTemp.escapeMode then return "escaping" end
  if M.roomLava and M.roomLava() then return "lava" end
  if M.swarm and M.swarm.state == "recovering" then return "recovering" end
  -- Defaulted, not conditional: a guard that evaporates because the config is missing a key
  -- fails in the wrong direction -- it would chase a boss at crash HP on a fresh profile.
  -- 35 is the same escapeAt default the swarm ladder documents.
  local s = M._cfg and M._cfg()
  local esc = (s and s.swarm and tonumber(s.swarm.escapeAt)) or 35
  local hp = ((ataxiaBasher_safeHpp and ataxiaBasher_safeHpp()) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hpp)) -- the estimate while health is hidden (basher/018)
  if hp and hp <= esc then return "too hurt to chase" end
  if (tonumber(ataxiaTemp.bossChases) or 0) >= MAX_CHASES then return "chase budget spent" end
  return nil
end

-- Does the departure line itself name the creature that panicked? POSITIVE EVIDENCE ONLY, and the
-- asymmetry is the point: Celepharn's departure carries his proper name
-- ("...accompanies Celepharn as he departs east."), while Lyaeus's carries only a generic
-- description ("a satyri bard strolls out to the southeast"). So a match confirms; a non-match
-- proves NOTHING and must never veto, or the boss this whole path was written for stops being
-- followed. Compared on the FIRST WORD of the panicked name, since the panic line carries a
-- comma-title ("Celepharn, High Priest of Life") the room line does not repeat.
function M._fledLineNames(lineText)
  local name = ataxiaTemp and ataxiaTemp.bossPanicName
  if type(lineText) ~= "string" or type(name) ~= "string" then return false end
  local first = name:match("^([%a']+)")
  if not first or #first < 3 then return false end
  return lineText:lower():find(first:lower(), 1, true) ~= nil
end

function M.onDenizenFled(dir, lineText)
  local named = M._fledLineNames(lineText)
  local why = M._chaseRefusal(dir)
  if why then
    -- Only worth saying when we knew who ran: otherwise this fires on every wandering denizen.
    if ataxiaTemp and ataxiaTemp.bossPanicAt and why ~= "nothing panicked recently" then
      M._exploreEcho("<grey>" .. tostring(ataxiaTemp.bossPanicName or "the boss")
        .. " fled " .. tostring(dir) .. " -- not following (" .. why .. ").")
    end
    return
  end
  ataxiaTemp.bossChases = (tonumber(ataxiaTemp.bossChases) or 0) + 1
  ataxiaTemp.bossPanicAt = nil -- consumed: one departure per panic
  local short = MAP.shortDir(MAP.normDir(dir))
  M._queueMove({ "stand", short }) -- one entry (v4.7.515)
  M._tacticalArm(short) -- a lost chase times out without condemning a real exit
  M._exploreEcho("<gold>" .. tostring(ataxiaTemp.bossPanicName or "the boss")
    .. " fled<reset> -- following <cyan>" .. short .. "<reset> ("
    .. ataxiaTemp.bossChases .. "/" .. MAX_CHASES .. ")"
    -- Which evidence identified the runner. Worth printing because the two are not equally
    -- strong: a named departure is proof, a panic window is an inference, and when a chase goes
    -- to the wrong room that distinction is the first thing worth knowing.
    .. (named and "." or " <grey>[by panic window]<reset>."))
end

-- ---------------------------------------------------------------------------
-- LAVA -- THE ONE ROOM WE LEAVE BY ANY DOOR (v4.7.254)
-- ---------------------------------------------------------------------------
-- User, 2026-08-11: "We need to move rooms if the room is lava."
--
--   In the depths of a murky lake.
--   Molten lava bubbles and churns. ...
--   You see exits leading east and northwest.
--   You splash into boiling lava!
--   Health lost: 5890 (unblockable).
--   ... You continue to struggle in the boiling grasp of the lava as it eats away at your body.
--   Health lost: 5890 (unblockable).
--
-- FIVE THOUSAND EIGHT HUNDRED AND NINETY, UNBLOCKABLE, PER TICK, against the 10,939 HP in that
-- prompt. That is 54% of the pool a tick: two of them is a death, and "unblockable" means no
-- shield, no barrier and no resistance changes it. Every other hazard in this module can be
-- fought through or healed against -- Ablaze is ~1,200 and only gates the hover. This one
-- cannot be traded with at all, so it gets the only unconditional "leave now" in the sweep.
--
-- THIS IS THE EXCEPTION TO THE VALIDATED-ROUTE RULE. The escape ladder deliberately refuses to
-- leave by an unvalidated exit (user decision, v4.7.243) because a wrong door there costs a
-- move and some HP. Here staying costs half the health pool per tick, so ANY door beats the
-- floor -- including one we have never walked.
M.explore.lavaRooms = M.explore.lavaRooms or {}
-- LAVA IS ALSO REMEMBERED AS AN EDGE (v4.7.256), and that is the half that actually saves us.
--
-- Marking the ROOM only helps if we can tell that an exit leads to it, and `_exitTarget` returns
-- nil whenever gmcp has not filled a destination id -- which is exactly the case for a
-- neighbour we have not visited. So "room 512 is lava" is unusable from the room next door.
--
-- At the instant we splash we know something better: which room we came FROM and which way we
-- walked. "From room P, going north, is lava" needs no destination id from anyone, and it is
-- the form both the sweep and the escape ladder can act on.
M.explore.lavaEdges = M.explore.lavaEdges or {}

-- EVERYTHING KEYED BY ROOM NUMBER DIES WITH THE RIPPLE (v4.7.260).
--
-- The tower draws each ripple's 4x4 from a POOL OF REAL ROOMS, and the same gmcp id comes back
-- on a later level with a different layout and different affixes. So a room number is only a
-- name for "this cell, this ripple" -- and every table below is keyed by one.
--
-- The bill: a user opened ripple 2 in a cavern whose sole exit was north, and `mnem explore why`
-- answered `north -> 65420 REFUSED: leads into lava`. We had never glanced north, let alone
-- stepped in it. The lava was remembered from an EARLIER ripple that happened to reuse the id,
-- and the only thing that had ever cleared it was a package reload. The sweep then reported
-- "grid swept -- nowhere left to patrol" and switched off with one room mapped.
--
-- `MAP.reset()` already draws exactly this line -- it is called on ripple change and on a fresh
-- tower entry, and it throws the whole room graph away. This hangs off it so there is ONE
-- definition of "the old level's room numbers mean nothing now", rather than two that drift.
--
-- `failed` is the same hazard and was carrying the same way: an exit condemned on the old level
-- (a wall, or an invented dementia exit) stayed condemned on a level where it is a real door.
function M.onRippleReset()
  -- THE FLYER LATCH IS PER RIPPLE (deep review, v4.7.321). S.grounded was cleared only by
  -- S.onRipple, which only the explorer's resume/on paths call -- a missed boon screen carried
  -- "no flying" into the whole next ripple. This is the genuine ripple boundary (MAP.reset).
  if M.swarm then M.swarm.grounded = nil end
  -- THE LOCK RETREAT IS PER RIPPLE TOO (2026-12-01). Its bound and its way back are keyed by room
  -- NUMBER, and the tower reuses numbers across ripples: same boundary, same reason as the latch.
  if M.swarm then M.swarm._lockRetreats, M.swarm._lockReturn = {}, nil end
  -- THE ESCAPE BOUND (2026-12-07, 009 S._escapeBoundState): its stalled returns are keyed by room number too.
  if ataxiaTemp then ataxiaTemp.escapeBound = nil end
  M.explore.lavaRooms = {}
  M.explore.lavaEdges = {}
  M.explore.greaterEdges = {} -- a room number is not a place (v4.7.260): the record dies with the ripple
  M.explore.glance = nil
  if M._glanceT then pcall(killTimer, M._glanceT); M._glanceT = nil end
  if M._glanceLineOff then M._glanceLineOff() end
  if ataxiaTemp then ataxiaTemp.mnemLavaPlan = nil end
  M.explore.failed = {}
  M.explore.fromRoom = nil
  M.explore.fromDir = nil
  M.explore._noExitLooks = nil
  M.explore._noExitHolds = nil
  M.explore._retriedFailed = nil
  if ataxiaTemp then ataxiaTemp.mnemWalls = nil end -- the server's walls and the wall count
  if ataxiaTemp then ataxiaTemp.mnemPanicRooms = nil end -- the panics per room (M._panicHeld)
  -- The Bravado clock (009 S._hitRunApplies) is per room AND per ripple: M.explore is saved and the tower reuses room
  -- numbers, so an old stamp in a room of the same number would start a cycle on arrival (review 2026-12-07).
  M.explore.fightingRoom, M.explore.fightingAt = nil, nil
  ataxiaTemp = ataxiaTemp or {}
  -- The bleed wait (M._bleedWaitReset): a watch of the last ripple must not release this ripple's bleed.
  -- 008 loads after 005's first MAP.reset, so the helper may not exist yet.
  if M._bleedWaitReset then M._bleedWaitReset() end
  -- MAX_CHASES is documented "per ripple" and was only ever reset on reload.
  ataxiaTemp.bossChases, ataxiaTemp.bossPanicAt = nil, nil
  -- The lava EPISODE is stateful as of v4.7.262 (anchor room, stray-tick count, chosen door).
  -- All three are about a specific room on a specific level, so they die with the ripple too.
  ataxiaTemp.mnemLavaAt, ataxiaTemp.mnemLavaRoom = nil, nil
  ataxiaTemp.mnemLavaStray, ataxiaTemp.mnemLavaDir = nil, nil
  -- The gravehands once-per-room record is keyed on a room NUMBER, and the tower reuses numbers
  -- across ripples (MAP.reset says so) -- a reused room read as already summoned-in and was
  -- skipped, in exactly the rooms Graveborn wants covered (v4.7.351, deep review).
  ataxiaTemp.infTyrannyRoom, ataxiaTemp.gravehandsAt = nil, nil
  ataxiaTemp.gravehandsSeen, ataxiaTemp.gravehandsRetried = nil, nil
end

-- A MARK MUST CARRY ITS REASON (v4.7.262). Both lava tables stored a bare `true`, so when a
-- refusal turned out to be wrong there was nothing anywhere -- screen, memory or disk -- saying
-- WHEN it was recorded, on which ripple, or which room we were burning in at the time. The live
-- 67777 incident could only be attributed by reconstructing the module offline. The value is now
-- a record; every other predicate here was already a truthiness test, so this `== true` was the
-- only thing that had to change.
function M.roomIsLava(key)
  return key ~= nil and M.explore.lavaRooms[key] ~= nil
end

-- Would stepping `dir` out of `num` put us in lava? True on either the remembered edge or a
-- known destination room.
function M.edgeIsLava(num, dir)
  local nd = MAP.normDir and MAP.normDir(dir)
  if not (num ~= nil and nd) then return false end
  local byEdge = M.explore.lavaEdges[num]
  if byEdge and byEdge[nd] then return true end
  local tgt = M._exitTarget and M._exitTarget(num, nd)
  return M.roomIsLava(tgt)
end

-- Where an exit leads, as a room key, or nil when we cannot tell. Works in both worlds: with
-- honest ids the exit table carries the destination; under dementia the destination is an
-- invention but the dead-reckoned cell is computable from our own position.
function M._exitTarget(num, dir)
  local r = MAP.rooms and MAP.rooms[num]
  if not r then return nil end
  if MAP.drActive and MAP.drActive() then
    local off = MAP.OFFSETS and MAP.OFFSETS[dir]
    if not (off and r.x and r.y) then return nil end
    return MAP.drKey(r.x + off[1], r.y + off[2])
  end
  local dest = r.exits and r.exits[dir]
  if type(dest) == "number" and dest > 0 then return dest end
  return nil
end

-- The door to take out of lava. Ordered by what we KNOW rather than by what the sweep wants:
--   1. back the way we came -- we were just standing there, so it is provably not lava;
--   2. any planar exit whose destination is not a room we have already burned in;
--   3. any planar exit at all.
-- Non-planar is excluded for the usual reason (`up` climbs out of the grid), except that
-- `down` stays eligible if it is genuinely all there is -- drowning beats boiling.
-- HOW WE GOT INTO THE ROOM WE ARE STANDING IN -- returns fromKey, longDir, or nil plus the
-- REASON we cannot say (v4.7.262). A falsy guard carrying no reason is why the 67777 refusal
-- went unexplained for a whole session.
--
-- The preference order IS the fix. `MAP._lastArrival` is written by the single owner of arrivals
-- and is true for tumbles and drags as well as sweep steps. The explorer's armed pair is only a
-- fallback, and only where the MAP can prove it adjacent -- `from ~= cur`, the old guard, proves
-- nothing whatsoever, since every other room on the grid satisfies it.
function M._inbound()
  local cur = MAP and MAP.current
  if cur == nil then return nil, nil, "no current room" end
  local a = MAP._lastArrival
  if a and a.to == cur and a.from ~= nil and a.from ~= cur then
    local nd = MAP.normDir and MAP.normDir(a.dir)
    if nd then return a.from, nd, nil end
  end
  local from = M.explore.fromRoom
  local fdir = MAP.normDir and MAP.normDir(M.explore.fromDir)
  if from == nil or not fdir then return nil, nil, "no inbound movement recorded" end
  if from == cur then return nil, nil, "the armed move never left the room" end
  local r = MAP.rooms and MAP.rooms[from]
  if not r then return nil, nil, "armed anchor " .. tostring(from) .. " is not a known room" end
  if (r.edges and r.edges[fdir] == cur) or (r.exits and r.exits[fdir] == cur) then
    return from, fdir, nil
  end
  return nil, nil, "armed anchor " .. tostring(from) .. " " .. fdir .. " does not lead to "
    .. tostring(cur) .. " -- something moved us without arming"
end

-- Just the DIRECTION we came in by, for the escape chooser. Deliberately NOT gated on knowing
-- the room: "back the way we came is provably not lava" needs the direction, not the id.
function M._inboundDir()
  local _, d = M._inbound()
  if d then return d end
  local from, cur = M.explore.fromRoom, MAP and MAP.current
  if from ~= nil and cur ~= nil and from == cur then return nil end -- our own escape arm
  return MAP.normDir and MAP.normDir(M.explore.fromDir)
end

function M._lavaExit()
  local cur = MAP and MAP.current
  local r = cur and MAP.rooms and MAP.rooms[cur]
  if not r then return nil end

  -- SORTED, not pairs order -- see the reasoning below; built once and reused by both the
  -- unexplored pass and the fallback pass.
  local dirs = {}
  for d in pairs(r.exits) do dirs[#dirs + 1] = d end
  table.sort(dirs)

  -- UNEXPLORED OUTRANKS THE PREVIOUS ROOM (user-directed, 2026-09-03, live log: exits north and
  -- west, "back" fell through to the alphabetical fallback and picked north -- the room we had
  -- JUST LEFT -- while west led into the grid we had not swept yet). A forced lava move that
  -- lands us back in an already-cleared room is a wasted sweep step; `MAP.unexploredExits` is
  -- the exact set the ordinary sweep already treats as progress, so re-using it here means the
  -- escape door and the sweep's own step selector agree. Still excludes a KNOWN lava
  -- destination -- an unexplored room CAN be lava, that is what "unexplored" means, but the
  -- worst case is one more tick of damage before the next struggle line re-picks a door, where
  -- refusing to explore never recovers the sweep.
  local unexplored = {}
  for _, d in ipairs(MAP.unexploredExits(cur) or {}) do unexplored[d] = true end
  for _, d in ipairs(dirs) do
    -- `edgeIsLava` here too (v4.7.319): an unexplored door cannot carry a lava edge by
    -- construction, so this changes nothing today -- but every other pass uses it and the
    -- documented rule is absolute; one exception invites the next.
    if MAP.OFFSETS[d] and unexplored[d] and not M.edgeIsLava(cur, d) then
      return MAP.shortDir(d)
    end
  end

  -- FORWARD BEATS BACK, EVEN WHEN FORWARD IS ALREADY WALKED (v4.7.318, user-directed, from a
  -- death). The entry damage is SUNK: "Once we enter the room, we already take the damage. So
  -- there is no point in leaving immediately." Retreating the way we came buys nothing against
  -- the hit already taken -- and it guarantees paying it AGAIN, because whatever drew us into
  -- this room (a denizen in it, or an exit beyond it) is still there, and the sweep or the
  -- patrol will route straight back in. The death log: enter, 5,890, retreat north, re-enter for
  -- the phantom grizzly, 5,890, retreat, re-enter... until dead. Passing THROUGH pays once.
  --
  -- The pass above only ranked UNEXPLORED forward doors ahead of back; in a room fought over
  -- many times (dozens of corpses in the log) every door has a walked edge, so it found nothing
  -- and fell through to "back". This pass ranks ANY forward door -- walked or not, planar, not
  -- known lava -- ahead of back. Back is now the last resort before the blind fallback: still
  -- provably not lava, but the door most likely to bring us straight back here.
  -- `edgeIsLava`, not `lavaRooms[_exitTarget(...)]` (deep review, v4.7.318): `_exitTarget`
  -- returns nil for a prose-sourced exit (destination 0), so a neighbour we previously splashed
  -- into FROM THIS ROOM is invisible to the room test -- but `lavaEdges[cur][d]` remembers that
  -- door, and edgeIsLava is the OR of both facts. Two adjacent lava rooms is exactly the case.
  local inbound = M._inboundDir()
  local backLong = inbound and MAP.OPPOSITE and MAP.OPPOSITE[inbound]
  for _, d in ipairs(dirs) do
    if MAP.OFFSETS[d] and d ~= backLong and not M.edgeIsLava(cur, d) then
      return MAP.shortDir(d)
    end
  end

  -- THE INBOUND DIRECTION, NOT THE LAST ARMED ONE (v4.7.262). onLava calls `_tacticalArm(dir)`
  -- with the ESCAPE direction, and the struggle line re-fires every tick -- so from tick 2 this
  -- read `fromDir` = the escape direction and took its OPPOSITE, turning us straight back INTO
  -- the room we were fleeing toward and abandoning the one door the comment below calls provably
  -- safe. Each send is `queue addclear`, which REPLACES the queued line, so the LAST tick before
  -- balance is the one that executed; and only tick 1 prints the banner, which is why the flip
  -- never appeared in any log. `_inboundDir` rejects an anchor equal to the current room --
  -- exactly what `_tacticalArm` writes -- so the read is now stable across ticks.
  local back = M._inboundDir()
  back = back and MAP.OPPOSITE and MAP.OPPOSITE[back]
  if back and r.exits[back] ~= nil and MAP.OFFSETS[back] then
    return MAP.shortDir(back)
  end

  -- Reuses the same sorted `dirs` built above -- an unordered scan means the same room could
  -- pick a different door on different runs, which makes the behaviour unreproducible in
  -- exactly the situation where we most want to be able to read the log afterwards, and it
  -- made the back-direction preference above untestable, because whether it mattered was a
  -- coin flip.
  local fallback
  for _, d in ipairs(dirs) do
    if MAP.OFFSETS[d] then
      -- Same edge-aware test as the forward pass above (deep review, v4.7.318); this pass had
      -- the room-only check since v4.7.254.
      if not M.edgeIsLava(cur, d) then return MAP.shortDir(d) end
      fallback = fallback or MAP.shortDir(d)
    elseif d == "down" then
      fallback = fallback or MAP.shortDir(d)
    end
  end
  return fallback
end

-- Fired by the lava lines (triggers mnemosyne/064). Idempotent per tick: the struggle line
-- repeats every tick and each one re-sends, because a move that was eaten must be retried --
-- there is no budget worth preserving when the alternative is dying in place.
function M.onLava(lineText)
  if not inMnem() then return end
  ataxiaTemp = ataxiaTemp or {}
  local nowT = (getEpoch and getEpoch()) or 0
  local cur = MAP and MAP.current
  local entry = type(lineText) == "string"
    and lineText:find("splash into boiling lava", 1, true) ~= nil
  local at = tonumber(ataxiaTemp.mnemLavaAt)
  local live = at ~= nil and (nowT - at) <= M.LAVA_EPISODE_GAP
  local anchor = ataxiaTemp.mnemLavaRoom

  -- A STRUGGLE TICK NAMING A ROOM WE HAVE LEFT IS A LINE ABOUT THE PAST (v4.7.262). The two
  -- patterns mean different things: the splash is the ENTRY and always speaks for the room we
  -- are in now, while the struggle is the TICK -- and a buffered tick can be processed AFTER the
  -- escape's gmcp.Room has already moved MAP.current. Acting on it marks a perfectly good room
  -- as lava, condemns the escape edge (the one door we had just proven safe by walking it), and
  -- queues yet another move out of the room we legitimately reached.
  --
  -- Bounded, and deliberately so. ONE stray line is the race. A SECOND identical tick means we
  -- really are burning in a new room and the entry line was missed, so we adopt it. That caps
  -- the cost of being wrong at ONE tick of damage; refusing forever would cost a death, and this
  -- hazard kills in two. Never raise LAVA_STRAY_TICKS above 1 -- two discarded ticks is 11,780
  -- unblockable, which is a death at the observed pool -- and never apply this to the entry line.
  if (not entry) and live and anchor ~= nil and cur ~= nil and cur ~= anchor then
    local stray = (tonumber(ataxiaTemp.mnemLavaStray) or 0) + 1
    ataxiaTemp.mnemLavaStray = stray
    if stray <= M.LAVA_STRAY_TICKS then
      return M._exploreEcho("<indian_red>lava tick ignored<reset> -- it names "
        .. tostring(anchor) .. " and we are already in " .. tostring(cur)
        .. " (stray " .. stray .. "/" .. M.LAVA_STRAY_TICKS .. ").")
    end
    M._exploreEcho("<indian_red>second lava tick in " .. tostring(cur)
      .. "<reset> -- treating this room as lava too (entry line missed).")
  end
  ataxiaTemp.mnemLavaStray = nil

  -- THE BANNER RE-ARMS PER EPISODE. `first` was `not ataxiaTemp.mnemLavaAt`, and nothing ever
  -- nils that stamp except the lazy expiry inside M.roomLava, which nothing calls -- so every
  -- lava episode after the first in a session was completely SILENT. That is a large part of
  -- why phantom marking accumulated with no user-visible record of it happening.
  local first = (at == nil) or (nowT - at) > M.LAVA_EPISODE_GAP
  ataxiaTemp.mnemLavaAt = nowT
  ataxiaTemp.mnemLavaRoom = cur
  if cur then
    M.explore.lavaRooms[cur] = { at = nowT, cur = cur,
      ripple = tonumber(M.run and M.run.ripple) or 0,
      why = entry and "splashed in" or "struggle tick" }
  end

  -- Record the way IN, so the room next door can refuse the step even though it has no
  -- destination id for this room. The witness is the MAP's resolved arrival, NOT the pair the
  -- explorer armed -- see M._inbound. A refusal is ECHOED: an edge we declined to condemn is
  -- exactly the fact that was missing when a phantom refusal had to be diagnosed offline.
  local from, fdir, whyNot = M._inbound()
  if from and fdir then
    M.explore.lavaEdges[from] = M.explore.lavaEdges[from] or {}
    M.explore.lavaEdges[from][fdir] = { at = nowT, cur = cur,
      ripple = tonumber(M.run and M.run.ripple) or 0, why = "walked in" }
  elseif whyNot then
    M._exploreEcho("<indian_red>lava edge NOT recorded<reset> -- " .. whyNot .. ".")
  end

  -- Hold the attack dispatcher: every attack sends `queue addclearfull`, which would wipe the
  -- move we are about to queue. Same rule as every other queued non-attack action.
  if M.swarm and M.swarm.escapeOn then pcall(M.swarm.escapeOn, "LAVA") end

  -- Abandon any tactic in flight. A funnel or a pull is a plan for a room we can survive.
  if M.swarm and M.swarm.state and M.swarm.state ~= "idle" and M.swarm.reset then
    pcall(M.swarm.reset, "lava")
  end

  -- ONE DOOR PER EPISODE (v4.7.262). `_lavaExit` re-derives the exit on every struggle tick, and
  -- the ticks are not independent: `_tacticalArm` below overwrites explore.fromDir with the
  -- ESCAPE direction, so from tick 2 the "back the way we came" preference cannot resolve and
  -- the sorted planar scan answers instead -- a DIFFERENT door, chosen alphabetically. Since
  -- each send is `queue addclear` (it REPLACES the queued line), whichever tick lands last before
  -- balance is the one that executes, so alternating doors is not a cosmetic inconsistency: it is
  -- a coin flip over which way we actually leave, re-flipped every tick.
  --
  -- Remembering beats re-deriving. Re-validated against the room's exits each time so a stale
  -- direction can never strand us, and released when the episode ends.
  local dir
  -- THE PLANNED DOOR (v4.7.318). If a glance saw this room was lava before we stepped in, the
  -- forward door was chosen then; use it rather than deriving one under fire. Matched to THIS
  -- entry (same origin room and direction), validated against the room's real exits, and spent.
  -- GATED ON THE SPLASH, NOT ON THE EPISODE FLAG (v4.7.319, deep review, probe-confirmed).
  -- `first` is "no lava tick in the last LAVA_EPISODE_GAP seconds" -- episode TIMING. Escape
  -- lava room X, arrive clean, glance B, enter B within 6s of X's last tick: `first` is false,
  -- the plan for B was silently skipped and left unconsumed, and X's REMEMBERED door was sent
  -- into B, validated only by "that exit exists" -- in the probe, `n`, the way we came. The
  -- splash line IS a room entry; that is the event the plan was made for.
  -- AND LAVA-CHECKED (deep review x3): at glance time the neighbour's exits carry no ids, so the
  -- splash is the first moment `edgeIsLava` can be asked -- without it the plan sent us from one
  -- lava room straight into a KNOWN second one where `_lavaExit` would have chosen `w`.
  local plan = ataxiaTemp.mnemLavaPlan
  if entry and plan and from and fdir and plan.room == from and plan.dir == fdir then
    ataxiaTemp.mnemLavaPlan = nil
    local r = cur and MAP.rooms and MAP.rooms[cur]
    if plan.fwd and r and r.exits and r.exits[plan.fwd] ~= nil
       and not (M.edgeIsLava and M.edgeIsLava(cur, plan.fwd)) then
      dir = MAP.shortDir(plan.fwd)
      M._exploreEcho("<indian_red>LAVA as glanced<reset> -- passing through by the planned door.")
    end
  end
  -- The remembered door is for the SAME room's struggle ticks (v4.7.262). Re-entering a
  -- different lava room inside the episode gap must not inherit it (v4.7.319): `anchor` is the
  -- episode's room as it stood BEFORE this line updated it. And it, too, is lava-checked now.
  local remembered = (not first) and anchor == cur and ataxiaTemp.mnemLavaDir or nil
  if remembered then
    local r = cur and MAP.rooms and MAP.rooms[cur]
    local nd = MAP.normDir and MAP.normDir(remembered)
    if r and r.exits and nd and r.exits[nd] ~= nil
       and not (M.edgeIsLava and M.edgeIsLava(cur, nd)) then dir = remembered end
  end
  dir = dir or M._lavaExit()
  ataxiaTemp.mnemLavaDir = dir
  if not dir then
    -- No exit we know of. Ask -- the exits line is parsed (005) and QL is free -- and say so,
    -- because this is the one situation where the sweep genuinely cannot save us.
    if (nowT - (tonumber(ataxiaTemp.mnemLavaQlAt) or 0)) >= 2 then
      ataxiaTemp.mnemLavaQlAt = nowT
      send("ql", false)
    end
    M._exploreEcho("<indian_red>LAVA and no exit known<reset> -- looking. <a_darkmagenta>MOVE MANUALLY.")
    return
  end

  M._queueMove({ "stand", dir }) -- one entry (v4.7.515)
  M._tacticalArm(dir) -- so a lost move times out without condemning a real exit
  if first then
    M._exploreEcho("<indian_red>BOILING LAVA<reset> (5890/tick, unblockable) -- leaving by <cyan>"
      .. dir .. "<reset> immediately.")
  end
end

-- True while lava is still eating us. Lazy expiry like roomAblaze: leaving the room stops the
-- struggle line, and no "you climb out" line has ever been captured.
function M.roomLava()
  local at = ataxiaTemp and tonumber(ataxiaTemp.mnemLavaAt)
  if not at then return false end
  local nowT = (getEpoch and getEpoch()) or 0
  if (nowT - at) > 6 then ataxiaTemp.mnemLavaAt = nil; return false end
  return true
end

-- `mnem explore why` -- answer "why is the sweep not moving?" from the GAME's state rather
-- than from reading the source (v4.7.259).
--
-- Everything printed here is something a wrong answer would have made obvious at a glance:
-- whether we are even in the tower, whether the room is recorded at all, what exits gmcp gave
-- us versus which we have walked, the grid bounding box (a box already wider than GRID means
-- the coordinates are wrong and every geometric refusal below is suspect), and the reason each
-- individual exit was refused.
function M.exploreWhy()
  local cur = MAP and MAP.current
  M._exploreEcho("<white>why<reset> -- sweep diagnostics")
  cecho("\n  <NavajoWhite>in tower:   " .. (inMnem() and "<green>yes" or "<red>no")
    .. "   <NavajoWhite>explore: " .. (M.explore.on and "<green>on" or "<red>off")
    .. "   <NavajoWhite>moving: " .. (M.explore.moving and "<yellow>yes" or "<DimGrey>no"))
  cecho("\n  <NavajoWhite>dead reckoning: "
    .. ((MAP.drActive and MAP.drActive()) and "<yellow>ON (dementia)" or "<DimGrey>off"))
  cecho("\n  <NavajoWhite>" .. M._glanceLine())
  cecho("\n  <NavajoWhite>brazier:    <DimGrey>" .. (mnemConvocation == true
    and ("Convocation held; last pick: " .. tostring(M.explore._brazierWhy or "sent or not yet checked"))
    or "no Convocation boon"))
  if not cur then
    cecho("\n  <red>no current room<reset> -- nothing to decide from.\n")
    return
  end
  local r = MAP.rooms and MAP.rooms[cur]
  cecho("\n  <NavajoWhite>room:       <white>" .. tostring(cur)
    .. (r and (" <DimGrey>(" .. tostring(r.name or "?") .. ")") or " <red>NOT RECORDED"))
  if not r then cecho("\n"); return end

  local minx, maxx, miny, maxy = MAP.bounds()
  local n = 0
  for _ in pairs(MAP.rooms) do n = n + 1 end
  if minx then
    local w, h = maxx - minx + 1, maxy - miny + 1
    local g = tonumber(MAP.GRID) or 4
    cecho("\n  <NavajoWhite>grid:       <white>" .. w .. "x" .. h .. "<reset> over " .. n .. " rooms"
      .. ((w > g or h > g) and " <red>(LARGER THAN " .. g .. "x" .. g
          .. " -- coordinates are wrong, geometry refusals below are suspect)" or ""))
  else
    cecho("\n  <NavajoWhite>grid:       <DimGrey>nothing placed<reset> (" .. n .. " rooms)")
  end

  local any = false
  for d, dest in pairs(r.exits or {}) do
    any = true
    local walked = r.edges and r.edges[d]
    local why = M._stepRefusal(cur, d)
    cecho("\n    <white>" .. d .. "<reset> -> " .. tostring(dest)
      .. (walked and " <DimGrey>[walked]" or "")
      .. (walked and "" or (why and (" <red>REFUSED: " .. why) or " <green>USABLE")))
  end
  if not any then
    -- The case worth shouting about: the game printed exits in prose and gmcp gave us none.
    cecho("\n    <red>gmcp reported NO EXITS for this room<reset> -- if the room description"
      .. " listed some, that is the fault.")
  end

  -- THE LEDGER (v4.7.262). Every consumer of these tables printed only their EFFECT ("REFUSED:
  -- leads into lava"), so when the effect was wrong there was nothing left to inspect -- the
  -- live 67777 refusal had to be attributed by reconstructing the module offline. Print the
  -- facts themselves, with provenance, and print the two candidate answers to "how did we get
  -- here" side by side: the map's witnessed arrival, and the pair the explorer merely ARMED.
  -- Seeing those disagree is the whole diagnosis at a glance.
  local ibFrom, ibDir, ibWhy = M._inbound()
  cecho("\n  <NavajoWhite>inbound:    " .. (ibFrom and ("<white>" .. tostring(ibFrom) .. " " .. ibDir)
    or ("<red>unknown<reset> <DimGrey>(" .. tostring(ibWhy) .. ")")))
  cecho("\n  <NavajoWhite>armed pair: <DimGrey>" .. tostring(M.explore.fromRoom) .. " "
    .. tostring(M.explore.fromDir))
  local marks = 0
  for key, rec in pairs(M.explore.lavaRooms or {}) do
    marks = marks + 1
    cecho("\n    <indian_red>lava room " .. tostring(key) .. "<reset> <DimGrey>"
      .. (type(rec) == "table"
          and ("ripple " .. tostring(rec.ripple) .. ", " .. tostring(rec.why))
          or "legacy mark, no provenance"))
  end
  for anchor, tbl in pairs(M.explore.lavaEdges or {}) do
    for d, rec in pairs(tbl) do
      marks = marks + 1
      cecho("\n    <indian_red>lava edge " .. tostring(anchor) .. " " .. d .. "<reset> <DimGrey>"
        .. (type(rec) == "table"
            and ("-> " .. tostring(rec.cur) .. ", ripple " .. tostring(rec.ripple))
            or "legacy mark, no provenance"))
    end
  end
  if marks == 0 then cecho("\n    <DimGrey>no lava recorded this ripple") end
  cecho("\n")
end

-- ---------------------------------------------------------------------------
-- Movement + tick loop
-- ---------------------------------------------------------------------------

-- ---------------------------------------------------------------------------
-- GLANCE RECON (v4.7.318, user-directed): look before stepping into a room we have never
-- walked into.
--
--   Glancing to the south, you see:
--   A long corridor. (indoors)
--   Molten lava bubbles and churns. The nebulous form of a phantom grizzly bear lumbers here. ...
--   You see exits leading north and east.
--
-- GLANCE is free and prints the neighbour's description AND its exits line. That is everything
-- the lava pass-through needs to know BEFORE paying the entry damage: that the room is lava, and
-- which door we will leave by. The user's rule is "enter and pass through" -- entry damage is
-- sunk either way, and a denizen in the lava is drawn out by us moving on -- so the glance never
-- refuses a room; it PLANS the exit, so that onLava fires the pre-chosen door on the splash line
-- instead of deriving one under fire. A dead-end lava room has no forward door; the plan is then
-- empty and onLava falls back to its own chooser (which will pick back), which the user accepted.
--
-- Only doors we have NEVER WALKED get a glance: a backtrack step is over a known edge and needs
-- no recon. The exits line arrives through the same one-shot glance token 005 already uses to
-- keep a neighbour's exits off our own room (v4.7.262), which now also PUBLISHES them here.
-- Bounded by GLANCE_TIMEOUT: while BLIND is up (the Monk/BM keeper, v4.7.315) the glance may
-- print nothing useful, and a recon that can stall the sweep is worse than no recon.
--
-- Denizens are NOT parsed out of the glanced prose -- the corpse lines alone make that a parser
-- with its own failure modes -- with ONE exception since v4.7.431: the "There are N <plural> here."
-- sentence, for greater elementals (below). The lava fact is one phrase, "Molten lava bubbles and
-- churns.", captured live 2026-09-18.
-- ---------------------------------------------------------------------------
M.explore.glance = M.explore.glance or nil -- { room, dir(long), at, done, lava, exits }

function M._glanceEnabled()
  local s = ataxia.settings and ataxia.settings.reporting
  return not (s and s.glance == false)
end

-- Should we glance before stepping `dirShort` from the current room?
function M._glanceWanted(dirShort)
  if not M._glanceEnabled() then return false end
  local cur = MAP and MAP.current
  local nd = MAP.normDir and MAP.normDir(dirShort)
  if not (cur and nd) then return false end
  if not (MAP.OFFSETS and MAP.OFFSETS[nd]) then return false end -- never glance down
  -- NOTHING TO SEE WHILE BLIND (v4.7.319, deep review). The Monk/BM keeper (v4.7.315) holds
  -- BLIND up in the tower too; a glance then prints nothing we parse, and the only release is
  -- the timeout -- one wasted second per never-walked door, ~16-24 a ripple, silently. The same
  -- GMCP key the keeper reads. (Single Minded Focus -- "you can no longer squint, glance, or
  -- observe" -- has no latch yet; it would belong here.)
  -- MINDSEYE RESTORES THE GLANCE (v4.7.432, user: "without blind and mindseye is the same
  -- thing"). Blind with no mindseye, the glanced room shows only "A mysterious entity abides."
  -- (live, 2026-10-21); with mindseye up it reads as if we were not blind, denizens included.
  -- The keeper in deffing/007 touches mindseye whenever we are blind, so this is the usual case.
  local d = ataxia.defences
  if d and d.blindness and not d.mindseye then return false end
  local r0 = MAP.rooms and MAP.rooms[cur]
  if r0 and r0.edges and r0.edges[nd] then return false end -- walked before: no recon needed
  -- A greater-elemental record that has EXPIRED earns a fresh look (v4.7.431): they roam, and
  -- the next glance decides whether the door still waits.
  local rec = M._greaterRec(cur, nd)
  if rec and not M._greaterHeld(cur, nd) then
    M.explore.greaterEdges[cur][nd] = nil
    return true
  end
  local g = M.explore.glance
  if g and g.done and g.room == cur and g.dir == nd then return false end -- already looked
  return true
end

-- ---------------------------------------------------------------------------
-- GREATER ELEMENTALS BEHIND A DOOR (v4.7.431, user: "We can use glance and squint to identify
-- rooms with more than one in a greater elemental room")
-- ---------------------------------------------------------------------------
-- The glanced prose names its denizens, and two or more of one kind print as ONE sentence:
--   "There are 2 greater fire elementals here."   (World Tree log, 2026-10-19, line 15)
-- That sentence sits mid-paragraph and a server wrap can split it, so every row of the glanced
-- block is collected (only while the header token is armed for OUR direction -- the onLavaSeen
-- proof) and the joined text is read once, at the resolve. A door with 2+ greaters behind it is
-- recorded for GREATER_SKIP seconds; _nextExploreStep takes it only when nothing else is left.
--
-- NOT DETECTED (no sample yet): two greaters of DIFFERENT kinds, which print two singular long
-- descriptions. The swarm module still isolates them the moment we stand in their room.
-- SQUINT is not used either: its output has never been captured.
local GREATER_SKIP = 45
M.explore.greaterEdges = M.explore.greaterEdges or {}

function M._greaterRec(num, dirLong)
  local t = M.explore.greaterEdges and M.explore.greaterEdges[num]
  return t and t[dirLong] or nil
end

-- Is the door `d` (long or short) out of room `num` one to leave for later?
function M._greaterHeld(num, d)
  local nd = (MAP.normDir and MAP.normDir(d)) or d
  local rec = M._greaterRec(num, nd)
  if not rec then return false end
  local age = ((getEpoch and getEpoch()) or 0) - (tonumber(rec.at) or 0)
  return age >= 0 and age < GREATER_SKIP
end

-- A ROOM THAT PANICKED US TWICE WAITS LIKE A GREATER-HELD DOOR (2026-12-04, ripple 29: six walks
-- into 64329, five panic tumbles out, death on the sixth). S._maybePanic counts each panic out of
-- a room here (ataxiaTemp.mnemPanicRooms, a session belief that dies with the ripple). From the
-- second one on, the sweep takes every other door and backtrack target first, and goes back in
-- only when nothing else is left: "heal up and then go back in" (user, 2026-08-06) still holds.
local PANIC_HOLD = 2
function M._notePanicRoom(num)
  if num == nil then return 0 end
  ataxiaTemp = ataxiaTemp or {}
  local t = ataxiaTemp.mnemPanicRooms
  if type(t) ~= "table" then t = {}; ataxiaTemp.mnemPanicRooms = t end
  t[num] = (tonumber(t[num]) or 0) + 1
  return t[num]
end

function M._panicHeldRoom(num)
  local t = ataxiaTemp and ataxiaTemp.mnemPanicRooms
  return num ~= nil and type(t) == "table" and (tonumber(t[num]) or 0) >= PANIC_HOLD
end

-- Does the door `d` out of `num` lead into such a room? The walked edge first, else the listed exit.
function M._panicHeld(num, d)
  local nd = (MAP.normDir and MAP.normDir(d)) or d
  local r = MAP.rooms and MAP.rooms[num]
  local to = (r and r.edges and r.edges[nd]) or M._exitTarget(num, nd)
  return M._panicHeldRoom(to)
end

-- The two holds together: the door waits for greaters, or it leads into a room that panicked us.
function M._doorHeld(num, d)
  return M._greaterHeld(num, d) or M._panicHeld(num, d)
end

-- Count greaters named in glanced prose. Pure; unit-tested.
function M._greatersInText(text)
  if type(text) ~= "string" then return 0 end
  local S = M.swarm
  if not (S and S._isGreater) then return 0 end
  local n = 0
  for num, what in text:gmatch("There are (%d+) (.-) here%.") do
    if S._isGreater(what) then n = n + (tonumber(num) or 0) end
  end
  return n
end

function M._glanceLineOff()
  if M._glanceLineT then pcall(killTrigger, M._glanceLineT); M._glanceLineT = nil end
end

-- Every row while a glance is pending; kept only inside the glanced block (see above).
function M.onGlanceLine(text)
  local g = M.explore.glance
  if not (g and not g.done) or type(text) ~= "string" then return end
  local tok = MAP._glanceSkip
  local td = tok and MAP.normDir and MAP.normDir(tok.dir)
  if td ~= g.dir then return end
  g.rows = g.rows or {}
  if #g.rows < 30 then g.rows[#g.rows + 1] = text end
end

function M._glanceStart(dirShort)
  local nd = MAP.normDir(dirShort)
  M.explore.glance = { room = MAP.current, dir = nd, at = (getEpoch and getEpoch()) or 0,
                       done = false, lava = false, exits = nil }
  M._glanceLineOff()
  if tempRegexTrigger then
    M._glanceLineT = tempRegexTrigger("^(.*)$", function() M.onGlanceLine(line) end)
  end
  send("glance " .. nd, false)
  if M._glanceT then pcall(killTimer, M._glanceT) end
  M._glanceT = tempTimer(GLANCE_TIMEOUT, function()
    M._glanceT = nil
    M._glanceResolve("no exits line within " .. GLANCE_TIMEOUT .. "s")
  end)
end

-- Trigger: "Molten lava bubbles and churns." Only meaningful inside a glance; on our own room
-- the splash line (onLava) is the authority and arrives a moment later anyway.
function M.onLavaSeen()
  local g = M.explore.glance
  if not (g and not g.done) then return end
  -- ONLY A LINE INSIDE THE GLANCED BLOCK COUNTS (deep review, v4.7.318). The description line
  -- prints for our OWN room too -- on arrival, on LOOK, on the watchdog's ql -- and while a glance
  -- is pending any of those would have marked the NEIGHBOUR as lava. The glance header (trigger
  -- 071) arms MAP._glanceSkip for exactly one block and the exits line spends it; the description
  -- sits between the two, so "the token is armed for this direction" is the proof this line is
  -- the neighbour's and not ours.
  local tok = MAP._glanceSkip
  local td = tok and MAP.normDir and MAP.normDir(tok.dir)
  if td ~= g.dir then return end
  g.lava = true
end

-- From 005: the glanced neighbour's exits line was spent by the token.
function M._onGlanceExits(dirLong, exits)
  local g = M.explore.glance
  if not g or g.done then return end
  local nd = MAP.normDir and MAP.normDir(dirLong)
  if nd ~= g.dir then return end -- someone else's glance, or a header word that is no direction
  g.exits = exits or {}
  M._glanceResolve("exits line")
end

function M._glanceResolve(why)
  local g = M.explore.glance
  if not g or g.done then return end
  g.done = true
  if M._glanceT then pcall(killTimer, M._glanceT); M._glanceT = nil end
  M._glanceLineOff()
  -- Greaters behind the door (v4.7.431). A fresh look with fewer than two clears an old record.
  do
    local n = M._greatersInText(table.concat(g.rows or {}, " "))
    M.explore.greaterEdges = M.explore.greaterEdges or {}
    if n >= 2 then
      M.explore.greaterEdges[g.room] = M.explore.greaterEdges[g.room] or {}
      M.explore.greaterEdges[g.room][g.dir] = { n = n, at = (getEpoch and getEpoch()) or 0 }
      M._exploreEcho("<yellow>glance " .. MAP.shortDir(g.dir) .. ": " .. n .. " greater elementals<reset>"
        .. " -- leaving that room for later (one greater at a time).")
    elseif M.explore.greaterEdges[g.room] then
      M.explore.greaterEdges[g.room][g.dir] = nil
    end
  end
  -- The exits line is the normal end and needs no line of its own; anything else is the glance
  -- NOT working (blind, darkness, a wording change in the header) and is worth one line, since
  -- a timeout-resolved glance was otherwise indistinguishable from one that never happened.
  if why and why ~= "exits line" then
    M._exploreEcho("<DimGrey>glance " .. MAP.shortDir(g.dir) .. " gave nothing (" .. why .. ") -- moving anyway.")
  end
  ataxiaTemp = ataxiaTemp or {}
  if g.lava then
    -- Plan the pass-through: any planar door of the glanced room that is not the one we will
    -- enter by (its opposite of our step), sorted so the choice is reproducible in a log.
    local back = MAP.OPPOSITE and MAP.OPPOSITE[g.dir]
    local fwd
    -- MAP.parseExitsLine returns a SET keyed by long direction ({ north = true, ... }), not a
    -- list -- collect the keys, then sort.
    local dirs = {}
    for d in pairs(g.exits or {}) do dirs[#dirs + 1] = d end
    table.sort(dirs)
    for _, d in ipairs(dirs) do
      if MAP.OFFSETS[d] and d ~= back then fwd = d; break end
    end
    ataxiaTemp.mnemLavaPlan = { room = g.room, dir = g.dir, fwd = fwd,
                                at = (getEpoch and getEpoch()) or 0 }
    M._exploreEcho("<indian_red>glance " .. MAP.shortDir(g.dir) .. ": LAVA<reset> -- "
      .. (fwd and ("entering and passing through by <cyan>" .. MAP.shortDir(fwd) .. "<reset>.")
               or "dead end; entering and stepping straight back out."))
  end
  -- RE-TICK ONLY IF WE ARE STILL WHERE WE GLANCED FROM (deep review, v4.7.318). _scheduleTick is
  -- last-call-wins (v4.7.282): if a tumble, a drag or a denizen moved us mid-glance, the arrival
  -- has already scheduled its TICK_DELAY settle, and a 0.1s re-tick here would kill that timer
  -- and let the tick close the settle window before the new room's denizens have loaded -- the
  -- v4.7.125/245 "landing settles, never decides" class. In that case the arrival owns the clock.
  if MAP and MAP.current == g.room and M._scheduleTick then M._scheduleTick(0.1) end
end

-- ---------------------------------------------------------------------------
-- SENSELESS FLURRY: NUMB BEFORE THE DOOR (v4.7.512)
-- ---------------------------------------------------------------------------
-- User, 2026-11-23: "We should numb before entering a room, to save time. Waiting for a denizen
-- to be in room and then numbing gives them like 1 to 2 attacks to tank. When we should've done
-- it in the room prior."
--
-- The log behind it: arrival 11:24:20.9, NUMB 11:24:21.06 ("Equilibrium used: 2.55s"), first
-- combo 11:24:22.96. The combo needs the equilibrium that NUMB took, so for 2 s the denizen hit
-- us and we did not hit it. The 2.55 s must be paid somewhere; paid in the room we have cleared,
-- nothing hits us while we pay, and the first combo goes out on arrival.
--
-- WHICH DOORS. A door we have never walked: the room behind it is not cleared, so it is the one
-- that can hold a denizen. That is the same test the glance recon uses (M._glanceWanted). The
-- user's other idea, "glance to see if denizen is in next room", needs the glanced prose parsed
-- for denizens, and this file reads only two facts from it (lava, and "There are N greater
-- elementals here."); a room named as lava is passed through, not fought in, so it gets no numb.
-- A walked door leads back through rooms we cleared; a swarm-tactics move is a retreat.
--
-- The keeper decides the rest (ataxiaBasher_senselessFlurryNumb, basher/002): the boon, a Kaido
-- stance or Rain form, numbness down, its recovery over, and its 5 s attempt-hold -- which this
-- call arms, so the first round in the new room does not send a second NUMB.
local PRE_NUMB_WAIT = 3 -- s; NUMB is 3.00 s of equilibrium BASE, 2.55 s OURS (the diadem)

function M._preNumb(dir)
  if not ataxiaBasher_senselessFlurryNumb then return false end
  if M.explore.tacticalMove then return false end
  local cur = MAP and MAP.current
  local nd = MAP and MAP.normDir and MAP.normDir(dir)
  if not (cur and nd) then return false end
  local r0 = MAP.rooms and MAP.rooms[cur]
  if r0 and r0.edges and r0.edges[nd] then return false end -- walked: that room is cleared
  local plan = ataxiaTemp and ataxiaTemp.mnemLavaPlan
  if plan and plan.room == cur and plan.dir == nd then return false end -- lava: pass through
  return ataxiaBasher_senselessFlurryNumb() ~= nil
end

-- SEND A MOVE AS ONE QUEUE ENTRY (v4.7.515). `cmds` is a list such as { "stand", "n" }. It goes
-- out as `setalias lvmove stand/n` and `queue addclear free lvmove` (ataxia_queueChain,
-- ataxia/003), so the step waits on the server for balance and equilibrium instead of going out
-- raw. Without the helper it goes the old way, raw. Returns true when it went by alias.
function M._queueMove(cmds)
  if ataxia_queueChain then return (ataxia_queueChain("free", "lvmove", cmds)) end
  local sep = (ataxia.settings and ataxia.settings.separator) or ";"
  send("queue addclear free " .. table.concat(cmds, sep))
  return false
end

-- END A STEP'S WAIT FOR EQUILIBRIUM (2026-12-07): the step is no longer ours to watch; the exit is kept
-- (the door did not refuse us). The caller ticks. Says why; returns the reason.
function M._endQueueWait(why)
  if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
  disarmReckoning()
  M.explore.moving = false
  M.explore.queueWaitAt, M.explore.queueWaitSaid = nil, nil
  M._exploreEcho("<indian_red>" .. tostring(why) .. "<reset> while the step waited for equilibrium -- re-deciding (exit kept).")
  return why
end

function M._exploreMove(dir, isRetry)
  -- Never move while a tumble is in flight (v4.7.243): a walk between "You begin to tumble"
  -- and "You tumble out of the room." cancels it. The swarm's own machinery re-decides once
  -- the tumble resolves (S.onTumbleDone), so dropping the step here loses nothing.
  if M.swarm and M.swarm.moveLocked and M.swarm.moveLocked() then return end
  -- NEVER SEND A DIRECTION THE SERVER REFUSED FROM THIS ROOM (v4.7.605): see condemnedStep. A
  -- retry re-sends the move in flight and is not a new pick.
  local here = MAP and MAP.current
  if not isRetry and not M.explore.tacticalMove and here and condemnedStep(here, dir) then
    local n = wallStreak(dir)
    if n >= WALL_STREAK_STOP then return wallBreak(dir, n, "the sweep chose the wall") end
    M._exploreEcho("<red>not moving " .. tostring(dir) .. "<reset>: the server said there is no exit "
      .. tostring(dir) .. " here; rerouting.")
    M._scheduleTick()
    return
  end
  M.explore.moving = true
  M.explore.fromRoom = MAP and MAP.current
  M.explore.fromDir = dir
  -- OUR OWN WALL STANDS ON THIS EDGE: LEAP IT (2026-12-07). The sweep sent a plain walk on every
  -- edge and left the wall to the "A wall blocks your way." reflex (M.onWallBlocked). In the
  -- Margam wade (kb/raw/live/2026-12-07_disrupted_eq_stuck_margam.txt) the melt gave up and the
  -- walk went west into our own icewall. A walk on the edge that S.wallRaised names is a leap
  -- from the start (mountjump from the saddle; a walk when `mnem swarm leap` is off).
  local step, jumpVerb, jumpShort, legNote = dir, nil, nil, nil
  do
    local S = M.swarm
    local walled = S and S.wallRaised and here and S.wallRaised[here]
    local wn = type(walled) == "string" and MAP and MAP.normDir and MAP.normDir(walled)
    local dn = MAP and MAP.normDir and MAP.normDir(dir)
    local leapOff = S and S._cfg and S._cfg().leap == false
    if wn and dn and wn == dn and not leapOff then
      local verb = (ataxiaBasher_mountVerb and ataxiaBasher_mountVerb("leap")) or "leap"
      -- On foot the leap needs both legs ("Both of your legs must be free and unhindered to do that.",
      -- the raw file, Part A): with one out, walk, and say why (the wall line then hands it to onWallBlocked).
      if verb == "leap" and S._oneLegOut and S._oneLegOut() then
        legNote = "our wall stands there, a leg is out: no leap"
      else
        jumpVerb, jumpShort = verb, (MAP.shortDir and MAP.shortDir(dn)) or dir
        step = verb .. " " .. jumpShort
      end
    end
  end
  if not isRetry then
    M.explore.tries = 0
    M.explore.iceSlips = 0
    M.explore.dizzyFalls = 0
    M.explore.graveGrabs = 0
    M.explore.queueWaitAt, M.explore.queueWaitSaid = nil, nil
    if step ~= dir then
      M._exploreEcho("room clear -> moving <cyan>" .. dir .. "<reset> (our wall stands there: <cyan>" .. step .. "<reset>).")
    elseif legNote then
      M._exploreEcho("room clear -> moving <cyan>" .. dir .. "<reset> (" .. legNote .. ").")
    else
      M._exploreEcho("room clear -> moving <cyan>" .. dir .. "<reset>.")
    end
  end -- internal retries (timeout / ice) re-send silently
  -- Stand as part of the move: after clearing a room you're frequently prone, and
  -- a bare "free <dir>" would silently fail. Mirrors the basher's stand-first queue.
  local sep = (ataxia.settings and ataxia.settings.separator) or ";"
  -- HOMEBOUND boon (Runewarden, v4.7.163): "Returning to your raido cures you of all
  -- afflictions and restores you to full health. Not effective in the same location."
  -- The raido has to be laid somewhere we will NOT be standing, and the holding room is
  -- exactly that: we descend out of it and fight the whole 4x4 below. So sketch it on the
  -- ground in the holding room immediately before the descent -- the one `down` that
  -- leaves a room with no planar exits (see usableUnexplored). Once per ripple.
  local pre = ""
  if mnemHomebound and dir == "down" and not M._raidoRipple then
    M._raidoRipple = true
    pre = "sketch raido on ground" .. sep
    M._exploreEcho("<cyan>Homebound<reset> -- raido sketched in the holding room.")
  end
  -- SECLUSION boon (Jester, v4.7.385): "Returning to a hermit cures you of all afflictions and
  -- restores you to 200% of your maximum health. Not effective in the same location. This effect
  -- can only occur once per ripple." User: "do hermit in the room when we first enter the wade
  -- and go DOWN". ACTIVATE HERMIT (AB 608, 2s equilibrium) remembers this room; the swarm module's
  -- `S._maybeSeclusion` flings back to it at the panic floor. Same moment and shape as the raido.
  if mnemSeclusion and dir == "down" and not M._hermitRipple then
    M._hermitRipple = true
    ataxiaTemp = ataxiaTemp or {}
    ataxiaTemp.seclusionRoom = MAP and MAP.current
    ataxiaTemp.seclusionUsed = nil
    pre = pre .. "activate hermit" .. sep
    M._exploreEcho("<cyan>Seclusion<reset> -- hermit activated in the holding room.")
  end
  -- SENSELESS FLURRY: NUMB BEFORE THE DOOR (v4.7.512, see M._preNumb). NUMB takes the equilibrium
  -- and a move needs it ("You are recovering equilibrium and cannot move yet."), so the move is
  -- its OWN queue entry: the game runs it when the equilibrium is back. One entry "numb;<dir>"
  -- would send the move at once, lose it, and wait for the move timeout.
  local numbFirst = (not isRetry) and pre == "" and M._preNumb(dir)
  if numbFirst then
    M._exploreEcho("<cyan>Senseless Flurry<reset> -- numb first, then <cyan>" .. dir .. "<reset>.")
    M._queueMove({ "stand", "numb" }) -- one entry (v4.7.515)
    send("queue add free " .. step)
  else
    -- ONE ENTRY (v4.7.515): `stand;<dir>` queued only the stand and sent the step raw, which the
    -- game refused off equilibrium ("You are recovering equilibrium and cannot move yet.",
    -- kb/raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt rows 124-125).
    local cmds = { "stand" }
    for piece in pre:gmatch("[^" .. (sep:gsub("%p", "%%%0")) .. "]+") do cmds[#cmds + 1] = piece end
    cmds[#cmds + 1] = step
    M._queueMove(cmds)
  end
  -- What we sent, for the refusal to recover (as M.onWallBlocked and the swarm do).
  if jumpVerb and ataxiaBasher_jumpSent then ataxiaBasher_jumpSent(jumpShort, jumpVerb) end
  -- Arm the dead reckoning for exactly this one step (v4.7.251). Under dementia several room
  -- events arrive inside one move's window; without arming, each advanced the position again.
  if MAP.drArm and MAP.drActive and MAP.drActive() then MAP.drArm(dir) end
  if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
  M.explore.clambered = false
  M._explMoveOnTimeout = function()
    M._explMoveT = nil
    if not (M.explore.on and M.explore.moving) then return end
    -- A MOVE THAT WAITED BEHIND A NUMB (v4.7.512, review). It sat in the queue for the numb's
    -- equilibrium; a denizen that walked in meanwhile made the basher attack, and that round's
    -- `queue addclearfull` took the move out. Re-sending it now would wipe the attack and walk
    -- away from the fight, so the room is decided again instead: the tick sees the denizen.
    if numbFirst and MAP and MAP.current == M.explore.fromRoom
       and M._roomHasDenizens and M._roomHasDenizens() then
      disarmReckoning()
      M.explore.moving = false
      M._exploreEcho("<yellow>a denizen came in while the move waited for the numb<reset> -- fighting here.")
      return M._exploreTick()
    end
    -- THE MOVE IS STILL IN THE SERVER'S QUEUE (2026-12-07). The step goes out as `queue addclear free
    -- lvmove`, which waits for equilibrium. In the Margam wade the equilibrium stayed down three
    -- minutes; every 5 s this timeout re-sent the same queued step (and every 10 s condemned the real
    -- exit and picked it again: "room clear -> moving w." 18 times), and said nothing about why. While
    -- the equilibrium is down the step has not failed: it waits. Say so once and wait again, up to
    -- MOVE_QUEUE_WAIT (longer than the equilibrium watch's three CONCENTRATEs, 014_Balance_Timers), then
    -- re-decide WITHOUT condemning the exit. Only the equilibrium: the basher keeps the balance down in
    -- every fight. A denizen in the room ends the wait at once (here and in M._exploreTick): while
    -- `moving` holds, the tick returns early and the swarm (S.onTick, hit and run) never decides.
    local vit = gmcp and gmcp.Char and gmcp.Char.Vitals
    local eqDown = vit and vit.eq ~= nil and vit.eq ~= "1"
    if eqDown and MAP and MAP.current == M.explore.fromRoom and M.explore.fromRoom then
      if M._roomHasDenizens and M._roomHasDenizens() then
        M._endQueueWait("a denizen is here")
        return M._exploreTick()
      end
      local nowT = getEpoch()
      M.explore.queueWaitAt = M.explore.queueWaitAt or nowT
      local waited = nowT - M.explore.queueWaitAt
      if waited < MOVE_QUEUE_WAIT then
        if not M.explore.queueWaitSaid then
          M.explore.queueWaitSaid = true
          M._exploreEcho("<goldenrod>WAIT<reset> -- the step " .. tostring(dir) .. " waits in the queue for our "
            .. "equilibrium; not re-sending it.")
        end
        M._explMoveT = tempTimer(MOVE_TIMEOUT, M._explMoveOnTimeout)
        return
      end
      M._endQueueWait(string.format("equilibrium down %.0f s", waited))
      return M._exploreTick()
    end
    -- Still in the room we left -> the move didn't take.
    if MAP and MAP.current == M.explore.fromRoom and M.explore.fromRoom then
      if (M.explore.tries or 0) < MOVE_RETRIES then
        M.explore.tries = (M.explore.tries or 0) + 1
        return M._exploreMove(dir, true) -- retry the same exit (lag / transient prone)
      end
      -- Give up on this exit for the session so we don't retry a wall forever --
      -- UNLESS this was a swarm-tactics move: those walk KNOWN edges (we just came
      -- through them), and condemning a real exit would poison the sweep. Nor while
      -- DIZZY (v4.7.426): a fall whose line we did not see is ours, not the door's.
      local nd = MAP.normDir and MAP.normDir(dir)
      local dizzy = ataxia.afflictions and ataxia.afflictions.dizziness
      if nd and not M.explore.tacticalMove and not dizzy then
        M.explore.failed[M.explore.fromRoom] = M.explore.failed[M.explore.fromRoom] or {}
        M.explore.failed[M.explore.fromRoom][nd] = true
      end
    end
    disarmReckoning()
    M.explore.moving = false
    if M.explore.tacticalMove then
      M.explore.tacticalMove = false
      if M.swarm and M.swarm.onMoveFailed then pcall(M.swarm.onMoveFailed) end
    end
    M._exploreTick()
  end
  -- The numb's equilibrium is part of this move: without the extra time the timeout would
  -- re-send a move that is only waiting, and spend the one retry.
  M._explMoveT = tempTimer(MOVE_TIMEOUT + (numbFirst and PRE_NUMB_WAIT or 0), M._explMoveOnTimeout)
end

-- Arm the in-flight machinery for a SWARM-TACTICS move whose actual send rides the
-- attack chain (or is sent by 009 itself). Same guards as _exploreMove -- one move in
-- flight, timeout recovery -- but flagged so no failure path ever condemns the walked
-- edge into explore.failed. `timeout` overrides MOVE_TIMEOUT for moves that wait on a
-- queued balance chain (the pull) so the hold isn't cleared under a still-live chain.
function M._tacticalArm(dir, timeout)
  M.explore.moving = true
  M.explore.tacticalMove = true
  M.explore.fromRoom = MAP and MAP.current
  M.explore.fromDir = dir
  M.explore.tries = 0
  M.explore.iceSlips = 0
  M.explore.dizzyFalls = 0
  M.explore.graveGrabs = 0
  if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
  M.explore.clambered = false
  M._explMoveOnTimeout = function()
    M._explMoveT = nil
    if not M.explore.moving then return end
    M.explore.moving = false
    M.explore.tacticalMove = false
    if M.swarm and M.swarm.onMoveFailed then pcall(M.swarm.onMoveFailed) end
    M._scheduleTick()
  end
  M._explMoveT = tempTimer(timeout or MOVE_TIMEOUT, M._explMoveOnTimeout)
end

-- Cancel an in-flight move WITHOUT any failure/condemn callback: the swarm module is
-- seizing control (emergency escape at crash HP) and a stale `moving` flag would gate
-- every later tick -- including the recovery hover's own self-tick loop. A genuine
-- explorer move that gets disarmed is simply re-decided on the next decidable tick.
function M._disarmMove()
  if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
  M.explore.moving = false
  M.explore.tacticalMove = false
end

-- RUBBLE: "You begin to slowly clamber over the rubble that blocks your way." (v4.7.357,
-- trigger mnemosyne/104). Unlike the ice slip the move has NOT failed -- it is happening, slowly --
-- and the Psion's Earthquake boon now piles rubble on our own exits in every crowded room. Left
-- alone, MOVE_TIMEOUT (5s) would read a long clamber as a move that never took and RE-SEND it,
-- restarting the clamber, and after MOVE_RETRIES condemn a real exit (a tactical move would be
-- handed back to the swarm as failed instead). So the clamber line re-arms the pending timeout for
-- CLAMBER_GRACE: once per sent move (each arm resets `clambered`), and only for a move of ours in
-- flight. The timeout itself is unchanged -- if the grace runs out, it does what it always did.
function M.onClamber()
  if not (M.explore.moving and M._explMoveT and M._explMoveOnTimeout) then return end
  if M.explore.clambered then return end
  M.explore.clambered = true
  pcall(killTimer, M._explMoveT)
  M._explMoveT = tempTimer(CLAMBER_GRACE, M._explMoveOnTimeout)
end

-- "You slip and fall on the ice as you try to leave." -- or, mounted (v4.7.368), "Your mount
-- slips and falls on the ice as you try to leave." An icy room fails the move
-- (you fall prone) but the EXIT is fine, so keep re-sending the stand+move until we
-- actually leave. Moving REQUIRES balance but a slip does not TAKE it (user, 2026-09-30), so the
-- re-send -- on the free queue, which waits for balance -- goes out at once. Keep re-sending until we
-- actually leave -- never count it against the exit as failed, and re-arm the move
-- timeout so it doesn't fire mid-struggle. Capped at MAX_ICE_SLIPS so a permanently
-- stuck exit still yields eventually.
function M.onIceSlip()
  -- Any slip proves THIS room is icy (we slip leaving it): tactical moves out of it tumble from
  -- now on (v4.7.370, user: "With ice, try tumbling instead").
  if M.swarm and M.swarm.noteIce then pcall(M.swarm.noteIce, MAP and MAP.current) end
  if not (M.explore.on and M.explore.moving and M.explore.fromDir) then return end
  -- A tumble in flight owns the movement (v4.7.243) -- do not count its slip or re-send under it.
  if M.swarm and M.swarm.moveLocked and M.swarm.moveLocked() then return end
  M.explore.iceSlips = (M.explore.iceSlips or 0) + 1
  -- TACTICAL moves get their own, much smaller budget (v4.7.243).
  local tactical = M.explore.tacticalMove and true or false
  local cap = tactical and MAX_TACTICAL_ICE_SLIPS or MAX_ICE_SLIPS
  if M.explore.iceSlips > cap then
    M._exploreEcho("<indian_red>stuck on the ice<reset> after " .. cap .. " tries -- skipping this exit.")
    if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
    local nd = MAP.normDir and MAP.normDir(M.explore.fromDir)
    if nd and M.explore.fromRoom and not M.explore.tacticalMove then -- never condemn a walked tactical edge
      M.explore.failed[M.explore.fromRoom] = M.explore.failed[M.explore.fromRoom] or {}
      M.explore.failed[M.explore.fromRoom][nd] = true
    end
    disarmReckoning()
    M.explore.moving = false
    if M.explore.tacticalMove then
      M.explore.tacticalMove = false
      if M.swarm and M.swarm.onMoveFailed then pcall(M.swarm.onMoveFailed) end
    end
    return M._exploreTick()
  end
  -- RE-SEND THE REAL COMMAND (v4.7.243). `_exploreMove` sends a bare `stand;<dir>` WALK. For a
  -- sweep step that is exactly right; for a tactical retreat it is the wrong command entirely --
  -- it discards the `leap`/`backflip` the escape was, and a walk into our own standing icewall
  -- silently fails. The death log shows this looping: "slipped on the ice -- up and going again"
  -- against a room reporting "An icewall is here, blocking passage to the north".
  --
  -- So hand tactical slips back to the swarm, which re-sends its OWN verb via `_tacticalGo`
  -- (bounded by S.PULL_RETRIES, hold re-armed, route anchor restored). `M.explore.moving` must
  -- be cleared first or S.onMoveFailed's re-arm would collide with the in-flight move it is
  -- replacing.
  if tactical then
    M._exploreEcho("<grey>slipped on the ice mid-retreat -- <cyan>re-sending the retreat<reset>.")
    if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
    M.explore.moving = false
    M.explore.tacticalMove = false
    if M.swarm and M.swarm.onMoveFailed then pcall(M.swarm.onMoveFailed) end
    return
  end
  M._exploreEcho("<grey>slipped on the ice -- up and going again.")
  M._exploreMove(M.explore.fromDir, true) -- re-send (silent; keeps tries, re-arms timeout)
end

-- A MOVE THAT FAILED AND TOOK OUR BALANCE, through an exit that is good: a dizzy fall, or gravehands.
-- Re-send the stand+move on the free queue, which waits for the balance, and give its timeout `t.grace`
-- more. NEVER condemn the exit, not even at the cap: the exit did not refuse us. Each cause has its own
-- counter in M.explore.
local function moveTripped(t)
  if not (M.explore.on and M.explore.moving and M.explore.fromDir) then return end
  -- A tumble in flight owns the movement (v4.7.243).
  if M.swarm and M.swarm.moveLocked and M.swarm.moveLocked() then return end
  local n = (M.explore[t.counter] or 0) + 1
  M.explore[t.counter] = n
  if M.explore.tacticalMove then
    -- The swarm re-sends its OWN verb (leap / backflip / mountjump / tumble), bounded by PULL_RETRIES.
    M._exploreEcho("<grey>" .. t.what .. " mid-retreat -- <cyan>re-sending the retreat<reset>.")
    if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
    M.explore.moving = false
    M.explore.tacticalMove = false
    if M.swarm and M.swarm.onMoveFailed then pcall(M.swarm.onMoveFailed) end
    return
  end
  if n > t.cap then
    M._exploreEcho("<indian_red>" .. t.what .. "<reset> " .. t.cap .. " times -- re-deciding (exit kept).")
    if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
    disarmReckoning()
    M.explore.moving = false
    return M._exploreTick()
  end
  M._exploreEcho("<grey>" .. t.what .. " -- " .. t.again .. ".")
  M._exploreMove(M.explore.fromDir, true) -- re-send (silent; keeps tries)
  -- The re-sent move waits for the balance that this took: give its timeout that much longer.
  if M._explMoveT and M._explMoveOnTimeout then
    pcall(killTimer, M._explMoveT)
    M._explMoveT = tempTimer(MOVE_TIMEOUT + t.grace, M._explMoveOnTimeout)
  end
end

-- "The ground seems to tilt and you fall with a thump." (trigger mnemosyne/109, v4.7.426). DIZZINESS
-- fails the move, knocks us prone and takes balance -- and it can be uncurable (Poindexter: "permanent
-- dizziness"), so the falls repeat all run. The exit is fine: re-send the stand+move like the ice slip,
-- on the free queue, which waits for the balance the fall took (one `lvmove` entry since v4.7.515). NEVER condemn the exit, not even at the
-- cap -- a fall is a property of us, and a condemned real door can strand the sweep. Its own counter,
-- so a dizzy room on ice does not spend the ice budget twice.
-- The swarm's own move first (2026-12-04, as M.onGraveGrab): the Magi kite's step out of a fight room was
-- thrown from the saddle and answered with a 6.3 s tumble (kb/raw/live/fire_elementals_kite_death_2026-12-04.txt).
-- Trigger 109 also reads the mounted throw since then.
function M.onDizzyFall()
  if M.swarm and M.swarm.onDizzyFall and M.swarm.onDizzyFall() then return end
  return moveTripped({ counter = "dizzyFalls", cap = MAX_DIZZY_FALLS, grace = DIZZY_GRACE,
    what = "fell (dizzy)", again = "up and going again" })
end

-- "The hands of the grave grasp at your ankles and throw you off balance." (trigger mnemosyne/125,
-- v4.7.593). The affix Suffering of Abbadon puts gravehands in a room on a kill. The move fails and costs
-- 1.0 s of balance, but the explorer waited out its 5 s timeout, 32 times of 34 in the log of 2026-12-03,
-- and then gave up a good exit (kb/mechanics/mnemosyne-affixes.md). The swarm's own move first: its watch
-- has the verb (leap, tumble, the step back in).
function M.onGraveGrab()
  if M.swarm and M.swarm.onGraveGrab and M.swarm.onGraveGrab() then return end
  return moveTripped({ counter = "graveGrabs", cap = MAX_GRAVE_GRABS, grace = GRAVE_GRACE,
    what = "the hands of the grave held us", again = "going again when the balance is back" })
end

-- "A wall blocks your way." / "A wall bars your path." (trigger 025): an icewall --
-- ours from the swarm tactic, or any affix/denizen wall -- rejects a WALK but not a
-- chitin-greaves LEAP (user-directed: leap it). The exit is REAL, so like the ice
-- slip this must never condemn it: replace the in-flight move with a leap and let
-- the already-armed move timer keep watching (its walk-retry just earns another
-- wall line -> another leap). Shares the ice-slip budget so a wall that somehow
-- defeats the leap still yields eventually.
function M.onWallBlocked()
  if not (M.explore.on and M.explore.moving and M.explore.fromDir) then return end
  if M.swarm and M.swarm.moveLocked and M.swarm.moveLocked() then return end -- v4.7.243
  -- MOUNTJUMP while mounted (v4.7.345): the leap is refused from the saddle, and a refused
  -- wall-crossing here spends an ice-slip and then condemns a REAL exit. basher/013 owns which.
  local verb = (ataxiaBasher_mountVerb and ataxiaBasher_mountVerb("leap")) or "leap"
  -- `mnem swarm leap off` (v4.7.568): this player crosses no wall, so 15 refused leaps change nothing. Take another way.
  local noLeap = verb == "leap" and M.swarm and M.swarm._cfg and M.swarm._cfg().leap == false
  M.explore.iceSlips = (M.explore.iceSlips or 0) + 1
  if noLeap or M.explore.iceSlips > MAX_ICE_SLIPS then
    M._exploreEcho("<indian_red>wall would not yield<reset> " .. (noLeap and "(`mnem swarm leap` is off)" or ("after " .. MAX_ICE_SLIPS .. " leaps"))
      .. " -- giving up on this exit.")
    if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
    local nd = MAP.normDir and MAP.normDir(M.explore.fromDir)
    if nd and M.explore.fromRoom and not M.explore.tacticalMove then -- never condemn a walked tactical edge
      M.explore.failed[M.explore.fromRoom] = M.explore.failed[M.explore.fromRoom] or {}
      M.explore.failed[M.explore.fromRoom][nd] = true
    end
    disarmReckoning()
    M.explore.moving = false
    if M.explore.tacticalMove then
      M.explore.tacticalMove = false
      if M.swarm and M.swarm.onMoveFailed then pcall(M.swarm.onMoveFailed) end
    end
    return M._exploreTick()
  end
  local nd = (MAP.normDir and MAP.normDir(M.explore.fromDir)) or M.explore.fromDir
  local short = (MAP.shortDir and MAP.shortDir(nd)) or M.explore.fromDir
  M._queueMove({ "stand", verb .. " " .. short }) -- one entry (v4.7.515)
  if ataxiaBasher_jumpSent then ataxiaBasher_jumpSent(short, verb) end
  M._exploreEcho("<grey>a wall blocks the way -- <cyan>" ..
    (verb == "mountjump" and "mountjumping" or "leaping") .. " it<reset>.")
end

-- gmcp Room.WrongDir: the server tells us the direction we just tried does not exist -- an
-- AUTHORITATIVE wall signal. Condemn the exit immediately instead of waiting out MOVE_TIMEOUT
-- (~10s with the one retry), and PRUNE it from the reported-exit graph so MAP.pathKnown/relayout
-- stop routing through a dementia-faked exit (005 otherwise leaves faked exits in .exits and the
-- sweep dead-ends "nowhere left to patrol"). Only acts on an in-flight explorer move; the failed
-- direction comes straight from the server body, not our reconstructed move-dir. Distinct from an
-- ice slip (move failed but exit is real -> onIceSlip re-sends) -- WrongDir fires ONLY for a truly
-- nonexistent exit, so it's safe to condemn outright.
function M.onWrongDir(dir)
  if not (M.explore.on and M.explore.moving) then return end
  local nd = MAP and MAP.normDir and MAP.normDir(dir)
  if not nd then return end
  local from = M.explore.fromRoom or (MAP and MAP.current)
  if from and not M.explore.tacticalMove then -- a tactical move walks a KNOWN edge; never condemn it
    M.explore.failed[from] = M.explore.failed[from] or {}
    M.explore.failed[from][nd] = true
    local noExit = wallState().noExit -- the server's word: no route uses it again (v4.7.605)
    noExit[from] = noExit[from] or {}
    noExit[from][nd] = true
    if MAP.rooms and MAP.rooms[from] and MAP.rooms[from].exits then
      MAP.rooms[from].exits[nd] = nil -- drop the non-existent exit from the known graph
    end
  end
  if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
  M.explore.moving = false
  disarmReckoning() -- the step was refused: a later look must not be credited as one (v4.7.606)
  if M.explore.tacticalMove then
    M.explore.tacticalMove = false
    if M.swarm and M.swarm.onMoveFailed then pcall(M.swarm.onMoveFailed) end
    M._exploreEcho("<red>wall<reset> (" .. tostring(dir) .. ", server) on a tactical move -- reassessing.")
  else
    local n = wallStreak(dir)
    if n >= WALL_STREAK_STOP then
      if MAP then MAP._lastMoveDir = nil end
      return wallBreak(dir, n, "the server refused")
    end
    M._exploreEcho("<red>wall<reset> (" .. tostring(dir) .. ", server) -> condemned; rerouting.")
  end
  if MAP then MAP._lastMoveDir = nil end
  M._scheduleTick()
end

-- delay defaults to TICK_DELAY (the arrival settle time). Pass FAST_TICK after a
-- denizen change, where denizensHere is already current and we want to move on fast.
function M._scheduleTick(delay)
  if M._explTickT then pcall(killTimer, M._explTickT); M._explTickT = nil end
  M._explTickT = tempTimer(delay or TICK_DELAY, function()
    M._explTickT = nil
    M._exploreTick()
  end)
end

-- Stall nudge (extracted from the watchdog timer so it's unit-testable without a
-- live timer). Nothing has progressed for WATCHDOG seconds -- no arrival, no
-- denizen change. The usual cause is a STALE GMCP snapshot: we actually moved, or
-- the room actually cleared, but Achaea never pushed a fresh Room.Info /
-- Char.Items, so no event ever woke us. A QUICKLOOK forces the server to re-send
-- both -- that fires gmcp.Room / "targets updated", which re-arms us and re-ticks
-- on fresh data. ql is free (no balance) so it's cheap and safe to do every stall.
-- Then schedule a tick anyway, so we re-decide even if the ql yields no event.
function M._watchdogNudge()
  -- NAVIGATION: its whole purpose is to unstick the SWEEP with a ql. Nothing self-preserving
  -- reaches it. (Behaviour unchanged -- this moves ownership to M._navRefusal, v4.7.263.)
  if not M.explore.on or M._navRefusal() then return end
  -- A move / ice-slip is in flight: its own machinery owns this (MOVE_TIMEOUT for a
  -- lost move; onIceSlip's MAX_ICE_SLIPS cap for a stuck icy exit). A ql here would
  -- fire gmcp.Room, be mistaken for an arrival, clear `moving`, kill the ice-slip
  -- retry chain and reset its counter -- livelocking the sweep on one exit. Leave it.
  if M.explore.moving then return end
  if M._roomHasDenizens() then
    M._exploreEcho("no progress for " .. WATCHDOG .. "s -- <cyan>QL<reset> to refresh (basher may be mid-fight; <a_darkmagenta>mnem explore off<reset> if stuck).")
  else
    M._exploreEcho("<grey>no progress for " .. WATCHDOG .. "s -- <cyan>QL<reset> to refresh the room.")
  end
  send("ql")
  M._scheduleTick()
end

-- Stall watchdog: if nothing progresses for WATCHDOG seconds while running, refresh
-- the room (QL) and re-decide rather than sit silently forever -- a room that never
-- clears (a wandered-in unlearned mob, a hard affliction, the basher switched off
-- underneath) or a stale GMCP snapshot would otherwise park the sweep. Re-armed on
-- every progress event; never hard-stops on its own.
function M._armWatchdog()
  if M._explWatchT then pcall(killTimer, M._explWatchT); M._explWatchT = nil end
  M._explWatchT = tempTimer(WATCHDOG, function()
    M._explWatchT = nil
    if not M.explore.on or M._navRefusal() then return end
    M._watchdogNudge() -- ql-refresh + re-tick on fresh data
    M._armWatchdog()   -- keep watching
  end)
end

-- Haemophiliac affix pacing predicate: TRUE while post-clear navigation should hold --
-- the kill's bleed must be CLOTTED before moving on (user spec), not just outlasted:
-- SSC's `curing clotat` (installed at 30) does the clotting, spending the affix's +20%
-- mana; our job is to stand still while it works. `ataxia.vitals.bleed` is live per
-- prompt (gmcp charstats "Bleed: N"). Hold while bleeding OR while HP is still down.
-- Pure (globals only); unit-tested. The flag is set by trigger 029 via
-- onHaemophiliacSeen (004) and cleared on run start / confirmed run end.
-- Last Word affix pacing predicate ("Denizens explode on death!", user spec 2026-08-02):
-- move to the next room only at >= 90% HP. The explosion lands at the exact moment the room
-- goes quiet -- i.e. the moment the sweep wants to walk on -- so without this the next
-- fight starts on a pool the last corpse already bit into.
--
-- Shares HAEMO_MOVE_HP with the Haemophiliac hold because the user set both to 90, but does
-- NOT share the bleed clause: an explosion is instantaneous, so there is nothing for SSC to
-- clot down and nothing to wait on but regeneration. Pure (globals only); unit-tested. The
-- flag is set by trigger 056 via onLastWordSeen (004), reset on run start and cleared on the
-- confirmed run end.
function M._lastWordHold()
  if not mnemLastWord then return false end
  return (M._hpHoldWaits(HAEMO_MOVE_HP))
end

-- WHO THE CLEAR-ROOM HOLDS SPEAK FOR (review 2026-12-04). With the explorer on they hold its step; with
-- it off they hold the brazier pull (M._brazierPick through M._engageHold). One helper names the caller
-- in what the holds say themselves (the Hot Springs cast, the two stall releases): the echo's tag and the
-- decision log's system, what the hold comes before, what goes on after a release, and the release's
-- action in the decision log.
function M._holdVoice()
  if M.explore.on then
    return { tag = "explore", before = "moving on", step = "the step", goes = "moving on", act = "move on" }
  end
  return { tag = "brazier", before = "the brazier pull", step = "the brazier pull",
    goes = "the brazier pull goes", act = "release" }
end
function M._holdEcho(msg)
  if M.explore.on then return M._exploreEcho(msg) end
  M.echo("<gold>[brazier]<reset> " .. tostring(msg))
end

-- THE HEALTH CLAUSE OF A SWEEP HOLD (the Haemophiliac, Last Word and spawn-on-kill holds; 2026-12-04
-- review). TRUE while health (the estimate while it is hidden, basher/018) is under `bar`.
--
-- While health is hidden, these holds waited without end: out of combat the estimate rises only on a
-- heal line, and the sip floor holds it at the sip line (80), under the 90 bar, so the 1.5 s re-tick
-- of M._exploreTick ran forever. Two rules now:
--   1. The bar goes through ataxia_hiddenHealBar (018), the one rule the swarm's heal bars read too:
--      while the sip floor proves its line (80 or more), a bar above that line is the line.
--   2. A hold must always end, so it STALLS OUT, as the fracture hold does (FRACTURE_STALL): while
--      health is hidden, HIDDEN_HOLD_STALL s with no rise of the estimate (no heal line, no floor:
--      anorexia, curing paused, sipping off, a sip line under 80 or not known) release it for this room,
--      with the reason echoed. Any rise restarts the clock. The release is kept for the room
--      (`released`); a fight here or a room change starts a new wait.
-- While health is visible nothing changes: regeneration and every sip show on the prompt.
-- Second return when it lets go: "stalled".
-- The bar the 90% holds wait for, as their echo says it: 90, or the sip line that hidden health
-- proves (ataxia_hiddenHealBar, basher/018), which is what M._hpHoldWaits waits for.
function M._hpHoldBar()
  local need = ataxia_hiddenHealBar and ataxia_hiddenHealBar(HAEMO_MOVE_HP)
  return tonumber(need) or HAEMO_MOVE_HP
end

function M._hpHoldWaits(bar)
  local hp = ((ataxiaBasher_safeHpp and ataxiaBasher_safeHpp()) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hpp)) or 100 -- the estimate while health is hidden (basher/018)
  local need, barWhy = bar, nil
  if ataxia_hiddenHealBar then need, barWhy = ataxia_hiddenHealBar(bar) end
  need = tonumber(need) or bar
  if hp >= need then return false end
  local why = ataxia_healthHidden and ataxia_healthHidden()
  ataxiaTemp = ataxiaTemp or {} -- the wait is a session belief: on ataxiaTemp, never on the saved ataxia.mnemosyne
  if not why then
    ataxiaTemp.mnemHiddenWait = nil
    return true
  end
  local now = (getEpoch and getEpoch()) or os.time()
  local room = MAP and MAP.current
  local w = ataxiaTemp.mnemHiddenWait
  if not w or w.room ~= room then
    w = { room = room, at = now, best = hp }
    ataxiaTemp.mnemHiddenWait = w
  end
  if w.released then return false, "stalled" end
  if hp > w.best then w.best, w.at = hp, now end
  if now - w.at < HIDDEN_HOLD_STALL then return true end
  w.released = true
  local msg = "health is hidden (" .. tostring(why) .. "): no line raised the estimate (" .. hp .. "%) toward "
    .. need .. "% in " .. HIDDEN_HOLD_STALL .. "s" .. (barWhy and (" (" .. tostring(barWhy) .. ")") or "")
  local voice = M._holdVoice()
  M._holdEcho("<indian_red>Hidden health<reset> -- " .. msg .. "; " .. voice.goes .. ".")
  if ataxia_decision then ataxia_decision(voice.tag, voice.act, msg) end
  return false, "stalled"
end

-- Death's Demise fracture hold (v4.7.449, user: "If we have death's demise, we should wait until
-- we cure all fractures before moving on"). The boon takes away the death cape's life-steal, so
-- health comes from elixirs -- and the fractures are what spoil them: crackedribs cuts what an
-- elixir heals, skullfractures lengthens the elixir balance (and gives the periodic nausea that
-- costs a ferrum every few seconds). A clear room is where they get cured: nothing else wants
-- the elixir there, so SSC applies health even at the bash set's parked 20.
--
-- They cure SLOWLY by design: APPLY HEALTH TO <spot> takes ONE stack off, and SSC applies health
-- for them only above 70% HP ("Will cure fractures above 70%"). Fractures are STACK afflictions,
-- so ataxia.afflictions holds a NUMBER (skullfractures = 7), which is also why S._blockingAffs
-- (009, counts `v == true`) never saw them. A bare `true` counts as one stack.
M.FRACTURE_AFFS = { "crackedribs", "skullfractures", "wristfractures", "torntendons" }

function M._fractureStacks()
  local a = ataxia and ataxia.afflictions
  local total, parts = 0, {}
  if type(a) ~= "table" then return 0, "" end
  for _, k in ipairs(M.FRACTURE_AFFS) do
    local v = a[k]
    local n = (v == true and 1) or (type(v) == "number" and v > 0 and v) or 0
    if n > 0 then
      total = total + n
      parts[#parts + 1] = k .. " " .. n
    end
  end
  return total, table.concat(parts, ", ")
end

-- TRUE while the sweep should wait for the fractures. A hold must always end, so it STALLS OUT:
-- FRACTURE_STALL seconds with no stack cured (below 70% HP, out of elixir, the apply refused)
-- releases it for this room. Any cure restarts the clock. The release is kept for the room
-- (`released`) so the next tick does not take the hold straight back.
function M._fractureHold()
  if not mnemDeathsDemise then return false end
  local total = M._fractureStacks()
  local w = M.explore._fracWait
  if total <= 0 then
    M.explore._fracWait = nil
    return false
  end
  local now = (getEpoch and getEpoch()) or os.time()
  local room = MAP and MAP.current
  if not w or w.room ~= room then
    w = { room = room, total = total, at = now }
    M.explore._fracWait = w
  end
  if w.released then return false end
  if total < w.total then
    w.total, w.at = total, now
  elseif total > w.total then
    w.total = total -- a new stack is not progress; the clock keeps running
  end
  if now - w.at >= FRACTURE_STALL then
    w.released = true
    return false, "stalled"
  end
  return true
end

-- THE BLEED, ASKED WITHOUT WAITING (review 2026-12-11). Pure: no watch, no echo. Returns the bleed,
-- whether it is at the bar or over (BLEED_MOVE), and whether this wait's stall release is spent.
-- For text and for any caller that only describes; a decision to move on or go back in asks
-- M._bleedHold below. An ESCAPE never asks either (009 S._fitToEscape): it never waits on a bleed.
function M._bleeding()
  local v = ataxia and ataxia.vitals
  local bleed = tonumber(v and v.bleed) or 0
  local w = ataxiaTemp and ataxiaTemp.mnemBleedWait
  return bleed, bleed >= BLEED_MOVE, (w and w.released) and true or false
end

-- The bleed wait starts again (review 2026-12-11): a fight in the room, a new ripple, a run start or
-- end, a death, the explorer stopped, a reload. An old watch must not release a new bleed at once.
function M._bleedWaitReset()
  if not ataxiaTemp then return end
  ataxiaTemp.mnemBleedWait = nil
  ataxiaTemp.mnemBleedSaid = nil -- the sweep's "BLEED" echo, once per wait
end

-- One bleed gate for every wade: the sweep, brazier and swarm all wait on SSC. Death's Demise
-- disables the death cape, so waiting with that boon cannot cost its stack. Like the fracture
-- hold, release a stalled wait once and keep it released until the bleed is below the bar.
-- A rise followed by a fall is not progress unless it beats the lowest reading of this wait.
-- Returns hold, bleed, why; the watch is session-only, never saved with ataxia.mnemosyne.
-- STATEFUL: only a decision to MOVE ON or GO BACK IN, in a quiet room, calls it. `say` is the
-- caller's echo for the stall line (default M._holdEcho: the sweep's or the brazier's).
function M._bleedHold(say)
  local bleed = M._bleeding()
  ataxiaTemp = ataxiaTemp or {}
  if bleed < BLEED_MOVE then
    ataxiaTemp.mnemBleedWait = nil
    return false, bleed, "clotted"
  end
  local now = getEpoch()
  local w = ataxiaTemp.mnemBleedWait
  if not w then
    w = { best = bleed, at = now }
    ataxiaTemp.mnemBleedWait = w
  end
  if w.released then return false, bleed, "stalled" end
  if bleed < w.best then w.best, w.at = bleed, now end
  if now - w.at >= BLEED_STALL then
    w.released = true
    local sayFn = say or M._holdEcho
    sayFn("<goldenrod>BLEED STALLED<reset> -- no lower bleeding in " .. BLEED_STALL
      .. "s (bleeding " .. bleed .. "); releasing the bleed hold (SSC may be out of mana or not clotting).")
    return false, bleed, "stalled"
  end
  return true, bleed, "clotting"
end

function M._haemoHold()
  if not mnemHaemophiliac then return false end
  if M._bleedHold() then return true end
  return (M._hpHoldWaits(HAEMO_MOVE_HP)) -- the estimate while health is hidden, with its bound
end

-- THE HOT SPRINGS HEAL BEFORE THE SWEEP WALKS ON (2026-11-29; user: "we should be using this in all
-- situations that we can"). The room is clear and the basher idle, so our equilibrium is free: a Magi
-- with the boon casts bloodboil here when ataxiaBasher_magiHotSpringsHeal (basher/001) says the heal is
-- worth a cast, and the sweep waits for that cast's equilibrium before it steps (a step waits for
-- equilibrium anyway; waiting here keeps MOVE_TIMEOUT from timing a step that sits behind the cast).
-- AT MOST ONE CAST PER CLEAR OF A ROOM (M.explore._boil; a fight here resets it), so a heal that never
-- lifts health (no boon effect, a pattern that never matches) cannot hold the sweep. Off balance or
-- equilibrium with the heal due, it waits for them up to BOIL_WAIT from its first look here. TRUE while
-- it holds the tick. No boon, another class, or the heal not due: false at once, and nothing changes.
-- `site` names the caller for the cast's decision record (default: the sweep's step; M._engageHold passes
-- the brazier pull's). Second return while it holds: what it waits for, for the brazier's refusal.
local BOIL_WAIT = 6 -- seconds: our bloodboil is about 3.4 s of equilibrium, with room for lag
function M._hotSpringsBeforeStep(site)
  if not (magiHotSprings and ataxiaBasher_magiHotSpringsCast and ataxiaBasher_magiHotSpringsHeal) then return false end
  local room = MAP and MAP.current
  local nowT = (getEpoch and getEpoch()) or os.time()
  local w = M.explore._boil
  if not w or w.room ~= room then
    w = { room = room, first = nowT }
    M.explore._boil = w
  end
  if w.at then
    -- Cast here: wait until gmcp shows the cast's equilibrium spent and back, at most BOIL_WAIT.
    local gv = gmcp and gmcp.Char and gmcp.Char.Vitals
    local busy = (ataxiaBasher_magiBloodboilPending and ataxiaBasher_magiBloodboilPending(w.at))
      or (type(gv) == "table" and tostring(gv.eq) ~= "1")
    if busy and (nowT - w.at) < BOIL_WAIT then
      M._scheduleTick(0.5)
      return true, "the bloodboil's equilibrium comes back first"
    end
    return false
  end
  local okB, cast, why = pcall(ataxiaBasher_magiHotSpringsCast, site or "in a cleared room before the sweep walks on")
  if okB and cast then
    w.at = nowT
    M._holdEcho("<cyan>bloodboil<reset> -- the Hot Springs heal before " .. M._holdVoice().before .. " (" .. tostring(why) .. ").")
    M._scheduleTick(0.5)
    return true, "bloodboil cast (" .. tostring(why) .. ")"
  end
  local due = ataxiaBasher_magiHotSpringsHeal()
  if okB and due and (why == "off equilibrium" or why == "off balance") and (nowT - w.first) < BOIL_WAIT then
    M._scheduleTick(0.5)
    return true, "the heal is due; bloodboil waits, " .. tostring(why)
  end
  if ataxia_decision and due then
    local voice = M._holdVoice()
    ataxia_decision(voice.tag, "hold", "no bloodboil before " .. voice.step .. ": " .. tostring(okB and why or cast))
  end
  return false
end

-- Health as the 90% holds say it: the estimate while it is hidden (basher/018), else the prompt's.
local function holdHp()
  return ((ataxiaBasher_safeHpp and ataxiaBasher_safeHpp()) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hpp)) or 0
end

-- A FIGHT IN THIS ROOM STARTS THE CLEAR-ROOM WAITS AGAIN: the fracture wait and its stall clock, the
-- hidden-health wait of the 90% holds (M._hpHoldWaits) and the Hot Springs cast of this room (one per
-- clear). The tick calls it in a room with denizens; with the explorer off, the "targets updated"
-- handler does (M.onBrazierTargets).
function M._fightResetsWaits()
  M.explore._fracWait = nil
  if ataxiaTemp then ataxiaTemp.mnemHiddenWait = nil end
  M.explore._boil = nil
  M._bleedWaitReset()
end

-- THE HOLDS BEFORE THE NEXT FIGHT (2026-12-04), in the tick's order: the Hot Springs heal, bleed, Haemophiliac,
-- Last Word, the spawn-on-kill affixes (017 M._spawnHold), Death's Demise. Each keeps the next fight from
-- starting on a draining pool, a pool a corpse bit into, or fractures that spoil the elixirs. ONE list
-- for the two things that start a fight from a clear room: the sweep's step (M._exploreTick) and, with
-- the explorer off, the brazier pull (M._brazierPick; a pull is an engagement). Returns the hold that
-- applies and its reason, or nil: "hotsprings", "bleed", "haemo", "lastword", "spawn" (third return: the affix)
-- or "fracture". The echoes and the re-check timers stay the tick's; the Death's Demise stall announces
-- itself here, once, as the hidden-health stall does (M._hpHoldWaits). `site`: the Hot Springs cast's.
function M._engageHold(site)
  local boil, boilWhy = M._hotSpringsBeforeStep(site)
  if boil then return "hotsprings", "the Hot Springs heal comes first: " .. tostring(boilWhy) end
  local bleedHold, bleed = M._bleedHold()
  if bleedHold then
    return "bleed", "clot the bleed first (bleeding " .. bleed .. "; SSC clots above " .. BLEED_MOVE .. ")"
  end
  if M._haemoHold() then
    return "haemo", "Haemophiliac: heal to " .. M._hpHoldBar() .. "% first (health " .. holdHp() .. "%)"
  end
  if M._lastWordHold() then
    return "lastword", "Last Word: denizens explode on death; heal to " .. M._hpHoldBar()
      .. "% first (health " .. holdHp() .. "%)"
  end
  local spawnHold, spawnAffix = false, nil
  if M._spawnHold then spawnHold, spawnAffix = M._spawnHold() end
  if spawnHold then
    return "spawn", tostring(spawnAffix) .. ": a kill can spawn an enemy; heal to " .. M._hpHoldBar()
      .. "% first (health " .. holdHp() .. "%)", spawnAffix
  end
  local fracHold, fracWhy = M._fractureHold()
  if fracHold then
    local _, list = M._fractureStacks()
    return "fracture", "Death's Demise: cure the fractures first (" .. list .. ")"
  end
  if fracWhy == "stalled" then
    local _, list = M._fractureStacks()
    M._holdEcho("<indian_red>Death's Demise<reset> -- no fracture cured in " .. FRACTURE_STALL
      .. "s; " .. M._holdVoice().goes .. " with " .. list .. " (SSC applies health only above 70% HP).")
  end
  return nil
end

function M._exploreTick()
  if not M.explore.on then return end
  if not inMnem() then return M._exploreStop("left Mnemosyne") end
  -- A step that waits for equilibrium gives way to a denizen (2026-12-07): the swarm must decide.
  if M.explore.moving and M.explore.queueWaitAt and M._roomHasDenizens and M._roomHasDenizens() then
    M._endQueueWait("a denizen is here")
  end
  if M.explore.moving then return end -- awaiting arrival
  -- A tick ran in a decidable state, so the post-arrival settle window is over: the
  -- room's denizens have had the full TICK_DELAY of quiet to load (each load re-armed
  -- the tick while `settling`). From here, denizen changes (kills) may react fast.
  M.explore.settling = false
  -- Swarm tactics (009) get first look at every decidable tick: assess a crowded
  -- room, hold navigation while pulling/funneling, drive re-entry. Consumed tick =
  -- the sweep must neither announce nor navigate. Loads after us, hence the guard.
  if M.swarm and M.swarm.onTick then
    local ok, consumed = pcall(M.swarm.onTick)
    if ok and consumed then
      -- A swarm state that is deciding every tick IS progress (v4.7.389): a ground recovery
      -- re-checks every 2s and quicklooks every 5s, so the "no progress for 30s" nudge firing
      -- over it was noise. It still fires if the swarm stops ticking.
      if M.swarm.state ~= "idle" and not M._navRefusal() then M._armWatchdog() end
      return
    end
  end
  -- NAVIGATION SUSPENDED -- and this gate sits BELOW the swarm delegation deliberately (v4.7.263).
  --
  -- It used to be the third line of this function, above the delegation, and that was the bug:
  -- every swarm state machine self-ticks through M._scheduleTick, so pausing the sweep also
  -- froze the recovery loop, the funnel and the re-entry. At the boon screen the escape ladder
  -- would fire ONCE (S.onVitals is independent) and then disable itself -- S.onVitals returns
  -- early while state == "recovering", and only the tick can leave that state. Nothing landed,
  -- nothing re-sent an eaten `fly`, nothing enforced RECOVER_MAX, until GO unwedged it. Which
  -- needs the user at the keyboard, i.e. exactly the case a pause is supposed to survive.
  --
  -- Below the delegation: the swarm finishes what is in flight, the sweep starts nothing new.
  if M._navRefusal() then return end
  if M._roomHasDenizens() then
    -- basher is clearing this room; wait. Finding denizens is progress, so reset the
    -- boss-hunt counter. Announce once per room, not every tick.
    M.explore.patrolLoops = 0
    M._fightResetsWaits() -- a fight restarts the fracture, hidden-health and Hot Springs waits
    if M.explore.fightingRoom ~= MAP.current then
      M.explore.fightingRoom = MAP.current
      M.explore.fightingAt = (getEpoch and getEpoch()) or os.time() -- the Bravado clock (swarm/009 S._hitRunApplies)
      M._exploreEcho("clearing this room (" .. denizenCount() .. " denizen(s)) -- basher on it.")
    end
    M._learnBrazierKey()
    return
  end
  M.explore.fightingRoom = nil

  -- THE HOLDS BEFORE THE NEXT FIGHT come from one list (M._engageHold), which the brazier pull also
  -- asks with the explorer off. Here each hold keeps its echo (once per wait) and its re-check timer.
  local hold, holdWhy, spawnAffix = M._engageHold()

  -- The Hot Springs heal before anything else in a cleared room (M._hotSpringsBeforeStep): the holds
  -- below wait for health too, and the step needs the equilibrium the cast takes. It schedules its own
  -- re-check.
  if hold == "hotsprings" then return end

  -- Every wade, even without Haemophiliac. The shared watch also bounds swarm recovery.
  -- Its echo-once flag is session state (ataxiaTemp): M.explore is saved with ataxia.mnemosyne.
  if hold == "bleed" then
    ataxiaTemp = ataxiaTemp or {}
    if not ataxiaTemp.mnemBleedSaid then
      ataxiaTemp.mnemBleedSaid = true
      M._exploreEcho("<goldenrod>BLEED<reset> -- " .. holdWhy .. ".")
    end
    M._scheduleTick(1.5)
    return
  end
  if ataxiaTemp then ataxiaTemp.mnemBleedSaid = nil end

  -- Haemophiliac affix pacing (user-directed: "wade significantly slower"): the room
  -- is clear but the kill's bleed is still draining -- thousands of HP per kill.
  -- Charging into the next room mid-bleed stacks the next fight onto a draining
  -- pool, so hold navigation until HP recovers, re-checking on a short timer.
  if hold == "haemo" then
    if not M.explore._haemoWait then
      M.explore._haemoWait = true
      -- holdWhy opens with "Haemophiliac: " (the brazier's reason line needs the name); the tag has it here.
      M._exploreEcho("<goldenrod>Haemophiliac<reset> -- " .. tostring(holdWhy):gsub("^Haemophiliac: ", "") .. ".")
    end
    M._scheduleTick(1.5)
    return
  end
  M.explore._haemoWait = nil

  -- Last Word affix pacing (user-directed, 2026-08-02): "Denizens explode on death!" -- the
  -- damage lands exactly as the room goes quiet, which is exactly when we would otherwise
  -- walk. Hold until 90% HP so the next room's fight does not open on a bitten-into pool.
  -- Checked AFTER the haemophiliac hold purely so its echo wins when both affixes are up;
  -- either one holding is sufficient, and both use the same 1.5s re-check.
  if hold == "lastword" then
    if not M.explore._lastWordWait then
      M.explore._lastWordWait = true
      M._exploreEcho("<indian_red>Last Word<reset> -- denizens explode on death; healing to " .. M._hpHoldBar() .. "% before moving on"
        .. " (at " .. holdHp() .. "%).")
    end
    M._scheduleTick(1.5)
    return
  end
  M.explore._lastWordWait = nil

  -- Spawn-on-kill affixes (registry 017, v4.7.511): Deathmarked, Deathbound, Dreambound,
  -- Dreamcursed, Heretical, Suffering of Abbadon. A kill can bring an elite assassin, a
  -- nightmare spirit or a priest into this room, so the room going quiet is the wrong moment to
  -- walk at half health. Same 90% and 1.5s re-check as the Last Word hold.
  if hold == "spawn" then
    if not M.explore._spawnWait then
      M.explore._spawnWait = true
      M._exploreEcho("<indian_red>" .. tostring(spawnAffix) .. "<reset> -- a kill can spawn an enemy; healing to " .. M._hpHoldBar() .. "% before moving on"
        .. " (at " .. holdHp() .. "%).")
    end
    M._scheduleTick(1.5)
    return
  end
  M.explore._spawnWait = nil

  -- Death's Demise (v4.7.449): cure every fracture before the next fight. Same shape and 1.5s
  -- re-check as the two affix holds above; it stalls out on its own (see M._fractureHold), and
  -- M._engageHold announces the stall.
  if hold == "fracture" then
    local w = M.explore._fracWait
    if w and not w.announced then
      w.announced = true
      local _, list = M._fractureStacks()
      M._exploreEcho("<indian_red>Death's Demise<reset> -- curing fractures before moving on (" .. list .. ").")
    end
    M._scheduleTick(1.5)
    return
  end

  -- Convocation: after every hold (a hold means "do not start a fight"), before choosing an exit.
  -- Plain send: the basher is idle in an empty room, so no addclearfull wipes it (M.tryBrazier).
  if M.tryBrazier("explore") then
    M._scheduleTick(2)
    return
  end

  local dir, why = M._nextExploreStep()
  if dir then -- still sweeping new ground
    M.explore.hunting = false
    M.explore.patrolLoops = 0
    M.explore.patrolQueue = nil
    -- LOOK FIRST (v4.7.318). A door we have never walked gets one glance; the tick re-runs when
    -- the exits line lands or GLANCE_TIMEOUT expires, and by then _glanceWanted is false for
    -- this door, so the second pass moves. A pending glance holds the step.
    local g = M.explore.glance
    if g and not g.done and g.room ~= MAP.current then
      -- A GLANCE FOR A ROOM WE HAVE LEFT IS DROPPED, NOT WAITED FOR (v4.7.319, deep review,
      -- reproduced). v4.7.318 stopped the resolve re-ticking after a room change so it could
      -- not kill the arrival settle -- correct -- but the settle tick then hit THIS gate, saw a
      -- pending glance, and returned with nothing scheduled; the timeout resolved without a
      -- re-tick; only the 30s watchdog was left. The glance is about the old room's neighbour
      -- and its plan is keyed to the old room, so nothing is lost by discarding it here.
      if M._glanceT then pcall(killTimer, M._glanceT); M._glanceT = nil end
      M.explore.glance = nil
      g = nil
    end
    if g and not g.done then
      -- A WEDGED GLANCE MUST NOT HOLD THE SWEEP FOREVER (deep review, v4.7.318). The timeout
      -- timer is the normal release; if it was lost (killed, never armed, a mock without timers)
      -- this gate would return on every tick -- including the watchdog's -- with nothing left to
      -- clear it. Three times GLANCE_TIMEOUT is far beyond any real glance. (This gate only
      -- runs when a tick runs, so in a quiet room the real bound is the 30s watchdog.)
      local age = ((getEpoch and getEpoch()) or 0) - (tonumber(g.at) or 0)
      if age > GLANCE_TIMEOUT * 3 then
        M._glanceResolve("stale glance forced")
      else
        return
      end
    end
    if M._glanceWanted(dir) then return M._glanceStart(dir) end
    if why == "greater" then
      M._exploreEcho("<yellow>only greater-elemental doors are left<reset> -- going " .. tostring(dir)
        .. " to isolate them.")
    elseif why == "panic" then
      M._exploreEcho("<yellow>only doors into a room that panicked us twice are left<reset> -- going "
        .. tostring(dir) .. ".")
    end
    return M._exploreMove(dir)
  end

  -- Grid fully swept. Don't stop: on a boss ripple (every 5th) the boss spawns at
  -- the end in some already-cleared room, so PATROL the grid to find + clear it and
  -- stop on the boon screen. Give up only after MAX_PATROL_LOOPS fruitless loops
  -- (reset whenever we find something to fight, so a real boss keeps us going).
  if not M.explore.hunting then
    M.explore.hunting = true
    M.explore.patrolLoops = 0
    M.explore.patrolQueue = nil
    M._exploreEcho("grid swept -- patrolling for a boss / straggler until the boon screen.")
  end
  if (M.explore.patrolLoops or 0) > MAX_PATROL_LOOPS then
    M._exploreEcho("no boss / straggler found after patrolling; stopping.")
    return M._exploreStop("nothing left")
  end
  local pdir = M._nextPatrolStep()
  if pdir then
    M._exploreMove(pdir)
  else
    -- Before giving up: if we've blacklisted any exits this ripple, give them ONE second
    -- chance (a spurious move-timeout / lingering prone shouldn't permanently strand a real
    -- exit). Clear the failed set and re-decide once per ripple; if it's a genuine wall it
    -- just re-fails and we quit next time.
    local hasFailed = false
    for _ in pairs(M.explore.failed or {}) do hasFailed = true; break end
    if hasFailed and not M.explore._retriedFailed then
      M.explore._retriedFailed = true
      M.explore.failed = {}
      wallState().noExit = {} -- one more try for the server's walls too; the wall count stays
      M._exploreEcho("<grey>clearing failed exits and retrying before giving up.")
      return M._exploreTick()
    end
    -- NO DATA IS NOT THE SAME ANSWER AS NO EXITS (v4.7.260).
    --
    -- "Nowhere left to patrol" is a claim about the RIPPLE. If the room we are standing in has
    -- no exits recorded at all, it is really a claim about our own ignorance -- and stopping
    -- turns a missing reading into a finished sweep. That is the reported bug: the description
    -- said "You see a single exit leading northeast", the map held nothing, and we announced
    -- the grid was swept and switched off.
    --
    -- Note what else was closed at that moment: the failed-exit rescue above is skipped
    -- (nothing was ever attempted, which is exactly the case most deserving a second look), and
    -- _exploreStop kills the stall watchdog whose nudge would have sent the very `ql` that
    -- refills the exits. So every recovery path shut off together.
    --
    -- A quicklook is free (no balance) and re-prints the exits line, which now feeds the map in
    -- every state. Bounded by _noExitLooks so a room that genuinely has none still terminates.
    local r = MAP.rooms and MAP.current and MAP.rooms[MAP.current]
    local bare = true
    if r then for _ in pairs(r.exits or {}) do bare = false; break end end

    -- THE GAME ALREADY ANSWERED: ZERO (v4.7.263). "There are no obvious exits." is a positive
    -- statement, not silence, so asking again cannot change it -- and this branch is where the
    -- boon-screen storm ended up looping. HOLD rather than stop: `_exploreStop` restores the
    -- basher and clears `explore.on`, and `exploreOnGo` only UN-PAUSES (it needs pausedAtBoon),
    -- so stopping in the holding room kills the sweep for the rest of the run.
    --
    -- Note "no OBVIOUS exits" is not "no exits": the holding room prints this line and still has
    -- the `down` the sweep descends by. That is precisely why the marker never touches
    -- room.exits and is never consulted by unexploredExits / _stepRefusal / the stop decision.
    if r and bare and r.exitsTextZero then
      local held = (tonumber(M.explore._noExitHolds) or 0) + 1
      M.explore._noExitHolds = held
      if held <= 40 then -- x3s = 2 minutes, comfortably past a wave countdown
        if held == 1 then
          M._exploreEcho("<grey>the game reports NO exits from this room<reset>"
            .. " -- waiting for one to open (holding room before the descent?).")
        end
        return M._scheduleTick(3)
      end
    end

    -- Budget RESET ON A GENUINE ARRIVAL rather than per ripple (v4.7.263): as a single counter
    -- spanning the whole level, three bare rooms anywhere exhausted it and every later one was
    -- blind. Not keyed by room either -- a dead-reckoned cell is re-entered many times, and a
    -- spent-and-never-reset key would make that cell permanently unlookable.
    if r and bare and (tonumber(M.explore._noExitLooks) or 0) < 3 then
      M.explore._noExitLooks = (tonumber(M.explore._noExitLooks) or 0) + 1
      M._exploreEcho("<indian_red>no exits recorded for this room<reset> -- <cyan>QL<reset>"
        .. " and re-deciding (" .. M.explore._noExitLooks .. "/3).")
      send("ql", false)
      return M._scheduleTick(1.5)
    end
    -- SAY WHY, DO NOT JUST SAY "SWEPT" (v4.7.260). The reported stop printed "grid swept --
    -- nowhere left to patrol" in a room with one unwalked exit; the truth was a single refusal,
    -- and nothing on screen carried it. A stop that hides its reason costs a `mnem explore why`
    -- and a round trip to find out -- print the refusals with the stop instead.
    local refusals = {}
    for num in pairs(MAP.rooms or {}) do
      for _, d in ipairs(MAP.unexploredExits(num) or {}) do
        local why = M._stepRefusal(num, d)
        if why then refusals[#refusals + 1] = tostring(num) .. " " .. d .. ": " .. why end
      end
    end
    if #refusals > 0 then
      table.sort(refusals)
      M._exploreEcho("<indian_red>every remaining exit was refused<reset> --")
      for i = 1, math.min(#refusals, 6) do cecho("\n    <DimGrey>" .. refusals[i]) end
      cecho("\n")
    end
    M._exploreStop("nowhere left to patrol")
  end
end

-- ---------------------------------------------------------------------------
-- Start / stop
-- ---------------------------------------------------------------------------

-- WEAR ARMOUR before a sweep starts (v4.7.175, user-directed). Diving a ripple without
-- armour is a silent, entirely avoidable damage multiplier, and armour comes off for all
-- sorts of ordinary reasons (a morph, a swap, a death). Cheap insurance: WEAR costs no
-- balance, so this rides any round, and re-wearing what is already on is a harmless no-op
-- ("You are already wearing this item.").
--
-- Sent DIRECTLY rather than queued: the basher rebuilds its command every prompt with
-- `queue addclearfull`, which wipes queued lines -- the same reason the hyena/falcon
-- passive orders and the disarm recovery bypass the queue.
function M._wearArmour()
  send("wear armour", false)
end

-- FURY ON AT EVERY DESCENT (v4.7.285, user: "every time we enter the wade (go down into the main
-- rooms) we should ensure we do FURY ON").
--
-- Fury of Ages makes FURY worth holding almost permanently -- 45 minutes of every hour, +8
-- strength and 20% faster balance -- and the wade entry is the natural moment to assert it: the
-- boon screen is a gap in which it can lapse, exactly like the armour and the Bard's performance
-- that this sits beside.
--
-- ASKING COSTS NOTHING BECAUSE THE REFUSAL IS AN ANSWER. If fury is already up the game says
-- "You're already raged with fury!", which trigger 056 reads as confirmation -- so the redundant
-- send is not waste, it is a free state probe. That is why this does not gate on
-- `ataxiaTemp.infFuryOn`: our flag is the thing being verified, and gating on it would make the
-- check believe itself.
--
-- CLASS-KEYED to the two that actually have fury (Runewarden, Infernal), listed explicitly rather
-- than via ataxia_isClass("knight"), which is true for all three knights. Sent DIRECTLY, like the
-- armour: `queue addclearfull` would wipe it.
function M._furyCheck()
  if not infFuryOfAges then return end
  if not (ataxia_isClass and (ataxia_isClass("runewarden") or ataxia_isClass("infernal"))) then
    return
  end
  send("fury on", false)
end

-- BARD: confirm the bash performance survived the ripple (user, 2026-08-03: "after selecting
-- the boons, we should send the command PERFORMANCE to ensure we have our stuff up").
--
-- The boon screen is a natural gap -- the wave ends, you pick, you wade -- and a performance
-- can lapse across it with nothing on screen to say so. Everything else that knows about the
-- performance is REACTIVE: the fade line (trigger 002), the "not in fact performing" error
-- (005), the "already performing" refusal (006). All of them need something to go wrong first.
-- PERFORMANCE is the one cheap way to ASK, and the natural moment to ask is the same
-- per-ripple entry that re-wears armour.
--
-- Trigger 001 parses the answer ("Your grand performance shall last another N minutes.") and
-- clears the probe stamp. If nothing clears it inside the window the honest reading is "we are
-- not performing" -- whatever the game actually said -- so recompose. That covers the reply
-- wording we have never captured without guessing at it.
--
-- Sent DIRECTLY, like the armour: `queue addclearfull` would wipe it.
function M._bardPerformanceCheck()
  if (gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class) ~= "Bard" then return end
  if not (ataxiaBasher and ataxiaBasher.enabled) then return end
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.bardPerfProbe = true
  -- `PERFORMANCE SHOW`, not bare `PERFORMANCE` (v4.7.209). The bare form is NOT a command --
  -- the game answers it with its syntax help: PERFORMANCE SHOW / END / SUSPEND / RESUME.
  --
  -- This was worse than a no-op. Trigger 001 never saw an answer, so the probe ALWAYS timed
  -- out and ALWAYS recomposed -- on every ripple entry, whether or not a performance was up.
  -- A check added to "ensure our stuff is up" was instead forcing a redundant recompose at
  -- every boon screen, and generating the "You are already performing" refusals that trigger
  -- 006 then had to absorb.
  --
  -- Galling because this is the SECOND time in one day, and I wrote the rule down after the
  -- first: v4.7.203 fixed exactly this in `M._relatchBoons` (bare `BOONS`, when the valid
  -- forms are BOON CLAIMED / OPTIONS / CLAIM / CONTEMPLATE), and the lesson recorded in
  -- AGENTS.md was "unexplained syntax help in a combat log is one of OUR commands being
  -- rejected -- for any command the package sends only once, check the verb form against its
  -- siblings". Then I shipped a bare-verb command in the very next feature.
  send("performance show", false)
  tempTimer(2, function()
    if not ataxiaTemp.bardPerfProbe then return end -- trigger 001 answered: performance is up
    ataxiaTemp.bardPerfProbe = nil
    if ataxiaBasher_bardCompose then ataxiaBasher_bardCompose() end
  end)
end

-- RE-LATCH THE BOON FLAGS (v4.7.188). Every boon flag (mnemRageFuelled, mnemThunderclap,
-- bardWarmarch, ...) is set by one of exactly two signals: the `BOON CLAIM` alias intercept
-- at the moment you take it, or that boon's row in the BOONS list. Neither fires for a boon
-- you ALREADY OWNED before its handling shipped, or when a claim happened outside the alias
-- -- so a boon could be active in the game and inert in the system, silently, with nothing
-- on screen to say so.
--
-- `BOONS` is authoritative for what we own, and every boon trigger latches off its rows, so
-- one send re-latches ALL of them at once. Fired once per run (not per ripple -- the flags
-- only reset at run start, so repeating it would be pure spam), from whichever explorer
-- entry point comes first.
--
-- Deliberately NOT latched from the boon's DESCRIPTION text, which would be the obvious
-- trick and is wrong here: descriptions also appear on the OFFER screen, listing boons we
-- were shown and did not take. That is the opposite of the affix parser, where the
-- ongoing-effects block only ever lists what is actually active.
-- The guard lives on ataxiaTemp, NOT on M (= ataxia.mnemosyne), and that is load-bearing.
-- `ataxia` is serialized wholesale (`table.save(file_loc, sanitizeForSave(ataxia))`,
-- 001_Save_Load_Settings:79) and deepMerge lets a non-table disk value overwrite
-- unconditionally (:239). The boon flags this exists to restore are bare globals that do NOT
-- persist -- so after a reload they come back nil while a guard stored on M would come back
-- TRUE from disk, the relatch would no-op, and the boons would stay inert. That is precisely
-- the bug this function exists to prevent, reappearing through the one path (reload
-- mid-run) where it matters most, and failing silently. Found by review, v4.7.192.
function M._relatchBoons()
  ataxiaTemp = ataxiaTemp or {}
  if ataxiaTemp.mnemBoonsRelatched then return end
  ataxiaTemp.mnemBoonsRelatched = true
  -- `BOON CLAIMED`, not `BOONS` (v4.7.203). `BOONS` is not a command -- the game answers it
  -- with its syntax help, which lists exactly four forms: BOON CLAIMED / OPTIONS /
  -- CLAIM <name> / CONTEMPLATE <name>. So this function has NEVER re-latched anything since
  -- it shipped in v4.7.188; it sent an invalid command once per run and printed a syntax
  -- block into the middle of combat. Caught from a live log, 2026-08-03.
  --
  -- Sobering, because the function was touched three times without anyone checking the
  -- command existed: shipped v4.7.188, "corrected" in v4.7.192 (its guard moved to
  -- ataxiaTemp -- a real bug, but in a no-op), and read by the Codex review. Every pass
  -- reasoned about WHEN to send and never about WHAT.
  --
  -- CLAIMED is the right form: it lists the boons we own as `<name>  <echoes>  <rarity>`,
  -- which is exactly the row `mnemosyne/013_Boons_List_Row` parses and the shape of every
  -- per-boon flag trigger (`^Songstep\s+\d+\s+\w+`). Every other boon command in the
  -- package already uses the `boon <verb>` form -- `boon claim`, `boon contemplate`.
  send("boon claimed", false)
end

-- Resume a paused sweep. Re-assert the explore-mode basher config (idempotent; guards a flag that
-- flickered during the pause -- notably inMnemosyne, missed between floors) and reset per-ripple
-- progress, mirroring the fresh-start path so the next ripple starts clean. _prevBasher is
-- deliberately NOT re-saved -- it still holds the original pre-sweep state for the eventual real stop.
function M._exploreResume(reason)
  ataxiaBasher = ataxiaBasher or {}
  ataxiaBasher.enabled = true
  ataxiaBasher.manual = true
  ataxiaBasher.areabash = false
  ataxiaBasher.autoLearn = true
  -- Through the shared setter, not a direct write: it owns the transition guard and raises
  -- "mnemosyne entered", which arms every tower-only mode. A direct write is silent, so a
  -- resume that is the FIRST thing to notice we are inside would arm none of them.
  if ataxiaBasher_mnemHere then ataxiaBasher_mnemHere("explore resume") else ataxiaBasher.inMnemosyne = true end
  M.explore.pausedAtBoon = false
  M.explore.moving = false
  -- A NEW SWEEP INHERITS NO ADJACENCY CLAIM (v4.7.262). fromRoom/fromDir describe the last move
  -- ARMED, which across a pause/resume or an off/on belongs to a context that no longer exists
  -- -- and onLava reading them as fact is how an edge on the far side of the grid got condemned.
  M.explore.fromRoom, M.explore.fromDir = nil, nil
  M.explore.failed = {}
  M.explore._retriedFailed = nil -- fresh one-shot failed-exit retry for this ripple
  if ataxiaTemp then ataxiaTemp.mnemWalls = nil end -- the server's walls and the wall count
  M.explore.hunting = false
  M.explore.patrolQueue = nil
  M.explore.patrolLoops = 0
  M.explore.iceSlips = 0
  M.explore.settling = true -- treat the current room like an arrival: let denizens settle first
  M._raidoRipple = nil      -- new ripple, new holding room: the Homebound raido re-arms
  M._hermitRipple = nil     -- ...and so does the Seclusion hermit (v4.7.385)
  -- Resume is the per-RIPPLE entry point (GO calls it after every boon screen), so this is
  -- also where armour gets re-checked before each dive -- not just on the first `explore on`.
  M._wearArmour()
  M._bardPerformanceCheck() -- per-ripple: a performance can lapse across the boon screen
  M._furyCheck()            -- ...nor un-furied, if the boon makes fury worth holding
  -- ONCE PER RUN, unlike its three neighbours: a baseline is a run-scoped fact, and the earlier
  -- it is taken the fewer boons are already priced into it (user: "in the very beginning").
  if M.auditBaselineOnWade then pcall(M.auditBaselineOnWade) end
  M._relatchBoons()   -- once per run: re-latch boon flags we may have owned before load
  if M.swarm and M.swarm.onRipple then pcall(M.swarm.onRipple) end -- fresh ripple: new pull budgets
  M._exploreEcho("<green>resuming<reset> the sweep" .. (reason and (" (" .. reason .. ")") or "") .. ".")
  M._scheduleTick()
  M._armWatchdog()
end

-- On GO (the new wave, after you pick a boon and wade), auto-resume a boon-screen pause: LOOK first
-- to establish the ripple's holding room (its only exit is `down` into the 4x4, and dementia can
-- otherwise leave a stale room around us), then resume the sweep. No-op unless paused at a boon.
function M.exploreOnGo()
  if not M.explore.pausedAtBoon then return end
  send("look")
  M._exploreResume("GO")
end

function M.exploreOn()
  if M.explore.on and M.explore.pausedAtBoon then
    return M._exploreResume() -- manual `mnem explore on` also un-pauses
  end
  if M.explore.on then return M._exploreEcho("already running.") end
  if not canStart() then
    return M.echo("<indian_red>[explore]<reset> not in Mnemosyne -- nothing to sweep.")
  end
  -- Drive combat with the autobasher in MANUAL mode (attacks in place, no
  -- mapper-move) + auto-learn (so Mnemosyne denizens populate targetList[""]) +
  -- no-flee. Save prior state to restore on stop.
  ataxiaBasher = ataxiaBasher or {}
  M.explore._prevBasher = {
    enabled = ataxiaBasher.enabled, manual = ataxiaBasher.manual,
    areabash = ataxiaBasher.areabash, autoLearn = ataxiaBasher.autoLearn,
  }
  M.explore._raisedBasher = not ataxiaBasher.enabled
  ataxiaBasher.enabled = true
  ataxiaBasher.manual = true
  ataxiaBasher.areabash = false
  ataxiaBasher.autoLearn = true
  if ataxiaBasher_mnemHere then ataxiaBasher_mnemHere("explore on") else ataxiaBasher.inMnemosyne = true end
  if M.explore._raisedBasher and raiseEvent then raiseEvent("basher enabled") end

  M.explore.on = true
  M.explore.moving = false
  M._bleedWaitReset() -- a new sweep: a watch from a manual fight must not release its bleed at once (review 2026-12-11)
  -- A NEW SWEEP INHERITS NO ADJACENCY CLAIM (v4.7.262). fromRoom/fromDir describe the last move
  -- ARMED, which across a pause/resume or an off/on belongs to a context that no longer exists
  -- -- and onLava reading them as fact is how an edge on the far side of the grid got condemned.
  M.explore.fromRoom, M.explore.fromDir = nil, nil
  M.explore.failed = {}
  M.explore._retriedFailed = nil
  if ataxiaTemp then ataxiaTemp.mnemWalls = nil end -- the server's walls and the wall count
  M.explore.hunting = false
  M.explore.patrolQueue = nil
  M.explore.patrolLoops = 0
  M.explore.iceSlips = 0
  M.explore.settling = true -- treat the starting room like an arrival: let its denizens settle first
  M._wearArmour()           -- never start a sweep undressed
  M._bardPerformanceCheck() -- ...nor unperforming
  M._furyCheck()            -- ...nor un-furied
  if M.auditBaselineOnWade then pcall(M.auditBaselineOnWade) end
  M._relatchBoons()   -- once per run: re-latch boon flags we may have owned before load
  if M.swarm and M.swarm.onRipple then pcall(M.swarm.onRipple) end -- fresh sweep: fresh tactics state
  M._exploreEcho("<green>ON<reset> -- sweeping the 4x4, clearing to the boon screen (patrols for the boss on boss ripples). (<a_darkmagenta>mnem explore off<reset> to stop)")
  M._scheduleTick()
  M._armWatchdog()
end

function M._exploreStop(reason)
  if not M.explore.on then return end
  if M.swarm and M.swarm.reset then pcall(M.swarm.reset, reason) end -- covers death + leave-tower
  M.explore.on = false
  M.explore.pausedAtBoon = false
  M.explore.moving = false
  M.explore.tacticalMove = false
  M.explore.fightingRoom, M.explore.fightingAt = nil, nil -- a restart stamps its own fight (the Bravado clock)
  M._bleedWaitReset()
  if M._explTickT then pcall(killTimer, M._explTickT); M._explTickT = nil end
  if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
  if M._explWatchT then pcall(killTimer, M._explWatchT); M._explWatchT = nil end
  if M._glanceT then pcall(killTimer, M._glanceT); M._glanceT = nil end
  M.explore.glance = nil
  -- Restore the basher to how we found it.
  local p = M.explore._prevBasher
  if p and ataxiaBasher then
    ataxiaBasher.manual = p.manual
    ataxiaBasher.areabash = p.areabash
    ataxiaBasher.autoLearn = p.autoLearn
    if M.explore._raisedBasher then
      ataxiaBasher.enabled = p.enabled
      if raiseEvent then raiseEvent("basher disabled") end
    end
  end
  M.explore._prevBasher = nil
  M._exploreEcho("<grey>off<reset>" .. (reason and (" (" .. reason .. ")") or "") .. ".")
end

function M.exploreOff()
  if not M.explore.on then return M._exploreEcho("not running.") end
  M._exploreStop("stopped")
end

function M.exploreToggle()
  if M.explore.on then M.exploreOff() else M.exploreOn() end
end

-- One line for status/why: what the recon is doing right now.
function M._glanceLine()
  local g = M.explore.glance
  local on = M._glanceEnabled() and "on" or "off"
  if not g then return "glance recon: " .. on end
  return "glance recon: " .. on .. " -- " .. (g.done and "last" or "PENDING") .. " "
    .. tostring(MAP.shortDir and MAP.shortDir(g.dir) or g.dir) .. " from " .. tostring(g.room)
    .. (g.lava and " (LAVA)" or "")
end

function M.exploreStatus()
  M.echo("<gold>[explore]<reset> " .. (M.explore.on and (M.explore.pausedAtBoon and "<cyan>paused (boon screen)" or "<green>ON") or "<grey>off")
    .. "<reset> inMnem=" .. tostring(inMnem())
    .. " denizens=" .. tostring(M._roomHasDenizens())
    .. " moving=" .. tostring(M.explore.moving) .. (M.explore.tacticalMove and " (tactical)" or "")
    .. " swarm=" .. tostring(M.swarm and M.swarm.state or "n/a")
    .. " next=" .. tostring(M._nextExploreStep()))
  M.echo("<gold>[explore]<reset> brazier: " .. tostring(mnemConvocation == true and (M.explore._brazierWhy or "ready or not yet checked") or "no Convocation boon"))
  -- A pending glance HOLDS the step and its send is echo-suppressed, so without this line a
  -- held sweep looked identical to a stalled one (v4.7.319, deep review).
  M.echo("<gold>[explore]<reset> " .. M._glanceLine())
  M.echo("<gold>[explore]<reset> " .. M._greaterLine())
end

-- Doors a glance showed 2+ greater elementals behind, and how long each still waits (v4.7.431).
function M._greaterLine()
  local out = {}
  local t = (getEpoch and getEpoch()) or 0
  for num, dirs in pairs(M.explore.greaterEdges or {}) do
    for d, rec in pairs(dirs) do
      if M._greaterHeld(num, d) then
        out[#out + 1] = tostring(num) .. " " .. tostring(MAP.shortDir and MAP.shortDir(d) or d)
          .. " (" .. tostring(rec.n) .. ", " .. math.floor(GREATER_SKIP - (t - (tonumber(rec.at) or 0))) .. "s)"
      end
    end
  end
  table.sort(out)
  return "greater doors waiting: " .. (#out > 0 and table.concat(out, ", ") or "none")
end

-- The ripple is complete when the boon-offer screen appears. PAUSE the sweep (stop navigating so
-- you can pick a boon + wade) but leave the basher exactly as the sweep set it -- enabled + manual
-- + autoLearn + no-flee. We no longer stop/restore/disable the basher here: it stays on through the
-- boon pick and into the next ripple, and `mnem explore on` un-pauses to sweep again. `on` stays
-- true so the normal lifecycle (leave-tower, death, `mnem explore off`) still restores the basher on
-- the real stop, and `_prevBasher` is preserved so that restore uses the original pre-sweep state.
-- Called from the boon-offer trigger regardless of telemetry state.
function M.onBoonScreen()
  if not M.explore.on or M.explore.pausedAtBoon then return end
  if M.swarm and M.swarm.reset then pcall(M.swarm.reset, "boon screen") end -- every ripple ends here
  M.explore.pausedAtBoon = true
  M.explore.moving = false
  M.explore.tacticalMove = false
  if M._explTickT then pcall(killTimer, M._explTickT); M._explTickT = nil end
  if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
  if M._explWatchT then pcall(killTimer, M._explWatchT); M._explWatchT = nil end
  M._exploreEcho("<green>boon screen up<reset> -- ripple swept. Pick a boon and wade; basher stays on (<a_darkmagenta>mnem explore on<reset> to resume, <a_darkmagenta>off<reset> to stop).")
end

-- Slain in the tower: death boots you out of the ripple (you respawn elsewhere),
-- so a running sweep must stop -- otherwise it keeps trying to walk/fight from the
-- wrong place. No-op if not sweeping. Called from the Mnemosyne death trigger.
function M.exploreOnDeath(killer)
  M._bleedWaitReset() -- explorer on or off: the brazier and the kite wait on it too
  if not M.explore.on then return end
  M._exploreEcho("<indian_red>slain" .. ((type(killer) == "string" and killer ~= "") and (" by " .. killer) or "") .. "<reset> -- stopping the sweep.")
  M._exploreStop("slain")
end

-- ---------------------------------------------------------------------------
-- Event hooks
-- ---------------------------------------------------------------------------

-- Arrival handler body (extracted so it's unit-testable). The map (005) records the
-- room first (loads earlier, registers first, so MAP.current is already updated when
-- we run), then we clear the moving flag and (debounced) decide the next step.
--
-- Only a REAL arrival -- the room actually changed -- ends a move. A same-room
-- Room.Info re-push must NOT be mistaken for an arrival: several things re-push the
-- current room without our having moved (our own stall-watchdog `ql`, the
-- target-not-here `ql` reflex, a stray server re-send). If we cleared `moving` on
-- those, an in-flight move -- specifically the ice-slip retry loop, the one thing
-- that keeps `moving` true past the move timeout -- would be aborted: onIceSlip's
-- `moving` guard would then drop subsequent slips and the next tick would re-issue
-- the exit as a fresh move, resetting the MAX_ICE_SLIPS counter and livelocking the
-- sweep on a stuck icy exit. So treat "moving AND still in the room we left" as
-- "not arrived yet" and leave the move/ice machinery alone.
function M._onExploreRoom()
  -- Every room change, explorer on or off: the brazier's fought-room stamp belongs to one room.
  M._brazierNoteRoom(true)
  -- The Seclusion hermit landing (009, v4.7.385) owns this event: it walks us back down.
  if M.swarm and M.swarm.onSeclusionRoom and M.swarm.onSeclusionRoom() then return end
  if not M.explore.on then return end
  -- ARRIVAL DETECTION UNDER DEMENTIA (v4.7.250). The normal test is "the room number changed",
  -- which is worthless when the number is re-invented on every look: it reads TRUE for a plain
  -- `ql` and FALSE never. Under dead reckoning the question is answered by what WE did instead
  -- -- a gmcp.Room while a move is in flight is the arrival, because every way a move can fail
  -- (Room.WrongDir, the wall line, the ice slip, the move timeout) clears `moving` first.
  -- The recording and the reckoning belong to 005's handler, which fires first. All this
  -- needs to know is that the normal arrival test cannot be trusted here: "the room number
  -- changed" is worthless when the number is re-invented on every look -- it reads TRUE for a
  -- plain `ql` and never FALSE. Under dead reckoning a gmcp.Room while a move is in flight IS
  -- the arrival, because every way a move can fail (Room.WrongDir, the wall line, the ice
  -- slip, the move timeout) clears `moving` first.
  -- ARRIVAL UNDER DEMENTIA (v4.7.250, corrected v4.7.251). "The room number changed" is
  -- worthless when the number is re-invented: it reads TRUE for a plain look and never FALSE,
  -- so every event became an arrival, `moving` was cleared, and the tick issued ANOTHER move.
  -- The live log is that loop -- "room clear -> moving e" eight times in five seconds.
  --
  -- The reckoning's arm flag is the answer: it is set when a move is sent and consumed by the
  -- first event after it. While it is still armed we have not been credited with the step yet,
  -- so this IS the arrival; once consumed, further events are looks and must not end the move
  -- or re-decide.
  local dr = MAP and MAP.drActive and MAP.drActive()
  local sameRoom
  if dr then
    sameRoom = M.explore.moving and (MAP._drArmed ~= nil)
  else
    sameRoom = M.explore.moving and MAP and MAP.current ~= nil
      and MAP.current == M.explore.fromRoom
  end
  if not sameRoom then -- a genuine arrival (or we weren't moving): end the move
    -- An arrival after a move ends a wall count; a look (not moving) does not (v4.7.605).
    if M.explore.moving then
      local w = wallState()
      w.streak, w.rereadAt = nil, nil -- the look belongs to the room it was asked in (v4.7.606)
    end
    M.explore.moving = false
    M.explore.tacticalMove = false
    if M._explMoveT then pcall(killTimer, M._explMoveT); M._explMoveT = nil end
    -- Open the settle window: the new room's Char.Items (denizens) will land in a
    -- following "targets updated"; keep the full TICK_DELAY until they've settled.
    M.explore.settling = true
    -- ASK FOR THE EXITS (v4.7.251, user: "if needed the auto mapper should do a QL to see
    -- room exits"). Under dementia gmcp's exit table is keyed to invented room ids, so the
    -- prose line -- "You see exits leading northeast, southeast, and south." -- is the only
    -- honest reading, and QL is how we get it on demand. Free (no balance), and only when the
    -- cell has no exits recorded yet, so it costs one line per genuinely new cell.
    -- A GENUINE ARRIVAL REFILLS THE ASK BUDGET. Both counters are about the room we are
    -- standing in, and we are now standing somewhere else.
    M.explore._noExitLooks, M.explore._noExitHolds = nil, nil

    -- THE ARRIVAL NO LONGER ASKS FOR EXITS (v4.7.263). This is where the boon-screen ql storm
    -- was emitted from: no counter, no throttle, no token, and its own `ql` re-raised the very
    -- event that re-ran it. Two things made it non-terminating -- 005 rebuilt room.exits from
    -- the empty gmcp table on each push (fixed there), and the holding room genuinely reports
    -- no obvious exits, so the answer could never satisfy the question.
    --
    -- It was also redundant even when it worked: this handler runs BEFORE the room's own
    -- description has been processed, so it asked for exits the very next line was about to
    -- supply. Asking now belongs to the tick, 0.5s later, by which point the description has
    -- already fed the map -- see M._askExitsMaybe.
  end
  -- THE TICK IS KEPT WHILE PAUSED, DELIBERATELY (v4.7.263). It is a decision point, not an
  -- action -- _exploreTick refuses to navigate, below the swarm delegation -- and it is the
  -- ONLY clock S._beginEscape's indoor branch has: that branch sets state = "pulling", arms the
  -- hold, sends the retreat, and does NOT self-schedule. Suppress this and an indoor escape
  -- taken during the pause never reaches `recovering`, swarmHold self-clears at 8s, and the
  -- basher resumes swinging at crash HP with the recovery abandoned (the v4.7.235/252 family).
  M._scheduleTick()
  -- The WATCHDOG is navigation-only -- it exists to `ql` the sweep unstuck -- so it does not
  -- re-arm while suspended. onBoonScreen killed the outstanding one, and both resume paths arm
  -- a fresh one, so nothing is lost.
  if not M._navRefusal() then M._armWatchdog() end
end

-- `gmcp.Room.Info`, NOT the `gmcp.Room` prefix (v4.7.263) -- and it MUST match 005's
-- registration. Mudlet raises the prefix for Room.Players / AddPlayer / RemovePlayer /
-- WrongDir too, and every one of those reached `sameRoom == false` here, i.e. was treated as a
-- genuine ARRIVAL: `moving` cleared, the move timeout killed, the settle window opened, all
-- while a move was still in flight. Another player entering the room was enough.
--
-- Moving 005 alone would not have been enough either: this handler is where the arrival
-- decision is actually made, so it has to decline the same events 005 declines.
if M._explRoomH then killAnonymousEventHandler(M._explRoomH) end
M._explRoomH = registerAnonymousEventHandler("gmcp.Room.Info", function() M._onExploreRoom() end)

-- Denizen change (killed / left / arrived): re-decide. The "killed the last mob ->
-- move on" case wants FAST_TICK -- denizensHere is already current. BUT arriving in a
-- room ALSO raises "targets updated" (the new room's Char.Items load), and a mob can
-- load a beat AFTER the room does; while `settling` (set on arrival, cleared by the
-- first tick) we must keep the full TICK_DELAY so we don't decide the room is empty
-- and walk past a late-loading denizen. Each load during settling re-arms TICK_DELAY,
-- so the tick only fires after the contents have been quiet for the settle window.
if M._explTgtH then killAnonymousEventHandler(M._explTgtH) end
M._explTgtH = registerAnonymousEventHandler("targets updated", function()
  -- The explorer off: learn the Convocation keyword here instead of in the tick (2026-12-04).
  if not M.explore.on then return M.onBrazierTargets() end
  -- Same split as the arrival handler: a denizen change is exactly what a ground recovery must
  -- react to, so the tick still fires; the watchdog is navigation and does not re-arm.
  M._scheduleTick(M.explore.settling and TICK_DELAY or FAST_TICK)
  if not M._navRefusal() then M._armWatchdog() end
end)

-- Server-authoritative wall: gmcp Room.WrongDir (body = the non-existent direction). Condemns
-- the exit instantly instead of waiting out MOVE_TIMEOUT and prunes it from the known graph.
if M._explWrongDirH then killAnonymousEventHandler(M._explWrongDirH) end
M._explWrongDirH = registerAnonymousEventHandler("gmcp.Room.WrongDir", function()
  M.onWrongDir(gmcp and gmcp.Room and gmcp.Room.WrongDir)
end)

-- Reload / auto-update: M (and M.explore) persist across an uninstall→install but
-- the timers don't, so a running sweep would be left half-alive with the basher
-- force-mutated. Start clean: mark it off (the user re-issues `mnem explore on`).
if M._explLoadH then killAnonymousEventHandler(M._explLoadH) end
M._explLoadH = registerAnonymousEventHandler("sysLoadEvent", function()
  M.explore.on = false
  M.explore.pausedAtBoon = false
  M.explore.moving = false
  M.explore.tacticalMove = false
  M.explore.lavaRooms = {}
  M.explore.lavaEdges = {}
  M.explore.greaterEdges = {}
  M.explore._noExitLooks = nil
  M.explore.glance = nil
  if M._glanceT then pcall(killTimer, M._glanceT); M._glanceT = nil end
  -- The tick timer's id of the last session (review 2026-12-04): it sits on the saved ataxia.mnemosyne,
  -- and its timer did not survive the load. Forget it, never kill it: the same number can now name
  -- another timer, and M._scheduleTick kills the id it holds.
  M._explTickT = nil
  M._glanceLineOff()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.bossChases, ataxiaTemp.bossPanicAt = nil, nil
  ataxiaTemp.mnemLavaPlan = nil
  M.explore._prevBasher = nil
  M._bleedWaitReset()
end)
-- A reload of this script (a package update in a running session keeps ataxiaTemp): no old bleed watch.
M._bleedWaitReset()
