--- test_decision_log_stage3.lua -- the decision log in the class bashing rounds (basher/002), Stage 3 of
-- docs/plans/decision-log.md. For each class: (1) an EQUIVALENCE test, the same world with the log on and
-- off returns the same command (the invariant: a record call never changes a return value); (2) one
-- test of a pick with its skips and the tab line the record makes.
--
-- The REAL basher/002 and the REAL misc_scripts/034 run; only the shared battlerage assembler and the
-- rage gate (basher/001) are stubs. The round is driven by calling the class function with a frame open
-- (what ataxiaBasher_attack does). One shared Lua state: every global created or replaced is restored.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
local clock = 1764345600.25
local timers = {}
getEpoch = function() return clock end
tempTimer = function(d, fn) timers[#timers + 1] = { d = d, fn = fn }; return #timers end
killTimer = function() end
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end
getMudletHomeDir = function() return "/home/levi" end
ataxiaEcho = function() end
cecho = function() end
echo = function() end
ataxiaVersion = "test"
lfs = nil
ataxia_saveSettings = function() end
function ataxiaBasher_assembleBattlerage() return "BRAGE" end
function ataxiaBasher_brCommit(c) return c end
function ataxiaBasher_rageAfford() return true end
function ataxiaBasher_cullAfford() return false end
function ataxiaBasher_brSent() end
local realIo = io
io = setmetatable({ open = function() return { write = function() end, close = function() end } end },
  { __index = realIo })

local nDen = 0
local function world()
  clock = 1764345600.25
  timers = {}
  ataxiaTemp = {}
  ataxiagui = nil
  target = 101
  ataxia = {
    settings = { separator = ";", sipping = { manause = 30 }, crushbash = false },
    vitals = { hp = 8000, maxhp = 8000, hpp = 100, mp = 5000, maxmp = 5000, rage = 0, form = "Willow",
               kata = 0, stance = false },
    defences = {}, afflictions = {}, denizensHere = {},
    mnemosyne = { _denizenCount = function() return nDen end },
  }
  ataxiaBasher = { shielded = false, rageraze = false, inMnemosyne = false,
    battlerage = { Blademaster = { raze = "raze " }, Monk = {}, Psion = {}, Serpent = {},
      ["Red Dragon"] = { raze = "rzdr" }, ["Fire Elemental"] = { raze = "rzfe" }, ["Earth Elemental"] = { raze = "rzee" },
      Alchemist = { raze = "rzal" }, Apostate = { raze = "rzap" }, Infernal = { raze = "rzin" }, Jester = { raze = "rzje" },
      Pariah = { raze = "rzpa" }, Paladin = { raze = "rzpl" }, Priest = { raze = "rzpr" }, Unnamable = { raze = "rzun" },
      Runewarden = { raze = "rzrw" }, Shaman = { raze = "rzsh" } } }
  gmcp = { Char = { Status = { class = "Monk" }, Vitals = { eq = "1", bal = "1" } },
           Room = { Info = { num = 91234, area = "" } }, IRE = { Target = { Info = {} } } }
  nDen = 0
  ataxia.vitals.knight = "Dual Cutting"
  ataxiaTemp.class = "Unnamable"
  getDragonBreath = function() return "dragonfire" end
  shaman = { spiritlore = { bashType = "swiftcurse" }, spiritisbound = function() return false end }
  curseCharge, swiftcursing, bardWarmarch, bardtempo = 0, nil, nil, nil
  for k in pairs(_G) do
    if before[k] == nil and (k:match("^mnem") or k:match("^psion%u") or k:match("^dragon%u") or k:match("^inf%u")
        or k:match("^dw%u") or k:match("^bm%u")) then _G[k] = nil end
  end
  blademaster = { getShin = function() return 0 end }
  mnemSpiritRend, mnemKaiUnleashed, mnemSenselessFlurry = nil, nil, nil
  mnemAssassinsBlade, mnemSerpentsMaw, mnemToxicologist, mnemSearingLight = nil, nil, nil, nil
  bmBladedReflexes, bmShatteredStar, mnemDivineThunder, mnemIcyHeart = nil, nil, nil, nil
  psionPanoply, psionProphet, psionRoth, psionRazorClarity, psionBloodletter = nil, nil, nil, nil, nil
  psionEarthquake, psionPsiwave = nil, nil
  nDen = 0
end

local okLoad, errLoad = pcall(dofile, SCR .. "misc_scripts/034_Decision_Log.lua")
local okB, errB = pcall(dofile, SCR .. "basher/002_Class_Bashing.lua")
local W = ataxiaWhy

-- One round of `fn` with the log on or off: its return value and, when on, the basher record.
local function run(fn, on, setup)
  world()
  ataxia.settings.why = { on = on, file = false }
  if setup then setup() end
  W.state()
  W.open("basher")
  local cmd = fn()
  local rec
  if on then
    W.close("basher")
    rec = W._records(function(r) return r.sys == "basher" end, 1)[1]
  end
  return cmd, rec
end

local function skips(rec)
  local m = {}
  for i, name in ipairs(rec.sn) do m[name] = rec.sw[i] end
  return m
end
local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end

-- The same world with the log off and on: the same return value; and the record the "on" run made.
local function both(fn, setup)
  local off = run(fn, false, setup)
  local on, rec = run(fn, true, setup)
  expect(on).toBe(off)
  expect(rec ~= nil).toBeTrue()
  return on, rec
end

local TAB = {}   -- one example tab line per class, printed at the end of the run
local function tab(class, rec) TAB[#TAB + 1] = class .. ": " .. W._liveBody(rec) end

local ok, err = pcall(function()
if not okLoad then error("034 failed to load: " .. tostring(errLoad), 0) end
if not okB then error("basher/002 failed to load: " .. tostring(errB), 0) end

describe("stage 3: Monk", function()
  it("Shikudo Willow, no boons: the same command with the log on and off; the combo is the pick", function()
    local cmd, rec = both(ataxiaBasher_monkBashing2, function() ataxia.vitals.form = "Willow" end)
    expect(has(cmd, "combo 101 hiru hiraku flashheel left")).toBeTrue()
    expect(rec.pick).toBe("shikudo combo")
    expect(has(rec.pickWhy, "Shikudo Willow form, kata 0, the form's combo, rider: none")).toBeTrue()
    local s = skips(rec)
    expect(s["spirit rend"]).toBe("no Spirit Rend boon")
    expect(s["kai choke"]).toBe("no Kai Unleashed boon")
    expect(s.numb).toBe("no Senseless Flurry boon")
    expect(s.crushbash).toBe("the crushbash setting is off")
    expect(s["tekura combo"]).toBe("no Stance in charstats: not Tekura")
    expect(s["int round"]).toBe("not an int monk")
    tab("Monk", rec)
  end)

  it("Shikudo with Spirit Rend ready: the rider is named in the pick, the choke is never asked", function()
    local cmd, rec = both(ataxiaBasher_monkBashing2, function()
      mnemSpiritRend = true
      ataxia.vitals.form = "Rain"
      target = 101
      gmcp.IRE.Target.Info.hpperc = "90%"
    end)
    expect(has(cmd, "kai enfeeble 101")).toBeTrue()
    expect(has(rec.pickWhy, "rider: spirit rend")).toBeTrue()
    expect(skips(rec)["kai choke"]).toBeNil()
  end)

  it("Spirit Rend under its line is a skip with the numbers; a shielded Tekura round picks rhk", function()
    local _, rec = both(ataxiaBasher_monkBashing2, function()
      mnemSpiritRend = true
      ataxia.vitals.form = "Rain"
      gmcp.IRE.Target.Info.hpperc = "30%"
    end)
    expect(skips(rec)["spirit rend"]).toBe("the target is at 30%, not above the 50% line")
    local cmd, rec2 = both(ataxiaBasher_monkBashing2, function()
      ataxia.vitals.stance = "Dragon"
      ataxiaBasher.shielded = true
    end)
    expect(has(cmd, "rhk ucp ucp")).toBeTrue()
    expect(rec2.pick).toBe("tekura combo")
    expect(has(rec2.pickWhy, "rhk breaks the shield")).toBeTrue()
  end)

  it("no Stance and no Form: a hold, not silence", function()
    local cmd, rec = both(ataxiaBasher_monkBashing2, function() ataxia.vitals.form = nil end)
    expect(has(cmd, "combo")).toBeFalse()
    expect(has(rec.hold, "no Stance or Form in charstats")).toBeTrue()
  end)
end)

describe("stage 3: Serpent", function()
  it("garrote by default: equivalence, the pick and the skips of the rungs above it", function()
    local cmd, rec = both(ataxiaBasher_serpentBashing)
    expect(has(cmd, "garrote 101")).toBeTrue()
    expect(rec.pick).toBe("garrote")
    local s = skips(rec)
    expect(s.backstab).toBe("no Assassin's Blade boon")
    expect(s.flay).toBe("no denizen shield up")
    expect(s.bite).toBe("no Serpent's Maw or Toxicologist boon")
    tab("Serpent", rec)
  end)

  it("a shield: flay is the pick and the backstab says why not", function()
    local cmd, rec = both(ataxiaBasher_serpentBashing, function()
      ataxiaBasher.shielded = true
      mnemAssassinsBlade = true
    end)
    expect(has(cmd, "flay 101 shield")).toBeTrue()
    expect(rec.pick).toBe("flay")
    expect(skips(rec).backstab).toBe("a denizen shield is up: flay it first")
  end)

  it("hidden with the blade: the backstab; the lightwall refusal is a skip", function()
    local cmd, rec = both(ataxiaBasher_serpentBashing, function()
      mnemAssassinsBlade = true
      mnemSearingLight = true
      ataxiaBasher.inMnemosyne = false
      ataxia.defences.hiding = true
    end)
    expect(has(cmd, "backstab 101")).toBeTrue()
    expect(rec.pick).toBe("backstab")
    expect(skips(rec).lightwall).toBe("not in the tower")
  end)

  it("a venom boon: the bite is the pick, the garrote is below it", function()
    local cmd, rec = both(ataxiaBasher_serpentBashing, function() mnemSerpentsMaw = true end)
    expect(has(cmd, "purge;secrete camus;bite 101")).toBeTrue()
    expect(rec.pick).toBe("bite")
  end)
end)

describe("stage 3: Blademaster", function()
  it("the slash by default: equivalence; the shin spenders are skips with their reasons", function()
    local cmd, rec = both(ataxiaBasher_blademasterBashing, function() blademaster.getShin = function() return 50 end end)
    expect(has(cmd, "drawslash 101")).toBeTrue()
    expect(rec.pick).toBe("slash")
    expect(has(rec.pickWhy, "drawslash: the default swing; riders: infuse lightning")).toBeTrue()
    local s = skips(rec)
    expect(s["shin phoenix"]).toBe("health 100% is above the 10% line")
    expect(s["shin augment"]).toBe("no Bladed Reflexes boon")
    expect(s["raze (rage)"]).toBe("no denizen shield up")
    tab("Blademaster", rec)
  end)

  it("low health with 80 shin: phoenix is a rider and the pick names it", function()
    local cmd, rec = both(ataxiaBasher_blademasterBashing, function()
      ataxia.vitals.hpp = 8
      blademaster.getShin = function() return 85 end
    end)
    expect(has(cmd, "shin phoenix")).toBeTrue()
    expect(has(rec.pickWhy, "shin phoenix")).toBeTrue()
    expect(skips(rec)["shin augment"]).toBe("phoenix took the shin")
  end)

  it("a shield without rage: raze, with the rage reason on the rung above", function()
    local cmd, rec = both(ataxiaBasher_blademasterBashing, function() ataxiaBasher.shielded = true end)
    expect(has(cmd, "raze 101")).toBeTrue()
    expect(rec.pick).toBe("raze")
    expect(skips(rec)["raze (rage)"]).toBe("the rageraze setting is off")
  end)

  it("the storm helpers record their refusal", function()
    local _, rec = both(ataxiaBasher_blademasterBashing, function() mnemDivineThunder = true; nDen = 1 end)
    expect(skips(rec).thunderstorm).toBe("1 denizen(s) here, the line is 3")
  end)
end)

describe("stage 3: Psion", function()
  it("weave deathblow by default: equivalence, the pick, the riders' skips", function()
    local cmd, rec = both(ataxiaBasher_psionBashing, function()
      ataxia.defences.secondskin = true
      ataxia.defences.psitranscend = true
    end)
    expect(has(cmd, "weave deathblow 101")).toBeTrue()
    expect(rec.pick).toBe("weave")
    expect(has(rec.pickWhy, "weave deathblow: the default swing")).toBeTrue()
    local s = skips(rec)
    expect(s["free shatter"]).toBe("transcendence 0 is under 100")
    expect(s["enact wrath"]).toBe("health 100% is not under 50%")
    expect(s.pulverise).toBe("no denizen shield up")
    expect(s.secondskin).toBe("the secondskin defence is up")
    tab("Psion", rec)
  end)

  it("a shield with no rage: cleave, with the pulverise reason", function()
    local cmd, rec = both(ataxiaBasher_psionBashing, function()
      ataxiaBasher.shielded = true
      ataxia.defences.psitranscend = true
    end)
    expect(has(cmd, "weave cleave 101")).toBeTrue()
    expect(rec.pick).toBe("cleave")
    expect(skips(rec).pulverise).toBe("the rageraze setting is off")
  end)

  it("secondskin down: it replaces the swing and is the pick", function()
    local cmd, rec = both(ataxiaBasher_psionBashing, function() ataxia.defences.psitranscend = true end)
    expect(has(cmd, "weave secondskin")).toBeTrue()
    expect(rec.pick).toBe("secondskin")
  end)

  it("low health: wrath rides and a keeper waits for the equilibrium", function()
    local cmd, rec = both(ataxiaBasher_psionBashing, function()
      ataxia.vitals.hpp = 30
      ataxia.defences.secondskin = true
      ataxia.defences.psitranscend = true
      psionRazorClarity = true
    end)
    expect(has(cmd, "enact wrath")).toBeTrue()
    expect(has(rec.pickWhy, "enact wrath")).toBeTrue()
    expect(skips(rec)["emulation keepers"]).toBe("the round's equilibrium is already spent")
  end)
end)


describe("stage 3: Dragon and the elementals", function()
  it("Dragon: the gut by default (equivalence); the pick names the rung and the room nukes say why not", function()
    local cmd, rec = both(ataxiaBasher_dragonBashing, function() gmcp.Char.Status.class = "Red Dragon" end)
    expect(has(cmd, "gut 101")).toBeTrue()
    expect(rec.pick).toBe("attack")
    local s = skips(rec)
    expect(s.breathstorm).toBe("no Krenindalan Storm boon")
    expect(s.tailsweep).toBe("no Draconic Sweep boon")
    expect(s["incantation (spark)"]).toBe("no Spark Extant boon")
    expect(s.blast).toBe("bash blast is off and no Might of Sycaerunax")
    tab("Dragon", rec)
  end)

  it("Dragon: a crowd with the sweep proc ready picks the tailsweep; on its clock it is a skip", function()
    local _, rec = both(ataxiaBasher_dragonBashing, function()
      gmcp.Char.Status.class = "Red Dragon"; dragonSweep = true; nDen = 3
    end)
    expect(rec.pick).toBe("tailsweep")
    local _, rec2 = both(ataxiaBasher_dragonBashing, function()
      gmcp.Char.Status.class = "Red Dragon"; dragonSweep = true; nDen = 3; ataxiaTemp.dragonSweepAt = clock - 10
    end)
    expect(skips(rec2).tailsweep).toBe("the proc's 30 s clock: 20 s left")
  end)

  it("Dragon: a shield with no rage picks the shield blast", function()
    local cmd, rec = both(ataxiaBasher_dragonBashing, function()
      gmcp.Char.Status.class = "Red Dragon"; ataxiaBasher.shielded = true
    end)
    expect(has(cmd, "blast 101")).toBeTrue()
    expect(rec.pick).toBe("shield blast")
    expect(skips(rec)["raze (rage)"]).toBe("the rageraze setting is off")
  end)

  it("Fire, Earth, Air and Water elementals: equivalence and the shield rung", function()
    local cmd, rec = both(ataxiaBasher_fEleBashing)
    expect(has(cmd, "ignite flamewhip 101")).toBeTrue()
    expect(rec.pick).toBe("flamewhip")
    local c2, r2 = both(ataxiaBasher_eEleBashing, function() ataxiaBasher.shielded = true end)
    expect(has(c2, "terran crunch 101")).toBeTrue()
    expect(r2.pick).toBe("crunch")
    local _, r2b = both(ataxiaBasher_eEleBashing)
    expect(r2b.pick).toBe("pulverise")
    local c3, r3 = both(ataxiaBasher_aEleBashing, function() ataxiaBasher.shielded = true end)
    expect(has(c3, "manifest gale 101")).toBeTrue()
    expect(r3.pick).toBe("gale")
    local c4, r4 = both(ataxiaBasher_wEleBashing)
    expect(has(c4, "manifest blade 101")).toBeTrue()
    expect(r4.pick).toBe("manifest blade")
    tab("Elemental (Fire)", rec)
  end)
end)

describe("stage 3: Alchemist, Apostate, Bard", function()
  it("Alchemist: educe iron by default; a crowd with Purifying Salt picks the salt; wrack rides", function()
    local cmd, rec = both(ataxiaBasher_alchemistBashing)
    expect(has(cmd, "educe iron 101")).toBeTrue()
    expect(rec.pick).toBe("educe iron")
    expect(skips(rec)["educe salt"]).toBe("no Purifying Salt boon")
    expect(skips(rec).wrack).toBe("no Pavonian boon")
    local c2, r2 = both(ataxiaBasher_alchemistBashing, function() mnemPurifyingSalt = true; mnemPavonian = true; nDen = 3 end)
    expect(has(c2, "educe salt")).toBeTrue()
    expect(r2.pick).toBe("educe salt")
    expect(has(r2.pickWhy, "wrack rides")).toBeTrue()
    tab("Alchemist", rec)
  end)

  it("Apostate: deadeyes by default; the gravehands refusal names the boon; a shield picks deadeyes (shield)", function()
    local cmd, rec = both(ataxiaBasher_apostateBashing)
    expect(has(cmd, "deadeyes 101 bleed bleed")).toBeTrue()
    expect(rec.pick).toBe("deadeyes")
    expect(skips(rec).gravehands).toBe("no Army of the Dead boon")
    expect(skips(rec).deathaura).toBe("no Necrotic Aura boon")
    local _, r2 = both(ataxiaBasher_apostateBashing, function() ataxiaBasher.shielded = true end)
    expect(r2.pick).toBe("deadeyes (shield)")
    tab("Apostate", rec)
  end)

  it("Bard: the flick by default; Songstep and the flourish refusals are skips; a toggle picks punctuate", function()
    local cmd, rec = both(ataxiaBasher_bardBashing)
    expect(has(cmd, "blade flick 101 nomos")).toBeTrue()
    expect(rec.pick).toBe("flick")
    expect(skips(rec).dance).toBe("no Songstep boon")
    expect(skips(rec).flourish).toBe("neither the boon with 2 or more denizens nor the footwork policy applies")
    local c2, r2 = both(ataxiaBasher_bardBashing, function() ataxia.bardStuff = { bashPunctuate = true } end)
    expect(has(c2, "blade punctuate 101 nomos")).toBeTrue()
    expect(r2.pick).toBe("punctuate")
    tab("Bard", rec)
  end)
end)

describe("stage 3: Depthswalker, Infernal, Jester", function()
  it("Depthswalker: reap by default (equivalence); the keepers and the cash-in say why not", function()
    local cmd, rec = both(ataxiaBasher_depthswalkerBashing)
    expect(has(cmd, "shadow reap 101")).toBeTrue()
    expect(rec.pick).toBe("shadow reap")
    local s = skips(rec)
    expect(s["chrono blur"]).toBe("no Flashforward boon")
    expect(s["aeonic cash-in"]).toBe("no cash-in affliction on a denizen target")
    tab("Depthswalker", rec)
  end)

  it("Depthswalker: a shield without rageraze keeps swinging, with the reason", function()
    local cmd, rec = both(ataxiaBasher_depthswalkerBashing, function() ataxiaBasher.shielded = true end)
    expect(has(cmd, "intone nakail")).toBeFalse()
    expect(rec.pick).toBe("shadow reap")
    expect(skips(rec)["nakail (rage)"]).toBe("the rageraze setting is off: rage is never spent on shields by default")
  end)

  it("Infernal: the spec's swing by default; a shield picks the raze; the gravehands refusal is a skip", function()
    local cmd, rec = both(ataxiaBasher_infernalBashing)
    expect(has(cmd, "dsl 101")).toBeTrue()
    expect(rec.pick).toBe("bash")
    expect(skips(rec).gravehands).toBe("no Army of the Dead boon")
    expect(skips(rec).arc).toBe("no Indiscriminate boon")
    local _, r2 = both(ataxiaBasher_infernalBashing, function() ataxiaBasher.shielded = true end)
    expect(r2.pick).toBe("raze")
    expect(skips(r2)["raze (rage)"]).toBe("the rageraze setting is off")
    tab("Infernal", rec)
  end)

  it("Jester: bop by default; a shield with no joke picks the raze; the joke refusal is a skip", function()
    local cmd, rec = both(ataxiaBasher_jesterBashing)
    expect(has(cmd, "bop 101")).toBeTrue()
    expect(rec.pick).toBe("swing")
    expect(skips(rec).priestess).toBe("no Apostatic boon")
    local _, r2 = both(ataxiaBasher_jesterBashing, function() ataxiaBasher.shielded = true; mnemToughCrowd = true; ataxia.vitals.mp = 100 end)
    expect(r2.pick).toBe("raze")
    expect(skips(r2).badjoke).toBe("mana 100 is under 300")
    tab("Jester", rec)
  end)
end)

describe("stage 3: Occultist, Sylvan, Pariah, Paladin, Priest, Knight", function()
  it("Occultist and Sylvan: one attack each, named in the record", function()
    local cmd, rec = both(ataxiaBasher_occultistBashing)
    expect(has(cmd, "warp 101")).toBeTrue()
    expect(rec.pick).toBe("warp")
    local c2, r2 = both(ataxiaBasher_sylvanBashing)
    expect(has(c2, "synchronise shear windwhip 101")).toBeTrue()
    expect(r2.pick).toBe("synchronise shear windwhip")
    tab("Occultist", rec)
  end)

  it("Pariah: the epitaph by default; a shield picks the fissure; the devour is a skip when not ready", function()
    local cmd, rec = both(ataxiaBasher_pariahBashing)
    expect(has(cmd, "epitaph advance 101")).toBeTrue()
    expect(rec.pick).toBe("epitaph advance")
    expect(skips(rec)["swarm devour"]).toBe("the swarm devour is not ready (swarmDevourReady is false)")
    local c2, r2 = both(ataxiaBasher_pariahBashing, function() ataxiaBasher.shielded = true end)
    expect(has(c2, "trace fissure 101")).toBeTrue()
    expect(r2.pick).toBe("trace fissure")
    tab("Pariah", rec)
  end)

  it("Paladin, Knight and Priest: the default swing, the shield raze and its rage reason", function()
    local cmd, rec = both(ataxiaBasher_paladinBashing)
    expect(rec.pick).toBe("bash")
    expect(skips(rec).arc).toBe("no Indiscriminate boon")
    local _, r2 = both(ataxiaBasher_paladinBashing, function() ataxiaBasher.shielded = true end)
    expect(r2.pick).toBe("raze")
    local _, r3 = both(ataxiaBasher_knightBashing)
    expect(r3.pick).toBe("bash")
    local c4, r4 = both(ataxiaBasher_priestBashing)
    expect(has(c4, "smite 101")).toBeTrue()
    expect(r4.pick).toBe("smite")
    local _, r5 = both(ataxiaBasher_priestBashing, function() ataxiaBasher.shielded = true end)
    expect(r5.pick).toBe("smite (shield)")
    expect(skips(r5)["raze (rage)"]).toBe("the rageraze setting is off")
    tab("Paladin", rec)
    tab("Priest", r4)
  end)
end)

describe("stage 3: Runewarden, Sentinel, Shaman", function()
  it("Runewarden: the spec swing by default; the bisect, uruz and sowulu refusals are skips", function()
    local cmd, rec = both(ataxiaBasher_runewardenBashing)
    expect(rec.pick).toBe("bash")
    local s = skips(rec)
    expect(s.bisect).toBe("no Thunderclap boon, and the Stormcleaver execute line is not met")
    expect(s.uruz).toBe("0 denizen(s) here, the line is 3")
    expect(s.sowulu).toBe("no Hammer and Nail boon")
    expect(s.arc).toBe("no Indiscriminate boon")
    tab("Runewarden", rec)
  end)

  it("Runewarden: a shield with no rage picks the raze", function()
    local _, rec = both(ataxiaBasher_runewardenBashing, function() ataxiaBasher.shielded = true end)
    expect(rec.pick).toBe("raze")
  end)

  it("Sentinel: thrust, or the rivestrike on a shield", function()
    local cmd, rec = both(ataxiaBasher_sentinelBashing)
    expect(has(cmd, "thrust 101")).toBeTrue()
    expect(rec.pick).toBe("thrust")
    local c2, r2 = both(ataxiaBasher_sentinelBashing, function() ataxiaBasher.shielded = true end)
    expect(has(c2, "rivestrike 101")).toBeTrue()
    expect(r2.pick).toBe("rivestrike")
    tab("Sentinel", rec)
  end)

  it("Shaman: the swiftcurse weave on a spent charge, the curse on that bash type; low health heals", function()
    local cmd, rec = both(ataxiaBasher_shamanBashing)
    expect(has(cmd, "swiftcurse")).toBeTrue()
    expect(rec.pick).toBe("swiftcurse")
    expect(has(rec.pickWhy, "the curse charge is 0, 1 or less")).toBeTrue()
    expect(skips(rec)["thrice jinx"]).toBe("no Thrice Cursed boon")
    local c2, r2 = both(ataxiaBasher_shamanBashing, function() shaman.spiritlore.bashType = "curse" end)
    expect(has(c2, "curse 101 bleed")).toBeTrue()
    expect(r2.pick).toBe("curse")
    local c3, r3 = both(ataxiaBasher_shamanBashing, function() ataxia.vitals.hp = 3000 end)
    expect(has(c3, "invoke regeneration")).toBeTrue()
    expect(r3.pick).toBe("regeneration")
    tab("Shaman", rec)
  end)
end)

end) -- pcall

for _, l in ipairs(TAB) do print("TAB " .. l) end
io = realIo
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
