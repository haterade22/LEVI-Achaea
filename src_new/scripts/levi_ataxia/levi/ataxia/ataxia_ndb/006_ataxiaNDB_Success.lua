--[[mudlet
type: script
name: ataxiaNDB_Success
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- Ataxia NDB
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
eventHandlers:
- sysDownloadDone
]]--

function ataxiaNDB_Success(_, filepath)
	--Do not mess with if it's not ataxiaNDB information.
	if not filepath:find("ataxiaNDB", 1, true) then return end

	if filepath:find("Online",1,true) then
		ataxiaNDB_SortOnline(filepath)
		return
	end

	local f, err = io.open(filepath)
	if not f then return end
	local s = f:read("*l")
	io.close(f)
	if not s then os.remove(filepath); return end

	-- didn't get JSON data?
	if s:find("Internal error", 1, true) or s:find("DOCTYPE html PUBLIC", 1, true) then
		cecho("\n<red>Data Acquisition Failed!")
		return
	end

	local ok, t = pcall(yajl.to_value, s)
	if not ok or not t then
		cecho("\n<red>Failed to parse player data!")
		os.remove(filepath)
		return
	end

	local cities = {"Ashtan", "Cyrene", "Eleusis", "Hashan", "Mhaldor", "Targossas", "Rogues"}
	local name = t.name
	if not name then os.remove(filepath); return end
	local title = t.fullname or name
	local house = t.house and t.house:title() or "Unknown"
	local xp_rank = tonumber(t.xp_rank) or 0
	local city = t.city and t.city:title() or "Unknown"
	local old = ataxiaNDB.players[name]
	-- One spelling for HONOURS and the API (003 ataxiaNDB_honoursClass). A blank API class keeps the
	-- class we already have (from HONOURS or class detection), not "Unknown".
	local class = ataxiaNDB_honoursClass(t.class) or (type(old) == "table" and old.class) or "Unknown"
	local level = tonumber(t.level) or 0
	local pks = tonumber(t.player_kills) or 0

	local tmpCity = (ataxiaNDB_Exists(name) and ataxiaNDB_getCitizenship(name) or "Unknown")
	local isMark = ataxiaNDB_isMark(name)
	local aRank = ataxiaNDB_armyRank(name)
	local isDauntless = ataxiaNDB_isDauntless(name)

	ataxiaNDB.players[name] = {
		name = name,
		title = title,
		house = house,
		xp_rank = xp_rank,
		city = city,
		level = level,
		class = class,
		pks = pks,
		lastUpdate = os.date(),
		armyRank = aRank or nil,
		mark = isMark or nil,
		dauntless = isDauntless or nil,
	}
	-- Keep what only HONOURS shows (element, enemy status, Moghedu: 003 API).
	if type(old) == "table" then
		for _, k in ipairs(ataxiaNDB_HONOURS_FIELDS or {}) do
			ataxiaNDB.players[name][k] = old[k]
		end
	end
	if house:find("hidden") then
		ataxiaNDB.players[name].house = "Unknown"
	elseif house:find("none") then
		ataxiaNDB.players[name].house = "None"
	else
		ataxiaNDB.players[name].house = house:title()
	end

	if city:find("hidden") then
		if not table.contains(cities, tmpCity) then
			ataxiaNDB.players[name].city = "Unknown"
			if ataxiaNDB._honoursPerson == nil then
				-- Queue auto-honours for hidden-city players
				ataxiaNDB._honoursQueue = ataxiaNDB._honoursQueue or {}
				table.insert(ataxiaNDB._honoursQueue, name)
			end
		else
			if tmpCity == "Rogues" then
				ataxiaNDB.players[name].city = "None"
			else
				ataxiaNDB.players[name].city = tmpCity
			end
		end
	elseif city:find("none") or city == "" then
		ataxiaNDB.players[name].city = "None"
	else
		ataxiaNDB.players[name].city = city:title()
	end

	os.remove(filepath)

	if ataxiaNDB._honoursPerson ~= nil then
		send("honours "..ataxiaNDB._honoursPerson,false)
		tempTimer(3, function() ataxiaNDB._honoursPerson = nil end)
	else
		raiseEvent("ataxiaNDB Check Highlight", t.name)
	end
	if ataxiaNDB.checking then
		ataxiaNDB_displayWho(name)
	end

	-- After API batch: drain hidden-city honours queue
	if ataxiaNDB._honoursPerson == nil and ataxiaNDB._honoursQueue and #ataxiaNDB._honoursQueue > 0 then
		if not ataxiaNDB._honoursQueueTimer then
			ataxiaNDB._honoursQueueTimer = tempTimer(2, function() ataxiaNDB_drainHonoursQueue() end)
		end
	end
