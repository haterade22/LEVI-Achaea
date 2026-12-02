--[[mudlet
type: trigger
name: Epitome
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
attributes:
  isActive: 'yes'
  isFolder: 'no'
  isTempTrigger: 'no'
  isMultiline: 'no'
  isPerlSlashGOption: 'no'
  isColorizerTrigger: 'no'
  isFilterTrigger: 'no'
  isSoundTrigger: 'no'
  isColorTrigger: 'no'
  isColorTriggerFg: 'no'
  isColorTriggerBg: 'no'
triggerType: 0
conditonLineDelta: 0
mStayOpen: 0
mCommand: ''
packageName: ''
mFgColor: '#ff0000'
mBgColor: '#ffff00'
mSoundFile: ''
colorTriggerFgColor: '#000000'
colorTriggerBgColor: '#000000'
patterns:
- pattern: ^(\w+) moves with the grace of the wind, \w+ stance the epitome of perfection beneath the flurry of blows\.$
  type: 1
- pattern: ^(\w+) no longer moves with such sublime alacrity\.$
  type: 1
]]--

-- v4.7.382: `epitomiser` was never assigned, so this threw on every Epitomise. 314_Epitome
-- matched the same line and is now disabled, so the alert and party tell go out once.
local epitomiser = matches[2]

-- One of ours is safe for 9 s, and that is no reason to switch targets. On 2026-12-02 we told the party
-- "Aegoth used EPITOMISE - switch targets" about our own side.
if ataxia_isFriend and ataxia_isFriend(epitomiser) then return end

local function ended()
  if ataxiaTemp.epitomiseTimer then killTimer(ataxiaTemp.epitomiseTimer) end
  ataxiaTemp.epitomiseTimer, ataxiaTemp.epitomiser = nil, nil
  ataxia_boxEcho("EPITOMISE ENDED - " .. epitomiser:upper(), "green:a_darkgreen")
end

-- The game's own end line. The clock below is for a person who is out of sight then.
if matches[1]:find("no longer", 1, true) then
  if ataxiaTemp.epitomiser == epitomiser then ended() end
  return
end

selectString(line, 1)
fg("orange_red")
setBold(true)
resetFormat()

-- 9 s (the game's record, avoidance_epitomise_3261.txt; Xylarys 8.6 s, 2026-12-02). It said 6 s, so the box
-- called the attack back 2 to 3 s too early. It avoids weapon attacks; no Magi spell of either side was
-- avoided in the two fights, so a Magi stays on the target.
ataxia_boxEcho("EPITOMISE - " .. epitomiser:upper() .. (ataxia_isClass and ataxia_isClass("magi")
  and " - weapons miss for 9 s, spells land" or " - SWITCH TARGETS (9s)"), "NavajoWhite:a_darkmagenta")
if ataxia_partyCallAllowed(target) then send("pt " .. epitomiser .. " used EPITOMISE - weapon attacks miss for 9 seconds!") end

if ataxiaTemp.epitomiseTimer then killTimer(ataxiaTemp.epitomiseTimer) end
ataxiaTemp.epitomiser = epitomiser
ataxiaTemp.epitomiseTimer = tempTimer(9, ended)
