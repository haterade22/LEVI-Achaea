--- test_basher_diagnose_shield.lua -- the round's DIAGNOSE yields to the shield and to an escape
--
-- The review record docs/reviews/review-refresh-2026-12-03.md ("Defects that the work met"): with two
-- or more hidden afflictions the basher's round (basher/001 attackRound) sent
-- `queue addclear freestand diagnose` and returned ABOVE the shield arm. On the first round of a last
-- stand that DIAGNOSE went out instead of `touch shield`, and the stand then waited LAST_STAND_RESEND
-- (3 s) with no shield queued. It also asked only the `activeOnly` escape check, so a pull's hit,
-- DYING FAST and the panic floor let it spend the equilibrium; every other DIAGNOSE (004
-- confirmedUnknownAff, trigger 348, S._diagnose) asks the full predicate ataxia_escapeOwnsEq.
--
-- These tests run the real basher/001 round and danger level. All test files share ONE Lua state:
-- every global replaced here is restored at the end, under pcall.

local mock = require("mock_mudlet")

local NAMES = {
  "ataxia", "ataxiaBasher", "ataxiaTemp", "ataxiaTables", "gmcp", "getEpoch", "ataxiaEcho",
  "ataxia_escapeOwnsEq", "ataxiaBasher_assembleAttack", "ataxiaBasher_bashingFuncs", "ataxiaBasher_canShield",
  "ataxiaBasher_dmgSamples", "ataxiaWhy", "ataxia_mindseyeRound", "ataxia_proneShieldHolding",
  "ataxia_proneShieldHeldSay", "ataxia_proneShieldHoldStart", "sent_diagnose", "mnemBravado", "mnemRimewrought",
  "ataxia_lockComponents",
  "get_Battlerage", "ataxiaBasher_magiReflectHolds", "ataxia_numbDebtNote", "ataxia_decision",
  "ataxia_Players_Update", "target", "targetIshere", "ataxia_sendCuringPriority", "ataxia_treeOnlyPermanent",
}
local saved = {}
for _, n in ipairs(NAMES) do saved[n] = _G[n] end
local savedContains = table.contains
-- The second pass loads the real ataxia/003 (the prone-shield hold) and mnemosyne/009 (the escape
-- predicate): every global they define or replace is put back from this copy.
local G0 = {}
for k, v in pairs(_G) do G0[k] = v end

local function restore()
  for _, n in ipairs(NAMES) do _G[n] = saved[n] end
  for k in pairs(_G) do if G0[k] == nil then _G[k] = nil end end
  for k, v in pairs(G0) do if rawget(_G, k) ~= v then _G[k] = v end end
  table.contains = savedContains
end

