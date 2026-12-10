--[[mudlet
type: trigger
name: Rage Fuelled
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
- pattern: Triumph suffuses you with incredible rage.
  type: 3
]]--

-- Captured in kb/raw/live/2026-12-10_boon_lines.txt.
if ataxiaWades and ataxiaWades.onProc then ataxiaWades.onProc("Rage-Fuelled") end

-- The actual boon line confirms the charge, independent of the recorder setting.
if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return nil, "outside tower" end
if not mnemRageFuelled then return nil, "Rage-Fuelled not held" end
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.brFreeCharge = true
if ataxiaBasher_dsAlert then
  ataxiaBasher_dsAlert("Rage-Fuelled: next battlerage is FREE", "chartreuse")
end
