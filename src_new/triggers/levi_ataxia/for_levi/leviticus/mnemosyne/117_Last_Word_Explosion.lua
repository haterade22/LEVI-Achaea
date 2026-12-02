--[[mudlet
type: trigger
name: Mnemosyne Last Word Explosion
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
- pattern: '^The corpse of .+ erupts in a violent explosion!$'
  type: 1
]]--

-- The Last Word explosion itself (OURS, kb/raw/live/mnemosyne_last_word_explosion_2026-12-02.txt):
--   "The corpse of a steel-encased Death Knight erupts in a violent explosion!"
--   "Health lost: 2050 (unblockable)."
--
-- The status screen row (trigger 056) is not the only proof of the affix. If that row did not
-- print (a reload in a run), the first explosion turns on the same 90% hold. The handler gates
-- on the tower and does nothing when the affix is already on.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.lastWordExplodedAt = (getEpoch and getEpoch()) or os.time() -- trigger 118 reads the damage
if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.onLastWordSeen then
  ataxia.mnemosyne.onLastWordSeen()
end
