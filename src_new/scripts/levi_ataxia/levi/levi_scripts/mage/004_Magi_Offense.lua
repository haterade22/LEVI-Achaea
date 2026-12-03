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

  Based on xMagi reference (Aegoth/Tabethys) + our V3 affliction tracking.
  Resonance system: 4 elements (air/fire/water/earth) at levels 0-3.
  Each cast builds resonance. At level 3, use emanation to spend it.

  Kill routes:
    fire  → burns → conflagrate → destroy/stormhammer
    water -> no branch of its own: it runs the fire tree (the water route is waterroute)
    lock  → kelp stack → truelock via resonance affs
    salve → salve-pressure via earth/fire resonance
    group → stormhammer multi-target + damage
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
  calcifiedTorso = false,
  calcifiedSkull = false,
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

magi.offense.config = {
  destroyThreshold = 35,
  stormhammerThreshold = 25,
  scaldedDuration = 20,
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

-- Count afflictions consuming target's mending/salve balance
-- Magi is a salve pressure class: freeze is stronger when mending is occupied
function magi.offense.countMendingAffs()
  local count = 0
  local st = magi.offense.state
  -- Broken limbs (each consumes a mending application)
  local limbs = {"brokenleftleg", "brokenrightleg", "brokenleftarm", "brokenrightarm"}
  for _, limb in ipairs(limbs) do
    if magi.offense.hasAff(limb) then count = count + 1 end
  end
  -- Burns (each burn level needs mending to cure)
  count = count + (st.burns or 0)
  -- Calcified (needs mending to cure)
  if st.calcifiedTorso then count = count + 1 end
  if st.calcifiedSkull then count = count + 1 end
  return count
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
  elseif r.earth < 3 or (st.calcifiedTorso and r.air < 3) then
    return wGo(rec, "cast meteorite at " .. target .. " pure 4", "P2 shield strip: earth resonance %s is under 3 or the torso is calcified (%s)", r.earth, st.calcifiedTorso)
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
  local hp = magi.offense.getTargetHP()

  -- Pre-compute conditions (from xMagi reference)
  local fireWillBurn = (r.fire > 0) and (r.fire < 3)
  local freso = (r.water >= 2) and (r.air >= 2) -- freeze resonance threshold
  local asthma = magi.offense.getAffProb("asthma")
  local scalded = st.scalded
  local burning = st.burns
  local caloric = not magi.offense.hasAff("nocaloric") -- direct: nocaloric aff = caloric defense is down
  local frostbite = magi.offense.getAffProb("frostbite")
  local shivering = magi.offense.getAffProb("shivering")
  local weariness = magi.offense.getAffProb("weariness")
  local nausea = magi.offense.getAffProb("nausea")
  local dehydrateWillFreeze = (nausea >= 0.5) and (weariness < 0.5)

  -- Stale state paranoia (from xMagi reference): no burning in V3 means no burns and no
  -- conflagration, whatever the counters say. selectSpell writes the counters back.
  local conflagrated = st.conflagrated
  if magi.offense.getAffProb("burning") == 0 then
    conflagrated = false
    burning = 0
  end

  local emearth = (not st.calcifiedTorso) and (r.earth == 3)
    and (frostbite >= 0.5 or burning > 1 or shivering >= 0.5 or not caloric)

  local frozen = magi.offense.getAffProb("frozen") >= 0.5
  local hypothermia = magi.offense.getAffProb("hypothermia") >= 0.5
  local shielded = magi.offense.targetShielded() and true or false
  local destroy = conflagrated and hp < magi.offense.config.destroyThreshold

  --=== PRIORITY 1: DESTROY (conflagrated + low HP) ===--
  -- Not at a shield: "aggressive (blocked by shield/prismatic)" (kb/raw/abadmin/elementalism_destroy_3257.txt).
  if destroy and not shielded then
    return wGo(rec, "cast destroy at " .. target, "P1 destroy: conflagrated and health %s%% is under %s%%", hp, magi.offense.config.destroyThreshold)
  end
  wSk(rec, "destroy", "P1: needs conflagrated (%s) and health %s%% under %s%%, and no shield (%s)", conflagrated, hp, magi.offense.config.destroyThreshold, shielded)

  --=== PRIORITY 2: SHIELD STRIP (a meteorite, or erode when a kill waits behind the shield) ===--
  if shielded then
    local kill = destroy and "destroy"
    if mode == "waterroute" then
      kill = kill or (frozen and "glaciate") or (magi.offense.getAffProb("slickness") >= 0.5 and "a freeze on a slick target")
    else
      kill = kill or (frozen and hypothermia and freso and "glaciate")
        or (hp <= (mode == "group" and 50 or magi.offense.config.stormhammerThreshold) and "stormhammer")
    end
    return magi.offense.selectMeteorite(rec, kill)
  end
  wSk(rec, "meteorite", "P2: the target has no shield up")

  --=== WATER ROUTE (ww, v4.7.421) ===--
  -- Tabethys's rotation has its own selector, and it branches here because P3-P8 below would
  -- otherwise cast first: P3 glaciates only with hypothermia and water/air at 2+, P7 lays
  -- hypothermia first, and P8 mudslides on asthma at water 2 -- each a step of the route under a
  -- different gate -- while P4-P6 (stormhammer, scintilla, emanation earth) cast in its place.
  -- What still applies is above this line: the stale-burn reset (bookkeeping only), P1 DESTROY (it
  -- slays a conflagrated target at 40% health or less, Elementalism.wiki:144, and P1 casts it under
  -- destroyThreshold; the route never conflagrates, but a fire-mode round before ww can leave one)
  -- and P2's shield strip (a shield blocks the route's spells). dispatch's guards (class, balance
  -- and equilibrium, aeon, a target) ran before selectSpell.
  if mode == "waterroute" then
    return magi.offense.WATERROUTE
  end

  --=== PRIORITY 3: GLACIATE (frozen + hypothermia + dual resonance) ===--
  -- Glaciate does "terrible damage upon those that are already frozen" (Elementalism.wiki:218),
  -- so frozen is required; it was computed here and never tested. Hypothermia is read from V3,
  -- not the st.hypothermia LATCH: our hypothermia line sets the latch
  -- (magi_offense_tracking/005) and only a target change or `mm reset` clears it, so after the
  -- target applied caloric (frozen) and restoration (hypothermia) P3 kept casting glaciate at a
  -- target it does not hurt. The same V3 read lets P7 lay hypothermia again once it is cured.
  if frozen and hypothermia and freso then
    return wGo(rec, "cast glaciate at " .. target, "P3 glaciate: frozen, hypothermic and water %s / air %s are both 2 or more", r.water, r.air)
  end
  wSk(rec, "glaciate", "P3: needs frozen (%s), hypothermia (%s) and water/air 2+ (%s/%s)", frozen, hypothermia, r.water, r.air)

  --=== PRIORITY 4: STORMHAMMER (low HP kill) ===--
  if hp <= magi.offense.config.stormhammerThreshold then
    return wGo(rec, magi.offense.STORM, "P4 stormhammer kill: health %s%% is at or under %s%%", hp, magi.offense.config.stormhammerThreshold)
  end
  wSk(rec, "stormhammer", "P4: health %s%% is over %s%%", hp, magi.offense.config.stormhammerThreshold)

  --=== PRIORITY 5: SHALESTORM+SCINTILLA (free calcify when shalestorm active) ===--
  -- Gates: skip when burns maxed (5), skip when conflagrate ready (burns>=2 + fire>=2)
  -- so the burning path at Priority 12 can fire conflagrate instead
  if st.shalestorm and not st.calcifiedTorso and not st.scintillaSpark
     and r.earth >= 2
     and burning < 5
     and not (burning >= 2 and r.fire >= 2) then
    return wGo(rec, "staffcast scintilla at " .. target, "P5 scintilla: shalestorm is up, the torso is not calcified, earth %s, burns %s", r.earth, burning)
  end
  wSk(rec, "scintilla", "P5: needs shalestorm (%s), no calcified torso (%s), no spark (%s), earth 2+ (%s), burns under 5 (%s)",
    st.shalestorm, st.calcifiedTorso, st.scintillaSpark, r.earth, burning)

  --=== PRIORITY 6: EMANATION EARTH (earth capped + conditions met) ===--
  if emearth then
    return wGo(rec, "cast emanation at " .. target .. " earth", "P6 emanation earth: earth is 3 and frostbite %s, burns %s, shivering %s, caloric %s", frostbite, burning, shivering, caloric)
  end
  wSk(rec, "emanation earth", "P6: needs earth 3 (%s) with no calcified torso (%s) and frostbite, burns over 1, shivering or no caloric", r.earth, st.calcifiedTorso)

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
  if mode == "lock" then
    return magi.offense.selectLockSpell(rec)
  end
  if mode == "salve" then
    return magi.offense.selectSalveSpell(rec)
  end
  if mode == "group" then
    return magi.offense.selectGroupSpell(rec)
  end

  --=== PRIORITY 9: MAGMA (not scalded) ===--
  if not scalded then
    return wGo(rec, "cast magma at " .. target, "P9 magma: the target is not scalded")
  end
  wSk(rec, "magma", "P9: the target is scalded")

  --=== PRIORITY 10: FREEZE (shivering + broken limb) ===--
  if shivering >= 0.5 and magi.offense.countMendingAffs() >= 1 then
    return wGo(rec, "cast freeze at " .. target, "P10 freeze: shivering %s and mending is occupied", shivering)
  end
  wSk(rec, "freeze", "P10: needs shivering (%s) and a mending aff", shivering)

  --=== PRIORITY 11: CALCIFIED PATH ===--
  if st.calcifiedTorso and (frostbite >= 0.5 or not caloric) then
    if dehydrateWillFreeze and fireWillBurn then
      return wGo(rec, "cast dehydrate at " .. target, "P11 calcified torso with frostbite or no caloric, nausea without weariness, fire %s", r.fire)
    else
      return wGo(rec, "cast freeze at " .. target, "P11 calcified torso with frostbite %s or no caloric (%s)", frostbite, caloric)
    end
  end
  wSk(rec, "calcified path", "P11: needs a calcified torso (%s) and frostbite or no caloric", st.calcifiedTorso)

  --=== PRIORITY 12: BURNING PATH (burns management) ===--
  if burning > 0 then
    return magi.offense.selectBurningSpell(rec)
  end
  wSk(rec, "burning path", "P12: no burns (%s)", burning)

  --=== PRIORITY 13: SHALESTORM (earth >= 2, not active) ===--
  if not st.shalestorm and r.earth >= 2 then
    return wGo(rec, "cast shalestorm at " .. target, "P13 shalestorm: not up and earth %s", r.earth)
  end
  wSk(rec, "shalestorm", "P13: needs it down (%s) and earth 2+ (%s)", st.shalestorm, r.earth)

  --=== FALLBACK ===--
  return magi.offense.selectFallback(rec)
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
  local spell = magi.offense.pickSpell(true)
  if spell == magi.offense.WATERROUTE then
    return magi.offense.selectWaterRouteSpell()
  end
  if spell == magi.offense.STORM then
    if magi.storm and magi.storm.fire then
      magi.storm.selectTargets()
      magi.storm.fire()
      return nil -- storm.fire sends directly
    end
    return "cast stormhammer at " .. target
  end
  return spell
