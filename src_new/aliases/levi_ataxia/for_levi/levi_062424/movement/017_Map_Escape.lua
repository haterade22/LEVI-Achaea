--[[mudlet
type: alias
name: Map Escape
hierarchy:
- Levi_Ataxia
- General
- Movement
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^lvmap(?: (\w+))?$
command: ''
packageName: ''
]]--

-- The crumpled map (TALISMAN INFO KHALAS), by hand only (the maintainer, 2026-12-01): UNFURL MAP, then TOUCH
-- the place 4 s later. `lvmap <place>` also keeps the place for the next time; `lvmap` uses it.
-- basher/019 ataxia_mapEscape.
ataxia_mapEscape(matches[2])
