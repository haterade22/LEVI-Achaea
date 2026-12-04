--[[mudlet
type: alias
name: Why
hierarchy:
- Levi_Ataxia
- For Levi
- levi_062424
- Configs
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
regex: ^why(?: (.+))?$
]]--

-- `why [n | <system> | on|off | main on|off | file on|off | echoes on|off | status]` -- the decision log
-- (misc_scripts/034): what the system chose, what it passed over, and why.
if ataxiaWhy and ataxiaWhy.command then
	ataxiaWhy.command(matches[2] or "")
else
	ataxiaEcho("The decision log is not loaded (misc_scripts/034).")
end
