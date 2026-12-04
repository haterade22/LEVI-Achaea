--[[mudlet
type: trigger
name: Burns Tracking
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Mage
- General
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
mFgColor: ''
mBgColor: ''
mSoundFile: ''
colorTriggerFgColor: ''
colorTriggerBgColor: ''
patterns:
- pattern: ^(\w+) bursts into flame as a fiery efreeti spins into \w+\.$
  type: 1
- pattern: ^The conflagration about (\w+) continues to rage, searing flesh from bone\.$
  type: 1
- pattern: ^The fires consuming (\w+) diminish somewhat\.$
  type: 1
]]--

local line = matches[1]

-- Efreeti burning
if line:find("fiery efreeti spins into") then
  local tgt = matches[2]
  -- xx's fire 3 hold and the efreeti reminder (mage/004 noteEfreeti, plan S). The line names no owner.
  if magi.offense.noteEfreeti then magi.offense.noteEfreeti(tgt) end
  if tgt == target then
    magi.offense.state.burns = math.min((magi.offense.state.burns or 0) + 1, 5)
    magi.offense.debugEcho("Efreeti burn -> burns:" .. magi.offense.state.burns)
    cecho(" <DimGrey>[<red>" .. magi.offense.state.burns .. "/5<DimGrey>]")
  end

-- Conflagrate ongoing
elseif line:find("conflagration about") then
  local tgt = matches[2]
  if tgt == target then
    magi.offense.state.conflagrated = true
    magi.offense.ptRelay(target .. ": Conflagrate ticking")
    magi.offense.debugEcho("Conflagrate ticking on " .. target)
  end

-- The firestorm that burns US ("The firestorm roars all about you...") is read by 004_Firestorm_tick.lua
-- (type 3, exact line). A third pattern here (type 0 with ^ and $) never matched, and its branch only echoed.

-- Burns diminishing (fires dying down on target)
-- The ONLY place a mending lowers the counter (v4.7.430): 391 used to lower it on the application
-- line just before this one, so one mending took two burns.
elseif line:find("fires consuming") then
  local tgt = matches[2]
  if tgt == target then
    -- Pharaus's fire path 2 (mage/004, v4.7.615): a mending on a burn while a limb is broken, before the
    -- conflagration, is a target that cures burns before limbs. Read before this line clears `conflagrated`.
    -- Only a mending counts: their body salve row just before this one (noteBurnCure).
    if magi.offense.noteBurnCure then magi.offense.noteBurnCure(tgt) end
    -- That body salve row was a mending, not a restoration: 393's torso cure for it is void (noteMendingRow).
    if magi.offense.noteMendingRow then magi.offense.noteMendingRow(tgt) end
    magi.offense.state.burns = math.max((magi.offense.state.burns or 0) - 1, 0)
    tburns = magi.offense.state.burns
    if magi.offense.state.burns == 0 then
      erAff("burning")
      magi.offense.state.conflagrated = false
    end
    magi.offense.debugEcho("Burns diminishing -> burns:" .. magi.offense.state.burns)
    cecho(" <DimGrey>[<red>" .. magi.offense.state.burns .. "/5<DimGrey>]")
  end
end
