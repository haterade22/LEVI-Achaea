--[[mudlet
type: alias
name: Psi Blast (Need three mentals and unwoven mind)
hierarchy:
- Levi_Ataxia
- Classes
- Psion
- Psionics
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^pbl$
command: ''
packageName: ''
]]--

send("queue addclear freestand psi blast " .. target)
