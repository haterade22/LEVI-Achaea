-- test_go_wade.lua -- `gowade` (mnemosyne/019_Go_Wade.lua): buffs, coin, portal, wade.
--
-- A small game answers each command the way the captured session did
-- (kb/raw/live/gowade_session_2026-12-02.txt, coin_flip_2026-12-02.txt). Lines reach the script through the REAL trigger
-- patterns and bodies. Time is a hand-moved clock. One shared Lua state: every global is restored.

local before = {}
for k, v in pairs(_G) do before[k] = v end
local realSave, realLoad = table.save, table.load

local ok, err = pcall(function()

local TL = dofile("src_new/tests/trigger_lib.lua")
local DIR = "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/"
local SCRIPT = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/019_Go_Wade.lua"
local RULE = string.rep("-", 80)

local W          -- the game
local sent, echoes, timers, handlers, now, nextId, disk, reasons

local function has(list, text)
  for _, s in ipairs(list) do if s:find(text, 1, true) then return true end end
  return false
end
local function count(list, text)
  local n = 0
  for _, s in ipairs(list) do if s == text then n = n + 1 end end
  return n
end
local function at(list, text) for i, s in ipairs(list) do if s == text then return i end end end

getEpoch = function() return now end
getMudletHomeDir = function() return "/profile" end
ataxiaEcho = function(m) echoes[#echoes + 1] = m end
leviEcho = function(tag, m)
  echoes[#echoes + 1] = m
  W.leviMessages[#W.leviMessages + 1] = m
  expect(tag).toBe(nil) -- Existing Go Wade output has no subsystem tag.
end
isPrompt = function() return false end
tempTimer = function(d, fn) nextId = nextId + 1; timers[nextId] = { at = now + d, fn = fn }; return nextId end
killTimer = function(id) timers[id] = nil end
tempRegexTrigger = function(_, fn) nextId = nextId + 1; W.trigs[nextId] = fn; return nextId end
killTrigger = function(id) W.trigs[id] = nil end
registerAnonymousEventHandler = function(ev, fn) nextId = nextId + 1; handlers[nextId] = { ev = ev, fn = fn }; return nextId end
killAnonymousEventHandler = function(id) handlers[id] = nil end
tempLineTrigger = function(_, _, fn) nextId = nextId + 1; W.next[#W.next + 1] = fn; return nextId end
selectString = function(t) W.sel = t; return 0 end
setBold = function() end
fg = function(c) W.painted[#W.painted + 1] = c .. ": " .. W.sel end
deselect = function() end
resetFormat = function() end
raiseEvent = function(ev)
  for _, h in pairs(handlers) do if h.ev == ev then _G[h.fn](ev) end end
end
table.save = function(_, t) disk = t end
table.load = function() error("no file") end

local function after(d, fn) tempTimer(d, fn) end
local function advance(sec)
  local stop = now + sec
  while true do
    local id, best
    for i, t in pairs(timers) do
      if t.at <= stop and (not best or t.at < best.at or (t.at == best.at and i < id)) then id, best = i, t end
    end
    if not id then break end
    timers[id] = nil
    if best.at > now then now = best.at end
    best.fn()
  end
  now = stop
end

-- trigger_lib reads anchored patterns only. The boon screen's is a plain phrase with no anchor.
local function fires(f, text)
  local pats = TL.patterns(DIR .. f .. ".lua")
  if f == "004_Boons_Offered" then return text:find(pats[1].pat, 1, true) ~= nil end
  -- nor a lazy quantifier; whether the line matches does not depend on it.
  for _, p in ipairs(pats) do p.pat = p.pat:gsub("%+%?", "+") end
  return TL.anyMatches(pats, text)
end

-- One game row: our permanent triggers first, then the temporary ones.
local HOOKED = { "001_Run_Start", "004_Boons_Offered", "006_Go", "007_Death", "118_Wade_Ceased", "119_Rune_Sketched",
  "120_Coin_Flipped", "121_Coin_Experience", "122_Coin_In_Def", "127_Astronomy_No_Focus", "128_Rune_Already_On",
  "129_Coin_Too_Soon", "131_Class_Switch_Aggressive" }
local function row(text)
  line = text
  local waiting = W.next            -- a line trigger armed by this row waits for the next one
  W.next = {}
  for _, fn in ipairs(waiting) do fn() end
  for _, f in ipairs(HOOKED) do
    if fires(f, text) then
      matches = { text, text:match("sketching an? (%w+) rune") or text:match("slain by (.-)%.?$") }
      local what, n, unit = text:match("^You have an? (.+) bonus from a faceless coin lasting another (%d+) (%a-)s?%f[%A]")
      if what then matches = { text, what, n, unit } end
      dofile(DIR .. f .. ".lua")
    end
  end
  local now_ = {}
  for id, fn in pairs(W.trigs) do now_[#now_ + 1] = { id, fn } end
  for _, t in ipairs(now_) do if W.trigs[t[1]] then t[2]() end end
end

local function use(which, sec)
  ataxia.vitals[which] = false
  after(sec, function() ataxia.vitals[which] = true end)
end
local function setRoom(num, name) gmcp.Room.Info = { num = num, name = name } end
local function setClass(c)
  gmcp.Char.Status.class = c
  after(W.vitalsLag or 0.1, function()     -- the vitals handler (update_stuff/004)
    if ataxiaTemp.class ~= c then ataxia.settings.defences.current = ""; ataxiaTemp.class = c end
  end)
end

-- Verbatim, kb/raw/live/gowade_refusals_2026-12-04.txt. Neither uses equilibrium or balance there.
local NO_FOCUS = "Your city is not focusing upon an astronomical body."
local NO_DUPLICATE = "There is no need to duplicate runes."
local TOO_SOON = "Fate will not be tempted twice so soon, and a faceless coin lies inert in your palm."
-- Verbatim maintainer paste, 2026-12-09. The durations below are test inputs, not game facts.
local AGGRESSIVE = "You have been aggressive too recently to switch class."
local AGGRESSIVE_NOTICE = "gowade: aggressive too recently to switch class -- trying again every 8 s (up to 5 min). gowade stop ends it."

local PHRASE = { jera = "shaped like a mighty oak", algiz = "resembling an elk", berkana = "like a lion" }
local function lookMe()
  local text = "He is an insectoid horkval. " .. string.rep("Broad shoulders, armored and imposing. ", W.pad)
  for _, r in ipairs({ "jera", "algiz", "berkana" }) do
    if W.runes[r] and not (W.hidden or {})[r] then text = text .. "A rune " .. PHRASE[r] .. " has been sketched onto him. " end
  end
  row(RULE)
  for _, l in ipairs(TL.wrap(text .. "Vivid crimson warpaint is brushed over his cheek.", 119)) do row(l) end
  row("")
  row("He is wearing:")
end

send = function(cmd)
  sent[#sent + 1] = cmd
  if cmd == "look me" then after(0.1, lookMe)
  elseif cmd:find("^class switch ") then
    W.switchSends[#W.switchSends + 1] = { at = now, cmd = cmd }
    if W.aggressive and W.aggressive(cmd) then
      return after(0.1, function() row(AGGRESSIVE) end)
    end
    if W.noSwitch and W.noSwitch(cmd) then return end
    use("bal", 4)
    local c = cmd:match("^class switch (%w+)")
    setClass(c:sub(1, 1):upper() .. c:sub(2))
  elseif cmd == "astronomy empower me" then
    if W.noFocus and gmcp.Char.Status.class == "Alchemist" then return after(0.1, function() row(NO_FOCUS) end) end
    use("eq", 3.1)
    if W.orrery and gmcp.Char.Status.class == "Alchemist" then ataxia.defences.astronomy = true end
  elseif cmd:find("^sketch ") then
    if gmcp.Char.Status.class ~= "Runewarden" then return end
    local r = cmd:match("^sketch (%w+) on me$")
    if W.runes[r] then return after(0.2, function() row(NO_DUPLICATE) end) end
    use("bal", 1.8)
    after(0.2, function()
      W.runes[r] = true
      row("With a flourish, you finish sketching " .. (r == "algiz" and "an " or "a ") .. r .. " rune.")
    end)
  elseif cmd == "def" then
    after(0.1, function()
      row("You are benefitting from a 13% bonus to critical hits.")
      for _, l in ipairs(W.coinDef or {}) do row(l) end
    end)
  elseif cmd == "flip coin" then
    after(0.1, function()
      local here = gmcp.Room.Info.num
      if not W.gossip[here] then
        row("There is nobody here whose fortunes are worth the gamble. Seek out somewhere gossip flows freely before flipping a ")
        row("faceless coin.")
      else
        for _, l in ipairs(W.flip) do row(l) end
      end
    end)
  elseif cmd == "touch portal" then after(0.2, function() setRoom(1226, "Rageteeth Beach") end)
  elseif cmd == "say duanathar" then after(0.2, function() setRoom(51188, "On the clouds (indoors)") end)
  elseif cmd == "west" then after(0.2, function() setRoom(68155, "A shattered statue") end)
  elseif cmd == "curing off" then
    W.busyAtPause = W.busyUntil > now
    after(0.1, function() ataxia.settings.paused = true end)
  elseif cmd == "curing on" then after(0.1, function() ataxia.settings.paused = false end)
  elseif cmd == "wade mnemosyne" then
    if W.noWade then return end
    W.wades = W.wades + 1
    W.busyAtWade = W.busyUntil > now
    W.pausedAtWade = ataxia.settings.paused
    after(0.1, function()
      row("You begin to wade out into the depths of the Mnemosyne, Creation shivering around you as that which was and that which ")
      use("bal", 3)
    end)
    if W.wades <= W.breaks then
      after(1, function() row("You cease wading into the depths of the Mnemosyne.") end)
    elseif not W.noBoon then
      after(5, function()
        setRoom(71017, "Wading the Mnemosyne")
        row("As the Mnemosyne stretches ever on into the tides of Memory, you see flickers of power that may aide you in the trials ")
      end)
    end
  end
end

-- Verbatim, kb/raw/live/coin_flip_2026-12-02.txt.
local HEADS = { "You flip a faceless coin high into the air, its blank faces winking as it spins and lands showing the Crown of ",
  "Yggdrasil.", "A sense of destiny settles upon you: your deeds will teach you more than they otherwise might.",
  "Balance used: 2.0s." }
local COIN_DEF = "You have an experience bonus from a faceless coin lasting another 59 minutes.14:38:36:650 [9224] [100] "

local function reset(opts)
  sent, echoes, timers, handlers, now, nextId, disk = {}, {}, {}, {}, 1000000, 0, nil
  reasons = {}
  ataxiaWhy = { open = function() end, close = function() end,
    hold = function(fmt, reason) reasons[#reasons + 1] = string.format(fmt, reason) end }
  W = { trigs = {}, runes = {}, pad = 9, orrery = true, flip = HEADS, next = {}, painted = {},
        gossip = { [30417] = true }, wades = 0, breaks = 0, busyUntil = 0, noPath = {}, switchSends = {}, leviMessages = {} }
  for k, v in pairs(opts or {}) do W[k] = v end
  gmcp = { Room = { Info = { num = 9559, name = "Before a carved tunnel" } }, Char = { Status = { class = "Magi" } } }
  ataxia = {
    vitals = { eq = true, bal = true }, defences = {},
    settings = { paused = false, defences = { current = "magi", defup = { magi = {}, apoo = {}, shi = {}, tek = {} } } },
    mnemosyne = { onRunStart = function() end, onBoonsOffered = function() end, onGo = function() end,
                  _inRun = function() return false end },
  }
  ataxiaTemp = { class = "Magi" }
  ataxiaBasher = { enabled = false, inMnemosyne = false }
  ataxiaBasher_mnemHere = nil
  systemDefup = function(p)
    W.defup = p
    ataxia.settings.defences.current = p
    -- simultaneity, then the fortify and the bind its line queues
    W.busyUntil = now + 9
    use("eq", 3); after(3.6, function() use("eq", 2.4) end); after(6.6, function() use("eq", 2.4) end)
  end
  mmp = { autowalking = false, stops = 0 }
  mmp.gotoRoom = function(r)
    W.walks = (W.walks or 0) + 1
    if W.noPath[r] then return raiseEvent("mmapper failed path") end
    mmp.autowalking = true
    after(12, function() if mmp.autowalking then mmp.autowalking = false; setRoom(r, "room " .. r) end end)
  end
  mmp.stop = function() mmp.autowalking = false; mmp.stops = mmp.stops + 1 end
  ataxiaGoWade = nil
  dofile(SCRIPT)
end

local function aliasFires(text)
  local src = io.open("src_new/aliases/levi_ataxia/for_levi/levi_062424/mnemosyne/003_Go_Wade.lua"):read("*a")
  local pat = src:match("regex: '(.-)'\r?\n")
  return TL.matches(pat, 1, text)
end

describe("gowade, the whole trip", function()
  it("raises both buffs, goes back to Magi, flips, travels, wades paused and unpauses", function()
    reset()
    ataxiaGoWade_command(nil)
    advance(200)
    expect(ataxiaTemp.goWade).toBe(nil)
    expect(ataxia.defences.astronomy).toBe(true)
    for _, r in ipairs({ "jera", "algiz", "berkana" }) do
      expect(W.runes[r]).toBe(true)
      expect(count(sent, "sketch " .. r .. " on me")).toBe(1)
    end
    expect(count(sent, "class switch alchemist")).toBe(1)
    expect(count(sent, "class switch runewarden")).toBe(1)
    expect(count(sent, "class switch magi")).toBe(1)
    expect(gmcp.Char.Status.class).toBe("Magi")
    expect(W.defup).toBe("magi")
    expect(ataxia.settings.defences.current).toBe("magi")
    expect(count(sent, "flip coin")).toBe(1)
    expect(at(sent, "class switch magi") < at(sent, "flip coin")).toBe(true)
    expect(at(sent, "flip coin") < at(sent, "touch portal")).toBe(true)
    expect(at(sent, "curing off") < at(sent, "wade mnemosyne")).toBe(true)
    expect(W.pausedAtWade).toBe(true)
    expect(W.busyAtWade).toBe(false)
    expect(ataxia.settings.paused).toBe(false)
    expect(has(echoes, "curing is on again")).toBe(true)
    for _, h in pairs(handlers) do expect(h.ev).toBe("gmcp.Char.Defences.Add") end   -- the script's own, not the run's
    expect(next(W.trigs)).toBe(nil)
  end)

  it("switches for nothing when the buffs are up, and keeps the defences", function()
    reset({ runes = { jera = true, algiz = true, berkana = true } })
    ataxia.defences.astronomy = true
    ataxiaGoWade_start()
    advance(120)
    expect(has(sent, "class switch")).toBe(false)
    expect(W.defup).toBe(nil)
    expect(W.wades).toBe(1)
  end)

  it("a slow vitals packet after the switch does not wipe the defence profile", function()
    reset({ vitalsLag = 5 })
    ataxiaGoWade_start()
    advance(60)
    expect(W.defup).toBe("magi")
    expect(ataxia.settings.defences.current).toBe("magi")
  end)

  it("sketches only the missing rune", function()
    reset({ runes = { jera = true, berkana = true } })
    ataxia.defences.astronomy = true
    ataxiaGoWade_start()
    advance(40)
    expect(count(sent, "sketch algiz on me")).toBe(1)
    expect(has(sent, "sketch jera")).toBe(false)
    expect(has(sent, "alchemist")).toBe(false)
  end)

  it("a Runewarden sketches first and needs two switches, not three", function()
    reset()
    setClass("Runewarden"); ataxiaTemp.class = "Runewarden"
    ataxia.settings.defences.defup.runewarden = {}
    ataxiaGoWade_start()
    advance(60)
    expect(at(sent, "sketch jera on me") < at(sent, "class switch alchemist")).toBe(true)
    expect(count(sent, "class switch runewarden")).toBe(1)
  end)

  it("finds the runes wherever the server wraps the description", function()
    for pad = 1, 40 do
      reset({ runes = { jera = true, algiz = true, berkana = true }, pad = pad })
      ataxia.defences.astronomy = true
      ataxiaGoWade_start()
      advance(1)
      expect(has(echoes, "runes up")).toBe(true)
    end
  end)
end)

describe("gowade, aggression blocks a class switch", function()
  -- Break-back: apply SWITCH_LIMIT even while aggressiveWait is active. The first test must fail.
  local function blocked(target)
    reset({ runes = { jera = true, algiz = true, berkana = true },
      aggressive = function(cmd) return cmd == "class switch " .. target end })
    ataxiaGoWade_start()
    advance(target == "magi" and 10 or 1)
    expect(ataxiaTemp.goWade.job).toBe("switch " .. (target == "magi" and "Magi" or "Alchemist"))
  end

  it("keeps the same switch alive past 100 s, retries every 8 s, and echoes once", function()
    blocked("alchemist")
    local r = ataxiaTemp.goWade
    local first = W.switchSends[1].at + 0.1 -- The model delivers the refusal after the send.
    advance(120)
    expect(ataxiaTemp.goWade).toBe(r)
    expect(r.stage).toBe("buff")
    expect(r.job).toBe("switch Alchemist")
    expect(r.skip.astronomy).toBe(nil)
    expect(#W.switchSends > 1).toBe(true)
    for i = 2, #W.switchSends do
      expect(W.switchSends[i].at - W.switchSends[i - 1].at).toBe(8)
    end
    expect(r.aggressiveWait.since).toBe(first)
    expect(count(echoes, AGGRESSIVE_NOTICE)).toBe(1)
    expect(count(W.leviMessages, AGGRESSIVE_NOTICE)).toBe(1)
    expect(W.wades).toBe(0)
    ataxiaGoWade_command("status")
    expect(has(echoes, "aggression wait for Alchemist since epoch " .. tostring(first))).toBe(true)
    expect(has(echoes, tostring(#W.switchSends) .. " tries")).toBe(true)
  end)

  it("records success and echoes the measured wait once, including the final return to our class", function()
    for _, target in ipairs({ "alchemist", "magi" }) do
      blocked(target)
      local r, first = ataxiaTemp.goWade, ataxiaTemp.goWade.aggressiveWait.since
      advance(120)
      W.aggressive = nil
      local observedAt = math.ceil((r.sentAt + 8) * 2) / 2 + 0.5
      advance(observedAt - now)
      expect(r.aggressiveWait.switchedAt).toBe(observedAt)
      local msg = "gowade: switched after " .. string.format("%.0f", observedAt - first) .. " s of aggression wait."
      expect(count(echoes, msg)).toBe(1)
      advance(120)
      expect(count(echoes, msg)).toBe(1)
      expect(W.wades).toBe(1)
      expect(gmcp.Char.Status.class).toBe("Magi")
      expect(disk.aggressiveWait).toBe(nil)
      expect(ataxia.goWade).toBe(nil)
    end
  end)

  it("stops at the 300 s bound for both a buff and the origin, naming the refusal", function()
    for _, target in ipairs({ "alchemist", "magi" }) do
      blocked(target)
      local r = ataxiaTemp.goWade
      advance(r.aggressiveWait.since + 299.5 - now)
      expect(ataxiaTemp.goWade).toBe(r)
      advance(1)
      expect(ataxiaTemp.goWade).toBe(nil)
      expect(has(echoes, AGGRESSIVE)).toBe(true)
      expect(W.wades).toBe(0)
      local n = #sent
      advance(30)
      expect(#sent).toBe(n)
    end
  end)

  it("gowade stop ends the wait and a new run gets its own wait and notice", function()
    blocked("alchemist")
    local first = ataxiaTemp.goWade.aggressiveWait.since
    ataxiaGoWade_command("stop")
    local n = #sent
    advance(20)
    expect(#sent).toBe(n)
    ataxiaGoWade_start()
    advance(1)
    expect(ataxiaTemp.goWade.aggressiveWait.since > first).toBe(true)
    expect(count(echoes, AGGRESSIVE_NOTICE)).toBe(2)
  end)

  it("keeps the refused switch when a buff arrives and respects lost balance", function()
    blocked("alchemist")
    local r = ataxiaTemp.goWade
    ataxia.defences.astronomy = true
    ataxia.vitals.bal = false
    local n = #W.switchSends
    advance(120)
    expect(ataxiaTemp.goWade).toBe(r)
    expect(r.job).toBe("switch Alchemist")
    expect(#W.switchSends).toBe(n)
    expect(W.wades).toBe(0)
    ataxia.vitals.bal = true
    advance(0.5)
    expect(#W.switchSends).toBe(n + 1)
  end)

  it("starts a fresh wait when the return switch is also refused in the same run", function()
    blocked("alchemist")
    local r, first = ataxiaTemp.goWade, ataxiaTemp.goWade.aggressiveWait
    advance(120)
    W.aggressive = function(cmd) return cmd == "class switch magi" end
    advance(20)
    expect(ataxiaTemp.goWade).toBe(r)
    expect(first.switchedAt ~= nil).toBe(true)
    expect(r.aggressiveWait.target).toBe("Magi")
    expect(r.aggressiveWait.since > first.switchedAt).toBe(true)
    expect(r.aggressiveWait.switchedAt).toBe(nil)
    expect(count(echoes, AGGRESSIVE_NOTICE)).toBe(2)
    advance(160) -- Beyond the first wait's limit, within the return wait's limit.
    expect(ataxiaTemp.goWade).toBe(r)
    expect(W.wades).toBe(0)
  end)

  it("ignores and explains a refusal outside a pending switch, including stale job state", function()
    reset()
    row(AGGRESSIVE)
    expect(ataxiaTemp.goWade).toBe(nil)
    expect(has(reasons, "ignored aggression refusal: no class switch is waiting")).toBe(true)
    expect(#echoes).toBe(0)
    local changed, reason = ataxiaGoWade_onAggressive()
    expect(changed).toBe(false)
    expect(reason).toContain("no class switch is waiting")
    ataxiaGoWade_start()
    row(AGGRESSIVE) -- LOOK ME is still pending.
    expect(ataxiaTemp.goWade.aggressiveWait).toBe(nil)
    expect(#W.switchSends).toBe(0)
    advance(1) -- The first switch succeeded; no pending switch despite r.job.
    row(AGGRESSIVE)
    expect(ataxiaTemp.goWade.aggressiveWait).toBe(nil)
    expect(count(echoes, AGGRESSIVE_NOTICE)).toBe(0)
    expect(has(reasons, "ignored aggression refusal: no class switch is waiting")).toBe(true)
    expect(has(echoes, "ignored aggression refusal")).toBe(false)
  end)

  it("does not start a wait for a switch that has not been sent", function()
    reset()
    ataxia.vitals.bal = false
    ataxiaGoWade_start()
    advance(1)
    expect(ataxiaTemp.goWade.job).toBe("switch Alchemist")
    row(AGGRESSIVE)
    expect(#W.switchSends).toBe(0)
    expect(ataxiaTemp.goWade.aggressiveWait).toBe(nil)
    expect(has(reasons, "ignored aggression refusal: no class switch is waiting")).toBe(true)
    expect(has(echoes, "ignored aggression refusal")).toBe(false)
  end)

  it("matches only the exact whole refusal line", function()
    local p = TL.patterns(DIR .. "131_Class_Switch_Aggressive.lua")
    expect(#p).toBe(1)
    expect(p[1].type).toBe(3)
    expect(TL.anyMatches(p, AGGRESSIVE)).toBe(true)
    expect(TL.anyMatches(p, 'Someone says, "' .. AGGRESSIVE .. '"')).toBe(false)
    expect(TL.anyMatches(p, AGGRESSIVE .. " More words.")).toBe(false)
    expect(TL.anyMatches(p, "You have been aggressive too recently")).toBe(false)
  end)

  it("a known last attack does not delay the first switch without the game's refusal", function()
    reset()
    bashStats = { lastDamageAt = now }
    tekura = { state = { lastAttackTime = now } }
    ataxiaGoWade_start()
    advance(1)
    expect(count(sent, "class switch alchemist")).toBe(1)
    expect(ataxiaTemp.goWade.aggressiveWait).toBe(nil)
    expect(count(echoes, AGGRESSIVE_NOTICE)).toBe(0)
  end)
end)

describe("gowade, a refusal that names its cause (v4.7.604)", function()
  it("no focus on the city's orrery: one empower, no stop, and on into the tower", function()
    reset({ noFocus = true })
    ataxiaGoWade_start()
    advance(200)
    expect(count(sent, "astronomy empower me")).toBe(1)
    expect(has(echoes, "astronomy skipped: our city's orrery has no focus")).toBe(true)
    expect(has(echoes, "this did not go up")).toBe(false)
    for _, r in ipairs({ "jera", "algiz", "berkana" }) do expect(W.runes[r]).toBe(true) end
    expect(gmcp.Char.Status.class).toBe("Magi")
    expect(W.defup).toBe("magi")
    expect(W.wades).toBe(1)
    expect(ataxiaTemp.goWade).toBe(nil)
  end)

  it("for 2 hours after a refusal, also one by hand, no run switches to Alchemist for it", function()
    reset({ runes = { jera = true, algiz = true, berkana = true }, noFocus = true })
    row(NO_FOCUS)
    expect(has(echoes, "gowade does not switch to Alchemist for astronomy for 2 h")).toBe(true)
    now = now + 2 * 3600 - 60
    ataxiaGoWade_status()
    expect(has(echoes, "no switch to Alchemist for it for 1 min more")).toBe(true)
    ataxiaGoWade_start()
    advance(120)
    expect(has(sent, "class switch")).toBe(false)
    expect(has(sent, "astronomy empower me")).toBe(false)
    expect(has(echoes, "had no focus 119 min ago")).toBe(true)
    expect(W.wades).toBe(1)
  end)

  it("after 2 hours the next run tries again", function()
    reset({ runes = { jera = true, algiz = true, berkana = true } })
    row(NO_FOCUS)
    now = now + 2 * 3600 + 1
    ataxiaGoWade_start()
    advance(120)
    expect(count(sent, "astronomy empower me")).toBe(1)
    expect(ataxia.defences.astronomy).toBe(true)
  end)

  it("the coin on a cooldown that our clock did not know: on to the portal, and no tavern for 2 hours", function()
    reset({ runes = { jera = true, algiz = true, berkana = true }, flip = { TOO_SOON } })
    ataxia.defences.astronomy = true
    ataxiaGoWade_start()
    advance(200)
    expect(count(sent, "flip coin")).toBe(1)
    expect(has(echoes, "the coin is on its cooldown, from a flip that we did not see")).toBe(true)
    expect(has(echoes, "did not work")).toBe(false)
    expect(W.wades).toBe(1)
    now = now + 3600
    ataxiaGoWade_status()
    expect(has(echoes, "gowade tries a tavern again in")).toBe(true)
    ataxiaGoWade_start()
    advance(200)
    expect(count(sent, "flip coin")).toBe(1)
    expect(W.wades).toBe(2)
    now = now + 3600
    ataxiaGoWade_start()
    advance(200)
    expect(count(sent, "flip coin")).toBe(2)
  end)

  it("a rune that LOOK ME missed: the game's refusal counts it, one sketch, no stop", function()
    reset({ runes = { jera = true, algiz = true, berkana = true }, hidden = { algiz = true } })
    ataxia.defences.astronomy = true
    ataxiaGoWade_start()
    advance(120)
    expect(count(sent, "sketch algiz on me")).toBe(1)
    expect(has(echoes, "the algiz rune is on us already")).toBe(true)
    expect(has(echoes, "this did not go up")).toBe(false)
    expect(gmcp.Char.Status.class).toBe("Magi")
    expect(W.wades).toBe(1)
  end)

  it("the game gives us astronomy: the orrery's hold ends, and a later run tries again", function()
    reset({ runes = { jera = true, algiz = true, berkana = true }, noFocus = true })
    row(NO_FOCUS)                                  -- refused, by hand
    now = now + 600
    W.noFocus = false                              -- three alchemists focused the orrery since
    gmcp.Char.Defences = { Add = { name = "astronomy" } }
    raiseEvent("gmcp.Char.Defences.Add")           -- an empower by hand worked
    now = now + 2400                               -- and astronomy is gone again
    ataxiaGoWade_start()
    advance(120)
    expect(count(sent, "astronomy empower me")).toBe(1)
    expect(ataxia.defences.astronomy).toBe(true)
  end)

  it("an Alchemist needs no switch: the orrery's hold does not stop its empower", function()
    reset({ runes = { jera = true, algiz = true, berkana = true } })
    gmcp.Char.Status.class = "Alchemist"; ataxiaTemp.class = "Alchemist"
    ataxia.settings.defences.current = "alchemist"; ataxia.settings.defences.defup.alchemist = {}
    row(NO_FOCUS)
    now = now + 600
    ataxiaGoWade_start()
    advance(120)
    expect(count(sent, "astronomy empower me")).toBe(1)
    expect(ataxia.defences.astronomy).toBe(true)
  end)

  it("a say with the word 'again' is no cooldown: an unknown answer stops and asks", function()
    -- An invented bystander row. The old guess read "again" in any row of the 2 s window.
    reset({ runes = { jera = true, algiz = true, berkana = true }, flip = { 'Saria says, "Let us go again."' } })
    ataxia.defences.astronomy = true
    ataxiaGoWade_start()
    advance(200)
    expect(has(echoes, "from a flip that we did not see")).toBe(false)
    expect(has(echoes, "the coin flip did not work")).toBe(true)
    expect(ataxiaTemp.goWade.stage).toBe("held")
  end)

  it("a coin refusal by hand is remembered: the next run walks to no tavern", function()
    reset({ runes = { jera = true, algiz = true, berkana = true }, flip = { TOO_SOON } })
    ataxia.defences.astronomy = true
    setRoom(30417, "Bar at the Brass Lantern Inn. (indoors)")
    send("flip coin")                              -- by hand
    advance(1)
    expect(has(echoes, "noted: the coin is on its cooldown")).toBe(true)
    setRoom(9559, "Before a carved tunnel")
    ataxiaGoWade_start()
    advance(200)
    expect(count(sent, "flip coin")).toBe(1)
    expect(has(echoes, "the game said the coin is on its cooldown: no tavern for")).toBe(true)
    expect(W.wades).toBe(1)
  end)

  it("the rune line with no run, or while the run switches class, changes nothing", function()
    reset()
    row(NO_DUPLICATE)                              -- the runeblade job, or a sketch by hand
    expect(#echoes).toBe(0)
    local n = 0
    reset({ noSwitch = function(cmd) if cmd == "class switch runewarden" then n = n + 1; return n <= 1 end end })
    ataxia.defences.astronomy = true
    ataxiaGoWade_start()
    advance(5)                                     -- the first switch is refused
    row(NO_DUPLICATE)
    advance(120)
    expect(has(echoes, "rune is on us already")).toBe(false)
    for _, r in ipairs({ "jera", "algiz", "berkana" }) do expect(count(sent, "sketch " .. r .. " on me")).toBe(1) end
  end)
end)

describe("gowade, what can go wrong", function()
  it("a buff that does not land: back to our class, then it asks, and `go` continues", function()
    reset({ orrery = false })
    ataxiaGoWade_start()
    advance(90)
    expect(ataxiaTemp.goWade.stage).toBe("held")
    expect(gmcp.Char.Status.class).toBe("Magi")
    expect(W.runes.berkana).toBe(true)
    expect(has(echoes, "this did not go up: astronomy")).toBe(true)
    expect(has(sent, "flip coin")).toBe(false)
    ataxiaGoWade_command("go")
    advance(120)
    expect(W.wades).toBe(1)
  end)

  it("a refused class switch is sent again", function()
    local n = 0
    reset({ noSwitch = function(cmd) if cmd == "class switch magi" then n = n + 1; return n <= 3 end end })
    ataxiaGoWade_start()
    advance(120)
    expect(n).toBe(4)
    expect(gmcp.Char.Status.class).toBe("Magi")
  end)

  it("no way back to our class: it stops and says which class we are", function()
    reset({ noSwitch = function(cmd) return cmd == "class switch magi" end })
    ataxiaGoWade_start()
    advance(300)
    expect(ataxiaTemp.goWade).toBe(nil)
    expect(has(echoes, "could not switch back to Magi")).toBe(true)
    expect(has(echoes, "you are Runewarden now; you started as Magi")).toBe(true)
    expect(has(sent, "wade mnemosyne")).toBe(false)
  end)

  it("a class with several defence profiles and none remembered asks for one", function()
    reset()
    setClass("Monk"); ataxiaTemp.class = "Monk"; ataxia.settings.defences.current = ""
    ataxiaGoWade_start()
    advance(60)
    expect(has(echoes, "no defence profile is known for Monk")).toBe(true)
    expect(ataxiaTemp.goWade.stage).toBe("held")
  end)

  it("a class remembers the profile it was started with", function()
    reset()
    setClass("Monk"); ataxiaTemp.class = "Monk"; ataxia.settings.defences.current = "tek"
    ataxiaGoWade_start()
    advance(60)
    expect(W.defup).toBe("tek")
    expect(disk.profiles.Monk).toBe("tek")
  end)

  it("does not start in the tower, with autobash on, or in dragon form", function()
    reset(); ataxiaBasher.inMnemosyne = true; ataxiaGoWade_start()
    expect(ataxiaTemp.goWade).toBe(nil)
    reset(); ataxiaBasher.enabled = true; ataxiaGoWade_start()
    expect(ataxiaTemp.goWade).toBe(nil)
    reset(); gmcp.Char.Status.class = "Black Dragon"; ataxiaGoWade_start()
    expect(ataxiaTemp.goWade).toBe(nil)
    expect(#sent).toBe(0)
  end)
end)

local function buffed(opts)
  reset(opts)
  W.runes = { jera = true, algiz = true, berkana = true }
  ataxia.defences.astronomy = true
end

describe("gowade, the coin", function()
  it("heads: highlights the game's rows, says what we got once, and saves no other row", function()
    buffed()
    ataxiaGoWade_start()
    advance(40)
    expect(disk.coin.result).toBe("xp")
    expect(disk.coin.room).toBe(30417)
    expect(disk.coin.reply).toBe("You flip a faceless coin high into the air, its blank faces winking as it spins and lands showing the Crown of Yggdrasil.")
    expect(count(echoes, "<gold>COIN HEADS: +10% experience for 1 hour.<NavajoWhite> Next flip in 24 hours.")).toBe(1)
    expect(#W.painted).toBe(3)
    expect(has(W.painted, "gold: Yggdrasil.")).toBe(true)
    expect(has(W.painted, "gold: Balance used")).toBe(false)
    expect(has(sent, "def")).toBe(false)
  end)

  it("a flip by hand, with no run, counts too: the next gowade walks to no tavern", function()
    buffed()
    setRoom(30417, "Bar at the Brass Lantern Inn (indoors)")
    send("flip coin")
    advance(1)
    expect(has(echoes, "COIN HEADS")).toBe(true)
    expect(disk.coin.room).toBe(30417)
    ataxiaGoWade_start()
    advance(80)
    expect(count(sent, "flip coin")).toBe(1)
    expect(W.wades).toBe(1)
  end)

  -- Modelled on the heads line, with the names of kb/raw/talismans/fallenelders_talisman_info_2026-12-01.txt.
  it("tails and the edge, wherever the server wraps the line", function()
    local start = "You flip a faceless coin high into the air, its blank faces winking as it spins and lands "
    for text, want in pairs({ ["showing the Root of the Underworld."] = "COIN TAILS: +2% critical hits for",
                              ["upon its edge."] = "COIN ON ITS EDGE: +10% experience and +2% critical hits for" }) do
      for width = 60, 124 do
        buffed({ flip = TL.wrap(start .. text, width) })
        setRoom(30417, "Bar at the Brass Lantern Inn (indoors)")
        send("flip coin")
        advance(1)
        expect(has(echoes, want)).toBe(true)
      end
    end
  end)

  it("a side that we cannot read: it asks DEF, and the coin's own row names the bonus", function()
    buffed({ flip = { "You flip a faceless coin high into the air, and it lands." }, coinDef = { COIN_DEF } })
    setRoom(30417, "Bar at the Brass Lantern Inn (indoors)")
    send("flip coin")
    advance(1)
    expect(count(sent, "def")).toBe(1)
    expect(disk.coin.result).toBe("xp")
    expect(has(echoes, "coin, from DEF: +10% experience, 59 min left")).toBe(true)
  end)

  it("DEF sets the clock for a flip that we did not see, and is silent when it agrees", function()
    buffed()
    row("You have an experience bonus from a faceless coin lasting another 20 minutes.")
    local bonus, cooldown = ataxiaGoWade_coinLeft()
    expect(bonus).toBe(1200)
    expect(cooldown).toBe(24 * 3600 - 2400)
    expect(#echoes).toBe(1)
    advance(60)
    row("You have an experience bonus from a faceless coin lasting another 19 minutes.")
    expect(#echoes).toBe(1)
    -- the row of the second bonus (modelled on the first)
    row("You have a critical hit bonus from a faceless coin lasting another 19 minutes.")
    expect(disk.coin.result).toBe("both")
    row("You have a critical hit bonus lasting 8 hours and 35 minutes.")
    expect(#echoes).toBe(2)
  end)

  it("DEF corrects the hour and leaves the 24 hours", function()
    buffed()
    ataxiaGoWade.data.coin = { flippedAt = now - 5 * 3600, result = "xp" }
    row("You have an experience bonus from a faceless coin lasting another 20 minutes.")
    local bonus, cooldown = ataxiaGoWade_coinLeft()
    expect(bonus).toBe(1200)
    expect(cooldown).toBe(19 * 3600)
  end)

  it("tries the next tavern on the refusal and remembers the one that worked", function()
    buffed({ gossip = { [12497] = true } })
    ataxiaGoWade_start()
    advance(80)
    expect(count(sent, "flip coin")).toBe(3)
    expect(disk.coin.room).toBe(12497)
    disk.coin.flippedAt = nil
    ataxiaGoWade_stop()
    ataxiaTemp.goWade = nil
    sent = {}
    setRoom(9559, "x")
    ataxiaGoWade_start()
    advance(30)
    expect(count(sent, "flip coin")).toBe(1)
  end)

  it("no tavern takes it: it stops and asks, and does not wade", function()
    buffed({ gossip = {} })
    ataxiaGoWade_start()
    advance(200)
    expect(count(sent, "flip coin")).toBe(4)
    expect(ataxiaTemp.goWade.stage).toBe("held")
    expect(has(echoes, "no tavern took the coin. Type gowade go")).toBe(true)
    expect(has(sent, "wade mnemosyne")).toBe(false)
    ataxiaGoWade_command("go")
    advance(80)
    expect(W.wades).toBe(1)
  end)

  it("no path to any tavern also asks", function()
    buffed({ noPath = { [30417] = true, [1731] = true, [12497] = true, [20725] = true } })
    ataxiaGoWade_start()
    advance(30)
    expect(ataxiaTemp.goWade.stage).toBe("held")
    expect(has(sent, "flip coin")).toBe(false)
  end)

  it("inside the 24 hours it walks to no tavern; after them it does", function()
    buffed()
    ataxiaGoWade.data.coin = { flippedAt = now - 23 * 3600, result = "xp" }
    ataxiaGoWade_start()
    advance(80)
    expect(has(sent, "flip coin")).toBe(false)
    expect(W.wades).toBe(1)
    buffed()
    ataxiaGoWade.data.coin = { flippedAt = now - 25 * 3600, result = "xp" }
    ataxiaGoWade_start()
    advance(80)
    expect(count(sent, "flip coin")).toBe(1)
  end)

  -- The cooldown reply is INVENTED: the game's line is not captured (2026-12-02). It pins our choice.
  it("a reply without the flip line: the captured cooldown goes on, anything else asks", function()
    buffed({ flip = { TOO_SOON } })
    ataxiaGoWade_start()
    advance(80)
    expect(W.wades).toBe(1)
    expect(has(echoes, "the coin is on its cooldown")).toBe(true)
    -- Invented answers. The first was this test's guess at the cooldown line before it was captured (v4.7.604).
    for _, f in ipairs({ { "You must wait before you flip it again." }, { "I cannot fathom the meaning of \"flip\"." }, {} }) do
      buffed({ flip = f })
      ataxiaGoWade_start()
      advance(80)
      expect(ataxiaTemp.goWade.stage).toBe("held")
      expect(disk and disk.coin.flippedAt).toBe(nil)
      expect(W.wades).toBe(0)
    end
  end)

  it("counts the hour down, also after a reload", function()
    buffed()
    ataxiaGoWade_start()
    advance(80)
    local bonus, cooldown = ataxiaGoWade_coinLeft()
    expect(bonus > 3500 and bonus < 3600).toBe(true)
    expect(cooldown > 86000).toBe(true)
    local data = ataxiaGoWade.data
    table.load = function(_, t) for k, v in pairs(data) do t[k] = v end end
    ataxiaGoWade = nil
    dofile(SCRIPT)
    table.load = function() error("no file") end
    advance(3600)
    expect(count(echoes, "Go wade: the coin (+10% experience) ends in 10 minutes.")).toBe(1)
    expect(count(echoes, "Go wade: the coin's hour is over (+10% experience).")).toBe(1)
  end)
end)

describe("gowade, the wade", function()
  local function atStatue(opts)
    buffed(opts)
    ataxiaGoWade.data.coin = { flippedAt = now - 7200 }
    setRoom(68155, "A shattered statue")
    ataxiaGoWade_start()
  end

  it("starts at the statue when we stand there", function()
    atStatue()
    advance(20)
    expect(W.wades).toBe(1)
    expect(W.walks).toBe(nil)
  end)

  it("goes on from the clouds, and knows the room of the first live run", function()
    buffed()
    ataxiaGoWade.data.coin = { flippedAt = now - 7200 }
    setRoom(51188, "On the clouds (indoors)")
    ataxiaGoWade_start()
    advance(30)
    expect(count(sent, "west")).toBe(1)
    expect(has(sent, "duanathar")).toBe(false)
    expect(W.wades).toBe(1)
  end)

  it("the clouds over Sapience have the same name and are not the way", function()
    buffed()
    ataxiaGoWade.data.coin = { flippedAt = now - 7200 }
    setRoom(3885, "On the clouds (indoors)")
    ataxiaGoWade_start()
    advance(5)
    expect(has(sent, "west")).toBe(false)
    expect(W.walks).toBe(1)
  end)

  it("keeps curing on until the defences have finished, also across a short gap between two casts", function()
    buffed()
    ataxiaGoWade.data.coin = { flippedAt = now - 7200 }
    ataxia.settings.defences.current = ""
    setRoom(68155, "A shattered statue")
    ataxiaGoWade_start()
    advance(40)
    expect(W.defup).toBe("magi")
    expect(W.busyAtPause).toBe(false)
    expect(W.busyAtWade).toBe(false)
    expect(W.wades).toBe(1)
  end)

  it("tries again when the wade breaks off, still paused, and unpauses inside", function()
    atStatue({ breaks = 2 })
    advance(40)
    expect(W.wades).toBe(3)
    expect(count(sent, "curing off")).toBe(1)
    expect(count(sent, "curing on")).toBe(1)
    expect(ataxiaTemp.goWade).toBe(nil)
  end)

  it("gives up after three breaks, with curing on", function()
    atStatue({ breaks = 99 })
    advance(60)
    expect(W.wades).toBe(3)
    expect(ataxia.settings.paused).toBe(false)
    expect(ataxiaTemp.goWade).toBe(nil)
  end)

  it("no boon screen in 20 s: curing comes back by itself", function()
    atStatue({ noBoon = true })
    advance(12)
    expect(ataxia.settings.paused).toBe(true)
    advance(20)
    expect(ataxia.settings.paused).toBe(false)
    expect(has(echoes, "no boon screen came")).toBe(true)
  end)

  it("no start line: three sends, then curing on", function()
    atStatue({ noWade = true })
    advance(60)
    expect(count(sent, "wade mnemosyne")).toBe(3)
    expect(ataxia.settings.paused).toBe(false)
  end)

  it("gowade stop and a death while paused both turn curing on", function()
    atStatue({ noBoon = true })
    advance(12)
    ataxiaGoWade_command("stop")
    expect(sent[#sent]).toBe("curing on")
    atStatue({ noBoon = true })
    advance(12)
    ataxia.mnemosyne.swarm = { deathHold = function() return true end }
    row("You have been slain by a fire elemental.")
    expect(sent[#sent]).toBe("curing on")
    expect(ataxiaTemp.goWade).toBe(nil)
  end)

  it("a wade by hand sends nothing and changes nothing", function()
    reset()
    row("You begin to wade out into the depths of the Mnemosyne, Creation shivering around you as that which was and that which ")
    row("You cease wading into the depths of the Mnemosyne.")
    row("As the Mnemosyne stretches ever on into the tides of Memory, you see flickers of power that may aide you in the trials ")
    expect(#sent).toBe(0)
    expect(#echoes).toBe(0)
  end)

  it("gowade stop on the road stops the mapper", function()
    buffed()
    ataxiaGoWade_start()
    advance(5)
    ataxiaGoWade_command("stop")
    expect(mmp.stops).toBe(1)
    local n = #sent
    advance(60)
    expect(#sent).toBe(n)
  end)
end)

-- The other tests answer with a modelled game. These read the captured rows themselves.
describe("gowade reads the captured session", function()
  local function section(title, file)
    local f = assert(io.open("kb/raw/live/" .. (file or "gowade_session_2026-12-02") .. ".txt"))
    local rows, on = {}, false
    for l in f:lines() do
      l = l:gsub("%s+$", "")
      if l:find("^##### ") then on = l:find(title, 1, true) ~= nil
      elseif on then rows[#rows + 1] = l end
    end
    f:close()
    expect(#rows > 0).toBe(true)
    return rows
  end

  it("LOOK ME: all three runes, one of them split over two rows", function()
    reset()
    local runes = ataxiaGoWade_readRunes(section("LOOK ME"))
    expect(runes.jera).toBe(true)
    expect(runes.algiz).toBe(true)
    expect(runes.berkana).toBe(true)
  end)

  it("FLIP COIN at the casino: refused, over its two rows", function()
    reset()
    local rows = section("FLIP COIN at the casino entrance")
    expect(ataxiaGoWade_readNoFlip(rows[1] .. " " .. rows[2])).toBe("refused")
  end)

  it("the refusals of 2026-12-04: the lines of the modelled game are the captured ones", function()
    reset()
    local f = assert(io.open("kb/raw/live/gowade_refusals_2026-12-04.txt"))
    local text = f:read("*a")
    f:close()
    for _, l in ipairs({ NO_FOCUS, NO_DUPLICATE, TOO_SOON }) do expect(text:find(l, 1, true) ~= nil).toBe(true) end
  end)

  it("FLIP COIN in the bar on its cooldown: each of the three answers reads as the cooldown", function()
    reset()
    local n = 0
    for _, l in ipairs(section("FLIP COIN in the bar", "gowade_refusals_2026-12-04")) do
      if l:find("faceless coin", 1, true) then
        n = n + 1
        expect(ataxiaGoWade_readNoFlip(l)).toBe("cooldown")
      end
    end
    expect(n).toBe(3)
  end)

  it("FLIP COIN in the bar and the DEF after it: heads, 59 minutes", function()
    reset()
    for _, l in ipairs(section("FLIP COIN at the bar", "coin_flip_2026-12-02")) do row(l) end
    expect(disk.coin.result).toBe("xp")
    for _, l in ipairs(section("DEF after the flip", "coin_flip_2026-12-02")) do row(l) end
    expect(#echoes).toBe(1)            -- DEF agrees, so it says nothing
    reset()
    for _, l in ipairs(section("DEF after the flip", "coin_flip_2026-12-02")) do row(l) end
    expect((ataxiaGoWade_coinLeft())).toBe(59 * 60)
  end)
end)

describe("the gowade alias", function()
  it("takes gowade and go wade with its three words, and nothing else", function()
    for _, t in ipairs({ "gowade", "go wade", "gowade stop", "go wade go", "gowade status" }) do expect(aliasFires(t)).toBe(true) end
    for _, t in ipairs({ "goto wade", "gowades", "wade mnemosyne", "go" }) do expect(aliasFires(t)).toBe(false) end
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
table.save, table.load = realSave, realLoad
if not ok then error(err) end
