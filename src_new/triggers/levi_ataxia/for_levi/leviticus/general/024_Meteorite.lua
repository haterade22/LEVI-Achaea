--[[mudlet
type: trigger
name: Meteorite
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
- pattern: ^A meteorite smashes through the translucent shield surrounding (\w+) in an explosion
  type: 1
- pattern: ^A flaming meteorite smashes through the magical shield surrounding (\w+) in an explosion
  type: 1
- pattern: ^A frozen meteorite smashes through the magical shield surrounding (\w+) in an explosion
  type: 1
- pattern: You sense your arcane work unravel as no wards are found to shatter.
  type: 0
- pattern: ^You gesture imperiously towards (\w+), casting forth your arcane will to bring forth an? \w+ meteorite
  type: 1
]]--

-- The game's record (kb/raw/abadmin/elementalism_meteorite_3273.txt): it comes down later, and only a shield that
-- is up THEN breaks. "Flaming: a level of the ablaze affliction. Frozen: a level of freeze. Pure: a random broken
-- limb." The afflictions at the cast itself are the resonance's, and have their own rows (022).

-- The landing rows have 122 to 128 columns with a name of seven letters, so the game wraps them: the patterns stop
-- before that. Until v4.7.563 they wanted the whole row, and the pure one can never have matched.
local line = matches[1]

-- The cast: note who it is for. The seconds are past the wrap for some names; our rounds all say 4.
if line:find("You gesture imperiously", 1, true) then
  magi.offense.meteorCast(matches[2], tonumber(((_G.line or ""):match("in the next (%d+) seconds"))))
  return
end
if not line:find("no wards are found", 1, true) then magi.offense.meteorLanded(matches[2]) end

-- Flaming meteorite — shield stripped + burning applied
if line:find("flaming meteorite") then
  local tgt = matches[2]
  if tgt == target then
    erAff("shield")
    tarAffed("burning")
    magi.offense.state.burns = math.min((magi.offense.state.burns or 0) + 1, 5)
    tburns = magi.offense.state.burns
    magi.offense.ptRelay(target .. ": Meteorite Flaming (shield stripped + burning)")
    magi.offense.debugEcho("Meteorite flaming -> shield stripped + burns:" .. magi.offense.state.burns)
    raiseEvent("offense update")
  end

-- Frozen meteorite — shield stripped + one level of freeze. This recorded "frozen" for every level.
elseif line:find("frozen meteorite") then
  local tgt = matches[2]
  if tgt == target then
    erAff("shield")
    local gave = magi.offense.freezeLevel()
    magi.offense.ptRelay(target .. ": Meteorite Frozen (shield stripped + " .. gave .. ")")
    magi.offense.debugEcho("Meteorite frozen -> shield stripped + " .. gave)
    raiseEvent("offense update")
  end

-- Pure/standard meteorite — shield stripped + one broken limb. The row does not say which limb, and a guess is
-- wrong three times in four, so the tracker records none.
elseif line:find("^A meteorite") then
  local tgt = matches[2]
  if tgt == target then
    erAff("shield")
    magi.offense.ptRelay(target .. ": Meteorite Pure (shield stripped + one broken limb)")
    magi.offense.debugEcho("Meteorite pure -> shield stripped")
    raiseEvent("offense update")
  end

-- No wards found: the one this meteorite was for has no shield. The row names nobody (meteorLanded). With no
-- cast noted (a reload in between) we take it for our target, as before.
else
  local who = magi.offense.meteorLanded()
  if who and who ~= target then
    magi.offense.debugEcho("Meteorite: no shield on " .. who .. ", who is not our target now")
    return
  end
  magi.offense.debugEcho("Meteorite: no shield found on target")
  erAff("shield")
  raiseEvent("offense update")
end
