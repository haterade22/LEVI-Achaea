--[[mudlet
type: script
name: CC_Apostate
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- APOSTATE
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[mudlet
type: script
name: CC_Apostate
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- APOSTATE
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[mudlet
type: script
name: CC_Apostate
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- APOSTATE
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--------------------------------------------------------------------------------
-- CC_Apostate: Unified Apostate Offensive System (V3 Integration)
--
-- Replaces old files 001-014 with a single namespace-based system.
-- Backward-compat wrappers, daemon utilities, and nightmare tracking below.
-- Integrates with Affliction Tracker V3 (probability-based), V2, or V1.
--
-- Kill Routes (6 modes):
--   1. True Lock  - DEADEYES curse delivery building toward truelock
--   2. Mental     - Flood goldenseal+lobelia (IMP→STU→DIZ→VER) then lock
--   3. Group      - Pure lock pieces, no hinder, no probability gates
--   4. Corrupt    - Stack afflictions then demon corrupt for damage/catharsis
--   5. Vivisect   - Truelock -> prone -> shrivel 4 limbs -> vivisect
--   6. Sleep      - Build asthma + impatience + hypersomnia -> sleep curse
--
-- DEADEYES delivers 2 curses per action (2.3s balance).
-- Curses are selected independently via a dual-slot system:
--
--   Curse 1 (primary) - Truelock chain with asthma-conditional branching:
--     No asthma: clumsiness(33%) -> weariness(33%) -> asthma
--     With asthma(50%+): manaleech -> impatience -> sicken (slickness)
--     -> anorexia -> weariness -> class lock aff -> voyria (fallback)
--     Once asthma lands, clumsiness is skipped — lock speed over hinder.
--     Clumsy+weariness are both kelp-cured: forces 2 kelp eats before asthma.
--
--   Curse 2 (secondary) - Paralysis-first, then fill missing lock pieces:
--     paralysis -> asthma -> manaleech (gated by asthma) -> impatience
--     -> sicken (slickness) -> anorexia -> weariness -> class lock aff -> voyria
--
-- Manaleech is smoke-cured: only delivered behind asthma.
-- Sicken delivers slickness when manaleech is present on the target.
-- Asthma blocks smoke cures, protecting manaleech and slickness once applied.
--
-- Lock progression: softlock (asthma+anorexia+slickness) -> hardlock (+impatience)
--   -> truelock (+paralysis) -> class lock aff for kill
--
-- Corrupt damage: physical affs x7 + mental affs x8 + smoke affs x9,
-- weighted by V3 probability when available.
--------------------------------------------------------------------------------

apostate = apostate or {}

--------------------------------------------------------------------------------
-- STATE & CONFIG
--------------------------------------------------------------------------------

apostate.state = {
  mode = "lock",            -- "lock", "corrupt", "vivisect", "sleep", "group", "mental"
  corrupted = false,        -- corrupt has been fired (awaiting catharsis)
  lastCorruptTime = 0,      -- corrupt cooldown tracking
  daeggerhere = false,      -- daegger summoned
  freshblood = false,       -- fresh blood available for bloodpact
  fiendthing = "nightmare", -- preferred lesser daemon
  wantDisloyalty = false,   -- disfigure toggle
  disfigureSent = false,    -- disfigure spam protection (once per asthma round)
  disfigureTrigger = nil,   -- one-shot tempTrigger ID for disfigure on deadeyes text
  pendingDisfigure = false, -- flag: disfigure should fire with next deadeyes
  asthmaConfirmTimer = nil, -- timer: confirm asthma present if target doesn't smoke
  baalzadeenSummoned = false, -- summon sent, awaiting GMCP confirmation
  partyrelay = true,        -- relay to party
}

apostate.config = {
  corruptThreshold = 0.7,   -- V3 probability threshold for corrupt damage calc
  lockThreshold = 0.3,      -- V3 threshold for "has affliction" in lock decisions
  catharsisThreshold = 50,  -- mana % for catharsis execute
  sapThreshold = 60,        -- mana % for sap consideration
  debugEcho = false,        -- echo debug info
}

-- Internal: current curse selections
apostate.curses = {}

--------------------------------------------------------------------------------
-- THE DECISION LOG (misc_scripts/034_Decision_Log.lua; docs/plans/decision-log.md, Stage 4b).
-- Each round says, in the `pvp` frame the attack key opened (or one dispatch opens when none is
-- open: a rebound-hold replay, a corrupt/catharsis trigger), what it chose and why: the kill
-- stage, the two DEADEYES curses with the afflictions read, each finisher and curse it looked at
-- and refused, and every guard return as a hold.
-- THE INVARIANT: nothing here changes a return value, a send or a state (V3 included): it only
-- reads (hasAff, getAffProb, getLocks are pure reads of the V3 cache). Nothing is formatted
-- while the log is off or no frame is open (whyLive), and each record body runs in pcall.
-- The curse refusals are buffered and written at the pick, after the finisher skips, so that a
-- curse refused by one slot and chosen by the other is not shown as refused, and the 16-skip
-- cap of a frame drops curse detail before it drops a finisher's reason.
--------------------------------------------------------------------------------
local why = { route = nil, act = nil, buf = {}, n = 0 }

local function whyLive()
  local W = ataxiaWhy
  return W ~= nil and W.live ~= nil and W.live() == true
end

-- A round not started by a key: open a `pvp` frame when the log is on and none is open.
local function whyOpenBody()
  local W = ataxiaWhy
  if not W.on() then return end
  local w = W.state()
  if w and w.frames and w.frames.pvp ~= nil then return end
  W.open("pvp", { press = "other", via = "apostate.dispatch" })
end
local function whyOpen()
  local W = ataxiaWhy
  if W and W.on and W.state and W.open then pcall(whyOpenBody) end
end

-- "apostate.dispatch (zz, mode lock)": the key comes from the frame the alias opened.
local function whyHead()
  local W = ataxiaWhy
  local w = W.state and W.state()
  local f = w and w.frames and w.frames.pvp
  local key = (f and f.facts and f.facts.press) or "other"
  return string.format("apostate.dispatch (%s, mode %s)", tostring(key), tostring(apostate.state.mode))
end

local function whyPct(aff)
  return math.floor((apostate.getAffProb(aff) or 0) * 100 + 0.5)
end

local function holdBody(fmt, ...)
  ataxiaWhy.hold("%s: " .. fmt, whyHead(), ...)
end
-- A guard return that sends nothing.
local function aHold(fmt, ...)
  if not whyLive() then return end
  pcall(holdBody, fmt, ...)
end

-- A curse looked at and refused, buffered until the pick (slot "1" or "2").
local function cSkipBody(slot, name, fmt, ...)
  local n = why.n + 1
  why.n = n
  why.buf[2 * n - 1] = name
  why.buf[2 * n] = slot .. ": " .. string.format(fmt, ...)
end
local function cSkip(slot, name, fmt, ...)
  if not whyLive() then return end
  pcall(cSkipBody, slot, name, fmt, ...)
end
-- Refused: the target has the affliction (haveAff's 30%), or (slot 2) it is curse 1.
local function cHas(slot, curse, aff, c1)
  if not whyLive() then return end
  if slot == "2" and c1 == curse then
    cSkip(slot, curse, "it is curse 1")
  else
    cSkip(slot, curse, "the target has %s (%d%%)", aff, whyPct(aff))
  end
end
-- The class lock affliction was refused: none for this class, or the target has it.
local function cLock(slot, affName, curse, c1)
  if not whyLive() then return end
  if not affName then
    cSkip(slot, "class lock", "no class lock affliction for this target")
  elseif slot == "2" and c1 == curse then
    cSkip(slot, tostring(curse), "the class lock affliction is curse 1")
  else
    cSkip(slot, tostring(curse), "the class lock affliction %s is up (%d%%)", affName, whyPct(affName))
  end
end
-- Refused with one affliction's probability in the reason (read only while recording).
local function cAt(slot, name, fmt, aff)
  if not whyLive() then return end
  cSkip(slot, name, fmt, whyPct(aff))
end
-- The curse route of this round (selectCurses), with the lock stage read from V3.
local function routeBody(kind, locks, lockAff)
  local stage = string.format("soft %d%% hard %d%% true %d%%", math.floor((locks.softlock or 0) * 100 + 0.5),
    math.floor((locks.hardlock or 0) * 100 + 0.5), math.floor((locks.truelock or 0) * 100 + 0.5))
  local r
  if kind == "curseward" then
    r = "curseward is up: breach it first"
  elseif kind == "classlock" then
    r = string.format("truelock: the class lock affliction %s is missing", tostring(lockAff))
  elseif kind == "group" then
    r = "group: lock pieces only, no hinder"
  elseif kind == "mental" then
    local certain = isAffCertainV3 and isAffCertainV3("impatience") and "certain" or "not certain"
    r = string.format("mental: impatience %s, %d of stupidity/dizziness/vertigo%s", certain,
      apostate.mentalStackCount(), apostate.mentalReady() and ": flood done, lock curses" or ": flooding")
  else
    local a = whyPct("asthma")
    r = string.format("%s: asthma %d%% (%s)", apostate.state.mode == "lock" and "lock" or
      ("mode " .. tostring(apostate.state.mode) .. " uses the lock curses"), a,
      apostate.getAffProb("asthma") >= 0.33 and "the lock pieces" or "below 33: the kelp stack first")
  end
  if kind ~= "classlock" and (locks.truelock or 0) >= 0.7 then
    r = r .. ", truelock but no class lock affliction is missing"
  end
  why.route = r .. "; " .. stage
end
local function noteRoute(kind, locks, lockAff)
  if not whyLive() then return end
  pcall(routeBody, kind, locks, lockAff)
end

--------------------------------------------------------------------------------
-- V3 ROUTING HELPERS (Blademaster pattern)
--------------------------------------------------------------------------------

-- Check if target has an affliction (V3 is always on, routes through global haveAff)
function apostate.hasAff(aff)
  return haveAff(aff)
end

-- Get affliction probability (0.0-1.0).
function apostate.getAffProb(aff)
  return getAffProbabilityV3 and getAffProbabilityV3(aff) or 0
end

-- Check which tracking system is active
function apostate.getTrackingSystem()
  return "V3"
end

-- Get lock status with probabilities
function apostate.getLocks()
  if affConfigV3 and affConfigV3.enabled and getLockStatusV3 then
    return getLockStatusV3()
  end
  -- Fallback: boolean-based lock detection
  local hasAll = function(affs)
    for _, aff in ipairs(affs) do
      if not apostate.hasAff(aff) then return 0 end
    end
    return 1.0
  end
  return {
    softlock = hasAll({"anorexia", "asthma", "slickness"}),
    hardlock = hasAll({"anorexia", "asthma", "slickness", "impatience"}),
    truelock = hasAll({"anorexia", "asthma", "slickness", "impatience", "paralysis"}),
  }
end

--------------------------------------------------------------------------------
-- CORRUPT DAMAGE CALCULATOR (V3-aware)
--------------------------------------------------------------------------------

function apostate.corruptDmg()
  local physAffs = {
    "clumsiness", "paralysis", "asthma", "sensitivity",
    "nausea", "stupidity", "impatience",
  }
  local mentalAffs = {
    "vertigo", "agoraphobia", "dizziness", "claustrophobia",
    "paranoia", "dementia", "masochism", "recklessness",
    "epilepsy", "confusion", "anorexia", "addiction", "weariness",
  }
  local smokeAffs = {"manaleech", "healthleech"}

  local total = 0
  for _, aff in ipairs(physAffs) do
    total = total + (apostate.getAffProb(aff) * 7)
  end
  for _, aff in ipairs(mentalAffs) do
    total = total + (apostate.getAffProb(aff) * 8)
  end
  for _, aff in ipairs(smokeAffs) do
    total = total + (apostate.getAffProb(aff) * 9)
  end
  return total
end

--------------------------------------------------------------------------------
-- DUAL-SLOT CURSE PRIORITY ENGINE
--
-- DEADEYES takes 2 curses. Each slot has its own independent priority chain.
-- selectCurses() orchestrates both and handles overrides (curseward, truelock).
--
-- Curse 1 (selectPrimaryCurse): Truelock chain, asthma-conditional
--   No asthma: clumsiness(33%) -> asthma
--   With asthma: manaleech -> impatience -> sicken -> anorexia
--   -> class lock aff -> voyria (fallback)
--
-- Curse 2 (selectSecondaryCurse): Paralysis-first, then fill lock pieces
--   paralysis -> asthma -> manaleech(gated) -> impatience -> sicken -> anorexia
--   -> class lock aff -> voyria (fallback)
--
-- Curse 2 never duplicates curse 1 (c1 passed as parameter to avoid overlap).
-- Manaleech is smoke-cured: only delivered behind asthma.
-- Sicken delivers slickness when manaleech is present on target.
--------------------------------------------------------------------------------

-- Filler afflictions shared by both curse slots
apostate.fillers = {
  {aff = "stupidity",      curse = "stupid"},
  {aff = "dizziness",      curse = "dizzy"},
  {aff = "weariness",      curse = "weariness"},
  {aff = "nausea",         curse = "vomiting"},
  {aff = "confusion",      curse = "confusion"},
  {aff = "addiction",       curse = "addiction"},
  {aff = "epilepsy",       curse = "epilepsy"},
  {aff = "dementia",       curse = "dementia"},
  {aff = "vertigo",        curse = "vertigo"},
  {aff = "recklessness",   curse = "reckless"},
  {aff = "masochism",      curse = "masochism"},
  {aff = "agoraphobia",    curse = "agoraphobia"},
  {aff = "claustrophobia", curse = "claustrophobia"},
  {aff = "paranoia",       curse = "paranoia"},
}

-- Evileye curse name conversion for getLockingAffliction() mismatches
local EVILEYE_CURSE_MAP = {
  paralyse = "paralysis",     -- Jester, Occultist, Shaman, Underworld
}

local function toEvileyeCurse(curse)
  return EVILEYE_CURSE_MAP[curse] or curse
end

-- Curse 1: Truelock priority chain (V3-aware gating)
-- Without asthma: clumsiness(33%) → weariness(33%) → asthma (kelp stack: both must stick before asthma)
-- With asthma(33%+): manaleech + disfigure → impatience → slickness → anorexia → weariness → class lock → voyria
-- Manaleech at 33% asthma = early pressure: if they smoke, asthma collapses to 0%.
-- If they don't smoke, asthma is confirmed and manaleech sticks.
-- Once asthma lands, skip clumsiness entirely and push lock pieces ASAP.
function apostate.selectPrimaryCurse()
  local asthmaProb = apostate.getAffProb("asthma")

  if asthmaProb >= 0.33 then
    -- Asthma likely → push manaleech + disfigure (probes asthma: smoke = no asthma, no smoke = confirmed)
    -- Skip clumsiness: lock speed > hinder pressure
    if not apostate.hasAff("manaleech") then return "manaleech" end
    cHas("1", "manaleech", "manaleech")
    if not apostate.hasAff("impatience") then return "impatience" end
    cHas("1", "impatience", "impatience")

    -- Slickness via sicken (delivers slickness when manaleech present)
    if apostate.hasAff("impatience") and not apostate.hasAff("slickness") then
      return "sicken"
    end
    cHas("1", "sicken", "slickness")

    -- Anorexia only after slickness (no point blocking eating if they can still apply)
    if apostate.hasAff("slickness") and not apostate.hasAff("anorexia") then
      return "anorexia"
    end
    if whyLive() and not apostate.hasAff("slickness") then
      cAt("1", "anorexia", "slickness is not up (%d%%): no anorexia before it", "slickness")
    else
      cHas("1", "anorexia", "anorexia")
    end

    -- Weariness (truelock piece)
    if not apostate.hasAff("weariness") then return "weariness" end
    cHas("1", "weariness", "weariness")
  else
    -- No asthma: build kelp stack (clumsy+weariness) then push asthma
    -- Both are kelp-cured — delivering both forces target to eat kelp twice before asthma.
    -- Only advance to asthma once BOTH are at 33%+.
    if apostate.getAffProb("clumsiness") < 0.33 then return "clumsy" end
    cAt("1", "clumsy", "clumsiness is at %d%% (the kelp stack wants 33)", "clumsiness")
    if apostate.getAffProb("weariness") < 0.33 then return "weariness" end
    cAt("1", "weariness", "weariness is at %d%% (the kelp stack wants 33)", "weariness")
    return "asthma"
  end

  -- Class lock affliction (recklessness, voyria, etc.)
  if getLockingAffliction then
    local lockAffName = getLockingAffliction("name")
    local lockAffCurse = toEvileyeCurse(getLockingAffliction())
    if lockAffName and not apostate.hasAff(lockAffName) then
      return lockAffCurse
    end
    cLock("1", lockAffName, lockAffCurse)
  end

  -- Voyria fallback (syphon cures it every 10s, always useful pressure)
  return "plague"
end

-- Curse 2: Paralysis-first, then fill missing lock pieces
-- Manaleech gated behind asthma (smoke-cured without it)
-- When c1 is anorexia, pair with sicken to fill uncertain slickness/paralysis.
function apostate.selectSecondaryCurse(c1)
  -- Anorexia + sicken pairing: sicken fills whatever cascade piece is missing
  -- (slickness if they lost it, paralysis if slickness is stuck)
  -- Only skip when both slickness AND paralysis are confirmed at 100%
  if c1 == "anorexia" then
    if apostate.getAffProb("slickness") < 1.0 or apostate.getAffProb("paralysis") < 1.0 then
      return "sicken"
    end
    cSkip("2", "sicken", "no pairing with anorexia: slickness and paralysis are both certain")
  end

  -- 1. Paralysis: always first
  if not apostate.hasAff("paralysis") and c1 ~= "paralysis" then
    return "paralysis"
  end
  cHas("2", "paralysis", "paralysis", c1)

  -- 2. Fill missing lock pieces (skipping c1)
  -- Asthma first (blocks smoking, protects manaleech)
  if not apostate.hasAff("asthma") and c1 ~= "asthma" then return "asthma" end
  cHas("2", "asthma", "asthma", c1)

  -- Manaleech at 50%+ asthma (smoke-cured without it; also probes asthma certainty)
  if apostate.getAffProb("asthma") >= 0.33 and not apostate.hasAff("manaleech") and c1 ~= "manaleech" then
    return "manaleech"
  end
  if whyLive() and c1 ~= "manaleech" and apostate.getAffProb("asthma") < 0.33 then
    cAt("2", "manaleech", "asthma is at %d%%: manaleech is smoked off below 33", "asthma")
  else
    cHas("2", "manaleech", "manaleech", c1)
  end

  if not apostate.hasAff("impatience") and c1 ~= "impatience" then return "impatience" end
  cHas("2", "impatience", "impatience", c1)

  -- Slickness via sicken (gated by impatience + asthma 50%+)
  if apostate.hasAff("impatience") and apostate.getAffProb("asthma") >= 0.33
     and not apostate.hasAff("slickness") and c1 ~= "sicken" then
    return "sicken"
  end
  if whyLive() and c1 ~= "sicken" and not apostate.hasAff("impatience") then
    cAt("2", "sicken", "impatience is not up (%d%%)", "impatience")
  elseif whyLive() and c1 ~= "sicken" and apostate.getAffProb("asthma") < 0.33 then
    cAt("2", "sicken", "asthma is at %d%% (wants 33)", "asthma")
  else
    cHas("2", "sicken", "slickness", c1)
  end

  -- Anorexia only after slickness (no point blocking eating if they can still apply)
  -- Also allow when c1=sicken since sicken delivers slickness this round
  if (apostate.hasAff("slickness") or c1 == "sicken") and not apostate.hasAff("anorexia") and c1 ~= "anorexia" then
    return "anorexia"
  end
  if whyLive() and c1 ~= "anorexia" and not apostate.hasAff("anorexia") then
    cAt("2", "anorexia", "slickness is not up (%d%%) and curse 1 is not sicken", "slickness")
  else
    cHas("2", "anorexia", "anorexia", c1)
  end

  -- Weariness (truelock piece)
  if not apostate.hasAff("weariness") and c1 ~= "weariness" then return "weariness" end
  cHas("2", "weariness", "weariness", c1)

  -- 3. Class lock affliction
  if getLockingAffliction then
    local lockAffName = getLockingAffliction("name")
    local lockAffCurse = toEvileyeCurse(getLockingAffliction())
    if lockAffName and not apostate.hasAff(lockAffName) and c1 ~= lockAffCurse then
      return lockAffCurse
    end
    cLock("2", lockAffName, lockAffCurse, c1)
  end

  -- 4. Voyria fallback
  if c1 ~= "plague" then return "plague" end
  cSkip("2", "plague", "it is curse 1")
  return "paralysis"
end

--------------------------------------------------------------------------------
-- GROUP MODE CURSE SELECTION
-- Pure lock pieces, no hinder (clumsiness/weariness), no probability gates.
-- Curse 1: impatience → asthma → manaleech → slickness(sicken) → anorexia → class lock → voyria
-- Curse 2: paralysis → fill missing lock pieces in same order
--------------------------------------------------------------------------------

function apostate.selectPrimaryCurseGroup()
  if not apostate.hasAff("impatience") then return "impatience" end
  cHas("1", "impatience", "impatience")
  if not apostate.hasAff("asthma") then return "asthma" end
  cHas("1", "asthma", "asthma")
  if not apostate.hasAff("manaleech") then return "manaleech" end
  cHas("1", "manaleech", "manaleech")
  if not apostate.hasAff("slickness") then return "sicken" end
  cHas("1", "sicken", "slickness")
  if not apostate.hasAff("anorexia") then return "anorexia" end
  cHas("1", "anorexia", "anorexia")

  -- Class lock affliction
  if getLockingAffliction then
    local lockAffName = getLockingAffliction("name")
    local lockAffCurse = toEvileyeCurse(getLockingAffliction())
    if lockAffName and not apostate.hasAff(lockAffName) then
      return lockAffCurse
    end
    cLock("1", lockAffName, lockAffCurse)
  end

  return "plague"
end

function apostate.selectSecondaryCurseGroup(c1)
  -- Anorexia + sicken pairing (same logic as lock mode)
  if c1 == "anorexia" then
    if apostate.getAffProb("slickness") < 1.0 or apostate.getAffProb("paralysis") < 1.0 then
      return "sicken"
    end
    cSkip("2", "sicken", "no pairing with anorexia: slickness and paralysis are both certain")
  end

  -- 1. Paralysis: always first
  if not apostate.hasAff("paralysis") and c1 ~= "paralysis" then
    return "paralysis"
  end
  cHas("2", "paralysis", "paralysis", c1)

  -- 2. Fill missing lock pieces (skipping c1)
  if not apostate.hasAff("impatience") and c1 ~= "impatience" then return "impatience" end
  cHas("2", "impatience", "impatience", c1)
  if not apostate.hasAff("asthma") and c1 ~= "asthma" then return "asthma" end
  cHas("2", "asthma", "asthma", c1)
  if not apostate.hasAff("manaleech") and c1 ~= "manaleech" then return "manaleech" end
  cHas("2", "manaleech", "manaleech", c1)
  if not apostate.hasAff("slickness") and c1 ~= "sicken" then return "sicken" end
  cHas("2", "sicken", "slickness", c1)
  if not apostate.hasAff("anorexia") and c1 ~= "anorexia" then return "anorexia" end
  cHas("2", "anorexia", "anorexia", c1)

  -- Class lock affliction
  if getLockingAffliction then
    local lockAffName = getLockingAffliction("name")
    local lockAffCurse = toEvileyeCurse(getLockingAffliction())
    if lockAffName and not apostate.hasAff(lockAffName) and c1 ~= lockAffCurse then
      return lockAffCurse
    end
    cLock("2", lockAffName, lockAffCurse, c1)
  end

  if c1 ~= "plague" then return "plague" end
  cSkip("2", "plague", "it is curse 1")
  return "paralysis"
end

--------------------------------------------------------------------------------
-- MENTAL MODE CURSE SELECTION
-- Flood goldenseal+lobelia with mental affs. Once impatience + 2 other
-- mentals are stuck, transition to lock mode curse selectors for physical lock.
--
-- Curse 1: impatience → stupid → dizzy → vertigo → (lock selectors)
-- Curse 2: paralysis (blocks tree) → fill mental pieces → (lock selectors)
-- All delivery thresholds at 25% (deliver once, move on to flood cures).
-- Transition gate (mentalReady): impatience(100%) + 2 of {stupidity, dizziness, vertigo}(25%) → lock
--------------------------------------------------------------------------------

-- Count how many mental stack affs are stuck (excludes impatience -- that's the gate)
function apostate.mentalStackCount()
  local count = 0
  local mentals = {"stupidity", "dizziness", "vertigo"}
  for _, aff in ipairs(mentals) do
    if apostate.hasAff(aff) then count = count + 1 end
  end
  return count
end

-- Check if mental mode should transition to lock curse selectors
-- Requires impatience CONFIRMED (every branch holds it) + 2 of {stupidity, dizziness, vertigo} at 25%+
-- Confirmed is isAffCertainV3 (007), not a probability >= 1.0: the cache sums the branches, and a
-- renormalised split can leave a certain impatience a few ulps under 1, which held us in mental
-- mode.
function apostate.mentalReady()
  if not (isAffCertainV3 and isAffCertainV3("impatience")) then return false end
  return apostate.mentalStackCount() >= 2
end

function apostate.selectPrimaryCurseMental()
  -- If mental stack is ready, transition to lock selectors
  if apostate.mentalReady() then
    return apostate.selectPrimaryCurse()
  end

  -- Mental stack priority: impatience → stupid → dizzy → vertigo
  -- All at 25% delivery threshold — deliver each once then move on.
  -- The 100% impatience gate is in mentalReady() (transition to lock), not here.
  if apostate.getAffProb("impatience") < 0.25 then return "impatience" end
  cAt("1", "impatience", "delivered: impatience at %d%% (the flood sends each mental once, at 25)", "impatience")
  if apostate.getAffProb("stupidity") < 0.25 then return "stupid" end
  cAt("1", "stupid", "delivered: stupidity at %d%%", "stupidity")
  if apostate.getAffProb("dizziness") < 0.25 then return "dizzy" end
  cAt("1", "dizzy", "delivered: dizziness at %d%%", "dizziness")
  if apostate.getAffProb("vertigo") < 0.25 then return "vertigo" end
  cAt("1", "vertigo", "delivered: vertigo at %d%%", "vertigo")

  -- All mentals stuck but transition not met — fill with lock
  return apostate.selectPrimaryCurse()
end

function apostate.selectSecondaryCurseMental(c1)
  -- If mental stack is ready, transition to lock selectors
  if apostate.mentalReady() then
    return apostate.selectSecondaryCurse(c1)
  end

  -- Always paralysis (blocks tree, which would randomly cure a mental)
  if not apostate.hasAff("paralysis") and c1 ~= "paralysis" then
    return "paralysis"
  end
  cHas("2", "paralysis", "paralysis", c1)

  -- Paralysis stuck — fill missing mental pieces (skipping c1)
  -- All at 25% delivery threshold (same as primary -- flood cures, don't loop)
  if apostate.getAffProb("impatience") < 0.25 and c1 ~= "impatience" then return "impatience" end
  if c1 == "impatience" then cSkip("2", "impatience", "it is curse 1") else
    cAt("2", "impatience", "delivered: impatience at %d%%", "impatience") end
  if apostate.getAffProb("stupidity") < 0.25 and c1 ~= "stupid" then return "stupid" end
  if c1 == "stupid" then cSkip("2", "stupid", "it is curse 1") else
    cAt("2", "stupid", "delivered: stupidity at %d%%", "stupidity") end
  if apostate.getAffProb("dizziness") < 0.25 and c1 ~= "dizzy" then return "dizzy" end
  if c1 == "dizzy" then cSkip("2", "dizzy", "it is curse 1") else
    cAt("2", "dizzy", "delivered: dizziness at %d%%", "dizziness") end
  if apostate.getAffProb("vertigo") < 0.25 and c1 ~= "vertigo" then return "vertigo" end
  if c1 == "vertigo" then cSkip("2", "vertigo", "it is curse 1") else
    cAt("2", "vertigo", "delivered: vertigo at %d%%", "vertigo") end

  -- All mentals stuck — fill with lock secondary
  return apostate.selectSecondaryCurse(c1)
end

-- Main curse selection. Returns table of 2 curse names for DEADEYES.
-- Routes to lock, group, or mental mode based on apostate.state.mode.
function apostate.selectCurses()
  local locks = apostate.getLocks()
  local mode = apostate.state.mode

  -- Secondary selector for the current mode
  local secondaryFn = apostate.selectSecondaryCurse
  if mode == "group" then secondaryFn = apostate.selectSecondaryCurseGroup
  elseif mode == "mental" then secondaryFn = apostate.selectSecondaryCurseMental end

  -- Curseward: must breach first (all modes)
  if apostate.hasAff("curseward") then
    noteRoute("curseward", locks)
    return {"breach", secondaryFn("breach")}
  end

  -- Truelock completion: push class-specific lock affliction (all modes)
  if locks.truelock >= 0.7 then
    if getLockingAffliction then
      local lockAffName = getLockingAffliction("name")
      local lockAffCurse = toEvileyeCurse(getLockingAffliction())
      if lockAffName and not apostate.hasAff(lockAffName) then
        noteRoute("classlock", locks, lockAffName)
        return {lockAffCurse, secondaryFn(lockAffCurse)}
      end
    end
  end

  -- Group mode: pure lock pieces, no hinder
  if mode == "group" then
    noteRoute("group", locks)
    local c1 = apostate.selectPrimaryCurseGroup()
    local c2 = apostate.selectSecondaryCurseGroup(c1)
    return {c1, c2}
  end

  -- Mental mode: stack goldenseal/lobelia affs then transition to lock
  if mode == "mental" then
    noteRoute("mental", locks)
    local c1 = apostate.selectPrimaryCurseMental()
    local c2 = apostate.selectSecondaryCurseMental(c1)
    return {c1, c2}
  end

  -- Lock mode (default): truelock chain with hinder setup
  noteRoute("lock", locks)
  local c1 = apostate.selectPrimaryCurse()
  local c2 = apostate.selectSecondaryCurse(c1)
  return {c1, c2}
end

-- Convenience accessors
function apostate.getCurse1()
  return apostate.curses[1] or "clumsy"
end

function apostate.getCurse2()
  return apostate.curses[2] or "paralysis"
end

--------------------------------------------------------------------------------
-- KILL CONDITION CHECKERS
--------------------------------------------------------------------------------

function apostate.needVivisect()
  return apostate.hasAff("brokenrightarm") and apostate.hasAff("brokenleftarm")
     and apostate.hasAff("brokenrightleg") and apostate.hasAff("brokenleftleg")
end

function apostate.needCatharsis()
  return pm and pm < apostate.config.catharsisThreshold
end

function apostate.needCorrupt()
  -- Health-based kill: corrupt damage >= assessed health
  if ataxiaTemp and ataxiaTemp.lastAssess and ataxiaTemp.lastAssess <= apostate.corruptDmg() then
    return true
  end
  -- Mana-based setup: corrupt will push mana into catharsis range
  if pm and (pm - apostate.corruptDmg() <= 15) and
     not apostate.hasAff("anorexia") and not apostate.hasAff("slickness") then
    return true
  end
  return false
end

function apostate.needShieldStrip()
  return (apostate.needCatharsis() or apostate.state.corrupted) and apostate.hasAff("shield")
end

function apostate.needTrample()
  local locks = apostate.getLocks()
  return locks.truelock >= 0.7 and apostate.hasAff("prone")
end

function apostate.needShrivel()
  if apostate.state.mode ~= "vivisect" then return false end
  local locks = apostate.getLocks()
  return locks.truelock >= 0.7 and apostate.hasAff("prone") and not apostate.needVivisect()
end

function apostate.nextShrivelLimb()
  if not apostate.hasAff("brokenrightarm") then return "right arm" end
  if not apostate.hasAff("brokenleftarm") then return "left arm" end
  if not apostate.hasAff("brokenrightleg") then return "right leg" end
  return "left leg"
end

function apostate.needSap()
  return pm and pm <= apostate.config.sapThreshold and pm > apostate.config.catharsisThreshold
end

--------------------------------------------------------------------------------
-- PRE/POST ATTACK BUILDERS
-- Pre: bloodpact setup, daegger summon for catharsis/prone
-- Post: bloodworm summon, daemon resummon, disfigure for disloyalty
--------------------------------------------------------------------------------

function apostate.buildPreAttack()
  local state = apostate.state

  -- Bloodpact if fresh blood and no pentagram
  if state.freshblood and apopentagram and not apopentagram() then
    return "summon daegger;wield daegger shield;demon bloodpact " .. target ..
           " for " .. state.fiendthing .. ";order " .. state.fiendthing .. " kill " .. target .. ";"
  end

  -- Summon daegger if needed for catharsis or prone situations
  if (apostate.needCatharsis() or apostate.hasAff("prone")) and not state.daeggerhere then
    return "summon daegger;wield daegger shield;"
  end

  return nil
end

function apostate.buildPostAttack()
  local state = apostate.state
  local c1 = apostate.getCurse1()
  local c2 = apostate.getCurse2()

  -- Summon bloodworms if fresh blood available
  if bloodworm and not bloodworm() and state.freshblood then
    return ";summon bloodworms"
  end

  -- Dispel wrong daemon and resummon correct one
  -- "" is no daemon in sight: another player's pentagram, or ours between two summons.
  local here = demon and demon() or ""
  if here ~= "" and here ~= state.fiendthing and apopentagram and apopentagram() then
    return ";summon daegger;wield daegger shield;dispel pentagram;summon " .. state.fiendthing
  end

  -- Disfigure for disloyalty
  if state.wantDisloyalty and apostate.hasAff("asthma") and not apostate.hasAff("disloyalty") then
    return ";disfigure " .. target
  end

  return nil
end

--------------------------------------------------------------------------------
-- UNIFIED ATTACK BUILDER
-- Priority: vivisect > shield strip > trample > catharsis > corrupt
--   > corrupt followup > shrivel > DEADEYES (default curse delivery)
--------------------------------------------------------------------------------

function apostate.buildAttack()
  local atk = combatQueue()
  local c1 = apostate.getCurse1()
  local c2 = apostate.getCurse2()

  -- Pre/post attack commands
  local preCmd = apostate.buildPreAttack()
  local postCmd = apostate.buildPostAttack()

  -- Kill condition checks (priority order)
  if apostate.needVivisect() then
    why.act = "vivisect"
    atk = atk .. "wield shield;dismount;vivisect " .. target .. ";assess " .. target

  elseif apostate.needShieldStrip() then
    why.act = "demon strip"
    atk = atk .. "wield shield;demon strip " .. target .. ";assess " .. target

  elseif apostate.needTrample() then
    why.act = "trample"
    atk = atk .. "wield shield;trample;assess " .. target

  elseif apostate.needCatharsis() and not apostate.needShieldStrip() then
    why.act = "catharsis"
    atk = atk .. "wield shield;demon catharsis " .. target .. ";assess " .. target

  elseif apostate.needCorrupt() then
    why.act = "corrupt"
    atk = atk .. "wield shield;demon corrupt " .. target .. " paralysis;assess " .. target

  elseif apostate.state.corrupted and not apostate.hasAff("shield") then
    -- Corrupt already fired, follow up with catharsis
    why.act = "catharsis after corrupt"
    atk = atk .. "wield shield;demon catharsis " .. target .. ";assess " .. target

  elseif apostate.needShrivel() then
    local limb = apostate.nextShrivelLimb()
    why.act = "shrivel"
    atk = atk .. "wield shield;dismount;shrivel " .. limb .. " " .. target .. ";assess " .. target

  else
    -- Default: DEADEYES curse delivery
    why.act = "deadeyes"
    atk = atk .. "wield shield;deadeyes " .. target .. " " .. c1 .. " " .. c2

    -- Disfigure on EQ when cursing asthma (lock mode only, once per asthma round)
    -- Fires with the asthma deadeyes so we can observe if target smokes before
    -- committing to manaleech next round (avoids wasting manaleech without asthma)
    -- Sent as separate queue entry in dispatch() so it doesn't fire immediately
    -- (server-side ; splits commands — disfigure would consume EQ before deadeyes fires)
    if (apostate.state.mode == "lock" or apostate.state.mode == "mental")
       and (c1 == "asthma" or c2 == "asthma")
       and not apostate.state.disfigureSent then
      apostate.state.pendingDisfigure = true
      apostate.state.disfigureSent = true
    end

    atk = atk .. ";assess " .. target

    -- Add contemplate if no post-attack actions pending
    if not postCmd then
      atk = atk .. ";contemplate " .. target
    end
  end

  return preCmd, atk, postCmd
end

--------------------------------------------------------------------------------
-- MAIN DISPATCH
-- Entry point called by all backward-compat wrappers and aliases.
-- Validates target, selects curses, builds attack, ensures baalzadeen, sends.
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- THE DECISION LOG: the round's record (see the block after `apostate.curses`).
-- The finishers in buildAttack's order; `killWhy` reads each one's condition the way its
-- need* check does, so the same text is a skip (not due) or the pick's reason (due).
--------------------------------------------------------------------------------
local KILL_LADDER = { "vivisect", "demon strip", "trample", "catharsis", "corrupt",
  "catharsis after corrupt", "shrivel", "deadeyes" }
local LIMBS = { "brokenrightarm", "brokenleftarm", "brokenrightleg", "brokenleftleg" }
local CURSE_AFF = { clumsy = "clumsiness", plague = "voyria", stupid = "stupidity", dizzy = "dizziness",
  vomiting = "nausea", reckless = "recklessness", breach = "curseward" }

local function brokenLimbs()
  local n = 0
  for _, l in ipairs(LIMBS) do if apostate.hasAff(l) then n = n + 1 end end
  return n
end

local function killWhy(stage)
  local st, cfg = apostate.state, apostate.config
  local tl = math.floor((apostate.getLocks().truelock or 0) * 100 + 0.5)
  local prone = apostate.hasAff("prone") and "prone" or "not prone"
  if stage == "vivisect" then
    return string.format("%d of 4 limbs broken", brokenLimbs())
  elseif stage == "demon strip" then
    return string.format("shield %s, mana %s%% (catharsis below %d), corrupt fired: %s",
      apostate.hasAff("shield") and "up" or "down", tostring(pm), cfg.catharsisThreshold, tostring(st.corrupted))
  elseif stage == "trample" then
    return string.format("truelock %d%% (wants 70), %s", tl, prone)
  elseif stage == "catharsis" then
    return string.format("target mana %s%% (catharsis below %d)", tostring(pm), cfg.catharsisThreshold)
  elseif stage == "corrupt" then
    local dmg = apostate.corruptDmg()
    return string.format("corrupt damage %.0f vs assessed health %s; mana after it %.0f%% (wants 15 or less, with no anorexia or slickness)",
      dmg, tostring(ataxiaTemp and ataxiaTemp.lastAssess or "none"), (tonumber(pm) or 0) - dmg)
  elseif stage == "catharsis after corrupt" then
    return string.format("corrupt fired: %s, shield %s", tostring(st.corrupted),
      apostate.hasAff("shield") and "up" or "down")
  elseif stage == "shrivel" then
    if st.mode ~= "vivisect" then return "mode " .. tostring(st.mode) .. ", not vivisect" end
    return string.format("truelock %d%% (wants 70), %s, %d of 4 limbs broken", tl, prone, brokenLimbs())
  end
  return ""
end

local function curseWhy(c)
  if c == "sicken" then
    return string.format("sicken (manaleech %d%%, slickness %d%%)", whyPct("manaleech"), whyPct("slickness"))
  end
  local aff = CURSE_AFF[c] or c
  return string.format("%s (%s %d%%)", tostring(c), tostring(aff), whyPct(aff))
end

-- The finishers above the pick, the riders (`+name`: they ride), then the buffered curse
-- refusals (a curse that one slot chose is left out).
local function writeSkips(act, preCmd, postCmd, summoned, armed)
  local W = ataxiaWhy
  for _, stage in ipairs(KILL_LADDER) do
    if stage == act then break end
    W.skip(stage, "%s", killWhy(stage))
  end
  if preCmd then
    if preCmd:find("bloodpact", 1, true) then
      W.skip("+bloodpact", "fresh blood and no pentagram: pact for %s", tostring(apostate.state.fiendthing))
    else
      W.skip("+daegger", "catharsis due or the target prone, and no daegger here")
    end
  end
  if postCmd then
    if postCmd:find("bloodworms", 1, true) then W.skip("+bloodworms", "fresh blood")
    elseif postCmd:find("dispel pentagram", 1, true) then
      W.skip("+resummon", "the pentagram holds another daemon: %s wanted", tostring(apostate.state.fiendthing))
    elseif postCmd:find("disfigure", 1, true) then W.skip("+disfigure", "disloyalty wanted and asthma up") end
  end
  if summoned then W.skip("+baalzadeen", "no Baalzadeen: summon sent (once, until GMCP shows it)") end
  if armed then W.skip("+disfigure probe", "asthma round: DISFIGURE fires on the curse of asthma line") end
  if act ~= "deadeyes" then return end
  -- A curse both slots refused is one skip: "1: ..., 2: ..." (the frame keeps one reason per name).
  local c1, c2 = apostate.curses[1], apostate.curses[2]
  local order, text = {}, {}
  for i = 1, why.n do
    local name = why.buf[2 * i - 1]
    if name ~= c1 and name ~= c2 then
      if text[name] then text[name] = text[name] .. ", " .. why.buf[2 * i]
      else order[#order + 1] = name; text[name] = why.buf[2 * i] end
    end
  end
  for _, name in ipairs(order) do W.skip(name, "%s", text[name]) end
end

local function pickBody(preCmd, postCmd, summoned, armed)
  local W = ataxiaWhy
  local act = why.act or "?"
  writeSkips(act, preCmd, postCmd, summoned, armed)
  if act == "deadeyes" then
    local c1, c2 = apostate.curses[1], apostate.curses[2]
    W.pick("deadeyes " .. tostring(c1) .. " " .. tostring(c2), "%s: %s; curse 1 %s, curse 2 %s", whyHead(),
      tostring(why.route), curseWhy(c1), curseWhy(c2))
  else
    W.pick(act, "%s: %s", whyHead(), killWhy(act))
  end
end

-- The rebound hold: our rebounding is down and returns soon; against a physical class the
-- round waits for it (reboundHold.fire replays this dispatcher, which opens its own frame).
local function reboundWhy()
  local rh = reboundHold
  local lost = rh and rh.state and rh.state.reboundLostAt
  local rec = rh and rh.config and rh.config.REBOUND_RECOVERY
  if lost and rec and getEpoch then
    return string.format("rebound hold: our rebounding returns in about %.1f s, the round replays then",
      rec - (getEpoch() - lost))
  end
  return "rebound hold: the round waits for our rebounding and replays then"
end
local function reboundBody() holdBody("%s", reboundWhy()) end

function apostate.dispatch()
  -- The decision log: a `pvp` frame for a round no key opened; this round's notes start empty.
  whyOpen()
  if whyLive() then why.n, why.route, why.act = 0, nil, nil end

  -- Ensure target exists and is in room
  if not target then aHold("no target set") return end
  if ataxia and ataxia.playersHere and not table.contains(ataxia.playersHere, target) then
    aHold("the target %s is not in the room", tostring(target))
    return
  end

  -- Don't act under aeon
  if ataxia and ataxia.afflictions and ataxia.afflictions.aeon then aHold("we have aeon: no attack") return end

  -- Rebound hold gate
  if reboundHold and reboundHold.gate(apostate.dispatch) then
    if whyLive() then pcall(reboundBody) end
    return
  end

  -- Initialize pm if not set
  if not pm then pm = 100 end

  -- Select curses based on current mode and target state
  apostate.curses = apostate.selectCurses()

  -- Reset disfigure flag when asthma is no longer a curse (ready for next asthma round)
  if apostate.curses[1] ~= "asthma" and apostate.curses[2] ~= "asthma" then
    apostate.state.disfigureSent = false
    -- Kill stale disfigure trigger from a previous asthma round
    if apostate.state.disfigureTrigger then
      killTrigger(apostate.state.disfigureTrigger)
      apostate.state.disfigureTrigger = nil
    end
  end

  -- Debug echo: curses being sent + stuck afflictions
  apostate.debugEcho()

  -- Build the attack
  local preCmd, atkCmd, postCmd = apostate.buildAttack()

  -- Ensure Baalzadeen is present (only summon once, wait for confirmation)
  local whySummoned = false
  if baalzadeen and not baalzadeen() and not apostate.state.baalzadeenSummoned then
    send("queue prepend free summon baalzadeen")
    apostate.state.baalzadeenSummoned = true
    whySummoned = true
  end

  -- Don't send if paralysed
  if ataxia and ataxia.afflictions and ataxia.afflictions.paralysis then
    aHold("we are paralysed: %s is built and not sent", tostring(why.act))
    return
  end

  -- Assemble and send
  local fullCmd = ""
  if preCmd and postCmd then
    fullCmd = preCmd .. atkCmd .. postCmd
  elseif postCmd then
    fullCmd = atkCmd .. postCmd
  elseif preCmd then
    fullCmd = preCmd .. atkCmd
  else
    fullCmd = atkCmd
  end

  send("queue addclearfull freestand " .. fullCmd)
  local whyArmed = apostate.state.pendingDisfigure

  -- Disfigure via one-shot trigger: fires when deadeyes curse text appears
  -- Can't use queue (auto-queue fires deadeyes first, consuming balance)
  if apostate.state.pendingDisfigure then
    -- Kill stale trigger from previous dispatch
    if apostate.state.disfigureTrigger then
      killTrigger(apostate.state.disfigureTrigger)
      apostate.state.disfigureTrigger = nil
    end
    local tgt = target  -- capture for closure
    apostate.state.disfigureTrigger = tempTrigger("curse of asthma", function()
      send("disfigure " .. tgt)
      killTrigger(apostate.state.disfigureTrigger)
      apostate.state.disfigureTrigger = nil
    end)
    apostate.state.pendingDisfigure = false
  end

  -- Asthma confirmation: if we delivered smoke-curable curses and target doesn't smoke,
  -- asthma is confirmed present (blocking their smoke cures)
  if apostate.curses[1] == "manaleech" or apostate.curses[2] == "manaleech" then
    if apostate.state.asthmaConfirmTimer then
      killTimer(apostate.state.asthmaConfirmTimer)
    end
    local asthmaProb = apostate.getAffProb("asthma")
    if asthmaProb > 0 and asthmaProb < 1.0 then
      apostate.state.asthmaConfirmTimer = tempTimer(2.5, function()
        apostate.state.asthmaConfirmTimer = nil
        if collapseAffPresentV3 then
          collapseAffPresentV3("asthma")
          apostate.debugEcho()
          cecho("\n<yellow>[APO]<reset> V3: Asthma confirmed (target didn't smoke)\n")
        end
      end)
    end
  end

  -- The decision log: the pick, with the finishers, riders and curses it looked at.
  if whyLive() then pcall(pickBody, preCmd, postCmd, whySummoned, whyArmed) end
end

--------------------------------------------------------------------------------
-- DEBUG / STATUS
--------------------------------------------------------------------------------

function apostate.debugEcho()
  local c1 = apostate.curses and apostate.curses[1] or "?"
  local c2 = apostate.curses and apostate.curses[2] or "?"

  -- Key lock afflictions to track
  local lockAffs = {"clumsiness", "asthma", "manaleech", "impatience", "slickness", "anorexia", "paralysis"}
  local stuck = {}
  for _, aff in ipairs(lockAffs) do
    if apostate.hasAff(aff) then
      stuck[#stuck + 1] = aff
    end
  end

  local stuckStr = #stuck > 0 and table.concat(stuck, ", ") or "none"
  local sys = apostate.getTrackingSystem()

  cecho("\n<yellow>[APO]<reset> Curses: <green>" .. c1 .. "<reset> + <green>" .. c2 ..
    "<reset> | Stuck(<cyan>" .. sys .. "<reset>): <red>" .. stuckStr .. "<reset>\n")
end

function apostate.status()
  local sys = apostate.getTrackingSystem()
  local locks = apostate.getLocks()
  local dmg = apostate.corruptDmg()
  echo("\n=== Apostate Offense Status ===\n")
  echo("  Mode: " .. apostate.state.mode .. "\n")
  echo("  Tracking: " .. sys .. "\n")
  echo("  Corrupt Dmg: " .. string.format("%.1f", dmg) .. "\n")
  echo("  Softlock: " .. string.format("%.0f%%", locks.softlock * 100) .. "\n")
  echo("  Hardlock: " .. string.format("%.0f%%", locks.hardlock * 100) .. "\n")
  echo("  Truelock: " .. string.format("%.0f%%", locks.truelock * 100) .. "\n")

  if apostate.curses and #apostate.curses >= 2 then
    echo("  Curses: " .. apostate.curses[1] .. " + " .. apostate.curses[2] .. "\n")
  end

  echo("  Daemon: " .. apostate.state.fiendthing .. "\n")
  echo("  Corrupted: " .. tostring(apostate.state.corrupted) .. "\n")

  if pm then
    echo("  Target Mana: " .. pm .. "%\n")
  end
  if ataxiaTemp and ataxiaTemp.lastAssess then
    echo("  Last Assess: " .. ataxiaTemp.lastAssess .. "\n")
  end
  echo("================================\n")
end

--------------------------------------------------------------------------------
-- MODE SETTERS (for aliases)
--------------------------------------------------------------------------------

function apostate.setMode(mode)
  apostate.state.mode = mode
  -- Kill stale disfigure trigger on mode change
  if apostate.state.disfigureTrigger then
    killTrigger(apostate.state.disfigureTrigger)
    apostate.state.disfigureTrigger = nil
  end
  if ataxiaEcho then
    ataxiaEcho("[Apostate] Mode set to: " .. mode)
  end
end

--------------------------------------------------------------------------------
-- BACKWARD COMPATIBILITY WRAPPERS
-- Old function names route to the apostate namespace system above.
--------------------------------------------------------------------------------

function leviclumsapo()
  apostate.state.mode = "lock"
  apostate.dispatch()
end

function leviweariapo()
  apostate.state.mode = "lock"
  apostate.dispatch()
end

function levisleepapo()
  apostate.state.mode = "sleep"
  apostate.dispatch()
end

function apostate_lock()
  apostate.state.mode = "lock"
  apostate.dispatch()
end

function apostate_lockattack()
  apostate.dispatch()
end

function apostate_lockImpale()
  apostate.state.mode = "lock"
  apostate.dispatch()
end

function apostate_sleepattack()
  apostate.state.mode = "sleep"
  apostate.dispatch()
end

function apostate_clumsy()
  apostate.state.mode = "lock"
  apostate.dispatch()
end

function apostate_vivisect()
  apostate.state.mode = "vivisect"
  apostate.dispatch()
end

function apostate_weari()
  apostate.state.mode = "lock"
  apostate.dispatch()
end

function apostate_mental()
  apostate.setMode("mental")
  apostate.dispatch()
end

function apostate_kelp()
  apostate.state.mode = "lock"
  apostate.dispatch()
end

function apostate_group()
  apostate.state.mode = "group"
  apostate.dispatch()
end

function apostate_clumsyillusion()
  apostate.state.mode = "lock"
  apostate.dispatch()
end

-- Legacy corruptDmg wrapper
function corruptDmg()
  return apostate.corruptDmg()
end

function corruptKill()
  if ataxiaTemp and ataxiaTemp.lastAssess and ataxiaTemp.lastAssess <= apostate.corruptDmg() then
    apostate.state.mode = "corrupt"
    apostate.dispatch()
  end
end

function cathCorrupt()
  if pm and pm - apostate.corruptDmg() <= 20 then
    apostate.state.mode = "corrupt"
    apostate.dispatch()
  end
end

--------------------------------------------------------------------------------
-- DAEMON UTILITY FUNCTIONS (used by CC_Apostate and triggers)
--------------------------------------------------------------------------------

function bloodPact()
  -- apo and addToCommand came from a package this repo never shipped: no revision defines either.
  -- Nothing calls bloodPact today. If something does, it stops here instead of throwing.
  if not (apo and addToCommand) then return end
  local add = addToCommand
  if not apo.pentagram() then
    if bloodTimer then
      if not dsum then
        add("summon daegger")
      end
      add(
        "wield daegger shield;demon bloodpact &tar for " ..
        pentagramEnt ..
        "/order loyals kill &tar"
      )
    end
  elseif apo.demon() ~= pentagramEnt then
    if not dsum then
      add("summon daegger")
    end
    add("wield daegger shield;dispel pentagram;summon " .. pentagramEnt)
  end
end

function bloodworm()
  if not ataxia or not ataxia.denizensHere then return false end
  for _, name in pairs(ataxia.denizensHere) do
    if name:lower():find("bloodworm") then return true end
  end
  return false
end

function baalzadeen()
  if ataxia and ataxia.denizensHere then
    for _, name in pairs(ataxia.denizensHere) do
      if name:lower():find("baalzadeen") then
        return true
      end
    end
  end
  return false
end

function apopentagram()
  if not zgui.roomItemList then
    return false
  end
  if table.contains(zgui.roomItemList, "a floating silver pentagram") then
    return true
  else
    return false
  end
end

function demon()
  if not ataxia or not ataxia.denizensHere then return false end
  for _, name in pairs(ataxia.denizensHere) do
    local ln = name:lower()
    if ln:find("daemonite") then return "daemonite"
    elseif ln:find("nightmare") then return "nightmare"
    elseif ln:find("razor fiend") then return "fiend"
    end
  end
  return ""
end

function daemonite()
  if not ataxia or not ataxia.denizensHere then return false end
  for _, name in pairs(ataxia.denizensHere) do
    if name:lower():find("daemonite") then return true end
  end
  return false
end

function fiend()
  if not ataxia or not ataxia.denizensHere then return false end
  for _, name in pairs(ataxia.denizensHere) do
    if name:lower():find("razor fiend") then return true end
  end
  return false
end

--------------------------------------------------------------------------------
-- NIGHTMARE TRACKING (timer-based affliction prediction)
--------------------------------------------------------------------------------

function nightmare()
  if gmcp.Char.Status.class == "Apostate" and demon() == "nightmare" then
    maretick = tempTimer(6.5, [[maretick = false; maretick = true]])
    nightmareaff = tempTimer(8.5, [[nightmareaff = false; nightmareaff = true]])

    if nightmareaff and haveAff("dementia") and haveAff("hypersomnia") then
      tarAffed("hellsight")
    elseif nightmareaff and haveAff("hypersomnia") and not haveAff("dementia") then
      tarAffed("dementia")
    end
  end
end
