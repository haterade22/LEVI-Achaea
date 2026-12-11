--- test_ndb_honours.lua -- the HONOURS lines the game shows since 2026-12-11 (class, elemental
-- allegiance, enemy status, Guardians of Moghedu) reach the NDB record. The lines are CAPTURED
-- in kb/raw/live/honours-2026-12-11.txt (Proficy and Akri); the Moghedu line is not captured yet.
-- Each trigger runs with its real pattern (PCRE alternation translated to Lua) and real body.

require("mock_mudlet")

local _saved = {
  cecho = cecho, matches = matches, ataxiaNDB = ataxiaNDB, getNDBCity = getNDBCity,
  honoursClass = ataxiaNDB_honoursClass, fields = ataxiaNDB_HONOURS_FIELDS,
  isMark = ataxiaNDB_isMark, armyRank = ataxiaNDB_armyRank, isDauntless = ataxiaNDB_isDauntless,
  exists = ataxiaNDB_Exists, getClass = ataxiaNDB_getClass, getCit = ataxiaNDB_getCitizenship,
  done = ataxiaNDB_onHonoursCaptureComplete, Success = ataxiaNDB_Success, yajl = yajl,
  more = {},
  enableTrigger = enableTrigger,
  selectString = selectString, fg = fg, resetFormat = resetFormat,
}

-- Every global that 003 and 006 define, so the shared Lua state gets each one back.
local DEFINED = { "ataxiaNDB_isEnemy", "ataxiaNDB_getHouse", "ataxiaNDB_getColour", "ataxiaNDB_isCitizenOf",
  "ataxiaNDB_Remove", "ataxiaNDB_SortOnline", "ataxiaNDB_drainHonoursQueue", "ataxiaNDB_processRefreshQueue",
  "tempTimer", "send", "disableTrigger" }
for _, k in ipairs(DEFINED) do _saved.more[k] = _G[k] end
ataxiaNDB = { players = {}, highlighting = {} }
dofile("src_new/scripts/levi_ataxia/levi/ataxia/ataxia_ndb/003_ataxiaNDB_API.lua")
dofile("src_new/scripts/levi_ataxia/levi/ataxia/ataxia_ndb/006_ataxiaNDB_Success.lua")
ataxiaNDB_onHonoursCaptureComplete = nil

