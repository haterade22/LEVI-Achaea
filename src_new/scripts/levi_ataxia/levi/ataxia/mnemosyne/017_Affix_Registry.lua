--[[mudlet
type: script
name: Affix Registry
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    ============================================================================
    THE AFFIX REGISTRY  (v4.7.511)
    ============================================================================

    User, 2026-11-21, with Ricketts, Splinterbark and Suffering of Abbadon on the wade status:
    "What happened to us planning for the ongoing effects (affixes?) of the wading?"

    There was no plan. Since v4.7.288 an affix got code only after it hurt us, one trigger at a
    time, and nothing said which affixes of THIS run had a response and which had none. Worse,
    the run's affix list (`M.history.affixes`) was written only with telemetry on
    (`onEffectsHeader` returned on `not M._inRun()`), so `M.hasAffix` was always false for a
    player without a tracker token -- the Prey and Sanguine Restoration checks never ran.

    This file holds:
      * `ataxiaTemp.mnemAffixes` -- this RIPPLE's affixes, { [name] = description }, written from
        the "Ongoing effects:" block with telemetry on or off. Each ripple has its own one to three, so
        `M.affixesOver` (004) clears them when the ripple number changes, and at run start and run end
        (until v4.7.597 only the run cleared them: an old Prey refused every retreat of the wade).
      * `M.AFFIX_REGISTRY` -- one row per affix: what our code does about it (`does`), and the
        flags other code reads (`spawnsOnKill`, `spawnName`). A row's text is a claim about OUR code, so each
        names the file that does it.
      * `M.onAffixesSeen(list)` -- records the ripple's affixes and says ONE line per affix and run:
        what we do about it, or "no response" with the game's sentence. An affix with no row is
        visible the first ripple it appears, not after the death it causes.
      * `M.runHasAffix(name)` -- exact name, this ripple, telemetry-independent.
      * `M._spawnHold()` -- the explorer's post-clear hold for the spawn-on-kill affixes.
      * `M.spawnHere()` / `M.spawnAffixOf(name)` -- the spawn of a row with `spawnName` in this room, which
        the basher's target choice (genrunning/002 search_targets) attacks before a normal denizen.
      * `M.runAffixPermanentAffs()` -- "permanent <affliction>" in this ripple's affix sentences
        (Tenderised Flesh, Outcast), read by `M.runPermanentAffs` (004).
]]--

ataxia = ataxia or {}
ataxia.mnemosyne = ataxia.mnemosyne or {}
local M = ataxia.mnemosyne

