--[[mudlet
type: script
name: ataxia_Players_Update
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- Gmcp Related
- Update Stuff
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
eventHandlers:
- gmcp.Room.Players
- gmcp.Room.AddPlayer
- gmcp.Room.RemovePlayer
]]--

function ataxia_Players_Update(event)
	--Create the table if it's not already there.
	ataxia.playersHere = ataxia.playersHere or {}
	ataxiaBasher.ignore = ataxiaBasher.ignore or {}
	--For QL/Entering a room.
	if event == "gmcp.Room.Players" then
		--Reset the table, then parse the gmcp one to add people that aren't you.
		ataxia.playersHere = {}
		local me = gmcp.Char.Status.name:title()
		for _, tab in pairs(gmcp.Room.Players) do
			if tab.name ~= me then
				table.insert(ataxia.playersHere, tab.name)
				if type(target) == "string" and isTargeted(tab.name) then
					disableTimer("TargetOutOfRoom")
					targetIshere = true
				end
			end
		end
		if type(target) == "string" and not table.contains(ataxia.playersHere, target) then
			enableTimer("TargetOutOfRoom")
			targetIshere = false
		end

		if ataxiaTemp.autoFollow then
			if not table.contains(ataxia.playersHere, ataxiaTemp.autoFollow) then
				ataxiaTemp.following = false
				ataxia_autoFollowLost()
			elseif table.contains(ataxia.playersHere, ataxiaTemp.autoFollow) and not ataxiaTemp.following then
				send("follow "..ataxiaTemp.autoFollow)
			end
		end


	--For when someone enters your room.
	elseif event == "gmcp.Room.AddPlayer" then
		local person = gmcp.Room.AddPlayer
		--If the person isn't already in the list, then add them.
		if not table.contains(ataxia.playersHere, person.name) then
			table.insert(ataxia.playersHere, person.name)
			if not table.contains(ataxiaBasher.ignore, person.name) and ataxiaBasher.enabled then
				ataxiaEcho("Someone is here! --- "..person.name)
				ataxiaBasher_alert("Normal")
			end
		end
		if type(target) == "string" and isTargeted(person.name) then
			disableTimer("TargetOutOfRoom")
			targetIshere = true
		end
	--For when someone leaves your room.
	else
		local person = gmcp.Room.RemovePlayer
		-- Only a name we hold (v4.7.430). table.index_of returns nil for anyone else, and
		-- table.remove(t, nil) removes the LAST name: often our target, whom the Magi stormhammer
		-- (mage/005) and every "is the target here" check then believed gone.
		local idx = table.index_of(ataxia.playersHere, person)
		if idx then table.remove(ataxia.playersHere, idx) end

		if type(target) == "string" and isTargeted(person) then
			enableTimer("TargetOutOfRoom")
			targetIshere = false
		end

	end

	--Update the gui with new information.
	ataxia_Update_Players()
end

-- THE LOST AUTO-FOLLOW: DIAGNOSE, then walk back to the leader. The DIAGNOSE spends equilibrium and the
-- walkto's ADDCLEAR empties the freestand queue, where a last stand's `touch shield` waits: both ask the
-- basher's queue rule first (ataxiaBasher_queueOwnedWhy, 2026-12-03). A held check came back only with
-- the next gmcp.Room.Players, which a quiet room never sends, so a hold arms ONE retry timer (its id on
-- ataxiaTemp; killed and armed again, never stacked) that asks again while the auto-follow is set, we
-- do not follow, and the leader is still not here. One echo for each hold, not one for each retry.
-- Returns what it did and why.
ataxia_AUTO_FOLLOW_RETRY = 3 -- seconds between two checks of a held walk back

local function autoFollowStopRetry()
	local id = ataxiaTemp and ataxiaTemp.autoFollowRetryT
	if id then
		ataxiaTemp.autoFollowRetryT = nil
		if killTimer then pcall(killTimer, id) end
	end
end

