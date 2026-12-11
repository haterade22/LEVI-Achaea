--- test_mnem_bonuses.lua -- the Bonuses aggregation (mnemosyne/011_Bonuses.lua)
--
-- The PURE half of the bonuses panel. `012_Bonuses_Window` is Geyser and needs `main`, so it is
-- not tested here -- the same split as 005_Ripple_Map (tested) vs 006_Ripple_Map_Window (not).
--
-- What these pin is the design decision: the numbers are DERIVED FROM THE DESCRIPTION rather than
-- from a hand-maintained name->amount table, with a small exceptions list for sentences a regex
-- provably cannot read. Every wording asserted below is one that actually appears in
-- 010_Boon_Seed.lua -- they were sampled out of it before the parsers were written.

require("mock_mudlet")

ataxia = ataxia or {}
ataxia.mnemosyne = ataxia.mnemosyne or {}
local M = ataxia.mnemosyne

-- The boon text of Arcane Will, as the game gave it (kb/raw/live/2026-12-04_boon-library_arcane-will.txt).
local function arcaneWillText()
  local f = assert(io.open("kb/raw/live/2026-12-04_boon-library_arcane-will.txt", "r"))
  local text
  for l in f:lines() do text = text or l:gsub("\r$", ""):match("^Arcane Will: (.+)$") end
  f:close()
  return assert(text, "no Arcane Will row")
end


-- Minimal stand-ins for the collaborators 011 reads. Each is the real contract, not a shortcut:
-- _histBoonInfo returns (rarity, description); boonInfo returns a record; BOON_SEED is a map.
M.history = { run = 1, claims = {}, affixes = {}, boonLibrary = {} }
M.BOON_SEED = M.BOON_SEED or {}
function M._histBoonInfo(name) return nil, nil end
function M.boonInfo(name) return (M.history.boonLibrary or {})[name] end
function M.runImmunities() return M._testImmune or {} end
function M._boonDrawbacks(desc) return M._testCosts or {} end
function M._spiritGate(desc)
  return type(desc) == "string" and desc:match("attuned to ([A-Z][%a']+)") or nil
end
function M._attuned(spirit) return M._testAttuned end
function M.echo() end

dofile("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/011_Bonuses.lua")

local function reset()
  M.history = { run = 1, claims = {}, affixes = {}, boonLibrary = {} }
  M.BOON_SEED = {}
  M._testImmune, M._testCosts, M._testAttuned = nil, nil, nil
end

local function claim(name, desc, rarity, echoes, echoDesc)
  table.insert(M.history.claims, { run = 1, name = name, rarity = rarity, echoes = echoes })
  M.BOON_SEED[name] = { description = desc, rarity = rarity, echo = echoDesc }
end

local function sectionRows(title)
  for _, s in ipairs(M.bonusSections()) do
    if s.title == title then return s.rows end
  end
  return nil
end

-- ─── Parsers, against wordings taken from the real catalogue ─────────────────

describe("bonus parsers read the seed's own wordings", function()
  it("reads all three resistance phrasings", function()
    -- "Gain 25% resistance to electric damage."          (Argent Scales)
    expect(M._resistFrom("Gain 25% resistance to electric damage.").Electric).toBe(25)
    -- "...grants 10% physical resistance."               (Battle-Scarred)
    expect(M._resistFrom("The memory of the War Veil grants 10% physical resistance.").Physical).toBe(10)
    -- "Your poison resistance is increased by 66% but..."(Corrupted Blood)
    expect(M._resistFrom("Your poison resistance is increased by 66% but you suffer nausea.").Poison).toBe(66)
  end)

  it("reads all four stat phrasings", function()
    expect(M._statFrom("The Patron of Heroes increases your strength by 1.").Strength).toBe(1)
    expect(M._statFrom("Gain 1 points of constitution.").Constitution).toBe(1)
    expect(M._statFrom("Your strength is increased by 5, but you suffer stupidity.").Strength).toBe(5)
    expect(M._statFrom("Your stonefist defence grants you an additional 3 strength while active.").Strength).toBe(3)
  end)

  it("ignores prose that names no number it understands", function()
    expect(M._resistFrom("You are immune to the hellsight affliction.")).toBe(nil)
    expect(M._statFrom("The Smith's raw strength allows your attacks to bypass shields.")).toBe(nil)
    expect(M._resistFrom(nil)).toBe(nil)
  end)
end)

