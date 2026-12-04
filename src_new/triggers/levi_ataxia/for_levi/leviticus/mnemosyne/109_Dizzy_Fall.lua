--[[mudlet
type: trigger
name: Mnemosyne Dizzy Fall
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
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
- pattern: ^The ground seems to tilt and you fall with a thump
  type: 1
- pattern: ^The world spins dizzyingly around you and you sway upon
  type: 1
]]--

-- The second pattern (2026-12-04): the same failure from the saddle, "The world spins dizzyingly around you
-- and you sway upon a phantom donkey, before tumbling in a sprawl from your mount's back." then
-- "Balance used: 2.1s." and prone (kb/raw/live/fire_elementals_kite_death_2026-12-04.txt, OURS). It ran
-- when the Magi kite's queued mountjump fired. Matched on its first words: the line wraps.
-- WE ARE ON FOOT FROM THIS ROW (review 2026-12-04). The game prints "You lose purchase on <mount>."
-- one row LATER (raw file rows 142-143; trigger 736 sets the belief then), and the re-send below is
-- picked on THIS row: with the old belief it was a mountjump from no saddle. So the saddle row sets
-- the belief itself first; 736's line then changes nothing (ataxiaBasher_mountedSet is quiet unless it
-- changes).
if type(line) == "string" and line:find("sway upon", 1, true) and ataxiaBasher_mountedSet then
  ataxiaBasher_mountedSet(false, "thrown from the saddle")
end

-- DIZZINESS (v4.7.426, user 2026-10-15): the move failed, we fell prone and lost balance, but the exit
-- is fine. Dizziness can be uncurable, so this can happen on every step of a run. Let the explorer
-- re-send the move instead of condemning the exit. The logic is in ataxia.mnemosyne.onDizzyFall
-- (008), where the tests can see it.
if ataxia.mnemosyne and ataxia.mnemosyne.onDizzyFall then ataxia.mnemosyne.onDizzyFall() end
