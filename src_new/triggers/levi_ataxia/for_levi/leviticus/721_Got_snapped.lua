--[[mudlet
type: trigger
name: Got snapped
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Curing Stuff
- Priority Management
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
- pattern: ^(\w+) snaps \w+ fingers in front of you.$
  type: 1
]]--

-- A Serpent's SNAP on us. Its suggestions fire about 3, 6.5 and 10 s later (18 SNAPs of four Serpents, 2026-11-01 logs:
-- the first at 2.9-3.1 s, the second at 5.9-7.1 s, the third at 9.0-11.0 s; .claude/classes/serpent.md, "the_chain_that_rides").
-- Hypochondria was one of them in 17 of the 18 (in the last it was up already), and it brings impatience by itself.
-- SSC cures it (priority 5, and Algedonic.AntiSerpent). This line only says what comes. The old body asked for a swap that
-- no longer exists.
ataxiaEcho("SNAPPED by " .. matches[2] .. ": suggestions fire in about 3, 6.5 and 10 s (mostly hypochondria: keep the tree for the impatience).")
