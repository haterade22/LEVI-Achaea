--- test_eq_watch_2026_12_07.lua -- the equilibrium watch (ataxia/014_Balance_Timers.lua, ataxia_eqWatchTick)
--
-- THE INCIDENT (kb/raw/live/2026-12-07_disrupted_eq_stuck_margam.txt). In a wade, after a blackout, we
-- were DISRUPTED; one CONCENTRATE ran, and from 12:35:17 the equilibrium stayed down three minutes. The
-- explorer re-sent "room clear -> moving w." every 10 s and nothing asked why. The maintainer's own
-- `diag` at 12:38:18 was followed by "You begin intense concentration to restore your equilibrium." and
-- the equilibrium came back. The maintainer: "We didnt notice EQ never came back and didnt try and
-- figure out why".

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

-- Every global touched here is saved and put back at the bottom (one Lua state for all test files).
local _saved = {
  getEpoch = getEpoch, send = send, leviEcho = leviEcho, gmcp = gmcp, ataxia_paused = ataxia_paused,
  ataxia_decision = ataxia_decision, matches = matches, ataxiaWades = ataxiaWades, line = line,
  target = target, ataxiaBasher = ataxiaBasher, ataxia_gotbal = ataxia_gotbal,
  ataxiagui_updateVitals = ataxiagui_updateVitals, ataxia_hiddenHpTick = ataxia_hiddenHpTick,
  ataxia_numbNoteDrop = ataxia_numbNoteDrop, ataxia_Vitals_Update = ataxia_Vitals_Update,
}
ataxia = ataxia or {}
local savedAtaxia = { vitals = ataxia.vitals, lowhpalert = ataxia.lowhpalert, afflictions = ataxia.afflictions }
ataxiaTemp = ataxiaTemp or {}
local savedTemp = {}
for _, k in ipairs({ "eqWatch", "recovery", "concentrateBegunAt", "eqWatchLoginH", "eqWatchErrSaid", "class" }) do
  savedTemp[k] = ataxiaTemp[k]
end
local loginHandlersBefore = mock.named_handlers["gmcp.Char.Name"] and #mock.named_handlers["gmcp.Char.Name"] or 0

