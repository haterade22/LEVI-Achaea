--- test_magi_group_rounds.lua -- our Magi in a group (v4.7.559)
--
-- The two group fights of 2026-12-02 (kb/raw/logs/ours/2026-12-02_104923_Harkon.log and
-- 2026-12-02_105932_Aegoth.log): when a press sends, what the party hears, what the party tells us, the typed
-- target, and a shield that an ally breaks. The REAL scripts, aliases, trigger patterns and bodies run here.
-- Every global this file changes is restored at the end.
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains

local LEVI = "src_new/scripts/levi_ataxia/levi/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"
local now, boxes, echoes, erased, gained, nextRow

local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end
local function body(p) return assert((loadstring or load)(read(p):match("%]%]%-%-\r?\n(.*)$"), "=" .. p)) end
local function row(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  if not m then return false end
  line, matches = text, m
  body(TRIG .. file)()
  return true
end
local function count(cmd)
  local n = 0
  for _, c in ipairs(mock.sent_commands) do if c == cmd then n = n + 1 end end
  return n
end
local function sentLike(part)
  for _, c in ipairs(mock.sent_commands) do if c:find(part, 1, true) then return c end end
end

local KNOWN = { asthma = true, burning = true, clumsiness = true, crackedribs = true, brokenleftleg = true,
  paralysis = true, scalded = true, weariness = true, nausea = true, slickness = true, prone = true }

local function fresh()
  mock.reset()
  now, boxes, echoes, erased, gained, nextRow = 5000, {}, {}, {}, {}, nil
  ataxia = { settings = { separator = ";" }, afflictions = {}, defences = {}, vitals = {}, playersHere = { "Ada", "Haeron" } }
  ataxiaTemp = { class = "Magi", wieldedItems = { ["569815"] = "a primordial staff", ["45368"] = "a Shield of Absorption" },
                 enemies = {}, allies = { "Titonus" } }
  ataxiaBasher = { enabled = false }
  gmcp = { Char = { Status = { class = "Magi" }, Name = { name = "Leviticus" },
                    Vitals = { bal = "1", eq = "1", charstats = {} } }, Room = { Info = { num = 1 } } }
  target, targetIshere, partyrelay, target_calling = "Ada", true, true, false
  targetHealth, php = nil, nil
  getEpoch = function() return now end
  cecho = function(s) echoes[#echoes + 1] = s end
  ataxiaEcho, decho, echo = cecho, cecho, cecho
  for _, f in ipairs({ "selectString", "selectCurrentLine", "fg", "bg", "setBold", "resetFormat", "deselect", "deleteFull" }) do
    _G[f] = function() end
  end
  ataxia_boxEcho = function(s) boxes[#boxes + 1] = s end
  isTargeted = function(n) return type(target) == "string" and n:lower() == target:lower() end
  erAff = function(a) erased[a] = (erased[a] or 0) + 1 end
  tarAffed = function(a) gained[a] = (gained[a] or 0) + 1 end
  haveAff = function() return false end
  ataxia_isCalledAff = function(a) return KNOWN[a] == true end
  raiseEvent = function() end
  registerAnonymousEventHandler = function() return 1 end
  killAnonymousEventHandler = function() end
  tempLineTrigger = function(_, _, fn) nextRow = fn end
  table.contains = table.contains or function(t, v)
    for _, x in pairs(t) do if x == v then return true end end
    return false
  end
  magi, get_resonance, ataxiaWhy = nil, nil, nil
  attemptedLockBreak, ataxia_needLockBreak, ataxia_needPreLockCure = nil, nil, nil
end

local function offense()
  fresh()
  magi = { offense = { config = {}, state = {} }, resonance = { fire = 0, water = 0, earth = 0, air = 0 } }
  dofile(LEVI .. "ataxia/014_Balance_Timers.lua")
  dofile(LEVI .. "ataxia/016_Targeting_Functions.lua")
  dofile(LEVI .. "levi_scripts/mage/004_Magi_Offense.lua")
  isTargeted = function(n) return type(target) == "string" and n:lower() == target:lower() end
  ataxia_partyCallAllowed = function() return true end
  magi.offense.selectSpell = function() return "cast magma at " .. target end
  magi.offense.state.partyrelay = true
  magi.offense.castEcho, magi.offense.debugEcho = function() end, function() end
end
local function eqOut(secs)
  expect(row("curing_bals/014_Recovery_Used.lua", "Equilibrium used: " .. secs .. "s.")).toBe(true)
  gmcp.Char.Vitals.eq = "0"
end

local ok, err = pcall(function()

describe("a press, and when it reaches the server", function()
  local QUEUED = "queue addclearfull freestand cast magma at Ada"

  it("equilibrium up: staff, shield, and the spell is the queue entry", function()
    offense()
    magi.offense.dispatch()
    expect(mock.sent_commands[1]).toBe("wield left staff569815")
    expect(mock.sent_commands[2]).toBe("wield right shield45368")
    expect(mock.sent_commands[3]).toBe(QUEUED)
  end)

  it("prone: a free entry stands us up, and the spell waits behind it", function()
    offense()
    ataxia.afflictions.prone = true
    magi.offense.dispatch()
    expect(mock.sent_commands[3]).toBe("queue addclearfull free stand")
    expect(mock.sent_commands[4]).toBe("queue add freestand cast magma at Ada")
  end)

  it("a second press 0.2 s later sends nothing; after 0.4 s it sends again; another target is not held", function()
    offense()
    magi.offense.dispatch()
    now = now + 0.2
    magi.offense.dispatch()
    expect(count(QUEUED)).toBe(1)
    target = "Haeron"
    magi.offense.dispatch()
    expect(count("queue addclearfull freestand cast magma at Haeron")).toBe(1)
    target = "Ada"
    now = now + 0.5
    magi.offense.dispatch()
    expect(count(QUEUED)).toBe(2)
  end)

  it("equilibrium out, 1.56 s: nothing at 1.0 s left; at 0.5 s left the spell alone is queued, and the other queues stay", function()
    offense()
    eqOut("1.56")
    now = now + 0.56
    magi.offense.dispatch()
    expect(#mock.sent_commands).toBe(0)
    now = now + 0.5
    magi.offense.dispatch()
    expect(mock.sent_commands[1]).toBe("queue addclear freestand cast magma at Ada")
    expect(sentLike("wield")).toBeNil()
    expect(sentLike("addclearfull")).toBeNil()
    offense()
    eqOut("1.56")
    ataxia.afflictions.prone = true
    now = now + 1.1
    magi.offense.dispatch()
    expect(mock.sent_commands[1]).toBe("queue addclear free stand")
    expect(mock.sent_commands[2]).toBe("queue addclear freestand cast magma at Ada")
  end)

  it("a lock-breaker that waits for this equilibrium goes first, unless it is on its cooldown", function()
    for _, why in ipairs({ "attempted", "locked", "prelock" }) do
      offense()
      eqOut("1.56")
      now = now + 1.1
      if why == "attempted" then attemptedLockBreak = 1 end
      if why == "locked" then ataxia_needLockBreak = function() return true end end
      if why == "prelock" then ataxia_needPreLockCure = function() return true end end
      magi.offense.dispatch()
      expect(#mock.sent_commands).toBe(0)
      ataxiaTemp.activeCureUsed = true
      magi.offense.dispatch()
      expect(mock.sent_commands[1]).toBe("queue addclear freestand cast magma at Ada")
    end
  end)

  it("a second press ahead: a fresh choice while it can still replace the first, nothing in the last 0.25 s", function()
    offense()
    eqOut("1.56")
    now = now + 0.8
    magi.offense.dispatch()
    magi.offense.selectSpell = function() return "cast meteorite at Ada pure 4" end
    now = now + 0.45
    magi.offense.dispatch()
    expect(mock.sent_commands[3]).toBe("queue addclear freestand cast meteorite at Ada pure 4")
    local n = #mock.sent_commands
    offense()
    eqOut("1.56")
    now = now + 0.9
    magi.offense.dispatch()
    now = now + 0.5
    magi.offense.dispatch()
    expect(count("queue addclear freestand cast magma at Ada")).toBe(1)
    target = "Haeron"
    magi.offense.dispatch()
    expect(count("queue addclear freestand cast magma at Haeron")).toBe(1)
    expect(n).toBe(4)
  end)

  it("no queue ahead with the staff not in hand, or with no cost line for what is out", function()
    offense()
    eqOut("1.56")
    ataxiaTemp.wieldedItems["569815"] = nil
    now = now + 1.2
    magi.offense.dispatch()
    expect(#mock.sent_commands).toBe(0)
    offense()
    gmcp.Char.Vitals.bal = "0"
    magi.offense.dispatch()
    expect(#mock.sent_commands).toBe(0)
  end)

  it("the recovery clock takes the later of balance and equilibrium, and drops an old time", function()
    offense()
    eqOut("1.56")
    row("curing_bals/014_Recovery_Used.lua", "Balance used: 1.0s.")
    gmcp.Char.Vitals.bal = "0"
    expect(math.floor(ataxia_recoveryLeft() * 100 + 0.5)).toBe(156)
    gmcp.Char.Vitals.eq = "1"
    expect(math.floor(ataxia_recoveryLeft() * 100 + 0.5)).toBe(100)
    now = now + 2.5
    expect(ataxia_recoveryLeft()).toBeNil()
  end)
end)

describe("what the party hears from us", function()
  it("a call that gives afflictions has the shape our allies use", function()
    offense()
    local call = magi.offense.partyCall
    expect(call("Ada: Resonance Air (asthma)")).toBe("Ada: asthma")
    expect(call("Ada: Resonance Fire (burning, burns:3)")).toBe("Ada: burning")
    expect(call("Ada: Resonance Earth (broken left leg)")).toBe("Ada: brokenleftleg")
    expect(call("Ada: Resonance Earth (cracked ribs)")).toBe("Ada: crackedribs")
    expect(call("Ada: Mudslide (slickness + prone)")).toBe("Ada: slickness prone")
  end)

  it("a call with any other word stays as it is", function()
    offense()
    for _, msg in ipairs({ "Ada: Meteorite Pure (shield stripped)", "Ada: Emanation Fire (burns 3/5)",
                           "Ada: Meteorite Flaming (shield stripped + burning)", "Ada: Shalestorm started" }) do
      expect(magi.offense.partyCall(msg)).toBe(msg)
    end
  end)

  it("the same call twice in 1.5 s goes out once", function()
    offense()
    magi.offense.ptRelay("Ada: Resonance Fire (burning, burns:2)")
    magi.offense.ptRelay("Ada: Scintilla ignition (burning, burns:3)")
    expect(count("pt Ada: burning")).toBe(1)
    now = now + 2
    magi.offense.ptRelay("Ada: Resonance Fire (burning, burns:4)")
    expect(count("pt Ada: burning")).toBe(2)
  end)

  it("a dehydrate is called once, and only ours", function()
    offense()
    row("general/021_Spell_Outcomes.lua", "Weaving the elements of fire and water, you attempt to rip the excess water from the body of Ada.")
    row("general/015_Dehydrate.lua", "The skin of Ada begins to dry and crack as she grows pale.")
    expect(#mock.sent_commands).toBe(1)
    expect(mock.sent_commands[1]).toBe("pt Ada: weariness nausea")
    now = now + 5
    row("general/015_Dehydrate.lua", "The skin of Ada begins to dry and crack as she grows pale.")
    expect(#mock.sent_commands).toBe(1)
    expect(gained.nausea).toBe(2)
  end)

  it("an ally's hamstring is recorded and not called; ours is called, and so is its end", function()
    offense()
    ataxia_tarAffTimed, ataxia_tarAffFaded = tarAffed, erAff
    ataxia_ourHamstringSeconds = function() return 15 end
    blademaster = nil
    row("striking/002_Hamstring.lua", "Ducking behind Ada, Antoninus strikes at Ada's hamstring with a rigid, practised grip.")
    row("striking/001_Hamstring_Fade.lua", "Ada seems able to move more freely all of a sudden.")
    expect(gained.hamstring).toBe(1)
    expect(erased.hamstring).toBe(1)
    expect(#mock.sent_commands).toBe(0)
    row("striking/002_Hamstring.lua", "Ducking behind Ada, you strike at Ada's hamstring with a rigid, practised grip.")
    row("striking/001_Hamstring_Fade.lua", "Ada seems able to move more freely all of a sudden.")
    expect(mock.sent_commands[1]).toBe("pt Ada: Hamstring")
    expect(mock.sent_commands[2]).toBe("pt Ada: Hamstring faded")
  end)

  it("an EPITOMISE of one of ours is no reason to switch targets", function()
    offense()
    local E = "703_Epitome.lua"
    local tail = " moves with the grace of the wind, his stance the epitome of perfection beneath the flurry of blows."
    row("party_targetting/007_Party_Friends.lua", '(Party): Aegoth says, "Staffcast: Ada."')
    row(E, "Aegoth" .. tail)
    expect(#mock.sent_commands).toBe(0)
    row(E, "Haeron" .. tail)
    expect(mock.sent_commands[1]).toBe("pt Haeron used EPITOMISE - weapon attacks miss for 9 seconds!")
    expect(#mock.sent_commands).toBe(1)
  end)

  it("an EPITOMISE ends on the game's row, and only for the one who used it", function()
    offense()
    ataxia_isClass = function(c) return c == "magi" end
    local E = "703_Epitome.lua"
    row(E, "Xylarys moves with the grace of the wind, his stance the epitome of perfection beneath the flurry of blows.")
    expect(boxes[1]).toBe("EPITOMISE - XYLARYS - weapons miss for 9 s, spells land")
    row(E, "Haeron no longer moves with such sublime alacrity.")
    expect(#boxes).toBe(1)
    row(E, "Xylarys no longer moves with such sublime alacrity.")
    expect(boxes[2]).toBe("EPITOMISE ENDED - XYLARYS")
    expect(ataxiaTemp.epitomiseTimer).toBeNil()
  end)
end)

describe("what the party tells us", function()
  local HEALTH = "party_targetting/006_Party_Health_Call.lua"

  it("the target's health call feeds destroy and stormhammer for 8 s; another person's does not", function()
    offense()
    expect(row(HEALTH, '(Party): Titonus says, "Ada: 41% (2351/5612)."')).toBe(true)
    expect(magi.offense.getTargetHP()).toBe(41)
    expect(ataxiaTemp.lastAssessWho).toBe("Ada")
    row(HEALTH, '(Party): Titonus says, "Haeron: 12% (700/5612)."')
    expect(magi.offense.getTargetHP()).toBe(41)
    now = now + 8.1
    expect(magi.offense.getTargetHP()).toBe(100)
  end)

  it("a health that came with no time counts, as before", function()
    offense()
    targetHealth = 30
    expect(magi.offense.getTargetHP()).toBe(30)
  end)

  it("a staffcast call is followed in its own queue, and never at one of us", function()
    offense()
    local CO = "party_targetting/005_Party_Magi_Coordination.lua"
    row(CO, '(Party): Aegoth says, "Staffcast: Boulden."')
    expect(mock.sent_commands[1]).toBe("queue addclear freestand staffcast horripilation at Boulden")
    row(CO, '(Party): Aegoth says, "Staffcast: Titonus."')
    expect(#mock.sent_commands).toBe(1)
  end)

  it("a Magi in the room who transfixes: we follow one of ours, not an enemy", function()
    offense()
    local TP = "general/010_Third_Party_Transfix.lua"
    row(TP, "With blinding speed, Haeron weaves a swirling pattern of fire and air.")
    expect(#mock.sent_commands).toBe(0)
    ataxia_noteFriend("Aegoth")
    row(TP, "With blinding speed, Aegoth weaves a swirling pattern of fire and air.")
    expect(mock.sent_commands[1]).toBe("queue addclear freestand staffcast horripilation at Ada")
  end)

  it("\"Hamstring faded\" takes the hamstring off, and adds nothing", function()
    offense()
    local over, added = {}, {}
    ataxia_isCalledAff = function(a) return a:lower() == "hamstring" end
    ataxia_tarAffFaded = function(a) over[#over + 1] = a end
    paAff = function(a) added[#added + 1] = a end
    target = "Grounde"
    -- kb/raw/logs/ours/2026-12-02_104923_Harkon.log 10:49:53.268: we sent it. An ally's client reads it like this.
    expect(row("426_Party_Afflictions.lua", '(Party): Leviticus says, "Grounde: Hamstring faded."')).toBe(true)
    expect(over[1]).toBe("hamstring")
    expect(#added).toBe(0)
    target = "Ada"
    row("426_Party_Afflictions.lua", '(Party): Leviticus says, "Grounde: Hamstring faded."')
    expect(#over).toBe(1)
  end)

  it("a called affliction that only time cures is taken, with its clock", function()
    offense()
    local clocked = {}
    dofile(LEVI .. "ataxia/017_Affliction_Management.lua")
    dofile(LEVI .. "ataxia/ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua")
    haveAff, tarAffed = function() return false end, function(a) gained[a] = (gained[a] or 0) + 1 end
    ataxia_tarAffTimed = function(a) clocked[a] = true end
    expect(ataxia_isCalledAff("ensorcelled")).toBe(true)
    expect(ataxia_isCalledAff("Blistered")).toBe(true)
    expect(ataxia_isCalledAff("run")).toBe(false)
    paAff("ensorcelled")
    paAff("curare")
    expect(clocked.ensorcelled).toBe(true)
    expect(gained.ensorcelled).toBeNil()
    expect(gained.paralysis).toBe(1)
  end)
end)

describe("somebody else breaks the shield", function()
  local BROKEN = "other_things_fading/010_Shield_Broken_By_Another.lua"
  -- kb/raw/logs/ours/2026-12-02_105932_Aegoth.log, then other logs in kb/raw/logs. In the last five rows the
  -- shield's owner is changed to Xylarys.
  for _, text in ipairs({
    "Makaeyla razes Xylarys's magical shield with Ancient Crescent.",
    "Agathon whirls a Hellforge Hammer above his head, before delivering a single terrible blow to Xylarys's magical shield.",
    "The shadow of Akri suddenly comes alive, leaping forward to hammer at the magical shield surrounding Xylarys in a",
    "The magical shield surrounding Xylarys suddenly shatters for no visible reason, flames spontaneously igniting upon her skin.",
    "The magical shield surrounding Xylarys is torn apart from within as the black cloud struggles free.",
    "Jakiro summons a blade of condensed air and shears cleanly through the magical shield surrounding Xylarys.",
    "A massive, translucent hammer rises out of Miriew's tattoo and smashes Xylarys's magical shield.",
  }) do
    it(text:sub(1, 50), function()
      offense()
      target = "Xylarys"
      local rows = TL.wrap(text, 118)
      expect(row(BROKEN, rows[1])).toBe(true)
      for i = 2, #rows do
        if nextRow then local fn = nextRow; nextRow = nil; line = rows[i]; fn() end
      end
      expect(erased.shield).toBe(1)
    end)
  end

  it("the name on the second row", function()
    offense()
    target = "Xylarys"
    -- Modelled on the hammer row above, with a longer name in front.
    local rows = TL.wrap("Sprucebruceling whirls a Hellforge Hammer above his head, before delivering a single terrible blow to Xylarys's magical shield.", 110)
    expect(rows[2]:sub(1, 7)).toBe("Xylarys")
    expect(row(BROKEN, rows[1])).toBe(true)
    expect(erased.shield).toBeNil()
    line = rows[2]
    nextRow()
    expect(erased.shield).toBe(1)
  end)

  it("another person's shield is not our target's", function()
    offense()
    row(BROKEN, "Makaeyla razes Xylarys's magical shield with Ancient Crescent.")
    expect(erased.shield).toBeNil()
  end)

  it("the flail's single, powerful blow takes the aura of rebounding, not the shield", function()
    target = "Crixos"
    -- kb/raw/logs/ours/2026-10-27_112717_Tabethys.log 11:27:58.037. All 8 rows of this blow in kb/raw/logs name
    -- the aura. Trigger 400 clears a shield too: an aura breaks only when no shield is in front of it.
    local text = "Valkyri swings a flail in a single, powerful blow at Crixos, shattering his aura of rebounding."
    row(BROKEN, text)
    expect(erased.shield).toBeNil()
    expect(row("400_Rebounding_Strip.lua", text)).toBe(true)
    expect((erased.rebounding or 0) >= 1).toBe(true)
  end)

  it("our meteorite found no shield: the row is read", function()
    offense()
    expect(row("general/024_Meteorite.lua", "You sense your arcane work unravel as no wards are found to shatter.")).toBe(true)
    expect(erased.shield).toBe(1)
  end)

  it("the cracking sound, as the game wraps it", function()
    offense()
    target = "Haeron"
    local text = "A violent cracking sound from the air in front of Haeron heralds his magical shield exploding into a shower of translucent shards."
    expect(row("misc/009_Raze.lua", TL.wrap(text, 118)[1])).toBe(true)
    expect(erased.shield).toBe(1)
  end)
end)

describe("a typed `t NAME`", function()
  local T = body(ALIAS .. "combat_aliases/002_Targeting.lua")
  local resets
  local function typed(name)
    matches = { "t " .. name, name }
    T()
  end
  local function setup()
    offense()
    resets = 0
    resetStatesV3 = function() resets = resets + 1 end
    for _, f in ipairs({ "setafflictionstackslevi", "targetresetafflictionslevi", "ataxia_resetTargetBals",
      "twohanded_resetFractures", "disableTimer", "killTrigger", "ataxiaNDB_Acquire", "ataxia_roundTargetChanged" }) do
      _G[f] = function() end
    end
    tempTrigger = function() return 1 end
    ataxia_isClass = function() return false end
    tAffs, tBals, lb, pariah, serpent, zgui, tar_upper, tar_lower = {}, {}, nil, nil, nil, nil, nil, nil
    gmcp.Char.Status.race = "Human"
  end

  it("the target we hold: the name goes to the party and the tracker stays", function()
    setup()
    typed("ada")
    expect(resets).toBe(0)
    expect(count("pt target: Ada")).toBe(1)
    expect(count("settarget Ada")).toBe(1)
    expect(target).toBe("Ada")
  end)

  it("typed again within 3 s it resets; after that it is a first time again", function()
    setup()
    typed("ada")
    now = now + 2
    typed("ada")
    expect(resets).toBe(1)
    typed("ada")
    now = now + 4
    typed("ada")
    expect(resets).toBe(1)
  end)

  it("the target we hold is not here: a full reset, as before", function()
    setup()
    targetIshere = false
    typed("ada")
    expect(resets).toBe(1)
  end)

  it("another name switches", function()
    setup()
    typed("haeron")
    expect(target).toBe("Haeron")
    expect(resets).toBe(1)
  end)

  it("somebody who was in our group, spoke in our party or is an ally: a box, and nothing is sent", function()
    for _, who in ipairs({ "harkon", "aegoth", "titonus" }) do
      setup()
      row("party_targetting/007_Party_Friends.lua", "Harkon has left the group.")
      row("party_targetting/007_Party_Friends.lua", '(Party): Aegoth says, "Staffcast: Ada."')
      typed(who)
      expect(target).toBe("Ada")
      expect(#mock.sent_commands).toBe(0)
      expect(#boxes).toBe(1)
      now = now + 1
      typed(who)
      expect(target:lower()).toBe(who)
    end
  end)

  it("a leader's call is no typing error", function()
    setup()
    ataxia_noteFriend("Harkon")
    partyleader = "Antoninus"
    expandAlias = function(a) typed(a:match("^t (.+)$")) end
    row("party_targetting/002_Party_Targeting.lua", '(Party): Antoninus says, "Target: Harkon."')
    expect(target).toBe("Harkon")
    expect(ataxiaTemp.leaderCall).toBeNil()
  end)

  it("a denizen id, and the basher, pass", function()
    setup()
    expect(ataxia_typedTarget("78823")).toBe("switch")
    ataxiaBasher.enabled = true
    expect(ataxia_typedTarget("Ada")).toBe("switch")
  end)
end)

describe("a death and a tree name the right person", function()
  local function setup()
    offense()
    resetStatesV3, ataxia_resetTargetBals, twohanded_resetFractures = function() end, function() end, function() end
    ataxia_paused = function() return false end
    ataxia_isClass = function() return false end
    expandAlias, shikudo, tAffs = function() end, nil, { rebounding = true }
  end

  it("an ally's death leaves our target's health and rebounding alone; our target's clears them", function()
    setup()
    php, targetHealth = 41, 41
    row("401_Target_Has_Died.lua", "Antoninus has been slain by Grounde.")
    expect(targetHealth).toBe(41)
    expect(tAffs.rebounding).toBe(true)
    row("401_Target_Has_Died.lua", "Ada has been slain by Titonus.")
    expect(targetHealth).toBe(100)
    expect(tAffs.rebounding).toBe(false)
  end)

  it("a denizen's death still resets, as it did", function()
    setup()
    target, php = "78823", 41
    row("401_Target_Has_Died.lua", "You have slain Kushy.")
    expect(php).toBe(100)
  end)

  it("the tree countdown names the one who treed, after a switch too", function()
    setup()
    tBals = { tree = true, timers = {} }
    onTargetTreeV3, affConfigV3, passiveFailsafe = nil, nil, nil
    tSingleRandom = function() end
    selectString, fg, resetFormat = function() end, function() end, function() end
    treeTimer0, treeTimer4, treeTimer9, treeTimer = nil, nil, nil, nil
    row("389_Tree(U).lua", "Ada touches a tree of life tattoo.")
    target = "Haeron"
    echoes = {}
    mock.fire_timers()
    local said = table.concat(echoes, "\n")
    expect(said:find("Ada", 1, true) ~= nil).toBe(true)
    expect(said:find("Haeron", 1, true)).toBeNil()
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
table.contains = tableContains
if not ok then error(err, 0) end
