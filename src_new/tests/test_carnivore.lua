--- test_carnivore.lua -- Obligate Carnivore + Healing Metabolism (misc_scripts/022_Horn_Of_Plenty)
--
-- Two boons that only matter together. Obligate Carnivore makes corpses food; Healing Metabolism
-- makes the satiation defence worth 50% on every health elixir, which turns food from an
-- anti-starvation EMERGENCY into an UPKEEP. The horn already covered the emergency.
--
-- What these pin is the economics and the safety, in that order: a corpse is free and a horn
-- charge is one of six, so corpses go first; and eating shares the EATING balance with every
-- cure-herb, so the upkeep waits for a kill rather than firing mid-round.

require("mock_mudlet")

local _saved = {
  send = send, getEpoch = getEpoch, ataxiaEcho = ataxiaEcho,
  tempRegexTrigger = tempRegexTrigger, tempTimer = tempTimer,
  killTrigger = killTrigger, killTimer = killTimer, matches = matches,
  mnemosyne = ataxia and ataxia.mnemosyne,
}

ataxia = ataxia or {}
ataxia.settings = ataxia.settings or {}
ataxia.settings.separator = ";"
ataxiaTemp = {}

local sent, NOW, armed = {}, 1000, nil
send = function(c) sent[#sent + 1] = c end
getEpoch = function() return NOW end
ataxiaEcho = function() end
tempRegexTrigger = function(_, fn) armed = fn; return 1 end
tempTimer = function(_, _) return 2 end
killTrigger = function() end
killTimer = function() end

dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/022_Horn_Of_Plenty.lua")

local function reset()
  sent, NOW, armed = {}, 1000, nil
  ataxiaTemp = {}
  mnemObligateCarnivore, mnemHealingMetabolism, mnemFamine = false, false, false
end

local function sentCount(needle)
  local n = 0
  for _, c in ipairs(sent) do if c:find(needle, 1, true) then n = n + 1 end end
  return n
end

local function sentAny(needle)
  for _, c in ipairs(sent) do if c:find(needle, 1, true) then return true end end
  return false
end

-- Feed the capture the row shape `ii corpse` actually prints -- the same one
-- `triggers/733_Corpse_Found.lua` has parsed for years.
local function listCorpse(id, what)
  matches = { "  " .. id .. "the corpse of " .. what, id, what }
  armed()
end

describe("Obligate Carnivore -- corpses as food", function()
  it("does nothing at all without the boon", function()
    reset()
    expect(ataxia_carnivoreEat("test")).toBeFalse()
    expect(#sent).toBe(0)
  end)

  it("probes for a corpse and eats the first one listed", function()
    reset(); mnemObligateCarnivore = true
    expect(ataxia_carnivoreEat("test")).toBeTrue()
    expect(sent[1]).toBe("ii corpse")
    listCorpse("corpse123456 ", "a haskrovska vine")
    expect(sentAny("eat corpse123456")).toBeTrue()
  end)

  -- v4.7.294 queued the eat on the FREE queue; the explorer's own room-clear move is
  -- `queue addclear free stand;<dir>` and wiped it before it ran (live log, v4.7.304). EAT is
  -- balanceless, so it is sent DIRECTLY -- nothing to wait for, nothing to be deleted from.
  it("sends the eat DIRECTLY, never on a queue", function()
    reset(); mnemObligateCarnivore = true
    ataxia_carnivoreEat("test")
    listCorpse("corpse1 ", "a rat")
    expect(sentAny("eat corpse1")).toBeTrue()
    expect(sentAny("queue")).toBeFalse()
  end)

  -- An empty pack is the normal state between kills. Without stamping the ATTEMPT, every kill
  -- would re-probe forever and the channel would fill with `ii corpse`.
  it("throttles, and stamps the attempt even when nothing is listed", function()
    reset(); mnemObligateCarnivore = true
    expect(ataxia_carnivoreEat("first")).toBeTrue()   -- probe sent, no corpse ever arrives
    expect(ataxia_carnivoreEat("second")).toBeFalse() -- still inside the throttle
    NOW = NOW + 46
    expect(ataxia_carnivoreEat("third")).toBeTrue()
  end)

  -- The line that proves food went down re-stamps the throttle: a probe that found nothing has
  -- spent nothing, so the attempt stamp alone would be measuring the wrong event.
  it("re-stamps the throttle from the CONFIRMED line, and self-latches the flag", function()
    reset()
    NOW = 5000
    ataxia_carnivoreAte()
    expect(mnemObligateCarnivore).toBeTrue()   -- the line only prints with the boon up
    expect(ataxiaTemp.corpseAteAt).toBe(5000)
  end)
end)

-- "Cant eat bosses I think" (user, 2026-09-15). The boss's corpse was the first row listed.
describe("Obligate Carnivore -- never a boss corpse", function()
  local function withBoss(name)
    ataxia.mnemosyne = { run = { boss = name } }
  end

  it("skips the current ripple's boss and eats the next row", function()
    reset(); mnemObligateCarnivore = true; withBoss("Giacinto, the Golden")
    ataxia_carnivoreEat("test")
    listCorpse("giacinto612432 ", "Giacinto, the Golden")
    expect(sentAny("eat giacinto")).toBeFalse()
    listCorpse("guard619981 ", "a Qurnok guard")
    expect(sentAny("eat guard619981")).toBeTrue()
    ataxia.mnemosyne = nil
  end)

  it("remembers a boss from an EARLIER ripple, whose corpse is still in the pack", function()
    reset(); mnemObligateCarnivore = true; withBoss(nil)
    ataxiaTemp.mnemBossNames = { ["Giacinto, the Golden"] = true }
    ataxia_carnivoreEat("test")
    listCorpse("giacinto612432 ", "Giacinto, the Golden")
    expect(sentAny("eat")).toBeFalse()
    listCorpse("bat652312 ", "a lithic cave bat")
    expect(sentAny("eat bat652312")).toBeTrue()
    ataxia.mnemosyne = nil
  end)

  it("matches on the boss's first word, so a comma-title on the Objective line cannot hide it", function()
    reset(); mnemObligateCarnivore = true; withBoss("Seasone the Industrious")
    ataxia_carnivoreEat("test")
    listCorpse("seasone1 ", "Seasone")
    expect(sentAny("eat")).toBeFalse()
    ataxia.mnemosyne = nil
  end)

  it("a boss first word shorter than four letters never matches (no false skips)", function()
    reset(); mnemObligateCarnivore = true; withBoss("Ur, the Vast")
    ataxia_carnivoreEat("test")
    listCorpse("guard1 ", "a Qurnok guard")   -- contains "ur"; must still be eaten
    expect(sentAny("eat guard1")).toBeTrue()
    ataxia.mnemosyne = nil
  end)

  -- Whatever the name rule cannot know is LEARNED: an eat the confirm line does not follow
  -- marks that corpse inedible for the session.
  it("learns a corpse that was not confirmed eaten, and skips it next time", function()
    reset(); mnemObligateCarnivore = true
    local timers = {}
    local realTimer = tempTimer
    tempTimer = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn }; return #timers end
    ataxia_carnivoreEat("test")
    listCorpse("weird1 ", "a thing that will not go down")
    expect(sentAny("eat weird1")).toBeTrue()
    for _, t in ipairs(timers) do if t.delay == 3 then t.fn() end end  -- no confirm arrived
    expect(ataxiaTemp.corpseInedible.weird1).toBeTrue()
    tempTimer = realTimer
    -- next listing: skipped, the row after it is eaten
    sent = {}; NOW = NOW + 60
    ataxia_carnivoreEat("test")
    listCorpse("weird1 ", "a thing that will not go down")
    expect(sentAny("eat")).toBeFalse()
    listCorpse("rat1 ", "a rat")
    expect(sentAny("eat rat1")).toBeTrue()
  end)

  it("does NOT learn a corpse whose confirm line arrived", function()
    reset(); mnemObligateCarnivore = true
    local timers = {}
    local realTimer = tempTimer
    tempTimer = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn }; return #timers end
    ataxia_carnivoreEat("test")
    listCorpse("rat1 ", "a rat")
    ataxia_carnivoreAte()                                                -- highlighting/061 fired
    for _, t in ipairs(timers) do if t.delay == 3 then t.fn() end end
    expect((ataxiaTemp.corpseInedible or {}).rat1).toBeNil()
    tempTimer = realTimer
  end)
end)

