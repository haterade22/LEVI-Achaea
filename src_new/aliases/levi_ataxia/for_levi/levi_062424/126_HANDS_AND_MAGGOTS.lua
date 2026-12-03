--[[mudlet
type: alias
name: HANDS AND MAGGOTS
hierarchy:
- Levi_Ataxia
- Classes
- Knight
- RUNIE
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^gm$
command: ''
packageName: ''
]]--

send("cq all;wield shield " .. ataxia_ownWeapon("longsword") .. ";summon infestation;tyranny")