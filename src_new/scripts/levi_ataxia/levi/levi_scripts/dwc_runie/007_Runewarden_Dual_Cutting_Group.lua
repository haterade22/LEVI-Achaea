--[[mudlet
type: script
name: Runewarden Dual Cutting Group
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- RuneWarden
- DWC RUNIE
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- Damage plus core venom support on the called target. No solo limb preparation,
-- unscoped health finisher, or claim that the core afflictions constitute a full lock.
-- Sources and pending game checks: .claude/classes/runewarden.md, Group round (`sr`).
-- Reused selectors: dwc/003_Runewarden_Group_Lock.lua:205,233; V3 reader: :123.
-- The class-lock tail of those selectors returns curse names for some classes
-- (:140-153; scripts/_groups.yaml:322). Once the core is covered we reinforce
-- curare/kalmia instead. This round never enters that tail or calls its dispatcher.
ataxiaTemp = ataxiaTemp or {}

-- Decision-log ownership follows the released group rounds. combatQueue may pick
-- parry or chase; keep that as a TAKEN note while the attack owns the final pick.
local wHead, wRoute, wCq
local function wTop()
  local W = ataxiaWhy
  if not (W and W.live and W.live()) then return nil end
  local ok, top = pcall(function() local s = W.state(); return s.stack[#s.stack] end)
  if ok and top == "pvp" then return W end
  return nil
end

local function wOpen()
  wHead, wRoute, wCq = "rwdwcGroup_dispatch", nil, nil
  local W = ataxiaWhy
  if not (W and W.on and W.live and W.open) then return end
  pcall(function() if W.on() and not W.live() then W.open("pvp", { press = "other" }) end end)
  if wTop() then
    pcall(function()
      local f = W.state().frames.pvp
      if f and f.pick == wHead then
        wRoute = f.pick
        if f.pickWhy then wHead = wHead .. ": " .. f.pickWhy end
      end
    end)
  end
end

local function echo(text)
  if leviEcho then leviEcho("rwdwc", text) elseif ataxiaEcho then ataxiaEcho(text) end
end

local function hold(why)
  local W = wTop()
  if W then pcall(W.hold, "%s", "rwdwcGroup_dispatch: " .. why) end
  echo("rwdwc group holds: " .. why)
  return false, why
end

local function wMark()
  local W = wTop()
  if not W then return nil end
  local ok, f = pcall(function() return W.state().frames.pvp end)
  if ok and type(f) == "table" then return { pick = f.pick, why = f.pickWhy } end
  return nil
end

local function wNoteCq(mark)
  local W = wTop()
  if not (W and mark) then return end
  pcall(function()
    local f = W.state().frames.pvp
    if f and f.pick and (f.pick ~= mark.pick or f.pickWhy ~= mark.why) then
      wCq = { name = f.pick, why = f.pickWhy }
    end
  end)
end

local function wPick(r)
  local W = wTop()
  if not W then return end
  pcall(function()
    local text = wHead .. " | " .. r.reason .. " | sends " .. table.concat(r.parts, " / ")
    local f = W.state().frames.pvp
    if wCq then
      W.pick(r.rung, "%s", text)
      W.skip(wCq.name, "TAKEN: %s", tostring(wCq.why))
      wCq = nil
    elseif f and f.pick and f.pick ~= wRoute then
      W.skip(r.rung, "TAKEN: %s", text)
    else
      W.pick(r.rung, "%s", text)
    end
  end)
end

local function decide()
  local d, t = runeGroupLock, target
  local w1, w2 = ataxia.getWeapon("weapon1"), ataxia.getWeapon("weapon2")
  local r = { parts = { "wield " .. w1 .. " " .. w2, "wipe " .. w1, "wipe " .. w2 },
    first = {}, second = {} }
  -- hasLocked is only a core-affliction predicate here, never proof of a lock.
  local covered = d.hasLocked()
  local support = "core covered: reinforce paralysis/asthma while dealing damage"
  if not covered then
    for _, aff in ipairs({ "asthma", "slickness", "anorexia", "paralysis" }) do
      if not d.hasAff(aff) then support = "support: target lacks " .. aff; break end
    end
  end
  local shield = d.hasAff("shield") or (tAffs and tAffs.shield)
  local rebound = d.hasAff("rebounding") or (tAffs and tAffs.rebounding)
  if shield or rebound then
    local venom = covered and "kalmia" or d.selectRSLVenom()
    r.rung = shield and "rung 1 shield" or "rung 2 rebounding"
    r.reason = "razeslash strips the tracked defence; " .. support .. "; venom " .. venom
    r.parts[#r.parts + 1] = "rsl " .. t .. " " .. venom
    -- The raze triggers do not increment hitCount. The only slash is hit 1,
    -- so 008_Slash_nolimb reads envenomList, not envenomListTwo.
    r.first = { venom }
  else
    local v1, v2
    if covered then v1, v2 = "curare", "kalmia" else v1, v2 = d.selectVenoms() end
    r.rung = "rung 3 doubleslash"
    r.reason = "damage on the called target; " .. support .. "; venoms " .. v1 .. "/" .. v2
    r.parts[#r.parts + 1] = "dsl " .. t .. " " .. v1 .. " " .. v2
    r.first, r.second = { v1 }, { v2 }
  end
  return r
end

function rwdwcGroup_dispatch()
  wOpen()
  local cls = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  if cls ~= "Runewarden" then return hold("class is " .. tostring(cls) .. ", requires Runewarden") end
  if not (ataxia and ataxia.vitals and ataxia.vitals.knight == "Dual Cutting") then
    return hold("requires Dual Cutting spec")
  end
  if not target or target == "" then return hold("no target set") end
  if ataxia.afflictions and ataxia.afflictions.aeon then return hold("in aeon") end
  local v = gmcp.Char.Vitals or {}
  if v.bal ~= "1" or v.eq ~= "1" then
    return hold("balance " .. tostring(v.bal) .. ", equilibrium " .. tostring(v.eq) .. " (both must be 1)")
  end
  if not (ataxia.playersHere and table.contains(ataxia.playersHere, target)) then
    return hold(tostring(target) .. " is not in ataxia.playersHere")
  end
  if reboundHold and reboundHold.gate(rwdwcGroup_dispatch) then
    return hold("rebound hold: waiting for our rebounding to drop")
  end
  if ataxia_proneShieldHolding and ataxia_proneShieldHolding() then
    if ataxia_proneShieldHeldSay then ataxia_proneShieldHeldSay("the Runewarden DWC group round") end
    return hold("prone-shield hold: the whole round waits")
  end

  local before, mark = target, wMark()
  local pre = combatQueue and combatQueue() or ""
  wNoteCq(mark)
  if tdeliverance == true or target ~= before then
    return hold("Deliverance or target change after combatQueue: " .. tostring(before) .. " -> " .. tostring(target))
  end
  -- Preserve combatQueue's commands before holding, as in psion/002:400-407.
  -- Duality, Razeslash and Envenom say Useable paralysed: No (ABADMIN 523:19, 534:15, 539:15).
  if ataxia.afflictions and ataxia.afflictions.paralysis then
    local sep = ataxia.settings and ataxia.settings.separator or ";"
    if sep ~= "" and pre:sub(-#sep) == sep then pre = pre:sub(1, -#sep - 1) end
    if pre ~= "" then send(pre) end
    return hold("we are paralysed; combatQueue commands sent: " .. (pre ~= "" and pre or "none"))
  end
  local d = runeGroupLock
  if not (d and d.hasAff and d.hasLocked and d.selectVenoms and d.selectRSLVenom and ataxia.getWeapon)
      or (affConfigV3 and affConfigV3.enabled and not haveAffV3) then
    return hold("required weapon or Runewarden venom/V3 helper is not loaded")
  end

  local r = decide()
  -- Do not let a configured weapon or separator turn one queue entry into a chain.
  local sep = ataxia.settings and ataxia.settings.separator or ";"
  for _, part in ipairs(r.parts) do
    if part:find(";", 1, true) or part:find("::", 1, true) or part:find("[\r\n]")
        or (sep ~= "" and part:find(sep, 1, true)) then
      return hold("a round command contains a separator: check weapon configuration")
    end
  end
  wPick(r)
  -- Same raw combatQueue prefix handling as the released group rounds.
  if sep ~= "" and pre:sub(-#sep) == sep then pre = pre:sub(1, -#sep - 1) end
  if pre ~= "" then send(pre) end
  envenomList, envenomListTwo = r.first, r.second
  for i, part in ipairs(r.parts) do
    send((i == 1 and "queue addclearfull free " or "queue add free ") .. part)
  end
  echo(r.rung .. " | " .. r.reason)
  return true, r.reason
end
