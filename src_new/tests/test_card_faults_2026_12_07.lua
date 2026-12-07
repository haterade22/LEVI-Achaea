--- test_card_faults_2026_12_07.lua -- four legend deck and talisman code faults (2026-12-07)
--
-- 1. The draw trigger (legenddeck_cards/006) waited for "You draw forth the power of X", a line no log
--    holds. The game says "You draw forth a card depicting X from your deck, ..." (or "As you draw
--    forth ..." for Seasone), so ldm.onDraw never ran.
-- 2. ldm.matchFullName("the Black Boar") returned nil: the key is BlackBoar, one word.
-- 3. `aconfig seasone` was stored and never read: the Mnemosyne card layer drew Seasone either way.
-- 4. The vulture's talon waited 180 s; HELP 19.24.2 says 5 minutes (kb/raw/help/19.24.2_death-talismans.txt:60).
--
-- The REAL scripts, trigger patterns and trigger bodies run here. Every global this file changes is
-- restored at the end (one shared Lua state).

local mock = require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local LEVI = "src_new/scripts/levi_ataxia/levi/ataxia/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/legenddeck_cards/"

local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return (s:gsub("\r\n", "\n")) end

-- Run a trigger file on one game row, as Mudlet does: its own patterns, then its body. False = no match.
local function row(file, text)
  local m = TL.captures(TL.patterns(TRIG .. file), text)
  if not m then return false end
  line, matches = text, m
  assert((loadstring or load)(read(TRIG .. file):match("%]%]%-%-\n(.*)$"), "=" .. file))()
  return true
end

local clock = 900000

local ok, err = pcall(function()

getEpoch = function() return clock end
ataxiaEcho = function() end
ataxia = { settings = { separator = ";" }, vitals = { hpp = 100, rage = 0 }, afflictions = {}, mnemosyne = { run = {} } }
ataxiaBasher = { inMnemosyne = true }
ataxiaTemp = {}
gmcp = { Room = { Info = { area = "", num = 5 } }, Char = { Status = { class = "Magi" } } }
target, secondTarget = 7, "a lean dirangi"

-- The real deck manager: its namespace, its card database and its functions.
ldm = nil
for _, f in ipairs({ "001_Legend_Deck_Init", "002_Legend_Deck_DB", "003_Legend_Deck_Functions" }) do
  local okL, errL = pcall(dofile, LEVI .. "legend_deck/" .. f .. ".lua")
  if not okL then error("failed to load " .. f .. ": " .. tostring(errL)) end
end
ldm.save = function() end -- 004 writes a file; nothing here may touch the disk
ldm.config.echoDraws = false

-- The real Mnemosyne card layer: its confirm handler is what the draw line feeds.
local okM, errM = pcall(dofile, LEVI .. "basher/010_Mnemosyne_Legend_Deck.lua")
if not okM then error("failed to load basher/010: " .. tostring(errM)) end

local function resetDeck()
  ldm.deck = {}
  ldm.initDeck()
  ldm.deck.Seasone.charges, ldm.deck.BlackBoar.charges, ldm.deck.Vellis.charges = 3, 2, 4
  ataxiaTemp = {}
  clock = clock + 1000
end

describe("1. the draw line: legenddeck_cards/006 matches the game's own words", function()
  it("Seasone's draw line counts a charge down and confirms the card layer's pick", function()
    resetDeck()
    ataxiaTemp.mnemLdeckPending = { key = "Seasone", cmd = "ldeck draw seasone elixir", at = clock - 1 }
    -- Verbatim, ANOTHER PLAYER: kb/raw/logs/2026-11-01_unknown_earthlord-vs-blademaster_loss_OwkA-G99.txt:2
    expect(row("006_LDeck_Draw_Success.lua",
      "As you draw forth a card depicting Seasone, the Industrious from your deck, your heart begins to race.")).toBeTrue()
    expect(ldm.deck.Seasone.charges).toBe(2)
    expect(ataxiaTemp.mnemLdeckPending).toBeNil()
    expect(ataxiaTemp.mnemLdeckAt.Seasone).toBe(clock)
  end)

  it("the Black Boar's draw line counts a charge down (a name that starts with an article)", function()
    resetDeck()
    -- Verbatim, ANOTHER PLAYER: kb/raw/logs/2026-11-01_unknown_earthlord-vs-blademaster_loss_OwkA-G99.txt:19
    expect(row("006_LDeck_Draw_Success.lua",
      "You draw forth a card depicting the Black Boar from your deck, displaying it for all to see.")).toBeTrue()
    expect(ldm.deck.BlackBoar.charges).toBe(1)
    expect(ataxiaTemp.mnemLdeckAt.BlackBoar).toBe(clock)
  end)

  it("a groupmate's draw is not ours: no count changes", function()
    resetDeck()
    -- Verbatim after the timestamp column, OURS: kb/raw/logs/ours/2026-11-03_102828_Harkon.log:6155
    expect(row("006_LDeck_Draw_Success.lua",
      "Antoninus draws forth a card depicting Vellis, the butterfly collector from his deck, displaying it for all the world to see.")).toBeFalse()
    -- Verbatim after the timestamp column, OURS: kb/raw/logs/ours/2026-11-02_122916_Antoninus.log:250
    expect(row("006_LDeck_Draw_Success.lua",
      "Antoninus draws forth a card depicting the Mud-coated Hippo from his deck, holding it towards you.")).toBeFalse()
    expect(ldm.deck.Vellis.charges).toBe(4)
    expect(ataxiaTemp.mnemLdeckAt).toBeNil()
  end)

  -- R5 of the review (2026-12-07): this test once started at 2 and read 1 at the end, which the charge
  -- line sets outright, so it could not fail. Now our count is stale (5): the draw line counts one
  -- down (4, asserted between the lines), and the charge line then sets the game's count (1).
  it("the draw line counts one down; the charge line after it sets the game's count", function()
    resetDeck()
    ldm.deck.BlackBoar.charges = 5
    row("006_LDeck_Draw_Success.lua",
      "You draw forth a card depicting the Black Boar from your deck, displaying it for all to see.")
    expect(ldm.deck.BlackBoar.charges).toBe(4)
    -- Verbatim, ANOTHER PLAYER: kb/raw/logs/2026-11-01_unknown_earthlord-vs-blademaster_loss_OwkA-G99.txt:20
    expect(row("001_Identify_Uses.lua",
      "A card depicting the Black Boar may be used 1 more times before its potential will need to be restored.")).toBeTrue()
    expect(ldm.deck.BlackBoar.charges).toBe(1)
  end)
end)

describe("2. ldm.matchFullName: full names with an article, an honorific or a hyphen", function()
  it("resolves the game's names to the deck keys", function()
    expect(ldm.matchFullName("the Black Boar")).toBe("BlackBoar") -- earthlord log :19
    expect(ldm.matchFullName("Seasone, the Industrious")).toBe("Seasone") -- earthlord log :2
    expect(ldm.matchFullName("Vellis, the butterfly collector")).toBe("Vellis") -- Harkon.log:6155
    expect(ldm.matchFullName("the Ice-fanged Leopard")).toBe("Leopard") -- kb/raw/logs/2026-11-03_shikudo-group-alias.txt:1172
    expect(ldm.matchFullName("Yudhishthira, The Red")).toBe("Yudhishthira") -- kb/raw/logs/ours/2026-12-01_091132_Aegoth.log:689
    expect(ldm.matchFullName("Han-Silnar")).toBe("Han-silnar") -- the LDECK LIST key is Han-silnar
  end)

  it("still returns nil for a name we do not carry", function()
    expect(ldm.matchFullName("Somebody, the Unknown")).toBe(nil)
    expect(ldm.matchFullName("the")).toBe(nil)
  end)
end)

describe("3. aconfig seasone switches the Mnemosyne Seasone draw", function()
  local function seasoneRound()
    ataxiaTemp = {}
    clock = clock + 1000
    ataxia.vitals.hpp = 30 -- under seasoneAt (35), over maranAt (20)
    ldm.deck = {}
    ldm.initDeck()
    return (ataxiaBasher_mnemLdeckPick())
  end

  it("draws Seasone at 30% while the setting is on, or was never set", function()
    ataxiaBasher.seasone = true
    expect(seasoneRound()).toBe("Seasone")
    ataxiaBasher.seasone = nil
    expect(seasoneRound()).toBe("Seasone")
  end)

  it("does not draw Seasone when the player turned it off", function()
    ataxiaBasher.seasone = false
    expect(seasoneRound()).toBe(nil)
    ataxiaBasher.seasone = nil
  end)

  it("the alias toggles the value the card layer reads", function()
    ataxia_saveSettings = function() end
    local body = read("src_new/aliases/levi_ataxia/for_levi/levi_062424/configs/011_Seasone.lua"):match("%]%]%-%-\n(.*)$")
    ataxiaBasher.seasone = true
    assert((loadstring or load)(body, "=011_Seasone"))()
    expect(ataxiaBasher.seasone).toBe(false)
    expect(seasoneRound()).toBe(nil)
    assert((loadstring or load)(body, "=011_Seasone"))()
    expect(ataxiaBasher.seasone).toBe(true)
    expect(seasoneRound()).toBe("Seasone")
  end)

  -- R3 of the review (2026-12-07): nil (never set) is on, so the first use turns it OFF. It turned nil
  -- into true and said "Will use": turning it off took two commands.
  it("never set (nil = on): the first use turns it off", function()
    ataxia_saveSettings = function() end
    local said = {}
    ataxiaEcho = function(t) said[#said + 1] = tostring(t) end
    local body = read("src_new/aliases/levi_ataxia/for_levi/levi_062424/configs/011_Seasone.lua"):match("%]%]%-%-\n(.*)$")
    ataxiaBasher.seasone = nil
    assert((loadstring or load)(body, "=011_Seasone"))()
    ataxiaEcho = function() end
    expect(ataxiaBasher.seasone).toBe(false)
    expect(said[1]:find("Will NOT use", 1, true) ~= nil).toBeTrue()
    expect(seasoneRound()).toBe(nil)
    ataxiaBasher.seasone = nil
  end)
end)

describe("4. the vulture's talon waits 5 minutes (HELP 19.24.2)", function()
  local function load(saved)
    ataxia = { vultureTalon = saved or {} }
    ataxiaTemp = {}
    dofile(LEVI .. "swaps/005_Vulture_Talon.lua")
  end

  it("a new profile waits 300 s", function()
    load()
    expect(ataxia.vultureTalon.cooldownDuration).toBe(300)
    ataxiaTemp.vultureTalonAt = clock - 299
    expect(ataxia_vultureTalonReady()).toBeFalse()
    ataxiaTemp.vultureTalonAt = clock - 300
    expect(ataxia_vultureTalonReady()).toBeTrue()
  end)

  -- The migration runs where the value is read (R2 of the review, 2026-12-07), so each case reads
  -- through ataxia_vultureTalonReady.
  it("a save with the old default 180 moves to 300, once", function()
    load({ cooldownDuration = 180 })
    ataxiaTemp.vultureTalonAt = clock - 299
    expect(ataxia_vultureTalonReady()).toBeFalse()
    expect(ataxia.vultureTalon.cooldownDuration).toBe(300)
    -- After the move a value the player sets stays, also 180.
    ataxia.vultureTalon.cooldownDuration = 180
    dofile(LEVI .. "swaps/005_Vulture_Talon.lua")
    expect(ataxia_vultureTalonReady()).toBeTrue()
    expect(ataxia.vultureTalon.cooldownDuration).toBe(180)
  end)

  -- R2 of the review: Mudlet runs the script at start, BEFORE sysLoadEvent merges the save
  -- (001_Save_Load_Settings.lua: registerAnonymousEventHandler("sysLoadEvent", "ataxia_loadSettings");
  -- its deepMerge writes each saved scalar with `dst[k] = v`). A marker spent at load let the saved
  -- 180 come back (the maintainer's live profile held 180 on 2026-12-07).
  it("the script loads first, then the save merges 180 in: the read moves it to 300", function()
    load()
    for k, v in pairs({ cooldownDuration = 180 }) do ataxia.vultureTalon[k] = v end -- the deepMerge of a save
    ataxiaTemp.vultureTalonAt = clock - 299
    expect(ataxia_vultureTalonReady()).toBeFalse()
    expect(ataxia.vultureTalon.cooldownDuration).toBe(300)
    ataxiaTemp.vultureTalonAt = clock - 300
    expect(ataxia_vultureTalonReady()).toBeTrue()
  end)

  it("a save with another value keeps it", function()
    load({ cooldownDuration = 240 })
    expect(ataxia.vultureTalon.cooldownDuration).toBe(240)
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
mock.reset()
if not ok then error(err, 0) end
