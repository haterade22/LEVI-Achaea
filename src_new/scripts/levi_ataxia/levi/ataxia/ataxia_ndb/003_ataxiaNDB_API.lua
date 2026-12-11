--[[mudlet
type: script
name: ataxiaNDB API
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- Ataxia NDB
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

function ataxiaNDB_isMark(name)
  if not ataxiaNDB_Exists(name) then return false end
  return ataxiaNDB.players[name:title()].mark or false
end

function ataxiaNDB_armyRank(name)
  if not ataxiaNDB_Exists(name) then return 0 end
  return ataxiaNDB.players[name:title()].armyRank or 0
end

function ataxiaNDB_isDauntless(name)
  if not ataxiaNDB_Exists(name) then return false end
  return ataxiaNDB.players[name:title()].dauntless or false
end

function ataxiaNDB_isEnemy(name)
  return table.contains(ataxiaNDB.cityEnemies, name)
end

function ataxiaNDB_getHouse(name)
  if not ataxiaNDB_Exists(name) then return "Unknown" end
  return ataxiaNDB.players[name:title()].house
end

function ataxiaNDB_getColour(name)
  if not ataxiaNDB_Exists(name) then return "white" end
  local cit = ataxiaNDB_getCitizenship(name)
  if cit == "Unknown" or cit == "Rogues" then
    return ataxiaNDB.highlighting.Rogues
  else
    return ataxiaNDB.highlighting[cit] or ataxiaNDB.highlighting.Rogues
  end
end

-- A class name from HONOURS ("member of the Silver Dragon class") or from the API, in the
-- spelling that the class lists use (aliases 186-190, 005 an online, the setup wizard):
-- "Dragon" for every dragon, "Airlord"/"Earthlord"/"Firelord"/"Waterlord" for an elemental
-- lord (GMCP writes "earth Elemental Lord"), every other word capitalised ("Depthswalker").
function ataxiaNDB_honoursClass(text)
  if type(text) ~= "string" or text:match("^%s*$") then return nil end
  local low = text:lower()
  if low:find("dragon", 1, true) then return "Dragon" end
  for _, e in ipairs({ "air", "earth", "fire", "water" }) do
    if low:match("^%s*" .. e .. "%s*elemental") or low:match("^%s*" .. e .. "%s*lord") then
      return e:sub(1, 1):upper() .. e:sub(2) .. "lord"
    end
  end
  return (low:gsub("(%a)(%a*)", function(a, b) return a:upper() .. b end))
end

-- The HONOURS fields that the API answer does not carry. 006 Success copies them into
-- the new record, so an API answer after an HONOURS does not erase them.
ataxiaNDB_HONOURS_FIELDS = { "element", "elementRank", "enemyOf", "moghedu" }

function ataxiaNDB_getClass(name)
  if not ataxiaNDB_Exists(name) then return "Unknown" end
  return ataxiaNDB.players[name:title()].class
end

function ataxiaNDB_Exists(name)
  if not name or type(name) ~= "string" then return false end
  -- No database means nobody is in it. A load that throws leaves ataxiaNDB nil, on purpose, so the
  -- file on disk survives (001_Save_Load_Settings); an empty file gives a table with no players.
  if not ataxiaNDB or not ataxiaNDB.players then return false end
  return ataxiaNDB.players[name:title()] ~= nil
end

function ataxiaNDB_isCitizenOf(city, name)
  if not ataxiaNDB_Exists(name) then
    ataxiaEcho("That person's information has not yet been gathered.")
    return false
  end
  return ataxiaNDB.players[name:title()].city == city:title()
end

function ataxiaNDB_getCitizenship(name)
  if not ataxiaNDB_Exists(name) then return "Unknown" end
  local city = ataxiaNDB.players[name:title()].city
  if not city then return "Unknown" end
  local cityLower = city:lower()
  if cityLower == "none" or cityLower == "(hidden)" then
    return "Rogues"
  else
    return city
  end
end

function ataxiaNDB_Remove(name)
  local person = name:title()
  if ataxiaNDB_Exists(person) then
    ataxiaNDB.players[person] = nil
    if ataxiaNDB.highlightTriggers and ataxiaNDB.highlightTriggers[person] then
      killTrigger(ataxiaNDB.highlightTriggers[person])
      ataxiaNDB.highlightTriggers[person] = nil
    end
    ataxiaEcho(person.." has been removed from the database.")
  else
    ataxiaEcho(person.." is not in the database, anyway.")
  end
end

function ataxiaNDB_SortOnline(filepath)
  local f = io.open(filepath, "r")
  if not f then
    cecho("\n<red>Data Acquisition Failed - could not open file!")
    return
  end
  local s = f:read("*l")
  io.close(f)
  if not s then os.remove(filepath); return end

  if s:find("Internal error", 1, true) or s:find("DOCTYPE html PUBLIC", 1, true) then
    cecho("\n<red>Data Acquisition Failed!")
    os.remove(filepath)
    return
  end

  local ok, t = pcall(yajl.to_value, s)
  if not ok or not t then
    cecho("\n<red>Failed to parse online data!")
    os.remove(filepath)
    return
  end

  if type(t.characters) ~= "table" then
    cecho("\n<red>Online data missing 'characters' field (download truncated or unexpected format).")
    os.remove(filepath)
    return
  end

  local onlineSet = {}
  ataxiaNDB._onlineFound = {}
  local apiNeedUpdate = {}

  for ind, tab in pairs(t.characters) do
    if not tab.name:find("masked") and not ataxiaNDB.divine[tab.name] then
      if not onlineSet[tab.name] then
        onlineSet[tab.name] = true
        table.insert(ataxiaNDB._onlineFound, tab.name)
      end
    end
  end

  for ind, tab in pairs(gmcp.Comm.Channel.Players) do
    if not onlineSet[tab.name] and not tab.name:find("masked") and not ataxiaNDB.divine[tab.name] then
      onlineSet[tab.name] = true
      table.insert(ataxiaNDB._onlineFound, tab.name)
    end
  end

  os.remove(filepath)
  table.sort(ataxiaNDB._onlineFound)

  local count = 0
  for index, name in pairs(ataxiaNDB._onlineFound) do
    if not ataxiaNDB_Exists(name) and not ataxiaNDB.divine[name]
      and not ataxiaNDB_isBlacklisted(name) then
      count = count + 1
      table.insert(apiNeedUpdate, name)
    end
  end

  if count > 0 then
    ataxiaEcho(count.." new names identified, grabbing their info.")
    cecho("\n<a_darkgrey> - "..table.concat(apiNeedUpdate, ", ")..".")
    ataxiaNDB_NameList(apiNeedUpdate)
  else
    if ataxiaNDB._parsingCity then
      if ataxiaNDB._parsingCity:lower() == "classes" then
        ataxiaNDB_displayOnlineClass(ataxiaNDB._onlineFound)
      else
        ataxiaNDB_displayOnlineCity(ataxiaNDB._onlineFound)
      end
    else
      ataxiaNDB_displayOnline(ataxiaNDB._onlineFound)
    end
  end
end
