--[[mudlet
type: trigger
name: mangled
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- slc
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
- pattern: ^Your (.*) is greatly damaged from the beating.$
  type: 1
]]--

-- LEVEL-2 BREAK ("mangled"): the same path as its level-1 sibling (038_Limb_Broken_L1).
local limb = matches[2]

if selfLimbDamage and selfLimbDamage[limb] then
	if ataxia_clearLimbDamage then ataxia_clearLimbDamage(limb) end
	selfLimbDamage[limb].threshold = "broken"
	raiseEvent("self limb threshold", limb, "broken", 0)
end
