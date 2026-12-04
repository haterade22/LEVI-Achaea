--[[mudlet
type: script
name: Magi Offense
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- Mage
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
  OFFENSIVE SYSTEM - Magi (Unified)

  REQUIRED READING before modifying:
  - .claude/classes/lock_types.md (lock definitions)
  - .claude/classes/magi.md (class mechanics)

  Modes: fire, water, lock, salve, group, waterroute
  Dispatch: zz alias → magi.offense.dispatch()
  Keys: zz salve, xx fire, cc lock, vv water, sr group, ww waterroute (v4.7.421)

  Based on xMagi reference (Aegoth/Tabethys) + our V3 affliction tracking. Since v4.7.616 xx, vv and cc run
  Pharaus's routes (kb/raw/players/magi-pharaus-*-2026-12-04.txt; magi.md "Pharaus's routes").
  Resonance system: 4 elements (air/fire/water/earth) at levels 0-3.
  Each cast builds resonance. At level 3, use emanation to spend it.

  Kill routes:
    fire  -> Pharaus's fire path: magma, bombard, shalestorm, scintilla, dehydrate, firelash, conflagrate,
             emanation fire, firelash, destroy (path 2 with mudslide and emanation earth when they cure burns
             before limbs) (selectFireRoute)
    water -> Pharaus's glaciate path: magma, bombard, shalestorm, mudslide, firelash, emanation earth, freeze
             until frozen, hypothermia, glaciate; a torso they did not cure is the earth kill (selectGlaciateRoute)
    lock  -> Pharaus's MagiLock: asthma, then slickness + anorexia, then mentals, freeze, glaciate (selectLockSpell)
    salve -> salve-pressure via earth/fire resonance
    group -> stormhammer multi-target + damage
    waterroute -> Tabethys: magma, dehydrate x2, fulminate, the mudslide bonk; then emanate
                  water, freeze until frozen, glaciate (selectWaterRouteSpell)
]]--

----------------------------------------------------------------
-- Namespace (extends magi table from 001_Resonance.lua)
----------------------------------------------------------------
magi = magi or {}
magi.offense = magi.offense or {}

