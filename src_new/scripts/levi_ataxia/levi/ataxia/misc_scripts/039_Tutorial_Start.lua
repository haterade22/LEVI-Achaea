--[[mudlet
type: script
name: Tutorial Start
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

-- The tutorial's lessons, chapter 1: the setup. Form and markup: 037_Tutorial.lua. After a change run
-- `python tools/tutorial_pages.py`, which checks every command and writes docs/tutorial.md.

local function basher() return ataxiaBasher or {} end
local function settings() return ataxia and ataxia.settings or {} end

ataxiaTutorial.addChapter({
  key = "setup",
  title = "Start here",
  blurb = "install, your own items, defences, curing, the keys (20 minutes, once)",
  lessons = {
    {
      id = "start.how",
      title = "How this works",
      text = {
        "This package does four jobs. It steers the game's own curing. It hunts denizens for you (the basher). It "
          .. "climbs the Mnemosyne tower with you. And in a fight against players it picks the next attack each time "
          .. "you press a key.",
        "The tutorial shows all four on one class, the Magi. Setup, hunting and the tower work the same for every "
          .. "class but the Druid, which the basher does not know. Only the two fight chapters are about the Magi, "
          .. "and the keys there ({zz}, {xx}, {cc}, {vv}, {sr}) are the same for the other classes.",
        "Green text is a link. A command that you click goes to your command line and waits for Enter: the tutorial "
          .. "never sends anything for you. A word in brackets, such as [name], is for you to fill in, and [on|off] is a "
          .. "choice.",
      },
      cmds = {
        { "atut", "the menu: every chapter and what you have read" },
        { "atut next", "the next page; {atut back} and {atut again} do what they say" },
        { "atut sheet <chapter>", "only the commands of a chapter, for later" },
        { "atut remind <days>", "20 to 30: how often the game tells you about new or changed pages" },
        { "atut never", "no reminders. {atut} still opens the tutorial" },
      },
    },
    {
      id = "start.install",
      title = "The two install commands",
      text = {
        "You need Mudlet with GMCP on (it is, unless you turned it off) and the Mudlet mapper package for Achaea, "
          .. "which is not part of this package. Without the mapper there is no {F1}, no {!goto}, and no way home when a "
          .. "player attacks you on a hunt. {F3}, the fights and the sweep of the tower work without it.",
        "{atinstall} sets the game's options that the package needs (server-side curing, the prompt, the command "
          .. "separator ;) and writes the default settings. Then it reads your artefacts and earrings: let that run. "
          .. "{abinstall} writes the basher's settings. The basher does nothing without it.",
        "Keep the ; as the separator. The combat code is built on it.",
      },
      warn = {
        "Both are for the first install only. A second {atinstall} erases your defence profiles, your weapons and your "
          .. "other settings, so it asks you to type it twice. An update of the package never needs it.",
      },
      steps = {
        { "atinstall", "type it twice within 5 seconds, and let the two scans finish" },
        { "abinstall", "the basher's settings. It fills in only what is missing" },
        { "ataxia setup", "the setup menu: the word for each part" },
        { "ataxia setup status", "each setting with its value" },
      },
      check = {
        { "the package has its settings ({atinstall})", function() return settings().aeoncommandblock ~= nil end },
        { "the basher has its settings ({abinstall})", function() return type(basher().targetList) == "table" end },
        { "the mapper package is here", function() return mmp ~= nil and mmp.startup ~= nil end },
      },
    },
    {
      id = "start.items",
      title = "Your weapons, your gold",
      text = {
        "The package puts the right items in your hands before an attack, so it must know yours. The scan reads the "
          .. "game's {!weaponlist} and offers a weapon for each use. Shields are not on that list: give yours by its number "
          .. "({!ii shield} shows it).",
        "A Magi holds a staff in the left hand and a shield in the right one, in a hunt and in a fight. If you use no "
          .. "shield, set it to none.",
        "Gold goes into \"pack\" until you name your own container. That is enough. Only if you want something else for gold "
          .. "that drops outside of a round, write the commands yourself: {aconfig goldgrab <commands>}.",
      },
      steps = {
        { "ataxia setup weapons scan", "reads that list, then shows what it would use" },
        { "ataxia setup weapons confirm", "saves what the scan offered" },
        { "ataxia setup weapons set staff <id>", "your staff, when the scan took another one" },
        { "ataxia setup weapons set shield <id>", "your shield, or the word none" },
        { "ataxia setup basher goldpack <packID>", "the pack for your gold, with its number" },
        { "ataxia setup save", "writes everything to disk now" },
      },
      check = {
        { "a weapon is set", function() return next(settings().weapons or {}) ~= nil end },
        { "your container for gold is set", function()
          return basher().goldPack ~= nil or (settings().goldcommand or ""):find("%d") ~= nil
        end },
      },
    },
    {
      id = "start.defences",
      title = "Defence profiles",
      text = {
        "A profile is a list of defences with a name. Make one for each job: one for hunting, one for fights. A defence "
          .. "can be [D]efup, which puts it up once when you ask, or [K]eepup, which puts it up again each time it falls.",
        "{defs valid} prints every defence your class can have, with a [D] and a [K] to click. Put on [K] what must never "
          .. "be down (insomnia, mass, rebounding for a fight) and leave the rest on [D]: many of them cost balance or "
          .. "equilibrium each time they come back.",
      },
      steps = {
        { "aconfig profile create hunt", "a new, empty profile with the name hunt" },
        { "defswitch hunt", "make it the one you edit and use; it puts nothing up yet" },
        { "defs valid", "click [D] and [K]" },
        { "defup hunt", "put it up" },
      },
      cmds = {
        { "ashow defup", "the list of this profile, and what is up now" },
        { "defswitch none", "no profile: the package keeps nothing up" },
        { "aconfig profile remove <name>", "delete a profile" },
      },
      check = {
        { "you have a profile", function() return next(settings().defences.defup) ~= nil end },
        { "a profile is in use", function()
          local c = settings().defences.current
          return c ~= nil and c ~= "" and c ~= "none"
        end },
      },
    },
    {
      id = "start.curing",
      title = "Curing",
      text = {
        "The game cures you: SERVER-SIDE CURING eats, smokes, applies and sips. This package does not cure in its "
          .. "place. It changes the ORDER of the cures while you fight, by who hits you and what holds you, and it puts "
          .. "your own order back afterwards. So carry the cures, keep your pipes lit and filled, and do not turn "
          .. "{!curing} off.",
        "It parries for you too, by the class that hits you: each login starts with that mode, auto. One thing stays yours. "
          .. "When mana is the danger (a Priest, a Mindnet), you may want to sip it first: {hh}.",
      },
      steps = {
        { "curingsets", "the game's curing sets that you have, and what is wrong with them" },
      },
      cmds = {
        { "parryy auto", "back to the automatic parry, if you changed it" },
        { "pp", "curing off and on; the answer says which. Off is for a test, never for a fight" },
        { "hh", "sip mana first, or health first again" },
        { "reset prios", "put the package's order of cures back, when yours is a mess" },
        { "slc", "the damage on your own limbs, and how the package answers it" },
      },
      check = {
        { "curing is on", function() return settings().paused ~= true end },
      },
    },
    {
      id = "start.keys",
      title = "The keys and words of every day",
      text = {
        "These are the ones you use all the time. The next chapters explain each of them.",
      },
      cmds = {
        { "F1", "hunt this whole area: walks and fights. Again: stop. It also stops an {F3} hunt" },
        { "F3", "hunt by hand: you walk, it fights. Again: stop" },
        { "F2", "one attack on your target" },
        { "bash pause", "hold everything the basher does, and go on again" },
        { "t <name>", "your target: a person. The basher finds its denizens by itself" },
        { "zz", "attack the target, first way; {xx}, {cc} and {vv} are other ways" },
        { "sr", "attack for a group fight" },
        { "ep", "EPITOMISE, if you learned it (Avoidance): 9 seconds in which many attacks miss you" },
        { "why", "what the package just did, and why it did nothing else" },
        { "sd", "your eagle or atavian wings lift you out of the room. Tell the mapper which: {!mconfig}" },
        { "sysupdate", "the newest version. It keeps your settings" },
      },
    },
  },
})