-- ---------------------------------------------------------------------------
-- The registry. `does` = what our code does about the affix, with the file that does it.
-- Keep a row honest: if a handler is removed, remove or change its row.
-- ---------------------------------------------------------------------------
M.AFFIX_REGISTRY = {
  ["Splinterbark"] = { does = "curing tree off for the ripple (004 onSplinterbarkSeen, trigger 017)" },
  ["Rimewrought"] = { does = "tattoos treated as dead, tree curing and tattoo keep-up off (004, trigger 096)" },
  ["Famine"] = { does = "food top-up on a kill: a corpse while Obligate Carnivore is held, never the horn; the horn without the boon (022 ataxia_hornSatiate, throttled); and a STAT hunger check every 40 s of damage taken in the tower (022 ataxia_famineHungerCheck, via basher/018); the sip clocks of the hit and run and the kite wait 1.25 x (022 ataxia_famineHealStretch); sips and potash count 0.8 (basher/018) (004 onFamineSeen, trigger 097)" },
  ["Haemophiliac"] = { does = "explorer waits for the bleed to clot and 90% HP after a room (008, trigger 029)" },
  ["Last Word"] = { does = "explorer waits for 90% HP after a room (008, triggers 056, 117); escape lines keep one explosion in reserve at 2+ denizens (009, trigger 118)" },
  ["Bravado"] = { does = "shields and barriers counted as useless; hit-and-run at 2 denizens (004, trigger 059)" },
  ["Deluge"] = { does = "no flying: the escape ladder stays on the ground (004, trigger 037)" },
  ["Airborne"] = { does = "no flying: every denizen can follow; kite and escape use ground routes (009 S._canFly)" },
  ["Prey"] = { does = "no ground retreat unless Roll Hide, Terror of the Skies or Maklak's Promise cancels it (009 S._retreatBlock)" },
  ["Sanguine Restoration"] = { does = "Monk battlerage uses Inhibit to stop the pool heal (basher/001); other classes: none" },
  ["Necromantic"] = { does = "a rising thrall makes the explorer re-read the room (trigger 060)" },
  -- "All <type> damage you deal is reduced by N%": trigger 053 records the cut (M.damageNulled).
  ["Fireproof"] = { does = "damage cut recorded (trigger 053)" },
  ["Iceproof"] = { does = "damage cut recorded (trigger 053)" },
  ["Grounded"] = { does = "damage cut recorded (trigger 053)" },
  ["Snakeblood"] = { does = "damage cut recorded (trigger 053)" },
  ["Expansive Lungs"] = { does = "damage cut recorded (trigger 053)" },
  ["Blank Mind"] = { does = "damage cut recorded (trigger 053)" },
  ["Null Magic"] = { does = "damage cut recorded (trigger 053)" },
  ["Steel Skin"] = { does = "damage cut recorded (trigger 053)" },
  -- Ricketts: the live buffer of 2026-11-23 (Monk, kb/raw/live/2026-11-23_ricketts-arm-breaks.txt)
  -- shows both arms break, the swing refused ("You cannot do that because both of your arms must
  -- be whole and unbound."), trigger 344 saying so, and a kick-and-uppercut round 0.4 s later
  -- with one arm still broken. So the existing arm handling is the response. Which event makes
  -- the break (our attack or theirs) is not clear from that log.
  ["Ricketts"] = { does = "SSC mends the breaks; a refused swing with both arms broken is handled (trigger 344)" },
  -- Permanent afflictions from the affix sentence: not counted for the class cure, the blackout
  -- tree or the recovery wait (004 M.runPermanentAffs, v4.7.511).
  ["Tenderised Flesh"] = { does = "permanent tenderskin and sensitivity not counted for cures (004 runPermanentAffs)" },
  ["Outcast"] = { does = "permanent disloyalty not counted for cures (004 runPermanentAffs)" },
  -- A kill can bring a new enemy. The explorer waits for 90% HP after a room (M._spawnHold), so
  -- the spawn, or the next room, does not meet a half-spent health pool.
  ["Deathmarked"] = { spawnsOnKill = true, does = "explorer waits for 90% HP after a room (017 M._spawnHold)" },
  ["Deathbound"] = { spawnsOnKill = true, does = "explorer waits for 90% HP after a room (017 M._spawnHold)" },
  -- `spawnName` (2026-12-11): the spawn's room name, part of the lower-case name. While one is in the room the
  -- basher attacks it before any normal denizen (M.spawnHere, genrunning/002 search_targets), explorer on or off:
  -- each normal kill can make another. Dreambound's spawn is "a manifested nightmare" (OURS, CONFIRMED: "A twisted
  -- nightmare forms in the wake of fresh death" after 6 of 6 normal kills and 0 of 8 nightmare kills, death record
  -- 2026-12-11_144044). Dreamcursed's "nightmarish spirits" are taken to be the same denizen (INFERRED: the same
  -- words as Dreambound's sentence, kb/raw/live/2026-11-23_mnemosyne-affix-library.txt:16-17). The spawns of
  -- Deathmarked, Deathbound and Heretical have no captured room name, so they have no `spawnName`.
  ["Dreambound"] = { spawnsOnKill = true, spawnName = "manifested nightmare",
    does = "a manifested nightmare is attacked before normal denizens (017 M.spawnHere); explorer waits for 90% HP after a room (017 M._spawnHold)" },
  ["Dreamcursed"] = { spawnsOnKill = true, spawnName = "manifested nightmare",
    does = "a manifested nightmare is attacked before normal denizens (017 M.spawnHere); explorer waits for 90% HP after a room (017 M._spawnHold)" },
  ["Heretical"] = { spawnsOnKill = true, does = "explorer waits for 90% HP after a room (017 M._spawnHold)" },
  -- A thornwall stops no move and cuts for about 5% of our health; gravehands stop a move at about 4 of 10
  -- tries and take 1.0s of balance, and the same step goes out again (trigger 125, 008 M.onGraveGrab,
  -- v4.7.593; kb/mechanics/mnemosyne-affixes.md).
  ["Suffering of Abbadon"] = { spawnsOnKill = true, does = "explorer waits for 90% HP after a room (017 M._spawnHold); a move that gravehands stop goes out again at once" },
}

