--[[mudlet
type: script
name: search_targets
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
eventHandlers:
- targets updated
]]--

-- unnamed > For Levi > Levi_062424 > leviticus > LeviAtaxia > Ataxia-DownloadThis > Basher > Bashing > genRunning > search_targets

-- Track which room we've already drawn ldeck cards for
ataxiaBasher.ldeckDrawnRoom = nil

-- Data-driven ldeck rules: { mob = "mob name", count = N, cards = {"maran", "matic", ...} }
-- Add entries for any area/mob combination where pre-combat draws are needed.
if not ataxiaBasher.ldeckRules then
  ataxiaBasher.ldeckRules = {
    { mob = "an elite mhun keeper", count = 3, cards = {"maran", "matic"} },
    { mob = "a mhun knight",        count = 3, cards = {"maran"} },
    { mob = "a mhun knight",        count = 4, cards = {"maran", "matic"} },
  }
end

-- Guard: gmcp.Room / gmcp.Room.Info can be nil during transitions (login, boon
-- screen, GO!/wade, between-room hops in Mnemosyne). The prompt trigger calls
-- search_targets() every prompt, so an unguarded index spams the error console.
local function hasRoomInfo()
  return gmcp and gmcp.Room and gmcp.Room.Info ~= nil
end

-- Helper to count specific mob types in current room
function ataxiaBasher_countMobsInRoom(mobName)
  if not ataxia.denizensHere then return 0 end
  local count = 0
  for id, mob in pairs(ataxia.denizensHere) do
    if mob:lower() == mobName:lower() then
      count = count + 1
    end
  end
  return count
end

-- The ldm key of a rule's card, and why it is not drawn now (nil: it may be drawn). The rules are a
-- default of every install (above), so they meet players without the card or without a deck (review of
-- 2026-12-07, R1): no deck manager or no key = unknown charges, which never authorise a draw (basher/010
-- `charges`); 0 charges in ldm = skipped (ldm.initDeck seeds an unseen card at its max, so this alone does
-- not catch "no deck": the give-up below does); a card given up this session = skipped.
local function areaCardKey(card)
  local key = ldm and ldm.matchFullName and ldm.matchFullName(card)
  if not key then return nil, "the deck manager does not know it (unknown charges never authorise a draw)" end
  local gave = ataxiaTemp and ataxiaTemp.preCombatGiveUp
  if gave and gave[key] then return key, "given up for this session: no answer to its draw" end
  local n = tonumber(ldm.getCharges and ldm.getCharges(key)) or 0
  if n <= 0 then return key, "0 charges in the deck manager" end
  return key, nil
end

local function areaWhySkip(card, reason)
  local W = ataxiaWhy
  if W and W.skip then W.skip("area card", "%s: %s", tostring(card), tostring(reason)) end
end