end

----------------------------------------------------------------
-- Burning sub-tree (from xMagi reference)
----------------------------------------------------------------

function magi.offense.selectBurningSpell(rec)
  local r = magi.resonance
  local st = magi.offense.state
  local burning = st.burns
  local fireWillBurn = (r.fire > 0) and (r.fire < 3)
  local frostbite = magi.offense.getAffProb("frostbite")
  local weariness = magi.offense.getAffProb("weariness")
  local nausea = magi.offense.getAffProb("nausea")
  local caloric = not magi.offense.hasAff("nocaloric")
  local dehydrateWillFreeze = (nausea >= 0.5) and (weariness < 0.5)

  -- Conflagrate when ready (requires burns >= 2, fire >= 2)
  if burning >= 2 and r.fire >= 2 and not st.conflagrated then
    return wGo(rec, "cast conflagrate at " .. target, "burning path: burns %s and fire %s are both 2 or more, not conflagrated", burning, r.fire)
  end
  wSk(rec, "conflagrate", "burning path: needs burns 2+ (%s), fire 2+ (%s) and not conflagrated (%s)", burning, r.fire, st.conflagrated)

  -- Dehydrate for freeze + burn combo
  if (not caloric or frostbite >= 0.5) and dehydrateWillFreeze and fireWillBurn then
    return wGo(rec, "cast dehydrate at " .. target, "burning path: no caloric or frostbite, nausea without weariness, fire %s will burn", r.fire)
  end

  -- Fulminate to build air+fire
  if r.air == 0 and r.water == 2 and fireWillBurn then
    return wGo(rec, "cast fulminate at " .. target, "burning path: air 0, water 2, fire %s will burn", r.fire)
  end

  -- Dehydrate if weariness is present (stacks burns)
  if fireWillBurn and weariness >= 0.5 then
    return wGo(rec, "cast dehydrate at " .. target, "burning path: weariness %s and fire %s will burn", weariness, r.fire)
  end

  -- Emanation fire at cap
  if r.fire == 3 then
    return wGo(rec, "cast emanation at " .. target .. " fire", "burning path: fire is at its cap, 3")
  end

  -- Earth building
  if r.earth == 1 then
    if fireWillBurn then
      return wGo(rec, "cast magma at " .. target, "burning path: earth 1 and fire %s will burn", r.fire)
    else
      return wGo(rec, "cast bombard at " .. target, "burning path: earth 1 and fire %s will not burn", r.fire)
    end
  end

  -- Emanation water at cap
  if r.water == 3 then
    return wGo(rec, "cast emanation at " .. target .. " water", "burning path: water is at its cap, 3")
  end

  -- Default: dehydrate (builds burns + water)
  return wGo(rec, "cast dehydrate at " .. target, "burning path default: builds burns and water")
