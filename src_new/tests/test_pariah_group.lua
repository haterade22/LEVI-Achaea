-- Pariah group contract. Break-back notes name the regression each case prevents.
-- The sr tests load the real alias, including its route and refusal messages.
local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains
local fileOk, fileErr = pcall(function()
local LEVI = "src_new/scripts/levi_ataxia/levi/"
local GROUP = LEVI .. "levi_scripts/pariah/002_Pariah_Group.lua"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua"
local function read(path)
  local f = assert(io.open(path, "r"), path)
  local source = f:read("*a")
  f:close()
  return source
end
local function sr()
  local source = assert(read(ALIAS):match("%]%]%-%-\r?\n(.*)$"), "missing Mudlet header")
  assert(loadstring(source, "=" .. ALIAS))()
end
local sent, echoed, affs, calls, frame, skips, holds
local armsOut = false
local function reset()
  sent, echoed, affs, calls, skips, holds = {}, {}, {}, {}, {}, {}
  frame = {}
  target = "Bob"
  gmcp = { Char = { Status = { class = "Pariah" }, Vitals = { bal = "1", eq = "1" } } }
  ataxia = { settings = { separator = ";" }, playersHere = { "Bob", "Ada" }, afflictions = {}, vitals = {} }
  ataxiaTemp, tAffs = {}, {}
  pariah = nil
  tdeliverance, reboundHold, ataxia_proneShieldHolding, ataxia_proneShieldHeldSay = nil, nil, nil, nil
  ataxia_pvpPress, ataxia_pvpEnd, ataxia_pvpRoute, ataxia_pvpRefuse = nil, nil, nil, nil
  armsOut = false
  send = function(s) sent[#sent + 1] = s end
  leviEcho = function(_, s) echoed[#echoed + 1] = s end
  ataxiaEcho = function(s) echoed[#echoed + 1] = s end
  haveAffV3 = function(a) return affs[a] == true end
  ataxia_selfArmsOut = function() return armsOut end
  combatQueue = function() calls[#calls + 1] = "combatQueue"; return "" end
  table.contains = function(t, value)
    for _, v in ipairs(t) do if v == value then return true end end
    return false
  end
  ataxiaWhy = {
    on = function() return true end, live = function() return true end, open = function() end,
    state = function() return { stack = { "pvp" }, frames = { pvp = frame } } end,
    pick = function(name, fmt, ...) frame.pick, frame.pickWhy = name, string.format(fmt, ...) end,
    skip = function(name, fmt, ...) skips[name] = string.format(fmt, ...) end,
    hold = function(fmt, ...) holds[#holds + 1] = string.format(fmt, ...) end,
  }
  dofile(LEVI .. "ataxia/017_Affliction_Management.lua")
  dofile(LEVI .. "ataxia/ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua")
  dofile(LEVI .. "ataxia/ataxia/007_Pariah_things.lua")
  dofile(GROUP)
end
local function aff(...) for _, a in ipairs({...}) do affs[a] = true end end
local function ready() aff("pyramides", "flushings", "rebbies") end
local function run() pariah_groupDispatch() end
local function last() return sent[#sent] end
local Q1, QN = "queue addclearfull free ", "queue add free "

describe("pariah group: rungs", function()
  -- Break-back: shield handling must beat every damage/support branch and needs no epitaph.
  it("shield wins over ready virulence when the blade is prepared", function()
    reset(); ready(); aff("shield"); pariah.state.bladePrepared = true
    run()
    expect(last()).toBe(QN .. "trace fissure Bob")
    expect(frame.pick).toBe("rung 1 fissure")
    expect(#sent).toBe(3)
  end)
  -- Break-back: never trace with a clean knife (the game refuses it), and never
  -- stamp preparation on submission; let blood instead.
  it("shield and an unprepared blade let blood, then trace once preparation is confirmed", function()
    reset(); ready(); aff("shield")
    combatQueue = function() return "parry head;" end
    run()
    expect(sent[1]).toBe("parry head")
    expect(last()).toBe(QN .. "crux let me")
    expect(frame.pick).toBe("rung 1 let blood")
    for _, s in ipairs(sent) do expect(s:find("trace", 1, true)).toBeNil() end
    expect(pariah.state.bladePrepared).toBeFalse()
    frame = {}
    pariah.state.bladePrepared = true; sent = {}; run()
    expect(last()).toBe(QN .. "trace fissure Bob")
  end)
  -- Break-back: do not copy solo's exposure gate or miss an available conversion.
  it("ready virulence uses the existing plague helper and no exposure requirement", function()
    reset(); ready()
    expect(pariah.canVirulence()).toBeTrue()
    run()
    expect(last()).toBe(Q1 .. "virulence Bob")
    expect(#sent).toBe(1)
    expect(frame.pick).toBe("rung 2 virulence")
  end)
  -- Break-back: a running confirmation timer forbids another virulence, but not damage.
  it("virulence timer falls through to wrack, then its clearing permits virulence", function()
    reset(); ready(); pariah.state.virulenceTimer = 99
    run()
    expect(last()).toBe(QN .. "blood wrack Bob")
    expect(frame.pick).toBe("rung 4 wrack")
    expect(pariah.state.virulenceTimer).toBe(99)
    pariah.state.virulenceTimer = nil; sent = {}; run()
    expect(last()).toBe(Q1 .. "virulence Bob")
  end)
  -- Break-back: build with the real missing-plague picker, never an invented venom table.
  it("below the helper threshold: sting the plague its picker returns", function()
    reset(); aff("pyramides", "rebbies")
    local picked = pariah.doVirulence()
    run()
    expect(last()).toBe(QN .. "swarm sting " .. picked .. " Bob")
    expect(frame.pick).toBe("rung 3 sting")
    expect(affs[picked]).toBeNil()
  end)
  -- Break-back: V1 flags cannot overrule V3; mycalium is not counted by canVirulence.
  it("V3 drives the threshold, including after a target switch", function()
    reset(); aff("pyramides", "flushings", "mycalium")
    tAffs.rebbies, tAffs.sandfever, tAffs.shield = true, true, true
    run()
    expect(frame.pick).toBe("rung 3 sting")
    ready(); sent, frame = {}, {}; run()  -- each press opens a new decision frame
    expect(frame.pick).toBe("rung 2 virulence")
    target, affs, sent, frame = "Ada", {}, {}, {}; run()
    expect(frame.pick).toBe("rung 3 sting")
    expect(last():find(" Ada", 1, true) ~= nil).toBeTrue()
  end)
  -- Break-back: both broken arms must not cause knife commands or arm attacks.
  it("both arms out: only ready virulence, with no wield entries", function()
    reset(); ready(); armsOut = true; run()
    expect(#sent).toBe(1)
    expect(sent[1]).toBe(Q1 .. "virulence Bob")
  end)
end)

describe("pariah group: holds and guard order", function()
  local cases = {
    { "class", function() gmcp.Char.Status.class = "Magi" end, "not Pariah" },
    { "missing GMCP", function() gmcp = nil end, "not Pariah" },
    { "target", function() target = "" end, "no target" },
    { "nil target", function() target = nil end, "no target" },
    { "aeon", function() ataxia.afflictions.aeon = true end, "aeon" },
    { "balance", function() gmcp.Char.Vitals.bal = "0" end, "balance" },
    { "equilibrium", function() gmcp.Char.Vitals.eq = "0" end, "equilibrium" },
    { "absent", function() ataxia.playersHere = { "Ada" } end, "not in ataxia.playersHere" },
    { "rebound", function() reboundHold = { gate = function(cb)
        expect(cb).toBe(pariah_groupDispatch); return true end } end, "rebound hold" },
    { "prone shield", function() ataxia_proneShieldHolding = function() return true end end, "prone-shield hold" },
  }
  for _, row in ipairs(cases) do
    -- Break-back for EACH guard: a held key must not reach combatQueue or overwrite a safe queue.
    it("guard " .. row[1] .. " holds before combatQueue with a reason", function()
      reset(); row[2](); run()
      expect(#sent).toBe(0); expect(#calls).toBe(0); expect(#holds).toBe(1)
      expect(holds[1]:find(row[3], 1, true) ~= nil).toBeTrue()
      local quiet = row[1] == "balance" or row[1] == "equilibrium" or row[1] == "rebound"
      expect(#echoed > 0).toBe(not quiet)
    end)
  end
  -- Break-back: repeated recovery/rebound presses must log without main-window spam.
  it("balance, equilibrium and rebound holds stay quiet with the recorder on or off", function()
    local setups = {
      function() gmcp.Char.Vitals.bal = "0" end,
      function() gmcp.Char.Vitals.eq = "0" end,
      function() reboundHold = { gate = function() return true end } end,
    }
    for _, setup in ipairs(setups) do
      reset(); setup(); run(); run()
      expect(#holds).toBe(2); expect(#echoed).toBe(0)
      ataxiaWhy = nil; run(); run()
      expect(#echoed).toBe(0); expect(#sent).toBe(0); expect(#calls).toBe(0)
    end
  end)
  -- Break-back: later guards must never hide the first cause or run side effects early.
  it("ordered guards report the earliest failing guard", function()
    for i = 1, #cases do
      reset()
      -- Missing GMCP prevents mutating later GMCP cases; test the normal ordered ladder.
      if i ~= 2 and i ~= 4 then
        for j = i, #cases do if j ~= 2 and j ~= 4 then cases[j][2]() end end
        run()
        expect(holds[1]:find(cases[i][3], 1, true) ~= nil).toBeTrue()
      end
    end
  end)
  local late = {
    { "Deliverance", function() combatQueue = function() tdeliverance = true; return "stand;" end end, "Deliverance" },
    { "target change", function() combatQueue = function() target = "Ada"; return "stand;" end end, "target changed" },
    { "paralysis", function() ataxia.afflictions.paralysis = true end, "paralysed" },
    { "arms and shield", function() armsOut = true; ready(); aff("shield") end, "shield breaker needs an arm" },
    { "arms and few plagues", function() armsOut = true end, "both arms" },
    { "arms and timer", function() armsOut = true; ready(); pariah.state.virulenceTimer = 99 end, "both arms" },
  }
  for _, row in ipairs(late) do
    -- Break-back: only Deliverance and target changes discard the defensive prefix.
    it(row[1] .. " holds after combatQueue with a reason", function()
      reset()
      combatQueue = function() return "parry head;" end
      local discard = row[1] == "Deliverance" or row[1] == "target change"
      ataxiaWhy.hold = function(_, reason)
        expect(#sent).toBe(discard and 0 or 1)
        if not discard then expect(sent[1]).toBe("parry head") end
        holds[#holds + 1] = reason
      end
      row[2](); run()
      expect(#sent).toBe(discard and 0 or 1); expect(#holds).toBe(1)
      if not discard then expect(sent[1]).toBe("parry head") end
      expect(holds[1]:find(row[3], 1, true) ~= nil).toBeTrue()
      expect(#echoed > 0).toBeTrue()
    end)
  end
  -- Break-back: every helper guard must preserve pre; canVirulence needs checkAffList.
  local missing = { "state", "canVirulence", "doVirulence", "haveAff", "checkAffList" }
  for _, name in ipairs(missing) do
    it("missing " .. name .. " sends the prefix before holding", function()
      reset(); ataxia.settings.separator = "::"
      combatQueue = function() return "parry head::" end
      if name == "haveAff" or name == "checkAffList" then _G[name] = nil else pariah[name] = nil end
      ataxiaWhy.hold = function(_, reason)
        expect(#sent).toBe(1); expect(sent[1]).toBe("parry head")
        holds[#holds + 1] = reason
      end
      run()
      expect(#sent).toBe(1)
      expect(holds[1]:find("not loaded", 1, true) ~= nil).toBeTrue()
      expect(#echoed > 0).toBeTrue()
    end)
  end
end)

describe("pariah group: queue and decision log", function()
  -- Break-back: Mudlet separators cannot split a queued attack into immediate commands.
  it("one free queue, separate sends, combatQueue prefix outside it", function()
    reset()
    combatQueue = function() return "g body;g gold;stand;" end
    run()
    expect(sent[1]).toBe("g body;g gold;stand")
    expect(sent[2]).toBe(Q1 .. "wield left knife")
    expect(sent[3]).toBe(QN .. "unwield right")
    for i = 2, #sent do
      expect(sent[i]:find(";", 1, true)).toBeNil()
      expect(sent[i]:find("::", 1, true)).toBeNil()
      expect(sent[i]:sub(1, i == 2 and #Q1 or #QN)).toBe(i == 2 and Q1 or QN)
    end
    expect(#sent).toBe(4)
  end)
  -- Break-back: a custom separator must not leak onto the end of the raw prefix.
  it("strips the configured separator from the combatQueue prefix", function()
    reset(); ataxia.settings.separator = "::"
    combatQueue = function() return "stand::" end
    run(); expect(sent[1]).toBe("stand")
  end)
  -- Break-back: command submission cannot pretend that a game action landed.
  it("sends do not stamp plagues, blade state, timers or saved session state", function()
    reset(); ready(); local saved = ataxia
    run(); run()
    expect(pariah.state.virulenceTimer).toBeNil()
    expect(pariah.state.bladePrepared).toBeFalse()
    expect(next(tAffs)).toBeNil(); expect(next(ataxiaTemp)).toBeNil()
    expect(ataxia).toBe(saved); expect(ataxia.pariahGroup).toBeNil()
  end)
  -- Break-back: combatQueue's pick must not hide the selected group rung.
  it("every rung logs a reason and retains combatQueue's choice as TAKEN", function()
    local setups = {
      function() aff("shield"); pariah.state.bladePrepared = true end, function() ready() end,
      function() end, function() ready(); pariah.state.virulenceTimer = 99 end,
    }
    for i, setup in ipairs(setups) do
      reset(); setup()
      combatQueue = function() ataxiaWhy.pick("parry", "left leg"); return "" end
      run()
      expect(frame.pick:find("rung " .. i, 1, true) ~= nil).toBeTrue()
      expect(frame.pickWhy:find("sends", 1, true) ~= nil).toBeTrue()
      expect(skips.parry:find("TAKEN", 1, true) ~= nil).toBeTrue()
    end
  end)
  -- Break-back: enabling the recorder must never change commands.
  it("recorder off and non-pvp frames leave the same round", function()
    reset(); run(); local expected = table.concat(sent, "|")
    sent = {}; ataxiaWhy = nil; run()
    expect(table.concat(sent, "|")).toBe(expected)
    sent = {}; ataxiaWhy = { live = function() return true end,
      state = function() return { stack = { "bash" } } end }; run()
    expect(table.concat(sent, "|")).toBe(expected)
  end)
  -- Break-back: reloads must preserve the live solo state and outstanding cooldown.
  it("loading group does not reset the solo state", function()
    reset(); pariah.state.virulenceTimer = 99
    local state = pariah.state
    dofile(GROUP)
    expect(pariah.state).toBe(state); expect(pariah.state.virulenceTimer).toBe(99)
  end)
  -- Break-back: a live confirmation, not a keypress, owns the existing cooldown.
  it("the real virulence trigger starts the delay that the group round obeys", function()
    reset(); ready(); run()
    expect(pariah.state.virulenceTimer).toBeNil()
    local delay, callback
    tempTimer = function(seconds, code) delay, callback = seconds, code; return 99 end
    killTimer = function() end
    selectString, fg, deselect, resetFormat = function() end, function() end, function() end, function() end
    line = "You send an arcane pulse into Bob, seeking to make the latent become rampant."
    dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/plague_swarm_related/009_Virulence_Used.lua")
    expect(delay).toBe(10) -- existing trigger 009:46, not a new game timing claim
    sent = {}; run(); expect(last()).toBe(QN .. "blood wrack Bob")
    assert(loadstring(callback))()
    sent = {}; run(); expect(last()).toBe(Q1 .. "virulence Bob")
  end)
  -- Break-back: missing helpers must produce a hold, not an indexing error.
  it("unloaded Pariah helpers hold with a reason", function()
    reset(); pariah.state = nil; run()
    expect(#sent).toBe(0)
    expect(holds[1]:find("not loaded", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("pariah group: real sr integration", function()
  -- Break-back: this branch must route only Pariah and expose its route to the decision log.
  it("real alias routes Pariah and leaves an unsupported class alone", function()
    reset()
    local route, detail
    ataxia_pvpRoute = function(name, why) route, detail = name, why end
    sr(); expect(route).toBe("pariah_groupDispatch"); expect(#sent > 0).toBeTrue()
    expect(detail).toBe("damage and plague support")
    gmcp.Char.Status.class, sent, route = "Unknown", {}, nil
    sr(); expect(#sent).toBe(0); expect(route).toBeNil()
  end)
  -- Break-back: an unloaded script cannot silently swallow sr.
  it("real alias says when the group script is absent", function()
    reset(); pariah_groupDispatch = nil
    local reason
    ataxia_pvpRefuse = function(text) reason = text end
    sr()
    expect(#sent).toBe(0)
    expect(reason).toBe("sr: the Pariah group script (pariah/002) is not loaded")
    expect(echoed[1]).toBe(reason .. ".")
  end)
end)
describe("pariah group: dossier", function()
  -- Break-back: do not send readers to install an existing alias or deny captured hits.
  it("documents the installed alias and captured Fissure and Sting lines", function()
    local section = assert(read(".claude/classes/pariah.md"):match("## Group round %(`sr`%)%s*(.*)"))
    for _, stale in ipairs({ "PARTIAL", "not installed", "NOT RUN", "handoff", "proposed alias", "alias was not edited", "no matching combat execution lines" }) do
      expect(section:find(stale, 1, true)).toBeNil()
    end
    expect(section:find("2026-11-01_claes_runewarden-vs-pariah_loss_WKuEakBZ.txt:1116", 1, true) ~= nil).toBeTrue()
    expect(section:find("2026-11-01_claes_runewarden-vs-pariah_loss_4c_SeyaA.txt:120", 1, true) ~= nil).toBeTrue()
  end)
end)
end)

-- Restore every replaced or added global, including nil originals and table.contains.
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
table.contains = tableContains
if not fileOk then error("test_pariah_group.lua stopped early: " .. tostring(fileErr)) end
