--[[mudlet
type: alias
name: First Attack (All Classes)
hierarchy:
- Levi_Ataxia
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^zz$
command: ''
packageName: ''
]]--

if ataxia_pvpPress then ataxia_pvpPress("zz") end

if gmcp.Char.Status.class == "Monk" then
  if ataxia.vitals.stance then
    tekura6.config.kaiMode = "surge"
    if ataxia_pvpRoute then ataxia_pvpRoute("tekura6.dispatch.run", "kai surge") end
    tekura6.dispatch.run()
  else
    if ataxia_pvpRoute then ataxia_pvpRoute("shikudo.dispatch", nil) end
    shikudo.dispatch()
  end
end

if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Dual Blunt" then
  dwbRunie.setMode("torso")
  if ataxia_pvpRoute then ataxia_pvpRoute("dwbRunie.dispatch", "mode torso") end
  dwbRunie.dispatch()
end

if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Two Handed" then
  if ataxia_pvpRoute then ataxia_pvpRoute("rw2h.dispatch", nil) end
  rw2h.dispatch("solo")
end

if gmcp.Char.Status.class == "Infernal" and ataxia.vitals.knight == "Dual Cutting" then
  if ataxia_pvpRoute then ataxia_pvpRoute("infernalDWCVivisect", nil) end
  infernalDWCVivisect()
end

if gmcp.Char.Status.class == "Depthswalker" then
  if ataxia_pvpRoute then ataxia_pvpRoute("depthswalker.dispatch", nil) end
  depthswalker.dispatch()
end

if gmcp.Char.Status.class == "Blademaster" then
  if ataxia_pvpRoute then ataxia_pvpRoute("bmd", nil) end
  bmd()
end

if gmcp.Char.Status.class == "Apostate" then
  apostate.setMode("lock")
  if ataxia_pvpRoute then ataxia_pvpRoute("apostate.dispatch", "mode lock") end
  apostate.dispatch()
end

if gmcp.Char.Status.class == "Serpent" then
  serp_setmode_lock()
  if ataxia_pvpRoute then ataxia_pvpRoute("serp_ekanelia_offense", "mode lock") end
  serp_ekanelia_offense()
end

if gmcp.Char.Status.class == "Shaman" then
  if ataxia_pvpRoute then ataxia_pvpRoute("shamanOffense.dispatch", nil) end
  shamanOffense.dispatch()
end

if gmcp.Char.Status.class == "Magi" then
  magi.offense.setMode("salve")
  if ataxia_pvpRoute then ataxia_pvpRoute("magi.offense.dispatch", "mode salve") end
  magi.offense.dispatch()
end

if gmcp.Char.Status.class == "Psion" then
  psion.setMode("mind")
  if ataxia_pvpRoute then ataxia_pvpRoute("psion.dispatch", "mode mind") end
  psion.dispatch()
end

if ataxia_pvpEnd then ataxia_pvpEnd("zz") end
