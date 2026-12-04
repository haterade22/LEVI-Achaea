-- test_open_defects_small.lua -- five small defects from the review of 2026-12-03 (the INCIDENT_KNOWN rows
-- and KNOWN_TIMERS rows that these fixes removed). Each test runs the real file; each global it replaces is
-- put back (all test files share one Lua state).

require("mock_mudlet")

local LV = "src_new/scripts/levi_ataxia/levi/ataxia/"
local TR = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local compile = loadstring or load

local function slurp(path)
  local fh = assert(io.open(path, "r"))
  local s = fh:read("*a")
  fh:close()
  return s
end

-- The code of a trigger file: what follows the YAML header.
local function triggerBody(path)
  return assert(slurp(path):match("%]%]%-%-\r?\n(.*)$"), "no header in " .. path)
end

-- Set globals, call fn, put every one of them back (also when fn fails).
local function withGlobals(stubs, fn)
  local saved, had = {}, {}
  for k, v in pairs(stubs) do saved[k] = rawget(_G, k); had[k] = true; _G[k] = v end
  local ok, err = pcall(fn)
  for k in pairs(had) do _G[k] = saved[k] end
  if not ok then error(err, 0) end
end

describe("mining/004_Prospect_General: the reminder an hour later", function()
  local function run()
    local timers, echoes = {}, 0
    withGlobals({
      send = function() end,
      gmcp = { Room = { Info = { name = "a mine", area = "the Hills" } } },
      tempTimer = function(t, what) timers[#timers + 1] = { t = t, what = what }; return #timers end,
      ataxiaEcho = function() echoes = echoes + 1 end,
    }, function() assert(compile(triggerBody(TR .. "mining/004_Prospect_General.lua")))() end)
    return timers, function() return echoes end
  end

  it("sets one timer of 3600 s whose action compiles and echoes the reminder", function()
    local timers, echoed = run()
    expect(#timers).toBe(1)
    expect(timers[1].t).toBe(3600)
    local what = timers[1].what
    if type(what) == "string" then
      local fn, err = compile(what)
      expect(fn ~= nil).toBeTrue() -- a string that is no Lua code never runs
      what = fn
    end
    local count = 0
    withGlobals({ ataxiaEcho = function() count = count + 1 end }, function() what() end)
    expect(count > 0).toBeTrue()
    expect(echoed()).toBe(0)
  end)
end)

describe("ataxia/004_Aff_gains_losses: every timer text is Lua code", function()
  it("each tempTimer(n, [[...]]) literal compiles", function()
    local src = slurp(LV .. "004_Aff_gains_losses.lua")
    local n = 0
    for text in src:gmatch("tempTimer%([^,%)]+,%s*%[%[(.-)%]%]%)") do
      n = n + 1
      local fn, err = compile(text)
      expect(fn ~= nil).toBeTrue()
    end
    expect(n > 0).toBeTrue()
  end)
end)

describe("highlighting/037_Denizen_Clumsy_Proc: the echo shows once in 3 s", function()
  local function fire(temp, now)
    local alerts = 0
    withGlobals({
      selectString = function() end, setBold = function() end, fg = function() end,
      deselect = function() end, resetFormat = function() end,
      line = "A hunter flails about clumsily.", matches = { "x", "A hunter" },
      getEpoch = function() return now end,
      ataxiaTemp = temp,
      ataxiaBasher_dsAlert = function() alerts = alerts + 1 end,
    }, function() assert(compile(triggerBody(TR .. "highlighting/037_Denizen_Clumsy_Proc.lua")))() end)
    return alerts
  end

  it("two lines 0.2 s apart echo once; a line 3.5 s later echoes again", function()
    local temp = {}
    expect(fire(temp, 1000.100)).toBe(1)
    expect(fire(temp, 1000.300)).toBe(0)
    expect(fire(temp, 1002.900)).toBe(0)
    expect(fire(temp, 1003.600)).toBe(1)
  end)
end)

describe("462_NEW_DEADEYES: a false in tarInsomnia holds", function()
  local function stare(insomnia)
    local ln = "Summoning up the curse of sicken, you stare at Agathon, giving him the evil eye."
    local after
    withGlobals({
      matches = { ln, "sicken", "Agathon" }, line = ln, target = "Agathon",
      isTargeted = function(n) return n == "Agathon" end,
      tarAffed = function() end, erAff = function() end, haveAff = function() return false end,
      tAffs = {}, tarInsomnia = insomnia, partyrelay = false, send = function() end,
      tempTimer = function() return 1 end, killTimer = function() end,
      ataxiaTemp = { contemplate = true },
    }, function()
      assert(compile(triggerBody(TR .. "462_NEW_DEADEYES.lua")))()
      after = _G.tarInsomnia
    end)
    return after
  end

  it("keeps false, and defaults an unset flag to true", function()
    expect(stare(false)).toBe(false)
    expect(stare(nil)).toBe(true)
  end)

  it("the 10 s timer after a sleep stare on a hypersomniac target ends in true (462 and 018_SLEEP)", function()
    for _, rel in ipairs({ "462_NEW_DEADEYES.lua", "apostate/018_SLEEP.lua" }) do
      local body = triggerBody(TR .. rel)
      local text = body:match("tarInsomnia = tempTimer%(10, %[%[(.-)%]%]%)")
      expect(text ~= nil).toBeTrue()
      local keep = rawget(_G, "tarInsomnia")
      tarInsomnia = "timer"
      assert(loadstring(text))()
      local after = tarInsomnia
      tarInsomnia = keep
      expect(after).toBe(true)
    end
  end)
end)

describe("session ids are on ataxiaTemp, not on a saved table", function()
  it("Pariah devour cooldown keeps its timer id on ataxiaTemp", function()
    local names = { "ataxiaBasher_swarmDevourCooldown", "ataxiaBasher_swarmDevourReady" }
    local keep = {}
    for _, n in ipairs(names) do keep[n] = rawget(_G, n) end
    local basher, temp = { swarmDevourTimerId = 66 }, {} -- 66: the field of an old save
    local killed = {}
    withGlobals({ ataxiaBasher = basher, ataxiaTemp = temp,
      tempTimer = function() return 42 end, killTimer = function(id) killed[#killed + 1] = id end }, function()
      dofile(LV .. "basher/006_Pariah_Cooldown.lua")
      -- the old saved id is cleared at load, never killed (it names a timer of another session)
      expect(basher.swarmDevourTimerId).toBeNil()
      expect(#killed).toBe(0)
      ataxiaBasher_swarmDevourCooldown()
      expect(temp.swarmDevourTimerId).toBe(42)
      expect(basher.swarmDevourTimerId).toBeNil()
      ataxiaBasher_swarmDevourReady()
      expect(temp.swarmDevourTimerId).toBeNil()
      expect(basher.swarmDevourReady).toBeTrue()
    end)
    for _, n in ipairs(names) do _G[n] = keep[n] end
  end)

  it("Balance tracking keeps its handler id on ataxiaTemp and kills the old one on a reload", function()
    local names = { "ataxia_gotbal", "ataxia_checkBalances" }
    local keep = {}
    for _, n in ipairs(names) do keep[n] = rawget(_G, n) end
    local killed, nextId = {}, 70
    -- handler = 55: the field of an old save. The merge-load wrote an id of an earlier session there.
    local at = { bals = { used = {}, timestamps = {}, handler = 55 }, settings = { highlighting = {} } }
    local temp = {}
    withGlobals({ ataxia = at, ataxiaTemp = temp,
      registerAnonymousEventHandler = function() nextId = nextId + 1; return nextId end,
      killAnonymousEventHandler = function(id) killed[#killed + 1] = id end }, function()
      dofile(LV .. "update_stuff/005_Balance_Tracking.lua")
      expect(temp.balsHandler).toBe(71)
      expect(at.bals.handler).toBeNil() -- cleared at load
      expect(#killed).toBe(0)           -- and not killed: 55 may be another script's handler now
      dofile(LV .. "update_stuff/005_Balance_Tracking.lua")
      expect(killed[1]).toBe(71)
      expect(temp.balsHandler).toBe(72)
      expect(at.bals.handler).toBeNil()
    end)
    for _, n in ipairs(names) do _G[n] = keep[n] end
  end)

  it("the curingset capture keeps its trigger and timer ids on ataxiaTemp", function()
    local keep = {}
    for _, n in ipairs({ "ataxia_curingsetRefresh", "ataxia_parseCuringsetList", "ataxia_curingsetState" }) do
      keep[n] = rawget(_G, n)
    end
    local at = { settings = {}, curingsets = {} }
    local temp = {}
    local nextId = 100
    withGlobals({ ataxia = at, ataxiaTemp = temp, ataxiaEcho = function() end, send = function() end,
      getEpoch = function() return 1000 end,
      tempRegexTrigger = function() nextId = nextId + 1; return nextId end,
      tempTimer = function() nextId = nextId + 1; return nextId end,
      killTrigger = function() end, killTimer = function() end }, function()
      dofile(LV .. "ataxia/009_Curingset_State.lua")
      ataxia_curingsetRefresh(function() end)
      expect(temp._csCollectT ~= nil).toBeTrue()
      expect(temp._csEndT ~= nil).toBeTrue()
      expect(temp._csTimer ~= nil).toBeTrue()
      expect(at._csCollectT).toBeNil()
      expect(at._csEndT).toBeNil()
      expect(at._csTimer).toBeNil()
    end)
    for n, v in pairs(keep) do _G[n] = v end
  end)
end)
