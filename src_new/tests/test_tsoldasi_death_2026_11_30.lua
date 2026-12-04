-- test_tsoldasi_death_2026_11_30.lua -- the Tsol'dasi mystic death (Leviticus, Magi, v4.7.541, the
-- Mnemosyne tower, the explorer OFF). Evidence: kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt and
-- the decision log of the same fight (rows 5919-5936 of the 2026-11-30_090725_Magi log).
--
-- The timeline (OURS, the death log):
--   11:12:46.8  the reflection stand starts at 50%; a puff hits for 1542 + 2323 = 3865 (one attack).
--   11:12:49.4  "One of your reflections has been destroyed! You have 0 left." Our health 5437.
--               The stand's rule "one attack, then another reflection": a staffcast (1.56 s).
--   11:12:52.0  the next puff: 1696 + 2215 = 3911 into 7576 -> 3665, before the recast.
--   11:12:52.07 the stand's LETHAL check ENDED it ("the flee, the ladder or the kite decides"); the
--               flee and the kite were off ("the explorer is off"), so the ladder attacked from 39%
--               to 13%, then a last stand whose shield never rose.
--
-- The maintainer's decisions (2026-11-30) and the cases of the brief:
--   (a) the reflection broken and one more blow too many -> the next send is the reflection, no attack;
--   (b) no such blow -> one attack, then the reflection (unchanged);
--   (c) the stand does not end on LETHAL when nothing else can act;
--   (d) the explorer off in the tower: the kite starts (the step out indoors, the fly outdoors, the
--       tumble on a lost step) and leaves before it hits;
--   (e) the kite cannot act (no cleared room next door): the reflection rule, then the last stand, with
--       the reasons recorded;
--   (f) the replay of 11:12:49.4: recast (or, with a way out, the step out), never the staffcast.
--
-- REAL code: ataxia/003, basher/001, 002, 017, mnemosyne/009, 018, deffing/001, and the reflection
-- cast line through the REAL trigger pattern (magi_offense_tracking/025). One shared Lua state: every
-- global is restored at the end.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local TL = dofile("src_new/tests/trigger_lib.lua")
local LEV = "src_new/triggers/levi_ataxia/for_levi/leviticus/magi_offense_tracking/"
local CAST_FILE = LEV .. "025_Reflection_Cast.lua"
-- kb/raw/live/tsoldasi_mystic_death_2026-11-30.txt (11:12:46.8)
local CAST_LINE = "You cast a spell of reflection over yourself."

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
tempTimer = function() return 1 end
killTimer = function() end
ataxia_decision = function(sys, act, why) rows[#rows + 1] = { sys = sys, act = act, why = tostring(why) } end

gmcp = { Room = { Info = { area = "", num = 68887, details = { "indoors" } } },
         Char = { Status = { class = "Magi" }, Vitals = { hp = 4689, maxhp = 9400, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 }, defences = { current = "" } },
           vitals = { hpp = 50, hp = 4689, maxhp = 9400, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, ownDenizens = { "ashbeast" },
                 fleeThresholdPct = 25, shieldThresholdPct = 40 }
ataxiaTemp = {}
target = 61083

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
local armed = {}
ataxia.mnemosyne = {
  map = MAP, run = { ripple = 1 },
  explore = { on = false },
  _navRefusal = function() return nil end,
  _cfg = function() return cfg end,
  _roomHasDenizens = function() return count() > 0 end,
  _denizenCount = count,
  _scheduleTick = function() end,
  _tacticalArm = function(dir, timeout) armed[#armed + 1] = { dir = dir, timeout = timeout } end,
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
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
load(SCR .. "mnemosyne/018_Magi_Kite.lua")
trueDef = function(d) return tostring(d):lower() end
load(SCR .. "deffing/001_Defence_API.lua")
local M = ataxia.mnemosyne
local S, K = M.swarm, M.magiKite
function ataxiaBasher_assembleBattlerage() return "BRAGE" end
ataxiaBasher_magiStormPrep = function() end
ataxiaBasher_magiShouldBloodboil = function() return false end
ataxiaBasher_validTargets = function() return 0 end

local function body(file)
  local fh = assert(io.open(file, "r"))
  local src = fh:read("*a"); fh:close()
  return assert((loadstring or load)(assert(src:match("%]%]%-%-\r?\n(.*)$"), "no header: " .. file), file))
end
local function deliver(file, line)
  local hit = false
  for _, row in ipairs(TL.wrap(line, 119)) do
    if TL.anyMatches(TL.patterns(file), row) then body(file)(); hit = true end
  end
  return hit
end
local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function sentHas(part)
  for _, c in ipairs(sent) do if has(c, part) then return true end end
  return false
end
local function echoed(part)
  for _, e in ipairs(echoes) do if has(e, part) then return true end end
  return false
end
local function row(sys, act, part)
  for _, r in ipairs(rows) do
    if r.sys == sys and (act == nil or r.act == act) and (part == nil or has(r.why, part)) then return r end
  end
  return nil
end
-- Our health, raw (the death's prompts), against our ~9,400 maximum (OURS).
local function setRaw(hp)
  ataxia.vitals.hp, ataxia.vitals.maxhp = hp, 9400
  ataxia.vitals.hpp = math.floor(hp * 100 / 9400)
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = hp, 9400
end
-- One attack of two `Health lost:` lines (the record sums lines within 0.25 s).
local function blow(a, b)
  ataxiaBasher_noteAttackHit(a, clock)
  if b then ataxiaBasher_noteAttackHit(b, clock) end
end

-- The fight room 200 (exits south to the cleared room 100), one mystic, the explorer off.
local function world(opts)
  opts = opts or {}
  clock = 90000
  if K.active() then K.stop("fixture") end
  S.onRipple()
  sent, echoes, rows, armed = {}, {}, {}, {}
  ataxiaTemp = {}
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  S._lastEmergencyAt, S._lastDisengageAt = nil, nil
  S.state = "idle"
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end
  cfg.swarm = { enabled = true, threshold = 3, magiKite = opts.kite ~= false }
  if opts.escapeAt then cfg.swarm.escapeAt = opts.escapeAt end
  MAP.current = 200
  MAP.rooms = {
    [100] = { visited = opts.noExit ~= true, exits = { north = 200 } },
    [200] = { visited = true, exits = { south = 100 } },
  }
  M.explore.on = opts.explorer == true
  M.explore.fromRoom, M.explore.fromDir = 100, "n"
  gmcp.Room.Info.num, gmcp.Room.Info.area = 68887, ""
  gmcp.Room.Info.details = opts.outdoors and {} or { "indoors" }
  gmcp.Room.Info.name = opts.outdoors and "Echoes of twisted creeper vines" or nil
  gmcp.Char.Status.class = "Magi"
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  gmcp.Char.Defences = {}
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, mnemLdeck = { enabled = true }, ownDenizens = { "ashbeast" },
                   fleeThresholdPct = 25, shieldThresholdPct = 40, shielded = false }
  ataxia.afflictions, ataxia.defences = {}, {}
  ataxia.vitals.mp, ataxia.vitals.maxmp = 10000, 10000
  mnemEvocationFire, mnemEvocationEarth, mnemMasterOfFour = false, false, false
  mnemWintersHeart, magiKkractle, mnemRollHide, mnemTerrorSkies, mnemDeluge = false, false, false, false, nil
  S.grounded, S.flying, S.flightConfirmed = nil, nil, nil
  target = 61083
  ataxia.denizensHere = { ["61083"] = "a Tsol'dasi mystic" }
  if opts.two then ataxia.denizensHere["61084"] = "a Tsol'dasi mystic" end
  setRaw(opts.hp or 4689)
end

local function round()
  sent = {}
  ataxiaBasher_assembleAttack()
  return sent[#sent]
end
-- The stand up, then its reflection gone (gmcp Char.Defences.Remove, as at 11:12:49.4: the stand's
-- "reflection gone" echo came before the game's line, so gmcp carried it).
local function standUpThenBroken()
  ataxiaBasher_dangerLevel(); round()
  expect(deliver(CAST_FILE, CAST_LINE)).toBe(true)
  expect(ataxiaBasher_magiReflectPhase()).toBe("up")
  gmcp.Char.Defences.Remove = { "reflections" }
  lostDef()
end

local ok, err = pcall(function()

describe("(a) the reflection broken and one more blow too many: recast, no attack", function()
  it("an exposing blow (3865 into 5437): the next send is the reflection, not the staffcast", function()
    world({ kite = false })
    blow(1542, 2323)
    standUpThenBroken()
    setRaw(5437)
    local r = round()
    expect(has(r, "cast reflection at me")).toBe(true)
    expect(has(r, "staff cast")).toBe(false)
    expect(ataxiaBasher_magiReflectPhase()).toBe("cast")
    expect(echoed("RECAST, NO ATTACK")).toBe(true)
    expect(row("reflect", "recast", "3865") ~= nil).toBe(true)
  end)
  it("a lethal blow (3911 into 3665): the reflection again, no attack", function()
    world({ kite = false })
    standUpThenBroken()
    blow(1696, 2215)
    setRaw(3665)
    local r = round()
    expect(has(r, "cast reflection at me")).toBe(true)
    expect(has(r, "staff cast")).toBe(false)
  end)
end)

describe("(b) no blow that big: one attack, then the reflection (unchanged)", function()
  it("a 900 blow into 5437: the one attack goes, then the cast", function()
    world({ kite = false })
    blow(900)
    standUpThenBroken()
    setRaw(5437)
    expect(has(round(), "staff cast horripilation at 61083")).toBe(true)
    gmcp.Char.Vitals.eq = "0"
    expect(has(round(), "cast reflection at me")).toBe(true)
  end)
end)

describe("(c) the stand does not end on LETHAL when nothing else can act", function()
  it("the explorer off, the kite off: LETHAL keeps the stand, and nothing says STAND ENDED", function()
    world({ kite = false })
    standUpThenBroken()
    blow(1696, 2215)
    setRaw(3665)
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
    expect(ataxiaBasher_magiReflectActive()).toBe(true)
    expect(echoed("STAND ENDED")).toBe(false)
    expect(ataxiaBasher_dangerLevel()).toBe("attack") -- the stand's answer: the round is the reflection
    expect(has(round(), "cast reflection at me")).toBe(true)
  end)
  it("the explorer on: LETHAL still goes to the swarm's retreat, which can act (as before)", function()
    world({ kite = false, explorer = true })
    standUpThenBroken()
    blow(1696, 2215)
    setRaw(3665)
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
    expect(echoed("STAND ENDED: LETHAL")).toBe(true)
    expect(echoed("The swarm's retreat decides now")).toBe(true)
  end)
  it("an exposing blow keeps the 8 s hold: no attack when no blow comes", function()
    world({ kite = false })
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    blow(1542, 2323)
    setRaw(5437)
    clock = clock + 9
    expect(round()).toBeNil()
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    expect(echoed("still holding, no attack")).toBe(true)
  end)
  it("at the heal line with an exposing blow: the stand goes on", function()
    world({ kite = false })
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    blow(1696, 2215)
    setRaw(7600) -- 80%, and 2 x 3911 = 7822
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
    expect(echoed("the stand goes on")).toBe(true)
    setRaw(9000)
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
    expect(echoed("stand over: health back")).toBe(true)
  end)
  it("an exposing blow starts a stand above the 50% line", function()
    world({ kite = false, hp = 6000 })
    blow(1696, 2215)
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
    expect(has(round(), "cast reflection at me")).toBe(true)
  end)
end)

describe("(d) the explorer off in the tower: the kite runs, and leaves before it hits", function()
  it("the stand hands the room to the kite: the step out indoors, no staffcast, no recast", function()
    world()
    standUpThenBroken()
    blow(1542, 2323)
    setRaw(5437)
    local r = round()
    expect(r == nil or not has(r, "addclearfull")).toBe(true)
    expect(K.active()).toBe(true)
    expect(ataxiaTemp.magiKite.phase).toBe("out")
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
    expect(sentHas("staff cast")).toBe(false)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(#armed).toBe(0) -- the explorer is off: its move timer is not armed
    -- the danger level holds every round while the step waits
    expect(ataxiaBasher_dangerLevel()).toBe("wait")
    expect(row("kite", "start", "the reflection stand") ~= nil).toBe(true)
  end)
  it("an exposing blow before any stand: the kite leaves first, no stand and no reflection cast", function()
    world()
    blow(1542, 2323)
    setRaw(4689)
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(K.active()).toBe(true)
    expect(ataxiaTemp.magiKite.phase).toBe("out")
    expect(sentHas("cast reflection")).toBe(false)
  end)
  it("outdoors: the fly", function()
    world({ outdoors = true })
    standUpThenBroken()
    blow(1542, 2323)
    setRaw(5437)
    round()
    expect(ataxiaTemp.magiKite.phase).toBe("up")
    expect(sentHas("setalias lvmove stand/fly")).toBe(true)
    expect(sentHas("staff cast")).toBe(false)
  end)
  it("a leap that does not start once we can move is sent again as a tumble", function()
    world()
    standUpThenBroken()
    blow(1542, 2323)
    setRaw(5437)
    round()
    sent = {}
    S._checkMoveWatch()
    clock = clock + 1.2
    S._checkMoveWatch()
    expect(sentHas("setalias lvmove stand/tumble s")).toBe(true)
    expect(row("kite", "tumble s") ~= nil).toBe(true)
  end)
  it("the kite keeps running with the explorer off (its own look does not stop it)", function()
    world()
    standUpThenBroken()
    blow(1542, 2323)
    setRaw(5437)
    round()
    expect(K.step()).toBe(true)
    S.onVitals()
    expect(K.active()).toBe(true)
  end)
  it("a prompt drives the kite with the explorer off: the landing next door is seen (S.onVitals)", function()
    world()
    standUpThenBroken()
    blow(1542, 2323)
    setRaw(5437)
    round()
    expect(ataxiaTemp.magiKite.phase).toBe("out")
    MAP.current, gmcp.Room.Info.num = 100, 68886
    ataxia.denizensHere = {}
    S.onVitals()
    expect(ataxiaTemp.magiKite.phase).toBe("away")
  end)
  it("next door, a lethal hit in there and the explorer off: wait here (no recovery loop), said", function()
    world()
    standUpThenBroken()
    blow(1542, 2323)
    setRaw(5437)
    round()
    MAP.current, gmcp.Room.Info.num = 100, 68886
    ataxia.denizensHere = {}
    K.step()
    setRaw(3000)
    clock = clock + 2
    K.step()
    expect(K.active()).toBe(true)
    expect(ataxiaTemp.magiKite.phase).toBe("away")
    expect(S.state).toBe("idle")
    expect(echoed("waiting here")).toBe(true)
    expect(row("kite", "hold", "the explorer is off: no recovery") ~= nil).toBe(true)
  end)
  it("next door, one blow in there would leave the next lethal: wait; healed past it: step back in", function()
    world()
    standUpThenBroken()
    blow(1542, 2323)
    setRaw(5437)
    round()
    MAP.current, gmcp.Room.Info.num = 100, 68886
    ataxia.denizensHere = {}
    K.step()
    sent = {}
    clock = clock + 2
    K.step()
    expect(ataxiaTemp.magiKite.phase).toBe("away")
    expect(sentHas("lvmove")).toBe(false)
    expect(echoed("a blow in there would leave the next one lethal")).toBe(true)
    setRaw(8000) -- 2 x 3865 = 7730 < 8000
    K.step()
    expect(ataxiaTemp.magiKite.phase).toBe("back")
    -- the way back in is a walk since 2026-12-04 (018 K.backVerb: no balance spent before the cast)
    expect(sentHas("setalias lvmove stand/n")).toBe(true)
  end)
  it("two mystics (no stand), 20%: the danger level starts the kite, no 'explorer is off' refusal", function()
    world({ two = true, hp = 1880 })
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(K.active()).toBe(true)
    expect(echoed("not kiting: the explorer is off")).toBe(false)
  end)
  it("the disengage refused with the explorer off above the escape line: the kite takes it, said", function()
    world({ two = true, hp = 2256, escapeAt = 20 }) -- 24%: under the flee line 25, over the escape line
    local lvl, why = ataxiaBasher_dangerLevel()
    expect(K.active()).toBe(true)
    expect(lvl).toBe("wait") -- its first move is the way out, so no round goes out behind it
    expect(has(why, "the Magi kite leaves first")).toBe(true)
    expect(row("kite", "start", "the swarm cannot leave (the explorer is off)") ~= nil).toBe(true)
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
    expect(echoed("DANGER: cannot leave this room")).toBe(false)
  end)
  it("the fight room clear at low health, the explorer off: no ground recovery (it would hold every attack)", function()
    world({ two = true, hp = 1880 })
    ataxiaBasher_dangerLevel()
    expect(ataxiaTemp.magiKite.phase).toBe("cast")
    ataxia.denizensHere = {}
    clock = clock + 2
    K.step()
    expect(K.active()).toBe(false)
    expect(S.state).toBe("idle")
    expect(echoed("no recovery loop runs with the explorer off")).toBe(true)
  end)
  it("a lethal hit in the kite's cast phase with the explorer off: no cast, the step out", function()
    world({ two = true, hp = 1880 })
    ataxiaBasher_dangerLevel()
    expect(ataxiaTemp.magiKite.phase).toBe("cast")
    blow(1696, 2215)
    K.step()
    expect(ataxiaTemp.magiKite.phase).toBe("out")
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
  end)
end)

describe("(e) the kite cannot act: the reflection rule, then the last stand, each said", function()
  it("no cleared room next door: the stand recasts, and the kite's reason is recorded", function()
    world({ noExit = true })
    blow(1542, 2323)
    standUpThenBroken()
    setRaw(5437)
    expect(has(round(), "cast reflection at me")).toBe(true)
    expect(K.active()).toBe(false)
    expect(row("kite", "hold", "no cleared room next door") ~= nil).toBe(true)
    expect(row("reflect", "recast") ~= nil).toBe(true)
  end)
  it("at the floor: the last stand takes it, and the danger line names why no kite", function()
    world({ noExit = true })
    blow(1542, 2323)
    standUpThenBroken()
    setRaw(1300) -- 13%
    expect(ataxiaBasher_dangerLevel()).toBe("shield")
    expect(echoed("The last stand decides now")).toBe(true)
    expect(echoed("cannot leave this room -- the explorer is off; no kite: no cleared room next door")).toBe(true)
  end)
  it("at the floor with no last stand either: the stand holds and says why", function()
    world({ noExit = true })
    ataxiaBasher.lastStand = false
    blow(1542, 2323)
    standUpThenBroken()
    setRaw(1300)
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
    expect(echoed("nothing else can act")).toBe(true)
    expect(has(round(), "cast reflection at me")).toBe(true)
  end)
end)

describe("(f) the replay of 11:12:46.8 - 11:12:52.1", function()
  local function replay(opts)
    world(opts)
    -- 11:12:46.8: the stand at 50%; the puff, 1542 + 2323, before our cast line.
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
    expect(has(round(), "cast reflection at me")).toBe(true)
    blow(1542, 2323)
    setRaw(4689)
    clock = clock + 0.1
    expect(deliver(CAST_FILE, CAST_LINE)).toBe(true)
    -- 11:12:48.1 a potash crystal: 5437. 11:12:49.4 the reflection destroyed.
    clock = clock + 2.6
    setRaw(5437)
    gmcp.Char.Defences.Remove = { "reflections" }
    lostDef()
    return round()
  end
  it("the kite off: the reflection is cast again, not the staffcast", function()
    local r = replay({ kite = false })
    expect(has(r, "cast reflection at me")).toBe(true)
    expect(has(r, "staff cast")).toBe(false)
    -- 11:12:52.0: the next puff, 1696 + 2215, into 7576 -> 3665: the stand is still there.
    clock = clock + 2.6
    blow(1696, 2215)
    setRaw(3665)
    expect(ataxiaBasher_magiReflectActive()).toBe(true)
    expect(has(round(), "cast reflection at me")).toBe(true)
    expect(echoed("STAND ENDED")).toBe(false)
  end)
  it("the kite on (a cleared room behind us): the step out, no staffcast", function()
    local r = replay()
    expect(r == nil or not has(r, "staff cast")).toBe(true)
    expect(sentHas("staff cast")).toBe(false)
    expect(K.active()).toBe(true)
    expect(sentHas("setalias lvmove stand/leap s")).toBe(true)
  end)
end)

end)

if K and K.active and K.active() then pcall(K.stop, "test end") end
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
