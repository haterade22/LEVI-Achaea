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
-- (CONFIG SEEBALANCES, on at login). In the fights of 2026-12-02 the recovery came 1.50 to 1.58 s after a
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