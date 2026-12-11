-- test_ui_limb_counter.lua -- the Limb Counter window (`tarc`) in the LEVI look, stage 2 of docs/plans/ui-look-migration.md
-- (.claude/projects/gui/style-guide.md, sections 2, 4, 11, 12).
-- The REAL colour table (007), the REAL style module (047) and the REAL window script run, with a mock Geyser whose
-- console records every cecho and decho call. Each expected string is a literal. Every global this file changes is
-- restored at the end.

local before = {}
for k, v in pairs(_G) do before[k] = v end

local MISC = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/"
local WIN = "src_new/scripts/levi_ataxia/levi/levi_scripts/windows/001_Limb_Counter_Window.lua"
local MNEM = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/"

local ok, err = pcall(function()

local calls   -- { {kind, text}, ... } of the console
local containerArgs, consoleArgs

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
    MiniConsole = { new = function(_, args)
      consoleArgs = args
      return {
        cecho = function(_, t) calls[#calls + 1] = {"cecho", t} end,
        decho = function(_, t) calls[#calls + 1] = {"decho", t} end,
        clear = function() calls = {} end,
      }
    end },
  }
  getRowCount, getColumnCount = nil, nil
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
  ataxiaTemp = {}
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

describe("Limb Counter window: our four vitals (choice C)", function()
  it("the panel's font is Consolas at 12 pt", function()
    resetCalls(); load(true)
    expect(consoleArgs.font).toBe("Consolas")
    expect(consoleArgs.fontSize).toBe(12)
  end)

  local GAP = "\n" -- one line each, no blank line between the bars (the maintainer, 2026-12-07: "too spaced out")
  it("HP at 100%: the word in the vital red + 40, ten red cells, white 100%, no blank line after", function()
    resetCalls(); load(true); world()
    gmcp.Char.Vitals = { hp = 100, maxhp = 100 }
    draw()
    expect(stream("decho")).toContain("\n <240,90,90>HP <r> " .. string.rep("<0,0,0:200,50,50> ", 10)
      .. "<r> <255,255,255>100%<r>" .. GAP)
    expect(stream("decho"):find("100%<r>\n\n", 1, true)).toBeNil() -- no blank line after the bar
  end)

  it("MP at 50%: blue word, five blue cells and five empty #303030 cells, white 50%", function()
    resetCalls(); load(true); world()
    gmcp.Char.Vitals = { mp = 50, maxmp = 100 }
    draw()
    expect(stream("decho")).toContain("\n <90,150,255>MP <r> " .. string.rep("<0,0,0:50,110,230> ", 5)
      .. string.rep("<0,0,0:48,48,48> ", 5) .. "<r> <255,255,255> 50%<r>" .. GAP)
  end)

  it("WP at 20%: the fill stays purple, and the percent turns DANGER with the word LOW", function()
    resetCalls(); load(true); world()
    gmcp.Char.Vitals = { wp = 20, maxwp = 100 }
    draw()
    expect(stream("decho")).toContain("\n <190,120,255>WP <r> " .. string.rep("<0,0,0:150,80,220> ", 2)
      .. string.rep("<0,0,0:48,48,48> ", 8) .. "<r> <255,96,96> 20% LOW<r>" .. GAP)
  end)

  it("EP is gold, and 33% is not LOW (the line is under 33)", function()
    resetCalls(); load(true); world()
    gmcp.Char.Vitals = { ep = 33, maxep = 100 }
    draw()
    expect(stream("decho")).toContain("\n <255,210,80>EP <r> " .. string.rep("<0,0,0:215,170,40> ", 3)
      .. string.rep("<0,0,0:48,48,48> ", 7) .. "<r> <255,255,255> 33%<r>" .. GAP)
  end)

  it("a vital the server does not give has no row", function()
    resetCalls(); load(true); world()
    gmcp.Char.Vitals = { hp = 100, maxhp = 100 }
    draw()
    local d = stream("decho")
    expect(d:find("MP <r>", 1, true)).toBe(nil)
    expect(d:find("WP <r>", 1, true)).toBe(nil)
  end)

  it("the target's health keeps the old white form: white cells, and no LOW when it is low", function()
    resetCalls(); load(true); world()
    target = 7
    ataxia.denizensHere = { [7] = "a rat" }
    ataxiaBasher_dsGet = function() return { hpp = 25 } end
    draw()
    expect(stream("decho")).toContain("\n   <190,190,190>Mob <r> " .. string.rep("<0,0,0:255,255,255> ", 3)
      .. string.rep("<0,0,0:48,48,48> ", 7) .. "<r> <255,255,255>25%<r>\n")
  end)

  it("Rage is orange and XP is cyan, the labels grey, in one decho line", function()
    resetCalls(); load(true); world()
    gmcp.Char.Vitals = { nl = 53 }
    draw()
    expect(stream("decho")).toContain("\n    <190,190,190>Rage <r><235,125,55>5<r>"
      .. "      <190,190,190>XP <r><95,200,235>53%<r>\n")
  end)

  it("Rage alone when the server gives no XP figure", function()
    resetCalls(); load(true); world()
    draw()
    expect(stream("decho")).toContain("\n    <190,190,190>Rage <r><235,125,55>5<r>\n")
  end)
end)

describe("Limb Counter window: framed tables", function()
  local EDGE = "<255,255,255:70,70,95> "
  local HEAD = "<255,255,255:38,38,52>"
  -- Section heads (style manual section 4): muted tints, edge strip then head fill.
  local DPSH = "<255,255,255:70,130,220> <255,255,255:25,55,105>"
  local TAKENH = "<255,255,255:200,70,70> <255,255,255:95,28,28>"
  local SESSIONH = "<255,255,255:70,170,100> <255,255,255:25,75,45>"
  local G, V = "<190,190,190:16,16,22>", "<255,255,255:16,16,22>"
  local P = "<255,255,255:16,16,22>"

  it("the DPS head is blue with a bright edge strip, 32 columns wide", function()
    resetCalls(); load(true); world()
    bashStats = { totalDamage = 9737, damageByType = {} }
    bashStats_getDPS = function() return 12, 34 end
    draw()
    expect(stream("decho")).toContain("\n" .. DPSH .. " DPS" .. string.rep(" ", 27) .. "<r>\n")
  end)

  it("MOB DAMAGE uses its amber head and edge when the target has damage records", function()
    resetCalls(); load(true); world()
    secondTarget = "a rat"
    ataxia.data = { db = { mobdmgdb = { hits = { class = "class", stat = "stat", mob = "mob" } },
      getPrimaryStat = function() return "int", 20 end } }
    db = { fetch = function() return { { min_damage = 100, max_damage = 200, hit_count = 3 } } end,
      AND = function() end, eq = function() end }
    draw()
    expect(stream("decho")).toContain("<255,255,255:200,150,40> <255,255,255:90,65,15> MOB DAMAGE")
    secondTarget, db = nil, nil
  end)

  it("an unlisted table title falls back to the plain head and edge", function()
    resetCalls(); load(true); world()
    bashStats = { totalDamage = 1, damageByType = {} }
    bashStats_getDPS = function() return 0, 0 end
    ataxiagui.style.PANEL.sections.DPS = nil -- render a title missing from the closed list
    draw()
    expect(stream("decho")).toContain("\n" .. EDGE .. HEAD .. " DPS" .. string.rep(" ", 27) .. "<r>\n")
  end)

  it("all six section heads have their own hue, unlike each other and the plain head", function()
    resetCalls(); load(true)
    local seen, count = {}, 0
    local plain = table.concat(ataxiagui.style.PANEL.head, ",")
    for _, section in pairs(ataxiagui.style.PANEL.sections) do
      count = count + 1
      local key = table.concat(section.head, ",")
      expect(seen[key]).toBe(nil)
      expect(key ~= plain).toBeTrue()
      seen[key] = true
    end
    expect(count).toBe(6)
  end)

  it("a key/value row: label 7 left, value 9 right, two spaces, a grey unit; padded to 32", function()
    resetCalls(); load(true); world()
    bashStats = { totalDamage = 9737, damageByType = {} }
    bashStats_getDPS = function() return 12, 34 end
    draw()
    local d = stream("decho")
    expect(d).toContain("\n" .. EDGE .. G .. " Now    " .. V .. "     34/s" .. G .. "  10 s" .. P .. string.rep(" ", 8) .. "<r>\n")
    expect(d).toContain("\n" .. EDGE .. G .. " Total  " .. V .. "    9,737" .. G .. "  " .. P .. string.rep(" ", 12) .. "<r>\n")
  end)

  it("the panel width follows getColumnCount, clamped to 24..40", function()
    resetCalls(); load(true); world()
    bashStats = { totalDamage = 9737, damageByType = {} }
    bashStats_getDPS = function() return 12, 34 end
    getColumnCount = function() return 99 end
    draw()
    expect(stream("decho")).toContain("\n" .. DPSH .. " DPS" .. string.rep(" ", 35) .. "<r>\n")
    getColumnCount = function() return 10 end
    draw()
    expect(stream("decho")).toContain("\n" .. DPSH .. " DPS" .. string.rep(" ", 19) .. "<r>\n")
    -- The maintainer's window, 2026-12-07: 33 columns and a wrap of 32. A row is as wide as the narrower of the two.
    getColumnCount = function() return 33 end
    getWindowWrap = function() return 32 end
    draw()
    expect(stream("decho")).toContain("\n" .. DPSH .. " DPS" .. string.rep(" ", 27) .. "<r>\n")
    getColumnCount, getWindowWrap = nil, nil
  end)

  local function taken()
    bashStats = { totalDamage = 1, damageByType = {}, incomingTotal = 1600, incomingHits = 3 }
    bashStats_getDPS = function() return 0, 0 end
    bashStats_topIncoming = function() end
    bashStats_incomingRanked = function() return { {"burn", 1000}, {"physical cutting", 600} } end
  end

  it("the Taken head carries the total and the hits on its right", function()
    resetCalls(); load(true); world()
    taken()
    draw()
    expect(stream("decho")).toContain("\n" .. TAKENH .. " TAKEN" .. string.rep(" ", 10) .. "1,600 / 3 hits <r>\n")
  end)

  it("a Taken row: name 16 left and amount 6 right in the type colour, the percent 5 right grey", function()
    resetCalls(); load(true); world()
    taken()
    draw()
    local d = stream("decho")
    expect(d).toContain("\n" .. EDGE .. "<178,34,34:16,16,22> burn            " .. "<178,34,34:16,16,22>    1k"
      .. G .. "  63%" .. P .. string.rep(" ", 3) .. "<r>\n")
    expect(d).toContain("\n" .. EDGE .. "<255,182,193:16,16,22> physical cutting" .. "<255,182,193:16,16,22>   600"
      .. G .. "  38%" .. P .. string.rep(" ", 3) .. "<r>\n")
  end)

  it("the Session rows: Kills with crits, Gold, Time with kills per hour", function()
    resetCalls(); load(true); world()
    bashStats = { totalDamage = 1, damageByType = {}, slain = 39, crits = 457, gainedGold = 9628 }
    bashStats_getDPS = function() return 0, 0 end
    draw()
    local d = stream("decho")
    expect(d).toContain("\n" .. SESSIONH .. " SESSION" .. string.rep(" ", 23) .. "<r>\n")
    expect(d).toContain("\n" .. EDGE .. G .. " Kills  " .. V .. "       39" .. G .. "  crits 457" .. P .. string.rep(" ", 3) .. "<r>\n")
    expect(d).toContain("\n" .. EDGE .. G .. " Gold   " .. V .. "    9,628" .. G .. "  " .. P .. string.rep(" ", 12) .. "<r>\n")
  end)

  -- Review 2026-12-07: at 32 columns "crits 1,234" read "crits 1,2". The value cell gives its spare columns to the unit.
  it("a long unit is not cut: the value cell gets narrower", function()
    resetCalls(); load(true); world()
    bashStats = { totalDamage = 1, damageByType = {}, slain = 39, crits = 1234, gainedGold = 9628 }
    bashStats_getDPS = function() return 0, 0 end
    draw()
    expect(stream("decho")).toContain("\n" .. EDGE .. G .. " Kills  " .. V .. "       39" .. G .. "  crits 1,234" .. P .. " " .. "<r>\n")
  end)
end)

describe("Limb Counter window: the Doing line", function()
  local DANGER, CAUTION, HERE = {255, 96, 96}, {255, 176, 0}, {51, 255, 51}
  local function expectDoing(word, rgb, detail)
    local w, c, d = tarc.doing()
    expect(w).toBe(word)
    expect(c[1]).toBe(rgb[1]); expect(c[2]).toBe(rgb[2]); expect(c[3]).toBe(rgb[3])
    expect(d).toBe(detail)
  end
  local function swarm(state, hitRun)
    ataxia.mnemosyne = { swarm = { state = state, _hitRun = hitRun } }
  end

  it("nil with nothing running: no basher target, no order, no swarm", function()
    resetCalls(); load(true); world()
    expect(tarc.doing()).toBe(nil)
  end)

  it("1: an ESCAPE order is ESCAPE in DANGER with its stage", function()
    resetCalls(); load(true); world()
    ataxiaTemp.mnemOut = { stage = "leaving" }
    ataxiaTemp.magiKite = { phase = "cast" }
    swarm("pulling", { room = 1 })
    expectDoing("ESCAPE", DANGER, "leaving")
  end)

  it("1b: an order with no stage is not an order", function()
    resetCalls(); load(true); world()
    ataxiaTemp.mnemOut = {}
    expect(tarc.doing()).toBe(nil)
  end)

  it("2: the Magi kite is KITE in CAUTION with its phase", function()
    resetCalls(); load(true); world()
    ataxiaTemp.magiKite = { phase = "heal" }
    swarm("pulling", { room = 1 })
    expectDoing("KITE", CAUTION, "heal")
  end)

  it("3: a hit and run cycle is HIT AND RUN in CAUTION with the swarm state", function()
    resetCalls(); load(true); world()
    swarm("recovering", { room = 1 })
    expectDoing("HIT AND RUN", CAUTION, "recovering")
  end)

  it("4: pulling and funnel are PULL, recovering is RECOVER, all CAUTION", function()
    resetCalls(); load(true); world()
    swarm("pulling"); expectDoing("PULL", CAUTION, nil)
    swarm("funnel"); expectDoing("PULL", CAUTION, nil)
    swarm("recovering"); expectDoing("RECOVER", CAUTION, nil)
  end)

  -- Review 2026-12-07: a stopped basher left PULL, RECOVER or HIT AND RUN on the panel. The plan: only while the basher or the
  -- explorer is on.
  it("4b: the swarm states show only while the basher or the explorer is on", function()
    resetCalls(); load(true); world()
    swarm("recovering", { room = 1 })
    ataxiaBasher.enabled = false
    expect(tarc.doing()).toBe(nil)
    ataxia.mnemosyne.explore = { on = true }
    expectDoing("HIT AND RUN", CAUTION, "recovering")
    ataxiaBasher.enabled = true
  end)

  it("5: the basher with a denizen target is FIGHT in HERE green; idle swarm state does not hide it", function()
    resetCalls(); load(true); world()
    target = 7
    swarm("idle")
    expectDoing("FIGHT", HERE, nil)
  end)

  it("5b: the basher off, or a player target, is not FIGHT", function()
    resetCalls(); load(true); world()
    target = 7
    ataxiaBasher.enabled = false
    expect(tarc.doing()).toBe(nil)
    ataxiaBasher.enabled = true
    target = "Bob"
    expect(tarc.doing()).toBe(nil)
  end)

  it("draws under the target line: Doing: in grey, the word in its colour, the detail after a comma", function()
    resetCalls(); load(true); world()
    ataxiaTemp.mnemOut = { stage = "out" }
    draw()
    expect(stream("decho")).toContain("\n <190,190,190>Doing: <r><255,96,96>ESCAPE<r><190,190,190>, out<r>\n")
  end)

  it("a word with no detail has no comma", function()
    resetCalls(); load(true); world()
    target = 7
    ataxia.denizensHere = { [7] = "a rat" }
    draw()
    expect(stream("decho")).toContain("\n <190,190,190>Doing: <r><51,255,51>FIGHT<r>\n")
  end)

  it("no Doing line when nothing runs", function()
    resetCalls(); load(true); world()
    draw()
    expect(stream("decho"):find("Doing:", 1, true)).toBe(nil)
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
  local E = "<255,255,255:70,70,95>"
  E = E .. " "
  local GR, PD = "<190,190,190:16,16,22>", "<255,255,255:16,16,22>   "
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
    local c = stream("decho")
    expect(c).toContain("\n" .. E .. "<178,34,34:16,16,22> burn" .. string.rep(" ", 12) .. "<178,34,34:16,16,22>    1k" .. GR .. "  63%" .. PD .. "<r>\n")
    expect(c).toContain("\n" .. E .. "<173,216,230:16,16,22> frost" .. string.rep(" ", 11) .. "<173,216,230:16,16,22>   500" .. GR .. "  31%" .. PD .. "<r>\n")
    expect(c).toContain("\n" .. E .. "<205,92,92:16,16,22> zzzz" .. string.rep(" ", 12) .. "<205,92,92:16,16,22>   100" .. GR .. "   6%" .. PD .. "<r>\n")
  end)

  it("a game type word with a subtype is matched by its subtype: physical cutting is light_pink", function()
    resetCalls(); load(true); world()
    taken()
    bashStats_incomingRanked = function() return { {"physical cutting", 1600} } end
    draw()
    expect(stream("decho")).toContain("\n" .. E .. "<255,182,193:16,16,22> physical cutting<255,182,193:16,16,22>    2k" .. GR .. " 100%" .. PD .. "<r>\n")
  end)

  -- modelled on the order of the table: a word that holds two keys takes the first in the table (fire before cold)
  it("the first key in the table wins when a word holds two", function()
    resetCalls(); load(true); world()
    taken()
    bashStats_incomingRanked = function() return { {"cold fire", 1600} } end
    draw()
    expect(stream("decho")).toContain("\n" .. E .. "<178,34,34:16,16,22> cold fire       <178,34,34:16,16,22>    2k" .. GR .. " 100%" .. PD .. "<r>\n")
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

describe("Limb Counter window: the WADE section (2026-12-11)", function()
  -- The game's WADE STATUS of 2026-12-11 12:28 (the maintainer's screenshot): ripple 22, lives 3, rerolls 2,
  -- stilled 48 hours, effects Prey, Mindworm, Iceproof.
  local function wadeWorld(run, affixes)
    world()
    ataxiaBasher.inMnemosyne = true
    ataxia.mnemosyne = { run = run }
    ataxiaTemp.mnemAffixes = affixes
    dofile(MNEM .. "014_Boon_Advisor.lua") -- use the real shared damage-type map
  end
  local function text() return (stream("decho"):gsub("<[%d,:]+>", ""):gsub("<r>", "")) end

  it("shows ripple, lives, rerolls, stilled time and each effect of the ripple, sorted", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 22, lives = 3, rerolls = 2, stilled = { raw = "48 hours", secs = 172800 } },
      { Prey = "All denizens are trackers.", Mindworm = "x", Iceproof = "y" })
    draw()
    local t = text()
    expect(t).toContain(" WADE")
    expect(t).toContain("ripple 22 ")
    expect(t).toContain(" Ripple        22")
    expect(t).toContain(" Lives          3")
    expect(t).toContain(" Rerolls        2")
    expect(t).toContain(" Stilled 48 hours  left")
    expect(t).toContain(" EFFECTS")
    local i, m, p = t:find(" Iceproof", 1, true), t:find(" Mindworm", 1, true), t:find(" Prey", 1, true)
    expect(i ~= nil and m ~= nil and p ~= nil and i < m and m < p).toBeTrue()
  end)

  it("the last life says LAST in DANGER text", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 40, lives = 1, rerolls = 0 }, {})
    draw()
    expect(stream("decho"):find("<255,96,96:%d+,%d+,%d+>  LAST") ~= nil).toBeTrue() -- the LAST cell itself is DANGER
    expect(text()).toContain(" Lives          1  LAST")
  end)

  it("a figure the game has not sent shows ?, and no effects say so", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 3 }, {})
    draw()
    local t = text()
    expect(t).toContain(" Lives          ?")
    expect(t).toContain(" Rerolls        ?")
    expect(t).toContain(" Stilled        ?  left")
    expect(t).toContain(" none seen yet")
  end)

  it("ripple 0 (the reset value) shows ?, an empty stilled text shows ?, a bad affix store draws no error", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 0, lives = 3, stilled = { raw = "" } }, true)
    draw()
    local t = text()
    expect(t).toContain(" Ripple         ?")
    expect(t).toContain("ripple ? ")
    expect(t).toContain(" Stilled        ?  left")
    expect(t).toContain(" EFFECTS")
  end)

  it("the WADE and EFFECTS heads have violet and teal hues", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 22, lives = 3, rerolls = 2 }, { Prey = "All denizens are trackers and will chase should you flee." })
    draw()
    local d = stream("decho")
    expect(d).toContain("<255,255,255:150,90,220> <255,255,255:65,30,100> WADE")
    expect(d).toContain("<255,255,255:60,170,190> <255,255,255:20,75,85> EFFECTS")
  end)

  it("an effect shows the game's sentence wrapped, and what our code does (without file notes)", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 22, lives = 3 }, { Prey = "All denizens are trackers and will chase should you flee." })
    ataxia.mnemosyne.AFFIX_REGISTRY = { Prey = { does = "no ground retreat unless Roll Hide cancels it (009 S._retreatBlock)" } }
    tarc._effUs = nil
    draw()
    local t = text()
    expect(t).toContain(" Prey")
    expect(t).toContain("   All denizens are trackers ") -- 28 columns at a 32-column panel
    expect(t:find("trackers and", 1, true)).toBeNil()
    expect(t).toContain("   and will chase should you")
    expect(t).toContain("   flee.")
    expect(t).toContain("   us: no ground retreat unless")
    expect(t).toContain("       Roll Hide cancels it")
    expect(t:find("S._retreatBlock", 1, true)).toBeNil()
  end)

  it("long words keep every slice and tail in game and us rows at minimum width", function()
    resetCalls(); load(true)
    -- Synthetic layout text, not a game sentence: 41-character word, longer than two 20-column lines.
    wadeWorld({ ripple = 22 }, { Layout = "lead abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNO tail" })
    ataxia.mnemosyne.AFFIX_REGISTRY = { Layout = { does = "lead abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNO tail" } }
    getColumnCount = function() return 24 end
    draw()
    local t = text()
    expect(t).toContain("    lead                \n")
    expect(t).toContain("    abcdefghijklmnopqrst\n")
    expect(t).toContain("    uvwxyzABCDEFGHIJKLMN\n")
    expect(t).toContain("    O tail              \n")
    expect(t).toContain("    us: lead            \n")
    expect(t).toContain("        abcdefghijklmnop\n")
    expect(t).toContain("        qrstuvwxyzABCDEF\n")
    expect(t).toContain("        GHIJKLMNO tail  \n")
  end)

  it("all eight captured damage-cut sentences use the canonical measured type", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 34 }, {})
    -- Verbatim sentences from kb/raw/live/2026-11-23_mnemosyne-affix-library.txt:8,19,21,22,26,34,41,43.
    local cases = {
      { "Blank Mind", "All psychic damage you deal is reduced by 33%.", "Psychic", "psychic is 80% of our damage: about 26% less damage" },
      { "Expansive Lungs", "All asphyxiation damage you deal is reduced by 33%.", "Asphyxiation", "asphyxiation is 80% of our damage: about 26% less damage" },
      { "Fireproof", "All fire damage you deal is reduced by 33%.", "Fire", "fire is 80% of our damage: about 26% less damage" },
      { "Grounded", "All electric damage you deal is reduced by 33%.", "Electric", "electric is 80% of our damage: about 26% less damage" },
      { "Iceproof", "All cold damage you deal is reduced by 33%.", "Cold", "cold is 80% of our damage: about 26% less damage" },
      { "Null Magic", "All magic damage you deal is reduced by 33%.", "Magical", "magic is 80% of our damage: about 26% less damage" },
      { "Snakeblood", "All poison damage you deal is reduced by 33%.", "Poison", "poison is 80% of our damage: about 26% less damage" },
      { "Steel Skin", "All physical damage dealt is reduced by 33%.", "Physical", "physical is 80% of our damage: about 26% less damage" },
    }
    for _, case in ipairs(cases) do
      ataxia.mnemosyne.dealtShares = function() return { [case[3]] = 0.8 } end
      expect(tarc.effectUs(case[1], case[2])).toBe(case[4])
    end
  end)

  it("damage aliases and filler variants share the advisor map; unknown types never claim zero", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 34 }, {})
    ataxia.mnemosyne.dealtShares = function() return { Magical = 0.5, Electric = 0.2, Physical = 0.3 } end
    -- Modelled on the affix library above; these alias/no-filler variants are not captured game lines.
    expect(tarc.effectUs("Alias", "All magical damage is reduced by 33%.")).toBe(
      "magical is 50% of our damage: about 17% less damage")
    expect(tarc.effectUs("Alias", "All electricity damage dealt is reduced by 33%.")).toBe(
      "electricity is 20% of our damage: about 7% less damage")
    expect(tarc.effectUs("Alias", "All cutting damage you deal is reduced by 33%.")).toBe(
      "cutting is 30% of our damage: about 10% less damage")
    expect(tarc.effectUs("Alias", "All blunt damage you deal is reduced by 33%.")).toBe(
      "blunt is 30% of our damage: about 10% less damage")
    expect(tarc.effectUs("Unknown", "All mystery damage you deal is reduced by 33%.")).toBe(
      "mystery dealt -33%; type not in our damage mix")
  end)

  it("only the eight typed cuts in the captured affix library ask for damage shares", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 34 }, {})
    local queries = 0
    ataxia.mnemosyne.dealtShares = function() queries = queries + 1; return { Magical = 0.8 } end
    for line in io.lines("kb/raw/live/2026-11-23_mnemosyne-affix-library.txt") do
      local name, sentence = line:match("^([^:]+): (.+)$")
      if name then tarc.effectUs(name, sentence) end
    end
    expect(queries).toBe(8)
  end)

  it("damage shares receive the current class and ripple", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 34 }, {})
    gmcp.Char.Status.class = "Serpent"
    local gotClass, gotRipple
    ataxia.mnemosyne.dealtShares = function(class, ripple)
      gotClass, gotRipple = class, ripple
      return { Magical = 0.8 }
    end
    tarc.effectUs("Null Magic", "All magic damage you deal is reduced by 33%.")
    expect(gotClass).toBe("Serpent")
    expect(gotRipple).toBe(34)
  end)

  it("measured effects reuse cache hits and evict old ripple, class and run entries", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 1 }, {})
    local queries = 0
    ataxia.mnemosyne.dealtShares = function() queries = queries + 1; return { Magical = 0.8 } end
    local function effect() return tarc.effectUs("Null Magic", "All magic damage you deal is reduced by 33%.") end
    for ripple = 1, 100 do
      ataxia.mnemosyne.run.ripple = ripple
      expect(effect()).toBe("magic is 80% of our damage: about 26% less damage")
      expect(effect()).toBe("magic is 80% of our damage: about 26% less damage")
      expect(queries).toBe(ripple)
    end
    local entries = 0
    for _ in pairs(tarc._effUs) do entries = entries + 1 end
    expect(entries).toBe(1)
    gmcp.Char.Status.class = "Serpent"
    effect(); effect()
    expect(queries).toBe(101)
    ataxia.mnemosyne.run = { ripple = 100 }
    effect(); effect()
    expect(queries).toBe(102)
    entries = 0
    for _ in pairs(tarc._effUs) do entries = entries + 1 end
    expect(entries).toBe(1)
  end)

  it("unmeasured, missing and failed providers are retried on the same ripple", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 34 }, {})
    local M = ataxia.mnemosyne
    local function effect() return tarc.effectUs("Null Magic", "All magic damage you deal is reduced by 33%.") end
    M.dealtShares = nil
    expect(effect()).toBe("magic dealt -33%; our damage mix is not measured yet")
    M.dealtShares = function() return nil end
    expect(effect()).toBe("magic dealt -33%; our damage mix is not measured yet")
    M.dealtShares = function() error("mix unavailable") end
    expect(effect()).toBe("magic dealt -33%; our damage mix is not measured yet")
    local queries = 0
    M.dealtShares = function() queries = queries + 1; return { Magical = 0.8 } end
    expect(effect()).toBe("magic is 80% of our damage: about 26% less damage")
    effect()
    expect(queries).toBe(1)
  end)

  it("a late damage-type mapping is retried without showing a false zero", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 34 }, {})
    local M = ataxia.mnemosyne
    local types = M.DEALT_TYPES
    M.DEALT_TYPES = nil
    M.dealtShares = function() return { Magical = 0.8 } end
    expect(tarc.effectUs("Null Magic", "All magic damage you deal is reduced by 33%.")).toBe(
      "magic dealt -33%; type not in our damage mix")
    M.DEALT_TYPES = types
    expect(tarc.effectUs("Null Magic", "All magic damage you deal is reduced by 33%.")).toBe(
      "magic is 80% of our damage: about 26% less damage")
  end)

  it("Famine keeps its player-facing handling and removes every internal file note", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 34 }, {})
    dofile(MNEM .. "017_Affix_Registry.lua")
    expect(tarc.effectUs("Famine", "")).toBe("food top-up on a kill: a corpse while Obligate Carnivore is held, never the horn; the horn without the boon; and a STAT hunger check every 40 s of damage taken in the tower; the sip clocks of the hit and run and the kite wait 1.25 x; sips and potash count 0.8")
  end)

  it("direct effect calls tolerate malformed run, registry, rows and class values", function()
    resetCalls(); load(true)
    wadeWorld(true, {})
    local M = ataxia.mnemosyne
    M.AFFIX_REGISTRY = true
    expect(tarc.effectUs("Prey", "x")).toBe("no special handling in our code")
    M.AFFIX_REGISTRY = { Prey = true }
    expect(tarc.effectUs("Prey", "y")).toBe("no special handling in our code")
    M.AFFIX_REGISTRY = { Prey = { does = true } }
    expect(tarc.effectUs("Prey", "z")).toBe("no special handling in our code")
    local gotClass, gotRipple
    M.dealtShares = function(class, ripple) gotClass, gotRipple = class, ripple; return { Magical = 0.8 } end
    gmcp.Char.Status.class = 42
    expect(tarc.effectUs("Null Magic", "All magic damage you deal is reduced by 33%.")).toBe(
      "magic is 80% of our damage: about 26% less damage")
    expect(gotClass).toBe("42")
    expect(gotRipple).toBeNil()
    gmcp.Char.Status.class = {}
    expect(tarc.effectUs("Null Magic", "All magic damage you deal is reduced by 33%.")).toBe(
      "magic is 80% of our damage: about 26% less damage")
    expect(type(gotClass)).toBe("string")
  end)

  it("a damage cut says the type's share of our damage and the loss", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 34, lives = 3 }, { Fireproof = "All fire damage you deal is reduced by 33%.",
      Snakeblood = "All poison damage you deal is reduced by 33%." })
    gmcp.Char.Status.class = "Serpent"
    ataxia.mnemosyne.dealtShares = function() return { Poison = 0.59, Physical = 0.28, Psychic = 0.04 } end
    tarc._effUs = nil
    local fire = tarc.effectUs("Fireproof", "All fire damage you deal is reduced by 33%.")
    local poison = tarc.effectUs("Snakeblood", "All poison damage you deal is reduced by 33%.")
    expect(fire).toBe("fire is 0% of our damage: no loss")
    expect(poison).toBe("poison is 59% of our damage: about 19% less damage")
    ataxia.mnemosyne.dealtShares = function() return nil end
    tarc._effUs = nil
    expect(tarc.effectUs("Fireproof", "All fire damage you deal is reduced by 33%.")).toBe(
      "fire dealt -33%; our damage mix is not measured yet")
  end)

  it("an effect with no registry row says so", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 5 }, {})
    ataxia.mnemosyne.AFFIX_REGISTRY = {}
    tarc._effUs = nil
    expect(tarc.effectUs("Tundral", "All locations shall labour beneath undying frost.")).toBe("no special handling in our code")
  end)

  it("outside the tower there is no WADE section", function()
    resetCalls(); load(true)
    wadeWorld({ ripple = 22, lives = 3 }, { Prey = "x" })
    ataxiaBasher.inMnemosyne = false
    draw()
    expect(text():find(" WADE", 1, true)).toBeNil()
    local rows, why = tarc.wadeRows()
    expect(rows).toBeNil()
    expect(why).toBe("not in the tower")
  end)

  it("the WADE STATUS Rerolls row sets M.run.rerolls (trigger 123)", function()
    ataxia = { mnemosyne = { run = {} } }
    local M = ataxia.mnemosyne
    matches = { "Rerolls:   2", "Rerolls", "2" }
    ataxiaWades = nil
    dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/123_Wade_Difficulty.lua")
    expect(M.run.rerolls).toBe(2)
    matches = nil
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
