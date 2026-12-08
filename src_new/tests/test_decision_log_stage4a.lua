--- test_decision_log_stage4a.lua -- the decision log, Stage 4a (PvP, every class at once).
--
-- Runs the REAL bodies of the six attack aliases (zz xx cc vv sr srr), the REAL combatQueue() and the
-- REAL lock-breaker (can(x)/003), through the REAL send wrapper (031) and the REAL log (034). The
-- class dispatchers are spies that send one line, so the wrapper fills `sent`.
-- Pins: every press gives a `pvp` record naming the dispatcher and what went out (or that nothing
-- did); an alias that refuses gives its reason; combatQueue() opens its own frame and records its
-- four choices; a wrapper drop inside a pvp frame is recorded (Stage 1 deviation 10); and the
-- invariant: log on, log off and log not loaded send the same lines and return the same values.
-- One shared Lua state: every global this file replaces is restored at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realIo = io

local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
local AL = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"
local ALIAS = {
  zz = AL .. "152_First_Attack_(All_Classes).lua",
  xx = AL .. "155_Second_Attack_(All_Classes).lua",
  cc = AL .. "156_Third_Attack_(All_Classes).lua",
  vv = AL .. "153_Fourth_Attack_(All_Classes).lua",
  sr = AL .. "154_Group_(All_Classes).lua",
  srr = AL .. "157_Scytherus_(All_Classes).lua",
}

local function slurp(p) local f = assert(io.open(p, "r")); local s = f:read("*a"); f:close(); return s end
local function body(p)
  return assert((loadstring or load)(assert(slurp(p):match("%]%]%-%-\r?\n(.*)$"), "no header: " .. p), "=" .. p))
end
local aliasFn = {}
for k, p in pairs(ALIAS) do aliasFn[k] = body(p) end

