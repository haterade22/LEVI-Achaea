--[[mudlet
type: script
name: Mnemosyne Commands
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
    MNEMOSYNE RUN TRACKER - COMMAND DISPATCH
    ============================================================================
    Backs the `mnem` alias. Provides config commands plus manual overrides for
    every endpoint (which double as test tools and a fallback when game wording
    changes).

    Depends on 001_HTTP_Client.lua and 002_Reporter_API.lua.
    ============================================================================
]]--

ataxia.mnemosyne = ataxia.mnemosyne or {}
local M = ataxia.mnemosyne

function M.status()
  local c = M._cfg()
  M.echo("<gold>Mnemosyne Run Tracker")
  cecho("\n  <NavajoWhite>URL:        <grey>" .. M._baseUrl())
  cecho("\n  <NavajoWhite>Token:      " .. (M._hasToken() and "<green>set" or "<indian_red>not set"))
  cecho("\n  <NavajoWhite>Auto:       " .. (c.enabled and "<green>ON" or "<grey>off"))
  cecho("\n  <NavajoWhite>Contemplate:" .. (c.contemplate and " <green>ON" or " <grey>off"))
  -- WHAT WE ACTUALLY SEND AS CLASS/RACE (v4.7.278). These have ridden `/boons_offered` since
  -- v4.7.220 -- top-level optional strings on BoonsOfferedRequest, re-verified against the live
  -- schema 2026-08-20 -- but a missing `gmcp.Char.Status` read OMITS the key rather than sending
  -- "unknown", which is right for the data and invisible to the user. Now it is visible: an
  -- absent read shows as a warning here instead of quietly never being sent.
  if M._charInfo then
    local cls, race = M._charInfo()
    cecho("\n  <NavajoWhite>Class/Race: "
      .. (cls and ("<grey>" .. cls) or "<indian_red>unread")
      .. "<grey> / " .. (race and race or "<indian_red>unread")
      .. "  <DimGrey>(sent with /boons_offered)")
  end
  -- THE QUEUE, BECAUSE A SILENT QUEUE IS WHAT HID A NINE-RUN OUTAGE (v4.7.336). A saved
  -- `_busy = true` held 711 requests with no error to show for it -- nothing failed, nothing was
  -- sent. The only visible tell was `ripple 0` on the Run line below. This line makes it direct.
  if M.queueInfo then
    local qi = M.queueInfo()
    local line = (qi.pending == 0) and "<green>empty" or ("<white>" .. qi.pending .. "<grey> pending")
    if qi.busy then
      line = line .. "<grey>, " .. tostring(qi.head or "?") .. " in flight "
        .. (qi.stale and "<indian_red>" or "<grey>")
        .. (qi.age and string.format("%.1fs", qi.age) or "(no send on record)")
    end
    if qi.replayLeft and qi.replayLeft > 0 then
      line = line .. "<gold>  replaying backlog (" .. qi.replayLeft .. " left)"
    end
    cecho("\n  <NavajoWhite>Queue:      " .. line)
  end
  local r = M.run or {}
  cecho("\n  <NavajoWhite>Run:        "
    .. (r.active and ("<green>active <grey>(ripple " .. tostring(r.ripple or 0)
      .. (r.publicId and (", id " .. tostring(r.publicId)) or "") .. ")") or "<grey>none"))
  -- Read from WADE STATUS (v4.7.278, triggers mnemosyne/075-076). Lives is the number no risk
  -- decision in this package has ever had: HP says how close this FIGHT is to going wrong,
  -- lives says what dying costs.
  if r.lives or r.waveProgress then
    cecho("\n  <NavajoWhite>Lives:      "
      .. (r.lives and ((r.lives <= 1 and "<indian_red>" or "<grey>") .. tostring(r.lives)) or "<grey>?")
      .. (r.waveProgress and ("<grey>   wave " .. tostring(r.waveProgress) .. "%") or ""))
  end
  -- Stilled time remaining (2026-11-30, trigger mnemosyne/116), captured and shown, not wired.
  if r.stilled then
    local st = r.stilled
    cecho("\n  <NavajoWhite>Stilled:    "
      .. (st.secs and ("<grey>" .. M._fmtStilled(st.secs) .. " left")
        or ("<grey>" .. tostring(st.raw) .. " <indian_red>(not parsed)")))
  end
end

