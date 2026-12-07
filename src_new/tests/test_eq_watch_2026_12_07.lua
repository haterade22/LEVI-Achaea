--- test_eq_watch_2026_12_07.lua -- the equilibrium watch (ataxia/014_Balance_Timers.lua, ataxia_eqWatchTick)
--
-- THE INCIDENT (kb/raw/live/2026-12-07_disrupted_eq_stuck_margam.txt). In a wade, after a blackout, we
-- were DISRUPTED; one CONCENTRATE ran, and from 12:35:17 the equilibrium stayed down three minutes. The
-- explorer re-sent "room clear -> moving w." every 10 s and nothing asked why. The maintainer's own
-- `diag` at 12:38:18 was followed by "You begin intense concentration to restore your equilibrium." and
-- the equilibrium came back. The maintainer: "We didnt notice EQ never came back and didnt try and
-- figure out why".

require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

-- Every global touched here is saved and put back at the bottom (one Lua state for all test files).
local _saved = {
  getEpoch = getEpoch, send = send, leviEcho = leviEcho, gmcp = gmcp, ataxia_paused = ataxia_paused,
  ataxia_decision = ataxia_decision, matches = matches, ataxiaWades = ataxiaWades,
}
local savedWatch, savedRecovery = ataxiaTemp and ataxiaTemp.eqWatch, ataxiaTemp and ataxiaTemp.recovery

local NOW, out, said = 1000, {}, {}
getEpoch = function() return NOW end
send = function(c) out[#out + 1] = c end
leviEcho = function(tag, text) said[#said + 1] = "[" .. tostring(tag) .. "] " .. tostring(text) end
ataxia_decision = nil
ataxiaWades = nil
gmcp = { Char = { Vitals = { bal = "1", eq = "1", hp = "16372" } } }

dofile("src_new/scripts/levi_ataxia/levi/ataxia/014_Balance_Timers.lua")

local RECOVERY = "src_new/triggers/levi_ataxia/for_levi/leviticus/curing_bals/014_Recovery_Used.lua"
local function gameLine(l)
  local caps = TL.captures(TL.patterns(RECOVERY), l)
  assert(caps, "the Recovery Used trigger does not match: " .. l)
  matches = caps
  dofile(RECOVERY)
end

local function reset()
  NOW, out, said = 1000, {}, {}
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.eqWatch, ataxiaTemp.recovery = nil, nil
  ataxia_paused = function() return false end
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
    expect(said[1]:find("disrupted", 1, true) ~= nil).toBeTrue()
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

  it("a long action of ours is never cut short: its own cost line moves the bound", function()
    reset()
    gmcp.Char.Vitals.eq = "0"; ataxia_eqWatchTick()
    gameLine("Equilibrium used: 20.00s.")       -- a base cost of 20 s (kb/classes)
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
    gameLine("Equilibrium used: 1.53s.")
    NOW = 1001.6; gmcp.Char.Vitals.eq = "1"; ataxia_eqWatchTick()
    expect(concentrates()).toBe(0)
    expect(#said).toBe(0)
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
    local mock = require("mock_mudlet")
    local hs = mock.named_handlers["gmcp.Char.Name"]
    hs[ataxiaTemp.eqWatchLoginH]()
    expect(ataxiaTemp.eqWatch).toBeNil()
  end)

  it("the GMCP vitals handler calls the watch", function()
    local f = io.open("src_new/scripts/levi_ataxia/levi/ataxia/update_stuff/004_ataxia_Vitals_Update.lua", "r")
    local src = f:read("*a"); f:close()
    expect(src:find("pcall(ataxia_eqWatchTick)", 1, true) ~= nil).toBeTrue()
  end)
end)

getEpoch, send, leviEcho, gmcp = _saved.getEpoch, _saved.send, _saved.leviEcho, _saved.gmcp
ataxia_paused, ataxia_decision, matches, ataxiaWades = _saved.ataxia_paused, _saved.ataxia_decision, _saved.matches, _saved.ataxiaWades
ataxiaTemp.eqWatch, ataxiaTemp.recovery = savedWatch, savedRecovery
