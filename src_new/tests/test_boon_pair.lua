-- Immunity + cost pairs. Real seed, parsers and scorer, with the maintainer's screen.
-- Break-back: remove the pair lift in rankScored and the ripple-10 ranking test fails.
require("mock_mudlet")

local SAVED = {}
local function setGlobal(name, value)
  if SAVED[name] == nil then SAVED[name] = { v = _G[name] } end
  _G[name] = value
end

setGlobal("ataxia", { settings = {}, mnemosyne = {} })
setGlobal("ataxiaTemp", {})
setGlobal("ataxiaBasher", { inMnemosyne = true })
setGlobal("ataxiaWades", nil)
setGlobal("ataxiaCape", nil)
setGlobal("gmcp", { Char = { Status = { class = "Runewarden" }, Vitals = { hp = "100", maxhp = "100" } } })
setGlobal("getEpoch", function() return 100 end)
setGlobal("tempTimer", function() return 1 end)
setGlobal("ataxiaBasher_safeHpp", nil)
local said = {}
setGlobal("cecho", function(s) said[#said + 1] = s end)

local ok, err = pcall(function()
  local root = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/"
  dofile(root .. "010_Boon_Seed.lua")
  dofile(root .. "004_Parsers.lua")
  dofile(root .. "011_Bonuses.lua")
  local M = ataxia.mnemosyne
  -- These dependencies normally come from 001 and 007. Keep real claim resolution and confirmation.
  M._baseBoonName = function(n) return n and (n:gsub("^%(ECHO%)%s*", "")) end
  M._inRun = function() return false end -- telemetry off still supports the advisor
  M._quiet = function() return true end
  M._histBoonInfo = function() return nil, nil end
  M.decho = function(s) said[#said + 1] = s end
  M.echo = M.decho
  M.rarityBadge = function(s) return s:upper() end
  M._recordClaim = function(n)
    M.history.claims[#M.history.claims + 1] = { name = n, run = M.history.run }
  end
  M._captureLines = function() return true end
  dofile(root .. "014_Boon_Advisor.lua")
  local W = M.boonWeights()
  local names = { "Ashaxei's Mirror", "Abundance", "Lucid Mind", "Power Up", "Scout's Honour", "Restoration", "Creville's Legacy" }
  local categories = { ["Ashaxei's Mirror"] = "Defence", Abundance = "Defence", ["Lucid Mind"] = "Utility",
    ["Power Up"] = "Offence", ["Scout's Honour"] = "Utility", ["Creville's Legacy"] = "Offence" }
  local extra = {}
  M.boonInfo = function(n)
    if extra[n] then return extra[n] end
    if n == "Fixture utility" then return { description = "", category = "Utility" } end
    local seed = M.BOON_SEED[n]
    return seed and { description = seed.description, rarity = seed.rarity, category = categories[n],
      comboBoon = n == "Ashaxei's Mirror" or n == "Abundance" } or nil
  end
  -- Reconstruct the displayed scores in .tmp/bp/fix_pair.md, "His screen", using real weights.
  -- These are fixture inputs, not a claim about the maintainer's unseen history or sample sizes.
  M.comboFeeds = function(n)
    if n == "Ashaxei's Mirror" then return { "Mirror Calm" } end
    if n == "Abundance" then return { "Lifebloom" } end
    return {}
  end
  M.comboProgress = function() return { have = 0, need = 3, complete = false } end
  local function fresh(ripple, bands)
    said, extra = {}, {}
    ataxiaTemp = {}
    ataxiaCape = nil
    ataxiaBasher.inMnemosyne = true
    ataxiaWades = { affRate = function(aff)
      if aff == "dementia" then
        local points = 46 - W.category.utility - W.rarity.rare -- the supplied Lucid Mind score
        return "fixture rate", W.immunityShare * points / W.immunityNew, W.immunityRipples, W.immunityWades
      end
    end }
    -- Claim confirmation also notifies the wade recorder, even with telemetry off.
    ataxiaWades.onClaim = function() end
    ataxiaWades.onClaimed = function() end
    ataxiaWades.onScreen = function() end
    ataxia.settings.mnemBandRank = bands
    M.history = { run = 1, claims = { { name = "Fixture utility", run = 1 } } }
    M.run = { active = true, ripple = ripple, lastOffered = {} }
    for _, n in ipairs(names) do M.run.lastOffered[#M.run.lastOffered + 1] = n end
    M._lastAdvice = nil
    return M._advisorContext()
  end
  local function byName(list, name)
    for _, r in ipairs(list) do if r.name == name then return r end end
    error("missing option " .. name)
  end
  local function output() return table.concat(said, "\n"):gsub("<[^>]+>", "") end

  describe("immunity + cost pairs", function()
    it("ripple 10: Lucid Mind first, Creville second, RECOMMEND and PAIR printed", function()
      fresh(10, true)
      local ranked = M.offerSummary(M.run.lastOffered)
      expect(ranked[1].name).toBe("Lucid Mind")
      expect(ranked[2].name).toBe("Creville's Legacy")
      expect(ranked[1].band).toBe(ranked[2].band)
      local ctx = M._advisorContext()
      local a = M.scoreBoon("Lucid Mind", ctx, W)
      local immune = {}
      for k, v in pairs(ctx) do immune[k] = v end
      immune.immune = { dementia = true }
      local b = M.scoreBoon("Creville's Legacy", immune, W)
      local ab, bb = M.bandOf(a, ctx, W), M.bandOf(b, immune, W)
      expect(ranked[1].band).toBe(math.max(ab, bb) + 1)
      expect(table.concat(ranked[1].bandInfo.moves, "; ")).toContain("pair with Creville's Legacy: lifts dementia")
      expect(table.concat(ranked[2].effects, ", ")).toContain("cost: dementia (immune)")
      expect(table.concat(ranked[2].flags, ", "):find("NOT immune", 1, true)).toBeNil()
      expect(output()).toContain("RECOMMEND Lucid Mind")
      expect(output()).toContain("PAIR (2 picks): Lucid Mind first, then Creville's Legacy -- Lucid Mind makes you immune to dementia, so Creville's Legacy costs nothing")
      expect(output():find("PAIR", 1, true) < output():find("RECOMMEND", 1, true)).toBe(true)
    end)

    it("ripple 7: today's bands and scores stay, and the pair is information only", function()
      local ctx = fresh(7, true)
      local baseline = {}
      for _, n in ipairs(names) do baseline[#baseline + 1] = M.scoreBoon(n, ctx, W) end
      M.applyBands(baseline, ctx, W)
      expect(byName(baseline, "Ashaxei's Mirror").score).toBe(60)
      expect(byName(baseline, "Abundance").score).toBe(55)
      expect(byName(baseline, "Lucid Mind").score).toBe(46)
      expect(byName(baseline, "Creville's Legacy").score).toBe(-23)
      local ranked = M.offerSummary(M.run.lastOffered)
      expect(ranked[1].name).toBe("Ashaxei's Mirror")
      for i, r in ipairs(ranked) do
        expect(r.name).toBe(baseline[i].name)
        expect(r.score).toBe(baseline[i].score)
        expect(r.band).toBe(baseline[i].band)
        expect(r.inner).toBe(baseline[i].inner)
      end
      expect(output()).toContain("PAIR (next two-pick screen):")
    end)

    it("bands off: each member gets the pair sum and the immunity is first", function()
      local ctx = fresh(10, false)
      local immune = {}
      for k, v in pairs(ctx) do immune[k] = v end
      immune.immune = { dementia = true }
      local sum = M.scoreBoon("Lucid Mind", ctx, W).score + M.scoreBoon("Creville's Legacy", immune, W).score
      local ranked = M.rankOffer(names, ctx, W, false)
      expect(ranked[1].name).toBe("Lucid Mind")
      expect(ranked[2].name).toBe("Creville's Legacy")
      expect(ranked[1].score).toBe(sum)
      expect(ranked[2].score).toBe(sum)
      expect(ctx.immune.dementia).toBeNil()
    end)

    it("already immune: there is no open cost and no pair", function()
      local ctx = fresh(10, true)
      ctx.immune.dementia = true
      local ranked = M.rankOffer(names, ctx, W, true)
      expect(#M.costPairs(ranked, ctx, W)).toBe(0)
      expect(byName(ranked, "Creville's Legacy").band == 0.5).toBe(false)
    end)

    it("partial coverage of two open costs gives no pair", function()
      local ctx = fresh(10, true)
      extra["Two costs"] = { category = "Offence", description = "You attack 20% faster but suffer permanent dementia and stupidity." }
      expect(#M._boonDrawbacks(extra["Two costs"].description)).toBe(2)
      local ranked = M.rankOffer({ "Lucid Mind", "Two costs" }, ctx, W, true)
      expect(#M.costPairs(ranked, ctx, W)).toBe(0)
    end)

    it("a held conflict blocks either member, and mutual conflicts cannot form a pair", function()
      local ctx = fresh(10, true)
      local function conflict(name, other)
        local r = M.boonInfo(name)
        r.conflictsWith = { other }
        extra[name] = r
      end
      conflict("Creville's Legacy", "Fixture utility")
      expect(#M.costPairs(M.rankOffer(names, ctx, W, true), ctx, W)).toBe(0)
      extra = {}
      conflict("Lucid Mind", "Fixture utility")
      expect(#M.costPairs(M.rankOffer(names, ctx, W, true), ctx, W)).toBe(0)
      extra = {}
      conflict("Lucid Mind", "Creville's Legacy")
      expect(#M.costPairs(M.rankOffer(names, ctx, W, true), ctx, W)).toBe(0)
    end)

    it("complete coverage accepts multiple costs and never changes the caller's context", function()
      local ctx = fresh(10, true)
      extra["Wide immunity"] = { category = "Utility", description = "You are immune to the dementia and stupidity afflictions." }
      extra["Two costs"] = { category = "Offence", description = "You attack 20% faster but suffer permanent dementia and stupidity." }
      local original = ctx.immune
      local ranked = M.rankOffer({ "Wide immunity", "Two costs" }, ctx, W, true)
      expect(#M.costPairs(ranked, ctx, W)).toBe(1)
      expect(ranked[1].name).toBe("Wide immunity")
      expect(ctx.immune).toBe(original)
      expect(next(ctx.immune)).toBeNil()
      expect(ctx.held["Wide immunity"]).toBeNil()
      expect(table.concat(ranked[2].flags, "; "):find("NOT immune", 1, true)).toBeNil()
    end)

    it("the best pair uses combined inner points or scores, independent of option order", function()
      local ctx = fresh(10, true)
      extra["Wide immunity"] = { category = "Utility", rarity = "rare",
        description = "You are immune to the dementia and stupidity afflictions." }
      local offers = { "Lucid Mind", "Creville's Legacy", "Wide immunity" }
      for _, bands in ipairs({ true, false }) do
        local ranked = M.rankOffer(offers, ctx, W, bands)
        expect(ranked[1].name).toBe("Wide immunity")
        expect(ranked[2].name).toBe("Creville's Legacy")
        local reverse = M.rankOffer({ offers[3], offers[2], offers[1] }, ctx, W, bands)
        expect(reverse[1].name).toBe(ranked[1].name)
        expect(reverse[2].name).toBe(ranked[2].name)
      end
    end)

    it("second pick: a confirmed Lucid Mind claim keeps Creville's pair band", function()
      fresh(10, true)
      local before = M.offerSummary(M.run.lastOffered)
      local band = byName(before, "Creville's Legacy").band
      M.onBoonClaim("lucid")
      M.onBoonClaimConfirmed()
      said = {}
      local ranked = M.onAnotherPick()
      expect(ranked[1].name).toBe("Creville's Legacy")
      expect(ranked[1].band).toBe(band)
      expect(#ranked).toBe(#names - 1)
      expect(output()).toContain("RECOMMEND Creville's Legacy")
      expect(M._lastAdvice.ranked[1].name).toBe("Creville's Legacy")
      expect((M.offerPicks(M._advisorContext()))).toBe(1)
    end)

    it("second pick with bands off keeps the pair sum and trial parity", function()
      fresh(10, false)
      local before = M.offerSummary(M.run.lastOffered)
      local score = byName(before, "Creville's Legacy").score
      M.onBoonClaim("3") -- the game's original slot, not the advisor's sorted slot
      M.onBoonClaimConfirmed()
      local ranked = M.onAnotherPick()
      expect(ranked[1].name).toBe("Creville's Legacy")
      expect(ranked[1].score).toBe(score)
      expect(M.otherRecommend(ranked, M._advisorContext(), W, true)).toBe("Creville's Legacy")
    end)

    it("the trial recommends Lucid Mind in both orders without changing its input", function()
      local ctx = fresh(10, true)
      local on = M.rankOffer(names, ctx, W, true)
      local score, band = on[1].score, on[1].band
      expect(M.otherRecommend(on, ctx, W, false)).toBe("Lucid Mind")
      expect(on[1].score).toBe(score)
      expect(on[1].band).toBe(band)
      local off = M.rankOffer(names, ctx, W, false)
      expect(M.otherRecommend(off, ctx, W, true)).toBe("Lucid Mind")
      expect(ctx.immune.dementia).toBeNil()
    end)

    it("picks have a reason; ripple 1 and fifth ripples need an active run", function()
      local ctx = fresh(1, true)
      local count, why = M.offerPicks(ctx)
      expect(count).toBe(2)
      expect(type(why)).toBe("string")
      ctx.ripple = 5
      expect((M.offerPicks(ctx))).toBe(2)
      ctx.ripple = 0
      expect((M.offerPicks(ctx))).toBe(1)
      M.run.active, ataxiaBasher.inMnemosyne = false, false
      ctx.ripple = 10
      expect((M.offerPicks(ctx))).toBe(1)
      ataxiaBasher.inMnemosyne = true
    end)

    it("a new offer clears second-pick state, even with the same option names", function()
      fresh(7, true)
      M.offerSummary(M.run.lastOffered)
      M.onBoonClaim("Lucid Mind")
      M.onBoonClaimConfirmed()
      M.onAnotherPick()
      expect((M.offerPicks(M._advisorContext()))).toBe(1)
      M.onBoonsOffered()
      expect((M.offerPicks(M._advisorContext()))).toBe(1)
    end)

    it("no confirmed claim gives a reason, with no reranking", function()
      fresh(10, true)
      M.offerSummary(M.run.lastOffered)
      said = {}
      local ranked, why = M.onAnotherPick()
      expect(ranked).toBeNil()
      expect(type(why)).toBe("string")
      expect(#output() > 0).toBe(true)
      expect(output():find("RECOMMEND", 1, true)).toBeNil()
    end)

    it("P1: a remaining pick never lifts a fresh pair, including Negotiator", function()
      for _, ripple in ipairs({ 7, 10 }) do
        for _, bands in ipairs({ true, false }) do
          fresh(ripple, bands)
          M.run.lastOffered = { "Death's Demise", "Lucid Mind", "Creville's Legacy", "Abundance" }
          M.offerSummary(M.run.lastOffered)
          M.onBoonClaim("Death's Demise"); M.onBoonClaimConfirmed()
          local ranked = M.onAnotherPick()
          local b = byName(ranked, "Creville's Legacy")
          expect(b.pairOrder).toBeNil()
          expect(table.concat(b.flags, "; ")).toContain("NOT immune")
          expect((M.offerPicks(M._advisorContext()))).toBe(1)
        end
      end
    end)

    it("P1: a third pick retains the pair started on pick two", function()
      for _, bands in ipairs({ true, false }) do
        fresh(10, bands)
        M.offerSummary(M.run.lastOffered)
        local plan = ataxiaTemp.mnemBoonPair.plans[bands and "bands" or "score"]
        M.onBoonClaim("Abundance"); M.onBoonClaimConfirmed(); M.onAnotherPick()
        M.onBoonClaim("Lucid Mind"); M.onBoonClaimConfirmed()
        local ranked = M.onAnotherPick()
        expect(ranked[1].name).toBe("Creville's Legacy")
        expect(bands and ranked[1].band or ranked[1].score).toBe(bands and plan.band or plan.score)
        expect(#ranked).toBe(#names - 2)
      end
    end)

    it("P1: finishing one pair does not lift another pair on the third pick", function()
      fresh(10, true)
      extra["Second immunity"] = { description = "You are immune to the stupidity affliction." }
      extra["Second cost"] = { description = "You attack 20% faster but suffer permanent stupidity." }
      M.run.lastOffered = { "Lucid Mind", "Creville's Legacy", "Second immunity", "Second cost" }
      M.offerSummary(M.run.lastOffered)
      M.onBoonClaim("Lucid Mind"); M.onBoonClaimConfirmed(); M.onAnotherPick()
      M.onBoonClaim("Creville's Legacy"); M.onBoonClaimConfirmed()
      local ranked = M.onAnotherPick()
      expect(byName(ranked, "Second cost").band).toBe(0.5)
      expect(byName(ranked, "Second immunity").pairOrder).toBeNil()
    end)

    it("P2: a legendary pair stays below health and gains the existing cap inner bonus", function()
      local ctx = fresh(10, true)
      extra["Legendary cost"] = { rarity = "legendary", description = "You attack 20% faster but suffer permanent stupidity." }
      local offers = { "Academician", "Legendary cost", "Death's Demise" }
      local ranked = M.rankOffer(offers, ctx, W, true)
      local pair = ranked.pair
      expect(ranked[1].name).toBe("Death's Demise")
      expect(byName(ranked, "Academician").band).toBe(4)
      local ac = M.scoreBoon("Academician", ctx, W)
      local immuneCtx = {}; for k, v in pairs(ctx) do immuneCtx[k] = v end
      immuneCtx.immune = { stupidity = true }
      local bc = M.scoreBoon("Legendary cost", immuneCtx, W)
      local _, ai = M.bandOf(ac, ctx, W)
      local _, bi = M.bandOf(bc, immuneCtx, W)
      -- Existing band-4 cap: docs/plans/boon-bands.md:38, 014 BAND_CAP_INNER.
      expect(pair.inner).toBe(ai + bi + 30)
    end)

    it("P2: neither a costly immunity nor a still-costly partner can form a pair", function()
      for _, bands in ipairs({ true, false }) do
        local ctx = fresh(10, bands)
        extra["Costly immunity"] = { description = "You are immune to the dementia affliction but suffer permanent stupidity." }
        local ranked = M.rankOffer({ "Costly immunity", "Creville's Legacy" }, ctx, W, bands)
        expect(#M.costPairs(ranked, ctx, W)).toBe(0)
        for _, suffix in ipairs({ M.BOON_SEED["Reckless Rage"].description, M.BOON_SEED["Elixir Addict"].description }) do
          extra["Still costly"] = { description = M.BOON_SEED["Creville's Legacy"].description .. " " .. suffix }
          ranked = M.rankOffer({ "Lucid Mind", "Still costly" }, ctx, W, bands)
          expect(#M.costPairs(ranked, ctx, W)).toBe(0)
        end
      end
    end)

    it("P4: the cape sees refreshed advice and the pair line names only the remaining claim", function()
      fresh(10, true)
      M.offerSummary(M.run.lastOffered)
      M.onBoonClaim("Lucid Mind"); M.onBoonClaimConfirmed()
      local capeSaw
      ataxiaCape = { onAnotherPick = function() capeSaw = M._lastAdvice.ranked[1].name end }
      said = {}
      dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/130_Claim_Another_Boon.lua")
      expect(capeSaw).toBe("Creville's Legacy")
      expect(output()).toContain("PAIR (remaining pick): Creville's Legacy")
      expect(output():find("Lucid Mind first", 1, true)).toBeNil()
    end)

    it("the trigger still calls the advisor if the cape fails", function()
      fresh(10, true)
      M.offerSummary(M.run.lastOffered)
      M.onBoonClaim("Lucid Mind")
      M.onBoonClaimConfirmed()
      ataxiaCape = { onAnotherPick = function() error("cape fault") end }
      dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/130_Claim_Another_Boon.lua")
      ataxiaCape = nil
      expect(M._lastAdvice.ranked[1].name).toBe("Creville's Legacy")
    end)
  end)
end)

for name, s in pairs(SAVED) do _G[name] = s.v end
assert(ok, err)
