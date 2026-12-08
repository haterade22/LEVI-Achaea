--[[mudlet
type: alias
name: Card Rules
hierarchy:
- Levi_Ataxia
- Ataxia
- Basher
- Configs
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^bash cards(?:\s+(\S+))?(?:\s+(.+))?$
command: ''
packageName: ''
]]--

-- The card and talisman rules (basher/019, 2026-12-07; kb/items/cards.json):
--   bash cards                        the rules, ON or OFF, and their state
--   bash cards <rule> on|off          jokers (ON at install); diamond, horn, mapecho (ON for the maintainer only);
--                                     deathscall, telar (OFF). The horn needs GROUP typed in the last 30 min.
--   bash cards matic|seasone|xylthus|covenant on|off   that card of the tower layer also outside the tower (OFF)
--   bash cards icosse on|off          Icosse in the tower when a big blow comes and no bloodshield is ready (OFF)
--   bash cards horntype <type>        the denizen type of the current target, for BLOW HORN AT <type>
--   bash cards diamondhp|diamondmp|diamondsession <n>
--   bash cards diamondreset           a new diamond: the count of cracks (10 in all) back to 0
--   bash cards verbose on|off         say every change of a rule's reason, not only the first of each
-- The jokers only draw when their card is at 0 charges and the joker holds one, so a player without those
-- cards never sees them draw.
ataxiaBasher_cardRulesCommand(matches[2], matches[3])
