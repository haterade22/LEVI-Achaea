--[[mudlet
type: alias
name: PutGoldAway
hierarchy:
- Levi_Ataxia
- General
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^pgp$
command: ''
packageName: ''
]]--

send("put gold in " .. (ataxia_isMaintainer() and "tophat" or ataxia_goldPack()))