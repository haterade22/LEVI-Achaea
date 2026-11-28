--[[mudlet
type: alias
name: Magi Reflection
hierarchy:
- Levi_Ataxia
- For Levi
- levi_062424
- Configs
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
regex: ^bash reflect(?:\s+(\w+))?(?:\s+(\d+))?$
]]--

-- `bash reflect [on|off|at <pct>|heal <pct>|floor <pct>|max <n>]` (basher/017, the Magi reflection
-- stand). A Magi taking too much damage from one denizen casts reflection at himself, holds the
-- attacks until a blow takes the reflection, attacks once, and casts again, until health is back.
local arg = (matches[2] or "status"):lower()
local n = tonumber(matches[3])
local function clamp(v, lo, hi) return math.max(lo, math.min(hi, math.floor(v))) end

if arg == "on" then
	ataxiaBasher.magiReflect = true
elseif arg == "off" then
	ataxiaBasher.magiReflect = false
	if ataxiaBasher_magiReflectStop then ataxiaBasher_magiReflectStop("turned off") end
elseif arg == "at" and n then
	ataxiaBasher.magiReflectAt = clamp(n, 10, 95)
elseif arg == "heal" and n then
	ataxiaBasher.magiReflectHeal = clamp(n, 30, 100)
elseif arg == "floor" and n then
	ataxiaBasher.magiReflectFloor = clamp(n, 0, 60)
elseif arg == "max" and n then
	ataxiaBasher.magiReflectMax = clamp(n, 1, 5)
elseif arg ~= "status" then
	ataxiaEcho("Unknown option '" .. arg .. "'.")
end

if arg ~= "status" and ataxia_saveSettings then ataxia_saveSettings() end

local c = ataxiaBasher_magiReflectCfg and ataxiaBasher_magiReflectCfg()
	or { on = ataxiaBasher.magiReflect ~= false, at = 50, heal = 80, floor = 15, max = 1 }
local phase = ataxiaBasher_magiReflectPhase and ataxiaBasher_magiReflectPhase()
ataxiaEcho("Magi reflection stand: " .. (c.on and "ON" or "OFF") .. ", starts at " .. c.at
	.. "% health, attacks normally again at " .. c.heal .. "%, gives up at " .. c.floor
	.. "%, at most " .. c.max .. " denizen(s) in the room." .. (phase and (" Now: " .. phase .. ".") or ""))
cecho("\n  <DimGrey>bash reflect on|off|at 10-95|heal 30-100|floor 0-60|max 1-5\n")
