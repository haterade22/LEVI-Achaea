-- test_swarm_death_2026_11_30.lua -- the Dyissan swarm death (Leviticus, Magi, v4.7.541, the
-- Mnemosyne tower, five Dyissans). Evidence: kb/raw/live/dyissan_swarm_death_2026-11-30.txt.
--
-- The timeline the four fixes answer (OURS, the death log):
--   10:08:19.8  DYING FAST -- 66%, bound. 0.5 s later a potash heal read 93% and the intent was gone.
--   10:08:20.4  the swarm PULLED ("hit once and pull back"); the hit was `cast stormhammer`
--               ("Equilibrium used: 4.69s"), and the mountjump out waited for it at 65 -> 49%.
--   10:08:27.3  arrival DIAGNOSE (0.78 s), and the class-cure heartbeat's raw `cast bloodboil` queued
--               behind it (3.12 s); no echo, and its decision record folded into one 67 minutes old.
--   10:08:28.6  the last stand's `touch shield` queued; 28.75 the panic tumble's `cq all` deleted it.
--   10:08:30.2  slain, the equilibrium still down.
--
-- The four fixes, approved by the maintainer 2026-11-30, and the cases of the brief:
--   (a) dying fast, then a heal: no pull hit within `dyingFastMemory` s; the escape goes first.
--   (b) the Magi's pull hit: stormhammer at 3+ denizens, else the staffcast (2026-12-01).
--   (c) dying fast with Roll Hide ready: the tumble; without it: the mountjump.
--   (d) an escape queued, escape mode, a last stand queued: no bloodboil from any sender (the Hot
--       Springs cast, the class-cure heartbeat, the ladder).
--   (e) the panic with Roll Hide: the tumble and no shield; without it: the shield, and the panic
--       does not replace it.
--   (f) the decision log: a twin record older than `repeatGap` is a new D row.
--
-- REAL code: ataxia/003, basher/001, 002, 017, can(x)/003, mnemosyne/009, 018, deffing/001, and,
-- in its own world at the end, misc_scripts/034. One shared Lua state: every global is restored.

ataxia_isMaintainer = function() return true end -- the maintainer's bracers raise the wall in room 200 (misc_scripts/038); the runner puts it back
local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realIo = io

local clock = 50000
getEpoch = function() return clock end