ataxia_AUTO_FOLLOW_TRIES = 20 -- retries of one hold (60 s); the next gmcp.Room.Players starts it again

-- `fromRetry` is true only for the retry timer; a call from the Players event starts the count again.
function ataxia_autoFollowLost(fromRetry)
	ataxiaTemp = ataxiaTemp or {}
	local T = ataxiaTemp
	local leader = T.autoFollow
	if not fromRetry then T.autoFollowTries = 0 end
	local function over(why)
		autoFollowStopRetry()
		T.autoFollowHeldSaid = nil
		T.autoFollowTries = nil
		return "over", why
	end
	if not leader then return over("no auto-follow is set") end
	if T.following then return over("we follow " .. tostring(leader)) end
	if type(ataxia.playersHere) == "table" and table.contains(ataxia.playersHere, leader) then
		return over(tostring(leader) .. " is here")
	end
	local held = ataxiaBasher_queueOwnedWhy and ataxiaBasher_queueOwnedWhy()
	if held then
		if not T.autoFollowHeldSaid then
			T.autoFollowHeldSaid = true
			ataxiaEcho("We've been lost! No DIAGNOSE and no walkto yet: " .. held .. ". Asking again every "
				.. ataxia_AUTO_FOLLOW_RETRY .. " s.")
		end
		autoFollowStopRetry()
		T.autoFollowTries = (tonumber(T.autoFollowTries) or 0) + 1
		if fromRetry and T.autoFollowTries > ataxia_AUTO_FOLLOW_TRIES then
			T.autoFollowHeldSaid = nil
			T.autoFollowTries = nil
			ataxiaEcho("Auto-follow gave up asking after " .. (ataxia_AUTO_FOLLOW_TRIES * ataxia_AUTO_FOLLOW_RETRY)
				.. " s: still held (" .. held .. "). The next player list of the room asks again.")
			return "gave up", held
		end
		T.autoFollowRetryT = tempTimer(ataxia_AUTO_FOLLOW_RETRY, function()
			ataxiaTemp.autoFollowRetryT = nil -- this timer has fired
			ataxia_autoFollowLost(true)
		end)
		return "held", held
	end
	autoFollowStopRetry()
	T.autoFollowHeldSaid = nil
	T.autoFollowTries = nil
	ataxiaEcho("We've been lost! Checking diag then going back!")
	sendAll("diagnose", "queue addclear freestand walkto " .. leader)
	return "sent", "nothing owns the queue"
end

function ataxia_Update_Players()

  if (ataxia.usegui or ataxia.usegui == nil) and ataxiagui.playersConsole then
    ataxiagui.playersConsole:clear()
    ataxiagui.playersConsole:setFontSize(8)
    ataxiagui.playersConsole:setWrap(25)
  elseif zgui then
    clearUserWindow("roomPlayersDisplay")
  end
  
	if #ataxia.playersHere > 0 then
    if zgui then
		  cecho("roomPlayersDisplay","<orange>"..#ataxia.playersHere.." <NavajoWhite>"..(#ataxia.playersHere == 1 and "other" or "others").." here:")
		  cecho("roomPlayersDisplay","\n<green> "..table.concat(ataxia.playersHere, ", ")..".")    
    elseif ataxiagui.playersConsole then
		  ataxiagui.playersConsole:cecho("<orange>"..#ataxia.playersHere.." <NavajoWhite>"..(#ataxia.playersHere == 1 and "other" or "others").." here:")
		  ataxiagui.playersConsole:cecho("\n<green> "..table.concat(ataxia.playersHere, ", ")..".")
    end
	else
    if zgui then
      cecho("roomPlayersDisplay","\n\n <NavajoWhite>No one but you is standing here... \n\n\n    ...We think...")
    elseif ataxiagui.playersConsole then
		  ataxiagui.playersConsole:cecho("\n\n <NavajoWhite>No one but you is standing here... \n\n\n    ...We think...")
    end
	end
end