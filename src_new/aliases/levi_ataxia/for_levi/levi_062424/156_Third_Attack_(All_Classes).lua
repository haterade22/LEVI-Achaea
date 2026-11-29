--[[mudlet
type: alias
name: Third Attack (All Classes)
hierarchy:
- Levi_Ataxia
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^cc$
command: ''
packageName: ''
]]--

if ataxia_pvpPress then ataxia_pvpPress("cc") end

if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Dual Blunt" then
  if ataxia_pvpRoute then ataxia_pvpRoute("dwbRunie.dispatch", nil) end
  dwbRunie.dispatch()
end

if gmcp.Char.Status.class == "Depthswalker" then
  if ataxia_pvpRoute then ataxia_pvpRoute("depthswalker.dispatch", nil) end
  depthswalker.dispatch()
end

if gmcp.Char.Status.class == "Magi" then
  magi.offense.setMode("lock")
  if ataxia_pvpRoute then ataxia_pvpRoute("magi.offense.dispatch", "mode lock") end
  magi.offense.dispatch()
end

if ataxia_pvpEnd then ataxia_pvpEnd("cc") end
