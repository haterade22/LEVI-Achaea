--[[mudlet
type: trigger
name: Impaled
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Add Afflictions
- Classes Other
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
- pattern: ^You draw your blade back and plunge it deep into the body of (\w+) impaling \w+ to the hilt.$
  type: 1
- pattern: You cannot do that while your weapon remains deep in your victim's gut.
  type: 3
]]--

selectString(line,1)
fg("black")
bg("DodgerBlue")
if ataxia_isClass("runewarden") or ataxia_isClass("paladin") or ataxia_isClass("infernal") or ataxia_isClass("unnamable") then
  send("fury on")
end

tarAffed("impaled")

-- BM Brokenstar phase engine callback
if blademaster and blademaster.onImpaleSuccess then blademaster.onImpaleSuccess() end

disableTimer("Battlefury Perceive")

-- The party hears our impale (2026-12-08, the Two Handed group round `sr`, rw_2h/001): the target cannot walk
-- away. Only the plunge row names somebody (the second pattern is our refusal), only our target, party relay on.
-- The call goes out for EVERY class whose impale shows this line (Runewarden, Paladin, Infernal, Blademaster), not
-- only for `sr`: kept on purpose, because an impaled target helps every group (deep review, 2026-12-08).
-- Not in aeon, as combatQueue (003), and then it says why (as 429).
if matches[2] and isTargeted(matches[2]) and partyrelay then
  if ataxia and ataxia.afflictions and ataxia.afflictions.aeon then
    ataxiaEcho("pt " .. matches[2] .. ": impaled not called -- we are in aeon.")
  elseif ataxia_partyCallAllowed(matches[2]) then
    send("pt " .. matches[2] .. ": impaled")
  end
end
