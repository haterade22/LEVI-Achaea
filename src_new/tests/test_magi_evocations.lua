-- test_magi_evocations.lua -- Evocation of Earth (quake) and Master of Four (simultaneity) in the
-- Magi bashing round (basher/002 ataxiaBasher_magiQuake, ataxiaBasher_magiMasterOfFour).
-- Clocks are stamped on the game's cast lines: 012_Fortify (simultaneity) and
-- magi_offense_tracking/021 (quake), run through their REAL patterns. One shared Lua state:
-- every global is restored at the end.
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end
-- The five Evocation lines are painted (fg, deselect: not in mock_mudlet); the restore at the end takes these away again.
fg = function() end
deselect = function() end

local TL = dofile("src_new/tests/trigger_lib.lua")
local LEV = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local QUAKE_FILE, FORT_FILE = LEV .. "magi_offense_tracking/021_Quake_Cast.lua", LEV .. "general/012_Fortify.lua"
local QUAKE_LINE = "Calling upon Garash, you summon a quake to sunder the ground beneath your feet."
local PROC_FILE = LEV .. "magi_offense_tracking/027_Evocation_Earth_Proc.lua"
local PROC_LINE = "Elemental Earth manifests in a seismic wave of Garash's wrath, stunning all around you."
local WPROC_FILE = LEV .. "magi_offense_tracking/029_Evocation_Water_Proc.lua"
local FCAST_FILE = LEV .. "magi_offense_tracking/030_Flood_Cast.lua"
local WPROC_LINE = "Elemental Water manifests in a rushing flood of Lisaera's wrath, chilling all around you."
local FCAST_LINE = "[System]: Running queued eqbal command: FREESTAND STAND;;CAST FLOOD"
local APROC_FILE = LEV .. "magi_offense_tracking/035_Evocation_Air_Proc.lua"
local GCAST_FILE = LEV .. "magi_offense_tracking/036_Gust_Cast.lua"
local APROC_LINE = "Elemental Air manifests in a rushing gale of Sartan's wrath, cutting all around you."
local GCAST_LINE = "[System]: Running queued eqbal command: FREESTAND STAND;;CAST GUST"
local SIM_LINE = "You forge a channel through to the elemental skein of the universe."

local clock = 1000000
getEpoch = function() return clock end
target = "manticore"
ataxia = { settings = { separator = ";", sipping = { manause = 30 } },
           vitals = { mp = 10000, maxmp = 10000 }, defences = {} }
