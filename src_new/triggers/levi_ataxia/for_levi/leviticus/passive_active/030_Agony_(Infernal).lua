--[[mudlet
type: trigger
name: Agony (Infernal)
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Remove Afflictions
- Groups
- Passive/Active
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
- pattern: ^The sanguine mist surrounding (\w+) billows and writhes exultantly\.$
  type: 1
]]--

-- AGONY (Oppression 2844): when the healthleech that an Infernal gave drains its victim, he is cured of
-- one affliction, at most once in 12 s. Live since classlead 52. The row came right after the victim's
-- 506 unblockable drain 7 times of 7 (Mystor against Agathon, e.g. kb/raw/logs/
-- 2026-10-11_mystor_shikudo-vs-infernal-dwc_win_vNTjvghY.txt:609-610, 1201-1202, 15 s apart).
-- No class check: only AGONY prints it. The other half of AGONY (a strike on a victim that bleeds 200
-- or more) is not read: "... trembles in the hand of X as it strikes Y, a sanguine mist engulfing its
-- wielder." comes from 100 bleeding on, where it only heals.
local name = matches[2]

-- A passive takes voyria first, as in 026 and 027.
local voyriaBlock = ((pariah and pariah.state and pariah.state.latencyTimer) and true or false)

if isTargeted(name) then
  if haveAff("voyria") and not voyriaBlock then
    onClassCureV3({"voyria"})
  else
    ataxiaTemp.randomCure = 1
    onClassCureV3(nil, 1)
  end
  if startPassiveCooldownV3 then startPassiveCooldownV3("passive_agony") end
  selectString(line,1)
  fg("NavajoWhite")
  resetFormat()
  targetIshere = true
end
