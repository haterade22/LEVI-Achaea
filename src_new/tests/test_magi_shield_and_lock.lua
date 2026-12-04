--- test_magi_shield_and_lock.lua -- our Magi against a shield, and what the water route needs for its kill
--
-- From the classleads #96 (METEORITE), #205 (GLACIATE), #207 (OVERLOAD) and #208 (PEBBLE), checked against our own
-- Magi fights: kb/raw/logs/ours/2026-12-01_091132_Aegoth.log and 2026-12-02_105932_Aegoth.log. The REAL scripts,
-- V3 tracker, trigger patterns and bodies, and the mm alias run here. The rows are real; no log has a frozen or a
-- pure meteorite that found a shield, so those two use the row of our trigger. No log has a glaciate or an overload.
-- Every global this file changes is restored at the end.

local TL = dofile("src_new/tests/trigger_lib.lua")
local before = {}
for k, v in pairs(_G) do before[k] = v end
local savedContains = table.contains

local LEVI = "src_new/scripts/levi_ataxia/levi/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/general/"
local MM = "src_new/aliases/levi_ataxia/for_levi/levi_062424/magi_things/006_Magi_Mode.lua"
local NAME = "Xylarys"
local now, sent, echoes, errText = 5000, {}, {}, nil

local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end
local function body(p) return assert((loadstring or load)(read(p):match("%]%]%-%-\r?\n(.*)$"), "=" .. p)) end

