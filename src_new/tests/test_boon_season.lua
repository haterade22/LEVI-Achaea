--- test_boon_season.lua -- the tower's seasons, and what a new season did to a boon we knew (v4.7.599).
---
--- The maintainer, 2026-12-03: "on the 18th of December Season 3 of the Mnem is coming out so there will be
--- new boons and boons that change". The real history module (mnemosyne/007) runs here. The season start is
--- set by each test, so no test depends on today's date.

require("mock_mudlet")

local SAVED = {}
local function setGlobal(name, value)
  if SAVED[name] == nil then SAVED[name] = { v = _G[name] } end
  _G[name] = value
end

local said, printed = {}, {}
setGlobal("getMudletHomeDir", function() return "/nonexistent-levi-season-test" end)
setGlobal("getEpoch", function() return 1000 end)
setGlobal("ataxiaTemp", {})
setGlobal("ataxia", { settings = {} })
setGlobal("cecho", function(s) printed[#printed + 1] = s end)
ataxia.mnemosyne = { echo = function(m) said[#said + 1] = m end, run = { active = false } }
dofile("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/007_History.lua")
local M = ataxia.mnemosyne
M._historySave = function() end

local FUTURE = { { season = 3, year = 2099, month = 1, day = 1 } }
local PAST = { { season = 3, year = 2000, month = 1, day = 1 } }

-- A catalogue with one boon from Season 2; the date says `season`.
local function setup(season, rec)
  said, printed = {}, {}
  M.SEASON_STARTS = (season == 3) and PAST or FUTURE
  M.history = { run = 10, claims = {}, offers = {}, affixes = {}, library = {}, runSeasons = {},
                boonLibrary = { ["Hawk Eyes"] = rec or { description = "You see far.", rarity = "common" } } }
  M.run = { active = false }
end
local function hawk() return M.history.boonLibrary["Hawk Eyes"] end
local function heard(s) return table.concat(said, "\n"):find(s, 1, true) ~= nil end
local function shown(s) return table.concat(printed, "\n"):find(s, 1, true) ~= nil end

local ok, err = pcall(function()
describe("the season comes from the date, or from the player", function()
  it("Season 3 starts at midnight of its day", function()
    M.SEASON_STARTS = { { season = 3, year = 2026, month = 12, day = 18 } }
    expect(M.seasonByDate(os.time({ year = 2026, month = 12, day = 17, hour = 23, min = 59 }))).toBe(2)
    expect(M.seasonByDate(os.time({ year = 2026, month = 12, day = 18, hour = 0 }))).toBe(3)
  end)

  it("`mnem season 3` sets it and moves the open climb; `auto` goes back to the date", function()
    setup(2)
    M.run.active = true
    M.seasonCommand("3")
    local s, how = M.season()
    expect(s).toBe(3)
    expect(how).toBe("set by hand")
    expect(M.history.runSeasons[10]).toBe(3)
    M.seasonCommand("auto")
    expect((M.season())).toBe(2)
    expect(M.history.runSeasons[10]).toBe(2)
  end)

  it("a closed climb keeps its season when it is set by hand", function()
    setup(2)
    M.history.runSeasons[10] = 2
    M.seasonCommand("3")
    expect(M.history.runSeasons[10]).toBe(2)
  end)

  it("a word that is not a season gets the usage line", function()
    setup(2)
    M.seasonCommand("three")
    expect(heard("Usage")).toBeTrue()
    expect(M.history.seasonSet).toBeNil()
  end)
end)

describe("before the new season nothing changes", function()
  it("a new text replaces the old one, as before, and nothing is marked or said", function()
    setup(2)
    M._learnBoon("Hawk Eyes", "You see very far.", "rare")
    expect(hawk().description).toBe("You see very far.")
    expect(hawk().baseSeason).toBeNil()
    expect(hawk().changedSeason).toBeNil()
    expect(#said).toBe(0)
  end)

  it("a whole contemplate with no conflicts does not remove a conflict", function()
    setup(2, { description = "d", conflictsWith = { "Ogre's Speed" }, contemplatedAt = 1 })
    M._learnBoon("Hawk Eyes", "d", "common", 2, { whole = true })
    expect(hawk().conflictsWith[1]).toBe("Ogre's Speed")
  end)
end)

describe("in the new season a change is found and said once", function()
  it("the same text: seen in Season 3, not changed", function()
    setup(3)
    M._learnBoon("Hawk Eyes", "You  see far!", "common")   -- spacing and marks do not count
    expect(hawk().seenSeason).toBe(3)
    expect(hawk().changedSeason).toBeNil()
    expect(#said).toBe(0)
  end)

  it("a new text: marked, the old text kept, one line with both", function()
    setup(3)
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(hawk().changedSeason).toBe(3)
    expect(hawk().baseDescription).toBe("You see far.")
    expect(hawk().description).toBe("You see through walls.")
    expect(#said).toBe(1)
    expect(said[1]).toContain("Hawk Eyes")
    expect(said[1]).toContain("has CHANGED -- its text")
    expect(said[1]).toContain("was: You see far.")
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(#said).toBe(1)
  end)

  it("a text seen before the real start (the date says 3 from midnight) does not hide a later change", function()
    setup(3)
    M._learnBoon("Hawk Eyes", "You see far.", "common")
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(hawk().changedSeason).toBe(3)
    expect(hawk().baseDescription).toBe("You see far.")
  end)

  it("a new rarity, with no text in the same call", function()
    setup(3)
    M._learnBoon("Hawk Eyes", nil, "Rare")
    expect(hawk().changedSeason).toBe(3)
    expect(said[1]).toContain("its rarity (common -> Rare)")
    expect(hawk().seenSeason).toBeNil()                    -- a rarity alone is not the text
  end)

  it("maximum echoes: a real count is compared, a floor is not", function()
    setup(3, { description = "d", maxEchoes = 3 })
    M._learnBoon("Hawk Eyes", "d", nil, 1, { echoFloor = true })
    expect(hawk().changedSeason).toBeNil()
    M._learnBoon("Hawk Eyes", "d", nil, 5, {})
    expect(hawk().changedSeason).toBe(3)
    expect(said[1]).toContain("its maximum echoes (3 -> 5)")
  end)

  it("a recipe", function()
    setup(3, { description = "d", unlockedBy = "Ogre's Speed + Ogre's Strike" })
    M._learnBoon("Hawk Eyes", "d", nil, nil, { unlockedBy = "Ogre's Speed + Ogre's Defence" })
    expect(said[1]).toContain("its recipe")
  end)

  it("a conflict that the game removed: a whole contemplate removes it and says so", function()
    setup(3, { description = "d", conflictsWith = { "Ogre's Speed" }, contemplatedAt = 1 })
    M._learnBoon("Hawk Eyes", "d", "common", 2, { whole = true })
    expect(hawk().conflictsWith).toBeNil()
    expect(hawk().baseConflicts[1]).toBe("Ogre's Speed")
    expect(said[1]).toContain("its conflicts (Ogre's Speed -> none)")
  end)

  it("the offer screen is not a whole record: it removes no conflict", function()
    setup(3, { description = "d", conflictsWith = { "Ogre's Speed" }, contemplatedAt = 1 })
    M._learnBoon("Hawk Eyes", "d", "common")
    expect(hawk().conflictsWith[1]).toBe("Ogre's Speed")
  end)

  it("a boon we never knew is NEW, said once", function()
    setup(3)
    M._learnBoon("Tidal Shift", "Waves obey you.", "rare")
    local r = M.history.boonLibrary["Tidal Shift"]
    expect(r.newSeason).toBe(3)
    expect(said[1]).toContain("Tidal Shift")
    expect(said[1]).toContain("is a NEW boon")
    M._learnBoon("Tidal Shift", "Waves obey you more.", "rare")
    expect(#said).toBe(1)
  end)

  it("an echo offer has its own key and is never NEW", function()
    setup(3)
    M._learnBoon("(ECHO) Hawk Eyes", "You see far.", "common")
    expect(M.history.boonLibrary["(ECHO) Hawk Eyes"].newSeason).toBeNil()
    expect(#said).toBe(0)
  end)
end)

describe("the marks survive the catalogue file", function()
  it("each field of the detector is merged back with its type", function()
    setup(3)
    M._learnBoon("Hawk Eyes", "You see through walls.", "rare", 2, {})
    local rec = hawk()
    rec.baseConflicts, rec.baseConflictsKnown = { "Ogre's Speed" }, true
    local copy = {}
    for k, v in pairs(rec) do copy[k] = v end
    M.history.boonLibrary = {}
    M._boonDbMerge({ ["Hawk Eyes"] = copy })
    local back = hawk()
    for _, f in ipairs({ "seenSeason", "baseSeason", "baseDescription", "baseRarity", "changedSeason",
                         "baseConflictsKnown" }) do
      expect(back[f]).toBe(rec[f])
    end
    expect(back.baseConflicts[1]).toBe("Ogre's Speed")
  end)
end)

describe("`mnem season` lists what the season did", function()
  it("the changed boon with both texts, the new one, and how many are not seen yet", function()
    setup(3)
    M.history.boonLibrary["Iron Throat"] = { description = "Resist asphyxiation." }
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    M._learnBoon("Tidal Shift", "Waves obey you.", "rare")
    M.reportSeason(false)
    expect(heard("Mnemosyne season 3")).toBeTrue()
    expect(shown("Changed in Season 3 (1)")).toBeTrue()
    expect(shown("was: You see far.")).toBeTrue()
    expect(shown("New in Season 3 (1):<reset> Tidal Shift")).toBeTrue()
    expect(shown("Not yet seen in Season 3: <white>1<grey> of 2")).toBeTrue()
    printed = {}
    M.reportSeason(true)
    expect(shown("Iron Throat")).toBeTrue()
    expect(shown("Hawk Eyes")).toBeFalse()
  end)

  it("before the season it says when the comparison starts", function()
    setup(2)
    M.reportSeason(false)
    expect(heard("Season 3 starts on 2099-01-01")).toBeTrue()
  end)
end)
end)

for name, s in pairs(SAVED) do _G[name] = s.v end
if not ok then error(err, 0) end
