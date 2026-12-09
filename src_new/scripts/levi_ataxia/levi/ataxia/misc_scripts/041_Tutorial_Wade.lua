--[[mudlet
type: script
name: Tutorial Wade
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

-- The tutorial's lessons, chapter 3: the Mnemosyne. Form and markup: 037_Tutorial.lua. After a change run
-- `python tools/tutorial_pages.py`.

local function swarm()
  local S = ataxia and ataxia.mnemosyne and ataxia.mnemosyne.swarm
  return S and S._cfg and S._cfg() or {}
end

ataxiaTutorial.addChapter({
  key = "wade",
  title = "The Mnemosyne: wading",
  blurb = "the way in, boons, the explorer, crowds, staying alive, leaving",
  lessons = {
    {
      id = "wade.what",
      title = "What the tower is",
      text = {
        "The Mnemosyne is a climb without an end. Each floor, a RIPPLE, is a new square of 4 by 4 rooms with denizens in "
          .. "it. You kill the waves, you choose one gift (a BOON), and you go one ripple deeper. The denizens get higher "
          .. "levels and more speed, and the deeper ripples add effects that work against you (AFFIXES).",
        "You cannot win it. The run ends when your last life is gone or when you leave. How deep you came is the result.",
        "So a run is about two things: boons that keep you alive, and leaving a room before it kills you. The package "
          .. "helps with both. It sweeps the rooms, it advises on boons, and it steps out of a fight that goes wrong.",
        "There is no walk home from a bad room here: the flee line of the basher does not work in the tower. Pages 6 and 7 "
          .. "say what takes its place. Read them before your first run.",
      },
      cmds = {
        { "wade status", "the ripple, lives, rerolls, wave and affixes of your run", game = true },
        { "mnem status", "the same run as the package knows it" },
      },
    },
    {
      id = "wade.prepare",
      title = "Before the first run",
      text = {
        "Hunt with {F3} and {F1} until you know both. The explorer uses the same basher, the same target list and the same "
          .. "shield line. The whole tower is one area with one list, and it fills itself.",
        "The escape settings were written for a character with a lot of health. One of them is a number and not a "
          .. "percentage: 3000 health counts as the last moment. With a maximum of 5000 you would be there all the time. Set it "
          .. "to a third of your maximum, or turn it off and keep the percentage (35%).",
        "A retreat indoors is a LEAP (the Survival skill, or chitin greaves), and outdoors you FLY up and heal there (wings, "
          .. "or a ring of flying). Tell the package what you cannot do: it tumbles or walks then. If you do not, it waits at low "
          .. "health for something that never happens. An icewall behind you needs Bracers of Frost; the package reads that "
          .. "from your artefact list.",
      },
      steps = {
        { "mnem swarm", "every setting in one line" },
        { "mnem swarm panichp <hp>", "a third of your health, or off" },
        { "mnem swarm leap off", "only when you cannot {!leap}" },
        { "mnem swarm fly off", "only when you cannot {!fly}" },
        { "defup hunt", "your hunting defences" },
        { "mnem map on", "the little map of the ripple; drag it where you want it" },
      },
      check = {
        { "the crowd tactics are on", function() return swarm().enabled == true end },
        { "the last-moment number fits your health", function()
          local hp = tonumber(swarm().panicHp) or 0
          local max = tonumber(ataxia.vitals.maxhp) or 0
          return hp == 0 or (max > 0 and hp <= max * 0.45)
        end },
      },
    },
    {
      id = "wade.in",
      title = "The way in",
      text = {
        "You wade at a shattered statue in the sky of Meropis. The mapper does not know that room, so the last part is by "
          .. "hand. You need eagle wings (the word Duanathar).",
        "The wade itself takes 5 seconds, and any action breaks it. Put up your defences first, then keep your hands off "
          .. "the keys until you are under water.",
      },
      warn = {
        "{gowade} does the whole way in one command, but it was made for one character: it changes class for buffs of "
          .. "other classes and flips an artefact coin. Use the steps below, unless you have all of that.",
      },
      steps = {
        { "goto 21722", "with the mapper: Sea Lion Cove, the room with the portal", game = true },
        { "touch portal", "to Rageteeth Beach", game = true },
        { "say duanathar", "your wings lift you onto the clouds", game = true },
        { "west", "the shattered statue" , game = true },
        { "wade mnemosyne", "5 seconds, then the first boon screen. Do nothing in between", game = true },
      },
      check = {
        { "you are in the Mnemosyne now", function() return ataxiaBasher.inMnemosyne == true end },
      },
    },
    {
      id = "wade.boon",
      title = "The boon screen",
      text = {
        "Before each ripple the game offers you some boons. The package reads them, prints what it knows about each, scores "
          .. "them against the ones you hold, and names one. Its taste is defence first: resistances, healing, and escapes "
          .. "come before damage. It does not know your plan, so read the text of the boon as well.",
        "The last word is yours. Two things to look for. A COMBO boon is a part of a stronger one: the line under it says how "
          .. "many parts you hold, which are missing, and what the reward does. Below the options, \"Combo goals\" lists the ones "
          .. "that you have started and that a boon on this screen brings closer. And a boon can carry a price (\"but any "
          .. "stupidity you labour under...\"); the package says so when you are not immune.",
        "A new season of the tower can add boons and change old ones. The offer screen marks such a boon NEW or CHANGED, "
          .. "and {mnem season} lists them, with the old text beside the new one.",
        "A reroll throws the offer away for a new one. You have a few for the whole run: use one when nothing in the offer "
          .. "keeps you alive.",
      },
      steps = {
        { "mnem advise", "the score of the last offer again, with the reasons ({mnem bands}: its order, a trial with the analysis only)" },
        { "boon claim <boon name>", "take one; the beginning of the name is enough. The package notes it and changes its rounds where the boon asks for it" },
      },
      cmds = {
        { "boon reroll", "a new offer", game = true },
        { "boon claimed", "the game's list of what you hold; the package corrects its own with it", game = true },
        { "mnem boons", "what you hold in this run" },
        { "mnem goals", "the combos you have started: what is still to get, and what each reward does" },
        { "mnem combos", "which boons open which others, and how far you are" },
        { "mnem boondb <word>", "every boon that the package knows with this word in it" },
        { "mnem season", "the tower's season: the boons that are new or changed in it" },
        { "mnem capepick", "with a death cape: its pick is claimed 60 s before the cape's stack runs out; on, off, and when" },
      },
    },
    {
      id = "wade.explore",
      title = "The explorer",
      text = {
        "{mnem explore on} sweeps the ripple. It turns on the basher by hand mode, waits until the room is clear, walks to "
          .. "the next room that you have not seen, and goes on until the wave is done. At the boon screen it stops and "
          .. "waits for you. After your claim, the game says GO! and the sweep goes on by itself.",
        "It looks into a new room before it steps in, and it goes around a room that kills (lava). You can walk between its "
          .. "steps, or click a room on the little map; it takes over from where you are.",
        "On the little map, the doors of the room you stand in are marked: SAFE (cyan) is the room an escape would run to "
          .. "now, NEW (violet) a room that you have not entered. Under the map are two buttons, ESCAPE and HIT AND RUN "
          .. "(the lesson \"Staying alive\").",
        "Stay with it. The sweep is good at rooms and bad at judgement: when the line in red says that it cannot leave a "
          .. "room, you are the one who must do something.",
      },
      steps = {
        { "mnem explore on", "at the boon screen or in a ripple" },
        { "mnem explore status", "where it is, and what it waits for" },
        { "mnem explore off", "stop the sweep and the basher" },
      },
      cmds = {
        { "mnem explore why", "it stands still: the reason for each exit" },
        { "mnem explore glance <on|off>", "look into a room before the step" },
        { "bash pause", "hold the attacks; the same again goes on. It also empties your queue" },
        { "mnem map status", "what the little map knows" },
      },
    },
    {
      id = "wade.crowd",
      title = "Crowds",
      text = {
        "Most deaths begin with three or more denizens in one room. When the explorer meets such a room it does not stay. "
          .. "It hits once, steps back through the door and lets them follow: what comes through the door is fought alone. With "
          .. "Bracers of Frost it puts an icewall behind you, so that the others stay out. When nothing follows, it goes "
          .. "back for the next one.",
        "The number of denizens for this is 3. A strong class can wait for 4; a weak one should stay at 3. You can ask for "
          .. "a lower number from a certain ripple on.",
        "Greater elementals are always taken one at a time.",
      },
      cmds = {
        { "mnem swarm <on|off>", "all of this, on or off" },
        { "mnem swarm assess <n>", "from how many denizens on" },
        { "mnem swarm deep <ripple> <n>", "another number from this ripple on" },
        { "mnem swarm icewall <on|off>", "the wall in the door (Bracers of Frost)" },
        { "mnem swarm kite <on|off>", "outdoors, with wings: fly up when the crowd follows you, land and hit" },
        { "mnem swarm greater add <name>", "take this denizen alone too" },
      },
    },
    {
      id = "wade.alive",
      title = "Staying alive",
      text = {
        "Four things happen by themselves:",
        "1. At 35% health, or when it falls very fast, you leave the room. You heal and cure next door, and go back in to "
          .. "fight. As a rule it runs only ONE time from the same fight: the denizens follow, and running costs more than it "
          .. "gives. A lock that comes near, or a cure that shows how low you are, allows one more.",
        "2. In a room that hits hard it fights as HIT AND RUN: one round, step out, one sip, back in. Hard is one attack of "
          .. "4000 health from wade 30 on, or, at any wade, the denizens there taking 30% of your health in 6 seconds.",
        "3. When no way out is left, it makes a LAST STAND: it shields, holds every attack and heals to 70%. Do not attack by "
          .. "hand in that time. An attack drops the shield.",
        "4. With the boon Roll Hide it tumbles out when you are low, and nothing can follow a tumble then.",
        "Each of them prints a line in red or gold that says what it does and why it cannot do the other thing.",
      },
      cmds = {
        { "mnem swarm escapeat <percent>", "the line for number 1" },
        { "mnem swarm recoverat <percent>", "how far to heal when you could fly out of reach" },
        { "mnem swarm hitrun <on|off>", "number 2; {mnem swarm hitrun from <n>} and {mnem swarm hitrun hit <n>} set its lines" },
        { "mnem swarm hitrun rate <percent>", "the 30% of number 2; 0 turns that part off" },
        { "bash laststand <on|off>", "number 3; without a word it lists the denizens that break shields" },
        { "mnem swarm panicat <percent>", "the line for number 4" },
      },
    },
    {
      id = "wade.orders",
      title = "Your own orders: ESCAPE and HIT AND RUN",
      text = {
        "Two of the things above you can order yourself, with the buttons under the little map or with a command. Press "
          .. "again to stop either one.",
        "ESCAPE stops the attacks and leaves for the room that the map marks SAFE (the room you came from when you cleared "
          .. "it, or another cleared room next door), by the move of any escape: a leap, a tumble with a broken leg or on ice, "
          .. "and under Prey an icewall in the door before the leap (Maklak's Promise). Outdoors with wings it flies up "
          .. "instead. It heals you to 85% and cured, then goes back in. The rule of one retreat does not limit it. When you "
          .. "are bound it holds the attacks and leaves the moment it can, for up to 10 seconds.",
        "HIT AND RUN fights the room you stand in as hit and run, at any wade and whatever hits you took, until you leave "
          .. "the room.",
        "When either cannot start, it prints why: no SAFE room, Prey, swarm tactics off, no denizen here.",
      },
      cmds = {
        { "mnem out", "the ESCAPE button; again cancels it" },
        { "mnem swarm hitrun now", "the HIT AND RUN button: this room; again ends it" },
      },
    },
    {
      id = "wade.affixes",
      title = "Affixes",
      text = {
        "An affix is an effect on the whole ripple, or on all from here on. {!wade status} lists them, and the package reads "
          .. "that list. Where it can answer, it does: it takes another kind of damage when yours is reduced, it does not "
          .. "step out of a fight when every denizen tracks you (Prey), and it heals to 90% between two rooms when a kill can "
          .. "call more of them.",
        "{mnem affixes} lists the ones you have now, each with the answer of the package or with \"no response\". Those last "
          .. "ones are yours. Read them before you go on.",
      },
      cmds = {
        { "mnem affixes", "this ripple's affixes and what the package does about each" },
        { "mnem library", "every affix that the package has seen" },
        { "mnem bonuses", "what your boons give you together; {mnem bonuses on} keeps it in a window" },
        { "mnem quiet <on|off>", "fewer lines about boons and affixes" },
      },
    },
    {
      id = "wade.magi",
      title = "The Magi in the tower",
      text = {
        "One or two denizens get {!staff cast horripilation}. Three or more get {!cast stormhammer}, when your mana "
          .. "allows it; you do not need {abshuse} here. Bloodboil goes out at three afflictions, and with the boon Hot Springs "
          .. "also to heal.",
        "A Magi has one more escape, the KITE: when health is low it casts once, steps out (or flies, outdoors), waits for "
          .. "its equilibrium there, comes back and casts again.",
        "Boons that are worth a lot for a Magi: the four Evocations (one of your spells then also hits every denizen in the "
          .. "room, once in 30 seconds), Hot Springs, and every resistance. With Aspect of Kkractle {!elemental surge} hits the "
          .. "whole room too. It needs an ashbeast: the package summons one when the game says that there is none.",
      },
      cmds = {
        { "mnem swarm magikite <on|off>", "the kite" },
        { "bash reflect", "the reflection stand, against one denizen" },
        { "why basher", "why it cast what it cast; {why swarm} is for the retreats" },
      },
    },
    {
      id = "wade.end",
      title = "Breaks, lives and the end",
      text = {
        "When you die with lives left, you are back in the tower and the run goes on. The sweep and the basher are off "
          .. "then. Put up your defences, look at {!wade status}, and start them again with {mnem explore on}.",
        "You need a break: {!wade still} keeps the run for you. {!wade status} shows how many hours you have. Your next wade "
          .. "goes on where you were.",
        "{!wade leave} ends the run for good. Your reward for it, the shimmering threads, comes at the end of a run.",
        "There is a community page that collects runs. The package can send yours there, but only after you give it a "
          .. "token of your own. Without a token nothing leaves your computer, and all that this chapter shows still works.",
        "The package also keeps a diary of each wade on your own disk, in the folder {!wades} of your Mudlet profile: class, "
          .. "boons, time and hits for each ripple, and for a death the last text of the main window, without tells and "
          .. "channels. A report over all your wades needs Python 3 and the repository: {!python tools/wade_report.py}.",
      },
      cmds = {
        { "wade still", "a break", game = true },
        { "wade leave", "the end of the run", game = true },
        { "mnem token <token>", "your token for the community page" },
        { "mnem on", "send runs; {mnem off} stops it" },
        { "wadelog", "the diary: does it record, and into which file" },
        { "wadelog <on|off>", "keep the diary, or not (it is on)" },
        { "wadelog report", "open the report; {wadelog advice} says its main points again" },
      },
    },
  },
})
