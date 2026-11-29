--- test_decision_log_stage4b_apo_sham_dw.lua -- the decision log, Stage 4b: Apostate, Shaman, Depthswalker.
--
-- Runs the REAL class files (apostate/015, shaman/028, depthswalker/015) through the REAL attack
-- aliases (zz, sr), the REAL combatQueue / depthswalkerQueue and pvp helpers (ataxia/003), the REAL
-- send wrapper (031) and the REAL log (034). The target's afflictions are a table of V3
-- probabilities read through stubbed haveAff / getAffProbabilityV3.
-- Pins, per class: each dispatcher replaces the alias's pick with its own (naming the dispatcher
-- and the key), records the options it refused with their reasons, turns its silent guard returns
-- into holds, opens a `pvp` frame for a round no key started (the rebound-hold replay), and the
-- invariant: log on, log off and log not loaded send the same lines and leave the same state.
-- One shared Lua state: every global this file replaces is restored at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realIo = io
local savedContains = table.contains

local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
local LS = "src_new/scripts/levi_ataxia/levi/levi_scripts/"
local AL = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"

local function slurp(p) local f = assert(io.open(p, "r")); local s = f:read("*a"); f:close(); return s end
local function body(p)
  return assert((loadstring or load)(assert(slurp(p):match("%]%]%-%-\r?\n(.*)$"), "no header: " .. p), "=" .. p))
end
local aliasFn = {
  zz = body(AL .. "152_First_Attack_(All_Classes).lua"),
  xx = body(AL .. "155_Second_Attack_(All_Classes).lua"),
  cc = body(AL .. "156_Third_Attack_(All_Classes).lua"),
  sr = body(AL .. "154_Group_(All_Classes).lua"),
}

