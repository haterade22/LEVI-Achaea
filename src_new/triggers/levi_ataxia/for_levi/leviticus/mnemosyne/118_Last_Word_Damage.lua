--[[mudlet
type: trigger
name: Mnemosyne Last Word Damage
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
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
- pattern: '^Health lost: (\d+) \(unblockable\)\.$'
  type: 1
]]--

-- The size of a Last Word explosion: the "Health lost" row right after the explosion line (trigger
-- 117). Other unblockable damage has no explosion line before it, so it is not read.
local at = ataxiaTemp and tonumber(ataxiaTemp.lastWordExplodedAt)
if not at then return end
ataxiaTemp.lastWordExplodedAt = nil
local now = (getEpoch and getEpoch()) or os.time()
if now - at <= 1 then
  ataxiaTemp.lastWordBoom = tonumber(matches[2])
end
