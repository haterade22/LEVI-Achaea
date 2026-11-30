--[[mudlet
type: alias
name: Transfix
hierarchy:
- Levi_Ataxia
- Classes
- Mage
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^tr$
command: ''
packageName: ''
]]--

-- The Magi wield rule (magi.wieldPrefix, levi_scripts/mage/004_Magi_Offense).
send("queue addclear freestand " .. (magi and magi.wieldPrefix and magi.wieldPrefix(ataxia.settings.separator) or "") .. "cast transfix " ..target)