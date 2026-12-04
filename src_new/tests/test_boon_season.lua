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
local REAL_STARTS = M.seasonStarts()

local FUTURE = { { season = 3, year = 2099, month = 1, day = 1 } }
local PAST = { { season = 3, year = 2000, month = 1, day = 1 } }
local tmr = os.date("*t", os.time() + 24 * 60 * 60)
local TOMORROW = { { season = 3, year = tmr.year, month = tmr.month, day = tmr.day } } -- the detector's day early

-- A catalogue with one boon from Season 2; the date says `season` (3, 2, or "eve": Season 3 starts tomorrow).
local function setup(season, rec)
  said, printed = {}, {}
  M._setSeasonStarts((season == 3 and PAST) or (season == "eve" and TOMORROW) or FUTURE)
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
    M._setSeasonStarts({ { season = 3, year = 2026, month = 12, day = 18 } })
    expect(M.seasonByDate(os.time({ year = 2026, month = 12, day = 17, hour = 23, min = 59 }))).toBe(2)
    expect(M.seasonByDate(os.time({ year = 2026, month = 12, day = 18, hour = 0 }))).toBe(3)
  end)

  it("`mnem season 3` sets it and moves the open climb; `auto` goes back to the date for the next climb", function()
    setup(2)
    M.run.active = true
    M.seasonCommand("3")
    local s, how = M.season()
    expect(s).toBe(3)
    expect(how).toBe("set by hand")
    expect(M.history.runSeasons[10]).toBe(3)
    M.seasonCommand("auto")
    expect((M.season())).toBe(2)
    -- Review of v4.7.599: `auto` after the start would have put a climb that began before it in the new season.
    expect(M.history.runSeasons[10]).toBe(3)
  end)

  it("a closed climb keeps its season when it is set by hand", function()
    setup(2)
    M.history.runSeasons[10] = 2
    M.seasonCommand("3")
    expect(M.history.runSeasons[10]).toBe(2)
  end)

  it("a word that is not a season, or a season far past the known ones, gets the usage line", function()
    setup(2)
    M.seasonCommand("three")
    expect(heard("Usage")).toBeTrue()
    expect(M.history.seasonSet).toBeNil()
    said = {}
    M.seasonCommand("33") -- a typo; the highest is the last known season + 1
    expect(heard("Usage")).toBeTrue()
    expect(M.history.seasonSet).toBeNil()
    M.seasonCommand("4")
    expect(M.history.seasonSet).toBe(4)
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

-- The review of v4.7.599 (four reviewers, 2026-12-03): each route by which the detector missed or invented a change.
describe("the detector goes by the date, a day early; a season set by hand raises it only to a known season", function()
  it("a change the game makes before our midnight is caught (a player west of the launch)", function()
    setup("eve")
    expect((M.season())).toBe(2)
    expect(M.detectSeason()).toBe(3)
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(hawk().changedSeason).toBe(3)
    expect(hawk().baseDescription).toBe("You see far.")
  end)

  it("on the eve a sighting is not 'seen in the season', and an unknown boon is not NEW yet", function()
    setup("eve")
    M._learnBoon("Hawk Eyes", "You see far.", "common")
    expect(hawk().seenSeason).toBeNil()
    expect(#said).toBe(0)
    M._learnBoon("Tidal Shift", "Waves obey you.", "rare")
    M._learnBoon("Tidal Shift", "Waves obey you.", "rare") -- the offer screen learns each boon twice
    local r = M.history.boonLibrary["Tidal Shift"]
    expect(r.newSeason).toBeNil()
    expect(r.baseSeason).toBeNil()
    expect(r.unknownSeason).toBe(3)
    expect(#said).toBe(1) -- once: an unknown boon is the first sign that the season has begun
    expect(said[1]).toContain("If Season 3 has begun, type")
  end)

  -- Review of v4.7.602: the text stored on the eve made the boon "known", so it was never NEW.
  it("a boon first seen on the eve is NEW at its first sighting in the season", function()
    setup("eve")
    M._learnBoon("Tidal Shift", "Waves obey you.", "rare")
    M._setSeasonStarts(PAST) -- the season has come; the record from the eve stays
    said = {}
    M._learnBoon("Tidal Shift", "Waves obey you.", "rare")
    local r = M.history.boonLibrary["Tidal Shift"]
    expect(r.newSeason).toBe(3)
    expect(r.unknownSeason).toBeNil()
    expect(said[1]).toContain("is a NEW boon")
    M.reportSeason(false)
    expect(shown("New in Season 3 (1):<reset> Tidal Shift")).toBeTrue()
  end)

  it("`mnem season` lists a boon seen on the eve and not yet in the season", function()
    setup("eve")
    M._learnBoon("Tidal Shift", "Waves obey you.", "rare")
    M.reportSeason(false)
    expect(shown("Not known, seen before the climb's season came (1):<reset> Tidal Shift")).toBeTrue()
  end)

  it("`mnem season 3` on the eve makes it NEW at once (the game began before our midnight)", function()
    setup("eve")
    M.seasonCommand("3")
    said = {}
    M._learnBoon("Tidal Shift", "Waves obey you.", "rare")
    expect(M.history.boonLibrary["Tidal Shift"].newSeason).toBe(3)
  end)

  it("`mnem season 2` on the day does not hide a change, and `auto` does not make the new text the base", function()
    setup(3)
    M.seasonCommand("2")
    said = {}
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(hawk().changedSeason).toBe(3)
    M.seasonCommand("auto")
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(hawk().baseDescription).toBe("You see far.")
    expect(hawk().changedSeason).toBe(3)
  end)

  -- Review of v4.7.602: a hand season above the real one moved the base to the changed text, and `auto` then
  -- took the CHANGED mark away; the Season 2 text was gone.
  it("a season set too high and taken back keeps the change and the old text", function()
    setup(3)
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(hawk().changedSeason).toBe(3)
    M.seasonCommand("4")
    expect(M.detectSeason()).toBe(3)
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    M.seasonCommand("auto")
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(hawk().changedSeason).toBe(3)
    expect(hawk().baseDescription).toBe("You see far.")
    expect(hawk().baseSeason).toBe(3)
  end)

  it("a release that moves a start later does not make the changed values the base", function()
    setup(3)
    M._setSeasonStarts({ PAST[1], { season = 4, year = 2000, month = 6, day = 1 } })
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")  -- Season 4: base "You see far."
    expect(hawk().baseSeason).toBe(4)
    M._setSeasonStarts({ PAST[1], { season = 4, year = 2099, month = 6, day = 1 } })
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")  -- Season 3 again
    expect(hawk().baseDescription).toBe("You see far.")
    expect(hawk().baseSeason).toBe(4)
  end)

  -- The second review of v4.7.602: the game can start a season days before its date. A hand season up to the
  -- highest season the code knows moves the detector; the old values stay the base.
  it("`mnem season 3` days before the start finds a change against the Season 2 text", function()
    setup(2)
    M.seasonCommand("3")
    expect(M.detectSeason()).toBe(3)
    said = {}
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(hawk().changedSeason).toBe(3)
    expect(hawk().baseDescription).toBe("You see far.")
    expect(said[1]).toContain("has CHANGED")
  end)

  it("a base taken in a later season does not take back the mark of the season before", function()
    setup(3)
    local starts = M._setSeasonStarts({ PAST[1], { season = 4, year = 2099, month = 1, day = 1 } })
    local ok2, err2 = pcall(function()
      M._learnBoon("Hawk Eyes", "You see through walls.", "common")
      expect(hawk().changedSeason).toBe(3)
      M.seasonCommand("4")
      expect(M.detectSeason()).toBe(4)
      M._learnBoon("Hawk Eyes", "You see through walls.", "common")  -- the base of Season 4 is this text
      expect(hawk().changedSeason).toBe(3)
      M.seasonCommand("auto")
      M._learnBoon("Hawk Eyes", "You see through walls.", "common")
      expect(hawk().changedSeason).toBe(3)
    end)
    M._setSeasonStarts(starts)
    if not ok2 then error(err2, 0) end
  end)

  it("a boon seen on the eve that a release names as old is known in the season, not 'seen before'", function()
    setup("eve")
    M._learnBoon("Ogre's Speed", "Faster.", "uncommon")
    expect(M.history.boonLibrary["Ogre's Speed"].unknownSeason).toBe(3)
    M._setSeasonStarts(PAST)
    local real = M.boonOfSeason2
    M.boonOfSeason2 = function(n) return n == "Ogre's Speed" end
    local ok2, err2 = pcall(M._learnBoon, "Ogre's Speed", "Faster.", "uncommon")
    M.boonOfSeason2 = real
    if not ok2 then error(err2, 0) end
    local r = M.history.boonLibrary["Ogre's Speed"]
    expect(r.unknownSeason).toBeNil()
    expect(r.newSeason).toBeNil()
    expect(r.baseSeason).toBe(3)
    printed = {}
    M.reportSeason(false)
    expect(shown("seen before the climb's season came")).toBeFalse()
  end)

  -- Review of v4.7.602: a season set by hand stayed for good.
  it("a season set by hand ends at a climb start when the date has reached it", function()
    setup("eve")
    M.seasonCommand("3")
    M._setSeasonStarts(PAST)
    said = {}
    M._historyNewRun()
    expect(M.history.seasonSet).toBeNil()
    expect(M.history.runSeasons[11]).toBe(3)
    expect(#said).toBe(0)
  end)

  it("a season set by hand above the date stays until the date reaches it, and each climb start says so", function()
    setup(2)
    M.seasonCommand("3")
    said = {}
    M._historyNewRun()
    expect(M.history.seasonSet).toBe(3)
    expect(M.history.runSeasons[11]).toBe(3)
    expect(said[1]).toContain("This climb is in Season 3 (set by hand); the date says Season 2")
  end)

  it("a season set by hand below the date stays, and each climb start says so", function()
    setup(3)
    M.seasonCommand("2")
    said = {}
    M._historyNewRun()
    expect(M.history.seasonSet).toBe(2)
    expect(M.history.runSeasons[11]).toBe(2)
    expect(said[1]).toContain("This climb is in Season 2 (set by hand)")
  end)

  it("a boon of the old seasons that the catalogue lacks is not NEW (a new install knows only the seed)", function()
    setup(3)
    local real = M.boonOfSeason2
    M.boonOfSeason2 = function(n) return n == "Ogre's Speed" end
    local ok2, err2 = pcall(M._learnBoon, "Ogre's Speed", "Faster.", "uncommon")
    M.boonOfSeason2 = real
    if not ok2 then error(err2, 0) end
    expect(M.history.boonLibrary["Ogre's Speed"].newSeason).toBeNil()
    expect(#said).toBe(0)
  end)
end)

describe("a change that the detector missed or kept too long", function()
  it("a recipe longer than 60 characters is compared as a list", function()
    setup(3, { description = "d", unlocksFrom = { "Azure Scales", "Crimson Scales" } })
    M._learnBoon("Hawk Eyes", "d", nil, nil, { unlocksFrom = { "Azure Scales", "Golden Scales" } })
    expect(hawk().changedSeason).toBe(3)
    expect(said[1]).toContain("its recipe (Azure Scales, Crimson Scales -> Azure Scales, Golden Scales)")
    said = {}
    M._learnBoon("Hawk Eyes", "d", nil, nil, { unlocksFrom = { "Golden Scales", "Azure Scales" } })
    expect(#said).toBe(0) -- the same list in another order: already said
  end)

  it("the CHANGED mark goes when the game returns to the old values", function()
    setup(3)
    M._learnBoon("Hawk Eyes", "You see through walls.", "common")
    expect(hawk().changedSeason).toBe(3)
    M._learnBoon("Hawk Eyes", "You see far.", "common")
    expect(hawk().changedSeason).toBeNil()
  end)

  it("the recipe base and the eve's unknown mark survive the catalogue file", function()
    setup(3, { description = "d", unlocksFrom = { "Azure Scales", "Crimson Scales" } })
    M._learnBoon("Hawk Eyes", "d")
    local copy = {}
    for k, v in pairs(hawk()) do copy[k] = v end
    copy.unknownSeason = 3
    M.history.boonLibrary = {}
    M._boonDbMerge({ ["Hawk Eyes"] = copy })
    expect(hawk().baseUnlocksFrom[2]).toBe("Crimson Scales")
    expect(hawk().unknownSeason).toBe(3)
  end)
end)
end)

M._setSeasonStarts(REAL_STARTS)
for name, s in pairs(SAVED) do _G[name] = s.v end
if not ok then error(err, 0) end
