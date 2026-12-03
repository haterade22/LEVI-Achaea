--[[mudlet
type: script
name: Tutorial Hunt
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

-- The tutorial's lessons, chapter 2: the basher. Form and markup: 037_Tutorial.lua. After a change run
-- `python tools/tutorial_pages.py`.

local function basher() return ataxiaBasher or {} end
local function areaList()
  local list = basher().targetList
  local area = ataxiaBasher_areaKey and ataxiaBasher_areaKey()
  return type(list) == "table" and area and list[area] or nil
end

ataxiaTutorial.addChapter({
  key = "hunt",
  title = "Hunting with the basher",
  blurb = "F3 by hand, F1 by itself, target lists, danger, other players, what it does when you do nothing",
  lessons = {
    {
      id = "hunt.what",
      title = "What the basher does",
      text = {
        "The basher fights denizens. Each time you have balance it looks at the room, takes a target from its list for "
          .. "this area, builds one round for your class and queues it: the attack, the battlerage ability that fits, the "
          .. "shield strip when the denizen shields, and the gold when some lies there.",
        "It also looks after you. It shields or leaves at low health, goes back in when you are healed, and leaves rooms "
          .. "with other players alone. Your cures stay with the game's curing.",
        "There are three ways to use it, and they go from the most careful to the least: {F2} sends one attack. {F3} "
          .. "fights by itself in the room where you stand, and you do the walking. {F1} walks as well.",
        "It knows the attacks of every class but the Druid.",
      },
      check = {
        { "the basher has its settings (if not: {abinstall})", function() return type(basher().targetList) == "table" end },
      },
    },
    {
      id = "hunt.first",
      title = "Your first hunt, by hand",
      text = {
        "The basher only attacks what is on its list for the area, and a new area has an empty list. You do not have to "
          .. "write it: while the basher is on, each denizen that you meet in a new room goes on the list by itself. So the "
          .. "first hunt in an area is one by hand.",
        "Go to an area that is easy for you. Press {F3} and walk. It fights in each room; when the room is empty, you "
          .. "walk on. After a few rooms {F3} again stops it.",
      },
      warn = {
        "It learns every denizen that the game lets you attack, but not guards: also shopkeepers and the ones that a quest "
          .. "needs. Do the first hunt in an area without them, or stop the learning first: {ataxia setup basher autolearn off}. "
          .. "What you kill yourself goes on the list even then.",
      },
      steps = {
        { "defup hunt", "your defences for hunting (Start here, page 4)" },
        { "F3", "on. The answer says that the manual hunt started" },
        { "bash room", "after a few rooms: the list that it learned" },
        { "F3", "off" },
      },
      check = {
        { "this area has a target list", function() local l = areaList(); return l ~= nil and next(l) ~= nil end },
      },
    },
    {
      id = "hunt.list",
      title = "The target list",
      text = {
        "The order of the list is the order of the kills: the denizen at the top dies first. Put the healers and the "
          .. "hard hitters there.",
        "A denizen that shares a word with your pet or your mount is a special case. {bash mine} holds the words for "
          .. "your own creatures (falcon, hound), and nothing with such a word is ever attacked. {bash notmine} is for "
          .. "the wild one with the same word.",
      },
      cmds = {
        { "bash room", "the list of this area. [E] moves a denizen up, [R] removes it" },
        { "bash add", "the denizens here that are not on the list: click to add" },
        { "bash ignore", "click a denizen: a room with it is skipped completely" },
        { "bash unignore", "take it off that list again" },
        { "bash mine add <word>", "a word in the names of your own creatures" },
        { "bash notmine add <name>", "a real denizen that has such a word in its name" },
        { "bash mounts", "your mounts by number. It reads them when you list your mounts in the game" },
        { "ataxia setup basher autolearn <on|off>", "learn new denizens by itself, or only with {bash add}" },
      },
    },
    {
      id = "hunt.auto",
      title = "A whole area by itself: F1",
      text = {
        "{F1} makes a route through every room of the area that your map knows, walks it, and fights what is on the list. "
          .. "At the end it stops and says how long it took; {shbs} shows what it gave. Press {F1} again to stop at any time.",
        "An area can have rooms that you do not want: a guarded gate, a room over water. Record your own route then. "
          .. "{F12} starts the recording, you walk the route once, and {F11} saves it for this area. From then on {F1} "
          .. "walks your route here.",
        "The first time, stay and watch. You see where it turns, and which denizen should not be on the list.",
      },
      warn = {
        "The game's rules about automation apply to you and not to this package. Stay at the keyboard while it hunts, and "
          .. "answer when somebody speaks to you.",
      },
      steps = {
        { "bash room", "the list must have something in it; else hunt with {F3} first" },
        { "F1", "on: it makes the route and starts" },
        { "bash pause", "hold it for a moment (a talk, a corpse); the same again goes on" },
        { "F1", "off" },
      },
      check = {
        { "the mapper is here (it does the walking)", function() return mmp ~= nil and mmp.startup ~= nil end },
        { "this area has a target list", function() local l = areaList(); return l ~= nil and next(l) ~= nil end },
      },
    },
    {
      id = "hunt.health",
      title = "When it shields, when it leaves",
      text = {
        "The FLEE line is the important one. Under it, or when your health falls very fast, the basher goes back to the "
          .. "room it came from, waits there until you are at 100%, and returns. If you are not healed after 20 seconds, it "
          .. "ends the hunt: something followed you, or your curing is off.",
        "The line starts at 1000 health, or 25% when it cannot read your maximum. 1000 is little when one denizen hits for "
          .. "900. Look at what the denizens here do to you for a while, and set the line to two of the hardest hits at least.",
        "The SHIELD line (40%) is for denizens that do not break a shield. Put those on the SAFE list. When every listed "
          .. "denizen in the room is on it, the basher shields at 40% and attacks again at 70%. With one other in the room it "
          .. "does not shield: it fights on to the flee line.",
      },
      cmds = {
        { "ataxia setup basher fleepct <percent>", "the flee line, in percent of your health" },
        { "bash threshold <hp>", "the same line, in health" },
        { "ataxia setup basher shieldpct <percent>", "the shield line" },
        { "bash safe", "the safe list: click [A] for a denizen that does not break a shield" },
        { "shbs", "what this session gave and cost: also the damage you took, by kind" },
      },
    },
    {
      id = "hunt.danger",
      title = "Dangerous denizens",
      text = {
        "Some denizens are fine alone and deadly in a group. Put them on the danger list, and say how many of them may be "
          .. "in one room. A room with more is skipped; the rest of the area goes on. The number starts at 5.",
        "Some are deadly by their own attacks. For those it can spend the battlerage on what slows them (a Magi's "
          .. "Dilation) before what hurts them: that is {bash control}.",
      },
      cmds = {
        { "bash danger", "this area's denizens: click [A] to add one, [R] to remove it" },
        { "bash dangerc", "put the whole area on the danger list" },
        { "bash count <n>", "skip a room with more than this many of them" },
        { "bash control add <name>", "slow this one down first" },
        { "bash control", "that list; click to remove" },
        { "bash reflect <on|off>", "Magi: hold one denizen off with reflections when health is low" },
      },
    },
    {
      id = "hunt.players",
      title = "Other players",
      text = {
        "A room with another player in it is skipped, so you do not take somebody's kills. Two kinds of people do not "
          .. "count: the names that you put on the list with {bsi <name>}, and citizens of your own city. It knows the city of "
          .. "a person only from its name book, and {qwp} fills that with everybody who is online.",
        "When a player ATTACKS you, the hunt ends at once and the mapper walks you home to your own city. Without a city "
          .. "it stops, stays and says so: you decide.",
        "A hunt does not talk to your party. If you lead a group of hunters and want your targets called, turn that on.",
      },
      cmds = {
        { "bsi <name>", "this person does not stop the hunt; the same again takes it back" },
        { "bsi all", "everybody in this room. It also changes your list of allies in the game" },
        { "bsi rem", "empty the list" },
        { "pvecalls <on|off>", "call hunting targets to the party" },
      },
    },
    {
      id = "hunt.rage",
      title = "Shields and battlerage",
      text = {
        "A denizen that shields costs you a round. The basher strips the shield with your class's own ability, or it "
          .. "takes another target until the shield is gone. The second one needs another target in the room.",
        "Battlerage is spent on the ability that does the most now. If your armour or weapon pays a bonus while you HOLD a "
          .. "number of rage, tell it that number, and it only spends what is above it.",
      },
      cmds = {
        { "aconfig shieldswap", "take another target when one shields (on and off)" },
        { "bash rageraze <on|off>", "spend rage on the shield, for a class that can" },
        { "bash floor <n>", "keep this much rage (46 at most)" },
        { "bash floor off", "spend it all" },
      },
    },
    {
      id = "hunt.magi",
      title = "The Magi on a hunt",
      text = {
        "Alone with one or two denizens the Magi uses {!staff cast horripilation}: it is the fastest attack the class has. "
          .. "{!cast erode} strips a shield, so a Magi never spends rage on one. With three afflictions on you it casts "
          .. "{!cast bloodboil} and goes on.",
        "Against three or more on the list it can cast {!cast stormhammer}, which hits three of them. It is slow and costs "
          .. "a lot of mana. Outside the tower it is yours to turn on: {abshuse}.",
        "Rage goes to the first of these that is ready: Firefall on a target that is clumsy or reckless, Stormbolt (the "
          .. "target takes more damage for a while), Squeeze, Dilation and Windlash. In the tower Dilation comes first, "
          .. "because it slows what hits you.",
        "Below half health and with one denizen in the room, it can hold the attacks and stand behind a "
          .. "reflection until your health is back: {bash reflect} shows the numbers and changes them.",
      },
      cmds = {
        { "abshuse", "stormhammer on a hunt: on and off" },
        { "bash reflect", "the reflection stand: on or off, and its numbers" },
        { "bash reflect at <percent>", "where it starts" },
      },
    },
    {
      id = "hunt.numbers",
      title = "What the hunt gave",
      text = {
        "The basher counts. Reset the numbers before a hunt and read them after it: the gold, the kills, your hits and "
          .. "critical hits, and the hits that you took.",
      },
      cmds = {
        { "rsbs", "start a new count" },
        { "shbs", "the count of this session" },
        { "ataxiadmg <name>", "the damage that YOU did to the denizens with this word in the name; without it, to all" },
        { "zbash", "a window with your hunts by area: kills, gold and experience for each minute" },
        { "why 5", "its last five choices: what it took, what it passed over, and the reason" },
      },
    },
    {
      id = "hunt.stuck",
      title = "It does nothing: what now",
      text = {
        "Type {why} first. It says what the basher chose last, or what holds it. These are the usual reasons:",
        "* Nothing on the list here: {bash add}. Or the denizen has a word from {bash mine} in its name.",
        "* It is on pause: {bash pause}. Or it is off: {F1} and {F3} turn it on.",
        "* It waits for health after it fled. It goes back in at 100%.",
        "* Another player is in the room: {bsi <name>}, or walk on.",
        "* {F1} says that the map has no rooms here: the mapper does not know this area. Hunt with {F3}.",
        "* It cannot walk: {!mstop} and {F1} twice. After 15 seconds without a step it looks for a new way by itself.",
        "* It does not attack at all, in any area: {atut setup 2}, the two install commands.",
      },
    },
  },
})
