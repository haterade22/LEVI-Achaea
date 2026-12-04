--- test_basher_diagnose_gate.lua -- the bashing DIAGNOSE asks only when its answer can change a decision
--
-- The Magi's decision logs of 2026-12-03: 294 round DIAGNOSE picks, a median 3.46 s apart, 6% followed by a
-- class cure within 6 s. 284 of them had a round with `queue addclearfull` within 3 s, which deleted the
-- queued DIAGNOSE before it ran (it waits for equilibrium), so no answer came and the hidden count was never
-- reset: the round asked again every 3 s. basher/001 (ataxiaBasher_diagnoseAsk and the facts above it):
-- (1) ask only when the answer can change the class cure or the lock stage; (2) one DIAGNOSE per
-- ataxiaBasher_DIAG_GAP s; (3) the rounds after it hold until the answer (004 afflictionList) or
-- ataxiaBasher_DIAG_WAIT_MAX s.
--
-- These tests run the real basher/001 round, the real can(x)/003 (the class cure count, the lock
-- components, ataxia_canActive) and the real 004 (confirmedUnknownAff, afflictionList), with the real pool
-- of afflictions a random cure can take (cut out of 008). All test files share ONE Lua state: every global
-- replaced or defined here is put back at the end, under pcall.

local mock = require("mock_mudlet")

local G0 = {}
for k, v in pairs(_G) do G0[k] = v end
local savedContains = table.contains
local function restore()
  for k in pairs(_G) do if G0[k] == nil then _G[k] = nil end end
  for k, v in pairs(G0) do if rawget(_G, k) ~= v then _G[k] = v end end
  table.contains = savedContains
end

