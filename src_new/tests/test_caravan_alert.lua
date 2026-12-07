--- test_caravan_alert.lua -- caravan announcements: ALERT highlight and a banner (misc_alerts/010_Caravan.lua).
--- The maintainer, 2026-12-07: "We need a highlight and huge echo for the caravan announcements as this is a new achaea
--- system and it means PVP!". The lines are verbatim: kb/raw/live/2026-12-07_caravan_army_line.txt. trigger_lib runs the
--- real patterns.

local L = dofile("src_new/tests/trigger_lib.lua")
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/misc_alerts/010_Caravan.lua"
local DEPART = "(Army): A caravan bearing 33 rawbone, 48 obsidian, 54 silverore, and 7 goldore has departed from the Barony of Dun Valley, awaiting escort at A small winding path."
local CROSSED = "(Army): Our caravan from the Halls of Blackrock has crossed into the Northern Vashnar Mountains!"
local PREPARE = "The industrious bustle of workers in Tir Murann echoes across Sapience as they prepare a caravan."

local SAVED = {}
for _, f in ipairs({ "leviHighlight", "leviEcho", "ataxia_boxEcho", "line" }) do SAVED[f] = { v = _G[f] } end
local calls
leviHighlight = function(family) calls[#calls + 1] = "highlight " .. family return true end
leviEcho = function(tag, text) calls[#calls + 1] = "[" .. tag .. "] " .. text end
ataxia_boxEcho = function(msg, colour) calls[#calls + 1] = "banner " .. msg .. " " .. colour end

local function hits(row)
  for _, p in ipairs(L.patterns(TRIG)) do
    if L.matches(p.pat, p.type, row) then return true end
  end
  return false
end
local function run(text)
  calls = {}
  line = text
  dofile(TRIG)
  line = nil
  return table.concat(calls, " | ")
end

describe("the caravan alert", function()
  it("a departure: matched also on the first wrapped row, highlighted, a banner and where it waits", function()
    expect(hits(DEPART)).toBeTrue()
    expect(hits(L.wrap(DEPART, 120)[1])).toBeTrue()
    expect(run(DEPART)).toBe("highlight alert | banner Caravan - PvP red | [caravan] Departed from the Barony of Dun Valley,"
      .. " awaiting escort at A small winding path.")
  end)

  it("a city prepares a caravan: highlighted and a banner", function()
    expect(hits(PREPARE)).toBeTrue()
    expect(run(PREPARE)).toBe("highlight alert | banner Caravan soon - PvP red | [caravan] Tir Murann prepares a caravan.")
  end)

  it("our caravan crosses a border: highlighted, no banner", function()
    expect(hits(CROSSED)).toBeTrue()
    expect(run(CROSSED)).toBe("highlight alert")
  end)

  it("a channel talk line or another line of the same opening is left alone", function()
    expect(hits('(Army): Tabethys says, "A caravan bearing ore."')).toBeFalse()
    expect(run("The industrious bustle of workers in Cyrene echoes across the city.")).toBe("")
  end)
end)

for f, s in pairs(SAVED) do _G[f] = s.v end
