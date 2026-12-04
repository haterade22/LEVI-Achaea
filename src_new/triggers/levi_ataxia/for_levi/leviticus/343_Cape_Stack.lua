--[[mudlet
type: trigger
name: Cape Stack
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Basher
- Bashing
- Basher Lines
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
- pattern: ^You feel a surge of energy course through your body as .+ feeds upon the lifeforce
  type: 1
]]--

-- The death cape fed on a kill. The whole line is 127 columns and reaches Mudlet in two rows (the live
-- buffer, 2026-12-04: "...feeds upon the lifeforce of your " then "fallen foe."), so the pattern ends at
-- an early phrase. Until then it ran to "fallen foe.$" and never matched, and neither did the old
-- DeathCape trigger (switched off, exact whole line): no kill was ever counted.
-- ONE OWNER of the kill: ataxiaCape (mnemosyne/021) stamps it, counts it, feeds the cape window and the
-- vital bar, and moves the boon screen's cape pick. No gag: it would cut the wrapped line in half.
if ataxiaCape and ataxiaCape.onKill then ataxiaCape.onKill() end
