--[[mudlet
type: trigger
name: Hot Springs Heal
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
- pattern: ^Warmth floods your veins, lifting the pain that plagues you in body and mind\.
  type: 1
]]--

-- THE HOT SPRINGS HEAL LINE (Mnemosyne boon: "Casting bloodboil heals you for 25% of your maximum health and
-- restore 5% of your willpower. This effect has a 30 seconds cooldown before it can trigger again.").
-- INFERRED, not confirmed by the game: by its position and wording this is the heal line. CAPTURED, OURS
-- (kb/raw/live/bloodboil_miracle_hot_springs_2026-11-29.txt), the line comes after the cure lines of a
-- bloodboil with the Miracle and Hot Springs boons and before "Equilibrium used: 3.12s.":
--   Warmth floods your veins, lifting the pain that plagues you in body and mind.
-- Stamps the 30 s clock of ataxiaBasher_magiHotSpringsHeal (basher/001): hotSpringsHealAt outranks the
-- cast-line stamp bloodboilCastAt (curing_bals/006). Highlighted (user 2026-11-29): black on spring_green.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.hotSpringsHealAt = getEpoch()
local function paintLine()
  if type(line) ~= "string" or not selectString then return end
  if selectString(line, 1) ~= -1 then
    fg("black"); bg("spring_green"); setBold(true)
  end
  deselect(); resetFormat()
end
pcall(paintLine)
-- Hidden health (2026-12-04, basher/018): 25% of our maximum (the boon's text) goes onto the estimate.
if ataxia_hiddenHpHotSprings then pcall(ataxia_hiddenHpHotSprings) end
