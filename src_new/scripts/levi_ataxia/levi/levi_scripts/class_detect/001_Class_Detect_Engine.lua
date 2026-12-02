--[[mudlet
type: script
name: Class Detect Engine
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- Class Detect
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- Enemy Class Detection + Curingset Auto-Switching
-- Identifies the class of the player attacking us and switches curingset accordingly.
-- 1v1 only: if multiple attackers detected, or while in a party, stays on "normal" curingset.
-- Our target's class is used only while no one has hit us (classDetect.facingClass).

classDetect = classDetect or {}

--------------------------------------------------------------------------------
-- STATE
--------------------------------------------------------------------------------

classDetect.state = classDetect.state or {
  enabled = true,
  attackerClass = nil,
  attackerName = nil,
  attackerSpec = nil,
  attackers = {},
  currentCuringset = "normal",
  lastSwitchTime = 0,
  combatTimeout = nil,
  lastRoomNum = nil,
}
-- Assigned here too: a reload keeps the old state table, which has no such field.
classDetect.state.hits = classDetect.state.hits or {}

--------------------------------------------------------------------------------
-- CONFIG (persisted via save/load)
--------------------------------------------------------------------------------

classDetect.config = classDetect.config or {
  -- 15 -> 30 (v4.7.275). The timeout is reset ONLY by a class-signature line, never by taking
  -- damage, so a lull in identifiable attacks reads as "combat ended" and reverts the curingset
  -- -- which also fires `All your defence priorities have been reset to defaults` mid-fight.
  -- The 2026-08-19 Grulk log did that three times in 123 seconds, once while we were prone,
  -- bleeding and locked. Fixing the Sentinel patterns (022_Sentinel_Class_Grab) removes most of
  -- the cause; this is the backstop for a genuine lull -- he left and re-entered the room six
  -- times while kiting, and a reverted curingset mid-kite is worse than a stale one.
  combatTimeoutSeconds = 30,
  debounceMs = 500,
  echoSwitches = true,
  proactiveLookup = true,
  apiLookupEnabled = true,
}

--------------------------------------------------------------------------------
-- CURINGSET MAP (1:1, one curingset per class)
--------------------------------------------------------------------------------

classDetect.curingsetMap = classDetect.curingsetMap or {
  ["Serpent"]       = "serpent",
  ["Shaman"]        = "shaman",
  ["Apostate"]      = "apostate",
  ["Bard"]          = "bard",
  ["Blademaster"]   = "blademaster",
  ["Monk"]          = "monk",
  ["Shikudo"]       = "shikudo",
  ["Magi"]          = "magi",
  ["Priest"]        = "priest",
  ["Depthswalker"]  = "depthswalker",
  ["Psion"]         = "psion",
  ["Occultist"]     = "occultist",
  ["Jester"]        = "jester",
  ["Alchemist"]     = "alchemist",
  ["Pariah"]        = "pariah",
  ["Druid"]         = "druid",
  ["Sentinel"]      = "sentinel",
  ["Sylvan"]        = "sylvan",
  ["Infernal"]      = "infernal",
  ["Paladin"]       = "paladin",
  ["Runewarden"]    = "knights",
  ["Unnamable"]     = "unnamable",
  ["Airlord"]       = "airlord",
  ["Earthlord"]     = "earthlord",
  ["Firelord"]      = "firelord",
  ["Waterlord"]     = "waterlord",
  ["Dragon"]        = "dragon",
}

classDetect.validCuringsets = {
  normal = true, slowcuring = true, infernal = true, wundersys = true,
  waterlord = true, general = true, depthswalker = true, apostate = true,
  bashing = true, knights = true, paladin = true, serpent = true,
  shikudo = true, sentinel = true, occultist = true, alchemist = true,
  pariah = true, druid = true, runewarden = true, priest = true,
  unnamable = true,
}

--------------------------------------------------------------------------------
-- ECHO
--------------------------------------------------------------------------------

function classDetect.echo(text)
  cecho("\n<dark_orchid>[<light_slate_blue>ClassDetect<dark_orchid>]<lavender>: <plum>" .. text)
end

--------------------------------------------------------------------------------
-- SAVE / LOAD
--------------------------------------------------------------------------------

function classDetect.getSavePath()
  return getMudletHomeDir() .. "/classDetect_config.lua"
end

function classDetect.save()
  local path = classDetect.getSavePath()
  local data = {
    config = classDetect.config,
    curingsetMap = classDetect.curingsetMap,
  }
  table.save(path, data)

  -- Profile backup (re-read from file to avoid circular ref issues)
  _ataxia_backup = _ataxia_backup or {}
  _ataxia_backup.classDetect = {}
  table.load(path, _ataxia_backup.classDetect)
end

function classDetect.load()
  local path = classDetect.getSavePath()
  local data = nil
  if io.exists(path) then
    data = {}
    table.load(path, data)
  elseif _ataxia_backup and _ataxia_backup.classDetect then
    data = _ataxia_backup.classDetect
  end
  if data then
    if data.config then
      for k, v in pairs(data.config) do
        classDetect.config[k] = v
      end
    end
    if data.curingsetMap then
      classDetect.curingsetMap = data.curingsetMap
    end
  end
end

--------------------------------------------------------------------------------
-- ATTACKER COUNT HELPER
--------------------------------------------------------------------------------

local function countAttackers()
  local n = 0
  for _ in pairs(classDetect.state.attackers) do
    n = n + 1
  end
  return n
end

--------------------------------------------------------------------------------
-- WHO IS HITTING US
--
-- The user, 2026-11-09, on kb/CONFLICTS.md #75: the anti-class defences follow whoever hits us, and
-- our target's class only when that is unknown. In a duel the two are the same person.
--
-- Only a line that names us counts as a hit. Some class lines name no victim ("X forms a lash of
-- fire"), and the 2026-11-03 group fight had an ally's attack on our target set "vs Magi".
-- A sequence number orders the hits: two lines of one packet can read the same getEpoch().
--------------------------------------------------------------------------------

local function namesUs()
  return type(line) ~= "string" or line:lower():find("%f[%a]you[rs]*%f[%A]") ~= nil
end

function classDetect.noteHit(attackerName, className)
  if not namesUs() then return end
  local st = classDetect.state
  st.hitSeq = (st.hitSeq or 0) + 1
  local key = attackerName:lower()
  local hit = st.hits[key]
  if not hit then
    hit = {}
    st.hits[key] = hit
  end
  -- The Serpent auto-evade counts the same hits (serpent/003_Auto_Evade, 2026-11-11).
  if serpent and serpent.evadeOnHit then pcall(serpent.evadeOnHit, attackerName) end
  -- Every class: who is on us, EPITOMISE and the warning (misc_scripts/036_Group_Danger, 2026-12-02).
  if ataxiaDanger and ataxiaDanger.hit then pcall(ataxiaDanger.hit, attackerName) end
  hit.class, hit.seq = className, st.hitSeq
end

-- The class of whoever hit us last and is still in the fight, or nil. A hit goes when its attacker
-- leaves the room or the combat ends. With two or more attackers
-- the curing set stays on normal; the newest hit still names the class for the anti-class swaps.
function classDetect.facingClass()
  local st = classDetect.state
  if not st.enabled or not st.hits then return nil end
  local class, seq = nil, 0
  for _, hit in pairs(st.hits) do
    if hit.seq > seq then
      class, seq = hit.class, hit.seq
    end
  end
  return class
end

local function clearCombat()
  local st = classDetect.state
  st.attackerClass, st.attackerName, st.attackerSpec = nil, nil, nil
  st.attackers, st.hits = {}, {}
  if st.combatTimeout then
    killTimer(st.combatTimeout)
    st.combatTimeout = nil
  end
end

--------------------------------------------------------------------------------
-- DEFENCE PRIORITY RE-APPLICATION
--------------------------------------------------------------------------------

-- Reset the curingset's embedded defence list, then re-apply ours. Without the reset, SSC keeps
-- trying the curingset's own defence entries (e.g., toughness/shin/weathering from a shikudo
-- curingset on an Apostate). The list itself is built in deffing/001 (v4.7.520), which every
-- curingset switch calls; this name stays for its callers.
function classDetect.reapplyDefencePriorities()
  if ataxia_reapplyDefencePriorities then return ataxia_reapplyDefencePriorities() end
  return nil, "ataxia_reapplyDefencePriorities is not loaded"
end

--------------------------------------------------------------------------------
-- CURINGSET SWITCHING (debounced)
--------------------------------------------------------------------------------

-- The PvE bash profile (ataxia/008_Bash_Curing_Profile.lua) owns the active curingset
-- while the basher runs. classDetect must not switch out from under it: a switch here
-- would drop us back onto a PvP table mid-swarm, and worse, classDetect never switches
-- BACK to `bash` -- so the profile would stay silently disarmed for the rest of the run.
-- The bash profile restores the pre-bash set itself on "basher disabled", and reads
-- classDetect.state.currentCuringset to know where to restore TO, so leaving that state
-- untouched here is exactly right.
function classDetect.bashProfileOwnsCuringset()
  return (ataxia_bashProfileActive and ataxia_bashProfileActive()) == true
end

-- In a party the class that matters is not one person's: the target is who the leader calls, and many
-- people attack us. The 2026-11-03 group fight switched sets 77 times in 19 minutes, each with a defence
-- list reset, and an ally's attack on our target set "vs Magi". ataxia.channels is GMCP Comm.Channel.List,
-- the same reader as ataxia_mindnetTellParty. We have not seen `party` leave that list when a party ends:
-- if class sets do not come back after a party, look there first.
function classDetect.inParty()
  local channels = ataxia and ataxia.channels
  return type(channels) == "table" and channels.party ~= nil
end

-- The one way classDetect changes set. It puts back the swaps of the set we leave and reads the
-- new one in the same send (ataxia_switchCuringsetSend), so it must read the old name first.
local function switchSend(setName)
  -- With the link down the send would be lost, so the state must keep naming the server's set.
  if ataxiaPrioSets and ataxiaPrioSets.offline then return end
  local from = classDetect.state.currentCuringset
  classDetect.state.currentCuringset = setName
  if ataxia_switchCuringsetSend then
    ataxia_switchCuringsetSend(setName, from)
  else
    send("curingset switch " .. setName, false)
  end
  -- The new set brings its own defence list (v4.7.520: resetToNormal sent no re-apply before).
  classDetect.reapplyDefencePriorities()
end

function classDetect.switchCuringset(className)
  if not classDetect.state.enabled then return end
  if classDetect.bashProfileOwnsCuringset() then return end

  local setName = classDetect.curingsetMap[className] or "normal"
  if not classDetect.validCuringsets[setName] or classDetect.inParty() then setName = "normal" end
  if setName == classDetect.state.currentCuringset then return end

  local now = getEpoch()
  if (now - classDetect.state.lastSwitchTime) < (classDetect.config.debounceMs / 1000) then return end

  classDetect.state.lastSwitchTime = now
  -- switchSend re-applies our defence priorities: curingsets carry their own SSC defence list,
  -- which may include abilities the player doesn't have.
  switchSend(setName)

  if classDetect.config.echoSwitches then
    classDetect.echo("Switched curingset to: <white>" .. setName .. "<plum> (vs <yellow>" .. className .. "<plum>)")
  end
end

--------------------------------------------------------------------------------
-- RESET TO NORMAL
--------------------------------------------------------------------------------

function classDetect.resetToNormal()
  -- Combat state still clears while the bash profile owns the set (so a later PvP fight
  -- starts clean) -- only the switch itself is suppressed. See bashProfileOwnsCuringset.
  if classDetect.bashProfileOwnsCuringset() then
    clearCombat()
    return
  end

  if classDetect.state.currentCuringset == "normal" then
    -- Still clear state even if already on normal
    clearCombat()
    return
  end

  clearCombat()

  switchSend("normal")

  if classDetect.config.echoSwitches then
    classDetect.echo("Combat ended, curingset reset to: <white>normal")
  end
end

--------------------------------------------------------------------------------
-- COMBAT TIMEOUT
--------------------------------------------------------------------------------

function classDetect.resetCombatTimeout()
  if classDetect.state.combatTimeout then
    killTimer(classDetect.state.combatTimeout)
  end
  classDetect.state.combatTimeout = tempTimer(
    classDetect.config.combatTimeoutSeconds,
    function() classDetect.resetToNormal() end
  )
end

--------------------------------------------------------------------------------
-- SET ATTACKER CLASS (called by triggers)
--------------------------------------------------------------------------------

function classDetect.setAttackerClass(attackerName, className)
  if not classDetect.state.enabled then return end
  if not attackerName or attackerName == "" then return end

  attackerName = attackerName:title()

  -- An ally who attacks somebody else is not a second attacker (2026-12-02: both sides had a Magi). Their
  -- class is still worth the record. A spar with a friend is not touched: those lines say "you".
  if not namesUs() and ataxia_isFriend and ataxia_isFriend(attackerName) then
    if ataxiaNDB and ataxiaNDB.players then
      ataxiaNDB.players[attackerName] = ataxiaNDB.players[attackerName] or {}
      ataxiaNDB.players[attackerName].class = className
    end
    return
  end

  -- Track unique attackers (1v1 guard)
  classDetect.state.attackers[attackerName:lower()] = true
  classDetect.noteHit(attackerName, className)

  -- If same attacker + same class already tracked, just refresh timeout
  if classDetect.state.attackerName == attackerName
     and classDetect.state.attackerClass == className then
    classDetect.resetCombatTimeout()
    return
  end

  -- Clear spec when attacker changes (will be re-set by spec-specific triggers)
  if classDetect.state.attackerName ~= attackerName then
    classDetect.state.attackerSpec = nil
  end

  -- Store in NDB for persistence
  if ataxiaNDB and ataxiaNDB.players then
    ataxiaNDB.players[attackerName] = ataxiaNDB.players[attackerName] or {}
    ataxiaNDB.players[attackerName].class = className
  end

  -- Reset combat timeout on every incoming attack
  classDetect.resetCombatTimeout()

  -- 1v1 guard: if multiple attackers, reset to normal. No one class is "the attacker's" then, so it
  -- clears whatever set we are on: in a party we are already on normal (switchCuringset), and the
  -- first attacker's class must not stick for 003_Parrying's auto mode. Every class line wrote the
  -- NDB above, and the target's class reads the NDB first (ataxia_targetClass).
  if countAttackers() > 1 then
    classDetect.state.attackerClass = nil
    classDetect.state.attackerName = nil
    classDetect.state.attackerSpec = nil
    if classDetect.state.currentCuringset ~= "normal" then
      switchSend("normal")
      if classDetect.config.echoSwitches then
        classDetect.echo("<red>Multiple attackers detected -- staying on <white>normal<plum> curingset")
      end
    end
    return
  end

  -- Single attacker — update and switch
  classDetect.state.attackerName = attackerName
  classDetect.state.attackerClass = className
  classDetect.switchCuringset(className)

  raiseEvent("attacker class detected", attackerName, className)
end

--------------------------------------------------------------------------------
-- PROACTIVE: ON TARGET CHANGE
--------------------------------------------------------------------------------

function classDetect.onTargetChanged()
  if not classDetect.state.enabled then return end
  if not classDetect.config.proactiveLookup then return end
  if not target or target == "" or type(target) == "number" then return end

  local cachedClass = nil
  if ataxiaNDB_getClass then
    cachedClass = ataxiaNDB_getClass(target)
  end

  -- Someone is hitting us, so the set follows them and this target changes nothing. A class we do
  -- not have is still looked up: the offence reads the target's class from the NDB.
  if classDetect.facingClass() then
    if (not cachedClass or cachedClass == "Unknown") and classDetect.config.apiLookupEnabled then
      classDetect.apiLookup(target)
    end
    return
  end

  if cachedClass and cachedClass ~= "Unknown" then
    classDetect.switchCuringset(cachedClass)
    classDetect.state.attackerClass = cachedClass
    classDetect.state.attackerName = target:title()
  elseif classDetect.config.apiLookupEnabled then
    classDetect.apiLookup(target)
  end
end

--------------------------------------------------------------------------------
-- ASYNC API LOOKUP
--------------------------------------------------------------------------------

classDetect._apiPending = classDetect._apiPending or {}

function classDetect.apiLookup(name)
  if not name or name == "" then return end
  local key = name:lower()
  if classDetect._apiPending[key] then return end

  classDetect._apiPending[key] = true
  local path = getMudletHomeDir() .. "/classDetect_" .. key .. ".json"
  downloadFile(path, "http://api.achaea.com/characters/" .. key .. ".json")
end

function classDetect.onApiResponse(_, path)
  if not path or not path:find("classDetect_") then return end

  local key = path:match("classDetect_(%w+)%.json")
  if not key then return end

  classDetect._apiPending[key] = nil

  local f = io.open(path, "r")
  if not f then return end
  local data = f:read("*a")
  f:close()
  os.remove(path)

  if not data or data == "" then return end

  local ok, decoded = pcall(yajl.to_value, data)
  if not ok or not decoded or not decoded.class then return end

  local className = decoded.class
  local titleName = key:lower():gsub("^%l", string.upper)

  -- Cache in NDB
  if ataxiaNDB and ataxiaNDB.players then
    ataxiaNDB.players[titleName] = ataxiaNDB.players[titleName] or {}
    ataxiaNDB.players[titleName].class = className
  end

  -- If still our target and no one is hitting us, switch
  if target and target:lower() == key and not classDetect.facingClass() then
    classDetect.switchCuringset(className)
    classDetect.state.attackerClass = className
    classDetect.state.attackerName = titleName
    if classDetect.config.echoSwitches then
      classDetect.echo("API lookup: <yellow>" .. titleName .. "<plum> is a <white>" .. className)
    end
  end
end

--------------------------------------------------------------------------------
-- COMBAT END: PLAYER LEFT ROOM
--------------------------------------------------------------------------------

function classDetect.onPlayerLeft()
  if not classDetect.state.enabled then return end
  local person = gmcp.Room.RemovePlayer
  if not person then return end

  -- Remove from attackers set
  classDetect.state.attackers[person:lower()] = nil
  classDetect.state.hits[person:lower()] = nil

  -- If our tracked attacker left, reset
  if classDetect.state.attackerName and
     classDetect.state.attackerName:lower() == person:lower() then
    classDetect.resetToNormal()
  end
end

--------------------------------------------------------------------------------
-- COMBAT END: WE CHANGED ROOMS
--------------------------------------------------------------------------------

function classDetect.onRoomChanged()
  if not classDetect.state.enabled then return end
  if not gmcp or not gmcp.Room or not gmcp.Room.Info then return end

  local newRoom = gmcp.Room.Info.num
  if classDetect.state.lastRoomNum and newRoom ~= classDetect.state.lastRoomNum then
    -- We moved rooms -- reset unless we're actively engaged (chasing)
    if not engaged then
      classDetect.resetToNormal()
    end
  end
  classDetect.state.lastRoomNum = newRoom
end

--------------------------------------------------------------------------------
-- COMBAT END: OUR DEATH
--------------------------------------------------------------------------------

function classDetect.onDeath()
  if not classDetect.state.enabled then return end
  if gmcp and gmcp.Char and gmcp.Char.Vitals and gmcp.Char.Vitals.hp == "0" then
    classDetect.resetToNormal()
  end
end

--------------------------------------------------------------------------------
-- STATUS DISPLAY
--------------------------------------------------------------------------------

function classDetect.status()
  cecho("\n<cyan>+==========================================+")
  cecho("\n<cyan>|     <white>CLASS DETECT STATUS<cyan>                  |")
  cecho("\n<cyan>+==========================================+")
  cecho("\n<cyan>| <white>Enabled:     " .. (classDetect.state.enabled and "<green>YES" or "<red>NO"))
  cecho("\n<cyan>| <white>Attacker:    <yellow>" .. (classDetect.state.attackerName or "None"))
  cecho("\n<cyan>| <white>Class:       <yellow>" .. (classDetect.state.attackerClass or "Unknown"))
  cecho("\n<cyan>| <white>Facing:      <yellow>" .. (ataxia_facingClass() or "Unknown"))
  cecho("\n<cyan>| <white>Curingset:   <green>" .. classDetect.state.currentCuringset)
  cecho("\n<cyan>| <white>Timeout:     <grey>" .. classDetect.config.combatTimeoutSeconds .. "s")
  local n = countAttackers()
  cecho("\n<cyan>| <white>Attackers:   " .. (n > 1 and "<red>" or "<green>") .. n .. (n > 1 and " (multi -- normal)" or ""))
  cecho("\n<cyan>| <white>In party:    " .. (classDetect.inParty() and "<red>YES (normal only)" or "<green>NO"))
  cecho("\n<cyan>+==========================================+\n")
end

--------------------------------------------------------------------------------
-- SETUP: BULK CREATE CURINGSETS IN-GAME
--------------------------------------------------------------------------------

-- Which sets this map wants, deduplicated and sorted. Pure, so the count is testable.
function classDetect.wantedCuringsets()
  local seen, out = {}, {}
  for _, setName in pairs(classDetect.curingsetMap or {}) do
    if not seen[setName] then seen[setName] = true; out[#out + 1] = setName end
  end
  table.sort(out)
  return out
end

-- THE MAP WANTS MORE SETS THAN THE GAME ALLOWS (v4.7.247).
--
-- curingsetMap names 27 distinct sets. A live capture puts the cap at 22 ("a total of 22 of
-- your allowed 22"), so this could never fully succeed -- and it sent every `curingset new`
-- with `send(..., false)`, i.e. silently, so the five-plus rejections were invisible and the
-- user was left with a partially-populated map and no idea which classes were missing.
--
-- It now reads CURINGSET LIST first: skip what exists (creating a duplicate wastes one of a
-- hard-capped 22 and makes `curingset switch` ambiguous), stop at the cap, and SAY what it
-- could not create so the choice of which classes matter is the user's.
function classDetect.setup()
  local wanted = classDetect.wantedCuringsets()
  if not ataxia_curingsetRefresh then
    classDetect.echo("<red>Curingset state module missing<plum> -- cannot check the cap; aborting.")
    return
  end
  classDetect.echo("Reading <white>curingset list<plum> before creating anything...")
  ataxia_curingsetRefresh(function(cs)
    if not cs then
      classDetect.echo("<red>Could not read CURINGSET LIST<plum> -- aborting rather than creating blind.")
      return
    end
    local plan = classDetect.planCuringsets(cs, wanted)
    for _, name in ipairs(plan.create) do send("curingset new " .. name, false) end
    classDetect.echo("Created <white>" .. #plan.create .. "<plum>, already present <white>"
      .. #plan.present .. "<plum>, no room for <white>" .. #plan.skipped .. "<plum>.")
    if #plan.skipped > 0 then
      classDetect.echo("<red>No slots for:<plum> " .. table.concat(plan.skipped, ", "))
      classDetect.echo("Free a slot (<white>curingset delete <name><plum>) or <white>CURINGSET EXPAND<plum>, then re-run.")
    end
  end)
end

-- Pure planner: split the wanted sets into already-present / creatable-within-the-cap /
-- no-room. Sorted input in, deterministic plan out, so what gets dropped when the cap bites
-- is stable rather than dependent on pairs() ordering.
function classDetect.planCuringsets(cs, wanted)
  local plan = { create = {}, present = {}, skipped = {} }
  local free = math.max(0, (tonumber(cs.allowed) or 0) - (tonumber(cs.used) or 0))
  for _, name in ipairs(wanted or {}) do
    if (cs.set and cs.set[name] or 0) > 0 then
      plan.present[#plan.present + 1] = name
    elseif free > 0 then
      plan.create[#plan.create + 1] = name
      free = free - 1
    else
      plan.skipped[#plan.skipped + 1] = name
    end
  end
  return plan
end

--------------------------------------------------------------------------------
-- EVENT HANDLER REGISTRATION (with cleanup on reload)
--------------------------------------------------------------------------------

if classDetect._handlers then
  for _, id in pairs(classDetect._handlers) do
    if id then pcall(killAnonymousEventHandler, id) end
  end
end
classDetect._handlers = {}

classDetect._handlers.target = registerAnonymousEventHandler(
  "changed target", "classDetect.onTargetChanged"
)

classDetect._handlers.api = registerAnonymousEventHandler(
  "sysDownloadDone", "classDetect.onApiResponse"
)

classDetect._handlers.playerLeft = registerAnonymousEventHandler(
  "gmcp.Room.RemovePlayer", "classDetect.onPlayerLeft"
)

classDetect._handlers.roomChange = registerAnonymousEventHandler(
  "gmcp.Room.Info", "classDetect.onRoomChanged"
)

classDetect._handlers.death = registerAnonymousEventHandler(
  "gmcp.Char.Vitals", "classDetect.onDeath"
)

--------------------------------------------------------------------------------
-- LOAD SAVED CONFIG
--------------------------------------------------------------------------------

classDetect.load()

classDetect.echo("<green>Class Detect Engine loaded<reset> (enabled: " .. tostring(classDetect.state.enabled) .. ")")
