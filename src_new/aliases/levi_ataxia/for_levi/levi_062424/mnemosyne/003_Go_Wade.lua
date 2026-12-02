--[[mudlet
type: alias
name: Go Wade
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: '^go ?wade(?: (stop|go|status))?$'
command: ''
packageName: ''
]]--

-- `gowade`         -- buffs, coin, portal, wade (mnemosyne/019)
-- `gowade stop`    -- end the run; curing goes on again
-- `gowade go`      -- continue after the run stopped to ask
-- `gowade status`  -- the step, the coin's hour and its 24 h cooldown
ataxiaGoWade_command(matches[2] ~= "" and matches[2] or nil)
