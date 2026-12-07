-- test_panic_room_hold.lua -- a room that panicked us twice waits (2026-12-04, ripple 29, Magi).
-- Live: a scout and a priest in 64329. Six walks in from 59829 ("room clear -> moving ne." after each
-- "fully recovered ... landing and resuming"), five panic tumbles sw out of it, death on the sixth.
-- The sweep never counted the panics: the room was a normal backtrack target every time.
--
-- The REAL code runs: the map (005), the explorer's step picker (008), the swarm's panic (009).
-- Only the panic's readiness gate is stubbed: the subject is what the panic leaves behind.
local mock = require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end

local clock, sent, said = 50000, {}, {}
getEpoch = function() return clock end
send = function(c) sent[#sent + 1] = tostring(c) end
cecho = function(t) said[#said + 1] = tostring(t) end
ataxiaEcho = cecho
ataxia_isMaintainer = function() return true end
tempTimer = function() return 1 end
killTimer = function() return true end
gmcp = { Room = { Info = { num = 64329, details = { "outdoors" } } }, Char = {} }
ataxia = { settings = { separator = ";" }, vitals = { hpp = 60 }, afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true }
ataxiaTemp = {}
mnemMaklaksPromise, mnemRollHide, mnemTerrorSkies = nil, true, false

local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
local function load(path)
  local okL, errL = pcall(dofile, SCR .. path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end

local ok, err = pcall(function()
  load("ataxia/003_Queueing_Related.lua")
  load("mnemosyne/005_Ripple_Map.lua")
  load("mnemosyne/008_Explorer.lua")
  load("mnemosyne/009_Swarm_Tactics.lua")
  local M = ataxia.mnemosyne
  local S, MAP = M.swarm, M.map
  local cfg = { swarm = { enabled = true, threshold = 3 } }
  M._cfg = function() return cfg end
  M.echo = function(t) said[#said + 1] = tostring(t) end
  M._scheduleTick = function() end
  local realReady = S.panicTumbleReady

  -- 59827 -e-> 59828 -e-> 59829 -ne-> 64329. 59827 keeps an unexplored south (two steps back);
  -- 64329, the room of the scout and the priest, keeps an unexplored north (one step).
  local function ripple(otherDoor)
    S.onRipple()
    MAP.reset()
    M.run = { ripple = 29 }
    ataxiaTemp = {}
    S.state, S._lastPanicAt, S.retreatSpentAt, S._retreat = "idle", nil, nil, nil
    MAP.onRoom(59827, "Endless sands", otherDoor and { east = 59828, south = 0 } or { east = 59828 }, nil)
    MAP.onRoom(59828, "Endless sands", { west = 59827, east = 59829 }, "east")
    MAP.onRoom(59829, "Endless sands", { west = 59828, northeast = 64329 }, "east")
  end
  local function walkInAndPanic()
    MAP.onRoom(64329, "Endless sands", { southwest = 59829, north = 0 }, "northeast")
    S.state, S._lastPanicAt, S.retreatSpentAt, S._retreat = "idle", nil, nil, nil
    expect(S._maybePanic(60, true)).toBeTrue()                 -- DYING FAST (60% hp), tumble sw
    MAP.onRoom(59829, "Endless sands", { west = 59828, northeast = 64329 }, "southwest")
    S.state = "idle"                                            -- healed: "landing and resuming"
  end

  describe("a room that panicked us twice", function()
    it("the first panic still walks back in (heal up, then go back in)", function()
      S.panicTumbleReady = function() return "sw" end
      ripple(true)
      walkInAndPanic()
      expect(M._nextExploreStep()).toBe("ne")
      S.panicTumbleReady = realReady
    end)

    it("after the second, the sweep takes the other target first (before: ne, a sixth time)", function()
      S.panicTumbleReady = function() return "sw" end
      ripple(true)
      walkInAndPanic()
      walkInAndPanic()
      expect(ataxiaTemp.mnemPanicRooms[64329]).toBe(2)
      expect(M._panicHeld(59829, "ne")).toBeTrue()
      expect(M._nextExploreStep()).toBe("w")
      S.panicTumbleReady = realReady
    end)

    it("with nothing else left it goes back in, and the count dies with the ripple", function()
      S.panicTumbleReady = function() return "sw" end
      ripple(false)
      walkInAndPanic()
      walkInAndPanic()
      expect(M._nextExploreStep()).toBe("ne")
      MAP.reset()
      expect(ataxiaTemp.mnemPanicRooms).toBeNil()
      S.panicTumbleReady = realReady
    end)
  end)

  -- Review 2026-12-07: the Bravado clock (009 S._hitRunApplies) reads the explorer's fight stamp. M.explore is saved and
  -- the tower reuses room numbers, so the stamp must die with the ripple, and with the explorer's stop.
  describe("the fight stamp is per ripple", function()
    it("a ripple reset and an explorer stop drop fightingRoom and fightingAt", function()
      M.explore.fightingRoom, M.explore.fightingAt = 200, clock
      MAP.reset()
      expect(M.explore.fightingRoom).toBeNil()
      expect(M.explore.fightingAt).toBeNil()
      M.explore.on = true
      M.explore.fightingRoom, M.explore.fightingAt = 200, clock
      M._exploreStop("test")
      expect(M.explore.fightingRoom).toBeNil()
      expect(M.explore.fightingAt).toBeNil()
    end)
  end)
  S.panicTumbleReady = realReady
end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
