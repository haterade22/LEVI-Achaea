--- test_boon_bands.lua -- the boon advisor's kind bands (014, vNEXT) and their live trial.
---
--- The maintainer's order as bands, decided by the boon debate and approved 2026-12-08 (every band "Agreed"; "Proceed with
--- your recommendations" on the result and the live trial): docs/plans/boon-bands.md. Band, inner points, moves, the margin,
--- the reroll hint, the trial's arm, and PARITY: 20 real screens of the debate's replay (screens.json), whose top the Python
--- reference (`_common.v2` with the v6 options, and the band-4 cap) computed, must have the same top here.
--- Real code: mnemosyne/010 (the seed), 004 and 011 (the scorer's readers) and 014 (the advisor); the wade log's analysis is a stub (ataxiaWades.boonStat).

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
dofile("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/004_Parsers.lua")    -- the scorer's immunity reader
dofile("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/011_Bonuses.lua")    -- its resistance, stat, damage and proc readers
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
    expect((band(opt("A", { { 12, "Utility" }, { -20, "nothing new" }, { 10, "+10% Fire resistance" } })))).toBe(3)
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

  it("a costly legendary keeps its legendary points in the inner (only band 4 strips them)", function()
    local b, inner, info = band(opt("A", { { 15, "Offence" }, { 40, "legendary" }, { -20, "worse for magi: Staffcast is the Magi bash swing" } },
      { rec = { rarity = "legendary" } }))
    expect(b).toBe(0.5)
    expect(info.costly).toBe("classSynergyBad")
    expect(inner).toBe(20)                 -- 40 legendary - 20 worse; the category's 15 is the only part skipped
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

  -- Review of vNEXT: the category part of an AOE boon, of one whose category is empty (""), or of any category the boon's
  -- record names, kept its 10 points in the inner points (Stout beat Divine Thunder Cataclysm 50 to 42 on w3 r1 s0).
  it("an AOE, an empty or any other named category is the category part too", function()
    local _, aoe = band(opt("A", { { 10, "AOE" }, { 12, "rare" } }))
    expect(aoe).toBe(12)
    local _, empty = band(opt("A", { { 10, "" }, { 10, "+10% Fire resistance" } }))
    expect(empty).toBe(10)
    local _, named = band(opt("A", { { 10, "Arcane" }, { 4, "+5% damage" } }, { rec = { category = "Arcane" } }))
    expect(named).toBe(4)
    local _, plain = band(opt("A", { { 10, "Arcane" }, { 4, "+5% damage" } }))
    expect(plain).toBe(14)                     -- the same text, but not the record's category: a plain part
  end)

  it("a weakness is no benefit: a redundant immunity with only a weakness is dead", function()
    expect((band(opt("A", { { 12, "Utility" }, { -20, "nothing new" }, { -15, "-10% Magical weakness" } })))).toBe(0)
    expect((band(opt("A", { { 12, "Utility" }, { -20, "nothing new" }, { 15, "+10% Magical resistance" } })))).toBe(3)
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

  it("Obligate Carnivore not held: +1; an ended permanent affliction blocks a bad move", function()
    local oc = function() return opt("Obligate Carnivore", { { 12, "Utility" }, { 60, "food from corpses: no outside food in deep wades" } }) end
    expect((band(oc()))).toBe(2)
    local def = opt("A", { { 30, "Defence" }, { 35, "ends the permanent asthma of X" } })
    expect((band(def, nil, { verdict = "bad", wades = 20 }))).toBe(4) -- the ended permanent affliction blocks the bad move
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

-- Review of vNEXT: the band reads the `why` texts that M.scoreBoon writes, so these run the REAL scorer (mnemosyne 004, 011 and
-- 014) on the REAL boon texts (010's seed), with the game's category for each: a reworded text breaks one of them.
describe("the real scorer on real boons gives each band", function()
  local CATEGORY = { ["Death's Demise"] = "Defence", Unhurried = "Utility", Hardened = "Utility", Acrobat = "Defence",
    ["Earthen Will"] = "Defence", Adroit = "Utility", Outlaw = "Utility", ["Power Up"] = "Offence", Stout = "", Timequake = "AOE",
    ["Elixir Addict"] = "Defence", ["Obligate Carnivore"] = "Utility" }
  local realInfo = M.boonInfo
  local function scored(name, immune, held)
    return M.scoreBoon(name, { held = held or {}, cats = {}, resists = {}, immune = immune or {} }, M.boonWeights())
  end
  local function check(f)
    M.boonInfo = function(n)
      local s = M.BOON_SEED[n]
      return s and { description = s.description, rarity = s.rarity, category = CATEGORY[n] } or nil
    end
    local ok, err = pcall(f)
    M.boonInfo = realInfo
    assert(ok, err)
  end

  it("5 Death's Demise, 4 Unhurried, 3 Acrobat and Earthen Will, 2 Adroit and Outlaw", function()
    check(function()
      expect((band(scored("Death's Demise")))).toBe(5)
      local b, inner = band(scored("Unhurried"))
      expect(b).toBe(4); expect(inner).toBe(20)          -- immune to impatience; the category and "legendary" are not inner
      expect((band(scored("Acrobat")))).toBe(3)
      b, inner = band(scored("Earthen Will"))
      expect(b).toBe(3); expect(inner).toBe(5 - 15 + 15) -- uncommon, the magical weakness, the physical resistance
      b, inner = band(scored("Adroit"))
      expect(b).toBe(2); expect(inner).toBe(20)
      expect((band(scored("Outlaw")))).toBe(2)
    end)
  end)

  it("1 Power Up and Timequake; 3 Stout by its resistance effect, with no category points inside", function()
    check(function()
      local b, inner = band(scored("Power Up"))
      expect(b).toBe(1); expect(inner).toBe(8)
      b, inner = band(scored("Stout"))
      expect(b).toBe(3); expect(inner).toBe(40)
      b, inner = band(scored("Timequake"))
      expect(b).toBe(1); expect(inner).toBe(12)
    end)
  end)

  it("0.75 Restoration, 0.5 Elixir Addict, 0 Adroit and Hardened when we are immune already", function()
    check(function()
      expect((band(scored("Restoration")))).toBe(0.75)
      expect((band(scored("Elixir Addict")))).toBe(0.5)
      expect((band(scored("Adroit", { clumsiness = true })))).toBe(0)
      expect((band(scored("Hardened", { sensitivity = true })))).toBe(0)
      -- the text of a weakness, as the test of the inner points writes it
      local weak
      for _, p in ipairs(scored("Earthen Will").parts) do if p.why:find("weakness") then weak = p.why end end
      expect(weak).toBe("-10% Magical weakness")
    end)
  end)

  -- Review of vNEXT (HIGH): on band 1 a bad verdict was only -30 inner and added no -1, so the +1 of food from corpses still
  -- lifted Obligate Carnivore (a Utility boon: band 1) to band 2. Any -1 wins in every band.
  it("any -1 wins: a bad verdict keeps Obligate Carnivore (Utility, band 1) in band 1, with -30 inner", function()
    check(function()
      local r = scored("Obligate Carnivore")
      expect(r.parts[1].why).toBe("Utility")
      local b0, inner0 = band(r)
      expect(b0).toBe(2)                                   -- the +1 of food from corpses, with no verdict
      local b, inner, info = band(r, nil, { verdict = "bad", wades = 12 })
      expect(b).toBe(1)
      expect(inner).toBe(inner0 - 30)
      expect(table.concat(info.moves, "; ")).toContain("our wades: bad, -30 inner")
      expect((band(r, nil, { verdict = "bad", wades = 9 }))).toBe(2)   -- 9 wades: no verdict move, the +1 stays
    end)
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
    local ok, err = pcall(function()
      expect(M.bandRerollHint(ranked({ opt("A", { { 15, "Offence" }, { 40, "+50% damage" } }) }), W)).toBe(true)
    end)
    STATS["A"] = nil
    assert(ok, err)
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
    local ok, fresh, echo, unheld = pcall(function()
      return M.scoreBoon("Elixir Addict", base, M.boonWeights()),
        M.scoreBoon("(ECHO) Elixir Addict", { held = { ["Elixir Addict"] = true }, cats = {}, resists = {}, immune = {} }, M.boonWeights()),
        M.scoreBoon("(ECHO) Elixir Addict", base, M.boonWeights())
    end)
    M._baseBoonName = realBase
    assert(ok, fresh)
    expect(echo.name).toBe("Elixir Addict")
    local function has(r) for _, p in ipairs(r.parts) do if p.why == "costs healing from moss and potash" then return true end end return false end
    expect(has(fresh)).toBe(true)
    expect(has(echo)).toBe(false)
    expect(has(unheld)).toBe(true)   -- an echo offered while we do not hold the boon still pays

  end)
end)

describe("the live trial", function()
  local saves, disk = 0, nil
  local function copy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = copy(x) end
    return o
  end
  -- A new wade: a new run number, the counters and the arm of the history kept.
  local function fresh(class)
    gmcp.Char.Status.class = class
    M.run = { active = true }
    local h = M.history
    M.history = { run = (tonumber(h.run) or 0) + 1, bandTrial = h.bandTrial, bandArm = h.bandArm, bandNoTrial = h.bandNoTrial }
  end
  -- Each test's globals, restored also when it fails (all test files share one Lua state).
  local function trial(f)
    local real = { season = M.season, save = M._historySave, set = ataxia.settings.mnemBandRank, history = M.history,
                   run = M.run, class = gmcp.Char.Status.class, wades = ataxiaWades, score = M.scoreBoon, echo = M.echo,
                   basher = ataxiaBasher, safeHpp = ataxiaBasher_safeHpp, vitals = gmcp.Char.Vitals, lastAdvice = M._lastAdvice }
    saves, disk = 0, nil
    M._historySave = function() saves = saves + 1; disk = copy(M.history) end
    M.season = function() return 3, "from the date" end
    ataxia.settings.mnemBandRank = nil
    M.history = { run = 0 }
    ataxiaWades = { boonStat = real.wades.boonStat, insights = function() return { bstat = {} } end }   -- the wade analysis is here (014 M.bandRankOn)
    local ok, err = pcall(f)
    M.season, M._historySave, ataxia.settings.mnemBandRank, M.history = real.season, real.save, real.set, real.history
    M.run, gmcp.Char.Status.class, ataxiaWades, M.scoreBoon, M.echo = real.run, real.class, real.wades, real.score, real.echo
    ataxiaBasher, ataxiaBasher_safeHpp, gmcp.Char.Vitals, M._lastAdvice = real.basher, real.safeHpp, real.vitals, real.lastAdvice   -- also when the body failed
    assert(ok, err)
  end

  it("draws in pairs inside (class, season): on, off, off, on, on, off; another class has its own pairs", function()
    trial(function()
      local arms = {}
      for _ = 1, 6 do
        fresh("Magi")
        arms[#arms + 1] = tostring((M.bandRankOn(true)))
      end
      expect(table.concat(arms, ",")).toBe("true,false,false,true,true,false")
      fresh("Monk")
      expect((M.bandRankOn(true))).toBe(true)
      expect(M.history.bandTrial["magi|3"]).toBe(6)
      expect(M.history.bandTrial["monk|3"]).toBe(1)
      M.season = function() return 4, "from the date" end
      fresh("Magi")
      expect((M.bandRankOn(true))).toBe(true)  -- a new season starts its own pairs
    end)
  end)

  it("keeps the arm for the wade in the history, and never writes the setting", function()
    trial(function()
      fresh("Magi")
      local arm, how = M.bandRankOn(true)
      expect(arm).toBe(true)
      expect(how).toBe("trial")
      expect(M.run.bandRank).toBe(true)
      expect(M.history.bandArm.run).toBe(M.history.run)
      expect(M.history.bandArm.arm).toBe(true)
      expect(ataxia.settings.mnemBandRank).toBeNil()
      expect((M.bandRankOn(true))).toBe(true)          -- the second screen: the same arm, no new draw
      expect(M.history.bandTrial["magi|3"]).toBe(1)
      -- a reload clears the run (002 _resetRun); the history gives the arm back
      M.run = { active = true }
      expect((M.bandRankOn(false))).toBe(true)
      expect(M.history.bandTrial["magi|3"]).toBe(1)
      -- a new run number draws again
      fresh("Magi")
      expect((M.bandRankOn(false))).toBe(false)        -- a screen that only reads draws nothing
      expect(M.history.bandTrial["magi|3"]).toBe(1)
      expect((M.bandRankOn(true))).toBe(false)
      expect(M.history.bandTrial["magi|3"]).toBe(2)
    end)
  end)

  -- Review of vNEXT (HIGH): the counter lived on M (saved only with the settings, later) and the arm on the climb (which the
  -- first screen has not got yet): a crash or a reimport right after the first screen's draw repeated the draw.
  it("a draw writes the history file at once: after a crash at the first screen the arm and the counter are on disk", function()
    trial(function()
      fresh("Magi")
      expect((M.bandRankOn(true))).toBe(true)
      expect(saves).toBe(1)
      expect(disk.bandTrial["magi|3"]).toBe(1)
      expect(disk.bandArm.arm).toBe(true)
      expect(disk.bandArm.run).toBe(M.history.run)
      -- the crash: only the disk is left; the same wade's next screen
      M.history, M.run = copy(disk), { active = true }
      expect((M.bandRankOn(true))).toBe(true)
      expect(M.history.bandTrial["magi|3"]).toBe(1)
      expect(saves).toBe(1)                            -- no draw, no write
      fresh("Magi")
      expect((M.bandRankOn(true))).toBe(false)         -- the next wade: draw 1 of the pairs, not draw 0 again
    end)
  end)

  -- The arm moves with the wade when the number changes under it with no start line (007 _historyNewRun, 004 onRipple).
  it("bandArmCarry: a used arm, or one whose number saw no ripple, goes with the wade; another stays", function()
    trial(function()
      fresh("Magi")
      local old = M.history.run
      M.bandRankOn(true)
      M.run.bandRankSaid = old
      M.bandArmCarry(old, old + 1)                     -- this session's screen used it
      expect(M.history.bandArm.run).toBe(old + 1)
      expect(M.run.bandRankRun).toBe(old + 1)
      expect(M.run.bandRankSaid).toBe(old + 1)
      M.history.bandArm.run = old
      M.run = { active = true }                        -- a reload since the screen: only `rippled` tells
      M.bandArmCarry(old, old + 1)
      expect(M.history.bandArm.run).toBe(old + 1)
      M.history.bandArm.run, M.history.bandArm.rippled = old, true
      M.bandArmCarry(old, old + 1)                     -- a wade with ripples that this session did not use: stays
      expect(M.history.bandArm.run).toBe(old)
      M.bandArmCarry(old - 1, old)                     -- another number: nothing
      expect(M.history.bandArm.run).toBe(old)
    end)
  end)

  it("a saved true or false is obeyed, with no draw; outside a wade, off", function()
    trial(function()
      fresh("Magi")
      ataxia.settings.mnemBandRank = true
      local a, h = M.bandRankOn(true)
      expect(a).toBe(true); expect(h).toBe("setting")
      ataxia.settings.mnemBandRank = false
      a, h = M.bandRankOn(true)
      expect(a).toBe(false); expect(h).toBe("setting")
      expect(M.history.bandTrial).toBeNil()
      ataxia.settings.mnemBandRank = nil
      M.run = { active = false }
      a, h = M.bandRankOn(true)
      expect(a).toBe(false); expect(h).toBe("no wade")
      expect(M.history.bandTrial).toBeNil()
      expect(saves).toBe(0)
    end)
  end)

  -- After a reload run.active is false until a ripple or runExists, but a boon screen in that gap is inside the tower (004
  -- onOffer returns early unless ataxiaBasher.inMnemosyne): the history's arm is read, never "no wade".
  it("a reload gap: run not yet active but inside the tower reads the history's arm, with no draw; outside, no wade", function()
    trial(function()
      fresh("Magi")
      expect((M.bandRankOn(true))).toBe(true)          -- draw 0, on
      M.run = { active = false }
      ataxiaBasher = { inMnemosyne = true }
      local a, h = M.bandRankOn(true)
      expect(a).toBe(true); expect(h).toBe("trial")
      expect(M.history.bandTrial["magi|3"]).toBe(1)    -- no new draw
      ataxiaBasher = { inMnemosyne = nil }
      a, h = M.bandRankOn(true)
      expect(a).toBe(false); expect(h).toBe("no wade")
      expect(M.history.bandTrial["magi|3"]).toBe(1)
    end)
  end)

  it("the boon screen says the arm once a wade and writes one band row a screen", function()
    local rows, said = {}, {}
    trial(function()
      fresh("Magi")
      ataxiaWades = { boonStat = function() return nil end, insights = function() return { bstat = {} } end,
                      onBand = function(arm, b, t, how) rows[#rows + 1] = { arm, b, t, how } end }
      M.echo = function(t) said[#said + 1] = t end
      M.scoreBoon = function(n)
        if n == "Leg" then return opt("Leg", { { 15, "Offence" }, { 40, "legendary" } }) end
        return opt(n, { { 30, "Defence" }, { 30, "y" } })
      end
      M.rarityBadge = M.rarityBadge or function() return "" end
      M.run.lastOffered = { "Leg", "Def" }   -- the open screen (014 records only that one)
      M.offerSummary({ "Leg", "Def" })
      M.run.lastOffered = { "Leg", "Def" }   -- the open screen (014 records only that one)
      M.offerSummary({ "Leg", "Def" })
    end)
    local trialSaid = 0
    for _, t in ipairs(said) do if t:find("Boon bands trial", 1, true) then trialSaid = trialSaid + 1 end end
    expect(trialSaid).toBe(1)
    expect(#rows).toBe(2)
    expect(rows[1][1]).toBe(true)          -- the first draw of a cell is on
    expect(rows[1][2]).toBe("Leg")         -- the band RECOMMEND: a legendary (band 4) over a Defence boon (band 3)...
    expect(rows[1][3]).toBe("Def")         -- ...and today's: the higher score (60 against 55)
    expect(rows[1][4]).toBe("trial")
    local rec
    for _, t in ipairs(said) do if t:find("RECOMMEND", 1, true) then rec = t end end
    expect(rec).toContain("band 4 vs band 3")
  end)

  -- `mnem advise` re-runs the summary after a claim (003): its band row would be of a screen that is gone.
  it("offerSummary with noRecord writes no band row; without it, one", function()
    local rows = {}
    trial(function()
      fresh("Magi")
      ataxiaWades = { boonStat = function() return nil end, insights = function() return { bstat = {} } end,
                      onBand = function(arm, b, t, how) rows[#rows + 1] = { arm, b, t, how } end }
      M.echo = function() end
      M.scoreBoon = function(n) return opt(n, { { 30, "Defence" }, { 30, "y" } }) end
      M.rarityBadge = M.rarityBadge or function() return "" end
      M.run.lastOffered = { "Def" }   -- the open screen (014 records only that one)
      M.offerSummary({ "Def" }, { noRecord = true })
      expect(#rows).toBe(0)
      M.run.lastOffered = { "Def" }   -- the open screen (014 records only that one)
      M.offerSummary({ "Def" })
      expect(#rows).toBe(1)
    end)
  end)

  -- Review of vNEXT: the trial row's band pick. With the bands on and every option blocked in the band order, there is no
  -- band pick; the row must not carry today's pick in its place (the old `bands and mine or other` did: mine nil -> other).
  -- Stubbed at the narrowest point: M.scoreBoon gives one boon whose parts sum to 32 with a "nothing new" part, which the
  -- band order blocks ("already have", as `Dead` in the rankOffer test above) and today's sort does not.
  it("the trial row: bands on and every option blocked, the band pick is nil and today's pick is named", function()
    local rows = {}
    trial(function()
      fresh("Magi")
      ataxia.settings.mnemBandRank = true
      ataxiaWades = { boonStat = function() return nil end, insights = function() return { bstat = {} } end,
                      onBand = function(arm, b, t, how) rows[#rows + 1] = { arm, b, t, how } end }
      M.echo = function() end
      M.scoreBoon = function(n)
        return opt(n, { { 12, "Utility" }, { -20, "nothing new" }, { 40, "x" } })
      end
      M.rarityBadge = M.rarityBadge or function() return "" end
      M.run.lastOffered = { "Dead" }   -- the open screen (014 records only that one)
      M.offerSummary({ "Dead" })
    end)
    expect(#rows).toBe(1)
    expect(rows[1][1]).toBe(true)          -- the saved setting is on
    expect(rows[1][2]).toBeNil()           -- no clean band pick
    expect(rows[1][3]).toBe("Dead")        -- today's sort still names one
    expect(rows[1][4]).toBe("setting")
  end)

  -- Review of v4.7.644 (B): `mnem advise` re-runs the summary after a claim; that must not draw the trial arm of a wade that
  -- has none (offerSummary drew with `pcall(M.bandRankOn, true)` also under noRecord).
  it("offerSummary with noRecord draws no arm and moves no counter", function()
    trial(function()
      fresh("Magi")
      ataxiaWades = { boonStat = function() return nil end, insights = function() return { bstat = {} } end,
                      onBand = function() end }
      M.echo = function() end
      M.scoreBoon = function(n) return opt(n, { { 30, "Defence" }, { 30, "y" } }) end
      M.rarityBadge = M.rarityBadge or function() return "" end
      M.history.bandTrial = { ["magi|3"] = 5 }
      M.run.lastOffered = { "Def" }   -- the open screen (014 records only that one)
      M.offerSummary({ "Def" }, { noRecord = true })
      expect(M.history.bandArm).toBeNil()
      expect(M.history.bandTrial["magi|3"]).toBe(5)
      M.run.lastOffered = { "Def" }   -- the open screen (014 records only that one)
      M.offerSummary({ "Def" })
      expect(M.history.bandArm.run).toBe(M.history.run)   -- the screen itself still draws
      expect(M.history.bandTrial["magi|3"]).toBe(6)
    end)
  end)

  -- Review of v4.7.644 (F): other players have no wade analysis (insights.json is written on the maintainer's machine by
  -- tools/wade_report.py). With the setting nil the trial runs only when the insights hold `bstat`; else today's sort.
  it("no insights with bstat: the nil setting is today's sort, no draw, no counter, no band row, no trial line", function()
    local rows, said = {}, {}
    trial(function()
      fresh("Magi")
      M.echo = function(t) said[#said + 1] = t end
      M.scoreBoon = function(n) return opt(n, { { 30, "Defence" }, { 30, "y" } }) end
      M.rarityBadge = M.rarityBadge or function() return "" end
      for _, ins in ipairs({ "none", "empty", "no bstat" }) do
        ataxiaWades = { boonStat = function() return nil end, onBand = function(...) rows[#rows + 1] = { ... } end }
        if ins == "empty" then ataxiaWades.insights = function() return {} end end
        if ins == "no bstat" then ataxiaWades.insights = function() return { boons = {} } end end
        M.run.lastOffered = { "Def" }   -- the open screen: only the armHow gate may keep the row out
        local arm, how = M.bandRankOn(true)
        expect(arm).toBe(false)
        expect(how).toBe("default")
        M.offerSummary({ "Def" })
      end
      expect(M.history.bandTrial).toBeNil()
      expect(M.history.bandArm).toBeNil()
      expect(M.run.bandRank).toBeNil()
    end)
    expect(#rows).toBe(0)
    for _, t in ipairs(said) do expect(t:find("Boon bands trial", 1, true)).toBeNil() end
  end)

  -- Review of v4.7.644 (G): after a reload with reporting on, run.active is false while the screen is in the tower; the arm
  -- is read (bandRankOn), so the band row must be written too.
  it("the band row is written in a reload gap too: run not active, inside the tower", function()
    local rows = {}
    trial(function()
      fresh("Magi")
      ataxiaWades = { boonStat = function() return nil end, insights = function() return { bstat = {} } end,
                      onBand = function(arm, b, t, how) rows[#rows + 1] = { arm, b, t, how } end }
      M.echo = function() end
      M.scoreBoon = function(n) return opt(n, { { 30, "Defence" }, { 30, "y" } }) end
      M.rarityBadge = M.rarityBadge or function() return "" end
      M.bandRankOn(true)                               -- the arm is in the history
      M.run = { active = false }                       -- the reload cleared the run
      ataxiaBasher = { inMnemosyne = true }
      M.run.lastOffered = { "Def" }   -- the open screen (014 records only that one)
      M.offerSummary({ "Def" })
    end)
    expect(#rows).toBe(1)
    expect(rows[1][4]).toBe("trial")
  end)

  -- Review of v4.7.644 (L): the Restoration band (4.5 hurt, 0.75 full) read raw GMCP health, which the game falsifies
  -- (recklessness, the numbness debt). ataxiaBasher_safeHpp (basher/001) is the health the safeties read.
  it("Restoration's band reads the safe health: raw 100% but safe 30% is hurt (4.5); no safe reading: the raw one", function()
    local got = {}
    trial(function()
      fresh("Magi")
      M.scoreBoon = function(n) return opt(n, { { 8, "restores resources" } }, { restore = true }) end
      gmcp.Char.Vitals = { hp = "10000", maxhp = "10000" }
      ataxiaBasher_safeHpp = function() return 30 end
      got.safe = M.rankOffer({ "Restoration" }, nil, nil, true)[1].band
      ataxiaBasher_safeHpp = function() return nil end
      got.nilSafe = M.rankOffer({ "Restoration" }, nil, nil, true)[1].band
      ataxiaBasher_safeHpp = nil
      gmcp.Char.Vitals = { hp = "3000", maxhp = "10000" }
      got.raw = M.rankOffer({ "Restoration" }, nil, nil, true)[1].band
      gmcp.Char.Vitals = { hp = "10000", maxhp = "10000" }
      ataxiaBasher_safeHpp = function() return 0 end   -- 0 is "unknown" there: the raw reading (full health) decides
      got.zero = M.rankOffer({ "Restoration" }, nil, nil, true)[1].band
    end)
    expect(got.safe).toBe(4.5)
    expect(got.nilSafe).toBe(0.75)
    expect(got.raw).toBe(4.5)
    expect(got.zero).toBe(0.75)
  end)

  -- Review of v4.7.644 (I): the summary prints after a delay; a BOON REROLL before it gives a second screen, and the first
  -- screen's summary then wrote its band row under the second (tools/wade_db.py keeps the first row of a screen).
  it("a summary of a screen that is no longer open writes no band row; the open one writes its own", function()
    local rows = {}
    trial(function()
      fresh("Magi")
      ataxiaWades = { boonStat = function() return nil end, insights = function() return { bstat = {} } end,
                      onBand = function(arm, b, t, how) rows[#rows + 1] = { arm, b, t, how } end }
      M.echo = function() end
      M.scoreBoon = function(n) return opt(n, { { 30, "Defence" }, { 30, "y" } }) end
      M.rarityBadge = M.rarityBadge or function() return "" end
      M.run.lastOffered = { "Cavalry", "Hyperfixate" }   -- screen 2 (a reroll) is open
      M.offerSummary({ "Ogre's Speed", "Restoration" })  -- the timer of screen 1
      expect(#rows).toBe(0)
      M.run.lastOffered = { "Cavalry", "Hyperfixate" }   -- the open screen (014 records only that one)
      M.offerSummary({ "Cavalry", "Hyperfixate" })
      expect(#rows).toBe(1)
    end)
  end)

  -- Review of e183acac (3): the stored arm of this wade is read first. A failed read of insights.json caches {} for 300 s (and the
  -- first wade can come before the file exists): `bstat` decides only a NEW draw.
  it("a wade's drawn arm is still its arm when the insights have no bstat now; a new wade then draws nothing", function()
    trial(function()
      fresh("Magi")
      local ins = { bstat = {} }
      ataxiaWades = { boonStat = function() return nil end, insights = function() return ins end }
      expect((M.bandRankOn(true))).toBe(true)
      ins = {}                                         -- the cached failed read
      local a, h = M.bandRankOn(false)
      expect(a).toBe(true); expect(h).toBe("trial")
      a, h = M.bandRankOn(true)
      expect(a).toBe(true); expect(h).toBe("trial")
      expect(M.history.bandTrial["magi|3"]).toBe(1)
      fresh("Magi")                                    -- the next wade has no arm: default, no draw
      a, h = M.bandRankOn(true)
      expect(a).toBe(false); expect(h).toBe("default")
      expect(M.history.bandTrial["magi|3"]).toBe(1)
    end)
  end)

  -- Review of e183acac (5): `mnem advise` ranks without a draw (today's order); it cached that as `_lastAdvice`, and the cape's
  -- path 1 then claimed by it in an "on" wade.
  it("offerSummary with noRecord leaves M._lastAdvice as it was", function()
    local mark = { list = { "Keep" }, recommend = "Keep" }
    trial(function()
      fresh("Magi")
      ataxiaWades = { boonStat = function() return nil end, insights = function() return { bstat = {} } end, onBand = function() end }
      M.echo = function() end
      M.scoreBoon = function(n) return opt(n, { { 30, "Defence" }, { 30, "y" } }) end
      M.rarityBadge = M.rarityBadge or function() return "" end
      local real = M._lastAdvice
      M._lastAdvice = mark
      local ok, err = pcall(function()
        M.offerSummary({ "Def" }, { noRecord = true })
        expect(M._lastAdvice).toBe(mark)
        M.run.lastOffered = { "Def" }
        M.offerSummary({ "Def" })
        expect(M._lastAdvice == mark).toBeFalse()
        expect(M._lastAdvice.recommend).toBe("Def")
      end)
      M._lastAdvice = real
      assert(ok, err)
    end)
  end)

  -- Review of 6da8eeb1 (6): a wade whose first screen got "default" (a failed read of insights.json is cached as {} for 300 s, or
  -- there is no file yet) could draw an arm at a later screen of the same wade.
  it("a wade whose first screen was 'default' stays default; the next wade draws", function()
    trial(function()
      fresh("Magi")
      local ins = {}
      ataxiaWades = { boonStat = function() return nil end, insights = function() return ins end }
      local a, h = M.bandRankOn(true)
      expect(a).toBe(false); expect(h).toBe("default")
      ins = { bstat = {} }                             -- the analysis is there now
      a, h = M.bandRankOn(true)
      expect(a).toBe(false); expect(h).toBe("default") -- the same wade: no draw
      expect(M.history.bandTrial).toBeNil()
      expect(M.history.bandArm).toBeNil()
      fresh("Magi")                                    -- the next wade (a start line)
      a, h = M.bandRankOn(true)
      expect(a).toBe(true); expect(h).toBe("trial")
      expect(M.history.bandTrial["magi|3"]).toBe(1)
    end)
  end)

  -- Review of 3cd86e16 (2): the mark is the wade's, so it moves with the wade's number (a missed start line: the first ripple makes
  -- a new number) and ends with the wade (the confirmed end line).
  it("a 'default' wade's mark goes with its number to the first ripple's new number", function()
    trial(function()
      fresh("Magi")
      local ins = {}
      ataxiaWades = { boonStat = function() return nil end, insights = function() return ins end }
      local a, h = M.bandRankOn(true)
      expect(h).toBe("default")
      local old = M.history.run
      M.history.run = old + 1                          -- 007 _historyNewRun, as 004 onRipple calls it for a missed start line
      M.bandArmCarry(old, M.history.run)
      expect(M.history.run == old).toBeFalse()
      ins = { bstat = {} }
      a, h = M.bandRankOn(true)
      expect(a).toBe(false); expect(h).toBe("default") -- the same wade
      expect(M.history.bandArm).toBeNil()
    end)
  end)

  it("an ended 'default' wade's mark does not block a new draw under the same number", function()
    trial(function()
      fresh("Magi")
      local ins = {}
      ataxiaWades = { boonStat = function() return nil end, insights = function() return ins end }
      local _, h = M.bandRankOn(true)
      expect(h).toBe("default")
      M.bandArmEnd()                                   -- the confirmed end line (004 onRunEnd)
      expect(M.history.bandNoTrial.ended).toBeTrue()
      ins = { bstat = {} }
      local a
      a, h = M.bandRankOn(true)                        -- the next wade, start line missed, the same number
      expect(h).toBe("trial")
      expect(M.history.bandTrial["magi|3"]).toBe(1)
    end)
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
  -- The one screen where this code and the Python reference differ on purpose (review of vNEXT): Stout's category is empty,
  -- and the reference (like the first release) kept its 10 category points in the inner points, 50 against 42.
  { id = "w3 r1 s0", top = "Divine Thunder Cataclysm", python = "Stout", today = "Divine Thunder Cataclysm", held = { "Stout" }, options = {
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
      local ok, err = pcall(M.applyBands, list, { held = held }, W)
      if not ok then ataxiaWades = realStats; error(err, 0) end
      -- TASK B: resistance gains are Defence regardless of the original category.
      -- Keep the recorded trial fixture intact; name the changed selections explicitly.
      local corrected = { ["w139 r9 s0"] = "Asphyxiation Mastery", ["w3 r1 s0"] = "Stout" }
      local expected = corrected[s.id] or s.top
      if list[1].name ~= expected then bad[#bad + 1] = s.id .. ": " .. list[1].name .. " (expected: " .. expected .. ")" end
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

M.run, M.history = nil, nil
for name, s in pairs(SAVED) do _G[name] = s.v end
