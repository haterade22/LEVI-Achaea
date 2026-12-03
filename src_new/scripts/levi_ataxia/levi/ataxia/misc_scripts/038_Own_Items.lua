--[[mudlet
type: script
name: Own Items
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

---------------------------------------------------------------------------
-- What is the maintainer's own, and what everybody else gets (v4.7.568)
--
-- The package was written on one character, and some of that character's things stood in the code as
-- constants: the two items a Magi wields, the pack and the hat the gold goes into, the city we run to
-- when a player attacks us on a hunt. Other people install this package too. For them each of those
-- was a refused command, or a walk to a city that is not theirs.
--
-- Each thing is now asked for here. The order is always the same: what the player has set, then (for
-- Leviticus only) the constant from before, then a word that fits everybody. Do not write an item ID
-- or a city into a new script. Add a question here.
---------------------------------------------------------------------------
local LEVITICUS = {
  wings = "say *mhaldorian Duanatharan.",
  frost = "bracers417868", flame = "bracers151113", -- Bracers of Frost (ICEWALL), of Flame (melts it)
  staff = "staff569815", shield = "shield45368", -- the Magi wield rule (maintainer, 2026-11-30; mage/004)
  scythe = "scythe20431", flail = { "flail343168", "flail408566" }, morningstar = { "morningstar511732", "morningstar511735" },
  bastard = "bastard405364", warhammer = "warhammer109410", longsword = "longsword441711",
  goldPack = "pack436363", goldHat = "tophat", city = "Mhaldor",
}

function ataxia_isMaintainer()
  local c = gmcp and gmcp.Char
  return ((c and c.Name and c.Name.name) or (c and c.Status and c.Status.name)) == "Leviticus"
end

--- The two items a Magi holds: staff (left hand), shield (right hand).
-- Set with `ataxia setup weapons set staff <id>` and `... set shield <id>`. The word "none" in a slot
-- means "leave that hand alone", and gives nil here.
--   * `magi.staff` / `magi.shield` come first. For everybody else Leviticus's two ids there mean "not set":
--     the version before v4.7.568 wrote them, and they stay in memory over a SYSUPDATE.
--   * For Leviticus the two items come before the weapon slots. The weapon scan puts the staff with the most
--     damage in the slot `staff`, and the rule is "we should always be wielding these two things".
function ataxia_magiHands()
  local w = (ataxia and ataxia.settings and ataxia.settings.weapons) or {}
  local m = type(magi) == "table" and magi or {}
  local function hand(slot)
    local set, known = m[slot], LEVITICUS[slot]
    if ataxia_isMaintainer() then return set or known end
    if set == known then set = nil end
    return set or w[slot] or slot
  end
  local staff, shield = hand("staff"), hand("shield")
  return staff ~= "none" and staff or nil, shield ~= "none" and shield or nil
end

--- The Depthswalker's scythe: `dwscythe <id>` or the weapon slot, else the word.
function ataxia_scythe()
  local c = type(depthswalker) == "table" and depthswalker.config or {}
  local w = (ataxia and ataxia.settings and ataxia.settings.weapons) or {}
  return c.scytheId or (ataxia_isMaintainer() and LEVITICUS.scythe) or w.scythe or "scythe"
end

--- The mapper is a package of its own. Without it every `mmp.pause("off")` and `mmp.speedWalkCounter < 1`
-- of the basher, the flee and the harvester stopped with a Lua error, so F3 did nothing (v4.7.568). Called
-- when our settings are loaded and at login: every package of the profile is there by then, and a mapper
-- that is there is not touched. Returns true when there is none.
function ataxia_mapperStub()
  if type(mmp) ~= "table" then mmp = {} end
  if mmp.startup then return false end
  mmp.speedWalkCounter = tonumber(mmp.speedWalkCounter) or 0
  mmp.pause = mmp.pause or function() end
  return true
end

--- The words that make a pair of wings lift us out of the room, or nil when we know of no wings. The
-- mapper's own settings say which pair a player has (`mconfig duanathar on` for eagle wings, `mconfig
-- duanatharan on` for atavian wings).
function ataxia_wings()
  if ataxia_isMaintainer() then return LEVITICUS.wings end
  local has = type(mmp) == "table" and mmp.settings or {}
  return has.duanatharan and "say duanatharan" or has.duanathar and "say duanathar" or nil
end

--- The bracers that raise an icewall ("frost") or melt one ("flame"), or nil when we hold none.
-- `set` is the id in the swarm's settings. It holds Leviticus's id in every save from before v4.7.568, so
-- for another player that id means "not set", and the artefact list decides (ARTEFACT POWER LIST OWNED,
-- misc_scripts/033; `aconfig artefact scan` reads it again).
function ataxia_bracers(kind, set)
  local known = LEVITICUS[kind]
  if ataxia_isMaintainer() then return set or known end
  if set and set ~= known then return set end
  local own = ataxia_artefact and ataxia_artefact(kind == "frost" and "frost_mastery" or "fire_mastery")
  return own and tonumber(own.id) and ("bracers" .. own.id) or nil
end

--- The container for gold in the basher's rounds: `ataxia setup basher goldpack <id>`.
function ataxia_goldPack()
  return (ataxiaBasher and ataxiaBasher.goldPack) or (ataxia_isMaintainer() and LEVITICUS.goldPack) or "pack"
end

--- The commands that pick gold up outside a round (a step with gold in the room, a corpse that spills
-- it). `aconfig goldgrab <commands>` sets them.
function ataxia_goldGrab(sp)
  sp = sp or (ataxia and ataxia.settings and ataxia.settings.separator) or ";"
  if ataxia_isMaintainer() then return "get gold" .. sp .. "put gold in " .. LEVITICUS.goldHat end
  return ataxia_goldCommand(sp)
end

--- `aconfig goldgrab`, or (with none set) gold into the pack. 002_Check_For_Any_Missing_Variables writes
-- "get gold;put gold in pack" into every profile, so for that text the container of `ataxia setup basher
-- goldpack` decides: else a player who set it had the rounds use it and nothing else.
function ataxia_goldCommand(sp)
  sp = sp or (ataxia and ataxia.settings and ataxia.settings.separator) or ";"
  local cmd = ataxia and ataxia.settings and ataxia.settings.goldcommand
  if cmd and (cmd ~= "get gold" .. sp .. "put gold in pack" or ataxia_isMaintainer()) then return cmd end
  return "get gold" .. sp .. "put gold in " .. ataxia_goldPack()
end

--- The two weapons of a Dual Blunt knight, left and right: kind "flail" or "morningstar" (slots flail1, flail2
-- and mstar1, mstar2). Without a kind: what goes back in the hands when the game says that we hold none
-- (trigger 213), the flails of Leviticus or the slots mstar1 and mstar2.
function ataxia_bluntWeapons(kind)
  if ataxia_isMaintainer() then
    local own = LEVITICUS[kind or "flail"]
    return own[1], own[2]
  end
  local slot = kind == "flail" and "flail" or "mstar"
  return ataxia.getWeapon(slot .. "1"), ataxia.getWeapon(slot .. "2")
end

--- The two wields of a Dual Blunt round: ataxia_bluntWield("morningstar") for a pair, or one kind for each
-- hand, ataxia_bluntWield("flail", "morningstar"). `sp` joins the two commands (";").
function ataxia_bluntWield(left, right, sp)
  local l = ataxia_bluntWeapons(left)
  local _, r = ataxia_bluntWeapons(right or left)
  return "wield left " .. l .. (sp or ";") .. "wield right " .. r
end

--- One sword or hammer of a knight, "bastard", "warhammer" or "longsword": the weapon slot of that name, then
-- Leviticus's own, then the word.
function ataxia_ownWeapon(kind)
  local w = (ataxia and ataxia.settings and ataxia.settings.weapons) or {}
  return w[kind] or (ataxia_isMaintainer() and LEVITICUS[kind]) or kind
end

--- The wield of a two-handed knight, "bastard" or "warhammer". `wipe` also wipes the old venom off it.
function ataxia_twoHandWield(kind, wipe)
  local id = ataxia_ownWeapon(kind)
  return "wield " .. id .. (wipe and (";wipe " .. id) or "")
end

--- Our own city as the game names it ("Mhaldor (3)" is Mhaldor), or nil for a rogue.
function ataxia_homeCity()
  local c = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.city
  c = type(c) == "string" and c:gsub("%s*%b()%s*$", ""):gsub("^%s+", "") or ""
  if c == "" or c:lower() == "none" then return ataxia_isMaintainer() and LEVITICUS.city or nil end
  return c
end
