--- test_denizen_gags.lua -- the denizen gags (denizen_attacks_misc_lines 002, 005, 006, 010) and the scald
--- trigger (unknown_checks/005) match a hit on US, and not the same attack on a groupmate (v4.7.611).
--
-- The game sends each line WHOLE: we send CONFIG SCREENWIDTH 0 at every login since v4.7.441
-- (.claude/projects/defense/README.md, "THE GAME NO LONGER SPLITS LINES"). v4.7.608 and v4.7.609 cut long
-- whole-line patterns to an early phrase, as if the game split them. Where the phrase stops before the
-- victim, it also matched the same attack on a groupmate: the game keeps the opening and names the victim
-- later in the line ("A daemonic hyena lets loose a wooping cackle as it lunges at you, sinking its teeth
-- into your flesh." / "... as she lunges at Sjeng, sinking her fangs into his flesh.",
-- kb/raw/logs/ours/2026-11-08_150356_Proficy.log:84 and kb/raw/logs/ours/2026-11-23_083421_Xylarys.log:1076).
-- 005 then counted the groupmate's hit as ours, and the scald trigger sent `cq all` + DIAGNOSE for it.
-- v4.7.611 puts the whole line back (type 3) for those patterns.
--
-- The lines are modelled on the old whole-line patterns of these files (git show v4.7.607:<file>), with the
-- four joined words of a wrapped paste split ("yourface", "andsmoke", "andmagma", "withinreach"). The ash
-- cloud line is real: kb/raw/live/fire_elemental_hit_2026-12-01.txt:3. Each `other` line is modelled on the
-- hyena pair above: the victim "you" becomes the groupmate Sjeng.

local TL = dofile("src_new/tests/trigger_lib.lua")
local D = "src_new/triggers/levi_ataxia/for_levi/leviticus/denizen_attacks_misc_lines/"
local SCALD = "src_new/triggers/levi_ataxia/for_levi/leviticus/unknown_checks/005_FIRE_SCALD.lua"

