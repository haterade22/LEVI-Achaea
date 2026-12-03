--[[mudlet
type: alias
name: Serpent Hypnosis Rider
hierarchy:
- Levi_Ataxia
- Classes
- Serpent
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^srhypno(?: (on|off))?$
command: ''
packageName: ''
]]--

-- `srhypno` shows if the hypnosis chain rides on the DSTABs of zz and vv; `srhypno on|off` sets it
-- (serpent/002, getEqAction). For this session: it is on after a load.
if not (serpent and serpent.config and serpent.hypnosis) then
  cecho("\n<red>srhypno: the Serpent offence is not loaded.")
  return
end
local want = matches[2]
if want == "on" then
  serpent.config.hypnosisRider = true
elseif want == "off" then
  -- The chain that runs stops too. Not the one of the hypnosis modes (xx, ekhyp): they are their own choice.
  serpent.hypnosis.stopRider()
end
cecho("\n<white>Serpent hypnosis chain (hypochondria) in zz and vv: "
  .. (serpent.config.hypnosisRider == false and "<red>OFF" or "<green>ON")
  .. "<white>. HYPNOTISE, SUGGEST, SEAL and SNAP each go with a dstab or a flay. An impulse that is ready goes first.")
