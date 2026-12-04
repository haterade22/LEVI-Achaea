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
--   kb/raw/live/vampire_death_2026-12-03.txt line 23: the same inferno line with denizens in the room.
--
-- REAL code: ataxia/003, basher/001, 002, 003, mnemosyne/009; trigger 351 for every `Health lost:` line,
-- with a scroll buffer behind getLines so the trigger reads the attack line before it as in Mudlet;
-- mnemosyne/003 for the commands, mnemosyne/005 and 006 for the map. One shared Lua state: every
-- global is restored at the end.
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local HEALTH = "src_new/triggers/levi_ataxia/for_levi/leviticus/351_Health_Lost_By_Type.lua"

-- kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt
local JETS = "Jets of flame spiral out of an unbound firestorm elemental, engulfing you in a blaze of searing heat."
local TWIST = "With a sudden twist, an errant firestorm elemental envelops you in a swirl of suffocating heat."
-- kb/raw/live/blind_empty_room_surge_2026-12-03.txt:21 (no denizen left in the room)
local INFERNO = "The roaring inferno engulfs you as you fight to find a way out."

local clock = 90000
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
-- The attack line, then its `Health lost:` line through the real trigger 351.
local function hit(attack, text)
  if attack then buf[#buf + 1] = attack end
  buf[#buf + 1] = text
  local n, t = text:match("^Health lost: (%d+) %(([^)]+)%)%.?$")
  assert(n, "not a Health lost line: " .. text)
  matches, line = { text, n, t }, text
  dofile(HEALTH)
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
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40 }
  ataxia.afflictions, ataxia.defences = {}, {}
  mnemRollHide, mnemTerrorSkies, mnemDeluge, magiHotSprings, mnemMaklaksPromise = false, false, nil, nil, nil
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

  it("the Blazing inferno is not a denizen: first seen in an empty room, then never counted", function()
    world()
    ataxia.denizensHere = {}
    hit(INFERNO, "Health lost: 823 (fire).")               -- blind_empty_room_surge:21-22
    expect(ataxiaTemp.mnemRoomHits).toBeNil()
    ataxia.denizensHere = { ["9001"] = "an unbound firestorm elemental" }
    local src, why = S._roomHitSource(INFERNO)
    expect(src).toBe("hazard")                              -- one denizen, and still not its hit
    expect(why).toBe("a line seen with no denizen in the room")
    hit(INFERNO, "Health lost: 1360 (fire).")               -- vampire_death:23, with denizens there
    expect(ataxiaTemp.mnemRoomHits).toBeNil()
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

  it("bound: attacks held, it leaves the moment it can", function()
    world()
    ataxia.afflictions.webbed = true
    expect(S.playerOut()).toBe(true)
    expect(ataxiaTemp.escapeMode).toBe(true)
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

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
