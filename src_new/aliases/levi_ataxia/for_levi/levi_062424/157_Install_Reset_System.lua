--[[mudlet
type: alias
name: Install/Reset System
hierarchy:
- Levi_Ataxia
- Ataxia
- Config
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^atinstall$
command: ''
packageName: ''
]]--

if not installSystem then
	installSystem = tempTimer(5, [[
		ataxiaEcho("System installation aborted.")
		installSystem = nil
	]])
	ataxiaEcho("This resets your settings to the defaults: defence profiles, weapons, artefacts, sipping. If you want that, type atinstall again within 5 seconds.")
else
	killTimer(installSystem)
	installSystem = nil -- or the next `atinstall` runs with no question (v4.7.568)
	ataxia_installSystem()
end

ataxia_saveSettings(false)
