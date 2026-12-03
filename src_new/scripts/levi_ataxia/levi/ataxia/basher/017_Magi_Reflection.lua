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

    ONE MORE BLOW IS TOO MANY (2026-11-30, the Tsol'dasi death, kb/raw/live/
    tsoldasi_mystic_death_2026-11-30.txt; the maintainer: "Recast, no attack"). The reader is
    ataxiaBasher_blowMargin (basher/001): "lethal" (the biggest attack here in 30 s >= our health) or
    "exposed" (two of them >= our health: an attack leaves the reflection down for its equilibrium
    and the recast, 1.56 + 2.34 s OURS, and the mystic struck every 2.5-3 s, OURS, so one blow lands
    unshielded and the next must not kill). With a margin and no reflection standing:
      1. the Magi kite takes the room if it can (in the tower, mnemosyne/018 K.handOff): it leaves
         now, with no hit;
      2. LETHAL only: the flee (outside the tower) or the swarm's retreat (it can act: the explorer
         on, not bound, no retreat block) takes it, as before (a yield, REFLECT_COOL);
      3. otherwise RECAST, NO ATTACK: the hit phase goes straight back to cast.
    With a margin the "one attack" never goes: the 8 s hold (REFLECT_HOLD_MAX) keeps holding, and the
    stand does not end at the heal line. The stand also STARTS on a margin, above `magiReflectAt`.

    WHEN (settings on the saved ataxiaBasher, `or` defaults, so no migration; `bash reflect`):
      start  a Magi, bashing, 1..`magiReflectMax` (1) non-own denizens here, health (minus the
             numbness debt) at or below `magiReflectAt` (50%), or the damage-rate alarm below
             `magiReflectHeal`, or a margin (above). Against several attackers one reflection per
             cast cannot keep up.
      while  the flee (outside the tower), the swarm ladder and the Magi kite (in the tower) do not run.
      end    health back at `magiReflectHeal` (80%) with no margin: normal bashing. No denizen left: done.
      yield  (the flee / ladder / kite has the room for REFLECT_COOL seconds, the reason said): health
             at or below `magiReflectFloor` (15%), ONLY to a path that can act (the kite, the flee, the
             swarm's retreat, the last stand); with none the stand holds and says so. A lethal hit
             with no reflection standing, only to the flee or the swarm's retreat (above). Casting
             for REFLECT_CONFIRM seconds and no reflection rose; mana below 50; more than
             `magiReflectMax` denizens.
      never  a denizen whose name is in REFLECT_PASSERS (a greater elemental) is here: its attacks pass a
             reflection. No stand starts, no attack is held, a running stand ends. Captured: a greater
             earth elemental's attack hit us for 3226 with our reflection up (kb/raw/live/
             reflection_greater_elemental_2026-11-29.txt; user: "Also doesnt work against greater
             elementals"). WHY is UNCONFIRMED (the attack type or the denizen); the list is the user's word.

      never  a denizen that attacks faster than a reflection pays (v4.7.587, ataxiaBasher_magiReflectTooFast
             below): the median gap between its attacks is under half of our cast. An unbound firestorm
             elemental struck about every 1.0 s; the stands spent our equilibrium and it killed us with
             2% of its own health left (kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt).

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
local REFLECT_CAST = 2.34   -- OURS: the cast's equilibrium (BASE 3.00 s)
local PACE_WINDOW = 10      -- seconds of attacks in this room that the pace is read from
local PACE_MIN_HITS = 5     -- fewer attacks than this say nothing about the pace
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

-- How close the next blow here is to killing us (ataxiaBasher_blowMargin, basher/001): "lethal",
-- "exposed" or nil, and the words.
local function margin()
  if not ataxiaBasher_blowMargin then return nil end
  local kind, big, hp, age = ataxiaBasher_blowMargin(LETHAL_MEMORY)
  if not kind then return nil end
  local ago = " (" .. string.format("%.0f", tonumber(age) or 0) .. "s ago)"
  if kind == "lethal" then
    return kind, "one attack here took " .. big .. ago .. ", we have " .. hp
  end
  return kind, "one attack here took " .. big .. ago .. " and we have " .. hp
    .. ": one more blow leaves the next one lethal"
end

local function kite() return ataxia and ataxia.mnemosyne and ataxia.mnemosyne.magiKite end
local function kiteActive()
  local K = kite()
  return K and K.active and K.active() or false
end

-- The kite takes the room (mnemosyne/018 K.handOff): it leaves now, with no hit. True when it did.
local function handOff(hp, why)
  local K = kite()
  if not (K and K.handOff) then return false, "no kite loaded" end
  local okH, took, kwhy = pcall(K.handOff, hp, "the reflection stand: " .. tostring(why))
  if not okH then return false, tostring(took) end
  return took and true or false, kwhy
end

-- A PATH THAT CAN ACT (2026-11-30). The stand hands the room on only to something that will do more
-- than attack: the death of 2026-11-30 yielded to a flee and a kite that were both off, and the round
-- that followed was 11 staffcasts. Outside a no-flee area the flee; in one, the swarm's retreat when
-- it can move us (on, not bound, no retreat block), and at the floor the last stand when one would
-- start. Returns the path's name, or nil and why none can.
local function liveEscape(hpp, atFloor)
  if not (ataxiaBasher_isNoFleeArea and ataxiaBasher_isNoFleeArea()) then return "the flee" end
  local SW = ataxia.mnemosyne and ataxia.mnemosyne.swarm
  local swarmNo
  if not (SW and SW._enabled) then swarmNo = "no swarm tactics loaded"
  elseif not SW._enabled() then swarmNo = (SW._enabledWhyNot and SW._enabledWhyNot()) or "swarm tactics are off"
  elseif SW._bound and SW._bound() then swarmNo = "bound"
  elseif SW._retreatBlock then
    local okB, block = pcall(SW._retreatBlock)
    swarmNo = okB and block or nil
  end
  if not swarmNo then return "the swarm's retreat" end
  local why = "the swarm cannot leave: " .. tostring(swarmNo)
  if atFloor then
    if ataxiaBasher_lastStandWanted and ataxiaBasher_lastStandWanted(hpp) then return "the last stand" end
    why = why .. "; no last stand"
  end
  return nil, why
end

-- The kite's move waits in the queue (mnemosyne/018 ataxiaTemp.magiKiteHold; the same 15 s backstop
-- as the basher's attack hold): no round may go out now.
local function kiteHolds()
  local h = tonumber(ataxiaTemp and ataxiaTemp.magiKiteHold)
  if not h then return false end
  local age = now() - h
  return age >= 0 and age < 15
end

local function toPhase(st, phase)
  st.phase, st.phaseAt = phase, now()
  if phase == "cast" then st.castFrom = nil end
  if phase == "hit" then st.sawEq = nil end
end

-- The clock-driven steps: a hold with no blow on it, and the one attack having gone. With a margin
-- (`m`) the hold does not time out into an attack: the denizen hits the reflection, or health climbs
-- past the margin, or the hit leaves the 30 s window.
local function advance(st, m, mwhy)
  if st.phase == "up" and (now() - (tonumber(st.phaseAt) or now())) >= REFLECT_HOLD_MAX then
    if m then
      sayOnce("holdmargin", "no blow on the reflection in " .. REFLECT_HOLD_MAX .. "s, but " .. tostring(mwhy)
        .. " -- still holding, no attack.")
    else
      toPhase(st, "hit")
      say("no blow on the reflection in " .. REFLECT_HOLD_MAX .. "s -- attacking anyway (our attack ends it).")
    end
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

-- DOES IT ATTACK TOO FAST FOR A REFLECTION? (v4.7.587.) One reflection stops one attack and costs
-- REFLECT_CAST s of equilibrium. With a gap under half of that it stops fewer than one attack in two,
-- and we deal no damage meanwhile. The gap is the MEDIAN of the gaps between the recorded attacks in
-- this room (ataxiaTemp.attackHits, basher/001), so one reflected or absorbed attack does not move it.
-- Damage that is not an attack of the denizen does not count: anything under a fifth of the biggest
-- (bleeding, burning), and the Blazing affix, the same amount every 5 s (OURS: 1351 at 14.89 and 9.92 s;
-- it made an attack every 1.5 s read as one every 1.1 s). Returns why, or nil.
local function isTick(list, h)
  for _, o in ipairs(list) do
    local apart = math.abs((tonumber(o.at) or 0) - (tonumber(h.at) or 0))
    if o.sum == h.sum and apart > 4.5 and apart < 5.5 then return true end
  end
  return false
end

function ataxiaBasher_magiReflectTooFast()
  local list = ataxiaTemp and ataxiaTemp.attackHits
  if type(list) ~= "table" then return nil end
  local room = gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.num
  local t, here, big = now(), {}, 0
  for _, h in ipairs(list) do
    local at = tonumber(h.at) or 0
    if h.room == room and at <= t and (t - at) <= PACE_WINDOW then
      here[#here + 1] = h
      big = math.max(big, tonumber(h.sum) or 0)
    end
  end
  local gaps, last, n = {}, nil, 0
  for _, h in ipairs(here) do
    if (tonumber(h.sum) or 0) * 5 >= big and not isTick(list, h) then
      n = n + 1
      if last then gaps[#gaps + 1] = h.at - last end
      last = h.at
    end
  end
  if n < PACE_MIN_HITS then return nil end
  table.sort(gaps)
  local mid = math.floor(#gaps / 2)
  local gap = (#gaps % 2 == 1) and gaps[mid + 1] or (gaps[mid] + gaps[mid + 1]) / 2
  if gap >= REFLECT_CAST / 2 then return nil end
  return string.format("it attacks every %.1fs and a reflection costs %.1fs: one cast stops fewer than half of the attacks",
    gap, REFLECT_CAST)
end

-- End the stand. opts.cool: a yield, the room is the flee's / ladder's / kite's for REFLECT_COOL.
function ataxiaBasher_magiReflectStop(why, opts)
  if not ataxiaTemp.magiReflect then return false end
  ataxiaTemp.magiReflect = nil
  opts = opts or {}
  if opts.cool then
    ataxiaTemp.magiReflectCoolUntil = now() + REFLECT_COOL
    ataxiaTemp.magiReflectCoolWhy = why
    local to = opts.to or "the flee, the ladder or the kite"
    say("STAND ENDED: " .. tostring(why) .. ". " .. to:sub(1, 1):upper() .. to:sub(2) .. " decides now.")
    decide("yield", tostring(why) .. "; " .. to .. " decides for " .. REFLECT_COOL .. "s")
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
  local m, mwhy = margin()
  local low = hp <= c.at or (hp < c.heal and ataxiaBasher_isDamageRateExtreme and ataxiaBasher_isDamageRateExtreme())
    or m ~= nil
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
  -- Too fast for a reflection: no stand. The kite is still offered the room where the stand would have
  -- offered it (one more blow is too many, or the floor). No cool-down: a slower denizen may stand at once.
  local fast = (st or low) and ataxiaBasher_magiReflectTooFast() or nil
  if fast and not kiteActive() then
    if (m or hp <= c.floor) and not standsUp(st) then
      local took = handOff(hp, mwhy or ("health " .. hp .. "%"))
      if took then
        if st then ataxiaBasher_magiReflectStop(fast .. "; the kite takes the room") end
        return false, "the kite takes the room: " .. fast
      end
    end
    if st then ataxiaBasher_magiReflectStop(fast)
    else sayOnce("fast", "no stand: " .. fast .. " -- attacking."); decide("hold", "no stand: " .. fast) end
    return false, fast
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
      if not m then
        ataxiaBasher_magiReflectStop("health back to " .. hp .. "% (heal line " .. c.heal .. "%), normal bashing")
        return false, "healed"
      end
      -- At the heal line a blow this big still leaves the next one lethal: the stand goes on (attacks
      -- only once two blows no longer kill).
      sayOnce("healmargin", "health " .. hp .. "% is at the heal line, but " .. mwhy .. " -- the stand goes on.")
    end
    if hp <= c.floor then
      local why = "health fell to " .. hp .. "% (floor " .. c.floor .. "%): the reflection is not outpacing it"
      -- THE FLOOR YIELDS ONLY TO A PATH THAT CAN ACT (2026-11-30). The kite first (it leaves now),
      -- then the flee, the swarm's retreat or the last stand. With none, the stand holds: what the
      -- yield used to hand the round to was an attack.
      if not standsUp(st) then
        local took = handOff(hp, why)
        if took then
          ataxiaBasher_magiReflectStop(why .. "; the kite takes the room")
          return false, why .. "; the kite takes the room"
        end
      end
      local to, nowhy = liveEscape(hp, true)
      if to then
        ataxiaBasher_magiReflectStop(why, { cool = true, to = to })
        return false, why
      end
      sayOnce("floorhold", why .. ", and nothing else can act (" .. tostring(nowhy) .. ", no kite): the stand holds.")
      decide("hold", why .. "; nothing else can act (" .. tostring(nowhy) .. "): the stand holds")
    end
    -- RECAST, NO ATTACK (2026-11-30). No reflection stands and one more blow is too many: the kite
    -- leaves if it can; a lethal hit goes to the flee or the swarm's retreat when one can act (as
    -- before v4.7.544); otherwise the "one attack" is not made and the reflection is cast again.
    if m and not standsUp(st) then
      local took = handOff(hp, mwhy)
      if took then
        ataxiaBasher_magiReflectStop((m == "lethal" and "LETHAL: " or "") .. mwhy .. "; the kite takes the room")
        return false, "the kite takes the room"
      end
      if m == "lethal" then
        local to = liveEscape(hp, false)
        if to then
          ataxiaBasher_magiReflectStop("LETHAL: " .. mwhy .. " and no reflection stands", { cool = true, to = to })
          return false, "LETHAL: " .. mwhy
        end
      end
      if st.phase == "hit" then
        toPhase(st, "cast")
        say("RECAST, NO ATTACK: " .. mwhy .. ".")
        decide("recast", mwhy .. ": no attack, the reflection again")
      end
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
    advance(st, m, mwhy)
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
  local up = gmcpUp()
  -- No reflection between us and a blow that leaves the next one lethal: the kite leaves first if it
  -- can (it needs no stand), 2026-11-30.
  if m and not up then
    local took = handOff(hp, mwhy)
    if took then return false, "the kite takes the room: " .. mwhy end
  end
  if hp <= c.floor then
    local why = "health " .. hp .. "% is at or below the floor " .. c.floor .. "%: too late to stand"
    -- Too late only when something else can act (2026-11-30): otherwise the reflection is still
    -- better than the attack that refusing it leaves.
    local to, nowhy = liveEscape(hp, true)
    if to then
      sayOnce("floor", "no stand: " .. why .. "; " .. to .. " decides.")
      decide("hold", "no stand: " .. why .. "; " .. to .. " decides")
      return false, why
    end
    sayOnce("floorstand", "health " .. hp .. "% is at the floor " .. c.floor .. "%, but nothing else can act ("
      .. tostring(nowhy) .. ", no kite): the reflection anyway.")
  end
  if m == "lethal" and not up then
    local to = liveEscape(hp, false)
    if to then
      sayOnce("lethal", "no stand: LETHAL: " .. mwhy .. " and no reflection stands; " .. to .. " decides.")
      decide("hold", "no stand: LETHAL: " .. mwhy .. "; " .. to .. " decides")
      return false, "LETHAL: " .. mwhy
    end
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
  local cause = (hp <= c.at and ("health " .. hp .. "% is at or under the line " .. c.at .. "% (or dropping fast)"))
    or (m and mwhy) or ("health " .. hp .. "% is at or under the line " .. c.at .. "% (or dropping fast)")
  if m and hp > c.at then say("(" .. mwhy .. ": no attack until two blows no longer kill.)") end
  decide("stand", cause .. " with " .. n
    .. " denizen(s) here: reflection, hold, one attack, again, to " .. c.heal .. "%")
  return true, "stand started"
end

-- The kite's move waits in the queue: no round at all (2026-11-30). A stand that handed the room to
-- the kite inside ataxiaBasher_assembleAttack must not let the class round go out behind it: its
-- `queue addclearfull` would delete the step the kite just queued.
local function kiteMoveHeld()
  if kiteHolds() then return "hold", "the Magi kite's move waits in the queue" end
  return nil
end

-- The basher's round while a stand holds (basher/001 ataxiaBasher_assembleAttack). Returns
-- "cast" and the command, "hold" and why nothing goes out, "attack" (the class's normal round goes
-- out), or nil when no stand holds.
local BLOCKS = { "paralysis", "entangled", "webbed", "transfixation", "impaled", "bound" }
function ataxiaBasher_magiReflectRound()
  if not ataxiaBasher_magiReflectHolds() then return kiteMoveHeld() end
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

-- THE DENIZENS OUTPACE THE REFLECTIONS (2026-12-01, user: "Try reflections and stand, but if we are
-- taking too much damage (they attack faster than our reflections) you can also try activate
-- bloodshield"). A reflection absorbs a blow without a `Health lost:` line, so every attack the
-- record holds (ataxiaTemp.attackHits, basher/001 ataxiaBasher_noteAttackHit: the lines of one attack
-- summed) landed past the stand. One per gap is the design: our one attack and the recast leave the
-- reflection down for 1.56 + 2.34 s (OURS) and the mystic struck every 2.5-3 s (OURS, the Tsol'dasi
-- death). OUTPACE_HITS (2) attacks in this room since the last reflection rose (or since the stand
-- began, before any rose) means they attack faster than we recast. Why, or nil. Read by
-- ataxiaBasher_bloodshieldWanted (basher/001). The bloodshield costs equilibrium (0.78 s OURS,
-- kb/raw/live/bloodshield_eq_2026-12-01.txt), so since v4.7.550 it never rides the cast: the
-- reflection goes first, and the gap it closed (ataxiaBasher_magiReflectLastGap, kept when it rises)
-- raises the shield in the hold. In the "hit" phase an outpaced gap makes the shield the round in
-- place of the one attack (advance() reads its equilibrium as the attack gone), then the recast.
local OUTPACE_HITS = 2
function ataxiaBasher_magiReflectOutpaced()
  local st = ataxiaTemp and ataxiaTemp.magiReflect
  if not st then return nil end
  local since = tonumber(st.upAt) or tonumber(st.since)
  local list = ataxiaTemp.attackHits
  if not since or type(list) ~= "table" then return nil end
  local room = gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.num
  local n, sum = 0, 0
  for _, h in ipairs(list) do
    if h.room == room and (tonumber(h.at) or 0) >= since then
      n, sum = n + 1, sum + (tonumber(h.sum) or 0)
    end
  end
  if n < OUTPACE_HITS then return nil end
  return n .. " attacks (" .. sum .. " health) landed past the stand since the last reflection rose: they attack faster than we recast"
end

-- The gap before the reflection that stands now was outpaced: why, or nil. Kept when it rose.
function ataxiaBasher_magiReflectLastGap()
  local st = ataxiaTemp and ataxiaTemp.magiReflect
  if not (st and st.phase == "up") then return nil end
  return st.lastGap
end

-- A reflection stands: the cast line (trigger magi_offense_tracking/025) or gmcp Char.Defences.Add
-- `reflections` (deffing/001 gotDef). Either one; the second is a no-op.
function ataxiaBasher_magiReflectionUp()
  local st = ataxiaTemp and ataxiaTemp.magiReflect
  if not st then return end
  if st.phase ~= "up" then
    -- The gap this reflection closes, counted before upAt moves (v4.7.550): read in the hold.
    st.lastGap = ataxiaBasher_magiReflectOutpaced()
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
