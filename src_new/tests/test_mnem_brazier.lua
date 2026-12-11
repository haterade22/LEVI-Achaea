--- test_mnem_brazier.lua -- Convocation boon: summon a denizen with the brazier tattoo
--
-- Boon: "You may now use brazier tattoos on non-boss denizens, but your brazier tattoo incurs a 1
-- minutes cooldown." User rule (2026-11-20): touch brazier whenever the tattoo is off cooldown and
-- our room has no denizen. Keyword = last word of the last non-own denizen fought this ripple.
-- Captured lines (OURS, 2026-11-20) are used verbatim below.
--
-- Files share ONE Lua state: every global replaced here is saved and restored at the bottom.

require("mock_mudlet")

local saved = {
  ataxia = ataxia, ataxiaBasher = ataxiaBasher, ataxiaTemp = ataxiaTemp, send = send,
  getEpoch = getEpoch, mnemConvocation = mnemConvocation, yajl = yajl, postHTTP = postHTTP,
  getHTTP = getHTTP, line = line, matches = matches, mnemRimewrought = mnemRimewrought,
  -- 2026-12-04: the owners' predicates the pick asks (009, basher/001) and the decision log (034).
  -- Other files leave them defined over THEIR state, so every scenario sets them itself.
  escapeOwnsEq = ataxia_escapeOwnsEq, lastStandLive = ataxiaBasher_lastStandLive,
  blowMargin = ataxiaBasher_blowMargin, decision = ataxia_decision,
  -- 2026-12-04: the explorer's holds before the next fight (008 M._engageHold) and what they read.
  haemo = mnemHaemophiliac, lastWord = mnemLastWord, demise = mnemDeathsDemise, hotSprings = magiHotSprings,
  boilCast = ataxiaBasher_magiHotSpringsCast, boilHeal = ataxiaBasher_magiHotSpringsHeal,
  boilPending = ataxiaBasher_magiBloodboilPending, safeHpp = ataxiaBasher_safeHpp,
  hiddenBar = ataxia_hiddenHealBar, hidden = ataxia_healthHidden, gmcp = gmcp,
  -- review 2026-12-04: the queued-command owner (basher/001) and the class cure's query (can(x)/003).
  queueOwned = ataxiaBasher_queueOwnedWhy, loadCure = ataxia_loadCureCommand,
}

yajl = yajl or { to_string = function() return "JSON" end, to_value = function() return nil end }
postHTTP = postHTTP or function() end
getHTTP = getHTTP or function() end
ataxia = { settings = { reporting = {} } }
ataxiaTemp = {}
for _, f in ipairs({ "001_HTTP_Client", "002_Reporter_API", "003_Commands", "004_Parsers",
                     "005_Ripple_Map", "007_History", "008_Explorer", "017_Affix_Registry" }) do
  dofile("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/" .. f .. ".lua")
end
local M = ataxia.mnemosyne
local MAP = M.map

local sent, ticks, now, rows = {}, {}, 1000, {}
local realSched, realStep, realHaemo = M._scheduleTick, M._nextExploreStep, M._haemoHold
local realSwarm, realKite = M.swarm, M.magiKite

