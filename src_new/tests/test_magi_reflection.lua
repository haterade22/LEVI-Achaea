-- test_magi_reflection.lua -- the Magi reflection stand (basher/017).
-- User, 2026-11-28: "when taking too much damage from a denizen we can cast reflection at me and heal
-- up", and "reflection up, got to pause attacking until they attack you". Our own attack ends our
-- reflection (kb/raw/live/reflection_attack_2026-11-28.txt), so the cycle is: cast, hold while it
-- stands, one attack when it is gone, cast again -- until the heal line.
--
-- The REAL code runs: basher/001 (danger level, round), basher/002, basher/017, mnemosyne/009 (swarm),
-- mnemosyne/018 (kite), deffing/001 (gmcp defences), and the two game lines go through the REAL trigger
-- patterns (magi_offense_tracking/025 and 026). One shared Lua state: every global is restored.
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local TL = dofile("src_new/tests/trigger_lib.lua")
local LEV = "src_new/triggers/levi_ataxia/for_levi/leviticus/magi_offense_tracking/"
local CAST_FILE, WINK_FILE = LEV .. "025_Reflection_Cast.lua", LEV .. "026_Reflections_Wink_Out.lua"
local CAST_LINE = "You cast a spell of reflection over yourself."
local WINK_LINE = "All your reflections wink out of existence!"

local clock = 70000
getEpoch = function() return clock end

