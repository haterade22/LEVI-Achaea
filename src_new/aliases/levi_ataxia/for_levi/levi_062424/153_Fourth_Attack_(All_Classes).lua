--[[mudlet
type: alias
name: Fourth Attack (All Classes)
hierarchy:
- Levi_Ataxia
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^vv$
command: ''
packageName: ''
]]--

if ataxia_pvpPress then ataxia_pvpPress("vv") end

if gmcp.Char.Status.class == "Apostate" then
  apostate.setMode("group")
  if ataxia_pvpRoute then ataxia_pvpRoute("apostate.dispatch", "mode group") end
  apostate.dispatch()
end

if gmcp.Char.Status.class == "Serpent" then
  serp_setmode_darkshade()
  if ataxia_pvpRoute then ataxia_pvpRoute("serp_ekanelia_offense", "mode darkshade") end
  serp_ekanelia_offense()
end

if gmcp.Char.Status.class == "Monk" then
  if ataxia.vitals.stance then
    tekura6.config.kaiMode = "cripple"
    if ataxia_pvpRoute then ataxia_pvpRoute("tekura6.dispatch.run", "kai cripple") end
    tekura6.dispatch.run()
  else
    -- v4.7.419: this called shikudo.setMode("godmode"), which only the switched-off 008 defines, so
    -- every press on a Shikudo threw -- and 006's dispatch has no mode routing, so GodMode (009, now
    -- retired) was never reachable anyway. vv runs the Telepathy variant of the dispatch offense once
    -- shikudo.dispatchMind exists (011), and until then the plain dispatch offense, as zz does.
    if shikudo.dispatchMind then
      if ataxia_pvpRoute then ataxia_pvpRoute("shikudo.dispatchMind", nil) end
      shikudo.dispatchMind()
    else
      if ataxia_pvpRoute then ataxia_pvpRoute("shikudo.dispatch", nil) end
      shikudo.dispatch()
    end
  end
end

if gmcp.Char.Status.class == "Blademaster" then
  if ataxia_pvpRoute then ataxia_pvpRoute("bmbs", nil) end
  bmbs()
end

if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Dual Blunt" then
  if ataxia_pvpRoute then ataxia_pvpRoute("dwbRunie.dispatch", nil) end
  dwbRunie.dispatch()
end

if gmcp.Char.Status.class == "Magi" then
  magi.offense.setMode("water")
  if ataxia_pvpRoute then ataxia_pvpRoute("magi.offense.dispatch", "mode water") end
  magi.offense.dispatch()
end

if gmcp.Char.Status.class == "Psion" then
  psion.setMode("mind")
  if ataxia_pvpRoute then ataxia_pvpRoute("psion.dispatch", "mode mind") end
  psion.dispatch()
end

if ataxia_pvpEnd then ataxia_pvpEnd("vv") end
