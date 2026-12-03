--[[mudlet
type: script
name: add dem baddies
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- AzzysEnemyManagement
- Enemy Management
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--



function EnemyCity(person, city)
  if ataxiaNDB_getCitizenship(person) == city then table.insert(dembaddies.enemies, person) end
end

function SetAndReportEnemies()
  send("unenemy all")
  for i,d in ipairs(dembaddies.enemies) do
    enemystring = enemystring .. d .. ", "
    send("enemy "..d)
  end
  if ataxia_partyCallAllowed(nil) then send("pt Enemies"..enemystring) end
end