local echoes, sent, rows = {}, {}, {}
function ataxiaEcho(m) echoes[#echoes + 1] = tostring(m) end
cecho = function(m) echoes[#echoes + 1] = tostring(m) end
function get_Battlerage() end
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
send = function(c) sent[#sent + 1] = tostring(c) end
local timers = {}
tempTimer = function(d, fn) timers[#timers + 1] = { d = d, fn = fn }; return #timers end
killTimer = function() end
-- The decision log is not loaded until (f): a recorder stands in for its one entry point.
ataxia_decision = function(sys, act, why) rows[#rows + 1] = { sys = sys, act = act, why = why } end
-- The real contract of affed (004_Aff_gains_losses): a cured stack sits at 0.
function affed(what)
  local v = ataxia.afflictions[tostring(what):lower()]
  if v == nil or v == false then return false end
  if type(v) == "number" then return v > 0 end
  return true
end
local mountedNow = false
ataxiaBasher_isMounted = function() return mountedNow end
local extremeNow = false

gmcp = { Room = { Info = { area = "", num = 7200, details = { "indoors" } } },
         Char = { Status = { class = "Magi" }, Vitals = { hp = 8000, maxhp = 20000, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 }, defences = { current = "" } },
           vitals = { hpp = 50, hp = 10000, maxhp = 20000, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, ownDenizens = { "ashbeast" },
                 fleeThresholdPct = 25, shieldThresholdPct = 40 }
ataxiaTemp = {}
ataxiaTables = {}
target = 101

local cfg = { swarm = { enabled = true, threshold = 3 } }
local MAP = {
  current = 200, rooms = {},
  OFFSETS = { north = {0,1}, south = {0,-1}, east = {1,0}, west = {-1,0} },
  OPPOSITE = { north = "south", south = "north", east = "west", west = "east", up = "down", down = "up" },
}
local LONG = { n = "north", s = "south", e = "east", w = "west", u = "up", d = "down" }
local SHORT = {}
for s, l in pairs(LONG) do SHORT[l] = s end
function MAP.normDir(d) return LONG[d] or (SHORT[d] and d) or nil end
function MAP.shortDir(d) return SHORT[d] or d end
local function count() local n = 0 for _ in pairs(ataxia.denizensHere) do n = n + 1 end return n end
ataxia.mnemosyne = {
  map = MAP, run = { ripple = 1 },
  explore = { on = true, fromRoom = 100, fromDir = "n" },
  _navRefusal = function() return nil end,
  _cfg = function() return cfg end,
  _roomHasDenizens = function() return count() > 0 end,
  _denizenCount = count,
  _scheduleTick = function() end,
  _tacticalArm = function() end,
  _disarmMove = function() end,
  _exploreEcho = function(m) echoes[#echoes + 1] = tostring(m) end,
  echo = function(m) echoes[#echoes + 1] = tostring(m) end,
  runHasAffix = function() return false end,
}

local function load(path)
  local okL, errL = pcall(dofile, path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
load(SCR .. "ataxia/003_Queueing_Related.lua")
load(SCR .. "basher/001_Bashing_Functions.lua")
load(SCR .. "basher/002_Class_Bashing.lua")
load(SCR .. "basher/017_Magi_Reflection.lua")
load(SCR .. "can(x)/003_Lock_breakers.lua")
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
load(SCR .. "mnemosyne/018_Magi_Kite.lua")
trueDef = function(d) return tostring(d):lower() end
load(SCR .. "deffing/001_Defence_API.lua")
-- The real pool a random cure can take, cut out of 008 (the rest of that file needs the tracker).
do
  local fh = assert(io.open(SCR .. "affliction_tracking_core/008_V3_Integration.lua", "r"))
  local src = fh:read("*a")
  fh:close()
  assert(loadstring(assert(src:match("(treeCurableAffsV3 = %b{})"))))()
end
local M = ataxia.mnemosyne
local S, K = M.swarm, M.magiKite
function ataxiaBasher_assembleBattlerage() return "BRAGE" end
ataxiaBasher_magiStormPrep = function() end
local validTargets = 0
ataxiaBasher_validTargets = function() return validTargets end
-- The damage watchdog is the input of the dying-fast rule; it is driven by hand here.
ataxiaBasher_isDamageRateExtreme = function() return extremeNow end
ataxiaBasher_secondsToLive = function() return 6 end

local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function sentHas(part)
  for _, c in ipairs(sent) do if has(c, part) then return true end end
  return false
end
local function echoHas(part)
  for _, e in ipairs(echoes) do if has(e, part) then return true end end
  return false
end
local function rowHas(sys, part)
  for _, r in ipairs(rows) do
    if r.sys == sys and (has(r.act, part) or has(r.why, part)) then return true end
  end
  return false
end
-- A move goes out as `setalias lvmove <body>` + `queue addclear free lvmove`: the body is the move.
local function moveBody()
  local a = ataxiaTemp.chainAlias and ataxiaTemp.chainAlias.lvmove
  return a and a.text or nil
end
local function moved(part)
  for _, c in ipairs(sent) do
    if c == "queue addclear free lvmove" or has(c, "lvmove") then
      return part == nil or has(moveBody(), part)
    end
  end
  return false
end
local function setHp(pct)
  ataxia.vitals.hpp = pct
  ataxia.vitals.hp, ataxia.vitals.maxhp = pct * 200, 20000
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = pct * 200, 20000
end
local function mobs(n, base)
  ataxia.denizensHere = {}
  for i = 1, n do ataxia.denizensHere[tostring((base or 100) + i)] = "a Dyissan " .. i end
end

-- Room 100 (cleared) is south of the fight room 200; room 300 is north of it (unexplored).
local function world(n, hp)
  clock = 50000
  if K.active() then K.stop("fixture") end
  S.onRipple()
  sent, echoes, rows, timers = {}, {}, {}, {}
  ataxiaTemp = { class = "Magi", denizenState = {} } -- denizenState: basher/008, when an earlier file loaded it
  attemptedLockBreak = nil -- the class cure's 1.5 s throttle (can(x)/003), a global
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  S._lastEmergencyAt, S._lastDisengageAt, S._hsSaid, S._lastPanicAt = nil, nil, nil, nil
  S._dyingFastAt, S._leftAt, S._escapeStartedAt = nil, nil, nil
  S.retreatSpentAt, S._retreat = nil, nil
  S.state = "idle"
  S.swarmRoom = nil
  S.recoverGround, S.recoverTarget, S.recoverStarted = nil, nil, nil
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end
  if S._clearHold then S._clearHold() end
  cfg.swarm = { enabled = true, threshold = 3 }
  MAP.current = 200
  MAP.rooms = {
    [100] = { visited = true, exits = { north = 200 } },
    [200] = { visited = true, exits = { south = 100 } },
  }
  M.explore.on, M.explore.fromRoom, M.explore.fromDir = true, 100, "n"
  gmcp.Room.Info.num, gmcp.Room.Info.area, gmcp.Room.Info.details = 7200, "", { "indoors" }
  gmcp.Room.Info.name = nil
  gmcp.Char.Status.class = "Magi"
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, ownDenizens = { "ashbeast" },
                   fleeThresholdPct = 25, shieldThresholdPct = 40, shielded = false }
  ataxia.afflictions, ataxia.defences = {}, {}
  ataxia.vitals.bal, ataxia.vitals.eq = true, true
  ataxia.vitals.mp, ataxia.vitals.maxmp = 10000, 10000
  mnemEvocationFire, mnemEvocationEarth, mnemMasterOfFour, mnemEvocationWater = false, false, false, false
  mnemWintersHeart, magiKkractle, mnemRollHide, mnemTerrorSkies, mnemDeluge = false, false, false, false, nil
  magiHotSprings = false
  S.grounded, S.flying, S.flightConfirmed, S.flightUpAt, S.flightDownAt = nil, nil, nil, nil, nil
  extremeNow, mountedNow, validTargets = false, false, 0
  target = 101
  mobs(n or 5)
  setHp(hp or 90)
end

-- The basher's whole round (ataxiaBasher_attack: the holds, the danger level, the predicate, then
-- the class ladder), as the vitals dispatcher runs it.
local function round()
  sent = {}
  ataxiaBasher_attack()
  return sent[#sent]
end
-- Three afflictions a random cure takes: the class cure (bloodboil, the Magi) is due.
local function threeAffs()
  ataxia.afflictions = { clumsiness = true, nausea = true, recklessness = true }
  expect(ataxia_randomCurableCount() >= 3).toBeTrue()
end

local ok, err = pcall(function()

describe("(a) dying fast, then a heal: no pull hit within the memory; the escape goes first", function()
  it("the watchdog's DYING FAST stamps the memory on the prompt, bound or not", function()
    -- bound, as at 10:08:19.8: no move can start, so the memory is all that is left of the intent
    world(5, 66)
    ataxia.afflictions = { webbed = true }
    extremeNow = true
    S.onVitals()
    expect(S._dyingFastAt).toBe(clock)
    local recent, ago = S.dyingFastRecent()
    expect(recent).toBeTrue()
    expect(ago).toBe(0)
    -- free: the escape starts on that prompt, and an escape that started answers the memory
    world(5, 66)
    extremeNow = true
    S.onVitals()
    expect(S._dyingFastAt).toBe(clock)
    expect(ataxiaTemp.escapeMode).toBeTrue()
    expect((S.dyingFastRecent())).toBeFalse()
  end)

  it("93% after a heal, 1 s later: no pull starts, and the reason is said", function()
    world(5, 93)
    S._dyingFastAt = clock - 1
    expect(S.onTick()).toBeFalse()
    expect(ataxiaTemp.swarmPullDir).toBeNil()
    expect(S.state).toBe("idle")
    expect(echoHas("DYING FAST 1.0s ago")).toBeTrue()
    expect(echoHas("no pull hit")).toBeTrue()
  end)

  it("...and past the memory (8 s, the default) the pull starts as before", function()
    world(5, 93)
    S._dyingFastAt = clock - 8
    S.onTick()
    expect(ataxiaTemp.swarmPullDir ~= nil).toBeTrue()
    expect(S.state).toBe("pulling")
  end)

  it("the memory is a setting: dyingFastMemory 3 lets the pull go at 3 s", function()
    world(5, 93)
    cfg.swarm.dyingFastMemory = 3
    S._dyingFastAt = clock - 2.5
    expect(S.onTick()).toBeFalse()
    expect(ataxiaTemp.swarmPullDir).toBeNil()
    clock = clock + 0.5
    S.onTick()
    expect(ataxiaTemp.swarmPullDir ~= nil).toBeTrue()
  end)

  it("the escape goes first: the prompt at 93% within the memory still leaves the room", function()
    world(5, 93)
    S._dyingFastAt = clock - 1
    S.onVitals()
    expect(ataxiaTemp.escapeMode).toBeTrue()
    expect(moved("leap s")).toBeTrue()
    expect(echoHas("one heal does not end it")).toBeTrue()
    -- an escape that started answers the memory
    expect((S.dyingFastRecent())).toBeFalse()
  end)

  it("the basher's round within the memory disengages instead of attacking", function()
    world(5, 93)
    S._dyingFastAt = clock - 1
    round()
    expect(sentHas("stormhammer")).toBeFalse()
    expect(sentHas("staff cast")).toBeFalse()
    expect(ataxiaTemp.escapeMode).toBeTrue()
    expect(moved("leap s")).toBeTrue()
  end)
end)

describe("(b) the Magi's pull hit: stormhammer at 3+ denizens, else the staffcast (user, 2026-12-01)", function()
  local function pulling(n)
    world(n or 5, 90)
    validTargets = 5 -- the tower stormhammer's own test passes: 3+ valid targets here
    S.onTick()
    expect(S.state).toBe("pulling")
    expect(ataxiaTemp.swarmPullDir ~= nil).toBeTrue()
  end

  it("5 denizens: the pull's round is `cast stormhammer at` 3 of them, with the step out riding it", function()
    pulling()
    local cmd = round()
    expect(has(cmd, "cast stormhammer at 101 and 102 and 103")).toBeTrue()
    expect(has(cmd, "staff cast")).toBeFalse()
    expect(has(cmd, "lvmove")).toBeTrue()
  end)

  it("3 denizens (the gnoll pull of 2026-11-30): stormhammer", function()
    pulling(3)
    local hit, kind = ataxiaBasher_magiPullHit()
    expect(kind).toBe("stormhammer")
    expect(has(hit, "cast stormhammer at")).toBeTrue()
  end)

  it("with Aspect of Kkractle the surge is the hit at 2+, when the beast is near (v4.7.579)", function()
    pulling(3)
    magiKkractle = true
    local _, kind = ataxiaBasher_magiPullHit()
    expect(kind).toBe("elemental surge")
    ataxiaTemp.surgeTry = { away = true }
    _, kind = ataxiaBasher_magiPullHit()
    expect(kind).toBe("stormhammer")
    ataxiaTemp.surgeTry = { restUntil = clock + 5 }
    _, kind = ataxiaBasher_magiPullHit()
    expect(kind).toBe("stormhammer")
    ataxiaTemp.surgeTry = nil
    local cmd = round()
    expect(has(cmd, "elemental surge")).toBeTrue()
    expect(has(cmd, "lvmove")).toBeTrue()
    pulling(3)
    for id in pairs(ataxia.denizensHere) do if tostring(id) ~= "101" then ataxia.denizensHere[id] = nil end end
    _, kind = ataxiaBasher_magiPullHit()
    expect(kind).toBe("staffcast")
    magiKkractle = false
  end)

  it("2 denizens here when the hit goes: the staffcast", function()
    pulling()
    ataxia.denizensHere["104"], ataxia.denizensHere["105"], ataxia.denizensHere["103"] = nil, nil, nil
    local hit, kind = ataxiaBasher_magiPullHit()
    expect(kind).toBe("staffcast")
    expect(has(hit, "staff cast horripilation at 101")).toBeTrue()
  end)

  it("mana under 1200 above the manause floor: the staffcast", function()
    pulling()
    ataxia.vitals.mp = 3000
    local hit, kind = ataxiaBasher_magiPullHit()
    expect(kind).toBe("staffcast")
    expect(has(hit, "stormhammer")).toBeFalse()
  end)

  it("dying fast: no pull hit at all (case a); after the escape and the heal the pull is stormhammer", function()
    world(5, 90)
    validTargets = 5
    S._dyingFastAt = clock - 1
    S.onTick()
    expect(S.state ~= "pulling").toBeTrue()
    expect(ataxiaBasher_magiPullHit()).toBeNil()
    S._leftAt = clock -- the escape started: the memory is answered
    clock = clock + 9
    S.state = "idle"
    S.onTick()
    expect(S.state).toBe("pulling")
    local hit, kind = ataxiaBasher_magiPullHit()
    expect(kind).toBe("stormhammer")
  end)

  it("the target not here, 2 denizens: the staffcast at the first denizen here", function()
    pulling()
    ataxia.denizensHere["104"], ataxia.denizensHere["105"], ataxia.denizensHere["103"] = nil, nil, nil
    target = 999
    local hit = ataxiaBasher_magiPullHit()
    expect(has(hit, "staff cast horripilation at 10")).toBeTrue()
    expect(has(hit, "999")).toBeFalse()
  end)

  it("the pull's hit outranks the Hot Springs bloodboil and the class cure", function()
    pulling()
    magiHotSprings = true
    setHp(50)
    threeAffs()
    local cmd = round()
    expect(has(cmd, "cast stormhammer at")).toBeTrue()
    expect(sentHas("bloodboil")).toBeFalse()
  end)

  -- THE DECISION LOG NAMES WHY (2026-12-04). The decision files of 2026-12-03 said "pull hit: not
  -- taken (no reason recorded)" in 4,634 Magi rows. A recorder stands in for ataxiaWhy (034 is loaded
  -- only in (f)): every round the pull hit is not taken records the first failing condition.
  it("not taken: the Magi round records why, in each case of S.pullHitPending; taken: no skip", function()
    local skips, picks = {}, {}
    local noop = function() end
    ataxiaWhy = setmetatable({
      live = function() return true end,
      skip = function(name, why, ...)
        local okF, s = pcall(string.format, tostring(why), ...)
        skips[name] = okF and s or tostring(why)
      end,
      pick = function(name) picks[#picks + 1] = name end,
    }, { __index = function() return noop end })
    local okT, errT = pcall(function()
      world(5, 90)
      validTargets = 5
      ataxiaBasher_magiBashing()
      expect(skips["pull hit"]).toBe("no swarm pull armed (swarm idle, not in a Mnemosyne run)")
      M.run.active = true
      skips = {}
      ataxiaBasher_magiBashing()
      expect(skips["pull hit"]).toBe("no swarm pull armed (swarm idle)")
      pulling()
      ataxiaTemp.swarmPullDir = nil
      skips = {}
      ataxiaBasher_magiBashing()
      expect(skips["pull hit"]).toBe("the swarm pull's one hit is spent: its step out rode an earlier round")
      pulling()
      MAP.current = 100
      skips = {}
      ataxiaBasher_magiBashing()
      expect(skips["pull hit"]).toBe("not in the swarm room (the pull began in 200, we are in 100)")
      pulling()
      S.state = "funnel"
      expect(ataxiaBasher_magiPullHitWhyNot()).toBe("a pull step is armed but the swarm is funnel, not pulling")
      pulling()
      ataxia.denizensHere = {}
      target = nil
      expect(ataxiaBasher_magiPullHit()).toBeNil()
      expect(ataxiaBasher_magiPullHitWhyNot()).toBe("the pull is due, but no denizen and no target is here for the staffcast")
      pulling()
      skips, picks = {}, {}
      ataxiaBasher_magiBashing()
      expect(picks[#picks]).toBe("pull hit")
      expect(skips["pull hit"]).toBeNil()
    end)
    ataxiaWhy = nil
    M.run.active = nil
    target = 101
    if not okT then error(errT, 0) end
  end)

  it("no pull pending: no pull hit, and the ladder is as before (the tower stormhammer)", function()
    world(5, 90)
    validTargets = 5
    expect(ataxiaBasher_magiPullHit()).toBeNil()
    local cmd = round()
    expect(has(cmd, "stormhammer")).toBeTrue()
  end)
end)

describe("(c) dying fast: Roll Hide first, the mountjump the fallback", function()
  it("Roll Hide ready: the tumble, under the DYING FAST head, no mountjump", function()
    world(5, 66)
    mountedNow = true
    mnemRollHide = true
    extremeNow = true
    S.onVitals()
    expect(moved("tumble s")).toBeTrue()
    expect(moved("mountjump")).toBeFalse()
    expect(S.state).toBe("recovering")
    expect(echoHas("DYING FAST (66% hp)")).toBeTrue()
    expect(echoHas("Roll Hide tumble")).toBeTrue()
  end)

  it("no Roll Hide: the mountjump, as before", function()
    world(5, 66)
    mountedNow = true
    extremeNow = true
    S.onVitals()
    expect(moved("mountjump s")).toBeTrue()
    expect(moved("tumble")).toBeFalse()
    expect(ataxiaTemp.escapeMode).toBeTrue()
  end)

  it("the shed spends the one retreat on its landing, like the mountjump", function()
    world(5, 66)
    mnemRollHide = true
    extremeNow = true
    S.onVitals()
    expect(S._retreat ~= nil).toBeTrue()
    expect(S._retreat.from).toBe(200)
  end)

  it("an escape already under way keeps it: the shed replaces no move of ours", function()
    world(5, 66)
    mnemRollHide = true
    S.state = "pulling"
    S._escapeStartedAt = clock - 1
    extremeNow = true
    local n = #sent
    S.onVitals()
    for i = n + 1, #sent do expect(has(sent[i], "cq all")).toBeFalse() end
    expect(moved("tumble")).toBeFalse()
  end)
end)

describe("(d) while an escape waits: no bloodboil from any sender", function()
  -- Each way an escape can be waiting, as the death had them (escape mode, a tumble in flight, a
  -- retreat queued, the last stand's shield queued, and DYING FAST within the memory).
  local cases = {
    { "escape mode", "escape", function() ataxiaTemp.escapeMode = true; ataxiaTemp.escapeRoom = 200 end },
    { "a tumble in flight", "tumble", function() ataxiaTemp.tumbleDir = "s"; ataxiaTemp.tumbleAt = clock end },
    { "a retreat queued", "retreat", function() S._retreat = { from = 200, at = clock - 1 } end },
    { "a last-stand shield queued", "stand", function() ataxiaTemp.lastStandAt = clock - 1; ataxiaTemp.lastStandSentAt = clock - 1 end },
    { "DYING FAST 2 s ago", "dying", function() S._dyingFastAt = clock - 2 end },
  }
  local function due()
    world(5, 50)
    magiHotSprings = true -- under 60%: the heal is due
    threeAffs()           -- and so is the class cure
  end

  it("control: with nothing waiting, each sender does cast bloodboil (the tests are not vacuous)", function()
    due()
    expect((ataxiaBasher_magiHotSpringsCast("test"))).toBeTrue()
    expect(sentHas("cast bloodboil")).toBeTrue()
    due()
    S.state = "recovering"; ataxiaTemp.swarmHold = true; MAP.current = 100; mobs(0)
    ataxia_loadCureHeartbeat()
    expect(sentHas("cast bloodboil")).toBeTrue()
    due()
    round()
    expect(sentHas("bloodboil")).toBeTrue()
  end)

  -- The Magi kite (review 2026-12-04): in its cast phase the round is its one cast, and while its move is
  -- queued the move waits for the same equilibrium. The heartbeat's raw bloodboil took it first.
  it("the Magi kite's cast phase and its queued move: no heartbeat bloodboil, and the hold is said", function()
    due()
    S.state = "recovering"; ataxiaTemp.swarmHold = true
    ataxiaTemp.magiKite = { phase = "cast", fight = MAP.current, at = clock, phaseAt = clock, cycles = 0,
                            follows = 0, misses = 0 }
    ataxia_loadCureHeartbeat()
    expect(sentHas("bloodboil")).toBeFalse()
    expect(rowHas("cure", "the Magi kite's one cast goes first in the fight room")).toBeTrue()
    ataxiaTemp.magiKite.phase = "back"; ataxiaTemp.magiKiteHold = clock
    ataxia_loadCureHeartbeat()
    expect(sentHas("bloodboil")).toBeFalse()
    expect(rowHas("cure", "the Magi kite's move waits for the equilibrium")).toBeTrue()
    ataxiaTemp.magiKite, ataxiaTemp.magiKiteHold = nil, nil
  end)

  -- Fix review 2026-12-04: the waits next door (away) and in the air are not moves. magiKiteHold stands
  -- there too, but the heal-up needs us cured, so the class cure must go.
  it("the Magi kite's waits next door and in the air: the heartbeat's class cure goes", function()
    for _, phase in ipairs({ "away", "air" }) do
      due()
      S.state = "recovering"; ataxiaTemp.swarmHold = true
      ataxiaTemp.magiKite = { phase = phase, fight = MAP.current, at = clock, phaseAt = clock, cycles = 1,
                              follows = 0, misses = 0 }
      ataxiaTemp.magiKiteHold = clock
      ataxia_loadCureHeartbeat()
      expect(sentHas("cast bloodboil")).toBeTrue()
      ataxiaTemp.magiKite, ataxiaTemp.magiKiteHold = nil, nil
    end
  end)

  for _, c in ipairs(cases) do
    local name, kind, arm = c[1], c[2], c[3]
    it(name .. ": the predicate owns the equilibrium (" .. kind .. ")", function()
      due()
      arm()
      local owns, why, k = ataxia_escapeOwnsEq()
      expect(owns).toBeTrue()
      expect(k).toBe(kind)
      expect(type(why)).toBe("string")
    end)

    it(name .. ": the Hot Springs cast refuses and says why", function()
      due()
      arm()
      local cast, why = ataxiaBasher_magiHotSpringsCast("test")
      expect(cast).toBeFalse()
      expect(has(why, "the escape owns the equilibrium")).toBeTrue()
      expect(sentHas("bloodboil")).toBeFalse()
    end)

    it(name .. ": the class-cure heartbeat sends nothing and records the hold", function()
      due()
      S.state = "recovering"; ataxiaTemp.swarmHold = true
      arm()
      ataxia_loadCureHeartbeat()
      expect(sentHas("bloodboil")).toBeFalse()
      -- escape mode and the tumble were already held by the old gate (loadCureWouldDelay), silently
      if kind ~= "escape" and kind ~= "tumble" and kind ~= "retreat" then
        expect(rowHas("cure", "the escape owns the equilibrium")).toBeTrue()
      end
    end)

    it(name .. ": the ladder sends no bloodboil", function()
      due()
      arm()
      round()
      expect(sentHas("bloodboil")).toBeFalse()
    end)
  end

  it("THE DEATH'S PASS: landed and recovering, dying fast 7.5 s before, eq up -> no heartbeat bloodboil", function()
    due()
    S._dyingFastAt = clock - 7.5
    S.state = "recovering"; ataxiaTemp.swarmHold = true; MAP.current = 100; mobs(0)
    ataxia_loadCureHeartbeat()
    expect(sentHas("bloodboil")).toBeFalse()
    expect(rowHas("cure", "DYING FAST 7.5s ago")).toBeTrue()
    clock = clock + 0.5 -- the memory is over: the cure goes, and names its sender
    ataxia_loadCureHeartbeat()
    expect(sentHas("cast bloodboil")).toBeTrue()
    expect(rowHas("cure", "sent cast bloodboil")).toBeTrue()
    for _, t in ipairs(timers) do if t.d == 0 then t.fn() end end
    expect(echoHas("(the prompt heartbeat, 3 afflictions)")).toBeTrue()
  end)

  it("the arrival DIAGNOSE waits too, and says why", function()
    due()
    S._dyingFastAt = clock - 2
    expect(S._diagnose()).toBeFalse()
    expect(sentHas("diagnose")).toBeFalse()
    expect(echoHas("no DIAGNOSE yet")).toBeTrue()
  end)

  it("the pre-lock cure and the free-value cure wait; a complete lock breaks anyway", function()
    due()
    ataxiaTemp.class = "Runewarden"
    ataxia.afflictions = { asthma = true, slickness = true }
    S._dyingFastAt = clock - 2
    ataxia_tryActiveCure()
    expect(#sent).toBe(0)
    expect(rowHas("lockbreak", "the escape owns the equilibrium")).toBeTrue()
    -- the true lock: anorexia blocks the eaten paralysis cure, so no escape can leave without it
    ataxia.afflictions = { asthma = true, slickness = true, anorexia = true }
    expect(ataxia_needLockBreak()).toBeTrue()
    expect((ataxia_activeCureHeldForEscape())).toBeFalse()
  end)
end)

describe("(e) one owner at the panic", function()
  it("panic HP with Roll Hide ready: the round tumbles, and no shield is sent", function()
    world(5, 30)
    mnemRollHide = true
    round()
    expect(moved("tumble s")).toBeTrue()
    expect(sentHas("touch shield")).toBeFalse()
    expect(ataxiaTemp.lastStandAt).toBeNil()
    expect(S.state).toBe("recovering")
  end)

  it("panic HP, the retreat spent, no Roll Hide: the shield; the panic then does not replace it", function()
    world(5, 30)
    S.retreatSpentAt = clock - 20 -- we left one room already: no way out
    round()
    expect(sentHas("touch shield")).toBeTrue()
    expect(ataxiaTemp.lastStandAt ~= nil).toBeTrue()
    -- The death's 28.75: the shed is ready and recklessness just hid our health (the exemption).
    mnemRollHide = true
    ataxiaTemp.recklessCuredAt = clock - 1
    sent = {}
    expect(S._maybePanic(30)).toBeFalse()
    expect(sentHas("cq all")).toBeFalse()
    expect(moved("tumble")).toBeFalse()
    local dir, why = S.panicTumbleReady(30)
    expect(dir).toBeNil()
    expect(has(why, "a last stand holds")).toBeTrue()
    -- ...and the swarm's tick, its other caller, sends nothing either
    sent = {}
    S.onTick()
    expect(sentHas("cq all")).toBeFalse()
    expect(moved()).toBeFalse()
    expect(S._routeWhyNot()).toBe("a last stand's shield is queued and not up: the shield owns this moment")
    -- once the shield is up nothing is left to delete: the stand no longer owns the move
    ataxia.defences.shield = true
    expect(S._standOwnsMove()).toBeNil()
  end)

  it("the stand's own resend is not held by the predicate (its kind is the stand)", function()
    world(5, 30)
    S.retreatSpentAt = clock - 20
    round()
    expect(sentHas("touch shield")).toBeTrue()
    clock = clock + 4 -- past the resend window, the shield not up
    round()
    expect(sentHas("touch shield")).toBeTrue()
  end)
end)

-- (g) THE TSOL'DASI DEATH (2026-11-30 11:12, kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt): the
-- last stand queued `touch shield` at 13%, and trigger 348's `cq all;diagnose` came twice behind it.
describe("(g) trigger 348 (already concentrating) while a last stand's shield is queued", function()
  local TL = dofile("src_new/tests/trigger_lib.lua")
  local FILE = "src_new/triggers/levi_ataxia/for_levi/leviticus/348_Diagnose_-_Concentrate.lua"
  local LINE = "You are already concentrating on regaining equilibrium."
  local deleted = 0
  local function fire348()
    local fh = assert(io.open(FILE, "r"))
    local src = fh:read("*a"); fh:close()
    local fn = assert(loadstring(assert(src:match("%]%]%-%-\r?\n(.*)$"))))
    expect(TL.anyMatches(TL.patterns(FILE), LINE)).toBeTrue()
    local oldDel = deleteFull
    deleteFull = function() deleted = deleted + 1 end
    line = LINE
    local okF, errF = pcall(fn)
    line, deleteFull = nil, oldDel
    if not okF then error(errF, 0) end
  end

  it("the death: a last stand queued, the shield not up -> no cq all, no DIAGNOSE, a hold row", function()
    world(1, 13)
    ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt = clock - 0.3, clock - 0.3
    fire348()
    expect(deleted).toBe(1)
    expect(sentHas("cq all")).toBeFalse()
    expect(sentHas("diagnose")).toBeFalse()
    expect(rowHas("concentrate", "a last-stand shield waits for the equilibrium")).toBeTrue()
    for _, t in ipairs(timers) do if t.d == 0 then t.fn() end end
    expect(echoHas("[CONCENTRATE]")).toBeTrue()
  end)

  it("an escape, a tumble, a pull chain queued: held too", function()
    world(1, 50); ataxiaTemp.escapeMode = true; ataxiaTemp.escapeRoom = 200
    fire348(); expect(#sent).toBe(0)
    world(1, 50); ataxiaTemp.tumbleDir = "s"; ataxiaTemp.tumbleAt = clock
    fire348(); expect(#sent).toBe(0)
    world(1, 50); ataxiaTemp.swarmHold = true
    fire348(); expect(#sent).toBe(0)
    expect(rowHas("concentrate", "a pull chain is queued")).toBeTrue()
  end)

  -- 2026-12-07 (review): the equilibrium watch's own CONCENTRATE that meets SSC's is not SSC's wrong belief.
  it("the equilibrium watch sent that CONCENTRATE 0.5 s ago: no cq all, no DIAGNOSE, a hold row", function()
    if not ataxia_eqWatchSentRecently then dofile(SCR .. "014_Balance_Timers.lua") end
    world(1, 80)
    ataxiaTemp.eqWatch = { downAt = clock - 12, tries = 1, sentAt = clock - 0.5 }
    fire348()
    expect(sentHas("cq all")).toBeFalse()
    expect(sentHas("diagnose")).toBeFalse()
    expect(rowHas("concentrate", "the equilibrium watch sent that CONCENTRATE")).toBeTrue()
    world(1, 80)
    ataxiaTemp.eqWatch = { downAt = clock - 30, tries = 1, sentAt = clock - 10 } -- long ago: as before
    fire348()
    expect(sentHas("cq all")).toBeTrue()
  end)

  it("nothing waiting, or the shield already up: cq all and DIAGNOSE as before, and a row says so", function()
    world(1, 80)
    fire348()
    expect(sentHas("cq all")).toBeTrue()
    expect(sentHas("diagnose")).toBeTrue()
    expect(rowHas("concentrate", "sent")).toBeTrue()
    world(1, 80)
    ataxiaTemp.lastStandAt = clock - 5; ataxia.defences.shield = true
    fire348()
    expect(sentHas("diagnose")).toBeTrue()
  end)

  it("the basher off: nothing (as before)", function()
    world(1, 80)
    ataxiaBasher.enabled = false
    fire348()
    expect(#sent).toBe(0)
  end)
end)

end)

-- (f) THE DECISION LOG, in its own world: the real 034 with io mocked (nothing reaches the disk).
local ok2, err2 = pcall(function()
  local files = {}
  io = setmetatable({
    open = function(path)
      files[path] = files[path] or ""
      return { write = function(_, d) files[path] = files[path] .. d end, close = function() end }
    end,
  }, { __index = realIo })
  getMudletHomeDir = function() return "/home/levi" end
  registerAnonymousEventHandler = function() return 1 end
  killAnonymousEventHandler = function() end
  echo = function() end
  ataxiaVersion = "test"
  lfs = nil
  ataxia_saveSettings = function() end
  ataxiagui = nil
  timers = {}
  clock = 1764496800.25
  ataxia.settings = { separator = ";" }
  ataxiaTemp = {}
  load(SCR .. "misc_scripts/034_Decision_Log.lua")
  local W = ataxiaWhy
  local function flush()
    for _, t in ipairs(timers) do if t.fn and not t.done then t.done = true; t.fn() end end
  end
  local function dRows()
    local n = 0
    for _, text in pairs(files) do
      for line in text:gmatch("[^\n]+") do
        if line:match("^%d%d:%d%d:%d%d%.%d%d%d D ") then n = n + 1 end
      end
    end
    return n
  end

  describe("(f) the decision log: a repeat is recent", function()
    it("the same cure record 67 minutes later is a new D row (it folded into #377 in the death)", function()
      W.FILE_CAP, W.DAY_CAP = 5 * 1024 * 1024, 20 * 1024 * 1024
      ataxia_decision("cure", "cast bloodboil", "3 afflictions a random cure can take (3 or more)")
      flush()
      expect(dRows()).toBe(1)
      clock = clock + 67 * 60
      ataxia_decision("cure", "cast bloodboil", "4 afflictions a random cure can take (3 or more)")
      flush()
      expect(dRows()).toBe(2)
    end)

    it("within repeatGap it is still one record (the de-dup is kept)", function()
      local w = W.state()
      local before = w.records
      ataxia_decision("cure", "hold", "x 1")
      clock = clock + 5
      ataxia_decision("cure", "hold", "x 2")
      expect(w.records).toBe(before + 1)
    end)

    it("repeatGap is a setting", function()
      local w = W.state()
      ataxia.settings.why = { repeatGap = 2 }
      local before = w.records
      ataxia_decision("kite", "start", "a")
      clock = clock + 3
      ataxia_decision("kite", "start", "a")
      expect(w.records).toBe(before + 2)
      ataxia.settings.why = nil
    end)
  end)
end)

io = realIo
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
if not ok2 then error(err2) end
