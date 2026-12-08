--[[mudlet
type: script
name: Autobashing Functions
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Basher
- Bashing
- genRunning
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[mudlet
type: script
name: Autobashing Functions
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Basher
- Bashing
- genRunning
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- Re-queue interval (seconds): controls how often we refresh the server-side queue
-- while off-balance. Server queue (freestand) handles actual balance gating.
local ANTI_SPAM_DELAY = 0.3

-- ============================================================================
-- Swiftcurse charge detection (GMCP-based, works during blackout)
-- Swiftcurse uses EQ only. If we see 2 consecutive EQ recoveries (EQ 0→1)
-- while BAL was never consumed, the swiftcurse charge-up succeeded.
-- ============================================================================
ataxiaBasher_prevEq = nil       -- previous EQ state (true/false)
ataxiaBasher_prevBal = nil      -- previous BAL state (true/false)
ataxiaBasher_eqOnlyCount = 0    -- consecutive EQ-only recoveries

function ataxiaBasher_detectSwiftcurseCharge()
  if not ataxiaBasher.enabled then return end
  if not ataxia_isClass("Shaman") then return end

  local curEq = (gmcp.Char.Vitals.eq == "1")
  local curBal = (gmcp.Char.Vitals.bal == "1")

  -- Detect BAL consumed (went from true to false) → reset counter (normal attack)
  if ataxiaBasher_prevBal == true and not curBal then
    ataxiaBasher_eqOnlyCount = 0
  end

  -- Detect EQ recovery (went from false to true) while BAL stayed up
  if ataxiaBasher_prevEq == false and curEq and ataxiaBasher_prevBal == true and curBal then
    ataxiaBasher_eqOnlyCount = ataxiaBasher_eqOnlyCount + 1
    if ataxiaBasher_eqOnlyCount >= 2 and (curseCharge or 0) <= 1 then
      -- The game's count comes from trigger 012; this guess is ten curses (wiki) plus a skull
      -- pendant's 2/4/6 (misc_scripts/033). It was a fixed 15 (v4.7.494).
      curseCharge = 10 + (ataxia_artefactSize and ataxia_artefactSize("swiftcurse", "add", 0) or 0)
      ataxiaBasher_eqOnlyCount = 0
    end
  end

  ataxiaBasher_prevEq = curEq
  ataxiaBasher_prevBal = curBal
end

if ataxiaBasher_swiftcurseHandler then
  killAnonymousEventHandler(ataxiaBasher_swiftcurseHandler)
end
ataxiaBasher_swiftcurseHandler = registerAnonymousEventHandler("gmcp.Char.Vitals", "ataxiaBasher_detectSwiftcurseCharge")

-- ============================================================================
-- Global safety throttle: detect runaway attack loops
-- ============================================================================
ataxiaBasher_cmdCount = 0
ataxiaBasher_cmdWindowStart = 0

function ataxiaBasher_throttleCheck()
  local now = getEpoch()
  if now - ataxiaBasher_cmdWindowStart > 1.0 then
    ataxiaBasher_cmdWindowStart = now
    ataxiaBasher_cmdCount = 0
  end
  ataxiaBasher_cmdCount = ataxiaBasher_cmdCount + 1
  -- Pre-queuing sends harmless queue-replace commands every 0.3s, plus GMCP dispatch
  -- fires on vitals changes. 12/sec is safe — server queue only executes 1 per balance.
  if ataxiaBasher_cmdCount > 12 then
    ataxiaEcho("THROTTLE: Excessive attack rate detected (" .. ataxiaBasher_cmdCount .. " in 1s)! Pausing for safety.")
    ataxiaBasher_atk = true
    if ataxiaBasher_atkTimer then killTimer(ataxiaBasher_atkTimer) end
    ataxiaBasher_atkTimer = tempTimer(2.0, function()
      ataxiaBasher_atk = false
      ataxiaBasher_atkTimer = nil
    end)
    return false
  end
  return true
end

-- ============================================================================
-- UNIFIED DISPATCH GATE: the primary attack dispatch path (prompt + gmcp vitals).
-- NOTE: a handful of triggers call ataxiaBasher_attack() DIRECTLY (stun-gone 723,
-- the blackout balance branches, the manual bash key, the shikudo-error retry) --
-- gates that must bind EVERY caller (e.g. the swarm-tactics hold) live inside
-- ataxiaBasher_attack() itself; the copies here are just the cheap fast path.
-- The ataxiaBasher_atk flag is ONLY reset by the timer callback.
-- ============================================================================
-- The gates below are recorded in the decision log (misc_scripts/034, `why`) as holds of the
-- `basher` system, each with its reason. They replace the hidden `[DBG]` echoes that were here behind
-- `ataxiaBasher_debug` (Stage 2 of docs/plans/decision-log.md, open question 6). A record changes no
-- return value, no send and no state.
local function gateOn()
  local W = ataxiaWhy
  return (W and W.on and W.on()) and true or false
end
-- One gate = one `basher` frame with its hold; anything the gate itself sends lands in it too.
local function gateOpen(reason, ...)
  if not gateOn() then return false end
  ataxiaWhy.open("basher")
  ataxiaWhy.hold(reason, ...)
  return true
end
local function gateClose(opened)
  if opened and ataxiaWhy then ataxiaWhy.close("basher") end
end
local function gateHold(reason, ...)
  gateClose(gateOpen(reason, ...))
end
-- A hold return of tryAttack (every one but the cooldown gate): the bash alias (ataxia/003, stage A) writes
-- its no-op body, so a queued `lvbash` runs nothing while we hold. With the flag off it returns at once.
local function bashIdle(reason)
  if ataxiaBasher_bashIdle then ataxiaBasher_bashIdle(reason) end
end
local HARD_AFFS = { "impaled", "transfixation", "webbed", "entangled", "sleep", "stun" }

-- The hold that the gates below would name, or nil: for the cooldown gate on the bash alias path only
-- (2026-12-07 review, CM5). Not the throttle, whose check counts rounds.
local function bashHoldNow()
  if ataxiaTemp.bashFlee then return "a flee is under way" end
  if ataxiaBasher.paused then return "the basher is paused" end
  if ataxiaTemp.fleeReturning then return "walking back to the room we fled" end
  if ataxia_paused() then return "the system is paused" end
  for _, k in ipairs(HARD_AFFS) do if affed(k) then return "afflicted: no action is possible" end end
  if ataxiaBasher_skipRoom then return "this room is skipped" end
  if ataxiaTemp.swarmHold then return "swarm hold: a pull chain is queued" end
  if ataxiaTemp.escapeMode then return "escape mode" end
  if ataxiaTemp.bardComposeHold then return "bard compose hold" end
  if ataxiaTemp.phialHold then return "phial hold" end
  if ataxiaTemp.dissectHold then return "dissect hold" end
  if not found_target then return "no target here" end
  return nil
end

function ataxiaBasher_tryAttack()
  -- Hard gate: cooldown active (0.3s re-queue timer). Not recorded: it closes between every two
  -- rounds, so a record would only say "between rounds". A flag with no timer is stuck, and is.
  if ataxiaBasher_atk then
    if ataxiaBasher_atkTimer == nil then gateHold("the re-queue flag is stuck (no timer to clear it)") end
    -- A hold set inside the 0.3 s window (the basher paused, escape mode ...) left the attack body live in the
    -- game until the next dispatch past this gate: the bash alias writes its no-op body now. Raw: nothing.
    if ataxiaBasher_bashMode and ataxiaBasher_bashMode() == "alias" then
      local hold = bashHoldNow()
      if hold then bashIdle(hold) end
    end
    return false
  end

  -- Hard gate: fleeing, paused, or returning to flee room
  if ataxiaTemp.bashFlee then
    gateHold("a flee is under way")
    bashIdle("a flee is under way")
    return false
  end
  if ataxiaBasher.paused then
    gateHold("the basher is paused")
    bashIdle("the basher is paused")
    return false
  end
  if ataxiaTemp.fleeReturning then
    gateHold("walking back to the room we fled")
    bashIdle("walking back to the room we fled")
    return false
  end

  -- Hard gate: system paused
  if ataxia_paused() then
    gateHold("the system is paused")
    bashIdle("the system is paused")
    return false
  end

  -- Hard gate: movement-blocking afflictions only.
  -- Leg damage and prone are handled server-side by "queue addclearfull freestand stand".
  -- Only block on afflictions that prevent ANY action (impale, web, sleep, stun, entangle).
  if affed("impaled") or affed("transfixation") or affed("webbed")
     or affed("entangled") or affed("sleep") or affed("stun") then
    if gateOn() then
      local hard = "?"
      for _, k in ipairs(HARD_AFFS) do if affed(k) then hard = k; break end end
      gateHold("afflicted: %s (no action is possible)", hard)
    end
    bashIdle("afflicted: no action is possible")
    return false
  end

  -- Hard gate: skip room
  if ataxiaBasher_skipRoom then
    gateHold("this room is skipped")
    bashIdle("this room is skipped")
    return false
  end

  -- Hard gate: swarm-tactics hold. A pull chain ("<attack>;<backdir>") is queued
  -- server-side; another attack's `queue addclearfull` would wipe it before balance.
  -- Set/cleared by mnemosyne/009 (arrival, timeout, and a self-clearing backstop).
  if ataxiaTemp.swarmHold then
    gateHold("swarm hold: a pull chain is queued")
    bashIdle("swarm hold: a pull chain is queued")
    return false
  end

  -- The other holds were missing here (v4.7.243). `attack()` returns immediately for them, but
  -- reaching it still runs the pre-attack work and burns the 0.3s re-queue cooldown for nothing
  -- -- and that cooldown is exactly what makes the next real dispatch late.
  if ataxiaTemp.escapeMode or ataxiaTemp.bardComposeHold or ataxiaTemp.phialHold or ataxiaTemp.dissectHold then
    gateHold("%s", (ataxiaTemp.escapeMode and "escape mode: leaving the room outranks the attack")
      or (ataxiaTemp.bardComposeHold and "bard compose hold: a compose is in flight")
      or (ataxiaTemp.phialHold and "phial hold: the tree and the shield are queued")
      or "dissect hold: an extispicy dissect is queued")
    bashIdle((ataxiaTemp.escapeMode and "escape mode") or (ataxiaTemp.bardComposeHold and "bard compose hold")
      or (ataxiaTemp.phialHold and "phial hold") or "dissect hold")
    return false
  end

  -- Hard gate: no target — advance to next room if in auto mode
  if not found_target then
    -- THE CLEAR ROOM'S CARDS AND TALISMANS (basher/019, 2026-12-07): a joker, Telar, the black diamond. A try
    -- sends once and holds the walk on to the next room until it ends (its answer, our balance falling, or
    -- its bound); the diamond's elemental then holds it until the basher takes it as its target.
    if ataxiaBasher_clearRoomHold then
      local okC, held = pcall(ataxiaBasher_clearRoomHold)
      if not okC then
        if ataxiaTemp.clearRoomErr ~= tostring(held) then
          ataxiaTemp.clearRoomErr = tostring(held)
          ataxiaEcho("The clear-room card check failed: " .. tostring(held))
        end
      elseif held and not ataxiaBasher.manual then
        gateHold("a clear room: %s", tostring(held))
        bashIdle("a clear room: " .. tostring(held))
        return false
      end
    end
    local opened = gateOpen(ataxiaBasher.manual and "no target here (manual mode: staying)"
      or "no target here: on to the next room")
    bashIdle("no target here")
    if not ataxiaBasher.manual then
      if mmp.paused then
        ataxiaBasher_roomBashed()
        mmp.pause("off")
        send(" ")
      else
        ataxiaBasher_nextRoom()
      end
    end
    gateClose(opened)
    -- THE ROOM IS CLEAR (2026-12-04): the Convocation brazier with the explorer off (mnemosyne/008
    -- M.onBrazierRoomClear, which says nothing without the boon, with the explorer on or outside the
    -- tower). After the gate's frame closes, so its send is not read as this hold's. Below every hold.
    -- An error is said once per message: it runs on every prompt.
    if ataxiaBasher.manual and ataxia.mnemosyne and ataxia.mnemosyne.onBrazierRoomClear then
      local okB, errB = pcall(ataxia.mnemosyne.onBrazierRoomClear)
      if not okB and ataxiaTemp.brazierRoomClearErr ~= tostring(errB) then
        ataxiaTemp.brazierRoomClearErr = tostring(errB)
        ataxiaEcho("Convocation: the room-clear check failed: " .. tostring(errB))
      end
    end
    return false
  end

  -- Safety throttle
  if not ataxiaBasher_throttleCheck() then
    gateHold("the safety throttle: too many attack rounds in 1 s")
    bashIdle("the safety throttle")
    return false
  end

  -- All gates passed: fire the attack
  -- Magi needs pre-attack stormhammer/GUI setup. Call ONLY the prep here, not the full
  -- magiBashing: the send path (assembleAttack) calls magiBashing again, and magiBattlerage
  -- now arms its cooldowns on fire -- a full pre-call would arm them and the real call would
  -- then send no battlerage.
  if gmcp.Char.Status.class == "Magi" then
    ataxiaBasher_magiStormPrep()
  end

  ataxiaBasher_attack()

  -- Re-queue cooldown: limits how often we refresh the server-side queue entry.
  -- Server-side freestand is the real balance gate.
  ataxiaBasher_atk = true
  if ataxiaBasher_atkTimer then killTimer(ataxiaBasher_atkTimer) end
  ataxiaBasher_atkTimer = tempTimer(ANTI_SPAM_DELAY, function()
    ataxiaBasher_atk = false
    ataxiaBasher_atkTimer = nil
  end)

  return true
end

-- ============================================================================
-- RE-QUEUE NOW: the state the queued round was built from has just changed (v4.7.352).
-- ============================================================================
-- User: "Seems like we are behind one attack on the transcendance, maybe a clearqueue is needed
-- when we are at full." Their log: a deathblow, "You have achieved transcendence", then ANOTHER
-- plain deathblow, and only the round after that the shatter.
--
-- The round is rebuilt on prompt and vitals events, rate-limited by ANTI_SPAM_DELAY -- so a line
-- that changes what the round SHOULD be can land just after the last rebuild, and if no further
-- event arrives before balance returns, the stale entry fires. A `cq` alone would leave nothing
-- queued until the next event; re-queuing with `queue addclearfull` both clears the stale entry and
-- replaces it, which is what the user was asking for.
--
-- Clearing the anti-spam flag for this one call is not spam: it is the one re-queue that is not
-- redundant. Every other gate still applies -- tryAttack checks the holds, escape mode, afflictions
-- and the throttle exactly as it always does. No target means nothing to re-queue, and returning
-- before tryAttack keeps its no-target branch (which moves on to the next room) where it was.
function ataxiaBasher_requeueNow(why)
  if not (ataxiaBasher and ataxiaBasher.enabled) then return false end
  if not found_target then return false end
  if ataxiaBasher_atkTimer then pcall(killTimer, ataxiaBasher_atkTimer); ataxiaBasher_atkTimer = nil end
  ataxiaBasher_atk = false
  return ataxiaBasher_tryAttack()
end

-- ============================================================================
-- GMCP-triggered dispatch: attempt attack on any vitals change (not just prompts).
-- Complements the prompt-based dispatch in ataxiaBasher_patterns().
-- The anti-spam timer prevents excessive firing.
-- ============================================================================
function ataxiaBasher_gmcpDispatch()
  if not ataxiaBasher.enabled then return end
  -- Before the pause/flee gates: the line triggers must be on whenever the basher is (v4.7.425).
  if ataxiaBasher_syncLineTriggers then ataxiaBasher_syncLineTriggers() end
  if ataxiaTemp.bashFlee or ataxiaBasher.paused or ataxiaTemp.fleeReturning then return end
  ataxiaBasher_tryAttack()
end

if ataxiaBasher_gmcpDispatchHandler then
  killAnonymousEventHandler(ataxiaBasher_gmcpDispatchHandler)
end
ataxiaBasher_gmcpDispatchHandler = registerAnonymousEventHandler("gmcp.Char.Vitals", "ataxiaBasher_gmcpDispatch")

-- ============================================================================
-- Main patterns loop (thin wrapper around tryAttack)
-- ============================================================================
function ataxiaBasher_patterns()
  if not ataxiaBasher.enabled then return end
  if ataxiaTemp.bashFlee then return end
  if ataxiaBasher.paused then return end
  if ataxiaTemp.fleeReturning then return end

  if not ataxiaBasher.paused and (mmp.speedWalkCounter < 1 or mmp.paused == true) and not autoHarvesting and not autoExtracting then
    if not ataxiaBasher_skipRoom then
      ataxiaBasher_tryAttack()
    elseif not ataxiaBasher.manual then
      if mmp.paused then
        ataxiaBasher_roomBashed()
        mmp.pause("off")
        send(" ")
      else
        ataxiaBasher_nextRoom()
      end
    end
  elseif autoHarvesting then
    ataxiaHarvester_check()
  elseif autoExtracting then
    ataxiaExtractor_check()
  elseif not ataxiaBasher.manual and (mmp.speedWalkCounter < 1 or mmp.paused == true) then
    if mmp.paused then
      ataxiaBasher_roomBashed()
      mmp.pause("off")
      send(" ")
    else
      ataxiaBasher_nextRoom()
    end
  end

  -- Single stormhammer refresh per prompt cycle (dirty-flag gated)
  if ataxiaBasher_stormhammerDirty then
    ataxiaBasher_stormhammer()
  end
end

function ataxiaBasher_nextRoom()
  local nextRoom, dist = 0, 9999
  
  if not autoExtracting and not autoHarvesting then
    ataxiaBasher_roomBashed()     
  else
    ataxiaHarvester_harvested()
  end
  if ataxiaBasher.manual then return end
  if #ataxiaBasher_path > 0 then
    if not ataxiaTemp.mapperPath then
      expandAlias("goto "..ataxiaBasher_path[1], false)
    else
      for _, v in ipairs(ataxiaBasher_path) do
        getPath(gCurrentRoom, v)
        if table.size(speedWalkDir) == 1 then
          nextRoom = v
          break
        elseif table.size(speedWalkDir) < dist then
          dist = table.size(speedWalkDir)
          nextRoom = v
        end
      end
      expandAlias("goto "..nextRoom,false)
    end
    ataxiaBasher_startStuckTimer()
  else
    -- THE DEATH'S CALL (basher/019, 2026-12-07, off at install: `bash cards deathscall on`): at the end of the
    -- path, BLOW BUGLE once (2 h), then run the path again. "hold" waits in this room for the blow's try.
    local dc = nil
    if ataxiaBasher_deathsCallAtPathEnd then
      local okD, res = pcall(ataxiaBasher_deathsCallAtPathEnd)
      if okD then dc = res end
    end
    if dc == "hold" then return end
    if dc == "rerun" and ataxiaBasher_generatePath() ~= false and #ataxiaBasher_path > 0 then
      return ataxiaBasher_nextRoom()
    end
    ataxiaBasher_areaoff()
  end
end

function ataxiaBasher_manual()
	mmp.pause("off")
	if not ataxiaBasher.enabled then
		ataxiaEcho("Bashing module engaged. Manual movement required.")
		ataxiaBasher.enabled = true
		ataxiaBasher.paused = false
		ataxiaBasher.manual = true
		ataxiaBasher.areabash = false
		raiseEvent("basher enabled")
	else
		ataxiaBasher.enabled = false
		ataxiaBasher.paused = false
		ataxiaBasher.manual = false
		ataxiaBasher.areabash = false
		ataxiaTemp.fleeOriginRoom = nil
		ataxiaTemp.fleeReturning = nil
		if ataxiaTemp.fleeReturnTimer then killTimer(ataxiaTemp.fleeReturnTimer); ataxiaTemp.fleeReturnTimer = nil end
		ataxiaEcho("Bashing systems disengaged.")
		raiseEvent("basher disabled")
	end
end

function ataxiaBasher_areabash()
	mmp.pause("off")
	local curArea = gmcp.Room.Info.area
	if not ataxiaBasher.targetList then
		ataxiaEcho("Bashing systems not yet loaded. Run 'levi setup' or 'abinstall' first.")
		return
	end
	if ataxiaBasher.targetList[curArea] then
		ataxiaEcho("Complete control sacrificed. Walking to start of slaughter path.")
		ataxiaBasher.enabled = true
		ataxiaBasher.paused = false
		ataxiaBasher.manual = false
		ataxiaBasher.areabash = true
		if ataxiaBasher_generatePath() == false then
			ataxiaBasher_areaoff()
			return
		end
		-- TELAR (basher/019, 2026-12-07, off at install: `bash cards telar on`): the start of an area hunt is the
		-- arrival in a hunting area; the first clear room draws it once for this area and session.
		if ataxiaBasher_telarArm then pcall(ataxiaBasher_telarArm) end
		raiseEvent("basher enabled")
	else
		-- This was a silent return (v4.7.568): F1 in a new area did nothing and gave no reason.
		ataxiaEcho("No target list for <white>"..tostring(curArea).."<NavajoWhite> yet, so there is nothing to hunt. Press <green>F3<NavajoWhite> and walk: each denizen you meet joins the list. Then press <green>F3<NavajoWhite> and <green>F1<NavajoWhite>.")
	end
end

function ataxiaBasher_areaoff()
	mmp.pause("off")
	-- A Death's Call rerun or a clear-room try must not outlive the hunt (basher/019; review of 2026-12-07, LOW).
	ataxiaTemp.deathsCallRerun, ataxiaTemp.cardIdle = nil, nil
	ataxiaBasher.enabled = false
	ataxiaBasher.paused = false
	ataxiaBasher.manual = false
	ataxiaBasher.areabash = false
	ataxiaTemp.fleeOriginRoom = nil
	ataxiaTemp.fleeReturning = nil
	if ataxiaTemp.fleeReturnTimer then killTimer(ataxiaTemp.fleeReturnTimer); ataxiaTemp.fleeReturnTimer = nil end
	ataxiaEcho("Bashing systems disengaged.")
	raiseEvent("basher disabled")
end