--[[mudlet
type: script
name: Alchemist Group
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- System-related
- Class Things
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- THE ALCHEMIST GROUP ROUND (`sr`, 2026-12-08). The maintainer plays Alchemist and had no PvP offence on any
-- key. Our group deaths were burst damage and no group log shows a lock kill (kb/mechanics/foundations.md,
-- "Limits"), so this is a DAMAGE round on the called target, with afflictions that help the group.
-- The class dossier, with the sources of every cost and line: .claude/classes/alchemist.md, "Group round".
--
-- Three resources, so one press queues up to four commands, in this order, in ONE `free` queue (FIFO, so the
-- order holds; every entry is its own send: Mudlet splits `;`, .claude/AGENTS.md "chain is NOT one queue entry"):
--   1. EVALUATE <t>       only when no reading of this target is younger than evalEvery (health AND mana)
--   2. the humour action  INUNDATE <t> choleric at inundateAt tempers, else TEMPER <t> sanguine up to
--                         sanguineMin (paralysis needs two: AB PHYSIOLOGY TRUEWRACK), else TEMPER <t> choleric
--                         (humour balance, 1.70 s BASE; it spends neither balance nor equilibrium)
--   3. EDUCE COPPER <t>   when the target is shielded (equilibrium, 2.30 s BASE)
--   4. TRUEWRACK <t> a b  the first two afflictions of wrackOrder the target lacks (balance, 2.80 s BASE)
-- AURIFY <t> (equilibrium, 4.00 s BASE) goes alone when a reading of this target says health and mana are both
-- at or below aurifyAt. Our costs are BASE x ataxia_eqFactor; the queue waits for the real recovery.
--
-- THE HUMOUR COUNTS are tAffs.<humour>, which the existing triggers keep from the game's lines: 454 (our
-- TEMPER line, +1), 447 (our INUNDATE line, 0), 448 (the sanguine refusal, 0), herbs/014 (the target eats
-- ginger or antimony, the highest -1), 449 (our EVALUATE: "humours are all at normal levels", 0). They hold no
-- name, so ataxiaTemp.alchGroup.who says whose they are: a count of another person is 0 here.
-- Counts only of the target: a TEMPER or an EVALUATE of another person changes nothing here.
-- The INUNDATE line has no capture. The queue's run line of our INUNDATE marks it PENDING: the round reads that
-- humour as 0 at once, but tAffs keeps the count, because trigger 447 reads it (the phlegmatic afflictions) and
-- clears it. With no 447 line and no humour balance refusal (trigger 450) within PENDING_SETTLE seconds, the count
-- is cleared here, and the decision log calls it a GUESS.

ataxiaTemp = ataxiaTemp or {}

alchemistGroup = alchemistGroup or {}
alchemistGroup.config = alchemistGroup.config or {}
local DEFAULTS = {
  sanguineMin    = 2,        -- TRUEWRACK paralysis needs two sanguine tempers (ABADMIN 38)
  inundateHumour = "choleric",  -- health loss, more with more tempers (ABADMIN 40); halved for Sublimation (2780)
  inundateAt     = 3,        -- inundate at this many tempers
  aurifyAt       = 60,       -- AURIFY: health and mana both at or below 60% (ABADMIN 23)
  readingMaxAge  = 8,        -- seconds a health or mana reading of THIS target is trusted
  evalEvery      = 6,        -- seconds between our EVALUATEs
  wrackOrder     = { "paralysis", "asthma", "sensitivity", "slickness", "anorexia", "clumsiness" },
}
for k, v in pairs(DEFAULTS) do
  if alchemistGroup.config[k] == nil then alchemistGroup.config[k] = v end
end

-- The humour of each wrack affliction (ABADMIN 28). Paralysis is the one with a gate.
alchemistGroup.HUMOUR_OF = {
  nausea = "choleric", sensitivity = "choleric", slickness = "choleric",
  stupidity = "melancholic", anorexia = "melancholic", impatience = "melancholic",
  clumsiness = "phlegmatic", weariness = "phlegmatic", asthma = "phlegmatic",
  haemophilia = "sanguine", recklessness = "sanguine", paralysis = "sanguine",
}
local HUMOURS = { "sanguine", "choleric", "melancholic", "phlegmatic" }

local function now() return getEpoch() end
local function low(s) return type(s) == "string" and s:lower() or nil end

-- The session ledger: whose counts tAffs holds, our last EVALUATE reading, the last INUNDATE.
function alchemistGroup.ledger()
  local g = ataxiaTemp.alchGroup
  if type(g) ~= "table" then
    g = { who = nil, eval = nil, evalSentAt = nil, evalSentFor = nil, header = nil, inundate = nil }
    ataxiaTemp.alchGroup = g
  end
  return g
end

local function clearHumours()
  if type(tAffs) ~= "table" then return end
  for _, h in ipairs(HUMOURS) do tAffs[h] = nil end
end

local function isTarget(who) return who ~= nil and who == low(target) end

-- An INUNDATE that ran (queue_Scan) waits this long for its game line (447) or a refusal (450).
local PENDING_SETTLE = 1

-- An unanswered INUNDATE past PENDING_SETTLE: its humour is drained (the run line proves it ran; a refusal would
-- have come with it). `applied` marks the count a guess.
local function settle()
  local i = alchemistGroup.ledger().inundate
  if not i or i.confirmed or i.refused or i.applied then return end
  if now() - i.at < PENDING_SETTLE then return end
  i.applied = true
  if type(tAffs) == "table" and isTarget(i.who) and alchemistGroup.ledger().who == i.who then tAffs[i.humour] = nil end
end

alchemistGroup.settle = settle

-- The humour of an INUNDATE of our target that ran and waits for its line, or nil (settled first). curing/001_Herbs
-- taTempers skips it: the target's ginger cannot take a tempering from a humour that is already drained.
function alchemistGroup.pendingHumour()
  settle()
  local i = alchemistGroup.ledger().inundate
  if i and isTarget(i.who) and not (i.confirmed or i.refused or i.applied) then return i.humour end
  return nil
end

-- Is `name` (a line's capture, any case) our target? The triggers 447 and 448 act on our target only.
function alchemistGroup.isTargetName(name) return isTarget(low(name)) end

-- The tempers of `h` on the target, as the game's lines left them; 0 when they are another person's, and 0 for an
-- INUNDATE that ran and waits for its line.
function alchemistGroup.tempers(h)
  local g = alchemistGroup.ledger()
  if type(target) ~= "string" or g.who ~= target:lower() or type(tAffs) ~= "table" then return 0 end
  settle()
  local i = g.inundate
  if i and i.humour == h and isTarget(i.who) and not (i.confirmed or i.refused or i.applied) then return 0 end
  return tonumber(tAffs[h]) or 0
end

--------------------------------------------------------------------------------
-- The game's lines (called by the triggers)
--------------------------------------------------------------------------------

-- 454, before its +1: "You redirect <name>'s internal fluids, tempering his <humour> humour."
-- Returns false for a person who is not the target: 454 then does not count it (tAffs is the target's).
function alchemistGroup.onTemper(name, humour)
  local g = alchemistGroup.ledger()
  local who = low(name)
  if not isTarget(who) then return false end
  settle()
  if g.who ~= who then clearHumours() end
  g.who = who
  return true
end

-- 447: "You inundate <name>'s <humour> humour..." (no capture of this line yet). 447 clears the count itself.
function alchemistGroup.onInundateLine(humour)
  local g = alchemistGroup.ledger()
  local i = g.inundate
  if i and i.humour == humour and now() - i.at < 3 then i.confirmed = true
  else g.inundate = { humour = humour, at = now(), confirmed = true, who = low(target) } end
end

-- queue_Scan: "[System]: Running queued free command: INUNDATE BOB CHOLERIC". Only our target's; the count stays
-- in tAffs for 447 (see settle()).
function alchemistGroup.onInundateRan(cmd)
  local who, humour = tostring(cmd):lower():match("^%s*inundate%s+(%w+)%s+(%a+)")
  if not humour or not isTarget(who) then return end
  settle() -- a first pending drain that nobody has answered yet is settled before it is overwritten
  alchemistGroup.ledger().inundate = { humour = humour, at = now(), confirmed = false, who = who }
end

-- 450: "You are unable to manipulate another's humours at this time." (Elmer's log :270, after a TEMPER; that an
-- INUNDATE gets the same line is UNVERIFIED). A pending INUNDATE was refused: its humour keeps its count.
-- The refusal belongs to the LAST humour command we sent (dispatch records it): a later TEMPER's refusal says
-- nothing about an INUNDATE that ran before it.
function alchemistGroup.onHumourRefused()
  local g = alchemistGroup.ledger()
  local i = g.inundate
  local last = g.lastHumour
  if last and last.kind ~= "inundate" then return end
  if i and not (i.confirmed or i.applied) and now() - i.at < 3 then i.refused = true end
end

-- 449, our EVALUATE. `kind`: "header" (name), "health" / "mana" (current, max), "normal".
-- The header names the person; the other lines say only His or Her, so they count for 3 s after it.
function alchemistGroup.onEvaluate(kind, a, b)
  local g = alchemistGroup.ledger()
  local t = now()
  if kind == "header" then
    g.header = { who = low(a), at = t }
    return
  end
  local h = g.header
  if not h or not h.who or t - h.at > 3 then return end
  if kind == "normal" then
    if not isTarget(h.who) then return end
    clearHumours()
    g.who = h.who
    g.inundate = nil
    return
  end
  local cur, max = tonumber(a), tonumber(b)
  if not cur or not max or max <= 0 then return end
  local e = g.eval
  if not e or e.who ~= h.who or e.headerAt ~= h.at then
    e = { who = h.who, headerAt = h.at }
    g.eval = e
  end
  e[kind] = math.floor(cur / max * 100)
  e[kind .. "At"] = t
end

--------------------------------------------------------------------------------
-- Readings
--------------------------------------------------------------------------------

-- The target's health %, its age and its source: our EVALUATE, our ASSESS or a party call (016), the newest.
function alchemistGroup.health()
  local c = alchemistGroup.config
  local t, tl = now(), low(target)
  local best, at, src
  local e = alchemistGroup.ledger().eval
  if e and e.who == tl and e.health and e.healthAt then best, at, src = e.health, e.healthAt, "evaluate" end
  local x = ataxiaTemp
  if type(x.lastAssess) == "number" and low(x.lastAssessWho) == tl and type(x.lastAssessAt) == "number"
    and (not at or x.lastAssessAt > at) then
    best, at, src = x.lastAssess, x.lastAssessAt, "assess"
  end
  if best and t - at <= c.readingMaxAge then return best, t - at, src, at end
  return nil, at and (t - at) or nil, src, nil
end

-- The target's mana %, from our EVALUATE only.
function alchemistGroup.mana()
  local e = alchemistGroup.ledger().eval
  if e and e.who == low(target) and e.mana and e.manaAt then
    local age = now() - e.manaAt
    if age <= alchemistGroup.config.readingMaxAge then return e.mana, age, e.manaAt end
    return nil, age
  end
  return nil, nil
end

local function shielded()
  return (haveAff and haveAff("shield")) or (type(tAffs) == "table" and tAffs.shield == true) or false
end

local function has(aff)
  if haveAff then return haveAff(aff) == true end
  return type(tAffs) == "table" and tAffs[aff] == true
end

--------------------------------------------------------------------------------
-- The decision (no sends; dispatch sends)
--------------------------------------------------------------------------------

-- The humour action of the round, and why.
function alchemistGroup.humourAction(t)
  local c = alchemistGroup.config
  local ih = c.inundateHumour
  local n = alchemistGroup.tempers(ih)
  if n >= c.inundateAt then return "inundate " .. t .. " " .. ih, "INUNDATE " .. ih .. " at " .. n, "inundate" end
  local s = alchemistGroup.tempers("sanguine")
  if ih ~= "sanguine" and s < c.sanguineMin then
    return "temper " .. t .. " sanguine", "temper sanguine (" .. s .. " of " .. c.sanguineMin .. " for paralysis)", "temper"
  end
  return "temper " .. t .. " " .. ih, "temper " .. ih .. " (" .. n .. " of " .. c.inundateAt .. ")", "temper"
end

-- The wrack of the round: TRUEWRACK the first two afflictions of wrackOrder the target lacks; one -> WRACK;
-- none lacking -> TRUEWRACK the first two allowed (the tracker can be wrong; a cure we missed).
function alchemistGroup.wrackAction(t)
  local c = alchemistGroup.config
  local allowed, lacking, notes = {}, {}, {}
  for _, aff in ipairs(c.wrackOrder) do
    if aff == "paralysis" and alchemistGroup.tempers("sanguine") < c.sanguineMin then
      notes[#notes + 1] = "paralysis needs " .. c.sanguineMin .. " sanguine tempers (" .. alchemistGroup.tempers("sanguine") .. ")"
    else
      allowed[#allowed + 1] = aff
      if not has(aff) then lacking[#lacking + 1] = aff end
    end
  end
  local pick = lacking
  if #lacking == 0 then
    pick = allowed
    notes[#notes + 1] = "refresh: the target has every affliction of the list, so the first two again"
  end
  if #pick >= 2 then return "truewrack " .. t .. " " .. pick[1] .. " " .. pick[2], pick[1] .. " + " .. pick[2], notes end
  if #pick == 1 then return "wrack " .. t .. " " .. pick[1], pick[1], notes end
  return nil, "no affliction allowed", notes
end

-- The whole round: r.parts (in queue order), r.reason, r.notes, r.evaluate (an EVALUATE is in the round).
function alchemistGroup.decide()
  local c = alchemistGroup.config
  local t = target
  local r = { parts = {}, notes = {} }
  local hp, hpAge, hpSrc, hpAt = alchemistGroup.health()
  local mp, mpAge, mpAt = alchemistGroup.mana()
  local shield = shielded()
  local g = alchemistGroup.ledger()
  -- One AURIFY per reading: the pair of reading times it was sent on. A new EVALUATE (or ASSESS) allows another.
  local readingKey = hp and mp and (low(t) .. "@" .. tostring(hpAt) .. "/" .. tostring(mpAt)) or nil
  local spent = readingKey ~= nil and g.aurifyOn == readingKey

  if not shield and hp and mp and hp <= c.aurifyAt and mp <= c.aurifyAt and not spent then
    r.aurifyKey = readingKey
    r.parts[1] = "aurify " .. t
    r.reason = string.format("AURIFY (health %d%% by %s, mana %d%%)", hp, tostring(hpSrc), mp)
    r.kind = "aurify"
    return r
  end
  if spent then
    r.notes[#r.notes + 1] = string.format("aurify went on this reading (%.1fs and %.1fs old): it waits for a new one",
      hpAge or 0, mpAge or 0)
  elseif shield then
    r.notes[#r.notes + 1] = "aurify waits: the target is shielded"
  elseif not (hp and mp) then
    r.notes[#r.notes + 1] = string.format("aurify needs health and mana of %s in the last %ds (health %s, mana %s)",
      tostring(t), c.readingMaxAge, tostring(hp), tostring(mp))
  else
    r.notes[#r.notes + 1] = string.format("aurify needs health and mana at %d%% or under (health %d%%, mana %d%%)", c.aurifyAt, hp, mp)
  end

  if not shield then
    local e = g.eval
    local fresh = e and e.who == low(t) and e.manaAt and now() - e.manaAt < c.evalEvery
    local sentRecently = g.evalSentFor == low(t) and g.evalSentAt and now() - g.evalSentAt < c.evalEvery
    if not fresh and not sentRecently then
      r.parts[#r.parts + 1] = "evaluate " .. t
      r.evaluate = true
    end
  end

  local hum, humWhy, humKind = alchemistGroup.humourAction(t)
  r.humourKind = humKind
  r.parts[#r.parts + 1] = hum
  if shield then r.parts[#r.parts + 1] = "educe copper " .. t end
  local wr, wrWhy, wrNotes = alchemistGroup.wrackAction(t)
  for _, n in ipairs(wrNotes) do r.notes[#r.notes + 1] = n end
  if wr then r.parts[#r.parts + 1] = wr end
  r.kind = shield and "copper" or "damage"
  r.reason = (shield and "EDUCE COPPER (shield), " or "") .. humWhy .. ", " .. wrWhy
  return r
end

--------------------------------------------------------------------------------
-- The decision log (misc_scripts/034; the same helpers as rw_2h/001). A record never changes a send.
--------------------------------------------------------------------------------
local wHead, wMine, wRoute, wCq = nil, nil, nil, nil

local function wTop()
  local W = ataxiaWhy
  if not (W and W.live and W.live()) then return nil end
  local ok, top = pcall(function() local w = W.state(); return w.stack[#w.stack] end)
  if ok and top == "pvp" then return W end
  return nil
end

local function wOpen(route)
  wHead, wMine, wRoute, wCq = route, nil, nil, nil
  local W = ataxiaWhy
  if not (W and W.on and W.live and W.open) then return end
  pcall(function()
    if W.on() and not W.live() then W.open("pvp", { press = "other" }) end
  end)
  if wTop() then
    pcall(function()
      local f = ataxiaWhy.state().frames.pvp
      if f and f.pick == route then
        wRoute = route
        if f.pickWhy then wHead = route .. ": " .. f.pickWhy end
      end
    end)
  end
end

local function wArgs(...)
  local n = select("#", ...)
  local args = { ... }
  for i = 1, n do args[i] = tostring(args[i]) end
  return args, n
end

local function wSkip(name, why, ...)
  local W = wTop()
  if not W then return end
  local args, n = wArgs(...)
  W.skip(name, why, unpack(args, 1, n))
end

local function wHold(why, ...)
  local W = wTop()
  if not W then return end
  local args, n = wArgs(...)
  W.hold(why, unpack(args, 1, n))
end

-- combatQueue() now runs BEFORE the round's pick. A choice it takes (parry, chase) becomes the frame's pick when the
-- frame has none (ataxia/003 queueWhy); the round must stay the pick, and that choice a `TAKEN:` skip. wMark reads the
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

local function wPick(name, why, ...)
  local W = wTop()
  if not W then return end
  local args, n = wArgs(...)
  pcall(function()
    local text = tostring(wHead) .. " | " .. string.format(why, unpack(args, 1, n))
    local f = W.state().frames.pvp
    if wCq then
      -- combatQueue's choice of this call: the round takes the pick back, the choice is a TAKEN skip.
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

function alchemistGroup.echo(text)
  if leviEcho then leviEcho("alch", text) elseif ataxiaEcho then ataxiaEcho(text) end
end

-- The round's queue lines: the first part with ADDCLEARFULL, the rest with ADD (dispatch sends combatQueue's raw
-- commands before them, as their own send).
function alchemistGroup.sends(parts)
  local out = {}
  for i, p in ipairs(parts) do
    out[i] = (i == 1 and "queue addclearfull free " or "queue add free ") .. p
  end
  return out
end

function alchemistGroup.dispatch()
  wOpen("alchemistGroup.dispatch")
  local cls = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  if cls ~= "Alchemist" then wHold("alchemistGroup.dispatch: the class is %s, not Alchemist", cls) return end
  if not target or target == "" then
    wHold("alchemistGroup.dispatch: no target set")
    if ataxiaEcho then ataxiaEcho("No target set!") end
    return
  end
  local v = gmcp.Char.Vitals or {}
  if v.bal ~= "1" or v.eq ~= "1" then
    wHold("alchemistGroup.dispatch: balance %s, equilibrium %s (both must be 1)", v.bal, v.eq)
    return
  end
  if not (ataxia.playersHere and table.contains(ataxia.playersHere, target)) then
    wHold("alchemistGroup.dispatch: %s is not in ataxia.playersHere", target)
    return
  end
  if reboundHold and reboundHold.gate(alchemistGroup.dispatch) then
    wHold("alchemistGroup.dispatch: rebound hold (waiting for our rebounding to drop)")
    return
  end

  -- A prone-shield hold (ataxia/003) drops only the first `queue addclearfull` line; the `queue add` lines after it
  -- would still go, and the round would stamp its evaluate and aurify. So the whole round waits.
  if ataxia_proneShieldHolding and ataxia_proneShieldHolding() then
    if ataxia_proneShieldHeldSay then ataxia_proneShieldHeldSay("the alchemist group round") end
    wHold("alchemistGroup.dispatch: prone-shield hold (a stand and a shield wait in the queue); nothing sent, nothing stamped")
    alchemistGroup.echo("<grey>prone-shield hold: the round waits")
    return
  end

  -- combatQueue() BEFORE the decision (as Shaman and Psion): on Deliverance it calls the party off, sends `cq all`
  -- and `nt`, so a round built before it would go out at the old target.
  local before = target
  local mark = wMark()
  local pre = combatQueue and combatQueue() or ""
  wNoteCq(mark)
  if tdeliverance == true or target ~= before then
    wHold("alchemistGroup.dispatch: Deliverance on %s (combatQueue called a new target: %s); no round this press",
      tostring(before), tostring(target))
    return
  end

  local r = alchemistGroup.decide()
  local g = alchemistGroup.ledger()
  if wTop() then
    local i = g.inundate
    if i and i.applied then
      wSkip("inundate line", "GUESS: the INUNDATE %s of %.1fs ago is counted from the queue's run line only; the game's line is not captured",
        i.humour, now() - i.at)
    end
    if r.kind ~= "aurify" then for _, n in ipairs(r.notes) do wSkip(n:match("^(%a+)") or "note", "%s", n) end end
    wPick(r.reason, "sanguine %s, choleric %s (counts of %s) | shield %s | sends %s",
      alchemistGroup.tempers("sanguine"), alchemistGroup.tempers("choleric"), tostring(g.who),
      tostring(shielded()), table.concat(r.parts, " / "))
  end
  local lines = alchemistGroup.sends(r.parts)
  if #lines == 0 then wHold("alchemistGroup.dispatch: the round is empty") return end
  -- combatQueue's raw commands go as their own send, so every queue line STARTS with `queue`: the prone-shield
  -- filter (ataxia/003) and the shield stamp reset (misc_scripts/031) read the start of a line.
  local sep = ataxia.settings and ataxia.settings.separator or ";"
  if pre:sub(-#sep) == sep then pre = pre:sub(1, -#sep - 1) end
  if pre ~= "" then send(pre) end
  for i = 1, #lines do send(lines[i]) end
  if r.humourKind then g.lastHumour = { kind = r.humourKind, at = now() } end
  if r.evaluate then g.evalSentAt, g.evalSentFor = now(), low(target) end
  if r.aurifyKey then g.aurifyOn = r.aurifyKey end
  alchemistGroup.echo("<white>" .. r.reason .. "<grey> | sanguine " .. alchemistGroup.tempers("sanguine")
    .. ", choleric " .. alchemistGroup.tempers("choleric"))
end