local SPAWN_HOLD_HP = 90 -- the Last Word / Haemophiliac figure (user, 2026-08-02)

local function inTower()
  return ataxiaBasher ~= nil and ataxiaBasher.inMnemosyne == true
end

local function runSet()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.mnemAffixes = ataxiaTemp.mnemAffixes or {}
  return ataxiaTemp.mnemAffixes
end

-- A new ripple, run start and the confirmed run end (M.affixesOver, 004). A resume clears too: the next WADE
-- STATUS re-reads them. `runOver` also forgets which affixes were announced (one line for each in a run).
function M.affixReset(runOver)
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.mnemAffixes = {}
  if runOver or not ataxiaTemp.mnemAffixSaid then ataxiaTemp.mnemAffixSaid = {} end
  ataxiaTemp.mnemAffixGen = (tonumber(ataxiaTemp.mnemAffixGen) or 0) + 1
  if M.explore then M.explore._spawnWait = nil end
end

-- list: { { name, description }, ... } from the "Ongoing effects:" block.
function M.onAffixesSeen(list)
  if type(list) ~= "table" then return end
  local set = runSet()
  for _, a in ipairs(list) do
    local name = type(a) == "table" and a.name
    if type(name) == "string" and name ~= "" and set[name] == nil then
      set[name] = a.description or ""
      ataxiaTemp.mnemAffixGen = (tonumber(ataxiaTemp.mnemAffixGen) or 0) + 1
      ataxiaTemp.mnemAffixSaid = ataxiaTemp.mnemAffixSaid or {}
      if not ataxiaTemp.mnemAffixSaid[name] and not (M._quiet and M._quiet()) and M.echo then
        ataxiaTemp.mnemAffixSaid[name] = true
        local row = M.AFFIX_REGISTRY[name]
        if row and row.does then
          M.echo("Affix <cyan>" .. name .. "<reset>: " .. row.does)
        else
          M.echo("Affix <cyan>" .. name .. "<reset>: <red>no response in our code<reset> -- "
            .. ((a.description and a.description ~= "") and a.description or "(no description)"))
        end
      end
    end
  end
  if M.bonuses and M.bonuses.refresh then pcall(M.bonuses.refresh) end -- its first section is this list
end

-- Is `name` (exact, any case) one of this RIPPLE's affixes? Only the set: the history holds every affix of the
-- run and no ripple number. After a restart of Mudlet the set is empty until the next WADE STATUS, and "not
-- known" is the better answer there: an affix of an old ripple is wrong in most ripples.
function M.runHasAffix(name)
  if type(name) ~= "string" or name == "" then return false end
  local want = name:lower()
  for n in pairs(runSet()) do
    if n:lower() == want then return true end
  end
  return false
end

-- The spawn-on-kill affix of this ripple, or nil.
function M.runSpawnAffix()
  for n in pairs(runSet()) do
    local row = M.AFFIX_REGISTRY[n]
    if row and row.spawnsOnKill then return n end
  end
  return nil