function M.help()
  M.echo("<gold>mnem commands:")
  local rows = {
    { "mnem status", "Show config + current run state" },
    { "mnem token <token>", "Save your API token" },
    { "mnem on | off", "Toggle automatic reporting" },
    { "mnem contemplate", "Legacy toggle -- does NOT control what is sent (see mnem status)" },
    { "mnem test", "Ping /health to check connectivity" },
    { "mnem queue [clear]", "Unsent tracker requests by endpoint; `clear` drops them all" },
    { "mnem debug", "Toggle verbose debug echoes" },
    { "mnem map [on|off|status]", "Toggle / diagnose the per-ripple mini-map" },
    { "mnem bonuses [on|off|stat]", "Panel: what this run's boons are actually giving us (stat = re-read STAT)" },
    { "mnem audit [report|reset]", "AUDIT the game's own resistances/crit; baseline + delta" },
    { "mnem explore [on|off|status]", "Auto-sweep the 4x4, clear rooms, stop at the boon screen" },
    { "mnem explore why", "Why is the sweep not moving? Per-exit refusal reasons" },
    { "mnem explore glance [on|off]", "Look before stepping into a never-walked room (lava pass-through)" },
    { "mnem swarm [on|off|assess <n>|deep <r> <n>|icewall|leap|fly|kite|panic|escape|panicat|escapeat|recoverat]", "Multi-mob tactics + low-HP escape (fly/retreat instead of shield-in-place)" },
    { "mnem swarm magikite [on|off]", "Magi in danger: cast (stormhammer at 3+, staffcast at 1-2), step out, come back" },
    { "mnem swarm hitrun [on|off|from <wade>|hit <health>|rate <pct>]", "Hard hitters (wade 30+, one attack of 4000+; or any wade, the room's denizens took 30% of our health in 6 s): hit, step out, one heal, back in" },
    { "mnem swarm hitrun now", "Hit and run THIS room, by hand (the map's HIT AND RUN button); again = off" },
    { "mnem out", "ESCAPE (the map's button): stop attacking, run to the SAFE room, heal to 85% and cured, go back in; again = cancel" },
    { "mnem swarm greater [on|off|list|add <name>|remove <name>]", "Fight one greater elemental at a time (isolate 2+; glance skips their room)" },
    { "mnem sense", "Fullsense recon of the ripple (Sleuth boon reveals all denizens)" },
    { "mnem cards [on|off|maran <hp%>|seasone <hp%>|matic <n>]", "Legend deck auto-draw (maran/seasone/morimbuul/matic/covenant/xylthus)" },
    { "mnem boons", "This run's claimed boons (local history)" },
    { "mnem boonfill", "BOON CONTEMPLATE boons with no description, then every other boon, stalest first" },
    { "mnem affixes", "This ripple's affixes, each with our response or \"no response\"" },
    { "mnem library", "All-time affix catalogue" },
    { "mnem season [<n>|auto|unseen]", "The tower's season: boons that are new or changed in it, and those not seen in it yet" },
    { "mnem boondb [filter|export|import]", "All-time BOON catalogue (own file; filter matches name, effect or category)" },
    { "mnem advise", "Score the last boon offer against what you hold (defence first) and recommend one" },
    { "mnem capepick [on|off|at <s>|reset <s>|forget]", "Death cape: claim the RECOMMEND <s> s (60) before the stack's reset (180 s told, or measured); bare = status" },
    { "mnem goals", "Combos this climb has started: the final boon, what it does, and the boons still to get" },
    { "mnem combos [filter]", "Boon COMBO recipes: which boons unlock which, and how far along this run is" },
    { "mnem boonweights", "Show the advisor's weights for your class" },
    { "mnem bands [on|off|trial]", "Boon advisor order: kind bands (on), today's score (off), or trial (each wade draws one, only with the wade analysis; else today's order); bare = status" },
    { "mnem boonfill [gaps|all|<n>|unknown|retry <name>|recheck]", "Keep the boon catalogue current via BOON CONTEMPLATE: text, combo status, quote, category (offered boons are contemplated automatically); `unknown` lists names the game refused; `recheck` restarts the cycle" },
    { "mnem quiet [on|off]", "Silence auto boon/affix echoes (still records)" },
    { "mnem start | end", "Manually start / end a run" },
    { "mnem check", "Re-sync with an in-progress run (/run_exists)" },
    { "mnem pause", "Report a pause (/run_pause); the next wade resumes the same run" },
    { "mnem ripple <n>", "Manually report ripple level" },
    { "mnem boss <name>", "Manually report the boss" },
    { "mnem monsters <text>", "Manually report monsters" },
    { "mnem death [killer]", "Manually report a death" },
  }
  for _, row in ipairs(rows) do
    cecho("\n  <a_darkmagenta>" .. row[1] .. "  <grey>-- <NavajoWhite>" .. row[2])
  end
