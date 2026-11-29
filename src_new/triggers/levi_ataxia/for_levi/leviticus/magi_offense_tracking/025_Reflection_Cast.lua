--[[mudlet
type: trigger
name: Reflection Cast
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Mage
- Magi Offense Tracking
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
mFgColor: ''
mBgColor: ''
mSoundFile: ''
colorTriggerFgColor: ''
colorTriggerBgColor: ''
patterns:
- pattern: You cast a spell of reflection over yourself.
  type: 3
]]--

-- OUR reflection is up (kb/raw/live/reflection_attack_2026-11-28.txt, the user's own client: the cast
-- line, then "Equilibrium used: 2.34s."). The Magi reflection stand (basher/017) holds the attacks
-- from here until the reflection is gone.
if ataxiaBasher_magiReflectionUp then ataxiaBasher_magiReflectionUp() end

-- Highlighted (user 2026-11-29: "Reflection highlight please"): black on gold. Display only, after the call
-- above; the colours differ from 022 (stormhammer), 024 (staffcast, cyan) and 032 (orange).
local function paintLine()
  if type(line) ~= "string" or not selectString then return end
  if selectString(line, 1) ~= -1 then
    fg("black"); bg("gold"); setBold(true)
  end
  deselect(); resetFormat()
end
pcall(paintLine)
