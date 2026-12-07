--[[mudlet
type: script
name: Duplicate Items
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

-- DUPLICATE ITEMS (v4.7.570): which promotional items we hold twice and do not need twice.
--
-- User (2026-12-03): "We get a lot of duplicated stuff we already have and we need a system to
-- identify the items that don't stack (like artefacts, I dont need 3 lyres [...]) or highlight the
-- extras and I will run the commands normally". So this REPORTS ids. By itself it never trades,
-- gives or drops anything. Since v4.7.585 (the user: "Can I get a button [...] to trade it in?") each extra
-- has a [trade] link: one click shows the value, and a second click, on [CONFIRM], trades.
--
-- What we hold comes from GMCP: Char.Items.Inv, then Char.Items.Contents for each container (flag
-- "c"; its answer is a Char.Items.List with location "rep<id>").
--
-- Three answers for an item:
--   EXTRA  another item we hold gives the same artefact power at the SAME level (the user, 2026-12-03:
--          "an exactly match according to artefact power"; a level 1 is no copy of a level 3; "Artefact
--          effects for similar artefacts don't combine or stack. The best item rules.",
--          docs/artefacts-reference.md), or it is a second copy of a one-only item (UNIQUE, or marked
--          by the player with `stocklog extra <item>`).
--   CHECK  a second copy of a stocking or catalog item, and nothing says if a second one is useful.
--          The player decides once: `stocklog keep <item>` or `stocklog extra <item>`.
--   silent consumables, commodities and collections (STACKS), `keep` items, all else we carry.
--
-- A stocking gives many artefacts under another name ("Ironbeard's armband" is an Armband of Celerity).
-- The game's ARTEFACT LIST has the original name; the item catalog keeps it (`catalog quick`), and THEMED
-- has the ones we saw. The item then counts as its original (v4.7.582).
--
-- An item that ARTEFACT POWER LIST OWNED names (misc_scripts/033) holds a power, so it is never an
-- extra: a power can sit on an item whose name says nothing about it.

ataxiaTemp = ataxiaTemp or {}
ataxiaDuplicates = ataxiaDuplicates or {}
local D = ataxiaDuplicates

local TIMEOUT = 5         -- seconds to wait for the lists
local CHECK_TIMEOUT = 2   -- the same before a trade: an open container answers in about 0.1 s
local CONFIRM_FOR = 60    -- seconds that a [CONFIRM] link is good
local AFTER_STOCKING = 3  -- seconds after the last stocking, so a row of openings gives one report

-- The game's own power names (kb/raw/artefacts, one file for each; the last three rows: the "Artefact
-- power" lines of kb/raw/help/19.10.*). An item_catalog entry whose
-- power is not here (an earring of Sinope, a vial, a paragon) makes no claim about stacking.
D.POWERS = {}
for p in ([[anti_spying anti_web battlerage_decay bomb_duplication breathe_underwater celerity
  class_switch_reduction conceal_illusions constitution criticals dash desert_sorcerer dexterity
  elemental_resistances endurance_regen enhanced_shin entourage_flight falcon_self_sufficiency
  faster_commune faster_eq faster_inscribe faster_mindlock fire_mastery fluid_expansion flying
  frost_mastery gold_attractor grasping_death hand_to_hand health_regen health_sip illusion
  insidious_gaze intelligence jars_capacity jester_props leap lifevision magic_damage magic_defence
  mana_regen mana_sip mindprint_capacity mine_capacity monk_switch primordial_fury pure_song
  quickmount rapid_resonation reduced_endurance reserves resilient_miriads rift_expand shin_drain
  silent_telepathy sorcerous_insight sphinx stability strength surging_waves swift_runes swiftcurse
  symphonic_master tekura_accuracy totems trapmaster tuning unending_avalanche unyielding_stone
  water_sketch weaponmastery_spec weaving_mastery willpower_regen wormholes
  banking battlerage_support burrow dauntless directory lastlogin lifevision outfit_expansion pacing
  portal_identify reduce_mana remote_seafaring shroud sting suppression sustenance swift_predator
  tinkering whitesight]]):gmatch("%S+") do
  D.POWERS[p] = true
end

-- One is enough. The lyre: the user's word (2026-12-03: "I dont need 3 lyres"), and HELP: STRUM it for the
-- prismatic barrier. The tome: HELP says only READ it, for how much of an area we explored.
D.UNIQUE = { ["lasallian lyre"] = true, ["explorer's tome"] = true }

-- Name in our hands -> original name, from the game's ARTEFACT LIST (2026-12-03).
D.THEMED = { ["ironbeard's armband"] = "armband of celerity", ["halfling's hood"] = "anake's hood",
  ["shimmering multitude of silver mayan bracelets"] = "mayan bracelets",
  ["reindeer wrangler's boomerang"] = "deep red boomerang" }

-- Weapons: how many of ONE name we need (the user, 2026-12-03). Two of each weapon that is wielded in
-- pairs, one of each other. A staff is not here: each is made for one class, so the player decides.
D.WEAPONS = { flail = 2, morningstar = 2, scimitar = 2, stiletto = 2, battleaxe = 2,
  longsword = 1, bastard = 1, sword = 1, warhammer = 1, rapier = 1, dagger = 1, daegger = 1, scythe = 1,
  bow = 1, fang = 1, blackjack = 1, lash = 1 }
-- Named weapons whose name does not say the kind (kinds: item_catalog/002).
D.NAMED = { ["hellforge hammer"] = "warhammer", ["soulpiercer"] = "rapier", ["gattan'lier's hunger"] = "dagger",
  ["elentari's scourge"] = "lash" }

-- Ladders of one thing (vNEXT): a LOWER rung is an extra when we hold a HIGHER rung of the same line (the
-- user, 2026-12-07, a Lupine bow and a ranger's bow: "our lupine is already level 3 bow and ranger is level
-- 1"). Only lines that the game's own HELP states; the level is the rung's place, lowest first. Names are
-- matched as whole words in the lower-case name, so a decorated name ("an elegantly appointed ranger's bow")
-- counts. Not here: stilettos and javelins (throwing weapons, wielded in pairs: a mix may be wanted).
--   bow:    kb/raw/help/19.10.2_offensive-artefacts.txt:68-78 (7%, 14%, 22% faster than a standard bow)
--   quiver: kb/raw/help/19.10.2_offensive-artefacts.txt:80-90 ("holds more arrows than a dragonskin quiver", ...)
--   wings:  kb/raw/help/19.10.2_offensive-artefacts.txt:240-245 ("An enhanced version of the Eagle's Wings")
-- Levels UNDER ONE POWER (a staff of illusion, level 1, and a Shar'ilian lightspire, level 2) come from
-- the power list and the catalog's tier, below.
D.LINES = {
  bow    = { "ranger's bow", "velocity bow", "lupine bow" },
  quiver = { "dragonskin quiver", "atlantian quiver", "moon-bright quiver" },
  wings  = { "eagle's wings", "atavian wings" },
}

-- Does the plain text `p` stand in `n` as whole words?
local function hasWords(n, p)
  local from = 1
  while true do
    local a, b = n:find(p, from, true)
    if not a then return false end
    if not n:sub(a - 1, a - 1):find("[%w]") and not n:sub(b + 1, b + 1):find("[%w]") then return true end
    from = a + 1
  end
end

-- line, level of a normal name, or nil
function ataxiaDuplicates_tier(n)
  local all = {}   -- a fixed order: the longest name first, then by name
  for line, rungs in pairs(D.LINES) do
    for level, text in ipairs(rungs) do all[#all + 1] = { text = text, line = line, level = level } end
  end
  table.sort(all, function(a, b)
    if #a.text ~= #b.text then return #a.text > #b.text end
    return a.text < b.text
  end)
  for _, r in ipairs(all) do
    if hasWords(n, r.text) then return r.line, r.level end
  end
  return nil
end

-- More than one is normal: spent, collected or used up. Lua patterns on the normal name.
D.STACKS = {
  "^scintillating gem of ", "tickets?$", "^group of ", "^%d+ ", "mayan crown", "clay chip",
  "stone of wonder", "vial$", "^phial of ", "lucrescent nut", "sparkling snow", "glittering mud",
  "glitter bomb", "unusual hourglass", "shard of enamel", "sigil$", "earring of sinope", "token$",
  "voucher$", "^playing card", "baalzadeen lantern$", "pack$", "^wooden box of parts$", "stocking$", "giftbag", "giftbox", "cache$", "talisman piece",
}

local function echo(msg) if ataxiaEcho then ataxiaEcho(msg) end end

-- "a pair of Mayan Bracelets" -> "mayan bracelets"
function ataxiaDuplicates_norm(name)
  local n = tostring(name or ""):lower():gsub("^%s+", ""):gsub("[%s%.]+$", "")
  n = n:gsub("^the ", ""):gsub("^an? ", ""):gsub("^pair of ", ""):gsub("^set of ", "")
  return n
end
local norm = ataxiaDuplicates_norm

-- The catalog entry of exactly this name. itemCatalog.lookup also takes a part of a name, which
-- would call a customised or a different item a copy.
local function known(n)
  local kb = type(itemCatalog) == "table" and itemCatalog.kb
  return type(kb) == "table" and (kb[n] or kb["pair of " .. n]) or nil
end

-- The normal original name of an item that has another name now, or nil.
local function original(it)
  local items = type(itemCatalog) == "table" and itemCatalog.items
  local rec = type(items) == "table" and items[tonumber(it.id)]
  local o = type(rec) == "table" and rec.originalName
  if type(o) == "string" and o ~= "" and o ~= "N/A" then return norm(o) end
  return D.THEMED[norm(it.name)]
end

-- The player's marks, saved with the stocking totals: { [normal name] = "keep" | "extra" }
local function marks()
  local data = type(ataxiaStockings) == "table" and ataxiaStockings.data
  if type(data) ~= "table" then return {} end
  data.marks = data.marks or {}
  return data.marks
end

local function fromStocking(n)
  local data = type(ataxiaStockings) == "table" and ataxiaStockings.data
  for name in pairs(type(data) == "table" and data.items or {}) do
    if norm(name) == n then return true end
  end
  return false
end

local function weaponNeed(n)
  if D.NAMED[n] then return D.WEAPONS[D.NAMED[n]] end
  for word in n:gmatch("%a+") do           -- whole words: an "elbow" is no bow
    if D.WEAPONS[word] then return D.WEAPONS[word] end
  end
  return nil
end

-- "keep", "extra", "power" (and the catalog entry), "weapon" (and how many we need), "check", "stack",
-- or nil for all else.
local function classOf(n)
  local mark = marks()[n]
  if mark then return mark end
  local e = known(n)
  if e and D.POWERS[e.power] then return "power", e end
  if D.UNIQUE[n] then return "extra" end
  for _, p in ipairs(D.STACKS) do
    if n:find(p) then return "stack" end
  end
  if e or fromStocking(n) then
    local need = weaponNeed(n)
    if need then return "weapon", need end
    return "check"
  end
  return nil
end

-- The kind, its detail, and the normal name that gave it. `orig`: the original name, or nil. The name in
-- our hands decides first; the original decides when that name says nothing, or when it has a power or is
-- a one-only item.
function ataxiaDuplicates_class(name, orig)
  local n = norm(name)
  local kind, detail = classOf(n)
  if orig and orig ~= n and (kind == nil or kind == "check") then
    local k, d = classOf(orig)
    if k and (kind == nil or marks()[orig] or k == "power" or k == "extra") then
      kind, detail, n = k, d, orig
    end
  end
  if kind == "stack" then return nil end
  return kind, detail, n
end

-- "Backpacks dont count in this" (the user, 2026-12-03): no pack is an extra, and no pack is read.
local function isPack(it)
  return norm(it.name):find("pack$") ~= nil or (original(it) or ""):find("pack$") ~= nil
end

local function inUse(it)
  return type(it.attrib) == "string" and it.attrib:find("[wlL]") ~= nil
end

-- The copy to keep comes first: the one that holds a power, then the one we wear or wield, then the
-- oldest (lowest id).
local function better(a, b)
  if a.holds ~= b.holds then return a.holds end
  if a.used ~= b.used then return a.used end
  return a.id < b.id
end

-- `items`: { { id, name, attrib, where }, ... }. Returns { extra = {...}, check = {...} }, each row
-- { name, items = { the ones too many }, keep = the one to keep, kept = { all to keep }, power = power
-- name or nil }.
function ataxiaDuplicates_find(items)
  local s = type(ataxia) == "table" and type(ataxia.settings) == "table" and ataxia.settings.artefacts
  local owned = type(s) == "table" and s.powers
  local holders = {}   -- id -> true, for each item the game names as the holder of a power
  local levels = {}    -- id -> { power = level }, the game's word for the holder
  for power, rec in pairs(type(owned) == "table" and owned or {}) do
    if type(rec) == "table" and tonumber(rec.id) then
      holders[tonumber(rec.id)] = true
      local id = tonumber(rec.id)
      levels[id] = levels[id] or {}
      levels[id][power] = tonumber(rec.level) or 1
    end
  end

  local groups, seen = {}, {}
  local function put(key, kind, power, it, level, need, line, label, unknown, markName)
    local mark = markName or key:match("^name:(.+)$")   -- the name that a keep or extra mark goes on
    groups[key] = groups[key] or { kind = kind, power = power, need = need or 1, mark = mark, list = {},
      line = line, label = label, level = level }
    if unknown then groups[key].unknown = true end
    local id = tonumber(it.id)
    for _, had in ipairs(groups[key].list) do if had.id == id then return end end
    table.insert(groups[key].list, { id = id, name = it.name, orig = original(it), where = it.where, level = level,
      holds = holders[id] == true, used = inUse(it) })
  end

  for _, it in ipairs(items) do
    local id = tonumber(it.id)
    if id and not seen[id] then
      seen[id] = true
      local kind, e, n = ataxiaDuplicates_class(it.name, original(it))
      local line, rung = ataxiaDuplicates_tier(norm(it.name))
      if line and kind ~= "keep" then
        put("line:" .. line .. ":" .. rung, "extra", nil, it, rung, 1, "line:" .. line, "the " .. line .. " line", nil, norm(it.name))
      elseif kind == "power" then
        local have = levels[id] and levels[id][e.power]
        local tier = tonumber(e.tier)
        -- An upgraded artefact keeps its name: a copy with the holder's name, whose holder has another level
        -- than the catalog's tier, can be at any level, so its level is not known.
        local rec = type(owned) == "table" and owned[e.power]
        local upgraded = not have and tier and type(rec) == "table" and tonumber(rec.id) ~= id
          and norm(rec.name) == norm(it.name) and (tonumber(rec.level) or 1) ~= tier
        local unknown = upgraded and "upgraded"   -- no tier at all is a power without levels: level 1
        local level = have or tier or 1
        put("power:" .. e.power .. ":" .. level .. (unknown and "?" or ""), "extra", e.power, it, level, 1,
          "power:" .. e.power, "the " .. e.power .. " power", unknown or nil)
      elseif kind == "weapon" then
        put("name:" .. n, "extra", nil, it, 1, e)
      elseif kind == "extra" or kind == "check" then
        put("name:" .. n, kind, nil, it, 1)
      end
    end
  end
  -- The game's own holder of a power counts under any name.
  for _, it in ipairs(items) do
    for power, level in pairs(levels[tonumber(it.id)] or {}) do
      local key = "power:" .. power .. ":" .. level
      if groups[key] then put(key, "extra", power, it, level) end
    end
  end

  -- A lower level of a line is an extra when a higher level of it is held (one that the player may keep).
  local top = {}
  for _, g in pairs(groups) do
    table.sort(g.list, better)
    if g.line and not g.unknown and (not top[g.line] or g.level > top[g.line].level) then top[g.line] = g end
  end
  for _, g in pairs(groups) do
    local t = g.line and top[g.line]
    if t and g.level < t.level then
      g.below, g.need = t, 0
      if g.unknown then g.kind = "check" end
    end
    if g.unknown and not g.below then g.need = #g.list end   -- its level is not known: never name it
  end

  local out = { extra = {}, check = {} }
  for _, g in pairs(groups) do
    local row = { name = g.list[1].name, keep = g.list[1], power = g.power, items = {}, kept = {},
      mark = g.mark }
    if g.below then
      local b = g.below.list[1]
      row.keep = b
      row.why = string.format("%s: %s of %s; you hold %s (level %d)%s", g.list[1].name,
        g.unknown and "level not known (PROBE it)" or ("level " .. g.level), g.label, b.name, g.below.level,
        g.unknown and "; an upgraded artefact keeps its name" or ", which is better")
    end
    for i = 1, #g.list do
      if i <= g.need then
        row.kept[i] = g.list[i]
      elseif not g.list[i].holds then row.items[#row.items + 1] = g.list[i] end
    end
    if #row.items > 0 then table.insert(out[g.kind], row) end
  end
  for _, rows in pairs(out) do
    table.sort(rows, function(a, b) return norm(a.name) < norm(b.name) end)
  end
  return out
end

-- ---------------------------------------------------------------------------------------------
-- The scan
-- ---------------------------------------------------------------------------------------------

local function finish()
  local s = ataxiaTemp.dupScan
  if not s then return end
  ataxiaTemp.dupScan = nil
  if s.timer and killTimer then killTimer(s.timer) end
  if not s.gotInv then
    echo("Duplicates: the game did not send the inventory, so nothing was compared. Try STOCKLOG EXTRAS again.")
    return
  end
  local unread = {}
  for _, name in pairs(s.pending) do unread[#unread + 1] = name end
  table.sort(unread)
  s.done(ataxiaDuplicates_find(s.items), unread, #s.items)
end

local function ask(msg) sendGMCP(msg) end

-- gmcp.Char.Items.List, while a scan runs.
function ataxiaDuplicates_onList()
  local s = ataxiaTemp.dupScan
  local l = gmcp and gmcp.Char and gmcp.Char.Items and gmcp.Char.Items.List
  if not s or type(l) ~= "table" then return end
  local where
  if l.location == "inv" then
    if s.gotInv then return end
    s.gotInv = true
  else
    local id = tostring(l.location or ""):match("^rep(%d+)$")
    if not id or not s.pending[id] then return end
    where = s.pending[id]
    s.pending[id] = nil
  end
  local asked = false
  for _, it in ipairs(l.items or {}) do
    if type(it) == "table" and it.id and it.name then
      s.items[#s.items + 1] = { id = it.id, name = it.name, attrib = it.attrib, where = where }
      local id = tostring(it.id)
      if type(it.attrib) == "string" and it.attrib:find("c", 1, true) and not s.asked[id]
          and not norm(it.name):find("top hat$")       -- HELP: a top hat never shows what is in it
          and not isPack(it) then
        s.asked[id], s.pending[id], asked = true, it.name .. " (" .. id .. ")", true
        ask("Char.Items.Contents " .. id)
      end
    end
  end
  if asked then send("\n", false) end   -- the game answers GMCP requests at the next input
  if s.gotInv and next(s.pending) == nil then finish() end
end

-- done(result, names of the unread containers, items read)
function ataxiaDuplicates_scan(done, timeout)
  if ataxiaTemp.dupScan then return false end
  ataxiaTemp.dupScan = { items = {}, pending = {}, asked = {}, done = done }
  ataxiaTemp.dupScan.timer = tempTimer(timeout or TIMEOUT, finish)
  ask("Char.Items.Inv")
  send("\n", false)
  return true
end

-- ---------------------------------------------------------------------------------------------
-- The report
-- ---------------------------------------------------------------------------------------------

local function place(it)
  if it.used then return "in use" end
  return it.where and ("in " .. it.where) or "carried"
end

local function title(it)
  return it.orig and (it.name .. " = " .. it.orig) or it.name
end

local MANY = 5   -- more copies than this are one row with a count (124 lanterns gave 124 rows, live)

local function link(text, code, tip) cechoLink("<cyan>[" .. text .. "]", code, tip, true) end

-- `links`: each copy has [probe] and [trade] (the extras). Without it, the item has one choice (you decide).
local function showRows(rows, colour, links)
  for _, r in ipairs(rows) do
    if links then
      for i = 1, math.min(#r.items, MANY) do
        local it = r.items[i]
        cecho(string.format("<%s>  %-8d", colour, it.id))
        link("probe", string.format("send('probe %d')", it.id), "PROBE " .. it.id)
        cecho(" ")
        link("trade", string.format("ataxiaDuplicates_trade(%d)", it.id), "Show the credits, then ask you to confirm")
        cecho(string.format("<%s> %-38s <grey>%s\n", colour, title(it), place(it)))
      end
      if #r.items > MANY then cecho(string.format("<%s>  and %d more\n", colour, #r.items - MANY)) end
    elseif #r.items > MANY then
      local some = {}
      for i = 1, MANY do some[i] = r.items[i].id end
      cecho(string.format("<%s>  %d x %s <grey>(%s, ...)\n", colour, #r.items, title(r.items[1]), table.concat(some, ", ")))
    else
      for _, it in ipairs(r.items) do
        cecho(string.format("<%s>  %-8d %-38s <grey>%s\n", colour, it.id, title(it), place(it)))
      end
    end
    if r.why then cecho("<grey>    " .. r.why .. "\n") end
    for _, k in ipairs(r.kept) do
      cecho(string.format("<green>    keep %d %s<grey>, %s%s\n", k.id, k.name, place(k),
        r.power and (" (" .. r.power .. ", level " .. k.level .. ")") or ""))
    end
    if not links and r.mark then
      cecho("    ")
      link("keep them all", string.format("ataxiaDuplicates_command('keep', %q)", r.mark), "STOCKLOG KEEP " .. r.mark)
      cecho(" ")
      link("one is enough", string.format("ataxiaDuplicates_command('extra', %q)", r.mark), "STOCKLOG EXTRA " .. r.mark)
      cecho("\n")
    end
  end
end

local function report(result, unread, n)
  cecho(string.format("\n<gold>Extras: you hold the same power at the same level (%d items read)\n", n))
  showRows(result.extra, "orange_red", true)
  if #result.extra == 0 then cecho("<grey>  (none)\n") end
  if #result.check > 0 then
    cecho("<gold>Duplicates you decide on, once: STOCKLOG KEEP <item> or STOCKLOG EXTRA <item>\n")
    showRows(result.check, "yellow")
  end
  if #unread > 0 then
    cecho("<orange>  Not compared, because it did not show its contents: " .. table.concat(unread, ", ")
      .. ". A closed container does not answer: OPEN it first.\n")
  end
  cecho("<grey>  PROBE an item before you trade it: two items of one name can differ.\n")
  cecho("<grey>  ARTEFACT <id> VALUE shows the credits. A renamed item can be known only after CATALOG QUICK.\n")
  for _, r in ipairs(result.extra) do
    for _, it in ipairs(r.items) do
      if it.orig then
        cecho("<grey>  To keep the look of a renamed one: HELP ARTEFACT TRADEINS, DESCRIPTION MERGE (25 credits).\n")
        return
      end
    end
  end
end

-- [trade]: is it still an extra? Then the game's offer, and a link to confirm. The trade cannot be undone, and an
-- old report stays on the screen after the copy to keep is gone, so the inventory is read again first.
function ataxiaDuplicates_trade(id)
  ataxiaTemp.dupTrade = nil
  local started = ataxiaDuplicates_scan(function(result)
    for _, r in ipairs(result.extra) do
      for _, it in ipairs(r.items) do
        if it.id == id then
          ataxiaTemp.dupTrade = { id = id, name = it.name, at = getEpoch() }
          send("artefact " .. id .. " tradein")   -- without CONFIRM the game only names the credits (live)
          cecho(string.format("\n<orange_red>Trade in %s (%d)? You keep %s (%d). This cannot be undone. ", title(it), id,
            r.keep.name, r.keep.id))
          link("CONFIRM", string.format("ataxiaDuplicates_confirm(%d)", id), "ARTEFACT " .. id .. " TRADEIN CONFIRM")
          cecho("\n")
          return
        end
      end
    end
    echo("Duplicates: " .. id .. " is not an extra in what you hold now, so it is not traded. Run STOCKLOG EXTRAS again.")
  end, CHECK_TIMEOUT)
  if not started then echo("Duplicates: a scan is running. Click again in a moment.") end
end

function ataxiaDuplicates_confirm(id)
  local t = ataxiaTemp.dupTrade
  ataxiaTemp.dupTrade = nil
  if not t or t.id ~= id or getEpoch() - t.at > CONFIRM_FOR then
    echo("Duplicates: this confirmation is old or used. Nothing is sent. Click [trade] again.")
    return
  end
  send("artefact " .. id .. " tradein confirm")
end

-- After a stocking: one report about what the stockings gave, and silence when all of it is of use.
-- `got`: { [item name] = count }
function ataxiaDuplicates_afterStocking(got)
  local names = ataxiaTemp.dupNew or {}
  local any = next(names) ~= nil
  for name in pairs(got or {}) do
    local kind = ataxiaDuplicates_class(name)
    if kind and kind ~= "keep" then names[norm(name)], any = true, true end
  end
  if not any then return end
  ataxiaTemp.dupNew = names
  if ataxiaTemp.dupTimer and killTimer then killTimer(ataxiaTemp.dupTimer) end
  ataxiaTemp.dupTimer = tempTimer(AFTER_STOCKING, function()
    ataxiaTemp.dupTimer = nil
    local new = ataxiaTemp.dupNew or {}
    ataxiaTemp.dupNew = nil
    ataxiaDuplicates_scan(function(result, unread, n)
      local function only(rows)
        local out = {}
        for _, r in ipairs(rows) do
          local hit = new[norm(r.keep.name)] or new[r.keep.orig]
          for _, it in ipairs(r.items) do hit = hit or new[norm(it.name)] or new[it.orig] end
          if hit then out[#out + 1] = r end
        end
        return out
      end
      local mine = { extra = only(result.extra), check = only(result.check) }
      if #mine.extra + #mine.check > 0 then report(mine, unread, n) end
    end)
  end)
end

-- `stocklog extras`, `stocklog keep|extra|auto <item>`
function ataxiaDuplicates_command(verb, name)
  if verb == "extras" then
    echo(ataxiaDuplicates_scan(report) and "Duplicates: reading your inventory and containers."
      or "Duplicates: a scan is running.")
    return
  end
  local n = norm(name)
  if n == "" then
    echo("STOCKLOG " .. verb:upper() .. " <item>: give the item's full name, as in the list.")
    return
  end
  marks()[n] = (verb ~= "auto") and verb or nil
  ataxiaStockings_save()
  echo(verb == "keep" and ("'" .. n .. "': more than one is fine. Not reported again.")
    or verb == "extra" and ("'" .. n .. "': one is enough. Each other copy is an extra.")
    or ("'" .. n .. "': your mark is removed."))
  if verb == "extra" then ataxiaDuplicates_scan(report) end   -- now with a [trade] link for each
end

-- Reload-safe: one handler, however often the package is imported.
if ataxiaTemp.dupHandler and killAnonymousEventHandler then
  pcall(killAnonymousEventHandler, ataxiaTemp.dupHandler)
end
ataxiaTemp.dupHandler = registerAnonymousEventHandler("gmcp.Char.Items.List",
  function() if ataxiaDuplicates_onList then ataxiaDuplicates_onList() end end)
