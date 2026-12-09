--[[mudlet
type: script
name: Queueing Related
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- Combat
- Offensive Things
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- ---------------------------------------------------------------------------
-- THE DECISION LOG, PvP (docs/plans/decision-log.md, Stage 4a). Every PvP key press and every
-- combatQueue() round is one `pvp` record: "pressed zz (class Magi, dispatcher
-- magi.offense.dispatch) -> sent <round>", or "nothing was sent and no reason was given" (the
-- send wrapper, misc_scripts/031, fills sent / dropped). The six attack aliases call these
-- three; combatQueue calls the local helpers below.
-- THE INVARIANT: none of this changes a return value, a send or a state of the round. Each
-- entry is nil-safe (the log may not be loaded or may be off) and runs in pcall.
-- ---------------------------------------------------------------------------
local pvpState = { key = nil, routed = false, route = nil, routeWhy = nil }

local function pvpClass()
	return (gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class) or "?"
end

local function pvpLive()
	return ataxiaWhy ~= nil and ataxiaWhy.live ~= nil and ataxiaWhy.live() == true
end

-- A key press: open the frame. `key` is the alias (zz, xx, cc, vv, sr, srr).
function ataxia_pvpPress(key)
	pvpState.key, pvpState.routed, pvpState.route = key, false, nil
	if not (ataxiaWhy and ataxiaWhy.open) then return end
	pcall(ataxiaWhy.open, "pvp", { press = key })
end

-- The alias chose a dispatcher for this class (`detail`: the mode it set, if any). The pick names the
-- dispatcher; ataxia_pvpEnd restates it with the outcome once the dispatcher has returned.
function ataxia_pvpRoute(dispatcher, detail)
	pvpState.routed = true
	if not pvpLive() then return end
	pcall(function()
		pvpState.route = dispatcher
		pvpState.routeWhy = string.format("pressed %s, class %s%s", tostring(pvpState.key or "?"), pvpClass(),
			detail and (", " .. detail) or "")
		ataxiaWhy.pick(dispatcher, "%s", pvpState.routeWhy)
	end)
end

-- The alias refused with a reason of its own (no route for this form, ...).
function ataxia_pvpRefuse(why)
	pvpState.routed = true
	pvpState.route = nil
	if not pvpLive() then return end
	pcall(function() ataxiaWhy.hold("%s", why) end)
end

-- The end of an alias, after the dispatcher returned. If no branch routed the press, say why nothing
-- will happen. If one did, the pick says what the send wrapper filled in: "-> sent <round>" or
-- "-> nothing was sent and no reason was given" (a dispatcher that returned in silence). A dispatcher
-- that has already chosen its own pick or hold (Stage 4b) is left alone.
function ataxia_pvpEnd(key)
	if pvpState.key ~= key or not pvpLive() then return end
	pcall(function()
		local w = ataxiaWhy.state and ataxiaWhy.state()
		local f = w and w.frames and w.frames.pvp
		if not f then return end
		if not pvpState.routed then
			local knight = ataxia and ataxia.vitals and ataxia.vitals.knight
			ataxiaWhy.hold("%s has no route for class %s%s", key, pvpClass(),
				knight and (" (knight " .. tostring(knight) .. ")") or "")
			return
		end
		local route = pvpState.route
		if not route or f.pick ~= route then return end
		local out
		if f.sent then
			out = "sent " .. string.sub(tostring(f.sent), 1, 160)
		elseif f.dropped then
			out = "dropped by " .. tostring(f.droppedBy)
		elseif f.hold then
			out = "held: " .. tostring(f.hold)
		else
			out = "nothing was sent and no reason was given"
			ataxiaWhy.hold("%s: the dispatcher %s returned and %s", key, route, out)
		end
		ataxiaWhy.pick(route, "%s -> %s", tostring(pvpState.routeWhy), out)
	end)
end

-- combatQueue(): a round with no frame open (a prompt, a timer, a rend key) opens its own `pvp` frame.
local function queueFrame()
	if not (ataxiaWhy and ataxiaWhy.live and ataxiaWhy.open and ataxiaWhy.on) then return end
	pcall(function()
		if ataxiaWhy.on() and not ataxiaWhy.live() then
			pvpState.key, pvpState.routed, pvpState.route = nil, false, nil
			ataxiaWhy.open("pvp", { press = "other" })
		end
	end)
end

-- One of combatQueue's own choices. A choice taken becomes the frame's pick when it has none, and
-- a `TAKEN:` skip when the alias already named the dispatcher (a frame has ONE pick).
local function queueWhy(name, taken, why, ...)
	if not pvpLive() then return end
	local args = { ... }
	local n = select("#", ...)
	pcall(function()
		if taken then
			local w = ataxiaWhy.state and ataxiaWhy.state()
			local f = w and w.frames and w.frames.pvp
			if f and not f.pick then ataxiaWhy.pick(name, why, unpack(args, 1, n)) return end
			ataxiaWhy.skip(name, "TAKEN: " .. why, unpack(args, 1, n))
		else
			ataxiaWhy.skip(name, why, unpack(args, 1, n))
		end
	end)
end

function combatQueue()
	local sp = ataxia.settings.separator
	queueFrame()

  local t = "g body"..sp.."g gold"..sp.."stand"..sp
  
  --Deliverance
  if tdeliverance == true then
    if partyrelay and not ataxia.afflictions.aeon then
      if ataxia_partyCallAllowed(target) then send("pt "..target.. ": Has Deliverance - DO NOT HIT - Need NEW Target") end
      if ataxia_partyCallAllowed(target) then send("pt "..target.. ": Has Deliverance - DO NOT HIT - Need NEW Target") end
    end
  queueWhy("deliverance", true, "the target has Deliverance: cq all, a new target is picked")
  send("cq all")
  ataxiaEcho("TARGET HAS DELIVERANCE - PICKING NEW TARGET")
  expandAlias("nt")
  end
  --Jester Bomb
  if havebomb == true then
    queueWhy("bomb", true, "a Jester bomb is held: cq all, put the bombs in the pack")
    send("cq all;put bomb in pack;put bomb in pack;put bomb in pack;put bomb in pack")
  end
  
  --Jester AEON Cheese \ OCCIE Wheel Cheese \ Sentinel Riftlock \ Pariah Voyria Kill
  --
  -- THROTTLED (v4.7.275). This branch fires once per DISPATCH, and each pass sends `cq all`,
  -- which clears our own attack queue. In the 2026-08-19 Grulk log `preventriftlock` stayed set
  -- (it only clears on a successful shield, and a lemming stripped every shield in ~2s), so we
  -- re-shielded and re-cleared repeatedly: six balances spent to block our own offense.
  --
  -- The throttle matters more since v4.7.275 added blademaster.retryTick, which dispatches on
  -- the PROMPT rather than only on a keypress -- without it, an un-clearable cheese flag would
  -- send `cq all` several times a second and offense could never resume.
  if jestercheese == true or myaeon == true or preventriftlock == true or stoplatency == true then
    ataxiaTemp = ataxiaTemp or {}
    local now = (getEpoch and getEpoch()) or os.time()
    -- A due lock-breaker goes first (the user, 2026-11-09), and `cq all` would clear a held one.
    -- The throttle is tested first and is not stamped, so the shield goes on a later dispatch.
    if (not ataxiaTemp.cheeseAt or (now - ataxiaTemp.cheeseAt) >= 4) and not ataxia_shieldWaitsForLockBreak() then
      ataxiaTemp.cheeseAt = now
      queueWhy("cheese", true, "a cheese flag is up (jester %s, aeon %s, riftlock %s, latency %s): cq all, then the shield",
        tostring(jestercheese == true), tostring(myaeon == true), tostring(preventriftlock == true), tostring(stoplatency == true))
      ataxiaEcho("CLASS CHEESE INCOMMING")
      if gmcp.Char.Status.class == "Magi" then
        send("cq all;cast reflection at me")
      elseif (ataxiaBasher_tattoosDead and ataxiaBasher_tattoosDead()) then
        send("cq all") -- v4.7.333: the shield tattoo is inert under Rimewrought
      else
        send("cq all;touch shield")
      end
    elseif pvpLive() then
      if ataxiaTemp.cheeseAt and (now - ataxiaTemp.cheeseAt) < 4 then
        queueWhy("cheese", false, "a cheese flag is up but the shield went %d s ago (one per 4 s)", now - ataxiaTemp.cheeseAt)
      else
        queueWhy("cheese", false, "a cheese flag is up but a due lock-breaker goes first")
      end
    end
  end
 if gmcp.Char.Status.class == "Psion" then 
 if affed("asthma") and (affed("slickness") or affed("bloodfire")) and affed("anorexia") and affed("paralysis") and affed("impatience") or affed("sandfever") then
  queueWhy("psiTree", true, "the Psion lock shows: cq all, then touch tree")
  send((ataxiaBasher_tattoosDead and ataxiaBasher_tattoosDead()) and "cq all" or "cq all;psi manipulate touch tree") -- tattoo inert: v4.7.333
 end
 end
   
   
   
	if ataxia.settings and ataxia.settings.use and ataxia.settings.use.parry and ataxia.parry ~= "manual" then
		if ataxia.parrying.shouldparry ~= ataxia.parrying.limb then
			queueWhy("parry", true, "parry %s (the parried limb is %s)", tostring(ataxia.parrying.shouldparry), tostring(ataxia.parrying.limb))
			t = t.." " ..sp.." parry " ..ataxia.parrying.shouldparry..sp
		else
			queueWhy("parry", false, "already parrying %s", tostring(ataxia.parrying.limb))
		end
	elseif pvpLive() and ataxia.settings and ataxia.settings.use and ataxia.settings.use.parry then
		queueWhy("parry", false, "parry is on manual")
	end

	-- A nil dir_left passes every test below and throws at the concatenation, and the round is lost.
	-- With no direction there is no chase piece: the round goes out without one.
	if tChaseTimer and not targetIshere and not dir_left then
		queueWhy("chase", false, "the target left but dir_left is unknown: no chase step")
	end
	if tChaseTimer and not targetIshere and dir_left then
		queueWhy("chase", true, "the target left (%s): the round carries the chase step", tostring(dir_left))
      if dir_left ~= "fly" and dir_left ~= "ether" and dir_left ~= "forcefly" then
			t = t..dir_left..sp
		elseif dir_left == "forcefly" and not affed("tension") then
			t = t.."land"..sp
		elseif dir_left == "fly" then
			if ataxia_isClass("Alchemist") then
				-- The separator: the Alchemist group round (class_things/006) appends its queue line after this.
				t = t.."educe lead "..target..sp
			elseif ataxia_isClass("Psion") then
				t = t.."weave prepare disruption"..sp.."weave launch "..target..sp
       
			else
				t = t.."touch tentacle "..target..sp
			end
		end
	end

	return t
