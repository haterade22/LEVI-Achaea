-- test_magi_surge_refused.lua -- ELEMENTAL SURGE is skipped once the game refuses it
-- (trigger magi_offense_tracking/028, basher/002 ataxiaBasher_magiBashing; user 2026-11-28).
-- Real line: kb/raw/live/elemental_surge_refused_2026-11-28.txt. One shared Lua state: every
-- global is restored at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local TL = dofile("src_new/tests/trigger_lib.lua")
local FILE = "src_new/triggers/levi_ataxia/for_levi/leviticus/magi_offense_tracking/028_Elemental_Surge_Refused.lua"
local LINE = 'I\'m sorry, I don\'t know what "elemental" does.'

local clock = 1000000
getEpoch = function() return clock end
target = 101
ataxia = { settings = { separator = ";", sipping = { manause = 30 } },
           vitals = { mp = 10000, maxmp = 10000 }, defences = {}, denizensHere = {} }
ataxiaBasher = { shielded = false, inMnemosyne = true, ownDenizens = { "ashbeast" } }
ataxiaTemp = {}
ataxia.mnemosyne = { _denizenCount = function() local n = 0 for _ in pairs(ataxia.denizensHere) do n = n + 1 end return n end }
function ataxiaBasher_assembleBattlerage() return "BRAGE" end
local echoes = {}
ataxiaEcho = function(s) echoes[#echoes + 1] = s end

local loadErr
local okLoad, errLoad = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/basher/002_Class_Bashing.lua")
if not okLoad then loadErr = tostring(errLoad) end
ataxiaBasher_stormhammer = function() end
ataxiaBasher_magiStormPrep = function() end
ataxiaBasher_magiShouldBloodboil = function() return false end
ataxiaBasher_validTargets = function() return 0 end

local function body()
  local fh = assert(io.open(FILE, "r")); local src = fh:read("*a"); fh:close()
  return assert((loadstring or load)(assert(src:match("%]%]%-%-\r?\n(.*)$")), FILE))
end
local function deliver(line)
  if TL.anyMatches(TL.patterns(FILE), line) then body()(); return true end
  return false
end
local function has(s, part) return s:find(part, 1, true) ~= nil end
local function world(n)
  mnemEvocationFire, mnemEvocationEarth, mnemMasterOfFour = false, false, false
  mnemWintersHeart, magiKkractle = false, true
  ataxiaBasher = { shielded = false, inMnemosyne = true, ownDenizens = { "ashbeast" } }
  ataxiaTemp = {}
  echoes = {}
  ataxia.denizensHere = {}
  for i = 1, n do ataxia.denizensHere[tostring(100 + i)] = "a guard " .. i end
  target = 101
  stormhammerTargets = {}
end

local ok, err = pcall(function()
if loadErr then error(loadErr, 0) end

describe("elemental surge refused", function()
  it("the real line matches as an exact whole line, and nothing else does", function()
    expect(deliver(LINE)).toBe(true)
    expect(deliver('I\'m sorry, I don\'t know what "summon" does.')).toBe(false)
    expect(deliver(LINE .. " ")).toBe(false)
  end)
  it("before the line the round is elemental surge; after it the next rung", function()
    world(2)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;elemental surge")
    deliver(LINE)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;staff cast horripilation at 101")
    world(3)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;elemental surge")
    deliver(LINE)
    expect(has(ataxiaBasher_magiBashing(), "cast stormhammer at")).toBe(true)
  end)
  it("echoes once per refusal period", function()
    world(2)
    deliver(LINE); deliver(LINE)
    expect(#echoes).toBe(1)
    expect(has(echoes[1], "Elemental surge refused")).toBe(true)
  end)
  it("an ashbeast seen in the room ends the refusal (and the echo comes again)", function()
    world(2); deliver(LINE)
    ataxia.denizensHere["200"] = "a blazing ashbeast"
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;elemental surge")
    expect(ataxiaTemp.elementalSurgeRefusedAt).toBe(nil)
    ataxia.denizensHere["200"] = nil
    deliver(LINE)
    expect(#echoes).toBe(2)
  end)
  it("a refusal without the boon changes nothing", function()
    world(2); magiKkractle = false; deliver(LINE)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;staff cast horripilation at 101")
  end)
  it("the decision log skip reason", function()
    world(2); deliver(LINE)
    local seen
    ataxiaWhy = { live = function() return ataxiaWhy end, useLadder = function() end, pick = function() end,
      skip = function(rung, why) if rung == "elemental surge" then seen = why end end }
    ataxiaBasher_magiBashing()
    ataxiaWhy = nil
    expect(seen).toBe("the game refused ELEMENTAL: no ashbeast summoned")
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
