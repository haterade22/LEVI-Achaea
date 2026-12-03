--[[mudlet
type: script
name: Group Danger
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Misc Scripts
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    GROUP DANGER (v4.7.559): who is on us, EPITOMISE by itself, and a warning while we can still leave.

    Why: two group fights on 2026-12-02 (kb/raw/logs/ours/2026-12-02_104923_Harkon.log and
    2026-12-02_105932_Aegoth.log). Three to five people hit us, only a Serpent had a reaction to that,
    and `ep` was pressed 33 times for two uses: 20 presses on its cooldown, others while we were paralysed
    or impaled. Each press also sent `cq all`, which cleared our own attack.

    EPITOMISE (kb/raw/abadmin/avoidance_epitomise_3261.txt): no balance and no equilibrium, 9 s up, 50 s
    cooldown, "able to avoid onslaughts of multiple adventurers when surrounded". Not while entangled or
    paralysed, and the game refused it while we were impaled. OURS: up 8.1 and 8.7 s, ready again
    49.9 and 49.3 s after it went up. It moved us out of seven weapon attacks in the two fights
    ("Blood sings in your veins as you move with preternatural grace, slipping out of Ada's line of
    sight") and out of none of the Magi spells.

    WHAT COUNTS AS A HIT. classDetect.noteHit (a class line that names us), and the trigger "Someone Hit
    Us" for the lines that name an attacker but prove no class.

    AUTO. Two different attackers within 3 s in this room, our health at 80% or less, EPITOMISE ready,
    nothing that refuses it. Off with `autoepi off` (ataxia.settings.autoEpitomise). Never while the
    basher runs: denizens are not adventurers.

    THE WARNING. Two attackers and our health at 50% or less: a box with the way out, once per 4 s, and
    one party line per 20 s with the names. We do not leave by ourselves: to leave costs the group a
    player, and at 50% in the second fight we were already impaled, so an automatic move would not
    have saved us. The paralysis cure (001_Anti_Priorities, ataxia_paralysisFirst) is what keeps the
    way out open.
]]--

ataxiaDanger = ataxiaDanger or {}
local D = ataxiaDanger
D.WINDOW = 3          -- seconds: attackers for EPITOMISE and the warning
D.GROUP_WINDOW = 6    -- seconds: a group fight stays one between two waves
D.NEEDED = 2
D.EPI_HEALTH = 80     -- percent
D.WARN_HEALTH = 50    -- percent
D.EPI_COOLDOWN = 50   -- seconds from the use (AB); the game's "once more" line ends it earlier
D.ASK_FOR = 4         -- seconds an `ep` press waits for a paralysis or an impale to end
D.BLOCKERS = { "paralysis", "impaled", "entangled", "webbed", "transfixed", "stunned", "sleeping", "unconscious", "aeon" }

-- Session state: never under the saved `ataxia`.
local function st()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.danger = ataxiaTemp.danger or {}
  local s = ataxiaTemp.danger
  s.hits = s.hits or {}
  return s
end

local function now() return getEpoch() end

-- Our health in percent, or nil when the game has not sent it.
function D.health()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local hp, max = tonumber(v and v.hp), tonumber(v and v.maxhp)
  if not hp or not max or max <= 0 then return nil end
  return hp / max * 100
end

local function recent(window)
  local t, list = now(), {}
  for name, at in pairs(st().hits) do
    if t - at <= window then list[#list + 1] = name end
  end
  table.sort(list)
  return list
end

-- Names (capitalised) of the people who hit us in the last `window` seconds in this room.
function D.attackers(window)
  local list = recent(window or D.WINDOW)
  for i, n in ipairs(list) do list[i] = n:sub(1, 1):upper() .. n:sub(2) end
  return list
end

function D.groupFight()
  return #recent(D.GROUP_WINDOW) >= D.NEEDED
end

----------------------------------------------------------------
-- EPITOMISE
----------------------------------------------------------------

-- Seconds until EPITOMISE is ready; 0 when it is.
function D.epitomiseLeft()
  local at = st().epiAt
  if not at then return 0 end
  return math.max(0, D.EPI_COOLDOWN - (now() - at))
end

-- Nil when EPITOMISE can go out now. Else the reason, and true when that reason passes by itself soon.
function D.epitomiseBlocked()
  if ataxia.defences and ataxia.defences.epitomise then return "it is up" end
  local left = D.epitomiseLeft()
  if left > 0 then return "ready in " .. math.ceil(left) .. " s" end
  for _, aff in ipairs(D.BLOCKERS) do
    if ataxia.afflictions and ataxia.afflictions[aff] then return aff, true end
  end
  return nil
end

local function sendEpitomise(why)
  local s = st()
  if s.epiSentAt and now() - s.epiSentAt < 1 then return false end
  s.epiSentAt = now()
  s.epiAsked = nil
  s.epiTries = (s.epiTries or 0) + 1
  -- No `cq all`: EPITOMISE needs neither balance nor equilibrium, and a clear would delete our attack.
  send("epitomise", false)
  cecho("\n<green>EPITOMISE: <white>" .. why)
  return true
end

-- The `ep` alias. Blocked for a moment (paralysed, impaled): it goes out when that ends.
function D.askEpitomise()
  local why, soon = D.epitomiseBlocked()
  if not why then return sendEpitomise("pressed") end
  if soon then
    st().epiAsked = now()
    cecho("\n<yellow>EPITOMISE waits: <white>" .. why .. " <dim_grey>(it goes out when that ends, for " .. D.ASK_FOR .. " s)")
  else
    cecho("\n<yellow>EPITOMISE: <white>" .. why)
  end
  return false
end

-- The game's own lines (trigger Epitomise State). The use line arms the cooldown; "once more" ends it.
function D.onEpitomiseUp()
  local s = st()
  s.epiAt, s.epiAsked, s.epiTries = now(), nil, nil
end

-- A send that the game did not answer with "You stand tall" (no such skill, or a refusal that we do not read):
-- the next one waits 3 s, and after three of them the automatic one waits a minute and says so.
local function unanswered()
  local s = st()
  if not s.epiSentAt or not s.epiTries then return false end
  local gap = now() - s.epiSentAt
  if s.epiTries < 3 then return gap < 3 end
  if gap >= 60 then
    s.epiTries = nil
    return false
  end
  if s.epiTries == 3 then
    s.epiTries = 4
    cecho("\n<yellow>EPITOMISE did not come up after three sends: the automatic one waits a minute. <dim_grey>(`autoepi off` stops it)")
  end
  return true
end

function D.onEpitomiseReady()
  st().epiAt = nil
end

-- "so soon after": we believed it ready (a login or a reload inside the cooldown). Ask again in 10 s.
function D.onEpitomiseRefused()
  local s = st()
  s.epiAsked, s.epiTries = nil, nil
  if D.epitomiseLeft() <= 0 then s.epiAt = now() - D.EPI_COOLDOWN + 10 end
end

----------------------------------------------------------------
-- The check: on each hit, each vitals packet and each affliction cured
----------------------------------------------------------------

local function wayOut()
  if ataxia.afflictions and ataxia.afflictions.impaled then return "IMPALED - WRITHE" end
  return ataxia_wings() and "LEAVE: sd (wings)" or "LEAVE THE ROOM"
end

local function warn(who, hp)
  local s = st()
  local pct = math.floor(hp)
  if not s.warnAt or now() - s.warnAt >= 4 then
    s.warnAt = now()
    if ataxia_boxEcho then ataxia_boxEcho(#who .. " ON US, " .. pct .. "% - " .. wayOut(), "white:a_darkred") end
  end
  if partyrelay == false or (ataxia.afflictions and ataxia.afflictions.aeon) then return end
  if s.callAt and now() - s.callAt < 20 then return end
  if ataxia_partyCallAllowed and not ataxia_partyCallAllowed(nil) then return end
  s.callAt = now()
  send("pt Focused: " .. table.concat(who, ", ") .. " on me, " .. pct .. "% health.", false)
end

function D.check()
  local s = st()
  if s.epiAsked then
    if now() - s.epiAsked > D.ASK_FOR then
      s.epiAsked = nil
    elseif not D.epitomiseBlocked() then
      return sendEpitomise("the press that waited")
    end
  end
  if ataxiaBasher and ataxiaBasher.enabled then return false end
  if not next(s.hits) then return false end
  local hp = D.health()
  if not hp or hp <= 0 then return false end
  local who = D.attackers()
  if #who < D.NEEDED then return false end
  if hp <= D.WARN_HEALTH then warn(who, hp) end
  if hp > D.EPI_HEALTH then return false end
  if ataxia.settings and ataxia.settings.autoEpitomise == false then return false end
  if D.epitomiseBlocked() or unanswered() then return false end
  return sendEpitomise(table.concat(who, ", ") .. " on us at " .. math.floor(hp) .. "%")
end

function D.hit(name)
  if type(name) ~= "string" or name == "" then return end
  local me = gmcp and gmcp.Char and gmcp.Char.Name and gmcp.Char.Name.name
  if type(me) == "string" and me:lower() == name:lower() then return end
  -- An ally's blow that hits us too (a Knight's ARC on the whole room) is no attacker.
  if ataxia_isFriend and ataxia_isFriend(name) then return end
  st().hits[name:lower()] = now()
  D.check()
end

-- Another room: the hits of the room we left do not count here.
function D.onRoom()
  local info = gmcp and gmcp.Room and gmcp.Room.Info
  if not info or info.num == nil then return end
  local s = st()
  if s.room ~= nil and tostring(s.room) ~= tostring(info.num) then s.hits = {} end
  s.room = info.num
end

if D.roomHandler then pcall(killAnonymousEventHandler, D.roomHandler) end
D.roomHandler = registerAnonymousEventHandler("gmcp.Room.Info", function() D.onRoom() end)
if D.vitalsHandler then pcall(killAnonymousEventHandler, D.vitalsHandler) end
D.vitalsHandler = registerAnonymousEventHandler("gmcp.Char.Vitals", function() D.check() end)
if D.cureHandler then pcall(killAnonymousEventHandler, D.cureHandler) end
D.cureHandler = registerAnonymousEventHandler("aff cured", function() D.check() end)
