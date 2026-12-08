--- test_boon_bands.lua -- the boon advisor's kind bands (014, vNEXT) and their live trial.
---
--- The maintainer's order as bands, decided by the boon debate and approved 2026-12-08 (every band "Agreed"; "Proceed with
--- your recommendations" on the result and the live trial): docs/plans/boon-bands.md. Band, inner points, moves, the margin,
--- the reroll hint, the trial's arm, and PARITY: 20 real screens of the debate's replay (screens.json), whose top the Python
--- reference (`_common.v2` with the v6 options, and the band-4 cap) computed, must have the same top here.
--- Real code: mnemosyne/010 (the seed) and 014 (the advisor); the wade log's analysis is a stub (ataxiaWades.boonStat).

require("mock_mudlet")

local SAVED = {}
local function setGlobal(name, value)
  if SAVED[name] == nil then SAVED[name] = { v = _G[name] } end
  _G[name] = value
end

local STATS = {}   -- boon -> { verdict, wades, offered, taken }: what ataxiaWades.boonStat answers
setGlobal("ataxia", { settings = {}, mnemosyne = {} })
setGlobal("gmcp", { Char = { Status = { class = "Magi" } } })
setGlobal("ataxiaWades", { boonStat = function(n) return STATS[n] end })
dofile("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/010_Boon_Seed.lua")
dofile("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/014_Boon_Advisor.lua")
local M = ataxia.mnemosyne
local W = M.BOON_WEIGHTS

