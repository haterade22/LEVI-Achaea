-- test_wade_map_escape_2026_12_04.lua -- the ripple map's SAFE and NEW doors, the ESCAPE and HIT AND RUN
-- buttons, and the room rate of the hit and run (mnemosyne/005, 006, 009, 003; trigger 351).
--
-- The maintainer, 2026-12-04, wading: "a color for a new room we have not gone into yet and another
-- color for a room that we just left from (maybe write SAFE in the box) ... a button in there for when
-- I want the basher to pause and focus on getting out of the room (fly, tumble, leap, icewall leap) ...
-- it stops attacking and focuses on running to the safe room and healing up", and a hit and run button
-- ("Could be automatic too...").
--
-- Game lines, verbatim:
--   kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt (OURS, Leviticus, 12467 maximum health,
--     ripple 18): lines 11-14 (1337 + 1666 in one packet), 47-48 (1296, 1.5 s later), 51-52 (2410).
--   kb/raw/live/blind_empty_room_surge_2026-12-03.txt lines 21-22: the Blazing affix's inferno in a
--     room whose last denizen was dead ("The roaring inferno engulfs you ..." / "Health lost: 823").
--   kb/raw/live/vampire_death_2026-12-03.txt rows 23-25: the same inferno line with two denizens in the
--     room, our own echo, then "Health lost: 1360 (fire)." (read from the file, clock prefix cut).
--
-- REAL code: ataxia/003, basher/001, 002, 003, 018, genrunning/001, mnemosyne/009; trigger 351 for every
-- `Health lost:` line, its `matches` built by its own pattern (tests/trigger_lib.lua), with a scroll
-- buffer behind getLines so the trigger reads the attack line before it as in Mudlet; trigger 049 for
-- the inferno line; mnemosyne/003 for the commands, mnemosyne/005 and 006 for the map. One shared Lua
-- state: every global is restored at the end, and table.contains by hand.
--
-- The review of 2026-12-04 (the describe blocks at the end): the pressed ESCAPE's wait holds the attacks
-- only, never the danger level's shield (no escape mode); the order ends at a swarm reset and a death;
-- the funnel room with denizens is left; a Seclusion fling or the phial tree in flight is waited for; the
-- start's flag cannot outlive its call; the never-used-up exemptions go first; the DIAGNOSE wait holds an
-- ordinary attack only and ends when its DIAGNOSE is deleted; the Blazing inferno's tick, a hit right
-- after a move and hidden health do not feed the room rate; the saved `S.X` numbers are gone.
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local HEALTH = "src_new/triggers/levi_ataxia/for_levi/leviticus/351_Health_Lost_By_Type.lua"
local INFERNO_TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/049_Ablaze_Burn.lua"
local TL = dofile("src_new/tests/trigger_lib.lua")
local HEALTH_PATS = TL.patterns(HEALTH)
local INFERNO_PATS = TL.patterns(INFERNO_TRIG)

-- kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt
local JETS = "Jets of flame spiral out of an unbound firestorm elemental, engulfing you in a blaze of searing heat."
local TWIST = "With a sudden twist, an errant firestorm elemental envelops you in a swirl of suffocating heat."
-- kb/raw/live/blind_empty_room_surge_2026-12-03.txt:21 (no denizen left in the room)
local INFERNO = "The roaring inferno engulfs you as you fight to find a way out."
-- kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt:24 (names no denizen)
local WIND = "A scorching wind sweeps over you, bringing with it a roar of hungry flame."

local clock = 90000
getEpoch = function() return clock end

