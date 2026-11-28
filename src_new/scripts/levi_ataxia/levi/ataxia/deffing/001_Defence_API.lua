--[[mudlet
type: script
name: Defence API
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- System-related
- Deffing
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- unnamed > For Levi > Levi_062424 > leviticus > LeviAtaxia > Ataxia-DownloadThis > Ataxia > System-related > Deffing > Defence API

function haveDef(def)
	if ataxia.defences[def] then
		return true
	else
		return false
	end
end

function supportedDefence(def)
	buildDefsTable()
	local support = false
	for csd, ssd in pairs(ataxiaTables.defences, def) do
		if (csd == def) or (ssd == def) then
			support = true
			break
		end
	end
	return support
end

-- THE DEFENCE LIST AFTER A CURINGSET SWITCH (v4.7.520). SSC keeps a defence list in each curingset,
-- so a switch brings back whatever that set was last told. On 2026-11-24 a Blademaster stopped the
-- basher after a wade: the bash profile switched to `normal`, which still held a Serpent list, and
-- SSC sent lipread, weaving and scales on every prompt ("I'm sorry, I don't know what ..."). Only
-- classDetect.switchCuringset re-applied our list; the bash profile, classDetect's reset and the
-- login switch did not. Every switch now ends here.
--
-- The list written is the steady state that gotDef leaves: a keepup defence at 25; a defup defence
-- at 25 while the basher runs (gotDef resets none then) or while it is not up yet (gotDef resets it
-- when it comes up). The old re-apply put the whole defup list at 25, so SSC kept every defup
-- defence after a switch. With no profile it sends nothing, as before: `defup none` sent its own
-- reset, and a reset at each switch would take the throttle slot of the switch's priority read.
-- `bashing` overrides ataxiaBasher.enabled: the bash profile's release passes false, because the
-- PvP set it returns to must not keep the whole defup list when no basher stop follows.
-- Returns the number of defences written, or nil and a reason.
function ataxia_reapplyDefencePriorities(bashing)
	local d = ataxia and ataxia.settings and ataxia.settings.defences
	if not d then return nil, "no defence settings" end
	local cur = d.current
	local defup = d.defup and cur and cur ~= "" and d.defup[cur]
	if not defup then return nil, "no defup profile" end
	ataxia_sendCuringPriority("curing priority defence list reset", false)
	local keep = (d.keepup and d.keepup[cur]) or {}
	if bashing == nil then bashing = (ataxiaBasher and ataxiaBasher.enabled) == true end
	local up = ataxia.defences or {}
	local forClass = isDefenceForCurrentClass or function() return true end
	local takes = ataxia_defenceTakesPriority or function() return true end
	local names = {}
	local function consider(def)
		if names[def] then return end
		if (keep[def] or bashing or not up[def]) and forClass(def) and takes(def) then
			names[def] = true
			names[#names + 1] = def
		end
	end
	for def in pairs(defup) do consider(def) end
	-- toggleKeepup can add a keepup defence that is not in defup.
	for def in pairs(keep) do consider(def) end
	if #names == 0 then return 0 end
	table.sort(names)
	local command = "curing priority defence"
	for _, def in ipairs(names) do command = command .. " " .. def .. " 25" end
	ataxia_sendCuringPriority(command, false)
	return #names
end

function addToDefup(defence)
	if not ataxia.settings or not ataxia.settings.defences then return end
	local cur = ataxia.settings.defences.current
	if cur == "" then
		ataxiaEcho("Not currently in a defup profile. Please fix it.")
		return
	end

	if not ataxia.settings.defences.defup[cur][defence] then
		ataxia.settings.defences.defup[cur][defence] = true
		ataxiaEcho(defence.." has been added to the "..cur.." defup profile.")
	else
		ataxiaEcho(defence.." is already in the "..cur.." defup profile.")
	end
end

function addToKeepup(defence)
	if not ataxia.settings or not ataxia.settings.defences then return end
	local cur = ataxia.settings.defences.current
	if cur == "" then
		ataxiaEcho("Not currently in a defup profile. Please fix it.")
		return
	end

	if not ataxia.settings.defences.keepup[cur][defence] then
		ataxia.settings.defences.defup[cur][defence] = true
		ataxia.settings.defences.keepup[cur][defence] = true
		ataxiaEcho(defence.." has been added to the "..cur.." keepup profile.")
		ataxia_sendCuringPriority("curing priority defence "..defence.." 25")
	else
		ataxiaEcho(defence.." is already in the "..cur.." keepup profile.")
	end
end

function toggleKeepup(defence, option)
	if not ataxia.settings or not ataxia.settings.defences then return end
	local cur = ataxia.settings.defences.current
	if cur == "" then
		ataxiaEcho("Not currently in a defup profile. Please fix it.")
		return
	end

	if option == nil then
		if not ataxia.settings.defences.keepup[cur][defence] then
			ataxia.settings.defences.keepup[cur][defence] = true
			ataxiaEcho(defence.." has been added to the "..cur.." keepup profile.")
		else
			ataxia.settings.defences.keepup[cur][defence] = nil
			ataxiaEcho(defence.." has been removed to the "..cur.." keepup profile.")
		end
	elseif type(option) == "boolean" then
		ataxia.settings.defences.keepup[cur][defence] = (option == true and true or nil)
		ataxiaEcho((option == true and "Added" or "Removed").." "..defence.." "..(option == true and "to" or "from").." the "..cur.." keepup profile.")
	else
		ataxiaEcho("Toggling must be either true, or false, for defences.")
	end
end

function gotDef()
	if not ataxia.settings or not ataxia.settings.defences then return end
	local def = trueDef(gmcp.Char.Defences.Add.name)
	local cur = ataxia.settings.defences.current

	if not def:find("parrying") and not ataxiaBasher.enabled then
		cecho("\n<green>+ ( def <NavajoWhite>"..def:lower().."<green> ) +")
	end
	ataxia.defences[def:lower()] = true
	-- The Magi reflection stand (basher/017) believes a reflection stands on this, never on its cast.
	if def:lower() == "reflections" and ataxiaBasher_magiReflectionUp then pcall(ataxiaBasher_magiReflectionUp) end
	if gmcp.Char.Defences.Add.desc then
		ataxia.defenceDescs = ataxia.defenceDescs or {}
		ataxia.defenceDescs[gmcp.Char.Defences.Add.name:lower()] = gmcp.Char.Defences.Add.desc
	end

	if cur ~= "" and not def:find("parrying") and not def:find("blocking") then
		if not ataxia.settings.defences.keepup[cur][def] and not ataxiaBasher.enabled
		   and (not ataxia_defenceTakesPriority or ataxia_defenceTakesPriority(def:lower())) then
			ataxia_sendCuringPriority("curing priority defence "..def:lower().." reset", false)
		end
    
    if def:lower() == "shield" or def:lower() == "curseward" then
      if ataxia.prioritySwaps and ataxia.prioritySwaps.parshield and ataxia.prioritySwaps.parshield.active then
        ataxia_sendPrioSwap("curing priority slickness 25;curing priority paralysis 25", false)
        tempTimer(1.4, [[ ataxia_restorePrio("paralysis");ataxia_restorePrio("slickness") ]])
      end
    elseif def == "alertness" then
      enableTrigger("Alertness Tracking")
    end
	end
end

function lostDef()
	local def = gmcp.Char.Defences.Remove
	if def[1] == "hyperfocus" then
		ataxiaEcho("No longer hyperfocusing a limb.")
  elseif def[1] == "alertness" then
    disableTrigger("Alertness Tracking")
  elseif def[1] == "prismatic" and ataxiaTemp.lyreMode then
    send("curing on",false)
    local sp = ataxia.settings.separator 
    send("queue addclear free stand"..sp.."curing off"..sp.."strum lyre",false)
	elseif not ataxiaBasher.enabled then
		cecho("\n<red>- ( def <NavajoWhite>"..def[1]:lower().."<red> ) -")
		if def[1]:lower() == "speed" then
			ataxia_boxEcho("BEWARE OF AEON - SPEED HAS BEEN STRIPPED", "NavajoWhite:a_darkmagenta")
		end
	end
	ataxia.defences[def[1]:lower()] = nil
	if def[1]:lower() == "reflections" and ataxiaBasher_magiReflectionDown then pcall(ataxiaBasher_magiReflectionDown) end
	ataxiaTemp.lokiCheck = true
	-- Revealed: Darkwalker's concealment stamp no longer stands (basher/002, v4.7.408).
	if def[1]:lower() == "hiding" then ataxiaTemp.serpentConcealAt = nil end

end

function defenceList()
	local defs = gmcp.Char.Defences.List
	ataxia.defences = {}
	ataxia.defenceDescs = ataxia.defenceDescs or {} -- reference: server's description per defence (Char.Defences.desc)

	for _, def in pairs(defs) do
		ataxia.defences[def.name:lower()] = true
		if def.desc then ataxia.defenceDescs[def.name:lower()] = def.desc end
	end
end

registerAnonymousEventHandler("gmcp.Char.Defences.List", "defenceList")
registerAnonymousEventHandler("gmcp.Char.Defences.Add", "gotDef")
registerAnonymousEventHandler("gmcp.Char.Defences.Remove", "lostDef")

-- Avoid defence type management
-- Valid types: physical, mental, arcane, aoe
function setAvoidType(avoidType)
  local validTypes = {physical = true, mental = true, arcane = true, aoe = true}
  avoidType = avoidType and avoidType:lower() or "physical"

  if not validTypes[avoidType] then
    ataxiaEcho("Invalid avoid type. Valid options: physical, mental, arcane, aoe")
    return false
  end

  ataxia.settings.avoidType = avoidType
  buildDefsTable()  -- Rebuild tables with new avoid type
  ataxiaEcho("Avoid type set to: " .. avoidType:upper())
  ataxiaEcho("Use 'defup' to apply the new setting.")
  return true
end

function getAvoidType()
  return ataxia.settings.avoidType or "physical"
end

-- METABOLISE <affliction> (Avoidance, ABADMIN 3275, 3.00s of equilibrium): a second delivery of
-- that affliction from a DIFFERENT player within ~2s is resisted. Players only.
-- It is NOT a defence -- DEF does not list it, so SSC cannot keep it and GMCP never reports it.
-- Like AVOID, we send it ourselves: on every defup (all profiles, all classes) and at login.
-- Confirmed by "You begin to focus upon advanced metabolisation of the <aff> affliction."
-- (trigger 786). Whether death clears it is unknown, so it is re-asserted, never trusted.
ataxiaTemp = ataxiaTemp or {}
ataxia_METABOLISE_THROTTLE = 10

function ataxia_metaboliseAff()
  local aff = ataxia.settings and ataxia.settings.metaboliseAff
  if aff == false then return nil end
  if type(aff) ~= "string" or aff == "" then return "paralysis" end
  return aff
end

function ataxia_metabolise(why)
  local aff = ataxia_metaboliseAff()
  if not aff then return false end
  local now = getEpoch()
  local last = ataxiaTemp.metaboliseSentAt
  if last and now - last >= 0 and now - last < ataxia_METABOLISE_THROTTLE then return false end
  ataxiaTemp.metaboliseSentAt = now
  send("queue add eq metabolise " .. aff, false)
  return true
end

function ataxia_metaboliseConfirmed(aff)
  aff = (aff or ""):lower()
  ataxiaTemp.metabolised = aff
  ataxiaTemp.metabolisedAt = getEpoch()
  ataxiaEcho("Metabolising " .. aff .. ".")
end

function ataxia_setMetabolise(arg)
  arg = arg and arg:lower() or nil
  if arg == nil or arg == "" then
    local aff = ataxia_metaboliseAff()
    local got = ataxiaTemp.metabolised
    ataxiaEcho("Metabolise: " .. (aff or "OFF")
      .. (aff and (got == aff and " (confirmed)" or " (not confirmed this session)") or ""))
    return
  end
  if arg == "off" then
    ataxia.settings.metaboliseAff = false
    ataxiaEcho("Metabolise OFF -- defup will no longer send it.")
    return
  end
  ataxia.settings.metaboliseAff = arg
  ataxiaTemp.metaboliseSentAt = nil
  ataxiaEcho("Metabolise set to: " .. arg:upper())
  ataxia_metabolise("set")
end