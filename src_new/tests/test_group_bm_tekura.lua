--- test_group_bm_tekura.lua -- the group rounds on `sr` for Blademaster and Tekura (2026-12-08)
--
-- The maintainer asked for a group offence on `sr` for every class, "using logic to damage them out or lock
-- them". Our group deaths were burst damage and no lock kill is in our group logs (kb/mechanics/foundations.md,
-- "Limits"). So:
--   Blademaster `sr` (bmsr, mode groupdmg): leg prep with hamstring then paralysis, the bmd leg break with
--     KNEES, then the bmbs finisher (impale ... brokenstar). It ran the solo bmd until then.
--   Tekura `sr` and `srd` (tekura6.dispatch.runGroup): KAI ENFEEBLE on a prone target, KAI CRIPPLE, else the
--     zz combo round. Both refused a Tekura monk until then.
-- `zz` for both classes runs what it ran before. The REAL scripts, alias bodies and trigger patterns and bodies
-- run here. Every global this file changes is restored at the end (one shared Lua state).

require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains

local now = 5000
getEpoch = function() return now end
local sent, echoed, marked = {}, {}, {}
send = function(cmd) sent[#sent + 1] = cmd end
cecho = function(s) echoed[#echoed + 1] = tostring(s) end
ataxiaEcho = function(s) echoed[#echoed + 1] = tostring(s) end
tempTimer = function() return 1 end
-- The temp triggers 005 makes (blademaster.registerDamageTriggers), so a test can fire one with its real pattern.
local TEMP = {}
tempRegexTrigger = function(pat, fn) TEMP[#TEMP + 1] = { pat = pat, fn = fn }; return #TEMP end
tempAlias = function() return 1 end
killTrigger, killTimer, killAlias = function() end, function() end, function() end
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end
table.contains = table.contains or function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end

-- The target's afflictions: haveAff (Blademaster) and tAffs (Tekura with V3 off) both read HELD.
local HELD = {}
haveAff = function(a) return HELD[a] and true or false end

ataxia = { settings = { separator = ";" }, vitals = {}, afflictions = {}, playersHere = { "Bob", "Ada" } }
ataxiaTemp = {}
tAffs = HELD
lb = {}
target = "Bob"
gmcp = { Char = { Vitals = { bal = "1", eq = "1", charstats = {} }, Status = { class = "Blademaster" } } }

local LS = "src_new/scripts/levi_ataxia/levi/levi_scripts/"
for _, f in ipairs({ LS .. "blademaster/005_CC_BM_Ice.lua", "src_new/scripts/levi_ataxia/levi/ataxia/monk/004_Kai_And_Kata.lua",
  LS .. "tekura/002_Tekura_6Limb_Offense.lua", LS .. "shikudo/013_Shikudo_Group_Damage.lua" }) do
  local ok, err = pcall(dofile, f)
  if not ok then error("failed to load " .. f .. ": " .. tostring(err)) end
end

local A = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end
local function body(p) return assert((loadstring or load)(read(p):match("%]%]%-%-\r?\n(.*)$"), "=" .. p)) end
local function has(s, part) return s ~= nil and tostring(s):find(part, 1, true) ~= nil end
local function sr() body(A .. "154_Group_(All_Classes).lua")() end
local function zz() body(A .. "152_First_Attack_(All_Classes).lua")() end
local function srd() body(A .. "shikudo/009_Group_Damage.lua")() end
local function allEchoed() return table.concat(echoed, "\n") end

-- These belong to other files and would change the rounds here if another test left them behind.
combatQueue, ataxia_needLockBreak, reboundHold, affConfigV3, tekura, tparrying = nil, nil, nil, nil, nil, nil
-- blademaster.retryTick reads our balances and afflictions: both up, none.
canBals = function() return true end
affed = function() return false end
ataxia_isClass = function(c) return tostring(c):lower() == tostring(gmcp.Char.Status.class):lower() end
ataxia_pvpPress, ataxia_pvpRoute, ataxia_pvpRefuse, ataxia_pvpEnd = nil, nil, nil, nil

local function reset(class)
  now = now + 100
  sent, echoed, marked = {}, {}, {}
  for k in pairs(HELD) do HELD[k] = nil end
  tAffs = HELD
  target = "Bob"
  engaged = true
  partyrelay = nil
  tmounted = nil
  ataxiaTemp = {}
  ataxia.afflictions = {}
  ataxia.playersHere = { "Bob", "Ada" }
  ataxia.vitals = {}
  gmcp.Char.Status.class = class or "Blademaster"
end

-- ---------------------------------------------------------------------------------------------------
-- BLADEMASTER
-- ---------------------------------------------------------------------------------------------------
local Q = "queue addclear freestand "

local function bmWorld(ll, rl)
  reset("Blademaster")
  lb = { Bob = { hits = { ["left leg"] = ll or 10, ["right leg"] = rl or 20 } } }
  local st = blademaster.state
  st.mode, st.attackInFlight, st.lastTarget, st.lastManualAt = "double", false, "Bob", nil
  st.lastHamstringTime, st.lastHamstringSeconds, st.lastEchoTime = 0, nil, nil
  blademaster.resetBrokenstarState()
end
-- A round from a fresh balance: the press, then what went out.
local function press(key)
  blademaster.state.attackInFlight = false
  key()
  return sent[#sent]
end

describe("Blademaster sr: the group round (bmsr, mode groupdmg)", function()
  it("sr runs bmsr: hamstring on the leg prep, the lower leg, lightning", function()
    bmWorld()
    expect(press(sr)).toBe(Q .. "infuse lightning;legslash Bob left hamstring;assess Bob")
    expect(blademaster.state.mode).toBe("groupdmg")
    expect(blademaster.state.lastManualAt ~= nil).toBeTrue()   -- the retry window is the bmd one
  end)

  it("hamstring holds: paralysis (neck), and neck again while paralysis holds", function()
    bmWorld()
    HELD.hamstring = true
    blademaster.onHamstringApplied(15)
    expect(press(sr)).toBe(Q .. "infuse lightning;legslash Bob left neck;assess Bob")
    HELD.paralysis = true
    expect(press(sr)).toBe(Q .. "infuse lightning;legslash Bob left neck;assess Bob")
  end)

  it("our hamstring timed out: hamstring again although the tracker still holds it", function()
    bmWorld()
    HELD.hamstring = true
    blademaster.onHamstringApplied(15)
    blademaster.state.lastHamstringTime = os.time() - 16
    expect(has(press(sr), "hamstring")).toBeTrue()
  end)

  it("the legs prepped: ice, legslash and KNEES (the bmd leg break)", function()
    bmWorld(92, 91)
    expect(press(sr)).toBe(Q .. "infuse ice;legslash Bob left knees;assess Bob")
  end)

  it("prone (by anyone): IMPALE, then IMPALESLASH, BLADETWIST, WITHDRAW, BROKENSTAR", function()
    bmWorld(40, 40)
    HELD.prone = true
    expect(press(sr)).toBe(Q .. "impale Bob;assess Bob")
    blademaster.onImpaleSuccess()
    expect(press(sr)).toBe(Q .. "impaleslash Bob;assess Bob")
    blademaster.onImpaleslashSuccess()
    expect(press(sr)).toBe(Q .. "bladetwist;assess Bob")
    blademaster.state.bladetwistCount = 2
    expect(press(sr)).toBe(Q .. "bladetwist;discern Bob")
    blademaster.onBleedingReady()
    expect(press(sr)).toBe(Q .. "withdraw blade;assess Bob")
    blademaster.onWithdrawSuccess()
    expect(press(sr)).toBe(Q .. "brokenstar Bob;assess Bob")
  end)

  it("both legs broken and standing: IMPALE too (the bmbs rule)", function()
    bmWorld(100, 105)
    expect(press(sr)).toBe(Q .. "impale Bob;assess Bob")
  end)

  it("a shield: RAZE with the leg-phase strike", function()
    bmWorld()
    HELD.shield = true
    expect(press(sr)).toBe(Q .. "raze Bob hamstring;assess Bob")
  end)

  it("a parried leg with 25 shin: AIRFIST", function()
    bmWorld()
    ataxiaTemp.parriedLimb = "left leg"
    gmcp.Char.Vitals.charstats = { "Shin: 40" }
    expect(press(sr)).toBe(Q .. "airfist Bob;assess Bob")
    gmcp.Char.Vitals.charstats = {}
  end)

  it("the retry keeps the group round, and a new target starts the finisher over", function()
    bmWorld(40, 40)
    HELD.prone = true
    press(sr)
    blademaster.onImpaleSuccess()
    blademaster.state.attackInFlight = false
    blademaster.retryTick()
    expect(sent[#sent]).toBe(Q .. "impaleslash Bob;assess Bob")
    target = "Ada"
    lb.Ada = { hits = {} }
    HELD.prone = nil
    expect(press(sr)).toBe(Q .. "infuse lightning;legslash Ada left hamstring;assess Ada")
  end)

  it("zz after sr runs bmd as before: prone is the mangle, not the impale; no mode-flap note between them", function()
    bmWorld(40, 40)
    press(sr)
    echoed = {}
    HELD.prone = true
    expect(press(zz)).toBe(Q .. "infuse ice;legslash Bob right sternum;assess Bob")
    expect(blademaster.state.mode).toBe("double")
    expect(has(allEchoed(), "with prep on the board")).toBeFalse()
    bmdq()                                         -- the arms: that switch still says it
    expect(has(allEchoed(), "with prep on the board")).toBeTrue()
  end)

  it("sr with the script not loaded: a reason, nothing sent", function()
    bmWorld()
    local saved = bmsr
    bmsr = nil
    sr()
    bmsr = saved
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "Blademaster script (blademaster/005) is not loaded")).toBeTrue()
  end)
end)

describe("Blademaster: bmbs keeps its own rounds (the finisher is shared now)", function()
  it("upper prep, then the finisher phases", function()
    bmWorld(10, 20)
    lb.Bob.hits.torso, lb.Bob.hits.head = 10, 20
    local r = press(bmbs)
    expect(has(r, "centreslash Bob up hamstring;assess Bob")).toBeTrue()
    blademaster.onImpaleSuccess()
    expect(press(bmbs)).toBe(Q .. "impaleslash Bob;assess Bob")
    blademaster.onImpaleslashSuccess()
    blademaster.state.bladetwistCount = 3
    expect(press(bmbs)).toBe(Q .. "bladetwist;discern Bob")
    HELD.rebounding = true
    expect(press(bmbs)).toBe(Q .. "raze Bob;assess Bob")
  end)
end)

describe("Blademaster: the party hears our knees and our impale", function()
  local PRONE, IMPALE = TRIG .. "429_Proned.lua", TRIG .. "552_Impaled_1.lua"
  local function fire(path, text)
    line, matches = text, TL.captures(TL.patterns(path), text)
    expect(matches ~= nil).toBeTrue()
    body(path)()
  end
  local function trigWorld()
    bmWorld()
    isTargeted = function(who) return type(who) == "string" and who:lower() == target:lower() end
    erAff, selectString, setBold, fg, bg, resetFormat, deselect = function() end, function() end, function() end,
      function() end, function() end, function() end, function() end
    disableTimer, confirmAffV2 = function() end, function() end
    tarAffed = function(a) marked[#marked + 1] = a end
    ataxia_isClass = function() return false end
    ataxia_partyCallAllowed = function() return true, "pvp" end
  end
  local KNEE = "Sweeping out with a blade hand, you strike at the back of Bob's knee."

  it("429: our knee strike on our target, party relay on: pt Bob: prone", function()
    trigWorld(); partyrelay = true
    fire(PRONE, KNEE)
    expect(marked[1]).toBe("prone")
    expect(sent[#sent]).toBe("pt Bob: prone")
  end)

  it("429: party relay off, or calls not allowed: prone marked, no party line", function()
    trigWorld()
    fire(PRONE, KNEE)
    expect(#sent).toBe(0)
    partyrelay = true
    ataxia_partyCallAllowed = function() return false, "pve party calls are off" end
    fire(PRONE, KNEE)
    expect(#sent).toBe(0)
    expect(marked[1]).toBe("prone")
  end)

  it("429: the mount flag up (KNEES pulls a rider off, CONFLICTS #59): no party line, and a reason", function()
    trigWorld(); partyrelay = true
    tmounted = true
    fire(PRONE, KNEE)
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "pt Bob: prone not called -- the mount flag is up for them")).toBeTrue()
    -- 265 recorded this target (or a part of the name) as the rider: the same
    echoed = {}
    ataxiaTemp.mountedWho = "Bo"
    fire(PRONE, KNEE)
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "prone not called")).toBeTrue()
  end)

  it("429: a mount flag left from an earlier target's rider does not stop the call", function()
    trigWorld(); partyrelay = true
    tmounted, ataxiaTemp.mountedWho = true, "Ada"
    fire(PRONE, KNEE)
    expect(sent[#sent]).toBe("pt Bob: prone")
  end)

  it("429 and 552: in aeon, no party line, and each says why", function()
    trigWorld(); partyrelay = true
    ataxia.afflictions.aeon = true
    fire(PRONE, KNEE)
    fire(IMPALE, "You draw your blade back and plunge it deep into the body of Bob impaling him to the hilt.")
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "pt Bob: prone not called -- we are in aeon.")).toBeTrue()
    expect(has(allEchoed(), "pt Bob: impaled not called -- we are in aeon.")).toBeTrue()
    expect(marked[1]).toBe("prone")
  end)

  it("429: a mount of Kai (a player here) does not hold the call on Kaiden", function()
    trigWorld(); partyrelay = true
    target = "Kaiden"
    ataxia.playersHere = { "Kai", "Kaiden" }
    tmounted, ataxiaTemp.mountedWho = true, "Kai"
    fire(PRONE, "Sweeping out with a blade hand, you strike at the back of Kaiden's knee.")
    expect(sent[#sent]).toBe("pt Kaiden: prone")
  end)

  it("discern under 700 (the real trigger 007) clears the finisher's bleed, also when tAffs.bleed reads higher", function()
    trigWorld()
    blademaster.state.bleedingReady = true
    tAffs.bleed = 800
    fire(TRIG .. "discern_levels/007_500-599_Bleeding.lua", "You observe great gouts of blood spurting from Bob's many wounds.")
    expect(blademaster.state.bleedingReady).toBeFalse()
    expect(blademaster.state.targetBleeding).toBe(550)
    fire(TRIG .. "discern_levels/009_700-799_Bleeding.lua", "You observe heavy torrents of lifeblood spilling from Bob's near-fatal wounds.")
    expect(blademaster.state.bleedingReady).toBeTrue()
    fire(TRIG .. "discern_levels/001_0_Bleeding.lua", "You observe that Bob is not bleeding at all.")
    expect(blademaster.state.bleedingReady).toBeFalse()
    expect(blademaster.state.targetBleeding).toBe(0)
  end)
  it("discern of a bystander (any of 001-011) leaves our target's bleedingReady and reading alone", function()
    trigWorld()
    local D = TRIG .. "discern_levels/"
    local lines = {
      ["001_0_Bleeding.lua"] = "You observe that Ada is not bleeding at all.",
      ["002_1-99_Bleeding.lua"] = "You observe a small amount of blood trickling from minor wounds on Ada's body.",
      ["007_500-599_Bleeding.lua"] = "You observe great gouts of blood spurting from Ada's many wounds.",
      ["008_600-699_Bleeding.lua"] = "You observe that the wounds of Ada are bleeding most severely.",
      ["009_700-799_Bleeding.lua"] = "You observe heavy torrents of lifeblood spilling from Ada's near-fatal wounds.",
      ["010_800-899_Bleeding.lua"] = "You observe great rivers of blood running from the open wounds of Ada.",
      ["011_900+_Bleeding.lua"] = "You observe that Ada will shortly bleed to death.",
    }
    for f, text in pairs(lines) do
      blademaster.state.bleedingReady, blademaster.state.targetBleeding = true, 800
      tAffs.bleed = 800
      fire(D .. f, text)
      expect(blademaster.state.bleedingReady).toBeTrue()
      expect(blademaster.state.targetBleeding).toBe(800)
    end
    -- and our target's own reading still updates it
    fire(D .. "007_500-599_Bleeding.lua", "You observe great gouts of blood spurting from Bob's many wounds.")
    expect(blademaster.state.bleedingReady).toBeFalse()
  end)


  it("005 makes no temp trigger on our own [N] cecho (it never fired)", function()
    trigWorld()
    TEMP = {}
    blademaster.registerDamageTriggers()
    for _, t in ipairs(TEMP) do expect(has(t.pat, "You observe .+")).toBeFalse() end
  end)

  it("552: party relay off, calls not allowed, or another's victim: no party line", function()
    trigWorld()
    local IMP = "You draw your blade back and plunge it deep into the body of Bob impaling him to the hilt."
    fire(IMPALE, IMP)
    expect(#sent).toBe(0)
    partyrelay = true
    ataxia_partyCallAllowed = function() return false, "pve party calls are off" end
    fire(IMPALE, IMP)
    expect(#sent).toBe(0)
    ataxia_partyCallAllowed = function() return true, "pvp" end
    fire(IMPALE, "You draw your blade back and plunge it deep into the body of Ada impaling her to the hilt.")
    expect(#sent).toBe(0)
  end)

  it("005's writhe trigger: only our target writhing free clears our impale", function()
    trigWorld()
    TEMP = {}
    blademaster.registerDamageTriggers()
    local w
    for _, t in ipairs(TEMP) do if has(t.pat, "manages to writhe") then w = t end end
    expect(w ~= nil).toBeTrue()
    -- TL takes ^-anchored patterns: "^.* " before an unanchored one keeps PCRE's leftmost name capture.
    local function writhe(text)
      matches = TL.captures({ { pat = "^.* " .. w.pat, type = 1 } }, text)
      expect(matches ~= nil).toBeTrue()
      w.fn()
    end
    blademaster.state.isImpaled = true
    writhe("With a look of agony on her face, Ada manages to writhe herself free of the weapon which impaled her.")
    expect(blademaster.state.isImpaled).toBeTrue()
    -- the captured line (kb/raw/logs/ours/2026-11-03_081532_Tabethys.log:1668), as our target
    target = "Tabethys"
    writhe("With a look of agony on her face, Tabethys manages to writhe herself free of the weapon which impaled her.")
    expect(blademaster.state.isImpaled).toBeFalse()
  end)

  it("the finisher's bleed follows the reading: under 700 it is not ready any more", function()
    bmWorld()
    blademaster.onBleedingUpdate(750)
    expect(blademaster.state.bleedingReady).toBeTrue()
    blademaster.onBleedingUpdate(520)
    expect(blademaster.state.bleedingReady).toBeFalse()
    expect(blademaster.state.targetBleeding).toBe(520)
  end)

  it("401: our target's death resets the finisher, so a rematch does not start at BROKENSTAR", function()
    trigWorld()
    resetStatesV3, ataxia_resetTargetBals, twohanded_resetFractures = function() end, function() end, function() end
    ataxia_paused = function() return false end
    ataxia.defences = {}
    local savedExpand = expandAlias
    expandAlias = function() end
    local st = blademaster.state
    st.isImpaled, st.bleedingReady, st.withdrawDone, st.bladetwistCount = true, true, true, 2
    fire(TRIG .. "401_Target_Has_Died.lua", "Ada has been slain by Titonus.")
    expect(st.bleedingReady).toBeTrue()
    fire(TRIG .. "401_Target_Has_Died.lua", "Bob has been slain by Titonus.")
    expandAlias = savedExpand
    expect(st.isImpaled).toBeFalse()
    expect(st.bleedingReady).toBeFalse()
    expect(st.bladetwistCount).toBe(0)
  end)

  it("429: not our target, or another prone line of the trigger: no party line", function()
    trigWorld(); partyrelay = true
    fire(PRONE, "Sweeping out with a blade hand, you strike at the back of Ada's knee.")
    expect(#sent).toBe(0)
    expect(#marked).toBe(0)
    fire(PRONE, "A gust of wind strikes Bob, throwing him to the ground.")
    expect(marked[1]).toBe("prone")
    expect(#sent).toBe(0)
  end)

  it("552: our impale of our target, party relay on: pt Bob: impaled, and the finisher hears it", function()
    trigWorld(); partyrelay = true
    fire(IMPALE, "You draw your blade back and plunge it deep into the body of Bob impaling him to the hilt.")
    expect(sent[#sent]).toBe("pt Bob: impaled")
    expect(blademaster.state.isImpaled).toBeTrue()
  end)

  it("552: the refusal row names nobody: no party line", function()
    trigWorld(); partyrelay = true
    fire(IMPALE, "You cannot do that while your weapon remains deep in your victim's gut.")
    expect(has(table.concat(sent, "|"), "pt ")).toBeFalse()
  end)
end)

-- ---------------------------------------------------------------------------------------------------
-- TEKURA
-- ---------------------------------------------------------------------------------------------------
local TQ = "queue addclear free "
-- What zz sent on main before the group round (tekura/002 at v4.7.640), prone and standing, 90 kai, all limbs at 30%.
local ZZ_PRONE = "queue addclear free unwield all;dismount;combo Bob snk right spp right spp left"
local ZZ_STANDING = ZZ_PRONE   -- the prep round at 30% on every limb is the same standing or prone

local function tkWorld(kai)
  reset("Monk")
  ataxia.vitals = { stance = "Scorpion", kai = kai }
  if kai then ataxiaTemp.kaiAt = now end
  local hits = {}
  for _, l in ipairs(tekura6.ALL_LIMBS) do hits[l] = 30 end
  lb = { Bob = { hits = hits }, Ada = { hits = hits } }
  tekura6.state.lastTarget, tekura6.state.attackInFlight, tekura6.state.groupKai = "Bob", false, {}
  tekura6.state.groupKaiSent = nil
  tekura6.config.kaiMode = "cripple"
  tekura6.config.groupCripple, tekura6.config.groupEnfeeble = true, true
end
local function tkPress(key) key(); return sent[#sent] end

describe("Tekura sr and srd: the group round (tekura6.dispatch.runGroup)", function()
  it("no kai read: the zz combo round, the same line zz sends, kaiMode surge", function()
    tkWorld(nil)
    HELD.prone = true
    local group = tkPress(sr)
    expect(tekura6.config.kaiMode).toBe("surge")
    expect(has(group, TQ .. "unwield all;dismount;combo Bob ")).toBeTrue()
    tkWorld(nil)
    HELD.prone = true
    expect(tkPress(zz)).toBe(group)
  end)

  it("prone and 70 kai: KAI ENFEEBLE; a second press before the answer sends the SAME ability, not cripple", function()
    tkWorld(70)
    HELD.prone = true
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble Bob")
    now = now + 1
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble Bob")
    expect(has(table.concat(sent, "|"), "cripple")).toBeFalse()
    expect(tekura6.state.groupKai.enfeeble).toBeNil()   -- no gap before the answer
  end)

  it("unanswered: the target stood up before the answer, the press still sends the queued enfeeble, not cripple", function()
    tkWorld(70)
    HELD.prone = true
    tkPress(sr)
    HELD.prone = nil
    now = now + 1
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble Bob")
  end)

  -- The enfeeble line (trigger mnemosyne/080) with its real patterns and body.
  local ENF = TRIG .. "mnemosyne/080_Spirit_Rend_Confirmed.lua"
  local function enfeebleLine(who)
    selectString, fg, setBold, deselect, resetFormat = function() end, function() end, function() end,
      function() end, function() end
    line = "You violently propel your kai energy at " .. who .. ", enfeebling him."
    matches = TL.captures(TL.patterns(ENF), line)
    expect(matches ~= nil).toBeTrue()
    body(ENF)()
  end

  it("the enfeeble line answers it: the gap starts at the line, not at our send; then KAI CRIPPLE", function()
    tkWorld(70)
    HELD.prone = true
    tkPress(sr)
    now = now + 3
    enfeebleLine("Ada")                                        -- another monk's victim: not our answer
    expect(tekura6.state.groupKaiSent ~= nil).toBeTrue()
    enfeebleLine("Bob")
    expect(tekura6.state.groupKaiSent).toBeNil()
    expect(tekura6.state.groupKai.enfeeble.at).toBe(now)
    -- groupKaiGap after the SEND, but not after the line: still in the gap, so the cripple
    now = now + tekura6.config.groupKaiGap - 3
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
  end)

  it("the gap: groupKaiGap seconds after the answer the enfeeble goes again", function()
    tkWorld(70)
    HELD.prone = true
    tkPress(sr)
    enfeebleLine("Bob")
    now = now + tekura6.config.groupKaiGap
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble Bob")
  end)

  it("a fallen kai reading answers it (no cripple line is captured); then the combo", function()
    tkWorld(50)
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
    now = now + 1
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
    ataxia.vitals.kai = 9
    now = now + 1
    expect(has(tkPress(sr), "combo Bob")).toBeTrue()
    expect(tekura6.state.groupKai.cripple.at).toBe(now)
    expect(tekura6.state.groupKaiSent).toBeNil()
  end)

  it("no answer in groupKaiAnswer seconds: eaten or refused, the gap starts then and the other ability goes", function()
    tkWorld(70)
    HELD.prone = true
    tkPress(sr)
    now = now + tekura6.config.groupKaiAnswer
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
    expect(tekura6.state.groupKai.enfeeble.at).toBe(now)
  end)

  it("a denizen number as target throws nothing", function()
    tkWorld(70)
    HELD.prone = true
    target = 12345
    ataxia.playersHere = nil
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble 12345")
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble 12345")
    ataxia.playersHere = { "Bob" }
    sent = {}
    sr()
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "12345 is not here, nothing sent")).toBeTrue()
  end)

  it("prone and 50 kai: KAI CRIPPLE keeps them down", function()
    tkWorld(50)
    HELD.prone = true
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
  end)

  it("standing and 70 kai: no enfeeble (a quarter standing), KAI CRIPPLE", function()
    tkWorld(70)
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
  end)

  it("standing, 40 kai: the combo; groupCripple off: the combo", function()
    tkWorld(40)
    expect(has(tkPress(sr), "combo Bob")).toBeTrue()
    tkWorld(70)
    tekura6.config.groupCripple = false
    expect(has(tkPress(sr), "combo Bob")).toBeTrue()
  end)

  it("a shield: the combo round razes it, no kai", function()
    tkWorld(90)
    HELD.prone, HELD.shield = true, true
    expect(has(tkPress(sr), "combo Bob rhk")).toBeTrue()
  end)

  it("the target not here: nothing sent, a reason, and no gap stamped (the next press sends the enfeeble)", function()
    tkWorld(70)
    HELD.prone = true
    ataxia.playersHere = { "Ada" }
    sr()
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "group: Bob is not here, nothing sent")).toBeTrue()
    ataxia.playersHere = { "Bob", "Ada" }
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble Bob")
  end)

  it("a new target: its own enfeeble at once", function()
    tkWorld(90)
    HELD.prone = true
    tkPress(sr)
    target = "Ada"
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble Ada")
  end)

  it("no target, aeon: a reason, nothing sent", function()
    tkWorld(70)
    target = ""
    sr()
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "No target set")).toBeTrue()
    tkWorld(70)
    ataxia.afflictions.aeon = true
    sr()
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "AEON")).toBeTrue()
  end)

  it("srd on a Tekura monk runs the same group round", function()
    tkWorld(70)
    HELD.prone = true
    expect(tkPress(srd)).toBe(TQ .. "kai enfeeble Bob")
  end)

  it("sr and srd with a Tekura stance and no Tekura script: a reason each, nothing sent", function()
    tkWorld(70)
    local saved = tekura6.dispatch.runGroup
    tekura6.dispatch.runGroup = nil
    sr()
    srd()
    tekura6.dispatch.runGroup = saved
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "sr: Tekura stance read, and the Tekura script (tekura/002) is not loaded")).toBeTrue()
    expect(has(allEchoed(), "srd: Tekura stance read, and the Tekura script (tekura/002) is not loaded")).toBeTrue()
  end)

  it("a Tekura monk with a stale saved Shikudo form: sr and srd run the Tekura group round (zz's test)", function()
    tkWorld(70)
    HELD.prone = true
    ataxia.vitals.form = "Tiger"
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble Bob")
    tkWorld(70)
    HELD.prone = true
    ataxia.vitals.form = "Tiger"
    expect(tkPress(srd)).toBe(TQ .. "kai enfeeble Bob")
  end)

  it("a Shikudo monk before the charstats (no stance, no form): sr and srd send nothing (no unwield) and say why", function()
    tkWorld(70)
    HELD.prone = true
    ataxia.vitals.stance = nil
    sr()
    srd()
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "sr: no Tekura stance and no Shikudo form read yet")).toBeTrue()
    expect(has(allEchoed(), "srd: no Tekura stance and no Shikudo form read yet")).toBeTrue()
  end)

  it("zz on a Tekura monk never sends kai, prone or not", function()
    tkWorld(90)
    HELD.prone = true
    local z = tkPress(zz)
    expect(has(z, "kai ")).toBeFalse()
    expect(has(z, "combo Bob")).toBeTrue()
  end)

  it("a send that replaces the queue ends the wait: the raze, zz, and our target's death (401)", function()
    tkWorld(70)
    HELD.prone = true
    tkPress(sr)
    HELD.shield = true
    expect(has(tkPress(sr), "combo Bob rhk")).toBeTrue()
    expect(tekura6.state.groupKaiSent).toBeNil()
    tkWorld(70)
    HELD.prone = true
    tkPress(sr)
    tkPress(zz)
    expect(tekura6.state.groupKaiSent).toBeNil()
    tkWorld(70)
    HELD.prone = true
    tkPress(sr)
    isTargeted = function(w) return type(w) == "string" and w:lower() == tostring(target):lower() end
    resetStatesV3, ataxia_resetTargetBals, twohanded_resetFractures = function() end, function() end, function() end
    ataxia_paused = function() return false end
    ataxia_isClass = function() return false end
    ataxia.defences = {}
    local savedExpand = expandAlias
    expandAlias = function() end
    line = "Bob has been slain by Ada."
    matches = TL.captures(TL.patterns(TRIG .. "401_Target_Has_Died.lua"), line)
    body(TRIG .. "401_Target_Has_Died.lua")()
    expandAlias = savedExpand
    expect(tekura6.state.groupKaiSent).toBeNil()
  end)

  it("another kai spend (kai heal, 21) is not the answer: the cripple goes again", function()
    tkWorld(70)
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
    ataxia.vitals.kai = 49
    now = now + 1
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
    expect(tekura6.state.groupKai.cripple).toBeNil()
  end)

  it("kai gained before the ability fired does not hide the drop: counted from the highest reading", function()
    tkWorld(41)
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
    ataxia.vitals.kai = 60
    now = now + 1
    expect(tkPress(sr)).toBe(TQ .. "kai cripple Bob")
    ataxia.vitals.kai = 19
    now = now + 1
    expect(has(tkPress(sr), "combo Bob")).toBeTrue()
    expect(tekura6.state.groupKai.cripple.at).toBe(now)
  end)

  it("a target switch after a landed cripple: the drop is read first, and the old target keeps its gap", function()
    tkWorld(50)
    tkPress(sr)
    target = "Ada"
    ataxia.vitals.kai = 9
    now = now + 1
    tkPress(sr)
    expect(tekura6.state.groupKai.cripple.who).toBe("bob")
    target = "Bob"
    ataxia.vitals.kai = 50
    expect(has(tkPress(sr), "combo Bob")).toBeTrue()
  end)

  it("a part of a name as target: the enfeeble line with the whole name answers it", function()
    tkWorld(70)
    HELD.prone = true
    ataxia.playersHere = nil
    target = "Bo"
    expect(tkPress(sr)).toBe(TQ .. "kai enfeeble Bo")
    enfeebleLine("Bob")
    expect(tekura6.state.groupKaiSent).toBeNil()
    expect(tekura6.state.groupKai.enfeeble ~= nil).toBeTrue()
  end)

  it("charstats read and no stance, no form: sr and srd say to take a stance; a saved false before them does not", function()
    tkWorld(70)
    ataxia.vitals.stance = false
    sr()
    srd()
    expect(#sent).toBe(0)
    expect(has(allEchoed(), "sr: no Tekura stance and no Shikudo form in the charstats -- take a Tekura stance")).toBeTrue()
    expect(has(allEchoed(), "srd: no Tekura stance and no Shikudo form in the charstats -- take a Tekura stance")).toBeTrue()
    tkWorld(nil)
    ataxia.vitals.stance = false
    sr()
    expect(has(allEchoed(), "sr: no Tekura stance and no Shikudo form read yet")).toBeTrue()
  end)

  it("zz on a Tekura monk: the bytes it sent before the group round", function()
    tkWorld(90)
    HELD.prone = true
    expect(tkPress(zz)).toBe(ZZ_PRONE)
    tkWorld(90)
    expect(tkPress(zz)).toBe(ZZ_STANDING)
  end)
end)

-- Restore every global this file changed or made.
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do
  if _G[k] ~= v then _G[k] = v end
end
table.contains = tableContains
