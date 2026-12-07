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
-- nil (never set) is ON, as basher/010 reads it, so the first use turns it OFF (review of 2026-12-07,
-- R3: `if not seasone` turned nil into true and said "Will use", so turning it off took two commands).

if ataxiaBasher.seasone == false then
	ataxiaBasher.seasone = true
	ataxiaEcho("Will use LDECK Seasone for 10 percent health elixir boost (Mnemosyne card layer, at the health of mnem cards seasone).")
else
	ataxiaBasher.seasone = false
	ataxiaEcho("Will NOT use LDECK Seasone for 10 percent health elixir boost (Mnemosyne card layer).")
end
ataxia_saveSettings(false)



    