ataxiaBasher = { shielded = false }
ataxiaTemp = {}
local denizens = 0
ataxia.mnemosyne = { _denizenCount = function() return denizens end }
local sent = {}
send = function(c) sent[#sent + 1] = c end
function ataxiaBasher_assembleBattlerage() return "BRAGE" end

local loadErr
local okLoad, errLoad = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/basher/002_Class_Bashing.lua")
if not okLoad then loadErr = tostring(errLoad) end
ataxiaBasher_stormhammer = function() end
ataxiaBasher_magiStormPrep = function() end
ataxiaBasher_magiShouldBloodboil = function() return false end

local function body(file)
  local fh = assert(io.open(file, "r"))
  local src = fh:read("*a"); fh:close()
  return assert((loadstring or load)(assert(src:match("%]%]%-%-\r?\n(.*)$"), "no header: " .. file), file))
end
local function deliver(file, line)
  if TL.anyMatches(TL.patterns(file), line) then body(file)(); return true end
  return false
end
local function has(s, part) return s:find(part, 1, true) ~= nil end
local function world(n)
  clock = 1000000
  mnemEvocationEarth, mnemMasterOfFour, mnemEvocationFire, mnemEvocationWater = true, true, false, false
  mnemEvocationAir = false
  mnemWintersHeart, magiKkractle = false, false
  denizens = n
  ataxiaBasher = { shielded = false }
  ataxiaTemp = {}
  ataxia.vitals.mp, ataxia.vitals.maxmp = 10000, 10000
  sent = {}
end

local ok, err = pcall(function()
if loadErr then error(loadErr, 0) end

describe("Evocation of Earth: quake", function()
  it("no flag, one denizen, shielded -> none; two -> cast quake", function()
    world(2); mnemEvocationEarth = false
    expect(ataxiaBasher_magiQuake(";")).toBe("")
    world(1)
    expect(ataxiaBasher_magiQuake(";")).toBe("")
    world(3); ataxiaBasher.shielded = true
    expect(ataxiaBasher_magiQuake(";")).toBe("")
    world(2); mnemMasterOfFour = false
    expect(ataxiaBasher_magiQuake(";")).toBe("cast quake;")
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast quake")
  end)
  it("proc 10 s ago -> none; 31 s ago -> quake (clock is the PROC line, trigger 027)", function()
    world(2)
    expect(deliver(PROC_FILE, PROC_LINE)).toBe(true)
    expect(ataxiaTemp.evocationEarthAt).toBe(clock)
    clock = clock + 10
    expect(ataxiaBasher_magiQuake(";")).toBe("")
    clock = clock + 21
    expect(ataxiaBasher_magiQuake(";")).toBe("cast quake;")
  end)
  it("the cast line alone does not start the 30 s clock; the proc does", function()
    world(2)
    expect(deliver(QUAKE_FILE, QUAKE_LINE)).toBe(true)
    expect(ataxiaTemp.quakeCastAt).toBe(clock)
    expect(ataxiaTemp.evocationEarthAt).toBe(nil)
    clock = clock + 11   -- past the no-proc hold, no proc ever seen
    expect(ataxiaBasher_magiQuake(";")).toBe("cast quake;")
  end)
  it("NO-PROC HOLD: a cast after the last proc, no proc -> none for 10 s, then recast", function()
    world(2)
    deliver(PROC_FILE, PROC_LINE)
    clock = clock + 31
    expect(ataxiaBasher_magiQuake(";")).toBe("cast quake;")
    deliver(QUAKE_FILE, QUAKE_LINE)   -- cast, and no proc line follows
    clock = clock + 5
    expect(ataxiaBasher_magiQuake(";")).toBe("")
    clock = clock + 6
    expect(ataxiaBasher_magiQuake(";")).toBe("cast quake;")
    -- a proc after the cast ends the hold and restarts 30 s
    deliver(PROC_FILE, PROC_LINE)
    clock = clock + 29
    expect(ataxiaBasher_magiQuake(";")).toBe("")
  end)
  it("the proc line fires only the 027 pattern", function()
    expect(TL.anyMatches(TL.patterns(PROC_FILE), PROC_LINE)).toBe(true)
    expect(TL.anyMatches(TL.patterns(PROC_FILE), QUAKE_LINE)).toBe(false)
    expect(TL.anyMatches(TL.patterns(QUAKE_FILE), PROC_LINE)).toBe(false)
  end)
  it("the real line fires only the quake pattern", function()
    expect(TL.anyMatches(TL.patterns(QUAKE_FILE), SIM_LINE)).toBe(false)
    expect(TL.anyMatches(TL.patterns(QUAKE_FILE), "The water flooding the location rapidly drains away into the cracks in the ground.")).toBe(false)
  end)
end)

describe("Evocation of Water: flood (cast and proc lines INFERRED)", function()
  local function flood() return ataxiaBasher_magiFlood(";") end
  it("no boon, one denizen, shield -> none; two -> cast flood", function()
    world(2)
    expect(flood()).toBe("")
    world(1); mnemEvocationWater = true
    expect(flood()).toBe("")
    world(3); mnemEvocationWater = true; ataxiaBasher.shielded = true
    expect(flood()).toBe("")
    world(2); mnemEvocationWater = true; mnemEvocationEarth, mnemMasterOfFour = false, false
    expect(flood()).toBe("cast flood;")
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast flood")
  end)
  it("the crowd line is ataxiaBasher.floodAt", function()
    world(2); mnemEvocationWater = true; ataxiaBasher.floodAt = 3
    expect(flood()).toBe("")
    denizens = 3
    expect(flood()).toBe("cast flood;")
  end)
  it("proc clock: 10 s ago -> none, 31 s ago -> flood (real trigger 029)", function()
    world(2); mnemEvocationWater = true
    expect(deliver(WPROC_FILE, WPROC_LINE)).toBe(true)
    expect(ataxiaTemp.evocationWaterAt).toBe(clock)
    clock = clock + 10
    expect(flood()).toBe("")
    clock = clock + 21
    expect(flood()).toBe("cast flood;")
  end)
  it("no-proc hold: cast after the last proc, no proc -> none for 10 s", function()
    world(2); mnemEvocationWater = true
    deliver(WPROC_FILE, WPROC_LINE)
    clock = clock + 31
    expect(flood()).toBe("cast flood;")
    deliver(FCAST_FILE, FCAST_LINE)
    expect(ataxiaTemp.floodCastAt).toBe(clock)
    clock = clock + 5
    expect(flood()).toBe("")
  end)
  it("no proc after a seen cast: hold to 30 s after the first pick, then a new attempt", function()
    world(2); mnemEvocationWater = true
    expect(flood()).toBe("cast flood;")      -- first pick at t=0
    clock = clock + 1
    deliver(FCAST_FILE, FCAST_LINE)          -- cast line at t=1, no proc follows
    clock = clock + 10                       -- t=11: past the 10 s hold
    expect(flood()).toBe("")
    clock = clock + 18                       -- t=29
    expect(flood()).toBe("")
    clock = clock + 2                        -- t=31
    expect(flood()).toBe("cast flood;")
  end)
  it("BACKSTOP: no line at all -> casts within 8 s, refuses after, new attempt after 30 s", function()
    world(2); mnemEvocationWater = true
    expect(flood()).toBe("cast flood;")
    expect(ataxiaTemp.floodFirstPickAt).toBe(clock)
    clock = clock + 8
    expect(flood()).toBe("cast flood;")      -- the rebuilt round still carries the cast
    clock = clock + 1
    expect(flood()).toBe("")
    expect(ataxiaTemp.floodFirstPickAt).toBe(clock - 9)
    clock = clock + 20                       -- t=29
    expect(flood()).toBe("")
    clock = clock + 1                        -- t=30
    expect(flood()).toBe("cast flood;")
    expect(ataxiaTemp.floodFirstPickAt).toBe(clock)
  end)
  it("BACKSTOP stays out of the way when the proc line arrives", function()
    world(2); mnemEvocationWater = true
    flood()
    clock = clock + 2
    deliver(WPROC_FILE, WPROC_LINE)
    clock = clock + 30                       -- t=32: 30 s after the proc
    expect(flood()).toBe("cast flood;")
    clock = clock + 9
    expect(flood()).toBe("")                 -- the new attempt has no line yet after 8 s
  end)
  it("ladder: flood after quake is refused, before the kite and deepfreeze", function()
    world(3); mnemEvocationWater = true; mnemWintersHeart = true; mnemMasterOfFour = false
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast quake")
    ataxiaTemp.evocationEarthAt = clock
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast flood")
    ataxiaTemp.evocationWaterAt = clock
    expect(has(ataxiaBasher_magiBashing(), "flood")).toBe(false)
    expect(has(ataxiaBasher_magiBashing(), "deepfreeze")).toBe(true)
  end)
  it("the real trigger patterns match their lines and nothing else", function()
    expect(TL.anyMatches(TL.patterns(WPROC_FILE), WPROC_LINE)).toBe(true)
    expect(TL.anyMatches(TL.patterns(WPROC_FILE), PROC_LINE)).toBe(false)
    expect(TL.anyMatches(TL.patterns(PROC_FILE), WPROC_LINE)).toBe(false)
    expect(TL.anyMatches(TL.patterns(FCAST_FILE), FCAST_LINE)).toBe(true)
    expect(TL.anyMatches(TL.patterns(FCAST_FILE), "[System]: Running queued eqbal command: CAST QUAKE")).toBe(false)
    expect(TL.anyMatches(TL.patterns(FCAST_FILE), "[System]: Running queued eqbal command: LVMOVE N")).toBe(false)
  end)
end)

describe("Evocation of Air: gust (cast and proc lines INFERRED)", function()
  local function gust() return ataxiaBasher_magiGust(";") end
  local function air() mnemEvocationAir = true end
  it("no boon, one denizen, shield -> none; two -> cast gust (room form, never `at`)", function()
    world(2)
    expect(gust()).toBe("")
    world(1); air()
    expect(gust()).toBe("")
    world(3); air(); ataxiaBasher.shielded = true
    expect(gust()).toBe("")
    world(2); air(); mnemEvocationEarth, mnemMasterOfFour = false, false
    expect(gust()).toBe("cast gust;")
    expect(has(gust(), " at ")).toBe(false)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast gust")
  end)
  it("the crowd line is ataxiaBasher.gustAt", function()
    world(2); air(); ataxiaBasher.gustAt = 3
    expect(gust()).toBe("")
    denizens = 3
    expect(gust()).toBe("cast gust;")
  end)
  it("proc clock: 10 s ago -> none, 31 s ago -> gust (real trigger 035)", function()
    world(2); air()
    expect(deliver(APROC_FILE, APROC_LINE)).toBe(true)
    expect(ataxiaTemp.evocationAirAt).toBe(clock)
    clock = clock + 10
    expect(gust()).toBe("")
    clock = clock + 21
    expect(gust()).toBe("cast gust;")
  end)
  it("no-proc hold: cast after the last proc, no proc -> none for 10 s", function()
    world(2); air()
    deliver(APROC_FILE, APROC_LINE)
    clock = clock + 31
    expect(gust()).toBe("cast gust;")
    deliver(GCAST_FILE, GCAST_LINE)
    expect(ataxiaTemp.gustCastAt).toBe(clock)
    clock = clock + 5
    expect(gust()).toBe("")
  end)
  it("no proc after a seen cast: hold to 30 s after the first pick, then a new attempt", function()
    world(2); air()
    expect(gust()).toBe("cast gust;")
    clock = clock + 1
    deliver(GCAST_FILE, GCAST_LINE)
    clock = clock + 10
    expect(gust()).toBe("")
    clock = clock + 18
    expect(gust()).toBe("")
    clock = clock + 2
    expect(gust()).toBe("cast gust;")
  end)
  it("BACKSTOP: no line at all -> casts within 8 s, refuses after, new attempt after 30 s", function()
    world(2); air()
    expect(gust()).toBe("cast gust;")
    expect(ataxiaTemp.gustFirstPickAt).toBe(clock)
    clock = clock + 8
    expect(gust()).toBe("cast gust;")
    clock = clock + 1
    expect(gust()).toBe("")
    expect(ataxiaTemp.gustFirstPickAt).toBe(clock - 9)
    clock = clock + 20
    expect(gust()).toBe("")
    clock = clock + 1
    expect(gust()).toBe("cast gust;")
    expect(ataxiaTemp.gustFirstPickAt).toBe(clock)
  end)
  it("BACKSTOP stays out of the way when the proc line arrives", function()
    world(2); air()
    gust()
    clock = clock + 2
    deliver(APROC_FILE, APROC_LINE)
    clock = clock + 30
    expect(gust()).toBe("cast gust;")
    clock = clock + 9
    expect(gust()).toBe("")
  end)
  it("ladder: gust after quake and flood, before the kite and deepfreeze", function()
    world(3); air(); mnemWintersHeart = true; mnemMasterOfFour = false; mnemEvocationWater = true
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast quake")
    ataxiaTemp.evocationEarthAt = clock
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast flood")
    ataxiaTemp.evocationWaterAt = clock
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast gust")
    ataxiaTemp.evocationAirAt = clock
    expect(has(ataxiaBasher_magiBashing(), "gust")).toBe(false)
    expect(has(ataxiaBasher_magiBashing(), "deepfreeze")).toBe(true)
  end)
  it("the real trigger patterns match their lines and nothing else", function()
    expect(TL.anyMatches(TL.patterns(APROC_FILE), APROC_LINE)).toBe(true)
    expect(TL.anyMatches(TL.patterns(APROC_FILE), WPROC_LINE)).toBe(false)
    expect(TL.anyMatches(TL.patterns(WPROC_FILE), APROC_LINE)).toBe(false)
    expect(TL.anyMatches(TL.patterns(PROC_FILE), APROC_LINE)).toBe(false)
    expect(TL.anyMatches(TL.patterns(GCAST_FILE), GCAST_LINE)).toBe(true)
    expect(TL.anyMatches(TL.patterns(GCAST_FILE), "[System]: Running queued eqbal command: CAST GUST")).toBe(true)
    expect(TL.anyMatches(TL.patterns(GCAST_FILE), "[System]: Running queued eqbal command: CAST GUST AT 123 NORTH")).toBe(false)
    expect(TL.anyMatches(TL.patterns(GCAST_FILE), FCAST_LINE)).toBe(false)
    expect(TL.anyMatches(TL.patterns(FCAST_FILE), GCAST_LINE)).toBe(false)
    expect(TL.anyMatches(TL.patterns(GCAST_FILE), "[System]: Running queued eqbal command: LVMOVE N")).toBe(false)
  end)
end)

describe("Master of Four: simultaneity", function()
  it("no flag, one denizen, shielded -> none; two -> simultaneity", function()
    world(2); mnemMasterOfFour = false
    expect(ataxiaBasher_magiMasterOfFour(";")).toBe("")
    world(1)
    expect(ataxiaBasher_magiMasterOfFour(";")).toBe("")
    world(3); ataxiaBasher.shielded = true
    expect(ataxiaBasher_magiMasterOfFour(";")).toBe("")
    world(2)
    expect(ataxiaBasher_magiMasterOfFour(";")).toBe("simultaneity;")
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;simultaneity")
  end)
  it("cast 10 s ago -> none; 31 s ago -> yes (stamped by the real 012_Fortify)", function()
    world(2)
    expect(deliver(FORT_FILE, SIM_LINE)).toBe(true)
    clock = clock + 10
    expect(ataxiaBasher_magiMasterOfFour(";")).toBe("")
    clock = clock + 21
    expect(ataxiaBasher_magiMasterOfFour(";")).toBe("simultaneity;")
  end)
  it("mana floor: 1000 mana may not take us below manause", function()
    world(2)
    ataxia.vitals.mp = 3999   -- 2999 left < 30% of 10000
    expect(ataxiaBasher_magiMasterOfFour(";")).toBe("")
    ataxia.vitals.mp = 4000
    expect(ataxiaBasher_magiMasterOfFour(";")).toBe("simultaneity;")
  end)
end)

describe("order and 012_Fortify", function()
  it("all three ready: simultaneity, then hellfumes, then quake", function()
    world(3); mnemEvocationFire = true
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;simultaneity")
    ataxiaTemp.simultaneityCastAt = clock
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast hellfumes")
    ataxiaTemp.evocationFireAt = clock
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;cast quake")
    ataxiaTemp.quakeCastAt = clock
    expect(has(ataxiaBasher_magiBashing(), "quake")).toBe(false)
  end)
  it("shielded: erode wins over all three", function()
    world(3); mnemEvocationFire = true; ataxiaBasher.shielded = true
    expect(has(ataxiaBasher_magiBashing(), "cast erode")).toBe(true)
  end)
  it("fortify and bind are skipped while autobash runs, sent otherwise", function()
    world(2); ataxiaBasher.enabled = true
    deliver(FORT_FILE, SIM_LINE)
    expect(#sent).toBe(0)
    expect(ataxia.defences.simultaneity).toBe(true)
    ataxiaBasher.enabled = false
    deliver(FORT_FILE, SIM_LINE)
    expect(sent[1]).toBe("queue add eqbal fortify all")
    expect(sent[2]).toBe("queue add eqbal bind all")
  end)
end)

-- HIGHLIGHTED LIKE THE OTHER AOE BOON PROCS (the maintainer, 2026-12-04: "This needs to be highlighted like the rest of the AOE
-- boons"). Each line through its REAL pattern and the REAL body of its trigger. Fire: kb/raw/live/hellfumes_evocation_2026-11-27.txt
-- row 14. Quake cast and Earth proc: kb/raw/live/evocation_earth_proc_2026-11-28.txt rows 3-4. Water and Air: modelled on those two
-- (no capture; WPROC_LINE and APROC_LINE above).
describe("the Evocation lines are painted chartreuse bold, as the other AoE boon procs", function()
  local FIRE_FILE = LEV .. "magi_offense_tracking/020_Evocation_Fire_Proc.lua"
  local FIRE_LINE = "Elemental Fire manifests in a searing plume of Kkractle's wrath, scorching all around you in deadly smoke."
  local CASES = { { QUAKE_FILE, QUAKE_LINE, "quakeCastAt" }, { PROC_FILE, PROC_LINE, "evocationEarthAt", "Evocation of Earth" },
                  { FIRE_FILE, FIRE_LINE, "evocationFireAt", "Evocation of Fire" }, { WPROC_FILE, WPROC_LINE, "evocationWaterAt" },
                  { APROC_FILE, APROC_LINE, "evocationAirAt" } }   -- Water and Air count no proc: their lines are INFERRED (020 R.PROC_UNCAPTURED)
  local NAMES = { "line", "selectString", "setBold", "fg", "deselect", "resetFormat", "ataxiaWades" }
  -- Deliver `text` to `file`: the formatting calls in order, the procs counted, and whether the pattern matched.
  -- `broken` makes the selection fail, as it would on a line that is no longer in the buffer.
  local function paint(file, text, broken)
    local keep, calls, procs = {}, {}, {}
    for _, n in ipairs(NAMES) do keep[n] = _G[n] end
    line = text
    selectString = function(s, n)
      calls[#calls + 1] = "select " .. tostring(s == text) .. " " .. tostring(n)
      if broken then error("no such line", 0) end
      return 1
    end
    setBold = function(b) calls[#calls + 1] = "bold " .. tostring(b) end
    fg = function(c) calls[#calls + 1] = "fg " .. tostring(c) end
    deselect = function() calls[#calls + 1] = "deselect" end
    resetFormat = function() calls[#calls + 1] = "reset" end
    ataxiaWades = { onProc = function(b) procs[#procs + 1] = b end }
    local ok, matched = pcall(deliver, file, text)
    for _, n in ipairs(NAMES) do _G[n] = keep[n] end
    return table.concat(calls, ", "), procs, ok and matched
  end

  it("each of the five lines: selected, bold, chartreuse, deselected, reset", function()
    for _, c in ipairs(CASES) do
      world(2)
      local calls, _, matched = paint(c[1], c[2])
      expect(matched).toBe(true)
      expect(calls).toBe("select true 1, bold true, fg chartreuse, deselect, reset")
    end
  end)

  it("the paint comes last: when it fails, the clock and the count are already done", function()
    for _, c in ipairs(CASES) do
      world(2)
      local calls, procs = paint(c[1], c[2], true)
      expect(calls).toBe("select true 1")
      expect(ataxiaTemp[c[3]]).toBe(clock)
      expect(procs[1]).toBe(c[4])                         -- nil for the cast line and for an inferred line, which count no proc
    end
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