-- ON-HIT vs ABILITY-SPECIFIC is a real distinction, not tidiness: an ability proc fires only when
-- you use that one ability, where these ride every swing.
describe("on-hit procs are gated on 'your attacks'", function()
  it("takes a generic on-hit proc", function()
    local p = M._procFrom("Your attacks have a 5% chance to afflict the target with weakness.")
    expect(p.aff).toBe("weakness")
    expect(p.chance).toBe(5)
  end)

  it("REFUSES an ability-specific proc with the same phrasing", function()
    -- Dragonfire: the identical "chance to afflict the target with" clause, but it only fires on
    -- the blast. Folding it in would read as though it applied to ordinary attacks.
    expect(M._procFrom("Your draconic blast attack is imbued with a Red Dragon's breath, granting it a 20% chance to afflict the target with fear.")).toBe(nil)
    expect(M._procFrom("Your scream ability has a 20% chance to afflict the target with sensitivity.")).toBe(nil)
  end)
end)

-- ─── Aggregation ────────────────────────────────────────────────────────────

describe("bonus totals", function()
  it("sums the same stat across boons", function()
    reset()
    claim("Heroic Strength", "The Patron of Heroes increases your strength by 1.")
    claim("Meathead", "Your strength is increased by 5, but you suffer permanent stupidity.")
    expect(M.bonusTotals().stats.Strength).toBe(6)
  end)

  -- The EXCEPTIONS are the point of the design: a sentence with two numbers of opposite sign
  -- cannot be read by one pattern, and taking the first would report a penalty as a bonus.
  it("an exception overrides the parsed value", function()
    reset()
    claim("Earthen Will", "Gain 15% physical resistance, but lose 10% magical resistance.")
    local r = M.bonusTotals().resists
    expect(r.Physical).toBe(15)
    expect(r.Magical).toBe(-10)   -- since v4.7.605 the parser reads the LOSE clause too; they agree
  end)

  it("a boon with no exception still shows the resistance it takes away (Arcane Will)", function()
    reset()
    claim("Arcane Will", arcaneWillText())
    local r = M.bonusTotals().resists
    expect(r.Magical).toBe(25)
    expect(r.Physical).toBe(-10)  -- before v4.7.605: nil, a defence the panel said we kept
  end)

  -- "All damage" folds into every type rather than getting its own row: at the point of use
  -- "+15% to everything" and "+15% fire" are the same fact, and a reader comparing rows should
  -- not have to add a hidden third.
  it("folds an all-damage resistance into every type", function()
    reset()
    claim("Onyx Scales", "Gain 15% resistance to all damage.")
    claim("Azure Scales", "Gain 25% resistance to cold damage.")
    local r = M.bonusTotals().resists
    expect(r.Cold).toBe(40)     -- 25 specific + 15 all
    expect(r.Fire).toBe(15)     -- a type with no boon of its own still shows the all-bonus
  end)

  -- Legacy of Giacinto names no damage type (010_Boon_Seed.lua:203), so its 5% is to all damage.
  it("folds Legacy of Giacinto's untyped 5% into every type", function()
    reset()
    claim("Legacy of Giacinto", "You are always under the effects of an Alchemist petrifying compound, transforming your body to iron that resists an additional 5% damage.")
    local r = M.bonusTotals().resists
    expect(r.Fire).toBe(5)
    expect(r.Physical).toBe(5)
  end)

  -- ALIASES (v4.7.288). The 2026-09-01 Mastery boons name eight damage types to our eight, and
  -- two are worded differently: `venom` is our Poison -- confirmed by our own catalogue, since
  -- Venom Mastery's text says "poison damage" -- and `arcane` gets its OWN row rather than being
  -- folded into Magical, because pairing them is a guess and a guess inflates a number silently.
  it("reads an aliased damage type onto the row it belongs to", function()
    reset()
    claim("Venom Mastery", "Your venom damage dealt is increased by 15% and you gain 10% venom resistance.")
    local T = M.bonusTotals()
    expect(T.dmg.Poison).toBe(15)
    expect(T.resists.Poison).toBe(10)
  end)

  -- The alias created a trap: two KEYS resolve to one ROW, so anything iterating the type table
  -- to write one row per type writes the aliased row twice. The all-damage fold did exactly that
  -- the moment the alias was added, silently doubling Poison.
  it("gives an aliased type the all-damage bonus exactly ONCE", function()
    reset()
    claim("Onyx Scales", "Gain 15% resistance to all damage.")
    expect(M.bonusTotals().resists.Poison).toBe(15)  -- not 30, once per alias
  end)

  it("keeps type damage boosts out of the stat totals", function()
    reset()
    claim("Fire Mastery", "Your fire damage dealt is increased by 15% and you gain 10% fire resistance.")
    local T = M.bonusTotals()
    expect(T.dmg.Fire).toBe(15)
    expect(T.resists.Fire).toBe(10)  -- both halves of the one sentence, in the right sections
    expect(T.stats.Damage).toBe(nil) -- NOT folded into the generic damage stat
  end)

  -- The names are chosen so the BIGGER chance is seen FIRST: boons are folded in sorted order, so
  -- a plain last-write-wins would agree with `max` whenever the larger one happened to sort last.
  -- Breaking `math.max` back to an assignment passed against the obvious naming.
  it("takes the highest chance when two boons proc the same affliction", function()
    reset()
    claim("Ancient Minia", "Your attacks have a 12% chance to afflict the target with weakness.")
    claim("Zealous Minia", "Your attacks have a 5% chance to afflict the target with weakness.")
    expect(M.bonusTotals().procs.weakness).toBe(12)
  end)

  it("survives a claimed boon we have no description for", function()
    reset()
    table.insert(M.history.claims, { run = 1, name = "Unknown Thing" })
    local ok = pcall(M.bonusTotals)
    expect(ok).toBeTrue()
  end)

  it("ignores claims from a PREVIOUS run", function()
    reset()
    claim("Heroic Strength", "The Patron of Heroes increases your strength by 1.")
    M.history.claims[1].run = 0   -- last run's claim
    expect(M.bonusTotals().stats.Strength).toBe(nil)
  end)
end)

