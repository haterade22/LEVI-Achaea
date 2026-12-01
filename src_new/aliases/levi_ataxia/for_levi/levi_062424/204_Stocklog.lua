--[[mudlet
type: alias
name: Stocklog
hierarchy:
- Levi_Ataxia
- General
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: '^stocklog(?: (last|reset))?$'
command: ''
packageName: ''
]]--

-- `stocklog`         -- running totals of every stocking opened, and the talisman pieces awarded
-- `stocklog last`    -- what the last stocking gave
-- `stocklog reset`   -- clear the totals (misc_scripts/035)
-- Not `stockings`: that is a game command, and an alias of that name kept it from the game (v4.7.552).
ataxiaStockings_show(matches[2] ~= "" and matches[2] or nil)
