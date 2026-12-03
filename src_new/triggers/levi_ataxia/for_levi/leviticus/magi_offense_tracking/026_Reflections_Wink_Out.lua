--[[mudlet
type: trigger
name: Reflections Wink Out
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
- pattern: All your reflections wink out of existence!
  type: 3
]]--

-- All OUR reflections are gone (kb/raw/live/reflection_attack_2026-11-28.txt: our own Stormbolt ended
-- one; other players' logs show it on a dispel). The line shown when a denizen's blow is absorbed is not
-- captured, so this counts as "it was used": the Magi reflection stand (basher/017) lets one attack go.
if ataxiaBasher_magiReflectionDown then ataxiaBasher_magiReflectionDown() end
-- Painted like a destroyed reflection (trigger 041; user, 2026-12-03).
local function paintLine()
  if type(line) ~= "string" or not selectString then return end
  if selectString(line, 1) ~= -1 then
    fg("white"); bg("magenta"); setBold(true)
  end
  deselect(); resetFormat()
end
pcall(paintLine)
