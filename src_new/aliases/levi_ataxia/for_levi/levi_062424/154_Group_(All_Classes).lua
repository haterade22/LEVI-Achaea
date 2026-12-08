--[[mudlet
type: alias
name: Group (All Classes)
hierarchy:
- Levi_Ataxia
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^sr$
command: ''
packageName: ''
]]--

if ataxia_pvpPress then ataxia_pvpPress("sr") end

if gmcp.Char.Status.class == "Apostate" then
  apostate.setMode("group")
  if ataxia_pvpRoute then ataxia_pvpRoute("apostate.dispatch", "mode group") end
  apostate.dispatch()
end

if gmcp.Char.Status.class == "Monk" then
  -- `sr` names the owner of the lock (shikudo/007). Until v4.7.591 an old script replaced the global
  -- `shikudolock()` in the live client. A Form charstat is Shikudo's (Tekura has none), so a Tekura monk no longer fires a staff lock.
  if not (ataxia.vitals and ataxia.vitals.form) then
    if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: no Shikudo form read (Tekura has no group route)") end
    ataxiaEcho("sr: no Shikudo form read -- the Shikudo lock needs Shikudo (Tekura has no group route).")
  elseif shikudoLock and shikudoLock.dispatch then
    -- `sr` is the lock; the group damage route is `srd` (shikudo/013, v4.7.456).
    if ataxia_pvpRoute then ataxia_pvpRoute("shikudoLock.dispatch", nil) end
    shikudoLock.dispatch()
  elseif shikudolock then
    if ataxia_pvpRoute then ataxia_pvpRoute("shikudolock", nil) end
    shikudolock()
  end
end

if gmcp.Char.Status.class == "Serpent" then
  serp_setmode_group()
  if ataxia_pvpRoute then ataxia_pvpRoute("serp_ekanelia_offense", "mode group, group press") end
  -- true: a group press (no defence assumed on a new target, an absent target is replaced).
  serp_ekanelia_offense(true)
end

if gmcp.Char.Status.class == "Blademaster" then
  -- v4.7.275: route through bmd() rather than setting the mode inline, so this entry point picks
  -- up markManual() (which drives blademaster.retryTick) and warnModeFlap(). `sr` is a manual
  -- press like any other, and it silently forcing mode="double" mid-fight is one of the ways the
  -- 2026-08-19 log ended up flapping double -> quad -> double and abandoning its prep.
  if bmd then
    if ataxia_pvpRoute then ataxia_pvpRoute("bmd", nil) end
    bmd()
  elseif blademaster and blademaster.run then
    if ataxia_pvpRoute then ataxia_pvpRoute("blademaster.run", "mode double") end
    blademaster.state.mode = "double"
    blademaster.run()
  end
end

if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Dual Blunt" then
  dwbRunie.setMode("group")
  if ataxia_pvpRoute then ataxia_pvpRoute("dwbRunie.dispatch", "mode group") end
  dwbRunie.dispatch()
end

-- Two Handed (2026-12-08): the group round of rw2h (rw_2h/001, rw2h.decideGroup). `zz` stays the solo route.
if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Two Handed" then
  if ataxia_pvpRoute then ataxia_pvpRoute("rw2h.dispatch", "mode group") end
  rw2h.dispatch("group")
end

if gmcp.Char.Status.class == "Infernal" and ataxia.vitals.knight == "Dual Cutting" then
  if ataxia_pvpRoute then ataxia_pvpRoute("infernalGroupLockAttack", nil) end
  infernalGroupLockAttack()
end

if gmcp.Char.Status.class == "Shaman" then
  shamanOffense.setMode("group")
  if ataxia_pvpRoute then ataxia_pvpRoute("shamanOffense.dispatch", "mode group") end
  shamanOffense.dispatch()
end

-- Alchemist (2026-12-08): a damage round on the called target (class_things/006, alchemistGroup.decide).
if gmcp.Char.Status.class == "Alchemist" and alchemistGroup and alchemistGroup.dispatch then
  if ataxia_pvpRoute then ataxia_pvpRoute("alchemistGroup.dispatch", nil) end
  alchemistGroup.dispatch()
end

if gmcp.Char.Status.class == "Magi" then
  magi.offense.setMode("group")
  if ataxia_pvpRoute then ataxia_pvpRoute("magi.offense.dispatch", "mode group") end
  magi.offense.dispatch()
end

if ataxia_pvpEnd then ataxia_pvpEnd("sr") end