local function setup()
  ataxia.denizensHere = {}
  ataxia.vitals = { bal = true, eq = true, hpp = 100 }
  ataxiaBasher = { inMnemosyne = true }
  ataxiaTemp = {}
  mnemConvocation = true
  mnemRimewrought = false
  MAP.current = 5
  sent, ticks, now, rows = {}, {}, 1000, {}
  getEpoch = function() return now end
  send = function(c) sent[#sent + 1] = c end
  M._scheduleTick = function(d) ticks[#ticks + 1] = d end
  M._nextExploreStep = function() return nil, "stub" end
  M._haemoHold = function() return false end
  M.swarm = { state = "idle" }
  M.magiKite = nil
  ataxia_escapeOwnsEq, ataxiaBasher_lastStandLive, ataxiaBasher_blowMargin = nil, nil, nil
  ataxia_decision = function(sys, act, why) rows[#rows + 1] = sys .. " " .. tostring(act) .. ": " .. tostring(why) end
  M.explore.on, M.explore.moving, M.explore.pausedAtBoon = true, false, false
  -- No hold before the next fight unless a scenario sets one (other files leave these over their state).
  mnemHaemophiliac, mnemLastWord, mnemDeathsDemise, magiHotSprings = nil, nil, nil, nil
  ataxiaBasher_safeHpp, ataxia_hiddenHealBar, ataxia_healthHidden = nil, nil, nil
  ataxiaBasher_queueOwnedWhy, ataxia_loadCureCommand = nil, nil
  M.explore._boil, M.explore._fracWait = nil, nil
  M.explore._haemoWait, M.explore._lastWordWait, M.explore._spawnWait = nil, nil, nil
end

local function teardown()
  M._scheduleTick, M._nextExploreStep, M._haemoHold, M.swarm = realSched, realStep, realHaemo, realSwarm
  M.magiKite = realKite
  M.explore.on = false
end

local function scenario(fn)
  setup()
  local ok, err = pcall(fn)
  teardown()
  if not ok then error(err, 0) end
end

-- A tick with nothing to do ends the sweep (explore.on = false); keep it on between ticks.
local function tick()
  M.explore.on = true
  M._exploreTick()
end

local function fought()
  ataxia.denizensHere = { [11] = "an elderly constable" }
  tick()
  ataxia.denizensHere = {}
  sent = {}
end

describe("Convocation keyword", function()
  it("is the last word, lower case, punctuation stripped", function()
    expect(M._brazierKeyword("an elderly constable")).toBe("constable")
    expect(M._brazierKeyword("The Grizzled Watchman.")).toBe("watchman")
    expect(M._brazierKeyword("a snarling wolf,")).toBe("wolf")
    expect(M._brazierKeyword("")).toBeNil()
    expect(M._brazierKeyword(nil)).toBeNil()
  end)

  it("is learned from a denizen in the room by the tick", function()
    scenario(function()
      ataxia.denizensHere = { [11] = "an elderly constable" }
      tick()
      expect(ataxiaTemp.mnemBrazierKey).toBe("constable")
      expect(#sent).toBe(0)
    end)
  end)

  it("onBrazierSummon re-learns it from the captured line's name", function()
    scenario(function()
      M.onBrazierSummon("an elderly constable")
      expect(ataxiaTemp.mnemBrazierKey).toBe("constable")
    end)
  end)

  it("a ripple change forgets key and tried room but keeps the cooldown stamp", function()
    scenario(function()
      ataxiaTemp.mnemBrazierKey, ataxiaTemp.mnemBrazierTriedRoom, ataxiaTemp.mnemBrazierAt = "x", 5, 900
      M.onRipple(3)
      expect(ataxiaTemp.mnemBrazierKey).toBeNil()
      expect(ataxiaTemp.mnemBrazierTriedRoom).toBeNil()
      expect(ataxiaTemp.mnemBrazierAt).toBe(900)
    end)
  end)
end)

describe("Convocation pick on the tick", function()
  it("sends touch brazier <key> in an empty room once the keyword is known", function()
    scenario(function()
      fought()
      tick()
      expect(sent[1]).toBe("touch brazier constable")
      expect(#sent).toBe(1)
      expect(ticks[#ticks]).toBe(2)
    end)
  end)

  it("sends nothing without the boon flag", function()
    scenario(function()
      fought()
      mnemConvocation = false
      tick()
      expect(#sent).toBe(0)
      M.explore.on = true
      local cmd, why = M._brazierPick()
      expect(cmd).toBeNil()
      expect(why ~= nil).toBeTrue()
    end)
  end)

  it("sends nothing under Rimewrought (tattoos inert, v4.7.333)", function()
    scenario(function()
      fought()
      mnemRimewrought = true
      tick()
      expect(#sent).toBe(0)
      M.explore.on = true
      local cmd, why = M._brazierPick()
      expect(cmd).toBeNil()
      expect(why).toBe("Rimewrought: tattoos inert")
    end)
  end)

  it("sends nothing while a denizen is in the room", function()
    scenario(function()
      fought()
      ataxia.denizensHere = { [12] = "a snarling wolf" }
      tick()
      expect(#sent).toBe(0)
    end)
  end)

  it("the pick itself refuses with a denizen present", function()
    scenario(function()
      fought()
      ataxia.denizensHere = { [12] = "a snarling wolf" }
      M.explore.on = true
      local cmd, why = M._brazierPick()
      expect(cmd).toBeNil()
      expect(why).toBe("denizens here")
    end)
  end)

  it("sends nothing before any denizen was fought (no keyword) and says why", function()
    scenario(function()
      tick()
      expect(#sent).toBe(0)
      M.explore.on = true
      local cmd, why = M._brazierPick()
      expect(cmd).toBeNil()
      expect(why:find("keyword", 1, true) ~= nil).toBeTrue()
    end)
  end)

  it("holds 62 s after the taxed line (the backstop), then sends again", function()
    scenario(function()
      fought()
      M.onBrazierTaxed()
      expect(ataxiaTemp.mnemBrazierAt).toBe(1000)
      now = 1061
      tick()
      expect(#sent).toBe(0)
      now = 1062
      tick()
      expect(sent[1]).toBe("touch brazier constable")
    end)
  end)

  it("a touch with no answer: once in this room, and again in the next room", function()
    scenario(function()
      fought()
      tick()
      now = 1004 -- past the in-flight window; no taxed line, no refusal
      tick()
      expect(#sent).toBe(1)
      expect(M.explore._brazierWhy).toBe("already tried in this room")
      MAP.current = 6
      tick()
      expect(#sent).toBe(2)
    end)
  end)

  it("a Haemophiliac hold blocks it", function()
    scenario(function()
      fought()
      M._haemoHold = function() return true end
      tick()
      expect(#sent).toBe(0)
    end)
  end)

  it("needs balance and equilibrium", function()
    scenario(function()
      fought()
      ataxia.vitals.bal = false
      tick()
      expect(#sent).toBe(0)
      ataxia.vitals.bal, ataxia.vitals.eq = true, false
      tick()
      expect(#sent).toBe(0)
    end)
  end)

  it("is refused while the explorer is paused at the boon screen or the swarm is busy", function()
    scenario(function()
      fought()
      M.swarm = { state = "recovering" }
      M.explore.on = true
      expect(M._brazierPick()).toBeNil()
      M.swarm = { state = "idle" }
      M.explore.pausedAtBoon = true
      M.explore.on = true
      expect(M._brazierPick()).toBeNil()
    end)
  end)
end)

describe("Convocation triggers (real patterns)", function()
  local TL = dofile("src_new/tests/trigger_lib.lua")
  local DIR = "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/"
  local SUMMON = "You wave your hand over the brazier tattoo and summon an elderly constable to you."
  local TAXED = "The colour is leeched from your brazier tattoo as it is greatly taxed."

  it("the summon pattern matches the captured line, and the handler learns the name", function()
    local pats = TL.patterns(DIR .. "111_Brazier_Summon.lua")
    expect(TL.anyMatches(pats, SUMMON)).toBeTrue()
    expect(TL.anyMatches(pats, "You wave your hand over the brazier tattoo.")).toBeFalse()
    local realMatches = matches
    local ok, err = pcall(function()
      scenario(function()
        matches = { SUMMON, "an elderly constable" }
        dofile(DIR .. "111_Brazier_Summon.lua")
        expect(ataxiaTemp.mnemBrazierKey).toBe("constable")
      end)
    end)
    matches = realMatches
    if not ok then error(err, 0) end
  end)

  it("the taxed pattern is the exact whole line and stamps the cooldown", function()
    local pats = TL.patterns(DIR .. "112_Brazier_Taxed.lua")
    expect(TL.anyMatches(pats, TAXED)).toBeTrue()
    expect(TL.anyMatches(pats, "The colour is leeched from your tattoo.")).toBeFalse()
    scenario(function()
      dofile(DIR .. "112_Brazier_Taxed.lua")
      expect(ataxiaTemp.mnemBrazierAt).toBe(1000)
    end)
  end)
end)

-- v4.7.508: the plain last word failed live. Names and lines are from
-- kb/raw/live/2026-11-21_convocation_brazier_unknown_keyword.txt and
-- kb/raw/live/2026-11-20_convocation_brazier_already_here.txt.
describe("Convocation keyword is the head noun (v4.7.508)", function()
  it("cuts the name at ' of ' and at a comma", function()
    expect(M._brazierKeyword("an acolyte of Life")).toBe("acolyte")
    expect(M._brazierKeyword("an haruspex of Life")).toBe("haruspex")
    expect(M._brazierKeyword("Ironbeard, the Magnanimous")).toBe("ironbeard")
    expect(M._brazierKeyword("an elderly constable")).toBe("constable")
  end)
end)

describe("Convocation refused keyword (v4.7.508)", function()
  local TL = dofile("src_new/tests/trigger_lib.lua")
  local T003 = "src_new/triggers/levi_ataxia/for_levi/leviticus/denizen_attacks_misc_lines/003_Target_Not_Here.lua"
  local REFUSED = "I do not recognise anything called that here."

  local function sendOnce(key)
    ataxiaTemp.mnemBrazierKey = key
    tick()
    expect(sent[1]).toBe("touch brazier " .. key)
    sent = {}
  end

  it("the shared trigger's real pattern matches the captured refusal", function()
    expect(TL.anyMatches(TL.patterns(T003), REFUSED)).toBeTrue()
  end)

  it("a refusal right after our send drops the key, and the next room sends nothing", function()
    scenario(function()
      sendOnce("life")
      now = now + 1
      dofile(T003)
      expect(ataxiaTemp.mnemBrazierKey).toBeNil()
      MAP.current = 6
      tick()
      expect(#sent).toBe(0)
    end)
  end)

  it("a dropped key is not learned again from the same denizen name", function()
    scenario(function()
      sendOnce("life")
      dofile(T003)
      ataxia.denizensHere = { [11] = "a keeper of life" } -- modelled on 'an acolyte of Life'
      M._learnBrazierKey()
      expect(ataxiaTemp.mnemBrazierKey).toBe("keeper")
      ataxiaTemp.mnemBrazierKey = nil
      ataxiaTemp.mnemBrazierBadKeys.keeper = true
      M._learnBrazierKey()
      expect(ataxiaTemp.mnemBrazierKey).toBeNil()
    end)
  end)

  it("the same line more than 3 s after our send, or with no send, changes nothing", function()
    scenario(function()
      ataxiaTemp.mnemBrazierKey = "acolyte"
      expect(M.onBrazierRefused()).toBeFalse()
      expect(ataxiaTemp.mnemBrazierKey).toBe("acolyte")
      sendOnce("acolyte")
      now = now + 4
      expect(M.onBrazierRefused()).toBeFalse()
      expect(ataxiaTemp.mnemBrazierKey).toBe("acolyte")
    end)
  end)

  it("the taxed line ends the refusal window", function()
    scenario(function()
      sendOnce("constable")
      M.onBrazierTaxed()
      expect(M.onBrazierRefused()).toBeFalse()
      expect(ataxiaTemp.mnemBrazierKey).toBe("constable")
    end)
  end)
end)

-- v4.7.509: the brazier cannot take a boss. Names from kb/raw/live/2026-11-21_convocation_brazier_boss.txt.
describe("Convocation never learns the boss's keyword (v4.7.509)", function()
  it("skips the ripple boss and learns the next denizen", function()
    scenario(function()
      local run = M.run
      M.run = { boss = "Dr. Kortoxian" }
      local ok, err = pcall(function()
        ataxia.denizensHere = { [1] = "Dr. Kortoxian" }
        M._learnBrazierKey()
        expect(ataxiaTemp.mnemBrazierKey).toBeNil()
        ataxia.denizensHere = { [1] = "Dr. Kortoxian", [2] = "an acolyte of Life" }
        M._learnBrazierKey()
        expect(ataxiaTemp.mnemBrazierKey).toBe("acolyte")
      end)
      M.run = run
      if not ok then error(err, 0) end
    end)
  end)

  it("with no boss known, a name is learned as before", function()
    scenario(function()
      local run = M.run
      M.run = {}
      ataxia.denizensHere = { [1] = "Dr. Kortoxian" }
      M._learnBrazierKey()
      M.run = run
      expect(ataxiaTemp.mnemBrazierKey).toBe("kortoxian")
    end)
  end)
end)

-- v4.7.510: the ready line, from kb/raw/live/2026-11-21_convocation_brazier_ready.txt.
describe("Convocation ready line (v4.7.510)", function()
  local TL = dofile("src_new/tests/trigger_lib.lua")
  local F = "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/113_Brazier_Ready.lua"
  local READY = "Power returns to your brazier tattoo in a muted flash."

  it("the real pattern is the exact whole line", function()
    local pats = TL.patterns(F)
    expect(TL.anyMatches(pats, READY)).toBeTrue()
    expect(TL.anyMatches(pats, "Power returns to your tree tattoo in a muted flash.")).toBeFalse()
  end)

  it("ends the cooldown before 62 s, and the next empty room sends", function()
    scenario(function()
      ataxiaTemp.mnemBrazierKey = "archer"
      M.onBrazierTaxed()
      now = now + 30
      tick()
      expect(#sent).toBe(0)
      dofile(F)
      expect(ataxiaTemp.mnemBrazierAt).toBeNil()
      MAP.current = 6
      tick()
      expect(sent[1]).toBe("touch brazier archer")
    end)
  end)

  it("a pull that worked ends the room's try: after the ready line the same room pulls again", function()
    scenario(function()
      fought()
      tick()
      expect(#sent).toBe(1)
      M.onBrazierTaxed() -- at 1000
      fought() -- the pulled denizen, fought here
      now = 1061
      dofile(F)
      tick()
      expect(sent[1]).toBe("touch brazier constable")
      expect(MAP.current).toBe(5)
    end)
  end)
end)

-- =====================================================================================
-- 2026-12-04: THE EXPLORER OFF, THE BASHER ON. Seen in the live profile (v4.7.614, ripple 33): the boon
-- held, the explorer off, so the pick answered "explorer off" and the tattoo was never touched. Now the
-- basher's room-clear point asks (M.onBrazierRoomClear, the next prompt in an empty room), and each unsafe
-- state refuses with its owner's reason. The ready line only clears the stamps (review 2026-12-04).
-- Names: "an acolyte of Life" (kb/raw/live/2026-11-21_convocation_brazier_unknown_keyword.txt).
local DIR113 = "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/113_Brazier_Ready.lua"
local mock = require("mock_mudlet")

local function setupOff()
  setup()
  M.explore.on = false
  ataxiaBasher = { inMnemosyne = true, enabled = true, manual = true }
  -- The keyword and the fought room, as the explorer-off path learns them (the "targets updated" handler):
  -- denizens seen in room 5, then none.
  ataxia.denizensHere = { [11] = "an acolyte of Life" }
  M.onBrazierTargets()
  ataxia.denizensHere = {}
end

local function scenarioOff(fn)
  setupOff()
  local ok, err = pcall(fn)
  teardown()
  if not ok then error(err, 0) end
end

local function ready() dofile(DIR113) end -- the REAL trigger 113 body: M.onBrazierReady
-- The next prompt in an empty room: the basher's room-clear point (genrunning/004 calls it; the next
-- block runs the real gate).
local function prompt() return M.onBrazierRoomClear() end
-- Arrive in room `num`: 005 has set MAP.current, then the explorer's gmcp.Room.Info handler runs.
local function arrive(num)
  MAP.current = num
  mock.named_handlers["gmcp.Room.Info"][M._explRoomH]("gmcp.Room.Info")
end
-- The room's denizen list, delivered by the real "targets updated" handler.
local function targets(list)
  ataxia.denizensHere = list or {}
  mock.named_handlers["targets updated"][M._explTgtH]("targets updated")
end
local REC = "brazier hold: the room is clear: "
local NOT_CLEARED = "the room did not clear around us (no denizen seen here since we arrived)"

describe("Convocation with the explorer off (2026-12-04)", function()
  it("the targets-updated handler learns the keyword while the explorer is off", function()
    scenarioOff(function()
      expect(ataxiaTemp.mnemBrazierKey).toBe("acolyte")
      ataxiaTemp.mnemBrazierKey = nil
      targets({ [12] = "a fairy Minstrel of Sidhe" }) -- kb/raw/live/2026-11-21_convocation_brazier_ready.txt
      expect(ataxiaTemp.mnemBrazierKey).toBe("minstrel")
      expect(ataxiaTemp.mnemBrazierFoughtRoom).toBe(5)
    end)
  end)

  it("the next prompt in an empty room sends touch brazier <key> once, with the basher on", function()
    scenarioOff(function()
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
      expect(#sent).toBe(1)
      expect(ataxiaTemp.mnemBrazierTriedRoom).toBe(5)
      expect(rows[#rows]).toBe("brazier touch brazier acolyte: the room is clear: the tattoo is ready and the room is empty")
    end)
  end)

  it("the ready line only clears the stamps: it sends nothing and records nothing", function()
    scenarioOff(function()
      ataxiaTemp.mnemBrazierAt, ataxiaTemp.mnemBrazierTriedRoom = 940, 5
      ready()
      expect(#sent).toBe(0)
      expect(#rows).toBe(0)
      expect(ataxiaTemp.mnemBrazierAt).toBeNil()
      expect(ataxiaTemp.mnemBrazierTriedRoom).toBeNil()
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("two pulls in one room: send, taxed, fight, ready, next prompt (one try per room per cooldown)", function()
    scenarioOff(function()
      prompt()
      expect(#sent).toBe(1)
      M.onBrazierTaxed() -- the pull worked, at 1000
      expect(ataxiaTemp.mnemBrazierTriedRoom).toBeNil()
      targets({ [21] = "an acolyte of Life" }) -- the pulled denizen, fought here
      targets({})
      prompt()
      expect(#sent).toBe(1)
      expect(M.explore._brazierWhy).toBe("tattoo on cooldown (62s left)")
      now = 1061
      ready()
      prompt()
      expect(#sent).toBe(2)
      expect(sent[2]).toBe("touch brazier acolyte")
      expect(MAP.current).toBe(5)
    end)
  end)

  it("no ready line seen: the taxed line has ended the room's try, and the 62 s backstop the cooldown", function()
    scenarioOff(function()
      prompt()
      M.onBrazierTaxed() -- at 1000
      targets({ [24] = "an acolyte of Life" })
      targets({})
      now = 1062
      prompt()
      expect(#sent).toBe(2)
      expect(sent[2]).toBe("touch brazier acolyte")
    end)
  end)

  it("a touch with no answer, and no fight after it, stops a repeat in this room until the next ready line", function()
    scenarioOff(function()
      prompt()
      now = 1004 -- past the in-flight window: no taxed line, no refusal
      prompt()
      expect(#sent).toBe(1)
      expect(M.explore._brazierWhy).toBe("already tried in this room")
      ready()
      prompt()
      expect(#sent).toBe(2)
    end)
  end)

  it("in flight: within 3 s of the touch, in the next room after its fight, no second touch", function()
    scenarioOff(function()
      prompt() -- at 1000
      arrive(6)
      targets({ [22] = "an acolyte of Life" })
      targets({})
      now = 1002
      prompt()
      expect(#sent).toBe(1)
      expect(M.explore._brazierWhy).toBe("the last touch has no answer yet")
      expect(rows[#rows]).toBe(REC .. "the last touch has no answer yet")
      now = 1003 -- the window (M.BRAZIER_REFUSE_WINDOW, 3 s) is over
      prompt()
      expect(sent[2]).toBe("touch brazier acolyte")
    end)
  end)

  it("arrive in an empty room: no pull, the room did not clear around us", function()
    scenarioOff(function()
      arrive(6)
      targets({})
      prompt()
      expect(#sent).toBe(0)
      expect(M.explore._brazierWhy).toBe(NOT_CLEARED)
      expect(rows[#rows]).toBe(REC .. NOT_CLEARED)
    end)
  end)

  it("denizens seen here, killed, the list empty: the pull goes; walk on to an empty room: none", function()
    scenarioOff(function()
      arrive(6)
      targets({ [23] = "an acolyte of Life" })
      targets({})
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
      M.onBrazierTaxed()
      now = 1061
      ready()
      arrive(7)
      targets({})
      prompt()
      expect(#sent).toBe(1)
      expect(M.explore._brazierWhy).toBe(NOT_CLEARED)
    end)
  end)

  it("walking back into the room of a fight is a new arrival (gmcp.Room.Info)", function()
    scenarioOff(function()
      arrive(6)
      arrive(5) -- setupOff's fight was in room 5
      prompt()
      expect(#sent).toBe(0)
      expect(M.explore._brazierWhy).toBe(NOT_CLEARED)
    end)
  end)

  it("walking back, seen only by the denizen list of each room (targets updated)", function()
    scenarioOff(function()
      MAP.current = 6
      targets({})
      MAP.current = 5
      targets({})
      prompt()
      expect(#sent).toBe(0)
      expect(M.explore._brazierWhy).toBe(NOT_CLEARED)
    end)
  end)

  it("with the explorer and the basher off it sends nothing and says why", function()
    scenarioOff(function()
      ataxiaBasher.enabled = false
      prompt()
      expect(#sent).toBe(0)
      expect(M.explore._brazierWhy).toBe("explorer and basher off: you move by hand")
      expect(rows[#rows]).toBe(REC .. "explorer and basher off: you move by hand")
    end)
  end)

  it("a paused basher would not fight the pull", function()
    scenarioOff(function()
      ataxiaBasher.paused = true
      prompt()
      expect(#sent).toBe(0)
      expect(M.explore._brazierWhy).toBe("explorer off and the basher paused: nothing would fight the pull")
    end)
  end)

  it("with the explorer on the ready line clears the stamps and the explorer's tick decides", function()
    scenario(function()
      ataxiaTemp.mnemBrazierKey, ataxiaTemp.mnemBrazierAt = "acolyte", 990
      ready()
      expect(#sent).toBe(0)
      expect(#rows).toBe(0)
      expect(ataxiaTemp.mnemBrazierAt).toBeNil()
      expect(prompt()).toBeNil() -- the room-clear point is quiet with the explorer on
      expect(#rows).toBe(0)
      tick()
      expect(sent[1]).toBe("touch brazier acolyte")
      expect(rows[#rows]).toBe("brazier touch brazier acolyte: the explorer's tick: the tattoo is ready and the room is empty")
    end)
  end)

  it("with the decision log off the same command goes out", function()
    scenarioOff(function()
      ataxia_decision = nil
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
      expect(#sent).toBe(1)
    end)
  end)

  it("no boon: nothing is sent and nothing is recorded", function()
    scenarioOff(function()
      mnemConvocation = false
      prompt()
      expect(#sent).toBe(0)
      expect(#rows).toBe(0)
    end)
  end)

  it("a load forgets the tick timer's id of the last session (sysLoadEvent)", function()
    scenarioOff(function()
      M._explTickT = 7
      mock.named_handlers["sysLoadEvent"][M._explLoadH]("sysLoadEvent")
      expect(M._explTickT).toBeNil()
    end)
  end)
end)

-- =====================================================================================
-- Second review 2026-12-04: WHAT ENDS THE ROOM'S ONE TRY, AND DEMENTIA WITH THE EXPLORER OFF. Under the
-- Dementia boon (Creville's Legacy) MAP.current is the dead-reckoning key, and only the explorer arms a
-- step (008 MAP.drArm), so with the explorer off every room is "dr:0,0". The tried-room stamp now ends on
-- our refusal line (004 M.onBrazierRefused) and, with the explorer off, on a new fight (M.onBrazierTargets);
-- under dementia with the explorer off every gmcp.Room.Info drops the fought-room stamp (fail closed).
-- The Room.Info handlers are the REAL ones: 005 MAP._roomHandler first, then 008 M._explRoomH.
describe("Convocation: what ends the room's try, and dementia with the explorer off (second review 2026-12-04)", function()
  local T003 = "src_new/triggers/levi_ataxia/for_levi/leviticus/denizen_attacks_misc_lines/003_Target_Not_Here.lua"

  -- Dementia, through the real predicate (MAP.drActive: in the tower, the affliction tracked).
  local function withDementia(fn)
    local keep = {
      drForce = MAP.drForce, was = MAP._wasInMnem, armed = MAP._drArmed, lastDir = MAP._lastMoveDir,
      x = MAP.dr.x, y = MAP.dr.y, rooms = MAP.rooms, order = MAP.order, affs = ataxia.afflictions, gmcp = gmcp,
    }
    MAP.drForce, MAP._drArmed, MAP._lastMoveDir = nil, nil, nil
    MAP._wasInMnem = true -- already in the tower: the handler must not reset the ripple's map
    MAP.dr.x, MAP.dr.y = 0, 0
    MAP.rooms, MAP.order = {}, {}
    ataxia.afflictions = { dementia = true }
    local ok, err = pcall(fn)
    MAP.drForce, MAP._wasInMnem, MAP._drArmed, MAP._lastMoveDir = keep.drForce, keep.was, keep.armed, keep.lastDir
    MAP.dr.x, MAP.dr.y, MAP.rooms, MAP.order = keep.x, keep.y, keep.rooms, keep.order
    ataxia.afflictions, gmcp = keep.affs, keep.gmcp
    if not ok then error(err, 0) end
  end

  -- One gmcp.Room.Info through both real handlers. The game's number is `num`; under dementia 005 keys
  -- the room by our own reckoning instead.
  local function roomInfo(num)
    gmcp = { Room = { Info = { num = num, name = "a twisting corridor", exits = { e = num + 1 } } } }
    mock.named_handlers["gmcp.Room.Info"][MAP._roomHandler]("gmcp.Room.Info")
    mock.named_handlers["gmcp.Room.Info"][M._explRoomH]("gmcp.Room.Info")
  end

  it("the explorer on, no dementia: refused in this room, a new denizen fought here, the pull goes", function()
    scenario(function()
      ataxiaTemp.mnemBrazierKey = "life"
      tick()
      expect(sent[1]).toBe("touch brazier life")
      expect(ataxiaTemp.mnemBrazierTriedRoom).toBe(5)
      now = 1001
      dofile(T003) -- "I do not recognise anything called that here."
      expect(ataxiaTemp.mnemBrazierKey).toBeNil()
      expect(ataxiaTemp.mnemBrazierTriedRoom).toBeNil()
      ataxia.denizensHere = { [12] = "a fairy Minstrel of Sidhe" } -- kb/raw/live/2026-11-21_convocation_brazier_ready.txt
      tick()
      ataxia.denizensHere = {}
      tick()
      expect(MAP.current).toBe(5)
      expect(sent[#sent]).toBe("touch brazier minstrel")
    end)
  end)

  it("the explorer off: a touch with no answer, then a fight here, the pull goes", function()
    scenarioOff(function()
      prompt() -- at 1000
      expect(sent[1]).toBe("touch brazier acolyte")
      now = 1004 -- past the in-flight window, no answer came
      targets({ [23] = "an acolyte of Life" })
      expect(ataxiaTemp.mnemBrazierTriedRoom).toBeNil()
      targets({})
      prompt()
      expect(#sent).toBe(2)
      expect(sent[2]).toBe("touch brazier acolyte")
      expect(MAP.current).toBe(5)
    end)
  end)

  it("dementia, the explorer off: a refused touch, then a new key learned in the next room, the pull goes", function()
    scenarioOff(function()
      withDementia(function()
        roomInfo(101)
        expect(MAP.current).toBe("dr:0,0")
        targets({ [31] = "an acolyte of Life" })
        targets({})
        prompt() -- at 1000
        expect(sent[1]).toBe("touch brazier acolyte")
        now = 1001
        expect(M.onBrazierRefused()).toBeTrue()
        expect(ataxiaTemp.mnemBrazierKey).toBeNil()
        now = 1010
        roomInfo(202)
        expect(MAP.current).toBe("dr:0,0") -- the same key: only the explorer arms a step
        targets({ [32] = "a fairy Minstrel of Sidhe" })
        targets({})
        prompt()
        expect(#sent).toBe(2)
        expect(sent[2]).toBe("touch brazier minstrel")
      end)
    end)
  end)

  it("dementia, the explorer off: fight in 101, walk into 202 (no denizen), no pull; fight in 202, the pull goes", function()
    scenarioOff(function()
      withDementia(function()
        roomInfo(101)
        targets({ [31] = "an acolyte of Life" })
        targets({})
        expect(ataxiaTemp.mnemBrazierFoughtRoom).toBe("dr:0,0")
        roomInfo(202)
        targets({}) -- the new room's list: no denizen
        expect(MAP.current).toBe("dr:0,0")
        prompt()
        expect(#sent).toBe(0)
        expect(M.explore._brazierWhy).toBe(NOT_CLEARED)
        expect(rows[#rows]).toBe(REC .. NOT_CLEARED)
        targets({ [33] = "an acolyte of Life" })
        targets({})
        prompt()
        expect(#sent).toBe(1)
        expect(sent[1]).toBe("touch brazier acolyte")
      end)
    end)
  end)

  it("a look in the fought room: kept without dementia, dropped under it (fail closed)", function()
    scenarioOff(function()
      MAP.current = 5
      gmcp = { Room = { Info = { num = 5, name = "a twisting corridor", exits = { e = 6 } } } }
      mock.named_handlers["gmcp.Room.Info"][M._explRoomH]("gmcp.Room.Info") -- no dementia: room 5 again
      expect(ataxiaTemp.mnemBrazierFoughtRoom).toBe(5)
      withDementia(function()
        roomInfo(101)
        targets({ [31] = "an acolyte of Life" })
        targets({})
        roomInfo(101) -- a look (`ql`) after the room cleared
        prompt()
        expect(#sent).toBe(0)
        expect(M.explore._brazierWhy).toBe(NOT_CLEARED)
      end)
    end)
  end)
end)

-- The REAL autobash gate (genrunning/004 ataxiaBasher_tryAttack): its "no target here" branch is the
-- basher's room-clear point. Every global that file defines is put back afterwards.
describe("Convocation at the basher's room-clear point (2026-12-04)", function()
  local AUTO = "src_new/scripts/levi_ataxia/levi/ataxia/genrunning/004_Autobashing_Functions.lua"

  local function withAuto(fn)
    local before = {}
    for k, v in pairs(_G) do before[k] = v end
    local ok, err = pcall(function()
      scenarioOff(function()
        ataxiaWhy = nil
        affed = function() return false end
        ataxia_paused = function() return false end
        ataxiaBasher_skipRoom = nil
        dofile(AUTO)
        found_target = false
        ataxiaBasher_atk, ataxiaBasher_atkTimer = nil, nil
        fn()
      end)
    end)
    for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
    for k, v in pairs(before) do _G[k] = v end
    if not ok then error(err, 0) end
  end

  it("sends when the tattoo is ready, not on cooldown, and not at 60.5 s (the 62 s backstop)", function()
    withAuto(function()
      M.onBrazierTaxed() -- the last pull's taxed line, at 1000
      now = 1030
      expect(ataxiaBasher_tryAttack()).toBeFalse()
      expect(#sent).toBe(0)
      expect(M.explore._brazierWhy).toBe("tattoo on cooldown (32s left)")
      now = 1060.5 -- the game's ready line came up to 60.9 s after the taxed line
      ataxiaBasher_tryAttack()
      expect(#sent).toBe(0)
      expect(M.explore._brazierWhy).toBe("tattoo on cooldown (2s left)")
      ready()
      ataxiaBasher_tryAttack()
      expect(sent[1]).toBe("touch brazier acolyte")
      expect(#sent).toBe(1)
      expect(rows[#rows]).toBe("brazier touch brazier acolyte: the room is clear: the tattoo is ready and the room is empty")
    end)
  end)

  it("off balance after the killing blow, the next prompt with balance sends", function()
    withAuto(function()
      ataxia.vitals.bal = false
      ataxiaBasher_tryAttack()
      expect(#sent).toBe(0)
      expect(M.explore._brazierWhy).toBe("no balance/equilibrium")
      ataxia.vitals.bal = true
      ataxiaBasher_tryAttack()
      expect(sent[1]).toBe("touch brazier acolyte")
      ataxiaBasher_tryAttack()
      expect(#sent).toBe(1) -- the next prompt: the touch has no answer yet
      expect(M.explore._brazierWhy).toBe("the last touch has no answer yet")
    end)
  end)

  it("the ready line while the system is paused, then the next prompt: nothing is sent", function()
    withAuto(function()
      ataxiaTemp.mnemBrazierAt = 940
      ataxia_paused = function() return true end
      ready()
      ataxiaBasher_tryAttack()
      expect(#sent).toBe(0)
      expect(ataxiaTemp.mnemBrazierAt).toBeNil()
      ataxia_paused = function() return false end
      ataxiaBasher_tryAttack()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("stays quiet with the explorer on: its tick asks", function()
    withAuto(function()
      M.explore.on = true
      ataxiaBasher_tryAttack()
      expect(#sent).toBe(0)
      expect(#rows).toBe(0)
    end)
  end)

  it("a basher hold above the branch (escape mode) asks nothing", function()
    withAuto(function()
      ataxiaTemp.escapeMode = true
      ataxiaBasher_tryAttack()
      expect(#sent).toBe(0)
      expect(#rows).toBe(0)
    end)
  end)

  it("area bashing (manual off) walks on and asks nothing", function()
    withAuto(function()
      ataxiaBasher.manual = false
      local walked = 0
      mmp = { paused = false }
      ataxiaBasher_nextRoom = function() walked = walked + 1 end
      ataxiaBasher_tryAttack()
      expect(walked).toBe(1)
      expect(#sent).toBe(0)
      expect(#rows).toBe(0)
    end)
  end)

  it("outside the tower the room-clear point asks nothing", function()
    withAuto(function()
      ataxiaBasher.inMnemosyne = false
      ataxiaBasher_tryAttack()
      expect(#sent).toBe(0)
      expect(#rows).toBe(0)
    end)
  end)

  it("an error in the room-clear check is said once, not on every prompt", function()
    withAuto(function()
      local said, real = {}, M.onBrazierRoomClear
      ataxiaEcho = function(s) said[#said + 1] = s end
      M.onBrazierRoomClear = function() error("boom", 0) end
      local ok, err = pcall(function()
        ataxiaBasher_tryAttack()
        ataxiaBasher_tryAttack()
      end)
      M.onBrazierRoomClear = real
      if not ok then error(err, 0) end
      expect(#said).toBe(1)
      expect(said[1]).toBe("Convocation: the room-clear check failed: boom")
    end)
  end)
end)

-- Each unsafe state refuses with its owner's reason. The owners' functions are stubbed with their
-- real shapes (009 ataxia_escapeOwnsEq / S.outActive / S._lockReturn / S.hitRunForced /
-- S._hitRunLadderWhy, 018 K.active / K.healthPermits / K.HIT_MEMORY, basher/001
-- ataxiaBasher_lastStandLive / ataxiaBasher_blowMargin); the next block runs the real ones.
describe("Convocation never pulls while unsafe (2026-12-04)", function()
  local function refuses(why)
    prompt()
    expect(#sent).toBe(0)
    expect(M.explore._brazierWhy).toBe(why)
    expect(rows[#rows]).toBe(REC .. why)
  end

  it("an escape that owns the equilibrium", function()
    scenarioOff(function()
      ataxia_escapeOwnsEq = function() return true, "a retreat is queued and has not landed", "retreat" end
      refuses("the escape owns the equilibrium: a retreat is queued and has not landed")
    end)
  end)

  it("the Magi kite healing next door", function()
    scenarioOff(function()
      M.magiKite = { active = function() return true end }
      ataxiaTemp.magiKite = { phase = "away" }
      refuses("the Magi kite is running (away)")
    end)
  end)

  it("a last stand", function()
    scenarioOff(function()
      ataxiaBasher_lastStandLive = function() return true end
      refuses("a last stand holds")
    end)
  end)

  it("the swarm healing (a recovery, or the hit and run's heal next door)", function()
    scenarioOff(function()
      M.swarm.state = "funnel"
      refuses("swarm funnel")
    end)
  end)

  it("the player's ESCAPE", function()
    scenarioOff(function()
      M.swarm.outActive = function() return { stage = "out" } end
      refuses("the player's ESCAPE is under way")
    end)
  end)

  it("a lock retreat waiting to go back in, for its 120 s", function()
    scenarioOff(function()
      M.swarm.LOCK_RETURN_MAX = 120
      M.swarm._lockReturn = { from = 4, at = 900 }
      now = 1020
      refuses("a lock retreat waits to go back in")
      now = 1021
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("the player's HIT AND RUN press for this room", function()
    scenarioOff(function()
      M.swarm.hitRunForced = function() return "the player pressed HIT AND RUN for this room" end
      refuses("the player pressed HIT AND RUN for this room")
    end)
  end)

  it("health at the escape line", function()
    scenarioOff(function()
      M.swarm._hitRunLadderWhy = function() return "health 30% is at the escape line 35%: the escape ladder owns it" end
      refuses("too hurt to pull: health 30% is at the escape line 35%: the escape ladder owns it")
    end)
  end)

  it("the kite's gate: dying fast", function()
    scenarioOff(function()
      M.magiKite = { active = function() return false end, HIT_MEMORY = 30,
                     healthPermits = function() return false, "dying fast (damage rate or the panic floor)" end }
      refuses("the kite would not go back in: dying fast (damage rate or the panic floor)")
    end)
  end)

  it("the kite's gate: two of the last big hit would kill", function()
    scenarioOff(function()
      local asked
      M.magiKite = { active = function() return false end, HIT_MEMORY = 30, healthPermits = function() return true end }
      ataxiaBasher_blowMargin = function(w, any) asked = tostring(w) .. "/" .. tostring(any); return "exposed", 5000, 9400, 3 end
      refuses("the kite would not go back in: one hit took 5000 and we have 9400 (two would kill)")
      expect(asked).toBe("30/true")
    end)
  end)

  it("a queued command of ours (basher/001 ataxiaBasher_queueOwnedWhy)", function()
    scenarioOff(function()
      ataxiaBasher_queueOwnedWhy = function() return "a stand and a shield wait in the queue (prone-shield hold)" end
      refuses("a queued command comes first: a stand and a shield wait in the queue (prone-shield hold)")
    end)
  end)

  it("the class cure goes first (can(x)/003 ataxia_loadCureCommand)", function()
    scenarioOff(function()
      ataxia_loadCureCommand = function() return "fitness" end
      refuses("the class cure goes first")
      ataxia_loadCureCommand = function() return nil, "the class cure cannot be used now (used, or blocked)" end
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("the explorer's tick obeys the same refusals", function()
    scenario(function()
      ataxiaTemp.mnemBrazierKey = "acolyte"
      ataxiaBasher_lastStandLive = function() return true end
      tick()
      expect(#sent).toBe(0)
      expect(M.explore._brazierWhy).toBe("a last stand holds")
    end)
  end)
end)

-- =====================================================================================
-- 2026-12-04: A PULL IS AN ENGAGEMENT. With the explorer off, the brazier pull asks the holds that the
-- explorer's tick asks before its step, from ONE list (008 M._engageHold): the Hot Springs heal,
-- Haemophiliac, Last Word, the spawn-on-kill affixes (017), Death's Demise. The predicates are the REAL
-- ones; only basher/001's bloodboil cast is stubbed, in its real shape (true and the reason).
describe("Convocation with the explorer off obeys the explorer's holds (2026-12-04)", function()
  local echoes, realEcho, realMEcho = {}, M._exploreEcho, M.echo
  local function heard(text)
    for _, e in ipairs(echoes) do if e == text then return true end end
    return false
  end

  local function withHolds(fn, explorerOn)
    local run = explorerOn and scenario or scenarioOff
    run(function()
      echoes = {}
      M._exploreEcho = function(s) echoes[#echoes + 1] = s end
      M.echo = function(s) echoes[#echoes + 1] = s end -- the brazier's voice with the explorer off (M._holdEcho)
      M._haemoHold = realHaemo -- setup() stubs it; the real predicate here
      ataxia.afflictions = {}
      local ok, err = pcall(fn)
      M._exploreEcho, M.echo = realEcho, realMEcho
      if not ok then error(err, 0) end
    end)
  end

  local function heldBy(why)
    expect(#sent).toBe(0)
    expect(M.explore._brazierWhy).toBe(why)
    expect(rows[#rows]).toBe(REC .. why)
  end

  it("the Hot Springs heal: bloodboil first, the pull once its equilibrium is back", function()
    withHolds(function()
      local sites = {}
      magiHotSprings = true
      gmcp = { Char = { Vitals = { eq = "1", bal = "1" } } }
      ataxiaBasher_magiHotSpringsHeal = function() return true, "health 60% is under 70%: the Hot Springs heal" end
      ataxiaBasher_magiHotSpringsCast = function(site)
        sites[#sites + 1] = site
        return true, "health 60% is under 70%: the Hot Springs heal"
      end
      ataxiaBasher_magiBloodboilPending = function() return false end
      prompt()
      heldBy("the Hot Springs heal comes first: bloodboil cast (health 60% is under 70%: the Hot Springs heal)")
      expect(sites[1]).toBe("in a cleared room before the brazier pull")
      expect(heard("<gold>[brazier]<reset> <cyan>bloodboil<reset> -- the Hot Springs heal before the brazier pull "
        .. "(health 60% is under 70%: the Hot Springs heal).")).toBeTrue()
      gmcp.Char.Vitals.eq = "0" -- the cast's equilibrium, spent
      prompt()
      heldBy("the Hot Springs heal comes first: the bloodboil's equilibrium comes back first")
      gmcp.Char.Vitals.eq = "1"
      now = now + 4
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
      expect(#sites).toBe(1) -- one cast per clear of a room
    end)
  end)

  it("Haemophiliac: the bleed clots and health is back first", function()
    withHolds(function()
      mnemHaemophiliac = true
      ataxia.vitals.bleed, ataxia.vitals.hpp = 120, 95
      prompt()
      -- Since the bleed hold of 2026-12-11 the bleed is its own hold, for every wade, before Haemophiliac.
      heldBy("clot the bleed first (bleeding 120; SSC clots above 30)")
      ataxia.vitals.bleed, ataxia.vitals.hpp = 0, 85
      prompt()
      heldBy("Haemophiliac: heal to 90% first (health 85%)")
      ataxia.vitals.hpp = 95
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("Last Word: health back to 90% first", function()
    withHolds(function()
      mnemLastWord = true
      ataxia.vitals.hpp = 60
      prompt()
      heldBy("Last Word: denizens explode on death; heal to 90% first (health 60%)")
      ataxia.vitals.hpp = 90
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("a spawn-on-kill affix (Deathmarked): health back to 90% first", function()
    withHolds(function()
      ataxiaTemp.mnemAffixes = { Deathmarked = "" }
      ataxia.vitals.hpp = 50
      prompt()
      heldBy("Deathmarked: a kill can spawn an enemy; heal to 90% first (health 50%)")
      ataxia.vitals.hpp = 95
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("Death's Demise: every fracture cured first", function()
    withHolds(function()
      mnemDeathsDemise = true
      ataxia.afflictions = { skullfractures = 2 }
      prompt()
      heldBy("Death's Demise: cure the fractures first (skullfractures 2)")
      ataxia.afflictions = {}
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("Death's Demise stalls out as on the tick: 20 s with no cure, said once, then the pull", function()
    withHolds(function()
      mnemDeathsDemise = true
      ataxia.afflictions = { skullfractures = 2 }
      prompt()
      heldBy("Death's Demise: cure the fractures first (skullfractures 2)")
      now = now + 20
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
      expect(heard("<gold>[brazier]<reset> <indian_red>Death's Demise<reset> -- no fracture cured in 20s; the brazier "
        .. "pull goes with skullfractures 2 (SSC applies health only above 70% HP).")).toBeTrue()
    end)
  end)

  it("the hidden-health stall speaks for the brazier pull (Last Word, health hidden)", function()
    withHolds(function()
      mnemLastWord = true
      ataxia.vitals.hpp = 60
      ataxia_healthHidden = function() return "blackout" end
      prompt()
      heldBy("Last Word: denizens explode on death; heal to 90% first (health 60%)")
      now = now + 20
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
      expect(heard("<gold>[brazier]<reset> <indian_red>Hidden health<reset> -- health is hidden (blackout): no line "
        .. "raised the estimate (60%) toward 90% in 20s; the brazier pull goes.")).toBeTrue()
      expect(rows[#rows - 1]).toBe("brazier release: health is hidden (blackout): no line raised the estimate (60%) "
        .. "toward 90% in 20s")
    end)
  end)

  it("a fight in the room starts the wait again (the targets-updated handler, as the tick does)", function()
    withHolds(function()
      mnemDeathsDemise = true
      ataxia.afflictions = { skullfractures = 2 }
      prompt() -- the wait starts at 1000
      now = 1015
      ataxia.denizensHere = { [13] = "an acolyte of Life" }
      M.onBrazierTargets()
      ataxia.denizensHere = {}
      now = 1025 -- 25 s after the first look, 10 s after the fight
      prompt()
      heldBy("Death's Demise: cure the fractures first (skullfractures 2)")
    end)
  end)

  it("the basher's room-clear point asks the same holds", function()
    withHolds(function()
      mnemLastWord = true
      ataxia.vitals.hpp = 60
      M.onBrazierRoomClear()
      expect(#sent).toBe(0)
      expect(rows[#rows]).toBe("brazier hold: the room is clear: Last Word: denizens explode on death; heal to 90% first (health 60%)")
    end)
  end)

  it("the explorer's tick asks the list once; its pick does not ask again", function()
    withHolds(function()
      fought()
      local n, real = 0, M._engageHold
      M._engageHold = function(...) n = n + 1; return real(...) end
      local ok, err = pcall(tick)
      M._engageHold = real
      if not ok then error(err, 0) end
      expect(n).toBe(1)
      expect(sent[1]).toBe("touch brazier constable")
    end, true)
  end)

  it("the explorer's tick: a fight in the room starts the wait again (M._fightResetsWaits)", function()
    withHolds(function()
      fought()
      mnemDeathsDemise = true
      ataxia.afflictions = { skullfractures = 2 }
      tick() -- the wait starts at 1000
      now = 1015
      ataxia.denizensHere = { [13] = "an elderly constable" }
      tick()
      ataxia.denizensHere = {}
      now = 1025
      tick()
      expect(#sent).toBe(0)
      expect(M.explore._fracWait.at).toBe(1025)
      expect(ticks[#ticks]).toBe(1.5)
    end, true)
  end)

  it("the explorer's tick keeps its echo and its 1.5 s re-check (Last Word)", function()
    withHolds(function()
      fought()
      mnemLastWord = true
      ataxia.vitals.hpp = 60
      tick()
      expect(#sent).toBe(0)
      expect(ticks[#ticks]).toBe(1.5)
      expect(echoes[#echoes]).toBe("<indian_red>Last Word<reset> -- denizens explode on death; healing to 90% before moving on (at 60%).")
      local said = #echoes
      tick() -- the echo is said once per wait; the re-check comes again
      expect(#echoes).toBe(said)
      expect(ticks[#ticks]).toBe(1.5)
      expect(#sent).toBe(0)
    end, true)
  end)

  -- The bleed hold (2026-12-11): every wade, its own kind before Haemophiliac. Its echo-once flag is
  -- session state (ataxiaTemp.mnemBleedSaid), never on the saved M.explore.
  it("the explorer's tick: the bleed hold echoes once per wait, re-checks at 1.5 s, then moves on", function()
    withHolds(function()
      fought()
      ataxia.vitals.bleed = 500
      tick()
      expect(#sent).toBe(0)
      expect(ticks[#ticks]).toBe(1.5)
      expect(echoes[#echoes]).toBe("<goldenrod>BLEED<reset> -- clot the bleed first (bleeding 500; SSC clots above 30).")
      local said = #echoes
      tick()
      expect(#echoes).toBe(said)
      expect(ticks[#ticks]).toBe(1.5)
      expect(ataxiaTemp.mnemBleedSaid).toBeTrue()
      expect(M.explore._bleedWait).toBeNil()
      ataxia.vitals.bleed = 20
      tick()
      expect(ataxiaTemp.mnemBleedSaid).toBeNil()
      expect(sent[1]).toBe("touch brazier constable") -- the clear room's next act: the pull, keyed on the fight
    end, true)
  end)

  it("the explorer's tick: the Haemophiliac line names the affix once", function()
    withHolds(function()
      fought()
      mnemHaemophiliac = true
      ataxia.vitals.bleed, ataxia.vitals.hpp = 0, 85
      tick()
      expect(#sent).toBe(0)
      expect(echoes[#echoes]).toBe("<goldenrod>Haemophiliac<reset> -- heal to 90% first (health 85%).")
    end, true)
  end)
end)

-- The same refusals through the REAL owners: basher/001, mnemosyne/009 and 018 loaded over this file's
-- mnemosyne. Every global they define, and M.swarm, M.magiKite and M.run, are put back afterwards.
describe("Convocation and the real owners' predicates (2026-12-04)", function()
  local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"

  local function withReal(fn)
    local before = {}
    for k, v in pairs(_G) do before[k] = v end
    local run = M.run
    local ok, err = pcall(function()
      scenarioOff(function()
        gmcp = { Room = { Info = { area = "", num = 5, details = { "indoors" } } },
                 Char = { Status = { class = "Runewarden" }, Vitals = { hp = 9400, maxhp = 9400, bal = "1", eq = "1" } } }
        ataxia.vitals = { bal = true, eq = true, hpp = 100, hp = 9400, maxhp = 9400 }
        ataxia.afflictions, ataxia.defences = {}, {}
        ataxia.settings.separator = ";"
        tempTimer = function() return 1 end
        killTimer = function() end
        ataxiaEcho = function() end
        -- Other files leave these over their own state; the swarm's health reader asks them first.
        ataxia_effHp, ataxia_effHpp, ataxia_healthHidden, ataxia_hiddenHealBar = nil, nil, nil, nil
        ataxia_proneShieldHolding = nil -- ataxia/003's, left over its own state by other files
        mnemLastWord = nil
        -- basher/001 keeps these with `or {}`: another file's samples, on its own clock, read as DYING FAST.
        ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
        M.run = { ripple = 33 }
        M.swarm, M.magiKite = nil, nil
        dofile(SCR .. "basher/001_Bashing_Functions.lua")
        dofile(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
        dofile(SCR .. "mnemosyne/018_Magi_Kite.lua")
        ataxia_decision = function(sys, act, why) rows[#rows + 1] = sys .. " " .. tostring(act) .. ": " .. tostring(why) end
        fn(M.swarm, M.magiKite)
      end)
    end)
    M.run = run
    for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
    for k, v in pairs(before) do _G[k] = v end
    if not ok then error(err, 0) end
  end

  local function refusesWith(why)
    prompt()
    expect(#sent).toBe(0)
    expect(M.explore._brazierWhy).toBe(why)
  end

  it("loads, and a safe empty room still sends", function()
    withReal(function(S, K)
      expect(S.state).toBe("idle")
      expect(K.active()).toBeFalse()
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("the prone-shield hold, then a queued shield's window (basher/001 ataxiaBasher_queueOwnedWhy)", function()
    withReal(function()
      ataxia_proneShieldHolding = function() return true end
      refusesWith("a queued command comes first: a stand and a shield wait in the queue (prone-shield hold)")
      ataxia_proneShieldHolding = nil
      ataxiaTemp.shieldQueuedAt = now - 1
      refusesWith("a queued command comes first: a shield is queued")
      now = now + 4 -- the window (ataxiaBasher_SHIELD_QUEUED_HOLD, 4 s) is over
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)

  it("escape mode (009 ataxia_escapeOwnsEq)", function()
    withReal(function()
      ataxiaTemp.escapeMode = true
      refusesWith("the escape owns the equilibrium: escape mode: an escape is leaving the room")
    end)
  end)

  it("a last stand: its shield queued, then up (basher/001 ataxiaBasher_lastStandLive)", function()
    withReal(function()
      ataxiaTemp.lastStandAt = now
      refusesWith("the escape owns the equilibrium: a last-stand shield waits for the equilibrium")
      ataxia.defences.shield = true
      refusesWith("a last stand holds")
    end)
  end)

  it("the Magi kite healing next door (018 K.active)", function()
    withReal(function()
      ataxiaTemp.magiKite = { phase = "away" }
      refusesWith("the Magi kite is running (away)")
    end)
  end)

  it("the player's ESCAPE, a lock retreat's way back, the HIT AND RUN press (009)", function()
    withReal(function(S)
      ataxiaTemp.mnemOut = { from = 4, at = now, ripple = 33, stage = "out" }
      refusesWith("the player's ESCAPE is under way")
      ataxiaTemp.mnemOut = nil
      S._lockReturn = { from = 4, at = now - 10 }
      refusesWith("a lock retreat waits to go back in")
      S._lockReturn = nil
      ataxiaTemp.mnemHitRunForce = { room = 5, ripple = 33, at = now }
      refusesWith("the player pressed HIT AND RUN for this room")
    end)
  end)

  it("health at the escape line, then at the panic floor (009 S._hitRunLadderWhy)", function()
    withReal(function()
      ataxia.vitals.hpp, ataxia.vitals.hp = 30, 2820
      refusesWith("too hurt to pull: health 30% is at the escape line 35%: the escape ladder owns it")
      ataxia.vitals.hpp, ataxia.vitals.hp = 40, 2900
      refusesWith("too hurt to pull: health 2900 is at the panic floor 3000: the escape ladder owns it")
    end)
  end)

  it("one recent hit as big as our health, then half of it (018 K.healthPermits, basher/001)", function()
    withReal(function()
      ataxiaBasher_noteAttackHit(9500, now - 5)
      refusesWith("the kite would not go back in: one hit in there took 9500 and we have 9400")
      ataxiaTemp.attackHits = nil
      ataxiaBasher_noteAttackHit(5000, now - 5)
      refusesWith("the kite would not go back in: one hit took 5000 and we have 9400 (two would kill)")
      now = now + 26 -- the hit leaves the kite's 30 s window
      prompt()
      expect(sent[1]).toBe("touch brazier acolyte")
    end)
  end)
end)

-- Restore shared state for whoever runs after us.
ataxia, ataxiaBasher, ataxiaTemp, send, getEpoch = saved.ataxia, saved.ataxiaBasher, saved.ataxiaTemp, saved.send, saved.getEpoch
mnemConvocation, yajl, postHTTP, getHTTP = saved.mnemConvocation, saved.yajl, saved.postHTTP, saved.getHTTP
line, matches = saved.line, saved.matches
mnemRimewrought = saved.mnemRimewrought
ataxia_escapeOwnsEq, ataxiaBasher_lastStandLive = saved.escapeOwnsEq, saved.lastStandLive
ataxiaBasher_blowMargin, ataxia_decision = saved.blowMargin, saved.decision
mnemHaemophiliac, mnemLastWord, mnemDeathsDemise, magiHotSprings = saved.haemo, saved.lastWord, saved.demise, saved.hotSprings
ataxiaBasher_magiHotSpringsCast, ataxiaBasher_magiHotSpringsHeal = saved.boilCast, saved.boilHeal
ataxiaBasher_magiBloodboilPending, ataxiaBasher_safeHpp = saved.boilPending, saved.safeHpp
ataxia_hiddenHealBar, ataxia_healthHidden, gmcp = saved.hiddenBar, saved.hidden, saved.gmcp
ataxiaBasher_queueOwnedWhy, ataxia_loadCureCommand = saved.queueOwned, saved.loadCure
