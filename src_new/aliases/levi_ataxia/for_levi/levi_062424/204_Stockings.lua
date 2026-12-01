--[[mudlet
type: alias
name: Stockings
hierarchy:
- Levi_Ataxia
- General
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: '^stockings(?: (last|reset))?$'
command: ''
packageName: ''
]]--

-- `stockings`        -- running totals of every stocking opened, and the talisman pieces awarded
-- `stockings last`   -- what the last stocking gave
-- `stockings reset`  -- clear the totals (misc_scripts/035)
ataxiaStockings_show(matches[2] ~= "" and matches[2] or nil)
