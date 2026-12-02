--[[mudlet
type: alias
name: Auto Epitomise
hierarchy:
- Levi_Ataxia
- Combat
- Combat Aliases
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^autoepi(?: (on|off))?$
command: ''
packageName: ''
]]--

-- `autoepi` toggles, `autoepi on|off` sets. EPITOMISE by itself when two or more people hit us and our
-- health is at 80% or less (misc_scripts/036_Group_Danger). On by default; saved as
-- ataxia.settings.autoEpitomise (nil = on, so no migration).
ataxia.settings = ataxia.settings or {}
local want = matches[2]
if want == "on" then
	ataxia.settings.autoEpitomise = true
elseif want == "off" then
	ataxia.settings.autoEpitomise = false
else
	ataxia.settings.autoEpitomise = ataxia.settings.autoEpitomise == false
end
if ataxia_saveSettings then ataxia_saveSettings() end
if ataxia.settings.autoEpitomise then
	ataxiaEcho("Auto EPITOMISE ON: 2 or more attackers and " .. ataxiaDanger.EPI_HEALTH .. "% health or less.")
else
	ataxiaEcho("Auto EPITOMISE OFF: `ep` is yours. The warning at " .. ataxiaDanger.WARN_HEALTH .. "% stays.")
end