end

function depthswalkerQueue()
	local sp = ataxia.settings.separator
	local t = "stand"..sp

	if ataxia.settings and ataxia.settings.use and ataxia.settings.use.parry and ataxia.parry ~= "manual" then
		if ataxia.parrying.shouldparry ~= ataxia.parrying.limb then
			t = t.."parry "..ataxia.parrying.shouldparry..sp
		end
	end

	-- As in combatQueue: a nil dir_left has no chase piece, and the round still goes out.
	if tChaseTimer and not targetIshere and dir_left then
		if dir_left ~= "fly" and dir_left ~= "ether" and dir_left ~= "forcefly" then
			t = t..dir_left..sp
		elseif dir_left == "forcefly" and not affed("tension") then
			t = t.."land"..sp
		elseif dir_left == "fly" and ataxiaTables.depthswalker.wordBal and haveWord("heila") then
			t = t.."intone heila"..sp
		else
			t = t.."touch tentacle "..target..sp
		end
	end
	
	if haveAff("shield") or attuningPerson then
		t = t.."wield shield dagger"..sp
		attuningPerson = nil
	else
		t = t.."wield shield scythe"..sp.."wipe scythe"..sp
	end
	return t
end

function resetNeededAffs()
	tarNeeds = {}
	table.insert(tarNeeds, "paralysis")
	table.insert(tarNeeds, "impatience")
	table.insert(tarNeeds, getLockingAffliction())
	table.insert(tarNeeds, "asthma")
	table.insert(tarNeeds, "vertigo")
	table.insert(tarNeeds, "dizziness")
	table.insert(tarNeeds, "anorexia")
	table.insert(tarNeeds, "slickness")
end

function predictBal(bal, time)
  balTime = balTime or {}
  balTime[bal] = getEpoch() + time
end

function getPredictBal(bal)
  return balTime[bal] or getEpoch() + 0.01
end

-- ---------------------------------------------------------------------------------------------
-- ROUND DELIVERY BY SERVER ALIAS. Off by default and Monk only. One group fight so far (2026-11-03).
-- `aconfig rounds alias|raw` sets it. Plan: step 3 of the 2026-11-01 timing plan.
--
-- THE PROBLEM. Mudlet's command separator is `;`, so send("queue addclear free a;b;c") is split on
-- our side. Only `a` is queued. `b` and `c` go out raw, and the game's auto-queue re-adds them if it
-- refuses them. Measured in our logs: setup ran before the attack in 8 of 71 flushes, and a superseded
-- attack fired in 15% (Monk) and 33% (Infernal) of queue-run attacks (kb/mechanics/balance-and-queueing.md).
--
-- THE FIX. One server alias: `setalias lvfree a/b/c`, then `queue addclear free lvfree`. The queue
-- stores the NAME and the game reads the body when the entry fires, so a rewrite after queueing
-- changes what runs. The first of three commands ran first, and all their replies came before one
-- prompt (kb/raw/live/probes_2026-11-01.txt). The other two gave the same refusal, so their order
-- cannot be seen.
--
-- The send wrapper (misc_scripts/031) calls ataxia_roundDeliver for every line, after the trait
-- filter, so ASSESS never reaches an alias without its trait. Every offence goes through one place,
-- and with the flag off the line leaves unchanged.
-- ---------------------------------------------------------------------------------------------

-- The classes the flag can reach. The plan's order: Shikudo first, then the others one at a time.
local ROUND_CLASSES = { monk = true }

-- The named queue types (HELP 4.6.1). A custom type such as eb!p!w!t passes through: `!` cannot be
-- in an alias name. "lvfreestand" is the longest name, 11 of the game's 12 characters. The gag
-- trigger 800 lists the same names.
ataxia_ROUND_TYPES = { eq = true, bal = true, eqbal = true, class = true, free = true, freestand = true, full = true }

-- A cautious cap, below the longest alias text in our logs: 142 characters
-- (2026-10-11_shikudo-vs-runewarden-snb_attacker.txt rows 1319, 1364, 1400). The 250-character probe
-- is still open, so a longer round stays on the raw path.
local ROUND_MAX_TEXT = 138

-- A command that ends in one of these moves us. The round shim leaves such a chain alone: it was
-- scoped to offence rounds (v4.7.470), and the movers own their delivery. Since v4.7.515 they send
-- it as their own alias, `lvmove`, through ataxia_queueChain below. A target named "N" also passes
-- through, which only costs that round the old delivery.
local ROUND_MOVES = {}
for _, d in ipairs({ "n", "e", "s", "w", "ne", "nw", "se", "sw", "u", "d", "in", "out", "north", "east", "south",
  "west", "northeast", "northwest", "southeast", "southwest", "up", "down" }) do
  ROUND_MOVES[d] = true
end

-- A chain with one of these stays raw, so the press sends what it sends with the flag off.
--   touch shield, curseward, reject: the next attack press rewrites the alias, and the game reads the
--     alias when it fires, so a key in that slot would run only if recovery came before that press.
--     Raw, it goes at once or the auto-queue holds it, and an attack press cannot remove it.
--     `reject` is the first word only: `reject <name>`.
--   mind blackout: it must run before the combo it hides, and that combo goes by `queue add`, raw
--     (shikudo/011). With the blackout in an alias the two wait in different queues, so the combo
--     could run first, unhidden.
local ROUND_RAW = { ["touch shield"] = true, curseward = true, reject = true, ["mind blackout"] = true }

-- RETARDATION. "You move sluggishly into action." prints once per command, and only the LAST command
-- of the LAST run happens, about 1.05 s later. A new run replaces the waiting one and starts the delay
-- again (group fight 2026-11-03, 081009_Froedine: runs at rows 2059, 2087, 2099 gave one combo at 2113,
-- 1.03 s after the last). That is 7 of 8 runs, an inference from rows and no HELP file. So a slowed
-- round is ONE command, and a press inside this gap sends nothing. It is 1.05 s plus a send's 0.13 s.
local ROUND_SLOW_GAP = 1.2

-- The commands of a chain that a slowed round skips: they prepare nothing the attack needs.
local ROUND_SLOW_SKIP = { g = true, get = true, parry = true, assess = true, contemplate = true }

-- A held attack that names the target has run by now, because recovery is generally 2-5 s (HELP 4.6).
local ROUND_HELD_SECS = 6

-- Is a slowed round in force? ataxia is saved, so a restart can bring ataxia.retardation back with no
-- timer left to clear it. retardationOn (misc_scripts/004) always starts that timer.
local function roundSlowed()
  return ataxia.retardation and retardDropDetectionTimer ~= nil
end