end

----------------------------------------------------------------
-- Lock sub-tree
----------------------------------------------------------------

function magi.offense.selectLockSpell(rec)
  local r = magi.resonance
  local st = magi.offense.state

  -- Horripilation for waterbond/blistered if not present
  if not magi.offense.hasAff("waterbond") and not magi.offense.hasAff("blistered")
     and not st.calcifiedTorso and not magi.offense.hasAff("paralysis")
     and not magi.offense.hasAff("anorexia") then
    if r.fire == 2 then
      return wGo(rec, "cast fulminate at " .. target, "lock mode: no waterbond, blistered, paralysis or anorexia yet, fire is 2")
    else
      return wGo(rec, "staffcast horripilation " .. target, "lock mode: no waterbond, blistered, paralysis or anorexia yet, fire %s", r.fire)
    end
  end
  wSk(rec, "horripilation", "lock mode: the target already has waterbond, blistered, paralysis or anorexia, or a calcified torso (%s)", st.calcifiedTorso)

  -- Scalded path for calcify
  if not st.scalded then
    return wGo(rec, "cast magma at " .. target, "lock mode: not scalded, magma first for the calcify")
  end

  -- Scintilla for calcify at earth major
  if r.earth == 3 and not st.calcifiedTorso then
    return wGo(rec, "staffcast scintilla at " .. target, "lock mode: earth is 3 and the torso is not calcified")
  end

  -- Emanation earth at cap (if calcified)
  if r.earth == 3 and st.calcifiedTorso then
    return wGo(rec, "cast emanation at " .. target .. " earth", "lock mode: earth is 3 and the torso is calcified")
  end

  -- Build earth
  if r.earth < 2 then
    if not magi.offense.hasAff("clumsiness") then
      return wGo(rec, "cast bombard at " .. target, "lock mode: earth %s is under 2, no clumsiness yet", r.earth)
    else
      return wGo(rec, "cast mudslide at " .. target, "lock mode: earth %s is under 2, clumsiness is on", r.earth)
    end
  end

  -- Build air
  if r.air < 3 then
    return wGo(rec, "cast fulminate at " .. target, "lock mode: air %s is under 3", r.air)
  end

  -- Emanation air at cap
  if r.air == 3 then
    return wGo(rec, "cast emanation at " .. target .. " air", "lock mode: air is at its cap, 3")
  end

  return wGo(rec, "cast dehydrate at " .. target, "lock mode default")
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
  if r.earth >= 2 and not st.calcifiedTorso then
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
  local hp = magi.offense.getTargetHP()

  -- Stormhammer at higher threshold for group (50% instead of 25%)
  if hp <= 50 then
    return wGo(rec, magi.offense.STORM, "group mode stormhammer: health %s%% is at or under 50%%", hp)   -- selectSpell sends it (v4.7.430: this sent it itself)
  end
  wSk(rec, "stormhammer", "group mode: health %s%% is over 50%%", hp)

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
  -- FULMINATE at ANY fire level. The fire tree refuses it at fire 3 (fireWillBurn in
  -- selectBurningSpell); Tabethys casts it there on purpose, for fulminated and the asthma that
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
-- Fallback sub-tree
----------------------------------------------------------------

