--[[mudlet
type: trigger
name: Reave started
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Misc Tracking
- Warnings
- Warnings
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
- pattern: ^A sudden nausea and lightheadedness takes hold of your body, and you struggle to hold on to
  type: 1
]]--

-- With the name in it the row has more than 124 columns, so the game puts the name, or "under" too, on the next row. Then
-- the reaver is the Alchemist who hits us. Our Two Handed knight can stop it (003_Kill_Alarms). No log of ours has the row.
local who = line:match("under (%a+)'s assault") or (Algedonic and Algedonic.reaver and Algedonic.reaver())
ataxia_setWarning((who or "Somebody").." reaving you", 4)
if who and Algedonic and Algedonic.distractChannel then Algedonic.distractChannel(who) end