--- test_decision_log_stage2.lua -- the decision log, Stage 2 (docs/plans/decision-log.md): the
-- basher's shared decisions (basher/001: the danger reason, the flee, the affliction gate, the class
-- cure, the riders; genrunning/004: the tryAttack gates; genrunning/002: the target choice; can(x)/003:
-- the cure's reasons) and the swarm ladder (mnemosyne/009), and the kite's "not kiting" line
-- (mnemosyne/018: the Why tab, not the main window, while the log is on).
--
-- THE INVARIANT: a record call never changes a return value, a send or a state. Every case runs the
-- same round with the log off and on and compares what was sent and the state the round leaves.
-- Loads the REAL 034 and the REAL files above. One shared Lua state: every global this file creates
-- or replaces is restored at the end.

require("mock_mudlet")
local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"

-- Clock, timers (fired by hand), sends, echoes, the Why tab.
local clock = 1764345600
getEpoch = function() return clock end
local timers = {}
tempTimer = function(d, fn) timers[#timers + 1] = { d = d, fn = fn, live = true }; return #timers end
killTimer = function(id) if timers[id] then timers[id].live = false end end
local sent, echoes, tab = {}, {}, {}
send = function(c) sent[#sent + 1] = tostring(c) end
ataxiaEcho = function(m) echoes[#echoes + 1] = tostring(m) end
cecho = function(m) echoes[#echoes + 1] = tostring(m) end
echo = function(m) echoes[#echoes + 1] = tostring(m) end
expandAlias = function(a) sent[#sent + 1] = "ALIAS " .. tostring(a) end
getMudletHomeDir = function() return "/home/levi" end
ataxia_saveSettings = function() end
ataxiaVersion = "test"
local tabLine = ""
local con = {
  cecho = function(_, s) tabLine = tostring(s):gsub("<[%w_]+>", "") end,
  echo = function(_, s) tab[#tab + 1] = tabLine .. tostring(s):gsub("\n$", ""); tabLine = "" end,
}

local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function snapshot(t, keys)
  local out = {}
  for _, k in ipairs(keys) do out[#out + 1] = k .. "=" .. tostring(t[k]) end
  return table.concat(out, ",")
end

local ok, err = pcall(function()

-- ===========================================================================
-- PART A: the basher (basher/001, can(x)/003, genrunning/004, genrunning/002)
-- ===========================================================================
function get_Battlerage() end
function ataxiaBasher_canShield() return true end
function ataxia_paused() return false end
function ataxiagui_updateVitals() end
function ataxiaBasher_startFleeTimer() end
function ataxiaBasher_roomBashed() end
function tAttack() return "bash 1" end
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
function affed(what)
  local v = ataxia.afflictions[what:lower()]
  if v == nil or v == false then return false end
  if type(v) == "number" then return v > 0 end
  return true
end

ataxia = { settings = { separator = ";" }, vitals = {}, afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { targetList = {} }
ataxiaTemp = {}
ataxiaTables = {}
battleRage_Timers = {}
mmp = { paused = false, previousroom = 4242, speedWalkCounter = 0, pause = function() end }
target = 1
gmcp = {
  Room = { Info = { area = "the Western Ithmia", num = 5000, exits = { n = 1 } } },
  Char = { Status = { class = "Serpent", level = "80 " }, Vitals = { eq = "1", bal = "1" } },
  IRE = { Target = { Info = {} } },
}

for _, f in ipairs({
  SCR .. "misc_scripts/034_Decision_Log.lua",
  SCR .. "basher/001_Bashing_Functions.lua",
  SCR .. "can(x)/003_Lock_breakers.lua",
  SCR .. "genrunning/004_Autobashing_Functions.lua",
  SCR .. "genrunning/002_search_targets.lua",
}) do
  local okL, errL = pcall(dofile, f)
  if not okL then error("Failed to load " .. f .. ": " .. tostring(errL), 0) end
end
do -- the real pool of curable afflictions, cut out of 008 (as test_bash_class_cure does)
  local fh = assert(io.open(SCR .. "affliction_tracking_core/008_V3_Integration.lua", "r"))
  local src = fh:read("*a")
  fh:close()
  assert(loadstring(assert(src:match("(treeCurableAffsV3 = %b{})"))))()
end
ataxiaBasher_bashingFuncs = setmetatable({}, { __index = function() return "tAttack" end })
local W = ataxiaWhy

local function world(opts)
  opts = opts or {}
  mock.reset()
  clock = opts.clock or (clock + 100) -- past every cooldown and throttle window
  timers, sent, echoes, tab = {}, {}, {}, {}
  ataxia.settings = { separator = ";", why = { on = opts.log ~= false, file = false } }
  ataxia.vitals = { hpp = opts.hp or 90, mp = opts.mp or 5000, bal = true, eq = true }
  ataxia.afflictions = opts.affs or {}
  ataxia.defences = {}
  ataxia.denizensHere = opts.den or { ["101"] = "a rat" }
  ataxia.mnemosyne = nil
  ataxiaTemp = { class = opts.class or "Serpent" }
  ataxiaTables = {}
  ataxiaBasher.enabled, ataxiaBasher.paused, ataxiaBasher.manual = true, nil, opts.manual
  ataxiaBasher.inMnemosyne = nil
  ataxiaBasher.fleeFromPlayers = nil
  ataxiaBasher.targetList = { ["the Western Ithmia"] = { "a rat", "a snake" } }
  ataxiaBasher_atk, ataxiaBasher_atkTimer, ataxiaBasher_skipRoom = false, nil, nil
  ataxiaBasher_cmdCount, ataxiaBasher_cmdWindowStart = 0, clock
  found_target = opts.found ~= false
  -- An earlier file's name would make the resistance recon send `consider` once (it records the
  -- attempt), so the second run of a pair would differ for a reason that is not the log's.
  secondTarget = nil
  attemptedLockBreak, sent_diagnose = nil, nil
  mmp.paused, mmp.previousroom = false, 4242
  gmcp.Char.Status.class = opts.class or "Serpent"
  gmcp.Room.Info.area = "the Western Ithmia"
  ataxiagui = { Chat = { Whycenter = con } }
  W.state() -- the full shape of ataxiaTemp.why
end
local function last(sys) return W._records(function(r) return r.sys == sys end, 1)[1] end
local function skips(r)
  local out = {}
  for i, n in ipairs(r and r.sn or {}) do out[n] = r.sw[i] end
  return out
end
-- The same round twice, log off then on: the sends and the named state must match.
local function both(opts, run, keys)
  local o = {}
  for k, v in pairs(opts or {}) do o[k] = v end
  o.log, o.clock = false, clock + 100 -- the same clock for both runs: the state holds stamps
  world(o)
  run()
  local offSent, offState = table.concat(sent, "\n"), snapshot(ataxiaTemp, keys or {})
  local offRec = W._records()[1]
  o.log = true
  world(o)
  run()
  return offSent, table.concat(sent, "\n"), offState, snapshot(ataxiaTemp, keys or {}), offRec
end

describe("stage 2: the danger level's reason (basher/001)", function()
  it("returns the same level, and a reason at each branch", function()
    local cases = {
      { { hp = 20 }, "flee" },
      { { hp = 35 }, "shield" },
      { { hp = 90 }, "attack" },
      { { hp = 90, affs = { aeon = true } }, "wait" },
    }
    for _, c in ipairs(cases) do
      world(c[1])
      local lvl, why = ataxiaBasher_dangerLevel()
      expect(lvl).toBe(c[2])
      expect(type(why)).toBe("string")
    end
    world({ hp = 90 })
    ataxiaTemp.bashFlee = true
    local lvl, why = ataxiaBasher_dangerLevel()
    expect(lvl).toBe("wait")
    expect(why).toBe("a flee is under way (waiting for 100% health)")
  end)

  it("a reason with numbers is formatted only while a frame is open", function()
    world({ hp = 35 })
    local _, off = ataxiaBasher_dangerLevel()
    expect(off).toBe("health %s%% at or under the shield line %s%%") -- the bare pattern, no string built
    W.open("t")
    local _, on = ataxiaBasher_dangerLevel()
    W.close("t")
    expect(on).toBe("health 35% at or under the shield line 40%")
  end)

  it("the flee: the round's pick carries the reason; the route is a danger record; log on = log off", function()
    local offSent, onSent, offSt, onSt, offRec = both({ hp = 20 }, function() ataxiaBasher_attack() end,
      { "bashFlee", "fleeOriginRoom" })
    expect(offRec).toBeNil()
    expect(onSent).toBe(offSent)
    expect(onSt).toBe(offSt)
    expect(has(onSent, "ALIAS goto 4242")).toBe(true)
    local b = last("basher")
    expect(b.pick).toBe("flee")
    expect(b.pickWhy).toBe("the danger level says flee: health 20% at or under the flee line 25%")
    local d = last("danger")
    expect(d.pick).toBe("flee: previous room")
    expect(d.pickWhy).toBe("no safe room for this area; back to v4242")
  end)

  it("the shield: the danger reason and the helper's own word", function()
    local offSent, onSent = both({ hp = 35 }, function() ataxiaBasher_attack() end)
    expect(onSent).toBe(offSent)
    local b = last("basher")
    expect(b.pick).toBe("shield")
    expect(b.pickWhy).toBe("the danger level says shield: health 35% at or under the shield line 40% (the shield is queued)")
  end)
end)

describe("stage 2: assembleAttack (basher/001)", function()
  it("THE SILENT GATE: an afflicted round that sends nothing now says which affliction", function()
    local offSent, onSent = both({ hp = 90, affs = { webbed = true } }, function() ataxiaBasher_attack() end)
    expect(offSent).toBe("")
    expect(onSent).toBe("")
    local b = last("basher")
    expect(b.hold).toBe("gated: webbed")
    expect(b.pick).toBeNil()
  end)

  it("a plain round: the sends are the same, nothing is held, the sent text is the wrapper's to fill", function()
    local offSent, onSent = both({ hp = 90 }, function() ataxiaBasher_attack() end)
    expect(onSent).toBe(offSent)
    expect(has(onSent, "queue addclearfull freestand stand;bash 1")).toBe(true)
    expect(last("basher").hold).toBe("nothing was sent and no reason was given") -- no wrapper loaded here
  end)

  it("the class cure at 3 afflictions is the round's pick; the same cure round goes out", function()
    local THREE = { slickness = true, clumsiness = true, nausea = true }
    local offSent, onSent, offSt, onSt = both({ hp = 90, affs = THREE }, function() ataxiaBasher_attack() end,
      { "loadCureSince", "loadCureBackoffUntil" })
    expect(onSent).toBe(offSent)
    expect(onSt).toBe(offSt)
    expect(has(onSent, "queue addclearfull freestand stand;shrugging")).toBe(true)
    local b = last("basher")
    expect(b.pick).toBe("class cure")
    expect(b.pickWhy).toBe("3 curable afflictions: shrugging takes the round")
    local c = last("cure")
    expect(c.pick).toBe("shrugging")
    expect(has(c.pickWhy, "3 afflictions a random cure can take")).toBe(true)
  end)

  it("a cure that was wanted and refused is a skip with its reason; the round attacks", function()
    local THREE = { slickness = true, clumsiness = true, nausea = true }
    local offSent, onSent = both({ hp = 90, affs = THREE, class = "Alchemist", mp = 100 },
      function() ataxiaBasher_attack() end)
    expect(onSent).toBe(offSent)
    expect(has(onSent, "bash 1")).toBe(true)
    expect(skips(last("basher"))["class cure"]).toBe("under 200 mana")
  end)

  it("below 3 afflictions the cure is not a skip (no cure was wanted)", function()
    world({ hp = 90, affs = { slickness = true } })
    ataxiaBasher_attack()
    expect(skips(last("basher"))["class cure"]).toBeNil()
    local cmd, why = ataxia_loadCureCommand()
    expect(cmd).toBeNil()
    expect(why).toBeNil()
  end)
end)

describe("stage 2: the tryAttack gates (genrunning/004), the [DBG] echoes gone", function()
  it("a hard affliction is a basher hold naming it; the same false comes back", function()
    world({ affs = { webbed = true } })
    ataxiaBasher_debug = true -- the old hidden switch: it no longer prints anything
    expect(ataxiaBasher_tryAttack()).toBe(false)
    ataxiaBasher_debug = nil
    expect(last("basher").hold).toBe("afflicted: webbed (no action is possible)")
    for _, e in ipairs(echoes) do expect(has(e, "[DBG]")).toBe(false) end
  end)

  it("no target: the hold, and the same move on to the next room with the log on and off", function()
    local offSent, onSent = both({ found = false }, function()
      mmp.paused = true
      expect(ataxiaBasher_tryAttack()).toBe(false)
    end)
    expect(onSent).toBe(offSent)
    expect(onSent).toBe(" ")
    expect(last("basher").hold).toBe("no target here: on to the next room")
  end)

  it("the re-queue cooldown between two rounds makes no record; a stuck flag does", function()
    world({})
    ataxiaBasher_atk, ataxiaBasher_atkTimer = true, 7
    expect(ataxiaBasher_tryAttack()).toBe(false)
    expect(last("basher")).toBeNil()
    ataxiaBasher_atkTimer = nil
    expect(ataxiaBasher_tryAttack()).toBe(false)
    expect(last("basher").hold).toBe("the re-queue flag is stuck (no timer to clear it)")
  end)
end)

describe("stage 2: the target choice (genrunning/002)", function()
  it("one record per change of target, with the rank and the denizens off the list", function()
    world({ den = { ["202"] = "a snake", ["303"] = "a wandering merchant" } })
    target = 999
    search_targets()
    expect(target).toBe(202)
    local r = last("target")
    expect(r.pick).toBe("a snake")
    expect(r.pickWhy).toBe("rank 2 on the target list of the Western Ithmia (#202); the old target 999 is gone")
    expect(skips(r)["a wandering merchant"]).toBe("not on the target list")
    local n = #W._records()
    search_targets() -- the target is still here: no new choice, no record
    expect(#W._records()).toBe(n)
  end)

  it("the same target and the same sends with the log off", function()
    local offSent, onSent = both({ den = { ["202"] = "a snake" } }, function()
      target = 999
      search_targets()
    end)
    expect(onSent).toBe(offSent)
    expect(target).toBe(202)
  end)
end)

describe("stage 2: the Why tab", function()
  it("prints one line per new record (two examples kept for the report)", function()
    world({ hp = 20 })
    ataxiaBasher_attack()
    local lines = {}
    for _, l in ipairs(tab) do lines[#lines + 1] = l end
    world({ affs = { webbed = true } })
    ataxiaBasher_attack()
    for _, l in ipairs(tab) do lines[#lines + 1] = l end
    local all = table.concat(lines, "\n")
    expect(has(all, "basher   flee <- the danger level says flee: health 20% at or under the flee line 25%")).toBe(true)
    expect(has(all, "danger   flee: previous room <- no safe room for this area; back to v4242")).toBe(true)
    expect(has(all, "basher   HOLD <- gated: webbed")).toBe(true)
    _G.__whyStage2Example = all
  end)
end)

-- ===========================================================================
-- PART B: the swarm ladder (mnemosyne/009) and the kite's line (mnemosyne/018)
-- ===========================================================================
-- Nothing from Part A may answer for the swarm here.
ataxiaBasher_safeStandBegin, ataxiaBasher_magiReflectHolds, ataxiaBasher_isDamageRateExtreme = nil, nil, nil

local cfg = { swarm = { enabled = true, threshold = 3 } }
local MAP = { current = 200, rooms = {} }
local LONG = { n = "north", s = "south", e = "east", w = "west", d = "down", u = "up" }
local SHORT = {}
for s, l in pairs(LONG) do SHORT[l] = s end
MAP.OPPOSITE = { north = "south", south = "north", east = "west", west = "east", up = "down", down = "up" }
MAP.OFFSETS = { north = { 0, 1 }, south = { 0, -1 }, east = { 1, 0 }, west = { -1, 0 } }
function MAP.normDir(d) return LONG[d] or (SHORT[d] and d) or nil end
function MAP.shortDir(d) return SHORT[d] or d end
local mobs = 4
ataxia.mnemosyne = {
  map = MAP, run = { ripple = 1 },
  explore = { on = true, fromRoom = 100, fromDir = "n", lavaRooms = {}, lavaEdges = {} },
  _navRefusal = function() return nil end,
  roomIsLava = function() return false end,
  edgeIsLava = function() return false end,
  _cfg = function() return cfg end,
  _roomHasDenizens = function() return mobs > 0 end,
  _denizenCount = function() return mobs end,
  _scheduleTick = function() end,
  _tacticalArm = function() end,
  _disarmMove = function() end,
  _exploreEcho = function(m) echoes[#echoes + 1] = tostring(m) end,
  echo = function() end,
}
local MNEM = ataxia.mnemosyne
for _, f in ipairs({ SCR .. "ataxia/003_Queueing_Related.lua", SCR .. "mnemosyne/009_Swarm_Tactics.lua",
    SCR .. "mnemosyne/018_Magi_Kite.lua" }) do
  local okL, errL = pcall(dofile, f)
  if not okL then error("Failed to load " .. f .. ": " .. tostring(errL), 0) end
end
local S = MNEM.swarm
local K = MNEM.magiKite

local function swarmWorld(opts)
  opts = opts or {}
  world({ hp = opts.hp or 100, log = opts.log, clock = opts.clock })
  ataxia.mnemosyne = MNEM
  S.onRipple()
  sent, echoes = {}, {} -- the ripple's reset may flush the queue (`cq all`): not the case's send
  S.state, S.pursuedAt, S.retreatSpentAt, S._retreat, S._said = "idle", nil, nil, nil, nil
  S._lastEmergencyAt, S._fled, S._escapeNo, S.flying = nil, nil, nil, nil
  S.noTactics, S.pulls, S.entrySnap, S.wallRaised = {}, {}, {}, {}
  mobs = opts.mobs or 4
  MAP.current = 200
  MAP.rooms = { [100] = { visited = true, exits = { north = 200 } }, [200] = { visited = true, exits = { south = 100 } } }
  MNEM.explore.on, MNEM.explore.fromRoom, MNEM.explore.fromDir = true, 100, opts.fromDir or "n"
  cfg.swarm = { enabled = true, threshold = 3 }
  ataxiaBasher.manual = true
  gmcp.Room.Info.details = opts.indoors and { "indoors" } or {}
  mnemRollHide, mnemTerrorSkies = false, false
end
local function swarmBoth(opts, run)
  local o = {}
  for k, v in pairs(opts or {}) do o[k] = v end
  o.log, o.clock = false, clock + 100
  swarmWorld(o)
  local offRet = run()
  local offSent = table.concat(sent, "\n")
  local offSt = snapshot(S, { "state", "mode" }) .. snapshot(ataxiaTemp, { "swarmHold", "swarmPullDir", "escapeMode" })
    .. tostring(S.noTactics[200])
  local offRec = W._records()[1]
  o.log = true
  swarmWorld(o)
  local onRet = run()
  local onSt = snapshot(S, { "state", "mode" }) .. snapshot(ataxiaTemp, { "swarmHold", "swarmPullDir", "escapeMode" })
    .. tostring(S.noTactics[200])
  expect(offRec).toBeNil()
  expect(tostring(onRet)).toBe(tostring(offRet))
  expect(table.concat(sent, "\n")).toBe(offSent)
  expect(onSt).toBe(offSt)
end

describe("stage 2: the swarm ladder (mnemosyne/009)", function()
  it("a pull: the choice and its reason, tags removed; the same pull goes out", function()
    swarmBoth({ mobs = 4 }, function() return S.onTick() end)
    local r = last("swarm")
    expect(r.pick).toBe("pull")
    expect(has(r.pickWhy, "4 denizens (>= 3) -- hit once and pull back (1/3).")).toBe(true)
    expect(has(r.pickWhy, "<")).toBe(false)
  end)

  it("no valid pull route: a hold that names the pull it refused", function()
    swarmBoth({ mobs = 4, fromDir = "d" }, function() return S.onTick() end)
    local r = last("swarm")
    expect(r.hold).toBe("4 denizens but no valid pull route -- fighting in place.")
    expect(skips(r).pull).toBe("not taken")
  end)

  it("a followed swarm: every tick is counted, the echo is still once per 5 s", function()
    swarmWorld({ mobs = 4 })
    S.pursuedAt = clock
    S.onTick()
    S.onTick()
    local r = last("swarm")
    expect(has(r.hold, "and this swarm follows -- no pull, fighting in place.")).toBe(true)
    expect(r.n).toBe(2)
    local said = 0
    for _, e in ipairs(echoes) do if has(e, "this swarm follows") then said = said + 1 end end
    expect(said).toBe(1)
  end)

  it("low health, the one retreat spent: the refusal is a hold of the escape", function()
    swarmBoth({ hp = 20, indoors = true }, function()
      S.retreatSpentAt = clock
      return S.onVitals()
    end)
    local r = last("swarm")
    expect(has(r.hold, "LOW HP -- 20% -- NOT leaving: we already left one room")).toBe(true)
    expect(skips(r).escape).toBe("not taken")
  end)

  it("a tactical move: the verb is the pick and the echo its reason; the same move goes out", function()
    swarmBoth({ hp = 30, indoors = true }, function()
      return S._tacticalGo("s", "<indian_red>LOW HP (30%)<reset> -- retreating to recover")
    end)
    local r = last("swarm")
    expect(r.pick).toBe(S.moveVerb("s"))
    expect(r.pickWhy).toBe("LOW HP (30%) -- retreating to recover -> s.")
  end)
end)

describe("stage 2: the kite's 'not kiting' line (plan deviation 6)", function()
  -- A Magi in the tower below the escape line while a recovery owns the room: K.wanted refuses with a
  -- reason it says (its third value), the refusal the old code printed in the main window.
  local function refusing(log)
    swarmWorld({ hp = 20, log = log })
    gmcp.Char.Status.class = "Magi"
    ataxiaBasher.inMnemosyne = true
    S.state = "recovering"
    ataxiaTemp.magiKiteSaid, ataxiaTemp.magiKiteSaidAt = nil, nil
  end
  local function mainSaid()
    for _, e in ipairs(echoes) do if has(e, "not kiting") then return true end end
    return false
  end
  it("log on: the reason goes to the Why tab only; log off: to the main window, as before", function()
    refusing(true)
    local okW, why, say = K.wanted(20)
    expect(okW).toBe(false)
    expect(why).toBe("a recovery owns it")
    expect(say).toBe(true)
    expect(K.tryStart(20)).toBe(false)
    expect(mainSaid()).toBe(false)
    local inTab = false
    for _, l in ipairs(tab) do if has(l, "kite     HOLD <- not kiting: a recovery owns it") then inTab = true end end
    expect(inTab).toBe(true)
    refusing(false)
    expect(K.tryStart(20)).toBe(false)
    expect(mainSaid()).toBe(true)
    expect(#tab).toBe(0)
  end)
end)

end)
if not ok then
  it("decision log stage 2 suite loads", function() error(err, 0) end)
end

local example = _G.__whyStage2Example
-- Restore the shared Lua state.
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if example and os.getenv("WHY_STAGE2_SHOW") then print(example) end
