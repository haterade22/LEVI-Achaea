--[[mudlet
type: script
name: Binding functions
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- Shaman System
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

function shaman.checkSpirits(spiritlist)
  local binds = {
    "Daina", "Jhulian", "Arius", "Silvanix", "Ri\'shen", "Maligus", "Aspar", "Aelkesh", "Teraile",
    "Arcanor", "Syvis", "Marak", "Anthius", "Garon", "Tarnel", "Kosuira", "Arayan", "Adchachel", 
  }
cmd_sep = ataxia.settings.separator


  if type(spiritlist) == "string" then
    if not table.contains(binds, spiritlist:title()) then
      return false
    else
      return true
    end
  else
    local valid = true
    for _, bind in pairs(spiritlist) do
      if not table.contains(binds, bind:title()) then
        valid = false
      end
    end
    return valid
  end 
end

function shaman.loadspiritprofile(profile)
	if ataxiaTemp then ataxiaTemp.shamanSlackAsk = nil end -- an `sp slacken` whose communion never began
	shaman.resetwantedtables()
	
	return_status = shaman.loadprofilesettings(profile)
	if return_status ~= 1 then
		shecho("Profile '".. profile .. "' not found.")
		return 0
	end

	shaman.sortspirits()

	if shaman.spiritlore.profiles[profile]["tether"] ~= nil then
		shecho("Switching to profile <green>".. profile .."<reset>: <SkyBlue>".. table.concat(shaman.spiritlore.profiles[profile]["bindings"], "<reset>,<SkyBlue> ").. "<reset>  <firebrick>"..table.concat(shaman.spiritlore.profiles[profile]["attunements"], "<reset>,<firebrick> ").."<reset> ".. shaman.spiritlore.profiles[profile]["tether"]..".")
	else
		shecho("Switching to profile <green>".. profile .."<reset>: <SkyBlue>".. table.concat(shaman.spiritlore.profiles[profile]["bindings"], "<reset>,<SkyBlue> ").. "<reset>  <firebrick>"..table.concat(shaman.spiritlore.profiles[profile]["attunements"], "<reset>,<firebrick> ").. ".")
	end
	if not table.is_empty(shaman.spiritlore.wanted_bindings) then
		shaman.spiritlore.autobind = true
		shaman.commune()
	else
	-- we only need to worry about switching attunements and maybe tether
		shaman.tetherandattune()
	end

end

function shaman.spiritisbound(spirit)
	if table.contains(shaman.spiritlore.bindings, spirit:title()) or shaman.spiritlore.tether == spirit:title() then
		return true
	else
		return false
	end
end

function shaman.savecurrentprofile(profile_name)
		shaman.spiritlore.profiles[profile_name] = {
			["bindings"] = deepcopy(shaman.spiritlore.bindings),
			["attunements"] = deepcopy(shaman.spiritlore.attunements),
			["tether"] = shaman.spiritlore.tether
		}
		shecho("Saved spirit profile '<green>"..profile_name.."<reset>'.")
		shaman.save()
	return 1
end

function shaman.deleteprofile(profile_name)
	if table.contains(shaman.spiritlore.profiles, profile_name) then
		shaman.spiritlore.profiles[profile_name] = nil
		shecho("Profile '<green>"..profile_name.."<reset>' deleted.")
	else
		shecho("Profile not found.")
	end
end
function shaman.loadprofilesettings(profile_name)
	if table.contains(shaman.spiritlore.profiles, profile_name) then
		local profile_table = deepcopy(shaman.spiritlore.profiles[profile_name])
		shaman.spiritlore.wanted_bindings = profile_table.bindings
		shaman.spiritlore.wanted_attunements = profile_table.attunements
		shaman.spiritlore.wanted_tether = profile_table.tether
	else
		return 0
	end
	return 1
end

function shaman.resetspirittables()
	shaman.spiritlore.attunements = {}
	shaman.spiritlore.bindings = {}
	shaman.spiritlore.tether = nil

	shaman.resetwantedtables()
end

function shaman.resetwantedtables()
	shaman.spiritlore.wanted_attunements = {}
	shaman.spiritlore.unwanted_attunements = {}
	shaman.spiritlore.wanted_bindings = {}
	shaman.spiritlore.unwanted_bindings = {}
end

function shaman.tetherandattune()
		if shaman.spiritlore.wanted_tether ~= nil and ((shaman.spiritlore.wanted_tether ~= shaman.spiritlore.tether and shaman.spiritlore.override_tether) or shaman.spiritlore.tether == nil or shaman.spiritlore.tether == "") then
			shaman.tether(shaman.spiritlore.wanted_tether)
		end
	
		if not table.is_empty(shaman.spiritlore.unwanted_attunements) then
			shaman.unattunespirits()
		end
		if not table.is_empty(shaman.spiritlore.wanted_attunements) then
			
			shaman.attunespirits()
		end
end

-- `sp help` -- THE ALIAS HAS CALLED THIS SINCE THE PROFILE SWITCHER SHIPPED AND IT DID NOT
-- EXIST (v4.7.281). `aliases/.../003_Profile_Switcher.lua` dispatches `shaman.help()`
-- UNGUARDED, so typing `sp help` threw "attempt to call field 'help' (a nil value)" every
-- time -- the same shape as the `ataxia.echo` calls fixed in this version, and found by the
-- same sweep: a namespace FIELD that is called but never assigned anywhere in the tree.
-- `tools/check_orphans.py` could see neither, because it only knows about globals defined by
-- INACTIVE scripts, not table fields that were never defined at all.
--
-- Written from the alias PATTERNS rather than from memory, so it lists what actually exists:
-- 003 (this dispatcher), 004 `sp create`, 005 `sp bash`, 001 `comm`, 002 `shaman profile save`.
function shaman.help()
  shecho("<gold>Spirit profiles<reset> -- <white>sp <command>")
  cecho("\n  <white>sp <name><reset>                    load a saved profile (the bare form)")
  cecho("\n  <white>sp list<reset>                      list saved profiles")
  cecho("\n  <white>sp save <name><reset>               save the CURRENT binds/attunes as <name>")
  cecho("\n  <white>sp delete <name><reset>             delete a saved profile")
  cecho("\n  <white>sp create <name> binds <a b c> attunes <a b c> tether <x><reset>")
  cecho("\n                                     build a profile explicitly")
  cecho("\n  <white>sp bash <jinx|swiftcurse|arius><reset>   set the bashing attack type")
  cecho("\n  <white>sp precommune <cmd><reset>          run <cmd> before COMMUNE")
  cecho("\n  <white>sp postcommune <cmd><reset>         run <cmd> after COMMUNE")
  cecho("\n  <white>sp slacken <combat> <hunt><reset>    store the bound combat set, then load the hunting set")
  cecho("\n  <white>sp enkindle<reset>                  swap to the stored set for 5 minutes (then no spirits for 5)")
  cecho("\n  <white>comm<reset>                         commune: unbind, bind, attune, tether")
  -- The one non-obvious constraint, and it decides real fights: three attune slots gate four
  -- Mnemosyne boons (Echoing Hydra/Arius, Full Mettle Alchemist/Aspar, Viridian Balm/Daina,
  -- Knight's Resolve/Garon), so a bashing profile can silently switch a claimed boon OFF.
  cecho("\n  <DimGrey>Three attune slots only -- and four Mnemosyne boons are dead without a"
    .. "\n  specific spirit attuned, so a profile switch can disable a boon you hold.\n")
end

function shaman.listspiritprofiles()
	cecho("\n<SeaGreen>(<white>Profile<SeaGreen>)"..string.rep(" ", 12).."<brown>(<white>Bindings<brown>)"..string.rep(" ", 25).."<orange>(<white>Attunes<orange>)"..string.rep(" ", 15).."<violet>(<white>Tether<violet>)\n")                  
	cecho("<DodgerBlue>"..string.rep("-", 90).."\n")
	table.sort(shaman.spiritlore.profiles)
	local bind, attune, tether = "", "", ""
	bind, attune = table.concat(shaman.spiritlore.bindings, ", "), table.concat(shaman.spiritlore.attunements, ", ")
	cecho("<firebrick>(Current): <NavajoWhite>[<DimGrey>"..bind.."<NavajoWhite>] "..string.rep(" ", 39-string.len(bind)).."<orange>[<DarkSlateGrey>"..attune.."<orange>]")
	cecho(string.rep(" ", 24-string.len(attune)).." <green>(<LightSkyBlue>"..(shaman.spiritlore.tether and shaman.spiritlore.tether or "None").."<green>)\n")
	cecho("<DodgerBlue>"..string.rep("-", 90).."\n")
	for profile_name, profile in spairs(shaman.spiritlore.profiles) do
		table.sort(profile.bindings)
		table.sort(profile.attunements)
		bind, attune = table.concat(profile.bindings, ", "), table.concat(profile.attunements, ", ")
		fg("green")
		echoLink("("..profile_name:title()..")", [[shaman.loadspiritprofile("]]..profile_name..[[")]], "Click to switch to this profile", true)
		resetFormat()
		cecho("<blue>:"..string.rep(" ", 8-string.len(profile_name)).."<sienna>["..bind.."] "..string.rep(" ", 39-string.len(bind)).."<DarkGoldenrod>["..attune.."]")
		if profile.tether ~= nil then
			cecho(string.rep(" ", 24-string.len(attune)).." <purple>(<NavajoWhite>"..profile.tether.."<purple>)\n")
		else
			cecho("\n")
		end
	end
	cecho("<DodgerBlue>"..string.rep("-", 90).."\n")
	send(" ")
end

function shaman.commune()
cmd_sep = ataxia.settings.separator



	if not shaman.spiritlore.commune then
		if svo ~= nil then
			svo.ignore.prone=true
		end
		send(shaman.settings.precommune..cmd_sep.."sit"..cmd_sep.."commune")
	end
end

function shaman.sortspirits()
	for i, binding in pairs(shaman.spiritlore.bindings) do
		if not table.contains(shaman.spiritlore.wanted_bindings, binding) then
			table.insert(shaman.spiritlore.unwanted_bindings, binding)
		elseif table.contains(shaman.spiritlore.wanted_bindings, binding) then
			table.remove(shaman.spiritlore.wanted_bindings, table.index_of(shaman.spiritlore.wanted_bindings, binding))
		end
	end 

	for i, spirit in pairs(shaman.spiritlore.attunements) do
		if not table.contains(shaman.spiritlore.wanted_attunements, spirit) then
			table.insert(shaman.spiritlore.unwanted_attunements, spirit)
		elseif table.contains(shaman.spiritlore.wanted_attunements, spirit) then
			local spirit_index = table.index_of(shaman.spiritlore.wanted_attunements, spirit)
			table.remove(shaman.spiritlore.wanted_attunements, spirit_index)
		end
	end

end

function shaman.unbindspirits()
	shecho("Unbinding <SkyBlue>"..table.concat(shaman.spiritlore.unwanted_bindings, "<reset>,<SkyBlue> ").."<reset>.")
	for i, binding in pairs(shaman.spiritlore.unwanted_bindings) do
		shaman.unbind(binding)
	end
end

function shaman.unattunespirits()
	shecho("Unattuning <firebrick>"..table.concat(shaman.spiritlore.unwanted_attunements, "<reset>,<firebrick> ").."<reset>.")
	for i, spirit in pairs(shaman.spiritlore.unwanted_attunements) do
		shaman.unattune(spirit)
	end
end

function shaman.bindspirits()
	if shaman.slackenInCommunion() then return end
	shecho("Binding <SkyBlue>"..table.concat(shaman.spiritlore.wanted_bindings, "<reset>,<SkyBlue> ").."<reset>.")
	send("spirit bind "..table.concat(shaman.spiritlore.wanted_bindings, " "), false)
end
	
function shaman.unbind(spirit)
	send("spirit unbind ".. spirit, false)
end

function shaman.boundspirit(spirit)
	if table.contains(shaman.spiritlore.wanted_bindings, spirit) then
		table.remove(shaman.spiritlore.wanted_bindings, table.index_of(shaman.spiritlore.wanted_bindings, spirit))
	end
	if not table.contains(shaman.spiritlore.bindings, spirit) then
		table.insert(shaman.spiritlore.bindings, spirit)
	end

	if table.is_empty(shaman.spiritlore.wanted_bindings) and shaman.spiritlore.autobind then
		send("stand", false)
	end
end

function shaman.attunespirits()
	shecho("Attuning <firebrick>"..table.concat(shaman.spiritlore.wanted_attunements, "<reset>,<firebrick> ").."<reset>.")
	for i, spirit in pairs(shaman.spiritlore.wanted_attunements) do
		shaman.attune(spirit)
	end
end
	
function shaman.attune(spirit)
	send("spirit attune ".. spirit, false)
end

function shaman.unattune(spirit)
	send("spirit unattune ".. spirit, false)
end

function shaman.unboundspirit(spirit)
	if table.contains(shaman.spiritlore.unwanted_bindings,spirit) then
		local spirit_index = table.index_of(shaman.spiritlore.unwanted_bindings, spirit)
		table.remove(shaman.spiritlore.unwanted_bindings, spirit_index)
	end
	if table.contains(shaman.spiritlore.bindings,spirit) then
		local spirit_index = table.index_of(shaman.spiritlore.bindings, spirit)
		table.remove(shaman.spiritlore.bindings, spirit_index)
	end

	if table.contains(shaman.spiritlore.attunements, spirit) then
		local spirit_index = table.index_of(shaman.spiritlore.attunements, spirit)
		table.remove(shaman.spiritlore.attunements, spirit_index)
	end

	if table.contains(shaman.spiritlore.unwanted_attunements, spirit) then
		local spirit_index = table.index_of(shaman.spiritlore.unwanted_attunements, spirit)
		table.remove(shaman.spiritlore.unwanted_attunements, spirit_index)
	end
end

function shaman.unattunedspirit(spirit)
	if table.contains(shaman.spiritlore.unwanted_attunements, spirit) then
		local spirit_index = table.index_of(shaman.spiritlore.unwanted_attunements, spirit)
		table.remove(shaman.spiritlore.unwanted_attunements, spirit_index)
	end
	if table.contains(shaman.spiritlore.attunements,spirit) then
		local spirit_index = table.index_of(shaman.spiritlore.attunements, spirit)
		table.remove(shaman.spiritlore.attunements, spirit_index)
	end
end

function shaman.attunedspirit(spirit)
	if table.contains(shaman.spiritlore.wanted_attunements, spirit) then
		local spirit_index = table.index_of(shaman.spiritlore.wanted_attunements, spirit)
		table.remove(shaman.spiritlore.wanted_attunements, spirit_index)
	end
	if not table.contains(shaman.spiritlore.attunements, spirit) then
		table.insert(shaman.spiritlore.attunements, spirit)
	end
end

function shaman.tether(spirit)
	if shaman.spiritlore.tether ~= spirit then
		shecho("Tethering ".. spirit ..".")
		if shaman.spiritlore.tether ~= nil and shaman.spiritlore.tether ~= "" then
			send("spirit untether ".. shaman.spiritlore.tether, false)
		end
		send("spirit tether "..spirit, false)
	else
		shecho(spirit.." is already tethered.")
	end
end

function shaman.tethered(spirit)
	shaman.spiritlore.tether = spirit
end

function shaman.bindcount()
	local c = 0
	for i, spirit in pairs(shaman.spiritlore.bindings) do
		c = c + 1
	end
	return c
end

-- THE STORED SECOND SET: SPIRIT SLACKEN and SPIRIT ENKINDLE (classlead #134, live). From the game's record
-- (kb/raw/abadmin/spiritlore_enkindle_3281.txt): in communion a bond can be slackened; it goes dormant and
-- keeps its attunement, and five slackened bonds fit beside five active ones, never of the same spirit.
-- ENKINDLE (3.60 s of equilibrium, 500 mana, 200 willpower) cuts every active bond and makes the slackened
-- ones active. After five minutes ALL bonds break, and there is no communion for five more minutes.
-- Nobody in our logs has used it: none of its rows is known, and neither is how SPIRIT BINDINGS lists a
-- slackened bond. So what we sent is all we know, and nothing here goes out unless it is typed.

-- Names without their case: the game prints Ri'Shen and our profiles hold Ri'shen.
local function has(list, spirit)
	for i, s in ipairs(list or {}) do
		if s:lower() == spirit:lower() then return i end
	end
	return nil
end

local function drop(list, spirit)
	local at = has(list, spirit)
	if at then table.remove(list, at) end
end

local function slackEcho(text)
	shecho("<firebrick>" .. text)
	return false
end

-- What `profile` holds that is not active now: "Marak (not bound), Teraile (not attuned)", or "".
local function notReady(profile)
	local out = {}
	for _, spirit in ipairs(profile.bindings or {}) do
		if not has(shaman.spiritlore.bindings, spirit) then out[#out + 1] = spirit .. " (not bound)" end
	end
	for _, spirit in ipairs(profile.attunements or {}) do
		if not has(shaman.spiritlore.attunements, spirit) then out[#out + 1] = spirit .. " (not attuned)" end
	end
	return table.concat(out, ", ")
end

-- `sp slacken <combat> <hunt>`: one communion that slackens the bound combat set and binds the hunting set.
function shaman.slackenProfile(names)
	local combat, hunt = tostring(names or ""):match("^%s*(%S+)%s+(%S+)%s*$")
	if not combat then return slackEcho("Usage: sp slacken <combat profile> <hunting profile>") end
	local set, nextSet = shaman.spiritlore.profiles[combat], shaman.spiritlore.profiles[hunt]
	if not set or not nextSet then
		return slackEcho("Profile '" .. (set and hunt or combat) .. "' not found (sp list).")
	end
	local missing = notReady(set)
	if missing ~= "" then
		return slackEcho("'" .. combat .. "' is not complete: " .. missing .. ". Load it first: sp " .. combat)
	end
	for _, spirit in ipairs(nextSet.bindings or {}) do
		if has(set.bindings, spirit) then
			return slackEcho(spirit .. " is in both sets: the same spirit cannot be slackened and active.")
		end
	end

	shaman.resetwantedtables()
	shaman.loadprofilesettings(hunt)
	shaman.sortspirits()
	-- The combat set is slackened, not unbound (trigger 382 unbinds what is in this table).
	for _, spirit in ipairs(set.bindings) do
		drop(shaman.spiritlore.unwanted_bindings, spirit)
		drop(shaman.spiritlore.unwanted_attunements, spirit)
	end
	ataxiaTemp = ataxiaTemp or {}
	ataxiaTemp.shamanSlackAsk = { name = combat, spirits = deepcopy(set.bindings) }
	shaman.spiritlore.autobind = true
	shecho("Storing '<green>" .. combat .. "<reset>' (slackened), then binding '<green>" .. hunt .. "<reset>'.")
	shaman.commune()
	return true
end

-- In communion (trigger 382, through bindspirits): true when a slacken was asked for. The record gives no
-- cost for SLACKEN, so each command waits its turn in the server's queue, and the binds come after them.
function shaman.slackenInCommunion()
	local ask = ataxiaTemp and ataxiaTemp.shamanSlackAsk
	if not ask then return false end
	ataxiaTemp.shamanSlackAsk = nil
	for _, spirit in ipairs(ask.spirits) do
		send("queue add eqbal spirit slacken " .. spirit, false)
		drop(shaman.spiritlore.bindings, spirit)
		drop(shaman.spiritlore.attunements, spirit)
	end
	if table.is_empty(shaman.spiritlore.wanted_bindings) then
		send("queue add eqbal stand", false)
	else
		send("queue add eqbal spirit bind " .. table.concat(shaman.spiritlore.wanted_bindings, " "), false)
	end
	ataxiaTemp.shamanSlack = ask
	shecho("Sent SPIRIT SLACKEN for " .. table.concat(ask.spirits, ", ")
		.. ". Check it with <white>spirit bindings<reset>; in an emergency: <white>sp enkindle<reset>")
	return true
end

-- `sp enkindle`. Without a stored set it would only cut the active bonds, and a second one after the first
-- would do the same, so those two are held and the plain command is named.
function shaman.enkindle()
	local slack = ataxiaTemp and ataxiaTemp.shamanSlack
	if not slack then
		return slackEcho("No stored set known this session, and ENKINDLE cuts every active bond. If you have one: spirit enkindle")
	end
	if slack.sentAt and (getEpoch() - slack.sentAt < 10 or notReady({ bindings = slack.spirits }) == "") then
		return slackEcho("ENKINDLE was sent already, and a second one would cut the new bonds. To send it all the same: spirit enkindle")
	end
	slack.sentAt = getEpoch()
	send("queue addclear free spirit enkindle", false)
	shecho("ENKINDLE: '<green>" .. slack.name .. "<reset>' for five minutes. Then all bonds break, and no communion for five more.")
	-- Its own rows are not known, so read the new bonds (the offense asks shaman.spiritisbound).
	tempTimer(8, function() send("spirit bindings", false) end)
	return true
end

-- A player attacks us, we are a Shaman, and a set is stored: name the command, once per attacker.
function shaman.onAttacked()
	local slack = ataxiaTemp and ataxiaTemp.shamanSlack
	if not slack or slack.sentAt or not (ataxia_isClass and ataxia_isClass("shaman")) then return end
	ataxia_boxEcho("SP ENKINDLE = " .. slack.name:upper() .. " SPIRITS, 5 MINUTES", "orange")
end

-- A global, not a field of `shaman`: shaman.save writes that table to disk.
if shamanAttackedHandler then killAnonymousEventHandler(shamanAttackedHandler) end
shamanAttackedHandler = registerAnonymousEventHandler("attacker class detected", "shaman.onAttacked")