-- ─── OFFENSE: the number a player is actually asking for ────────────────────
--
-- 35 catalogue entries mention dealing more damage and only seven are the always-on, every-swing
-- kind. The other two groups are the point of these tests.

describe("generic damage bonuses", function()
  it("adds the always-on ones together", function()
    reset()
    claim("Violent Impulse", "Gain 30% bonus damage, but you take 10% additional physical damage.")
    claim("Wild Magic", "You deal 12% increased damage, but the spells invoked by your staffcast will now be out of your control.")
    claim("Hidden Gem", "You deal 1% bonus damage.")
    expect(M.bonusTotals().offense.total).toBe(43)
  end)

  it("reads the other live wordings", function()
    expect(M._dmgGenericFrom("Deal 10% more damage but you can no longer benefit from shields.").pct).toBe(10)
    expect(M._dmgGenericFrom("Your damage dealt is increased by 5% and your balance recovers 5% faster.").pct).toBe(5)
    expect(M._dmgGenericFrom("You deal 25% more damage but all mana costs now cost health.").pct).toBe(25)
  end)

  -- The `_procFrom` distinction again: an ability bonus fires on ONE ability, not every swing.
  -- Summing Warmarch's +200% into a headline would be off by 200 on almost every attack.
  it("REFUSES an ability-specific damage bonus", function()
    expect(M._dmgGenericFrom("Your sternum strikes deal an additional 300% damage.")).toBe(nil)
    expect(M._dmgGenericFrom("Your paean refrain can now target denizens, dealing psychic damage. This damage is increased by 200%.")).toBe(nil)
    expect(M._dmgGenericFrom("Your draconic blast ability does 25% more damage, and your breath weapon persists.")).toBe(nil)
  end)

  -- A conditional bonus is REAL but not always on. It is shown with its clause and kept out of
  -- the total: a headline that is right only while some defence happens to be up is worse than
  -- no headline on a panel read to make decisions.
  it("keeps a conditional bonus out of the total but records its condition", function()
    reset()
    claim("Flashforward", "You deal 20% bonus damage while you possess the chrono blur defence.")
    claim("Hidden Gem", "You deal 1% bonus damage.")
    local O = M.bonusTotals().offense
    expect(O.total).toBe(1)
    expect(#O.conditional).toBe(1)
    expect(O.conditional[1].name).toBe("Flashforward")
    expect(O.conditional[1].cond:find("chrono blur", 1, true) ~= nil).toBeTrue()
  end)

  -- Damage is a PERCENTAGE, not a stat, and only ever arrives via an exception. Printing it
  -- beside Strength would put two incomparable units in one column.
  it("routes an exception's Damage to OFFENSE, not to STATS", function()
    reset()
    claim("Silvestri's Grace", "You deal 25% more damage but lose 1 constitution.")
    local T = M.bonusTotals()
    expect(T.offense.total).toBe(25)
    expect(T.stats.Damage).toBe(nil)
    expect(T.stats.Constitution).toBe(-1)   -- the other half of the exception still lands
  end)
end)

-- ─── Two numbers in one sentence, again ─────────────────────────────────────

describe("all-damage resistance", function()
  -- LIVE BUG (2026-09-01): the panel showed +22% where the truth was +30%. The all-damage branch
  -- took the FIRST percentage in the sentence, and Ogre's Defence opens with an unrelated one.
  it("takes the percentage ATTACHED to the phrase, not the first in the sentence", function()
    reset()
    claim("Ogre's Defence", "You lose 2% critical strike chance, but you gain 10% resistance to all damage.")
    claim("Resilience of Lessers", "While you are in lesserform (not a Dragon or Elemental Lord) gain an additional 20% resistance to all damage.")
    expect(M.bonusTotals().resists.Fire).toBe(30)   -- not 22
  end)

  -- A weakness is a negative resistance and belongs on the same row, or the panel reports a
  -- defence we do not have.
  it("reads a weakness as a negative resistance, in both wordings", function()
    expect(M._resistFrom("Your grook heritage grants 3 intelligence but a 10% weakness to psychic damage.").Psychic).toBe(-10)
    expect(M._resistFrom("Gain 30% bonus damage, but you take 10% additional physical damage.").Physical).toBe(-10)
  end)

  it("nets a weakness against the all-damage grant on the SAME row", function()
    reset()
    claim("Ogre's Defence", "You lose 2% critical strike chance, but you gain 10% resistance to all damage.")
    claim("Violent Impulse", "Gain 30% bonus damage, but you take 10% additional physical damage.")
    local r = M.bonusTotals().resists
    expect(r.Physical).toBe(0)    -- +10 all, -10 physical
    expect(r.Fire).toBe(10)
  end)
end)

-- ─── Echoes: a second copy is a different sentence, not a second helping ────
--
-- `_recordClaim` inserts a row per claim EVENT and never dedupes, so the aggregation used to fold
-- a boon's description in once per row -- base value times claim count. That is right only when a
-- boon's echo happens to be an exact multiple of its base, and the real catalogue disagrees.

describe("echoed boons", function()
  it("uses the ECHO wording, not the base counted twice", function()
    reset()
    -- Reckless Rage, real seed text: base 10%, echo 15%. Counting the base twice gives 20%.
    claim("Reckless Rage", "Deal 10% more damage but you can no longer benefit from shields.",
          "uncommon", 1, "Deal 15% more damage but you can no longer benefit from shields.")
    table.insert(M.history.claims, { run = 1, name = "Reckless Rage", rarity = "uncommon", echoes = 2 })
    expect(M.bonusTotals().offense.total).toBe(15)
  end)

  -- Furious Speed's echo DROPS the "20% resistance to all damage" clause. Counting the base twice
  -- credited a resistance the upgraded form no longer grants at all -- worse than a wrong number,
  -- a wrong FACT.
  it("does not keep a clause the echo dropped", function()
    reset()
    claim("Furious Speed",
          "Granting you 30% increased damage, 5 additional celerity, and 20% resistance to all damage.",
          "legendary", 1,
          "Granting you 60% increased damage and 5 additional celerity.")
    table.insert(M.history.claims, { run = 1, name = "Furious Speed", rarity = "legendary", echoes = 2 })
    expect(M.bonusTotals().resists.Fire).toBe(nil)
  end)

  -- With no echo text we know nothing about the upgrade, so the base counts ONCE and nothing is
  -- scaled. An invented multiplier is exactly the fabricated number this module exists to avoid.
  it("counts an unknown echo ONCE rather than inventing a multiplier", function()
    reset()
    claim("Hidden Gem", "You deal 1% bonus damage.", "common", 1)
    table.insert(M.history.claims, { run = 1, name = "Hidden Gem", rarity = "common", echoes = 2 })
    expect(M.bonusTotals().offense.total).toBe(1)
  end)

  it("lists an echoed boon once, marked, rather than twice", function()
    reset()
    claim("Hidden Gem", "You deal 1% bonus damage.", "common", 1)
    table.insert(M.history.claims, { run = 1, name = "Hidden Gem", rarity = "common", echoes = 2 })
    local rows = sectionRows("BOONS")
    expect(#rows).toBe(1)
    expect(rows[1].text:find("x2", 1, true) ~= nil).toBeTrue()
  end)
end)

-- ─── Resistance sentences that name more than one type ──────────────────────

describe("multi-type resistance sentences", function()
  -- Stout, real seed text. The single-type pattern returned nil here, so ALL FOUR resistances
  -- vanished from the panel -- a silent nothing, which is the failure mode this codebase is
  -- worst at noticing.
  it("reads a comma list in the 'N% <list> resistance' form", function()
    local r = M._resistFrom("Your dwarven heritage grants you an additional 10% magic, fire, cold, and poison resistance.")
    expect(r.Magical).toBe(10)
    expect(r.Fire).toBe(10)
    expect(r.Cold).toBe(10)
    expect(r.Poison).toBe(10)
  end)

  -- Shin Enhanced. This one DID match before -- and captured only Fire, dropping three of four.
  it("reads a comma list in the 'resistance to <list> damage' form", function()
    local r = M._resistFrom("While in the Shin trance you gain an additional 10% resistance to fire, cold, electric, and magic damage.")
    expect(r.Fire).toBe(10)
    expect(r.Cold).toBe(10)
    expect(r.Electric).toBe(10)
    expect(r.Magical).toBe(10)
  end)

  it("still reads a single type, and still refuses prose with no type", function()
    expect(M._resistFrom("Gain 25% resistance to electric damage.").Electric).toBe(25)
    expect(M._resistFrom("You are immune to the hellsight affliction.")).toBe(nil)
  end)

  -- Rose of Pain: "...and your fire resistance is reduced by 20%." Parsed generically rather than
  -- pinned in the exceptions table -- a penalty the panel drops reports a defence we lack.
  it("reads a REDUCED resistance as a negative", function()
    local r = M._resistFrom("Your intelligence is increased by 3, and your equilibrium recovers 15% faster, but you suffer from permanent hallucinations, and your fire resistance is reduced by 20%.")
    expect(r.Fire).toBe(-20)
  end)

  -- Arcane Will, the text of the boon library (`mnem boonfill`, 2026-12-04; kb/raw/live/2026-12-04_boon-library_arcane-will.txt): a grant
  -- AND a loss in one sentence. Before v4.7.605 only the grant was read.
  it("reads a grant and a LOST resistance in one sentence", function()
    local r = M._resistFrom(arcaneWillText())
    expect(r.Magical).toBe(25)
    expect(r.Physical).toBe(-10)
  end)
end)

-- ─── Conditions that come BEFORE the number ─────────────────────────────────

describe("leading conditional clauses", function()
  -- Cavalry opens with its condition, so looking only to the right of the word "damage" read a
  -- mounted-only bonus as always-on.
  it("catches a condition stated before the damage clause", function()
    reset()
    claim("Cavalry", "When you are mounted, you gain 2 celerity and you deal 10% more damage, but you can no longer walk normally.")
    local O = M.bonusTotals().offense
    expect(O.total).toBe(0)
    expect(O.conditional[1].cond:find("mounted", 1, true) ~= nil).toBeTrue()
  end)

  -- Furious Speed is a 60-second proc at each ripple start, held in the exceptions table with no
  -- expiry -- so the panel claimed a flat +30% for whole ripples it did not apply to.
  it("keeps an exception's conditional bonus out of the total", function()
    reset()
    claim("Furious Speed", "The fury of the Skylord infuses you for 60 seconds at the start of each new ripple, granting you 30% increased damage.", "legendary")
    local O = M.bonusTotals().offense
    expect(O.total).toBe(0)
    expect(O.conditional[1].name).toBe("Furious Speed")
  end)
end)

-- ─── Sections ───────────────────────────────────────────────────────────────

describe("bonus sections", function()
  it("omits a section with no rows rather than printing an empty heading", function()
    reset()
    expect(#M.bonusSections()).toBe(0)
  end)

  -- A boon we hold but cannot use is the one most worth SEEING, so it is marked, not hidden.
  it("marks a Shaman boon INERT when its spirit is not attuned", function()
    reset()
    claim("Full Mettle Alchemist", "While attuned to Aspar, your attacks nourish you.", "uncommon")
    M._testAttuned = false
    local rows = sectionRows("BOONS")
    expect(rows[1].text:find("INERT", 1, true) ~= nil).toBeTrue()
    expect(rows[1].colour).toBe("dim_grey")
  end)

  -- THREE-STATE, and the middle state matters: nil means "cannot tell" (non-Shaman, or SPIRIT
  -- BINDINGS never read). Rendering that as INERT would be a confident wrong answer on a panel.
  it("does NOT mark it inert when attunement cannot be read", function()
    reset()
    claim("Full Mettle Alchemist", "While attuned to Aspar, your attacks nourish you.", "uncommon")
    M._testAttuned = nil
    expect(sectionRows("BOONS")[1].text:find("INERT", 1, true)).toBe(nil)
  end)

  -- Every other section is upside. A panel that shows only upside lies by arrangement.
  it("always shows COSTS when a boon has one", function()
    reset()
    claim("Meathead", "Your strength is increased by 5, but you suffer permanent stupidity.")
    M._testCosts = { "stupidity" }
    local rows = sectionRows("COSTS")
    expect(rows ~= nil).toBeTrue()
    expect(rows[1].text:find("stupidity", 1, true) ~= nil).toBeTrue()
  end)

  -- Eight identical rows carry one bit of information and filled half the live panel. The
  -- v4.7.287 reason for folding "all damage" into every type stands where there IS a comparison
  -- to make; where every row is the same number there is not.
  it("collapses the resistance rows when every type carries the same number", function()
    reset()
    claim("Ogre's Defence", "You lose 2% critical strike chance, but you gain 10% resistance to all damage.")
    local rows = sectionRows("RESISTANCES")
    expect(#rows).toBe(1)
    expect(rows[1].text).toBe("All types  +10%")
  end)

  it("still prints per type when ONE row differs", function()
    reset()
    claim("Ogre's Defence", "You lose 2% critical strike chance, but you gain 10% resistance to all damage.")
    claim("Violent Impulse", "Gain 30% bonus damage, but you take 10% additional physical damage.")
    local rows = sectionRows("RESISTANCES")
    expect(#rows > 1).toBeTrue()   -- Physical nets to 0 and the rest are +10: a real comparison
  end)

  it("lists this ripple's affixes first, and not one of an older ripple", function()
    reset()
    table.insert(M.history.affixes, { run = 1, name = "Prey" })
    claim("Heroic Strength", "The Patron of Heroes increases your strength by 1.")
    local saved = ataxiaTemp
    ataxiaTemp = { mnemAffixes = { Haemophiliac = "x" } }
    local ok, sections = pcall(M.bonusSections)
    ataxiaTemp = saved
    if not ok then error(sections, 0) end
    expect(sections[1].title).toBe("AFFIXES")
    expect(#sections[1].rows).toBe(1)
    expect(sections[1].rows[1].text).toBe("Haemophiliac")
  end)
end)

-- ─── Per-unit damage: Mana Powered, the stat boons, Trainwreck (v4.7.427) ─────

describe("per-unit damage boons are scaled by our own numbers", function()
  local MANA = "You gain 4% bonus damage for every 1000 maximum mana you have."
  local TRAIN = "You gain 2% bonus damage for each point of strength, intelligence and dexterity "
    .. "you have, but you suffer from permanent stuttering."

  -- Every global these tests touch is put back under pcall, because the suite shares one state.
  local function with(stats, maxmp, fn)
    local oldTemp, oldGmcp, oldStat = ataxiaTemp, gmcp, M.BOON_STAT_DAMAGE
    ataxiaTemp = { charStats = stats }
    gmcp = { Char = { Vitals = { maxmp = maxmp } } }
    M.BOON_STAT_DAMAGE = { ["Brute Force"] = "strength", ["Mental Prowess"] = "intelligence",
                           ["Deadly Finesse"] = "dexterity" }
    local ok, err = pcall(fn)
    ataxiaTemp, gmcp, M.BOON_STAT_DAMAGE = oldTemp, oldGmcp, oldStat
    if not ok then error(err, 0) end
  end

  it("counts WHOLE thousands of max mana (user: 7714 -> 4 x 7 = 28)", function()
    with(nil, "7714", function()
      reset()
      claim("Mana Powered", MANA)
      local O = M.bonusTotals().offense
      expect(O.total).toBe(28)
      expect(O.rows[1].how:find("7714 max mana", 1, true) ~= nil).toBeTrue()
    end)
    with(nil, 999, function()
      reset()
      claim("Mana Powered", MANA)
      expect(M.bonusTotals().offense.total).toBe(0)
      expect(#M.bonusTotals().offense.rows).toBe(1)   -- still listed, at +0
    end)
  end)

  it("the flat parser stands down for a per-unit sentence", function()
    -- Before v4.7.427 both read as a flat +4% / +2%.
    expect(M._dmgGenericFrom(MANA)).toBe(nil)
    expect(M._dmgGenericFrom(TRAIN)).toBe(nil)
    -- ...and a plain flat bonus still reads.
    expect(M._dmgGenericFrom("You deal 1% bonus damage.").pct).toBe(1)
  end)

  it("scales an undescribed stat boon by 4 per point (user: 16 strength x 4)", function()
    with({ strength = 16, at = 1 }, nil, function()
      reset()
      table.insert(M.history.claims, { run = 1, name = "Brute Force", echoes = 1 })
      local O = M.bonusTotals().offense
      expect(O.total).toBe(64)
      expect(#O.unknown).toBe(0)
    end)
  end)

  it("reads a stat list from the sentence (Trainwreck 16/15/14 -> +90)", function()
    with({ strength = 16, intelligence = 15, dexterity = 14, at = 1 }, nil, function()
      reset()
      claim("Trainwreck", TRAIN)
      expect(M.bonusTotals().offense.total).toBe(90)
    end)
  end)

  it("lists a boon whose stat is unknown and leaves it out of the total", function()
    with(nil, nil, function()
      reset()
      table.insert(M.history.claims, { run = 1, name = "Mental Prowess", echoes = 1 })
      claim("Hidden Gem", "You deal 1% bonus damage.")
      local O = M.bonusTotals().offense
      expect(O.total).toBe(1)
      expect(O.unknown[1].name).toBe("Mental Prowess")
      expect(O.unknown[1].missing[1]).toBe("intelligence")
      local found = false
      for _, r in ipairs(sectionRows("OFFENSE")) do
        if r.text:find("Mental Prowess", 1, true) and r.text:find("unknown", 1, true) then found = true end
      end
      expect(found).toBeTrue()
    end)
  end)

  it("reads both stats from one STAT box row and ignores other text", function()
    with(nil, nil, function()
      ataxiaTemp = {}
      local n = M.onStatLine(
        "| Health  : 13215/13231 Willpower: 32495/32495 Strength : 16 Intelligence: 15 |")
      expect(n).toBe(2)
      expect(M.onStatLine(
        "| Mana    : 7714/7714   Endurance: 40305/40355 Dexterity: 14 Constitution: 19 |")).toBe(2)
      expect(ataxiaTemp.charStats.strength).toBe(16)
      expect(ataxiaTemp.charStats.intelligence).toBe(15)
      expect(ataxiaTemp.charStats.dexterity).toBe(14)
      expect(ataxiaTemp.charStats.constitution).toBe(19)
      expect(M.onStatLine("He has Strength: 5")).toBe(0)   -- not a box row
    end)
  end)

  it("sends STAT only when a held boon needs a stat, once per gap, and again after a claim", function()
    local sent, oldSend, oldEpoch = {}, send, getEpoch
    local now = 1000
    send = function(c) sent[#sent + 1] = c end
    getEpoch = function() return now end
    local ok, err = pcall(function()
      with(nil, "7714", function()
        reset()
        claim("Mana Powered", MANA)                       -- needs mana only: no STAT
        expect(M._statCheck()).toBe(false)
        table.insert(M.history.claims, { run = 1, name = "Brute Force", echoes = 1 })
        expect(M._statCheck()).toBe(true)
        expect(sent[1]).toBe("stat")
        now = now + 5
        expect(M._statCheck()).toBe(false)               -- throttled
        M.onStatLine("| Health  : 1/1 Willpower: 1/1 Strength : 16 Intelligence: 15 |")
        now = now + 30
        expect(M._statCheck()).toBe(false)               -- reading is current
        now = now + 1
        M._statInvalidate()                              -- a claim landed after the reading
        expect(M._statCheck()).toBe(true)
        expect(#sent).toBe(2)
      end)
    end)
    send, getEpoch = oldSend, oldEpoch
    if not ok then error(err, 0) end
  end)
end)

-- Test files share ONE Lua state and run in sorted order, so the stubs above outlive this file
-- (`test_mnem_bonuses` sorts before `test_mnemosyne`). Drop them: every one is a `M.x = ...`
-- assignment in a real module, so nil lets the next file's dofile install the genuine article,
-- and the `or {}` idiom in 007_History rebuilds `history` cleanly.
M.history, M.BOON_SEED = nil, nil
M._histBoonInfo, M.boonInfo, M.runImmunities = nil, nil, nil
M._boonDrawbacks, M._spiritGate, M._attuned, M.echo = nil, nil, nil, nil
M._testImmune, M._testCosts, M._testAttuned = nil, nil, nil
