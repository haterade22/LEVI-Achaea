-- 014: the maintainer's class, usage and current-value rules (TASK B).
require("mock_mudlet")
local saved = {}
local function set(name, value) saved[name] = { _G[name] }; _G[name] = value end
set("ataxia", { settings = {}, mnemosyne = {} })
set("ataxiaTemp", {})
set("gmcp", { Char = { Status = { class = "Serpent" }, Vitals = {} } })
local ins, off = {}, {}
set("ataxiaWades", {
  insights = function() return ins end,
  offence = function(class) return off[class], off[class] and off[class].n or 0 end,
})
set("ataxia_bracers", function() return true end)
local dir = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/"
for _, f in ipairs({ "010_Boon_Seed.lua", "004_Parsers.lua", "011_Bonuses.lua", "014_Boon_Advisor.lua", "015_Boon_Combos.lua" }) do
  dofile(dir .. f)
end
local M, W = ataxia.mnemosyne, ataxia.mnemosyne.BOON_WEIGHTS
M.history = { boonLibrary = M.BOON_SEED }
M.boonInfo = function(name) return M.BOON_SEED[name] end
local function ctx(class, held) return { class = class or "Serpent", held = held or {}, immune = { clumsiness = true },
  cats = {}, resists = {}, ripple = 31 } end
local function score(name, class, held) return M.scoreBoon(name, ctx(class, held), W) end
local function part(r, word)
  for _, p in ipairs(r.parts) do if p.why:find(word, 1, true) then return p.pts end end
  return 0
end
local function lines(r, class, held) return M.offenceRows(r, ctx(class, held), class or "Serpent") end
local function has(s, word) return s and s:find(word, 1, true) ~= nil end
local function usage(class, row) ins.boon_usage = ins.boon_usage or {}; ins.boon_usage[class] = row end
local function reset()
  ins, off = {}, {}
  gmcp.Char.Vitals = {}
  ataxiaTemp.charStats = nil
end

