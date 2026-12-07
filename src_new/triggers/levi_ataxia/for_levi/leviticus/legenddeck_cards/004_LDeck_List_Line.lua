--[[mudlet
type: trigger
name: LDM List Line
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- LegendDeck Cards
attributes:
  isActive: 'no'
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
- pattern: ^(\S+)\s+(\d+)\s+(\d+)\s+(\S.*)$
  type: 1
]]--

-- The last column (Charge Timer) takes any text: every row of the census reads 0, and no capture shows
-- how a running timer is printed. A spent card is the row with one, so its charges must still be read;
-- ldm.deckLine turns a timer that is not a number into 0.
if ldm and ldm.deckLine then
    ldm.deckLine(matches[2], matches[3], matches[4], matches[5])
end
