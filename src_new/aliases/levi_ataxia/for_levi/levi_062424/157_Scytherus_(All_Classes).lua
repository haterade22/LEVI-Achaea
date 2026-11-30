--[[mudlet
type: alias
name: Scytherus (All Classes)
hierarchy:
- Levi_Ataxia
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^srr$
command: ''
packageName: ''
]]--

if ataxia_pvpPress then ataxia_pvpPress("srr") end

if gmcp.Char.Status.class == "Serpent" then
  serp_setmode_scytherus()
  if ataxia_pvpRoute then ataxia_pvpRoute("serp_ekanelia_offense", "mode scytherus") end
  serp_ekanelia_offense()
end

if gmcp.Char.Status.class == "Magi" then
  if magi.storm and magi.storm.fire then
    if ataxia_pvpRoute then ataxia_pvpRoute("magi.storm.fire", "storm") end
    magi.storm.selectTargets()
    magi.storm.fire()
  else
    if ataxia_pvpRoute then ataxia_pvpRoute("send stormhammer", "no magi.storm") end
    send("queue addclearfull freestand " .. (magi and magi.wieldPrefix and magi.wieldPrefix(ataxia.settings.separator) or "") .. "cast stormhammer at " .. (target or ""))
  end
end

if ataxia_pvpEnd then ataxia_pvpEnd("srr") end
