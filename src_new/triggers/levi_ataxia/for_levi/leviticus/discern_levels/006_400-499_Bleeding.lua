--[[mudlet
type: trigger
name: 400-499 Bleeding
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
- pattern: ^You observe free-flowing blood streaming from (\w+)'s wounds.$
  type: 1
]]--

if not tAffs.bleed or (tAffs.bleed and tAffs.bleed < 450) then tAffs.bleed = 450 end

if tAffs.bleed > 500 and not ataxiaTemp.coagulateAff then
	tAffs.bleed = 480
	erAff("haemophilia")
end
cecho(" <white>[<red>"..tAffs.bleed.."<white>]")

tarAffed("haemophilia")
ataxiaTemp.coagulateAff = nil
-- The Blademaster finisher reads this band (005 onBleedingUpdate): under 700 BROKENSTAR is not ready. The band's
-- middle, not tAffs.bleed (which only ever rises here). Second review, 2026-12-08.
-- Only our target's reading counts: a DISCERN of a bystander must not clear our target's bleedingReady.
if blademaster and blademaster.onBleedingUpdate and isTargeted and isTargeted(matches[2]) then blademaster.onBleedingUpdate(450) end