describe("the horn defers to a corpse", function()
  -- A corpse is free; the horn holds six charges and refills on its own clock. Spending one on
  -- hunger we could have eaten off the floor is the single avoidable cost here.
  it("eats a corpse instead of a horn charge while the boon is held", function()
    reset(); mnemObligateCarnivore = true
    ataxia_hornOnHungry("famished")
    expect(sentAny("ii corpse")).toBeTrue()
    expect(sentAny("probe horn")).toBeFalse()
  end)

  it("still uses the horn without the boon", function()
    reset()
    ataxia_hornOnHungry("famished")
    expect(sentAny("probe horn")).toBeTrue()
    expect(sentAny("ii corpse")).toBeFalse()
  end)

  -- STARVATION ENDS IN UNCONSCIOUSNESS, and while unconscious nothing in this system can help.
  -- A throttle written for satiation upkeep must not stand in front of that.
  it("FORCES past the upkeep throttle when the game says we are starving", function()
    reset(); mnemObligateCarnivore = true
    ataxia_carnivoreEat("upkeep")          -- throttle now closed
    sent = {}
    ataxia_hornOnHungry("starving to death")
    expect(sentAny("ii corpse")).toBeTrue()
  end)

  it("falls through to the horn if the corpse path declines", function()
    reset()                                 -- no boon: carnivoreEat returns false
    ataxia_hornOnHungry("ravenous")
    expect(sentAny("probe horn")).toBeTrue()
  end)
end)