-- Draw ldeck cards before combat for dangerous multi-target rooms
function ataxiaBasher_preCombatLdeck()
  if not hasRoomInfo() then return false end
  local roomId = gmcp.Room.Info.num

  -- Skip if we already drew for this room
  if ataxiaBasher.ldeckDrawnRoom == roomId then
    return false
  end

  -- Evaluate all rules and collect which cards to draw
  if not ataxiaBasher.ldeckRules then return false end
  local cardsToDraw = {}
  for _, rule in ipairs(ataxiaBasher.ldeckRules) do
    local mobCount = ataxiaBasher_countMobsInRoom(rule.mob)
    if mobCount >= rule.count then
      for _, card in ipairs(rule.cards) do
        cardsToDraw[card] = true
      end
    end
  end

  -- THE DRAWS RIDE THE ROUND (2026-12-07). They were sent here as `queue add free ldeck draw <card>`:
  -- a free entry waits for balance and equilibrium, and the basher's next round sends
  -- `queue addclearfull ...`, which clears every queue, so the draws were deleted before they ran
  -- (.claude/AGENTS.md, "Anything queued that is NOT an attack must hold the dispatcher"). Now the
  -- picks wait on ataxiaTemp and ataxiaBasher_preCombatCardPick (below) gives the assembled round
  -- (basher/001) one card at a time, as a rider round of its own. Sorted: pairs() has no order.
  local list = {}
  for card, _ in pairs(cardsToDraw) do
    local _, no = areaCardKey(card)
    if no then areaWhySkip(card, no) else list[#list + 1] = card end
  end
  table.sort(list)

  if #list > 0 then
    ataxiaBasher.ldeckDrawnRoom = roomId
    ataxiaTemp = ataxiaTemp or {}
    ataxiaTemp.preCombatCards = { room = roomId, cards = list, i = 1, since = (getEpoch and getEpoch()) or 0 }
    return true
  end

  return false
end

-- Our balance: true, false, or nil when unknown (the shape of basher/002 deepfreezeEqUp).
local function areaBalUp()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  if v and v.bal ~= nil then return tostring(v.bal) == "1" end
  local av = ataxia and ataxia.vitals
  if av and av.bal ~= nil then return av.bal == true end
  return nil
end

-- The card of the area rules that the round should draw now, as its command, or nil. Each card is
-- replayed (the same command on every rebuild) until one of these ends its hold:
--   * the game answers it: the draw line or the charge line (legenddeck_cards/006, /001) or the refusal
--     (/008) all stamp ataxiaTemp.mnemLdeckAt[<key>] (basher/010 Confirm and Rejected);
--   * our balance falls after we saw it up during the hold: the draw ran (a card draw costs balance,
--     2.6 s ANOTHER PLAYER) and its line is one we do not know (the Maran and Matic draw lines are not
--     captured). Without this the replay sent a second draw when balance came back (review R4);
--   * PRECOMBAT_HOLD s pass. Then the rest of this room's list is dropped (the round has waited once
--     here), and when our balance was up at the end, nothing ran: the card is given up for the session
--     (ataxiaTemp.preCombatGiveUp[<key>]), said once. That is the player without the card or without a
--     deck (review R1: 28 draw rounds and 8.4 s with no swing in a keeper room).
-- A new room drops the list. The key is the ldm.db key ("maran" -> "Maran"). basher/001 asks this after
-- the class cure, so an owed cure never waits behind a card and the hold starts only when the card goes.
local PRECOMBAT_HOLD = 4
function ataxiaBasher_preCombatCardPick()
  local p = ataxiaTemp and ataxiaTemp.preCombatCards
  if not p then return nil end
  local room = hasRoomInfo() and gmcp.Room.Info.num or nil
  if room ~= p.room then
    ataxiaTemp.preCombatCards = nil
    return nil
  end
  local nowT = (getEpoch and getEpoch()) or 0
  local bal = areaBalUp()
  while p.cards[p.i] do
    local card = p.cards[p.i]
    local key, no = areaCardKey(card)
    local answered = key and tonumber((ataxiaTemp.mnemLdeckAt or {})[key])
    if answered and answered >= (p.at or p.since or 0) then
      -- Answered since the rule chose it (a draw by hand counts too).
      p.i, p.at, p.balSeenUp = p.i + 1, nil, nil
    elseif p.at and p.balSeenUp and bal == false then
      areaWhySkip(card, "our balance fell after the draw: it ran, its line is not one we know")
      p.i, p.at, p.balSeenUp = p.i + 1, nil, nil
    elseif p.at and (nowT - p.at) >= PRECOMBAT_HOLD then
      if bal == true and key then
        ataxiaTemp.preCombatGiveUp = ataxiaTemp.preCombatGiveUp or {}
        ataxiaTemp.preCombatGiveUp[key] = true
        local text = "AREA CARD -- " .. key .. ": no answer in " .. PRECOMBAT_HOLD
          .. " s with our balance up; not drawn again this session."
        if leviEcho then leviEcho("bash", text) elseif ataxiaEcho then ataxiaEcho(text) end
        areaWhySkip(card, "no answer in " .. PRECOMBAT_HOLD .. " s with our balance up: given up for this session")
      else
        areaWhySkip(card, "no answer in " .. PRECOMBAT_HOLD .. " s, our balance not up: tried again in the next room")
      end
      ataxiaTemp.preCombatCards = nil
      return nil
    elseif not p.at and no then
      areaWhySkip(card, no)
      p.i = p.i + 1
    else
      if bal == true then p.balSeenUp = true end
      p.at = p.at or nowT
      return "ldeck draw " .. card
    end
  end
  ataxiaTemp.preCombatCards = nil
  return nil
end

-- Set the SERVER-side target for a denizen. Verified live (2026-07-24): the text command
-- alone left gmcp.IRE.Target.Info silent (no hpperc on the prompt or the HUD Mob bar even
-- mid-fight), so pair it with the GMCP protocol set — IRE.Target.Set is the documented
-- trigger for the server to send and keep updating IRE.Target.Info (id/short_desc/hpperc).
function ataxiaBasher_setServerTarget(id)
  send("settarget "..id, false)
  if sendGMCP then sendGMCP('IRE.Target.Set "'..tostring(id)..'"') end
end

