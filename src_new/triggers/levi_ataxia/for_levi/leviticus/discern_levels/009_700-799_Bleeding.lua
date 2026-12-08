--[[mudlet
type: trigger
name: 700-799 Bleeding
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Misc Tracking
- Discern Levels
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
- pattern: ^You observe heavy torrents of lifeblood spilling from (\w+)'s near-fatal wounds.$
  type: 1
]]--

if not tAffs.bleed or (tAffs.bleed and tAffs.bleed <750) then tAffs.bleed = 750 end

tarAffed("haemophilia")

cecho(" <white>[<red>"..tAffs.bleed.."<white>]")

ataxiaTemp.coagulateAff = nil

-- BM Brokenstar phase engine callback (700+ bleed = ready for brokenstar)
if blademaster and blademaster.onBleedingReady then blademaster.onBleedingReady() end
-- Only our target's reading counts: a DISCERN of a bystander must not clear our target's bleedingReady.
if blademaster and blademaster.onBleedingUpdate and isTargeted and isTargeted(matches[2]) then blademaster.onBleedingUpdate(tAffs.bleed) end