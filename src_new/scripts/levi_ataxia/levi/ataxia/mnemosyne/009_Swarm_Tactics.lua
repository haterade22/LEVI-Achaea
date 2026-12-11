--[[mudlet
type: script
name: Mnemosyne Swarm Tactics
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    ============================================================================
    MNEMOSYNE SWARM TACTICS  (mnem swarm)
    ============================================================================
    Deep ripples pack 3-4+ roaming denizens per room; standing in the swarm eats
    every round. Stage 1 ships the PULL & FUNNEL loop:

      enter room, settled count >= threshold
        -> swing ONCE (aggro) and step back to the just-cleared room, as ONE
           queued line ("<attack>;<backdir>" -- atomic on balance, the same
           shape as the user's manual ragepull alias)
        -> in the funnel room: fight whatever follows (1-2 at a time)
        -> when the trickle stops, re-enter and re-assess; after MAX_PULLS the
           room is fought in place (no infinite ping-pong).

    Stage 2 adds the swarm-followed branches (outdoors fly-kite, indoors
    icewall+leap via bracers417868 / chitin greaves) -- their config keys exist
    but the branches are not wired yet.

    Division of labour: the EXPLORER (008) owns navigation and delegates each
    decidable tick here via S.onTick() (true = tick consumed). COMBAT stays the
    autobasher's; the pull rides ataxiaBasher_assembleAttack as a one-shot
    decorator (S.decorate) so battlerage/augment/culling are untouched. While a
    pull chain is queued server-side, ataxiaTemp.swarmHold gates
    ataxiaBasher_tryAttack so the next dispatch's `queue addclearfull` cannot
    wipe the chain. Tactical moves NEVER write explore.failed (they are walked
    edges -- condemning them would poison the sweep).

    SLEUTH boon recon: with mnemSleuth set, GO fires `fullsense` and the block
    is captured raw into S.recon (format learned from live logs; unparsed recon
    changes nothing). `mnem sense` re-scans on demand -- denizens ROAM, so any
    recon is a snapshot and the per-arrival assess stays authoritative.

    Loads after 004 (parsers/_captureLines) and 008 (explorer). See
    .claude/projects/mnemosyne/07-explorer.md for the full design.
    ============================================================================
]]--

ataxia.mnemosyne = ataxia.mnemosyne or {}
local M = ataxia.mnemosyne
M.swarm = M.swarm or {}
local S = M.swarm

local FOLLOW_WINDOW = 2     -- seconds to wait in the funnel room for followers. 4 -> 3 -> 2
                            -- (user, v4.7.156/157): chasers arrive QUICKLY, so a longer wait
                            -- only ever idles on mobs that were never coming. Safe because the
                            -- window is REFRESHED by combat -- anything that did follow and is
                            -- swinging keeps resetting it, so a real fight still holds us.
local WALL_WINDOW = 8       -- behind our own icewall: leakers trickle slower, wait longer
local MAX_PULLS = 3         -- pulls per room before giving up and fighting in place
local PULL_ARM_TIMEOUT = 2.5 -- armed decorator never consumed (no swing came) -> act plain
local HOLD_TIMEOUT = 8      -- swarmHold self-clears (a cq all can destroy the queued chain);
                            -- > slowest class balance so a legitimately-queued chain isn't
                            -- un-gated and wiped just before it fires
local SENSE_TIMEOUT = 2.0   -- fullsense capture: seconds of silence before flushing
S.SENSE_MAX_LINES = 120   -- fullsense capture: hard cap (a fight never goes quiet; v4.7.433)
S.SENSE_MAX_TIME = 4      -- ...and a hard time limit, in seconds
local SENSE_DELAY = 3.0     -- on GO: wait out the wade-status/look burst (their captures
                            -- would force-finish ours and recon would store the wrong block)
local PANIC_COOLDOWN = 10   -- min seconds between Roll Hide panic tumbles
-- A send that can delete a queued DIAGNOSE (`cq all`, `queue addclear free ...`) ends the basher's wait
-- for its answer (basher/001 ataxiaBasher_diagnoseNoteSent, 2026-12-04 review): the rounds held for an
-- answer that the deleted DIAGNOSE never gives, up to ataxiaBasher_DIAG_WAIT_MAX s. Every such send
-- of this file goes through here.
local function sendNoted(line, who)
  send(line)
  if ataxiaBasher_diagnoseNoteSent then pcall(ataxiaBasher_diagnoseNoteSent, line, who) end
end
local RECOVER_TICK = 2      -- while hovering to recover, re-check HP this often
local RECOVER_MAX = 60      -- hard cap on a recovery hover (then land and hand back)
-- A RECOVERY MUST NEVER SIT SILENT (v4.7.389, user: "We should never be 30 seconds and not doing
-- anything"). Live: "NOT going back in at 92% and still afflicted", then nothing for 30s until the
-- explorer's watchdog. HP was met; one affliction SSC was not curing held the gate, and the only
-- ways out were "cured" or RECOVER_MAX. Now: HP met and no affliction cleared for RECOVER_STALL
-- seconds means standing still is not curing them -- name them and go back in. A status line every
-- RECOVER_ECHO seconds says what we wait on, and a GROUND recovery quicklooks every RECOVER_QL.
S.RECOVER_STALL = 8
S.RECOVER_ECHO = 6
S.RECOVER_QL = 5
-- DIAGNOSE WHENEVER WE LEAVE (v4.7.390, user: "When we leave a room because of a swarm, etc. We can
-- always use DIAGNOSE"). DIAGNOSE costs no balance, and the server answers it with a full
-- gmcp Char.Afflictions.List, which `afflictionList()` (004) uses to REBUILD ataxia.afflictions from
-- scratch. Our tracking is least reliable just after a chaotic fight, and one phantom affliction
-- holds the whole recovery. So: diagnose on entering the funnel, on starting a recovery, every
-- RECOVER_DIAG seconds while something still holds us, and fresh before any stall release.
S.RECOVER_DIAG = 8
S.DIAG_SETTLE = 1.5 -- the List answer must have had time to arrive before we act on it
local EMERGENCY_COOLDOWN = 2 -- min seconds between vitals-driven emergency actions
local DISENGAGE_COOLDOWN = 10 -- min seconds between forced tactical disengages
-- A hover fly with no airborne evidence this long has failed. 10s, not the first cut's 4: FLY
-- needs balance, and the only timed live takeoff (2026-07-27) took 1.85s on a ~2s-balance Monk --
-- one to two balances, which is 4-9s on the slower classes (deep review, v4.7.321).
S.FLY_CONFIRM_MAX = 10
-- An escape we just started OWNS the situation for this long: onVitals and the tick's low-HP branch
-- must not tear it down and start another (deep review, v4.7.321 -- they did, and the second
-- `_beginEscape` ran from a clobbered anchor, either failing or leaping straight back in).
S.ESCAPE_OWN = 8

-- ---------------------------------------------------------------------------
-- THE SWARM THAT FOLLOWS (v4.7.370, from a death)
-- ---------------------------------------------------------------------------
-- A Runewarden died in 30 seconds on an icy ripple against pit demons, claw fiends and giant
-- centipedes. Every retreat -- three low-HP retreats and a disengage -- was followed by the whole
-- swarm within 0.3-1s, so no retreat ever reached a room to recover in; and every retreat held
-- the attacks while it tried to leave. Fifteen of those thirty seconds were spent attack-held.
-- The one stretch spent fighting (~7s) killed three of them.
--
-- So a retreat now watches what happens after it lands. If the room we landed in holds a swarm
-- again once the denizen list has settled, the retreat did not shake them: S.pursuedAt is
-- stamped, and while it is fresh no GROUND retreat or pull starts -- we fight where we stand.
-- The sky is not a ground retreat (the hover still flies), and the Roll Hide panic tumble sheds
-- pursuers outright, so neither is touched. User: "Agreed."
S.PURSUIT_SETTLE = 1.5   -- after landing, before the denizen list is the new room's (ARRIVE_SETTLE)
S.PURSUIT_WINDOW = 4     -- a swarm in the new room within this long of landing = we were followed
S.PURSUIT_MEMORY = 45    -- how long a followed retreat means "fight here" (refreshed on re-detection)
S.FLED_MEMORY = 30       -- how long the room we fled counts as "the room we just fled"
S.BOUND_PENDING = 12     -- a move refused while entangled waits this long for us to be free
S.TUMBLE_ARM = 8         -- explorer move timeout for a tumble (the tumble itself takes ~4s)
S.SAY_EVERY = 5          -- the same "not leaving because ..." line at most this often


-- Reload-safety: ataxiaTemp persists across a SYSUPDATE reload; a stranded hold or
-- armed decorator would silently gate the whole basher / decorate a random attack.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.swarmHold = nil
ataxiaTemp.swarmPullDir = nil
S.flightUpAt, S.hoverSeenUpAt, S._escapeStartedAt = nil, nil, nil -- v4.7.321: per-hover / per-escape

S.state = "idle" -- idle | pulling | funnel | reenter
S._hitRun, S._hitRunLeaving = nil, nil -- 2026-12-01: S is saved; a cycle never survives a reload
S.pulls = S.pulls or {}       -- [roomNum] = UNPRODUCTIVE pull count this ripple (progress refunds it)
S.noTactics = S.noTactics or {} -- [roomNum] = true -> fight in place (gave up)
S.entrySnap = S.entrySnap or {} -- [roomNum] = { n, id, hp } at the last pull, for the progress check
S.wallRaised = S.wallRaised or {} -- [roomNum] = true -> our icewall stands on its funnel edge
S.recon = S.recon or nil      -- { at=<epoch>, ripple=<n>, lines={...} } last fullsense
-- A save from before v4.7.433 can hold thousands of combat lines here (see S.sense): trim on load.
if S.recon and type(S.recon.lines) == "table" and #S.recon.lines > S.SENSE_MAX_LINES then
  for i = #S.recon.lines, S.SENSE_MAX_LINES + 1, -1 do S.recon.lines[i] = nil end
end

local function now()
  return (getEpoch and getEpoch()) or os.time()
end

function S._echo(msg)
  if M._exploreEcho then M._exploreEcho("<orange>[swarm]<reset> " .. tostring(msg))
  elseif M.echo then M.echo("[swarm] " .. tostring(msg)) end
end

-- THE DECISION LOG (misc_scripts/034, `why`; Stage 2 of docs/plans/decision-log.md). Every choice of
-- the ladder and every refusal is one `swarm` record with its reason: the text its echo prints, with
-- the colour tags removed. Frame-free (ataxia_decision): the ladder also runs inside the basher's
-- frame (the disengage asked by the danger check), and its choices are its own. `action` is the option
-- taken, or "hold" for a refusal; `refused` names the option a hold (or a choice) turned down. Built
-- only while the log is on. It changes no return value, no send and no state. Status echoes (the
-- queue reports, "healing: 62%/85%", recon) stay echoes and make no record.
function S._whyOn()
  local W = ataxiaWhy
  return (ataxia_decision and W and W.on and W.on()) and true or false
end
function S._why(action, msg, refused)
  if ataxiaWades then ataxiaWades.onTactic(action, refused, msg) end -- the wade log (020), also with `why off`
  if not S._whyOn() then return end
  local text = (tostring(msg or ""):gsub("<[%w_]+>", ""))
  ataxia_decision("swarm", action or "hold", text, refused and { skip = { { refused, "not taken" } } } or nil)
end
-- An echo that announces a choice: the same line in the main window, and its record.
function S._decide(action, msg, refused)
  S._echo(msg)
  S._why(action, msg, refused)
end

-- Config lives with the rest of the mnem settings (ataxia.settings.reporting.swarm).
function S._cfg()
  local c = (M._cfg and M._cfg()) or {}
  if type(c.swarm) ~= "table" then c.swarm = {} end
  local s = c.swarm
  if s.enabled == nil then s.enabled = true end
  s.threshold = tonumber(s.threshold) or 3
  if s.icewall == nil then s.icewall = true end -- indoors: wall the door + leap it
  -- LEAP is Survival (18,999 lessons) or chitin greaves, FLY is wings or a ring. A player without one of them
  -- (v4.7.568): `mnem swarm leap off`, and each jump is a tumble; `mnem swarm fly off`, and no escape waits at
  -- critical health for a takeoff that the game refused.
  if s.leap == nil then s.leap = true end
  if s.fly == nil then s.fly = true end
  if s.kite == nil then s.kite = true end       -- outdoors swarm-followed: fly/land/hit
  if s.panic == nil then s.panic = true end     -- Roll Hide boon: tumble out at low HP
  -- 35%, not 40 (user, 2026-08-06: "we should set to do this around 35 percent health").
  s.panicAt = tonumber(s.panicAt) or 35         -- HP% that triggers the panic tumble
  -- Changing the default alone would change nothing: _cfg WRITES its defaults into the saved
  -- table, and `ataxia` is serialized wholesale, so a literal 40 is already stored. Hence the
  -- migration -- but ONE-SHOT, behind a persisted marker. `panicAt` is settable (`mnem swarm
  -- panic <n>`), and an unconditional rewrite would make 40 permanently untypeable: every
  -- _cfg() call, on every tick, would drag it back to 35 seconds after it was set.
  if not s.panicAt35 then
    s.panicAt35 = true
    if s.panicAt == 40 then s.panicAt = 35 end
  end
  -- ABSOLUTE HP floor (user, 2026-08-03: "we are entering critical health, like 3000").
  -- Percent and absolute answer different questions and BOTH matter: 40% is "this fight is
  -- going badly", 3000 is "the next hit can kill me". With a large max HP the percentage
  -- alone leaves an enormous buffer before it fires, and with a small one it fires far too
  -- early -- so whichever line is crossed FIRST wins. Set to 0 to use the percentage only.
  s.panicHp = tonumber(s.panicHp) or 3000
  s.bravadoThreshold = tonumber(s.bravadoThreshold) or 2 -- Bravado affix: hit-and-run this early
  if s.escape == nil then s.escape = true end   -- low-HP escape ladder (fly / retreat) instead of shield-in-place
  s.escapeAt = tonumber(s.escapeAt) or 35       -- HP% that triggers the escape
  s.recoverAt = tonumber(s.recoverAt) or 95     -- HP% at which a recovery hover may land (also needs aff-free)
  if s.recoverAt == 75 then s.recoverAt = 95 end -- migrate the short-lived v4.7.114 default
  -- GOING BACK IN (v4.7.370, user: "if we are cured and roughly 85 percent health we should
  -- return"). The bar for re-entering a room we fled -- by the funnel's re-entry or by an escape
  -- whose only door leads back. Affliction-free as well, always.
  s.returnAt = tonumber(s.returnAt) or 85
  -- THE DYING-FAST MEMORY (2026-11-30, the Dyissan death). Seconds after the damage watchdog last
  -- said DYING FAST in which the intent to leave survives one heal: no pull hit, the escape goes
  -- first, and nothing spends the equilibrium the escape needs (S.dyingFastRecent). A new key: the
  -- `or` default is the whole migration.
  s.dyingFastMemory = tonumber(s.dyingFastMemory) or 8
  -- HIT AND RUN WHERE THE DENIZENS HIT HARD (2026-12-01, S._maybeHitRun). From wade `hitRunFrom`, in
  -- a room where one attack took `hitRunHit` health or more (user: "I mean 4K a hit here"). New keys:
  -- the `or` default is the whole migration.
  if s.hitRun == nil then s.hitRun = true end
  s.hitRunFrom = tonumber(s.hitRunFrom) or 30
  s.hitRunHit = tonumber(s.hitRunHit) or 4000
  s.bracersId = s.bracersId or "bracers417868"  -- Bracers of Frost (ICEWALL)
  s.meltId = s.meltId or "bracers151113"        -- Bracers of Flame (melt own wall)
  return s
end

-- THE BRACERS ARE THE PLAYER'S OWN (v4.7.568). `bracersId` and `meltId` above are the maintainer's, and
-- every other player's pull sent "point bracers417868 <dir>", a refused command that took the place of the
-- wall. No bracers, or no LEAP to cross the wall with: no wall, and the plain pull.
function S._bracers(kind)
  local s = S._cfg()
  if not ataxia_bracers then return kind == "frost" and s.bracersId or s.meltId end
  return ataxia_bracers(kind, kind == "frost" and s.bracersId or s.meltId)
end

function S._icewallOn()
  local s = S._cfg()
  return s.icewall ~= false and s.leap ~= false and S._bracers("frost") ~= nil
end

-- The room brief's "(indoors)" flag, via gmcp Room.Info.details.
function S._indoors()
  local det = gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.details
  if type(det) ~= "table" then return false end
  for _, d in pairs(det) do
    if d == "indoors" then return true end
  end
  return false
end

-- HEALTH MINUS THE NUMBNESS DEBT (v4.7.512). Every rung of the ladder reads these two, so the
-- swarm acts on the health we will have when numbness wears off (basher/016_Numb_Debt.lua), and
-- an echo of "LOW HP (45%)" beside a prompt at full health means exactly that. `hppRaw` is the
-- game's own number, for the one reader that must see it: the Righteous Fire detector, which
-- looks for a JUMP in health and would read a debt that expires as one.
local function hppRaw()
  return (ataxia and ataxia.vitals and tonumber(ataxia.vitals.hpp)) or 100
end

local function hpp()
  return (ataxia_effHpp and ataxia_effHpp()) or hppRaw()
end

-- Fresh HP% straight from the GMCP payload. The vitals handler below fires on the
-- same event that UPDATES ataxia.vitals -- registration order could hand hpp() the
-- PREVIOUS prompt's value, and the emergency path can't afford a stale read.
local function hppRawFresh()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local hp, max = tonumber(v and v.hp), tonumber(v and v.maxhp)
  if hp and max and max > 0 then return math.floor(hp / max * 100) end
  return hppRaw()
end

local function hppFresh()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local hp, max = tonumber(v and v.hp), tonumber(v and v.maxhp)
  if not (hp and max and max > 0) then return hpp() end
  -- HIDDEN HEALTH (2026-12-04, basher/018): a fresh reckless reading is still full and still not
  -- real; the estimate is the health this path decides on (it is no staler than the payload).
  if hp > 0 and ataxia_effHpp and ataxia_healthHidden and ataxia_healthHidden() then
    local est = ataxia_effHpp()
    if est then return est end
  end
  local pct = math.floor(hp / max * 100)
  local debt = (ataxia_numbDebt and ataxia_numbDebt()) or 0
  if debt <= 0 or hp <= 0 then return pct end
  local eff = math.floor((hp - debt) / max * 100)
  if eff < 1 then eff = 1 end -- 0 is the blackout sentinel; a debt as large as our health is 1
  return eff
end

-- "Fully healed" for the recovery hover = aff-free too (user spec): broken limbs ARE
-- afflictions, so restoration cycles finish before we drop back in. Blindness/deafness/
-- curseward are deliberately KEPT as defences while bashing -- never hold the hover for
-- them (we'd float forever).
-- Afflictions that must not hold a recovery. The first four are KEPT DEFENCES or harmless
-- states -- they were never going to clear, so waiting on them just burns RECOVER_MAX.
--
-- MANALEECH joins them in v4.7.252 (user: "We do have manaleech so our mana will decrease over
-- time"), and the reason it has to be UNCONDITIONAL is worth writing down.
--
-- The PvE bash curing profile ALREADY parks manaleech at 25 (ataxia/008), so whenever that
-- profile is active `parkedAff` excuses it and this entry is redundant. But `parkedAff` returns
-- false the moment the profile is NOT active -- and the profile is opt-in, needs a server-side
-- curingset, and silently does nothing if that set was never created (see
-- ataxia/009_Curingset_State). On a character in exactly that state manaleech sits at its PvP
-- priority of 13, `S._afflicted()` is permanently TRUE while it is up, `S._reenterReady()` can
-- never pass, and every hover runs its full 60s cap. Belt as well as braces: the recovery must
-- not depend on a curing profile being installed.
--
-- CORRUPTED BREATH makes it permanent -- "Your asphyxiation resistance is increased by 66% but
-- you suffer permanent manaleech" (common; in the boon seed DB). So there is no version of
-- "wait for it to clear" that terminates, and no mana threshold that is ever reached again:
-- mana is a one-way resource for the rest of the run.
--
-- And the direction of the cost is backwards from every other affliction here: manaleech is a
-- DRAIN, so standing still does not recover from it, it pays for it. Mana is a kill condition
-- for several of our routes, so an aff that makes idling expensive is the last thing that
-- should be forcing us to idle.
--
-- Scoped to this module (the Mnemosyne swarm/recovery logic); PvP curing is untouched.
local AFF_IGNORE = {
  blindness = true, deafness = true, curseward = true, insomnia = true,
  manaleech = true,
}

-- The bash curing profile (ataxia/008) PARKS the junk mental spray at priority 25 so it
-- cannot outbid a potash for the eating balance. The consequence here is that those affs
-- stay up indefinitely -- so an unmodified aff-free test would never pass and every hover
-- would burn its full RECOVER_MAX cap instead of landing the moment we were healed. A
-- parked affliction is one we have DECIDED not to cure; it must not hold the hover.
-- Only while the profile is actually active, so PvP behaviour is untouched.
local function parkedAff(k)
  if not (ataxia_bashProfileActive and ataxia_bashProfileActive()) then return false end
  if not ataxia_bashCuringPrios then return false end
  local floor = (ataxiaBashProfile and ataxiaBashProfile.PARKED) or 20
  local p = ataxia_bashCuringPrios()[k]
  return type(p) == "number" and p >= floor
end

-- A boon's permanent affliction (v4.7.495, 004 `ataxia_permanentAff`) never clears, so a
-- recovery that waits for it waits out its whole RECOVER_MAX cap: Sprightly's clumsiness would
-- hold every hover. Like manaleech above, waiting buys nothing.
local function permanentAff(k)
  return ataxia_permanentAff ~= nil and ataxia_permanentAff(k) ~= nil
end

-- The afflictions that hold a recovery, sorted (v4.7.389) -- so a recovery can SAY what it is
-- waiting on, and count whether that list is shrinking. `S._afflicted()` is this list being
-- non-empty: one definition, two readers.
function S._blockingAffs()
  local out = {}
  local a = ataxia and ataxia.afflictions
  if type(a) ~= "table" then return out end
  for k, v in pairs(a) do
    if not AFF_IGNORE[k] and not parkedAff(k) and not permanentAff(k) then
      if k == "unknown" then
        if type(v) == "number" and v > 0 then out[#out + 1] = "unknown(" .. v .. ")" end
      elseif v == true then
        out[#out + 1] = tostring(k)
      end
    end
  end
  table.sort(out)
  return out
end

function S._afflicted()
  return #S._blockingAffs() > 0
end

-- Current server target's id + live hp% for the hit-and-run progress check.
-- Same data chain as the bashing HUD's mob bar: denizen-state hpp (fed per prompt
-- from gmcp.IRE.Target.Info, id-guarded) with a live-GMCP fallback; negative /
-- "-1" readings mean "no data", not 0%.
function S._targetHp()
  if type(target) ~= "number" then return nil, nil end
  if ataxiaBasher_dsGet then
    local ds = ataxiaBasher_dsGet(target)
    local hp = ds and tonumber(ds.hpp)
    if hp and hp >= 0 then return target, hp end
  end
  local info = gmcp and gmcp.IRE and gmcp.IRE.Target and gmcp.IRE.Target.Info
  if info and info.hpperc then
    -- Parens truncate gsub's count return -- tonumber(str, count) reads it as a BASE
    -- and errors (the live Psion battlerage failure; same trap, latent copy).
    local hp = tonumber((tostring(info.hpperc):gsub("%%", "")))
    if hp and hp >= 0 then return target, hp end
  end
  return target, nil
end

-- Threshold, optionally depth-scaled: at/past ripple `deepAt`, use `deepThreshold`.
function S.threshold()
  local s = S._cfg()
  local ripple = (M.run and tonumber(M.run.ripple)) or 0
  local t = s.threshold
  if s.deepAt and s.deepThreshold and ripple >= tonumber(s.deepAt) then
    t = tonumber(s.deepThreshold)
  end
  -- BRAVADO (v4.7.206, user rule): "we need to hit and run at two denizens instead of 3 as it
  -- can get pretty wild". The affix strips shields, prismatic barriers and blood barriers, so
  -- the hit-and-run IS the mitigation -- there is nothing else left to absorb a bad round, and
  -- as the user put it, "we will never know our health pool". CLAMPS DOWN only: a threshold
  -- already at 2 (or a deep-ripple 2) is left alone, and a higher one is pulled in rather than
  -- overwritten, so the setting still means something the rest of the time.
  if mnemBravado then t = math.min(tonumber(t) or 3, tonumber(s.bravadoThreshold) or 2) end
  return t
end

-- ---------------------------------------------------------------------------
-- GREATER ELEMENTALS: ONE AT A TIME (v4.7.431, user: "When fighting elementals, we want to only
-- fight one greater at a time. Therefore, it is important to isolate the greaters by tumbling out,
-- icewall, leap, etc when in a wade.")
-- ---------------------------------------------------------------------------
-- The count above gives every denizen 1, so two greaters alone (or two greaters and a lesser)
-- sat below the threshold of 3 and got no tactic. A room with 2+ greaters now starts the same
-- pull / wall / tumble cycle as a swarm does. The name rule is a PATTERN ("greater fire
-- elemental", "greater earth elemental", any later type); `mnem swarm greater add <text>` adds
-- plain substrings for other mobs the user wants to meet one at a time.
--
-- "Both follow" is deliberately NOT special (user: fight both there): S._checkPursuit asks
-- S._crowded too, so two greaters that follow the pull stamp pursuedAt and we fight them.
S.GREATER_PATTERNS = { "greater %a+ elemental" }

function S._isGreater(name)
  if type(name) ~= "string" then return false end
  local s = S._cfg()
  if s.greater == false then return false end
  local low = name:lower()
  for _, p in ipairs(S.GREATER_PATTERNS) do
    if low:find(p) then return true end
  end
  if type(s.greaterExtra) == "table" then
    for _, x in ipairs(s.greaterExtra) do
      if type(x) == "string" and x ~= "" and low:find(x:lower(), 1, true) then return true end
    end
  end
  return false
end

local function ownDenizen(name)
  if not ataxiaBasher_isOwnDenizen then return false end
  local ok, r = pcall(ataxiaBasher_isOwnDenizen, name)
  return ok and r == true
end

-- Greaters in the room we stand in (gmcp Char.Items, own denizens excluded like the 008 counts).
function S._greaterCount()
  local n, dz = 0, ataxia and ataxia.denizensHere
  if type(dz) ~= "table" then return 0 end
  for _, name in pairs(dz) do
    if S._isGreater(name) and not ownDenizen(name) then n = n + 1 end
  end
  return n
end

-- LAST WORD IN A CROWD (2026-12-02). A denizen that dies explodes for unblockable damage. With 2 or
-- more denizens here, the fight goes on after that damage, so both health lines keep one explosion
-- in reserve. With 1 denizen its death ends the fight, and the explorer's 90% hold covers it.
-- The size is the last one we read (trigger 118); 2050 is our one capture until then
-- (kb/raw/live/mnemosyne_last_word_explosion_2026-12-02.txt).
S.LAST_WORD_BOOM = 2050

function S.boomReserve()
  if not mnemLastWord then return 0 end
  local n, dz = 0, ataxia and ataxia.denizensHere
  if type(dz) ~= "table" then return 0 end
  for _, name in pairs(dz) do
    if not ownDenizen(name) then n = n + 1 end
  end
  if n < 2 then return 0 end
  return tonumber(ataxiaTemp and ataxiaTemp.lastWordBoom) or S.LAST_WORD_BOOM
end

local function boomPct()
  local raw = S.boomReserve()
  local v = ataxia and ataxia.vitals
  local max = tonumber(v and v.maxhp) or tonumber(gmcp and gmcp.Char and gmcp.Char.Vitals and gmcp.Char.Vitals.maxhp)
  if raw <= 0 or not max or max <= 0 then return 0 end
  return math.ceil(raw / max * 100)
end

-- THE health lines the escape decisions read: the escape line and the panic line (percent), and the
-- panic floor (raw health; 0 = off).
-- HIDDEN HEALTH (2026-12-04, the maintainer: "we need to be more conservative because we cannot see
-- our health"). While recklessness hides our health (basher/018) the decisions read an estimate, and
-- an estimate can be wrong both ways, so the escape line is at least HIDDEN_ESCAPE_AT. In ripple 45
-- the boss killed us 20 s after we engaged at an unknown health (death 2). Replayed (test_hidden_
-- health_2026_12_04.lua), the estimate crosses 50% 4.1 s before that death and 35% only 2.2 s
-- before it. Only the escape line: the panic line and the floor keep their numbers.
-- A FILE LOCAL, NOT `S.X = S.X or ...` (2026-12-04 review): `S` is saved, so the first save froze the
-- number on the profile and a later change of it in the code never reached that player. The nil
-- below drops a value an earlier save carried.
local HIDDEN_ESCAPE_AT = 50
S.HIDDEN_ESCAPE_AT = nil
-- ECHO OF NEMURITOAURE (2026-12-11). The boon: "You take 25% less physical damage, but falling below 35% health
-- causes you to become transfixed and lose the benefit for 7 seconds. This can only occur once every 7 seconds."
-- (010_Boon_Seed). At our default escape line (35) the escape and the last stand act at the very moment the boon
-- transfixes us: in ripple 48 (death record 2026-12-11_144044) it held us transfixed 21.65 s and stopped the escape
-- tumble 3 s before death 3. So while we hold it the line is at least NEMURITOAURE_ESCAPE_AT: the boon's 35% plus
-- 20 points, room for one 4.0 s tumble (kb: a tumble takes 4.0 s) at about -900 HP/s on our 18,086 maximum health
-- (20%; one nightmare and a kill's bleed ran about -450 HP/s, two nightmares and the bleed about -1,000). The 7 s
-- of transfix at -450 HP/s cost about 3,150 health (17%), which the same margin covers. A file local, not saved;
-- the saved `escapeAt` stays as it is.
--
-- A SAFE BAND BELOW THE STAND'S RELEASE (review of v4.7.662). The last stand starts at this line and lets go at
-- `ataxiaBasher.lastStandRelease` (70) with no cooldown. Under Last Word the line also carries one explosion (boomPct,
-- 16 points of 13,000 health), so 55 + 16 = 71 reached the release: the stand ended and started again on every prompt
-- (`cq all` + `touch shield` each time), and even 67 left a 3-point band that one sip crosses. So the RAISE never goes
-- above release - NEMURITOAURE_RELEASE_MARGIN (15 points: 70 - 15 = 55, the line itself at the default release; 15% is
-- 2,713 of our 18,086 health, near one elixir sip of about 3,200, so a stand that starts gets about a sip of healing
-- before it lets go). The cap only limits the raise: the line is never below what it is without the boon.
-- THE PLAIN LINE HAS THE SAME BAND (v4.7.663): the hidden-health line (50) plus one Last Word explosion (16) is 66,
-- 4 points under the release, and a higher boomPct reached it -- the same start/end loop without the boon. So the
-- ADDITIONS to the saved line (the hidden-health raise, the explosion) stop at release - the margin too; the saved
-- `escapeAt` itself is never lowered (a maintainer's own setting).
--
-- WHEN WE HOLD IT (review of v4.7.662). The flag `mnemNemuritoaure` (004 M.BOON_FLAGS): set by the verified claim, a
-- combo reward and the BOONS list in the tower (trigger 013); set to FALSE at run start and at the confirmed run end
-- (M.clearBoonFlags). Only in the tower (`ataxiaBasher.inMnemosyne`): a paused climb outside, the World Tree's last
-- stand and the Runewarden's Bulwark (basher/002) read the plain line. A flag that is NIL was never set since Mudlet
-- started (a restart in the middle of a run, before a BOONS list): then the run's claims (M._heldBoons) answer. A
-- FALSE flag is a run start or end, so an old run's claims cannot raise the line before the new run's ripple 1.
local NEMURITOAURE_ESCAPE_AT = 55
local NEMURITOAURE_RELEASE_MARGIN = 15
local NEMURITOAURE = "Echo of Nemuritoaure"
local function nemuritoaureHeld()
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return false end
  if mnemNemuritoaure ~= nil then return mnemNemuritoaure == true end
  local held = M._heldBoons and M._heldBoons()
  return type(held) == "table" and held[NEMURITOAURE] == true
end
-- The line without the boon (the saved one, raised while health is hidden, plus one Last Word explosion) and, while we
-- hold the boon and it raises the line, the raised line. Side-effect-free.
local function escapeLines()
  local at = tonumber(S._cfg().escapeAt) or 35
  if ataxia_healthHidden and ataxia_healthHidden() then
    at = math.max(at, HIDDEN_ESCAPE_AT)
  end
  local release = tonumber(ataxiaBasher and ataxiaBasher.lastStandRelease) or 70
  local saved = tonumber(S._cfg().escapeAt) or 35
  local plain = math.min(at + boomPct(), math.max(saved, release - NEMURITOAURE_RELEASE_MARGIN))
  if not nemuritoaureHeld() then return plain, nil end
  local raised = math.min(NEMURITOAURE_ESCAPE_AT + boomPct(), release - NEMURITOAURE_RELEASE_MARGIN)
  if raised <= plain then return plain, nil end
  return plain, raised
end
-- Why the escape line is raised above the plain one, or nil. Side-effect-free.
function S.escapeLineWhy()
  local _, raised = escapeLines()
  if not raised then return nil end
  return NEMURITOAURE .. ": below 35% it transfixes us for 7 s, so the escape and the last stand act at " .. raised .. "%"
end
-- Side-effect-free (the last stand's lastStandWanted and the kite's K.wanted read it as such).
function S.escapeLine()
  local plain, raised = escapeLines()
  return raised or plain
end
-- The boon was latched (004 M.latchBoonFlag, once a run): say the rule once and record it.
function S.onNemuritoaureHeld()
  local plain, raised = escapeLines()
  local why = S.escapeLineWhy()
  if not why then return end
  if M.echo then M.echo(why .. " (without it the line is " .. plain .. "%).") end
  if ataxia_decision then pcall(ataxia_decision, "swarm", "escape line " .. raised .. "%", why) end
end
function S.panicLine() return (tonumber(S._cfg().panicAt) or 35) + boomPct() end
function S.panicFloor()
  local floor = tonumber(S._cfg().panicHp) or 0
  if floor <= 0 then return 0 end
  return floor + S.boomReserve()
end

-- THE one owner of "this room needs a tactic". `n` is the room's denizen count (the caller has it).
-- Returns crowded, reason, greaters.
function S._crowded(n)
  n = tonumber(n) or 0
  local g = S._greaterCount()
  if g >= 2 then return true, g .. " greater elementals", g end
  if n >= S.threshold() then return true, n .. " denizens", g end
  return false, nil, g
end

function S._enabled()
  return S._cfg().enabled == true
    and M.explore ~= nil and M.explore.on == true
    and ataxiaBasher ~= nil and ataxiaBasher.enabled == true
    and ataxiaBasher.manual == true -- areabash mid-tower would nextRoom() via the mapper
end

-- Validated direction back to the just-cleared room: must exist, be PLANAR (never
-- pull "up" into the holding room -- the first grid room's entry is `down`), and be
-- adjacency-verified against the reported-exit graph (a stale fromDir after a
-- non-explorer move must not route us somewhere random). Pure; unit-tested.
-- Returns shortBack, longBack, shortForward (funnel->swarm re-entry dir), or nil.
-- ---------------------------------------------------------------------------
-- The swarm that follows, the U-turn, ice and entanglement (v4.7.370) -- see the constants above
-- ---------------------------------------------------------------------------
-- One line per reason, not one per prompt: an alarm nobody can read past is not an alarm.
function S._sayOnce(key, msg, action, refused)
  if action then S._why(action, msg, refused) end -- the decision log: every call (the echo is throttled)
  local last = S._said
  if last and last.key == key and (now() - last.at) < (tonumber(S.SAY_EVERY) or 5) then return end
  S._said = { key = key, at = now() }
  S._echo(msg)
end

-- THE ONE RETREAT IS SPENT ON THE LANDING (v4.7.482). Not when it is sent: a refused leap or a lost
-- tumble left us where we were, and must not cost the retreat that can still save us.
--
-- WHOEVER ASKS FIRST RECORDS IT (v4.7.483, from a death: "We tumble out, successfully and then
-- tumble back IN????"). A landing's GMCP comes before its text, and gmcp.Room.Info lifts escape
-- mode, so the basher's vitals handler ran its danger check with the map already moved and our own
-- onVitals still to come. The disengage read a latch nobody had armed, then wrote its retreat over
-- the record of the one that had just landed, so the landing was never seen at all. Every reader
-- and writer of the record comes through here first, and handler order stops mattering.
function S._noteLanding()
  local r = S._retreat
  if not r or r.landedAt then return end
  local cur = M.map and M.map.current
  if not cur or cur == r.from then return end
  r.landedAt = now()
  S.retreatSpentAt = now()
end

-- Record the room a retreat (or a pull) is leaving, so we can see afterwards whether it worked.
function S._noteRetreat(from)
  if not from then return end
  S._noteLanding() -- v4.7.483: a landing nobody has read yet must not be overwritten
  -- A RETREAT THAT HAS LANDED BUT NOT BEEN JUDGED IS NOT OVERWRITTEN (v4.7.378). From a death: an
  -- escape landed among four denizens, and a pull started in that room 1.2s later -- before the
  -- 1.5s settle had let _checkPursuit judge the escape. The pull's record replaced it, the judgement
  -- never happened, and the final escape (all four followed it inside 0.35s) went unblocked.
  -- _checkPursuit clears the record within PURSUIT_WINDOW of landing either way.
  if S._retreat and S._retreat.landedAt then return end
  S._retreat = { from = from, at = now() }
end

-- BOTH LEGS BROKEN. "Both of your legs must be free and unhindered to do that." refuses the STAND
-- and the LEAP. It does NOT refuse the TUMBLE (v4.7.513, user: "You can tumble with broken legs";
-- ABADMIN Tumbling #1393: "Requires legs: 0"; kb/raw/live/mnemosyne-tumble-loop_2026-11-09.txt
-- 12:52:30: `rl1 prone`, the stand refused, then "You begin to tumble agilely to the north.").
-- v4.7.378 parked every ground escape until a leg mended; the Seasone death (2026-11-23) waited
-- on that park at 23% HP and died. Any leg out now TUMBLES -- S.moveVerb via S._oneLegOut.
-- One leg: a WALK goes through, a LEAP does not (v4.7.448).
local function legOut(side)
  local a = ataxia and ataxia.afflictions
  if not a then return false end
  -- The prompt uses ll1/rl1 for BOTH crippled* and broken* (008_Affliction_Colouring).
  for _, k in ipairs({ "crippled" .. side .. "leg", "broken" .. side .. "leg", "damaged" .. side .. "leg", "mangled" .. side .. "leg" }) do
    local v = a[k]
    if v and v ~= 0 then return true end
  end
  return false
end
function S._legsOut() return legOut("left") and legOut("right") end
-- ONE LEG OUT (v4.7.448, from a death). With one broken leg and prone, the game refused BOTH the
-- stand and the leap ("Both of your legs must be free and unhindered to do that." twice), and the
-- escape was lost while the python re-webbed us. User: "tumble at that point". S.moveVerb tumbles.
local LEG_REFUSAL_MAX = 10 -- seconds; the game's refusal outranks our missing affliction key
local function legRefusalActive()
  local at = tonumber(ataxiaTemp and ataxiaTemp.swarmLegRefusedAt)
  if not at then return false, "no escape leg refusal" end
  local age = now() - at
  if age < 0 or age >= LEG_REFUSAL_MAX then
    ataxiaTemp.swarmLegRefusedAt = nil
    return false, "the escape leg refusal expired"
  end
  return true
end
function S._oneLegOut() return legRefusalActive() or legOut("left") or legOut("right") end

-- Only a move we sent can own a leg refusal. In particular, STAND before a walk or a
-- tumble does not prove that move failed. The verb belongs to that move's watch.
local function legMoveVerb(cmds, direction)
  for _, cmd in ipairs(cmds) do
    local verb, dir = cmd:match("^(%a+) (%a+)$")
    if dir == direction and (verb == "leap" or verb == "tumble") then return verb end
  end
  return nil, "no leap or tumble in this direction"
end

-- A TUMBLE WE SENT (v4.7.513). We send `stand;tumble <dir>`. On bad legs the STAND prints "Both of
-- your legs must be free and unhindered to do that." BEFORE "You begin to tumble", so trigger 345
-- cannot tell from the line alone whether the move was refused. It asks this: a tumble sent in the
-- last S.TUMBLE_ARM seconds is still on its way, and the refusal was the stand's.
function S._noteTumbleSent(cmd)
  if type(cmd) == "string" and cmd:find("tumble ", 1, true) then ataxiaTemp.swarmTumbleSentAt = now() end
end
function S.tumbleSentRecently()
  local at = tonumber(ataxiaTemp and ataxiaTemp.swarmTumbleSentAt)
  if not at then return false end
  local since = now() - at
  return since >= 0 and since < (tonumber(S.TUMBLE_ARM) or 8)
end

-- On every prompt and tick: did the retreat we made shake them?
function S._checkPursuit()
  local r = S._retreat
  if not r then return end
  local cur = M.map and M.map.current
  if not cur or cur == r.from then
    if (now() - r.at) > 15 then S._retreat = nil end -- never left: forget it
    return
  end
  S._noteLanding()
  local since = now() - r.landedAt
  if since < (tonumber(S.PURSUIT_SETTLE) or 1.5) then return end
  local n = (M._denizenCount and M._denizenCount()) or 0
  local crowded, why = S._crowded(n)
  if crowded then
    S._retreat = nil
    S.pursuedAt = now()
    S._decide("fight here", "<indian_red>the swarm followed the retreat<reset> (" .. why .. " here) -- another retreat "
      .. "will not shake them; <cyan>fighting here<reset>.")
  elseif since > (tonumber(S.PURSUIT_WINDOW) or 4) then
    S._retreat = nil -- it worked: we landed somewhere quiet
  end
end

function S._pursued()
  local at = tonumber(S.pursuedAt)
  return at ~= nil and (now() - at) >= 0 and (now() - at) < (tonumber(S.PURSUIT_MEMORY) or 45)
end

-- ---------------------------------------------------------------------------
-- ONE RETREAT, THEN WE FIGHT (v4.7.482)
-- ---------------------------------------------------------------------------
-- User, from a death: "We kept tumbling here from a room with 3 denizens into a room of 1 denizen.
-- At this point. we should only tumble once. That is it. If there is a mob in that room. We have
-- to kill it."
--
-- The log has seven retreats in 35 seconds between those two rooms, sent by three paths that did
-- not know about each other: the panic tumble, the recovery re-tumble and the escape ladder (the
-- basher's disengage is the ladder too). Only the re-tumble had a budget, and a panic reset it.
-- Each hop paid both rooms' next rounds and healed nothing. So every GROUND retreat now reads one
-- latch. The rooms it refuses to leave are the ones the basher kills its way out of, at any HP.
--
-- NOT covered, because none of them is a walk into another room of the same fight: the recovery
-- hover, the Seclusion fling, the lava escape, and a retry of the tumble already under way.
--
-- It is given back when the fight it started is over and we are fit, when a recovery ends, when a
-- hit-and-run re-entry starts a new engagement, and at a ripple boundary. S.reset leaves it alone:
-- the panic and the ladder both reset on their way out.
function S._retreatSpent()
  S._noteLanding() -- v4.7.483: this reader can run before _checkPursuit does
  return S.retreatSpentAt ~= nil
end

function S._restoreRetreat() S.retreatSpentAt, S._retreat = nil, nil end

-- RECKLESSNESS HID OUR HEALTH (2026-11-20, manifested nightmare). User: "Once we cure recklessness
-- and see our health is critical we need to leave." Reckless, the prompt and GMCP read full health,
-- so the one retreat was judged on numbers that were not real; FITNESS cured it, the first true
-- reading was 17%, and the swarm answered "we already left one room -- what is in this one we
-- kill". For RECKLESS_REVEAL_WINDOW seconds after the cure line (trigger "Recklessness Cured"
-- stamps ataxiaTemp.recklessCuredAt), at critical health by the same two lines the last stand uses
-- (ataxiaBasher_lastStandCritical: escapeAt % or panicHp), a spent retreat does not refuse ONE more
-- ground retreat. Pursued, Prey and the U-turn rule still refuse it. Spent by S._spendExemption.
S.RECKLESS_REVEAL_WINDOW = S.RECKLESS_REVEAL_WINDOW or 6
function S._recklessReveal()
  local at = tonumber(ataxiaTemp and ataxiaTemp.recklessCuredAt)
  if not at then return false, "no recklessness cure seen" end
  local since = now() - at
  if since < 0 or since >= (tonumber(S.RECKLESS_REVEAL_WINDOW) or 6) then
    return false, "the recklessness cure is " .. string.format("%.1f", since) .. "s old"
  end
  if not ataxiaBasher_lastStandCritical then return false, "no critical-health definition loaded" end
  if not ataxiaBasher_lastStandCritical(hpp()) then return false, "health is not critical" end
  return true
end

-- THE NEXT HIT KILLS US (v4.7.514, the oryx death 2026-11-24). An ochre-necked oryx's charge is
-- one attack of two `Health lost:` lines: 1020 + 2502 = 3522 at 10:09:06, and 1328 + 2879 = 4207
-- at 10:09:22, into 4207 health. Between them our health sat below one charge for most of 12 s
-- while the swarm said "NOT leaving: we already left one room -- what is in this one we kill" and
-- the danger path "the only way out is back into the room we just fled". When the biggest single
-- attack taken in THIS room within LETHAL_HIT_MEMORY is at least our health (minus the numbness
-- debt), staying is death on the next one, so the spent retreat does not refuse, and neither does
-- the U-turn rule (the room we fled is not certain death; this one is). Pursued and Prey still
-- refuse: there the retreat takes the killer with us. The record: ataxiaBasher_biggestHitHere
-- (basher/001), fed by trigger "Health Lost By Type". Returns true and the reason, or false and why not.
S.LETHAL_HIT_MEMORY = S.LETHAL_HIT_MEMORY or 30
function S._lethalHit()
  if not ataxiaBasher_biggestHitHere then return false, "no hit record loaded" end
  local big, age = ataxiaBasher_biggestHitHere(tonumber(S.LETHAL_HIT_MEMORY) or 30)
  if not big then return false, age end
  local hp = (ataxiaBasher_safeHp and ataxiaBasher_safeHp())
    or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hp)
  if not hp or hp <= 0 then return false, "health unknown" end
  if big < hp then
    return false, "the biggest hit here (" .. big .. ") is below our health (" .. hp .. ")"
  end
  return true, "one attack here took " .. big .. " (" .. string.format("%.0f", tonumber(age) or 0)
    .. "s ago) and we have " .. hp
end

-- NOTHING WE SWING LANDS (v4.7.514, the same death). Both arms broken: "Both arms broken -- weapon
-- attack refused; battlerage and pet still ride." at 10:09:11.7, and the swarm still answered
-- "what is in this one we kill". The game's refusal line, with both arms still out, is the test
-- (ataxiaBasher_weaponRefused, basher/001), so a class whose attack needs no arms is not forced
-- out. It lifts the spent retreat only: the U-turn rule still asks for 85% and cured.
function S._armsOut()
  if not ataxiaBasher_weaponRefused then return false, "no weapon-refusal reader loaded" end
  return ataxiaBasher_weaponRefused()
end

-- THE PLAYER'S ESCAPE WHILE IT STARTS (S._outLeave): the SAFE door, or { hover = true }. A FILE LOCAL
-- (2026-12-04 review): it lived on `S`, which is saved, and a call that died between its set and its
-- clear left it set -- an exemption from the one-retreat rule and a door of an old room for every later
-- escape. S._outLeave sets it, starts the escape inside one pcall, and clears it on every path.
local outLeaving = nil

-- THE SEASONE PHIAL DISENGAGE WHILE IT STARTS (2026-12-07 review, C2): S.disengagePhial sets it for the
-- length of its one S.disengage call. A file local for the same reason as `outLeaving`. Read only by the
-- escape bound (S._escapeBoundWhy): a phial lock is a truelock, and the bound must not keep us in it.
local phialLeaving = nil

-- Why the spent retreat does not refuse right now, or nil: "reckless", "lethal" or "arms", and a
-- reason. The one reader of the exemptions, so every escape path agrees (_spentRefuses, and through
-- it _retreatBlock, the panic tumble and the tick's ladder gate).
function S._spentExemption()
  -- THE PLAYER'S ESCAPE (2026-12-04, S.playerOut): an order, not an automatic retreat. Set only while it starts.
  if outLeaving then return "player", "the player pressed ESCAPE" end
  -- THE LOCK RETREAT (2026-12-01) carries its own exemption, and only while it asks (S._lockLeaving
  -- is set for the length of its one S.disengage call). First, so it does not use up a reckless one.
  local LL = S._lockLeaving
  if LL then return "lock", LL.why end
  -- THE HIT AND RUN (2026-12-01, S._maybeHitRun) the same way: S._hitRunLeaving is set only while
  -- it starts one cycle, so no other path reads it.
  local HL = S._hitRunLeaving
  if HL then return "hitrun", HL.why end
  if S._recklessReveal() then return "reckless", "recklessness hid our health" end
  -- THE EXEMPTIONS THAT ARE NEVER USED UP GO BEFORE THE ONE THAT IS (2026-12-04 review). "lethal" and
  -- "arms" hold as long as their cause does; "hidden" is good ONCE per episode of hidden health and
  -- S._spendExemption spends it. Asked after them, a lethal hit or both arms out under hidden health
  -- spent the one hidden exemption on a retreat the others carried anyway, and the next retreat, with
  -- the hidden one gone, had nothing left when the lethal hit had aged out.
  local lethal, lwhy = S._lethalHit()
  if lethal then return "lethal", lwhy end
  local arms = S._armsOut()
  if arms then return "arms", "both arms out -- the weapon attack is refused" end
  -- HIDDEN HEALTH (2026-12-04, basher/018). Under Bravado no cure line ever shows our health, so the
  -- reveal above never comes. The maintainer: "we need to be more conservative because we cannot see
  -- our health". An ESTIMATE at critical health lifts the spent retreat ONCE per episode of hidden
  -- health (the v4.7.506 shape, with the estimate in place of the revealed reading). Pursued, Prey and
  -- the U-turn rule still refuse, as for the reveal.
  if ataxia_hiddenHpExemptionReady and ataxiaBasher_lastStandCritical then
    local okH, est = ataxia_hiddenHpExemptionReady()
    if okH and ataxiaBasher_lastStandCritical(hpp()) then
      return "hidden", "health is hidden; the estimate is " .. tostring(est) .. "%"
    end
  end
  return nil
end

-- Does the spent retreat refuse a ground retreat now?
function S._spentRefuses()
  return S._retreatSpent() and S._spentExemption() == nil
end

-- A ground retreat toward `dir` is starting: if it goes on an exemption, say why (and use up the
-- reckless one, which is good once). True when an exemption carried it.
function S._spendExemption(dir)
  local uturn = dir and S._isUTurn(dir) and not S._fitToEscape()
  if uturn then
    local lethal, why = S._lethalHit()
    if not lethal then return false end
    S._decide("retreat anyway", "<indian_red>LETHAL HIT<reset> -- " .. why .. "; going back into the room we fled.")
    return true
  end
  if not S._retreatSpent() then return false end
  local kind, why = S._spentExemption()
  if kind == "hidden" then
    if ataxia_hiddenHpSpendExemption then ataxia_hiddenHpSpendExemption() end
    S._decide("retreat anyway", "<indian_red>HEALTH HIDDEN<reset> -- " .. tostring(why)
      .. "; leaving although we already left one room (once while our health is hidden).")
  elseif kind == "reckless" then
    ataxiaTemp.recklessCuredAt = nil
    S._decide("retreat anyway", "<indian_red>RECKLESSNESS hid our health<reset> -- " .. hpp()
      .. "% now; leaving although we already left one room.")
  elseif kind == "lethal" then
    S._decide("retreat anyway", "<indian_red>LETHAL HIT<reset> -- " .. why .. "; leaving although we already left one room.")
  elseif kind == "arms" then
    S._decide("retreat anyway", "<indian_red>BOTH ARMS OUT<reset> -- the weapon attack is refused, so nothing here dies; "
      .. "leaving although we already left one room.")
  elseif kind == "lock" then
    S._decide("retreat anyway", "<indian_red>LOCK<reset> -- " .. tostring(why)
      .. "; leaving although we already left one room (the lock retreat, user 2026-12-01).")
  elseif kind == "hitrun" then
    S._decide("retreat anyway", "<indian_red>HIT AND RUN<reset> -- " .. tostring(why)
      .. "; stepping out although we already left one room (hit and run, user 2026-12-01).")
  elseif kind == "player" then
    S._decide("retreat anyway", "<indian_red>ESCAPE<reset> -- the player pressed ESCAPE; leaving although we already "
      .. "left one room (a press is the player's order, not an automatic retreat).")
  else
    return false
  end
  return true
end

-- ---------------------------------------------------------------------------
-- THE ESCAPE BOUND: TWO STALLED RETURNS, THEN WE FIGHT (2026-12-07)
-- ---------------------------------------------------------------------------
-- The maintainer's hard limit: "we dont want a situation where we are being so defense that we cannot
-- possibly kill the mob". In a wade the escape ladder left a room, healed, and came back while the
-- target regenerated ("tending his wounds") to full, without end: every way back in gives the one
-- retreat back (S._restoreRetreat: _lockGoBack, _hitRunGoIn, _beginReenter, _outGoBack, both ends of a
-- recovery, the cleared room, Righteous Fire), and outdoors S._retreatBlock answered nil before any
-- latch was read. The pull cycle has MAX_PULLS and the lock retreat LOCK_RETREAT_MAX; this one had none.
--
-- THE MEASURE (S._entryStall). A room an ESCAPE left (S._noteEscape: the ladder's ground escape, the
-- lock retreat and every disengage through S._beginEscape, the Roll Hide panic tumble; the hover in
-- _beginEscape; the Magi kite's step out for health, mnemosyne/018) is judged at the next entry into
-- it, whatever brought us back: the escape's return, a hover's landing, a walk of the sweep. ONE judged
-- entry per escape: the judgement disarms the room. A pull's or a hit and run's step out is NOT an
-- escape (2026-12-07 review, C4): those cycles hit on every visit, have their own bound (MAX_PULLS with
-- S._pullProgress), and a counted visit armed this bound in the 4000+-hit rooms they are built for.
-- The target's id and hp% are compared with the reading when the count last started (the SERIES
-- REFERENCE: the baseline, or the last progress). Not lower by ESCAPE_PROGRESS_MIN is a STALL (regen
-- while we were away counts); lower by that much, the target dead, or another target is progress, and
-- the count starts again from that reading. Measured against the series start, not the previous entry
-- (2026-12-07 review, S2): 80 -> 76 -> 72 is two entries of 4 points each, and a previous-entry
-- comparison called it two stalls; it is 8 points of progress. A cycle that S._pullProgress counts as
-- progress (the hit and run's own comparator) starts the count again too. The first settled reading
-- in a room is its baseline. S._entryWatch (every prompt and tick) notices the entry.
--
-- THE BOUND. At ESCAPE_STALL_MAX (2) stalled returns into one room this ripple, the next escape its
-- fight would start is refused (S._escapeBoundWhy): read by S._retreatBlock BEFORE its outdoor hover
-- answer, and by S._escapeRouteReady / S._routeWhyNot before theirs, so the hover is bounded as well;
-- the Magi kite reads it before it starts and before each step out. We fight in place, as the pull
-- bound and the lock bound do: the escape is refused with its reason, and the basher keeps the room.
-- The reason is STABLE (2026-12-07 review, C3): no live value in it, so the basher's DANGER line,
-- which prints again only when the reason changes, does not print on every round.
--
-- NOT BOUNDED (the exemptions; each is read in S._escapeBoundWhy):
--   * the player's ESCAPE (an order); the lock retreat (S._lockLeaving: it has LOCK_RETREAT_MAX); the
--     Seasone phial disengage (S.disengagePhial: a truelock that one tattoo cannot answer twice);
--   * a lethal hit here or both arms out (the same causes that lift the one-retreat latch, C1);
--   * DYING FAST: the damage watchdog or its memory (S.dyingFastRecent);
--   * NO FLOOR (2026-12-07 review, S1). The Roll Hide panic tumble and the basher's last stand are the
--     survival floor, and they are not bounded. But at or under the escape line (or the panic floor) a
--     refusal is a death when neither can act: no Roll Hide / Terror (or the panic off), and no last
--     stand (Bravado or Rimewrought, a shield breaker here, hits passed our shield here, prone on a bad
--     leg, `bash laststand off`). Then the bound stands down and the old cycle runs: a regen loop is
--     better than a death. Read from the floor's own gates (S._escapeFloorWhyNot), never from
--     ataxiaBasher_lastStandWanted, which asks S._escapeRouteReady back.
-- The returns of the exempt escapes still feed the count.
--
-- SESSION STATE ON ataxiaTemp, not on S: S is ataxia.mnemosyne.swarm, which is saved to disk (see
-- S._hitRun above), and a count of stalled returns is a belief about this ripple's rooms. It is keyed
-- by the ripple too, because the tower reuses room numbers. The limits are FILE LOCALS (2026-12-07
-- review, S6): `S.X = S.X or 2` froze the number on the profile at the first save, and the load's merge
-- puts a saved scalar over the code's, so a later change never reached that player. Nothing reads the
-- S fields any more; the nils run at script load, BEFORE the save is merged (sysLoadEvent), so a save
-- that carried the values may still hold them. They are unread, not dropped.
--
-- A FRESH READING ONLY (2026-12-07 review). Nothing says the game sends gmcp.IRE.Target.Info again when
-- we come back: the prompt then still holds the hp we LEFT the target at, lower than the last entry, and
-- that read as progress -- the bound never fired in the case it is for. So a return is judged only on a
-- Target.Info that came AFTER we arrived (S._noteTargetInfo stamps each one, S._noteRoomArrival each
-- arrival and each landing). Before it the reading is unknown: no stall, no progress, the count stays.
-- After the arrival, not after the settle: the reading the game sends on our return is the one we want,
-- and a target that is not changing sends nothing more until we hit it. The judged value is the one IN
-- that Target.Info (S3): the denizen state is copied from gmcp only on the prompt (ataxia/010_Prompt_
-- Running.lua:104), so on the vitals event it can still hold the value we left the target at.
--
-- A MARGIN (2026-12-07 review, our choice): progress is a target at least ESCAPE_PROGRESS_MIN (5) points
-- lower than the series reference. 5 points is about one of our blows, so a chip that one blow explains
-- (or that the first reading after a hit picks up) is still a stall; two such chips add up to progress.
local ESCAPE_STALL_MAX = 2
local ESCAPE_PROGRESS_MIN = 5
local ENTRY_WAIT = 10 -- seconds a return waits for a fresh reading of its target, then is not judged
S.ESCAPE_STALL_MAX, S.ESCAPE_PROGRESS_MIN, S.ENTRY_WAIT = nil, nil, nil
function S.escapeBoundLimits()
  return { stallMax = ESCAPE_STALL_MAX, progressMin = ESCAPE_PROGRESS_MIN, entryWait = ENTRY_WAIT }
end

-- Each gmcp.IRE.Target.Info the game sends (the handler at the end of this file): when, about whom, and
-- the health it says (nil when it sends none, or "-1": no data).
function S._noteTargetInfo()
  local info = gmcp and gmcp.IRE and gmcp.IRE.Target and gmcp.IRE.Target.Info
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.targetInfoAt = now()
  ataxiaTemp.targetInfoId = info and tonumber(info.id) or nil
  local hp = info and info.hpperc ~= nil and tonumber((tostring(info.hpperc):gsub("%%", ""))) or nil
  ataxiaTemp.targetInfoHp = (hp and hp >= 0) and hp or nil
end

-- Each arrival: a new room number, or the same room left or reached through the air (a hover's takeoff
-- and landing rename the room). From the gmcp.Room handler, and from S._entryWatch as a backstop. The
-- game's room number first: in the gmcp.Room handler it is already the new room, and the map (008's own
-- handler) may not have moved yet -- a late stamp would make the reading the game sent on arrival stale.
function S._noteRoomArrival()
  local num = (gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.num) or (M.map and M.map.current)
  local up = S._gmcpFlying() and true or false
  ataxiaTemp = ataxiaTemp or {}
  local A = ataxiaTemp.roomArrival
  if type(A) ~= "table" or A.num ~= num or A.up ~= up then
    ataxiaTemp.roomArrival = { num = num, up = up, at = now() }
  end
end

-- Did the game send the target's health (`id`) since we arrived in this room? True, or false and why.
function S._readingFresh(id)
  local A = ataxiaTemp and ataxiaTemp.roomArrival
  local at = tonumber(ataxiaTemp and ataxiaTemp.targetInfoAt)
  if not (type(A) == "table" and tonumber(A.at)) then return false, "no arrival noted" end
  if not at or at < A.at then return false, "no fresh reading of the target since we came back" end
  -- The id must match (triggers review E2): a Target.Info with no id that parses is not a reading of ours.
  if ataxiaTemp.targetInfoId ~= id then
    return false, "the last Target.Info since we came back is not about our target (" .. tostring(ataxiaTemp.targetInfoId) .. ")"
  end
  return true
end

-- The state of this ripple: { ripple, rooms = { [room] = { id, hp, at, stalls, armed, away } } }.
function S._escapeBoundState()
  ataxiaTemp = ataxiaTemp or {}
  local ripple = (M.run and tonumber(M.run.ripple)) or 0
  local EB = ataxiaTemp.escapeBound
  if type(EB) ~= "table" or EB.ripple ~= ripple or type(EB.rooms) ~= "table" then
    EB = { ripple = ripple, rooms = {} }
    ataxiaTemp.escapeBound = EB
  end
  return EB
end

local function denizenName(id)
  local here = (ataxia and ataxia.denizensHere) or {}
  return tostring(here[id] or here[tostring(id)] or "the target") .. " (" .. tostring(id) .. ")"
end

local function presentHere(id)
  local here = ataxia and ataxia.denizensHere
  return id ~= nil and here ~= nil and (here[id] ~= nil or here[tostring(id)] ~= nil)
end

-- The target in THIS room and its hp%, or nil, nil and why not. A denizen we left next door, or the old
-- room's list before Char.Items settles, is no reading of this room.
function S._entryReading()
  local id, hp = S._targetHp()
  if not id then return nil, nil, "no target" end
  if not presentHere(id) then return nil, nil, "the target (" .. tostring(id) .. ") is not in this room" end
  if not hp then return nil, nil, "no hp reading for " .. denizenName(id) end
  return id, hp
end

-- An ESCAPE is leaving `room` (S._noteEscape, the hover, the Magi kite's step out for health): the next
-- time we stand in it, the entry is judged, once.
function S._expectReturn(room)
  if room == nil then return end
  local EB = S._escapeBoundState()
  local rec = EB.rooms[room] or { stalls = 0 }
  EB.rooms[room] = rec
  rec.armed = true
  -- The target's health as we leave it (S5): a return above it is "it healed while we were away".
  -- In a pcall: this runs inside every escape's start (S._noteEscape), and a fault in a reading for a
  -- message must never stop the escape.
  local okR, id, hp = pcall(S._entryReading)
  if okR then rec.leftId, rec.leftHp = id, hp else rec.leftId, rec.leftHp = nil, nil end
end

-- An escape's retreat record: the pursuit check and the latch (S._noteRetreat), and the escape bound's
-- judged return (S._expectReturn). A pull and a hit and run's step out call S._noteRetreat alone (C4).
function S._noteEscape(from)
  if not from then return end
  S._expectReturn(from)
  S._noteRetreat(from)
end

-- A cycle that S._pullProgress counted as progress (2026-12-07 review, S2): the escape bound's count in
-- `cur` starts again from this reading. The hit and run's comparator is its own; its progress is ours.
function S._escapeBoundProgress(cur, why)
  local EB = ataxiaTemp and ataxiaTemp.escapeBound
  local rec = cur ~= nil and type(EB) == "table" and type(EB.rooms) == "table" and EB.rooms[cur]
  if not rec then return end
  local had = rec.stalls or 0
  rec.stalls = 0
  local id, hp = S._entryReading()
  if id then rec.id, rec.hp, rec.ref, rec.at = id, hp, hp, now() end
  if had > 0 then
    S._why("note", "room " .. tostring(cur) .. ": " .. tostring(why) .. " -- the escape bound counts again from 0 (it had "
      .. had .. ")")
  end
end

-- JUDGE AN ENTRY INTO `cur`. Returns true (a stall), false (progress, another target, or the baseline),
-- or nil (no reading, or `needFresh` and the reading is not fresh: nothing stored, the count stays);
-- then the room's count; then the reason. S._entryWatch asks with `needFresh` for every return, and
-- then judges the health IN the fresh Target.Info (S3), not the prompt's copy of it.
function S._entryStall(cur, needFresh)
  if cur == nil then return nil, 0, "no room" end
  local EB = S._escapeBoundState()
  local rec = EB.rooms[cur]
  local id, hp, why = S._entryReading()
  if not id then return nil, (rec and rec.stalls) or 0, why end
  if needFresh then
    local fresh, fwhy = S._readingFresh(id)
    if not fresh then return nil, (rec and rec.stalls) or 0, fwhy end
    local sent = tonumber(ataxiaTemp.targetInfoHp)
    if sent and ataxiaTemp.targetInfoId == id then hp = sent end
  end
  local max = ESCAPE_STALL_MAX
  if not rec then rec = { stalls = 0 }; EB.rooms[cur] = rec end
  local prevId, prevHp = rec.id, tonumber(rec.hp)
  local ref = tonumber(rec.ref) or prevHp
  rec.id, rec.hp, rec.at = id, hp, now()
  if prevId == nil or prevHp == nil then
    rec.stalls, rec.ref = 0, hp
    return false, 0, "baseline"
  end
  if prevId ~= id then
    local had = rec.stalls or 0
    rec.stalls, rec.ref = 0, hp
    S._why("note", "room " .. tostring(cur) .. ": another target (" .. denizenName(id) .. ", was " .. tostring(prevId)
      .. ") -- no stall; the escape bound counts again from 0" .. (had > 0 and (" (it had " .. had .. ")") or ""))
    return false, 0, "another target"
  end
  if hp <= ref - ESCAPE_PROGRESS_MIN then
    local had = rec.stalls or 0
    rec.stalls, rec.ref = 0, hp
    S._why("note", "room " .. tostring(cur) .. ": " .. denizenName(id) .. " " .. ref .. "% -> " .. hp
      .. "% since the count started -- progress; the escape bound counts again from 0" .. (had > 0 and (" (it had " .. had .. ")") or ""))
    return false, 0, "progress"
  end
  rec.stalls = (rec.stalls or 0) + 1
  -- S5: "it healed" only when the reading rose: above the health we left it at, else the last entry.
  local left = (rec.leftId == id) and tonumber(rec.leftHp) or nil
  rec.rose = hp > (left or prevHp)
  rec.leftId, rec.leftHp = nil, nil
  local trend = rec.rose and "it healed while we were away" or "no progress since we came back"
  local line = "room " .. tostring(cur) .. ": " .. denizenName(id) .. " is at " .. hp .. "% (" .. ref
    .. "% when the count started" .. ((prevHp ~= ref) and (", " .. prevHp .. "% at the last entry") or "") .. ")"
  if rec.stalls >= max then
    S._decide("hold", "<indian_red>ESCAPE BOUND<reset> -- back in " .. line .. ", " .. rec.stalls
      .. " stalled returns this ripple (the limit is " .. max .. "): " .. trend .. ", so the next escape "
      .. "from this room fights here instead.", "escape")
  else
    S._decide("stall", "<grey>stalled return " .. rec.stalls .. "/" .. max .. "<reset> -- " .. line
      .. "; " .. trend .. ".")
  end
  return true, rec.stalls, "stall"
end

-- EVERY PROMPT AND TICK (S.onVitals, S.onTick): note where we are, mark the rooms we are away from, and
-- judge a return once we stand in the room settled and on the ground. A judged return (or one not
-- judged for ENTRY_WAIT) disarms the room: one judgement per escape (C4). In the room with nothing to
-- judge, it takes the baseline, and a different target there (the old one died, or the basher took
-- another) starts a new count.
function S._entryWatch()
  local cur = M.map and M.map.current
  if cur == nil then return end
  S._noteRoomArrival() -- the backstop: the gmcp.Room handler notes it first
  local EB = S._escapeBoundState()
  local t = now()
  local up = S._gmcpFlying() or (S.state == "recovering" and not S.recoverGround)
  if EB.curRoom ~= cur or up then EB.curRoom, EB.curSince = cur, t end
  for room, r in pairs(EB.rooms) do
    if r.armed and (room ~= cur or up) then r.away = true end
  end
  if up then return end -- in the air: the landing is the entry
  if (t - (tonumber(EB.curSince) or t)) < (tonumber(S.ARRIVE_SETTLE) or 1.5) then return end -- not settled
  local rec = EB.rooms[cur]
  if rec and rec.armed and rec.away then
    local id, _, why = S._entryReading()
    local judged
    if id then judged, _, why = S._entryStall(cur, true) end -- a fresh reading only (2026-12-07 review)
    if judged ~= nil then
      rec.away, rec.armed = false, false
    elseif not (M._roomHasDenizens and M._roomHasDenizens()) then
      rec.away, rec.armed = false, false
      local had = rec.stalls or 0
      rec.id, rec.hp, rec.ref, rec.stalls = nil, nil, nil, 0
      S._why("note", "back in room " .. tostring(cur) .. ": no denizen here -- the target is gone; the escape bound counts "
        .. "again from 0" .. (had > 0 and (" (it had " .. had .. ")") or ""))
    elseif (t - EB.curSince) > ENTRY_WAIT then
      rec.away, rec.armed = false, false
      S._why("hold", "back in room " .. tostring(cur) .. ": " .. tostring(why) .. " for " .. ENTRY_WAIT
        .. " s -- this return is not judged", "stall check")
    end
    return
  end
  local id, hp = S._entryReading()
  if not id then return end
  if not rec or rec.id == nil then
    S._entryStall(cur) -- the baseline
  elseif rec.id ~= id then
    local had = rec.stalls or 0
    rec.id, rec.hp, rec.ref, rec.at, rec.stalls = id, hp, hp, t, 0
    if had > 0 then
      S._why("note", "room " .. tostring(cur) .. ": the target is now " .. denizenName(id) .. " -- the escape bound counts "
        .. "again from 0 (it had " .. had .. ")")
    end
  end
end

-- CAN A SURVIVAL FLOOR CATCH US HERE (2026-12-07 review, S1)? Nil when one can: the Roll Hide / Terror
-- panic tumble (the panic on), or the basher's last stand. Else the reason neither can. The floor's OWN
-- gates, read directly: never ataxiaBasher_lastStandWanted, which asks S._escapeRouteReady, which asks
-- the bound (a loop). Side-effect-free, except that ataxiaBasher_shieldPassHere forgets the room of an
-- old pass when we stand elsewhere (its own rule).
function S._escapeFloorWhyNot()
  if S._cfg().panic ~= false and S._shedsPursuers() then return nil end
  if not ataxiaBasher then return "no basher loaded" end
  if ataxiaBasher.lastStand == false then return "the last stand is off (bash laststand on)" end
  if not ataxiaBasher_lastStandCritical then return "no last stand loaded" end
  if ataxiaBasher_bravado and ataxiaBasher_bravado() then return "Bravado: no shield" end
  if ataxiaBasher_tattoosDead and ataxiaBasher_tattoosDead() then return "Rimewrought: no tattoos, no shield" end
  if ataxiaBasher_recklessRage and ataxiaBasher_recklessRage() then return "Reckless Rage: no shield" end
  local breaker = ataxiaBasher_shieldBreakerHere and ataxiaBasher_shieldBreakerHere()
  if breaker then return tostring(breaker) .. " breaks shields" end
  if ataxiaBasher_shieldPassHere and ataxiaBasher_shieldPassHere() then return "hits passed our shield in this room" end
  local legs = ataxiaBasher_proneNoShield and ataxiaBasher_proneNoShield()
  if legs then return legs end
  return nil
end

-- At or under the escape line, or raw health at the panic floor: the moment a floor must act. The last
-- stand's own definition when it is loaded (basher/001), so the bound stands down where a stand would start.
local function boundCritical()
  local hp = hppFresh()
  if ataxiaBasher_lastStandCritical then return ataxiaBasher_lastStandCritical(hp) end
  return hp <= S.escapeLine()
end

-- Why the fight in this room may not start another escape, or nil. Side-effect-free (S._retreatBlock's
-- rule). Nil, and so no refusal, when: fewer than ESCAPE_STALL_MAX stalled returns here this ripple; the
-- target counted is no longer our target here; or an exemption holds (the header above: the player's
-- ESCAPE, the lock retreat, the phial disengage, a lethal hit, both arms out, dying fast, no floor).
-- The text has no live value in it (C3): the same bound gives the same reason on every round.
function S._escapeBoundWhy()
  if outLeaving or phialLeaving or S._lockLeaving then return nil end
  local cur = M.map and M.map.current
  local EB = ataxiaTemp and ataxiaTemp.escapeBound
  if cur == nil or type(EB) ~= "table" or type(EB.rooms) ~= "table" then return nil end
  if EB.ripple ~= ((M.run and tonumber(M.run.ripple)) or 0) then return nil end
  local rec = EB.rooms[cur]
  local max = ESCAPE_STALL_MAX
  if not rec or (rec.stalls or 0) < max then return nil end
  if tonumber(target) ~= rec.id or not presentHere(rec.id) then return nil end
  if S._lethalHit() then return nil end -- C1: the latch's exemptions (S._spentExemption)
  if S._armsOut() then return nil end
  if (ataxiaBasher_isDamageRateExtreme and ataxiaBasher_isDamageRateExtreme()) or S.dyingFastRecent() then return nil end
  if boundCritical() and S._escapeFloorWhyNot() then return nil end -- S1: nothing would catch us
  local ref = tonumber(rec.ref) or tonumber(rec.hp)
  return rec.stalls .. " stalled returns into room " .. tostring(cur) .. " this ripple: " .. denizenName(rec.id)
    .. " was at " .. tostring(rec.hp) .. "% when we came back (" .. tostring(ref) .. "% when the count started) -- "
    .. (rec.rose and "it healed while we were away" or "no progress since we came back")
    .. ", so we fight it here (the limit is " .. max .. ")"
end

-- ---------------------------------------------------------------------------
-- THE LOCK RETREAT: LEAVE BEFORE THE LOCK CLOSES, HEAL, GO BACK IN (2026-12-01)
-- ---------------------------------------------------------------------------
-- User, 2026-12-01: "Please try and leave the room when getting close to hard lock and true lock
-- (before this). Heal up and then go back in." The log: Dyissan archers in the tower; the prompt read
-- `Locks: PRE-LOCK 2/3` (asthma, slickness) at 91% health for 1.5 s, then `Locks: soft, hard` when
-- the next volley gave anorexia, and the swarm said "cannot leave this room -- we already left one
-- room -- what is in this one we kill". Health never fell: no HP-gated path can see a lock coming.
--
-- WHEN. Our own lock stage (`ataxia_lockStage`, can(x)/003, the same tests as the prompt's `Locks:`
-- labels): 1 = two of asthma / slickness (or bloodfire) / anorexia ("PRE-LOCK 2/3"), 2 soft, 3 hard,
-- 4 true. At 1 or above, with a denizen here and the swarm idle, S.onVitals asks S._maybeLockRetreat.
--
-- HOW. Through S.disengage, the tactical "get out now" built for locks (v4.7.215): the validated back
-- route (a pull: funnel, then the re-entry gate), or else a door into a room we cleared (rank 1, never
-- unexplored, never lava). Everything the disengage refuses still refuses: bound, a queued last-stand
-- shield, followed, Prey, the U-turn, no route. Only the one-retreat latch (v4.7.482) is lifted, as an
-- exemption of the lock retreat's own (S._lockLeaving, read first by S._spentExemption).
--
-- THE WAY BACK. S._lockReturn remembers the room we left. When the recovery that follows ends at
-- returnAt (85%) and cured, or the landing room is empty and we are already fit, S._lockGoBack walks
-- back in through the door to that room (state "reenter"). A pull's own re-entry also counts.
--
-- THE BOUND (so it cannot loop): at most LOCK_RETREAT_MAX (2) landed lock retreats out of one room per
-- ripple (S._lockRetreats, cleared by S.onRipple); none out of the landing room before we have gone
-- back (that room is fought, the v4.7.482 rule); a lost move spends nothing. Each refusal says why.
S.LOCK_RETREAT_MAX = S.LOCK_RETREAT_MAX or 2
S.LOCK_RETURN_MAX = S.LOCK_RETURN_MAX or 120 -- seconds the way back is remembered
S._lockRetreats = S._lockRetreats or {}
local LOCK_STAGE_NAMES = { "PRE-LOCK 2/3", "SOFT LOCK", "HARD LOCK", "TRUE LOCK" }

-- Our lock stage (0..4) and its label, from can(x)/003. 0 when that file is not loaded.
function S._lockStage()
  if type(ataxia_lockStage) ~= "function" then return 0 end
  local ok, st = pcall(ataxia_lockStage)
  st = ok and tonumber(st) or 0
  if st <= 0 then return 0 end
  local comps = (type(ataxia_lockComponents) == "function" and ataxia_lockComponents()) or {}
  return st, (LOCK_STAGE_NAMES[st] or "LOCK") .. " (" .. table.concat(comps, " ") .. ")"
end

-- The door of the current room that leads into `dest`, short form, or nil. Walked edges first.
function S._doorTo(dest)
  local MAP = M.map
  local cur = MAP and MAP.current
  local r = cur and MAP.rooms and MAP.rooms[cur]
  if dest == nil or not r then return nil end
  for _, field in ipairs({ "edges", "exits" }) do
    local t = r[field]
    if type(t) == "table" then
      local dirs = {}
      for d, v in pairs(t) do if v == dest then dirs[#dirs + 1] = d end end
      table.sort(dirs)
      for _, d in ipairs(dirs) do
        local long = MAP.normDir and MAP.normDir(d) or d
        if MAP.OFFSETS and MAP.OFFSETS[long] then return MAP.shortDir and MAP.shortDir(long) or d end
      end
    end
  end
  return nil
end

-- Record what the map shows about a lock retreat under way: the landing (counted once, here) and
-- the arrival back in the room we left. Called by S.onVitals, S.onTick and S._maybeLockRetreat.
function S._noteLockTrip()
  local r = S._lockReturn
  if not r then return end
  local cur = M.map and M.map.current
  if (now() - (tonumber(r.at) or 0)) > (tonumber(S.LOCK_RETURN_MAX) or 120) then
    S._lockReturn = nil
    S._why("hold", "the lock retreat's way back is " .. (tonumber(S.LOCK_RETURN_MAX) or 120)
      .. " s old: the sweep goes on from here", "go back in")
    return
  end
  if cur == nil then return end
  if cur ~= r.from and not r.landed then
    r.landed = true
    S._lockRetreats[r.from] = (S._lockRetreats[r.from] or 0) + 1
  elseif cur == r.from and r.landed then
    S._lockReturn = nil
    S._decide("back in", "<green>back in the room we left for the lock<reset> (" .. hpp() .. "%) -- fighting on.")
  end
end

-- THE LOCK RETREAT. True when it started one. Says why it did not, once per 5 s, when we are locking
-- and a denizen is here; silent when there is no lock to leave (that is no refusal).
function S._maybeLockRetreat(hp, quiet)
  S._noteLockTrip()
  -- `quiet`: the HP ladder speaks next on this prompt, so a refusal here is recorded, not echoed
  -- (S._sayOnce keeps one key: two alternating lines would both print on every prompt).
  local say = quiet and function(_, msg, action, refused) S._why(action, msg, refused) end or S._sayOnce
  local stage, label = S._lockStage()
  if stage < 1 then return false end
  if not (M._roomHasDenizens and M._roomHasDenizens()) then return false end -- nothing here to leave
  local head = "<indian_red>" .. label .. "<reset> at " .. tostring(hp or hpp()) .. "%"
  if S.state ~= "idle" then
    S._why("hold", label .. ": no lock retreat while the swarm is " .. tostring(S.state), "lock retreat")
    return false
  end
  local cur = M.map and M.map.current
  local r = S._lockReturn
  if r and r.landed and cur ~= r.from then
    say("lock-landing", head .. " -- NOT leaving: this is where the last lock retreat landed, and "
      .. "what is in this one we kill (going back in needs " .. (tonumber(S._cfg().returnAt) or 85) .. "% and cured).",
      "hold", "lock retreat")
    return false
  end
  local done = (cur ~= nil and S._lockRetreats[cur]) or 0
  local max = tonumber(S.LOCK_RETREAT_MAX) or 2
  if done >= max then
    say("lock-bound", head .. " -- NOT leaving: " .. done .. " lock retreats out of this room this ripple"
      .. " (the limit is " .. max .. "): fighting here, the curing and the lock breakers own it.", "hold", "lock retreat")
    return false
  end
  local why = label .. ", lock retreat " .. (done + 1) .. " of " .. max .. " from this room"
  S._lockLeaving = { why = why }
  local okCall, ok, dwhy = pcall(S.disengage, "LOCK: " .. label)
  S._lockLeaving = nil
  if not okCall then
    say("lock-error", head .. " -- the lock retreat failed: " .. tostring(ok) .. ".", "hold", "lock retreat")
    return false
  end
  if not ok then
    say("lock-no", head .. " -- NOT leaving: " .. tostring(dwhy or "the disengage refused") .. ".",
      "hold", "lock retreat")
    return false
  end
  -- S.disengage answers true for a tumble in the air too (that tumble is ours to wait for): only a
  -- retreat that this call started is a lock retreat with a way back.
  if S.state == "idle" then return true end
  -- OUTDOORS IT HOVERS: the recovery flies up here and lands here, so there is no way back to walk.
  -- It counts at once (a hover never lands in another room), or the bound would never see it.
  if S.state == "recovering" and not S.recoverGround then
    if cur ~= nil then S._lockRetreats[cur] = (S._lockRetreats[cur] or 0) + 1 end
    S._decide("lock retreat", head .. " -- leaving before the lock closes (" .. why .. "): flying up to heal "
      .. "and cure, then landing here.")
    return true
  end
  S._lockReturn = { from = cur, at = now(), label = label }
  S._decide("lock retreat", head .. " -- leaving before the lock closes (" .. why .. "); we heal to "
    .. (tonumber(S._cfg().returnAt) or 85) .. "% and cure, then go back in.")
  return true
end

-- Walk back into the room the lock retreat left, if we are fit and next to it. True when the move
-- went out. Every refusal drops the way back and says why: the sweep then goes on from here.
function S._lockGoBack()
  S._noteLockTrip()
  local r = S._lockReturn
  if not r then return false end
  local MAP = M.map
  local cur = MAP and MAP.current
  if cur == nil or cur == r.from then return false end
  local function drop(why)
    S._lockReturn = nil
    S._decide("hold", "<grey>not going back in after the lock retreat<reset>: " .. why .. " -- the sweep goes on.",
      "go back in")
    return false
  end
  if not S._mayReturn() then
    return drop(hpp() .. "%" .. (S._afflicted() and " and still afflicted" or "") .. S._bleedWords()
      .. " (going back in needs " .. (tonumber(S._cfg().returnAt) or 85) .. "% and cured)")
  end
  local dir = S._doorTo(r.from)
  if not dir then return drop("no known door from here into the room we left") end
  if M.edgeIsLava and M.edgeIsLava(cur, dir) then return drop("the door back is lava") end
  if M.roomIsLava and M.roomIsLava(r.from) then return drop("the room we left is lava") end
  if S.moveLocked() then return false end -- a tumble in the air: the next tick decides
  -- A re-entry move that was lost ("re-entry move lost -- reassessing") is tried once more, no more.
  r.tries = (r.tries or 0) + 1
  if r.tries > 2 then return drop("the move back was lost twice") end
  S.swarmRoom, S.funnelRoom, S.fwdShort = r.from, cur, dir
  S.mode = nil
  S.state = "reenter"
  S._restoreRetreat() -- going back in, fit, is a new engagement with its own retreat (as _beginReenter)
  S._tacticalGo(dir, "<green>healed after the lock retreat<reset> (" .. hpp() .. "%, cured) -- going back in")
  return true
end

-- ---------------------------------------------------------------------------
-- HIT AND RUN WHERE THE DENIZENS HIT HARD (2026-12-01)
-- ---------------------------------------------------------------------------
-- User, 2026-12-01: "Starting around level 30 (wades), the denizens start hitting very hard depending
-- on your boons, when we see that it is better to do hit and run tactics. Hit, run, heal quickly, go
-- back in hit, run, heal. Time for one sip and go back in." And the bar: "I mean 4K a hit here", on a
-- lesser fire elemental's flare that printed `Health lost: 2364 (fire).` and `Health lost: 2631
-- (asphyxiation).` (4995, one attack) and left us at 4263 health.
--
-- WHEN. From wade `swarm.hitRunFrom` (30), in a room where one attack in the last HIT_RUN_MEMORY
-- seconds took `swarm.hitRunHit` (4000) health or more. "Depending on your boons": the wade alone does
-- not decide, the damage we take does. One attack is the sum of its `Health lost:` lines
-- (ataxiaBasher_biggestHitHere, basher/001: lines within 0.25 s in one room are one attack), the
-- record the lethal-hit rule (v4.7.514) and the Magi stands already read. Absolute health, not a
-- percentage: the user named a number.
--
-- THE CYCLE is the swarm's own pull, with a quicker way back:
--   hit      the next attack round carries the step out (S.decorate), exactly as a pull;
--   run      into the room we came from, which the sweep cleared (rank 1: never unexplored, never
--            lava, never the room we just fled);
--   heal     in the funnel room: one health sip ("The elixir heals and soothes you.", stamped
--            ataxiaTemp.healthSipAt by balances/002), or one Hot Springs heal (hotSpringsHealAt,
--            magi_offense_tracking/033), or one sip clock (HIT_RUN_SIP_CLOCK) with neither;
--   back in  when, besides that one heal, no attack of the last HIT_RUN_MEMORY s is as big as our
--            health (one blow in there must not kill), no lock is forming, and health is above the
--            escape line and the panic floor. Not the 85%-and-cured bar of the ordinary re-entry.
-- Back in, the assess starts the next cycle while the hits stay hard.
--
-- LEAVE FIRST, NO HIT, when the next blow kills (S._lethalHit) or we are dying fast and have not
-- left since (S.dyingFastRecent): the user's rule of v4.7.545, "if we are dying fast, we should leave,
-- heal up and then stormhammer once and run out of the room again".
--
-- WHAT ENDS IT: the room clear; the hits no longer hard (none that big in HIT_RUN_MEMORY s); the
-- escape line or the panic floor (the ladder, the panic and the last stand own those); a lock forming
-- (the lock retreat owns it); followers (the funnel fights them, as a pull's); MAX_PULLS cycles with
-- no progress (the pull budget: no kill, no chip on the target), then the room is fought in place;
-- no heal and safe way back within HIT_RUN_WAIT_MAX s next door (the ordinary re-entry decides).
--
-- The one-retreat latch (v4.7.482) does not refuse it: an exemption of its own kind, "hitrun", read
-- only while one cycle starts (S._hitRunLeaving), as the lock retreat's. Each cycle's re-entry gives
-- the retreat back, as every re-entry does.
S.HIT_RUN_MEMORY = S.HIT_RUN_MEMORY or 30      -- seconds an attack that big keeps the cycle going (the lethal window)
S.HIT_RUN_SIP_CLOCK = S.HIT_RUN_SIP_CLOCK or 4.4 -- one sip clock with no sip seen: ALL LOGS median (kb/mechanics/foundations.md)
S.HIT_RUN_WAIT_MAX = S.HIT_RUN_WAIT_MAX or 12   -- seconds next door for one heal and a safe way back; then the ordinary re-entry
-- BRAVADO HAS NO HIT RECORD (the death of 2026-12-04, wade 45, Celepharn). Reckless, the game prints
-- no `Health lost:` line and the prompt reads 100% (kb/afflictions/README.md), so the bar above is
-- never met, and the dying-fast and escape-line checks are blind too. Three lives were spent fighting
-- one boss in place, each dead 14-21 s after it went in. Under Bravado, BRAVADO_CLOCK seconds of
-- fighting in this room (the explorer's stamp, M.explore.fightingAt) stand for the bar. While the
-- swarm holds the room next door its tick is the swarm's and the stamp stays, so every later visit is
-- one cycle, as a hard hitter's; the cycle ends as any other (room clear, MAX_PULLS with no progress).
-- A file local, not S.BRAVADO_CLOCK: S is saved, and the first save would freeze the number on the profile (see
-- HIT_RUN_RATE_WINDOW below).
local BRAVADO_CLOCK = 10

-- Does the rule apply to this room? Side-effect-free. True, the biggest attack here, the bar and,
-- under Bravado with no hit that big, the reason; or false and why (context, not a refusal: off,
-- below the wade, nobody here, no hit that big).
function S._hitRunApplies()
  local s = S._cfg()
  if s.hitRun == false then return false, "hit and run is off (mnem swarm hitrun on)" end
  local ripple = (M.run and tonumber(M.run.ripple)) or 0
  local from = tonumber(s.hitRunFrom) or 30
  if ripple < from then return false, "wade " .. ripple .. " is below " .. from end
  if not (M._roomHasDenizens and M._roomHasDenizens()) then return false, "no denizen here" end
  local big = ataxiaBasher_biggestHitHere and tonumber((ataxiaBasher_biggestHitHere(tonumber(S.HIT_RUN_MEMORY) or 30)))
  local bar = tonumber(s.hitRunHit) or 4000
  if mnemBravado and not (big and big >= bar) then
    local E, cur = M.explore, M.map and M.map.current
    local since = E and cur ~= nil and E.fightingRoom == cur and tonumber(E.fightingAt)
    local clockS = BRAVADO_CLOCK
    if since and now() - since >= clockS then
      return true, big, bar, "Bravado: health unknown, " .. math.floor(now() - since) .. "s in the room"
    end
  end
  if not ataxiaBasher_biggestHitHere then return false, "no hit record loaded" end
  if not big then return false, "no hit taken here in " .. (tonumber(S.HIT_RUN_MEMORY) or 30) .. " s" end
  if big < bar then return false, "the biggest attack here took " .. big .. " (the bar is " .. bar .. ")" end
  return true, big, bar
end

-- The escape line or the panic floor: the ladder, the panic and the last stand own that health.
function S._hitRunLadderWhy(hp)
  hp = tonumber(hp) or hpp()
  local line = S.escapeLine()
  if hp <= line then return "health " .. hp .. "% is at the escape line " .. line .. "%: the escape ladder owns it" end
  local floor = S.panicFloor()
  local raw = (ataxia_effHp and ataxia_effHp()) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hp)
  if floor > 0 and raw and raw > 0 and raw <= floor then
    return "health " .. raw .. " is at the panic floor " .. floor .. ": the escape ladder owns it"
  end
  return nil
end

-- Why no cycle may start now, or nil. The second value is true when another path says it already
-- (the ladder, the running tactic, the lock retreat, the kite, the reflection stand): recorded only.
-- `outFirst`: this cycle leaves with no hit (no new icewall then, so Maklak's Promise sheds nobody).
function S._hitRunRefusal(hp, outFirst)
  local ladder = S._hitRunLadderWhy(hp)
  if ladder then return ladder, true end
  if S.state ~= "idle" then return "the swarm is " .. tostring(S.state), true end
  if M.roomLava and M.roomLava() then return "standing in lava: the lava escape owns the move" end
  local stage, label = S._lockStage()
  if stage >= 1 then return label .. ": the lock retreat decides", true end
  local K = M.magiKite
  if K and K.active and K.active() then return "the Magi kite owns the room", true end
  if ataxiaBasher_magiReflectActive and ataxiaBasher_magiReflectActive() then
    return "the Magi reflection stand holds the room", true
  end
  local stand = S._standOwnsMove()
  if stand then return stand end
  -- Only a live stand (the same reader as S._standOwnsMove): the field outlives a death.
  local standOn
  if ataxiaBasher_lastStandLive then
    standOn = ataxiaBasher_lastStandLive()
  else
    standOn = tonumber(ataxiaTemp and ataxiaTemp.lastStandAt)
  end
  if standOn then return "a last stand holds" end
  if S.moveLocked() or S._retreatInFlight() then return "a tumble or a retreat is already on its way", true end
  if S._bound() then return "bound: a step out is refused (the next free prompt decides)" end
  -- FOLLOWERS DO NOT END IT WITH A BOON THAT SHEDS OR BLOCKS THEM (user, 2026-12-01: "Denizens can
  -- follow us out, but if we have specific boons it will work out well. Roll Hide, Maklak's Promise,
  -- etc."). Without one, a swarm that followed a retreat follows this step out too (v4.7.370).
  if S._pursued() and not S._hitRunShedBy(outFirst) then return "the swarm follows every retreat -- fighting here" end
  if S._preyTracks() and not S._hitRunShedBy(outFirst) then -- Maklak's wall holds them (v4.7.581)
    return "Prey -- every denizen tracks a step out, so we fight here"
  end
  local cur = M.map and M.map.current
  if cur and S.noTactics[cur] then
    return "no tactics in this room (no valid way back, or " .. MAX_PULLS .. " cycles made no progress)", true
  end
  return nil
end

-- START ONE CYCLE, if the rule applies. True when it started (a pull whose round carries the hit, or a
-- step out with no hit). Every refusal is said once per S.SAY_EVERY and recorded (`hold`, "hit and
-- run"); the context answers of S._hitRunApplies are not refusals and say nothing.
-- opts.alarm: the damage watchdog fires now (the caller's DYING FAST): out first, no hit.
function S._maybeHitRun(hp, opts)
  opts = opts or {}
  if not S._enabled() then return false end
  if M.explore and M.explore.moving then return false end -- a move of the sweep is landing
  if M._navRefusal and M._navRefusal() then return false end -- the boon screen: start nothing
  local applies, why, big, bar = S._hitRunWhy() -- 2026-12-04: the big hit, the room rate, or the player's press
  if not applies then return false end
  hp = tonumber(hp) or hpp()
  local head = "<indian_red>HIT AND RUN<reset> -- " .. why .. ", " .. hp .. "%"
  local function no(key, why)
    S._sayOnce("hitrun-" .. key, head .. " -- NOT stepping out: " .. why .. ".", "hold", "hit and run")
    return false
  end
  local lethal, lwhy = S._lethalHit()
  local dying = opts.alarm or S.dyingFastRecent()
  local outFirst = (lethal and ("LETHAL: " .. tostring(lwhy))) or (dying and "DYING FAST") or nil
  local block, quiet = S._hitRunRefusal(hp, outFirst ~= nil)
  if block then
    if quiet then
      S._why("hold", head .. " -- not now: " .. block, "hit and run")
      return false
    end
    return no("block", block)
  end
  local cur = M.map and M.map.current
  local shortBack, longBack, shortFwd = S._backDir()
  if not shortBack then return no("route", "no validated way back into the room we came from (never lava)") end
  local rank = S._exitRank(shortBack)
  if rank ~= 1 then return no("rank", "the way back leads to " .. tostring(S._exitRankLabel(shortBack)) .. ", not a room we cleared") end
  if S._isUTurn(shortBack) and not S._fitToEscape() then
    return no("uturn", "the only way back is into the room we just fled")
  end
  -- THE ONE-RETREAT LATCH (v4.7.482): its own exemption, said (S._spendExemption).
  if S._retreatSpent() then
    S._hitRunLeaving = { why = why }
    local okE, carried = pcall(S._spendExemption, shortBack)
    S._hitRunLeaving = nil
    if not (okE and carried) then return no("spent", "we already left one room -- what is in this one we kill") end
  end
  local n = (M._denizenCount and M._denizenCount()) or 0
  -- The step: the swarm's wall-and-leap for a crowd indoors (its own rule), a leap over a wall that
  -- already stands, else the plain step (S._escapeCmds: Roll Hide, ice and bad legs tumble). Never a
  -- new wall when we leave without a hit: the `point` costs a balance in this room.
  -- MAKLAK'S PROMISE (2026-12-01) walls the door at ANY count, indoors or out: with it the wall
  -- impedes non-boss denizens, so the step out sheds the followers (S._maklakWalls).
  local icy = cur and S.icyRooms and S.icyRooms[cur]
  local walled = cur and S.wallRaised and S.wallRaised[cur]
  local crowdWall = (not outFirst) and S._crowded(n) and S._indoors() and S._icewallOn()
    and not S._shedsPursuers() and not icy
  local maklakWall = (not outFirst) and S._maklakWallable()
  local mode = (walled or crowdWall or maklakWall) and "wall" or "pull"
  S._hitRun = { room = cur, big = big, bar = bar, why = why, at = now(), outFirst = outFirst,
                shedBy = S._hitRunShedBy(outFirst ~= nil) }
  if not S._beginPull(shortBack, longBack, shortFwd, n, mode) then
    S._hitRun = nil
    return false
  end
  if outFirst then S._pullNoSwing(outFirst .. " -- out first, no hit", true) end
  return true
end

-- A DYING-FAST ALARM IN A HIT-AND-RUN ROOM IS THE HIT AND RUN'S (2026-12-01). One attack of 4000 and
-- more trips the damage watchdog on its own at our pool: the rate divides by at least
-- ataxiaBasher_dmgMinSpan (3 s), so 4995 reads 1665 a second, and 9,400 health (OURS, the Tsol'dasi
-- death) lasts 5.6 s at that rate, under the 6 s ataxiaBasher.dangerTTL (basher/001). Left to the
-- ladder, every hard hit is a retreat to 85% and cured: the opposite of "time for one sip". Above the
-- escape line and the panic floor, the cycle takes the alarm: a cycle stepping out keeps stepping out
-- (a hit not yet sent is dropped: out first), and an idle room starts one with no hit. Called by the
-- basher's danger level (basher/001) and by S.onVitals before the ladder. True and why when it owns
-- the alarm; false when the ladder decides as before.
function S.hitRunOwnsAlarm(hp)
  if not S._enabled() then return false end
  hp = tonumber(hp) or hpp()
  if S._hitRunLadderWhy(hp) then return false end
  local cur = M.map and M.map.current
  if S._hitRun and S.state == "pulling" and cur ~= nil and cur == S.swarmRoom then
    if ataxiaTemp.swarmPullDir then
      S._pullNoSwing("<indian_red>DYING FAST<reset> before the hit went -- out first, no hit", true)
      return true, "dying fast before the hit went: out first"
    end
    return true, "the hit and run is already stepping out"
  end
  if S.state ~= "idle" then return false end
  if S._maybeHitRun(hp, { alarm = true }) then return true, "dying fast in a hit-and-run room: out first, one heal, back in" end
  return false
end

-- NEXT DOOR: may we go back in? True and the heal we waited for; or false, why, and whether it is
-- final (the ladder's health: the ordinary re-entry decides at once). Read by S._beginReenter.
function S._hitRunReady()
  local hr = S._hitRun
  if not hr then return false, "no hit and run", true end
  local bleedHold, bleed = false, 0
  if M._bleedHold then bleedHold, bleed = M._bleedHold(S._echo) end -- next door, a quiet room: going back in
  if bleedHold then return false, "clot the bleed first (bleeding " .. bleed .. ")", true end
  local t = now()
  local landed = tonumber(hr.landedAt) or tonumber(S.funnelAt) or t
  local ladder = S._hitRunLadderWhy(hpp())
  if ladder then return false, ladder, true end
  local sip = tonumber(ataxiaTemp and ataxiaTemp.healthSipAt)
  local spring = tonumber(ataxiaTemp and ataxiaTemp.hotSpringsHealAt)
  -- Under Famine our sip heals 20% less: the sip clock used when NO sip is seen is 1.25 x as long
  -- (misc_scripts/022). A sip that was seen still counts as one heal. Only this TIME wait
  -- stretches; the health gates read real health.
  local stretch = ataxia_famineHealStretch and ataxia_famineHealStretch() or 1
  local clockSec = (tonumber(S.HIT_RUN_SIP_CLOCK) or 4.4) * stretch
  local clockUp = (t - landed) >= clockSec
  local healed = (sip and sip >= landed and "one health sip")
    or (spring and spring >= landed and "one Hot Springs heal")
    or (clockUp and ("one sip clock (" .. clockSec .. " s) with no sip"))
  if not healed then return false, "waiting for one heal" end
  -- Not the damage watchdog: next door it only remembers, for its 5 s window, the hit we left
  -- (ataxiaBasher_dmgWindowSec), and the lethal test below reads that same hit for what it means.
  local stage, label = S._lockStage()
  if stage >= 1 then return false, label .. " -- curing first" end
  if ataxiaBasher_biggestHitHere then
    local big = tonumber((ataxiaBasher_biggestHitHere(tonumber(S.HIT_RUN_MEMORY) or 30, true)))
    local hp = (ataxiaBasher_safeHp and ataxiaBasher_safeHp()) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hp)
    if big and hp and big >= hp then
      return false, "one attack in there took " .. big .. " and we have " .. hp .. " (one blow would kill)"
    end
  end
  return true, healed
end

-- ---------------------------------------------------------------------------
-- IN, HIT, OUT: THE WAY BACK IN CARRIES THE HIT AND THE STEP OUT (2026-12-01)
-- ---------------------------------------------------------------------------
-- User, 2026-12-01: "Our hit lands first if you queue it like this, go directional;hit;go back out.
-- However we have to monitor the go back out because we might get paralysed, entangled, etc. So we
-- may have to keep trying to go out."
--
-- THE ENTRY. One free-queue entry by the chain alias (v4.7.515, ataxia_setChainAlias, ataxia/003):
--   setalias lvmove stand/<in>/<hit...>/stand/<out...>      then      queue addclear free lvmove
-- Mudlet splits `;`, so a `;` chain would queue the first command and send the rest at once: the step
-- out would go before the step in (.claude/AGENTS.md, "A `;` chain is NOT one queue entry"). The game
-- runs an alias's pieces in order when the entry fires (balance, equilibrium, not bound): the step in,
-- then the hit on arrival -- before the denizen's first blow, the user's point. The hit takes the
-- balance, so the stand and the step out behind it are refused and HELD by the game until balance
-- returns (kb/mechanics/balance-and-queueing.md, "An off-balance spender inside an alias is refused
-- and then HELD"): hit, then out.
--   <in>   the plain step (the user's "go directional"); a leap (mountjump) over our own wall.
--          A tumble (ice, both legs out) is never followed in one entry: any move after it cancels it
--          (v4.7.243), so then the old way.
--   <hit>  the class's part of the round that carried the last cycle's hit (S.decorate keeps it),
--          only while its target was here when we left and is still the basher's target.
--   <out>  S._escapeCmds(): the pull's own step out (a leap over our wall, Roll Hide's tumble...).
--   `activate bloodshield` NOT in the entry: sent alone just before it when a Blood Maiden charge is
--          ready (basher/001 ataxiaBasher_bloodshieldReady); it costs equilibrium, and the entry waits
--          for that (v4.7.550, S._hitRunSendInHit). It blocks the first blow inside.
-- If <in> fails, <out> goes from HERE: so the door it names from here must lead nowhere, or to a room
-- we cleared (never lava, never unexplored); otherwise the old way.
--
-- NOTHING MAY WIPE IT (.claude/AGENTS.md, "Anything queued that is NOT an attack must hold the
-- dispatcher"): the swarm hold from the send until we land next door (S._enterFunnel clears it),
-- re-armed on arrival, and escape mode in each room. A held command survives `queue addclear`, not
-- CLEARQUEUE ALL (the same kb section).
--
-- KEEP TRYING TO GET OUT: the pull's own machinery, armed on arrival (S._hitRunArrived). The move watch
-- (S._watchMove) re-sends the step out once we can move and it has not gone (MOVE_RESENDS), and says
-- what holds it while we cannot (paralysed, entangled, stunned); the entangle refusal parks it until we
-- are free (S.onMoveRefusedBound, BOUND_PENDING s); the explorer's timeout re-sends it PULL_RETRIES times
-- (S.onMoveFailed). Each re-send is the tactical step (S._tacticalGo: `cq all`, stand, a leap; a tumble
-- on a bad leg, v4.7.513). Then "pull move lost -- reassessing", and the room decides.
--
-- THE OLD WAY (step in alone; the assess inside starts the next cycle) when: no hit was recorded (the
-- last cycle left without one), its target is gone or changed, no attack of the bar in HIT_RUN_MEMORY,
-- the step in is a tumble, the door out from here is not safe, the entry cannot be one alias, or the
-- entry was lost twice. Each says why (decision `hold`, skip "in, hit, out").

-- The denizen ids in this room, as a set.
function S._idsHere()
  local out = {}
  for id in pairs((ataxia and ataxia.denizensHere) or {}) do
    local n = tonumber(id)
    if n then out[n] = true end
  end
  return out
end

-- PROGRESS SINCE THE LAST PULL OR CYCLE (the Putoran-wildcat doctrine, 2026-07-26): fewer denizens, a
-- greater gone, or the same target chipped lower refunds the room's pull budget. True when it did.
function S._pullProgress(cur, n, g)
  local snap = cur and S.entrySnap[cur]
  if not (snap and (S.pulls[cur] or 0) > 0) then return false end
  local id, hp = S._targetHp()
  local chipped = id and hp and snap.id == id and snap.hp and hp < snap.hp
  -- A greater that died or wandered off is progress too, even if a lesser took its place.
  local fewerGreaters = snap.g and g < snap.g
  if n < snap.n or chipped or fewerGreaters then
    S.pulls[cur] = 0
    S._escapeBoundProgress(cur, "the hit and run made progress") -- 2026-12-07 review (S2): its progress is ours
    S._decide("hit-and-run continues", "progress since last pull ("
      .. (n < snap.n and (snap.n .. "->" .. n .. " denizens")
        or (fewerGreaters and (snap.g .. "->" .. g .. " greaters"))
        or ("target " .. snap.hp .. "%->" .. hp .. "%"))
      .. ") -- <green>hit-and-run continues<reset>.")
    return true
  end
  return false
end

local function armSwarmHold()
  ataxiaTemp.swarmHold = true
  if S._holdT then pcall(killTimer, S._holdT) end
  S._holdT = tempTimer(HOLD_TIMEOUT, function()
    S._holdT = nil
    ataxiaTemp.swarmHold = nil -- self-clear: a cq all (death/attacked) can destroy the chain
  end)
end

-- The entry's text, or nil and why not. `jump`: a re-send, which leaps in (a jump clears any wall).
function S._hitRunEntry(jump)
  local hr = S._hitRun
  local MAP = M.map
  local cur = MAP and MAP.current
  local sr = S.swarmRoom
  if not (hr and hr.hit) then return nil, "no hit was recorded" end
  local walledIn = sr and S.wallRaised and S.wallRaised[sr]
  local inCmd
  if (cur and S.icyRooms and S.icyRooms[cur]) or S._legsOut() then
    return nil, "the way in is a tumble (ice or both legs out), and nothing may follow a tumble in one entry"
  elseif walledIn then
    inCmd = ((ataxiaBasher_mountVerb and ataxiaBasher_mountVerb("leap")) or "leap") .. " " .. S.fwdShort
  elseif jump then
    local verb = S.moveVerb(S.fwdShort)
    if verb == "tumble" then return nil, "the way in is a tumble" end
    inCmd = verb .. " " .. S.fwdShort
  else
    inCmd = S.fwdShort
  end
  -- The step out runs from HERE if the step in fails: that door must lead nowhere or somewhere safe.
  local long = MAP and MAP.normDir and MAP.normDir(S.backShort)
  local room = cur and MAP.rooms and MAP.rooms[cur]
  local dest = long and room and ((room.edges and room.edges[long]) or (room.exits and room.exits[long]))
  if dest ~= nil and dest ~= 0 and dest ~= true then
    if (M.edgeIsLava and M.edgeIsLava(cur, S.backShort)) or (M.roomIsLava and M.roomIsLava(dest)) then
      return nil, "if the step in failed, the step out (" .. S.backShort .. ") from here would go into lava"
    end
    if S._exitRank(S.backShort) ~= 1 then
      return nil, "if the step in failed, the step out (" .. S.backShort .. ") from here would go into "
        .. tostring(S._exitRankLabel(S.backShort))
    end
  end
  -- The bloodshield is NOT a piece of the entry (v4.7.550): it costs equilibrium (0.78 s OURS,
  -- kb/raw/live/bloodshield_eq_2026-12-01.txt), so in the alias it held the step in, the hit and the
  -- step out behind it, each refused and re-held. S._hitRunSendInHit sends it alone, next door, just
  -- before the entry; the `free` entry waits for the equilibrium it took.
  local shield = ataxiaBasher_bloodshieldReady and ataxiaBasher_bloodshieldReady() or false
  local outs = S._escapeCmds()
  return "stand;" .. inCmd .. ";" .. hr.hit .. ";stand;" .. table.concat(outs, ";"), shield, inCmd, outs
end

-- Send the entry from next door. True, or false and why not (nothing sent then).
-- THE BLOODSHIELD GOES FIRST, ALONE (v4.7.550): `cq all`, the alias, `activate bloodshield`, then the
-- queue line. The shield runs at once (or, off balance or equilibrium, the game holds it, and a held
-- command runs before a queued alias: kb/mechanics/balance-and-queueing.md, "Held commands run BEFORE
-- the alias"); the `free` entry then waits the 0.78 s for the equilibrium, so the step in, the hit and
-- the step out run as one piece, with the shield already up. UNVERIFIED: that a bloodshield survives
-- the step into the next room (no capture holds one crossing a room; TALISMAN INFO names no end but
-- "the next attack"). The charge is spent by the raise line (trigger highlighting/038).
function S._hitRunSendInHit(jump)
  local text, a, inCmd, outs = S._hitRunEntry(jump)
  if not text then return false, a end
  if not ataxia_setChainAlias then return false, "no chain alias helper loaded (ataxia/003)" end
  if not (M.roomLava and M.roomLava()) then sendNoted("cq all", "the hit and run's way in") end
  local set, why = ataxia_setChainAlias("lvmove", text)
  if not set then return false, "the entry cannot be one alias (" .. tostring(why) .. ")" end
  if a then
    send("activate bloodshield")
    if ataxiaBasher_bloodshieldSent then ataxiaBasher_bloodshieldSent() end
  end
  sendNoted("queue addclear free lvmove", "the hit and run's way in")
  local hr = S._hitRun
  hr.entry = set
  hr.outVerb = legMoveVerb(outs, S.backShort)
  S.escapeOn("hit and run: in, hit, out")
  armSwarmHold()
  if M._tacticalArm then M._tacticalArm(S.fwdShort, HOLD_TIMEOUT) end
  S._watchMove(S.fwdShort, function() S._hitRunResend() end, legMoveVerb({ inCmd }, S.fwdShort), false)
  return true, set, a, inCmd, outs
end

-- The move watch's re-send of a lost entry: a leap in this time; failing that, the old way in.
function S._hitRunResend()
  local hr = S._hitRun
  if not (hr and hr.inHit and not hr.arrivedIn and S.state == "pulling") then return end
  local ok, why = S._hitRunSendInHit(true)
  if ok then return end
  hr.inHit = nil
  S.state = "reenter"
  S._tacticalGo(S.fwdShort, "<grey>in, hit, out could not be re-sent<reset> (" .. tostring(why) .. ") -- going back in")
end

-- NEXT DOOR, READY: go back in with the hit and the step out queued. True when the entry went; false
-- (and why, recorded) for the old way in.
function S._hitRunGoIn()
  local hr = S._hitRun
  if not hr then return false end
  local cur = M.map and M.map.current
  local sr = S.swarmRoom
  local function old(why)
    S._why("hold", "<grey>hit and run: back in without the queued hit<reset> -- " .. why
      .. "; the assess inside decides the next cycle.", "in, hit, out")
    return false
  end
  if not (sr and S.fwdShort and S.backShort and cur ~= nil and cur == S.funnelRoom) then
    return old("no route recorded")
  end
  if not hr.hit then return old("no hit was recorded (the last cycle left without one)") end
  if (tonumber(hr.inHitLost) or 0) >= 2 then return old("the queued entry was lost twice") end
  local tid = hr.hitTarget
  if not (tid and type(hr.seen) == "table" and hr.seen[tid]) then
    return old("the last hit's target (" .. tostring(tid) .. ") was not in the room when we left")
  end
  if tonumber(target) ~= tid then return old("the basher's target changed (" .. tostring(target) .. ")") end
  local still, swhy = S._hitRunStill(sr) -- 2026-12-04: the press and the room rate keep it too
  if not still then return old(swhy) end
  if S._pursued() and not S._hitRunShedBy(false) then return old("the swarm follows every retreat") end
  -- The budget is the pull's: MAX_PULLS cycles with no progress (S._hitRunArrived refunds on progress).
  S.pulls[sr] = (S.pulls[sr] or 0) + 1
  if S.pulls[sr] > MAX_PULLS then
    S.noTactics[sr] = true
    S._hitRun = nil
    S._decide("hold", "<indian_red>" .. MAX_PULLS .. " hit-and-run cycles made no progress<reset> -- back in to fight that room in place.",
      "in, hit, out")
    return false
  end
  S._restoreRetreat() -- going back in is a new engagement with its own retreat (as _beginReenter)
  S.state = "pulling"
  hr.inHit, hr.inHitAt, hr.arrivedIn = true, now(), nil
  local ok, set, shield, inCmd, outs = S._hitRunSendInHit(false)
  if not ok then
    S.pulls[sr] = S.pulls[sr] - 1
    S.state = "funnel"
    hr.inHit = nil
    return old(set)
  end
  S._decide("in, hit, out", "<indian_red>HIT AND RUN<reset> -- in, hit, out as one queue entry: <cyan>" .. tostring(inCmd)
    .. "<reset>, the hit, then <cyan>" .. table.concat(outs or {}, ", ") .. "<reset> when balance returns"
    .. (shield and " (a bloodshield first)" or "") .. " (" .. S.pulls[sr] .. "/" .. MAX_PULLS .. ").")
  return true
end

-- IN THE ROOM: the hit is going, the step out waits for balance (held by the game). Arm the pull's
-- watch and holds for the step out, count the cycle's progress. Called on the room change (the gmcp
-- handler), every prompt (S.onVitals) and every tick: whichever sees it first. True when it was ours.
function S._hitRunArrived()
  local hr = S._hitRun
  if not (hr and hr.inHit and not hr.arrivedIn and S.state == "pulling") then return false end
  local cur = M.map and M.map.current
  if cur == nil or cur ~= S.swarmRoom then return false end
  hr.arrivedIn = now()
  S._noteRetreat(cur) -- the step out is this room's retreat (v4.7.370 pursuit check, v4.7.482 latch)
  local n = (M._denizenCount and M._denizenCount()) or 0
  local g = S._greaterCount()
  S._pullProgress(cur, n, g)
  do
    local id, thp = S._targetHp()
    S.entrySnap[cur] = { n = n, id = id, hp = thp, g = g }
  end
  hr.seen = S._idsHere()
  S.escapeOn() -- this room's escape mode: attacks held until the step out lands
  armSwarmHold()
  if M._tacticalArm then M._tacticalArm(S.backShort, HOLD_TIMEOUT) end
  S._watchMove(S.backShort, function() S._tacticalGo(S.backShort) end, hr.outVerb)
  S._why("hit and run", "in: the queued hit, then the step out " .. tostring(S.backShort)
    .. " (held by the game until balance; watched and re-sent if it does not go)", "in, hit, out")
  return true
end

-- THE ENTRY NEVER TOOK US IN (the explorer's timeout, or HOLD_TIMEOUT with no arrival seen). Next door
-- again: the funnel decides once more (the heal already counted stands). True when it was ours.
function S._hitRunInLost(why)
  local hr = S._hitRun
  if not (hr and hr.inHit and not hr.arrivedIn and S.state == "pulling") then return false end
  hr.inHit = nil
  hr.inHitLost = (tonumber(hr.inHitLost) or 0) + 1
  local sr = S.swarmRoom
  if sr and S.pulls[sr] then S.pulls[sr] = math.max(0, S.pulls[sr] - 1) end -- no cycle happened
  S._clearHold()
  S.escapeOff()
  S._stopMoveWatch("in, hit, out lost")
  S.state = "funnel"
  S._armFunnelTimer(0.5)
  S._decide("hold", "<indian_red>in, hit, out lost<reset> -- " .. tostring(why) .. " (" .. hr.inHitLost
    .. "/2); next door, the way back decides again.", "in, hit, out")
  return true
end

-- ---------------------------------------------------------------------------
-- THE ROOM HITS HARD ALL TOGETHER, AND THE PLAYER'S HIT AND RUN (2026-12-04)
-- ---------------------------------------------------------------------------
-- The maintainer, 2026-12-04, wading deep ripples as a Magi: "another button to put the basher in hit
-- and run tactic mode." And: "Could be automatic too, like oh wow these denizens are all hitting very
-- hard, switch to hit and run tactics for this room."
--
-- THE ROOM RATE. The big-hit rule above needs ONE attack of `hitRunHit` (4000) from wade `hitRunFrom`
-- (30). A room whose denizens each hit for 1,100-1,450 never meets it, however fast they hit: the
-- unbound firestorm elemental of ripple 17 (2026-12-03, <profile>/wades/deaths/2026-12-03_141240.txt) hit about
-- every second and killed us twice; its biggest attack in the last 120 s was 2,486. So a second rule:
-- the denizens' damage to us in THIS room over the last HIT_RUN_RATE_WINDOW (6) seconds, as a share of
-- our maximum health, at `swarm.hitRunRate` (30%) or more, at ANY wade. Once met, the room counts for
-- HIT_RUN_MEMORY (30) s from the last reading over the bar (the cycle steps out, and the 6 s next door
-- must not end it), as the big hit counts for 30 s.
--
-- THE NUMBERS (our wade-death windows, `<profile>/wades/deaths/*.txt`, 6 deaths with `Health lost:`
-- lines, 2026-12-03; OURS): 6 s, because it is the damage watchdog's horizon (basher/001 dangerTTL) and
-- two to four denizen attacks; 30%, because at 35% the second firestorm death is seen only 3.9 s before
-- it and at 30% 2 s after we walked into its room (93 s before it). At 30% the rule fires 53 s before
-- the first firestorm death (39% in 6 s at 80% health), 22 s before the dream horror's first 4000 attack
-- (2026-12-03_194152), and through the last two minutes of the manifested nightmare (2026-12-03_103733),
-- where no attack reached 4000 in the last 120 s. The table: .claude/projects/mnemosyne/07-explorer.md, "The
-- player's HIT AND RUN and the room rate".
--
-- WHOSE DAMAGE. A denizen's only: a room hazard or an affix (Blazing's "The roaring inferno engulfs
-- you", 72,305 in ripple 44) follows us next door, so stepping out does not escape it. A hit counts when
-- the line before it names a denizen of the room (ataxiaBasher_attackLineBefore, the shield-safe
-- ledger's reading), or names none while exactly one denizen is here (the firestorm elemental's "A
-- scorching wind sweeps over you" names nobody). A line seen with NO denizen in the room is a hazard
-- from then on, for the session (S._roomHitSource).
--
-- THE PLAYER'S PRESS (the HIT AND RUN button, `mnem swarm hitrun now`): this room is fought hit and run
-- whatever the big hit, the wade and the rate say (and with the automatic rules off). A second press ends
-- it; leaving the room for good (not the cycle's own step out) or a new ripple ends it. Every other
-- refusal of the cycle (the escape line, a lock forming, Prey, no way back...) still refuses and says why.
-- Session state on ataxiaTemp: mnemRoomHits, mnemEnvLines, mnemRateRooms, mnemHitRunForce.
-- File locals, not `S.X = S.X or ...` (2026-12-04 review: `S` is saved, so the first save froze them on
-- the profile); the nils drop a value an earlier save carried. Read in another file: S.hitRunRateWindow().
local HIT_RUN_RATE_WINDOW = 6
local ROOM_HITS_KEEP = 12 -- seconds of denizen hits kept (twice the window)
S.HIT_RUN_RATE_WINDOW, S.ROOM_HITS_KEEP = nil, nil
function S.hitRunRateWindow() return HIT_RUN_RATE_WINDOW end
-- THE BLAZING INFERNO'S OWN NUMBER (2026-12-04 review). "The roaring inferno engulfs you as you fight to
-- find a way out." (trigger 049; basher/018 ataxia_hiddenHpInferno stamps ataxiaTemp.infernoLineAt) is
-- followed by "Health lost: N (fire)." with nothing between them (kb/raw/live/blind_empty_room_surge_
-- 2026-12-03.txt rows 21-22; kb/raw/live/vampire_death_2026-12-03.txt rows 23 and 25, our own echo
-- between). The line before that row is the inferno's or our echo, and with one denizen here the hit was
-- laid on that denizen: an affix that follows us next door counted toward the room's hit and run. The
-- first fire row within INFERNO_LINK s of the inferno line is the inferno's (basher/018's same rule).
local INFERNO_LINK = 0.5
-- A hit this soon after a gmcp.Room.Info (our move, or a look) teaches no hazard: the room's denizens
-- are not listed yet, so "no denizen here" is not known (2026-12-04 review).
local HAZARD_SETTLE = 1

local function rippleNow() return (M.run and tonumber(M.run.ripple)) or 0 end

-- The hostile denizens here, as mob keys (basher/001 ataxiaBasher_mobKey), our own pets left out.
local function hostileKeysHere()
  local out = {}
  for _, name in pairs((ataxia and ataxia.denizensHere) or {}) do
    local own = ataxiaBasher_isOwnDenizen and ataxiaBasher_isOwnDenizen(name)
    local key = type(name) == "string" and not own
      and ((ataxiaBasher_mobKey and ataxiaBasher_mobKey(name)) or name:lower()) or nil
    if key then out[#out + 1] = key end
  end
  return out
end

-- The hazard lines learned in THIS ripple (2026-12-04 review): a line learned in one ripple was a hazard
-- for the session, so a denizen of a later ripple whose attack line matched it never counted.
local function envLines()
  ataxiaTemp = ataxiaTemp or {}
  local e = ataxiaTemp.mnemEnvLines
  local r = rippleNow()
  if type(e) ~= "table" or e.ripple ~= r or type(e.lines) ~= "table" then
    e = { ripple = r, lines = {} }
    ataxiaTemp.mnemEnvLines = e
  end
  return e.lines
end

-- Whose hit is this? "denizen" and the key (or "the only denizen"), "hazard", or nil and why not counted.
-- `text` is the attack line before the `Health lost:` line (nil when the buffer cannot be read).
function S._roomHitSource(text, nowT)
  ataxiaTemp = ataxiaTemp or {}
  local env = envLines()
  local masked = (type(text) == "string" and text:find("%S")) and text:gsub("%d+", "#"):sub(1, 60) or nil
  local here = hostileKeysHere()
  if #here == 0 then
    local seen = tonumber(ataxiaTemp.mnemRoomInfoAt)
    local since = seen and ((tonumber(nowT) or now()) - seen)
    if since and since >= 0 and since <= HAZARD_SETTLE then
      return nil, string.format("no denizen listed %.1f s after the room's gmcp.Room.Info: the list may not be in yet, so no hazard is learned", since)
    end
    if masked then env[masked] = true end
    return "hazard", "no denizen in the room"
  end
  if masked then
    local low = text:lower()
    for _, key in ipairs(here) do
      if low:find(key, 1, true) then return "denizen", key end
      local tail = key:match("(%a+)$")
      if tail and #tail >= 4 and low:find("%f[%a]" .. tail .. "%f[%A]") then return "denizen", key end
    end
    if env[masked] then return "hazard", "a line seen with no denizen in the room" end
  end
  if #here == 1 then return "denizen", here[1] end
  return nil, #here .. " denizens here and the line before the hit names none of them"
end

-- The share of our maximum health that `pct` would be bar; 0 = the rule is off.
function S._hitRunRateBar()
  local s = S._cfg()
  if s.hitRun == false then return 0 end
  return tonumber(s.hitRunRate) or 30 -- a new key: the `or` default is the whole migration
end

-- One `Health lost:` line (trigger "Health Lost By Type": the amount and the damage type). Records a
-- denizen's hit for this room and, when the room's last 6 s reach the bar, marks the room. Returns the
-- window's sum and its share, or nil and why the hit was not counted. `text` and `nowT` are for tests.
function S.noteRoomHit(amount, dtype, text, nowT)
  amount = tonumber(amount) or 0
  if amount <= 0 then return nil, "no damage" end
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return nil, "not in the tower" end
  local room = M.map and M.map.current
  if room == nil then return nil, "no room on the map" end
  ataxiaTemp = ataxiaTemp or {}
  nowT = tonumber(nowT) or now()
  local il = tonumber(ataxiaTemp.infernoLineAt)
  if il and (dtype == nil or dtype == "fire") and (nowT - il) >= 0 and (nowT - il) <= INFERNO_LINK
     and ataxiaTemp.mnemInfernoTaken ~= il then
    ataxiaTemp.mnemInfernoTaken = il -- one inferno line, one number: a second fire row is a denizen's
    return nil, string.format("the Blazing inferno's tick (its line %.1f s ago): an affix that follows us next door", nowT - il)
  end
  if text == nil and ataxiaBasher_attackLineBefore then text = ataxiaBasher_attackLineBefore() end
  local src, who = S._roomHitSource(text, nowT)
  if src ~= "denizen" then return nil, who end
  -- The Magi kite's record of each denizen's biggest attack (2026-12-04, mnemosyne/018 K.noteBlow): what
  -- these denizens hit for is known before the first cast in their next room.
  if M.magiKite and M.magiKite.noteBlow then pcall(M.magiKite.noteBlow, who, amount, dtype, nowT, text) end
  local list = ataxiaTemp.mnemRoomHits
  if type(list) ~= "table" then list = {}; ataxiaTemp.mnemRoomHits = list end
  list[#list + 1] = { t = nowT, amount = amount, room = room }
  local keep = ROOM_HITS_KEEP
  while #list > 0 and (nowT - list[1].t) > keep do table.remove(list, 1) end
  local W = HIT_RUN_RATE_WINDOW
  local sum = 0
  for _, h in ipairs(list) do
    local age = nowT - h.t
    if h.room == room and age >= 0 and age < W then sum = sum + h.amount end
  end
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local max = tonumber(v and v.maxhp) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.maxhp)
  if not max or max <= 0 then return sum, "maximum health unknown" end
  local pct = math.floor(sum * 100 / max)
  local bar = S._hitRunRateBar()
  if bar > 0 and pct >= bar then
    local rr = ataxiaTemp.mnemRateRooms
    if type(rr) ~= "table" then rr = {}; ataxiaTemp.mnemRateRooms = rr end
    local was = rr[room]
    local fresh = was and was.ripple == rippleNow() and (nowT - was.at) < (tonumber(S.HIT_RUN_MEMORY) or 30)
    rr[room] = { at = nowT, pct = (fresh and was.pct > pct) and was.pct or pct, ripple = rippleNow() }
  end
  return sum, pct
end

-- Does the room rate hold for `room` (default: this room)? True and the sentence, or false and why not.
function S._roomRateHard(room)
  room = room or (M.map and M.map.current)
  local bar = S._hitRunRateBar()
  if bar <= 0 then return false, "the room-rate rule is off (mnem swarm hitrun rate <pct>)" end
  local W = HIT_RUN_RATE_WINDOW
  local rr = ataxiaTemp and ataxiaTemp.mnemRateRooms
  local e = type(rr) == "table" and room ~= nil and rr[room] or nil
  local why
  if not e then
    why = "no " .. W .. " s in this room took " .. bar .. "% of our health"
  elseif e.ripple ~= rippleNow() then
    why = "that room was in another ripple"
  else
    local age = now() - (tonumber(e.at) or 0)
    local mem = tonumber(S.HIT_RUN_MEMORY) or 30
    if age >= 0 and age < mem then
      return true, "this room took " .. tostring(e.pct) .. "% of our health in " .. W .. " s"
    end
    why = "the room's hard " .. W .. " s are " .. string.format("%.0f", age) .. " s old"
  end
  -- HIDDEN HEALTH SAYS SO (2026-12-04 review). Under Bravado the game prints no `Health lost:` line
  -- (kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt: none in the whole log), so this rule reads
  -- nothing, and "no 6 s in this room took 30%" said the room was soft when it could not be measured.
  -- A reading taken before the health was hidden still counts (above).
  if ataxia_healthHidden then
    local okH, hidden = pcall(ataxia_healthHidden)
    if okH and hidden then return false, "health is hidden: the game prints no Health lost lines" end
  end
  return false, why
end

-- The player's press for `room` (default: this room), or nil. Side-effect-free.
function S.hitRunForced(room)
  local f = ataxiaTemp and ataxiaTemp.mnemHitRunForce
  if type(f) ~= "table" or f.ripple ~= rippleNow() then return nil end
  room = room or (M.map and M.map.current)
  if room == nil or room ~= f.room then return nil end
  return "the player pressed HIT AND RUN for this room"
end

-- Ends the press when we left its room for good or the ripple changed, and says so. Every prompt and
-- room change. The cycle's own step out is not leaving: its swarm room is still the pressed room.
function S._hitRunForceCheck()
  local f = ataxiaTemp and ataxiaTemp.mnemHitRunForce
  if type(f) ~= "table" then return end
  local why
  if f.ripple ~= rippleNow() then
    why = "a new ripple"
  else
    local cur = M.map and M.map.current
    local cycling = (S._hitRun and S._hitRun.room == f.room)
      or (S.swarmRoom == f.room and (S.state == "pulling" or S.state == "funnel" or S.state == "reenter"))
    if cur ~= nil and cur ~= f.room and not cycling then why = "we left that room" end
  end
  if not why then return end
  ataxiaTemp.mnemHitRunForce = nil
  S._decide("hold", "<grey>HIT AND RUN (the player's) ends<reset>: " .. why .. ".", "hit and run")
end

-- WHY THIS ROOM IS FOUGHT HIT AND RUN: true and the sentence (the big hit also gives its size and bar),
-- or false and the context. The press first, then the big hit (S._hitRunApplies, unchanged: the
-- basher's bloodshield reads it alone), then the room rate. Side-effect-free.
function S._hitRunWhy()
  local here = M._roomHasDenizens and M._roomHasDenizens()
  local forced = S.hitRunForced()
  if forced then
    if not here then return false, "no denizen here" end
    return true, forced
  end
  local ok, big, bar, bwhy = S._hitRunApplies()
  -- Under Bravado with no hit that big, S._hitRunApplies gives its own reason (the 10 s clock in this room).
  if ok then return true, bwhy or ("one attack here took " .. tostring(big) .. " (bar " .. tostring(bar) .. ")"), big, bar end
  if S._cfg().hitRun == false or not here then return false, big end
  local rate, rwhy = S._roomRateHard()
  if rate then return true, rwhy end
  return false, big
end

-- NEXT DOOR: do the hits in `room` still call for the cycle? Read by S._hitRunGoIn.
function S._hitRunStill(room)
  if S.hitRunForced(room) then return true, "the player's hit and run" end
  local rate, rwhy = S._roomRateHard(room)
  if rate then return true, rwhy end
  local mem = tonumber(S.HIT_RUN_MEMORY) or 30
  local bar = tonumber(S._cfg().hitRunHit) or 4000
  local big = ataxiaBasher_biggestHitHere and tonumber((ataxiaBasher_biggestHitHere(mem, true)))
  if big and big >= bar then return true, "an attack of " .. big end
  -- Bravado hides every hit (no `Health lost:` line), so "no longer hard" cannot be read: the room that the explorer fought
  -- in stays a cycle (the death of 2026-12-04, wade 45). MAX_PULLS with no progress still ends it.
  if mnemBravado and M.explore and M.explore.fightingRoom == room then return true, "Bravado: health unknown" end
  return false, "no attack of " .. bar .. " or more in " .. mem .. " s: the hits are no longer hard"
end

-- THE HIT AND RUN BUTTON (and `mnem swarm hitrun now`). True when the press is on after it.
function S.hitRunToggle()
  ataxiaTemp = ataxiaTemp or {}
  if type(ataxiaTemp.mnemHitRunForce) == "table" then
    ataxiaTemp.mnemHitRunForce = nil
    S._decide("hold", "<grey>HIT AND RUN (the player's) OFF<reset> -- the automatic rules decide from the next step.",
      "hit and run")
    return false
  end
  local function no(why)
    S._decide("hold", "<grey>HIT AND RUN not started<reset>: " .. tostring(why) .. ".", "hit and run")
    return false
  end
  if not S._enabled() then return no(S._enabledWhyNot() or "swarm tactics are not enabled") end
  local cur = M.map and M.map.current
  if cur == nil then return no("no room on the map yet") end
  if not (M._roomHasDenizens and M._roomHasDenizens()) then return no("no denizen here: nothing to hit and run") end
  ataxiaTemp.mnemHitRunForce = { room = cur, ripple = rippleNow(), at = now() }
  S._decide("hit and run", "<indian_red>HIT AND RUN<reset> -- the player pressed it: this room is fought hit and run "
    .. "(hit, step out, one heal, back in) until we leave it. Press again to end it.")
  if S.state ~= "idle" then
    S._echo("<grey>the swarm is " .. tostring(S.state) .. ": the first cycle starts when that is over.")
    return true
  end
  local hp = hpp()
  S._said = nil -- the press gets its refusal said now, not throttled behind an older line
  if S._maybeHitRun(hp) then return true end
  local block = S._hitRunRefusal(hp)
  if block then
    S._echo("<grey>HIT AND RUN waits<reset>: " .. tostring(block) .. " -- it starts when that clears, while we stay here.")
  elseif M.explore and M.explore.moving then
    S._echo("<grey>HIT AND RUN waits<reset>: a move is landing -- the next prompt decides.")
  end
  return true
end

-- A retreat that never left must not read as a landing if the sweep walks on later.
function S._forgetUnlandedRetreat()
  S._noteLanding() -- v4.7.483
  if S._retreat and not S._retreat.landedAt then S._retreat = nil end
end

-- Sent, not landed, and young enough to still be waiting on balance in the queue. A panic tumble
-- can wait out most of a 5.5s tumble balance before "You begin to tumble" arms the move lock.
function S._retreatInFlight()
  local r = S._retreat
  if not r or r.landedAt then return false end
  local cur = M.map and M.map.current
  if cur == nil or cur ~= r.from then return false end
  local since = now() - (tonumber(r.at) or 0)
  return since >= 0 and since < (tonumber(S.TUMBLE_ARM) or 8)
end

-- Where does this exit of the current room lead, if the map knows?
local function exitDest(dirShort)
  local MAP = M.map
  local cur = MAP and MAP.current
  local r = cur and MAP.rooms and MAP.rooms[cur]
  local long = dirShort and MAP.normDir and MAP.normDir(dirShort)
  if not (r and long) then return nil end
  local v = (r.edges and r.edges[long]) or (r.exits and r.exits[long])
  if v == nil or v == 0 or v == true then return nil end
  return v
end

local function legEscapeWalled(dir)
  local map = M.map
  local long = map and map.normDir and map.normDir(dir) or dir
  local wall = map and map.current and S.wallRaised and S.wallRaised[map.current]
  if wall == true or wall == long or wall == dir then return true, "our icewall blocks this door" end
  local dest = exitDest(dir)
  local opposite = map and map.OPPOSITE and map.OPPOSITE[long]
  local other = dest and S.wallRaised and S.wallRaised[dest]
  if other and (other == true or (opposite and (other == opposite
      or (map.normDir and map.normDir(other) == opposite)))) then
    return true, "our icewall blocks the destination's door"
  end
  return false, "no own icewall on this edge"
end

local function legEscapeWhyNot(w)
  if w.escape == false or S.state == "reenter" then return "the refused move is a re-entry, not an escape" end
  local cur = M.map and M.map.current
  if S.swarmRoom and cur ~= S.swarmRoom and (exitDest(w.dir) == S.swarmRoom
      or (cur == S.funnelRoom and w.dir == S.fwdShort)) then
    return "the refused move goes back toward the swarm"
  end
  return nil
end

-- GOING BACK INTO THE ROOM WE JUST FLED (v4.7.370). The death log's disengage, 0.4s after a
-- retreat landed, went straight back through the door we had come in by -- the swarm followed
-- both ways and two groups became one. The user's rule for going back: "if we are cured and
-- roughly 85 percent health we should return" -- and not otherwise.
-- A HEAL BAR THAT HIDDEN HEALTH CANNOT PROVE (2026-12-04). While recklessness hides our health
-- (basher/018), the estimate rests at the sip floor (80%) when no heal line comes: the server is not
-- sipping, so real health is at least its sip line, and no wait can prove more. A bar of 85% or 95%
-- then waited out RECOVER_MAX (60 s) and landed anyway, with no proof at all. While the floor holds,
-- a bar above its line is that line; a line too low to go back in on leaves the bar, and the old wait
-- and cap apply. One owner for that rule: ataxia_hiddenHealBar (basher/018), which 008 also reads.
local function healBar(bar)
  if not ataxia_hiddenHealBar then return bar end
  return tonumber((ataxia_hiddenHealBar(bar))) or bar
end
S._healBar = healBar -- for the tests

-- TWO GATES (review 2026-12-11). S._fitToEscape: returnAt through healBar and cured, NO bleed, no side
-- effect. It answers "may we flee this way / fight on as usual": the U-turn rule of every escape
-- (S._spendExemption, S._maybeHitRun, S._retreatBlock), the kite's mid-fight end, the basher's
-- shield-safe stand. An escape never waits on a bleed. S._mayReturn: the same AND the bleed hold
-- (008 M._bleedHold, stateful: it runs the stall watch), for a decision to GO BACK IN or MOVE ON from
-- a quiet room only (re-entry, the lock and ESCAPE returns, the empty-room and landing recoveries).
function S._fitToEscape()
  local s = S._cfg()
  return hpp() >= healBar(tonumber(s.returnAt) or 85) and not S._afflicted()
end

-- A quiet room only (above). The bleed hold is asked first, so its watch sees every such check.
function S._mayReturn()
  local bleedHold = M._bleedHold and M._bleedHold(S._echo)
  return S._fitToEscape() and not bleedHold
end

-- " and bleeding N" while the bleed hold holds (pure, 008 M._bleeding), for the "not going back in" lines.
function S._bleedWords()
  if not M._bleeding then return "" end
  local bleed, over, released = M._bleeding()
  if over and not released then return " and bleeding " .. bleed end
  return ""
end

-- Healed enough to end a recovery: its target (the return bar for a lock retreat or an ESCAPE, else
-- recoverAt), through healBar, cured by our own tracking, and the shared bleed hold released.
function S._recoverHealed()
  local s = S._cfg()
  local bleedHold = M._bleedHold and M._bleedHold(S._echo)
  return hpp() >= healBar(tonumber(S.recoverTarget) or tonumber(s.recoverAt) or 95)
    and not S._afflicted() and not bleedHold
end

function S._isUTurn(dirShort)
  local f = S._fled
  if not (f and f.room) then return false end
  if (now() - (tonumber(f.at) or 0)) >= (tonumber(S.FLED_MEMORY) or 30) then return false end
  local dest = exitDest(dirShort)
  return dest ~= nil and dest == f.room
end

-- PREY (v4.7.486). The affix: "All denizens are trackers and will chase should you flee." From a
-- death (2026-11-10): both tash'la followed our leap inside 0.6s, into a room whose blood pool
-- (Sanguine Restoration) then healed them twice. A ground retreat cost a balance and two seconds of
-- held attacks and shook no one. Roll Hide and Terror of the Skies shed pursuers, so they still go.
-- The affix name is matched whole: `M.hasAffix` matches a substring.
-- Maklak's Promise cancels it too, but only through OUR wall: S._escapeWall and S._hitRunShedBy answer
-- for one way out, and the callers ask them (v4.7.581, user: "Prey is canceled out by specific boons
-- like roll hide, maklak's promise, etc.").
function S._preyTracks()
  if S._shedsPursuers() then return false end
  return S._preyAffix()
end

-- Does this RIPPLE have the affix, whatever boons we hold? The registry (017) knows, with telemetry on or off. An
-- affix ends with its ripple (M.affixesOver, v4.7.597), so the run's history is no answer here.
function S._preyAffix()
  return M.runHasAffix ~= nil and M.runHasAffix("Prey")
end

-- MAY THIS ESCAPE PUT A MAKLAK WALL BEHIND IT (v4.7.581)? Only through the validated way back: the wall
-- goes on that door (`point <bracers> <back>`) and we leap it, as the hit and run does (S._escapeCmds).
-- A leap is refused on one broken leg, and a tumble does not cross a wall, so a leg out means no.
-- Side-effect-free. True, or false and why not (nil when we do not hold the boon).
function S._escapeWall(dirShort)
  if mnemMaklaksPromise ~= true then return false end
  if not S._maklakWalls() then return false, "a boss walks through the wall" end
  if S._oneLegOut() then return false, "a broken leg cannot leap the wall" end
  local back, long = S._backDir()
  if not back or (dirShort and dirShort ~= back) then return false, "no checked way back to wall" end
  local cur = M.map and M.map.current
  local walled = cur and S.wallRaised and S.wallRaised[cur]
  if walled then
    if walled == true or walled == long then return true end
    return false, "our wall stands on another door"
  end
  if not S._maklakWallable() then return false, "no wall here (ice, or the icewall or its bracers are off)" end
  return true
end

-- A LAST STAND'S SHIELD OWNS THE MOMENT (2026-11-30, the Dyissan death). Once the basher's last stand
-- has queued `touch shield` (basher/001 ataxiaBasher_lastStand, after `cq all`) and the shield is not
-- up yet, no move of ours may start: every one opens with `cq all` (S.reset, the panic, the hover) and
-- deletes the shield, as the panic tumble did at 10:08:28.75. The panic refuses on the same flags
-- (S.panicTumbleReady). Read from the flags only (no call into lastStandHolding: it asks
-- S._escapeRouteReady back, and it ends stands; ataxiaBasher_lastStandLive only reads the flags and
-- the clock); the basher's round ends a stand that is over. Returns the reason or nil.
function S._standOwnsMove()
  local T = ataxiaTemp
  if not (T and T.lastStandAt) then return nil end
  -- Only a live stand (basher/001 ataxiaBasher_lastStandLive, 2026-12-03): the field outlives a death
  -- and a basher switched off, and a stale one held every DIAGNOSE and blocked every retreat.
  if ataxiaBasher_lastStandLive and not ataxiaBasher_lastStandLive() then return nil end
  if ataxia and ataxia.defences and ataxia.defences.shield then return nil end
  return "a last stand's shield is queued and not up: the shield owns this moment"
end

-- Why a GROUND retreat must not start right now, or nil. Side-effect-free, so the callers ask
-- before they tear anything down (the v4.7.314 rule). The hover is not a ground retreat, but a
-- queued last-stand shield blocks it too (its `cq all` would delete the shield).
function S._retreatBlock(dirShort)
  local stand = S._standOwnsMove()
  if stand then return stand end
  -- 2026-12-07: ABOVE the hover's answer, so the bound holds outdoors too (S._escapeBoundWhy).
  local stalled = S._escapeBoundWhy()
  if stalled then return stalled end
  if not S._indoors() and S._canHover(true) then return nil end
  if S._pursued() then return "the swarm follows every retreat -- fighting here" end
  if S._preyTracks() then -- v4.7.486
    local wall, wallNo = S._escapeWall(dirShort) -- v4.7.581
    if not wall then
      return "Prey -- every denizen tracks a retreat, so we fight here"
        .. (wallNo and (" (Maklak's Promise: " .. wallNo .. ")") or "")
    end
  end
  if S._spentRefuses() then return "we already left one room -- what is in this one we kill" end -- v4.7.482
  local dir = dirShort or S._backDir() or S._escapeLastResort()
  if dir and S._isUTurn(dir) and not S._fitToEscape() and not S._lethalHit() then -- v4.7.514
    return "the only way out is back into the room we just fled (going back needs "
      .. (tonumber(S._cfg().returnAt) or 85) .. "% and cured)"
  end
  return nil
end

-- ICE (v4.7.370, user: "With ice, try tumbling instead"). A slip -- mounted or on foot -- proves
-- the room we are standing in is icy (the slip happens as we try to LEAVE, so MAP.current is
-- still that room; the room description is not used, because gmcp and the text can arrive in
-- either order). From then on, for this ripple, a tactical move out of it is a TUMBLE.
S.icyRooms = S.icyRooms or {}
function S.noteIce(room)
  if room == nil then return end
  if not S.icyRooms[room] then
    S.icyRooms[room] = true
    S._echo("<grey>icy room -- tactical moves out of it tumble from now on.")
  end
end

-- ENTANGLED (v4.7.370, user: "retry the command when we are free"). "You are too tangled up to
-- do that." -- the tactical move we queued was refused. The old path waited out the move timeout
-- and re-sent into the same refusal, spending the retries on nothing; the death log lost a pull
-- and later an escape exactly that way. Now the refusal parks the move, and the first prompt on
-- which we are no longer bound re-sends it -- if we are still where it was meant to leave from.
function S.onMoveRefusedBound(why)
  if S._pendingFree then return end -- the rest of the same refused chain (point + leap)
  local cur = M.map and M.map.current
  local dir
  if S.state == "pulling" and cur and cur == S.swarmRoom then dir = S.backShort
  elseif S.state == "reenter" and cur and cur == S.funnelRoom then dir = S.fwdShort end
  if not dir then return end
  S._pendingFree = { dir = dir, room = cur, at = now() }
  if M._disarmMove then M._disarmMove() end -- no timeout-driven re-send into the same refusal
  S._decide("resend move", "<indian_red>move refused -- " .. (why or "entangled") .. "<reset>; re-sending <cyan>" .. dir
    .. "<reset> the moment we can move.")
end

function S._resendWhenFree()
  local p = S._pendingFree
  if not p then return end
  if (now() - (tonumber(p.at) or 0)) > (tonumber(S.BOUND_PENDING) or 12) then
    S._pendingFree = nil
    return
  end
  if S._bound() then return end -- legs do not wait (v4.7.513): _tacticalGo tumbles on bad legs
  S._pendingFree = nil
  local cur = M.map and M.map.current
  if cur ~= p.room then return end -- the move happened some other way
  if S.state ~= "pulling" and S.state ~= "reenter" then return end
  S._tacticalGo(p.dir, "<green>free again<reset> -- re-sending the move")
end

-- OUR OWN WAITING MOVE IS NOT THE WAY WE CAME (v4.7.594, the nascent vampires, 2026-12-03). Every move
-- of ours writes `explore.fromRoom` = the room we stand in when it is SENT (M._tacticalArm), so while a
-- pull waited for balance the way back was gone: 21 of 24 emergencies in seven sessions said "NO
-- VALIDATED ROUTE" with a pull under way, and four of them took an unexplored door. The map knows how we
-- came in (M._inbound, v4.7.262; the lava code always asked it). Not a door that our own wall closes while
-- a leg is out (no leap, and a tumble does not cross a wall): then the last resort picks, as before.
-- Returns back (short), back (long), forward (short), the room behind that door.
function S._backDir()
  local MAP = M.map
  local e = M.explore
  if not (MAP and e and e.fromRoom and e.fromDir and MAP.current) then return nil end
  local from, dir = e.fromRoom, e.fromDir
  local waiting = from == MAP.current
  if waiting then
    if M._inbound then from, dir = M._inbound() else from = nil end
    if from == nil or from == MAP.current then return nil end
  end
  local fwd = MAP.normDir and MAP.normDir(dir)
  local back = fwd and MAP.OPPOSITE and MAP.OPPOSITE[fwd]
  if not back then return nil end
  if not (MAP.OFFSETS and MAP.OFFSETS[back]) then return nil end
  local room = MAP.rooms and MAP.rooms[MAP.current]
  if not (room and room.exits) then return nil end
  -- ADJACENCY IS PROVEN BY THE WALKED EDGE, NOT THE EXIT'S DESTINATION (v4.7.264).
  --
  -- The destination test alone was DEAD UNDER DEAD RECKONING, and had been since v4.7.250:
  -- `e.fromRoom` is then a synthetic string key (`"dr:2,1"`) while every exit destination is
  -- stored as the integer 0 by construction (the ids are inventions, so only the DIRECTION is
  -- kept). `0 == "dr:2,1"` is never true, so `_backDir` returned nil for the whole of a demented
  -- ripple -- silently disabling the PULL, the FUNNEL, the indoor escape and the preferred panic
  -- direction, and leaving only `_panicDir`'s fallback scan. Dementia is a common, INCURABLE
  -- boon in the tower, so this was the normal case, not an edge case.
  --
  -- `room.edges` is the fix and needs no new state: MAP.onRoom writes both halves of a traversal
  -- (`from.edges[dir] = num`, `room.edges[opposite] = from.num`) using whatever key the map is
  -- currently keyed by -- real ids or dead-reckoned cells. It is also STRONGER evidence than the
  -- destination: an edge is only written for a move we actually made, whereas a destination is
  -- gmcp's claim. It additionally rescues the honest-id case where the exit came from the prose
  -- backfill and carries destination 0.
  local proven = (room.exits[back] == from)
    or (room.edges and room.edges[back] == from)
  if not proven then return nil end
  -- NEVER RETREAT INTO LAVA (v4.7.256). The room we came from is normally the safest square on
  -- the grid -- we just cleared it -- but "we walked through it" is not the same fact as "it is
  -- survivable". A death log has the ladder retreating south into boiling lava at 65%, and then
  -- north into it again at 20%: 6,874 unblockable a tick, three times, and dead. Returning nil
  -- drops the escape to its shield-in-place fallback, which is a bad outcome and not a fatal one.
  if M.roomIsLava and M.roomIsLava(from) then return nil end
  if M.edgeIsLava and M.edgeIsLava(MAP.current, back) then return nil end
  if waiting then
    local walled = S.wallRaised and S.wallRaised[MAP.current]
    if (walled == true or walled == back) and S._oneLegOut() then return nil end
  end
  return MAP.shortDir(back), back, MAP.shortDir(fwd), from
end

-- ---------------------------------------------------------------------------
-- Pull lifecycle
-- ---------------------------------------------------------------------------

-- Issue a plain tactical move (no swing) -- the fallback when the decorator is
-- never consumed, and the re-entry step. Rides M._tacticalArm so the explorer's
-- moving guard/timeout apply WITHOUT the condemn-on-failure behavior.
-- WHICH JUMP (v4.7.217). User: "when in bard, we should BACKFLIP (direction) instead of Leap
-- as it is faster balance." Acrobatics BACKFLIP recovers quicker than the chitin-greaves LEAP,
-- and in the tower every tactical move is a retreat we are making because something is going
-- badly -- the balance we get back is the balance we spend curing.
--
-- EXCEPT over a wall. The leaps in this module are not merely movement: the whole point of
-- several of them is to clear our OWN standing icewall, and greaves-LEAP is the ability we
-- have confirmed does that (in both directions -- it is why re-entry needs no melt). Whether
-- BACKFLIP crosses an icewall is NOT confirmed, and the cost of being wrong is not a slow
-- move, it is a silent no-op in the indoor low-HP escape -- the anti-death ladder livelocking
-- at crash HP, which is the exact failure the LEAP was introduced to fix.
--
-- So: backflip when the edge we are crossing has no wall we know about, leap when it does.
-- `wallRaised[room]` already records the walled edge's LONG dir (the panic tumble reads the
-- same field to avoid tumbling into our own ice). Unresolvable wall state falls back to LEAP:
-- the conservative answer is the one that still moves us.
function S.moveVerb(dirShort)
  -- MOUNTED OUTRANKS BOTH (v4.7.345, user: "When mounted, we should use mountjump instead of
  -- LEAP"). From the saddle the game refuses the leap -- "You cannot do that while mounted." --
  -- so the wall reasoning below never gets its chance. MOUNTJUMP is the verb that does cross from
  -- the saddle: "You pull back the reins on your mount and jump off to the north.", over a wall of
  -- stone (our fight log, 2026-12-02 11:06:20).
  --
  -- The BACKFLIP is taken here too, and that is a deliberate default rather than a confirmed
  -- rule: we have never seen it refused from a mount. Mountjump works either way, while a
  -- backflip that turns out to be refused is a silent no-op in the escape -- and the user has
  -- since shown the class of guess this is (v4.7.346: TUMBLE goes through while mounted, which
  -- v4.7.345 had assumed it would not). If the backflip proves fine mounted, the Bard keeps its
  -- faster balance by moving this check below the class branch.
  local mounted = ataxiaBasher_isMounted and ataxiaBasher_isMounted()
  local MAP = M.map
  local walled = S.wallRaised and MAP and MAP.current and S.wallRaised[MAP.current]
  if walled then
    local ws = (type(walled) == "string" and MAP.normDir and MAP.shortDir
      and MAP.shortDir(MAP.normDir(walled))) or nil
    if ws == nil or ws == dirShort then return mounted and "mountjump" or "leap" end
  end
  -- ICE: tumble (v4.7.370, user). Below the wall -- the panic tumble already refuses to tumble
  -- into our own icewall -- and above the mount, because the tumble goes through from the saddle
  -- (user, v4.7.346).
  if MAP and MAP.current and S.icyRooms and S.icyRooms[MAP.current] then return "tumble" end
  -- ONE LEG OUT: tumble (v4.7.448, user). The leap is refused on one broken leg. Same place as the
  -- ice, for the same reasons. Both legs out tumbles too (v4.7.513): the tumble needs no legs.
  if S._oneLegOut() then return "tumble" end
  -- ROLL HIDE UNDER PREY (v4.7.581): the boon sheds trackers when we TUMBLE out. The escape ladder was
  -- allowed to leave because of the boon, and then leapt, which every tracker follows.
  if S._escaping and S.state == "pulling" and dirShort == S.backShort and mnemRollHide == true
     and not S._terrorSheds() and S._preyAffix() then
    return "tumble"
  end
  if mounted then return "mountjump" end
  local class = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  if class == "Bard" then return "backflip" end -- the Bard's own jump: it needs no LEAP
  return S._cfg().leap == false and "tumble" or "leap"
end

function S._tacticalGo(dirShort, why)
  if not (M._tacticalArm and dirShort) then return S.reset("no tactical mover") end
  -- A tumble is mid-flight; a jump now cancels it (v4.7.243).
  if S.moveLocked() then
    if S._whyOn() then S._why("hold", "a tumble is in flight: no new move -> " .. tostring(dirShort), "move") end
    return
  end
  -- Every tactical move -- escape, retry, re-entry -- is a queued line that the next attack's
  -- `queue addclearfull` would wipe (v4.7.243). This is the choke point they all pass through,
  -- so arming here covers the paths that previously armed nothing (`_beginReenter`). Re-entry
  -- is not a retreat, but holding the swing until we have actually ARRIVED is right there too,
  -- and the arrival itself clears the flag.
  S.escapeOn()
  local verb = S.moveVerb(dirShort)
  -- The escape's own wall (v4.7.581, S._beginEscape mode "wall"): wall the door, then leap it. Once the
  -- wall is sent, S.moveVerb answers the leap over it, so a re-send is the leap alone.
  local cmds
  if S._escaping and S.state == "pulling" and S.mode == "wall" and dirShort == S.backShort
     and S.swarmRoom and M.map and M.map.current == S.swarmRoom and not (S.wallRaised and S.wallRaised[S.swarmRoom])
     and not S._oneLegOut() then -- a leg out: S.moveVerb's tumble (v4.7.594)
    cmds = S._escapeCmds()
    verb = cmds[#cmds]:match("^(%S+)") or verb
    if why then why = why .. " <cyan>[Maklak's Promise: the door is walled behind us]<reset>" end
  end
  -- A tumble takes ~4s to land; the default 5s move timeout would call it lost mid-roll. The
  -- tumble's own lifecycle (misc_alerts/003-005 -> S.onTumbleStart/Done/Canceled) owns it.
  M._tacticalArm(dirShort, verb == "tumble" and (tonumber(S.TUMBLE_ARM) or 8) or nil)
  -- JUMP, never walk (review CRITICAL): a tactical retreat can cross our OWN
  -- standing icewall -- the indoor low-HP escape retreats through the walled
  -- funnel edge, where a plain walk silently fails and the anti-death ladder
  -- livelocks at crash HP. A jump clears any wall (ours or an affix's) and is
  -- plain movement when there is none. Eq-gated; the tactical timeout still
  -- hands back to assess if the jump never lands. See S.moveVerb for which one.
  -- TAKE THE BALANCE WITH US (v4.7.314). The move goes on the FREE queue; an attack already
  -- committed by `queue addclearfull freestand` sits on the STANDARD queue. They coexist, and
  -- the attack takes balance FIRST -- so the escape waits a full round for balance it was never
  -- going to get. Setting a hold stops the NEXT round being queued; it cannot retract one the
  -- server already holds, and only another addclearfull or a `cq all` can. The death log has
  -- two full rounds firing after the escape began and the `-> e` landing 1.7s late with no
  -- balance behind it.
  --
  -- TWO PATHS MUST NOT GET THIS FLUSH. Standing in LAVA, the queued escape is the one command
  -- keeping us alive and flushing it is fatal (the same reasoning guards S.reset). And a PULL's
  -- escape RIDES the attack (S.decorate -> S._onPullSent), so flushing would destroy the very
  -- swing carrying the step-out -- a pull never reaches _tacticalGo, so that is satisfied by
  -- construction, but do not merge the two paths later without re-reading this.
  --
  -- ONE QUEUE ENTRY (v4.7.515). `stand;<verb> <dir>` was split by Mudlet: only `stand` was queued
  -- and the jump went out raw, into a refusal the gags deleted (the malagma death, 2026-11-24:
  -- three sends, no answer on screen, slain at 2.35 s into the tumble that finally went). Now the
  -- move is the alias `lvmove` (ataxia_queueChain, ataxia/003), and the watch below re-sends it if
  -- it has not started a second after we could move.
  if not (M.roomLava and M.roomLava()) then sendNoted("cq all", "the tactical move") end
  S._queueMove({ "stand", unpack(cmds or { verb .. " " .. dirShort }) })
  S._noteTumbleSent(verb .. " " .. dirShort)
  S._watchMove(dirShort, function() S._tacticalGo(dirShort) end, verb)
  -- A tumble queued only for a broken leg: the watch drops it if the leg mends first (2026-12-07).
  if verb == "tumble" and S._oneLegOut() and S._moveWatch then S._moveWatch.legTumble = true end
  -- Record it so "You cannot do that while mounted." can re-issue this exact move as a mountjump
  -- (basher/013). A tactical move that is silently refused is the ladder stalling at crash HP.
  -- Not a tumble: it goes through from the saddle, and it is not a jump to recover.
  if verb ~= "tumble" and ataxiaBasher_jumpSent then ataxiaBasher_jumpSent(dirShort, verb) end
  if why then S._decide(verb, why .. " -> <cyan>" .. dirShort .. "<reset>.") end
end

-- The escape that rides the decorated attack, by mode:
--   pull:  "<backdir>"                           -- plain step out
--   wall:  "point <bracers> <LONG back>", "leap <back>" -- raise the icewall on the exit
--          we came through, then LEAP over our own wall (chitin greaves; the manual
--          ragepull alias proves leap-over-own-wall works).
-- DELIVERY (v4.7.515). These used to be appended raw, "<attack>;point ...;leap <back>", and
-- Mudlet splits `;`: the point and the leap went out at once, behind an attack that had just
-- taken the balance, into refusals the gags deleted. The malagma death shows the swing and then
-- no point line and no leap line at all. S.decorate now sets them as the alias `lvmove` (with
-- `stand` first) and appends one raw `queue addclear free lvmove` AFTER the attack: the
-- attack's `queue addclearfull` runs first and cannot wipe it, and the free entry fires at the
-- next balance and equilibrium -- swing, then wall, then leap.
-- The wall PERSISTS across cycles (user-confirmed: LEAP clears our own wall in both
-- directions, so re-entry never melts it) -- follow-up escapes skip the point and go
-- leap-only, which fires a full balance-round sooner (point waits for balance, leap
-- only for eq). If the wall broke/expired the leap-only escape degrades to a plain
-- unwalled pull -- acceptable: denizens walk through icewalls anyway without
-- Maklak's Promise. S.wallRaised[room] tracks it, optimistic at send time; cleared
-- by the end-of-room melt (onTick) and each new ripple.
-- The escape's commands, in order, with no `stand` (callers put it first). Same side effects as
-- always: the wall memory, the jump ledger, the tumble note.
function S._escapeCmds()
  local s = S._cfg()
  -- NO NEW WALL WITH A LEG OUT (v4.7.594). The wall is crossed by a leap, and the game refuses a leap on one
  -- broken leg. 2026-12-03 10:24:12.582: "Both of your legs must be free", "summon an icewall to the south",
  -- "Equilibrium used: 2.45s": our wall closed the checked door, and we took 6.5k more before we were out (that
  -- leg broke after the send, so this would not have saved us there). A walk goes through on one leg.
  if S.mode == "wall" and S._oneLegOut() and not (S.swarmRoom and S.wallRaised and S.wallRaised[S.swarmRoom]) then
    S.mode = "pull"
    S._decide("no wall", "<grey>a leg is out: no wall (a leap over it is refused), the plain way out.")
  end
  if S.mode == "wall" then
    S.wallRaised = S.wallRaised or {}
    if S.swarmRoom and S.wallRaised[S.swarmRoom] then
      -- MOUNTJUMP from the saddle (v4.7.345). Deliberately NOT S.moveVerb: this branch is
      -- crossing a wall we know stands, where leap is the confirmed ability and the backflip is
      -- not -- so on foot the verb must stay exactly what it was.
      local verb = ataxiaBasher_mountVerb and ataxiaBasher_mountVerb("leap") or "leap"
      if ataxiaBasher_jumpSent then ataxiaBasher_jumpSent(S.backShort, verb) end
      return { verb .. " " .. S.backShort }
    end
    if S.swarmRoom then
      -- Remember WHICH edge is walled (the LONG back dir): the panic tumble
      -- avoids it, and the memory only wipes on a genuine ripple boundary.
      -- STILL OPTIMISTIC: we note the wall when we send it. The game's line for it is known since
      -- 2026-12-03 ("You raise your hands dramatically and summon an icewall to the south.", 2.45 s of
      -- equilibrium: kb/mechanics/walls-and-jumps.md), and nothing here reads it yet.
      S.wallRaised[S.swarmRoom] = S.backLong
      S._wallsRipple = (M.run and tonumber(M.run.ripple)) or 0
    end
    local verb = ataxiaBasher_mountVerb and ataxiaBasher_mountVerb("leap") or "leap" -- v4.7.345
    if ataxiaBasher_jumpSent then ataxiaBasher_jumpSent(S.backShort, verb) end
    return { "point " .. tostring(S._bracers("frost")) .. " " .. S.backLong, verb .. " " .. S.backShort }
  end
  -- ROLL HIDE: tumble instead of stepping (v4.7.223). A plain step-out is what lets the swarm
  -- follow us into the funnel room -- the whole reason the funnel branch and the fly-kite
  -- exist. Tumbling sheds them, so the pull stops being "move the fight" and becomes "end the
  -- fight", and the follower-handling branches simply never fire.
  --
  -- Safe inside the single queue entry: a balance-gated tumble in the alias is HELD by the game
  -- until balance returns rather than lost (kb/mechanics/balance-and-queueing.md, "An off-balance
  -- spender inside an alias is refused and then HELD").
  -- TERROR OF THE SKIES (v4.7.447): a plain step-out already sheds every non-boss pursuer, so it
  -- outranks the Roll Hide tumble (falls through to the plain step, or the icy tumble below).
  if mnemRollHide and not S._terrorSheds() then S._noteTumbleSent("tumble "); return { "tumble " .. S.backShort } end
  -- An icy swarm room: tumble the step-out too (v4.7.370).
  if S.swarmRoom and S.icyRooms and S.icyRooms[S.swarmRoom] then S._noteTumbleSent("tumble "); return { "tumble " .. S.backShort } end
  -- Both legs out: the plain step is refused, the tumble is not (v4.7.513).
  if S._legsOut() then S._noteTumbleSent("tumble "); return { "tumble " .. S.backShort } end
  return { S.backShort }
end

-- The old string form, ";<cmd>;<cmd>", for readers that still want it.
function S._escapeSuffix(sep)
  sep = sep or ";"
  return sep .. table.concat(S._escapeCmds(), sep)
end

-- SEND A MOVE AS ONE QUEUE ENTRY (v4.7.515): `setalias lvmove a/b`, `queue addclear free lvmove`
-- (ataxia_queueChain, ataxia/003). `cmds` is a list. Returns true when it went by alias. Without the
-- helper (a partial load) it goes out the old way, raw, and says so.
function S._queueMove(cmds)
  if ataxia_queueChain then
    local ok, why = ataxia_queueChain("free", "lvmove", cmds)
    if not ok and why then S._echo("<grey>move sent raw (" .. tostring(why) .. ").") end
    -- Both of its ways send `queue addclear free ...` (ataxia/003), which deletes a `free` DIAGNOSE.
    if (ok or why ~= "no commands") and ataxiaBasher_diagnoseNoteSent then
      pcall(ataxiaBasher_diagnoseNoteSent, "queue addclear free lvmove", "the swarm's move")
    end
    return ok
  end
  local sep = (ataxia.settings and ataxia.settings.separator) or ";"
  sendNoted("queue addclear free " .. table.concat(cmds, sep), "the swarm's move")
  S._echo("<grey>move sent raw (ataxia_queueChain is not loaded).")
  return false
end

-- ---------------------------------------------------------------------------
-- A LOST MOVE IS FOUND IN A SECOND, NOT FIVE (v4.7.515)
-- ---------------------------------------------------------------------------
-- The malagma death (2026-11-24): the low-HP escape sent `stand;leap ne` at 24.92; stuns came
-- and went (no longer stunned at 25.73 and 26.86), and the only thing that noticed the move had
-- not gone was the explorer's 5 s move timeout, at 29.39 ("pull move lost -- retry 1"). In the
-- meantime onVitals said "the escape already under way has it" while nothing was under way.
--
-- So every tactical move we send is WATCHED. When we have balance AND equilibrium and are not
-- stunned, asleep or bound (S._moveAble), the free-queued move fires at once; if it has not
-- started S.MOVE_LOST_AFTER seconds after we became able -- no room change, no tumble begun --
-- it is lost, and the watch re-sends it, at most S.MOVE_RESENDS times, saying why. A refusal of
-- the move that the game did not hold (S.onMoveLine) shortens the wait to S.MOVE_REFUSED_GRACE.
--
-- Started by every swarm send site (S._watchMove), stopped by arrival (S.escapeCheckRoom and the
-- look itself), a tumble starting, S.reset (death, leaving the tower, the boon screen), "basher
-- disabled", and its own S.MOVE_WATCH_MAX. Not by M._disarmMove: the panic path disarms the
-- explorer right after its tumble is sent. Session state on S: a reload starts clean.
S.MOVE_LOST_AFTER = 1.0    -- able this long and the move has not started: it is lost
S.MOVE_REFUSED_GRACE = 0.3 -- after a refusal the game did not hold, once we are able
S.MOVE_RESENDS = 2         -- re-sends per move; then the ladder may act (S._escapeMoveState)
S.MOVE_WATCH_TICK = 0.25   -- how often the watch looks
S.MOVE_WATCH_MAX = 12      -- a watch never outlives this many seconds from its last send
S.GRAVE_RESENDS = 6        -- re-sends for gravehands, beside MOVE_RESENDS (S.onGraveGrab, v4.7.593)
if S._moveWatchT then pcall(killTimer, S._moveWatchT) end
S._moveWatch, S._moveWatchT = nil, nil -- reload-safe: no watch survives a reload

-- Can a free-queued move fire now? true, or false and what holds it. The free queue waits for
-- exactly these: balance, equilibrium, not bound, not paralysed, not stunned (HELP 4.6.1).
function S._moveAble()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  if type(v) ~= "table" or v.bal == nil or v.eq == nil then return false, "no balance reading" end
  if tostring(v.bal) ~= "1" then return false, "off balance" end
  if tostring(v.eq) ~= "1" then return false, "off equilibrium" end
  local a = ataxia and ataxia.afflictions or {}
  if a.stun then return false, "stunned" end
  if a.unconsciousness or a.sleeping or a.asleep then return false, "asleep" end
  local bound, by = S._bound()
  if bound then return false, "bound (" .. tostring(by) .. ")" end
  return true
end

-- What holds a watched move that the queue only waits on, not a reason to say (2026-12-01).
local MOVE_WAIT_QUIET = { ["off balance"] = true, ["off equilibrium"] = true, ["no balance reading"] = true }

local function armMoveWatchTimer()
  if S._moveWatchT then pcall(killTimer, S._moveWatchT) end
  S._moveWatchT = tempTimer(tonumber(S.MOVE_WATCH_TICK) or 0.25, function()
    S._moveWatchT = nil
    if not S._moveWatch then return end
    S._checkMoveWatch()
    if S._moveWatch then armMoveWatchTimer() end
  end)
end

-- Watch the move just sent from this room toward `dir`. `resend` sends it again.
-- `verb` is the command actually sent; nil means no leg-sensitive move. `escape = false`
-- identifies a return into the fight, including a Magi kite whose swarm state is idle.
function S._watchMove(dir, resend, verb, escape)
  local carry = tonumber(S._moveResendCarry) or 0
  S._moveResendCarry = nil
  S._moveWatch = { dir = dir, room = M.map and M.map.current, sentAt = now(),
                   resend = resend, resends = carry, verb = verb, escape = escape }
  if verb == "leap" and ataxiaTemp then ataxiaTemp.swarmTumbleSentAt = nil end
  armMoveWatchTimer()
end

-- The guarded stop. `why` is kept in S._moveWatchEnd (the last reason a watch ended).
function S._stopMoveWatch(why)
  if S._moveWatchT then pcall(killTimer, S._moveWatchT); S._moveWatchT = nil end
  if S._moveWatch then S._moveWatchEnd = why or "stopped" end
  S._moveWatch = nil
  S._graveGrabs = nil
end

-- One look. Returns the state and its reason:
--   "moved"   the room changed or a tumble began (the watch ends)
--   "waiting" we cannot move yet (off balance, stunned, bound...): the queue holds it
--   "pending" we can move, and the move has had less than its grace to start
--   "resent"  it had not started: sent again
--   "lost"    it had not started after the last re-send
--   nil       no move is watched
function S._checkMoveWatch()
  local w = S._moveWatch
  if not w then return nil, "no move is watched" end
  local t = now()
  local cur = M.map and M.map.current
  if cur ~= w.room then S._stopMoveWatch("arrived"); return "moved", "we left the room" end
  if S.moveLocked() then S._stopMoveWatch("tumbling"); return "moved", "the tumble is under way" end
  if (t - w.sentAt) > (tonumber(S.MOVE_WATCH_MAX) or 12) then
    S._stopMoveWatch("expired")
    return nil, "no move is watched"
  end
  if w.lost then return "lost", w.lost end
  local able, why = S._moveAble()
  if not able then
    w.ableAt = nil
    -- THE LEG MENDED BEFORE THE TUMBLE WENT (the 2026-12-07 death, ripple 26). The escape was queued as
    -- `tumble nw` at 22.675 because the right leg was broken (S.moveVerb, v4.7.448). The leg was healed
    -- at 23.101, while we were still off balance; at 23.985 the balance came back and the queued tumble
    -- went out: 4.0 s in the room, 14,828 damage, out at 4,507 hp and dead on the followers' first round.
    -- While the queue still holds the move (we cannot move, so it has not fired), ask S.moveVerb again:
    -- when it no longer answers "tumble", re-send through the same sender, which replaces the queued
    -- entry with the leap or mountjump. A tumble for ice, Roll Hide or `leap = false` stays a tumble.
    -- Not a lost move: the re-send count carries over unchanged.
    if w.legTumble and not S._oneLegOut() and type(w.resend) == "function" and S.moveVerb(w.dir) ~= "tumble" then
      w.legTumble = nil
      S._decide("resend move", "<cyan>the leg mended<reset> before the tumble went -- <cyan>" .. tostring(w.dir)
        .. "<reset> again, without the 4 s tumble.", "move")
      S._moveResendCarry = w.resends
      local ok, res, why = pcall(w.resend)
      S._moveResendCarry = nil
      if ok and res == false then
        w.lost = tostring(why or "re-send refused")
        if M._disarmMove then M._disarmMove() end
        return "lost", w.lost
      end
      if not ok then S._echo("<grey>re-send failed: " .. tostring(res)) end
      if S._moveWatch == w then w.sentAt = t end -- the re-send did not start its own watch
      return "resent", "the leg mended: the tumble is no longer needed"
    end
    -- SAY WHAT HOLDS IT (2026-12-01, user: "we might get paralysed, entangled, etc. So we may have to
    -- keep trying to go out"). Once per watch and reason; the re-send comes when we can move.
    if not MOVE_WAIT_QUIET[why] and w.saidWait ~= why then
      w.saidWait = why
      S._decide("hold", "<indian_red>move " .. tostring(w.dir) .. " held<reset> -- " .. tostring(why)
        .. "; re-sending the moment we can move.", "move")
    end
    return "waiting", why
  end
  w.ableAt = w.ableAt or t
  local grace = (w.refused and not w.held) and (tonumber(S.MOVE_REFUSED_GRACE) or 0.3)
    or (tonumber(S.MOVE_LOST_AFTER) or 1.0)
  local since = t - w.ableAt
  if since < grace then return "pending", string.format("able for %.1fs", since) end
  local cause = w.refused and ("refused: must regain " .. w.refused)
    or string.format("not started %.1fs after we could move", since)
  local cap = tonumber(S.MOVE_RESENDS) or 2
  if w.resends >= cap then
    w.lost = cause .. ", after " .. w.resends .. " re-sends"
    S._decide("hand back", "<indian_red>escape move lost<reset> -- " .. w.lost .. "; the ladder may act.")
    return "lost", w.lost
  end
  local n = w.resends + 1
  S._decide("resend move", "<indian_red>escape move lost<reset> -- " .. cause .. "; re-sending " .. n .. "/" .. cap
    .. " <cyan>" .. tostring(w.dir) .. "<reset>.")
  S._moveResendCarry = n
  local ok, res, why = pcall(w.resend)
  S._moveResendCarry = nil
  if ok and res == false then
    w.lost = tostring(why or "re-send refused")
    if M._disarmMove then M._disarmMove() end
    return "lost", w.lost
  end
  if not ok then S._echo("<grey>re-send failed: " .. tostring(res)) end
  if S._moveWatch == w then -- the re-send did not start its own watch: this one carries on
    w.resends, w.sentAt, w.ableAt, w.refused, w.held = n, t, nil, nil, nil
  end
  return "resent", cause
end

-- GRAVEHANDS HELD THE WATCHED MOVE (trigger mnemosyne/125 through M.onGraveGrab, v4.7.593). The step ran
-- and failed by chance, and it took 1.0 s of balance. So the same move goes out again at once, into the
-- free queue, which waits for that balance. It is not a lost move: S.GRAVE_RESENDS bounds it, and the two
-- MOVE_RESENDS stay for a move that the game really lost. Returns true when it sent the move again. A
-- sweep step is the explorer's own (M.onGraveGrab), also when an old watch is still open.
-- DIZZINESS THREW US (2026-12-04, the fire elementals death; triggers mnemosyne/109 through M.onDizzyFall).
-- The same shape: the move ran and failed by chance ("The ground seems to tilt and you fall with a thump."
-- on foot; "The world spins dizzyingly around you and you sway upon <mount>, before tumbling in a sprawl
-- from your mount's back." mounted, "Balance used: 2.1s."), so it goes out again into the free queue,
-- which waits for that balance, with the same bound. `w.resend` gets "tripped": a sender that has a
-- cheaper answer to a lost move than to a trip (the Magi kite re-picks its verb instead of the tumble) uses it.
function S.onGraveGrab() return S.onMoveTripped("the hands of the grave held us") end
function S.onDizzyFall() return S.onMoveTripped("dizziness threw us") end

function S.onMoveTripped(what)
  local w = S._moveWatch
  if not w or w.lost or S.moveLocked() then return false end
  -- A watch restored from the saved swarm table has no resend function, and an old one is not this
  -- move's (review 2026-12-04): the explorer's own handler takes the fall then.
  if type(w.resend) ~= "function" then return false end
  if (now() - (tonumber(w.sentAt) or 0)) > (tonumber(S.MOVE_WATCH_MAX) or 12) then return false end
  if w.room ~= (M.map and M.map.current) then return false end
  if M.explore and M.explore.moving and not M.explore.tacticalMove then return false end
  local n = (tonumber(S._graveGrabs) or 0) + 1
  if n > (tonumber(S.GRAVE_RESENDS) or 6) then return false end
  S._graveGrabs = n
  S._decide("resend move", "<indian_red>" .. tostring(what) .. "<reset> -- <cyan>" .. tostring(w.dir)
    .. "<reset> again when the balance is back (" .. n .. ").", "move")
  S._moveResendCarry = w.resends
  local ok, err = pcall(w.resend, "tripped")
  S._moveResendCarry = nil
  if not ok then S._echo("<grey>re-send failed: " .. tostring(err)) end
  if S._moveWatch == w then -- the re-send did not start its own watch: this one carries on
    w.sentAt, w.ableAt, w.refused, w.held = now(), nil, nil, nil
  end
  return true
end

-- Is the escape we started really under way? "moving", "waiting" or "pending" with a reason, or
-- "lost" with what is wrong. nil when no move is watched (it landed, or nothing was sent).
function S._escapeMoveState()
  if S.moveLocked() then return "moving", "the tumble is under way" end
  local st, why = S._checkMoveWatch()
  if st == "resent" then return "pending", "re-sent: " .. tostring(why) end
  return st, why
end

-- THE GAME'S ANSWERS TO A WATCHED MOVE (trigger mnemosyne/114). Every one of these lines is
-- deleted by a gag (006 and clean-up/002 the refusals, 006 every `[System]` line, 001 and 007 the
-- holds), so the swarm says them in its own words while a move is watched, and at no other time.
-- Printed on tempTimer(0): a print inside the pass of a deleted line can land on the wrong row
-- (bug pattern "deleteLine() + echo + send()", 2026-11-02).
local MOVE_REFUSALS = {
  ["You must regain balance first."] = "balance",
  ["You must regain equilibrium first."] = "equilibrium",
  ["You are recovering equilibrium and cannot move yet."] = "equilibrium",
}
local function sayLater(msg)
  if tempTimer then tempTimer(0, function() S._echo(msg) end) else S._echo(msg) end
end

-- Returns true when the line was about the watched move.
-- Replace the refused leap, without re-entering the one-retreat decision. The room never
-- changed. Each command gets its own free-queue entry, including on a lost-move retry.
local function resendLegEscape(dir)
  local w = S._moveWatch
  if not w or w.dir ~= dir or w.room ~= (M.map and M.map.current) then
    return false, "the refused escape is no longer watched in this room"
  end
  local block = legEscapeWhyNot(w)
  if block then return false, block end
  if S.moveLocked() then return false, "a tumble is already in flight" end
  local verb = S.moveVerb(dir)
  if S._oneLegOut() and verb ~= "tumble" then
    return false, "our icewall blocks the tumble and the leg cannot leap"
  end
  if verb == "tumble" and legEscapeWalled(dir) then return false, "our icewall blocks the tumble" end
  if S.state ~= "idle" or not (M.magiKite and M.magiKite.active and M.magiKite.active()) then
    S.escapeOn()
  else
    ataxiaTemp = ataxiaTemp or {}
    ataxiaTemp.magiKiteHold = now()
  end
  if M.explore and M.explore.on and M._tacticalArm then
    M._tacticalArm(dir, verb == "tumble" and (tonumber(S.TUMBLE_ARM) or 8) or nil)
  end
  sendNoted("queue addclearfull free stand", "the refused escape's replacement")
  sendNoted("queue add free " .. verb .. " " .. dir, "the refused escape's replacement")
  S._noteTumbleSent(verb .. " " .. dir)
  S._watchMove(dir, function() return resendLegEscape(dir) end, verb)
  if verb == "tumble" and S._oneLegOut() then S._moveWatch.legTumble = true end
  return true
end

local function onEscapeLegRefusal()
  local w = S._moveWatch
  local cur = M.map and M.map.current
  if not w or not cur or w.room ~= cur then return false, "no escape watched from this room" end
  if w.verb ~= "leap" and w.verb ~= "tumble" then return false, "the watched move is not a leap or tumble" end
  local age = now() - w.sentAt
  if age < 0 or age >= (tonumber(S.MOVE_WATCH_MAX) or 12) then return false, "the sent escape expired" end
  if w.legHandled then return true, "this refused escape was already handled" end
  if w.lost then return true, w.lost end
  w.legHandled = true -- before any send: STAND and LEAP can both print the refusal
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.swarmLegRefusedAt = now()
  if w.verb == "tumble" then
    S._decide("stand refused", "the game refused stand on a hurt leg -- the tumble goes on; no second send.", "move")
    return true, "the stand was refused; the tumble needs no legs"
  end
  local block = legEscapeWhyNot(w)
  if block then
    w.lost = block
    if M._disarmMove then M._disarmMove() end
    S._decide("hold", block .. " -- no tumble back into the swarm.", "move")
    return true, block
  end
  if legEscapeWalled(w.dir) then
    -- Keep the panic rule: a tumble cannot cross our own wall. Leave the watch lost so
    -- the existing escape ladder can choose another door, instead of repeating the leap.
    w.lost = "the game refused the leap; our icewall blocks the tumble"
    if M._disarmMove then M._disarmMove() end
    S._decide("hold", w.lost .. " -- no tumble into our icewall.", "move")
    return true, w.lost
  end
  if M._disarmMove then M._disarmMove() end
  S._pendingFree = nil
  local ok, why = resendLegEscape(w.dir)
  if not ok then w.lost = why end
  S._decide(ok and "resend move" or "hold", "the game refused the escape's stand/leap on a hurt leg -- "
    .. (ok and ("re-sending once as tumble " .. w.dir) or tostring(why)) .. ".", "move")
  return true, why or "the refused leap was replaced by a tumble"
end

function S.onMoveLine(text)
  -- Trigger 345 feeds these before consulting the affliction tracker. A mend clears only
  -- our temporary refusal evidence; real afflictions still choose the next move themselves.
  if text == "Both of your legs must be free and unhindered to do that." then return onEscapeLegRefusal() end
  if type(text) == "string" and (text:find("^Your left leg feels stronger and healthier%.")
      or text:find("^Your right leg feels stronger and healthier%.")) then
    if ataxiaTemp then ataxiaTemp.swarmLegRefusedAt = nil end
    return true, "a leg mend cleared the escape refusal"
  end
  local w = S._moveWatch
  if not w or type(text) ~= "string" then return false end
  local kind = MOVE_REFUSALS[text]
  if kind then
    w.refused, w.held, w.ableAt = kind, nil, nil
    if w.saidRefused ~= kind then
      w.saidRefused = kind
      sayLater("<indian_red>escape move refused<reset>: must regain " .. kind
        .. " -- re-sending the moment we can move.")
    end
    return true
  end
  local q = text:match("^%[System%]: Running queued (%a+) command: LVMOVE")
  if q then
    w.ranAt = now()
    sayLater("<grey>escape move fired from the " .. q:lower() .. " queue.")
    return true
  end
  q = text:match("^%[System%]: Added LVMOVE to your (%a+) queue")
  if q then
    sayLater("<grey>escape move queued on " .. q:lower() .. " (it waits for balance, equilibrium, unbound, unstunned).")
    return true
  end
  -- The game HELD a refused piece of the alias for a recovery: it waits, it is not lost.
  local held, hq = text:match("^(.-) was added to your (.-) queue%.$")
  if held then
    local low = held:lower()
    local d = tostring(w.dir or ""):lower()
    if low == "stand" or (d ~= "" and (low == d or low:sub(-(#d + 1)) == " " .. d)) then
      w.held = hq
      sayLater("<grey>escape move held by the game for " .. hq .. " (" .. low .. ").")
      return true
    end
  end
  return false
end

function S._beginPull(shortBack, longBack, shortFwd, count, mode)
  S._escapeStartedAt = nil -- a pull is a tactic, not an escape: onVitals may still replace it
  local MAP = M.map
  local cur = MAP and MAP.current
  if not cur then return false end
  S.pulls[cur] = (S.pulls[cur] or 0) + 1
  if S.pulls[cur] > MAX_PULLS then
    S.noTactics[cur] = true
    S._decide("hold", "<indian_red>" .. MAX_PULLS .. " pulls spent here<reset> -- fighting this room in place.", "pull")
    S.state = "idle"
    return false
  end
  -- v4.7.370: did the pull shake them? Below the refusal (v4.7.482): a pull that never starts must
  -- leave no record, or the sweep walking on later reads as this pull landing.
  S._noteRetreat(cur)
  -- Snapshot for the hit-and-run progress check on the NEXT assess of this room:
  -- pre-swing count + focused target hp (both improve when the cycle achieves anything).
  do
    local id, hp = S._targetHp()
    S.entrySnap[cur] = { n = count, id = id, hp = hp, g = S._greaterCount() }
  end
  S.state = "pulling"
  S.mode = mode or "pull"
  S.swarmRoom, S.funnelRoom = cur, select(4, S._backDir()) or M.explore.fromRoom
  S.backShort, S.backLong, S.fwdShort = shortBack, longBack, shortFwd
  S.peakFollowers, S.announcedFollow = 0, false
  -- Arm the one-shot decorator: the next assembled attack gains the escape suffix.
  ataxiaTemp.swarmPullDir = shortBack
  if S._pullFallbackT then pcall(killTimer, S._pullFallbackT) end
  S._pullFallbackT = tempTimer(PULL_ARM_TIMEOUT, function()
    S._pullFallbackT = nil
    -- No swing came (shielded branch / no target / hard aff) -- escape without the hit.
    S._pullNoSwing()
  end)
  local g = S._greaterCount()
  local hr = S._hitRun
  if hr and hr.room == cur then
    -- The hit and run (2026-12-01): the same pull, said as what it is.
    S._decide("hit and run", "<indian_red>HIT AND RUN<reset> -- " .. tostring(hr.why or ("one attack here took " .. tostring(hr.big)))
      .. " (wade " .. tostring((M.run and M.run.ripple) or "?") .. ", " .. hpp() .. "%): "
      .. (hr.outFirst and ("out first, no hit (" .. hr.outFirst .. ")")
        or (S.mode == "wall" and "hit once, wall the door and leap it" or "hit once and step out"))
      .. ", one heal next door, back in (" .. S.pulls[cur] .. "/" .. MAX_PULLS .. ")"
      .. (hr.shedBy and ("; followers: " .. hr.shedBy .. " sheds them") or "") .. ".")
    return true
  end
  S._decide(S.mode == "wall" and "pull and wall" or "pull", (g >= 2 and ("<yellow>" .. g .. " greater elementals<reset> (one at a time) -- ISOLATING: ")
      or ("<yellow>" .. tostring(count) .. " denizens<reset> (>= " .. S.threshold() .. ") -- "))
    .. (S.mode == "wall" and "hit once, WALL the door and leap it" or "hit once and pull back")
    .. " (" .. S.pulls[cur] .. "/" .. MAX_PULLS .. ").")
  return true
end

-- THE PULL WITHOUT ITS SWING. The armed decorator was never consumed (PULL_ARM_TIMEOUT: a shielded
-- branch, no target, a hard affliction), or the hit and run leaves first (2026-12-01: the next blow
-- kills, or we are dying fast). `flush`: `cq all` first, so a round already queued on the server does
-- not take the balance the step needs (S._tacticalGo's reason; never in lava). True when it sent.
function S._pullNoSwing(why, flush)
  if S._pullFallbackT then pcall(killTimer, S._pullFallbackT); S._pullFallbackT = nil end
  if not (S.state == "pulling" and ataxiaTemp.swarmPullDir) then return false end
  ataxiaTemp.swarmPullDir = nil
  -- ORDER MATTERS (v4.7.262). The arm ran BEFORE the bail, so a tumble in flight left
  -- explore.fromRoom/fromDir describing a move that was never transmitted, and
  -- explore.moving set with a timeout armed. The tumble then landed somewhere that is NOT
  -- backShort of the swarm room, and that fabricated anchor was live from then on -- one of
  -- the ways a lava splash came to condemn an edge on the far side of the grid.
  --
  -- A bail must precede the state it would strand. This is the order S._tacticalGo already
  -- uses: lock first, arm second.
  if S.moveLocked() then return false end -- v4.7.243: never cancel a live tumble
  if M._tacticalArm then M._tacticalArm(S.backShort) end
  S.escapeOn(why and "hit and run, no hit" or "pull, no swing") -- v4.7.243: this branch armed nothing at all before
  if flush and not (M.roomLava and M.roomLava()) then sendNoted("cq all", "the pull with no swing") end
  local cmds = S._escapeCmds()
  table.insert(cmds, 1, "stand")
  S._queueMove(cmds)
  S._watchMove(S.backShort, function() S._tacticalGo(S.backShort) end, (legMoveVerb(cmds, S.backShort)))
  S._decide("escape plain", (why or "no swing came") .. "; escaping plain -> <cyan>" .. S.backShort .. "<reset>.")
  return true
end

-- Called by S.decorate at the moment the pull chain is actually being sent.
function S._onPullSent()
  if S._pullFallbackT then pcall(killTimer, S._pullFallbackT); S._pullFallbackT = nil end
  -- ESCAPE MODE arms HERE, not in _beginPull (v4.7.243). A pull IS a retreat, but its escape
  -- rides ON the next attack -- `ataxiaTemp.swarmPullDir` decorates the assembled round into
  -- "<attack>;<backdir>" as one queued line. Arming the attack gate at _beginPull time would
  -- therefore starve the very swing carrying the step-out, and the pull would degrade to the
  -- PULL_ARM_TIMEOUT fallback every single time. Once the chain is SENT the situation inverts:
  -- another dispatch's `queue addclearfull` would wipe it, which is what this gates.
  S.escapeOn("pull")
  -- Gate further dispatches: the next `queue addclearfull` would wipe the queued chain.
  ataxiaTemp.swarmHold = true
  if S._holdT then pcall(killTimer, S._holdT) end
  S._holdT = tempTimer(HOLD_TIMEOUT, function()
    S._holdT = nil
    ataxiaTemp.swarmHold = nil -- self-clear: a cq all (death/attacked) can destroy the chain
  end)
  -- The move rides the attack chain; arm the explorer's in-flight machinery so ticks
  -- hold and a lost move times out WITHOUT condemning the walked edge. HOLD_TIMEOUT (not
  -- the default 5s): the chain fires on balance regain, and a slow round must not have
  -- the timeout clear the hold while the chain is still legitimately queued.
  if M._tacticalArm and S.backShort then M._tacticalArm(S.backShort, HOLD_TIMEOUT) end
  -- Stale-target hygiene for the room change (re-derived next prompt)...
  found_target = false
  -- ...and the shield-retarget timer must not re-settarget the old mob cross-room.
  if ataxiaTemp.mobshieldtimer then pcall(killTimer, ataxiaTemp.mobshieldtimer); ataxiaTemp.mobshieldtimer = nil end
end

-- Attack-chain decorators, called from ataxiaBasher_assembleAttack just before its
-- send. (1) One-shot pull/wall escape: append the escape suffix and arm the hold.
-- (2) Persistent kite wrap while flying: "land;<attack>;fly" -- touch ground only
-- for the swing; if FLY turns out to need balance the trailing fly is rejected and
-- we simply fight grounded that round (degrades, never wedges).
-- IS THE NEXT ROUND A PULL'S HIT? (2026-11-30) The same test S.decorate makes before it appends the
-- step out, side-effect-free, so a class round can make that hit a SHORT one (basher/002, the Magi:
-- the staffcast at 1-2 denizens; stormhammer at 3+, user 2026-12-01). The Dyissan death: the pull's hit was `cast stormhammer`
-- (Equilibrium used: 4.69s, OURS), and the escape queued behind it waited that long at 65 -> 49%.
function S.pullHitPending()
  return (ataxiaTemp and ataxiaTemp.swarmPullDir ~= nil and S.state == "pulling"
    and M.map ~= nil and M.map.current == S.swarmRoom) and true or false
end

-- `hit` (2026-12-01): the class's own part of the round (basher/001 passes it), kept by a hit and run
-- so its next way back in can carry the same hit (S._hitRunGoIn: in, hit, out in one entry).
function S.decorate(command, sep, hit)
  if ataxiaTemp.swarmPullDir and S.state == "pulling"
     and M.map and M.map.current == S.swarmRoom then -- a forced move mid-arm would make the backdir bogus
    ataxiaTemp.swarmPullDir = nil
    sep = sep or ";"
    local hr = S._hitRun
    if hr and hr.room == S.swarmRoom then
      hr.hit = (type(hit) == "string" and hit:match("%S")) and hit or nil
      hr.hitTarget = tonumber(target)
      hr.seen = S._idsHere()
    end
    -- ONE ENTRY AFTER THE ATTACK (v4.7.515, see S._escapeCmds). The alias goes out now; the queue
    -- line rides the attack's chain as its last piece, so it is sent after the attack's own
    -- `queue addclearfull`. Without the helper, or for a chain that cannot be an alias, the old
    -- raw suffix.
    local cmds = S._escapeCmds()
    local decorated
    local aliased = ataxia_setChainAlias and ataxia_setChainAlias("lvmove", { "stand", unpack(cmds) })
    if aliased then
      -- On the bash alias (ataxia/003, stage A) the round is `lvbash` in the free queue, and an ADDCLEAR
      -- there would delete it: the step out goes in after it, by `queue add`. Raw, as before.
      local onAlias = ataxiaBasher_bashMode and ataxiaBasher_bashMode() == "alias"
      decorated = command .. sep .. (onAlias and "queue add free lvmove" or "queue addclear free lvmove")
    else
      decorated = command .. sep .. table.concat(cmds, sep)
      S._echo("<grey>pull escape sent raw (no chain alias).")
    end
    S._onPullSent()
    S._watchMove(S.backShort, function() S._tacticalGo(S.backShort) end, (legMoveVerb(cmds, S.backShort)))
    return decorated
  end
  if S.flying and S.state == "funnel"
     and M.map and M.map.current == S.funnelRoom then -- same guard as the pull: no stale wraps after a forced move
    if not S._canFly() then
      S.flying = nil
      return "land" .. sep .. command -- a late affix list can invalidate an already-started kite
    end
    return "land" .. sep .. command .. sep .. "fly"
  end
  return command
end

function S._clearHold()
  if S._holdT then pcall(killTimer, S._holdT); S._holdT = nil end
  ataxiaTemp.swarmHold = nil
end

-- ---------------------------------------------------------------------------
-- THE FUNNEL WINDOW NEEDS ITS OWN CLOCK (v4.7.282)
-- ---------------------------------------------------------------------------
--
-- Live capture -- a 2 second window that took EIGHT:
--
--   13:12:26.370  [swarm] in the funnel room -- fighting what follows (window 2s).
--   13:12:34      [swarm] trickle over (peak followers: 0) -- leaping our wall back in -> n.
--
-- Nothing followed (peak 0), so the room was silent, and two things conspired:
--
--   1. `_enterFunnel` stamped `funnelAt` and scheduled NOTHING. Every recovery state in this
--      file self-ticks on RECOVER_TICK -- eight call sites -- because v4.7.116 learned that an
--      event-driven tick starves in a quiet room. The funnel never got the same treatment, so
--      its deadline was owned by nobody until some unrelated event produced a tick.
--   2. `M._scheduleTick` is LAST-CALL-WINS: it kills the pending timer and arms a new one. So
--      even once the funnel branch computed `remain + 0.1`, any other caller could push it out
--      -- the explorer alone re-arms at 1.5s (no-exit ql) and 3s (told-zero hold). Chained,
--      those turn a 2s window into eight.
--
-- A shared single-slot timer where every caller assumes it owns the schedule cannot hold a
-- deadline. So the funnel keeps its own, exactly as the attack hold keeps `S._holdT`: armed at
-- birth, re-armed whenever combat refreshes the window, killed on reset. `_exploreTick` still
-- re-decides everything when it fires -- this only guarantees that it FIRES.
function S._clearFunnelTimer()
  if S._funnelT then pcall(killTimer, S._funnelT); S._funnelT = nil end
end

function S._armFunnelTimer(delay)
  S._clearFunnelTimer()
  -- 0.1 of margin so `remain` is unambiguously past zero when the tick reads it, rather than
  -- landing on the boundary and rescheduling itself for another lap.
  S._funnelT = tempTimer((tonumber(delay) or FOLLOW_WINDOW) + 0.1, function()
    S._funnelT = nil
    if M._exploreTick then M._exploreTick() end
  end)
end

-- How long the funnel room waits for followers. Behind our own wall, WALL_WINDOW (leakers trickle
-- slower). A hit and run waits FOLLOW_WINDOW behind a wall too (2026-12-01): its wall is Maklak's
-- Promise's or a crowd's, and its way back is "time for one sip" (the sip clock, 4.4 s, is longer).
function S._funnelWindow()
  if S.mode == "wall" and not S._hitRun then return WALL_WINDOW end
  return FOLLOW_WINDOW
end

function S._enterFunnel()
  S._clearHold()
  S.state = "funnel"
  S.funnelAt = now()
  -- Belt-and-braces: followers' names are already learned from the swarm room's
  -- Items.List, but a never-Listed spawn would be invisible to search_targets --
  -- one quicklook re-Lists the room (the watchdog's own nudge, known-safe).
  send("ql")
  S._diagnose() -- v4.7.390: we just left a swarm; read the truth before the re-entry gate does
  -- Own the deadline from birth. The `ql` above usually produces a room event and therefore a
  -- tick, but "usually" is what made this a bug: when nothing follows us there is no combat, no
  -- arrival and no target change, so an event-driven tick has nothing to fire it.
  local window = S._funnelWindow()
  S._armFunnelTimer(window)
  -- The hit and run's heal counts from here (2026-12-01): one sip or heal after we landed.
  if S._hitRun then
    S._hitRun.landedAt = S.funnelAt
    S._hitRun.inHit, S._hitRun.arrivedIn, S._hitRun.inHitLost = nil, nil, nil -- a cycle landed
  end
  S._decide("funnel", "in the funnel room -- fighting what follows (window " .. window .. "s)"
    .. (S._hitRun and "; then one heal and back in (hit and run)" or "") .. ".")
end

-- ARE WE FIT TO GO BACK IN? (v4.7.242)
--
-- User, from a death log: "We should've never went back into that room until fully cured!"
--
--   12:50:38  in the funnel room -- fighting what follows (window 2s)
--   12:50:40  trickle over (peak followers: 0) -- re-entering -> w
--
-- Two seconds, at 28% HP, still carrying itching / crippled arm / ANO SLI AST diz and a soft
-- lock -- straight back onto the boss that had just locked us. `_beginReenter` had NO health
-- or affliction gate of any kind: it re-entered on ONE question, "did anything follow?", and
-- "nothing followed" is not the same fact as "we are ready".
--
-- Worse, nothing else caught it. The low-HP ladder runs BEFORE the funnel branch and would
-- have fired at 28% -- but `_beginEscape` needs a back-route, and we were already standing in
-- the room it would have retreated to, so it returned false and fell straight through to the
-- re-entry. The one moment the ladder could not help was the one moment we walked back in.
--
-- The gate is the SAME one the recovery hover uses -- recoverAt% AND affliction-free -- rather
-- than a second opinion invented here. And when we are not ready we do not merely wait: we
-- enter `recovering`, which already knows how to heal on the ground, confirm with DIAGNOSE,
-- fight what arrives (v4.7.482), and give up after RECOVER_MAX. Reusing it means this path
-- inherits every fix those made rather than repeating their bugs.
function S._reenterReady()
  -- returnAt, not recoverAt (v4.7.370, user: "if we are cured and roughly 85 percent health we
  -- should return"). recoverAt stays the bar for landing a HOVER and for a tumble recovery.
  return S._mayReturn()
end

-- Heal on the ground, here, to returnAt and cured (v4.7.378). The same recovery the funnel's
-- not-ready re-entry uses: attacks held while the room is quiet, company hands back to the basher,
-- and the sweep resumes only once we are fit.
function S._recoverHere(why)
  local s = S._cfg()
  S._clearFunnelTimer()
  S.state = "recovering"
  S.recoverGround = true
  S.recoverStarted = now()
  S.recoverDiagnosed = nil
  S.recoverTarget = tonumber(s.returnAt) or 85
  S._escaping, S._pullRetries = nil, nil
  S._armRecoverHold()
  S._diagnose() -- v4.7.390
  if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
  S._decide("recover here", "<indian_red>" .. (why or "escaped") .. "<reset> -- healing here to " .. S.recoverTarget
    .. "% and cured before moving on (" .. hpp() .. "% now).")
  return true
end

function S._beginReenter()
  -- THE HIT AND RUN'S WAY BACK (2026-12-01, user: "Time for one sip and go back in"): one heal and a
  -- safe way back (S._hitRunReady), not 85% and cured. Waiting is bounded by HIT_RUN_WAIT_MAX from the
  -- landing; then, or at the ladder's health, the cycle ends and the ordinary gate below decides.
  local hr = S._hitRun
  local hrGo = false
  if hr then
    hr.landedAt = hr.landedAt or S.funnelAt or now()
    local ok, why, final = S._hitRunReady()
    local waited = now() - hr.landedAt
    if ok then
      hrGo = true
      S._decide("back in", "<green>HIT AND RUN<reset> -- " .. tostring(why) .. " (" .. hpp()
        .. "%), one blow in there is not lethal: back in to hit again.", "heal to " .. (tonumber(S._cfg().returnAt) or 85) .. "%")
    elseif not final and waited < (tonumber(S.HIT_RUN_WAIT_MAX) or 12) then
      S._hotSpringsWait("in the hit-and-run wait")
      S._sayOnce("hitrun-wait", "<grey>hit and run: waiting next door<reset> -- " .. tostring(why) .. " (" .. hpp() .. "%).",
        "hold", "back in")
      S._armFunnelTimer(0.5)
      return true
    else
      S._hitRun = nil
      S._decide("hold", "<grey>hit and run ends here<reset> -- " .. tostring(why)
        .. (final and "" or (" after " .. string.format("%.0f", waited) .. " s next door"))
        .. ": the ordinary way back (" .. (tonumber(S._cfg().returnAt) or 85) .. "% and cured) decides.", "back in")
    end
  end
  -- IN, HIT, OUT (2026-12-01): the way back in carries the hit and the step out, one queue entry.
  if hrGo and S._hitRunGoIn() then return true end
  if not hrGo and not S._reenterReady() then
    S.state = "recovering"
    S.recoverGround = true
    S.recoverStarted = now()
    S.recoverDiagnosed = nil
    -- This recovery exists to get us back in, so it ends at the bar for going back in.
    S.recoverTarget = tonumber(S._cfg().returnAt) or 85
    S._armRecoverHold()
    S._diagnose() -- v4.7.390: "still afflicted" may be a phantom; ask the game
    if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
    S._decide("recover here", "<indian_red>NOT going back in<reset> at " .. hpp() .. "%"
      .. (S._afflicted() and " and still afflicted" or "")
      .. S._bleedWords() .. " -- healing here first.", "reenter")
    return true
  end
  S.state = "reenter"
  S._restoreRetreat() -- v4.7.482: going back in, fit, is a new engagement with its own retreat
  local followers = S.peakFollowers or 0
  if S.flying then send("land"); S.flying = nil end
  if S.mode == "wall" then
    -- The icewall STAYS (user-confirmed): chitin-greaves LEAP clears our own wall
    -- in BOTH directions, so re-entry is a single eq-gated jump -- no melt, no walk.
    -- The standing wall keeps pacing the swarm (a real barrier with Maklak's
    -- Promise) and lets follow-up escapes go leap-only (see _escapeSuffix). It is
    -- melted only when the tactic is done with the room (onTick's empty-room
    -- cleanup) so normal navigation can walk the edge again. If the wall already
    -- broke, the leap still lands -- it is plain movement without an obstacle.
    if not (M._tacticalArm and S.fwdShort) then return S.reset("no tactical mover") end
    if S.moveLocked() then return true end -- v4.7.243
    S.escapeOn() -- v4.7.243: hold the swing until the leap has actually landed us back in
    M._tacticalArm(S.fwdShort)
    -- MOUNTJUMP from the saddle (v4.7.345). Deliberately NOT S.moveVerb: this jump crosses the
    -- wall we raised ourselves, where leap is the confirmed ability and the backflip is not -- so
    -- on foot the verb stays exactly what it was.
    local verb = (ataxiaBasher_mountVerb and ataxiaBasher_mountVerb("leap")) or "leap"
    S._queueMove({ "stand", verb .. " " .. S.fwdShort }) -- one entry (v4.7.515)
    local fwd = S.fwdShort
    S._watchMove(fwd, function() S._tacticalGo(fwd) end, verb, false)
    if ataxiaBasher_jumpSent then ataxiaBasher_jumpSent(S.fwdShort, verb) end
    S._decide("reenter", "trickle over (peak followers: " .. followers .. ") -- "
      .. (verb == "mountjump" and "mountjumping" or "leaping")
      .. " our wall back in -> <cyan>" .. S.fwdShort .. "<reset>.")
    return true
  end
  S._tacticalGo(S.fwdShort, "trickle over (peak followers: " .. followers .. ") -- re-entering")
  return true
end

-- LEAVING SHEDS THE SWARM -- two boons do it (v4.7.447).
--   Roll Hide          (any class): a TUMBLE out of a room sheds all pursuers.
--   Terror of the Skies (dragon):  "Your draconic heritage will prevent non-boss denizens from
--                                   tracking or chasing you." ANY move sheds them -- except the
--                                   boss. User: "As dragon we can leave without them tracking
--                                   which is like roll hide and maklak's promise".
-- Every "does leaving end the fight?" question asks S._shedsPursuers(); the command asks
-- S._shedCmd(dir). Terror's move is a plain step: faster than a tumble, and it cannot be
-- cancelled the ways a tumble can (prone, lost balance). Ice still tumbles (v4.7.370).

-- Is the ripple's boss in this room? Only a KNOWN boss name counts (M.run.boss, from the
-- Objective line); M._isBossName treats an unknown boss as a match, which here would switch
-- Terror off for every room of a ripple whose boss we never read.
function S._bossHere()
  local boss = M.run and M.run.boss
  if type(boss) ~= "string" or boss == "" then return false end
  local dz = ataxia and ataxia.denizensHere
  if type(dz) ~= "table" then return false end
  local b = boss:lower()
  for _, name in pairs(dz) do
    if type(name) == "string" and name ~= "" then
      local a = name:lower()
      if a:find(b, 1, true) or b:find(a, 1, true) then return true end
    end
  end
  return false
end

function S._terrorSheds()
  return mnemTerrorSkies == true and not S._bossHere()
end

function S._shedsPursuers()
  return mnemRollHide == true or S._terrorSheds()
end

-- MAKLAK'S PROMISE (2026-12-01): "Non-boss denizens can now be impeded by icewalls." (the boon's text,
-- mnemosyne/010; latched by the generic boon flags, mnemosyne/004 M.BOON_FLAGS). It does nothing on its
-- own: it makes OUR icewall a barrier instead of a pace (07-explorer.md: without it denizens walk
-- through). So it sheds followers only when the step out walls the door: the swarm's wall mode, the
-- Bracers of Frost (`point <bracersId> <back>`, then a leap over our own wall), any class that holds
-- them. A boss is not impeded. Not observed in the game yet: the first fight with it is the test.
function S._maklakWalls()
  return mnemMaklaksPromise == true and not S._bossHere()
end

-- May this room's step out raise (or leap) a Maklak wall? The boon, the icewall setting, and not icy
-- (the jump slips on ice, v4.7.370). Roll Hide and Terror of the Skies shed them without a wall.
function S._maklakWallable()
  if not S._maklakWalls() or S._shedsPursuers() then return false end
  if not S._icewallOn() then return false end
  local cur = M.map and M.map.current
  return not (cur and S.icyRooms and S.icyRooms[cur])
end

-- DO FOLLOWERS END THE HIT AND RUN? (user, 2026-12-01: "Denizens can follow us out, but if we have
-- specific boons it will work out well. Roll Hide, Maklak's Promise, etc.") The boon whose step out
-- sheds or blocks them, or nil (then a followed swarm ends it, as before). `noWall`: the step out
-- raises no new wall (out first, no hit), so Maklak counts only for a wall that already stands.
function S._hitRunShedBy(noWall)
  if S._terrorSheds() then return "Terror of the Skies" end
  if mnemRollHide == true then return "Roll Hide" end
  if S._maklakWalls() then
    local cur = M.map and M.map.current
    local room = (S.state ~= "idle" and S.swarmRoom) or cur
    if room and S.wallRaised and S.wallRaised[room] then return "Maklak's Promise" end
    if not noWall and S._maklakWallable() then return "Maklak's Promise" end
  end
  return nil
end

-- The move that sheds them. Terror: a plain step, unless the room is icy. Roll Hide: a tumble.
function S._shedCmd(dir)
  local cur = M.map and M.map.current
  local icy = cur and S.icyRooms and S.icyRooms[cur]
  -- Both legs out: a plain step is refused, so tumble (v4.7.513).
  if S._terrorSheds() and not icy and not S._legsOut() then return dir end
  return "tumble " .. dir
end

-- Roll Hide panic: at panic HP with the boon up, tumble out -- the boon sheds ALL
-- pursuers. Terror of the Skies (v4.7.447) takes the same path with a plain step.
--
-- DIRECTION: back into the room we just CLEARED, first choice (user, 2026-08-03:
-- "we should tumble out into the room we just cleared"). That room is the one place on
-- the grid we know is empty, and since Roll Hide drops every pursuer we arrive there
-- alone -- which is the whole point of tumbling rather than walking. `S._backDir()` is
-- the validated route to it (planar, adjacency-checked against the reported-exit graph,
-- never "up" into the holding room), and it is the same machinery the escape ladder's
-- indoor retreat already uses.
--
-- Only if there is no validated back-route do we fall back to the old heuristic: any
-- planar exit that is not toward the swarm room and not into our own icewall. That is
-- strictly worse -- an unexplored room can hold anything -- but it still beats dying in
-- place, which is what the fallback exists for.
function S._panicDir()
  local MAP = M.map
  -- The back edge is very often the WALLED one -- the indoor icewall tactic raises its wall
  -- on exactly that edge and LEAPS over it, so a plain `tumble <back>` would walk into our
  -- own ice and fail, wasting the panic and its 10s cooldown at the worst possible moment.
  -- (Caught by the existing fight-in-place test, which is why it was written.) Check the
  -- wall before preferring the cleared room; if it is walled, fall through to the heuristic
  -- below, which already excludes it.
  local walledLong = S.wallRaised and MAP and MAP.current and S.wallRaised[MAP.current]
  local walledShort = (type(walledLong) == "string" and MAP and MAP.shortDir
    and MAP.normDir and MAP.shortDir(MAP.normDir(walledLong))) or nil
  local back = S._backDir and select(1, S._backDir())
  -- FWDSHORT IS A DOOR OF THE FUNNEL ROOM (2026-12-03, from a death). A re-entry that lands goes idle
  -- without S.reset, so a hit and run's "se" outlived it; three rooms later the panic shut out "se",
  -- the cleared room behind us, and tumbled w into two more horrors. Honour it only in that room.
  -- In that room it holds in EVERY state (review, v4.7.598): a lost re-entry goes idle there with
  -- the swarm next door, and without the exclusion the swarm door (rank 2) beat an unseen one.
  local fwdShort = (MAP and MAP.current ~= nil and MAP.current == S.funnelRoom) and S.fwdShort or nil
  -- "BACK" CAN BE THE FIGHT ROOM (v4.7.444, from a death). `_backDir` reverses the LAST move. When
  -- the panic fires just after a retreat has landed, the last move WAS the retreat, so "back" is
  -- the room we fled: a 43% escape leapt north, the panic fired at 22% in the north room, and the
  -- tumble went south into the unbound fog elemental that killed us. The ranked scan below skips
  -- that door; this preference returned before it. Take "back" only when it leads to a CLEARED room
  -- (rank 1: visited, not just fled, not the swarm room) and is not the way into the swarm.
  if back and back ~= walledShort and back ~= fwdShort and S._exitRank(back) == 1 then
    return back
  end
  local room = MAP and MAP.rooms and MAP.current and MAP.rooms[MAP.current]
  if not (room and room.exits) then return nil end
  local fwd = fwdShort and MAP.normDir and MAP.normDir(fwdShort)
  -- Also avoid tumbling INTO our own standing icewall (fight-in-place panic in a
  -- walled room): wallRaised stores the walled edge's LONG dir for this room.
  local walled = S.wallRaised and MAP.current and S.wallRaised[MAP.current]
  walled = (type(walled) == "string" and MAP.normDir and MAP.normDir(walled)) or nil
  -- Sorted for the same reason the lava exit chooser is (v4.7.254): an unordered scan means
  -- the same room can tumble a different way on different runs, which is unreadable in a log.
  local dirs = {}
  for d in pairs(room.exits) do dirs[#dirs + 1] = d end
  table.sort(dirs)

  -- THE BEST DOOR, NOT THE FIRST ONE (v4.7.378). This used to return the first acceptable exit in
  -- sorted order. From a death: two last-resort escapes both went `e`, alphabetically, into rooms
  -- we had never cleared -- the second held a monstrosity of flesh that flattened us on arrival.
  -- Now a room we have cleared beats a room we have only seen, and both beat an unexplored one
  -- (S._exitRank). Sorted order still breaks ties, so the same room still picks the same door.
  local fallback, best, bestRank
  for _, d in ipairs(dirs) do
    -- Lava is excluded OUTRIGHT, not merely deprioritised like the forward and walled edges:
    -- tumbling into 6,874 unblockable is worse than any fight we are fleeing (v4.7.256).
    if MAP.OFFSETS and MAP.OFFSETS[d] and not (M.edgeIsLava and M.edgeIsLava(MAP.current, d)) then
      if d ~= fwd and d ~= walled then
        local rank = S._exitRank(MAP.shortDir(d))
        if not best or rank < bestRank then best, bestRank = MAP.shortDir(d), rank end
      else
        fallback = MAP.shortDir(d)
      end
    end
  end
  return best or fallback
end

-- 1 = a visited room we did not just flee (cleared: the sweep leaves a room only once it is
-- clear), 2 = a visited room we just fled or are fighting in, 3 = unexplored (anything at all).
local RANK_LABEL = { "a cleared room", "a room we just left", "unexplored" }
function S._exitRank(dirShort)
  local MAP = M.map
  local dest = exitDest(dirShort)
  local r = dest and MAP and MAP.rooms and MAP.rooms[dest]
  if not (r and r.visited) then return 3 end
  local f = S._fled
  local fledHere = f and f.room == dest and (now() - (tonumber(f.at) or 0)) < (tonumber(S.FLED_MEMORY) or 30)
  if fledHere or dest == S.swarmRoom then return 2 end
  return 1
end
function S._exitRankLabel(dirShort) return RANK_LABEL[S._exitRank(dirShort)] end

-- Is HP into panic territory? EITHER line triggers -- see the panicHp note in _cfg.
-- `hp` is a percentage; `ataxia.vitals.hp` is the absolute reading the floor compares.
function S._panicHpHit(hp)
  hp = tonumber(hp) or hpp()
  if hp <= S.panicLine() then return true end
  local floor = S.panicFloor()
  if floor <= 0 then return false end
  local raw = (ataxia_effHp and ataxia_effHp()) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hp)
  -- A missing or blackout reading must never fake a panic: 0 here means "unknown", and
  -- the percentage branch above is already the general safety net.
  if not raw or raw <= 0 then return false end
  return raw <= floor
end

-- ---------------------------------------------------------------------------
-- VITALISING TINCTURE (v4.7.241)
-- ---------------------------------------------------------------------------
-- "Imbibing a nutritional formulation heals you for 33% of your maximum health. This effect
-- has a 20 second cooldown."
--
-- A THIRD of maximum health on a twenty-second cooldown is the largest single heal available
-- anywhere in this system -- roughly 6,000 at the pools these fights run at -- and the escape
-- ladder did nothing with it. Every death log in this project ends with the ladder retreating
-- correctly and losing the race anyway; this is the one lever that changes the arithmetic
-- rather than the geometry.
--
-- THE COMMAND IS NOT SHIPPED, DELIBERATELY. I do not know what actually imbibes a nutritional
-- formulation, and guessing a command is how bare `BOONS` (v4.7.203) and bare `PERFORMANCE`
-- (v4.7.209) shipped as no-ops that ate real behaviour for a release each. So
-- `ataxia.mnemosyne.tinctureCmd` defaults to nil and the whole thing stays inert until it is
-- set -- with a one-time nudge when the boon is claimed, so it cannot be silently forgotten.
S.TINCTURE_CD = 20

function S._tinctureReady()
  if not mnemVitalisingTincture then return false end
  local cmd = ataxia and ataxia.mnemosyne and ataxia.mnemosyne.tinctureCmd
  if type(cmd) ~= "string" or cmd == "" then return false end
  local at = tonumber(ataxiaTemp and ataxiaTemp.tinctureAt) or 0
  return (now() - at) >= (tonumber(S.TINCTURE_CD) or 20)
end

-- Fire it if it is worth firing. `hp` is a percentage. Returns true when sent.
function S._maybeTincture(hp)
  if not S._tinctureReady() then return false end
  hp = tonumber(hp) or hpp()
  local s = S._cfg()
  -- At or below the ESCAPE threshold: the same line that says "this fight is going badly".
  -- Not the panic floor -- by then we are leaving anyway and a heal we could have had ten
  -- seconds earlier is a heal we did not get.
  if hp > S.escapeLine() then return false end
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.tinctureAt = now()
  send(ataxia.mnemosyne.tinctureCmd)
  S._decide("tincture", "<pale_green>TINCTURE<reset> (" .. hp .. "% hp) -- +33% max health.")
  return true
end

-- IS THE SHED READY? (2026-11-30) Every gate of the panic tumble, side-effect-free, so the basher's
-- last stand and the equilibrium predicate (ataxia_escapeOwnsEq) ask the SAME question the panic
-- acts on. `dyingFast` lifts the HP line: the DYING FAST retreat sheds too (below). Returns the
-- direction, or nil, the reason, and true when the reason is worth a decision row (a refusal that
-- happens on most prompts -- no boon, health fine -- is not).
function S.panicTumbleReady(hp, dyingFast)
  hp = tonumber(hp) or hpp()
  local s = S._cfg()
  if s.panic == false then return nil, "the panic is off (mnem swarm panic)" end
  if not S._shedsPursuers() then return nil, "no Roll Hide or Terror of the Skies" end
  -- Already out and healing: a second tumble sheds nothing (Roll Hide shed them the first
  -- time) and only walks us further from the sweep. Without this the 10s cooldown was the
  -- only thing between a slow heal and a tumble every ten seconds, wandering the ripple.
  if S.state == "recovering" then return nil, "already out and healing" end
  -- ONE RETREAT (v4.7.482). The death log's first second tumble was this one: 0.5s after an escape
  -- landed in an EMPTY room, and it went back into the room we had just fled.
  if S._spentRefuses() then return nil, "we already left one room" end -- 2026-11-20: unless recklessness hid our health
  if not dyingFast and not S._panicHpHit(hp) then return nil, "health " .. hp .. "% is above the panic floor" end
  local what = dyingFast and "dying fast" or "panic floor"
  if S._lastPanicAt and (now() - S._lastPanicAt) < PANIC_COOLDOWN then
    return nil, what .. " at " .. hp .. "%, but the last panic was "
      .. string.format("%.1f", now() - S._lastPanicAt) .. "s ago (cooldown " .. PANIC_COOLDOWN .. "s)", true
  end
  -- ONE OWNER AT THE PANIC (2026-11-30). A last stand that started (no tumble was ready then) owns
  -- the moment: the tumble's `cq all` would delete the queued shield, as it did at 10:08:28.75.
  if S._standOwnsMove() then
    return nil, what .. ", but a last stand holds: the shield owns this moment", true
  end
  local dir = S._panicDir()
  if not dir then return nil, what .. ", but no exit to tumble through", true end
  -- Already tumbling: a second tumble cancels the first (v4.7.243). The one in flight IS the
  -- panic; let it land rather than restarting the clock on it.
  if S.moveLocked() then return nil, what .. ", but a tumble is already in flight", true end
  return dir
end

-- `dyingFast` (2026-11-30, the maintainer: "Roll Hide first for a dying-fast retreat"): the DYING
-- FAST retreat takes the shed, not a mountjump, whenever it is ready. The Dyissan death mountjumped at
-- 65% and all five followed within 0.5 s; Roll Hide was up and was spent only at 23%. It is the same
-- move as the panic: it spends the one retreat on its landing exactly as the mountjump would have, so
-- the later panic is no worse off than after a mountjump, and better (we land alone). The latch comes
-- back as it always does: an empty room and fit, or the recovery's end.
function S._maybePanic(hpNow, dyingFast)
  local hp = tonumber(hpNow) or hpp()
  local s = S._cfg()
  -- A stale last stand (its round never ran to end it) must not refuse the panic: ask the basher's
  -- own reader first, which ends a stand that is over.
  if ataxiaTemp and ataxiaTemp.lastStandAt and ataxiaBasher_lastStandHolding then pcall(ataxiaBasher_lastStandHolding) end
  local dir, notWhy, worth = S.panicTumbleReady(hp, dyingFast)
  if not dir then
    if worth then S._why("hold", notWhy, "panic") end
    return false
  end
  S._lastPanicAt = now()
  sendNoted("cq all", "the panic tumble")
  local cmd = S._shedCmd(dir)
  local tumbling = cmd:sub(1, 7) == "tumble "
  -- Land for the Terror step too: the recovery that follows is a GROUND recovery (recoverGround),
  -- and reset() would not leave us airborne anyway.
  if S.flying then
    -- TUMBLE is a ground action: land FIRST or the tumble is rejected mid-kite and the
    -- panic (plus its cooldown) is wasted exactly when it matters most.
    send("land")
    S.flying = nil
  end
  -- Tear down BEFORE queueing the escape: reset() flushes the queue when a tactic was
  -- active, and that flush must never land on top of our tumble.
  S.reset("panic tumble")
  S._spendExemption(dir) -- 2026-11-20 / v4.7.514: a tumble on an exemption says why (reckless: used up)
  S._noteEscape(M.map and M.map.current) -- v4.7.482: its landing spends the one retreat too; 2026-12-07: a judged return
  -- 2026-12-04: count the panics out of this room; from the second, the sweep holds its door (008 M._panicHeld).
  if M._notePanicRoom then M._notePanicRoom(M.map and M.map.current) end
  -- Free-queued, not raw: at panic HP the balance is usually spent mid-round, and a raw
  -- tumble would be rejected. The free queue fires it the instant we're able -- and the
  -- hold is re-armed so the next attack dispatch's `queue addclearfull` (sub-second via
  -- gmcp vitals) cannot wipe the queued tumble while we wait. Self-clears in HOLD_TIMEOUT;
  -- a few gated swings while fleeing at panic HP is a feature, not a cost.
  ataxiaTemp.swarmHold = true
  if S._holdT then pcall(killTimer, S._holdT) end
  S._holdT = tempTimer(HOLD_TIMEOUT, function()
    S._holdT = nil
    ataxiaTemp.swarmHold = nil
  end)
  S.escapeOn("panic tumble") -- v4.7.243: stop swinging until we are out
  S._queueMove({ "stand", cmd }) -- one entry (v4.7.515)
  S._noteTumbleSent(cmd)
  S._watchMove(dir, function()
    S._queueMove({ "stand", cmd })
    S._noteTumbleSent(cmd)
  end, (legMoveVerb({ cmd }, dir)))
  -- HEAL WHERE WE LANDED, then go back in (user, 2026-08-06: "the denizens wont follow so we
  -- can use this to our advantage to heal up and then do hit and run tactics").
  --
  -- The tumble used to hand straight back to the explorer at `idle`, and the swarmHold
  -- self-cleared in HOLD_TIMEOUT -- so within about eight seconds we NAVIGATED BACK INTO THE
  -- ROOM WE HAD JUST FLED, still at panic HP. Roll Hide's whole value is that the room we land
  -- in is quiet; spending that on an immediate return threw the boon away.
  --
  -- So the tumble now enters the same recovery state the escape ladder uses -- navigation and
  -- attack dispatch held until recoverAt% AND affliction-free -- with recoverGround set,
  -- because unlike the hover this one is standing on the floor and is NOT untouchable.
  S.state = "recovering"
  S.recoverGround = true
  S.recoverStarted = now()
  S._armRecoverHold()
  -- Self-ticking, like the hover: a recovery must never wait on an outside event to notice
  -- it has healed.
  if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
  local head = (dyingFast and not S._panicHpHit(hp)) and ("DYING FAST (" .. hp .. "% hp)") or ("PANIC (" .. hp .. "% hp)")
  S._decide("panic", "<indian_red>" .. head .. "<reset> -- "
    .. (tumbling and "Roll Hide tumble" or "Terror of the Skies: leaving") .. " <cyan>" .. dir
    .. "<reset> sheds all pursuers; healing to " .. s.recoverAt .. "% before going back in.")
  return true
end

-- THE BASHER ASKS THE PANIC FIRST (2026-11-30). The basher's gmcp.Char.Vitals handler runs BEFORE
-- S.onVitals, and its round is `queue addclearfull`: with equilibrium up the cast runs at once, and
-- our panic's `cq all` a few milliseconds later cannot take it back. So the danger level
-- (ataxiaBasher_dangerLevel, no-flee branch) calls this before it attacks, disengages or starts a
-- last stand: at the panic floor, or dying fast (now or within the memory), a ready shed tumbles now
-- and the round waits. The SAME _maybePanic as the swarm's own two callers, so whoever runs first
-- acts and the others find the move in flight. Returns true when a panic tumble was started now,
-- and its reason.
function S.panicFirst(hp)
  if not S._enabled() then return false, "the swarm is off" end
  hp = tonumber(hp) or hppFresh()
  if not hp or hp <= 0 then return false, "health unknown" end
  local floor = S._panicHpHit(hp)
  local dying = (not floor) and S._dyingFast() and true or false
  if not (floor or dying) then return false, "not at the panic floor and not dying fast" end
  -- The same rule as S.onVitals: the dying-fast shed replaces no escape of ours already under way.
  if dying and S._escapeOwns() then return false, "an escape is already under way" end
  if S._maybePanic(hp, dying) then return true, (dying and "dying fast" or "the panic floor") .. ": the shed goes first" end
  return false, "no shed ready"
end

-- ---------------------------------------------------------------------------
-- NOTHING SPENDS THE EQUILIBRIUM WHILE AN ESCAPE WAITS (2026-11-30, the Dyissan death)
-- ---------------------------------------------------------------------------
-- 10:08:27.7: a class-cure bloodboil (the prompt heartbeat, can(x)/003 ataxia_loadCureHeartbeat:
-- "Equilibrium used: 3.12s") took the equilibrium seconds before the last stand's shield and the
-- panic tumble both needed it; both waited for it, and we died at 10:08:30.2 with it still down.
-- THE ONE PREDICATE every optional equilibrium spender asks. Returns true, the reason and a kind:
--   "escape"  escape mode is on (an escape is leaving the room)
--   "pull"    a pull's hit is the next round (the round itself is allowed: it carries the step)
--   "tumble"  a tumble is in flight (the move lock)
--   "retreat" a retreat is queued and has not landed
--   "stand"   a last-stand shield waits for the equilibrium (its own resend is allowed)
--   "player"  the player's ESCAPE waits to leave (ataxia_playerOutWaits, at most OUT_WAIT s)
--   "dying"   DYING FAST within the memory (S.dyingFastRecent), whether or not a retreat is left:
--             the last stand's shield or the next escape (a reckless reveal, a lethal hit) needs it
--   "panic"   at the panic floor with the shed ready (S.panicTumbleReady)
-- `activeOnly` asks only the first five, the ones where the escape is already under way. The basher's
-- round uses that: for "dying" and "panic" the danger level ACTS (S.panicFirst, S.disengage) instead
-- of waiting, so a round is never held for an escape that never starts (Silent gates rule 3); for
-- "player" the round holds its attacks below the danger level (basher/001). The optional spenders (the
-- class cure, the Hot Springs heal, a DIAGNOSE) honour all eight: holding them costs a cure or a heal
-- for at most `dyingFastMemory` seconds, never a move.
-- Side-effect-free. Nil-safe for a caller in another file (`if ataxia_escapeOwnsEq then`).
function ataxia_escapeOwnsEq(activeOnly)
  local T = ataxiaTemp or {}
  -- A recovery hover that is UP is out of the fight (escape mode lives on to ESCAPE_MODE_MAX there,
  -- because the room number does not change): its Hot Springs heal and DIAGNOSE go on.
  if S.state == "recovering" and not S.recoverGround and S.flying and (S.flightConfirmed or S._gmcpFlying()) then
    return false
  end
  -- Escape mode in ANOTHER room than the one it was armed in has landed: the arrival tick can run
  -- before S.escapeCheckRoom lifts it (handler order), and its DIAGNOSE must not wait for nothing.
  local cur = M.map and M.map.current
  if T.escapeMode and not (T.escapeRoom ~= nil and cur ~= nil and cur ~= T.escapeRoom) then
    return true, "escape mode: an escape is leaving the room", "escape"
  end
  if S.pullHitPending() then return true, "a pull's hit is the next round, and its step out rides it", "pull" end
  if S.moveLocked() then return true, "a tumble is in flight", "tumble" end
  if S._retreatInFlight() then return true, "a retreat is queued and has not landed", "retreat" end
  if S._standOwnsMove() then
    return true, "a last-stand shield waits for the equilibrium", "stand"
  end
  if activeOnly then return false end
  if not S._enabled() then return false end
  -- THE PLAYER'S ESCAPE WAITS TO LEAVE (2026-12-04 review): the optional spenders wait with it. Not in
  -- `activeOnly`: the round asks that ABOVE the danger level's shield, and the wait must not hold the
  -- shield; the round holds its attacks for the wait itself, below it (basher/001 attackRound).
  local outWait = ataxia_playerOutWaits and ataxia_playerOutWaits()
  if outWait then return true, "the player's ESCAPE waits to leave: " .. outWait, "player" end
  -- The Magi kite owns its own moves and casts (mnemosyne/018); it never runs while dying fast.
  local K = M.magiKite
  if K and K.active and K.active() then return false end
  local recent, ago = S.dyingFastRecent()
  if recent then
    return true, string.format("DYING FAST %.1fs ago: the escape goes first", ago or 0), "dying"
  end
  local hp = hppFresh()
  if hp and hp > 0 and S._panicHpHit(hp) and S.panicTumbleReady(hp) then
    return true, "at the panic floor (" .. hp .. "%) with the shed ready", "panic"
  end
  return false
end

-- ---------------------------------------------------------------------------
-- SECLUSION (Jester boon, v4.7.385)
-- ---------------------------------------------------------------------------
-- "Returning to a hermit cures you of all afflictions and restores you to 200% of your maximum
-- health. Not effective in the same location. This effect can only occur once per ripple."
--
-- The explorer ACTIVATEs the hermit in the holding room on the descent (008, `_exploreMove`).
-- Here we cash it in: FLING HERMIT AT GROUND (AB 608, 3.00s of BALANCE) teleports us back to the
-- holding room, which is exactly the "leave AND heal" the ladder otherwise needs two steps for.
-- User: at the PANIC FLOOR only (`S._panicHpHit` -- panicAt% or the absolute panicHp), so it does
-- NOT need Roll Hide, and it outranks the tumble when both are held.
--
-- THE FLING AND ARRIVAL LINES ARE UNCAPTURED, so the landing is the first gmcp.Room.Info after the
-- send (we send nothing else meanwhile; attacks are held), plus a changed room number when dead
-- reckoning is off. A fling that never lands (no card, refused) times out after SECLUSION_WAIT and
-- stays SPENT for the ripple, so the next prompt falls through to the tumble or the ladder rather
-- than re-throwing a dead card.
S.SECLUSION_WAIT = 8

function S._seclusionReady()
  local MAP = M.map
  if not mnemSeclusion then return false end
  if not M._hermitRipple then return false end -- never activated this ripple
  local t = ataxiaTemp or {}
  if t.seclusionUsed or t.seclusionSentAt then return false end
  if S._bound() then return false end
  -- "Not effective in the same location."
  if t.seclusionRoom ~= nil and MAP and MAP.current == t.seclusionRoom
     and not (MAP.drActive and MAP.drActive()) then
    return false
  end
  return true
end

function S._maybeSeclusion(hpNow)
  local MAP = M.map
  if not S._seclusionReady() then return false end
  local hp = tonumber(hpNow) or hpp()
  if not S._panicHpHit(hp) then return false end
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.seclusionUsed = true
  ataxiaTemp.seclusionSentAt = now()
  ataxiaTemp.seclusionFrom = MAP and MAP.current
  S._lastEmergencyAt = now()
  sendNoted("cq all", "the Seclusion fling")
  if S.flying then send("land"); S.flying = nil end
  S.reset("seclusion")
  -- Hold the dispatcher (the panic tumble's reasoning): the next attack's addclearfull would
  -- otherwise wipe the queued fling while we wait for balance.
  ataxiaTemp.swarmHold = true
  if S._holdT then pcall(killTimer, S._holdT) end
  S._holdT = tempTimer(HOLD_TIMEOUT, function()
    S._holdT = nil
    ataxiaTemp.swarmHold = nil
  end)
  S.escapeOn("seclusion")
  if S._seclusionT then pcall(killTimer, S._seclusionT) end
  S._seclusionT = tempTimer(S.SECLUSION_WAIT, function()
    S._seclusionT = nil
    if ataxiaTemp.seclusionSentAt then
      ataxiaTemp.seclusionSentAt = nil
      S._decide("hold", "<indian_red>SECLUSION<reset> -- the hermit fling never landed; spent for this ripple.", "seclusion")
    end
  end)
  S._queueMove({ "stand", "fling hermit at ground" }) -- one entry (v4.7.515)
  S._decide("seclusion", "<indian_red>PANIC (" .. hp .. "% hp)<reset> -- <gold>SECLUSION<reset>: flinging the hermit home"
    .. " (cure all, 200% health), then straight back down.")
  return true
end

-- Called from the explorer's gmcp.Room.Info handler (008) BEFORE it decides anything. Returns
-- true when this event was the hermit landing and it has been handled.
function S.onSeclusionRoom()
  local MAP = M.map
  local t = ataxiaTemp
  if not (t and t.seclusionSentAt) then return false end
  if (now() - t.seclusionSentAt) > S.SECLUSION_WAIT then t.seclusionSentAt = nil; return false end
  local dr = MAP and MAP.drActive and MAP.drActive()
  if not dr and MAP and MAP.current ~= nil and MAP.current == t.seclusionFrom then return false end
  t.seclusionSentAt = nil
  if S._seclusionT then pcall(killTimer, S._seclusionT); S._seclusionT = nil end
  -- Under dead reckoning the holding room sits on the origin cell (`down` carries no 2-D step).
  -- The descent's own exits line then replaces whatever the holding room wrote there.
  if dr and MAP.drResetPos then MAP.drResetPos() end
  S.escapeOff()
  ataxiaTemp.swarmHold = nil
  if S._holdT then pcall(killTimer, S._holdT); S._holdT = nil end
  S._decide("go back down", "<gold>SECLUSION<reset> -- home, healed; going back down.")
  if M.explore and M.explore.on and M._exploreMove then
    M.explore.moving = false
    M._exploreMove("down")
  end
  return true
end

-- ---------------------------------------------------------------------------
-- A TUMBLE THAT NEVER LANDED (v4.7.233)
-- ---------------------------------------------------------------------------
-- Death log, 2026-08-07:
--
--   You begin to tumble agilely to the north.
--   ... [ shiv PAR dis ]        <- paralysed, still in the room
--   ... You have been slain by a HaHaHa lancer.
--
-- "You begin to tumble agilely to the north." is the START of a two-stage action, not its
-- completion. Paralysis (or prone, or a stun) between the two halves cancels it and we simply
-- stay put -- and NOTHING checked. The panic tumble is a raw free-queued send with no
-- confirmation of any kind, so the one move the anti-death ladder depends on was the only move
-- in this module that could fail silently.
--
-- Confirmation is the ROOM CHANGING. Not a success line -- the game prints several depending
-- on how the tumble ends, and picking one to trust is how triggers ship dead here. If the room
-- number is the same `TUMBLE_CONFIRM` seconds later, the tumble did not happen: re-send it,
-- with `stand` in front (prone is one of the two things that cancels it) and bounded retries
-- so a genuinely stuck character cannot spin forever.
-- 5s, not 2 (v4.7.234). The user timed a REAL tumble: start 11:52:29.160, "You tumble out of
-- the room." at 11:52:33.178 -- FOUR SECONDS. The 2s window shipped in v4.7.233 would have
-- fired mid-tumble, re-sending a move that was working and landing us two rooms away or
-- burning the queue on a duplicate. A retry window shorter than the action it is guarding is
-- not a safety net, it is a second bug.
--
-- This is only the FALLBACK now: "You tumble out of the room." is the game's own completion
-- line and confirms it directly (trigger misc_alerts/005). The timer covers the case where
-- that line never arrives at all -- which is exactly the paralysis case that started this.
S.TUMBLE_CONFIRM = 5          -- seconds to allow a tumble to land before re-sending
S.TUMBLE_RETRIES = 2          -- re-sends before giving up and letting the ladder decide
S.PULL_RETRIES   = 2          -- re-sends of a lost tactical retreat before handing back
S.ARRIVE_SETTLE   = 1.5       -- seconds after a tumble resolves before denizensHere is trusted
S.ESCAPE_MODE_MAX = 12        -- hard cap on escape mode, so it can never wedge the basher

-- ---------------------------------------------------------------------------
-- MOVEMENT LOCK (v4.7.243)
-- ---------------------------------------------------------------------------
-- User: "If we tumble and then leap or walk in a direction it cancels the tumble."
--
-- A tumble takes ~4 seconds between "You begin to tumble agilely to the <dir>." and "You tumble
-- out of the room.", and any other movement inside that window CANCELS it. We were doing this
-- to ourselves: a Roll Hide pull tumble leaves `S.state == "pulling"`, so `S.onVitals` stays
-- live and two seconds later fires `cq all` + `_beginEscape` -> `stand;leap <dir>`. Three other
-- paths can do the same -- the tick's low-HP escape, the tick's panic branch, and the pull
-- retry -- and the ice-slip recovery re-sends a bare walk on top.
--
-- So movement is SERIALISED: while a tumble is in flight, no code path may send another move.
-- The state already exists (`ataxiaTemp.tumbleDir`, armed by `S.onTumbleStart`, cleared by
-- `S.onTumbleDone` on the game's own completion line or the TUMBLE_CONFIRM fallback) -- this
-- only reads it, so there is no second lifecycle to keep in sync.
--
-- HEALING IS NOT MOVEMENT and is deliberately outside the lock: `_maybeTincture` must still
-- fire while we are tumbling, because that is exactly when we need it.
function S.moveLocked()
  return (ataxiaTemp and ataxiaTemp.tumbleDir ~= nil) or false
end

-- ---------------------------------------------------------------------------
-- ESCAPE MODE (v4.7.243)
-- ---------------------------------------------------------------------------
-- User: "We should've stopped attacking here and put a priority on leaving the room."
--
-- We swung Valafar at 1024 HP of an ~18,700 pool. The existing suppression is three ad-hoc
-- holds (swarmHold 8s, bardComposeHold 3s, phialHold 4s) armed inconsistently -- `_beginReenter`
-- and `_beginPull`'s fallback arm nothing at all -- and each is really "protect this one queued
-- command", not "we are leaving".
--
-- This is the single authoritative answer to "are we trying to get out?". Set on entry to every
-- escape decision, cleared when the room actually CHANGES (the only real evidence we got out),
-- on reset, or at ESCAPE_MODE_MAX so a wedged escape cannot mute the basher forever.
function S.escapeOn(why)
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.escapeMode = true
  S._leftAt = now() -- 2026-11-30: an escape that starts answers the dying-fast memory (S.dyingFastRecent)
  ataxiaTemp.escapeRoom = M.map and M.map.current
  if S._escapeT then pcall(killTimer, S._escapeT) end
  S._escapeT = tempTimer(tonumber(S.ESCAPE_MODE_MAX) or 12, function()
    S._escapeT = nil
    if ataxiaTemp and ataxiaTemp.escapeMode then
      ataxiaTemp.escapeMode = nil
      -- ONLY SAY "SWINGING" IF WE WILL (v4.7.321). The death log printed "swinging again" twice
      -- while the recovery hold was still being refreshed every tick -- we did not swing again at
      -- all. Same class as v4.7.314's banner that was never true.
      if ataxiaTemp.swarmHold or ataxiaTemp.phialHold or ataxiaTemp.bardComposeHold then
        S._echo("<grey>escape mode expired -- another hold still keeps attacks off (" .. tostring(S.state) .. ").")
      else
        S._echo("<grey>escape mode expired -- swinging again.")
      end
    end
  end)
  if why and not S._escapeAnnounced then
    S._escapeAnnounced = true
    S._decide("escape mode", "<indian_red>ESCAPE MODE<reset> -- attacks held until we are out (" .. why .. ").")
  end
end

function S.escapeOff()
  if ataxiaTemp then ataxiaTemp.escapeMode = nil; ataxiaTemp.escapeRoom = nil end
  if S._escapeT then pcall(killTimer, S._escapeT); S._escapeT = nil end
  S._escapeAnnounced = nil
end

-- Called from the arrival path: the room number changing is the only real proof we left.
function S.escapeCheckRoom()
  -- The move watch ends on arrival (v4.7.515), escape mode or not.
  local w = S._moveWatch
  if w and M.map and M.map.current ~= w.room then S._stopMoveWatch("arrived") end
  if not (ataxiaTemp and ataxiaTemp.escapeMode) then return end
  local cur = M.map and M.map.current
  if cur and ataxiaTemp.escapeRoom and cur ~= ataxiaTemp.escapeRoom then
    S.escapeOff()
  end
end

function S.onTumbleStart(dir)
  if type(dir) ~= "string" or dir == "" then return end
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return end
  local MAP = M.map
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.tumbleDir = dir
  ataxiaTemp.tumbleFrom = MAP and MAP.current
  ataxiaTemp.tumbleTries = tonumber(ataxiaTemp.tumbleTries) or 0
  -- A retreat that waited in the queue (impaled, off balance) is leaving only now: restart its
  -- "never left, forget it" clock, or a long wait loses the landing (v4.7.483).
  local r = S._retreat
  if r and not r.landedAt and r.from == (MAP and MAP.current) then r.at = now() end
  if S._tumbleT then pcall(killTimer, S._tumbleT) end
  S._tumbleT = tempTimer(S.TUMBLE_CONFIRM, function()
    S._tumbleT = nil
    S._tumbleCheck()
  end)
end

-- Shared by the CONFIRM-timer fallback and the game's own cancellation line. `why` only
-- changes the echo -- the response to "that tumble did not happen" is the same either way.
function S._tumbleRetry(why)
  local tries = (tonumber(ataxiaTemp.tumbleTries) or 0) + 1
  if tries > S.TUMBLE_RETRIES then
    S._decide("hand back", "<indian_red>tumble failed " .. S.TUMBLE_RETRIES .. "x<reset> -- handing back to the ladder.")
    return S.onTumbleDone()
  end
  ataxiaTemp.tumbleTries = tries
  -- Free-queued and stand-first, exactly as the panic sends it: the two things that cancel a
  -- tumble are prone and a lost balance, and this covers both. One entry (v4.7.515).
  S._queueMove({ "stand", "tumble " .. ataxiaTemp.tumbleDir })
  S._noteTumbleSent("tumble ") -- v4.7.513
  S._decide("tumble again", "<indian_red>" .. (why or "tumble did not land") .. "<reset> -- retry "
    .. tries .. "/" .. S.TUMBLE_RETRIES .. " <cyan>" .. ataxiaTemp.tumbleDir .. "<reset>.")
  if S._tumbleT then pcall(killTimer, S._tumbleT) end
  S._tumbleT = tempTimer(S.TUMBLE_CONFIRM, function()
    S._tumbleT = nil
    S._tumbleCheck()
  end)
end

function S._tumbleCheck()
  local MAP = M.map
  if not ataxiaTemp or not ataxiaTemp.tumbleDir then return end
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return S.onTumbleDone() end
  -- Moved: the tumble landed. Nothing to do.
  if not MAP or MAP.current ~= ataxiaTemp.tumbleFrom then return S.onTumbleDone() end
  S._tumbleRetry("tumble did not land (still in the same room)")
end

-- ---------------------------------------------------------------------------
-- THE GAME TELLS US WHEN A TUMBLE FAILS (v4.7.245)
-- ---------------------------------------------------------------------------
-- "You cease your tumbling." -- captured live 2026-08-10.
--
-- The trigger for this line has existed for a long time (misc_alerts/003) and did two
-- things: print a banner and `cq all`. It never told the swarm, so a cancelled tumble was
-- invisible to the one system that cared. The state machine then sat on `tumbleDir` until
-- the TUMBLE_CONFIRM fallback expired -- and because v4.7.243 made that state a MOVEMENT
-- LOCK, those seconds became seconds in which nothing could move at all.
--
-- The user's log measures the cost exactly: cancel at 11:40:41.115, retry at 11:40:45.938.
-- FOUR AND A HALF SECONDS standing at 14% HP in a burning room, waiting out a timer, while
-- the line that said "this failed" had already been printed and highlighted.
--
-- A fallback timer is for when the game says NOTHING. When it says something, use it.
function S.onTumbleCanceled()
  if not (ataxiaTemp and ataxiaTemp.tumbleDir) then return end
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return S.onTumbleDone() end
  if S._tumbleT then pcall(killTimer, S._tumbleT); S._tumbleT = nil end
  S._tumbleRetry("tumble CANCELLED")
end

function S.onTumbleDone()
  if S._tumbleT then pcall(killTimer, S._tumbleT); S._tumbleT = nil end
  if ataxiaTemp then
    ataxiaTemp.swarmTumbleSentAt = nil -- v4.7.513: no tumble on its way any more
    -- Stamp only when a tumble was actually being tracked, so S.reset()'s unconditional call
    -- cannot fake an arrival and open a settle window over a room we never left.
    if ataxiaTemp.tumbleDir then S.tumbleResolvedAt = now() end
    ataxiaTemp.tumbleDir, ataxiaTemp.tumbleFrom, ataxiaTemp.tumbleTries = nil, nil, nil
  end
end

-- THE HOT SPRINGS HEAL WHILE WE WAIT (2026-11-29; user: "we should be using this in all situations
-- that we can"). A recovery (hover or ground) and the funnel's empty wait hold the attack, so our
-- equilibrium idles: bloodboil takes it when ataxiaBasher_magiHotSpringsHeal (basher/001) says the heal
-- is worth a cast. ataxiaBasher_magiHotSpringsCast sends one `eq` queue entry only with balance and
-- equilibrium up (it runs at once; the recovery hold keeps every `queue addclearfull` round away
-- anyway), and never the `free` queue, so a queued `lvmove` fly or tumble is not deleted. Not while
-- anything moves us (a tumble landing, a retreat still queued, lava), and not while a hover's fly has
-- no airborne evidence: the fly waits for balance and equilibrium, and the cast would keep us on the
-- ground 3.4 s longer. Returns true when it cast. A refusal is recorded once per kind (digits masked).
function S._hotSpringsWait(site)
  if not (magiHotSprings and ataxiaBasher_magiHotSpringsCast) then return false end
  local hold
  if S.moveLocked() then hold = "a tumble is landing"
  elseif M.roomLava and M.roomLava() then hold = "standing in lava: the lava escape owns the queue"
  elseif S._retreatInFlight() then hold = "our retreat is still queued"
  elseif S.flying and not (S.flightConfirmed or S._gmcpFlying()) then hold = "the fly is not up yet" end
  local cast, why = false, hold
  if not hold then
    local okB, c, w = pcall(ataxiaBasher_magiHotSpringsCast, site)
    if okB then cast, why = c, w else why = "error: " .. tostring(c) end
  end
  if cast then
    S._hsSaid = nil
    S._echo("<cyan>bloodboil<reset> -- the Hot Springs heal " .. tostring(site) .. " (" .. tostring(why) .. ").")
    return true
  end
  local key = tostring(site) .. tostring(why):gsub("%d", "")
  if S._hsSaid ~= key then
    S._hsSaid = key
    S._why("hold", "no bloodboil " .. tostring(site) .. ": " .. tostring(why), "bloodboil")
  end
  return false
end

-- Keep the attack-dispatch hold alive while we hover to recover -- refreshed every
-- recovery tick so the HOLD_TIMEOUT self-clear can't expose us mid-hover.
function S._armRecoverHold()
  ataxiaTemp.swarmHold = true
  if S._holdT then pcall(killTimer, S._holdT) end
  S._holdT = tempTimer(HOLD_TIMEOUT, function()
    S._holdT = nil
    ataxiaTemp.swarmHold = nil
  end)
end

-- Low-HP escape ladder (user-driven design after the cave-bat death: at low HP the
-- no-flee "shield in place" answer FAILS -- touch shield needs an arm, and broken arms
-- are exactly what a chip-down death looks like). Outdoors: FLY and hover untouchable
-- while curing (works with every limb broken); indoors: retreat to the previous cleared
-- room and cure while fighting the trickle. No route indoors -> the old shield behavior
-- stands. Triggers on HP alone -- the cave-bat death had only TWO mobs (below the swarm
-- threshold), so mob count must not gate this.
-- Deluge affix: every room is underwater -- FLY is impossible, so the escape ladder
-- and the fly-kite must take their GROUNDED branches instead of wedging on a
-- rejected fly (queued fly fails silently; the "recovering" state would then hover
-- on the ground, attack-gated, until the 60s cap).
-- Two things make flight unavailable in the tower:
--   * the DELUGE affix ("All rooms are underwater") -- the whole ripple;
--   * a denizen that DRAGS US BACK DOWN ("A tentacle shoots up from the ground,
--     wraps itself around you, and drags you back to earth.") -- per-ripple, because
--     the thing that yanked us lives on this ripple and will do it again.
-- Either way FLY is a trap rather than an escape, and the ladder must fall through
-- to the grounded retreat instead of wedging on a fly that never sticks.
-- BOUND MEANS GROUNDED (v4.7.321, from a death). The ladder re-entered the hover while WEBBED:
-- `fly` was refused ("Sticky strands of webbing prevent you from moving."), yet the recovery state
-- and its attack hold were armed anyway, and we sat gated on the ground until we died. Nothing that
-- binds or paralyses us lets us take off.
local FLY_BLOCKERS = { "webbed", "entangled", "transfixation", "impaled", "paralysis",
                       "bound", "daeggerimpale" } -- the last two: the writhe list (001 prios)
-- True and the affliction's name (2026-12-01: a held step out says what holds it), or false.
function S._bound()
  local a = ataxia and ataxia.afflictions
  if not a then return false end
  for _, k in ipairs(FLY_BLOCKERS) do if a[k] then return true, k end end
  return false
end
-- Queries pass true; only a caller choosing a flight announces the once-per-ripple refusal.
function S._canFly(quiet)
  if S._cfg().fly == false then return false, "swarm fly is off" end
  -- Like _preyAffix: exact current-ripple membership, never a substring or run history.
  if M.runHasAffix and M.runHasAffix("Airborne") then
    local reason = "airborne affix: every denizen flies -- no fly this ripple"
    local said = ataxiaTemp and ataxiaTemp.swarmAirborneSaid
    local ripple = M.run and M.run.ripple
    if not quiet and (not said or said.run ~= M.run or said.ripple ~= ripple) then
      ataxiaTemp = ataxiaTemp or {}
      ataxiaTemp.swarmAirborneSaid = { run = M.run, ripple = ripple }
      S._decide("no fly", reason, "fly")
    end
    return false, reason
  end
  if mnemDeluge then return false, "Deluge: every room is underwater" end
  if S.grounded then return false, "flight is unsafe on this ripple" end
  local bound, why = S._bound()
  if bound then return false, "bound (" .. tostring(why) .. ")" end
  return true
end

-- THE GAME'S OWN WORD ON WHETHER WE ARE AIRBORNE (v4.7.321). Flying renames the gmcp room to
-- "Flying above <room>"; the prompt trigger (318) has echoed "YOU ARE FLYING" off exactly this for
-- a long time. In the death log that echo STOPPED at 12:10:35 -- the prompt knew we had hit the
-- ground -- while the swarm went on believing in the hover for another 52 seconds.
function S._gmcpFlying()
  local name = gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.name
  return type(name) == "string" and name:find("^Flying above") ~= nil
end

-- SEEN UP AT THE MOMENT IT HAPPENS (mutation review, v4.7.321). The recovery tick stamps this as
-- well, but only every RECOVER_TICK: a hover knocked down inside that first window had no "seen
-- up" at all, so the knock-down check below never armed and the hover sat, attack-gated on the
-- ground, until RECOVER_MAX -- the death again, just faster. The room rename IS the takeoff, so
-- the gmcp.Room handler notes it (registered at the bottom of this file).
function S._noteAirborne()
  if S.state == "recovering" and not S.recoverGround and not S.hoverSeenUpAt and S._gmcpFlying() then
    S.hoverSeenUpAt = now()
  end
end

-- HOVERING to heal is only a plan if the air is safer than the ground. In an ABLAZE
-- room it is not: the fire keeps burning us at ~6% max HP a tick while we hang there
-- doing nothing but regenerate, so the hover spends its whole budget out-healing the
-- floor and lands no better off. (Contrast the Blazing affix, which smokes flyers for
-- ~511 asphyx/5s -- the hover was measured to out-heal THAT.) Prefer the grounded
-- retreat, which at least gets us out of the fire.
--
-- The kite is deliberately NOT gated on this: kiting lands for every swing anyway, so
-- it is not a way of avoiding the ground, and grounding a kite mid-swarm is worse.
function S._canHover(quiet)
  local canFly, why = S._canFly(quiet)
  if not canFly then return false, why end
  local M2 = ataxia and ataxia.mnemosyne
  if M2 and M2.roomAblaze and M2.roomAblaze() then return false, "the room is ablaze (the air burns)" end
  return true
end

-- Is staying provably worse than any door? (v4.7.314)
--
-- Deliberately NOT S._panicHpHit: its percentage line is `panicAt`, which defaults to the SAME
-- 35 as `escapeAt`, so on the low-HP ladder it is true by construction and would be no gate at
-- all -- turning the last resort below into "always", which is not what was asked for. The two
-- honest crash signals are the time-to-death watchdog ("dead in under dangerTTL seconds at this
-- rate", which fires near full health against a big enough spike) and the ABSOLUTE hp floor,
-- which means the same thing at every pool size.
-- ---------------------------------------------------------------------------
-- THE DYING-FAST MEMORY (2026-11-30, the Dyissan death, kb/raw/live/dyissan_swarm_death_2026-11-30.txt)
-- ---------------------------------------------------------------------------
-- 10:08:19.8 the watchdog said "DYING FAST -- 66% and ~6.0s to live, but bound -- leaving the moment
-- we are free". 0.5 s later a potash heal read 93%, the rate no longer counted as extreme, and the
-- intent to leave was gone: the swarm started a PULL ("hit once and pull back"), whose hit was a
-- 4.69 s stormhammer, and the escape that followed waited for that equilibrium at 65 -> 49%.
-- One heal is not safety. For `dyingFastMemory` seconds (default 8) after the last DYING FAST
-- prompt, unless an escape has started since (S._leftAt, stamped by S.escapeOn): no pull starts,
-- onVitals still leaves, staying counts as provably lethal (S._dyingFast), and the optional
-- equilibrium spenders wait (ataxia_escapeOwnsEq). Stamped at the top of S.onVitals.
-- Returns true and the seconds since, or false.
function S.dyingFastRecent()
  local at = tonumber(S._dyingFastAt)
  if not at then return false end
  local since = now() - at
  local mem = tonumber(S._cfg().dyingFastMemory) or 8
  if since < 0 or since >= mem then return false end
  local left = tonumber(S._leftAt)
  if left and left >= at then return false end
  return true, since
end

function S._dyingFast()
  if ataxiaBasher_isDamageRateExtreme and ataxiaBasher_isDamageRateExtreme() then return true end
  if S.dyingFastRecent() then return true end -- 2026-11-30: one heal does not end it
  local floor = tonumber(S._cfg().panicHp) or 0
  if floor <= 0 then return false end
  local raw = (ataxia_effHp and ataxia_effHp()) or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hp)
  -- A missing or blackout reading is "unknown", never "dying" -- the same rule _panicHpHit uses.
  if not raw or raw <= 0 then return false end
  return raw <= floor
end

-- THE EXCEPTION TO THE VALIDATED-ROUTE RULE (v4.7.314, user-directed).
--
-- The ladder refuses unvalidated exits by user decision, and that is right when the cost of
-- being wrong is one wasted move. It is NOT right when the cost of staying is the character.
-- BOILING LAVA already carries this exception (M.onLava takes ANY door because a tick is 54%
-- of the pool); this is the same judgement for the same reason, bounded to the moments where
-- staying is provably lethal rather than merely bad.
--
-- The death this was written for: _backDir returned nil -- it returned nil whenever
-- `explore.fromRoom == MAP.current` (until v4.7.594) or the anchor is stale, both NORMAL after a pull,
-- a tumble or a forced move -- so the ladder answered "fight in place" at ~2,000 HP/s. The room had an
-- east exit the whole time, and we eventually left through it.
--
-- S._panicDir is the scanner rather than a new one: it already prefers the validated back edge,
-- excludes known lava OUTRIGHT, avoids our own standing icewall, and walks a SORTED exit list
-- so the same room chooses the same door every time and the log stays readable.
function S._escapeLastResort()
  if S._dyingFast() then return S._panicDir and S._panicDir() end
  -- THE LOCK RETREAT (2026-12-01) may also leave without a validated back route, but only into a
  -- room we cleared (rank 1): an unexplored room can hold the next lock. Not dying, so no gamble.
  if S._lockLeaving then
    local d = S._panicDir and S._panicDir()
    if d and S._exitRank(d) == 1 then return d end
  end
  return nil
end

-- CAN WE ACTUALLY LEAVE RIGHT NOW? (v4.7.314) Side-effect-free, so a caller may ask before
-- spending anything. This exists because S.disengage used to call S.reset() -- which sends
-- `cq all` and tears down the running tactic -- BEFORE asking _beginEscape whether an escape was
-- even possible. On a no-route room that is a destructive no-op repeated on every prompt.
-- Same principle as the arming fix below: do not tear down what you have until you know you can
-- replace it.
-- The reason S._escapeRouteReady() said no, in its own order (v4.7.513).
function S._routeWhyNot()
  if S._bound() then return "bound" end
  local stand = S._standOwnsMove()
  if stand then return stand end -- 2026-11-30
  local stalled = S._escapeBoundWhy() -- 2026-12-07: before the hover's answer (the bound holds outdoors)
  if stalled then return stalled end
  if not S._indoors() and S._canHover(true) then return S.moveLocked() and "a tumble is in flight" or nil end
  local block = S._retreatBlock()
  if block then return type(block) == "string" and block or "a retreat is blocked" end
  if S._backDir() or S._escapeLastResort() ~= nil then return nil end
  return "no route out"
end

function S._escapeRouteReady()
  if S._bound() then return false end -- bound: no fly AND no leap (deep review, v4.7.321)
  if S._standOwnsMove() then return false end -- 2026-11-30: a queued last-stand shield owns the moment
  if S._escapeBoundWhy() then return false end -- 2026-12-07: two stalled returns here, before the hover's answer
  if not S._indoors() and S._canHover(true) then return not S.moveLocked() end
  if S._retreatBlock() then return false end -- v4.7.370: followed, or a U-turn we are not fit for
  if S._backDir() then return true end
  return S._escapeLastResort() ~= nil
end

function S._beginEscape(why)
  local s = S._cfg()
  -- ARM ONLY ON A PATH THAT COMMITS TO LEAVING (v4.7.314). This used to open with
  -- `S.escapeOn(why or "low HP")` -- muting the basher and printing "ESCAPE MODE -- attacks held
  -- until we are out" BEFORE asking whether we could leave at all -- and the no-route branch then
  -- called `S.escapeOff()`, which un-mutes SILENTLY. Releasing on no-route is correct (fighting in
  -- place is exactly when the basher must not be muted); announcing a hold we are about to drop is
  -- not. Because escapeOn only prints when `_escapeAnnounced` is falsy and only escapeOff clears
  -- that flag, the live log printed the banner SIX TIMES in 1.7s -- six arm/announce/release
  -- cycles, each release a window the prompt dispatcher put a full attack round through.
  -- BOUND IS NOT AN ESCAPE (deep review, v4.7.321). Webbed/entangled/etc. refuse the leap as surely
  -- as the fly: the first cut routed a bound character from a refused hover into a refused ground
  -- retreat, announcing and arming a hold on a path that could not leave (the v4.7.314 pattern).
  -- While bound: arm nothing, announce nothing; curing frees us and the next vitals re-decides.
  if S._bound() then S._escapeNo = "bound"; return false end
  if not S._indoors() and S._canHover() then
    if S.moveLocked() then return false end -- v4.7.243
    S._expectReturn(M.map and M.map.current) -- 2026-12-07: the landing is an entry (the escape bound)
    S.escapeOn(why or "low HP")
    S.state = "recovering"
    S.recoverStarted = now()
    S._escapeStartedAt = now()
    S.flying = true
    -- A FRESH HOVER CARRIES NO EARLIER HOVER'S EVIDENCE (deep review, v4.7.321): a stale
    -- flightConfirmed from a hover that ended without the land line counted as "up" before this
    -- fly had even executed.
    S.flightConfirmed, S.hoverSeenUpAt = nil, nil
    -- TAKE THE BALANCE WITH US -- the v4.7.314 rule for `_tacticalGo`, never applied here. FLY needs
    -- balance, and an attack already committed on the standard queue takes it first, delaying the
    -- takeoff by a whole balance. Skipped in lava (the queued lava escape must survive).
    if not (M.roomLava and M.roomLava()) then sendNoted("cq all", "the escape's hover") end
    S._queueMove({ "stand", "fly" }) -- one entry (v4.7.515): a raw `fly` was the same split
    S._armRecoverHold()
    -- The hover loop is SELF-ticking; without this kick the next evaluation would
    -- wait on an outside event -- the exact starvation that killed the Pinnacle run.
    if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
    S._decide("hover", "<indian_red>LOW HP (" .. hpp() .. "%)<reset> -- <cyan>flying to recover<reset> (land at " .. s.recoverAt .. "%).")
    return true
  end
  -- Both legs broken: the move below is a TUMBLE (S.moveVerb), which needs no legs (v4.7.513).
  local shortBack, longBack, shortFwd, behind = S._escapeDoor() -- 2026-12-04: the player's ESCAPE takes the SAFE door
  local lastResort = false
  if not shortBack then
    -- No VALIDATED route. If staying is provably lethal, any door beats the floor (v4.7.314).
    shortBack = S._escapeLastResort()
    lastResort = shortBack ~= nil
  end
  if not shortBack then
    -- Indoors with no route and not dying fast: shield-in-place remains the fallback, and
    -- fighting in place is exactly when the basher must NOT be muted (v4.7.243). Hand the round
    -- back -- WITHOUT having armed or announced anything (v4.7.314).
    S._escapeNo = "no route out"
    return false
  end
  -- FOLLOWED, OR A U-TURN WE ARE NOT FIT FOR (v4.7.370): fight here instead. Same rule -- arm and
  -- announce nothing on a path that is not leaving.
  local block = S._retreatBlock(shortBack)
  if block then
    S._escapeNo = block
    return false
  end
  S._escapeNo = nil
  S._spendExemption(shortBack) -- 2026-11-20 / v4.7.514: an escape on an exemption says why
  S._fled = { room = M.map and M.map.current, at = now() }
  S._noteEscape(M.map and M.map.current) -- 2026-12-07: an escape, so its return is judged (the escape bound)
  S._escaping = true -- v4.7.378: wherever this lands, we heal there before moving on
  S.escapeOn(why or "low HP")
  S._escapeStartedAt = now()
  S.state = "pulling"
  -- A last-resort exit is NOT a pull: we have no verified forward direction to come back
  -- through, so mode "escape" keeps onTick's pull/funnel bookkeeping from trying to re-enter a
  -- room we never deliberately left. longBack/shortFwd are nil on this path by construction.
  -- UNDER PREY WITH MAKLAK'S PROMISE the escape walls its door (v4.7.581): S._tacticalGo sends the wall
  -- and the leap. Without Prey nothing follows as a rule, so the bare jump stays (it is faster).
  S.mode = lastResort and "escape" or ((S._preyTracks() and S._escapeWall(shortBack)) and "wall" or "pull")
  -- A LAST RESORT HAS NO FUNNEL ROOM (v4.7.378). It used to inherit `explore.fromRoom`, which an
  -- earlier pull's arm had set to the room we were standing in. When the leap was then refused
  -- (both legs broken), the next tick found us "in the funnel room" we never left, printed "the
  -- swarm followed (4) -- holding this room", and for ESCAPE_OWN 8s answered every DYING FAST with
  -- "the escape already under way has it" while nothing was under way.
  S.swarmRoom, S.funnelRoom = (M.map and M.map.current), (not lastResort) and behind or nil
  S.backShort, S.backLong, S.fwdShort = shortBack, longBack, shortFwd
  S.peakFollowers, S.announcedFollow = 0, false
  -- HOLD THE ATTACK (v4.7.235). This is what killed us against Seasone: the hover branch above
  -- arms the hold, this one never did. `_tacticalGo` queues `stand;<jump> <dir>`, and the very
  -- next attack dispatch sends `queue addclearfull <attack>` -- which clears the FULL queue and
  -- throws the escape away. The death log shows THREE complete attack rounds between the
  -- disengage and "pull move lost": we were swinging while trying to leave, and the swings ate
  -- the retreat. Same shape as the lyre (v4.7.232) -- a queued action with nothing holding the
  -- dispatcher off it.
  S._armRecoverHold()
  -- `why` is passed by the caller now: this function is reached from the HP ladder AND from
  -- S.disengage, and reporting "LOW HP (97%)" on a tactical disengage made the log unreadable
  -- (97 was the mana column, and HP was nowhere near the escape threshold).
  local reason = why or ("<indian_red>LOW HP (" .. hpp() .. "%)<reset> -- retreating to recover")
  if lastResort then
    -- Say it plainly. A deliberate rule-break that looks identical to a normal retreat is
    -- indistinguishable from a bug the next time this log is read (v4.7.314). And say which kind
    -- of door it took (v4.7.378).
    reason = reason .. " <indian_red>[NO VALIDATED ROUTE -- "
      .. ((S._lockLeaving and not S._dyingFast()) and "the lock retreat" or "dying fast")
      .. ", taking the best exit: " .. S._exitRankLabel(shortBack) .. "]<reset>"
  end
  S._tacticalGo(shortBack, reason)
  return true
end

-- Already airborne (kiting): convert to a recovery hover in place -- no land/fly churn.
function S._convertToHover(hp)
  if M.runHasAffix and M.runHasAffix("Airborne") then
    local _, why = S._canFly(true)
    S.reset(why)
    return S._beginEscape(why) -- the newly known affix sends this through the ground ladder
  end
  S.state = "recovering"
  S.recoverStarted = now()
  -- A fresh hover carries no earlier hover's "seen up" (v4.7.321 review): a stale stamp would let
  -- the knock-down check judge the kite's mid-swing landing as being knocked out of the sky. The
  -- kite's own flightConfirmed is current, so it stays.
  S.hoverSeenUpAt = nil
  S._armRecoverHold()
  -- Kick the self-tick loop (see _beginEscape): a hover must never depend on
  -- outside events to notice it has healed -- or that its fly never happened.
  if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
  S._decide("hover", "<indian_red>LOW HP (" .. hp .. "%)<reset> -- staying airborne to recover.")
  return true
end

-- A late affix invalidates altitude, but each caller still owns its ground escape contract.
local function landForAirborne()
  if not (S.flying and M.runHasAffix and M.runHasAffix("Airborne")) then
    return false, "no late Airborne flight to land"
  end
  send("land")
  S.flying, S.flightConfirmed, S.flightUpAt, S.hoverSeenUpAt = nil, nil, nil, nil
  return true, "Airborne: continuing on the ground"
end

-- FORCED DISENGAGE (v4.7.215) -- leave the fight on a TACTICAL judgement, not an HP reading.
--
-- The escape ladder above is entirely reactive: it fires when HP is already low. That is the
-- right default, but it cannot answer an enemy whose kill pattern is "apply an unsurvivable
-- lock, then wait" -- by the time HP crosses escapeAt we are locked, and a locked character
-- cannot be relied on to execute an escape at all. Seasone's repeat phial bursts are exactly
-- that shape (see M.onSeasonePhials): burst one is survivable, burst two lands on a spent
-- tattoo and kills. The only winning move there is to leave BEFORE the second lock matures.
--
-- So callers that can RECOGNISE a losing pattern get to say "get out now" while we are still
-- healthy enough to obey. Everything downstream is the proven ladder -- fly-and-hover
-- outdoors, pull back to the cleared room indoors -- including its recovery gate
-- (recoverAt% AND affliction-free), which is what makes this a real disengage: we do not
-- come back until the lock is actually gone.
--
-- Returns true when we are (or already were) out, or when a tumble in the air is taking us out.
-- False means the caller must handle it: disabled, on cooldown, bound, the one retreat already
-- spent (v4.7.482), or indoors with no route back -- and a caller that read the pattern
-- as lethal should treat that as its last chance to spend an emergency cure.
-- Returns true, or false plus the REASON it refused (v4.7.513, "Silent gates"). The basher prints
-- the reason: the Seasone death (2026-11-23) printed "no way out" when the swarm was only OFF.
function S._enabledWhyNot()
  if S._cfg().enabled ~= true then return "swarm tactics are off" end
  if not (M.explore ~= nil and M.explore.on == true) then return "the explorer is off" end
  if not (ataxiaBasher ~= nil and ataxiaBasher.enabled == true) then return "the basher is off" end
  if ataxiaBasher.manual ~= true then return "the basher is not in manual-movement mode" end
  return nil
end

function S.disengage(reason)
  if not S._enabled() then return false, (S._enabledWhyNot() or "swarm tactics are not enabled") end
  if S.state == "recovering" then return true end -- already out and healing; nothing to do
  if S._lastDisengageAt and (now() - S._lastDisengageAt) < DISENGAGE_COOLDOWN then
    return false, "a disengage started " .. string.format("%.1f", now() - S._lastDisengageAt) .. "s ago"
  end
  if S._bound() then return false, "bound" end -- v4.7.321 review: bound -- neither fly nor leap will take
  if S.flying and not landForAirborne() then
    -- Mid-kite: convert in place. A land/fly churn here would put us on the ground for a
    -- round, which is the one thing a disengage exists to avoid.
    S._lastDisengageAt = now()
    S._convertToHover(hpp())
    S._decide("disengage", "<indian_red>DISENGAGE<reset>" .. (reason and (" (" .. reason .. ")") or "")
      .. " -- holding altitude until clean.")
    return true
  end
  -- A TUMBLE IN THE AIR IS THE DISENGAGE (v4.7.483). This path never read the move lock: its S.reset
  -- released the lock and its move cancelled the tumble, which is the v4.7.243 bug by another door.
  if S.moveLocked() then return true end
  -- ASK BEFORE DESTROYING (v4.7.314). S.reset sends `cq all` and drops the running tactic; doing
  -- that and THEN discovering there is no route leaves us worse off than before, once per prompt
  -- for as long as the caller keeps reading the fight as lethal.
  if not S._escapeRouteReady() then return false, S._routeWhyNot() end
  if S.state ~= "idle" then S.reset(reason or "disengage") end
  -- Stamp only on success: an indoor room with no validated route back returns false, and
  -- that attempt must not burn the cooldown that a later, movable moment depends on.
  if not S._beginEscape("<indian_red>DISENGAGE<reset>"
      .. (reason and (" (" .. reason .. ")") or "") .. " -- breaking off") then
    return false, (S._escapeNo or "no route out")
  end
  S._lastDisengageAt = now()
  S._decide("disengage", "<indian_red>DISENGAGE<reset>" .. (reason and (" (" .. reason .. ")") or "")
    .. " -- breaking off rather than trading.")
  return true
end

-- THE SEASONE PHIAL DISENGAGE (mnemosyne/004 M.onSeasonePhials; 2026-12-07 review, C2). S.disengage with
-- the escape bound lifted for this one call: a repeat phial burst is a truelock that one tree tattoo
-- cannot answer twice, and a bound that keeps us in it trades a regen loop for a death. Every other gate
-- of the disengage still refuses (bound by webs, a queued last-stand shield, the one-retreat latch,
-- followed, Prey, no route). The flag is a file local, set and cleared around ONE pcall. Returns as
-- S.disengage: true, or false and the reason.
function S.disengagePhial(reason)
  phialLeaving = { why = reason }
  local okCall, ok, why = pcall(S.disengage, reason)
  phialLeaving = nil
  if not okCall then return false, "the disengage failed: " .. tostring(ok) end
  return ok, why
end

-- ---------------------------------------------------------------------------
-- THE SAFE ROOM AND THE PLAYER'S ESCAPE (2026-12-04)
-- ---------------------------------------------------------------------------
-- The maintainer, 2026-12-04, wading: "if I walk into a room and see an exit n and ne the map shows like
-- a color for a new room we have not gone into yet and another color for a room that we just left from
-- (maybe write SAFE in the box). So when I look at it I know which room to run to. Also we need to add a
-- button in there for when I want the basher to pause and focus on getting out of the room (fly,
-- tumble, leap, icewall leap). SO I press the button, it stops attacking and focuses on running to the
-- safe room and healing up."
--
-- THE SAFE ROOM is where the escape logic runs, read from its own state and its own choosers, never a
-- guess of the map's (S.safeRoom, read by the ripple map, 006, and by the ESCAPE button):
--   1. a pull, a hit and run or an escape under way in this room: the room it steps back into
--      (S.funnelRoom through S.backShort);
--   2. the validated way back (S._backDir), the door the escape ladder, the pull and the hit and run
--      take, when it leads into a room we cleared (S._exitRank 1: visited, not the room we just fled,
--      not the swarm room, never lava);
--   3. else the panic's ranked scan (S._panicDir), the door the Roll Hide tumble, the lock retreat and a
--      dying-fast last resort take, when it is a room we cleared.
-- Else none: no cleared room is next to this one, and the map marks nothing SAFE.
--
-- THE ESCAPE BUTTON (and `mnem out`), the player's order:
--   1. out by the ladder's own move, to the SAFE door: S._beginEscape with `outLeaving` (a file local),
--      which hands it the SAFE door (S._escapeDoor). The escape arms escape mode and sends `cq all` with
--      the move (our queued attack goes; curing is server-side and is not in those queues). Outdoors with
--      flight it is the ladder's hover. The move is the ladder's choice: a leap, a backflip, a mountjump,
--      a tumble on ice or a bad leg, the wall and leap under Prey with Maklak's Promise;
--   2. THE ORDER WAITS, at most OUT_WAIT s, while bound, a last stand's shield is queued, a Seclusion
--      fling is in flight or the phial tree is queued, and leaves the moment it can. While it waits the
--      basher's ATTACKS are held (ataxia_playerOutWaits, read by basher/001 below the danger level), and
--      nothing else: not escape mode (2026-12-04 review), which also held the danger level's flee and
--      shield and the last stand's re-send, and stamped the dying-fast memory for an escape not started;
--   3. next door the funnel and the recovery heal to `returnAt` (85%) and cured, the lock retreat's bar;
--   4. then back into the room we left (S._outGoBack, as the lock retreat's way back: the maintainer's
--      "Heal up and then go back in", 2026-12-01).
-- The one-retreat rule (v4.7.482) is for the AUTOMATIC retreats: a press is not limited by it (its own
-- exemption, "player"). Pursued, Prey and a queued last-stand shield still refuse, and say why. Every
-- refusal is said. A second press cancels: the order ends, the tactic is reset, the basher fights where
-- we stand. A swarm reset other than the order's own (S.reset: a death, the boon screen, a new ripple,
-- the basher off, another escape) and a death (basher onDeath, S.outForget) end the order and say why.
-- Session state: ataxiaTemp.mnemOut; `outLeaving` only for the length of one call.
-- File locals, not `S.X = S.X or ...` (2026-12-04 review: `S` is saved, so the first save froze them on
-- the profile); the nils drop a value an earlier save carried.
local OUT_WAIT = 10  -- seconds a pressed ESCAPE waits for us to be able to leave
local OUT_MAX = 180  -- seconds an order lives: out, heal, back in
S.OUT_WAIT, S.OUT_MAX = nil, nil
S._outLeaving = nil  -- the old saved flag (now the file local `outLeaving`)
local outOwnReset = false -- true while S._outLeave resets the swarm itself: that reset keeps the order

function S.safeRoom()
  local MAP = M.map
  local cur = MAP and MAP.current
  if cur == nil then return nil, "no room on the map" end
  local function usable(room)
    local r = room ~= nil and MAP.rooms and MAP.rooms[room]
    return r and r.visited and not (M.roomIsLava and M.roomIsLava(room))
  end
  if S.state == "pulling" and cur == S.swarmRoom and S.funnelRoom ~= nil and S.funnelRoom ~= cur
     and S.backShort and usable(S.funnelRoom) then
    return { room = S.funnelRoom, dir = S.backShort,
             why = "the room the running " .. (S._hitRun and "hit and run" or (S._escaping and "escape" or "pull")) .. " steps back into" }
  end
  local back, _, _, behind = S._backDir()
  if back and S._exitRank(back) == 1 and usable(behind) then
    return { room = behind, dir = back, why = "the cleared room we came from" }
  end
  local p = S._panicDir()
  local dest = p and exitDest(p)
  if p and S._exitRank(p) == 1 and usable(dest) then
    return { room = dest, dir = p, why = "a cleared room next door (the panic's door)" }
  end
  return nil, "no cleared room next to this one"
end

-- The door S._beginEscape takes: the SAFE door while the player's ESCAPE starts, else the way back.
function S._escapeDoor()
  local L = outLeaving
  if type(L) == "table" and L.dir then
    local MAP = M.map
    local long = MAP and MAP.normDir and MAP.normDir(L.dir)
    local fwd = long and MAP.OPPOSITE and MAP.OPPOSITE[long]
    return L.dir, long, fwd and MAP.shortDir and MAP.shortDir(fwd) or nil, L.room
  end
  return S._backDir()
end

-- The order, or nil. Ends one that is over its time or from another ripple, and says so.
function S.outActive()
  local o = ataxiaTemp and ataxiaTemp.mnemOut
  if type(o) ~= "table" then return nil end
  local age = now() - (tonumber(o.at) or 0)
  local why = (o.ripple ~= rippleNow() and "a new ripple")
    or ((age < 0 or age > OUT_MAX) and (string.format("%.0f", age) .. " s old"))
  if why then
    ataxiaTemp.mnemOut = nil
    S._decide("hold", "<grey>ESCAPE order ends<reset>: " .. why .. " -- the normal rules decide.", "player escape")
    return nil
  end
  return o
end

-- Ends the order, if one is on, and says why (a death: genrunning/001 ataxiaBasher_onDeath; a swarm reset
-- that is not the order's own: S.reset). True when one was on.
function S.outForget(why)
  local o = ataxiaTemp and ataxiaTemp.mnemOut
  outLeaving = nil
  if type(o) ~= "table" then return false end
  ataxiaTemp.mnemOut = nil
  S._decide("hold", "<grey>ESCAPE order ends<reset>: " .. tostring(why) .. " -- the normal rules decide.", "player escape")
  return true
end

-- WHY THE PLAYER'S ESCAPE HOLDS THE ATTACKS NOW, or nil (2026-12-04 review). True only while a pressed
-- ESCAPE waits to leave (bound, a stand's shield queued, a Seclusion fling or the phial tree in flight):
-- the order is "leaving", it said why it waits, we are still in the room it leaves, and it is younger
-- than OUT_WAIT. Read by the basher's round (basher/001 attackRound) BELOW the danger level's flee and
-- shield and the last stand's re-send, which go on; and by ataxia_escapeOwnsEq for the optional
-- spenders. Side-effect-free: the order ends in S._outTick, which says so.
function ataxia_playerOutWaits()
  local o = ataxiaTemp and ataxiaTemp.mnemOut
  if type(o) ~= "table" or o.stage ~= "leaving" or not o.waitWhy then return nil end
  if o.ripple ~= rippleNow() then return nil end
  local age = now() - (tonumber(o.at) or 0)
  if age < 0 or age > OUT_WAIT then return nil end
  local cur = M.map and M.map.current
  if cur == nil or cur ~= o.from then return nil end
  return string.format("%s (%.0f of %d s)", tostring(o.waitWhy), age, OUT_WAIT)
end

local function outEnd(o, msg, colour)
  ataxiaTemp.mnemOut = nil
  S._decide("hold", "<" .. (colour or "grey") .. ">ESCAPE<reset> -- " .. msg .. ".", "player escape")
  return false
end

-- Try to leave now. True when we are out or a move of ours is taking us out; else nil, why, and true
-- when the reason passes (bound, a stand's shield, a Seclusion fling or the phial tree in flight): the
-- order then waits.
function S._outLeave()
  local o = S.outActive()
  if not o or o.stage ~= "leaving" then return false, "no ESCAPE order" end
  local cur = M.map and M.map.current
  if cur ~= o.from then return true, "out" end
  if S.moveLocked() then return true, "a tumble is already taking us out" end
  if S._escapeOwns() then return true, "an escape is already under way" end
  if S._retreatInFlight() then return true, "a retreat is already taking us out" end
  local returnAt = tonumber(S._cfg().returnAt) or 85
  if S.flying and not landForAirborne() then
    S._convertToHover(hpp())
    S.recoverTarget, o.hover = returnAt, true
    return true, "airborne: holding altitude to heal"
  end
  -- A MOVE OF OURS IS ALREADY IN THE QUEUE (2026-12-04 review). Our escape's `cq all` would delete it:
  -- a Seclusion fling (S._maybeSeclusion: home, cured, 200% health) or the phial tree and its shield
  -- (mnemosyne/004 M._phialLockResponse, the lock answer). Wait for it, within OUT_WAIT.
  local sAt = tonumber(ataxiaTemp and ataxiaTemp.seclusionSentAt)
  if sAt and (now() - sAt) >= 0 and (now() - sAt) <= S.SECLUSION_WAIT then
    return nil, "a Seclusion fling is in flight (it takes us home and heals)", true
  end
  if ataxiaTemp and ataxiaTemp.phialHold then
    return nil, "the phial tree and its shield are queued (the lock answer)", true
  end
  local bound, aff = S._bound()
  if bound then return nil, "bound (" .. tostring(aff) .. ")", true end
  local stand = S._standOwnsMove()
  if stand then return nil, stand, true end
  local hover = not S._indoors() and S._canHover()
  local safe, swhy = S.safeRoom()
  -- `outLeaving` lives for this call only. Everything between its set and its clear runs in ONE pcall,
  -- so an error there cannot leave it set: it is the "player" exemption from the one-retreat rule and
  -- the door of this room for every later escape (2026-12-04 review: it lived on `S`, saved).
  local okCall, ok, no = pcall(function()
    if not hover then
      if not safe then return nil, swhy .. " -- nowhere SAFE to run to" end
      outLeaving = { dir = safe.dir, room = safe.room }
      local block = S._retreatBlock(safe.dir)
      if block then return nil, block end
    else
      outLeaving = { hover = true }
    end
    if S.state ~= "idle" then
      outOwnReset = true
      S.reset("the player pressed ESCAPE")
      outOwnReset = false
    end
    local went = S._beginEscape("<indian_red>ESCAPE<reset> (the player pressed it) -- "
      .. (hover and "flying up to heal" or ("to the SAFE room (" .. safe.why .. ")")))
    if not went then return nil, tostring(S._escapeNo or "no route out") end
    return true
  end)
  outLeaving, outOwnReset = nil, false
  if not okCall then return nil, "the escape failed: " .. tostring(ok), false end
  if not ok then return nil, tostring(no), false end
  o.waitWhy = nil -- leaving now: the attacks are the escape's (escape mode), not the wait's
  if S.state == "recovering" and not S.recoverGround then S.recoverTarget, o.hover = returnAt, true end
  o.dir = (not hover) and safe.dir or nil
  return true, hover and "flying up" or ("-> " .. safe.dir)
end

-- THE ESCAPE BUTTON (and `mnem out`). True when an order runs after the press.
function S.playerOut()
  ataxiaTemp = ataxiaTemp or {}
  local o = S.outActive()
  if o then return S._outCancel("pressed again") end
  local function no(why)
    S._decide("hold", "<indian_red>ESCAPE<reset> -- not leaving: " .. tostring(why) .. ".", "player escape")
    return false
  end
  if not S._enabled() then return no(S._enabledWhyNot() or "swarm tactics are not enabled") end
  local cur = M.map and M.map.current
  if cur == nil then return no("no room on the map yet") end
  if M.roomLava and M.roomLava() then return no("standing in lava: the lava escape owns the move") end
  local returnAt = tonumber(S._cfg().returnAt) or 85
  if S.state == "recovering" then
    return no("already out and healing (" .. hpp() .. "% of " .. tostring(S.recoverTarget or S._cfg().recoverAt) .. "%)")
  end
  -- NOTHING HERE TO LEAVE (an empty room, or the funnel room next to the fight): heal here, then back in.
  -- The funnel room only while no denizen is here (2026-12-04 review): followers in it are a fight, and
  -- "heal here" there stood still among them; with denizens here the press leaves, as anywhere.
  local denizens = M._roomHasDenizens and M._roomHasDenizens()
  local funnel = S.state == "funnel" and cur == S.funnelRoom and S.swarmRoom ~= nil
  if not denizens then
    ataxiaTemp.mnemOut = { from = funnel and S.swarmRoom or nil, at = now(), ripple = rippleNow(), stage = "out" }
    S._decide("player escape", "<indian_red>ESCAPE<reset> -- the player pressed ESCAPE"
      .. (funnel and " next to the fight" or " in a room with no denizen") .. ": healing here to " .. returnAt
      .. "% and cured" .. (funnel and ", then back in." or "."))
    S._recoverHere("ESCAPE (the player)")
    return true
  end
  -- NO ESCAPE MODE FOR THE PRESS (2026-12-04 review). It armed escape mode here, before it knew it could
  -- leave: that hold sits above the danger level, so a wait (bound, a stand's shield) also held the
  -- flee, the shield and the last stand's re-send for OUT_WAIT s, broke "BOUND IS NOT AN ESCAPE"
  -- (S._beginEscape) and stamped S._leftAt, the dying-fast memory's "an escape started". The escape
  -- arms it when it goes (S._beginEscape); a wait holds the attacks only (ataxia_playerOutWaits).
  ataxiaTemp.mnemOut = { from = cur, at = now(), ripple = rippleNow(), stage = "leaving" }
  local ok, why, waits = S._outLeave()
  if ok then
    S._decide("player escape", "<indian_red>ESCAPE<reset> -- the player pressed ESCAPE: " .. tostring(why)
      .. "; heal to " .. returnAt .. "% and cured, then back in. Press again to cancel.")
    return true
  end
  if waits then
    ataxiaTemp.mnemOut.waitWhy = why
    S._decide("player escape", "<indian_red>ESCAPE<reset> -- the player pressed ESCAPE, but " .. tostring(why)
      .. ": attacks held, leaving the moment we can (up to " .. OUT_WAIT .. " s). Press again to cancel.")
    return true
  end
  outEnd(ataxiaTemp.mnemOut, "not leaving: " .. tostring(why), "indian_red")
  return false
end

function S._outCancel(why)
  ataxiaTemp.mnemOut = nil
  outLeaving = nil
  if S.state ~= "idle" then S.reset("ESCAPE cancelled") end
  S._decide("hold", "<grey>ESCAPE cancelled<reset> (" .. tostring(why) .. ") -- the normal rules, where we stand.",
    "player escape")
  return false
end

-- Back into the room we left, once healed (the end of the recovery, or a quiet room next door when we are
-- fit). True when the move went out. Every refusal ends the order and says why.
function S._outGoBack()
  local o = S.outActive()
  if not o or o.stage == "leaving" then return false end
  local MAP = M.map
  local cur = MAP and MAP.current
  if cur == nil then return false end
  if o.from == nil then return outEnd(o, "healed (" .. hpp() .. "%), with no room to go back to", "green") end
  if cur == o.from then return outEnd(o, "back in the room we left (" .. hpp() .. "%) -- fighting on", "green") end
  if not S._mayReturn() then
    return outEnd(o, "not going back in: " .. hpp() .. "%" .. (S._afflicted() and " and still afflicted" or "")
      .. S._bleedWords() .. " (going back in needs " .. (tonumber(S._cfg().returnAt) or 85) .. "% and cured)")
  end
  local dir = S._doorTo(o.from)
  if not dir then return outEnd(o, "not going back in: no known door from here into the room we left") end
  if (M.edgeIsLava and M.edgeIsLava(cur, dir)) or (M.roomIsLava and M.roomIsLava(o.from)) then
    return outEnd(o, "not going back in: the way back is lava")
  end
  if S.moveLocked() then return false end
  o.tries = (o.tries or 0) + 1
  if o.tries > 2 then return outEnd(o, "not going back in: the move back was lost twice") end
  S.swarmRoom, S.funnelRoom, S.fwdShort = o.from, cur, dir
  S.mode = nil
  S.state = "reenter"
  o.stage = "back"
  S._restoreRetreat() -- going back in, fit, is a new engagement with its own retreat
  S._tacticalGo(dir, "<green>healed after ESCAPE<reset> (" .. hpp() .. "%, cured) -- going back in")
  return true
end

-- The quiet room next door (the tick's empty-room assess): hold the sweep for the order -- heal here, or
-- go back in. True when it acted.
function S._outHold()
  local o = S.outActive()
  if not o or o.stage == "leaving" then return false end
  if M.map and M.map.current == o.from then return false end
  if not S._mayReturn() then
    return S._recoverHere("ESCAPE (the player): healing before going back in")
  end
  return S._outGoBack()
end

-- Every prompt and room change: a waiting order leaves when it can; a landing is noted; the way back
-- ends the order.
function S._outTick()
  local o = S.outActive()
  if not o then return end
  local cur = M.map and M.map.current
  if o.stage == "leaving" then
    if o.hover then
      if S.state ~= "recovering" then outEnd(o, "landed after the hover (" .. hpp() .. "%)", "green") end
      return
    end
    if cur ~= nil and cur ~= o.from then o.stage, o.outAt = "out", now(); return end
    if S.moveLocked() or S._escapeOwns() or S._retreatInFlight() then return end
    if (now() - (tonumber(o.at) or 0)) > OUT_WAIT then
      outEnd(o, "could not leave in " .. OUT_WAIT .. " s (" .. tostring(o.waitWhy or "the move never went")
        .. ") -- fighting here", "indian_red")
      return
    end
    local ok, why, waits = S._outLeave()
    if ok then o.waitWhy = nil; return end
    if waits then
      -- Still waiting: the attacks stay held by the wait (ataxia_playerOutWaits), not by escape mode.
      o.waitWhy = why
      S._sayOnce("out-wait", "<indian_red>ESCAPE waits<reset>: " .. tostring(why) .. " -- leaving the moment we can.",
        "hold", "player escape")
      return
    end
    outEnd(o, "not leaving: " .. tostring(why), "indian_red")
    return
  end
  if cur ~= nil and cur == o.from then
    outEnd(o, "back in the room we left (" .. hpp() .. "%) -- fighting on", "green")
  end
end

-- Handler ids on ataxiaTemp (session state: `S` is saved, and a saved id would kill another handler).
ataxiaTemp = ataxiaTemp or {}
if ataxiaTemp.mnemOutVitalsH then pcall(killAnonymousEventHandler, ataxiaTemp.mnemOutVitalsH) end
ataxiaTemp.mnemOutVitalsH = registerAnonymousEventHandler("gmcp.Char.Vitals", function()
  pcall(S._outTick)
  pcall(S._hitRunForceCheck)
end)
if ataxiaTemp.mnemOutRoomH then pcall(killAnonymousEventHandler, ataxiaTemp.mnemOutRoomH) end
-- Every gmcp.Room.Info stamps mnemRoomInfoAt (a hit this soon teaches no hazard: S._roomHitSource,
-- HAZARD_SETTLE). A NEW room also stamps mnemRoomEnteredAt (2026-12-04 review): a re-push of the same
-- room (a QL) is no new visit, and the Magi kite's one cast per visit (018 castThisVisit) counts from it.
function S.onRoomInfo()
  local t = now()
  ataxiaTemp.mnemRoomInfoAt = t
  local info = gmcp and gmcp.Room and gmcp.Room.Info
  local num = info and info.num
  if num ~= nil and num ~= ataxiaTemp.mnemRoomNum then
    ataxiaTemp.mnemRoomNum, ataxiaTemp.mnemRoomEnteredAt = num, t
  end
end
ataxiaTemp.mnemOutRoomH = registerAnonymousEventHandler("gmcp.Room.Info", function()
  pcall(S.onRoomInfo)
  pcall(S._outTick)
  pcall(S._hitRunForceCheck)
end)

-- Explorer tick delegation. Returns true when the tick is consumed (the explorer
-- must not navigate/announce this tick); false hands back to the normal flow.
function S._escapeOwns()
  local at = tonumber(S._escapeStartedAt)
  if not at then return false end
  if S.state ~= "pulling" and S.state ~= "funnel" then return false end
  local since = now() - at
  if not (since >= 0 and since < (tonumber(S.ESCAPE_OWN) or 8)) then return false end
  -- A move the watch has given up on owns nothing (v4.7.515): the ladder may act again.
  if S._escapeMoveState and S._escapeMoveState() == "lost" then return false end
  return true
end

-- THE RECOVERY WATCH (v4.7.389). Called on every recovering tick (RECOVER_TICK, 2s), below the
-- company and hover-premise checks. Returns true when it ENDED the recovery.
--
-- Progress is keyed to `S.recoverStarted`, so every way into a recovery (ground, hover, tumble)
-- starts a fresh record without each entry point having to remember to.
--
-- What counts as progress: an affliction that was holding us is GONE (a set test, not a count --
-- one cured while another lands is still curing), or HP rising while it is still below the bar.
-- HP rising ABOVE the bar is not progress: at 92% against 85 it climbs every tick, and counting
-- it would make the stall unreachable in exactly the case that prompted it.
-- Send DIAGNOSE and stamp it. Never mid-tumble (anything we send can cancel it, v4.7.243) and
-- never in lava (onLava owns the queue). Returns true when it sent.
function S._diagnose()
  if S.moveLocked() or (M.roomLava and M.roomLava()) then return false end
  -- DIAGNOSE costs equilibrium (BASE 1.00 s, AB 1380; OURS 0.85 s, kb/mechanics/balance-and-queueing.md).
  -- In the Dyissan death the arrival DIAGNOSE took it at 10:08:27.34 ("Equilibrium used: 0.78s") and a
  -- class-cure bloodboil queued behind it. Nothing spends it while an escape waits (2026-11-30).
  local owns, ownWhy = ataxia_escapeOwnsEq()
  if owns then
    S._sayOnce("diag-held", "<grey>no DIAGNOSE yet<reset>: " .. tostring(ownWhy) .. ".", "hold", "diagnose")
    return false
  end
  send("diagnose")
  S._diagAt = now()
  return true
end

function S._recoverWatch(s)
  local t = now()
  local hp = hpp()
  local target = tonumber(S.recoverTarget) or tonumber(s.recoverAt) or 95
  local affs = S._blockingAffs()
  local set = {}
  for _, k in ipairs(affs) do set[k] = true end
  local rp = S._rp
  local born = false
  if not rp or rp.started ~= S.recoverStarted then
    born = true
    rp = { started = S.recoverStarted, at = t, echoAt = t, qlAt = t }
    S._rp = rp
  else
    local cured = false
    for k in pairs(rp.affs or {}) do
      if not set[k] then cured = true; break end
    end
    if cured or (hp < target and hp > (rp.hp or hp)) then rp.at = t end
  end
  rp.hp, rp.affs = hp, set

  -- DIAGNOSE: at the start of every recovery (unless one just went out), then every RECOVER_DIAG
  -- while something still holds us.
  local diagAge = S._diagAt and (t - S._diagAt) or math.huge
  if diagAge < 0 then diagAge = math.huge end -- a stamp from the future (rewound clock) is stale
  if (born and diagAge >= (tonumber(S.DIAG_SETTLE) or 1.5) * 2)
     or (#affs > 0 and diagAge >= (tonumber(S.RECOVER_DIAG) or 8)) then
    if S._diagnose() then diagAge = 0 end
  end

  -- Quicklook on the GROUND, so a denizen arriving (or the room clearing) is read on fresh
  -- Char.Items rather than whatever the last push said. Never airborne (the sky), never mid-tumble
  -- (anything sent cancels it, v4.7.243), never in lava (onLava owns the queue).
  if S.recoverGround and (t - rp.qlAt) >= (tonumber(S.RECOVER_QL) or 5)
     and not S.moveLocked() and not (M.roomLava and M.roomLava()) then
    rp.qlAt = t
    send("ql", false)
  end

  local names = (#affs > 0) and table.concat(affs, ", ") or nil

  -- STALL: HP is met and nothing has cleared for RECOVER_STALL seconds. Standing here is not
  -- curing these; going back in for the next hit-and-run is. Ends the recovery the same way the
  -- `healed` exit does, settle window included.
  -- Only on a FRESH diagnose: one sent after the last progress, and old enough to have answered.
  -- A phantom that the List clears never reaches this line -- the next tick reads it as cured.
  local diagFresh = S._diagAt and S._diagAt >= rp.at and diagAge >= (tonumber(S.DIAG_SETTLE) or 1.5)
  if names and hp >= target and diagFresh and (t - rp.at) >= (tonumber(S.RECOVER_STALL) or 8)
      and not (M._bleedHold and M._bleedHold(S._echo)) then -- the affliction timeout cannot release an active bleed hold
    S._rp = nil
    S.recoverDiagnosed = nil
    S.recoverTarget = nil
    S._restoreRetreat() -- v4.7.482: a recovery that ended gives the retreat back, however it ended
    if S.flying then send("land") end
    S.flying = nil
    S.flightConfirmed, S.hoverSeenUpAt = nil, nil
    S.recoverGround = nil
    S._clearHold()
    S.state = "idle"
    S._decide("go back in", "<gold>afflictions not clearing<reset> (" .. names .. ") at " .. hp
      .. "% -- going back in.")
    S._lockGoBack() -- 2026-12-01: not cured, so a lock retreat's way back is dropped, and says why
    S._outGoBack() -- 2026-12-04: so is the player's ESCAPE's, and it says why
    if M.explore then M.explore.settling = true end
    if M._scheduleTick then M._scheduleTick() end
    return true
  end

  if (t - rp.echoAt) >= (tonumber(S.RECOVER_ECHO) or 6) then
    rp.echoAt = t
    S._echo("<grey>healing: " .. hp .. "%/" .. target .. "%"
      .. (names and (", waiting on " .. names) or "") .. ".")
  end
  return false
end

function S.onTick()
  local MAP = M.map
  local cur = MAP and MAP.current
  if not S._enabled() then
    if S.state ~= "idle" then S.reset("disabled") end
    return false
  end
  S._checkPursuit() -- v4.7.370
  S._noteLockTrip() -- 2026-12-01: the lock retreat's landing and its arrival back
  pcall(S._entryWatch) -- 2026-12-07: the escape bound's entries (a fault there never stops the ladder)
  -- THE MAGI KITE (v4.7.530, mnemosyne/018): while it runs the tick is its own -- no pull, no
  -- ladder, no navigation. A kite that stopped hands the tick back to the flow below.
  do
    local K = M.magiKite
    if K and K.active and K.active() then
      local okK, owns = pcall(K.step)
      if okK and owns then return true end
    end
  end

  -- AIRBORNE WITH NOTHING THAT WILL LAND US (deep review, v4.7.321). No hover, no kite, and gmcp
  -- says "Flying above": the explorer is reading the SKY as the room (v4.7.125) and every `land` in
  -- this file keys on `S.flying`. A backstop for any path that loses track of flight -- throttled,
  -- and silent after the first line so a refused land cannot spam.
  if S.state == "idle" and not S.flying and S._gmcpFlying() then
    if (now() - (tonumber(S._strayLandAt) or 0)) >= 3 then
      if not S._strayLandAt then S._decide("land", "<grey>airborne with no hover or kite running -- landing.") end
      S._strayLandAt = now()
      send("land", false)
    end
  else
    S._strayLandAt = nil
  end

  -- Roll Hide panic covers EVERY crowded situation, not just the funnel -- the worst HP
  -- floors are hit in the fight-in-place fallback (no-route / MAX_PULLS rooms) and
  -- mid-kite. Gated inside _maybePanic (boon, config, HP, cooldown, a valid exit).
  if (S.state ~= "idle"
      or ((M._roomHasDenizens and M._roomHasDenizens())
          and S._crowded((M._denizenCount and M._denizenCount()) or 0)))
     and S._maybePanic() then
    return true
  end

  -- Recovery hover: stay airborne and gated until FULLY healed -- recoverAt% (default 95)
  -- AND affliction-free (user spec: broken limbs must finish their restoration cycles
  -- before we drop back in) -- or the hard cap.
  if S.state == "recovering" then
    local s = S._cfg()
    -- A GROUND recovery (the Roll Hide tumble) is not untouchable the way the hover is. If
    -- something wanders into the room with us, standing there attack-gated at panic HP is
    -- strictly worse than fighting it -- hand back and let the basher swing.
    if S.recoverGround and M._roomHasDenizens and M._roomHasDenizens() then
      -- COMPANY IS FOUGHT, NEVER FLED (v4.7.482, user: "we should only tumble once. That is it.
      -- If there is a mob in that room. We have to kill it."). v4.7.233 tumbled on from here, up
      -- to two more times per recovery, and the 2026-11-09 death is what that buys: the next room
      -- held company too, so each hop paid another full round and healed nothing.
      --
      -- ARRIVAL IS NOT SETTLED (v4.7.245). `_roomHasDenizens` reads `ataxia.denizensHere`,
      -- which is fed by gmcp Char.Items and lags the room change -- so for a beat after
      -- landing it still lists the mobs we just fled. This tick fires on arrival, reads the
      -- OLD room's company, and tumbles again. The user's log is that loop running four
      -- times: tumble at :31.4, again at :36.0, again at :40.9, again at :46.9, through
      -- rooms whose descriptions name NO denizens at all ("Glowing pools of heat", "Upon a
      -- sluggish stream") -- while the Ablaze affix took ~1,200 per tick. HP went 31% ->
      -- 14% and stayed there, because a recovery that keeps moving never recovers.
      --
      -- The v4.7.243 movement lock does not cover this: it correctly stops a SECOND tumble
      -- while one is in flight, and this is the next one starting after the first properly
      -- resolved. Same symptom, different cause -- the lock is about concurrency, this is
      -- about stale data.
      --
      -- Re-tick instead of deciding: RECOVER_TICK later the denizen list is real.
      local since = S.tumbleResolvedAt and (now() - S.tumbleResolvedAt) or nil
      -- `since >= 0` guards a stamp from the FUTURE. It cannot happen on a monotonic clock,
      -- but a stale stamp that outlives its context would otherwise hold the settle open
      -- forever and the company hand-back would never run -- the failure direction that hurts.
      if since and since >= 0 and since < (tonumber(S.ARRIVE_SETTLE) or 1.5) then
        if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
        return true
      end
      -- A TUMBLE ALREADY IN FLIGHT IS NOT "NOWHERE TO GO" (v4.7.252). The v4.7.243 move lock
      -- made `dir` falsy while a tumble was mid-air, and the code below reads a falsy `dir` as
      -- "we cannot leave" -- so it abandoned the recovery, cleared the hold and handed the
      -- round back to the basher WHILE THE ESCAPE WAS STILL RESOLVING. The live log has it
      -- exactly: tumble east begins at 13.736, "company arrived mid-recovery (100%) and
      -- nowhere to go -- handing back" at 14.841, then two attack rounds, and only then "You
      -- tumble out of the room."
      --
      -- The lock means "wait, we are already leaving" -- the opposite of "we are stuck".
      --
      -- STILL QUEUED COUNTS AS LEAVING (v4.7.482). The lock is armed by "You begin to tumble",
      -- and a panic tumble can sit in the free queue for most of a balance before that line. The
      -- denizens this tick sees are the ones we are leaving; handing back now would let the next
      -- attack's `queue addclearfull` wipe the tumble. The re-tumble this replaced hid that gap.
      if S.moveLocked() or S._retreatInFlight() then
        S._why("hold", "company here, but our retreat is still leaving: the recovery holds", "fight here")
        S._armRecoverHold()
        if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
        return true
      end
      S._forgetUnlandedRetreat()
      S.recoverGround = nil
      S.recoverTarget = nil -- v4.7.370
      S._clearHold()
      S.escapeOff() -- both holds: a lost panic tumble leaves escape mode armed for up to 12s
      S.state = "idle"
      S._decide("fight here", "<indian_red>company arrived mid-recovery<reset> (" .. hpp()
        .. "%) -- no second retreat; <cyan>killing it here<reset>.")
      return false
    end
    -- THE HOVER CHECKS ITS OWN PREMISE EVERY TICK (v4.7.321).
    --
    -- JUDGE THE AIR ONLY ONCE WE ARE IN IT (deep review -- four agents independently). The first cut
    -- timed the settle from the fly SEND. FLY needs balance, so at the first 2s tick we were often
    -- still on the ground, gmcp still (correctly) listed the mobs we were fleeing, and "company in
    -- the air" killed the hover before takeoff and latched no-flying for the ripple -- i.e. it
    -- disabled the hover in exactly the case it exists for. Now: airborne evidence for THIS hover
    -- is gmcp's "Flying above" (the mapper strips it as a LEADING prefix) or the fly line after
    -- this hover's send; the settle runs from the first of those; before any of them, the only
    -- question is the budget.
    if not S.recoverGround then
      if M.runHasAffix and M.runHasAffix("Airborne") then
        local _, why = S._canFly(true)
        return S._hoverCompromisedTick(why, false)
      end
      local gUp = S._gmcpFlying()
      if gUp and not S.hoverSeenUpAt then S.hoverSeenUpAt = now() end
      local lineUp = (tonumber(S.flightUpAt) and tonumber(S.flightUpAt) >= (tonumber(S.recoverStarted) or 0))
        and tonumber(S.flightUpAt) or nil
      local tookOff = lineUp or S.hoverSeenUpAt
      if S.hoverSeenUpAt and lineUp and S.hoverSeenUpAt < lineUp then tookOff = S.hoverSeenUpAt end
      if tookOff then
        if (now() - tookOff) >= (tonumber(S.ARRIVE_SETTLE) or 1.5) then
          -- (a) We were seen UP this hover and gmcp no longer says so: knocked, dragged or dropped
          -- out of the sky by ANY line. Keyed on having SEEN "Flying above" this hover, not on
          -- flightConfirmed: a stale confirmation cannot fire it, and most fly sources have no
          -- captured line at all (only the ring's, 022). "Seen" is stamped by the gmcp.Room handler
          -- at the rename itself and by this tick. Skipped under dementia, where the room name is an
          -- invention (005) and could drop the prefix while we are up, and when gmcp names no room.
          local demented = M.map and M.map.drActive and M.map.drActive()
          local named = gmcp and gmcp.Room and gmcp.Room.Info and type(gmcp.Room.Info.name) == "string"
          if S.hoverSeenUpAt and not gUp and named and not demented then
            return S._hoverCompromisedTick("no longer airborne", true)
          end
          -- (b) Company while we are UP. Char.Items reflects the SKY while airborne (v4.7.125),
          -- and own denizens are filtered (008). Only asked when gmcp says we are in the air.
          if gUp and M._roomHasDenizens and M._roomHasDenizens() then
            return S._hoverCompromisedTick("company in the air", true)
          end
        end
      elseif (now() - (tonumber(S.recoverStarted) or 0)) >= (tonumber(S.FLY_CONFIRM_MAX) or 10) then
        -- (c) No airborne evidence at all within the budget: refused, eaten or bound. NOT latched --
        -- every cause is transient (a stupidity-eaten command, balance latency), and the ripple-wide
        -- latch is for things that live on the ripple (a flyer, a dragger).
        return S._hoverCompromisedTick("the fly never took", false)
      end
    end
    -- NEVER SILENT, NEVER STUCK (v4.7.389): status line, quicklook cadence, and the stall release.
    if S._recoverWatch(s) then return true end
    -- The Hot Springs heal while we heal anyway (S._hotSpringsWait): the attack is held here.
    S._hotSpringsWait(S.recoverGround and "in the ground recovery" or "in the recovery hover")
    -- CONFIRM WITH DIAGNOSE (v4.7.233, user: "when tumbling we should ensure we heal to full
    -- and nothing on diagnose"). `S._afflicted()` reads our CLIENT-SIDE tracking, which is
    -- exactly the thing that is unreliable after a chaotic fight -- the death log has
    -- afflictions arriving faster than they were being cured. So the first time we believe we
    -- are clean, send one DIAGNOSE and require the NEXT tick to still agree; the existing
    -- affliction triggers fold its output back into ataxia.afflictions. One extra tick, once
    -- per recovery, and it is the difference between "we think we are clean" and "we are".
    local healed = S._recoverHealed()
    if healed and not S.recoverDiagnosed then
      -- The confirming DIAGNOSE spends equilibrium too (2026-11-30): it waits while an escape does.
      local owns, ownWhy = ataxia_escapeOwnsEq()
      if owns then
        S._sayOnce("diag-held", "<grey>healed, the confirming DIAGNOSE waits<reset>: " .. tostring(ownWhy) .. ".", "hold", "diagnose")
        S._armRecoverHold()
        if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
        return true
      end
      S._why("diagnose", "healed by our own tracking (" .. hpp() .. "%): one DIAGNOSE confirms before we land")
      S.recoverDiagnosed = true
      send("diagnose")
      S._armRecoverHold()
      if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
      return true
    end
    if healed or (now() - (S.recoverStarted or 0)) > RECOVER_MAX then
      S.recoverDiagnosed = nil
      S.recoverTarget = nil -- v4.7.370
      S._restoreRetreat() -- v4.7.482: a recovery that ended gives the retreat back, however it ended
      -- Only land if we are actually up: a ground recovery sending "land" every time is
      -- noise, and noise in the escape path is how a real refusal gets missed.
      if S.flying then send("land") end
      S.flying = nil
      S.flightConfirmed, S.hoverSeenUpAt = nil, nil -- v4.7.321: no evidence carries into the next hover
      S.recoverGround = nil
      S._clearHold()
      S.state = "idle"
      S._decide(healed and "land and resume" or "land at the cap",
        healed and "<green>fully recovered<reset> (" .. hpp() .. "%, aff-free) -- landing and resuming."
        or "<grey>recover cap hit -- landing and handing back.")
      -- THE WAY BACK AFTER A LOCK RETREAT (2026-12-01, user: "Heal up and then go back in."). Healed on
      -- the ground next door: walk back into the room we left. At the cap it is dropped, with the reason.
      if S._lockGoBack() then return true end
      if S._outGoBack() then return true end -- 2026-12-04: the player's ESCAPE goes back in too
      -- LANDING BLINDNESS (live catch 2026-07-27): while airborne, gmcp Char.Items
      -- reflects the SKY, so denizensHere is EMPTY. Handing this tick straight back
      -- made the explorer read the mob-filled ground room as "room clear" and queue
      -- a move that walked OUT of the fight the moment we touched down. Treat the
      -- landing like an ARRIVAL instead: consume the tick, open the settle window,
      -- and let the land's own Room/Items re-push drive the next decision on real
      -- ground data (the scheduled tick is the no-event backstop -- never wedges).
      if M.explore then M.explore.settling = true end
      if M._scheduleTick then M._scheduleTick() end
      return true
    end
    -- The escape's fly can be eaten just like the Pinnacle pull was (stupidity
    -- replaces queued commands with involuntary actions): S.flying is optimistic
    -- until the flight line confirms (trigger 022 -> S.onFlightUp). Grounded-but-
    -- gated is the worst of both worlds, so re-send each tick until we're really
    -- up. gmcp's "Flying above" counts as up too (v4.7.321): only the ring's
    -- line is captured (022), so on every other fly source this used to re-send
    -- `fly` every tick of a hover that was already airborne.
    if S.flying and not S.flightConfirmed and not S._gmcpFlying() then
      local canFly, why = S._canFly()
      if not canFly then return S._hoverCompromisedTick(why, false) end
      S._why("fly again", "the hover's fly is not confirmed (no flight line, gmcp not airborne)")
      S._queueMove({ "stand", "fly" }) -- v4.7.515
    end
    S._armRecoverHold()
    if M._scheduleTick then M._scheduleTick(RECOVER_TICK) end
    return true
  end

  -- A Magi reflection stand holds the room (basher/017): no pull, no ladder, no kite while it does.
  if ataxiaBasher_magiReflectHolds and hpp() <= S.escapeLine() then
    local okR, holds = pcall(ataxiaBasher_magiReflectHolds, hpp())
    if okR and holds then return true end
  end

  -- A Magi below the escape line kites instead of the ladder (v4.7.530, mnemosyne/018).
  do
    local K = M.magiKite
    if K and K.tryStart and hpp() <= S.escapeLine() then
      local okK, started = pcall(K.tryStart, hpp())
      if okK and started then return true end
    end
  end

  -- Low-HP escape (HP-gated only; see _beginEscape). Already-airborne (kiting) just
  -- converts in place -- no land/fly churn.
  do
    local s = S._cfg()
    -- A SPENT RETREAT HAS NO GROUND LADDER TO RUN (v4.7.482), so the states below decide. An early
    -- return here, the way a followed retreat does it, would skip the branch that heals where an
    -- escape lands. The hover needs no retreat, so outdoors this still runs.
    local noLadder = S._spentRefuses() and (S._indoors() or not S._canHover(true)) -- 2026-11-20 exemption
    if s.escape ~= false and hpp() <= S.escapeLine() and not noLadder then
      -- THE SAME BOUND onVitals HAS (v4.7.314). These two paths call _beginEscape for the same
      -- reason and only onVitals was throttled, so this one ran on every tick -- and each pass
      -- reset the tactic (`cq all`) and re-entered the escape machinery. Share the stamp as well
      -- as the constant: two unsynchronised clocks on one emergency is how the churn came back.
      if S._lastEmergencyAt and (now() - S._lastEmergencyAt) < EMERGENCY_COOLDOWN then
        if S._whyOn() then
          S._why("hold", "LOW HP " .. hpp() .. "%, but an emergency started "
            .. string.format("%.1f", now() - S._lastEmergencyAt) .. "s ago (cooldown " .. EMERGENCY_COOLDOWN .. "s)", "escape")
        end
        return false
      end
      -- Bound: no stamp, so the first free moment acts at once (v4.7.370). onVitals says so.
      if S._bound() then                       -- bound: nothing to do but cure and fight
        S._why("hold", "LOW HP, but bound: cure and fight, leave the moment we are free", "escape")
        return false
      end
      -- Both legs broken does NOT block the ground escape: it tumbles (v4.7.513).
      S._lastEmergencyAt = now()
      if S._escapeOwns() then return true end -- v4.7.321 review: an escape is already in flight
      if S.flying and not landForAirborne() then
        return S._convertToHover(hpp())
      end
      -- Followed / U-turn: fight here, and do not tear down what we have first (v4.7.370).
      local block = S._retreatBlock()
      if block then
        if S._whyOn() then S._why("hold", "LOW HP " .. hpp() .. "% -- NOT leaving: " .. tostring(block), "escape") end
        return false
      end
      if S.state ~= "idle" then S.reset("low-hp escape") end
      if S._beginEscape() then return true end
      if S._whyOn() then S._why("hold", "LOW HP " .. hpp() .. "% -- NOT leaving: " .. tostring(S._escapeNo or "no route out"), "escape") end
    end
  end

  if S.state == "pulling" then
    -- IN, HIT, OUT (2026-12-01): sent from next door, the entry has not taken us in yet.
    local hr = S._hitRun
    if hr and hr.inHit and not hr.arrivedIn then
      if S._hitRunArrived() then return true end
      if cur ~= nil and cur == S.funnelRoom then
        if (now() - (tonumber(hr.inHitAt) or now())) <= HOLD_TIMEOUT then return true end -- it waits in the queue
        S._hitRunInLost("no arrival in " .. HOLD_TIMEOUT .. " s")
        return true
      end
    end
    -- A funnel room is somewhere we went TO: never the room we are pulling out of (v4.7.378).
    if cur ~= nil and cur == S.funnelRoom and S.funnelRoom ~= S.swarmRoom then
      S._enterFunnel()
      return true
    elseif cur ~= S.swarmRoom then
      -- AN ESCAPE HEALS WHERE IT LANDS (v4.7.378). This reset and handed the tick back, and the
      -- sweep read the quiet room as cleared and walked on -- at 71%, blind and chased, into two
      -- rooms we had never seen and onto the monstrosity that killed us. Now we stay until we are
      -- fit to go on (the same bar as going back into a room we fled: returnAt and cured).
      -- The player's ESCAPE heals here even when we land fit (2026-12-04): its order is "heal, then back in".
      if S._escaping and (not S._mayReturn() or S.outActive()) then return S._recoverHere("escaped") end
      S.reset("lost mid-pull")
      -- Fit on landing after a lock retreat (the cures landed in the air): straight back in (2026-12-01).
      if S._lockGoBack() then return true end
      return false
    end
    -- Still in the swarm room, chain pending: keep who is here for the next way back in (S._hitRunGoIn).
    if hr then hr.seen = S._idsHere() end
    return true -- still in the swarm room, chain pending -- hold navigation
  end

  if S.state == "funnel" then
    if cur ~= S.funnelRoom then S.reset("left the funnel room"); return false end
    if M._roomHasDenizens and M._roomHasDenizens() then
      -- A fight in the funnel room: the bleed wait starts again (008 M._bleedWaitReset; the sweep's
      -- M._fightResetsWaits is not reached while the swarm owns the tick).
      if M._bleedWaitReset then M._bleedWaitReset() end
      local n = (M._denizenCount and M._denizenCount()) or 0
      if n > (S.peakFollowers or 0) then S.peakFollowers = n end
      local s = S._cfg()
      if n >= S.threshold() and s.kite and not S.flying
         and S.mode ~= "wall" and not S._indoors() and S._canFly() then
        -- The swarm followed us outdoors: fly-kite. The decorator turns every attack
        -- into land;<attack>;fly -- we touch ground only for the swing.
        S.flying = true
        S._queueMove({ "stand", "fly" }) -- v4.7.515
        S._decide("fly-kite", "<indian_red>the swarm followed (" .. n .. ")<reset> outdoors -- <cyan>FLY-KITE<reset> (land/hit/fly each balance).")
      elseif S.flying and n < S.threshold() then
        -- Thinned out: come down and finish the stragglers grounded.
        S.flying = nil
        send("land")
        S._decide("land", "thinned to " .. n .. " -- landing to finish them.")
      elseif not S.announcedFollow then
        if n >= S.threshold() then
          S._decide("hold this room", "<indian_red>the swarm followed (" .. n .. ")<reset> -- "
            .. (S.mode == "wall" and "holding behind the wall" or "holding this room") .. ".")
        else
          S._decide("fight followers", n .. " follower(s) -- basher on them.")
        end
      end
      S.announcedFollow = true
      S.funnelAt = now() -- fighting counts as activity; window restarts after the kill
      -- ...and the clock restarts with it, or the refresh only moves a deadline nothing watches.
      S._armFunnelTimer(S._funnelWindow())
      return true
    end
    local window = S._funnelWindow()
    local remain = (S.funnelAt or 0) + window - now()
    if remain > 0 then
      -- Nobody has followed yet: the Hot Springs heal while we wait (S._hotSpringsWait).
      S._hotSpringsWait("in the funnel room's wait")
      -- The DEDICATED timer, not M._scheduleTick: the shared one is last-call-wins, so an
      -- unrelated caller re-arming it at 1.5s or 3s silently pushed this deadline out.
      S._armFunnelTimer(remain)
      return true
    end
    S._clearFunnelTimer()
    return S._beginReenter()
  end

  if S.state == "reenter" then
    if cur == S.swarmRoom then
      S.state = "idle" -- fall through to a fresh assess of the (changed) room
      S._hitRun = nil  -- a hit-and-run cycle ends back in its room; the assess decides the next one
    elseif cur ~= S.funnelRoom then
      S.reset("lost mid-reenter")
      return false
    else
      return true -- move pending / retrying
    end
  end

  -- NAVIGATION ENDS HERE WHILE THE SWEEP IS SUSPENDED (v4.7.263).
  --
  -- Everything ABOVE this line is completion or self-preservation -- the panic branch, the
  -- recovery loop, the funnel window, the re-entry -- and must keep running through the boon
  -- screen: "finish escaping, never start hunting". Everything BELOW starts something new: the
  -- wall melt (cleanup for a LATER walk) and the assess -> pull, which commits to a funnel cycle
  -- that walks the grid and spends per-room budgets on a ripple that is already over.
  --
  -- Refused HERE rather than inside S._beginPull, because that helper STAMPS (S.pulls, entrySnap,
  -- swarmPullDir, the arm-timeout timer) and a stamping helper must not survive a caller-side
  -- refusal -- the ataxiaBasher_infGravehands lesson. One gate, at the single call site.
  --
  -- Note S._enabled() is deliberately NOT pause-aware: it gates S.onVitals and S.disengage too,
  -- so a pause check there would kill the escape ladder, the panic tumble, the tincture and the
  -- forced disengage in one line -- the reported bug with its sign flipped.
  if M._navRefusal and M._navRefusal() then return true end

  -- idle: assess the room we're standing in
  if not (M._roomHasDenizens and M._roomHasDenizens()) then
    S.pursuedAt = nil -- v4.7.370: the fight that followed us is over
    -- THE RETREAT COMES BACK WITH OUR HEALTH (v4.7.482). The room is empty, but at low HP the sweep
    -- must not walk on: it would meet the next room with no retreat left. Heal here first; that
    -- recovery's end gives the retreat back.
    if S._retreatSpent() then
      if not S._mayReturn() then return S._recoverHere("the room is clear") end
      S._restoreRetreat()
    end
    -- The landing room of a lock retreat is clear and we are fit: back into the room we left
    -- (2026-12-01). Unfit, the recovery above heals first and its end walks us back.
    if S._lockReturn then
      if not S._mayReturn() then return S._recoverHere("the room is clear (a lock retreat waits to go back in)") end
      if S._lockGoBack() then return true end
    end
    if S._outHold() then return true end -- 2026-12-04: the player's ESCAPE heals here, then goes back in
    -- Room done. If our icewall from the wall tactic still stands on the funnel
    -- edge, melt it before handing the tick back -- an intact wall makes every
    -- later plain walk on that edge fail (the 008 wall-leap reflex recovers, but
    -- a melted edge walks free). Hardened per review: the melt is balance-gated
    -- and sits in the free queue for a round, so (a) HOLD attack dispatch (a
    -- roamer's arrival would addclearfull the melt away), (b) clear the memory
    -- only on CONFIRMATION (trigger 026 -> onWallMelted) -- a wiped/whiffed melt
    -- re-sends on the next empty assess -- and (c) bound the retries: after 4,
    -- leave the wall to the leap reflex. Consume the tick each attempt so the
    -- explorer's own `queue addclear free` move cannot wipe the queued melt.
    -- GIVING UP THE MELT KEEPS A WALL THE GAME SHOWED (2026-12-07). Until then the give-up ERASED
    -- wallRaised[cur]: the wall still stood, but the explorer's walk (008 M._exploreMove) no longer knew
    -- it, walked into it ("A wall blocks your way.", kb/raw/live/2026-12-07_disrupted_eq_stuck_margam.txt)
    -- and the echo's "walks will leap it" was not true. But wallRaised is also written on our own SEND
    -- (the escape suffix), before the game confirms. So the give-up keeps it only when the room's icewall
    -- line (highlighting/001, S.wallSeenAt) came at or after the first melt try; else it clears it as
    -- before. _meltGaveUp[room] stops the melt from starting again in that room.
    if cur and S.wallRaised and S.wallRaised[cur] and not (S._meltGaveUp and S._meltGaveUp[cur]) then
      S._meltTries = (S._meltRoom == cur) and ((S._meltTries or 0) + 1) or 1
      S._meltRoom = cur
      if S._meltTries == 1 then S._meltFirstAt = now() end
      local flame = S._bracers("flame")
      if S._meltTries > 4 or not flame then
        S._meltGaveUp = S._meltGaveUp or {}
        S._meltGaveUp[cur] = true
        local seen = S.wallSeenAt and tonumber(S.wallSeenAt[cur])
        local shown = seen and seen >= (tonumber(S._meltFirstAt) or math.huge)
        if not shown then S.wallRaised[cur] = nil end
        S._meltRoom, S._meltTries, S._meltFirstAt = nil, nil, nil
        S._decide("leave the wall", "<grey>" .. (flame and "wall didn't melt after 4 tries" or "no Bracers of Flame to melt the wall")
          .. (shown and " -- leaving it (the room shows it: walks will leap it)."
            or " -- leaving it (no icewall line since the first try: forgotten)."))
        return false
      end
      ataxiaTemp.swarmHold = true
      if S._holdT then pcall(killTimer, S._holdT) end
      S._holdT = tempTimer(4, function() S._holdT = nil; ataxiaTemp.swarmHold = nil end)
      sendNoted("queue addclear free point " .. flame .. " at icewall", "the icewall melt")
      if M._scheduleTick then M._scheduleTick(2) end
      if S._meltTries == 1 then
        S._decide("melt the wall", "room done -- melting our wall so the sweep can walk that edge again.")
      end
      return true
    end
    return false
  end
  -- HIT AND RUN WHERE THE DENIZENS HIT HARD (2026-12-01, S._maybeHitRun), at any count, before the
  -- swarm's own pull. It refuses (and says why) or does not apply: the old rules below run unchanged.
  if S._maybeHitRun(hpp()) then return true end
  if cur and S.noTactics[cur] then return false end
  local n = (M._denizenCount and M._denizenCount()) or 0
  local crowded, why, g = S._crowded(n)
  if not crowded then return false end
  -- A swarm that follows every retreat follows a pull too (v4.7.370): fight in place.
  if S._pursued() then
    S._sayOnce("pursued-pull", why .. ", and this swarm follows -- <grey>no pull<reset>, fighting in place.", "hold", "pull")
    return false
  end
  -- A pull leaves the room too (v4.7.482): the one retreat is spent, so these get killed here.
  if S._retreatSpent() then
    S._sayOnce("spent-pull", why .. ", but we already left one room -- <grey>no pull<reset>, fighting in place.", "hold", "pull")
    return false
  end
  -- DYING FAST, THEN A HEAL, IS NOT A PULL (2026-11-30, the Dyissan death): 0.5 s after "DYING FAST
  -- -- bound -- leaving the moment we are free" a potash heal read 93% and this branch started a pull
  -- whose hit was a 4.69 s stormhammer. Within the dying-fast memory no pull hit at all: the escape
  -- goes first (S.onVitals leaves on the memory; the danger level's disengage too).
  do
    local recent, ago = S.dyingFastRecent()
    if recent then
      S._sayOnce("dying-pull", why .. ", but DYING FAST " .. string.format("%.1f", ago or 0)
        .. "s ago -- <grey>no pull hit<reset>: the escape goes first.", "hold", "pull")
      return false
    end
  end
  -- Hit-and-run continuation (user doctrine, Putoran-wildcat log 2026-07-26: nothing
  -- follows, so each cycle is one safe swing -- "continue hit and run until the room
  -- is cleared or below 3 denizens"). A re-entry showing PROGRESS since the last pull
  -- -- fewer denizens (a kill), or the SAME focused target chipped lower -- REFUNDS
  -- the pull budget: the loop is working, keep cycling. Only unproductive cycles
  -- (nothing died, no chip -- e.g. a soldier "tending his wounds" back to full while
  -- we funnel) spend budget, so a true stalemate still caps and fights in place.
  S._pullProgress(cur, n, g)
  local shortBack, longBack, shortFwd = S._backDir()
  if not shortBack then
    -- No valid pull route (first grid room, stale fromDir): fight in place.
    if cur and not S.noTactics[cur] then
      S.noTactics[cur] = true
      S._decide("hold", n .. " denizens but <grey>no valid pull route<reset> -- fighting in place.", "pull")
    end
    return false
  end
  -- Route by terrain (user-confirmed flow): INDOORS -> wall the door we came through
  -- and leap it (fly is unavailable inside); OUTDOORS -> plain pull, and if the swarm
  -- chases, the funnel branch escalates to the fly-kite.
  --
  -- ROLL HIDE OUTRANKS THE ICEWALL (v4.7.223, user: "if we have roll hide boon, we dont need
  -- to icewall, just tumble out"). The wall was never a barrier -- denizens walk through
  -- icewalls without Maklak's Promise, so it only ever PACED the swarm -- and it costs a
  -- balance-gated `point <bracers>`, a wall-memory entry, and a melt cycle when the room
  -- empties. The boon sheds every pursuer outright, which is strictly better than pacing them
  -- and free of all three costs. So when it is up we take the plain pull and tumble out of it.
  -- ICE OUTRANKS THE ICEWALL TOO (v4.7.370, user: "With ice, try tumbling instead"). The wall is
  -- crossed by a jump, and the jump is what slips; the plain pull's step-out tumbles instead.
  local icy = cur and S.icyRooms and S.icyRooms[cur]
  -- Terror of the Skies sheds them on a plain step (v4.7.447): the same reason, the same pull.
  local mode = (S._indoors() and S._icewallOn() and not S._shedsPursuers() and not icy) and "wall" or "pull"
  return S._beginPull(shortBack, longBack, shortFwd, n, mode)
end

-- Vitals-driven emergency wake-up. The explorer tick is EVENT-driven (arrivals,
-- target-list changes, a 30s watchdog): a stationary slugfest generates almost none,
-- and the Pinnacle death crossed the escape threshold and died between ticks -- the
-- single evaluation in the final seconds landed on a potash heal bounce. This runs
-- on every prompt instead, and unlike the tick path it acts even while a pull is in
-- flight (the explorer `moving` guard blinded the old path for the pull's full 8s).
-- ---------------------------------------------------------------------------
-- WRATH AND RIGHTEOUSNESS (v4.7.372, user-directed)
-- ---------------------------------------------------------------------------
--   "When you would die, the power of Righteous Fire will allow you to restore yourself to full
--    health and instantly slay the non-boss denizen that defeated you. This effect carries a
--    cooldown of 1 hours."
-- User, v4.7.372: "When we have this and die, we should escape the room. and def up."
-- User, 2026-11-23 (v4.7.512), which REPLACES the escape: "with boon wrath and righteousness and
-- we die, we need to continue to attack if more than one denizen in there. We usually turn off
-- all systems."
--
-- The boon saved us at full health and slew the denizen that did it. So: re-raise the current
-- defence profile (systemDefup -- the `defup` alias's own path) and FIGHT ON. The basher stays on
-- and takes the next denizen; with none left the sweep goes on. The fight's pursuit memory and the
-- disengage cooldown are cleared and the one retreat is given back: the next death is real for an
-- hour, and the ladder must be free to leave if this room turns bad again.
--
-- "We usually turn off all systems" is the death path: "You have been slain by" (triggers 407 and
-- mnemosyne/007) disables the basher, clears the queue and stops the sweep. Whether the game
-- prints that line at a save is NOT KNOWN (no save is captured). So a death signal that comes
-- while the boon can save us is HELD for RF_VERIFY seconds (S.deathHold) and judged by the state
-- we can see: ALIVE in the room we were slain in, it was the save and nothing is turned off;
-- no health, or another room, is a real death, and the held handlers run then. Not "at full
-- health": by then we have fought for RF_VERIFY seconds, and a save judged at 93% was a death
-- (review, v4.7.512). The hold is session state on ataxiaTemp: `S` is saved to disk, and a hold
-- that came back from a save had no timer and held every later death for ever (same review).
--
-- THE PROC LINE (v4.7.518, the maintainer's paste 2026-11-24): trigger mnemosyne/115 matches "Fire
-- surges about you, restoring you from death's cold brink" and calls S.onRighteousFire. This
-- detector stays the backstop. It reads the prompt: holding the boon, off its hour,
-- denizens in the room, health jumping by RF_JUMP points or more to RF_FULL% or more in one prompt.
-- A lethal hit can land and the restore apply before the next prompt, so the "before" reading is
-- not required to be low -- only far below full. Heals that size do not otherwise happen mid-fight;
-- the full restores we do know of (Homebound's raido) move us out of the room first.
S.RF_JUMP = 45
S.RF_FULL = 95
S.RF_COOLDOWN = 3600
S.RF_VERIFY = 1.5 -- seconds a death signal waits for proof that it was the boon's save

local function rfSince() return now() - (tonumber(S._rfAt) or -1e9) end

local function dropDeathHold()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.rfDeathHold = nil
  if ataxiaTemp.rfDeathHoldT then pcall(killTimer, ataxiaTemp.rfDeathHoldT); ataxiaTemp.rfDeathHoldT = nil end
end

-- The live hold, or nil. A hold older than its timer allows is one whose timer was lost.
local function deathHoldNow()
  local h = ataxiaTemp and ataxiaTemp.rfDeathHold
  if h and (now() - (tonumber(h.at) or 0)) > S.RF_VERIFY * 2 then
    dropDeathHold()
    return nil
  end
  return h
end

local function roomNow()
  return (M.map and M.map.current) or (gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.num)
end

function S.onRighteousFire(how)
  S._rfAt = now()
  dropDeathHold() -- the save is proven: a held death handler must never run
  local left = (M._denizenCount and M._denizenCount()) or 0
  S._decide("fight on", "<gold>RIGHTEOUS FIRE<reset> -- saved from death" .. (how and (" (" .. how .. ")") or "")
    .. "; defences up, " .. (left > 0 and (left .. " denizen(s) here -- fighting on.")
                                       or "the room is clear -- going on."))
  local d = ataxia and ataxia.settings and ataxia.settings.defences
  if systemDefup and d and type(d.current) == "string" and d.current ~= "" then
    pcall(systemDefup, d.current)
  end
  S.pursuedAt, S._lastDisengageAt = nil, nil
  S._restoreRetreat() -- v4.7.482: a full heal gives the one retreat back
  if left > 0 and ataxiaBasher_attack then pcall(ataxiaBasher_attack) end
  return true
end

-- Can the boon still save us? Its hour is counted from the last save we saw.
function S._rfReady()
  if not mnemWrathRighteousness then return false end
  return rfSince() >= S.RF_COOLDOWN
end

-- A death signal ("You have been slain by"). Returns true when the caller must NOT act now:
-- `fn` is kept, and runs only when the death proves real. One hold serves every caller; `key`
-- names the caller so that the same handler is not kept twice.
function S.deathHold(key, fn)
  -- The slain line of a save we ALREADY saw (its jump in health came first, in Char.Vitals):
  -- nothing to judge and nothing to run later. Only while we are alive -- a death inside those
  -- seconds is real, and it shows as no health.
  if mnemWrathRighteousness and rfSince() <= S.RF_VERIFY * 2 and hppRawFresh() > 0 then return true end
  if not S._rfReady() then return false end
  ataxiaTemp = ataxiaTemp or {}
  local h = deathHoldNow()
  if not h then
    h = { at = now(), room = roomNow(), fns = {}, order = {} }
    ataxiaTemp.rfDeathHold = h
    if ataxiaTemp.rfDeathHoldT then pcall(killTimer, ataxiaTemp.rfDeathHoldT) end
    ataxiaTemp.rfDeathHoldT = tempTimer(S.RF_VERIFY, function()
      ataxiaTemp.rfDeathHoldT = nil
      S._resolveDeathHold()
    end)
    S._decide("hold the death", "<gold>slain line with Wrath and Righteousness ready<reset> -- " .. S.RF_VERIFY
      .. "s to see if it was the save; nothing is turned off yet.")
  end
  if not h.fns[key] then h.order[#h.order + 1] = key end
  h.fns[key] = fn
  return true
end

-- A death that is certainly real (our starburst tattoo): run the held handlers now.
function S.deathIsReal(why)
  local h = deathHoldNow()
  if not h then return false end
  dropDeathHold()
  S._decide("stop", "<indian_red>the death is real<reset> (" .. tostring(why) .. ") -- stopping.")
  for _, key in ipairs(h.order) do pcall(h.fns[key]) end
  return true
end

-- RF_VERIFY seconds after the death signal: the save, or a real death?
function S._resolveDeathHold()
  local h = deathHoldNow()
  if not h then return nil end
  local hp = hppRawFresh()
  local room = roomNow()
  if hp > 0 and room == h.room then
    dropDeathHold()
    if rfSince() > S.RF_VERIFY * 2 then
      S.onRighteousFire("slain line, then alive at " .. hp .. "% in the same room")
    end
    return true
  end
  S.deathIsReal(hp .. "% health" .. (room ~= h.room and ", room changed" or ""))
  return false
end

function S._checkRighteousFire(hp)
  local prev = tonumber(S._prevHp)
  if hp and hp > 0 then S._prevHp = hp end
  if not mnemWrathRighteousness then return false end
  if not (prev and hp and hp >= S.RF_FULL and (hp - prev) >= S.RF_JUMP) then return false end
  if (now() - (tonumber(S._rfAt) or -1e9)) < S.RF_COOLDOWN then return false end
  if not (M._roomHasDenizens and M._roomHasDenizens()) then return false end
  S.onRighteousFire("health " .. prev .. "% -> " .. hp .. "% in one prompt")
  return true
end

function S.onVitals()
  if not S._enabled() then
    -- THE MAGI KITE RUNS WITHOUT THE EXPLORER (2026-11-30, mnemosyne/018 K.movable): nothing else in
    -- this handler does, but a kite that is running takes its look on every prompt (its own K.TICK
    -- clock is the other driver).
    local K = M.magiKite
    if K and K.active and K.active() then pcall(K.step, hppFresh()) end
    return
  end
  -- THE DYING-FAST MEMORY (2026-11-30): stamped on every prompt the watchdog fires, in every state,
  -- so a heal on the next prompt does not erase the intent to leave (S.dyingFastRecent).
  local extreme = (ataxiaBasher_isDamageRateExtreme and ataxiaBasher_isDamageRateExtreme()) and true or false
  if extreme then S._dyingFastAt = now() end
  S._checkPursuit()  -- v4.7.370
  S._resendWhenFree() -- v4.7.370
  S._hitRunArrived() -- 2026-12-01: in, hit, out -- the step out's watch starts in the room
  pcall(S._entryWatch) -- 2026-12-07: the escape bound's entries, before the hover's early return below
  if S._checkRighteousFire(hppRawFresh()) then return end -- v4.7.372; the game's own number (v4.7.512)
  if S.state == "recovering" then return end -- the hover loop owns it (self-ticking)
  local s = S._cfg()
  local hp = hppFresh()
  if hp <= 0 then return end -- blackout sentinel: vitals unknown, never "dying"
  -- Heal FIRST, then decide whether to leave (v4.7.241): a third of our health back may mean
  -- the retreat is not needed at all, and it costs nothing we were going to spend anyway.
  -- Gated on the boon and on a command being configured, so it is inert for everyone else.
  S._maybeTincture(hp)
  -- THE MOVE LOCK (v4.7.243). This is the worst of the tumble-cancel paths and the reason the
  -- lock exists: a Roll Hide panic tumble leaves `S.state == "pulling"`, so the ONLY early
  -- return above is the `recovering` one -- two seconds later this function fires `cq all` and
  -- `_beginEscape` -> `stand;leap <dir>`, cancelling a tumble that was 2s from landing. It sits
  -- BELOW _maybeTincture on purpose: healing is not movement, and mid-tumble at crash HP is
  -- exactly when we want the tincture.
  if S.moveLocked() then return end
  -- SECLUSION (v4.7.385): at the panic floor, the hermit fling heals AND leaves -- ahead of the
  -- Roll Hide tumble and the ladder. Shares the emergency clock.
  if not (S._lastEmergencyAt and (now() - S._lastEmergencyAt) < EMERGENCY_COOLDOWN)
     and S._maybeSeclusion(hp) then
    return
  end
  -- THE MAGI KITE (v4.7.530, mnemosyne/018) owns every prompt while it runs: cast, step out, come
  -- back. When it stops it says why and returns false, and the ladder below decides on this prompt.
  local K = M.magiKite
  if K and K.active and K.active() then
    local okK, owns = pcall(K.step, hp)
    if okK and owns then return end
  end
  local wantPanic = s.panic ~= false and S._shedsPursuers() and S._panicHpHit(hp)
  local wantEscape = s.escape ~= false and hp <= S.escapeLine()
  -- THE DAMAGE WATCHDOG, EVALUATED HERE (v4.7.243). It used to live only inside
  -- `ataxiaBasher_attack`, BELOW the three holds -- so it fell silent the moment an escape was in
  -- flight, which is precisely when the question "is this fight killing us faster than we can
  -- leave?" matters. This function runs on every prompt and reads none of the holds.
  --
  -- It is an OR with the HP gate, not a replacement: the HP gate answers "we are nearly dead",
  -- this answers "we will be dead in six seconds" -- and against 2,150 HP/s that fires at ~13,000
  -- HP, near full health, which is the whole point. Costs one arithmetic pass over two short
  -- sample lists; the `wantEscape` short-circuit means it is not even reached on a healthy prompt.
  local byRate, byMemory = false, nil
  if not wantEscape and s.escape ~= false and extreme then
    wantEscape, byRate = true, true
  end
  -- THE INTENT OUTLIVES ONE HEAL (2026-11-30). The Dyissan death read 66% DYING FAST (bound), then
  -- 93% after a potash crystal, and the intent was gone. Within the memory, and with no escape
  -- started since, this prompt still leaves.
  if not wantEscape and s.escape ~= false then
    local recent, ago = S.dyingFastRecent()
    if recent then wantEscape, byRate, byMemory = true, true, ago end
  end
  if not (wantPanic or wantEscape) then
    -- THE LOCK RETREAT (2026-12-01): a lock coming needs no low health (S._maybeLockRetreat).
    if S._maybeLockRetreat(hp) then return end
    -- HIT AND RUN (2026-12-01): a hard hit here starts the cycle on this prompt, not at the next
    -- explorer tick (a fight sends few of those). After the lock retreat: a lock forming is its.
    S._maybeHitRun(hp)
    return
  end
  if S._lastEmergencyAt and (now() - S._lastEmergencyAt) < EMERGENCY_COOLDOWN then
    if S._whyOn() then
      S._why("hold", (byRate and "DYING FAST" or "LOW HP") .. " at " .. hp .. "%, but an emergency started "
        .. string.format("%.1f", now() - S._lastEmergencyAt) .. "s ago (cooldown " .. EMERGENCY_COOLDOWN .. "s)", "escape")
    end
    return
  end
  -- THE LINE SAYS WHAT WE DO (v4.7.370). "DYING FAST ... leaving." printed five times in the death
  -- log on prompts where nothing left: entangled or paralysed, or an escape already under way.
  -- It is now printed only when an escape actually starts, and otherwise says why not.
  local head = "<indian_red>" .. (byRate and "DYING FAST" or "LOW HP") .. "<reset> -- " .. hp .. "%"
    .. ((byRate and byMemory) and (" (the watchdog fired " .. string.format("%.1f", byMemory) .. "s ago; one heal does not end it)")
      or (byRate and (" and ~" .. string.format("%.1f",
      (ataxiaBasher_secondsToLive and ataxiaBasher_secondsToLive()) or 0) .. "s to live at this rate")) or "")
  -- A ROOM OF SHIELD-SAFE DENIZENS (v4.7.519, the maintainer: "...so we know when to touch shield
  -- instead of running"). When every denizen here has only ever hit the shield, the shield stops
  -- all of it, and a retreat costs a balance and the room. The basher raises it and holds the stand
  -- to the return gate (basher/001, ataxiaBasher_safeStandBegin). One unknown or unsafe denizen, or
  -- any refusal, and the ladder below runs unchanged. Ahead of the bound wait: a stand already
  -- holding owns the moment, and a refused touch ends the stand after two tries.
  if ataxiaBasher_safeStandBegin then
    local okCall, ok, okWhy = pcall(ataxiaBasher_safeStandBegin, hp,
      (byRate and "DYING FAST" or "LOW HP") .. " at " .. hp .. "%")
    if okCall and ok then
      S._sayOnce("shieldsafe", head .. " -- NOT leaving: " .. tostring(okWhy) .. ".", "hold", "escape")
      return
    end
  end
  -- THE MAGI REFLECTION STAND (basher/017, user 2026-11-28): one denizen, reflection at me and heal
  -- here -- ahead of the kite and the ladder. It ends itself at its floor, on a lethal hit, or when no
  -- reflection rises, and then the kite and the ladder below decide on the same prompt.
  if ataxiaBasher_magiReflectHolds then
    local okR, holds, rwhy = pcall(ataxiaBasher_magiReflectHolds, hp)
    if okR and holds then
      S._sayOnce("reflect", head .. " -- NOT leaving: " .. tostring(rwhy) .. ".", "hold", "escape")
      return
    end
  end
  -- A MAGI BELOW THE ESCAPE LINE KITES INSTEAD (v4.7.530, mnemosyne/018). Only on health: the
  -- damage-rate alarm alone (byRate) is not the user's "in danger". K.tryStart says why it did not.
  if not byRate and K and K.tryStart then
    local okK, started = pcall(K.tryStart, hp)
    if okK and started then return end
  end
  -- BOUND: wait for it WITHOUT the cooldown stamp, so the first free prompt leaves at once
  -- (v4.7.370, user: "retry the command when we are free").
  if S._bound() then
    -- THE PROMISE MUST BE TRUE (v4.7.514). The oryx death printed "bound -- leaving the moment we
    -- are free" at 10:09:04.6, and the free prompt at 10:09:08.3 said "NOT leaving: we already left
    -- one room". Ask the same side-effect-free reader the free prompt asks, and say its answer now.
    local block = S._retreatBlock()
    if block then
      S._sayOnce("bound", head .. ", <grey>bound<reset> -- and free we still stay: " .. block .. ".", "hold", "escape")
    else
      S._sayOnce("bound", head .. ", but <grey>bound<reset> -- leaving the moment we are free.", "hold", "escape")
    end
    return
  end
  -- BOTH LEGS BROKEN: no wait (v4.7.513). v4.7.378 waited here for a leg to mend; the tumble
  -- needs no legs, and the wait killed us (Seasone, 2026-11-23: "LOW HP -- 23%, but both legs
  -- are broken -- leaving the moment they are mended.", slain 4 s later).
  S._lastEmergencyAt = now()
  -- HIT AND RUN TAKES A DYING-FAST ALARM IN ITS ROOM (2026-12-01, S.hitRunOwnsAlarm): above the
  -- escape line and the panic floor, the alarm is the hard hit itself. Out first, one heal, back in,
  -- instead of the ladder's 85%-and-cured recovery. Before the shed below: the cycle's own step out is
  -- the Roll Hide tumble when the boon is up (S._escapeCmds), so the shed still goes first. The health
  -- line and the panic floor (not byRate) stay the panic's and the ladder's; a lock forming is the lock
  -- retreat's (the cycle refuses and the lines below run).
  if byRate and not wantPanic then
    local okH, owns, hwhy = pcall(S.hitRunOwnsAlarm, hp)
    if okH and owns then
      S._why("hold", head .. " -- the hit and run has it: " .. tostring(hwhy), "escape")
      return
    end
  end
  -- ROLL HIDE FIRST FOR A DYING-FAST RETREAT (2026-11-30): with the shed ready, DYING FAST tumbles
  -- (S._maybePanic's `dyingFast`) instead of the mountjump below, which stays the fallback. An escape
  -- already under way keeps it: the shed replaces no move of ours (the HP panic is unchanged).
  local shedOnRate = byRate and not wantPanic and not S._escapeOwns()
  if (wantPanic or shedOnRate) and S._maybePanic(hp, shedOnRate) then
    if M._disarmMove then M._disarmMove() end -- a stale in-flight move must not gate the aftermath
    return
  end
  -- THE LOCK RETREAT (2026-12-01) before the HP ladder: the same disengage, with the lock's own
  -- exemption from the one-retreat latch and a way back in. The 2026-12-01 log was this prompt: DYING
  -- FAST 7.6 s ago, PRE-LOCK 2/3, and "NOT leaving: we already left one room".
  if S._maybeLockRetreat(hp, wantEscape) then return end
  if not wantEscape then return end
  -- AN ESCAPE WE STARTED OWNS THE SITUATION (deep review, v4.7.321). This path used to reset any
  -- non-idle state -- including the escape it had started itself two seconds earlier -- and
  -- re-run the ladder from an anchor `_tacticalArm` had already clobbered: the retreat was
  -- flushed (`cq all`), and the second `_beginEscape` either found no route (fight in place at low
  -- HP) or found one straight BACK into the room we fled. Pre-existing; v4.7.321's hover exit made
  -- it immediate. Bounded by S.ESCAPE_OWN so a stuck escape cannot wedge the ladder.
  if S._escapeOwns() then
    if byRate then
      -- THE CLAIM MUST BE TRUE (v4.7.515). The malagma death printed "the escape already under way
      -- has it" at 26.86 while nothing was under way. Say what the move is doing.
      local st, why = S._escapeMoveState()
      S._sayOnce("owns", head .. (S._pendingFree and " -- the escape is parked until we can move."
        or (st and (" -- the escape already under way has it (" .. st .. ": " .. tostring(why) .. ")."))
        or " -- the escape already under way has it."), "hold", "escape")
    end
    return
  end
  do
    local st, why = S._escapeMoveState()
    if st == "lost" then
      S._sayOnce("lostmove", head .. " -- the escape move is LOST (" .. tostring(why) .. "); acting again.", "act again")
    end
  end
  if S.flying and not landForAirborne() then return S._convertToHover(hp) end
  -- Followed, or the only door is a U-turn we are not fit for: fight here -- and ask BEFORE the
  -- reset, which would flush the round and drop the tactic for nothing (v4.7.314's rule).
  local block = S._retreatBlock()
  if block then
    S._sayOnce("block", head .. " -- NOT leaving: " .. block .. ".", "hold", "escape")
    return
  end
  if M._disarmMove then M._disarmMove() end -- an in-flight pull dies with the escape's reset
  if S.state ~= "idle" then S.reset("low-hp escape") end
  -- THE REAL REASON, AT THE REAL HEALTH (v4.7.378). The retreat line read the shared vitals
  -- (`hpp()`) and always said LOW HP -- the death log has "LOW HP (100%) -- retreating to recover",
  -- which was the damage-rate watchdog firing at full health.
  if S._beginEscape("<indian_red>" .. (byRate and "DYING FAST" or "LOW HP") .. " (" .. hp
      .. "%)<reset> -- retreating to recover") then
    if byRate then S._echo(head .. "; leaving.") end
  elseif byRate then
    S._sayOnce("noescape", head .. " -- NOT leaving: " .. (S._escapeNo or "no route out") .. ".", "hold", "escape")
  elseif S._whyOn() then
    S._why("hold", head .. " -- NOT leaving: " .. (S._escapeNo or "no route out") .. ".", "escape")
  end
end

-- The explorer's tactical-move timeout gave up (arrival never came).
function S.onMoveFailed()
  -- In, hit, out (2026-12-01): the entry sent from next door never took us in.
  if S._hitRunInLost("the move in never arrived (explorer timeout)") then return end
  S._clearHold()
  if S.state == "pulling" then
    -- The step-out was eaten (the Pinnacle death: razer stupidity replaces queued
    -- commands with involuntary actions) but the route is still GOOD -- we never
    -- left. _tacticalArm clobbered explore.fromRoom/fromDir with the pull itself,
    -- so without this restore the reassess finds "no valid pull route" and latches
    -- noTactics on exactly the room that most needs tactics. _backDir re-validates
    -- the restored anchor against the exit graph, and MAX_PULLS bounds the retries.
    if M.explore and S.funnelRoom and S.fwdShort
       and M.map and M.map.current == S.swarmRoom then
      M.explore.fromRoom = S.funnelRoom
      M.explore.fromDir = S.fwdShort
    end
    -- RETRY, do not just reassess (v4.7.235). Going idle here relies on the next tick
    -- re-deciding, and the explorer tick is EVENT-driven -- in a stationary slugfest almost
    -- nothing fires it. Against Seasone that gap was FOURTEEN SECONDS between the lost move
    -- and the next escape attempt, by which point both legs were broken and every action was
    -- refused. Re-send immediately, bounded, with the hold re-armed so the same attack
    -- dispatch cannot eat the retry the way it ate the original.
    local tries = (tonumber(S._pullRetries) or 0) + 1
    if tries <= (tonumber(S.PULL_RETRIES) or 2) and S.backShort and M._tacticalArm then
      S._pullRetries = tries
      S.escapeOn("pull retry") -- v4.7.243
      S._armRecoverHold()
      S._tacticalGo(S.backShort, "<indian_red>pull move lost<reset> -- retry " .. tries)
      return
    end
    S._pullRetries = nil
    S._forgetUnlandedRetreat() -- v4.7.482: we never left, so nothing is spent
    S._echo("<grey>pull move lost -- reassessing.")
    S.state = "idle"
  elseif S.state == "reenter" then
    S._echo("<grey>re-entry move lost -- reassessing.")
    S.state = "idle"
  end
end

-- THE HOVER IS NOT A SANCTUARY (v4.7.321, from a death). The recovery hover holds every attack
-- for up to RECOVER_MAX (60s) on the premise that the sky is untouchable. Against dream horrors it
-- was not, twice over:
--
--   A dream horror flies up to your level from below.               (they FOLLOW us up)
--   A dream horror swipes at you with one of its tentacles, sending you sprawling to the ground.
--   A dream horror swoops down from the skies to land beside you.   (we are on the ground now)
--
-- ...and then ~52 seconds of being mauled on the ground by two of them with every attack held,
-- the recovery cap, a re-hover that the web refused, and death. The ground recovery has always
-- handed back when company arrives; the hover never checked, because the sky was assumed empty.
--
-- One exit for every way the premise fails. The sky is marked unsafe for the rest of the ripple
-- (the S.grounded latch the tentacle-drag already uses -- whatever did this lives on this ripple),
-- we get out of the air if gmcp says we are still up, the hold is released, and the ladder is re-run
-- ONLY if its own conditions still hold -- otherwise the basher simply fights, which beats being
-- attack-gated while something hits us every time.
function S._hoverCompromised(why, latch)
  if S.state ~= "recovering" or S.recoverGround then return false end
  local s = S._cfg()
  -- Latch "no flying this ripple" only for causes that LIVE on the ripple (a flyer, a knock-down).
  -- A fly that never took is transient; latching on it would ground the whole ripple over one
  -- eaten command (deep review, v4.7.321).
  if latch then S.grounded = true end
  local evidence = S._gmcpFlying() or S.flightConfirmed or S.hoverSeenUpAt
  if evidence then
    send("land", false)
  elseif not (M.roomLava and M.roomLava()) then
    -- No evidence we ever left the ground: the fly may still be QUEUED behind balance. Kill it, or
    -- it lifts us after we have stopped tracking flight (deep review) -- and nothing would land us.
    sendNoted("cq all", "the compromised hover")
  end
  S.flying, S.flightConfirmed, S.flightUpAt, S.hoverSeenUpAt = nil, nil, nil, nil
  S.state = "idle"
  S.recoverStarted, S.recoverDiagnosed = nil, nil
  S._clearHold()
  -- BOTH holds. The hover's `_beginEscape` armed ESCAPE MODE as well as the recovery hold, and
  -- escape mode self-expires only at ESCAPE_MODE_MAX (12s) -- clearing just the recovery hold
  -- would leave attacks held for up to twelve more seconds while we are being hit. (Caught by the
  -- test that asks for a plain hand-back; a re-run escape below re-arms it if it moves us.)
  S.escapeOff()
  -- ONE EMERGENCY, ONE CLOCK (v4.7.314, applied here in review). Without this stamp the very next
  -- prompt's onVitals saw a 2s-old stamp, reset the retreat we are about to start (`cq all`), and
  -- re-ran the ladder from a clobbered anchor.
  S._lastEmergencyAt = now()
  local escaped = false
  if s.escape ~= false and (hpp() <= S.escapeLine() or S._dyingFast()) then
    escaped = S._beginEscape() and true or false -- grounded now; no route -> false -> we fight
  end
  S._decide(escaped and "retreat on foot" or "fight here", "<indian_red>hover compromised<reset> (" .. tostring(why) .. ")"
    .. (latch and " -- no flying this ripple" or "")
    .. (escaped and "; retreating on foot." or "; fighting instead of waiting."))
  return true
end

-- From the recovery tick: a compromised hover LANDS, so the tick is consumed and the settle window
-- opened -- the rule the cap-landing below already follows (v4.7.125: a landing settles, never
-- decides). Attacks do not wait on this: the hold is already released, and the basher's own loop is
-- prompt-driven, independent of the explorer tick.
function S._hoverCompromisedTick(why, latch)
  S._hoverCompromised(why, latch)
  if M.explore then M.explore.settling = true end
  if M._scheduleTick then M._scheduleTick() end
  return true
end

-- Three lines that each prove the hover premise false. Classified here, not in the trigger (a
-- guard inside a trigger is a guard the suite cannot see).
function S.onFlightTruth(lineText)
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return end
  if type(lineText) ~= "string" then return end
  local hovering = S.state == "recovering" and not S.recoverGround
  if lineText:find("flies up to your level from below", 1, true)
     or lineText:find("swoops down from the skies to land beside you", 1, true) then
    -- A FLYER LIVES ON THIS RIPPLE: nothing we do in the air is out of its reach.
    S.grounded = true
    if hovering then
      return S._hoverCompromisedTick(lineText:find("swoops down", 1, true)
        and "knocked out of the sky" or "a flyer followed us up", true)
    end
    S.flightConfirmed = nil
    -- A KITE whose sky is not safe is just fighting with extra steps; end it properly (reset lands
    -- while `S.flying` is set). Clearing `S.flying` alone -- the first cut -- dropped the kite's
    -- MODE flag without landing us, and every `land` in this file keys on that flag (deep review).
    if S.flying and S.state ~= "idle" then S.reset("a flyer is on this ripple") end
  elseif lineText:find("You are not flying, my friend", 1, true) then
    -- The game's reply to OUR `land`. It corrects the physical belief and nothing else: it can be
    -- STALE (the reply to the cap's land arrived after a NEW hover began -- the death's 12:11:29
    -- sequence -- and the first cut killed that hover), and `S.flying` is the kite's MODE flag,
    -- not the physical state. The recovery tick judges the hover on its own evidence.
    S.flightConfirmed = nil
  end
end

-- "A tentacle shoots up from the ground, wraps itself around you, and drags you back
-- to earth." A denizen on THIS RIPPLE can pull us out of the air, which makes the
-- whole airborne branch of the escape ladder a liability: the recovery hover would
-- keep re-sending `fly` every tick (S.flying stays optimistically true until the
-- flight line confirms, and it never will), holding us attack-GATED at crash HP with
-- the denizens still on us. That is strictly worse than never having flown.
--
-- So: latch grounded for the rest of the ripple (S.onRipple clears it), correct the
-- flight state, and if a hover is in progress convert it to the grounded retreat
-- rather than leaving it to spin until RECOVER_MAX.
function S.onDraggedDown()
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return end
  local wasHovering = (S.state == "recovering")
  S.flying = nil
  S.flightConfirmed = nil
  if not S.grounded then
    S.grounded = true
    S._decide("no flying this ripple", "<red>Dragged out of the air<reset> -- no flying on this ripple; escapes go grounded.")
  end
  if wasHovering then
    -- We are on the ground, at low HP, gated. Release the hold and re-run the ladder,
    -- which now takes the retreat branch (or the shield fallback with no route).
    S.state = "idle"
    S._clearHold()
    S.escapeOff()               -- v4.7.321 review: release EVERY hold the hover armed
    S._lastEmergencyAt = now()  -- ...and one emergency, one clock
    S._beginEscape()
  end
end

-- Fed by trigger 022_Flight_Lines: the last CONFIRMED physical airborne state.
-- Distinct from S.flying, the tactic's mode flag -- kiting keeps S.flying true
-- across the per-swing land/fly churn while this flag flaps with the actual game
-- lines. Consumed by the recovery hover's fly re-send, and by _hoverCompromised as
-- evidence we may be up (land) rather than never having left (cq all the queued fly).
-- v4.7.321: also stamps WHEN, so the hover can tell this takeoff from an earlier one.
function S.onFlightUp() S.flightConfirmed = true; S.flightUpAt = now() end
-- v4.7.531: the land line is stamped too, so the Magi kite (018) can tell its own landing from gmcp.
function S.onFlightDown() S.flightConfirmed = nil; S.flightDownAt = now() end

-- "You send a lash of fire to strike the icewall to the <dir>, and it quickly
-- melts." (trigger 026): a melt LANDED in this room -- ours or a manual one;
-- either way the wall here is gone, so the memory clears (this is the only
-- non-boundary clear: the melt branch above re-sends until this confirms).
function S.onWallMelted()
  local cur = M.map and M.map.current
  if cur and S.wallRaised then S.wallRaised[cur] = nil end
  if cur and S._meltGaveUp then S._meltGaveUp[cur] = nil end
  if cur and S.wallSeenAt then S.wallSeenAt[cur] = nil end
  S._meltRoom, S._meltTries = nil, nil
  -- Release the melt hold -- but never a hold that belongs to a live tactic
  -- (a manual melt mid-pull must not expose the queued chain to a wipe).
  if S.state == "idle" then S._clearHold() end
end

-- Single teardown. Ripple boundaries are covered by the boon screen (every ripple
-- ends there) + run start; death/leave-tower via _exploreStop; reloads via
-- sysLoadEvent; manual `bash` toggle via the "basher disabled" event.
function S.reset(reason)
  local wasActive = S.state ~= "idle"
  -- THE PLAYER'S ESCAPE ENDS WITH THE TACTIC (2026-12-04 review). A death, the boon screen, the tower
  -- left, a new ripple, the basher off, another escape (a panic tumble, Seclusion, the low-HP ladder):
  -- the order lived on for OUT_MAX (180) s, and its "heal, then back in" walked into a room of a fight
  -- that was over. Its own reset (S._outLeave, outOwnReset) keeps it.
  if not outOwnReset then S.outForget("the swarm reset (" .. tostring(reason or "no reason given") .. ")") end
  -- The Magi kite (v4.7.530) ends with every swarm teardown: a ripple, the boon screen, a death,
  -- the tower left, the basher off. Not the kite's own reset at its start: no kite runs yet then.
  if M.magiKite and M.magiKite.active and M.magiKite.active() then
    pcall(M.magiKite.stop, "swarm reset" .. (reason and (": " .. reason) or ""))
  end
  if S._pullFallbackT then pcall(killTimer, S._pullFallbackT); S._pullFallbackT = nil end
  S._clearFunnelTimer()
  S._clearHold()
  ataxiaTemp.swarmPullDir = nil
  if S.flying then
    send("land") -- never carry flight into a boon screen / wade / the next context
    S.flying = nil
  end
  S.flightConfirmed = nil
  -- NEVER FLUSH THE QUEUE WHILE WE ARE STANDING IN LAVA (v4.7.264).
  --
  -- `cq all` is correct for its usual reason -- a queued pull chain must not fire into the next
  -- context -- but `M.onLava` queues the ESCAPE, and every caller of this function can land while
  -- we are burning: the boon screen (onBoonScreen resets unconditionally), a ripple change, the
  -- basher being toggled. Flushing there destroys the one command keeping us alive, and
  -- `escapeOff()` below then un-mutes the basher, whose next `queue addclearfull` wipes the
  -- re-send as well.
  --
  -- Bounded, not fatal -- onLava re-sends on the next struggle tick -- but a tick is 5,890
  -- UNBLOCKABLE, 54% of the pool, and two of them is a death. Skipping the flush costs at worst
  -- a stale pull chain firing once; keeping it can cost the character.
  local burning = M.roomLava and M.roomLava()
  if wasActive then
    if burning then
      S._echo("<indian_red>reset held<reset> -- standing in lava, not flushing the queue"
        .. (reason and (" (" .. reason .. ")") or "") .. ".")
    else
      sendNoted("cq all", "the swarm reset")
      S._echo("<grey>reset" .. (reason and (" (" .. reason .. ")") or "") .. ".")
    end
  end
  S.state = "idle"
  S.mode = nil
  S._hitRun, S._hitRunLeaving = nil, nil -- 2026-12-01: a hit-and-run cycle belongs to the tactic
  -- Same reasoning: escapeOff un-mutes the attack dispatcher, and the very next round's
  -- `queue addclearfull` would wipe the lava escape. Lava owns the hold until we are out of it.
  if not burning then S.escapeOff() end -- v4.7.243: the tactic is over either way (a NEW escape re-arms it)
  S.recoverGround = nil
  S.recoverDiagnosed = nil
  S.recoverTarget = nil -- v4.7.370
  S._rp = nil           -- v4.7.389: the recovery watch
  S._pendingFree = nil  -- v4.7.370: the tactic that owned the refused move is gone
  S._escaping = nil     -- v4.7.378
  S.hoverSeenUpAt = nil -- v4.7.321: per-hover evidence
  S._pullRetries = nil
  S._stopMoveWatch("reset") -- v4.7.515: the watch belongs to the tactic
  if S.onTumbleDone then S.onTumbleDone() end
  S.swarmRoom, S.funnelRoom, S.funnelAt = nil, nil, nil
  S.backShort, S.backLong, S.fwdShort = nil, nil, nil
  S.peakFollowers, S.announcedFollow = nil, nil
  -- The jump ledger belongs to the tactic that wrote it (v4.7.351, deep review). A refusal that
  -- arrives after the tactic was abandoned must not re-send a move nobody still wants.
  if ataxiaTemp then ataxiaTemp.lastJump = nil end
end

-- Fresh ripple / sweep (re)start: new pull budgets. Called both at GENUINE ripple
-- boundaries (GO resume, ripple line) and on a mid-ripple `mnem explore on`
-- restart -- budgets refresh either way, but WALLS ARE PHYSICAL: wipe the wall
-- memory only when the layout actually changed (review catch: a mid-ripple
-- restart wiped `wallRaised` while the wall still stood, so it could never be
-- melted and the sweep walked into it). If the ripple counter is stale the wipe
-- is skipped -- safe: stale memory degrades to leap-only escapes and a bounded
-- melt whiff, both harmless.
function S.onRipple()
  S.pulls = {}
  S.noTactics = {}
  S.entrySnap = {}
  -- v4.7.370: a new ripple is a new swarm and new floors
  S.icyRooms = {}
  S.pursuedAt, S._retreat, S._fled, S._said = nil, nil, nil, nil
  S.retreatSpentAt = nil -- v4.7.482
  S._lockRetreats, S._lockReturn, S._lockLeaving = {}, nil, nil -- 2026-12-01: the lock retreat's bound
  if ataxiaTemp then ataxiaTemp.escapeBound = nil end -- 2026-12-07: the escape bound's stalled returns
  S.grounded = nil -- the denizen that dragged us down is left behind with its ripple
  if ataxiaTemp then
    ataxiaTemp.swarmLegRefusedAt = nil
  end
  local ripple = (M.run and tonumber(M.run.ripple)) or 0
  if S._wallsRipple ~= ripple then
    S.wallRaised = {}
    S._meltGaveUp, S.wallSeenAt = {}, {}
    S._wallsRipple = ripple
  end
  S.reset("new ripple")
end

-- ---------------------------------------------------------------------------
-- Sleuth recon (fullsense)
-- ---------------------------------------------------------------------------

-- Capture a fullsense block raw. Format is being learned from live logs -- until
-- the parser lands, the value is the echo + the stored lines (mnem swarm status).
function S.sense(why)
  if not (M._captureLines and send) then return end
  send("fullsense")
  -- BOUNDED (v4.7.433). The capture ends on SENSE_TIMEOUT of silence, and a fight is never
  -- silent: a live GO recon took 2659 lines of combat. S.recon lives under the SAVED `ataxia`
  -- namespace, so every one of them went to disk on every save. A fullsense answer is one short
  -- block; stop at SENSE_MAX_LINES or SENSE_MAX_TIME, whichever comes first.
  local started, count = now(), 0
  M._captureLines({
    timeout = SENSE_TIMEOUT,
    onLine = function()
      count = count + 1
      if count > S.SENSE_MAX_LINES or (now() - started) > S.SENSE_MAX_TIME then return "stop" end
    end,
    onDone = function(lines)
      S.recon = { at = now(), ripple = (M.run and M.run.ripple) or 0, lines = lines }
      S._echo("fullsense captured <cyan>" .. #lines .. "<reset> raw line(s)"
        .. (why and (" (" .. why .. ")") or "") .. " -- stored unparsed (the parser learns from your logs).")
    end,
  })
end

-- ---------------------------------------------------------------------------
-- Bloodscent recon ("You sense out your prey upon entering a ripple.")
-- The boon prints, unprompted on every ripple entry:
--   You sense out the location of your prey...
--   You sense a shadowy basilisk (#371988) at Beneath an ancient tree.
--   ... (one row per denizen in the ripple)
-- Trigger 028 feeds the rows here; a short quiet-window commits the batch into
-- S.recon as PARSED data ({name,id,room} + per-room counts) -- the format the
-- Sleuth raw capture was waiting on. Self-gated on the tower (the "You sense"
-- shape could exist elsewhere).
-- ---------------------------------------------------------------------------
function S.onSenseStart()
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return end
  S._senseRows = {}
end

function S.onSenseRow(name, id, room)
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return end
  S._senseRows = S._senseRows or {}
  S._senseRows[#S._senseRows + 1] = { name = name, id = tostring(id), room = room }
  if S._senseT then pcall(killTimer, S._senseT) end
  S._senseT = tempTimer(1.5, function()
    S._senseT = nil
    S._senseCommit()
  end)
end

-- Commit the batch (quiet window elapsed). Pure aside from the echo; unit-tested.
function S._senseCommit()
  local rows = S._senseRows
  S._senseRows = nil
  if not rows or #rows == 0 then return end
  local byRoom, order, greaters = {}, {}, {}
  for _, r in ipairs(rows) do
    if not byRoom[r.room] then byRoom[r.room] = 0; order[#order + 1] = r.room end
    byRoom[r.room] = byRoom[r.room] + 1
    if S._isGreater(r.name) then greaters[r.room] = (greaters[r.room] or 0) + 1 end
  end
  S.recon = {
    at = now(),
    ripple = (M.run and M.run.ripple) or 0,
    mobs = rows, byRoom = byRoom, rooms = order, greaters = greaters,
  }
  local thr = S.threshold()
  local hot = {}
  for _, room in ipairs(order) do
    if (greaters[room] or 0) >= 2 then
      hot[#hot + 1] = room .. " (" .. greaters[room] .. " greaters)"
    elseif byRoom[room] >= thr then
      hot[#hot + 1] = room .. " (" .. byRoom[room] .. ")"
    end
  end
  S._echo("recon: <yellow>" .. #rows .. "<reset> denizens across <yellow>" .. #order
    .. "<reset> rooms" .. (#hot > 0
      and (" -- <indian_red>crowded:<reset> " .. table.concat(hot, ", "))
      or " -- <green>no crowded rooms<reset>") .. ".")
end

-- GO = a new wave. With the Sleuth boon up, recon the ripple before the sweep gets deep.
-- Delayed past the GO burst: onGo's `wade status` (whose effects block runs its own
-- _captureLines) and the explorer's `look` must finish first -- a concurrent capture
-- force-finishes ours and recon would store the wade-status block labeled as fullsense.
-- Returns whether a recon was scheduled (pure gating -- unit-tested).
function S.onGo()
  if not (mnemSleuth and S._cfg().enabled) then return false end
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return false end
  tempTimer(SENSE_DELAY, function() S.sense("Sleuth, on GO") end)
  return true
end

function S.status()
  local s = S._cfg()
  local thr = S.threshold()
  M.echo("<gold>[swarm]<reset> " .. (s.enabled and "<green>ON" or "<grey>off")
    .. "<reset> state=" .. tostring(S.state) .. (S.mode and ("/" .. S.mode) or "")
    .. (S.flying and " <cyan>FLYING<reset>" or "")
    .. " threshold=" .. tostring(thr)
    .. (s.deepAt and (" (deep: >=r" .. tostring(s.deepAt) .. " -> " .. tostring(s.deepThreshold) .. ")") or "")
    .. " icewall=" .. tostring(s.icewall) .. ((s.icewall and not S._icewallOn()) and (s.leap == false and "(needs leap)" or "(no Bracers of Frost)") or "")
    .. (s.leap == false and " leap=off(tumble)" or "") .. (s.fly == false and " fly=off" or "") .. " kite=" .. tostring(s.kite)
    .. " panic=" .. tostring(s.panic) .. "@" .. tostring(s.panicAt) .. "%"
    .. ((tonumber(s.panicHp) or 0) > 0 and ("/" .. tostring(s.panicHp) .. "hp") or "")
    .. " escape=" .. tostring(s.escape) .. "@" .. tostring(s.escapeAt) .. "%->" .. tostring(s.recoverAt) .. "%"
    .. " hitrun=" .. ((s.hitRun == false) and "off" or ("r" .. tostring(s.hitRunFrom) .. "+/" .. tostring(s.hitRunHit)
      .. "|" .. S._hitRunRateBar() .. "%/" .. HIT_RUN_RATE_WINDOW .. "s" -- 2026-12-04: the room rate
      .. (S._hitRun and " (cycling)" or "")))
    .. ((ataxiaTemp and ataxiaTemp.mnemHitRunForce) and " <indian_red>HIT AND RUN pressed<reset>" or "")
    .. ((ataxiaTemp and ataxiaTemp.mnemOut) and (" <indian_red>ESCAPE " .. tostring(ataxiaTemp.mnemOut.stage) .. "<reset>") or "")
    .. " greater=" .. ((s.greater == false) and "off" or ("on(" .. S._greaterCount() .. " here"
      .. ((type(s.greaterExtra) == "table" and #s.greaterExtra > 0) and (", +" .. table.concat(s.greaterExtra, "/")) or "")
      .. ")"))
    .. " hold=" .. tostring(ataxiaTemp.swarmHold or false)
    .. " recon=" .. (S.recon and (
      (S.recon.mobs and (#S.recon.mobs .. " mobs/" .. #(S.recon.rooms or {}) .. " rooms")
        or (#(S.recon.lines or {}) .. " raw lines"))
      .. " @r" .. tostring(S.recon.ripple)) or "none"))
end

-- Every prompt: the emergency escape/panic check (see S.onVitals). Cheap fast paths
-- out; guarded by _enabled so it is inert outside an exploring tower run.
-- 2026-12-07 review (SD2): the four handler ids below are on ataxiaTemp, not on S. S is saved, and the
-- load's merge put an earlier session's id on S._vitalsH and the others; a re-run of this script then
-- killed that stale id (it can be another script's handler) and left the live one, so S.onVitals ran
-- twice. The old S fields are cleared, never killed (the ids they hold are not ours). Run here, at load,
-- before the save is merged: a save may still carry the fields, and nothing reads them.
ataxiaTemp = ataxiaTemp or {}
S._vitalsH, S._roomH, S._bashOffH, S._loadH = nil, nil, nil, nil
if ataxiaTemp.mnemSwarmVitalsH then pcall(killAnonymousEventHandler, ataxiaTemp.mnemSwarmVitalsH) end
ataxiaTemp.mnemSwarmVitalsH = registerAnonymousEventHandler("gmcp.Char.Vitals", function() pcall(S.onVitals) end)

-- Escape mode ends when the room number CHANGES -- the only real evidence we got out. Not
-- gated on the explorer being on, unlike 008's own gmcp.Room handler: escape mode can be armed
-- by a manual `mnem swarm` tactic too, and a flag that mutes the basher must never depend on a
-- second subsystem still running to be released. (S.escapeOn's timer is the other backstop.)
if ataxiaTemp.mnemSwarmRoomH then pcall(killAnonymousEventHandler, ataxiaTemp.mnemSwarmRoomH) end
ataxiaTemp.mnemSwarmRoomH = registerAnonymousEventHandler("gmcp.Room", function()
  pcall(S.escapeCheckRoom)
  pcall(S._hitRunArrived) -- 2026-12-01: in, hit, out -- after escapeCheckRoom ends the next door's escape mode
  pcall(S._noteAirborne) -- v4.7.321: a hover's takeoff, noted when it happens (see _noteAirborne)
  -- 2026-12-07: the escape bound reads a target's health only after this. On the prefix event on purpose
  -- (triggers review E1): it stamps only when the room number or the flying flag changes, so the other
  -- gmcp.Room.* events change nothing, and a flight change need not come with a new Room.Info.
  pcall(S._noteRoomArrival)
end)

-- 2026-12-07: when the game sends our target's health (the escape bound's fresh reading, S._readingFresh).
-- The exact event, as the limb counter window registers it (levi_scripts/windows/001). The id on
-- ataxiaTemp (2026-12-07 review, S6): S is saved, and the load's merge would put an earlier session's id
-- there, which a reload then killed (another script's handler). S._targetInfoH is CLEARED, never killed
-- (the clear runs at load, before the save is merged, so a save may still carry the field; nothing reads it).
S._targetInfoH = nil
if ataxiaTemp.mnemTargetInfoH then pcall(killAnonymousEventHandler, ataxiaTemp.mnemTargetInfoH) end
ataxiaTemp.mnemTargetInfoH = registerAnonymousEventHandler("gmcp.IRE.Target.Info", function() pcall(S._noteTargetInfo) end)

-- Manual `bash` toggle mid-tactic: the basher going away invalidates everything.
if ataxiaTemp.mnemSwarmBashOffH then pcall(killAnonymousEventHandler, ataxiaTemp.mnemSwarmBashOffH) end
ataxiaTemp.mnemSwarmBashOffH = registerAnonymousEventHandler("basher disabled", function()
  if S.state ~= "idle" then S.reset("basher disabled") end
  S._stopMoveWatch("basher disabled") -- v4.7.515: also when the tactic was already idle
end)

-- Reload: timers are gone; state must not survive half-alive.
if ataxiaTemp.mnemSwarmLoadH then pcall(killAnonymousEventHandler, ataxiaTemp.mnemSwarmLoadH) end
ataxiaTemp.mnemSwarmLoadH = registerAnonymousEventHandler("sysLoadEvent", function()
  S.state = "idle"
  -- Review 2026-12-07: the saved file merges back on this event, after the clear at load (line 143), so a cycle of the last
  -- session came back and the side panel said "HIT AND RUN" for the rest of the session.
  S._hitRun, S._hitRunLeaving = nil, nil
  S.pulls, S.noTactics = {}, {}
  S._restoreRetreat() -- v4.7.482: `ataxia` is saved, and a stale latch would outlive the fight
  ataxiaTemp.swarmHold = nil
  ataxiaTemp.swarmPullDir = nil
  ataxiaTemp.tumbleDir, ataxiaTemp.tumbleFrom, ataxiaTemp.tumbleTries = nil, nil, nil
  S.escapeOff() -- v4.7.243: both locks are timer-backed, and the timers did not survive
end)
