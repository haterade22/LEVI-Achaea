--[[mudlet
type: script
name: limb management
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- limb.1.2
- Limb
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

function lb.addHit(name, ltar, amount)
  name = name:lower():title()
  if not lb[name] then lb.initTarget(name) end
  if not lb[name].hits[ltar] then 
    cecho("<red>(!) Limb not found: " .. tostring(ltar) .. ".\n")
    return
  end
  local oldDmg = lb[name].hits[ltar]
  lb[name].hits[ltar] = lb[name].hits[ltar] + amount
  -- Per-hit cap: single hit can't push past 100%, subsequent hits stack to 200%
  if oldDmg < 100 and lb[name].hits[ltar] > 100 then
    lb[name].hits[ltar] = 100
  end
  lb[name].hits[ltar] = math.min(lb[name].hits[ltar], 200)
  if lb[name].t[ltar] then killTimer(lb[name].t[ltar]) end
  lb[name].t[ltar] = tempTimer(180, [[
    lb.resetLimb("]] .. name .. [[", "]] .. ltar .. [[")
    lb["]] .. name .. [["].t["]] .. ltar .. [["] = nil
  ]])
  cecho(" " .. ((lb[name].hits[ltar] > 100 and "<firebrick>") or "<yellow>") .. "("
            .. ((lb[name].hits[ltar] > 100 and "<orange_red>") or "<yellow>") .. lb[name].hits[ltar] .. "%"
            .. ((lb[name].hits[ltar] > 100 and "<firebrick>") or "<yellow>") .. ")")    
  
local _lap = mylimbattackpercentage or 0
if lb[name].hits[ltar] < 100 and (lb[name].hits[ltar] + _lap) >= 100 then
singleHitPrepped = true
elseif lb[name].hits[ltar] < 100 and (lb[name].hits[ltar] + _lap) < 100 then
singleHitPrepped = false
elseif lb[name].hits[ltar] < 100 and (lb[name].hits[ltar] + 2*_lap) > 100 then
dualHitPrepped = true
elseif lb[name].hits[ltar] < 100 and (lb[name].hits[ltar] + 2*_lap) < 100 then
dualHitPrepped = false
end
  
  raiseEvent("limb hits updated", name, ltar, amount)
  


end

function lb.resetLimb(name, ltar)
  name = name:lower():title()
  if not lb[name].hits[ltar] then
    cecho("<red>(!) Limb not found: " .. tostring(ltar) .. ".\n")
    return
  end
  lb[name].hits[ltar] = 0
  lb.echo("Reset " .. name .. ((name:sub(-1) == "s" and "'") or "'s") .. " " .. ltar .. ".")
end

function lb.salve(name, area)
  -- A bluff restores nothing (target_salveBluff, limb_management/007). Its timer would end up to 3 s
  -- after the real one and reset a limb that was broken again in between.
  if target_salveBluff and target_salveBluff() then return end
  local ours = type(target) == "string" and name:lower() == target:lower()
  -- A body row that took the anorexia, the itching or a burn is no restoration of the torso. The tracker's trigger (391)
  -- runs before ours on the same row.
  if ours and area == "body" and salveShortV3 and salveChargedAtV3 and getEpoch() - salveChargedAtV3 < 0.1 then return end
  -- One application restores ONE limb: the one that is broken now. target_appliedTo resets it 0.3 s
  -- before this timer, so a timer that looked only then found the OTHER broken leg and reset that too.
  -- "" when none is broken yet (a restoration before the break): then the timer looks for it.
  local now = ""
  for _, ltar in ipairs(({ arms = {"left arm", "right arm"}, legs = {"left leg", "right leg"} })[area] or {}) do
    if now == "" and lb[name].hits[ltar] >= 100 then now = ltar end
  end
  lb[name].t.cure = tempTimer(4.0 * (ours and target_salveSlow and target_salveSlow() or 1), [[
    local convert = {
      head = {"head"},
      torso = {"torso"},
      body = {"torso"},
      arms = {[1] = "left arm", [2] = "right arm"},
      legs = {[1] = "left leg", [2] = "right leg"},
    }
    if "]] .. now .. [[" ~= "" then convert["]] .. area .. [["] = {"]] .. now .. [["} end
    if not convert["]] .. area .. [["] then return end
    for _, ltar in ipairs(convert["]] .. area .. [["]) do 
      if lb["]] .. name .. [["].hits[ltar] >= 100 then 
        if lb["]] .. name .. [["].t.cure then killTimer(lb["]] .. name .. [["].t.cure) end
        lb.resetLimb("]] .. name .. [[", ltar, true)
        if lb["]] .. name .. [["].t[ltar] then
          killTimer(lb["]] .. name .. [["].t[ltar])
          lb["]] .. name .. [["].t[ltar] = nil
        end
        lb["]] .. name .. [["].t.cure = nil
        break
      end
    end
  ]])
end

function lb.resetAll(name)
  for _, v in ipairs({"head", "torso", "left arm", "right arm", "left leg", "right leg"}) do 
    if lb[name] then
      if lb[name].hits[v] > 0 then 
        lb.resetLimb(name, v)
      end
      if lb[name].t[v] then 
        killTimer(lb[name].t[v])
        lb[name].t[v] = nil
      end
    end
  end
end