-- One scored option, as M.scoreBoon returns it: parts {{pts, why}}, the score their sum (or `score`).
local function opt(name, parts, extra)
  local r = { name = name, parts = {}, score = 0, rec = {}, conflicts = {}, effects = {}, flags = {}, rates = {} }
  for _, p in ipairs(parts) do
    r.parts[#r.parts + 1] = { pts = p[1], why = p[2] }
    r.score = r.score + p[1]
  end
  for k, v in pairs(extra or {}) do r[k] = v end
  return r
end
local function band(r, ctx, stat) return M.bandOf(r, ctx or { held = {} }, W, stat) end

describe("the bands, tested in order", function()
  it("band 0, dead: a conflict, inert, Death's Demise beside Gravedigger, an immunity we already have and nothing else", function()
    expect((band(opt("A", { { 30, "Defence" }, { -100, "conflicts with B" } }, { blocked = "conflicts with B" })))).toBe(0)
    expect((band(opt("A", { { 12, "Utility" }, { -60, "inert without the spider" } })))).toBe(0)
    local dd = opt("Death's Demise", { { 30, "Defence" } })
    expect((band(dd, { held = { Gravedigger = true } }))).toBe(0)
    expect((band(opt("A", { { 12, "Utility" }, { -20, "nothing new" } })))).toBe(0)
  end)

  it("a redundant immunity with another benefit (Defence, a resistance, a stat, a proc) is not dead", function()
    expect((band(opt("A", { { 30, "Defence" }, { -20, "nothing new" } })))).toBe(3)
    expect((band(opt("A", { { 12, "Utility" }, { -20, "nothing new" }, { 10, "+10% Fire resistance" } })))).toBe(1)
    expect((band(opt("A", { { 12, "Utility" }, { -20, "nothing new" }, { 2, "+1 strength" } })))).toBe(1)
    expect((band(opt("A", { { 12, "Utility" }, { -20, "nothing new" }, { 10, "5% recklessness on hit" } })))).toBe(1)
  end)

  it("band 5, health: Death's Demise and Gravedigger, echoes too; both on one screen are both band 5", function()
    expect((band(opt("Death's Demise", { { 30, "Defence" }, { 150, "top tier: max health up to 133%" } })))).toBe(5)
    expect((band(opt("Gravedigger", { { 30, "Defence" } }, { echo = true })))).toBe(5)
  end)

  it("Restoration: band 4.5 under 50% health, 0.75 at full health", function()
    local resto = opt("Restoration", { { 8, "restores resources" } }, { restore = true })
    expect((band(resto, { held = {}, hp = 30 }))).toBe(4.5)
    expect((band(resto, { held = {}, hp = 90 }))).toBe(0.75)
    expect((band(resto, { held = {} }))).toBe(0.75)
  end)

  it("band 0.5, costly: a permanent affliction we are not immune to, no herb healing, no shields, a bad class fit", function()
    expect((band(opt("A", { { 30, "Defence" }, { -50, "costs stupidity and you are not immune" } })))).toBe(0.5)
    expect((band(opt("A", { { 12, "Utility" }, { -30, "costs healing from moss and potash" } })))).toBe(0.5)
    expect((band(opt("A", { { 15, "Offence" }, { -50, "no shields: we used one in 15% of ripples (1 of 7, 3 wades)" } })))).toBe(0.5)
    expect((band(opt("A", { { 15, "Offence" }, { -20, "worse for magi: Staffcast is the Magi bash swing" } })))).toBe(0.5)
    -- a costly legendary is band 0.5 too (the plan's edge case)
    expect((band(opt("A", { { 15, "Offence" }, { 40, "legendary" }, { -40, "rarity does not buy a cost you are not immune to" },
      { -35, "costs stuttering and you are not immune" } }, { rec = { rarity = "legendary" } })))).toBe(0.5)
    -- a stat traded away is no cost band: it stays in the inner points
    expect((band(opt("A", { { 12, "Utility" }, { -2, "costs 2% critical strike chance" } })))).toBe(1)
  end)

  it("band 4 legendary, 3 defence (and Maklak's Promise with its escape wall), 2 immunity, 1 other", function()
    expect((band(opt("Unhurried", { { 12, "Utility" }, { 40, "legendary" }, { 20, "immune to impatience" } }, { rec = { rarity = "legendary" } })))).toBe(4)
    expect((band(opt("A", { { 30, "Defence" } })))).toBe(3)
    expect((band(opt("Maklak's Promise", { { 12, "Utility" }, { 50, "a defence for us: our icewall stops the followers when we escape" } })))).toBe(3)
    expect((band(opt("Maklak's Promise", { { 12, "Utility" } })))).toBe(1)
    expect((band(opt("A", { { 12, "Utility" }, { 20, "immune to dementia" } })))).toBe(2)
    expect((band(opt("A", { { 15, "Offence" }, { 4, "+5% damage" } })))).toBe(1)
    expect((band(opt("A", { { 10, "category unknown" } })))).toBe(1)
  end)
end)

describe("the inner points", function()
  it("are the score less the category part and Death's Demise's top tier", function()
    local _, inner = band(opt("A", { { 30, "Defence" }, { 5, "uncommon" }, { 10, "+10% Fire resistance" } }))
    expect(inner).toBe(15)
    local _, dd = band(opt("Death's Demise", { { 30, "Defence" }, { 150, "top tier: max health up to 177%" }, { 50, "echoed: 177% (the first copy 133%)" } }))
    expect(dd).toBe(50)
  end)

  it("in band 4 also less a legendary rarity and its cancel; outside band 4 a mythical rarity stays", function()
    local _, leg = band(opt("A", { { 15, "Offence" }, { 40, "legendary" }, { 4, "+5% damage" } }, { rec = { rarity = "legendary" } }))
    expect(leg).toBe(4)
    local _, myth = band(opt("A", { { 15, "Offence" }, { 50, "mythical" }, { 4, "+5% damage" } }, { rec = { rarity = "mythical" } }))
    expect(myth).toBe(54)
  end)

  it("are not clamped: a negative inner stays negative", function()
    local _, inner = band(opt("A", { { 12, "Utility" }, { -9, "costs 9% critical strike chance" } }))
    expect(inner).toBe(-9)
  end)
end)

describe("the moves", function()
  local imm = function() return opt("A", { { 12, "Utility" }, { 20, "immune to dementia" } }) end
  it("a good verdict from 10 wades moves one band up; from 9 it does not", function()
    expect((band(imm(), nil, { verdict = "good", wades = 10 }))).toBe(3)
    expect((band(imm(), nil, { verdict = "good", wades = 9 }))).toBe(2)
  end)

  it("a bad verdict moves one band down; on band 1 it is -30 inner instead", function()
    expect((band(opt("A", { { 30, "Defence" } }), nil, { verdict = "bad", wades = 12 }))).toBe(2)
    local b, inner = band(opt("A", { { 15, "Offence" }, { 4, "+5% damage" } }), nil, { verdict = "bad", wades = 12 })
    expect(b).toBe(1)
    expect(inner).toBe(4 - 30)
  end)

  it("an immunity that ends a permanent affliction we carry: +1, and a bad verdict does not undo it", function()
    local r = function() return opt("Outlaw", { { 12, "Utility" }, { 35, "ends the permanent stupidity of Corrupted Mind" } }) end
    expect((band(r()))).toBe(3)
    expect((band(r(), nil, { verdict = "bad", wades = 20 }))).toBe(3)
  end)

  it("Obligate Carnivore not held: +1; any -1 wins over a +1", function()
    local oc = function() return opt("Obligate Carnivore", { { 12, "Utility" }, { 60, "food from corpses: no outside food in deep wades" } }) end
    expect((band(oc()))).toBe(2)
    local def = opt("A", { { 30, "Defence" }, { 35, "ends the permanent asthma of X" } })
    expect((band(def, nil, { verdict = "bad", wades = 20 }))).toBe(4) -- the ended permanent affliction blocks the bad move
    local oc2 = oc()
    oc2.parts[1] = { pts = 30, why = "Defence" }
    expect((band(oc2, nil, { verdict = "bad", wades = 20 }))).toBe(2) -- +1 food, -1 verdict: the -1 wins
  end)

  it("band 4 never enters band 5: a +1 there is +30 inner (the cap)", function()
    local b, inner, info = band(opt("A", { { 30, "Defence" }, { 40, "legendary" }, { 10, "+10% Fire resistance" } },
      { rec = { rarity = "legendary" } }), nil, { verdict = "good", wades = 15 })
    expect(b).toBe(4)
    expect(inner).toBe(10 + 30)
    expect(info.moves[1]).toContain("band 4 stays")
  end)

  it("bands 0, 0.5, 0.75, 4.5 and 5 never move", function()
    local good, bad = { verdict = "good", wades = 30 }, { verdict = "bad", wades = 30 }
    expect((band(opt("Death's Demise", { { 30, "Defence" } }), nil, bad))).toBe(5)
    expect((band(opt("A", { { 12, "Utility" }, { -30, "costs healing from moss and potash" } }), nil, good))).toBe(0.5)
    expect((band(opt("Restoration", { { 8, "restores resources" } }, { restore = true }), nil, good))).toBe(0.75)
    expect((band(opt("A", { { 12, "Utility" }, { -20, "nothing new" } }), nil, good))).toBe(0)
  end)
end)

describe("the order, the margin and the RECOMMEND", function()
  it("sorts by (band, inner), highest first, ties by name", function()
    local out = M.applyBands({
      opt("Zeta", { { 30, "Defence" }, { 10, "+10% Cold resistance" } }),
      opt("Alpha", { { 30, "Defence" }, { 10, "+10% Fire resistance" } }),
      opt("Imm", { { 12, "Utility" }, { 40, "immune to x, y" } }),
      opt("Leg", { { 15, "Offence" }, { 40, "legendary" } }, { rec = { rarity = "legendary" } }),
    }, { held = {} }, W)
    expect(out[1].name).toBe("Leg")
    expect(out[2].name).toBe("Alpha")
    expect(out[3].name).toBe("Zeta")
    expect(out[4].name).toBe("Imm")
  end)

  it("band 0 sets r.blocked, so a dead option never takes the RECOMMEND", function()
    local out = M.applyBands({
      opt("Gravedigger", { { 30, "Defence" }, { 150, "top tier: x" } }),
      opt("B", { { 15, "Offence" } }),
    }, { held = { ["Death's Demise"] = true } }, W)
    expect(out[2].name).toBe("Gravedigger")
    expect(out[2].blocked).toContain("pointless beside Death's Demise")
    local best = M.recommendOf(out)
    expect(best.name).toBe("B")
  end)

  it("the margin reads 'band X vs band Y', or the inner gap inside one band", function()
    expect(M.bandMargin({ band = 3, inner = 5 }, { band = 2, inner = 40 })).toBe("band 3 vs band 2")
    expect(M.bandMargin({ band = 2, inner = 40 }, { band = 2, inner = 28 })).toBe("by 12 inside band 2")
  end)

  it("the reroll hint: all dead, a costly or full-health Restoration best, a weak or bad band-1 best", function()
    local function ranked(list, held) return M.applyBands(list, { held = held or {} }, W) end
    expect(M.bandRerollHint(ranked({ opt("A", { { 12, "Utility" }, { -20, "nothing new" } }) }), W)).toBe(true)
    expect(M.bandRerollHint(ranked({ opt("A", { { 12, "Utility" }, { -30, "costs healing from moss and potash" } }),
      opt("Restoration", { { 8, "restores resources" } }, { restore = true }) }), W)).toBe(true)
    expect(M.bandRerollHint(ranked({ opt("Restoration", { { 8, "restores resources" } }, { restore = true }) }), W)).toBe(true)
    expect(M.bandRerollHint(ranked({ opt("A", { { 15, "Offence" }, { 4, "+5% damage" } }) }), W)).toBe(true)   -- 19 < 25
    expect(M.bandRerollHint(ranked({ opt("A", { { 15, "Offence" }, { 40, "+50% damage" } }) }), W)).toBe(false)
    STATS["A"] = { verdict = "bad", wades = 12 }
    expect(M.bandRerollHint(ranked({ opt("A", { { 15, "Offence" }, { 40, "+50% damage" } }) }), W)).toBe(true)
    STATS["A"] = nil
    expect(M.bandRerollHint(ranked({ opt("A", { { 12, "Utility" }, { 20, "immune to dementia" } }) }), W)).toBe(false)
  end)
end)

describe("rankOffer: off is today's sort, exactly", function()
  it("bands=false sorts by score, ties by name, and sets no band or block", function()
    local real = M.scoreBoon
    M.scoreBoon = function(n)
      if n == "Dead" then return opt("Dead", { { 12, "Utility" }, { -20, "nothing new" }, { 40, "x" } }) end
      if n == "Leg" then return opt("Leg", { { 15, "Offence" }, { 40, "legendary" } }, { rec = { rarity = "legendary" } }) end
      return opt(n, { { 30, "Defence" }, { 30, "y" } })
    end
    local ok, err = pcall(function()
      local off = M.rankOffer({ "Leg", "Dead", "Def" }, { held = {} }, W, false)
      expect(off[1].name).toBe("Def")
      expect(off[2].name).toBe("Leg")
      expect(off[3].name).toBe("Dead")
      expect(off[3].blocked).toBeNil()
      expect(off[1].band).toBeNil()
      local on = M.rankOffer({ "Leg", "Dead", "Def" }, { held = {} }, W, true)
      expect(on[1].name).toBe("Leg")
      expect(on[3].name).toBe("Dead")
      expect(on[3].blocked).toContain("already have")
      -- the other order's RECOMMEND, on copies: the screen's own rows keep theirs
      expect(M.otherRecommend(on, { held = {} }, W, false)).toBe("Def")
      expect(on[1].name).toBe("Leg")
      expect(M.otherRecommend(off, { held = {} }, W, true)).toBe("Leg")
      expect(off[3].blocked).toBeNil()
    end)
    M.scoreBoon = real
    assert(ok, err)
  end)

  it("the herb-healing cost skips a held boon's echo (as the shield cost)", function()
    local base = { held = {}, cats = {}, resists = {}, immune = {} }
    -- 004's name rule (not loaded here): "(ECHO) X" is the boon X
    local realBase = M._baseBoonName
    M._baseBoonName = function(n) return (n:gsub("^%(ECHO%)%s*", "")) end
    local fresh = M.scoreBoon("Elixir Addict", base, M.boonWeights())
    local echo = M.scoreBoon("(ECHO) Elixir Addict", { held = { ["Elixir Addict"] = true }, cats = {}, resists = {}, immune = {} }, M.boonWeights())
    local unheld = M.scoreBoon("(ECHO) Elixir Addict", base, M.boonWeights())
    M._baseBoonName = realBase
    expect(echo.name).toBe("Elixir Addict")
    local function has(r) for _, p in ipairs(r.parts) do if p.why == "costs healing from moss and potash" then return true end end return false end
    expect(has(fresh)).toBe(true)
    expect(has(echo)).toBe(false)
    expect(has(unheld)).toBe(true)   -- an echo offered while we do not hold the boon still pays

  end)
end)

describe("the live trial", function()
  local function fresh(class)
    gmcp.Char.Status.class = class
    M.run = { active = true }
    M.history = { run = (M.history and M.history.run or 0) + 1 }
  end
  local realClimb, realSeason = M._climbOpen, M.season

  it("draws in pairs inside (class, season): on, off, off, on, on, off; another class has its own pairs", function()
    M.bandTrial = {}
    M._climbOpen = function() return nil end
    M.season = function() return 3, "from the date" end
    local arms = {}
    for _ = 1, 6 do
      fresh("Magi")
      arms[#arms + 1] = tostring((M.bandRankOn(true)))
    end
    expect(table.concat(arms, ",")).toBe("true,false,false,true,true,false")
    fresh("Monk")
    expect((M.bandRankOn(true))).toBe(true)
    expect(M.bandTrial["magi|3"]).toBe(6)
    expect(M.bandTrial["monk|3"]).toBe(1)
    M.season = function() return 4, "from the date" end
    fresh("Magi")
    expect((M.bandRankOn(true))).toBe(true)  -- a new season starts its own pairs
    M._climbOpen, M.season = realClimb, realSeason
  end)

  it("keeps the arm for the wade, stores it on the run and the climb, and never writes the setting", function()
    M.bandTrial = {}
    local climb = { run = 0 }
    M._climbOpen = function() return climb end
    M.season = function() return 3 end
    fresh("Magi")
    climb.run = M.history.run
    local arm, how = M.bandRankOn(true)
    expect(arm).toBe(true)
    expect(how).toBe("trial")
    expect(M.run.bandRank).toBe(true)
    expect(climb.bandRank).toBe(true)
    expect(ataxia.settings.mnemBandRank).toBeNil()
    expect((M.bandRankOn(true))).toBe(true)          -- the second screen: the same arm, no new draw
    expect(M.bandTrial["magi|3"]).toBe(1)
    -- a reload clears the run (002 _resetRun); the paused climb gives the arm back
    M.run = { active = true }
    expect((M.bandRankOn(false))).toBe(true)
    expect(M.bandTrial["magi|3"]).toBe(1)
    -- a run that the arm does not belong to (a new climb number) draws again
    M._climbOpen = function() return nil end
    M.history.run = M.history.run + 1
    expect((M.bandRankOn(true))).toBe(false)
    M._climbOpen, M.season = realClimb, realSeason
  end)

  it("a saved true or false is obeyed, with no draw; outside a wade, off", function()
    M.bandTrial = {}
    fresh("Magi")
    ataxia.settings.mnemBandRank = true
    local a, h = M.bandRankOn(true)
    expect(a).toBe(true); expect(h).toBe("setting")
    ataxia.settings.mnemBandRank = false
    a, h = M.bandRankOn(true)
    expect(a).toBe(false); expect(h).toBe("setting")
    expect(next(M.bandTrial)).toBeNil()
    ataxia.settings.mnemBandRank = nil
    M.run = { active = false }
    a, h = M.bandRankOn(true)
    expect(a).toBe(false); expect(h).toBe("no wade")
    expect(next(M.bandTrial)).toBeNil()
  end)

  it("the boon screen says the arm once a wade and writes one band row a screen", function()
    M.bandTrial = {}
    M._climbOpen = function() return nil end
    M.season = function() return 3 end
    fresh("Magi")
    local rows, said = {}, {}
    local realW, realScore, realEcho = ataxiaWades, M.scoreBoon, M.echo
    ataxiaWades = { boonStat = function() return nil end,
                    onBand = function(arm, b, t, how) rows[#rows + 1] = { arm, b, t, how } end }
    M.echo = function(t) said[#said + 1] = t end
    M.scoreBoon = function(n)
      if n == "Leg" then return opt("Leg", { { 15, "Offence" }, { 40, "legendary" } }) end
      return opt(n, { { 30, "Defence" }, { 30, "y" } })
    end
    M.rarityBadge = M.rarityBadge or function() return "" end
    local ok, err = pcall(function()
      M.offerSummary({ "Leg", "Def" })
      M.offerSummary({ "Leg", "Def" })
    end)
    ataxiaWades, M.scoreBoon, M.echo = realW, realScore, realEcho
    M._climbOpen, M.season = realClimb, realSeason
    assert(ok, err)
    local trial = 0
    for _, t in ipairs(said) do if t:find("Boon bands trial", 1, true) then trial = trial + 1 end end
    expect(trial).toBe(1)
    expect(#rows).toBe(2)
    expect(rows[1][1]).toBe(true)          -- the first draw of a cell is on
    expect(rows[1][2]).toBe("Leg")         -- the band RECOMMEND: a legendary (band 4) over a Defence boon (band 3)...
    expect(rows[1][3]).toBe("Def")         -- ...and today's: the higher score (60 against 55)
    expect(rows[1][4]).toBe("trial")
    local rec
    for _, t in ipairs(said) do if t:find("RECOMMEND", 1, true) then rec = t end end
    expect(rec).toContain("band 4 vs band 3")
  end)
end)

-- PARITY: generated from the debate's screens.json (lv-boon-debate/.tmp/debate/boons/sim) by a one-off script that ranks each
-- screen with the Python reference (`_common.v2`, the options of versions/v6.py plus the band-4 cap). Two thirds are screens
-- where v6's top differs from today's, spread over the bands; the rest have a dead, costly, verdict or ended-permanent option.
-- `wades` and `verdict` are the reference's boons.json record (wade_stats); Restoration has no health (band 0.75).
local PARITY = {
  { id = "w56 r3 s0", top = "Death's Demise", today = "Onyx Scales", held = { "Argent Scales", "Starving", "Warmarch" }, options = {
    { name = "Onyx Scales", score = 189, rarity = "rare", verdict = nil, wades = 75, parts = { { 30, "Defence" }, { 12, "rare" }, { 12, "2/6 toward Ivory Scales" }, { 135, "+15% resistance to all damage, our top types too" } } },
    { name = "Death's Demise", score = 180, rarity = "common", verdict = nil, wades = 102, parts = { { 30, "Defence" }, { 150, "top tier: max health up to 133%" } } },
    { name = "Battle-Scarred", score = 40, rarity = "common", verdict = nil, wades = 72, parts = { { 30, "Defence" }, { 10, "+10% Physical resistance" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w136 r11 s0", top = "Death's Demise", today = "Resilience of Lessers", held = { "Battle-Scarred", "Death's Demise", "Earthen Will", "Forgeweaver", "Fulcrum's Legacy", "Healing Metabolism", "Indomitable", "Mental Prowess", "Ogre's Strike", "Onyx Scales", "Serpent's Grace", "Serpentine", "Sprightly" }, options = {
    { name = "Resilience of Lessers", score = 210, rarity = "common", verdict = "good", wades = 93, parts = { { 30, "Defence" }, { 180, "+20% resistance to all damage, our top types too" } } },
    { name = "Death's Demise", score = 180, rarity = "common", verdict = nil, wades = 102, parts = { { 30, "Defence" }, { 150, "top tier: max health up to 133%" } } },
    { name = "Strength of Lessers", score = 55, rarity = "common", verdict = "good", wades = 91, parts = { { 30, "Defence" }, { 25, "+5 constitution" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w164 r8 s0", top = "Death's Demise", today = "Resilience of Lessers", held = { "Acrobat", "Death's Demise", "Dungeoneer", "Kai Unleashed", "Legacy of the Scrula", "Onyx Scales", "Shattered Glass", "Starving", "Strength of Lessers" }, options = {
    { name = "Resilience of Lessers", score = 210, rarity = "common", verdict = "good", wades = 93, parts = { { 30, "Defence" }, { 180, "+20% resistance to all damage, our top types too" } } },
    { name = "Death's Demise", score = 180, rarity = "common", verdict = nil, wades = 102, parts = { { 30, "Defence" }, { 150, "top tier: max health up to 133%" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w2 r7 s0", top = "Acrobat", today = "Sharp Mind", held = { "Ashaxei's Mirror", "Bodybuilder", "Convocation", "Expansive Mind", "Heavy Carapace", "Iron Throat", "Truther", "Verdant Scales" }, options = {
    { name = "Sharp Mind", score = 42, rarity = "common", verdict = nil, wades = 75, parts = { { 30, "Defence" }, { 12, "2/3 toward Mental Stimulant" } } },
    { name = "Acrobat", score = 30, rarity = "common", verdict = "good", wades = 61, parts = { { 30, "Defence" } } },
    { name = "Scout's Honour", score = 22, rarity = "common", verdict = nil, wades = 4, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w72 r5 s0", top = "Hardened", today = "Azure Scales", held = { "Careless Whisperer", "Cleave", "Flameheart", "Old as Humanity", "Sharp Mind" }, options = {
    { name = "Timequake", score = 62, rarity = "rare", verdict = nil, wades = 1, parts = { { 10, "" }, { 10, "you hold fewer  boons" }, { 12, "rare" }, { 30, "fits depthswalker: Chrono distortion becomes a room magic hit; basher casts it once per room" } } },
    { name = "Nightwalker", score = 44, rarity = "common", verdict = nil, wades = 54, parts = { { 12, "Utility" }, { 12, "1/3 toward Frost Soul" }, { 20, "immune to darkshade" } } },
    { name = "Azure Scales", score = 77, rarity = "common", verdict = nil, wades = 58, parts = { { 30, "Defence" }, { 10, "you hold fewer Defence boons" }, { 12, "1/3 toward Frost Soul" }, { 25, "+25% Cold resistance" } } },
    { name = "Legacy of the Scrula", score = 52, rarity = "rare", verdict = nil, wades = 66, parts = { { 30, "Defence" }, { 10, "you hold fewer Defence boons" }, { 12, "rare" } } },
    { name = "Hardened", score = 72, rarity = "legendary", verdict = nil, wades = 36, parts = { { 12, "Utility" }, { 40, "legendary" }, { 20, "immune to sensitivity" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w142 r14 s0", top = "Acrobat", today = "Assassin's Blade", held = { "Antimagic Shell", "Brute Force", "Candour", "Careless Whisperer", "Cleave", "Coarse Flesh", "Dose of Prefarar", "Dose of Voyria", "Earthen Will", "Escape Artist", "One Step Ahead", "Physical Mastery", "Roll Hide", "Serpent's Maw", "Sinuosity", "Toxicologist" }, options = {
    { name = "Sprightly", score = -17, rarity = "uncommon", verdict = nil, wades = 10, parts = { { 15, "Offence" }, { 5, "uncommon" }, { 12, "1/4 toward Trainwreck" }, { 10, "+5 dexterity" }, { -5, "rarity does not buy a cost you are not immune to" }, { -54, "costs clumsiness and you are not immune" } } },
    { name = "Assassin's Blade", score = 55, rarity = "uncommon", verdict = nil, wades = 3, parts = { { 10, "" }, { 10, "you hold fewer  boons" }, { 5, "uncommon" }, { 30, "fits serpent: Hidden opener: instant backstab replaces the swing" } } },
    { name = "Dose of Voyria", score = 15, rarity = "common", verdict = nil, wades = 1, parts = { { 15, "Offence" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
    { name = "Single Minded Focus", score = 20, rarity = "uncommon", verdict = nil, wades = 29, parts = { { 15, "Offence" }, { 5, "uncommon" } } },
    { name = "Acrobat", score = 30, rarity = "common", verdict = "good", wades = 61, parts = { { 30, "Defence" } } },
    { name = "Wisdom of the Ox", score = 17, rarity = "uncommon", verdict = nil, wades = 10, parts = { { 12, "Utility" }, { 5, "uncommon" } } },
  } },
  { id = "w2 r1 s0", top = "Heavy Carapace", today = "Energetic", held = { "Heavy Carapace" }, options = {
    { name = "Crazy Horses", score = 25, rarity = "uncommon", verdict = nil, wades = 3, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 5, "uncommon" }, { -5, "costs 5% of your endurance" } } },
    { name = "Phalangite", score = 22, rarity = "common", verdict = nil, wades = 0, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" } } },
    { name = "Heavy Carapace", score = 55, rarity = "common", verdict = nil, wades = 11, parts = { { 30, "Defence" }, { 25, "+25% Physical resistance" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
    { name = "Boulder", score = 37, rarity = "rare", verdict = nil, wades = 0, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 12, "rare" } } },
    { name = "Energetic", score = 74, rarity = "common", verdict = nil, wades = 97, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" }, { 12, "1/3 toward Lightning Soul" }, { 40, "immune to lethargy, weariness" } } },
    { name = "Bodybuilder", score = 42, rarity = "rare", verdict = nil, wades = 57, parts = { { 30, "Defence" }, { 12, "rare" } } },
  } },
  { id = "w74 r23 s0", top = "Echo of Nemuritoaure", today = "Careless Whisperer", held = { "Abundance", "Aurum Scales", "Bladed Reflexes", "Blossom of Pain", "Candour", "Child of Chaos", "Crimson Scales", "Death's Demise", "Energetic", "Fae-Lapse", "Flameheart", "Forgeweaver", "Hidden Gem", "Iron Throat", "Legacy of Giacinto", "Legacy of the Scrula", "Lithe", "Lucid Mind", "Paean", "Pinpoint", "Resilience of Lessers", "Revel in Slaughter", "Self-Preservation", "Shin Enhanced", "Tantrum", "Verdant Scales" }, options = {
    { name = "Creville's Legacy", score = 23, rarity = "common", verdict = nil, wades = 23, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { -2, "cost: dementia, which you are immune to" } } },
    { name = "Careless Whisperer", score = 74, rarity = "rare", verdict = nil, wades = 60, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" }, { 12, "rare" }, { 40, "immune to hallucinations, paranoia" } } },
    { name = "Echo of Nemuritoaure", score = 35, rarity = "uncommon", verdict = nil, wades = 7, parts = { { 30, "Defence" }, { 5, "uncommon" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w139 r9 s0", top = "Roll Hide", today = "Asphyxiation Mastery", held = { "Blood Omen", "Crimson Scales", "Death's Demise", "Legacy of Giacinto", "Razor Leaf", "Shattered Glass", "Social Anxiety", "Tainted Grail", "Unhurried" }, options = {
    { name = "Asphyxiation Mastery", score = 49, rarity = "common", verdict = nil, wades = 21, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" }, { 12, "1/3 toward Vapour Soul" }, { 10, "+10% Asphyxiation resistance" }, { 5, "+15% Asphyxiation damage" } } },
    { name = "Deliquesce", score = 34, rarity = "rare", verdict = nil, wades = 4, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" }, { 12, "rare" } } },
    { name = "Roll Hide", score = 42, rarity = "rare", verdict = nil, wades = 58, parts = { { 30, "Defence" }, { 12, "rare" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w3 r36 s0", top = "Adroit", today = "Thirst for Power", held = { "Academician", "Alacritous", "Argent Scales", "Ashaxei's Mirror", "Azure Scales", "Baron's Bro", "Battle-Scarred", "Bladed Reflexes", "Blood Pact", "Bodybuilder", "Careless Whisperer", "Child of Chaos", "Crystal Blue Protection", "Escape Artist", "Gravedigger", "Hardened", "Haskor's Bravado", "Heroic Strength", "Hoarder", "Lady Luck's Legacy", "Legacy of Giacinto", "Lion's Wisdom", "Negotiator", "Nightwalker", "Oracle", "Paean", "Pinpoint", "Providence", "Revel in Slaughter", "Second Wind", "Shin Enhanced", "Single Minded Focus", "Siren's Song", "Sleuth", "Social Anxiety", "Starving", "Stout", "Strength of Lessers", "Temporal Anomaly", "Truthseeker", "Verdant Scales" }, options = {
    { name = "Thirst for Power", score = 45, rarity = "uncommon", verdict = nil, wades = 48, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 5, "uncommon" }, { 12, "1/3 toward Mental Stimulant" }, { 3, "+10% damage when above 90% mana" } } },
    { name = "Hammer and Anvil", score = 37, rarity = "rare", verdict = nil, wades = 17, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 12, "rare" } } },
    { name = "Adroit", score = 42, rarity = "common", verdict = nil, wades = 73, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" }, { 20, "immune to clumsiness" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w74 r11 s0", top = "Diagnostician", today = "Bladed Reflexes", held = { "Aurum Scales", "Blossom of Pain", "Child of Chaos", "Crimson Scales", "Energetic", "Fae-Lapse", "Forgeweaver", "Legacy of the Scrula", "Lithe", "Resilience of Lessers", "Revel in Slaughter", "Shin Enhanced", "Verdant Scales" }, options = {
    { name = "Bladed Reflexes", score = 55, rarity = "uncommon", verdict = nil, wades = 21, parts = { { 10, "" }, { 10, "you hold fewer  boons" }, { 5, "uncommon" }, { 30, "fits blademaster: 20% less damage while shin augment is up; basher keeps the augment with the boon" } } },
    { name = "Trenchfoot", score = 10, rarity = nil, verdict = nil, wades = 0, parts = { { 10, "category unknown" } } },
    { name = "Diagnostician", score = 47, rarity = "uncommon", verdict = nil, wades = 36, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" }, { 5, "uncommon" }, { 20, "immune to hypochondria" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w141 r27 s0", top = "Adroit", today = "Battlemaster's Fury", held = { "Asphyxiation Mastery", "Aurum Scales", "Candour", "Cleave", "Crimson Scales", "Darkwalker", "Death's Demise", "Earthen Will", "Electric Mastery", "Fire Mastery", "Font of Life", "Furious Speed", "Hidden Gem", "Hyperfixate", "Iron Throat", "Lady Luck's Legacy", "Legacy", "Lucid Mind", "Obligate Carnivore", "Oracle", "Physical Mastery", "Poindexter", "Pragmatic", "Resilience of Lessers", "Robust Restoration", "Statuesque", "Strength of Lessers", "Sure-Footed", "Tireless", "Toxicologist", "Training Arc", "Venom Mastery" }, options = {
    { name = "Battlemaster's Fury", score = 37, rarity = "rare", verdict = nil, wades = 9, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 12, "rare" } } },
    { name = "Hidden Gem", score = 26, rarity = "common", verdict = nil, wades = 42, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 1, "+1% damage" } } },
    { name = "Adroit", score = 32, rarity = "common", verdict = nil, wades = 73, parts = { { 12, "Utility" }, { 20, "immune to clumsiness" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
    { name = "Power Up", score = 33, rarity = "common", verdict = nil, wades = 12, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 8, "+10% damage" } } },
  } },
  { id = "w3 r1 s0", top = "Stout", today = "Divine Thunder Cataclysm", held = { "Stout" }, options = {
    { name = "Divine Thunder Cataclysm", score = 57, rarity = "rare", verdict = nil, wades = 4, parts = { { 15, "Offence" }, { 12, "rare" }, { 30, "fits blademaster: Shin thunderstorm becomes a room electric hit; basher casts it in crowds" } } },
    { name = "Stout", score = 50, rarity = "common", verdict = nil, wades = 21, parts = { { 10, "" }, { 10, "+10% Poison resistance" }, { 10, "+10% Fire resistance" }, { 10, "+10% Cold resistance" }, { 10, "+10% Magical resistance" } } },
    { name = "Legacy of the Warrior-Poet", score = 15, rarity = "uncommon", verdict = nil, wades = 3, parts = { { 10, "" }, { 5, "uncommon" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
    { name = "Prodigy", score = 24, rarity = "common", verdict = nil, wades = 4, parts = { { 12, "Utility" }, { 12, "1/3 toward Luck of Spades" } } },
    { name = "Single Minded Focus", score = 20, rarity = "uncommon", verdict = nil, wades = 29, parts = { { 15, "Offence" }, { 5, "uncommon" } } },
    { name = "Meathead", score = -17, rarity = "common", verdict = nil, wades = 6, parts = { { 15, "Offence" }, { 12, "1/4 toward Trainwreck" }, { 10, "+5 strength" }, { -54, "costs confusion and you are not immune" } } },
  } },
  { id = "w63 r2 s0", top = "Truthseeker", today = "Hidden Gem", held = { "Algiz Protect", "Talons of Steel" }, options = {
    { name = "Corrupted Blood", score = 13, rarity = "common", verdict = nil, wades = 0, parts = { { 30, "Defence" }, { 66, "+66% Poison resistance" }, { -83, "costs nausea and you are not immune" } } },
    { name = "Hidden Gem", score = 28, rarity = "common", verdict = nil, wades = 42, parts = { { 15, "Offence" }, { 12, "1/3 toward Luck of Spades" }, { 1, "+1% damage" } } },
    { name = "Truthseeker", score = 27, rarity = "uncommon", verdict = nil, wades = 44, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" }, { 5, "uncommon" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w142 r24 s0", top = "Asphyxiation Mastery", today = "Blood Pact", held = { "Acrobat", "Antimagic Shell", "Brute Force", "Candour", "Careless Whisperer", "Cleave", "Coarse Flesh", "Death's Demise", "Dose of Prefarar", "Dose of Voyria", "Dragonsoul", "Earthen Will", "Escape Artist", "Heroic Strength", "Indomitable", "Maklak's Promise", "Ogre's Strike", "One Step Ahead", "Physical Mastery", "Roll Hide", "Serpent's Maw", "Sinuosity", "Sure-Footed", "Toxicologist", "Truthseeker", "Verdant Scales" }, options = {
    { name = "Asphyxiation Mastery", score = 49, rarity = "common", verdict = nil, wades = 21, parts = { { 12, "Utility" }, { 10, "you hold fewer Utility boons" }, { 12, "1/3 toward Vapour Soul" }, { 10, "+10% Asphyxiation resistance" }, { 5, "+15% Asphyxiation damage" } } },
    { name = "Blood Pact", score = 50, rarity = "uncommon", verdict = nil, wades = 11, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 5, "uncommon" }, { 20, "+25% damage" } } },
    { name = "Crazy Horses", score = 25, rarity = "uncommon", verdict = nil, wades = 3, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 5, "uncommon" }, { -5, "costs 5% of your endurance" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w6 r17 s0", top = "Restoration", today = "Corrupted Cold", held = { "Acrobat", "Alacritous", "Antidexterous", "Candour", "Careless Whisperer", "Ceylon's Resolve", "Cleave", "Crimson Scales", "Flameheart", "Lion's Wisdom", "Model Child", "Nightwalker", "Razor Leaf", "Reaver", "Shin Enhanced", "Social Anxiety", "Strength of Lessers", "Tainted Grail", "Tantrum", "Truthseeker" }, options = {
    { name = "Corrupted Cold", score = 18, rarity = "common", verdict = nil, wades = 2, parts = { { 30, "Defence" }, { 10, "you hold fewer Defence boons" }, { 66, "+66% Cold resistance" }, { -88, "costs indifference and you are not immune" } } },
    { name = "Corrupted Current", score = 18, rarity = "common", verdict = nil, wades = 0, parts = { { 30, "Defence" }, { 10, "you hold fewer Defence boons" }, { 66, "+66% Electric resistance" }, { -88, "costs fulminated and you are not immune" } } },
    { name = "Snowflake", score = 3, rarity = "uncommon", verdict = nil, wades = 4, parts = { { 30, "Defence" }, { 10, "you hold fewer Defence boons" }, { 5, "uncommon" }, { 12, "1/4 toward Trainwreck" }, { 25, "+5 constitution" }, { -5, "rarity does not buy a cost you are not immune to" }, { -74, "costs sensitivity and you are not immune" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w72 r9 s0", top = "Restoration", today = "Corrupted Flesh", held = { "Battle-Scarred", "Careless Whisperer", "Cleave", "Crimson Scales", "Flameheart", "Hardened", "Herald of Infirmity", "Legacy of the Scrula", "Old as Humanity", "Sharp Mind" }, options = {
    { name = "Tainted Grail", score = -20, rarity = "uncommon", verdict = nil, wades = 20, parts = { { 30, "Defence" }, { 5, "uncommon" }, { -5, "rarity does not buy a cost you are not immune to" }, { -50, "costs stupidity and you are not immune" } } },
    { name = "Corrupted Flesh", score = 13, rarity = "common", verdict = nil, wades = 0, parts = { { 30, "Defence" }, { 66, "+66% Fire resistance" }, { -83, "costs itching and you are not immune" } } },
    { name = "Poindexter", score = -12, rarity = "rare", verdict = nil, wades = 12, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 12, "rare" }, { 12, "1/4 toward Trainwreck" }, { 10, "+5 intelligence" }, { -12, "rarity does not buy a cost you are not immune to" }, { -59, "costs dizziness and you are not immune" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w94 r28 s0", top = "Restoration", today = "Corrupted Cold", held = { "Academician", "Acrobat", "Adroit", "Ashaxei's Mirror", "Asphyxiation Mastery", "Berserker's Edge", "Bloodquell", "Bodybuilder", "Brute Force", "Conqueror", "Creville's Legacy", "Death's Demise", "Earthen Will", "Fae-Lapse", "Fire Mastery", "Heroic Strength", "Icosse's Favour", "Impetuous", "Lithe", "Lucid Mind", "Ogre's Speed", "One Step Ahead", "Pragmatic", "Rage-Fuelled", "Resilience of Lessers", "Roll Hide", "Senseless Flurry", "Spirit Rend", "Tainted Grail", "Temporal Anomaly", "Tireless", "Way of The Empty Hand", "Wrath and Righteousness" }, options = {
    { name = "Meathead", score = -12, rarity = "common", verdict = nil, wades = 6, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 12, "1/4 toward Trainwreck" }, { 10, "+5 strength" }, { -59, "costs confusion and you are not immune" } } },
    { name = "Poindexter", score = -12, rarity = "rare", verdict = nil, wades = 12, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 12, "rare" }, { 12, "1/4 toward Trainwreck" }, { 10, "+5 intelligence" }, { -12, "rarity does not buy a cost you are not immune to" }, { -59, "costs dizziness and you are not immune" } } },
    { name = "Corrupted Cold", score = 18, rarity = "common", verdict = nil, wades = 2, parts = { { 30, "Defence" }, { 10, "you hold fewer Defence boons" }, { 66, "+66% Cold resistance" }, { -88, "costs indifference and you are not immune" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w3 r23 s0", top = "Oracle", today = "Social Anxiety", held = { "Academician", "Alacritous", "Argent Scales", "Azure Scales", "Battle-Scarred", "Bodybuilder", "Careless Whisperer", "Escape Artist", "Gravedigger", "Hardened", "Haskor's Bravado", "Lady Luck's Legacy", "Legacy of Giacinto", "Lion's Wisdom", "Nightwalker", "Providence", "Revel in Slaughter", "Single Minded Focus", "Siren's Song", "Sleuth", "Starving", "Stout", "Strength of Lessers", "Temporal Anomaly", "Truthseeker", "Verdant Scales" }, options = {
    { name = "Self-Preservation", score = -8, rarity = "common", verdict = nil, wades = 14, parts = { { 12, "Utility" }, { -20, "nothing new" } } },
    { name = "Social Anxiety", score = 52, rarity = "common", verdict = nil, wades = 60, parts = { { 12, "Utility" }, { 40, "immune to shyness, loneliness" } } },
    { name = "Oracle", score = 42, rarity = "rare", verdict = nil, wades = 39, parts = { { 30, "Defence" }, { 12, "rare" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
  { id = "w1 r8 s0", top = "Crimson Scales", today = "Crimson Scales", held = { "Adroit", "Baron's Bro", "Convocation", "Energetic", "Oxygenated", "Sleuth", "Sure-Footed" }, options = {
    { name = "Sohtanate's Suffering", score = -15, rarity = "uncommon", verdict = nil, wades = 39, parts = { { 30, "Defence" }, { 10, "you hold fewer Defence boons" }, { 5, "uncommon" }, { -5, "rarity does not buy a cost you are not immune to" }, { -55, "costs stupidity and you are not immune" } } },
    { name = "Pinpoint", score = 30, rarity = "uncommon", verdict = nil, wades = 44, parts = { { 15, "Offence" }, { 10, "you hold fewer Offence boons" }, { 5, "uncommon" } } },
    { name = "Crimson Scales", score = 77, rarity = "common", verdict = nil, wades = 86, parts = { { 30, "Defence" }, { 10, "you hold fewer Defence boons" }, { 12, "1/3 toward Flame Soul" }, { 25, "+25% Fire resistance" } } },
    { name = "Restoration", score = 8, rarity = "common", verdict = nil, wades = 22, parts = { { 8, "restores resources" } } },
  } },
}

describe("parity with the Python reference (v6) on real screens", function()
  it("gives the same top on each of the 20 screens", function()
    local realStats = ataxiaWades
    local bad = {}
    for _, s in ipairs(PARITY) do
      local stats, list, held = {}, {}, {}
      for _, h in ipairs(s.held) do held[h] = true end
      for _, o in ipairs(s.options) do
        local parts = {}
        for _, p in ipairs(o.parts) do parts[#parts + 1] = p end
        local r = opt(o.name, parts, { rec = { rarity = o.rarity }, restore = (o.name == "Restoration") or nil })
        r.score = o.score
        list[#list + 1] = r
        stats[o.name] = { verdict = o.verdict, wades = o.wades }
      end
      ataxiaWades = { boonStat = function(n) return stats[n] end }
      M.applyBands(list, { held = held }, W)
      if list[1].name ~= s.top then bad[#bad + 1] = s.id .. ": " .. list[1].name .. " (Python: " .. s.top .. ")" end
    end
    ataxiaWades = realStats
    expect(table.concat(bad, "; ")).toBe("")
  end)

  it("the fixture is real: on most screens the band top is not today's top", function()
    local changed = 0
    for _, s in ipairs(PARITY) do if s.top ~= s.today then changed = changed + 1 end end
    expect(changed).toBeGreaterThan(9)
  end)
end)

M.bandTrial, M.run, M.history = nil, nil, nil
for name, s in pairs(SAVED) do _G[name] = s.v end
