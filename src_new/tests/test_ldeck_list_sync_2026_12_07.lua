-- LDECK LIST sync (PM task 2026-12-07, found by the card census of achaea-37).
--
-- The game's header row ends with 8 spaces. Trigger 003 was type 3 (the exact whole line) without them,
-- so ldm.deckStart() never ran, the row and stop triggers (004/005, off by default) were never enabled,
-- and ldm.deck kept old charge counts (Covenant, Maran, Matic, Morimbuul, Seasone and Xylthus at 0 while
-- the game showed them full). These rows are copied verbatim from the census
-- kb/raw/legenddeck/2026-12-07_ldeck_list.txt (lines 4, 5, 19, 37, 38, 40, 48, 60, 61 of commit b76b8d96,
-- branch card-database), trailing spaces included.

local TL = dofile("src_new/tests/trigger_lib.lua")
require("mock_mudlet")

local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/legenddeck_cards/"
local T_START = TRIG .. "003_LDeck_List_Start.lua"
local T_LINE = TRIG .. "004_LDeck_List_Line.lua"
local T_STOP = TRIG .. "005_LDeck_List_Stop.lua"
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/legend_deck/"

local HEADER = "Name                 Charges    Max Charges     Charge Timer        "
local DASHES = "-------------------------------------------------------------------------------"
local ROWS = {
  "Covenant             3          3               0",
  "Maran                2          2               0",
  "Matic                3          3               0",
  "Morimbuul            3          3               0",
  "Seasone              3          3               0",
  "Ugrach               0          0               0",
  "Xylthus              3          3               0",
  "Zh'risia             3          3               0",
}

local realLdm, realLine, realMatches = ldm, line, matches
local realEnable, realDisable, realDelete = enableTrigger, disableTrigger, deleteLine
local enabled = {}

local ok, err = pcall(function()
  ldm = nil
  dofile(SCR .. "001_Legend_Deck_Init.lua")
  dofile(SCR .. "003_Legend_Deck_Functions.lua")

  local START_PATS, LINE_PATS = TL.patterns(T_START), TL.patterns(T_LINE)

  local function fire(path, text, m)
    line, matches = text, m or { text }
    dofile(path)
  end

  local function fresh()
    enabled = {}
    enableTrigger = function(name) enabled[name] = true; return true end
    disableTrigger = function(name) enabled[name] = false; return true end
    deleteLine = function() end
    ldm.save = function() end
    ldm.enabled = false
    ldm.state = { parsing = false, parsedCards = {} }
    ldm.deck = {
      Covenant = { charges = 0, max_charges = 3, charge_timer = 0 },
      Maran = { charges = 0, max_charges = 2, charge_timer = 0 },
      Seasone = { charges = 0, max_charges = 3, charge_timer = 0 },
    }
  end

  -- One LDECK LIST as the game sends it: the header, the dashes, the rows, the dashes, then the prompt.
  local function list(rows)
    if TL.anyMatches(START_PATS, HEADER) then fire(T_START, HEADER) end
    for _, row in ipairs(rows) do
      if enabled["LDM List Line"] then
        local m = TL.captures(LINE_PATS, row)
        if m then fire(T_LINE, row, m) end
      end
    end
    if enabled["LDM List Stop"] then fire(T_STOP, "") end
  end

  describe("LDECK LIST: the header row as the game sends it starts the sync", function()
    it("the header with its 8 trailing spaces matches trigger 003", function()
      expect(TL.anyMatches(START_PATS, HEADER)).toBe(true)
    end)
    it("the header without the trailing spaces still matches", function()
      expect(TL.anyMatches(START_PATS, "Name                 Charges    Max Charges     Charge Timer")).toBe(true)
    end)
    it("a card row and the dashes do not match the header trigger", function()
      expect(TL.anyMatches(START_PATS, ROWS[1])).toBe(false)
      expect(TL.anyMatches(START_PATS, DASHES)).toBe(false)
    end)
    it("the header enables the row and stop triggers", function()
      fresh()
      fire(T_START, HEADER)
      expect(enabled["LDM List Line"]).toBe(true)
      expect(enabled["LDM List Stop"]).toBe(true)
      expect(ldm.state.parsing).toBe(true)
    end)
  end)

  describe("LDECK LIST: the rows update ldm.deck", function()
    it("the six Mnemosyne cards read their charges from the game", function()
      fresh()
      list(ROWS)
      expect(ldm.state.parsing).toBe(false)
      expect(ldm.deck.Covenant.charges).toBe(3)
      expect(ldm.deck.Maran.charges).toBe(2)
      expect(ldm.deck.Matic.charges).toBe(3)
      expect(ldm.deck.Morimbuul.charges).toBe(3)
      expect(ldm.deck.Seasone.charges).toBe(3)
      expect(ldm.deck.Xylthus.charges).toBe(3)
      expect(ldm.deck.Maran.max_charges).toBe(2)
      expect(enabled["LDM List Line"]).toBe(false)
      expect(enabled["LDM List Stop"]).toBe(false)
    end)
    it("a name with an apostrophe is read", function()
      fresh()
      list(ROWS)
      expect(ldm.deck["Zh'risia"].charges).toBe(3)
    end)
    -- The game prints Ugrach as 0 / 0 / 0 (census line 57); the card has no charge limit (ldm.db max 99).
    it("Ugrach, printed with 0 charges, still has charges", function()
      fresh()
      list(ROWS)
      expect(ldm.hasCharges("Ugrach")).toBe(true)
      expect(ldm.deck.Ugrach.max_charges).toBe(99)
    end)
    it("the dashes row is not a card", function()
      expect(TL.captures(LINE_PATS, DASHES)).toBe(nil)
    end)
    -- No capture shows a running charge timer (every row of the census reads 0). A spent card is the
    -- row that has one, so the row must not depend on the timer being a bare number.
    it("a row whose timer is not a bare number still reads its charges (modelled on the census row of Maran)", function()
      fresh()
      list({ "Maran                1          2               1h 20m" })
      expect(ldm.deck.Maran.charges).toBe(1)
      expect(ldm.deck.Maran.max_charges).toBe(2)
    end)
  end)
end)

ldm, line, matches = realLdm, realLine, realMatches
enableTrigger, disableTrigger, deleteLine = realEnable, realDisable, realDelete
if not ok then error(err, 0) end