function magi.offense.selectFallback(rec)
  local r = magi.resonance
  local st = magi.offense.state

  -- Shalestorm if earth allows
  if not st.shalestorm then
    if r.earth >= 2 then
      return wGo(rec, "cast shalestorm at " .. target, "fallback: shalestorm is down and earth %s", r.earth)
    else
      return wGo(rec, "cast bombard at " .. target, "fallback: shalestorm is down and earth %s is under 2", r.earth)
    end
  end

  -- Emanation fire at cap
  if r.fire == 3 then
    return wGo(rec, "cast emanation at " .. target .. " fire", "fallback: fire is at its cap, 3")
  end

  -- Build resonance
  if r.earth < 3 and r.fire < 3 then
    return wGo(rec, "cast magma at " .. target, "fallback: earth %s and fire %s are both under 3", r.earth, r.fire)
  end

  return wGo(rec, "cast dehydrate at " .. target, "fallback default")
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
  -- waterroute (v4.7.421): Tabethys's rotation, run by ww. "water" stays what vv has always run.
  local valid = {fire = true, water = true, lock = true, salve = true, group = true, waterroute = true}
  if valid[mode] then
    if magi.offense.state.mode ~= mode then
      magi.offense.echo("<gold>Mode set to: <white>" .. mode)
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
  cecho("\n <cornflower_blue>Burns: <orange_red>" .. st.burns .. (st.conflagrated and " <red>[CONFLAGRATED]" or ""))
  cecho("\n <cornflower_blue>Scalded: " .. (st.scalded and "<orange_red>YES" or "<dim_grey>no"))
  cecho("\n <cornflower_blue>Calcify: " .. (st.calcifiedTorso and "<red>TORSO" or "<dim_grey>-") .. " " .. (st.calcifiedSkull and "<red>SKULL" or "<dim_grey>-"))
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
