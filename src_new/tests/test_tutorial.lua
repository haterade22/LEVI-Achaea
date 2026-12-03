--- test_tutorial.lua -- the walkthrough `atut` (misc_scripts/037 and the lesson files after it, v4.7.568)
---
--- The user, 2026-12-03: "a walk through tutorial of all of the main features and key aliases" for the people who
--- install the package from GitHub, and "players can opt into the tutorial when they install or on a timer every
--- 20 to 30 days". The real engine and the real lessons run here. Whether each taught command exists is
--- tools/tutorial_pages.py --check, not this file.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local DIR = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/"
local DAY = 86400

local clock = 2000000
getEpoch = function() return clock end
local out, links, sent, saves, typed = {}, {}, {}, 0, nil
cecho = function(s) out[#out + 1] = s end
cechoLink = function(text, code, hint) out[#out + 1] = text; links[#links + 1] = { text = text, code = code, hint = hint } end
ataxiaEcho = function(s) out[#out + 1] = s end
send = function(c) sent[#sent + 1] = c end
expandAlias = function(c) sent[#sent + 1] = c end
clearCmdLine = function() typed = "" end
appendCmdLine = function(s) typed = (typed or "") .. s end
ataxia_saveSettings = function() saves = saves + 1 end
local handlers, nextId = {}, 0
registerAnonymousEventHandler = function(event, fn) nextId = nextId + 1; handlers[nextId] = { event = event, fn = fn }; return nextId end
killAnonymousEventHandler = function(id) handlers[id] = nil end
local timers = {}
tempTimer = function(d, fn) nextId = nextId + 1; timers[nextId] = { d = d, fn = fn }; return nextId end
killTimer = function(id) timers[id] = nil end

ataxia, ataxiaTemp, ataxiaTutorial = { settings = {} }, {}, nil
ataxiaBasher, ataxiaDanger = {}, nil
gmcp = { Char = { Name = { name = "Somebody" }, Status = { class = "Magi" } } }

local LESSONS = { "039_Tutorial_Start", "040_Tutorial_Hunt", "041_Tutorial_Wade", "042_Tutorial_Duel", "043_Tutorial_Group",
                  "044_Tutorial_Tools" }
local function load()
  dofile(DIR .. "037_Tutorial.lua")
  for _, f in ipairs(LESSONS) do dofile(DIR .. f .. ".lua") end
end
load()
local T = ataxiaTutorial

local function reset()
  ataxia.tutorial, ataxia.loaded = nil, true
  ataxiaTemp.tutorialTimer = nil
  ataxiaBasher, ataxiaDanger = {}, nil
  out, links, sent, saves, typed, timers = {}, {}, {}, 0, nil, {}
end
local function said(part) return table.concat(out, "\n"):gsub("<[%w_]+>", ""):find(part, 1, true) ~= nil end
local function clear() out, links = {}, {} end
local function fire()
  local due = timers
  timers = {}
  for _, t in pairs(due) do t.fn() end
end
local function waiting()
  local n, d = 0, nil
  for _, t in pairs(timers) do n, d = n + 1, t.d end
  return n, d
end
local function readAll()
  for i = 1, #T.all() do T.show(i) end
  clear()
end
-- Change the commands of one lesson for the length of `fn`.
local function withNewCommand(lesson, fn)
  lesson.cmds[#lesson.cmds + 1] = { "a new command", "x" }
  local ok, err = pcall(fn)
  lesson.cmds[#lesson.cmds] = nil
  if not ok then error(err, 0) end
end

local ok, err = pcall(function()

describe("the lessons", function()
  it("has the six chapters in reading order, and each lesson has its own id", function()
    local keys, ids = {}, {}
    for _, c in ipairs(T.chapters) do keys[#keys + 1] = c.key end
    expect(table.concat(keys, " ")).toBe("setup hunt wade duel group tools")
    for _, e in ipairs(T.all()) do
      expect(ids[e.lesson.id]).toBeNil()
      ids[e.lesson.id] = true
    end
  end)

  it("a reload does not double the chapters, and leaves one handler for each event", function()
    load()
    T = ataxiaTutorial
    expect(#T.chapters).toBe(6)
    local n = 0
    for _ in pairs(handlers) do n = n + 1 end
    expect(n).toBe(2)
  end)

  it("every page prints, with every [done] row, and sends nothing to the game", function()
    reset()
    for i = 1, #T.all() do expect(T.show(i)).toBeTrue() end
    expect(#sent).toBe(0)
    expect(T.progress().read).toBe(#T.all())
  end)

  it("every link is Lua that runs, and no click sends to the game", function()
    reset()
    for i = 1, #T.all() do T.show(i) end
    T.dispatch("")
    local all = links
    expect(#all > 300).toBeTrue()
    links = {} -- a click prints a page, and that page has links of its own
    for _, l in ipairs(all) do assert(loadstring(l.code))() end
    expect(#sent).toBe(0)
  end)

  it("a [done] row that meets a missing table is [to do], not an error", function()
    reset()
    local l = { id = "x", title = "x", check = { { "broken", function() return ataxia.nothing.here end } } }
    T.addChapter({ key = "x", title = "x", lessons = { l } })
    T.show(#T.all())
    expect(said("[to do] broken")).toBeTrue()
    load()
    T = ataxiaTutorial
  end)
end)

-- A [done] that a profile has before its player did anything says nothing. Three of the first chapter were like that:
-- the fill-in script sets the separator and the gold command, and the login sets the parry mode.
describe("the marks of the setup pages", function()
  local function marks(id)
    local done, todo = {}, {}
    for _, e in ipairs(T.all()) do
      if e.lesson.id == id then
        for _, row in ipairs(e.lesson.check) do
          local ok, yes = pcall(row[2])
          table.insert(ok and yes and done or todo, row[1])
        end
      end
    end
    return done, todo
  end

  it("are [to do] on a profile where nothing was typed, and [done] after the steps", function()
    reset()
    local realSettings, realMmp = ataxia.settings, mmp
    -- What the settings loader, 002_Check_For_Any_Missing_Variables and the login leave there by themselves.
    ataxia.settings = { separator = ";", goldcommand = "get gold;put gold in pack", use = { parry = true }, weapons = {},
                        have = {}, defences = { current = "", defup = {}, keepup = {} } }
    mmp = { pause = function() end, speedWalkCounter = 0 } -- ataxia_mapperStub: there is no mapper
    local fresh = {}
    for _, id in ipairs({ "start.install", "start.items", "start.defences" }) do
      for _, label in ipairs((marks(id))) do fresh[#fresh + 1] = label end
    end
    -- The steps: atinstall, abinstall, the mapper, a weapon, a pack, a profile.
    ataxia.settings.aeoncommandblock = true
    ataxia.settings.weapons.staff = "staff1"
    ataxia.settings.defences = { current = "hunt", defup = { hunt = {} }, keepup = { hunt = {} } }
    ataxiaBasher = { targetList = {}, goldPack = "pack1" }
    mmp.startup = function() end
    local open = {}
    for _, id in ipairs({ "start.install", "start.items", "start.defences" }) do
      for _, label in ipairs(select(2, marks(id))) do open[#open + 1] = label end
    end
    ataxia.settings, mmp = realSettings, realMmp
    expect(table.concat(fresh, " | ")).toBe("")
    expect(table.concat(open, " | ")).toBe("")
  end)
end)

describe("a click writes the command, the player sends it", function()
  it("stops in front of what the player must fill in", function()
    reset()
    T.type("bash danger <denizen>")
    expect(typed).toBe("bash danger ")
    T.type("mnem swarm leap off")
    expect(typed).toBe("mnem swarm leap off")
    T.type("slc warn on|off")
    expect(typed).toBe("slc warn ")
    expect(#sent).toBe(0)
  end)

  it("a key is named, not written", function()
    reset()
    T.type("F3")
    expect(typed).toBeNil()
    expect(said("Press the F3 key")).toBeTrue()
  end)

  it("a placeholder prints in brackets, in a command row and in a sentence: cecho eats <name>", function()
    reset()
    T.addChapter({ key = "x", title = "x", lessons = { { id = "x", title = "x", text = { "Type {t <name>} now." },
      cmds = { { "t <name>", "or {tgh <name>}" } } } } })
    T.show(#T.all())
    local text = table.concat(out, "")
    expect(text:find("<name>", 1, true)).toBeNil()
    expect(said("t [name]")).toBeTrue()
    expect(said("tgh [name]")).toBeTrue()
    load()
    T = ataxiaTutorial
  end)
end)

describe("a lesson is read, or changed", function()
  it("a new command in it makes a read lesson 'changed'; a better sentence does not", function()
    reset()
    local l = T.byKey.hunt.lessons[1]
    expect(T.status(l)).toBe("unread")
    T.dispatch("hunt 1")
    expect(T.status(l)).toBe("read")
    local text = l.text[1]
    l.text[1] = "Another sentence."
    expect(T.status(l)).toBe("read")
    l.text[1] = text
    withNewCommand(T.byKey.hunt.lessons[3], function()
      expect(T.status(T.byKey.hunt.lessons[3])).toBe("unread")
    end)
    T.dispatch("hunt 3")
    withNewCommand(T.byKey.hunt.lessons[3], function()
      expect(T.status(T.byKey.hunt.lessons[3])).toBe("changed")
      expect(T.progress().changed).toBe(1)
    end)
  end)
end)

describe("the offer", function()
  it("comes after the login, once, and then not for 25 days", function()
    reset()
    for _, h in pairs(handlers) do h.fn() end -- the login fires both events
    local n, d = waiting()
    expect(n).toBe(1)
    expect(d).toBe(12)
    fire()
    expect(said("New here?")).toBeTrue()
    expect(ataxia.tutorial.offered).toBe(clock)
    expect(saves).toBe(1)
    clear()
    expect((T.tick())).toBeFalse()
    clock = clock + 25 * DAY - 1
    expect((T.tick())).toBeFalse()
    clock = clock + 1
    expect((T.tick())).toBeTrue()
    expect(#sent).toBe(0)
  end)

  it("with every lesson read it stays silent, until a lesson has a new command", function()
    reset()
    readAll()
    local is, why = T.due()
    expect(is).toBeFalse()
    expect(why).toBe("everything is read")
    withNewCommand(T.byKey.wade.lessons[4], function()
      expect((T.tick())).toBeTrue()
      expect(said("The boon screen")).toBeTrue()
    end)
  end)

  it("never in a hunt, in the tower or under attack: it looks again after 5 minutes", function()
    for _, busy in ipairs({ function() ataxiaBasher.enabled = true end, function() ataxiaBasher.inMnemosyne = true end,
                            function() ataxiaDanger = { attackers = function(s) return s == 60 and { "Villain" } or {} end } end }) do
      reset()
      busy()
      local is, why = T.tick()
      expect(is).toBeFalse()
      expect(why).toBe("busy")
      expect(#out).toBe(0)
      local n, d = waiting()
      expect(n).toBe(1)
      expect(d).toBe(300)
      ataxiaBasher, ataxiaDanger = {}, nil
      fire()
      expect(said("New here?")).toBeTrue()
    end
  end)

  it("waits for the settings: before they are loaded the state is not the saved one", function()
    reset()
    ataxia.loaded = nil
    expect((T.tick())).toBeFalse()
    expect(ataxia.tutorial).toBeNil()
  end)

  it("an install asks again, also when an offer was made before; `atut never` is kept", function()
    reset()
    T.tick()
    clear()
    T.installed()
    local n, d = waiting()
    expect(n).toBe(1)
    expect(d).toBe(30)
    fire()
    expect(said("New here?")).toBeTrue()
    T.dispatch("never")
    clear()
    T.installed()
    fire()
    expect(#out).toBe(0)
  end)

  it("the real install calls it", function()
    reset()
    local called = 0
    local real = T.installed
    T.installed = function() called = called + 1 end
    local src = io.open("src_new/scripts/levi_ataxia/levi/ataxia/003_Install_System.lua"):read("*a")
    local body = src:match("\n(function ataxia_installSystem%(%).-\nend)\r?\n")
    expect(body ~= nil).toBeTrue()
    -- Everything else the install does is another file's: each missing name is a thing that can be called.
    local any
    any = setmetatable({}, { __index = function() return any end, __call = function() return any end,
                             __concat = function() return "" end, __newindex = function() end })
    local env = setmetatable({ ataxiaTutorial = T, ataxia = { settings = {} } },
      { __index = function(_, k) local v = before[k]; if v ~= nil and k ~= "send" then return v end; return any end })
    local f = assert(loadstring(body .. "\nreturn ataxia_installSystem"))
    setfenv(f, env)
    local okI, errI = pcall(f())
    T.installed = real
    if not okI then error(errI, 0) end
    expect(called).toBe(1)
  end)
end)

describe("the words after atut", function()
  it("start opens the first page that is not read, next and back walk, and the ends say so", function()
    reset()
    T.dispatch("start")
    expect(ataxia.tutorial.at).toBe(T.all()[1].lesson.id)
    T.dispatch("back")
    expect(said("This is the first lesson.")).toBeTrue()
    T.dispatch("next")
    expect(ataxia.tutorial.at).toBe(T.all()[2].lesson.id)
    T.dispatch("again")
    expect(ataxia.tutorial.at).toBe(T.all()[2].lesson.id)
    T.dispatch("start")
    expect(ataxia.tutorial.at).toBe(T.all()[3].lesson.id)
    T.show(#T.all())
    T.dispatch("next")
    expect(said("That was the last lesson.")).toBeTrue()
  end)

  it("next from the last page of a chapter goes into the next chapter", function()
    reset()
    T.dispatch("setup " .. #T.byKey.setup.lessons)
    T.dispatch("next")
    expect(ataxia.tutorial.at).toBe(T.byKey.hunt.lessons[1].id)
  end)

  it("a chapter, a page of it, and a page that it does not have", function()
    reset()
    T.dispatch("Wade")
    expect(ataxia.tutorial.at).toBe(T.byKey.wade.lessons[1].id)
    T.dispatch("wade 4")
    expect(ataxia.tutorial.at).toBe(T.byKey.wade.lessons[4].id)
    T.dispatch("wade 99")
    expect(said("has " .. #T.byKey.wade.lessons .. " lessons")).toBeTrue()
    T.dispatch("fishing")
    expect(said("has no fishing")).toBeTrue()
    expect(ataxia.tutorial.at).toBe(T.byKey.wade.lessons[4].id)
  end)

  it("the menu and the sheets print and mark nothing as read", function()
    reset()
    T.dispatch("")
    expect(said("0/" .. #T.all() .. " lessons read")).toBeTrue()
    T.dispatch("sheet")
    T.dispatch("sheet hunt")
    expect(T.progress().read).toBe(0)
    T.dispatch("sheet fishing")
    expect(said("No chapter named fishing")).toBeTrue()
  end)

  it("remind takes 20 to 30 days, off and on; another number changes nothing", function()
    reset()
    expect(T.every()).toBe(25)
    T.dispatch("remind 20")
    expect(T.every()).toBe(20)
    T.dispatch("remind 31")
    expect(T.every()).toBe(20)
    expect(said("from 20 to 30")).toBeTrue()
    T.dispatch("remind 30")
    expect(T.every()).toBe(30)
    T.dispatch("remind off")
    expect((T.due())).toBeFalse()
    T.dispatch("remind on")
    expect((T.due())).toBeTrue()
  end)

  it("later counts the days from now, and takes back a never", function()
    reset()
    T.dispatch("never")
    T.dispatch("later")
    expect(ataxia.tutorial.off).toBeNil()
    expect((T.due(clock + 25 * DAY - 1))).toBeFalse()
    expect((T.due(clock + 25 * DAY))).toBeTrue()
  end)

  it("a saved state that is not a table does not stop it", function()
    reset()
    ataxia.tutorial = "broken"
    expect((T.due())).toBeTrue()
    ataxia.tutorial = { seen = 3, every = "x" }
    expect(T.every()).toBe(25)
    expect((T.due())).toBeTrue()
    ataxia.tutorial = { every = 1 }
    expect(T.every()).toBe(20)
    ataxia.tutorial = { every = 400 }
    expect(T.every()).toBe(30)
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
