--- test_item_catalog_help.lua -- the item catalog against the game's own artefact HELP files (v4.7.582)
--
-- Before v4.7.582 the catalog had names, levels and prices that the game does not have: the Mayan
-- Bracelets were level 2 for 800 credits (the game: 5%, 350), and a ring of endurance was a health sip ring.
-- `stocklog extras` compares levels, so a wrong row can call a good item an extra.

local mock = require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end

local CAT = "src_new/scripts/levi_ataxia/levi/levi_scripts/item_catalog/"
local FILES = { "19.10.2_offensive-artefacts", "19.10.3_defensive-artefacts", "19.10.4_stat-and-regen-artefacts",
  "19.10.6_miscellaneous-artefacts" }

local function norm(n)
  n = n:lower():gsub("^the ", ""):gsub("^an? ", ""):gsub("^pair of ", ""):gsub("^set of ", "")
  return n
end

local ok, err = pcall(function()

describe("itemCatalog.kb", function()
  it("has the power and the price of each artefact in the HELP files, and the levels in order", function()
    mock.reset()
    itemCatalog = nil
    dofile(CAT .. "002_Item_Catalog_DB.lua")
    local n, wrong, byPower = 0, {}, {}
    for _, f in ipairs(FILES) do
      local last
      for line in io.lines("kb/raw/help/" .. f .. ".txt") do
        local name, credits = line:match("^(%S.-):%s+(%d+) Credits")
        if name then last = { name = norm(name), credits = tonumber(credits) } end
        local power = line:match("^Artefact power: (%S+)")
        if power and last then
          n = n + 1
          local e = itemCatalog.kb[last.name]
          if not e or e.power ~= power or e.credits ~= last.credits then wrong[#wrong + 1] = last.name end
          byPower[power] = byPower[power] or {}
          table.insert(byPower[power], { credits = last.credits, tier = e and e.tier or 1 })
          last = nil
        end
      end
    end
    expect(table.concat(wrong, ", ")).toBe("")
    expect(n > 80).toBeTrue()
    for _, list in pairs(byPower) do
      for _, a in ipairs(list) do
        for _, b in ipairs(list) do
          if a.credits < b.credits then expect(a.tier < b.tier).toBeTrue() end
        end
      end
    end
  end)
end)

describe("the ARTEFACT LIST row", function()
  it("is read when a long name fills its column", function()
    -- The pattern is the scan's own, read from its source. Rows: live, 2026-12-03.
    local src = io.open(CAT .. "003_Item_Catalog_Functions.lua"):read("*a")
    local pat = src:match("local dataTrigger = tempRegexTrigger%(%s*%[%[(.-)%]%],")
    expect(pat).toBe([[^\s+(\d+)\s{2}(.{40}) (\S.*)$]])
    local lua = "^%s+(%d+)%s%s(" .. ("."):rep(40) .. ") (%S.*)$"   -- the same in Lua
    for _, row in ipairs({
      { "    39885  a shimmering multitude of silver Mayan b a pair of Mayan Bracelets", "39885", "a pair of Mayan Bracelets" },
      { "   405364  Apocalypse, a blackrock sword of black-h a Dreadblade bastard sword", "405364", "a Dreadblade bastard sword" },
      { "   280403  a halfling's hood                        Anake's Hood", "280403", "Anake's Hood" },
      { "    11333  a diamond-tipped shovel                  N/A", "11333", "N/A" } }) do
      local id, _, orig = row[1]:match(lua)
      expect(id).toBe(row[2])
      expect(orig).toBe(row[3])
    end
  end)

  it("gives a renamed item the catalog entry of its original", function()
    mock.reset()
    itemCatalog = nil
    dofile(CAT .. "001_Item_Catalog_Init.lua")
    dofile(CAT .. "002_Item_Catalog_DB.lua")
    dofile(CAT .. "003_Item_Catalog_Functions.lua")
    itemCatalog.items = {}
    expect(itemCatalog.registerItem(503099, "Ironbeard's armband", { originalName = "an Armband of Celerity" }).kbKey)
      .toBe("armband of celerity")
    expect(itemCatalog.registerItem(1, "a thing", { originalName = "N/A" }).kbKey).toBeNil()
  end)
end)

end)

mock.reset()
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
