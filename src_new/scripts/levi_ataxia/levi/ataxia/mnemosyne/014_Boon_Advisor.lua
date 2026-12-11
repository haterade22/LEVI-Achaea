--[[mudlet
type: script
name: Boon Advisor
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
    WHICH BOON SHOULD I TAKE?  (v4.7.327, `mnem advise`)
    ============================================================================

    User: "After it boon contemplates the boon selection, it should give us a summary of the
    options and information it collected. I would even want it to start recommending some boons
    ... and maybe develop an auto picker." Then: "Defensive boons are a priority. To survive
    more" -- "It depends on the boons we have" -- "Each class will be different."

    So, once the offer screen's boons have been contemplated, one block: every option with its
    category, rarity, combo/echo status, what it actually does in short, and anything WRONG with
    it (already immune, conflicts with a boon we hold, inert without a spirit, a drawback) -- then
    a RECOMMEND line with the reason, and a reroll hint when every option is weak and one is left.

    THE SCORE IS A SUM OF NAMED PARTS, and every part is printed as a reason. A number nobody can
    explain cannot be tuned, and "each class will be different" means it WILL be tuned. The
    weights live in `M.BOON_WEIGHTS` (the defence-first default) with per-class overrides in
    `M.BOON_CLASS_WEIGHTS`, keyed by the GMCP class in lower case. Only the default is filled in:
    class numbers should come from play, not from a guess written here.

    RELATIVE TO WHAT WE HOLD. A resistance counts for less where we already resist that type, an
    immunity we already have counts for nothing, and a category we are short of this run gets a
    bonus -- so the same offer can be read differently at ripple 2 and ripple 12.

    It never claims by itself. One caller does (2026-12-04): the death cape's pick (021, `mnem capepick`)
    claims the option marked RECOMMEND (`M.recommendOf`) when the cape's stack would lapse on the screen.
]]--

local M = ataxia.mnemosyne

-- RECKLESSNESS GENERATED BEGIN by tools/boon_battlerage.py
local RECKLESSNESS_CONSUMERS = {
  blademaster = "STRIKE HEAD", -- kb/raw/abadmin/attainment_headstrike_2267.txt:6; basher/001 ataxiaBasher_blademasterBattlerage
  magi = "CAST FIREFALL AT", -- kb/raw/abadmin/attainment_firefall_2232.txt:6; basher/001 ataxiaBasher_magiBattlerage
}
-- RECKLESSNESS GENERATED END
M._recklessnessConsumers = RECKLESSNESS_CONSUMERS -- tests only

