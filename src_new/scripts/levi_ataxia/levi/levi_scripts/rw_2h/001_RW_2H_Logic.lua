--[[mudlet
type: script
name: RW 2H Logic
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- RuneWarden
- 2H Runie
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
===============================================================================
                    RUNEWARDEN TWO HANDED OFFENSE (rw2h, v4.7.465)
===============================================================================
The user's model (2026-10-28) -- 2H is HEALTH PRESSURE: high damage, slow attacks, stack
fractures, DEVASTATE. The victim must choose between sipping health and applying health to
cure fractures.

EVERY ROUND: BATTLEFURY PERCEIVE first, decide after its answer. Perceive shows the parried limb
and the exact fracture counts. A fracture type with no stacks prints no line, so the header line
clears the counts and the parry, and the lines that follow fill them in again.

FRACTURES (limb -> fracture -> relapse):
  head  -> skull fractures -> nausea, slower sips   ("deadly": hit the head whenever unparried)
  torso -> cracked ribs    -> sensitivity           (at least one: more damage)
  arms  -> wrist fractures -> lethargy              (one: slows their balance; attunes SLEIZAK)
  legs  -> torn tendons    -> clumsiness            (the finisher)

FOCUS (battlefury; since 2026-12-07 it rides at the END of a limb-less attack, "overhand Bob speed";
HEW/PULVERISE still get a separate BATTLEFURY FOCUS first until live-checks row 13 -- see hitLimb()):
  SPEED     more limb damage, 1 fracture
  PRECISION less limb damage, 2 fractures
  The user's plan: SPEED hits take health until the victim SIPS. A sip means they are below the
  health they want and put health OVER curing fractures -- so stack fractures with PRECISION and
  keep the stacks up. When they switch to APPLYING health (curing fractures), back to SPEED until
  the next sip. The latest event decides: a drink (trigger 394 -> rw2h.onTargetSipped) sets
  PRECISION, an apply (trigger 153 -> rw2h.onTargetApplied) sets SPEED. A new target starts SPEED.
  The drink line does not name the elixir, so a mana sip counts too (394 already reads every
  target drink as health). Breaking a limb uses PRECISION when the
  recorded precision hit still breaks it, else SPEED. Damage is recorded per weapon AND per focus
  (rw2h.recordHit).

KILL PATHS:
  impale (default): head/torso/wrist setup -> 6 torn tendons -> DEVASTATE LEGS (level-3 break)
                    + BATTLEFURY UPSET (prone) -> IMPALE -> DISEMBOWEL
  overwhelm:        warhammer. Prone by 6 tendons + devastate + upset ("tendons", default), or
                    by breaking a leg + upset ("break"). Then break the head (prep it with
                    SPEED), stack skull fractures, BATTLEFURY OVERWHELM at 5, then BRAIN.
  Shared: DISEMBOWEL while impaled, BISECT at <= bisectAt% (no shield), CARVE/SPLINTER to raze.

RUNEBLADE: core hugalaz, configuration sowulu isaz sleizak (EMPOWER PRIORITY SET on each weapon
change). Isaz attunes on ENGAGE, which the first attack sends.

GROUP (`sr`, 2026-12-08; `zz` is the solo route): rw2h.decideGroup below. After disembowel, bisect and the
raze (always CARVE: the group round stays on the bastard): prone -> IMPALE; a broken leg -> UPSET; else 1 skull
fracture, 1 cracked rib, then one leg with SPEED until it breaks. FALCON SLAY last, until the game answers it.
===============================================================================
]]--

rw2h = rw2h or {}

