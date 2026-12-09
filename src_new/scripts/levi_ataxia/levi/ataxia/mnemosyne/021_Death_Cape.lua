--[[mudlet
type: script
name: Death Cape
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
    THE DEATH CAPE: its stack, its reset, and the pick that keeps it (`mnem capepick`)
    ============================================================================
    The maintainer, 2026-12-04: "we tend to lose our cape stack when we go to the boon options menu ...
    Automatically pick boons based on your recommendations just to not lose the cape." Then: "I am told 3
    minutes", "So we may want to increase the time to 60 seconds", "it also takes 50 kills to completely
    charge up". The facts and their tags: kb/items/talisman-deathcape.md (conflict #87).

    ONE OWNER. Every kill line of the cape comes here (trigger 343, `C.onKill`): the stamp of the last kill
    (getEpoch) and the count of kills (at most 50). A death comes from the real death path, once it is a
    death (genrunning/001 `ataxiaBasher_onDeath`, after the Wrath and Righteousness hold; triggers 407, 406).
    The cape window (update_windows/007_showCape), its timer and the vital bar (build_windows/016) read
    `C.view()`; none of them counts. Session state: ataxiaTemp.cape.

    THE STACK, MEASURED. The game prints no line for the stack or for its end, but GMCP Char.Vitals.maxhp
    carries it (our wade log: 13372 = 1.5 x 8915 at two ripple starts). The standard maximum is maxhp while
    no stack is known (count 0); stack = maxhp / standard - 1. A boon claim and a wave's start (an affix) change
    maxhp for another reason, so for REBASE_WINDOW s after one the standard moves with maxhp by the same factor;
    a fall onto the standard in that window long after the last kill is the cape's own reset, and is measured
    as one. A new
    run, its end, a pause and leaving the tower end the measurement of the cycle, and with no stack known the
    standard is taken again. maxhp below the standard lowers it. A standard taken while no reset has been seen
    this session (Mudlet started in the middle of a wade) may hold a stack: while that mark holds, a reading
    at the standard is not "no stack" and the kill count decides, until maxhp is seen to fall to it.

    GMCP COMES BEFORE THE TEXT. When an event's line arrives, the cape has already read the maxhp that the
    event brought. So a new reset sample waits PENDING s (longer while a SURVEY ask may still find that we left),
    and a run edge, a pause, leaving the tower or a death in that time drops it; a run edge also takes back a
    sample saved within its lookback + PENDING s; the wave's start (GO!) undoes what its own reading did and
    opens its window from the reading before it; a kill inside a window takes back the rise of its own reading;
    and a death ends an open window and takes the standard again. Bodybuilder's maximum health per kill moves
    the standard with it.

    THE RESET, LEARNED. Told: 180 s (`ataxia.settings.cape.reset`). From the last kill, the first drop of
    maxhp with no kill in between, and the return to the standard, are a sample (saved, the last 10). A drop
    counts only when the reading before it is at most RECENT s old (else its time is not known), and only
    when it leaves READ_TIME s to read the screen before the claim (margin + 30 s). Once one exists the
    smallest drop is the reset time, and every echo says which source it is.

    THE PICK. While the boon screen is open and unclaimed, without Death's Demise, with kills counted and a
    stack (or one not measured yet): when the time since the last kill reaches reset - margin (60 s,
    `ataxia.settings.cape.margin`), the option that the advisor marks RECOMMEND (014 `M.recommendOf`) is
    claimed through the BOON CLAIM alias, the same path and the same confirmation as a claim by hand (004
    `M.onBoonClaim`). A second pick (`Claim another boon.`, trigger mnemosyne/130) keeps the same screen
    open: the cape picks again among the options left, by the advisor's ranking of those options. One timer,
    on ataxiaTemp; killed when the screen closes, a claim goes out, a kill comes (then armed again from the
    new stamp), the run ends or we leave the tower. No RECOMMEND, or a refusal: a warning with the reason and
    the seconds left, and no guess. Never two claims for one pick. Each decision is one row in the decision
    log (`why`, system "cape") and one echo.
    ============================================================================
]]--

ataxiaCape = ataxiaCape or {}
local C = ataxiaCape

