--[[mudlet
type: alias
name: Second Attack (All Classes)
hierarchy:
- Levi_Ataxia
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^xx$
command: ''
packageName: ''
]]--

if ataxia_pvpPress then ataxia_pvpPress("xx") end

if gmcp.Char.Status.class == "Monk" then
  if ataxia.vitals.stance then
    if ataxia_pvpRoute then ataxia_pvpRoute("tekura.dispatch.run", nil) end
    tekura.dispatch.run()
  else
    if ataxia_pvpRoute then ataxia_pvpRoute("shikudo.dispatch", nil) end
    shikudo.dispatch()
  end
end

if gmcp.Char.Status.class == "Blademaster" then
  if ataxia_pvpRoute then ataxia_pvpRoute("bmdq", nil) end
  bmdq()
end

if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Dual Blunt" then
  dwbRunie.setMode("pulp")
  if ataxia_pvpRoute then ataxia_pvpRoute("dwbRunie.dispatch", "mode pulp") end
  dwbRunie.dispatch()
end

if gmcp.Char.Status.class == "Depthswalker" then
  if ataxia_pvpRoute then ataxia_pvpRoute("depthswalker.dispatch", nil) end
  depthswalker.dispatch()
end

if gmcp.Char.Status.class == "Infernal" and ataxia.vitals.knight == "Dual Cutting" then
  if ataxia_pvpRoute then ataxia_pvpRoute("infernalDWC2LVivisect", nil) end
  infernalDWC2LVivisect()
end

if gmcp.Char.Status.class == "Apostate" then
  apostate.setMode("mental")
  if ataxia_pvpRoute then ataxia_pvpRoute("apostate.dispatch", "mode mental") end
  apostate.dispatch()
end

if gmcp.Char.Status.class == "Serpent" then
  -- serp_setmode_hypnolock ends with the round itself (serp_ekanelia_offense), so the route comes first.
  if ataxia_pvpRoute then ataxia_pvpRoute("serp_ekanelia_offense", "mode hypnolock") end
  serp_setmode_hypnolock()
end

if gmcp.Char.Status.class == "Magi" then
  magi.offense.setMode("fire")
  if ataxia_pvpRoute then ataxia_pvpRoute("magi.offense.dispatch", "mode fire") end
  magi.offense.dispatch()
end

if gmcp.Char.Status.class == "Psion" then
  psion.setMode("flurry")
  if ataxia_pvpRoute then ataxia_pvpRoute("psion.dispatch", "mode flurry") end
  psion.dispatch()
end

if ataxia_pvpEnd then ataxia_pvpEnd("xx") end