-- The decision log (misc_scripts/034, `why`): one `target` record per CHANGE of target (this branch
-- runs only when the old target is gone), never one per prompt. It names the denizen, its rank on the
-- area's target list, and the denizens here that are not on the list. Read-only; built only while the
-- log is on.
local function targetChosen(mob, id, rank, oldTarget)
  local W = ataxiaWhy
  if not (ataxia_decision and W and W.on and W.on()) then return end
  local ok = pcall(function()
    local list = ataxiaBasher.targetList[ataxiaBasher_areaKey()] or {}
    local onList, others = {}, {}
    for k, v in pairs(list) do
      if k ~= "keyword" and type(v) == "string" then onList[v:lower()] = true end
    end
    for _, m in pairs(ataxia.denizensHere or {}) do
      if type(m) == "string" and m ~= mob and not onList[m:lower()] then others[#others + 1] = m end
    end
    table.sort(others)
    local why = string.format("rank %s on the target list of %s (#%s); the old target %s is gone",
      tostring(rank), tostring(ataxiaBasher_areaKey()), tostring(id), tostring(oldTarget or "none"))
    local opts
    if #others > 0 then
      opts = { skip = {} }
      for i = 1, math.min(#others, 8) do opts.skip[i] = { others[i], "not on the target list" } end
    end
    ataxia_decision("target", mob, why, opts)
  end)
  return ok
end

-- THE SPAWN FIRST (2026-12-11, the maintainer: "We need a better plan to beat nightmares"). Under a spawn-on-kill
-- affix whose spawn has a known name (mnemosyne/017 `spawnName`: Dreambound and Dreamcursed, "a manifested nightmare"),
-- the spawn is attacked before any normal denizen while it is in the room, explorer on or off, even when the old
-- target, a normal denizen, still lives. Why: each normal kill can bring another spawn (Dreambound: 6 of 6 normal kills
-- in the death record 2026-12-11_144044, 0 of 8 nightmare kills), and Haemophiliac adds about 2,400-2,800 bleeding
-- per kill. One nightmare cost us about -100 HP/s net (we won); two nightmares and a kill's bleed about -1,000 HP/s (we
-- lose in about 12 s). Deaths 1 and 3 of that ripple began with a normal kill that made a second nightmare. This is
-- target ORDER only: no killing blow is held back (a Cleave splash kills at random). A shield swap in progress
-- (ataxiaBasher_shieldedTarget, ataxiaTemp.retarget) is left alone: its timer brings the spawn back.
-- Returns true when it set the target.
local function spawnFirst()
  local MN = ataxia and ataxia.mnemosyne
  if not (MN and MN.spawnHere) then return false end
  local id, name, affix = MN.spawnHere()
  if not id then return false end
  if ataxiaTemp and ataxiaTemp.retarget ~= nil then return false end
  local curName
  for i, mob in pairs(ataxia.denizensHere or {}) do
    if tonumber(i) == tonumber(target) then curName = mob end
  end
  -- Already on a spawn: it stays the target, and this prompt has found it (review of v4.7.662: returning false fell
  -- through to the area-list guard, which returns with found_target false when the tower has no list yet).
  if curName and MN.spawnAffixOf and MN.spawnAffixOf(curName) then
    found_target = true
    return true
  end
  local oldTarget, oldName = target, curName
  target = tonumber(id) or id
  secondTarget = name
  found_target = true
  local why = string.format("%s: a kill here can make another %s, so the spawn goes before normal denizens%s",
    tostring(affix), tostring(name):gsub("^an? ", ""), oldName and (" (" .. tostring(oldName) .. " #" .. tostring(oldTarget) .. " waits)") or "")
  if ataxia_decision then pcall(ataxia_decision, "target", name, why) end
  local text = "SPAWN FIRST -- " .. tostring(name) .. " (#" .. tostring(target) .. "): " .. why .. "."
  if leviEcho then leviEcho("bash", text) elseif ataxiaEcho then ataxiaEcho(text) end
  ataxiaBasher_setServerTarget(target)
  raiseEvent("changed target")
  if mmp and mmp.speedWalkCounter and mmp.speedWalkCounter > 0 and not mmp.paused then mmp.pause("on") end
  return true
end

function search_targets()
	if (not ataxiaBasher.enabled) or need_roomCheck then return false end
  if autoHarvesting or autoExtracting then return false end
	found_target = false
	if ataxiaBasher_skipRoom then return false end
	if not hasRoomInfo() then return false end
	if spawnFirst() then return end
	if not ataxiaBasher.targetList[ataxiaBasher_areaKey()] then return false end

  for i,v in pairs(ataxia.denizensHere) do
		-- tonumber on both sides (review of v4.7.662): a target set as a numeric string ("681400") matched nothing here.
		if tonumber(i) ~= nil and tonumber(i) == tonumber(target) then
			found_target = true
			return

		end
  end

	if not found_target then
		local oldTarget = target -- for the decision log only
		-- THE BLACK DIAMOND'S ELEMENTAL (basher/019, 2026-12-07): the denizen that came after our CRACK DIAMOND
		-- is a target though no list names it (its name is random and not captured).
		local preyId, preyName = nil, nil
		if ataxiaBasher_diamondPreyTarget then preyId, preyName = ataxiaBasher_diamondPreyTarget() end
		if preyId then
			targetChosen(preyName, preyId, "the diamond's elemental", oldTarget)
			target = tonumber(preyId) or preyId
			secondTarget = preyName
			found_target = true
			ataxiaBasher_setServerTarget(target)
			raiseEvent("changed target")
			if mmp.speedWalkCounter > 0 and not mmp.paused then mmp.pause("on") end
			return
		end
		for num,npc in pairs(ataxiaBasher.targetList[ataxiaBasher_areaKey()]) do
			if num ~= "keyword" then
				for id,mob in pairs(ataxia.denizensHere) do
					if mob:lower() == npc:lower() and not ataxiaBasher_isOwnDenizen(mob) then
						targetChosen(mob, id, num, oldTarget)
						target=tonumber(id)
						secondTarget = mob
						found_target = true
						ataxiaBasher_setServerTarget(target)
						if ataxiaBasher.manual then
							ataxiaEcho("Now targeting: "..target)
              if ataxia_partyCallAllowed(target) then send("pt Target: " ..target) end
						end
						raiseEvent("changed target")
						--if speedWalkCounter > 0 and not mmp.paused then mmp.pause("on") end
						if mmp.speedWalkCounter > 0 and not mmp.paused then mmp.pause("on") end
            ataxiaBasher_preCombatLdeck()
            return
					end
				end
			end
		end
	end
end

-- Configurable shield retarget timers per mob (seconds).
-- When a mob shields, the basher swaps to another target for this duration, then swaps back.
-- Default is ataxiaBasher.shieldTimerDefault (3.1s) if the mob isn't listed.
if not ataxiaBasher.shieldTimers then
  ataxiaBasher.shieldTimers = {
    ["a mhun knight"] = 4.7,
  }
end
ataxiaBasher.shieldTimerDefault = ataxiaBasher.shieldTimerDefault or 3.1

-- Cache flag: set to true when room contents change, cleared after recompute
ataxiaBasher_stormhammerDirty = true

function ataxiaBasher_stormhammer(forceRefresh)
  if not forceRefresh and not ataxiaBasher_stormhammerDirty then return end
  stormhammerTargets = {}
  if not hasRoomInfo() then return end
  if not ataxiaBasher.targetList[ataxiaBasher_areaKey()] then return end
  for k,v in pairs(ataxia.denizensHere) do
    if (table.contains(ataxiaBasher.targetList[ataxiaBasher_areaKey()], v)) then
      table.insert(stormhammerTargets, tostring(k))
    end
  end
  ataxiaBasher_stormhammerDirty = false
end

-- Call this on room change or denizen list update to invalidate the cache
function ataxiaBasher_invalidateStormhammer()
  ataxiaBasher_stormhammerDirty = true
end

function ataxiaBasher_retargetShielded()

  target = ataxiaTemp.retarget
  secondTarget = ataxiaTemp.retargetsecond
  ataxiaTemp.retarget = nil
  ataxiaTemp.retargetsecond = nil
  raiseEvent("changed target")
  bashConsoleEcho("target", "Retargeting previous target")
  if ataxiaTemp.mobshieldtimer then killTimer(ataxiaTemp.mobshieldtimer); ataxiaTemp.mobshieldtimer = nil end
  if ataxiaBasher.manual then
    ataxiaEcho("Unshielded, changing back to: "..target)
  end
  ataxiaBasher_setServerTarget(target)
end

function ataxiaBasher_shieldedTarget()

  found_target = false
  if not hasRoomInfo() then return end
  for num, npc in pairs(ataxiaBasher.targetList[ataxiaBasher_areaKey()]) do
    if num ~= "keyword" and not found_target then
      for id, mob in pairs(ataxia.denizensHere) do
        if mob:lower() == npc:lower() and not ataxiaBasher_isOwnDenizen(mob) then
          if target ~= tonumber(id) then
            ataxiaTemp.retarget = target
            ataxiaTemp.retargetsecond = secondTarget
            target = tonumber(id)
            secondTarget = mob
            found_target = true
            ataxiaBasher_setServerTarget(target)
						if ataxiaBasher.manual then
							ataxiaEcho("Shielded, changing to: "..target)
						end
						raiseEvent("changed target")
            if ataxiaTemp.mobshieldtimer then killTimer(ataxiaTemp.mobshieldtimer); ataxiaTemp.mobshieldtimer = nil end
            local shieldDuration = (ataxiaBasher.shieldTimers and ataxiaBasher.shieldTimers[ataxiaTemp.retargetsecond])
              or ataxiaBasher.shieldTimerDefault or 3.1
            ataxiaTemp.mobshieldtimer = tempTimer(shieldDuration, [[ ataxiaBasher_retargetShielded() ]])
            return
          end
        end
      end
    end
  end
end

function ataxiaBasher_validTargets()
  ataxiaBasher_stormhammer()
  return #stormhammerTargets
end
