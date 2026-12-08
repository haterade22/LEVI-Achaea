--- test_alchemist_group.lua -- the Alchemist group round on `sr` (class_things/006, 2026-12-08)
--
-- The maintainer plays Alchemist and had no PvP offence. `sr` now runs alchemistGroup.dispatch(): a damage
-- round on the called target. One press queues, in one `free` queue: [EVALUATE] [humour action] [EDUCE COPPER
-- when shielded] [TRUEWRACK the two afflictions the target lacks]; AURIFY alone at health and mana <= 60%, once per
-- reading. combatQueue() runs before the decision (Deliverance holds the round) and its raw commands go as their own
-- send. The humour counts are the game's lines (454 temper, 447 inundate, 448 and 450 refusals, 449 evaluate),
-- the target's only, plus the run line of our INUNDATE as a pending drain.
-- The REAL script, alias, trigger patterns and trigger bodies run here. Every global this file changes is restored
-- at the end, also when the file fails early (all of it runs inside one pcall).

require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains

local fileOk, fileErr = pcall(function()

local now = 1000
getEpoch = function() return now end
local sent, echoed = {}, {}
send = function(cmd) sent[#sent + 1] = cmd end
tempTimer = function() return 1 end
killTimer = function() end
selectString, fg, resetFormat, deleteLine = function() end, function() end, function() end, function() end
function ataxiaEcho(t) echoed[#echoed + 1] = t end
leviEcho = function(_, t) echoed[#echoed + 1] = t end
table.contains = table.contains or function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end

local TAFFS = {}
haveAff = function(a) return TAFFS[a] == true end
tarAffed = function(...) for _, a in ipairs({ ... }) do TAFFS[a] = true end end
checkTargetLocks = function() end
reboundHold = nil

dofile("src_new/scripts/levi_ataxia/levi/ataxia/class_things/006_Alchemist_Group.lua")

local A = "src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua"
local T = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end
local function body(p) return assert((loadstring or load)(read(p):match("%]%]%-%-\r?\n(.*)$"), "=" .. p)) end

-- A game line through the REAL trigger: its pattern must take the line, then its body runs.
local function fire(file, text)
  local m = TL.captures(TL.patterns(T .. file), text)
  assert(m, file .. " does not take: " .. text)
  line, matches = text, m
  body(T .. file)()
end

local Q1, QN = "queue addclearfull free ", "queue add free "

local function reset()
  sent, echoed = {}, {}
  now = now + 100
  target = "Bob"
  TAFFS = {}
  tAffs = {}
  ataxiaTemp = {}
  tdeliverance = nil
  ataxia = { settings = { separator = ";" }, playersHere = { "Bob", "Ada" }, vitals = {}, afflictions = {} }
  gmcp = { Char = { Vitals = { bal = "1", eq = "1" }, Status = { class = "Alchemist" } } }
  combatQueue = function() return "" end
  ataxiaWhy = nil
end

local function sr() sent = {}; body(A)() end
local function temper(h, n, who) for _ = 1, n do fire("454_Temper.lua", "You redirect " .. (who or "Bob") .. "'s internal fluids, tempering his " .. h .. " humour.") end end
local function evaluate(hp, mp, who)
  fire("449_Evaluate_Readings.lua", "Looking over " .. (who or "Bob") .. ", you see that:")
  fire("449_Evaluate_Readings.lua", "His health is at " .. hp .. " out of 100.")
  fire("449_Evaluate_Readings.lua", "His mana is at " .. mp .. " out of 100.")
end
-- The queue's run line through the REAL queue_Scan (misc_scripts/001).
local function ran(cmd)
  if not queue_Scan then dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/001_Queue_Scanning.lua") end
  deleteFull, enableTrigger = function() end, function() end
  ataxia_isClass = function() return false end
  ataxiaBasher = { enabled = false }
  queue_Scan(cmd)
end
-- INVENTED: our INUNDATE line has never been captured. This text only fits trigger 447's pattern.
local function inundateLine(h) fire("447_Inundate.lua", "You inundate Bob's " .. h .. " humour, and he screams.") end
-- The real combatQueue (ataxia/003), for the cases that need its sends.
local function realCombatQueue()
  combatQueue = nil
  dofile("src_new/scripts/levi_ataxia/levi/ataxia/ataxia/003_Queueing_Related.lua")
end

describe("alchemist group: the key", function()
  it("sr on an Alchemist sends the round: evaluate, temper sanguine, truewrack asthma sensitivity", function()
    reset()
    sr()
    expect(sent[1]).toBe(Q1 .. "evaluate Bob")
    expect(sent[2]).toBe(QN .. "temper Bob sanguine")
    expect(sent[3]).toBe(QN .. "truewrack Bob asthma sensitivity")
    expect(#sent).toBe(3)
  end)

  it("combatQueue's raw commands go first as their own send; every queue line starts with `queue`", function()
    reset()
    combatQueue = function() return "g body;g gold;stand;" end
    sr()
    expect(sent[1]).toBe("g body;g gold;stand")
    expect(sent[2]).toBe(Q1 .. "evaluate Bob")
    expect(sent[3]).toBe(QN .. "temper Bob sanguine")
  end)

  it("sr on another class never calls the Alchemist dispatch", function()
    reset()
    gmcp.Char.Status.class = "Magi"
    local ran2, called = false, false
    magi = { offense = { setMode = function() end, dispatch = function() ran2 = true end } }
    local real = alchemistGroup.dispatch
    alchemistGroup.dispatch = function() called = true end
    local ok, e = pcall(sr)
    alchemistGroup.dispatch, magi = real, nil
    if not ok then error(e) end
    expect(ran2).toBeTrue()
    expect(called).toBeFalse()
  end)

  it("holds with a reason: no target, off balance, target not here", function()
    reset()
    target = nil; sr(); expect(#sent).toBe(0)
    reset()
    gmcp.Char.Vitals.eq = "0"; sr(); expect(#sent).toBe(0)
    reset()
    target = "Cid"; sr(); expect(#sent).toBe(0)
  end)
end)

describe("alchemist group: Deliverance (combatQueue before the decision)", function()
  it("combatQueue's `nt` picks a new target: cq all goes, no round at the old target", function()
    reset()
    realCombatQueue()
    tdeliverance = true
    expandAlias = function(a) if a == "nt" then target = "Ada"; tdeliverance = false end end
    local ok, e = pcall(sr)
    expandAlias = nil
    if not ok then error(e) end
    expect(sent).toContain("cq all")
    for _, s in ipairs(sent) do expect(s:find("^queue")).toBeNil() end
  end)

  it("no new target found: Deliverance still set, no round", function()
    reset()
    realCombatQueue()
    tdeliverance = true
    expandAlias = function() end
    local ok, e = pcall(sr)
    expandAlias = nil
    if not ok then error(e) end
    expect(sent).toContain("cq all")
    for _, s in ipairs(sent) do expect(s:find("^queue")).toBeNil() end
  end)
end)

describe("alchemist group: the order of the humours", function()
  it("sanguine to 2 (paralysis), then choleric to 3, then INUNDATE choleric", function()
    reset()
    temper("sanguine", 1)
    sr(); expect(sent[2]).toBe(QN .. "temper Bob sanguine")
    temper("sanguine", 1)
    sr(); expect(sent[1]).toBe(Q1 .. "temper Bob choleric")  -- the evaluate went 0 s ago
    temper("choleric", 2)
    sr(); expect(sent[1]).toBe(Q1 .. "temper Bob choleric")
    temper("choleric", 1)
    sr(); expect(sent[1]).toBe(Q1 .. "inundate Bob choleric")
  end)

  it("TRUEWRACK paralysis only at 2 sanguine tempers (the game's lines), then the next one the target lacks", function()
    reset()
    temper("sanguine", 1)
    sr(); expect(sent[3]).toBe(QN .. "truewrack Bob asthma sensitivity")
    temper("sanguine", 1)
    sr(); expect(sent[2]).toBe(QN .. "truewrack Bob paralysis asthma")
    TAFFS.paralysis = true
    sr(); expect(sent[2]).toBe(QN .. "truewrack Bob asthma sensitivity")
    TAFFS.asthma, TAFFS.sensitivity, TAFFS.slickness, TAFFS.anorexia = true, true, true, true
    sr(); expect(sent[2]).toBe(QN .. "wrack Bob clumsiness")
  end)

  it("a temper of another person is not counted and leaves our target's counts alone", function()
    reset()
    temper("sanguine", 2)
    temper("sanguine", 1, "Ada")
    expect(alchemistGroup.tempers("sanguine")).toBe(2)
    expect(tAffs.sanguine).toBe(2)
  end)

  it("a new target: its first temper starts the counts again", function()
    reset()
    temper("sanguine", 2)
    target = "Ada"
    expect(alchemistGroup.tempers("sanguine")).toBe(0)   -- the counts are Bob's
    temper("sanguine", 1, "Ada")
    expect(alchemistGroup.tempers("sanguine")).toBe(1)
  end)

  it("the sanguine refusal (448) takes paralysis back out", function()
    reset()
    temper("sanguine", 2)
    fire("448_Sanguine_faked.lua", "Bob has not had their sanguine fluid levels sufficiently elevated to permit for wracking of that affliction.")
    sr(); expect(sent[3]).toBe(QN .. "truewrack Bob asthma sensitivity")
  end)

  it("EVALUATE 'all at normal levels' of the target sets every humour to 0; of another person, nothing", function()
    reset()
    temper("sanguine", 2); temper("choleric", 2)
    fire("449_Evaluate_Readings.lua", "Looking over Ada, you see that:")
    fire("449_Evaluate_Readings.lua", "His humours are all at normal levels.")
    expect(alchemistGroup.tempers("sanguine")).toBe(2)
    fire("449_Evaluate_Readings.lua", "Looking over Bob, you see that:")
    fire("449_Evaluate_Readings.lua", "His humours are all at normal levels.")
    expect(alchemistGroup.tempers("sanguine")).toBe(0)
    expect(alchemistGroup.tempers("choleric")).toBe(0)
  end)
end)

describe("alchemist group: the INUNDATE run line and its game line", function()
  it("the run line makes the humour read 0 at once, but 447 still finds the count (phlegmatic afflictions)", function()
    reset()
    temper("phlegmatic", 4)
    ran("inundate bob phlegmatic")
    expect(alchemistGroup.tempers("phlegmatic")).toBe(0)
    expect(tAffs.phlegmatic).toBe(4)
    inundateLine("phlegmatic")
    expect(TAFFS.lethargy).toBeTrue()
    expect(TAFFS.anorexia).toBeTrue()
    expect(tAffs.phlegmatic).toBeNil()
    expect(alchemistGroup.ledger().inundate.confirmed).toBeTrue()
  end)

  it("no 447 line within 1 s: the count is drained, and the decision log calls it a GUESS", function()
    reset()
    temper("sanguine", 2); temper("choleric", 3)
    ran("inundate bob choleric")
    now = now + 2
    expect(alchemistGroup.tempers("choleric")).toBe(0)
    expect(tAffs.choleric).toBeNil()
    local skips = {}
    ataxiaWhy = { on = function() return true end, live = function() return true end, open = function() end,
      state = function() return { stack = { "pvp" }, frames = { pvp = {} } } end,
      skip = function(name, why, ...) skips[name] = string.format(why, ...) end,
      pick = function() end, hold = function() end }
    local ok, e = pcall(sr)
    ataxiaWhy = nil
    if not ok then error(e) end
    expect(skips["inundate line"]:find("GUESS", 1, true) ~= nil).toBeTrue()
    expect(sent[2]).toBe(QN .. "temper Bob choleric")
  end)

  it("the humour balance refusal (450) keeps the count", function()
    reset()
    temper("sanguine", 2); temper("choleric", 3)
    ran("inundate bob choleric")
    fire("450_Humour_Balance_Refused.lua", "You are unable to manipulate another's humours at this time.")
    now = now + 2
    expect(alchemistGroup.tempers("choleric")).toBe(3)
  end)

  it("an INUNDATE of another person changes nothing", function()
    reset()
    temper("choleric", 3)
    ran("inundate ada choleric")
    expect(alchemistGroup.tempers("choleric")).toBe(3)
    now = now + 2
    expect(alchemistGroup.tempers("choleric")).toBe(3)
    -- and it does not replace our target's pending inundate
    ran("inundate bob choleric")
    ran("inundate ada choleric")
    expect(alchemistGroup.tempers("choleric")).toBe(0)
  end)
end)

describe("alchemist group: shield, evaluate and aurify", function()
  it("a shielded target: the humour action, EDUCE COPPER, then the truewrack (no evaluate)", function()
    reset()
    TAFFS.shield = true
    sr()
    expect(sent[1]).toBe(Q1 .. "temper Bob sanguine")
    expect(sent[2]).toBe(QN .. "educe copper Bob")
    expect(sent[3]).toBe(QN .. "truewrack Bob asthma sensitivity")
  end)

  it("AURIFY alone when our EVALUATE says health and mana both at 60% or under", function()
    reset()
    evaluate(55, 60)
    sr()
    expect(sent[1]).toBe(Q1 .. "aurify Bob")
    expect(#sent).toBe(1)
  end)

  it("one AURIFY per reading: the same reading sends a damage round, a new one AURIFY again", function()
    reset()
    evaluate(55, 60)
    sr(); expect(sent[1]).toBe(Q1 .. "aurify Bob")
    now = now + 1
    sr(); expect(sent[1]).toBe(Q1 .. "temper Bob sanguine")
    now = now + 1
    evaluate(50, 50)
    sr(); expect(sent[1]).toBe(Q1 .. "aurify Bob")
  end)

  it("no AURIFY at mana 61%, nor on a shield, nor on an old reading, nor on another person's reading", function()
    reset(); evaluate(40, 61); sr(); expect(sent[1]:find("aurify")).toBeNil()
    reset(); evaluate(40, 40); TAFFS.shield = true; sr(); expect(sent[2]).toBe(QN .. "educe copper Bob")
    reset(); evaluate(40, 40); now = now + 9; sr(); expect(sent[1]:find("aurify")).toBeNil()
    reset(); evaluate(40, 40, "Ada"); sr(); expect(sent[1]:find("aurify")).toBeNil()
  end)

  it("the health of a party call or our ASSESS counts, the mana only from EVALUATE", function()
    reset()
    evaluate(90, 50)
    ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = 58, "Bob", now + 1
    now = now + 1
    sr()
    expect(sent[1]).toBe(Q1 .. "aurify Bob")
  end)

  it("a fresh reading sends no EVALUATE", function()
    reset()
    evaluate(90, 90)
    now = now + 1
    sr()
    expect(sent[1]).toBe(Q1 .. "temper Bob sanguine")
  end)

  it("EVALUATE goes again only after evalEvery seconds", function()
    reset()
    sr(); expect(sent[1]).toBe(Q1 .. "evaluate Bob")
    now = now + 3; sr(); expect(sent[1]:find("evaluate")).toBeNil()
    now = now + 4; sr(); expect(sent[1]).toBe(Q1 .. "evaluate Bob")
  end)
end)

describe("alchemist group: combatQueue's fly chase", function()
  local function chase(class)
    reset()
    realCombatQueue()
    tChaseTimer, targetIshere, dir_left = 1, false, "fly"
    ataxia_isClass = function(c) return c == class end
    ataxia.parrying = {}
    local ok, q = pcall(combatQueue)
    tChaseTimer, targetIshere, dir_left, ataxia_isClass = nil, nil, nil, nil
    if not ok then error(q) end
    return q
  end

  it("the Alchemist's educe lead ends with the separator", function()
    local q = chase("Alchemist")
    expect(q:sub(-#("educe lead Bob;"))).toBe("educe lead Bob;")
  end)

  it("the Psion's weave launch ends with the separator", function()
    local q = chase("Psion")
    expect(q:sub(-#("weave launch Bob;"))).toBe("weave launch Bob;")
  end)
end)

describe("alchemist group: the triggers run", function()
  local DISSOLVED = { ["For Levi"] = true, ["LEVI"] = true, ["Levitax"] = true, ["Levi_062424"] = true,
    ["Levi Ataxia"] = true, ["leviticus"] = true }
  local function folders()
    local live, stack = {}, {}
    for raw in read("src_new/triggers/_groups.yaml"):gmatch("[^\n]+") do
      local l = raw:gsub("\r$", "")
      local ind, name = l:match("^(%s*)%- name: (.-)%s*$")
      if name then
        name = name:gsub("^'(.*)'$", "%1"):gsub('^"(.*)"$', "%1")
        while #stack > 0 and stack[#stack].ind >= #ind do table.remove(stack) end
        local up = stack[#stack]
        local node = { ind = #ind, path = (up and up.path .. "/" or "") .. name, on = true, up = up }
        stack[#stack + 1] = node
        live[node.path] = node
      else
        local ind2, val = l:match("^(%s*)isActive: (.-)%s*$")
        if val then
          while #stack > 0 and stack[#stack].ind >= #ind2 do table.remove(stack) end
          if stack[#stack] then stack[#stack].on = (val == "yes" or val == "'yes'" or val == "true") end
        end
      end
    end
    return function(path)
      local n = live[path]
      if not n then return nil end
      while n do if not n.on then return false end n = n.up end
      return true
    end
  end
  local function fileFolder(p)
    local head = read(p):match("^%-%-%[%[mudlet(.-)%]%]%-%-")
    local parts = {}
    for name in head:match("hierarchy:\r?\n(.-)\r?\n%a"):gmatch("%- ([^\r\n]+)") do
      if not DISSOLVED[name] then parts[#parts + 1] = name end
    end
    return table.concat(parts, "/"), head:match("\n%s*isActive: '(%a+)'")
  end

  it("447, 448, 449, 450 and 454 sit in a folder whose every ancestor is on, and are on themselves", function()
    local isLive = folders()
    for _, f in ipairs({ "447_Inundate.lua", "448_Sanguine_faked.lua", "449_Evaluate_Readings.lua",
      "450_Humour_Balance_Refused.lua", "454_Temper.lua" }) do
      local folder, active = fileFolder(T .. f)
      if isLive(folder) ~= true or active ~= "yes" then
        error(f .. ": folder " .. folder .. " live=" .. tostring(isLive(folder)) .. ", isActive " .. tostring(active))
      end
    end
  end)

  it("449 takes the health and mana lines with the percent another player's client adds", function()
    reset()
    fire("449_Evaluate_Readings.lua", "Looking over Bob, you see that:")
    fire("449_Evaluate_Readings.lua", "His health is at 5582 out of 5582.100%")
    fire("449_Evaluate_Readings.lua", "His mana is at 2039 out of 5135.39.7%")
    local e = alchemistGroup.ledger().eval
    expect(e.health).toBe(100)
    expect(e.mana).toBe(39)
  end)

  it("a His/Her line with no header in the last 3 s counts for nobody", function()
    reset()
    fire("449_Evaluate_Readings.lua", "Looking over Bob, you see that:")
    now = now + 4
    fire("449_Evaluate_Readings.lua", "His mana is at 10 out of 100.")
    expect(alchemistGroup.ledger().eval).toBeNil()
  end)
end)

describe("alchemist group: the decision log", function()
  local function logged(setup)
    local log = { skip = {}, hold = nil, pick = nil }
    ataxiaWhy = { on = function() return true end, live = function() return true end, open = function() end,
      state = function() return { stack = { "pvp" }, frames = { pvp = {} } } end,
      skip = function(name, why, ...) log.skip[name] = string.format(why, ...) end,
      pick = function(name, why, ...) log.pick = name .. " | " .. string.format(why, ...) end,
      hold = function(why, ...) log.hold = string.format(why, ...) end }
    local ok, err = pcall(function() if setup then setup() end; sr() end)
    ataxiaWhy = nil
    if not ok then error(err) end
    return log
  end
  local function has(s, part) return s ~= nil and s:find(part, 1, true) ~= nil end

  it("a round names its pick, why paralysis and aurify wait, and the sends", function()
    reset()
    local log = logged()
    expect(has(log.pick, "temper sanguine (0 of 2 for paralysis), asthma + sensitivity")).toBeTrue()
    expect(has(log.pick, "sends evaluate Bob / temper Bob sanguine / truewrack Bob asthma sensitivity")).toBeTrue()
    expect(has(log.skip.paralysis, "needs 2 sanguine tempers (0)")).toBeTrue()
    expect(has(log.skip.aurify, "aurify needs health and mana of Bob")).toBeTrue()
  end)

  it("an AURIFY already sent on this reading says so", function()
    reset()
    evaluate(50, 50)
    sr()
    now = now + 1
    expect(has(logged().skip.aurify, "aurify went on this reading")).toBeTrue()
  end)

  it("each hold gives its reason", function()
    reset(); gmcp.Char.Vitals.bal = "0"
    expect(has(logged().hold, "balance 0, equilibrium 1")).toBeTrue()
    reset(); target = "Cid"
    expect(has(logged().hold, "Cid is not in ataxia.playersHere")).toBeTrue()
    reset(); combatQueue = function() target = "Ada"; return "" end
    expect(has(logged().hold, "Deliverance on Bob")).toBeTrue()
  end)
end)

describe("alchemist group: the review fixes (2026-12-08, second pass)", function()
  local function logFrame()
    local log = { skip = {}, pick = nil, hold = nil }
    local frame = {}
    ataxiaWhy = { on = function() return true end, live = function() return true end, open = function() end,
      state = function() return { stack = { "pvp" }, frames = { pvp = frame } } end,
      skip = function(name, why, ...) log.skip[name] = string.format(why, ...) end,
      pick = function(name, why, ...) frame.pick, frame.pickWhy = name, string.format(why, ...); log.pick = name end,
      hold = function(why, ...) log.hold = string.format(why, ...) end }
    return log, frame
  end

  it("1. a prone-shield hold sends nothing and stamps nothing (no `queue add free` lines past the dropped first)", function()
    reset()
    evaluate(50, 50)
    ataxia_proneShieldHolding = function() return true end
    local ok, e = pcall(sr)
    ataxia_proneShieldHolding = nil
    if not ok then error(e) end
    expect(#sent).toBe(0)
    expect(alchemistGroup.ledger().evalSentAt).toBeNil()
    expect(alchemistGroup.ledger().aurifyOn).toBeNil()
  end)

  it("2. the refusal of a TEMPER sent after an INUNDATE does not mark the INUNDATE refused", function()
    reset()
    temper("choleric", 3)
    sr()                                   -- the round: INUNDATE choleric
    ran("inundate bob choleric")
    now = now + 0.2
    alchemistGroup.ledger().lastHumour = { kind = "temper", at = now }  -- the next round sent a TEMPER
    fire("450_Humour_Balance_Refused.lua", "You are unable to manipulate another's humours at this time.")
    expect(alchemistGroup.ledger().inundate.refused).toBeNil()
    -- and the refusal of the INUNDATE itself still counts
    reset()
    temper("choleric", 3)
    sr()
    expect(alchemistGroup.ledger().lastHumour.kind).toBe("inundate")
    ran("inundate bob choleric")
    fire("450_Humour_Balance_Refused.lua", "You are unable to manipulate another's humours at this time.")
    expect(alchemistGroup.ledger().inundate.refused).toBeTrue()
  end)

  it("3. 447 and 448 of another person's line change nothing; our target's still do (any case)", function()
    reset()
    temper("choleric", 3); temper("sanguine", 2)
    fire("447_Inundate.lua", "You inundate Ada's choleric humour, and she screams.")
    expect(tAffs.choleric).toBe(3)
    expect(alchemistGroup.ledger().inundate).toBeNil()
    fire("448_Sanguine_faked.lua", "Ada has not had their sanguine fluid levels sufficiently elevated to permit for wracking of that affliction.")
    expect(tAffs.sanguine).toBe(2)
    fire("448_Sanguine_faked.lua", "BOB has not had their sanguine fluid levels sufficiently elevated to permit for wracking of that affliction.")
    expect(tAffs.sanguine).toBeNil()
    inundateLine("choleric")
    expect(tAffs.choleric).toBeNil()
    expect(alchemistGroup.ledger().inundate.confirmed).toBeTrue()
  end)

  it("4a. a second INUNDATE run line settles the first pending drain before it overwrites it", function()
    reset()
    temper("choleric", 3); temper("sanguine", 2)
    ran("inundate bob choleric")
    now = now + 2
    ran("inundate bob sanguine")
    expect(tAffs.choleric).toBeNil()
  end)

  it("4b. the target's ginger does not take from a humour that a pending INUNDATE drained", function()
    reset()
    dofile("src_new/scripts/levi_ataxia/levi/ataxia/curing/001_Herbs.lua")
    predictBal, erAff = function() end, function() end
    temper("choleric", 3); temper("sanguine", 2)
    ran("inundate bob choleric")
    taTempers()
    expect(tAffs.sanguine).toBe(1)
    expect(alchemistGroup.tempers("choleric")).toBe(0)
    now = now + 2
    expect(alchemistGroup.tempers("choleric")).toBe(0)
    expect(tAffs.choleric).toBeNil()
  end)

  it("5. combatQueue takes parry before the round: the round is the frame's pick, parry a TAKEN skip", function()
    reset()
    local log, frame = logFrame()
    -- a round no key started (a prompt, a timer): the alias has made no pick, so combatQueue's is the first
    local realPick = ataxiaWhy.pick
    ataxiaWhy.pick = function(name, ...) if tostring(name):find("dispatch", 1, true) then return end return realPick(name, ...) end
    combatQueue = function()
      if not frame.pick then ataxiaWhy.pick("parry", "parry left leg") else ataxiaWhy.skip("parry", "TAKEN: x") end
      return ""
    end
    local ok, e = pcall(sr)
    ataxiaWhy = nil
    if not ok then error(e) end
    expect(log.pick == "parry").toBeFalse()
    expect(frame.pick == "parry").toBeFalse()
    expect(frame.pickWhy:find("sends", 1, true) ~= nil).toBeTrue()
    expect(log.skip.parry:find("TAKEN: parry left leg", 1, true) ~= nil).toBeTrue()
    expect(#sent).toBe(3)
  end)
end)

end)

-- Restore every global this file changed or made, also after an early failure.
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do
  if _G[k] ~= v then _G[k] = v end
end
table.contains = tableContains
if not fileOk then error("test_alchemist_group.lua stopped early: " .. tostring(fileErr)) end