local CASES = {
  ["002_Denizen_Clean-up.lua"] = {
    { line = "Torn scabs around her eyelids leak blood as a blind woman furrows her brow in rage, breathing heavily between bared teeth." },
    { line = "Stroking guardedly at her wings, a maniacal atavian glowers with rage, spitting upon the ground below her hovering feet." },
    { line = "A shady dealer quickly removes a small packet, shoving the contents up his nose. Breathing deeply, he opens his eye and stares at you, livid with heightened energy and anger.",
      other = "A shady dealer quickly removes a small packet, shoving the contents up his nose. Breathing deeply, he opens his eye and stares at Sjeng, livid with heightened energy and anger." },
    { line = "Lifeless hands release the hilt of a heavy axe as a dwarven patient drops to the ground, falling beside his clanking weapon." },
    { line = "The sadistic grin painted upon this jester's face droops slightly as he frowns and falls to his feet, quivering in pain." },
    { line = "Raising a blow dart to his mouth, a Qurnok warrior exhales a blast of air which quickly sends two darts into your chest.",
      other = "Raising a blow dart to his mouth, a Qurnok warrior exhales a blast of air which quickly sends two darts into Sjeng's chest." },
    { line = "Unable to maintain cohesion, a grotesquely mutated aberration's mutated and warped flesh sloughs off from its bones as it collapses to the ground in a twisted heap." },
    { line = "In an attempt to thwart its attackers, a subtle snatcher swims downward and kicks up a cloud of sand, making it impossible to see through the murky waters." },
    { line = "The deadly arachnid releases an annoyed, unearthly screech as the ocelli mounted atop its head shiver bristly in agitation." },
    { line = "Lifting its head and letting loose one final howl, a plated fernbeast's feet collapse beneath it as it falls to the ground in a motionless heap." },
  },
  ["005_Mobs_Misc_(wont_track).lua"] = {
    { line = "Placing a hand upon each of your shoulders, a burly troll dweller shakes you furiously, sending you flailing backwards." },
    { line = "Cackling evilly, a blood-spattered jester incants a brief charm spell, when suddenly numerous scathing blisters break out upon your skin.",
      other = "Cackling evilly, a blood-spattered jester incants a brief charm spell, when suddenly numerous scathing blisters break out upon Sjeng's skin." },
    { line = "An axe-wielding dwarven patient brings the sharp point of his weapon down upon your skull, causing your vision to blur as your eyes water." },
    { line = "Raising his sword high above his head, a cyclops guard lets out a roar of impotent rage before bringing the blade down in a misjudged swing just short of your neck.",
      other = "Raising his sword high above his head, a cyclops guard lets out a roar of impotent rage before bringing the blade down in a misjudged swing just short of Sjeng's neck." },
    { line = "Screams and cries rise all around you and you are drawn into their suffering as you feel the life being sucked from within you." },
    { line = "A flesh-eating slug lets out a high-pitched shriek and begins to boil madly. He releases noxious fumes, causing you to gag and vomit uncontrollably.",
      other = "A flesh-eating slug lets out a high-pitched shriek and begins to boil madly. He releases noxious fumes, causing Sjeng to gag and vomit uncontrollably." },
    { line = "Commander Kalesh roars, enraged, and charges headlong at you, his considerable bulk giving him enough momentum to send you sprawling to the floor." },
    { line = "A sudden, excruciating pain overcomes your body as a pair of glowing, red eyes stares intently at you from within a thick hood." },
    { line = "With eyes closed, Malvoc, the Unholy chants dark prayers as he gestures through the air, and with a sudden motion he flings his eyes open." },
  },
  ["006_Mobs_Misc_(wont_track)_2.lua"] = {
    { line = "A massive outstretched arm comes crashing towards you as a shambling zombie slams it into you, snapping your bones with a crunching sound." },
    { line = "A fairy Lady of Sidhe crafts a globe of flame within her palm and throws it at you. As it explodes on you, serpentine ropes of fire snake from it, wrapping around you tightly." },
    { line = "A fairy Knight of Sidhe whirls his weapon expertly, almost slicing you in half before impaling you upon its razor-sharp edge." },
    { line = "The ground swirls around you as Gwyllion, the Swamp Crone calls upon the sprites of the bog. Thick muddy arms wrap around you, crushing you tightly." },
    { line = "A cunning black wolf springs at you with his claws spread, his body slams into you and sends you crashing to the ground in a flurry of fur and flashing fangs." },
  },
  ["010_Denizen_Clean-up_2.lua"] = {
    { line = "Pain and confusion consumes you as Balorr, Chieftain of the Fomori opens his eye, his focused stare making your mind reel." },
    { line = "The torso of a greater water elemental bursts open to reveal several vicious piranhas, flying at you with jaws open to bite and tear with vicious abandon.",
      other = "The torso of a greater water elemental bursts open to reveal several vicious piranhas, flying at Sjeng with jaws open to bite and tear with vicious abandon." },
    { line = "A greater earth elemental extends one arm towards you as a mass of writhing vines surge forward, slicing into you with thorns dripping with violet toxins." },
    { line = "A greater earth elemental breaks a large chunk away from its rocky form and hurls it at you, the projectile connecting with stunning force." },
    { line = "As a greater earth elemental wraps a massive hand around your torso and squeezes you tightly, you feel it draining away your will to live." },
    { line = "As a lesser fire elemental flares brightly, the area is blanketed with a thick cloud of ash and smoke, making it hard to breathe and causing your eyes to water.",
      other = "As a lesser fire elemental flares brightly, the area is blanketed with a thick cloud of ash and smoke, making it hard to breathe and causing Sjeng's eyes to water." },
    { line = "Maw agape, a lesser fire elemental lets out a fierce roar, sending a scorching gout of fire and magma to sear your flesh.",
      other = "Maw agape, a lesser fire elemental lets out a fierce roar, sending a scorching gout of fire and magma to sear Sjeng's flesh." },
    { line = "A greater fire elemental flares brightly as it emits a pulse of flame, scorching everything within reach." },
    { line = "A greater fire elemental reaches up and removes its mask, the pure brightness and heat causing your face to burn and your vision to fade.",
      other = "A greater fire elemental reaches up and removes its mask, the pure brightness and heat causing Sjeng's face to burn and his vision to fade." },
  },
}

