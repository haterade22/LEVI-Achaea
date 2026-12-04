--- test_denizen_cleanup2_wrap.lua -- the gag "Denizen Clean-up 2" must match the elemental and Balorr lines
--- as the server delivers them: wrapped at 119 to 124 columns (v4.7.608).
--
-- Before v4.7.608, 9 of its patterns were type 3 (the EXACT WHOLE LINE) of a text longer than one
-- row, so they never matched. Four also had two words joined ("yourface", "andsmoke", "andmagma",
-- "withinreach"), copied from a wrapped paste. Each is now type 2 with an early phrase of row 1.
--
-- The lines below are modelled on the OLD full patterns of 010_Denizen_Clean-up_2.lua, with the joined
-- words split. No capture of them is in kb/raw (searched 2026-12-04).

local TL = dofile("src_new/tests/trigger_lib.lua")
local FILE = "src_new/triggers/levi_ataxia/for_levi/leviticus/denizen_attacks_misc_lines/010_Denizen_Clean-up_2.lua"

local LINES = {
  "Pain and confusion consumes you as Balorr, Chieftain of the Fomori opens his eye, his focused stare making your mind reel.",
  "The torso of a greater water elemental bursts open to reveal several vicious piranhas, flying at you with jaws open to bite and tear with vicious abandon.",
  "A greater earth elemental extends one arm towards you as a mass of writhing vines surge forward, slicing into you with thorns dripping with violet toxins.",
  "A greater earth elemental breaks a large chunk away from its rocky form and hurls it at you, the projectile connecting with stunning force.",
  "As a greater earth elemental wraps a massive hand around your torso and squeezes you tightly, you feel it draining away your will to live.",
  "As a lesser fire elemental flares brightly, the area is blanketed with a thick cloud of ash and smoke, making it hard to breathe and causing your eyes to water.",
  "Maw agape, a lesser fire elemental lets out a fierce roar, sending a scorching gout of fire and magma to sear your flesh.",
  "A greater fire elemental flares brightly as it emits a pulse of flame, scorching everything within reach.",
  "A greater fire elemental reaches up and removes its mask, the pure brightness and heat causing your face to burn and your vision to fade.",
}

describe("Denizen Clean-up 2 matches the long denizen lines on their first row", function()
  local pats = TL.patterns(FILE)

  it("reads the trigger's patterns", function()
    expect(#pats > 20).toBeTrue()
  end)

  for i, line in ipairs(LINES) do
    it("line " .. i .. " fires at 100, 119 and 124 columns", function()
      for _, w in ipairs({ 100, 119, 124 }) do
        local row1 = TL.wrap(line, w)[1]
        expect(TL.anyMatches(pats, row1)).toBeTrue()
      end
    end)
  end

  it("the mask line no longer needs the joined word 'yourface'", function()
    for _, p in ipairs(pats) do
      expect(p.pat:find("yourface", 1, true)).toBeNil()
    end
  end)
end)
