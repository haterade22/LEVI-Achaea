--[[mudlet
type: script
name: Kill Alarms
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Algedonic Defense 1.0
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- ============================================================================
-- KILL ALARMS (v4.7.562): an instant kill whose conditions are on us now
-- ============================================================================
--
-- Each handler here runs from Algedonic.Prioritize (every affliction gained or lost) and from nothing else, except
-- druidFire and skullGuard, which follow our health also, and distractChannel (triggers 659 and 692). The conditions are the game's own records (kb/raw/abadmin/). No fight of ours with
-- an Unnamable, a Jester or a wyvern is recorded, so the MARGINS are our choice: kb/classleads/findings.md has the reports.
--
-- The rules for all of them: one `curing prioaff` slot (001, PARALYSIS FIRST), so a handler gives way while two of the
-- three lock afflictions are up, except when its kill is ready: then it is also in Algedonic._preLock, and the prompt
-- heartbeat asks for the same affliction. And never under aeon: its cure goes first, and each order costs us a second.

-- One box for each key, at most once in `every` seconds. A new key shows at once.
function Algedonic.killBox(key, text, colour, every)
  ataxiaTemp = ataxiaTemp or {}
  local shown = ataxiaTemp.killBoxes or {}
  ataxiaTemp.killBoxes = shown
  if shown[key] and getEpoch() - shown[key] < (every or 4) then return false end
  shown[key] = getEpoch()
  ataxia_boxEcho(text, colour or "white:a_darkred")
  return true
end

-- A shield against a kill that a shield blocks. One in 4 s: it takes 3.4 s of our equilibrium. Returns sent, reason.
function Algedonic.killShield()
  ataxiaTemp = ataxiaTemp or {}
  local a = ataxia.afflictions
  if ataxia.defences and ataxia.defences.shield then return false, "the shield is up" end
  if a.paralysis then return false, "paralysis" end
  for _, bind in ipairs({ "entangled", "webbed", "impaled", "transfixation" }) do
    if a[bind] then return false, bind end -- "Useable entangled: No" (record 1476)
  end
  if a.aeon or a.retardation then return false, "slowed" end
  if ataxia_shieldWaitsForLockBreak and ataxia_shieldWaitsForLockBreak() then return false, "the lock breaker goes first" end
  if ataxiaTemp.killShieldAt and getEpoch() - ataxiaTemp.killShieldAt < 4 then return false, "sent" end
  local v = ataxia.vitals or {}
  if not a.prone and v.bal and v.eq then
    send("cq all;touch shield")
  else
    -- Prone or off balance: the basher's helper queues it, with a stand in front of it when one is possible.
    if not ataxiaBasher_queueShield then return false, "no helper" end
    local sent, why = ataxiaBasher_queueShield(true)
    if not sent then return false, why end
  end
  ataxiaTemp.killShieldAt = getEpoch()
  return true
end

-- ----------------------------------------------------------------------------
-- UNNAMABLE: EXTINCTION, then CATASTROPHE
-- ----------------------------------------------------------------------------
-- CATASTROPHE (record 3075) "will slay your target outright" when "at least two fully mangled limbs. One must be an arm,
-- and the other must not be". A shield blocks it. EXTINCTION (3064) gets them there: on each named limb that needs
-- restoration it does "around 25% per stack" more damage, "increased substantially for each stack of the horror
-- affliction"; it goes through a shield and cannot name the torso. A player: with four stacks it does the whole 100%, and
-- the stacks are back at 4 or 5 before the next eat (classlead #51). The developer on it: "the two limb execute here is
-- too good". So one herb at three stacks, as soon as an arm and one other limb are one hit from a break, and not after.
local ARMS, OTHERS = { "left arm", "right arm" }, { "left leg", "right leg", "head" }

-- 0 = whole, 1 = one hit from a break, 2 = broken (needs restoration), 3 = mangled.
local function limbLevel(limb)
  local a, key = ataxia.afflictions, limb:gsub(" ", "")
  if a["mangled" .. key] then return 3 end
  if a["damaged" .. key] then return 2 end
  if ataxia_selfHitsToBreak and selfLimbDamage and ataxia_selfHitsToBreak(limb) <= 1 then return 1 end
  return 0
end

-- The worst limb of a list, its level, and how many of them are mangled.
local function worst(list)
  local name, level, mangled = nil, 0, 0
  for _, limb in ipairs(list) do
    local l = limbLevel(limb)
    if l == 3 then mangled = mangled + 1 end
    if l > level then name, level = limb, l end
  end
  return name, level, mangled
end

-- What to heal against a ready CATASTROPHE, or nil: the side with fewer mangled limbs, the arm when they are equal.
-- A mangled torso is `serioustrauma`.
function Algedonic.catastropheFirst()
  local a = ataxia.afflictions
  if a.slickness or Algedonic.aeonUp() then return end
  local arm, _, arms = worst(ARMS)
  local other, _, others = worst(OTHERS)
  local torso = a.serioustrauma and 1 or 0
  if arms == 0 or others + torso == 0 then return end
  if others + torso >= arms then return "mangled" .. arm:gsub(" ", "") end
  return others > 0 and "mangled" .. other:gsub(" ", "") or "serioustrauma"
end

function Algedonic.AntiUnnamable()
  local a = ataxia.afflictions
  local arm, armLevel, arms = worst(ARMS)
  local other, otherLevel, others = worst(OTHERS)
  if arms > 0 and (others > 0 or a.serioustrauma) then
    local shield, why = Algedonic.killShield()
    local up = shield or why == "the shield is up" or why == "sent"
    Algedonic.killBox("catastrophe", "CATASTROPHE: ARM AND " .. (others > 0 and other or "torso"):upper() .. " MANGLED - "
      .. (up and "SHIELD, DO NOT ATTACK" or "LEAVE"), "white:red")
    local limb = Algedonic.catastropheFirst()
    if limb then Algedonic.prioWhile(limb, true) end
    return
  end
  local horror = tonumber(a.horror) or 0
  if horror < 3 or armLevel < 1 or otherLevel < 1 then
    Algedonic.prioWhile("horror", false)
    return
  end
  if armLevel >= 2 and otherLevel >= 2 then
    Algedonic.killBox("extinction", "HORROR " .. horror .. ", " .. arm:upper() .. " AND " .. other:upper()
      .. " BROKEN - EXTINCTION MANGLES BOTH", nil, 8)
  end
  if not a.anorexia and not Algedonic.lockGrows() then Algedonic.prioWhile("horror", true, true) end
end

-- ----------------------------------------------------------------------------
-- DRUID: INCINERATE (wyvern)
-- ----------------------------------------------------------------------------
-- "Kills if the target is below 40% of maximum health, this threshold rising based on how badly they are on fire (50% at
-- one stack of burning, 55% at two, 60% at three)" (record 396; 6 s of equilibrium). One mending to the body takes one
-- stack off, so three quick salves move the line from 60 to 40. Only a Druid who burns us is in the form for it.
Algedonic.INCINERATE = { 50, 55, 60 }
local FIRE_MARGIN, FIRE_BACK = 15, 10

-- How far our health is above the kill line, the line, and the stacks; nil when no Druid burns us.
function Algedonic.incinerateGap()
  local a = ataxia and ataxia.afflictions
  local n = a and (tonumber(a.burning) or (a.burning and 1)) or 0
  if n < 1 or not Algedonic.classHere("Druid") then return nil end
  local hp = Algedonic.vitalPct("hp", "maxhp")
  if not hp then return nil end
  local lineAt = Algedonic.INCINERATE[math.min(3, n)]
  return hp - lineAt, lineAt, n
end

function Algedonic.fireClose()
  local gap = Algedonic.incinerateGap()
  return gap ~= nil and gap <= FIRE_MARGIN
end

-- Every gmcp.Char.Vitals: our health can fall without a new affliction.
function Algedonic.druidFire()
  local gap, lineAt, n = Algedonic.incinerateGap()
  -- Over: 10 points later than it started, so that health at the margin does not turn the order on and off.
  if ataxia_prioSlot() == "burning" and (not gap or gap > FIRE_MARGIN + FIRE_BACK) then Algedonic.prioWhile("burning", false) end
  if not gap or gap > FIRE_MARGIN then return false end
  Algedonic.killBox(gap <= 0 and "incinerate now" or "incinerate", (gap <= 0 and "INCINERATE KILLS NOW: UNDER " or "INCINERATE KILLS UNDER ")
    .. lineAt .. "% (BURNING " .. n .. ")", gap <= 0 and "white:red" or nil, 6)
  -- The slot only while the Druid is the one we defend against: with another class in front, that handler and the
  -- heartbeat answer to the other class, and the slot went back and forth on every prompt.
  if ataxia_facingClass() == "Druid" and Algedonic.druidFirst() == "burning" then Algedonic.prioWhile("burning", true) end
  return true
end

-- ----------------------------------------------------------------------------
-- SHIKUDO: DISPATCH
-- ----------------------------------------------------------------------------
-- "If your foe is prone with a damaged head and windpipe, you may dispatch them with a single blow" (record 2513). In two
-- recorded kills all three were true for about 2.6 s (docs/kill-paths.md). Restoration of the head takes 4 s, so it is
-- too late; mending takes the throat off in 1 s, and the tree takes one of our afflictions. The developer keeps the
-- throat on the tree and on the class cures because nobody would survive without it (classlead #43).
function Algedonic.throatFirst()
  local a = ataxia.afflictions
  if a.crushedthroat and a.prone and (a.damagedhead or a.mangledhead) and not a.slickness and not Algedonic.aeonUp() then
    return "crushedthroat"
  end
end

function Algedonic.AntiShikudo()
  local a = ataxia.afflictions
  if not a.crushedthroat or not (a.damagedhead or a.mangledhead) then return end
  if a.prone then
    Algedonic.killBox("dispatch", "DISPATCH: PRONE, HEAD AND THROAT - TREE, STAND", "white:red")
    if Algedonic.canTree() and not a.aeon and not (ataxiaTemp.dispatchTreeAt and getEpoch() - ataxiaTemp.dispatchTreeAt < 1) then
      ataxiaTemp.dispatchTreeAt = getEpoch()
      send("touch tree")
    end
  end
  if not a.slickness and (a.prone or not Algedonic.lockGrows()) then Algedonic.prioWhile("crushedthroat", true) end
end

-- ----------------------------------------------------------------------------
-- JESTER: LIBERATE
-- ----------------------------------------------------------------------------
-- "Once someone is afflicted with stuttering, each time they communicate" the Jester sees more, "Any form of communication
-- triggers this, as well as the puppet tickle ability", and after four he takes the tongue: "Yes, they die" (record 2823).
-- Without our help he needs four tickles of 1.75 s. Our own automatic party calls did that work for him: the lock call
-- goes out exactly when we are in trouble. So no speech leaves the package while we stutter with a Jester on us, except
-- the words that call the wings. What the player types in the input line does not pass here.
local SPEECH = { pt = true, ct = true, gt = true, ht = true, ot = true, clt = true, say = true, osay = true, yell = true,
  shout = true, tell = true, whisper = true, reply = true }
local TELLS = { clan = true, party = true } -- PARTY TELL and CLAN <name> TELL are speech, PARTY JOIN is not

-- Every command of the package asks this (the send wrapper), so it must never throw: no table here is taken as given.
local function mustBeSilent()
  if not (ataxia and ataxia.afflictions and ataxia.afflictions.stuttering) then return false end
  return (Algedonic and Algedonic.classHere and Algedonic.classHere("Jester")) and true or false
end

local function speech(command)
  local verb, rest = command:lower():match("^%s*(%a+)%d*%s+(%S.*)$")
  if not verb or rest:find("duanathar", 1, true) then return false end
  if TELLS[verb] then return (" " .. rest):find("%stell%s") ~= nil end
  -- `tell <mount> come here` is the order that brings our mount back.
  local mount = verb == "tell" and ataxia.getMount and tostring(ataxia.getMount()):lower()
  if mount and rest:sub(1, #mount + 1) == mount .. " " then return false end
  return SPEECH[verb] or false
end

-- The send wrapper (misc_scripts/031) asks for each command. "" = nothing is left to send.
function ataxia_silenceFilter(cmd)
  if type(cmd) ~= "string" or cmd == "" or not mustBeSilent() then return cmd end
  local prefix, rest = cmd:match("^(%s*[Qq][Uu][Ee][Uu][Ee]%s+%a+%s+%a+%s+)(.*)$")
  if not prefix then prefix, rest = "", cmd end
  local sep = (ataxia.settings and ataxia.settings.separator) or ";"
  local kept, held = {}, {}
  for _, part in ipairs(ataxia_splitCommands(rest, sep)) do
    if speech(part.text) then held[#held + 1] = part.text else kept[#kept + 1] = (#kept > 0 and part.sep or "") .. part.text end
  end
  if #held == 0 then return cmd end
  Algedonic.killBox("silence", "JESTER: DO NOT TALK (NOT SENT: " .. held[1]:upper() .. ")", nil, 8)
  if #kept == 0 then return "" end
  return prefix .. table.concat(kept)
end

-- Tongue-tied = "unable to cure the stuttering affliction by any means" (record 2824), so it goes first.
function Algedonic.AntiJester()
  local a = ataxia.afflictions
  if not a.stuttering then return end
  Algedonic.killBox("liberate", "STUTTERING: DO NOT TALK, LIBERATE COUNTS EVERY WORD", nil, 8)
  if not a.slickness and not Algedonic.lockGrows() then
    Algedonic.prioWhile(a.tonguetied and "tonguetied" or "stuttering", true)
  end
end

-- ----------------------------------------------------------------------------
-- KNIGHT WITH TWO BLUNT WEAPONS: PULP
-- ----------------------------------------------------------------------------
-- PULP kills when we are "prone with either a mangled head -or- five or more skull fractures" (record 2103, 3.10 s of
-- balance). One doublewhirl adds two fractures on a damaged head (2098), so at three one combo is left. The cure, APPLY
-- HEALTH TO HEAD, takes ONE off and uses the elixir balance, 4.4 to 5.9 s (kb/raw/logs/2026-11-01_claes_*_CxxKSMq.txt).
-- The server applies it only above 70% health (CURING STATUS, "Will cure fractures above"), so below that it only sips and
-- the count grows. From three on, one application goes into its queue down to 40% health, and at five down to 25%. Under
-- that the elixir is for a sip, so an order that still waits goes out again. Out at 75% and not at 70%: no back and forth.
-- Not with CURING HEALTHAFFSABOVE: that setting would stay on the server after the fight.
local KNIGHTS = { "Infernal", "Paladin", "Runewarden", "Unnamable" }
local SKULL_CURE, SKULL_NEAR, SKULL_KILL, SKULL_FOR = "health to head", 3, 5, 6
local function skullFloor(n) return n >= SKULL_KILL and 25 or 40 end

local function dualBluntHere()
  local spec = classDetect and classDetect.state and classDetect.state.attackerSpec
  if spec then return spec == "DWB" end
  for _, class in ipairs(KNIGHTS) do
    if Algedonic.classHere(class) then return true end
  end
  return false
end

-- Every affliction gained or lost, and every gmcp.Char.Vitals: our health decides.
function Algedonic.skullGuard()
  local a = ataxia and ataxia.afflictions
  if not a then return false end
  ataxiaTemp = ataxiaTemp or {}
  local n = tonumber(a.skullfractures) or (a.skullfractures and 1) or 0
  local st, hp = ataxiaTemp.skullCure, Algedonic.vitalPct("hp", "maxhp")
  -- At 0 a stack changes (the game takes the old level away and then gives the new one): that is no answer.
  -- One fracture less: the server used the order, or a tree took the fracture and the order still waits. So it goes out in
  -- both cases. Above 70% the server does it without us.
  if st and ((n > 0 and n < st.n) or not hp or hp >= 75 or hp < skullFloor(math.max(n, st.n))
      or getEpoch() - st.at > SKULL_FOR) then
    send("curing queue remove " .. SKULL_CURE, false)
    ataxiaTemp.skullCure, st = nil, nil
  elseif st then
    st.n = math.max(st.n, n)
  end
  if (n < SKULL_NEAR and not a.mangledhead) or not dualBluntHere() then return false end
  if a.prone and (n >= SKULL_KILL or a.mangledhead) then
    Algedonic.killBox("pulp now", "PULP: PRONE, " .. (a.mangledhead and "HEAD MANGLED" or n .. " SKULL FRACTURES") .. " - STAND", "white:red")
  elseif n >= SKULL_NEAR then
    local ready = n >= SKULL_KILL
    Algedonic.killBox(ready and "pulp ready" or "pulp near", "SKULL FRACTURES " .. n .. " OF 5: "
      .. (ready and "PULP KILLS WHEN YOU FALL" or "ONE COMBO TO PULP"), nil, 8)
  end
  if n < SKULL_NEAR or st or not hp or hp >= 70 or hp < skullFloor(n) or Algedonic.aeonUp() then return true end
  ataxiaTemp.skullCure = { at = getEpoch(), n = n }
  send("curing queue insert 1 " .. SKULL_CURE, false)
  return true
end

-- ----------------------------------------------------------------------------
-- EARTH LORD: CALCIFY and AVALANCHE
-- ----------------------------------------------------------------------------
-- A CALCIFY that ends raises the damage of the head by one level, and with a mangled head it kills (record 2543). AVALANCHE
-- makes a damaged head mangled (2534). The cure is restoration to the head, 4.0 s. So he breaks a leg first: our salve goes
-- on the leg, and the calcify comes one balance later (POWDERISE, 2.9 s) while the salve is down. A player: "if you skip a
-- leg apply and wait to apply for head/torso" you can live (classlead #54). A restoration chooses its limb when it RESOLVES
-- (defence/001), so it goes on the head when the leg breaks, and it finds the calcify. The price: the leg heals 4 s later.
-- No log has a calcify yet, so this is the arithmetic of the records.
-- The server answers a break 0.14 and 0.19 s after it (kb/raw/logs/ours/2026-11-25_094536_Ficus.log:1138 and 1161,
-- 2026-12-02_104923_Harkon.log:2138 and 2148): our order must be there before that.
local HEAD_CURE, HEAD_FOR = "restoration to head", 3

-- An order that the server did not use goes out of its queue (also asked by every gmcp.Char.Vitals).
function Algedonic.earthHeadDone()
  local st = ataxiaTemp and ataxiaTemp.earthHead
  if not st or not st.waiting or getEpoch() - st.at <= HEAD_FOR then return false end
  st.waiting = nil
  send("curing queue remove " .. HEAD_CURE, false)
  return true
end

-- A salve went on (defence/001, ataxia_salveWentOn): "head" is ours.
function Algedonic.earthSalve(where)
  local st = ataxiaTemp and ataxiaTemp.earthHead
  if st and where == "head" then st.waiting = nil end
end

-- When did a leg break, or become mangled? Both call our salve. A mangled leg that heals to damaged gives the event of a
-- break, and it is none.
local function legBrokeAt()
  local a, at, lost, broke = ataxia.afflictions, ataxiaTemp.gainedAt or {}, ataxiaTemp.lostAt or {}, 0
  for _, leg in ipairs({ "leftleg", "rightleg" }) do
    local since = at["damaged" .. leg] or 0
    -- The two events come in either order.
    local healed = a["mangled" .. leg] or math.abs(since - (lost["mangled" .. leg] or 0)) <= 0.5
    if a["damaged" .. leg] and not healed then broke = math.max(broke, since) end
    if a["mangled" .. leg] then broke = math.max(broke, at["mangled" .. leg] or 0) end
  end
  return broke
end

function Algedonic.AntiEarthlord()
  ataxiaTemp = ataxiaTemp or {}
  local a, broke = ataxia.afflictions, legBrokeAt()
  local head = limbLevel("head")
  if a.calcifiedskull then
    Algedonic.killBox("calcify" .. head, head == 3 and "CALCIFY: HEAD MANGLED - YOU DIE WHEN IT ENDS"
      or head == 2 and "CALCIFY: HEAD DAMAGED - AN AVALANCHE NOW KILLS" or "CALCIFY: KEEP THE SALVE FOR THE HEAD",
      head >= 2 and "white:red" or nil, 8)
    return
  end
  if head ~= 1 and head ~= 2 or a.slickness or Algedonic.aeonUp() then return end
  local st = ataxiaTemp.earthHead
  if broke <= 0 or getEpoch() - broke > 0.5 or (st and st.leg >= broke) then return end
  if ataxia_salveUsed and ataxia_salveUsed() then return end -- it comes back too late to be on the head before the calcify
  ataxiaTemp.earthHead = { at = getEpoch(), leg = broke, waiting = true }
  send("curing queue insert 1 " .. HEAD_CURE, false)
  Algedonic.killBox("hold head", "LEG BROKEN: SALVE ON THE HEAD FIRST, CALCIFY IS NEXT")
end

-- ----------------------------------------------------------------------------
-- MAGI: the moment before the MUDSLIDE
-- ----------------------------------------------------------------------------
-- The opener is MAGMA (scalded, nausea, weariness), FULMINATE, MUDSLIDE (slickness), and the lock closes behind it. A shield
-- blocks the mudslide and not the meteorite (records 3144, 3273). From the magma to the fulminate took 4.1 and 5.3 s
-- (ours/2026-12-02_104923_Harkon.log, 10:49:51.418 to 55.478 and 10:50:31.420 to 36.722), and the next cast comes about
-- 1.8 s after that: time for one shield, which costs 3.4 s of our equilibrium. So only in a duel (in a group the next
-- person strips it), only with both balances ready, and once in 20 s.
local OPENER_EVERY = 20

function Algedonic.magiOpener()
  local a = ataxia.afflictions
  if not (a.scalded and a.nausea and a.weariness and (a.fulminated or a.asthma)) or a.slickness or a.paralysis
    or (ataxiaBasher and ataxiaBasher.enabled) then return false end -- a denizen casts no mudslide
  ataxiaTemp = ataxiaTemp or {}
  if ataxiaTemp.magiOpenerAt and getEpoch() - ataxiaTemp.magiOpenerAt < OPENER_EVERY then return false end
  local v, shield, why = ataxia.vitals or {}, false, nil
  if not (ataxiaDanger and ataxiaDanger.groupFight and ataxiaDanger.groupFight()) and v.bal and v.eq then
    shield, why = Algedonic.killShield()
  end
  -- A balance that is down now can be back before the mudslide, so the next event asks again.
  if shield then ataxiaTemp.magiOpenerAt = getEpoch() end
  Algedonic.killBox(shield and "mudslide shield" or "mudslide", "MAGI: MUDSLIDE IS NEXT - " .. (shield and "SHIELD SENT"
    or (why == "the shield is up" or ataxia.defences and ataxia.defences.shield) and "KEEP THE SHIELD" or "SHIELD"), nil, 8)
  return shield
end

-- ----------------------------------------------------------------------------
-- FIRE LORD: the brand
-- ----------------------------------------------------------------------------
-- EXPLOSION does more for each flare of the brand: two = blackout too, three = a stun too (record 2566). Each sip of health
-- takes the brand down (2564). FLAMEWHIP gives sensitivity under 75% health, and paralysis with it under 50% or without
-- temperance (2548). A player: fire resistance and "trivial sensitivity prio can easily negate" the class (classlead #235).
function Algedonic.AntiFirelord()
  local a = ataxia.afflictions
  local brand = tonumber(a.kkractlebrand) or 0
  if brand >= 2 then
    Algedonic.killBox("brand" .. math.min(brand, 3), "BRAND " .. brand .. ": EXPLOSION GIVES BLACKOUT"
      .. (brand >= 3 and " AND A STUN" or "") .. " - SIP HEALTH", brand >= 3 and "white:red" or nil, 8)
  end
  if a.sensitivity and not a.anorexia and not Algedonic.lockGrows() then
    Algedonic.prioWhile("sensitivity", true, true)
  end
end

-- ----------------------------------------------------------------------------
-- OUR TWO HANDED KNIGHT: DISTRACT a channel
-- ----------------------------------------------------------------------------
-- BATTLEFURY DISTRACT stops "acts that take intense focus. For instance, the behead or shatter" (record 2071). It costs
-- 2.00 s of battlefury balance and none of the others, so it goes out at once, past the queue. It does not stop what the
-- game calls unstoppable, such as a devour (the developer, classlead #100).
-- `vitals.knight` keeps its last value when we change to a class that has none, so the class is asked too.
local function ourKnight()
  for _, class in ipairs(KNIGHTS) do
    if ataxia_isClass and ataxia_isClass(class) then return ataxia and ataxia.vitals and ataxia.vitals.knight end
  end
end

function Algedonic.distractChannel(name)
  if ourKnight() ~= "Two Handed" then return false, "not two handed" end
  if type(name) ~= "string" or name == "" then return false, "no name" end
  ataxiaTemp = ataxiaTemp or {}
  if ataxiaTemp.distractAt and getEpoch() - ataxiaTemp.distractAt < 2 then return false, "sent" end
  ataxiaTemp.distractAt = getEpoch()
  send("battlefury distract " .. name)
  ataxia_boxEcho("DISTRACT " .. name:upper(), "white:a_darkred")
  return true
end

-- Who reaves us, when the game wrapped the name to the next row: the Alchemist who hit us last, else our target.
function Algedonic.reaver()
  local name, seq
  for person, hit in pairs(classDetect and classDetect.state and classDetect.state.hits or {}) do
    if hit.class == "Alchemist" and (not seq or (hit.seq or 0) > seq) then name, seq = person, hit.seq or 0 end
  end
  if name then return (name:gsub("^%l", string.upper)) end
  if type(target) == "string" and ataxia_targetClass and ataxia_targetClass() == "alchemist" then return target end
end
