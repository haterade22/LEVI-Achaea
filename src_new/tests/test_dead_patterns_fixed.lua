--- test_dead_patterns_fixed.lua -- four triggers whose pattern held regex text in a plain-text type
--- (tools/check_wrap.py REGEX_AS_TEXT) and never matched, and three dead duplicates that were removed.
--
-- Each real line is fed through the pattern that the trigger FILE holds (trigger_lib reads the YAML header),
-- the way Mudlet does, so the old pattern fails here. Sources of the lines:
--   haemophilia  the trigger was deleted: its line proves bleeding, not the affliction (test below)
--   firestorm    kb/raw/logs/ours/2026-12-01_091132_Aegoth.log:1614
--   portal, performing: NO captured line; the trigger's own text (performing: the user's log, 2026-08-03,
--                 quoted in 006_Already_Performing.lua, "You are already performing, wordsmith.")

local TL = dofile("src_new/tests/trigger_lib.lua")
local DIR = "src_new/triggers/levi_ataxia/for_levi/leviticus/"

local function pats(rel) return TL.patterns(DIR .. rel) end

local function readFile(rel)
  local f = assert(io.open(DIR .. rel)); local s = f:read("*a"); f:close(); return s
end

describe("dead patterns fixed", function()
  it("143 Haemophilia Confirmed is gone: the feed line proves bleeding of 100+, not haemophilia", function()
    -- AGONY (kb/classes/infernal.md, Agony): the blade feeds when the victim bleeds 100 or more.
    -- kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:4483 shows the line on a blow that gave anorexia.
    expect(io.open(DIR .. "143_Haemophilia_Confirmed.lua") == nil).toBeTrue()
  end)

  it("006 DW Portal: the warning line matches", function()
    local line = "The vague outline of a doorway begins to coalesce in the air before you."
    expect(TL.anyMatches(pats("illusions/006_DW_Portal.lua"), line)).toBeTrue()
  end)

  it("006 Already Performing: the refusal matches", function()
    local line = "You are already performing, wordsmith."
    expect(TL.anyMatches(pats("performance_tracking/006_Already_Performing.lua"), line)).toBeTrue()
  end)

  it("025 Burns Tracking: the firestorm self-damage line is left to 004 (exact line), not matched twice", function()
    local line = "The firestorm roars all about you, searing your flesh."
    expect(TL.anyMatches(pats("general/004_Firestorm_tick.lua"), line)).toBeTrue()
    expect(TL.anyMatches(pats("general/025_Burns_Tracking.lua"), line)).toBeFalse()
  end)

  it("no pattern of the six remaining files carries regex text in a plain-text type", function()
    local files = {
      "general/025_Burns_Tracking.lua", "illusions/006_DW_Portal.lua",
      "performance_tracking/006_Already_Performing.lua", "illusions/008_Green_Inhitbit.lua",
      "mnemosyne/080_Spirit_Rend_Confirmed.lua", "denizen_attacks_misc_lines/002_Denizen_Clean-up.lua",
    }
    for _, rel in ipairs(files) do
      for _, p in ipairs(pats(rel)) do
        if p.type ~= 1 then
          local t = p.pat
          local bad = t:sub(1, 1) == "^" or t:sub(-1) == "$" or t:find("\\", 1, true) ~= nil
            or t:find("(?", 1, true) ~= nil or t:find(".+", 1, true) ~= nil or t:find(".*", 1, true) ~= nil
            or t:find("%([^()]*|[^()]*%)") ~= nil
          expect(bad and (rel .. ": " .. p.pat) or false).toBe(false)
        end
      end
    end
  end)

  it("080 Spirit Rend: the opening fragment of the captured line matches (plain text, begin of line)", function()
    local line = "You violently propel your kai energy at a haskrovska vine, enfeebling him."
    local ps = pats("mnemosyne/080_Spirit_Rend_Confirmed.lua")
    expect(TL.matches(ps[1].pat, ps[1].type, line)).toBeTrue()
  end)

  it("008 Green Inhibit and 002 Denizen Clean-up keep the regex that fits the line", function()
    -- No captured line: both are modelled on the wording of the patterns themselves.
    local l = "You spit a thick gob of slime at the Bob, coating him and inhibiting his ability to heal."
    local m = TL.captures(pats("illusions/008_Green_Inhitbit.lua"), l)
    expect(m ~= nil).toBeTrue()
    expect(m[2]).toBe("the Bob")
    local d = "A guard clutches his sides and howls in pain."
    expect(TL.anyMatches(pats("denizen_attacks_misc_lines/002_Denizen_Clean-up.lua"), d)).toBeTrue()
  end)
end)
