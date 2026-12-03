--[[mudlet
type: alias
name: Toggle Ataxia's GUI
hierarchy:
- Levi_Ataxia
- Ataxia
- Config
- Toggles
attributes:
  isActive: 'no'
  isFolder: 'no'
regex: ^aconfig gui (on|off)$
command: ''
packageName: ''
]]--

if matches[2] == "on" then
  ataxiaEcho("Will use the GUI of The Book of Leviticus. Make sure no others are installed.")
  ataxia.usegui = true
else
  ataxiaEcho("Will no longer use the GUI of The Book of Leviticus.")
  ataxia.usegui = false
end
ataxiaEcho("Restarting Mudlet is required for this to update.")
ataxia_saveSettings(false)