for file, cases in pairs(CASES) do
  describe("gag " .. file, function()
    local pats = TL.patterns(D .. file)

    it("reads the trigger's patterns", function()
      expect(#pats > 10).toBeTrue()
    end)

    for i, c in ipairs(cases) do
      it("line " .. i .. ": the whole line fires (screen width 0)", function()
        expect(TL.anyMatches(pats, c.line)).toBeTrue()
      end)
      if c.other then
        it("line " .. i .. ": the same attack on a groupmate does not fire", function()
          expect(TL.anyMatches(pats, c.other)).toBeFalse()
        end)
      end
    end
  end)
end

describe("the scald trigger (unknown_checks/005) sends cq all + DIAGNOSE only for a scald on us", function()
  local pats = TL.patterns(SCALD)
  local mask
  for _, c in ipairs(CASES["010_Denizen_Clean-up_2.lua"]) do
    if c.line:find("removes its mask", 1, true) then mask = c end
  end
  assert(mask and mask.other, "the mask case is missing from CASES")

  it("our scald fires", function()
    expect(TL.anyMatches(pats, mask.line)).toBeTrue()
  end)

  it("a groupmate's scald does not fire", function()
    expect(TL.anyMatches(pats, mask.other)).toBeFalse()
  end)
end)

-- A player's death, not a denizen's: 002 had a pattern for it, removed in v4.7.609 so that the gag does not
-- hide a groupmate's or an enemy's death while the basher runs.
-- Real line: kb/raw/logs/ours/2026-11-06_120238_Aegoth.log:1521.
describe("gag 002 does not hide a player's death", function()
  it("the lightning death line does not fire 002", function()
    local pats = TL.patterns(D .. "002_Denizen_Clean-up.lua")
    expect(TL.anyMatches(pats, "The lightning arcs about his body, bursting his heart and roasting his own organs inside his body as he quickly perishes.")).toBeFalse()
  end)
end)

-- v4.7.613: the roar line was copied from a wrapped paste as "andmagma". "and magma" is the probable text (the
-- other three joined words have support), but no capture of this line exists, so the pattern accepts both.
describe("gag 010 matches the lesser fire elemental's roar with either spelling", function()
  local pats = TL.patterns(D .. "010_Denizen_Clean-up_2.lua")
  it("'and magma' fires", function()
    expect(TL.anyMatches(pats, "Maw agape, a lesser fire elemental lets out a fierce roar, sending a scorching gout of fire and magma to sear your flesh.")).toBeTrue()
  end)
  it("'andmagma' fires", function()
    expect(TL.anyMatches(pats, "Maw agape, a lesser fire elemental lets out a fierce roar, sending a scorching gout of fire andmagma to sear your flesh.")).toBeTrue()
  end)
  -- Modelled on the line above, with the groupmate Sjeng as the victim.
  it("a groupmate's roar does not fire", function()
    expect(TL.anyMatches(pats, "Maw agape, a lesser fire elemental lets out a fierce roar, sending a scorching gout of fire and magma to sear Sjeng's flesh.")).toBeFalse()
  end)
end)

-- "Sharp gusts of wind" is our own Windlash damage on a denizen (a "Damage dealt" line follows it). Windlash
-- targets denizens only (kb/classes/battlerage.md, Windlash), so the line is never about a player or us, and the
-- opening words are enough. Checked in v4.7.613; no change.
-- Real lines: kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt:2934,
-- kb/raw/live/firestorm_elemental_deaths_2026-12-03.txt:670.
describe("gag 002 hides our Windlash gusts on a denizen", function()
  local pats = TL.patterns(D .. "002_Denizen_Clean-up.lua")
  it("the captured lines fire", function()
    expect(TL.anyMatches(pats, "Sharp gusts of wind whip across an acolyte of Life's exposed flesh.")).toBeTrue()
    expect(TL.anyMatches(pats, "Sharp gusts of wind whip across an unbound firestorm elemental's exposed flesh.")).toBeTrue()
  end)
end)
