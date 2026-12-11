--- test_basher_noflee.lua — Unit tests for no-flee area handling (Mnemosyne / World Tree)
-- Loads the real basher functions file and exercises ataxiaBasher_isNoFleeArea()
-- and ataxiaBasher_dangerLevel() to confirm no-flee areas shield instead of flee,
-- while normal areas still flee (regression).

local mock = require("mock_mudlet")

-- ----------------------------------------------------------------------------
-- Stub project globals the basher functions file expects
-- ----------------------------------------------------------------------------
function ataxiaEcho(...) end
function get_Battlerage() end
function ataxiaBasher_canShield() return true end
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end

ataxia = ataxia or {}
ataxia.settings = ataxia.settings or { separator = "::" }
ataxia.vitals = { hpp = 100, maxhp = 5000, rage = 0 }
ataxia.afflictions = {}
ataxia.defences = {}

ataxiaBasher = ataxiaBasher or {}
ataxiaTemp = ataxiaTemp or {}
gmcp = { Room = { Info = { area = "" } } }

local function setArea(a) gmcp.Room.Info.area = a end

-- Load the real basher functions (defines the functions under test)
local basher_file = "src_new/scripts/levi_ataxia/levi/ataxia/basher/001_Bashing_Functions.lua"
local ok, err = pcall(dofile, basher_file)
if not ok then error("Failed to load basher functions file: " .. tostring(err)) end

-- Reset per-test state to a calm baseline
local function baseline()
  ataxia.vitals = { hpp = 100, maxhp = 5000, rage = 0 }
  ataxia.afflictions = {}
  ataxia.defences = {}
  ataxiaTemp.bashFlee = false
  ataxiaTemp.mnemLeftTimer = nil
  ataxiaTemp.mnemSurveyPending = nil
  ataxiaTemp.mnemSurveyTries = nil
  ataxiaTemp.mnemSurveyStunned = nil
  ataxiaBasher.inMnemosyne = false
  ataxiaBasher.fleeThresholdPct = 25
  ataxiaBasher.shieldThresholdPct = 40
  ataxiaBasher_dmgSamples = {}
  setArea("Test Bashing Area")
end

local function spikeDamage()
  -- Two samples well above the 60%-of-maxhp threshold (3000 for maxhp 5000)
  ataxiaBasher_dmgSamples = { { getEpoch(), 2000 }, { getEpoch(), 2000 } }
end

-- ----------------------------------------------------------------------------
describe("ataxiaBasher_isNoFleeArea", function()

  it("returns true for the World Tree", function()
    baseline()
    expect(ataxiaBasher_isNoFleeArea("the Fathomless Expanse of the World Tree")).toBeTrue()
  end)

  it("returns true when the Mnemosyne flag is set (empty area)", function()
    baseline()
    ataxiaBasher.inMnemosyne = true
    expect(ataxiaBasher_isNoFleeArea("")).toBeTrue()
  end)

  it("returns false for a normal area with the flag off", function()
    baseline()
    expect(ataxiaBasher_isNoFleeArea("Test Bashing Area")).toBeFalse()
  end)

end)

describe("ataxiaBasher_dangerLevel — no-flee behavior", function()

  it("normal area: low HP flees (regression)", function()
    baseline()
    ataxia.vitals.hpp = 20
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
  end)

  it("normal area: extreme damage flees (regression)", function()
    baseline()
    ataxia.vitals.hpp = 80
    spikeDamage()
    expect(ataxiaBasher_dangerLevel()).toBe("flee")
  end)

  it("Mnemosyne: low HP shields instead of fleeing", function()
    baseline()
    ataxiaBasher.inMnemosyne = true
    setArea("")
    ataxia.vitals.hpp = 20
    expect(ataxiaBasher_dangerLevel()).toBe("shield")
  end)

  it("Mnemosyne: extreme damage shields instead of fleeing", function()
    baseline()
    ataxiaBasher.inMnemosyne = true
    setArea("")
    ataxia.vitals.hpp = 80
    spikeDamage()
    expect(ataxiaBasher_dangerLevel()).toBe("shield")
  end)

  it("Mnemosyne: healthy with no spike still attacks", function()
    baseline()
    ataxiaBasher.inMnemosyne = true
    setArea("")
    ataxia.vitals.hpp = 90
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
  end)

end)

