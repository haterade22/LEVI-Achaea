--[[mudlet
type: script
name: Tutorial Duel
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

-- The tutorial's lessons, chapter 4: one against one, shown on the Magi. Form and markup: 037_Tutorial.lua. After a
-- change run `python tools/tutorial_pages.py`. What each route casts is levi_scripts/mage/004_Magi_Offense.lua; what is
-- proven and what is not, .claude/classes/magi.md.

local function isMagi()
  return gmcp.Char.Status.class == "Magi"
end

ataxiaTutorial.addChapter({
  key = "duel",
  title = "Single combat, with the Magi",
  blurb = "targeting, one key one spell, five routes, the kill, staying alive, reading the fight afterwards",
  lessons = {
    {
      id = "duel.how",
      title = "One press, one spell",
      text = {
        "The package does not fight a player for you. You press a route key each time you can act, and it picks the spell: "
          .. "from what the target has now, from your resonance, and from the route of that key. The next press can pick "
          .. "another spell, because the target cured something.",
        "Press when your equilibrium comes back. In the last 0.8 seconds a press already counts: it queues the round, and "
          .. "the server casts it at the first moment. A press before that does nothing, so a steady rhythm is better than "
          .. "a storm of keys.",
        "The route is what you decide. You can change it in the middle of a fight; nothing is lost, because the choice comes "
          .. "from the target and not from a list of steps.",
        "Every round puts the staff and the shield in your hands first (Start here, page 3). It says so when you have no "
          .. "target or are in aeon. For every other press that did nothing, {why} has the reason.",
      },
      check = {
        { "you are a Magi now (other classes: same keys, other routes)", isMagi },
      },
    },
    {
      id = "duel.before",
      title = "Before the fight",
      text = {
        "Set the target by name. The package forgets what it believed about the last one, and starts to follow this one: "
          .. "each affliction you give, each cure it sees, the shield, the limbs.",
        "When you meet again and that record is old, say the name twice within 3 seconds: that is a reset. It asks twice "
          .. "before it lets you attack an ally, too.",
      },
      steps = {
        { "defswitch <profile>", "your profile for fights, and {defup <profile>} puts it up" },
        { "parryy auto", "parry by the enemy's class, if you changed the mode since the login" },
        { "t <name>", "the target" },
        { "whois <name>", "class, city, level and your notes" },
        { "mm vibes", "put the package's eight vibrations for a fight on your list" },
        { "evibe", "embed the list in this room, one after the other. Only where you will fight" },
      },
      cmds = {
        { "raffs", "forget every affliction of the target" },
        { "vibe <name>", "put one vibration on your list, or take it off" },
      },
    },
    {
      id = "duel.resonance",
      title = "What a Magi builds",
      text = {
        "Each spell raises your RESONANCE with one or two of the four planes: earth, air, fire, water, from 0 to 3. At each "
          .. "level the plane does something to the target by itself, and the strong spells need two levels or three. So a "
          .. "Magi's fight is: cheap spells that build, then the strong one that the levels pay for.",
        "The routes differ in the planes they build and in the kill at the end:",
        "{xx} FIRE burns the target and slays it when it is low. {zz} SALVE gives more for the salve than one salve balance "
          .. "can cure. {vv} GLACIATE takes their salve with a calcified torso and freezes them while it is gone. {ww} "
          .. "WATER freezes the target for one very big hit after a lock. {cc} LOCK goes for afflictions that stop the "
          .. "cures. {xx}, {vv} and {cc} follow Pharaus, one of the best Magi in the game.",
      },
      cmds = {
        { "mm", "route, resonance, burns, and what the target has" },
        { "mm echo <on|off>", "one short line for each cast and each resonance hit" },
      },
    },
    {
      id = "duel.fire",
      title = "The fire route: xx",
      text = {
        "Start with this one. It has the simplest plan and it works in a duel and in a group.",
        "1. {!cast magma} makes the target scalded for 20 seconds. Salves take longer for it now.",
        "2. {!cast bombard} and {!cast shalestorm} break limbs, a {!staffcast scintilla} and {!cast dehydrate} start the "
          .. "burns, and {!cast firelash} adds one burn and one fire. The burns count up to 5.",
        "3. At two burns and fire 2: {!cast conflagrate}. That is the mark. Before it, fire 3 waits for the mark only "
          .. "while your efreeti sets them alight; else {!emanation fire} gives two burns at once. After it, emanation "
          .. "fire and firelash keep them up. With no efreeti seen, {xx} reminds you once to summon one.",
        "4. A conflagrated target at 40% health or less by an assess under 2 seconds old (under 35% by one under 8), "
          .. "without a shield: {!cast destroy}. That kills at once.",
        "A target that cures burns before broken limbs gets the second path: mudslide, firelash, {!emanation earth}, "
          .. "then the conflagration. {mm} says which path.",
        "On the way it takes what is offered: a full plane becomes an {!emanation}, a target at 25% or less gets a "
          .. "{!stormhammer}.",
        "A shield gets a meteorite, which grows your planes and lands 4 seconds later. When a kill waits behind the shield, it "
          .. "is {!cast erode}, which breaks it at once.",
      },
      cmds = {
        { "xx", "one round of the fire route" },
        { "mm fire", "choose the route without a cast" },
      },
    },
    {
      id = "duel.water",
      title = "The water route: ww",
      text = {
        "This is a rotation that a top Magi published. It ends in one hit that a target with full health may not survive.",
        "1. Magma, dehydrate, dehydrate, fulminate: water is 2 and earth is 1 now.",
        "2. {!cast mudslide}: paralysis, slickness, anorexia and prone together. With paralysis no tree, with slickness no "
          .. "salve, with anorexia no food. For a moment they can only focus.",
        "3. In that moment {!emanation water}, then {!cast freeze} until the target is frozen, then {!cast glaciate}.",
        "{mm} shows the step that comes next and if the lock of number 2 holds. If the target cures out, the route goes back "
          .. "to the step that is open; you only go on pressing.",
        "By default it casts glaciate on every frozen target. If yours survives it, tell the route to lay hypothermia first "
          .. "above a health line.",
      },
      cmds = {
        { "ww", "one round of the water route" },
        { "mm glaciate <n>", "glaciate only at this health percentage or less; above it, hypothermia first" },
        { "mm glaciate off", "always hypothermia first" },
        { "mm overload <on|off>", "only when you learned Overload: a vibration gives the missing piece of the lock" },
      },
    },
    {
      id = "duel.pressure",
      title = "The other three: zz, vv and cc",
      text = {
        "{zz} SALVE builds earth. Broken limbs, cracked ribs, burns and a calcified torso are all cured by salves, and there "
          .. "is one salve balance. Use it against a target that cures the fire route too well, or when your group already "
          .. "has enough fire. It finishes with a stormhammer at 25%. It does not conflagrate, so for {!cast destroy} go to "
          .. "{xx}.",
        "{vv} GLACIATE: magma, bombard, shalestorm, mudslide, firelash, then {!emanation earth}. It calcifies the torso, "
          .. "and the cure of that takes their salve. In that moment {!cast freeze} until frozen, hypothermia, glaciate. "
          .. "A target that does not cure the torso takes more torso damage: then it bombards to earth 3 and emanates "
          .. "earth again, which slays at serious torso damage.",
        "{cc} LOCK gets asthma first, then slickness and anorexia with one mudslide, then mental afflictions, then the "
          .. "freeze and glaciate. A Magi has no sure way to give impatience, so a good opponent can often focus out of it.",
      },
      cmds = {
        { "zz", "one round of the salve route" },
        { "vv", "one round of the glaciate route" },
        { "cc", "one round of the lock route" },
        { "tr", "{!cast transfix}: the target cannot act. A blind one only gets its sight back, so cast again" },
        { "stc", "the fast staffcast, when a little damage is all you need" },
      },
    },
    {
      id = "duel.kill",
      title = "The kill needs a number",
      text = {
        "Destroy waits for 40% (35% when the number is older than 2 seconds) and stormhammer for 25%. So the package must know the target's health. The game tells it only "
          .. "when you ASSESS, and without the trait Health Inspector an assess costs balance.",
        "With the trait, each round ends with an assess by itself and you do nothing. Without it, the package does not "
          .. "assess for you: look at the target, and when it is bruised type {assess} once. A number is good for 8 seconds. "
          .. "In a group it also takes the numbers that your friends call.",
        "The finisher must see no shield. With a kill ready the strip is {!cast erode}, and your next press is the finisher.",
      },
      steps = {
        { "traits", "the package reads your traits, so it knows if you have Health Inspector" },
      },
      cmds = {
        { "assess", "the target's health, once" },
        { "srr", "stormhammer now, whatever the number" },
      },
      check = {
        { "the package knows your traits", function() return ataxia_traitsKnown() == true end },
        { "you have Health Inspector", function() return ataxia_hasTrait("Health Inspector") == true end },
      },
    },
    {
      id = "duel.alive",
      title = "Staying alive",
      text = {
        "Curing is the game's work, and the package changes its order by the class that hits you and by the lock that comes "
          .. "near. When you are close to a lock, it uses your class cure by itself: {!cast bloodboil}. It takes the "
          .. "equilibrium before the next round does.",
        "The rest is yours, and it decides more fights than the attack:",
        "* A reflection takes one attack for you: {!cast reflection at me}. Cast it when you see the big hit come, and do "
          .. "not attack then: your own attack ends it.",
        "* {ep} is EPITOMISE (the skill Avoidance): for 9 seconds many weapon attacks miss. You can use it every 50 seconds.",
        "* Mana: against a class that kills by mana, {hh}.",
        "* Leave. {sd} with wings, or the door. A fight that you leave is one that you can win later.",
      },
      cmds = {
        { "ep", "EPITOMISE. If you are paralysed it waits 4 seconds for the cure" },
        { "hh", "sip mana first, or health first" },
        { "slc", "your own limbs: which one is near a break" },
        { "sd", "up and away" },
      },
    },
    {
      id = "duel.after",
      title = "After the fight",
      text = {
        "Read it. The package records every fight against a player into a file in your profile folder, and the decision log "
          .. "keeps why each round was what it was.",
        "Ask two questions. Where did my rounds go? {why 20} shows the last twenty, one line each. And what stopped the plan: "
          .. "a shield, a cure, or a moment in which I did not press? {why pvp} shows ten of them with all that each passed over.",
        "How far you can trust the Magi part, honestly: the spells, the cures and the timings come from the game's own texts "
          .. "and from many fights of good Magi. In a group it has kills. In a duel it has few fights of its own, so "
          .. "practise in an arena first.",
      },
      cmds = {
        { "why <n>", "the last n choices and their reasons" },
        { "why pvp", "only the rounds of your route keys, in full" },
        { "fightlog", "where the files are, and if it records now" },
        { "fightlog on", "record by hand; {fightlog off} saves" },
      },
    },
  },
})
