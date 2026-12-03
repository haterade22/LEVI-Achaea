--[[mudlet
type: script
name: Sceptre Gems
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

-- SCEPTRE OF ENVIRONMENTS (v4.7.593): put the gems in with one command. `levi sceptre`.
--
-- User (2026-12-03), with 249 gems in the inventory: "That is a lot of gems to put in one by one, I would
-- like to automate this".
--
-- The game's rules (kb/items/environment-sceptre.md). An environment has three powers, at 1, 3 and 6 gems, and
-- none after that. So a seventh gem gives nothing, and a gem is worth 2 bound credits. An insert cannot be
-- undone, and it costs 2.0 s of balance (OURS, one reading). Thus:
--   * The plan is made from two fresh answers of the game, never from our memory: SCEPTRE INFO (how many each
--     environment has) and GMCP Char.Items.Inv (the gems we hold, with ids).
--   * Each environment gets at most what it needs for six. The rest stays in the inventory.
--   * One gem at a time, by its id. The game's insert line starts the next one.
--   * `levi sceptre` only shows. `insert` uses each gem for its own environment. `fill` does that too, and
--     then uses spare gems of other environments for what is still missing: it takes their attunement away
--     first (SCEPTRE UNATTUNE). No capture shows that answer, so the inventory must show an unattuned gem
--     before it goes in: an attuned one could go into its own, full environment.

ataxiaTemp = ataxiaTemp or {}
ataxiaSceptre = ataxiaSceptre or {}
local P = ataxiaSceptre

P.FULL = 6                                      -- gems for the third power
local AT = { [0] = 0, [1] = 1, [2] = 3, [3] = 6 } -- gems that a level stands for
local READ_FOR = 8        -- seconds to wait for both answers
local STEP_FOR = 6        -- seconds to wait for an insert line (the gem waits 2.0 s for balance)
local UNATTUNE_LOOK = 2   -- seconds after an UNATTUNE until we look at the inventory
local BALANCE = 2         -- seconds for one gem, for the estimate
local SAFE_HP = 90        -- below this percentage something hurts us

local function say(s) ataxiaEcho(s) end
local function link(text, code, tip) cechoLink("<cyan>[" .. text .. "]", code, tip, true) end
local function key(env) return (tostring(env):lower():gsub("^%s+", ""):gsub("%s+$", "")) end

-- The environment of a gem, "" for a gem with no attunement, nil for another item.
function ataxiaSceptre_env(name)
  if type(name) ~= "string" or not name:find("scintillating gem", 1, true) then return nil end
  return name:match("scintillating gem of the (.+)$") or ""
end

-- How many gems are in: level 2 with "2/3" is 3 + 2.
function ataxiaSceptre_count(level, progress)
  return math.min(P.FULL, (AT[tonumber(level)] or 0) + (tonumber(tostring(progress):match("^(%d+)/%d+$")) or 0))
end

-- info: { [env key] = { name =, level =, count = } } from a whole SCEPTRE INFO list.
-- items: the inventory, { id =, name = }.
-- An environment with gems in our hands and no row in the list has no gem in the sceptre.
function ataxiaSceptre_plan(info, items)
  local env, free = {}, {}
  local function at(name)
    local k = key(name)
    if not env[k] then env[k] = { name = name, count = 0, gems = {} } end
    return env[k]
  end
  for _, r in pairs(info) do at(r.name).count = r.count end
  for _, it in ipairs(items) do
    local e = ataxiaSceptre_env(it.name)
    if e == "" then free[#free + 1] = { id = tostring(it.id) }
    elseif e then table.insert(at(e).gems, tostring(it.id)) end
  end

  local plan = { rows = {}, insert = {}, fill = {}, held = #free, full = 0, missing = 0 }
  for _, r in pairs(env) do plan.rows[#plan.rows + 1] = r end
  table.sort(plan.rows, function(a, b) return key(a.name) < key(b.name) end)

  local spare, short = {}, {}
  for _, r in ipairs(plan.rows) do
    table.sort(r.gems, function(a, b) return tonumber(a) < tonumber(b) end)
    r.held = #r.gems
    r.take = math.min(r.held, P.FULL - r.count)
    r.spare = r.held - r.take
    r.to = r.count + r.take
    r.fill = 0
    plan.held = plan.held + r.held
    if r.count >= P.FULL then plan.full = plan.full + 1 end
    for i = 1, r.take do plan.insert[#plan.insert + 1] = { id = r.gems[i], env = r.name } end
    for i = r.take + 1, r.held do spare[#spare + 1] = { id = r.gems[i], from = r.name, many = r.spare } end
    -- The first gem of an environment must be attuned (HELP), so an empty one cannot be filled.
    if r.to >= 1 and r.to < P.FULL then short[#short + 1] = r end
    plan.missing = plan.missing + P.FULL - r.to
  end
  -- The environments that have the most spare gems give first.
  table.sort(spare, function(a, b)
    if a.many ~= b.many then return a.many > b.many end
    if a.from ~= b.from then return a.from < b.from end
    return tonumber(a.id) < tonumber(b.id)
  end)
  local pool = {}
  for _, g in ipairs(free) do pool[#pool + 1] = { id = g.id, free = true } end
  for _, g in ipairs(spare) do pool[#pool + 1] = { id = g.id, from = g.from } end
  -- The smallest gap first. Only as many as reach the next power: a gem that reaches none is worth its credits.
  table.sort(short, function(a, b)
    if a.to ~= b.to then return a.to > b.to end
    return key(a.name) < key(b.name)
  end)
  for _, r in ipairs(short) do
    for _, goal in ipairs({ P.FULL, 3 }) do
      local n = goal - r.to
      if n > 0 and n <= #pool then
        for _ = 1, n do
          local g = table.remove(pool, 1)
          g.env = r.name
          plan.fill[#plan.fill + 1] = g
        end
        r.fill = n
        break
      end
    end
  end
  plan.spare = #pool + #plan.fill
  plan.left = #pool
  return plan
end

-- ---------------------------------------------------------------------------------------------
-- Read: both answers of the game
-- ---------------------------------------------------------------------------------------------

local function job() return ataxiaTemp.sceptreJob end

local function drop(j)
  if j.timer then pcall(killTimer, j.timer); j.timer = nil end
  if j.more then pcall(killTrigger, j.more); j.more = nil end
  if ataxiaTemp.sceptreJob == j then ataxiaTemp.sceptreJob = nil end
end

local function askInventory()
  sendGMCP("Char.Items.Inv")
  send("\n", false) -- the game answers a GMCP request at the next input
end

-- done(plan). One job at a time.
local function read(done)
  local j = { phase = "read", info = {}, n = 0 }
  ataxiaTemp.sceptreJob = j
  j.done = done
  j.more = tempRegexTrigger([[^\[Type MORE if you wish]], function() send("MORE", false) end)
  j.timer = tempTimer(READ_FOR, function()
    j.timer = nil
    if job() ~= j then return end
    drop(j)
    if j.n == 0 then
      say("Sceptre: SCEPTRE INFO gave no list. Without a sceptre, make it first: SCEPTRE FORM <gem>, with the number of an attuned gem.")
    elseif not j.whole then
      say("Sceptre: the list of SCEPTRE INFO did not end, so nothing is planned. Try again.")
    else
      say("Sceptre: the game did not send the inventory, so nothing is planned. Try again.")
    end
  end)
  send("sceptre info", false)
  askInventory()
end

local function readDone(j)
  if not (j.whole and j.items) then return end
  drop(j)
  j.done(ataxiaSceptre_plan(j.info, j.items))
end

-- A row of SCEPTRE INFO (trigger 808, as the next one): "River   1   1/2", "Forest   3   n/a".
function ataxiaSceptre_row(name, level, progress)
  local j = job()
  if not j or j.phase ~= "read" or j.whole then return end
  if not j.info[key(name)] then j.n = j.n + 1 end
  j.info[key(name)] = { name = name, level = tonumber(level), count = ataxiaSceptre_count(level, progress) }
end

-- A row of dashes. The one after the rows ends the list.
function ataxiaSceptre_rule()
  local j = job()
  if not j or j.phase ~= "read" or j.whole or j.n == 0 then return end
  j.whole = true
  readDone(j)
end

-- ---------------------------------------------------------------------------------------------
-- Insert
-- ---------------------------------------------------------------------------------------------

-- Why we must not spend balance now, or nil.
local function danger()
  local ex = ataxia.mnemosyne and ataxia.mnemosyne.explore
  if ex and ex.on and not ex.pausedAtBoon then return "the explorer is on" end
  if ataxiaBasher and ataxiaBasher.enabled and ataxia.denizensHere and next(ataxia.denizensHere) then
    return "the basher is on and a denizen is here"
  end
  local hp = tonumber(ataxia.vitals and ataxia.vitals.hpp)
  if hp and hp < SAFE_HP then return "your health is below " .. SAFE_HP .. "%" end
end

local function stopped(j, why)
  drop(j)
  if j.waiting then send("clearqueue free", false) end
  say("Sceptre: stopped after " .. j.ok .. " of " .. #j.queue .. " gems: " .. why
    .. ". `levi sceptre` shows what is left; the same command goes on.")
end

local step

local function arm(j, seconds, fn)
  if j.timer then pcall(killTimer, j.timer) end
  j.timer = tempTimer(seconds, function()
    j.timer = nil
    if job() == j then fn() end
  end)
end

local function sendInsert(j, g)
  j.waiting = g
  -- The free queue waits for the balance that the last gem took.
  send("queue add free sceptre insert " .. g.id .. (g.free and (" " .. g.env:lower()) or ""), false)
  arm(j, STEP_FOR, function()
    if g.again then return stopped(j, "the game did not confirm gem" .. g.id .. " (" .. g.env .. ")") end
    g.again = true
    step()
  end)
end

local function sendUnattune(j, g)
  j.waiting = g
  g.asked = (g.asked or 0) + 1
  send("queue add free sceptre unattune " .. g.id, false)
  arm(j, UNATTUNE_LOOK, function()
    j.looking = true
    askInventory()
    arm(j, STEP_FOR, function() stopped(j, "the game did not send the inventory") end)
  end)
end

step = function()
  local j = job()
  if not j or j.phase ~= "run" then return end
  local g = j.queue[j.at]
  if not g then
    drop(j)
    say("Sceptre: " .. j.ok .. " gems are in. I ask the game for the new list.")
    return read(P.show)
  end
  local why = danger()
  if why then return stopped(j, why) end
  if g.from and not g.free then return sendUnattune(j, g) end
  return sendInsert(j, g)
end

-- "You insert a scintillating gem of the River into the sceptre, it snapping into place ..." (trigger 809).
function ataxiaSceptre_inserted(name)
  local j = job()
  local g = j and j.phase == "run" and j.waiting
  if not g then return end
  -- Another environment: a gem that you put in by hand. The name of an unattuned gem in this line is not known.
  if not g.free and key(ataxiaSceptre_env(name) or "") ~= key(g.env) then return end
  j.waiting = nil
  j.ok, j.at = j.ok + 1, j.at + 1
  local after = j.queue[j.at]
  if after and key(after.env) ~= key(g.env) or j.ok % 25 == 0 then
    say(string.format("Sceptre: %s done, %d of %d gems are in.", g.env, j.ok, #j.queue))
  end
  step()
end

-- After an UNATTUNE: the gem in our hands must show it. A gem with a new number counts too.
local function look(j, items)
  j.looking = nil
  local g = j.queue[j.at]
  local new
  for _, it in ipairs(items) do
    local id, env = tostring(it.id), ataxiaSceptre_env(it.name)
    if id == g.id then
      if not env or env == "" then g.free = true return step() end -- it has lost "of the <environment>"
      if g.asked < 2 then return step() end
      return stopped(j, "gem" .. id .. " is still attuned to " .. env)
    elseif env == "" and not j.known[id] then
      new = new or id
    end
  end
  if not new then return stopped(j, "gem" .. g.id .. " is gone and no unattuned gem came") end
  j.known[new] = true
  g.id, g.free = new, true
  step()
end

-- gmcp.Char.Items.List, while a job runs.
function ataxiaSceptre_onList()
  local j = job()
  local l = gmcp and gmcp.Char and gmcp.Char.Items and gmcp.Char.Items.List
  if not j or type(l) ~= "table" or l.location ~= "inv" or type(l.items) ~= "table" then return end
  if j.phase == "read" and not j.items then
    j.items = l.items
    readDone(j)
  elseif j.phase == "run" and j.looking then
    look(j, l.items)
  end
end

-- ---------------------------------------------------------------------------------------------
-- The command
-- ---------------------------------------------------------------------------------------------

local function minutes(n)
  local s = n * BALANCE
  return s < 90 and (s .. " seconds") or ("about " .. math.ceil(s / 60) .. " minutes")
end

local function run(queue, known)
  if #queue == 0 then return say("Sceptre: no gem to insert.") end
  ataxiaTemp.sceptreJob = { phase = "run", queue = queue, at = 1, ok = 0, known = known }
  say("Sceptre: " .. #queue .. " gems, " .. minutes(#queue) .. ". `levi sceptre stop` stops it.")
  step()
end

local function start(fill)
  read(function(plan)
    local queue, known = {}, {}
    for _, g in ipairs(plan.insert) do queue[#queue + 1] = g end
    if fill then for _, g in ipairs(plan.fill) do queue[#queue + 1] = g end end
    for _, g in ipairs(plan.fill) do if g.free then known[g.id] = true end end
    run(queue, known)
  end)
end

function P.show(plan)
  cecho(string.format("\n<gold>Sceptre: %d of %d environments have all three powers (6 gems). You hold %d gems.\n",
    plan.full, #plan.rows, plan.held))
  local head
  for _, r in ipairs(plan.rows) do
    if r.take > 0 or r.to < P.FULL or r.fill > 0 then
      if not head then
        head = true
        cecho("<grey>  Environment              In it  You hold  Insert  Then  Spare\n")
      end
      cecho(string.format("<%s>  %-24s %5d %9d %7d %5d %6d%s\n", r.to + r.fill >= P.FULL and "green" or "yellow",
        r.name, r.count, r.held, r.take, r.to, r.spare,
        r.fill > 0 and ("  <cyan>+" .. r.fill .. " spare gems of others = " .. (r.to + r.fill)) or ""))
    end
  end
  if #plan.insert > 0 then
    cecho("  ")
    link("insert " .. #plan.insert .. " gems", "ataxiaSceptre_command('insert')", "LEVI SCEPTRE INSERT")
    cecho("<grey> each into its own environment, " .. minutes(#plan.insert) .. "\n")
  end
  if #plan.fill > 0 then
    cecho("  ")
    link((#plan.insert > 0 and "insert them and " or "insert ") .. #plan.fill .. " spare gems",
      "ataxiaSceptre_command('fill')", "LEVI SCEPTRE FILL")
    cecho("<grey> the spare ones lose their attunement and fill what is short\n")
  end
  if #plan.insert + #plan.fill > 0 then
    cecho("<orange>  An insert cannot be undone. No environment gets more than six.\n")
  else
    cecho("<green>  Nothing to insert.\n")
  end
  if plan.left > 0 then
    cecho(string.format("<grey>  %d gems stay over. The sceptre has no use for them; HELP ENVIRONMENT SCEPTRE: 2 bound credits each (%d).\n",
      plan.left, plan.left * 2))
  end
end

-- `levi sceptre`, `levi sceptre insert`, `levi sceptre fill`, `levi sceptre stop`
function ataxiaSceptre_command(verb)
  verb = key(verb or "")
  local j = job()
  if verb == "stop" then
    if not j then return say("Sceptre: nothing runs.") end
    if j.phase == "run" then return stopped(j, "you stopped it") end
    drop(j)
    return say("Sceptre: stopped.")
  end
  if j then
    return say(j.phase == "run" and ("Sceptre: " .. j.ok .. " of " .. #j.queue .. " gems are in. `levi sceptre stop` stops it.")
      or "Sceptre: I wait for the game's lists.")
  end
  if verb == "" then return read(P.show) end
  if verb ~= "insert" and verb ~= "fill" then
    return say("LEVI SCEPTRE shows the plan. LEVI SCEPTRE INSERT, LEVI SCEPTRE FILL and LEVI SCEPTRE STOP do the work.")
  end
  local why = danger()
  if why then return say("Sceptre: not now, because " .. why .. ". Each gem takes your balance for 2 seconds.") end
  start(verb == "fill")
end

-- Reload-safe: one handler, and no job of the old code goes on.
if ataxiaTemp.sceptreJob then drop(ataxiaTemp.sceptreJob) end
if ataxiaTemp.sceptreHandler and killAnonymousEventHandler then
  pcall(killAnonymousEventHandler, ataxiaTemp.sceptreHandler)
end
ataxiaTemp.sceptreHandler = registerAnonymousEventHandler("gmcp.Char.Items.List",
  function() if ataxiaSceptre_onList then ataxiaSceptre_onList() end end)
