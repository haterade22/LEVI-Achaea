-- Real trigger and target-switch regressions for .tmp/bp/desitru.log.
-- Break-backs: remove marker -> own-line test; restore heldAt clear -> mixed-queue test;
-- remove the yourself guard -> both damage-pattern tests send pt and call addHit.
local before = {}
for k, v in pairs(_G) do before[k] = v end
local oldTitle = string.title
local ok, err = pcall(function()
local TL = dofile("src_new/tests/trigger_lib.lua")
local S = "src_new/scripts/levi_ataxia/levi/ataxia/"
local T = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local MARK = T .. "highlighting/081_Own_Attack_Marker.lua"
local LIMB = T .. "limb/004_dealt_limb_damage.lua"
local HELD = T .. "001_QUEUE_COLOR_BALANCE.lua"
local RAN = T .. "clean-up/001_Queue_Scanning.lua"
local ADDED = T .. "mnemosyne/114_Escape_Move_Answer.lua"
local CLEAR = RAN
local BASH_CLEAR = T .. "clean-up/016_Bash_Queue_Cleared.lua"
local sent, echoed, inserted, highlights, hits, timers, aliases, saves, handlers, handlerCounts, cursorEnd

local function noop() end
local function fresh()
  sent, echoed, inserted, highlights, hits, timers, aliases, saves = {}, {}, {}, {}, {}, {}, {}, 0
  handlers, handlerCounts, cursorEnd = {}, {}, false
  ataxia = { settings = { separator = ";" }, afflictions = {}, vitals = { knight = "Two Handed" },
    playersHere = { "Eoka", "Dunn", "Desitru", "Titonus" } }
  ataxiaTemp = { class = "Runewarden" }
  gmcp = { Room = { Players = { {name = "Eoka"}, {name = "Dunn"}, {name = "Desitru"}, {name = "Titonus"} } },
    Char = { Status = { class = "Runewarden" } } }
  target, matches, line = "Eoka", {}, ""
  ataxiaBasher, ataxiaTables, tAffs, tBals = { enabled = false }, { limbData = {} }, {}, {}
  pariah, magi, rw2h, zgui, target_calling, kelpDisambiguateTimer = nil, nil, nil, nil, false, nil
  partyrelay = true
  lb = { resetAll = noop, addHit = function(...) hits[#hits + 1] = {...} end }
  send = function(cmd) sent[#sent + 1] = cmd end
  ataxia_rawSend = send
  ataxiaEcho = function(text) echoed[#echoed + 1] = text end
  getEpoch = function() return 100 end
  tempTimer = function(delay, fn) timers[#timers + 1] = fn; return #timers end
  tempAlias = function(pattern, fn) aliases[pattern] = fn; return 1 end
  killAlias, killTimer, disableTimer, deleteFull, enableTrigger, disableTrigger = noop, noop, noop, noop, noop, noop
  registerAnonymousEventHandler = function(ev, fn)
    handlers[ev] = fn; handlerCounts[ev] = (handlerCounts[ev] or 0) + 1; return ev
  end
  killAnonymousEventHandler = function(id) handlers[id] = nil; handlerCounts[id] = handlerCounts[id] - 1 end
  raiseEvent = noop
  ataxia_saveSettings = function() saves = saves + 1 end
  ataxia_isClass = function() return false end
  resetStatesV3, setafflictionstackslevi, twohanded_resetFractures = noop, noop, noop
  ataxia_relayLimbHits, queue_Scan, ataxiaWades = function() return true end, noop, nil
  getLineNumber = function() return 23 end
  moveCursor = function(col, row) assert(col == 0 and row == 23, "prefix must start this line") end
  moveCursorEnd = function() cursorEnd = true end
  insertText = function(text) inserted[#inserted + 1] = text end
  leviHighlight = function(family, text) highlights[#highlights + 1] = {family, text} end
  string.title = function(s) return (s:gsub("^%l", string.upper)) end
  dofile(S .. "ataxia/003_Queueing_Related.lua")
  dofile(S .. "016_Targeting_Functions.lua")
end

local function flush()
  local pending = timers
  timers = {}
  for _, fn in ipairs(pending) do fn() end
end
local function runTrigger(path, text)
  local m = TL.captures(TL.patterns(path), text)
  if not m then return false, "pattern did not match" end
  matches, line = m, text
  dofile(path)
  return true
end
local function held(cmd)
  assert(runTrigger(HELD, cmd .. " was added to your balance queue."))
end
local function switch(name)
  matches = { "t " .. name, name }
  switchTarget(name)
  flush()
end
local function count(list, text)
  local n = 0
  for _, value in ipairs(list) do if value == text then n = n + 1 end end
  return n
end
local function hasEcho(text)
  for _, value in ipairs(echoed) do if value:find(text, 1, true) then return true end end
  return false
end
local function runLimb(text)
  -- trigger_lib has no named-group support. Preserve the real patterns and give their
  -- captures the same names Mudlet supplies; the extra possessive in pattern 2 is unnamed.
  for i, pattern in ipairs(TL.patterns(LIMB)) do
    pattern.pat = pattern.pat:gsub("%(%?<%w+>", "(")
    local m = TL.captures({pattern}, text)
    if m then
      if i == 1 then m.amount, m.name, m.limb = m[2], m[3], m[4]
      else m.name, m.amount, m.limb = m[2], m[3], m[5] end
      matches, line = m, text
      dofile(LIMB)
      flush()
      return
    end
  end
  error("no real limb pattern matched " .. text)
end

describe("our attack prefix", function()
  it("marks Desitru (log 1485), with only the prefix in LANDED", function()
    fresh()
    assert(runTrigger(MARK, "Bracing your feet, you lunge upward at Desitru with Apocalypse, a blackrock sword of black-hued steel."))
    expect(table.concat(inserted)).toBe(">> ")
    expect(#highlights).toBe(1)
    expect(highlights[1][1]).toBe("landed")
    expect(highlights[1][2]).toBe(">> ")
  end)
  it("does not mark them on us, a groupmate, chat, or an unnamed victim", function()
    fresh()
    expect(TL.captures(TL.patterns(MARK),
      "Lightning-quick, Titonus jabs Dunn with an ancient scimitar.")).toBeNil()
    for _, text in ipairs({
      "Desitru swings his shield around, smashing your temple with a backhanded blow.", -- log 4
      "Lightning-quick, Titonus jabs Dunn with an ancient scimitar.", -- log 1524
      '(Party): Titonus says, "you lunge at Desitru."',
      'You tell Desitru, "Attack Dunn."',
      "You lunge upward at a rat.",
      "Desitru dodges as you lunge upward at Dunn.",
      "Young Desitru waits.",
      "You lunge upward at Eokara.",
    }) do runTrigger(MARK, text) end
    expect(#inserted).toBe(0)
  end)
  it("treats you as a word at punctuation boundaries (synthetic boundary fixture)", function()
    fresh()
    runTrigger(MARK, "Swiftly (as you, the attacker, advance), you strike Desitru.")
    expect(#inserted).toBe(1)
  end)
  it("uses the target when GMCP is absent and has a saved default-on switch", function()
    fresh()
    gmcp.Room, target = nil, "Desitru"
    runTrigger(MARK, "You strike Desitru.")
    expect(#inserted).toBe(1)
    local toggle = aliases["^levi attackmark(?: (on|off))?$"]
    assert(toggle, "the real switch must be registered")
    matches = { "levi attackmark off", "off" }; toggle()
    expect(ataxia.settings.attackmark).toBe(false)
    runTrigger(MARK, "You strike Desitru.")
    expect(#inserted).toBe(1)
    matches = { "levi attackmark on", "on" }; toggle()
    expect(saves).toBe(2)
    runTrigger(MARK, "You strike Desitru.")
    expect(#inserted).toBe(2)
  end)

  it("A1: perception, passive hits and another actor's clause are not our attacks", function()
    fresh()
    for _, text in ipairs({
      "You suddenly perceive the vague outline of an aura of rebounding around Eoka.", -- desitru.log:53
      "You are struck by Desitru.", -- synthetic passive grammar
      "As you stumble, Desitru slashes you.", -- synthetic subject boundary
      "You see Desitru strike Dunn.", -- synthetic perception
      "You tell Desitru to attack Dunn.", -- synthetic unquoted chat
    }) do runTrigger(MARK, text) end
    expect(#inserted).toBe(0)
  end)

  it("A1: live room membership wins over the old snapshot and excludes ourselves", function()
    fresh()
    gmcp.Char.Status.name = "Leviticus"
    gmcp.Room.Players = { { name = "Leviticus" }, { name = "Departed" } }
    ataxia.playersHere = { "Newcomer" }
    runTrigger(MARK, "You strike Newcomer.")
    expect(#inserted).toBe(1)
    runTrigger(MARK, "You strike Departed.")
    runTrigger(MARK, "You strike Leviticus.")
    expect(#inserted).toBe(1)
  end)

  it("A6: routine curing and recovery never dispatch the marker body", function()
    fresh()
    for _, text in ipairs({ "Desitru moves in to engage you.", "You eat a calamine crystal.",
      "You have recovered balance on all limbs.", "You suddenly perceive an aura around Eoka." }) do
      expect(TL.captures(TL.patterns(MARK), text)).toBeNil()
    end
  end)

  it("A1: active phrases from the existing cross-class attack triggers still mark attempts", function()
    -- basher/337_Our_Attacks.lua and 338_Our_Attacks_2.lua, with fixture names/weapons.
    for _, text in ipairs({
      "You rip into Desitru with your massive, deadly claws.",
      "Lightning-quick, you jab Desitru with a rapier.",
      "You slash into Desitru with a sword.",
      "You slip behind Desitru and garrote him with your whip.",
      "You point a staff at Desitru and he screams in pain as his skin begins to freeze and crack.",
      "You utter a prayer and smite Desitru with a mace.",
      "You stare at Desitru, giving him the evil eye. Blood begins to flow from his pores.",
      "You reach out with your mind, tightening its grip around Desitru to crush the life out of him.",
      "You conjure a blade of ice and send it to lacerate the flesh of Desitru.",
      "With expert precision, you draw Blazing Flames from its scabbard and unleash a vicious slash towards Desitru.",
      "Whirling a staff in a tight arc, you bring the weapon around to crash into the side of the head of Desitru.",
      "Stepping forward, you continue the motion of your initial thrust, performing a second quick jab at Desitru.",
    }) do
      fresh()
      assert(runTrigger(MARK, text), "missing active attack phrase: " .. text)
      expect(#inserted).toBe(1)
    end
  end)

  it("A11: the marker restores the cursor and survives a missing highlight helper", function()
    fresh()
    runTrigger(MARK, "You strike Desitru.")
    expect(cursorEnd).toBe(true)
    leviHighlight = nil
    local fine = pcall(runTrigger, MARK, "You strike Desitru.")
    expect(fine).toBe(true)
  end)

  it("A12: bare attackmark input reaches usage without saving a setting", function()
    fresh()
    local pattern = "^levi attackmark(?: (on|off))?$"
    local m = TL.captures({ { pat = pattern, type = 1 } }, "levi attackmark")
    assert(m and aliases[pattern], "bare input must reach the alias")
    matches = m; aliases[pattern]()
    assert(hasEcho("Use levi attackmark on|off."))
    expect(saves).toBe(0)
  end)
end)

describe("observed game queue on target changes", function()
  it("clears three held Eoka attacks through the real target setter, raw mode", function()
    fresh()
    held("underhand eoka"); held("underhand eoka"); held("underhand eoka")
    switch("Dunn")
    expect(count(sent, "clearqueue all")).toBe(1)
    assert(hasEcho("target is Dunn: cleared 3 queued attacks on Eoka"))
    expect(#ataxiaTemp.attackQueue.entries).toBe(0)
    expect(ataxia.attackQueue).toBeNil()
  end)
  it("keeps a mixed queue and warns, including when the old alias clear is enabled", function()
    for _, mode in ipairs({"raw", "alias"}) do
      fresh()
      gmcp.Char.Status.class = "Monk"
      ataxia.settings.roundDelivery = { monk = mode }
      held("underhand eoka"); held("tumble sw")
      switch("Dunn")
      expect(count(sent, "clearqueue all")).toBe(0)
      assert(hasEcho("queue kept") and hasEcho("Eoka"), "mixed queue needs a warning")
      expect(#ataxiaTemp.attackQueue.entries).toBe(2)
    end
  end)
  it("drops only one duplicate when it runs and warns once after a switch", function()
    fresh()
    held("underhand eoka"); held("underhand eoka"); held("tumble sw")
    switch("Dunn")
    echoed = {}
    runTrigger(RAN, "[System]: Running queued balance command: UNDERHAND EOKA")
    expect(#echoed).toBe(0) -- the system line is gagged; echo after its trigger pass
    flush()
    expect(#ataxiaTemp.attackQueue.entries).toBe(2)
    expect(#echoed).toBe(1)
    assert(hasEcho("queued attack on Eoka ran; your target is Dunn"))
    assert(echoed[1]:find("<magenta>", 1, true))
    expect(echoed[1]:find("<b>", 1, true)).toBeNil()
    expect(echoed[1]:find("</b>", 1, true)).toBeNil()
  end)
  it("also warns for a late run after we sent clearqueue all", function()
    fresh(); held("underhand eoka"); switch("Dunn"); echoed = {}
    runTrigger(RAN, "[System]: Running queued balance command: UNDERHAND EOKA"); flush()
    assert(hasEcho("queued attack on Eoka ran; your target is Dunn"))
  end)
  it("does not clear the same target or match a longer player's name", function()
    fresh(); held("underhand eoka"); switch("Eoka")
    expect(count(sent, "clearqueue all")).toBe(0)
    fresh(); held("underhand eokara"); switch("Dunn")
    expect(count(sent, "clearqueue all")).toBe(0)
  end)
  it("learns manual clears from the game and does not drop balance on a free clear", function()
    fresh(); held("underhand eoka")
    runTrigger(CLEAR, "[System]: Queued free commands cleared.")
    expect(#ataxiaTemp.attackQueue.entries).toBe(1)
    runTrigger(CLEAR, "[System]: All queued commands cleared.")
    switch("Dunn")
    expect(count(sent, "clearqueue all")).toBe(0)
    fresh(); held("underhand eoka")
    assert(runTrigger(CLEAR, "[System]: Queued balance commands cleared."))
    expect(#ataxiaTemp.attackQueue.entries).toBe(0)
  end)
  it("protects an equilibrium cure observed by the existing 007 handler", function()
    fresh(); held("underhand eoka")
    runTrigger(T .. "007_QUEQUE_COLOR_EQUILIBRIUM.lua", "touch shield was added to your equilibrium queue.")
    switch("Dunn")
    expect(count(sent, "clearqueue all")).toBe(0)
    assert(hasEcho("queue kept"))
  end)
  it("also protects a manually queued escape in the free queue", function()
    fresh(); held("underhand eoka")
    -- Added-line syntax is captured at desitru.log:152 and in kb/mechanics/balance-and-queueing.md:223.
    assert(runTrigger(ADDED, "[System]: Added TUMBLE SW to your free queue."))
    switch("Dunn")
    expect(count(sent, "clearqueue all")).toBe(0)
    assert(hasEcho("queue kept"))
    runTrigger(CLEAR, "[System]: Queued free commands cleared.")
    expect(#ataxiaTemp.attackQueue.entries).toBe(1)
  end)

  it("A2: a free run removes one auto-held command, preferring an exact queue match", function()
    fresh()
    ataxia_roundHeld("touch shield", "equilibrium")
    ataxia_roundHeld("touch shield", "free")
    runTrigger(RAN, "[System]: Running queued free command: TOUCH SHIELD")
    expect(#ataxiaTemp.attackQueue.entries).toBe(1)
    expect(ataxiaTemp.attackQueue.entries[1].queue).toBe("equilibrium")
    runTrigger(RAN, "[System]: Running queued free command: TOUCH SHIELD")
    expect(#ataxiaTemp.attackQueue.entries).toBe(0)
    held("underhand eoka")
    runTrigger(RAN, "[System]: Running queued free command: UNDERHAND EOKA")
    switch("Dunn")
    expect(count(sent, "clearqueue all")).toBe(0)
  end)

  it("A3: a shield sent before its Added reply protects every target-change path", function()
    for _, legacy in ipairs({ false, true }) do
      fresh(); held("underhand eoka")
      gmcp.Char.Status.class = "Monk"
      ataxia.settings.roundDelivery = { monk = "alias" }
      ataxiaTemp.roundSend = { queued = { free = true }, aliases = {}, heldAt = getEpoch() }
      ataxiaTemp.shieldQueuedAt = getEpoch()
      if legacy then ataxia_roundTargetChanged(); flush() else switch("Dunn") end
      expect(count(sent, "clearqueue all")).toBe(0)
      expect(count(sent, "clearqueue free")).toBe(0)
      assert(hasEcho("queue kept"))
    end
  end)

  it("A3: prepended, conditional and multi-word queues protect non-attacks", function()
    for _, text in ipairs({
      "[System]: Prepended TUMBLE SW to your balance queue.",
      "[System]: Added TUMBLE SW to your free!p!w!t queue.",
      "[System]: Added TUMBLE SW to your class balance queue.",
    }) do
      fresh(); held("underhand eoka")
      assert(runTrigger(ADDED, text), "missing queue observation: " .. text)
      switch("Dunn")
      expect(count(sent, "clearqueue all")).toBe(0)
      assert(hasEcho("queue kept"))
    end
  end)

  it("A3: alias fallback preserves a free escape even without an old-target entry", function()
    for _, legacy in ipairs({ false, true }) do
      fresh()
      gmcp.Char.Status.class = "Monk"
      ataxia.settings.roundDelivery = { monk = "alias" }
      ataxiaTemp.roundSend = { queued = { free = true }, aliases = {} }
      runTrigger(ADDED, "[System]: Added TUMBLE SW to your free queue.")
      if legacy then ataxia_roundTargetChanged(); flush() else switch("Dunn") end
      expect(count(sent, "clearqueue free")).toBe(0)
      expect(count(sent, "clearqueue all")).toBe(0)
      assert(hasEcho("queue kept"))
    end
  end)

  it("A4: disconnect, connect, login and reload drop observed queue state without stacking handlers", function()
    for _, event in ipairs({ "sysDisconnectionEvent", "sysConnectionEvent", "logged in", "reload" }) do
      fresh(); held("underhand eoka"); held("tumble sw")
      if event == "reload" then dofile(S .. "ataxia/003_Queueing_Related.lua")
      else assert(handlers[event], "missing lifecycle handler " .. event)() end
      expect(ataxiaTemp.attackQueue).toBeNil()
      for _, name in ipairs({ "sysDisconnectionEvent", "sysConnectionEvent", "logged in" }) do
        expect(handlerCounts[name]).toBe(1)
      end
      switch("Dunn")
      expect(count(sent, "clearqueue all")).toBe(0)
      expect(#ataxiaTemp.attackQueue.entries).toBe(0)
      expect(ataxiaTemp.attackQueue.names.eoka).toBe("Eoka") -- only this switch reintroduced it
    end
  end)

  it("A9: an expired prone shield hold does not block a stale attack clear", function()
    fresh(); held("underhand eoka")
    ataxiaTemp.proneShieldHold = { at = getEpoch() - ataxia_PRONE_SHIELD_HOLD_SECS, upAt = getEpoch() }
    switch("Dunn")
    expect(count(sent, "clearqueue all")).toBe(1)
    expect(ataxiaTemp.proneShieldHold).toBeNil()
  end)

  it("A7: one clear observer and one Added LVMOVE observer preserve the gag and move watch", function()
    fresh()
    local clearLine = "[System]: Queued free commands cleared."
    local deletion = T .. "clean-up/002_Line_Deletion.lua"
    assert(TL.captures(TL.patterns(deletion), clearLine), "keep the existing deletion pattern")
    assert(TL.captures(TL.patterns(CLEAR), clearLine))
    assert(TL.captures(TL.patterns(T .. "006_GAG.lua"), clearLine), "system gag must remain")
    local moveLine = "[System]: Added LVMOVE to your free queue."
    expect(TL.captures(TL.patterns(RAN), moveLine)).toBeNil()
    local watched = {}
    ataxia.mnemosyne = { swarm = { onMoveLine = function(text) watched[#watched + 1] = text end } }
    assert(runTrigger(ADDED, moveLine))
    expect(#ataxiaTemp.attackQueue.entries).toBe(1)
    expect(#watched).toBe(1)
    expect(watched[1]).toBe(moveLine)
    ataxia_roundHeld = function() error("recorder fault") end
    assert(runTrigger(ADDED, moveLine))
    expect(#watched).toBe(2) -- the recorder must not break the existing escape watcher
  end)

  it("A3: conditional and class queues can also run and clear without ghost entries", function()
    for _, queue in ipairs({ "class balance", "free!p!w!t" }) do
      fresh()
      runTrigger(ADDED, "[System]: Added TUMBLE SW to your " .. queue .. " queue.")
      assert(runTrigger(RAN, "[System]: Running queued " .. queue .. " command: TUMBLE SW"))
      expect(#ataxiaTemp.attackQueue.entries).toBe(0)
      runTrigger(ADDED, "[System]: Added TUMBLE SW to your " .. queue .. " queue.")
      assert(runTrigger(CLEAR, "[System]: Queued " .. queue .. " commands cleared."))
      expect(#ataxiaTemp.attackQueue.entries).toBe(0)
    end
  end)

  it("clear observation preserves the basher's queued entry and owed reply on other queues", function()
    for _, queue in ipairs({ "balance", "equilibrium", "class balance", "free!p!w!t" }) do
      fresh()
      ataxia.settings.bashDelivery = { runewarden = "alias" }
      local bs = { queued = true, queuedAt = getEpoch(), clearsOwed = 1, n = { reset = 0 } }
      ataxiaTemp.bashSend = bs
      ataxia_roundHeld("touch shield", queue)
      ataxia_roundHeld("lvbash", "free")
      local text = "[System]: Queued " .. queue .. " commands cleared."
      local ran, scanned, clears = 0, 0, 0
      ataxiaBasher_bashRan = function() ran = ran + 1 end
      queue_Scan = function() scanned = scanned + 1 end
      local clear = ataxia_attackQueueCleared
      ataxia_attackQueueCleared = function(q) clears = clears + 1; return clear(q) end
      assert(runTrigger(CLEAR, text))
      expect(runTrigger(BASH_CLEAR, text)).toBe(false)
      expect(clears).toBe(1)
      expect(ran).toBe(0)
      expect(scanned).toBe(0)
      expect(bs.queued).toBe(true)
      expect(bs.clearsOwed).toBe(1)
      expect(bs.n.reset).toBe(0)
      expect(#ataxiaTemp.attackQueue.entries).toBe(1)
      expect(ataxiaTemp.attackQueue.entries[1].queue).toBe("free")
    end
  end)

  it("free and all clears reach each owner once, in either trigger order", function()
    for _, text in ipairs({ "[System]: Queued free commands cleared.", "[System]: All queued commands cleared." }) do
      for _, order in ipairs({ { CLEAR, BASH_CLEAR }, { BASH_CLEAR, CLEAR } }) do
        fresh()
        ataxia.settings.bashDelivery = { runewarden = "alias" }
        local bs = { queued = true, queuedAt = getEpoch(), clearsOwed = 1, n = { reset = 0 } }
        ataxiaTemp.bashSend = bs
        ataxia_roundHeld("lvbash", "free")
        local clears = 0
        local clear = ataxia_attackQueueCleared
        ataxia_attackQueueCleared = function(q) clears = clears + 1; return clear(q) end
        for _, path in ipairs(order) do assert(runTrigger(path, text)) end
        expect(clears).toBe(1)
        expect(#ataxiaTemp.attackQueue.entries).toBe(0)
        expect(bs.queued).toBe(true)
        expect(bs.clearsOwed).toBe(0)
        for _, path in ipairs(order) do assert(runTrigger(path, text)) end
        expect(clears).toBe(2)
        expect(bs.queued).toBe(false)
        expect(bs.n.reset).toBe(1)
      end
    end
  end)
end)

describe("rebounded limb damage", function()
  for _, text in ipairs({
    "As you carve into yourself, you perceive that you have dealt 15.1% damage to your torso.", -- log 2857
    "As your blow lands with a crunch, you perceive that you have dealt 15.1% damage to YOURSELF's torso.",
  }) do
    it("keeps self damage out of the party and limb counter: " .. text, function()
      fresh(); runLimb(text)
      expect(#sent).toBe(0); expect(#hits).toBe(0); expect(#echoed).toBe(1)
      assert(hasEcho("REBOUND: your torso took 15.1%"))
      assert(echoed[1]:find("<indian_red>", 1, true))
    end)
  end
  it("still records and relays damage to another player", function()
    fresh()
    runLimb("As you carve into Eoka, you perceive that you have dealt 15.1% damage to her torso.")
    expect(#hits).toBe(1)
    expect(hits[1][1]).toBe("Eoka")
    expect(sent[1]).toBe("pt Hit Eoka torso for 15.1%")
  end)
end)

end)

-- The suite shares one Lua state. Restore existing globals, remove newly loaded names,
-- and restore the only nested shared table member we replaced.
string.title = oldTitle
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
assert(ok, err)
