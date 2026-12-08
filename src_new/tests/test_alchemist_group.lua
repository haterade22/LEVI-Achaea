--- test_alchemist_group.lua -- the Alchemist group round on `sr` (class_things/006, 2026-12-08)
--
-- The maintainer plays Alchemist and had no PvP offence. `sr` now runs alchemistGroup.dispatch(): a damage
-- round on the called target. One press queues, in one `free` queue: [EVALUATE] [humour action] [EDUCE COPPER
-- when shielded] [TRUEWRACK the two afflictions the target lacks]; AURIFY alone at health and mana <= 60%.
-- The humour counts are the game's lines (454 temper, 447 inundate, 448 refusal, 449 evaluate) plus the run
-- line of our INUNDATE. The REAL script, alias, trigger patterns and trigger bodies run here. Every global this
-- file changes is restored at the end.

require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains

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

local ok, err = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/class_things/006_Alchemist_Group.lua")
if not ok then error("failed to load 006: " .. tostring(err)) end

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

local function reset()
  sent, echoed = {}, {}
  now = now + 100
  target = "Bob"
  TAFFS = {}
  tAffs = {}
  ataxiaTemp = {}
  ataxia = { settings = { separator = ";" }, playersHere = { "Bob", "Ada" }, vitals = {} }
  gmcp = { Char = { Vitals = { bal = "1", eq = "1" }, Status = { class = "Alchemist" } } }
  combatQueue = function() return "stand;" end
  ataxiaWhy = nil
end

local function sr() sent = {}; body(A)() end
local function temper(h, n, who) for _ = 1, n do fire("454_Temper.lua", "You redirect " .. (who or "Bob") .. "'s internal fluids, tempering his " .. h .. " humour.") end end
local function evaluate(hp, mp, who)
  fire("449_Evaluate_Readings.lua", "Looking over " .. (who or "Bob") .. ", you see that:")
  fire("449_Evaluate_Readings.lua", "His health is at " .. hp .. " out of 100.")
  fire("449_Evaluate_Readings.lua", "His mana is at " .. mp .. " out of 100.")
end