-- The one command a slowed round sends, in the order the round needs them: stand if prone, the staff
-- if GMCP says it is not in hand, the transition, and then the attack. A combo that goes before its
-- transition is refused: the runs at rows 2152, 2736 and 2765 of that log. The second value is true when the
-- command is the round's attack, so the run line may count the round as run.
local function roundSlowPick(pieces)
  local prone = ataxia.afflictions and ataxia.afflictions.prone
  local inHand = ataxiaTemp.wieldedItems
  local form, attack
  for _, piece in ipairs(pieces) do
    local low = piece:lower()
    local word = low:match("^%S+")
    if low == "stand" then
      if prone then return piece, false end
    elseif word == "wield" then
      local id = low:match("(%d+)$")
      if id and inHand and not inHand[id] then return piece, false end
    elseif word == "transition" then
      form = form or piece
    elseif not ROUND_SLOW_SKIP[word] then
      attack = attack or piece
    end
  end
  if form then return form, false end
  return attack or pieces[#pieces], true
end

-- Transient, on ataxiaTemp. A restart or a login empties it, so the next round sets the alias again.
--   aliases[name] = { text = the alias body we last sent, raw = the chain as the offence built it, or
--                     nil when the alias holds less than that chain, queue = the queue type it went to }
--   queued[type]  = true while an alias of ours may still wait in that queue
--   slowAt        = when the last slowed round went out
--   heldAt        = when the game last held a command that names the target (ataxia_roundHeld)
local function roundState()
  ataxiaTemp = ataxiaTemp or {}
  local rs = ataxiaTemp.roundSend
  if not rs then
    rs = { aliases = {}, queued = {} }
    ataxiaTemp.roundSend = rs
  end
  return rs
end

-- "alias" when this round goes through the shim, else "raw". It never applies while the basher is
-- on: bashing is a later step of the plan, and `swarm.decorate` needs tests first.
function ataxia_roundMode()
  local flags = ataxia and ataxia.settings and ataxia.settings.roundDelivery
  if type(flags) ~= "table" then return "raw" end
  if ataxiaBasher and ataxiaBasher.enabled then return "raw" end
  local class = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  class = type(class) == "string" and class:lower() or ""
  if ROUND_CLASSES[class] and flags[class] == "alias" then return "alias" end
  return "raw"
end

-- The alias body and the queue it goes to, or nil to pass the line through unchanged.
--
-- ROUND ORDER. `stand` goes first and only once: a `free` entry has no upright condition, so it can
-- fire while we are prone, and the rest of the round needs us up. The rest keeps the offence's order,
-- so the offence still decides where its spender goes.
--
-- FREESTAND. A `freestand` entry cannot fire while we are prone, so a chain that stands us up would
-- wait for ever (HELP 4.6.1). That chain moves to `free`, the same conditions without the upright one.
-- `full` also needs class balance, and `free` would lose that, so its chain stays raw.
--
-- TOUCH TENTACLE ends the round. It spends equilibrium (2.14 s; 1.53 s even when the target is gone),
-- so the game refuses and HOLDS each command after it in the alias, and `queue addclear` cannot remove
-- those. They ran at the next recovery, after a target switch (081009_Froedine rows 428-433, 546-550).
-- The next press sends the attack. The chase lasts about 2.3 s (trigger 640), so a round cannot stay
-- on the tentacle for long.
--
-- The third value is true when the alias holds the whole round, or its attack alone. The run line then
-- counts the round as run. A tentacle or a transition is not the attack the offence planned.
local function roundPlan(qtype, payload)
  if not ataxia_ROUND_TYPES[qtype] or payload:find("[/%%{]") then return nil end
  -- A chain alias of ours (`queue addclear free lvmove`, below) is already one entry. A slowed
  -- round would otherwise put the alias NAME inside lvfree.
  if ataxia_CHAIN_ALIASES and ataxia_CHAIN_ALIASES[payload:lower():match("^%s*(%S+)%s*$") or ""] then return nil end
  local sep = ataxia.settings.separator
  if type(sep) == "string" and sep ~= "" and sep ~= ";" then
    payload = payload:gsub((sep:gsub("%p", "%%%0")), ";")
  end
  local pieces, stands, tentacleAt = {}, false, nil
  for piece in payload:gmatch("[^;]+") do
    piece = piece:match("^%s*(.-)%s*$")
    local low = piece:lower()
    if low == "stand" then
      stands = true
    elseif low ~= "" then
      if ROUND_MOVES[low:match("(%S+)$")] or ROUND_RAW[low] or ROUND_RAW[low:match("^%S+")] then return nil end
      pieces[#pieces + 1] = piece
      if not tentacleAt and low:find("^touch tentacle") then tentacleAt = #pieces end
    end
  end
  for i = #pieces, (tentacleAt or #pieces) + 1, -1 do pieces[i] = nil end
  if stands then table.insert(pieces, 1, "stand") end
  local slowed = roundSlowed()
  if #pieces < 2 and not tentacleAt and not slowed then return nil end
  if stands and qtype == "full" then return nil end
  local into = (stands and qtype == "freestand") and "free" or qtype
  local whole = not tentacleAt
  if slowed then
    local one, attack = roundSlowPick(pieces)
    pieces = { one }
    whole = whole and attack
  end
  local text = table.concat(pieces, "/")
  if #text > ROUND_MAX_TEXT then return nil end
  return text, into, whole
end

-- The send wrapper's hook. Returns the line to send. Anything it adds goes out first, so the alias
-- text is on the server before the queue line names it.
function ataxia_roundDeliver(cmd)
  if type(cmd) ~= "string" or ataxia_roundMode() ~= "alias" then return cmd end
  -- `free;stand;x` has no space after the type, so it does not match: Mudlet sends it as today.
  local verb, qtype, payload = cmd:match("^%s*[Qq][Uu][Ee][Uu][Ee]%s+(%a+)%s+([%w!]+)%s+(.+)$")
  verb = verb and verb:lower()
  if verb ~= "addclear" and verb ~= "addclearfull" then return cmd end
  qtype = qtype:lower()
  local rs = roundState()
  local text, into, whole = roundPlan(qtype, payload)

  -- A slowed round went out inside the gap: one more run would replace it and restart its delay.
  if text and roundSlowed() then
    local now = getEpoch()
    if rs.slowAt and now - rs.slowAt < ROUND_SLOW_GAP then return "" end
    rs.slowAt = now
  end

  -- This line replaces the round. ADDCLEAR clears only its own queue, so an alias waiting in another
  -- queue would still fire: clear it. ADDCLEARFULL wipes every queue itself.
  if verb == "addclearfull" then
    rs.queued = {}
  else
    for q in pairs(rs.queued) do
      if q ~= (into or qtype) then
        ataxia_rawSend("clearqueue " .. q, false)
        rs.queued[q] = nil
      end
    end
  end

  if not text then
    rs.queued[qtype] = nil -- the raw ADDCLEAR replaces any alias in its own queue
    return cmd
  end

  local name = "lv" .. into
  local a = rs.aliases[name]
  if not a then
    a = {}
    rs.aliases[name] = a
  end
  if a.text ~= text then
    ataxia_rawSend("setalias " .. name .. " " .. text, false)
    a.text = text
  end
  a.raw, a.queue = whole and payload or nil, into
  rs.queued[into] = true
  return "queue " .. verb .. " " .. into .. " " .. name
end

-- Observed automatic queues, independent of class and raw/alias round delivery.
-- HELP QUEUE: kb/inbox/snapshot.txt:1475-1504. The game owns these entries, not our dispatcher.
-- Keep duplicates: each run line removes ONE copy. Names survive a clear to warn about a run
-- already in flight (.tmp/bp/desitru.log:2646,2720,2852,2926). No guessed expiry time.
local function attackQueueState()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.attackQueue = ataxiaTemp.attackQueue or { entries = {}, names = {} }
  return ataxiaTemp.attackQueue
end

-- A reconnect or a new login invalidates observations of the old server queue.
-- Register here so the queue recorder owns its lifecycle, including script reloads.
local function resetAttackQueue()
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.attackQueue = nil
end
resetAttackQueue()
ataxiaTemp.attackQueueEvents = ataxiaTemp.attackQueueEvents or {}
for _, event in ipairs({ "sysConnectionEvent", "sysDisconnectionEvent", "logged in" }) do
  local handlers = ataxiaTemp.attackQueueEvents
  if handlers[event] and killAnonymousEventHandler then pcall(killAnonymousEventHandler, handlers[event]) end
  if registerAnonymousEventHandler then handlers[event] = registerAnonymousEventHandler(event, resetAttackQueue) end
end

local function rememberQueueName(state, name)
  if type(name) ~= "string" or not name:match("^%a+$") then return false, "not a player name" end
  state.names[name:lower()] = name:sub(1, 1):upper() .. name:sub(2):lower()
  return true, "player name remembered"
end

local function queueNames(state)
  rememberQueueName(state, target)
  local room = gmcp and gmcp.Room
  for _, p in pairs((room and room.Players) or {}) do
    if type(p) == "table" then rememberQueueName(state, p.name) end
  end
end

local function namesTarget(command, name)
  if type(command) ~= "string" or type(name) ~= "string" or not name:match("^%a+$") then
    return false, "no player name to compare"
  end
  return command:lower():find("%f[%w_]" .. name:lower() .. "%f[^%w_]") ~= nil, "whole-word name comparison"
end

local function queueText(text)
  return text:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
end

local function queueType(text)
  local q = queueText(text)
  return q == "class balance" and "class" or q
end

local function queueAlert(message)
  -- System queue lines are deleted by 006_GAG. Freeze the message before deferring it.
  local text = "<magenta>" .. message .. "<reset>"
  tempTimer(0, function()
    ataxiaEcho(text)
    if leviHighlight then leviHighlight("alert", message) end
  end)
end

-- Existing clean-up/001 calls this once per run line, before the other queue readers.
function ataxia_attackQueueRan(command, qtype)
  if type(command) ~= "string" then return false, "no queued command text" end
  qtype = qtype and queueType(qtype)
  local state = attackQueueState()
  queueNames(state)
  local normalized = queueText(command)
  local removed = false
  for i, entry in ipairs(state.entries) do
    if entry.command == normalized and (not qtype or entry.queue == qtype:lower()) then
      table.remove(state.entries, i)
      removed = true
      break
    end
  end
  -- Captured holds can run as free (kb/mechanics/balance-and-queueing.md:250-251).
  -- Prefer the exact queue above; otherwise remove only the first matching hold.
  if not removed and qtype and qtype:lower() == "free" then
    for i, entry in ipairs(state.entries) do
      if entry.command == normalized then table.remove(state.entries, i); removed = true; break end
    end
  end
  -- Command word is not a victim. Only whole argument words can name a player.
  local args = normalized:match("^%S+%s+(.+)$") or ""
  for word in args:gmatch("[%w_]+") do
    local name = state.names[word]
    if name and target ~= nil and word ~= tostring(target):lower() then
      queueAlert("queued attack on " .. name .. " ran; your target is " .. tostring(target))
      return true, "warned about an old-target queued command"
    end
  end
  return removed, removed and "removed one queued command" or "no matching observed queue entry"
end

-- Existing clean-up/001: a manual cq all must empty our record too. A free clear does
-- not empty the automatic balance queue. Keep names for the in-flight warning above.
function ataxia_attackQueueCleared(qtype)
  if type(qtype) ~= "string" then return false, "no cleared queue type" end
  local state = attackQueueState()
  qtype = queueType(qtype)
  for i = #state.entries, 1, -1 do
    if qtype == "all" or state.entries[i].queue == qtype then table.remove(state.entries, i) end
  end
  return true, "observed " .. qtype .. " queue clear"
end

-- Our own round alias (`queue addclear free lvfree`): the game answers "[System]: Added LVFREE to your free
-- queue.", and trigger 114 records that entry too. It counts by the text of the alias, not by its name
-- (Gemini review of v4.7.648, finding 1).
local function ourAlias(entry)
  local rs = ataxiaTemp and ataxiaTemp.roundSend
  return rs and rs.aliases and rs.aliases[entry.command] or nil
end

local function entryNames(entry, name)
  if namesTarget(entry.command, name) then return true end
  local alias = ourAlias(entry)
  return alias ~= nil and namesTarget(alias.text, name) or false
end

-- A shield we sent whose queue the game has not named yet: only while it is not up, and only for the
-- basher's own hold (001_Bashing_Functions.lua, ataxiaBasher_SHIELD_QUEUED_HOLD), as the basher reads it.
-- A stamp that nothing cleared must not block every clear for the rest of the session (finding 3).
local function shieldPending()
  if ataxia_proneShieldHolding and ataxia_proneShieldHolding() then return true end
  local qAt = tonumber(ataxiaTemp and ataxiaTemp.shieldQueuedAt)
  if not qAt or (ataxia.defences and ataxia.defences.shield) then return false end
  local age = getEpoch() - qAt
  return age >= 0 and age < (tonumber(ataxiaBasher_SHIELD_QUEUED_HOLD) or 3)
end

-- One name for one queue. Our round keys (`bal`, `eq`) and the game's words (`balance`, `equilibrium`)
-- differ; a queue we cannot name (`eqbal`, `class balance`, flags after `!`) is the same as every queue,
-- so it never lets a clear through (finding 2).
local QUEUE_NAMES = { b = "balance", bal = "balance", balance = "balance", e = "equilibrium",
  eq = "equilibrium", equilibrium = "equilibrium", free = "free", freestand = "free" }
local function sameQueue(a, b)
  local na, nb = QUEUE_NAMES[tostring(a)], QUEUE_NAMES[tostring(b)]
  if tostring(a):match("^free!") then na = "free" end
  if tostring(b):match("^free!") then nb = "free" end
  return not na or not nb or na == nb
end

local function clearOldAttacks(oldTarget, newTarget)
  local state = attackQueueState()
  rememberQueueName(state, oldTarget)
  rememberQueueName(state, newTarget)
  if tostring(oldTarget):lower() == tostring(newTarget):lower() then return "same", "target did not change" end
  local count, mixed = 0, false
  for _, entry in ipairs(state.entries) do
    if entryNames(entry, oldTarget) then count = count + 1 else mixed = true end
  end
  if shieldPending() then mixed = true end
  if count == 0 and not mixed then return "none", "no observed queued command names the old target" end
  -- A known manual round alias is another queue owner. Do not erase a cure or move there.
  local rs = ataxiaTemp.roundSend
  for q in pairs((rs and rs.queued) or {}) do
    local alias = rs.aliases["lv" .. q]
    if not alias or not namesTarget(alias.text, oldTarget) then mixed = true end
  end
  local bs = ataxiaTemp.bashSend
  if bs and bs.queued and not namesTarget(bs.body, oldTarget) then mixed = true end
  if mixed then
    queueAlert("target is " .. tostring(newTarget) .. ": " .. count .. " queued attacks on " .. tostring(oldTarget)
      .. "; queue kept because another entry may be an escape or cure")
    return "mixed", "another queue entry does not name the old target"
  end
  send("clearqueue all")
  state.entries = {}
  if rs then rs.queued, rs.heldAt, rs.slowAt = {}, nil, nil end
  queueAlert("target is " .. tostring(newTarget) .. ": cleared " .. count .. " queued attacks on " .. tostring(oldTarget))
  return "cleared", "all observed entries named the old target"
end

-- Triggers 001 and 007: reuse their held handler, including equilibrium cures so a
-- mixed queue is protected. No second trigger for the same automatic-queue line.
function ataxia_roundHeld(text, qtype)
  if type(text) ~= "string" then return false, "no held command text" end
  local state = attackQueueState()
  queueNames(state)
  local full = matches and matches[1] or ""
  qtype = qtype or full:match(" was added to your (.-) queue%.$") or "balance"
  qtype = queueType(qtype)
  state.entries[#state.entries + 1] = { command = queueText(text), queue = qtype }
  if ataxia_roundMode() ~= "alias" then return true, "recorded automatic queue entry in raw mode" end
  if type(target) == "string" and target ~= "" and text:lower():find(target:lower(), 1, true) then
    roundState().heldAt = getEpoch()
  end
  return true, "recorded automatic queue entry in alias mode"
end

-- switchTarget, for a new name. Our alias keeps the old name until the next press, and it fired at the
-- old target 52 ms and 1.35 s after a switch (081009_Froedine rows 550, 3838). `queue addclear` leaves
-- a held command alone, so only CLEARQUEUE ALL reaches one: 0 of 82 held commands in our logs ran after
-- `All queued commands cleared.` unless sent again. It also takes any other queued command, so it goes
-- only when a held command names the target. The clear can lose a race with a recovery already in flight.
function ataxia_roundTargetChanged(oldTarget, newTarget)
  if newTarget ~= nil then
    local action, reason = clearOldAttacks(oldTarget, newTarget)
    if action == "cleared" or action == "same" then return action == "cleared", reason end
    -- "mixed": the entry that may be an escape or a cure stays, but our own alias round still names the
    -- old target, so its queue is cleared, as before v4.7.648: only a queue where no seen entry is
    -- something else, and nothing while a shield is sent with its queue not yet known.
    local rs = ataxiaTemp and ataxiaTemp.roundSend
    if action == "mixed" and rs and ataxia_roundMode() == "alias" then
      if shieldPending() then return false, "mixed queue: a shield is on its way, nothing cleared" end
      local entries = (ataxiaTemp.attackQueue and ataxiaTemp.attackQueue.entries) or {}
      local cleared = {}
      for q in pairs(rs.queued) do
        local other = false
        for _, entry in ipairs(entries) do
          if sameQueue(entry.queue, q) and not entryNames(entry, oldTarget) then other = true end
        end
        if not other then ataxia_rawSend("clearqueue " .. q, false); cleared[#cleared + 1] = q end
      end
      if #cleared == 0 then
        return false, "mixed queue: every queue of our round holds another entry, nothing cleared"
      end
      -- Only what was cleared is forgotten: the round's hold times and the seen entries of those queues (finding 4).
      for _, q in ipairs(cleared) do
        rs.queued[q] = nil
        for i = #entries, 1, -1 do
          if sameQueue(entries[i].queue, q) and entryNames(entries[i], oldTarget) then table.remove(entries, i) end
        end
      end
      rs.heldAt, rs.slowAt = nil, nil
      return true, "mixed queue: cleared our round in " .. table.concat(cleared, ", ")
    end
  end
  local rs = ataxiaTemp and ataxiaTemp.roundSend
  if not rs or ataxia_roundMode() ~= "alias" then return false, "no alias round queue to clear" end
  -- The explicit target-switch path above uses the observed entries, never an old timestamp.
  -- Keep the no-argument legacy API, but protect mixed entries there as well.
  if newTarget == nil then
    local other = false
    local shieldHeld = ataxia_proneShieldHolding and ataxia_proneShieldHolding()
    for _, entry in ipairs((ataxiaTemp.attackQueue and ataxiaTemp.attackQueue.entries) or {}) do
      if not namesTarget(entry.command, target) and ((rs.heldAt and getEpoch() - rs.heldAt < ROUND_HELD_SECS)
        or rs.queued[entry.queue] or rs.queued[entry.queue:match("^%w+")]) then other = true end
    end
    if other or shieldHeld or shieldPending() then
      queueAlert("target is " .. tostring(target) .. ": queue kept because another entry may be an escape or cure")
      return false, "mixed queue protected on legacy target change"
    end
  end
  if newTarget == nil and rs.heldAt and getEpoch() - rs.heldAt < ROUND_HELD_SECS then
    ataxia_rawSend("clearqueue all", false)
    -- Past the send wrapper, so its drop of a queued standing shield's stamp (misc_scripts/031) is done here.
    if ataxiaTemp then ataxiaTemp.shieldQueuedAt = nil end
  else
    for q in pairs(rs.queued) do ataxia_rawSend("clearqueue " .. q, false) end
  end
  rs.queued, rs.heldAt, rs.slowAt = {}, nil, nil
  return true, "cleared the previous alias round"
end

-- We expect the game's run line to name the alias ("Running queued free command: LVFREE"), until the
-- first alias fight confirms it. This returns the chain as the offence built it, because the run-line
-- readers (queue_Scan, shikudo 007 and 011) match it against what they queued. Any other text comes
-- back unchanged.
--
-- It leaves rs.queued alone. A run line cannot say which press it answers: round B can replace round
-- A while A's run line is in flight, and B would then fire beside the next line to another queue. The
-- cost is one extra `clearqueue` when the queue type changes.
function ataxia_roundRan(ran)
  local rs = ataxiaTemp and ataxiaTemp.roundSend
  if not rs or type(ran) ~= "string" then return ran end
  local a = rs.aliases[ran:lower():match("^%s*(lv%a+)%s*$") or ""]
  return a and a.raw or ran
end

-- A queue line we sent names the alias. This returns the alias text, for the readers of sent lines
-- that look for a target or a word in them. Any other line comes back unchanged.
function ataxia_roundSentText(cmd)
  local rs = ataxiaTemp and ataxiaTemp.roundSend
  if not rs or type(cmd) ~= "string" then return cmd end
  local a = rs.aliases[cmd:lower():match("^%s*queue%s+%a+%s+[%w!]+%s+(lv%a+)%s*$") or ""]
  return a and a.text or cmd
end

-- `aconfig rounds [alias|raw]`. The setting is per class and saved. Leaving the alias path clears
-- what it queued, because a later raw ADDCLEAR replaces only its own queue.
function ataxia_roundCommand(arg)
  local class = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  class = type(class) == "string" and class:lower() or ""
  if arg == "alias" and not ROUND_CLASSES[class] then
    ataxiaEcho("Round aliases are for Monk only in this step, so <white>" .. class
      .. "<NavajoWhite> stays raw.")
    return
  end
  if arg == "alias" or arg == "raw" then
    ataxia.settings.roundDelivery = ataxia.settings.roundDelivery or {}
    ataxia.settings.roundDelivery[class] = arg
    if arg == "raw" then
      local rs = roundState()
      for q in pairs(rs.queued) do ataxia_rawSend("clearqueue " .. q, false) end
      rs.queued = {}
    else
      -- 007 and 011 count a round at the press only until a run line has matched. The wording on this
      -- path is not yet seen, so a match from a raw round must not end that count here: a wording we
      -- cannot read would stop the MIND cap with no alert.
      if shikudoLock and shikudoLock.state then shikudoLock.state.runLine = nil end
      if ataxiaTemp and ataxiaTemp.shikTele then ataxiaTemp.shikTele.runLine = nil end
    end
    ataxia_saveSettings(false)
  end
  local flags = ataxia.settings.roundDelivery
  local chosen = type(flags) == "table" and flags[class] or "raw"
  ataxiaEcho("Round delivery: " .. (chosen == "alias" and "<green>alias" or "<white>raw") .. "<NavajoWhite>"
    .. (chosen == "alias" and ataxia_roundMode() == "raw" and " (raw while the basher is on)" or "")
    .. ". Change it: <white>aconfig rounds alias|raw<NavajoWhite>. Alias has one group fight behind it so far.")
end

-- ---------------------------------------------------------------------------------------------
-- A CHAIN AS ONE QUEUE ENTRY, BY SERVER ALIAS (v4.7.515). For movement: the swarm's escapes, the
-- explorer's steps, the mount re-sends.
--
-- Mudlet splits `;`, so send("queue addclear free stand;leap ne") queued only `stand`, and `leap ne`
-- went out raw at once. Off balance or equilibrium the game refused it ("You must regain balance
-- first.", gagged by 006 and clean-up/002) and its auto-queue held it on the balance queue, which does
-- not wait for a stun, and which `cq all` empties. The malagma death (2026-11-24, v4.7.513): three
-- `stand;leap ne` sends in 8.7 s, and no game line answered any of them on screen. The frost elemental
-- capture shows the raw step refused: "(MNEM): [explore] room clear -> moving s." then "You are
-- recovering equilibrium and cannot move yet." (kb/raw/live/mnemosyne-frost-elemental-laststand_
-- 2026-11-11.txt rows 124-125).
--
-- So the chain goes into an alias, `setalias lvmove stand/leap ne`, and the queue gets the alias NAME,
-- `queue addclear free lvmove`. The game reads the body when the entry fires (the round shim above,
-- kb/mechanics/balance-and-queueing.md), so the whole move waits for what `free` waits for: balance,
-- equilibrium, not bound, not paralysed, not stunned. `stand` stays inside, so a prone escape works.
--
-- The alias is set on every call, not only when its text changed: a move is rare, and a body the
-- server never took (a dropped link) must not be trusted. The game echoes each set
-- (`Alias "lvmove" will now execute: ...`); trigger 800 gags it.
--
-- The names. At most 12 characters (HELP ALIASES), and none of the round shim's `lv<type>` names.
ataxia_CHAIN_ALIASES = { lvmove = true }

-- Split a chain into its commands: a table as given, or a string on `;` and the player's separator.
local function chainPieces(cmds)
  local out = {}
  if type(cmds) == "table" then
    for _, c in ipairs(cmds) do
      if type(c) == "string" then
        c = c:match("^%s*(.-)%s*$")
        if c ~= "" then out[#out + 1] = c end
      end
    end
    return out
  end
  if type(cmds) ~= "string" then return out end
  local sep = ataxia and ataxia.settings and ataxia.settings.separator
  if type(sep) == "string" and sep ~= "" and sep ~= ";" then
    cmds = cmds:gsub((sep:gsub("%p", "%%%0")), ";")
  end
  for c in cmds:gmatch("[^;]+") do
    c = c:match("^%s*(.-)%s*$")
    if c ~= "" then out[#out + 1] = c end
  end
  return out
end

-- Set alias `name` to the chain. Returns the alias text, or nil and the reason it cannot be one:
-- `/` would split a command inside the alias, and `%`, `{` are the game's own alias syntax.
function ataxia_setChainAlias(name, cmds)
  if type(name) ~= "string" or not ataxia_CHAIN_ALIASES[name] then return nil, "not a chain alias name" end
  local pieces = chainPieces(cmds)
  if #pieces == 0 then return nil, "no commands" end
  for _, p in ipairs(pieces) do
    if p:find("[/%%{]") then return nil, "a command holds / % or {" end
  end
  local text = table.concat(pieces, "/")
  if #text > ROUND_MAX_TEXT then return nil, "longer than " .. ROUND_MAX_TEXT .. " characters" end
  send("setalias " .. name .. " " .. text)
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp.chainAlias = ataxiaTemp.chainAlias or {}
  ataxiaTemp.chainAlias[name] = { text = text, at = getEpoch() }
  return text
end

-- Queue the chain as ONE entry: `setalias <name> a/b/c`, then `queue addclear <qtype> <name>`.
-- Returns true. When the chain cannot be an alias it goes out the old way, raw, and this returns
-- false and the reason, so the caller can say so.
function ataxia_queueChain(qtype, name, cmds)
  qtype = type(qtype) == "string" and qtype:lower() or "free"
  local text, why = ataxia_setChainAlias(name, cmds)
  if text then
    send("queue addclear " .. qtype .. " " .. name)
    return true
  end
  local pieces = chainPieces(cmds)
  if #pieces == 0 then return false, why end
  local sep = (ataxia and ataxia.settings and ataxia.settings.separator) or ";"
  send("queue addclear " .. qtype .. " " .. table.concat(pieces, sep))
  return false, why
end

-- ---------------------------------------------------------------------------------------------
-- THE PRONE SHIELD HOLD (v4.7.524). Prone, ataxiaBasher_queueShield (basher/001) leaves two entries in
-- the server queue: `queue addclear freestand touch shield`, held until we stand, and `queue prepend
-- eqbal stand`. A `queue addclearfull` round removes BOTH; a `queue addclear freestand` round removes the
-- shield and a `queue addclear eqbal` round the stand (HELP 4.6.1, kb/raw/help/4.6.1_queueing.txt). The
-- basher, the PvP offences and the self limb counter's auto-shield (which fires in PvP too) all press
-- such rounds, so the next press deleted the shield and it never rose (.claude/AGENTS.md, "Anything
-- queued that is NOT an attack must hold the dispatcher").
--
-- THE CHOKEPOINT is the send wrapper (misc_scripts/031): every line goes through it, so one gate covers
-- the basher's rounds and every offence that sends its own queue line. While the hold runs, it drops a
-- line that would clear one of the two entries, and says why (throttled). It lets through: our own two
-- entries, a move (leaving outranks the shield, and the move ends the hold), `cq all` / `clearqueue`
-- (the flee, Maran and escape paths send those on purpose), `queue addclear free ...` (a different
-- queue) and every line that is not a queue line (curing is SSC, not the queue).
--
-- THE BOUND, 9 s (BASE and OURS). The hold must outlast what it guards (.claude/AGENTS.md, "A retry window
-- must outlast the action it guards"). The stand waits for balance AND equilibrium (the eqbal queue): a
-- full balance is 4.00 s for 70 abilities and 5.00 s for 15 more (BASE, kb/classes/abilities.json; 5 s
-- is the longest common one). The shield then needs equilibrium; when the shield we re-send was just
-- stripped, that is a full shield equilibrium of our own, 3.40 s (OURS, kb/mechanics/balance-and-queueing.md,
-- "Our equilibrium readings"). Taken one after the other: 5.0 + 3.4 = 8.4 s, so 9 s. A line read after
-- the bound ends the hold, so a lost shield costs at most 9 s of rounds.
--
-- THE ENDS, each with a reason: the shield formed (trigger 022, "You touch the tattoo and a nearly
-- invisible magical shield forms around you.", or `ataxia.defences.shield`), prone on a bad leg (the
-- stand is refused: ataxiaBasher_proneNoShield), the bound, a move that replaced the queue, or a manual
-- `lua ataxia_proneShieldHoldEnd("manual")`. State lives on ataxiaTemp (saved tables never hold it).
ataxia_PRONE_SHIELD_HOLD_SECS = 9
ataxia_PRONE_SHIELD_UP_GRACE = 1.5 -- seconds standing with no shield before the hold ends
local PRONE_HOLD_SAY_GAP = 2 -- seconds between two "round held" lines

local function proneHoldNow() return (getEpoch and getEpoch()) or os.time() end

-- After the trigger pass (2026-12-04): the hold can end inside a trigger that deletes its own line
-- (348, "already concentrating", asks ataxia_proneShieldHolding through ataxiaBasher_queueOwnedWhy), and an
-- echo in that pass is deleted with the line (.claude/AGENTS.md, the "echo in a deleted line's pass").
local function proneHoldSay(text)
  if not ataxiaEcho then return end
  if tempTimer then
    tempTimer(0, function() ataxiaEcho(text) end)
  else
    ataxiaEcho(text)
  end
end

-- Start (or keep) the hold. A hold already running keeps its start, so repeated shield sends (the last
-- stand re-sends every few seconds) cannot stretch it past the bound.
function ataxia_proneShieldHoldStart(why)
  ataxiaTemp = ataxiaTemp or {}
  local h = ataxiaTemp.proneShieldHold
  local now = proneHoldNow()
  if h and now - h.at < ataxia_PRONE_SHIELD_HOLD_SECS then return false end
  ataxiaTemp.proneShieldHold = { at = now, saidAt = nil }
  proneHoldSay("SHIELD HOLD: " .. tostring(why or "prone: a stand is queued ahead of the shield")
    .. "; attack rounds wait up to " .. ataxia_PRONE_SHIELD_HOLD_SECS .. " s, so none clears it.")
  return true
end

-- End the hold, with its reason. Guarded both ways: ending a hold that is not running is silent
-- (.claude/AGENTS.md, "A guarded start with an unguarded stop is not a pair").
function ataxia_proneShieldHoldEnd(why)
  local h = ataxiaTemp and ataxiaTemp.proneShieldHold
  if not h then return false end
  ataxiaTemp.proneShieldHold = nil
  proneHoldSay("SHIELD HOLD ends: " .. tostring(why or "stopped") .. ".")
  return true
end

-- Is the hold running? Checks each end that can be read here, so a deadline needs no timer.
function ataxia_proneShieldHolding()
  local h = ataxiaTemp and ataxiaTemp.proneShieldHold
  if not h then return false end
  if ataxia and ataxia.defences and ataxia.defences.shield then
    ataxia_proneShieldHoldEnd("the shield is up")
    return false
  end
  local bad = ataxiaBasher_proneNoShield and ataxiaBasher_proneNoShield()
  if bad then
    ataxia_proneShieldHoldEnd(bad)
    return false
  end
  local now = proneHoldNow()
  -- Up again with no shield: the held freestand entry runs on the tick we stand (OURS, live probe,
  -- kb/raw/live/shield-touch-prone_2026-11-24.txt), so a shield still missing 1.5 s after the stand means
  -- its entry is gone (a `cq all`, a refusal). Holding the rounds longer only costs attacks.
  local prone = ataxia and ataxia.afflictions and ataxia.afflictions.prone
  if type(prone) == "number" then prone = prone > 0 end
  if prone then
    h.upAt = nil
  elseif not h.upAt then
    h.upAt = now
  elseif now - h.upAt >= ataxia_PRONE_SHIELD_UP_GRACE then
    ataxia_proneShieldHoldEnd("standing, and no shield " .. ataxia_PRONE_SHIELD_UP_GRACE .. " s after the stand")
    return false
  end
  local age = now - h.at
  if age >= ataxia_PRONE_SHIELD_HOLD_SECS then
    ataxia_proneShieldHoldEnd(ataxia_PRONE_SHIELD_HOLD_SECS .. " s passed without the shield")
    return false
  end
  return true, ataxia_PRONE_SHIELD_HOLD_SECS - age
end

-- One throttled line for a held round. `what` names the round.
function ataxia_proneShieldHeldSay(what)
  local h = ataxiaTemp and ataxiaTemp.proneShieldHold
  if not h then return end
  local now = proneHoldNow()
  if h.saidAt and now - h.saidAt < PRONE_HOLD_SAY_GAP then return end
  h.saidAt = now
  proneHoldSay(string.format("SHIELD HOLD: %s held, the queued stand and shield wait (%.1f s left).",
    tostring(what or "an attack round"), ataxia_PRONE_SHIELD_HOLD_SECS - (now - h.at)))
end

-- The queues whose ADDCLEAR removes one of our two entries.
local PRONE_HOLD_CLEARS = { freestand = true, eqbal = true }
-- A first word that moves us, beside a last word that is a direction (ROUND_MOVES above).
local PRONE_HOLD_MOVERS = { leap = true, mountjump = true, tumble = true, jump = true, climb = true, swim = true }

local function proneHoldIsMove(payload)
  local low = payload:lower()
  if ataxia_CHAIN_ALIASES and ataxia_CHAIN_ALIASES[low:match("^%s*(%S+)%s*$") or ""] then return true end
  local sep = ataxia and ataxia.settings and ataxia.settings.separator
  if type(sep) == "string" and sep ~= "" and sep ~= ";" then low = low:gsub((sep:gsub("%p", "%%%0")), ";") end
  for piece in low:gmatch("[^;]+") do
    local first, last = piece:match("^%s*(%S+)"), piece:match("(%S+)%s*$")
    if (first and PRONE_HOLD_MOVERS[first]) or (last and ROUND_MOVES[last]) then return true end
  end
  return false
end

-- The send wrapper's hook (misc_scripts/031). Returns the line to send, or "" for a held one.
function ataxia_proneShieldFilter(cmd)
  if type(cmd) ~= "string" or not (ataxiaTemp and ataxiaTemp.proneShieldHold) then return cmd end
  local verb, qtype, payload = cmd:match("^%s*[Qq][Uu][Ee][Uu][Ee]%s+(%a+)%s+([%w!]+)%s+(.+)$")
  if not verb then return cmd end
  verb, qtype = verb:lower(), qtype:lower()
  -- The bash alias's queue line (`queue add free lvbash`, below): a `free` entry runs while we are prone,
  -- and its attack would take the balance the queued stand needs. It clears nothing, so it is held, not
  -- treated as a clear. A move ends the hold as below; `lvbash` is not a move (not in ataxia_CHAIN_ALIASES).
  if verb == "add" and payload:lower():match("^%s*" .. ataxiaBasher_BASH_ALIAS .. "%s*$") then
    if not ataxia_proneShieldHolding() then return cmd end
    if proneHoldIsMove(payload) then
      ataxia_proneShieldHoldEnd("a move replaced the queue (leaving outranks the shield)")
      return cmd
    end
    ataxia_proneShieldHeldSay("the bash alias's `queue add`")
    return ""
  end
  if not (verb == "addclearfull" or (verb == "addclear" and PRONE_HOLD_CLEARS[qtype])) then return cmd end
  local body = payload:lower():match("^%s*(.-)%s*$")
  if body == "touch shield" or body == "stand" then return cmd end -- our own two entries
  if not ataxia_proneShieldHolding() then return cmd end
  if proneHoldIsMove(payload) then
    ataxia_proneShieldHoldEnd("a move replaced the queue (leaving outranks the shield)")
    return cmd
  end
  ataxia_proneShieldHeldSay("`queue " .. verb .. " " .. qtype .. "`")
  return ""
end

-- ---------------------------------------------------------------------------------------------
-- THE BASH ROUND AS ONE SERVER ALIAS (stage A, 2026-12-07; docs/plans/alias-bash-round.md). OFF by
-- default: `ataxia.settings.bashDelivery[<class>]` is nil (raw) until `aconfig bashround alias`.
--
-- THE PROBLEM. The basher rebuilds its round up to every 0.3 s and sent `queue addclearfull freestand
-- stand;<round>` (basher/001). Mudlet splits the `;`: only `stand` was queued, the round went raw (the
-- round shim above; CONFLICTS #53). On that path 15.8% (Monk) to 33.3% (Infernal) of the queued attacks
-- fired outdated, and the ADDCLEARFULL deleted a queued shield, rider or DIAGNOSE
-- (kb/mechanics/balance-and-queueing.md; .claude/AGENTS.md, "must hold the dispatcher").
--
-- THE FIX. One alias, `lvbash`, on the `free` queue. A `free` entry has no upright condition, so the body
-- starts with `stand`, as the round shim's does. The game reads the body when the entry fires, so:
--   * the body changed     -> `setalias lvbash stand/<round>`, through `send` (the decision log sees it);
--   * no entry of ours     -> `queue add free lvbash`. One entry, queued again only after its run line
--                             (`Running queued free command: LVBASH`, trigger clean-up/001) or after a
--                             line that empties the queue; never inside the run-line trigger (a double swing);
--   * a hold               -> the no-op body, once, and no queue line (ataxiaBasher_bashIdle);
--   * the same round again -> nothing at all: a REPLAY is a body that stays byte-identical.
-- `queue add` deletes nothing, so a queued shield, rider or DIAGNOSE survives the rebuilds.
--
-- Not reused from the round shim: its cadence (a queue line on every press), its `lv<type>` names, its
-- slowed-round pick (a Monk PvP rule), and ataxia_CHAIN_ALIASES (proneHoldIsMove would read `lvbash` as a
-- move and end the prone shield hold). Reused: its cap, its raw list and its registry (`rs.aliases`), so
-- ataxia_roundRan maps LVBASH back to the chain for the run-line readers (queue_Scan, the wade log).
--
-- UNVERIFIED, none in kb/raw (the plan's "Game lines owed"): the run line's form for LVBASH, what the idle
-- body prints, a second `queue add free lvbash` while one waits, and the order of `freestand` and `free`.
-- State: ataxiaTemp.bashSend, never the saved ataxia or ataxiaBasher tables.
-- ---------------------------------------------------------------------------------------------
ataxiaBasher_BASH_ALIAS = "lvbash"
-- The no-op body. UNVERIFIED: whether ECHO is a player command and what it prints (the plan's line 2).
-- It runs only when an entry queued before a hold fires during it, and it spends no balance either way.
ataxiaBasher_BASH_IDLE_BODY = "echo lvbash idle"
-- Balance and equilibrium up this long, our entry queued, and no run line: the entry is lost.
ataxiaBasher_BASH_WATCHDOG_SECS = 1.5
local BASH_QUEUE_LINE = "queue add free " .. ataxiaBasher_BASH_ALIAS

-- While one of these is on, a `free` entry cannot run, so the watchdog does not count the wait. The
-- basher's own two gate lists: basher/001 ATTACK_GATE_AFFS and genrunning/004 HARD_AFFS. `bound` because
-- `free` waits for unbound (kb/mechanics/balance-and-queueing.md, "Queue types"); without it the watchdog
-- added `lvbash` again every 1.5 s while bound, and about ten adds later the game's "queue is full" made
-- general/003 clear `freestand`, a queued shield with it. `daeggerimpale` with it: the writhe list of
-- mnemosyne/009 FLY_BLOCKERS ("restricts action", kb/afflictions/database.md).
local BASH_FREE_STOPS = { "paralysis", "aeon", "peace", "transfixation", "webbed", "impaled", "constricted",
  "deepsleep", "entangled", "unconsciousness", "snared", "sleep", "stun", "bound", "daeggerimpale" }

local function bashNow() return (getEpoch and getEpoch()) or os.time() end

local function bashAffOn(k)
  local v = ataxia and ataxia.afflictions and ataxia.afflictions[k]
  if v == nil or v == false then return false end
  if type(v) == "number" then return v > 0 end
  return true
end

local function bashClass()
  local class = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  return type(class) == "string" and class:lower() or ""
end

-- "alias", or "raw" and the reason.
function ataxiaBasher_bashMode()
  local flags = ataxia and ataxia.settings and ataxia.settings.bashDelivery
  if type(flags) ~= "table" then return "raw", "bashround was never set (raw is the default)" end
  local class = bashClass()
  if flags[class] == "alias" then return "alias" end
  return "raw", "bashround is raw for " .. (class ~= "" and class or "this class")
end

-- Transient, on ataxiaTemp. A restart empties it, so the next round sets the alias again; so does a login
-- (login/001: a setalias sent while the link was down never reached the game).
--   body      the alias text we last sent        queued     true while our entry may wait in the queue
--   queuedAt  when we queued it                  pullAt     a pull's step out (`lvmove`) waits behind it
--   idleWhy   why the body is the no-op (read    readySince balance, equilibrium and no free-stop since
--             by the frozen record's dedupe)     clearsOwed clears of ours whose "cleared" reply has not come
--   cycle     ataxiaBasher_attack's count        roundCycle the cycle that sent a round
--   lastHold  the cycle's last hold reason
--   n         counts: setalias, add, ran, reset, watchdog, raw (for the kb_timing scoreboard)
local function bashState()
  ataxiaTemp = ataxiaTemp or {}
  local bs = ataxiaTemp.bashSend
  if not bs then
    bs = { queued = false, cycle = 0, n = { setalias = 0, add = 0, ran = 0, reset = 0, watchdog = 0, raw = 0 } }
    ataxiaTemp.bashSend = bs
  end
  return bs
end

-- One frame-free record in the decision log (misc_scripts/034), only while it is on.
local function bashRecord(action, why)
  local W = ataxiaWhy
  if not (ataxia_decision and W and W.on and W.on()) then return end
  ataxia_decision("bashround", action, why)
end

-- The body for the chain and the queue lines that go after our entry; or nil and why the round goes raw.
local function bashPlan(chain)
  local sep = ataxia and ataxia.settings and ataxia.settings.separator
  if type(sep) == "string" and sep ~= "" and sep ~= ";" then
    chain = chain:gsub((sep:gsub("%p", "%%%0")), ";")
  end
  local pieces, after = { "stand" }, {}
  for piece in chain:gmatch("[^;]+") do
    piece = piece:match("^%s*(.-)%s*$")
    local low = piece:lower()
    if low:find("^queue%s") then
      -- A queue line of the round (the pull's `queue add free lvmove`, mnemosyne/009 S.decorate) goes
      -- after our entry, never inside the body. One that clears would delete our entry.
      if low:match("^queue%s+(%a+)") ~= "add" then
        return nil, "the round holds `" .. piece .. "`, which would clear our entry"
      end
      after[#after + 1] = piece
    elseif low ~= "" and low ~= "stand" then
      if piece:find("[/%%{]") then return nil, "a command holds / % or {" end
      local first, last = low:match("^(%S+)"), low:match("(%S+)$")
      if ROUND_MOVES[last] or PRONE_HOLD_MOVERS[first] then return nil, "a move in the round (" .. piece .. ")" end
      if ROUND_RAW[low] or ROUND_RAW[first] then return nil, "`" .. piece .. "` stays raw" end
      pieces[#pieces + 1] = piece
    end
  end
  if #pieces < 2 then return nil, "no command besides stand" end
  local text = table.concat(pieces, "/")
  if #text > ROUND_MAX_TEXT then return nil, "longer than " .. ROUND_MAX_TEXT .. " characters" end
  return text, after
end

local function bashFreeStop()
  for _, k in ipairs(BASH_FREE_STOPS) do
    if bashAffOn(k) then return k end
  end
  return nil
end

local function bashReady(bs, nowT)
  local v = (ataxia and ataxia.vitals) or {}
  if v.bal and v.eq and not bashFreeStop() then
    bs.readySince = bs.readySince or nowT
  else
    bs.readySince = nil
  end
end

-- Our entry is gone (or never was): the flag, the pull's step out and the watchdog timer go with it.
local function bashDropQueued(bs)
  bs.queued, bs.queuedAt, bs.pullAt = false, nil, nil
  if bs.timer then
    if killTimer then pcall(killTimer, bs.timer) end
    bs.timer = nil
  end
end

-- The mode is per class, bashSend is global: after a class change the state is left over. Drops it, and
-- writes the no-op body when the game's body is an attack: an entry still queued would run the old class's
-- attack once. The state goes first, so the send wrapper (which may be the caller) sees none. Returns true
-- when the mode is not alias (the caller returns at once).
local function bashStaleState(bs)
  if ataxiaBasher_bashMode() == "alias" then return false end
  bashDropQueued(bs)
  ataxiaTemp.bashSend = nil
  local rs = ataxiaTemp.roundSend
  if rs and rs.aliases then rs.aliases[ataxiaBasher_BASH_ALIAS] = nil end
  if bs.body and bs.body ~= ataxiaBasher_BASH_IDLE_BODY then
    send("setalias " .. ataxiaBasher_BASH_ALIAS .. " " .. ataxiaBasher_BASH_IDLE_BODY, false)
    bashRecord("hold", "lvbash idle: the class is on raw now, and its state was left over")
  end
  return true
end

-- Balance and equilibrium up, our entry queued and no run line for the watchdog's 1.5 s: the entry is
-- lost, so the flag drops and the next round queues once more. True when it dropped.
local function bashWatchdog(bs, nowT)
  if not (bs.queued and bs.readySince) then return false end
  local waited = nowT - math.max(bs.readySince, bs.queuedAt or nowT)
  if waited < ataxiaBasher_BASH_WATCHDOG_SECS then return false end
  bashDropQueued(bs)
  bs.n.watchdog = bs.n.watchdog + 1
  bashRecord("watchdog", string.format("our entry waited %.1f s with balance and equilibrium up and no "
    .. "LVBASH run line: queued once more", waited))
  return true
end

-- The watchdog also runs on its own: a hand-typed `cq all`, or a quiet room, may leave no rebuild to run
-- it. Armed when we queue lvbash; killed by the run line and by every reset. Not ready: it looks again.
local bashArmTimer
local function bashTimerFired(id)
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if not (bs and bs.timer == id) then return end
  bs.timer = nil
  if bashStaleState(bs) then return end
  if not bs.queued then return end
  local nowT = bashNow()
  bashReady(bs, nowT)
  if bashWatchdog(bs, nowT) then
    if ataxiaBasher_requeueNow then ataxiaBasher_requeueNow("our entry did not run") end
  elseif bs.queued then
    bashArmTimer(bs)
  end
end
function bashArmTimer(bs)
  if not tempTimer then return end
  if bs.timer and killTimer then pcall(killTimer, bs.timer) end
  local id
  id = tempTimer(ataxiaBasher_BASH_WATCHDOG_SECS, function() bashTimerFired(id) end)
  bs.timer = id
end

-- The basher's attack round (basher/001 ataxiaBasher_assembleAttack). `chain` is the round without the
-- `stand` the raw line put first. Returns true and the queue line it sent ("" when our entry already
-- waits), or false and why the caller must send the round raw (the flag, or a chain that cannot be a body).
function ataxiaBasher_bashRound(chain, who)
  local mode, rawWhy = ataxiaBasher_bashMode()
  if mode ~= "alias" then return false, rawWhy end
  if type(chain) ~= "string" then return false, "no round" end
  who = tostring(who or "the round")
  -- The send wrapper's filters read `;` pieces, which inside the body they could not: they run here first.
  if ataxia_traitFilter then chain = ataxia_traitFilter(chain) end
  if ataxia_silenceFilter and chain ~= "" then chain = ataxia_silenceFilter(chain) end
  local bs = bashState()
  bs.roundCycle = bs.cycle
  local text, after = bashPlan(chain)
  if not text then
    bs.n.raw = bs.n.raw + 1
    bashRecord("raw", who .. " goes raw this round: " .. tostring(after))
    return false, after
  end
  local nowT = bashNow()
  bashReady(bs, nowT)
  bashWatchdog(bs, nowT)
  if bs.body ~= text then
    send("setalias " .. ataxiaBasher_BASH_ALIAS .. " " .. text, false)
    bs.body = text
    bs.n.setalias = bs.n.setalias + 1
  end
  bs.idleWhy = nil
  roundState().aliases[ataxiaBasher_BASH_ALIAS] = { text = text, raw = (text:gsub("/", ";")), queue = "free" }
  local line = ""
  if not bs.queued then
    if ataxiaTemp.proneShieldHold and ataxia_proneShieldHolding() then
      bashRecord("hold", who .. ": no queue line while the prone shield hold runs")
    else
      send(BASH_QUEUE_LINE)
      bs.queued, bs.queuedAt = true, nowT
      bashArmTimer(bs)
      bs.n.add = bs.n.add + 1
      line = BASH_QUEUE_LINE
    end
  end
  for _, a in ipairs(after) do
    send(a)
    if bs.queued and a:lower():find("lvmove", 1, true) then bs.pullAt = nowT end
  end
  return true, line
end

-- A hold: the no-op body, once, and no queue line, so an entry that waits runs nothing. Not while a
-- pull's hit waits: the hold was armed by that very round (mnemosyne/009 S._onPullSent: the swarm hold
-- and escape mode), and the hit carries the step out queued behind it. True when it wrote the body.
function ataxiaBasher_bashIdle(why)
  local mode, rawWhy = ataxiaBasher_bashMode()
  if mode ~= "alias" then return false, rawWhy end
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if not bs then return false, "no bash alias set yet" end
  why = tostring(why or "a hold")
  bs.readySince = nil
  if bs.queued and bs.pullAt then
    if bs.idleWhy ~= "frozen: " .. why then
      bs.idleWhy = "frozen: " .. why
      bashRecord("hold", "the body stays: a pull's hit waits in the queue and carries the step out (" .. why .. ")")
    end
    return false, "a pull's hit waits in the queue"
  end
  bs.idleWhy = why
  if bs.body == ataxiaBasher_BASH_IDLE_BODY then return false, "the body is already the no-op" end
  send("setalias " .. ataxiaBasher_BASH_ALIAS .. " " .. ataxiaBasher_BASH_IDLE_BODY, false)
  bs.body = ataxiaBasher_BASH_IDLE_BODY
  bs.n.setalias = bs.n.setalias + 1
  -- A run line now names no round of ours: ataxia_roundRan gives LVBASH back unchanged.
  roundState().aliases[ataxiaBasher_BASH_ALIAS] = { text = ataxiaBasher_BASH_IDLE_BODY, queue = "free" }
  bashRecord("hold", "lvbash idle: " .. why)
  return true
end

-- ataxiaBasher_attack opens a cycle and commits it: a cycle that sent no bash round is a hold. nil with
-- the flag off, so the raw path calls nothing more.
function ataxiaBasher_bashCycle()
  if ataxiaBasher_bashMode() ~= "alias" then return nil end
  local bs = bashState()
  bs.cycle = bs.cycle + 1
  bs.lastHold = nil
  return bs.cycle
end

function ataxiaBasher_bashCommit(cycle)
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if not (cycle and bs) then return false, "no cycle open" end
  if bs.roundCycle == cycle then return false, "a round went out this cycle" end
  return ataxiaBasher_bashIdle(bs.lastHold or "no attack round this cycle")
end

-- The Magi room casts, one function each for the two run-line triggers (magi_offense_tracking 030 and 036)
-- and for ataxiaBasher_bashRan. The run line proves the command RAN, not that the spell succeeded.
-- Read by the no-proc hold in basher/002 (ataxiaBasher_magiFlood, _magiGust) and the lapse check in
-- mnemosyne/018_Magi_Kite.lua; the kite's ONE cast (2026-12-04): any AoE in its cast phase steps us out.
local function bashCastClock(key, which)
  ataxiaTemp = ataxiaTemp or {}
  ataxiaTemp[key] = getEpoch()
  local k = ataxia and ataxia.mnemosyne and ataxia.mnemosyne.magiKite
  if k and k.onCast then pcall(k.onCast, which) end
end
function ataxiaBasher_onFloodCast() bashCastClock("floodCastAt", "flood") end
function ataxiaBasher_onGustCast() bashCastClock("gustCastAt", "gust") end

-- Trigger clean-up/001, "[System]: Running queued <type> command: <CMD>". Ours ran: the next rebuild
-- queues again. Never here: a queue line inside the trigger would swing twice.
function ataxiaBasher_bashRan(cmd)
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if not bs then return false, "no bash alias in use" end
  if type(cmd) ~= "string" or not cmd:lower():match("^%s*" .. ataxiaBasher_BASH_ALIAS .. "%s*$") then
    return false, "not our alias"
  end
  bashDropQueued(bs)
  bs.readySince = nil
  bs.n.ran = bs.n.ran + 1
  -- The run line names LVBASH, not the body, so the two Magi cast triggers (magi_offense_tracking 030,
  -- 036: `...command: .*CAST FLOOD`) never see it. Read the body that ran instead.
  local low = (bs.body or ""):lower()
  if low:find("cast flood", 1, true) then ataxiaBasher_onFloodCast() end
  if low:gsub("[/;%s]+$", ""):find("cast gust$") then ataxiaBasher_onGustCast() end
  return true
end

-- Does this one command empty the `free` queue, and so delete our entry? And does the game answer it with
-- one of the two lines of trigger clean-up/016? Every clear here is answered: `cq all` and `queue
-- addclearfull` with `All queued commands cleared.` (ours/2026-10-27_135412_Tabethys.log rows 7324-7328),
-- `clearqueue free` and `queue addclear free` with `Queued free commands cleared.`
-- (kb/mechanics/balance-and-queueing.md, "Answered by the first alias fight"). `queue addclear free lvbash`
-- is answered too, but puts our entry back.
local CLEARS_FREE = { all = true, free = true }
local function bashClears(piece)
  local low = piece:lower():match("^%s*(.-)%s*$")
  local q = low:match("^cq%s+(%a+)") or low:match("^clearqueue%s+(%a+)") or low:match("^queue%s+clear%s+(%a+)")
  if q then return CLEARS_FREE[q] == true, CLEARS_FREE[q] == true end
  if low:find("^queue%s+addclearfull%s") then return true, true end
  local payload = low:match("^queue%s+addclear%s+free%s+(.-)$")
  if payload then return payload ~= ataxiaBasher_BASH_ALIAS, true end
  return false, false
end

-- The send wrapper (misc_scripts/031), for every line that goes out: a line that empties the queue
-- deletes our entry, so the next rebuild queues it again. True when it reset the flag.
function ataxiaBasher_bashSendSeen(cmd)
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if not bs then return false, "no entry of ours is queued" end
  if bashStaleState(bs) then return false, "bashround is raw for this class: the state was dropped" end
  if type(cmd) ~= "string" then return false, "not a line" end
  local sep = ataxia and ataxia.settings and ataxia.settings.separator
  if type(sep) == "string" and sep ~= "" and sep ~= ";" then cmd = cmd:gsub((sep:gsub("%p", "%%%0")), ";") end
  local cleared
  for piece in cmd:gmatch("[^;]+") do
    local clears, answered = bashClears(piece)
    -- Counted even with nothing queued: the game answers each clear with a "cleared" line (clean-up/016).
    if answered then bs.clearsOwed = (bs.clearsOwed or 0) + 1 end
    if clears and not cleared then cleared = piece:match("^%s*(.-)%s*$") end
  end
  if not cleared then return false, "the line empties no free queue" end
  if not bs.queued then return false, "a clear of ours, and no entry was queued" end
  bashDropQueued(bs)
  bs.n.reset = bs.n.reset + 1
  bashRecord("reset", "`" .. cleared .. "` deleted our queued entry")
  return true
end

-- Trigger general/003, "[System]: Your queue is full.": our last add may have failed. The trigger then
-- clears the free queue, which the wrapper reads too; this says why. True when it reset the flag.
function ataxiaBasher_bashQueueFull()
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if not (bs and bs.queued) then return false, "no entry of ours was queued" end
  local age = bs.queuedAt and (bashNow() - bs.queuedAt) or 0
  bashDropQueued(bs)
  bs.n.reset = bs.n.reset + 1
  bashRecord("reset", string.format("the queue was full %.1f s after our add", age))
  return true
end

-- Trigger clean-up/016, the game's "Queued free commands cleared." / "All queued commands cleared.": a clear
-- that did not pass our wrapper (a `cq all` typed by hand) emptied the queue and our entry with it.
-- THE REPLY TO A CLEAR OF OURS (2026-12-07 review, T3). The wrapper already reset the flag when it saw our
-- clear, and a re-queue may have come since: that reply must not reset the new entry (a second `queue add
-- free lvbash` while one waits is UNVERIFIED in the game). The game answers in order, so the next
-- `bs.clearsOwed` lines are ours, however late they come; a line with none owed is a clear we did not send.
-- Until this review a 2 s window decided it: a reply later than 2 s reset the new entry, a re-queue in the same
-- millisecond as the clear too, and a hand-typed `cq all` inside the window was taken as ours.
-- A reply that never comes (a dropped link) leaves one owed: the next hand-typed clear is then taken as
-- ours, and the watchdog (1.5 s ready, no run line) queues the entry again. A login drops the state.
function ataxiaBasher_bashQueueCleared()
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if not bs then return false, "no bash alias in use" end
  if bashStaleState(bs) then return false, "bashround is raw for this class: the state was dropped" end
  if (bs.clearsOwed or 0) > 0 then
    bs.clearsOwed = bs.clearsOwed - 1
    if bs.queued then
      bashRecord("hold", "the game's cleared line is the reply to our own clear, already re-queued")
      return false, "reply to our own clear, already re-queued"
    end
    return false, "reply to our own clear"
  end
  if not bs.queued then return false, "no entry of ours was queued" end
  local nowT = bashNow()
  local age = bs.queuedAt and (nowT - bs.queuedAt) or 0
  bashDropQueued(bs)
  bs.n.reset = bs.n.reset + 1
  bashRecord("reset", string.format("the game cleared the queue %.1f s after our add", age))
  return true
end

-- The target changed ("changed target": genrunning/002 search_targets and the shield retarget, 016
-- switchTarget). Our body names the old target: the next rebuild rewrites it. Nothing is cleared and no
-- swing is dispatched here. Riders in the body are held nearly every swing, so a `clearqueue all` would
-- delete a queued shield, a prone stand, a pull's `queue add free lvmove`, a phial or a DIAGNOSE at every
-- mob's death (docs/reviews/rca-alias-bash-round-2026-12-07.md). requeueNow ran a swing from inside
-- search_targets during a speedwalk tick (genrunning/002:159-162), so it is not called either.
-- THE COST, KNOWN AND OPEN (2026-12-07 review, CM1). A piece the game refused off balance is HELD and runs
-- before the alias at the next recovery (kb/mechanics/balance-and-queueing.md, "Answered by the group
-- fight"); `queue addclear` does not remove it. The raw round's addclearfull wiped it; this path clears
-- nothing. So it is not only a dead target: a held `combo A` after a shield retarget to B runs into A's
-- shield, and a held tentacle spent equilibrium at a target that was gone (rows 3239-3244 there). Whether
-- CLEARQUEUE BAL / EQ removes a held command is not captured, and `clearqueue bal` would also delete
-- Extispicy's `queue addclear bal dissect`: owed game line 9 of docs/plans/alias-bash-round.md.
function ataxiaBasher_bashTargetChanged()
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if not bs then return false, "no bash alias in use" end
  if ataxiaBasher_bashMode() ~= "alias" then return false, "bashround is raw" end
  if not (ataxiaBasher and ataxiaBasher.enabled) then return false, "the basher is off" end
  return true, "nothing to clear: the next rebuild rewrites the body (a held piece stays, owed line 9)"
end

-- Basher off, or `aconfig bashround raw`: the no-op body so a waiting entry runs nothing, our queued entry
-- cleared, and no state. Guarded both ways: with nothing in use it does nothing.
-- `leaving` is the command `aconfig bashround raw` for a class that was on alias: the mode is raw by then and
-- the alias is still in the game, so it writes the no-op, with no state too (after a Mudlet restart the game
-- still holds the last round's body). Without it a raw mode means a class change left the state behind: it
-- is dropped (bashStaleState).
-- THE CLEAR (2026-12-07 review, CM2): the basher off by hand or by `areaoff` sends no `cq all`, and the state
-- goes, so the first round after a re-enable sends `queue add free lvbash` again: with ours still waiting, two
-- entries would run. The raw path's last addclearfull wiped every queue; this clears only `free`, and only
-- while we believe our entry waits (a `queue addclear free` of an escape since then already reset that).
function ataxiaBasher_bashOff(why, leaving)
  local bs = ataxiaTemp and ataxiaTemp.bashSend
  if not bs then
    if not leaving then return false, "the bash alias was not in use" end
    send("setalias " .. ataxiaBasher_BASH_ALIAS .. " " .. ataxiaBasher_BASH_IDLE_BODY, false)
    bashRecord("hold", "lvbash off: " .. tostring(why or "stopped") .. " (no state since a restart: the no-op body anyway)")
    return true
  end
  if not leaving and bashStaleState(bs) then return false, "bashround is raw for this class: the state was dropped" end
  local body, queued = bs.body, bs.queued
  -- The state goes first, so the send wrapper reads these two lines with none.
  bashDropQueued(bs)
  ataxiaTemp.bashSend = nil
  local rs = ataxiaTemp.roundSend
  if rs and rs.aliases then rs.aliases[ataxiaBasher_BASH_ALIAS] = nil end
  if body and body ~= ataxiaBasher_BASH_IDLE_BODY then
    send("setalias " .. ataxiaBasher_BASH_ALIAS .. " " .. ataxiaBasher_BASH_IDLE_BODY, false)
  end
  if queued then send("clearqueue free") end
  bashRecord("hold", "lvbash off: " .. tostring(why or "stopped") .. (queued and ", our queued entry cleared" or ""))
  return true
end

function ataxiaBasher_bashOnBasherOff() ataxiaBasher_bashOff("the basher is off") end
function ataxiaBasher_bashOnTargetChanged() ataxiaBasher_bashTargetChanged() end

-- Registered at file load with kill-before-register (a reload must not stack a second handler). Each
-- handler looks its function up when it runs, so a reload's new definition is the one called.
ataxiaTemp = ataxiaTemp or {}
ataxiaTemp.bashSendEvents = ataxiaTemp.bashSendEvents or {}
for _, ev in ipairs({ { "basher disabled", "ataxiaBasher_bashOnBasherOff" },
                      { "changed target", "ataxiaBasher_bashOnTargetChanged" } }) do
  local E, fnName = ataxiaTemp.bashSendEvents, ev[2]
  if E[ev[1]] and killAnonymousEventHandler then pcall(killAnonymousEventHandler, E[ev[1]]) end
  if registerAnonymousEventHandler then
    E[ev[1]] = registerAnonymousEventHandler(ev[1], function() local f = _G[fnName]; if f then f() end end)
  end
end

-- `aconfig bashround [alias|raw]`. Per class, saved; nil (never set) is raw. Leaving the alias path writes
-- the no-op body and drops the state, so a raw round starts clean.
function ataxiaBasher_bashRoundCommand(arg)
  local class = bashClass()
  if arg == "alias" or arg == "raw" then
    -- Before GMCP names the class the key would be "" (2026-12-07 review, A-1): saved under no class, and said
    -- as "this class".
    if class == "" then
      ataxiaEcho("Bash round delivery is set per class, and the game has not named your class yet: log in first, "
        .. "then <white>aconfig bashround " .. arg .. "<NavajoWhite>.")
      return
    end
    ataxia.settings.bashDelivery = ataxia.settings.bashDelivery or {}
    local was = ataxia.settings.bashDelivery[class]
    ataxia.settings.bashDelivery[class] = arg
    if arg == "raw" then ataxiaBasher_bashOff("aconfig bashround raw", was == "alias") end
    ataxia_saveSettings(false)
  end
  local mode = ataxiaBasher_bashMode()
  ataxiaEcho("Bash round delivery for <white>" .. (class ~= "" and class or "this class") .. "<NavajoWhite>: "
    .. (mode == "alias" and "<green>alias" or "<white>raw") .. "<NavajoWhite>. Change it: "
    .. "<white>aconfig bashround alias|raw<NavajoWhite>. Alias is stage A: no fight has tested it yet.")
end
