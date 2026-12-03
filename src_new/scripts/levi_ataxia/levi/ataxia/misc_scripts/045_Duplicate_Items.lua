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
-- extras and I will run the commands normally". So this REPORTS ids. It never trades, gives or
-- drops anything.
--
-- What we hold comes from GMCP: Char.Items.Inv, then Char.Items.Contents for each container (flag
-- "c"; its answer is a Char.Items.List with location "rep<id>").
--
-- Three answers for an item:
--   EXTRA  another item we hold gives the same artefact power at the same level or higher ("Artefact
--          effects for similar artefacts don't combine or stack. The best item rules.",
--          docs/artefacts-reference.md), or it is a second copy of a one-only item (UNIQUE, or marked
--          by the player with `stocklog extra <item>`).
--   CHECK  a second copy of a stocking or catalog item, and nothing says if a second one is useful.
--          The player decides once: `stocklog keep <item>` or `stocklog extra <item>`.
--   silent consumables, commodities and collections (STACKS), `keep` items, all else we carry.
--
-- An item that ARTEFACT POWER LIST OWNED names (misc_scripts/033) holds a power, so it is never an
-- extra: a power can sit on an item whose name says nothing about it.

ataxiaTemp = ataxiaTemp or {}
ataxiaDuplicates = ataxiaDuplicates or {}
local D = ataxiaDuplicates

local TIMEOUT = 5         -- seconds to wait for the lists
local AFTER_STOCKING = 3  -- seconds after the last stocking, so a row of openings gives one report

-- The game's own power names (kb/raw/artefacts, one file for each). An item_catalog entry whose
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
  water_sketch weaponmastery_spec weaving_mastery willpower_regen wormholes]]):gmatch("%S+") do
  D.POWERS[p] = true
end

-- One is enough, by the user's word (2026-12-03: "I dont need 3 lyres").
D.UNIQUE = { ["lasallian lyre"] = true }

-- Weapons: how many of ONE name we need (the user, 2026-12-03). Two of each weapon that is wielded in
-- pairs, one of each other. A staff is not here: each is made for one class, so the player decides.
D.WEAPONS = { flail = 2, morningstar = 2, scimitar = 2, stiletto = 2, battleaxe = 2,
  longsword = 1, bastard = 1, sword = 1, warhammer = 1, rapier = 1, dagger = 1, daegger = 1, scythe = 1,
  bow = 1, fang = 1, blackjack = 1, lash = 1 }
-- Named weapons whose name does not say the kind (kinds: item_catalog/002).
D.NAMED = { ["hellforge hammer"] = "warhammer", ["soulpiercer"] = "rapier", ["gattan'lier's hunger"] = "dagger",
  ["elentari's scourge"] = "lash" }

-- More than one is normal: spent, collected or used up. Lua patterns on the normal name.
D.STACKS = {
  "^scintillating gem of ", "tickets?$", "^group of ", "^%d+ ", "mayan crown", "clay chip",
  "stone of wonder", "vial$", "^phial of ", "lucrescent nut", "sparkling snow", "glittering mud",
  "glitter bomb", "unusual hourglass", "shard of enamel", "sigil$", "earring of sinope", "token$",
  "voucher$", "^playing card", "stocking$", "giftbag", "giftbox", "cache$", "talisman piece",
}

local function echo(msg) if ataxiaEcho then ataxiaEcho(msg) end end

-- "a pair of Mayan Bracelets" -> "mayan bracelets"
function ataxiaDuplicates_norm(name)
  local n = tostring(name or ""):lower():gsub("^%s+", ""):gsub("[%s%.]+$", "")
  n = n:gsub("^the ", ""):gsub("^an? ", ""):gsub("^pair of ", "")
  return n
end
local norm = ataxiaDuplicates_norm

-- The catalog entry of exactly this name. itemCatalog.lookup also takes a part of a name, which
-- would call a customised or a different item a copy.
local function known(n)
  local kb = type(itemCatalog) == "table" and itemCatalog.kb
  return type(kb) == "table" and (kb[n] or kb["pair of " .. n]) or nil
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

-- "keep", "extra", "power" (and the catalog entry), "weapon" (and how many we need), "check", or nil
-- for all else.
function ataxiaDuplicates_class(name)
  local n = norm(name)
  local mark = marks()[n]
  if mark then return mark end
  local e = known(n)
  if e and D.POWERS[e.power] then return "power", e end
  if D.UNIQUE[n] then return "extra" end
  for _, p in ipairs(D.STACKS) do
    if n:find(p) then return nil end
  end
  if e or fromStocking(n) then
    local need = weaponNeed(n)
    if need then return "weapon", need end
    return "check"
  end
  return nil
end

local function inUse(it)
  return type(it.attrib) == "string" and it.attrib:find("[wlL]") ~= nil
end