end

-- Resolve an on|off|<other> argument to a boolean: "on" -> true, "off" -> false,
-- anything else -> a plain toggle of `current`. (Avoids the `x and false or y`
-- trap where an "off" branch silently falls through to the toggle.)
function M._toggleState(arg, current)
  if arg == "on" then return true end
  if arg == "off" then return false end
  return not current
end

function M.command(rest)
  rest = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local cmd, arg = rest:match("^(%S*)%s*(.-)$")
  cmd = (cmd or ""):lower()
  local c = M._cfg()

  if cmd == "" or cmd == "status" then
    M.status()
  elseif cmd == "token" then
    if arg == "" then
      M.echo("Usage: mnem token <token>")
    else
      c.token = arg
      ataxia_saveSettings(false)
      M.echo("<green>Token saved.<reset> Use <a_darkmagenta>mnem on<reset> to enable auto-reporting.")
    end
  elseif cmd == "on" then
    c.enabled = true
    ataxia_saveSettings(false)
    M.echo("<green>Automatic reporting ON.")
    -- Resync in case we enabled mid-run. In a climb that we tracked alone the server has no run yet: it gets
    -- one, and ours goes on (v4.7.568; before, the answer "no run" switched our own record off).
    M.runExists(M.run.active and M._reportLocalRun or nil)
  elseif cmd == "off" then
    c.enabled = false
    ataxia_saveSettings(false)
    M.echo("<indian_red>Automatic reporting OFF.")
  elseif cmd == "contemplate" then
    c.contemplate = not c.contemplate
    ataxia_saveSettings(false)
    M.echo("Auto-contemplate " .. (c.contemplate and "<green>ON" or "<grey>off") .. ".")
  elseif cmd == "queue" then
    -- v4.7.336. Bare `mnem queue` shows what is waiting; `clear` is the escape hatch for a backlog
    -- you would rather not send (the default after a reload is to REPLAY it -- see 001).
    if arg == "clear" then
      local n = M.queueClear()
      M.echo("Dropped <white>" .. n .. "<reset> unsent tracker request" .. (n == 1 and "" or "s") .. ".")
    else
      local qi = M.queueInfo()
      if qi.pending == 0 then
        M.echo("Tracker queue is <green>empty<reset>.")
      else
        M.echo("<gold>Tracker queue<reset> -- " .. qi.pending .. " pending"
          .. (qi.busy and (", " .. tostring(qi.head) .. " in flight") or ""))
        local order, counts = M.queueCounts()
        for _, ep in ipairs(order) do
          cecho("\n  <white>" .. string.format("%5d", counts[ep]) .. "  <grey>" .. ep)
        end
      end
    end
  elseif cmd == "debug" then
    c.debug = not c.debug
    M.echo("Debug " .. (c.debug and "<green>ON" or "<grey>off") .. ".")
  elseif cmd == "audit" then
    -- Bare `mnem audit` ASKS the game (the point is a fresh reading); `report` prints what we
    -- already hold without spending a command; `reset` drops the baseline so the next capture
    -- becomes one, which is what you want after joining a run late -- a baseline taken after
    -- boons were claimed measures nothing.
    if arg == "report" then
      if M.auditReport then M.auditReport() end
    elseif arg == "reset" then
      if M.auditSend then M.auditSend(true) end
    else
      if M.auditSend then M.auditSend(false) end
    end
  elseif cmd == "combos" or cmd == "combo" then
    M.reportCombos(arg)
  elseif cmd == "goals" or cmd == "goal" then
    M.reportGoals()
  elseif cmd == "advise" or cmd == "recommend" then
    -- The offer summary on demand (v4.7.327): it also prints by itself after every offer screen.
    local list = (M._lastAdvice and M._lastAdvice.list) or (M.run and M.run.lastOffered)
    if type(list) ~= "table" or #list == 0 then
      M.echo("No boon offer to judge yet.")
    elseif not M.offerSummary(list, { noRecord = true }) then
      M.echo("Nothing to score in the last offer.")
    end
  elseif cmd == "capepick" then
    -- The death cape's pick at the boon screen (021).
    if ataxiaCape and ataxiaCape.command then ataxiaCape.command(arg)
    else M.echo("The death cape module (mnemosyne/021) is not loaded.") end
  elseif cmd == "bands" or cmd == "band" then
    -- The boon advisor's kind bands (014 M.bandRankOn): a saved true / false, or nil = the live trial.
    ataxia.settings = ataxia.settings or {}
    if arg == "on" then ataxia.settings.mnemBandRank = true
    elseif arg == "off" then ataxia.settings.mnemBandRank = false
    elseif arg == "trial" then ataxia.settings.mnemBandRank = nil
    elseif arg ~= "" then return M.echo("Usage: <white>mnem bands [on|off|trial]") end
    if arg ~= "" and ataxia_saveSettings then pcall(ataxia_saveSettings) end
    local set = ataxia.settings.mnemBandRank
    local run = M.run or {}
    -- This wade's arm: the run's copy, or after a reload the history's (007: the arm of the wade that is on, not ended).
    -- The run's copy counts only under the number of this wade (a kept copy of an older wade is no arm: 014 sets both together).
    local h = M.history
    local arm = nil
    if type(h) == "table" and run.bandRankRun == h.run then arm = run.bandRank end   -- not `and ... or nil`: the arm can be false
    local a = type(h) == "table" and type(h.bandArm) == "table" and h.bandArm or nil
    if arm == nil and a and a.run == h.run and not a.ended and type(a.arm) == "boolean" then arm = a.arm end
    -- The same in-wade test as 014 M.bandRankOn: outside a wade the next wade may get today's sort.
    if not (run.active or (ataxiaBasher and ataxiaBasher.inMnemosyne)) then arm = nil end
    local trialOn = false
    if set == nil then
      local R = ataxiaWades
      local okI, ins = false, nil
      if R and R.insights then okI, ins = pcall(R.insights) end
      trialOn = arm ~= nil or (okI and type(ins) == "table" and type(ins.bstat) == "table")   -- 014: a stored arm is read first
    end
    M.echo("Boon advisor order: <white>" .. (set == true and "kind bands (on)" or set == false and "today's score (off)"
      or (trialOn and "the trial: each wade draws kind bands or today's score at its first boon screen"
        or "today's score (the trial runs only with the wade analysis; <white>mnem bands on<reset> turns the bands on)")) .. "<reset>"
      .. ((set == nil and trialOn and arm ~= nil) and (" <grey>(this wade: " .. (arm and "on" or "off") .. ")") or "")
      .. ". <grey>Bands: health 5 > legendary 4 > defence 3 > immunity 2 > other 1; costly 0.5, dead 0 (docs: mnemosyne README).")
  elseif cmd == "boonweights" or cmd == "weights" then
    local W, class = M.boonWeights()
    local keys = {}
    for k in pairs(W) do keys[#keys + 1] = k end
    table.sort(keys)
    M.echo("<gold>Boon advisor weights<reset> -- " .. (class or "no class")
      .. ((class and M.BOON_CLASS_WEIGHTS[class]) and " (class overrides on)" or " (default: defence first)"))
    for _, k in ipairs(keys) do
      local v = W[k]
      if type(v) == "table" then
        local sub = {}
        for sk in pairs(v) do sub[#sub + 1] = sk end
        table.sort(sub)
        for i, sk in ipairs(sub) do sub[i] = sk .. "=" .. tostring(v[sk]) end
        v = table.concat(sub, " ")
      end
      cecho("\n  <cyan>" .. k .. "<reset>  " .. tostring(v))
    end
  elseif cmd == "bonuses" or cmd == "bonus" then
    -- Bare `mnem bonuses` REPORTS rather than toggling, unlike `mnem map`. The panel is a
    -- reference surface you leave up or down for a whole session, so making the bare word flip
    -- it would be the wrong default -- and the console report is the useful answer to someone
    -- who just wants to look once. `on`/`off` do the toggling explicitly.
    local B = ataxia.mnemosyne.bonuses
    if B then
      if arg == "on" or arg == "off" then
        if B.toggle then B.toggle(arg == "on") end
      elseif arg == "stat" then
        -- Re-read our stats now (v4.7.427): the per-unit damage boons are scaled by them.
        if ataxia.mnemosyne._statCheck then ataxia.mnemosyne._statCheck(true) end
      elseif B.report then
        B.report()
      end
    end
  elseif cmd == "map" then
    if ataxia.mnemosyne.map then
      if arg == "status" and ataxia.mnemosyne.map.status then
        ataxia.mnemosyne.map.status()
      elseif ataxia.mnemosyne.map.toggle then
        local state -- nil => toggle
        if arg == "on" then state = true elseif arg == "off" then state = false end
        ataxia.mnemosyne.map.toggle(state)
      end
    end
  elseif cmd == "out" or cmd == "escape" then
    -- 2026-12-04: the ESCAPE button of the ripple map, typed (mnemosyne/009 S.playerOut). Again = cancel.
    if M.swarm and M.swarm.playerOut then
      M.swarm.playerOut()
      if M.map and M.map.refreshButtons then M.map.refreshButtons() end
    else
      M.echo("Swarm tactics module not loaded.")
    end
  elseif cmd == "test" or cmd == "health" then
    M.testHealth()
  elseif cmd == "start" then
    M.startRun()
  elseif cmd == "end" then
    M.endRun()
  elseif cmd == "check" then
    M.runExists()
  -- The manual override for /run_pause. Every other reporter endpoint has one, as a test tool
  -- and as the fallback for when game wording changes -- and the pause is driven by a single
  -- exact trigger line, so it is the endpoint most exposed to a wording change.
  -- Sets the local resume flag too, so a manual pause behaves exactly like the trigger.
  elseif cmd == "pause" then
    M.onRunPause()
  elseif cmd == "ripple" then
    local n = tonumber(arg)
    if not n or n ~= math.floor(n) then M.echo("Usage: mnem ripple <whole number>") else M.setRipple(n) end
  elseif cmd == "boss" then
    if arg == "" then M.echo("Usage: mnem boss <name>") else M.reportBoss(arg) end
  elseif cmd == "monsters" then
    if arg == "" then M.echo("Usage: mnem monsters <text>") else M.reportMonsters(arg) end
  elseif cmd == "death" then
    M.reportDeath(arg)
  elseif cmd == "explore" then
    local sub, subarg = arg:match("^(%S*)%s*(.-)$")
    if arg == "off" then M.exploreOff()
    elseif arg == "status" then M.exploreStatus()
    elseif arg == "why" then M.exploreWhy()
    elseif arg == "on" then M.exploreOn()
    elseif sub == "glance" then
      -- v4.7.319: the field existed since v4.7.318 with no in-game writer. Persisted config.
      ataxia.settings = ataxia.settings or {}
      ataxia.settings.reporting = ataxia.settings.reporting or {}
      local cur = ataxia.settings.reporting.glance ~= false
      ataxia.settings.reporting.glance = M._toggleState(subarg, cur)
      if ataxia_saveSettings then ataxia_saveSettings(false) end
      M.echo("Explore glance recon: " .. (ataxia.settings.reporting.glance and "ON" or "OFF")
        .. " (look before stepping into a never-walked room; plans the lava pass-through door).")
    else M.exploreToggle() end
  elseif cmd == "swarm" then
    local S = M.swarm
    if not S then
      M.echo("Swarm tactics module not loaded.")
    else
      local sc = S._cfg()
      local sub, rest2 = arg:match("^(%S*)%s*(.-)$")
      sub = (sub or ""):lower()
      if sub == "on" or sub == "off" then
        sc.enabled = (sub == "on")
        ataxia_saveSettings(false)
        M.echo("Swarm tactics " .. (sc.enabled and "<green>ON" or "<indian_red>OFF") .. ".")
      elseif sub == "assess" then
        local n = tonumber(rest2)
        if n and n >= 2 then
          sc.threshold = n
          ataxia_saveSettings(false)
          M.echo("Swarm assess threshold: <cyan>" .. n .. "<reset> denizens.")
        else
          M.echo("Usage: mnem swarm assess <n>  (n >= 2)")
        end
      elseif sub == "deep" then
        local r, n = rest2:match("^(%d+)%s+(%d+)$")
        if r then
          sc.deepAt, sc.deepThreshold = tonumber(r), tonumber(n)
          ataxia_saveSettings(false)
          M.echo("Deep threshold: ripple >= " .. r .. " -> assess at <cyan>" .. n .. "<reset>.")
        elseif rest2 == "off" then
          sc.deepAt, sc.deepThreshold = nil, nil
          ataxia_saveSettings(false)
          M.echo("Depth-scaled threshold <grey>off<reset> (flat " .. sc.threshold .. ").")
        else
          M.echo("Usage: mnem swarm deep <ripple> <n>  |  mnem swarm deep off")
        end
      elseif sub == "greater" then
        -- v4.7.431: one greater elemental at a time. Built-in: any "greater <kind> elemental";
        -- `add` puts other names (plain text, any part of the name) on the same rule.
        local verb, what = rest2:match("^(%S*)%s*(.-)$")
        verb = (verb or ""):lower()
        if type(sc.greaterExtra) ~= "table" then sc.greaterExtra = {} end
        if verb == "add" and what ~= "" then
          sc.greaterExtra[#sc.greaterExtra + 1] = what:lower()
          ataxia_saveSettings(false)
          M.echo("Isolated like a greater elemental: <cyan>" .. what:lower() .. "<reset>.")
        elseif verb == "remove" and what ~= "" then
          for i = #sc.greaterExtra, 1, -1 do
            if sc.greaterExtra[i] == what:lower() then table.remove(sc.greaterExtra, i) end
          end
          ataxia_saveSettings(false)
          M.echo("Removed: <cyan>" .. what:lower() .. "<reset>.")
        elseif verb == "list" then
          M.echo("One at a time: any 'greater (any kind) elemental'"
            .. (#sc.greaterExtra > 0 and (", plus: " .. table.concat(sc.greaterExtra, ", ")) or "") .. ".")
        elseif verb == "" or verb == "on" or verb == "off" then
          sc.greater = M._toggleState(verb, sc.greater ~= false)
          ataxia_saveSettings(false)
          M.echo("Greater elementals one at a time: " .. (sc.greater and "<green>ON" or "<grey>off") .. ".")
        else
          M.echo("Usage: mnem swarm greater [on|off|list|add <name>|remove <name>]")
        end
      elseif sub == "icewall" or sub == "leap" or sub == "fly" or sub == "kite" or sub == "panic" or sub == "escape" then
        sc[sub] = M._toggleState(rest2, sc[sub])
        ataxia_saveSettings(false)
        M.echo(sub .. " " .. (sc[sub] and "<green>ON" or "<grey>off") .. ".")
      elseif sub == "panicat" then
        local n = tonumber(rest2)
        if n and n >= 5 and n <= 90 then
          sc.panicAt = n
          ataxia_saveSettings(false)
          M.echo("Roll Hide panic threshold: <cyan>" .. n .. "%<reset> hp.")
        else
          M.echo("Usage: mnem swarm panicat <hp%>  (5-90)")
        end
      elseif sub == "panichp" then
        -- ABSOLUTE hp floor, alongside the percentage: 40% says "this fight is going badly",
        -- a raw number says "the next hit can kill me". Whichever line is crossed first
        -- triggers the tumble. 0/off uses the percentage alone.
        local n = tonumber(rest2)
        if rest2 and (rest2:lower() == "off" or n == 0) then
          sc.panicHp = 0
          ataxia_saveSettings(false)
          M.echo("Roll Hide absolute hp floor: <grey>off<reset> (percentage only).")
        elseif n and n > 0 then
          sc.panicHp = n
          ataxia_saveSettings(false)
          M.echo("Roll Hide panic floor: <cyan>" .. n .. "<reset> hp (or <cyan>"
            .. tostring(sc.panicAt) .. "%<reset>, whichever comes first).")
        else
          M.echo("Usage: mnem swarm panichp <hp|off>")
        end
      elseif sub == "escapeat" then
        local n = tonumber(rest2)
        if n and n >= 5 and n <= 90 then
          sc.escapeAt = n
          ataxia_saveSettings(false)
          M.echo("Low-HP escape threshold: <cyan>" .. n .. "%<reset> hp.")
        else
          M.echo("Usage: mnem swarm escapeat <hp%>  (5-90)")
        end
      elseif sub == "magikite" then
        -- v4.7.530: the Magi kite (mnemosyne/018): cast, step out, come back, below the escape line.
        local v = (rest2 or ""):lower()
        if v == "on" or v == "off" then
          sc.magiKite = (v == "on")
          ataxia_saveSettings(false)
        end
        local K = M.magiKite
        M.echo("Magi kite " .. ((sc.magiKite == false) and "<indian_red>OFF" or "<green>ON") .. "<reset> -- "
          .. ((K and K.status) and K.status() or "module not loaded") .. ".")
      elseif sub == "hitrun" then
        -- 2026-12-01: hit and run where the denizens hit hard (mnemosyne/009 S._maybeHitRun).
        local verb, val = (rest2 or ""):match("^(%S*)%s*(.-)$")
        verb = (verb or ""):lower()
        local n = tonumber(val)
        if verb == "on" or verb == "off" then
          sc.hitRun = (verb == "on")
          ataxia_saveSettings(false)
        elseif verb == "from" and n and n >= 1 then
          sc.hitRunFrom = math.floor(n)
          ataxia_saveSettings(false)
        elseif verb == "hit" and n and n >= 500 then
          sc.hitRunHit = math.floor(n)
          ataxia_saveSettings(false)
        elseif verb == "rate" and n and n >= 0 and n <= 100 then
          -- 2026-12-04: the room rate (S.noteRoomHit): the denizens' damage here in 6 s, % of max health. 0 = off.
          sc.hitRunRate = math.floor(n)
          ataxia_saveSettings(false)
        elseif verb == "now" then
          -- 2026-12-04: the HIT AND RUN button of the ripple map, typed: this room, again = off.
          if S.hitRunToggle then S.hitRunToggle() end
          if M.map and M.map.refreshButtons then M.map.refreshButtons() end
          return
        elseif verb ~= "" then
          M.echo("Usage: mnem swarm hitrun [on|off|now|from <wade>|hit <health>|rate <pct>]  (hit >= 500, rate 0-100, 0 = off)")
        end
        local hc = S._cfg()
        local rate = (S._hitRunRateBar and S._hitRunRateBar()) or 0
        M.echo("Hit and run " .. ((hc.hitRun == false) and "<indian_red>OFF" or "<green>ON") .. "<reset> -- from wade <cyan>"
          .. tostring(hc.hitRunFrom) .. "<reset>, in a room where one attack took <cyan>" .. tostring(hc.hitRunHit)
          .. "<reset> health or more; at any wade, in a room whose denizens took <cyan>"
          .. (rate > 0 and (rate .. "%") or "(off)") .. "<reset> of our health in "
          .. tostring((S.hitRunRateWindow and S.hitRunRateWindow()) or 6) .. " s: hit, step out, one heal, back in."
          .. " <grey>mnem swarm hitrun now<reset> = this room, by hand.")
      elseif sub == "recoverat" then
        local n = tonumber(rest2)
        if n and n >= 30 and n <= 100 then
          sc.recoverAt = n
          ataxia_saveSettings(false)
          M.echo("Recovery hover lands at: <cyan>" .. n .. "%<reset> hp.")
        else
          M.echo("Usage: mnem swarm recoverat <hp%>  (30-100)")
        end
      else
        S.status()
      end
    end
  elseif cmd == "sense" then
    if M.swarm and M.swarm.sense then M.swarm.sense("manual") else M.echo("Swarm module not loaded.") end
  elseif cmd == "boons" then
    M.reportBoons()
  elseif cmd == "boonfill" then
    -- `mnem boonfill` takes a batch; `mnem boonfill all` is the deliberate opt-in for a quiet
    -- moment, and `mnem boonfill gaps` just names what is missing without spending a command.
    local retry = arg:match("^retry%s+(.+)$")
    -- `recheck` (v4.7.322): the combo-status pass asks each boon ONCE (`comboChecked`). After the
    -- game changes boons, this lets it ask again; the answers already learned are kept until a
    -- contemplate says otherwise.
    if arg == "recheck" then
      local n = M.boonRecheck and M.boonRecheck() or 0
      return M.echo("Restarted the contemplate cycle for <cyan>" .. n .. "<grey> boon(s); <cyan>mnem boonfill<grey> asks them again.")
    end
    if arg == "gaps" or arg == "list" then
      local gaps = M.boonGaps and M.boonGaps() or {}
      if #gaps == 0 then
        M.echo("Boon catalogue has no gaps.")
      else
        M.echo("<gold>Boon catalogue gaps<reset> -- " .. #gaps .. " name(s) with no text:")
        for _, n in ipairs(gaps) do cecho("\n  <cyan>" .. n .. "<reset>") end
        cecho("\n  <grey>mnem boonfill<reset> takes the first " .. (M.BOON_FILL_BATCH or 8)
          .. "; <grey>mnem boonfill all<reset> takes them all.\n")
      end
      -- The contemplate cycle (v4.7.322, v4.7.324): every described boon, stalest first. Counted,
      -- not listed -- it is the whole library.
      local metaGaps = M.boonMetaGaps and M.boonMetaGaps() or {}
      if #metaGaps > 0 then
        local never = 0
        for _, n in ipairs(metaGaps) do
          local rec = M.boonInfo and M.boonInfo(n)
          if type(rec) == "table" and not rec.contemplatedAt and not rec.comboChecked then never = never + 1 end
        end
        M.echo(#metaGaps .. " described boon(s) in the contemplate cycle, " .. never
          .. " never contemplated -- queued after any gaps above, stalest first.")
      end
      local unk = {}
      for n in pairs((M.history and M.history.boonUnknown) or {}) do unk[#unk + 1] = n end
      if #unk > 0 then
        table.sort(unk)
        cecho("\n  <red>" .. #unk .. " name(s) the game does not recognise<reset> (mnem boonfill unknown)\n")
      end
    elseif arg == "unknown" then
      -- Names BOON CONTEMPLATE refused. These are OUR spellings being wrong, not the game's
      -- holes; correct the seed and `mnem boonfill retry <name>`.
      local unk = {}
      for n in pairs((M.history and M.history.boonUnknown) or {}) do unk[#unk + 1] = n end
      table.sort(unk)
      -- The v4.7.328 repair, said out loud once: a silent change to this list is
      -- indistinguishable from data loss.
      if M._boonUnknownCleared then
        M.echo("<grey>Cleared <cyan>" .. M._boonUnknownCleared .. "<grey> name(s) recorded under the"
          .. " old rule, which blacklisted a boon whenever the offer screen closed before we could"
          .. " contemplate it. They will be asked about again.")
      end
      if #unk == 0 then
        M.echo("No boon names refused by the game.")
      else
        M.echo("<red>Boon names the game does not recognise<reset> -- " .. #unk .. ":")
        for _, n in ipairs(unk) do cecho("\n  <cyan>" .. n .. "<reset>") end
        cecho("\n  <grey>Fix the spelling in 010_Boon_Seed.lua, then mnem boonfill retry <name>.<reset>\n")
      end
    elseif retry then
      if M.boonUnknownRetry and M.boonUnknownRetry(retry) then
        M.echo("'<cyan>" .. retry .. "<reset>' will be contemplated again.")
      else
        M.echo("'" .. tostring(retry) .. "' is not on the refused list (mnem boonfill unknown).")
      end
    else
      M.boonFill(arg ~= "" and arg or nil)
    end
  elseif cmd == "affixes" then
    -- v4.7.511: each affix with our response (registry 017).
    if M.reportAffixRegistry then M.reportAffixRegistry() else M.reportAffixes() end
  elseif cmd == "library" then
    M.reportLibrary()
  elseif cmd == "season" then
    M.seasonCommand(arg)
  elseif cmd == "boondb" or cmd == "db" then
    -- `mnem boondb` view / filter, `export`, `import`. The catalogue is the one thing here
    -- that cannot be rebuilt (a description is shown once, on the offer screen), so it gets
    -- its own file and its own commands rather than living only inside run history.
    local sub = (arg or ""):match("^(%S*)")
    if sub == "export" or sub == "save" then
      if M._boonDbSave() then
        local st = M.boonDbStats()
        M.echo("Boon database <green>saved<reset> -- " .. st.total .. " boons to mnemosyne_boons.lua.")
      else
        M.echo("<indian_red>Could not save<reset> the boon database.")
      end
    elseif sub == "import" or sub == "load" then
      local added, enriched = M._boonDbLoad()
      M.echo("Boon database loaded -- <green>" .. added .. "<reset> new, <cyan>" .. enriched
        .. "<reset> filled in. (A merge: an import can only ever add.)")
    else
      M.reportBoonDb(arg)
    end
  elseif cmd == "cards" then
    -- Legend deck auto-draw (basher/010). Conditions are fixed by the card's
    -- effect; only the three thresholds and the master switch are tunable.
    local lc = ataxiaBasher and ataxiaBasher.mnemLdeck
    if not lc then
      M.echo("Legend deck layer not loaded.")
    else
      local sub, rest2 = arg:match("^(%S*)%s*(.-)$")
      sub = (sub or ""):lower()
      if sub == "on" or sub == "off" then
        lc.enabled = (sub == "on")
        ataxia_saveSettings(false)
        M.echo("Legend deck auto-draw " .. (lc.enabled and "<green>ON" or "<indian_red>OFF") .. ".")
      elseif sub == "maran" or sub == "seasone" then
        local n = tonumber(rest2)
        if n and n >= 5 and n <= 90 then
          lc[sub .. "At"] = n
          ataxia_saveSettings(false)
          M.echo(sub .. " draws at <cyan>" .. n .. "%<reset> hp.")
        else
          M.echo("Usage: mnem cards " .. sub .. " <hp%>  (5-90)")
        end
      elseif sub == "matic" then
        local n = tonumber(rest2)
        if n and n >= 2 then
          lc.maticAt = n
          ataxia_saveSettings(false)
          M.echo("matic draws at <cyan>" .. n .. "<reset>+ denizens.")
        else
          M.echo("Usage: mnem cards matic <n>  (n >= 2)")
        end
      elseif ataxiaBasher_mnemLdeckStatus then
        ataxiaBasher_mnemLdeckStatus()
      end
    end
  elseif cmd == "quiet" then
    c.quiet = M._toggleState(arg, M._quiet())
    ataxia_saveSettings(false)
    M.echo("Quiet mode " .. (c.quiet and "<green>ON <grey>(auto boon/affix echoes silenced; still recording)" or "<grey>off") .. ".")
  else
    M.help()
  end
end
