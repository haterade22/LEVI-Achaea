--[[mudlet
type: trigger
name: Battlefury Upset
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
- pattern: ^Dropping into a low crouch, you expertly tangle (.+) with the legs of (\w+), sending (\w+) sprawling\.$
  type: 1
]]--

-- Our BATTLEFURY UPSET. matches[3] is the one it put down (matches[4] is the pronoun). ONE pattern (2026-12-08): a
-- second one, "tangle a (.+) with", matched every line this one matches ("a bastard sword"). Mudlet runs the script
-- for each pattern of a trigger that matches (as we read its TTrigger::match; no log of ours shows it), so the party
-- call could go out twice. This one takes every line the other took, with the same captures. Only our target is
-- marked prone, and with party relay on the party hears it in the shape of the Monk's call (calls/001):
-- "pt <name>: prone" (2026-12-08, the Two Handed group round `sr`, rw_2h/001).
-- ALWAYS ON (2026-12-08, deep review): it lived in "Affs Post Queue - Gated", which is off until a "[System]: Running
-- queued ... command" line and off again at the next prompt. `sr` queues only the first command of its `;` chain, so
-- UPSET goes raw and its line can come after a prompt, with that folder off. The line ("you expertly tangle") is ours
-- alone, so it needs no gate: it sits in "Classes Other" beside the impale (552). test_rw2h_group checks the folder.
if isTargeted(matches[3]) then
  tarAffed("prone")
  if partyrelay and ataxia_partyCallAllowed(matches[3]) then send("pt " .. matches[3] .. ": prone") end
end