-- The copy to keep comes first: the higher level, then the one that holds a power, then the one we
-- wear or wield, then the oldest (lowest id).
local function better(a, b)
  if a.level ~= b.level then return a.level > b.level end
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
  local levels = {}    -- power -> { id, level }
  for power, rec in pairs(type(owned) == "table" and owned or {}) do
    if type(rec) == "table" and tonumber(rec.id) then
      holders[tonumber(rec.id)] = true
      levels[power] = { id = tonumber(rec.id), level = tonumber(rec.level) or 1 }
    end
  end

  local groups, seen = {}, {}
  local function put(key, kind, power, it, level, need)
    groups[key] = groups[key] or { kind = kind, power = power, need = need or 1, list = {} }
    local id = tonumber(it.id)
    for _, had in ipairs(groups[key].list) do if had.id == id then return end end
    table.insert(groups[key].list, { id = id, name = it.name, where = it.where, level = level,
      holds = holders[id] == true, used = inUse(it) })
  end

  for _, it in ipairs(items) do
    local id = tonumber(it.id)
    if id and not seen[id] then
      seen[id] = true
      local kind, e = ataxiaDuplicates_class(it.name)
      if kind == "power" then
        put("power:" .. e.power, "extra", e.power, it, tonumber(e.tier) or 1)
      elseif kind == "weapon" then
        put("name:" .. norm(it.name), "extra", nil, it, 1, e)
      elseif kind == "extra" or kind == "check" then
        put("name:" .. norm(it.name), kind, nil, it, 1)
      end
    end
  end
  -- The game's own holder of a power counts with the game's level, and under any name.
  for _, it in ipairs(items) do
    for power, rec in pairs(levels) do
      if rec.id == tonumber(it.id) and groups["power:" .. power] then
        put("power:" .. power, "extra", power, it, rec.level)
        for _, g in ipairs(groups["power:" .. power].list) do
          if g.id == rec.id then g.level = rec.level end
        end
      end
    end
  end

  local out = { extra = {}, check = {} }
  for _, g in pairs(groups) do
    table.sort(g.list, better)
    local row = { name = g.list[1].name, keep = g.list[1], power = g.power, items = {}, kept = {} }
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
  local unread = 0
  for _ in pairs(s.pending) do unread = unread + 1 end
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
      if type(it.attrib) == "string" and it.attrib:find("c", 1, true) and not s.asked[id] then
        s.asked[id], s.pending[id], asked = true, it.name .. " (" .. id .. ")", true
        ask("Char.Items.Contents " .. id)
      end
    end
  end
  if asked then send("\n", false) end   -- the game answers GMCP requests at the next input
  if s.gotInv and next(s.pending) == nil then finish() end
end

-- done(result, unread containers, items read)
function ataxiaDuplicates_scan(done)
  if ataxiaTemp.dupScan then return false end
  ataxiaTemp.dupScan = { items = {}, pending = {}, asked = {}, done = done }
  ataxiaTemp.dupScan.timer = tempTimer(TIMEOUT, finish)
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

local function showRows(rows, colour)
  for _, r in ipairs(rows) do
    for _, it in ipairs(r.items) do
      cecho(string.format("<%s>  %-8d %-38s <grey>%s\n", colour, it.id, it.name, place(it)))
    end
    for _, k in ipairs(r.kept) do
      cecho(string.format("<green>    keep %d %s<grey>, %s%s\n", k.id, k.name, place(k),
        r.power and (" (" .. r.power .. ", level " .. k.level .. ")") or ""))
    end
  end
end

local function report(result, unread, n)
  cecho(string.format("\n<gold>Extras: you hold the same or better (%d items read)\n", n))
  showRows(result.extra, "orange_red")
  if #result.extra == 0 then cecho("<grey>  (none)\n") end
  if #result.check > 0 then
    cecho("<gold>Duplicates you decide on, once: STOCKLOG KEEP <item> or STOCKLOG EXTRA <item>\n")
    showRows(result.check, "yellow")
  end
  if unread > 0 then
    cecho(string.format("<orange>  %d containers did not answer, so their contents are not compared.\n", unread))
  end
  cecho("<grey>  PROBE an item before you trade it: two items of one name can differ.\n")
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
          local hit = new[norm(r.keep.name)]
          for _, it in ipairs(r.items) do hit = hit or new[norm(it.name)] end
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
    if not ataxiaDuplicates_scan(report) then echo("Duplicates: a scan is running.") end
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
end

-- Reload-safe: one handler, however often the package is imported.
if ataxiaTemp.dupHandler and killAnonymousEventHandler then
  pcall(killAnonymousEventHandler, ataxiaTemp.dupHandler)
end
ataxiaTemp.dupHandler = registerAnonymousEventHandler("gmcp.Char.Items.List",
  function() if ataxiaDuplicates_onList then ataxiaDuplicates_onList() end end)
