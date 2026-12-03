--[[mudlet
type: alias
name: AVALANCHE
hierarchy:
- Levi_Ataxia
- Classes
- Earth Lord
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^av$
command: ''
packageName: ''
]]--

-- The quake first when they stand and our shape is full.
if shape == 4 and not haveAff("prone") then
send("queue addclear free manifest quake;manifest avalanche "..target)
else
send("queue addclear free manifest avalanche "..target)
end
