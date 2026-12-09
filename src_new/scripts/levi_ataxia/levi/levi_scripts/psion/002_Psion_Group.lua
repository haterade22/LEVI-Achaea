--[[mudlet
type: script
name: Psion Group
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- Psion
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- THE PSION GROUP ROUND (`sr`, 2026-12-09). The solo round (001, `zz`) is an unweave/mana-kill round that sends one
-- `::` chain. A group fight wants a DAMAGE and CONTROL round on the called target that a groupmate's strip or a
-- reflection cannot break: one `free` queue, each command its own send (Mudlet splits the separator, so a chain is
-- NOT one queue entry: .claude/AGENTS.md "chain is NOT one queue entry"). Dossier: .claude/classes/psion.md,
-- "Group round (`sr`)". Records: kb/raw/abadmin/weaving_{cleave_2360,overhand_2361,prepare_2365,deathblow_2371}.txt.
--
-- The round, in queue order (each part its own send; the first has ADDCLEARFULL, the rest ADD):
--   [wield right shield]  (left out when both arms are out, as solo does)
--   rider a  PSI TRANSCEND <excise|blast|shatter> <t>     only at transcendence 100
--   rider b  WEAVE PREPARE <x>                            only when x differs from the one we sent last
--   main     the first rung that matches (decide)
--   rider c  ASSESS / CONTEMPLATE <t>                     each once per 4 s per target, only with the trait that
--                                                         makes it free (misc_scripts/031: solo's gate removes them
--                                                         from its chain otherwise; our queue lines would escape it)
--
-- THE MANA READING is ataxiaTemp.manaReading (trigger 645, our CONTEMPLATE line): { who, pct, at }. It is NOT
-- ataxiaTemp.contemplate: apostate/002_Deadeyes reads `not ataxiaTemp.contemplate` as "no reading came", and 645
-- clears that key on every line, so a table there would silence its contemplate for good. A reading counts for THIS
-- target only, at most readingMaxAge seconds old. The global `pm` (solo) is any person's last reading: not used here,
-- except in the arms-out branch, which is solo's rule word for word.

ataxiaTemp = ataxiaTemp or {}

psionGroup = psionGroup or {}
psionGroup.config = psionGroup.config or {}
local DEFAULTS = {
  exciseAt        = 30,    -- psi excise: target mana at or under this (solo uses 30)
  readingMaxAge   = 8,     -- seconds a CONTEMPLATE reading of THIS target is trusted
  cleaveRebounding = true, -- cleave a rebounding target with no shield (it strips the aura for every groupmate)
  lightbind       = false, -- enact lightbind as a rung after the rebounding cleave
  askEvery        = 4,     -- seconds between our ASSESS (and CONTEMPLATE) of one target
}
for k, v in pairs(DEFAULTS) do
  if psionGroup.config[k] == nil then psionGroup.config[k] = v end
end

local function now() return getEpoch() end
local function low(s) return type(s) == "string" and s:lower() or nil end

-- The session ledger (never saved): the prepare we sent last, the times of our ASSESS and CONTEMPLATE by target.
function psionGroup.ledger()
  local g = ataxiaTemp.psionGroup
  if type(g) ~= "table" then
    g = { prepared = nil, assessAt = {}, contemplateAt = {} }
    ataxiaTemp.psionGroup = g
  end
  return g
end

-- The target's mana % from OUR CONTEMPLATE (trigger 645), its age; nil, age|nil when stale or another person's.
function psionGroup.mana()
  local m = ataxiaTemp.manaReading
  if type(m) ~= "table" or type(m.pct) ~= "number" or type(m.at) ~= "number" then return nil, nil end
  if m.who ~= low(target) then return nil, nil end
  local age = now() - m.at
  if age <= psionGroup.config.readingMaxAge then return m.pct, age end
  return nil, age
end

local function has(aff) return psion.hasAff(aff) == true end

local function fullTranscendence()
  return (tonumber(ataxiaTemp.transcendence) or 0) >= 100
end

--------------------------------------------------------------------------------
-- The decision (no sends; dispatch sends)
--------------------------------------------------------------------------------

-- The main action: first match wins. Returns the command, the rung name, the reason.
function psionGroup.mainAction(t, mana)
  local c = psionGroup.config
  if psion.hasShield() then
    return "weave cleave " .. t, "rung 1 cleave (shield)", "the target has a shield: cleave strips it and knocks it prone (record 2360)"
  end
  if mana and mana <= c.exciseAt then
    return "psi excise " .. t, "rung 2 excise", string.format("a mana reading of %d%% (fresh) is %d or under", mana, c.exciseAt)
  end
  if psion.canDeconstruct() then
    return "weave deconstruct " .. t, "rung 3 deconstruct", "two critical unweaves: the unweave kill"
  end
  if has("rebounding") and c.cleaveRebounding then
    return "weave cleave " .. t, "rung 4 cleave (rebounding)", "rebounding, no shield: cleave strips the aura for every groupmate (cleaveRebounding)"
  end
  if c.lightbind and not (lightbind or false) and not has("lightbind") then
    return "enact lightbind " .. t, "rung 4b lightbind", "config.lightbind is on and the target is not lightbound"
  end
  if not has("prone") then
    return "weave overhand " .. t, "rung 5 overhand (stand)", "the target stands: overhand knocks it down and gives stupidity (record 2361)"
  end
  if not has("impatience") then
    return "weave overhand " .. t, "rung 6 overhand (impatience)", "prone and no impatience: overhand on a prone target gives impatience (record 2361)"
  end
  return "weave deathblow " .. t, "rung 7 deathblow", "asthma and bleeding, more bleeding on a prone target (record 2371)"
end

-- The prepare we want, or nil (keep what we have). `main` is the main command: with deathblow asthma comes from it.
function psionGroup.wantPrepare(main)
  if psion.targetReflects() then return "insubstantial", "the target has reflections: only insubstantial passes them" end
  local deathblow = main and main:find("^weave deathblow") ~= nil
  local order = {
    { "paralysis", "disruption" }, { "asthma", "vapours" }, { "haemophilia", "laceration" },
    { "clumsiness", "dazzle" }, { "epilepsy", "rattle" },
  }
  for _, row in ipairs(order) do
    if not has(row[1]) and not (row[2] == "vapours" and deathblow) then
      return row[2], "the target lacks " .. row[1]
    end
  end
  return nil, "the target has every affliction of the list"
end

-- The whole round: r.parts (queue order), r.rung, r.reason, r.notes, r.prepare (the one sent, if any),
-- r.assess, r.contemplate (sent in this round).
function psionGroup.decide()
  local c = psionGroup.config
  local g = psionGroup.ledger()
  local t = target
  local tl = low(t)
  local r = { parts = {}, notes = {} }
  local armsOut = psion.armsOut()
  local mana, manaAge = psionGroup.mana()

  if not armsOut then r.parts[#r.parts + 1] = "wield right shield" end

  if armsOut then
    -- Priority 0 of solo's psion.buildAttack, word for word: psionics only (it reads the global pm, as solo does).
    local transcend = psion.selectTranscend()
    r.parts[#r.parts + 1] = "psi transcend " .. transcend .. " " .. t
    if (pm or 100) <= 30 then
      r.parts[#r.parts + 1] = "psi excise " .. t
      r.rung, r.reason = "rung 0 psionics + excise", string.format("both arms out: psionics only; target mana %s%% is 30 or under (solo rule)", tostring(pm or 100))
    else
      r.rung, r.reason = "rung 0 psionics", string.format("both arms out: psionics only; target mana %s%% is over 30 (solo rule)", tostring(pm or 100))
    end
    r.notes[#r.notes + 1] = "no riders a and b: the transcend is the main action"
  else
    local main, rung, why = psionGroup.mainAction(t, mana)
    r.rung, r.reason = rung, why
    if not mana then
      local m = ataxiaTemp.manaReading
      r.notes[#r.notes + 1] = (type(m) == "table" and m.who == tl)
        and string.format("mana reading of %s is %.1fs old (over %ds): excise waits for a new one", tostring(t), now() - (m.at or 0), c.readingMaxAge)
        or ("no mana reading of " .. tostring(t) .. ": excise waits for a CONTEMPLATE")
    end

    -- rider a: only at full transcendence
    if fullTranscendence() then
      local what
      if mana and mana <= c.exciseAt then what = "excise"
      elseif psion.canPsiBlast() and not has("mindravaged") then what = "blast"
      else what = "shatter" end
      r.parts[#r.parts + 1] = "psi transcend " .. what .. " " .. t
      r.transcend = what
    else
      r.notes[#r.notes + 1] = "no transcend: transcendence " .. tostring(tonumber(ataxiaTemp.transcendence) or 0) .. " is under 100"
    end

    -- rider b: the prepare, only when it changes
    local want, wantWhy = psionGroup.wantPrepare(main)
    if want and want ~= g.prepared then
      r.parts[#r.parts + 1] = "weave prepare " .. want
      r.prepare = want
      r.notes[#r.notes + 1] = "prepare " .. want .. ": " .. wantWhy
    elseif want then
      r.notes[#r.notes + 1] = "prepare " .. want .. " is already set (" .. wantWhy .. ")"
    else
      r.notes[#r.notes + 1] = "no prepare: " .. wantWhy
    end

    r.parts[#r.parts + 1] = main
  end

  -- rider c: assess and contemplate, each once per askEvery seconds per target, only when free by trait
  local function due(map) return not map[tl] or now() - map[tl] >= c.askEvery end
  if ataxia_assessFree and ataxia_assessFree() and due(g.assessAt) then
    r.parts[#r.parts + 1] = "assess " .. t
    r.assess = true
  end
  if ataxia_contemplateFree and ataxia_contemplateFree() and due(g.contemplateAt) then
    r.parts[#r.parts + 1] = "contemplate " .. t
    r.contemplate = true
  elseif not (ataxia_contemplateFree and ataxia_contemplateFree()) then
    r.notes[#r.notes + 1] = "no contemplate: the trait Mind Warden is not ours (it would cost balance), so no mana reading comes"
  end
  return r
end

--------------------------------------------------------------------------------
-- The decision log (misc_scripts/034; the helpers of class_things/006). A record never changes a send.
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

-- combatQueue() runs BEFORE the pick; a choice it takes becomes the frame's pick when the frame has none. The round
-- stays the pick and that choice a `TAKEN:` skip (wMark before the call, wNoteCq after it).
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

function psionGroup.echo(text)
  if leviEcho then leviEcho("psion", text) elseif ataxiaEcho then ataxiaEcho(text) end
end

-- The round's queue lines: the first part ADDCLEARFULL, the rest ADD; never a separator inside one entry.
function psionGroup.sends(parts)
  local out = {}
  for i, p in ipairs(parts) do
    out[i] = (i == 1 and "queue addclearfull free " or "queue add free ") .. p
  end
  return out
end

function psionGroup.dispatch()
  wOpen("psionGroup.dispatch")
  local cls = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  if cls ~= "Psion" then wHold("psionGroup.dispatch: the class is %s, not Psion", cls) return end
  if not target or target == "" then
    wHold("psionGroup.dispatch: no target set")
    if ataxiaEcho then ataxiaEcho("No target set!") end
    return
  end
  if ataxia and ataxia.afflictions and ataxia.afflictions.aeon then
    wHold("psionGroup.dispatch: in aeon")
    return
  end
  local v = gmcp.Char.Vitals or {}
  if v.bal ~= "1" or v.eq ~= "1" then
    wHold("psionGroup.dispatch: balance %s, equilibrium %s (both must be 1: weaves check both)", v.bal, v.eq)
    return
  end
  if not (ataxia.playersHere and table.contains(ataxia.playersHere, target)) then
    wHold("psionGroup.dispatch: %s is not in ataxia.playersHere", target)
    return
  end
  if reboundHold and reboundHold.gate(psionGroup.dispatch) then
    wHold("psionGroup.dispatch: rebound hold (waiting for our rebounding to drop)")
    return
  end
  -- A prone-shield hold (ataxia/003) drops only the first `queue addclearfull` line: the whole round waits.
  if ataxia_proneShieldHolding and ataxia_proneShieldHolding() then
    if ataxia_proneShieldHeldSay then ataxia_proneShieldHeldSay("the psion group round") end
    wHold("psionGroup.dispatch: prone-shield hold (a stand and a shield wait in the queue); nothing sent, nothing stamped")
    psionGroup.echo("<grey>prone-shield hold: the round waits")
    return
  end

  -- combatQueue() BEFORE the decision: on Deliverance it calls the party off and picks a new target.
  local before = target
  local mark = wMark()
  local pre = combatQueue and combatQueue() or ""
  wNoteCq(mark)
  if tdeliverance == true or target ~= before then
    wHold("psionGroup.dispatch: Deliverance on %s (combatQueue called a new target: %s); no round this press",
      tostring(before), tostring(target))
    return
  end

  pm = pm or 100
  tAffs = tAffs or {}
  lightbind = lightbind or false
  local r = psionGroup.decide()
  if wTop() then
    for _, n in ipairs(r.notes) do wSkip(n:match("^(%a+)") or "note", "%s", n) end
    wPick(r.rung, "%s | sends %s", r.reason, table.concat(r.parts, " / "))
  end
  local lines = psionGroup.sends(r.parts)
  if #lines == 0 then wHold("psionGroup.dispatch: the round is empty") return end
  -- combatQueue's raw commands go as their own send, so every queue line STARTS with `queue`.
  local sep = ataxia.settings and ataxia.settings.separator or ";"
  if pre:sub(-#sep) == sep then pre = pre:sub(1, -#sep - 1) end
  if pre ~= "" then send(pre) end
  for i = 1, #lines do send(lines[i]) end

  -- Stamped at the send: the game has no line for a prepare we could read; ASSESS/CONTEMPLATE are a rate limit.
  local g, tl = psionGroup.ledger(), low(target)
  if r.prepare then g.prepared = r.prepare end
  if r.assess then g.assessAt[tl] = now() end
  if r.contemplate then g.contemplateAt[tl] = now() end
  psionGroup.echo("<white>" .. r.rung .. "<grey> | " .. r.reason)
end