-- The defence-first default. Each number is "points per unit" of one fact the parsers can read.
M.BOON_WEIGHTS = {
  category = { defence = 30, offence = 15, utility = 12 }, -- the user's "defensive boons are a priority"
  categoryUnknown = 10,     -- never contemplated: we cannot tell
  -- RARITY (the maintainer, 2026-12-08, on a screen where Unhurried, LEGENDARY, scored 28 under Blood Pact, UNCOMMON, at 48: "Here
  -- Unhurried should be the top choice, it is a legendary, weighted higher by default (maybe highest weight) and immunity").
  -- A legendary now outweighs every category weight (defence 30); a mythical stays above it.
  rarity = { common = 0, uncommon = 5, rare = 12, epic = 20, legendary = 40, mythical = 50 },
  resistPerPct = 1.0,       -- +10% fire resistance = 10 points...
  resistSaturated = 0.4,    -- ...but only 40% of that where we already resist the type
  resistSaturatedAt = 30,   -- "already resist" means this much or more
  resistAllPerPct = 3.0,    -- resistance to ALL damage covers every type
  weaknessPerPct = 1.5,     -- a weakness costs more than the same resistance earns
  -- HOW MUCH OF OUR DAMAGE IS THAT TYPE (user, 2026-12-03: "is it worth the permanent affliction, that is the analysis we
  -- have to do. Do we receive more specific damage type ..."). The wade log (020) measures each type's share of the damage that
  -- we took from this ripple on; the two per-% weights above are multiplied by share / resistShare, inside the two bounds.
  -- In 46 recorded ripples physical was about half of it, magical 1%, and fire, cold and psychic came in spikes from one denizen kind.
  resistRipples = 30,       -- the wade log must have this many ripples with damage before a share changes a score...
  resistWades = 3,          -- ...from this many wades (as immunityWades)
  resistShare = 1 / 3,      -- a type with this share keeps the weight; three such types make resistAllPerPct
  resistLeast = 0.25,       -- a type that never hits us
  resistMost = 2.0,         -- the type that is most of it (physical)
  -- OUR TOP TYPES (the maintainer, 2026-12-07, on Battle-Scarred, "10% physical resistance", at 12 points: "Anything that
  -- offers damage reduction for like physical should be weighted higher than normal because it reduces the most damage we
  -- take (top 3 or 4) which is a lot throughout a wade"). A resistance or a weakness to a type that ranks in our top
  -- resistTopN by share (ataxiaWades.dmgRank, the same row as the share) counts resistTop times, on top of the share.
  resistTopN = 4,
  resistTop = 3.0,
  resistTopLeast = 0.10,    -- ...and only a type that is this share of our damage or more (a 1% type can rank 4th of 4)
  -- IMMUNITY (the maintainer, 2026-12-08: "immunity boons should be weighted higher, they are very important"; he chose "Raise the
  -- base from 8 to 20 points, still scaled by how often the affliction comes"). Was 8.
  immunityNew = 20,         -- per affliction we are not already immune to, times how often it comes (next four)
  immunityRipples = 30,     -- the wade log (020) must have this many ripples before its count changes a score...
  immunityWades = 3,        -- ...from this many wades: the ripples of one wade are one tower, not a sample of it (review, v4.7.600)
  immunityShare = 0.2,      -- an affliction that comes in this share of the ripples counts once
  immunityLeast = 0.25,     -- one that never comes
  immunityMost = 1.5,       -- one that comes all the time
  immunityAllRedundant = -20, -- an immunity boon that grants only what we already have
  -- An immunity to an affliction that a BOON of this run gives us for good (Outlaw after Corrupted Mind). The tower's rate says
  -- nothing here: we carry it in every ripple. The same size as the charge for taking it (drawbackAffFlat). It assumes, as the
  -- class cure does since v4.7.495, that the immunity ends the affliction that we already carry: not yet seen live.
  immunityEndsPermanent = 35,
  constitutionPerPoint = 5, -- health is survival
  statPerPoint = 2,
  mainStatPerPoint = 4,     -- sourced main stat, or base + (main-base) x our damage share
  denialPerPct = 1,        -- Oracle and Fae-Lapse: points per percent of incoming hits denied
  phaseCost = 35,          -- Deliquesce: a lost opening each ripple, Costly
  -- Echo of Nemuritoaure (2026-12-11): transfixed 7 s each time we fall below 35% health, the moment an escape must
  -- act. Ripple 48: 21.65 s transfixed, and it stopped the escape tumble 3 s before a death (death record
  -- 2026-12-11_144044). The same size as Deliquesce's lost opening: UNVERIFIED, nothing measures a transfix yet. Costly.
  transfixCost = 35,
  recklessnessUnused = 35, -- no battlerage of ours spends it, Costly
  damagePerPct = 0.8,       -- always-on generic damage
  damageConditionalPerPct = 0.3,
  damageTypePerPct = 0.3,   -- one damage type only, until the wade log has our share of it (M.typeDamageGain): 0.8 x a share of 3/8
  procPerPct = 2,           -- 5% on-hit affliction = 10
  -- DAMAGE THAT SCALES WITH A STAT (v4.7.362, user: "Mental Prowess ... score 38, +4% damage. These
  -- should be weighted high. There is also another one called brute force and another one based on
  -- dex. This is free damage based on your str, int or dex stat."). The generic parser reads only
  -- the one percentage in the sentence (0.8 a point -> 3), but the bonus multiplies by a stat we
  -- already have, so it is always-on damage many times that size. A flat, high bonus on top.
  statScalingDamage = 40,
  -- THE BEST BOONS (v4.7.363, user: "Death's Demise  Defence common echo x4 (ECHO)  score 35 --
  -- the best boon or gravedigger should be highest in score"). Big enough to top any offer.
  topTier = 150,
  -- FOOD FROM CORPSES (the maintainer, 2026-12-07, on Obligate Carnivore at score 25: "this is a critical boon to fight those
  -- higher wades, it means we dont need to bring in outside food, just eat corpses to stay full"; "should be weighted higher").
  ownFood = 60,             -- Obligate Carnivore while we do not hold it
  ownFoodShort = 60,        -- ...and more while the food banner has a sign (M.foodBannerFacts)
  -- AN ESCAPE WALL (the maintainer, 2026-12-07, on Maklak's Promise at score 28: "I know this says utility but to us it is a
  -- defensive boon for our system to be able to put up icewalls and escape when needed"). With it our icewall stops non-boss
  -- denizens, so the swarm escape and the hit and run shed their followers (009 S._maklakWalls). Only with Bracers of Frost.
  escapeWall = 50,          -- Maklak's Promise while we do not hold it and we hold Bracers of Frost
  -- A BOON THAT CURES MORE WHEN WE FOCUS (the maintainer, 2026-12-07, on Sohtanate's Suffering, "Defence uncommon score -14 ... cost:
  -- stupidity -- NOT immune": "How many times have we focused overall and cured two afflictions? Whats the usuage of this boon?
  -- Does that impact the weight, I think it should"). The wade log counts our FOCUS a ripple (020 R.focusRate); the boon cures one more
  -- mental affliction in each. The gain is that rate times focusCure. UNVERIFIED size: one extra cure is taken as worth one affliction
  -- that we do not have to eat a herb for, so focusCure was set to the old immunityNew (8); it is NOT raised with immunityNew (2026-12-08). Its cost, "all stupidity ... muddled further", hurts only while
  -- we are stupid: the flat charge for a permanent affliction does not fit, so with data the cost is focusStupidity times how often
  -- stupidity comes (the immunity rule). Without data both are skipped and the cost is as for any boon.
  focusCure = 8,            -- per extra cure a ripple
  -- The boon cures one more ONLY when a second mental affliction is there, so not every FOCUS gets it. The share that did, while we
  -- held it, is focusx / focus (020). Below focusHeldLeast FOCUS while held that share is noise (a handful of uses), so a fixed
  -- estimate is used: focusShareGuess, UNMEASURED (the share of FOCUS with 2+ mental afflictions on us is not recorded), kept low.
  focusHeldLeast = 20,
  focusShareGuess = 0.5,
  -- A BOON THAT TAKES OUR SHIELDS (the maintainer's rule for boon scores, 2026-12-07: first COUNT how often the thing the boon touches
  -- happens in our wades, then weigh the score by that usage, and show count, rate and sample). Reckless Rage ("Deal 10% more damage
  -- but you can no longer benefit from shields, prismatic barriers, or blood barriers.") was recommended at ripple 4 for its +10% and
  -- charged nothing for the shields; wade 198 died at ripple 40 without them. The wade log counts the ripples in which we used a
  -- shield (020 R.shieldRate). Charge = shieldsLostBase + share * shieldsLostPerShare, at most shieldsLostMost.
  -- FIRST SETTINGS, UNVERIFIED size: nothing measures what a lost shield costs; these only make a boon we lean on pay.
  -- The rate leaves out the cells where the basher refuses a shield by design (Reckless Rage held, Bravado, Rimewrought) and the
  -- wades with a gap in their recorded ripples (wade_stats.shield_rates).
  shieldsLostBase = 20,
  shieldsLostPerShare = 200,   -- at 15% of ripples: 20 + 30 = 50
  shieldsLostMost = 90,
  shieldsLostLeast = 20,       -- fewer recorded ripples than this for the class: use shieldsLostGuess
  shieldsLostWades = 3,        -- ...or fewer wades than this
  shieldsLostGuess = 50,       -- Magi and Runewarden together, 2026-12-08: 17 of 116 ripples (15%), 4 wades: 20 + 200 x 0.15
  focusStupidity = 15,      -- the stupidity cost at a rate of immunityShare (it scales like an immunity, immunityLeast to immunityMost)
  -- NO HEALING FROM MOSS OR POTASH (v4.7.368, user: "I would lower Elixir Addict as the downsides
  -- of not using potash is not worth it"). Elixir Addict: "Your health and mana elixirs are 20% more
  -- effective but you gain no health or mana from moss or potash" -- it tied Healing Metabolism at
  -- 36 because the cost was invisible to the parser. Charged whenever a boon says "gain no health".
  herbHealingLost = 30,
  -- A BOON THAT FEEDS ONE WE HOLD (v4.7.368, user: "if we have the boon where we can eat corpses it
  -- makes healing metabolism a higher pick by a lot"). See M.BOON_SYNERGY (empty since v4.7.454).
  synergyHeld = 40,
  -- A BOON THAT FITS THE CLASS THAT WE PLAY (2026-12-07, the maintainer: "There are some boons like Sharp mind that really go well
  -- in Achaea with classes like Monk (transmute opportunities), Magi with boon that takes 5 percent of their mana and turns it into
  -- damage"). See M.BOON_CLASS_SYNERGY. FIRST SETTINGS: no wade has measured them. strong = the class's core loop (about a
  -- defence boon's category and an epic's rarity: 30 + 20), some = it helps, bad = it hurts this class more than the others.
  classSynergy = { strong = 30, some = 12, bad = -20 },
  -- A COST IS ONLY CHEAP IF WE CAN TAKE IT (v4.7.331, user: "if a boon gives us something but
  -- costs an affliction or something we dont have immunity for, it should be scored significantly
  -- lower as the cost isn't worth it for the benefit"). A permanent affliction we cannot cure runs
  -- for the rest of the run, so it is not a small deduction from a big benefit -- it devalues the
  -- benefit itself. Hence a HAIRCUT on everything the boon earned, plus a flat charge; and hence
  -- next to nothing when we are already immune to exactly that affliction.
  drawbackKeep = 0.5,       -- how much of the boon's own score survives an un-immune cost
  drawbackAffFlat = 35,     -- ...and a flat charge on top, per affliction
  drawbackImmune = 0,       -- no cost and no second bonus for an immunity already scored
  drawback = -12,           -- a cost we cannot classify (kept for callers outside this file)
  -- A STAT TRADED AWAY IS NOT AN AFFLICTION (v4.7.332, user: "Ogre is a bit different. Because it
  -- is giving us something for removing a stat. I would rate those higher than corrupted breath
  -- for example. Or losing a stat but gaining X is a lot better"). Losing 2% critical strike for
  -- 10% resistance to all damage is a TRADE -- both sides are numbers, and the loss is bounded.
  -- So it is charged in the same currency as the gain (a straight subtraction, no haircut) and
  -- named in the summary, where before it was invisible and free.
  lossPerPct = 1.0,         -- "lose 2% critical strike chance" -> -2
  conflictsHeld = -100,     -- cannot be taken alongside a boon we hold
  inert = -60,              -- needs a spirit we are not attuned to
  combo = 3,
  echoHeld = 5,             -- an (ECHO) offer strengthens a boon we already hold
  categoryShort = 10,       -- a category we hold fewer of than the others this run
  comboStep = 12,           -- carries a COMBO recipe forward (v4.7.328)
  comboCompletes = 35,      -- ...and this one finishes it: the reward is free
  restoration = 8,          -- "Restore your resources instead."
  -- ...worth more than a permanent boon when we are hurt. 40 until 2026-12-08; the legendary weight rose by 30 (10 to 40), so 70: hurt
  -- Restoration is 78, above a plain legendary Defence (30 + 40 = 70) and Unhurried (60); at 40 every legendary beat it at 30% health.
  restorationLowHealth = 70,
  restorationLowAt = 50,    -- health percent
  -- suggest a reroll when the best option scores under this. 25 since 2026-12-08: with the new sizes an uncommon Offence (20) or a
  -- rare Utility (24) is a weak best option, and 20 would have hidden the hint for them.
  rerollBelow = 25,
}

-- Per class, only what DIFFERS from the default (merged over it). Empty until play says otherwise;
-- e.g. `M.BOON_CLASS_WEIGHTS.bard = { category = { offence = 20 } }`.
M.BOON_CLASS_WEIGHTS = M.BOON_CLASS_WEIGHTS or {}
-- Only sourced rows. Maintainer, 2026-12-10 (.tmp/am/fix_bra.md item 6).
M.CLASS_MAIN_STATS = M.CLASS_MAIN_STATS or {}
M.CLASS_MAIN_STATS.serpent = { "dexterity" }

-- The stat-scaling damage boons by NAME (v4.7.362), so they score high even before they have been
-- contemplated -- all three are in M.BOON_UNDESCRIBED, and an undescribed boon otherwise earns only
-- its category and rarity. A contemplated description that says "for each point of <stat>" is caught
-- as well (Trainwreck: "2% bonus damage for each point of strength, intelligence and dexterity").
-- The boons the user ranks above everything (v4.7.363). Each names the boon that makes it pointless:
-- Death's Demise ("health is increased to 133% of its normal maximum", 177% echoed) removes the death
-- cape's life-steal, which is exactly what Gravedigger ("Your death cape can now stack up to 200% of
-- your health") builds on -- so neither gets the bonus while we hold the other.
-- THE NUMBER IS THE SCREEN'S (2026-12-07, the maintainer: "This screen ... shows 133, but the real boon is now 177").
-- `value` finds the number in the text we judge (the offer screen's own row first, see M.scoreBoon), `fmt` says it,
-- and `base` is the number of the boon's first copy: an echo that raises it earns W.topTier x (value - base) / base more.
M.BOON_TOP_TIER = {
  ["Death's Demise"] = { why = "max health up to 133%", voidedBy = "Gravedigger",
                         value = "increased to (%d+)%% of its normal maximum", fmt = "max health up to %d%%", base = 133 },
  ["Gravedigger"] = { why = "death cape stacks to 200% health", voidedBy = "Death's Demise",
                      value = "stack up to (%d+)%% of your health", fmt = "death cape stacks to %d%% health", base = 200 },
  -- v4.7.371, user: "One of the best boons in game, should be scored as such." -- "Entering a new
  -- ripple invokes a memory of Lifegiver, granting you 1 additional life, up to the maximum."
  ["Star of Winter"] = { why = "an extra life every new ripple" },
}

-- Pairs that make each other better, scored on the offered boon when we already hold its partner:
-- { with = "<partner>", why = "<reason shown>" }.
--
-- EMPTY SINCE v4.7.454. v4.7.368 paired Healing Metabolism with Obligate Carnivore on the belief that
-- corpses kept "the satiation defence" up for free. The defence is the SATIATION skill alone (the
-- user's screen, 2026-10-26: GMCP added it with no food eaten), so corpses add nothing to it.
M.BOON_SYNERGY = {}

M.BOON_STAT_DAMAGE = {
  ["Brute Force"] = "strength",
  ["Mental Prowess"] = "intelligence",
  ["Deadly Finesse"] = "dexterity",
}

-- BOONS THAT FIT A CLASS (2026-12-07). { [boon] = { [class key] = { level, why } } }, level "strong" | "some" | "bad" (weights:
-- W.classSynergy). The class key is M.synergyClass: lower case, no spaces, every dragon "dragon", every elemental lord
-- "<element>lord". Each row comes from a census of the class documents; the table with each row's evidence is in
-- .claude/projects/mnemosyne/11-class-synergy.md, and a row whose mechanic the repository does not document is not here.
-- Forgeweaver is not in this table: its rows come from the class's armour (M.forgeweaverSynergy).
-- BEGIN GENERATED by tools/boon_synergy.py from .claude/projects/mnemosyne/class-synergy.json: do not edit
M.BOON_CLASS_SYNERGY = {
  ["Acidbreath"] = { dragon = { "some", "Black Dragon only: blast gains 20% sensitivity, only when blast is the round" } },
  ["Alacrity of the Genesis"] = { depthswalker = { "some", "Faster balance and eq while blur is up, and the DW basher keeps blur up" } },
  ["Apostatic"] = { jester = { "some", "Priestess tarot deals magic damage; basher can fling it, off by default" } },
  ["Army of the Dead"] = { apostate = { "strong", "Gravehands become a room hit; basher summons them as the round in each room" }, infernal = { "strong", "Tyranny calls gravehands; boon makes them a room hit, cast in each room" } },
  ["Aspect of Kkractle"] = { magi = { "strong", "Ashbeast surge becomes a room fire hit; basher summons and surges with it" } },
  ["Assassin's Blade"] = { serpent = { "strong", "Hidden opener: instant backstab replaces the swing" } },
  ["Blade of Celestia"] = { priest = { "strong", "Smite is the Priest swing in every basher round, so the proc rolls every round" } },
  ["Bladed Reflexes"] = { blademaster = { "strong", "20% less damage while shin augment is up; basher keeps the augment with the boon" } },
  ["Blood Pact"] = { magi = { "bad", "Magi pays mana on every cast; the boon turns all of it into health loss" } },
  ["Bloodletter's Fury"] = { psion = { "strong", "Rupture keeper is a basher rider; weaves become unblockable and +50% base damage" } },
  ["Coda"] = { bard = { "strong", "Changes the bladedance tempo to front 1 side 1 back 4; more back hits per cycle" } },
  ["Darkwalker"] = { serpent = { "some", "Rehides after each kill, feeding the Assassin's Blade backstab cycle" } },
  ["Deadly Flourish"] = { bard = { "some", "Flourish becomes a room cutting hit every 15 s; basher flourishes at 2+ denizens" } },
  ["Deathmage"] = { pariah = { "strong", "Epitaph advance is the Pariah attack in every non-shield round" } },
  ["Deathtempest"] = { apostate = { "some", "Soulstorm is a Necromancy attack the basher sends once per denizen with the boon" } },
  ["Disciple of Celestia"] = { priest = { "some", "Basher spends mana on angel power to refill the angel; kills now refill it" } },
  ["Disembowel"] = { dragon = { "some", "Gut is the default dragon swing; boon gives it 50% inhibit on the denizen" } },
  ["Divine Thunder Cataclysm"] = { blademaster = { "strong", "Shin thunderstorm becomes a room electric hit; basher casts it in crowds" } },
  ["Draconic Rampage"] = { dragon = { "strong", "Trample becomes a room cutting hit every 40 s; basher picks it at 2+ denizens" } },
  ["Draconic Sweep"] = { dragon = { "strong", "Tailsweep becomes a room blunt hit every 30 s; basher picks it at 2+ denizens" } },
  ["Dragonfire"] = { dragon = { "some", "Red Dragon only: blast gains 20% inhibit, only when blast is the round" } },
  ["Earthquake"] = { psion = { "some", "Upheaval rides the round as a room-wide blunt hit on spare equilibrium" } },
  ["Elusive Foolery"] = { jester = { "some", "Basher keeps slippery up with the boon for dex and entangle shrug" } },
  ["Falconer's Tactics"] = { runewarden = { "some", "Falcon rake rides each round; cooldown timer cut to 34% with the boon" } },
  ["Flashforward"] = { depthswalker = { "strong", "20% damage while chrono blur is up; basher keeps blur with the boon" } },
  ["Frostbite"] = { dragon = { "some", "Blue Dragon only: blast gains 20% aeon, only when blast is the round" } },
  ["Fulcrum's Legacy"] = { alchemist = { "some", "Educe, the attack, costs equilibrium; faster equilibrium means more educes" }, magi = { "some", "Staffcast and the room spells all cost equilibrium; 20% faster eq is more casts" }, occultist = { "some", "Warp, the only bash attack, costs 4 s of equilibrium; faster eq is more warps" } },
  ["Fury of Ages"] = { infernal = { "some", "Fury is a knight skill the Infernal basher toggles; boon adds strength and speed" }, runewarden = { "some", "Runewarden basher runs the fury on/off keeper; strength and balance, endurance x4" } },
  ["Graveborn"] = { apostate = { "strong", "Gravehands become a room engine every 15 s; basher summons in every room" }, infernal = { "strong", "Gravehands become a room engine every 15 s; basher tyrannies every room" } },
  ["Hammer and Nail"] = { runewarden = { "strong", "Basher sketches sowulu in crowded rooms so every swing splashes a second denizen" } },
  ["Herald of Infirmity"] = { depthswalker = { "strong", "25% more damage on degenerate and deteriorate, the aeonic cash-in" } },
  ["Hexweaver"] = { shaman = { "strong", "Default bash type is swiftcurse; charges no longer run out, so no rebuy round" } },
  ["Homebound"] = { runewarden = { "some", "Explorer sketches raido in the holding room; returning gives a full heal and cure" } },
  ["Hot Springs"] = { magi = { "strong", "Bloodboil heals 25% every 30 s; basher casts it as the Magi heal" } },
  ["Indiscriminate"] = { infernal = { "strong", "Arc hits the whole room; basher swaps the swing for arc at 3+ denizens" }, paladin = { "some", "Arc (Weaponmastery) replaces the Paladin swing in a crowd" }, runewarden = { "some", "Arc (Weaponmastery) replaces the swing in a crowd when bisect is not available" }, unnamable = { "some", "Unnamable bashes through the knight path, where arc replaces the swing in a crowd" } },
  ["Krenindalan Storm"] = { dragon = { "strong", "Breathstorm ticks hit the whole room; basher breathstorms first in each room" } },
  ["Lion's Wisdom"] = { blademaster = { "strong", "Doubles shin, which pays for augment, storms and infuses in the bash round" } },
  ["Maliceborn"] = { apostate = { "some", "Kill refund of life essence, which pays for gravehands, soulstorm and deathaura" }, infernal = { "some", "Kill refund of life essence, which Tyranny and deathaura spend" } },
  ["Master of Four"] = { magi = { "strong", "Simultaneity becomes four room hits every 30 s; basher casts it at 2+ denizens" } },
  ["Midnight Snow's Icy Heart"] = { blademaster = { "strong", "Shin blizzard becomes a room cold hit; basher casts it in crowds" } },
  ["Might of Sycaerunax"] = { dragon = { "strong", "Blast 25% stronger and breath persists; basher blasts every round with it" } },
  ["Mindbreak"] = { psion = { "strong", "Free psi shatter at 100 transcendence is a fixed part of the round; +500% on it" } },
  ["Motley Bop"] = { jester = { "some", "Bop may hit a second denizen; basher keeps bopping in a crowd with the boon" } },
  ["Organ Piercer"] = { dragon = { "some", "Rend gets a 3% vitals strike; basher swaps gut for rend with the boon" } },
  ["Panoply"] = { psion = { "strong", "Weave flurry becomes the main swing of every Psion round" } },
  ["Pavonian"] = { alchemist = { "strong", "Wrack rides beside every educe; boon makes it unblockable and 25% stronger" } },
  ["Primordial Will"] = { airlord = { "some", "Lords only: immune to own asphyxiation damage, but 30% more from other lord damage types" }, earthlord = { "some", "Lords only: immune to own blunt damage, but 30% more from other lord damage types" }, firelord = { "some", "Lords only: immune to own fire damage, but 30% more from other lord damage types" }, waterlord = { "some", "Lords only: immune to own cold damage, but 30% more from other lord damage types" } },
  ["Prophet of Creation"] = { psion = { "some", "Free psi foresight dodge goes at the front of each round" } },
  ["Psiblast"] = { dragon = { "some", "Gold Dragon only: blast gains 20% clumsiness, only when blast is the round" } },
  ["Psiwave"] = { psion = { "strong", "Radiate replaces the transcendence shatter as a room-wide magic hit" } },
  ["Pure Mana"] = { magi = { "strong", "Staffcast is the Magi bash swing; boon turns 5% mana into bonus damage per cast" } },
  ["Purifying Salt"] = { alchemist = { "strong", "Educe salt becomes a room-wide magic hit; basher uses it at 2+ denizens" } },
  ["Rat Catcher"] = { alchemist = { "some", "Extispicy crit defence is kept while bashing; boon makes it permanent plus 2% crit" } },
  ["Razor Clarity"] = { psion = { "strong", "Basher keeps the emulation clarity defence up; +50% damage and +2% crit while it holds" } },
  ["Resilience of Lessers"] = { airlord = { "bad", "Works only in lesserform; our lord basher runs in elemental form, so no effect" }, dragon = { "bad", "Only works out of dragonform; a Dragon bashes as a dragon, so it gives nothing" }, earthlord = { "bad", "Works only in lesserform; our lord basher runs in elemental form, so no effect" }, firelord = { "bad", "Works only in lesserform; our lord basher runs in elemental form, so no effect" }, waterlord = { "bad", "Works only in lesserform; our lord basher runs in elemental form, so no effect" } },
  ["Resourceful"] = { infernal = { "some", "For an Infernal the class resource is life essence; lets Tyranny fire every room" } },
  ["Roaring Laughter"] = { jester = { "strong", "Badjoke hits again and stuns the room; builds on the Tough Crowd badjoke" } },
  ["Roth"] = { psion = { "some", "Enact wrath heal goes from 120 s below 50% to 30 s below 75% health" } },
  ["Rust"] = { alchemist = { "some", "Educe iron is the default attack; boon adds fire damage and sensitivity" } },
  ["Searing Light"] = { serpent = { "some", "Lightwall is Serpent Subterfuge; basher conjures it once per room as a fire hit" } },
  ["Seclusion"] = { jester = { "some", "Hermit tarot return gives a 200% heal and full cure once per ripple" }, occultist = { "some", "Occultist has the hermit tarot; the Seclusion code is not class-gated" } },
  ["Senseless Flurry"] = { monk = { "strong", "Balance 30% faster under numbness; basher keeps numb up with the boon" } },
  ["Serpent's Maw"] = { serpent = { "strong", "With the boon the basher swaps garrote for purge, secrete camus, bite" } },
  ["Shadow Tempo"] = { bard = { "strong", "Back-position hits from the bladedance tempo get 100% bonus; basher rates it" } },
  ["Sharp Mind"] = { monk = { "strong", "Crits refill mana and transmute turns mana into health; basher tops up with it" } },
  ["Shin Enhanced"] = { blademaster = { "some", "Resists while in the shin trance, which a Blademaster keeps to build shin" } },
  ["Songstep"] = { bard = { "strong", "Bard bashes in harrying or hawkstep dances; boon adds 50% damage or 25% resist" } },
  ["Sow"] = { depthswalker = { "strong", "Reap and cull are the bash swing; boon adds a strike to each" } },
  ["Spark Extant"] = { dragon = { "strong", "Incantation hits every denizen for less willpower; basher opens with it in crowds" } },
  ["Spirit Rend"] = { monk = { "strong", "Kai enfeeble halves a denizen health every 60 s; basher sends it with the boon" } },
  ["Spiritborn"] = { shaman = { "some", "All attunement benefits at once; our combat set attunes only three spirits" } },
  ["Stormcleaver"] = { runewarden = { "some", "Basher bisects to execute a denizen at or under 20% health" } },
  ["Stormkeeper"] = { airlord = { "strong", "Manifest buffet is the Air Lord default hit; each one also strikes a second enemy" } },
  ["Strength of Lessers"] = { airlord = { "bad", "Works only in lesserform; our lord basher runs in elemental form, so no effect" }, dragon = { "bad", "Only works out of dragonform; a Dragon bashes as a dragon, so it gives nothing" }, earthlord = { "bad", "Works only in lesserform; our lord basher runs in elemental form, so no effect" }, firelord = { "bad", "Works only in lesserform; our lord basher runs in elemental form, so no effect" }, waterlord = { "bad", "Works only in lesserform; our lord basher runs in elemental form, so no effect" } },
  ["Talons of Steel"] = { runewarden = { "some", "Falcon rake is a free pet hit in every ready round; +400% damage on it" } },
  ["Thrice Cursed"] = { shaman = { "strong", "Swiftcurse bash loop builds jinx charges that the basher spends" } },
  ["Thunderclap"] = { runewarden = { "strong", "Bisect replaces the swing at 2+ denizens with a room-wide electric third strike" } },
  ["Thundercry"] = { dragon = { "some", "Silver Dragon only: blast gains 20% fear, only when blast is the round" } },
  ["Timequake"] = { depthswalker = { "strong", "Chrono distortion becomes a room magic hit; basher casts it once per room" } },
  ["Tough Crowd"] = { jester = { "strong", "Badjoke becomes a room psychic hit; basher throws it at 2+ denizens" } },
  ["Toxicologist"] = { serpent = { "strong", "Same venom bite round as Serpent's Maw; venoms relapse for a second hit" } },
  ["Vitalising Tincture"] = { alchemist = { "some", "Nutritional is an Alchemist formulation; boon turns it into a 33% heal" } },
  ["Warmarch"] = { bard = { "strong", "The bash swing becomes blade flick on the paean refrain, psychic damage tripled" } },
  ["White Heaven's Shattered Star"] = { blademaster = { "strong", "Multislash strikes 3 extra times; basher swaps drawslash for multislash" } },
  ["Wild Magic"] = { magi = { "bad", "Staffcast is the Magi bash swing; boon makes its spell random" } },
  ["Winter's Heart"] = { infernal = { "some", "Basher sends deepfreeze as an Infernal rider at 2+ denizens with this boon" }, magi = { "strong", "Deepfreeze becomes a room cold hit; basher casts it as the round in crowds" } },
  ["Wyrmvenom"] = { dragon = { "some", "Green Dragon only: blast gains 20% weakness, only when blast is the round" } },
}
-- END GENERATED

-- The key of M.BOON_CLASS_SYNERGY for a class name from GMCP ("Red Dragon", "earth Elemental Lord", "air Elemental Lady")
-- or the wade log ("Earth" for Earth Lord). A Lady is the same class as a Lord.
function M.synergyClass(c)
  if type(c) ~= "string" or c == "" then return nil end
  c = c:lower():gsub("%s+", ""):gsub("lady$", "lord")
  if c:match("dragon$") then return "dragon" end
  local el = c:match("^(%a-)elemental") or c:match("^(%a+)lord$") or c
  if el == "earth" or el == "air" or el == "fire" or el == "water" then return el .. "lord" end
  return c
end

-- FORGEWEAVER BY THE CLASS'S ARMOUR (2026-12-07): "You may wear any armour regardless of class, but you lose 10% magic resistance".
-- Full plate stops 51% of physical cutting and blunt (kb/mechanics/armour.md); in the wades of our Magi (cloth) the model gives a cut of 8%
-- to 22% of all damage from ripple 21, by the resistance of the cloth (not captured: the figures are UNVERIFIED). A class in cloth or leather gains the most
-- (strong / some); a class in full plate gains nothing (the boon's lost magic resistance is already charged). The other armours: no row.
-- The class's armour is ataxia.armour.classArmourType (gear_system/002), read when the boon is scored.
local FORGEWEAVER_BY_ARMOUR = {
  cloth = { "strong", "full plate stops 51% physical; cloth stops less (model: 8-22% less damage in our Magi wades, cloth not measured)" },
  leather = { "some", "full plate stops 51% physical, more than leather" },
  fullplate = { "bad", "you wear full plate already: only the 10% magic resistance is lost" },
}
function M.forgeweaverSynergy(key)
  local map = ataxia and ataxia.armour and ataxia.armour.classArmourType
  if type(map) ~= "table" or not key then return nil end
  for cls, armour in pairs(map) do
    if M.synergyClass(cls) == key then return FORGEWEAVER_BY_ARMOUR[armour] end
  end
  return nil
end

-- The synergy row of `name` for the class `class` (any spelling M.synergyClass reads), or nil.
function M.classSynergyFor(name, class)
  local key = M.synergyClass(class)
  if not key then return nil end
  if name == "Forgeweaver" then return M.forgeweaverSynergy(key), key end
  local rows = M.BOON_CLASS_SYNERGY[name]
  return rows and rows[key], key
end

local function merged(base, over)
  local out = {}
  for k, v in pairs(base) do
    out[k] = (type(v) == "table" and type(over and over[k]) == "table") and merged(v, over[k])
      or (over and over[k] ~= nil and over[k]) or v
  end
  return out
end

function M.boonClass()
  local c = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  return type(c) == "string" and c:lower() or nil
end

-- The class as the wade log records it (002 M._charInfo, as 020 writes a wade: "Earth Lord" is "Earth"), lowercased: the key of
-- our recorded hits (020 R.offence compares lowercased). The class weights above keep the raw gmcp name (M.boonClass).
function M.offenceClass()
  local c = M._charInfo and M._charInfo()
  return type(c) == "string" and c:lower() or M.boonClass()
end

function M.boonWeights(class)
  class = class or M.boonClass()
  return merged(M.BOON_WEIGHTS, class and M.BOON_CLASS_WEIGHTS[class] or nil), class
end

-- The wording to judge an offer by: an (ECHO) offer is its seed's echo text when we have it.
local function descFor(name, isEcho)
  if isEcho then
    local seed = M.BOON_SEED and M.BOON_SEED[name]
    if seed and type(seed.echo) == "string" and seed.echo ~= "" then return seed.echo end
  end
  local rec = M.boonInfo and M.boonInfo(name)
  if type(rec) == "table" and type(rec.description) == "string" and rec.description ~= "" then
    return rec.description
  end
  local seed = M.BOON_SEED and M.BOON_SEED[name]
  return seed and seed.description or nil
end

local function healthPct()
  -- The health the safeties read (basher/001, a percentage 0-100): the game falsifies the raw health (recklessness, the
  -- numbness debt), and with bands this number picks Restoration's band. nil or 0 mean "unknown" there: the raw reading.
  if ataxiaBasher_safeHpp then
    local ok, p = pcall(ataxiaBasher_safeHpp)
    p = ok and tonumber(p) or nil
    if p and p > 0 then return p end
  end
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local hp, max = tonumber(v and v.hp), tonumber(v and v.maxhp)
  if hp and max and max > 0 then return hp / max * 100 end
  return nil
end

-- What this run already gives us, read once per offer.
function M._advisorContext()
  local ctx = { held = (M._heldBoons and M._heldBoons()) or {}, cats = {} }
  local totals = (M.bonusTotals and M.bonusTotals()) or {}
  ctx.resists = totals.resists or {}
  ctx.immune = totals.immune or (M.runImmunities and M.runImmunities()) or {}
  for name in pairs(ctx.held) do
    local rec = M.boonInfo and M.boonInfo(name)
    local c = type(rec) == "table" and type(rec.category) == "string" and rec.category:lower() or nil
    if c then ctx.cats[c] = (ctx.cats[c] or 0) + 1 end
  end
  ctx.hp = healthPct()
  ctx.ripple = tonumber(M.run and M.run.ripple)
  ctx.class = M.offenceClass()   -- the class that we play now: whose damage a boost to one type is weighed by (M.typeDamageGain)
  -- { [affliction] = boon } that we carry for the rest of this run, less what we are immune to (004). An affix's permanent
  -- affliction is left out: the affix ends with its ripple (v4.7.597), and the boon screen comes before the next WADE STATUS.
  local fromAffix = (M.runAffixPermanentAffs and M.runAffixPermanentAffs()) or {}
  ctx.permanent = {}
  for aff, src in pairs((M.runPermanentAffs and M.runPermanentAffs()) or {}) do
    if fromAffix[aff] ~= src then ctx.permanent[aff] = src end
  end
  return ctx
end

-- WHAT A BOON TAKES BACK IN NUMBERS (v4.7.332): "You lose 2% critical strike chance", "but lose
-- 10% magical resistance", "but lose 1 constitution". Returns a list of { pct | stat, amount, what }.
--
-- Deliberately NOT "reduced by"/"weakness to", and not "lose N% <type> resistance" (v4.7.605):
-- `_resistFrom` reads those as negative resistances and the advisor already charges them, so
-- matching them here would bill the same clause twice. This reads the other LOSE clauses, which no
-- benefit clause uses.
function M._costLosses(desc)
  local out = {}
  if type(desc) ~= "string" then return out end
  local low = desc:lower()
  for n, what in low:gmatch("lose%s+(%d+)%%%s+([%a][%a%s]*)") do
    -- The name runs to the end of its clause: "2% critical strike chance, but you gain..." is
    -- three words, not one, and a comma or full stop ends it. A greedy capture can still run into
    -- the next clause when it is joined by a conjunction, so cut there too.
    for _, joiner in ipairs({ " and ", " but ", " while ", " however" }) do
      local at = what:find(joiner, 1, true)
      if at then what = what:sub(1, at - 1) end
    end
    what = what:gsub("%s+$", "")
    -- A RESISTANCE LOST is a negative resistance (v4.7.605): `_resistFrom` (011) reads it, and the
    -- weakness rule charges it, weighted by how much of our damage that type is. Charging it here
    -- too would bill the clause twice.
    local asResist = what:match("resistance$") and M._resistFrom and M._resistFrom("lose " .. n .. "% " .. what)
    if asResist and next(asResist) then what = "" end
    if what ~= "" then out[#out + 1] = { kind = "pct", amount = tonumber(n), what = what } end
  end
  for n, what in low:gmatch("lose%s+(%d+)%s+points?%s+of%s+(%a+)") do
    out[#out + 1] = { kind = "stat", amount = tonumber(n), what = what }
  end
  for n, what in low:gmatch("lose%s+(%d+)%s+(%a+)") do
    if what ~= "points" and what ~= "point" then
      out[#out + 1] = { kind = "stat", amount = tonumber(n), what = what }
    end
  end
  return out
end

-- Is `cat` the category we hold fewest of (and are we short of it at all)?
local function isShort(ctx, cat)
  if not cat then return false end
  local mine, most = ctx.cats[cat] or 0, 0
  for _, c in ipairs({ "defence", "offence", "utility" }) do most = math.max(most, ctx.cats[c] or 0) end
  return mine < most
end

local function add(r, pts, why)
  pts = math.floor(pts + 0.5)
  if pts == 0 then return nil, "zero points" end
  r.score = r.score + pts
  r.parts[#r.parts + 1] = { pts = pts, why = why }
end

-- The key of a class in `boon_usage`: wade_stats writes it under the class as the wade log names it, and a dragon colour is its own
-- class there ("Red Dragon" is not "Blue Dragon"). Every other class folds as M.synergyClass does (Earth, Earth Lord, Earth Lady).
local function insightKey(class)
  local key = M.synergyClass(class)
  if key == "dragon" then return (tostring(class):lower():gsub("%s+", "")) end
  return key
end

local function classInsight(key, class)
  local R = ataxiaWades
  local ins = R and R.insights and R.insights() or {}
  local rows = type(ins[key]) == "table" and ins[key] or {}
  local wanted = insightKey(class)
  if not wanted then return nil, "unknown class" end
  for name, row in pairs(rows) do
    if insightKey(name) == wanted and type(row) == "table" then return row end
  end
  return nil, "no measurements for this class"
end

local function usageOf(ctx)
  return classInsight("boon_usage", ctx.class) or {}
end

local function currentDamage(name)
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals or {}
  if name == "Mana Powered" then
    local mana = tonumber(v.maxmp)
    if not mana or mana <= 0 then return nil, { "max mana not known yet" } end
    local whole = math.floor(mana / 1000)
    local formatted = string.format("%.0f", mana):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return whole * 4, { string.format("now: +%d%% damage (%s max mana: %d x 4%%; +%.0f%% if part thousands count, UNVERIFIED)",
      whole * 4, formatted, whole, mana / 1000 * 4) }
  elseif name == "Berserker's Edge" then
    local rage = tonumber(v.rage) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.rage)
    if not rage then return nil, { "rage not known yet", "mean rage: not recorded" } end
    local pct = math.max(0, math.min(100, rage))
    return pct, { string.format("now: +%.0f%% damage (%.0f rage; cap 100)", pct, rage), "mean rage: not recorded" }
  elseif name == "Trainwreck" then
    local s = ataxiaTemp and ataxiaTemp.charStats or {}
    local str, int, dex = tonumber(s.strength), tonumber(s.intelligence), tonumber(s.dexterity)
    if not (str and int and dex) then return nil, { "stats not known yet (str, int, dex)" } end
    local pct = (str + int + dex) * 2
    return pct, { string.format("now: +%d%% damage (str %d, int %d, dex %d)", pct, str, int, dex) }
  end
  return nil, nil, "not a current-value boon"
end

local function denialFacts(name, desc, ctx)
  if name == "Oracle" then
    local chance = tonumber((desc or ""):match("(%d+)%% chance to fully miss"))
    if not chance then return nil, "miss chance not known yet" end
    return chance / 100, chance .. "% of incoming attacks fully miss (stated chance)"
  end
  local d = usageOf(ctx).denial
  if type(d) ~= "table" then return nil, "estimate: no paired attack and incoming-hit records for this class" end
  local n = tonumber(d.held_n) or 0
  local procs, hits, atk, how
  if n > 0 then
    procs, hits, atk, how = (tonumber(d.held_procs) or 0) / n, (tonumber(d.held_hits) or 0) / n,
      (tonumber(d.held_atk) or 0) / n, "measured"
  else
    atk, hits = tonumber(d.atk), tonumber(d.hits)
    local interval = tonumber(d.interval)
    local chance = tonumber((desc or ""):match("(%d+)%% chance"))
    local cooldown = tonumber((desc or ""):match("every (%d+) seconds"))
    if not (atk and hits and interval and interval > 0 and chance and cooldown) then
      return nil, "estimate: attack interval or incoming hits not known yet"
    end
    -- A proc blocks ceil(cooldown/interval)-1 later swings. Renewal estimate, not observed denial.
    local p = chance / 100
    procs, how = atk * p / (1 + p * math.max(0, math.ceil(cooldown / interval) - 1)), "estimate"
    n = tonumber(d.n) or 0
  end
  if hits <= 0 then return nil, how .. ": no incoming hits recorded" end
  local share = math.min(1, procs / hits)
  return share, string.format("%s: %.1f procs a ripple = %d%% of the hits we take (%.0f attacks, %.0f hits a ripple; %d ripples)",
    how, procs, math.floor(share * 100 + 0.5), atk, hits, n)
end

local function escapeFacts(ctx)
  local e = usageOf(ctx).escape
  local yes, no = type(e) == "table" and e.with, type(e) == "table" and e.without
  if not (type(yes) == "table" and type(no) == "table" and (tonumber(yes.n) or 0) > 0
      and (tonumber(yes.exits) or 0) > 0 and (tonumber(no.exits) or 0) > 0) then
    return nil, "walled exits: no measured comparison for this class yet"
  end
  local rate = (tonumber(yes.walls) or 0) / yes.n
  local after, before = (tonumber(yes.followers) or 0) / yes.exits, (tonumber(no.followers) or 0) / no.exits
  return rate * math.max(0, before - after), string.format(
    "walled exits: %.1f a ripple; followers after an exit %.2f with it, %.2f without (%d and %d exits)",
    rate, after, before, yes.exits, no.exits)
end

local function statWeight(stat, ctx, W)
  local key = M.synergyClass(ctx.class)
  for _, s in ipairs(M.CLASS_MAIN_STATS[key] or {}) do
    if s == stat then return W.mainStatPerPoint, "a main stat for " .. key .. " (avoid hits, speed of some actions; HELP 4.20)" end
  end
  local kind = stat == "strength" and "Physical" or stat == "intelligence" and "Magical"
  if kind then
    local dealt, mix = M.dealtShares(ctx.class, ctx.ripple, ctx.held)
    if dealt then
      local share = math.max(0, math.min(1, tonumber(dealt[kind]) or 0))
      return W.statPerPoint + (W.mainStatPerPoint - W.statPerPoint) * share,
        string.format("%d%% %s damage for %s%s", math.floor(share * 100 + 0.5), kind:lower(), key or "unknown class",
          share == 0 and ("; base " .. W.statPerPoint .. " points per stat point") or "")
    end
    return W.statPerPoint, (mix and mix.reason) or "no damage share yet; base stat weight"
  end
  return W.statPerPoint, "no sourced main-stat row for " .. (key or "unknown class")
end

local function trainwreckGoal(ctx)
  if ctx.held.Trainwreck then return true, true end
  for _, goal in ipairs(M.comboGoals and M.comboGoals(ctx.held) or {}) do
    if goal.reward == "Trainwreck" and not goal.lockedBy then return true, false end
  end
  return false, false, "Trainwreck neither held nor an active goal"
end

local function comboChance(reward, offered, prog, ctx)
  local data = usageOf(ctx).combo
  if type(data) ~= "table" or (tonumber(data.screens) or 0) <= 0 then return nil, reward .. ": offer rate not known yet" end
  local remaining = type(data.remaining) == "table" and tonumber(data.remaining[tostring(ctx.ripple or 1)])
  if not remaining then return nil, reward .. ": ripples left not known yet" end
  local chance, lines, missing = 1, {}, {}
  for _, name in ipairs(prog.missing or {}) do if name ~= offered then missing[#missing + 1] = name end end
  if M.comboIsUnlock and M.comboIsUnlock(reward) then missing = { reward } end
  if #missing == 0 then return 1, reward .. ": this pick completes it" end
  for _, name in ipairs(missing) do
    for _, conflict in ipairs(M._conflictsFor and M._conflictsFor(name, ctx.held) or {}) do
      if ctx.held[conflict] then return 0, reward .. ": " .. name .. " locked out by " .. conflict end
    end
    local n = type(data.offers) == "table" and tonumber(data.offers[name]) or 0
    n = n or 0
    local rate = math.min(1, n / data.screens)
    chance = chance * (1 - (1 - rate)^remaining)
    lines[#lines + 1] = n == 0 and (name .. ", never offered in our wades")
      or string.format("%s, offered on %.1f%% of screens (%d of %d)", name, rate * 100, n, data.screens)
  end
  if #lines > 1 then
    return chance, string.format("%s: needs %d parts; about %d%% to see them in the %.0f ripples left", reward,
      #lines, math.floor(chance * 100 + 0.5), remaining), lines
  end
  return chance, string.format("%s: needs %s: about %d%% to see it in the %.0f ripples left", reward,
    table.concat(lines, "; "), math.floor(chance * 100 + 0.5), remaining)
end

-- One offered boon, scored against what we hold. Returns
-- { name, echo, rec, category, score, parts = {{pts, why}}, effects = {...}, flags = {...} }.
-- `screenDesc`: the offer screen's own text for this row (M.rankOffer passes it). It is what the game says the boon does
-- NOW, an echo's raised number included, so it outranks the catalogue and the seed (2026-12-07). Only the top-tier number
-- reads it (review 2026-12-07): the screen shows a TOTAL, and the other scorers would count the copy we hold a second time;
-- the death cape (021) also ranks names only, and must score as the summary does.
function M.scoreBoon(offerName, ctx, W, screenDesc)
  W = W or M.boonWeights()
  ctx = ctx or M._advisorContext()
  local isEcho = type(offerName) == "string" and offerName:find("^%(ECHO%)") ~= nil
  local name = M._baseBoonName and M._baseBoonName(offerName) or offerName
  local rec = (M.boonInfo and M.boonInfo(name)) or {}
  local cat = type(rec.category) == "string" and rec.category:lower() or nil
  local r = { name = name, echo = isEcho, rec = rec, category = cat, score = 0, parts = {},
              effects = {}, flags = {}, rates = {}, primary = {} }
  local desc = descFor(name, isEcho)
  local topDesc = (type(screenDesc) == "string" and screenDesc ~= "") and screenDesc or desc
  r.desc = desc                -- for the rows of our hits (M.offenceRows), which change no score
  -- WHAT TAKING IT LOCKS OUT (user: "if I choose this I wont be able to choose X, Y, Z"). Read
  -- here, ahead of the early returns, so every option the summary prints carries its list.
  r.conflicts = (M._conflictsFor and M._conflictsFor(name, ctx.held)) or {}

  if name == "Restoration" then
    r.restore = true
    add(r, W.restoration, "restores resources")
    if ctx.hp and ctx.hp < W.restorationLowAt then
      add(r, W.restorationLowHealth, "you are at " .. math.floor(ctx.hp) .. "% health")
    end
    r.effects[#r.effects + 1] = "restores your resources"
    return r
  end

  if cat then add(r, W.category[cat] or W.categoryUnknown, rec.category)
  else add(r, W.categoryUnknown, "category unknown") end
  if cat and isShort(ctx, cat) then add(r, W.categoryShort, "you hold fewer " .. rec.category .. " boons") end
  local rar = type(rec.rarity) == "string" and rec.rarity:lower() or nil
  if rar and W.rarity[rar] then add(r, W.rarity[rar], rar) end
  if rec.comboBoon == true then
    add(r, W.combo, "combo: +" .. W.combo .. " points")
    r.effects[#r.effects + 1] = "combo: +" .. W.combo .. " points"
  end
  if isEcho and ctx.held[name] then add(r, W.echoHeld, "strengthens a boon you hold") end

  -- COMBO CREDIT DOES NOT NEED A DESCRIPTION (v4.7.329). A recipe names its components, and most of
  -- those we have never contemplated -- so scoring them only when we hold their text meant the
  -- seeded recipes paid nothing for exactly the boons they name.
  -- COMBO RECIPES (v4.7.328). A component is worth more than itself: several of them buy another
  -- boon outright. Only recipes the game has shown us (see 015_Boon_Combos).
  --
  -- ONLY THE BEST CHAIN COUNTS (review). Scoring every recipe a boon feeds made combo credit
  -- unbounded -- two near-complete chains paid 35 + 35, enough to outweigh the -100 for a boon we
  -- cannot even hold beside one we have. You can only claim the boon once, so it earns one
  -- chain's worth; the rest are named in the summary without adding to the score.
  local bestCombo, bestPts, bestPrimary = nil, 0, {}
  for _, reward in ipairs((not ctx.comboValuing and M.comboFeeds and M.comboFeeds(name)) or {}) do
    local prog = M.comboProgress and M.comboProgress(reward, ctx.held)
    if prog and not prog.complete and not ctx.held[name] then
      -- A one-part recipe gives nothing: it only lets later screens offer the reward (v4.7.564).
      local opens = M.comboIsUnlock and M.comboIsUnlock(reward)
      local completes = not opens and (prog.have + 1 >= prog.need)
      local pts = completes and W.comboCompletes or W.comboStep
      local primary = {}
      local text = opens and ("opens " .. reward .. " (offered later)")
        or completes and ("completes " .. reward)
        or ((prog.have + 1) .. "/" .. prog.need .. " toward " .. reward)
      if not completes then
        local chance, line, details = comboChance(reward, name, prog, ctx)
        primary[#primary + 1] = line
        for _, detail in ipairs(details or {}) do primary[#primary + 1] = detail end
        if chance then
          local finalCtx = {}
          for k, v in pairs(ctx) do finalCtx[k] = v end
          finalCtx.comboValuing = true -- value the reward itself, without another chain's credit
          local worth = math.max(0, M.scoreBoon(reward, finalCtx, W).score)
          local extra = math.min(W.comboStep * 5, chance * worth)
          pts = W.comboStep + extra
          local final = M.boonInfo and M.boonInfo(reward) or {}
          text = string.format("toward %s (%s): %d%% x %d = +%d; base +%d%s", reward, final.rarity or "unknown rarity",
            math.floor(chance * 100 + 0.5), worth, math.floor(extra + 0.5), W.comboStep,
            chance * worth > W.comboStep * 5 and " (capped)" or "")
        end
      end
      r.effects[#r.effects + 1] = text
      if pts > bestPts then
        bestPts, bestCombo = pts, (completes and ("COMPLETES the " .. reward .. " combo") or text)
        bestPrimary = primary
      end
    end
  end
  if bestCombo then add(r, bestPts, bestCombo); r.primary = bestPrimary end

  -- The best boons (v4.7.363) -- by name, before the description check.
  local top = M.BOON_TOP_TIER[name]
  if top then
    if top.voidedBy and ctx.held[top.voidedBy] then
      r.flags[#r.flags + 1] = "pointless beside " .. top.voidedBy .. " (you have it)"
      if rar and W.rarity[rar] and W.rarity[rar] ~= 0 then add(r, -W.rarity[rar], "rarity counts for nothing here") end
    else
      local why, v = top.why, top.value and type(topDesc) == "string" and tonumber(topDesc:match(top.value))
      if v and top.fmt then why = string.format(top.fmt, v) end
      add(r, W.topTier, "top tier: " .. why)
      if isEcho and v and top.base and v > top.base then -- a first copy is never "echoed" (review 2026-12-07)
        add(r, math.floor(W.topTier * (v - top.base) / top.base + 0.5),
          "echoed: " .. v .. "% (the first copy " .. top.base .. "%)")
      end
      r.effects[#r.effects + 1] = why
    end
  end

  -- Food from corpses (W.ownFood) -- by name. While we hold the boon, the feed eats a corpse first (misc_scripts/022).
  if name == "Obligate Carnivore" and not ctx.held[name] then
    add(r, W.ownFood, "food from corpses: no outside food in deep wades")
    r.effects[#r.effects + 1] = "food from corpses"
    if M.foodBannerFacts and M.foodBannerFacts() then add(r, W.ownFoodShort, "we are short of food now") end
  end

  -- An escape wall (W.escapeWall) -- by name. The game calls it Utility; for us it is a defence.
  if name == "Maklak's Promise" and not ctx.held[name] then
    -- The swarm's own checks, as S._maklakWallable uses them (009): the wall needs the bracers AND the icewall and
    -- leap settings on, and it adds nothing while Roll Hide or Terror of the Skies already sheds the followers.
    -- Before 009 loads, only the plain bracers check.
    local S = M.swarm
    local frost, wallOn, shed
    if S and S._bracers then frost = S._bracers("frost")
    elseif ataxia_bracers then frost = ataxia_bracers("frost") end
    if S and S._icewallOn then wallOn = S._icewallOn() else wallOn = frost ~= nil end
    shed = S and S._shedsPursuers and S._shedsPursuers() or false
    -- It does nothing for us: its rarity counts for nothing either (v4.7.638, as a redundant immunity).
    local nothing = function()
      if rar and W.rarity[rar] and W.rarity[rar] ~= 0 then add(r, -W.rarity[rar], "rarity counts for nothing here") end
    end
    if frost == nil then
      r.effects[#r.effects + 1] = "no Bracers of Frost: no icewall, so it does nothing for us"
      nothing()
    elseif not wallOn then
      r.effects[#r.effects + 1] = "icewall or leap is off (mnem swarm): no wall, so it does nothing for us"
      nothing()
    elseif shed then
      r.effects[#r.effects + 1] = "Roll Hide or Terror of the Skies already sheds the followers"
      nothing()
    else
      local value, line = escapeFacts(ctx)
      r.escapeUsable = true -- preserve the band even when evidence gives zero points
      r.primary = { line }
      add(r, (value or 0) * W.escapeWall, "a defence for us: our icewall, exits x fewer followers = "
        .. string.format("%.2f", value or 0) .. " a ripple (observed association)")
      r.effects[#r.effects + 1] = "icewall escape: non-boss denizens cannot follow"
    end
  end

  -- A partner we already hold (v4.7.368) -- by name, before the description check.
  local syn = M.BOON_SYNERGY[name]
  if syn and ctx.held[syn.with] and not ctx.held[name] then
    add(r, W.synergyHeld, "pairs with " .. syn.with .. " (you have it): " .. syn.why)
    r.effects[#r.effects + 1] = "pairs with " .. syn.with
  end

  -- A boon that fits the class that we play (2026-12-07) -- by name, before the description check.
  local cs, ckey = M.classSynergyFor(name, ctx.class or M.boonClass())
  if cs and W.classSynergy and W.classSynergy[cs[1]] then
    add(r, W.classSynergy[cs[1]], (cs[1] == "bad" and "worse for " or "fits ") .. ckey .. ": " .. cs[2])
    r.effects[#r.effects + 1] = (cs[1] == "bad" and "worse for " or "fits ") .. ckey
  end

  -- Free damage from a stat we already have (v4.7.362) -- before the description check, because the
  -- named ones score whether or not we have contemplated them.
  local statDmg = M.BOON_STAT_DAMAGE[name]
    or (desc and desc:lower():match("for each point of ([%a, ]-%a)%s+you have"))
    or (desc and desc:lower():match("for each point of (%a+)"))
  local nowPct, nowRows = currentDamage(name)
  if nowRows then
    r.primary = nowRows
    if nowPct then add(r, nowPct * W.damagePerPct, "+" .. nowPct .. "% damage now") end
  end
  if statDmg and not nowRows then
    add(r, W.statScalingDamage, "damage scales with your " .. statDmg)
    r.effects[#r.effects + 1] = "damage scales with " .. statDmg
  end


  if not desc then
    r.flags[#r.flags + 1] = "not in the catalogue"
    return r
  end

  if name == "Deliquesce" then
    r.primary, r.lowValue = { "20 s phased each ripple" }, "phase cost"
    add(r, -W.phaseCost, "cost: 20 s phased each ripple")
  end
  if name == "Fae-Lapse" or name == "Oracle" then
    local share, line = denialFacts(name, desc, ctx)
    r.primary, r.denial = { line }, true
    if name == "Fae-Lapse" then r.primary[#r.primary + 1] = "denial model: one proc replaces one incoming hit (UNVERIFIED)" end
    -- Both denial boons use their denied-hit share as their inner value. Rarity alone
    -- must not put a tiny on-hit denial above +1 constitution (maintainer, TASK B).
    if rar and W.rarity[rar] then add(r, -W.rarity[rar], "denial valued by hit share: rarity credit removed") end
    if share then add(r, share * 100 * W.denialPerPct, string.format("%.1f%% hits denied", share * 100)) end
  end

  -- A DAMAGE CUT THAT TRANSFIXES US (2026-12-11, Echo of Nemuritoaure: "You take 25% less physical damage, but falling
  -- below 35% health causes you to become transfixed and lose the benefit for 7 seconds."). A liability for us: the cut
  -- is scored below as a resistance of its type by our share of that type in the damage that we take (physical is
  -- about 10% of a manifested nightmare's damage), and the transfix is a cost (W.transfixCost) that puts it in the
  -- Costly band. Its first line names the transfix. While we hold it the escape line is raised (009 S.escapeLine).
  local resistDesc = desc
  local lessN, lessT = desc:match("[Tt]ake (%d+)%% less (%a+) damage")
  if lessN and not (M._resistFrom and M._resistFrom(desc)) then resistDesc = lessN .. "% " .. lessT .. " resistance" end
  if desc:lower():find("become transfixed", 1, true) and not ctx.held[name] then
    local line = string.format("cost: transfixed %s s each time we fall below %s%% health, where our escape acts",
      desc:match("for (%d+) seconds") or "7", desc:match("below (%d+)%% health") or "35")
    r.primary, r.lowValue = { line }, "transfix"
    add(r, -W.transfixCost, line)
  end

  -- Resistances, relative to what we already resist.
  local allText = desc:gsub("[Ll]ose%s+%d+%%%s+resistance to all", "")
  -- Legacy of Giacinto says it another way: "your body to iron that resists an additional 5% damage" (010).
  local all = allText:match("(%d+)%%%s+resistance to all") or allText:match("resists an additional (%d+)%% damage")
  if all then
    -- It covers our top types too, so it takes the same x3 (review 2026-12-07: else 10% physical alone outscored 10% to all).
    local base = tonumber(all) * W.resistAllPerPct
    add(r, base * W.resistTop, "+" .. all .. "% resistance to all damage, our top types too")
    r.topExtra = (r.topExtra or 0) + base * (W.resistTop - 1)
    r.effects[#r.effects + 1] = "+" .. all .. "% all resistance"
  else
    local share = ataxiaWades and ataxiaWades.dmgShare
    -- The pooled reader is for an insights file that has no boon_usage at all; a current file with no row for this class has no data for it.
    local insights = ataxiaWades and ataxiaWades.insights and ataxiaWades.insights() or {}
    local oldFile = type(insights.boon_usage) ~= "table"
    local mastery = M._dmgBoostFrom and M._dmgBoostFrom(desc) ~= nil
    local ownDamage = usageOf(ctx).damage
    local ownRow, ownFallback
    for _, row in ipairs(type(ownDamage) == "table" and ownDamage or {}) do
      if (tonumber(row.from) or 1) <= (tonumber(ctx.ripple) or 1) then
        ownFallback = row
        if mastery or ((tonumber(row.n) or 0) >= W.resistRipples and (tonumber(row.w) or 0) >= W.resistWades) then ownRow = row end
      end
    end
    ownRow = ownRow or ownFallback -- a small sample is shown; the score gate below still applies
    for t, v in pairs((M._resistFrom and M._resistFrom(resistDesc)) or {}) do
      -- Our share of this type's damage (above): shown from 10 recorded ripples on, scored from resistRipples on.
      local times, of, top = 1, "", 0
      local text, s, n, w, from
      if ownRow and type(ownRow.share) == "table" then
        s, n, w, from = tonumber(ownRow.share[t]) or 0, ownRow.n, ownRow.w, ownRow.from
        text = "our class's recorded damage"
      elseif oldFile and type(ownDamage) ~= "table" and share then
        text, s, n, w, from = share(t, ctx.ripple, W.resistRipples, W.resistWades)
      end
      if text then
        -- Short (the maintainer, 2026-12-04): the name, the one number, its base. The long text stays in the file and the report.
        r.rates[#r.rates + 1] = string.format("%s: %d%% of damage taken (%d ripples%s)", t:lower(), math.floor(s * 100 + 0.5), n,
          (tonumber(from) or 1) > 1 and (" from ripple " .. from) or "")
        -- A mastery's measured zero is zero for that half. Other resist rules keep their sample gates and bounds.
        if (mastery and v > 0) or (n >= W.resistRipples and w >= W.resistWades) then
          times = math.max(mastery and v > 0 and 0 or W.resistLeast, math.min(W.resistMost, s / W.resistShare))
          of = string.format(", %d%% of our damage", math.floor(s * 100 + 0.5))
          local rank
          if ownRow then
            rank = 1
            for _, value in pairs(ownRow.share) do if value > s then rank = rank + 1 end end
          else
            rank = ataxiaWades.dmgRank and ataxiaWades.dmgRank(t, ctx.ripple, W.resistRipples, W.resistWades)
          end
          if rank and rank <= W.resistTopN and s >= W.resistTopLeast then
            top = times * (W.resistTop - 1)
            times = times * W.resistTop
            of = of .. string.format(", our no. %d type", rank)
          end
        end
      end
      if v > 0 then
        local have = ctx.resists[t] or 0
        local per = have >= W.resistSaturatedAt and W.resistPerPct * W.resistSaturated or W.resistPerPct
        add(r, v * per * times, "+" .. v .. "% " .. t .. " resistance" .. (have >= W.resistSaturatedAt
          and (" (you have " .. have .. "%)") or "") .. of)
        r.topExtra = (r.topExtra or 0) + v * per * top
        r.effects[#r.effects + 1] = "+" .. v .. "% " .. t .. " resist"
      else
        add(r, v * W.weaknessPerPct * times, v .. "% " .. t .. " weakness" .. of)
        r.effects[#r.effects + 1] = v .. "% " .. t .. " resist"
      end
    end
  end

  -- Immunities: only the new ones count.
  local grants = (M._immunitiesFrom and M._immunitiesFrom(desc)) or {}
  if #grants > 0 then
    local fresh, dup = {}, {}
    for _, a in ipairs(grants) do
      if ctx.immune[a] then dup[#dup + 1] = a else fresh[#fresh + 1] = a end
    end
    if #fresh > 0 then
      -- HOW OFTEN DOES IT COME (user, 2026-12-03: "how many times did we actually get delivered confusion or
      -- haemophilia. Maybe it was 2 percent out of all of our wades and we need to pick a better boon?").
      local pts, rate, counted = 0, ataxiaWades and ataxiaWades.affRate, {}
      for _, a in ipairs(fresh) do
        local perm = ctx.permanent and ctx.permanent[a]
        if perm then
          add(r, W.immunityEndsPermanent, "ends the permanent " .. a .. " of " .. perm)
        else
          counted[#counted + 1] = a
          local text, share, n, w, seen = nil, nil, 0, 0, nil
          if rate then text, share, n, w, seen = rate(a) end
          if text then
            r.rates[#r.rates + 1] = seen and string.format("%s: %d%% of ripples (%d)", a, math.floor(seen * 100 + 0.5), n)
              or (a .. ": " .. text)
          end
          local times = 1
          if text and n >= W.immunityRipples and (tonumber(w) or 0) >= W.immunityWades then
            times = math.max(W.immunityLeast, math.min(W.immunityMost, share / W.immunityShare))
          end
          pts = pts + W.immunityNew * times
        end
      end
      if #counted > 0 then add(r, pts, "immune to " .. table.concat(counted, ", ")) end
      r.effects[#r.effects + 1] = "immune: " .. table.concat(fresh, ", ")
    end
    if #dup > 0 then
      r.flags[#r.flags + 1] = "already immune to " .. table.concat(dup, ", ")
      if #fresh == 0 then
        add(r, W.immunityAllRedundant, "nothing new")
        if rar and W.rarity[rar] and W.rarity[rar] ~= 0 then add(r, -W.rarity[rar], "rarity counts for nothing here") end
      end
    end
  end

  local st = (M._statFrom and M._statFrom(desc)) or {}
  for s, n in pairs(st) do
    if s == "Constitution" then add(r, n * W.constitutionPerPoint, "+" .. n .. " constitution")
    else
      local per, why = statWeight(s:lower(), ctx, W)
      add(r, n * per, "+" .. n .. " " .. s:lower() .. ": " .. why)
      table.insert(r.primary, 1, "+" .. n .. " " .. s:lower() .. ": " .. why)
    end
    local goal, held = trainwreckGoal(ctx)
    if goal and s ~= "Constitution" then
      local line = string.format("+%d %s = +%d%% damage with Trainwreck", n, s:lower(), n * 2)
      r.primary[#r.primary + 1] = line .. (held and "" or " (goal, not scored)")
      if held then add(r, n * 2 * W.damagePerPct, line) end
    end
    r.effects[#r.effects + 1] = "+" .. n .. " " .. s:lower()
  end

  local g = M._dmgGenericFrom and M._dmgGenericFrom(desc)
  if g and not nowRows then
    if g.cond then
      add(r, g.pct * W.damageConditionalPerPct, "+" .. g.pct .. "% damage " .. g.cond)
      r.effects[#r.effects + 1] = "+" .. g.pct .. "% damage " .. g.cond
    else
      add(r, g.pct * W.damagePerPct, "+" .. g.pct .. "% damage")
      r.effects[#r.effects + 1] = "+" .. g.pct .. "% damage"
    end
  end
  local oe = M.offenceEffect(desc)
  if oe and oe.critDmg then
    local R = ataxiaWades
    local row = R and R.offence and R.offence(ctx.class, ctx.ripple, 1)
    local share = type(row) == "table" and tonumber(row.crit_share)
    if share then
      add(r, oe.critDmg * share * W.damagePerPct, string.format("+%d%% critical damage, %d%% of our damage is critical", oe.critDmg,
        math.floor(share * 100 + 0.5)))
    end
  end
  -- A boost to one damage type (the masteries): by our share of that type in the damage that we deal, for the class that we
  -- play now (M.typeDamageGain, the one rule). A known switch uses matching ripples or says why it has no estimate.
  -- Without a switch, fewer recorded ripples keep the flat weight, as before.
  local dealt, mix = M.dealtShares(ctx.class, ctx.ripple, ctx.held, name)
  for t, n in pairs((M._dmgBoostFrom and M._dmgBoostFrom(desc)) or {}) do
    if dealt then
      local share = tonumber(dealt[t]) or 0
      add(r, 100 * M.typeDamageGain(n, share) * W.damagePerPct,
        string.format("+%d%% %s damage, %d%% of the damage that we deal", n, t, math.floor(share * 100 + 0.5))
          .. (mix and mix.profile and string.format(" with %s (%d ripples)", mix.profile.attack:upper(), mix.used.n) or ""))
    elseif mix and mix.profile then
      r.flags[#r.flags + 1] = mix.reason -- no measured mix for this attack, so no invented type-damage score
    else
      add(r, n * W.damageTypePerPct, "+" .. n .. "% " .. t .. " damage")
    end
    r.effects[#r.effects + 1] = "+" .. n .. "% " .. t .. " damage"
  end
  -- The bonuses parser reads only "Your attacks have a N% chance to afflict the target with X";
  -- the same proc also comes as "There is a 5% chance you give the denizen you are attacking
  -- amnesia" (Fae-Lapse, live 2026-09-19).
  local p = (M._procFrom and M._procFrom(desc)) or (function()
    local n, aff = desc:match("(%d+)%%%s+chance you give the denizen you are attacking%s+(%a+)")
    return n and { chance = tonumber(n), aff = aff:lower() } or nil
  end)()
  if p and name == "Haskor's Bravado" then
    local command = RECKLESSNESS_CONSUMERS[insightKey(ctx.class)]
    if command then
      r.primary = { "uses recklessness: " .. command .. " (our battlerage)" }
      add(r, p.chance * W.procPerPct + W.classSynergy.strong, r.primary[1])
    else
      r.primary, r.lowValue = { "no attack of ours uses recklessness" }, "unused recklessness"
      add(r, -W.recklessnessUnused, r.primary[1])
    end
  elseif p and name ~= "Fae-Lapse" then
    add(r, p.chance * W.procPerPct, p.chance .. "% " .. p.aff .. " on hit")
    r.effects[#r.effects + 1] = p.chance .. "% " .. p.aff .. " on hit"
  end

  -- No healing from moss or potash (v4.7.368): the user's "not worth it". Not when we hold it (vNEXT, the boon bands plan): an
  -- echo of a held boon must not charge again, the healing is already gone (as the shield cost below).
  if desc:lower():find("gain no health", 1, true) and not ctx.held[name] then
    add(r, -W.herbHealingLost, "costs healing from moss and potash")
    r.effects[#r.effects + 1] = "no healing from moss/potash"
  end

  -- No shields, prismatic barriers or blood barriers (Reckless Rage): charged by how often we use a shield (W.shieldsLostBase).
  -- Not when we hold it: an echo of a held boon must not charge again, the shields are already gone (as the FOCUS boon below).
  if desc:lower():find("no longer benefit from shields", 1, true) and not ctx.held[name] then
    local srate, sn, sw, su = nil, 0, 0, 0
    if ataxiaWades and ataxiaWades.shieldRate then srate, sn, sw, su = ataxiaWades.shieldRate(ctx.class) end
    if srate and sn >= W.shieldsLostLeast and sw >= W.shieldsLostWades then
      local charge = math.min(W.shieldsLostMost, W.shieldsLostBase + srate * W.shieldsLostPerShare)
      add(r, -charge, string.format("no shields: we used one in %d%% of ripples (%d of %d, %d wades)",
        math.floor(srate * 100 + 0.5), su, sn, sw))
    else
      add(r, -W.shieldsLostGuess, "no shields: our measured 15% of ripples (Magi and Runewarden, 2026-12-08)")
    end
    r.effects[#r.effects + 1] = "no shields/barriers"
  end

  -- WHAT IT TAKES BACK IN NUMBERS: charged like a gain, not like an affliction (v4.7.332).
  for _, loss in ipairs((M._costLosses and M._costLosses(desc)) or {}) do
    local pts, text
    if loss.kind == "pct" then
      pts, text = loss.amount * W.lossPerPct, "-" .. loss.amount .. "% " .. loss.what
    else
      local per = (loss.what == "constitution") and W.constitutionPerPoint or W.statPerPoint
      pts, text = loss.amount * per, "-" .. loss.amount .. " " .. loss.what
    end
    add(r, -pts, "costs " .. text:gsub("^%-", ""))
    r.effects[#r.effects + 1] = text
  end

  -- A FOCUS BOON, scored from our rates (W.focusCure). Both numbers need the immunity rule's data (ripples and wades); else nothing here.
  local focusStupid
  if name == "Sohtanate's Suffering" then
    local frate, fn, fw = nil, 0, 0
    if ataxiaWades and ataxiaWades.focusRate then frate, fn, fw = ataxiaWades.focusRate(ctx.class) end
    -- Not when we hold it: an echo of a held boon must not earn the gain again (as Maklak's Promise, Obligate Carnivore).
    if frate and fn >= W.immunityRipples and fw >= W.immunityWades and not ctx.held[name] then
      local hf, hx = 0, 0
      if ataxiaWades.focusHeld then hf, hx = ataxiaWades.focusHeld(ctx.class, name) end
      local share, how = W.focusShareGuess, "estimate"
      if hf >= W.focusHeldLeast then share, how = math.min(1, hx / hf), "measured" end
      add(r, frate * share * W.focusCure, string.format("we FOCUS %.1f times a ripple, an extra cure in %d%% (%s)",
        frate, math.floor(share * 100 + 0.5), how))
      r.effects[#r.effects + 1] = string.format("+1 mental cure in %d%% of FOCUS (%s)", math.floor(share * 100 + 0.5), how)
    end
    -- topExtra (the x3 for our top types) cannot apply here: the boon has no resistance. So the skipped costsOpen branch loses nothing.
    focusStupid = true
  end

  -- THE COSTS, CLASSIFIED BY WHETHER WE CAN SHRUG THEM OFF. `_boonDrawbacks` returns the
  -- affliction names a boon inflicts on us, so each one can be checked against what this run has
  -- made us immune to. The charge itself is applied at the end, once the boon's own worth is known.
  local costsOpen = {}
  for _, c in ipairs((M._boonDrawbacks and M._boonDrawbacks(desc)) or {}) do
    if ctx.immune[c] then
      add(r, W.drawbackImmune, "cost: " .. c .. ", which you are immune to")
      r.effects[#r.effects + 1] = "cost: " .. c .. " (immune)"
    else
      -- Sohtanate's Suffering: stupidity is worsened only while we have it: charged by how often it comes (W.focusStupidity).
      local text, share, n, w, seen
      if focusStupid and c == "stupidity" and ataxiaWades and ataxiaWades.affRate then
        text, share, n, w, seen = ataxiaWades.affRate(c)
      end
      if text and n >= W.immunityRipples and (tonumber(w) or 0) >= W.immunityWades then
        local times = math.max(W.immunityLeast, math.min(W.immunityMost, share / W.immunityShare))
        local pct = math.floor((seen or share) * 100 + 0.5)
        add(r, -W.focusStupidity * times, "stupidity is muddled further: it comes in " .. pct .. "% of ripples")
        r.rates[#r.rates + 1] = string.format("%s: %d%% of ripples (%d)", c, pct, n)
        r.flags[#r.flags + 1] = "cost: " .. c .. " -- NOT immune (charged by how often it comes)"
      else
        costsOpen[#costsOpen + 1] = c
        r.flags[#r.flags + 1] = "cost: " .. c .. " -- NOT immune"
      end
    end
  end

  for _, n in ipairs(r.conflicts) do
    if ctx.held[n] then
      add(r, W.conflictsHeld, "conflicts with " .. n)
      r.flags[#r.flags + 1] = "CONFLICTS with " .. n .. " (you have it)"
      r.blocked = "conflicts with " .. n
    end
  end

  local spirit = M._spiritGate and M._spiritGate(desc)
  if spirit and M._attuned and M._attuned(spirit) == false then
    add(r, W.inert, "inert without " .. spirit)
    r.flags[#r.flags + 1] = "inert: needs " .. spirit
    r.blocked = r.blocked or ("it needs " .. spirit)
  end

  -- THE UN-IMMUNE COST, CHARGED LAST (v4.7.331). Half of what the boon earned, plus a flat charge
  -- per affliction: a permanent affliction devalues the benefit it is attached to rather than
  -- subtracting a fixed amount from it, so a big enough number could otherwise buy any price.
  -- Only ever a deduction -- a boon already scoring at or below zero is not "improved" by a cost.
  if #costsOpen > 0 then
    -- The x3 for our top types does not buy a cost (review 2026-12-07): without it a Corrupted boon with no immunity scored above
    -- zero again, against the rule of v4.7.600 (a Corrupted boon is worth it only with the immunity).
    if (r.topExtra or 0) > 0 then
      add(r, -math.floor(r.topExtra + 0.5), "no x3 for our top types: a cost you are not immune to")
    end
    -- The rarity does not buy a cost either (v4.7.638 review): with legendary at 40 the half that the cut keeps left Trainwreck
    -- (legendary, permanent stuttering) at +12, above Restoration; the maintainer's rule of v4.7.331 says such a boon scores
    -- "significantly lower". Taken back BEFORE the cut, so the cut is computed on what is left (Trainwreck: -8).
    if rar and W.rarity[rar] and W.rarity[rar] ~= 0 then add(r, -W.rarity[rar], "rarity does not buy a cost you are not immune to") end
    local cut = (r.score > 0) and math.floor(r.score * (1 - W.drawbackKeep) + 0.5) or 0
    add(r, -(cut + W.drawbackAffFlat * #costsOpen),
      "costs " .. table.concat(costsOpen, ", ") .. " and you are not immune")
    -- A cost that still cures (Tainted Grail: stupidity "muddled further") is no permanent affliction: the cape's harm test (M.harmOf)
    -- passes it. The scorer cannot tell them apart by the cost's name; the description can. A cost cures only on a POSITIVE sign,
    -- "muddled further" (Tainted Grail, Sohtanate's Suffering), with no "permanent"/"perpetual"/"incurable"/"uncurable" word: any
    -- other wording is harm (fails closed; review of eec4b138: "constant confusion" passed a rule that only looked for bad words,
    -- and Season 3 brings new descriptions, which the game screen's text replaces the seed's with).
    local perm = M._permanentAffsFrom and M._permanentAffsFrom(desc)
    local dl = desc:lower()
    if type(perm) == "table" and #perm == 0 and dl:find("muddled further", 1, true)
       and not dl:find("incurabl", 1, true) and not dl:find("uncurabl", 1, true) then
      r.costCurable = true
    end
  end

  -- Nothing parsed: say what it does in the game's own words, shortened.
  if #r.effects == 0 then
    local short = desc:gsub("%s+", " ")
    if #short > 90 then short = short:sub(1, 87) .. "..." end
    r.effects[#r.effects + 1] = short
  end
  return r
end

-- ============================================================================
-- OUR HITS AND AN OFFENCE BOON (2026-12-04). The maintainer: "It would be cool to understand the impact of stacking critical
-- hit, chance, etc. We average X number of hits, and this would make a Y increase in damage or critical hit or even this boon
-- would clear the wades X percent faster." The wade log measures our attacks per class (020, `out`; wade_stats.offence), and
-- these rows put a boon's effect on those numbers. THEY CHANGE NO SCORE: a score needs one scale for health saved and time
-- saved, and that comes later, from these numbers. The one exception is a boost to one damage type (M.typeDamageGain, below):
-- the maintainer asked for the masteries to count by the damage that we deal. Docs: .claude/projects/mnemosyne/10-wade-log.md,
-- "Our hits".
--
-- THE MODEL. p = crit attacks / attacks, M = the mean multiplier of a crit (HELP 13.8), a = the attacks' share of the damage
-- that we dealt (the rest is passive: burn ticks, pets, battlerage), f = fight seconds / ripple seconds, K = attacks a kill.
--   crit chance +c%   ASSUMED to add c points (the game does not say): dD = a (p' - p)(M - 1) / (1 + p(M - 1)), p' = p + c/100,
--                     at most 1. p already holds the crit boons that we had, so each further one gains less: the stacking answer.
--   crit damage +y%   ASSUMED to multiply a crit hit: dD = a p M y / (1 + p(M - 1)).
--   damage +x%        only when it holds always: dD = x/100. One type: x/100 times our dealt share of that type.
--   one ability +x%   x/100 times that ability's share of our dealt damage (wade_stats.abilities).
--   speed +x%         ASSUMED a rate of x (1 + x/100), for the resource that our attacks wait on: dS = a r x/100, r = the share of
--                     attacks that equilibrium (or balance) ended, 1 for both or "You attack x% faster".
--   a condition       (below 50% health, while a defence is up, mounted ...): no number; the row says what it depends on.
--   dR = (1 + dD)(1 + dS) - 1; fights shorter by s = 1 - 1/(1 + dR); a ripple faster by f s; attacks a kill K / (1 + dD).
-- ============================================================================
local OFFENCE_LEAST = 10   -- recorded ripples of the class before the rows have numbers
local OFFENCE_WIDTH = 118  -- the widest row, as the damage-share rows (the indent makes 124)
-- Not on M: ataxia.mnemosyne is saved to disk (review of v4.7.610). Its first draft (never released) put these two there; a save of it loses them here.
M.OFFENCE_LEAST, M.OFFENCE_WIDTH = nil, nil

-- ONE RULE FOR A BOOST TO ONE DAMAGE TYPE (the maintainer, 2026-12-04, at Arcane Mastery: "they also BOOST our magic damage and
-- some classes use these (there are a lot of masteries) so these should state that and be prioritized based on the class we
-- currently are and the damage we do"). "+x% <type> damage" (or "+x% <skill>") adds x% of that type's (skill's) share of the damage
-- that we DEAL: dD = x/100 x share. The screen (M.offenceGain, the `with it:` row) and the score (M.scoreBoon: dD scored as
-- always-on damage of that size, damagePerPct) both take it from here, so a mastery of a type that our class deals counts, and one
-- of a type that it never deals keeps only its resistance half. THIS ONE MOVES THE SCORE; the other offence rows do not.
function M.typeDamageGain(pct, share)
  return (tonumber(pct) or 0) / 100 * math.max(0, math.min(1, tonumber(share) or 0))
end

-- Primary attack switches proved by basher/002: Serpent (v4.7.381), Bard's Warmarch refrain; also in wade_stats.ATTACK_SWITCHES.
-- Maw changes the venom to unblockable. Never lend its mix to Toxicologist's poison bite, or the reverse.
-- The type labels identify a regime; measured shares, not these labels, decide every type boost.
local ATTACK_SWITCHES = {
  ["Toxicologist"] = { class = "Serpent", attack = "bite", damage = "Poison", without = "Serpent's Maw" },
  ["Serpent's Maw"] = { class = "Serpent", attack = "bite", damage = "Unblockable" },
  ["Warmarch"] = { class = "Bard", attack = "flick paean", damage = "Psychic" },
}

local function attackProfile(class, held, offered)
  held = held or {}
  local function has(name) return name and (held[name] or name == offered) end
  for name, spec in pairs(ATTACK_SWITCHES) do
    if tostring(class):lower() == spec.class:lower() and has(name) and not has(spec.without) then return spec end
  end
  return nil, "no proved attack switch for this class and held boons"
end

local function profileKey(profile)
  return profile and (profile.attack .. "/" .. profile.damage) or "base"
end

local function classRows(all, class)
  for name, rows in pairs(type(all) == "table" and all or {}) do
    if type(name) == "string" and name:lower() == tostring(class):lower() and type(rows) == "table" then return rows end
  end
  return nil, "no rows for this class"
end

-- One mapping from game damage words to measured mix keys, shared with the Limb Counter's affix display.
M.DEALT_TYPES = { ["physical cutting"] = "Physical", ["physical blunt"] = "Physical", physical = "Physical",
  cutting = "Physical", blunt = "Physical", fire = "Fire", cold = "Cold", psychic = "Psychic", magic = "Magical", magical = "Magical",
  poison = "Poison", asphyxiation = "Asphyxiation", electricity = "Electric", electric = "Electric", arcane = "Arcane" }

local function liveMix(class, profile)
  local s = ataxiaTemp and ataxiaTemp.wadeLog
  local total, types, seen, n = 0, {}, {}, 0
  for _, row in ipairs(s and s.mixRows or {}) do
    local out = row.out
    if tostring(row.class):lower() == tostring(class):lower() and row.n and type(out) == "table"
        and (tonumber(out.atk) or 0) > 0 and profileKey(attackProfile(class, row.held)) == profileKey(profile) then
      local dealt = 0
      for _, field in ipairs({ "dmg", "pas" }) do
        for kind, value in pairs(type(out[field]) == "table" and out[field] or {}) do
          local v, t = tonumber(value) or 0, M.DEALT_TYPES[kind]
          dealt = dealt + v -- unblockable and unknown types stay in the denominator
          if t then types[t] = (types[t] or 0) + v end
        end
      end
      total = total + dealt
      if dealt > 0 and not seen[row.n] then seen[row.n], n = true, n + 1 end
    end
  end
  if total <= 0 then return nil, "no completed live ripples with damage for this attack" end
  local share = {}
  for t, amount in pairs(types) do share[t] = amount / total end
  return { share = share, n = n }
end

local function historyMix(class, ripple, profile)
  local R = ataxiaWades
  local ins = R and R.insights and R.insights() or {}
  local best, from = nil, nil
  for _, row in ipairs(classRows(ins.off, class) or {}) do
    local start = tonumber(row.from)
    local mix = type(row.mix) == "table" and row.mix[profileKey(profile)]
    if start and start <= math.max(tonumber(ripple) or 1, 1) and type(mix) == "table"
        and (tonumber(mix.n) or 0) > 0 and type(mix.share) == "table" and (not from or start > from) then
      best, from = mix, start
    end
  end
  if best then return best end
  return nil, "no historical ripples with damage for this attack"
end

-- Both the score and screen use this mix. A switch accepts any measured matching ripples and states their count.
-- Live rows win over history; do not add them to history, which may already include them. No matching rows means no estimate.
function M.dealtShares(class, ripple, held, offered)
  local R = ataxiaWades
  local row = R and R.offence and R.offence(class, ripple, OFFENCE_LEAST)
  local profile = attackProfile(class, held or (M._heldBoons and M._heldBoons()), offered)
  if not profile then
    -- No switch held: the ripples without a switch (review of vNEXT: the pooled share mixed Toxicologist's bite ripples in).
    local base = liveMix(class, nil) or historyMix(class, ripple, nil)
    if base and type(base.share) == "table" then return base.share end
    if type(row) == "table" and type(row.share) == "table" then return row.share end
    return nil, nil, "too few recorded ripples of this class"
  end
  local used = liveMix(class, profile) or historyMix(class, ripple, profile)
  local base = liveMix(class, nil) or historyMix(class, ripple, nil) or row
  local info = { profile = profile, used = used, base = base,
    reason = not used and ("no " .. profile.attack .. " ripples yet") or nil }
  return used and used.share or nil, info
end

local SENTENCE_COND = {
  "^(while [^,]+),", "^(when [^,]+),", "^(for %d+ seconds [^,]+),", "%f[%a](while [^.,]+)", "%f[%a](when [^.,]+)",
  "(under its effect)", "%f[%a](in a watery location)", "damage%s+(to enemies [^.,]+)", "damage%s+(against [^.,]+)",
  "damage%s+(to [%a%s]-denizens)", "damage%s+(on the ground)",
}

-- The condition of the sentence that holds byte `at` of `low`, or nil. "against denizens" is none: in the tower every target is one.
local function condAt(low, at)
  local from = 1
  for i = at, 1, -1 do if low:sub(i, i) == "." then from = i + 1; break end end
  local to = low:find("%.", at) or #low
  local sentence = low:sub(from, to):gsub("^%s+", "")
  for _, p in ipairs(SENTENCE_COND) do
    local c = sentence:match(p)
    if c and c ~= "against denizens" then return (c:gsub("%s+$", "")) end
  end
  return nil
end

-- The first of `patterns` that matches: its number and the byte where it starts.
local function first(low, patterns)
  for _, p in ipairs(patterns) do
    local at, _, n = low:find(p)
    if at then return tonumber(n), at end
  end
  return nil
end

-- What a boon's text does to our offence: { crit, critDmg, all, types = { Fire = 15 }, speed = { pct, res }, conds = {..} }.
-- A part under a condition gives no number; its condition is in `conds`. nil when the text has none of these.
function M.offenceEffect(desc)
  if type(desc) ~= "string" then return nil end
  local low = desc:lower()
  local e, any = { types = {}, conds = {} }, false
  local function part(field, n, at)
    if not n then return end
    any = true
    local c = condAt(low, at)
    if c then e.conds[#e.conds + 1] = c else e[field] = (e[field] or 0) + n end
  end
  -- Crit chance. "lose 2% critical strike chance" (Ogre's Defence) is a negative one.
  local n, at = first(low, { "chance to critically strike by%s+(%d+)%%" })
  if not n then
    for _, p in ipairs({ "(%d+)%%%s+([%a%s]-)critical%s+strike%s+chance", "(%d+)%%%s+([%a%s]-)critical%s+chance" }) do
      local s, _, num, mid = low:find(p)
      if s and #mid <= 24 then n, at = tonumber(num), s; break end
    end
  end
  if n and at and low:sub(math.max(1, at - 5), at - 1) == "lose " then n = -n end
  part("crit", n, at)
  part("critDmg", first(low, { "(%d+)%%%s+bonus critical strike damage", "critical strikes deal%s+(%d+)%%%s+more damage" }))
  -- All damage: the advisor's own parser (011), and "Gain 15% increased damage" (Matter Over Mind), which it does not read.
  local g = M._dmgGenericFrom and M._dmgGenericFrom(desc)
  local gn, gat = first(low, { "gain%s+(%d+)%%%s+increased%s+damage" })
  if g then gn, gat = g.pct, low:find(tostring(g.pct) .. "%%") end
  if gn then
    any = true
    -- The parser of 011 reads a condition after the word "damage" only; a "while" later in the sentence binds it too
    -- (Razor Clarity: "You deal 50% bonus damage and have 2% bonus critical chance while benefitting from ...").
    local c = (g and g.cond) or (gat and condAt(low, gat))
    if c then e.conds[#e.conds + 1] = c:lower() else e.all = gn end
  end
  for t, x in pairs((M._dmgBoostFrom and M._dmgBoostFrom(desc)) or {}) do
    any = true
    e.types[t] = x
  end
  -- Speed, for the resource that it names. A "slower" is a negative pct (Slow And Steady: "You deal 25% bonus damage but your
  -- balance and equilibrium recover 5% slower"; the v4.7.620 screen read only its +25%, 2026-12-07).
  for _, sp in ipairs({ { "you attack%s+(%d+)%%%s+faster", "both" }, { "balance and equilibrium recover%s+(%d+)%%%s+faster", "both" },
      { "recover balance and equilibrium%s+(%d+)%%%s+faster", "both" }, { "equilibrium recovers%s+(%d+)%%%s+faster", "eq" },
      { "balance recovers%s+(%d+)%%%s+faster", "bal" }, { "(%d+)%%%s+faster balance recovery", "bal" },
      { "balance recovery is increased by%s+(%d+)%%", "bal" },
      { "you attack%s+(%d+)%%%s+slower", "both", -1 }, { "balance and equilibrium recover%s+(%d+)%%%s+slower", "both", -1 },
      { "recover balance and equilibrium%s+(%d+)%%%s+slower", "both", -1 }, { "equilibrium recovers%s+(%d+)%%%s+slower", "eq", -1 },
      { "balance recovers%s+(%d+)%%%s+slower", "bal", -1 } }) do
    local s, _, num = low:find(sp[1])
    if s then
      any = true
      local c = condAt(low, s)
      if c then e.conds[#e.conds + 1] = c else e.speed = { pct = (sp[3] or 1) * tonumber(num), res = sp[2] } end
      break
    end
  end
  return any and e or nil
end

-- An (ECHO) offer replaces the text of the boon that we hold: its gain is the echo less the base.
local function minus(a, b)
  if not b then return a end
  local out = { types = {}, conds = a.conds }
  for _, k in ipairs({ "crit", "critDmg", "all" }) do
    local d = (a[k] or 0) - (b[k] or 0)
    if a[k] and d ~= 0 then out[k] = d end
  end
  for t, x in pairs(a.types) do
    local d = x - (b.types[t] or 0)
    if d ~= 0 then out.types[t] = d end
  end
  if a.speed then
    local d = a.speed.pct - ((b.speed and b.speed.res == a.speed.res) and b.speed.pct or 0)
    if d ~= 0 then out.speed = { pct = d, res = a.speed.res } end
  end
  return out
end

-- The gain of effect `e` on the measured row: { dD, dS, dR, s, rip, apk, said = { the effect }, assume = { ... } }.
function M.offenceGain(e, row, ability)
  local p, m = tonumber(row.p) or 0, tonumber(row.m) or 2
  local a = math.max(0, math.min(1, tonumber(row.a) or 1))
  local share = type(row.share) == "table" and row.share or {}
  local g = { dD = 0, dS = 0, said = {}, assume = {} }
  local base = 1 + p * (m - 1)
  if e.crit then
    local p2 = math.max(0, math.min(1, p + e.crit / 100))
    g.dD = g.dD + a * (p2 - p) * (m - 1) / base
    g.said[#g.said + 1] = string.format("%+d%% crit chance", e.crit)
    g.assume[#g.assume + 1] = string.format("if it %s %d points", e.crit < 0 and "takes" or "adds", math.abs(e.crit))
  end
  if e.critDmg then
    g.dD = g.dD + a * p * m * (e.critDmg / 100) / base
    g.said[#g.said + 1] = string.format("+%d%% crit damage", e.critDmg)
    g.assume[#g.assume + 1] = "if it multiplies a crit"
  end
  if e.all then
    g.dD = g.dD + e.all / 100
    g.said[#g.said + 1] = string.format("%+d%% damage", e.all)
  end
  local types = {}
  for t in pairs(e.types or {}) do types[#types + 1] = t end
  table.sort(types)
  for _, t in ipairs(types) do
    local sh = tonumber(share[t]) or 0
    g.dD = g.dD + M.typeDamageGain(e.types[t], sh)
    g.said[#g.said + 1] = string.format("+%d%% %s (%d%% of ours)", e.types[t], t:lower(), math.floor(sh * 100 + 0.5))
    g.of = { e.types[t], sh }
  end
  if ability and ability.pct and ability.share then
    g.dD = g.dD + M.typeDamageGain(ability.pct, ability.share)
    g.said[#g.said + 1] = string.format("+%d%% %s (%d%% of ours)", ability.pct, ability.name, math.floor(ability.share * 100 + 0.5))
    g.of = { ability.pct, ability.share }
  end
  if e.speed then
    local eq = math.max(0, math.min(1, tonumber(row.eq) or 1))
    local r = e.speed.res == "eq" and eq or e.speed.res == "bal" and (1 - eq) or 1
    g.dS = a * r * e.speed.pct / 100
    local what = ({ eq = "equilibrium", bal = "balance", both = "speed" })[e.speed.res]
    g.said[#g.said + 1] = e.speed.res == "both" and string.format("%+d%% speed", e.speed.pct)
      or string.format("%+d%% %s (%d%% of attacks)", e.speed.pct, what, math.floor(r * 100 + 0.5))
    g.assume[#g.assume + 1] = string.format("if the rate is x%.2f", 1 + e.speed.pct / 100)
  end
  g.dR = (1 + g.dD) * (1 + g.dS) - 1
  g.s = 1 - 1 / (1 + g.dR)
  g.rip = (tonumber(row.f) or 0) * g.s
  g.apk = (tonumber(row.apk) or 0) / (1 + g.dD)
  return g
end

local function fit(text)
  if #text <= OFFENCE_WIDTH then return text end
  return text:sub(1, OFFENCE_WIDTH - 3) .. "..."
end

local function pctOf(x) return math.floor(math.abs(x) * 100 + 0.5) end

-- A dps change for the `with it:` row: one decimal below 10% ("+1.2% dps"), whole above.
local function dpsText(x)
  local v = x * 100
  if math.abs(v) < 10 then return string.format("%+.1f%% dps", v) end
  return string.format("%+d%% dps", (v < 0 and -1 or 1) * math.floor(math.abs(v) + 0.5))
end

local function typeMixLine(t, share, row, mix)
  local base = mix and mix.base or row
  local text = string.format("%s: no base ripples yet", t:lower())
  if base and type(base.share) == "table" then
    text = string.format("%s: %d%% of our damage (%d ripples)", t:lower(), pctOf(tonumber(base.share[t]) or 0), tonumber(base.n) or 0)
  end
  if mix and mix.profile then
    text = text .. (mix.used and string.format("; with %s %d%% (%d ripples)", mix.profile.attack:upper(),
      pctOf(tonumber(share[t]) or 0), mix.used.n) or ("; " .. mix.reason))
  end
  return fit(text)
end

local function mixEffect(e, mix)
  if not (e and mix and not mix.used) then return e, "no missing switch data to remove" end
  local copy = {}
  for key, value in pairs(e) do copy[key] = value end
  copy.types = {} -- no number for unmeasured type boosts; other effects still apply
  return copy
end

local function signedPct(value)
  return string.format("%+d%%", (value < 0 and -1 or 1) * pctOf(value))
end

local function forgeweaverRows(class)
  local name = class and (tostring(class):gsub("^%l", string.upper)) or "your class"
  local fit = class and M.forgeweaverSynergy(M.synergyClass(class))
  if fit and fit[1] == "bad" then return { "full plate: " .. fit[2] } end -- a class that wears it already (review of vNEXT)
  local R = ataxiaWades
  local ins = R and R.insights and R.insights() or {}
  if type(ins.armour) ~= "table" then return { "full plate: no armour model yet (tools/wade_report.py writes it)" } end
  local groups = classRows(ins.armour, class)
  local group = groups and groups[1] -- all recorded hits of this class, from ripple 1
  if not (type(group) == "table" and type(group.rows) == "table") then
    return { "full plate: no recorded hits for " .. name }
  end
  -- Only table rows with a number; a JSON null is truthy userdata in Mudlet. A captured armour that lists no cutting stops 0%.
  local selected, low, high, nowLow, nowHigh
  for _, row in ipairs(group.rows) do
    local change = type(row) == "table" and tonumber(row.change)
    local stop = change and type(row.now) == "table" and (tonumber(row.now["physical cutting"]) or 0)
    if change and stop then
      low, high = math.min(low or change, change), math.max(high or change, change)
      nowLow, nowHigh = math.min(nowLow or stop, stop), math.max(nowHigh or stop, stop)
      if not selected or stop == 0.2 then selected = row end -- 0.2: the 20% scenario in tools/wade_stats.py NOW_RANGE
    end
  end
  if not selected then return { "full plate: no valid armour model for " .. name } end
  local measured = group.measured == true
  local armour = type(group.armour) == "string" and group.armour or "armour"
  local basis = measured and ("from measured " .. armour)
    or string.format("if %s stops %d%%", armour, pctOf(tonumber(selected.now["physical cutting"]) or 0))
  local out = { string.format("full plate: %s damage taken %s (%d ripples)", signedPct(tonumber(selected.change)), basis, tonumber(group.n) or 0) }
  if not measured then
    out[#out + 1] = string.format("range: %s to %s (%s %d%%-%d%%, NOT CAPTURED)",
      signedPct(low), signedPct(high), armour, pctOf(nowLow), pctOf(nowHigh))
  end
  out[#out + 1] = selected.shield == "none" and "model: no shield (INFERRED); stacking and magic loss UNVERIFIED"
    or "model: shield unchanged; stacking and magic loss UNVERIFIED"
  return out
end

-- Does a boon fire by chance (a proc), by its text? As wade_stats.PROC_TEXT / NOT_PROC: a crit chance, a dodge or a miss is none.
local PROC_WORDS = { "%f[%a]chance%f[%A]", "%f[%a]cleaves?%f[%A]", "splash damage", "another random denizen" }
local NOT_PROC = { "critical strike chance", "critical chance", "chance to critically strike", "chance to dodge", "to fully miss", "reroll" }
function M.procLike(desc)
  if type(desc) ~= "string" then return false end
  local low = desc:lower()
  for _, p in ipairs(NOT_PROC) do if low:find(p, 1, true) then return false end end
  for _, p in ipairs(PROC_WORDS) do if low:find(p) then return true end end
  return false
end

-- The proc row of a boon: how often its line came while we held it (020 R.procLine, wade_stats.procs), or why there is no count.
local function procRow(R, class, r)
  if R.procCounted and R.procCounted(r.name) then
    if R.FOCUS_BOONS and R.FOCUS_BOONS[r.name] then
      return (R.procLine and R.procLine(class, r.name)) or (r.name .. ": no FOCUS count yet (no ripple recorded with it)")
    end
    return (R.procLine and R.procLine(class, r.name)) or (r.name .. ": no count yet (never held in a recorded ripple)")
  end
  local uncaptured = type(R.PROC_UNCAPTURED) == "table" and R.PROC_UNCAPTURED[r.name]
  if uncaptured or M.procLike(r.desc) then return r.name .. ": no count (its proc line is not captured)" end
  return nil
end

-- NO RIPPLES OF THIS CLASS YET (the maintainer, 2026-12-07: "We need to update this to calculate how much they increases our DPS",
-- on a Runewarden boon screen with 0 recorded ripples). The dps from the boon's text alone: a damage and a speed that act on all
-- of it need no data (all of our damage taken as attacks, both resources). A crit needs our crit rate and tiers: those come with
-- our level and gear more than with the class, so the class with the most recorded ripples lends them, and the row names it.
-- A type or an ability share is the class's own, so it gives no number here. Shown, never scored.
local function textGain(e, class, ripple)
  if not e then return nil end
  local t = { types = {}, conds = {}, all = e.all }
  if e.speed and e.speed.res == "both" then t.speed = e.speed end
  local lend, who, most
  if e.crit or e.critDmg then
    local R = ataxiaWades
    local off = R and R.insights and R.insights().off
    -- The lender: the most ripples recorded in all (R.offence's second value); a tie goes to the first name, never to pairs order.
    for cls in pairs(type(off) == "table" and off or {}) do
      if type(cls) == "string" and cls:lower() ~= tostring(class or ""):lower() then
        local row, all = R.offence(cls, ripple, OFFENCE_LEAST)
        all = tonumber(all) or 0
        if row and (not lend or all > most or (all == most and cls < who)) then lend, who, most = row, cls, all end
      end
    end
    if lend then t.crit, t.critDmg = e.crit, e.critDmg end
  end
  if not (t.all or t.speed or t.crit or t.critDmg) then return nil end
  local row = { p = lend and lend.p or 0, m = lend and lend.m or 2, a = 1, eq = 1, f = 0, apk = 0 }
  local g = M.offenceGain(t, row)
  local basis = lend and string.format("%s crits: %d%% at x%.1f, %d ripples", who, pctOf(tonumber(lend.p) or 0),
    tonumber(lend.m) or 2, tonumber(lend.n) or 0) or "from the text"
  local why = table.concat(g.said, ", ") .. (#g.assume > 0 and (", " .. table.concat(g.assume, ", ")) or "")
  return "with it: " .. dpsText(g.dR) .. " (" .. why .. "; " .. basis .. ")"
end

-- Pool and stat measurements are display-only. They must also work without outgoing-attack data.
local function insightClass(ins, key, class)
  local rows = type(ins) == "table" and ins[key]
  if type(rows) ~= "table" then return nil, "no class measurements" end
  local wanted = M.synergyClass(class)
  if not wanted then return nil, "unknown class" end
  for name, value in pairs(rows) do
    if M.synergyClass(name) == wanted and type(value) == "table" then return value end
  end
  return nil, "no measurements for this class"
end

local function resourceRows(r, class, ins)
  local wanted = r.name == "Tireless" and { "wp", "ep" }
    or ((r.name == "Thirst for Power" or r.name == "Sharp Mind") and { "mp" })
  if not wanted then return nil, "not a resource boon" end
  local by = insightClass(ins, "resources", class) or {}
  local labels, out = { mp = "mana", wp = "willpower", ep = "endurance" }, {}
  for _, pool in ipairs(wanted) do
    local p = by[pool]
    local n, share = type(p) == "table" and tonumber(p.ripples), type(p) == "table" and tonumber(p.below_share)
    local line = labels[pool] .. ": no data yet"
    if n and n > 0 and share then
      line = string.format("%s: below 90%% in %d%% of ripples (%d)", labels[pool], math.floor(share * 100 + 0.5), n)
      if r.name == "Tireless" then
        local useful = tonumber(p.useful_per_kill)
        line = line .. (useful and string.format("; Tireless refills %.1f%% a kill", useful) or "; Tireless refill: no data yet")
      end
    end
    out[#out + 1] = line
  end
  return out
end

-- Broader than the score parser: includes Good Jera, Providence, Offspring's Error and Wisdom of Aeloratha.
-- Read amounts from the effect text. No inferred stat-to-pool formula and no change to scoring.
local function measuredStats(desc)
  if type(desc) ~= "string" then return {}, "no effect text" end
  local low, out = desc:lower(), {}
  local stats = { "strength", "dexterity", "constitution", "intelligence" }
  local names, amount = low:match("increases your ([%a%s,]+) by an additional (%d+)")
  if not names then names, amount = low:match("increases your ([%a%s,]+) by (%d+)") end
  if not names then names, amount = low:match("your ([%a%s,]+) are each increased by (%d+)") end
  if not names then names, amount = low:match("your ([%a%s,]+) is increased by (%d+)") end
  if not names then amount, names = low:match("additional (%d+) ([%a%s,]+)") end
  for _, stat in ipairs(stats) do
    local n = low:match("gain (%d+) points? of " .. stat) or low:match("gain (%d+) additional " .. stat)
      or low:match("grants (%d+) " .. stat) or low:match("%+(%d+) " .. stat)
    if names and names:find(stat, 1, true) then n = amount end
    if n then out[stat] = tonumber(n) end
    local loss = low:match(stat .. " is reduced by (%d+)")
    if loss then out[stat] = -tonumber(loss) end
  end
  return out
end

local function statPoolRows(r, ctx, class, ins)
  local stats = measuredStats(r.desc or descFor(r.name, r.echo))
  if not next(stats) then return nil, "not a stated stat boon" end
  if r.echo and ctx.held and ctx.held[r.name] then
    local base = measuredStats(descFor(r.name, false))
    for stat, n in pairs(stats) do stats[stat] = n - (base[stat] or 0) end
  end
  local by = insightClass(ins, "stat_pools", class) or {}
  local b = type(by[r.name]) == "table" and by[r.name]
  local pools = b and type(b.pools) == "table" and b.pools or {}
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals or {}
  local out = {}
  -- HELP 4.20: constitution -> health/endurance; intelligence -> mana. No pool for strength/dexterity.
  for _, spec in ipairs({ { "constitution", "maxhp", "health" }, { "constitution", "maxep", "endurance" },
    { "intelligence", "maxmp", "mana" } }) do
    local stat, pool, label = spec[1], spec[2], spec[3]
    local amount = tonumber(stats[stat]) or 0
    if math.abs(amount) > 0 then
      local p = pools[pool]
      local per, claims = type(p) == "table" and tonumber(p.per_point), type(p) == "table" and tonumber(p.claims)
      local measured = type(per) == "number" and type(claims) == "number" and claims > 0
      if measured then
        local max, gain = tonumber(v[pool]), per * amount
        local line = string.format("%+d %s: about %+.0f %s", amount, stat, gain, label)
        if max and max > 0 then
          local formatted = string.format("%.0f", max):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
          line = line .. string.format(" (%+.1f%% of %s now)", gain / max * 100, formatted)
        end
        out[#out + 1] = line .. string.format(", from %d claims", claims)
      elseif pool ~= "maxep" then
        out[#out + 1] = label .. " per point: not measured yet"
      end
    end
  end
  return #out > 0 and out or { "no pool effect" }
end

-- The rows for one scored option (r from M.scoreBoon): what we measured, and what the boon does to it. ONE SHORT LINE A FACT
-- (the maintainer, 2026-12-04: "We can be short and concise"): the name, the one number, its base in brackets. The details (attacks a
-- ripple, the mean multiplier, the stated chance) are in the wade report, "Our hits".
-- Revel and Forgeweaver do not need outgoing attacks. A switch can use live rows before an offence file exists.
local function offenceRows(r, ctx, class)
  local R = ataxiaWades
  if r.name == "Forgeweaver" then return forgeweaverRows(class) end
  -- Revel counts cures, so it needs neither attack-cost lines nor an `off` table. Use the existing per-class proc insight.
  if r.name == "Revel in Slaughter" then
    local text = (R and R.procLine and R.procLine(class, r.name)) or (r.name .. ": no data yet")
    local rows = {}
    for line in text:gmatch("[^\r\n]+") do rows[#rows + 1] = line end
    return rows
  end
  if not (R and R.offence and R.insights) or r.restore then return {}, "no offence reader or a restoration offer" end
  local dealt, mix = M.dealtShares(class, ctx.ripple, ctx.held, r.name)
  if type(R.insights().off) ~= "table" and not mix then return {}, "no offence insights or live attack switch" end
  local desc = r.desc
  local e = M.offenceEffect(desc)
  if e and r.echo and ctx.held and ctx.held[r.name] then
    e = minus(e, M.offenceEffect(descFor(r.name, false)) or nil)
  end
  local ab = R.ability and R.ability(class, r.name)
  local proc = procRow(R, class, r)
  if not (e or ab or proc or r.category == "offence") then return {} end
  local out = {}
  if ab then out[#out + 1] = fit(ab.text) end
  if proc then out[#out + 1] = fit(proc) end
  if not (e or ab or r.category == "offence") then return out end
  local row, all = R.offence(class, ctx.ripple, OFFENCE_LEAST)
  if not row then
    if mix then
      local types = {}
      for t in pairs(e and e.types or {}) do types[#types + 1] = t end
      table.sort(types)
      for _, t in ipairs(types) do out[#out + 1] = typeMixLine(t, dealt or {}, nil, mix) end
      if dealt and #types > 0 then
        -- A measured type mix needs no borrowed crit rate, fight time or ten-ripple minimum.
        local gain = M.offenceGain({ types = e.types }, { share = dealt })
        out[#out + 1] = "with it: " .. dpsText(gain.dR)
      end
      local guess = textGain(e, class, ctx.ripple)
      if guess then out[#out + 1] = fit(guess) end
      return out
    end
    -- None at all and no cost lines asked for: an attack closes only on "Equilibrium used" (CONFIG SEEBALANCES), so 020 records
    -- nothing; the setting is the fix. (Off here can still be on in the game, which keeps its own setting: then ripples come.)
    local none = (tonumber(all) or 0) == 0 and not (ataxia and ataxia.settings and ataxia.settings.seebalances == true)
    out[#out + 1] = none and "our hits: not recorded (aconfig seebalances on)"
      or string.format("our hits: %d ripples recorded (%d needed)", tonumber(all) or 0, OFFENCE_LEAST)
    local guess = textGain(e, class, ctx.ripple)
    if guess then out[#out + 1] = fit(guess) end
    return out
  end
  local n, apk = tonumber(row.n) or 0, tonumber(row.apk)
  local base = string.format(" (%d ripples)", n)
  local ability
  -- `boost` is a number only for a boon whose text adds damage to one ability (wade_stats.ability_map); a proc boon has none.
  -- tonumber: a JSON null reaches Mudlet as a userdata that is TRUE, and "You take 20% reduced damage" (Bladed Reflexes) then
  -- read as +20% of an ability. The offered text's number wins (an ECHO states its own), else the analysis's.
  local boost = ab and tonumber(ab.boost)
  if boost and tonumber(ab.share) and type(desc) == "string" then
    local low = desc:lower()
    local x = first(low, { "(%d+)%%%s+[%a%s]-damage", "damage is increased by%s+(%d+)%%" }) or boost
    local pick = type(ab.picks) == "table" and type(ab.picks[1]) == "string" and ab.picks[1] or "it"
    ability = { pct = x, share = tonumber(ab.share), name = pick }
  end
  local gainRow = row
  if mix and dealt then
    gainRow = {}
    for key, value in pairs(row) do gainRow[key] = value end
    gainRow.share = dealt
  end
  local gain = (e or ability) and M.offenceGain(mixEffect(e, mix) or { types = {} }, gainRow, ability)
  -- What we measured: the attacks a kill always, then each number that this boon's effect acts on.
  out[#out + 1] = "attacks a kill: " .. (apk and string.format("%.1f", apk) or "?") .. base
  if e and (e.crit or e.critDmg) then
    out[#out + 1] = string.format("crits: %d%% of our attacks%s", pctOf(tonumber(row.p) or 0), base)
  end
  local share = type(row.share) == "table" and row.share or {}
  local types = {}
  for t in pairs(e and e.types or {}) do types[#types + 1] = t end
  table.sort(types)
  for _, t in ipairs(types) do
    out[#out + 1] = typeMixLine(t, dealt or share, row, mix)
  end
  if ability then
    out[#out + 1] = fit(string.format("%s: %d%% of our damage%s", ability.name:upper(), pctOf(ability.share), base))
  end
  if e and e.speed and e.speed.res ~= "both" then
    local eq = math.max(0, math.min(1, tonumber(row.eq) or 1))
    out[#out + 1] = string.format("%s: %d%% of our attacks%s", e.speed.res == "eq" and "equilibrium" or "balance",
      pctOf(e.speed.res == "eq" and eq or 1 - eq), base)
  end
  -- What the boon does to it, with what the line assumes (at most about 100 columns: three assumptions and the dps).
  if gain and #gain.said > 0 then
    local longer = gain.s < 0
    local why = dpsText(gain.dR)
    -- One boost to one type or skill: how the number comes ("+1.2% dps: 15% of 8%").
    if #gain.said == 1 and gain.of then why = why .. string.format(": %d%% of %d%%", gain.of[1], pctOf(gain.of[2])) end
    if #gain.assume > 0 then why = why .. ", " .. table.concat(gain.assume, ", ") end
    out[#out + 1] = fit(string.format("with it: ripples %d%% %s (%s)", pctOf(gain.rip), longer and "slower" or "faster", why))
  end
  if e and #e.conds > 0 then
    out[#out + 1] = fit(e.conds[1] .. ": no number (it depends on that)")
  end
  return out
end

function M.offenceRows(r, ctx, class)
  local R = ataxiaWades
  local ins = R and R.insights and R.insights() or {}
  local resources = resourceRows(r, class, ins)
  local out, reason = offenceRows(r, ctx, class)
  if resources and r.name == "Sharp Mind" and #out == 0 and R then
    local proc = procRow(R, class, r)
    if proc then out[#out + 1] = fit(proc) end
  end
  local measured = resources or statPoolRows(r, ctx, class, ins)
  if measured then
    for _, line in ipairs(out) do measured[#measured + 1] = line end
    out = measured
  end
  local first, used = {}, {}
  local boosts = M._dmgBoostFrom and M._dmgBoostFrom(r.desc) or {}
  local types = {}
  for kind in pairs(boosts or {}) do types[#types + 1] = kind end
  table.sort(types)
  for _, kind in ipairs(types) do
    local share, mix = M.dealtShares(class, ctx.ripple, ctx.held, r.name)
    local row = R and R.offence and R.offence(class, ctx.ripple, OFFENCE_LEAST)
    local base = mix and mix.used or liveMix(class, nil) or historyMix(class, ctx.ripple, nil) or row
    local line
    if share then
      local s = tonumber(share[kind]) or 0
      line = string.format("%s: %d%% of our damage (%d ripples)%s: %s", kind:lower(), math.floor(s * 100 + 0.5),
        base and tonumber(base.n) or 0, mix and mix.profile and (" with " .. mix.profile.attack:upper()) or "",
        s == 0 and ("the damage half is worth nothing for " .. (M.synergyClass(class) or "unknown class"))
          or string.format("+%.1f%% damage for %s", boosts[kind] * s, M.synergyClass(class) or "unknown class"))
    else
      line = kind:lower() .. ": " .. (mix and mix.reason or "no damage share for this class yet")
    end
    first[#first + 1], used[kind:lower() .. ":"] = line, not (mix and mix.profile)
  end
  for _, line in ipairs(r.primary or {}) do first[#first + 1] = line end
  if #first == 0 and M.procLike(r.desc) then
    local line = procRow(R or {}, class, r)
    if line then first[#first + 1] = line end
  end
  if #first == 0 then
    for _, line in ipairs(r.rates or {}) do first[#first + 1] = line end
  end
  local stats = measuredStats(r.desc)
  if next(stats) then
    local by = (classInsight("boon_usage", class or ctx.class) or {}).stat_hits or {}
    local b = type(by[r.name]) == "table" and by[r.name] or {}
    local yes, no = b.with or {}, b.without or {}
    local n, nn = tonumber(yes.n) or 0, tonumber(no.n) or 0
    if n >= 10 and nn > 0 then
      first[#first + 1] = string.format("hits taken a ripple: %.1f with it, %.1f without (%d and %d ripples; association, not proof)",
        (tonumber(yes.hits) or 0) / n, (tonumber(no.hits) or 0) / nn, n, nn)
    else
      first[#first + 1] = string.format("no measured effect yet (%d ripples with hit records)", n)
    end
  end
  local seen = {}
  for _, line in ipairs(first) do seen[line] = true end
  for _, line in ipairs(out) do
    local prefix = line:match("^(%a+:)")
    if not seen[line] and not used[prefix] then
      first[#first + 1], seen[line] = line, true
    end
  end
  return first, reason
end

-- THE RECOMMENDATION of a ranked offer: the best option that nothing blocks, and the next one.
-- A BOON WE CANNOT USE NEVER TAKES THE RECOMMENDATION (review, v4.7.328). A conflict with a boon
-- we hold, or a spirit we are not attuned to, is a fact no score should be able to outvote --
-- and combo credit could: the old arithmetic recommended a boon we could not hold. Rank still
-- decides among the usable ones; when every option is blocked, `allBlocked` says so, and the best
-- of them is returned for the summary to name. One function for the summary and the cape pick (021).
function M.recommendOf(ranked)
  local best, second
  for _, r in ipairs(type(ranked) == "table" and ranked or {}) do
    if not r.blocked then
      if not best then best = r elseif not second then second = r; break end
    end
  end
  local allBlocked = best == nil
  if allBlocked and type(ranked) == "table" then best, second = ranked[1], ranked[2] end
  return best, second, allBlocked
end

-- ============================================================================
-- KIND BANDS (vNEXT; the boon debate's "v6", decided 2026-12-08: docs/plans/boon-bands.md)
-- ============================================================================
-- The maintainer's order, "Death's Demise/Gravedigger > legendary > defence > immunity > the rest", as BANDS: the kind of a
-- boon sets its band, and the score above (minus the parts that only say the kind) orders the boons inside one band. Behind
-- `ataxia.settings.mnemBandRank`: true = bands, false = today's sort, nil (unset) = the live trial (below). The band of an
-- option is read from the PARTS of its score: their `why` texts are the interface, the same texts that the debate's replay
-- (Python, `_common.v2`) classified, so the two rank a screen the same way (test_boon_bands.lua, "parity").
--
-- FILE LOCALS, NOT FIELDS OF M: ataxia.mnemosyne is saved with the settings and merged back over the code at login (001), so
-- a table on M would stay as the first release wrote it (as OFFENCE_LEAST above).
local BAND_NAME = { [0] = "dead", [0.5] = "costly", [0.75] = "restoration", [1] = "other", [2] = "immunity", [3] = "defence",
                    [4] = "legendary", [4.5] = "restoration, hurt", [5] = "health" }
local BAND_LADDER = { 1, 2, 3, 4, 5 }       -- a move is one step here; 0, 0.5, 0.75, 4.5 and 5 never move
local BAND_VERDICT_WADES = 10               -- a verdict moves a band only from this many wades held (wade_stats: sure >= 0.90)
local BAND_BAD_INNER = -30                  -- a bad verdict on band 1 (it cannot go lower): this much off the inner points
local BAND_CAP_INNER = 30                   -- band 4 never enters band 5: a +1 there is this much inner instead
local BAND_HEALTH = { ["Death's Demise"] = "Gravedigger", ["Gravedigger"] = "Death's Demise" }
-- The category part's text is the catalogue's category as written (014 scoreBoon: `add(r, ..., rec.category)`), "" for an empty
-- one, or "category unknown" (review of vNEXT: an AOE or "" boon kept its 10 category points in the inner points).
local BAND_CATEGORY = { Defence = true, Offence = true, Utility = true, AOE = true, [""] = true, ["category unknown"] = true }
local BAND_RARITY = { common = true, uncommon = true, rare = true, epic = true, legendary = true, mythical = true }
local BAND_STAT = { constitution = true, strength = true, intelligence = true, dexterity = true }
-- What the death cape (021) will not take: M.harmOf reads these tags. A bad class fit is a Costly tag below, but no harm to the stack.
local HARM_TAG = { drawbackKeep = true, herbHealingLost = true, shieldsLost = true }
local BAND_COST = { classSynergyBad = true }
for t in pairs(HARM_TAG) do BAND_COST[t] = true end

-- The kind of one part of a score, by the text that M.scoreBoon gave it (nil: a plain part, it stays in the inner points).
local function bandTag(pts, why, category)
  if type(why) ~= "string" then return nil end
  if BAND_CATEGORY[why] or (type(category) == "string" and why == category) then return "category" end
  if BAND_RARITY[why] then return "rarity" end
  if why == "rarity counts for nothing here" or why == "rarity does not buy a cost you are not immune to" then return "rarityCancel" end
  if why:find("^top tier:") then return "topTier" end
  if why:find("^immune to ") then return "immunityNew" end
  if why:find("^ends the permanent ") then return "endsPermanent" end
  if why:find("^conflicts with ") or why:find("^inert without ") then return "dead" end
  if why:find("^food from corpses") then return "ownFood" end
  if why:find("^a defence for us: our icewall") then return "escapeWall" end
  if pts > 0 and (why:find("^%+%d+%% [%a]+ resistance") or why:find("^%+%d+%% resistance to all")) then return "resistanceGain" end
  if why:find("^worse for [%w_]+: ") then return "classSynergyBad" end
  if why:find("^costs .* and you are not immune$") then return "drawbackKeep" end
  if why:find("^no shields: ") then return "shieldsLost" end
  if why == "costs healing from moss and potash" then return "herbHealingLost" end
  if why == "nothing new" then return "immunityAllRedundant" end
  local stat = why:match("^%+%d+ (%a+)")
  if stat and BAND_STAT[stat] then return "stat" end
  if why:find("^%+%d+%% ") then return "pct" end   -- a gain only: "-10% Fire weakness" is no benefit (review of vNEXT)
  if why:find("^%d+%% [%w_]+ on hit$") then return "proc" end
  return nil
end

-- Why the cape's AUTOMATIC claim (021) must not take this option, or nil: one test for both orders, from the same part texts that
-- bandTag reads (so bands on and off agree), and the flag that scoreBoon writes.
--   * Death's Demise beside Gravedigger or the reverse ("pointless beside": it ends the cape's life-steal, 010),
--   * a cost: a permanent affliction we are not immune to ("costs X and you are not immune"; not when every cost still cures, see
--     `costCurable` in scoreBoon), no healing from moss and potash, no shields.
-- A bad class fit ("worse for <class>") is no harm to the stack: it stays a Costly tag only.
function M.harmOf(r)
  if type(r) ~= "table" then return nil end
  for _, f in ipairs(type(r.flags) == "table" and r.flags or {}) do
    if type(f) == "string" and f:find("^pointless beside") then return "it ends the cape's life-steal (" .. f .. ")" end
  end
  local dead = r.bandInfo and r.bandInfo.dead
  if type(dead) == "string" and dead:find("^pointless beside") then return "it ends the cape's life-steal (" .. dead .. ")" end
  for _, p in ipairs(type(r.parts) == "table" and r.parts or {}) do
    local t = bandTag(p.pts, p.why, r.rec and r.rec.category)
    if t and HARM_TAG[t] and not (t == "drawbackKeep" and r.costCurable) then return "it " .. p.why end
  end
  return nil
end

-- What our wades say about a boon (the wade log's analysis, 020 R.boonStat): { verdict = "good" | "bad" | nil, wades, offered,
-- taken }, or nil with no analysis.
function M.boonStatOf(name)
  local R = ataxiaWades
  if not (R and R.boonStat) then return nil end
  local ok, row = pcall(R.boonStat, name)
  return ok and type(row) == "table" and row or nil
end

-- The band of one scored option. Pure: it changes nothing on `r`. Returns band, inner, info = { kind, moves = {..}, dead =
-- why, verdict, wades }. `stat` is M.boonStatOf's row (or nil).
function M.bandOf(r, ctx, W, stat)
  W = W or M.BOON_WEIGHTS
  ctx = ctx or {}
  local held = ctx.held or {}
  local info = { moves = {} }
  if r.restore or r.name == "Restoration" then
    -- It restores once: worth most when we are hurt, and wasted at full health.
    local hurt = ctx.hp and ctx.hp < (W.restorationLowAt or 50)
    return hurt and 4.5 or 0.75, r.score, info
  end
  local has, word, legendaryWord = {}, {}, false
  for i, p in ipairs(r.parts or {}) do
    local t = bandTag(p.pts, p.why, r.rec and r.rec.category)
    word[i] = t
    if t then has[t] = true end
    if t == "category" and p.why:lower() == "defence" then has.defence = true end
    if t == "rarity" and (p.why == "legendary" or p.why == "mythical") then legendaryWord = true end
    if t == "rarity" and p.why == "legendary" then has.legendary = true end
  end
  local stat0 = stat or {}
  info.verdict, info.wades = stat0.verdict, tonumber(stat0.wades) or 0
  -- BAND 0, DEAD: a conflict with a boon we hold, inert, Death's Demise or Gravedigger beside the other one, or an immunity we
  -- already have that brings nothing else (not Defence, no resistance, damage, stat or proc).
  local pair = BAND_HEALTH[r.name]
  local otherBenefit = has.pct or has.stat or has.proc or has.defence or has.resistanceGain or r.denial
  if has.dead or r.blocked then info.dead = r.blocked or "conflicts or inert"
  elseif pair and held[pair] then info.dead = "pointless beside " .. pair .. " (you have it)"
  elseif has.immunityAllRedundant and not otherBenefit then info.dead = "an immunity that you already have, and nothing else" end
  if info.dead then return 0, r.score, info end
  -- The kind.
  local rar = r.rec and type(r.rec.rarity) == "string" and r.rec.rarity:lower() or nil
  local defence = has.defence or has.resistanceGain or r.denial
  local kind
  if pair then kind = 5
  elseif rar == "legendary" or has.legendary then kind = 4
  elseif defence or (r.name == "Maklak's Promise" and (has.escapeWall or r.escapeUsable)) then kind = 3
  elseif has.immunityNew or has.endsPermanent then kind = 2
  else kind = 1 end
  info.kind = kind
  -- INNER: the score without the parts that only say the kind (the category, the top tier; in band 4 also a legendary or
  -- mythical rarity and its "rarity does not buy a cost" cancel). No clamp.
  -- Only band 4 strips them (docs/plans/boon-bands.md v6): a costly legendary goes to band 0.5 with its rarity points in the inner.
  local costlyT
  costlyT = r.lowValue
  for t in pairs(BAND_COST) do
    if has[t] then costlyT = t; break end
  end
  local inner = 0
  for i, p in ipairs(r.parts or {}) do
    local t = word[i]
    local skip = t == "category" or (t == "topTier" and pair ~= nil)
      or (kind == 4 and not costlyT and t == "rarity" and (p.why == "legendary" or p.why == "mythical"))
      or (kind == 4 and not costlyT and t == "rarityCancel" and legendaryWord)
    if not skip then inner = inner + p.pts end
  end
  if kind == 5 then return 5, inner, info end            -- Health never moves
  -- BAND 0.5, COSTLY: a permanent affliction we are not immune to, no healing from moss or potash, no shields, a bad class fit.
  if costlyT then info.costly = costlyT; return 0.5, inner, info end
  -- THE MOVES, clipped to -1..+1, and any -1 wins.
  local up, down = {}, {}
  local enough = info.wades >= BAND_VERDICT_WADES
  if info.verdict == "good" and enough and not has.classSynergyBad then up[#up + 1] = "our wades: good" end
  if info.verdict == "bad" and enough and not has.endsPermanent then
    -- Any -1 wins in EVERY band (review of vNEXT): in band 1 too it blocks each +1 (food from corpses); there it is -30 inner
    -- and no move, because band 1 has no band below it.
    down[#down + 1] = "our wades: bad"
    if kind == 1 then
      inner = inner + BAND_BAD_INNER
      info.moves[#info.moves + 1] = "our wades: bad, " .. BAND_BAD_INNER .. " inner"
    end
  end
  if r.name == "Obligate Carnivore" and has.ownFood then up[#up + 1] = "food from corpses" end
  if has.endsPermanent then up[#up + 1] = "ends a permanent affliction" end
  local net = (#down > 0) and -1 or ((#up > 0) and 1 or 0)
  if kind == 4 and net > 0 then
    net = 0
    inner = inner + BAND_CAP_INNER
    info.moves[#info.moves + 1] = up[1] .. ", +" .. BAND_CAP_INNER .. " inner (band 4 stays)"
  end
  if kind == 1 and net < 0 then net = 0 end
  local idx = 1
  for i, b in ipairs(BAND_LADDER) do if b == kind then idx = i end end
  local band = BAND_LADDER[math.max(1, math.min(#BAND_LADDER, idx + net))]
  if band ~= kind then info.moves[#info.moves + 1] = (net > 0 and up[1] or down[1]) .. (net > 0 and ", up" or ", down") end
  return band, inner, info
end

-- The name of a band, for the screen.
function M.bandName(b) return BAND_NAME[b] or tostring(b) end

-- Is the band ranking on for this screen? true / false, and how we know it: "setting" (a saved true or false), "trial" (the
-- arm of this wade), "no wade", or "default" (a nil setting without the wade analysis: today's sort). `draw`: draw the arm of the wade now when it has none (the offer screen does; others read).
--
-- THE LIVE TRIAL (approved 2026-12-08): only while ataxia.settings.mnemBandRank is nil. Each wade draws its arm at its first
-- offer screen, in pairs inside (class, season): on, off; then off, on (the draws 0, 3, 4, 7 ... are on). The trial never
-- writes the setting.
--
-- ONE WADE, ONE ARM (review of vNEXT). The counters (`history.bandTrial`) and the wade's arm (`history.bandArm = { run, arm }`)
-- live in the run history, which has its own file, and a draw writes that file AT ONCE: a crash or a reimport at the first
-- screen (before the climb has a record, and before any other save) finds the same arm and the same counter. The arm belongs
-- to the local run number; when that number changes with no start line under the wade that is on (a resumed pause that had
-- run out, a missed start line: 004 onRipple calls _historyNewRun after the first screen), 007 `_historyNewRun` moves the
-- arm to the new number (M.bandArmCarry, below, says when). M.run.bandRank is the run's copy for the screen (002 `_resetRun`
-- clears it).
function M.bandRankOn(draw)
  local set = ataxia and ataxia.settings and ataxia.settings.mnemBandRank
  if set == true or set == false then return set, "setting" end
  -- A nil setting is the trial only where the wade analysis runs (maintainer's decision, 2026-12-08): the trial's verdict is
  -- read from insights.json, which tools/wade_report.py writes on one machine. Without `bstat`: today's sort, no draw. That test
  -- decides only a NEW draw: a wade's stored arm below is read first (a failed read caches {} for 300 s, and the first wade can
  -- come before the file exists).
  local function analysisHere()
    local R = ataxiaWades
    local okI, ins = false, nil
    if R and R.insights then okI, ins = pcall(R.insights) end
    return okI and type(ins) == "table" and type(ins.bstat) == "table"
  end
  local run, h = M.run, M.history
  -- After a reload run.active is false until a ripple or runExists, but a boon screen in that gap is inside the tower (004 onOffer
  -- returns early unless ataxiaBasher.inMnemosyne): that is a wade too.
  local inWade = type(run) == "table" and (run.active or (ataxiaBasher and ataxiaBasher.inMnemosyne))
  if not (inWade and type(h) == "table") then return false, "no wade" end
  local key = tonumber(h.run) or 0
  local a = type(h.bandArm) == "table" and h.bandArm or nil
  -- An arm whose wade has ended (004 onRunEnd -> M.bandArmEnd) is absent: a start line missed after the end leaves the next wade with the same number.
  if not (a and a.run == key and not a.ended) then
    -- A wade whose first screen had no analysis stays without the trial: a failed read of insights.json caches {} for 300 s, and the
    -- file can come later. One decision a wade (`history.bandNoTrial = { run = its number, ended }`, which M.bandArmEnd and
    -- M.bandArmCarry move like the arm; an old save holds the bare number); a stored arm above always wins.
    local nt = h.bandNoTrial
    if nt == key or (type(nt) == "table" and nt.run == key and not nt.ended) then return false, "default" end
    if not analysisHere() then
      if draw then
        h.bandNoTrial = { run = key }
        if M._historySave then pcall(M._historySave) end
      end
      return false, "default"
    end
    if not draw then
      run.bandRank, run.bandRankRun = nil, nil
      return false, "trial"
    end
    local class = (M.offenceClass and M.offenceClass()) or "unknown"
    local season = M.season and (M.season()) or 0
    local cell = class .. "|" .. tostring(season)
    if type(h.bandTrial) ~= "table" then h.bandTrial = {} end
    local i = tonumber(h.bandTrial[cell]) or 0
    h.bandTrial[cell] = i + 1
    a = { run = key, arm = (i % 4 == 0 or i % 4 == 3) }
    h.bandArm = a
    if M._historySave then pcall(M._historySave) end
  end
  run.bandRank, run.bandRankRun = a.arm, key
  return a.arm, "trial"
end

-- The wade of this number is over (004 onRunEnd, the CONFIRMED end line only): its arm is no arm of the next wade. With a start
-- line missed the next wade's first screen has the same number, and M.bandRankOn draws again for an ended arm. A pause
-- (WADE STILL) and `mnem end` (002 _endLocal) are no end of the wade.
function M.bandArmEnd()
  local h = M.history
  local a = type(h) == "table" and type(h.bandArm) == "table" and h.bandArm or nil
  if a and a.run == h.run and not a.ended then
    a.ended = true
    if M._historySave then M._historySave() end
  end
  -- An old save holds the bare number (M.bandRankOn reads it as this wade's): end it as a table.
  if type(h) == "table" and h.bandNoTrial ~= nil and h.bandNoTrial == h.run then h.bandNoTrial = { run = h.run } end
  local nt = type(h) == "table" and type(h.bandNoTrial) == "table" and h.bandNoTrial or nil
  if nt and nt.run == h.run and not nt.ended then
    nt.ended = true
    if M._historySave then M._historySave() end
  end
end

-- 007 `_historyNewRun` asks this when the number changes with no start line (004 onRipple: a resume whose pause ran out, a
-- missed start line; a start line never carries). The arm of `old` goes on with the wade that is on now when
--   * this session's screen used it (run.bandRankRun: the screen ran under the old number since the last start or load), or
--   * no ripple was seen under the old number (`rippled`, 007 _climbMark): its screen was the first one of this wade, and a
--     reload since then cleared the run (002 _resetRun), so only the history knows.
-- An arm whose wade had ripples, and that this session did not use, stays behind: the next screen draws.
function M.bandArmCarry(old, new)
  local h, run = M.history, M.run
  -- A wade that had no trial (its first screen read "default") is carried by the arm's second rule: no ripple was seen under the old number.
  local nt = type(h) == "table" and type(h.bandNoTrial) == "table" and h.bandNoTrial or nil
  if nt and nt.run == old and not nt.ended and not nt.rippled then nt.run = new end
  local a = type(h) == "table" and type(h.bandArm) == "table" and h.bandArm or nil
  if not (a and a.run == old and not a.ended) then return end
  local used = type(run) == "table" and run.bandRankRun == old
  if not (used or not a.rippled) then return end
  a.run = new
  if type(run) == "table" then
    if used then run.bandRankRun = new end
    if run.bandRankSaid == old then run.bandRankSaid = new end   -- said once a wade, not once a number
  end
end

-- Sort by (band, inner), highest first; ties by name.
local function bandSort(out)
  table.sort(out, function(a, b)
    if a.band ~= b.band then return a.band > b.band end
    -- A pair is one decision inside its band. Keep both rows together, immunity first.
    local ai, bi = a.pairInner or a.inner, b.pairInner or b.inner
    if ai ~= bi then return ai > bi end
    if (a.pairOrder or 3) ~= (b.pairOrder or 3) then return (a.pairOrder or 3) < (b.pairOrder or 3) end
    return a.name < b.name
  end)
end

local function scoreSort(out)
  table.sort(out, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    if (a.pairOrder or 3) ~= (b.pairOrder or 3) then return (a.pairOrder or 3) < (b.pairOrder or 3) end
    return a.name < b.name
  end)
end

-- Put the bands on scored options and sort them. Band 0 blocks: a dead option never takes the RECOMMEND.
function M.applyBands(out, ctx, W)
  for _, r in ipairs(out) do
    local stat = M.boonStatOf(r.name)
    r.band, r.inner, r.bandInfo = M.bandOf(r, ctx, W, stat)
    r.boonStat = stat
    if r.band == 0 and not r.blocked then r.blocked, r.bandBlocked = r.bandInfo.dead, true end
  end
  bandSort(out)
  return out
end

-- IMMUNITY + COST PAIRS (maintainer, 2026-12-09): claim the immunity before its benefit.
-- All screen state is session-only. The list identity also rejects a late callback from an old screen.
local function pairState(create)
  ataxiaTemp = ataxiaTemp or {}
  local s, run = ataxiaTemp.mnemBoonPair, M.run
  if s and (s.run ~= run or s.offered ~= (run and run.lastOffered) or s.ripple ~= (run and run.ripple)) then
    ataxiaTemp.mnemBoonPair, s = nil, nil
  end
  if not s and create and run and type(run.lastOffered) == "table" then
    s = { run = run, offered = run.lastOffered, ripple = run.ripple, claimed = {}, plans = {} }
    ataxiaTemp.mnemBoonPair = s
  end
  return s, s and "current offer" or "no current offer state"
end

function M.offerPicks(ctx)
  ctx = ctx or M._advisorContext()
  -- OURS (our database, 2026-12-09): ripple 1, 185 of 206 screens with a claim had 2 claims;
  -- ripples divisible by 5 without Negotiator, 631 of 771 had 2 claims and 19 had 3.
  -- Use 2 at ripple 1 and each fifth ripple. Do not predict Negotiator: its claim count is not known to us.
  local s = pairState(false)
  -- The line confirms ONE remaining pick, not another two-pick budget.
  if s and s.secondOpen then return 1, "one remaining pick confirmed; further picks unknown" end
  local inRun = (M.run and M.run.active) or (ataxiaBasher and ataxiaBasher.inMnemosyne)
  local ripple = tonumber(ctx.ripple)
  if inRun and ripple and ripple > 0 and (ripple == 1 or ripple % 5 == 0) then
    return 2, ripple == 1 and "ripple 1" or "a fifth ripple"
  end
  return 1, inRun and "no second pick known on this ripple" or "not in a run"
end

local function copyRow(r)
  local out = {}
  for k, v in pairs(r) do out[k] = v end
  return out
end

local function withImmunities(ctx, grants)
  local out = copyRow(ctx)
  out.immune = copyRow(ctx.immune or {})
  for aff in pairs(grants) do out.immune[aff] = true end
  return out
end

local function offerName(r)
  return r.offerName or (r.echo and ("(ECHO) " .. r.name) or r.name)
end

function M.costPairs(ranked, ctx, W)
  ctx, W = ctx or M._advisorContext(), W or M.boonWeights()
  local out = {}
  for _, ar in ipairs(ranked or {}) do
    local a = ar.pairBase or ar
    local ab, ai = M.bandOf(a, ctx, W, M.boonStatOf(a.name))
    local grants = {}
    for _, aff in ipairs((M._immunitiesFrom and M._immunitiesFrom(a.desc)) or {}) do
      if not (ctx.immune or {})[aff] then grants[aff] = true end
    end
    if ab ~= 0 and ab ~= 0.5 and not a.blocked and next(grants) then
      for _, br in ipairs(ranked or {}) do
        local b = br.pairBase or br
        local costs, covered, conflict = {}, true, false
        for _, aff in ipairs((M._boonDrawbacks and M._boonDrawbacks(b.desc)) or {}) do
          if not (ctx.immune or {})[aff] then
            costs[#costs + 1] = aff
            if not grants[aff] then covered = false end
          end
        end
        -- Neither order can claim two mutually exclusive options.
        for _, n in ipairs(a.conflicts or {}) do if n == b.name then conflict = true end end
        for _, n in ipairs(b.conflicts or {}) do if n == a.name then conflict = true end end
        if a.name ~= b.name and covered and #costs > 0 and not b.blocked and not conflict then
          local immuneCtx = withImmunities(ctx, grants)
          local lifted = M.scoreBoon(offerName(b), immuneCtx, W, b.screenDesc)
          lifted.offerName, lifted.screenDesc = offerName(b), b.screenDesc
          local bb, bi, info = M.bandOf(lifted, immuneCtx, W, M.boonStatOf(b.name))
          if bb ~= 0 and bb ~= 0.5 and not lifted.blocked then
            local top = math.max(ab, bb)
            out[#out + 1] = { first = a.name, second = b.name, a = a, b = lifted, baseB = b,
              grants = grants, cost = table.concat(costs, ", "), score = a.score + lifted.score,
              inner = ai + bi + (top >= 4 and BAND_CAP_INNER or 0), band = math.min(4, top + 1),
              bBand = bb, bInner = bi, bInfo = info }
          end
        end
      end
    end
  end
  return out, #out > 0 and "fresh immunity covers every open cost" or "no fully covered open cost pair"
end

local function bestPair(ranked, ctx, W, bands)
  local best
  for _, p in ipairs(M.costPairs(ranked, ctx, W)) do
    local value = bands and p.inner or p.score
    local old = best and (bands and best.inner or best.score)
    if not best or value > old or (value == old and
      (p.first < best.first or (p.first == best.first and p.second < best.second))) then best = p end
  end
  return best, best and "highest pair sum" or "no pair"
end

local function liftPairRow(r, p, bands, first)
  local out = copyRow(r)
  out.pairBase = first and p.a or p.baseB
  out.pairOrder = first and 1 or 2
  if bands then
    out.band, out.pairInner = p.band, p.inner
    out.bandInfo = copyRow(r.bandInfo or {})
    out.bandInfo.moves = {}
    for _, move in ipairs((r.bandInfo or {}).moves or {}) do out.bandInfo.moves[#out.bandInfo.moves + 1] = move end
    out.bandInfo.moves[#out.bandInfo.moves + 1] = "pair with " .. (first and p.second or p.first) .. ": lifts " .. p.cost
  else
    out.score = p.score
  end
  return out
end

-- Shared by the shown ranking and the trial's other order. Only copies of selected rows are lifted.
local function rankScored(out, ctx, W, bands)
  if bands then M.applyBands(out, ctx, W) else scoreSort(out) end
  local p = bestPair(out, ctx, W, bands)
  local s = pairState(false)
  local kept = s and s.secondOpen and s.plans[bands and "bands" or "score"]
  if kept and s.lastClaim == kept.first and not s.claimed[kept.second] then
    for i, r in ipairs(out) do
      if r.name == kept.second then
        local immuneCtx = withImmunities(ctx, kept.grants)
        local lifted = M.scoreBoon(offerName(r), immuneCtx, W, r.screenDesc)
        lifted.offerName, lifted.screenDesc = offerName(r), r.screenDesc
        if bands then M.applyBands({ lifted }, immuneCtx, W) end
        local alive = M.bandOf(lifted, immuneCtx, W, M.boonStatOf(lifted.name)) ~= 0
        if alive and not lifted.blocked then
          out[i] = liftPairRow(lifted, kept, bands, false)
          out.pair, out.pairRemaining = kept, true
          if bands then bandSort(out) else scoreSort(out) end
          return out
        end
      end
    end
  end
  out.pair = p
  if p and M.offerPicks(ctx) >= 2 then
    -- The maintainer's rule: one band above the better member, or their combined score with bands off.
    for i, r in ipairs(out) do
      if r.name == p.first then out[i] = liftPairRow(r, p, bands, true)
      elseif r.name == p.second then
        local lifted = copyRow(p.b)
        if bands then
          lifted.band, lifted.inner, lifted.bandInfo = p.bBand, p.bInner, p.bInfo
          lifted.boonStat = M.boonStatOf(lifted.name)
        end
        out[i] = liftPairRow(lifted, p, bands, false)
      end
    end
    if bands then bandSort(out) else scoreSort(out) end
  end
  return out
end

-- Every offered boon, best first (ties by name, so the order never flickers). `bands`: true sorts by kind bands, false by the
-- score; nil asks M.bandRankOn (without a draw: the cape pick, 021, follows the arm the screen drew).
function M.rankOffer(list, ctx, W, bands)
  W = W or M.boonWeights()
  ctx = ctx or M._advisorContext()
  local out, seen = {}, {}
  for _, b in ipairs(type(list) == "table" and list or {}) do
    local n = type(b) == "table" and b.name or b
    if type(n) == "string" and not seen[n] then
      seen[n] = true
      local desc = type(b) == "table" and b.description or nil
      local r = M.scoreBoon(n, ctx, W, desc)
      r.offerName, r.screenDesc = n, desc
      out[#out + 1] = r
    end
  end
  if bands == nil then bands = M.bandRankOn(false) end
  return rankScored(out, ctx, W, bands)
end

-- The other order's RECOMMEND, for the trial's record: the name that the band ranking (or today's sort) would recommend on the
-- same options. It works on copies: the options of the screen keep their own order and their own blocks.
function M.otherRecommend(ranked, ctx, W, bands)
  ctx, W = ctx or M._advisorContext(), W or M.boonWeights()
  local copy = {}
  for i, r in ipairs(ranked or {}) do
    local c = {}
    for k, v in pairs(r.pairBase or r) do c[k] = v end
    -- A block that the bands set is no block of today's sort: the copy starts from scoreBoon's own block.
    if c.bandBlocked then c.blocked, c.bandBlocked = nil, nil end
    c.band, c.inner, c.bandInfo, c.boonStat = nil, nil, nil, nil
    c.pairBase, c.pairInner, c.pairOrder = nil, nil, nil
    copy[i] = c
  end
  rankScored(copy, ctx, W, bands)
  local best, _, allBlocked = M.recommendOf(copy)
  return best and not allBlocked and best.name or nil, copy.pair
end

-- Hooks that 004 calls (one function, one owner: check_load). 004 stays the sole owner of claim
-- resolution and recording; it passes the resolved name and the screen it was claimed from.
function M.pairOnClaimConfirmed(taken, offeredBefore)
  if not taken then return false, "no resolved claim name" end
  if offeredBefore ~= (M.run and M.run.lastOffered) then return false, "a new screen came before the claim was confirmed" end
  local s = pairState(true)
  if not s then return false, "no pair state for this screen" end
  s.confirmed = taken
  return true, "claim noted for the pair"
end

-- Clear at the new screen's header, before contemplation or its summary can run.
function M.pairOnNewScreen()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.mnemBoonPair = nil
  return true, "pair state cleared for a new screen"
end

function M.onAnotherPick()
  local s = pairState(false)
  local why
  if not s then why = "no current offer state"
  elseif not s.confirmed then why = "no confirmed claim on this screen"
  elseif not ((M.run and M.run.active) or (ataxiaBasher and ataxiaBasher.inMnemosyne)) then why = "not in a run" end
  local taken = s and s.confirmed and M._resolveClaim(s.confirmed, s.offered)
  if not why and not taken then why = "the confirmed claim names no option of this screen" end
  if why then
    M.echo("<yellow>Boon advisor: no second-pick ranking -- " .. why .. ".<reset>")
    return nil, why
  end
  local base = M._baseBoonName and M._baseBoonName(taken) or taken
  s.lastClaim = base
  s.claimed[base], s.secondOpen, s.confirmed = true, true, nil
  local rest = {}
  for _, n in ipairs(s.offered) do
    local name = M._baseBoonName and M._baseBoonName(n) or n
    if not s.claimed[name] then rest[#rest + 1] = n end
  end
  if #rest == 0 then
    why = "no options remain after the confirmed claim"
    M.echo("<yellow>Boon advisor: no second-pick ranking -- " .. why .. ".<reset>")
    return nil, why
  end
  -- It is still the original screen: update the cape's advice, but do not write another trial row.
  return M.offerSummary(rest, { secondPick = true })
end

-- THE REROLL HINT with bands: every option dead, or the best is Costly or Restoration at full health, or it is band 1 with an
-- old score under rerollBelow or a bad verdict from our wades.
function M.bandRerollHint(ranked, W)
  W = W or M.BOON_WEIGHTS
  if type(ranked) ~= "table" or #ranked == 0 then return false end
  local allDead = true
  for _, r in ipairs(ranked) do if r.band ~= 0 then allDead = false end end
  if allDead then return true end
  local best = M.recommendOf(ranked)
  if not best then return false end
  if best.band == 0.5 or best.band == 0.75 then return true end
  local bad = best.bandInfo and best.bandInfo.verdict == "bad" and (best.bandInfo.wades or 0) >= BAND_VERDICT_WADES
  return best.band == 1 and (best.score < W.rerollBelow or bad) or false
end

-- The RECOMMEND margin with bands: "band 3 vs band 2", or the inner gap inside one band.
function M.bandMargin(best, second)
  if not (best and second and best.band and second.band) then return nil end
  if best.band ~= second.band then
    return "band " .. best.band .. " vs band " .. second.band
  end
  return "by " .. ((best.pairInner or best.inner) - (second.pairInner or second.inner)) .. " inside band " .. best.band
end

-- `BOON REROLL to discard these options and see new ones (1 remaining).` (trigger mnemosyne/094)
function M.onRerollsRemaining(n)
  M._rerollsLeft = tonumber(n)
  -- The same count as WADE STATUS "Rerolls:", newer: the HUD's WADE section reads M.run.rerolls.
  if M._rerollsLeft then
    M.run = M.run or {}
    M.run.rerolls = M._rerollsLeft
  end
end

local function reasons(r, k)
  local parts = {}
  for _, p in ipairs(r.parts) do parts[#parts + 1] = p end
  table.sort(parts, function(a, b) return math.abs(a.pts) > math.abs(b.pts) end)
  local out = {}
  for i = 1, math.min(k, #parts) do out[#out + 1] = parts[i].why end
  return table.concat(out, "; ")
end

-- The lock-out line under one option: what taking it rules out, held in red, another option on
-- this screen in yellow. A boon with no conflicts prints no `Conflicts With:` line, so an empty
-- list means "none" only once the boon has been contemplated; before that it is unknown.
local function lockoutLine(r, held, offered)
  if r.restore then return nil end
  if #r.conflicts > 0 then
    local others = {}
    for n in pairs(offered) do if n ~= r.name then others[n] = true end end
    return "<grey>locks out: " .. M._fmtConflicts(r.conflicts, held, others)
  end
  if r.rec.contemplatedAt then return "<grey>locks out: nothing" end
  return "<grey>locks out: unknown (not contemplated)"
end

-- FOOD TROUBLE ON THE BOON SCREEN (the maintainer, 2026-12-07): "If we are falling unconscious in a wade, it
-- means we need food and on the BOON options pause we need to recommend wade stilling, wade leaving to stock up
-- on food. Make it big so I can see it while multitasking." The signs are counted in misc_scripts/022
-- (`ataxiaTemp.foodTrouble`); WADE STILL, the run's end and the next run's start clear them. The banner is
-- `ataxia_boxEcho` in DANGER red (style guide, section 5: an alarm that needs action now).
M.FOOD_SIGNS = {
  { key = "passedOut", label = "passed out" },
  { key = "starving",  label = "starving" },
  { key = "hornEmpty", label = "horn empty" },
}
function M.foodBannerFacts()
  local t = ataxiaTemp and ataxiaTemp.foodTrouble
  if type(t) ~= "table" then return nil end
  local facts = {}
  for _, s in ipairs(M.FOOD_SIGNS) do
    local n = tonumber(t[s.key]) or 0
    if n > 0 then facts[#facts + 1] = s.label .. ": <white>" .. n .. "<reset>" end
  end
  return #facts > 0 and facts or nil
end

function M.foodBanner()
  local facts = M.foodBannerFacts()
  if not facts then return false end
  if ataxia_boxEcho then ataxia_boxEcho("STILL THE WADE - GET FOOD", "red") end
  M.echo("<indian_red>FOOD<reset> -- " .. table.concat(facts, "<grey>, <reset>")
    .. " <grey>(this climb, since it started or was stilled)<reset>")
  M.echo("Type <white>WADE STILL<reset>, leave the tower, restock food and the horn, then <white>WADE<reset> again.")
  return true
end

-- The block printed once the offer's boons are contemplated (or at once, when no contemplate ran).
local offerSummaryBody
-- `opts.noRecord`: no band row for the trial (`mnem advise` re-runs the summary after a claim: that screen is gone).
function M.offerSummary(list, opts)
  -- The food banner prints also when the block above it fails (review 2026-12-07): it is the alarm.
  local ok, ranked = pcall(offerSummaryBody, list, opts)
  pcall(M.foodBanner)
  if not ok then error(ranked, 0) end
  return ranked
end

offerSummaryBody = function(list, opts)
  local W, class = M.boonWeights()
  local ctx = M._advisorContext()
  -- The band ranking or today's sort (M.bandRankOn): a saved setting, or this wade's arm of the trial, drawn here.
  -- `mnem advise` (noRecord) only reads: its screen is gone, and a draw there would take the arm off a screen of the player's.
  local okArm, bands, armHow = pcall(M.bandRankOn, not (opts and (opts.noRecord or opts.secondPick)))
  if not okArm then bands, armHow = false, "fault" end
  local ranked = M.rankOffer(list, ctx, W, bands)
  if #ranked == 0 then
    M.echo("<yellow>Boon advisor: no options to rank.<reset>")
    return nil, "no options to rank"
  end
  if not (opts and opts.noRecord) and M.run and ((opts and opts.secondPick)
    or (M._sameOffer and M._sameOffer(M.run.lastOffered, list))) then
    local s = pairState(true)
    if s then
      local _, otherPair = M.otherRecommend(ranked, ctx, W, not bands)
      s.plans[bands and "bands" or "score"] = ranked.pair
      s.plans[bands and "score" or "bands"] = otherPair
    end
  end
  local offered = {}
  for _, r in ipairs(ranked) do offered[r.name] = true end
  -- The trial's arm, once a wade: the player sees which order this wade uses.
  local run = M.run
  if armHow == "trial" and type(run) == "table" and run.bandRankSaid ~= run.bandRankRun then
    run.bandRankSaid = run.bandRankRun
    M.echo("<cadet_blue>Boon bands trial: this wade ranks by " .. (bands and "kind bands (on)" or "today's score (off)")
      .. ". <white>mnem bands<cadet_blue> says more.<reset>")
  end
  M.echo("<gold>Boon options<reset> <grey>-- " .. (bands and "kind bands" or "defence first") .. (class and (", " .. class) or "")
    .. (class and M.BOON_CLASS_WEIGHTS[class] and " weights" or "") .. ":")
  for i, r in ipairs(ranked) do
    local tags = {}
    if r.rec.category then tags[#tags + 1] = "<white>" .. r.rec.category end
    if r.rec.comboBoon == true then tags[#tags + 1] = "<pale_green>combo" end
    local maxE = tonumber(r.rec.maxEchoes)
    if maxE and maxE > 0 then
      tags[#tags + 1] = "<cyan>echo" .. ((r.rec.echoFloor == true and maxE == 1) and "" or (" x" .. maxE))
    end
    if r.echo then tags[#tags + 1] = "<cyan>(ECHO)" end
    -- The rarity is a badge in front of the name (007 M.rarityBadge): the maintainer once picked a rare over a legendary.
    local badge = r.rec.rarity and (M.rarityBadge(r.rec.rarity) .. " ") or ""
    -- With bands: the band, its kind and its moves, and how often we took it (shown, never scored).
    local bandText = ""
    if bands and r.band then
      local st, info = r.boonStat, r.bandInfo or {}
      bandText = "  <grey>band <white>" .. r.band .. "<grey> " .. M.bandName(r.band)
        .. (#(info.moves or {}) > 0 and (" (" .. table.concat(info.moves, "; ") .. ")") or "")
        .. ((st and (tonumber(st.offered) or 0) > 0) and string.format(", taken %d of %d", tonumber(st.taken) or 0, st.offered) or "")
    end
    cecho("\n  <grey>" .. i .. ". " .. badge .. "<gold>" .. r.name .. "<reset>  " .. table.concat(tags, " ")
      .. "  <grey>score <white>" .. r.score .. "<reset>" .. (bandText ~= "" and (bandText .. "<reset>") or ""))
    -- The fact that decides this offer for our current class goes directly below its name.
    local shown = {}
    local okRows, hits = pcall(M.offenceRows, r, ctx, ctx.class)
    if okRows then
      for _, t in ipairs(hits) do cecho("\n      <cadet_blue>" .. t .. "<reset>"); shown[t] = true end
    end
    local effects = table.concat(r.effects, ", ")
    if #effects > 160 then effects = effects:sub(1, 157) .. "..." end
    if effects ~= "" then cecho("\n      <grey>" .. effects .. "<reset>") end
    local lock = lockoutLine(r, ctx.held, offered)
    if lock then cecho("\n      " .. lock .. "<reset>") end
    -- What our own wades say about it (the wade log, 020), in cadet blue, one short line a fact. The rate of an affliction and
    -- the share of a damage type are scored (from 30 ripples of 3 wades); the boon line is not.
    for _, t in ipairs(r.rates) do if not shown[t] then cecho("\n      <cadet_blue>" .. t .. "<reset>") end end
    local ev = ataxiaWades and ataxiaWades.boonLine and ataxiaWades.boonLine(r.name)
    if ev then cecho("\n      <cadet_blue>" .. ev .. "<reset>") end
    -- Our hits and what this boon does to them (above, M.offenceRows): shown, never scored. A fault costs these rows only.
    if #r.flags > 0 then
      cecho("\n      <indian_red>" .. table.concat(r.flags, "; ") .. "<reset>")
    end
  end
  -- The started combos that a boon on this screen brings closer (v4.7.565, v4.7.592): between the options
  -- and the recommendation, so both are in view. Its failure must not cost the recommendation below.
  if M.echoComboGoals then pcall(M.echoComboGoals, ctx.held, offered) end
  -- The death cape (021): its stack and the seconds left, one short line. None without a stack, or with
  -- Death's Demise held. Its failure must not cost the recommendation below.
  if ataxiaCape and ataxiaCape.screenLine then
    local okCape, capeLine = pcall(ataxiaCape.screenLine)
    if okCape and capeLine then M.echo("<cadet_blue>" .. capeLine .. "<reset>") end
  end
  local pair = ranked.pair
  if pair and ranked.pairRemaining then
    M.echo("<cyan>PAIR (remaining pick): <gold>" .. pair.second .. "<reset> -- " .. pair.first .. " already claimed; immune to " .. pair.cost)
  elseif pair then
    local when = M.offerPicks(ctx) >= 2 and "2 picks" or "next two-pick screen"
    M.echo("<cyan>PAIR (" .. when .. "): <gold>" .. pair.first .. "<reset> first, then <gold>" .. pair.second
      .. "<reset> -- " .. pair.first .. " makes you immune to " .. pair.cost .. ", so " .. pair.second .. " costs nothing")
  end
  local best, second, allBlocked = M.recommendOf(ranked) -- a blocked boon never takes it (above)
  local margin = second and (best.score - second.score) or best.score
  -- With bands the score gap can be negative (a lower score in a higher band): the margin says the bands, or the inner gap.
  local ahead = second and (bands and M.bandMargin(best, second) or ("by " .. margin))
  M.echo("<green>RECOMMEND<reset> <gold>" .. best.name .. "<reset> -- " .. reasons(best, 3)
    .. (best.blocked and ("<grey>, but <indian_red>" .. best.blocked) or "")
    .. ((#best.conflicts > 0 and not best.blocked) and ("<grey>; locks out <reset>"
      .. M._fmtConflicts(best.conflicts, ctx.held, offered)) or "")
    .. (second and ("<grey> (ahead of " .. second.name .. " " .. tostring(ahead) .. ")") or "") .. "<reset>.")
  if allBlocked then
    M.echo("<yellow>Every option has a problem<reset> -- there is no clean pick on this screen.")
  end
  -- The trial's record of this screen (the wade log, 020 `band` row): the arm, the band RECOMMEND and today's. The pick is the
  -- claim row of the same screen. Every screen in a wade, also with a saved setting (then `how` says so). A fault costs the row.
  if (armHow == "trial" or armHow == "setting") and not (opts and (opts.noRecord or opts.secondPick)) then
    pcall(function()
      -- The same test as M.bandRankOn: after a reload run.active is false while the screen is inside the tower.
      if not (ataxiaWades and ataxiaWades.onBand and type(run) == "table"
              and (run.active or (ataxiaBasher and ataxiaBasher.inMnemosyne))) then return end
      -- Only the screen that is open (004 sets run.lastOffered at each screen, with reporting on and off). The summary is a
      -- timer: after a BOON REROLL the first screen's summary came late, and its row was filed under the second screen.
      if not (M._sameOffer and M._sameOffer(run.lastOffered, list)) then return end
      local mine = (not allBlocked) and best.name or nil
      local other = M.otherRecommend(ranked, ctx, W, not bands)
      -- Not `bands and mine or other`: with no clean band pick (`mine` nil) that gave today's pick as the band pick.
      local bandPick, todayPick = other, mine
      if bands then bandPick, todayPick = mine, other end
      ataxiaWades.onBand(bands, bandPick, todayPick, armHow)
    end)
  end
  local weak
  if bands then weak = M.bandRerollHint(ranked, W) else weak = best.score < W.rerollBelow end
  if weak and (M._rerollsLeft or 0) > 0 then
    M.echo("<yellow>Every option is weak<reset> -- consider <white>BOON REROLL<reset> ("
      .. M._rerollsLeft .. " left).")
  end
  -- `recommend` is the name the cape pick (021) claims; false when every option has a problem. `mnem advise` (noRecord) ranks with no
  -- draw, in today's order: it must not become the cape's advice (review of e183acac).
  if not (opts and opts.noRecord) then
    M._lastAdvice = { list = list, ranked = ranked, at = (getEpoch and getEpoch()) or os.time(),
                      bands = bands and true or false,   -- the order that made it: the cape (021) uses it only in that order
                      how = armHow,                      -- ... and who set it: `bands off` then `bands trial` reads false both times
                      recommend = (not allBlocked) and best.name or false,
                      blockedWhy = allBlocked and best.blocked or nil }
  end
  return ranked
end