-- ── Mnemosyne presence is SURVEY-verified, never inferred from the area ──────────────────
-- A non-empty area is only a hint. DEMENTIA hallucinates a real environment/area while we are
-- still in the tower, and believing it drops no-flee mid-climb -- a death in an instance you
-- cannot flee. The flag is also serialized with ataxiaBasher, so it can be stale-ON in the real
-- world (suppressing flee where we want it). A free SURVEY settles both: trigger 351 confirms
-- ("You are in wading the Mnemosyne."), otherwise the window expires and we really did leave.
describe("Mnemosyne presence verification (dementia / stale flag)", function()

  local function armedCount()
    local n = 0
    for _ in pairs(mock.active_timers) do n = n + 1 end
    return n
  end

  it("asks SURVEY rather than clearing the flag on a possibly-hallucinated area", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mnemLeftMaybe()
    expect(table.contains(mock.sent_commands, "survey")).toBeTrue()
    expect(ataxiaBasher.inMnemosyne).toBeTrue()                -- never cleared on a guess
    expect(ataxiaBasher_isNoFleeArea("Forest")).toBeTrue()     -- no-flee HELD during the window
  end)

  it("is a no-op when we are not flagged as in Mnemosyne", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = false
    ataxiaBasher_mnemLeftMaybe()
    expect(#mock.sent_commands).toBe(0)
  end)

  it("does not spam SURVEY while a window is already open", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mnemLeftMaybe()
    ataxiaBasher_mnemLeftMaybe()
    ataxiaBasher_mnemLeftMaybe()
    expect(#mock.sent_commands).toBe(1)
  end)

  it("KEEPS the flag when SURVEY confirms the Mnemosyne (the dementia case)", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mnemLeftMaybe()
    expect(armedCount()).toBe(1)
    ataxiaBasher_mnemStillHere()                  -- trigger 351 saw the truth line
    expect(armedCount()).toBe(0)                  -- pending clear cancelled
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
    expect(ataxiaBasher_isNoFleeArea("Forest")).toBeTrue()
  end)

  it("clears the flag when nothing confirms in three windows (really left / stale flag)", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mnemLeftMaybe()
    ataxiaBasher_mnemLeftConfirm()                -- window 1 expired, no 351
    ataxiaBasher_mnemLeftConfirm()                -- window 2
    ataxiaBasher_mnemLeftConfirm()                -- window 3
    expect(ataxiaBasher.inMnemosyne).toBeFalse()
    expect(ataxiaBasher_isNoFleeArea("Test Bashing Area")).toBeFalse()
    expect(#mock.sent_commands).toBe(3)
  end)

  it("can ask again after a window closes", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mnemLeftMaybe()
    ataxiaBasher_mnemLeftConfirm()
    ataxiaBasher_mnemLeftConfirm()
    ataxiaBasher_mnemLeftConfirm()                -- left after three silent windows
    ataxiaBasher.inMnemosyne = true               -- back inside
    ataxiaBasher_mnemLeftMaybe()
    expect(#mock.sent_commands).toBe(4)
  end)

  -- Death 2026-12-03 (ripple 41, demented, fake area "Ascending Mount Tehwet"): a stun fell into the
  -- window of the SURVEY, no reply came, and ONE silent window dropped no-flee mid-fight.
  it("one unanswered SURVEY sent while stunned does not take us out; it asks again", function()
    baseline(); mock.reset()
    local savedStun = ataxia.afflictions.stun
    ataxiaBasher.inMnemosyne = true
    setArea("Ascending Mount Tehwet")
    ataxia.afflictions.stun = true
    ataxiaBasher_mnemLeftMaybe()                  -- sent while stunned
    ataxia.afflictions.stun = nil                 -- "You are no longer stunned."
    ataxiaBasher_mnemLeftConfirm()                -- the 2 s window ends in silence
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
    expect(#mock.sent_commands).toBe(2)           -- a second SURVEY went out
    expect(armedCount() >= 1).toBeTrue()          -- with a new window
    ataxiaBasher_mnemStillHere()                  -- 351: "You are in wading the Mnemosyne."
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
    expect(ataxiaTemp.mnemSurveyTries).toBeNil()
    expect(ataxiaBasher_areaKey()).toBe("")       -- the tower's target list still applies
    -- the stunned window did not count: three more silent windows are needed to leave
    ataxiaBasher_mnemLeftMaybe()
    ataxiaBasher_mnemLeftConfirm()
    ataxiaBasher_mnemLeftConfirm()
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
    ataxiaBasher_mnemLeftConfirm()
    expect(ataxiaBasher.inMnemosyne).toBeFalse()
    ataxia.afflictions.stun = savedStun
  end)

  -- Creville's Legacy (attack 20% faster, INCURABLE dementia) fakes gmcp.Room.Info wholesale,
  -- so only a SURVEY naming a real place may take us out -- trigger 352 -> mnemLeftFor().
  it("SURVEY naming a real place takes us out (trigger 352)", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mnemLeftMaybe()                  -- arms the ask
    ataxiaBasher_mnemLeftFor("the Northern Ithmia")
    expect(ataxiaBasher.inMnemosyne).toBeFalse()
    expect(armedCount()).toBe(0)                  -- definitive answer closes the window
  end)

  -- The blast-radius guard: an unrelated "You are in ..." line must never eject us mid-climb.
  it("ignores a survey answer we did not ask for", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = true               -- no mnemLeftMaybe() -> nothing pending
    ataxiaBasher_mnemLeftFor("the Northern Ithmia")
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
    expect(ataxiaBasher_isNoFleeArea("the Northern Ithmia")).toBeTrue()
  end)

  it("consumes the pending ask, so a stale reply cannot eject us later", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mnemLeftMaybe()
    ataxiaBasher_mnemStillHere()                  -- 351 answered: still inside
    ataxiaBasher_mnemLeftFor("the Northern Ithmia") -- a late/duplicate line
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
  end)

end)

-- Any unambiguous Mnemosyne marker (wade start, wade status, boon screen, SURVEY) asserts
-- presence. Creville's Legacy grants INCURABLE dementia, so gmcp is a lie for the whole run --
-- these lines are the only truth, and asserting from all of them self-heals a missed run-start.
describe("ataxiaBasher_mnemHere — lifecycle markers assert presence", function()
  it("asserts presence from any marker, whatever gmcp claims", function()
    baseline(); mock.reset()
    setArea("the Northern Ithmia")          -- dementia's fake area
    ataxiaBasher_mnemHere("wade status")
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
    expect(ataxiaBasher_isNoFleeArea()).toBeTrue()  -- no-flee ON despite the fake area
  end)

  it("cancels a pending 'did we leave?' ask (dementia can't eject us)", function()
    baseline(); mock.reset()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher_mnemLeftMaybe()            -- fake area opened a window
    ataxiaBasher_mnemHere("boon screen")    -- an authoritative yes lands
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
    ataxiaBasher_mnemLeftFor("the Northern Ithmia") -- a late reply must not eject us
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
  end)

  it("is idempotent (markers repeat every ripple)", function()
    baseline(); mock.reset()
    ataxiaBasher_mnemHere("wade started")
    ataxiaBasher_mnemHere("wade status")
    ataxiaBasher_mnemHere("boon screen")
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
  end)
end)

-- targetList must be keyed on a STABLE key. Creville's Legacy (incurable dementia) makes gmcp
-- report a hallucinated real area for the whole climb, which would both scatter tower denizens
-- into a genuine hunting list AND make search_targets miss the tower's list (= nothing to
-- attack). Pin to "" inside -- the key the tower has always used.
describe("ataxiaBasher_areaKey", function()
  it("returns the real area when not in Mnemosyne", function()
    baseline(); setArea("Test Bashing Area")
    expect(ataxiaBasher_areaKey()).toBe("Test Bashing Area")
  end)

  it("pins to \"\" in Mnemosyne even when dementia fakes a real area", function()
    baseline(); ataxiaBasher.inMnemosyne = true
    setArea("the Northern Ithmia")   -- the hallucination
    expect(ataxiaBasher_areaKey()).toBe("")
  end)

  it("still pins to \"\" for the tower's genuine empty area", function()
    baseline(); ataxiaBasher.inMnemosyne = true
    setArea("")
    expect(ataxiaBasher_areaKey()).toBe("")
  end)
end)

--------------------------------------------------------------------------------
-- The Bard compose hold gates the attack (v4.7.232)
--------------------------------------------------------------------------------
-- User: "this should be done before bashing attack." An attack dispatched mid-compose
-- re-wields the SHIELD into the left hand, pulling the lyre out from under the compose --
-- which then fails with "How are you going to perform a song without your instrument
-- wielded?". The gate lives inside ataxiaBasher_attack rather than only in tryAttack because
-- several triggers call attack() directly.
--
-- Proved by SPYING ON dangerLevel: it is the first thing attack() does after the holds, so if
-- it never runs, the early return happened. Asserting on the gate any other way (reading the
-- source, checking a flag) would pass without the gate actually being wired in -- which is
-- exactly what a first version of this test did.
describe("bard compose hold -- attack refuses while the lyre is in hand", function()
  local danger

  local function spy()
    baseline()
    danger = 0
    ataxiaBasher_dangerLevel = function() danger = danger + 1; return "wait" end
  end

  it("does not reach the attack round while composing", function()
    spy()
    ataxiaTemp.bardComposeHold = true
    ataxiaBasher_attack()
    expect(danger).toBe(0)
    ataxiaTemp.bardComposeHold = nil
  end)

  it("attacks normally once the hold clears", function()
    spy()
    ataxiaTemp.bardComposeHold = nil
    ataxiaBasher_attack()
    expect(danger).toBe(1)
  end)

  -- FULL PHIAL LOCK (v4.7.235). Tree and shield are queued; every attack sends
  -- `queue addclearfull`, which clears the FULL queue -- exactly how the escape was thrown
  -- away in the Seasone death log. Swinging is not what saves us at IMP SLI AST ANO.
  it("does not reach the attack round during a full phial lock", function()
    spy()
    ataxiaTemp.phialHold = true
    ataxiaBasher_attack()
    expect(danger).toBe(0)
    ataxiaTemp.phialHold = nil
  end)

  it("resumes once the phial hold expires", function()
    spy()
    ataxiaTemp.phialHold = nil
    ataxiaBasher_attack()
    expect(danger).toBe(1)
  end)
end)

-- ============================================================================
-- v4.7.243 — escape mode, the TTL danger alarm, and the missing no-flee HP branch
-- ============================================================================

describe("escape mode gates the attack round (v4.7.243)", function()
  local danger
  local function spy()
    baseline()
    danger = 0
    ataxiaBasher_dangerLevel = function() danger = danger + 1; return "wait" end
  end

  -- The death log: three complete attack rounds between the disengage and "pull move lost".
  -- Every one of them sent `queue addclearfull`, which clears the FULL server queue -- so the
  -- swings were not merely wasted, they were actively deleting the escape.
  it("does not reach the attack round while we are leaving", function()
    spy()
    ataxiaTemp.escapeMode = true
    ataxiaBasher_attack()
    expect(danger).toBe(0)
    ataxiaTemp.escapeMode = nil
  end)

  it("swings again the moment escape mode clears", function()
    spy()
    ataxiaTemp.escapeMode = nil
    ataxiaBasher_attack()
    expect(danger).toBe(1)
  end)
end)

describe("the damage watchdog projects TIME TO DEATH (v4.7.243)", function()
  -- The fight that killed us: ~2,150 HP/s against an ~18,700 pool. Under the old test
  -- (net HP delta >= maxhp * 0.6) this could not fire at all.
  local function bigPool()
    baseline()
    ataxia.vitals = { hp = 18700, hpp = 100, maxhp = 18700, rage = 0 }
    ataxiaBasher_dmgSamples = {}
    ataxiaBasher_incSamples = {}
    ataxiaBasher.dangerTTL = 6
  end

  it("trips at ~2150 HP/s while we are still at ~64% health", function()
    bigPool()
    -- 3 seconds of real incoming, gross (what the game printed, before any healing).
    -- 8,600 over 3s = ~2,866 HP/s; at 12,000 HP that is ~4.2s to live, inside the 6s floor.
    -- We died at 1024. This alarm fires roughly eleven thousand HP earlier.
    ataxia.vitals.hp, ataxia.vitals.hpp = 12000, 64
    local t = getEpoch()
    ataxiaBasher_incSamples = { {t - 3, 2150}, {t - 2, 2150}, {t - 1, 2150}, {t, 2150} }
    expect(ataxiaBasher_isDamageRateExtreme()).toBeTrue()
    local ttl = ataxiaBasher_secondsToLive()
    expect(ttl ~= nil and ttl < 10).toBeTrue()
  end)

  it("the OLD absolute test could not have fired on the same fight", function()
    bigPool()
    local t = getEpoch()
    -- 8,600 damage over the window is well short of maxhp * 0.6 = 11,220.
    ataxiaBasher_dmgSamples = { {t - 3, 2150}, {t - 2, 2150}, {t - 1, 2150}, {t, 2150} }
    local total = 0
    for _, s in ipairs(ataxiaBasher_dmgSamples) do total = total + s[2] end
    expect(total < (ataxia.vitals.maxhp * 0.6)).toBeTrue()
  end)

  it("a normal fight does NOT trip it", function()
    bigPool()
    local t = getEpoch()
    ataxiaBasher_incSamples = { {t - 3, 300}, {t - 2, 300}, {t - 1, 300}, {t, 300} }
    expect(ataxiaBasher_isDamageRateExtreme()).toBeFalse()
  end)

  -- The structural flaw in the old feed: it recorded NET HP delta, so a prompt that took 2000
  -- and sipped 1500 recorded 500, and a net-positive prompt recorded nothing at all.
  it("healing no longer masks the incoming rate", function()
    bigPool()
    ataxia.vitals.hp, ataxia.vitals.hpp = 12000, 64
    local t = getEpoch()
    ataxiaBasher_incSamples = { {t - 3, 2150}, {t - 2, 2150}, {t - 1, 2150}, {t, 2150} }
    ataxiaBasher_dmgSamples = { {t - 3, 200}, {t - 2, 0}, {t - 1, 150} } -- what net delta saw
    expect(ataxiaBasher_isDamageRateExtreme()).toBeTrue()
  end)

  it("is silent when nothing is hitting us", function()
    bigPool()
    expect(ataxiaBasher_isDamageRateExtreme()).toBeFalse()
    expect(ataxiaBasher_secondsToLive()).toBe(nil)
  end)

  it("scales with the pool -- the same rate is survivable on a bigger one", function()
    bigPool()
    local t = getEpoch()
    ataxiaBasher_incSamples = { {t - 3, 500}, {t - 2, 500}, {t - 1, 500}, {t, 500} }
    expect(ataxiaBasher_isDamageRateExtreme()).toBeFalse() -- ~37s to live
    ataxia.vitals.hp = 2000
    expect(ataxiaBasher_isDamageRateExtreme()).toBeTrue()  -- ~4s to live
  end)
end)

-- The attack-gate describes above (compose, phial, escape mode) replace
-- ataxiaBasher_dangerLevel with a spy and never put it back -- test files share one Lua state,
-- so everything appended after them would silently be testing the spy instead of the code.
-- Reload the real implementation before testing the function itself.
do
  local okr, errr = pcall(dofile, basher_file)
  if not okr then error("Failed to reload basher functions: " .. tostring(errr)) end
end

describe("no-flee areas finally have an HP branch (v4.7.243)", function()
  -- The bug that let us swing Valafar at 1024 HP of an ~18,700 pool: `hpp <= fleePct` lived
  -- ONLY in the non-no-flee else-arm, so in the tower dangerLevel() returned "attack".
  local function tower()
    baseline()
    ataxiaBasher.inMnemosyne = true
    setArea("")
    ataxia.vitals = { hp = 1024, hpp = 5, maxhp = 18700, rage = 0 }
    ataxiaBasher_dmgSamples = {}
    ataxiaBasher_incSamples = {}
    ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt, ataxiaTemp.lastStandSends = nil, nil, nil
    ataxiaTemp.lastStandUp, ataxiaTemp.lastStandCoolUntil = nil, nil
  end

  it("spends the round LEAVING when the swarm can get us out", function()
    tower()
    local asked = 0
    ataxia.mnemosyne = ataxia.mnemosyne or {}
    ataxia.mnemosyne.swarm = { disengage = function() asked = asked + 1; return true end }
    expect(ataxiaBasher_dangerLevel()).toBe("wait")
    expect(asked).toBe(1)
    ataxia.mnemosyne.swarm = nil
  end)

  -- Deliberate: a refusal means no validated route back, and fighting in place is then the best
  -- available answer. Muting the basher there would be lethal.
  it("keeps fighting when the swarm CANNOT get us out", function()
    tower()
    ataxia.mnemosyne = ataxia.mnemosyne or {}
    ataxia.mnemosyne.swarm = { disengage = function() return false end }
    ataxiaBasher_canShield = function() return false end
    ataxiaBasher.lastStand = false -- the last stand has its own describe below
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    ataxiaBasher.lastStand = nil
    ataxiaBasher_canShield = function() return true end
    ataxia.mnemosyne.swarm = nil
  end)

  -- canShield() returns false whenever a room denizen is on the area target list -- i.e. every
  -- real tower fight. Gating the ALARM on it made the whole branch unreachable.
  it("the alarm no longer depends on canShield", function()
    tower()
    ataxia.vitals.hpp = 100
    local t = getEpoch()
    ataxiaBasher_incSamples = { {t - 3, 2150}, {t - 2, 2150}, {t - 1, 2150}, {t, 2150} }
    local asked = 0
    ataxia.mnemosyne = ataxia.mnemosyne or {}
    ataxia.mnemosyne.swarm = { disengage = function() asked = asked + 1; return true end }
    ataxiaBasher_canShield = function() return false end
    expect(ataxiaBasher_dangerLevel()).toBe("wait")
    expect(asked).toBe(1) -- the spike alone reached the disengage, at FULL HP
    ataxiaBasher_canShield = function() return true end
    ataxia.mnemosyne.swarm = nil
    ataxiaBasher_incSamples = {}
  end)
end)

-- ============================================================================
-- v4.7.253 -- a burst is not a rate
-- ============================================================================
--
-- v4.7.243 clamped the rate divisor to a MINIMUM of one second so a young fight would read at
-- its true rate. For a burst that extrapolates wildly: three blows inside 0.3s were reported as
-- three times the sustained rate. The live log shows the consequence -- "DYING FAST -- 83% and
-- ~5.7s to live" at 83% health, on essentially every prompt, with the escape ladder thrashing
-- between rooms instead of fighting.
describe("the damage watchdog does not mistake a burst for a rate", function()
  local function bigPool()
    baseline()
    ataxia.vitals = { hp = 12000, hpp = 64, maxhp = 18700, rage = 0 }
    ataxiaBasher_dmgSamples = {}
    ataxiaBasher_incSamples = {}
    ataxiaBasher.dangerTTL = 6
  end

  it("a tight burst does not trip it", function()
    bigPool()
    local t = getEpoch()
    -- Three ~1,000 blows landing together: real, survivable, and utterly normal in a crowd.
    ataxiaBasher_incSamples = { {t, 1000}, {t, 1000}, {t, 1000} }
    expect(ataxiaBasher_isDamageRateExtreme()).toBeFalse()
  end)

  it("...and reports it at the damped rate, not the clustered one", function()
    bigPool()
    local t = getEpoch()
    ataxiaBasher_incSamples = { {t, 1000}, {t, 1000}, {t, 1000} }
    -- 3,000 over the 3s minimum span = 1,000/s, not 3,000/s.
    expect(ataxiaBasher_incomingRate()).toBe(1000)
  end)

  -- The fight this alarm exists for is still caught: its samples genuinely span the window.
  it("sustained damage still trips it", function()
    bigPool()
    local t = getEpoch()
    ataxiaBasher_incSamples = { {t - 3, 2150}, {t - 2, 2150}, {t - 1, 2150}, {t, 2150} }
    expect(ataxiaBasher_isDamageRateExtreme()).toBeTrue()
  end)

  it("the minimum span is configurable", function()
    bigPool()
    local t = getEpoch()
    ataxiaBasher_incSamples = { {t, 3000} }
    expect(ataxiaBasher_incomingRate()).toBe(1000)   -- 3000 / 3
    ataxiaBasher_dmgMinSpan = 6
    expect(ataxiaBasher_incomingRate()).toBe(500)    -- 3000 / 6
    ataxiaBasher_dmgMinSpan = 3
  end)
end)

-- ============================================================================
-- v4.7.260 -- the inMnemosyne latch
-- ============================================================================
--
-- "Ruins of Seleucar West of River Mnemosyne" is a REAL area -- the riverbank you wade in from
-- -- and its name contains "Mnemosyne". Trigger 351 matched the bare word and 352 bailed on it,
-- so stepping out of the tower into that area closed every exit from the flag at once and
-- ataxiaBasher.inMnemosyne stayed pinned ON for as long as you stood there.
describe("leaving the tower into an area whose name contains Mnemosyne", function()
  it("distinguishes the tower phrase from a real area containing the word", function()
    expect(ataxiaBasher_mnemSurveySaysTower("wading the Mnemosyne")).toBeTrue()
    expect(ataxiaBasher_mnemSurveySaysTower("Ruins of Seleucar West of River Mnemosyne")).toBeFalse()
    expect(ataxiaBasher_mnemSurveySaysTower("the Northern Ithmia")).toBeFalse()
    expect(ataxiaBasher_mnemSurveySaysTower(nil)).toBeFalse()
  end)

  it("refuses to be told we left when the reply IS the tower", function()
    baseline()
    ataxiaBasher.inMnemosyne = true
    ataxiaTemp.mnemSurveyPending = true
    ataxiaBasher_mnemLeftFor("wading the Mnemosyne")
    expect(ataxiaBasher.inMnemosyne).toBeTrue()
  end)

  it("is a real area that must clear the flag", function()
    baseline()
    ataxiaBasher.inMnemosyne = true
    -- mnemLeftFor only acts on the reply to OUR survey, so arm that first -- otherwise the
    -- test passes an unrelated line and proves nothing.
    ataxiaTemp.mnemSurveyPending = true
    if ataxiaBasher_mnemLeftFor then
      ataxiaBasher_mnemLeftFor("Ruins of Seleucar West of River Mnemosyne")
      expect(ataxiaBasher.inMnemosyne).toBeFalse()
    end
  end)

  it("still clears for an ordinary area", function()
    baseline()
    ataxiaBasher.inMnemosyne = true
    ataxiaTemp.mnemSurveyPending = true
    if ataxiaBasher_mnemLeftFor then
      ataxiaBasher_mnemLeftFor("the Northern Ithmia")
      expect(ataxiaBasher.inMnemosyne).toBeFalse()
    end
  end)

  -- The collateral of the latch was worse than the tower being wrong: no fleeing anywhere.
  it("no-flee does not apply to that real area", function()
    baseline()
    ataxiaBasher.inMnemosyne = false
    expect(ataxiaBasher_isNoFleeArea("Ruins of Seleucar West of River Mnemosyne")).toBeFalse()
  end)
end)

-- ============================================================================
-- v4.7.486 -- THE LAST STAND. From a death (2026-11-10, tash'la, run 223): the retreat was refused,
-- canShield() said no (a target-list denizen in the room, empty noShieldBreak), and from 28% to 15%
-- the only action was another attack. In a no-flee area with no way out at critical health we now
-- shield, hold the attacks until health is back, and learn the denizens that break the shield.
-- ============================================================================
describe("the last stand (v4.7.486)", function()
  local clock = 1000
  local realEpoch = getEpoch

  local function fresh()
    -- earlier describes replace dangerLevel with spies; load the real functions again
    local okLoad, errLoad = pcall(dofile, basher_file)
    if not okLoad then error(tostring(errLoad)) end
    baseline()
    clock = 1000
    getEpoch = function() return clock end
    ataxiaBasher_canShield = function() return false end -- the tower case: denizens on the list
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher.lastStand, ataxiaBasher.lastStandRelease, ataxiaBasher.shieldBreakers = nil, nil, nil
    ataxiaBasher.shieldRecord = nil -- v4.7.519: the saved shield record
    ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt = nil, nil
    ataxiaTemp.lastStandSends, ataxiaTemp.lastStandUp = nil, nil
    ataxiaTemp.lastStandCoolUntil, ataxiaTemp.lastStandFlush = nil, nil
    ataxia.denizensHere = { [101] = "a tash'la warrior", [102] = "a tash'la interceptor" }
    ataxia.mnemosyne = nil
    mnemBravado, mnemRimewrought = nil, nil
    setArea("")
  end
  local function done()
    getEpoch = realEpoch
    ataxia.mnemosyne = nil
    ataxiaBasher_canShield = function() return true end
  end

  it("shields at critical health with no way out, though canShield says no", function()
    fresh()
    ataxia.vitals.hpp = 28
    expect(ataxiaBasher_dangerLevel()).toBe("shield")
    expect(ataxiaTemp.lastStandAt).toBe(1000)
    done()
  end)

  it("prints the swarm's refusal reason, not 'no way out' (v4.7.513, Seasone death 2026-11-23)", function()
    fresh()
    ataxia.mnemosyne = { swarm = {
      _cfg = function() return { escapeAt = 35 } end,
      _enabled = function() return false end,
      disengage = function() return false, "the explorer is off" end,
    } }
    local said, realEcho = {}, ataxiaEcho
    ataxiaEcho = function(m) said[#said + 1] = m end
    ataxiaTemp.disengageNoWhy, ataxiaTemp.disengageNoAt = nil, nil
    ataxia.vitals.hpp = 20
    local ok, err = pcall(ataxiaBasher_dangerLevel)
    ataxiaEcho = realEcho
    done()
    if not ok then error(err, 0) end
    local all = table.concat(said, " | ")
    expect(all:find("cannot leave this room -- the explorer is off", 1, true) ~= nil).toBeTrue()
  end)

  it("keeps attacking above the critical line", function()
    fresh()
    ataxia.vitals.hpp = 50
    expect(ataxiaBasher_dangerLevel()).toBe("attack")
    expect(ataxiaTemp.lastStandAt).toBeNil()
    done()
  end)

  it("reads the swarm's escapeAt and its raw panicHp floor", function()
    fresh()
    ataxia.mnemosyne = { swarm = {
      _cfg = function() return { escapeAt = 35, panicHp = 3000 } end,
      _enabled = function() return false end,
    } }
    ataxia.vitals.hpp, ataxia.vitals.hp = 45, 2900
    expect(ataxiaBasher_dangerLevel()).toBe("shield")
    done()
  end)

  it("leaves it to the swarm while a retreat is still possible", function()
    fresh()
    ataxia.mnemosyne = { swarm = {
      _cfg = function() return { escapeAt = 35 } end,
      _enabled = function() return true end,
      _escapeRouteReady = function() return true end,
    } }
    ataxia.vitals.hpp = 30
    expect(ataxiaBasher_lastStandWanted(30)).toBeFalse()
    done()
  end)

  it("does not trust a shield against a denizen that broke one before", function()
    fresh()
    ataxiaBasher.shieldBreakers = { ["a tash'la warrior"] = 1 }
    ataxia.vitals.hpp = 20
    expect(ataxiaBasher_lastStandWanted(20)).toBeFalse()
    done()
  end)

  it("is off with `bash laststand off`, under Bravado, and outside a no-flee area", function()
    fresh()
    ataxiaBasher.lastStand = false
    expect(ataxiaBasher_lastStandWanted(20)).toBeFalse()
    fresh()
    mnemBravado = true
    expect(ataxiaBasher_lastStandWanted(20)).toBeFalse()
    fresh()
    ataxiaBasher.inMnemosyne = false
    setArea("Test Bashing Area")
    expect(ataxiaBasher_lastStandWanted(20)).toBeFalse()
    mnemBravado = nil
    done()
  end)

  it("waits inside the resend window, resends once, then gives up with a cooldown", function()
    fresh()
    ataxia.vitals.hpp = 20
    expect(ataxiaBasher_lastStand(20)).toBe("shield")
    clock = 1002
    expect(ataxiaBasher_lastStand(20)).toBe("wait")
    clock = 1003
    expect(ataxiaBasher_lastStand(20)).toBe("shield")
    clock = 1005
    expect(ataxiaBasher_lastStand(20)).toBe("wait")
    clock = 1006
    expect(ataxiaBasher_lastStand(20)).toBeNil()   -- two tries, no shield: attack again
    expect(ataxiaTemp.lastStandAt).toBeNil()
    clock = 1010
    expect(ataxiaBasher_lastStand(20)).toBeNil()   -- cooling down
    clock = 1016
    expect(ataxiaBasher_lastStand(20)).toBe("shield")
    done()
  end)

  -- The 2026-11-11 death: the stand printed, then for the resend window the danger check said
  -- "attack", and the attack's `queue addclearfull` deleted the queued shield.
  it("holds every round from the first send until the shield rises", function()
    fresh()
    local swung, sentCmds = 0, {}
    local realSend = send
    send = function(c) sentCmds[#sentCmds + 1] = c end
    ataxiaBasher_checkPlayerFlee = function() return false end
    ataxiaBasher_assembleAttack = function() swung = swung + 1 end
    gmcp.Char = { Status = { class = "Serpent" } }
    ataxiaBasher_bashingFuncs = ataxiaBasher_bashingFuncs or {}
    ataxiaBasher_bashingFuncs.Serpent = ataxiaBasher_bashingFuncs.Serpent or "ataxiaBasher_serpentBashing"
    ataxia.vitals.hpp = 24
    local ok, err = pcall(function()
      ataxiaBasher_attack()
      expect(sentCmds[1]).toBe("cq all")
      expect(sentCmds[2]).toBe("queue addclear freestand touch shield")
      for t = 1000.3, 1002.7, 0.3 do  -- the 0.3 s rebuilds and the prompts of the death
        clock = t
        ataxiaBasher_attack()
      end
      expect(swung).toBe(0)
      expect(#sentCmds).toBe(2)
      ataxia.defences.shield = true    -- it rises
      clock = 1004
      ataxia.vitals.hpp = 40
      ataxiaBasher_attack()
      expect(swung).toBe(0)
    end)
    send = realSend
    gmcp.Char = nil
    done()
    if not ok then error(err, 0) end
  end)

  it("holds the attacks while shielded, and lets go at the release health", function()
    fresh()
    ataxia.vitals.hpp = 20
    ataxiaBasher_lastStand(20)
    ataxia.defences.shield = true
    clock = 1005
    ataxia.vitals.hpp = 55
    expect(ataxiaBasher_lastStandHolding()).toBeTrue()
    ataxia.vitals.hpp = 70
    expect(ataxiaBasher_lastStandHolding()).toBeFalse()
    expect(ataxiaTemp.lastStandAt).toBeNil()
    done()
  end)

  it("lets go when the shield is broken, and after the time cap", function()
    fresh()
    ataxia.vitals.hpp = 20
    ataxiaBasher_lastStand(20)
    ataxia.defences.shield = true
    clock = 1002
    expect(ataxiaBasher_lastStandHolding()).toBeTrue() -- seen up
    clock = 1004
    ataxia.defences.shield = nil
    expect(ataxiaBasher_lastStandHolding()).toBeFalse()
    expect(ataxiaBasher_lastStandWanted(20)).toBeFalse() -- broken: cooling down
    fresh()
    ataxiaBasher_lastStand(20)
    ataxia.defences.shield = true
    ataxia.vitals.hpp = 40
    clock = 1030
    expect(ataxiaBasher_lastStandHolding()).toBeFalse()
    done()
  end)

  it("does not swing through the shield during a last stand", function()
    fresh()
    local swung = 0
    ataxiaBasher_dangerLevel = function() return "attack" end
    ataxiaBasher_checkPlayerFlee = function() return false end
    ataxiaBasher_assembleAttack = function() swung = swung + 1 end
    gmcp.Char = { Status = { class = "Serpent" } }
    ataxiaBasher_bashingFuncs = ataxiaBasher_bashingFuncs or {}
    ataxiaBasher_bashingFuncs.Serpent = ataxiaBasher_bashingFuncs.Serpent or "ataxiaBasher_serpentBashing"
    ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt = 1000, 1000
    ataxia.defences.shield = true
    ataxia.vitals.hpp = 30
    ataxiaBasher_attack()
    expect(swung).toBe(0)
    -- without a last stand the tower keeps swinging through the shield, as before
    ataxiaTemp.lastStandAt, ataxiaTemp.lastStandSentAt = nil, nil
    ataxiaBasher_attack()
    expect(swung).toBe(1)
    gmcp.Char = nil
    done()
  end)

  it("learns a denizen that breaks the shield, and ignores our lines and players", function()
    fresh()
    ataxia.denizensHere = { [7] = "a small brown lemming" }
    ataxiaBasher_onShieldLine("Your movement causes your magical shield to dissipate.")
    ataxiaBasher_onShieldLine("Torvald razes your magical shield with a Scimitar of Eagles.")
    ataxiaBasher_onShieldLine("Kalys's attack rebounds off your magical shield.")
    expect(ataxiaBasher.shieldBreakers).toBeNil()
    ataxiaBasher_onShieldLine("A small brown lemming rips apart your magical shield defence with its claws.")
    expect(ataxiaBasher.shieldBreakers["a small brown lemming"] ~= nil).toBeTrue()
    done()
  end)
end)

-- ============================================================================
-- 2026-11-20 -- HITS THROUGH THE SHIELD END THE STAND. From a death (manifested nightmare): the stand's
-- shield rose and the nightmare kept landing (psychic 3413, physical cutting 1001, cold 2925, 2755,
-- 2805, psychic 1659 -- the kill) with no shield-break line, so the stand held every attack waiting
-- for 70% while the nightmare sat at 37%. The `Health lost:` lines go through the REAL trigger 351.
-- The amounts and types are the maintainer's quote of that log (not yet filed); the line shape is
-- kb/raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt:31 ("Health lost: 1600 (cold).").
-- ============================================================================
describe("2026-11-20 -- hits through the shield end the last stand", function()
  local TRIGGER = "src_new/triggers/levi_ataxia/for_levi/leviticus/351_Health_Lost_By_Type.lua"
  local clock = 1000
  local realEpoch = getEpoch
  local saved = {}

  local function fresh()
    local okLoad, errLoad = pcall(dofile, basher_file)
    if not okLoad then error(tostring(errLoad)) end
    baseline()
    clock = 1000
    getEpoch = function() return clock end
    saved.canShield, saved.rec, saved.matches = ataxiaBasher_canShield, bashStats_recordIncoming, matches
    ataxiaBasher_canShield = function() return false end
    bashStats_recordIncoming = nil -- the tally is not under test here
    ataxiaBasher.enabled = true
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher.lastStand, ataxiaBasher.lastStandRelease, ataxiaBasher.shieldBreakers = nil, nil, nil
    ataxiaBasher.shieldRecord = nil -- v4.7.519: the saved shield record
    for _, k in ipairs({ "lastStandAt", "lastStandSentAt", "lastStandSends", "lastStandUp",
      "lastStandUpAt", "lastStandPassHits", "lastStandCoolUntil", "lastStandFlush", "shieldPassRoom" }) do
      ataxiaTemp[k] = nil
    end
    -- A denizen not known by name (2026-12-11: the manifested nightmare is now a shield-passer from the start,
    -- ataxiaBasher_shieldPasserHere, so this block, which tests learning from the hits, uses the oryx of
    -- 2026-11-24, whose charge also passed the shield: kb/mechanics/mnemosyne-affixes.md).
    ataxia.denizensHere = { [301] = "an ochre-necked oryx" }
    ataxia.mnemosyne = nil
    mnemBravado, mnemRimewrought = nil, nil
    setArea("")
    gmcp.Room.Info.num = 4242
  end
  local function done()
    getEpoch = realEpoch
    ataxiaBasher_canShield, bashStats_recordIncoming, matches = saved.canShield, saved.rec, saved.matches
    ataxia.mnemosyne = nil
    ataxiaBasher.enabled = nil
    gmcp.Room.Info.num = nil
    ataxiaTemp.shieldPassRoom = nil
    ataxiaBasher.shieldRecord = nil -- v4.7.519: no learned denizen outlives this file
  end
  local function healthLost(line)
    local n, t = line:match("^Health lost: (%d+) %(([^)]+)%)%.?$")
    assert(n, "not a Health lost line: " .. line)
    matches = { line, n, t }
    dofile(TRIGGER)
  end
  local function standWithShield()
    ataxia.vitals.hpp = 33
    expect(ataxiaBasher_lastStand(33)).toBe("shield")    -- 13:08:45, LAST STAND: 33%
    clock = 1002.5
    ataxia.defences.shield = true                         -- 13:08:48, the shield rises
  end
  local function run(fn)
    fresh()
    local ok, err = pcall(fn)
    done()
    if not ok then error(err, 0) end
  end

  it("replays the death: two blockable hits after the shield rose end the stand", function()
    run(function()
      standWithShield()
      healthLost("Health lost: 3413 (psychic).")           -- same packet as the shield: not counted
      expect(ataxiaTemp.lastStandAt).toBe(1000)
      clock = 1003.5
      healthLost("Health lost: 2086 (unblockable).")       -- our own retching
      healthLost("Health lost: 30 (raw).")                 -- bleeding
      healthLost("Health lost: 1001 (physical cutting).")  -- hit 1 through the shield
      expect(ataxiaTemp.lastStandAt).toBe(1000)
      clock = 1004.5
      healthLost("Health lost: 2925 (cold).")              -- hit 2: the stand is over
      expect(ataxiaTemp.lastStandAt).toBeNil()
      expect(ataxiaTemp.shieldPassRoom).toBe(4242)
      ataxia.vitals.hpp = 20
      expect(ataxiaBasher_lastStandHolding()).toBeFalse()
      expect(ataxiaBasher_lastStandWanted(20)).toBeFalse()  -- no new stand in this room
      clock = 1030                                          -- even after the cooldown
      ataxia.defences.shield = nil
      expect(ataxiaBasher_lastStandWanted(20)).toBeFalse()
      expect(ataxiaBasher_dangerLevel()).toBe("attack")
    end)
  end)

  it("unblockable and raw damage never end it, nor a hit inside the settle window", function()
    run(function()
      standWithShield()
      ataxiaBasher_lastStandHolding()                       -- the prompt sees the shield up
      clock = 1002.8
      healthLost("Health lost: 2925 (cold).")              -- 0.3 s after: could predate the shield
      clock = 1004
      for _ = 1, 4 do
        healthLost("Health lost: 2086 (unblockable).")
        healthLost("Health lost: 30 (raw).")
      end
      healthLost("Health lost: 2755 (cold).")              -- only one counted hit so far
      expect(ataxiaTemp.lastStandAt).toBe(1000)
      expect(ataxiaTemp.shieldPassRoom).toBeNil()
    end)
  end)

  it("a hit with no last stand, or with no shield up, counts for nothing", function()
    run(function()
      ataxia.defences.shield = true
      healthLost("Health lost: 2925 (cold).")
      healthLost("Health lost: 2755 (cold).")
      healthLost("Health lost: 2805 (cold).")
      expect(ataxiaTemp.shieldPassRoom).toBeNil()
      ataxia.defences.shield = nil
      ataxia.vitals.hpp = 33
      ataxiaBasher_lastStand(33)
      clock = 1001
      healthLost("Health lost: 2925 (cold).")
      clock = 1002
      healthLost("Health lost: 2755 (cold).")
      expect(ataxiaTemp.lastStandAt).toBe(1000)
    end)
  end)

  it("forgets the room when we leave it or the basher stops", function()
    run(function()
      ataxiaTemp.shieldPassRoom = 4242
      expect(ataxiaBasher_shieldPassHere()).toBeTrue()
      gmcp.Room.Info.num = 4243
      expect(ataxiaBasher_shieldPassHere()).toBeFalse()
      expect(ataxiaTemp.shieldPassRoom).toBeNil()
      gmcp.Room.Info.num = 4242
      ataxiaTemp.shieldPassRoom = 4242
      ataxiaBasher.enabled = false
      expect(ataxiaBasher_shieldPassHere()).toBeFalse()
      expect(ataxiaTemp.shieldPassRoom).toBeNil()
    end)
  end)

  it("canShield says no in that room, so the spike and threshold branches do not shield", function()
    run(function()
      local okc, errc = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/can(x)/002_Misc_CanDo.lua")
      if not okc then error(tostring(errc)) end
      ataxia.denizensHere = {}                              -- nothing on the target list: shield allowed
      ataxiaBasher.targetList = {}
      ataxiaBasher.noShieldBreak = { mobs = {} }
      expect(ataxiaBasher_canShield()).toBeTrue()
      ataxiaTemp.shieldPassRoom = 4242
      expect(ataxiaBasher_canShield()).toBeFalse()
      ataxiaBasher.inMnemosyne = false
      setArea("Test Bashing Area")
      ataxia.vitals.hpp = 35                                -- at shieldThresholdPct (40)
      expect(ataxiaBasher_dangerLevel()).toBe("attack")
      ataxiaTemp.shieldPassRoom = nil
      expect(ataxiaBasher_dangerLevel()).toBe("shield")
    end)
  end)

  -- v4.7.514, the oryx death (2026-11-24): the rattlesnake was blocked by the shield while the oryx's
  -- charge (physical cutting) passed it; two pass hits ended the stand, our attack dropped the shield
  -- and the rattlesnake's trips then landed. The block line goes through the REAL trigger 030. Lines:
  -- the rattlesnake one is the maintainer's quote of that log (not yet filed); its shape is
  -- kb/raw/logs/2026-08-19_leviticus_blademaster-vs-sentinel_loss_Sentinel.txt ("A gossamer
  -- butterfly hurls itself against your shield in a futile attempt to harm you.").
  local TL = dofile("src_new/tests/trigger_lib.lua")
  local BLOCK_TRIGGER = "src_new/triggers/levi_ataxia/for_levi/leviticus/denizen_attacks_misc_lines/030_Shield_Blocked_By_Denizen.lua"
  local function blockedLine(line)
    local pats = TL.patterns(BLOCK_TRIGGER)
    expect(TL.anyMatches(pats, line)).toBeTrue()
    expect(TL.anyMatches(pats, TL.wrap(line, 119)[1])).toBeTrue() -- the first server row alone
    matches = { line, line:match("^(.+) hurls itself against your shield") }
    dofile(BLOCK_TRIGGER)
  end

  it("v4.7.514: a shield that blocks one denizen here holds the stand through another's pass hits", function()
    run(function()
      ataxia.denizensHere[302] = "a diamond-back rattlesnake"  -- both were in the room in the log
      standWithShield()
      ataxiaBasher_lastStandHolding()
      clock = 1003.5
      blockedLine("A diamond-back rattlesnake hurls itself against your shield in a futile attempt to harm you.")
      expect(ataxiaTemp.lastStandBlockedAt).toBe(1003.5)
      healthLost("Health lost: 1020 (physical cutting).")   -- the oryx charge, pass hit 1
      clock = 1005
      healthLost("Health lost: 1207 (physical cutting).")   -- pass hit 2: ended the stand in the log
      expect(ataxiaTemp.lastStandAt).toBe(1000)
      expect(ataxiaTemp.shieldPassRoom).toBeNil()
      expect(ataxiaBasher_lastStandHit(1207, "physical cutting")).toBe(
        "physical cutting hits pass the shield, but it blocked a diamond-back rattlesnake here 1.5s ago -- the stand holds")
      ataxia.denizensHere[302] = nil                         -- v4.7.662 review: the blocked one is gone
      expect(ataxiaBasher_shieldBlockedHere()).toBeFalse()
      ataxia.denizensHere[302] = "a diamond-back rattlesnake"
      clock = 1014                                           -- the block is 10.5 s old
      healthLost("Health lost: 1328 (physical cutting).")
      expect(ataxiaTemp.lastStandAt).toBeNil()
      expect(ataxiaTemp.shieldPassRoom).toBe(4242)
    end)
  end)

  it("v4.7.514: a block in another room, or with no stand, does not count", function()
    run(function()
      -- v4.7.519: the block is learned into the shield record even with no stand
      expect(ataxiaBasher_onShieldBlocked("a diamond-back rattlesnake")).toBe(
        "no last stand (diamond-back rattlesnake blocked 1x)")
      standWithShield()
      ataxiaBasher_lastStandHolding()
      clock = 1003.5
      gmcp.Room.Info.num = 4243
      blockedLine("A gossamer butterfly hurls itself against your shield in a futile attempt to harm you.")
      gmcp.Room.Info.num = 4242
      healthLost("Health lost: 1020 (physical cutting).")
      clock = 1005
      healthLost("Health lost: 1207 (physical cutting).")
      expect(ataxiaTemp.lastStandAt).toBeNil()
    end)
  end)

  -- The Health lost amounts and types are the maintainer's quote of the oryx log (not yet filed);
  -- the line shape is kb/raw/live/mnemosyne-frost-elemental-laststand_2026-11-11.txt:31.
  it("v4.7.514: one attack is the sum of its Health lost lines, per room, for a while", function()
    run(function()
      bashStats_recordIncoming = function(a) ataxiaBasher_recordIncoming(a) end -- the tally is not under test
      ataxiaTemp.attackHits = nil
      expect(ataxiaBasher_biggestHitHere(30)).toBeNil()
      healthLost("Health lost: 1020 (physical cutting).")   -- 10:09:06, the first charge
      healthLost("Health lost: 2502 (unblockable).")
      expect(ataxiaBasher_biggestHitHere(30)).toBe(3522)
      clock = 1004
      healthLost("Health lost: 1586 (physical blunt).")     -- a rattlesnake trip, its own attack
      expect(ataxiaBasher_biggestHitHere(30)).toBe(3522)
      clock = 1016
      healthLost("Health lost: 1328 (physical cutting).")   -- 10:09:22, the killing charge
      healthLost("Health lost: 2879 (unblockable).")
      expect(ataxiaBasher_biggestHitHere(30)).toBe(4207)
      gmcp.Room.Info.num = 4243                              -- another room: none of those
      expect(ataxiaBasher_biggestHitHere(30)).toBeNil()
      gmcp.Room.Info.num = 4242
      clock = 1050                                           -- 34 s after the last one
      expect(ataxiaBasher_biggestHitHere(30)).toBeNil()
      ataxiaTemp.attackHits = nil
    end)
  end)

  -- "Both arms broken -- weapon attack refused" (10:09:11.7 in the oryx log) through the REAL trigger
  -- 344 and its pattern; the arm test is the real ataxia_selfArmsOut.
  it("v4.7.514: the weapon refusal with both arms out says the weapon cannot land", function()
    -- The limb file resets globals that later files (test_bashing_parry) set up: put every global
    -- back as it was, whatever this case does.
    local snap = {}
    for k, v in pairs(_G) do snap[k] = v end
    local okAll, errAll = pcall(run, function()
      local okL, errL = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/self_limb_tracking/002_Track_The_Damage.lua")
      if not okL then error(tostring(errL)) end
      local ARMS = "src_new/triggers/levi_ataxia/for_levi/leviticus/344_Broken_Arms.lua"
      expect(TL.anyMatches(TL.patterns(ARMS),
        "You cannot do that because both of your arms must be whole and unbound.")).toBeTrue()
      ataxiaTemp.armsRefusedAt = nil
      expect(ataxiaBasher_weaponRefused()).toBeFalse()
      ataxia.afflictions = { brokenleftarm = true, brokenrightarm = true }
      dofile(ARMS)
      expect(ataxiaBasher_weaponRefused()).toBeTrue()
      ataxia.afflictions = { brokenleftarm = true }          -- one arm mended
      local ok2, why = ataxiaBasher_weaponRefused()
      expect(ok2).toBeFalse()
      expect(why).toBe("an arm is usable again")
      ataxia.afflictions = { brokenleftarm = true, brokenrightarm = true }
      clock = clock + 10
      expect(ataxiaBasher_weaponRefused()).toBeFalse()
      -- The danger path's line no longer says "fighting on" while it is so.
      clock = clock - 10
      local said, realEcho = {}, ataxiaEcho
      ataxiaEcho = function(m) said[#said + 1] = tostring(m) end
      local realX = ataxiaBasher_isDamageRateExtreme
      ataxiaBasher_isDamageRateExtreme = function() return true end
      ataxia.vitals.hpp = 60
      ataxiaTemp.dangerEchoAt = nil
      local okD, errD = pcall(ataxiaBasher_dangerLevel)
      ataxiaEcho, ataxiaBasher_isDamageRateExtreme = realEcho, realX
      ataxiaTemp.armsRefusedAt = nil
      if not okD then error(errD, 0) end
      local text = table.concat(said, "\n")
      expect(text:find("both arms out -- the weapon attack is refused", 1, true) ~= nil).toBeTrue()
      expect(text:find("fighting on", 1, true) == nil).toBeTrue()
    end)
    for k in pairs(_G) do if snap[k] == nil then _G[k] = nil end end
    for k, v in pairs(snap) do if _G[k] ~= v then _G[k] = v end end
    if not okAll then error(errAll, 0) end
  end)
end)
