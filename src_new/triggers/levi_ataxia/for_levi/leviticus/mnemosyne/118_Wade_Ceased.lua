--[[mudlet
type: trigger
name: Mnemosyne Wade Ceased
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
- pattern: ^You cease wading into the depths of the Mnemosyne\.$
  type: 1
]]--

-- The wade is a 5 s channel; any action of ours ends it. gowade waits for quiet and tries again
-- (mnemosyne/019). Seen twice on 2026-12-02: kb/raw/live/gowade_session_2026-12-02.txt.
if ataxiaGoWade_onWadeCeased then ataxiaGoWade_onWadeCeased() end
-- The wade did not land, so the next ripple line is not the answer to it (v4.7.564, M.onRipple).
local M = ataxia and ataxia.mnemosyne
if M and M.run and M._auto and not M._auto() then M.run.active = false end -- we are still outside (v4.7.568)
if ataxiaTemp then ataxiaTemp.mnemResumedAt = nil end
