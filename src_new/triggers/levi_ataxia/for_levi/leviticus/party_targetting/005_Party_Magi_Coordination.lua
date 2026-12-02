--[[mudlet
type: trigger
name: Party Magi Coordination
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- PARTY TARGETTING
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
- pattern: ^\(Party\): (\w+) says, "Staffcast: (\w+)[.!]?"$
  type: 1
- pattern: ^\(Party\): (\w+) says, "(\w+): [Tt]ransfixed?[.!]?"$
  type: 1
- pattern: ^\(Party\): (\w+) says, "(\w+): TRANSFIXED[.!]?"$
  type: 1
- pattern: ^\(Party\): (\w+) says, "(\w+): [Uu]nblind[.!]?"$
  type: 1
]]--

-- Gate: only when playing Magi
if gmcp.Char.Status.class ~= "Magi" then return end
-- Don't react to our own callouts. gmcp.Char.Name is an object {name, fullname};
-- compare against the .name string (matching a name string vs the whole table never
-- matched, so this self-guard never fired).
if matches[2] == gmcp.Char.Name.name then return end

local tgt = matches[3]

-- 2026-12-02. This reaction is the stream of staffcasts, one per 1.57 s, that won Boulden and Grounde in
-- the second fight, so it stays. Two faults went: it attacked whoever the call named, also one of us, and
-- `addclearfull` emptied every queue: at 11:04:28 it deleted the bloodboil that was to cure us.
if ataxia_isFriend and ataxia_isFriend(tgt) then return end

if matches[1]:lower():find("unblind") then
  send("queue addclear freestand cast transfix " .. tgt)
else
  -- Staffcast call or Transfixed call
  send("queue addclear freestand staffcast horripilation at " .. tgt)
end
