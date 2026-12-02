--[[mudlet
type: trigger
name: Shield Broken By Another
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Remove Afflictions
- Other Things Fading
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
- pattern: '^\w+ razes \w+''s magical shield with'
  type: 1
- pattern: '^\w+ whirls .+ above \w+ head, before delivering a single terrible blow'
  type: 1
- pattern: '^The shadow of \w+ suddenly comes alive, leaping forward to hammer at the magical'
  type: 1
- pattern: '^The magical shield surrounding \w+ (?:suddenly shatters|is torn apart from within)'
  type: 1
- pattern: '^\w+ summons a blade of condensed air and shears cleanly through the magical'
  type: 1
- pattern: '^A massive, translucent hammer rises out of \w+''s tattoo and smashes'
  type: 1
]]--

-- Somebody else broke a magical shield. Only our own razes were read, so in a group our tracker kept the
-- shield that an ally had broken. 2026-12-02, 11:04: three of our five meteorites went at Xylarys's shield
-- after Agathon's hammer or Makaeyla's raze had broken it ("no wards are found to shatter").
--
-- Some lines are longer than one row (118 columns) and the name can be on the next row. So the patterns
-- are the opening words, and the name is read from the sentence so far (at most two more rows), as in
-- staffcast/002_Waterbond_on.
local SHAPES = {
  "razes (%w+)'s magical shield",
  "terrible blow to (%w+)'s magical shield",
  "magical shield surrounding (%w+)",
  "tattoo and smashes (%w+)'s magical shield",
}

local function read(text, left)
  for _, shape in ipairs(SHAPES) do
    local who = text:match(shape)
    if who then
      if type(target) == "string" and isTargeted(who) then
        erAff("shield")
        cecho(" <green>[SHIELD DOWN]")
      end
      return
    end
  end
  if left == 0 or text:match("%.%s*$") then return end
  tempLineTrigger(1, 1, function()
    read((text:gsub("%s+$", "")) .. " " .. (line:gsub("^%s+", "")), left - 1)
  end)
end

read(line, 2)