local out = {}
cecho = function(s) out[#out + 1] = s end
local enabled = {}
enableTrigger = function(n) enabled[n] = true; return true end
selectString = function() return 1 end
fg = function() end
resetFormat = function() end

local DIR = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local function readFile(p) local f = assert(io.open(p, "rb")); local t = f:read("*a"); f:close(); return t end

-- PCRE -> Lua for the patterns used here: (He|She|Fae) -> one capitalised word, \w -> %w, \. -> %.
local function luaPattern(pat)
  local lp = pat:gsub("%(He|She|Fae%)", "(%%u%%l+)"):gsub("%(male|female|fae|Fae%)", "(%%a+)")
  lp = lp:gsub("\\w", "%%w"):gsub("\\d", "%%d"):gsub("\\%.", "%%."):gsub("\\%(", "%%("):gsub("\\%)", "%%)")
  return lp
end

-- Fire one trigger file on one line, as Mudlet does: matches[1] the line, then the captures.
local function fire(file, line)
  local src = readFile(DIR .. file)
  local ok = false
  for pat in src:gmatch("%- pattern: ([^\r\n]+)") do
    if pat ~= "''" then
      local caps = { line:match(luaPattern(pat)) }
      if #caps > 0 then
        matches = { line }
        for i, c in ipairs(caps) do matches[i + 1] = c end
        local body = src:match("%]%]%-%-(.*)$")
        assert(loadstring(body))()
        ok = true
        break
      end
    end
  end
  return ok
end

local ADD = "additional_information_ndb/"
-- The prompt trigger (type 7, empty pattern): Mudlet runs its body on each prompt.
local function prompt()
  local src = readFile(DIR .. ADD .. "002_Close_Capturing.lua")
  expect(src:find("type: 7", 1, true) ~= nil).toBe(true)
  assert(loadstring(src:match("%]%]%-%-(.*)$")))()
end
local GROUP = {
  "001_Check_Player_City.lua", "003_Army_Rank.lua", "004_Ivory_Mark.lua", "005_Quisalis_Mark.lua",
  "006_Dauntless.lua", "007_Player_Class.lua", "008_Elemental_Allegiance.lua",
  "009_Enemy_Status.lua", "010_Guardians_of_Moghedu.lua",
}

-- One HONOURS screen through the real chain: 745 opens it, each group trigger sees each
-- line, and the prompt (002 Close Capturing) writes the record.
local function honours(person, lines)
  ataxiaNDB._honoursPerson = person
  out = {}
  expect(fire("745_Get_Player_Information.lua", lines[1])).toBe(true)
  for i = 2, #lines do
    for _, f in ipairs(GROUP) do fire(ADD .. f, lines[i]) end
  end
  prompt()
end

local AKRI = {
  "Akri (female Siren).",
  "She is 219 years old.",
  "She was born on the 8th of Mayan, 801 years after the fall of the Seleucarian Empire.",
  "She is ranked 83rd in Achaea.",
  "She is an enemy of your city.",
  "She is a Peer in Cyrene.",
  "She is a Warden of the Tides(3) in the army of Cyrene.",
  "She is a member of the Depthswalker class.",
  "She is sworn to Air, with the rank of Prime Minister.",
  "She is considered to be approximately 90% of your might.",
}

local PROFICY = {
  "Proficy Ikari, Collector of Tithes (male Human).",
  "His date of birth is hidden by the sand of Aeon.",
  "He is a member of the Quisalis Mark.",
  "He is an Exsusiai in Mhaldor.",
  "He is a Crimson Paragon(5) in the army of Mhaldor.",
  "He is a member of the Apostate class.",
  "He is sworn to Earth, with the rank of Cacharann.",
}

describe("NDB: the HONOURS lines of 2026-12-11", function()
  it("Akri: class, element, enemy, city and army reach the record", function()
    ataxiaNDB.players = { Akri = { name = "Akri", city = "Cyrene", class = "Monk" } }
    honours("Akri", AKRI)
    local p = ataxiaNDB.players.Akri
    expect(p.class).toBe("Depthswalker")
    expect(p.element).toBe("Air")
    expect(p.elementRank).toBe("Prime Minister")
    expect(p.enemyOf).toBe("city")
    expect(p.city).toBe("Cyrene")
    expect(p.armyRank).toBe(3)
    expect(p.moghedu).toBe(nil)
    expect(table.concat(out, ""):find("Updated class to Depthswalker", 1, true) ~= nil).toBe(true)
    expect(table.concat(out, ""):find("Enemy of your city", 1, true) ~= nil).toBe(true)
    expect(ataxiaNDB._honoursPerson).toBe(nil)
  end)

  it("Proficy: the mark line does not read as a class", function()
    ataxiaNDB.players = { Proficy = { name = "Proficy", city = "Mhaldor", class = "Apostate" } }
    honours("Proficy", PROFICY)
    local p = ataxiaNDB.players.Proficy
    expect(p.class).toBe("Apostate")
    expect(p.mark).toBe("Quisalis")
    expect(p.element).toBe("Earth")
    expect(p.elementRank).toBe("Cacharann")
    expect(p.enemyOf).toBe(nil)
    expect(p.armyRank).toBe(5)
  end)

  it("a field the person no longer shows is removed at the next HONOURS", function()
    ataxiaNDB.players = { Akri = { name = "Akri", city = "Cyrene", class = "Depthswalker",
      enemyOf = "city", element = "Air", elementRank = "Prime Minister", moghedu = true } }
    honours("Akri", { "Akri (female Siren).", "She is a Peer in Cyrene." })
    local p = ataxiaNDB.players.Akri
    expect(p.enemyOf).toBe(nil)
    expect(p.element).toBe(nil)
    expect(p.elementRank).toBe(nil)
    expect(p.moghedu).toBe(nil)
    expect(p.class).toBe("Depthswalker")   -- no class line: the class stays
  end)

  it("a line that names the Guardians of Moghedu marks the person (exact line not captured)", function()
    ataxiaNDB.players = { Akri = { name = "Akri", city = "Cyrene", class = "Depthswalker" } }
    -- INVENTED line, modelled on the announcement in kb/raw/live/honours-2026-12-11.txt (not captured)
    honours("Akri", { "Akri (female Siren).", "She is a member of the Guardians of Moghedu." })
    expect(ataxiaNDB.players.Akri.moghedu).toBe(true)
  end)

  it("no capture when HONOURS was not asked by the NDB (_honoursPerson nil)", function()
    enabled = {}
    ataxiaNDB.players = { Akri = { name = "Akri", class = "Monk" } }
    ataxiaNDB._honoursPerson = nil
    expect(fire("745_Get_Player_Information.lua", AKRI[1])).toBe(true)
    fire(ADD .. "007_Player_Class.lua", AKRI[8])
    expect(enabled["Additional Information NDB"]).toBe(nil)   -- the group stays off: no prompt write
    expect(ataxiaNDB.players.Akri.class).toBe("Monk")
  end)

  it("the mark line is not a class line, and the ruling-council line is no line of ours", function()
    -- kb/raw/live/honours-2026-12-11.txt, Proficy
    ataxiaNDB._honoursPerson = "Proficy"
    expect(fire(ADD .. "007_Player_Class.lua", "He is a member of the Quisalis Mark.")).toBe(false)
    local council = "He is a member of the ruling council of Mhaldor, with the title of Viceroy."
    for _, f in ipairs({ "007_Player_Class.lua", "008_Elemental_Allegiance.lua", "009_Enemy_Status.lua",
                         "010_Guardians_of_Moghedu.lua" }) do
      expect(fire(ADD .. f, council)).toBe(false)
    end
    ataxiaNDB._honoursPerson = nil
  end)

  it("with no person, the new triggers write nothing and the prompt only cleans up", function()
    ataxiaNDB.players = { Akri = { name = "Akri", class = "Monk" } }
    ataxiaNDB._honoursPerson = nil
    ataxiaNDB._class, ataxiaNDB._element, ataxiaNDB._enemyOf, ataxiaNDB._moghedu = nil, nil, nil, nil
    fire(ADD .. "007_Player_Class.lua", AKRI[8])
    fire(ADD .. "008_Elemental_Allegiance.lua", AKRI[9])
    fire(ADD .. "009_Enemy_Status.lua", AKRI[5])
    expect(ataxiaNDB._class).toBe(nil)
    expect(ataxiaNDB._element).toBe(nil)
    expect(ataxiaNDB._enemyOf).toBe(nil)
    ataxiaNDB._armyRank, ataxiaNDB._dauntless = nil, true   -- the state a 3 s timer leaves
    local off = {}
    local savedDisable = disableTrigger
    disableTrigger = function(n) off[n] = true; return true end
    prompt()
    disableTrigger = savedDisable
    expect(off["Additional Information NDB"]).toBe(true)
    expect(ataxiaNDB._dauntless).toBe(nil)
    expect(ataxiaNDB.players.Akri.class).toBe("Monk")
  end)

  it("745 clears what an earlier HONOURS left, before the new screen", function()
    ataxiaNDB.players = { Akri = { name = "Akri", city = "Cyrene", class = "Depthswalker" } }
    ataxiaNDB._class, ataxiaNDB._element, ataxiaNDB._elementRank = "Monk", "Fire", "Elder"
    ataxiaNDB._enemyOf, ataxiaNDB._moghedu = "house", true
    honours("Akri", { "Akri (female Siren).", "She is a Peer in Cyrene." })
    local p = ataxiaNDB.players.Akri
    expect(p.class).toBe("Depthswalker")
    expect(p.element).toBe(nil)
    expect(p.enemyOf).toBe(nil)
    expect(p.moghedu).toBe(nil)
  end)

  it("ataxiaNDB_honoursClass: dragons are Dragon, lords as the class lists, other words capitalised", function()
    expect(ataxiaNDB_honoursClass("Silver Dragon")).toBe("Dragon")
    expect(ataxiaNDB_honoursClass("Dragon")).toBe("Dragon")
    expect(ataxiaNDB_honoursClass("earth Elemental Lord")).toBe("Earthlord")   -- GMCP spelling (movement aliases)
    expect(ataxiaNDB_honoursClass("Air Elemental Lord")).toBe("Airlord")
    expect(ataxiaNDB_honoursClass("silver dragon")).toBe("Dragon")
    expect(ataxiaNDB_honoursClass("Depthswalker")).toBe("Depthswalker")
    expect(ataxiaNDB_honoursClass("")).toBe(nil)
  end)

  it("an API answer after HONOURS keeps the HONOURS fields", function()
    ataxiaNDB.players = { Akri = { name = "Akri", city = "Cyrene", class = "Depthswalker",
      element = "Air", elementRank = "Prime Minister", enemyOf = "city" } }
    local path = os.tmpname() .. "_ataxiaNDB_Akri.json"
    local f = assert(io.open(path, "w")); f:write("{}\n"); f:close()
    yajl = { to_value = function() return { name = "Akri", city = "cyrene", class = "depthswalker",
      house = "none", level = "80", xp_rank = "83", player_kills = "10" } end }
    ataxiaNDB_Success(nil, path)
    os.remove(path)
    local p = ataxiaNDB.players.Akri
    expect(p.element).toBe("Air")
    expect(p.elementRank).toBe("Prime Minister")
    expect(p.enemyOf).toBe("city")
    expect(p.level).toBe(80)
    expect(p.class).toBe("Depthswalker")
  end)

  it("an API answer: a blank class keeps the class we have, a dragon is Dragon", function()
    local function api(class)
      local path = os.tmpname() .. "_ataxiaNDB_Akri.json"
      local f = assert(io.open(path, "w")); f:write("{}\n"); f:close()
      yajl = { to_value = function() return { name = "Akri", city = "cyrene", class = class,
        house = "none", level = "80", xp_rank = "83", player_kills = "10" } end }
      ataxiaNDB_Success(nil, path)
      os.remove(path)
      return ataxiaNDB.players.Akri.class
    end
    ataxiaNDB.players = { Akri = { name = "Akri", class = "Dragon" } }
    expect(api("")).toBe("Dragon")
    expect(api(nil)).toBe("Dragon")
    expect(api("silver dragon")).toBe("Dragon")
    ataxiaNDB.players = {}
    expect(api(nil)).toBe("Unknown")
  end)
end)

cecho, matches, ataxiaNDB, getNDBCity = _saved.cecho, _saved.matches, _saved.ataxiaNDB, _saved.getNDBCity
ataxiaNDB_honoursClass, ataxiaNDB_HONOURS_FIELDS = _saved.honoursClass, _saved.fields
ataxiaNDB_isMark, ataxiaNDB_armyRank, ataxiaNDB_isDauntless = _saved.isMark, _saved.armyRank, _saved.isDauntless
ataxiaNDB_Exists, ataxiaNDB_getClass, ataxiaNDB_getCitizenship = _saved.exists, _saved.getClass, _saved.getCit
ataxiaNDB_onHonoursCaptureComplete, ataxiaNDB_Success, yajl = _saved.done, _saved.Success, _saved.yajl
selectString, fg, resetFormat = _saved.selectString, _saved.fg, _saved.resetFormat
enableTrigger = _saved.enableTrigger
for _, k in ipairs(DEFINED) do _G[k] = _saved.more[k] end
