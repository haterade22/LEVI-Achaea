--[[mudlet
type: alias
name: Targeting
hierarchy:
- Levi_Ataxia
- Combat
- Combat Aliases
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^t (.+)$
command: ''
packageName: ''
]]--

local x = matches[2]
if type(x) == "string" then x = x:title() end

-- What a typed name means: ataxia_typedTarget (ataxia/016).
local typed = ataxia_typedTarget and ataxia_typedTarget(x) or "switch"
if typed == "friend" then
  ataxia_boxEcho(x:upper() .. " IS WITH US - type it again to attack", "white:a_darkred")
  return
end
switchTarget(x, typed == "same")

if tar_upper then killTrigger(tar_upper) end
tar_upper = tempTrigger(target, [[
  local c = 1
  while selectString("]] .. target .. [[",c) > -1 do
    fg("yellow")
    c = c + 1
  end
  resetFormat()
]])

if tar_lower then killTrigger(tar_lower) end
tar_lower = tempTrigger(target:lower(), [[
  local c = 1
  while selectString("]] .. target:lower() .. [[",c) > -1 do
    fg("yellow")
    c = c + 1
  end
  resetFormat()
]])
engaged = false
if partyrelay and ataxia_partyCallAllowed(target) then send("pt target: "..target) end



target = matches[2]:lower():title()


if gmcp.Char.Status.race == "Undead" then
send("ct target: "..target)
end

ataxiaNDB_Acquire(matches[2]:title(),false)