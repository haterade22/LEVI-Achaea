--[[mudlet
type: trigger
name: LDM Draw Success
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
- pattern: ^(?:As y|Y)ou draw forth a card depicting (.+) from your deck
  type: 1
]]--

--[[
    OUR draw of a card (CONFLICTS #91, 2026-12-07). Until then this waited for "You draw forth the
    power of X", a line no log holds, so ldm.onDraw never ran. The game's lines, ANOTHER PLAYER
    (kb/raw/logs/2026-11-01_unknown_earthlord-vs-blademaster_loss_OwkA-G99.txt:2, :19):
      As you draw forth a card depicting Seasone, the Industrious from your deck, your heart begins to race.
      You draw forth a card depicting the Black Boar from your deck, displaying it for all to see.
    The subject is "you": a groupmate's draw reads "<name> draws forth a card depicting ..."
    (kb/raw/logs/ours/2026-11-03_102828_Harkon.log:6155) and does not match. The capture is the
    card's FULL name, so ldm.matchFullName gives the deck key. ldm.onDraw counts a charge down and
    confirms the card layer's pick; the charge line that follows (001) then sets the game's count.
]]--

if not (ldm and ldm.onDraw and ldm.matchFullName) then return end

local cardKey = ldm.matchFullName(matches[2])
if cardKey then
    ldm.onDraw(cardKey)
end
