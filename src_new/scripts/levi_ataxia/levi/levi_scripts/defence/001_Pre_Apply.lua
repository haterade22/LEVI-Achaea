--[[mudlet
type: script
name: Pre Apply
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- Defence
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

function getdirectionn()
random_direction = nil
if not gmcp.Room or not gmcp.Room.Info or not gmcp.Room.Info.exits then return end
for k, v in pairs(gmcp.Room.Info.exits) do
  random_direction = k
  break
end
end

-- RESTORATION TO THE LEGS BEFORE THEY BREAK (v4.7.562).
--
-- A restoration chooses its limb when it RESOLVES, 4.0 s after it was applied, not when it is applied:
-- kb/raw/logs/2026-11-01_unknown_earthlord-vs-blademaster_loss_OwkA-G99.txt, rows 470 to 573: applied for the right leg,
-- the left leg broke 3.5 s later, and 0.5 s after that the LEFT leg healed. So a salve that goes on before a double
-- break heals a leg less than 4 s after the break. Players do it ("pre-restoring", classlead #69), and the developer
-- leaves it in the game.
--
-- What it costs: no limb to heal when it resolves = "dissolves into your skin with no effect", and the salve balance is
-- gone for the 4 s all the same (6 of 6 in our logs). It does not take partial damage off a limb. So it is for one
-- moment only: both legs one hit from a break, none broken, and nothing else needs a salve. From that moment to the
-- break the eight cases in our logs took 1.4, 2.4, 2.9, 3.6, 10.9, 13.4, 18.4 and 18.9 s. One salve in 8 s covers seven
-- of them, and the leg then heals 1.7 s after its break on average, not 4. One in 4 s would cover the eighth and leave no
-- salve for anything else.
--
-- The version until v4.7.560 read the counter of another package (`slc.percentages`), which is nil here, so it never ran.
-- It also tumbled; a tumble is a decision about the fight, so it is not here.
local CURE = "restoration to legs"
local EVERY, EVERY_SCALDED = 8, 12 -- scalded: a restoration took 6 s (our logs of 2026-12-02)
local FRESH = 12                   -- a limb hit older than this: nobody works on our limbs now
local STALE = 2                    -- an entry that the server did not use by now goes out of its queue
local SALVE_MAX = 8                -- "You may apply another salve" is lost in a blackout: no salve takes longer than this

-- Each of these needs the salve now, stops it, or makes a closed salve dangerous.
local HOLD = { "slickness", "bloodfire", "anorexia", "heartseed", "hypothermia", "frozen", "calcifiedskull",
  "calcifiedtorso", "mildtrauma", "serioustrauma", "internalbleeding", "crushedthroat", "damagedhead", "mangledhead",
  "aeon", "retardation", "blackout", "stun", "sleeping" }
for _, limb in ipairs({ "leftleg", "rightleg", "leftarm", "rightarm" }) do
  for _, level in ipairs({ "broken", "damaged", "mangled" }) do HOLD[#HOLD + 1] = level .. limb end
end

-- Is the salve balance used? The flag is the two rows of the game (curing_bals/005 and 010). It is saved with the settings,
-- the time is not: a used salve from an old session does not count.
function ataxia_salveUsed()
  if not (ataxia.bals and ataxia.bals.used and ataxia.bals.used.salve == false) then return false end
  local at = ataxiaTemp and ataxiaTemp.salveOnAt
  return (at and getEpoch() - at < SALVE_MAX) and true or false
end

-- Why no salve goes on now, or nil: then it must.
function ataxia_preRestoreHeld()
  local sl, a = selfLimbDamage, ataxia and ataxia.afflictions
  if not (sl and sl.config and sl.config.enabled and sl.config.preRestore) or not a then return "off" end
  if ataxiaBasher and ataxiaBasher.enabled then return "bashing" end
  local now = getEpoch()
  if not sl.lasthitAt or now - sl.lasthitAt > FRESH then return "no limb hit" end
  for _, leg in ipairs({ "left leg", "right leg" }) do
    local d = sl[leg]
    local last = d and d.lastHit or 0 -- 0 = no hit measured: we do not know what the next one does
    if last <= 0 or d.damage + last < 100 then return leg .. " holds" end
  end
  if not ataxia_facingClass() then return "no player" end
  for _, aff in ipairs(HOLD) do
    if a[aff] then return aff end
  end
  if (tonumber(a.burning) or 0) >= 4 then return "burning" end
  if Algedonic and Algedonic.fireClose and Algedonic.fireClose() then return "burning" end -- INCINERATE is near
  -- Anorexia is what comes next, and its cure is a salve.
  if a.asthma and a.impatience then return "a lock grows" end
  if ataxia_salveUsed() then return "salve balance" end
  local st = ataxiaTemp and ataxiaTemp.preRestore
  if st and now - st.at < (a.scalded and EVERY_SCALDED or EVERY) then return "done" end
end

-- Every prompt (trigger 318).
function ataxia_preRestore()
  ataxiaTemp = ataxiaTemp or {}
  local st = ataxiaTemp.preRestore
  if st and st.waiting and getEpoch() - st.at > STALE then
    st.waiting = nil
    -- Two other rules put the same cure in the queue (ataxia/004: a Druid's vines, internal bleeding). Theirs stays.
    local a = ataxia.afflictions
    local theirs = a.internalbleeding or (a.entangled and ataxia_facingClass() == "Druid")
    if not theirs then send("curing queue remove " .. CURE, false) end
    if not st.answered and not ataxiaTemp.preRestoreSilent then
      ataxiaTemp.preRestoreSilent = true
      ataxiaEcho("The game did not answer <cyan>curing queue insert 1 " .. CURE .. "<reset>, and no salve went on.")
    end
  end
  if ataxia_preRestoreHeld() then return false end
  ataxiaTemp.preRestore = { at = getEpoch(), waiting = true }
  send("curing queue insert 1 " .. CURE, false)
  ataxia_boxEcho("BOTH LEGS ONE HIT FROM A BREAK: RESTORATION GOES ON NOW", "black:yellow")
  return true
end

-- A salve went on (trigger curing_bals/010): "legs" is ours, "skin" or "body" is another one and ours still waits.
function ataxia_salveWentOn(where)
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.salveOnAt = getEpoch()
  local st = ataxiaTemp.preRestore
  if st and st.waiting and where == "legs" then st.waiting = nil end
  if Algedonic and Algedonic.earthSalve then Algedonic.earthSalve(where) end
end

-- The answer of the game (trigger pre_apply/001).
function ataxia_preRestoreQueued()
  local st = ataxiaTemp and ataxiaTemp.preRestore
  if st then st.answered = true end
end
