--[[mudlet
type: alias
name: Set Flee Threshold
hierarchy:
- Levi_Ataxia
- Ataxia
- Basher
- Configs
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^bash threshold (\d+)$
command: ''
packageName: ''
]]--

local pct = ataxiaBasher_setFleeHp(matches[2])
ataxiaEcho("The basher flees at <a_green>"..matches[2].." health<NavajoWhite>"..(pct and (" ("..pct.."% of your maximum)") or "").." and goes back in at 100%.")