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
  -- A Stance charstat: the Tekura group round (2026-12-08, tekura/002 tekura6.dispatch.runGroup): KAI ENFEEBLE on
  -- a prone target, KAI CRIPPLE, else the zz combo round (kai surge). `srd` runs it too (shikudo/013). The test is
  -- zz's (152): the vitals tick resets `stance` (004_ataxia_Vitals_Update), while `form` is saved and never cleared,
  -- so a Tekura monk who was once Shikudo still has a form.
  if ataxia.vitals and ataxia.vitals.stance then
    if tekura6 and tekura6.dispatch and tekura6.dispatch.runGroup then
      if ataxia_pvpRoute then ataxia_pvpRoute("tekura6.dispatch.runGroup", "Tekura stance: the Tekura group round, kai surge") end
      tekura6.dispatch.runGroup()
    else
      if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: Tekura stance read, and the Tekura script (tekura/002) is not loaded") end
      ataxiaEcho("sr: Tekura stance read, and the Tekura script (tekura/002) is not loaded.")
    end
  elseif not (ataxia.vitals and ataxia.vitals.form) then
    -- Charstats read this session (the vitals tick stamps ataxiaTemp.kaiAt, and it set stance false first): the
    -- monk is in no stance and no form. Before that, the saved `stance = false` says nothing.
    if ataxia.vitals and ataxia.vitals.stance == false and ataxiaTemp and ataxiaTemp.kaiAt then
      if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: no Tekura stance and no Shikudo form in the charstats") end
      ataxiaEcho("sr: no Tekura stance and no Shikudo form in the charstats -- take a Tekura stance (or a Shikudo form).")
    else
      if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: no Tekura stance and no Shikudo form read yet") end
      ataxiaEcho("sr: no Tekura stance and no Shikudo form read yet (the charstats come with the next prompt).")
    end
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
  -- The group round (2026-12-08; blademaster/005, STRATEGY 5): hamstring and paralysis on the leg prep, the
  -- leg break to prone, then impale and the bmbs finisher on the called target. Until then `sr` ran the solo
  -- double prep (bmd). bmsr is an entry like bmd (v4.7.275): markManual() drives blademaster.retryTick, and
  -- warnModeFlap() says when prep on the board is left behind.
  if bmsr then
    if ataxia_pvpRoute then ataxia_pvpRoute("bmsr", "mode groupdmg") end
    bmsr()
  else
    if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: the Blademaster script (blademaster/005) is not loaded") end
    ataxiaEcho("sr: the Blademaster script (blademaster/005) is not loaded.")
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

-- Psion (2026-12-09): a damage and control round on the called target, one `free` queue (psion/002, psionGroup.decide).
-- `zz`, `xx` and `vv` stay the solo round (psion/001).
if gmcp.Char.Status.class == "Psion" then
  if psionGroup and psionGroup.dispatch then
    if ataxia_pvpRoute then ataxia_pvpRoute("psionGroup.dispatch", nil) end
    psionGroup.dispatch()
  else
    if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: the Psion group script (psion/002) is not loaded") end
    ataxiaEcho("sr: the Psion group script (psion/002) is not loaded.")
  end
end

-- Depthswalker (2026-12-09): a damage round on the called target, one `free` queue (depthswalker/016, depthswalkerGroup.decide).
-- `zz`, `xx`, `cc` and `dw` stay the solo round (depthswalker/015).
if gmcp.Char.Status.class == "Depthswalker" then
  if depthswalkerGroup and depthswalkerGroup.dispatch then
    if ataxia_pvpRoute then ataxia_pvpRoute("depthswalkerGroup.dispatch", nil) end
    depthswalkerGroup.dispatch()
  else
    if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: the Depthswalker group script (depthswalker/016) is not loaded") end
    ataxiaEcho("sr: the Depthswalker group script (depthswalker/016) is not loaded.")
  end
end

-- Bard (2026-12-09): damage and support on the called target, one `free` queue (bard/002).
if gmcp.Char.Status.class == "Bard" then
  if bard_groupDispatch then
    if ataxia_pvpRoute then ataxia_pvpRoute("bard_groupDispatch", "damage and support") end
    bard_groupDispatch()
  else
    if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: the Bard group script (bard/002) is not loaded") end
    ataxiaEcho("sr: the Bard group script (bard/002) is not loaded.")
  end
end

-- Pariah (2026-12-09): damage and plague support on the called target, one `free` queue (pariah/002).
if gmcp.Char.Status.class == "Pariah" then
  if pariah_groupDispatch then
    if ataxia_pvpRoute then ataxia_pvpRoute("pariah_groupDispatch", "damage and plague support") end
    pariah_groupDispatch()
  else
    if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: the Pariah group script (pariah/002) is not loaded") end
    ataxiaEcho("sr: the Pariah group script (pariah/002) is not loaded.")
  end
end

-- Runewarden Dual Cutting (2026-12-09): damage with group-support venoms, one `free` queue (dwc_runie/007).
if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Dual Cutting" then
  if rwdwcGroup_dispatch then
    if ataxia_pvpRoute then ataxia_pvpRoute("rwdwcGroup_dispatch", "damage with group-support venoms") end
    rwdwcGroup_dispatch()
  else
    if ataxia_pvpRefuse then ataxia_pvpRefuse("sr: the Runewarden Dual Cutting group script (dwc_runie/007) is not loaded") end
    ataxiaEcho("sr: the Runewarden Dual Cutting group script (dwc_runie/007) is not loaded.")
  end
end

if gmcp.Char.Status.class == "Magi" then
  magi.offense.setMode("group")
  if ataxia_pvpRoute then ataxia_pvpRoute("magi.offense.dispatch", "mode group") end
  magi.offense.dispatch()
end

if ataxia_pvpEnd then ataxia_pvpEnd("sr") end