end

-- THE SPAWN FIRST (2026-12-11). Is `name` the spawn of one of this ripple's affixes? Returns the affix, or nil.
function M.spawnAffixOf(name)
  if type(name) ~= "string" or name == "" or not inTower() then return nil end
  local low = name:lower()
  local affixes = {}
  for n in pairs(runSet()) do affixes[#affixes + 1] = n end
  table.sort(affixes)
  for _, n in ipairs(affixes) do
    local row = M.AFFIX_REGISTRY[n]
    if row and row.spawnName and low:find(row.spawnName, 1, true) then return n end
  end
  return nil
end

-- The spawn in this room that the basher attacks before a normal denizen: id, name, affix; or nil. The lowest id
-- when there are two (pairs() has no order; the older spawn). Our own denizens never count.
function M.spawnHere()
  if not inTower() then return nil end
  local dz = ataxia and ataxia.denizensHere
  if type(dz) ~= "table" then return nil end
  local best, bestName, bestAffix
  for id, name in pairs(dz) do
    local affix = M.spawnAffixOf(name)
    if affix and not (ataxiaBasher_isOwnDenizen and ataxiaBasher_isOwnDenizen(name)) then
      local n = tonumber(id)
      if n and (best == nil or n < best) then best, bestName, bestAffix = n, name, affix end
    end
  end
  if not best then return nil end
  return best, bestName, bestAffix
end

-- TRUE while the explorer should wait after a cleared room: a spawn-on-kill affix is up and HP
-- is below SPAWN_HOLD_HP. Second return: the affix name, for the echo.
-- The health clause is the explorer's (008 M._hpHoldWaits): the hidden-health bar
-- (ataxia_hiddenHealBar, 018) and its time bound, so this hold cannot wait without end while our
-- health is hidden (2026-12-04 review). The explorer is the only caller and loads first; without it
-- (a unit test of this file alone) the bar alone applies.
function M._spawnHold()
  if not inTower() then return false end
  local name = M.runSpawnAffix()
  if not name then return false end
  if M._hpHoldWaits then return (M._hpHoldWaits(SPAWN_HOLD_HP)), name end
  local hp = ((ataxiaBasher_safeHpp and ataxiaBasher_safeHpp()) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hpp)) or 100 -- the estimate while health is hidden (basher/018)
  local need = (ataxia_hiddenHealBar and ataxia_hiddenHealBar(SPAWN_HOLD_HP)) or SPAWN_HOLD_HP
  return hp < need, name
end

-- { [affliction] = <affix> } for "permanent <affliction>" in this ripple's affix sentences.
function M.runAffixPermanentAffs()
  local out = {}
  if not M._permanentAffsFrom then return out end
  local names = {}
  for n in pairs(runSet()) do names[#names + 1] = n end
  table.sort(names)
  for _, n in ipairs(names) do
    for _, aff in ipairs(M._permanentAffsFrom(runSet()[n])) do out[aff] = out[aff] or n end
  end
  return out
end

-- `mnem affixes`: this ripple's affixes, each with our response or "no response".
function M.reportAffixRegistry()
  local set = runSet()
  local names = {}
  for n in pairs(set) do names[#names + 1] = n end
  table.sort(names)
  M.echo("<gold>This ripple's affixes (" .. #names .. "):")
  if #names == 0 then
    return cecho("\n  <grey>(none seen yet -- they are read from WADE STATUS after each GO!)")
  end
  for _, n in ipairs(names) do
    local row = M.AFFIX_REGISTRY[n]
    cecho("\n  <cyan>" .. n .. "<reset>: "
      .. ((row and row.does) and ("<green>" .. row.does) or "<red>no response in our code"))
    if set[n] ~= "" then cecho("\n      <grey>" .. set[n]) end
  end
end
