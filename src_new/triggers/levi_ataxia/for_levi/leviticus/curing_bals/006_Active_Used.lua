--[[mudlet
type: trigger
name: Active Used
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Curing Stuff
- Curing Bals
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
- pattern: Directing the energy of salt, you surround yourself with a primal aura, purging yourself of ailments.
  type: 3
- pattern: You inhale deeply, purging yourself of your asthmatic condition.
  type: 3
- pattern: You let out a great keening, and cast the impurities from your form.
  type: 3
- pattern: You press the Fool tarot to your forehead.
  type: 3
- pattern: Focusing inward, you purge your body of afflictions.
  type: 3
- pattern: You feel a soothing warmth filling your extremities.
  type: 3
- pattern: You accelerate your body's ability to purge afflictions a thousandfold.
  type: 3
- pattern: You summon spirits of fire to burn off that which afflicts you.
  type: 3
- pattern: You summon up the magma that courses beneath your outer layers, sending it forth in an eruption to drive out that
    which taints your perfect form.
  type: 3
]]--

ataxiaTemp.activeCureUsed = true

-- The Magi's own bloodboil (the first-person cast line, CAPTURED: kb/raw/live/bloodboil_miracle_hot_springs_2026-11-29.txt)
-- is also the clock of the Hot Springs heal (ataxiaBasher_magiHotSpringsHeal, basher/001): stamped HERE, on the
-- line the game prints when the spell RAN. (The queue run line, trigger 031 of v4.7.540, was deleted: a queued
-- cast that the game refuses still prints it.) No second trigger: 006 owns this pattern.
if line == "You summon spirits of fire to burn off that which afflicts you." then
  ataxiaTemp.bloodboilCastAt = getEpoch()
end

selectCurrentLine() fg("goldenrod")

