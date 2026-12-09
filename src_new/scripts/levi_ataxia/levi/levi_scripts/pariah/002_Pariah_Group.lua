--[[mudlet
type: script
name: Pariah Group
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- Pariah
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- Damage and plague support on the called target. Dossier: .claude/classes/pariah.md,
-- "Group round (`sr`)". One attack per press: free waits for BOTH balance and eq,
-- so a second resource-spending attack would wait for another recovery.
-- Rungs: shield -> fissure; canVirulence and no timer -> virulence;
-- below canVirulence -> sting using doVirulence; otherwise -> blood wrack.
-- No new timers or optimistic affliction writes. Existing game triggers own state.

pariah = pariah or {}

local function echo(text)
  if leviEcho then leviEcho("pariah", text) elseif ataxiaEcho then ataxiaEcho(text) end
end

-- Decision logging follows the released group rounds. Preserve a prior route pick;
-- combatQueue's new pick becomes a TAKEN skip when this round takes the frame.
local wHead, wMine, wRoute, wCq
local function wTop()
  local W = ataxiaWhy
  if not (W and W.live and W.live()) then return nil end
  local ok, top = pcall(function() local s = W.state(); return s.stack[#s.stack] end)
  if ok and top == "pvp" then return W end
  return nil
end

local function wOpen()
  wHead, wMine, wRoute, wCq = "pariah_groupDispatch", nil, nil, nil
  local W = ataxiaWhy
  if not (W and W.on and W.live and W.open) then return end
  pcall(function()
    if W.on() and not W.live() then W.open("pvp", { press = "other" }) end
  end)
  if wTop() then
    pcall(function()
      local f = W.state().frames.pvp
      if f and f.pick == wHead then
        wRoute = wHead
        if f.pickWhy then wHead = wHead .. ": " .. f.pickWhy end
      end
    end)
  end
end

local function wHold(reason)
  local W = wTop()
  if W then W.hold("pariah_groupDispatch: %s", reason) end
end

local function hold(reason)
  wHold(reason)
  echo(reason)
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
      wMine = r.rung
      W.pick(r.rung, "%s", text)
      W.skip(wCq.name, "TAKEN: %s", tostring(wCq.why))
      wCq = nil
    elseif f and f.pick and f.pick ~= wRoute and f.pick ~= wMine then
      W.skip(r.rung, "TAKEN: %s", text)
    else
      wMine = r.rung
      W.pick(r.rung, "%s", text)
    end
  end)
end

-- Selection only. haveAff delegates to V3 (ataxia/017:255); the plague threshold
-- and plague choice belong to 007_Pariah_things:153,161, not a new copied list.
local function decide(t)
  local arms = ataxia_selfArmsOut and ataxia_selfArmsOut()
  local r = { parts = {} }
  local command
  if haveAff("shield") then
    if arms then return nil, "both arms out: the shield breaker needs an arm" end
    -- A trace needs a bloodied knife: the game refuses it with the line that
    -- 767_Pariah_Let.lua matches, and 767 then sends CRUX LET ME. Let blood first
    -- (CRUX LET, 3 s of equilibrium, record 2855) instead of a refused trace.
    -- The blade-prepared triggers (misc/001, misc/003) set the flag.
    if not pariah.state.bladePrepared then
      r.rung, r.reason = "rung 1 let blood", "target shielded and the knife is clean: let blood before tracing fissure"
      command = "crux let me"
    else
      r.rung, r.reason = "rung 1 fissure", "target shielded: break its shield first"
      command = "trace fissure " .. t
    end
  else
    local plagues = pariah.canVirulence()
    local ready = plagues and not pariah.state.virulenceTimer
    if arms and not ready then
      return nil, "both arms out: virulence " .. (plagues and "is on its existing delay" or "needs the helper's plague threshold")
    end
    if ready then
      r.rung, r.reason = "rung 2 virulence", "existing plague helper is ready and virulence timer is clear: convert plagues for group support"
      -- VIRULENCE requires no arm (record 2883); no knife setup, even with healthy arms.
      r.parts[1] = "virulence " .. t
      return r
    elseif not plagues then
      local plague = pariah.doVirulence()
      r.rung, r.reason = "rung 3 sting", "below the existing plague threshold: damage and missing plague " .. plague
      command = "swarm sting " .. plague .. " " .. t
    else
      r.rung, r.reason = "rung 4 wrack", "plague threshold met, virulence on its existing delay: plague-scaled damage"
      command = "blood wrack " .. t
    end
  end
  -- The solo dispatch's knife setup, each command in its own queue entry.
  r.parts = { "wield left knife", "unwield right", command }
  return r
end

function pariah_groupDispatch()
  wOpen()
  local cls = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  if cls ~= "Pariah" then hold("class " .. tostring(cls) .. ": not Pariah") return end
  if not target or target == "" then hold("no target set") return end
  if ataxia and ataxia.afflictions and ataxia.afflictions.aeon then hold("in aeon") return end
  local v = gmcp.Char.Vitals or {}
  if v.bal ~= "1" or v.eq ~= "1" then
    wHold("balance " .. tostring(v.bal) .. ", equilibrium " .. tostring(v.eq) .. " (both must be 1)")
    return
  end
  if not (ataxia and ataxia.playersHere and table.contains(ataxia.playersHere, target)) then
    hold(tostring(target) .. " is not in ataxia.playersHere")
    return
  end
  if reboundHold and reboundHold.gate(pariah_groupDispatch) then wHold("rebound hold") return end
  if ataxia_proneShieldHolding and ataxia_proneShieldHolding() then
    if ataxia_proneShieldHeldSay then ataxia_proneShieldHeldSay("the pariah group round") end
    hold("prone-shield hold: the whole round waits")
    return
  end

  local before = target
  local mark = wMark()
  local pre = combatQueue and combatQueue() or ""
  wNoteCq(mark)
  if tdeliverance == true then hold("Deliverance on " .. tostring(before) .. ": no round this press") return end
  if target ~= before then hold("combatQueue target changed: no round this press") return end
  -- Preserve combatQueue's defensive commands even when an attack must hold.
  -- Deliverance and changed-target holds above still discard the whole prefix.
  local sep = ataxia.settings and ataxia.settings.separator or ";"
  if pre:sub(-#sep) == sep then pre = pre:sub(1, -#sep - 1) end
  if pre ~= "" then send(pre) end
  if ataxia.afflictions and ataxia.afflictions.paralysis then hold("we are paralysed: no attack") return end
  if not (pariah.state and pariah.canVirulence and pariah.doVirulence and haveAff and checkAffList) then
    hold("Pariah helpers (ataxia/ataxia/007) or affliction tracker are not loaded")
    return
  end

  local r, reason = decide(target)
  if not r then hold(reason) return end
  wPick(r)
  for i, command in ipairs(r.parts) do
    send((i == 1 and "queue addclearfull free " or "queue add free ") .. command)
  end
  echo(r.rung .. " | " .. r.reason)
end
