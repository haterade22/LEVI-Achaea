--[[mudlet
type: script
name: Magi Reflection
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Basher
- Bashing
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    ============================================================================
    THE MAGI REFLECTION STAND: reflection at me, wait for the hit, one attack, again
    ============================================================================
    User, 2026-11-28: "One powerful thing about Magi bashing is it can outpace damage by casting
    reflection at me. So when taking too much damage from a denizen we can cast reflection at me and
    heal up." And: "reflection up, got to pause attacking until they attack you".

    The ability (Elementalism, ABADMIN 703, kb/raw/abadmin/elementalism_reflection_703.txt):
    CAST REFLECTION AT ME, BASE 3.00 s of equilibrium (OURS 2.34 s, kb/raw/live/
    reflection_attack_2026-11-28.txt), 50 mana; it absorbs one attack, one reflection at a time; not
    usable paralysed or entangled. OUR OWN ATTACK ENDS IT: in that capture "All your reflections wink
    out of existence!" comes just before our own Stormbolt lands. So a reflection helps only while we
    do not attack, and the cycle is the user's:

      cast  no reflection stands: the round is `cast reflection at me` and nothing else. In the
            capture the attack that ended it was our Stormbolt, a BATTLERAGE, so no battlerage rides.
      up    the cast line "You cast a spell of reflection over yourself." (trigger magi_offense_tracking
            /025) or gmcp Char.Defences.Add `reflections`: HOLD every attack, SSC heals us. The
            denizen's next blow hits the reflection.
      hit   the reflection is gone -- "All your reflections wink out of existence!" (trigger 026) or
            gmcp Char.Defences.Remove `reflections` -- so the denizen has used a blow on it: ONE attack
            round (the class's normal round). The line shown when a denizen's blow is absorbed is NOT
            captured, so any reflection-gone evidence counts as "it was used". A denizen that never
            hits cannot hold us: after REFLECT_HOLD_MAX seconds up, the attack goes anyway (said).
            The attack went when our equilibrium is seen spent (gmcp Char.Vitals eq "0" after "1"),
            or after REFLECT_HIT_MAX seconds: back to cast.

    WHEN (settings on the saved ataxiaBasher, `or` defaults, so no migration; `bash reflect`):
      start  a Magi, bashing, 1..`magiReflectMax` (1) non-own denizens here, health (minus the
             numbness debt) at or below `magiReflectAt` (50%), or the damage-rate alarm below
             `magiReflectHeal`. Against several attackers one reflection per cast cannot keep up.
      while  the flee (outside the tower), the swarm ladder and the Magi kite (in the tower) do not run.
      end    health back at `magiReflectHeal` (80%): normal bashing. No denizen left: done.
      yield  (the flee / ladder / kite has the room for REFLECT_COOL seconds, the reason said): health
             at or below `magiReflectFloor` (15%); a hit here in the last 30 s as big as our health
             while no reflection stands (the lethal-hit rule of the kite); casting for REFLECT_CONFIRM
             seconds and no reflection rose; mana below 50; more than `magiReflectMax` denizens.
      never  a denizen whose name is in REFLECT_PASSERS (a greater elemental) is here: its attacks pass a
             reflection. No stand starts, no attack is held, a running stand ends. Captured: a greater
             earth elemental's attack hit us for 3226 with our reflection up (kb/raw/live/
             reflection_greater_elemental_2026-11-29.txt; user: "Also doesnt work against greater
             elementals"). WHY is UNCONFIRMED (the attack type or the denizen); the list is the user's word.

    Session state on ataxiaTemp (never saved). Tests: src_new/tests/test_magi_reflection.lua.
    ============================================================================
]]--

ataxiaTemp = ataxiaTemp or {}

local REFLECT_CONFIRM = 8   -- seconds of a queued cast with no reflection risen: the attack's equilibrium
                            -- before it (stormhammer BASE 6.00 s) plus our 2.34 s cast, with room for lag
local REFLECT_HOLD_MAX = 8  -- seconds up with no blow on it: attack anyway (the denizen may never attack)
local REFLECT_HIT_MAX = 5   -- seconds in the one-attack phase before we cast again regardless
local REFLECT_COOL = 10     -- after a yield, the flee / ladder / kite has the room this long
local REFLECT_MANA = 50     -- the AB's cost
local LETHAL_MEMORY = 30    -- the lethal-hit window (the swarm's S.LETHAL_HIT_MEMORY)

-- Denizen names whose attacks pass a reflection (Lua patterns on the lower-cased name; add more here).
local REFLECT_PASSERS = { "greater %a+ elemental" }

local function now() return (getEpoch and getEpoch()) or os.time() end

local function say(msg)
  if ataxiaEcho then ataxiaEcho("[reflect] " .. tostring(msg)) end
end

-- One line per reason, at most every 5 s: the refusals are asked on every prompt.
local function sayOnce(key, msg)
  local t = now()
  if ataxiaTemp.magiReflectSaid == key and (t - (tonumber(ataxiaTemp.magiReflectSaidAt) or 0)) < 5 then return end
  ataxiaTemp.magiReflectSaid, ataxiaTemp.magiReflectSaidAt = key, t
  say(msg)
end

-- The decision log (misc_scripts/034): a start, an end and a refusal while health is under the line
-- are decisions of the stand, recorded as `reflect`. The other refusals (not a Magi, no denizen,
-- health above the line) are asked on every prompt by three callers and are not decisions: they are
-- not recorded. A record changes no return and no state.
local function decide(action, why)
  if ataxia_decision then ataxia_decision("reflect", action, why) end
end

function ataxiaBasher_magiReflectCfg()
  local b = ataxiaBasher or {}
  return {
    on = b.magiReflect ~= false,
    at = tonumber(b.magiReflectAt) or 50,
    heal = tonumber(b.magiReflectHeal) or 80,
    floor = tonumber(b.magiReflectFloor) or 15,
    max = tonumber(b.magiReflectMax) or 1,
  }
end

local function isMagi()
  local c = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  return type(c) == "string" and c:lower():find("magi", 1, true) == 1
end

-- gmcp's word that one stands (another source of the same fact as the cast line).
local function gmcpUp()
  return ataxia and ataxia.defences and ataxia.defences.reflections == true
end

local function hpNow(hpp)
  hpp = tonumber(hpp)
  if hpp then return hpp end
  return (ataxiaBasher_safeHpp and ataxiaBasher_safeHpp()) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hpp) or 0
end

local function denizens()
  if ataxiaBasher_magiRoomIds then return #ataxiaBasher_magiRoomIds() end
  local n = 0
  for _ in pairs((ataxia and ataxia.denizensHere) or {}) do n = n + 1 end
  return n
end

-- The first denizen here (the ones the stand counts) that a reflection does not stop, or nil.
local function passerHere()
  local names = (ataxia and ataxia.denizensHere) or {}
  local ids = ataxiaBasher_magiRoomIds and ataxiaBasher_magiRoomIds() or nil
  local function test(name)
    name = tostring(name or ""):lower()
    for _, pat in ipairs(REFLECT_PASSERS) do
      if name:find(pat) then return name end
    end
  end
  if ids then
    for _, id in ipairs(ids) do
      local hit = test(names[id] or names[tostring(id)])
      if hit then return hit end
    end
    return nil
  end
  for _, name in pairs(names) do
    local hit = test(name)
    if hit then return hit end
  end
end

local function mana() return tonumber(ataxia and ataxia.vitals and ataxia.vitals.mp) or 0 end

local function eqNow()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  return v and tostring(v.eq) or nil
end

local function standsUp(st)
  if st then return st.phase == "up" end
  return gmcpUp()
end

-- A hit here in the window at least our health, with no reflection to take the next one.
local function lethal(st)
  if standsUp(st) then return false end
  if not ataxiaBasher_biggestHitHere then return false end
  local big, age = ataxiaBasher_biggestHitHere(LETHAL_MEMORY)
  if not big then return false end
  local hp = (ataxiaBasher_safeHp and ataxiaBasher_safeHp()) or tonumber(ataxia.vitals and ataxia.vitals.hp)
  if not hp or hp <= 0 or big < hp then return false end
  return true, "one attack here took " .. big .. " (" .. string.format("%.0f", tonumber(age) or 0)
    .. "s ago), we have " .. hp .. " and no reflection stands"
end

local function kiteActive()
  local K = ataxia and ataxia.mnemosyne and ataxia.mnemosyne.magiKite
  return K and K.active and K.active() or false
end

local function toPhase(st, phase)
  st.phase, st.phaseAt = phase, now()
  if phase == "cast" then st.castFrom = nil end
  if phase == "hit" then st.sawEq = nil end
end

-- The clock-driven steps: a hold with no blow on it, and the one attack having gone.
local function advance(st)
  if st.phase == "up" and (now() - (tonumber(st.phaseAt) or now())) >= REFLECT_HOLD_MAX then
    toPhase(st, "hit")
    say("no blow on the reflection in " .. REFLECT_HOLD_MAX .. "s -- attacking anyway (our attack ends it).")
  end
  if st.phase == "hit" then
    local eq = eqNow()
    if eq == "1" then
      st.sawEq = true
    elseif st.sawEq and eq ~= nil then
      toPhase(st, "cast") -- our equilibrium went: the attack is out
    end
    if st.phase == "hit" and (now() - (tonumber(st.phaseAt) or now())) >= REFLECT_HIT_MAX then
      toPhase(st, "cast")
    end
  end
end

function ataxiaBasher_magiReflectActive() return ataxiaTemp.magiReflect ~= nil end

function ataxiaBasher_magiReflectPhase()
  local st = ataxiaTemp and ataxiaTemp.magiReflect
  return st and st.phase or nil
end

-- End the stand. opts.cool: a yield, the room is the flee's / ladder's / kite's for REFLECT_COOL.
function ataxiaBasher_magiReflectStop(why, opts)
  if not ataxiaTemp.magiReflect then return false end
  ataxiaTemp.magiReflect = nil
  opts = opts or {}
  if opts.cool then
    ataxiaTemp.magiReflectCoolUntil = now() + REFLECT_COOL
    ataxiaTemp.magiReflectCoolWhy = why
    say("STAND ENDED: " .. tostring(why) .. ". The flee, the ladder or the kite decides now.")
    decide("yield", tostring(why) .. "; the flee, the ladder or the kite decides for " .. REFLECT_COOL .. "s")
  else
    say("stand over: " .. tostring(why) .. ".")
    decide("stop", tostring(why))
  end
  return true
end

-- Does the reflection stand hold this room now? Starts, keeps or ends the stand; returns true and
-- what it is doing, or false and why not. Called by the danger level (basher/001), the swarm's
-- onVitals and onTick (mnemosyne/009) and the round below; with the same clock and the same vitals
-- each call gives the same answer, so the callers cannot disagree.
function ataxiaBasher_magiReflectHolds(hpp)
  ataxiaTemp = ataxiaTemp or {}
  local st = ataxiaTemp.magiReflect
  local c = ataxiaBasher_magiReflectCfg()
  if not isMagi() then
    if st then ataxiaBasher_magiReflectStop("not a Magi") end
    return false, "not a Magi"
  end
  if not c.on then
    if st then ataxiaBasher_magiReflectStop("turned off") end
    return false, "the reflection stand is off (bash reflect on)"
  end
  if not (ataxiaBasher and ataxiaBasher.enabled) then
    if st then ataxiaBasher_magiReflectStop("the basher is off") end
    return false, "the basher is off"
  end
  local hp = hpNow(hpp)
  if hp <= 0 then return st ~= nil, "health unknown" end -- a blackout reading changes nothing
  local n = denizens()
  if n == 0 then
    if st then ataxiaBasher_magiReflectStop("no denizen here") end
    return false, "no denizen here"
  end
  local low = hp <= c.at or (hp < c.heal and ataxiaBasher_isDamageRateExtreme and ataxiaBasher_isDamageRateExtreme())
  local passer = passerHere()
  if passer then
    local why = "a greater elemental is here: its attacks pass a reflection"
    if st then ataxiaBasher_magiReflectStop(why)
    elseif low then sayOnce("passer", "no stand: " .. why .. " (" .. passer .. ").")
      decide("hold", "no stand: " .. why .. " (" .. passer .. ")") end
    return false, why
  end
  if n > c.max then
    local why = n .. " denizens here: one reflection per cast cannot outpace " .. n .. " attackers (bash reflect max " .. c.max .. ")"
    if st then ataxiaBasher_magiReflectStop(why, { cool = true })
    elseif low then sayOnce("max", "no stand: " .. why .. "."); decide("hold", "no stand: " .. why) end
    return false, why
  end
  if kiteActive() then
    if st then ataxiaBasher_magiReflectStop("the kite owns the fight") end
    return false, "the kite owns the fight"
  end
  if ataxiaBasher_lastStandHolding and ataxiaBasher_lastStandHolding() then
    if st then ataxiaBasher_magiReflectStop("a last stand holds") end
    return false, "a last stand holds"
  end

  if st then
    if hp >= c.heal then
      ataxiaBasher_magiReflectStop("health back to " .. hp .. "% (heal line " .. c.heal .. "%), normal bashing")
      return false, "healed"
    end
    if hp <= c.floor then
      local why = "health fell to " .. hp .. "% (floor " .. c.floor .. "%): the reflection is not outpacing it"
      ataxiaBasher_magiReflectStop(why, { cool = true })
      return false, why
    end
    local isLethal, lwhy = lethal(st)
    if isLethal then
      ataxiaBasher_magiReflectStop("LETHAL: " .. lwhy, { cool = true })
      return false, "LETHAL: " .. lwhy
    end
    local from = tonumber(st.castFrom)
    if st.phase == "cast" and from and (now() - from) >= REFLECT_CONFIRM then
      local why = string.format("%.0f", now() - from) .. "s of casting and no reflection rose (refused or eaten)"
      ataxiaBasher_magiReflectStop(why, { cool = true })
      return false, why
    end
    if st.phase == "cast" and mana() < REFLECT_MANA then
      local why = "mana " .. mana() .. " is below the " .. REFLECT_MANA .. " a reflection costs"
      ataxiaBasher_magiReflectStop(why, { cool = true })
      return false, why
    end
    advance(st)
    local doing = (st.phase == "up" and "a reflection stands, attacks held")
      or (st.phase == "hit" and "the reflection took a blow, one attack")
      or "casting reflection"
    return true, doing .. ", healing to " .. c.heal .. "%"
  end

  -- Not standing: should a stand start?
  if not low then return false, "health " .. hp .. "% is above the reflection line " .. c.at .. "%" end
  local cool = tonumber(ataxiaTemp.magiReflectCoolUntil)
  if cool and now() < cool then
    local why = "the last stand ended (" .. tostring(ataxiaTemp.magiReflectCoolWhy) .. "); "
      .. string.format("%.0f", cool - now()) .. "s left"
    decide("hold", "no stand: " .. why)
    return false, why
  end
  if hp <= c.floor then
    local why = "health " .. hp .. "% is at or below the floor " .. c.floor .. "%: too late to stand"
    sayOnce("floor", "no stand: " .. why .. ".")
    decide("hold", "no stand: " .. why)
    return false, why
  end
  local isLethal, lwhy = lethal(nil)
  if isLethal then
    sayOnce("lethal", "no stand: LETHAL: " .. lwhy .. ".")
    decide("hold", "no stand: LETHAL: " .. lwhy)
    return false, "LETHAL: " .. lwhy
  end
  if not gmcpUp() and mana() < REFLECT_MANA then
    local why = "mana " .. mana() .. " is below the " .. REFLECT_MANA .. " a reflection costs"
    sayOnce("mana", "no stand: " .. why .. ".")
    decide("hold", "no stand: " .. why)
    return false, why
  end
  local st2 = { since = now(), startHp = hp }
  toPhase(st2, gmcpUp() and "up" or "cast")
  ataxiaTemp.magiReflect = st2
  say("STAND: health " .. hp .. "% with " .. n .. " denizen" .. (n == 1 and "" or "s")
    .. " here -- reflection at me, hold until it takes a blow, one attack, again; to " .. c.heal
    .. "% (floor " .. c.floor .. "%).")
  decide("stand", "health " .. hp .. "% is at or under the line " .. c.at .. "% (or dropping fast) with " .. n
    .. " denizen(s) here: reflection, hold, one attack, again, to " .. c.heal .. "%")
  return true, "stand started"
end

-- The basher's round while a stand holds (basher/001 ataxiaBasher_assembleAttack). Returns
-- "cast" and the command, "hold" and why nothing goes out, "attack" (the class's normal round goes
-- out), or nil when no stand holds.
local BLOCKS = { "paralysis", "entangled", "webbed", "transfixation", "impaled", "bound" }
function ataxiaBasher_magiReflectRound()
  if not ataxiaBasher_magiReflectHolds() then return nil end
  local st = ataxiaTemp.magiReflect
  if st.phase == "up" then return "hold", "a reflection stands: no attack until a blow takes it" end
  if st.phase == "hit" then return "attack", "the reflection took a blow" end
  local affs = (ataxia and ataxia.afflictions) or {}
  for _, a in ipairs(BLOCKS) do
    if affs[a] then
      sayOnce("blocked-" .. a, "no cast: " .. a .. " (reflection is not usable " .. a .. ").")
      return "hold", a
    end
  end
  if not st.castFrom then
    st.castFrom = now()
    say("casting reflection at me.")
  end
  return "cast", "cast reflection at me"
end

-- A reflection stands: the cast line (trigger magi_offense_tracking/025) or gmcp Char.Defences.Add
-- `reflections` (deffing/001 gotDef). Either one; the second is a no-op.
function ataxiaBasher_magiReflectionUp()
  local st = ataxiaTemp and ataxiaTemp.magiReflect
  if not st then return end
  if st.phase ~= "up" then
    toPhase(st, "up")
    st.upAt = st.phaseAt
  end
end

-- The reflection is gone: "All your reflections wink out of existence!" (trigger 026) or gmcp
-- Char.Defences.Remove `reflections` (deffing/001 lostDef). A blow (or our own attack) used it.
function ataxiaBasher_magiReflectionDown()
  local st = ataxiaTemp and ataxiaTemp.magiReflect
  if not st then return end
  st.downAt = now()
  if st.phase == "up" then
    toPhase(st, "hit")
    say("reflection gone -- one attack, then another reflection.")
  end
end
