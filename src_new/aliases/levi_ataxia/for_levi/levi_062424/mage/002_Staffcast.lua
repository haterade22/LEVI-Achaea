--[[mudlet
type: alias
name: Staffcast
hierarchy:
- Levi_Ataxia
- Classes
- Mage
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^stc$
command: ''
packageName: ''
]]--

-- The Magi wield rule (magi.wieldPrefix, levi_scripts/mage/004_Magi_Offense).
send("queue addclear freestand " .. (magi and magi.wieldPrefix and magi.wieldPrefix(ataxia.settings.separator) or "") .. "staffcast horripilation at " ..target)