describe("alchemist group: the key", function()
  it("sr on an Alchemist sends the round: evaluate, temper sanguine, truewrack asthma sensitivity", function()
    reset()
    sr()
    expect(sent[1]).toBe("stand;queue addclearfull free evaluate Bob")
    expect(sent[2]).toBe("queue add free temper Bob sanguine")
    expect(sent[3]).toBe("queue add free truewrack Bob asthma sensitivity")
    expect(#sent).toBe(3)
  end)

  it("sr on another class does not run the Alchemist round", function()
    reset()
    gmcp.Char.Status.class = "Magi"
    local ran = false
    magi = { offense = { setMode = function() end, dispatch = function() ran = true end } }
    sr()
    expect(ran).toBeTrue()
    expect(#sent).toBe(0)
    magi = nil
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

describe("alchemist group: the order of the humours", function()
  it("sanguine to 2 (paralysis), then choleric to 3, then INUNDATE choleric", function()
    reset()
    temper("sanguine", 1)
    sr(); expect(sent[2]).toBe("queue add free temper Bob sanguine")
    temper("sanguine", 1)
    sr(); expect(sent[1]).toBe("stand;queue addclearfull free temper Bob choleric")  -- evaluate sent 0 s ago
    temper("choleric", 2)
    sr(); expect(sent[1]).toBe("stand;queue addclearfull free temper Bob choleric")
    temper("choleric", 1)
    sr(); expect(sent[1]).toBe("stand;queue addclearfull free inundate Bob choleric")
  end)

  it("TRUEWRACK paralysis only at 2 sanguine tempers (the game's lines), then the next one the target lacks", function()
    reset()
    temper("sanguine", 1)
    sr(); expect(sent[3]).toBe("queue add free truewrack Bob asthma sensitivity")
    temper("sanguine", 1)
    sr(); expect(sent[2]).toBe("queue add free truewrack Bob paralysis asthma")
    TAFFS.paralysis = true
    sr(); expect(sent[2]).toBe("queue add free truewrack Bob asthma sensitivity")
    TAFFS.asthma, TAFFS.sensitivity, TAFFS.slickness, TAFFS.anorexia = true, true, true, true
    sr(); expect(sent[2]).toBe("queue add free wrack Bob clumsiness")
  end)

  it("the counts of another person are 0 for this target: a temper on Ada starts Bob again", function()
    reset()
    temper("sanguine", 2)
    temper("sanguine", 1, "Ada")
    expect(tAffs.sanguine).toBe(1)
    expect(alchemistGroup.tempers("sanguine")).toBe(0)   -- the counts are Ada's, target is Bob
    sr(); expect(sent[2]).toBe("queue add free temper Bob sanguine")
  end)

  it("the sanguine refusal (448) takes paralysis back out", function()
    reset()
    temper("sanguine", 2)
    fire("448_Sanguine_faked.lua", "Bob has not had their sanguine fluid levels sufficiently elevated to permit for wracking of that affliction.")
    sr(); expect(sent[3]).toBe("queue add free truewrack Bob asthma sensitivity")
  end)

  it("our INUNDATE's run line drains the humour; the decision log marks it a GUESS until 447's line", function()
    reset()
    temper("sanguine", 2); temper("choleric", 3)
    queue_Scan = nil
    dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/001_Queue_Scanning.lua")
    deleteFull, enableTrigger, ataxia_isClass = function() end, function() end, function() return false end
    ataxiaBasher = { enabled = false }
    queue_Scan("inundate bob choleric")
    expect(tAffs.choleric).toBeNil()
    expect(alchemistGroup.ledger().inundate.confirmed).toBeFalse()
    fire("447_Inundate.lua", "You inundate Bob's choleric humour, and he screams.")
    expect(alchemistGroup.ledger().inundate.confirmed).toBeTrue()
    sr(); expect(sent[2]).toBe("queue add free temper Bob choleric")   -- after the first EVALUATE
    ataxiaBasher, ataxia_isClass, deleteFull, enableTrigger = nil, nil, nil, nil
  end)

  it("EVALUATE 'all at normal levels' sets every humour of the target to 0", function()
    reset()
    temper("sanguine", 2); temper("choleric", 2)
    fire("449_Evaluate_Readings.lua", "Looking over Bob, you see that:")
    fire("449_Evaluate_Readings.lua", "His humours are all at normal levels.")
    expect(alchemistGroup.tempers("sanguine")).toBe(0)
    expect(alchemistGroup.tempers("choleric")).toBe(0)
  end)
end)

describe("alchemist group: shield and aurify", function()
  it("a shielded target: the humour action, EDUCE COPPER, then the truewrack (no evaluate)", function()
    reset()
    TAFFS.shield = true
    sr()
    expect(sent[1]).toBe("stand;queue addclearfull free temper Bob sanguine")
    expect(sent[2]).toBe("queue add free educe copper Bob")
    expect(sent[3]).toBe("queue add free truewrack Bob asthma sensitivity")
  end)

  it("AURIFY alone when our EVALUATE says health and mana both at 60% or under", function()
    reset()
    evaluate(55, 60)
    sr()
    expect(sent[1]).toBe("stand;queue addclearfull free aurify Bob")
    expect(#sent).toBe(1)
  end)

  it("no AURIFY at mana 61%, nor on a shield, nor on an old reading, nor on another person's reading", function()
    reset(); evaluate(40, 61); sr(); expect(sent[1]:find("aurify")).toBeNil()
    reset(); evaluate(40, 40); TAFFS.shield = true; sr(); expect(sent[2]).toBe("queue add free educe copper Bob")
    reset(); evaluate(40, 40); now = now + 9; sr(); expect(sent[1]:find("aurify")).toBeNil()
    reset(); evaluate(40, 40, "Ada"); sr(); expect(sent[1]:find("aurify")).toBeNil()
  end)

  it("the health of a party call or our ASSESS counts, the mana only from EVALUATE", function()
    reset()
    evaluate(90, 50)
    ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = 58, "Bob", now + 1
    now = now + 1
    sr()
    expect(sent[1]).toBe("stand;queue addclearfull free aurify Bob")
  end)

  it("EVALUATE goes again only after evalEvery seconds", function()
    reset()
    sr(); expect(sent[1]).toBe("stand;queue addclearfull free evaluate Bob")
    now = now + 3; sr(); expect(sent[1]:find("evaluate")).toBeNil()
    now = now + 4; sr(); expect(sent[1]).toBe("stand;queue addclearfull free evaluate Bob")
  end)

  it("combatQueue's fly chase ends with the separator, so the queue line stays its own command", function()
    reset()
    combatQueue = nil
    dofile("src_new/scripts/levi_ataxia/levi/ataxia/ataxia/003_Queueing_Related.lua")
    tChaseTimer, targetIshere, dir_left = 1, false, "fly"
    ataxia_isClass = function(c) return c == "Alchemist" end
    ataxia.parrying = {}
    local q = combatQueue()
    expect(q:sub(-#("educe lead Bob;"))).toBe("educe lead Bob;")
    tChaseTimer, targetIshere, dir_left, ataxia_isClass = nil, nil, nil, nil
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

  it("447, 448, 449 and 454 sit in a folder whose every ancestor is on, and are on themselves", function()
    local isLive = folders()
    for _, f in ipairs({ "447_Inundate.lua", "448_Sanguine_faked.lua", "449_Evaluate_Readings.lua", "454_Temper.lua" }) do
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

  it("an inundate counted from the run line only is a GUESS row", function()
    reset()
    alchemistGroup.onInundateRan("inundate bob choleric")
    expect(has(logged().skip["inundate line"], "GUESS")).toBeTrue()
  end)

  it("each hold gives its reason", function()
    reset(); gmcp.Char.Vitals.bal = "0"
    expect(has(logged().hold, "balance 0, equilibrium 1")).toBeTrue()
    reset(); target = "Cid"
    expect(has(logged().hold, "Cid is not in ataxia.playersHere")).toBeTrue()
  end)
end)

-- Restore every global this file changed or made.
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do
  if _G[k] ~= v then _G[k] = v end
end
table.contains = tableContains
