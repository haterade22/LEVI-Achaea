--- test_denizen_gags_wrap.lua -- the gags 002, 005 and 006 in denizen_attacks_misc_lines must match their long
--- lines as the server delivers them: wrapped at 119 to 124 columns (v4.7.609).
--
-- Before v4.7.609, 23 of their patterns were the exact whole line (type 3) or a regex anchored at both ends
-- (type 1, `^...$`) of a text longer than one row, so they never matched. 005 and 006 also count each
-- match as a denizen hit (bashStats.mobhits), so these hits were not counted. Each pattern is now an early
-- phrase of the first row. 010 had the same fault: test_denizen_cleanup2_wrap.lua (v4.7.608).
--
-- The lines are modelled on the OLD full patterns of these files (git show v4.7.608:<file>). The regex
-- lines use a denizen name and pronoun in place of `(.+)` and `\w+`. No capture of them is in kb/raw.

local TL = dofile("src_new/tests/trigger_lib.lua")
local D = "src_new/triggers/levi_ataxia/for_levi/leviticus/denizen_attacks_misc_lines/"

local CASES = {
  ["002_Denizen_Clean-up.lua"] = {
    "Torn scabs around her eyelids leak blood as a blind woman furrows her brow in rage, breathing heavily between bared teeth.",
    "Stroking guardedly at her wings, a maniacal atavian glowers with rage, spitting upon the ground below her hovering feet.",
    "A shady dealer quickly removes a small packet, shoving the contents up his nose. Breathing deeply, he opens his eye and stares at you, livid with heightened energy and anger.",
    "Lifeless hands release the hilt of a heavy axe as a dwarven patient drops to the ground, falling beside his clanking weapon.",
    "The sadistic grin painted upon this jester's face droops slightly as he frowns and falls to his feet, quivering in pain.",
    "Raising a blow dart to his mouth, a Qurnok warrior exhales a blast of air which quickly sends two darts into your chest.",
    "Unable to maintain cohesion, a grotesquely mutated aberration's mutated and warped flesh sloughs off from its bones as it collapses to the ground in a twisted heap.",
    "In an attempt to thwart its attackers, a subtle snatcher swims downward and kicks up a cloud of sand, making it impossible to see through the murky waters.",
    "The deadly arachnid releases an annoyed, unearthly screech as the ocelli mounted atop its head shiver bristly in agitation.",
    "Lifting its head and letting loose one final howl, a plated fernbeast's feet collapse beneath it as it falls to the ground in a motionless heap.",
  },
  ["005_Mobs_Misc_(wont_track).lua"] = {
    "Placing a hand upon each of your shoulders, a burly troll dweller shakes you furiously, sending you flailing backwards.",
    "Cackling evilly, a blood-spattered jester incants a brief charm spell, when suddenly numerous scathing blisters break out upon your skin.",
    "An axe-wielding dwarven patient brings the sharp point of his weapon down upon your skull, causing your vision to blur as your eyes water.",
    "Raising his sword high above his head, a cyclops guard lets out a roar of impotent rage before bringing the blade down in a misjudged swing just short of your neck.",
    "Screams and cries rise all around you and you are drawn into their suffering as you feel the life being sucked from within you.",
    "A flesh-eating slug lets out a high-pitched shriek and begins to boil madly. He releases noxious fumes, causing you to gag and vomit uncontrollably.",
    "Commander Kalesh roars, enraged, and charges headlong at you, his considerable bulk giving him enough momentum to send you sprawling to the floor.",
    "A sudden, excruciating pain overcomes your body as a pair of glowing, red eyes stares intently at you from within a thick hood.",
    "With eyes closed, Malvoc, the Unholy chants dark prayers as he gestures through the air, and with a sudden motion he flings his eyes open.",
  },
  ["006_Mobs_Misc_(wont_track)_2.lua"] = {
    "A massive outstretched arm comes crashing towards you as a shambling zombie slams it into you, snapping your bones with a crunching sound.",
    "A fairy Lady of Sidhe crafts a globe of flame within her palm and throws it at you. As it explodes on you, serpentine ropes of fire snake from it, wrapping around you tightly.",
    "A fairy Knight of Sidhe whirls his weapon expertly, almost slicing you in half before impaling you upon its razor-sharp edge.",
    "The ground swirls around you as Gwyllion, the Swamp Crone calls upon the sprites of the bog. Thick muddy arms wrap around you, crushing you tightly.",
    "A cunning black wolf springs at you with his claws spread, his body slams into you and sends you crashing to the ground in a flurry of fur and flashing fangs.",
  },
}

for file, lines in pairs(CASES) do
  describe("gag " .. file .. " matches its long lines on their first row", function()
    local pats = TL.patterns(D .. file)

    it("reads the trigger's patterns", function()
      expect(#pats > 10).toBeTrue()
    end)

    for i, line in ipairs(lines) do
      it("line " .. i .. " fires at 100, 119 and 124 columns", function()
        for _, w in ipairs({ 100, 119, 124 }) do
          local row1 = TL.wrap(line, w)[1]
          expect(TL.anyMatches(pats, row1)).toBeTrue()
        end
      end)
    end
  end)
end

-- A player's death, not a denizen's: 002 had a dead pattern for it, removed in v4.7.609 so that the gag
-- does not hide a groupmate's or an enemy's death while the basher runs.
-- Real line: kb/raw/logs/ours/2026-11-06_120238_Aegoth.log:1521.
describe("gag 002 does not hide a player's death", function()
  it("the lightning death line does not fire 002 at 100, 119 and 124 columns", function()
    local pats = TL.patterns(D .. "002_Denizen_Clean-up.lua")
    local line = "The lightning arcs about his body, bursting his heart and roasting his own organs inside his body as he quickly perishes."
    for _, w in ipairs({ 100, 119, 124 }) do
      for _, row in ipairs(TL.wrap(line, w)) do
        expect(TL.anyMatches(pats, row)).toBeFalse()
      end
    end
  end)
end)
