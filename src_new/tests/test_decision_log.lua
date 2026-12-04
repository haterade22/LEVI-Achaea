--- test_decision_log.lua -- the decision log (misc_scripts/034, `why`), Stage 1 of
-- docs/plans/decision-log.md.
--
-- Loads the REAL 034 and the REAL send wrapper (031). Pins the frame API, the de-duplication, the
-- bounds, the file rows (io.open mocked: nothing reaches the disk), the fault rule (the log goes off
-- once, the round is unharmed), the live view (the "Why" tab and `why main on`), the `why` command,
-- and that the send wrapper sends byte for byte the same with the log on, off, or not loaded.
-- One shared Lua state: every global this file creates or replaces is restored at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realIo = io

local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
local LOG = SCR .. "misc_scripts/034_Decision_Log.lua"
local TRAITS = SCR .. "misc_scripts/031_Traits.lua"

-- Clock, timers (fired by hand), echoes, files.
local clock = 1764345600.25
local timers, echoes, files, raw = {}, {}, {}, {}
getEpoch = function() return clock end
tempTimer = function(d, fn) timers[#timers + 1] = { d = d, fn = fn, live = true }; return #timers end
killTimer = function(id) if timers[id] then timers[id].live = false end end
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end
getMudletHomeDir = function() return "/home/levi" end
ataxiaEcho = function(m) echoes[#echoes + 1] = tostring(m) end
-- The main window and `why` print a coloured head (cecho) and a body (echo, which reads no tags).
cecho = function(m) echoes[#echoes + 1] = tostring(m) end
local bodies = {}
echo = function(m) echoes[#echoes + 1] = tostring(m); bodies[#bodies + 1] = tostring(m) end
ataxiaVersion = "test"
lfs = nil
ataxia_saveSettings = function() end
io = setmetatable({
  open = function(path, mode)
    files[path] = files[path] or ""
    return {
      write = function(_, data) files[path] = files[path] .. data end,
      close = function() end,
    }
  end,
}, { __index = realIo })

ataxia = { settings = { separator = ";" }, vitals = { hpp = 62, mp = 4000, maxmp = 5000 },
  defences = {}, afflictions = {}, denizensHere = { ["101"] = "a rat", ["102"] = "a rat" } }
ataxiaTemp = {}
ataxiagui = nil
target = "101"
gmcp = { Char = { Status = { class = "Magi" }, Vitals = { eq = "1", bal = "1" } }, Room = { Info = { num = 91234 } } }

local okLoad, errLoad = pcall(dofile, LOG)
local W = ataxiaWhy

-- Fire every live timer of delay `d` (nil: any), as the end of a pass or the flush clock would.
local function fire(d)
  for i, t in ipairs(timers) do
    if t.live and (d == nil or t.d == d) then
      t.live = false
      t.fn()
    end
  end
end
local function pass() fire(0) end
local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function fileText()
  local all = {}
  local paths = {}
  for p in pairs(files) do paths[#paths + 1] = p end
  table.sort(paths)
  for _, p in ipairs(paths) do all[#all + 1] = files[p] end
  return table.concat(all)
end
local function rows(kind)
  local out = {}
  for line in fileText():gmatch("[^\n]+") do
    local k = line:match("^%d%d:%d%d:%d%d%.%d%d%d (%S+) ")
    if k == kind then out[#out + 1] = line end
  end
  return out
end
local function echoed(part)
  for _, e in ipairs(echoes) do if has(e, part) then return true end end
  return false
end

local function fresh()
  clock = 1764345600.25
  timers, echoes, files, raw, bodies = {}, {}, {}, {}, {}
  ataxiaTemp = {}
  ataxia.settings = { separator = ";" }
  ataxiagui = nil
  W.FILE_CAP, W.DAY_CAP, W.TAB_WIDTH = 5 * 1024 * 1024, 20 * 1024 * 1024, 0
  return W.state()
end

-- One Magi-like round: the frame, three skips, the pick, the send.
local function round(left, pickName)
  W.open("basher")
  W.useLadder("basher.Magi", { "erode", "masteroffour", "hellfumes", "horripilation" })
  W.skip("erode", "no denizen shield up")
  W.skip("masteroffour", "on its 30 s cooldown: %.0f s left", left or 12)
  W.skip("horripilation", "below the pick, never reached")
  W.pick(pickName or "hellfumes", "the Evocation of Fire proc is ready, %s denizens here", 2)
  W.onSent("queue addclearfull freestand stand;cast hellfumes")
  W.close("basher")
end

local ok, err = pcall(function()
if not okLoad then error("034 failed to load: " .. tostring(errLoad), 0) end

describe("decision log: off", function()
  it("why off: no frame, no record, no timer, no row", function()
    local w = fresh()
    ataxia.settings.why = { on = false }
    round()
    ataxia_decision("kite", "start", "x")
    expect(w.nOpen).toBe(0)
    expect(w.records).toBe(0)
    expect(#timers).toBe(0)
    expect(next(w.ring)).toBeNil()
    expect(W.live()).toBeFalse()
  end)

  it("with no frame open, skip / pick / hold record nothing", function()
    local w = fresh()
    W.skip("a", "b"); W.pick("c", "d"); W.hold("e"); W.onSent("x")
    expect(w.records).toBe(0)
    expect(w.nOpen).toBe(0)
  end)
end)

describe("decision log: frames and records", function()
  it("a frame gives one record with the pick, the skips in ladder order, sent and the facts", function()
    local w = fresh()
    round()
    expect(w.records).toBe(1)
    local r = W._records(nil, 1)[1]
    expect(r.sys).toBe("basher")
    expect(r.pick).toBe("hellfumes")
    expect(r.pickWhy).toBe("the Evocation of Fire proc is ready, 2 denizens here")
    expect(#r.sn).toBe(2) -- horripilation is below the pick: never reached, dropped
    expect(r.sn[1]).toBe("erode")
    expect(r.sw[2]).toBe("on its 30 s cooldown: 12 s left")
    expect(r.sent).toBe("queue addclearfull freestand stand;cast hellfumes")
    expect(has(r.facts, "hp=62 mp=80 eq=1 bal=1 den=2 tgt=101 room=91234 shield=0 prone=0 class=Magi")).toBeTrue()
    expect(has(r.facts, "reckless=")).toBeFalse()
    expect(has(r.facts, "hidden=")).toBeFalse()
  end)

  -- 2026-12-04, ripple 45: 307 s of rows with hp=100 while Bravado hid our health
  -- (kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt, section B).
  it("reckless, the facts say so, and while health is hidden they carry the estimate", function()
    local w = fresh()
    -- The REAL 001 (the tower test of the affix) and the REAL 018 (the facts): no stub of the facts.
    local saved = {}
    for _, k in ipairs({ "ataxia_hiddenHpFacts", "ataxia_hiddenHpTick", "ataxia_healthHidden", "ataxiaBasher_bravado",
                         "ataxiaBasher", "mnemBravado", "bashStats", "gmcp", "send" }) do saved[k] = _G[k] end
    ataxiaBasher = { inMnemosyne = true }
    dofile(SCR .. "basher/001_Bashing_Functions.lua")
    dofile(SCR .. "basher/018_Hidden_Health.lua")
    ataxiaBasher.inMnemosyne = true
    mnemBravado = true
    bashStats = {}
    send = function() end
    gmcp = { Char = { Status = { class = "Magi" }, Vitals = { eq = "1", bal = "1", hp = "5000", maxhp = "5000" } },
             Room = { Info = { num = 91234 } } }
    ataxia.vitals.hp, ataxia.vitals.maxhp = 5000, 5000
    ataxia.afflictions.recklessness = true
    ataxia_hiddenHpTick()
    round()
    local r = W._records(nil, 1)[1]
    ataxia.afflictions.recklessness = nil
    for k, v in pairs(saved) do _G[k] = v end
    ataxia.vitals.hp, ataxia.vitals.maxhp = nil, nil
    expect(w.records).toBe(1)
    expect(has(r.facts, "class=Magi reckless=1 hidden=Bravado hpEst=100")).toBeTrue()
  end)

  it("a rung above the pick with no reason shows as not taken", function()
    fresh()
    W.open("basher")
    W.useLadder("basher.Magi", { "erode", "masteroffour", "hellfumes" })
    W.pick("hellfumes", "ready")
    W.close()
    local r = W._records(nil, 1)[1]
    expect(r.gaps[1]).toBe("erode")
    expect(r.gaps[2]).toBe("masteroffour")
    pass()
    fire(W.FLUSH)
    expect(has(rows("D")[1], "skip erode: not taken (no reason recorded); masteroffour: not taken (no reason recorded)")).toBeTrue()
  end)

  it("a name appears once: a helper called twice overwrites its entry; a pick removes its skip", function()
    fresh()
    W.open("basher")
    W.skip("kite", "first")
    W.skip("kite", "second")
    W.skip("quake", "no boon")
    W.pick("quake", "ready")
    W.close()
    local r = W._records(nil, 1)[1]
    expect(#r.sn).toBe(1)
    expect(r.sw[1]).toBe("second")
  end)

  it("a frame with nothing picked, held, sent or dropped says so", function()
    fresh()
    W.open("basher")
    W.close()
    expect(W._records(nil, 1)[1].hold).toBe("nothing was sent and no reason was given")
  end)

  it("frames close by themselves at the end of the pass", function()
    local w = fresh()
    W.open("basher")
    W.hold("the danger level says wait")
    expect(w.nOpen).toBe(1)
    pass()
    expect(w.nOpen).toBe(0)
    expect(W._records(nil, 1)[1].hold).toBe("the danger level says wait")
  end)

  it("a frame still open when its system opens again closed as stopped before it finished", function()
    fresh()
    W.open("basher")
    W.open("basher")
    W.pick("x", "y")
    W.close()
    local list = W._records(nil, 2)
    expect(list[2].hold).toBe("the round stopped before it finished (an error?)")
    expect(list[1].pick).toBe("x")
  end)

  it("a fifth system is refused and counted, and its records land in no other frame", function()
    local w = fresh()
    for _, s in ipairs({ "a", "b", "c", "d" }) do W.open(s) end
    W.open("e")
    expect(w.refused).toBe(1)
    W.skip("from-e", "must not reach d")
    W.close("e")
    W.pick("d-pick", "ok")
    pass()
    for _, r in ipairs(W._records()) do
      for _, n in ipairs(r.sn) do expect(n == "from-e").toBeFalse() end
    end
    expect(w.records).toBe(4)
  end)

  it("the skip list keeps MAX_SKIPS and says how many more it did not keep; sent keeps MAX_SENT", function()
    fresh()
    W.open("basher")
    for i = 1, W.MAX_SKIPS + 5 do W.skip("rung" .. i, "no") end
    for _ = 1, 30 do W.onSent(string.rep("x", 50)) end
    W.close()
    local r = W._records(nil, 1)[1]
    expect(#r.sn).toBe(W.MAX_SKIPS + 1)
    expect(r.sn[#r.sn]).toBe("(more)")
    expect(r.sw[#r.sw]).toBe("5 further skipped option(s) were not kept")
    expect(#r.sent).toBe(W.MAX_SENT + 3)
  end)

  it("a skip list under the bound has no (more) entry", function()
    fresh()
    W.open("basher")
    for i = 1, 3 do W.skip("rung" .. i, "no") end
    W.pick("x", "y")
    W.close()
    local r = W._records(nil, 1)[1]
    expect(#r.sn).toBe(3)
  end)

  it("a boolean or nil argument still gives the sentence, not the pattern (Lua 5.1 format)", function()
    fresh()
    W.open("basher")
    W.skip("vivisect", "needs conflagrated (%s) and arms %s", false, nil)
    W.pick("x", "prone is %s, %d denizens", true, 2)
    W.close()
    local r = W._records(nil, 1)[1]
    expect(r.sw[1]).toBe("needs conflagrated (false) and arms nil")
    expect(r.pickWhy).toBe("prone is true, 2 denizens")
  end)

  it("ataxia_decision records one line, with opts.skip and opts.facts", function()
    fresh()
    ataxia_decision("kite", "step s", "stormhammer is out", { skip = { { "fly", "indoors" } }, facts = { phase = "cast" } })
    ataxia_decision("kite", "hold", "not kiting: Prey")
    local list = W._records(nil, 2)
    expect(list[2].pick).toBe("step s")
    expect(list[2].sn[1]).toBe("fly")
    expect(has(list[2].facts, "phase=cast")).toBeTrue()
    expect(list[1].hold).toBe("not kiting: Prey")
  end)
end)

describe("decision log: de-duplication", function()
  it("the same decision 20 times is one D row and, when it changes, one R x20 row", function()
    local w = fresh()
    for i = 1, 20 do
      round()
      clock = clock + 0.5
    end
    expect(w.records).toBe(1)
    expect(W._records(nil, 1)[1].n).toBe(20)
    round(nil, "quake")
    pass()
    fire(W.FLUSH)
    expect(#rows("D")).toBe(2)
    local R = rows("R")
    expect(#R).toBe(1)
    expect(has(R[1], " R 1 x20 9.5s")).toBeTrue()
  end)

  it("a changed number in a reason is a repeat, and the newest reasons replace the stored ones", function()
    local w = fresh()
    round(12)
    round(7)
    expect(w.records).toBe(1)
    expect(W._records(nil, 1)[1].sw[2]).toBe("on its 30 s cooldown: 7 s left")
  end)

  it("a changed name or a changed send is a new record; a flip A B A is three", function()
    local w = fresh()
    round(nil, "hellfumes")
    round(nil, "quake")
    round(nil, "hellfumes")
    expect(w.records).toBe(3)
  end)

  it("a repeat prints nothing and writes nothing", function()
    fresh()
    local lines = 0
    ataxiagui = { Chat = { Whycenter = { cecho = function() end, echo = function() lines = lines + 1 end } } }
    round(); round(); round()
    expect(lines).toBe(1)
  end)
end)

describe("decision log: bounds", function()
  it("the ring keeps the last 200 records", function()
    local w = fresh()
    ataxia.settings.why = { file = false }
    for i = 1, 250 do ataxia_decision("basher", "pick" .. i, "r") end
    local list = W._records()
    expect(#list).toBe(200)
    expect(list[1].id).toBe(250)
    expect(list[200].id).toBe(51)
    local n = 0
    for _ in pairs(w.ring) do n = n + 1 end
    expect(n).toBe(200)
  end)

  it("the file buffer keeps at most MAX_BUF rows and notes the rest", function()
    local w = fresh()
    for i = 1, W.MAX_BUF + 10 do ataxia_decision("basher", "p" .. i, "r") end
    expect(#w.buf).toBe(W.MAX_BUF)
    fire(W.FLUSH)
    expect(has(fileText(), "rows dropped: more than " .. W.MAX_BUF)).toBeTrue()
  end)
end)

describe("decision log: the file", function()
  it("one file per session under decisions/, the header, D rows in the fight log's shape", function()
    local w = fresh()
    round()
    pass()
    fire(W.FLUSH)
    expect(has(w.path, "/home/levi/decisions/")).toBeTrue()
    expect(has(w.path, "_Magi.log")).toBeTrue()
    local text = files[w.path]
    expect(has(text, "# LEVI decision log | version test | started ")).toBeTrue()
    expect(has(text, "| class Magi")).toBeTrue()
    local d = rows("D")[1]
    expect(d:match("^%d%d:%d%d:%d%d%.%d%d%d D 1 basher | pick hellfumes: the Evocation of Fire proc is ready, 2 denizens here | skip erode: no denizen shield up; masteroffour: on its 30 s cooldown: 12 s left | sent queue addclearfull freestand stand;cast hellfumes | facts hp=62") ~= nil).toBeTrue()
  end)

  it("a non-ASCII byte becomes ?, | becomes /, a line break a space, ; in a skip reason ,", function()
    fresh()
    W.open("basher")
    W.skip("a", "x;y")
    W.pick("p", "caf\195\169 | here\nnext")
    W.close()
    fire(W.FLUSH)
    local d = rows("D")[1]
    expect(has(d, "pick p: caf?? / here next")).toBeTrue()
    expect(has(d, "skip a: x,y")).toBeTrue()
  end)

  it("the rows are buffered: nothing is written before the flush clock, one timer at a time", function()
    fresh()
    round(); round(nil, "quake")
    expect(next(files)).toBeNil()
    local armed = 0
    for _, t in ipairs(timers) do if t.live and t.d == W.FLUSH then armed = armed + 1 end end
    expect(armed).toBe(1)
    fire(W.FLUSH)
    expect(#rows("D")).toBe(2)
    -- The buffer is empty: no flush timer is armed again.
    armed = 0
    for _, t in ipairs(timers) do if t.live and t.d == W.FLUSH then armed = armed + 1 end end
    expect(armed).toBe(0)
  end)

  it("across midnight the old day's rows go to the OLD file; the new file starts with its header", function()
    local w = fresh()
    local midnight = os.time({ year = 2026, month = 12, day = 4, hour = 0, min = 0, sec = 0 })
    clock = midnight - 0.3
    ataxia_decision("swarm", "hold", "last row of the day")
    local old = w.path
    clock = midnight + 0.3
    ataxia_decision("kite", "hold", "first row of the day")
    local new = w.path
    fire(W.FLUSH)
    expect(old ~= new).toBeTrue()
    expect(has(new, "2026-12-04_000000_Magi.log")).toBeTrue()
    expect(has(files[old], "last row of the day")).toBeTrue()
    expect(has(files[new], "last row of the day")).toBeFalse()
    expect(files[new]:sub(1, 22)).toBe("# LEVI decision log | ")
    expect(has(files[new], "first row of the day")).toBeTrue()
  end)

  it("the file cap opens a part 2; the day cap writes the # row, stops the file, echoes once", function()
    local w = fresh()
    W.FILE_CAP = 400
    for i = 1, 3 do ataxia_decision("basher", "p" .. i, "r"); fire(W.FLUSH) end
    expect(w.part > 1).toBeTrue()
    expect(has(w.path, "_part" .. w.part .. ".log")).toBeTrue()
    expect(has(fileText(), "| part 2")).toBeTrue()
    W.DAY_CAP = w.dayBytes + 10
    ataxia_decision("basher", "big", "r")
    fire(W.FLUSH)
    expect(has(fileText(), "# the day cap")).toBeTrue()
    expect(w.fileStop).toBeTrue()
    local size = #fileText()
    ataxia_decision("basher", "after", "r")
    fire(W.FLUSH)
    expect(#fileText()).toBe(size)
    expect(echoed("file cap is reached")).toBeTrue()
    expect(w.records).toBe(5) -- the record and `why` keep running
  end)

  it("why file off: no rows; the tab and the records go on", function()
    local w = fresh()
    W.command("file off")
    round()
    fire(W.FLUSH)
    expect(next(files)).toBeNil()
    expect(w.records).toBe(1)
    expect(ataxia.settings.why.file).toBeFalse()
  end)

  it("a reload keeps the file and writes # reloaded", function()
    local w = fresh()
    round()
    fire(W.FLUSH)
    local path = w.path
    dofile(LOG)
    W = ataxiaWhy
    expect(ataxiaTemp.why.path).toBe(path)
    fire(W.FLUSH)
    expect(has(files[path], "# reloaded, version test")).toBeTrue()
  end)
end)

describe("decision log: the live view", function()
  it("a new record writes one line to the Why tab only (never All)", function()
    fresh()
    local tab, all = {}, {}
    ataxiagui = { Chat = {
      Whycenter = { cecho = function(_, t) tab[#tab + 1] = t end, echo = function(_, t) tab[#tab + 1] = t end },
      Allcenter = { cecho = function(_, t) all[#all + 1] = t end, echo = function(_, t) all[#all + 1] = t end },
    } }
    round()
    expect(#all).toBe(0)
    expect(has(tab[1], " basher ")).toBeTrue()
    expect(tab[2]).toBe("hellfumes <- the Evocation of Fire proc is ready, 2 denizens here | skip: erode (no denizen shield up); masteroffour (on its 30 s cooldown: 12 s left)\n")
  end)

  it("no GUI, no tab: no line and no error", function()
    local w = fresh()
    ataxiagui = nil
    round()
    ataxiagui = { Chat = {} }
    round(nil, "quake")
    expect(w.records).toBe(2)
    expect(w.dead).toBeFalse()
  end)

  it("both GUI builders list the Why tab, and the All feed names its channels (nothing mirrors Why)", function()
    for _, f in ipairs({ "gui_stuff/002_Map_and_Chat.lua", "gui_stuff/005_Small_Map___Small_Chat.lua" }) do
      local fh = realIo.open(SCR .. f, "rb")
      local src = fh:read("*a")
      fh:close()
      expect(src:find('"Tells", "Why"}', 1, true) ~= nil).toBeTrue()
      -- the console the loop builds is the one 034 writes to
      expect(src:find('ataxiagui.Chat[sec.."center"] = Geyser.MiniConsole', 1, true) ~= nil).toBeTrue()
    end
    expect(W.TAB).toBe("Why")
    local fh = realIo.open(SCR .. "gui_stuff/003_Chat_Capture_Things.lua", "rb")
    local capture = fh:read("*a")
    fh:close()
    -- All is fed in the channel capture only, for a named channel: no loop over the tab list
    expect(capture:find("pairs(ataxiagui.Chat.tabs)", 1, true) == nil).toBeTrue()
  end)

  it("why main on: the line goes to the main window on tempTimer(0), not at once", function()
    fresh()
    W.command("main on")
    echoes, bodies = {}, {}
    ataxia_decision("kite", "hold", "not kiting: Prey <tags>")
    expect(#echoes).toBe(0)
    pass()
    expect(bodies[1]).toBe("HOLD <- not kiting: Prey <tags>")
    expect(echoed("[why] ")).toBeTrue()
  end)
end)

describe("decision log: the fault rule", function()
  it("a fault turns the log off once with one echo; later calls do nothing and never throw", function()
    local w = fresh()
    W.open("basher")
    w.frames = nil -- break the log's own state
    local okCall = pcall(function() W.skip("a", "b"); W.pick("c", "d"); W.close() end)
    expect(okCall).toBeTrue()
    W.open("basher")
    expect(w.dead).toBeTrue()
    local n = 0
    for _, e in ipairs(echoes) do if has(e, "decision log fault") then n = n + 1 end end
    expect(n).toBe(1)
    W.open("basher"); W.open("basher")
    n = 0
    for _, e in ipairs(echoes) do if has(e, "decision log fault") then n = n + 1 end end
    expect(n).toBe(1)
    W.command("on")
    expect(w.dead).toBeFalse()
  end)

  it("a round with a broken log returns the same value as with no log", function()
    local function myRound()
      if ataxiaWhy then ataxiaWhy.open("basher") end
      if ataxiaWhy then ataxiaWhy.skip("x", "%d", "not a number") end
      if ataxiaWhy then ataxiaWhy.pick({}, nil) end
      if ataxiaWhy then ataxiaWhy.close() end
      return "cast hellfumes", 3
    end
    local w = fresh()
    local a1, a2 = myRound()
    w.stack = nil
    local b1, b2 = myRound()
    local saved = ataxiaWhy
    ataxiaWhy = nil
    local c1, c2 = myRound()
    ataxiaWhy = saved
    expect(a1 .. a2).toBe("cast hellfumes3")
    expect(b1 .. b2).toBe(a1 .. a2)
    expect(c1 .. c2).toBe(a1 .. a2)
  end)
end)

describe("decision log: the why command", function()
  it("why <n>, why <system>, why, why status print; why off/on switch the saved setting", function()
    fresh()
    round()
    ataxia_decision("kite", "start", "health 30%")
    bodies = {}
    W.command("2")
    expect(#bodies).toBe(2)
    expect(has(bodies[1], "basher  hellfumes <- the Evocation")).toBeTrue()
    echoes = {}
    W.command("kite")
    expect(echoed("pick start: health 30%")).toBeTrue()
    echoes = {}
    W.command("")
    expect(echoed("skip erode: no denizen shield up")).toBeTrue()
    expect(echoed("pick start")).toBeTrue()
    echoes = {}
    W.command("status")
    expect(echoed("records 2")).toBeTrue()
    W.command("off")
    expect(ataxia.settings.why.on).toBeFalse()
    round()
    expect(ataxiaTemp.why.records).toBe(2)
    W.command("on")
    expect(ataxia.settings.why.on).toBeTrue()
  end)
end)

describe("decision log: the send wrapper (031)", function()
  local function loadWrapper()
    ataxia_sendWrapped, ataxia_rawSend = nil, nil
    ataxia_proneShieldFilter, ataxia_roundDeliver = nil, nil
    send = function(c, e) raw[#raw + 1] = tostring(c) .. "|" .. tostring(e); return "raw-ret" end
    dofile(TRAITS)
    ataxiaTemp.traitGateSaid = true
  end
  local CMDS = { "queue addclearfull freestand stand;cast hellfumes", "cq all", "ASSESS 101",
    "queue addclear free stand;assess 101;bite 101", "queue addclearfull freestand stand;bite 101" }
  local function runAll()
    raw = {}
    local rets = {}
    for _, c in ipairs(CMDS) do
      W.open("basher")
      rets[#rets + 1] = tostring(send(c, false))
      W.close()
    end
    return table.concat(raw, "\n") .. "\n" .. table.concat(rets, ",")
  end

  it("sent carries the line after the filters, from the wrapper", function()
    fresh()
    loadWrapper()
    W.open("basher")
    send("queue addclearfull freestand stand;cast hellfumes", false)
    W.close()
    expect(W._records(nil, 1)[1].sent).toBe("queue addclearfull freestand stand;cast hellfumes")
  end)

  it("a filter's drop gives dropped with the filter and its reason", function()
    fresh()
    loadWrapper()
    ataxia_proneShieldFilter = function() return "" end
    W.open("basher")
    send("queue addclearfull freestand stand;bite 101", false)
    W.close()
    local r = W._records(nil, 1)[1]
    expect(r.sent).toBeNil()
    expect(has(r.dropped, "prone-shield hold: a stand and a shield wait in the queue")).toBeTrue()
  end)

  it("byte for byte the same sends and returns: log on, log off, log not loaded", function()
    fresh()
    loadWrapper()
    local on = runAll()
    ataxia.settings.why = { on = false }
    local off = runAll()
    local saved = ataxiaWhy
    ataxiaWhy = nil
    ataxiaTemp.why = nil
    local none = runAll()
    ataxiaWhy = saved
    W = saved
    expect(on).toBe(none)
    expect(off).toBe(none)
    expect(has(none, "queue addclearfull freestand stand;cast hellfumes|false")).toBeTrue()
  end)

  it("a broken log never stops a send", function()
    local w = fresh()
    loadWrapper()
    W.open("basher")
    w.frames = nil
    local r = send("cq all", false)
    expect(r).toBe("raw-ret")
    expect(raw[#raw]).toBe("cq all|false")
  end)
end)

end)
if not ok then
  it("decision log suite loads", function() error(err, 0) end)
end

-- Restore the shared Lua state.
io = realIo
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
