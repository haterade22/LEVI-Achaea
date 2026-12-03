--- test_classlead_tekura_psion_shaman.lua -- our own rounds as Tekura Monk and Psion, and the Shaman's stored set
--
-- Each block names the finding in kb/classleads/findings.json. The REAL scripts, trigger patterns and bodies and the
-- real alias body run here. No log has a Tekura, Psion or Shaman round of ours, so the sends are checked against the
-- game's records in kb/raw/abadmin. Every global this file changes is restored at the end (one shared Lua state).

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableBefore = { contains = table.contains, index_of = table.index_of, is_empty = table.is_empty, save = table.save }

local LEVI = "src_new/scripts/levi_ataxia/levi/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local SP = "src_new/aliases/levi_ataxia/for_levi/levi_062424/shaman_system/003_Profile_Switcher.lua"
local now, sent, echoed, boxes, timers, handlers, aliases

local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return (s:gsub("\r\n", "\n")) end
local function run(p) assert((loadstring or load)(read(p):match("%]%]%-%-\n(.*)$"), "=" .. p))() end

-- Run a trigger file on one game row, as Mudlet does: its own patterns, then its body. False = no match.
local function row(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  if not m then return false end
  line, matches = text, m
  run(TRIG .. file)
  return true
end

local function last() return sent[#sent] end
local function said(s) return table.concat(echoed, "\n"):find(s, 1, true) ~= nil end

-- Mudlet's own: it looks at the keys and at the values, also inside tables.
local function contains(t, v)
  for k, x in pairs(t) do
    if k == v or x == v or (type(x) == "table" and contains(x, v)) then return true end
  end
  return false
end

local function fresh()
  mock.reset()
  now, sent, echoed, boxes, timers, handlers, aliases = 1000, {}, {}, {}, {}, {}, {}
  getEpoch = function() return now end
  send = function(c) sent[#sent + 1] = c end
  cecho = function(s) echoed[#echoed + 1] = s end
  echo, ataxiaEcho, shecho = cecho, cecho, nil
  ataxia_boxEcho = function(s) boxes[#boxes + 1] = s end
  tempTimer = function(t, fn) timers[#timers + 1] = { at = now + t, fn = fn }; return #timers end
  killTimer = function() end
  tempAlias = function(p, fn) aliases[p] = fn; return p end
  killAlias = function() end
  registerAnonymousEventHandler = function(e, fn) handlers[#handlers + 1] = { e = e, fn = fn }; return #handlers end
  killAnonymousEventHandler = function(id) if handlers[id] then handlers[id].dead = true end end
  raiseEvent = function(e, ...)
    for _, h in ipairs(handlers) do
      if h.e == e and not h.dead then
        local fn = h.fn
        if type(fn) == "string" then
          fn = _G
          for part in h.fn:gmatch("[^%.]+") do fn = fn[part] end
        end
        fn(e, ...)
      end
    end
  end
  table.contains = contains
  table.index_of = function(t, v) for i, x in ipairs(t) do if x == v then return i end end return nil end
  table.is_empty = function(t) return next(t) == nil end
  table.save = function() end
  ataxia = { settings = { separator = ";" }, vitals = {}, afflictions = {}, defences = {}, curingprio = {}, channels = {} }
  ataxiaTemp, tAffs = {}, {}
  gmcp = { Char = { Status = { class = "Monk" } } }
  target = "Akri"
  haveAff = function(a) return tAffs[a] and true or false end
  combatQueue, ataxia_needLockBreak, affConfigV3, reboundHold, ataxiaWhy = nil, nil, nil, nil, nil
  checkAffList, getLockingAffliction, checkTargetLocks, isTargeted = nil, nil, nil, nil
  shikudoEcho, psion, shaman, shamanAttackedHandler, tmounted = nil, nil, nil, nil, false
end

local ok, err = pcall(function()

----------------------------------------------------------------
-- Tekura
----------------------------------------------------------------
local LIMBS = { "head", "torso", "left arm", "right arm", "left leg", "right leg" }

-- d = the six limbs in the order above. o: parry, rider (its own kai too short to dismount), stance, window.
local function tek(d, o)
  o = o or {}
  fresh()
  tekura, tekura6 = nil, nil
  dofile(LEVI .. "ataxia/monk/004_Kai_And_Kata.lua")
  dofile(LEVI .. "levi_scripts/tekura/001_Tekura_Offense.lua")
  dofile(LEVI .. "levi_scripts/tekura/002_Tekura_6Limb_Offense.lua")
  ataxia.vitals = { kai = o.kai or 10, stance = o.stance }
  ataxiaTemp = { kaiAt = now, mountedWho = o.rider and target or nil }
  if o.window then ataxiaTemp.kaiSurgeWindow, ataxiaTemp.kaiSurgeWho = true, target end
  tmounted = o.rider or false
  local hits = {}
  for i, limb in ipairs(LIMBS) do hits[limb] = d[i] end
  lb = { [target] = { hits = hits } }
  tekura6.state.lastTarget = target
  ataxiaTemp.parriedLimb = o.parry
end

-- The combo that the key sends, without the queue words and the prefix of every round.
local function round()
  sent = {}
  tekura6.dispatch.run()
  return (last():gsub("^queue addclear free unwield all;dismount;", ""))
end

local RIDER = { parry = "left leg", rider = true }

describe("tekura-jab-must-name-arms: a rider parries the last limb and no dismount is paid for", function()
  it("one jab at the arms, then the one punch that it lets through", function()
    tek({ 90, 90, 90, 90, 30, 90 }, RIDER)
    -- It was "snk left hfp left hfp left": three strikes into the parry.
    expect(round()).toBe("combo Akri snk left jbp arms hfp left")
  end)

  it("a kick that would break the limb together with the punch is a roundhouse, and the punch still goes", function()
    tek({ 90, 90, 90, 90, 70, 90 }, RIDER)
    -- 70 + 25 + 14 = 109. It was "snk left jbp jbp": no punch at all, the same round for ever.
    expect(round()).toBe("combo Akri rhk jbp arms hfp left")
    expect(tekura6.state.lastKickLimb).toBeNil()
  end)

  it("the kick goes to another limb when one can take it", function()
    tek({ 90, 90, 90, 90, 70, 90 }, RIDER)
    tekura6.state.learned = { who = "akri", kick = { ["right arm"] = 9 }, punch = {} }
    expect(round()).toBe("combo Akri mnk right jbp arms hfp left")
    expect(tekura6.state.lastKickLimb).toBe("right arm")
  end)

  it("the parry tracker still knows the three strikes of that round", function()
    tek({ 90, 90, 90, 90, 30, 90 }, RIDER)
    round()
    expect(table.concat(tekura.parry.attackQueue, ",")).toBe("left leg,arms,left leg")
  end)

  it("on foot the sweep stays, and a paid dismount stays", function()
    tek({ 90, 90, 90, 90, 30, 90 }, { parry = "left leg" })
    expect(round()).toBe("combo Akri swk hfp left hfp left")
    tek({ 90, 90, 90, 90, 30, 90 }, { parry = "left leg", rider = true, kai = 31 })
    expect(round()).toBe("kai surge Akri;combo Akri swk hfp left hfp left")
  end)

  it("a round without a jab does not change", function()
    tek({ 0, 0, 0, 0, 0, 0 })
    expect(round()).toBe("combo Akri snk right spp right spp left")
    tek({ 90, 90, 90, 90, 50, 40 }, RIDER) -- another limb still needs work: that one first
    expect(round()).toBe("combo Akri snk right hfp right hfp right")
  end)

  it("no Tekura builder sends a jab without a place", function()
    for _, f in ipairs({ "001_Tekura_Offense.lua", "002_Tekura_6Limb_Offense.lua" }) do
      local code = read(LEVI .. "levi_scripts/tekura/" .. f)
      expect(code:find('"jbp"', 1, true) or code:find(' jbp"', 1, true)).toBeNil()
      expect(code:find('"jbp arms"', 1, true) ~= nil).toBeTrue()
    end
    tek({ 0, 50, 0, 0, 90, 90 })
    expect(tekura.dispatch.buildTorsoPrepAttack()).toBe("combo Akri sdk hkp jbp arms")
  end)

  it("a parried jab (recorded as \"arms\") in our surge window does not throw", function()
    tek({ 50, 50, 50, 50, 50, 50 }, { parry = "arms", window = true })
    expect(round()).toBe("combo Akri snk right spp right spp left")
  end)
end)

describe("tekura-wrench-prone-needs-both-arms: one arm was cured before the wrench", function()
  it("both arms broken: the torso wrench, as before", function()
    tek({ 90, 104, 104, 104, 90, 90 }, { stance = "Horse" })
    expect(round()).toBe("combo Akri wrt torso hfp left hfp right;brs")
  end)

  it("one arm cured: the wrench goes to the broken arm, and the legs still break", function()
    tek({ 90, 104, 0, 104, 90, 90 }, { stance = "Horse" })
    expect(round()).toBe("combo Akri wrt right arm hfp left hfp right;brs")
    expect(tekura6.state.lastKickLimb).toBe("right arm")
    expect(table.concat(tekura.parry.attackQueue, ",")).toBe("right arm,left leg,right leg")
    tek({ 90, 104, 104, 70, 90, 90 }, { stance = "Horse" })
    expect(round()).toBe("combo Akri wrt left arm hfp left hfp right;brs")
  end)

  it("after that round: Bear stance and prone is the backbreaker", function()
    tek({ 90, 104, 0, 104, 104, 104 }, { stance = "Bear" })
    tAffs.prone = true
    sent = {}
    tekura6.dispatch.run()
    expect(last()).toBe("queue addclear free bbt Akri")
  end)

  it("not in another stance, not with a leg that is not prepped, not with a whole torso", function()
    tek({ 90, 104, 104, 70, 90, 90 }, { stance = "Scorpion" })
    expect(tekura6.dispatch.getPhase()).toBe(tekura6.PHASES.PREP)
    tek({ 90, 104, 0, 104, 60, 90 }, { stance = "Horse" })
    expect(tekura6.dispatch.getPhase()).toBe(tekura6.PHASES.PREP)
    tek({ 90, 90, 0, 104, 90, 90 }, { stance = "Horse" })
    expect(tekura6.dispatch.getPhase()).toBe(tekura6.PHASES.PREP)
  end)
end)

describe("tekura-limb-numbers-partly-normalised: a hit is learned for its own limb", function()
  local function hit(limb, amount, who) tekura6.onLimbHitUpdated("limb hits updated", who or "Akri", limb, amount) end

  it("the side kick's own number guards the torso after a smaller kick on a leg", function()
    tek({ 90, 72, 90, 90, 90, 90 })
    hit("torso", 30)
    hit("left leg", 25)
    expect(tekura6.state.kickDamage).toBe(25)
    -- 72 + 30 breaks the torso early; the one number said 72 + 25 = 97, a safe kick.
    expect(round():find("sdk", 1, true)).toBeNil()
  end)

  it("the prep line follows the limb's own punch", function()
    tek({ 85.5, 0, 0, 0, 0, 85.5 })
    hit("head", 14.7)
    hit("right leg", 14)
    expect(tekura6.isLimbPrepped("head")).toBeTrue()
    expect(tekura6.isLimbPrepped("right leg")).toBeFalse()
  end)

  it("a limb that we have not hit uses the last hit, and nothing carries over to another target", function()
    tek({ 0, 0, 0, 0, 0, 0 })
    hit("torso", 30)
    expect(tekura6.kickOn("head")).toBe(30)
    hit("left leg", 25)
    target = "Merador"
    expect(tekura6.kickOn("torso")).toBe(25)
    hit("left leg", 20, "Merador")
    target = "Akri"
    expect(tekura6.kickOn("torso")).toBe(20)
  end)
end)

----------------------------------------------------------------
-- Psion
----------------------------------------------------------------
local function psi()
  fresh()
  gmcp = { Char = { Status = { class = "Psion" } } }
  pm, lightbind, inverted = 100, true, false
  dofile(LEVI .. "ataxia/self_limb_tracking/002_Track_The_Damage.lua")
  dofile(LEVI .. "levi_scripts/psion/001_Levi_Psion_Logic.lua")
  sent, echoed = {}, {}
end

local INTO, BLINK = "797_Strike_Into_Reflection.lua", "798_Reflection_Blinks_Out.lua"

describe("psion-insubstantial-for-reflections", function()
  it("a row about the target's reflections: the next weaves are insubstantial for five seconds", function()
    for _, r in ipairs({
      { INTO, "The attack harmlessly passes through one of Akri's reflections." }, -- ours/2026-10-27_112717_Tabethys.log:5928
      { BLINK, "A reflection of Akri blinks out of existence." },                  -- ours/2026-10-27_112717_Tabethys.log:5911
    }) do
      psi()
      psion.dispatch()
      expect(last():find("weave prepare disruption;", 1, true) ~= nil).toBeTrue()
      expect(row(r[1], r[2])).toBeTrue()
      now = now + 4.9
      psion.dispatch()
      expect(last():find("weave prepare insubstantial;weave unweave Akri body", 1, true) ~= nil).toBeTrue()
      expect(said("[REFLECTIONS]")).toBeTrue()
      now = now + 0.2
      psion.dispatch()
      expect(last():find("weave prepare disruption;", 1, true) ~= nil).toBeTrue()
    end
  end)

  it("the finishers go through too", function()
    psi()
    tAffs.criticalmind, tAffs.criticalbody = true, true
    row(BLINK, "A reflection of Akri blinks out of existence.")
    psion.dispatch()
    expect(last():find("weave prepare insubstantial;weave deconstruct Akri", 1, true) ~= nil).toBeTrue()
    tAffs = { unweavingspirit = true }
    psion.state.mode, inverted = "flurry", true
    psion.dispatch()
    expect(last():find("weave prepare insubstantial;weave flurry Akri", 1, true) ~= nil).toBeTrue()
    psion.state.mode = "mind"
  end)

  it("someone else's reflections change nothing, and PSRESET forgets them", function()
    psi()
    row(BLINK, "A reflection of Merador blinks out of existence.") -- ours/2026-11-12_133225_Aegoth.log:1737
    expect(psion.selectPrepare()).toBe("disruption")
    row(BLINK, "A reflection of Akri blinks out of existence.")
    expect(psion.selectPrepare()).toBe("insubstantial")
    row(BLINK, "A reflection of Merador blinks out of existence.") -- after Akri's: Akri still has theirs
    expect(psion.selectPrepare()).toBe("insubstantial")
    aliases["^psreset$"]()
    expect(psion.selectPrepare()).toBe("disruption")
  end)

  it("the Shikudo ledger gets each row once, as before, and no Psion file is needed for it", function()
    fresh()
    local got = {}
    shikudoEcho = { onReflection = function(who) got[#got + 1] = who end }
    row(INTO, "The attack harmlessly passes through one of Akri's reflections.")
    row(BLINK, "A reflection of Akri blinks out of existence.")
    expect(table.concat(got, ",")).toBe("Akri,Akri")
  end)

  it("the servitor goes out only by hand", function()
    psi()
    aliases["^psvar$"]()
    aliases["^psact$"]()
    expect(table.concat(sent, "|")).toBe("enact companion varthiis|servitor act")
  end)
end)

----------------------------------------------------------------
-- Shaman
----------------------------------------------------------------
local COMBAT = { "Marak", "Teraile", "Aspar", "Syvis", "Maligus" }
local HUNT = { "Daina", "Arius", "Garon", "Anthius", "Tarnel" }

local function copy(t) local o = {} for i, v in ipairs(t) do o[i] = v end return o end

local function sham()
  fresh()
  gmcp = { Char = { Status = { class = "Shaman" } } }
  dofile(LEVI .. "ataxia/misc_scripts/009_Deepcopy.lua")
  for _, f in ipairs({ "004_Shaman_functions", "001_Spirit_Table", "002_Save_Load_functions", "003_Binding_functions" }) do
    dofile(LEVI .. "ataxia/shaman_system/" .. f .. ".lua")
  end
  local sl = shaman.spiritlore
  sl.profiles = {
    combat = { bindings = copy(COMBAT), attunements = { "Marak", "Teraile", "Maligus" }, tether = nil },
    hunt = { bindings = copy(HUNT), attunements = { "Arius", "Garon" }, tether = nil },
  }
  sl.bindings, sl.attunements = copy(COMBAT), { "Marak", "Teraile", "Maligus" }
  sent, echoed = {}, {}
end

-- The real alias: what the player types after "sp ".
local function sp(text)
  local a, b = text:match("^(%w+)%s?(.*)$")
  matches = { "sp " .. text, a, b }
  run(SP)
end

local function inCommunion() -- modelled on the pattern: no log has the row
  expect(row("382_Commune_begin.lua", "Your communion with the departed may begin.")).toBeTrue()
end

describe("shaman-enkindle-emergency-set: the loader", function()
  it("slackens the five combat spirits in communion, then binds the hunting set; nothing is unbound", function()
    sham()
    sp("slacken combat hunt")
    expect(sent[1]).toBe(";sit;commune")
    expect(#sent).toBe(1)
    sent = {}
    inCommunion()
    expect(#sent).toBe(6)
    for i, spirit in ipairs(COMBAT) do expect(sent[i]).toBe("queue add eqbal spirit slacken " .. spirit) end
    expect(sent[6]).toBe("queue add eqbal spirit bind " .. table.concat(HUNT, " "))
    expect(#shaman.spiritlore.bindings).toBe(0)
    expect(#shaman.spiritlore.attunements).toBe(0)
    expect(ataxiaTemp.shamanSlack.name).toBe("combat")
  end)

  it("refuses, with the reason, what the game's record does not permit", function()
    local function refuses(text, why)
      sent, echoed = {}, {}
      sp(text)
      expect(#sent).toBe(0)
      expect(said(why)).toBeTrue()
      expect(ataxiaTemp.shamanSlackAsk).toBeNil()
    end
    sham()
    refuses("slacken combat", "Usage: sp slacken")
    refuses("slacken combat swim", "Profile 'swim' not found")
    refuses("slacken pvp_1 hunt", "Profile 'pvp_1' not found")     -- `sp save` takes such a name
    shaman.spiritlore.profiles.hunt.bindings[1] = "Marak"
    refuses("slacken combat hunt", "Marak is in both sets")
    sham()
    table.remove(shaman.spiritlore.bindings, 1)
    table.remove(shaman.spiritlore.attunements, 2)
    refuses("slacken combat hunt", "Marak (not bound), Teraile (not attuned)")
  end)

  it("an ordinary `sp <name>` is as before, also after a slacken whose communion never began", function()
    sham()
    sp("slacken combat hunt")
    sent = {}
    sp("hunt")
    expect(sent[1]).toBe(";sit;commune")
    sent = {}
    inCommunion()
    expect(sent[1]).toBe("spirit bind " .. table.concat(HUNT, " "))
    expect(sent[2]).toBe("spirit unbind Marak")
    expect(ataxiaTemp.shamanSlack).toBeNil()
  end)
end)

describe("shaman-enkindle-emergency-set: the button and the hint", function()
  local function stored()
    sham()
    sp("slacken combat hunt")
    inCommunion()
    for _, spirit in ipairs(HUNT) do shaman.boundspirit(spirit) end
    sent, echoed, boxes = {}, {}, {}
  end

  it("sends ENKINDLE, and reads the bonds afterwards", function()
    stored()
    sp("enkindle")
    expect(#sent).toBe(1)
    expect(sent[1]).toBe("queue addclear free spirit enkindle")
    expect(said("no communion for five more")).toBeTrue()
    timers[#timers].fn()
    expect(last()).toBe("spirit bindings")
  end)

  it("holds a second one: it would cut the new bonds", function()
    stored()
    sp("enkindle")
    now = now + 5
    sp("enkindle")
    expect(#sent).toBe(1)
    now = now + 20
    sp("enkindle") -- not seen active: the first one can have been wiped from the queue
    expect(#sent).toBe(2)
    now = now + 20
    shaman.spiritlore.bindings = copy(COMBAT) -- SPIRIT BINDINGS showed them
    sp("enkindle")
    expect(#sent).toBe(2)
  end)

  it("without a stored set it is not sent, and the plain command is named", function()
    sham()
    sp("enkindle")
    expect(#sent).toBe(0)
    expect(said("spirit enkindle")).toBeTrue()
  end)

  it("a player attacks us: one box, through the real class detection; nothing is sent", function()
    stored()
    ataxiaNDB = { players = {} }
    ataxia_isFriend = nil
    dofile(LEVI .. "ataxia/misc_scripts/002_System_Class_Functions.lua")
    classDetect = nil
    dofile(LEVI .. "levi_scripts/class_detect/001_Class_Detect_Engine.lua")
    classDetect.switchCuringset = function() end
    sent, boxes = {}, {}
    -- modelled on the pattern: the logs have only the short form of this row
    local HIT = "Agathon points an imperious finger at you, bringing the curse of clumsiness down upon you."
    expect(row("determine_class/003_Shaman_Class_Grab.lua", HIT)).toBeTrue()
    expect(row("determine_class/003_Shaman_Class_Grab.lua", HIT)).toBeTrue()
    expect(#boxes).toBe(1)
    expect(boxes[1]).toBe("SP ENKINDLE = COMBAT SPIRITS, 5 MINUTES")
    expect(#sent).toBe(0)
  end)

  it("no hint as another class, without a stored set, or after the button", function()
    stored()
    dofile(LEVI .. "ataxia/misc_scripts/002_System_Class_Functions.lua")
    gmcp.Char.Status.class = "Monk"
    raiseEvent("attacker class detected", "Agathon", "Shaman")
    gmcp.Char.Status.class = "Shaman"
    local kept = ataxiaTemp.shamanSlack
    ataxiaTemp.shamanSlack = nil
    raiseEvent("attacker class detected", "Agathon", "Shaman")
    ataxiaTemp.shamanSlack = kept
    sp("enkindle")
    raiseEvent("attacker class detected", "Agathon", "Shaman")
    expect(#boxes).toBe(0)
  end)

  it("a reload keeps one handler, and no id goes into the saved table", function()
    stored()
    dofile(LEVI .. "ataxia/shaman_system/003_Binding_functions.lua")
    local live = 0
    for _, h in ipairs(handlers) do if h.e == "attacker class detected" and not h.dead then live = live + 1 end end
    expect(live).toBe(1)
    for k, v in pairs(shaman) do expect(type(v) == "number" and k or "none").toBe("none") end
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
for _, k in ipairs({ "contains", "index_of", "is_empty", "save" }) do table[k] = tableBefore[k] end
mock.reset()
if not ok then error(err, 0) end
