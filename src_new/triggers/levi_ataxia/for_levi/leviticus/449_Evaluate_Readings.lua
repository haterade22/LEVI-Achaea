--[[mudlet
type: trigger
name: Evaluate Readings
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Add Afflictions
- Classes A-J
- Alchemist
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
- pattern: '^Looking over (\w+), you see that:$'
  type: 1
- pattern: '^(His|Her) health is at (\d+) out of (\d+)\.'
  type: 1
- pattern: '^(His|Her) mana is at (\d+) out of (\d+)\.'
  type: 1
- pattern: '^(His|Her) humours are all at normal levels\.$'
  type: 1
]]--

-- Our EVALUATE <target> (Physiology, ABADMIN 30), read for the Alchemist group round (class_things/006): the
-- target's health and mana for AURIFY, and "all at normal levels" for the humour counts. The lines are in
-- kb/raw/logs/2026-11-01_elmer_alchemist-vs-serpent_loss_Z5cyffxx.txt (another player's log; his client adds
-- a percent after the health and mana lines, so those patterns have no `$`). Only the first line names the
-- person: alchemistGroup.onEvaluate counts the others for 3 s after it.
-- Until 2026-12-08 triggers 449-453 ("Get Humour Levels") held these patterns under a parent that was
-- switched off, so none of them ever ran.
if not alchemistGroup or not alchemistGroup.onEvaluate then return end
if line:find("^Looking over ") then
  alchemistGroup.onEvaluate("header", matches[2])
elseif line:find("^%a+ health is at ") then
  alchemistGroup.onEvaluate("health", matches[3], matches[4])
elseif line:find("^%a+ mana is at ") then
  alchemistGroup.onEvaluate("mana", matches[3], matches[4])
else
  alchemistGroup.onEvaluate("normal")
end