local clock = 50000
getEpoch = function() return clock end
function ataxiaEcho() end
function get_Battlerage() end
table.contains = table.contains or function(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end

ataxia = { settings = { separator = ";" }, vitals = { hpp = 100, maxhp = 5000 }, afflictions = {}, defences = {} }
ataxiaBasher = {}
ataxiaTemp = {}
ataxiaTables = {}
gmcp = {
  Room = { Info = { area = "Test Bashing Area", num = 1234 } },
  Char = { Status = { class = "Serpent", level = "80 " }, Vitals = {} },
  IRE = { Target = { Info = {} } },
}

local okLoad, errLoad = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/basher/001_Bashing_Functions.lua")
if not okLoad then restore(); error("Failed to load basher/001: " .. tostring(errLoad)) end

-- The escape predicate, modelled on mnemosyne/009 ataxia_escapeOwnsEq: "stand" from the last stand's
-- own flags (S._standOwnsMove), the test's kind otherwise; "dying" and "panic" only without activeOnly.
local escapeKind = nil
local function escapeStub(activeOnly)
  local T = ataxiaTemp or {}
  if T.lastStandAt and not (ataxia.defences and ataxia.defences.shield) then
    return true, "a last-stand shield waits for the equilibrium", "stand"
  end
  if escapeKind and not (activeOnly and (escapeKind == "dying" or escapeKind == "panic")) then
    return true, "test escape (" .. escapeKind .. ")", escapeKind
  end
  return false
end

local rounds = 0
local function fresh(area, hpp)
  mock.reset()
  clock = clock + 1000
  escapeKind, rounds = nil, 0
  sent_diagnose = nil
  ataxia.afflictions = { unknown = 2 }
  -- One lock affliction known (2026-12-04): a hidden venom can be the next, so the DIAGNOSE is wanted
  -- (ataxiaBasher_diagnoseWorth). The gate's own tests are in test_basher_diagnose_gate.lua.
  ataxia_lockComponents = function() return { "ast" } end
  ataxia.defences = {}
  ataxia.vitals = { hpp = hpp, maxhp = 5000, rage = 0, bal = true, eq = true }
  ataxiaTemp = {}
  ataxiaBasher.enabled = true
  ataxiaBasher.inMnemosyne = (area == "")
  ataxiaBasher.fleeThresholdPct, ataxiaBasher.shieldThresholdPct = 25, 40
  ataxiaBasher.lastStand, ataxiaBasher.lastStandRelease, ataxiaBasher.shieldBreakers = nil, nil, nil
  ataxiaBasher.shieldRecord, ataxiaBasher.fleeFromPlayers = nil, nil
  ataxiaBasher_dmgSamples = {}
  ataxia.denizensHere = { [101] = "a tash'la warrior", [102] = "a tash'la interceptor" }
  ataxia.mnemosyne = nil
  mnemBravado, mnemRimewrought = nil, nil
  ataxiaWhy, ataxia_decision = nil, nil
  ataxia_mindseyeRound, ataxia_proneShieldHolding, ataxia_proneShieldHeldSay = nil, nil, nil
  ataxiaBasher_magiReflectHolds, ataxia_numbDebtNote = nil, nil
  ataxia_escapeOwnsEq = escapeStub
  ataxiaBasher_canShield = function() return area ~= "" end -- the tower: denizens on the list
  ataxiaBasher_bashingFuncs = { Serpent = "tAttack" }
  -- MODELLED ON ataxiaBasher_assembleAttack (basher/001): its DIAGNOSE hold (the real
  -- ataxiaBasher_diagnoseRoundHold), then the class round counted. The real round runs in
  -- test_wade_map_escape_2026_12_04.lua ("the DIAGNOSE wait holds an ordinary attack only").
  ataxiaBasher_assembleAttack = function()
    if ataxiaBasher_diagnoseRoundHold() then return end
    rounds = rounds + 1
  end
  gmcp.Room.Info.area = area
end

local function round()
  mock.sent_commands = {}
  ataxiaBasher_attack()
  return table.concat(mock.sent_commands, " | ")
end

local function has(s, needle) return s:find(needle, 1, true) ~= nil end

local ok, err = pcall(function()
  describe("the round's DIAGNOSE yields to the shield (review 2026-12-03)", function()
    it("the first round of a last stand sends the shield, not the DIAGNOSE", function()
      fresh("", 20) -- the tower, no way out, critical health
      local s = round()
      expect(ataxiaTemp.lastStandAt ~= nil).toBeTrue()
      expect(has(s, "queue addclear freestand touch shield")).toBeTrue()
      expect(has(s, "diagnose")).toBeFalse()
      -- the stand's resend window: nothing goes out, and no DIAGNOSE replaces the queued shield
      clock = clock + 1
      expect(has(round(), "diagnose")).toBeFalse()
    end)

    it("the spike guard's one-cycle shield goes before the DIAGNOSE", function()
      fresh("Test Bashing Area", 35) -- under the 40% shield line, above the 25% flee line
      local s = round()
      expect(s).toBe("queue addclear freestand touch shield")
    end)
  end)

  describe("the round's DIAGNOSE asks the full escape predicate", function()
    it("DYING FAST: no DIAGNOSE, the round goes on", function()
      fresh("Test Bashing Area", 100)
      escapeKind = "dying"
      expect(round()).toBe("")
      expect(rounds).toBe(1)
      expect(ataxiaTemp.diagAskedAt).toBeNil()
    end)

    it("a pull's hit: no DIAGNOSE, the hit goes", function()
      fresh("Test Bashing Area", 100)
      escapeKind = "pull"
      expect(round()).toBe("")
      expect(rounds).toBe(1)
    end)

    it("nothing owns the equilibrium: the DIAGNOSE goes, the round waits for its answer, then attacks", function()
      fresh("Test Bashing Area", 100)
      expect(round()).toBe("queue addclear freestand diagnose")
      expect(rounds).toBe(0)
      expect(round()).toBe("") -- the answer has not come: no round may delete the queued DIAGNOSE
      expect(rounds).toBe(0)
      ataxiaBasher_diagnoseAnswered() -- 004 afflictionList: the game's full list
      ataxia.afflictions.unknown = 2 -- two new hidden ones at once: the gap still holds the next DIAGNOSE
      expect(round()).toBe("")
      expect(rounds).toBe(1)
    end)
  end)

  -- The other automatic senders of `cq all` + DIAGNOSE: the greater fire elemental triggers
  -- (unknown_checks 005 and 006, which sent the `diag` alias) and the lost auto-follow (update_stuff/001).
  local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/unknown_checks/"
  local function fire(file)
    mock.sent_commands = {}
    local okT, errT = pcall(dofile, TRIG .. file)
    if not okT then error(errT, 0) end
    return table.concat(mock.sent_commands, " | ")
  end

  describe("the fire elemental triggers ask the same rule (ataxiaBasher_cqDiagnose)", function()
    it("a scald while a last stand's shield is queued: no cq all, no DIAGNOSE", function()
      fresh("", 20)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      ataxiaTemp.lastStandAt = clock
      expect(fire("005_FIRE_SCALD.lua")).toBe("")
    end)

    it("a scald in blackout while the escape owns the equilibrium: the tree only, with no cq all", function()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      ataxia.afflictions.blackout = true
      escapeKind = "dying"
      expect(fire("005_FIRE_SCALD.lua")).toBe("touch tree")
    end)

    it("a scald with nothing queued: cq all, then DIAGNOSE, as before", function()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      expect(fire("005_FIRE_SCALD.lua")).toBe("cq all | diagnose")
    end)

    it("a burn in blackout during a pull chain: no cq all, no DIAGNOSE", function()
      fresh("", 100)
      ataxia_sendCuringPriority = function() end
      ataxia.afflictions.blackout = true
      ataxiaTemp.swarmHold = true
      expect(fire("006_FIRE_ABLAZE.lua")).toBe("")
      ataxiaTemp.swarmHold = nil
      expect(fire("006_FIRE_ABLAZE.lua")).toBe("cq all | diagnose")
    end)
  end)

  describe("the lost auto-follow asks the same rule", function()
    it("no DIAGNOSE and no freestand walkto while a last stand's shield is queued", function()
      fresh("Test Bashing Area", 30)
      local okL, errL = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/update_stuff/001_ataxia_Players_Update.lua")
      if not okL then error(errL, 0) end
      target, targetIshere = nil, nil
      gmcp.Char.Status.name = "Levi"
      gmcp.Room.Players = { { name = "Levi", fullname = "Levi" } }
      ataxiaTemp.autoFollow = "Leader"
      ataxiaTemp.lastStandAt = clock
      mock.sent_commands = {}
      ataxia_Players_Update("gmcp.Room.Players")
      expect(table.concat(mock.sent_commands, " | ")).toBe("")
      ataxiaTemp.lastStandAt = nil
      ataxia_Players_Update("gmcp.Room.Players")
      expect(table.concat(mock.sent_commands, " | ")).toBe("diagnose | queue addclear freestand walkto Leader")
    end)
  end)

  -- ---------------------------------------------------------------------------------------------
  -- The second pass of the review (2026-12-03): five more cases of the same rule.
  -- ---------------------------------------------------------------------------------------------
  local function count(s, needle)
    local n, i = 0, 1
    while true do
      local a, b = s:find(needle, i, true)
      if not a then return n end
      n, i = n + 1, b + 1
    end
  end

  describe("a stand holds only while it is live (ataxiaBasher_lastStandLive)", function()
    it("a stand older than LAST_STAND_MAX (30 s): the scald sends cq all and DIAGNOSE", function()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      ataxiaTemp.lastStandAt = clock - 31 -- no basher round ended it (a death, a pause)
      expect(fire("005_FIRE_SCALD.lua")).toBe("cq all | diagnose")
      ataxiaTemp.lastStandAt = clock - 29 -- still live: held, as before
      expect(fire("005_FIRE_SCALD.lua")).toBe("")
    end)

    it("the autobasher off (a stand from the bash key): a stand of 5 s still holds", function()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      ataxiaTemp.lastStandAt = clock - 5
      ataxiaBasher.enabled = false
      expect(fire("005_FIRE_SCALD.lua")).toBe("")
    end)

    it("a stand in a shield-safe room keeps its own cap (STAND_MAX), as lastStandHolding does", function()
      fresh("", 100)
      ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSafe = clock - 60, true
      expect(ataxiaBasher_lastStandLive()).toBeTrue()
      ataxiaTemp.lastStandAt = clock - (ataxiaBasher_SHIELD_SAFE.STAND_MAX + 1)
      expect(ataxiaBasher_lastStandLive()).toBeFalse()
    end)

    it("trigger 348 while bashing: a live stand holds, a stale one does not", function()
      fresh("", 100)
      ataxiaTemp.lastStandAt = clock - 1
      mock.sent_commands = {}
      expect((ataxiaBasher_onConcentrateLine())).toBe("held")
      ataxiaTemp.lastStandAt = clock - 40
      expect((ataxiaBasher_onConcentrateLine())).toBe("sent")
    end)
  end)

  describe("the escape check fails closed", function()
    it("an error in ataxia_escapeOwnsEq: no cq all, no DIAGNOSE, and the reason names the error", function()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      ataxia_escapeOwnsEq = function() error("boom") end
      expect(fire("005_FIRE_SCALD.lua")).toBe("")
      local why = ataxiaBasher_queueOwnedWhy()
      expect(why ~= nil and why:find("the escape check failed", 1, true) ~= nil).toBeTrue()
    end)

    -- 2026-12-04: the hold had no end; a code fault errors on every call.
    it("errors for 30 s in a row: one echo, and then the senders go", function()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      local echoes = {}
      ataxiaEcho = function(m) echoes[#echoes + 1] = m end
      ataxia_escapeOwnsEq = function() error("boom") end
      expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()
      for _ = 1, 5 do                                    -- asked every 5 s: one run of errors
        clock = clock + 5
        expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()
      end
      clock = clock + 4                                  -- 29 s after the first error: still held
      expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()
      clock = clock + 2                                  -- 31 s
      expect(ataxiaBasher_queueOwnedWhy()).toBeNil()
      expect(fire("005_FIRE_SCALD.lua")).toBe("cq all | diagnose")
      expect(#echoes).toBe(1)
      -- The check answers again: a new error holds again from its start.
      ataxia_escapeOwnsEq = escapeStub
      expect(ataxiaBasher_queueOwnedWhy()).toBeNil()
      ataxia_escapeOwnsEq = function() error("boom") end
      expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()
      ataxiaEcho = function() end
    end)

    it("errors in a row only: one old error and a new one 100 s later hold again", function()
      fresh("", 100)
      ataxia_escapeOwnsEq = function() error("boom") end
      expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()
      clock = clock + 100                                -- nothing asked in between
      expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()
      clock = clock + 4                                  -- 4 s later: the same run, still held
      expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()
    end)

    -- Second review, 2026-12-04: with a 5 s gap, calls 10 s apart started a new run each time (no end).
    it("a fault that errors on every call, asked every 10 s: the bound still ends the hold", function()
      fresh("", 100)
      ataxia_escapeOwnsEq = function() error("boom") end
      expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()  -- t = 0
      clock = clock + 10
      expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()  -- 10
      clock = clock + 10
      expect(ataxiaBasher_queueOwnedWhy() ~= nil).toBeTrue()  -- 20
      clock = clock + 10
      expect(ataxiaBasher_queueOwnedWhy()).toBeNil()           -- 30: over
      clock = clock + 60
      expect(ataxiaBasher_queueOwnedWhy()).toBeNil()           -- stays over until the check answers
    end)
  end)

  -- 2026-12-04: a STANDING shield (no stand, no prone) also waits in the freestand queue.
  describe("a standing queued shield holds the DIAGNOSE senders for 4 s", function()
    it("the SLC or kill-alarm shield, standing: no cq all until it is up or 4 s pass", function()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      mock.sent_commands = {}
      expect((ataxiaBasher_queueShield(false))).toBeTrue()
      expect(ataxiaBasher_queueOwnedWhy()).toBe("a shield is queued")
      expect(fire("005_FIRE_SCALD.lua")).toBe("")
      ataxia.defences.shield = true                      -- it went up
      expect(ataxiaBasher_queueOwnedWhy()).toBeNil()
      ataxia.defences.shield = nil
      clock = clock + 4                                  -- it never went up (refused, deleted)
      expect(ataxiaBasher_queueOwnedWhy()).toBeNil()
    end)
  end)

  -- 2026-12-04: a death ends the stand; before, only a basher round did, and the death turns the basher off.
  describe("a death ends the last stand", function()
    it("ataxiaBasher_onDeath clears lastStandAt, also with the autobasher off", function()
      fresh("", 100)
      local okA, errA = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/genrunning/001_Bashing_API.lua")
      if not okA then error(errA, 0) end
      ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt = clock - 1, clock - 1
      ataxiaTemp.shieldQueuedAt = clock - 1
      ataxiaBasher.enabled = false
      ataxiaBasher_onDeath(true)
      expect(ataxiaTemp.lastStandAt).toBeNil()
      expect(ataxiaTemp.shieldQueuedAt).toBeNil()
      expect(ataxiaBasher_queueOwnedWhy()).toBeNil()
    end)
  end)

  describe("one scald, one DIAGNOSE; the echo throttle keys on the hold", function()
    it("a scald in blackout with nothing queued: one cq all + DIAGNOSE, and the tree", function()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      ataxia.afflictions.blackout = true
      local s = fire("005_FIRE_SCALD.lua")
      expect(count(s, "diagnose")).toBe(1)
      expect(has(s, "touch tree")).toBeTrue()
    end)

    it("two sources, the same hold, within 5 s: one echo", function()
      fresh("", 100)
      local echoes = 0
      ataxiaEcho = function() echoes = echoes + 1 end
      ataxiaTemp.swarmHold = true
      mock.active_timers = {}
      ataxiaBasher_cqDiagnose("a greater fire elemental's scald")
      ataxiaBasher_cqDiagnose("a greater fire elemental's burn, blackout")
      mock.fire_timers()
      ataxiaEcho = function() end
      expect(echoes).toBe(1)
    end)

    -- v4.7.608: the gag Denizen Clean-up 2 now deletes the scald line, and an echo made in that
    -- trigger pass goes with the line.
    it("the 'DIAGNOSE held' echo comes after the trigger pass (a tempTimer(0)), not inside it", function()
      fresh("", 100)
      local echoes = {}
      ataxiaEcho = function(m) echoes[#echoes + 1] = m end
      ataxiaTemp.swarmHold = true
      mock.active_timers = {}
      ataxiaBasher_cqDiagnose("a greater fire elemental's scald")
      expect(#echoes).toBe(0)
      mock.fire_timers()
      ataxiaEcho = function() end
      expect(#echoes).toBe(1)
      expect(echoes[1]:find("DIAGNOSE held", 1, true) ~= nil).toBeTrue()
    end)
  end)

  -- The real prone-shield hold (ataxia/003), loaded once for this pass.
  local okP, errP = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/ataxia/003_Queueing_Related.lua")
  if not okP then error("failed to load ataxia/003: " .. tostring(errP), 0) end
  local realProneHolding = ataxia_proneShieldHolding

  describe("the prone-shield hold owns the queue (ataxia_proneShieldHolding)", function()
    local function prone()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      ataxia_proneShieldHolding = realProneHolding
      ataxia.afflictions.prone = true
      ataxiaTemp.proneShieldHold = { at = clock - 1 } -- the SLC auto-shield queued stand + touch shield
    end

    it("prone, stand and shield queued, no last stand: a scald sends no cq all and no DIAGNOSE", function()
      prone()
      expect(ataxiaTemp.lastStandAt).toBeNil()
      expect(fire("005_FIRE_SCALD.lua")).toBe("")
      expect(ataxiaBasher_queueOwnedWhy()).toBe("a stand and a shield wait in the queue (prone-shield hold)")
      expect((ataxiaBasher_onConcentrateLine())).toBe("held")
    end)

    it("the hold past its bound ends itself with its reason; then the DIAGNOSE goes", function()
      prone()
      ataxiaTemp.proneShieldHold.at = clock - (ataxia_PRONE_SHIELD_HOLD_SECS + 1)
      expect(fire("005_FIRE_SCALD.lua")).toBe("cq all | diagnose")
      expect(ataxiaTemp.proneShieldHold).toBeNil()
    end)

    -- 2026-12-04: trigger 348 deletes its line, and an echo in that pass goes with it.
    it("the hold's end echo comes after the trigger pass (a tempTimer(0)), not inside it", function()
      prone()
      ataxiaTemp.proneShieldHold.at = clock - (ataxia_PRONE_SHIELD_HOLD_SECS + 1)
      local echoes = {}
      ataxiaEcho = function(m) echoes[#echoes + 1] = m end
      mock.active_timers = {}
      ataxiaBasher_queueOwnedWhy()
      expect(#echoes).toBe(0)
      mock.fire_timers()
      ataxiaEcho = function() end
      expect(#echoes >= 1 and echoes[1]:find("SHIELD HOLD ends", 1, true) ~= nil).toBeTrue()
    end)
  end)

  -- The real escape predicate (mnemosyne/009): its "stand" answer reads the same live rule.
  ataxia.mnemosyne = {}
  local okM, errM = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/009_Swarm_Tactics.lua")
  if not okM then error("failed to load mnemosyne/009: " .. tostring(errM), 0) end
  local realEscape = ataxia_escapeOwnsEq
  local realS = ataxia.mnemosyne.swarm

  describe("mnemosyne/009 S._standOwnsMove asks the same live rule", function()
    it("a live stand owns the move, also with the autobasher off; a stale stand does not", function()
      fresh("", 100)
      ataxia.mnemosyne = { swarm = realS }
      ataxiaTemp.lastStandAt = clock - 1
      expect(realS._standOwnsMove() ~= nil).toBeTrue()
      ataxiaTemp.lastStandAt = clock - 40
      expect(realS._standOwnsMove()).toBeNil()
      ataxiaTemp.lastStandAt = clock - 1
      ataxiaBasher.enabled = false
      expect(realS._standOwnsMove() ~= nil).toBeTrue()
    end)

    it("through the real ataxia_escapeOwnsEq: a stale stand holds no DIAGNOSE", function()
      fresh("", 100)
      ataxia.mnemosyne = { swarm = realS }
      ataxia_escapeOwnsEq = realEscape
      ataxiaTemp.lastStandAt = clock - 1
      local live = ataxiaBasher_queueOwnedWhy()
      expect(live ~= nil and live:find("last-stand shield", 1, true) ~= nil).toBeTrue()
      ataxiaTemp.lastStandAt = clock - 40
      expect(ataxiaBasher_queueOwnedWhy()).toBeNil()
    end)
  end)

  describe("the lost auto-follow asks again while it is held (one timer, one echo)", function()
    local function lost()
      fresh("Test Bashing Area", 30)
      local okL, errL = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/update_stuff/001_ataxia_Players_Update.lua")
      if not okL then error(errL, 0) end
      target, targetIshere = nil, nil
      gmcp.Char.Status.name = "Levi"
      gmcp.Room.Players = { { name = "Levi", fullname = "Levi" } }
      ataxiaTemp.autoFollow = "Leader"
      ataxiaTemp.lastStandAt = clock
    end
    local function timers()
      local n, id = 0, nil
      for k in pairs(mock.active_timers) do n, id = n + 1, k end
      return n, id
    end
    -- Fire the one armed timer as Mudlet does: it is gone, then its function runs.
    local function fireOne()
      local n, id = timers()
      expect(n).toBe(1)
      local t = mock.active_timers[id]
      mock.active_timers[id] = nil
      t.callback()
    end

    it("held: one timer armed; a second Room.Players and the retry re-arm it, never stack it; one echo", function()
      lost()
      local echoes = 0
      ataxiaEcho = function() echoes = echoes + 1 end
      mock.sent_commands = {}
      ataxia_Players_Update("gmcp.Room.Players")
      expect((timers())).toBe(1)
      ataxia_Players_Update("gmcp.Room.Players")
      expect((timers())).toBe(1)
      fireOne() -- still held
      expect((timers())).toBe(1)
      expect(echoes).toBe(1)
      expect(table.concat(mock.sent_commands, " | ")).toBe("")
      -- the stand is over: the retry walks back, and no timer is left
      ataxiaTemp.lastStandAt = nil
      fireOne()
      ataxiaEcho = function() end
      expect(table.concat(mock.sent_commands, " | ")).toBe("diagnose | queue addclear freestand walkto Leader")
      expect((timers())).toBe(0)
      expect(ataxiaTemp.autoFollowRetryT).toBeNil()
    end)

    it("the leader comes back while held: the retry ends with no send", function()
      lost()
      mock.sent_commands = {}
      ataxia_Players_Update("gmcp.Room.Players")
      expect((timers())).toBe(1)
      ataxia.playersHere = { "Leader" }
      fireOne()
      expect(table.concat(mock.sent_commands, " | ")).toBe("")
      expect((timers())).toBe(0)
    end)
  end)
  -- Third pass of the review (2026-12-03).
  describe("third pass: the stand readers agree (hit-and-run refusal, shield-safe cap)", function()
    it("S._hitRunRefusal: a stand 40 s old holds nothing, one 1 s old does", function()
      fresh("", 100)
      ataxia.mnemosyne = { swarm = realS }
      ataxiaTemp.lastStandAt = clock - 40
      local r40 = realS._hitRunRefusal(100)
      expect(r40 ~= "a last stand holds").toBeTrue()
      ataxiaTemp.lastStandAt = clock - 1
      ataxia.defences = { shield = true } -- _standOwnsMove answers nil with a shield up
      expect((realS._hitRunRefusal(100))).toBe("a last stand holds")
    end)

    it("ataxiaBasher_lastStandLive: an ordinary stand in a shield-safe room takes the 120 s cap", function()
      fresh("", 100)
      ataxiaBasher.shieldRecord = {
        ["tash'la warrior"] = { blocked = 5, broke = 0 }, ["tash'la interceptor"] = { blocked = 5, broke = 0 },
      }
      ataxiaTemp.lastStandAt = clock - 60 -- past the 30 s cap, inside the 120 s one; lastStandSafe is not set
      expect(ataxiaTemp.lastStandSafe).toBeNil()
      expect(ataxiaBasher_standSafeHold()).toBeTrue()
      expect(ataxiaBasher_lastStandLive()).toBeTrue()
      ataxiaTemp.lastStandPassHits = 1 -- a hit passed the shield: back to the 30 s cap
      expect(ataxiaBasher_lastStandLive()).toBeFalse()
    end)
  end)

  describe("third pass: 004 confirmedUnknownAff asks the basher's one queue rule", function()
    it("a prone-shield hold: the second unknown affliction sends no diagnose", function()
      fresh("", 100)
      ataxia_proneShieldHolding = realProneHolding
      ataxia_escapeOwnsEq = function() return false end
      local okA, errA = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/004_Aff_gains_losses.lua")
      if not okA then error(errA, 0) end
      ataxia.afflictions = { unknown = 1, prone = true }
      ataxiaTemp.proneShieldHold = { at = clock }
      line = "You feel a strange affliction."
      mock.sent_commands = {}
      confirmedUnknownAff()
      expect(table.concat(mock.sent_commands, " | ")).toBe("")
      expect(ataxiaTemp.diagAskedAt).toBeNil()
      ataxiaTemp.proneShieldHold = nil -- the hold is over: the diagnose goes
      ataxia.afflictions.prone = nil
      confirmedUnknownAff()
      expect(table.concat(mock.sent_commands, " | ")).toBe("queue add free diagnose")
      ataxiaTemp.diagAskedAt, ataxiaTemp.diagWaitUntil = nil, nil
    end)
  end)

  describe("third pass: one scald in blackout sends one cq all", function()
    it("blackout, nothing held: exactly one cq all among the sends", function()
      fresh("", 100)
      ataxia_sendCuringPriority, ataxia_treeOnlyPermanent = function() end, nil
      ataxia.afflictions.blackout = true
      local s = fire("005_FIRE_SCALD.lua")
      expect(count(s, "cq all")).toBe(1)
      expect(has(s, "touch tree")).toBeTrue()
    end)
  end)

  describe("third pass: the auto-follow retry gives up after 20 tries", function()
    it("a hold that never lifts: no timer after the 20th fire, and the echo says why", function()
      fresh("Test Bashing Area", 30)
      local okL, errL = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/update_stuff/001_ataxia_Players_Update.lua")
      if not okL then error(errL, 0) end
      target, targetIshere = nil, nil
      gmcp.Char.Status.name = "Levi"
      gmcp.Room.Players = { { name = "Levi", fullname = "Levi" } }
      ataxiaTemp.autoFollow = "Leader"
      ataxiaTemp.lastStandAt = clock
      local said = {}
      ataxiaEcho = function(m) said[#said + 1] = m end
      ataxia_Players_Update("gmcp.Room.Players")
      local fires = 0
      while true do
        local n, id = 0, nil
        for k in pairs(mock.active_timers) do n, id = n + 1, k end
        if n == 0 then break end
        expect(n).toBe(1)
        fires = fires + 1
        expect(fires <= 25).toBeTrue()
        local t = mock.active_timers[id]
        mock.active_timers[id] = nil
        t.callback()
      end
      ataxiaEcho = function() end
      expect(fires).toBe(20)
      local last = said[#said]
      expect(last ~= nil and last:find("gave up", 1, true) ~= nil).toBeTrue()
      -- the next room list asks again
      ataxia_Players_Update("gmcp.Room.Players")
      local n = 0
      for _ in pairs(mock.active_timers) do n = n + 1 end
      expect(n).toBe(1)
    end)
  end)
end)

restore()
if not ok then error(err, 0) end
