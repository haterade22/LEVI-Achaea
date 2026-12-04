-- test_ui_bonuses.lua -- the look of the Bonuses window, stage 2 of docs/plans/ui-look-migration.md
-- (manual section 11, row Bonuses). The real 007 colour table, the real 047 style module, and the real
-- 011_Bonuses.lua and 012_Bonuses_Window.lua run; only the collaborators of the mnemosyne module and Geyser
-- are stand-ins. Every global and every field of ataxia.mnemosyne that this file changes is put back at the end.

local before = {}
for k, v in pairs(_G) do before[k] = v end
require("mock_mudlet")
local MISC = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/"
local MNEM = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/"

ataxia = ataxia or {}
ataxia.mnemosyne = ataxia.mnemosyne or {}
local M = ataxia.mnemosyne
local mBefore = {}
for k, v in pairs(M) do mBefore[k] = v end
local savedStyle = ataxiagui

local ok, err = pcall(function()

color_table = nil
ataxiagui = nil
dofile(MISC .. "007_Custom_Colour_Table.lua")
dofile(MISC .. "047_Style.lua")

M.history = { run = 1, claims = {}, affixes = {}, boonLibrary = {} }
M.BOON_SEED = {}
function M._histBoonInfo(name) return nil, nil end
function M.boonInfo(name) return nil end
function M.runImmunities() return M._testImmune or {} end
function M._boonDrawbacks(desc) return M._testCosts or {} end
function M._spiritGate(desc) return nil end
function M._attuned(spirit) return nil end
function M.echo(text) M._echoed = text end
function M._cfg() return M._testCfg end
M.audit = nil

-- Fake Geyser: records what 012 builds, and what it writes.
local built, console = nil, nil
local function newConsole()
  local c = { out = {}, cleared = 0 }
  function c:cecho(t) self.out[#self.out + 1] = t end
  function c:clear() self.cleared = self.cleared + 1; self.out = {} end
  return c
end
Adjustable = { Container = {} }
function Adjustable.Container:new(args, parent)
  built = args
  local w = { shown = false }
  function w:changeMenuStyle() end
  function w:hide() self.shown = false end
  function w:show() self.shown = true end
  return w
end
Geyser = { MiniConsole = {} }
function Geyser.MiniConsole:new(args, parent) console = newConsole(); return console end
main = nil   -- Mudlet has no global `main`
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end

local function reset()
  M.history = { run = 1, claims = {}, affixes = {}, boonLibrary = {} }
  M.BOON_SEED = {}
  M._testImmune, M._testCosts, M.audit = nil, nil, nil
end
local function claim(name, desc, rarity, echoes)
  table.insert(M.history.claims, { run = 1, name = name, rarity = rarity, echoes = echoes })
  M.BOON_SEED[name] = { description = desc, rarity = rarity }
end
local function markup(title)
  for _, s in ipairs(M.bonusSections()) do
    if s.title == title then
      local lines = {}
      for _, r in ipairs(s.rows) do lines[#lines + 1] = M.bonusRowMarkup(r) end
      return lines
    end
  end
  return nil
end

dofile(MNEM .. "011_Bonuses.lua")
-- 012 builds at load: with 047 present the window is built from the chrome.
local savedTemp = ataxiaTemp
ataxiaTemp = {}
dofile(MNEM .. "012_Bonuses_Window.lua")
local B = M.bonuses

describe("the Bonuses window frame is the chrome of section 2", function()
  it("is built with the style module's strings and the title Bonuses", function()
    expect(built.adjLabelstyle).toBe("background-color:rgba(0,0,0,235); border: 1px solid #404040;")
    expect(built.lockStyle).toBe("border: 1px solid #404040;")
    expect(built.titleStyle).toBe("color: gray; font-size: 8pt;")
    expect(built.titleText).toBe("Bonuses")
    expect(built.buttonstyle).toBe(ataxiagui.style.CHROME.buttonstyle)
  end)

  it("is NOT built, with a reason, while the style module is missing", function()
    local saved = ataxiagui
    local savedWindow = B.window
    ataxiagui = nil
    B.window = nil
    built = nil
    B.build()
    ataxiagui = saved
    expect(built).toBe(nil)
    expect(B.window).toBe(nil)
    expect(ataxiaTemp.bonusesBuildSkipped).toBe("the style module (misc_scripts/047) is not loaded yet")
    expect(B.buildSkipped).toBe(nil)
    B.window = savedWindow
  end)
end)

describe("L6: the build state is session state, on ataxiaTemp", function()
  it("a handler id and a skip reason from an old save are dropped and never killed", function()
    local kills = {}
    local savedKill = killAnonymousEventHandler
    local savedT = ataxiaTemp
    killAnonymousEventHandler = function(id) kills[#kills + 1] = id end
    ataxiaTemp = {}
    B._buildHandler, B.buildSkipped = 99, "old"
    local ok2, e2 = pcall(dofile, MNEM .. "012_Bonuses_Window.lua")
    local id = ataxiaTemp.bonusesBuildHandler
    local r = { B._buildHandler, B.buildSkipped }
    killAnonymousEventHandler = savedKill
    ataxiaTemp = savedT
    if not ok2 then error(e2, 0) end
    expect(#kills).toBe(0)
    expect(r[1]).toBe(nil)
    expect(r[2]).toBe(nil)
    expect(id).toBe(1)
  end)

  it("loading again kills the id on ataxiaTemp", function()
    local kills = {}
    local savedKill = killAnonymousEventHandler
    killAnonymousEventHandler = function(id) kills[#kills + 1] = id end
    ataxiaTemp.bonusesBuildHandler = 41
    local ok2, e2 = pcall(dofile, MNEM .. "012_Bonuses_Window.lua")
    killAnonymousEventHandler = savedKill
    if not ok2 then error(e2, 0) end
    expect(#kills).toBe(1)
    expect(kills[1]).toBe(41)
  end)
end)

describe("section titles and rows", function()
  it("a title is grey and upper case", function()
    expect(M.bonusTitleMarkup("AUDIT (measured)")).toBe("<grey>AUDIT (MEASURED)<reset>")
    expect(M.bonusTitleMarkup("BOONS")).toBe("<grey>BOONS<reset>")
  end)

  it("a boon: its name in the rarity colour, then its rarity word in grey", function()
    reset()
    claim("Hidden Gem", "You deal 1% bonus damage.", "common")
    claim("Wild Magic", "You deal 12% increased damage, but the spells invoked by your staffcast will now be out of your control.", "legendary")
    local rows = markup("BOONS")
    expect(rows[1]).toBe("<green>Hidden Gem<grey>  common<reset>")
    expect(rows[2]).toBe("<yellow>Wild Magic<grey>  legendary<reset>")
  end)

  it("a boon with no rarity shows no rarity word", function()
    reset()
    claim("Hidden Gem", "You deal 1% bonus damage.")
    expect(markup("BOONS")[1]).toBe("<white>Hidden Gem<reset>")
  end)

  it("stats: a grey label, a white value", function()
    reset()
    claim("Heroic Strength", "The Patron of Heroes increases your strength by 1.")
    expect(markup("STATS")[1]).toBe("<grey>Strength  <white>+1<reset>")
  end)

  it("offense: the total, a boon row and a conditional row take the label and value colours", function()
    reset()
    claim("Hidden Gem", "You deal 1% bonus damage.")
    claim("Flashforward", "You deal 20% bonus damage while you possess the chrono blur defence.")
    local rows = markup("OFFENSE")
    expect(rows[1]).toBe("<grey>TOTAL  <white>+1%<grey> damage<reset>")
    expect(rows[2]).toBe("<grey>  <white>+1%<grey>  Hidden Gem<reset>")
    expect(rows[3]).toBe("<grey>  <white>+20%<grey>  Flashforward  while you possess the chrono blur defence<reset>")
  end)

  it("a value that is not known is gold with a ?", function()
    reset()
    local oldTemp, oldGmcp = ataxiaTemp, gmcp
    ataxiaTemp, gmcp = {}, { Char = { Vitals = {} } }
    local ok2, e2 = pcall(function()
      claim("Mana Powered", "You gain 4% bonus damage for every 1000 maximum mana you have.")
      local row = markup("OFFENSE")[1]
      expect(row).toBe("<grey>  <gold>?<grey>  4% per 1000 max mana  Mana Powered  -- value unknown, type STAT<reset>")
    end)
    ataxiaTemp, gmcp = oldTemp, oldGmcp
    if not ok2 then error(e2, 0) end
  end)

  it("resistances: the type name in the one damage table's colour, the value white", function()
    reset()
    claim("Fire Mastery", "Your fire damage dealt is increased by 15% and you gain 10% fire resistance.")
    claim("Violent Impulse", "Gain 30% bonus damage, but you take 10% additional physical damage.")
    local rows = markup("RESISTANCES")
    expect(rows[1]).toBe("<firebrick>Fire  <white>+10%<reset>")
    expect(rows[2]).toBe("<light_grey>Physical  <white>-10%<reset>")
    expect(markup("DMG BOOSTS")[1]).toBe("<firebrick>Fire  <white>+15%<reset>")
  end)

  it("the damage colours are the style module's table, with lower-case keys", function()
    local S = ataxiagui.style
    local saved = S.DAMAGE.fire
    S.DAMAGE.fire = "aquamarine"
    reset()
    claim("Fire Mastery", "Your fire damage dealt is increased by 15% and you gain 10% fire resistance.")
    local row = markup("RESISTANCES")[1]
    S.DAMAGE.fire = saved
    expect(row).toBe("<aquamarine>Fire  <white>+10%<reset>")
  end)

  it("one type for all damage: 'All types' grey, the value white", function()
    reset()
    claim("Ogre's Defence", "You lose 2% critical strike chance, but you gain 10% resistance to all damage.")
    expect(markup("RESISTANCES")[1]).toBe("<grey>All types  <white>+10%<reset>")
  end)

  it("audit: label grey, value white, type colour by the damage table, delta grey", function()
    reset()
    claim("Hidden Gem", "You deal 1% bonus damage.")
    M.audit = { current = { critRate = 12, critBonus = 3, resists = { Fire = 5 } } }
    local rows = markup("AUDIT (measured)")
    expect(rows[1]).toBe("<grey>Crit rate  <white>12%<reset>")
    expect(rows[2]).toBe("<grey>Crit bonus  <white>3<reset>")
    expect(rows[3]).toBe("<firebrick>  Fire  <white>5%<reset>")
  end)

  it("IMMUNE TO is GOOD, ON-HIT PROCS is OURS, AFFIXES and COSTS are DANGER", function()
    reset()
    claim("Pure Mind", "Your attacks have a 12% chance to afflict the target with weakness.")
    M._testImmune = { hellsight = "Pure Mind" }
    M._testCosts = { "stupidity" }
    local saved = ataxiaTemp
    ataxiaTemp = { mnemAffixes = { Prey = true } }
    local ok2, e2 = pcall(function()
      expect(markup("IMMUNE TO")[1]).toBe("<medium_sea_green>hellsight  (Pure Mind)<reset>")
      expect(markup("ON-HIT PROCS")[1]).toBe("<DodgerBlue>weakness  <white>12%<grey> per hit<reset>")
      expect(markup("COSTS")[1]).toBe("<indian_red>stupidity  (Pure Mind)<reset>")
      expect(markup("AFFIXES")[1]).toBe("<indian_red>Prey<reset>")
    end)
    ataxiaTemp = saved
    if not ok2 then error(e2, 0) end
  end)

  it("without the style module the same names are used", function()
    reset()
    claim("Fire Mastery", "Your fire damage dealt is increased by 15% and you gain 10% fire resistance.")
    M._testImmune = { hellsight = "Pure Mind" }
    local saved = ataxiagui
    ataxiagui = nil
    local rows, imm = markup("RESISTANCES"), markup("IMMUNE TO")
    local title = M.bonusTitleMarkup("x")
    ataxiagui = saved
    expect(rows[1]).toBe("<white>Fire  <white>+10%<reset>")   -- no damage table: the value colour
    expect(imm[1]).toBe("<medium_sea_green>hellsight  (Pure Mind)<reset>")
    expect(title).toBe("<grey>X<reset>")
  end)

  it("every colour name of every row is in the colour table (007)", function()
    reset()
    claim("Hidden Gem", "You deal 1% bonus damage.", "common")
    claim("Fire Mastery", "Your fire damage dealt is increased by 15% and you gain 10% fire resistance.", "epic")
    claim("Mythic One", "Gain 25% resistance to electric damage.", "mythic")
    claim("Rare One", "Gain 25% resistance to cold damage.", "rare")
    claim("Uncommon One", "Gain 25% resistance to poison damage.", "uncommon")
    M._testImmune = { hellsight = "x" }
    M._testCosts = { "stupidity" }
    M.audit = { current = { critRate = 1, resists = { Psychic = 2, Arcane = 3 } } }
    local names, n = {}, 0
    for _, s in ipairs(M.bonusSections()) do
      for _, r in ipairs(s.rows) do
        for _, p in ipairs(r.parts) do names[p[2]] = true end
      end
    end
    for name in pairs(names) do
      n = n + 1
      expect(color_table[name] ~= nil).toBeTrue()
    end
    expect(n > 8).toBeTrue()
  end)
end)

describe("the window and the console report write the same markup", function()
  it("render: a grey upper-case title, then each row", function()
    reset()
    claim("Hidden Gem", "You deal 1% bonus damage.", "common")
    B.window = { show = function() end, hide = function() end }
    B.console = newConsole()
    M._testCfg = { bonusesEnabled = true }
    B.render()
    local text = table.concat(B.console.out)
    expect(text:find("<grey>BOONS<reset>", 1, true) ~= nil).toBeTrue()
    expect(text:find("<green>Hidden Gem<grey>  common<reset>", 1, true) ~= nil).toBeTrue()
    expect(text:find("<gold>BOONS", 1, true)).toBe(nil)
  end)

  it("render: an empty panel says so in grey", function()
    reset()
    B.console = newConsole()
    B.render()
    expect(table.concat(B.console.out)).toBe("\n <grey>no boons claimed this run.\n")
  end)

  it("the console report uses the same row markup", function()
    reset()
    claim("Hidden Gem", "You deal 1% bonus damage.", "common")
    local said = {}
    local oldCecho = cecho
    cecho = function(t) said[#said + 1] = t end
    M._statCheck = nil
    local ok2, e2 = pcall(B.report)
    cecho = oldCecho
    if not ok2 then error(e2, 0) end
    local text = table.concat(said)
    expect(text:find("\n  <grey>BOONS<reset>", 1, true) ~= nil).toBeTrue()
    expect(text:find("\n    <green>Hidden Gem<grey>  common<reset>", 1, true) ~= nil).toBeTrue()
  end)
end)

ataxiaTemp = savedTemp
end)

-- Put everything back: the module's keys, the globals, the style table.
for k in pairs(M) do if mBefore[k] == nil then M[k] = nil end end
for k, v in pairs(mBefore) do M[k] = v end
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
ataxiagui = savedStyle
if not ok then error(err, 0) end
