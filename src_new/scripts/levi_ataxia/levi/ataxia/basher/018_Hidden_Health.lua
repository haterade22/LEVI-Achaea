--[[mudlet
type: script
name: Hidden Health
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Basher
- Bashing
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- HIDDEN HEALTH (2026-12-04, the maintainer after two deaths in ripple 45: "We are dying here because
-- the wade ongoing effect gives reckless and we need to be more conservative because we cannot see
-- our health.")
--
-- THE FACT (kb/afflictions/README.md, "Recklessness hides our health", OURS, CONFIRMED): while we
-- are reckless the prompt AND GMCP Char.Vitals read full health and mana, and the game prints no
-- "Health lost:" line. The Mnemosyne affix Bravado makes it last the whole ripple: "You are
-- perpetually reckless and unable to benefit from shields, prismatic barriers, or blood barriers."
-- (kb/raw/live/2026-11-23_mnemosyne-affix-library.txt:10). In ripple 45 of 2026-12-04 every decision
-- row read hp=100 for 307 s, the Hot Springs heal waited for "100% is above 75%", and we died twice
-- (kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt).
--
-- So while health is hidden the safeties read an ESTIMATE, kept here:
--   start  the last trusted reading when it is at most TRUST_AGE s old; else, under Bravado, our
--          maximum (the brief of 2026-12-04: "the max at the ripple start"; a rebirth in the tower is
--          also a start); else the last trusted reading of any age, or UNKNOWN_PCT of the maximum.
--   minus  a "Health lost: N" line (the game's number, exact);
--          an inferno tick (mnemosyne/049, "The roaring inferno engulfs you ..."): the largest inferno
--          hit we measured this session, else INFERNO_PCT of the maximum (OURS);
--          every second of combat (we dealt damage in the last COMBAT_GAP s): the denizen damage per
--          combat second we measured while our health was visible, else DEN_RATE_PCT (OURS). The
--          game prints nothing for a denizen's hit while we are reckless, so this is the only way
--          the estimate can fall in a fight.
--   plus   only a heal the game states or our logs measured, never more:
--          a health sip ("The elixir heals and soothes you."): SIP_PCT (OURS, INFERRED, the low end);
--          potash ("You feel your health and mana replenished."): POTASH_PCT (OURS);
--          the Hot Springs heal ("Warmth floods your veins ..."): 25% (BASE, the boon's text).
--   floor  sip balance up SIP_IDLE s and no sip: the server saw health at or above its sip line
--          (sipFloor below, INFERRED), so the estimate is at least that line.
-- Never above the maximum, never below 1 (0 keeps its meaning, "unknown", for every reader).
--
-- One reader for the safeties: ataxia_effHp / ataxia_effHpp (basher/016) start from the estimate
-- while health is hidden, so the basher (ataxiaBasher_safeHp/safeHpp) and the swarm (its hpp())
-- read it with no change of their own. State is on ataxiaTemp: a session belief, never saved.

local INFERNO_PCT = 6.5   -- OURS: 1351 and 1360 at about 21,000 max (2026-12-03); 987 at 15,159 (the
                          -- maintainer's paste of 2026-12-04); ripple 44 of 2026-12-04 averaged 1004 at
                          -- 15,195 (72 hits, wade log). The largest seen is 1426 (9.4%): a measured
                          -- reading replaces this default.
local POTASH_PCT = 7.9    -- OURS: 997 at 12,561 max and 1212/1213 at 15,159 (prompt differences with no
                          -- other line between, 2026-12-03 death logs). The smallest ratio.
local SIP_PCT = 12        -- OURS, INFERRED: sips of 1,600-3,700 at about 13,150 max (kb/mechanics/
                          -- mnemosyne-affixes.md, the tash'la pair). The low end. The user gags them.
local HOTSPRINGS_PCT = 25 -- BASE: "Casting bloodboil heals you for 25% of your maximum health"
local DEN_RATE_PCT = 4.5  -- OURS, per combat second: ripple 44 of 2026-12-04, (169,944 in - 72,305
                          -- inferno) / 142.03 s of combat = 687/s at 15,195 max (wade log, "rip" row).
local UNKNOWN_PCT = 50    -- no reading at all, not Bravado: the worst reasonable start
local TRUST_AGE = 60      -- s a trusted reading stays a start
local COMBAT_GAP = 10     -- s: bashStats' own gap that ends a fight (basher/003)
local STEP_MAX = 5        -- s of combat one step may add (a missed prompt must not jump the estimate)
local RATE_MIN_SEC = 20   -- s of measured combat before the measured rate replaces the default
local RATE_KEEP = 180     -- s of combat the measured rate remembers
local INFERNO_LINK = 0.5  -- s between the inferno line and its "Health lost: N (fire)." line
local INFERNO_KEEP = 5    -- measured inferno hits kept; the largest is used
local SIP_IDLE = 3        -- s our sip balance has been up with no sip: the server saw health at or
                          -- above its CURING SIPHEALTH (see sipFloor)

local function now() return (getEpoch and getEpoch()) or os.time() end

local function temp()
  ataxiaTemp = ataxiaTemp or {}
  return ataxiaTemp
end

local function gv()
  return (gmcp and gmcp.Char and gmcp.Char.Vitals) or {}
end

local function maxHp()
  local m = tonumber(gv().maxhp) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.maxhp)
  if m and m > 0 then return m end
  return nil
end

local function rawHp()
  local h = tonumber(gv().hp)
  if h == nil then h = tonumber(ataxia and ataxia.vitals and ataxia.vitals.hp) end
  return h
end

local function inCombat(t)
  local last = tonumber(bashStats and bashStats.lastDamageAt)
  return last ~= nil and (t - last) >= 0 and (t - last) <= COMBAT_GAP
end

-- Why our health is hidden now, or nil. Bravado: the whole ripple (the affix flag, mnemosyne/004,
-- cleared at the ripple's end). Recklessness: only while the reading is at the maximum, because a
-- reckless prompt reads full; a reading below the maximum is real, and the affliction flag is stale.
function ataxia_healthHidden()
  if ataxiaBasher_bravado and ataxiaBasher_bravado() then return "Bravado" end
  local a = ataxia and ataxia.afflictions
  if a and a.recklessness then
    local hp, max = rawHp(), maxHp()
    if hp and max and hp > 0 and hp >= max then return "recklessness" end
  end
  return nil
end

-- The denizen damage per combat second, and its source.
function ataxia_hiddenHpRate(max)
  local r = temp().hiddenRate
  if r and (tonumber(r.sec) or 0) >= RATE_MIN_SEC and (tonumber(r.dmg) or 0) > 0 then
    return r.dmg / r.sec, "measured"
  end
  return (max or 0) * DEN_RATE_PCT / 100, "default " .. DEN_RATE_PCT .. "%/s"
end

-- The size of one inferno tick.
function ataxia_hiddenInfernoHit(max)
  local list = temp().infernoHits
  local best
  if type(list) == "table" then
    for _, v in ipairs(list) do if not best or v > best then best = v end end
  end
  if best then return best end
  return (max or 0) * INFERNO_PCT / 100
end

local function band(pct) return math.floor((pct - 1) / 25) end -- 100..76 -> 3, 75..51 -> 2, ...

local function say(msg)
  if ataxiaEcho then ataxiaEcho(msg) end
end

local function pctOf(st)
  if not st.max or st.max <= 0 then return nil end
  local p = math.floor(st.hp / st.max * 100)
  if p < 1 then p = 1 end
  if p > 100 then p = 100 end
  return p
end

local function clamp(st)
  if st.hp > st.max then st.hp = st.max end
  if st.hp < 1 then st.hp = 1 end
end

-- At most one echo per change: the start, each crossing of a 25% band, the end.
local function sayBand(st)
  local p = pctOf(st)
  if not p then return end
  local b = band(p)
  if st.band == nil then st.band = b; return end
  if b == st.band then return end
  local down = b < st.band
  st.band = b
  say("<orange_red>HEALTH HIDDEN<NavajoWhite> (" .. st.why .. "): estimate " .. (down and "down" or "up")
    .. " to " .. math.floor(st.hp) .. "/" .. math.floor(st.max) .. " (" .. p .. "%).")
end

local function startEpisode(why, t, max)
  local T = temp()
  local tr = T.hpTrusted
  local hp, src
  if tr and (t - tr.at) <= TRUST_AGE and tonumber(tr.hp) then
    hp, src = tr.hp, string.format("the last reading, %.0f s old", t - tr.at)
  elseif why == "Bravado" then
    hp, src = max, "Bravado: the maximum at its start"
  elseif tr and tonumber(tr.hp) then
    hp, src = tr.hp, string.format("the last reading, %.0f s old", t - tr.at)
  else
    hp, src = max * UNKNOWN_PCT / 100, "no reading: " .. UNKNOWN_PCT .. "% assumed"
  end
  local st = { why = why, since = t, at = t, hp = hp, max = max, src = src, room = nil }
  clamp(st)
  T.hiddenHp = st
  st.band = band(pctOf(st) or 100)
  say("<orange_red>HEALTH HIDDEN<NavajoWhite> (" .. why .. "): the prompt and GMCP read full. Using an estimate: "
    .. math.floor(st.hp) .. "/" .. math.floor(max) .. " (" .. (pctOf(st) or "?") .. "%; " .. src .. ").")
  return st
end

local function endEpisode(T, reading, max)
  local st = T.hiddenHp
  T.hiddenHp = nil
  if not st then return end
  local seen = reading and max and (" " .. math.floor(reading) .. "/" .. math.floor(max)) or ""
  say("<green>HEALTH VISIBLE<NavajoWhite> again:" .. seen .. " (the estimate was " .. math.floor(st.hp) .. ").")
end

-- Bring the estimate to now: combat seconds since the last step. nil when health is not hidden.
local function step(st, t)
  local dt = t - (st.at or t)
  st.at = t
  if dt <= 0 then return end
  if dt > STEP_MAX then dt = STEP_MAX end
  if inCombat(t) then
    local rate = ataxia_hiddenHpRate(st.max)
    st.hp = st.hp - rate * dt
    st.combat = (st.combat or 0) + dt
    clamp(st)
    sayBand(st)
  end
end

-- THE SIP FLOOR. The estimate only falls in a fight, and only the heals we see raise it, so with
-- real health high (SSC does not sip) it would sink to 1 and stay there: the replay of ripple 45
-- (test_hidden_health_2026_12_04.lua) crossed 50% 17 s after GO in a fight we lived through for five
-- minutes. But the server still sees our real health: server-side curing sips health the moment we
-- have sip balance and health is below CURING SIPHEALTH. So sip balance up for SIP_IDLE s with no
-- sip at all (a health or a mana sip both end it, balances/002) means real health was at or above
-- that line (INFERRED from how SSC works, not a measured heal). The line is what this system sends:
-- 80, or 45 while retarded (misc_scripts/004_Retardation_Management.lua, setNormalSip /
-- setRetardationSip). Anorexia stops every sip, so it proves nothing then.
local function floorLine(t)
  local v = ataxia and ataxia.vitals
  if not (v and v.sipbal == true) then return nil end
  local at = tonumber(temp().sipBalAt)
  if not at or (t - at) < SIP_IDLE then return nil end
  local a = ataxia.afflictions
  if a and a.anorexia then return nil end
  -- Curing off ("Curing disabled.", trigger 317): the server sips nothing, so an idle balance proves nothing.
  if ataxia.settings and ataxia.settings.paused then return nil end
  return (ataxia.retardation and 45) or 80
end

local function sipFloor(st, t)
  local line = floorLine(t)
  if not line then return end
  local p = pctOf(st)
  if p and p < line then
    st.hp = st.max * line / 100
    st.last = "sip floor"
    clamp(st)
    sayBand(st)
  end
end

-- The heartbeat: the vitals handler (update_stuff/004) calls it on every Char.Vitals, and every
-- reader calls it first. Keeps the trusted reading, opens and closes an episode, and adds the
-- measured combat seconds while health is visible.
function ataxia_hiddenHpTick()
  local T = temp()
  local t = now()
  local max = maxHp()
  local why = ataxia_healthHidden()
  if not why then
    local hp = rawHp()
    if T.hiddenHp then endEpisode(T, hp, max) end
    if hp and hp > 0 then T.hpTrusted = { at = t, hp = hp, max = max } end
    -- The measured denizen rate: combat seconds while our health is visible.
    local last = T.hiddenRateAt
    T.hiddenRateAt = t
    if last and inCombat(t) then
      local dt = t - last
      if dt > 0 then
        if dt > STEP_MAX then dt = STEP_MAX end
        local r = T.hiddenRate or { dmg = 0, sec = 0 }
        r.sec = r.sec + dt
        if r.sec > RATE_KEEP then
          r.dmg = r.dmg * RATE_KEEP / r.sec
          r.sec = RATE_KEEP
        end
        T.hiddenRate = r
      end
    end
    return nil
  end
  T.hiddenRateAt = nil
  if not max then return nil end
  local st = T.hiddenHp
  if not st or st.why ~= why then
    if st then endEpisode(T, nil, nil) end
    st = startEpisode(why, t, max)
  end
  st.max = max
  step(st, t)
  sipFloor(st, t)
  return st
end

-- The share of our health that the sip floor proves NOW (80, or 45 while retarded), or nil when our
-- health is not hidden or the floor does not hold. The tower's heal bars read it (mnemosyne/009,
-- healBar): no wait can prove more than this while no heal line comes.
function ataxia_hiddenHpProvenPct()
  if not ataxia_healthHidden() then return nil end
  return floorLine(now())
end

-- The estimate (health, percent), or nil when our health is not hidden.
function ataxia_hiddenHp()
  local st = ataxia_hiddenHpTick()
  if not st then return nil end
  return math.floor(st.hp), pctOf(st)
end

function ataxia_hiddenHpp()
  local _, p = ataxia_hiddenHp()
  return p
end

-- { hidden = "Bravado", hpEst = 41 } for the decision rows (misc_scripts/034), or nil.
function ataxia_hiddenHpFacts()
  local st = temp().hiddenHp
  if not st then return nil end
  return { hidden = st.why, hpEst = pctOf(st) }
end

local function lower(amount, what)
  local st = ataxia_hiddenHpTick()
  if not st then return nil end
  st.hp = st.hp - amount
  st.last = what
  clamp(st)
  sayBand(st)
  return st
end

local function raise(pct, what)
  local st = ataxia_hiddenHpTick()
  if not st then return nil end
  st.hp = st.hp + st.max * pct / 100
  st.last = what
  clamp(st)
  sayBand(st)
  return st
end

-- The inferno line (mnemosyne/049). Hidden: lower by one tick, and remember it, so that a
-- "Health lost: N (fire)." line right after it replaces the guess instead of adding to it.
function ataxia_hiddenHpInferno()
  local T = temp()
  local t = now()
  T.infernoLineAt = t
  local st = ataxia_hiddenHpTick()
  if not st then T.infernoGuess = nil; return end
  local hit = ataxia_hiddenInfernoHit(st.max)
  T.infernoGuess = { at = t, amount = hit }
  lower(hit, "inferno")
  -- The rate watchdog sees the tick too: the game prints no number for it now (basher/001).
  if ataxiaBasher_recordIncoming then ataxiaBasher_recordIncoming(hit) end
end

-- "Health lost: N (type)." (trigger 351). Visible: a reading for the inferno size or for the
-- denizen rate. Hidden: the game's number, taken off the estimate.
function ataxia_hiddenHpTyped(amount, dtype)
  amount = tonumber(amount) or 0
  if amount <= 0 then return end
  local T = temp()
  local t = now()
  local isInferno = dtype == "fire" and T.infernoLineAt and (t - T.infernoLineAt) >= 0
    and (t - T.infernoLineAt) <= INFERNO_LINK
  local st = ataxia_hiddenHpTick()
  if st then
    local g = T.infernoGuess
    if isInferno and g and (t - g.at) <= INFERNO_LINK then
      T.infernoGuess = nil
      st.hp = st.hp + g.amount -- the guess goes back; the game's number replaces it
    end
    lower(amount, dtype)
  end
  if isInferno then
    T.infernoHits = T.infernoHits or {}
    table.insert(T.infernoHits, amount)
    while #T.infernoHits > INFERNO_KEEP do table.remove(T.infernoHits, 1) end
    return
  end
  if not st and dtype ~= "raw" then
    local r = T.hiddenRate or { dmg = 0, sec = 0 }
    r.dmg = r.dmg + amount
    T.hiddenRate = r
  end
end

-- The heals (triggers balances/002, balances/004, magi_offense_tracking/033).
function ataxia_hiddenHpSip() return raise(SIP_PCT, "sip") end
function ataxia_hiddenHpPotash() return raise(POTASH_PCT, "potash") end
function ataxia_hiddenHpHotSprings() return raise(HOTSPRINGS_PCT, "hot springs") end

-- A death ends the episode: a rebirth in the tower starts a new one (genrunning/001 onDeath).
function ataxia_hiddenHpReset(why)
  local T = temp()
  T.hiddenHp, T.infernoGuess = nil, nil
  T.hpTrusted = nil -- the reading before the death is not our health after it
end

-- The one retreat exemption that hidden health gives (mnemosyne/009 S._spentExemption): once in an
-- episode, at critical estimated health. Spent by ataxia_hiddenHpSpendExemption.
function ataxia_hiddenHpExemptionReady()
  local st = ataxia_hiddenHpTick()
  if not st then return false, "health is not hidden" end
  if st.exemptUsed then return false, "the hidden-health retreat was already used in this episode" end
  return true, pctOf(st)
end

function ataxia_hiddenHpSpendExemption()
  local st = temp().hiddenHp
  if st then st.exemptUsed = true end
end
