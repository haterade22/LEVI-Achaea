--- test_stockings.lua -- the stocking tracker (v4.7.551)
--
-- User: "keep a running inventory so we know what we get each time and it adds up." The lines are
-- verbatim from kb/raw/events/2026-12-01_fallen-elders-stocking.txt, wrapped at 119 columns.

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local realEcho, realTLT, realSave, realLoad = ataxiaEcho, tempLineTrigger, table.save, table.load
local echoes = {}
ataxiaEcho = function(s) echoes[#echoes + 1] = s end
tempLineTrigger = nil            -- the test feeds the rows itself
local disk = nil
table.save = function(f, t) disk = t end
table.load = function(f, t) error("no file") end

ataxiaStockings = nil
dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/035_Stockings.lua")

local OPEN = "src_new/triggers/levi_ataxia/for_levi/leviticus/806_Stocking_Opened.lua"
local AWARD = "src_new/triggers/levi_ataxia/for_levi/leviticus/807_Stocking_Talisman_Award.lua"

local FULL = "You open an extravagant stocking and find 25 raffle tickets, a scintillating gem of the Beach, "
  .. "a scintillating gem of the Forest, a scintillating gem of the Freshwater, a scintillating gem of the "
  .. "Freshwater, a scintillating gem of the Garden, a scintillating gem of the Magma Caves, a scintillating "
  .. "gem of the Magma Caves, a scintillating gem of the Ocean, a scintillating gem of the Path, a scintillating "
  .. "gem of the River, a scintillating gem of the River, a scintillating gem of the Road, a scintillating gem "
  .. "of the Ruins, a scintillating gem of the Ruins, a scintillating gem of the Sewer, a scintillating gem of "
  .. "the Sewer, a scintillating gem of the Stars, a scintillating gem of the Storm, a scintillating gem of the "
  .. "Swamp, a scintillating gem of the Valley, an Anklet of Dashing, and 2 racetrack tickets inside!"

local function fires(path, l) return TL.anyMatches(TL.patterns(path), l) end

local function openStocking()
  local rows = TL.wrap(FULL, 119)
  line = rows[1]
  expect(fires(OPEN, rows[1])).toBe(true)
  dofile(OPEN)
  for i = 2, #rows do ataxiaStockings_more(rows[i]) end
  return #rows
end

describe("the stocking tracker", function()
  it("reads the wrapped open line and counts every item", function()
    ataxiaStockings.data = nil
    ataxiaStockings_load()
    expect(openStocking() > 1).toBe(true)
    local items = ataxiaStockings.data.items
    expect(ataxiaStockings.data.opened).toBe(1)
    expect(items["raffle ticket"]).toBe(25)
    expect(items["racetrack ticket"]).toBe(2)
    expect(items["Anklet of Dashing"]).toBe(1)
    expect(items["scintillating gem of the Freshwater"]).toBe(2)
    expect(items["scintillating gem of the Beach"]).toBe(1)
    expect(items["scintillating gem of the Valley"]).toBe(1)
    expect(disk).toBe(ataxiaStockings.data)
  end)

  it("adds a second stocking to the running total", function()
    openStocking()
    expect(ataxiaStockings.data.opened).toBe(2)
    expect(ataxiaStockings.data.items["raffle ticket"]).toBe(50)
    expect(ataxiaStockings.data.last.items["raffle ticket"]).toBe(25)
  end)

  it("counts the talisman award lines", function()
    local l = "You have been awarded with the head for a gavel of the first judge talisman piece!"
    expect(fires(AWARD, l)).toBe(true)
    matches = { l, "head", "a gavel of the first judge" }   -- the regex's two captures
    dofile(AWARD)
    expect(ataxiaStockings.data.talismans["a gavel of the first judge (head)"]).toBe(1)
  end)

  it("reads a two-item list with no comma", function()
    ataxiaStockings_record("small", "a raffle ticket and 3 racetrack tickets")
    expect(ataxiaStockings.data.last.items["raffle ticket"]).toBe(1)
    expect(ataxiaStockings.data.last.items["racetrack ticket"]).toBe(3)
  end)
end)

ataxiaEcho, tempLineTrigger, table.save, table.load = realEcho, realTLT, realSave, realLoad
ataxiaStockings = nil
line, matches = nil, nil