rw2h.config = rw2h.config or {
  empower            = "sowulu isaz sleizak",
  headMin            = 2,   -- skull fractures to keep up while the head is unparried
  ribsMin            = 1,   -- cracked ribs: sensitivity
  wristMin           = 1,   -- wrist fractures: lethargy
  tendonsToDevastate = 6,
  skullToOverwhelm   = 5,
  bisectAt           = 20,  -- BISECT slays an adventurer at <= 20% health
  overwhelmProne     = "tendons",  -- or "break"
  perceiveTimeout    = 1.0,
  bisectMaxAge       = 8,     -- seconds: BISECT reads a health stamp of THIS target, no older (ASSESS or a party call)
  groupHeadMin       = 1,     -- `sr`: skull fractures before the leg break (slower sips under the group's damage)
  groupRibsMin       = 1,     -- `sr`: cracked ribs before the leg break (elixirs heal less)
  groupFalcon        = true,  -- `sr`: FALCON SLAY, last in the round, until the game answers it
  -- Bastard venoms, first one the target lacks. The Infernal 2H list without curare: the user,
  -- 2026-10-28, "there is no way to stick curare" for 2H.
  venoms = {
    { venom = "euphorbia", aff = "nausea" },
    { venom = "kalmia",    aff = "asthma" },
    { venom = "xentio",    aff = "clumsiness" },
    { venom = "prefarar",  aff = "sensitivity" },
    { venom = "gecko",     aff = "slickness", needs = "asthma" },
  },
}

-- A reinstall keeps the config table of the session before: the group keys get their defaults here.
if rw2h.config.bisectMaxAge == nil then rw2h.config.bisectMaxAge = 8 end
if rw2h.config.groupHeadMin == nil then rw2h.config.groupHeadMin = 1 end
if rw2h.config.groupRibsMin == nil then rw2h.config.groupRibsMin = 1 end
if rw2h.config.groupFalcon == nil then rw2h.config.groupFalcon = true end

rw2h.state = rw2h.state or { mode = "impale", dmg = {} }

local LIMBS = { "head", "torso", "left arm", "right arm", "left leg", "right leg" }

--------------------------------------------------------------------------------
-- Reads
--------------------------------------------------------------------------------

function rw2h.hasAff(aff)
  if affConfigV3 and affConfigV3.enabled and haveAffV3 then return haveAffV3(aff) end
  return (tAffs and tAffs[aff]) and true or false
end

function rw2h.frac(kind)
  return (ataxiaTemp.fractures and tonumber(ataxiaTemp.fractures[kind])) or 0
end

function rw2h.parried(limb)
  return ataxiaTemp.parriedLimb == limb
end

function rw2h.hits(limb)
  return (lb and lb[target] and lb[target].hits and tonumber(lb[target].hits[limb])) or 0
end

function rw2h.isBroken(limb)
  local key = limb:gsub(" ", "")
  return rw2h.hits(limb) >= 100 or rw2h.hasAff("damaged" .. key) or rw2h.hasAff("mangled" .. key)
    or rw2h.hasAff("broken" .. key)
end

function rw2h.legBroken()
  return rw2h.isBroken("left leg") or rw2h.isBroken("right leg")
end

-- The first unparried limb of a pair (left first).
function rw2h.side(part)
  if rw2h.parried("left " .. part) then return "right " .. part end
  return "left " .. part
end

--------------------------------------------------------------------------------
-- Damage per weapon and focus. limb/004 calls recordHit with the PERCEIVE'd damage of each hit;
-- the focus is the one the game confirmed for that hit (ataxiaTemp.thfocus, trigger 695).
--------------------------------------------------------------------------------

function rw2h.recordHit(amount)
  local w = rw2h.state.lastWeapon
  amount = tonumber(amount)
  if not w or not amount then return end
  rw2h.state.dmg = rw2h.state.dmg or {}
  rw2h.state.dmg[w .. ":" .. (ataxiaTemp.thfocus or "none")] = amount
end

-- nil when we have never seen this weapon hit with this focus.
function rw2h.hitDamage(weapon, focus)
  return rw2h.state.dmg and rw2h.state.dmg[weapon .. ":" .. focus]
end

-- The target drank (trigger 394): they want health over fracture cures -> stack with PRECISION.
function rw2h.onTargetSipped()
  rw2h.state.stackFocus = "precision"
end

-- The target applied health to cure fractures (trigger 153) -> back to SPEED until they sip.
function rw2h.onTargetApplied()
  rw2h.state.stackFocus = "speed"
end

function rw2h.stackFocus()
  return rw2h.state.stackFocus or "speed"
end

-- PRECISION if a recorded precision hit still breaks the limb (2 fractures and the break), else
-- SPEED (the bigger hit). An unknown precision number never counts as breaking.
function rw2h.breakFocus(limb, weapon)
  local p = rw2h.hitDamage(weapon, "precision")
  if p and rw2h.hits(limb) + p >= 100 then return "precision" end
  return "speed"
end

--------------------------------------------------------------------------------
-- Command building
--------------------------------------------------------------------------------

local function newRound()
  return { parts = {}, reason = "" }
end

local function add(r, cmd) r.parts[#r.parts + 1] = cmd end

local function weaponId(w)
  return ataxia.getWeapon(w)
end

-- Wield the weapon; set the empower priority when the weapon changes.
local function use(r, w)
  local id = weaponId(w)
  add(r, "wield " .. id)
  if rw2h.state.empoweredFor ~= id then
    add(r, "empower priority set " .. rw2h.config.empower)
    r.empoweredFor = id
  end
  r.weapon = w
end

function rw2h.pickVenom()
  for _, v in ipairs(rw2h.config.venoms) do
    if not rw2h.hasAff(v.aff) and (not v.needs or rw2h.hasAff(v.needs)) then return v.venom end
  end
  return nil
end

local function venom(r)
  if r.weapon ~= "bastard" then return end
  local v = rw2h.pickVenom()
  if not v then return end
  local id = weaponId("bastard")
  add(r, "wipe " .. id)
  add(r, "envenom " .. id .. " with " .. v)
end

-- BATTLEFURY FOCUS RIDES THE ATTACK (2026-12-07). The game: "Battlefury speed/precision can now be
-- added inline at the end of a weaponmastery attack (OVERHAND MAKARIOS CURARE SPEED)"
-- (kb/raw/announcements/battlefury_inline_2026-12-07.txt). Until then a separate
-- `battlefury focus <f>` went before the attack. focus() only records the choice; attack() puts it
-- at the END of the weaponmastery attack. Inline only for the attacks with NO limb word, which
-- match the game's example exactly: overhand, underhand, carve, splinter. HEW and PULVERISE keep
-- the separate send (hitLimb). ataxiaTemp.thfocus is still set by the game's own focus line
-- (trigger 695), not here.
local function focus(r, f)
  r.focus = f
end

local function attack(r, cmd)
  add(r, r.focus and (cmd .. " " .. r.focus) or cmd)
end

-- One limb hit: overhand (head), underhand (torso), hew/pulverise (arm or leg).
local function hitLimb(r, limb, f)
  local t = target
  local limbWord = limb ~= "head" and limb ~= "torso"
  -- HEW / PULVERISE keep the OLD separate `battlefury focus <f>` before the venom, for two reasons:
  -- (1) the syntax is `HEW <target> <LEFT|RIGHT ARM|LEG>` and a focus word AFTER the limb is not
  -- captured (the game's example, OVERHAND MAKARIOS CURARE SPEED, has no limb); (2) the PRECISION
  -- fracture count (triggers 574-577, increase_fracture_count/001, rw2h.recordHit) reads
  -- ataxiaTemp.thfocus from trigger 695's focus lines, not yet seen with the inline form.
  -- Move them inline when docs/live-checks.md row 13 is confirmed live.
  if f and limbWord then
    add(r, "battlefury focus " .. f)
    r.focus = f
  elseif f then
    focus(r, f)
  end
  venom(r)
  if limb == "head" then
    attack(r, "overhand " .. t)
  elseif limb == "torso" then
    attack(r, "underhand " .. t)
  elseif r.weapon == "warhammer" then
    add(r, "pulverise " .. t .. " " .. limb)
  else
    add(r, "hew " .. t .. " " .. limb)
  end
  r.limb = limb
end

-- Which limb to stack a fracture on: head (unparried, below headMin), one cracked rib, one wrist
-- fracture, then the legs (the finisher). A parried limb is skipped.
function rw2h.pickStackLimb()
  local c = rw2h.config
  if not rw2h.parried("head") and rw2h.frac("skullfractures") < c.headMin then return "head", "skull fractures" end
  if not rw2h.parried("torso") and rw2h.frac("crackedribs") < c.ribsMin then return "torso", "one cracked rib" end
  if rw2h.frac("wristfractures") < c.wristMin then return rw2h.side("arm"), "one wrist fracture" end
  return rw2h.side("leg"), "torn tendons"
end

local function stack(r, prefix)
  local limb, why = rw2h.pickStackLimb()
  hitLimb(r, limb, (not r.noFocus) and rw2h.stackFocus() or nil)
  r.reason = (prefix or "") .. why .. " -> " .. limb
end

--------------------------------------------------------------------------------
-- Decisions. Each returns a round; the caller adds the queue prefix and ASSESS.
--------------------------------------------------------------------------------

-- Is ataxiaTemp.lastAssess a reading of THIS target, and fresh? Trigger 698 (our ASSESS) and a party member's
-- health call (ataxia_targetHealthCalled, ataxia/016) stamp lastAssessWho and lastAssessAt. A target switch
-- resets php and targetHealth but not ataxiaTemp (ataxia/016, switchTarget), so until 2026-12-08 the old
-- target's 18% could BISECT a new target at full health: a 4 s swing that slays nobody. A group switches often.
function rw2h.healthKnown()
  local t = ataxiaTemp
  if type(t.lastAssess) ~= "number" or type(target) ~= "string" then return false end
  if type(t.lastAssessWho) ~= "string" or t.lastAssessWho:lower() ~= target:lower() then return false end
  return type(t.lastAssessAt) == "number" and getEpoch() - t.lastAssessAt <= (rw2h.config.bisectMaxAge or 8)
end

-- `group`: the round is `sr`'s. Only rw2h.decide passes it; rw2h.manual (the q/a keys) never does.
local function decideShared(r, group)
  local t = target
  if rw2h.hasAff("impaled") then
    use(r, "bastard"); add(r, "disembowel " .. t); r.reason = "DISEMBOWEL"
    return true
  end
  local shield = rw2h.hasAff("shield") or (tAffs and tAffs.shield)
  local reb = rw2h.hasAff("rebounding") or (tAffs and tAffs.rebounding)
  if not shield and rw2h.healthKnown() and ataxiaTemp.lastAssess <= rw2h.config.bisectAt then
    use(r, "bastard"); add(r, "bisect " .. t); r.reason = "BISECT at " .. ataxiaTemp.lastAssess .. "%"
    return true
  end
  if shield or reb then
    if rw2h.state.mode == "overwhelm" and not group then
      use(r, "warhammer"); focus(r, "speed"); attack(r, "splinter " .. t)
    else
      use(r, "bastard"); focus(r, "speed"); attack(r, "carve " .. t)
    end
    r.reason = "raze (" .. (shield and "shield " or "") .. (reb and "rebounding" or "") .. ")"
    return true
  end
  return false
end

function rw2h.decideImpale(r)
  local t = target
  use(r, "bastard")
  if rw2h.hasAff("prone") then
    venom(r); add(r, "impale " .. t); r.reason = "IMPALE (prone)"
    return
  end
  if rw2h.frac("torntendons") >= rw2h.config.tendonsToDevastate then
    venom(r); add(r, "devastate " .. t .. " legs"); add(r, "battlefury upset " .. t)
    r.reason = "DEVASTATE LEGS + UPSET (" .. rw2h.frac("torntendons") .. " tendons)"
    return
  end
  if rw2h.legBroken() then
    -- UPSET spends battlefury balance, so this round's hit goes without a focus.
    add(r, "battlefury upset " .. t); r.noFocus = true
    stack(r, "UPSET, then ")
    return
  end
  stack(r)
end

function rw2h.decideOverwhelm(r)
  local t = target
  local c = rw2h.config
  use(r, "warhammer")
  local prone = rw2h.hasAff("prone")
  if prone and rw2h.state.overwhelmPrimed then
    add(r, "brain " .. t); r.reason = "BRAIN"; r.brain = true
    return
  end
  if prone and rw2h.frac("skullfractures") >= c.skullToOverwhelm then
    add(r, "battlefury overwhelm " .. t); r.reason = "OVERWHELM (" .. rw2h.frac("skullfractures") .. " skull)"
    r.overwhelm = true
    return
  end
  if prone then
    if not rw2h.parried("head") then
      if not rw2h.isBroken("head") then
        hitLimb(r, "head", rw2h.breakFocus("head", "warhammer")); r.reason = "break the head"
      else
        hitLimb(r, "head", "precision"); r.reason = "skull fractures for OVERWHELM"
      end
      return
    end
    stack(r, "head parried: ")
    return
  end
  if c.overwhelmProne == "tendons" and rw2h.frac("torntendons") >= c.tendonsToDevastate then
    add(r, "devastate " .. t .. " legs"); add(r, "battlefury upset " .. t)
    r.reason = "DEVASTATE LEGS + UPSET"
    return
  end
  if rw2h.legBroken() then
    add(r, "battlefury upset " .. t); r.noFocus = true
    stack(r, "UPSET, then ")
    return
  end
  if c.overwhelmProne == "break" then
    local leg = rw2h.side("leg")
    hitLimb(r, leg, rw2h.breakFocus(leg, "warhammer")); r.reason = "break " .. leg
    return
  end
  stack(r)
end

-- THE GROUP ROUND (`sr`, 2026-12-08). The maintainer asked why the Two Handed Runewarden had no group set-up;
-- `sr` had a Runewarden branch for Dual Blunt only. In a group the target dies to the group's damage, so this
-- round does not stack 6 tendons for DEVASTATE: it gives the group what 2H gives best, in this order
-- (after DISEMBOWEL, BISECT and the raze of decideShared, which strip the shield or rebounding for everybody):
--   prone (by anyone)  -> IMPALE: the target cannot walk away, and DISEMBOWEL follows
--   6 torn tendons     -> DEVASTATE LEGS + UPSET (a solo stack that is already there)
--   a broken leg       -> UPSET, and the hit goes to the head (skull fractures), else the torso
--   else               -> the head to groupHeadMin skull fractures (sips slow down under everybody's damage),
--                         one cracked rib (elixirs heal less: kb/classes/runewarden.md, Underhand),
--                         then ONE leg with SPEED until it breaks, for UPSET
-- Focus is SPEED: "by focusing on speed, the next attack will be sped up" (kb/classes/runewarden.md, Focus).
-- The leg break takes PRECISION only when a recorded precision hit still breaks it (breakFocus), as in solo.
-- No PRECISION stacking on a sip: in a group the target sips all the time.
function rw2h.groupFollowUp()
  if not rw2h.parried("head") then return "head", "skull fractures" end
  if not rw2h.parried("torso") then return "torso", "cracked ribs" end
  return rw2h.side("leg"), "torn tendons"
end

function rw2h.decideGroup(r)
  local t = target
  local c = rw2h.config
  use(r, "bastard")
  if rw2h.hasAff("prone") then
    venom(r); add(r, "impale " .. t); r.reason = "IMPALE (prone)"
    return
  end
  if rw2h.frac("torntendons") >= c.tendonsToDevastate then
    venom(r); add(r, "devastate " .. t .. " legs"); add(r, "battlefury upset " .. t)
    r.reason = "DEVASTATE LEGS + UPSET (" .. rw2h.frac("torntendons") .. " tendons)"
    return
  end
  if rw2h.legBroken() then
    -- UPSET spends battlefury balance, so this round's hit goes without a focus (as in solo).
    add(r, "battlefury upset " .. t)
    local limb, why = rw2h.groupFollowUp()
    hitLimb(r, limb, nil)
    r.reason = "UPSET, then " .. why .. " -> " .. limb
    return
  end
  if not rw2h.parried("head") and rw2h.frac("skullfractures") < (c.groupHeadMin or 1) then
    hitLimb(r, "head", "speed"); r.reason = "skull fractures -> head"
    return
  end
  if not rw2h.parried("torso") and rw2h.frac("crackedribs") < (c.groupRibsMin or 1) then
    hitLimb(r, "torso", "speed"); r.reason = "one cracked rib -> torso"
    return
  end
  local leg = rw2h.side("leg")
  hitLimb(r, leg, rw2h.breakFocus(leg, "bastard"))
  r.reason = "break " .. leg .. " for UPSET (" .. math.floor(rw2h.hits(leg)) .. "%)"
end

-- The whole round as one command string, or nil.
function rw2h.decide()
  local r = newRound()
  local s = rw2h.state
  if not decideShared(r, s.group) then
    if s.group then rw2h.decideGroup(r)
    elseif s.mode == "overwhelm" then rw2h.decideOverwhelm(r)
    else rw2h.decideImpale(r) end
  end
  add(r, "assess " .. target)
  -- FALCON SLAY sets the falcon on the target; it keeps attacking (an enemy falcon "dives at" its victim again
  -- and again in kb/raw/logs/2026-10-27_shikudo-group-mhaldor.txt). Its cost is not captured, so it goes LAST
  -- (.claude/AGENTS.md, "A cost nobody captured is not a free cost"), after ENGAGE too (rw2h.sendAttack), which
  -- spends 2.50 s of equilibrium (kb/classes/abadmin.json, Engage).
  -- THE STAMP IS THE GAME'S LINE: trigger 301 reads "Through the bond with your falcon, you ask it to attack X."
  -- into `falconattack`, and switchTarget (ataxia/016) sends ORDER FALCON PASSIVE and clears it, also for the
  -- same name typed twice. With no answer (refused, held, no falcon with us) the SLAY goes again after
  -- FALCON_RETRY seconds; s.falconSent only stops a resend in every round. A new target clears it (dispatch).
  if s.group and rw2h.config.groupFalcon and not falconattack and not rw2h.falconPending() then
    r.falcon = "falcon slay " .. target
  end
  return r
end

--------------------------------------------------------------------------------
-- Perceive, then decide
--------------------------------------------------------------------------------

local function arm(fnName, ...)
  local s = rw2h.state
  s.triggers = s.triggers or {}
  local id = fnName(...)
  s.triggers[#s.triggers + 1] = id
  return id
end

local function disarmPerceive()
  local s = rw2h.state
  for _, id in ipairs(s.triggers or {}) do killTrigger(id) end
  s.triggers = {}
  if s.perceiveTimer then killTimer(s.perceiveTimer); s.perceiveTimer = nil end
  s.awaiting = false
end

-- The header line of OUR perceive: a fresh snapshot starts here.
function rw2h.onPerceiveHeader(name)
  local s = rw2h.state
  if not s.awaiting or not name or name:lower() ~= (target or ""):lower() then return end
  ataxiaTemp.fractures = { skullfractures = 0, wristfractures = 0, torntendons = 0, crackedribs = 0 }
  ataxiaTemp.parriedLimb = "none"
  s.headerSeen = true
  if tempPromptTrigger then
    arm(tempPromptTrigger, function() rw2h.onPerceiveDone() end, 1)
  end
end

-- The perceive answer is complete (the prompt after it): decide now.
function rw2h.onPerceiveDone()
  local s = rw2h.state
  if not s.awaiting then return end
  disarmPerceive()
  s.perceivedFor = target
  rw2h.dispatch()
end

function rw2h.perceive()
  local s = rw2h.state
  s.awaiting, s.headerSeen, s.perceiveTarget = true, false, target
  arm(tempRegexTrigger, "^Narrowing your gaze upon (\\w+), you take stock of \\w+ current injuries\\.$",
    function() rw2h.onPerceiveHeader(matches[2]) end)
  s.perceiveTimer = tempTimer(rw2h.config.perceiveTimeout, function()
    if not rw2h.state.awaiting then return end
    rw2h.echo("<orange>no PERCEIVE answer -- deciding on the last known state")
    rw2h.onPerceiveDone()
  end)
  send("battlefury perceive " .. target, false)
end

-- THE DECISION LOG (misc_scripts/034; docs/plans/decision-log.md, Stage 4b). The pvp frame the key alias
-- opened (a round no key started: a prompt, a timer: opens its own here, as combatQueue does) gets this
-- dispatcher's choice and the options it refused. All of it is a no-op with the log off or no pvp frame on
-- top. THE INVARIANT: a record call never changes a return value, a send or a state.
local wHead, wMine, wRoute, wCq = nil, nil, nil, nil

local function wTop()
  local W = ataxiaWhy
  if not (W and W.live and W.live()) then return nil end
  local ok, top = pcall(function() local w = W.state(); return w.stack[#w.stack] end)
  if ok and top == "pvp" then return W end
  return nil
end

local function wOpen(route)
  wHead, wMine, wRoute, wCq = type(route) == "table" and route[1] or route, nil, nil, nil
  local W = ataxiaWhy
  if not (W and W.on and W.live and W.open) then return end
  pcall(function()
    if W.on() and not W.live() then W.open("pvp", { press = "other" }) end
  end)
  if wTop() then
    pcall(function()
      local f = ataxiaWhy.state().frames.pvp
      local names = type(route) == "table" and route or { route }
      for _, nm in ipairs(names) do
        if f and f.pick == nm then
          wRoute = nm
          if f.pickWhy then wHead = nm .. ": " .. f.pickWhy end
          break
        end
      end
    end)
  end
end

local function wSkip(name, why, ...)
  local W = wTop()
  if not W then return end
  local n = select("#", ...)
  local args = { ... }
  for i = 1, n do args[i] = tostring(args[i]) end
  W.skip(name, why, unpack(args, 1, n))
end

local function wHold(why, ...)
  local W = wTop()
  if not W then return end
  local n = select("#", ...)
  local args = { ... }
  for i = 1, n do args[i] = tostring(args[i]) end
  W.hold(why, unpack(args, 1, n))
end

-- combatQueue() runs BEFORE the round's pick. A choice it takes (parry, chase) becomes the frame's pick when the frame
-- has none (ataxia/003 queueWhy); the round must stay the pick, and that choice a `TAKEN:` skip. wMark reads the
-- frame's pick before the call, wNoteCq afterwards: a pick that is new or changed is combatQueue's.
local function wMark()
  local W = wTop()
  if not W then return nil end
  local ok, f = pcall(function() return W.state().frames.pvp end)
  if ok and type(f) == "table" then return { pick = f.pick, why = f.pickWhy } end
  return nil
end

local function wNoteCq(mark)
  local W = wTop()
  if not (W and mark) then return end
  pcall(function()
    local f = W.state().frames.pvp
    if f and f.pick and (f.pick ~= mark.pick or f.pickWhy ~= mark.why) then
      wCq = { name = f.pick, why = f.pickWhy }
    end
  end)
end

-- The pick. A pick another system made before this dispatch (the alias's) stays; ours then becomes a TAKEN skip.
-- combatQueue's pick of this call is replaced by ours (see wMark).
local function wPick(name, why, ...)
  local W = wTop()
  if not W then return end
  local n = select("#", ...)
  local args = { ... }
  for i = 1, n do args[i] = tostring(args[i]) end
  pcall(function()
    local text = tostring(wHead) .. " | " .. string.format(why, unpack(args, 1, n))
    local f = W.state().frames.pvp
    if wCq then
      wMine = name
      W.pick(name, "%s", text)
      W.skip(wCq.name, "TAKEN: %s", tostring(wCq.why))
      wCq = nil
    elseif f and f.pick and f.pick ~= wRoute and f.pick ~= wMine then
      W.skip(name, "TAKEN: %s", text)
    else
      wMine = name
      W.pick(name, "%s", text)
    end
  end)
end

--------------------------------------------------------------------------------
-- Dispatch
--------------------------------------------------------------------------------

function rw2h.echo(text)
  cecho("\n<dark_orchid>[<light_slate_blue>2H<dark_orchid>]<lavender> " .. text)
end

-- The mode the decision log and the echo name: "group" while `sr` drives, else the solo mode.
function rw2h.modeName()
  local s = rw2h.state
  return s.group and "group" or tostring(s.mode)
end

function rw2h.setMode(mode)
  if mode ~= "impale" and mode ~= "overwhelm" then
    return rw2h.echo("Modes: impale, overwhelm.")
  end
  rw2h.state.mode = mode
  rw2h.echo("Mode: <white>" .. mode)
end

-- `tail` (the group round's FALCON SLAY) goes after ENGAGE.
function rw2h.sendAttack(atk, tail)
  local line = "queue addclearfull free " .. atk
  if not engaged then
    line = line .. ";engage " .. target
    engaged = true
  end
  if tail then line = line .. ";" .. tail end
  send(line)
end

-- A FALCON SLAY of ours for this target that the game has not answered yet, younger than FALCON_RETRY.
local FALCON_RETRY = 10
function rw2h.falconPending()
  local f = rw2h.state.falconSent
  return f ~= nil and f.who == target and getEpoch() - f.at < FALCON_RETRY
end

-- `press`: "solo" from `zz` (152), "group" from `sr` (154). nil is a replay of the same round (the perceive
-- answer, the rebound hold), which keeps the press that started it.
function rw2h.dispatch(press)
  local s = rw2h.state
  wOpen("rw2h.dispatch")
  if not target or target == "" then wHold("rw2h.dispatch: no target set") return ataxiaEcho("No target set!") end
  if gmcp.Char.Vitals.bal ~= "1" then wHold("rw2h.dispatch: balance is %s, not 1", gmcp.Char.Vitals.bal) return end
  if not (ataxia.playersHere and table.contains(ataxia.playersHere, target)) then
    wHold("rw2h.dispatch: %s is not in ataxia.playersHere", target)
    return
  end
  -- A leader's call switched the target while we waited: that answer is about the old target. Drop the wait
  -- (and its 1 s timeout) and perceive the new one now.
  if s.awaiting and s.perceiveTarget and s.perceiveTarget ~= target then disarmPerceive() end
  if s.awaiting then wHold("rw2h.dispatch: the perceive answer is still awaited, no decision yet") return end
  -- The press is written only here, past the holds that drop it: a refused press of the other key must not turn a
  -- pending replay (the perceive answer) into its own kind. The rebound hold replays THIS press.
  if press == "group" then s.group = true elseif press == "solo" then s.group = false end
  if reboundHold and reboundHold.gate(rw2h.dispatch) then
    wHold("rw2h.dispatch: rebound hold (waiting for our rebounding to drop)")
    return
  end

  if s.lastTarget ~= target then
    s.lastTarget, s.overwhelmPrimed, s.perceivedFor, s.stackFocus, s.falconSent = target, false, nil, nil, nil
  end
  if not lb[target] then lb[target] = { hits = {} } end
  lb[target].hits = lb[target].hits or {}
  for _, limb in ipairs(LIMBS) do lb[target].hits[limb] = lb[target].hits[limb] or 0 end
  ataxiaTemp.fractures = ataxiaTemp.fractures
    or { skullfractures = 0, wristfractures = 0, torntendons = 0, crackedribs = 0 }

  -- Perceive first; the answer calls dispatch again.
  if s.perceivedFor ~= target then
    wPick("perceive", "no perceive answer for %s yet (perceived for %s): battlefury perceive goes first and the answer calls dispatch again, mode %s",
      target, tostring(s.perceivedFor), rw2h.modeName())
    return rw2h.perceive()
  end
  s.perceivedFor = nil

  if getLockingAffliction then getLockingAffliction() end
  if checkTargetLocks then checkTargetLocks() end

  -- combatQueue() BEFORE the decision (as Shaman and Psion, 2026-12-08 review): on Deliverance it calls the party
  -- off, sends `cq all` and `nt`, and a round built before it went out at the old target.
  local before = target
  local mark = wMark()
  local pre = combatQueue()
  wNoteCq(mark)
  if tdeliverance == true or target ~= before then
    wHold("rw2h.dispatch: Deliverance on %s (combatQueue called a new target: %s); no round this press",
      tostring(before), tostring(target))
    return
  end

  local r = rw2h.decide()
  local sp = ataxia.settings.separator or ";"
  if wTop() then
    local reason = tostring(r.reason)
    if not reason:find("^DISEMBOWEL") then wSkip("disembowel", "needs the target impaled (impaled is %s)", tostring(rw2h.hasAff("impaled"))) end
    if not reason:find("^BISECT") then
      local at = ataxiaTemp.lastAssessAt
      wSkip("bisect", "needs no shield (%s) and a reading of this target in the last %ss at %s%% or under (it is %s, of %s, %s)",
        tostring(rw2h.hasAff("shield") or (tAffs and tAffs.shield)), tostring(rw2h.config.bisectMaxAge),
        tostring(rw2h.config.bisectAt), tostring(ataxiaTemp.lastAssess), tostring(ataxiaTemp.lastAssessWho),
        type(at) == "number" and string.format("%.1fs ago", getEpoch() - at) or "no time")
    end
    if not reason:find("^raze") then wSkip("raze", "needs a shield or rebounding up (shield %s, rebounding %s)", tostring(rw2h.hasAff("shield")), tostring(rw2h.hasAff("rebounding"))) end
    -- The group round without its FALCON SLAY says why (the trap sheet: silence is not an answer).
    if s.group and not r.falcon then
      local f = s.falconSent
      wSkip("falcon slay", "%s", not rw2h.config.groupFalcon and "groupFalcon is off (rw2h.config.groupFalcon)"
        or falconattack and "the falcon already attacks (falconattack set by the game's line, trigger 301)"
        or string.format("our FALCON SLAY at %s waits for the game's answer (sent %.1fs ago, resend after %ss)",
          tostring(f and f.who), f and (getEpoch() - f.at) or 0, tostring(FALCON_RETRY)))
    end
    wPick(reason, "mode %s | skull fractures %s, cracked ribs %s, wrist fractures %s, torn tendons %s | parried %s, prone %s, leg broken %s%s",
      rw2h.modeName(), rw2h.frac("skullfractures"), rw2h.frac("crackedribs"), rw2h.frac("wristfractures"), rw2h.frac("torntendons"),
      tostring(ataxiaTemp.parriedLimb or "none"), tostring(rw2h.hasAff("prone")), tostring(rw2h.legBroken()), r.focus and (" | focus " .. tostring(r.focus)) or "")
  end
  rw2h.sendAttack(pre .. table.concat(r.parts, sp), r.falcon)
  s.lastWeapon = r.weapon
  if r.empoweredFor then s.empoweredFor = r.empoweredFor end
  if r.overwhelm then s.overwhelmPrimed = true end
  if r.brain then s.overwhelmPrimed = false end
  if r.falcon then s.falconSent = { who = target, at = getEpoch() } end
  rw2h.echo(string.format("<white>%s%s<dim_grey> | SF %d CR %d WF %d TT %d | parry %s%s",
    s.group and "group: " or "", r.reason, rw2h.frac("skullfractures"), rw2h.frac("crackedribs"), rw2h.frac("wristfractures"),
    rw2h.frac("torntendons"), ataxiaTemp.parriedLimb or "none", r.focus and (" | " .. r.focus) or ""))
end

-- Manual limb hit for the q<limb>/a<limb> aliases: perceive is skipped, the limb is yours; the
-- focus follows the same SPEED/PRECISION rule as the automatic offence.
function rw2h.manual(code, weapon)
  local map = { ll = "left leg", rl = "right leg", la = "left arm", ra = "right arm", hh = "head", tt = "torso" }
  local limb = map[code]
  if not limb or not target then return end
  local before = target
  local pre = combatQueue()
  if tdeliverance == true or target ~= before then return rw2h.echo("Deliverance: no hit on " .. tostring(before)) end
  local r = newRound()
  if not decideShared(r) then
    use(r, weapon)
    hitLimb(r, limb, rw2h.stackFocus())
  end
  add(r, "assess " .. target)
  rw2h.sendAttack(pre .. table.concat(r.parts, ataxia.settings.separator or ";"))
  rw2h.state.lastWeapon = r.weapon
  if r.empoweredFor then rw2h.state.empoweredFor = r.empoweredFor end
end
