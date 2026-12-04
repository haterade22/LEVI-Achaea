--[[mudlet
type: trigger
name: Damage Dealt
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Basher
- Bashing
- Basher Lines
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
- pattern: ^Damage dealt: (\d+) \(([^)]+)\)\.$
  type: 1
]]--

-- TWO-WORD TYPES (2026-12-04). The pattern was `\((\w+)\)`, and "Damage dealt: 41234 (physical blunt)." (our quake, kb/raw/logs/
-- 2026-12-04_bravado-blazing-deaths.txt) never matched: 70 of the 626 dealt rows in kb/raw are "physical blunt" or "physical
-- cutting", and none of them reached bashStats or the DPS. `[^)]+` as Health Lost By Type (351) reads its types.
local amount = tonumber(matches[2])
local dtype = matches[3]

-- The wade log (mnemosyne/020): our hits per ripple. Its entries run in pcall.
if ataxiaWades and ataxiaWades.onDealt then ataxiaWades.onDealt(amount, dtype) end

-- Magi: our hits land, so the surge count starts over (basher/002).
if ataxiaBasher_magiSurgeHit then ataxiaBasher_magiSurgeHit() end

if bashStats then
  bashStats.totalDamage = (bashStats.totalDamage or 0) + amount
  bashStats.currentBalanceDamage = (bashStats.currentBalanceDamage or 0) + amount
  if not bashStats.damageByType then bashStats.damageByType = {} end
  bashStats.damageByType[dtype] = (bashStats.damageByType[dtype] or 0) + amount

  -- v4.7.207: feeds the reworked DPS -- the rolling 10s window for "Now" and the ACTIVE
  -- combat clock for "Avg" (see bashStats_getDPS for why wall-clock was the wrong
  -- denominator). Guarded so an older basher/003 in a half-updated package cannot crash here.
  if bashStats_recordDamage then bashStats_recordDamage(amount) end

  -- Record non-crit damage to mob damage DB
  if not bashStats.lastHitWasCrit then
    if ataxia.data and ataxia.data.db and ataxia.data.db.recordMobDamage then
      ataxia.data.db.recordMobDamage(amount)
    end
  end

  -- Rage probe (basher/009): pairs this hit with the rage we had, to measure a
  -- rage-threshold damage bonus from live play. MUST run before the crit flag is
  -- reset below -- the probe excludes crits from its means.
  if ataxiaBasher_rageProbeHit then
    pcall(ataxiaBasher_rageProbeHit, amount, dtype, bashStats.lastHitWasCrit)
  end

  -- Bard: how much more does a hit from the back do? (basher/002, v4.7.562)
  if ataxiaBasher_bardBackHit then
    pcall(ataxiaBasher_bardBackHit, amount, dtype, bashStats.lastHitWasCrit)
  end

  bashStats.lastHitWasCrit = false
end