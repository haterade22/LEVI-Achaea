--- test_bash_alias_round.lua -- the bash round as one server alias, stage A (docs/plans/alias-bash-round.md).
--
-- The basher's round went out as `queue addclearfull freestand stand;<round>`, and Mudlet splits the `;`:
-- only `stand` was queued and the rest went raw (kb/mechanics/balance-and-queueing.md, CONFLICTS #53).
-- Stage A sends the round as `setalias lvbash stand/<round>` when its text changed, and `queue add free
-- lvbash` when no entry of ours waits. It is behind `ataxia.settings.bashDelivery[class]`, nil = raw.
--
-- REAL code: ataxia/003 (the shim), misc_scripts/031 (the send wrapper), basher/001 (the round),
-- genrunning/004 (tryAttack), misc_scripts/001 (queue_Scan), mnemosyne/009 (S.decorate), and the real
-- triggers clean-up/001 (the run line), general/003 (queue full), 001 (a held command) and 800 (the
-- gag). Every global these create or change is restored at the end (one shared Lua state).

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local TL = dofile("src_new/tests/trigger_lib.lua")

local ROOT = "src_new/"
local SCR = ROOT .. "scripts/levi_ataxia/levi/ataxia/"
local TRIG = ROOT .. "triggers/levi_ataxia/for_levi/leviticus/"
local RAN_TRIG = TRIG .. "clean-up/001_Queue_Scanning.lua"
local FULL_TRIG = TRIG .. "general/003_Clear_Queue.lua"
local HELD_TRIG = TRIG .. "001_QUEUE_COLOR_BALANCE.lua"
local CLEARED_TRIG = TRIG .. "clean-up/016_Bash_Queue_Cleared.lua"
local FLOOD_TRIG = TRIG .. "magi_offense_tracking/030_Flood_Cast.lua"
local GUST_TRIG = TRIG .. "magi_offense_tracking/036_Gust_Cast.lua"
local GAG_TRIG = TRIG .. "800_Gag_Round_Alias.lua"
local CMD_ALIAS = ROOT .. "aliases/levi_ataxia/for_levi/levi_062424/configs/039_Bash_Round.lua"

local function read(p) local f = assert(io.open(p, "r")); local s = f:read("*a"); f:close(); return s end
local function body(p) return assert((loadstring or load)(read(p):match("%]%]%-%-\r?\n(.*)$"), p)) end

local now = 5000
getEpoch = function() return now end
cecho, decho = function() end, function() end
local echoed = {}
ataxiaEcho = function(s) echoed[#echoed + 1] = tostring(s) end
local timers = 0
local timerList, killedTimers = {}, {}
tempTimer = function(t, fn) timers = timers + 1; timerList[#timerList + 1] = { id = timers, t = t, fn = fn }; return timers end
killTimer = function(id) killedTimers[#killedTimers + 1] = id end
sendGMCP = function() end
local saves = 0
ataxia_saveSettings = function() saves = saves + 1 end
get_Battlerage = function() end
deleteFull, deleteLine, enableTrigger, disableTrigger = function() end, function() end, function() end, function() end
selectCurrentLine, fg, resetFormat = function() end, function() end, function() end
ataxia_isClass = function(c) return type(c) == "string" and c:lower() == gmcp.Char.Status.class:lower() end
ataxia_paused = function() return false end
local savedContains = table.contains
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
-- The real contract of affed (004_Aff_gains_losses).
function affed(what)
  local v = ataxia.afflictions[what:lower()]
  if v == nil or v == false then return false end
  if type(v) == "number" then return v > 0 end
  return true
end
local rows = {}
ataxia_decision = function(sys, act, why) rows[#rows + 1] = { sys = sys, act = act, why = tostring(why) } end
ataxiaWhy = setmetatable({ on = function() return true end, live = function() return false end },
  { __index = function() return function() end end })

-- Capture the event handlers the files register, by event and by the file that registered them.
local handlers, loading = {}, nil
registerAnonymousEventHandler = function(ev, fn)
  handlers[ev] = handlers[ev] or {}
  table.insert(handlers[ev], { fn = fn, file = loading })
  return #handlers[ev]
end
killAnonymousEventHandler = function() end
-- Only the handlers ataxia/003 registered: another file's handler for the same event sends its own lines.
local function fireOurs(ev, ...)
  local n = 0
  for _, h in ipairs(handlers[ev] or {}) do
    if h.file and h.file:find("003_Queueing_Related", 1, true) then
      local fn = type(h.fn) == "string" and _G[h.fn] or h.fn
      fn(ev, ...)
      n = n + 1
    end
  end
  assert(n == 1, "ataxia/003 registered " .. n .. " handlers for " .. ev)
end

-- The swarm needs a map and a config (mnemosyne/009), as test_hit_and_run_2026_12_01.lua builds them.
local MAP = {
  current = 200, rooms = {},
  OFFSETS = { north = {0,1}, south = {0,-1}, east = {1,0}, west = {-1,0} },
  OPPOSITE = { north = "south", south = "north", east = "west", west = "east", up = "down", down = "up" },
}
function MAP.normDir(d) return d end
function MAP.shortDir(d) return d end

gmcp = { Room = { Info = { area = "", num = 200, details = {} } },
         Char = { Status = { class = "Runewarden", level = "80 " }, Vitals = { bal = "1", eq = "1" }, Defences = {} },
         IRE = { Target = { Info = {} } } }
ataxia = { settings = { separator = ";" }, vitals = {}, afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true }
ataxiaTemp = {}
ataxiaTables = {}
battleRage_Timers = {}
bashStats = {}
mmp = { speedWalkCounter = 0, paused = false }
target = 1

local cfg = { swarm = { enabled = true, threshold = 3 } }
ataxia.mnemosyne = {
  map = MAP, run = { ripple = 30 },
  explore = { on = false, lavaRooms = {}, lavaEdges = {} },
  _navRefusal = function() return nil end,
  _cfg = function() return cfg end,
  _roomHasDenizens = function() return true end,
  _denizenCount = function() return 1 end,
  _scheduleTick = function() end,
  _tacticalArm = function() end,
  _disarmMove = function() end,
  _exploreEcho = function() end,
  echo = function() end,
  runHasAffix = function() return false end,
  roomIsLava = function() return false end,
  edgeIsLava = function() return false end,
}

-- The wrapper wraps what `send` is when 031 loads. An earlier file may have left a wrapper flag set.
ataxia_sendWrapped, ataxia_rawSend = nil, nil
send = mock.send

for _, f in ipairs({ SCR .. "ataxia/003_Queueing_Related.lua", SCR .. "misc_scripts/031_Traits.lua",
                     SCR .. "basher/001_Bashing_Functions.lua", SCR .. "genrunning/004_Autobashing_Functions.lua",
                     SCR .. "misc_scripts/001_Queue_Scanning.lua", SCR .. "mnemosyne/009_Swarm_Tactics.lua" }) do
  loading = f
  local ok, err = pcall(dofile, f)
  loading = nil
  if not ok then error("Failed to load " .. f .. ": " .. tostring(err)) end
end
local S = ataxia.mnemosyne.swarm

-- The class round is one command we choose; the danger level says attack. Restored at the end with the rest.
local attackCmd = "kill 1"
tAttack = function() return attackCmd end
ataxiaBasher_bashingFuncs = setmetatable({}, { __index = function() return "tAttack" end })
ataxiaBasher_dangerLevel = function() return "attack", "test" end
ataxiaBasher_checkPlayerFlee = function() return false end
ataxiaBasher_throttleCheck = function() return true end

local function IDLE() return "setalias lvbash " .. tostring(ataxiaBasher_BASH_IDLE_BODY) end

-- A Runewarden with the flag as given (nil = never set), balance and equilibrium up, nothing queued.
local function fresh(flag)
  ataxia.settings = { separator = ";", bashDelivery = flag and { runewarden = flag } or nil }
  ataxia.vitals = { bal = true, eq = true, hpp = 100, mp = 5000 }
  ataxia.afflictions = {}
  ataxia.defences = {}
  ataxia.denizensHere = {}
  ataxiaBasher = { enabled = true, targetList = {} }
  ataxiaTemp = {}
  gmcp.Char.Status.class = "Runewarden"
  target = 1
  found_target = true
  attackCmd = "kill 1"
  ataxiaBasher_atk, ataxiaBasher_atkTimer = false, nil
  ataxiaBasher_skipRoom = nil
  S.state, S.swarmRoom, S.backShort, S.mode, S._hitRun = "idle", nil, nil, nil, nil
  MAP.current = 200
  now = 5000
  echoed, rows, saves = {}, {}, 0
  timerList, killedTimers = {}, {}
  mock.reset()
end

-- The exact lines that reached Mudlet's own send, and the argument after each, without the mock's split.
local function rawCalls(fn)
  local calls, saved = {}, ataxia_rawSend
  ataxia_rawSend = function(cmd, echo) calls[#calls + 1] = { cmd = cmd, echo = echo } end
  local ok, err = pcall(fn)
  ataxia_rawSend = saved
  if not ok then error(err, 0) end
  return calls
end
local function lines(calls)
  local out = {}
  for i, c in ipairs(calls) do out[i] = c.cmd end
  return out
end
local function same(list, want)
  local a, b = table.concat(list, " | "), table.concat(want, " | ")
  if a ~= b then error("sent: [" .. a .. "]\nwant: [" .. b .. "]", 2) end
end
local function round() return lines(rawCalls(function() ataxiaBasher_assembleAttack() end)) end
local function count(list, want)
  local n = 0
  for _, l in ipairs(list) do if l == want then n = n + 1 end end
  return n
end

-- Drive a real trigger's body with Mudlet's `matches` for this line.
local function runTrigger(path, text)
  local m = TL.captures(TL.patterns(path), text)
  assert(m, path .. " does not take: " .. text)
  matches, line = m, text
  return lines(rawCalls(function() body(path)() end))
end

-- Modelled on kb/raw/logs/ours/2026-11-02_122916_Antoninus.log:1955 ("[System]: Running queued free command: LVFREE",
-- kb/mechanics/balance-and-queueing.md:223); no LVBASH run line is captured yet (docs/plans/alias-bash-round.md, line 1).
local RAN = "[System]: Running queued free command: LVBASH"
local RAW_ROUND = "queue addclearfull freestand stand;kill 1"

-- A pull is armed: the next round's hit carries the step out (mnemosyne/009 S.decorate).
local function armPull()
  ataxiaTemp.swarmPullDir = "s"
  S.state, S.swarmRoom, S.backShort, S.mode = "pulling", 200, "s", "pull"
  MAP.current = 200
end

describe("flag_off_byte_identical", function()
  local function untouched(flag)
    fresh(flag)
    local calls = rawCalls(function() ataxiaBasher_assembleAttack() end)
    expect(#calls).toBe(1)
    expect(calls[1].cmd).toBe(RAW_ROUND)
    expect(calls[1].echo).toBeNil()
    -- A hold sends nothing.
    ataxiaTemp.escapeMode = true
    expect(#rawCalls(function() ataxiaBasher_attack() end)).toBe(0)
    ataxiaTemp.escapeMode = nil
    ataxiaBasher.paused = true
    expect(#rawCalls(function() ataxiaBasher_tryAttack() end)).toBe(0)
    ataxiaBasher.paused = nil
    -- The run line, queue full, the basher off and a target change: as before.
    same(runTrigger(RAN_TRIG, RAN), {})
    same(runTrigger(FULL_TRIG, "[System]: Your queue is full."), { "queue clear free", "queue clear freestand" })
    expect(#rawCalls(function() fireOurs("basher disabled") end)).toBe(0)
    expect(#rawCalls(function() fireOurs("changed target") end)).toBe(0)
    -- The pull keeps its old line.
    armPull()
    same(round(), { "setalias lvmove stand/s", "queue addclearfull freestand stand;kill 1;queue addclear free lvmove" })
    expect(ataxiaTemp.bashSend).toBeNil()
    expect(ataxiaTemp.roundSend).toBeNil()
  end
  it("the flag was never set", function() untouched(nil) end)
  it("the flag says raw", function() untouched("raw") end)
end)

describe("the alias path", function()
  it("first_round_setalias_then_add", function()
    fresh("alias")
    local calls = rawCalls(function() ataxiaBasher_assembleAttack() end)
    expect(#calls).toBe(2)
    expect(calls[1].cmd).toBe("setalias lvbash stand/kill 1")
    expect(calls[1].echo).toBe(false)
    expect(calls[2].cmd).toBe("queue add free lvbash")
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
  end)

  it("same_text_sends_nothing_x5", function()
    fresh("alias")
    round()
    ataxia.vitals.bal = false -- the entry waits for the balance, as after a swing (else the watchdog speaks at 1.5 s)
    for _ = 1, 5 do
      now = now + 0.3
      same(round(), {})
    end
  end)

  it("changed_text_setalias_only", function()
    fresh("alias")
    round()
    attackCmd = "kill 2"
    same(round(), { "setalias lvbash stand/kill 2" })
  end)

  it("run_line_requeues_once: the trigger sends nothing, the next rebuild queues once", function()
    fresh("alias")
    round()
    same(runTrigger(RAN_TRIG, RAN), {})
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
    local all = {}
    for _ = 1, 5 do
      now = now + 0.3
      for _, l in ipairs(round()) do all[#all + 1] = l end
    end
    same(all, { "queue add free lvbash" })
  end)

  it("clears_reset_flag: each line that empties the free queue, and none that does not", function()
    local CLEARS = { "cq all", "clearqueue all", "clearqueue free", "queue clear free", "CQ ALL",
      "queue addclearfull freestand touch tree", "queue addclear free butcher 5 for reagent", "cq all;point wand at me" }
    for _, l in ipairs(CLEARS) do
      fresh("alias")
      round()
      send(l)
      expect(ataxiaTemp.bashSend.queued).toBeFalse()
      same(round(), { "queue add free lvbash" })
    end
    local KEEPS = { "queue addclear eq cast bloodboil", "queue add free lvmove", "queue addclear freestand touch shield",
      "clearqueue eq", "queue add free lvbash", "settarget 1" }
    for _, l in ipairs(KEEPS) do
      fresh("alias")
      round()
      send(l)
      expect(ataxiaTemp.bashSend.queued).toBeTrue()
      same(round(), {})
    end
  end)

  it("holds_write_idle_no_requeue: an attack() hold, then a tryAttack hold", function()
    fresh("alias")
    round()
    ataxiaTemp.escapeMode = true
    same(lines(rawCalls(function() ataxiaBasher_attack() end)), { IDLE() })
    for _ = 1, 5 do
      now = now + 0.3
      same(lines(rawCalls(function() ataxiaBasher_attack() end)), {})
    end
    expect(ataxiaTemp.bashSend.idleWhy).toContain("escape mode")
    fresh("alias")
    round()
    ataxiaBasher.paused = true
    same(lines(rawCalls(function() ataxiaBasher_tryAttack() end)), { IDLE() })
    fresh("alias")
    round()
    ataxiaTemp.phialHold = true
    same(lines(rawCalls(function() ataxiaBasher_tryAttack() end)), { IDLE() })
  end)

  it("a hold while a pull's hit waits keeps the body: the hit carries the step out", function()
    fresh("alias")
    armPull()
    round()
    expect(ataxiaTemp.swarmHold).toBeTrue()
    same(lines(rawCalls(function() ataxiaBasher_attack() end)), {})
    same(lines(rawCalls(function() ataxiaBasher_tryAttack() end)), {})
    -- The hit ran: the next hold writes the idle body.
    runTrigger(RAN_TRIG, RAN)
    same(lines(rawCalls(function() ataxiaBasher_attack() end)), { IDLE() })
  end)

  it("disable_idles: the basher off and `aconfig bashround raw`, each guarded", function()
    fresh("alias")
    round()
    same(lines(rawCalls(function() fireOurs("basher disabled") end)), { IDLE(), "clearqueue free" })
    expect(ataxiaTemp.bashSend).toBeNil()
    same(lines(rawCalls(function() fireOurs("basher disabled") end)), {})
    fresh("alias")
    round()
    matches = { "aconfig bashround raw", "raw" }
    same(lines(rawCalls(function() body(CMD_ALIAS)() end)), { IDLE(), "clearqueue free" })
    expect(ataxia.settings.bashDelivery.runewarden).toBe("raw")
    expect(saves).toBe(1)
    same(round(), { RAW_ROUND })
    matches = { "aconfig bashround alias", "alias" }
    body(CMD_ALIAS)()
    expect(ataxia.settings.bashDelivery.runewarden).toBe("alias")
    same(round(), { "setalias lvbash stand/kill 1", "queue add free lvbash" })
  end)

  it("pull_uses_queue_add_lvmove: after lvbash, never inside the body", function()
    fresh("alias")
    armPull()
    same(round(), { "setalias lvmove stand/s", "setalias lvbash stand/kill 1", "queue add free lvbash",
      "queue add free lvmove" })
    -- With lvbash already queued, the step out still goes after it.
    fresh("alias")
    round()
    armPull()
    same(round(), { "setalias lvmove stand/s", "queue add free lvmove" })
  end)

  it("lvbash_not_a_move: the prone shield hold drops our queue line and goes on", function()
    fresh("alias")
    expect(ataxia_CHAIN_ALIASES.lvbash).toBeNil()
    ataxia.afflictions.prone = true
    ataxia_proneShieldHoldStart("test")
    same(lines(rawCalls(function() send("queue add free lvbash") end)), {})
    expect(ataxiaTemp.proneShieldHold ~= nil).toBeTrue()
    -- The round itself queues nothing while the hold runs.
    same(round(), { "setalias lvbash stand/kill 1" })
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
    expect(ataxiaTemp.proneShieldHold ~= nil).toBeTrue()
  end)

  it("trait_filter_on_body: ASSESS without the trait never reaches the alias", function()
    fresh("alias")
    ataxia.settings.traits = { list = {} }
    attackCmd = "kill 1;assess 1"
    same(round(), { "setalias lvbash stand/kill 1", "queue add free lvbash" })
  end)

  it("cap_and_slash_fall_back_raw: for that round only", function()
    fresh("alias")
    attackCmd = "kill 1/2"
    same(round(), { "queue addclearfull freestand stand;kill 1/2" })
    attackCmd = "kill 1;" .. string.rep("x", 140)
    same(round(), { "queue addclearfull freestand stand;" .. attackCmd })
    attackCmd = "kill 1;n"
    same(round(), { "queue addclearfull freestand stand;kill 1;n" })
    attackCmd = "kill 1"
    same(round(), { "setalias lvbash stand/kill 1", "queue add free lvbash" })
  end)

  it("watchdog_requeues_once: 1.5 s ready with no run line", function()
    fresh("alias")
    round()
    local all = {}
    for _ = 1, 4 do
      now = now + 0.3
      for _, l in ipairs(round()) do all[#all + 1] = l end
    end
    same(all, {})
    now = now + 0.4 -- 1.6 s
    same(round(), { "queue add free lvbash" })
    for _ = 1, 3 do
      now = now + 0.3
      same(round(), {})
    end
    local said = false
    for _, r in ipairs(rows) do if r.sys == "bashround" and r.act == "watchdog" then said = true end end
    expect(said).toBeTrue()
    -- Off balance it waits, as the queue does.
    fresh("alias")
    round()
    ataxia.vitals.bal = false
    now = now + 3
    same(round(), {})
  end)

  it("queue_full_resets: the real trigger", function()
    fresh("alias")
    round()
    same(runTrigger(FULL_TRIG, "[System]: Your queue is full."), { "queue clear free", "queue clear freestand" })
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
    same(round(), { "queue add free lvbash" })
  end)

  it("target_change_never_clears: a held piece, a queued shield and a queued lvmove survive", function()
    fresh("alias")
    armPull()
    round() -- lvbash, then the pull's `queue add free lvmove` behind it
    runTrigger(HELD_TRIG, "KILL 1 was added to your balance queue.")
    target, attackCmd = 2, "kill 2"
    local sent = lines(rawCalls(function() fireOurs("changed target") end))
    for _, l in ipairs(sent) do
      expect(l:lower():find("clearqueue", 1, true)).toBeNil()
      expect(l:lower():find("queue clear", 1, true)).toBeNil()
      expect(l:lower():find("addclear", 1, true)).toBeNil()
      expect(l:lower():find("^cq")).toBeNil()
    end
    -- The event sends nothing and dispatches no swing; the next rebuild rewrites the body for the new target.
    same(sent, {})
    same(round(), { "setalias lvbash stand/kill 2" })
    -- Our entry and the pull's step out stay queued: nothing reset them.
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
    expect(ataxiaTemp.bashSend.pullAt ~= nil).toBeTrue()
    for _, r in ipairs(rows) do expect(r.act ~= "reset").toBeTrue() end
  end)

  it("roundRan_maps_LVBASH: the run line's readers see the chain", function()
    fresh("alias")
    round()
    expect(ataxia_roundRan("LVBASH")).toBe("stand;kill 1")
    expect(ataxia_roundRan("lvbash")).toBe("stand;kill 1")
    expect(ataxia_roundSentText("queue add free lvbash")).toBe("stand/kill 1")
  end)

  it("diagnose_not_deleted_by_add: a pull's hit during a DIAGNOSE wait", function()
    fresh("alias")
    ataxiaTemp.diagWaitUntil, ataxiaTemp.diagQueue = now + 4, "free"
    armPull()
    round()
    expect(ataxiaTemp.diagWaitUntil).toBe(now + 4)
    -- The raw round deletes it, as before.
    fresh(nil)
    ataxiaTemp.diagWaitUntil, ataxiaTemp.diagQueue = now + 4, "free"
    armPull()
    round()
    expect(ataxiaTemp.diagWaitUntil).toBeNil()
  end)

  it("rider_replay_no_setalias: a replayed rider round leaves the body alone", function()
    fresh("alias")
    round()
    ataxiaBasher.nicator = true
    local first = lines(rawCalls(function() ataxiaBasher_attack() end))
    same(first, { "queue addclearfull freestand legenddeck draw nicator", IDLE() })
    for _ = 1, 4 do
      now = now + 0.3
      same(lines(rawCalls(function() ataxiaBasher_attack() end)), { "queue addclearfull freestand legenddeck draw nicator" })
    end
  end)

  it("magi_aoe_on_lvbash_run_line: a flood or gust body stamps the cast clock and calls the kite", function()
    local function casts(cmd)
      fresh("alias")
      local called = {}
      ataxia.mnemosyne.magiKite = { onCast = function(w) called[#called + 1] = w end }
      attackCmd = cmd
      round()
      runTrigger(RAN_TRIG, RAN)
      ataxia.mnemosyne.magiKite = nil
      return called
    end
    same(casts("cast flood"), { "flood" })
    expect(ataxiaTemp.floodCastAt).toBe(now)
    expect(ataxiaTemp.gustCastAt).toBeNil()
    same(casts("cast gust"), { "gust" })
    expect(ataxiaTemp.gustCastAt).toBe(now)
    expect(ataxiaTemp.floodCastAt).toBeNil()
    -- A body with neither does neither.
    same(casts("kill 1"), {})
    expect(ataxiaTemp.floodCastAt).toBeNil()
    expect(ataxiaTemp.gustCastAt).toBeNil()
    -- A PvP blow at a target is not the boon's room cast.
    same(casts("cast gust at 1 north"), {})
    expect(ataxiaTemp.gustCastAt).toBeNil()
    -- The raw run line still goes through the real triggers, which call the same functions. Both lines are modelled
    -- on the run-line form of kb/raw/logs/ours/2026-11-02_122916_Antoninus.log:1955; a whole chain in a run line is
    -- INFERRED, not captured (trigger 030's comment).
    fresh("alias")
    runTrigger(FLOOD_TRIG, "[System]: Running queued free command: STAND;CAST FLOOD")
    expect(ataxiaTemp.floodCastAt).toBe(now)
    runTrigger(GUST_TRIG, "[System]: Running queued free command: STAND;CAST GUST")
    expect(ataxiaTemp.gustCastAt).toBe(now)
  end)

  it("queue_cleared_line_resets: a cq all typed by hand", function()
    fresh("alias")
    round()
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
    runTrigger(CLEARED_TRIG, "[System]: Queued free commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
    same(round(), { "queue add free lvbash" })
    runTrigger(CLEARED_TRIG, "[System]: All queued commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
    same(round(), { "queue add free lvbash" })
    -- Another queue cleared is not ours.
    expect(TL.anyMatches(TL.patterns(CLEARED_TRIG), "[System]: Queued balance commands cleared.")).toBeFalse()
    -- Flag off: nothing.
    fresh(nil)
    same(runTrigger(CLEARED_TRIG, "[System]: Queued free commands cleared."), {})
    expect(ataxiaTemp.bashSend).toBeNil()
  end)

  it("cleared_reply_to_our_clear: no second queue add while ours waits", function()
    -- (a) our clear, our re-queue, then the game's reply: ignored.
    fresh("alias")
    round()
    send("cq all")
    now = now + 0.1
    same(round(), { "queue add free lvbash" })
    runTrigger(CLEARED_TRIG, "[System]: All queued commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
    same(round(), {})
    local said = false
    for _, r in ipairs(rows) do if r.why:find("reply to our own clear", 1, true) then said = true end end
    expect(said).toBeTrue()
    -- (b) no clear of ours: a hand-typed cq all resets, the next rebuild queues once.
    fresh("alias")
    round()
    now = now + 5
    runTrigger(CLEARED_TRIG, "[System]: All queued commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
    same(round(), { "queue add free lvbash" })
    same(round(), {})
    -- A clear of ours long ago, whose reply came, does not shield a later hand-typed one.
    fresh("alias")
    round()
    send("cq all")
    now = now + 0.1
    round()
    runTrigger(CLEARED_TRIG, "[System]: All queued commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
    now = now + 3
    runTrigger(CLEARED_TRIG, "[System]: Queued free commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
    -- (c) our clear, the reply before any re-queue: reset (already so), one add after.
    fresh("alias")
    round()
    send("cq all")
    runTrigger(CLEARED_TRIG, "[System]: Queued free commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
    same(round(), { "queue add free lvbash" })
    same(round(), {})
    -- Our clear sent while nothing was queued still answers with a line, after our re-queue.
    fresh("alias")
    round()
    runTrigger(RAN_TRIG, RAN)
    send("cq all")
    now = now + 0.1
    same(round(), { "queue add free lvbash" })
    runTrigger(CLEARED_TRIG, "[System]: All queued commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
  end)

  it("watchdog_timer: a quiet room does not stall; the run line and a reset kill it", function()
    fresh("alias")
    round()
    expect(#timerList).toBe(1)
    expect(timerList[1].t).toBe(ataxiaBasher_BASH_WATCHDOG_SECS)
    expect(ataxiaTemp.bashSend.timer).toBe(timerList[1].id)
    now = now + 1.6
    local sent = lines(rawCalls(function() timerList[1].fn() end))
    expect(count(sent, "queue add free lvbash")).toBe(1)
    expect(ataxiaTemp.bashSend.n.watchdog).toBe(1)
    -- Balance down: it waits, as the queue does.
    fresh("alias")
    round()
    ataxia.vitals.bal = false
    now = now + 3
    same(lines(rawCalls(function() timerList[1].fn() end)), {})
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
    -- The run line kills it.
    fresh("alias")
    round()
    local id = ataxiaTemp.bashSend.timer
    runTrigger(RAN_TRIG, RAN)
    expect(killedTimers[#killedTimers]).toBe(id)
    expect(ataxiaTemp.bashSend.timer).toBeNil()
    -- A reset kills it.
    fresh("alias")
    round()
    id = ataxiaTemp.bashSend.timer
    runTrigger(CLEARED_TRIG, "[System]: Queued free commands cleared.")
    expect(killedTimers[#killedTimers]).toBe(id)
    expect(ataxiaTemp.bashSend.timer).toBeNil()
    -- A timer that fires with nothing queued does nothing.
    fresh("alias")
    round()
    local fn = timerList[1].fn
    runTrigger(RAN_TRIG, RAN)
    now = now + 3
    same(lines(rawCalls(function() fn() end)), {})
  end)

  it("class_change_leftover_state: bashOff and the wrapper drop it, write the no-op body, reset nothing", function()
    fresh("alias")
    round()
    ataxia.settings.bashDelivery.runewarden = "raw" -- the class changed; bashSend is global
    local sent = lines(rawCalls(function()
      local ok, why = ataxiaBasher_bashOff("the basher is off")
      expect(ok).toBeFalse()
      expect(type(why)).toBe("string")
    end))
    same(sent, { IDLE() })
    expect(ataxiaTemp.bashSend).toBeNil()
    fresh("alias")
    round()
    ataxia.settings.bashDelivery.runewarden = "raw"
    rows = {}
    local ok, why = ataxiaBasher_bashSendSeen("cq all")
    expect(ok).toBeFalse()
    expect(type(why)).toBe("string")
    expect(ataxiaTemp.bashSend).toBeNil()
    for _, r in ipairs(rows) do expect(r.act ~= "reset").toBeTrue() end
  end)

  it("gag800_has_lvbash", function()
    local pats = TL.patterns(GAG_TRIG)
    -- Modelled on kb/raw/logs/ours/2026-11-02_122916_Antoninus.log:1951 (`Alias "lvfree" will now execute: "stand/..."`);
    -- no lvbash echo is captured yet.
    expect(TL.anyMatches(pats, 'Alias "lvbash" will now execute: "stand/kill 1"')).toBeTrue()
    expect(TL.anyMatches(pats, 'Alias "lvbashx" will now execute: "stand"')).toBeFalse()
  end)
end)

-- The second review batch of 2026-12-07 (docs/plans/alias-bash-round.md, "Review fixes, second batch").
describe("review fixes, second batch", function()
  it("wade_log_pick_on_alias_run_line (F1): the send side names the attack the run side names", function()
    fresh("alias")
    local keep = { ataxiaWhy = ataxiaWhy, ataxia_decision = ataxia_decision, tAttack = tAttack,
                   ataxiaWades = ataxiaWades, queue_Scan = queue_Scan }
    local ok, err = pcall(function()
      dofile(SCR .. "misc_scripts/034_Decision_Log.lua")
      dofile(SCR .. "mnemosyne/020_Wade_Log.lua")
      tAttack = function() ataxiaWhy.pick("kill", "test"); return attackCmd end
      gmcp.Char.Vitals.eq = "0" -- the label waits for the run line (020 onRound)
      ataxiaBasher_attack()
      local s = ataxiaTemp.wadeLog
      expect(s.pick).toBeNil()
      expect(#s.rounds).toBe(1)
      expect(s.rounds[1].cmd).toBe("kill 1")
      expect(ataxiaWades.lastCmd(ataxia_roundRan("LVBASH"))).toBe("kill 1")
      runTrigger(RAN_TRIG, RAN)
      expect(s.pick).toBe("kill")
      expect(#s.rounds).toBe(0)
      attackCmd = "kill 2"
      ataxiaBasher_attack()
      expect(s.rounds[#s.rounds].cmd).toBe("kill 2")
      -- A rewrite while the entry waits sends only the setalias: its body is the round's command too.
      attackCmd = "kill 3"
      same(lines(rawCalls(function() ataxiaBasher_attack() end)), { "setalias lvbash stand/kill 3" })
      expect(s.rounds[#s.rounds].cmd).toBe("kill 3")
    end)
    gmcp.Char.Vitals.eq = "1"
    for k, v in pairs(keep) do _G[k] = v end
    if not ok then error(err, 0) end
  end)

  it("login_drops_bash_state (F2): a setalias lost while the link was down is sent again", function()
    fresh("alias")
    round()
    attackCmd = "kill 2"
    round() -- the link is down: `setalias lvbash stand/kill 2` goes nowhere
    local block = assert(read(ROOT .. "scripts/levi_ataxia/levi/ataxia/login/001_Login_Function.lua")
      :match('\n(ataxia_resetTargetBals%(%).-)\nataxia_loginTarget%(%)'))
    local saved = ataxia_resetTargetBals
    ataxia_resetTargetBals = function() end
    local ok, err = pcall(assert((loadstring or load)(block)))
    ataxia_resetTargetBals = saved
    if not ok then error(err, 0) end
    expect(ataxiaTemp.bashSend).toBeNil()
    same(round(), { "setalias lvbash stand/kill 2", "queue add free lvbash" })
  end)

  it("bound_stops_the_watchdog (F3): 15 s bound with balance and equilibrium up, no second add", function()
    local function boundFor(aff)
      fresh("alias")
      round()
      ataxia.afflictions[aff] = true
      local all = {}
      for _ = 1, 10 do
        now = now + 1.5
        for _, l in ipairs(lines(rawCalls(function() timerList[#timerList].fn() end))) do all[#all + 1] = l end
      end
      return all
    end
    for _, aff in ipairs({ "bound", "daeggerimpale", "paralysis" }) do
      expect(count(boundFor(aff), "queue add free lvbash")).toBe(0)
      expect(ataxiaTemp.bashSend.n.watchdog).toBe(0)
      expect(ataxiaTemp.bashSend.queued).toBeTrue()
    end
  end)

  it("cleared_reply_counted (T3, L1): our clears owe one reply each; a late reply is ours, the next is not", function()
    -- (a) Lag: the reply to our clear comes 3 s late, after our re-queue. It is ours: no reset, no second add.
    fresh("alias")
    round()
    send("cq all")
    now = now + 0.1
    same(round(), { "queue add free lvbash" })
    ataxia.vitals.bal = false -- the entry waits for the balance (else the watchdog speaks at 1.5 s)
    now = now + 3
    runTrigger(CLEARED_TRIG, "[System]: All queued commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
    same(round(), {})
    ataxia.vitals.bal = true
    -- (b) Our clear and our re-queue in the same millisecond, then the reply: ours.
    fresh("alias")
    round()
    send("cq all")
    same(round(), { "queue add free lvbash" })
    runTrigger(CLEARED_TRIG, "[System]: All queued commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
    -- (c) The reply is used up: a hand-typed `cq all` 0.5 s later resets.
    now = now + 0.5
    runTrigger(CLEARED_TRIG, "[System]: All queued commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
    same(round(), { "queue add free lvbash" })
    -- (d) Two clears of ours in one line owe two replies.
    fresh("alias")
    round()
    send("cq all;clearqueue free")
    same(round(), { "queue add free lvbash" })
    runTrigger(CLEARED_TRIG, "[System]: All queued commands cleared.")
    runTrigger(CLEARED_TRIG, "[System]: Queued free commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeTrue()
    runTrigger(CLEARED_TRIG, "[System]: Queued free commands cleared.")
    expect(ataxiaTemp.bashSend.queued).toBeFalse()
  end)

  it("stale_state_writes_idle (L3): a class change leaves no attack body in the game", function()
    fresh("alias")
    round()
    ataxia.settings.bashDelivery.runewarden = "raw" -- the class changed; bashSend is global
    same(lines(rawCalls(function() ataxiaBasher_bashSendSeen("settarget 1") end)), { IDLE() })
    expect(ataxiaTemp.bashSend).toBeNil()
    -- With the body already the no-op, nothing.
    fresh("alias")
    round()
    ataxiaTemp.escapeMode = true
    ataxiaBasher_attack()
    ataxiaTemp.escapeMode = nil
    ataxia.settings.bashDelivery.runewarden = "raw"
    same(lines(rawCalls(function() ataxiaBasher_bashSendSeen("settarget 1") end)), {})
  end)

  it("bashround_needs_a_class (A-1): before GMCP names the class nothing is saved", function()
    fresh(nil)
    gmcp.Char.Status.class = ""
    matches = { "aconfig bashround alias", "alias" }
    body(CMD_ALIAS)()
    expect(ataxia.settings.bashDelivery).toBeNil()
    expect(saves).toBe(0)
    expect(echoed[#echoed]).toContain("log in first")
    gmcp.Char.Status.class = "Runewarden"
  end)

  it("raw_after_restart_writes_idle (A-2): no state, the alias still holds the last round", function()
    fresh("alias") -- a Mudlet restart: ataxiaTemp is empty, the game still has lvbash
    matches = { "aconfig bashround raw", "raw" }
    same(lines(rawCalls(function() body(CMD_ALIAS)() end)), { IDLE() })
    -- A class that was never on alias sends nothing.
    fresh("raw")
    same(lines(rawCalls(function() body(CMD_ALIAS)() end)), {})
    fresh(nil)
    same(lines(rawCalls(function() body(CMD_ALIAS)() end)), {})
  end)

  it("basher_off_clears_our_entry (CM2): no second entry after a re-enable", function()
    fresh("alias")
    round()
    same(lines(rawCalls(function() fireOurs("basher disabled") end)), { IDLE(), "clearqueue free" })
    same(round(), { "setalias lvbash stand/kill 1", "queue add free lvbash" })
    -- Nothing of ours queued: only the body.
    fresh("alias")
    round()
    runTrigger(RAN_TRIG, RAN)
    same(lines(rawCalls(function() fireOurs("basher disabled") end)), { IDLE() })
  end)

  it("diagnose_wait_reason (CM3): true on both paths", function()
    fresh("alias")
    ataxiaTemp.diagWaitUntil, ataxiaTemp.diagQueue = now + 4, "free"
    local why = ataxiaBasher_diagnoseWaiting()
    expect(why:find("addclearfull would delete it", 1, true)).toBeNil()
    expect(why).toContain("owed")
    fresh(nil)
    ataxiaTemp.diagWaitUntil, ataxiaTemp.diagQueue = now + 4, "free"
    expect(ataxiaBasher_diagnoseWaiting()).toContain("addclearfull would delete it")
  end)

  it("cooldown_gate_idles_a_hold (CM5): a hold set inside the 0.3 s window writes the no-op body", function()
    fresh("alias")
    round()
    ataxiaBasher_atk, ataxiaBasher_atkTimer = true, 99
    same(lines(rawCalls(function() ataxiaBasher_tryAttack() end)), {})
    ataxiaBasher.paused = true
    same(lines(rawCalls(function() ataxiaBasher_tryAttack() end)), { IDLE() })
    -- Raw: as before.
    fresh(nil)
    ataxiaBasher_atk, ataxiaBasher_atkTimer = true, 99
    ataxiaBasher.paused = true
    same(lines(rawCalls(function() ataxiaBasher_tryAttack() end)), {})
    ataxiaBasher_atk, ataxiaBasher_atkTimer = false, nil
  end)
end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
table.contains = savedContains
mock.reset()
