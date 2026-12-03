-- test_magi_cast_highlights.lua -- the Magi's stormhammer and staffcast lines are highlighted and
-- echoed (v4.7.532, user 2026-11-28: "highlight and echo stormhammer so it is noticeable. Same with
-- all staffcast lines"). The staffcast echo was removed in v4.7.534 (user: "You can remove this echo."); the
-- staffcast tests assert the paint and no echo.
--
-- Lines: our own client, kb/raw/live/stormhammer_denizens_2026-11-28.txt and
-- kb/raw/live/staffcast_denizen_2026-11-28.txt. A stormhammer line is ~196 characters, so the server
-- wraps it (119 columns here) and the target names fall on later rows: the lines go through the REAL
-- patterns (022, 023, 024, 013) row by row, and the line triggers they ask for are fed the next rows.
-- One shared Lua state: every global is restored at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local TL = dofile("src_new/tests/trigger_lib.lua")
local DIR = "src_new/triggers/levi_ataxia/for_levi/leviticus/magi_offense_tracking/"
local F022, F023, F024, F013 = DIR .. "022_Stormhammer_Cast.lua", DIR .. "023_Staffcast_Horripilation_Cast.lua",
  DIR .. "024_Staffcast_Highlight.lua", DIR .. "013_Staffcast_Freeze.lua"

local CAST = "The sky above grows dark as you call upon powerful magics. Raising your hands balefully, you cause lightning bolts, the hammer of the storm, to shoot from your hands and slam into a horkval drone."
local RIC = "The bolts ricochet off and slam into a horkval guard."
local STAFF = "You point a primordial staff at a horkval guard and he screams in pain as his skin begins to freeze and crack."
local STAFF_LONG = "You point an exquisite Mhaldorian staff of sterling silver at a carnivorous lycopod, and he screams in pain as his skin begins to freeze and crack."
local STAFF_PVP = "You point an exquisite Mhaldorian staff of sterling silver at Kalys, and cause a bolt of lightning to cascade out and roar screaming into him."

local function body(file)
  local fh = assert(io.open(file, "r"))
  local src = fh:read("*a"); fh:close()
  return assert((loadstring or load)(assert(src:match("%]%]%-%-\r?\n(.*)$"), "no header: " .. file), file))
end

-- Recorders for everything the triggers touch.
local kite, echoes, paints, tails = {}, {}, {}, {}
local fmt = {}
ataxia = { mnemosyne = { magiKite = { onCast = function(k) kite[#kite + 1] = k end } } }
ataxiaEcho = function(m) echoes[#echoes + 1] = tostring(m) end
selectString = function(s) paints[#paints + 1] = s; return 0 end
fg = function(c) fmt.fg = c end
bg = function(c) fmt.bg = c end
setBold = function() end
deselect = function() end
resetFormat = function() end
tempLineTrigger = function(from, n, fn) tails[#tails + 1] = { n = n, fn = fn }; return #tails end

local files = { F022, F023, F024 }
local function reset()
  kite, echoes, paints, tails, fmt = {}, {}, {}, {}, {}
  require("mock_mudlet").active_timers = {}
end

-- Deliver one game line wrapped at 119: a row that matches a trigger runs it; any other row goes to the
-- line triggers that are still waiting (as Mudlet does).
local function deliver(text)
  for _, row in ipairs(TL.wrap(text, 119)) do
    line = row
    local fired = false
    for _, f in ipairs(files) do
      if TL.anyMatches(TL.patterns(f), row) then body(f)(); fired = true end
    end
    if not fired then
      for _, t in ipairs(tails) do
        if t.n > 0 then t.n = t.n - 1; t.fn() end
      end
    end
  end
end
local function settle() require("mock_mudlet").fire_timers() end
local function count(t, v) local n = 0 for _, x in ipairs(t) do if x == v then n = n + 1 end end return n end

local ok, err = pcall(function()

describe("stormhammer, three denizens", function()
  it("the cast line, with the first ricochet on its row and one on its own line, lists all three", function()
    reset()
    deliver(CAST .. " " .. RIC)
    deliver(RIC)
    settle()
    expect(#echoes).toBe(1)
    expect(echoes[1]).toBe("<< STORMHAMMER: horkval drone, horkval guard, horkval guard >>")
  end)
  it("paints the cast row and the rows that carry the targets, blue background", function()
    reset()
    deliver(CAST .. " " .. RIC)
    deliver(RIC)
    expect(#paints >= 3).toBe(true)
    expect(fmt.bg).toBe("blue")
    expect(fmt.fg).toBe("white")
  end)
  it("one target: a single name", function()
    reset()
    deliver(CAST)
    settle()
    expect(echoes[1]).toBe("<< STORMHAMMER: horkval drone >>")
  end)
  it("still calls the Magi kite exactly once per cast", function()
    reset()
    deliver(CAST .. " " .. RIC)
    deliver(RIC)
    expect(#kite).toBe(1)
    expect(kite[1]).toBe("stormhammer")
  end)
  it("the ricochet line alone starts nothing", function()
    reset()
    line = RIC
    expect(TL.anyMatches(TL.patterns(F022), RIC)).toBe(false)
    expect(TL.anyMatches(TL.patterns(F024), RIC)).toBe(false)
  end)
  it("a text outside a cast is not collected: the next game line stays unpainted", function()
    reset()
    deliver(CAST)
    local n = #paints
    deliver("You have recovered equilibrium.")
    expect(#paints).toBe(n)
  end)
end)

describe("staffcast", function()
  it("the denizen line is painted and NO echo is made (echo removed v4.7.534)", function()
    reset()
    deliver(STAFF)
    settle()
    expect(#echoes).toBe(0)
    expect(fmt.bg).toBe("cyan")
  end)
  it("023 (the kite) and 024 both match it; the kite runs, nothing is echoed", function()
    reset()
    deliver(STAFF)
    settle()
    expect(#kite).toBe(1)
    expect(kite[1]).toBe("staffcast")
    expect(#echoes).toBe(0)
  end)
  it("a long staff and denizen name wraps before the result words: painted, no echo", function()
    reset()
    deliver(STAFF_LONG)
    settle()
    expect(#echoes).toBe(0)
    expect(fmt.bg).toBe("cyan")
  end)
  it("the PvP lightning line (012's) is painted too, makes no echo and does not start the kite", function()
    reset()
    deliver(STAFF_PVP)
    settle()
    expect(#echoes).toBe(0)
    expect(fmt.bg).toBe("cyan")
    expect(#kite).toBe(0)
  end)
  it("a staff line of an unknown spell is painted and makes no echo", function()
    reset()
    deliver("You point a primordial staff at a horkval guard and a strange thing happens.")
    settle()
    expect(#echoes).toBe(0)
    expect(fmt.bg).toBe("cyan")
  end)
  it("the scintilla line opens with 'As you point' and is painted (user line 2026-11-29)", function()
    expect(TL.anyMatches(TL.patterns(F024), "As you point a primordial staff at an Arcadian archer, a scintilla of bright, burning light shoots out, striking him with focused elemental power.")).toBe(true)
  end)

  it("the Master of Four proc line matches its trigger (032, user line 2026-11-29)", function()
    local F032 = DIR .. "032_Master_Of_Four_Proc.lua"
    expect(TL.anyMatches(TL.patterns(F032), "The elements converge around you in a flawless display of arcane supremacy, annihilating all that stand near")).toBe(true)
    expect(TL.anyMatches(TL.patterns(F032), "The strength of earth is at your command.")).toBe(false)
  end)

  it("both elemental surge lines are painted to their end, and the next line is not (038, user 2026-12-03)", function()
    local HOWL = "A blazing ashbeast lets out a terrible howl as a wave of consuming flame surges outward from it to devour the hated foe."
    local ROAR = "Kkractle's flames roar with violent abandon, ravaging the surroundings without mercy in a holocaustic inferno of Elemental Fire."
    local saved = files
    files = { DIR .. "038_Elemental_Surge_Highlight.lua" }
    local okS, errS = pcall(function()
      reset()
      deliver(HOWL); deliver(ROAR)
      expect(table.concat(paints, " ")).toBe(HOWL .. " " .. ROAR)
      expect(#paints).toBe(4)
      expect(fmt.bg).toBe("firebrick")
      deliver("The coalescence of power suffusing you empowers your blow.")
      expect(#paints).toBe(4)
      expect(#echoes).toBe(0)
    end)
    files = saved
    if not okS then error(errS, 0) end
  end)

  it("other 'You point' lines are not staffcasts", function()
    expect(TL.anyMatches(TL.patterns(F024), "You point an imperious finger at an avid junior detective and blood begins to flow from his pores.")).toBe(false)
    expect(TL.anyMatches(TL.patterns(F024), "You point at Kalys and your daegger flies towards him.")).toBe(false)
  end)
  it("013 (PvP, one-word target) does not match the denizen line, so it cannot double-act", function()
    expect(TL.anyMatches(TL.patterns(F013), STAFF)).toBe(false)
    expect(TL.anyMatches(TL.patterns(F013), "You point an exquisite Mhaldorian staff of sterling silver at Kalys and he screams in pain as his skin begins to freeze and crack.")).toBe(true)
  end)
end)

-- 2026-11-29 (user): the reflection cast, the Hot Springs heal and the Miracle cure lines are
-- painted. Lines CAPTURED (kb/raw/live/bloodboil_miracle_hot_springs_2026-11-29.txt,
-- reflection_greater_elemental_2026-11-29.txt); the heal line is INFERRED to be the heal.
describe("reflection, Hot Springs heal and Miracle lines", function()
  local F025, F033, F034 = DIR .. "025_Reflection_Cast.lua", DIR .. "033_Hot_Springs_Heal.lua", DIR .. "034_Miracle_Cure.lua"
  local REFL = "You cast a spell of reflection over yourself."
  local HEAL = "Warmth floods your veins, lifting the pain that plagues you in body and mind."
  local MIRACLE = "As if by miracle, you lift another affliction from yourself."
  local function paintOf(file, text)
    reset()
    ataxiaTemp = ataxiaTemp or {}
    expect(TL.anyMatches(TL.patterns(file), text)).toBe(true)
    line = text
    body(file)()
    return fmt.bg, #paints
  end
  it("the patterns match the captured lines and nothing near them", function()
    expect(TL.anyMatches(TL.patterns(F025), REFL)).toBe(true)
    expect(TL.anyMatches(TL.patterns(F025), "You cast a spell of reflection over yourself, again.")).toBe(false)
    expect(TL.anyMatches(TL.patterns(F033), HEAL)).toBe(true)
    expect(TL.anyMatches(TL.patterns(F033), "Warmth floods your veins.")).toBe(false)
    expect(TL.anyMatches(TL.patterns(F034), MIRACLE)).toBe(true)
    expect(TL.anyMatches(TL.patterns(F034), "As if by chance, you lift another affliction from yourself.")).toBe(false)
  end)
  it("each is painted, in its own colour", function()
    local b1, n1 = paintOf(F025, REFL)
    expect(b1).toBe("gold"); expect(n1).toBe(1)
    local b2, n2 = paintOf(F033, HEAL)
    expect(b2).toBe("spring_green"); expect(n2).toBe(1)
    local b3, n3 = paintOf(F034, MIRACLE)
    expect(b3).toBe("hot_pink"); expect(n3).toBe(1)
  end)
  it("a destroyed reflection is painted: both lines, and the wink-out line (041, 026; user 2026-12-03)", function()
    local F041, F026 = DIR .. "041_Reflection_Destroyed.lua", DIR .. "026_Reflections_Wink_Out.lua"
    for _, c in ipairs({ { F041, "One of your reflections has been destroyed! You have 0 left." },
      { F041, "Chief Inspector Wavel El-Mellon Cloussoi the Third rages, seeing his attack fall on your reflection." },
      { F026, "All your reflections wink out of existence!" } }) do
      local b, n = paintOf(c[1], c[2])
      expect(b).toBe("magenta"); expect(n).toBe(1)
    end
    expect(TL.anyMatches(TL.patterns(F041), REFL)).toBe(false)
  end)
  it("the heal line stamps the clock; the others stamp nothing", function()
    ataxiaTemp = {}
    paintOf(F033, HEAL)
    expect(type(ataxiaTemp.hotSpringsHealAt)).toBe("number")
    ataxiaTemp = {}
    paintOf(F034, MIRACLE); paintOf(F025, REFL)
    expect(ataxiaTemp.hotSpringsHealAt).toBeNil()
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
