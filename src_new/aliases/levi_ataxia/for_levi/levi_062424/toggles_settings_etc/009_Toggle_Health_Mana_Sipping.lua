--[[mudlet
type: alias
name: Toggle Health/Mana Sipping
hierarchy:
- Levi_Ataxia
- Ataxia
- Config
- Toggles
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^hh$
command: ''
packageName: ''
]]--

-- Health or mana first for sipping. While a reaction of ours holds mana first (a Priest, mindravaged), this gives health
-- back and keeps the saved choice (Algedonic.sipToggle, v4.7.560).
Algedonic.sipToggle()