local ok, err = pcall(function()
  local clock = 70000
  getEpoch = function() return clock end
  ataxiaEcho = function() end
  get_Battlerage = function() end
  ataxia_saveSettings = function() end
  table.contains = function(t, v)
    if type(t) ~= "table" then return false end
    for _, x in pairs(t) do if x == v then return true end end
    return false
  end

  ataxia = { settings = { separator = ";" }, vitals = {}, afflictions = {}, defences = {} }
  ataxiaBasher = {}
  ataxiaTemp = {}
  ataxiaTables = {}
  gmcp = {
    Room = { Info = { area = "Test Bashing Area", num = 1234 } },
    Char = { Status = { class = "Serpent", level = "80 " }, Vitals = {}, Afflictions = { List = {} } },
    IRE = { Target = { Info = {} } },
  }

  for _, f in ipairs({
    "src_new/scripts/levi_ataxia/levi/ataxia/004_Aff_gains_losses.lua",
    "src_new/scripts/levi_ataxia/levi/ataxia/basher/001_Bashing_Functions.lua",
    "src_new/scripts/levi_ataxia/levi/ataxia/can(x)/003_Lock_breakers.lua",
  }) do
    local okF, errF = pcall(dofile, f)
    if not okF then error("Failed to load " .. f .. ": " .. tostring(errF), 0) end
  end
  do
    local fh = assert(io.open("src_new/scripts/levi_ataxia/levi/ataxia/affliction_tracking_core/008_V3_Integration.lua", "r"))
    local src = fh:read("*a")
    fh:close()
    assert(loadstring(assert(src:match("(treeCurableAffsV3 = %b{})"))))()
  end

  -- The decision log, recorded: what the round picked, held and skipped, with the reason.
  local rec
  ataxiaWhy = {
    open = function() end, close = function() end,
    live = function() return true end, on = function() return true end,
    hold = function(r, ...) rec[#rec + 1] = "hold " .. string.format(r, ...) end,
    pick = function(n, r, ...) rec[#rec + 1] = "pick " .. n .. ": " .. string.format(r, ...) end,
    skip = function(n, r, ...) rec[#rec + 1] = "skip " .. n .. ": " .. string.format(r, ...) end,
  }
  local rows
  ataxia_decision = function(sys, action, why) rows[#rows + 1] = sys .. " " .. action .. ": " .. tostring(why) end

  local rounds = 0
  local function fresh(affs)
    mock.reset()
    clock = clock + 1000
    rounds, rec, rows = 0, {}, {}
    ataxia.afflictions = affs
    ataxia.defences = {}
    ataxia.vitals = { hpp = 100, hp = 4000, maxhp = 5000, mp = 4000, maxmp = 5000, rage = 0, bal = true, eq = true }
    ataxiaTemp = { class = "Serpent" }
    ataxiaBasher.enabled = true
    ataxiaBasher.inMnemosyne = false
    ataxiaBasher.fleeThresholdPct, ataxiaBasher.shieldThresholdPct = 25, 40
    ataxiaBasher_dmgSamples = {}
    ataxia.denizensHere = { [101] = "a rat" }
    ataxia.mnemosyne = nil
    Algedonic = { Stack_My_Affs = function() end, Count_My_Affs = function() return 0 end }
    ataxia_escapeOwnsEq = function() return false end
    ataxiaBasher_canShield = function() return true end
    ataxiaBasher_bashingFuncs = { Serpent = "tAttack" }
    -- MODELLED ON ataxiaBasher_assembleAttack (basher/001): its DIAGNOSE hold, asked with the real
    -- ataxiaBasher_diagnoseRoundHold, then the class round counted. The real one builds the class's
    -- whole round (tAttack, battlerage, riders, the class cure), which this file does not load; its
    -- subject is the ask and the wait. The real round, with the wand and Maran it runs before the hold,
    -- is in test_wade_map_escape_2026_12_04.lua ("the DIAGNOSE wait holds an ordinary attack only").
    ataxiaBasher_assembleAttack = function()
      local hold = ataxiaBasher_diagnoseRoundHold()
      if hold then return ataxiaWhy.hold("%s", hold) end
      rounds = rounds + 1
    end
  end

  local function round()
    mock.sent_commands = {}
    rec = {}
    ataxiaBasher_attack()
    return table.concat(mock.sent_commands, " | ")
  end
  local function said(needle)
    for _, r in ipairs(rec) do if r:find(needle, 1, true) then return true end end
    return false
  end
  local function hidden(n)
    line = "You are confused as to the effects of the venom."
    mock.sent_commands = {}
    for _ = 1, n do confirmedUnknownAff() end
    return table.concat(mock.sent_commands, " | ")
  end

  describe("the bashing DIAGNOSE asks only when the answer can change a decision", function()
    it("the class cure: one known + two hidden can reach three -> the round sends DIAGNOSE and says why", function()
      fresh({ unknown = 2, slickness = true })
      expect(round()).toBe("queue addclear freestand diagnose")
      expect(rounds).toBe(0)
      expect(said("pick diagnose: 2 hidden afflictions: the class cure: 1 known + 2 hidden can reach 3")).toBeTrue()
    end)

    it("nothing known: two hidden reach neither the class cure nor a lock -> no DIAGNOSE, the round attacks, the skip says why", function()
      fresh({ unknown = 2 })
      expect(round()).toBe("")
      expect(rounds).toBe(1)
      expect(said("skip diagnose: 2 hidden afflictions, but no answer can change a decision: 0 known + 2 hidden stay under the class cure's 3; no lock affliction known")).toBeTrue()
    end)

    it("the class cure is used (cooldown) and no lock affliction is known -> no DIAGNOSE", function()
      fresh({ unknown = 4, clumsiness = true })
      ataxiaTemp.activeCureUsed = true
      expect(round()).toBe("")
      expect(said("no class cure can be used now; no lock affliction known")).toBeTrue()
    end)

    it("the class cure is already due on three known afflictions -> no DIAGNOSE for it", function()
      fresh({ unknown = 2, clumsiness = true, nausea = true, dizziness = true })
      expect(round()).toBe("")
      expect(said("the class cure is due on 3 known afflictions already")).toBeTrue()
    end)

    it("the lock: asthma known, the class cure used -> DIAGNOSE (a hidden venom can be the second component)", function()
      fresh({ unknown = 2, asthma = true })
      ataxiaTemp.activeCureUsed = true
      expect(round()).toBe("queue addclear freestand diagnose")
      expect(said("the lock: 1 of asthma, slickness and anorexia known")).toBeTrue()
    end)

    it("prone: no freestand DIAGNOSE (it would wait behind a held round), the round stands us", function()
      fresh({ unknown = 2, slickness = true, prone = true })
      expect(round()).toBe("")
      expect(rounds).toBe(1)
      expect(said("but prone")).toBeTrue()
    end)

    it("below two hidden afflictions nothing is wanted and nothing is recorded", function()
      fresh({ unknown = 1, slickness = true, clumsiness = true })
      round()
      expect(said("diagnose")).toBeFalse()
    end)
  end)

  describe("the round waits for the DIAGNOSE's answer, so its addclearfull cannot delete it", function()
    it("after the send the rounds hold; the game's full list ends the wait; the round attacks", function()
      fresh({ unknown = 2, slickness = true })
      expect(round()).toBe("queue addclear freestand diagnose")
      clock = clock + 0.5
      expect(round()).toBe("")
      expect(rounds).toBe(0)
      expect(said("hold a queued DIAGNOSE waits for its answer")).toBeTrue()
      gmcp.Char.Afflictions.List = { { name = "slickness" } }
      afflictionList() -- the answer: the hidden count is gone, the wait ends
      expect(ataxia.afflictions.unknown).toBeNil()
      expect(round()).toBe("")
      expect(rounds).toBe(1)
    end)

    it("no answer: the wait ends at its bound with one record, and the round attacks", function()
      fresh({ unknown = 2, slickness = true })
      round()
      clock = clock + ataxiaBasher_DIAG_WAIT_MAX + 0.1
      expect(round()).toBe("")
      expect(rounds).toBe(1)
      local found = false
      for _, r in ipairs(rows) do if r:find("no answer to the DIAGNOSE in 4 s", 1, true) then found = true end end
      expect(found).toBeTrue()
    end)
  end)

  -- 2026-12-04 review, item 8: a send that deletes the queued DIAGNOSE ends the wait at once; it
  -- waited the whole ataxiaBasher_DIAG_WAIT_MAX for an answer that could not come.
  describe("the wait ends when a send deletes its DIAGNOSE (ataxiaBasher_diagnoseNoteSent)", function()
    it("an ADDCLEAR of another queue leaves it; one of its own queue ends it, with the record", function()
      fresh({ unknown = 2, slickness = true })
      expect(round()).toBe("queue addclear freestand diagnose")
      expect(ataxiaBasher_diagnoseNoteSent("queue addclear eq cast bloodboil", "test")).toBeFalse()
      expect(ataxiaBasher_diagnoseNoteSent("queue addclear free lvmove", "test")).toBeFalse()
      expect(ataxiaBasher_diagnoseNoteSent("queue addclear freestand touch shield", "the shield")).toBeTrue()
      expect(rows[#rows]).toBe("diagnose hold: the DIAGNOSE wait ends: the shield deleted the queued DIAGNOSE "
        .. "(queue addclear freestand touch shield) -- the rounds go on")
      expect(round()).toBe("")
      expect(rounds).toBe(1)
    end)

    it("`cq all` and a `queue addclearfull` round end a `free` wait; `queue addclearfully` is no such line", function()
      fresh({ slickness = true })
      hidden(2)                                         -- 004's `queue add free diagnose`
      expect(ataxiaBasher_diagnoseNoteSent("queue addclearfully x", "test")).toBeFalse()
      expect(ataxiaBasher_diagnoseNoteSent("queue addclearfull freestand stand;kill rat", "the round")).toBeTrue()
      ataxiaBasher_diagnoseSent()
      expect(ataxiaBasher_diagnoseNoteSent("cq all", "the flee")).toBeTrue()
      expect(ataxiaTemp.diagWaitUntil).toBeNil()
    end)
  end)

  describe("one DIAGNOSE per ataxiaBasher_DIAG_GAP seconds", function()
    it("two new hidden afflictions right after an answer: held, with the reason; after the gap: sent", function()
      fresh({ unknown = 2, slickness = true })
      round()
      gmcp.Char.Afflictions.List = { { name = "slickness" } }
      afflictionList()
      ataxia.afflictions.unknown = 2
      clock = clock + 2
      expect(round()).toBe("")
      expect(said("a DIAGNOSE went out 2.0 s ago (one per 8 s)")).toBeTrue()
      clock = clock + ataxiaBasher_DIAG_GAP
      expect(round()).toBe("queue addclear freestand diagnose")
    end)
  end)

  describe("004 confirmedUnknownAff: the same rule, the same gap, and the round waits for its answer", function()
    it("the second hidden venom with one known: sent, recorded, and the round holds for the answer", function()
      fresh({ slickness = true })
      expect(hidden(2)).toBe("queue add free diagnose")
      expect(rows[#rows]:find("diagnose sent queue add free diagnose: 2 hidden afflictions: the class cure", 1, true) ~= nil).toBeTrue()
      expect(round()).toBe("")
      expect(rounds).toBe(0)
      expect(hidden(1)).toBe("") -- a third hidden one inside the gap: no second DIAGNOSE
      expect(rows[#rows]:find("one per 8 s", 1, true) ~= nil).toBeTrue()
    end)

    it("prone does not hold a `free` DIAGNOSE", function()
      fresh({ slickness = true, prone = true })
      expect(hidden(2)).toBe("queue add free diagnose")
    end)

    it("two hidden venoms with nothing known: no DIAGNOSE, and the hold row says why", function()
      fresh({})
      expect(hidden(2)).toBe("")
      expect(rows[#rows]:find("diagnose hold: 2 hidden afflictions, but no answer can change a decision", 1, true) ~= nil).toBeTrue()
    end)
  end)
end)

restore()
if not ok then error(err, 0) end
