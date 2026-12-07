--[[mudlet
type: trigger
name: LDM List Start
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- LegendDeck Cards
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
- pattern: '^Name\s+Charges\s+Max Charges\s+Charge Timer\s*$'
  type: 1
]]--

-- The game ends this header row with 8 spaces (kb/raw/legenddeck/2026-12-07_ldeck_list.txt:4), so the
-- exact-line match (type 3) used until 2026-12-07 never fired and LDECK LIST never updated ldm.deck.
if ldm and ldm.deckStart then
    ldm.deckStart()
end
