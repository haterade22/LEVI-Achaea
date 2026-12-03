--[[mudlet
type: script
name: Spirit Table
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


if shaman == nil then
	shaman = { settings = { precommune = "", postcommune = ""} }
end
--cmd_sep = ataxia.settings.separator or "::"
if shaman.spiritlore == nil then
	shaman.spiritlore = { 
		bindings = {}, 
		attunements = {}, 
		wanted_bindings = {}, 
		wanted_attunements = {}, 
		unwanted_bindings = {}, 
		unwanted_attunements = {}, 
		profiles = {},
		attunement_count = 0, 
		bind_count = 0,
		override_tether = false,
    bashType = "swiftcurse",
	}
	-- Later, and only for a Shaman: shecho and ataxia_isClass come from scripts that load after this one.
	tempTimer(1, function()
		if not (gmcp and ataxia_isClass and ataxia_isClass("shaman")) then return end
		shecho("Checking current spirit bindings.")
		send("spirit bindings")
	end)
end
