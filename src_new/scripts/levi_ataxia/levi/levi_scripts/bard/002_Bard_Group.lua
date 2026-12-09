--[[mudlet
type: script
name: Bard Group
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- Bard
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- Group damage and support on the called target. Entry: bard_groupDispatch().
-- Rungs: shield punctuate, rebound punctuate, missing earworm flick, torso jab.
-- Reuse bard.selectRefrain(), bard.hasAff(), bard.hasShield(), bard.hasRebounding().
-- Game records: kb/raw/abadmin/bladedance_{punctuate_3158,flick_3211,jab_3150}.txt
-- and composition_refrain_3172.txt. Evidence and limits: .claude/classes/bard.md,
-- "Group round (`sr`)". No solo limb plan or unscoped bladefinale flag is consumed.
-- One free queue, each command its own send; combatQueue's prefix is a separate send.

ataxiaTemp = ataxiaTemp or {}

local ROUTE = "bard_groupDispatch"
local wHead, wCq

-- Match the released group rounds: preserve the alias route's reason, and move a
-- combatQueue pick to a TAKEN skip when the attack becomes the round's pick.
-- Log faults must not alter the round, including a failed state/live lookup.
local function wTop()
  local W = ataxiaWhy
  if not W then return nil end
  local ok, active = pcall(function()
    local s = W.state()
    return W.live() and s.stack[#s.stack] == "pvp"
  end)
  if ok and active then return W end
  return nil
end

local function wOpen()
  wHead, wCq = ROUTE, nil
  local W = ataxiaWhy
  if not W then return end
  pcall(function()
    if W.on() and not W.live() then W.open("pvp", { press = "other" }) end
    if wTop() then
      local f = W.state().frames.pvp
      if f and f.pick == ROUTE and f.pickWhy then wHead = ROUTE .. ": " .. f.pickWhy end
    end
  end)
end

local function wSkip(name, why)
  local W = wTop()
  if W then pcall(W.skip, name, "%s", why) end
end

local function wMark()
  local W = wTop()
  if W then
    local ok, f = pcall(function() return W.state().frames.pvp end)
    if ok and f then return { pick = f.pick, why = f.pickWhy } end
  end
  return nil
end

local function wNoteCq(mark)
  local W = wTop()
  if W and mark then
    pcall(function()
      local f = W.state().frames.pvp
      if f and f.pick and (f.pick ~= mark.pick or f.pickWhy ~= mark.why) then
        wCq = { name = f.pick, why = f.pickWhy }
      end
    end)
  end
end

local function wPick(r)
  local W = wTop()
  if W then
    pcall(function()
      local text = wHead .. " | " .. r.reason .. " | sends " .. table.concat(r.parts, " / ")
      local f = W.state().frames.pvp
      if wCq then
        W.pick(r.rung, "%s", text)
        W.skip(wCq.name, "TAKEN: %s", tostring(wCq.why))
      elseif f and f.pick and f.pick ~= ROUTE then
        W.skip(r.rung, "TAKEN: %s", text)
      else
        W.pick(r.rung, "%s", text)
      end
    end)
  end
end

local function echo(text)
  if leviEcho then leviEcho("bard", text) elseif ataxiaEcho then ataxiaEcho(text) end
end

local function hold(reason)
  local W = wTop()
  if W then pcall(W.hold, "%s: %s", ROUTE, reason) end
  echo("Group round held: " .. reason)
  return nil, reason
end

local function decide(t)
  local refrain = bard.selectRefrain()
  local main, rung, reason
  if bard.hasShield() then
    main = "blade punctuate " .. t .. " " .. refrain
    rung, reason = "rung 1 punctuate (shield)", "target shield: strip defences before another attack"
  else
    wSkip("rung 1 punctuate (shield)", "no target shield")
    if bard.hasRebounding() then
      main = "blade punctuate " .. t .. " " .. refrain
      rung, reason = "rung 2 punctuate (rebounding)", "target rebounding: strip the aura for the group"
    else
      wSkip("rung 2 punctuate (rebounding)", "no target rebounding")
      if not bard.hasAff("earworm") then
        main = "blade flick " .. t .. " " .. refrain
        rung = "rung 3 flick"
        reason = "earworm missing: flick deals damage and seeks earworm as the dance reaches side or back"
      else
        wSkip("rung 3 flick", "earworm is already tracked through haveAff")
        main = "blade jab " .. t .. " torso " .. refrain
        rung, reason = "rung 4 jab", "earworm tracked: torso jab for damage and positional support afflictions"
      end
    end
  end
  return {
    target = t, rung = rung, reason = reason .. "; shared refrain picker chose " .. refrain,
    refrain = refrain, parts = { "wield left lyre", "wield right rapier", main },
  }
end

function bard_groupDispatch()
  wOpen()
  -- Both Sagas and Woe use Bladedance and Composition. No variant-specific action.
  local cls = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  if cls ~= "Bard" then return hold("class is " .. tostring(cls) .. ", requires Bard") end
  if type(target) ~= "string" or target == "" then return hold("no player target set") end
  if ataxia and ataxia.afflictions and ataxia.afflictions.aeon then return hold("in aeon") end
  local v = gmcp.Char.Vitals or {}
  if v.bal ~= "1" or v.eq ~= "1" then
    return hold("balance " .. tostring(v.bal) .. ", equilibrium " .. tostring(v.eq) .. ": both must be 1")
  end
  if not (ataxia and ataxia.playersHere and table.contains(ataxia.playersHere, target)) then
    return hold(tostring(target) .. " is not in ataxia.playersHere")
  end
  if reboundHold and reboundHold.gate(bard_groupDispatch) then
    return hold("rebound hold: waiting for our rebounding to drop")
  end
  if ataxia_proneShieldHolding and ataxia_proneShieldHolding() then
    if ataxia_proneShieldHeldSay then ataxia_proneShieldHeldSay("the bard group round") end
    return hold("prone-shield hold: the queued stand and shield must finish")
  end
  if not combatQueue then return hold("combatQueue is not loaded") end

  local before = target
  local mark = wMark()
  local pre = combatQueue() or ""
  wNoteCq(mark)
  if tdeliverance == true then return hold("Deliverance on the called target") end
  if target ~= before then return hold("target changed in combatQueue; wait for the next press") end
  local sep = ataxia.settings and ataxia.settings.separator or ";"
  if sep ~= "" and pre:sub(-#sep) == sep then pre = pre:sub(1, -#sep - 1) end
  if pre ~= "" then send(pre) end
  -- ABADMIN says these blade attacks cannot be used paralysed. Keep this after
  -- combatQueue and its prefix send so its commands survive an attack hold.
  if ataxia.afflictions and ataxia.afflictions.paralysis then return hold("we are paralysed") end
  -- kb/raw/abadmin/bladedance_jab_3150.txt:32: Requires arms: 1.
  if ataxia_selfArmsOut and ataxia_selfArmsOut() then return hold("both arms are unusable: blade attacks require an arm") end
  if not (bard and bard.selectRefrain and bard.hasAff and bard.hasShield and bard.hasRebounding) then
    return hold("the solo helpers (bard/001) are not loaded")
  end

  local r = decide(target)
  wPick(r)
  -- Existing attack tracking owns the afflictions; a send is never proof of a hit.
  -- Like solo preDispatch, clear the prior venom metadata for an unenvenomed round.
  envenomList = {}
  for i, part in ipairs(r.parts) do
    send((i == 1 and "queue addclearfull free " or "queue add free ") .. part)
  end
  -- Debug information only, not a hit, cooldown, count or success latch.
  ataxiaTemp.bardGroup = r
  echo(r.rung .. " | " .. r.reason)
  return true, r
end
