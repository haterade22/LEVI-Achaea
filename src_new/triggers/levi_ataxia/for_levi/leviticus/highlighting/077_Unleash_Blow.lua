--[[mudlet
type: trigger
name: Unleash Blow
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- Leviticus
- Highlighting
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
- pattern: ^Drawing back .+, you unleash an? [a-z-]+ blow at .
  type: 1
]]--


-- OUR SWING LANDED (the maintainer, 2026-12-07: "Highlight as our attack so it can be quickly seen"). The line,
-- verbatim (kb/raw/live/2026-12-07_unleash_blow_line.txt):
--   "Drawing back Apocalypse, a blackrock sword of black-hued steel, you unleash a flesh-mincing blow at a burly
--    Ioje guard."
-- The weapon, the blow word and the target vary: `.+` for the weapon, `[a-z-]+` for the word. The pattern stops
-- at "blow at", so a long weapon name still matches the first row. "you unleash" makes it our swing only.
-- LANDED family (style guide, section 6): chartreuse, bold, as Bisect (035).
selectString(line, 1)
setBold(true)
fg("chartreuse")
deselect()
resetFormat()