local echoes, sent, rows = {}, {}, {}
function ataxiaEcho(m) echoes[#echoes + 1] = tostring(m) end
cecho = function(m) echoes[#echoes + 1] = tostring(m) end
function get_Battlerage() end
-- A field of `table`, which the _G restore at the end does not see: kept here and put back at the end.
local realContains = table.contains
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
send = function(c) sent[#sent + 1] = tostring(c) end
local timers = 0
tempTimer = function() timers = timers + 1; return timers end
killTimer = function() end
ataxia_decision = function(sys, act, why) rows[#rows + 1] = { sys = sys, act = act, why = tostring(why) } end
ataxiaWhy = setmetatable({ on = function() return true end, live = function() return false end },
  { __index = function() return function() end end })
local saves = 0
ataxia_saveSettings = function() saves = saves + 1 end

-- The main window's scroll: the trigger reads the line before `Health lost:` (basher/001 attackLineBefore).
local buf = {}
getLineNumber = function() return #buf - 1 end
getLines = function(from, to)
  local out = {}
  for i = from + 1, to + 1 do if buf[i] then out[#out + 1] = buf[i] end end
  return out
end

local MAXHP = 12467 -- OURS, the firestorm file's prompt at full health
gmcp = { Room = { Info = { area = "", num = 200, details = { "indoors" } } },
         Char = { Status = { class = "Magi" }, Vitals = { hp = MAXHP, maxhp = MAXHP, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 }, defences = { current = "" } },
           vitals = { hpp = 100, hp = MAXHP, maxhp = MAXHP, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40 }
ataxiaTemp = {}
bashStats = {}
target = nil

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
  map = MAP, run = { ripple = 18 },
  explore = { on = true, fromRoom = 100, fromDir = "n", lavaRooms = {}, lavaEdges = {} },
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
  roomIsLava = function(k) return k ~= nil and ataxia.mnemosyne.explore.lavaRooms[k] == true end,
  edgeIsLava = function(num, dir)
    local nd = MAP.normDir(dir)
    local r = MAP.rooms[num]
    local dest = nd and r and r.exits and r.exits[nd]
    return type(dest) == "number" and ataxia.mnemosyne.explore.lavaRooms[dest] == true
  end,
}

local function load(path)
  local okL, errL = pcall(dofile, path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
load(SCR .. "ataxia/003_Queueing_Related.lua")
load(SCR .. "basher/001_Bashing_Functions.lua")
load(SCR .. "basher/002_Class_Bashing.lua")
load(SCR .. "basher/003_Bash_Stats_Functions.lua")
load(SCR .. "basher/016_Numb_Debt.lua") -- the live safeHpp reads ataxia_effHpp (016), which starts from the estimate
load(SCR .. "basher/018_Hidden_Health.lua")
load(SCR .. "genrunning/001_Bashing_API.lua")
load(SCR .. "genrunning/002_search_targets.lua") -- the Magi round asks its stormhammer target cache
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
local M = ataxia.mnemosyne
local S = M.swarm
function ataxiaBasher_assembleBattlerage() return "" end
ataxiaBasher_validTargets = function() return 0 end

local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function sentHas(part)
  for _, c in ipairs(sent) do if has(c, part) then return true end end
  return false
end
local function row(act, part)
  for _, r in ipairs(rows) do
    if r.sys == "swarm" and (act == nil or r.act == act) and (part == nil or has(r.why, part)) then return r end
  end
  return nil
end

local function setRaw(hp)
  ataxia.vitals.hp, ataxia.vitals.maxhp = hp, MAXHP
  ataxia.vitals.hpp = math.floor(hp * 100 / MAXHP)
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = hp, MAXHP
end
-- The attack line, then its `Health lost:` line through the real trigger 351, whose own pattern
-- (its YAML header, read by tests/trigger_lib.lua) builds `matches` as Mudlet does.
local function hit(attack, text)
  if attack then buf[#buf + 1] = attack end
  buf[#buf + 1] = text
  local m = TL.captures(HEALTH_PATS, text)
  assert(m, "trigger 351 does not match: " .. text)
  matches, line = m, text
  dofile(HEALTH)
end
-- A line that is no `Health lost:` line: into the scroll, and through trigger 049 when its pattern matches.
local function seen(text)
  buf[#buf + 1] = text
  local m = TL.captures(INFERNO_PATS, text)
  if m then matches, line = m, text; dofile(INFERNO_TRIG) end
end
-- Rows of a filed log, the clock prefix ("10:21:12.037 ") cut.
local function logRows(path, from, to)
  local out, n = {}, 0
  local fh = assert(io.open(path, "r"))
  for l in fh:lines() do
    n = n + 1
    if n >= from and n <= to then out[#out + 1] = (l:gsub("\r$", ""):gsub("^%d+:%d+:%d+%.%d+ ", "")) end
  end
  fh:close()
  return out
end
local function at(room)
  MAP.current = room
  gmcp.Room.Info.num = room
end

-- The fight room 200 with the two firestorm elementals, the cleared room 100 south of it (we came north).
local function world(opts)
  opts = opts or {}
  clock = clock + 1000
  S.onRipple()
  sent, echoes, rows, buf = {}, {}, {}, {}
  ataxiaTemp = { denizenState = {} }
  bashStats = {}
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  S._lastEmergencyAt, S._lastDisengageAt, S._lastPanicAt, S._dyingFastAt, S._leftAt = nil, nil, nil, nil, nil
  S.state = "idle"
  S._hitRun, S._escaping, S.retreatSpentAt, S._retreat = nil, nil, nil, nil
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end
  cfg.swarm = { enabled = true, threshold = 3 }
  if opts.rate then cfg.swarm.hitRunRate = opts.rate end
  if opts.off then cfg.swarm.hitRun = false end
  MAP.rooms = {
    [100] = { visited = opts.unexplored ~= true, exits = { north = 200 }, edges = { north = 200 } },
    [200] = { visited = true, exits = { south = 100 }, edges = { south = 100 } },
  }
  at(200)
  M.run.ripple = opts.ripple or 18
  M.explore.on, M.explore.moving, M.explore.settling = true, nil, nil
  M.explore.fromRoom, M.explore.fromDir = 100, "n"
  M.explore.lavaRooms = {}
  gmcp.Room.Info.area = ""
  gmcp.Room.Info.details = { "indoors" }
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40,
                   targetList = {} }
  ataxiaBasher_stormhammerDirty, stormhammerTargets = false, {} -- genrunning/002: a clean target cache, no GUI refresh
  ataxia.afflictions, ataxia.defences = {}, {}
  mnemRollHide, mnemTerrorSkies, mnemDeluge, magiHotSprings, mnemMaklaksPromise = false, false, nil, nil, nil
  mnemBravado, mnemSeclusion = nil, nil
  S.pursuedAt, S.wallRaised, S.icyRooms, M.run.boss = nil, {}, {}, nil
  S.grounded, S.flying, S.flightConfirmed = nil, nil, nil
  ataxia.denizensHere = { ["9001"] = "an unbound firestorm elemental", ["9002"] = "an errant firestorm elemental" }
  target = 9001
  setRaw(opts.hp or MAXHP)
end

-- The file's first three hits: 1337 + 1666 in one packet (24% of 12467), 1296 1.5 s later (34%).
local function firestorm()
  hit(JETS, "Health lost: 1337 (fire).")
  hit(TWIST, "Health lost: 1666 (asphyxiation).")
  clock = clock + 1.5
  hit(JETS, "Health lost: 1296 (fire).")
end

local ok, err = pcall(function()

describe("the room rate: the denizens' damage in this room over 6 s", function()
  it("replays the firestorm elementals at wade 18: 24%, then 34% of 12467 in 6 s -- hit and run", function()
    world()
    hit(JETS, "Health lost: 1337 (fire).")
    hit(TWIST, "Health lost: 1666 (asphyxiation).")
    expect(ataxiaTemp.mnemRateRooms).toBeNil()            -- 3003 = 24%: below the bar
    clock = clock + 1.5
    hit(JETS, "Health lost: 1296 (fire).")
    expect(ataxiaTemp.mnemRateRooms[200].pct).toBe(34)    -- 4299 * 100 / 12467 = 34.48
    clock = clock + 6                                      -- past the 5 s DYING FAST window
    S.onVitals()
    expect(S.state).toBe("pulling")
    expect(S._hitRun.why).toBe("this room took 34% of our health in 6 s")
    expect(row("hit and run", "HIT AND RUN -- this room took 34% of our health in 6 s (wade 18, 100%): hit once and step out") ~= nil).toBe(true)
  end)

  it("the bar is a setting: at 35 the same three hits change nothing", function()
    world({ rate = 35 })
    firestorm()
    clock = clock + 6
    S.onVitals()
    expect(ataxiaTemp.mnemRateRooms).toBeNil()
    expect(S.state).toBe("idle")
  end)

  it("0, or hit and run off, turns the rule off", function()
    world({ rate = 0 })
    firestorm()
    expect(ataxiaTemp.mnemRateRooms).toBeNil()
    world({ off = true })
    firestorm()
    expect(ataxiaTemp.mnemRateRooms).toBeNil()
    expect(select(2, S._roomRateHard(200))).toBe("the room-rate rule is off (mnem swarm hitrun rate <pct>)")
  end)

  it("hits more than 6 s apart do not add up", function()
    world()
    hit(JETS, "Health lost: 1337 (fire).")
    hit(TWIST, "Health lost: 1666 (asphyxiation).")
    clock = clock + 6.5
    hit(JETS, "Health lost: 1296 (fire).")
    expect(ataxiaTemp.mnemRateRooms).toBeNil()
    local sum = 0
    for _, h in ipairs(ataxiaTemp.mnemRoomHits) do sum = sum + h.amount end
    expect(sum).toBe(4299)                                 -- kept for 12 s, counted for 6
  end)

  it("the Blazing inferno in an empty room (blind_empty_room_surge rows 21-22, through 049 and 351): not counted", function()
    world()
    ataxia.denizensHere = {}
    seen(INFERNO)
    hit(nil, "Health lost: 823 (fire).")
    expect(ataxiaTemp.mnemRoomHits).toBeNil()
    local n, why = S.noteRoomHit(823, "fire", INFERNO)      -- the same row asked again: no longer the first
    expect(n).toBeNil()
    expect(why).toBe("no denizen in the room")
  end)

  it("a line first seen in an empty room is a hazard from then on, never a denizen's hit", function()
    world()
    ataxia.denizensHere = {}
    hit(WIND, "Health lost: 1666 (asphyxiation).")          -- modelled on the firestorm file: the room emptied
    ataxia.denizensHere = { ["9001"] = "an unbound firestorm elemental" }
    local src, why = S._roomHitSource(WIND)
    expect(src).toBe("hazard")                              -- one denizen, and still not its hit
    expect(why).toBe("a line seen with no denizen in the room")
  end)

  -- 2026-12-04 review, item 9. The old test fed "Health lost: 1360 (fire)." after the inferno line itself,
  -- which the session had already learned as a hazard: it never met the real rows, where our own echo
  -- stands between the two and a NEW session has learned nothing.
  it("the Blazing inferno's tick, real rows 23-25 of the vampire death, one denizen, a new session: not counted", function()
    world()
    ataxia.denizensHere = { ["9001"] = "a nascent vampire" }
    local rows3 = logRows("kb/raw/live/vampire_death_2026-12-03.txt", 23, 25)
    expect(rows3[1]).toBe(INFERNO)
    expect(rows3[3]).toBe("Health lost: 1360 (fire).")
    seen(rows3[1])                                          -- trigger 049 -> basher/018 stamps the line
    expect(ataxiaTemp.infernoLineAt).toBe(clock)
    seen(rows3[2])                                          -- "(MNEM): The ground is BURNING -- ..."
    hit(nil, rows3[3])
    expect(ataxiaTemp.mnemRoomHits).toBeNil()
    -- A second fire row in the same half second is a denizen's (one inferno line, one number).
    hit(logRows("kb/raw/live/vampire_death_2026-12-03.txt", 12, 12)[1], "Health lost: 1360 (fire).") -- modelled: row 12's attack, row 25's number
    expect(#ataxiaTemp.mnemRoomHits).toBe(1)
  end)

  it("trigger 351 passes the type: a psychic hit right after the inferno line is the denizen's, the fire row the inferno's", function()
    world()
    ataxia.denizensHere = { ["9001"] = "a nascent vampire" }
    seen(INFERNO)
    hit(logRows("kb/raw/live/vampire_death_2026-12-03.txt", 12, 12)[1], "Health lost: 4225 (psychic).") -- modelled on rows 12-13, after the inferno line
    hit(nil, "Health lost: 1360 (fire).")                   -- row 25
    expect(#ataxiaTemp.mnemRoomHits).toBe(1)
    expect(ataxiaTemp.mnemRoomHits[1].amount).toBe(4225)
  end)

  it("a hit within 1 s of the room's gmcp.Room.Info teaches no hazard (the denizen list is not in yet)", function()
    world()
    ataxia.denizensHere = {}
    raiseEvent("gmcp.Room.Info")                            -- the real handler of 009 stamps the arrival
    hit(WIND, "Health lost: 1337 (fire).")
    expect(next(ataxiaTemp.mnemEnvLines.lines)).toBeNil()
    local _, why = S._roomHitSource(WIND)
    expect(why).toBe("no denizen listed 0.0 s after the room's gmcp.Room.Info: the list may not be in yet, so no hazard is learned")
    clock = clock + 1.5
    hit(WIND, "Health lost: 1337 (fire).")                  -- later, still empty: a hazard
    expect(next(ataxiaTemp.mnemEnvLines.lines) ~= nil).toBe(true)
  end)

  it("the hazard lines are per ripple: a new ripple forgets them", function()
    world()
    ataxia.denizensHere = {}
    hit(WIND, "Health lost: 1337 (fire).")
    ataxia.denizensHere = { ["9001"] = "an unbound firestorm elemental" }
    expect((S._roomHitSource(WIND))).toBe("hazard")
    M.run.ripple = 19
    expect((S._roomHitSource(WIND))).toBe("denizen")              -- the one denizen here
  end)

  it("health hidden (Bravado): the room rate says why it reads nothing; a reading from before still counts", function()
    world()
    mnemBravado = true                                      -- with ataxiaBasher.inMnemosyne (world)
    expect(ataxia_healthHidden()).toBe("Bravado")
    local hard, why = S._roomRateHard(200)
    expect(hard).toBe(false)
    expect(why).toBe("health is hidden: the game prints no Health lost lines")
    mnemBravado = nil
    firestorm()
    mnemBravado = true
    expect(select(2, S._roomRateHard(200))).toBe("this room took 34% of our health in 6 s")
    mnemBravado = nil
  end)

  it("two denizens and a line that names neither: not counted, and the reason says so", function()
    world()
    local src, why = S._roomHitSource("A scorching wind sweeps over you, bringing with it a roar of hungry flame.")
    expect(src).toBeNil()
    expect(why).toBe("2 denizens here and the line before the hit names none of them")
  end)

  it("leaves the hit and run's next door alone: the rate holds there for 30 s (S._hitRunStill)", function()
    world()
    firestorm()
    expect(S._hitRunStill(200)).toBe(true)
    expect(select(2, S._hitRunStill(200))).toBe("this room took 34% of our health in 6 s")
    clock = clock + 31
    expect(select(2, S._hitRunStill(200))).toBe("no attack of 4000 or more in 30 s: the hits are no longer hard")
  end)
end)

describe("HIT AND RUN pressed (S.hitRunToggle, mnem swarm hitrun now)", function()
  it("wade 18 and no hit yet: the press starts the cycle in this room", function()
    world()
    expect(S.hitRunToggle()).toBe(true)
    expect(S.state).toBe("pulling")
    expect(S._hitRun.why).toBe("the player pressed HIT AND RUN for this room")
    expect(row("hit and run", "the player pressed it: this room is fought hit and run") ~= nil).toBe(true)
  end)

  it("a second press ends it", function()
    world()
    S.hitRunToggle()
    expect(S.hitRunToggle()).toBe(false)
    expect(ataxiaTemp.mnemHitRunForce).toBeNil()
    expect(row("hold", "HIT AND RUN (the player's) OFF") ~= nil).toBe(true)
  end)

  it("leaving the room ends it; the cycle's own step out does not", function()
    world()
    ataxiaTemp.mnemHitRunForce = { room = 200, ripple = 18, at = clock }
    S.state = "pulling"; S.swarmRoom = 200
    at(100)
    S._hitRunForceCheck()
    expect(ataxiaTemp.mnemHitRunForce ~= nil).toBe(true)  -- the step out of the cycle
    S.state, S.swarmRoom = "idle", nil
    S._hitRunForceCheck()
    expect(ataxiaTemp.mnemHitRunForce).toBeNil()
    expect(row("hold", "HIT AND RUN (the player's) ends: we left that room.") ~= nil).toBe(true)
  end)

  it("a new ripple ends it", function()
    world()
    ataxiaTemp.mnemHitRunForce = { room = 200, ripple = 18, at = clock }
    M.run.ripple = 19
    expect(S.hitRunForced(200)).toBeNil()
    S._hitRunForceCheck()
    expect(row("hold", "a new ripple") ~= nil).toBe(true)
  end)

  it("no denizen: refused, and said", function()
    world()
    ataxia.denizensHere = {}
    expect(S.hitRunToggle()).toBe(false)
    expect(row("hold", "HIT AND RUN not started: no denizen here: nothing to hit and run.") ~= nil).toBe(true)
  end)
end)

describe("the SAFE room (S.safeRoom): where the escape runs", function()
  it("idle in the fight: the cleared room we came from", function()
    world()
    local s = S.safeRoom()
    expect(s.room).toBe(100)
    expect(s.dir).toBe("s")
    expect(s.why).toBe("the cleared room we came from")
  end)

  it("a pull under way: the room it steps back into", function()
    world()
    S.state, S.swarmRoom, S.funnelRoom, S.backShort = "pulling", 200, 100, "s"
    local s = S.safeRoom()
    expect(s.room).toBe(100)
    expect(s.why).toBe("the room the running pull steps back into")
    S.state = "idle"
  end)

  it("a room we never entered, or lava, is not SAFE", function()
    world({ unexplored = true })
    local s, why = S.safeRoom()
    expect(s).toBeNil()
    expect(why).toBe("no cleared room next to this one")
    world()
    M.explore.lavaRooms[100] = true
    expect(S.safeRoom()).toBeNil()
  end)
end)

describe("ESCAPE (S.playerOut, mnem out)", function()
  it("the press: attacks stop, the ladder takes the SAFE door, and the order waits to heal and go back", function()
    world()
    expect(S.playerOut()).toBe(true)
    expect(ataxiaTemp.escapeMode).toBe(true)
    expect(sentHas("cq all")).toBe(true)
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
    expect(ataxiaTemp.mnemOut.stage).toBe("leaving")
    expect(ataxiaTemp.mnemOut.from).toBe(200)
    expect(row("player escape", "the player pressed ESCAPE: -> s; heal to 85% and cured, then back in.") ~= nil).toBe(true)
    at(100)
    S._outTick()
    expect(ataxiaTemp.mnemOut.stage).toBe("out")
  end)

  it("no way back recorded, a cleared room east: the press takes the SAFE door, not 'no route out'", function()
    world()
    MAP.rooms[300] = { visited = true, exits = { west = 200 }, edges = { west = 200 } }
    MAP.rooms[200].exits.east, MAP.rooms[200].edges.east = 300, 300
    M.explore.fromRoom, M.explore.fromDir = nil, nil
    expect(S._backDir()).toBeNil()                          -- the ladder alone has no door here
    local s = S.safeRoom()
    expect(s.room).toBe(300)
    expect(s.why).toBe("a cleared room next door (the panic's door)")
    expect(S.playerOut()).toBe(true)
    expect(sentHas("setalias lvmove stand/leap e")).toBe(true)
  end)

  it("the one-retreat rule does not limit a press, and the log says why", function()
    world()
    S.retreatSpentAt = clock - 20
    expect(S._spentRefuses()).toBe(true)                    -- an automatic retreat is refused here
    expect(S.playerOut()).toBe(true)
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
    expect(row("retreat anyway", "the player pressed ESCAPE; leaving although we already left one room") ~= nil).toBe(true)
  end)

  it("a second press cancels: the order ends, attacks resume where we stand", function()
    world()
    S.playerOut()
    expect(S.playerOut()).toBe(false)
    expect(ataxiaTemp.mnemOut).toBeNil()
    expect(S.state).toBe("idle")
    expect(ataxiaTemp.escapeMode).toBeNil()
    expect(row("hold", "ESCAPE cancelled (pressed again)") ~= nil).toBe(true)
  end)

  it("bound: attacks held (not escape mode), it leaves the moment it can", function()
    world()
    ataxia.afflictions.webbed = true
    expect(S.playerOut()).toBe(true)
    expect(ataxiaTemp.escapeMode).toBeNil()                  -- BOUND IS NOT AN ESCAPE (S._beginEscape)
    expect(S._leftAt).toBeNil()                              -- no escape started: the dying-fast memory stays
    expect(ataxia_playerOutWaits()).toBe("bound (webbed) (0 of 10 s)")
    expect(sentHas("lvmove")).toBe(false)
    expect(ataxiaTemp.mnemOut.waitWhy).toBe("bound (webbed)")
    clock = clock + 2
    ataxia.afflictions.webbed = nil
    S._outTick()
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
  end)

  it("bound for 10 s: the order ends and says so", function()
    world()
    ataxia.afflictions.webbed = true
    S.playerOut()
    clock = clock + 11
    S._outTick()
    expect(ataxiaTemp.mnemOut).toBeNil()
    expect(ataxiaTemp.escapeMode).toBeNil()
    expect(row("hold", "could not leave in 10 s (bound (webbed)) -- fighting here") ~= nil).toBe(true)
  end)

  it("healed next door (85% and cured): back in through the door into the room we left", function()
    world()
    S.playerOut()
    at(100)
    S._outTick()
    sent = {}
    expect(S._outGoBack()).toBe(true)
    expect(S.state).toBe("reenter")
    expect(sentHas("setalias lvmove stand/leap n")).toBe(true)
    expect(ataxiaTemp.mnemOut.stage).toBe("back")
    at(200)
    S._outTick()
    expect(ataxiaTemp.mnemOut).toBeNil()
    expect(row("hold", "back in the room we left (100%) -- fighting on") ~= nil).toBe(true)
  end)

  it("not healed: the order does not go back in, and says what it waits for", function()
    world()
    S.playerOut()
    at(100)
    S._outTick()
    setRaw(8000)                                             -- 64%
    expect(S._outGoBack()).toBe(false)
    expect(ataxiaTemp.mnemOut).toBeNil()
    expect(row("hold", "not going back in: 64% (going back in needs 85% and cured)") ~= nil).toBe(true)
  end)

  it("refusals are said: swarm tactics off; nowhere SAFE", function()
    world()
    cfg.swarm.enabled = false
    expect(S.playerOut()).toBe(false)
    expect(row("hold", "ESCAPE -- not leaving: swarm tactics are off.") ~= nil).toBe(true)
    world({ unexplored = true })
    expect(S.playerOut()).toBe(false)
    expect(ataxiaTemp.escapeMode).toBeNil()
    expect(row("hold", "no cleared room next to this one -- nowhere SAFE to run to") ~= nil).toBe(true)
  end)

  it("a room with no denizen: heal here, no move", function()
    world()
    ataxia.denizensHere = {}
    expect(S.playerOut()).toBe(true)
    expect(S.state).toBe("recovering")
    expect(sentHas("lvmove")).toBe(false)
    expect(row("player escape", "in a room with no denizen: healing here to 85% and cured.") ~= nil).toBe(true)
  end)
end)

describe("the commands (mnemosyne/003)", function()
  it("`mnem out`, `mnem swarm hitrun now` and `mnem swarm hitrun rate <pct>`", function()
    local realM = ataxia.mnemosyne
    local sc, pressed, outs = {}, 0, 0
    local said = {}
    ataxia.mnemosyne = {
      swarm = { _cfg = function() return sc end, hitRunToggle = function() pressed = pressed + 1 end,
                playerOut = function() outs = outs + 1 end, _hitRunRateBar = S._hitRunRateBar,
                HIT_RUN_RATE_WINDOW = 6 },
      echo = function(m) said[#said + 1] = tostring(m) end, _cfg = function() return {} end,
    }
    local okC, errC = pcall(function()
      dofile(SCR .. "mnemosyne/003_Commands.lua")
      saves = 0
      ataxia.mnemosyne.command("swarm hitrun rate 25")
      expect(sc.hitRunRate).toBe(25)
      expect(saves).toBe(1)
      ataxia.mnemosyne.command("swarm hitrun rate 101")
      expect(sc.hitRunRate).toBe(25)
      expect(has(said[#said - 1], "rate 0-100, 0 = off")).toBe(true)
      ataxia.mnemosyne.command("swarm hitrun now")
      expect(pressed).toBe(1)
      ataxia.mnemosyne.command("out")
      expect(outs).toBe(1)
    end)
    ataxia.mnemosyne = realM
    if not okC then error(errC, 0) end
  end)
end)

describe("the ripple map: SAFE and NEW doors, and the buttons (mnemosyne/005, 006)", function()
  local function fakeLabel()
    local l = {}
    function l:move() end
    function l:resize() end
    function l:hide() end
    function l:show() end
    function l:setStyleSheet(s) self.style = s end
    function l:echo(t) self.text = t end
    function l:setClickCallback(f) self.click = f end
    function l:setToolTip(t) self.tip = t end
    return l
  end

  -- The real map (005, 006) in place of the fixture's, for one test; put back after.
  local function realMap(body)
    local fake = M.map
    local savedGeyser, savedGui = Geyser, ataxiagui
    M.map = nil
    local okR, errR = pcall(function()
      dofile(SCR .. "mnemosyne/005_Ripple_Map.lua")
      dofile(SCR .. "mnemosyne/006_Ripple_Map_Window.lua")
      local RM = M.map
      RM.window, RM.cells = {}, {}
      RM.container = { resize = function() end }
      RM._cell = function(id)
        if not RM.cells[id] then RM.cells[id] = fakeLabel() end
        return RM.cells[id]
      end
      RM.reset()
      RM.onRoom(100, "room100", { north = 200 }, nil)
      RM.onRoom(200, "room200", { south = 100, north = 400, east = 500 }, "north")
      body(RM)
    end)
    M.map = fake
    Geyser, ataxiagui = savedGeyser, savedGui
    if not okR then error(errR, 0) end
  end
  local function find(RM, prefix)
    for _, l in pairs(RM.cells) do
      if l.tip and l.tip:sub(1, #prefix) == prefix then return l end
    end
  end

  it("the cleared room south is SAFE (S.safeRoom's), the two doors never walked are NEW, the current room as before", function()
    world()
    realMap(function(RM)
      RM.render()
      local safe = find(RM, "room100")
      expect(safe.text).toBe("SAFE")
      expect(has(safe.style, "#00e5ff")).toBe(true)
      expect(safe.tip).toBe("room100 -- SAFE: the escape runs here (s)")
      local north, east = find(RM, "NEW: a room we never entered (north)"), find(RM, "NEW: a room we never entered (east)")
      expect(north.text).toBe("NEW")
      expect(has(north.style, "#c080ff")).toBe(true)
      expect(east.text).toBe("NEW")
      local cur = find(RM, "room200")
      expect(cur.text).toBe("?")
      expect(has(cur.style, "#33ff33")).toBe(true)
    end)
  end)

  it("no SAFE room (lava south): no cell says SAFE", function()
    world()
    M.explore.lavaRooms[100] = true
    realMap(function(RM)
      RM.render()
      local south = find(RM, "room100")
      expect(south.text).toBe("~")                             -- the lava marker, not SAFE
      expect(has(south.style, "#00e5ff")).toBe(false)
    end)
  end)

  it("the buttons: ESCAPE and HIT AND RUN under the grid, in ataxiagui, lit while they run", function()
    world()
    realMap(function(RM)
      local made = {}
      Geyser = setmetatable({
        Container = { new = function(_, o) local c = { name = o.name }; made[#made + 1] = c; return c end },
        Label = { new = function(_, o) local l = fakeLabel(); l.name = o.name; made[#made + 1] = l; return l end },
      }, { __index = Geyser })
      ataxiagui = {}
      RM.buildButtons()
      local G = ataxiagui.rippleMap
      expect(G.escape.text).toBe("ESCAPE")
      expect(G.hitrun.text).toBe("HIT AND RUN")
      expect(ataxia.mnemosyne.map.escape).toBeNil()          -- no GUI object under the saved `ataxia`
      G.escape.click()
      expect(ataxiaTemp.mnemOut.stage).toBe("leaving")
      expect(G.escape.text).toBe("ESCAPE: LEAVING")
      expect(has(G.escape.style, "rgba(220,40,40,255)")).toBe(true)
      G.escape.click()                                       -- again: cancel
      expect(ataxiaTemp.mnemOut).toBeNil()
      expect(G.escape.text).toBe("ESCAPE")
      G.hitrun.click()
      expect(G.hitrun.text).toBe("HIT AND RUN: ON")
      G.hitrun.click()
      expect(G.hitrun.text).toBe("HIT AND RUN")
    end)
  end)
end)

-- ---------------------------------------------------------------------------------------------------
-- THE REVIEW OF 2026-12-04 (items 1-12 of the escape, DIAGNOSE and room-rate review)
-- ---------------------------------------------------------------------------------------------------
-- The decision log's holds of the real round, for the tests that need the reason.
local function withHolds(body)
  local holds = {}
  ataxiaWhy.hold = function(r, ...)
    local okF, s = pcall(string.format, r, ...)
    holds[#holds + 1] = okF and s or tostring(r)
  end
  local okB, errB = pcall(body, holds)
  ataxiaWhy.hold = nil
  if not okB then error(errB, 0) end
  return holds
end
local function heldFor(holds, part)
  for _, h in ipairs(holds) do if has(h, part) then return true end end
  return false
end

describe("review 2026-12-04: the pressed ESCAPE's wait holds the attacks only (items 1-5)", function()
  it("the fixture's round attacks when nothing waits (the control for the holds below)", function()
    world()
    sent = {}
    ataxiaBasher_attack()
    expect(sentHas("queue addclearfull freestand stand")).toBe(true)
  end)

  it("item 1: a wait on a live stand, its send 3.5 s old: the round sends `touch shield` again", function()
    world()
    setRaw(3700)                                            -- 29%: under the stand's 70% release
    ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt, ataxiaTemp.lastStandSends = clock - 3.5, clock - 3.5, 1
    expect(S.playerOut()).toBe(true)
    expect(ataxiaTemp.mnemOut.waitWhy).toBe("a last stand's shield is queued and not up: the shield owns this moment")
    expect(ataxiaTemp.escapeMode).toBeNil()
    sent = {}
    ataxiaBasher_attack()
    expect(sentHas("queue addclear freestand touch shield")).toBe(true)
  end)

  -- `bound` (tied up, kb/afflictions/afflictions.json) stops a move (S._bound) but is not one of the
  -- round's attack gates (basher/001 ATTACK_GATE_AFFS), so only the wait's own hold can stop the attack.
  it("item 1: the wait holds the ordinary attack, and says why", function()
    world()
    ataxia.afflictions.bound = true
    expect(S.playerOut()).toBe(true)
    sent = {}
    local holds = withHolds(function() ataxiaBasher_attack() end)
    expect(sentHas("queue addclearfull")).toBe(false)
    expect(heldFor(holds, "the player's ESCAPE waits to leave: bound (bound) (0 of 10 s)")).toBe(true)
    local owns, why, kind = ataxia_escapeOwnsEq()
    expect(kind).toBe("player")                              -- the optional spenders wait too
    expect(owns).toBe(true)
    expect(select(3, ataxia_escapeOwnsEq(true))).toBeNil()   -- not the round's own (activeOnly) question
  end)

  it("item 2: a swarm reset that is not the order's own ends it, and says why", function()
    world()
    ataxiaTemp.phialHold = true
    S.playerOut()
    expect(ataxiaTemp.mnemOut ~= nil).toBe(true)
    S.reset("boon screen")
    expect(ataxiaTemp.mnemOut).toBeNil()
    expect(row("hold", "ESCAPE order ends: the swarm reset (boon screen) -- the normal rules decide.") ~= nil).toBe(true)
  end)

  it("item 2: a death ends the order and the DIAGNOSE wait (genrunning/001 ataxiaBasher_onDeath)", function()
    world()
    ataxiaTemp.phialHold = true
    S.playerOut()
    ataxiaBasher_diagnoseSent("freestand")
    ataxiaBasher.enabled = false                            -- the early return: both clears sit above it
    ataxiaBasher_onDeath(true)
    expect(ataxiaTemp.mnemOut).toBeNil()
    expect(ataxiaTemp.diagWaitUntil).toBeNil()
    expect(row("hold", "ESCAPE order ends: we died") ~= nil).toBe(true)
  end)

  it("item 3: the funnel room with two denizens is left (the order's own reset keeps the order)", function()
    world()
    S.state, S.funnelRoom, S.swarmRoom = "funnel", 200, 300
    expect(S.playerOut()).toBe(true)
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
    expect(ataxiaTemp.mnemOut.stage).toBe("leaving")
    expect(S.state).toBe("pulling")
  end)

  it("item 3: the funnel room with no denizen: heal here, then back in (unchanged)", function()
    world()
    S.state, S.funnelRoom, S.swarmRoom = "funnel", 200, 300
    ataxia.denizensHere = {}
    expect(S.playerOut()).toBe(true)
    expect(sentHas("lvmove")).toBe(false)
    expect(S.state).toBe("recovering")
    expect(ataxiaTemp.mnemOut.from).toBe(300)
  end)

  it("item 4: a Seclusion fling in flight: the order waits for it, nothing is flushed", function()
    world()
    ataxiaTemp.seclusionSentAt = clock - 1
    expect(S.playerOut()).toBe(true)
    expect(ataxiaTemp.mnemOut.waitWhy).toBe("a Seclusion fling is in flight (it takes us home and heals)")
    expect(sentHas("cq all")).toBe(false)
    expect(sentHas("lvmove")).toBe(false)
  end)

  it("item 4: the phial tree queued: the order waits, then leaves when the hold is gone", function()
    world()
    ataxiaTemp.phialHold = true
    expect(S.playerOut()).toBe(true)
    expect(ataxiaTemp.mnemOut.waitWhy).toBe("the phial tree and its shield are queued (the lock answer)")
    expect(sentHas("cq all")).toBe(false)
    ataxiaTemp.phialHold = nil
    clock = clock + 1
    S._outTick()
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
    expect(ataxiaTemp.mnemOut.waitWhy).toBeNil()
    expect(ataxia_playerOutWaits()).toBeNil()
  end)

  it("item 5: a fault inside the start leaves no exemption and no door of this press behind", function()
    world()
    MAP.rooms[300] = { visited = true, exits = { west = 200 }, edges = { west = 200 } }
    MAP.rooms[200].exits.east, MAP.rooms[200].edges.east = 300, 300
    M.explore.fromRoom, M.explore.fromDir = nil, nil      -- the SAFE door (e) is not the way back (none)
    S.retreatSpentAt = clock - 20
    local realBlock = S._retreatBlock
    S._retreatBlock = function() error("a fault in the start (test)", 0) end
    local okP, res = pcall(S.playerOut)
    S._retreatBlock = realBlock
    expect(okP).toBe(true)
    expect(res).toBe(false)
    expect(row("hold", "not leaving: the escape failed: a fault in the start (test)") ~= nil).toBe(true)
    expect(S._spentExemption()).toBeNil()                    -- no "player" exemption left behind
    expect(S._escapeDoor()).toBeNil()                        -- and no SAFE door of a press that is over
  end)
end)

describe("review 2026-12-04: the exemptions that are never used up go first (item 6)", function()
  it("both arms out under hidden health: 'arms', and the one hidden exemption is not spent", function()
    world()
    setRaw(1500)                                            -- 12%, the last reading before Bravado
    ataxia_hiddenHpTick()                                   -- the prompt's tick: the game knows this reading
    mnemBravado = true
    local realArms = ataxia_selfArmsOut
    ataxia_selfArmsOut = function() return true end         -- the limb reader (self_limb_tracking/002): both arms out
    ataxiaTemp.armsRefusedAt = clock                        -- the game refused the weapon attack just now
    local okT, errT = pcall(function()
      expect((ataxia_hiddenHpExemptionReady())).toBe(true)
      expect(ataxiaBasher_lastStandCritical(ataxiaBasher_safeHpp())).toBe(true)
      expect((S._spentExemption())).toBe("arms")
      S.retreatSpentAt = clock - 20
      expect(S._spendExemption("s")).toBe(true)
      expect((ataxia_hiddenHpExemptionReady())).toBe(true)  -- still there for a later retreat
    end)
    ataxia_selfArmsOut = realArms
    mnemBravado = nil
    if not okT then error(errT, 0) end
  end)
end)

describe("review 2026-12-04: the DIAGNOSE wait holds an ordinary attack only (items 7, 8; C)", function()
  it("item 7: an ordinary round waits for the answer, and says why", function()
    world()
    ataxiaBasher_diagnoseSent("freestand")
    sent = {}
    local holds = withHolds(function() ataxiaBasher_attack() end)
    expect(#sent).toBe(0)
    expect(heldFor(holds, "a queued DIAGNOSE waits for its answer")).toBe(true)
  end)

  it("item 7: a pull armed in the swarm room: its round goes during the wait, and its send ends the wait", function()
    world()
    S.state, S.mode, S.swarmRoom, S.funnelRoom, S.backShort = "pulling", "pull", 200, 100, "s"
    ataxiaTemp.swarmPullDir = "s"
    ataxiaBasher_diagnoseSent("freestand")
    sent = {}
    ataxiaBasher_attack()
    expect(sentHas("queue addclear free lvmove")).toBe(true)
    expect(sentHas("queue addclearfull freestand stand")).toBe(true)
    expect(ataxiaTemp.diagWaitUntil).toBeNil()
  end)

  -- Item C: the wand and Maran run for real (basher/001 ataxiaBasher_assembleAttack, no stub), called
  -- directly: at these healths a real round's danger level shields or flees first, and the rescues are
  -- reached with our shield up in a no-flee area (attackRound's shielded branch).
  it("item C: the wand of reflection goes during the wait, and its `cq all` ends the wait", function()
    world()
    ataxiaBasher.wandReflection, ataxiaBasher.wandId = true, "wand123"
    setRaw(1000)                                             -- 8%: under the wand's 10%
    ataxiaBasher_diagnoseSent("freestand")
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(sentHas("cq all;point wand123 at me")).toBe(true)
    expect(ataxiaTemp.diagWaitUntil).toBeNil()
  end)

  it("item C: Maran goes during the wait, and its `cq all` ends the wait", function()
    world()
    setRaw(2400)                                             -- 19%: under Maran's 25%
    ataxiaBasher_diagnoseSent()                              -- 004's `free` DIAGNOSE
    sent = {}
    ataxiaBasher_assembleAttack()
    expect(sentHas("cq all;ldeck draw maran")).toBe(true)
    expect(ataxiaTemp.diagWaitUntil).toBeNil()
  end)

  it("item 8: the shield's flush and send end the wait", function()
    world()
    ataxiaBasher_diagnoseSent("freestand")
    ataxiaBasher_queueShield(false)
    expect(sentHas("queue addclear freestand touch shield")).toBe(true)
    expect(ataxiaTemp.diagWaitUntil).toBeNil()
  end)

  it("item 8: S.reset's `cq all` ends the wait", function()
    world()
    S.state = "pulling"
    ataxiaBasher_diagnoseSent()
    S.reset("test")
    expect(sentHas("cq all")).toBe(true)
    expect(ataxiaTemp.diagWaitUntil).toBeNil()
  end)

  it("item 8: `queue addclear free` (the swarm's move) ends a `free` wait, never a `freestand` one", function()
    world()
    ataxiaBasher_diagnoseSent("freestand")
    S._queueMove({ "stand", "leap s" })
    expect(ataxiaTemp.diagWaitUntil ~= nil).toBe(true)       -- ADDCLEAR empties its own queue only
    ataxiaBasher_diagnoseSent()
    S._queueMove({ "stand", "leap s" })
    expect(ataxiaTemp.diagWaitUntil).toBeNil()
  end)
end)

describe("review 2026-12-04: the numbers are file locals, a saved S.X is ignored (item 12)", function()
  it("stale saved values change nothing", function()
    world()
    S.OUT_WAIT, S.OUT_MAX, S.HIDDEN_ESCAPE_AT, S.HIT_RUN_RATE_WINDOW, S.ROOM_HITS_KEEP = 1, 5, 80, 60, 600
    local okT, errT = pcall(function()
      mnemBravado = true
      expect(S.escapeLine()).toBe(50)
      mnemBravado = nil
      expect(S.hitRunRateWindow()).toBe(6)
      ataxia.afflictions.webbed = true
      S.playerOut()
      clock = clock + 6
      S._outTick()
      expect(ataxiaTemp.mnemOut ~= nil).toBe(true)          -- OUT_WAIT is 10, not the saved 1
      ataxia.afflictions.webbed = nil
      world()
      hit(JETS, "Health lost: 1337 (fire).")
      hit(TWIST, "Health lost: 1666 (asphyxiation).")
      clock = clock + 6.5
      hit(JETS, "Health lost: 1296 (fire).")
      expect(ataxiaTemp.mnemRateRooms).toBeNil()            -- the window is 6 s (34% only over the saved 60)
    end)
    S.OUT_WAIT, S.OUT_MAX, S.HIDDEN_ESCAPE_AT, S.HIT_RUN_RATE_WINDOW, S.ROOM_HITS_KEEP = nil, nil, nil, nil, nil
    mnemBravado = nil
    if not okT then error(errT, 0) end
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
table.contains = realContains
if not ok then error(err) end
