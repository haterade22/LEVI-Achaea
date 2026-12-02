--[[mudlet
type: alias
name: Toggle Footwork Flourish
hierarchy:
- Levi_Ataxia
- Ataxia
- Config
- Bard
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^bashflourish(?:\s+(on|off|always))?$
command: ''
packageName: ''
]]--

-- `bashflourish [on|off|always]` -- BLADE FLOURISH at every return to FRONT (front -> back, skipping the side
-- hits), boon or no boon. ON (the default since v4.7.312) does it only when it pays: the cycle of the GAME's tempo
-- line and the bonus of a back hit decide (ataxiaBasher_bardFootworkFlourishPays). ALWAYS does it at every return to
-- front. OFF leaves flourish to the Deadly Flourish boon alone. See .claude/classes/bard.md, "Tempo: the numbers".
if not ataxia_isClass("bard") then
	ataxiaEcho("Class is not currently bard.")
	return
end

ataxia.bardStuff = ataxia.bardStuff or {}
local arg = matches[2]
if arg == "on" then
	ataxia.bardStuff.footworkFlourish = true
elseif arg == "off" then
	ataxia.bardStuff.footworkFlourish = false
elseif arg == "always" then
	ataxia.bardStuff.footworkFlourish = "always"
else
	ataxia.bardStuff.footworkFlourish = not ataxia.bardStuff.footworkFlourish
end
local mode = ataxia.bardStuff.footworkFlourish
local stance = (type(bardtempostance) == "string" and bardtempostance ~= "") and bardtempostance or "none"
local bonus, from = ataxiaBasher_bardBackBonus()
local alone, flourish = ataxiaBasher_bardDanceRates(stance, bonus)
if mode == "always" then
	ataxiaEcho("Footwork flourish <green>ALWAYS<reset>: BLADE FLOURISH at every return to front, whatever the tempo.")
elseif mode then
	ataxiaEcho("Footwork flourish <green>ON<reset>: BLADE FLOURISH at a return to front when it pays. Now it " .. (ataxiaBasher_bardFootworkFlourishPays() and "<green>pays<reset>." or "<red>does not pay<reset>."))
else
	ataxiaEcho("Footwork flourish <red>OFF<reset>: flourish only for the Deadly Flourish boon.")
end
if alone then
	ataxiaEcho(string.format("Tempo %s, back bonus %d%% (%s): damage for each balance %.2f alone, %.2f with flourish.", stance, math.floor(bonus * 100 + 0.5), from, alone, flourish))
else
	ataxiaEcho(string.format("No tempo line from the game yet. Back bonus %d%% (%s).", math.floor(bonus * 100 + 0.5), from))
end
ataxia_saveSettings(false)
