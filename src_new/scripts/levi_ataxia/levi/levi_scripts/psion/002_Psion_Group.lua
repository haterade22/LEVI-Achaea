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
--   rider b  WEAVE PREPARE <x>                            only when x differs from the game's last "You prepare" line (tprepare)
--   rider c  ASSESS / CONTEMPLATE <t>                     each once per 4 s per target, only with the trait that
--                                                         makes it free (misc_scripts/031). BEFORE the main action: after
--                                                         it they wait in `free` for balance/eq and the next press wipes
--                                                         them. No contemplate when the main action is overhand or
--                                                         deathblow: triggers 517/522 send it on the hit.
--   main     the first rung that matches (decide)
--
-- ARMS OUT (rung 0): PSI TRANSCEND works only at full transcendence (record 2723: "[skill to use if full transcendence
-- only]"). At 100 the round is `psi transcend <x> <t>`; below 100 it is the direct `psi <x> <t>` (records 2720, 2715,
-- 2750, 2725). x is chosen from the FRESH reading of this target, never from the global `pm`.
--
-- THE MANA READING is ataxiaTemp.manaReading (trigger 645, our CONTEMPLATE line): { who, pct, at }. It is NOT
-- ataxiaTemp.contemplate: apostate/002_Deadeyes reads `not ataxiaTemp.contemplate` as "no reading came", and 645
-- clears that key on every line, so a table there would silence its contemplate for good. A reading counts for THIS
-- target only, at most readingMaxAge seconds old. `pct` is NOT floored (excise needs strictly below 30, record 2725).
-- The global `pm` (solo) is any person's last reading: not used here.

ataxiaTemp = ataxiaTemp or {}

