--[[mudlet
type: script
name: Bonuses
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    ============================================================================
    WHAT ARE OUR BOONS ACTUALLY GIVING US?  (v4.7.287, `mnem bonuses`)
    ============================================================================

    A run's boons arrive one at a time across an hour, each announced once on a screen that is
    gone a second later. Nothing in the package could answer "what am I currently immune to, how
    much fire resistance do I have, what is my strength right now" -- the offer-screen immunity
    note (v4.7.224) says it ONCE, at the moment of choosing, and `mnem boons` prints a flat list
    of names with no arithmetic.

    This aggregates the claimed set into the eight things worth knowing at a glance. It is PURE:
    it returns plain tables and touches no Geyser, so it is unit-tested. `012_Bonuses_Window`
    renders it, exactly as `005_Ripple_Map` is tested and `006_Ripple_Map_Window` is not.

    DERIVED FROM THE DESCRIPTION, NOT FROM A NAME TABLE
    ---------------------------------------------------
    The community window this was modelled on keeps ~47 hand-written `name -> amount` entries.
    Our house rule says otherwise (v4.7.264 attune-gating, v4.7.186 damage-suppression affixes):
    **parse the sentence, because the sentence always names its own numbers, and a name table
    goes stale on the entry after the last one someone added.**

    Measured against `M.BOON_SEED` before committing to it. The counts below are the SNAPSHOT
    THEY WERE TAKEN FROM -- 297 described entries, pre-rebalance. The catalogue is 326/299 as
    of the 2026-09-01 changes; the ratios are what the argument rests on, not the totals, and
    re-measuring is a script away (`tools/` scratch, or just count in `010_Boon_Seed.lua`):

        battlerage procs   9/9  parse cleanly
        stat bonuses      18/22 parse cleanly
        resistances       11/16 parse cleanly

    So the exceptions below are the residue, not the design -- SIX entries against the community
    file's forty-seven, each with a note saying WHY the sentence cannot carry it. Do not "tidy"
    them back into prose parsing; they are here because a regex provably cannot tell the two
    numbers apart. (This said "nine" from v4.7.287 until a doc review counted them: the plan
    estimated nine and the implementation needed six. A count in a comment is a claim.)
]]--

local M = ataxia.mnemosyne

-- ---------------------------------------------------------------------------
-- Exceptions: descriptions a regex cannot honestly read
-- ---------------------------------------------------------------------------
--
-- Two shapes end up here:
--   * TWO NUMBERS, opposite meanings -- "Gain 15% physical resistance, but lose 10% magical
--     resistance." A single pattern cannot say which belongs to which, and picking the first is
--     how you report a penalty as a bonus (the gear-audit `generate N%% less` trap, v4.7.208).
--   * TWO STATS, one number -- "increases your strength and constitution by an additional 1."
--
-- `Careless Whisperer` is deliberately ABSENT. The community file maps it to Cold +10; our seed
-- says "You are immune to masochism, hallucinations, and paranoia...". One of the two is wrong
-- and we have not confirmed which, so it contributes no resistance row rather than a guessed one.
M.BONUS_EXCEPTIONS = {
  ["Earthen Will"]      = { resist = { Physical = 15, Magical = -10 } },
  -- CHANGED 2026-09-01: was "Gain 3 dexterity but lose 2 constitution". Now a damage boon.
  -- Still an exception for the same reason -- two numbers, opposite signs, one sentence.
  ["Silvestri's Grace"] = { stat = { Damage = 25, Constitution = -1 } },
  ["Good Jera"]         = { stat = { Strength = 1, Constitution = 1 } },
  ["Rose of Pain"]      = { stat = { Intelligence = 3, Speed = 15 } },
  ["Dungeoneer"]        = { stat = { Damage = 5, Speed = 5 } },
  -- CONDITIONAL, not permanent: "infuses you FOR 60 SECONDS at the start of each new ripple".
  -- Held as a flat +30% it overstated the panel's headline for all but the first minute of every
  -- ripple -- the exact "conditional counted as unconditional" failure `_dmgGenericFrom` refuses
  -- for parsed sentences, which had been baked into the hand-written table instead.
  ["Furious Speed"]     = { stat = { Damage = 30 }, cond = "60s at each ripple start" },
}

local STAT_NAMES = {
  strength = "Strength", dexterity = "Dexterity", constitution = "Constitution",
  intelligence = "Intelligence",
}

