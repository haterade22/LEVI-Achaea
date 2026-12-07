--[[mudlet
type: alias
name: Seasone
hierarchy:
- Levi_Ataxia
- Ataxia
- Basher
- Configs
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^aconfig seasone$
command: ''
packageName: ''
]]--

-- Read by the Mnemosyne card layer (basher/010 ataxiaBasher_mnemLdeckPick, the Seasone row): off = that
-- layer never draws Seasone. Stored and never read until 2026-12-07.


if not ataxiaBasher.seasone then
	ataxiaBasher.seasone = true
	ataxiaEcho("Will use LDECK Seasone for 10 percent health elixir boost (Mnemosyne card layer, at the health of mnem cards seasone).")
else
	ataxiaBasher.seasone = false
	ataxiaEcho("Will NOT use LDECK Seasone for 10 percent health elixir boost (Mnemosyne card layer).")
end
ataxia_saveSettings(false)



    