--[[mudlet
type: alias
name: Tutorial
hierarchy:
- Levi_Ataxia
- Ataxia
- Config
- Toggles
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^(?:(?:levi|ataxia) tutorial|atut)(?: (.*))?$
command: ''
packageName: ''
]]--

-- `atut`, `levi tutorial` -- the walkthrough (misc_scripts/037_Tutorial; the lessons are the files after it).
--   atut                      the menu             atut next | back | again | start
--   atut <chapter> [number]   a page               atut sheet [chapter]   only the commands
--   atut remind <20-30>|on|off                     atut later | never
ataxiaTutorial.dispatch(matches[2] or "")
