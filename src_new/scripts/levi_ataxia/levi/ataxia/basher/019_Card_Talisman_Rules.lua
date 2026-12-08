--[[mudlet
type: script
name: Card Talisman Rules
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Basher
- Bashing
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-------------------------------------------------------------------------------
-- THE CARD AND TALISMAN RULES (2026-12-07, the maintainer: "proceed with your recommendations here -
-- Legend deck and talisman census"; "Turn the joker rules on by default too").
--
-- The facts of each item and the rule that uses it: kb/items/cards.json (page kb/items/cards.md). The
-- maintainer's own rules (2026-12-01) decide, over the census text:
--   * black diamond (AGATHEIS): CRACK DIAMOND while the basher hunts an area outside the tower, in a
--     clear room (no denizen, no player), health and mana high; the basher then kills the elemental.
--   * horn of the Hunt (LUPUS): BLOW HORN AT <type> on a boss or a dangerous mob while we LEAD a group,
--     off its 1 h cooldown.
--   * crumpled map (KHALAS): a MANUAL escape alias (lvmap) and an echo when we are being locked; never
--     automatic.
--   * a refusal whose cause the game names = skip and move on, with a reason.
--
-- NO USE LINE OF THE DIAMOND, THE HORN, THE BUGLE OR THE MAP IS CAPTURED (kb/items/talismans-fallenelders.md,
-- "Facts"). So nothing here waits for a line it cannot know: a try ends on the first of
--   * the answer we can read (a card's draw or charge line, basher/010 Confirm and Rejected; for the
--     diamond, a new denizen in the room),
--   * our balance or equilibrium falling after we saw it up (the command ran: the pattern of the area card
--     rules, genrunning/002 ataxiaBasher_preCombatCardPick),
--   * a bound of a few seconds. A try that ends at its bound with our balance up never ran: that rule stops
--     for the session and says so once (the player without the item).
--
-- Two places send:
--   * THE CLEAR ROOM (ataxiaBasher_clearRoomHold, called by genrunning/004 tryAttack where no target is left,
--     before it walks on): the diamond, the jokers, Telar and the Death's Call. Nothing is attacked there, so
--     no `queue addclearfull` follows the send. The command goes as `queue add freestand <cmd>`, which deletes
--     nothing that waits in the queue (.claude/AGENTS.md, "Anything queued that is NOT an attack must hold the
--     dispatcher"), ONCE (no replay), and the walk to the next room waits until the try ends.
--   * THE ATTACK ROUND (basher/001, a rider round after the Nicator card): the horn, during a fight. A rider
--     round is `queue addclearfull freestand <cmd>`, so it is REPLAYED byte for byte until the try ends (the
--     REPLAY rule: .claude/AGENTS.md, "`queue addclearfull` decides between a HOLD and a REPLAY").
--
-- Settings: `bash cards` (aliases configs/040). ataxiaBasher.cardRules holds them (saved). Cooldowns that
-- outlive a session are epoch stamps on ataxiaBasher.cardRuleAt (saved; getEpoch is wall-clock time), so a
-- relog inside the bugle's 2 h does not blow it again into a refusal we cannot read. Every in-flight try is on
-- ataxiaTemp.
-------------------------------------------------------------------------------

ataxiaBasher = ataxiaBasher or {}
ataxiaTemp = ataxiaTemp or {}

-- nil = the default below. Rules 1-2 and the jokers are ON (the maintainer's own rules, and "Turn the joker
-- rules on by default too"); the Death's Call and Telar ship OFF (other players install the package).
-- Through these two on every read: a restore from the profile backup replaces ataxiaBasher wholesale
-- (001_Save_Load_Settings, issue #177), and an old save has neither table.
local function rules()
  ataxiaBasher = ataxiaBasher or {}
  local r = ataxiaBasher.cardRules
  if type(r) ~= "table" then r = {}; ataxiaBasher.cardRules = r end
  if type(r.hornTypes) ~= "table" then r.hornTypes = {} end
  return r
end
local function stamps()
  ataxiaBasher = ataxiaBasher or {}
  if type(ataxiaBasher.cardRuleAt) ~= "table" then ataxiaBasher.cardRuleAt = {} end
  return ataxiaBasher.cardRuleAt
end
rules(); stamps()

local DEFAULTS = {
  diamond = false, horn = false, jokers = true, deathscall = false, telar = false,
  diamondHp = 85, diamondMp = 70, diamondPerSession = 1,
}
local MAINTAINER_DEFAULT = { diamond = true, horn = true, mapecho = true }
-- The rules and what each is, for `bash cards`.
ataxiaBasher_CARD_RULES = {
  { key = "diamond",    what = "black diamond: CRACK DIAMOND in a clear room of an area hunt (outside the tower)" },
  { key = "horn",       what = "horn of the Hunt: BLOW HORN AT <type> on a boss or a dangerous mob while we lead (type GROUP to arm it)" },
  { key = "jokers",     what = "jokers: Boulder refills Icosse, Alcibiades refills Matic, when that card is at 0" },
  { key = "deathscall", what = "Death's Call: at the end of an area path, BLOW BUGLE and run the path again" },
  { key = "telar",      what = "Telar: draw once at the start of an area hunt (outside the tower)" },
  { key = "mapecho",    what = "crumpled map: an echo when we are being locked and the map is off cooldown (lvmap)" },
}

local DIAMOND_CRACKS = 10    -- TALISMAN INFO AGATHEIS: ten cracks (kb/raw/talismans/fallenelders_talisman_info_2026-12-01.txt:26-27)
local DIAMOND_WAIT = 10      -- s for the elemental to show after the crack (the summon time is not captured)
local PREY_HOLD = 60         -- s the walk waits for the basher to take the elemental as its target
local CARD_WAIT = 4          -- s of a card draw's try (the area card rules: genrunning/002 PRECOMBAT_HOLD)
local BUGLE_WAIT = 4
local HORN_CD = 3600         -- TALISMAN INFO LUPUS: 1 h (:64)
local BUGLE_CD = 7200        -- HELP 19.24.2: "may only be used every 2 hours"
local MAP_CD = 3600          -- TALISMAN INFO KHALAS: 1 h (:54)
local MAP_TOUCH_DELAY = 4    -- the universe tarot route of our mapper waits 4 s before TOUCH
local MAP_ECHO_GAP = 30
local LEAD_FRESH = 1800      -- s a "You are leading a group" line counts (review of 2026-12-07, H2)

-- The jokers we own (kb/raw/legenddeck/2026-12-07_ldeck_list.txt) and the card each refills. Syntax:
-- "LDECK DRAW BOULDER <card>" and "LDECK DRAW ALCIBIADES <card>" (HELP LEGENDDECK,
-- kb/raw/legenddeck/2026-12-07_legenddeck_help.txt:298 and :32), the form ldm.useJoker sends.
local JOKER_RULES = {
  { card = "Icosse", joker = "Boulder" },
  { card = "Matic",  joker = "Alcibiades" },
}

local function now() return (getEpoch and getEpoch()) or 0 end

local function say(text)
  if leviEcho then leviEcho("bash", text) elseif ataxiaEcho then ataxiaEcho(text) end
end

-- The setting of a rule: what the player set, else its default. `mapecho` is on for Leviticus only, as
-- the questions of misc_scripts/038 answer (the map is the maintainer's item).
function ataxiaBasher_cardRuleOn(key)
  local v = rules() and rules()[key]
  if v ~= nil then return v == true end
  -- The diamond, the horn and the map echo are the maintainer's own rules for his own items: ON for Leviticus
  -- only (the question of misc_scripts/038), OFF for every other player (review of 2026-12-07, H1a and H2).
  if MAINTAINER_DEFAULT[key] then return (ataxia_isMaintainer and ataxia_isMaintainer()) and true or false end
  return DEFAULTS[key] == true
end

local function num(key)
  return tonumber(rules() and rules()[key]) or DEFAULTS[key]
end

local function charges(key)
  return (ldm and ldm.getCharges and tonumber(ldm.getCharges(key))) or 0
end

-- Balance and equilibrium, each true, false or nil (unknown): gmcp first, then ataxia.vitals.
local function bodyState()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local av = ataxia and ataxia.vitals or {}
  local function read(k)
    if v and v[k] ~= nil then return tostring(v[k]) == "1" end
    if av[k] ~= nil then return av[k] == true end
    return nil
  end
  return read("bal"), read("eq")
end

local function roomNum()
  return gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.num or nil
end

local function areaName()
  return gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.area or nil
end

local function hpp()
  local v = (ataxiaBasher_safeHpp and ataxiaBasher_safeHpp()) or (ataxia and ataxia.vitals and tonumber(ataxia.vitals.hpp)) or 0
  return tonumber(v) or 0
end

local function mpp()
  local av = ataxia and ataxia.vitals or {}
  local p = tonumber(av.mpp)
  if p then return p end
  local mp, max = tonumber(av.mp), tonumber(av.maxmp)
  if mp and max and max > 0 then return math.floor(mp / max * 100) end
  return 0
end

-- The denizens here that are not ours (a pet, a summon), as id -> name.
local function denizens()
  local out = {}
  for id, name in pairs((ataxia and ataxia.denizensHere) or {}) do
    if not (ataxiaBasher_isOwnDenizen and ataxiaBasher_isOwnDenizen(name)) then out[id] = name end
  end
  return out
end

local function count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end

-- One step of a try: "wait", "ran" (our balance or equilibrium fell after we saw it up) or "lapsed"
-- (its bound passed). `lapsed` also says whether our balance was up at the end (then nothing ran).
local function tryStep(try, wait)
  local t = now()
  local bal, eq = bodyState()
  if try.upSeen and (bal == false or eq == false) then return "ran" end
  if bal == true and eq ~= false then try.upSeen = true end
  if (t - (try.at or t)) >= wait then return "lapsed", bal == true end
  return "wait"
end

-------------------------------------------------------------------------------
-- WE LEAD A GROUP (the horn: "will cause any group you lead ...", TALISMAN INFO LUPUS :58-61).
-- The game says it in two lines, both ANOTHER PLAYER (Tabethys,
-- kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt): "Valkael begins to follow you." (:166) and
-- "You are leading a group consisting of: Agathon, Ryzant, and Valkael." (:200). Triggers 810 and 811 feed
-- this. No line that ENDS a follow or a lead is captured, so "we lead" needs BOTH: the 811 line seen within
-- LEAD_FRESH s, and a follower (from 810 or 811) in our room (review of 2026-12-07, H2: a follower alone stayed
-- "leading" for the session; `ataxiaTemp.following`, read here before, is never set true by any line).
-------------------------------------------------------------------------------
function ataxiaBasher_noteFollower(name)
  if type(name) ~= "string" or name == "" then return end
  ataxiaTemp.followers = ataxiaTemp.followers or {}
  ataxiaTemp.followers[name] = now()
end

function ataxiaBasher_noteLeading(list)
  if type(list) ~= "string" then return end
  ataxiaTemp.leadingAt = now()
  local s = list:gsub("%.$", ""):gsub(",? and ", ", ")
  for name in s:gmatch("[^,]+") do
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name:match("^%u%l+$") then ataxiaBasher_noteFollower(name) end
  end
end

-- True and the follower here, or false and why not.
function ataxiaBasher_weLead()
  local at = tonumber(ataxiaTemp.leadingAt)
  if not at or now() - at > LEAD_FRESH then
    return false, "no \"You are leading a group\" line in the last " .. math.floor(LEAD_FRESH / 60) .. " min (GROUP shows it)"
  end
  local here = {}
  for _, p in pairs((ataxia and ataxia.playersHere) or {}) do here[p] = true end
  for name in pairs(ataxiaTemp.followers or {}) do
    if here[name] then return true, name end
  end
  return false, "no player who follows us is here"
end

-------------------------------------------------------------------------------
-- THE CLEAR ROOM: one try at a time, on ataxiaTemp.cardIdle = { name, cmd, at, room, ... }.
-------------------------------------------------------------------------------
local function startTry(name, cmd, fields)
  local try = fields or {}
  try.name, try.cmd, try.at, try.room = name, cmd, now(), roomNum()
  local bal, eq = bodyState()
  if bal == true and eq ~= false then try.upSeen = true end
  ataxiaTemp.cardIdle = try
  send("queue add freestand " .. cmd)
  return try
end

local function sessionOff(name, why)
  ataxiaTemp.cardRuleGaveUp = ataxiaTemp.cardRuleGaveUp or {}
  if ataxiaTemp.cardRuleGaveUp[name] then return end
  ataxiaTemp.cardRuleGaveUp[name] = why
  say(string.upper(name) .. " -- " .. why .. "; not tried again this session.")
end

local function gaveUp(name)
  return ataxiaTemp.cardRuleGaveUp and ataxiaTemp.cardRuleGaveUp[name]
end

-- A reason that a rule does not go. The checks run on every prompt, so the echo is said once per rule and
-- reason in a session (`bash cards verbose on`: every change of reason); the decision log gets it every
-- time. Zero is an answer; silence is not (.claude/AGENTS.md).
local function skip(name, why, kind)
  why = tostring(why)
  local W = ataxiaWhy
  if W and W.skip then W.skip(name, "%s", why) end
  ataxiaTemp.cardRuleWhy = ataxiaTemp.cardRuleWhy or {}
  ataxiaTemp.cardRuleSaid = ataxiaTemp.cardRuleSaid or {}
  local said = name .. "|" .. tostring(kind or why) -- the kind, not the live number (review M6)
  local changed = ataxiaTemp.cardRuleWhy[name] ~= why
  ataxiaTemp.cardRuleWhy[name] = why
  if not ataxiaTemp.cardRuleSaid[said] or (changed and rules().verbose) then
    ataxiaTemp.cardRuleSaid[said] = true
    say(string.upper(name) .. " -- not now: " .. why .. ".")
  end
  return nil
end

-- Outside a rule's scope (the tower, not an area hunt): the decision log only. It is where the rule does
-- not apply, not a refusal, and it would print in every wade.
local function scope(name, why)
  local W = ataxiaWhy
  if W and W.skip then W.skip(name, "%s", tostring(why)) end
  return nil
end

-- The game refused this card since `since` (legenddeck_cards/008 -> basher/010 Rejected stamps it).
local function refusedSince(key, since)
  local at = key and tonumber((ataxiaTemp.cardRejectedAt or {})[key])
  return at ~= nil and at >= (since or 0)
end

-- THE JOKERS. A card at 0 charges (the refusal "... currently lacks the power ..." zeroes it,
-- legenddeck_cards/008, and so does its charge line or LDECK LIST) whose joker holds its charge: draw the
-- joker on it. A player without these cards never has them at 0 (ldm.initDeck seeds an unseen card at its
-- max), so the rule stays inert for him.
local function jokerPick()
  if not ataxiaBasher_cardRuleOn("jokers") then return nil end
  -- Not in the tower for now (review of 2026-12-07, M4): the tower's draws are the MNEM card layer's, and a joker
  -- has no place there yet (docs/live-checks.md).
  if ataxiaBasher.inMnemosyne then return scope("jokers", "inside the tower: the MNEM card layer draws them (basher/010)") end
  for _, r in ipairs(JOKER_RULES) do
    local tag = "joker " .. r.joker
    -- Only a joker that LDECK LIST showed us this session (review M5: ldm.initDeck seeds every card at its max,
    -- so a count alone does not say that we own it). ldm.deckLine marks it.
    local listed = ataxiaTemp.ldeckListed and ataxiaTemp.ldeckListed[r.joker]
    if not listed then
      scope(tag, r.joker .. " not seen in LDECK LIST this session")
    elseif not gaveUp(tag) and ldm and ldm.deck and ldm.deck[r.card] and ldm.deck[r.joker] then
      if charges(r.card) <= 0 then
        if charges(r.joker) > 0 then
          return tag, "ldeck draw " .. r.joker:lower() .. " " .. r.card:lower(), { joker = r.joker, card = r.card }
        end
        skip(tag, r.card .. " is at 0, and " .. r.joker .. " has no charge either")
      end
    end
  end
  return nil
end

-- TELAR, once at the start of an area hunt (ataxiaBasher_telarArm, from genrunning/004 ataxiaBasher_areabash).
local function telarPick()
  local want = ataxiaTemp.telarWant
  if not want then return nil end
  if not ataxiaBasher_cardRuleOn("telar") then ataxiaTemp.telarWant = nil; return nil end
  if ataxiaBasher.inMnemosyne then ataxiaTemp.telarWant = nil; return scope("telar", "inside the tower") end
  if areaName() ~= want then ataxiaTemp.telarWant = nil; return skip("telar", "we left the area of the hunt") end
  if gaveUp("telar") then ataxiaTemp.telarWant = nil; return nil end
  if charges("Telar") <= 0 then ataxiaTemp.telarWant = nil; return skip("telar", "Telar has no charge in the deck manager") end
  return "telar", "ldeck draw telar", { card = "Telar" }
end

function ataxiaBasher_telarArm()
  if not ataxiaBasher_cardRuleOn("telar") then return false end
  if ataxiaBasher.inMnemosyne then return false end
  local area = areaName()
  if not area then return false end
  ataxiaTemp.telarDone = ataxiaTemp.telarDone or {}
  if ataxiaTemp.telarDone[area] then return false end
  ataxiaTemp.telarWant = area
  return true
end

-- THE DIAMOND. The maintainer's rule: outside the tower, a clear room, health and mana high, no aggressor;
-- the basher then kills the elemental. "No aggressor" is read as: no denizen and no player in the room.
-- Only in an area hunt (the basher walks; a hand-walked manual mode would leave the elemental behind).
local function diamondPick()
  if not ataxiaBasher_cardRuleOn("diamond") then return nil end
  if gaveUp("diamond") then return nil end
  if ataxiaBasher.inMnemosyne then return scope("diamond", "inside the tower (the maintainer's rule: outside only)") end
  if not ataxiaBasher.areabash then return scope("diamond", "not an area hunt (the basher must walk and finish the kill)") end
  local list = ataxiaBasher.targetList and ataxiaBasher_areaKey and ataxiaBasher.targetList[ataxiaBasher_areaKey()]
  if not list then return scope("diamond", "this area has no target list") end
  local used = tonumber(stamps().diamondCracks) or 0
  if used >= DIAMOND_CRACKS then return skip("diamond", "all " .. DIAMOND_CRACKS .. " cracks are used") end
  if (tonumber(ataxiaTemp.diamondSession) or 0) >= num("diamondPerSession") then
    return skip("diamond", "the cracks of this session are used (" .. num("diamondPerSession") .. ")")
  end
  if count(denizens()) > 0 then return skip("diamond", "a denizen is in the room") end
  if count((ataxia and ataxia.playersHere) or {}) > 0 then return skip("diamond", "a player is in the room") end
  local h, m = hpp(), mpp()
  if h < num("diamondHp") then return skip("diamond", "health " .. h .. "% under " .. num("diamondHp") .. "%", "health low") end
  if m < num("diamondMp") then return skip("diamond", "mana " .. m .. "% under " .. num("diamondMp") .. "%", "mana low") end
  local seen = {}
  for id in pairs((ataxia and ataxia.denizensHere) or {}) do seen[id] = true end
  return "diamond", "crack diamond", { seen = seen }
end

-- The diamond summons "a random elemental" (TALISMAN INFO AGATHEIS,
-- kb/raw/talismans/fallenelders_talisman_info_2026-12-01.txt:26-27). UNVERIFIED: that its short name contains the
-- word "elemental"; no crack is captured (docs/live-checks.md). Another denizen that walks in is never taken
-- (review of 2026-12-07, H1b).
local function isElemental(name)
  return type(name) == "string" and name:lower():find("elemental", 1, true) ~= nil
end

-- The elemental of our crack, while it lives here: id and name, or nil. genrunning/002 search_targets asks
-- this before the target list, so the elemental is a normal target though no list names it.
function ataxiaBasher_diamondPreyTarget()
  local p = ataxiaTemp.diamondPrey
  if not p then return nil end
  if roomNum() ~= p.room or now() - p.at > PREY_HOLD then ataxiaTemp.diamondPrey = nil; return nil end
  local name = (ataxia and ataxia.denizensHere or {})[p.id]
  if not name or not isElemental(name) then ataxiaTemp.diamondPrey = nil; return nil end
  -- Another player here: the elemental may be his (second review of 2026-12-07). Not taken while he stays.
  if count((ataxia and ataxia.playersHere) or {}) > 0 then
    skip("diamond", "a player is in the room: the elemental may be his", "player here")
    return nil
  end
  return tonumber(p.id) or p.id, name
end

-- The end of a try: what each rule does with "answered", "ran" and "lapsed".
-- The end of a joker's draw, outside (finish below) and in the tower (ataxiaBasher_towerJokerDone): an answer
-- gives its card one charge, a refusal waits for the recharge, no answer line stops the joker for the session.
local function jokerResult(tag, joker, card, how)
  if how == "answered" and card and ldm and ldm.deck and ldm.deck[card] then
    -- The joker's draw is confirmed: it restores one charge to its card (HELP LEGENDDECK). No line of the
    -- refilled card is captured, so the deck manager is told here.
    ldm.deck[card].charges = math.max(1, tonumber(ldm.deck[card].charges) or 0)
    if ldm.save then pcall(ldm.save) end
    say("JOKER -- " .. joker .. " gave " .. card .. " one charge.")
  elseif how == "rejected" then
    say("JOKER -- " .. joker .. " has no charge (the game says so); skipped until it recharges.")
  else
    -- No answer line, whatever our balance did (review M5): this joker stops for the session.
    sessionOff(tag, "no answer line to the draw in " .. CARD_WAIT .. " s")
  end
end

-- THE JOKERS IN THE TOWER (the maintainer, 2026-12-07: "Turn the jokers on in the tower too"). The clear-room
-- try above cannot serve the tower: manual mode ignores its hold, so the draw would go out in the next room or
-- a round's addclearfull would wipe it (review M4). So the MNEM card layer (basher/010) asks here when one of
-- its rows WANTS Matic or Icosse (every gate of that row passed) and the card is at 0, and draws the joker in
-- its own round instead. Returns the joker's key and its command, or nil (the reason is echoed once).
function ataxiaBasher_towerJoker(cardKey)
  for _, r in ipairs(JOKER_RULES) do
    if r.card == cardKey then
      local tag = "joker " .. r.joker
      if not ataxiaBasher_cardRuleOn("jokers") then return scope(tag, "off (bash cards jokers on)") end
      if gaveUp(tag) then return scope(tag, "stopped this session: " .. tostring(gaveUp(tag))) end
      if not (ataxiaTemp.ldeckListed and ataxiaTemp.ldeckListed[r.joker]) then
        skip(tag, r.card .. " is at 0; " .. r.joker .. " not seen in LDECK LIST this session (LDECK LIST shows it)",
          "not listed")
        return nil
      end
      if charges(r.joker) <= 0 then
        skip(tag, r.card .. " is at 0, and " .. r.joker .. " has no charge either", "no charge")
        return nil
      end
      if ataxiaWhy and ataxiaWhy.pick then
        pcall(ataxiaWhy.pick, tag, "%s is at 0: draw %s on it (tower round)", r.card, r.joker)
      end
      return r.joker, "ldeck draw " .. r.joker:lower() .. " " .. r.card:lower()
    end
  end
  return nil
end

-- basher/010 calls this when a tower joker's draw ends: "answered" (Confirm), "rejected" or "lapsed".
function ataxiaBasher_towerJokerDone(joker, card, how)
  jokerResult("joker " .. tostring(joker), joker, card, how)
end

local function finish(try, how, balUp)
  ataxiaTemp.cardIdle = nil
  local name = try.name
  if name == "diamond" then
    if how == "answered" then
      stamps().diamondCracks = (tonumber(stamps().diamondCracks) or 0) + 1
      ataxiaTemp.diamondSession = (tonumber(ataxiaTemp.diamondSession) or 0) + 1
      if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
      say("DIAMOND -- " .. tostring(try.preyName) .. " came; the basher takes it (crack "
        .. stamps().diamondCracks .. " of " .. DIAMOND_CRACKS .. ").")
    else
      ataxiaTemp.diamondSession = (tonumber(ataxiaTemp.diamondSession) or 0) + 1
      sessionOff("diamond", "no elemental came in " .. DIAMOND_WAIT .. " s after CRACK DIAMOND; no target, the walk goes on")
    end
  elseif name == "telar" then
    ataxiaTemp.telarDone = ataxiaTemp.telarDone or {}
    ataxiaTemp.telarDone[try.area or ""] = true
    ataxiaTemp.telarWant = nil
    if how == "rejected" then
      say("TELAR -- refused: the card has no charge (the game says so); skipped for this hunt.")
    elseif how == "lapsed" and balUp then
      sessionOff("telar", "no answer to the draw in " .. CARD_WAIT .. " s with our balance up")
    end
  elseif name:find("^joker ") then
    jokerResult(name, try.joker, try.card, how)
  elseif name == "deathscall" then
    stamps().deathscall = now()
    if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
    ataxiaTemp.deathsCallRerun = true
    say("DEATH'S CALL -- " .. (how == "ran" and "blown" or "no sign it ran (its lines are not captured)")
      .. "; the path runs again.")
  end
end

-- Ask on every pass through the no-target branch of tryAttack, before the walk. A reason while a try
-- holds the walk, or nil (walk on). Never in a fight: tryAttack calls it only when no target is left.
function ataxiaBasher_clearRoomHold()
  ataxiaTemp = ataxiaTemp or {}
  local try = ataxiaTemp.cardIdle
  if try then
    if roomNum() ~= try.room then
      -- We left the room (a flee) while the try ran. It counts as a try: the diamond's for this session, the
      -- bugle's for its 2 h (we cannot know that it did not run); a card's answer still stamps it.
      ataxiaTemp.cardIdle = nil
      if try.name == "diamond" then ataxiaTemp.diamondSession = (tonumber(ataxiaTemp.diamondSession) or 0) + 1 end
      if try.name == "deathscall" then stamps().deathscall = now() end
      return skip(try.name, "we left the room while its try ran")
    end
    if try.name == "diamond" then
      local here = (ataxia and ataxia.denizensHere) or {}
      for id, nm in pairs(here) do
        if not try.seen[id] and isElemental(nm) and not (ataxiaBasher_isOwnDenizen and ataxiaBasher_isOwnDenizen(nm))
          and count((ataxia and ataxia.playersHere) or {}) == 0 then
          try.preyName = nm
          ataxiaTemp.diamondPrey = { id = id, name = nm, room = try.room, at = now() }
          finish(try, "answered")
          return "the diamond's elemental is here: " .. tostring(nm)
        end
      end
      local how, balUp = tryStep(try, DIAMOND_WAIT)
      if how == "lapsed" then finish(try, "lapsed", balUp); return nil end
      return "CRACK DIAMOND: waiting for the elemental"
    end
    local key = try.joker or try.card
    if refusedSince(key, try.at) then finish(try, "rejected"); return nil end
    local answered = key and tonumber((ataxiaTemp.mnemLdeckAt or {})[key])
    if answered and answered >= try.at then finish(try, "answered"); return nil end
    local wait = try.name == "deathscall" and BUGLE_WAIT or CARD_WAIT
    local how, balUp = tryStep(try, wait)
    if how == "ran" then finish(try, "ran"); return nil end
    if how == "lapsed" then finish(try, "lapsed", balUp); return nil end
    return tostring(try.cmd) .. ": waiting for its answer"
  end

  -- The diamond's elemental is still here and alive: wait for the basher to take it.
  local preyId, preyName = ataxiaBasher_diamondPreyTarget()
  if preyId then return "the diamond's elemental is here: " .. tostring(preyName) end

  for _, pick in ipairs({ jokerPick, telarPick, diamondPick }) do
    local name, cmd, fields = pick()
    if name then
      -- The gate is asked only when a rule wants to fire (review LOW).
      if ataxiaBasher_riderGate then
        local ok, no = ataxiaBasher_riderGate()
        if not ok then return skip(name, tostring(no)) end
      end
      if name == "telar" then fields.area = areaName() end
      startTry(name, cmd, fields)
      local W = ataxiaWhy
      if W and W.pick then W.pick(name, "a clear room: %s", cmd) end
      return cmd .. ": sent"
    end
  end
  return nil
end

-- THE DEATH'S CALL at the end of an area path (genrunning/004 ataxiaBasher_nextRoom, where the path is empty).
-- "hold" (the bugle's try runs; do not stop yet), "rerun" (run the path again), or nil (stop as before).
function ataxiaBasher_deathsCallAtPathEnd()
  if ataxiaTemp.deathsCallRerun then
    ataxiaTemp.deathsCallRerun = nil
    return "rerun"
  end
  if ataxiaTemp.cardIdle and ataxiaTemp.cardIdle.name == "deathscall" then return "hold" end
  if not ataxiaBasher_cardRuleOn("deathscall") then return nil end
  if not ataxiaBasher.areabash or ataxiaBasher.manual then return scope("deathscall", "not an area hunt") end
  if ataxiaBasher.inMnemosyne then return scope("deathscall", "inside the tower") end
  local list = ataxiaBasher.targetList and ataxiaBasher_areaKey and ataxiaBasher.targetList[ataxiaBasher_areaKey()]
  if not list then return skip("deathscall", "this area has no target list") end
  local last = tonumber(stamps().deathscall)
  if last and now() - last < BUGLE_CD then
    say("DEATH'S CALL -- on its 2 h cooldown (" .. math.ceil((BUGLE_CD - (now() - last)) / 60) .. " min left); the hunt ends.")
    return nil
  end
  if ataxiaBasher_riderGate then
    local ok, no = ataxiaBasher_riderGate()
    if not ok then return skip("deathscall", tostring(no)) end
  end
  startTry("deathscall", "blow bugle")
  return "hold"
end

-------------------------------------------------------------------------------
-- THE HORN, a rider round in the fight (basher/001, after the Nicator card). The command, or nil.
-------------------------------------------------------------------------------
local function hornSkip(why, kind) return skip("horn", why, kind) end

-- Is the target a boss or a dangerous mob? In the tower: this ripple's boss (ataxiaBasher_targetIsBoss).
-- Outside: the player's danger list (`bash danger`, ataxiaBasher.dangerList) or the boss list
-- (ataxiaBasher.bloodMaidenBosses).
local function hornWorthy(name)
  if ataxiaBasher.inMnemosyne then
    return ataxiaBasher_targetIsBoss and ataxiaBasher_targetIsBoss() or false
  end
  if type(name) ~= "string" then return false end
  if ataxiaBasher.dangerList and ataxiaBasher.dangerList[name] then return true end
  if ataxiaBasher.bloodMaidenBosses and ataxiaBasher.bloodMaidenBosses[name] then return true end
  return false
end

function ataxiaBasher_hornType(name)
  if type(name) ~= "string" then return nil end
  local t = rules().hornTypes
  return t and t[name:lower()] or nil
end

function ataxiaBasher_hornPick()
  if not ataxiaBasher_cardRuleOn("horn") then return nil end
  local t = now()
  local last = tonumber(stamps().horn)
  if last and t - last < HORN_CD then return hornSkip("on its 1 h cooldown", "cooldown") end
  local name = secondTarget
  if not hornWorthy(name) then return hornSkip("the target is no boss and not on the danger list", "not worthy") end
  local lead, who = ataxiaBasher_weLead()
  if not lead then return hornSkip(who, "not leading") end
  local kind = ataxiaBasher_hornType(name)
  if not kind then
    ataxiaTemp.hornAsked = ataxiaTemp.hornAsked or {}
    if not ataxiaTemp.hornAsked[name] then
      ataxiaTemp.hornAsked[name] = true
      say("HORN -- no denizen type known for " .. tostring(name) .. ": bash cards horntype <type> (e.g. undead).")
    end
    return hornSkip("no denizen type known for " .. tostring(name), "no type")
  end
  -- ONE send, only with balance and equilibrium up, so it runs at once and no queued round can delete it
  -- (review of 2026-12-07, M3: the replay in the attack round could spend boss rounds). The hour is stamped at
  -- the send: a lost horn costs little. No cooldown or refusal line of the horn is captured to stamp on instead.
  -- The round's rider gate asks only the ACTIVE escape (ataxia_escapeOwnsEq(true)). The horn also waits while we are
  -- dying fast or the player's escape waits to leave (the full question, mnemosyne/009; second review of 2026-12-07).
  if ataxia_escapeOwnsEq then
    local okE, owns, ownWhy = pcall(ataxia_escapeOwnsEq)
    if okE and owns then return hornSkip("the escape goes first: " .. tostring(ownWhy), "escape") end
  end
  local bal, eq = bodyState()
  if bal ~= true or eq == false then return hornSkip("waits for balance and equilibrium to send it once", "waiting") end
  stamps().horn = t
  if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
  local cmd = "blow horn at " .. kind
  send(cmd)
  say("HORN -- " .. cmd .. " (once; the next in 1 h).")
  return cmd
end

-------------------------------------------------------------------------------
-- THE CRUMPLED MAP (manual; alias lvmap). UNFURL, then TOUCH a place after the 4 s our mapper's universe
-- route waits. The command words are INFERRED (UNFURL MAP; TOUCH <place> from the universe tarot), and no
-- line is captured: the cooldown is stamped at the send, and a refusal is the game's own text on the screen.
-------------------------------------------------------------------------------
function ataxia_mapEscape(place)
  ataxiaTemp = ataxiaTemp or {}
  if type(place) == "string" and place ~= "" then
    rules().mapPlace = place:lower()
    if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
  end
  place = rules().mapPlace
  if not place then
    say("MAP -- no place set: lvmap <place> (a universe place, e.g. newthera).")
    return false
  end
  local last = tonumber(stamps().map)
  if last and now() - last < MAP_CD then
    say("MAP -- sent " .. math.floor((now() - last) / 60) .. " min ago; its cooldown is 1 h. Sending anyway (you asked).")
  end
  stamps().map = now()
  send("unfurl map")
  if ataxiaTemp.mapTouchTimer and killTimer then pcall(killTimer, ataxiaTemp.mapTouchTimer) end
  ataxiaTemp.mapTouchTimer = tempTimer(MAP_TOUCH_DELAY, function()
    ataxiaTemp.mapTouchTimer = nil
    send("touch " .. place)
  end)
  say("MAP -- UNFURL MAP, then TOUCH " .. place .. " in " .. MAP_TOUCH_DELAY .. " s.")
  return true
end

-- From the lock heartbeat (can(x)/003 ataxia_lockBreakHeartbeat): an echo when we are softlocked or worse
-- (ataxia_lockStage() >= 2, the existing stages, unchanged) and the map is off cooldown. Never a send.
function ataxia_mapEscapeEcho()
  if not ataxiaBasher_cardRuleOn("mapecho") then return false end
  if ataxiaBasher and ataxiaBasher.enabled then return false end
  if not ataxia_lockStage then return false end
  local stage = ataxia_lockStage()
  if stage < 2 then return false end
  local t = now()
  local last = tonumber(stamps().map)
  if last and t - last < MAP_CD then return false end
  if t - (tonumber(ataxiaTemp.mapEchoAt) or -math.huge) < MAP_ECHO_GAP then return false end
  ataxiaTemp.mapEchoAt = t
  local place = rules().mapPlace or "<place>"
  if leviEcho then
    leviEcho("lock", "MAP READY -- locked (stage " .. stage .. "); the crumpled map is off cooldown: lvmap " .. place)
  end
  return true
end

-------------------------------------------------------------------------------
-- `bash cards`: the rules, their settings and state.
-------------------------------------------------------------------------------
function ataxiaBasher_cardRulesStatus()
  local out = function(s) if cecho then cecho("\n" .. s) else print(s) end end
  out("<white>Card and talisman rules<reset> (bash cards <rule> on|off):")
  for _, r in ipairs(ataxiaBasher_CARD_RULES) do
    local on = ataxiaBasher_cardRuleOn(r.key)
    local note = gaveUp(r.key) and (" <indian_red>FAILED<reset> <grey>" .. tostring(gaveUp(r.key)) .. "<reset>") or ""
    out("  <cyan>" .. r.key .. "<reset> " .. (on and "<green>ON<reset>" or "<grey>OFF<reset>") .. "  <grey>" .. r.what .. "<reset>" .. note)
  end
  out("  diamond: <white>" .. (tonumber(stamps().diamondCracks) or 0) .. "<reset> of " .. DIAMOND_CRACKS
    .. " cracks used; health <white>" .. num("diamondHp") .. "%<reset>, mana <white>" .. num("diamondMp")
    .. "%<reset>, <white>" .. num("diamondPerSession") .. "<reset> per session")
  local lead, who = ataxiaBasher_weLead()
  out("  horn: " .. (lead and ("<green>we lead<reset> (" .. tostring(who) .. " is here)") or ("<grey>" .. tostring(who) .. "<reset>"))
    .. " <grey>(type GROUP to arm the horn: its \"You are leading a group\" line counts for 30 min)<reset>")
  local types = {}
  for k, v in pairs(rules().hornTypes or {}) do types[#types + 1] = k .. " = " .. v end
  table.sort(types)
  out("  horn types: " .. (#types > 0 and ("<white>" .. table.concat(types, "; ") .. "<reset>") or "<grey>NONE<reset> (bash cards horntype <type>)"))
  out("  map place: " .. (rules().mapPlace and ("<white>" .. rules().mapPlace .. "<reset>") or "<grey>NONE<reset> (lvmap <place>)"))
  out("  out of the tower: matic " .. tostring(ataxiaBasher_mnemLdeckOutside and ataxiaBasher_mnemLdeckOutside("Matic"))
    .. ", seasone " .. tostring(ataxiaBasher_mnemLdeckOutside and ataxiaBasher_mnemLdeckOutside("Seasone"))
    .. ", xylthus " .. tostring(ataxiaBasher_mnemLdeckOutside and ataxiaBasher_mnemLdeckOutside("Xylthus"))
    .. ", covenant " .. tostring(ataxiaBasher_mnemLdeckOutside and ataxiaBasher_mnemLdeckOutside("Covenant"))
    .. "; icosse (tower) " .. tostring(ataxiaBasher.mnemLdeck and ataxiaBasher.mnemLdeck.icosse == true))
end

-- `bash cards <key> on|off`, and the values. True when it understood the words.
function ataxiaBasher_cardRulesCommand(word, rest)
  word = word and word:lower() or nil
  rest = rest and rest:gsub("^%s+", ""):gsub("%s+$", "") or nil
  if not word or word == "" then ataxiaBasher_cardRulesStatus(); return true end
  local onoff = rest and rest:lower()
  local function set(tbl, key, label)
    if onoff ~= "on" and onoff ~= "off" then say("bash cards " .. label .. " on|off"); return true end
    tbl[key] = (onoff == "on")
    if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
    say(string.upper(label) .. " -- " .. (onoff == "on" and "ON" or "OFF") .. ".")
    return true
  end
  for _, r in ipairs(ataxiaBasher_CARD_RULES) do
    if word == r.key then return set(rules(), r.key, r.key) end
  end
  ataxiaBasher.mnemLdeck = ataxiaBasher.mnemLdeck or {}
  if word == "icosse" then return set(ataxiaBasher.mnemLdeck, "icosse", "icosse") end
  for _, card in ipairs({ "matic", "seasone", "xylthus", "covenant" }) do
    if word == card then
      ataxiaBasher.mnemLdeck.outside = ataxiaBasher.mnemLdeck.outside or {}
      return set(ataxiaBasher.mnemLdeck.outside, card, card .. " outside the tower")
    end
  end
  if word == "horntype" then
    local name = secondTarget
    if type(name) ~= "string" or name == "" then say("HORN -- no target: target the denizen first."); return true end
    if not rest or rest == "" then say("bash cards horntype <type>  (the type of " .. name .. ")"); return true end
    rules().hornTypes[name:lower()] = rest:lower()
    if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
    say("HORN -- " .. name .. " is " .. rest:lower() .. ".")
    return true
  end
  if word == "diamondhp" or word == "diamondmp" or word == "diamondsession" then
    local n = tonumber(rest)
    if not n or n < 0 then say("bash cards " .. word .. " <number>"); return true end
    local key = (word == "diamondhp" and "diamondHp") or (word == "diamondmp" and "diamondMp") or "diamondPerSession"
    rules()[key] = n
    if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
    say(word .. " -- " .. n .. ".")
    return true
  end
  if word == "verbose" then return set(rules(), "verbose", "verbose") end
  -- A new diamond: the saved crack count belongs to the profile, not to the item, so a second diamond needs it back at 0
  -- (saved-data review, 2026-12-07).
  if word == "diamondreset" then
    local was = tonumber(stamps().diamondCracks) or 0
    stamps().diamondCracks = 0
    if ataxia_saveSettings then pcall(ataxia_saveSettings, false) end
    say("diamondreset -- the crack count was " .. was .. ", now 0 of " .. DIAMOND_CRACKS .. ".")
    return true
  end
  say("bash cards: unknown word " .. word .. ". bash cards shows the rules.")
  return false
end