describe("the kill top-up eats a corpse only under Famine (v4.7.452)", function()
  -- Healing Metabolism's defence is the SATIATION skill alone (ataxia_satiationTick), so the
  -- kill top-up is Famine's alone. Since v4.7.661 it is one call, ataxia_famineTopUp.
  it("does not top up with only Obligate Carnivore", function()
    reset(); mnemObligateCarnivore = true
    expect(ataxia_famineTopUp()).toBeFalse()
    expect(#sent).toBe(0)
  end)

  it("does not top up with Carnivore + Healing Metabolism -- the skill path owns that pair", function()
    reset(); mnemObligateCarnivore, mnemHealingMetabolism = true, true
    expect(ataxia_famineTopUp()).toBeFalse()
    expect(#sent).toBe(0)
  end)

  it("tops up under Carnivore + Famine", function()
    reset(); mnemObligateCarnivore, mnemFamine = true, true
    expect(ataxia_famineTopUp()).toBeTrue()
    expect(sentAny("ii corpse")).toBeTrue()
  end)

  -- The top-up is upkeep, not an emergency: it must respect the throttle so a fast clearing pace
  -- does not probe on every kill -- also when the verify chain is open (a kill is no hunger reading).
  it("respects the throttle on the next kill, unlike the starvation path", function()
    reset(); mnemObligateCarnivore, mnemFamine = true, true
    expect(ataxia_famineTopUp()).toBeTrue()
    expect(ataxiaTemp.satiateChain).toBe(1)
    sent = {}
    NOW = NOW + 2
    expect(ataxia_famineTopUp()).toBeFalse()
    expect(#sent).toBe(0)
  end)
end)

-- THE MAINTAINER'S RULE (2026-12-11): "When we have the boon obligate carnivore we should just eat
-- corpse to replenish." Seen live 2026-12-11, on ONE kill:
--   (LEVI): Obligate Carnivore: eating the corpse of a ghostly deckhand (famine upkeep).
--   (LEVI): Horn of plenty: eating a turkey potpie (satiation upkeep -- famine -- kill).
-- The corpse top-up stamped the 45 s corpse cooldown, and the Famine upkeep on the same kill was
-- refused by it and fell through to the horn.
describe("Obligate Carnivore: the upkeep never uses the horn", function()
  it("a corpse cooldown refusal on a kill is no feed, and says why", function()
    reset(); mnemObligateCarnivore, mnemFamine = true, true
    ataxiaTemp.corpseAteAt = NOW - 10       -- the same kill's corpse, just eaten
    local ok, why = ataxia_famineTopUp()
    expect(ok).toBeFalse()
    expect(why).toBe("Obligate Carnivore: a corpse was eaten 10 s ago (cooldown 45 s); no horn while the boon is held")
    expect(sentAny("probe horn")).toBeFalse()
    expect(#sent).toBe(0)
  end)

  it("one kill sends one corpse probe and no horn probe", function()
    reset(); mnemObligateCarnivore, mnemFamine = true, true
    expect(ataxia_famineTopUp()).toBeTrue()
    listCorpse("deckhand678602      ", "a ghostly deckhand")  -- the `ii corpse` row seen live 2026-12-11
    expect(sentAny("eat deckhand678602")).toBeTrue()
    expect(sentAny("probe horn")).toBeFalse()
    expect(#sent).toBe(2)
  end)

  it("the hunger row's upkeep feeds from corpses only", function()
    reset(); mnemObligateCarnivore, mnemFamine = true, true
    ataxiaTemp.corpseAteAt = NOW - 10
    local outcome, why = ataxia_hungerSeen("hungry")
    expect(outcome).toBeFalse()
    expect(why).toBe("Obligate Carnivore: a corpse was eaten 10 s ago (cooldown 45 s); no horn while the boon is held")
    expect(#sent).toBe(0)
  end)

  it("a still-short verify reading forces the corpse eat past its cooldown", function()
    reset(); mnemObligateCarnivore, mnemFamine = true, true
    ataxiaTemp.corpseAteAt = NOW - 6
    ataxiaTemp.satiateChain, ataxiaTemp.satiateChainAt = 1, NOW - 6
    expect(ataxia_hungerSeen("hungry")).toBe("upkeep")
    expect(sent[1]).toBe("ii corpse")
    expect(sentAny("probe horn")).toBeFalse()
  end)

  it("the forcing stops at three feeds in an episode", function()
    reset(); mnemObligateCarnivore, mnemFamine = true, true
    ataxiaTemp.satiateChain, ataxiaTemp.satiateChainAt = 3, NOW - 6
    local outcome, why = ataxia_hungerSeen("hungry")
    expect(outcome).toBeFalse()
    expect(why).toBe("feed chain spent (3 feeds this episode)")
    expect(#sent).toBe(0)
  end)
end)

-- The emergency keeps one way to the horn: when the corpse probe ends and no corpse went down.
describe("Obligate Carnivore: starving with no edible corpse", function()
  -- Timers are captured and fired by delay; a killed timer is removed, as in Mudlet. The body runs
  -- under pcall so tempTimer and killTimer are restored even when an expect fails.
  local timers
  local function withTimers(body)
    local realTimer, realKill = tempTimer, killTimer
    timers = {}
    tempTimer = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn }; return #timers end
    killTimer = function(id) if timers[id] then timers[id].fn = nil end end
    local ok, err = pcall(body)
    tempTimer, killTimer = realTimer, realKill
    if not ok then error(err, 0) end
  end
  local function fire(delay)
    local due = {}
    for _, t in ipairs(timers) do if t.delay == delay and t.fn then due[#due + 1] = t.fn; t.fn = nil end end
    for _, fn in ipairs(due) do fn() end
  end

  it("falls back to the horn when the probe lists no corpse", function()
    reset(); mnemObligateCarnivore = true
    withTimers(function()
      expect(ataxia_hornOnHungry("starving to death")).toBeTrue()
      expect(sent[1]).toBe("ii corpse")
      expect(sentAny("probe horn")).toBeFalse()
      fire(3)                                   -- the probe's backstop: nothing was listed
      expect(sentAny("probe horn")).toBeTrue()
    end)
  end)

  it("falls back to the horn when every corpse listed is inedible", function()
    reset(); mnemObligateCarnivore = true
    ataxia.mnemosyne = { run = { boss = "Giacinto, the Golden" } }
    withTimers(function()
      ataxia_hornOnHungry("famished")
      listCorpse("giacinto612432 ", "Giacinto, the Golden")
      fire(3)
      expect(sentAny("eat giacinto")).toBeFalse()
      expect(sentAny("probe horn")).toBeTrue()
    end)
  end)

  it("does not touch the horn when a corpse went down", function()
    reset(); mnemObligateCarnivore = true
    withTimers(function()
      ataxia_hornOnHungry("ravenous")
      listCorpse("deckhand678602      ", "a ghostly deckhand")
      ataxia_carnivoreAte()                     -- highlighting/061: "With primal ferocity, you dig into ..."
      fire(3)
      expect(sentAny("eat deckhand678602")).toBeTrue()
      expect(sentAny("probe horn")).toBeFalse()
    end)
  end)

  -- Review of 8e04bb8b: a corpse the name rule did not know, and the game did not let us eat.
  it("falls back to the horn when the corpse it ate was not confirmed", function()
    reset(); mnemObligateCarnivore = true
    withTimers(function()
      ataxia_hornOnHungry("starving to death")
      listCorpse("thing1 ", "a thing that will not go down")
      expect(sentAny("eat thing1")).toBeTrue()
      fire(3)                                   -- no confirm line arrived
      expect(ataxiaTemp.corpseInedible.thing1).toBeTrue()
      expect(sentAny("probe horn")).toBeTrue()
    end)
  end)

  -- Review of 8e04bb8b: the fallback forces past the horn's 20 s cooldown.
  it("the fallback feeds even when the horn fed 5 s ago", function()
    reset(); mnemObligateCarnivore = true
    ataxiaTemp.hornFedAt = NOW - 5
    withTimers(function()
      ataxia_hornOnHungry("starving to death")
      fire(3)
      expect(sentAny("probe horn")).toBeTrue()
    end)
  end)

  -- Review of 8e04bb8b: an upkeep feed must not start a probe whose cleanup kills the emergency's
  -- backstop and its fallback.
  it("an upkeep feed waits while a starving probe is in flight, and the fallback still runs", function()
    reset(); mnemObligateCarnivore, mnemFamine = true, true
    withTimers(function()
      ataxia_hornOnHungry("starving to death")
      ataxiaTemp.satiateChain, ataxiaTemp.satiateChainAt = 1, NOW   -- a still-short verify forces
      NOW = NOW + 1
      local outcome, why = ataxia_hungerSeen("hungry")
      expect(outcome).toBeFalse()
      expect(why).toBe("Obligate Carnivore: a starving corpse probe is in flight; no horn while the boon is held")
      expect(sentCount("ii corpse")).toBe(1)
      fire(3)
      expect(sentAny("probe horn")).toBeTrue()
    end)
  end)
end)

send, getEpoch, ataxiaEcho = _saved.send, _saved.getEpoch, _saved.ataxiaEcho
tempRegexTrigger, tempTimer = _saved.tempRegexTrigger, _saved.tempTimer
killTrigger, killTimer, matches = _saved.killTrigger, _saved.killTimer, _saved.matches
mnemObligateCarnivore, mnemHealingMetabolism, mnemFamine = nil, nil, nil
ataxia.mnemosyne = _saved.mnemosyne
ataxiaTemp = {}
