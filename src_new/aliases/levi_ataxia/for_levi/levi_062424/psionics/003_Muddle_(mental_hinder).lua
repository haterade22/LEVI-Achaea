--[[mudlet
type: alias
name: Muddle (mental hinder)
hierarchy:
- Levi_Ataxia
- Classes
- Psion
- Psionics
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^pmud$
command: ''
packageName: ''
]]--

send("queue addclear freestand psi muddle " .. target)