-- Eight types, and the 2026-09-01 Mastery boons name eight to match -- six of them identically.
-- The two that differ are handled as ALIASES rather than by renaming a row:
--   `venom` -> Poison is CONFIRMED by our own catalogue, since Venom Mastery's description says
--     "poison damage" in so many words.
--   `arcane` gets its OWN row, NOT folded into Magical. Pairing them by elimination would be a
--     guess, and a guess here silently INFLATES a number the panel exists to be trusted on --
--     whereas a separate row asserts nothing and, if the two turn out to be the same thing, shows
--     you two rows to merge. `Antimagic Shell` and `Arcane Will` shipping in the same batch make
--     the pairing likely; likely is not read.
local RESIST_TYPES = {
  physical = "Physical", magical = "Magical", fire = "Fire", cold = "Cold",
  poison = "Poison", asphyxiation = "Asphyxiation", electric = "Electric", psychic = "Psychic",
  venom = "Poison", arcane = "Arcane",
  -- The catalogue says "magic" as often as "magical" ("10% magic, fire, cold, and poison
  -- resistance"), and only `magical` was a key -- so Stout and Shin Enhanced lost their
  -- Magical row while their other types resolved fine. A partial parse is the worst kind.
  magic = "Magical",
}

-- The DISTINCT display names, which is not the same list as the keys above -- `poison` and `venom`
-- both resolve to "Poison". Anything that iterates the types to write one row per type must walk
-- THIS, or an aliased type is written twice: the "All damage" fold below would have credited
-- Poison with the all-bonus once per alias.
local RESIST_ROWS = {}
do
  local seen = {}
  for _, t in pairs(RESIST_TYPES) do
    if not seen[t] then seen[t] = true; RESIST_ROWS[#RESIST_ROWS + 1] = t end
  end
  table.sort(RESIST_ROWS)
end

-- ---------------------------------------------------------------------------
-- Inputs
-- ---------------------------------------------------------------------------

-- Every boon claimed in the CURRENT run, with how many copies. Reads the same history the
-- `mnem boons` report does, so the window and the report can never disagree.
-- ONE ENTRY PER BOON, NOT PER CLAIM (deep review, v4.7.291). `_recordClaim` inserts a row for
-- every claim EVENT and never dedupes, so a boon echoed twice appeared twice here -- and
-- `bonusTotals` folded its description in once per row. The result was the base value multiplied
-- by the claim count, which is right only when a boon's echo happens to be an exact multiple of
-- its base. `Reckless Rage` is base 10% / echo 15%: claimed twice it reported +20% instead of
-- +15%. `Furious Speed` is worse -- its echo text DROPS the "20% resistance to all damage" clause
-- entirely, so the second claim was adding a resistance the upgraded form no longer grants.
-- The echo count is kept, because it selects the echo WORDING below.
function M._claimedBoons()
  local out, seen = {}, {}
  local h = M.history
  if not h or type(h.claims) ~= "table" then return out end
  for _, c in ipairs(h.claims) do
    if c.run == h.run and type(c.name) == "string" then
      local rec = seen[c.name]
      if rec then
        rec.echoes = math.max(rec.echoes, tonumber(c.echoes) or 1)
        rec.count = rec.count + 1
        rec.rarity = rec.rarity or c.rarity
      else
        rec = { name = c.name, echoes = tonumber(c.echoes) or 1, count = 1, rarity = c.rarity }
        seen[c.name] = rec
        out[#out + 1] = rec
      end
    end
  end
  -- `echoes` is what the claim RECORD said; `count` is how many times we saw it claimed. They
  -- normally agree, and where they do not the larger is the safer read of "how many do we hold".
  for _, r in ipairs(out) do r.echoes = math.max(r.echoes, r.count) end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- The wording for a boon, best source first: this run's own claim record (the live offer text),
-- then the all-time library, then the seed. Same ladder `_warnAttuneOnClaim` uses -- and the
-- fallback is load-bearing there for the same reason, so it is not belt-and-braces here either.
function M._bonusDesc(name, echoes)
  -- AN ECHOED BOON HAS ITS OWN SENTENCE. 38 seed entries carry `echo`, and it is not a multiplier
  -- of the base: `Reckless Rage` goes 10% -> 15%, and `Furious Speed`'s echo drops a whole clause.
  -- So when we hold two or more, that wording IS the description -- and where we have no echo text
  -- the base is used ONCE and nothing is scaled, because a multiplier we invented would be exactly
  -- the fabricated number this module exists to avoid.
  if (tonumber(echoes) or 1) >= 2 then
    local seed = M.BOON_SEED and M.BOON_SEED[name]
    if seed and seed.echo and seed.echo ~= "" then return seed.echo end
  end
  local _, desc = M._histBoonInfo(name)
  if desc and desc ~= "" then return desc end
  local lib = M.boonInfo and M.boonInfo(name)
  if lib and lib.description and lib.description ~= "" then return lib.description end
  local seed = M.BOON_SEED and M.BOON_SEED[name]
  return seed and seed.description or nil
end

-- ---------------------------------------------------------------------------
-- Parsers -- one per family, each built from wordings actually present in the seed
-- ---------------------------------------------------------------------------

-- Resistances come in THREE wordings, all live in the catalogue:
--   "Gain 25% resistance to electric damage."
--   "The memory of the War Veil grants 10% physical resistance."
--   "Your poison resistance is increased by 66% but ..."
-- The type and the number swap places between them, which is why this is three patterns rather
-- than one clever one.
-- Every damage type named in a fragment. A LIST is as common as a single type -- "an additional
-- 10% magic, fire, cold, and poison resistance" (Stout), "10% resistance to fire, cold, electric,
-- and magic damage" (Shin Enhanced) -- and the single-`%a+` patterns this used to have returned
-- nil for the first (all four resistances vanished from the panel) and captured only Fire from
-- the second (three of four silently dropped). Non-type words in the fragment ("and", "damage")
-- simply are not in the table, so no separator handling is needed.
-- Only "and" and a trailing "damage" may sit between the types; ANY other word means the capture
-- ran past the list and this is not a type list at all. That check is load-bearing: the pattern
-- `([%a,%s]-)%s*resistance` will happily span most of a sentence, and against Rose of Pain
-- ("...recovers 15% faster, but you suffer from permanent hallucinations, and your fire
-- resistance is reduced by 20%") it captured "faster, but you suffer ... and your fire" and
-- reported Fire +15 -- a number from an unrelated clause, with the sign inverted. Rejecting on an
-- unknown word makes the parser fall through to the branch that reads the sentence correctly.
local LIST_FILLER = { ["and"] = true, ["damage"] = true }

local function typesIn(fragment)
  local found = {}
  for w in (fragment or ""):gmatch("%a+") do
    local lw = w:lower()
    local t = RESIST_TYPES[lw]
    if t then
      found[#found + 1] = t
    elseif not LIST_FILLER[lw] then
      return {}   -- not a type list; let a later pattern have the sentence
    end
  end
  return found
end

-- One resistance clause of a description (the first that matches); M._resistFrom below reads the
-- LOSE clauses first and hands this the rest.
local function resistClause(desc)
  local out = {}

  -- Positive grants, three wordings, each allowing a comma list where the type sits.
  local n, list = desc:match("(%d+)%%%s+resistance to%s+([%a,%s]+)")
  if not n then n, list = desc:match("(%d+)%%%s+([%a,%s]-)%s*resistance") end
  if n then
    local types = typesIn(list)
    if #types > 0 then
      for _, t in ipairs(types) do out[t] = tonumber(n) end
      return out
    end
  end

  local t
  t, n = desc:match("(%a+)%s+resistance is increased by%s+(%d+)%%")
  if n and t and RESIST_TYPES[t:lower()] then
    out[RESIST_TYPES[t:lower()]] = tonumber(n)
    return out
  end

  -- "...and your fire resistance is reduced by 20%." (Rose of Pain). Parsed generically rather
  -- than pinned in BONUS_EXCEPTIONS: a penalty the panel drops reports a defence we do not have,
  -- and the sentence names its own number here perfectly well.
  t, n = desc:match("(%a+)%s+resistance is reduced by%s+(%d+)%%")
  if n and t and RESIST_TYPES[t:lower()] then
    out[RESIST_TYPES[t:lower()]] = -tonumber(n)
    return out
  end

  -- A WEAKNESS is a negative resistance and belongs on the same row, or the panel reports a
  -- defence we do not have. Two wordings, both live: "a 10% weakness to psychic damage"
  -- (Offspring's Error) and "you take 10% additional physical damage" (Violent Impulse).
  n, t = desc:match("(%d+)%%%s+weakness to%s+(%a+)")
  if not n then n, t = desc:match("[Yy]ou take%s+(%d+)%%%s+additional%s+(%a+)%s+damage") end
  if n and t and RESIST_TYPES[t:lower()] then
    out[RESIST_TYPES[t:lower()]] = -tonumber(n)
    return out
  end
  return nil
end

-- A GRANT AND A LOSS IN ONE SENTENCE (v4.7.605). Arcane Will: "Gain 25% magical resistance, but lose
-- 10% physical resistance." (the boon library, `mnem boonfill`). resistClause returns at its first
-- match, so the loss was never read: the panel showed a physical resistance that the boon takes
-- away, and the advisor charged the loss only through `_costLosses` (014) as a flat 10 points --
-- not as a weakness (1.5 points a percent) weighted by our physical share of the damage (43% in
-- our wades). Live 2026-12-04, ripple 44: Arcane Will scored 48 against Glass Cannon's 51 with
-- no physical charge at all. The LOSE clauses are read first and cut out, so a grant pattern
-- cannot take a loss's number as a grant; `_costLosses` leaves a resistance loss to this function,
-- so the advisor charges it once.
function M._resistFrom(desc)
  if type(desc) ~= "string" then return nil end
  local lost = {}
  local rest = desc:gsub("[Ll]ose%s+(%d+)%%%s+([%a,%s]-)%s*resistance", function(n, list)
    local types = typesIn(list)
    if #types == 0 then return nil end -- not a type list: leave the clause as it is
    for _, t in ipairs(types) do lost[t] = (lost[t] or 0) - tonumber(n) end
    return ""
  end)
  local out = resistClause(rest)
  if next(lost) == nil then return out end
  out = out or {}
  for t, v in pairs(lost) do out[t] = (out[t] or 0) + v end
  return out
end

-- Stat wordings, again all present in the seed:
--   "The Patron of Heroes increases your strength by 1."
--   "Gain 1 points of constitution."
--   "Your strength is increased by 5, but ..."
--   "grants you an additional 3 strength while active"
function M._statFrom(desc)
  if type(desc) ~= "string" then return nil end
  local out = {}
  local s, n = desc:match("increases your (%a+) by%s+(%d+)")
  if not s then s, n = desc:match("[Yy]our (%a+) is increased by%s+(%d+)") end
  if not s then n, s = desc:match("[Gg]ain (%d+) points? of (%a+)") end
  if not s then n, s = desc:match("additional (%d+) (%a+)") end
  if s and n and STAT_NAMES[s:lower()] then
    out[STAT_NAMES[s:lower()]] = tonumber(n)
    return out
  end
  return nil
end

-- Type-specific OUTGOING damage: "Your fire damage dealt is increased by 15% and you gain 10%
-- fire resistance."
--
-- Kept apart from the generic damage bonuses that land in STATS, because they are different
-- facts: a Damage stat lifts everything, this lifts one type. Folding them would tell a
-- Blademaster his void damage was up when only his fire was.
--
-- "dealt" is not always there (2026-12-04): Arcane Mastery says "Your magic damage is increased by 15% and you gain 10% magic
-- resistance" (kb/raw/live/2026-12-04_boon-library_arcane-mastery.txt), and the boon screen of v4.7.606 read only its resistance
-- half. "magic" -> Magical by RESIST_TYPES above; that this "magic damage" is the damage that the game prints as `magical`
-- ("Damage dealt: N (magical)", the Magi staffcast) is INFERRED: kb/mechanics/mnemosyne-boons.md, "The masteries".
function M._dmgBoostFrom(desc)
  if type(desc) ~= "string" then return nil end
  local t, n = desc:match("[Yy]our (%a+) damage dealt is increased by%s+(%d+)%%")
  if not t then t, n = desc:match("[Yy]our (%a+) damage is increased by%s+(%d+)%%") end
  if t and n and RESIST_TYPES[t:lower()] then
    return { [RESIST_TYPES[t:lower()]] = tonumber(n) }
  end
  return nil
end

-- GENERIC outgoing damage: the number a player actually asks for, and it ADDS.
--
-- Measured across the described entries before writing a pattern (297 of them at the time; 299
-- after the 2026-09-01 rebalance), and the measurement is the
-- whole design. 35 boons mention dealing more damage; only SEVEN are the thing you would want
-- summed into one figure:
--
--   "You deal 25% more damage but all mana costs now cost health."    Blood Pact
--   "Deal 10% more damage but you can no longer benefit from..."      Reckless Rage
--   "You deal 1% bonus damage."                                      Hidden Gem
--   "Gain 30% bonus damage, but you take 10% additional physical..."  Violent Impulse
--   "You deal 12% increased damage, but the spells invoked..."        Wild Magic
--   "You deal 10% bonus damage on the ground but..."                  Ormyrr Claws
--   "Your damage dealt is increased by 5% and your balance..."        Dungeoneer
--
-- The rest fall into two groups that must NOT be added to that total:
--
--   CONDITIONAL -- real, but only sometimes. "You deal 20% bonus damage WHILE you possess the
--     chrono blur defence", "10% more damage WHEN above 90% mana", "15% more damage TO ENEMIES
--     whose health percent is lower than yours". Summing these produces a headline that is wrong
--     almost all the time, which on a panel read to make decisions is worse than showing nothing.
--     They are listed with their condition and left out of the arithmetic.
--
--   ABILITY-SPECIFIC -- "Your STERNUM STRIKES deal an additional 300% damage" (Blossom of Pain),
--     "Your PAEAN REFRAIN ... increased by 200%" (Warmarch), "Your DRACONIC BLAST ability does 25%
--     more damage". Same distinction `_procFrom` already draws, and for the same reason: these
--     fire on one ability, not on every swing. They do not match the patterns below at all,
--     because every pattern requires the subject to be YOU and the object to be BARE "damage".
--     A boon in this group still appears in the BOONS section -- it is unquantified, not hidden.
--
-- Returns { pct = n, cond = "<the governing clause>" or nil }.
function M._dmgGenericFrom(desc)
  if type(desc) ~= "string" then return nil end
  -- A PER-UNIT bonus is not a flat one (v4.7.427). "You gain 4% bonus damage for every 1000
  -- maximum mana you have" matches "gain 4% bonus damage" below, and the panel showed +4% where
  -- the truth was +28%. `M._dmgScaledFrom` owns these sentences; this parser stands down.
  local low = desc:lower()
  if low:find("damage for every", 1, true) or low:find("damage for each point", 1, true) then
    return nil
  end
  local n =
    desc:match("[Yy]ou deal%s+(%d+)%%%s+[%a]+%s+damage")
    or desc:match("[Yy]ou deal%s+(%d+)%%%s+damage")
    or desc:match("^[Dd]eal%s+(%d+)%%%s+[%a]+%s+damage")
    or desc:match("[Gg]ain%s+(%d+)%%%s+bonus damage")
    or desc:match("[Yy]our damage dealt is increased by%s+(%d+)%%")
  if not n then return nil end
  -- The condition, if the sentence carries one. Captured rather than merely detected: "conditional
  -- +20%" is nearly useless and "+20% while chrono blur is up" is actionable, and the clause is
  -- sitting right there in the text we already have.
  -- The clause can come BEFORE the number as easily as after it: `Cavalry` opens "When you are
  -- mounted, ... you deal 10% more damage", and looking only to the right of the word "damage"
  -- read that as unconditional and folded a mounted-only bonus into the always-on total.
  local cond = desc:match("damage%s+(while[^.]+)")
      or desc:match("damage%s+(when[^.]+)")
      or desc:match("damage%s+(against[^.]+)")
      or desc:match("damage%s+(to enemies[^.]+)")
      or desc:match("^([Ww]hen [^,]+),")
      or desc:match("^([Ww]hile [^,]+),")
      or desc:match("damage%s+(on the ground)")
  return { pct = tonumber(n), cond = cond }
end

-- ---------------------------------------------------------------------------
-- PER-UNIT damage: the bonus is N% times a number about US (v4.7.427)
-- ---------------------------------------------------------------------------
--
-- User: "This boon is additive for how much mana we have" and "Brute force is based on strength.
-- we have 16. 16 x 4." Four wordings:
--   "You gain 4% bonus damage for every 1000 maximum mana you have."                 Mana Powered
--   "You gain 2% bonus damage for each point of strength, intelligence and dexterity
--    you have, ..."                                                                    Trainwreck
--   Brute Force / Mental Prowess / Deadly Finesse: 4% per point of one stat (user; their own
--   text is not in the seed, so `M.BOON_STAT_DAMAGE` (014) names the stat and 4 is the user's).
--
-- "For every 1000" counts WHOLE thousands (user, 2026-10-16): 7714 max mana is 7 x 4 = 28%.
-- The value needs a live number, so a boon whose number we do not have is LISTED and NOT SUMMED:
-- a total that silently treats an unknown strength as 0 is a wrong headline, not a cautious one.

local STAT_UNITS = { strength = true, intelligence = true, dexterity = true, constitution = true }
local STAT_SHORT = { strength = "str", intelligence = "int", dexterity = "dex", constitution = "con" }

-- The per-point default for the three single-stat boons with no text of their own (user-stated).
M.STAT_DAMAGE_PER_POINT = 4

-- Returns { per = n, units = { "strength", ... }, step = 1 } or { per, units = { "mana" }, step },
-- or nil when the boon is not a per-unit damage boon.
function M._dmgScaledFrom(name, desc)
  if type(desc) == "string" then
    local per, step, what = desc:match("(%d+)%%[%a%s]-damage%s+for every%s+(%d+)%s+maximum%s+(%a+)")
    if per then
      what = what:lower()
      if what == "mana" or what == "health" then
        return { per = tonumber(per), units = { what }, step = tonumber(step) }
      end
    end
    local rest
    per, rest = desc:match("(%d+)%%[%a%s]-damage%s+for each point of%s+(.+)")
    if per then
      -- The stat list ends at the first word that is neither a stat nor "and":
      -- "strength, intelligence and dexterity you have, but ..." -> three stats.
      local units = {}
      for w in rest:gmatch("%a+") do
        local lw = w:lower()
        if STAT_UNITS[lw] then units[#units + 1] = lw
        elseif lw ~= "and" then break end
      end
      if #units > 0 then return { per = tonumber(per), units = units, step = 1 } end
    end
  end
  local stat = M.BOON_STAT_DAMAGE and M.BOON_STAT_DAMAGE[name]
  if stat then
    return { per = M.STAT_DAMAGE_PER_POINT, units = { stat }, step = 1, assumed = true }
  end
  return nil
end

-- Our current value of a unit, or nil when we do not know it. Stats come from the STAT box
-- (`M.onStatLine`), max mana and health from gmcp, read live on every call.
function M._unitValue(unit)
  if STAT_UNITS[unit] then
    local s = ataxiaTemp and ataxiaTemp.charStats
    return s and tonumber(s[unit]) or nil
  end
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  if unit == "mana" then return v and tonumber(v.maxmp) or nil end
  if unit == "health" then return v and tonumber(v.maxhp) or nil end
  return nil
end

-- Apply a scaled entry: { pct, how } when every unit is known, else { missing = { units } }.
function M._dmgScaledValue(sc)
  local missing, total, parts = {}, 0, {}
  for _, u in ipairs(sc.units) do
    local v = M._unitValue(u)
    if v == nil then
      missing[#missing + 1] = u
    else
      total = total + v
      parts[#parts + 1] = sc.step > 1 and (v .. " max " .. u) or ((STAT_SHORT[u] or u) .. " " .. v)
    end
  end
  if #missing > 0 then return { missing = missing } end
  local n = math.floor(total / sc.step)
  local how = sc.per .. "% x " .. n .. " (" .. table.concat(parts, " + ") .. ")"
  if sc.assumed then how = how .. ", " .. sc.per .. "%/point per user" end
  return { pct = sc.per * n, how = how }
end

-- ---------------------------------------------------------------------------
-- Reading our stats from the STAT box (v4.7.427)
-- ---------------------------------------------------------------------------
--
-- The box prints two stats on some rows, so the trigger hands over the WHOLE line:
--   | Health  : 13215/13231 Willpower: 32495/32495 Strength : 16 Intelligence: 15 |
--   | Mana    : 7714/7714   Endurance: 40305/40355 Dexterity: 14 Constitution: 19 |
-- Kept on `ataxiaTemp`, never under `ataxia` (saved wholesale) nor `ataxia.data.char` (wiped on
-- every area change): a stat changes with a boon claim, so a reading restored from disk is a guess.
function M.onStatLine(line)
  if type(line) ~= "string" or not line:find("^%s*|") then return 0 end
  ataxiaTemp = ataxiaTemp or {}
  local found = 0
  for stat, n in line:gmatch("(%a+)%s*:%s*(%d+)") do
    local s = stat:lower()
    if STAT_UNITS[s] then
      ataxiaTemp.charStats = ataxiaTemp.charStats or {}
      ataxiaTemp.charStats[s] = tonumber(n)
      ataxiaTemp.charStats.at = getEpoch and getEpoch() or os.time()
      -- The mob-damage DB keys hits by primary stat and read only a different, rarer line.
      if ataxia and ataxia.data and ataxia.data.char then
        ataxia.data.char[STAT_SHORT[s]] = n
      end
      found = found + 1
    end
  end
  if found > 0 and ataxiaWades then ataxiaWades.onStats() end -- the wade log (020)
  -- One redraw per STAT block, not one per row.
  if found > 0 and tempTimer and M.bonuses and M.bonuses.refresh then
    if M._statRefreshT then pcall(killTimer, M._statRefreshT) end
    M._statRefreshT = tempTimer(0.3, function()
      M._statRefreshT = nil
      pcall(M.bonuses.refresh)
    end)
  end
  return found
end

-- A claim can change a stat (Heroic Strength), so the last reading stops being current.
function M._statInvalidate()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.statDirtyAt = getEpoch and getEpoch() or os.time()
end

M.STAT_ASK_GAP = 20

-- Do we need a STAT? Only when a claimed boon scales with a stat AND we have no reading, or the
-- reading predates a claim. No timed refresh: a STAT box mid-fight every few minutes is noise.
function M._statWanted()
  local need = false
  for _, b in ipairs(M._claimedBoons()) do
    local sc = M._dmgScaledFrom(b.name, M._bonusDesc(b.name, b.echoes))
    if sc then
      for _, u in ipairs(sc.units) do if STAT_UNITS[u] then need = true end end
    end
  end
  if not need then return false end
  local s = ataxiaTemp and ataxiaTemp.charStats
  if not (s and s.at) then return true end
  local dirty = ataxiaTemp.statDirtyAt
  return dirty ~= nil and s.at < dirty
end

-- Send STAT (not gagged: user's choice) when wanted, at most once per STAT_ASK_GAP seconds.
-- `force` is `mnem bonuses stat`. Returns true when it sent.
function M._statCheck(force)
  if not force and not M._statWanted() then return false end
  ataxiaTemp = ataxiaTemp or {}
  local now = getEpoch and getEpoch() or os.time()
  if not force and ataxiaTemp.statAskAt and now - ataxiaTemp.statAskAt < M.STAT_ASK_GAP then
    return false
  end
  ataxiaTemp.statAskAt = now
  if send then send("stat") end
  return true
end

-- ON-HIT affliction procs: "Your attacks have a 5% chance to afflict the target with weakness."
--
-- DELIBERATELY GATED ON "your attacks" (v4.7.287). The same "chance to afflict the target with"
-- phrasing also covers ability-specific procs -- the draconic blast breaths, `scream`, `confront`
-- -- and those are a different fact: they fire only when you use that one ability, where these
-- ride every swing. Folding them together would make the panel read as though a Dragon's blast
-- chance applied to ordinary attacks.
function M._procFrom(desc)
  if type(desc) ~= "string" then return nil end
  if not desc:lower():find("your attacks", 1, true) then return nil end
  local n, aff = desc:match("(%d+)%%%s+chance to afflict the target with%s+(%a+)")
  if not n then return nil end
  return { aff = aff:lower(), chance = tonumber(n) }
end

-- ---------------------------------------------------------------------------
-- Aggregation
-- ---------------------------------------------------------------------------

local function addInto(totals, tbl)
  for k, v in pairs(tbl or {}) do totals[k] = (totals[k] or 0) + v end
end

-- Resistance totals per damage type. An "All damage" grant is folded into EVERY type rather than
-- shown as its own row (the community window's call, and it is the right one): "+15% to
-- everything" and "+15% fire" are the same fact at the point of use, and a reader comparing two
-- rows should not have to add a hidden third.
function M.bonusTotals()
  local stats, resists, procs, immune, costs, dmg = {}, {}, {}, {}, {}, {}
  local allResist = 0
  local offense = { total = 0, rows = {}, conditional = {}, unknown = {} }

  for _, b in ipairs(M._claimedBoons()) do
    local desc = M._bonusDesc(b.name, b.echoes)
    local ex = M.BONUS_EXCEPTIONS[b.name]

    -- `Damage` is a PERCENTAGE, not a stat, so it is routed to the offense total rather than
    -- printed beside Strength and Constitution. It only ever arrives via an exception (a sentence
    -- carrying two numbers of opposite meaning), which is why it is peeled off here.
    local st = (ex and ex.stat) or M._statFrom(desc)
    if st and st.Damage then
      if ex and ex.cond then
        offense.conditional[#offense.conditional + 1] =
          { name = b.name, pct = st.Damage, cond = ex.cond }
      else
        offense.total = offense.total + st.Damage
        offense.rows[#offense.rows + 1] = { name = b.name, pct = st.Damage }
      end
      st = (function(t) local c = {}; for k, v in pairs(t) do if k ~= "Damage" then c[k] = v end end; return c end)(st)
    end
    addInto(stats, st)

    if ex and ex.resist then addInto(resists, ex.resist)
    else
      local r = M._resistFrom(desc)
      if r then addInto(resists, r) end
    end

    -- ALL-DAMAGE resistance. The percentage must be the one ADJACENT to the phrase, never just
    -- the first in the sentence: Ogre's Defence reads "You lose 2% critical strike chance, but you
    -- gain 10% resistance to all damage", and taking the first number credited it with 2% -- which
    -- is exactly the two-numbers-in-one-sentence trap `BONUS_EXCEPTIONS` exists for, reappearing
    -- in the one branch that was not reading its number positionally. Live panel showed +22% where
    -- the truth was +30%.
    if desc then
      -- Legacy of Giacinto names no type: "your body to iron that resists an additional 5% damage" (010).
      local all = desc:match("(%d+)%%%s+resistance to all damage")
        or desc:match("(%d+)%%%s+resistance to all")
        or desc:match("resists an additional (%d+)%% damage")
      if all then allResist = allResist + tonumber(all) end
    end

    addInto(dmg, M._dmgBoostFrom(desc))

    -- Generic damage, ADDITIVE (user, 2026-09-01). Only the always-on ones reach the total; a
    -- conditional bonus is recorded beside it with its clause so the headline stays honest.
    -- SKIPPED when an exception already supplied this boon's damage: both read the same sentence,
    -- and `Silvestri's Grace` ("You deal 25% more damage but lose 1 constitution") satisfies both,
    -- which totalled +50%. An exception exists precisely because the sentence cannot be parsed
    -- safely, so it is authoritative and the parser must stand down -- the same shape as the
    -- Poison alias double-count, one layer up.
    -- PER-UNIT first (v4.7.427): a boon read here is never also read as a flat bonus.
    local sc = M._dmgScaledFrom(b.name, desc)
    if sc then
      local v = M._dmgScaledValue(sc)
      if v.pct then
        offense.total = offense.total + v.pct
        offense.rows[#offense.rows + 1] = { name = b.name, pct = v.pct, how = v.how }
      else
        offense.unknown[#offense.unknown + 1] =
          { name = b.name, per = sc.per, step = sc.step, missing = v.missing }
      end
    end

    local g = (not sc) and (not (ex and ex.stat and ex.stat.Damage)) and M._dmgGenericFrom(desc) or nil
    if g then
      if g.cond then
        offense.conditional[#offense.conditional + 1] = { name = b.name, pct = g.pct, cond = g.cond }
      else
        offense.total = offense.total + g.pct
        offense.rows[#offense.rows + 1] = { name = b.name, pct = g.pct }
      end
    end

    local p = M._procFrom(desc)
    if p then procs[p.aff] = math.max(procs[p.aff] or 0, p.chance) end

    for _, c in ipairs((M._boonDrawbacks and M._boonDrawbacks(desc)) or {}) do
      costs[#costs + 1] = { cost = c, from = b.name }
    end
  end

  if allResist ~= 0 then
    for _, t in ipairs(RESIST_ROWS) do resists[t] = (resists[t] or 0) + allResist end
  end

  immune = (M.runImmunities and M.runImmunities()) or {}
  table.sort(offense.rows, function(a, b) return a.pct > b.pct end)
  table.sort(offense.conditional, function(a, b) return a.pct > b.pct end)
  return { stats = stats, resists = resists, procs = procs, immune = immune,
           costs = costs, dmg = dmg, offense = offense }
end

-- Is this boon INERT right now? Only a Shaman attunement can make one so, and the answer is
-- three-state: nil means "cannot tell" (non-Shaman, or SPIRIT BINDINGS never read), which must
-- never be rendered as "inert" -- a confident wrong answer on a panel is worse than a blank.
function M._bonusInert(name)
  local spirit = M._spiritGate and M._spiritGate(M._bonusDesc(name))
  if not spirit then return nil end
  if M._attuned(spirit) == false then return spirit end
  return nil
end

-- ---------------------------------------------------------------------------
-- Sections -- the render contract: { title, rows = { {text, colour, parts} } }, parts = { {text, colour}, ... }
-- ---------------------------------------------------------------------------

local RARITY_COLOUR = {
  common = "green", uncommon = "deep_sky_blue", rare = "dark_violet",
  -- `gold`, not the community file's `orange`: the orange family is reserved for new code.
  epic = "gold", legendary = "yellow", mythic = "red",
}

-- DAMAGE-TYPE COLOURS are the ONE table of the UI manual, section 12: `ataxiagui.style.DAMAGE`
-- (misc_scripts/047_Style.lua; keys in lower case). `silver` IS NOT IN our colour table -- that table
-- wholesale replaces Mudlet's, so it would throw on every render (CHANGELOG v4.7.136 names it
-- specifically); every name in S.DAMAGE is in 007. The module is read at CALL time, never at load:
-- 047 can load after this file.
--
-- TONES (manual sections 4, 5 and 6): a label is `grey`, a value is `white`, a value we do not know
-- is OPEN `gold` with a `?`, a fault is DANGER `indian_red`, a good effect on us is GOOD, and our own
-- proc is OURS. The fallback table holds the same names for a bare environment (a test without 047).
local TONE_FALLBACK = { label = "grey", value = "white", open = "gold", danger = "indian_red",
                        good = "medium_sea_green", ours = "DodgerBlue" }

local function tone(role)
  local S = ataxiagui and ataxiagui.style
  if S and S.TEXT and S.HL then
    if role == "label" then return S.TEXT.plain end
    if role == "value" then return S.TEXT.value end
    if role == "open" then return S.TEXT.open end
    if role == "danger" then return S.TEXT.danger end
    if role == "good" then return S.HL.good.colour end
    if role == "ours" then return S.HL.ours.colour end
  end
  return TONE_FALLBACK[role]
end
M._bonusTone = tone

local function typeColour(name)
  local S = ataxiagui and ataxiagui.style
  local c = S and S.DAMAGE and S.DAMAGE[tostring(name):lower()]
  return c or tone("value")
end

-- A row is a list of parts { text, colour }. `row.text` is the plain text (the tests and the console
-- report read it) and `row.colour` is the colour of the first part. A part with no text is left out.
local function row(...)
  local parts, text = {}, {}
  for _, p in ipairs({...}) do
    if p[1] and p[1] ~= "" then
      parts[#parts + 1] = p
      text[#text + 1] = p[1]
    end
  end
  return { text = table.concat(text), colour = parts[1] and parts[1][2] or tone("value"), parts = parts }
end

-- The cecho markup of one row and of one section title (manual section 11, Bonuses: titles `grey`,
-- upper case). Pure strings; 012 and the console report both use them.
function M.bonusRowMarkup(r)
  local out = {}
  for _, p in ipairs(r.parts or { { r.text, r.colour } }) do
    out[#out + 1] = "<" .. (p[2] or tone("value")) .. ">" .. p[1]
  end
  return table.concat(out) .. "<reset>"
end

function M.bonusTitleMarkup(title)
  return "<" .. tone("label") .. ">" .. tostring(title):upper() .. "<reset>"
end

local function sortedKeys(t)
  local k = {}
  for key in pairs(t or {}) do k[#k + 1] = key end
  table.sort(k)
  return k
end

local function signed(n)
  return (n > 0 and "+" or "") .. tostring(n)
end

function M.bonusSections()
  local T = M.bonusTotals()
  local out = {}
  local label, value = tone("label"), tone("value")

  local function section(title, rows)
    if #rows > 0 then out[#out + 1] = { title = title, rows = rows } end
  end

  -- AFFIXES -- what the ripple is doing TO us, first because it is the thing that kills.
  -- This ripple's (017), not every affix that the run has seen (v4.7.597). DANGER.
  local affixes = {}
  for _, name in ipairs(sortedKeys(ataxiaTemp and ataxiaTemp.mnemAffixes)) do
    affixes[#affixes + 1] = row({ name, tone("danger") })
  end
  section("AFFIXES", affixes)

  -- BOONS -- rarity-coloured, with INERT called out, and the rarity WORD in grey after the name
  -- (colour is never the only signal). A boon we hold but cannot use is the one most worth seeing,
  -- which is why it is marked rather than hidden.
  local boons = {}
  for _, b in ipairs(M._claimedBoons()) do
    local inert = M._bonusInert(b.name)
    local text = b.name .. (b.echoes > 1 and (" x" .. b.echoes) or "")
    if inert then text = text .. "  INERT (" .. inert .. ")" end
    local rarity = b.rarity
    if type(rarity) ~= "string" or rarity == "" then
      rarity = M._histBoonInfo and (M._histBoonInfo(b.name))
    end
    boons[#boons + 1] = row(
      { text, inert and "dim_grey" or (RARITY_COLOUR[tostring(rarity or ""):lower()] or "white") },
      { (type(rarity) == "string" and rarity ~= "") and ("  " .. rarity:lower()) or nil, label })
  end
  section("BOONS", boons)

  local stats = {}
  for _, k in ipairs(sortedKeys(T.stats)) do
    stats[#stats + 1] = row({ k .. "  ", label }, { signed(T.stats[k]), value })
  end
  section("STATS", stats)

  -- OFFENSE, above the defensive blocks: it is the number you are usually reading the panel for.
  -- TOTAL first, then the boons that make it up, so the figure is auditable rather than asserted.
  -- Label grey, value white; a value we do not know yet is gold with a `?`.
  local off = {}
  local O = T.offense or { total = 0, rows = {}, conditional = {}, unknown = {} }
  if O.total ~= 0 then
    off[#off + 1] = row({ "TOTAL  ", label }, { signed(O.total) .. "%", value }, { " damage", label })
  end
  for _, r in ipairs(O.rows) do
    off[#off + 1] = row({ "  ", label }, { signed(r.pct) .. "%", value }, { "  " .. r.name, label },
      { r.how and ("  " .. r.how) or nil, label })
  end
  -- A per-unit boon whose number we do not have yet: listed, not summed (v4.7.427).
  for _, r in ipairs(O.unknown or {}) do
    local unit = r.step > 1 and ("per " .. r.step .. " max " .. table.concat(r.missing, "/"))
      or ("per point of " .. table.concat(r.missing, "/"))
    off[#off + 1] = row({ "  ", label }, { "?", tone("open") },
      { "  " .. r.per .. "% " .. unit .. "  " .. r.name .. "  -- value unknown, type STAT", label })
  end
  -- Conditional bonuses are shown but NOT summed. A headline that is right only while some
  -- defence happens to be up is worse than no headline, and the clause is what makes it usable.
  for _, r in ipairs(O.conditional) do
    off[#off + 1] = row({ "  ", label }, { signed(r.pct) .. "%", value }, { "  " .. r.name .. "  " .. r.cond, label })
  end
  section("OFFENSE", off)

  -- RESISTANCES. When every type carries the SAME number there is nothing to compare, so the
  -- eight rows are collapsed to one -- which is what an "all damage" grant with no type-specific
  -- boon beside it produces, and it filled half the panel. The v4.7.287 reason for folding "all"
  -- into every type stands exactly as written: it exists so a reader comparing Fire against Cold
  -- does not have to add a hidden third row. Where there is no comparison to make, it buys
  -- nothing. A MIXED set still prints per type.
  local resists = {}
  local rkeys, same, first = sortedKeys(T.resists), true, nil
  for _, k in ipairs(rkeys) do
    if first == nil then first = T.resists[k] elseif T.resists[k] ~= first then same = false end
  end
  if same and first and first ~= 0 and #rkeys == #RESIST_ROWS then
    resists[1] = row({ "All types  ", label }, { signed(first) .. "%", value })
  else
    for _, k in ipairs(rkeys) do
      if T.resists[k] ~= 0 then
        resists[#resists + 1] = row({ k .. "  ", typeColour(k) }, { signed(T.resists[k]) .. "%", value })
      end
    end
  end
  section("RESISTANCES", resists)

  local dmg = {}
  for _, k in ipairs(sortedKeys(T.dmg)) do
    dmg[#dmg + 1] = row({ k .. "  ", typeColour(k) }, { signed(T.dmg[k]) .. "%", value })
  end
  section("DMG BOOSTS", dmg)

  -- AUDIT -- the game's own accounting, and the only thing on this panel that is MEASURED rather
  -- than derived from a sentence. Placed last of the numeric blocks: it is the check, not the
  -- headline. A delta appears only once there are two readings, because "no second reading yet"
  -- and "the boons bought nothing" are different answers and must not render alike.
  local aud = {}
  local A = M.audit or {}
  if A.current then
    local d = M._auditDelta and M._auditDelta() or nil
    local function scal(name, key, suffix)
      if type(A.current[key]) ~= "number" then return end
      local delta = d and d[key]
      aud[#aud + 1] = row({ name .. "  ", label }, { A.current[key] .. (suffix or ""), value },
        { delta and ("  (" .. signed(delta) .. " this run)") or nil, label })
    end
    scal("Crit rate", "critRate", "%")
    scal("Crit bonus", "critBonus", "")
    scal("Celerity", "celerity", "")
    for _, k in ipairs(sortedKeys(A.current.resists)) do
      local delta = d and d.resists[k]
      aud[#aud + 1] = row({ "  " .. k .. "  ", typeColour(k) }, { A.current.resists[k] .. "%", value },
        { delta and ("  (" .. signed(delta) .. ")") or nil, label })
    end
  end
  section("AUDIT (measured)", aud)

  -- IMMUNE TO is GOOD (a good effect on us); ON-HIT PROCS is OURS (our own proc).
  local immune = {}
  for _, aff in ipairs(sortedKeys(T.immune)) do
    immune[#immune + 1] = row({ aff .. "  (" .. tostring(T.immune[aff]) .. ")", tone("good") })
  end
  section("IMMUNE TO", immune)

  local procs = {}
  for _, aff in ipairs(sortedKeys(T.procs)) do
    procs[#procs + 1] = row({ aff .. "  ", tone("ours") }, { T.procs[aff] .. "%", value }, { " per hit", label })
  end
  section("ON-HIT PROCS", procs)

  -- COSTS last, and never omitted: every other section is upside, and a panel that only shows
  -- upside is a panel that lies by arrangement (v4.7.238 -- a grant can also carry a price).
  local costs = {}
  for _, c in ipairs(T.costs) do
    costs[#costs + 1] = row({ c.cost .. "  (" .. c.from .. ")", tone("danger") })
  end
  section("COSTS", costs)

  return out
end
