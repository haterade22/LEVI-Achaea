-- Bard group round. The real Bard helpers and haveAff -> haveAffV3 adapter run here.
-- Each case names its break-back: the regression that must make it fail.
-- The real sr alias is loaded, including its route and missing-script refusal.
require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains

local fileOk, fileErr = pcall(function()
local LEVI = "src_new/scripts/levi_ataxia/levi/"
local GROUP = LEVI .. "levi_scripts/bard/002_Bard_Group.lua"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua"
local function aliasBody()
  local f = assert(io.open(ALIAS, "r"), ALIAS)
  local source = f:read("*a"); f:close()
  return assert(loadstring(assert(source:match("%]%]%-%-\r?\n(.*)$")), "=" .. ALIAS))
end
local sent, echoed, affs, reads, cqCalls, log, frame
local function reset()
  sent, echoed, affs, reads, cqCalls = {}, {}, {}, {}, 0
  target, tAffs, ataxiaTemp = "Bob", {}, {}
  ataxia = { settings = { separator = ";" }, playersHere = { "Bob", "Ada" }, afflictions = {} }
  gmcp = { Char = { Status = { class = "Bard" }, Vitals = { bal = "1", eq = "1" } } }
  reboundHold, ataxia_proneShieldHolding, ataxia_proneShieldHeldSay = nil, nil, nil
  ataxia_selfArmsOut = function() return false end
  ataxia_pvpPress, ataxia_pvpEnd, ataxia_pvpRoute, ataxia_pvpRefuse = nil, nil, nil, nil
  tdeliverance, bard, bard_groupDispatch = nil, nil, nil
  bladefinale, bardsunset, bardsunrise, bardtempo = false, false, false, "front"
  bardtemposequence, bardtempostance = 0, "none"
  envenomList = { "old-venom" }
  lb = nil -- this round does not need solo limb preparation
  send = function(cmd) sent[#sent + 1] = cmd end
  leviEcho = function(_, msg) echoed[#echoed + 1] = msg end
  ataxiaEcho = function(msg) echoed[#echoed + 1] = msg end
  cecho, killAlias = function() end, function() end
  tempAlias = function() return 1 end
  table.contains = function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
  haveAffV3 = function(a) reads[a] = true; return affs[a] == true end
  combatQueue = function() cqCalls = cqCalls + 1; return "" end
  ataxiaWhy = nil
  dofile(LEVI .. "ataxia/017_Affliction_Management.lua")
  dofile(LEVI .. "levi_scripts/bard/001_LeviBard.lua")
  dofile(GROUP)
end
local function logging(pick)
  log, frame = { picks = {}, skips = {}, holds = {} }, { pick = pick }
  ataxiaWhy = {
    on = function() return true end, live = function() return true end, open = function() end,
    state = function() return { stack = { "pvp" }, frames = { pvp = frame } } end,
    pick = function(name, fmt, ...)
      frame.pick, frame.pickWhy = name, string.format(fmt, ...)
      log.picks[#log.picks + 1] = { name, frame.pickWhy }
    end,
    skip = function(name, fmt, ...) log.skips[name] = string.format(fmt, ...) end,
    hold = function(fmt, ...) log.holds[#log.holds + 1] = string.format(fmt, ...) end,
  }
end
local function last() return sent[#sent] end
local Q1, QN = "queue addclearfull free ", "queue add free "

describe("bard group: rungs and shared helpers", function()
  -- Break-back: removing the new file or its public entry makes this fail first.
  it("loads a callable group entry", function()
    reset()
    expect(type(bard_groupDispatch)).toBe("function")
  end)

  local cases = {
    { "shield", { shield = true, rebounding = true, earworm = true }, "punctuate", "rung 1 punctuate (shield)" },
    { "rebounding", { rebounding = true, earworm = true }, "punctuate", "rung 2 punctuate (rebounding)" },
    { "earworm missing", {}, "flick", "rung 3 flick" },
    { "earworm present", { earworm = true }, "jab", "rung 4 jab" },
  }
  for _, row in ipairs(cases) do
    local c = row
    -- Break-back: deleting/reordering this rung changes the main command or logged rung.
    it(c[1] .. ": exact attack and decision record", function()
      reset(); logging("bard_groupDispatch")
      affs = c[2]
      local ok = bard_groupDispatch()
      expect(ok).toBeTrue()
      expect(#sent).toBe(3)
      expect(sent[1]).toBe(Q1 .. "wield left lyre")
      expect(sent[2]).toBe(QN .. "wield right rapier")
      expect(last()).toBe(QN .. "blade " .. c[3] .. " Bob " .. (c[3] == "jab" and "torso " or "") .. "paean")
      expect(frame.pick).toBe(c[4])
      expect(frame.pickWhy).toContain("sends")
      expect(frame.pickWhy).toContain("paean")
      expect(#log.picks).toBe(1)
      expect(ataxiaTemp.bardGroup.rung).toBe(c[4])
      expect(ataxiaTemp.bardGroup.target).toBe("Bob")
      expect(ataxia.bardGroup).toBeNil()
    end)
  end

  for _, defence in ipairs({ "shield", "rebounding" }) do
    local d = defence
    -- Break-back: replacing the existing defence helper with V3-only misses the text/GMCP gap.
    it(d .. ": preserves the solo helper's V1 defence fallback", function()
      reset(); tAffs[d] = true
      bard_groupDispatch()
      expect(last()).toBe(QN .. "blade punctuate Bob paean")
      expect(reads[d]).toBeTrue()
    end)
  end

  -- Break-back: reading raw tAffs for earworm chooses jab despite the V3 cure.
  it("earworm uses V3 even when the V1 cache disagrees", function()
    reset(); tAffs.earworm = true
    bard_groupDispatch()
    expect(last()).toBe(QN .. "blade flick Bob paean")
    expect(reads.earworm).toBeTrue()
  end)

  local refrainCases = {
    { "paralysis", "paean" }, { "asthma", "ode" }, { "slickness", "ghazal" },
    { "lethargy", "elegy" }, { "sensitivity", "prosodion" }, { "dizziness", "bhajan" },
    { "addiction", "gusheh" },
  }
  for i, row in ipairs(refrainCases) do
    local index, c = i, row
    -- Break-back: a hardcoded paean or reordered/copied priority fails a later refrain case.
    it("shared refrain picker: missing " .. c[1], function()
      reset()
      for j = 1, index - 1 do affs[refrainCases[j][1]] = true end
      local real, calls = bard.selectRefrain, 0
      bard.selectRefrain = function() calls = calls + 1; return real() end
      bard_groupDispatch()
      expect(calls).toBe(1)
      expect(last()).toBe(QN .. "blade flick Bob " .. c[2])
      expect(reads[c[1]]).toBeTrue()
    end)
  end
  -- Break-back: no fallback leaves the attack empty when the whole support list is present.
  it("shared refrain fallback is paean", function()
    reset()
    for _, c in ipairs(refrainCases) do affs[c[1]] = true end
    bard_groupDispatch()
    expect(last()).toBe(QN .. "blade flick Bob paean")
  end)

  -- Break-back: trusting finale or limb flags reintroduces the solo route on a group press.
  it("solo finale and limb flags cannot replace the group attack", function()
    reset(); bladefinale, bardsunset, bardsunrise = true, true, true
    tAffs.crescendo = 5 -- legacy fixture: kb/raw/abadmin/composition_finale_3189.txt:11
    bard.calcPreps = function() error("group must not require limb preps") end
    bard_groupDispatch()
    expect(last()).toBe(QN .. "blade flick Bob paean")
  end)
end)

describe("bard group: ordered guards", function()
  local guards = {
    { "class", function() gmcp.Char.Status.class = "Psion"; target = nil end, "class", 0 },
    { "missing GMCP", function() gmcp = nil end, "class", 0 },
    { "target", function() target = nil; ataxia.afflictions.aeon = true end, "target", 0 },
    { "empty target", function() target = "" end, "target", 0 },
    { "aeon", function() ataxia.afflictions.aeon = true; gmcp.Char.Vitals.bal = "0" end, "aeon", 0 },
    { "balance", function() gmcp.Char.Vitals.bal = "0"; ataxia.playersHere = {} end, "balance", 0 },
    { "equilibrium", function() gmcp.Char.Vitals.eq = "0" end, "equilibrium", 0 },
    { "missing vitals", function() gmcp.Char.Vitals = nil end, "balance", 0 },
    { "absent target", function()
        ataxia.playersHere = {}; reboundHold = { gate = function() error("too early") end }
      end, "not in", 0 },
    { "rebound hold", function()
        reboundHold = { gate = function(fn) expect(fn).toBe(bard_groupDispatch); return true end }
        ataxia_proneShieldHolding = function() error("too early") end
      end, "rebound hold", 0 },
    { "prone shield", function() ataxia_proneShieldHolding = function() return true end end, "prone-shield", 0 },
    { "Deliverance", function() tdeliverance = true end, "Deliverance", 1 },
    { "target changed by combatQueue", function()
        combatQueue = function() cqCalls = cqCalls + 1; target = "Ada"; return "stand;" end
      end, "target changed", 1 },
    { "paralysis after combatQueue", function() ataxia.afflictions.paralysis = true end, "paralysed", 1 },
    { "both arms out", function() ataxia_selfArmsOut = function() return true end end, "both arms", 1 },
  }
  for _, row in ipairs(guards) do
    local c = row
    -- Break-back: delete/move this guard and it sends, calls the next guard, or loses its reason.
    it(c[1] .. " holds before later work and gives a reason", function()
      reset(); logging(); c[2]()
      local marker = { held = true }; ataxiaTemp.bardGroup = marker
      local ok, reason = bard_groupDispatch()
      expect(ok).toBeNil(); expect(reason).toContain(c[3])
      expect(#sent).toBe(0); expect(cqCalls).toBe(c[4])
      expect(#log.holds).toBe(1); expect(log.holds[1]).toContain(c[3])
      expect(ataxiaTemp.bardGroup).toBe(marker)
      expect(bard.state.lastRefrain).toBeNil()
    end)
  end
  -- Break-back: dropping pre on paralysis loses combatQueue's pending defence.
  it("sends the combatQueue prefix before holding for paralysis", function()
    reset(); logging(); ataxia.afflictions.paralysis = true
    ataxia.settings.separator = "::"
    combatQueue = function()
      cqCalls = cqCalls + 1
      ataxiaWhy.pick("parry", "parry left leg")
      return "parry left leg::"
    end
    ataxiaWhy.hold = function(fmt, ...)
      expect(sent[1]).toBe("parry left leg")
      log.holds[#log.holds + 1] = string.format(fmt, ...)
    end
    local ok, why = bard_groupDispatch()
    expect(ok).toBeNil(); expect(why).toContain("paralysed")
    expect(cqCalls).toBe(1); expect(#sent).toBe(1)
    expect(sent[1]).toBe("parry left leg")
    expect(#log.holds).toBe(1)
    expect(ataxiaTemp.bardGroup).toBeNil()
    expect(bard.state.lastRefrain).toBeNil()
    expect(envenomList[1]).toBe("old-venom")
  end)
  -- Break-back: no arm guard queues attacks; an early arm guard drops pre.
  it("checks both arms after combatQueue and its prefix send, then holds", function()
    reset(); logging()
    combatQueue = function() cqCalls = cqCalls + 1; return "parry right leg;" end
    local checked = false
    ataxia_selfArmsOut = function()
      expect(cqCalls).toBe(1); expect(sent[1]).toBe("parry right leg")
      checked = true
      return true
    end
    local ok, why = bard_groupDispatch()
    expect(checked).toBeTrue()
    expect(ok).toBeNil(); expect(why).toContain("both arms")
    expect(#sent).toBe(1); expect(#log.holds).toBe(1)
    expect(ataxiaTemp.bardGroup).toBeNil()
    expect(bard.state.lastRefrain).toBeNil()
    expect(envenomList[1]).toBe("old-venom")
  end)
  -- Break-back: omitting the shared reporter loses its remaining-time message.
  it("reports a prone-shield hold through the shared helper before returning", function()
    reset(); logging()
    ataxia_proneShieldHolding = function() return true end
    local said = {}
    ataxia_proneShieldHeldSay = function(what) said[#said + 1] = what end
    local ok, why = bard_groupDispatch()
    expect(ok).toBeNil(); expect(why).toContain("prone-shield")
    expect(#said).toBe(1); expect(said[1]).toBe("the bard group round")
    expect(#sent).toBe(0); expect(cqCalls).toBe(0)
    expect(#log.holds).toBe(1)
  end)
  -- Break-back: a missing helper silently returns or throws instead of explaining the missing script.
  it("missing solo helpers hold with a reason", function()
    reset(); bard = nil
    local ok, why = bard_groupDispatch()
    expect(ok).toBeNil(); expect(why).toContain("bard/001")
    expect(#sent).toBe(0)
  end)
  -- Break-back: making combatQueue optional bypasses its defence and target checks.
  it("missing combatQueue holds with a reason", function()
    reset(); combatQueue = nil
    local ok, why = bard_groupDispatch()
    expect(ok).toBeNil(); expect(why).toContain("combatQueue")
    expect(#sent).toBe(0)
  end)
  -- Break-back: requiring an invented spec field blocks the shared-skill round.
  it("shared skills need no variant field in vitals", function()
    reset(); ataxia.vitals = nil
    bard_groupDispatch()
    expect(last()).toBe(QN .. "blade flick Bob paean")
  end)
end)

describe("bard group: queue and decision log", function()
  -- Break-back: joining the attacks or prefix into one queue entry fails these exact sends.
  it("combatQueue prefix is separate; one free queue with one command per entry", function()
    reset(); ataxia.settings.separator = "::"
    combatQueue = function() cqCalls = cqCalls + 1; return "g body::g gold::stand::" end
    bard_groupDispatch()
    expect(sent[1]).toBe("g body::g gold::stand")
    expect(sent[2]).toBe(Q1 .. "wield left lyre")
    expect(sent[3]).toBe(QN .. "wield right rapier")
    expect(sent[4]).toBe(QN .. "blade flick Bob paean")
    for i = 2, #sent do
      expect(sent[i]:find(";", 1, true)).toBeNil()
      expect(sent[i]:find("::", 1, true)).toBeNil()
    end
    expect(cqCalls).toBe(1)
  end)
  -- Break-back: picking before combatQueue ignores newly observed defences.
  it("combatQueue runs before the attack decision", function()
    reset(); combatQueue = function() affs.shield = true; return "" end
    bard_groupDispatch()
    expect(last()).toBe(QN .. "blade punctuate Bob paean")
  end)
  -- Break-back: recording an affliction at send time turns an unexecuted flick into a jab next press.
  it("repeat presses wait for tracking, and a new called target is used", function()
    reset(); bard_groupDispatch(); bard_groupDispatch()
    expect(last()).toBe(QN .. "blade flick Bob paean")
    expect(tAffs.earworm).toBeNil()
    target = "Ada"; affs = { earworm = true }; bard_groupDispatch()
    expect(last()).toBe(QN .. "blade jab Ada torso paean")
    expect(ataxiaTemp.bardGroup.target).toBe("Ada")
  end)
  -- Break-back: the stale solo venom list must not describe this unenvenomed blade attack.
  it("clears solo venom metadata only on an accepted round", function()
    reset(); gmcp.Char.Vitals.eq = "0"; bard_groupDispatch()
    expect(envenomList[1]).toBe("old-venom")
    gmcp.Char.Vitals.eq = "1"; bard_groupDispatch()
    expect(#envenomList).toBe(0)
  end)
  -- Break-back: overwriting or retaining combatQueue's pick hides one of the two decisions.
  it("combatQueue pick becomes TAKEN skip; the attack stays the round pick", function()
    reset(); logging()
    combatQueue = function() ataxiaWhy.pick("parry", "parry left leg"); return "" end
    bard_groupDispatch()
    expect(frame.pick).toBe("rung 3 flick")
    expect(log.skips.parry).toContain("TAKEN: parry left leg")
  end)
  -- Break-back: instrumentation that changes the action fails this equivalence check.
  it("logging on, off, absent, or faulty cannot change sends", function()
    reset(); bard_groupDispatch(); local wanted = table.concat(sent, "|")
    reset(); logging(); bard_groupDispatch()
    expect(table.concat(sent, "|")).toBe(wanted)
    reset(); logging(); ataxiaWhy.on = function() return false end; ataxiaWhy.live = function() return false end
    bard_groupDispatch(); expect(table.concat(sent, "|")).toBe(wanted)
    reset(); logging(); ataxiaWhy.state = function() error("log fault") end
    bard_groupDispatch(); expect(table.concat(sent, "|")).toBe(wanted)
  end)
  -- Break-back: declining to open a frame makes a rebound callback's decision disappear.
  it("a callback with no alias frame opens a pvp frame", function()
    reset(); logging(); local live, opened = false, nil
    ataxiaWhy.live = function() return live end
    ataxiaWhy.open = function(kind) opened, live = kind, true end
    bard_groupDispatch()
    expect(opened).toBe("pvp"); expect(frame.pick).toBe("rung 3 flick")
  end)
end)

describe("bard group: real sr alias", function()
  -- Break-back: deleting the real Bard branch or changing its route fails this case.
  it("routes Bard through the installed alias and names the route", function()
    reset()
    local route, detail, pressed, ended, refused
    ataxia_pvpRoute = function(name, why) route, detail = name, why end
    ataxia_pvpPress = function(name) pressed = name end
    ataxia_pvpEnd = function(name) ended = name end
    ataxia_pvpRefuse = function(why) refused = why end
    aliasBody()()
    expect(route).toBe("bard_groupDispatch"); expect(detail).toBe("damage and support")
    expect(pressed).toBe("sr"); expect(ended).toBe("sr"); expect(refused).toBeNil()
    expect(last()).toBe(QN .. "blade flick Bob paean")
  end)
  -- Break-back: losing either the refusal log or echo fails with the dispatcher absent.
  it("reports the exact refusal when the Bard dispatch function is nil", function()
    reset(); bard_groupDispatch = nil
    local route, refused
    ataxia_pvpRoute = function(name) route = name end
    ataxia_pvpRefuse = function(why) refused = why end
    aliasBody()()
    expect(route).toBeNil(); expect(#sent).toBe(0)
    expect(refused).toBe("sr: the Bard group script (bard/002) is not loaded")
    expect(echoed[#echoed]).toBe("sr: the Bard group script (bard/002) is not loaded.")
  end)
  -- Break-back: an unconditional Bard branch also dispatches an unrelated class.
  it("does not route an unrelated class to Bard", function()
    reset(); gmcp.Char.Status.class = "Unknown"
    local called = false
    bard_groupDispatch = function() called = true end
    aliasBody()()
    expect(called).toBeFalse(); expect(#sent).toBe(0); expect(#echoed).toBe(0)
  end)
end)
end)

-- Shared runner: restore old values, including nil, even if loading a real script fails.
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do if _G[k] ~= v then _G[k] = v end end
table.contains = tableContains
if not fileOk then error("test_bard_group.lua stopped early: " .. tostring(fileErr)) end