end

function ataxiaNDB_drainHonoursQueue()
	ataxiaNDB._honoursQueueTimer = nil
	if not ataxiaNDB._honoursQueue or #ataxiaNDB._honoursQueue == 0 then return end

	local queue = ataxiaNDB._honoursQueue
	ataxiaNDB._honoursQueue = nil

	ataxiaEcho(#queue .. " player(s) have hidden cities -- auto-honouring to update.")

	-- Use the refresh queue mechanism so capture triggers are properly enabled
	ataxiaNDB._refreshQueue = queue
	ataxiaNDB._refreshIndex = 1
	ataxiaNDB._refreshFilter = nil
	ataxiaNDB_processRefreshQueue()
end

function ataxiaNDB_processRefreshQueue()
	-- Clean up any existing poll timer
	if ataxiaNDB._refreshPollTimer then
		killTimer(ataxiaNDB._refreshPollTimer)
		ataxiaNDB._refreshPollTimer = nil
	end

	local queue = ataxiaNDB._refreshQueue
	local idx = ataxiaNDB._refreshIndex

	-- Queue exhausted
	if not queue or not idx or idx > #queue then
		local count = queue and #queue or 0
		local cityFilter = ataxiaNDB._refreshFilter
		ataxiaNDB._refreshQueue = nil
		ataxiaNDB._refreshIndex = nil
		ataxiaNDB._refreshFilter = nil
		if count > 0 then
			ataxiaEcho("Honours refresh complete. " .. count .. " player(s) updated" .. (cityFilter and (" from " .. cityFilter) or "") .. ".")
		end
		return
	end

	-- If a previous honours capture is still in progress, wait
	if ataxiaNDB._honoursPerson ~= nil then
		ataxiaNDB._refreshPollTimer = tempTimer(2, function() ataxiaNDB_processRefreshQueue() end)
		return
	end

	local name = queue[idx]
	ataxiaNDB._refreshIndex = idx + 1

	-- Set up capture pipeline (same as Honours Person alias)
	ataxiaNDB._honoursPerson = name:title()
	enableTrigger("Get Player Information")
	enableTrigger("Check Player City")

	-- Send the honours command to the MUD
	send("honours " .. name, false)

	-- Safety timeout: if Close Capturing doesn't fire within 8s, clear and move on
	ataxiaNDB._refreshPollTimer = tempTimer(8, function()
		if ataxiaNDB._honoursPerson ~= nil then
			-- Close Capturing didn't fire -- clean up manually
			ataxiaNDB._honoursPerson = nil
			ataxiaNDB._armyRank = nil
			ataxiaNDB._mark = nil
			ataxiaNDB._dauntless = nil
			ataxiaNDB._class, ataxiaNDB._element, ataxiaNDB._elementRank = nil, nil, nil
			ataxiaNDB._enemyOf, ataxiaNDB._moghedu = nil, nil
			getNDBCity = nil
			disableTrigger("Get Player Information")
			disableTrigger("Additional Information NDB")
		end
		-- Process next person
		ataxiaNDB_processRefreshQueue()
	end)
end

-- Hook into Close Capturing: when honours capture completes, advance the refresh queue
function ataxiaNDB_onHonoursCaptureComplete()
	if ataxiaNDB._refreshQueue and ataxiaNDB._refreshIndex then
		-- Small delay to let Close Capturing fully finish
		if ataxiaNDB._refreshPollTimer then
			killTimer(ataxiaNDB._refreshPollTimer)
			ataxiaNDB._refreshPollTimer = nil
		end
		tempTimer(1.5, function() ataxiaNDB_processRefreshQueue() end)
	end
end
