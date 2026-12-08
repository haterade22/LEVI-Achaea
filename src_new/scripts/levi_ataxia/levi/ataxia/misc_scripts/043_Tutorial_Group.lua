--[[mudlet
type: script
name: Tutorial Group
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Misc Scripts
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- The tutorial's lessons, chapter 5: group fights, shown on the Magi. Form and markup: 037_Tutorial.lua. After a
-- change run `python tools/tutorial_pages.py`.

ataxiaTutorial.addChapter({
  key = "group",
  title = "Group combat, with the Magi",
  blurb = "one target for all, the group round, stormhammer, being the one they hit, a whole fight",
  lessons = {
    {
      id = "group.idea",
      title = "What wins a group fight",
      text = {
        "Five people on one target kill it before its cures matter. Five people on five targets kill nobody. So in a group "
          .. "the package does not look for a clever route: it looks for the SAME target as everybody, for damage, and for "
          .. "the moment when the target is low.",
        "Your part is three things: be on the leader's target within a second, press at every equilibrium, and do not be the "
          .. "first of your side who dies.",
      },
    },
    {
      id = "group.setup",
      title = "Before you go",
      text = {
        "The target travels through the party channel. The package reads the calls of ONE person, your leader, in the form "
          .. "\"Target: Name\", and changes your target by itself. When you change it yourself, it calls that to the party "
          .. "in the same form. The leader does this too, with the same package.",
        "It must know who is a friend. It takes your allies, your party and the people who spoke there. When you type the "
          .. "name of one of them as a target, it shouts and does nothing, until you type it again within 3 seconds.",
        "Fill the name database before a fight, so that the cities are right: stormhammer takes its other targets by city.",
      },
      steps = {
        { "pl <name>", "your leader: their calls set your target" },
        { "qwp", "who is online, and the city and class of each, into the name database" },
        { "defup <profile>", "your profile for fights" },
        { "hh", "only against Priests or a Mindnet: sip mana first. The same again: health first" },
        { "autoepi on", "EPITOMISE by itself when two or more hit you and you are at 80% (it starts on)" },
      },
      cmds = {
        { "relay", "call your own target changes to the party: on and off" },
        { "raid on", "raid calls: {raid help} lists them" },
        { "relaylimbs <on|off>", "call each limb that you hit" },
      },
    },
    {
      id = "group.targets",
      title = "Who is next: the kill list",
      text = {
        "When the target dies or leaves, the group loses seconds until somebody decides. A list helps. Put the names in the "
          .. "order in which they should die. When your target is no longer in the room, the package takes the first name "
          .. "on the list that is.",
        "The leader can send the list to the party; everybody else with this package gets it then.",
      },
      steps = {
        { "tgh <name>, <name>, <name>", "the list, first name first" },
        { "tps", "show it" },
      },
      cmds = {
        { "tn", "the next name; {tb} the one before, {tf} the first" },
        { "tpt", "send the list to the party" },
        { "tpe", "make the game's enemy list the same. It clears your old enemies" },
        { "tpr", "empty the list" },
        { "enemy <name>", "one more name on the game's enemy list" },
      },
    },
    {
      id = "group.round",
      title = "Your round: sr",
      text = {
        "{sr} is the group route, one spell for each press, like in a duel. It looks for damage, in this order:",
        "1. A conflagrated target at 40% or less gets {!destroy} (35% when the number is older than 2 seconds).",
        "2. A shield gets a meteorite, or {!cast erode} when the target is at 50% or less. When a friend breaks it first, the "
          .. "package sees that and casts a real spell.",
        "3. At 50% or less it is {!stormhammer}, on your target and two others.",
        "4. A full fire or earth plane becomes an {!emanation}. Else shalestorm, magma and dehydrate, which burn and build.",
        "The health of the target comes from your friends. When one of your party says \"Name: 41% (2351/5612)\", with both "
          .. "numbers, the package uses it for 8 seconds. Ask somebody with the trait Health Inspector to call it like that.",
        "There is one more weapon. When another Magi of your group calls a staffcast (\"Staffcast: Name\"), you cast yours at "
          .. "the same moment, by itself. It is the fastest attack you have, and several at once have killed.",
      },
      cmds = {
        { "sr", "one round of the group route" },
        { "xx", "the fire route also works in a group: it builds toward {!destroy}" },
        { "stc", "a staffcast at the target by hand" },
        { "tr", "{!cast transfix}: the target stays here" },
      },
    },
    {
      id = "group.storm",
      title = "Stormhammer",
      text = {
        "Stormhammer hits up to three people. The first is always your target. The other two are always people in the room "
          .. "who are on your ENEMY LIST in the game: with nobody on it, only your target is hit. So fill it before the fight, "
          .. "with {enemy <name>}, or make a kill list ({tgh <name>, <name>}) and send that to the game with {tpe}.",
        "Which of them it takes is one of three rules. CITY: those of your target's city, as the name book knows it. ALL: "
          .. "whoever is there. PRIORITY: in the order of your kill list.",
        "It is the slowest spell that you have. Against a target over 50% the other spells do more.",
      },
      cmds = {
        { "mm storm", "the next rule: city, all, priority" },
        { "srr", "stormhammer now" },
        { "shre", "stormhammer on the target and two from your enemy list" },
      },
    },
    {
      id = "group.alive",
      title = "When they choose you",
      text = {
        "You see it in one second: two or more people hit you in 3 seconds. From there the package acts:",
        "* At 80% health it uses EPITOMISE, if you have the skill: 9 seconds in which many weapon attacks miss. Spells still "
          .. "hit. It never does this while the basher is on.",
        "* Paralysis is cured first, because a paralysed person cannot leave.",
        "* At 50% you get a red box with the way out, and your party gets one line with the names of those who hit you. That "
          .. "line is for your friends: they see whom to stop.",
        "It does NOT leave for you. That is your choice, and it is nearly always right: at 50% with three on you, two more "
          .. "rounds are the end. A dead Magi gives nothing to the group; one who comes back at full health does.",
      },
      cmds = {
        { "ep", "EPITOMISE now; paralysed, it waits for the cure" },
        { "autoepi <on|off>", "the automatic one" },
        { "sd", "wings: up and away" },
      },
      check = {
        { "you know a pair of wings (else: leave by the door)", function() return ataxia_wings() ~= nil end },
      },
    },
    {
      id = "group.fight",
      title = "One fight from start to end",
      text = {
        "Before: {pl <name>}, {qwp}, {defup <profile>}. Embed vibrations only if you defend a room: {evibe}.",
        "They come in. The leader calls; your target changes by itself and you see the name. Press {sr} at every equilibrium.",
        "The target shields: keep on pressing, the package strips it or waits for a friend who does.",
        "Somebody calls 45%: your next {sr} is the stormhammer. The target drops.",
        "The leader calls the next one. No call? {tn} for the next on the list, and your party hears it.",
        "The red box comes: {sd}, heal, come back. If you are impaled, writhe first; the box says it.",
        "After: {why 20} for your rounds, and the file of {fightlog} for everything.",
      },
      warn = {
        "A knight on your own side can hit you: an ARC without a target also hit us in a fight of ours. Ask your knights to "
          .. "name a target.",
      },
    },
    {
      id = "group.other",
      title = "With another class",
      text = {
        "The keys stay. {sr} is the group route of Alchemist, Apostate, Blademaster, Runewarden (dual blunt, two handed), Infernal (dual cutting), "
          .. "Shaman and Magi. A Serpent and a Monk (Shikudo) have two: {sr} goes for the lock, {srd} for damage. A class or a "
          .. "specialisation without a route does nothing on the key, and {why} says it.",
        "A Serpent has EVADE to leave a room without a follower: the package stands you up first.",
        "A Monk (Tekura) has one group round, on {sr} and {srd} both: KAI ENFEEBLE on a target that lies on the ground, "
          .. "KAI CRIPPLE to keep it there, else the combo of {zz}. A Blademaster's {sr} hamstrings and paralyses, "
          .. "breaks the legs to put the target down, then impales it and bleeds it for BROKENSTAR.",
      },
      cmds = {
        { "evade <direction>", "Serpent: out of the room, alone" },
        { "srd", "Serpent and Monk: the damage route (Tekura: the same round as sr)" },
      },
    },
  },
})