psionGroup = psionGroup or {}
psionGroup.config = psionGroup.config or {}
local DEFAULTS = {
  exciseAt        = 30,    -- psi excise: target mana strictly BELOW this (record 2725: "Requires below 30% of mana")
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

-- The session ledger (never saved): the times of our ASSESS and CONTEMPLATE by target. (The prepare we hold is the
-- game's own line, global tprepare, trigger prepare/001.)
function psionGroup.ledger()
  local g = ataxiaTemp.psionGroup
  if type(g) ~= "table" then
    g = { assessAt = {}, contemplateAt = {} }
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

-- The main action: first match wins. Returns the command, the rung name, the reason. `noExcise`: the full-transcendence
-- rider is already an excise this round, so rung 2 is skipped (no double excise).
function psionGroup.mainAction(t, mana, noExcise)
  local c = psionGroup.config
  if psion.hasShield() then
    return "weave cleave " .. t, "rung 1 cleave (shield)", "the target has a shield: cleave strips it and knocks it prone (record 2360)"
  end
  if mana and mana < c.exciseAt and not noExcise then
    return "psi excise " .. t, "rung 2 excise", string.format("a mana reading of %.1f%% (fresh) is under %d", mana, c.exciseAt)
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
  -- Insubstantial bypasses rebounding and reflections and does NOT strip them (record 2365): never under a cleave,
  -- whose job is to strip the aura.
  local cleave = main and main:find("^weave cleave") ~= nil
  if not cleave then
    if psion.targetReflects() then return "insubstantial", "the target has reflections: only insubstantial passes them" end
    if has("rebounding") then return "insubstantial", "the target has rebounding and the main action is not a cleave: insubstantial bypasses it (record 2365)" end
  end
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

-- The psionics skill to use: excise under the fresh reading's 30%, blast with its affs, muddle, else shatter. `mana` is
-- the FRESH reading of THIS target (psionGroup.mana), nil when there is none: no excise then.
function psionGroup.pickPsionic(mana)
  if mana and mana < psionGroup.config.exciseAt then return "excise" end
  if psion.canPsiBlast() and not has("mindravaged") then return "blast" end
  if not has("muddled") then return "muddle" end
  return "shatter"
end

-- The whole round: r.parts (queue order), r.rung, r.reason, r.notes, r.prepare (the one sent, if any),
-- r.assess, r.contemplate (sent in this round), r.transcend (the psionic of rider a or of rung 0).
function psionGroup.decide()
  local c = psionGroup.config
  local g = psionGroup.ledger()
  local t = target
  local tl = low(t)
  local r = { parts = {}, notes = {} }
  local armsOut = psion.armsOut()
  local mana, manaAge = psionGroup.mana()
  local full = fullTranscendence()
  local main, mainParts

  if not armsOut then r.parts[#r.parts + 1] = "wield right shield" end

  if not mana then
    local m = ataxiaTemp.manaReading
    r.notes[#r.notes + 1] = (type(m) == "table" and m.who == tl)
      and string.format("mana reading of %s is %.1fs old (over %ds): excise waits for a new one", tostring(t), now() - (m.at or 0), c.readingMaxAge)
      or ("no mana reading of " .. tostring(t) .. ": excise waits for a CONTEMPLATE")
  end

  if armsOut then
    -- Priority 0: psionics only. At full transcendence `psi transcend <x>` (a free action); below 100 the direct
    -- `psi <x>` (record 2723: the argument works at full transcendence only). One psionic, never an excise twice.
    local x = psionGroup.pickPsionic(mana)
    r.transcend = x
    if full then
      mainParts = { "psi transcend " .. x .. " " .. t }
    else
      mainParts = { "psi " .. x .. " " .. t }
    end
    r.rung = "rung 0 psionics " .. x
    r.reason = string.format("both arms out: psionics only, %s (transcendence %d, %s)", mainParts[1],
      tonumber(ataxiaTemp.transcendence) or 0, full and "full: the transcend form is free" or "under 100: the direct command")
    r.notes[#r.notes + 1] = "no riders a and b: the psionic is the main action"
  else
    -- rider a: only at full transcendence
    local riderExcise = false
    if full then
      local what = psionGroup.pickPsionic(mana)
      if what == "muddle" then what = "shatter" end   -- the rider is the old rule: excise, blast or shatter
      r.parts[#r.parts + 1] = "psi transcend " .. what .. " " .. t
      r.transcend = what
      riderExcise = what == "excise"
    else
      r.notes[#r.notes + 1] = "no transcend: transcendence " .. tostring(tonumber(ataxiaTemp.transcendence) or 0) .. " is under 100"
    end

    local rung, why
    main, rung, why = psionGroup.mainAction(t, mana, riderExcise)
    r.rung, r.reason = rung, why
    if riderExcise then r.notes[#r.notes + 1] = "no excise rung: the transcend rider already excises" end

    -- rider b: the prepare, only when it differs from the game's last "You prepare" line
    local want, wantWhy = psionGroup.wantPrepare(main)
    if want and want ~= low(tprepare) then
      r.parts[#r.parts + 1] = "weave prepare " .. want
      r.prepare = want
      r.notes[#r.notes + 1] = "prepare " .. want .. ": " .. wantWhy
    elseif want then
      r.notes[#r.notes + 1] = "prepare " .. want .. " is already set (" .. wantWhy .. ")"
    else
      r.notes[#r.notes + 1] = "no prepare: " .. wantWhy
    end
    mainParts = { main }
  end

  -- rider c, BEFORE the main action: assess and contemplate, each once per askEvery seconds per target, only when
  -- free by trait. The round does not leave CONTEMPLATE to the hit triggers (review of 76cec12d): 517's pattern says
  -- "into the face of", the only captured overhand row says "into the head of" (a live check), and 522's line is not
  -- captured. A duplicate contemplate when they do fire costs nothing with the trait.
  local function due(map) return not map[tl] or now() - map[tl] >= c.askEvery end
  if ataxia_assessFree and ataxia_assessFree() and due(g.assessAt) then
    r.parts[#r.parts + 1] = "assess " .. t
    r.assess = true
  end
  if ataxia_contemplateFree and ataxia_contemplateFree() then
    if due(g.contemplateAt) then
      r.parts[#r.parts + 1] = "contemplate " .. t
      r.contemplate = true
    end
  else
    r.notes[#r.notes + 1] = "no contemplate: the trait Mind Warden is not ours (it would cost balance), so no mana reading comes"
  end

  for _, p in ipairs(mainParts) do r.parts[#r.parts + 1] = p end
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
  -- Every weave and psionics record says "Useable paralysed: No" (kb/raw/abadmin/weaving_*, psionics_*): a queue of them
  -- would fail, and the clearfull would wipe a good queue. The hold comes AFTER combatQueue (review of 76cec12d): in the
  -- Psion lock combatQueue sends the escape `psi manipulate touch tree` (record 2717: Useable paralysed: Yes), and it is
  -- the only sender of it; solo `zz` sends it too.
  if ataxia and ataxia.afflictions and ataxia.afflictions.paralysis then
    local psep = ataxia.settings and ataxia.settings.separator or ";"
    if pre:sub(-#psep) == psep then pre = pre:sub(1, -#psep - 1) end
    if pre ~= "" then send(pre) end
    wHold("psionGroup.dispatch: we are paralysed: no weave or psionics (Useable paralysed: No); combatQueue's commands sent: %s",
      pre ~= "" and pre or "none")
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

  -- Stamped at the send: ASSESS/CONTEMPLATE are a rate limit. The prepare is NOT stamped: the game's "You prepare"
  -- line sets tprepare (trigger prepare/001), and the next round compares with that.
  local g, tl = psionGroup.ledger(), low(target)
  if r.assess then g.assessAt[tl] = now() end
  if r.contemplate then g.contemplateAt[tl] = now() end
  psionGroup.echo("<white>" .. r.rung .. "<grey> | " .. r.reason)
end
