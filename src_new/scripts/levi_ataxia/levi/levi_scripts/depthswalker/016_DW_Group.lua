--[[mudlet
type: script
name: DW Group
hierarchy:
- Levi_Ataxia
- LEVI
- Levi  Scripts
- Leviticus
- DEPTHSWALKER
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- THE DEPTHSWALKER GROUP ROUND (`sr`, 2026-12-09). The solo round (015, `zz`/`xx`/`cc`/`dw`) sends one `;` chain after
-- `queue addclear`. A group fight wants one `free` queue on the CALLED target, each command its own send (Mudlet splits
-- the separator, so a chain is NOT one queue entry: .claude/AGENTS.md "chain is NOT one queue entry"). The model is
-- psion/002_Psion_Group.lua. Dossier: .claude/classes/depthswalker.md, "Group round (`sr`)".
-- Records: kb/raw/abadmin/shadowmancy_{reap_2387,cull_2377,dictate_2402,strike_2382,instill_2384}.txt.
--
-- The round, in queue order (the first entry has ADDCLEARFULL, the rest ADD):
--   wields   `wield left <scythe>`, `wield right shield` (a dagger for the strip), `wipe <scythe>`  (solo's three)
--   riders   `assess <t>` (config.assess, as solo) and `contemplate <t>` (mana reading over 4 s old), each once per 4 s,
--            each only with the trait that makes it free (ataxia_assessFree / ataxia_contemplateFree, misc_scripts/031),
--            BEFORE the main action (after it they wait in `free` for balance/eq and the next press wipes them); none
--            on the cull rung (trigger 486 sends both on the hit)
--   main     the first rung that matches (decide), in 1 to 3 entries
--
-- THE RUNGS (first match wins):
--   1 strike    the target has a shield: dagger wield, `shadow strike <t>`
--   2 dictate   a fresh mana reading of THIS target strictly BELOW depthswalker.getDictateThreshold() (record 2402: "below
--               40%"). No send-time stamp: the game's refusal line (trigger 485) clears the reading
--   3 cull      a fresh health reading of THIS target at or under depthswalker.config.cullHealthThreshold (solo's
--               needCull number): instill degeneration, chrono assert, `shadow cull <t> <venom>`
--   4 reap      depthswalker.selectInstillDamage() (selects only), chrono assert (or loop boost, see wantLoop),
--               `shadow reap <t> <venom>`
-- NEVER `intone tooros` (record 2455: it "will strike at you as well" and every person in the room). No mutilate, no
-- attune, no bahar, no kneel in v1. No `nt`: an absent target is a held round with a reason.
--
-- THE READINGS are ours and for THIS target only, at most readingMaxAge seconds old: the mana from trigger 645
-- (ataxiaTemp.manaReading = { who, pct, at }; NOT ataxiaTemp.contemplate, which apostate/002 reads as a flag), the
-- health from ASSESS or a party call (ataxiaTemp.lastAssess, lastAssessWho, lastAssessAt: ataxia/016). The solo globals
-- `pm` and `php` are any person's last reading and are NOT used for a rung.

ataxiaTemp = ataxiaTemp or {}

depthswalkerGroup = depthswalkerGroup or {}
depthswalkerGroup.config = depthswalkerGroup.config or {}
local DEFAULTS = {
  readingMaxAge = 8,   -- seconds a reading of THIS target is trusted
  askEvery      = 4,   -- seconds between our ASSESS (and CONTEMPLATE) of one target
}
for k, v in pairs(DEFAULTS) do
  if depthswalkerGroup.config[k] == nil then depthswalkerGroup.config[k] = v end
end

-- The venoms, first the target lacks (decision 5): venom, the affliction it gives. Pairs agree with venom_to_aff
-- (ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua); the test checks it.
depthswalkerGroup.VENOMS = {
  { "curare", "paralysis" }, { "kalmia", "asthma" }, { "prefarar", "sensitivity" },
  { "gecko", "slickness" }, { "slike", "anorexia" }, { "vernalius", "weariness" },
}

local function now() return getEpoch() end
local function low(s) return type(s) == "string" and s:lower() or nil end

-- The session ledger (never saved): the times of our ASSESS and CONTEMPLATE by target.
function depthswalkerGroup.ledger()
  local g = ataxiaTemp.dwGroup
  if type(g) ~= "table" then
    g = { assessAt = {}, contemplateAt = {} }
    ataxiaTemp.dwGroup = g
  end
  return g
end

-- The target's mana % from OUR CONTEMPLATE (trigger 645), its time and age; nil, nil, age|nil when stale or another person's.
function depthswalkerGroup.mana()
  local m = ataxiaTemp.manaReading
  if type(m) ~= "table" or type(m.pct) ~= "number" or type(m.at) ~= "number" then return nil, nil, nil end
  if m.who ~= low(target) then return nil, nil, nil end
  local age = now() - m.at
  if age <= depthswalkerGroup.config.readingMaxAge then return m.pct, m.at, age end
  return nil, nil, age
end

-- The target's health % from OUR ASSESS or a party call; its age. nil, age|nil when stale or another person's.
function depthswalkerGroup.health()
  local x = ataxiaTemp
  if type(x.lastAssess) ~= "number" or type(x.lastAssessAt) ~= "number" then return nil, nil end
  if low(x.lastAssessWho) ~= low(target) then return nil, nil end
  local age = now() - x.lastAssessAt
  if age <= depthswalkerGroup.config.readingMaxAge then return x.lastAssess, age end
  return nil, age
end

-- The first venom of the list whose affliction the target lacks: venom, why. Curare never goes with a depression or
-- madness instill (BLADE_VENOMS in 015, record 2384); the group round's instills (degeneration, leach) are neither,
-- so the test is a guard for a later change.
function depthswalkerGroup.pickVenom(instill)
  local noCurare = instill == "depression" or instill == "madness"
  for _, row in ipairs(depthswalkerGroup.VENOMS) do
    if row[1] == "curare" and noCurare then
      -- skipped: the blade cannot hold it with this instill
    elseif not depthswalker.hasAff(row[2]) then
      return row[1], "the target lacks " .. row[2]
    end
  end
  return "kalmia", "the target has the affliction of every venom of the list: kalmia, solo's fallback"
end

-- Chrono loop boost, only where solo does: the leach conversion (015 shouldTimeloop, "shadow phase: healthleech up
-- (70%+), manaleech missing"; 015 getChronoCommand returns `chrono loop boost` there). Solo's own test also needs
-- canTimeloop, which the boost test below includes. Every other group round is chrono assert (015 "damage/group:
-- only the leach conversion loops"). Returns true|false, why.
function depthswalkerGroup.wantLoop(instill)
  local d = depthswalker
  if instill ~= "leach" then return false, "chrono assert: only the leach conversion loops" end
  if not d.canBoostedLoop() then return false, "chrono assert: no boost, so no loop" end
  if d.hasAff("timeloop") then return false, "chrono assert: the target has timeloop" end
  if d.capstoneReady("leach") then return false, "chrono assert: a capstone hit has no rung to double" end
  if d.hasAffConfident("healthleech") and not d.hasAff("manaleech") then
    return true, "chrono loop boost: healthleech up (70%+), manaleech missing: the doubled leach lands manaleech"
  end
  return false, "chrono assert: the leach conversion is not due"
end

--------------------------------------------------------------------------------
-- The decision (no sends; dispatch sends)
--------------------------------------------------------------------------------

-- The whole round: r.parts (queue order), r.rung, r.reason, r.notes, and what dispatch stamps at the send:
-- r.assess, r.contemplate, r.envenom (the envenomList for triggers 481/486), r.instill, r.venom, r.loop.
function depthswalkerGroup.decide()
  local c = depthswalkerGroup.config
  local g = depthswalkerGroup.ledger()
  local t = target
  local tl = low(t)
  local d = depthswalker
  local r = { parts = {}, notes = {}, envenom = {} }
  local scythe = ataxia_scythe()
  local mana, manaAt, manaAge = depthswalkerGroup.mana()
  local health, healthAge = depthswalkerGroup.health()

  local function note(s) r.notes[#r.notes + 1] = s end

  if d.hasAff("shield") then
    r.parts[#r.parts + 1] = "wield left " .. scythe
    r.parts[#r.parts + 1] = "wield right dagger"
    r.parts[#r.parts + 1] = "wipe " .. scythe
  else
    r.parts[#r.parts + 1] = "wield left " .. scythe
    r.parts[#r.parts + 1] = "wield right shield"
    r.parts[#r.parts + 1] = "wipe " .. scythe
  end

  local main = {}   -- the main action goes here; the riders are put in front of it at the end

  local threshold = d.getDictateThreshold()
  local cullAt = d.config.cullHealthThreshold

  if d.hasAff("shield") then
    r.rung, r.reason = "rung 1 strike", "the target has a shield: SHADOW STRIKE strips it (dagger wielded, as solo's strip)"
    main[#main + 1] = "shadow strike " .. t
  elseif mana and mana < threshold then
    r.rung = "rung 2 dictate"
    r.reason = string.format("a mana reading of %.1f%% (%.1fs old) is under the dictate threshold %d%%", mana, now() - manaAt, threshold)
    main[#main + 1] = "shadow dictate " .. t
  elseif health and health <= cullAt then
    local venom, vwhy = depthswalkerGroup.pickVenom("degeneration")
    r.rung = "rung 3 cull"
    r.reason = string.format("a health reading of %d%% (%.1fs old) is at or under the cull number %d; venom %s (%s)", health, healthAge, cullAt, venom, vwhy)
    main[#main + 1] = "shadow instill scythe with degeneration"
    main[#main + 1] = "chrono assert"
    main[#main + 1] = "shadow cull " .. t .. " " .. venom
    r.instill, r.venom, r.envenom = "degeneration", venom, { venom }
  else
    if not mana then
      local m = ataxiaTemp.manaReading
      note((type(m) == "table" and m.who == tl)
        and string.format("mana reading of %s is %.1fs old (over %ds): dictate waits for a new one", tostring(t), now() - (m.at or 0), c.readingMaxAge)
        or ("no mana reading of " .. tostring(t) .. ": dictate waits for a CONTEMPLATE"))
    end
    if not health then
      note(healthAge and string.format("health reading of %s is %.1fs old (over %ds): cull waits for a new ASSESS", tostring(t), healthAge, c.readingMaxAge)
        or ("no health reading of " .. tostring(t) .. ": cull waits for an ASSESS"))
    end
    d.state.haveShadow = haveshadow or false
    if d.whyReset then d.whyReset() end
    local instill = d.selectInstillDamage()
    if not d.validInstill(instill) then instill = "degeneration" end
    local loop, loopWhy = depthswalkerGroup.wantLoop(instill)
    local venom, vwhy = nil, nil
    if not loop then venom, vwhy = depthswalkerGroup.pickVenom(instill) end
    local phase = d.selections.phase
    r.rung = "rung 4 reap"
    r.reason = string.format("phase %s: instill %s (%s %d/%d); %s; %s", tostring(phase), instill, instill,
      d.instillStage(instill), #d.INSTILL_STACKS[instill], loopWhy,
      venom and ("venom " .. venom .. " (" .. vwhy .. ")") or "no venom: the loop doubles the instill")
    main[#main + 1] = "shadow instill scythe with " .. instill
    main[#main + 1] = loop and "chrono loop boost" or "chrono assert"
    main[#main + 1] = "shadow reap " .. t .. (venom and (" " .. venom) or "")
    r.instill, r.venom, r.loop = instill, venom, loop
    r.envenom = venom and { venom } or {}
  end

  -- riders, BEFORE the main action: each once per askEvery seconds per target, only when free by trait. The cull rung
  -- has them too (review of 76cec12d): trigger 486's pattern says "a vicious blow", the captured third-person rows say
  -- "a terrible blow" (a live check), so the round does not leave them to 486. A duplicate costs nothing with the trait.
  local function due(map) return not map[tl] or now() - map[tl] >= c.askEvery end
  if d.config.assess and ataxia_assessFree and ataxia_assessFree() and due(g.assessAt) then
    r.parts[#r.parts + 1] = "assess " .. t
    r.assess = true
  end
  if ataxia_contemplateFree and ataxia_contemplateFree() and (not manaAge or manaAge > c.askEvery) and due(g.contemplateAt) then
    r.parts[#r.parts + 1] = "contemplate " .. t
    r.contemplate = true
  end
  for _, p in ipairs(main) do r.parts[#r.parts + 1] = p end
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

function depthswalkerGroup.echo(text)
  if leviEcho then leviEcho("depths", text) elseif ataxiaEcho then ataxiaEcho(text) end
end

-- The round's queue lines: the first part ADDCLEARFULL, the rest ADD; never a separator inside one entry.
function depthswalkerGroup.sends(parts)
  local out = {}
  for i, p in ipairs(parts) do
    out[i] = (i == 1 and "queue addclearfull free " or "queue add free ") .. p
  end
  return out
end

function depthswalkerGroup.dispatch()
  wOpen("depthswalkerGroup.dispatch")
  local cls = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  if cls ~= "Depthswalker" then wHold("depthswalkerGroup.dispatch: the class is %s, not Depthswalker", cls) return end
  if not target or target == "" then
    wHold("depthswalkerGroup.dispatch: no target set")
    if ataxiaEcho then ataxiaEcho("No target set!") end
    return
  end
  if ataxia and ataxia.afflictions and ataxia.afflictions.aeon then
    wHold("depthswalkerGroup.dispatch: in aeon")
    return
  end
  -- REAP, CULL, DICTATE and STRIKE are "Useable paralysed: No" (kb/raw/abadmin/shadowmancy_*); solo holds too.
  if ataxia and ataxia.afflictions and ataxia.afflictions.paralysis then
    wHold("depthswalkerGroup.dispatch: we are paralysed: no attack")
    return
  end
  local v = gmcp.Char.Vitals or {}
  if v.bal ~= "1" or v.eq ~= "1" then
    wHold("depthswalkerGroup.dispatch: balance %s, equilibrium %s (both must be 1)", v.bal, v.eq)
    return
  end
  if not (ataxia.playersHere and table.contains(ataxia.playersHere, target)) then
    wHold("depthswalkerGroup.dispatch: %s is not in ataxia.playersHere (no automatic new target)", target)
    return
  end
  if reboundHold and reboundHold.gate(depthswalkerGroup.dispatch) then
    wHold("depthswalkerGroup.dispatch: rebound hold (waiting for our rebounding to drop)")
    return
  end
  -- A prone-shield hold (ataxia/003) drops only the first `queue addclearfull` line: the whole round waits.
  if ataxia_proneShieldHolding and ataxia_proneShieldHolding() then
    if ataxia_proneShieldHeldSay then ataxia_proneShieldHeldSay("the depthswalker group round") end
    wHold("depthswalkerGroup.dispatch: prone-shield hold (a stand and a shield wait in the queue); nothing sent, nothing stamped")
    depthswalkerGroup.echo("<grey>prone-shield hold: the round waits")
    return
  end

  -- combatQueue() BEFORE the decision: on Deliverance it calls the party off and picks a new target.
  local before = target
  local mark = wMark()
  local pre = combatQueue and combatQueue() or ""
  wNoteCq(mark)
  if tdeliverance == true or target ~= before then
    wHold("depthswalkerGroup.dispatch: Deliverance on %s (combatQueue called a new target: %s); no round this press",
      tostring(before), tostring(target))
    return
  end

  -- A shadow, the capstone state and the solo readings belong to one target (solo's reset, 015 dispatch).
  local d = depthswalker
  if d.state.lastTarget ~= target then
    d.state.bellwortComplete = false
    d.state.lastTarget = target
    d.state.madCapAt = nil
    d.state.attunedTo = nil
    haveshadow = false
    php, pm = 100, 100
  end
  php = php or 100
  pm = pm or 100
  tAffs = tAffs or {}

  local r = depthswalkerGroup.decide()
  if wTop() then
    for _, n in ipairs(r.notes) do wSkip(n:match("^(%a+)") or "note", "%s", n) end
    wPick(r.rung, "%s | sends %s", r.reason, table.concat(r.parts, " / "))
  end
  local lines = depthswalkerGroup.sends(r.parts)
  if #lines == 0 then wHold("depthswalkerGroup.dispatch: the round is empty") return end
  -- combatQueue's raw commands go as their own send, so every queue line STARTS with `queue`.
  local sep = ataxia.settings and ataxia.settings.separator or ";"
  if pre:sub(-#sep) == sep then pre = pre:sub(1, -#sep - 1) end
  if pre ~= "" then send(pre) end

  -- Triggers 481/486 read the venom of this round from envenomList; 468-474 read its first entry too.
  envenomList = r.envenom or {}
  -- The round's `queue addclearfull` replaces any solo packet; its pending attune is never sent (015:1095-1114 commits
  -- it on the next reap confirmation, which would credit an attune this round does not carry).
  d.state.attunePending = nil
  if r.instill then d.selections.instill, d.selections.venom, d.selections.useTimeloop = r.instill, r.venom, r.loop == true end
  for i = 1, #lines do send(lines[i]) end

  -- Stamped at the send: ASSESS/CONTEMPLATE are a rate limit. A dictate is not stamped: the game's refusal line
  -- (trigger 485) clears the mana reading, and an unexecuted dictate may go again.
  local g, tl = depthswalkerGroup.ledger(), low(target)
  if r.assess then g.assessAt[tl] = now() end
  if r.contemplate then g.contemplateAt[tl] = now() end
  depthswalkerGroup.echo("<white>" .. r.rung .. "<grey> | " .. r.reason)
end
