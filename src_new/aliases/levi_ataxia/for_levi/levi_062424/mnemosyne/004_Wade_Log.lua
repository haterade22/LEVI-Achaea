--[[mudlet
type: alias
name: Wade Log
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
regex: ^wadelog(?: (.+))?$
]]--

-- `wadelog [report | advice | on | off]` -- the wade log (mnemosyne/020): what is recorded, and the
-- analysis that tools/wade_report.py made of it.
if ataxiaWades then
	ataxiaWades.command(matches[2] or "")
else
	ataxiaEcho("The wade log is not loaded (mnemosyne/020).")
end
