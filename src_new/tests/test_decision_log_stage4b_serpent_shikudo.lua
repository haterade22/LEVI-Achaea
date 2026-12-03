--- test_decision_log_stage4b_serpent_shikudo.lua -- the decision log, Stage 4b, Serpent and Shikudo.
--
-- Each class dispatcher explains ITS choice inside the `pvp` frame: the attack it picked and why
-- (the lock stage, the target's afflictions, the defence to strip first), each option above it
-- that it refused with the condition that refused it, and a hold with its reason at each guard
-- return that sends nothing. A round no key started opens its own frame.
-- Runs the REAL Serpent offence (serpent/002) over the REAL tracker (017, V3 007 + 008) and the
-- REAL class gates (ataxia/007), the REAL log (034), the REAL 4a helpers (ataxia/003) and the REAL
-- send wrapper (031). Pins: the invariant (log on, off and not loaded send the same lines and leave
-- the same state, V3 included), the picks with their skips, the holds, the key in the reason.
-- One shared Lua state: every global this file replaces is restored at the end.

local mock = require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end
local realIo = io
local savedContains, savedStarts = table.contains, string.starts

for _, k in ipairs({ "serpent", "Algedonic", "lastImpulsed", "lastReboundingFlay", "lastImpatienceAttempt",
  "serpOffenseMode", "serpStrategy", "attackMode", "ekaneliaReady", "affTimers", "hSuggRequest", "hSuggActive",
  "afflictionStatesV3", "affConfigV3", "simpleAffsV3", "affCacheV3", "targetBurningLevelV3", "affLastConfirmedV3",
  "targetDefensesV3", "cureBalancesV3", "cureBalanceTimerIDsV3", "passiveCooldownsV3", "negativeConfirmTimersV3",
  "curingTable", "pariah", "ataxiaWhy", "ataxia_decision", "ataxia_sendWrapped", "ataxia_rawSend" }) do
  _G[k] = nil
end

table.contains = table.contains or function(t, v)
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
string.starts = string.starts or function(s, p) return s:sub(1, #p) == p end

local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
local LS = "src_new/scripts/levi_ataxia/levi/levi_scripts/"
local SERP = LS .. "serpent/002_Serpent_Offense.lua"

-- Clock, timers (fired by hand), files.
local clock = 100
local timers = {}
local function installClock()
  getEpoch = function() return clock end
  tempTimer = function(d, fn) timers[#timers + 1] = { d = d, fn = fn, live = true }; return #timers end
  killTimer = function(id) if timers[id] then timers[id].live = false end end
end
local function pass()
  for _, t in ipairs(timers) do
    if t.live and t.d == 0 then t.live = false; t.fn() end
  end
end
io = setmetatable({ open = function() return { write = function() end, close = function() end } end },
  { __index = realIo })
getMudletHomeDir = function() return "/home/levi" end
ataxiaVersion = "test"
lfs = nil

ataxia = { settings = { separator = "::" }, playersHere = { "Agathon" }, afflictions = {}, vitals = {},
  defences = {}, denizensHere = {} }
ataxiaTemp, tAffs, affTimers = {}, {}, {}
Algedonic = {}
installClock()

for _, f in ipairs({
  SCR .. "017_Affliction_Management.lua",
  SCR .. "affliction_tracking_core/007_Branching_State_Tracker.lua",
  SCR .. "affliction_tracking_core/008_V3_Integration.lua",
  SCR .. "ataxia/007_Pariah_things.lua",
  SCR .. "misc_scripts/034_Decision_Log.lua",
  SCR .. "ataxia/003_Queueing_Related.lua",
  SERP,
  SCR .. "monk/004_Kai_And_Kata.lua",
  LS .. "shikudo/006_CC_Shikudo_Dispatch.lua",
  LS .. "shikudo/007_CC_Shikudo_Lock.lua",
  LS .. "shikudo/011_Shikudo_Telepathy.lua",
  LS .. "shikudo/013_Shikudo_Group_Damage.lua",
}) do
  local ok, err = pcall(dofile, f)
  if not ok then error("Failed to load " .. f .. ": " .. tostring(err)) end
end
local REAL_WHY = ataxiaWhy
local REAL_DECISION = ataxia_decision
local REAL_HAVEAFF = haveAff

local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end

-- A deterministic text of a table (functions left out), for the state comparison.
local function dump(v, seen)
  seen = seen or {}
  local t = type(v)
  if t == "table" then
    if seen[v] then return "<cycle>" end
    seen[v] = true
    local keys = {}
    for k, x in pairs(v) do if type(x) ~= "function" then keys[#keys + 1] = k end end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local out = {}
    for _, k in ipairs(keys) do out[#out + 1] = tostring(k) .. "=" .. dump(v[k], seen) end
    seen[v] = nil
    return "{" .. table.concat(out, ",") .. "}"
  elseif t == "function" then
    return "<fn>"
  end
  return tostring(v)
end

-- ---------------------------------------------------------------------------
-- Serpent
-- ---------------------------------------------------------------------------
local sends = {}
local LOCK_AFF = { Blademaster = { "weariness", "weariness" }, Magi = { "haemophilia", "haemophilia" } }
local ndb = {}

-- logMode: "on", "off" (loaded, switched off) or "none" (not loaded).
local function serpWorld(logMode)
  mock.reset()
  haveAff = REAL_HAVEAFF
  clock, timers, sends = 100, {}, {}
  ndb = { Agathon = "Blademaster" }
  installClock()
  ataxiaWhy = (logMode ~= "none") and REAL_WHY or nil
  ataxia_decision = (logMode ~= "none") and REAL_DECISION or nil
  ataxia.settings = { separator = "::", why = { on = (logMode == "on"), file = false, main = false } }
  send = function(c) sends[#sends + 1] = c end
  ataxia_sendWrapped, ataxia_rawSend = nil, nil
  ataxia_proneShieldFilter, ataxia_roundDeliver = nil, nil
  dofile(SCR .. "misc_scripts/031_Traits.lua")
  ataxia_proneShieldFilter, ataxia_roundDeliver = nil, nil
  ataxiaTemp = { tarAffTimers = {}, traitGateSaid = true }
  raiseEvent, sendGMCP = function() end, function() end
  target = "Agathon"
  isTargeted = function(n) return n == target end
  updateTarget = nil
  checkTargetLocks = function() end
  -- combatQueue (ataxia/003) as a stub; like the real one it records a choice as a skip in the open frame.
  combatQueue = function()
    if ataxiaWhy and ataxiaWhy.live() then ataxiaWhy.skip("parry", "TAKEN: parry the left leg") end
    return "g body::g gold::stand::"
  end
  rTabSize = function(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end
  getLockingAffliction = function(kind)
    local row = LOCK_AFF[ndb[target]]
    if not row then return "paralyse" end
    return kind == "name" and row[1] or row[2]
  end
  ataxiaNDB_getClass = function(n) return ndb[n] or "Unknown" end
  ataxiaNDB = nil
  ataxiaEcho, zgui, cecho = function() end, nil, function() end
  Algedonic.Echo = function() end
  tAffs, affTimers = {}, {}
  tBals = { tree = true, focus = true, timers = {} }
  ataxia.afflictions = {}
  ataxia.lightwall = nil
  ataxia.playersHere = { "Agathon" }
  ataxia.vitals = { hpp = 90 }
  gmcp = { Char = { Vitals = { bal = "1", eq = "1" }, Status = { class = "Serpent" } }, Room = { Info = { num = 1 } } }
  Rebounding, Shielded, reboundHold, classDetect, tarClass = false, false, nil, nil, nil
  hypSeal2, snapped, tpinshot = nil, nil, nil
  ataxiaBasher_isMounted, omount, ataxiaBasher, ataxiaBasher_CLASS_PETS = nil, nil, nil, nil
  serpent.config.useExitBlock = false
  resetStatesV3()
  serpOffenseMode, serpStrategy = "lock", "lock"
  lastImpulsed, lastImpatienceAttempt, lastReboundingFlay = {}, 0, 0
  hSuggRequest, hSuggActive = "", ""
  serpent.hypnosis.mode = "fratricide"
  serpent.hypnosis.reset()
  serpent.hypnosis.chainId = 0   -- it only counts up (002), and the state of the runs is compared
  serpent.cureTracking = { kelpCures = 0, ginsengCures = 0, bloodrootCures = 0, focusCures = 0,
    lastReset = 0, trackingWindow = 6 }
  local s = serpent.state
  s.attackInFlight, s.firstAttack, s.dispelSent = false, false, true
  s.impatienceDelivered, s.relapsePhase, s.stupidityImpulseSent, s.voyriaSent = false, false, false, false
  s.geckoStripAttempted, s.postGeckoLockdown, s.lastRebounding = false, false, false
  s.lockReinforceSent, s.camusDelivered, s.sigilDeployed, s.pinshotSentAt = false, false, false, 0
  s.reboundingSeen, s.snakesHere, s.adderNotedFor, s.roomListSeen = false, {}, nil, false
  s.lastWieldKw, s.lastWieldBefore, s.coatingUnknown, s.groupPress = nil, nil, false, false
  s.lastBlockSentAt, s.blockedExits, s.attackSentAt, s.balSpentSinceSend = 0, {}, 0, false
  return REAL_WHY.state()
end

local function give(...) tarAffed(...) end

-- A press of zz as the alias does it (the real 4a helpers), or a bare call (no key).
local function serpPress(key, group)
  if key then
    ataxia_pvpPress(key)
    ataxia_pvpRoute("serp_ekanelia_offense", "mode lock")
  end
  serp_ekanelia_offense(group)
  if key then ataxia_pvpEnd(key) end
  pass()
end

local function serpState()
  local t = {}
  for k, v in pairs(ataxiaTemp) do if k ~= "why" then t[k] = v end end
  return dump({ serpent.state, serpent.hypnosis, lastImpulsed, lastReboundingFlay, lastImpatienceAttempt,
    serpStrategy, attackMode, envenomList, envenomListTwo, impulseReady, ekaneliaReady, softlock, hardlock,
    truelock, afflictionStatesV3, simpleAffsV3, affCacheV3, tAffs, target, t })
end

local function newest() return REAL_WHY._records(nil, 1)[1] end
local function skipOf(r, name)
  for i, n in ipairs(r.sn) do if n == name then return r.sw[i] end end
  return nil
end

-- The worlds the equivalence runs over: name, setup, press key, group flag.
local SERP_WORLDS = {
  { "a fresh lock round", function() end, "zz" },
  { "a shield to flay", function() Shielded = true end, "zz" },
  { "the kalmia reaction", function() give("clumsiness", "weariness") end, "zz" },
  { "the impatience reaction", function() give("asthma", "weariness", "slickness") end, "zz" },
  { "truelock and prone", function()
      serpent.state.voyriaSent = true
      give("anorexia", "asthma", "slickness", "impatience", "paralysis", "prone")
    end, "zz" },
  { "sileris up", function() give("asthma", "weariness", "slickness", "sileris") end, "zz" },
  { "the opener round", function() serpent.state.firstAttack, serpent.state.dispelSent = true, false end, "zz" },
  { "balance down", function() gmcp.Char.Vitals.bal = "0" end, "zz" },
  { "a round in flight", function()
      serpent.state.attackInFlight, serpent.state.attackSentAt = true, clock - 0.4
    end, "zz" },
  { "a group press, no key frame", function() serpOffenseMode = "group" end, nil, true },
  { "a target not in the room", function() ataxia.playersHere = { "Someone" } end, "zz" },
}

local ok, err = pcall(function()

describe("stage 4b Serpent: the invariant", function()
  for _, wcase in ipairs(SERP_WORLDS) do
    it("log on, off and not loaded send the same and leave the same state: " .. wcase[1], function()
      local out = {}
      for _, mode in ipairs({ "on", "off", "none" }) do
        serpWorld(mode)
        wcase[2]()
        serpPress(wcase[3], wcase[4])
        out[mode] = table.concat(sends, "\n") .. "\n#" .. serpState()
      end
      expect(out.off).toBe(out.on)
      expect(out.none).toBe(out.on)
    end)
  end

  it("a fault in the log never reaches the round", function()
    local w = serpWorld("on")
    w.frames = nil
    serpPress("zz")
    expect(#sends).toBe(1)
    expect(has(sends[1], "dstab Agathon curare")).toBeTrue()
  end)
end)

describe("stage 4b Serpent: picks, skips and holds", function()
  it("a lock-stage pick: dstab with its venoms, the strategy, and the rungs above it refused", function()
    serpWorld("on")
    serpPress("zz")
    local r = newest()
    expect(r.sys).toBe("pvp")
    expect(r.pick).toBe("dstab")
    expect(has(r.pickWhy, "serp_ekanelia_offense [zz] mode lock, lock (building the lock), no lock")).toBeTrue()
    expect(has(r.pickWhy, "curare gives paralysis (0.00)")).toBeTrue()
    expect(has(r.pickWhy, "setup lock") or has(r.pickWhy, "the standard venom order")).toBeTrue()
    expect(has(skipOf(r, "flay"), "no shield or rebounding")).toBeTrue()
    expect(has(skipOf(r, "execute"), "not truelocked (no lock)")).toBeTrue()
    expect(has(skipOf(r, "rebound pre-empt"), "no rebounding drop armed")).toBeTrue()
    expect(has(skipOf(r, "kalmia impulse"), "no clumsiness")).toBeTrue()
    expect(has(skipOf(r, "impatience impulse"), "no asthma")).toBeTrue()
    expect(has(skipOf(r, "focus push"), "no fratricide")).toBeTrue()
    expect(has(skipOf(r, "bite"), "mode lock does not bite")).toBeTrue()
    expect(skipOf(r, "impulse") ~= nil).toBeTrue()
    expect(has(skipOf(r, "gecko strip"), "no sileris or fangbarrier")).toBeTrue()
    expect(has(r.sent, "dstab Agathon curare")).toBeTrue()
    expect(r.gaps).toBeNil()
    -- The ladder: the rungs come first in their order, combatQueue's skip (recorded first) after them.
    expect(r.sn[1]).toBe("flay")
    expect(r.sn[2]).toBe("execute")
    expect(r.sn[#r.sn - 1]).toBe("parry")
    print("SERPENT TAB LINE 1: " .. REAL_WHY._liveBody(r))
  end)

  it("a strip-first pick: flay the shield, with the venom's reason; the rungs below are not listed", function()
    serpWorld("on")
    Shielded = true
    serpPress("zz")
    local r = newest()
    expect(r.pick).toBe("flay")
    expect(has(r.pickWhy, "strip the shield first (the system flag says it is up)")).toBeTrue()
    expect(has(r.pickWhy, "venom curare gives paralysis (0.00), paralysis is missing")).toBeTrue()
    expect(skipOf(r, "execute")).toBeNil()       -- below the pick: never reached
    expect(skipOf(r, "dstab")).toBeNil()
    expect(has(r.sent, "flay Agathon shield curare")).toBeTrue()
    print("SERPENT TAB LINE 2: " .. REAL_WHY._liveBody(r))
  end)

  it("the kalmia reaction is the pick when clumsiness + weariness are up and asthma is not", function()
    serpWorld("on")
    give("clumsiness", "weariness")
    serpPress("zz")
    local r = newest()
    expect(r.pick).toBe("kalmia impulse")
    expect(has(r.pickWhy, "clumsiness + weariness up, asthma missing")).toBeTrue()
    expect(has(skipOf(r, "rebound pre-empt"), "no rebounding drop armed")).toBeTrue()
  end)

  it("truelock and prone: the execute, with the joint probability", function()
    serpWorld("on")
    serpent.state.voyriaSent = true
    give("anorexia", "asthma", "slickness", "impatience", "paralysis", "prone")
    serpPress("zz")
    local r = newest()
    expect(r.pick).toBe("execute")
    expect(has(r.pickWhy, "truelock and prone together at 1.00")).toBeTrue()
    expect(has(r.pickWhy, "truelock and voyria sent: the finish")).toBeTrue()
  end)

  it("sileris up: the impulse rungs name the barrier, and the gecko strip is the pick", function()
    serpWorld("on")
    give("asthma", "weariness", "slickness", "sileris")
    serpPress("zz")
    local r = newest()
    expect(r.pick).toBe("gecko strip")
    expect(has(r.pickWhy, "sileris is up")).toBeTrue()
    expect(has(skipOf(r, "impatience impulse"), "sileris is up")).toBeTrue()
    expect(has(r.sent, "dstab Agathon gecko")).toBeTrue()
  end)

  it("the opener round: dispel and pinshot are riders (+ skips)", function()
    serpWorld("on")
    serpent.state.firstAttack, serpent.state.dispelSent = true, false
    serpPress("zz")
    local r = newest()
    expect(has(skipOf(r, "+dispel"), "a reflection would take the attack")).toBeTrue()
    expect(has(skipOf(r, "+pinshot"), "the opener")).toBeTrue()
  end)

  it("a silent guard speaks: balance down is a hold, restated by the key's end", function()
    serpWorld("on")
    gmcp.Char.Vitals.bal = "0"
    serpPress("zz")
    local r = newest()
    expect(#sends).toBe(0)
    expect(has(r.hold, "serp_ekanelia_offense [zz]: balance is down (GMCP bal 0)")).toBeTrue()
    expect(has(r.pickWhy, "-> held: serp_ekanelia_offense [zz]: balance is down")).toBeTrue()
  end)

  it("a round in flight is a hold with its seconds", function()
    serpWorld("on")
    serpent.state.attackInFlight, serpent.state.attackSentAt = true, clock - 0.4
    serpPress("zz")
    local r = newest()
    expect(has(r.hold, "the last round went 0.40 s ago with no balance drop yet")).toBeTrue()
  end)

  it("a target not in the room: the pick is a skip and the hold names the target", function()
    serpWorld("on")
    ataxia.playersHere = { "Someone" }
    serpPress("zz")
    local r = newest()
    expect(#sends).toBe(0)
    expect(has(r.hold, "Agathon is not in the room")).toBeTrue()
    expect(has(skipOf(r, "dstab"), "chosen, not sent")).toBeTrue()
  end)

  it("a round no key started (the rebound replay) opens its own frame and names the dispatcher", function()
    local w = serpWorld("on")
    expect(w.nOpen).toBe(0)
    serpPress(nil)
    local r = newest()
    expect(r.sys).toBe("pvp")
    expect(r.pick).toBe("dstab")
    expect(has(r.pickWhy, "serp_ekanelia_offense [no key]")).toBeTrue()
    expect(has(r.facts, "press=other")).toBeTrue()
    expect(has(r.facts, "strategy=lock")).toBeTrue()
  end)

  it("the rebound hold gate: a hold with the seconds until our rebounding returns", function()
    serpWorld("on")
    reboundHold = { gate = function() return true end, state = { reboundLostAt = clock - 7.9 },
      config = { REBOUND_RECOVERY = 8.5 } }
    serpPress(nil)
    local r = newest()
    expect(#sends).toBe(0)
    expect(has(r.hold, "serp_ekanelia_offense [no key]: the rebound hold: our rebounding returns in about 0.6 s")).toBeTrue()
  end)
end)


-- ---------------------------------------------------------------------------
-- Shikudo
-- ---------------------------------------------------------------------------
local function copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = copy(v) end
  return o
end
local LOCK_STATE0 = copy(shikudoLock.state)

local function skWorld(logMode, opts)
  opts = opts or {}
  mock.reset()
  clock, timers, sends = 1000, {}, {}
  installClock()
  ataxiaWhy = (logMode ~= "none") and REAL_WHY or nil
  ataxia_decision = (logMode ~= "none") and REAL_DECISION or nil
  ataxia.settings = { separator = ";", why = { on = (logMode == "on"), file = false, main = false } }
  send = function(c) sends[#sends + 1] = c end
  ataxia_sendWrapped, ataxia_rawSend = nil, nil
  ataxia_proneShieldFilter, ataxia_roundDeliver = nil, nil
  dofile(SCR .. "misc_scripts/031_Traits.lua")
  ataxia_proneShieldFilter, ataxia_roundDeliver = nil, nil
  ataxiaTemp = { traitGateSaid = true }
  ataxia.vitals = { form = opts.form or "Rain", kata = opts.kata or 3, mp = opts.mp or 4000, maxmp = 5000,
    mpp = math.floor((opts.mp or 4000) / 50) }
  ataxia.defences, ataxia.afflictions = {}, {}
  ataxia.playersHere = opts.here or { "Agathon" }
  tAffs = opts.affs or {}
  haveAff = function(a) return tAffs[a] and true or false end
  target = "Agathon"
  lb = { Agathon = { hits = { head = opts.head or 0, torso = 0, ["left arm"] = 0, ["right arm"] = 0,
    ["left leg"] = opts.ll or 0, ["right leg"] = opts.rl or 0 } } }
  tBals = { tree = true, timers = {} }
  combatQueue = function() return "" end
  reboundHold, tCity, ataxiaBasher = nil, nil, { enabled = false }
  ataxia_assessFree = function() return true end
  ataxiaNDB_getClass = function() return "Unknown" end
  ataxiaNDB = nil
  cecho, ataxiaEcho = function() end, function() end
  gmcp = { Char = { Vitals = { bal = "1", eq = "1" }, Status = { class = "Monk" }, Items = {} },
    Room = { Info = { num = 1 } } }
  shikudoLock.state = copy(LOCK_STATE0)
  shikudoDmg.state = { breathHeld = {} }
  return REAL_WHY.state()
end

-- A key as the alias does it: press, route, the dispatcher, end.
local function skPress(key, disp, fn)
  if key then
    ataxia_pvpPress(key)
    ataxia_pvpRoute(disp, nil)
  end
  fn()
  if key then ataxia_pvpEnd(key) end
  pass()
end

local function skState()
  local t = {}
  for k, v in pairs(ataxiaTemp) do if k ~= "why" then t[k] = v end end
  return dump({ t, shikudoLock.state, shikudoDmg.state, tAffs, lb, target })
end

local KILL = { prone = true, crushedthroat = true }
local SK_WORLDS = {
  { "zz: a Rain combo", {}, "zz", "shikudo.dispatch", function() shikudo.dispatch() end },
  { "zz: her shield", { affs = { shield = true } }, "zz", "shikudo.dispatch", function() shikudo.dispatch() end },
  { "zz: the kill", { affs = KILL, head = 100, form = "Gaital" }, "zz", "shikudo.dispatch", function() shikudo.dispatch() end },
  { "zz: the target is not here", { here = { "Someone" } }, "zz", "shikudo.dispatch", function() shikudo.dispatch() end },
  { "zz: an Oak combo with a transition", { form = "Oak", kata = 12, ll = 95, rl = 95 }, "zz", "shikudo.dispatch",
    function() shikudo.dispatch() end },
  { "vv: the softlock closes with impatience", { affs = { asthma = true, slickness = true, anorexia = true } },
    "vv", "shikudo.dispatchMind", function() shikudo.dispatchMind() end },
  { "vv: no MIND pick, the combo", { form = "Oak" }, "vv", "shikudo.dispatchMind", function() shikudo.dispatchMind() end },
  { "sr: the lock round", {}, "sr", "shikudoLock.dispatch", function() shikudoLock.dispatch() end },
  { "srd: no key, MIND CRUSH", {}, nil, nil, function() shikudoDmg.dispatch() end },
  { "srd: no key, no mana", { mp = 100 }, nil, nil, function() shikudoDmg.dispatch() end },
}

describe("stage 4b Shikudo: the invariant", function()
  for _, wcase in ipairs(SK_WORLDS) do
    it("log on, off and not loaded send the same and leave the same state: " .. wcase[1], function()
      local out = {}
      for _, mode in ipairs({ "on", "off", "none" }) do
        skWorld(mode, copy(wcase[2]))
        skPress(wcase[3], wcase[4], wcase[5])
        out[mode] = table.concat(sends, "\n") .. "\n#" .. skState()
      end
      expect(out.off).toBe(out.on)
      expect(out.none).toBe(out.on)
    end)
  end
end)

describe("stage 4b Shikudo: picks, skips and holds", function()
  it("a combo in Rain: the strikes, the kick's limb and reason, and what the kill waits for", function()
    skWorld("on")
    skPress("zz", "shikudo.dispatch", function() shikudo.dispatch() end)
    local r = newest()
    expect(r.sys).toBe("pvp")
    expect(r.pick).toBe("combo")
    expect(has(r.pickWhy, "shikudo.dispatch [zz] form Rain kata 3: frontkick left")).toBeTrue()
    expect(has(r.pickWhy, "kick -> left arm (Rain frontkick: the same arm until she parries it)")).toBeTrue()
    expect(has(r.pickWhy, "no transition (")).toBeTrue()
    expect(has(skipOf(r, "dispatch"), "Dispatch waits for prone, a damaged head (head 0), a crushed windpipe")).toBeTrue()
    expect(has(skipOf(r, "shatter"), "no shield")).toBeTrue()
    expect(has(r.facts, "form=Rain")).toBeTrue()
    print("SHIKUDO TAB LINE 1: " .. REAL_WHY._liveBody(r))
  end)

  it("a strip-first pick: shatter her shield", function()
    skWorld("on", { affs = { shield = true } })
    skPress("zz", "shikudo.dispatch", function() shikudo.dispatch() end)
    local r = newest()
    expect(r.pick).toBe("shatter")
    expect(has(r.pickWhy, "her shield is up (tAffs.shield): shatter it first")).toBeTrue()
    expect(skipOf(r, "dispatch") ~= nil).toBeTrue()
  end)

  it("the kill: dispatch, with the three conditions met", function()
    skWorld("on", { affs = KILL, head = 100, form = "Gaital" })
    skPress("zz", "shikudo.dispatch", function() shikudo.dispatch() end)
    local r = newest()
    expect(r.pick).toBe("dispatch")
    expect(has(r.pickWhy, "the kill: prone, a damaged head and a crushed windpipe (head 100")).toBeTrue()
  end)

  it("an Oak combo at its cap with prepped legs: the transition and its reason", function()
    skWorld("on", { form = "Oak", kata = 12, ll = 95, rl = 95 })
    skPress("zz", "shikudo.dispatch", function() shikudo.dispatch() end)
    local r = newest()
    expect(r.pick).toBe("combo")
    expect(has(r.pickWhy, "transition Gaital (Oak at its cap, both legs prepped: Gaital finishes the head with the needle)")).toBeTrue()
    print("SHIKUDO TAB LINE 2: " .. REAL_WHY._liveBody(r))
  end)

  it("vv: the MIND pick with the picker's own reason", function()
    skWorld("on", { affs = { asthma = true, slickness = true, anorexia = true } })
    skPress("vv", "shikudo.dispatchMind", function() shikudo.dispatchMind() end)
    local r = newest()
    expect(r.pick).toBe("mind")
    expect(has(r.pickWhy, "shikudo.dispatchMind [vv] form Rain kata 3: mind impatience Agathon: closes the lock: no FOCUS")).toBeTrue()
  end)

  it("vv with no MIND pick: the mind skip says why, and the combo is the pick", function()
    skWorld("on", { form = "Oak" })
    skPress("vv", "shikudo.dispatchMind", function() shikudo.dispatchMind() end)
    local r = newest()
    expect(r.pick).toBe("combo")
    expect(has(r.pickWhy, "shikudo.dispatch [vv]")).toBeTrue()
    expect(has(skipOf(r, "mind"), "no MIND command fits; the combo instead")).toBeTrue()
  end)

  it("sr: the lock round's combo, with the mind and kill skips", function()
    skWorld("on")
    skPress("sr", "shikudoLock.dispatch", function() shikudoLock.dispatch() end)
    local r = newest()
    expect(has(r.pickWhy, "shikudoLock.dispatch [sr]")).toBeTrue()
    expect(has(skipOf(r, "kill"), "phase SOFTLOCK: no truelock yet")).toBeTrue()
    expect(has(skipOf(r, "shatter"), "no shield")).toBeTrue()
  end)

  it("srd with no key: its own frame, MIND CRUSH, the kill and crescent skips", function()
    local w = skWorld("on")
    expect(w.nOpen).toBe(0)
    skPress(nil, nil, function() shikudoDmg.dispatch() end)
    local r = newest()
    expect(r.sys).toBe("pvp")
    expect(r.pick).toBe("crush")
    expect(has(r.pickWhy, "shikudoDmg.dispatch [no key] form Rain")).toBeTrue()
    expect(has(skipOf(r, "crescent"), "form Rain, not Maelstrom")).toBeTrue()
    expect(has(r.facts, "press=other")).toBeTrue()
  end)

  it("a silent guard speaks: srd with no mana and no kai is a hold", function()
    skWorld("on", { mp = 100 })
    skPress(nil, nil, function() shikudoDmg.dispatch() end)
    local r = newest()
    expect(#sends).toBe(0)
    expect(has(r.hold, "shikudoDmg.dispatch [no key]: no attack: a MIND CRUSH would take mana under its floor")).toBeTrue()
  end)

  it("a silent guard speaks: the target not in the room is a hold with the guard's reason", function()
    skWorld("on", { here = { "Someone" } })
    skPress("zz", "shikudo.dispatch", function() shikudo.dispatch() end)
    local r = newest()
    expect(#sends).toBe(0)
    expect(has(r.hold, "shikudo.dispatch [zz]: Agathon is not here: nothing is sent")).toBeTrue()
  end)

  it("the rebound hold gate on zz is a hold", function()
    skWorld("on")
    reboundHold = { gate = function() return true end }
    skPress("zz", "shikudo.dispatch", function() shikudo.dispatch() end)
    local r = newest()
    expect(has(r.hold, "shikudo.dispatch [zz]: the rebound hold")).toBeTrue()
  end)

  it("the rebound replay of zz (no key) opens its own frame and names the dispatcher", function()
    local w = skWorld("on")
    expect(w.nOpen).toBe(0)
    skPress(nil, nil, function() shikudo.dispatch() end)
    local r = newest()
    expect(r.sys).toBe("pvp")
    expect(r.pick).toBe("combo")
    expect(has(r.pickWhy, "shikudo.dispatch [no key]")).toBeTrue()
  end)

  it("the rebound replay of vv (no key) opens its own frame", function()
    skWorld("on", { affs = { asthma = true, slickness = true, anorexia = true } })
    skPress(nil, nil, function() shikudo.dispatchMind() end)
    local r = newest()
    expect(r.pick).toBe("mind")
    expect(has(r.pickWhy, "shikudo.dispatchMind [no key]")).toBeTrue()
  end)
end)

end)
if not ok then
  it("stage 4b suite loads", function() error(err, 0) end)
end

-- Restore the shared Lua state.
io = realIo
table.contains, string.starts = savedContains, savedStarts
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
