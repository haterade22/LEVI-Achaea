-- test_ui_limb_counter.lua -- the Limb Counter window (`tarc`) in the LEVI look, stage 2 of docs/plans/ui-look-migration.md
-- (.claude/projects/gui/style-guide.md, sections 2, 4, 11, 12).
-- The REAL colour table (007), the REAL style module (047) and the REAL window script run, with a mock Geyser whose
-- console records every cecho and decho call. Each expected string is a literal. Every global this file changes is
-- restored at the end.

local before = {}
for k, v in pairs(_G) do before[k] = v end

local MISC = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/"
local WIN = "src_new/scripts/levi_ataxia/levi/levi_scripts/windows/001_Limb_Counter_Window.lua"

local ok, err = pcall(function()

local calls   -- { {kind, text}, ... } of the console
local containerArgs

local function resetCalls() calls = {} end
local function stream(kind)
  local t = {}
  for _, c in ipairs(calls) do if c[1] == kind then t[#t + 1] = c[2] end end
  return "\n" .. table.concat(t)
end

local function load(withStyle)
  color_table, ataxiagui, tarc = nil, nil, nil
  dofile(MISC .. "007_Custom_Colour_Table.lua")
  if withStyle then dofile(MISC .. "047_Style.lua") end
  main = nil   -- Mudlet has no global `main`
  Adjustable = { Container = { new = function(_, args) containerArgs = args
    return { show = function() end, changeMenuStyle = function() end } end } }
  Geyser = {
    Container = { new = function() return {} end },
    MiniConsole = { new = function()
      return {
        cecho = function(_, t) calls[#calls + 1] = {"cecho", t} end,
        decho = function(_, t) calls[#calls + 1] = {"decho", t} end,
        clear = function() calls = {} end,
      }
    end },
  }
  getRowCount = nil
  dofile(WIN)
end

local function world()
  target = "Bob"
  ataxia = { vitals = { rage = 5 }, denizensHere = {}, playersHere = {}, playersInArea = {} }
  ataxiaBasher = { enabled = true }
  ataxiaNDB = { players = {} }
  gmcp = { Char = { Status = { class = "Magi" }, Vitals = {} } }
  affConfigV3 = nil
  tAffsV2 = nil
  afflictionStatesV3 = {}
  bashStats, bashStats_getDPS, bashStats_topIncoming, bashStats_incomingRanked = nil, nil, nil, nil
  ataxiaBasher_dsGet = nil
end

local function draw() resetCalls(); tarc.write() end

describe("Limb Counter window: chrome", function()
  it("the frame is rgba(0,0,0,235) with a 1px #404040 border, and the title is Limb Counter", function()
    resetCalls(); load(true)
    expect(containerArgs.adjLabelstyle).toBe("background-color:rgba(0,0,0,235); border: 1px solid #404040;")
    expect(containerArgs.titleText).toBe("Limb Counter")
    expect(containerArgs.titleStyle).toBe("color: gray; font-size: 8pt;")
  end)

  it("L11: the window reads every chrome string from ataxiagui.style.CHROME", function()
    resetCalls(); load(true)
    local C = ataxiagui.style.CHROME
    expect(containerArgs.adjLabelstyle).toBe(C.adjLabelstyle)
    expect(containerArgs.buttonstyle).toBe(C.buttonstyle)
    expect(containerArgs.titleStyle).toBe(C.titleStyle)
    expect(containerArgs.lockStyle).toBe(C.lockStyle)
  end)
end)

describe("Limb Counter window: HUD bars", function()
  it("a full bar: ten green cells, white 100%, no LOW", function()
    resetCalls(); load(true); world()
    gmcp.Char.Vitals = { hp = 100, maxhp = 100 }
    draw()
    expect(stream("decho")).toContain("\n   <190,190,190>HP  <r> " .. string.rep("<0,0,0:0,255,0> ", 10)
      .. "<r> <255,255,255>100%<r>\n")
  end)

  it("a mid bar: five goldenrod cells and five empty #303030 cells", function()
    resetCalls(); load(true); world()
    gmcp.Char.Vitals = { mp = 50, maxmp = 100 }
    draw()
    expect(stream("decho")).toContain("\n   <190,190,190>MP  <r> " .. string.rep("<0,0,0:218,165,32> ", 5)
      .. string.rep("<0,0,0:48,48,48> ", 5) .. "<r> <255,255,255>50%<r>\n")
  end)

  it("a low bar: indian_red cells and the word LOW after the value", function()
    resetCalls(); load(true); world()
    gmcp.Char.Vitals = { wp = 20, maxwp = 100 }
    draw()
    expect(stream("decho")).toContain("\n   <190,190,190>WP  <r> " .. string.rep("<0,0,0:205,92,92> ", 2)
      .. string.rep("<0,0,0:48,48,48> ", 8) .. "<r> <255,255,255>20% <205,92,92>LOW<r>\n")
  end)

  it("the target's health: white cells, and no LOW when it is low", function()
    resetCalls(); load(true); world()
    target = 7
    ataxia.denizensHere = { [7] = "a rat" }
    ataxiaBasher_dsGet = function() return { hpp = 25 } end
    draw()
    expect(stream("decho")).toContain("\n   <190,190,190>Mob <r> " .. string.rep("<0,0,0:255,255,255> ", 3)
      .. string.rep("<0,0,0:48,48,48> ", 7) .. "<r> <255,255,255>25%<r>\n")
  end)
end)

describe("Limb Counter window: HUD sections", function()
  it("a section heading is a grey line, and the rows are a grey label, a white value, a grey unit", function()
    resetCalls(); load(true); world()
    bashStats = { totalDamage = 9737, damageByType = {} }
    bashStats_getDPS = function() return 12, 34 end
    draw()
    local c = stream("cecho")
    expect(c).toContain("\n   <grey>-- DPS ------------<reset>\n")
    expect(c).toContain("   <grey>Now  <reset> <white>34<reset><grey>/s 10s<reset>\n")
    expect(c).toContain("   <grey>Total<reset> <white>9,737<reset>\n")
  end)

  it("Rage is a white value", function()
    resetCalls(); load(true); world()
    draw()
    expect(stream("cecho")).toContain("   <grey>Rage<reset> <white>5<reset>")
  end)
end)

describe("Limb Counter window: certainty", function()
  local function v3(lock, probs)
    affConfigV3 = { enabled = true }
    getStateProbabilityV3 = function() return lock end
    getAllAffProbabilitiesV3 = function() return probs end
  end

  it("sure is green, likely is gold with a ?", function()
    resetCalls(); load(true); world()
    v3(0.6, { paralysis = 0.95, asthma = 0.6 })
    draw()
    expect(stream("cecho")).toContain("   <gold>LOCK 60%?<reset> <green>PAR:95<reset> <gold>AST:60?<reset> \n")
  end)

  it("a lock of 90% or more is sure: green with no ?", function()
    resetCalls(); load(true); world()
    v3(0.95, {})
    draw()
    expect(stream("cecho")).toContain("   <green>LOCK 95%<reset> \n")
  end)

  it("a lock under 30% is not shown", function()
    resetCalls(); load(true); world()
    v3(0.2, {})
    draw()
    expect(stream("cecho")).toContain("\n   \n")
  end)
end)

describe("Limb Counter window: denizens", function()
  it("the target line is bold white, the other denizens are grey", function()
    resetCalls(); load(true); world()
    target = 7
    ataxia.denizensHere = { [7] = "a rat", [8] = "a bat" }
    draw()
    expect(stream("decho")).toContain("\n   <b><255,255,255>> a rat<r>\n")
    expect(stream("cecho")).toContain("     <grey>a bat<reset>\n")
    expect(stream("cecho")).toContain("   <grey>-- Denizens (2) ---<reset>\n")
  end)
end)

describe("Limb Counter window: damage types come from the one table", function()
  local function taken()
    bashStats = { totalDamage = 1, damageByType = {}, incomingTotal = 1600, incomingHits = 3 }
    bashStats_getDPS = function() return 0, 0 end
    bashStats_topIncoming = function() end
    bashStats_incomingRanked = function() return { {"burn", 1000}, {"frost", 500}, {"zzzz", 100} } end
  end

  it("burn is fire (firebrick), frost is cold (light_blue), an unknown type stays indian_red", function()
    resetCalls(); load(true); world()
    taken()
    draw()
    local c = stream("cecho")
    expect(c).toContain("   <firebrick>burn" .. string.rep(" ", 12) .. "<reset> <firebrick>   1k<reset> <grey>63%<reset>\n")
    expect(c).toContain("   <light_blue>frost" .. string.rep(" ", 11) .. "<reset> <light_blue>  500<reset> <grey>31%<reset>\n")
    expect(c).toContain("   <indian_red>zzzz" .. string.rep(" ", 12) .. "<reset> <indian_red>  100<reset> <grey> 6%<reset>\n")
  end)

  it("a game type word with a subtype is matched by its subtype: physical cutting is light_grey", function()
    resetCalls(); load(true); world()
    taken()
    bashStats_incomingRanked = function() return { {"physical cutting", 1600} } end
    draw()
    expect(stream("cecho")).toContain("   <light_grey>physical cutting<reset> <light_grey>   2k<reset> <grey>100%<reset>\n")
  end)

  -- modelled on the order of the table: a word that holds two keys takes the first in the table (fire before cold)
  it("the first key in the table wins when a word holds two", function()
    resetCalls(); load(true); world()
    taken()
    bashStats_incomingRanked = function() return { {"cold fire", 1600} } end
    draw()
    expect(stream("cecho")).toContain("   <firebrick>cold fire       <reset> <firebrick>   2k<reset> <grey>100%<reset>\n")
  end)
end)

describe("Limb Counter window: the class rows keep the role words of the manual", function()
  local function infernal(essence, maul, army, jaws)
    resetCalls(); load(true); world()
    gmcp.Char.Status.class = "Infernal"
    ataxia.vitals.essence = essence
    ataxiaBasher.hyenaMaulReady = maul
    infArmyOfDead, infDaemonJaws = army, jaws
    draw()
    infArmyOfDead, infDaemonJaws = nil, nil
    return stream("cecho")
  end
  local function depthswalker(age, wordBal, defs, flash)
    resetCalls(); load(true); world()
    gmcp.Char.Status.class = "Depthswalker"
    ataxiaTables = { depthswalker = { age = age, wordBal = wordBal } }
    ataxia.defences = defs
    dwFlashforward = flash
    draw()
    dwFlashforward, ataxiaTables = nil, nil
    return stream("cecho")
  end

  it("Infernal Essence under 20 percent: the word LOW is indian_red", function()
    expect(infernal(10, false, false, false)).toContain("   <grey>Essence<reset> <white>10%<reset> <indian_red>LOW<reset>")
  end)

  it("Infernal Essence at 20 percent or more has no LOW", function()
    expect(infernal(20, false, false, false)).toContain("   <grey>Essence<reset> <white>20%<reset>   <grey>Maul<reset>")
  end)

  it("Infernal Maul: READY is green, not ready is a grey cd", function()
    expect(infernal(50, true, false, false)).toContain("   <grey>Maul<reset> <green>READY<reset>\n")
    expect(infernal(50, false, false, false)).toContain("   <grey>Maul<reset> <grey>cd<reset>\n")
  end)

  it("Infernal Army of the Dead and Daemon Jaws standing: ON is green, a grey bar between", function()
    expect(infernal(50, false, true, true)).toContain("   <green>Army of the Dead<reset> <grey>|<reset> <green>Daemon Jaws<reset>\n")
  end)

  it("Depthswalker Age over 600: HIGH is indian_red; Word READY is green", function()
    expect(depthswalker(700, true, {}, false)).toContain(
      "   <grey>Age<reset> <white>700<reset> <indian_red>HIGH<reset>   <grey>Word<reset> <green>READY<reset>\n")
  end)

  it("Depthswalker Age over 400: HIGH is goldenrod; a spent word is grey", function()
    expect(depthswalker(500, false, {}, false)).toContain(
      "   <grey>Age<reset> <white>500<reset> <goldenrod>HIGH<reset>   <grey>Word<reset> <grey>spent<reset>\n")
  end)

  it("Depthswalker chips: a standing buff is ON green, a down buff is DOWN indian_red when a boon pays for it", function()
    expect(depthswalker(100, true, { precision = true }, true)).toContain(
      "   <grey>Blur<reset> <indian_red>DOWN<reset> <green>Trusad<reset> <grey>Tsuura<reset> <grey>Mainaas<reset> \n")
  end)
end)

describe("Limb Counter window: no style module", function()
  it("draws nothing and says why once, with no error", function()
    resetCalls(); load(false); world()
    local said = {}
    local oldCecho = cecho
    cecho = function(t) said[#said + 1] = t end
    local ok1, e1 = pcall(draw)
    local ok2, e2 = pcall(draw)
    cecho = oldCecho
    expect(ok1).toBeTrue()
    expect(ok2).toBeTrue()
    expect(#calls).toBe(0)
    expect(#said).toBe(1)
    expect(said[1]).toBe("\n(LEVI): Limb Counter -- not drawn: the style module (ataxiagui.style) is not loaded.\n")
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