-- One physical row of the game through one real trigger. false when no pattern matches it.
local function row(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  if not m then return false end
  line, matches = text, m
  body(TRIG .. file)()
  return true
end

local ok, err = pcall(function()

magi = nil
for _, k in ipairs({ "afflictionStatesV3", "affConfigV3", "simpleAffsV3", "affCacheV3", "targetBurningLevelV3",
  "affLastConfirmedV3", "targetDefensesV3", "cureBalancesV3", "cureBalanceTimerIDsV3", "passiveCooldownsV3",
  "negativeConfirmTimersV3", "tAffsV2", "tAffStacksV2" }) do _G[k] = nil end
ataxia = { afflictions = {}, settings = {}, vitals = {} }
ataxiaTemp, tAffs, affTimers = {}, {}, {}
ataxiaBasher = { enabled = false }
target, partyrelay, targetHealth, php, ataxiaWhy, vibes_inRoom = NAME, true, nil, nil, nil, {}
gmcp = { Char = { Status = { class = "Magi" }, Vitals = { bal = "1", eq = "1", charstats = {} } } }
getEpoch = function() return now end
send = function(c) sent[#sent + 1] = c end
cecho = function(s) echoes[#echoes + 1] = s end
echo, ataxiaEcho, decho = cecho, cecho, cecho
raiseEvent, checkTargetLocks = function() end, function() end
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end
tempTimer = function() return 1 end
killTimer = function() end
for _, f in ipairs({ "ataxia/017_Affliction_Management.lua",
  "ataxia/affliction_tracking_core/007_Branching_State_Tracker.lua",
  "ataxia/affliction_tracking_core/008_V3_Integration.lua",
  "ataxia/014_Balance_Timers.lua",
  "levi_scripts/mage/001_Resonance.lua", "levi_scripts/mage/004_Magi_Offense.lua" }) do dofile(LEVI .. f) end
table.contains = table.contains or function(t, v)
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
ataxia_partyCallAllowed = function() return true end
ataxia_isCalledAff = function() return false end
get_resonance = nil   -- the levels are written straight into magi.resonance here

-- The target's afflictions, given through the real tracker (a shield is one it tracks apart).
local function affs(list)
  tAffs = {}
  resetStatesV3()
  for _, a in ipairs(list or {}) do
    if a == "frozen" then applyAffV3("shivering") end   -- V3 takes the first "frozen" as the shiver
    tAffs[a] = true
    applyAffV3(a)
  end
end
local function world(o)
  now = now + 100
  target, sent, echoes = NAME, {}, {}
  magi.offense.reset()
  local st = magi.offense.state
  st.sentAt, st.mode, st.scalded, st.conflagrated = nil, o.mode or "fire", o.scalded or false, o.conflagrated or false
  st.calcifiedTorso, st.lastCall, st.partyrelay = o.calcified or false, nil, true
  ataxiaTemp = {}
  targetHealth, php = o.hp, nil
  -- Destroy reads only a reading stamped for this target (plan S): an hp given is our ASSESS of it, just now.
  if o.hp then ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = o.hp, NAME, now end
  gmcp.Char.Vitals.eq = "1"
  magi.resonance = { air = 0, earth = 0, fire = 0, water = 0 }
  for k, v in pairs(o.reso or {}) do magi.resonance[k] = v end
  affs(o.affs)
end
-- The spell of one press, out of the command that went to the server.
local function press()
  sent = {}
  magi.offense.state.sentAt = nil
  magi.offense.dispatch()
  return sent[#sent] and (sent[#sent]:match("freestand (.-);?:?:?assess") or sent[#sent]):gsub(" at " .. NAME, "") or nil
end
local function has(a) return haveAff(a) and true or false end
local function mm(arg) matches = { "mm " .. arg, arg }; body(MM)() end

local CAST = "You gesture imperiously towards %s, casting forth your arcane will to bring forth a %s meteorite to smite him in the next 4 seconds."
local NONE = "You sense your arcane work unravel as no wards are found to shatter."

describe("P2: a meteorite, or erode when a kill waits behind the shield", function()
  it("a meteorite that can grow a plane, also while one is in flight (the cast itself afflicts)", function()
    world({ mode = "group", affs = { "shield" }, reso = { fire = 1 } })
    expect(press()).toBe("cast meteorite flaming 4")
    -- 11:04:11.732: the second cast went at Xylarys's shield, 2.2 s after the first, and gave sensitivity and blistered.
    expect(row("024_Meteorite.lua", CAST:format(NAME, "flaming"))).toBeTrue()
    now = now + 1.9
    magi.resonance = { air = 1, earth = 0, fire = 2, water = 0 }
    expect(press()).toBe("cast meteorite flaming 4")
  end)

  it("destroy is ready: erode, not a destroy at the shield", function()
    world({ conflagrated = true, hp = 30, affs = { "burning", "shield" }, reso = { fire = 1 } })
    expect(press()).toBe("cast erode maintain")
    affs({ "burning" })
    expect(press()).toBe("cast destroy")
  end)

  it("stormhammer range: erode at 25%, in group mode at 50%", function()
    world({ hp = 25, affs = { "shield" }, reso = { fire = 1 } })
    expect(press()).toBe("cast erode maintain")
    world({ hp = 45, affs = { "shield" }, reso = { fire = 1 } })
    expect(press()).toBe("cast meteorite flaming 4")
    world({ mode = "group", hp = 45, affs = { "shield" }, reso = { fire = 1 } })
    expect(press()).toBe("cast erode maintain")
  end)

  it("P3's glaciate is ready: erode; frozen alone is not a kill outside the water route", function()
    world({ affs = { "shield", "frozen", "hypothermia" }, reso = { fire = 1, water = 2, air = 2 } })
    expect(press()).toBe("cast erode maintain")
    world({ affs = { "shield", "frozen" }, reso = { fire = 1, water = 2, air = 2 } })
    expect(press()).toBe("cast meteorite flaming 4")
  end)

  it("a calcified torso at earth 3: pure only while air can grow, then frozen, then erode", function()
    world({ calcified = true, affs = { "shield" }, reso = { earth = 3, air = 2 } })
    expect(press()).toBe("cast meteorite pure 4")
    world({ calcified = true, affs = { "shield" }, reso = { earth = 3, air = 3 } })
    expect(press()).toBe("cast meteorite frozen 4")
    world({ calcified = true, affs = { "shield" }, reso = { earth = 3, air = 3, water = 3 } })
    expect(press()).toBe("cast erode maintain")
  end)

  it("salve mode builds earth first", function()
    world({ mode = "salve", affs = { "shield" }, reso = { fire = 1, earth = 1 } })
    expect(press()).toBe("cast meteorite pure 4")
    world({ mode = "salve", affs = { "shield" }, reso = { fire = 1, earth = 3 } })
    expect(press()).toBe("cast meteorite flaming 4")
  end)
end)

describe("P2 in the water route: only the planes its bonk wants", function()
  local function ww(o) o.mode = "waterroute"; o.affs = o.affs or {}; table.insert(o.affs, "shield"); world(o); return press() end

  it("water to 2, then earth to 1 on a scalded target, then fire, then erode", function()
    expect(ww({ reso = { water = 1, fire = 1 } })).toBe("cast meteorite frozen 4")
    expect(ww({ scalded = true, reso = { water = 2, fire = 1 } })).toBe("cast meteorite pure 4")
    -- Not scalded: the magma that comes next brings the earth, and a pure one now would make it 2.
    expect(ww({ reso = { water = 2, fire = 1 } })).toBe("cast meteorite flaming 4")
    expect(ww({ scalded = true, reso = { water = 2, fire = 1, earth = 1 } })).toBe("cast meteorite flaming 4")
    expect(ww({ scalded = true, reso = { water = 2, fire = 3, earth = 1 } })).toBe("cast erode maintain")
  end)

  it("slick or frozen behind the shield: erode", function()
    expect(ww({ affs = { "slickness" }, reso = { water = 1 } })).toBe("cast erode maintain")
    expect(ww({ affs = { "frozen" }, reso = { water = 2, air = 2 } })).toBe("cast erode maintain")
  end)
end)

describe("024: what a meteorite does when it comes down", function()
  it("the cast row is read when the server wraps it, for a long name too", function()
    for _, who in ipairs({ NAME, "Abcdefghijklmno" }) do
      world({})
      expect(row("024_Meteorite.lua", TL.wrap(CAST:format(who, "flaming"), 119)[1])).toBeTrue()
      expect(ataxiaTemp.magiMeteors[1].who).toBe(who)
      expect(ataxiaTemp.magiMeteors[1].due).toBe(now + 4)
    end
  end)

  it("a delay that was typed by hand is read from the row", function()
    world({})
    row("024_Meteorite.lua", (CAST:format(NAME, "pure"):gsub("next 4", "next 9")))
    expect(ataxiaTemp.magiMeteors[1].due).toBe(now + 9)
  end)

  it("no wards found: the shield of the one it was for is down", function()
    -- 2026-12-02_105932_Aegoth.log 11:04:09.562 and 11:04:13.513
    world({ affs = { "shield" } })
    row("024_Meteorite.lua", CAST:format(NAME, "flaming"))
    now = now + 3.95
    expect(row("024_Meteorite.lua", NONE)).toBeTrue()
    expect(has("shield")).toBeFalse()
    expect(#ataxiaTemp.magiMeteors).toBe(0)
  end)

  it("a target change in between: the new target keeps its shield", function()
    world({})
    row("024_Meteorite.lua", CAST:format("Kushy", "pure"))
    affs({ "shield" })
    now = now + 3.5
    row("024_Meteorite.lua", NONE)
    expect(has("shield")).toBeTrue()
  end)

  it("two in flight at two people: each answer goes to its own", function()
    world({ affs = { "shield" } })
    row("024_Meteorite.lua", CAST:format("Kushy", "pure"))
    now = now + 1.9
    row("024_Meteorite.lua", CAST:format(NAME, "flaming"))
    now = now + 1.6
    row("024_Meteorite.lua", NONE)
    expect(has("shield")).toBeTrue()
    now = now + 2
    row("024_Meteorite.lua", NONE)
    expect(has("shield")).toBeFalse()
  end)

  it("a strike takes its own entry, and one that never answered (a dead target) is dropped", function()
    world({ affs = { "shield" } })
    row("024_Meteorite.lua", CAST:format("Dunn", "flaming"))     -- Dunn died at 09:13:41: no answer came
    now = now + 5.5
    row("024_Meteorite.lua", CAST:format(NAME, "flaming"))
    now = now + 3.7
    -- 11:04:15.472
    expect(row("024_Meteorite.lua", "A flaming meteorite smashes through the magical shield surrounding Xylarys in an explosion of translucent shards and fire.")).toBeTrue()
    expect(has("shield")).toBeFalse()
    expect(has("burning")).toBeTrue()
    expect(#ataxiaTemp.magiMeteors).toBe(0)
  end)

  it("a strike that names the second one leaves the first one's entry", function()
    world({ affs = { "shield" } })
    row("024_Meteorite.lua", CAST:format("Kushy", "pure"))
    now = now + 0.2
    row("024_Meteorite.lua", CAST:format(NAME, "flaming"))
    now = now + 3.5
    row("024_Meteorite.lua", "A flaming meteorite smashes through the magical shield surrounding Xylarys in an explosion of translucent shards and fire.")
    expect(#ataxiaTemp.magiMeteors).toBe(1)
    expect(ataxiaTemp.magiMeteors[1].who).toBe("Kushy")
  end)

  it("no cast noted (a reload): our target, as before", function()
    world({ affs = { "shield" } })
    row("024_Meteorite.lua", NONE)
    expect(has("shield")).toBeFalse()
  end)

  -- The game wraps these rows at 119 to 124 columns. The pure one has 128 with this name.
  it("the first row of a wrapped landing is enough, for each kind", function()
    for _, x in ipairs({ { "A meteorite smashes through the translucent", "Pure" }, { "A flaming meteorite smashes through the magical", "Flaming" },
      { "A frozen meteorite smashes through the magical", "Frozen" } }) do
      local said = {}
      local relay = magi.offense.ptRelay
      magi.offense.ptRelay = function(m) said[#said + 1] = m end
      expect(row("024_Meteorite.lua", x[1] .. " shield surrounding Xylarys in an explosion of translucent shards and")).toBeTrue()
      magi.offense.ptRelay = relay
      expect(#said).toBe(1)
      expect(said[1]:find("Meteorite " .. x[2], 1, true) ~= nil).toBeTrue()
    end
  end)

  local FROZEN = "A frozen meteorite smashes through the magical shield surrounding Xylarys in an explosion of translucent shards and chill."
  it("frozen: one level of freeze, and the party hears which", function()
    for _, c in ipairs({ { {}, "nocaloric", "insulation stripped", "shivering" },
                         { { "nocaloric" }, "shivering", "shivering", "frozen" },
                         { { "nocaloric", "shivering" }, "frozen", "frozen" } }) do
      local had = { unpack(c[1]) }
      had[#had + 1] = "shield"
      world({ affs = had })
      expect(row("024_Meteorite.lua", FROZEN)).toBeTrue()
      expect(has(c[2])).toBeTrue()
      if c[4] then expect(has(c[4])).toBeFalse() end
      expect(table.concat(sent, "|")).toContain("Meteorite Frozen (shield stripped + " .. c[3] .. ")")
    end
  end)

  it("frozen at frostbite and insulation: both at once, and the frostbite is gone", function()
    world({ affs = { "shield", "frostbite" } })
    row("024_Meteorite.lua", FROZEN)
    expect(has("nocaloric")).toBeTrue()
    expect(has("shivering")).toBeTrue()
    expect(has("frostbite")).toBeFalse()
  end)

  it("pure: the party hears of a broken limb, and the tracker guesses none", function()
    world({ affs = { "shield" } })
    row("024_Meteorite.lua", "A meteorite smashes through the translucent shield surrounding Xylarys in an explosion of translucent shards and snapping bones.")
    expect(has("shield")).toBeFalse()
    for _, l in ipairs({ "brokenleftleg", "brokenrightleg", "brokenleftarm", "brokenrightarm" }) do expect(has(l)).toBeFalse() end
    expect(table.concat(sent, "|")).toContain("Meteorite Pure (shield stripped + one broken limb)")
  end)
end)

describe("the water route's glaciate: water and air at 2 first", function()
  local F = { "slickness", "paralysis", "anorexia", "fulminated", "frozen", "shivering", "nocaloric" }
  it("under 2 in either plane: a freeze, which grows both; then glaciate, and the same for hypothermia", function()
    world({ mode = "waterroute", affs = F, reso = { water = 1, air = 2 } })
    expect(press()).toBe("cast freeze")
    world({ mode = "waterroute", affs = F, reso = { water = 2, air = 1 } })
    expect(press()).toBe("cast freeze")
    magi.offense.config.glaciateKillAt = false
    expect(press()).toBe("cast freeze")
    magi.resonance.air = 2
    expect(press()).toBe("cast hypothermia")
    magi.offense.config.glaciateKillAt = 100
    expect(press()).toBe("cast glaciate")
  end)
end)

describe("the water route's overload (off until the player turns it on)", function()
  local PIECES = { "slickness", "anorexia", "fulminated" }   -- the bonk without its paralysis
  local RESO = { water = 1, air = 1, earth = 2, fire = 0 }
  local function bonked(list) world({ mode = "waterroute", affs = list or PIECES, reso = RESO }); vibes_inRoom = { creeps = true, lullaby = true, tremors = true } end

  it("off: the round is as it was", function()
    ataxia.settings.magiOverload = nil
    bonked()
    expect(press()).toBe("cast freeze")
    mm("overload")
    expect(table.concat(echoes, "\n")).toContain("OFF")
  end)

  it("mm overload on: the missing piece, with a vibration that does not hurt us", function()
    mm("overload on")
    expect(ataxia.settings.magiOverload).toBeTrue()
    bonked()
    expect(press()).toBe("vibe destabilise lullaby Xylarys paralysis")
    expect(table.concat(echoes, "\n")).toContain("Overload paralysis")
    bonked({ "slickness", "paralysis", "fulminated" })
    expect(press()).toBe("vibe destabilise lullaby Xylarys anorexia")
    vibes_inRoom = { creeps = true, dissonance = true }
    bonked()
    vibes_inRoom = { creeps = true, dissonance = true }
    expect(press()).toBe("cast freeze")
  end)

  it("not with two pieces missing, and not when the lock is on", function()
    bonked({ "slickness", "fulminated" })
    expect(press()).toBe("cast freeze")
    bonked({ "slickness", "paralysis", "anorexia", "fulminated" })
    expect(press()).toBe("cast freeze")
  end)

  it("one try per bonk: the same round while it waits in the queue, then never again until the next mudslide", function()
    bonked()
    -- Queued ahead, 0.7 s before the equilibrium returns: a press 0.5 s later must not put a freeze in its place.
    gmcp.Char.Vitals.eq = "0"
    ataxiaTemp.recovery = { eq = now + 0.7 }
    ataxiaTemp.wieldedItems = { ["569815"] = "a primordial staff", ["45368"] = "a Shield of Absorption" }
    expect(press()).toBe("vibe destabilise lullaby Xylarys paralysis")
    now = now + 0.5
    expect(press()).toBe("vibe destabilise lullaby Xylarys paralysis")
    now = now + 2
    gmcp.Char.Vitals.eq = "1"
    expect(press()).toBe("cast freeze")
    -- The next bonk gives another try.
    affs({}); magi.offense.state.scalded = true
    magi.resonance = { water = 2, air = 1, earth = 1, fire = 3 }
    expect(press()).toBe("cast mudslide")
    affs(PIECES); magi.resonance = RESO
    expect(press()).toBe("vibe destabilise tremors Xylarys paralysis") -- the lullaby is spent
  end)

  it("asking for the stage word or the status spends nothing", function()
    bonked()
    magi.offense.stageWord()
    magi.offense.status()
    expect(magi.offense.state.overload).toBeNil()
    expect(table.concat(echoes, "\n")).toContain("Overload: <green>ON")
  end)

  it("a target change ends it, and mm overload off turns it off", function()
    bonked()
    press()
    magi.offense.reset()
    expect(magi.offense.state.overload).toBeNil()
    local left = vibes_inRoom
    bonked(); vibes_inRoom = left
    expect(press()).toBe("vibe destabilise tremors Xylarys paralysis") -- the first one is spent for the next target too
    magi.offense.reset()
    mm("overload off")
    expect(ataxia.settings.magiOverload).toBeFalse()
    bonked()
    expect(press()).toBe("cast freeze")
  end)

  it("everything we echo is ASCII", function()
    mm("overload on"); mm("overload off")
    expect(table.concat(echoes, "\n"):find("[\128-\255]")).toBeNil()
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
table.contains = savedContains
if not ok then error(err, 0) end
