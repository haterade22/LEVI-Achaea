--[[mudlet
type: trigger
name: Reflection Destroyed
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
- pattern: ^One of your reflections has been destroyed!
  type: 1
- pattern: ^.+ rages, seeing \w+ attack fall on your reflection
  type: 1
]]--

-- A blow took OUR reflection (user, 2026-12-03: "when someone takes out our reflection we need to highlight it
-- so we can track that in a spam of text"). CAPTURED, OURS (kb/raw/live/blind_empty_room_surge_2026-12-03.txt).
-- Display only: the reflection stand (basher/017) reads gmcp's Remove. Trigger 026 (all gone) has the same paint.
local function paintLine()
  if type(line) ~= "string" or not selectString then return end
  if selectString(line, 1) ~= -1 then
    fg("white"); bg("magenta"); setBold(true)
  end
  deselect(); resetFormat()
end
pcall(paintLine)
