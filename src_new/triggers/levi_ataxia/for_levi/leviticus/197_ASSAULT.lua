--[[mudlet
type: trigger
name: ASSAULT
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Runie
- DWB
- Dual Blunt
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
- pattern: ^Whirling both of your weapons above your head, you unleash a vicious assault at the (.+) of (\w+).$
  type: 1
]]--

local limb = matches[2]
local tar = matches[3]

if isTargeted(tar) then
  -- Initialize if needed
  if not lb[tar] then lb[tar] = { hits = {} } end
  if not lb[tar].hits then lb[tar].hits = {} end
  lb[tar].hits[limb] = lb[tar].hits[limb] or 0

  -- AB ASSAULT (kb/raw/abadmin/weaponmastery_assault_2102.txt): the head goes up one full damage
  -- level. The torso does not: it takes cracked ribs, 2 with no trauma, 3 with mild, 4 with serious.
  if limb == "head" then
    lb[tar].hits[limb] = lb[tar].hits[limb] + 100
    if lb[tar].hits[limb] >= 200 then
      tarAffed("concussion")
    elseif lb[tar].hits[limb] >= 100 then
      tarAffed("damagedhead")
    end
  elseif limb == "torso" then
    local hits = lb[tar].hits[limb]
    local ribs = 2
    if hits >= 200 or haveAff("serioustrauma") then
      ribs = 4
    elseif hits >= 100 or haveAff("mildtrauma") then
      ribs = 3
    end
    if not ataxiaTemp.fractures then
      ataxiaTemp.fractures = { skullfractures = 0, wristfractures = 0, torntendons = 0, crackedribs = 0 }
    end
    ataxiaTemp.fractures.crackedribs = (ataxiaTemp.fractures.crackedribs or 0) + ribs
  end
end
