--[[mudlet
type: trigger
name: FIRE SCALD
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Curing Stuff
- Unknown Checks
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
- pattern: A greater fire elemental reaches up and removes its mask, the pure brightness and heat causing your face to burn
    and your vision to fade.
  type: 3
- pattern: The elemental rotates its mask, the permanent rictus now a fanged frown, making its displeasure known.
  type: 3
]]--

-- `cq all` + DIAGNOSE ask the queue first (ataxiaBasher_cqDiagnose, basher/001; 2026-12-03): this was
-- the `diag` alias, whose `cq all` deleted a queued last-stand shield or escape in the tower, and whose
-- DIAGNOSE spent the equilibrium they wait for (the rule of trigger 348 since the Tsol'dasi death).
local cqSent = ataxiaBasher_cqDiagnose("a greater fire elemental's scald")
-- v4.7.495: no tree when the only other afflictions are a boon's permanent ones (can(x)/003).
if ataxia.afflictions.blackout and not (ataxia_treeOnlyPermanent and ataxia_treeOnlyPermanent()) then
	-- The tree takes no equilibrium; its `cq all` goes only when the DIAGNOSE above did not send one
	-- (it did: one scald, one `cq all`) and no queued command owns the queue (then: the tree alone).
	if cqSent or ataxiaBasher_queueOwnedWhy() then send("touch tree") else send("cq all;touch tree") end
end
-- In blackout the DIAGNOSE above already went (one line, one `cq all` + DIAGNOSE; a second call sent both twice).
-- Was `defense blind reset`: wrong on both halves. Every other site in the tree spells it
-- `defence`, and the defence is named `blindness` (deffing/004_Defence_Sorting) -- `blind`
-- is not a defence, so this was silently rejected. A rejected curing command prints
-- nothing, which is why it survived.
ataxia_sendCuringPriority("curing priority defence blindness reset", false)