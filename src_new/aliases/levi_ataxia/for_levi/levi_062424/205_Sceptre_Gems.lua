--[[mudlet
type: alias
name: Sceptre Gems
hierarchy:
- Levi_Ataxia
- General
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: '^levi sceptre(?: (\w+))?$'
command: ''
packageName: ''
]]--

-- `levi sceptre`         -- what the Sceptre of Environments has, the gems you hold, and the plan
-- `levi sceptre insert`  -- put each gem into its own environment, up to six
-- `levi sceptre fill`    -- the same, then spare gems fill the environments that are short
-- `levi sceptre stop`    -- stop (misc_scripts/046). `sceptre` alone is the game's command.
ataxiaSceptre_command(matches[2])
