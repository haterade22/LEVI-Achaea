--[[mudlet
type: alias
name: (LEVIBARS) Vital Bars
hierarchy:
- Levi_Ataxia
- Systems
- zGUI Redux
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^(?:levi|ataxia)bars(?: (.+))?$
command: ''
packageName: ''
]]--

ataxia.bars.dispatch(matches[2])
