--[[mudlet
type: alias
name: Bash Round
hierarchy:
- Levi_Ataxia
- Ataxia
- Basher
- Configs
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^aconfig bashround(?: (alias|raw))?$
command: ''
packageName: ''
]]--

-- `aconfig bashround`        -- show the setting for this class.
-- `aconfig bashround alias`  -- send the basher's round as one server alias, `lvbash` (ataxia/003, stage A of
--                               docs/plans/alias-bash-round.md). No fight has tested it yet.
-- `aconfig bashround raw`    -- send the round as before. This is the default.
ataxiaBasher_bashRoundCommand(matches[2])
