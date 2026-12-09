--[[mudlet
type: script
name: Go Wade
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
    GO WADE (v4.7.556): one command that prepares us and takes us into the tower
    ============================================================================
    `gowade` (or `go wade`), `gowade stop`, `gowade go`, `gowade status`.

    check    astronomy (GMCP defence) and the three runes (LOOK ME)
    buff     class switch to Alchemist / Runewarden for what is missing, then back. A refusal that names
             its cause is no failure: no focus on the city's orrery, or a rune that is on us (v4.7.604)
    defup    raise the class defences again: a switch drops them
    coin     walk to a tavern, FLIP COIN (24 h cooldown, the bonus lasts 1 h)
    portal   walk to 21722, TOUCH PORTAL -> 1226, duanathar, west -> 68155
    wade     wait for quiet, curing off, WADE MNEMOSYNE, curing on at the boon screen

    One 0.5 s tick drives it. A step is done when the game's STATE says so (class, defence, room);
    a game line is used only where no state exists (a sketched rune, the coin, the wade itself).
    Every step reads what is already true, so a second `gowade` after a stop goes on from there.

    Why the quiet wait: the wade is a 5 s channel and any action of ours ends it ("You cease wading
    into the depths of the Mnemosyne."). On 2026-12-02 the fortify and bind that SIMULTANEITY queues
    (triggers general/012) ended one wade. Evidence: kb/raw/live/gowade_session_2026-12-02.txt.

    Session state is ataxiaTemp.goWade. The coin and the last defence profile of each class are in
    their own file, <profile>/levi_gowade.lua.
]]--

ataxiaGoWade = ataxiaGoWade or {}
local G = ataxiaGoWade

G.TICK           = 0.5
G.ROOM_PORTAL    = 21722    -- Sea Lion Cove
G.ROOM_RAGETEETH = 1226     -- the other side of the portal
G.ROOM_CLOUDS    = 51188    -- GMCP name "On the clouds (indoors)"; the statue is WEST of it
G.ROOM_STATUE    = 68155    -- "A shattered statue", not in the map
-- Tried in this order, after the one that worked last. The first is the maintainer's choice.
G.TAVERNS = {
  { 30417, "the Brass Lantern Inn" },
  { 1731,  "the Crystal Leaf Inn" },
  { 12497, "the Worm and Grub, Mhaldor" },
  { 20725, "the Ascendant's Choice, Tir Murann" },
}
G.COIN_COOLDOWN = 24 * 3600
G.COIN_BONUS    = 3600
G.COIN_RECHECK  = 2 * 3600 -- the game said "too soon" to a coin that our clock called ready
G.SWITCH_RETRY, G.SWITCH_LIMIT = 8, 100   -- the switch cooldown with our lorewarden stone is at most 1 min
G.AGGRESSIVE_WAIT = 300 -- OUR wait limit, not the game's aggression duration (UNKNOWN).
G.ACT_RETRY, G.ACT_TRIES       = 6, 4
G.WALK_LIMIT    = 150
G.QUIET         = 4         -- eq and balance up for this long: nothing of ours is still queued
G.QUIET_LIMIT   = 60
G.WADE_LIMIT    = 20        -- from the start line; the channel takes 5 s
G.WADE_TRIES    = 3
G.NO_FOCUS_HOLD = 2 * 3600 -- after the orrery's refusal: no switch to Alchemist only for astronomy

G.RUNES = {
  { "jera",    "rune shaped like a mighty oak" },
  { "algiz",   "rune resembling an elk" },
  { "berkana", "rune like a lion" },
}
-- Only classes with ONE defence profile. A Monk or a Runewarden has several: the last one used is
-- remembered, and with none remembered the run asks.
G.PROFILE = { alchemist = "alchemist", apostate = "apoo", depthswalker = "dw", infernal = "idwc", serpent = "serp" }

local function say(msg) if ataxiaEcho then ataxiaEcho("Go wade: " .. msg) end end
local function sayAggressive(msg)
  -- Go Wade's existing ataxiaEcho output has no subsystem tag. Keep that prefix with leviEcho.
  if leviEcho then leviEcho(nil, "gowade: " .. msg)
  elseif ataxiaEcho then ataxiaEcho("gowade: " .. msg) end
end
local function run() return ataxiaTemp and ataxiaTemp.goWade end
local function room()
  local i = gmcp and gmcp.Room and gmcp.Room.Info
  return i and tonumber(i.num), i and i.name
end
local function mins(s) return string.format("%d min", math.ceil(s / 60)) end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
local function file() return getMudletHomeDir() .. "/levi_gowade.lua" end

function ataxiaGoWade_load()
  local t = {}
  local ok = pcall(table.load, file(), t)
  G.data = (ok and type(t) == "table") and t or {}
  G.data.coin = G.data.coin or {}
  G.data.profiles = G.data.profiles or {}
end

local function save() pcall(table.save, file(), G.data) end

if not G.data then ataxiaGoWade_load() end

---------------------------------------------------------------------------
-- The coin's clock
---------------------------------------------------------------------------
local RESULT = {
  xp = "+10% experience", crit = "+2% critical hits", both = "+10% experience and +2% critical hits",
  unknown = "a bonus we could not read",
}
local SIDE = { xp = "HEADS", crit = "TAILS", both = "ON ITS EDGE", unknown = "FLIPPED" }

-- Seconds left of the 1 h bonus, and of the 24 h cooldown. Zero when over.
function ataxiaGoWade_coinLeft()
  local c, now = G.data.coin, getEpoch()
  local at = tonumber(c.flippedAt)
  local ends = tonumber(c.endsAt) or (at and at + G.COIN_BONUS) or 0
  return math.max(0, ends - now), at and math.max(0, at + G.COIN_COOLDOWN - now) or 0
end

-- Seconds until a tavern is worth a try again, after the game said "too soon" to a coin that our clock called ready
-- (a flip that we did not see). The game's line names no time left (kb/raw/live/gowade_refusals_2026-12-04.txt).
function ataxiaGoWade_coinRecheckLeft()
  local at = tonumber(G.data.coin.coolSeenAt)
  return at and math.max(0, at + G.COIN_RECHECK - getEpoch()) or 0
end

-- Two reminders. Armed at the flip and again when this file loads, so a reload keeps them.
function ataxiaGoWade_armCoin()
  ataxiaTemp = ataxiaTemp or {}
  for _, id in ipairs(ataxiaTemp.goWadeCoinTimers or {}) do killTimer(id) end
  ataxiaTemp.goWadeCoinTimers = {}
  local left = ataxiaGoWade_coinLeft()
  if left <= 0 then return end
  local what = RESULT[G.data.coin.result] or RESULT.unknown
  local T = ataxiaTemp.goWadeCoinTimers
  if left > 600 then
    T[#T + 1] = tempTimer(left - 600, function() say("the coin (" .. what .. ") ends in 10 minutes.") end)
  end
  T[#T + 1] = tempTimer(left, function() say("the coin's hour is over (" .. what .. ").") end)
end

-- The side, from the game's words. Crown: captured 2026-12-02 (kb/raw/live/coin_flip_2026-12-02.txt).
-- Root and edge are the words of TALISMAN INFO RACLAWICE; their flip lines are not captured.
function ataxiaGoWade_readSide(text)
  local crown = text:find("Crown of Yggdrasil", 1, true)
  local root  = text:find("Root of the Underworld", 1, true)
  if (crown and root) or text:find("%f[%a]edge%f[%A]") then return "both" end
  return crown and "xp" or root and "crit" or "unknown"
end

local function paint()
  if selectString(line, 1) > -1 then setBold(true); fg("gold") end
  deselect()
  resetFormat()
end

-- Trigger mnemosyne/120, the first row of the flip line. It works for a flip by hand too. The server
-- wraps the line in the middle of the side's name, so the rows are joined up to the full stop.
function ataxiaGoWade_onFlip()
  local c = G.data.coin
  c.flippedAt, c.endsAt, c.result, c.reply = getEpoch(), nil, "unknown", nil
  c.coolSeenAt = nil
  c.room = room() or c.room
  save()
  local text, rows = "", 0
  local function take()
    paint()
    text = text .. (text == "" and "" or " ") .. line:gsub("%s+$", "")
    rows = rows + 1
    if not text:find("%.$") and rows < 4 then return tempLineTrigger(1, 1, take) end
    c.reply, c.result = text, ataxiaGoWade_readSide(text)
    save()
    ataxiaGoWade_armCoin()
    ataxiaEcho("<gold>COIN " .. SIDE[c.result] .. ": " .. RESULT[c.result] .. " for 1 hour.<NavajoWhite> Next flip in 24 hours.")
    if c.result == "unknown" then send("def", false) end        -- its coin row names the bonus
  end
  take()
end

-- Trigger mnemosyne/121, the line that follows heads.
function ataxiaGoWade_onCoinBonus() paint() end

-- Trigger mnemosyne/122, the DEF row "You have an experience bonus from a faceless coin lasting another
-- 59 minutes." It sets the clock for a flip that we did not see, and names a side that we could not read.
function ataxiaGoWade_onCoinDef(what, n, unit)
  local c, now = G.data.coin, getEpoch()
  local side = what:find("experience", 1, true) and "xp" or what:find("critical", 1, true) and "crit"
  if not side then return end
  local left = (tonumber(n) or 0) * (unit == "hour" and 3600 or unit == "second" and 1 or 60)
  local ours, cooldown = ataxiaGoWade_coinLeft()
  local was, moved = c.result, math.abs(ours - left) > 120      -- the row drops the seconds
  if ours <= 0 or not RESULT[was] or was == "unknown" then c.result = side
  elseif was ~= side then c.result = "both" end                 -- one row for each bonus
  if moved then
    c.endsAt = now + left
    if cooldown <= 0 then c.flippedAt = now + left - G.COIN_BONUS end
  end
  if not moved and c.result == was then return end
  save()
  ataxiaGoWade_armCoin()
  say("coin, from DEF: " .. RESULT[c.result] .. ", " .. mins(left) .. " left.")
end

---------------------------------------------------------------------------
-- What is true now
---------------------------------------------------------------------------
local function class()
  return (gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class) or ""
end
local function isClass(name) return class():lower() == name:lower() end
local function ready()
  local v = ataxia and ataxia.vitals
  return v and v.eq and v.bal and true or false
end

---------------------------------------------------------------------------
-- Run control
---------------------------------------------------------------------------
local function dropCollector(r)
  if r.colTrig then killTrigger(r.colTrig); r.colTrig = nil end
  if r.colTimer then killTimer(r.colTimer); r.colTimer = nil end
end

local function curingBack(r)
  if r.wePaused then
    r.wePaused = nil
    send("curing on", false)
  end
end

local function cleanup()
  local r = run()
  if not r then return end
  dropCollector(r)
  if r.tick then killTimer(r.tick) end
  if r.failedHandler then killAnonymousEventHandler(r.failedHandler) end
  curingBack(r)
  ataxiaTemp.goWade = nil
end

local function stage(name)
  local r = run()
  r.stage, r.since = name, getEpoch()
  r.sentAt, r.tries, r.flag, r.pathFailed, r.walks = nil, 0, nil, nil, 0
end

function ataxiaGoWade_stop(reason)
  local r = run()
  if not r then return say("nothing is running.") end
  local at, walking, origin = r.stage, r.walking, r.origin
  cleanup()
  if walking and mmp and mmp.stop and mmp.autowalking then mmp.stop() end
  say("stopped at '" .. at .. "': " .. (reason or "you asked") .. ". Type gowade to go on from here.")
  if not isClass(origin) then say("you are " .. class() .. " now; you started as " .. origin .. ".") end
end

-- Stop and ask: `gowade go` continues at `nextStage`.
local function hold(reason, nextStage)
  local r = run()
  r.resume = nextStage
  stage("held")
  say(reason .. " Type gowade go to continue, or gowade stop.")
end

-- Send an action when eq and balance are up, then again each `every` s, at most `tries` times.
-- False when the tries are used up.
local function attempt(r, cmd, every, tries)
  local now = getEpoch()
  if r.sentAt and now - r.sentAt < every then return true end
  if not ready() then return true end
  if r.tries >= tries then return false end
  r.tries, r.sentAt = r.tries + 1, now
  send(cmd)
  return true
end

-- Read the rows that follow a command for `seconds`, then hand them to cb as a list. `done` ends
-- it early. The game wraps a long line anywhere, so a reader joins the rows before it searches.
local function collect(r, seconds, cb, done)
  dropCollector(r)
  local rows = {}
  local function finish()
    dropCollector(r)
    if run() == r then cb(rows) end
  end
  r.colTrig = tempRegexTrigger("^(.*)$", function()
    if isPrompt and isPrompt() then return end
    rows[#rows + 1] = line or ""
    if done and done(rows) then finish() end
  end)
  r.colTimer = tempTimer(seconds, finish)
end
local function joined(rows) return (table.concat(rows, " "):gsub("%s+", " ")) end

---------------------------------------------------------------------------
-- The city's orrery (v4.7.604)
---------------------------------------------------------------------------
-- ASTRONOMY EMPOWER works only after three alchemists of our city focused its orrery (AB Alchemy 16,
-- kb/raw/abadmin/alchemy_astronomy_16.txt). Until then the game answers "Your city is not focusing upon an
-- astronomical body." (kb/raw/live/gowade_refusals_2026-12-04.txt). No retry changes that. The maintainer's
-- rule (2026-12-04): skip it and move on. So it is no failure, and the run does not stop to ask. The time is
-- saved: for G.NO_FOCUS_HOLD no run switches to Alchemist and back only to hear the same answer.
local function hours(s) return string.format("%g h", s / 3600) end

function ataxiaGoWade_noFocusLeft()
  local at = tonumber(G.data.noFocusAt)
  return at and math.max(0, at + G.NO_FOCUS_HOLD - getEpoch()) or 0
end

-- Trigger mnemosyne/127. An empower by hand counts too.
function ataxiaGoWade_onNoFocus()
  G.data.noFocusAt = getEpoch()
  save()
  local r = run()
  if not (r and r.job == "astronomy") then
    return say("noted: our city's orrery has no focus. gowade does not switch to Alchemist for astronomy for "
      .. hours(G.NO_FOCUS_HOLD) .. ".")
  end
  r.skip.astronomy = true
  say("astronomy skipped: our city's orrery has no focus. For " .. hours(G.NO_FOCUS_HOLD)
    .. " no run switches to Alchemist for it.")
end

-- GMCP gave us astronomy: the orrery is focused again, so the hold ends. An empower by hand counts too. Without this,
-- a run in the 2 h after a refusal skipped a buff that the game would give (review of v4.7.604, F1).
function ataxiaGoWade_onDefAdd()
  local add = gmcp and gmcp.Char and gmcp.Char.Defences and gmcp.Char.Defences.Add
  if add and tostring(add.name or ""):lower() == "astronomy" and G.data.noFocusAt then
    G.data.noFocusAt = nil
    save()
  end
end
ataxiaTemp = ataxiaTemp or {}
if ataxiaTemp.goWadeDefAdd then killAnonymousEventHandler(ataxiaTemp.goWadeDefAdd) end
ataxiaTemp.goWadeDefAdd = registerAnonymousEventHandler("gmcp.Char.Defences.Add", "ataxiaGoWade_onDefAdd")

---------------------------------------------------------------------------
-- check: LOOK ME
---------------------------------------------------------------------------
-- The description ends at "He is wearing:", or at the second ruled row when we wear nothing.
local function lookDone(rows)
  if rows[#rows]:find("wearing:%s*$") then return true end
  local ruled = 0
  for _, l in ipairs(rows) do if l:find("^%-%-%-%-%-%-%-%-%-%-") then ruled = ruled + 1 end end
  return ruled >= 2
end

-- The runes on us, or nil when the rows are not a LOOK ME answer.
function ataxiaGoWade_readRunes(rows)
  local ruled = false
  for _, l in ipairs(rows) do if l:find("^%-%-%-%-%-%-%-%-%-%-") then ruled = true end end
  if not ruled then return nil end
  local text, found = joined(rows), {}
  for _, rune in ipairs(G.RUNES) do found[rune[1]] = text:find(rune[2], 1, true) ~= nil end
  return found
end

local function missingRunes(r)
  local out = {}
  for _, rune in ipairs(G.RUNES) do
    if not r.runes[rune[1]] then out[#out + 1] = rune[1] end
  end
  return out
end

local S = {}

function S.check(r)
  if r.colTrig then return end
  if r.tries >= 2 then return ataxiaGoWade_stop("LOOK ME gave no answer that we can read") end
  r.tries = r.tries + 1
  collect(r, 4, function(rows)
    r.runes = ataxiaGoWade_readRunes(rows)
    if not r.runes then return end            -- the next tick looks again
    local need, astro = missingRunes(r), (ataxia.defences or {}).astronomy and "up" or "missing"
    -- The hold saves a switch. An Alchemist needs none, so it tries (review of v4.7.604, F2).
    local wait = (astro == "missing" and not isClass("Alchemist")) and ataxiaGoWade_noFocusLeft() or 0
    if wait > 0 then
      r.skip.astronomy = true
      astro = "missing (our city's orrery had no focus "
        .. string.format("%d min", math.floor((getEpoch() - G.data.noFocusAt) / 60))
        .. " ago: not tried for " .. mins(wait) .. " more)"
    end
    say("astronomy " .. astro .. ", runes "
      .. (#need == 0 and "up" or "missing: " .. table.concat(need, ", ")) .. ".")
    stage("buff")
  end, lookDone)
  send("look me", false)
end

---------------------------------------------------------------------------
-- buff: switch class for what is missing, then back
---------------------------------------------------------------------------
-- Trigger mnemosyne/131. Only the game's refusal starts this wait, never a last-combat clock.
-- Verbatim maintainer paste, 2026-12-09; kb/mechanics/mnemosyne-entry.md. Duration UNKNOWN.
function ataxiaGoWade_onAggressive()
  local r = run()
  local target = r and r.stage == "buff" and r.job and r.job:match("^switch (.+)$")
  if not target or not r.sentAt or isClass(target) then
    local reason = "ignored aggression refusal: no class switch is waiting"
    local W = ataxiaWhy
    if W and W.open and W.hold and W.close then
      W.open("gowade"); W.hold("%s", reason); W.close("gowade")
    end
    return false, reason
  end
  if r.aggressiveWait and not r.aggressiveWait.switchedAt then
    return false, "already waiting on this aggression refusal; keep the first refusal time"
  end
  r.aggressiveWait = { since = getEpoch(), target = target, firstTry = r.tries }
  sayAggressive("aggressive too recently to switch class -- trying again every " .. G.SWITCH_RETRY
    .. " s (up to " .. mins(G.AGGRESSIVE_WAIT) .. "). gowade stop ends it.")
end

local function needs(r)
  local out = {}
  if not (ataxia.defences or {}).astronomy and not r.skip.astronomy then out[#out + 1] = "Alchemist" end
  if #missingRunes(r) > 0 and not r.skip.runes then out[#out + 1] = "Runewarden" end
  return out
end

function S.buff(r)
  local wait, now = r.aggressiveWait, getEpoch()
  if wait and not wait.switchedAt then
    if isClass(wait.target) then
      wait.switchedAt = now
      -- Observed refusal to observed success, not a claim about the full aggression duration.
      -- Keep only the two timestamps on the run. The measured number goes only to this echo.
      sayAggressive("switched after " .. string.format("%.0f", now - wait.since) .. " s of aggression wait.")
    elseif now - wait.since >= G.AGGRESSIVE_WAIT then
      return ataxiaGoWade_stop("You have been aggressive too recently to switch class. Wait limit reached for " .. wait.target)
    else
      -- Keep this job even if a buff arrives meanwhile. Its normal timeout does not run during
      -- the aggression wait; after success the next job starts its own normal clock below.
      attempt(r, "class switch " .. wait.target:lower(), G.SWITCH_RETRY, math.huge)
      return true, "waiting for the class switch after the aggression refusal"
    end
  end
  local need = needs(r)
  local target = need[1] or r.origin
  -- Already in a class that has work to do: do that first and save a switch.
  for _, n in ipairs(need) do if isClass(n) then target = n end end

  -- One job at a time: the job changes when a buff lands or a class changes, and its tries restart.
  local job
  if not isClass(target) then job = "switch " .. target
  elseif #need == 0 then return stage("defup")
  elseif target == "Alchemist" then job = "astronomy"
  else job = missingRunes(r)[1] end
  if r.job ~= job then
    r.job, r.sentAt, r.tries, r.since = job, nil, 0, getEpoch()
  end

  if job == "switch " .. target then
    if getEpoch() - r.since > G.SWITCH_LIMIT then
      if target == r.origin then return ataxiaGoWade_stop("could not switch back to " .. target) end
      r.skip[target == "Alchemist" and "astronomy" or "runes"] = true
      r.failed[#r.failed + 1] = "the switch to " .. target
      return
    end
    r.switched = true
    attempt(r, "class switch " .. target:lower(), G.SWITCH_RETRY, 99)
  elseif job == "astronomy" then
    if not attempt(r, "astronomy empower me", G.ACT_RETRY, G.ACT_TRIES) then
      r.skip.astronomy = true
      r.failed[#r.failed + 1] = "astronomy"
    end
  elseif not attempt(r, "sketch " .. job .. " on me", G.ACT_RETRY, G.ACT_TRIES) then
    r.skip.runes = true
    r.failed[#r.failed + 1] = "the " .. job .. " rune"
  end
end

-- Trigger mnemosyne/119: "With a flourish, you finish sketching a jera rune."
function ataxiaGoWade_onRune(name)
  local r = run()
  if r and r.runes then r.runes[name:lower()] = true end
end

-- Trigger mnemosyne/128: "There is no need to duplicate runes." (kb/raw/live/gowade_refusals_2026-12-04.txt).
-- The rune that this run sketches is on us already, and LOOK ME did not show it: it counts as on. Without
-- this the run sent the sketch four times and then stopped to ask. Outside a run the game's line says it all.
function ataxiaGoWade_onRuneThere()
  local r = run()
  if r and r.runes and r.job and r.runes[r.job] == false then
    r.runes[r.job] = true
    say("the " .. r.job .. " rune is on us already.")
  end
end

---------------------------------------------------------------------------
-- defup
---------------------------------------------------------------------------
local function profileFor(cls)
  local d = ataxia.settings and ataxia.settings.defences and ataxia.settings.defences.defup or {}
  for _, p in ipairs({ G.data.profiles[cls] or false, G.PROFILE[cls:lower()] or false, cls:lower(), cls }) do
    if p and d[p] then return p end
  end
end

function S.defup(r)
  local def = ataxia.settings and ataxia.settings.defences
  -- A class change empties the profile on the next vitals (update_stuff/004), which would wipe a
  -- defup sent before it. ataxiaTemp.class is that handler's own mark.
  if ataxiaTemp.class ~= class() or getEpoch() - r.since < 2 or not ready() then
    if getEpoch() - r.since > 30 then return ataxiaGoWade_stop("no balance or equilibrium for 30 s") end
    return
  end
  local nextStage = "coin"
  if def and (def.current or "") == "" then   -- not empty: no switch, or the class's own trigger did it
    local p = profileFor(r.origin)
    if not p then
      return hold("no defence profile is known for " .. r.origin .. ". Raise it with defup <profile>.", nextStage)
    end
    systemDefup(p)
  end
  if #r.failed > 0 then
    return hold("this did not go up: " .. table.concat(r.failed, ", ") .. ".", nextStage)
  end
  stage(nextStage)
end

---------------------------------------------------------------------------
-- Walking
---------------------------------------------------------------------------
-- True at the room, nil on the way, false when there is no way.
local function walkTo(r, dest)
  if room() == dest then r.walking = nil; return true end
  local now = getEpoch()
  if r.pathFailed or not (mmp and mmp.gotoRoom) or now - r.since > G.WALK_LIMIT or r.walks > 4 then
    if r.walking and mmp and mmp.autowalking then mmp.stop() end
    r.walking = nil
    return false
  end
  if mmp.autowalking then r.sentAt = now; return nil end
  if r.sentAt and now - r.sentAt < 4 then return nil end
  r.sentAt, r.walks, r.walking = now, r.walks + 1, true
  mmp.gotoRoom(dest)
  return nil
end

---------------------------------------------------------------------------
-- coin
---------------------------------------------------------------------------
local function taverns()
  local out, good = {}, tonumber(G.data.coin.room)
  for _, t in ipairs(G.TAVERNS) do if t[1] == good then out[1] = t end end
  for _, t in ipairs(G.TAVERNS) do if t[1] ~= good then out[#out + 1] = t end end
  return out
end

function S.coin(r)
  local _, cooldown = ataxiaGoWade_coinLeft()
  if cooldown > 0 then
    say("the coin is ready again in " .. string.format("%.1f h", cooldown / 3600) .. ": no tavern.")
    return stage("portal")
  end
  local recheck = ataxiaGoWade_coinRecheckLeft()
  if recheck > 0 then
    say("the game said the coin is on its cooldown: no tavern for " .. mins(recheck) .. " more.")
    return stage("portal")
  end
  r.taverns = r.taverns or taverns()
  r.tavern = (r.tavern or 0) + 1
  local t = r.taverns[r.tavern]
  if not t then
    r.tavern, r.taverns = nil, nil
    return hold("no tavern took the coin.", "portal")
  end
  say("walking to " .. t[2] .. " for the coin.")
  stage("tavern")
end

function S.tavern(r)
  local there = walkTo(r, r.taverns[r.tavern][1])
  if there then return stage("flip") end
  if there == false then
    say("cannot walk to " .. r.taverns[r.tavern][2] .. " from here.")
    stage("coin")
  end
end

-- What a reply without the flip line means. The refusal and the cooldown are captured; anything else stops and asks.
-- The cooldown, 2026-12-04 (kb/raw/live/gowade_refusals_2026-12-04.txt): "Fate will not be tempted twice so soon, and
-- a faceless coin lies inert in your palm." The older guess at it (words such as "again") is gone: it also read a
-- bystander's say in the 2 s window, and since v4.7.604 the cooldown starts a 2 h hold (review of v4.7.604, F3).
function ataxiaGoWade_readNoFlip(reply)
  if reply:find("whose fortunes are worth the gamble", 1, true) then return "refused" end
  if reply:find("tempted twice so soon", 1, true) or reply:find("lies inert", 1, true) then return "cooldown" end
  return "failed"
end

-- Trigger mnemosyne/129, the cooldown line, with or without a run (a flip by hand too, review of v4.7.604, F4). When
-- our clock says that the coin is ready, we did not see the flip: for G.COIN_RECHECK no run walks to a tavern. When
-- our clock agrees, the line tells us nothing new, and the game's row says it all.
function ataxiaGoWade_onTooSoon()
  local _, cooldown = ataxiaGoWade_coinLeft()
  if cooldown > 0 then return end
  local fresh = ataxiaGoWade_coinRecheckLeft() == 0
  G.data.coin.coolSeenAt = getEpoch()
  save()
  if fresh and not run() then
    say("noted: the coin is on its cooldown, from a flip that we did not see. gowade walks to no tavern for "
      .. hours(G.COIN_RECHECK) .. ".")
  end
end

-- The flip line itself is read by ataxiaGoWade_onFlip, which stamps flippedAt.
function S.flip(r)
  if r.colTrig then return end
  if not ready() then
    if getEpoch() - r.since > 30 then ataxiaGoWade_stop("no balance or equilibrium for 30 s") end
    return
  end
  local sentAt = getEpoch()
  collect(r, 2, function(rows)
    if (tonumber(G.data.coin.flippedAt) or 0) >= sentAt then return stage("portal") end
    -- Channel talk "(Market): ..." is not the coin's answer.
    local own = {}
    for _, l in ipairs(rows) do if l ~= "" and not l:find("^%(") then own[#own + 1] = l end end
    local reply = joined(own)
    local result = ataxiaGoWade_readNoFlip(reply)
    if result == "refused" then
      say(r.taverns[r.tavern][2] .. " does not count for the coin.")
      return stage("coin")
    end
    if reply ~= "" then say("the coin's answer: " .. reply) end
    if result == "cooldown" then
      -- S.coin sent us here because our clock said the coin was ready, so trigger 129 started the hold.
      say("the coin is on its cooldown, from a flip that we did not see. No tavern for " .. hours(G.COIN_RECHECK) .. ".")
      return stage("portal")
    end
    hold("the coin flip did not work.", "portal")
  end)
  send("flip coin")
end

---------------------------------------------------------------------------
-- portal, clouds, statue
---------------------------------------------------------------------------
-- GMCP adds " (indoors)" to the name. An exact compare with "on the clouds" ended the first live run.
local function onClouds()
  local here, name = room()
  return here == G.ROOM_CLOUDS or (name or ""):lower():find("^on the clouds") ~= nil
end

function S.portal(r)
  local here = room()
  if here == G.ROOM_STATUE then return stage("wade") end
  if here == G.ROOM_CLOUDS then return stage("west") end    -- by number: 3885 over Sapience has the same name
  if here == G.ROOM_RAGETEETH then return stage("wings") end
  if not r.told then r.told = true; say("to the portal.") end
  local there = walkTo(r, G.ROOM_PORTAL)
  if there then return stage("touch") end
  if there == false then ataxiaGoWade_stop("cannot walk to the portal room " .. G.ROOM_PORTAL .. " from here") end
end

function S.touch(r)
  if room() == G.ROOM_RAGETEETH then return stage("wings") end
  if not attempt(r, "touch portal", 4, 4) then ataxiaGoWade_stop("the portal did not take us") end
end

function S.wings(r)
  local here, name = room()
  if here ~= G.ROOM_RAGETEETH then
    if onClouds() then return stage("west") end
    return ataxiaGoWade_stop("duanathar took us to '" .. tostring(name) .. "', not to the clouds")
  end
  if not attempt(r, "say duanathar", 5, 4) then ataxiaGoWade_stop("duanathar did not lift us") end
end

function S.west(r)
  local here, name = room()
  if here == G.ROOM_STATUE then return stage("wade") end
  if not onClouds() then
    return ataxiaGoWade_stop("west of the clouds is '" .. tostring(name) .. "', not the shattered statue")
  end
  if not attempt(r, "west", 4, 4) then ataxiaGoWade_stop("could not go west from the clouds") end
end

---------------------------------------------------------------------------
-- wade
---------------------------------------------------------------------------
function S.wade(r)
  local now = getEpoch()
  if r.wadeAt then                                      -- the channel runs
    if now - r.wadeAt > G.WADE_LIMIT then ataxiaGoWade_stop("the wade began, but no boon screen came in " .. G.WADE_LIMIT .. " s") end
    return
  end
  if room() ~= G.ROOM_STATUE then return ataxiaGoWade_stop("we are no longer at the shattered statue") end
  if r.sentAt then
    if now - r.sentAt < 5 then return end
    r.sentAt = nil                                      -- no start line: one try is used
  end
  if r.tries >= G.WADE_TRIES then return ataxiaGoWade_stop("the wade did not start or did not last, " .. r.tries .. " tries") end

  r.quietAt = ready() and (r.quietAt or now) or nil
  if not r.wePaused then
    if not r.flag then r.flag = true; say("at the statue; waiting for the defences to finish.") end
    if (r.quietAt and now - r.quietAt >= G.QUIET) or now - r.since > G.QUIET_LIMIT then
      r.wePaused, r.pausedAt = true, now
      send("curing off", false)
    end
    return
  end
  -- Paused. One more second of quiet, for a command that was on its way.
  if not ((ataxia.settings or {}).paused or now - r.pausedAt > 3) then return end
  if not r.quietAt or now - math.max(r.quietAt, r.pausedAt) < 1 then
    if now - r.pausedAt > 45 then ataxiaGoWade_stop("no balance or equilibrium for the wade") end
    return
  end
  r.tries, r.sentAt = r.tries + 1, now
  send("wade mnemosyne")
end

-- Trigger mnemosyne/001, the start line. A wade by hand has no run and changes nothing.
function ataxiaGoWade_onWadeStart()
  local r = run()
  if r and r.stage == "wade" then r.wadeAt = getEpoch() end
end

-- Trigger mnemosyne/118: "You cease wading into the depths of the Mnemosyne."
function ataxiaGoWade_onWadeCeased()
  local r = run()
  if not r or r.stage ~= "wade" then return end
  r.wadeAt, r.sentAt, r.quietAt, r.pausedAt = nil, nil, nil, getEpoch()
  if r.tries < G.WADE_TRIES then say("the wade broke off; trying again.") end
end

-- Triggers mnemosyne/004 (the boon screen) and 006 (GO!): we are in.
function ataxiaGoWade_onEntered()
  local r = run()
  if not r or r.stage ~= "wade" then return end
  cleanup()
  local left = ataxiaGoWade_coinLeft()
  say("in the Mnemosyne, curing is on again." .. (left > 0 and " The coin has " .. mins(left) .. " left." or ""))
end

-- Trigger mnemosyne/007.
function ataxiaGoWade_onDeath()
  if run() then ataxiaGoWade_stop("you were slain") end
end

---------------------------------------------------------------------------
-- The tick and the commands
---------------------------------------------------------------------------
function ataxiaGoWade_tick()
  local r = run()
  if not r then return end
  r.tick = nil
  local ok, err = pcall(S[r.stage] or function() end, r)
  if not ok then
    if run() then ataxiaGoWade_stop("an error: " .. tostring(err)) end
    return
  end
  if run() == r then r.tick = tempTimer(G.TICK, ataxiaGoWade_tick) end
end

function ataxiaGoWade_start()
  ataxiaTemp = ataxiaTemp or {}
  local r = run()
  if r then return say(r.stage == "held" and "waiting for you: gowade go, or gowade stop." or "already running, at '" .. r.stage .. "'.") end
  if ataxiaBasher and ataxiaBasher.inMnemosyne then return say("not started: you are in the Mnemosyne.") end
  if ataxiaBasher and ataxiaBasher.enabled then return say("not started: autobash is on. Turn it off first.") end
  if not room() or class() == "" then return say("not started: no GMCP room or class yet.") end
  if class():find("Dragon") or class():find("Elemental") then
    return say("not started: leave " .. class() .. " form first.")
  end
  if ataxia.settings and ataxia.settings.paused then
    say("curing was off; turning it on, or no defence goes up.")
    send("curing on", false)
  end
  local cur = ataxia.settings and ataxia.settings.defences and ataxia.settings.defences.current or ""
  if cur ~= "" and G.data.profiles[class()] ~= cur then
    G.data.profiles[class()] = cur
    save()
  end
  ataxiaTemp.goWade = { origin = class(), skip = {}, failed = {} }
  ataxiaTemp.goWade.failedHandler = registerAnonymousEventHandler("mmapper failed path", "ataxiaGoWade_onPathFailed")
  stage("check")
  say("started as " .. class() .. ".")
  ataxiaGoWade_tick()
end

function ataxiaGoWade_onPathFailed()
  local r = run()
  if r and r.walking then r.pathFailed = true end
end

function ataxiaGoWade_status()
  local r = run()
  say(r and ("at '" .. r.stage .. "'.") or "not running.")
  local aggression = r and r.aggressiveWait
  if aggression and not aggression.switchedAt then
    sayAggressive("aggression wait for " .. aggression.target .. " since epoch " .. tostring(aggression.since)
      .. " (" .. string.format("%.0f", getEpoch() - aggression.since) .. " s ago), "
      .. (r.tries - aggression.firstTry + 1) .. " tries including the first refusal.")
  end
  local bonus, cooldown = ataxiaGoWade_coinLeft()
  if bonus > 0 then say("coin: " .. (RESULT[G.data.coin.result] or RESULT.unknown) .. ", " .. mins(bonus) .. " left.") end
  local recheck = ataxiaGoWade_coinRecheckLeft()
  say(cooldown > 0 and ("the coin can be flipped again in " .. string.format("%.1f h", cooldown / 3600) .. ".")
    or recheck > 0 and ("the game said the coin is on its cooldown, from a flip that we did not see; gowade tries a "
      .. "tavern again in " .. mins(recheck) .. ".")
    or "the coin is ready, as far as we know.")
  local wait = ataxiaGoWade_noFocusLeft()
  if wait > 0 then
    say("astronomy: our city's orrery had no focus; no switch to Alchemist for it for " .. mins(wait) .. " more.")
  end
end

-- Alias mnemosyne: ^go ?wade(?: (stop|go|status))?$
function ataxiaGoWade_command(arg)
  if arg == "stop" then return ataxiaGoWade_stop() end
  if arg == "status" then return ataxiaGoWade_status() end
  if arg == "go" then
    local r = run()
    if not r or r.stage ~= "held" then return say("nothing waits for an answer.") end
    local nextStage = r.resume
    r.resume = nil
    return stage(nextStage)
  end
  ataxiaGoWade_start()
end

ataxiaGoWade_armCoin()
