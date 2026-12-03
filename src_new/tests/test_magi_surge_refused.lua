-- test_magi_surge_refused.lua -- once the game refuses ELEMENTAL SURGE the round summons the ashbeast
-- (ataxiaBasher_magiSummonAshbeast, trigger 037; user 2026-12-03)
-- (trigger magi_offense_tracking/028, basher/002 ataxiaBasher_magiBashing; user 2026-11-28).
-- Real line: kb/raw/live/elemental_surge_refused_2026-11-28.txt. One shared Lua state: every
-- global is restored at the end.
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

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

local SUMMONED = FILE:gsub("028_Elemental_Surge_Refused", "037_Ashbeast_Summoned")
-- The first row of the summon text at the game's wrap (kb/raw/live/ashbeast_summon_2026-12-03.txt).
local SUMMON_ROW = "You channel Fire, a stifling heat filling your surroundings with calescent burning as you become both here and yet"
local WIELD = "wield left staff569815;wield right shield45368;BRAGE;"
local function body(file)
  local fh = assert(io.open(file or FILE, "r")); local src = fh:read("*a"); fh:close()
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
  it("before the line the round is elemental surge; after it the summon, then the surge again", function()
    world(2)
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental surge")
    deliver(LINE)
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental summon ashbeast")
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental summon ashbeast")
    expect(TL.anyMatches(TL.patterns(SUMMONED), SUMMON_ROW)).toBe(true)
    body(SUMMONED)()
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental surge")
  end)
  -- The ashbeast stayed behind (user 2026-12-03): the refusal costs nothing, so only we can end the loop.
  local AWAY_F = FILE:gsub("028_Elemental_Surge_Refused", "039_Ashbeast_Not_Here")
  local EXISTS_F = FILE:gsub("028_Elemental_Surge_Refused", "040_Ashbeast_Already_Called")
  local LANDED_F = FILE:gsub("028_Elemental_Surge_Refused", "038_Elemental_Surge_Highlight")
  local function game(file, text)
    expect(TL.anyMatches(TL.patterns(file), text)).toBe(true)
    body(file)()
  end
  local AWAY, EXISTS = "A blazing ashbeast is not by your side.", "You have already called up a blazing ashbeast."
  local HOWL = "A blazing ashbeast lets out a terrible howl as a wave of consuming flame surges outward from it to devour the hated"
  local CALL = WIELD .. "elemental call;elemental surge"
  local STAFF = WIELD .. "staff cast horripilation at 101"
  it("not by your side: call it, and the surge line ends the calls", function()
    world(2)
    game(AWAY_F, AWAY)
    expect(ataxiaBasher_magiBashing()).toBe(CALL)
    game(LANDED_F, HOWL)
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental surge")
    expect(#echoes).toBe(1)
  end)
  it("refused again after the call: normal attacks for 10 s, then a new call", function()
    world(2)
    local t0 = clock
    game(AWAY_F, AWAY); ataxiaBasher_magiBashing(); game(AWAY_F, AWAY)
    expect(ataxiaBasher_magiBashing()).toBe(STAFF)
    clock = clock + 9
    expect(ataxiaBasher_magiBashing()).toBe(STAFF)
    clock = clock + 2
    expect(ataxiaBasher_magiBashing()).toBe(CALL)
    game(AWAY_F, AWAY)
    expect(ataxiaBasher_magiBashing()).toBe(STAFF)
    expect(#echoes).toBe(1)
    clock = t0
  end)
  it("already called up: no more summons, the round calls it", function()
    world(2); deliver(LINE)
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental summon ashbeast")
    game(EXISTS_F, EXISTS)
    expect(ataxiaBasher_magiBashing()).toBe(CALL)
  end)
  it("8 s of surges with no surge line, for any reason: normal attacks for 30 s", function()
    world(2)
    local t0 = clock
    for _ = 1, 9 do expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental surge"); clock = clock + 1 end
    expect(ataxiaBasher_magiBashing()).toBe(STAFF)
    clock = clock + 29
    expect(ataxiaBasher_magiBashing()).toBe(STAFF)
    clock = clock + 2
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental surge")
    clock = t0
  end)
  it("surges that land never reach the limit", function()
    world(2)
    local t0 = clock
    for _ = 1, 20 do
      expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental surge")
      clock = clock + 2.8
      game(LANDED_F, HOWL)
    end
    clock = t0
  end)
  it("one denizen: the staffcast, never the surge, the call or the summon (user 2026-12-03)", function()
    world(1)
    expect(ataxiaBasher_magiBashing()).toBe(STAFF)
    game(AWAY_F, AWAY)
    expect(ataxiaBasher_magiBashing()).toBe(STAFF)
    deliver(LINE)
    expect(ataxiaBasher_magiBashing()).toBe(STAFF)
    world(2)
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental surge")
  end)
  it("two surges that hit nothing: read the room again and rest the surge; a hit starts the count over", function()
    world(2)
    local t0, realSend, q = clock, send, {}
    send = function(c) q[#q + 1] = c end
    local okS, errS = pcall(function()
      local function surge() line = HOWL; body(LANDED_F)(); line = "Kkractle's flames roar with violent abandon, ravaging the surroundings"; game(LANDED_F, line) end
      surge(); surge(); ataxiaBasher_magiSurgeHit(); surge(); surge()
      expect(#q).toBe(0)
      expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental surge")
      surge()
      expect(#q).toBe(1)
      expect(q[1]).toBe("ql")
      expect(ataxiaBasher_magiBashing()).toBe(STAFF)
      clock = clock + 11
      expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "elemental surge")
    end)
    clock, send, line = t0, realSend, nil
    if not okS then error(errS, 0) end
  end)
  it("no summon outside the tower", function()
    world(2); ataxiaBasher.inMnemosyne = false; deliver(LINE)
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "staff cast horripilation at 101")
  end)
  it("8 s of tries with no summon line: normal attacks for 120 s, then a new try", function()
    world(2); deliver(LINE)
    local t0 = clock
    for _ = 1, 8 do
      expect(has(ataxiaBasher_magiBashing(), "elemental summon ashbeast")).toBe(true)
      clock = clock + 1
    end
    clock = clock + 1
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "staff cast horripilation at 101")
    expect(#echoes).toBe(2)
    clock = clock + 119
    expect(ataxiaBasher_magiBashing()).toBe(WIELD .. "staff cast horripilation at 101")
    clock = clock + 2
    expect(has(ataxiaBasher_magiBashing(), "elemental summon ashbeast")).toBe(true)
    clock = t0
  end)
  it("a gap between the rounds starts a new try, not a give-up", function()
    world(2); deliver(LINE)
    local t0 = clock
    ataxiaBasher_magiBashing()
    clock = clock + 30
    expect(has(ataxiaBasher_magiBashing(), "elemental summon ashbeast")).toBe(true)
    clock = t0
  end)
  it("while the summon rests the next rung takes the round", function()
    world(2)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;elemental surge")
    deliver(LINE)
    ataxiaTemp.ashbeastSummon = { restUntil = clock + 60 }
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;staff cast horripilation at 101")
    world(3)
    expect(ataxiaBasher_magiBashing()).toBe("wield left staff569815;wield right shield45368;BRAGE;elemental surge")
    deliver(LINE)
    ataxiaTemp.ashbeastSummon = { restUntil = clock + 60 }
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
    ataxiaTemp.ashbeastSummon = { restUntil = clock + 60 }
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
