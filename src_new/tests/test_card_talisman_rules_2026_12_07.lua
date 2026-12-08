--- test_card_talisman_rules_2026_12_07.lua -- the card and talisman rules of the census (basher/019, 2026-12-07)
--
-- The maintainer: "proceed with your recommendations here - Legend deck and talisman census", and "Turn the joker
-- rules on by default too". The rules (kb/items/cards.json): the black diamond in a clear room of an area hunt, the
-- horn of the Hunt while we lead, the crumpled map by hand plus a lock echo, the Death's Call at the end of a path,
-- Matic / Seasone / Xylthus / Covenant outside the tower (the tower layer's own pick, basher/010), the jokers
-- Boulder -> Icosse and Alcibiades -> Matic, Icosse in the tower, Telar at the start of an area hunt.
--
-- The REAL basher/001 round and tryAttack (genrunning/004), search_targets (genrunning/002), the card layer
-- (basher/010), the rules (basher/019) and the REAL deck manager (legend_deck/001-003) run here; the game's lines
-- go through the REAL triggers (legenddeck_cards/001 and /008, 810, 811). Game lines:
--   "A card depicting X may be used N more times before ..."  kb/raw/logs/2026-11-01_unknown_earthlord-vs-blademaster_loss_OwkA-G99.txt:3
--   "A card depicting X currently lacks the power to invoke its stored potential."  the shape of trigger 357's
--      captured Nicator line (legenddeck_cards/008's pattern); the card names are the census's (ldm.db)
--   "Valkael begins to follow you."  kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt:166
--   "You are leading a group consisting of: Agathon, Ryzant, and Valkael."  same file :200
-- No line of the diamond, the horn, the bugle or the map is captured (kb/items/talismans-fallenelders.md), so no
-- test invents one: their tries end on our balance or equilibrium falling, or on their bound.
-- Every global this file changes is restored at the end (one shared Lua state).

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local LEVI = "src_new/scripts/levi_ataxia/levi/ataxia/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"
local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return (s:gsub("\r\n", "\n")) end

local clock = 700000
local echoes = {}
local walked = 0

local ok, err = pcall(function()

getEpoch = function() return clock end
ataxiaEcho = function(t) echoes[#echoes + 1] = tostring(t) end
leviEcho = function(_, t) echoes[#echoes + 1] = tostring(t) end
cecho = function() end
get_Battlerage = function() end
tAttack = function() return "bash 501" end
haveDef = function() return false end
ataxia_saveSettings = function() end
ataxia_paused = function() return false end
ataxia_isMaintainer = function() return false end
deleteLine = deleteLine or function() end -- the LDECK LIST row gags its line (restored at the end)
sendGMCP = function() end
function affed(what)
  local v = ataxia.afflictions[what:lower()]
  return v ~= nil and v ~= false
end
ataxiaWhy = setmetatable({ on = function() return false end, live = function() return false end },
  { __index = function() return function() end end })
ataxia = { settings = { separator = ";" }, vitals = {}, afflictions = {}, defences = {}, denizensHere = {}, playersHere = {} }
ataxiaBasher = {}
ataxiaTemp = {}
ataxiaTables = {}
battleRage_Timers = {}
bashStats = {}
mmp = { speedWalkCounter = 0, paused = false, pause = function() end }
gmcp = {
  Room = { Info = { area = "the Barony of Dun Valley", num = 4000, details = {} } },
  Char = { Status = { class = "Serpent", level = "80 ", name = "Tester" }, Vitals = { bal = "1", eq = "1" } },
  IRE = { Target = { Info = {} } },
}
ataxia_sendWrapped, ataxia_rawSend = nil, nil
send = mock.send

ldm = nil
for _, f in ipairs({ "001_Legend_Deck_Init", "002_Legend_Deck_DB", "003_Legend_Deck_Functions" }) do
  local okL, errL = pcall(dofile, LEVI .. "legend_deck/" .. f .. ".lua")
  if not okL then error("failed to load " .. f .. ": " .. tostring(errL)) end
end
ldm.save = function() end
ldm.config.echoDraws = false

for _, f in ipairs({ "basher/001_Bashing_Functions.lua", "basher/010_Mnemosyne_Legend_Deck.lua",
                     "basher/019_Card_Talisman_Rules.lua", "genrunning/002_search_targets.lua",
                     "genrunning/004_Autobashing_Functions.lua", "genrunning/001_Bashing_API.lua" }) do
  local okL, errL = pcall(dofile, LEVI .. f)
  if not okL then error("Failed to load " .. f .. ": " .. tostring(errL)) end
end
ataxiaBasher_bashingFuncs = setmetatable({}, { __index = function() return "tAttack" end })
ataxiaBasher_dangerLevel = function() return "attack", "test" end
ataxiaBasher_checkPlayerFlee = function() return false end
ataxiaBasher_throttleCheck = function() return true end
ataxia_escapeOwnsEq = function() return false end
ataxia_loadCureRound = function() return nil end
ataxiaBasher_startStuckTimer = function() end
ataxiaBasher_considerRecon = function() end
expandAlias = function(cmd) if cmd:find("^goto ") then walked = walked + 1 end end
getPath = function() end

-- Run a trigger file on one game row, as Mudlet does: its own patterns, then its body. False = no match.
local function row(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  if not m then return false end
  line, matches = text, m
  assert((loadstring or load)(read(TRIG .. file):match("%]%]%-%-\n(.*)$"), "=" .. file))()
  return true
end

local function cmd(text)
  local m = { text, text:match("^bash cards%s*(%S*)%s*(.-)%s*$") }
  if m[2] == "" then m[2] = nil end
  if m[3] == "" then m[3] = nil end
  matches = m
  assert((loadstring or load)(read(ALIAS .. "configs/040_Card_Rules.lua"):match("%]%]%-%-\n(.*)$"), "=040"))()
end

local AREA = "the Barony of Dun Valley"
local function reset()
  mock.reset()
  clock = clock + 100000
  walked = 0
  echoes = {}
  ataxia.afflictions = {}
  ataxia.defences = {}
  ataxia.vitals = { bal = true, eq = true, hpp = 100, mpp = 100, mp = 5000, maxmp = 5000 }
  ataxia.denizensHere = {}
  ataxia.playersHere = {}
  ataxia.mnemosyne = { _denizenCount = function() local n = 0; for _ in pairs(ataxia.denizensHere) do n = n + 1 end; return n end, run = {}, map = {} }
  gmcp.Char.Vitals = { bal = "1", eq = "1" }
  gmcp.Room.Info.num, gmcp.Room.Info.area = 4000, AREA
  ataxiaTemp = {}
  ataxiaBasher.enabled, ataxiaBasher.paused, ataxiaBasher.manual, ataxiaBasher.areabash = true, false, false, true
  ataxiaBasher.inMnemosyne = false
  ataxiaBasher.cardRules, ataxiaBasher.cardRuleAt = nil, nil
  ataxiaBasher.mnemLdeck = { enabled = true, maranAt = 20, seasoneAt = 35, maticAt = 3, conserveAt = 25 }
  ataxiaBasher.targetList = { [AREA] = { "a hulking bandit" } }
  ataxiaBasher.dangerList = {}
  ataxiaBasher.bloodMaidenBosses = { ["Underlord Seroth"] = true }
  ataxiaBasher_areaKey = function() return gmcp.Room.Info.area end
  ataxiaBasher_path = { 4001 }
  found_target, target, secondTarget = false, nil, nil
  ldm.deck = {}
  ldm.initDeck()
  ataxia_isMaintainer = function() return true end -- the maintainer's own character, unless a test says not
end

local function sent() local s = table.concat(mock.sent_commands, " | "); mock.sent_commands = {}; return s end
local function tick() ataxiaBasher_atk = false; return ataxiaBasher_tryAttack() end
local function has(list, needle)
  for _, e in ipairs(list) do if e:find(needle, 1, true) then return true end end
  return false
end

describe("the black diamond (the maintainer, 2026-12-01: auto CRACK in a clear room, outside the tower)", function()
  it("H1a: OFF at install for another player; ON for the maintainer's character", function()
    reset()
    ataxia_isMaintainer = function() return false end
    tick()
    expect(sent()).toBe("")
    expect(walked).toBe(1)
  end)

  it("H1b: a denizen that walks in after the crack and is no elemental is never taken; 10 s: no target, the walk goes on", function()
    reset()
    tick()
    sent()
    clock = clock + 2
    ataxia.denizensHere = { [8801] = "a hulking bandit" }
    tick()
    expect(ataxiaTemp.diamondPrey).toBe(nil)
    expect(walked).toBe(0)
    clock = clock + 8.5
    ataxia.denizensHere = {}
    tick()
    expect(walked).toBe(1)
    expect(has(echoes, "no elemental came in 10 s")).toBeTrue()
    expect(ataxiaBasher.cardRuleAt.diamondCracks).toBe(nil) -- H1c: a crack counts only when its elemental is seen
  end)

  it("M6: the health reason is said once a session, whatever the number", function()
    reset()
    ataxia.vitals.hpp = 80
    tick()
    ataxia.vitals.hpp = 79
    tick()
    ataxia.vitals.hpp = 78
    tick()
    local n = 0
    for _, e in ipairs(echoes) do if e:find("DIAMOND -- not now: health", 1, true) then n = n + 1 end end
    expect(n).toBe(1)
  end)

  it("is ON for the maintainer, cracks once in a clear room and holds the walk", function()
    reset()
    tick()
    expect(sent()).toBe("queue add freestand crack diamond")
    expect(walked).toBe(0)
    clock = clock + 1
    tick()
    expect(sent()).toBe("") -- sent once: no replay, nothing queued after it
    expect(walked).toBe(0)
  end)

  it("LOW 2: an elemental that comes while another player is here is not taken; one in the room when he comes is dropped", function()
    reset()
    tick()
    sent()
    clock = clock + 2
    ataxia.playersHere = { "Valkael" }
    ataxia.denizensHere = { [9911] = "a towering earth elemental" }
    tick()
    expect(ataxiaTemp.diamondPrey).toBe(nil)
    ataxia.playersHere = {}
    tick() -- he left: ours
    expect(ataxiaTemp.diamondPrey.id).toBe(9911)
    ataxia.playersHere = { "Valkael" }
    expect(ataxiaBasher_diamondPreyTarget()).toBe(nil)
  end)

  it("the elemental that comes is the target; the walk waits while it lives", function()
    reset()
    tick()
    sent()
    clock = clock + 2
    ataxia.denizensHere = { [9911] = "a towering earth elemental" }
    tick() -- the hold sees it
    expect(walked).toBe(0)
    search_targets()
    expect(target).toBe(9911)
    expect(secondTarget).toBe("a towering earth elemental")
    expect(ataxiaBasher.cardRuleAt.diamondCracks).toBe(1)
    -- It dies: the walk goes on, and no second crack this session (1 per session at install).
    ataxia.denizensHere = {}
    found_target = false
    tick()
    expect(walked).toBe(1)
    expect(sent():find("crack", 1, true)).toBe(nil)
  end)

  it("no elemental in 10 s: given up for the session, said once, and the walk goes on", function()
    reset()
    tick()
    sent()
    clock = clock + 10.5
    tick()
    expect(walked).toBe(1)
    expect(has(echoes, "no elemental came in 10 s")).toBeTrue()
  end)

  it("a flee out of the room during the try counts as this session's crack", function()
    reset()
    tick()
    expect(sent()).toBe("queue add freestand crack diamond")
    gmcp.Room.Info.num = 4002
    tick()
    expect(has(echoes, "we left the room while its try ran")).toBeTrue()
    tick()
    expect(sent()).toBe("")
  end)

  it("never in a room with a denizen, a player, low health or low mana; each says why", function()
    reset()
    ataxia.denizensHere = { [77] = "a shopkeeper" }
    tick()
    expect(sent()).toBe("")
    expect(walked).toBe(1)
    expect(has(echoes, "a denizen is in the room")).toBeTrue()
    reset()
    ataxia.playersHere = { "Valkael" }
    tick()
    expect(sent()).toBe("")
    reset()
    ataxia.vitals.hpp = 80
    tick()
    expect(sent()).toBe("")
    expect(has(echoes, "health 80% under 85%")).toBeTrue()
    reset()
    ataxia.vitals.mpp = 60
    tick()
    expect(sent()).toBe("")
    expect(has(echoes, "mana 60% under 70%")).toBeTrue()
  end)

  it("never in the tower, nor in manual mode, nor after ten cracks, nor when switched off", function()
    reset()
    ataxiaBasher.inMnemosyne = true
    tick()
    expect(sent():find("crack", 1, true)).toBe(nil)
    reset()
    ataxiaBasher.manual, ataxiaBasher.areabash = true, false
    tick()
    expect(sent():find("crack", 1, true)).toBe(nil)
    reset()
    ataxiaBasher.cardRuleAt = { diamondCracks = 10 }
    tick()
    expect(sent()).toBe("")
    reset()
    cmd("bash cards diamond off")
    expect(ataxiaBasher.cardRules.diamond).toBeFalse()
    tick()
    expect(sent()).toBe("")
    expect(walked).toBe(1)
  end)

  -- Saved-data review, 2026-12-07: the crack count is saved per profile; a new diamond needs it back at 0.
  it("bash cards diamondreset: after ten cracks a new diamond cracks again", function()
    reset()
    ataxiaBasher.cardRuleAt = { diamondCracks = 10 }
    tick()
    expect(sent()).toBe("")
    reset()
    ataxiaBasher.cardRuleAt = { diamondCracks = 10 }
    cmd("bash cards diamondreset")
    expect(ataxiaBasher.cardRuleAt.diamondCracks).toBe(0)
    tick()
    expect(sent():find("crack diamond", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("the horn of the Hunt (the maintainer, 2026-12-01: a boss or a dangerous mob, while we LEAD)", function()
  local SWING = "queue addclearfull freestand stand | bash 501"
  local function fight()
    reset()
    found_target, target, secondTarget = true, 501, "Underlord Seroth"
    ataxia.denizensHere = { [501] = "Underlord Seroth" }
    ataxiaBasher.cardRules = { hornTypes = { ["underlord seroth"] = "undead" } }
  end
  local function round() mock.sent_commands = {}; ataxiaBasher_assembleAttack(); return sent() end
  local LEADING = "You are leading a group consisting of: Agathon, Ryzant, and Valkael."

  it("M3: leading (the 811 line and a follower here): ONE direct send, stamped at the send, and the swing goes", function()
    fight()
    expect(row("811_Group_Leading.lua", LEADING)).toBeTrue()
    ataxia.playersHere = { "Valkael" }
    expect(round()).toBe("blow horn at undead | " .. SWING)
    expect(ataxiaBasher.cardRuleAt.horn).toBe(clock)
    clock = clock + 0.3
    expect(round()).toBe(SWING) -- no replay
    clock = clock + 3500
    expect(round()).toBe(SWING) -- the hour is not over
  end)

  it("M3: sent only with balance and equilibrium up", function()
    fight()
    row("811_Group_Leading.lua", LEADING)
    ataxia.playersHere = { "Valkael" }
    gmcp.Char.Vitals.bal = "0"
    expect(round()).toBe(SWING)
    expect(ataxiaBasher.cardRuleAt.horn).toBe(nil)
    gmcp.Char.Vitals.bal = "1"
    expect(round()).toBe("blow horn at undead | " .. SWING)
  end)

  it("H2: a follower alone is not leading; the 811 line counts for 30 min", function()
    fight()
    expect(row("810_Group_Follower.lua", "Valkael begins to follow you.")).toBeTrue()
    expect(row("810_Group_Follower.lua", "A menacing boomslang snake begins to follow you.")).toBeFalse()
    ataxia.playersHere = { "Valkael" }
    expect(round()).toBe(SWING) -- no "You are leading" line
    row("811_Group_Leading.lua", LEADING)
    expect(ataxiaTemp.followers.Agathon).toBe(clock)
    clock = clock + 1801
    expect(round()).toBe(SWING) -- the line is too old
    row("811_Group_Leading.lua", LEADING)
    expect(round()).toBe("blow horn at undead | " .. SWING)
  end)

  it("LOW 1: not while we are dying fast (the full escape question, not only the active escape)", function()
    fight()
    row("811_Group_Leading.lua", LEADING)
    ataxia.playersHere = { "Valkael" }
    local saved = ataxia_escapeOwnsEq
    ataxia_escapeOwnsEq = function(activeOnly)
      if activeOnly then return false end
      return true, "DYING FAST 1.0s ago: the escape goes first", "dying"
    end
    local r = round()
    ataxia_escapeOwnsEq = saved
    expect(r).toBe(SWING)
    expect(ataxiaBasher.cardRuleAt.horn).toBe(nil)
  end)

  it("H2: OFF at install for another player", function()
    fight()
    ataxia_isMaintainer = function() return false end
    row("811_Group_Leading.lua", LEADING)
    ataxia.playersHere = { "Valkael" }
    expect(round()).toBe(SWING)
  end)

  it("not without a follower here, not on an ordinary mob, not without a type", function()
    fight()
    row("811_Group_Leading.lua", LEADING)
    expect(round()).toBe(SWING) -- nobody of the group is here
    ataxia.playersHere = { "Valkael" }
    secondTarget = "a hulking bandit"
    expect(round()).toBe(SWING)
    secondTarget = "Underlord Seroth"
    ataxiaBasher.cardRules.hornTypes = {}
    expect(round()).toBe(SWING)
    expect(has(echoes, "bash cards horntype")).toBeTrue()
  end)

  it("bash cards horntype sets the type of the current target", function()
    fight()
    ataxiaBasher.cardRules.hornTypes = {}
    cmd("bash cards horntype undead")
    expect(ataxiaBasher.cardRules.hornTypes["underlord seroth"]).toBe("undead")
  end)
end)

describe("the crumpled map (by hand; an echo when we are being locked)", function()
  it("lvmap: UNFURL MAP, then TOUCH the place 4 s later; never by itself", function()
    reset()
    matches = { "lvmap newthera", "newthera" }
    assert((loadstring or load)(read(ALIAS .. "movement/017_Map_Escape.lua"):match("%]%]%-%-\n(.*)$"), "=017"))()
    expect(sent()).toBe("unfurl map")
    local timer = mock.active_timers[#mock.active_timers]
    expect(timer.delay).toBe(4)
    timer.callback()
    expect(sent()).toBe("touch newthera")
    expect(ataxiaBasher.cardRules.mapPlace).toBe("newthera")
  end)

  it("the echo: softlocked and the map ready, Leviticus only by default, never a send", function()
    reset()
    ataxia_isMaintainer = function() return false end
    ataxiaBasher.enabled = false
    ataxia_lockStage = function() return 2 end
    expect(ataxia_mapEscapeEcho()).toBeFalse() -- not the maintainer: OFF by default
    ataxia_isMaintainer = function() return true end
    expect(ataxia_mapEscapeEcho()).toBeTrue()
    expect(has(echoes, "MAP READY")).toBeTrue()
    expect(sent()).toBe("")
    clock = clock + 5
    expect(ataxia_mapEscapeEcho()).toBeFalse() -- 30 s between echoes
    ataxia_lockStage = function() return 1 end
    clock = clock + 60
    expect(ataxia_mapEscapeEcho()).toBeFalse()
    ataxia_isMaintainer = function() return false end
    ataxia_lockStage = nil
  end)
end)

describe("the Death's Call (OFF at install)", function()
  it("off: the end of the path ends the hunt as before", function()
    reset()
    ataxiaBasher_path = {}
    ataxiaBasher.cardRules = { diamond = false }
    local stopped = false
    local savedOff = ataxiaBasher_areaoff
    ataxiaBasher_areaoff = function() stopped = true end
    ataxiaBasher_nextRoom()
    ataxiaBasher_areaoff = savedOff
    expect(stopped).toBeTrue()
    expect(sent()).toBe("")
  end)

  it("on: blow once at the end of the path, then run the path again; then 2 h", function()
    reset()
    ataxiaBasher_path = {}
    ataxiaBasher.cardRules = { diamond = false, deathscall = true }
    local stopped, regen = false, 0
    local savedOff, savedGen = ataxiaBasher_areaoff, ataxiaBasher_generatePath
    ataxiaBasher_areaoff = function() stopped = true end
    ataxiaBasher_generatePath = function() regen = regen + 1; ataxiaBasher_path = { 4001, 4002 } end
    tick()
    expect(sent()).toBe("queue add freestand blow bugle")
    expect(stopped).toBeFalse()
    clock = clock + 1
    tick()
    expect(sent()).toBe("") -- once
    gmcp.Char.Vitals.bal = "0" -- it ran
    tick()
    expect(regen).toBe(1)
    expect(walked).toBe(1)
    expect(stopped).toBeFalse()
    -- The path ends again inside the 2 h: the hunt ends.
    gmcp.Char.Vitals.bal = "1"
    ataxiaBasher_path = {}
    clock = clock + 600
    tick()
    expect(stopped).toBeTrue()
    expect(regen).toBe(1)
    ataxiaBasher_areaoff, ataxiaBasher_generatePath = savedOff, savedGen
  end)
end)

describe("the tower's card rows outside the tower (OFF at install; the one pick of basher/010)", function()
  it("Matic: OFF at install; on, 3 bandits of the target list and a mob above 25%: one draw per room", function()
    reset()
    ataxia.denizensHere = { [1] = "a hulking bandit", [2] = "a hulking bandit", [3] = "a hulking bandit", [4] = "a shopkeeper" }
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe(nil)
    cmd("bash cards matic on")
    expect(ataxiaBasher.mnemLdeck.outside.matic).toBeTrue()
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe("Matic")
    gmcp.IRE.Target.Info = { hpperc = "20%" }
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe(nil) -- a dying mob
    gmcp.IRE.Target.Info = {}
    ataxia.denizensHere[3] = nil
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe(nil) -- two on the list; the shopkeeper does not count
  end)

  it("Seasone outside: at 35% health, the elixir variant; Maran never (the emergency Maran owns it)", function()
    reset()
    cmd("bash cards seasone on")
    ataxia.vitals.hpp = 15
    local key, draw = ataxiaBasher_mnemLdeckPick(clock)
    expect(key).toBe("Seasone")
    expect(draw).toBe("ldeck draw seasone elixir")
  end)

  it("Xylthus outside: Runewarden, Etch ready and 25 rage; never on a boss", function()
    reset()
    cmd("bash cards xylthus on")
    gmcp.Char.Status.class = "Runewarden"
    ataxia.vitals.rage = 40
    target, secondTarget = 501, "a hulking bandit"
    ataxiaBasher_rageAfford = function(r, c) return r >= c end
    local key, draw = ataxiaBasher_mnemLdeckPick(clock)
    expect(key).toBe("Xylthus")
    expect(draw).toBe("ldeck draw xylthus 501")
    secondTarget = "Underlord Seroth"
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe(nil)
    gmcp.Char.Status.class = "Serpent"
  end)

  it("Covenant outside: Blademaster with Headstrike ready", function()
    reset()
    cmd("bash cards covenant on")
    gmcp.Char.Status.class = "Blademaster"
    ataxia.vitals.rage = 40
    target, secondTarget = 501, "a hulking bandit"
    ataxiaBasher_rageAfford = function(r, c) return r >= c end
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe("Covenant")
    ataxiaTemp.bmHeadstrikeReadyAt = clock + 10
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe(nil)
    gmcp.Char.Status.class = "Serpent"
  end)
end)

describe("the jokers (ON outside the tower: the maintainer, 2026-12-07)", function()
  -- LDECK LIST rows of the census (kb/raw/legenddeck/2026-12-07_ldeck_list.txt:9 and :17), through the real row trigger.
  local function listed()
    expect(row("legenddeck_cards/004_LDeck_List_Line.lua", "Boulder              1          1               0")).toBeTrue()
    expect(row("legenddeck_cards/004_LDeck_List_Line.lua", "Alcibiades           1          1               0")).toBeTrue()
  end

  it("Icosse refused for no charge: Boulder refills it in the next clear room; the answer credits Icosse", function()
    reset()
    ataxiaBasher.cardRules = { diamond = false }
    listed()
    expect(row("legenddeck_cards/008_LDeck_No_Charges.lua",
      "A card depicting Icosse, Mirrored Ire currently lacks the power to invoke its stored potential.")).toBeTrue()
    expect(ldm.deck.Icosse.charges).toBe(0)
    tick()
    expect(sent()).toBe("queue add freestand ldeck draw boulder icosse")
    expect(walked).toBe(0)
    clock = clock + 2.6
    expect(row("legenddeck_cards/001_Identify_Uses.lua",
      "A card depicting a huge boulder may be used 0 more times before its potential will need to be restored.")).toBeTrue()
    tick()
    expect(ldm.deck.Icosse.charges).toBe(1)
    expect(walked).toBe(1)
  end)

  it("Matic at 0: Alcibiades refills it", function()
    reset()
    ataxiaBasher.cardRules = { diamond = false }
    listed()
    ldm.deck.Matic.charges = 0
    tick()
    expect(sent()).toBe("queue add freestand ldeck draw alcibiades matic")
  end)

  it("M5: never a joker that LDECK LIST did not show this session", function()
    reset()
    ataxiaBasher.cardRules = { diamond = false }
    ldm.deck.Icosse.charges = 0
    tick()
    expect(sent()).toBe("")
    expect(walked).toBe(1)
  end)

  it("M5: no answer line in 4 s stops that joker for the session, even when our balance fell", function()
    reset()
    ataxiaBasher.cardRules = { diamond = false }
    listed()
    ldm.deck.Icosse.charges = 0
    tick()
    expect(sent()).toBe("queue add freestand ldeck draw boulder icosse")
    gmcp.Char.Vitals.bal = "0"
    tick()
    expect(has(echoes, "no answer line")).toBeTrue()
    gmcp.Char.Vitals.bal = "1"
    clock = clock + 10
    tick()
    expect(sent()).toBe("")
  end)

  -- The tower (the maintainer, 2026-12-07: "Turn the jokers on in the tower too"): the MNEM card layer's round.
  local function towerMatic()
    reset()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher.manual, ataxiaBasher.areabash = true, false
    target = 501
    ataxia.denizensHere = { [501] = "a ghoul", [502] = "a ghoul", [503] = "a ghoul" }
    ldm.deck.Matic.charges = 0
  end

  it("tower: Matic wanted and at 0, Alcibiades listed: the joker draw goes in that round; its answer refills Matic", function()
    towerMatic()
    listed()
    expect(ataxiaBasher_mnemLdeck("|")).toBe("ldeck draw alcibiades matic|")
    expect(row("legenddeck_cards/001_Identify_Uses.lua",
      "A card depicting Alcibiades may be used 0 more times before its potential will need to be restored.")).toBeTrue()
    expect(ataxiaTemp.mnemLdeckPending).toBe(nil)
    expect(ldm.deck.Matic.charges).toBe(1)
    expect(has(echoes, "Alcibiades gave Matic one charge")).toBeTrue()
    clock = clock + 1
    expect(ataxiaBasher_mnemLdeck("|")).toBe("ldeck draw matic|") -- the refilled card, next round
  end)

  it("tower: Alcibiades not seen in LDECK LIST: nothing, and it says why", function()
    towerMatic()
    expect(ataxiaBasher_mnemLdeck("|")).toBe("")
    expect(has(echoes, "Alcibiades not seen in LDECK LIST")).toBeTrue()
  end)

  it("tower: no Matic wanted (2 denizens): no joker", function()
    towerMatic()
    listed()
    ataxia.denizensHere[503] = nil
    expect(ataxiaBasher_mnemLdeck("|")).toBe("")
  end)

  it("tower M5: no answer in the replay window stops that joker for the session", function()
    towerMatic()
    listed()
    expect(ataxiaBasher_mnemLdeck("|")).toBe("ldeck draw alcibiades matic|")
    ataxiaBasher_mnemLdeckSent() -- the round sent it (basher/001)
    clock = clock + 5
    expect(ataxiaBasher_mnemLdeck("|")).toBe("")
    expect(has(echoes, "no answer line")).toBeTrue()
    clock = clock + 100
    expect(ataxiaBasher_mnemLdeck("|")).toBe("")
  end)

  it("tower, the real round: a shut rider gate for over 4 s does not stop the joker; it goes when the gate opens", function()
    towerMatic()
    listed()
    found_target, secondTarget = true, "a ghoul"
    local function round() mock.sent_commands = {}; ataxiaBasher_assembleAttack(); return sent() end
    ataxia.afflictions.prone = true -- the rider gate is shut: the draw waits unsent
    expect(round():find("alcibiades", 1, true)).toBe(nil)
    clock = clock + 5
    expect(round():find("alcibiades", 1, true)).toBe(nil)
    expect(has(echoes, "no answer line")).toBeFalse()
    ataxia.afflictions.prone = nil
    clock = clock + 0.5
    expect(round()).toBe("queue addclearfull freestand ldeck draw alcibiades matic")
    expect(ataxiaTemp.mnemLdeckPending.sent).toBeTrue()
    clock = clock + 5
    round() -- now a SENT draw lapsed with no answer: that stops it
    expect(has(echoes, "no answer line")).toBeTrue()
  end)

  it("tower: a refused joker draw (trigger 008) zeroes the joker; the next pick skips with no charge", function()
    towerMatic()
    listed()
    expect(ataxiaBasher_mnemLdeck("|")).toBe("ldeck draw alcibiades matic|")
    expect(row("legenddeck_cards/008_LDeck_No_Charges.lua",
      "A card depicting Alcibiades currently lacks the power to invoke its stored potential.")).toBeTrue()
    expect(ldm.deck.Alcibiades.charges).toBe(0)
    expect(ataxiaTemp.mnemLdeckPending).toBe(nil)
    clock = clock + 60
    expect(ataxiaBasher_mnemLdeck("|")).toBe("")
    expect(has(echoes, "Alcibiades has no charge either")).toBeTrue()
  end)

  it("tower: jokers off, nothing", function()
    towerMatic()
    listed()
    cmd("bash cards jokers off")
    expect(ataxiaBasher_mnemLdeck("|")).toBe("")
  end)

  it("tower: the clear-room joker rule stays out (the tower round draws them)", function()
    reset()
    ataxiaBasher.cardRules = { diamond = false }
    listed()
    ataxiaBasher.inMnemosyne = true
    ataxiaBasher.mnemLdeck.enabled = false
    ldm.deck.Icosse.charges = 0
    tick()
    expect(sent()).toBe("")
  end)

  it("inert for a deck that holds the cards (every count above 0), and the joker's refusal ends it", function()
    reset()
    ataxiaBasher.cardRules = { diamond = false }
    listed()
    tick()
    expect(sent()).toBe("")
    expect(walked).toBe(1)
    reset()
    ataxiaBasher.cardRules = { diamond = false }
    listed()
    ldm.deck.Icosse.charges = 0
    tick()
    expect(sent()).toBe("queue add freestand ldeck draw boulder icosse")
    row("legenddeck_cards/008_LDeck_No_Charges.lua",
      "A card depicting a huge boulder currently lacks the power to invoke its stored potential.")
    tick()
    expect(ldm.deck.Icosse.charges).toBe(0)
    expect(has(echoes, "has no charge")).toBeTrue()
    clock = clock + 5
    tick()
    expect(sent()).toBe("") -- Boulder at 0: no second try
  end)

  it("off: nothing", function()
    reset()
    cmd("bash cards jokers off")
    ataxiaBasher.cardRules.diamond = false
    listed()
    ldm.deck.Icosse.charges = 0
    tick()
    expect(sent()).toBe("")
  end)
end)

describe("review LOWs", function()
  it("the hunt's end clears a Death's Call rerun and a clear-room try", function()
    reset()
    ataxiaTemp.deathsCallRerun, ataxiaTemp.cardIdle = true, { name = "telar" }
    ataxiaBasher_areaoff()
    expect(ataxiaTemp.deathsCallRerun).toBe(nil)
    expect(ataxiaTemp.cardIdle).toBe(nil)
  end)

  it("the rider gate is not asked when no clear-room rule wants to fire", function()
    reset()
    ataxiaBasher.cardRules = { diamond = false }
    local asked = 0
    local saved = ataxiaBasher_riderGate
    ataxiaBasher_riderGate = function() asked = asked + 1; return true end
    tick()
    ataxiaBasher_riderGate = saved
    expect(asked).toBe(0)
  end)
end)

describe("Icosse in the tower (OFF at install)", function()
  it("a big blow and no bloodshield ready: Icosse; with a shield ready, not", function()
    reset()
    ataxiaBasher.inMnemosyne = true
    local savedW, savedR = ataxiaBasher_bloodshieldWanted, ataxiaBasher_bloodshieldReady
    ataxiaBasher_bloodshieldWanted = function() return "a big blow" end
    ataxiaBasher_bloodshieldReady = function() return false, "no charge" end
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe(nil)
    cmd("bash cards icosse on")
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe("Icosse")
    ataxiaTemp.mnemLdeckAt = { Icosse = clock - 30 }
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe(nil) -- the 60 s gap
    ataxiaTemp.mnemLdeckAt = {}
    ataxiaBasher_bloodshieldReady = function() return true end
    expect(ataxiaBasher_mnemLdeckPick(clock)).toBe(nil)
    ataxiaBasher_bloodshieldWanted, ataxiaBasher_bloodshieldReady = savedW, savedR
  end)
end)

describe("Telar (OFF at install): once at the start of an area hunt", function()
  it("armed by the start of the hunt, drawn in the first clear room, once", function()
    reset()
    ataxiaBasher.cardRules = { diamond = false }
    local savedGen = ataxiaBasher_generatePath
    ataxiaBasher_generatePath = function() ataxiaBasher_path = { 4001 } end
    ataxiaBasher_areabash() -- F1: the start of the hunt, with the rule off
    expect(ataxiaTemp.telarWant).toBe(nil)
    cmd("bash cards telar on")
    ataxiaBasher_areabash() -- the start of the hunt arms it
    ataxiaBasher_generatePath = savedGen
    expect(ataxiaTemp.telarWant).toBe(AREA)
    tick()
    expect(sent()).toBe("queue add freestand ldeck draw telar")
    row("legenddeck_cards/001_Identify_Uses.lua",
      "A card depicting Telar may be used 1 more times before its potential will need to be restored.")
    tick()
    expect(walked).toBe(1)
    expect(ataxiaBasher_telarArm()).toBeFalse() -- this area is done this session
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
mock.reset()
if not ok then error(err, 0) end