-- Clock, timers (fired by hand), echoes, files.
local clock = 1764345600.25
local timers, echoes, raw = {}, {}, {}
getEpoch = function() return clock end
tempTimer = function(d, fn) timers[#timers + 1] = { d = d, fn = fn, live = true }; return #timers end
killTimer = function(id) if timers[id] then timers[id].live = false end end
tempTrigger = function() return 7 end
killTrigger = function() end
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end
getMudletHomeDir = function() return "/home/levi" end
ataxiaEcho = function(m) echoes[#echoes + 1] = tostring(m) end
cecho = function(m) echoes[#echoes + 1] = tostring(m) end
echo = function(m) echoes[#echoes + 1] = tostring(m) end
expandAlias = function(a) raw[#raw + 1] = "ALIAS " .. tostring(a) end
table.contains = function(t, v) for _, x in pairs(t or {}) do if x == v then return true end end return false end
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
gmcp = { Char = { Status = { class = "Apostate" }, Vitals = { eq = "1", bal = "1" } }, Room = { Info = { num = 1 } } }
function affed(what) return ataxia.afflictions[what] end

-- The target's afflictions: V3 probabilities. haveAff is V3's 30% rule.
local P = {}
getAffProbabilityV3 = function(a) return P[a] or 0 end
haveAffV3 = function(a, th) return (P[a] or 0) >= (th or 0.3) end
haveAff = function(a) return (P[a] or 0) >= 0.3 end
isAffCertainV3 = function(a) return (P[a] or 0) >= 1 end
affConfigV3 = nil
getLockStatusV3 = nil
tAffs = {}
getLockingAffliction = function(what) if what == "name" then return "recklessness" end return "reckless" end

assert(pcall(dofile, SCR .. "misc_scripts/034_Decision_Log.lua"))
assert(pcall(dofile, SCR .. "ataxia/003_Queueing_Related.lua"))
local W = ataxiaWhy
local okApo, errApo = pcall(dofile, LS .. "apostate/015_CC_Apostate.lua")
assert(okApo, "apostate/015: " .. tostring(errApo))
local spirits = {}
shaman = { spiritisbound = function(sp) return spirits[sp] == true end }
local okSham, errSham = pcall(dofile, LS .. "shaman/028_Shaman_Offense.lua")
assert(okSham, "shaman/028: " .. tostring(errSham))
local okDw, errDw = pcall(dofile, LS .. "depthswalker/015_CC_Depthswalker.lua")
assert(okDw, "depthswalker/015: " .. tostring(errDw))

local function fire(d)
  for _, t in ipairs(timers) do
    if t.live and (d == nil or t.d == d) then t.live = false; t.fn() end
  end
end
local function pass() fire(0) end
local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end

local function loadWrapper()
  ataxia_sendWrapped, ataxia_rawSend = nil, nil
  ataxia_proneShieldFilter, ataxia_roundDeliver = nil, nil
  send = function(c, e) raw[#raw + 1] = tostring(c); return "raw-ret" end
  dofile(SCR .. "misc_scripts/031_Traits.lua")
  ataxiaTemp.traitGateSaid = true
end

local function rec() return W._records(nil, 1)[1] end
local function skipOf(r, name)
  for i, n in ipairs(r.sn) do if n == name then return r.sw[i] end end
  return nil
end

-- A world: class, our afflictions, the target's afflictions, the target's mana.
local function fresh(class, probs)
  clock = clock + 10
  timers, echoes, raw = {}, {}, {}
  ataxiaTemp = { traitGateSaid = true }
  ataxia.settings = { separator = ";", use = {} }
  ataxia.vitals = { hpp = 90, mp = 4000, maxmp = 5000 }
  ataxia.afflictions = {}
  ataxia.defences = {}
  ataxia.parrying = {}
  ataxia.playersHere = { "Bob" }
  ataxia.denizensHere = { "a baalzadeen" }
  ataxiagui = nil
  zgui = {}
  gmcp.Char.Status.class = class
  gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq = "1", "1"
  tdeliverance, havebomb, jestercheese, myaeon, preventriftlock, stoplatency = nil, nil, nil, nil, nil, nil
  tChaseTimer, targetIshere, dir_left = nil, true, nil
  target = "Bob"
  P = {}
  for k, v in pairs(probs or {}) do P[k] = v end
  tAffs = {}
  reboundHold = nil
  loadWrapper()
  return W.state()
end

local function press(key)
  local ok, err = pcall(aliasFn[key])
  if not ok then error(key .. " threw: " .. tostring(err), 2) end
  pass()
end

-- Everything a round can change, as one string: the sends and each state table.
local function dump(t, seen)
  if type(t) ~= "table" then return tostring(t) end
  seen = seen or {}
  if seen[t] then return "<cycle>" end
  seen[t] = true
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = tostring(k) end
  table.sort(keys)
  local out = {}
  for _, k in ipairs(keys) do
    local v = t[k]
    if v == nil then v = t[tonumber(k)] end
    if type(v) ~= "function" then out[#out + 1] = k .. "=" .. dump(v, seen) end
  end
  return "{" .. table.concat(out, ",") .. "}"
end

-- ---------------------------------------------------------------------------
-- APOSTATE
-- ---------------------------------------------------------------------------
local function apoFresh(probs, mode)
  local w = fresh("Apostate", probs)
  apostate.state.mode = mode or "lock"
  apostate.state.corrupted = false
  apostate.state.daeggerhere = true
  apostate.state.freshblood = false
  apostate.state.wantDisloyalty = false
  apostate.state.disfigureSent = false
  apostate.state.pendingDisfigure = false
  apostate.state.disfigureTrigger = nil
  apostate.state.asthmaConfirmTimer = nil
  apostate.state.baalzadeenSummoned = false
  apostate.curses = {}
  pm = 100
  ataxiaTemp.lastAssess = 100
  return w
end

local ok, err = pcall(function()

describe("stage 4b Apostate: the dispatcher's own pick and its refusals", function()
  it("a fresh target, lock mode: DEADEYES clumsy + paralysis, the kelp stack named, the finishers refused", function()
    local w = apoFresh({})
    press("zz")
    expect(w.records).toBe(1)
    local r = rec()
    expect(r.sys).toBe("pvp")
    expect(r.pick).toBe("deadeyes clumsy paralysis")
    expect(has(r.pickWhy, "apostate.dispatch (zz, mode lock)")).toBeTrue()
    expect(has(r.pickWhy, "below 33: the kelp stack first")).toBeTrue()
    expect(has(r.pickWhy, "curse 1 clumsy (clumsiness 0%)")).toBeTrue()
    expect(has(skipOf(r, "vivisect"), "0 of 4 limbs broken")).toBeTrue()
    expect(has(skipOf(r, "catharsis"), "target mana 100% (catharsis below 50)")).toBeTrue()
    expect(has(skipOf(r, "shrivel"), "mode lock, not vivisect")).toBeTrue()
    expect(has(r.sent, "deadeyes Bob clumsy paralysis")).toBeTrue()
    print("APO TAB 1: " .. W._liveBody(r))
  end)

  it("asthma up: curse 1 refuses manaleech and impatience (the target has them) and sends sicken", function()
    apoFresh({ asthma = 1, manaleech = 0.9, impatience = 0.8, paralysis = 1 })
    press("zz")
    local r = rec()
    expect(r.pick).toBe("deadeyes sicken anorexia")
    expect(has(skipOf(r, "manaleech"), "1: the target has manaleech (90%), 2: the target has manaleech (90%)")).toBeTrue()
    expect(has(skipOf(r, "impatience"), "the target has impatience (80%)")).toBeTrue()
    expect(has(skipOf(r, "paralysis"), "2: the target has paralysis (100%)")).toBeTrue()
    -- a curse one slot chose is not listed as refused by the other
    expect(skipOf(r, "sicken")).toBeNil()
    expect(has(r.pickWhy, "lock: asthma 100% (the lock pieces)")).toBeTrue()
    print("APO TAB 2: " .. W._liveBody(r))
  end)

  it("target mana below 50: CATHARSIS is the pick, the finishers above it are refused with their reasons", function()
    apoFresh({ shield = 0 })
    pm = 40
    press("zz")
    local r = rec()
    expect(r.pick).toBe("catharsis")
    expect(has(r.pickWhy, "target mana 40% (catharsis below 50)")).toBeTrue()
    expect(has(skipOf(r, "demon strip"), "shield down")).toBeTrue()
    expect(has(skipOf(r, "trample"), "truelock 0% (wants 70)")).toBeTrue()
    expect(skipOf(r, "corrupt")).toBeNil()
    expect(has(r.sent, "demon catharsis Bob")).toBeTrue()
  end)

  it("silent guards speak: paralysed, aeon, no target, not in the room", function()
    apoFresh({})
    ataxia.afflictions.paralysis = true
    press("zz")
    local r = rec()
    expect(has(r.hold, "apostate.dispatch (zz, mode lock): we are paralysed: deadeyes is built and not sent")).toBeTrue()
    expect(r.sent).toBeNil()
    apoFresh({})
    ataxia.afflictions.aeon = true
    press("zz")
    expect(has(rec().hold, "we have aeon")).toBeTrue()
    apoFresh({})
    ataxia.playersHere = { "Claes" }
    press("zz")
    expect(has(rec().hold, "the target Bob is not in the room")).toBeTrue()
  end)

  it("the rebound hold is a hold, and its replay (no key) opens its own pvp frame", function()
    local w = apoFresh({})
    local held
    reboundHold = { state = { reboundLostAt = clock - 1 }, config = { REBOUND_RECOVERY = 4 },
      gate = function(fn) if not held then held = fn; return true end return false end }
    press("zz")
    expect(has(rec().hold, "rebound hold: our rebounding returns in about 3.0 s")).toBeTrue()
    local n = w.records
    held()          -- reboundHold.fire, from its timer: no alias frame is open
    pass()
    expect(w.records).toBe(n + 1)
    local r = rec()
    expect(r.pick).toBe("deadeyes clumsy paralysis")
    expect(has(r.facts, "press=other")).toBeTrue()
    expect(has(r.facts, "via=apostate.dispatch")).toBeTrue()
    expect(has(r.pickWhy, "apostate.dispatch (other, mode lock)")).toBeTrue()
  end)

  it("group mode (sr) and the riders: the Baalzadeen summon and the disfigure probe are `+` skips", function()
    apoFresh({}, "group")
    ataxia.denizensHere = {}
    press("sr")
    local r = rec()
    expect(r.pick).toBe("deadeyes impatience paralysis")
    expect(has(r.pickWhy, "group: lock pieces only")).toBeTrue()
    expect(has(skipOf(r, "+baalzadeen"), "summon sent")).toBeTrue()
    apoFresh({ clumsiness = 0.5, weariness = 0.5 })
    press("zz")
    r = rec()
    expect(r.pick).toBe("deadeyes asthma paralysis")
    expect(has(skipOf(r, "clumsy"), "clumsiness is at 50%")).toBeTrue()
    expect(has(skipOf(r, "+disfigure probe"), "curse of asthma line")).toBeTrue()
  end)
end)

-- The world list for the invariant: one press each, log on / off / not loaded.
local APO_WORLDS = {
  { {}, "zz" }, { { asthma = 1, manaleech = 0.9, impatience = 0.8, paralysis = 1 }, "zz" },
  { { clumsiness = 0.5, weariness = 0.5 }, "zz" }, { {}, "sr" }, { {}, "xx" },
  { { asthma = 1, slickness = 1, anorexia = 1, impatience = 1, paralysis = 1 }, "zz" },
  { { curseward = 1 }, "zz" }, { { shield = 1 }, "zz", 30 }, { {}, "zz", 40 },
  { { brokenrightarm = 1, brokenleftarm = 1, brokenrightleg = 1, brokenleftleg = 1 }, "zz" },
}
local function apoRun(extra)
  local out = {}
  for i, c in ipairs(APO_WORLDS) do
    apoFresh(c[1])
    if c[3] then pm = c[3] end
    if i == 4 then ataxia.denizensHere = {} end
    if i == 5 then apostate.state.freshblood = true end
    if extra then extra() end
    local okp, e = pcall(aliasFn[c[2]])
    pass()
    out[#out + 1] = i .. ":" .. tostring(okp) .. tostring(e and "" or "") .. ":" .. table.concat(raw, "/")
      .. "|" .. dump(apostate.state) .. "|" .. dump(apostate.curses) .. "|" .. dump(P) .. "|" .. tostring(pm)
  end
  -- a paralysed round and a rebound hold
  apoFresh({})
  ataxia.afflictions.paralysis = true
  pcall(aliasFn.zz); pass()
  out[#out + 1] = "par:" .. table.concat(raw, "/") .. dump(apostate.state)
  return table.concat(out, "\n")
end

describe("stage 4b Apostate: the invariant", function()
  it("log on, off and not loaded: the same sends, the same apostate state, curses and V3 reads", function()
    local on = apoRun()
    local off = apoRun(function() ataxia.settings.why = { on = false } end)
    local saved, savedDecision = ataxiaWhy, ataxia_decision
    ataxiaWhy, ataxia_decision = nil, nil
    local none = apoRun()
    ataxiaWhy, ataxia_decision = saved, savedDecision
    expect(off).toBe(on)
    expect(none).toBe(on)
    expect(has(on, "deadeyes Bob clumsy paralysis")).toBeTrue()
  end)

  it("a fault in the log never reaches the round", function()
    local w = apoFresh({})
    w.frames = nil
    press("zz")
    expect(has(raw[#raw], "deadeyes Bob clumsy paralysis")).toBeTrue()
  end)
end)

-- ---------------------------------------------------------------------------
-- SHAMAN
-- ---------------------------------------------------------------------------
local shamLockBreak
local function shamFresh(probs, mode, opts)
  local w = fresh("Shaman", probs)
  opts = opts or {}
  local st = shamanOffense.state
  st.mode = mode or "lock"
  st.strategy = st.mode
  st.dollTarget = "Bob"
  if opts.doll == false then st.dollTarget = nil end
  st.relapseTarget = nil
  st.swiftFired = false
  st.jinxUsedThisCycle = opts.jinxUsed or false
  st.spiritWarningShown = true
  spirits = opts.spirits or { teraile = true }
  curseCharge = opts.charge or 0
  if opts.bleed then tAffs.bleed = opts.bleed end
  ataxiaTemp.canJinx = opts.jinx or false
  ataxiaTemp.relapse = opts.relapse ~= false
  ataxiaTemp.bloodlet = false
  ataxiaTemp.coagulate = false
  tBals = {}
  partyrelay = false
  shamLockBreak = false
  ataxia_needLockBreak = function() return shamLockBreak end
  ataxia_lockBreak = function() raw[#raw + 1] = "LOCKBREAK" end
  ataxia_partyCallAllowed = function() return false end
  getTzantzaAffs = function() return 0 end
  return w
end

describe("stage 4b Shaman: the dispatcher's own pick and its refusals", function()
  it("lock mode, relapse on cooldown, no jinx: curse asthma + bloodlet; relapse, jinx, swiftcurse, breach rend and the invokes above refused", function()
    local w = shamFresh({ paralysis = 1, impatience = 1 }, "lock")
    press("zz")
    expect(w.records).toBe(1)
    local r = rec()
    expect(r.pick).toBe("curse asthma +bloodlet")
    expect(has(r.pickWhy, "shamanOffense.dispatch (zz, mode lock): strategy lock (lock: none)")).toBeTrue()
    expect(has(r.pickWhy, "asthma: asthma is missing (0%)")).toBeTrue()
    expect(has(skipOf(r, "relapse"), "on cooldown")).toBeTrue()
    expect(has(skipOf(r, "jinx"), "not charged")).toBeTrue()
    expect(has(skipOf(r, "swiftcurse"), "no jinx yet this cycle")).toBeTrue()
    expect(has(skipOf(r, "breach rend"), "maligus is not bound")).toBeTrue()
    expect(has(skipOf(r, "soulrend"), "maligus is not bound")).toBeTrue()
    expect(has(skipOf(r, "coagulation"), "no haemophilia")).toBeTrue()
    expect(has(skipOf(r, "paralyse"), "the target has paralysis (100%)")).toBeTrue()
    expect(has(skipOf(r, "impatience"), "the target has impatience (100%)")).toBeTrue()
    expect(has(r.sent, "curse Bob asthma invoke bloodlet Bob")).toBeTrue()
    print("SHAM TAB 1: " .. W._liveBody(r))
  end)

  it("group mode (sr) with two charges: swiftcurse asthma; the gated anorexia and manaleech are refused with their gates", function()
    shamFresh({ impatience = 1 }, "group", { charge = 2 })
    press("sr")
    local r = rec()
    expect(r.pick).toBe("swiftcurse asthma")
    expect(has(r.pickWhy, "shamanOffense.dispatch (sr, mode group): strategy group")).toBeTrue()
    expect(has(r.pickWhy, "swiftcurse in group (2 charges)")).toBeTrue()
    expect(has(skipOf(r, "priority invoke"), "soulrend: maligus is not bound; coagulation: no haemophilia")).toBeTrue()
    expect(has(skipOf(r, "priority invoke"), "bloodlet never counts")).toBeTrue()
    expect(has(skipOf(r, "jinx"), "not charged")).toBeTrue()
    expect(has(skipOf(r, "impatience"), "the target has impatience (100%)")).toBeTrue()
    expect(has(skipOf(r, "anorexia"), "gated: wants asthma, slickness and impatience up")).toBeTrue()
    expect(has(skipOf(r, "manaleech"), "no asthma (0%)")).toBeTrue()
    print("SHAM TAB 2: " .. W._liveBody(r))
  end)

  it("group mode (sr), coagulation ready with five charges: curse + coagulation first, soulrend refused for no doll; then the jinx", function()
    shamFresh({ haemophilia = 1, confusion = 1 }, "group", { charge = 5, bleed = 250, spirits = { aspar = true, maligus = true } })
    press("sr")
    local r = rec()
    expect(r.pick).toBe("curse impatience +coagulation")
    expect(has(r.pickWhy, "coagulation ready: a regular curse carries it and charges jinx")).toBeTrue()
    expect(has(skipOf(r, "soulrend"), "no doll on this target")).toBeTrue()
    expect(skipOf(r, "swiftcurse")).toBeNil()
    expect(has(r.sent, "curse Bob impatience invoke coagulation paralysis")).toBeTrue()
    shamFresh({ haemophilia = 1, confusion = 1 }, "group",
      { charge = 5, bleed = 250, jinx = true, spirits = { aspar = true, maligus = true } })
    ataxiaTemp.coagulate = true
    press("sr")
    r = rec()
    expect(r.pick:find("^jinx impatience ") ~= nil).toBeTrue()
    expect(has(skipOf(r, "priority invoke"), "coagulation: on cooldown")).toBeTrue()
    expect(skipOf(r, "swiftcurse")).toBeNil()
  end)

  it("a charged jinx pairs paralyse with the next herb curse on the same channel and says which pass found it", function()
    shamFresh({}, "lock", { jinx = true })
    press("zz")
    local r = rec()
    expect(r.pick).toBe("jinx paralyse asthma")
    expect(has(r.pickWhy, "partner asthma (any cure, same channel)")).toBeTrue()
    expect(has(skipOf(r, "relapse"), "on cooldown")).toBeTrue()
    expect(skipOf(r, "asthma")).toBeNil()
  end)

  it("the doll is fashioned first on a new target, and relapse is the pick when it is ready", function()
    shamFresh({}, "lock", { doll = false })
    press("zz")
    expect(rec().pick).toBe("fashion doll")
    expect(has(rec().pickWhy, "first attack on Bob")).toBeTrue()
    shamFresh({}, "bleed", { relapse = false, spirits = { syvis = true } })
    press("zz")
    local r = rec()
    expect(r.pick).toBe("curse paralyse +relapse")
    expect(has(r.pickWhy, "relapse paralysis (they cure it twice)")).toBeTrue()
  end)

  it("silent guards speak: no balance, locked (the lock-breaker), the target gone, aeon", function()
    shamFresh({}, "lock")
    gmcp.Char.Vitals.bal = "0"
    press("zz")
    expect(has(rec().hold, "shamanOffense.dispatch (zz, mode lock): no balance (gmcp bal 0)")).toBeTrue()
    expect(#raw).toBe(0)
    shamFresh({}, "lock")
    shamLockBreak = true
    press("zz")
    expect(has(rec().hold, "we are locked: the lock-breaker runs instead")).toBeTrue()
    expect(raw[1]).toBe("LOCKBREAK")
    shamFresh({}, "lock")
    ataxia.playersHere = { "Claes" }
    press("zz")
    expect(has(rec().hold, "the target Bob is not in the room")).toBeTrue()
    shamFresh({}, "lock")
    ataxia.afflictions.aeon = true
    press("zz")
    expect(has(rec().hold, "we have aeon")).toBeTrue()
  end)

  it("the rebound hold is a hold, and its replay opens its own pvp frame", function()
    local w = shamFresh({ paralysis = 1, impatience = 1 }, "lock")
    local held
    reboundHold = { state = { reboundLostAt = clock - 2 }, config = { REBOUND_RECOVERY = 4 },
      gate = function(fn) if not held then held = fn; return true end return false end }
    press("zz")
    expect(has(rec().hold, "rebound hold: our rebounding returns in about 2.0 s")).toBeTrue()
    local n = w.records
    held()
    pass()
    expect(w.records).toBe(n + 1)
    local r = rec()
    expect(r.pick).toBe("curse asthma +bloodlet")
    expect(has(r.facts, "via=shamanOffense.dispatch")).toBeTrue()
  end)
end)

local SHAM_WORLDS = {
  { { paralysis = 1, impatience = 1 }, "lock", "zz", {} },
  { { impatience = 1 }, "group", "sr", { charge = 2 } },
  { {}, "lock", "zz", { jinx = true } },
  { {}, "lock", "zz", { doll = false } },
  { {}, "bleed", "zz", { relapse = false, spirits = { syvis = true } } },
  { { asthma = 1, slickness = 1, anorexia = 1, impatience = 1, paralysis = 1 }, "lock", "zz", { charge = 2 } },
  { { asthma = 1, slickness = 1, anorexia = 1, impatience = 1, paralysis = 1, recklessness = 1 }, "lock", "zz", {} },
  { { haemophilia = 1 }, "damage", "zz", {} },
  { { curseward = 1 }, "lock", "zz", {} },
  { { asthma = 1, manaleech = 1 }, "lock", "zz", { spirits = { maligus = true } } },
  { {}, "lock", "zz", { jinxUsed = true, charge = 2 } },
  { {}, "tzantza", "zz", { jinx = true } },
  -- group order (2026-11-29): curse + coagulation, jinx before swiftcurse, the bare recharge
  { { haemophilia = 1, confusion = 1 }, "group", "sr", { charge = 5, bleed = 250, spirits = { aspar = true, maligus = true } } },
  { {}, "group", "sr", { charge = 5, jinx = true } },
  { {}, "group", "sr", { charge = 1 } },
}
local function shamRun(extra)
  local out = {}
  for i, c in ipairs(SHAM_WORLDS) do
    shamFresh(c[1], c[2], c[4])
    if extra then extra() end
    local okp = pcall(aliasFn[c[3]])
    pass()
    out[#out + 1] = i .. ":" .. tostring(okp) .. ":" .. table.concat(raw, "/") .. "|" .. dump(shamanOffense.state)
      .. "|" .. dump(ataxiaTemp.canJinx) .. tostring(curseCharge) .. "|" .. dump(P)
  end
  shamFresh({}, "lock")
  shamLockBreak = true
  if extra then extra() end
  pcall(aliasFn.zz); pass()
  out[#out + 1] = "lb:" .. table.concat(raw, "/") .. dump(shamanOffense.state)
  return table.concat(out, "\n")
end

describe("stage 4b Shaman: the invariant", function()
  it("log on, off and not loaded: the same sends and the same shaman state", function()
    local on = shamRun()
    local off = shamRun(function() ataxia.settings.why = { on = false } end)
    local saved, savedDecision = ataxiaWhy, ataxia_decision
    ataxiaWhy, ataxia_decision = nil, nil
    local none = shamRun()
    ataxiaWhy, ataxia_decision = saved, savedDecision
    expect(off).toBe(on)
    expect(none).toBe(on)
    expect(has(on, "curse Bob asthma invoke bloodlet Bob")).toBeTrue()
    expect(has(on, "curse Bob impatience invoke coagulation paralysis")).toBeTrue()
  end)
end)

-- ---------------------------------------------------------------------------
-- DEPTHSWALKER
-- ---------------------------------------------------------------------------
local function dwFresh(probs, mode, opts)
  local w = fresh("Depthswalker", probs)
  opts = opts or {}
  local st = depthswalker.state
  st.mode = mode or "lock"
  st.lastTarget = opts.newTarget and nil or "Bob"
  st.bellwortComplete = opts.latched or false
  st.madCapAt = nil
  st.attunedTo, st.attunedAt, st.attunePending = nil, nil, nil
  depthswalker.selections.instill, depthswalker.selections.venom = nil, nil
  depthswalker.selections.useTimeloop, depthswalker.selections.phase = false, "init"
  haveshadow = opts.shadow or false
  depdistort = false
  php, pm = opts.php or 100, opts.pm or 100
  envenomList = {}
  checkTargetLocksV3, checkTargetLocks = nil, nil
  haveWord = nil
  ataxiaTables = nil
  return w
end
local function dwState()
  return dump(depthswalker.state) .. dump(depthswalker.selections) .. dump(envenomList) .. tostring(haveshadow)
    .. tostring(php) .. tostring(pm)
end

describe("stage 4b Depthswalker: the dispatcher's own pick and its refusals", function()
  it("a fresh target, lock mode: the kelp phase reaps degeneration with curare; the finishers are refused", function()
    local w = dwFresh({}, "lock", { newTarget = true })
    press("zz")
    expect(w.records).toBe(1)
    local r = rec()
    expect(r.pick).toBe("reap degeneration curare")
    expect(has(r.pickWhy, "depthswalker.dispatch (zz, mode lock): phase kelp")).toBeTrue()
    expect(has(r.pickWhy, "kelp: clumsiness is missing (0%)")).toBeTrue()
    expect(has(r.pickWhy, "curare: paralysis is missing (0%)")).toBeTrue()
    expect(has(r.pickWhy, "chrono assert: kelp or shadow phase: no loop")).toBeTrue()
    expect(has(skipOf(r, "shadow strike"), "shield down")).toBeTrue()
    expect(has(skipOf(r, "dictate"), "target mana 100%, threshold 40%")).toBeTrue()
    expect(has(skipOf(r, "mutilate"), "no shadow claimed")).toBeTrue()
    expect(has(skipOf(r, "cull"), "health 100% (wants 35 or less)")).toBeTrue()
    expect(has(r.sent, "shadow reap Bob curare")).toBeTrue()
    print("DW TAB 1: " .. W._liveBody(r))
  end)

  it("the shadow phase with healthleech up: the leach loop (no venom); kelp refused, the venoms looked at listed", function()
    dwFresh({ clumsiness = 1, parasite = 1, healthleech = 1, paralysis = 1 }, "lock")
    press("zz")
    local r = rec()
    expect(r.pick).toBe("reap leach (timeloop)")
    expect(has(r.pickWhy, "shadow: not claimed, climb leach")).toBeTrue()
    expect(has(r.pickWhy, "leach 2/3")).toBeTrue()
    expect(has(r.pickWhy, "chrono loop boost: shadow: healthleech up (70%+), manaleech missing")).toBeTrue()
    expect(has(skipOf(r, "kelp phase"), "clumsiness is up (100%)")).toBeTrue()
    expect(has(skipOf(r, "curare"), "the target has paralysis (100%)")).toBeTrue()
    expect(has(r.sent, "chrono loop boost")).toBeTrue()
    print("DW TAB 2: " .. W._liveBody(r))
  end)

  it("the lock finisher after the opening: depression for anorexia, euphorbia for nausea; the opening is named done", function()
    dwFresh({ clumsiness = 1, justice = 1, timeloop = 1, paralysis = 1 }, "lock", { shadow = true })
    press("cc")
    local r = rec()
    expect(r.pick).toBe("reap depression euphorbia")
    expect(has(r.pickWhy, "depthswalker.dispatch (cc, mode lock): phase lock")).toBeTrue()
    expect(has(r.pickWhy, "lock: anorexia is missing (0%), the depression capstone gives it")).toBeTrue()
    expect(has(r.pickWhy, "euphorbia: nausea is missing")).toBeTrue()
    expect(has(skipOf(r, "opening"), "done: timeloop up")).toBeTrue()
  end)

  it("Dictate under its threshold, and the shield strip first: each a pick with the finishers above refused", function()
    dwFresh({ depression = 1 }, "dictate", { pm = 40 })
    press("zz")
    local r = rec()
    expect(r.pick).toBe("dictate")
    expect(has(r.pickWhy, "target mana 40%, threshold 45% (40 + 5 x 1 amplifiers at 70%)")).toBeTrue()
    expect(has(skipOf(r, "shadow strike"), "shield down")).toBeTrue()
    expect(skipOf(r, "cull")).toBeNil()
    dwFresh({ shield = 1 }, "lock", { pm = 40 })
    press("zz")
    r = rec()
    expect(r.pick).toBe("shadow strike")
    expect(has(r.pickWhy, "shield up: strip it first")).toBeTrue()
    expect(has(r.sent, "shadow strike Bob")).toBeTrue()
  end)

  -- The maintainer's rule (2026-11-29): with a shadow held and Dictate not possible, Mutilate
  -- fires at health 40 or less, any mana, before Cull. The record refuses Dictate with its reason.
  it("Mutilate with a shadow at health 40 and mana 90: Dictate refused for its mana, Cull not looked at", function()
    dwFresh({}, "lock", { shadow = true, php = 40, pm = 90 })
    press("zz")
    local r = rec()
    expect(r.pick).toBe("mutilate")
    expect(has(r.pickWhy, "shadow held, health 40% (wants 40 or less)")).toBeTrue()
    expect(has(skipOf(r, "shadow strike"), "shield down")).toBeTrue()
    expect(has(skipOf(r, "dictate"), "target mana 90%, threshold 40%")).toBeTrue()
    expect(skipOf(r, "cull")).toBeNil()
    expect(has(r.sent, "shadow mutilate Bob curare")).toBeTrue()
    -- Health 41: no Mutilate; Mutilate is refused with the health it wants.
    dwFresh({}, "lock", { shadow = true, php = 41, pm = 90 })
    press("zz")
    r = rec()
    expect(r.pick == "mutilate").toBeFalse()
    expect(has(skipOf(r, "mutilate"), "shadow held, health 41% (wants 40 or less)")).toBeTrue()
  end)

  it("silent guards speak: paralysed, aeon, the target gone (and NT)", function()
    dwFresh({}, "lock")
    ataxia.afflictions.paralysis = true
    press("zz")
    expect(has(rec().hold, "depthswalker.dispatch (zz, mode lock): we are paralysed")).toBeTrue()
    expect(#raw).toBe(0)
    dwFresh({}, "lock")
    ataxia.afflictions.aeon = true
    press("zz")
    expect(has(rec().hold, "we have aeon")).toBeTrue()
    dwFresh({}, "lock")
    ataxia.playersHere = { "Claes" }
    press("zz")
    expect(has(rec().hold, "the target Bob is not in the room: NT")).toBeTrue()
    expect(raw[1]).toBe("ALIAS nt")
  end)

  it("the rebound hold is a hold, and its replay opens its own pvp frame", function()
    local w = dwFresh({}, "lock")
    local held
    reboundHold = { state = { reboundLostAt = clock - 1 }, config = { REBOUND_RECOVERY = 4 },
      gate = function(fn) if not held then held = fn; return true end return false end }
    press("zz")
    expect(has(rec().hold, "rebound hold: our rebounding returns in about 3.0 s")).toBeTrue()
    local n = w.records
    held()
    pass()
    expect(w.records).toBe(n + 1)
    local r = rec()
    expect(r.pick).toBe("reap degeneration curare")
    expect(has(r.facts, "via=depthswalker.dispatch")).toBeTrue()
  end)
end)

local DW_WORLDS = {
  { {}, "lock", "zz", { newTarget = true } },
  { { clumsiness = 1, parasite = 1, healthleech = 1, paralysis = 1 }, "lock", "zz", {} },
  { { clumsiness = 1, justice = 1, timeloop = 1, paralysis = 1 }, "lock", "cc", { shadow = true } },
  { { depression = 1 }, "dictate", "zz", { pm = 40 } },
  { { shield = 1 }, "lock", "zz", {} },
  { { clumsiness = 1 }, "damage", "xx", { shadow = true } },
  { { clumsiness = 1, justice = 1, retribution = 1 }, "lock", "zz", { shadow = true } },
  { { clumsiness = 1, justice = 0.8, retribution = 1, timeloop = 1 }, "madpression", "zz", { shadow = true, latched = true } },
  { { clumsiness = 1, timeloop = 1, justice = 1 }, "dictate", "zz", { shadow = true, latched = true } },
  { {}, "lock", "zz", { shadow = true, php = 30, pm = 20 } },
  { {}, "lock", "zz", { php = 30 } },
  { {}, "lock", "zz", { shadow = true, php = 40, pm = 90 } },
}
local function dwRun(extra)
  local out = {}
  for i, c in ipairs(DW_WORLDS) do
    dwFresh(c[1], c[2], c[4])
    if extra then extra() end
    local okp = pcall(aliasFn[c[3]])
    pass()
    out[#out + 1] = i .. ":" .. tostring(okp) .. ":" .. table.concat(raw, "/") .. "|" .. dwState() .. "|" .. dump(P)
  end
  return table.concat(out, "\n")
end

describe("stage 4b Depthswalker: the invariant", function()
  it("log on, off and not loaded: the same sends and the same Depthswalker state", function()
    local on = dwRun()
    local off = dwRun(function() ataxia.settings.why = { on = false } end)
    local saved, savedDecision = ataxiaWhy, ataxia_decision
    ataxiaWhy, ataxia_decision = nil, nil
    local none = dwRun()
    ataxiaWhy, ataxia_decision = saved, savedDecision
    expect(off).toBe(on)
    expect(none).toBe(on)
    expect(has(on, "shadow reap Bob curare")).toBeTrue()
    -- World 10 (a shadow, health 30, mana 20): Dictate is possible, so it wins over Mutilate.
    expect(has(on, "shadow dictate Bob")).toBeTrue()
    -- World 12 (a shadow, health 40, mana 90): Dictate is not possible, so Mutilate fires.
    expect(has(on, "shadow mutilate Bob curare")).toBeTrue()
    expect(has(on, "shadow cull Bob")).toBeTrue()
  end)
end)

end)
if not ok then
  it("stage 4b (Apostate, Shaman, Depthswalker) suite loads", function() error(err, 0) end)
end

-- Restore the shared Lua state.
io = realIo
table.contains = savedContains
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