-- Clock, timers (fired by hand), echoes, files.
local clock = 1764345600.25
local timers, echoes, raw = {}, {}, {}
getEpoch = function() return clock end
tempTimer = function(d, fn) timers[#timers + 1] = { d = d, fn = fn, live = true }; return #timers end
killTimer = function(id) if timers[id] then timers[id].live = false end end
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end
getMudletHomeDir = function() return "/home/levi" end
ataxiaEcho = function(m) echoes[#echoes + 1] = tostring(m) end
cecho = function(m) echoes[#echoes + 1] = tostring(m) end
echo = function(m) echoes[#echoes + 1] = tostring(m) end
expandAlias = function() end
ataxiaVersion = "test"
lfs = nil
ataxia_saveSettings = function() end
io = setmetatable({
  open = function() return { write = function() end, close = function() end } end,
}, { __index = realIo })

ataxia = { settings = { separator = ";", use = {} }, vitals = { hpp = 90, mp = 4000, maxmp = 5000 },
  defences = {}, afflictions = {}, denizensHere = {}, parrying = {} }
ataxiaTemp = {}
target = "Bob"
gmcp = { Char = { Status = { class = "Magi" }, Vitals = { eq = "1", bal = "1" } }, Room = { Info = { num = 1 } } }
function affed(what) return ataxia.afflictions[what] end

assert(pcall(dofile, SCR .. "misc_scripts/034_Decision_Log.lua"))
assert(pcall(dofile, SCR .. "ataxia/003_Queueing_Related.lua"))
local W = ataxiaWhy
local okCan = pcall(dofile, SCR .. "can(x)/001_Various__can_do__stuff.lua")
assert(okCan, "can(x)/001")
assert(pcall(dofile, SCR .. "can(x)/003_Lock_breakers.lua"))

local function fire(d)
  for _, t in ipairs(timers) do
    if t.live and (d == nil or t.d == d) then t.live = false; t.fn() end
  end
end
local function pass() fire(0) end
local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end

-- The real wrapper over a recording raw send.
local function loadWrapper()
  ataxia_sendWrapped, ataxia_rawSend = nil, nil
  ataxia_proneShieldFilter, ataxia_roundDeliver = nil, nil
  send = function(c, e) raw[#raw + 1] = tostring(c) .. "|" .. tostring(e); return "raw-ret" end
  dofile(SCR .. "misc_scripts/031_Traits.lua")
  ataxiaTemp.traitGateSaid = true
end

-- A dispatcher spy: it sends one line named after itself, as a class round would.
local sentBy
local function spy(name) return function() sentBy[#sentBy + 1] = name; send("queue addclearfull freestand " .. name) end end
local function silent(name) return function() sentBy[#sentBy + 1] = name end end

local function stubs(overrides)
  sentBy = {}
  local m = overrides or {}
  tekura6 = { config = {}, dispatch = { run = m.tekura6 or spy("tekura6.dispatch.run"),
    runGroup = m.tekura6group or spy("tekura6.dispatch.runGroup") } }
  tekura = { dispatch = { run = spy("tekura.dispatch.run") } }
  shikudo = { dispatch = spy("shikudo.dispatch") }
  shikudoLock = { dispatch = spy("shikudoLock.dispatch") }
  dwbRunie = { setMode = function() end, dispatch = spy("dwbRunie.dispatch") }
  rw2h = { dispatch = spy("rw2h.dispatch") }
  infernalDWCVivisect = spy("infernalDWCVivisect")
  infernalDWC2LVivisect = spy("infernalDWC2LVivisect")
  infernalGroupLockAttack = spy("infernalGroupLockAttack")
  depthswalker = { dispatch = spy("depthswalker.dispatch") }
  bmd, bmdq, bmbs, bmsr = spy("bmd"), spy("bmdq"), spy("bmbs"), spy("bmsr")
  apostate = { setMode = function() end, dispatch = spy("apostate.dispatch") }
  serp_setmode_lock, serp_setmode_darkshade, serp_setmode_group = function() end, function() end, function() end
  -- The real hypnolock setter ends with the round itself (serpent/002).
  serp_setmode_hypnolock, serp_setmode_scytherus = function() serp_ekanelia_offense() end, function() end
  serp_ekanelia_offense = spy("serp_ekanelia_offense")
  shamanOffense = { setMode = function() end, dispatch = spy("shamanOffense.dispatch") }
  magi = { offense = { setMode = function() end, dispatch = m.magi or spy("magi.offense.dispatch") },
    storm = { selectTargets = function() end, fire = spy("magi.storm.fire") } }
  psion = { setMode = function() end, dispatch = spy("psion.dispatch") }
end

local function fresh(class, knight, form, stance)
  clock = 1764345600.25
  timers, echoes, raw = {}, {}, {}
  ataxiaTemp = {}
  ataxia.settings = { separator = ";", use = {} }
  ataxia.vitals = { hpp = 90, mp = 4000, maxmp = 5000, knight = knight, form = form, stance = stance }
  ataxia.afflictions = {}
  ataxia.parrying = {}
  ataxiagui = nil
  gmcp.Char.Status.class = class or "Magi"
  tdeliverance, havebomb, jestercheese, myaeon, preventriftlock, stoplatency = nil, nil, nil, nil, nil, nil
  tChaseTimer, targetIshere, dir_left = nil, true, nil
  ataxia_proneShieldFilter, ataxia_roundDeliver = nil, nil
  loadWrapper()
  stubs()
  return W.state()
end

local function press(key)
  local ok, err = pcall(aliasFn[key])
  if not ok then error(key .. " threw: " .. tostring(err), 2) end
  pass()
end
local function rec() return W._records(nil, 1)[1] end
local function lockRec(r) return r.sys == "lockbreak" end

local ok, err = pcall(function()

describe("stage 4a: each alias opens a pvp frame and names its dispatcher", function()
  -- key, class, knight, form, the dispatcher the pick names, and the spy that must have run
  local CASES = {
    { "zz", "Magi", nil, nil, "magi.offense.dispatch", "mode salve" },
    { "zz", "Psion", nil, nil, "psion.dispatch", "mode mind" },
    { "zz", "Depthswalker", nil, nil, "depthswalker.dispatch" },
    { "zz", "Blademaster", nil, nil, "bmd" },
    { "zz", "Serpent", nil, nil, "serp_ekanelia_offense", "mode lock" },
    { "zz", "Runewarden", "Two Handed", nil, "rw2h.dispatch" },
    { "zz", "Infernal", "Dual Cutting", nil, "infernalDWCVivisect" },
    { "xx", "Blademaster", nil, nil, "bmdq" },
    { "xx", "Apostate", nil, nil, "apostate.dispatch", "mode mental" },
    { "xx", "Serpent", nil, nil, "serp_ekanelia_offense", "mode hypnolock" },
    { "xx", "Runewarden", "Dual Blunt", nil, "dwbRunie.dispatch", "mode pulp" },
    { "cc", "Magi", nil, nil, "magi.offense.dispatch", "mode lock" },
    { "cc", "Depthswalker", nil, nil, "depthswalker.dispatch" },
    { "vv", "Blademaster", nil, nil, "bmbs" },
    { "vv", "Serpent", nil, nil, "serp_ekanelia_offense", "mode darkshade" },
    { "vv", "Monk", nil, nil, "shikudo.dispatch" },
    { "sr", "Shaman", nil, nil, "shamanOffense.dispatch", "mode group" },
    { "sr", "Serpent", nil, nil, "serp_ekanelia_offense", "mode group, group press" },
    { "sr", "Infernal", "Dual Cutting", nil, "infernalGroupLockAttack" },
    { "sr", "Runewarden", "Two Handed", nil, "rw2h.dispatch", "mode group" },
    { "sr", "Monk", nil, "Tiger", "shikudoLock.dispatch" },
    { "sr", "Monk", nil, nil, "tekura6.dispatch.runGroup", "Tekura stance: the Tekura group round", "Scorpion" },
    { "sr", "Blademaster", nil, nil, "bmsr", "mode groupdmg" },
    { "srr", "Serpent", nil, nil, "serp_ekanelia_offense", "mode scytherus" },
    { "srr", "Magi", nil, nil, "magi.storm.fire", "storm" },
  }
  for _, c in ipairs(CASES) do
    local key, class, knight, form, disp, mode, stance = c[1], c[2], c[3], c[4], c[5], c[6], c[7]
    it(key .. " on a " .. class .. ": pick " .. disp .. ", the round it sent", function()
      local w = fresh(class, knight, form, stance)
      press(key)
      expect(w.records).toBe(1)
      local r = rec()
      expect(r.sys).toBe("pvp")
      expect(r.pick).toBe(disp)
      expect(has(r.pickWhy, "pressed " .. key .. ", class " .. class)).toBeTrue()
      if mode then expect(has(r.pickWhy, mode)).toBeTrue() end
      expect(has(r.pickWhy, "-> sent queue addclearfull freestand")).toBeTrue()
      expect(has(r.sent, "queue addclearfull freestand")).toBeTrue()
      expect(has(r.facts, "press=" .. key)).toBeTrue()
    end)
  end

  it("a dispatcher that returns in silence: the record says nothing was sent and no reason was given", function()
    local w = fresh("Magi")
    stubs({ magi = silent("magi.offense.dispatch") })
    press("zz")
    local r = rec()
    expect(w.records).toBe(1)
    expect(r.sent).toBeNil()
    expect(has(r.hold, "nothing was sent and no reason was given")).toBeTrue()
    expect(has(r.pickWhy, "-> nothing was sent and no reason was given")).toBeTrue()
    local line = W._liveBody(r)
    print("TAB LINE 1: " .. W._dRow(r))
    print("TAB LINE 2: " .. line)
  end)

  it("a class the alias has no route for: the hold names the key, the class and the knight", function()
    local w = fresh("Bard")
    press("zz")
    local r = rec()
    expect(r.pick).toBeNil()
    expect(has(r.hold, "zz has no route for class Bard")).toBeTrue()
    expect(#sentBy).toBe(0)
    w = fresh("Runewarden", "Two Handed")
    press("cc")
    expect(has(rec().hold, "cc has no route for class Runewarden (knight Two Handed)")).toBeTrue()
  end)

  it("an alias refusal gives its own reason: sr on a Monk with a Tekura stance and no Tekura script", function()
    fresh("Monk", nil, nil, "Scorpion")
    tekura6.dispatch.runGroup = nil
    press("sr")
    expect(has(rec().hold, "Tekura stance read, and the Tekura script (tekura/002) is not loaded")).toBeTrue()
    expect(#sentBy).toBe(0)
  end)

  it("an alias refusal gives its own reason: sr on a Monk with no stance and no form read yet", function()
    fresh("Monk")
    press("sr")
    expect(has(rec().hold, "no Tekura stance and no Shikudo form read yet")).toBeTrue()
    expect(#sentBy).toBe(0)
  end)

  it("an alias refusal gives its own reason: sr on a Blademaster with no Blademaster script", function()
    fresh("Blademaster")
    bmsr = nil
    press("sr")
    expect(has(rec().hold, "the Blademaster script (blademaster/005) is not loaded")).toBeTrue()
    expect(#sentBy).toBe(0)
  end)

  it("a wrapper drop inside the pvp frame is recorded (Stage 1 deviation 10 is closed for PvP)", function()
    local w = fresh("Magi")
    ataxia_proneShieldFilter = function() return "" end
    press("zz")
    local r = rec()
    expect(r.sent).toBeNil()
    expect(has(r.dropped, "prone-shield hold")).toBeTrue()
    expect(has(r.pickWhy, "-> dropped by prone-shield hold")).toBeTrue()
    expect(#raw).toBe(0)
    expect(w.records).toBe(1)
  end)

  it("with the log off no frame opens, no timer is set and nothing is recorded", function()
    local w = fresh("Magi")
    ataxia.settings.why = { on = false }
    press("zz")
    expect(w.records).toBe(0)
    expect(w.nOpen).toBe(0)
    expect(#sentBy).toBe(1)
  end)
end)

describe("stage 4a: combatQueue() opens its own frame and records its four choices", function()
  it("with no frame open it opens `pvp` (press=other); a send in the same pass lands in it", function()
    local w = fresh("Magi")
    local t = combatQueue()
    expect(t).toBe("g body;g gold;stand;")
    expect(w.nOpen).toBe(1)
    send("queue addclear free " .. t .. "bite")
    pass()
    local r = rec()
    expect(r.sys).toBe("pvp")
    expect(has(r.facts, "press=other")).toBeTrue()
    expect(has(r.sent, "bite")).toBeTrue()
  end)

  it("inside an alias frame it opens no second frame", function()
    local w = fresh("Magi")
    stubs({ magi = function() combatQueue(); send("queue addclear free x") end })
    press("zz")
    expect(w.records).toBe(1)
    expect(rec().sys).toBe("pvp")
  end)

  it("Deliverance: the choice is recorded with its reason", function()
    fresh("Magi")
    tdeliverance = true
    combatQueue()
    pass()
    local r = rec()
    expect(r.pick).toBe("deliverance")
    expect(has(r.pickWhy, "has Deliverance")).toBeTrue()
    expect(has(r.sent, "cq all")).toBeTrue()
  end)

  it("the cheese shield: taken, and refused by the 4 s throttle with the seconds", function()
    fresh("Magi")
    myaeon = true
    combatQueue(); pass()
    expect(rec().pick).toBe("cheese")
    expect(has(rec().sent, "cq all;cast reflection at me")).toBeTrue()
    fresh("Magi")
    myaeon = true
    ataxiaTemp.cheeseAt = clock - 2
    combatQueue(); pass()
    local r = rec()
    expect(r.pick).toBeNil()
    expect(has(r.sw[1], "the shield went 2 s ago")).toBeTrue()
    expect(r.sn[1]).toBe("cheese")
  end)

  it("a choice taken under an alias frame is a TAKEN skip, the alias's pick stays", function()
    local w = fresh("Magi")
    ataxia.settings.use.parry = true
    ataxia.parrying = { shouldparry = "head", limb = "torso" }
    stubs({ magi = function() combatQueue(); send("queue addclear free x") end })
    press("zz")
    local r = rec()
    expect(r.pick).toBe("magi.offense.dispatch")
    expect(r.sn[1]).toBe("parry")
    expect(has(r.sw[1], "TAKEN: parry head")).toBeTrue()
  end)

  it("parry already right and the chase step: both recorded", function()
    fresh("Magi")
    ataxia.settings.use.parry = true
    ataxia.parrying = { shouldparry = "head", limb = "head" }
    tChaseTimer, targetIshere, dir_left = true, false, "north"
    local t = combatQueue(); pass()
    expect(t).toBe("g body;g gold;stand;north;")
    local r = rec()
    expect(r.pick).toBe("chase")
    expect(r.sn[1]).toBe("parry")
    expect(has(r.sw[1], "already parrying head")).toBeTrue()
  end)

  it("the chase step with no direction is a skip with its reason", function()
    fresh("Magi")
    tChaseTimer, targetIshere, dir_left = true, false, nil
    combatQueue(); pass()
    local r = rec()
    expect(r.sn[1]).toBe("chase")
    expect(has(r.sw[1], "dir_left is unknown")).toBeTrue()
  end)
end)

describe("stage 4a: the lock-breakers", function()
  it("a due lock-break records the pick, the command and the stand; a blocked one records its blocker", function()
    local w = fresh("Blademaster")
    ataxiaTemp.class = "Blademaster"
    attemptedLockBreak = nil
    ataxia.afflictions = { asthma = true, slickness = true, anorexia = true }
    ataxia_lockBreak()
    local r = W._records(lockRec, 1)[1]
    expect(r.pick).toBe("break")
    expect(has(r.pickWhy, "breaking the lock with fitness")).toBeTrue()
    attemptedLockBreak = nil
    ataxia.afflictions = { asthma = true, slickness = true, anorexia = true, weariness = true }
    ataxia_lockBreak()
    r = W._records(lockRec, 1)[1]
    expect(has(r.hold, "blocked by weariness")).toBeTrue()
    attemptedLockBreak = nil
  end)

  it("no lock: nothing is recorded; cooldown and equilibrium holds are", function()
    local w = fresh("Serpent")
    ataxiaTemp.class = "Serpent"
    attemptedLockBreak = nil
    ataxia_lockBreak()
    expect(w.records).toBe(0)
    ataxia.afflictions = { asthma = true, slickness = true, anorexia = true }
    ataxiaTemp.activeCureUsed = true
    ataxia_lockBreak()
    expect(has(W._records(lockRec, 1)[1].hold, "cooldown")).toBeTrue()
    ataxiaTemp.activeCureUsed = nil
    ataxia.vitals.eq = false
    ataxia_lockBreak()
    expect(has(W._records(lockRec, 1)[1].hold, "shrugging waits for equilibrium")).toBeTrue()
    attemptedLockBreak = nil
  end)
end)

describe("stage 4a: the invariant (log on, off, not loaded: the same sends and the same returns)", function()
  local function run()
    local out = {}
    local classes = { { "Magi" }, { "Serpent" }, { "Blademaster" }, { "Runewarden", "Dual Blunt" }, { "Bard" } }
    for _, c in ipairs(classes) do
      for _, key in ipairs({ "zz", "xx", "cc", "vv", "sr", "srr" }) do
        fresh(c[1], c[2])
        myaeon = true
        ataxia.settings.use.parry = true
        ataxia.parrying = { shouldparry = "head", limb = "torso" }
        stubs({ magi = function() out[#out + 1] = "rq:" .. combatQueue() .. "|" .. tostring(send("queue addclear free go", false)) end })
        raw = {}
        local ok, e = pcall(aliasFn[key])
        pass()
        out[#out + 1] = c[1] .. key .. ":" .. tostring(ok) .. ":" .. table.concat(raw, "/")
      end
    end
    fresh("Blademaster"); ataxiaTemp.class = "Blademaster"; attemptedLockBreak = nil
    ataxia.afflictions = { asthma = true, slickness = true, anorexia = true }
    raw = {}
    out[#out + 1] = tostring((ataxia_lockBreak())) .. ":" .. table.concat(raw, "/")
    attemptedLockBreak = nil
    return table.concat(out, "\n")
  end

  it("is byte for byte the same with the log on, off and not loaded", function()
    local on = run()
    ataxia.settings.why = { on = false }
    local savedFresh = fresh
    fresh = function(...) local w = savedFresh(...); ataxia.settings.why = { on = false }; return w end
    local off = run()
    local saved = ataxiaWhy
    ataxiaWhy, ataxia_decision = nil, nil
    fresh = function(...) local w = savedFresh(...); return w end
    local none = run()
    ataxiaWhy = saved
    ataxia_decision = saved.decision
    fresh = savedFresh
    expect(off).toBe(on)
    expect(none).toBe(on)
    expect(has(on, "rq:g body;g gold;stand;")).toBeTrue()
    expect(has(on, "Magizz:true:")).toBeTrue()
  end)

  it("a fault in the log never reaches the round", function()
    local w = fresh("Magi")
    w.frames = nil
    press("zz")
    expect(#sentBy).toBe(1)
    expect(raw[1]).toBe("queue addclearfull freestand magi.offense.dispatch|nil")
  end)
end)

end)
if not ok then
  it("stage 4a suite loads", function() error(err, 0) end)
end

-- Restore the shared Lua state.
io = realIo
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