local echoes = {}
function ataxiaEcho(m) echoes[#echoes + 1] = tostring(m) end
function get_Battlerage() end
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
local sent = {}
send = function(c) sent[#sent + 1] = tostring(c) end

gmcp = { Room = { Info = { area = "", num = 7200, details = { "indoors" } } },
         Char = { Status = { class = "Magi" }, Vitals = { hp = 8000, maxhp = 20000, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 }, defences = { current = "" } },
           vitals = { hpp = 40, hp = 8000, maxhp = 20000, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, ownDenizens = { "ashbeast" },
                 fleeThresholdPct = 25, shieldThresholdPct = 40 }
ataxiaTemp = {}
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
local function setHp(pct)
  ataxia.vitals.hpp = pct
  ataxia.vitals.hp, ataxia.vitals.maxhp = pct * 200, 20000
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = pct * 200, 20000
end
local function mobs(n)
  ataxia.denizensHere = {}
  for i = 1, n do ataxia.denizensHere[tostring(100 + i)] = "a witch " .. i end
end

local function world(n, hp, opts)
  opts = opts or {}
  clock = 70000
  if K.active() then K.stop("fixture") end
  S.onRipple()
  sent, echoes = {}, {}
  ataxiaTemp = {}
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  S._lastEmergencyAt, S._lastDisengageAt = nil, nil
  S.state = "idle"
  if S._stopMoveWatch then S._stopMoveWatch("fixture") end
  cfg.swarm = { enabled = true, threshold = 3 }
  MAP.current = 200
  MAP.rooms = {
    [100] = { visited = true, exits = { north = 200 } },
    [200] = { visited = true, exits = { south = 100 } },
  }
  M.explore.on, M.explore.fromRoom, M.explore.fromDir = true, 100, "n"
  gmcp.Room.Info.num, gmcp.Room.Info.area, gmcp.Room.Info.details = 7200, "", { "indoors" }
  gmcp.Char.Status.class = "Magi"
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  ataxiaBasher = { enabled = true, manual = true, inMnemosyne = opts.outside ~= true, ownDenizens = { "ashbeast" },
                   fleeThresholdPct = 25, shieldThresholdPct = 40, shielded = false }
  if opts.outside then gmcp.Room.Info.area = "Test Bashing Area" end
  ataxia.afflictions, ataxia.defences = {}, {}
  ataxia.vitals.mp, ataxia.vitals.maxmp = 10000, 10000
  mnemEvocationFire, mnemEvocationEarth, mnemMasterOfFour = false, false, false
  mnemWintersHeart, magiKkractle = false, false
  target = 101
  mobs(n or 1)
  setHp(hp or 40)
end

local function round()
  sent = {}
  ataxiaBasher_assembleAttack()
  return sent[#sent]
end

local ok, err = pcall(function()

describe("the stand starts on too much damage from one denizen", function()
  it("40% with one denizen: the round is the reflection alone (no battlerage: ours would end it)", function()
    world(1, 40)
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(ataxiaBasher_magiReflectPhase()).toBe("cast")
    expect(round()).toBe("queue addclearfull freestand stand;wield left staff569815;wield right shield45368;cast reflection at me")
    expect(echoed("STAND")).toBe(true)
  end)
  it("70%: no stand, the normal staffcast", function()
    world(1, 70)
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(has(round(), "staff cast horripilation at 101")).toBe(true)
  end)
  it("two denizens (max 1): no stand, and the reason is said at low health", function()
    world(2, 40)
    local holds, why = ataxiaBasher_magiReflectHolds()
    expect(holds).toBe(false)
    expect(has(why, "cannot outpace 2 attackers")).toBe(true)
    expect(echoed("no stand")).toBe(true)
  end)
  it("bash reflect max 2: two denizens stand", function()
    world(2, 40)
    ataxiaBasher.magiReflectMax = 2
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
  end)
  it("switched off: no stand", function()
    world(1, 40)
    ataxiaBasher.magiReflect = false
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
  end)
end)

describe("the reflection is believed on the game's line, never on the key press", function()
  it("building the round many times does not make one stand", function()
    world(1, 40)
    ataxiaBasher_dangerLevel()
    round(); round(); clock = clock + 1; round()
    expect(ataxiaBasher_magiReflectPhase()).toBe("cast")
    expect(sent[#sent]).toBe("queue addclearfull freestand stand;wield left staff569815;wield right shield45368;cast reflection at me")
  end)
  it("the cast line: attacks held, nothing goes out", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    expect(deliver(CAST_FILE, CAST_LINE)).toBe(true)
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    expect(round()).toBeNil()
  end)
  it("gmcp Char.Defences.Add reflections does the same", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    gmcp.Char.Defences.Add = { name = "reflections" }
    gotDef()
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    expect(ataxia.defences.reflections).toBe(true)
  end)
  it("one already standing at the start (gmcp): hold from the first round, no cast", function()
    world(1, 40)
    ataxia.defences.reflections = true
    ataxiaBasher_dangerLevel()
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    expect(round()).toBeNil()
  end)
  it("no reflection rises in 8 s of casting: the stand yields, the reason is said", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    clock = clock + 8.5
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
    expect(echoed("no reflection rose")).toBe(true)
  end)
end)

describe("the cycle: hold until a blow takes it, one attack, cast again", function()
  it("wink out -> one attack (the class round) -> equilibrium spent -> cast again", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    clock = clock + 2
    expect(round()).toBeNil()
    expect(deliver(WINK_FILE, WINK_LINE)).toBe(true)
    expect(ataxiaBasher_magiReflectPhase()).toBe("hit")
    expect(has(round(), "staff cast horripilation at 101")).toBe(true)
    gmcp.Char.Vitals.eq = "0" -- the attack took our equilibrium
    expect(ataxiaBasher_magiReflectPhase()).toBe("hit")
    expect(has(round(), "cast reflection at me")).toBe(true)
    expect(ataxiaBasher_magiReflectPhase()).toBe("cast")
  end)
  it("gmcp Remove reflections also counts as used", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    gmcp.Char.Defences.Remove = { "reflections" }
    lostDef()
    expect(ataxiaBasher_magiReflectPhase()).toBe("hit")
  end)
  it("a denizen that never hits holds us at most 8 s, and says so", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    clock = clock + 7
    expect(round()).toBeNil()
    clock = clock + 1.5
    expect(has(round(), "staff cast horripilation")).toBe(true)
    expect(echoed("no blow on the reflection")).toBe(true)
  end)
  it("health back at 80%: the stand ends, normal bashing", function()
    world(1, 40)
    ataxiaBasher_dangerLevel(); round()
    deliver(CAST_FILE, CAST_LINE)
    setHp(82)
    expect(has(round(), "staff cast horripilation")).toBe(true)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(echoed("stand over")).toBe(true)
  end)
  it("paralysed: no cast is queued, the reason is said", function()
    world(1, 40)
    ataxiaBasher_dangerLevel()
    ataxia.afflictions.paralysis = true
    expect(round()).toBeNil()
    expect(echoed("not usable paralysis")).toBe(true)
  end)
end)

describe("order: before the flee and the kite, never over a lethal hit", function()
  it("outside the tower at 20% (flee line 25): the stand, not the flee", function()
    world(1, 20, { outside = true })
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(ataxiaBasher_magiReflectActive()).toBe(true)
  end)
  it("in the tower at 30% with one denizen: the swarm does not leave and no kite starts", function()
    world(1, 30)
    S.onVitals()
    expect(K.active()).toBe(false)
    expect(ataxiaBasher_magiReflectActive()).toBe(true)
    expect(S.state).toBe("idle")
    expect(sentHas("lvmove")).toBe(false)
  end)
  it("three denizens at 30%: no stand, the kite as before", function()
    world(3, 30)
    S.onVitals()
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(K.active()).toBe(true)
  end)
  it("a lethal hit here and no reflection: no stand, the flee runs", function()
    world(1, 20, { outside = true })
    ataxiaBasher_noteAttackHit(5000, clock - 2)
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(echoed("LETHAL")).toBe(true)
  end)
  it("a lethal hit while casting: the stand yields to the flee", function()
    world(1, 30, { outside = true })
    ataxiaBasher_dangerLevel(); round()
    setHp(20)
    ataxiaBasher_noteAttackHit(5000, clock)
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
    expect(echoed("STAND ENDED: LETHAL")).toBe(true)
  end)
  it("health at the floor (15%): the stand yields to the flee", function()
    world(1, 30, { outside = true })
    ataxiaBasher_dangerLevel()
    setHp(14)
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
    expect(echoed("not outpacing")).toBe(true)
  end)
end)

describe("nobody else", function()
  it("a Runewarden at 40% gets no stand", function()
    world(1, 40)
    gmcp.Char.Status.class = "Runewarden"
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
  end)
  it("a Runewarden outside the tower at 20% still flees", function()
    world(1, 20, { outside = true })
    gmcp.Char.Status.class = "Runewarden"
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
  end)
  it("the lines do nothing without a stand", function()
    world(1, 70)
    deliver(CAST_FILE, CAST_LINE); deliver(WINK_FILE, WINK_LINE)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
  end)
end)

-- A greater elemental's attack passes a reflection (kb/raw/live/reflection_greater_elemental_2026-11-29.txt:
-- 3226 poison with ours up; user: "Also doesnt work against greater elementals"; WHY UNCONFIRMED).
describe("a greater elemental: the stand does not start and does not hold", function()
  local WHY = "a greater elemental is here: its attacks pass a reflection"
  local function greater(name) ataxia.denizensHere = { ["101"] = name or "a greater earth elemental" } end
  it("40% with one: no stand, the reason is the elemental's, and the round is the normal attack", function()
    world(1, 40)
    greater()
    local holds, why = ataxiaBasher_magiReflectHolds()
    expect(holds).toBe(false); expect(why).toBe(WHY)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(has(round(), "cast reflection at me")).toBe(false)
    expect(echoed("no stand: " .. WHY)).toBe(true)
  end)
  it("any element, any case; a lesser elemental or a plain denizen is unchanged", function()
    for _, nm in ipairs({ "a greater fire elemental", "A Greater Water Elemental" }) do
      world(1, 40); greater(nm)
      expect(select(2, ataxiaBasher_magiReflectHolds())).toBe(WHY)
    end
    for _, nm in ipairs({ "an earth elemental", "a greater witch", "an elemental of the greater deep" }) do
      world(1, 40); greater(nm)
      expect((ataxiaBasher_magiReflectHolds())).toBe(true)
    end
  end)
  it("a stand that is running ends by its normal path when one appears (no yield cool-down)", function()
    world(1, 40)
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
    deliver(CAST_FILE, CAST_LINE)
    expect(ataxiaBasher_magiReflectPhase()).toBe("up")
    greater()
    local holds, why = ataxiaBasher_magiReflectHolds()
    expect(holds).toBe(false); expect(why).toBe(WHY)
    expect(ataxiaBasher_magiReflectActive()).toBe(false)
    expect(ataxiaTemp.magiReflectCoolUntil).toBeNil()
    expect(echoed("stand over: " .. WHY)).toBe(true)
  end)
end)

-- 2026-12-03 (v4.7.587), kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt: the attacks of one unbound
-- firestorm elemental in the 10 s before the last stand of the fight, from the death log (seconds before
-- our death, health). Three stands spent the equilibrium; it had 2% left when it killed us.
describe("a denizen that attacks faster than a reflection pays (v4.7.587)", function()
  local FIRE = { { 20.60, 536 }, { 19.55, 1340 }, { 18.76, 20 }, { 18.42, 577 }, { 17.63, 1202 }, { 16.32, 1245 },
    { 15.19, 1421 }, { 13.97, 1390 }, { 13.01, 1370 }, { 11.86, 1245 }, { 10.91, 1150 } }
  -- The nightmare of 10:24 (same day): an attack every 1.5 s, and the Blazing tick (1351) every 5 s.
  local MARE = { { 15.31, 1828 }, { 14.89, 1351 }, { 13.83, 1179 }, { 12.25, 2550 }, { 10.72, 1959 }, { 9.92, 1351 },
    { 9.23, 2264 }, { 7.71, 2594 } }
  local function replay(list, hp, tail)
    world(1, hp)
    local t0 = clock
    for _, h in ipairs(list) do ataxiaBasher_noteAttackHit(h[2], t0 + 60 - h[1]) end
    clock = t0 + 60 - tail
  end

  it("the firestorm elemental: no stand, the round is the attack, and the reason is said", function()
    replay(FIRE, 45, 10.9)
    local holds, why = ataxiaBasher_magiReflectHolds()
    expect(holds).toBe(false)
    expect(has(why, "one cast stops fewer than half of the attacks")).toBe(true)
    expect(echoed("no stand: it attacks every 1.1s")).toBe(true)
    expect(ataxiaTemp.magiReflectCoolUntil).toBeNil()
    expect(has(round(), "staff cast horripilation at 101")).toBe(true)
  end)
  it("one blow from death changes nothing: still the attack", function()
    replay(FIRE, 12, 10.9)
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
    expect(has(round(), "cast reflection at me")).toBe(false)
  end)
  it("a stand that is running ends", function()
    world(1, 40)
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
    for i = 1, 5 do clock = clock + 1; ataxiaBasher_noteAttackHit(1200, clock) end
    expect((ataxiaBasher_magiReflectHolds())).toBe(false)
    expect(echoed("stand over: it attacks every 1.0s")).toBe(true)
  end)
  it("an attack every 1.5 s with a Blazing tick: the stand starts as before", function()
    replay(MARE, 45, 7.6)
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
  end)
  it("an attack every 2.5 s with ticks every second between: the small ticks do not count", function()
    world(1, 45)
    for i = 1, 4 do
      ataxiaBasher_noteAttackHit(2500, clock + i * 2.5)
      ataxiaBasher_noteAttackHit(60, clock + i * 2.5 + 0.8)
      ataxiaBasher_noteAttackHit(60, clock + i * 2.5 + 1.6)
    end
    clock = clock + 12
    expect(ataxiaBasher_magiReflectTooFast()).toBeNil()
    expect((ataxiaBasher_magiReflectHolds())).toBe(true)
  end)
  it("four attacks, another room, or 10 s ago: no pace, the stand starts", function()
    world(1, 45)
    for i = 1, 4 do ataxiaBasher_noteAttackHit(1200, clock + i) end
    clock = clock + 5
    expect(ataxiaBasher_magiReflectTooFast()).toBeNil()
    ataxiaBasher_noteAttackHit(1200, clock)
    expect(ataxiaBasher_magiReflectTooFast() ~= nil).toBe(true)
    gmcp.Room.Info.num = 7299
    expect(ataxiaBasher_magiReflectTooFast()).toBeNil()
    gmcp.Room.Info.num = 7200
    clock = clock + 11
    expect(ataxiaBasher_magiReflectTooFast()).toBeNil()
  end)
end)

-- Both elementals broke the shield of the last stand about 1 s after it rose, and nothing was learned:
-- their name is inside the line. The lines go through the REAL trigger, wrapped as the server wraps.
describe("the firestorm elementals break shields (v4.7.587)", function()
  local BREAK = "src_new/triggers/levi_ataxia/for_levi/leviticus/denizen_attacks_misc_lines/029_Shield_Broken_By_Denizen.lua"
  local UNBOUND = "Your shield breaks into shimmering shards as a scorching-hot gale blows out of an unbound firestorm elemental."
  local ERRANT = "Spinning violently, an errant firestorm elemental crashes into you, exploding your magical shield in a burst of translucent shards."
  local function learn(name, text)
    world(1, 40)
    ataxia.denizensHere = { ["101"] = name }
    local was = line
    for _, row in ipairs(TL.wrap(text, 119)) do
      if TL.anyMatches(TL.patterns(BREAK), row) then _G.line = row; body(BREAK)() end
    end
    _G.line = was
    return (ataxiaBasher.shieldBreakers or {})[name] ~= nil
  end
  it("both lines teach the denizen's name", function()
    expect(learn("an unbound firestorm elemental", UNBOUND)).toBe(true)
    expect(learn("an errant firestorm elemental", ERRANT)).toBe(true)
  end)
  it("a name inside a line with no break, and our own line, teach nothing", function()
    expect(learn("a witch", "Your movement causes your magical shield to dissipate.")).toBe(false)
    expect(learn("a witch", "Laughing, a witch points at your magical shield.")).toBe(false)
    expect(learn("a witch", "The attack of a witch rebounds off your magical shield, which breaks nothing.")).toBe(false)
  end)
  it("with nothing learned: no last stand against one, and the attack goes on at 14%", function()
    world(1, 14)
    M.explore.on = false
    ataxia.denizensHere = { ["101"] = "a witch" }
    expect((ataxiaBasher_lastStandWanted(14))).toBe(true)
    ataxia.denizensHere = { ["101"] = "an unbound firestorm elemental" }
    local wanted, why = ataxiaBasher_lastStandWanted(14)
    expect(wanted).toBe(false)
    expect(why).toBe("an unbound firestorm elemental breaks shields")
    expect((ataxiaBasher_shieldSafe("an errant firestorm elemental"))).toBe(false)
  end)
end)

-- The decision log (misc_scripts/034, plan docs/plans/decision-log.md Stage 1). The REAL basher
-- round (ataxiaBasher_attack -> assembleAttack -> the Magi ladder) through the REAL send wrapper
-- (misc_scripts/031): the `basher` record names the pick, the rungs passed over with their reasons,
-- and what the wrapper let out; the stand's start, hold and end are recorded; and every send is the
-- same with the log on and off. Last in the file: it replaces `send` with the wrapper.
describe("the decision log: the Magi round and the stand", function()
  local rawSend = send
  ataxia_sendWrapped, ataxia_rawSend = nil, nil
  send = function(c) sent[#sent + 1] = tostring(c) end
  load(SCR .. "misc_scripts/031_Traits.lua")
  load(SCR .. "misc_scripts/034_Decision_Log.lua")
  local function logWorld(n, hp, on)
    world(n, hp)
    ataxiaTemp.traitGateSaid = true
    ataxia.settings.why = { on = on ~= false, file = false }
  end
  local function attack()
    sent = {}
    ataxiaBasher_attack()
    return table.concat(sent, "\n")
  end
  local function last(sys) return ataxiaWhy._records(function(r) return r.sys == sys end, 1)[1] end

  it("hellfumes at 70%: the same round with the log on and off; the record says why", function()
    logWorld(2, 70, false)
    mnemEvocationFire = true
    local off = attack()
    expect(ataxiaWhy._records()[1]).toBeNil()
    logWorld(2, 70, true)
    mnemEvocationFire = true
    local on = attack()
    expect(on).toBe(off)
    -- (In the full suite an earlier file's state can add a `consider`; the round's line is the last.)
    expect(sent[#sent]).toBe("queue addclearfull freestand stand;wield left staff569815;wield right shield45368;BRAGE;cast hellfumes")
    local r = last("basher")
    expect(r.pick).toBe("hellfumes")
    expect(r.pickWhy).toBe("the Evocation of Fire proc is ready, 2 denizens here")
    local skips = {}
    for i, name in ipairs(r.sn) do skips[name] = r.sw[i] end
    expect(skips.bloodboil).toBe("no heal or class cure due")
    expect(skips.erode).toBe("no denizen shield up")
    expect(skips.masteroffour).toBe("no Master of Four boon")
    expect(skips.quake).toBeNil() -- below the pick: never reached
    expect(skips.stormhammer).toBeNil()
    expect(has(r.sent, "queue addclearfull freestand stand;wield left staff569815;wield right shield45368;BRAGE;cast hellfumes")).toBe(true)
    expect(has(r.facts, "hp=70")).toBe(true)
  end)

  it("the proc on its clock: hellfumes is a skip with the seconds left, the staffcast the pick", function()
    logWorld(2, 70)
    mnemEvocationFire = true
    ataxiaTemp.evocationFireAt = clock - 18
    local on = attack()
    expect(has(on, "staff cast horripilation at 101")).toBe(true)
    local r = last("basher")
    expect(r.pick).toBe("horripilation")
    local skips = {}
    for i, name in ipairs(r.sn) do skips[name] = r.sw[i] end
    expect(skips.hellfumes).toBe("the proc's 30 s clock: 12 s left")
    expect(skips.kite).toBe("no kite")
    expect(skips.deepfreeze).toBe("no Winter's Heart boon")
    expect(skips["tower stormhammer"]).toBe("2 denizen(s) here, the line is 3")
    expect(skips.stormhammer).toBe("abshuse is off")
  end)

  it("the stand: its start, its cast as the basher's pick, the hold while one stands, its end", function()
    logWorld(1, 40)
    attack()
    local first = sent[#sent]
    expect(first).toBe("queue addclearfull freestand stand;wield left staff569815;wield right shield45368;cast reflection at me")
    expect(last("reflect").pick).toBe("stand")
    local b = last("basher")
    expect(b.pick).toBe("reflection")
    expect(has(b.sent, first)).toBe(true)
    deliver(CAST_FILE, CAST_LINE)
    expect(has(attack(), "addclearfull")).toBe(false)
    b = last("basher")
    expect(b.hold).toBe("the reflection stand: a reflection stands: no attack until a blow takes it")
    setHp(85)
    attack()
    local r = last("reflect")
    expect(r.pick).toBe("stop")
    expect(has(r.pickWhy, "health back to 85%")).toBe(true)
  end)

  it("a refusal at low health is a reflect hold; above the line nothing is recorded", function()
    logWorld(2, 70)
    ataxiaBasher_magiReflectHolds()
    expect(last("reflect")).toBeNil()
    logWorld(2, 40)
    ataxiaBasher_magiReflectHolds()
    expect(has(last("reflect").hold, "no stand: 2 denizens here")).toBe(true)
  end)

  it("a greater elemental is a reflect hold with its reason", function()
    logWorld(1, 40)
    ataxia.denizensHere = { ["101"] = "a greater earth elemental" }
    ataxiaBasher_magiReflectHolds()
    expect(has(last("reflect").hold, "no stand: a greater elemental is here: its attacks pass a reflection")).toBe(true)
  end)

  it("the stand with the log on and off: the same sends", function()
    local function run(on)
      logWorld(1, 40, on)
      local out = { attack() }
      deliver(CAST_FILE, CAST_LINE)
      out[#out + 1] = attack()
      deliver(WINK_FILE, WINK_LINE)
      out[#out + 1] = attack()
      return table.concat(out, "\n--\n")
    end
    expect(run(true)).toBe(run(false))
  end)

  send = rawSend
end)

end)

if K and K.active and K.active() then pcall(K.stop, "test end") end
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
