--[[mudlet
type: alias
name: DEFORM
hierarchy:
- Levi_Ataxia
- Classes
- Earth Lord
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^for$
command: ''
packageName: ''
]]--

send("clearqueue all;forsake earth;wear scalemail;wield shield")
expandAlias("mconfig gallop true")
expandAlias("mi")
ataxia.settings.paused = false
