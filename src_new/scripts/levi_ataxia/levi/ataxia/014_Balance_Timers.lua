--[[mudlet
type: script
name: Balance Timers
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- System-related
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- THE BASH CONSOLE SHOWS THE RECOVERY TIME (v4.7.423, user: "When bashing I cannot see my EQ
-- recover (time)"). While the basher runs, the "Got equilibrium!" / "Got limb balance!" lines in the
-- bash console are what we watch, and they carried no time. These stopwatches are the right clock
-- for them: they start on the GMCP vitals that show the balance SPENT. `ataxia_gotbal`'s clock
-- (update_stuff/005) needs to see the balance UP first, and with the server queue firing the next
-- attack the moment it recovers, it may never see that while bashing.
--
-- Read WITHOUT stopping: the recovery triggers in Ataxia/Balances run before the ones that stop
-- the watch (003_EQUILIBRIUM, balances/001 and 006). Returns "2.31s", or "" when no watch is running.
function ataxia_balWatchText(which)
  local started, id
  if which == "eq" then
    started, id = ataxiaEQStopwatchStarted, ataxiaEQStopwatch
  else
    started, id = ataxiaBalStopwatchStarted, ataxiaBalStopwatch
  end
  if started ~= true or not id then return "" end
  local secs = tonumber(getStopWatchTime(id))
  if not secs then return "" end
  return string.format("%.2fs", secs)
end

function ataxia_bashBalEcho(msg, which)
  local t = ataxia_balWatchText and ataxia_balWatchText(which) or ""
  -- The line, its tag colour (BAL) and its time in white are drawn by bashConsoleLine (genRunning, style module).
  if not bashConsoleLine then return false, "bashConsoleLine is not loaded" end
  return bashConsoleLine("BAL", msg, t ~= "" and t or nil)
end

-- WHEN WE CAN ACT AGAIN, by the game's own cost lines: "Equilibrium used: 1.56s.", "Balance used: 2.8s."
-- (CONFIG SEEBALANCES: off by default, sent at login when `aconfig seebalances on`). In the fights of 2026-12-02 the recovery came 1.50 to 1.58 s after a
-- 1.56 s line. The trigger is Recovery Used.
function ataxia_noteRecovery(which, seconds)
  local secs = tonumber(seconds)
  if not secs then return end
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.recovery = ataxiaTemp.recovery or {}
  ataxiaTemp.recovery[which == "Balance" and "bal" or "eq"] = getEpoch() + secs
end

-- Seconds until balance and equilibrium are both back: 0 when they are, nil when we cannot know (no cost line
-- for the one that is out, or its time is over by more than a second).
function ataxia_recoveryLeft()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  if not v then return nil end
  local clock, left = ataxiaTemp and ataxiaTemp.recovery or {}, 0
  for _, which in ipairs({ "bal", "eq" }) do
    if v[which] ~= "1" then
      local secs = clock[which] and clock[which] - getEpoch()
      if not secs or secs < -1 then return nil end
      left = math.max(left, secs)
    end
  end
  return left
end

-- ---------------------------------------------------------------------------------------------
-- THE EQUILIBRIUM WATCH (2026-12-07). Equilibrium that stays down far longer than anything of ours
-- explains is taken by something: in practice DISRUPTED, which "will keep you permanently off of
-- equilibrium" and whose only cure is CONCENTRATE (kb/afflictions/database.md, `disrupted`).
--
-- THE INCIDENT (kb/raw/live/2026-12-07_disrupted_eq_stuck_margam.txt). In a wade, during a blackout,
-- 004_Aff_gains_losses predicted disrupted and SSC concentrated once. From 12:35:17 equilibrium
-- stayed down for THREE MINUTES; the explorer re-sent its walk every 10 s into the server's
-- equilibrium queue, and nothing asked why. Only the maintainer's own `diag` at 12:38:18 was
-- followed by "You begin intense concentration to restore your equilibrium." and the equilibrium
-- came back. The maintainer: "We didnt notice EQ never came back and didnt try and figure out why".
--
-- THE BOUND. The game's own cost line ("Equilibrium used: 1.53s.", CONFIG SEEBALANCES, trigger
-- Recovery Used -> ataxia_noteRecovery) says when an action of ours gives the equilibrium back:
-- the watch waits for that time plus EQW_GRACE (the recovery came 1.50 to 1.58 s after a 1.56 s
-- line in the fights of 2026-12-02, so 3 s is plenty). A loss with NO cost line of its own is not
-- an action of ours: the watch waits EQW_NO_COST, longer than the longest cost line in all our logs
-- (6.25 s, kb/raw). So a long action of ours (a base cost of 10 or 20 s) is never cut short: its
-- own line moves the bound.
--
-- WHAT IT DOES. CONCENTRATE, at most EQW_TRIES times, the next try only after EQW_BACKOFF, each with
-- one echo and one decision row; then one echo that it stops. It does not DIAGNOSE: that needs the
-- equilibrium and would spend it after its return, the time an escape may be waiting for.
-- Returns what it did ("concentrate") or nil, and always the reason.
--
-- REVIEW FIXES (2026-12-07). (1) A queued equilibrium attack runs right after "You have recovered
-- equilibrium." with no prompt between (the raw file, Part B), so GMCP may never show eq "1" between
-- rounds: that line also ends the watch (ataxia_eqWatchRecovered, trigger balances/007_EQ). (2) CONFIG
-- SEEBALANCES is OFF by default (002_Check_For_Any_Missing_Variables: `ataxia.settings.seebalances =
-- false`; sent at login only when on): with no cost line seen this session the bound is EQW_BLIND.
-- (3) While a CONCENTRATE runs (trigger curing_bals/015 stamps its begin line) nothing is sent: a second
-- one gets "You are already concentrating on regaining equilibrium." -> trigger 348. (4) "the cure of
-- disrupted" is said only when disrupted is known; else the loss is "unexplained".
local EQW_GRACE = 3     -- s after the game's cost line runs out
local EQW_NO_COST = 10  -- s after the loss, when no cost line explains it (cost lines are on)
local EQW_BLIND = 30    -- s after the loss, when no cost line was seen this session (SEEBALANCES off)
local EQW_CONC_HOLD = 4.5 -- s after "You begin intense concentration": its cost is 1.53 s OURS (the raw file) + 3
local EQW_TRIES = 3
local EQW_BACKOFF = { 5, 10, 20 } -- s from try N to try N+1

local function eqBackEcho(W, nowT)
  if W and (W.tries or 0) > 0 and leviEcho then
    leviEcho("cure", string.format("<green>EQ BACK<reset> -- equilibrium returned after <white>%.1f s<reset>"
      .. " (<white>%d<reset> CONCENTRATE).", nowT - W.downAt, W.tries))
  end
end

-- "You have recovered equilibrium." (balances/007_EQ): the game's word ends this loss.
function ataxia_eqWatchRecovered()
  ataxiaTemp = ataxiaTemp or {}
  eqBackEcho(ataxiaTemp.eqWatch, getEpoch())
  ataxiaTemp.eqWatch = nil
  return "equilibrium recovered (the game's line)"
end

-- "You begin intense concentration to restore your equilibrium." (curing_bals/015).
function ataxia_eqWatchConcentrating()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.concentrateBegunAt = getEpoch()
end

function ataxia_eqWatchTick(nowT)
  ataxiaTemp = ataxiaTemp or {}
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  if not (v and v.eq) then return nil, "no GMCP vitals" end
  nowT = tonumber(nowT) or getEpoch()
  local W = ataxiaTemp.eqWatch
  if v.eq == "1" then
    eqBackEcho(W, nowT)
    ataxiaTemp.eqWatch = nil
    return nil, "equilibrium is up"
  end
  if not W then
    W = { downAt = nowT, tries = 0 }
    ataxiaTemp.eqWatch = W
  end
  local down = nowT - W.downAt
  local rec = ataxiaTemp.recovery and tonumber(ataxiaTemp.recovery.eq)
  local deadline, basis
  if rec and rec > W.downAt then
    deadline, basis = rec + EQW_GRACE, "its cost line"
  elseif rec then
    deadline, basis = W.downAt + EQW_NO_COST, "no cost line"
  else
    deadline, basis = W.downAt + EQW_BLIND, "no cost line seen this session"
  end
  if nowT < deadline then
    return nil, string.format("equilibrium down %.1f s, still inside the bound (%s, %.1f s left)", down, basis, deadline - nowT)
  end
  local hp = tonumber(v.hp)
  if hp and hp <= 0 then return nil, "we are dead" end
  if W.tries >= EQW_TRIES then
    if not W.saidGaveUp and leviEcho then
      W.saidGaveUp = true
      leviEcho("cure", string.format("<indian_red>EQ STUCK<reset> -- equilibrium still down after <white>%d<reset>"
        .. " CONCENTRATE (<white>%.0f s<reset>): type <cyan>diagnose<reset> to see what holds it.", W.tries, down))
    end
    return nil, "gave up after " .. W.tries .. " tries"
  end
  if W.nextAt and nowT < W.nextAt then
    return nil, string.format("try %d waits its backoff (%.1f s left)", W.tries + 1, W.nextAt - nowT)
  end
  local conc = tonumber(ataxiaTemp.concentrateBegunAt)
  if conc and nowT - conc >= 0 and nowT - conc < EQW_CONC_HOLD then
    return nil, string.format("a CONCENTRATE began %.1f s ago", nowT - conc)
  end
  if ataxia_paused and ataxia_paused() then
    if not W.saidPaused and leviEcho then
      W.saidPaused = true
      leviEcho("cure", string.format("<goldenrod>PAUSED<reset> -- equilibrium down <white>%.0f s<reset>, no cost of"
        .. " ours explains it; the system is paused, so no CONCENTRATE.", down))
    end
    return nil, "the system is paused"
  end
  W.tries = W.tries + 1
  W.nextAt = nowT + (EQW_BACKOFF[W.tries] or EQW_BACKOFF[#EQW_BACKOFF])
  W.sentAt = nowT
  send("concentrate", false)
  local known = ataxia and ataxia.afflictions and ataxia.afflictions.disrupted
  local what = known and "the cure of disrupted" or "unexplained, in case we are disrupted"
  local why = string.format("equilibrium down %.1f s (%s): CONCENTRATE, %s (try %d/%d)",
    down, basis, what, W.tries, EQW_TRIES)
  if leviEcho then
    leviEcho("cure", string.format("<indian_red>EQ STUCK<reset> -- equilibrium down <white>%.1f s<reset> (%s):"
      .. " <cyan>concentrate<reset>, %s (try <white>%d/%d<reset>).", down, basis, what, W.tries, EQW_TRIES))
  end
  if ataxia_decision then pcall(ataxia_decision, "eq watch", "concentrate", why) end
  return "concentrate", why
end

-- Was the last CONCENTRATE the watch's own, within `secs`? Trigger 348's answer reads it.
function ataxia_eqWatchSentRecently(secs)
  local W = ataxiaTemp and ataxiaTemp.eqWatch
  return (W and W.sentAt and (getEpoch() - W.sentAt) < (secs or 3)) and true or false
end

-- A reload or a login starts the watch fresh: a downAt from before it would read as minutes down.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.eqWatch, ataxiaTemp.concentrateBegunAt = nil, nil
if registerAnonymousEventHandler then
  if ataxiaTemp.eqWatchLoginH then killAnonymousEventHandler(ataxiaTemp.eqWatchLoginH) end
  ataxiaTemp.eqWatchLoginH = registerAnonymousEventHandler("gmcp.Char.Name", function()
    ataxiaTemp.eqWatch, ataxiaTemp.concentrateBegunAt = nil, nil
  end)
end

function timerOnEQUsed()
  if gmcp.Char.Vitals.eq == '0' and ataxiaEQStopwatchStarted ~= true then
    startEQTimer()
  end
end

function startEQTimer()
  ataxiaEQStopwatch = ataxiaEQStopwatch or createStopWatch()
  startStopWatch(ataxiaEQStopwatch)
  ataxiaEQStopwatchStarted = true
end

function endEQTimer()
  -- Guard the stopwatch: on a fresh/reloaded session ataxiaEQStopwatch is nil (globals aren't
  -- persisted), so stopStopWatch(nil) threw -- and that error aborted the EQUILIBRIUM trigger
  -- BEFORE EQHighlight() ran, which is why the eq/balance bars vanished while bashing.
  if not ataxiaEQStopwatchStarted then
    ataxiaEQTimeFresh = false
    return false
  end
  if ataxiaEQStopwatch then
    ataxiaEQTime = stopStopWatch(ataxiaEQStopwatch)
    resetStopWatch(ataxiaEQStopwatch)
    ataxiaEQTimeFresh = true
  end
  ataxiaEQStopwatchStarted = false
  return ataxiaEQTimeFresh == true
end

function EQHighlight()
  if ataxiaEQTimeFresh ~= true then return end
  ataxiaEQTimeFresh = false
  local etime = ataxiaEQTime or '0.000'
  cecho("\n<blue>(((((((((((((((((((( EQUILIBRIUM:<white>" ..etime.. " <blue>))))))))))))))))))))")
  if bashStats then
    local eqTime = tonumber(etime) or 0
    bashStats.lastBalanceTime = eqTime
    bashStats.lastBalanceDamage = bashStats.currentBalanceDamage or 0
    bashStats.currentBalanceDamage = 0
    if tarc and tarc.write then tarc.write() end
  end
end


function timerOnBalUsed()
  if gmcp.Char.Vitals.bal == '0' and ataxiaBalStopwatchStarted ~= true then
    startBalTimer()
  end
end

function startBalTimer()
  ataxiaBalStopwatch = ataxiaBalStopwatch or createStopWatch()
  startStopWatch(ataxiaBalStopwatch)
  ataxiaBalStopwatchStarted = true
end

-- TWO TRIGGERS STOP THIS WATCH, AND THE SECOND ONE HAD NOTHING LEFT TO MEASURE (v4.7.292).
--
-- `balances/001_Limb_Balance` fires on "You have recovered balance on your legs." and
-- `balances/006_All_Limbs` on "You have recovered balance on all limbs." Both call
-- `endBalTimer()` + `balanceHighlight()`, and both lines routinely arrive in the same round. The
-- first stopped the watch, RESET it to zero and cleared `ataxiaBalStopwatchStarted`; the second
-- then stopped an already-reset watch, read ~0, and printed
--
--     (((((((((((((((((((( BALANCE: 0.000 ))))))))))))))))))))
--
-- The start side has always been guarded -- `timerOnBalUsed` refuses when
-- `ataxiaBalStopwatchStarted` is already true -- and the stop side simply never got the matching
-- guard. **A stopwatch with a guarded start and an unguarded stop is not a pair.** (EQ has only
-- ONE stopper, `003_EQUILIBRIUM`, so it never showed this; guarded here too, because the
-- asymmetry was the defect and correcting only the half that happens to bite invites the next one.)
--
-- Returns whether a real interval was measured, so the display can tell "0.000 seconds" from
-- "nothing was running" -- they are different answers and must not print alike.
function endBalTimer()
  if not ataxiaBalStopwatchStarted then
    ataxiaBalTimeFresh = false
    return false
  end
  if ataxiaBalStopwatch then           -- same nil guard as endEQTimer (fresh/reloaded session)
    ataxiaBalTime = stopStopWatch(ataxiaBalStopwatch)
    resetStopWatch(ataxiaBalStopwatch)
    ataxiaBalTimeFresh = true
  end
  ataxiaBalStopwatchStarted = false
  return ataxiaBalTimeFresh == true
end

-- Prints ONLY for a balance we actually timed. The second stopper of a round now reports nothing
-- rather than a fabricated `0.000` -- which was not merely cosmetic: `bashStats.lastBalanceTime`
-- was being overwritten with 0 and `currentBalanceDamage` zeroed a second time, so the round's
-- damage was attributed to a balance of zero length.
function balanceHighlight()
  if ataxiaBalTimeFresh ~= true then return end
  ataxiaBalTimeFresh = false
  local btime = ataxiaBalTime or '0.000'
  cecho("\n<red>(((((((((((((((((((( BALANCE: <white>"..btime.. " <red>))))))))))))))))))))")
  if bashStats then
    local balTime = tonumber(btime) or 0
    bashStats.lastBalanceTime = balTime
    bashStats.lastBalanceDamage = bashStats.currentBalanceDamage or 0
    bashStats.currentBalanceDamage = 0
    if tarc and tarc.write then tarc.write() end
  end
end