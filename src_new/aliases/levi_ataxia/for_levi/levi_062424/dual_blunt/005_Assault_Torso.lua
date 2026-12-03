--[[mudlet
type: alias
name: Assault Torso
hierarchy:
- Levi_Ataxia
- Classes
- Knight
- Infernal
- Dual Blunt
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^att$
command: ''
packageName: ''
]]--

if (targreb == true or targshield == true) and tengage == false then
send("cq all|stand|unwield left|unwield right|"..ataxia_bluntWield("morningstar", "morningstar", "|").."|hyena slay " ..target.. " |hellforge invest " ..hellf.. " |fracture " .. target.. " |engage " ..target.. " |assess " ..target)
elseif (targreb == true or targshield == true) and tengage == true then
send("cq all|stand|unwield left|unwield right|"..ataxia_bluntWield("morningstar", "morningstar", "|").."|hyena slay " ..target.. " |hellforge invest " ..hellf.. " |fracture " .. target.. " |assess " ..target)

elseif tengage == false then
send("cq all|stand|"..ataxia_bluntWield("flail", "flail", "|").."|hyena slay " ..target.. " |hellforge invest " ..hellf.. " | assault " ..target.. " torso|assess " ..target.. " |engage " ..target)
elseif tengage == true then
send("cq all|stand|"..ataxia_bluntWield("flail", "flail", "|").."|hyena slay " ..target.. " |hellforge invest " ..hellf.. " | assault " ..target.. " torso|assess " ..target)
end