magi.offense.state = magi.offense.state or {}
local _sd = {
  mode = "fire",
  burns = 0,
  conflagrated = false,
  scalded = false,
  scaldedTimer = nil,
  calcifiedTorso = false,   -- 026's torso line only; read through magi.offense.torsoCalcified()
  calcifiedSkull = false,
  calcifyAt = nil,          -- when our earth emanation started the calcification it is in (enamation/004)
  calcifyWho = nil,
  burnsOverLimbs = 0,       -- burn mendings while a limb was broken (025): variantAfterBurnCures moves xx to path 2
  burnsOverLimbsWho = nil,
  -- Stamped on game lines (plan S, v4.7.616), read by the routes; reset() clears the per-target ones.
  firelashAt = nil, firelashWho = nil,       -- our firelash landed (021_Spell_Outcomes)
  mudslideAt = nil, mudslideWho = nil,       -- our mudslide landed (021_Spell_Outcomes)
  earthEmanatedAt = nil, earthEmanatedWho = nil, -- our earth emanation on the target (enamation/004)
  shalestormAt = nil, shalestormWho = nil,   -- our shalestorm started (023)
  scintillaAt = nil, scintillaWho = nil,     -- our scintilla's spark took hold (magi_offense_tracking/010)
  salveAt = nil, salveWho = nil,             -- the target applied to the torso or body (393)
  salveLasts = nil, salveRestoration = nil,  -- ... the salve balance that application holds, and whether a restoration
  salveSeq = 0, salveVoidSeq = nil,          -- ... its token (393's timers), and the one a burn row proved a mending (025)
  salveRowAt = nil, salveRowWho = nil, salveRowSeq = nil, -- the last torso/body row of our target, window or not
  burnsOverLimbsAt = nil,                    -- xx: the last burn mending counted for path 2 (it expires)
  firePathWas = nil, firePathWho = nil,      -- xx: the path last sent on whom, for the echo when it changes
  calcifications = 0, calcificationsWho = nil, -- vv: fresh calcifications on this target (each one a salve window)
  torsoKills = 0,                            -- earth emanations at a torso not cured, for the calcification stamp now
  frozenSeenWho = nil,                       -- vv/cc: this target was frozen at a round we sent
  stalledWho = nil,                          -- vv/cc: the glaciate route stalled on this target: the fire route
  stormAt = nil, stormWho = nil,             -- our last stormhammer at the target (its cast line, 022), and the reading
  stormHpBefore = nil,                       -- before it
  stormPending = nil,                        -- the names of the stormhammer we sent, until 022's cast line (or not)
  efreetiReminded = false,                   -- the efreeti reminder was given this session
  lockWho = nil, lockSince = nil,            -- cc: when the lock last held or its pieces rose on this target
  lockRoundAt = nil, lockPieces = nil,       -- cc: the last cc round sent, and the lock pieces it saw
  shalestorm = false,
  scintillaSpark = false,
  scintillaTimer = nil,
  firestorm = false,
  hypothermia = false,  -- set by magi_offense_tracking/005; read by nothing now (P3, P7, status read V3)
  frozen = false,
  shivering = false,
  partyrelay = true,
  debug = false,
}
for k, v in pairs(_sd) do
  if magi.offense.state[k] == nil then magi.offense.state[k] = v end
end

-- THE DEFAULTS ARE MERGED INTO THE TABLE THAT IS THERE (plan S): a reload of this script used to replace the whole
-- table, and so dropped every value set since (`mm glaciate 40`, queueAhead). A changed default reaches a running
-- session only under a new key name.
local _cd = {
  destroyThreshold = 35,    -- P1: destroy under this with a reading of this target at most destroyMaxAge s old
  destroyMaxAge = 8,
  destroyFreshAt = 40,      -- ... and at or under this with a reading at most destroyFreshAge s old (we assess every
  destroyFreshAge = 2,      -- round): the 40% that the wiki and Pharaus give
  stormhammerThreshold = 25,
  scaldedDuration = 20,
  -- Pharaus's routes (v4.7.616, .claude/classes/magi.md "Pharaus's routes"). PLAYER figures, not saved.
  glaciateBelow = 60,       -- vv and cc: glaciate a frozen target under this health without hypothermia first
  lockEarthBelow = 55,      -- cc: emanation earth at earth 3 only under this health (his "kill threshold")
  torsoUncuredAfter = 10,   -- s after our earth emanation: a calcified torso still believed = not cured (UNVERIFIED)
  calcifyWindow = 8,        -- s after our earth emanation: one way the salve window opens (freezeWindow)
  freezePhaseFor = 20,      -- s after our earth emanation: vv's freeze phase (slickness opens the window, mudslide refresh)
  variantAfterBurnCures = 1, -- xx: this many burn mendings while a limb stays broken moves to fire path 2
  efreetiHoldFor = 10,      -- xx: an efreeti ignition on the target this recent holds fire 3 for firelash
  efreetiRemindAfter = 30,  -- xx: no efreeti line in this many s when fire mode starts on a target: remind once
  planeRefreshAfter = 6.25, -- s since the last cast on a plane a kill gate needs (the earliest fade we measured: 8.4)
  setupFirelashWithin = 10, -- s: one preparatory firelash per earth setup (earthSetup)
  lockGiveUpAfter = 12,     -- cc: the joint lock has not held for this long on the target: the glaciate route
  -- The plan S review (Kimi, Grok; v4.7.616).
  killMaxAge = 8,           -- s: a health reading of this target older than this gives no stormhammer or earth kill
  salveShort = 0.92,        -- s: the ordinary salve balance (median, kb/mechanics/clocks.md), x1.5 scalded
  burnCureExpire = 20,      -- xx: s without another burn mending and path 2 ends
  glaciateStallWindows = 2, -- vv/cc: this many fresh calcifications on a target never frozen: the fire route
  stormhammerRetryAfter = 10, -- s: a stormhammer that did not lower the reading is tried again after this (stormOk)
  -- The second review (v4.7.616).
  lockIdleRestart = 20,     -- cc: no cc round for this long on the target: the lock clock starts again
  torsoKillMax = 2,         -- earth emanations at a torso not cured, per calcification: then the route goes on
  mendingPairWithin = 0.3,  -- s: a burn diminishing this soon after their body salve row = that salve was a mending
  stormPendingFor = 5,      -- s: a stormhammer sent waits this long for its cast line (022) to be stamped
  useArachnideye = false,   -- artefact toggle: arachnideye trample prefix
  useWebbomb = false,        -- artefact toggle: webbomb prefix
  -- Water route (ww, v4.7.421): glaciate a frozen target whose health is unknown or at most this
  -- percentage, else lay hypothermia first. 100 = glaciate first, Tabethys's usual finisher;
  -- false = always hypothermia first ('mm glaciate off'). kb/ holds no figure for glaciate's
  -- damage (kb/CONFLICTS.md #27), so lower it only from logged glaciates ('mm glaciate <pct>').
  glaciateKillAt = 100,
  -- Compact echoes (v4.7.429, after Tabethys's system, kb/raw/logs/2026-10-19_tabethys_*): one
  -- `You: <Spell> -> <Target>` line per round sent, one `<Plane>: <Stage> -> <Target>` line per
  -- resonance that lands, and a stage word on the Magi prompt. Display only. `mm echo` toggles all
  -- three. Not saved, like the toggles above.
  compactEcho = true,
}
magi.offense.config = magi.offense.config or {}
for k, v in pairs(_cd) do
  if magi.offense.config[k] == nil then magi.offense.config[k] = v end
end


----------------------------------------------------------------
-- THE DECISION LOG (misc_scripts/034; docs/plans/decision-log.md, Stage 4b). The pvp frame the alias
-- opened (or one dispatch opens for a round no key started) gets the spell this round chose and each
-- rung it refused. pickSpell(rec) records only when selectSpell asks (rec): stageWord and the prompt
-- call pickSpell too, and must write nothing. A record call never changes a return or a send.
----------------------------------------------------------------
local wHead = nil

-- True while the frame on top is the pvp frame (a basher frame open under it must not get our records).
local function wLive()
  local W = ataxiaWhy
  if not (W ~= nil and W.live ~= nil and W.live() == true) then return false end
  local ok, top = pcall(function() local w = W.state(); return w.stack[#w.stack] end)
  return (ok and top == "pvp") and true or false
end

local function wSk(rec, name, why, ...)
  if rec and ataxiaWhy then
    local n = select("#", ...)
    local args = { ... }
    for i = 1, n do args[i] = tostring(args[i]) end
    ataxiaWhy.skip(name, why, unpack(args, 1, n))
  end
end

local function spellName(sp)
  sp = tostring(sp):gsub("^staffcast ", ""):gsub("^cast ", "")
  local n, rest = sp:match("^(%a+) at %S+%s*(.*)$")
  if n then return rest ~= "" and (n .. " " .. rest) or n end
  return sp:match("^(%a+)") or sp
end

-- Record the pick, return the spell unchanged.
-- hp at or under x, for a health that may be unknown (nil): unknown is never low enough to kill.
local function hpAtMost(hp, x) return hp ~= nil and hp <= x end
local function hpUnder(hp, x) return hp ~= nil and hp < x end

local function wGo(rec, spell, why, ...)
  if rec and ataxiaWhy then
    local n = select("#", ...)
    local args = { ... }
    for i = 1, n do args[i] = tostring(args[i]) end
    pcall(function()
      local r, st = magi.resonance or {}, magi.offense.state
      ataxiaWhy.pick(spellName(spell), "%s | %s | mode %s, resonance air %s fire %s water %s earth %s, burns %s, target health %s%%",
        tostring(wHead), string.format(why, unpack(args, 1, n)), tostring(st.mode), tostring(r.air),
        tostring(r.fire), tostring(r.water), tostring(r.earth), tostring(st.burns), tostring(magi.offense.getTargetHP()))
    end)
  end
  return spell
end

-- A guard return that sends nothing: say why.
local function wHold(why, ...)
  if ataxiaWhy and wLive() then
    local n = select("#", ...)
    local args = { ... }
    for i = 1, n do args[i] = tostring(args[i]) end
    ataxiaWhy.hold(why, unpack(args, 1, n))
  end
end

-- The alias's own pick text ("pressed zz, class Magi, mode salve") heads ours; a round no key started
-- opens its own pvp frame (as combatQueue does).
local function wOpen()
  local W = ataxiaWhy
  if not (W and W.on and W.live and W.open) then return end
  pcall(function()
    if W.on() and not W.live() then W.open("pvp", { press = "other" }) end
  end)
  wHead = "magi.offense.dispatch"
  if W.live() then
    pcall(function()
      local f = W.state().frames.pvp
      if f and f.pick == "magi.offense.dispatch" and f.pickWhy then wHead = "magi.offense.dispatch: " .. f.pickWhy end
    end)
  end
end

----------------------------------------------------------------
-- Helpers
----------------------------------------------------------------

function magi.offense.hasAff(aff)
  if haveAff then return haveAff(aff) end
  return tAffs and tAffs[aff]
end

function magi.offense.getAffProb(aff)
  if getAffProbabilityV3 then return getAffProbabilityV3(aff) end
  if tAffs and tAffs[aff] then return 1.0 end
  return 0.0
end

function magi.offense.hasShield()
  return haveAff("rebounding") or (tAffs and tAffs.rebounding)
      or haveAff("shield") or (tAffs and tAffs.shield)
end

function magi.offense.targetShielded()
  return haveAff("shield") or (tAffs and tAffs.shield)
end

function magi.offense.echo(text)
  cecho("\n<dark_orchid>[<cornflower_blue>Magi<dark_orchid>]<lavender> " .. text)
end

function magi.offense.debugEcho(text)
  if magi.offense.state.debug then
    magi.offense.echo("<dim_grey>" .. text)
  end
end

-- ONLY A MAGI CALLS OR ECHOES A RESONANCE (2026-11-11, the user: "dont need to call out there
-- attacks"). The Magi triggers stay live for every class, and some of their lines are not ours: the
-- asthma gasp ("clutches at ... throat") and "A loud crack emanates from the <limb> of <name>"
-- print for any source. As a Serpent in a group fight we sent "pt Akri: Resonance Air (asthma)."
-- and "pt Akri: Resonance Earth (broken left leg)." for a Bard's morningstar
-- (Serpent_group_2.txt:1683-1685). The triggers still record the affliction (tarAffed): that is
-- true whoever gave it.
local function weAreMagi()
  local st = gmcp and gmcp.Char and gmcp.Char.Status
  return type(st) == "table" and type(st.class) == "string" and st.class:lower() == "magi"
end
magi.offense.weAreMagi = weAreMagi

-- THE SHAPE THE PARTY READS (2026-12-02). Our allies call "Ada: asthma paralysis." and their systems read
-- that shape, as ours does (trigger 426). We called "Ada: Resonance Air (asthma)", which none of them reads.
-- So a call that gives afflictions goes out as the name and the affliction words. A call with any other word
-- in its brackets ("shield stripped", "burns 3/5") goes out as it is.
function magi.offense.partyCall(msg)
  local name, given = msg:match("^(%w+): .-%(([^()]+)%)$")
  if not name or not ataxia_isCalledAff then return msg end
  local words = {}
  for part in (given:gsub("%+", ",") .. ","):gmatch("%s*(.-)%s*,") do
    local word = part:lower():gsub("^broken (%a+) (%a+)$", "broken%1%2"):gsub("^cracked ribs$", "crackedribs")
    if not word:match("^burns:%d+$") then
      if not ataxia_isCalledAff(word) then return msg end
      words[#words + 1] = word
    end
  end
  if #words == 0 then return msg end
  return name .. ": " .. table.concat(words, " ")
end

function magi.offense.ptRelay(msg)
  if not weAreMagi() then return end
  msg = magi.offense.partyCall(msg)
  -- One spell can give the same affliction on two lines: one call is enough.
  local st = magi.offense.state
  if st.lastCall == msg and st.lastCallAt and getEpoch() - st.lastCallAt < 1.5 then return end
  st.lastCall, st.lastCallAt = msg, getEpoch()
  if magi.offense.state.partyrelay and partyrelay and not ataxia.afflictions.aeon then
    if ataxia_partyCallAllowed(nil) then send("pt " .. msg, false) end
  end
end

----------------------------------------------------------------
-- Compact echoes (v4.7.429)
----------------------------------------------------------------
-- Copied in design from Tabethys's system (o6UKnyyy log): "You: Magma -> Kalys",
-- "Earth: Brokenrightarm -> Kalys", "Fire: Scalded > Burning -> Kalys". The game line stays on
-- screen; the echo goes on its own line after it. The colours are the ones `mm` status uses.
local PLANE_COLOUR = {
  Fire = "red", Water = "dodger_blue", Earth = "saddle_brown", Air = "light_sky_blue",
}

function magi.offense.compactOn()
  return magi.offense.config.compactEcho ~= false
end

-- One landed resonance (022_Resonance_Afflictions, 014_Temperance, 022_Increase_Burning). The
-- callers check the name first, so this only ever names our target.
function magi.offense.resoEcho(plane, stage, tgt)
  if not weAreMagi() or not magi.offense.compactOn() then return end
  cecho("\n<" .. (PLANE_COLOUR[plane] or "white") .. ">" .. plane .. ": <white>" .. stage
    .. " <dim_grey>-> <NavajoWhite>" .. tostring(tgt or target))
end

-- "cast dehydrate at X" -> "Dehydrate", "cast emanation at X water" -> "Emanation water",
-- "staffcast horripilation X" -> "Horripilation", "cast meteorite at X flaming 4" ->
-- "Meteorite flaming 4". Every spell the tree sends names its target first after the spell word.
function magi.offense.spellLabel(spell)
  local given = spell:match("^vibe destabilise %a+ %S+ (%a+)$")
  if given then return "Overload " .. given end
  local s = spell:gsub("^staffcast ", ""):gsub("^cast ", "")
  local name, rest = s:match("^(%a+)%s*(.*)$")
  if not name then return spell end
  rest = rest:gsub("^at ", ""):gsub("^%S+%s*", "", 1)
  name = name:sub(1, 1):upper() .. name:sub(2)
  return rest ~= "" and (name .. " " .. rest) or name
end

-- The cast line, once per round SENT. A key press rebuilds and re-sends the round (queue
-- addclearfull replaces the one waiting), so the same round pressed again within 2 s is not a new
-- cast. The stamp is on ataxiaTemp: it is transient and must not ride the saved ataxia namespace.
local CAST_ECHO_REPEAT = 2

function magi.offense.castEcho(label, who)
  if not magi.offense.compactOn() then return end
  ataxiaTemp = ataxiaTemp or {}
  local key = label .. "|" .. tostring(who)
  local last = ataxiaTemp.magiCastEcho
  local now = getEpoch()
  if last and last.key == key and now - last.at < CAST_ECHO_REPEAT then return end
  ataxiaTemp.magiCastEcho = { key = key, at = now }
  cecho("\n<gold>You: <white>" .. label .. " <dim_grey>-> <NavajoWhite>" .. tostring(who))
end

-- The burns as the next round will read them: none when V3 holds no burning (the stale-burn
-- reset, which selectSpell writes only when it runs).
function magi.offense.liveBurns()
  if magi.offense.getAffProb("burning") == 0 then return 0 end
  return magi.offense.state.burns or 0
end

-- One word for what the next round does, NAMED FROM THE SPELL pickSpell picks (v4.7.430), so it
-- cannot disagree with the round: v4.7.429 re-implemented the tests and drifted. The water route
-- names its own step. nil without a target.
local SPELL_STAGE = {
  destroy = "destroy", meteorite = "shield", erode = "shield", glaciate = "glaciate",
  hypothermia = "hypothermia", mudslide = "bonk", scintilla = "calcify", conflagrate = "conflagrate",
  freeze = "freeze", shalestorm = "shalestorm",
}
function magi.offense.stageWord()
  if type(target) ~= "string" or target == "" or not magi.resonance then return nil end
  local spell = magi.offense.pickSpell()
  if spell == magi.offense.STORM then return "storm" end
  if spell == magi.offense.WATERROUTE then
    local _, step = magi.offense.waterRoutePick()
    return step
  end
  local name, rest = spell:gsub("^staffcast ", ""):gsub("^cast ", ""):match("^(%a+)(.*)$")
  if not name then return nil end
  if name == "emanation" then return "emanate " .. (rest:match("(%a+)%s*$") or "") end
  if SPELL_STAGE[name] then return SPELL_STAGE[name] end
  if name == "magma" and not magi.offense.state.scalded then return "scald" end
  local burns = magi.offense.liveBurns()
  if burns > 0 then return "burn " .. burns .. "/5" end
  return "build"
end

-- The Magi prompt's target line (318_Prompt_Trigger): the burns the next round will read, and the
-- stage word in brackets. tburns is not used: it holds a stale count until a round runs.
function magi.offense.promptEcho()
  local line = "Target: Burns " .. tostring(magi.offense.liveBurns())
  if magi.offense.compactOn() then
    local stage = magi.offense.stageWord()
    if stage then line = line .. " [" .. stage .. "]" end
  end
  cecho(line)
end

-- Target health percentage (from assess or GMCP)
-- A reading older than 8 s is no reading (2026-12-02): the target has sipped twice since, and destroy or a
-- stormhammer at a target that is back at 80% costs the round. `lastAssessAt` is the time of our ASSESS or of
-- a party member's call (ataxia_targetHealthCalled). A value without a time counts, as before.
function magi.offense.getTargetHP()
  local at = ataxiaTemp and ataxiaTemp.lastAssessAt
  if at and getEpoch() - at > 8 then return 100 end
  if targetHealth then return targetHealth end
  if php then return php end
  return 100
end

----------------------------------------------------------------
-- Scalded Timer
----------------------------------------------------------------

function magi.offense.setScalded()
  local st = magi.offense.state
  st.scalded = true
  if st.scaldedTimer then killTimer(st.scaldedTimer) end
  st.scaldedTimer = tempTimer(magi.offense.config.scaldedDuration, function()
    magi.offense.state.scalded = false
    magi.offense.state.scaldedTimer = nil
    magi.offense.debugEcho("Scalded expired")
  end)
end

----------------------------------------------------------------
-- Reset (on target change, death, etc.)
----------------------------------------------------------------

-- A sent overload used up its vibration, and no row of ours says so: the next one takes another (overloadPick).
function magi.offense.overloadSpent()
  local st = magi.offense.state
  if st.overload and vibes_inRoom then vibes_inRoom[st.overload.vibe] = nil end
  st.overload = nil
end

function magi.offense.reset()
  local st = magi.offense.state
  st.burns = 0
  st.conflagrated = false
  st.scalded = false
  st.calcifiedTorso = false
  st.calcifiedSkull = false
  st.calcifyAt, st.calcifyWho = nil, nil
  st.burnsOverLimbs, st.burnsOverLimbsWho = 0, nil
  st.firelashAt, st.firelashWho, st.earthEmanatedAt, st.mudslideAt, st.mudslideWho = nil, nil, nil, nil, nil
  st.earthEmanatedWho = nil
  st.shalestormAt, st.shalestormWho, st.scintillaAt, st.scintillaWho = nil, nil, nil, nil
  st.salveAt, st.salveWho, st.lockWho, st.lockSince = nil, nil, nil, nil
  st.lockRoundAt, st.lockPieces = nil, nil
  st.salveLasts, st.salveRestoration, st.burnsOverLimbsAt, st.firePathWas, st.firePathWho = nil, nil, nil, nil, nil
  st.salveVoidSeq, st.salveRowAt, st.salveRowWho, st.salveRowSeq = nil, nil, nil, nil
  st.calcifications, st.calcificationsWho, st.torsoKills, st.frozenSeenWho, st.stalledWho = 0, nil, 0, nil, nil
  st.stormAt, st.stormWho, st.stormHpBefore, st.stormPending = nil, nil, nil, nil
  st.efreetiAt = nil        -- the efreeti stamps are per target; a target change starts clean (review item 5)
  st.shalestorm = false
  st.scintillaSpark = false
  if st.scintillaTimer then killTimer(st.scintillaTimer); st.scintillaTimer = nil end
  st.hypothermia = false
  st.frozen = false
  st.shivering = false
  if st.scaldedTimer then killTimer(st.scaldedTimer); st.scaldedTimer = nil end
  st.routeEarthNoted = nil   -- the water route's once-per-bonk earth note (v4.7.421)
  st.routeRefulminated = nil -- the water route's one re-fulminate per bonk (v4.7.421)
  magi.offense.overloadSpent()
end

----------------------------------------------------------------
-- Shield breaking: METEORITE, or ERODE when the time counts
----------------------------------------------------------------
-- What our logs show (8 casts, kb/raw/logs/ours/2026-12-01_091132_Aegoth.log and 2026-12-02_105932_Aegoth.log):
--   * The CAST grows resonance at once, through a shield as well: air and the plane of the variant, with
--     their afflictions (15 of the 15 planes that could grow). So no cast is an empty round.
--   * The meteorite lands 3.4 to 4.0 s after a "4". One of the 8 found a shield, 5 found none, 2 targets died.
--   * It costs 1.87 s. ERODE breaks the shield at once for about 1.95 s (2.50 s base) and grows nothing.
-- So a meteorite is a good round, and so is a second one while the first still falls. ERODE is for the two
-- cases where a meteorite loses: a kill waits behind the shield, or no plane can grow.
function magi.offense.selectMeteorite(rec, kill)
  local r = magi.resonance
  local st = magi.offense.state
  local erode = "cast erode at " .. target .. " maintain"   -- MAINTAIN: the resonance stays
  local fireWillBurn = (r.fire > 0) and (r.fire < 3)

  if kill then
    return wGo(rec, erode, "P2 shield strip: %s waits behind the shield, and a meteorite needs 4 s", kill)
  end
  -- The water route wants water 2 for its bonk, and earth 1 once the target is scalded (magma brings earth too).
  if st.mode == "waterroute" then
    if r.water < 2 then
      return wGo(rec, "cast meteorite at " .. target .. " frozen 4", "P2 shield strip, water route: water %s is under 2", r.water)
    elseif r.earth == 0 and (st.scalded or magi.offense.hasAff("scalded")) then
      return wGo(rec, "cast meteorite at " .. target .. " pure 4", "P2 shield strip, water route: earth is 0 and the bonk needs 1")
    elseif r.fire < 3 then
      return wGo(rec, "cast meteorite at " .. target .. " flaming 4", "P2 shield strip, water route: fire %s is under 3", r.fire)
    end
    return wGo(rec, erode, "P2 shield strip, water route: no plane that the route wants can grow")
  end
  -- Salve mode: a broken limb, paralysis and cracked ribs (earth) first, as its own tree builds.
  if st.mode == "salve" and r.earth < 3 then
    return wGo(rec, "cast meteorite at " .. target .. " pure 4", "P2 shield strip, salve mode: earth resonance %s is under 3", r.earth)
  end
  if fireWillBurn then
    return wGo(rec, "cast meteorite at " .. target .. " flaming 4", "P2 shield strip: fire resonance %s is above 0 and under 3", r.fire)
  elseif r.earth < 3 or (magi.offense.torsoCalcified() and r.air < 3) then
    return wGo(rec, "cast meteorite at " .. target .. " pure 4", "P2 shield strip: earth resonance %s is under 3 or the torso is calcified (%s)", r.earth, magi.offense.torsoCalcified())
  elseif r.water < 3 then
    return wGo(rec, "cast meteorite at " .. target .. " frozen 4", "P2 shield strip: water resonance %s is under 3", r.water)
  else
    return wGo(rec, erode, "P2 shield strip: every resonance is at its cap for a meteorite")
  end
end

-- OUR METEORITES IN FLIGHT (general/024). "You sense your arcane work unravel as no wards are found to shatter."
-- names nobody, and the target can change in the 4 s before it. So the cast line notes who it is for.
function magi.offense.meteorCast(who, secs)
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.magiMeteors = ataxiaTemp.magiMeteors or {}
  table.insert(ataxiaTemp.magiMeteors, { who = who, due = getEpoch() + (secs or 4) })
end

-- One came down: takes it off the list and returns its target, nil when we know of none. `who` when the row names
-- them, else the next one due. A target that died gives no row (Dunn, 2026-12-01 09:13:41), so an entry that is
-- over by more than a second is dropped.
function magi.offense.meteorLanded(who)
  local kept, best = {}, nil
  for _, m in ipairs(ataxiaTemp and ataxiaTemp.magiMeteors or {}) do
    if getEpoch() - m.due <= 1 then
      kept[#kept + 1] = m
      if (not who or m.who == who) and (not best or m.due < kept[best].due) then best = #kept end
    end
  end
  if ataxiaTemp then ataxiaTemp.magiMeteors = kept end
  return best and table.remove(kept, best).who or nil
end

-- "A LEVEL OF FREEZE", the same for FREEZE (general/021) and the frozen meteorite (general/024): the insulation
-- goes, then they shiver, then they are frozen. Records it and returns the word for the party call.
-- FROSTBITE: "While suffering from frostbite, the next time you are frozen if you possess the insulation defence
-- it will be stripped and you will be struck with the freezing attack directly. Your frostbite will fade when this
-- occurs." (kb/raw/live/affliction_show/frostbite.txt). So with both, one level strips AND lands the next stage.
function magi.offense.freezeLevel()
  local insulated = not haveAff("nocaloric")
  local frostbite = insulated and haveAff("frostbite")
  local gave = "insulation stripped"
  if insulated then tarAffed("nocaloric") end
  if not insulated or frostbite then
    gave = haveAff("shivering") and "frozen" or "shivering"
    if not haveAff(gave) then tarAffed(gave) end
  end
  if frostbite then erAff("frostbite") end
  return gave
end

----------------------------------------------------------------
-- Unified Decision Tree (based on xMagi reference)
----------------------------------------------------------------

-- What pickSpell returns in place of a command for the two picks that need more than a string:
-- the stormhammer (selectSpell sends it through magi.storm) and the water route (selectSpell runs
-- selectWaterRouteSpell, which echoes and stamps).
magi.offense.STORM = "<stormhammer>"
magi.offense.WATERROUTE = "<waterroute>"

-- THE DECISION, WITH NO SIDE EFFECTS (v4.7.430). selectSpell sends what this returns; stageWord
-- names it. v4.7.429's stage word copied the tests instead and drifted from them (in group mode it
-- said "storm" over a P7 hypothermia or a P8 mudslide). The stale-burn reset is READ here and
-- WRITTEN by selectSpell, so asking costs nothing.
function magi.offense.pickSpell(rec)
  rec = rec and wLive() or false
  local r = magi.resonance
  local st = magi.offense.state
  local mode = st.mode
  local hp = magi.offense.killHealth()

  -- Pre-compute conditions (from xMagi reference)
  local freso = (r.water >= 2) and (r.air >= 2) -- freeze resonance threshold
  local asthma = magi.offense.getAffProb("asthma")
  local burning = st.burns
  local caloric = not magi.offense.hasAff("nocaloric") -- direct: nocaloric aff = caloric defense is down
  local frostbite = magi.offense.getAffProb("frostbite")
  local shivering = magi.offense.getAffProb("shivering")
  local calcified = magi.offense.torsoCalcified()

  -- Stale state paranoia (from xMagi reference): no burning in V3 means no burns and no
  -- conflagration, whatever the counters say. selectSpell writes the counters back.
  local conflagrated = st.conflagrated
  if magi.offense.getAffProb("burning") == 0 then
    conflagrated = false
    burning = 0
  end

  -- P6's two reasons (v4.7.616): the old one (earth 3 with no calcification and the target cold or burning), and
  -- Pharaus's torso kill: a calcified torso the target did not cure is a cue to emanate earth again (torsoUncured).
  local uncured = magi.offense.torsoKillOk()   -- torsoKillMax emanations per calcification (the second review, item E)
  local emearth = (r.earth == 3) and ((not calcified
    and (frostbite >= 0.5 or burning > 1 or shivering >= 0.5 or not caloric)) or uncured)

  local frozen = magi.offense.getAffProb("frozen") >= 0.5
  local hypothermia = magi.offense.getAffProb("hypothermia") >= 0.5
  local shielded = magi.offense.targetShielded() and true or false
  -- Destroy reads only a health reading stamped for THIS target (plan S), and so does every other kill decision since
  -- the review (killHealth): getTargetHP lets a targetHealth with no time, or one from a glance at somebody else, count.
  local killOk, khp, kage = magi.offense.destroyHealth()
  local destroy = conflagrated and killOk

  --=== PRIORITY 1: DESTROY (conflagrated + low HP) ===--
  -- Not at a shield: "aggressive (blocked by shield/prismatic)" (kb/raw/abadmin/elementalism_destroy_3257.txt).
  if destroy and not shielded then
    return wGo(rec, "cast destroy at " .. target, "P1 destroy: conflagrated and health %s%% from a reading %s s old (%s%% or under at %s s or less, under %s%% at %s s or less)",
      khp, string.format("%.1f", kage), magi.offense.config.destroyFreshAt, magi.offense.config.destroyFreshAge,
      magi.offense.config.destroyThreshold, magi.offense.config.destroyMaxAge)
  end
  wSk(rec, "destroy", "P1: needs conflagrated (%s), a reading of this target low enough for its age (health %s, %s s old) and no shield (%s)",
    conflagrated, tostring(khp), kage and string.format("%.1f", kage) or "none", shielded)

  --=== PRIORITY 2: SHIELD STRIP (a meteorite, or erode when a kill waits behind the shield) ===--
  if shielded then
    local kill = destroy and "destroy"
    if mode == "waterroute" then
      kill = kill or (frozen and "glaciate") or (magi.offense.getAffProb("slickness") >= 0.5 and "a freeze on a slick target")
    elseif mode == "water" or mode == "lock" then
      -- Pharaus: "one shield will put you out of time to get freeze to stick". The salve window is seconds long, and a
      -- meteorite lands 4 s after the cast, so a frozen target or the window gets the erode that breaks it at once.
      kill = kill or (frozen and "glaciate")
        or (mode == "water" and magi.offense.freezeWindow() and "a freeze in the salve window")
        or (hpAtMost(hp, magi.offense.config.stormhammerThreshold) and magi.offense.stormOk() and "stormhammer")
    else
      kill = kill or (frozen and hypothermia and freso and "glaciate")
        or (hpAtMost(hp, mode == "group" and 50 or magi.offense.config.stormhammerThreshold) and magi.offense.stormOk() and "stormhammer")
    end
    return magi.offense.selectMeteorite(rec, kill)
  end
  wSk(rec, "meteorite", "P2: the target has no shield up")

  --=== THE ROUTES WITH A SELECTOR OF THEIR OWN ===--
  -- What still applies to them is above this line: the stale-burn reset (bookkeeping only), P1 DESTROY and P2's
  -- shield strip. P3-P8 below are steps of these routes under other gates (P3/P7 the frozen finisher, P6 the
  -- emanation earth, P8 the mudslide), so each route runs them itself, in its own order. dispatch's guards (class,
  -- balance and equilibrium, aeon, a target) ran before selectSpell.
  --   ww (waterroute, v4.7.421): Tabethys's rotation, selectWaterRouteSpell.
  --   xx (fire), vv (water), cc (lock), v4.7.616: Pharaus's routes, kb/raw/players/magi-pharaus-*-2026-12-04.txt.
  if mode == "waterroute" then
    return magi.offense.WATERROUTE
  end
  if mode == "fire" then return magi.offense.selectFireRoute(rec) end
  if mode == "water" then return magi.offense.selectGlaciateRoute(rec) end
  if mode == "lock" then return magi.offense.selectLockSpell(rec) end

  -- Salve and group mode only, from here.

  --=== PRIORITY 3: GLACIATE (frozen + hypothermia + dual resonance) ===--
  -- Glaciate does "terrible damage upon those that are already frozen" (Elementalism.wiki:218),
  -- so frozen is required. Hypothermia is read from V3, not the st.hypothermia latch, which outlived a cure.
  if frozen and hypothermia and freso then
    return wGo(rec, "cast glaciate at " .. target, "P3 glaciate: frozen, hypothermic and water %s / air %s are both 2 or more", r.water, r.air)
  end
  wSk(rec, "glaciate", "P3: needs frozen (%s), hypothermia (%s) and water/air 2+ (%s/%s)", frozen, hypothermia, r.water, r.air)

  --=== PRIORITY 4: STORMHAMMER (low HP kill) ===--
  local _, hpText = magi.offense.killHealth()
  local stormGo, stormWhy = magi.offense.stormOk()
  if hpAtMost(hp, magi.offense.config.stormhammerThreshold) and stormGo then
    return wGo(rec, magi.offense.STORM, "P4 stormhammer kill: health %s is at or under %s%%; %s", hpText, magi.offense.config.stormhammerThreshold, stormWhy)
  end
  wSk(rec, "stormhammer", "P4: health %s (at or under %s%% needed); %s", hpText, magi.offense.config.stormhammerThreshold, stormWhy)

  --=== PRIORITY 5: SHALESTORM+SCINTILLA (free calcify when shalestorm active) ===--
  if magi.offense.scintillaReady(burning) then
    return wGo(rec, "staffcast scintilla at " .. target, "P5 scintilla: shalestorm is up, the torso is not calcified, earth %s, burns %s", r.earth, burning)
  end
  wSk(rec, "scintilla", "P5: needs shalestorm (%s), no calcified torso (%s), no spark (%s), earth 2+ (%s), burns under 5 (%s)",
    st.shalestorm, calcified, st.scintillaSpark, r.earth, burning)

  --=== PRIORITY 6: EMANATION EARTH (earth capped + conditions met, or a torso they did not cure) ===--
  if emearth then
    if uncured then
      return wGo(rec, "cast emanation at " .. target .. " earth", "P6 emanation earth: earth is 3 and the target did not cure the calcified torso (Pharaus's torso kill; %s)", magi.offense.TORSO_UNVERIFIED)
    end
    return wGo(rec, "cast emanation at " .. target .. " earth", "P6 emanation earth: earth is 3 and frostbite %s, burns %s, shivering %s, caloric %s", frostbite, burning, shivering, caloric)
  end
  wSk(rec, "emanation earth", "P6: needs earth 3 (%s) with no calcified torso (%s) and frostbite, burns over 1, shivering or no caloric; or a torso not cured (%s)", r.earth, calcified, uncured)

  --=== PRIORITY 7: HYPOTHERMIA (frozen + dual resonance) ===--
  if frozen and not hypothermia and freso then
    return wGo(rec, "cast hypothermia at " .. target, "P7 hypothermia: frozen, not hypothermic, water %s / air %s", r.water, r.air)
  end
  wSk(rec, "hypothermia", "P7: needs frozen (%s), not hypothermic (%s) and water/air 2+", frozen, hypothermia)

  --=== PRIORITY 8: MUDSLIDE (asthma + water==2) ===--
  if asthma >= 0.5 and r.water == 2 then
    return wGo(rec, "cast mudslide at " .. target, "P8 mudslide: asthma %s and water is 2", asthma)
  end
  wSk(rec, "mudslide", "P8: needs asthma 0.5 or more (%s) and water 2 (%s)", asthma, r.water)

  --=== MODE-SPECIFIC BRANCHES ===--
  if mode == "salve" then
    return magi.offense.selectSalveSpell(rec)
  end
  if mode == "group" then
    return magi.offense.selectGroupSpell(rec)
  end
  -- A mode no key sets (an old saved value): the fire route.
  return magi.offense.selectFireRoute(rec)
end

-- The round's spell. Writes the stale-burn reset pickSpell only reads, then sends the two
-- picks that are not plain commands. nil when the stormhammer went out through magi.storm.
function magi.offense.selectSpell()
  local st = magi.offense.state
  if magi.offense.getAffProb("burning") == 0 then
    st.burns = 0
    st.conflagrated = false
    tburns = 0
  end
  -- The two notes that only a round SENT writes (pickSpell has no side effects): cc's lock clock, and the efreeti
  -- reminder once per target when xx starts on it.
  if st.mode == "lock" then magi.offense.noteLockRound() end
  if st.mode == "fire" then magi.offense.efreetiRemind(); magi.offense.noteFirePath() end
  if st.mode == "water" or st.mode == "lock" then magi.offense.noteGlaciateRound() end
  local spell = magi.offense.pickSpell(true)
  if spell == magi.offense.WATERROUTE then
    return magi.offense.selectWaterRouteSpell()
  end
  if spell == magi.offense.STORM then
    if magi.storm and magi.storm.fire then
      magi.storm.selectTargets()
      magi.storm.fire()   -- it records the names (stormSent); 022's cast line stamps them, as for the aliases' sends
      return nil -- storm.fire sends directly
    end
    magi.offense.stormSent({ target })
    return "cast stormhammer at " .. target
  end
  return spell
end

----------------------------------------------------------------
-- The calcified torso (v4.7.616): what Pharaus's routes read
----------------------------------------------------------------
-- EMANATION earth: "your target's torso will become calcified. Additionally, if cast against someone with serious
-- internal trauma, your foe shall be slain outright." (Elementalism.wiki:242). The game's record: cured only by
-- "Apply Restoration To Body"; not cured in time, the torso takes the next level of damage
-- (kb/raw/live/affliction_show/calcifiedtorso.txt). So the emanation either takes the target's salve balance (they
-- cure it: the freezes stick) or climbs their torso damage to serious trauma, where the next one slays (Pharaus).
--
-- enamation/004 records it in V3 on the emanation's own line, since our log shows no other line after one
-- (kb/raw/logs/ours/2026-12-02_104923_Harkon.log, 10:50:33.904: no "calcification setting in" row). The target's
-- restoration erases it (393, 4 s after the application, 6.5 s when scalded). st.calcifiedTorso is 026's torso
-- line, which no capture shows; either one counts.
function magi.offense.torsoCalcified()
  return (magi.offense.state.calcifiedTorso or magi.offense.hasAff("calcifiedtorso")) and true or false
end

-- A name on a line is our target's, in any case (as isTargeted compares). Every note below counts only our target:
-- an ally's lines, or a line about somebody else in the room, change nothing (plan S, item 7).
local function isOurs(who)
  return type(who) == "string" and type(target) == "string" and target ~= "" and who:lower() == target:lower()
end
magi.offense.isOurs = isOurs

-- Seconds since the emanation that started the calcification now believed; nil without one on our target.
function magi.offense.calcifyAge()
  local st = magi.offense.state
  if not st.calcifyAt or not isOurs(st.calcifyWho) then return nil end
  return getEpoch() - st.calcifyAt
end

-- The emanation line on our target (enamation/004; 026's torso line too). A torso already believed calcified keeps
-- the stamp of the emanation that started it, so "not cured" counts from the first one.
function magi.offense.noteCalcify(who)
  local st = magi.offense.state
  if not isOurs(who) then return end
  if not (magi.offense.torsoCalcified() and isOurs(st.calcifyWho) and st.calcifyAt) then
    st.calcifyAt, st.calcifyWho = getEpoch(), who
    -- A FRESH calcification: one more salve window the glaciate route gets (glaciateStalled). A re-emanation at a
    -- torso not cured is the torso kill, not a window. The count has an owner (the second review, item G): a target
    -- change that skipped reset() (the basher on) must not hand the old target's windows to the new one.
    if not isOurs(st.calcificationsWho) then st.calcifications, st.calcificationsWho = 0, who end
    st.calcifications = (st.calcifications or 0) + 1
    st.torsoKills = 0
  else
    -- An earth emanation at a torso not cured: one torso kill spent on this calcification (torsoKillOk).
    st.torsoKills = (st.torsoKills or 0) + 1
  end
end

-- 393's restoration timers erase calcifiedtorso from V3 when the target's restoration is done; the route's own
-- beliefs go with it (review item 2): st.calcifiedTorso (026's line) and the calcify stamp, so torsoUncured and the
-- salve window do not read a cured torso. Only for our target.
function magi.offense.noteTorsoCured(who)
  local st = magi.offense.state
  if not isOurs(who) then return end
  st.calcifiedTorso = false
  if isOurs(st.calcifyWho) then st.calcifyAt, st.calcifyWho = nil, nil end
end

-- THE TORSO KILL IS TIMED, NOT TRACKED. lb[<name>].hits.torso (limb/002) counts torso damage, but only the weapon
-- classes' lines feed it (no mage/ file and no Magi trigger writes it), and no line for a completed calcification is
-- captured. So "not cured" is the 10 s rule below, and every pick that rests on it says so.
magi.offense.TORSO_UNVERIFIED = "UNVERIFIED: no line shows their torso damage; the torso is still believed calcified 10 s after the emanation"

-- Pharaus: "if they don't cure emanation earth (calcified torso) ... that is a cue for you to EZ kill them". A
-- restoration ends it 4 to 6.5 s after the application (393), so one still believed torsoUncuredAfter (10) s
-- after the emanation was not applied for.
function magi.offense.torsoUncured()
  local age = magi.offense.calcifyAge()
  return (age ~= nil and age >= magi.offense.config.torsoUncuredAfter and magi.offense.torsoCalcified()) and true or false
end

-- THE TORSO KILL HAS A LIMIT (the second review, item E). The kill is timed, not tracked (TORSO_UNVERIFIED), so a
-- torso still believed calcified kept vv (and xx, cc, P6) emanating earth for good. torsoKillMax (2) earth emanations
-- per calcification stamp (noteCalcify counts them on enamation/004's line); after that the route goes on. Returns ok
-- and the reason for the decision log.
function magi.offense.torsoKillOk()
  if not magi.offense.torsoUncured() then return false, "the torso is not believed calcified 10 s on" end
  local n, max = magi.offense.state.torsoKills or 0, magi.offense.config.torsoKillMax
  if n >= max then
    return false, string.format("%s earth emanations at this torso not cured already (torsoKillMax %s): the route goes on", n, max)
  end
  return true, string.format("%s of %s torso kill emanations spent", n, max)
end

-- 393: the target rubbed a salve on the torso or body. `lasts` is the salve balance 393 itself gave the row when it
-- can be a RESTORATION (a calcified torso, hypothermia, a broken torso: 3.5 s, 6.5 s scalded or in timeflux); nil for
-- any other salve (mending for a burn, epidermal for anorexia), which keeps only the ordinary salve balance,
-- config.salveShort (0.92 s, the median of 203, kb/mechanics/clocks.md) x1.5 scalded (target_salveSlow). Review item 1.
-- Never re-stamped while the window of an earlier application is open: an application inside a restoration is a
-- bluff that cures nothing, and the balance counts from the FIRST (kb/afflictions/cure-channels.md, "A salve inside a
-- restoration is a bluff"). 393 also stops at its own bluff test before it calls this.
-- Returns the application's token (st.salveSeq) when it stamped the window, for 393's restoration timers
-- (salveVoided); nil when it did not. The row itself is stamped either way (salveRowAt), for 025's mending test.
local function ordinarySalve()
  local st = magi.offense.state
  local slow = (st.scalded or magi.offense.hasAff("scalded")) and 1.5 or 1
  return magi.offense.config.salveShort * slow
end

function magi.offense.noteTargetSalve(who, lasts)
  if not isOurs(who) then return end
  local st = magi.offense.state
  local now = getEpoch()
  st.salveRowAt, st.salveRowWho, st.salveRowSeq = now, who, nil
  if st.salveAt and isOurs(st.salveWho) and st.salveLasts and now - st.salveAt < st.salveLasts then return end
  st.salveAt, st.salveWho = now, who
  st.salveRestoration = type(lasts) == "number" and lasts > 0
  st.salveLasts = st.salveRestoration and lasts or ordinarySalve()
  st.salveSeq = (st.salveSeq or 0) + 1
  st.salveRowSeq = st.salveSeq
  return st.salveSeq
end

-- True when a torso/body salve row of our target came at most mendingPairWithin (0.3) s ago.
function magi.offense.salveRowJustBefore(who)
  local st = magi.offense.state
  if not (isOurs(who) and st.salveRowAt and isOurs(st.salveRowWho)) then return false end
  local since = getEpoch() - st.salveRowAt
  return since >= 0 and since <= magi.offense.config.mendingPairWithin
end

-- A BODY MENDING READ AS A RESTORATION (the second review, item B). enamation/004 records calcifiedtorso in V3 on
-- every earth emanation, so 393 reads "<T> takes some salve from a vial and rubs it on his body." as a restoration
-- (3.5 to 6.5 s) and erases the torso when its timer runs. The row is the same for a mending, and the game shows which
-- it was on the next row: "The fires consuming <T> diminish somewhat." (kb/raw/logs/2026-10-19_tabethys_magi-group_
-- kalys_o6UKnyyy.txt:412-413). 025 calls this on that row: when it comes within mendingPairWithin s of the row that
-- stamped the window, the window is an ordinary salve's and 393's timers for that application do nothing (salveVoided).
function magi.offense.noteMendingRow(who)
  local st = magi.offense.state
  if not magi.offense.salveRowJustBefore(who) then return false end
  if st.salveRowSeq and st.salveRowSeq == st.salveSeq then
    st.salveRestoration = false
    st.salveLasts = ordinarySalve()
    st.salveVoidSeq = st.salveSeq
  end
  return true
end

-- 393's restoration timers ask this with the token noteTargetSalve gave them.
function magi.offense.salveVoided(token)
  return token ~= nil and magi.offense.state.salveVoidSeq == token
end

-- THE FREEZE PHASE (plan S): the glaciate route's freezes have begun on this target. Our earth emanation on it in the
-- last freezePhaseFor (20) s (the setup is done), or a freeze stage already held (insulation stripped, shivering).
-- Our last earth emanation on OUR target (the second review, item G: the stamp has an owner); nil otherwise.
local function earthEmanatedAt()
  local st = magi.offense.state
  return isOurs(st.earthEmanatedWho) and st.earthEmanatedAt or nil
end

function magi.offense.freezePhase()
  local em = earthEmanatedAt()
  if em and getEpoch() - em < magi.offense.config.freezePhaseFor then return true, "the torso emanation is in" end
  if magi.offense.getAffProb("nocaloric") >= 0.5 then return true, "their insulation is stripped" end
  if magi.offense.getAffProb("shivering") >= 0.5 then return true, "they shiver" end
  return false
end

-- THE SALVE WINDOW the glaciate route freezes in (plan S, items 3 and the sim's finding): the freezes stick only while
-- their SALVE channel is blocked or busy, because CALORIC is a salve: it cures shivering and frozen (AFFLICTION SHOW)
-- and raises INSULATION again, which server-side curing keeps up as a defence (kb/curing/server-side-curing.md,
-- "Defence upkeep"). Opened by what we SEE, never by a time alone. Returns true and the reason, or false.
--   * they applied to the torso or body (393) and its salve balance is still spent (busy): a restoration's 3.5 to
--     6.5 s, or an ordinary salve's 0.92 s (x1.5 scalded) (noteTargetSalve);
--   * our earth emanation is under calcifyWindow (8) s old AND the torso is still calcified: the restoration it asks
--     for comes first (busy). A torso 393 saw cured opens nothing (review item 2);
--   * slickness, once the freeze phase has begun: a salve slides off (blocked). Before the phase a mudslide's
--     slickness is the setup's, and a freeze there is a stage they caloric back before the emanation.
-- Shivering alone opens nothing (planA did): a free salve channel cures it with one caloric.
function magi.offense.freezeWindow()
  local st = magi.offense.state
  if st.salveAt and isOurs(st.salveWho) and st.salveLasts then
    local since = getEpoch() - st.salveAt
    if since < st.salveLasts then
      return true, string.format("they applied to the torso or body %.1f s ago (%s: salve balance %.2f s)", since,
        st.salveRestoration and "a restoration" or "an ordinary salve", st.salveLasts)
    end
  end
  local age = magi.offense.calcifyAge()
  if age ~= nil and age < magi.offense.config.calcifyWindow and magi.offense.torsoCalcified() then
    return true, string.format("our earth emanation is %.1f s old (under %s s): their restoration comes first", age, magi.offense.config.calcifyWindow)
  end
  if magi.offense.getAffProb("slickness") >= 0.5 then
    local phase, why = magi.offense.freezePhase()
    if phase then return true, "slickness: a caloric slides off (" .. why .. ")" end
  end
  return false
end

-- vv's one slickness refresh per freeze phase is spent: a mudslide of ours on this target since our last earth
-- emanation (or in the last freezePhaseFor s, without one).
function magi.offense.refreshSpent()
  local st = magi.offense.state
  if not (st.mudslideAt and isOurs(st.mudslideWho)) then return false end
  local em = earthEmanatedAt()
  if em then return st.mudslideAt > em end
  return getEpoch() - st.mudslideAt < magi.offense.config.freezePhaseFor
end

-- One freeze stage in the window. INSULATION first: at water 3 EMANATION water strips it or adds a freeze level, and
-- disrupts (WIKI :242), where a freeze at the capped water grows only air; else FREEZE (its first stage is the strip,
-- WIKI :304). ERODE also strips insulation, but which defence it takes when several are up is not captured, so it is
-- not used for this.
function magi.offense.freezeStep(rec, route, why)
  local r = magi.resonance
  local t = target
  local insulated = magi.offense.getAffProb("nocaloric") < 0.5
  if insulated and r.water == 3 then
    return wGo(rec, "cast emanation at " .. t .. " water", "%s: the salve window (%s), insulation up and water 3: emanation water strips it (or adds a freeze level) and disrupts", route, why)
  end
  return wGo(rec, "cast freeze at " .. t, "%s: freeze, in the salve window (%s); insulation %s, shivering %s", route, why,
    insulated and "up" or "stripped", magi.offense.getAffProb("shivering"))
end

-- P5's free scintilla under a shalestorm (shared by salve and group mode and xx's path 1).
function magi.offense.scintillaReady(burns)
  local st, r = magi.offense.state, magi.resonance
  burns = burns or magi.offense.liveBurns()
  return (st.shalestorm and not magi.offense.torsoCalcified() and not st.scintillaSpark
    and r.earth >= 2 and burns < 5 and not (burns >= 2 and r.fire >= 2)) and true or false
end

-- xx casts ONE scintilla per shalestorm (plan S): the spark line of a scintilla on our target since the storm began.
-- "while no burn is up" (planA) cast it twice, as a scalded target mends the spark's burn before the next round.
function magi.offense.scintillaThisStorm()
  local st = magi.offense.state
  if not (st.scintillaAt and isOurs(st.scintillaWho)) then return false end
  return (not st.shalestormAt) or st.scintillaAt >= st.shalestormAt
end

----------------------------------------------------------------
-- Our casts, stamped on their lines (plan S): the planes they draw on, and what the routes count
----------------------------------------------------------------
-- The planes each spell draws on (magi.md, "Elementalism Spells"; channels WIKI). A cast raises each by one level and
-- restarts its fade clock, also at a capped plane (OURS, magi.md "How fast it fades").
local CHANNELS = {
  magma = { "earth", "fire" }, bombard = { "air", "earth" }, mudslide = { "earth", "water" },
  dehydrate = { "fire", "water" }, firelash = { "fire" }, fulminate = { "air", "fire" }, freeze = { "air", "water" },
  hypothermia = { "air", "water" }, glaciate = { "air", "water" }, shalestorm = { "earth" },
}
magi.offense.CHANNELS = CHANNELS

-- One of our casts landed (021_Spell_Outcomes, 023, magi_offense_tracking/010, enamation/004). `name` is the spell
-- ("emanation earth" for an emanation). The plane stamps are ours whoever the target is; the rest only for our target.
-- 001_Resonance also stamps a plane whenever charstats shows it grow, which catches the spells no line here names.
function magi.offense.noteCast(name, who)
  local now = getEpoch()
  magi.resonanceAt = magi.resonanceAt or {}
  for _, p in ipairs(CHANNELS[name] or {}) do magi.resonanceAt[p] = now end
  if not isOurs(who) then return end
  local st = magi.offense.state
  if name == "firelash" then st.firelashAt, st.firelashWho = now, who
  elseif name == "mudslide" then st.mudslideAt, st.mudslideWho = now, who
  elseif name == "shalestorm" then st.shalestormAt, st.shalestormWho = now, who
  elseif name == "scintilla" then st.scintillaAt, st.scintillaWho = now, who
  elseif name == "emanation earth" then st.earthEmanatedAt, st.earthEmanatedWho = now, who
  end
end

-- Seconds since the last cast that drew on `plane`; nil when we saw none (no evidence: no refresh).
function magi.offense.planeAge(plane)
  local at = magi.resonanceAt and magi.resonanceAt[plane]
  return at and (getEpoch() - at) or nil
end

-- THE PLANE REFRESH (plan S, item 2; Kimi). A kill gate that waits on a plane at 2 or 3 loses it 8.4 s at the
-- earliest after the last cast on it. When that cast is planeRefreshAfter (6.25) s old and the round's spell does not
-- draw on the plane, the route's cheapest spell that does goes instead: FIRELASH for fire (the only fire-only spell;
-- its burn is what the conflagration also wants) and MUDSLIDE for earth (2.3 s base; magma is the other 2.3 s earth
-- spell, and the routes do not recast it on a scalded target). cc has none: its phase 2 lets water fade from 3 to 2
-- on purpose, and its finisher's spells draw on air and water themselves.
local REFRESHER = { fire = "firelash", earth = "mudslide" }

local function staleNeed(spell, needs)
  local r = magi.resonance
  local name = spellName(spell)
  local own = {}
  for _, p in ipairs(CHANNELS[name] or {}) do own[p] = true end
  local em = name:match("^emanation (%a+)$")
  if em then own[em] = true end
  for _, p in ipairs(needs) do
    local age = magi.offense.planeAge(p)
    if REFRESHER[p] and (r[p] or 0) >= 2 and age and age >= magi.offense.config.planeRefreshAfter and not own[p] then
      return p, age
    end
  end
end

-- A build pick that keeps the planes in `needs` alive: the refresher when one is going stale, else `spell`.
local function goBuild(rec, route, needs, spell, why, ...)
  local p, age = staleNeed(spell, needs)
  if p then
    wSk(rec, spellName(spell), "%s: it does not draw on %s, which the kill gate needs", route, p)
    return wGo(rec, "cast " .. REFRESHER[p] .. " at " .. target, "%s plane refresh: %s %s was last cast on %s s ago (it fades 8.4 s at the earliest after one); %s draws on it, %s does not",
      route, p, magi.resonance[p], string.format("%.1f", age), REFRESHER[p], spellName(spell))
  end
  return wGo(rec, spell, why, ...)
end

----------------------------------------------------------------
-- The health the kill decisions read (plan S, item 5)
----------------------------------------------------------------
-- Only a reading stamped for THIS target (698's ASSESS, or a friend's call through ataxia_targetHealthCalled in
-- 016_Targeting_Functions: targetHPKnown), and its age. getTargetHP let a targetHealth with no time count, and
-- general/001 writes targetHealth from a glance at anyone. The other kill decisions read killHealth (below).
function magi.offense.killHP()
  if not magi.offense.targetHPKnown() then return nil end
  return ataxiaTemp.lastAssess, getEpoch() - ataxiaTemp.lastAssessAt
end

-- Destroy: at or under destroyFreshAt (40, the wiki's and Pharaus's figure) from a reading at most destroyFreshAge (2)
-- s old, which every round's ASSESS gives; under destroyThreshold (35) from one at most destroyMaxAge (8) s old (the
-- target may have sipped since); else not at all. Returns ok, health, age.
function magi.offense.destroyHealth()
  local c = magi.offense.config
  local hp, age = magi.offense.killHP()
  if not hp then return false, nil, nil end
  if age <= c.destroyFreshAge and hp <= c.destroyFreshAt then return true, hp, age end
  if age <= c.destroyMaxAge and hp < c.destroyThreshold then return true, hp, age end
  return false, hp, age
end

-- THE HEALTH EVERY OTHER KILL DECISION READS (the plan S review, item 3): stormhammer (P2's shield kill, P4, xx, vv,
-- cc, group mode) and cc's earth kill. A reading stamped for THIS target at most killMaxAge (8) s old, else nil: no
-- reading, no kill branch. getTargetHP let an untimed targetHealth count, which general/001 writes from a glance at
-- anyone. Returns the health (or nil) and its text for the decision log.
function magi.offense.killHealth()
  local hp, age = magi.offense.killHP()
  if hp and age <= magi.offense.config.killMaxAge then return hp, string.format("%s%% (%.1f s old)", hp, age) end
  if hp then return nil, string.format("none: the reading of %s%% is %.1f s old (over %s s)", hp, age, magi.offense.config.killMaxAge) end
  return nil, "none: no reading of this target"
end

-- THE STORMHAMMER'S EXIT (the sim's trace, vv at eq 0.779, S1 seed 1000005: from 25% every round was a stormhammer,
-- about 4.7 s of equilibrium each, for 38 s, and the target's sips kept pace: 25 -> 19 -> 27 -> 25 -> 23 -> 21 -> 19
-- -> 17, no kill, and no route went on). A stormhammer is cast again only when it is the first at this target, or the
-- stamped reading taken AFTER our last one is lower than the one before it. Otherwise the route goes on (its own
-- setup, conflagrate, destroy, glaciate), and the stormhammer is tried again stormhammerRetryAfter (10) s after the
-- last. Every kill site asks this (P2's shield kill, P4, xx, vv, cc, group mode). Returns ok and the reason with the
-- two readings, for the decision log.
function magi.offense.noteStorm(who)
  if not isOurs(who) then return end
  local st = magi.offense.state
  st.stormAt, st.stormWho = getEpoch(), who
  st.stormHpBefore = (magi.offense.killHealth())
end

-- STAMPED ON THE CAST LINE, NOT AT THE SEND (the second review, item D; .claude/AGENTS.md "Stamp on the confirmation
-- line"). The send (005 magi.storm.fire, or selectSpell's fallback) records the names here; 022's "The sky above grows
-- dark as you call upon powerful magics." stamps them (noteStormCast). A round that `queue addclearfull` replaced, or
-- one the game refused, gives no line, so it blocks nothing for 10 s.
function magi.offense.stormSent(names)
  magi.offense.state.stormPending = { names = names, at = getEpoch() }
end

function magi.offense.noteStormCast()
  local st = magi.offense.state
  local p = st.stormPending
  st.stormPending = nil
  if not (p and type(p.names) == "table") then return end
  if getEpoch() - p.at > magi.offense.config.stormPendingFor then return end
  for _, name in ipairs(p.names) do magi.offense.noteStorm(name) end
end

-- OUR TARGET IN THE ROOM (the second review, item D). 005 casts at the others in the room when our target is not
-- there, and noteStorm never stamps it, so every press picked the stormhammer again. In the room = gmcp lists it
-- (magi.storm.targetInRoom, ataxia.playersHere) or a line of theirs set targetIshere (a hidden target gmcp may not list,
-- kb/CONFLICTS.md #38, still cures in our sight).
function magi.offense.targetHere()
  if targetIshere == true then return true end
  if type(target) ~= "string" or target == "" then return false end
  if magi.storm and magi.storm.targetInRoom then return magi.storm.targetInRoom() and true or false end
  if type(ataxia) == "table" and type(ataxia.playersHere) == "table" then   -- 005 not loaded: its rule
    for _, person in pairs(ataxia.playersHere) do
      if type(person) == "string" and person:lower() == target:lower() then return true end
    end
  end
  return false
end

function magi.offense.stormOk()
  local st = magi.offense.state
  if not magi.offense.targetHere() then
    return false, "our target is not in the room (gmcp does not list it and no line of theirs since): a stormhammer would go at the others"
  end
  if not (st.stormAt and isOurs(st.stormWho)) then return true, "the first stormhammer at this target" end
  local hp = magi.offense.killHealth()
  local at = ataxiaTemp and ataxiaTemp.lastAssessAt
  local after = (hp and type(at) == "number" and at > st.stormAt) and hp or nil
  local before = st.stormHpBefore
  local function pct(v) return v and (v .. "%") or "none" end
  if after and before and after < before then
    return true, string.format("the last stormhammer lowered the reading: %s before it, %s after", pct(before), pct(after))
  end
  local since = getEpoch() - st.stormAt
  local retry = magi.offense.config.stormhammerRetryAfter
  if since >= retry then
    return true, string.format("a retry: the last stormhammer (%.1f s ago, %s s or more) did not lower the reading: %s before it, %s after",
      since, retry, pct(before), pct(after))
  end
  return false, string.format("the last stormhammer (%.1f s ago) did not lower the reading: %s before it, %s after; the route goes on, a retry %s s after it",
    since, pct(before), pct(after), retry)
end

----------------------------------------------------------------
-- The frozen finisher (vv and cc, v4.7.616): Pharaus's [1]
----------------------------------------------------------------
-- kb/raw/players/magi-pharaus-lock-2026-12-04.txt, "[1] FINISHER": frozen with water and air at 2 -> glaciate if
-- hypothermic, fully locked or under 60%, else hypothermia. His written path: "Freeze 3x > Hypothermia > Glaciatex2".
-- "Hypothermia requires air2/water2 to do so does glaciate" (PLAYER, kb/CONFLICTS.md #31): he tests == 2, we >= 2,
-- and under 2 we freeze, which grows both (as ww does). The health is killHP: a reading of this target at most 30 s
-- old (targetHPKnown); without one, hypothermia first.
local LOCK3 = { "asthma", "slickness", "anorexia" }

function magi.offense.lockReadyProb()
  if getStateProbabilityV3 then return getStateProbabilityV3(LOCK3) end
  local p = 1
  for _, aff in ipairs(LOCK3) do p = p * magi.offense.getAffProb(aff) end
  return p
end

function magi.offense.frozenFinisher(rec, route)
  local r = magi.resonance
  local t = target
  if r.water < 2 or r.air < 2 then
    return wGo(rec, "cast freeze at " .. t, "%s finisher: frozen, but water %s and air %s: hypothermia and glaciate need 2 and 2", route, r.water, r.air)
  end
  if magi.offense.getAffProb("hypothermia") >= 0.5 then
    return wGo(rec, "cast glaciate at " .. t, "%s finisher: frozen and hypothermic", route)
  end
  if magi.offense.lockReadyProb() >= 0.5 then
    return wGo(rec, "cast glaciate at " .. t, "%s finisher: frozen, and asthma, slickness and anorexia hold together: no caloric reaches them", route)
  end
  local hp, age = magi.offense.killHP()
  if hp and hp < magi.offense.config.glaciateBelow then
    return wGo(rec, "cast glaciate at " .. t, "%s finisher: frozen and health %s%% (a reading %s s old) is under %s%%", route, hp, string.format("%.1f", age), magi.offense.config.glaciateBelow)
  end
  return wGo(rec, "cast hypothermia at " .. t, "%s finisher: frozen, health %s (%s%% or more, or no reading of this target): hypothermia first, so they cannot cure frozen",
    route, hp and (hp .. "%") or "unknown", magi.offense.config.glaciateBelow)
end

----------------------------------------------------------------
-- xx: Pharaus's fire path (v4.7.616; plan S)
----------------------------------------------------------------
-- kb/raw/players/magi-pharaus-paths-2026-12-04.txt, "Fire Path":
--   1: magma > bombard > shalestorm > scintilla (with immolation) > dehydrate > firelash > conflagrate > emanation
--      fire > firelash > destroy below 40%.
--   2: magma > bombard > shalestorm > mudslide > firelash > emanation earth > firelash > conflagrate > emanation fire
--      > firelash or destroy.
-- "i'm not burning fire3 early, i'm holding it to use to bury conflagrate, because em fire gives 2 stacks of burning
-- if you conflagrate then give emanation fire you're at 4 burning, then you just keep pounding on firelash". He also
-- says "Have efreeti summoned": the efreeti's ignitions are what make holding fire 3 pay. So fire 3 before the
-- conflagration with burns under 2 is held (FIRELASH) only while an efreeti ignited the target in the last
-- efreetiHoldFor (10) s; without one, EMANATION FIRE gives the two burns at once (the old tree's move, which won
-- scenarios S2, S4 and S6 in the debate's sim), and the route builds fire back to 2 and conflagrates.
-- Path 1 "can fail depending on how they cure burns/broken limbs. If they prio burns over broken limbs then path 1
-- there won't work at all": path 2 starts after variantAfterBurnCures (1) burn mendings while a limb stays broken
-- (noteBurnCure, 025). Every step reads the live state; nothing counts steps.

-- 025's "The fires consuming <T> diminish somewhat." on our target, before the conflagration: a mending spent on a
-- burn. With a broken limb up (V3 at 0.5 or more: the review's item 4; hasAff's 30% let one uncertain branch count)
-- it chose the burn over the limb. The count lapses burnCureExpire (20) s after the last one it took (firePath).
-- ONLY A MENDING COUNTS (the second review, item C): the same row follows a tree, a class cure or any other burn cure,
-- which is no choice of burns over limbs. A mending is their body salve row (393, noteTargetSalve) at most
-- mendingPairWithin (0.3) s before it (kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt:412-413).
function magi.offense.noteBurnCure(who)
  local st = magi.offense.state
  if not isOurs(who) or st.conflagrated then return end
  if not magi.offense.salveRowJustBefore(who) then return end
  local limb = false
  for _, l in ipairs({ "brokenleftleg", "brokenrightleg", "brokenleftarm", "brokenrightarm" }) do
    if magi.offense.getAffProb(l) >= 0.5 then limb = true; break end
  end
  if not limb then return end
  local now = getEpoch()
  local lapsed = st.burnsOverLimbsAt and now - st.burnsOverLimbsAt > magi.offense.config.burnCureExpire
  if not isOurs(st.burnsOverLimbsWho) or lapsed then st.burnsOverLimbs, st.burnsOverLimbsWho = 0, who end
  st.burnsOverLimbs = (st.burnsOverLimbs or 0) + 1
  st.burnsOverLimbsAt = now
end

-- 1 or 2: the fire path for this target, and why. Path 2 while the burn mendings over a broken limb reach
-- variantAfterBurnCures and the last one is under burnCureExpire (20) s old.
function magi.offense.firePath()
  local st = magi.offense.state
  local c = magi.offense.config
  if not isOurs(st.burnsOverLimbsWho) or (st.burnsOverLimbs or 0) < (c.variantAfterBurnCures or 1) then
    return 1, "they have not cured a burn before a broken limb"
  end
  local since = getEpoch() - (st.burnsOverLimbsAt or 0)
  if since > c.burnCureExpire then
    return 1, string.format("their last burn mending over a broken limb is %.1f s old (over %s s): path 2 lapsed", since, c.burnCureExpire)
  end
  return 2, string.format("%s burn mending(s) over a broken limb, the last %.1f s ago", st.burnsOverLimbs, since)
end

-- The send path's echo when the fire path changes on a target (selectSpell): the switch to path 2 and the return.
function magi.offense.noteFirePath()
  local st = magi.offense.state
  local path, why = magi.offense.firePath()
  local was = isOurs(st.firePathWho) and st.firePathWas or 1
  st.firePathWas, st.firePathWho = path, target
  if path == was or not weAreMagi() then return end
  if path == 2 then
    magi.offense.echo("<orange_red>" .. target .. " cures burns before broken limbs: xx goes to fire path 2 (mudslide, firelash, emanation earth): " .. why .. ".")
  else
    magi.offense.echo("<orange_red>xx goes back to fire path 1 on " .. target .. ": " .. why .. ".")
  end
end

-- 025's efreeti line, "<T> bursts into flame as a fiery efreeti spins into him.": the line names no owner, so another
-- Magi's efreeti counts too. Stamped per target (the fire 3 hold and the reminder read only our target's).
function magi.offense.noteEfreeti(who)
  local st = magi.offense.state
  local now = getEpoch()
  if type(who) == "string" then
    st.efreetiAt = type(st.efreetiAt) == "table" and st.efreetiAt or {}
    st.efreetiAt[who:lower()] = now
  end
end

-- Seconds since an efreeti ignited our target; nil when none was seen.
function magi.offense.efreetiAge()
  local st = magi.offense.state
  if type(st.efreetiAt) ~= "table" or type(target) ~= "string" then return nil end
  local at = st.efreetiAt[target:lower()]
  return at and (getEpoch() - at) or nil
end

-- ONCE PER SESSION (the second review, item F; it was once per target), on an xx round sent while no efreeti ignited
-- OUR target in efreetiRemindAfter (30) s. An efreeti line on another name (an enemy's efreeti on our ally) says
-- nothing about ours, so it no longer hides the reminder. No summon is sent: the summon and its syntax are the
-- player's (UNVERIFIED: AB gives the efreeti "Syntax: None").
function magi.offense.efreetiRemind()
  local st = magi.offense.state
  if st.efreetiReminded or type(target) ~= "string" or target == "" then return end
  local age = magi.offense.efreetiAge()
  if age and age < magi.offense.config.efreetiRemindAfter then return end
  st.efreetiReminded = true
  magi.offense.echo("<orange_red>No efreeti seen: ELEMENTAL SUMMON efreeti (the ashbeast instead lets DESTROY pass a starburst)")
end

-- One preparatory firelash per earth setup (plan S, item 3; Codex): at earth 3 with no burn the setup firelashes
-- first, and a target that mends each burn at once kept it firelashing for good. One firelash of ours on this target
-- in the last setupFirelashWithin (10) s and since our last earth emanation is the one; then the emanation goes.
function magi.offense.setupFirelashSpent()
  local st = magi.offense.state
  if not (st.firelashAt and isOurs(st.firelashWho)) then return false end
  if getEpoch() - st.firelashAt > magi.offense.config.setupFirelashWithin then return false end
  local em = earthEmanatedAt()
  return (not em) or st.firelashAt > em
end

-- Path 2's earth steps, shared with vv's setup: mudslide at earth 2 (earth 3, slickness, prone), one firelash at
-- earth 3 while no burn is up, then emanation earth. The firelash keeps earth alive (goBuild).
local function earthSetup(rec, route, r, burns)
  local t = target
  if r.earth == 2 then
    return wGo(rec, "cast mudslide at " .. t, "%s: earth 2, the mudslide makes it 3 (slickness, prone, cracked ribs)", route)
  end
  if burns == 0 and not magi.offense.setupFirelashSpent() then
    return goBuild(rec, route, { "earth" }, "cast firelash at " .. t, "%s: earth 3 and no burn yet: one firelash first (ablaze, fire), then the emanation", route)
  end
  if burns == 0 then
    return wGo(rec, "cast emanation at " .. t .. " earth", "%s: earth 3; the setup's one firelash went and its burn is cured: emanation earth now", route)
  end
  return wGo(rec, "cast emanation at " .. t .. " earth", "%s: earth 3 with a burn up: emanation earth calcifies the torso and takes their salve balance", route)
end

function magi.offense.selectFireRoute(rec)
  local r = magi.resonance
  local st = magi.offense.state
  local t = target
  local hp, hpText = magi.offense.killHealth()
  local burns = magi.offense.liveBurns()
  local conflagrated = st.conflagrated and burns > 0
  local path, pathWhy = magi.offense.firePath()
  local scalded = st.scalded or magi.offense.hasAff("scalded")
  local route = "fire path " .. path
  wSk(rec, "fire path " .. (3 - path), "%s: %s", route, pathWhy)
  local FIRE = { "fire" }

  local stormGo, stormWhy = magi.offense.stormOk()
  if hpAtMost(hp, magi.offense.config.stormhammerThreshold) and stormGo then
    return wGo(rec, magi.offense.STORM, "%s stormhammer kill: health %s is at or under %s%%; %s", route, hpText, magi.offense.config.stormhammerThreshold, stormWhy)
  end
  wSk(rec, "stormhammer", "%s: health %s (at or under %s%% needed); %s", route, hpText, magi.offense.config.stormhammerThreshold, stormWhy)

  -- The old P3, kept: a target that is frozen AND hypothermic (an ally's work, or ours) cannot cure frozen, and a
  -- glaciate does "terrible damage upon those that are already frozen" (Elementalism.wiki:218). The fire route lays
  -- neither itself.
  if magi.offense.getAffProb("frozen") >= 0.5 and magi.offense.getAffProb("hypothermia") >= 0.5 and r.water >= 2 and r.air >= 2 then
    return wGo(rec, "cast glaciate at " .. t, "%s: frozen, hypothermic and water %s / air %s are 2 or more: a free glaciate", route, r.water, r.air)
  end

  -- AFTER THE CONFLAGRATION: bury it. Emanation fire at fire 3 (two burns), else firelash (a burn, a fire level).
  if conflagrated then
    if r.fire == 3 then
      return wGo(rec, "cast emanation at " .. t .. " fire", "%s: conflagrated and fire 3: emanation fire adds two burns (%s now)", route, burns)
    end
    return wGo(rec, "cast firelash at " .. t, "%s: conflagrated, fire %s: firelash keeps the burns up (%s) and builds fire toward the emanation", route, r.fire, burns)
  end

  if not scalded then
    return wGo(rec, "cast magma at " .. t, "%s: the target is not scalded", route)
  end
  -- Path 2 conflagrates only once the torso emanation has their salve: this target mends burns first, and the
  -- conflagration lasts only while a burn does ("until every ablaze stack is gone", WIKI :230).
  local age = magi.offense.calcifyAge()
  local emanated = magi.offense.torsoCalcified() or (age ~= nil and age < magi.offense.config.calcifyWindow)
  if burns >= 2 and r.fire >= 2 and (path == 1 or emanated) then
    return wGo(rec, "cast conflagrate at " .. t, "%s: burns %s and fire %s are both 2 or more", route, burns, r.fire)
  end
  wSk(rec, "conflagrate", "%s: needs burns 2+ (%s) and fire 2+ (%s)%s", route, burns, r.fire,
    path == 2 and (", and on path 2 the torso emanation first (" .. tostring(emanated) .. ")") or "")

  -- A torso they did not cure: the earth kill comes first (Pharaus: "they die"), torsoKillMax times per calcification.
  local killOk, killWhy = magi.offense.torsoKillOk()
  if r.earth == 3 and killOk then
    return wGo(rec, "cast emanation at " .. t .. " earth", "%s: earth 3 and the calcified torso was not cured: emanation earth again (torso kill, %s; %s)", route, killWhy, magi.offense.TORSO_UNVERIFIED)
  end
  wSk(rec, "emanation earth", "%s torso kill: earth %s; %s", route, r.earth, killWhy)

  -- FIRE 3 BEFORE THE CONFLAGRATION, burns under 2 (they would conflagrate above otherwise).
  if r.fire == 3 and burns < 2 then
    local eAge = magi.offense.efreetiAge()
    if eAge and eAge < magi.offense.config.efreetiHoldFor then
      return wGo(rec, "cast firelash at " .. t, "%s: fire 3 before the conflagration, and an efreeti ignited them %s s ago: hold fire 3 for after it, firelash adds a burn (%s)",
        route, string.format("%.1f", eAge), burns)
    end
    return wGo(rec, "cast emanation at " .. t .. " fire", "%s: fire 3, burns %s, no efreeti ignition on them in %s s: emanation fire gives two burns now; fire is built back to 2 for the conflagration",
      route, burns, magi.offense.config.efreetiHoldFor)
  end

  if path == 2 then
    -- After the emanation earth (calcified, or cured within the window): firelash builds the burns and the fire.
    if emanated then
      return wGo(rec, "cast firelash at " .. t, "%s: the torso emanation is in: firelash to burns 2 and fire 2 for the conflagration (burns %s, fire %s)", route, burns, r.fire)
    end
    if r.earth < 2 then
      return wGo(rec, "cast bombard at " .. t, "%s: earth %s is under 2", route, r.earth)
    end
    if not st.shalestorm and r.earth >= 2 then
      return wGo(rec, "cast shalestorm at " .. t, "%s: shalestorm is down at earth %s", route, r.earth)
    end
    return earthSetup(rec, route, r, burns)
  end

  -- PATH 1. Every build pick keeps fire alive for the conflagration (goBuild).
  if r.earth < 2 and not st.shalestorm then
    return goBuild(rec, route, FIRE, "cast bombard at " .. t, "%s: earth %s is under 2 and shalestorm is down", route, r.earth)
  end
  if not st.shalestorm and r.earth >= 2 then
    return goBuild(rec, route, FIRE, "cast shalestorm at " .. t, "%s: shalestorm is down and earth %s", route, r.earth)
  end
  -- ONE scintilla per shalestorm, as Pharaus casts it.
  if not magi.offense.scintillaThisStorm() and magi.offense.scintillaReady(burns) then
    return goBuild(rec, route, FIRE, "staffcast scintilla at " .. t, "%s: shalestorm is up, earth %s, no scintilla in this storm yet: the spark ignites on its damage", route, r.earth)
  end
  if magi.offense.getAffProb("weariness") < 0.5 then
    return wGo(rec, "cast dehydrate at " .. t, "%s: not weary: dehydrate (nausea, weariness; a weary target burns on the next one)", route)
  end
  return wGo(rec, "cast firelash at " .. t, "%s: firelash to burns 2 and fire 2 (burns %s, fire %s)", route, burns, r.fire)
end

----------------------------------------------------------------
-- vv: Pharaus's glaciate path (v4.7.616; plan S)
----------------------------------------------------------------
-- kb/raw/players/magi-pharaus-paths-2026-12-04.txt, "Glaciate Path":
--   magma > bombard > shalestorm > mudslide > firelash > emanation earth > freeze 3x > hypothermia > glaciate x2
--   (his preferred variant: "shalestorm can destroy shield if they shield after emanation earth").
-- "they need to be scalded and need them off salve with emanation earth to get the freeze to stack". "if they don't
-- cure emanation earth (calcified torso) they won't be off salve balance and this will not work. HOWEVER ... that is
-- a cue for you to EZ kill them ... bombard them till i'm earth 3 emanation earth them, bombard again till earth 3
-- and emanation earth them and they die." Every step reads the live state, so a cure or a fade re-derives it.
-- THE FALLBACK CHAIN (the plan S review, item 6). The sim: against a perfect server-side curer the glaciate route
-- stalls (S-water 0.779: S4 0%, S5 30%, S6 12%, below the fire tree; the lock about 0%). So a target that had
-- glaciateStallWindows (2) fresh calcifications (each one a salve window, noteCalcify) and was never frozen at a round
-- we sent goes to the fire route (selectFireRoute) for the rest of the fight with it. cc already goes to this route
-- after lockGiveUpAfter s without the lock, so cc chains lock -> glaciate -> fire. A window still open gets its
-- chance first. reset() (a target change) starts over. ww is not part of it.
function magi.offense.glaciateStalled()
  local st = magi.offense.state
  if type(target) ~= "string" or target == "" then return false end
  if isOurs(st.stalledWho) then return true, "it stalled earlier on this target" end
  if isOurs(st.frozenSeenWho) or magi.offense.getAffProb("frozen") >= 0.5 then return false end
  local n, need = isOurs(st.calcificationsWho) and (st.calcifications or 0) or 0, magi.offense.config.glaciateStallWindows
  if n < need then return false end
  if magi.offense.freezeWindow() then return false end
  return true, string.format("%s salve windows (fresh calcifications, config.glaciateStallWindows %s) and never frozen", n, need)
end

-- The send path's notes for vv and cc (selectSpell): frozen seen on this target, and the stall made to stay, with one echo.
function magi.offense.noteGlaciateRound()
  local st = magi.offense.state
  if type(target) ~= "string" then return end
  if magi.offense.getAffProb("frozen") >= 0.5 then st.frozenSeenWho = target end
  if isOurs(st.stalledWho) then return end
  local stalled, why = magi.offense.glaciateStalled()
  if not stalled then return end
  st.stalledWho = target
  if weAreMagi() then magi.offense.echo("<orange_red>Glaciate stalled on " .. target .. ": " .. why .. ". The fire route now.") end
end

function magi.offense.selectGlaciateRoute(rec)
  local r = magi.resonance
  local st = magi.offense.state
  local t = target
  local route = "glaciate route"

  if magi.offense.getAffProb("frozen") >= 0.5 then
    return magi.offense.frozenFinisher(rec, route)
  end
  wSk(rec, "glaciate", "%s: the target is not frozen", route)

  local hp, hpText = magi.offense.killHealth()
  local stormGo, stormWhy = magi.offense.stormOk()
  if hpAtMost(hp, magi.offense.config.stormhammerThreshold) and stormGo then
    return wGo(rec, magi.offense.STORM, "%s stormhammer kill: health %s is at or under %s%%; %s", route, hpText, magi.offense.config.stormhammerThreshold, stormWhy)
  end
  wSk(rec, "stormhammer", "%s: health %s (at or under %s%% needed); %s", route, hpText, magi.offense.config.stormhammerThreshold, stormWhy)

  -- THE FALLBACK (the plan S review, item 6): salve windows enough and never frozen: the fire route. Before the torso
  -- kill (the second review, item E): a stalled target bombarded and emanated earth for good under the torso kill.
  local stalled, swhy = magi.offense.glaciateStalled()
  if stalled then
    wSk(rec, "the glaciate route", "glaciate stalled: fire (%s, on %s)", swhy, t)
    return magi.offense.selectFireRoute(rec)
  end

  -- THE TORSO KILL: they did not cure the calcified torso, so they are not off salve and the freezes will not stick.
  -- At most torsoKillMax (2) earth emanations per calcification (torsoKillOk); then the route goes on.
  local killOk, killWhy = magi.offense.torsoKillOk()
  if killOk then
    if r.earth == 3 then
      return wGo(rec, "cast emanation at " .. t .. " earth", "%s torso kill: the calcified torso was not cured, earth 3: emanation earth again (%s; %s)", route, killWhy, magi.offense.TORSO_UNVERIFIED)
    end
    return wGo(rec, "cast bombard at " .. t, "%s torso kill: the calcified torso was not cured: bombard to earth 3 (earth %s; %s; %s)", route, r.earth, killWhy, magi.offense.TORSO_UNVERIFIED)
  end
  wSk(rec, "the torso kill", "%s: %s", route, killWhy)

  -- THE FREEZES, in a salve window we can see.
  local open, why = magi.offense.freezeWindow()
  if open then
    return magi.offense.freezeStep(rec, route, why)
  end
  wSk(rec, "freeze", "%s: no salve window: no application seen, no fresh torso emanation, no slickness in the freeze phase", route)

  -- OUT OF THE WINDOW. Air 3 before frozen: EMANATION air (paralysis, dizziness and a short stun, WIKI :242; a stunned
  -- target cures nothing while it lasts). It spends air that nothing before the finisher needs, and the freezes grow
  -- it back (the finisher needs 2). planA left air at 3 unspent while the route stalled.
  if r.air == 3 then
    return wGo(rec, "cast emanation at " .. t .. " air", "%s: no salve window and air 3, not frozen: emanation air (paralysis, a stun) spends it; the freezes grow it back", route)
  end
  -- The freeze phase has begun and their salve is free: block it. One restoration (6.5 s scalded) does not hold the
  -- strip, the shiver, the freeze and the hypothermia (about 9 s of our casts); a caloric between them undoes a stage.
  -- So MUDSLIDE for slickness, best at WATER 2: water growing into 3 is anorexia (WIKI :62), and with asthma that is
  -- the lock no caloric passes (kb/afflictions/catalog.md: slickness is cured by eating bloodroot, which anorexia
  -- stops, or smoking valerian, which asthma stops; anorexia by the epidermal salve, which slickness stops). Under
  -- water 2 a dehydrate builds it (fire, water); at water 3 the mudslide gives slickness alone.
  -- ONE try per emanation (refreshSpent): a target that smokes or eats the slickness off at once had planA's route
  -- mudsliding for good while nothing hurt them (the sim's stall). Water 3 gives no anorexia, and slickness alone is
  -- smoked off, so then no try: the setup's damage and the next emanation earth (a new window) go on.
  local phase, pwhy = magi.offense.freezePhase()
  if phase and magi.offense.getAffProb("slickness") < 0.5 and r.water < 3 and not magi.offense.refreshSpent() then
    if r.water < 2 then
      return wGo(rec, "cast dehydrate at " .. t, "%s: the freeze phase (%s) and their salve is free: dehydrate to water 2 (now %s), so the mudslide gives anorexia with the slickness", route, pwhy, r.water)
    end
    return wGo(rec, "cast mudslide at " .. t, "%s: the freeze phase (%s) and their salve is free: mudslide for slickness%s (asthma %s)",
      route, pwhy, r.water == 2 and " and anorexia (water 2 -> 3)" or "", magi.offense.getAffProb("asthma"))
  end

  -- THE SETUP: scalded, earth to 3, a burn, then the emanation.
  if not (st.scalded or magi.offense.hasAff("scalded")) then
    return wGo(rec, "cast magma at " .. t, "%s: not scalded (the freezes need them scalded and off salve)", route)
  end
  if r.earth < 2 then
    return wGo(rec, "cast bombard at " .. t, "%s: earth %s is under 2", route, r.earth)
  end
  if not st.shalestorm and r.earth == 2 then
    return wGo(rec, "cast shalestorm at " .. t, "%s: shalestorm is down at earth 2 (it breaks a shield raised after the emanation)", route)
  end
  return earthSetup(rec, route, r, magi.offense.liveBurns())
end

----------------------------------------------------------------
-- cc: Pharaus's MagiLock (v4.7.616; plan S)
----------------------------------------------------------------
-- kb/raw/players/magi-pharaus-lock-2026-12-04.txt, translated to our reads: V3 probabilities at 0.5 for his
-- tAffs (hasAff's 30% for nothing here), the joint probability for his lockReady, our resonance. His queue and send
-- are ours (buildRound). Not translated: [0] CONVERGENCE (we track no dissonance stacks) and his erode-every-round
-- (P2 strips a shield). His stormhammer at 35% is our stormhammerThreshold (25).
--   Phase 1: asthma STUCK first (it blocks smoking, so the slickness to come cannot be smoked off).
--   Phase 2: slickness, then anorexia: a mudslide at water 2 gives both (water 2 -> 3 is major water's anorexia).
--   Phase 3: the full lock; mentals until FOCUS is overwhelmed, then freeze, then the frozen finisher.
-- His list has SENSITIVITY; we leave it out (plan S): it is cured by kelp or aurum (kb/afflictions/catalog.md), not by
-- FOCUS, so it does not feed the focus that [2] wants overwhelmed. STUTTERING is focus-curable and stays.
local MENTALS = { "fulminated", "epilepsy", "stupidity", "vertigo", "recklessness", "paranoia", "masochism",
  "stuttering" }

function magi.offense.mentalCount()
  local n = 0
  for _, m in ipairs(MENTALS) do
    if magi.offense.getAffProb(m) >= 0.5 then n = n + 1 end
  end
  return n
end

-- cc's lock clock, written by selectSpell on each round SENT in lock mode: the target, and when the joint lock last
-- held on it, or the number of lock pieces (asthma, slickness, anorexia at 0.5 or more) last ROSE from one round to the
-- next (the second review, item H: from the first cc press, one cure of a piece abandoned a lock that was coming), or
-- when cc started on it. setMode clears it, so a new cc press starts a new clock; so does a pause of more than
-- lockIdleRestart (20) s without a cc round (item A: a rematch must not start on the glaciate route).
function magi.offense.lockPieceCount()
  local n = 0
  for _, aff in ipairs(LOCK3) do
    if magi.offense.getAffProb(aff) >= 0.5 then n = n + 1 end
  end
  return n
end

function magi.offense.noteLockRound()
  local st = magi.offense.state
  local now = getEpoch()
  local n = magi.offense.lockPieceCount()
  local idle = st.lockRoundAt and now - st.lockRoundAt > magi.offense.config.lockIdleRestart
  if not isOurs(st.lockWho) or idle then
    st.lockWho, st.lockSince = target, now
  elseif magi.offense.lockReadyProb() >= 0.5 or (st.lockPieces and n > st.lockPieces) then
    st.lockSince = now
  end
  st.lockRoundAt, st.lockPieces = now, n
end

-- Seconds the joint lock has NOT held on our target in cc; nil without a clock.
function magi.offense.lockUnheldFor()
  local st = magi.offense.state
  if not (st.lockSince and isOurs(st.lockWho)) then return nil end
  return getEpoch() - st.lockSince
end

function magi.offense.selectLockSpell(rec)
  local r = magi.resonance
  local t = target
  local hp, hpText = magi.offense.killHealth()
  local function has(a) return magi.offense.getAffProb(a) >= 0.5 end
  local function go(spell, why, ...) return wGo(rec, spell .. " at " .. t, "lock " .. why, ...) end

  local stormGo, stormWhy = magi.offense.stormOk()
  if hpAtMost(hp, magi.offense.config.stormhammerThreshold) and stormGo then
    return wGo(rec, magi.offense.STORM, "lock: health %s is at or under %s%%; %s", hpText, magi.offense.config.stormhammerThreshold, stormWhy)
  end
  wSk(rec, "stormhammer", "lock: health %s (at or under %s%% needed); %s", hpText, magi.offense.config.stormhammerThreshold, stormWhy)
  -- [1] FINISHER
  if has("frozen") then return magi.offense.frozenFinisher(rec, "lock") end
  -- THE LOCK DOES NOT COME (plan S): a target that cures it as fast as we give it is frozen the other way.
  local unheld = magi.offense.lockUnheldFor()
  if unheld and unheld >= magi.offense.config.lockGiveUpAfter and magi.offense.lockReadyProb() < 0.5 then
    wSk(rec, "the lock", "lock: asthma, slickness and anorexia have not held together on %s for %s s (%s s or more): the glaciate route",
      t, string.format("%.1f", unheld), magi.offense.config.lockGiveUpAfter)
    return magi.offense.selectGlaciateRoute(rec)
  end
  -- [2] FREEZE INIT: the full lock and two mentals for their FOCUS.
  local ready = magi.offense.lockReadyProb() >= 0.5
  if ready and magi.offense.mentalCount() >= 2 then
    return go("cast freeze", "[2]: asthma, slickness and anorexia hold together and %s mentals feed their focus", magi.offense.mentalCount())
  end
  -- [3] AIR EMANATION: paralysis, dizziness and a stun break their curing.
  if r.air == 3 then return wGo(rec, "cast emanation at " .. t .. " air", "lock [3]: air 3: emanation air (paralysis, dizziness, stun)") end
  -- [4] EARTH EMANATION at the kill threshold, or a torso they did not cure.
  local killOk, killWhy = magi.offense.torsoKillOk()
  if r.earth == 3 and (hpUnder(hp, magi.offense.config.lockEarthBelow) or killOk) then
    return wGo(rec, "cast emanation at " .. t .. " earth", "lock [4]: earth 3 and health %s under %s%% or a torso not cured (%s: %s; %s)",
      hpText, magi.offense.config.lockEarthBelow, killOk, killWhy, magi.offense.TORSO_UNVERIFIED)
  end
  -- [5] EPILEPSY -> PARALYSIS: one fulminate away.
  if has("epilepsy") and not has("paralysis") then return go("cast fulminate", "[5]: epileptic, not paralysed: the fulminate paralyses") end

  -- Water at 3 gives nothing more: major water's anorexia lands only as it GROWS into 3, and a mudslide at a capped
  -- plane only holds it there (planA mudslid at water 3 for good). Build mentals and air while it fades to 2.
  local function whileWaterFades(phase)
    if has("fulminated") and not has("epilepsy") then return go("cast fulminate", "%s: water 3, fulminated: epilepsy next", phase) end
    if r.air < 3 then return go("cast fulminate", "%s: water 3, air %s: fulminate", phase, r.air) end
    if r.earth < 2 then return go("cast bombard", "%s: water 3, earth %s: bombard", phase, r.earth) end
    return go("cast fulminate", "%s: water 3: fulminate while it fades to 2", phase)
  end

  -- PHASE 1: asthma stuck.
  if not has("asthma") then
    if r.fire == 0 then return go("cast magma", "phase 1 (asthma): fire 0: magma (scalded, fire, earth)") end
    if r.water == 0 then return go("cast dehydrate", "phase 1 (asthma): water 0: dehydrate (nausea, weariness, frostbite)") end
    if r.earth < 2 then return go("cast bombard", "phase 1 (asthma): earth %s: bombard (air 1 asthma, earth 2 stun and paralysis)", r.earth) end
    if r.water < 2 then return go("cast dehydrate", "phase 1 (asthma): water %s: dehydrate (stuttering at 2)", r.water) end
    if r.air < 3 then return go("cast fulminate", "phase 1 (asthma): air %s: fulminate", r.air) end
    if r.earth < 3 then return go("cast bombard", "phase 1 (asthma): earth %s: bombard (cracked ribs at 3, air)", r.earth) end
    return go("cast dehydrate", "phase 1 (asthma): every plane is up: dehydrate")
  end
  -- PHASE 2: slickness, then anorexia.
  if not has("slickness") then
    if r.water == 3 then return whileWaterFades("phase 2 (slickness)") end
    if r.water < 2 then return go("cast dehydrate", "phase 2 (slickness): water %s: dehydrate to 2", r.water) end
    return go("cast mudslide", "phase 2 (slickness): water 2: mudslide (slickness; water 2 -> 3 anorexia)")
  end
  if not has("anorexia") then
    if r.water == 3 then return whileWaterFades("phase 2 (anorexia)") end
    if r.water < 2 then return go("cast dehydrate", "phase 2 (anorexia): water %s: dehydrate to 2", r.water) end
    return go("cast mudslide", "phase 2 (anorexia): water 2: mudslide, water 2 -> 3 gives anorexia")
  end
  -- PHASE 3: the lock is on; pile what they cannot cure.
  if has("fulminated") and not has("epilepsy") then return go("cast fulminate", "phase 3: fulminated: epilepsy next") end
  if r.air < 3 then
    if r.water < 2 then return go("cast dehydrate", "phase 3: air %s, water %s: dehydrate", r.air, r.water) end
    return go("cast fulminate", "phase 3: air %s: fulminate", r.air)
  end
  if r.earth < 2 then
    if r.fire == 0 then return go("cast magma", "phase 3: earth %s, fire 0: magma", r.earth) end
    return go("cast bombard", "phase 3: earth %s: bombard", r.earth)
  end
  if r.earth < 3 then return go("cast bombard", "phase 3: earth 2: bombard") end
  if r.water < 2 then return go("cast dehydrate", "phase 3: water %s: dehydrate", r.water) end
  if r.fire == 0 then return go("cast magma", "phase 3: fire 0: magma") end
  return go("cast fulminate", "phase 3: fulminate")
end

----------------------------------------------------------------
-- Salve mode sub-tree (earth/fire resonance for salve-curable affs)
----------------------------------------------------------------

function magi.offense.selectSalveSpell(rec)
  local r = magi.resonance
  local st = magi.offense.state

  -- Emanation earth at cap (salve-curable affs: broken limbs, cracked ribs)
  if r.earth == 3 then
    return wGo(rec, "cast emanation at " .. target .. " earth", "salve mode: earth is at its cap, 3")
  end
  wSk(rec, "emanation earth", "salve mode: earth is %s, not 3", r.earth)

  -- Scalded for salve pressure (salve balance lock)
  if not st.scalded then
    return wGo(rec, "cast magma at " .. target, "salve mode: not scalded, salve pressure")
  end

  -- Scintilla for calcified torso (blocks restoration salve)
  if r.earth >= 2 and not magi.offense.torsoCalcified() then
    return wGo(rec, "staffcast scintilla at " .. target, "salve mode: earth %s is 2 or more and the torso is not calcified", r.earth)
  end

  -- Build earth resonance (earth affs are salve-cured: limb breaks, paralysis, cracked ribs)
  if r.earth < 3 then
    return wGo(rec, "cast bombard at " .. target, "salve mode: earth %s is under 3", r.earth)
  end

  -- Emanation fire at cap (scalded/ablaze are salve-pressure)
  if r.fire == 3 then
    return wGo(rec, "cast emanation at " .. target .. " fire", "salve mode: fire is at its cap, 3")
  end

  -- Build fire for scalded pressure
  return wGo(rec, "cast dehydrate at " .. target, "salve mode default: builds fire")
end

----------------------------------------------------------------
-- Group mode sub-tree (damage + stormhammer multi-target)
----------------------------------------------------------------

function magi.offense.selectGroupSpell(rec)
  local r = magi.resonance
  local st = magi.offense.state
  local hp, hpText = magi.offense.killHealth()

  -- Stormhammer at higher threshold for group (50% instead of 25%). A friend's call is a stamped reading too.
  local stormGo, stormWhy = magi.offense.stormOk()
  if hpAtMost(hp, 50) and stormGo then
    return wGo(rec, magi.offense.STORM, "group mode stormhammer: health %s is at or under 50%%; %s", hpText, stormWhy)   -- selectSpell sends it (v4.7.430: this sent it itself)
  end
  wSk(rec, "stormhammer", "group mode: health %s (at or under 50%% needed); %s", hpText, stormWhy)

  -- Emanation fire at cap (damage)
  if r.fire == 3 then
    return wGo(rec, "cast emanation at " .. target .. " fire", "group mode: fire is at its cap, 3")
  end

  -- Emanation earth at cap (limb breaks for group pressure)
  if r.earth == 3 then
    return wGo(rec, "cast emanation at " .. target .. " earth", "group mode: earth is at its cap, 3")
  end

  -- Shalestorm for AoE earth damage
  if not st.shalestorm and r.earth >= 2 then
    return wGo(rec, "cast shalestorm at " .. target, "group mode: shalestorm is down and earth %s", r.earth)
  end

  -- Magma for damage + scalded
  if not st.scalded then
    return wGo(rec, "cast magma at " .. target, "group mode: not scalded")
  end

  -- Dehydrate for burn stacking + damage
  return wGo(rec, "cast dehydrate at " .. target, "group mode default: burn stacking")
end

----------------------------------------------------------------
-- Water route sub-tree (ww, v4.7.421): Tabethys's rotation
----------------------------------------------------------------
-- kb/raw/players/magi-tabethys-2026-10-12.txt, curated in .claude/classes/magi.md ("Tabethys's
-- core rotation"): "magma, dehydrate, dehydrate, fulminate ... sets your water to 2 and earth to
-- 1, enabling the biggest of all bonks, the CAST MUDSLIDE for par, sli, ano, prone". Every pick
-- is read from the live state -- resonance (001_Resonance, 0-3 per plane) and the target as V3
-- holds it -- never from a step counter, so a cure, a fade or a second press re-derives the step.
-- One level per plane the spell draws on, per cast: Tabethys's log of a kill shows it (kb/CONFLICTS.md,
-- Resolved 2026-10-19; PLAYER, from their echoes). The route reads the levels the game reports, so only what the bonk
-- brings depends on that.

-- Tabethys's focus lock as a JOINT probability: paralysis (no tree), slickness (no salve) and
-- anorexia (no eating) held together in one V3 branch. Separate per-affliction tests overstate a
-- joint state while V3 branches: two 50% branches, each missing a different one, read 50% for every
-- affliction and 0% for the lock. getStateProbabilityV3 (affliction_tracking_core/007) is the joint
-- query getLockStatusV3 (008) builds Apostate's locks from. Asthma is left out on purpose: the
-- opener makes the target choose between asthma and fulminated (Tabethys), and either one left
-- standing feeds the lock; `mm` shows both. It is read for the status and the echoes, and gates
-- only the re-fulminate below: after the bonk the finisher itself adds the pressure.
local FOCUS_LOCK = { "paralysis", "slickness", "anorexia" }

function magi.offense.focusLockProb()
  if getStateProbabilityV3 then return getStateProbabilityV3(FOCUS_LOCK) end
  -- No V3: getAffProb reads tAffs, 0 or 1 each, so the product is "all three".
  local p = 1
  for _, aff in ipairs(FOCUS_LOCK) do p = p * magi.offense.getAffProb(aff) end
  return p
end

function magi.offense.focusLocked()
  return magi.offense.focusLockProb() >= 0.5
end

-- Whether we hold a health reading of THIS target. Trigger 698 stamps ataxiaTemp.lastAssessWho,
-- lastAssess and lastAssessAt for our target only, and every round ends in `assess <target>`
-- (sendAttack), so a live fight's stamp is seconds old. Names compare in any case, as isTargeted
-- does. A stamp older than ASSESS_MAX_AGE is from an earlier fight with the same name: 698's stamp
-- survives a target change (016_Targeting_Functions resets php and targetHealth, not ataxiaTemp).
local ASSESS_MAX_AGE = 30

function magi.offense.targetHPKnown()
  local t = ataxiaTemp
  local who = t and t.lastAssessWho
  if type(who) ~= "string" or type(target) ~= "string" or who:lower() ~= target:lower() then return false end
  if type(t.lastAssess) ~= "number" or type(t.lastAssessAt) ~= "number" then return false end
  return getEpoch() - t.lastAssessAt <= ASSESS_MAX_AGE
end

-- The health the route reads: 698's figure, the one that comes WITH the stamp, never getTargetHP.
-- getTargetHP returns targetHealth first, which general/001_Assess writes from any "You glance over"
-- line, whoever it names, so one manual assess of a bystander would put their health on our target.
-- nil when targetHPKnown() is false.
function magi.offense.routeTargetHP()
  if not magi.offense.targetHPKnown() then return nil end
  return ataxiaTemp.lastAssess
end

-- OVERLOAD (Crystalism, kb/raw/abadmin/crystalism_overload_3289.txt): VIBE DESTABILISE <vibe> <target> <affliction>
-- spends one vibration and gives the target paralysis, slickness or anorexia, as we choose. It must be learned, and
-- no log has its rows or its equilibrium cost (kb/CONFLICTS.md #39). So it is OFF until the player says
-- `mm overload on` (saved). One try per bonk: no row tells V3 that it landed or that the game refused it, and
-- without the limit each next press would spend the next vibration.
-- Only vibrations whose destabilising neither hurts us nor heals them (crystalism_destabilise_2060.txt): creeps,
-- disorientation, palpitation and plague strike "everyone in the room", and dissonance breaks our shield too.
local SPARE_VIBES = { "alarm", "reverberation", "lullaby", "tremors" }

function magi.offense.overloadPick()
  if not (ataxia and ataxia.settings and ataxia.settings.magiOverload) then return nil end
  local used = magi.offense.state.overload
  if used then
    if getEpoch() < used.till then return used.vibe, used.piece end   -- still the same round: it waits in the queue
    return nil
  end
  local missing, n = nil, 0
  for _, aff in ipairs(FOCUS_LOCK) do
    if not magi.offense.hasAff(aff) then missing, n = aff, n + 1 end
  end
  if n ~= 1 then return nil end
  for _, vibe in ipairs(SPARE_VIBES) do
    if vibes_inRoom and vibes_inRoom[vibe] then return vibe, missing end
  end
end

-- The pick, with no echo: returns the spell, the step ("opener", "bonk" or "finisher") and why.
function magi.offense.waterRoutePick()
  local r = magi.resonance
  local st = magi.offense.state
  local t = target
  local frozen = magi.offense.getAffProb("frozen") >= 0.5        -- as P3 computes it
  local slick = magi.offense.getAffProb("slickness") >= 0.5

  -- THE KILL: "freeze (frozen, stuttering) => glaciate (or hypothermia if they are somehow not in
  -- glaciate-kills-them-in-one range)". It does not need P3's hypothermia.
  -- WATER AND AIR 2 (kb/CONFLICTS.md #31): the game's record names only "already frozen", but a player's
  -- report says that glaciate needs both planes at 2, and the developer's answer does not deny it
  -- (classlead #205). No log has a glaciate. If the report is right, a glaciate below that is refused, and
  -- the route sent it again and again. If it is wrong, the freeze costs one round (two from 0 and 0), and
  -- still gives its damage and the resonance afflictions. The route's own order has both at 2 by now (a
  -- fulminate, then two freezes). The kill comes before the major-water emanation: a frozen target is one
  -- caloric from losing it (unless slick or hypothermic), so the kill, or the hypothermia that
  -- holds frozen, does not wait, and the emanation's freeze level (:242) is wasted on a target
  -- already frozen.
  if frozen then
    if r.water < 2 or r.air < 2 then
      return "cast freeze at " .. t, "finisher", "frozen, but water " .. r.water .. " and air " .. r.air .. ": glaciate may need 2 and 2"
    end
    local killAt = magi.offense.config.glaciateKillAt
    local hp = magi.offense.routeTargetHP()
    local known = hp ~= nil
    if killAt and (not known or hp <= killAt) then
      return "cast glaciate at " .. t, "finisher",
        known and ("frozen, health " .. hp .. "%, glaciate at " .. killAt .. "% or less") or "frozen, health unknown"
    end
    -- Hypothermia "removes their ability to heal their frozen state" (Elementalism.wiki:182).
    if magi.offense.getAffProb("hypothermia") < 0.5 then
      return "cast hypothermia at " .. t, "finisher",
        killAt and ("frozen, health " .. tostring(hp) .. "% over " .. killAt .. "%: hypothermia first")
        or "glaciate off: hypothermia first"
    end
    return "cast glaciate at " .. t, "finisher", "frozen and hypothermic"
  end

  -- One piece of the focus lock is missing: OVERLOAD gives exactly that one ('mm overload on').
  local vibe, piece = magi.offense.overloadPick()
  if vibe then
    return "vibe destabilise " .. vibe .. " " .. t .. " " .. piece, "finisher", "overload: only " .. piece .. " is missing"
  end

  -- AFTER THE BONK: the target is slick, so the freezes stick (shivering and frozen are cured by
  -- applying caloric, and slickness stops every salve). First keep fulminated up while the lock is
  -- not on: fulminated turns their FOCUS, the one cure the lock leaves, into paralysis ("Successful
  -- attempts to focus your mind to cure an affliction will cause you to be struck down with
  -- paralysis.", kb/raw/live/affliction_show/fulminated.txt). Down means haveAff says so (V3 under
  -- 30%), the test 021_Spell_Outcomes uses to decide a fulminate gives fulminated, so a recast it
  -- records ends this and none can loop in V3's 30-50% band. ONCE per bonk (st.routeRefulminated,
  -- stamped on the cast line, 021): a target that cures fulminated every round (tree, or a focus
  -- that turns into paralysis) would otherwise be fulminated forever while major water decays unspent
  -- and the freezes never come.
  if slick and st.routeRefulminated ~= t and not magi.offense.hasAff("fulminated")
    and not magi.offense.focusLocked() then
    return "cast fulminate at " .. t, "finisher", "fulminated is down and they are not locked"
  end
  -- "emanate water (stuttering + strips caloric)": major water, which the bonk's 2 -> 3 gives, is
  -- what the emanation needs and clears; it strips insulation (or adds a freeze level), disrupts and
  -- stutters (Elementalism.wiki:242). Major water before a bonk is spent the same way, and the
  -- opener then rebuilds water to 2: the bonk's anorexia comes from water growing 2 -> 3.
  if r.water == 3 then
    return "cast emanation at " .. t .. " water", slick and "finisher" or "opener", "major water"
  end
  -- "freeze (shivering), freeze (frozen, stuttering)": one stage a cast, insulation, then shivering,
  -- then frozen (Elementalism.wiki:304).
  if slick then
    return "cast freeze at " .. t, "finisher", "slick, not frozen yet"
  end

  -- OPENER. Scalded is read the way the moderate-fire trigger reads it (022_Resonance_Afflictions:
  -- the offense's own 20 s clock, or V3); MAGMA gives it (Elementalism.wiki:376).
  if not (st.scalded or magi.offense.hasAff("scalded")) then
    return "cast magma at " .. t, "opener", "not scalded"
  end
  -- DEHYDRATE draws on fire and water (Elementalism.wiki:325), so two of them take water to 2.
  if r.water < 2 then
    return "cast dehydrate at " .. t, "opener", "water " .. r.water .. " of 2"
  end
  -- FULMINATE at ANY fire level. The old fire tree refused it at fire 3 (until v4.7.616); Tabethys casts it
  -- there on purpose, for fulminated and the asthma that
  -- minor air gives (Elementalism.wiki:62, :340), not for fire.
  if r.air == 0 then
    return "cast fulminate at " .. t, "opener", "air 0: fulminated + asthma"
  end

  -- EARTH 0: one BOMBARD first. It grows air and earth a level each (a broken limb, clumsiness) for 1.87 s (OURS).
  -- A plane loses a level 8.4 to 8.7 s after the last cast that drew on it (OURS, 47 of them, .claude/classes/magi.md),
  -- and the four rounds before the mudslide take 7.2 s of equilibrium and our key presses. So one late round loses
  -- the magma's earth, and then the mudslide gives no paralysis and there is no lock. PEBBLE does the same as
  -- BOMBARD here, but it must be learned and no log has it.
  if r.earth == 0 then
    return "cast bombard at " .. t, "opener", "earth 0: the bonk needs 1 for its paralysis"
  end

  -- BONK, at water 2 (water 3 never reaches here). The mudslide gives slickness and prone
  -- (Elementalism.wiki:364); the water it adds, 2 -> 3, gives anorexia (major water), and the
  -- earth, 1 -> 2, a short stun and paralysis (moderate earth, :62). Asthma is not required:
  -- Tabethys's opener "forces them to choose between fulminated and asthma", and either one left
  -- standing feeds the lock.
  return "cast mudslide at " .. t, "bonk", "water 2, earth " .. r.earth
end

-- "cast emanation at X water" -> "emanation water", "cast freeze at X" -> "freeze".
local function routeSpellName(spell)
  local name, rest = spell:match("^cast (%a+) at %S+%s*(.*)$")
  if not name then return spell end
  return rest ~= "" and (name .. " " .. rest) or name
end

local function routePct(p)
  return string.format("%d%%", math.floor(p * 100 + 0.5))
end

-- The route's spell for this round, echoed with its step and the lock, as the offenses echo a round.
function magi.offense.selectWaterRouteSpell()
  local st = magi.offense.state
  local spell, step, why = magi.offense.waterRoutePick()
  local lock = magi.offense.focusLockProb()
  wGo(wLive(), spell, "water route %s: %s", step, why)
  magi.offense.echo("<gold>Route " .. step .. ": <white>" .. routeSpellName(spell) .. " <dim_grey>(" .. why .. ")"
    .. (lock >= 0.5 and " <green>LOCKED" or " <dim_grey>lock " .. routePct(lock)))
  -- At earth 1 the bonk's earth 1 -> 2 brings the paralysis that blocks the tree (moderate earth,
  -- Elementalism.wiki:62); at earth 2 or 3 it lands without it, and is cast anyway (earth 0 gets a
  -- bombard first). Said once per bonk: the note clears when the pick moves on.
  -- The one re-fulminate a bonk allows is spent when it lands (general/021_Spell_Outcomes), not here: a round
  -- that waits in the queue can be replaced by the next press. A new bonk gives another.
  -- The overload is spent when it is SENT: refused or not, it is one try. `till` covers the queue: the same round
  -- pressed again before it fires is still this one.
  local vibe, piece = spell:match("^vibe destabilise (%a+) %S+ (%a+)$")
  if vibe and not st.overload then
    st.overload = { vibe = vibe, piece = piece, till = getEpoch() + (ataxia_recoveryLeft and ataxia_recoveryLeft() or 0) + 0.6 }
  end
  if step == "bonk" then
    st.routeRefulminated = nil
    magi.offense.overloadSpent()
    local earth = magi.resonance.earth
    local key = tostring(target) .. ":" .. earth
    if earth ~= 1 and st.routeEarthNoted ~= key then
      st.routeEarthNoted = key
      magi.offense.echo("<red>Bonk at earth " .. earth .. ": no paralysis from it (that needs earth 1 -> 2).")
    end
  else
    st.routeEarthNoted = nil
  end
  return spell
end

----------------------------------------------------------------
-- Send Attack
----------------------------------------------------------------

-- THE MAGI WIELD RULE (maintainer, 2026-11-30, verbatim): "For magi we should always be wielding
-- these two things / Wielded: Left hand: staff569815 a primordial staff / Right hand: shield45368 a
-- Shield of Absorption / For every attack too!"
-- Returns the text that goes before every Magi attack in the same queued line:
-- `wield left <staff><sep>wield right <shield><sep>`. The items are the player's own: ataxia_magiHands
-- (misc_scripts/038). For Leviticus they are the two above; for a player who set none, the words
-- "staff" and "shield". A hand set to "none" gets no wield (v4.7.568).
-- INFERRED SYNTAX: `WIELD LEFT|RIGHT <item>` (memory and code use `wield left lyre`); no help file is
-- captured. The basher's helper is ataxiaBasher_magiWield (basher/002), which calls this one.
function magi.wieldPrefix(sep)
  sep = sep or (ataxia and ataxia.settings and ataxia.settings.separator) or ";"
  local staff, shield = ataxia_magiHands()
  return (staff and ("wield left " .. staff .. sep) or "") .. (shield and ("wield right " .. shield .. sep) or "")
end

-- Is the thing with this item name in hand, by the GMCP inventory feed (basher/015)? A name with a
-- number ("staff569815") is that one item. A bare word ("staff") is any held item with that word in its
-- name: a player who set no item wields by the word too. No item (nil) is a hand that we leave alone.
local function inHand(item)
  if item == nil then return true end
  local id, held = tostring(item):match("(%d+)$"), ataxiaTemp and ataxiaTemp.wieldedItems
  if type(held) ~= "table" then return false end
  if id then return held[id] ~= nil end
  for _, name in pairs(held) do
    if tostring(name):lower():find(tostring(item):lower(), 1, true) then return true end
  end
  return false
end

-- The whole round around one spell, ready to send. sendAttack and the stormhammer (005 magi.storm.fire) both
-- build it here, so a stormhammer round stands and wields like every other round (v4.7.429).
--
-- THE SPELL IS THE QUEUE ENTRY (2026-12-02). The line was `queue addclearfull freestand stand;wield;wield;
-- <spell>;assess`. Mudlet splits that at each `;`, so only `stand` was queued and the spell went out bare:
-- refused while paralysed ("You are paralysed and cannot do that."), and while prone the `stand` never ran,
-- because a `freestand` entry waits until we stand (kb/mechanics/balance-and-queueing.md). Now the staff and
-- the shield go first, and the spell is the entry. The server holds it through paralysis, stun and bonds, and
-- fires it when they end. When we are prone, a `free` entry stands us up first.
-- `ahead` (dispatch): equilibrium is not back yet. A `wield` would be refused, so it is left out, and dispatch
-- asks for `ahead` only with both in hand.
function magi.offense.buildRound(spell, ahead)
  local sep = ataxia.settings and ataxia.settings.separator or "::"
  local prefix = ""

  -- Optional utility prefix (free actions, don't consume spell balance)
  if not ahead then
    if magi.offense.config.useArachnideye and not magi.offense.hasAff("prone") then
      prefix = "arachnideye trample " .. target .. sep
    elseif magi.offense.config.useWebbomb and not magi.offense.hasAff("entangled") then
      prefix = "webbomb " .. target .. sep
    end
    -- The wield rule (magi.wieldPrefix above): staff in the left hand, shield in the right.
    prefix = prefix .. magi.wieldPrefix(sep)
  end

  -- Ahead: only the last round is replaced. A command that waits in another queue (a shield, a cure) stays.
  local verb = ahead and "queue addclear " or "queue addclearfull "
  local queued = verb .. "freestand "
  if ataxia.afflictions and ataxia.afflictions.prone then
    queued = verb .. "free stand" .. sep .. (ahead and "queue addclear freestand " or "queue add freestand ")
  end
  return prefix .. queued .. spell .. sep .. "assess " .. target
end

-- Send one round and note when and at whom: dispatch holds a second press on it. The stormhammer (005) sends
-- from inside selectSpell, so `state.ahead` says which kind of round dispatch is making.
function magi.offense.sendRound(spell)
  local st = magi.offense.state
  st.sentAt, st.sentTarget, st.sentAhead = getEpoch(), target, st.ahead or false
  send(magi.offense.buildRound(spell, st.ahead))
end

function magi.offense.sendAttack(spell)
  if not spell then return end

  magi.offense.sendRound(spell)

  magi.offense.castEcho(magi.offense.spellLabel(spell), target)
  magi.offense.debugEcho("Sent: " .. spell)
end

----------------------------------------------------------------
-- Main Dispatch
----------------------------------------------------------------

function magi.offense.dispatch()
  wOpen()
  -- Guard: class check
  if gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class ~= "Magi" then
    wHold("magi.offense.dispatch: the class is %s, not Magi", gmcp.Char.Status.class)
    return
  end

  -- Guard: balance + equilibrium. THE PRESS BEFORE THE RECOVERY (2026-12-02): a press that came before the
  -- "1" did nothing, so each round lost the time to the next press and one trip to the server: 0.13 to 0.28 s
  -- of a 1.9 s round in the second fight. The staffcasts that went out early were in the queue and fired in the
  -- same millisecond as "You have recovered equilibrium". So a press in the last `queueAhead` seconds queues
  -- its round. Earlier than that is too early: the choice would be old when it fires.
  local st, ahead = magi.offense.state, false
  if gmcp and gmcp.Char and gmcp.Char.Vitals then
    if gmcp.Char.Vitals.bal ~= "1" or gmcp.Char.Vitals.eq ~= "1" then
      local left = ataxia_recoveryLeft and ataxia_recoveryLeft()
      local staff, shield = ataxia_magiHands()
      local hands = inHand(staff) and inHand(shield)
      if not left or left > (magi.offense.config.queueAhead or 0.8) or not hands then
        wHold("magi.offense.dispatch: balance %s, equilibrium %s (both must be 1)", gmcp.Char.Vitals.bal, gmcp.Char.Vitals.eq)
        return
      end
      -- A lock-breaker that waits for this same equilibrium goes first (11:04:28: "cast bloodboil was added to
      -- your equilibrium queue", and the next round took its place).
      local breaking = attemptedLockBreak or (ataxia_needLockBreak and ataxia_needLockBreak())
        or (ataxia_needPreLockCure and ataxia_needPreLockCure())
      if breaking and not (ataxiaTemp and ataxiaTemp.activeCureUsed) then
        wHold("magi.offense.dispatch: the lock-breaker has the next equilibrium")
        return
      end
      -- A press this late reaches the server after the waiting round went out, and would cast once more.
      if left < 0.25 and st.sentAhead and st.sentTarget == target and getEpoch() - (st.sentAt or 0) < 1 then
        wHold("magi.offense.dispatch: the next round is in the queue")
        return
      end
      ahead = true
    end
  end

  -- The last round went out a moment ago and its answer is not back: the "1" is still the old one. A second
  -- press here sent the same spell again, and the server cast it a round later.
  local gap = st.sentAt and getEpoch() - st.sentAt
  if gap and gap >= 0 and gap < 0.4 and st.sentTarget == target and st.sentAhead == ahead then
    wHold("magi.offense.dispatch: the last round went out %s s ago", string.format("%.2f", gap))
    return
  end

  -- Guard: aeon
  if ataxia and ataxia.afflictions and ataxia.afflictions.aeon then
    wHold("magi.offense.dispatch: in aeon")
    magi.offense.echo("<red>In aeon - cannot attack")
    return
  end

  -- Guard: no target
  if not target or target == "" then
    wHold("magi.offense.dispatch: no target set")
    magi.offense.echo("<red>No target set")
    return
  end

  -- Update resonance from GMCP
  if get_resonance then get_resonance() end

  -- Sync firestorm state from legacy global
  if magi.firestorm ~= nil then
    magi.offense.state.firestorm = magi.firestorm
  end

  -- Select and send
  st.ahead = ahead
  local spell = magi.offense.selectSpell()
  magi.offense.sendAttack(spell)
  st.ahead = false
end

----------------------------------------------------------------
-- Mode Management
----------------------------------------------------------------

function magi.offense.setMode(mode)
  -- waterroute (v4.7.421): Tabethys's rotation, run by ww. "water" (vv) is Pharaus's glaciate route since v4.7.616.
  local valid = {fire = true, water = true, lock = true, salve = true, group = true, waterroute = true}
  if valid[mode] then
    if magi.offense.state.mode ~= mode then
      magi.offense.echo("<gold>Mode set to: <white>" .. mode)
      magi.offense.state.lockWho, magi.offense.state.lockSince = nil, nil   -- a new cc starts a new lock clock
      magi.offense.state.lockRoundAt, magi.offense.state.lockPieces = nil, nil
    end
    magi.offense.state.mode = mode
  else
    magi.offense.echo("<red>Invalid mode: " .. tostring(mode) .. " (fire/water/lock/salve/group/waterroute)")
  end
end

function magi.offense.status()
  local st = magi.offense.state
  local r = magi.resonance or {fire=0, water=0, earth=0, air=0}

  magi.offense.echo("<gold>--- Magi Offense Status ---")
  cecho("\n <cornflower_blue>Mode: <white>" .. st.mode)
  cecho("\n <cornflower_blue>Resonance: <red>F:" .. r.fire .. " <dodger_blue>W:" .. r.water .. " <saddle_brown>E:" .. r.earth .. " <light_sky_blue>A:" .. r.air)
  -- The water route (ww, v4.7.421): the step the next round would take, the joint lock beside the
  -- two afflictions the opener makes them choose between, and where glaciate comes first.
  if st.mode == "waterroute" then
    if type(target) == "string" and target ~= "" then
      local spell, step, why = magi.offense.waterRoutePick()
      cecho("\n <cornflower_blue>Route step: <white>" .. step .. " <dim_grey>-- " .. routeSpellName(spell) .. " (" .. why .. ")")
    else
      cecho("\n <cornflower_blue>Route step: <dim_grey>no target")
    end
    local lock = magi.offense.focusLockProb()
    cecho("\n <cornflower_blue>Focus lock: " .. (lock >= 0.5 and "<green>YES" or "<dim_grey>no")
      .. " <dim_grey>(paralysis + slickness + anorexia together " .. routePct(lock)
      .. "; asthma " .. routePct(magi.offense.getAffProb("asthma"))
      .. ", fulminated " .. routePct(magi.offense.getAffProb("fulminated")) .. ")")
    local killAt = magi.offense.config.glaciateKillAt
    cecho("\n <cornflower_blue>Glaciate first: " .. (killAt
      and ("<white>at " .. killAt .. "% health or less, or unknown health")
      or "<dim_grey>off (hypothermia first)"))
    cecho("\n <cornflower_blue>Overload: " .. (ataxia.settings and ataxia.settings.magiOverload
      and "<green>ON" or "<dim_grey>off (mm overload on, when you have learned it)"))
  end
  -- Pharaus's routes (v4.7.616): the fire path, and the torso emanation the glaciate route and the earth kill read.
  if st.mode == "fire" then
    cecho("\n <cornflower_blue>Fire path: <white>" .. magi.offense.firePath()
      .. (magi.offense.firePath() == 2 and " <dim_grey>(they cure burns before broken limbs)" or " <dim_grey>(scintilla, dehydrate, firelash)"))
    local eAge = magi.offense.efreetiAge()
    cecho("\n <cornflower_blue>Efreeti on target: " .. (eAge and ("<white>" .. string.format("%.0f", eAge) .. " s ago"
      .. (eAge < magi.offense.config.efreetiHoldFor and " <dim_grey>(fire 3 is held for firelash)" or ""))
      or "<dim_grey>none seen (fire 3 casts emanation fire)"))
  end
  if st.mode == "lock" then
    local unheld = magi.offense.lockUnheldFor()
    cecho("\n <cornflower_blue>Lock: " .. (magi.offense.lockReadyProb() >= 0.5 and "<green>HELD" or "<dim_grey>not held")
      .. (unheld and (" <dim_grey>(last held or cc started " .. string.format("%.0f", unheld) .. " s ago; the glaciate route at "
      .. magi.offense.config.lockGiveUpAfter .. " s)") or ""))
  end
  local age = magi.offense.calcifyAge()
  if age and magi.offense.torsoCalcified() then
    cecho("\n <cornflower_blue>Torso: <white>calcified " .. string.format("%.0f", age) .. " s ago"
      .. (magi.offense.torsoUncured() and " <red>NOT CURED (the earth kill)" or ""))
  end
  cecho("\n <cornflower_blue>Burns: <orange_red>" .. st.burns .. (st.conflagrated and " <red>[CONFLAGRATED]" or ""))
  cecho("\n <cornflower_blue>Scalded: " .. (st.scalded and "<orange_red>YES" or "<dim_grey>no"))
  cecho("\n <cornflower_blue>Calcify: " .. (magi.offense.torsoCalcified() and "<red>TORSO" or "<dim_grey>-") .. " " .. (st.calcifiedSkull and "<red>SKULL" or "<dim_grey>-"))
  cecho("\n <cornflower_blue>Shalestorm: " .. (st.shalestorm and "<green>ACTIVE" or "<dim_grey>no"))
  -- Hypothermia as P3 and P7 read it, from V3. The st.hypothermia latch outlives a cure (only a
  -- target change or `mm reset` clears it), so showing it printed "Hypothermia: YES" beside a P7
  -- that was casting hypothermia again.
  local dispHypo = magi.offense.getAffProb("hypothermia") >= 0.5
  local dispFrozen = magi.offense.getAffProb("frozen") >= 0.5
  cecho("\n <cornflower_blue>Hypothermia: " .. (dispHypo and "<dodger_blue>YES" or "<dim_grey>no"))
  cecho("\n <cornflower_blue>Frozen: " .. (dispFrozen and "<dodger_blue>YES" or "<dim_grey>no"))
  cecho("\n <cornflower_blue>Arachnideye: " .. (magi.offense.config.useArachnideye and "<green>ON" or "<dim_grey>off"))
  cecho("\n <cornflower_blue>Webbomb: " .. (magi.offense.config.useWebbomb and "<green>ON" or "<dim_grey>off"))
  echo("\n")
end

----------------------------------------------------------------
-- Vibration Auto-Management
----------------------------------------------------------------

function magi.offense.setupVibes()
  if not ataxia_isClass or not ataxia_isClass("magi") then
    magi.offense.echo("<red>Not currently Magi class.")
    return
  end

  -- Default PvP vibe set
  local wantedVibes = {"dissonance", "energise", "creeps", "palpitation",
                       "tremors", "disorientation", "plague", "lullaby"}

  -- Use existing ataxia.magi.vibes system
  ataxia.magi = ataxia.magi or {}
  ataxia.magi.vibes = ataxia.magi.vibes or {}

  -- Set wanted vibes
  ataxia.magi.vibes = {}
  for _, vibe in ipairs(wantedVibes) do
    table.insert(ataxia.magi.vibes, vibe)
  end

  magi.offense.echo("<gold>PvP vibes set: <white>" .. table.concat(wantedVibes, ", "))
  magi.offense.echo("<dim_grey>Type 'evibe' to embed them.")
end

----------------------------------------------------------------
-- Backward Compatibility Wrappers
----------------------------------------------------------------

-- These map old function names to new dispatch with mode set
MagiMain = function()
  magi.offense.setMode("fire")
  magi.offense.dispatch()
end

MagiLock = function()
  magi.offense.setMode("lock")
  magi.offense.dispatch()
end

MagiWaterFocus = function()
  magi.offense.setMode("water")
  magi.offense.dispatch()
end

MagiFireNew = function()
  magi.offense.setMode("fire")
  magi.offense.dispatch()
end

MagiSalveFocus = function()
  magi.offense.setMode("salve")
  magi.offense.dispatch()
end

-- Legacy globals kept for trigger compat
tburns = 0
tfirelash = false
timmolation = false

----------------------------------------------------------------
-- Target change reset handler
----------------------------------------------------------------

if magi.offense._targetHandler then
  killAnonymousEventHandler(magi.offense._targetHandler)
end
magi.offense._targetHandler = registerAnonymousEventHandler("changed target", function()
  magi.offense.reset()
end)
