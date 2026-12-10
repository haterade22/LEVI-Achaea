--[[mudlet
type: script
name: Runeblade Empower
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Gear System
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- Runeblade and worn-armour empower job (alias `remweap`, vNEXT)
--
-- A Runewarden runeblade is LAGUL + LAGUA + LAGUZ sketched on a knight weapon, then EMPOWER
-- (2000 mana, base 10 s equilibrium: kb/raw/abadmin/runelore_runeblades_1166.txt:30-31).
-- Runicarmour needs GEBO + GEBU, then EMPOWER <armour>; it becomes usable only by its
-- empowerer (kb/raw/abadmin/runelore_runicarmour_1165.txt:5-11,20-21). The job:
--   1. WEAPONLIST (ataxia.weaponDetect.list) -> the knight weapons, by full ID.
--   2. II ARMOUR -> exactly one ID in the "You are wearing:" block, else skip with a reason.
--   3. PROBE + WP each weapon; PROBE the worn armour (reset line, then prompt).
--      Empowered = the probe's "This weapon has N months of runic
--      empowerment left." OR an "Empowered" line in the effects list. The WEAPONLIST Months
--      column is item DECAY, not empowerment -- never read it.
--   4. For each bare weapon: LAGUL/LAGUA/LAGUZ, EMPOWER, then a verify probe.
--      For bare worn armour: GEBO/GEBU by full ID, EMPOWER, then a verify probe.
--   5. GEBU/GEBO on shield, as before. List mode probes and reports armour too.
--
-- One step at a time. Game lines drive progress; timers only handle missing replies. Each step has a
-- timeout. EMPOWER's timeout probes and continues; an empowered result says "no end line seen".
-- Nothing in this job sends between EMPOWER and its end line or timeout. Other unanswered
-- work stops the job; II ARMOUR timeout skips armour. No no-ink refusal is in the supplied captures.
-- Commands name the full ID: a type word hits the same item twice with two flails.
--
-- Captured lines (2026-10-28):
--   probe:      a BARE weapon's probe has NO effects line -- it ends with "It will reset to you."
--               (v4.7.467: the job waited for one and timed out on the first weapon). An
--               empowered weapon's probe adds the months line and the effects block.
--   wp:         "It is a one-handed weapon."  "Damage: 174  To-hit: 172  Speed: 162"
--               "<desc> has no venoms or magical effects on it."
--               "<desc> has the following venoms or magical effects on it:" then "Empowered"
--               The wp answer's first line arms a prompt trigger: that prompt ends the step.
--   sketch:     "You begin sketching a lagul rune on a Logosian battleaxe."
--               "With a flourish, you finish sketching a lagul rune."
--               "There is no need to duplicate runes."  (already there -- harmless, go on)
--   empower:    "Using <desc>, you lightly inscribe a circle upon the ground around where you stand..."
-- CONFIRMED live 2026-12-10, maintainer's screen/probes in .claude/classes/runewarden.md:887:
--   end:        "As the flames fade, you slowly rise to your feet and see your runeblade aglow, its empowerment complete."
--   flail408566: "This weapon has 100 months of runic empowerment left."
--   flail343168: runes present, "It will reset to you.", no months line.
--   armour:     "This armour has 3 embrasures.", paragons, "It will reset to you.", no runes/months.
--   ii armour:  "You are wearing:" / "   fullplate440047     a shimmering suit of full plate armour"
--               / "1 items were shown."
-- INFERRED: the old concentration callback may have probed during the channel and interrupted
-- flail343168. That phrase has no capture; it is a note only, never completion. EMPOWER must
-- not be interrupted. Armour's completion and months wording remain UNVERIFIED live.

ataxia.runeblade = ataxia.runeblade or {}
local R = ataxia.runeblade

-- The knight weapon types that become runeblades, in the order the job works through them.
R.TYPES = { "flail", "morningstar", "scimitar", "longsword", "battleaxe", "warhammer", "bastard" }
R.RUNES = { "lagul", "lagua", "laguz" }
local SHIELD_SKETCHES = {
  { rune = "gebu", on = "shield" }, { rune = "gebo", on = "shield" },
}

R.config = R.config or {}
R.config.mana = R.config.mana or 2000           -- both ABADMIN records, Resource line
-- Client safety limits below are configuration, not measured game durations.
R.config.probeTimeout = R.config.probeTimeout or 5
R.config.sketchTimeout = R.config.sketchTimeout or 10
R.config.empowerTimeout = R.config.empowerTimeout or 25
R.config.readyWait = R.config.readyWait or 120   -- longest wait for balance/eq/mana
R.config.poll = R.config.poll or 0.5

-- Runtime state must never be serialized with ataxia.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.runeblade = ataxiaTemp.runeblade or { running = false }
R.state = nil -- discard the old saved session; never reuse its timer/trigger IDs

function R.echo(text)
  leviEcho("rune", "Runeblade: " .. text)
  return true, text
end

-- Keep the knight weapons from WEAPONLIST rows, ordered by R.TYPES and then by ID number.
function R.filterWeapons(rows)
  local rank = {}
  for i, t in ipairs(R.TYPES) do rank[t] = i end
  local out = {}
  for _, row in ipairs(rows or {}) do
    if rank[row.type] then out[#out + 1] = row.id end
  end
  table.sort(out, function(a, b)
    local ta, tb = a:match("^(%a+)"), b:match("^(%a+)")
    if ta ~= tb then return rank[ta] < rank[tb] end
    return tonumber(a:match("%d+$")) < tonumber(b:match("%d+$"))
  end)
  return out
end

--------------------------------------------------------------------------------
-- Timers and triggers. A generation number makes a stale timer harmless.
--------------------------------------------------------------------------------

local function killStepTimers()
  local s = ataxiaTemp.runeblade
  if s.timer then killTimer(s.timer); s.timer = nil end
  if s.poll then killTimer(s.poll); s.poll = nil end
  if s.promptTrig then killTrigger(s.promptTrig); s.promptTrig = nil end
end

-- onTimeout (optional) decides instead of stopping the job when it returns true.
local function armTimeout(seconds, what, onTimeout)
  local s = ataxiaTemp.runeblade
  local gen = s.gen
  s.timer = tempTimer(seconds, function()
    if ataxiaTemp.runeblade ~= s or not s.running or s.gen ~= gen then
      return false, "stale step timeout"
    end
    if onTimeout and onTimeout() then return true, "timeout handled by step" end
    return R.finish("no answer to " .. what .. " after " .. seconds .. " s")
  end)
end

local advance
local onInventoryHeader, onInventoryRow, onInventoryEnd, onArmourProbeEnd, onConcentration
local TRIGGERS = {
  -- Armour wording is UNVERIFIED live; the weapon wording is captured. Keep both captures.
  { "^This (\\w+) has (\\d+) months? of runic empowerment left\\.", function() R.onMonths(tonumber(matches[3])) end },
  { "^It is a (?:one|two)-handed weapon\\.$", function() R.onWpStart() end },
  { "^Damage: \\d+\\s+To-hit: \\d+\\s+Speed: \\d+", function() R.onWpStart() end },
  { "^Empowered$", function() R.onEmpoweredLine() end },
  { "^With a flourish, you finish sketching an? \\w+ rune\\.", function() R.onSketchDone() end },
  { "^There is no need to duplicate runes\\.", function() R.onSketchDone() end },
  { "^Using .+, you lightly inscribe a circle upon the ground", function() R.onEmpowerStart() end },
  { "^When you feel that your concentration is perfect and complete", function() onConcentration() end },
  { "^As the flames fade, you slowly rise to your feet", function() R.onEmpowerDone() end },
  { "^You are (\\w+):", function() onInventoryHeader(matches[2]) end },
  { "^\\s+([a-z]+\\d+)\\s+", function() onInventoryRow(matches[2]) end },
  { "^(?:\\d+ items? (?:were|was)|No items were) shown\\.", function() onInventoryEnd() end },
  { "^It will reset to you\\.", function() onArmourProbeEnd() end },
}

local function armTriggers()
  ataxiaTemp.runeblade.triggers = {}
  for _, t in ipairs(TRIGGERS) do
    ataxiaTemp.runeblade.triggers[#ataxiaTemp.runeblade.triggers + 1] = tempRegexTrigger(t[1], t[2])
  end
end

local function killTriggers()
  for _, id in ipairs(ataxiaTemp.runeblade.triggers or {}) do killTrigger(id) end
  ataxiaTemp.runeblade.triggers = {}
end

--------------------------------------------------------------------------------
-- Readiness: balance, equilibrium and (for EMPOWER) mana, read from GMCP.
--------------------------------------------------------------------------------

local function vitals()
  return (gmcp and gmcp.Char and gmcp.Char.Vitals) or {}
end

-- nil when ready, else the reason we are waiting.
function R.notReady(needMana)
  local v = vitals()
  if v.bal ~= "1" then return "balance" end
  if v.eq ~= "1" then return "equilibrium" end
  if needMana and (tonumber(v.mp) or 0) < R.config.mana then return "mana" end
  return nil, "ready"
end

-- Run fn once we have balance and equilibrium (and mana, if asked). Gives up after readyWait.
local function whenReady(needMana, fn)
  local s = ataxiaTemp.runeblade
  local gen = s.gen
  local started, told = getEpoch(), false
  local function try()
    if ataxiaTemp.runeblade ~= s or not s.running or s.gen ~= gen then
      return false, "stale readiness poll"
    end
    ataxiaTemp.runeblade.poll = nil
    local why = R.notReady(needMana)
    if not why then return fn() end
    if why == "mana" and not told then
      told = true
      R.echo("Waiting for " .. R.config.mana .. " mana to empower...")
    end
    if getEpoch() - started >= R.config.readyWait then
      return R.finish("still no " .. why .. " after " .. R.config.readyWait .. " s")
    end
    ataxiaTemp.runeblade.poll = tempTimer(R.config.poll, try)
  end
  try()
end

--------------------------------------------------------------------------------
-- The step queue
--------------------------------------------------------------------------------

local function current()
  local s = ataxiaTemp.runeblade
  if not s.running or not s.steps then return nil, "no active job" end
  return s.steps[s.idx], "current step or end of plan"
end

function R.runStep()
  local s = ataxiaTemp.runeblade
  if not s.running then return false, "no runeblade job is running" end
  local step = current()
  if not step then
    if not s.planned then return R.plan() end
    return R.finish("done")
  end
  s.gen = s.gen + 1
  killStepTimers()
  step.months, step.empowered, step.wpSeen, step.probeSeen = nil, nil, nil, nil
  if step.kind == "inventory" then
    step.worn, step.wearing = {}, false
    send("ii armour")
    armTimeout(R.config.probeTimeout, "ii armour", function()
      return onInventoryEnd("ii armour did not finish")
    end)
  elseif step.kind == "probe" then
    send("probe " .. step.id)
    if not step.armour then send("wp " .. step.id) end
    -- A weapon's WP start or the armour's reset line must precede the ending prompt.
    local command = step.armour and "probe " or "probe/wp "
    armTimeout(R.config.probeTimeout, command .. step.id, function()
      if step.wpSeen or step.probeSeen then R.onProbeEnd(); return true, "probe answered" end
      -- Armour that does not reset prints no "It will reset to you." (Gemini review, finding 1). A months
      -- line, or a verify probe, decides on what was seen; a first probe with no answer at all leaves the
      -- armour alone: we never EMPOWER an armour that we could not read.
      if step.armour and (step.empowered or step.verify) then R.onProbeEnd(); return true, "armour probe decided without its reset line" end
      if step.armour then
        local w = s.weapons[step.id]
        w.status, w.done = "skipped (no answer to probe " .. step.id .. ")", true
        R.echo("Armour skipped: no answer to probe " .. step.id .. ". The weapons go on.")
        advance()
        return true, "armour skipped after an unanswered probe"
      end
      return false, "no probe answer seen"
    end)
  elseif step.kind == "sketch" then
    whenReady(false, function()
      send("sketch " .. step.rune .. " on " .. step.on)
      armTimeout(R.config.sketchTimeout, "sketch " .. step.rune .. " on " .. step.on)
    end)
  elseif step.kind == "empower" then
    whenReady(true, function()
      send("empower " .. step.id)
      armTimeout(R.config.empowerTimeout, "empower " .. step.id, function()
        s.weapons[step.id].noEndLine = true
        R.echo("No end line seen for " .. step.id .. "; verifying with PROBE.")
        advance()
        return true, "verify after empower timeout"
      end)
    end)
  else
    return R.finish("unknown step kind: " .. tostring(step.kind))
  end
end

advance = function()
  killStepTimers()
  ataxiaTemp.runeblade.idx = ataxiaTemp.runeblade.idx + 1
  R.runStep()
end

onInventoryHeader = function(section)
  local step = current()
  if not step or step.kind ~= "inventory" then return false, "not reading ii armour" end
  step.wearing = section == "wearing"
  return true, "inventory section recorded"
end

onInventoryRow = function(id)
  local step = current()
  if not step or step.kind ~= "inventory" or not step.wearing then
    return false, "not in the worn armour block"
  end
  step.worn[#step.worn + 1] = id
  return true, "worn armour row recorded"
end

onInventoryEnd = function(reason)
  local s = ataxiaTemp.runeblade
  local step = current()
  if not step or step.kind ~= "inventory" then return false, "not reading ii armour" end
  if not reason and #step.worn == 0 then reason = "no worn armour found in ii armour" end
  if not reason and #step.worn > 1 then reason = "more than one worn armour in ii armour" end
  if reason then
    s.armourSkipped = reason
    R.echo("Armour skipped: " .. reason .. ".")
  else
    local id = step.worn[1]
    s.armourId = id
    s.order[#s.order + 1] = id
    s.weapons[id] = { status = "not reached", armour = true }
    s.steps[#s.steps + 1] = { kind = "probe", id = id, armour = true }
  end
  advance()
  return true, reason or "worn armour discovered"
end

local function armProbePrompt(step)
  local s = ataxiaTemp.runeblade
  local gen = s.gen
  if not tempPromptTrigger then return false, "no prompt API; probe timeout will decide" end
  if s.promptTrig then killTrigger(s.promptTrig) end
  s.promptTrig = tempPromptTrigger(function()
    if ataxiaTemp.runeblade ~= s or not s.running or s.gen ~= gen or current() ~= step then
      return false, "stale probe prompt"
    end
    return R.onProbeEnd()
  end, 1)
  return true, "probe prompt armed"
end

onArmourProbeEnd = function()
  local step = current()
  if not step or step.kind ~= "probe" or not step.armour then return false, "not probing armour" end
  if step.probeSeen then return false, "armour probe prompt already armed" end
  step.probeSeen = true
  return armProbePrompt(step)
end

onConcentration = function()
  local step = current()
  if not step or step.kind ~= "empower" then return false, "not empowering an item" end
  step.concentrationSeen = true
  return true, "concentration noted; waiting for the end line"
end

function R.onMonths(n)
  local step = ataxiaTemp.runeblade.running and current()
  if not step or step.kind ~= "probe" then return false, "not probing an item" end
  step.months, step.empowered = n, true
  return true, "empowerment months recorded"
end

function R.onEmpoweredLine()
  local step = ataxiaTemp.runeblade.running and current()
  if not step or step.kind ~= "probe" then return false, "not probing an item" end
  step.empowered = true
  return true, "empowered effect recorded"
end

-- The wp answer started: the next prompt ends this probe step. The generation check keeps a
-- prompt trigger left over from a timed-out step from ending the next one.
function R.onWpStart()
  local s = ataxiaTemp.runeblade
  local step = s.running and current()
  if not step or step.kind ~= "probe" or step.armour then return false, "not probing a weapon" end
  if step.wpSeen then return false, "weapon probe prompt already armed" end
  step.wpSeen = true
  return armProbePrompt(step)
end

function R.onProbeEnd()
  local step = ataxiaTemp.runeblade.running and current()
  if not step or step.kind ~= "probe" then return false, "not probing an item" end
  local w = ataxiaTemp.runeblade.weapons[step.id]
  local how = step.months and (step.months .. " months") or "empowered"
  if step.empowered then
    if step.verify then
      local note = w.noEndLine and "; no end line seen" or ""
      w.status = "empowered (" .. how .. note .. ")"
      w.done = true
    else w.status = "already (" .. how .. ")"; w.done = true end
  else
    if step.verify then w.status = "FAILED (no empowerment after EMPOWER)"
    else w.status = "needs runes + empower" end
  end
  advance()
  return true, "probe result recorded"
end

function R.onSketchDone()
  local step = ataxiaTemp.runeblade.running and current()
  if not step or step.kind ~= "sketch" then return false, "not sketching a rune" end
  advance()
  return true, "sketch finished"
end

function R.onEmpowerStart()
  local step = ataxiaTemp.runeblade.running and current()
  if not step or step.kind ~= "empower" then return false, "not empowering an item" end
  step.started = true
  return true, "empower start recorded"
end

function R.onEmpowerDone()
  local step = ataxiaTemp.runeblade.running and current()
  if not step or step.kind ~= "empower" then return false, "not empowering an item" end
  advance()
  return true, "empower end seen; verifying"
end

-- All items probed: plan sequential work (run mode) or report (list mode).
function R.plan()
  local s = ataxiaTemp.runeblade
  if not s.running then return false, "no runeblade job is running" end
  s.planned = true
  if s.mode == "list" then return R.finish("listed") end

  local todo, weaponTodo = {}, 0
  for _, id in ipairs(s.order) do
    if not s.weapons[id].done then
      todo[#todo + 1] = id
      if not s.weapons[id].armour then weaponTodo = weaponTodo + 1 end
    end
  end
  for _, id in ipairs(todo) do
    local armour = s.weapons[id].armour
    local runes = armour and { "gebo", "gebu" } or R.RUNES
    for _, rune in ipairs(runes) do
      s.steps[#s.steps + 1] = { kind = "sketch", rune = rune, on = id }
    end
    s.steps[#s.steps + 1] = { kind = "empower", id = id }
    s.steps[#s.steps + 1] = { kind = "probe", id = id, verify = true, armour = armour }
  end
  for _, a in ipairs(SHIELD_SKETCHES) do
    s.steps[#s.steps + 1] = { kind = "sketch", rune = a.rune, on = a.on }
  end

  R.echo(weaponTodo .. " of " .. s.weaponCount .. " weapons to empower: " .. (weaponTodo * #R.RUNES)
    .. " purple inks for weapons. Total EMPOWER mana including armour: " .. (#todo * R.config.mana)
    .. ". Then gebu/gebo on shield.")
  if s.armourId then
    R.echo("Armour " .. s.armourId .. ": " .. s.weapons[s.armourId].status
      .. ". Empowering armour will render it usable only by he who empowered it (us).")
  end
  -- Pause the system for the work, and only unpause later if we were the ones who paused it.
  if not ataxia.settings.paused then
    s.pausedByUs = true
    ataxiaToggle("off")
  end
  R.runStep()
end

--------------------------------------------------------------------------------
-- Public API
--------------------------------------------------------------------------------

local function begin(mode)
  if ataxiaTemp.runeblade.running then
    return R.echo("A runeblade job is already running. <white>remweap stop<reset> ends it.")
  end
  if mode == "run" and ataxiaBasher and ataxiaBasher.enabled then
    return R.echo("Turn the basher off first. EMPOWER must not be interrupted.")
  end
  ataxiaTemp.runeblade = { running = true, mode = mode, steps = { { kind = "inventory" } }, idx = 1, gen = 0,
              weapons = {}, order = {}, planned = false, triggers = {} }
  local job = ataxiaTemp.runeblade
  R.echo("Reading WEAPONLIST...")
  ataxia.weaponDetect.list(function(rows)
    if ataxiaTemp.runeblade ~= job or not job.running then return false, "stale WEAPONLIST callback" end
    if not rows then return R.finish("WEAPONLIST did not answer") end
    local s = ataxiaTemp.runeblade
    s.order = R.filterWeapons(rows)
    s.weaponCount = #s.order
    if #s.order == 0 then R.echo("No knight weapons found; checking worn armour and shield.") end
    for _, id in ipairs(s.order) do
      s.weapons[id] = { status = "not reached" }
      s.steps[#s.steps + 1] = { kind = "probe", id = id }
    end
    armTriggers()
    R.runStep()
  end)
end

function R.start() return begin("run") end
function R.list() return begin("list") end

function R.stop()
  if not ataxiaTemp.runeblade.running then return R.echo("No runeblade job is running.") end
  return R.finish("stopped by you")
end

function R.finish(reason)
  local s = ataxiaTemp.runeblade
  if not s.running then return false, "no runeblade job is running" end
  s.running = false
  s.gen = (s.gen or 0) + 1
  killStepTimers()
  killTriggers()
  if s.pausedByUs then
    s.pausedByUs = false
    ataxiaToggle("on")
  end
  R.echo("Finished: " .. reason .. ".")
  for _, id in ipairs(s.order or {}) do
    R.echo(string.format("%-20s", id) .. " " .. s.weapons[id].status)
  end
  if s.armourSkipped then R.echo("Armour skipped: " .. s.armourSkipped .. ".") end
  return true, reason
end
