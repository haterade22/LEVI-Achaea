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
--          both x FAMINE_HEAL while the Famine affix holds in the tower;
--          the Hot Springs heal ("Warmth floods your veins ..."): 25% (BASE, the boon's text).
--   floor  sip balance up SIP_IDLE s and no sip: the server saw health at or above its sip line
--          (sipFloor below, INFERRED), so the estimate is at least that line. The line is the game's
--          (CURING STATUS, or the last `curing siphealth N` sent); none known, no floor.
-- Hidden means: Bravado; or recklessness, confirmed or PREDICTED (gotUnknownAff, 004), at a full reading.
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
local PREDICT_KEEP = 10   -- s a PREDICTED recklessness (gotUnknownAff, 004) hides health at a full reading.
                          -- SSC cures it at its next herb or focus balance, and ataxia_prioRecklessness puts
                          -- it first: our herb balance came back about every 2 s in the nightmare death
                          -- (kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt: "You may eat another plant
                          -- or mineral." at 13:08:41.856 and 13:08:43.900; FITNESS cured it at 13:08:43.721).
                          -- Full 10 s later, the prediction was wrong (we are at full health) or the cure is
                          -- blocked; each new hidden affliction at full vitals stamps it again.
local HEAL_BAR_PROOF_MIN = 80 -- a sip line under this is too low to go back in on (ataxia_hiddenHealBar)
local FAMINE_HEAL = 0.8   -- BASE: Famine, "your healing received from elixirs, moss, and potash is reduced
                          -- by 20%" (kb/raw/live/2026-11-23_mnemosyne-affix-library.txt:20)
local ASK_GAG = 5         -- s after our own CURING STATUS in which its answer block is gagged
local GAG_LINES = 40      -- the block is 32 rows after its title (kb/raw/live/2026-12-04_curing-status.txt)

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

-- A PREDICTED RECKLESSNESS IS HIDDEN HEALTH TOO (2026-12-04 review). A hidden affliction at full
-- vitals makes gotUnknownAff (004) send `curing predict recklessness`, and SSC then knows it, but no
-- flag arrives: in the nightmare death the bracket showed no `rec` while the prompt read 15696/100
-- and real health was about 2743 (kb/raw/logs/2026-11-20_mnemosyne-nightmare-death.txt, rows 6 and 21;
-- row 65 is the cure, row 69 the real 2743). So gotUnknownAff stamps ataxiaTemp.recklessPredictedAt, and the stamp counts as
-- recklessness while the reading is full. It ends at the first reading below the maximum (the real
-- vitals are back), at a death (ataxia_hiddenHpReset) and PREDICT_KEEP s after the last stamp.
local function predictLive(T, t)
  local at = tonumber(T.recklessPredictedAt)
  if not at then return false end
  if (t - at) < 0 or (t - at) > PREDICT_KEEP then
    T.recklessPredictedAt = nil
    return false
  end
  return true
end

-- Why our health is hidden now, or nil. Bravado: the whole ripple (the affix flag, mnemosyne/004,
-- cleared at the ripple's end). Recklessness, confirmed or predicted: only while the reading is at the
-- maximum, because a reckless prompt reads full; a reading below the maximum is real, and the
-- affliction flag is stale. Both kinds say "recklessness", so an episode that a prediction started
-- goes on when the flag arrives.
function ataxia_healthHidden()
  if ataxiaBasher_bravado and ataxiaBasher_bravado() then return "Bravado" end
  local a = ataxia and ataxia.afflictions
  local T = temp()
  local predicted = predictLive(T, now())
  if (a and a.recklessness) or predicted then
    local hp, max = rawHp(), maxHp()
    if hp and max and hp > 0 then
      if hp >= max then return "recklessness" end
      T.recklessPredictedAt = nil -- a reading below the maximum is real: the prediction is over
    end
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

local function sipLineText(T)
  local s = T.sipLine
  if s then return "sip line " .. tostring(s.pct) .. "% (" .. tostring(s.src) .. ")" end
  return "sip line unknown"
end

local function startEpisode(why, t, max)
  local T = temp()
  local tr = T.hpTrusted
  -- A full reading just before a recklessness episode is the reckless prompt itself: the vitals
  -- handler stored it before the flag or the prediction came (the nightmare death: 15696 read, about
  -- 2743 real). The last reading below the maximum is then the start, when it is recent enough.
  if why == "recklessness" and tr and tonumber(tr.hp) and tonumber(tr.max) and tr.hp >= tr.max then
    local b = T.hpBelowMax
    if b and tonumber(b.hp) and (t - b.at) <= TRUST_AGE then tr = b end
  end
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
  -- The sip floor needs the sip line, and no value we assume is the player's (see floorLine). Not
  -- known this session: ask the game ONCE, here, and gag its answer (ataxia_curingStatusRow).
  local ask = ""
  if not T.sipLine and not T.curingStatusAskedAt and send then
    T.curingStatusAskedAt = t
    send("curing status", false)
    ask = ", asking CURING STATUS once"
  end
  say("<orange_red>HEALTH HIDDEN<NavajoWhite> (" .. why .. "): the prompt and GMCP read full. Using an estimate: "
    .. math.floor(st.hp) .. "/" .. math.floor(max) .. " (" .. (pctOf(st) or "?") .. "%; " .. src .. "; "
    .. sipLineText(T) .. ask .. ").")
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
-- that line (INFERRED from how SSC works, not a measured heal). Anorexia stops every sip, so it
-- proves nothing then.
--
-- THE LINE IS THE GAME'S, NOT OURS (2026-12-04 review). Until then this read 80, or 45 while retarded,
-- but the `rage` alias sends `curing siphealth 30`, install sends 80, the retardation code 45 and 80,
-- and a player can type any value. Two sources now, the newer wins (both on ataxiaTemp, this session):
--   * the game's CURING STATUS rows "Sip health at: 80%" and "Sipping: Yes" (trigger curing/003,
--     ataxia_curingStatusRow; kb/raw/live/2026-12-04_curing-status.txt);
--   * every `curing siphealth N` and `curing sipping on|off` sent, by any sender or typed
--     (sysDataSendRequest, ataxia_hiddenHpSent).
-- No line known: no floor. An episode's start asks CURING STATUS once per session (startEpisode).
-- Returns the line, or nil and why not.
local function floorLine(t)
  local T = temp()
  if not T.sipLine then
    return nil, "the sip line is not known this session"
      .. (T.curingStatusAskedAt and " (CURING STATUS asked, no answer read)" or "")
  end
  if T.sipping and T.sipping.on == false then
    return nil, "sipping is off (" .. tostring(T.sipping.src) .. ")"
  end
  local v = ataxia and ataxia.vitals
  if not (v and v.sipbal == true) then return nil, "sip balance is not up" end
  local at = tonumber(T.sipBalAt)
  if not at or (t - at) < SIP_IDLE then return nil, "sip balance up less than " .. SIP_IDLE .. " s" end
  local a = ataxia.afflictions
  if a and a.anorexia then return nil, "anorexia stops every sip" end
  -- Curing off ("Curing disabled.", trigger 317): the server sips nothing, so an idle balance proves nothing.
  if ataxia.settings and ataxia.settings.paused then return nil, "curing is paused" end
  return tonumber(T.sipLine.pct)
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
    -- A full reading while a predicted recklessness stands is never stored: ataxia_healthHidden says
    -- "recklessness" for it, so this branch does not run then.
    if hp and hp > 0 then
      T.hpTrusted = { at = t, hp = hp, max = max }
      if max and hp < max then T.hpBelowMax = T.hpTrusted end -- the start after a jump to full (startEpisode)
    end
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
  if not st then
    st = startEpisode(why, t, max)
  elseif st.why ~= why then
    -- THE REASON CHANGED, THE BLINDNESS DID NOT (2026-12-04 review). At each Bravado ripple start the
    -- reason goes from recklessness to Bravado. Ending and starting again echoed a false "HEALTH VISIBLE
    -- again" and threw the estimate away; with no trusted reading (a reconnect) the new start was the
    -- maximum, a heal no line had shown. The estimate stays; only the reason changes.
    local was = st.why
    st.why = why
    say("<orange_red>HEALTH HIDDEN<NavajoWhite> (" .. why .. ", was " .. tostring(was) .. "): the estimate stays at "
      .. math.floor(st.hp) .. "/" .. math.floor(st.max) .. " (" .. (pctOf(st) or "?") .. "%).")
  end
  st.max = max
  step(st, t)
  sipFloor(st, t)
  return st
end

-- The share of our health that the sip floor proves NOW (the game's sip line, floorLine), or nil and
-- why not: health not hidden, or the floor does not hold.
function ataxia_hiddenHpProvenPct()
  if not ataxia_healthHidden() then return nil, "health is not hidden" end
  return floorLine(now())
end

-- A HEAL BAR THAT HIDDEN HEALTH CANNOT PROVE (2026-12-04). Every wait for health while it is hidden
-- reads its bar through here: the swarm's return and recovery bars (mnemosyne/009 healBar) and the
-- sweep's 90% holds (mnemosyne/008 M._hpHoldWaits, mnemosyne/017 M._spawnHold). With no heal line the
-- estimate rests at the sip floor, so a bar above the floor's line could never be met: the swarm's
-- recovery waited out its 60 s cap, and the sweep's holds waited without end. While the floor holds, a
-- bar above its line is that line. A line under HEAL_BAR_PROOF_MIN (45 while retarded, 30 under rage) is
-- too low to go back in on: the bar stays, and the caller bounds its own wait.
-- In: a bar in %. Out: the bar to use, and why.
function ataxia_hiddenHealBar(bar)
  bar = tonumber(bar)
  if not bar then return bar, "no bar" end
  local line, why = ataxia_hiddenHpProvenPct()
  if not line then return bar, why end
  if line < HEAL_BAR_PROOF_MIN then
    return bar, "the sip line " .. line .. "% is under " .. HEAL_BAR_PROOF_MIN .. "%, too low to go back in on"
  end
  if line >= bar then return bar, "the sip line " .. line .. "% is at or above the bar" end
  return line, "the sip floor proves " .. line .. "%"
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
  T.infernoLineAt = t -- the room-rate code (basher/001) reads this one; it stays as it is
  -- Only the FIRST fire row after this line is the inferno's number (ataxia_hiddenHpTyped): a fire
  -- denizen's hit in the same half second is not, and set the inferno's size until 2026-12-04.
  T.infernoLinkAt = t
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
  -- FAMINE: damage makes us hungrier; ask with STAT (it shows the hunger row) now and then
  -- (misc_scripts/022). This runs once per "Health lost" line, visible health or hidden. With
  -- hornAuto off the check is refused: say so once per ripple, not on each line.
  if ataxia_famineHungerCheck then
    local okC, sent, why = pcall(ataxia_famineHungerCheck, "damage taken")
    if okC and sent == false and why == "hornAuto is off" then
      ataxiaTemp = ataxiaTemp or {}
      local M = ataxia and ataxia.mnemosyne
      local rip = tostring(M and M.run and M.run.ripple or 0)
      if ataxiaTemp.famineOffEchoRipple ~= rip then
        ataxiaTemp.famineOffEchoRipple = rip
        ataxiaEcho("Famine: hunger checks are off (hornAuto off)")
      end
    end
  end
  local T = temp()
  local t = now()
  local link = tonumber(T.infernoLinkAt)
  local isInferno = dtype == "fire" and link ~= nil and (t - link) >= 0 and (t - link) <= INFERNO_LINK
  if isInferno then T.infernoLinkAt = nil end -- one inferno line, one number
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
  -- The rate is damage per COMBAT second, and the tick adds seconds only in combat: a hit out of
  -- combat (a trap, a fall, a hit before our first blow) must not count against no seconds.
  if not st and dtype ~= "raw" and inCombat(t) then
    local r = T.hiddenRate or { dmg = 0, sec = 0 }
    r.dmg = r.dmg + amount
    T.hiddenRate = r
  end
end

-- FAMINE (mnemosyne/004 onFamineSeen, the flag mnemFamine): "your healing received from elixirs,
-- moss, and potash is reduced by 20%". The sip and the potash/moss line (balances/004 counts the
-- shared "replenished" line) heal FAMINE_HEAL of their measure while it holds IN the tower (an affix
-- flag outlives a pause, basher/001 affixInTower). The Hot Springs heal is a boon, not one of the three.
local function famine()
  return mnemFamine == true and ataxiaBasher ~= nil and ataxiaBasher.inMnemosyne == true
end

-- The heals (triggers balances/002, balances/004, magi_offense_tracking/033).
function ataxia_hiddenHpSip()
  if famine() then return raise(SIP_PCT * FAMINE_HEAL, "sip (Famine)") end
  return raise(SIP_PCT, "sip")
end
function ataxia_hiddenHpPotash()
  if famine() then return raise(POTASH_PCT * FAMINE_HEAL, "potash (Famine)") end
  return raise(POTASH_PCT, "potash")
end
function ataxia_hiddenHpHotSprings() return raise(HOTSPRINGS_PCT, "hot springs") end

-- A death ends the episode: a rebirth in the tower starts a new one (genrunning/001 onDeath).
-- The sip line and the one CURING STATUS ask of the session stay: a death changes neither.
function ataxia_hiddenHpReset(why)
  local T = temp()
  T.hiddenHp, T.infernoGuess = nil, nil
  T.hpTrusted, T.hpBelowMax = nil, nil -- the reading before the death is not our health after it
  T.recklessPredictedAt = nil         -- nor is a prediction made before it
end

-- ---------------------------------------------------------------------------------------------
-- THE SIP LINE: the game's CURING STATUS, and every `curing siphealth` we send (see floorLine).
-- ---------------------------------------------------------------------------------------------

-- Every command sent to the game (sysDataSendRequest: send(), an alias, the player's own typing).
function ataxia_hiddenHpSent(cmd)
  if type(cmd) ~= "string" then return end
  local c = cmd:lower()
  local n = tonumber(c:match("^%s*curing%s+siphealth%s+(%d+)%s*$"))
  if n then
    if n <= 100 then temp().sipLine = { pct = n, src = "sent: curing siphealth " .. n, at = now() } end
    return
  end
  local onoff = c:match("^%s*curing%s+sipping%s+(%a+)%s*$")
  if onoff == "on" or onoff == "off" then
    temp().sipping = { on = onoff == "on", src = "sent: curing sipping " .. onoff, at = now() }
  end
end

-- The rows of the game's CURING STATUS (trigger curing/003): "Curing Status:", "Sipping: Yes|No" and
-- "Sip health at: N%". The block's title opens the gag when the block answers our own ask.
function ataxia_curingStatusRow(text)
  text = tostring(text or "")
  local T = temp()
  local t = now()
  local pct = tonumber(text:match("^Sip health at:%s+(%d+)%%"))
  if pct then
    T.sipLine = { pct = pct, src = "CURING STATUS", at = t }
    return
  end
  local yn = text:match("^Sipping:%s+(%a+)")
  if yn then
    T.sipping = { on = yn:lower() == "yes", src = "CURING STATUS: Sipping " .. yn, at = t }
    return
  end
  if text:match("^Curing Status:") then
    local asked = tonumber(T.curingStatusAskedAt)
    -- Gag only the answer to our own ask, once, and only within ASK_GAG s of it: a CURING STATUS the
    -- player types is theirs to read.
    if not asked or T.curingStatusGagDone or (t - asked) < 0 or (t - asked) > ASK_GAG then return end
    T.curingStatusGagDone = true
    T.curingStatusGag = { dashes = 0, n = 0 }
    if deleteLine then deleteLine() end
    if tempLineTrigger then
      T.curingStatusGagId = tempLineTrigger(1, GAG_LINES, [[ataxia_curingStatusGagLine()]])
    end
  end
end

local function gagEnd(T)
  T.curingStatusGag = nil
  if T.curingStatusGagId and killTrigger then pcall(killTrigger, T.curingStatusGagId) end
  T.curingStatusGagId = nil
end

-- Each row after the title, while the gag is open: delete it, and end at the block's closing rule
-- (its second row of dashes), at a prompt, or after GAG_LINES rows.
function ataxia_curingStatusGagLine()
  local T = temp()
  local g = T.curingStatusGag
  if not g then return end
  if isPrompt and isPrompt() then return gagEnd(T) end
  local text = tostring(line or "")
  -- The two rows that matter are read here too: the gag does not depend on which trigger fires first.
  ataxia_curingStatusRow(text)
  if deleteLine then deleteLine() end
  g.n = g.n + 1
  if text:match("^%-%-%-%-%-") then g.dashes = g.dashes + 1 end
  if g.dashes >= 2 or g.n >= GAG_LINES then gagEnd(T) end
end

-- The handler id lives on ataxiaTemp, never in a saved table; a reload replaces the old handler.
ataxiaTemp = ataxiaTemp or {}
if ataxiaTemp.sipLineSendHandler and killAnonymousEventHandler then
  pcall(killAnonymousEventHandler, ataxiaTemp.sipLineSendHandler)
end
ataxiaTemp.sipLineSendHandler = nil
if registerAnonymousEventHandler then
  ataxiaTemp.sipLineSendHandler = registerAnonymousEventHandler("sysDataSendRequest",
    function(_, cmd) ataxia_hiddenHpSent(cmd) end)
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
