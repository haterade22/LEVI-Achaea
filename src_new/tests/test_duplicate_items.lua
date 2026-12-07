--- test_duplicate_items.lua -- `stocklog extras`: the duplicates we hold and do not need (v4.7.570)
--
-- User (2026-12-03): "identify the items that don't stack (like artefacts, I dont need 3 lyres".
-- Names and the ids of the owned items are the user's own (the live catalog, the power list in
-- kb/raw/live/artefact_power_list_owned_2026-11-13.txt); the ids of the copies are invented.
-- The answers' shape: a List with location "inv", and "rep<id>" for a container (that location was
-- seen live on a Char.Items.Add, 2026-12-03). A container List was seen live the same day; a closed pack sends none.

local mock = require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end
local realSave, realLoad = table.save, table.load

local MISC = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/"
local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/204_Stocklog.lua"
local links, now
local sent, out, echoes, timers, handler, killed

local function world()
  mock.reset()
  sent, out, echoes, timers, killed = {}, {}, {}, {}, {}
  ataxia = { settings = { artefacts = { powers = {
    celerity = { id = 582367, name = "an Armband of Celerity" },
    reserves = { id = 299421, name = "a pair of Logosian Bracelets", level = 3 },
    class_switch_reduction = { id = 212547, name = "a stone of the lesser lorewarden", level = 3 },
  } } } }
  ataxiaTemp, ataxiaStockings, ataxiaDuplicates, itemCatalog = {}, nil, nil, nil
  gmcp = { Char = { Items = {} } }
  table.save = function() end
  table.load = function() error("no file") end
  ataxiaEcho = function(s) echoes[#echoes + 1] = s end
  cecho = function(s) out[#out + 1] = s end
  links = {}
  cechoLink = function(s, code) out[#out + 1] = s; links[#links + 1] = { text = s, code = code } end
  now = 1000
  getEpoch = function() return now end
  send = function(s) sent[#sent + 1] = s end
  sendGMCP = function(s) sent[#sent + 1] = s end
  tempTimer = function(t, f) timers[#timers + 1] = { t = t, f = f } return #timers end
  killTimer = function(id) killed[id] = true end
  registerAnonymousEventHandler = function(_, f) handler = f return 1 end
  dofile("src_new/scripts/levi_ataxia/levi/levi_scripts/item_catalog/002_Item_Catalog_DB.lua")
  dofile(MISC .. "035_Stockings.lua")
  dofile(MISC .. "045_Duplicate_Items.lua")
end

local function it_(id, name, attrib) return { id = tostring(id), name = name, attrib = attrib } end
local function answer(location, items)
  gmcp.Char.Items.List = { location = location, items = items }
  handler()
end
local function runTimers(t)
  for i, x in ipairs(timers) do
    if x.t == t and not killed[i] then killed[i] = true; x.f() end
  end
end
local function ids(rows)
  local t = {}
  for _, r in ipairs(rows) do for _, i in ipairs(r.items) do t[#t + 1] = i.id end end
  table.sort(t)
  return table.concat(t, ",")
end
local function alias(a, b) matches = { "", a or "", b }; dofile(ALIAS) end
local function screen() return table.concat(out) end

local ok, err = pcall(function()

describe("ataxiaDuplicates_find", function()
  it("names two of three lyres, and keeps the one in use", function()
    world()
    local r = ataxiaDuplicates_find({ it_(138667, "a Lasallian lyre"), it_(700001, "a Lasallian lyre", "l"),
      it_(700002, "a Lasallian lyre") })
    expect(ids(r.extra)).toBe("138667,700002")
    expect(r.extra[1].keep.id).toBe(700001)
  end)

  it("keeps the item that the game lists as the holder of the power", function()
    world()
    local r = ataxiaDuplicates_find({ it_(100, "an Armband of Celerity", "w"), it_(582367, "an Armband of Celerity") })
    expect(ids(r.extra)).toBe("100")
  end)

  it("names a lower level of a power an extra, and never the higher one", function()
    -- REPLACED (2026-12-07): the maintainer's 2026-12-03 words ("I dont want to trade in level 3 health bracelets
    -- for a level 1 bracelet", v4.7.588: an extra is the same power at the SAME level) no longer hold. His decision
    -- of 2026-12-07, chosen answer "Lower level = extra, all": a lower level next to a higher one is an extra on
    -- every artefact line; the higher item is never named. So the level 1 is the extra, the level 3 never is.
    world()
    local logosian, mayan = it_(299421, "a pair of Logosian Bracelets", "w"), it_(100, "a pair of Mayan Bracelets")
    local r = ataxiaDuplicates_find({ logosian, mayan })
    expect(ids(r.extra)).toBe("100")
    expect(r.extra[1].keep.id).toBe(299421)
    r = ataxiaDuplicates_find({ logosian, mayan, it_(101, "a pair of Mayan Bracelets") })
    expect(ids(r.extra)).toBe("100,101")
    r = ataxiaDuplicates_find({ logosian, it_(50, "a pair of Logosian Bracelets") })
    expect(ids(r.extra)).toBe("50")
    expect(r.extra[1].keep.id).toBe(299421)
    expect(#ataxiaDuplicates_find({ mayan }).extra).toBe(0)
  end)

  it("a lower bow is an extra when a higher bow is held (the maintainer's screen, 2026-12-07)", function()
    world()
    local lupine = it_(421469, "a Lupine bow", "w")
    local ranger = it_(265088, "an elegantly appointed ranger's bow", "w")
    local r = ataxiaDuplicates_find({ lupine, ranger })
    expect(ids(r.extra)).toBe("265088")
    expect(r.extra[1].keep.id).toBe(421469)
    expect(r.extra[1].why).toBe("an elegantly appointed ranger's bow: level 1 of the bow line; you hold a Lupine bow (level 3), which is better")
    expect(#r.check).toBe(0)
    r = ataxiaDuplicates_find({ it_(7, "a Velocity Bow"), lupine })
    expect(ids(r.extra)).toBe("7")
    expect(r.extra[1].why).toBe("a Velocity Bow: level 2 of the bow line; you hold a Lupine bow (level 3), which is better")
    expect(#ataxiaDuplicates_find({ ranger }).extra).toBe(0)
    r = ataxiaDuplicates_find({ lupine, it_(421470, "a Lupine bow") })
    expect(ids(r.extra)).toBe("421470")
    expect(r.extra[1].why).toBeNil()
    expect(#ataxiaDuplicates_find({ lupine, it_(5, "an elbow") }).extra).toBe(0)
  end)

  it("a staff of illusion is an extra when a higher level is held (the maintainer, 2026-12-07)", function()
    -- id 485994 is the maintainer's own L2 Shar'ilian lightspire (docs/my-artefacts.md:132); the staff's id is modelled.
    world()
    ataxia.settings.artefacts.powers.illusion = { id = 485994, name = "Shar'ilian lightspire", level = 2 }
    local r = ataxiaDuplicates_find({ it_(485994, "Shar'ilian lightspire"), it_(900001, "a staff of illusion") })
    expect(ids(r.extra)).toBe("900001")
    expect(r.extra[1].keep.id).toBe(485994)
    expect(r.extra[1].why).toBe("a staff of illusion: level 1 of the illusion power; you hold Shar'ilian lightspire (level 2), which is better")
    expect(#ataxiaDuplicates_find({ it_(900001, "a staff of illusion") }).extra).toBe(0)
  end)

  it("takes the level of a holder from the game, not from its name", function()
    world()
    ataxia.settings.artefacts.powers.dexterity = { id = 472383, name = "Pixie's Boots", level = 3 }   -- sold as level 1
    local boots = it_(472383, "Pixie's Boots", "w")
    -- a copy with the holder's name may be at any level (an upgraded artefact keeps its name): not named, asked
    local r = ataxiaDuplicates_find({ boots, it_(100, "Pixie's Boots") })
    expect(#r.extra).toBe(0)
    expect(ids(r.check)).toBe("100")
    expect(r.check[1].why).toBe("Pixie's Boots: level not known (PROBE it) of the dexterity power; you hold Pixie's Boots (level 3); an upgraded artefact keeps its name")
    expect(r.check[1].keep.id).toBe(472383)
    expect(ids(ataxiaDuplicates_find({ boots, it_(101, "Ethereal Boots") }).extra)).toBe("101")
    -- the holder is at the catalog's own level: the copy is level 1 as sold, so it is known
    ataxia.settings.artefacts.powers.dexterity.level = 1
    expect(#ataxiaDuplicates_find({ boots, it_(100, "Pixie's Boots") }).check).toBe(0)
    expect(ids(ataxiaDuplicates_find({ boots, it_(100, "Pixie's Boots") }).extra)).toBe("100")
  end)

  it("never names an item whose level is not known, and asks when a higher level is held", function()
    world()
    ataxia.settings.artefacts.powers.dexterity = { id = 472383, name = "Pixie's Boots", level = 3 }
    -- the holder is not in this list, so no higher level is held: the copy that may be level 3 is never the extra
    local other = itemCatalog.kb["boots of dexterity"]   -- a second level 1 of the power, for this test only
    local tier = other.tier
    other.tier = 1
    local r = ataxiaDuplicates_find({ it_(100, "Pixie's Boots"), it_(101, "boots of dexterity"), it_(102, "boots of dexterity") })
    other.tier = tier
    expect(ids(r.extra)).toBe("102")
    expect(#r.check).toBe(0)
    expect(#ataxiaDuplicates_find({ it_(100, "Pixie's Boots"), it_(101, "Pixie's Boots") }).extra).toBe(0)
    -- the holder is here: the copy goes under "check", with the reason
    r = ataxiaDuplicates_find({ it_(472383, "Pixie's Boots", "w"), it_(100, "Pixie's Boots"), it_(101, "Pixie's Boots") })
    expect(#r.extra).toBe(0)
    expect(ids(r.check)).toBe("100,101")
  end)

  it("gives a bow rung its own keep-them-all mark", function()
    world()
    local r = ataxiaDuplicates_find({ it_(421469, "a Lupine bow"), it_(265088, "an elegantly appointed ranger's bow") })
    expect(r.extra[1].mark).toBe("elegantly appointed ranger's bow")
  end)

  it("knows the holder of a power under any name", function()
    world()
    ataxia.settings.artefacts.powers.celerity = { id = 7, name = "a customised ribbon" }
    expect(ids(ataxiaDuplicates_find({ it_(7, "a customised ribbon", "w"), it_(8, "an Armband of Celerity") }).extra)).toBe("8")
  end)

  it("compares two names that give one power at one level", function()
    world()
    expect(ids(ataxiaDuplicates_find({ it_(1, "a buckawn's amulet", "w"), it_(2, "a pair of buckawn's boots") }).extra)).toBe("2")
  end)

  it("never takes a listed holder that is not here as the one we keep", function()
    world()
    local r = ataxiaDuplicates_find({ it_(100, "an Armband of Celerity") })
    expect(#r.extra).toBe(0)
  end)

  it("never reports an item that holds another power", function()
    world()
    ataxia.settings.artefacts.powers.dash = { id = 100, name = "an Armband of Celerity" }
    local r = ataxiaDuplicates_find({ it_(582367, "an Armband of Celerity"), it_(100, "an Armband of Celerity") })
    expect(#r.extra).toBe(0)
  end)

  it("is silent on things we use more than one of, and on things we do not know", function()
    world()
    local items = {}
    for i, n in ipairs({ "a scintillating gem of the Beach", "an earring of Sinope", "a glazed runic vial",
      "a mayan crown", "a small clay chip", "a phial of shimmering permanent ink", "a linen shirt" }) do
      items[#items + 1] = it_(i * 2, n)
      items[#items + 1] = it_(i * 2 + 1, n)
    end
    local r = ataxiaDuplicates_find(items)
    expect(#r.extra).toBe(0)
    expect(#r.check).toBe(0)
  end)

  it("needs two of a weapon wielded in pairs, and one of any other", function()
    -- The user, 2026-12-03. Names: item_catalog/002, but the two that a stocking gave here.
    world()
    ataxiaStockings.data.items["Deisian stiletto"] = 1
    ataxiaStockings.data.items["barbed lash"] = 1
    local function over(name, n)
      local items = {}
      for i = 1, n do items[i] = it_(i, name) end
      local r = ataxiaDuplicates_find(items)
      expect(#r.check).toBe(0)
      return ids(r.extra), r
    end
    for _, name in ipairs({ "a Braincrusher flail", "Matsuhama's morningstar", "a Deisian stiletto",
      "a Logosian battleaxe", "Malice, a vicious multi-tonal scimitar" }) do
      expect(over(name, 2)).toBe("")
      expect(over(name, 4)).toBe("3,4")
    end
    for _, name in ipairs({ "Valafar, a crimson-tinged hellforged longsword", "a Hellforge Hammer", "a Soulpiercer",
      "a crimson-hued daegger", "Gattan'lier's hunger", "a Lupine bow", "Thoth's fang", "a Pandora's blackjack",
      "a barbed lash", "Elentari's Scourge", "Apocalypse, a blackrock sword of black-hued steel" }) do
      expect(over(name, 2)).toBe("2")
    end
    local _, r = over("a Braincrusher flail", 3)
    expect(#r.extra[1].kept).toBe(2)
  end)

  it("leaves a staff to the player, and two weapons of one kind with other names alone", function()
    world()
    local r = ataxiaDuplicates_find({ it_(1, "a primordial staff"), it_(2, "a primordial staff"),
      it_(3, "a twisted oaken staff"), it_(4, "a Soulpiercer"), it_(5, "Malice, a vicious multi-tonal scimitar"),
      it_(6, "Severance, a vorpal sanguine scimitar") })
    expect(#r.extra).toBe(0)
    expect(ids(r.check)).toBe("2")
  end)

  it("asks about a stocking item it does not know, and takes the player's word", function()
    world()
    ataxiaStockings.data.items["luxurious black top hat"] = 4
    local hats = { it_(1, "a luxurious black top hat"), it_(2, "a luxurious black top hat") }
    expect(ids(ataxiaDuplicates_find(hats).check)).toBe("2")
    alias("extra", "a luxurious black top hat")
    expect(ids(ataxiaDuplicates_find(hats).extra)).toBe("2")
    alias("reset")                       -- the totals go, the marks stay
    expect(ids(ataxiaDuplicates_find(hats).extra)).toBe("2")
    alias("keep", "luxurious black top hat")
    local r = ataxiaDuplicates_find(hats)
    expect(#r.extra + #r.check).toBe(0)
    alias("auto", "luxurious black top hat")
    expect(ataxiaStockings.data.marks["luxurious black top hat"]).toBeNil()
  end)
end)

describe("stocklog extras", function()
  it("reads the inventory and each container, and prints the ids", function()
    world()
    alias("extras")
    expect(sent[1]).toBe("Char.Items.Inv")
    answer("inv", { it_(138667, "a Lasallian lyre"), it_(409321, "a leather scabbard", "c") })
    expect(sent[3]).toBe("Char.Items.Contents 409321")
    answer("room", { it_(9, "a Lasallian lyre") })      -- not ours
    expect(screen()).toBe("")
    answer("rep409321", { it_(700002, "a Lasallian lyre") })
    expect(screen():find("700002", 1, true) ~= nil).toBeTrue()
    expect(screen():find("keep 138667", 1, true) ~= nil).toBeTrue()
    expect(screen():find("in a leather scabbard", 1, true) ~= nil).toBeTrue()
    expect(ataxiaTemp.dupScan).toBeNil()
  end)

  it("says so when a container, or the game, does not answer", function()
    world()
    alias("extras")
    answer("inv", { it_(409321, "a leather scabbard", "c") })
    runTimers(5)
    expect(screen():find("contents: a leather scabbard (409321). A closed container", 1, true) ~= nil).toBeTrue()
    world()
    alias("extras")
    runTimers(5)
    expect(echoes[2]:find("did not send the inventory", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("items that have another name in our hands (live, 2026-12-03)", function()
  local function held()
    return { it_(582367, "an Armband of Celerity", "w"), it_(512785, "Ironbeard's armband", "W"),
      it_(503099, "Ironbeard's armband", "W"), it_(578658, "Anake's Hood", "w"), it_(280403, "a halfling's hood", "W"),
      it_(299421, "a pair of Logosian Bracelets", "w"), it_(512656, "a shimmering multitude of silver Mayan bracelets", "W"),
      it_(39885, "a shimmering multitude of silver Mayan bracelets", "W"),
      it_(502931, "a shimmering multitude of silver Mayan bracelets", "W") }
  end
  -- 39885 is a Mayan (level 1) and the Logosian bracelets we wear are level 3: since 2026-12-07 every Mayan is an extra
  local all = "39885,280403,502931,503099,512656,512785"

  it("are extras of the original, with or without the game's list", function()
    world()
    expect(ids(ataxiaDuplicates_find(held()).extra)).toBe(all)
    ataxiaDuplicates.THEMED = {}
    expect(#ataxiaDuplicates_find(held()).extra).toBe(0)
    itemCatalog.items = {}
    for _, x in ipairs(held()) do
      local o = ({ ["Ironbeard's armband"] = "an Armband of Celerity", ["a halfling's hood"] = "Anake's Hood",
        ["a shimmering multitude of silver Mayan bracelets"] = "a pair of Mayan Bracelets" })[x.name] or "N/A"
      itemCatalog.items[tonumber(x.id)] = { name = x.name, originalName = o }
    end
    expect(ids(ataxiaDuplicates_find(held()).extra)).toBe(all)
  end)

  it("obey a mark on either name", function()
    world()
    alias("keep", "Ironbeard's armband")
    alias("keep", "Anake's Hood")
    local r = ataxiaDuplicates_find(held())
    expect(ids(r.extra)).toBe("39885,502931,512656")
  end)

  it("stay silent when the original is a thing we collect", function()
    world()
    itemCatalog.items = {}
    local items = {}
    for i = 1, 3 do
      items[i] = it_(i, "a scavenged beak pipe")
      itemCatalog.items[i] = { originalName = "an earring of Sinope" }
    end
    local r = ataxiaDuplicates_find(items)
    expect(#r.extra + #r.check).toBe(0)
  end)

  it("are reported after a stocking that names the original", function()
    world()
    ataxiaStockings_record("extravagant", "an Armband of Celerity")
    runTimers(3)
    answer("inv", { it_(582367, "an Armband of Celerity", "w"), it_(512785, "Ironbeard's armband", "W") })
    expect(screen():find("512785", 1, true) ~= nil).toBeTrue()
    expect(screen():find("Ironbeard's armband = armband of celerity", 1, true) ~= nil).toBeTrue()
    world()                              -- here the first one has the other name too
    ataxiaStockings_record("extravagant", "a pair of Mayan Bracelets")
    runTimers(3)
    local silver = "a shimmering multitude of silver Mayan bracelets"
    answer("inv", { it_(299421, "a pair of Logosian Bracelets", "w"), it_(39885, silver, "W"), it_(502931, silver, "W") })
    expect(screen():find("502931", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("the length of the report", function()
  it("is one row for many copies", function()
    world()
    ataxiaStockings.data.items["festive thing"] = 1
    local items = {}
    for i = 1, 125 do items[i] = it_(i, "a festive thing") end
    alias("extras")
    expect(echoes[1]:find("reading", 1, true) ~= nil).toBeTrue()
    answer("inv", items)
    expect(screen():find("124 x a festive thing <grey>(2, 3, 4, 5, 6, ...)", 1, true) ~= nil).toBeTrue()
    expect(screen():find("77", 1, true)).toBeNil()
  end)

  it("leaves out what is used up, and needs one tome", function()
    world()
    local r = ataxiaDuplicates_find({ it_(1, "a sleek baalzadeen lantern"), it_(2, "a sleek baalzadeen lantern"),
      it_(3, "a wooden box of parts"), it_(4, "a wooden box of parts"),
      it_(175151, "an Explorer's Tome"), it_(488340, "an Explorer's Tome") })
    expect(#r.check).toBe(0)
    expect(ids(r.extra)).toBe("488340")
  end)

  it("leaves packs out: no extra, not read, and no line about a closed one", function()
    world()
    alias("extras")
    answer("inv", { it_(436363, "a dragonskin pack", "wc"), it_(436364, "a dragonskin pack", "c"), it_(409321, "a wyrmskin pack", "wc") })
    expect(#sent).toBe(2)
    expect(screen():find("pack", 1, true)).toBeNil()
    expect(screen():find("(none)", 1, true) ~= nil).toBeTrue()
  end)

  it("does not ask a top hat, which never shows its contents", function()
    world()
    alias("extras")
    answer("inv", { it_(481216, "a luxurious black top hat", "wc") })
    expect(#sent).toBe(2)
    expect(screen():find("Not compared", 1, true)).toBeNil()
  end)
end)

describe("the links (the user, 2026-12-03)", function()
  local lyres = function() return { it_(138667, "a Lasallian lyre"), it_(173781, "a Lasallian lyre") } end
  local function click(text, nth)
    local k = 0
    for _, l in ipairs(links) do
      if l.text:find("[" .. text .. "]", 1, true) then
        k = k + 1
        if k == (nth or 1) then assert(loadstring(l.code))(); return true end
      end
    end
    return false
  end
  local function trades()
    local n = 0
    for _, s in ipairs(sent) do if s:find("tradein confirm", 1, true) then n = n + 1 end end
    return n
  end
  local function start() world(); alias("extras"); answer("inv", lyres()) end

  it("trade on the second click only, and once", function()
    start()
    expect(click("trade", 2)).toBeFalse()          -- the one to keep has no link
    click("trade")
    answer("inv", lyres())
    expect(sent[#sent]).toBe("artefact 173781 tradein")
    expect(trades()).toBe(0)
    click("CONFIRM")
    expect(sent[#sent]).toBe("artefact 173781 tradein confirm")
    click("CONFIRM")
    expect(trades()).toBe(1)
  end)

  it("do not trade the last copy from an old report", function()
    start()
    click("trade")
    answer("inv", { it_(173781, "a Lasallian lyre") })
    expect(click("CONFIRM")).toBeFalse()
    expect(echoes[#echoes]:find("not an extra", 1, true) ~= nil).toBeTrue()
    click("trade")                        -- it is the one to keep now, and another copy is the extra
    answer("inv", { it_(173781, "a Lasallian lyre"), it_(900000, "a Lasallian lyre") })
    expect(click("CONFIRM")).toBeFalse()
    expect(trades()).toBe(0)
  end)

  it("do not confirm after a minute, or for another item", function()
    start()
    click("trade")
    answer("inv", lyres())
    now = now + 61
    click("CONFIRM")
    expect(trades()).toBe(0)
    click("trade")
    answer("inv", lyres())
    ataxiaDuplicates_confirm(138667)
    expect(trades()).toBe(0)
  end)

  it("probe, and mark an item you decide on", function()
    start()
    click("probe")
    expect(sent[#sent]).toBe("probe 173781")
    world()
    local two = { it_(328407, "a deep red boomerang"), it_(512819, "a reindeer wrangler's boomerang") }
    ataxiaStockings.data.items["deep red boomerang"] = 1
    alias("extras")
    answer("inv", two)
    expect(click("trade")).toBeFalse()
    click("one is enough")
    answer("inv", two)
    expect(click("trade")).toBeTrue()
    world()
    ataxiaStockings.data.items["deep red boomerang"] = 1
    alias("extras")
    answer("inv", two)
    click("keep them all")
    local r = ataxiaDuplicates_find(two)
    expect(#r.extra + #r.check).toBe(0)
  end)

  it("are on five copies at most, and the rest is counted", function()
    world()
    local items = {}
    for i = 1, 9 do items[i] = it_(i, "a Lasallian lyre") end
    alias("extras")
    answer("inv", items)
    expect(click("trade", 5)).toBeTrue()
    expect(click("trade", 6)).toBeFalse()
    expect(screen():find("and 3 more", 1, true) ~= nil).toBeTrue()
  end)
end)

describe("after a stocking", function()
  it("reports only what the stocking gave, once for a row of openings", function()
    world()
    ataxiaStockings_record("logosmas", "a Lasallian lyre, a mayan crown, and 1 raffle tickets")
    ataxiaStockings_record("logosmas", "a raffle ticket, and an Armband of Celerity")
    expect(ataxiaStockings.data.items["raffle ticket"]).toBe(2)
    expect(#sent).toBe(0)
    runTimers(3)
    expect(#sent).toBe(2)                -- one request, and the newline that makes the game answer
    answer("inv", { it_(138667, "a Lasallian lyre"), it_(2, "a Lasallian lyre"), it_(582367, "an Armband of Celerity"),
      it_(3, "an Armband of Celerity"), it_(299421, "a pair of Logosian Bracelets"), it_(4, "a pair of Mayan Bracelets") })
    expect(screen():find("Lasallian lyre", 1, true) ~= nil).toBeTrue()
    expect(screen():find("Celerity", 1, true) ~= nil).toBeTrue()
    expect(screen():find("Mayan", 1, true)).toBeNil()
  end)

  it("asks nothing for tickets and gems", function()
    world()
    ataxiaStockings_record("logosmas", "25 raffle tickets, a scintillating gem of the Beach")
    expect(#timers).toBe(0)
  end)
end)

describe("the rows that '1 raffle tickets' split", function()
  it("are added together", function()
    world()
    local t = { ["raffle ticket"] = 300, ["raffle tickets"] = 7, ["pair of Mayan Bracelets"] = 3 }
    ataxiaStockings_fold(t)
    expect(t["raffle ticket"]).toBe(307)
    expect(t["raffle tickets"]).toBeNil()
    expect(t["pair of Mayan Bracelets"]).toBe(3)
  end)
end)

end)

mock.reset()
table.save, table.load = realSave, realLoad
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