C.FULL = 50              -- kills to a full stack (TOLD, the maintainer 2026-12-04)
C.TOLD_RESET = 180       -- s from the last kill to the reset (TOLD, another player; conflict #87)
C.MARGIN = 60            -- s before the reset that the pick claims (the maintainer, 2026-12-04)
-- s: a drop of maxhp sooner than this after a kill is not taken as the cape's, and a reading back at the
-- standard this long after the last kill means the stack is gone.
C.MIN_DROP = 60
-- s of the screen left to read before the pick claims. The screen opens at the wave's last kill, so a measured
-- reset shorter than margin + READ_TIME would claim before the screen can be read: such a drop is no sample.
C.READ_TIME = 30
-- s: a drop is timed only when the reading before it is this recent. After a longer gap the drop happened
-- somewhere in it, and the late reading would make a long reset, which claims after the stack is gone.
C.RECENT = 5
-- s a new sample waits before it is saved: a run edge, a pause, leaving the tower or a death in that time
-- drops it (their lines come after the GMCP that dropped maxhp; the run's end waits up to 2 s for its own).
C.PENDING = 3
C.LINE_LAG = 0.25        -- s: the reading an event's line brings comes at most this long before the line
C.STACK_EPS = 0.005      -- a stack under half a percent of the standard is none (maxhp is a whole number)
C.REBASE_WINDOW = 8      -- s after a claim or a wave's start in which maxhp moves the standard with it
C.SETTLE = 1             -- s: a pick due at once still waits for the screen's lines to be read
C.MAX_SAMPLES = 10
C.RING = 8               -- recent maxhp readings, each with what the cape believed before it

local function now() return (getEpoch and getEpoch()) or os.time() end
local function MN() return ataxia and ataxia.mnemosyne end
local function round(x) return math.floor(x + 0.5) end

-- Saved settings (`ataxia` is saved wholesale). A default is read where it is used and written only when
-- the player sets the value, so a later change of a default reaches every profile with no migration.
function C.cfg()
  ataxia = ataxia or {}
  ataxia.settings = ataxia.settings or {}
  local c = ataxia.settings.cape
  if type(c) ~= "table" then c = {}; ataxia.settings.cape = c end
  if type(c.samples) ~= "table" then c.samples = {} end
  return c
end
function C.pickOn() return C.cfg().pick ~= false end
function C.margin() return tonumber(C.cfg().margin) or C.MARGIN end
function C.toldReset() return tonumber(C.cfg().reset) or C.TOLD_RESET end
-- The shortest reset that a measurement may give: a shorter one leaves no time to read the screen.
function C.minSample() return math.max(C.MIN_DROP, C.margin() + C.READ_TIME) end

-- Session state: never saved.
function C.st()
  ataxiaTemp = ataxiaTemp or {}
  local s = ataxiaTemp.cape
  if type(s) ~= "table" then s = { count = 0, ring = {} }; ataxiaTemp.cape = s end
  s.count = tonumber(s.count) or 0
  if type(s.ring) ~= "table" then s.ring = {} end
  return s
end

local function save()
  if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
end

local function say(text)
  local M = MN()
  if M and M.echo then M.echo(text) elseif ataxiaEcho then ataxiaEcho(text) end
end

local function row(action, why, facts)
  if ataxia_decision then ataxia_decision("cape", action, why, facts and { facts = facts } or nil) end
end

-- The reset time in use: the smallest measured first drop that leaves time to read the screen, else the
-- told value.
function C.resetSecs()
  local c = C.cfg()
  local floor = C.minSample()
  local best, n = nil, 0
  for _, smp in ipairs(c.samples) do
    local d = type(smp) == "table" and tonumber(smp.drop)
    if d and d >= floor then
      n = n + 1
      if not best or d < best then best = d end
    end
  end
  if best then return best, "measured", n end
  return C.toldReset(), "told", 0
end

-- "reset 180 s, told" / "reset 172 s, measured, 3 samples"
function C.resetText()
  local secs, src, n = C.resetSecs()
  if src == "measured" then
    return "reset " .. round(secs) .. " s, measured, " .. n .. " sample" .. (n == 1 and "" or "s")
  end
  return "reset " .. round(secs) .. " s, told"
end

-- The stack as a fraction of the standard maximum (0.38 = +38%), or nil when it is not measured: no
-- standard yet, or none above a standard that may hold a stack while kills are counted.
function C.stackPct()
  local s = C.st()
  local m, std = tonumber(s.maxhp), tonumber(s.standard)
  if not (m and std and std > 0) then return nil end
  local p = m / std - 1
  if p < C.STACK_EPS then
    if s.unsure and s.count > 0 then return nil end
    return 0
  end
  return p
end

-- Seconds until the reset, from the last kill; nil with no kill or no stack known.
function C.secondsLeft()
  local s = C.st()
  if not s.lastKill or s.count <= 0 then return nil end
  local reset = C.resetSecs()
  return math.max(0, reset - (now() - s.lastKill))
end

-- What the window and the vital bar show.
function C.view()
  local s = C.st()
  local reset, src, n = C.resetSecs()
  local left = C.secondsLeft()
  return { count = s.count, left = left and math.floor(left) or nil, reset = round(reset), source = src,
           samples = n, stack = C.stackPct(), full = C.FULL }
end

function C.deathsDemise()
  if mnemDeathsDemise == true then return true end
  local M = MN()
  local held = M and M._heldBoons and M._heldBoons() or {}
  return held["Death's Demise"] == true
end

-- Bodybuilder (010_Boon_Seed.lua:72, SEED text): "Each kill on a denizen grants you 3 additional maximum health",
-- 6 with its echo. That maxhp is not the cape's stack, so the standard grows with it at each kill. The maximum
-- health one kill adds this run: 3 for each claim of it in the run (two claims = the echo's 6; more is INFERRED).
C.BODYBUILDER = 3
function C.bodybuilder()
  local M = MN()
  local h = M and M.history
  if not (M and M.run and M.run.active and h and type(h.claims) == "table") then return 0 end
  local n = 0
  for _, c in ipairs(h.claims) do
    local b = c.run == h.run and M._baseBoonName and M._baseBoonName(c.name)
    if b == "Bodybuilder" then n = n + 1 end
  end
  return C.BODYBUILDER * n
end

local function inTower()
  local M = MN()
  return (ataxiaBasher and ataxiaBasher.inMnemosyne) or (M and M._inRun and M._inRun()) or false
end

-- "+38% health" with what is known.
local function stackText()
  local p = C.stackPct()
  if p == nil then return "cape stack: not measured yet" end
  return "+" .. round(p * 100) .. "% health"
end

-- The boon screen's line (014 prints it): `cape: +38% health, 41 s left`. None with no cape kill this
-- session, with no stack, or with Death's Demise held.
function C.screenLine()
  if C.deathsDemise() then return nil end
  local s = C.st()
  if not s.lastKill then return nil end
  local left = C.secondsLeft()
  local p = C.stackPct()
  if p == nil then
    if s.count <= 0 or not left then return nil end
    return "cape: " .. s.count .. " kills, stack not measured yet, " .. round(left) .. " s left"
  end
  if p <= 0 then return nil end
  return "cape: +" .. round(p * 100) .. "% health" .. (left and (", " .. round(left) .. " s left") or "")
end

-- ---------------------------------------------------------------------------
-- The timers: the pick's and the pending sample's, one each, on ataxiaTemp
-- ---------------------------------------------------------------------------
function C._killTimer()
  local s = C.st()
  if s.timer then
    if killTimer then pcall(killTimer, s.timer) end
    s.timer = nil
  end
end

local function killPendTimer(s)
  if s.pendTimer then
    if killTimer then pcall(killTimer, s.pendTimer) end
    s.pendTimer = nil
  end
end

-- ---------------------------------------------------------------------------
-- The reset's samples: pending first, saved when no edge took them back
-- ---------------------------------------------------------------------------
local function sampleText(pd)
  return "first drop " .. round(pd.drop) .. " s after the last kill"
    .. (pd.back and (", back to the standard at " .. round(pd.back) .. " s") or ", then a kill")
end

-- A SURVEY ask is open (basher/001 ataxiaBasher_mnemLeftMaybe, `ataxiaTemp.mnemLeftTimer`): we may have left
-- the tower, and the leave comes only when the ask ends (three 2 s windows when the run's end was missed).
local function surveyOpen()
  return ataxiaTemp ~= nil and ataxiaTemp.mnemLeftTimer ~= nil
end

-- The sample waited PENDING s with no run edge, pause, leave or death: it is the cape's reset.
local function commitPending(s)
  local pd = s.pending
  if not pd then return end
  s.pending = nil
  killPendTimer(s)
  local c = C.cfg()
  table.insert(c.samples, { drop = round(pd.drop), back = pd.back and round(pd.back) or nil, at = os.time(),
                            t = now(), from = pd.from })
  while #c.samples > C.MAX_SAMPLES do table.remove(c.samples, 1) end
  save()
  local text = sampleText(pd)
  row("hold", "measured the reset: " .. text .. "; " .. C.resetText())
  say("<cadet_blue>cape<reset>: measured the reset -- " .. text .. " (" .. C.resetText() .. ").")
end

-- The pending timer: saves the sample, or waits again while a SURVEY ask may still find that we left.
local function armPending(s)
  killPendTimer(s)
  if not tempTimer then return end
  s.pendTimer = tempTimer(C.PENDING + 0.5, function()
    local st = C.st()
    st.pendTimer = nil
    if not st.pending then return end
    if surveyOpen() then return armPending(st) end
    commitPending(st)
  end)
end

-- A new sample is held PENDING s: the line of an edge that dropped maxhp comes after its GMCP.
local function hold(s, dropAt, backAt)
  if s.pending then commitPending(s) end
  s.pending = { drop = dropAt, back = backAt, at = now(),
                from = s.dropFrom and s.standard and round((s.dropFrom / s.standard - 1) * 100) or nil }
  armPending(s)
end

-- An edge came within PENDING s of the drop: the drop was the edge's, not the cape's.
local function dropPending(s, why)
  local pd = s.pending
  if not pd then return nil end
  s.pending = nil
  killPendTimer(s)
  row("hold", "no reset sample: " .. sampleText(pd) .. ", but " .. tostring(why) .. " came "
    .. round(now() - pd.at) .. " s later: the drop was not the cape's")
  return pd
end

-- ---------------------------------------------------------------------------
-- The standard maximum, and what moves it
-- ---------------------------------------------------------------------------

-- The standard from maxhp with no stack known. With no reset seen this session it may hold a stack.
local function takeStandard(s, m)
  s.standard = m
  s.unsure = (not s.resetSeen) or nil
end

-- The reading that an event's line brought with it: the first one less than `lag` s before `at`.
local function ownReading(s, at, lag)
  if not (tonumber(lag) and lag > 0) then return nil end
  for _, r in ipairs(s.ring) do
    if r.t > at - lag then return r end
  end
  return nil
end

-- A reading outside a window: the standard, the end of the stack, and the reset's sample.
local function track(s, t, m, prev, prevAt)
  local fell = prev ~= nil and m < prev
  if m < s.standard then s.standard = m end -- taken over a stack, or lowered by something else
  local eps = s.standard * C.STACK_EPS
  -- maxhp fell from above the standard to it: the stack (or what the standard held of one) is gone, and a
  -- standard taken over a possible stack is known from here on.
  if fell and prev > s.standard + eps and m <= s.standard + eps then
    s.unsure, s.resetSeen = nil, true
  end
  if s.lastKill and not s.cycleDone then
    local since = t - s.lastKill
    if not s.dropAt and fell and prev > s.standard + eps and since >= C.minSample() then
      local gap = prevAt and (t - prevAt) or nil
      if gap and gap <= C.RECENT then
        s.dropAt, s.dropFrom = since, prev
      else
        s.cycleDone = true
        row("hold", "no reset sample: maxhp fell " .. round(since) .. " s after the last kill, but the reading before it was "
          .. (gap and (round(gap) .. " s old") or "none") .. ": the time of the drop is not known")
      end
    end
    if s.dropAt and m <= s.standard + eps then
      s.cycleDone = true
      s.count = 0
      hold(s, s.dropAt, since)
      return
    end
  end
  -- Back at the standard long after the last kill: the game says there is no stack. Not at a standard that
  -- may hold one: there the kill count decides.
  if s.count > 0 and not s.unsure and m <= s.standard + eps and s.lastKill and (t - s.lastKill) >= C.MIN_DROP then
    s.count = 0
  end
end

-- Inside a window, maxhp falling ONTO the standard long after the last kill is the cape's own reset, not the
-- boon's or the affix's change: a claim made a few seconds before the reset must not fold the stack into the
-- standard. Onto it, not below or above: an affix moves maxhp by a factor, and the screen before GO! always
-- puts more than MIN_DROP s after the last kill. (That the reset is all at once is not known: a reset in steps
-- would be read as an affix here. kb/items/talisman-deathcape.md.)
local function capeFall(s, t, m, prev)
  local std = tonumber(s.standard)
  return std ~= nil and s.count > 0 and s.lastKill ~= nil and (t - s.lastKill) >= C.MIN_DROP
    and prev ~= nil and m < prev and math.abs(m - std) <= std * C.STACK_EPS
end

-- A reading inside a window: the standard moves with maxhp, but for the cape's own reset, which is measured
-- as any other and from which the window goes on.
local function inWindow(s, rb, t, m, prev, prevAt)
  if capeFall(s, t, m, prev) then
    track(s, t, m, prev, prevAt)
    rb.m0, rb.std = m, tonumber(s.standard)
    return
  end
  if rb.std and rb.m0 and rb.m0 > 0 then s.standard = rb.std * m / rb.m0
  elseif s.count == 0 then takeStandard(s, m) end
end

-- A boon claim or a wave's start: for REBASE_WINDOW s the standard moves with maxhp by the same factor.
-- `lookback` > 0: the line came after its own reading (GMCP first), which was read as any other. What that
-- reading did is undone (a sample it started, a lowered standard, the count), and it is read again as the
-- window's first reading.
function C.rebase(why, lookback)
  local s = C.st()
  local at = now()
  local own = ownReading(s, at, lookback)
  if own then
    if s.pending and s.pending.at >= own.t then dropPending(s, why) end
    local p = own.pre
    s.standard, s.count, s.unsure, s.resetSeen = p.standard, p.count, p.unsure, p.resetSeen
    s.cycleDone, s.dropAt, s.dropFrom = p.cycleDone, p.dropAt, p.dropFrom
  end
  local m = tonumber(s.maxhp)
  local m0 = (own and own.pre.maxhp) or m
  s.rebase = { at = at, untilT = at + C.REBASE_WINDOW, m0 = m0, std = tonumber(s.standard), why = why }
  if own and m then return inWindow(s, s.rebase, own.t, m, own.pre.maxhp, own.pre.at) end
  if s.rebase.std and m0 and m0 > 0 and m then s.standard = s.rebase.std * m / m0 end
end

-- GMCP Char.Vitals.
function C.onVitals()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local m = tonumber(v and v.maxhp)
  if not m or m <= 0 then return end
  local s = C.st()
  local t = now()
  local prev = tonumber(s.maxhp)
  local last = s.ring[#s.ring]
  local prevAt = last and tonumber(last.t) or nil
  -- What the cape believed before this reading: a line that comes after it can take it back (C.rebase, C.onKill).
  table.insert(s.ring, { t = t, m = m, pre = { maxhp = prev, at = prevAt, standard = s.standard, count = s.count,
    unsure = s.unsure, resetSeen = s.resetSeen, cycleDone = s.cycleDone, dropAt = s.dropAt, dropFrom = s.dropFrom } })
  while #s.ring > C.RING do table.remove(s.ring, 1) end
  s.maxhp = m
  -- The backstop of the pending timer: a sample that waited PENDING s with no edge, and with no SURVEY ask
  -- open, is the cape's.
  if s.pending and t - s.pending.at > C.PENDING and not surveyOpen() then commitPending(s) end

  local rb = s.rebase
  if rb then
    if t <= rb.untilT and not (s.lastKill and s.lastKill > rb.at) then return inWindow(s, rb, t, m, prev, prevAt) end
    s.rebase = nil
  end

  if not s.standard then
    if s.count == 0 then takeStandard(s, m) end -- no stack known
    return
  end
  track(s, t, m, prev, prevAt)
end

-- ---------------------------------------------------------------------------
-- The kill line (trigger 343) and a death (genrunning/001)
-- ---------------------------------------------------------------------------
function C.onKill()
  local s = C.st()
  local t = now()
  -- The first kill in a window: its own reading came first and moved the standard with the stack's rise.
  -- Take that back, and close the window: from here maxhp moves for the stack.
  local rb = s.rebase
  if rb and t <= rb.untilT and not (s.lastKill and s.lastKill > rb.at) then
    local own = ownReading(s, t, C.LINE_LAG)
    if own and own.t >= rb.at then s.standard = own.pre.standard end
    s.rebase = nil
  end
  -- Bodybuilder's maximum health from this kill is not the cape's: the standard grows with it, or a reset
  -- would never fall back onto the standard (0.5%) after about 15 kills.
  local bb = C.bodybuilder()
  if bb > 0 and tonumber(s.standard) then s.standard = s.standard + bb end
  -- A drop that never got back to the standard before this kill is still a sample of the first drop.
  if s.dropAt and not s.cycleDone then hold(s, s.dropAt, nil) end
  s.lastKill = t
  s.count = math.min(C.FULL, s.count + 1)
  s.dropAt, s.dropFrom, s.cycleDone = nil, nil, nil
  if zgui and zgui.renewCape then pcall(zgui.renewCape) end
  if s.screen and s.screen.open then C.plan("a kill") end
end

-- A death, once it is one (genrunning/001 ataxiaBasher_onDeath: after the Wrath and Righteousness hold).
-- Its GMCP came before the slain line: a sample that the death's drop of maxhp started is dropped. An open
-- window ends, and the standard is taken again at the next reading: a window would carry the death's own
-- change of maxhp into the standard.
function C.onDeath()
  local s = C.st()
  dropPending(s, "a death")
  s.count = 0
  s.rebase, s.standard = nil, nil
  s.dropAt, s.dropFrom, s.cycleDone = nil, nil, true
  C.screenGone("death")
  if zgui and zgui.clearCape then pcall(zgui.clearCape) end
end

-- ---------------------------------------------------------------------------
-- The boon screen
-- ---------------------------------------------------------------------------

local function names(list)
  local out = {}
  for _, b in ipairs(type(list) == "table" and list or {}) do
    local n = type(b) == "table" and b.name or b
    if type(n) == "string" and n ~= "" then out[#out + 1] = n end
  end
  return out
end

local function baseName(n)
  local M = MN()
  return (M and M._baseBoonName and M._baseBoonName(n)) or n
end

-- 004 onBoonsOffered: the screen's options are read. A re-print of the open screen is the same screen.
function C.onScreen(list)
  if not inTower() then return nil end
  local M = MN()
  local offered = names(list)
  if #offered == 0 then return nil end
  local s = C.st()
  local sc = s.screen
  local same = sc and sc.open and M and M._sameOffer and M._sameOffer(sc.names, offered)
  if not same then
    s.screens = (s.screens or 0) + 1
    s.screen = { n = s.screens, open = true, names = offered, at = now(), pick = 1 }
  end
  return C.plan("the boon screen", true)
end

function C.screenGone(why)
  C._killTimer()
  local s = C.st()
  if s.screen then s.screen.open, s.screen.inFlight, s.screen.goneWhy = false, nil, why end
end

-- 004 onBoonClaim: a claim goes out (ours or by hand).
function C.onClaimSent(text)
  C._killTimer()
  local s = C.st()
  if s.screen and s.screen.open then s.screen.inFlight = text end
  C.rebase("a boon claim", 0)
end

-- 004 onBoonClaimConfirmed, and a claim counted with no answer: the pick is taken and the screen is gone,
-- unless the game offers a second pick (C.onAnotherPick).
function C.onClaimed()
  local s = C.st()
  if s.screen then s.screen.lastClaim = s.screen.inFlight end
  C.screenGone("claimed")
end

-- `Claim another boon.` (trigger mnemosyne/130), after the confirmation of a claim: the same screen stays
-- open for a second pick, and no new screen is printed (kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt,
-- lines 170-176). The options are the screen's, less the one claimed.
function C.onAnotherPick()
  local s = C.st()
  local sc = s.screen
  if not (sc and not sc.open and sc.goneWhy == "claimed") then
    row("hold", "no second pick: 'Claim another boon.' with no claimed boon screen of ours")
    return nil, "no claimed screen"
  end
  local M = MN()
  local taken = sc.lastClaim and M and M._resolveClaim and M._resolveClaim(sc.lastClaim, sc.names)
  local rest = {}
  for _, n in ipairs(sc.names) do if n ~= taken then rest[#rest + 1] = n end end
  local why
  if not taken then why = "the claim '" .. tostring(sc.lastClaim) .. "' names no option of the screen"
  elseif #rest == 0 then why = "no option is left" end
  if why then
    sc.goneWhy = "second pick unknown"
    row("hold", "no second pick: " .. why)
    if s.lastKill and s.count > 0 then
      say("<indian_red>CAPE PICK<reset>: a second pick, but " .. why .. ". Claim one by hand.")
    end
    return false, why
  end
  sc.open, sc.names, sc.goneWhy = true, rest, nil
  sc.claimed, sc.auto, sc.inFlight, sc.said, sc.lastClaim = nil, nil, nil, nil, nil
  sc.pick = (sc.pick or 1) + 1
  return C.plan("a second pick", true)
end

-- 004 onBoonClaimRefused: the screen is still open.
function C.onClaimRefused(text)
  local s = C.st()
  local rb = s.rebase
  if rb and rb.why == "a boon claim" then
    if rb.std then s.standard = rb.std end
    s.rebase = nil
  end
  local sc = s.screen
  if not (sc and sc.open) then return end
  sc.inFlight = nil
  local mine = sc.auto and type(text) == "string" and text:lower():gsub("^%s+", ""):gsub("%s+$", "") == sc.auto:lower()
  if mine then
    local left = C.secondsLeft()
    local why = "the game refused the claim of " .. sc.auto
    row("hold", "no pick: " .. why .. (left and (", " .. round(left) .. " s left") or ""))
    say("<indian_red>CAPE PICK<reset>: " .. why .. (left and (" -- <white>" .. round(left) .. " s<reset> left on the cape") or "")
      .. ". Claim one by hand.")
    return
  end
  C.plan("a refused claim")
end

-- The cape's AUTOMATIC claim never takes a permanent harm, or ends the cape's life-steal, when a harmless option is there (the
-- release session, 2026-12-09; the RECOMMEND that the screen shows stays as the advisor ranks it). It reads what `scoreBoon`
-- writes, so it holds with the band ranking on AND off (the guards read band fields only, and with the bands off the cape claimed
-- Death's Demise beside Gravedigger and Corrupted Blood beside Hyperfixate; also before v4.7.644). An option is HARMFUL when
--   * a flag says "pointless beside ...": Death's Demise beside Gravedigger or the reverse (Death's Demise ends the cape's
--     life-steal, 010), or
--   * a score part says "costs ... and you are not immune": a permanent affliction (Inflammable with burning immunity held gives
--     permanent shivering; Corrupted Blood permanent nausea), or
--   * the band Costly tag is set (bands on).
-- The rule is strict (the maintainer, 2026-12-09): with no harmless option there is NO claim; the stack builds again with kills,
-- a permanent affliction lasts the climb.
local function harmReason(r)
  for _, f in ipairs(type(r.flags) == "table" and r.flags or {}) do
    if type(f) == "string" and f:find("^pointless beside") then return "it ends the cape's life-steal (" .. f .. ")" end
  end
  for _, p in ipairs(type(r.parts) == "table" and r.parts or {}) do
    if type(p.why) == "string" and p.why:find("^costs .* and you are not immune$") then
      return "it " .. p.why
    end
  end
  local dead = r.bandInfo and r.bandInfo.dead
  if type(dead) == "string" and dead:find("^pointless beside") then return "it ends the cape's life-steal (" .. dead .. ")" end
  if r.bandInfo and r.bandInfo.costly then return "it is costly (" .. tostring(r.bandInfo.costly) .. ")" end
  return nil
end

-- With the bands on and no usable row: the first ranked option that only the bands block (014 applyBands: band 0, `bandBlocked`)
-- and that is not harmful, or nil. A block from scoreBoon (a conflict with a boon we hold) is never taken.
local function bandZeroPick(ranked)
  for _, r in ipairs(type(ranked) == "table" and ranked or {}) do
    if r.bandBlocked and type(r.name) == "string" and not harmReason(r) then return r.name end
  end
  return nil
end

-- The pick of a ranked offer, in either order: the RECOMMEND (the best row nothing blocks) when it is not harmful; else the
-- first row that is neither blocked nor harmful; else, with the bands on, a harmless band-0 option. Returns name and reason, or
-- nil and the reason of the refusal.
local function capePick(M, ranked)
  local best, _, allBlocked = M.recommendOf(ranked)
  if not best then return nil, "nothing on the screen to score" end
  local why
  if not allBlocked then
    why = harmReason(best)
    if not why then return best.name end
  end
  for _, r in ipairs(ranked) do
    if not r.blocked and not harmReason(r) and type(r.name) == "string" and r ~= best then
      return r.name, "the RECOMMEND " .. best.name .. " is not claimed (" .. tostring(why) .. "); " .. r.name
        .. " is harmless and keeps the cape stack"
    end
  end
  local zero = bandZeroPick(ranked)
  if zero then
    if allBlocked then return zero, "every option is band 0; " .. zero .. " keeps the cape stack" end
    return zero, "the RECOMMEND " .. best.name .. " is not claimed (" .. tostring(why) .. "); " .. zero
      .. " costs nothing and keeps the cape stack"
  end
  if allBlocked then return nil, "no clean RECOMMEND: " .. tostring(best.blocked or "every option has a problem") end
  return nil, "no clean RECOMMEND: " .. best.name .. " is not claimed (" .. tostring(why) .. ") and nothing harmless is left"
end

-- The option the advisor marks RECOMMEND among the options of the open screen, or nil and the reason. A
-- second pick has fewer options than the advice printed for the screen: the advisor ranks those left.
-- A pick that is not the plain RECOMMEND comes with its reason as the second value (see capePick).
function C.recommendation()
  local M = MN()
  if not (M and M.rankOffer and M.recommendOf) then return nil, "the boon advisor is not loaded" end
  local sc = C.st().screen
  local list = (sc and sc.open and sc.names) or (M.run and M.run.lastOffered)
  if type(list) ~= "table" or #list == 0 then return nil, "no offer on record" end
  local ranked
  local adv = M._lastAdvice
  -- The summary's advice is used when it belongs to the open screen: `_lastAdvice` is saved with `ataxia` and comes back at load,
  -- so an advice that is older than the screen (014 stamps it with getEpoch) is another screen's, whatever its options.
  local fresh = type(adv) == "table" and (not (sc and sc.open) or (tonumber(adv.at) or 0) >= (tonumber(sc.at) or 0))
  if fresh and adv.list and type(adv.ranked) == "table" and #adv.ranked > 0 and M._sameOffer and M._sameOffer(list, adv.list) then
    ranked = adv.ranked
  else
    -- The boon bands trial (014): the offer screen is open, so draw the wade's arm here if the summary has not yet done it
    -- (a cape claim can run before the summary). The summary then reads the same arm; a wade has one arm either way.
    local bands = nil
    if M.bandRankOn then
      local okB, on = pcall(M.bandRankOn, true)
      if okB then bands = on end
    end
    local ok
    ok, ranked = pcall(M.rankOffer, list, nil, nil, bands)
    if not ok then return nil, "the advisor failed (" .. tostring(ranked) .. ")" end
    if type(ranked) ~= "table" or #ranked == 0 then return nil, "nothing on the screen to score" end
  end
  local name, because = capePick(M, ranked)
  if not name then return nil, because end
  -- What is claimed must be an option still offered (the advisor names a boon without its "(ECHO)").
  for _, n in ipairs(list) do
    if baseName(n) == baseName(name) then return name, because end
  end
  return nil, "the RECOMMEND " .. tostring(name) .. " is not an option left on the screen"
end

-- Decide for the open screen: skip (and why), arm the one timer, or claim. `settle` = the screen has just
-- been read: a claim due at once waits C.SETTLE s for 004 to record the options.
function C.plan(why, settle)
  C._killTimer()
  local s = C.st()
  local sc = s.screen
  if not (sc and sc.open) then return nil, "no boon screen is open" end
  local margin = C.margin()
  local reset = C.resetSecs()
  local p = C.stackPct()
  local left = C.secondsLeft()
  local function skip(reason, quiet)
    if sc.said ~= reason then
      sc.said = reason
      row("hold", "no pick (" .. why .. "): " .. reason)
      if not quiet then say("<grey>cape pick: no -- " .. reason .. "<reset>") end
    end
    return false, reason
  end
  -- No kill line this session: no cape, or not fed yet. Nothing to keep; the log says so, the screen does not.
  if not s.lastKill then return skip("no cape kill seen this session", true) end
  if sc.claimed then return skip("this pick was claimed once (" .. sc.claimed .. ")") end
  if sc.inFlight then return skip("a claim waits for the game's answer") end
  if C.deathsDemise() then return skip("Death's Demise is held: the cape gives nothing") end
  -- The stack ended (a reset, a death) and no kill came since: the stamp of the last kill is old.
  if s.count <= 0 then return skip("no cape kill since the stack ended") end
  if p ~= nil and p <= 0 then return skip("the cape has no stack") end
  -- p == nil: not measured, or none above a standard that may hold a stack: the kill count decides.
  if not C.pickOn() then
    return skip("capepick is off (" .. stackText() .. (left and (", " .. round(left) .. " s left") or "") .. ")")
  end
  local second = (sc.pick or 1) > 1
  local recName = second and "the RECOMMEND of the options left" or "the RECOMMEND"
  local elapsed = now() - s.lastKill
  local wait = (reset - margin) - elapsed
  if wait > 0 or settle then
    wait = math.max(wait, C.SETTLE)
    s.timer = tempTimer(wait, function()
      C.st().timer = nil
      C.plan("the timer")
    end)
    sc.said = nil
    -- The pick that the claim would take now, with its reason, when the reason is not the RECOMMEND itself (every option band 0, or
    -- a costly RECOMMEND): the player sees the real pick before the claim. The claim reads the screen again when the timer fires.
    local okR, pickName, pickWhy = pcall(C.recommendation)
    local named = (okR and pickName and pickWhy) and (pickName .. " (" .. pickWhy .. ")") or recName
    local text
    if okR and not pickName and pickWhy then
      -- No pick: say so now, with the time left (the timer still runs, and the claim reads the screen again when it fires).
      text = "no claim -- " .. pickWhy .. " (" .. stackText() .. ", " .. (left and (round(left) .. " s left") or "the time left is not known")
        .. "; " .. C.resetText() .. ")"
    else
      text = "claims " .. named .. " in " .. round(wait) .. " s, " .. round(margin) .. " s before the reset ("
        .. stackText() .. "; " .. C.resetText() .. ")"
    end
    row("hold", "pick armed (" .. why .. "): " .. text, { stack = p and round(p * 100), wait = round(wait) })
    say("<cadet_blue>cape pick<reset>: " .. text .. ".")
    return "armed", wait
  end
  -- Due.
  local name, noWhy = C.recommendation()
  local leftText = left and (round(left) .. " s left") or "the time left is not known"
  if not name then
    sc.said = nil
    row("hold", "no pick (" .. why .. "): " .. noWhy .. "; " .. leftText)
    say("<indian_red>CAPE PICK<reset>: no claim -- " .. noWhy .. ". <white>" .. leftText
      .. "<reset> on the cape: claim one by hand.")
    return false, noWhy
  end
  sc.claimed, sc.auto, sc.said = name, name, nil
  local because = stackText() .. ", " .. leftText .. " (" .. C.resetText() .. ", margin " .. round(margin) .. " s)"
  -- `noWhy` is the reason of a claim with no clean RECOMMEND (every option band 0), nil otherwise.
  if noWhy then recName = noWhy end
  row("boon claim " .. name, recName .. ", to keep the cape: " .. because, { stack = p and round(p * 100) })
  say("<gold>CAPE PICK<reset>: claims <white>" .. name .. "<reset> (" .. recName .. ") -- " .. because .. ".")
  expandAlias("boon claim " .. name, false)
  return "claimed", name
end

-- 004 and the "mnemosyne left" event: the screen closes. At a wave's start (GO!) a ripple's affix can change
-- maxhp: for REBASE_WINDOW s the standard moves with it. At a new run, the end of one, a pause and leaving
-- the tower the run's boons come or go: a drop of maxhp then is not the cape's (a pending sample is dropped
-- and this cycle measures nothing more), and with no stack known the standard is taken again at the next
-- reading. maxhp below the standard lowers it.
function C.onRunEdge(why, lookback)
  C.screenGone(why)
  if why == "the wave began" then return C.rebase(why, lookback) end
  local s = C.st()
  dropPending(s, why)
  -- A sample already saved within the edge's lookback + PENDING s of its line was the edge's drop too: its
  -- line came late (the run's end waits up to 2 s for its confirmation; a leave found by SURVEY later still).
  local c = C.cfg()
  local within = (tonumber(lookback) or 0) + C.PENDING
  for i = #c.samples, 1, -1 do
    local smp = c.samples[i]
    local at = type(smp) == "table" and tonumber(smp.t)
    if at and now() - at <= within then
      table.remove(c.samples, i)
      save()
      local text = sampleText(smp)
      row("hold", "reset sample taken back: " .. text .. ", saved " .. round(now() - at) .. " s before " .. tostring(why)
        .. ": the drop was not the cape's; " .. C.resetText())
      say("<cadet_blue>cape<reset>: the reset sample (" .. text .. ") is taken back -- " .. tostring(why)
        .. " came after it (" .. C.resetText() .. ").")
    end
  end
  s.cycleDone, s.dropAt, s.dropFrom = true, nil, nil
  if s.count == 0 then s.standard = nil end
end

-- ---------------------------------------------------------------------------
-- `mnem capepick`
-- ---------------------------------------------------------------------------
function C.status()
  local c = C.cfg()
  local s = C.st()
  say("<gold>cape pick<reset>: " .. (C.pickOn() and "<green>on" or "<grey>off") .. "<reset>, claims "
    .. round(C.margin()) .. " s before the reset.")
  local _, src = C.resetSecs()
  cecho("\n  <NavajoWhite>" .. C.resetText() .. (src == "measured" and (" <grey>(told " .. round(C.toldReset()) .. " s)") or "") .. "<reset>")
  if #c.samples > 0 then
    local floor = C.minSample()
    local parts = {}
    for i = #c.samples, math.max(1, #c.samples - 4), -1 do
      local smp = c.samples[i]
      local d = tonumber(smp.drop)
      parts[#parts + 1] = "drop " .. tostring(smp.drop) .. " s" .. (smp.back and (", back " .. smp.back .. " s") or "")
        .. ((d and d < floor) and (" (under " .. floor .. " s: not used)") or "")
    end
    cecho("\n  <grey>samples (newest first): " .. table.concat(parts, "; ") .. "<reset>")
  end
  local left = C.secondsLeft()
  local line
  if C.stackPct() == nil then
    line = "cape stack: not measured yet"
      .. ((s.unsure and s.count > 0) and " (the standard may hold a stack: the kill count decides)" or "")
  else line = "cape: " .. stackText() .. " (standard " .. round(s.standard) .. ")" end
  line = line .. ", " .. s.count .. "/" .. C.FULL .. " kills" .. (left and (", " .. round(left) .. " s left") or "")
  if C.deathsDemise() then line = line .. ", Death's Demise held (no pick)" end
  cecho("\n  <NavajoWhite>" .. line .. "<reset>")
end

function C.command(arg)
  arg = tostring(arg or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local verb, rest = arg:match("^(%S*)%s*(.-)$")
  verb = (verb or ""):lower()
  local c = C.cfg()
  local n = tonumber(rest)
  local given = (rest ~= "" and (", not '" .. rest .. "'") or "")
  if verb == "" or verb == "status" then
    return C.status()
  elseif verb == "on" or verb == "off" then
    c.pick = (verb == "on")
    save()
    if not c.pick then C._killTimer() end
    row("hold", "capepick " .. verb .. " (by hand)")
    say("cape pick " .. (c.pick and "<green>ON" or "<grey>off") .. "<reset>.")
    if c.pick then C.plan("capepick on") end
  elseif verb == "at" then
    if not (n and n >= 0 and n <= 3600) then
      return say("<a_darkmagenta>mnem capepick at <seconds><reset>: the margin is 0 to 3600 s" .. given .. ".")
    end
    c.margin = n
    save()
    say("cape pick claims <white>" .. round(n) .. " s<reset> before the reset (" .. C.resetText() .. ").")
    C.plan("a new margin")
  elseif verb == "reset" then
    if not (n and n > 0 and n <= 3600) then
      return say("<a_darkmagenta>mnem capepick reset <seconds><reset>: the told reset is more than 0 and at most 3600 s"
        .. given .. ".")
    end
    c.reset = n
    save()
    local _, src = C.resetSecs()
    say("told reset time: <white>" .. round(n) .. " s<reset>."
      .. (src == "measured" and (" The measured one is used: " .. C.resetText() .. " (<a_darkmagenta>mnem capepick forget<reset> drops it).") or ""))
    C.plan("a new reset time")
  elseif verb == "forget" then
    c.samples = {}
    save()
    say("cape reset samples dropped: " .. C.resetText() .. ".")
    C.plan("samples dropped")
  else
    say("Usage: <a_darkmagenta>mnem capepick [on|off|at <seconds>|reset <seconds>|forget]<reset>")
  end
end

-- ---------------------------------------------------------------------------
-- Handlers. Named, so a reload replaces them (a handler id is a number from an earlier session). A death
-- is not an event here: genrunning/001 ataxiaBasher_onDeath calls C.onDeath when the death is real.
-- ---------------------------------------------------------------------------
if registerNamedEventHandler then
  registerNamedEventHandler("LEVI cape", "vitals", "gmcp.Char.Vitals", function() C.onVitals() end)
  registerNamedEventHandler("LEVI cape", "left", "mnemosyne left", function() C.onRunEdge("left the tower", 3) end)
end
