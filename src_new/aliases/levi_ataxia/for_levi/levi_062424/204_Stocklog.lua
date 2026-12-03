--[[mudlet
type: alias
name: Stocklog
hierarchy:
- Levi_Ataxia
- General
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: '^stocklog(?: (last|reset|extras|keep|extra|auto)(?: (.+))?)?$'
command: ''
packageName: ''
]]--

-- `stocklog`         -- running totals of every stocking opened, and the talisman pieces awarded
-- `stocklog last`    -- what the last stocking gave
-- `stocklog reset`   -- clear the totals (misc_scripts/035)
-- `stocklog extras`  -- the duplicates we hold and do not need, with ids (misc_scripts/045)
-- `stocklog keep <item>` / `extra <item>` / `auto <item>` -- more than one is fine / one is enough / no mark
-- Not `stockings`: that is a game command, and an alias of that name kept it from the game (v4.7.552).
local verb = matches[2] ~= "" and matches[2] or nil
if verb and verb ~= "last" and verb ~= "reset" then
  ataxiaDuplicates_command(verb, matches[3])
else
  ataxiaStockings_show(verb)
end
