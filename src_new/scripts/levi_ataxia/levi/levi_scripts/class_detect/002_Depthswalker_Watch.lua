--[[mudlet
type: script
name: Depthswalker Watch
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- Class Detect
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- DISPLAY ONLY. Nothing in this file sends a command to the game.
--
-- How two Depthswalkers killed us on 2026-11-03 (fightlogs 102138_Tabethys, rows 8749-9313, a group fight):
--   8.5 s before death  Akri attunes: "reaches past you, plunging Gattan'lier's hunger into your shadow".
--   3.9 s and 2.2 s     "As the scythe comes away, the writhing figure of your shadow clings to the blade."
--                       Kutcher, then Akri: the shadow goes into their phylactery.
--   0.02 s              "Drawing a shadow from a bone phylactery, Akri raises ... and plunges the blade ...":
--                       2,845 raw, all we had left, about 33% of the 8,741 that last read Full.
-- The same strike killed Antoninus (row 6790), failed on him just after his starburst (row 6814), and killed
-- Tabethys on 2026-10-27. It is MUTILATE: AB MUTILATE (kb/raw/abadmin/shadowmancy_mutilate_2400.txt) says
-- "significant health and mana damage", no kill threshold; it kills when its damage is enough, and its size is
-- not measured. The record also says the victim must be in the room, so leaving the room is a possible exit.
-- No log shows that exit tried.
--
-- Trigger determine_class/031 feeds this. ataxia_promptLocks (can(x)/003) shows the label.

dwWatch = dwWatch or {}

-- A TAKEN SHADOW HAS NO END THAT WE KNOW (v4.7.560). The phylactery keeps "the shadows of those they vanquish in battle"
-- until its owner releases one (record 2383), a player names a kill "sometime in the past" as enough (classlead #242),
-- and a true death to a reap or a cull gives them the shadow too (#197, live: "only harvest a shadow on a truedeath, not
-- starburst"). Until v4.7.560 we forgot a holder after 60 s and at our own death, which is when they take one.
-- So a holder stays until their phylactery strike lands on us. They are on the prompt for HOLD seconds, and after that only
-- while they are here or are our target.
local HOLD = 60
-- Seconds before the same attune gets a new box.
local REPEAT = 30
-- A strike and its shadow line arrive in one packet (rows 9056 and 9059, 9155 and 9158).
local PACKET = 0.25
-- Under this health percent, the label also shows the number.
local LOW = 50

-- Transient, on ataxiaTemp. A restart empties it.
--   holders[name] = when that person took our shadow
--   attuned[name] = when that person last attuned to us
local function state()
  ataxiaTemp = ataxiaTemp or {}
  local st = ataxiaTemp.dwWatch
  if not st then
    st = { holders = {}, attuned = {} }
    ataxiaTemp.dwWatch = st
  end
  return st
end

-- One game line. `text` is what the trigger's pattern matched, and `name` is its capture.
function dwWatch.onLine(text, name)
  local st, now = state(), getEpoch()
  if text:find("reaches past you", 1, true) then
    if not st.attuned[name] or now - st.attuned[name] >= REPEAT then
      ataxia_boxEcho(name .. " attuned to you", "NavajoWhite:a_darkmagenta")
    end
    st.attuned[name] = now
  elseif text:find("clings to the blade", 1, true) then
    local who = (st.striker and now - st.strikeAt <= PACKET) and st.striker or "?"
    st.holders[who] = now
    ataxia_boxEcho("Shadow taken: " .. who .. " - leave, or stay above 40%", "white:red")
  elseif text:find("bone phylactery", 1, true) then
    st.spender, st.spendAt = name, now
  elseif text:find("piercing agony", 1, true) then
    -- The strike landed on us and we still read this line: that holder has spent our shadow.
    if st.spender and now - st.spendAt <= PACKET then st.holders[st.spender] = nil end
  elseif text:find("You have been slain", 1, true) then
    -- `name` is who killed us. Their scythe strike in the same packet took our shadow.
    if st.striker and name == st.striker and now - st.strikeAt <= PACKET then st.holders[name] = now end
    st.holders["?"], st.attuned, st.striker, st.spender = nil, {}, nil, nil
  else
    st.striker, st.strikeAt = name, now
  end
end

local function near(who)
  if type(target) == "string" and target:lower() == who:lower() then return true end
  local here = ataxia and ataxia.playersHere
  if type(here) ~= "table" then return false end
  for _, p in pairs(here) do
    if type(p) == "string" and p:lower() == who:lower() then return true end
  end
  return false
end

-- "SHADOW(Akri,Kutcher)", with " 38%" under LOW, or nil with no shadow held.
function dwWatch.promptLabel()
  local st = ataxiaTemp and ataxiaTemp.dwWatch
  if not st then return nil end
  local now, names = getEpoch(), {}
  for who, at in pairs(st.holders) do
    if now - at < HOLD or near(who) then names[#names + 1] = who end
  end
  if #names == 0 then return nil end
  table.sort(names)
  local label = "SHADOW(" .. table.concat(names, ",") .. ")"
  local pct = ataxia and ataxia.vitals and tonumber(ataxia.vitals.hpp)
  if pct and pct < LOW then label = label .. " " .. pct .. "%" end
  return label
end