describe("014 maintainer rules", function()
  it("Bravado is high only for our recklessness battlerage consumers", function()
    reset()
    for _, class in ipairs({ "Blademaster", "Magi" }) do
      local r = score("Haskor's Bravado", class)
      expect(r.score > score("Haskor's Bravado", "Serpent").score).toBeTrue()
      expect(has(lines(r, class)[1], "uses recklessness:")).toBeTrue()
    end
    for _, class in ipairs({ "Serpent", "Druid", "Infernal", "Blue Dragon", "Earth Lord", "Fire Lord" }) do
      local r = score("Haskor's Bravado", class)
      expect(M.bandOf(r, ctx(class), W) <= 0.5).toBeTrue()
      expect(lines(r, class)[1]).toBe("no attack of ours uses recklessness")
    end
  end)
  it("Deliquesce is a phase cost in the lowest usable band", function()
    reset()
    local r = score("Deliquesce")
    expect((M.bandOf(r, ctx(), W))).toBe(0.5)
    expect(r.score < 0).toBeTrue()
    expect(lines(r)[1]).toBe("20 s phased each ripple")
  end)
  -- 2026-12-11 (ripple 48, death record 2026-12-11_144044): the boon held us transfixed 21.65 s and stopped the escape
  -- tumble 3 s before a death. Its cut is a physical resistance by our physical share; the transfix is a cost.
  it("Echo of Nemuritoaure: the physical cut by our share, the transfix a cost named first, Costly", function()
    reset()
    usage("Serpent", { damage = { { from = 1, n = 40, w = 4, share = { Physical = .2, Cold = .5, Psychic = .3 } } } })
    local r = score("Echo of Nemuritoaure")
    expect(lines(r)[1]).toBe("cost: transfixed 7 s each time we fall below 35% health, where our escape acts")
    expect((M.bandOf(r, ctx(), W))).toBe(0.5)
    expect(part(r, "cost: transfixed")).toBe(-35)
    expect(string.format("%.1f", part(r, "+25% Physical resistance"))).toBe("45.0") -- 25 x 0.2/(1/3) x 3 (no. 3 type)
    local held = score("Echo of Nemuritoaure", "Serpent", { ["Echo of Nemuritoaure"] = true })
    expect(part(held, "cost: transfixed")).toBe(0)                -- held: the cost is already paid
  end)
  it("Fae estimates a cooldown-limited rate, then uses measured procs including zero", function()
    reset()
    usage("Serpent", { denial = { atk = 72, hits = 107, interval = 1.5, n = 12, held_n = 0 } })
    local r = score("Fae-Lapse")
    expect(has(lines(r)[1], "estimate: 3.1 procs a ripple = 3%")).toBeTrue()
    expect((M.bandOf(r, ctx(), W))).toBe(3)
    expect(part(r, "hits denied") < part(score("Indomitable"), "+1 constitution")).toBeTrue()
    usage("Serpent", { denial = { atk = 72, hits = 100, interval = 1.5, n = 12, held_n = 10,
      held_procs = 30, held_hits = 1000, held_atk = 720 } })
    r = score("Fae-Lapse")
    expect(has(lines(r)[1], "measured: 3.0 procs a ripple = 3%")).toBeTrue()
    expect(part(r, "hits denied")).toBe(part(score("Oracle"), "hits denied"))
    ins.boon_usage.Serpent.denial.held_procs = 0
    expect(has(lines(score("Fae-Lapse"))[1], "measured: 0.0 procs")).toBeTrue()
    expect(part(score("Fae-Lapse"), "hits denied")).toBe(0)
  end)
  it("Arcane Mastery's first line and damage score use this class's share", function()
    reset()
    off.Serpent = { n = 11, share = { Magical = 0 }, atk = 72, p = .61, m = 4, a = 1 }
    off.Magi = { n = 30, share = { Magical = .9 }, atk = 70, p = .5, m = 4, a = 1 }
    local r = score("Arcane Mastery")
    expect(part(r, "Magical damage")).toBe(0)
    expect(has(lines(r)[1], "magical: 0% of our damage (11 ripples): the damage half is worth nothing for serpent")).toBeTrue()
    expect(part(score("Arcane Mastery", "Magi"), "Magical damage")).toBe(11)
    expect(has(lines(score("Arcane Mastery", "Magi"), "Magi")[1], "90%")).toBeTrue()
  end)
  it("Maklak uses measured wall exits times removed followers, without losing its defence band", function()
    reset()
    usage("Serpent", { escape = { with = { n = 10, walls = 8, exits = 36, followers = 14 },
      without = { n = 20, walls = 2, exits = 105, followers = 68 } } })
    local r = score("Maklak's Promise")
    expect((M.bandOf(r, ctx(), W))).toBe(3)
    expect(part(r, "a defence for us: our icewall")).toBe(10)
    expect(has(lines(r)[1], "walled exits: 0.8 a ripple; followers after an exit 0.39 with it, 0.65 without (36 and 105 exits)")).toBeTrue()
  end)
  it("Sprightly weights sourced main stats and charges zero for an immune cost", function()
    reset()
    expect(score("Sprightly", "Serpent").score > score("Sprightly", "Magi").score).toBeTrue()
    expect(W.drawbackImmune).toBe(0)
    expect(part(score("Sprightly"), "cost:")).toBe(0)
    expect(has(lines(score("Sprightly"))[1], "+5 dexterity: a main stat for serpent")).toBeTrue()
    expect(has(table.concat(lines(score("Sprightly")), "\n"), "no measured effect yet (0 ripples with hit records)")).toBeTrue()
    off.Magi = { n = 30, share = { Physical = 0, Magical = 1 } }
    expect(part(score("Heroic Strength", "Magi"), "+1 strength")).toBe(2)
  end)
  it("a Trainwreck goal shows stat damage but only holding it scores that damage", function()
    reset()
    local base = score("Sprightly")
    local goal = { Meathead = true }
    expect(has(table.concat(lines(score("Sprightly", "Serpent", goal), "Serpent", goal), "\n"), "+5 dexterity = +10% damage with Trainwreck")).toBeTrue()
    expect(part(score("Sprightly", "Serpent", goal), "damage with Trainwreck")).toBe(0)
    expect(part(score("Sprightly", "Serpent", { Trainwreck = true }), "damage with Trainwreck")).toBe(8)
  end)
  it("resistance gains are defence; a resistance loss alone is not", function()
    reset()
    expect((M.bandOf(score("Ogre's Defence"), ctx(), W))).toBe(3)
    expect((M.bandOf(score("Earthen Will"), ctx(), W))).toBe(3)
    expect((M.bandOf({ name = "loss", score = -15, rec = { category = "Utility" },
      parts = { { pts = -15, why = "-10% Physical weakness" } } }, ctx(), W))).toBe(1)
    M.BOON_SEED["Test all loss"] = { description = "You lose 10% resistance to all damage.", category = "Utility" }
    expect((M.bandOf(score("Test all loss"), ctx(), W))).toBe(1)
    M.BOON_SEED["Test all loss"] = nil
  end)
  -- 010: "... transforming your body to iron that resists an additional 5% damage." No damage type is
  -- named, so it is 5% to all damage, and a resistance gain is defence.
  it("Legacy of Giacinto scores its 5% as resistance to all damage", function()
    reset()
    local r = score("Legacy of Giacinto")
    expect(table.concat(r.effects, "|")).toBe("+5% all resistance")
    expect(part(r, "+5% resistance to all damage") > 0).toBeTrue()
    expect((M.bandOf(r, ctx(), W))).toBe(3)
  end)
  it("the denial share, rather than rare rarity credit, keeps a small Fae effect below constitution", function()
    reset()
    local real = M.boonInfo
    M.boonInfo = function(name)
      local rec = real(name)
      if name == "Fae-Lapse" or name == "Oracle" or name == "Indomitable" then
        local copy = {}; for k, v in pairs(rec) do copy[k] = v end
        copy.category = name == "Fae-Lapse" and "Utility" or "Defence"
        copy.rarity = name == "Indomitable" and "common" or "rare"
        return copy
      end
      return rec
    end
    usage("Serpent", { denial = { held_n = 10, held_procs = 30, held_hits = 1000, held_atk = 720 } })
    local ok, err = pcall(function()
      local fb, fi = M.bandOf(score("Fae-Lapse"), ctx(), W)
      local ib, ii = M.bandOf(score("Indomitable"), ctx(), W)
      expect(fb).toBe(ib)
      expect(fi < ii).toBeTrue()
    end)
    M.boonInfo = real
    assert(ok, err)
  end)
  it("a mastery uses this class's incoming share and a measured zero gives no resist points", function()
    reset()
    usage("Serpent", { damage = { { from = 1, n = 11, w = 1, share = { Magical = 0, Physical = 1 } } } })
    off.Serpent = { n = 11, share = { Magical = 0 } }
    expect(part(score("Arcane Mastery"), "+10% Magical resistance")).toBe(0)
    usage("Magi", { damage = { { from = 1, n = 11, w = 1, share = { Magical = .5, Physical = .5 } } } })
    expect(part(score("Arcane Mastery", "Magi"), "+10% Magical resistance")).toBe(45)
  end)
  it("a small incoming sample is shown before a plain resist but keeps its old score gate", function()
    reset()
    usage("Serpent", { damage = { { from = 1, n = 5, w = 1, share = { Physical = .8 } } } })
    local r = score("Battle-Scarred")
    expect(part(r, "+10% Physical resistance")).toBe(10)
    expect(has(lines(r)[1], "physical: 80% of damage taken (5 ripples)")).toBeTrue()
  end)
  it("the rendered offer puts the class decision immediately below its name", function()
    reset()
    off.Serpent = { n = 11, share = { Magical = 0 }, atk = 72 }
    local oldEcho, oldContext, oldBadge, oldSay = cecho, M._advisorContext, M.rarityBadge, M.echo
    local out = {}
    cecho = function(s) out[#out + 1] = s end
    M.echo = cecho
    M._advisorContext = function() return ctx() end
    M.rarityBadge = function() return "" end
    local ok, err = pcall(M.offerSummary, { "Arcane Mastery" }, { noRecord = true })
    cecho, M._advisorContext, M.rarityBadge, M.echo = oldEcho, oldContext, oldBadge, oldSay
    assert(ok, err)
    local text = table.concat(out)
    local title = assert(text:find("<gold>Arcane Mastery", 1, true))
    local nextLine = text:sub(title):match("\n([^\n]+)")
    expect(has(nextLine, "magical: 0% of our damage (11 ripples): the damage half is worth nothing for serpent")).toBeTrue()
  end)
  it("combo chance multiplies missing parts, caps credit, and gives no credit to a locked chain", function()
    reset()
    off.Serpent = { n = 30, crit_share = 1, share = {} }
    usage("Serpent", { combo = { screens = 10, offers = { ["Ogre's Strike"] = 5, ["Ogre's Speed"] = 5 }, remaining = { ["31"] = 1 } } })
    local r = score("Ogre's Defence")
    expect(has(lines(r)[1], "about 25%")).toBeTrue()
    ins.boon_usage.Serpent.combo.offers["Ogre'sStrike"] = nil
    ins.boon_usage.Serpent.combo.offers["Ogre's Strike"] = 10
    ins.boon_usage.Serpent.combo.offers["Ogre's Speed"] = 10
    expect(part(score("Ogre's Defence"), "toward It All Ogre Now")).toBe(W.comboStep * 6)
    local before = M._conflictsFor
    M._conflictsFor = function(name) return name == "Ogre's Strike" and { "No Strike" } or {} end
    r = score("Ogre's Defence", "Serpent", { ["No Strike"] = true })
    M._conflictsFor = before
    expect(has(lines(r)[1], "locked out")).toBeTrue()
    expect(part(r, "toward It All Ogre Now")).toBe(W.comboStep)
  end)
  it("the first combo line is the chain whose value was scored", function()
    reset()
    usage("Serpent", { combo = { screens = 10, offers = { Hyperfixate = 8, ["Psychic Mastery"] = 8 }, remaining = { ["31"] = 1 } } })
    local r = score("Aurum Scales")
    expect(part(r, "toward Psychic Soul") > W.comboStep).toBeTrue()
    expect(has(lines(r)[1], "Psychic Soul:")).toBeTrue()
  end)
  it("ten held hit records enable the stat comparison and physical/magical shares weight their stats", function()
    reset()
    usage("Serpent", { stat_hits = { Sprightly = { with = { n = 10, hits = 900 }, without = { n = 20, hits = 2100 } } } })
    expect(has(table.concat(lines(score("Sprightly")), "\n"), "hits taken a ripple: 90.0 with it, 105.0 without (10 and 20 ripples")).toBeTrue()
    off.Magi = { n = 30, share = { Physical = 1, Magical = 0 } }
    expect(part(score("Heroic Strength", "Magi"), "+1 strength")).toBe(4)
    expect(part(score("Elder Wisdom", "Magi"), "+1 intelligence")).toBe(2)
  end)
  it("combo chance scores the final for this class and never moves the band's kind", function()
    reset()
    off.Serpent = { n = 30, share = { Physical = 1 }, p = .61, m = 4, a = 1, crit_share = .76 }
    usage("Serpent", { combo = { screens = 5545, offers = { ["Ogre's Strike"] = 58 }, remaining = { ["31"] = 11 } } })
    local held = { ["Ogre's Speed"] = true }
    local r = score("Ogre's Defence", "Serpent", held)
    expect(has(lines(r, "Serpent", held)[1], "It All Ogre Now: needs Ogre's Strike")).toBeTrue()
    expect(has(lines(r, "Serpent", held)[1], "about 11%")).toBeTrue()
    expect(part(r, "toward It All Ogre Now") > W.comboStep).toBeTrue()
    expect(r.score > score("Earthen Will", "Serpent", held).score).toBeTrue()
    expect((M.bandOf(r, ctx("Serpent", held), W))).toBe(3)
    ins.boon_usage.Serpent.combo.offers["Ogre's Strike"] = 0
    expect(has(lines(score("Ogre's Defence", "Serpent", held), "Serpent", held)[1], "never offered in our wades")).toBeTrue()
  end)
  it("Mana Powered scores full thousands and labels fractional thousands unverified", function()
    reset()
    gmcp.Char.Vitals.maxmp = "7788"
    local r = score("Mana Powered")
    expect(part(r, "damage now")).toBe(22)
    expect(has(lines(r)[1], "now: +28% damage (7,788 max mana: 7 x 4%")).toBeTrue()
    expect(has(lines(r)[1], "UNVERIFIED")).toBeTrue()
    gmcp.Char.Vitals.maxmp = nil
    expect(lines(score("Mana Powered"))[1]).toBe("max mana not known yet")
    expect(part(score("Mana Powered"), "damage now")).toBe(0)
  end)
  it("Berserker reads current rage, caps it, and does not invent mean rage", function()
    reset()
    gmcp.Char.Vitals.rage = "150"
    local r = score("Berserker's Edge")
    expect(part(r, "damage now")).toBe(80)
    expect(has(lines(r)[1], "now: +100% damage (150 rage; cap 100)")).toBeTrue()
    expect(has(table.concat(lines(r), "\n"), "mean rage: not recorded")).toBeTrue()
    gmcp.Char.Vitals.rage = nil
    expect(has(lines(score("Berserker's Edge"))[1], "rage not known yet")).toBeTrue()
  end)
  it("Trainwreck reads the same stats as the wade log and has no flat scaling credit", function()
    reset()
    ataxiaTemp.charStats = { strength = 12, intelligence = 13, dexterity = 20 }
    local r = score("Trainwreck")
    expect(part(r, "damage now")).toBe(72)
    expect(lines(r)[1]).toBe("now: +90% damage (str 12, int 13, dex 20)")
    expect(part(r, "damage scales with")).toBe(0)
    ataxiaTemp.charStats = nil
    expect(has(lines(score("Trainwreck"))[1], "stats not known yet")).toBeTrue()
  end)
  it("a class with no boon_usage row does not borrow the pooled damage of every class", function()
    reset()
    local asked, before = 0, ataxiaWades.dmgShare
    ataxiaWades.dmgShare = function() asked = asked + 1; return "pooled", 0.6, 45, 5, 1 end
    ins.boon_usage = { Serpent = { damage = {} } }
    score("Arcane Mastery", "Runewarden")
    expect(asked).toBe(0)
    ins.boon_usage = nil -- an older insights file has no boon_usage at all: the old reader stays
    score("Arcane Mastery", "Runewarden")
    expect(asked > 0).toBeTrue()
    ataxiaWades.dmgShare = before
  end)
  it("each dragon colour keeps its own usage rows and its own recklessness consumer", function()
    reset()
    usage("Red Dragon", { stat_hits = { Sprightly = { with = { n = 10, hits = 900 }, without = { n = 20, hits = 2100 } } } })
    expect(has(table.concat(lines(score("Sprightly", "Blue Dragon"), "Blue Dragon"), "\n"), "no measured effect yet")).toBeTrue()
    expect(has(table.concat(lines(score("Sprightly", "Red Dragon"), "Red Dragon"), "\n"), "hits taken a ripple: 90.0 with it")).toBeTrue()
    usage("Earth", { stat_hits = { Sprightly = { with = { n = 10, hits = 900 }, without = { n = 20, hits = 2100 } } } })
    expect(has(table.concat(lines(score("Sprightly", "earth Elemental Lord"), "earth Elemental Lord"), "\n"), "hits taken a ripple: 90.0 with it")).toBeTrue()
    local consumers = M._recklessnessConsumers
    consumers.bluedragon = "FROSTWAVE"
    local blue, red = score("Haskor's Bravado", "Blue Dragon"), score("Haskor's Bravado", "Red Dragon")
    consumers.bluedragon = nil
    expect(has(table.concat(lines(blue, "Blue Dragon"), "\n"), "uses recklessness: FROSTWAVE")).toBeTrue()
    expect(has(table.concat(lines(red, "Red Dragon"), "\n"), "no attack of ours uses recklessness")).toBeTrue()
  end)
  it("the type-damage headline names the ripples of the row whose share it prints", function()
    reset()
    local before = ataxiaWades.offence
    ataxiaWades.offence = function(class, ripple, least)
      local best, all
      for _, row in ipairs(ins.off[class] or {}) do
        if row.from == 1 then all = row.n end
        if row.from <= ripple and row.n >= (least or 0) and (not best or row.from > best.from) then best = row end
      end
      return best, all
    end
    ins.off = { Magi = { { from = 1, n = 45, share = { Magical = 0.08 } }, { from = 31, n = 3, share = { Magical = 0.25 } } } }
    local line = lines(score("Arcane Mastery", "Magi"), "Magi")[1]
    ataxiaWades.offence = before
    expect(has(line, "magical: 8% of our damage (45 ripples): +1.2% damage for magi")).toBeTrue()
  end)
  it("a Trainwreck chain that a held boon locks out is no goal, whatever part is held", function()
    reset()
    local before = M._conflictsFor
    M._conflictsFor = function(name) return name == "Poindexter" and { "BlockBoon" } or {} end
    local held = { Meathead = true, BlockBoon = true }
    local r = score("Sprightly", "Serpent", held)
    local text = table.concat(lines(r, "Serpent", held), "\n")
    M._conflictsFor = before
    expect(has(text, "with Trainwreck")).toBe(false)
  end)
  it("stat_hits are read for the class that is asked about, not only ctx.class", function()
    reset()
    usage("Serpent", { stat_hits = { Sprightly = { with = { n = 12, hits = 1080 }, without = { n = 20, hits = 2100 } } } })
    local r = score("Sprightly")
    local text = table.concat(M.offenceRows(r, { held = {}, ripple = 31 }, "Serpent"), "\n")
    expect(has(text, "hits taken a ripple: 90.0 with it, 105.0 without (12 and 20 ripples")).toBeTrue()
  end)
  it("the first combo line is the chain with the best value even when a later chain scores less", function()
    reset()
    usage("Serpent", { combo = { screens = 10, offers = { ["Verdant Scales"] = 10 }, remaining = { ["31"] = 5 } } })
    local held = { ["Argent Scales"] = true, ["Azure Scales"] = true, ["Crimson Scales"] = true, ["Onyx Scales"] = true }
    local r = score("Aurum Scales", "Serpent", held)
    expect(part(r, "toward Ivory Scales") > W.comboStep).toBeTrue()
    expect(has(lines(r, "Serpent", held)[1], "Ivory Scales:")).toBeTrue()
  end)
end)
for name, old in pairs(saved) do _G[name] = old[1] end