local NOW, out, said = 1000, {}, {}
getEpoch = function() return NOW end
send = function(c) out[#out + 1] = c end
leviEcho = function(tag, text) said[#said + 1] = "[" .. tostring(tag) .. "] " .. tostring(text) end
ataxia_decision = nil
ataxiaWades = nil
gmcp = { Char = { Vitals = { bal = "1", eq = "1", hp = "16372" } } }

dofile("src_new/scripts/levi_ataxia/levi/ataxia/014_Balance_Timers.lua")

-- Run a real trigger: its pattern on the line, then its body with `matches` / `line` set.
local function fire(path, l)
  local caps = TL.captures(TL.patterns(path), l)
  assert(caps, "the trigger does not match: " .. l)
  matches, line = caps, l
  dofile(path)
end
local RECOVERY = "src_new/triggers/levi_ataxia/for_levi/leviticus/curing_bals/014_Recovery_Used.lua"
local CONC = "src_new/triggers/levi_ataxia/for_levi/leviticus/curing_bals/015_Concentrate_Begun.lua"
local EQLINE = "src_new/triggers/levi_ataxia/for_levi/leviticus/balances/007_EQ.lua"

local function reset()
  NOW, out, said = 1000, {}, {}
  ataxiaTemp.eqWatch, ataxiaTemp.concentrateBegunAt = nil, nil
  ataxiaTemp.recovery = { eq = 900 }        -- cost lines are on: one came earlier this session
  ataxia_paused = function() return false end
  ataxia.afflictions = {}
  gmcp.Char.Vitals.eq, gmcp.Char.Vitals.hp = "1", "16372"
end

local function concentrates()
  local n = 0
  for _, c in ipairs(out) do if c == "concentrate" then n = n + 1 end end
  return n
end

describe("the equilibrium watch (2026-12-07, the Margam wade)", function()
  it("equilibrium down with no cost line: CONCENTRATE after 10 s, bounded with a backoff, and says why", function()
    reset()
    gmcp.Char.Vitals.eq = "0"                  -- 12:35:17: the prompt has no `e` from here
    local did, why = ataxia_eqWatchTick()
    expect(did).toBeNil()
    expect(why:find("inside the bound", 1, true) ~= nil).toBeTrue()
    NOW = 1005; ataxia_eqWatchTick()           -- the 5 s prompts of the paste
    expect(concentrates()).toBe(0)
    NOW = 1010.5
    did, why = ataxia_eqWatchTick()
    expect(did).toBe("concentrate")
    expect(concentrates()).toBe(1)
    expect(said[1]:find("EQ STUCK", 1, true) ~= nil).toBeTrue()
    expect(said[1]:find("unexplained, in case we are disrupted", 1, true) ~= nil).toBeTrue()
    NOW = 1012
    did, why = ataxia_eqWatchTick()            -- the next prompt: no spam
    expect(did).toBeNil()
    expect(why:find("backoff", 1, true) ~= nil).toBeTrue()
    expect(concentrates()).toBe(1)
    NOW = 1015.6; ataxia_eqWatchTick()
    NOW = 1026; ataxia_eqWatchTick()
    expect(concentrates()).toBe(3)
    NOW = 1050; did, why = ataxia_eqWatchTick()
    NOW = 1060; ataxia_eqWatchTick()
    expect(did).toBeNil()
    expect(why:find("gave up", 1, true) ~= nil).toBeTrue()
    expect(concentrates()).toBe(3)             -- three tries, never more
    local gaveUp = 0
    for _, s in ipairs(said) do if s:find("diagnose", 1, true) then gaveUp = gaveUp + 1 end end
    expect(gaveUp).toBe(1)                     -- said once
    gmcp.Char.Vitals.eq = "1"                  -- "You have recovered equilibrium."
    NOW = 1061; ataxia_eqWatchTick()
    expect(said[#said]:find("EQ BACK", 1, true) ~= nil).toBeTrue()
    expect(ataxiaTemp.eqWatch).toBeNil()
  end)

  it("disrupted known: the line names the cure of disrupted", function()
    reset()
    ataxia.afflictions.disrupted = true
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    NOW = 1011; ataxia_eqWatchTick()
    expect(said[1]:find("the cure of disrupted", 1, true) ~= nil).toBeTrue()
  end)

  it("no cost line seen this session (SEEBALANCES off by default): the bound is 30 s", function()
    reset()
    ataxiaTemp.recovery = nil
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    NOW = 1029; ataxia_eqWatchTick()
    expect(concentrates()).toBe(0)
    NOW = 1030.5
    local did, why = ataxia_eqWatchTick()
    expect(did).toBe("concentrate")
    expect(why:find("no cost line seen this session", 1, true) ~= nil).toBeTrue()
  end)

  it("a long action of ours is never cut short: its own cost line moves the bound", function()
    reset()
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    -- modelled on "Equilibrium used: 1.53s." (the raw file, Part A); 20.00 s is a base cost in kb/classes
    fire(RECOVERY, "Equilibrium used: 20.00s.")
    NOW = 1015; ataxia_eqWatchTick()
    NOW = 1022.9; ataxia_eqWatchTick()
    expect(concentrates()).toBe(0)
    NOW = 1023.5
    local did, why = ataxia_eqWatchTick()
    expect(did).toBe("concentrate")
    expect(why:find("its cost line", 1, true) ~= nil).toBeTrue()
  end)

  it("a normal round (the concentrate's own 1.53 s) never fires it", function()
    reset()
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    fire(RECOVERY, "Equilibrium used: 1.53s.")   -- the raw file, Part A
    NOW = 1001.6; gmcp.Char.Vitals.eq = "1"; ataxia_eqWatchTick()
    expect(concentrates()).toBe(0)
    expect(#said).toBe(0)
  end)

  -- A queued attack runs right after "You have recovered equilibrium." with no prompt between (the raw
  -- file, Part B rows "You have recovered equilibrium." / "[System]: Running queued equilibrium command"),
  -- so GMCP may never show eq "1" between rounds.
  it("the game's recovery line ends the loss even when GMCP never shows eq up", function()
    reset()
    ataxiaBasher, target = { enabled = false }, nil
    ataxia_gotbal = function() end
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    NOW = 1008
    fire(EQLINE, "You have recovered equilibrium.")
    NOW = 1009; ataxia_eqWatchTick()            -- the next round's eq "0"
    NOW = 1015; ataxia_eqWatchTick()            -- 15 s since the first loss, 6 since this one
    expect(concentrates()).toBe(0)
    expect(ataxiaTemp.eqWatch.downAt).toBe(1009)
  end)

  it("no CONCENTRATE while one runs (its begin line), then one after the hold", function()
    reset()
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    NOW = 1009
    fire(CONC, "You begin intense concentration to restore your equilibrium.") -- the raw file, Part A
    NOW = 1011
    local did, why = ataxia_eqWatchTick()
    expect(did).toBeNil()
    expect(why:find("a CONCENTRATE began", 1, true) ~= nil).toBeTrue()
    NOW = 1013.6
    did = ataxia_eqWatchTick()
    expect(did).toBe("concentrate")
    expect(ataxia_eqWatchSentRecently(3)).toBeTrue()
  end)

  it("paused: no CONCENTRATE, one line that says why", function()
    reset()
    ataxia_paused = function() return true end
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    NOW = 1011; local did, why = ataxia_eqWatchTick()
    NOW = 1012; ataxia_eqWatchTick()
    expect(did).toBeNil()
    expect(why).toBe("the system is paused")
    expect(concentrates()).toBe(0)
    expect(#said).toBe(1)
  end)

  it("dead: nothing", function()
    reset()
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    gmcp.Char.Vitals.hp = "0"
    NOW = 1020; local did, why = ataxia_eqWatchTick()
    expect(did).toBeNil()
    expect(why).toBe("we are dead")
  end)

  it("a login starts the watch fresh", function()
    reset()
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    expect(ataxiaTemp.eqWatch ~= nil).toBeTrue()
    mock.named_handlers["gmcp.Char.Name"][ataxiaTemp.eqWatchLoginH]()
    expect(ataxiaTemp.eqWatch).toBeNil()
  end)

  -- The real GMCP handler, driven with a vitals table: it runs the watch, and says its first error once.
  it("the GMCP vitals handler runs the watch, and says a fault of it once", function()
    reset()
    dofile("src_new/scripts/levi_ataxia/levi/ataxia/update_stuff/004_ataxia_Vitals_Update.lua")
    ataxiaBasher, ataxiagui_updateVitals = { enabled = false }, function() end
    ataxia_hiddenHpTick, ataxia_numbNoteDrop = nil, nil
    ataxia.vitals, ataxia.lowhpalert = nil, 35
    ataxiaTemp.class, ataxiaTemp.eqWatchErrSaid = "Magi", nil
    gmcp.Char.Status = { class = "Magi" }
    local V = gmcp.Char.Vitals
    V.maxhp, V.mp, V.maxmp, V.ep, V.maxep, V.wp, V.maxwp, V.nl = "16372", "100", "100", "100", "100", "100", "100", "1"
    V.charstats = { "Bleed: 0" }
    V.eq = "0"
    ataxia_Vitals_Update()
    expect(ataxiaTemp.eqWatch and ataxiaTemp.eqWatch.downAt).toBe(1000)
    NOW = 1011; ataxia_Vitals_Update()
    expect(concentrates()).toBe(1)
    local realTick = ataxia_eqWatchTick
    ataxia_eqWatchTick = function() error("boom") end
    ataxia_Vitals_Update(); ataxia_Vitals_Update()
    ataxia_eqWatchTick = realTick
    local errs = 0
    for _, s in ipairs(said) do if s:find("the equilibrium watch failed", 1, true) then errs = errs + 1 end end
    expect(errs).toBe(1)
  end)
end)

getEpoch, send, leviEcho, gmcp = _saved.getEpoch, _saved.send, _saved.leviEcho, _saved.gmcp
ataxia_paused, ataxia_decision, matches, ataxiaWades = _saved.ataxia_paused, _saved.ataxia_decision, _saved.matches, _saved.ataxiaWades
line, target, ataxiaBasher, ataxia_gotbal = _saved.line, _saved.target, _saved.ataxiaBasher, _saved.ataxia_gotbal
ataxiagui_updateVitals, ataxia_hiddenHpTick = _saved.ataxiagui_updateVitals, _saved.ataxia_hiddenHpTick
ataxia_numbNoteDrop, ataxia_Vitals_Update = _saved.ataxia_numbNoteDrop, _saved.ataxia_Vitals_Update
ataxia.vitals, ataxia.lowhpalert, ataxia.afflictions = savedAtaxia.vitals, savedAtaxia.lowhpalert, savedAtaxia.afflictions
for k, v in pairs(savedTemp) do ataxiaTemp[k] = v end
for _, k in ipairs({ "eqWatch", "recovery", "concentrateBegunAt", "eqWatchLoginH", "eqWatchErrSaid", "class" }) do
  ataxiaTemp[k] = savedTemp[k]
end
-- The login handler this file's load registered goes again (the mock's kill is a no-op).
local hs = mock.named_handlers["gmcp.Char.Name"]
while hs and #hs > loginHandlersBefore do table.remove(hs) end
