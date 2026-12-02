--[[mudlet
type: trigger
name: Magi Class Grab
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Curing Stuff
- Priority Management
- Determine Class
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
- pattern: ^(\w+) weaves .+ in a complex pattern and
  type: 1
- pattern: ^(\w+) lifts .+ to point at you and unleashes
  type: 1
- pattern: ^The air thrums about (\w+) as \w+ weaves Elemental
  type: 1
- pattern: ^(\w+) weaves .+ and a torrent of
  type: 1
- pattern: ^(\w+) forms a lash of fire
  type: 1
- pattern: ^(\w+) touches a crystal pylon, and a loud vibration rings out
  type: 1
- pattern: ^A crystal pylon vibrates at the command of (\w+)
  type: 1
- pattern: ^(\w+) hurls a bolt of .+ at you
  type: 1
- pattern: ^(\w+) clicks \w+ fingers and a bolt of lightning strikes from the air in a fulminous flash
  type: 1
- pattern: ^(\w+) weaves fire and water as \w+ directs? \w+ arcane might against
  type: 1
- pattern: ^(\w+) sweeps .+ over \w+ head and a great wind rises
  type: 1
- pattern: ^(\w+) points .+ at you, and an intangible wave
  type: 1
- pattern: ^(\w+) weaves earth into a pebble and sends it hurtling into
  type: 1
- pattern: ^A wave of heat rolls over you from the direction of (\w+),
  type: 1
- pattern: ^The temperance defence which protects you burns away at the will of (\w+)
  type: 1
]]--

-- The last seven lines: Haeron (Magi) in the two group fights of 2026-12-02. The trigger named none of
-- them, so in the second fight it saw 6 of about 22 enemy attacks, and with them no second attacker.
-- A line about another person ("... arcane might against Agathon") names the class and is no hit on us:
-- classDetect.noteHit counts a row only when it says "you".
classDetect.setAttackerClass(matches[2], "Magi")
