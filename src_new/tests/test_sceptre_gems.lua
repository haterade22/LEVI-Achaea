--- test_sceptre_gems.lua -- `levi sceptre`: the gems go into the Sceptre of Environments (v4.7.593)
--
-- User (2026-12-03): "That is a lot of gems to put in one by one, I would like to automate this".
-- The list, the insert line and the 249 gems are OURS: kb/raw/live/sceptre_gems_2026-12-03.txt. The rules are
-- kb/raw/help/19.25.6_environment-sceptre.txt: powers at 1, 3 and 6 gems, and an insert is irreversible.
-- The answer to SCEPTRE UNATTUNE is not captured: the game below MODELS it two ways (the gem keeps its number,
-- or a new gem comes) and one refusal.

local mock = require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end

local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local INFO, INSERTED = TRIG .. "808_Sceptre_Info.lua", TRIG .. "809_Sceptre_Gem_Inserted.lua"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/205_Sceptre_Gems.lua"

local ok, err = pcall(function()

local TL = dofile("src_new/tests/trigger_lib.lua")
local PATS = { [INFO] = TL.patterns(INFO), [INSERTED] = TL.patterns(INSERTED) }

-- The evidence file: the SCEPTRE INFO rows and the gems.
local LIST, GEMS, INSERT_LINE = {}, {}, nil
for l in io.lines("kb/raw/live/sceptre_gems_2026-12-03.txt") do
  l = l:gsub("\r$", "")
  local id, name = l:match("^(%d+)  (a scintillating gem .+)$")
  if id then GEMS[#GEMS + 1] = { id = id, name = name }
  elseif l:find("^You insert ") then INSERT_LINE = l
  elseif l:find("^Environment  ") or (#LIST > 0 and #GEMS == 0 and l ~= "" and not l:find("^%-%-%- ")) then
    LIST[#LIST + 1] = l
  end
end

local sent, pending, out, links, timers, handler, held, sceptre, game

-- One game line through the real triggers.
local function gameLine(l)
  for _, file in ipairs({ INFO, INSERTED }) do
    local m = TL.captures(PATS[file], l)
    if m then line, matches = l, m; dofile(file) end
  end
end

local function world()
  mock.reset()
  sent, pending, out, links, timers = {}, {}, {}, {}, {}
  held, sceptre = {}, {}
  for i, g in ipairs(GEMS) do held[i] = { id = g.id, name = g.name } end
  game = { list = LIST, unattune = "same", answer = true }
  ataxia = { vitals = { hpp = 100 }, denizensHere = {}, mnemosyne = { explore = { on = false } } }
  ataxiaBasher = { enabled = false }
  ataxiaTemp, ataxiaSceptre = {}, nil
  gmcp = { Char = { Items = {} } }
  ataxiaEcho = function(s) out[#out + 1] = s .. "\n" end
  cecho = function(s) out[#out + 1] = s end
  cechoLink = function(s, code) out[#out + 1] = s; links[#links + 1] = { text = s, code = code } end
  send = function(s) sent[#sent + 1] = s; pending[#pending + 1] = s end
  sendGMCP = function(s) pending[#pending + 1] = "gmcp " .. s end
  tempTimer = function(t, f) timers[#timers + 1] = { t = t, f = f } return #timers end
  killTimer = function(id) if timers[id] then timers[id].dead = true end end
  tempRegexTrigger = function(p) game.more = p return 99 end
  killTrigger = function(id) if id == 99 then game.more = nil end end
  registerAnonymousEventHandler = function(_, f) handler = f return 1 end
  dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/046_Sceptre_Gems.lua")
end

local function find(id)
  for i, g in ipairs(held) do if g.id == id then return i, g end end
end

-- The game: answers everything that was sent, until nothing more comes.
local function play(max)
  local n = 0
  while #pending > 0 and n < (max or 10000) do
    n = n + 1
    local c = table.remove(pending, 1)
    if c == "sceptre info" then
      for _, l in ipairs(game.list) do gameLine(l) end
    elseif c == "gmcp Char.Items.Inv" then
      local items = { { id = "1", name = "a gem of cloaking" }, { id = "2", name = "a Gem of Rapid Transmutation" } }
      for _, g in ipairs(held) do items[#items + 1] = { id = g.id, name = g.name } end
      gmcp.Char.Items.List = { location = "inv", items = items }
      handler()
    elseif game.answer then
      local id, env = c:match("^queue add free sceptre insert (%d+) ?(.*)$")
      local i, g = find(id)
      if g then
        table.remove(held, i)
        local e = g.name:match(" of the (.+)$") or env
        e = e:lower()
        sceptre[e] = (sceptre[e] or 0) + 1
        gameLine((INSERT_LINE:gsub("a scintillating gem of the River", g.name)))
      end
      id = c:match("^queue add free sceptre unattune (%d+)$")
      i, g = find(id)
      if g and game.unattune == "same" then g.name = "a scintillating gem"
      elseif g and game.unattune == "new" then
        table.remove(held, i)
        held[#held + 1] = { id = tostring(900000 + #held), name = "a scintillating gem" }
      end
    end
  end
  return n
end

-- Fire the timers that still live (an UNATTUNE looks at the inventory after a while).
local function fire(t)
  local all = timers
  for i = 1, #all do
    if all[i].t == t and not all[i].dead then all[i].dead = true; all[i].f() end
  end
end
local function playOn()
  for _ = 1, 400 do
    play()
    if not ataxiaTemp.sceptreJob then return end
    local live
    for _, x in ipairs(timers) do if x.t == 2 and not x.dead then live = true end end
    if not live then return end
    fire(2)
  end
end

local function alias(verb) matches = { "", verb or "" }; dofile(ALIAS) end
local function screen() return table.concat(out) end
local function said(s) return screen():find(s, 1, true) ~= nil end
local function count(part)
  local n = 0
  for _, s in ipairs(sent) do if s:find(part, 1, true) then n = n + 1 end end
  return n
end

describe("sceptre: the evidence file", function()
  it("has 37 environments and 249 gems", function()
    expect(#LIST).toBe(40)  -- the heading, two rows of dashes, 37 environments
    expect(#GEMS).toBe(249)
  end)
  it("the insert line of the longest environment still matches its first row", function()
    local long = INSERT_LINE:gsub("River", "Constructed underground")
    local rows = TL.wrap(long, 119)
    expect(#rows).toBe(2)
    expect(TL.captures(PATS[INSERTED], rows[1])[2]).toBe("a scintillating gem of the Constructed underground")
  end)
end)

describe("sceptre: how many gems are in", function()
  it("adds the level and the progress", function()
    world()
    expect(ataxiaSceptre_count("1", "0/2")).toBe(1)
    expect(ataxiaSceptre_count("1", "1/2")).toBe(2)
    expect(ataxiaSceptre_count("2", "2/3")).toBe(5)
    expect(ataxiaSceptre_count("3", "n/a")).toBe(6)
    expect(ataxiaSceptre_count("0", "0/1")).toBe(0)
  end)
  it("reads only the sceptre's gems", function()
    world()
    expect(ataxiaSceptre_env("a scintillating gem of the Ocean floor")).toBe("Ocean floor")
    expect(ataxiaSceptre_env("a scintillating gem")).toBe("")
    expect(ataxiaSceptre_env("a gem of cloaking")).toBeNil()
  end)
end)

describe("levi sceptre", function()
  it("shows the plan and inserts nothing", function()
    world()
    alias()
    play()
    expect(count("insert")).toBe(0)
    expect(count("unattune")).toBe(0)
    expect(said("5 of 37 environments")).toBeTrue()
    expect(said("You hold 249 gems")).toBeTrue()
    expect(said("[insert 145 gems]")).toBeTrue()
    expect(said("7 spare gems]")).toBeTrue()
    expect(said("97 gems stay over")).toBeTrue()
    expect(ataxiaTemp.sceptreJob).toBeNil()
    expect(game.more).toBeNil() -- the MORE trigger is gone
  end)

  it("plans nothing when the list does not end, or when no list comes", function()
    world()
    game.list = {}
    for i = 1, 20 do game.list[i] = LIST[i] end
    alias("insert")
    play()
    fire(8)
    expect(said("did not end")).toBeTrue()
    expect(count("insert")).toBe(0)
    world()
    game.list = { "What do you want to do?" }
    alias("insert")
    play()
    fire(8)
    expect(said("SCEPTRE FORM")).toBeTrue()
    expect(count("insert")).toBe(0)
  end)
end)

describe("levi sceptre insert", function()
  it("puts in 145 gems, one at a time, and no environment gets more than it needs", function()
    world()
    alias("insert")
    play()
    expect(count("sceptre insert")).toBe(145)
    expect(count("unattune")).toBe(0)
    expect(#held).toBe(104)
    expect(sceptre["beach"]).toBe(5)        -- 1 is in, 8 held: 5 go in, 3 stay
    expect(sceptre["river"]).toBe(4)        -- level 1, 1/2
    expect(sceptre["path"]).toBe(1)         -- level 2, 2/3
    expect(sceptre["ocean floor"]).toBe(5)
    expect(sceptre["storm"]).toBe(3)        -- only 3 held
    expect(sceptre["forest"]).toBeNil()     -- full
    expect(said("145 gems are in")).toBeTrue()
    expect(count("sceptre info")).toBe(2)   -- the plan, and the new list at the end
  end)

  it("sends the next gem only after the game's line", function()
    world()
    alias("insert")
    play(4)  -- the two lists (a GMCP request has its newline), and the first insert
    local n = count("sceptre insert")
    expect(n >= 1 and n <= 2).toBeTrue()
    game.answer = false
    play()
    expect(count("sceptre insert")).toBe(n)
  end)

  it("asks for a gem twice at most, then stops and says so", function()
    world()
    game.answer = false
    alias("insert")
    play()
    expect(count("sceptre insert")).toBe(1)
    fire(6); play()
    expect(count("sceptre insert")).toBe(2)
    fire(6); play()
    expect(count("sceptre insert")).toBe(2)
    expect(said("stopped after 0 of 145 gems")).toBeTrue()
    expect(ataxiaTemp.sceptreJob).toBeNil()
  end)

  it("does not start, and does not go on, when balance is needed", function()
    world()
    ataxia.mnemosyne.explore.on = true
    alias("insert"); play()
    expect(#sent).toBe(0)
    expect(said("the explorer is on")).toBeTrue()
    ataxia.mnemosyne.explore.pausedAtBoon = true
    ataxiaBasher.enabled, ataxia.denizensHere = true, { [12] = "a guard" }
    alias("insert"); play()
    expect(#sent).toBe(0)
    ataxia.denizensHere = {}
    alias("insert")
    play(6)
    local n = count("sceptre insert")
    expect(n >= 1).toBeTrue()
    ataxia.vitals.hpp = 60
    play()
    expect(count("sceptre insert")).toBe(n)
    expect(said("your health is below 90%")).toBeTrue()
  end)

  it("stops on command", function()
    world()
    alias("insert"); play(6)
    alias("stop")
    local n = count("sceptre insert")
    play()
    expect(count("sceptre insert")).toBe(n)
    expect(said("you stopped it")).toBeTrue()
  end)

  it("ignores a gem of another environment that you put in by hand", function()
    world()
    game.answer = false
    alias("insert"); play()
    expect(ataxiaTemp.sceptreJob.queue[1].env).toBe("Beach")
    gameLine(INSERT_LINE)
    expect(ataxiaTemp.sceptreJob.ok).toBe(0)
  end)
end)

describe("levi sceptre fill", function()
  local function full()
    -- What was in before (the list), and what went in.
    local n = 0
    for _, l in ipairs(LIST) do
      local env, level, p = l:match("^(%a[%a ]-)%s%s+(%d)%s+(%S+)%s*$")
      if env then
        local at = ataxiaSceptre_count(level, p) + (sceptre[env:lower()] or 0)
        if at ~= 6 then error(env .. " has " .. at) end
        n = n + 1
      end
    end
    return n
  end

  for _, how in ipairs({ "same", "new" }) do
    it("brings all 37 environments to six gems (an unattuned gem: " .. how .. " number)", function()
      world()
      game.unattune = how
      alias("fill")
      playOn()
      expect(count("sceptre unattune")).toBe(7)
      expect(count("sceptre insert")).toBe(152)
      expect(count(" storm")).toBe(2)
      expect(count(" tundra")).toBe(1)
      expect(full()).toBe(37)
      expect(#held).toBe(97)
    end)
  end

  it("never inserts a gem that is still attuned", function()
    world()
    game.unattune = "refused"
    alias("fill")
    playOn()
    expect(count("sceptre insert")).toBe(145)
    expect(count("sceptre unattune")).toBe(2) -- the same gem, twice
    expect(said("is still attuned to")).toBeTrue()
    expect(#held).toBe(104)
  end)

  it("uses a spare gem only where it reaches the next power, and never in an empty environment", function()
    world()
    local info = { a = { name = "A", count = 3 }, b = { name = "B", count = 1 }, c = { name = "C", count = 6 } }
    local function gems(n, env, from)
      local t = {}
      for i = 1, n do t[i] = { id = from + i, name = "a scintillating gem of the " .. env } end
      return t
    end
    local p = ataxiaSceptre_plan(info, gems(2, "C", 100))
    expect(#p.insert).toBe(0)
    expect(#p.fill).toBe(2)             -- A needs 3 for six: no. B needs 2 for three: yes.
    expect(p.fill[1].env).toBe("B")
    p = ataxiaSceptre_plan(info, gems(1, "C", 100))
    expect(#p.fill).toBe(0)
    expect(p.left).toBe(1)
    -- D has no row and no gem of its own: nothing can open it. With a gem of its own it starts at 1.
    p = ataxiaSceptre_plan({ c = info.c }, gems(1, "D", 1))
    expect(p.insert[1].env).toBe("D")
  end)
end)

end)

mock.reset()
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
