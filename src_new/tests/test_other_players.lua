--- test_other_players.lua -- what a player who is not the maintainer gets (v4.7.568)
---
--- The package was written on one character, and other people install it. While the walkthrough was written, each
--- thing it teaches was followed in the code as a new player would meet it. These are the places that did nothing,
--- or did it with Leviticus's things: the items (misc_scripts/038), the hunt in an area without a list or a map,
--- the flee to Mhaldor, the login without the mapper, the installs.
---
--- The real scripts, aliases and triggers run. Every global is put back at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local R = "src_new/scripts/levi_ataxia/levi/ataxia/"
local A = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"
local T = "src_new/triggers/levi_ataxia/for_levi/leviticus/"

local clock = 500000
getEpoch = function() return clock end
local out, sent, aliases, events, timers, saves = {}, {}, {}, {}, {}, 0
ataxiaEcho = function(s) out[#out + 1] = tostring(s) end
cecho = ataxiaEcho
send = function(c) sent[#sent + 1] = c end
expandAlias = function(c) aliases[#aliases + 1] = c end
raiseEvent = function(e) events[#events + 1] = e end
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end
tempTimer = function(d, f) timers[#timers + 1] = { d = d, f = f }; return #timers end
killTimer = function(id) timers[id] = nil end
createStopWatch = function() return 1 end
startStopWatch = function() end
stopStopWatch = function() return 0 end
utf8 = utf8 or { char = function() return "-" end } -- Mudlet has it: the bar of the wizard's headings
deepcopy = function(t) local o = {}; for k, v in pairs(t) do o[k] = v end; return o end
table.contains = table.contains or function(t, v) for _, x in pairs(t or {}) do if x == v then return true end end return false end
ataxia_saveSettings = function() saves = saves + 1 end
ataxia_paused = function() return false end

local function said(part) return table.concat(out, "\n"):gsub("<[%w_]+>", ""):find(part, 1, true) ~= nil end
local function did(list, what) for _, x in ipairs(list) do if x == what then return true end end return false end

-- The character: name, the game's city text, and the settings of a fresh install.
local function character(name, city)
  out, sent, aliases, events, timers, saves = {}, {}, {}, {}, {}, 0
  gmcp = { Char = { Name = { name = name }, Status = { name = name, class = "Magi", city = city }, Vitals = {} },
           Room = { Info = { area = "the Test Wood", num = 10 } } }
  ataxia = { settings = { separator = ";", weapons = {}, use = {} }, vitals = {}, denizensHere = {}, playersHere = {}, usegui = false,
             afflictions = {}, defences = {} }
  ataxiaTemp, ataxiaBasher, ataxiaNDB = {}, { ignore = {}, dangerCount = 1, targetList = {} }, { players = {} }
  ataxiaBasherPaths, mmp, magi, target, found_target = {}, { pause = function() end }, {}, "", nil
  ataxiaBasher_path, bashWatcher, installSystem = nil, nil, nil
end
character("Somebody", "Ashtan (4)")

local ok, err = pcall(function()

dofile(R .. "misc_scripts/038_Own_Items.lua")
dofile(R .. "basher/001_Bashing_Functions.lua")
dofile(R .. "genrunning/001_Bashing_API.lua")
dofile(R .. "genrunning/004_Autobashing_Functions.lua")
dofile(R .. "harvesting_crafting/002_Toggling_Functions.lua")
dofile(R .. "login/001_Login_Function.lua")
dofile(R .. "misc_scripts/020_Setup_Wizard.lua")
dofile(R .. "misc_scripts/024_Glass_Lily.lua")
raiseEvent = function(e) events[#events + 1] = e end

describe("whose item is it", function()
  it("Leviticus keeps every item", function()
    character("Leviticus", "Mhaldor (3)")
    local staff, shield = ataxia_magiHands()
    expect(staff).toBe("staff569815")
    expect(shield).toBe("shield45368")
    expect(ataxia_goldPack()).toBe("pack436363")
    expect(ataxia_goldGrab()).toBe("get gold;put gold in tophat")
    expect(ataxia_wings()).toBe("say *mhaldorian Duanatharan.")
    expect(ataxia_bracers("frost", "bracers417868")).toBe("bracers417868")
    expect(ataxia_bracers("flame")).toBe("bracers151113")
  end)

  it("everybody else gets words that fit, and no id of Leviticus", function()
    character("Somebody", "Ashtan (4)")
    local staff, shield = ataxia_magiHands()
    expect(staff).toBe("staff")
    expect(shield).toBe("shield")
    expect(ataxia_goldGrab()).toBe("get gold;put gold in pack")
    expect(ataxia_wings()).toBeNil()
    expect(ataxia_bracers("frost", "bracers417868")).toBeNil() -- Leviticus's id, in every save from before v4.7.568
  end)

  it("what the player set comes first, and 'none' leaves a hand alone", function()
    character("Somebody", "Ashtan (4)")
    ataxia.settings.weapons.staff = "staff111"
    ataxia.settings.weapons.shield = "none"
    ataxiaBasher.goldPack = "pack222"
    mmp.settings = { duanathar = true }
    local staff, shield = ataxia_magiHands()
    expect(staff).toBe("staff111")
    expect(shield).toBeNil()
    expect(ataxia_goldGrab()).toBe("get gold;put gold in pack222")
    ataxia.settings.goldcommand = "get gold;stash"
    expect(ataxia_goldGrab()).toBe("get gold;stash")
    expect(ataxia_wings()).toBe("say duanathar")
    mmp.settings.duanatharan = true
    expect(ataxia_wings()).toBe("say duanatharan")
    expect(ataxia_bracers("frost", "bracers333")).toBe("bracers333")
  end)

  -- A SYSUPDATE keeps `magi` in memory, and the version before wrote Leviticus's two ids into it for everybody.
  it("Leviticus's ids in `magi` mean 'not set' for another player, also after an update in the session", function()
    character("Somebody", "Ashtan (4)")
    magi = { staff = "staff569815", shield = "shield45368" }
    local staff, shield = ataxia_magiHands()
    expect(staff).toBe("staff")
    expect(shield).toBe("shield")
    ataxia.settings.weapons.staff = "staff111"
    expect((ataxia_magiHands())).toBe("staff111")
    magi.staff = "staff222"
    expect((ataxia_magiHands())).toBe("staff222")
  end)

  it("Leviticus's two items come before what the weapon scan found", function()
    character("Leviticus", "Mhaldor (3)")
    ataxia.settings.weapons = { staff = "staff1", shield = "shield2" }
    local staff, shield = ataxia_magiHands()
    expect(staff).toBe("staff569815")
    expect(shield).toBe("shield45368")
  end)

  it("the start of a hunt and the mage tower wield those two, and leave a hand that is set to none", function()
    character("Somebody", "Ashtan (4)")
    ataxia.settings.weapons = { staff = "staff111", shield = "none" }
    dofile(R .. "genrunning/003_Engaged_Disengage.lua")
    ataxiagui, ataxiaTemp.class = { bashConsole = { clear = function() end } }, "magi"
    lockRoom, search_targets, ataxia_isClass = function() end, function() end, function() return false end
    basher_engaged()
    expect(did(sent, "unwield left;wield left staff111")).toBeTrue()
    sent = {}
    dofile(T .. "506_Staff_1.lua")
    expect(sent[1]).toBe("wield left staff111")
    ataxia.settings.weapons.shield = "shield222"
    dofile(T .. "506_Staff_1.lua")
    expect(sent[2]).toBe("wield left staff111;wield right shield222")
  end)

  it("a scythe, two blunt weapons: the player's own, then the word", function()
    character("Somebody", "Ashtan (4)")
    ataxia.getWeapon = function(slot) return ataxia.settings.weapons[slot] or slot:gsub("%d", "") end
    depthswalker = { config = {} }
    expect(ataxia_scythe()).toBe("scythe")
    ataxia.settings.weapons = { scythe = "scythe5", mstar1 = "mace1", mstar2 = "mace2" }
    expect(ataxia_scythe()).toBe("scythe5")
    depthswalker.config.scytheId = "scythe9"
    expect(ataxia_scythe()).toBe("scythe9")
    dofile(T .. "213_Dual_Blunt_Wield.lua")
    expect(sent[1]).toBe("unwield right;unwield left;wield left mace1;wield right mace2")
    character("Leviticus", "Mhaldor (3)")
    depthswalker = { config = {} }
    expect(ataxia_scythe()).toBe("scythe20431")
    dofile(T .. "213_Dual_Blunt_Wield.lua")
    expect(sent[1]).toBe("unwield right;unwield left;wield left flail343168;wield right flail408566")
  end)

  it("the Dual Blunt Runewarden's round wields the player's own two weapons", function()
    dwbRunie = nil
    dofile("src_new/scripts/levi_ataxia/levi/levi_scripts/dwb_runie/001_DWB_Runie_Logic.lua")
    character("Somebody", "Ashtan (4)")
    ataxia.getWeapon = function(slot) return ataxia.settings.weapons[slot] or slot:gsub("%d", "") end
    ataxia.settings.weapons = { mstar1 = "mace1", mstar2 = "mace2" }
    expect(dwbRunie.wield("morningstar")).toBe("wield left mace1;wield right mace2")
    expect(dwbRunie.wield("flail")).toBe("wield left flail;wield right flail")
    expect(dwbRunie.wield("sword")).toBe("")
    dwbRunie.config.weapons.flail = { left = "a1", right = "b2" }
    expect(dwbRunie.wield("flail")).toBe("wield left a1;wield right b2")
    dwbRunie.config.weapons.flail = nil
    character("Leviticus", "Mhaldor (3)")
    expect(dwbRunie.wield("morningstar")).toBe("wield left morningstar511732;wield right morningstar511735")
    expect(dwbRunie.wield("flail")).toBe("wield left flail343168;wield right flail408566")
  end)

  it("the old Infernal and Shikudo rounds wield the player's own weapons", function()
    local L = "src_new/scripts/levi_ataxia/levi/levi_scripts/"
    local round
    local function infernal(name)
      character(name, "Ashtan (4)")
      dofile(R .. "misc_scripts/022_User_Config.lua") -- the real ataxia.getWeapon
      ataxia.settings.weapons = {}
      ataxia.playersHere = { "Murray" }
      target, engaged, falconattack, tAffs = "Murray", true, false, { shield = true, rebounding = true }
      combatQueue = function() return "" end
      checkAffList, getLockingAffliction, checkTargetLocks = function() return false end, function() end, function() end
      ataxiaNDB_getClass = function() return "Serpent" end
      ataxiaTables = { limbData = { twoHander = 20 } }
      ataxiaTemp.fractures = { torntendons = 0, skullfractures = 0, crackedribs = 0, wristfractures = 0 }
      ataxiaTemp.parriedLimb, ataxia.vitals = "none", { class = 3 }
      lb = { Murray = { hits = {} } }
      for _, l in ipairs({ "head", "torso", "left arm", "right arm", "left leg", "right leg" }) do lb.Murray.hits[l] = 0 end
      dofile(L .. "dwb/001_Infernal_DWB_Logic_-_Levi.lua")
      dofile(L .. "025_Infernal_Two_Hand.lua")
      sent = {}
    end
    infernal("Somebody")
    idwb_skullfractures()
    round = table.concat(sent, "|")
    expect(round:find("wield left ", 1, true) ~= nil).toBeTrue()
    expect(round:find("%a%d%d%d%d%d") == nil).toBeTrue()
    ataxia.settings.weapons = { warhammer = "warhammer77" }
    sent = {}
    infernaltwohand()
    expect(sent[1]:find("wield warhammer77;wipe warhammer77;", 1, true) ~= nil).toBeTrue()
    expect(ataxia_bluntWield("flail", "morningstar")).toBe("wield left flail;wield right morningstar")
    expect(ataxia_bluntWield("flail", "flail", "|")).toBe("wield left flail|wield right flail")
    expect(ataxia_twoHandWield("bastard")).toBe("wield bastard")
    sent = {}
    dofile(A .. "126_HANDS_AND_MAGGOTS.lua")
    expect(sent[1]).toBe("cq all;wield shield longsword;summon infestation;tyranny")
    character("Leviticus", "Mhaldor (3)")
    expect(ataxia_bluntWield("flail", "morningstar")).toBe("wield left flail343168;wield right morningstar511735")
    expect(ataxia_twoHandWield("bastard", true)).toBe("wield bastard405364;wipe bastard405364")
    sent = {}
    dofile(A .. "126_HANDS_AND_MAGGOTS.lua")
    expect(sent[1]).toBe("cq all;wield shield longsword441711;summon infestation;tyranny")
    ataxia.settings.weapons = { bastard = "bastard9" }
    expect(ataxia_twoHandWield("bastard")).toBe("wield bastard9")

    character("Somebody", "Ashtan (4)")
    target, shikudo = "Murray", { staffRef = function() return "staff5" end }
    ataxia.playersHere, ataxia.vitals, tAffs = { "Murray" }, { form = "Rain", kata = 2 }, { shield = true }
    shikudokick, shikudostaffone = { "frontkick left" }, { "kuro left" }
    dofile(L .. "shikudo/005_Shikudo_Needle_Logic.lua")
    sent = {}
    levishikudoneedleattack()
    expect(sent[1]:find("wield staff5;combo Murray shatter", 1, true) ~= nil).toBeTrue()
  end)

  it("no item id stands in an Infernal or a Shikudo script", function()
    local L = "src_new/scripts/levi_ataxia/levi/levi_scripts/"
    local files = { L .. "025_Infernal_Two_Hand.lua", L .. "dwb/001_Infernal_DWB_Logic_-_Levi.lua",
      L .. "shikudo/004_Levi_Dispatch.lua", L .. "shikudo/005_Shikudo_Needle_Logic.lua", L .. "shikudo/008_CC_Shikudo_Offense_ALL.lua",
      A .. "126_HANDS_AND_MAGGOTS.lua" }
    for _, n in ipairs({ "001_Double_Whirl_Normal", "002_Double_Whirl_Expend", "003_DoubleWhirl_Expend_Expend", "004_Double_Whirl_Normal_MS",
      "005_Assault_Torso", "006_MS_Double_Whirl_Expend", "007_Assault_Head", "008_Pulp" }) do files[#files + 1] = A .. "dual_blunt/" .. n .. ".lua" end
    local found = {}
    for _, path in ipairs(files) do
      local n = 0
      for l in io.lines(path) do
        n = n + 1
        if l:gsub("%-%-.*$", ""):find("%a%d%d%d%d%d") then found[#found + 1] = path:match("[^/]+$") .. ":" .. n end
      end
      expect(n > 10).toBeTrue()
    end
    expect(table.concat(found, " ")).toBe("")
  end)

  it("gold that drops goes where `levi setup basher goldpack` says, also outside a round", function()
    character("Somebody", "Ashtan (4)")
    ataxia.settings.goldcommand = "get gold;put gold in pack" -- what every new profile gets
    ataxiaBasher.goldPack = "pack222"
    dofile(T .. "clean-up/004_Gold_Dropped.lua")
    expect(sent[1]).toBe("queue addclear free get gold;put gold in pack222")
    ataxia.settings.goldcommand = "get gold;stash"
    dofile(T .. "clean-up/004_Gold_Dropped.lua")
    expect(sent[2]).toBe("queue addclear free get gold;stash")
  end)

  it("the hat, the pack and the palette of Leviticus stay out of another player's log", function()
    character("Somebody", "Ashtan (4)")
    matches = { "", "150000" }
    ataxia_partyCallAllowed = function() return true end
    ataxia_isClass = function() return false end
    for _, f in ipairs({ "012_STASH_GOLD.lua", "024_CAT_BOPALOPIA.lua", "highlighting/005_Mizik_Destroying_Mushrooms.lua" }) do
      dofile(T .. f)
    end
    expect(#sent).toBe(0)
    character("Leviticus", "Mhaldor (3)")
    for _, f in ipairs({ "012_STASH_GOLD.lua", "024_CAT_BOPALOPIA.lua", "highlighting/005_Mizik_Destroying_Mushrooms.lua" }) do
      dofile(T .. f)
    end
    expect(#sent).toBe(3)
    matches = nil
  end)

  it("the artefact list knows the bracers", function()
    character("Somebody", "Ashtan (4)")
    ataxia_artefact = function(power) return power == "frost_mastery" and { id = "444" } or nil end
    expect(ataxia_bracers("frost", "bracers417868")).toBe("bracers444")
    expect(ataxia_bracers("flame", "bracers151113")).toBeNil()
    ataxia_artefact = nil
  end)

  it("a name that the game has not sent yet is nobody's", function()
    character("Leviticus", "Mhaldor (3)")
    gmcp = {}
    expect(ataxia_isMaintainer()).toBeFalse()
    expect(ataxia_homeCity()).toBeNil()
  end)

  it("sd says the player's own wings, and the common word when it knows none", function()
    character("Somebody", "Ashtan (4)")
    dofile(A .. "014_DUANATHAR.lua")
    expect(sent[1]).toBe("say duanathar")
    mmp.settings = { duanatharan = true }
    dofile(A .. "014_DUANATHAR.lua")
    expect(sent[2]).toBe("say duanatharan")
  end)

  it("gold taken out of a pack stays in hand; only Leviticus puts it into the hat", function()
    character("Somebody", "Ashtan (4)")
    dofile(T .. "anti-theft_gold/001_Gold_from_pack.lua")
    expect(#sent).toBe(0)
    character("Leviticus", "Mhaldor (3)")
    dofile(T .. "anti-theft_gold/001_Gold_from_pack.lua")
    expect(sent[1]).toBe("put sovereigns in tophat")
  end)
end)

describe("a hunt: F1, the flee, the threshold", function()
  it("F1 in an area without a list says what to do", function()
    character("Somebody", "Ashtan (4)")
    ataxiaBasher_areabash()
    expect(said("No target list for the Test Wood")).toBeTrue()
    expect(said("Press F3 and walk")).toBeTrue()
    expect(ataxiaBasher.enabled).toBeNil()
  end)

  it("F1 in an area that the map does not know turns itself off and names F12", function()
    character("Somebody", "Ashtan (4)")
    ataxiaBasher.targetList["the Test Wood"] = { "a wolf" }
    ataxiaBasher_areabash()
    expect(said("Your map has no rooms for the Test Wood")).toBeTrue()
    expect(ataxiaBasher.enabled).toBeFalse()
    expect(did(events, "basher enabled")).toBeFalse()
    expect(#aliases).toBe(0)
  end)

  it("with a recorded path F1 walks to its start", function()
    character("Somebody", "Ashtan (4)")
    ataxiaBasher.targetList["the Test Wood"] = { "a wolf" }
    ataxiaBasherPaths["the Test Wood"] = { 21, 22 }
    ataxiaBasher_areabash()
    expect(aliases[1]).toBe("goto 21")
    expect(ataxiaBasher.enabled).toBeTrue()
    expect(did(events, "basher enabled")).toBeTrue()
  end)

  it("the harvester and the extractor stay off when the map has no rooms", function()
    character("Somebody", "Ashtan (4)")
    autoHarvesting, autoExtracting = nil, nil
    enable_harvester()
    enable_extractor()
    expect(autoHarvesting).toBeNil()
    expect(autoExtracting).toBeNil()
    expect(ataxiaBasher.enabled).toBeNil()
    expect(said("Your map has no rooms")).toBeTrue()
  end)

  it("an attack by a player walks us to OUR city", function()
    for _, c in ipairs({ { "Ashtan (4)", "Ashtan" }, { "Mhaldor", "Mhaldor" }, { "Cyrene (1)", "Cyrene" } }) do
      character("Somebody", c[1])
      ataxiaBasher.enabled = true
      ataxiaBasher_onAttacked(nil, "Villain", "Serpent")
      expect(aliases[1]).toBe("goto " .. c[2])
      expect(said("Fleeing to " .. c[2])).toBeTrue()
      expect(ataxiaBasher.enabled).toBeFalse()
    end
  end)

  it("a character with no city is told, and walks nowhere", function()
    character("Somebody", "(None)")
    ataxiaBasher.enabled = true
    ataxiaBasher_onAttacked(nil, "Villain", "Serpent")
    expect(#aliases).toBe(0)
    expect(said("You have no city to flee to")).toBeTrue()
    expect(ataxiaBasher.enabled).toBeFalse()
  end)

  it("a citizen of our own city does not make us leave the room; another one does", function()
    character("Somebody", "Ashtan (4)")
    local alerts = 0
    ataxiaBasher_alert = function() alerts = alerts + 1 end
    ataxiaBasher.enabled = true
    ataxiaNDB.players = { Friend = { city = "Ashtan" }, Other = { city = "Mhaldor" } }
    ataxia.playersHere = { "Friend" }
    ataxiaBasher_scanRoom()
    expect(ataxiaBasher_skipRoom).toBeFalse()
    ataxia.playersHere = { "Other" }
    ataxiaBasher_scanRoom()
    expect(ataxiaBasher_skipRoom).toBeTrue()
    expect(alerts).toBe(1)
  end)

  it("a citizen does not undo the skip for a stranger or for an ignored denizen", function()
    character("Somebody", "Ashtan (4)")
    ataxiaBasher_alert = function() end
    ataxiaBasher.enabled = true
    ataxiaNDB.players = { Friend = { city = "Ashtan" }, Other = { city = "Mhaldor" } }
    for _, here in ipairs({ { "Friend", "Other" }, { "Other", "Friend" } }) do
      ataxia.playersHere = here
      ataxiaBasher_scanRoom()
      expect(ataxiaBasher_skipRoom).toBeTrue()
    end
    ataxia.playersHere = { "Friend" }
    ataxiaBasher.mobIgnore = { "a dragon" }
    ataxia.denizensHere = { ["12"] = "a dragon" }
    ataxiaBasher_scanRoom()
    expect(ataxiaBasher_skipRoom).toBeTrue()
  end)

  it("`bash threshold` and the setup page set the percentage that the basher reads", function()
    character("Somebody", "Ashtan (4)")
    ataxia.vitals.maxhp = 5000
    ataxiaBasher.fleeThresholdPct = 25
    matches = { "bash threshold 2000", "2000" }
    dofile(A .. "configs/004_Set_Flee_Threshold.lua")
    expect(ataxiaBasher.fleeThresholdPct).toBe(40)
    expect(said("40% of your maximum")).toBeTrue()
    leviSetup.dispatch("basher flee 3000")
    expect(ataxiaBasher.fleeThresholdPct).toBe(60)
    expect(saves > 0).toBeTrue()
    matches = nil
  end)

  it("with the maximum health unknown the number waits, and no old percentage stays", function()
    character("Somebody", "Ashtan (4)")
    ataxiaBasher.fleeThresholdPct = 25
    expect(ataxiaBasher_setFleeHp(2000)).toBeNil()
    expect(ataxiaBasher.fleeThreshold).toBe(2000)
    expect(ataxiaBasher.fleeThresholdPct).toBeNil()
    expect(ataxiaBasher_setFleeHp("x")).toBeNil()
    expect(ataxiaBasher.fleeThreshold).toBe(2000)
  end)
end)

describe("the login", function()
  it("gives a word as the first target and calls nobody's name to the party", function()
    character("Somebody", "Ashtan (4)")
    ataxia_loginTarget()
    expect(target).toBe("Nobody")
    expect(#aliases).toBe(0)
    target = "Villain"
    ataxia_loginTarget()
    expect(target).toBe("Villain")
    character("Leviticus", "Mhaldor (3)")
    ataxia_loginTarget()
    expect(aliases[1]).toBe("t Penwize")
  end)

  it("goes to its end without the mapper package, and says that it is missing", function()
    character("Somebody", "Ashtan (4)")
    mmp = nil
    -- Everything that the login calls and this file did not load is a thing that can be called.
    local any
    any = setmetatable({}, { __index = function() return any end, __call = function() return any end,
                             __concat = function() return "" end, __newindex = function() end })
    local env = setmetatable({}, { __index = function(_, k)
      if k == "mmp" then return nil end
      local v = _G[k]
      if v ~= nil then return v end
      return any
    end, __newindex = function(_, k, v) _G[k] = v end })
    local f = setfenv(assert(loadfile(R .. "login/001_Login_Function.lua")), env)
    f()
    levilogin()
    expect(said("The Mudlet mapper is not installed")).toBeTrue()
    expect(target).toBe("Nobody") -- set near the end of the function
  end)
end)

describe("without the mapper package", function()
  it("the basher's two mapper calls work, and a mapper that is there is not touched", function()
    character("Somebody", "Ashtan (4)")
    mmp = nil
    expect(ataxia_mapperStub()).toBeTrue()
    mmp.pause("off")
    expect(mmp.speedWalkCounter).toBe(0)
    local paused = function() return "the mapper's own" end
    mmp = { startup = function() end, pause = paused, speedWalkCounter = 3 }
    expect(ataxia_mapperStub()).toBeFalse()
    expect(mmp.pause == paused).toBeTrue()
    expect(mmp.speedWalkCounter).toBe(3)
  end)

  it("F3 starts the basher", function()
    character("Somebody", "Ashtan (4)")
    mmp = nil
    ataxia_mapperStub()
    dofile("src_new/keys/levi_ataxia/levitax/movement_bashing/002_toggle_manual.lua")
    expect(ataxiaBasher.enabled).toBeTrue()
    expect(ataxiaBasher.manual).toBeTrue()
  end)
end)

describe("the installs", function()
  it("`atinstall` asks each time, not only the first time", function()
    character("Somebody", "Ashtan (4)")
    local installs = 0
    ataxia_installSystem = function() installs = installs + 1 end
    dofile(A .. "157_Install_Reset_System.lua")
    expect(installs).toBe(0)
    expect(said("type atinstall again within 5 seconds")).toBeTrue()
    dofile(A .. "157_Install_Reset_System.lua")
    expect(installs).toBe(1)
    dofile(A .. "157_Install_Reset_System.lua")
    expect(installs).toBe(1)
  end)

  it("`levi setup install ndb` and `all` leave a name database that has names", function()
    character("Somebody", "Ashtan (4)")
    local installs = 0
    ataxiaNDB_Install = function() installs = installs + 1 end
    ataxiaNDB.players = { Friend = { city = "Ashtan" } }
    leviSetup.dispatch("install ndb")
    leviSetup.dispatch("install all")
    expect(installs).toBe(0)
    expect(said("with 1 players. Nothing to do")).toBeTrue()
    ataxiaNDB.players = {}
    leviSetup.dispatch("install ndb")
    expect(installs).toBe(1)
  end)

  it("the guide and the install page take the word core, and the word ataxia from before the new name", function()
    for _, page in ipairs({ "guide", "install" }) do
      local shown = {}
      for _, word in ipairs({ "core", "ataxia", "at", "" }) do
        character("Somebody", "Ashtan (4)")
        leviSetup.dispatch(page .. " " .. word)
        shown[word] = table.concat(out, "\n")
      end
      expect(#shown.core > 100).toBeTrue()
      expect(shown.core).toBe(shown.ataxia)
      expect(shown.core).toBe(shown.at)
      expect(shown.core ~= shown[""]).toBeTrue()
      expect(shown[""]:find("levi setup " .. page .. " core", 1, true) ~= nil).toBeTrue()
    end
  end)

  it("`levi setup save` saves, and `levi setup tutorial` opens the walkthrough", function()
    character("Somebody", "Ashtan (4)")
    leviSetup.dispatch("save")
    expect(saves).toBe(1)
    local opened
    ataxiaTutorial = { dispatch = function(rest) opened = rest end }
    leviSetup.dispatch("tutorial hunt 2")
    expect(opened).toBe("hunt 2")
  end)
end)

describe("out of the tower", function()
  it("a climb that only we track is not active outside; with reporting on the tracker owns that", function()
    for _, auto in ipairs({ false, true }) do
      character("Somebody", "Ashtan (4)")
      ataxia.mnemosyne = { run = { active = true }, _auto = function() return auto end }
      ataxiaBasher.inMnemosyne = true
      ataxiaBasher_mnemLeft("test")
      expect(ataxiaBasher.inMnemosyne).toBeFalse()
      expect(ataxia.mnemosyne.run.active).toBe(auto)
    end
  end)
end)

describe("`mnem swarm leap` and `fly`", function()
  it("turn what the player cannot do off and on, and save it", function()
    character("Somebody", "Ashtan (4)")
    local cfg = { leap = true, fly = true }
    ataxia.mnemosyne = { swarm = { _cfg = function() return cfg end }, echo = ataxiaEcho, _cfg = function() return {} end }
    dofile(R .. "mnemosyne/003_Commands.lua")
    ataxia.mnemosyne.command("swarm leap off")
    ataxia.mnemosyne.command("swarm fly off")
    expect(cfg.leap).toBeFalse()
    expect(cfg.fly).toBeFalse()
    expect(saves).toBe(2)
    ataxia.mnemosyne.command("swarm leap on")
    expect(cfg.leap).toBeTrue()
  end)
end)

describe("Leviticus and the glass lily", function()
  it("a drop that fails is tried again after five minutes each time: the lilies are there", function()
    character("Leviticus", "Mhaldor (3)")
    local n = 0
    for _ = 1, 60 do clock = clock + 60; n = n + #sent; sent = {}; ataxia_lilyTick() end
    expect(n + #sent > 8).toBeTrue()
    expect(said("lily off")).toBeFalse()
  end)
end)

describe("a player with no glass lilies", function()
  it("three tries five minutes apart, then one an hour and a word how to stop it", function()
    character("Somebody", "Ashtan (4)")
    local function tries(seconds)
      local n = #sent
      for _ = 1, seconds / 60 do clock = clock + 60; ataxia_lilyTick() end
      return #sent - n
    end
    ataxia_lilyTick()
    expect(tries(600)).toBe(2)
    expect(said("lily off")).toBeTrue()
    expect(tries(3540)).toBe(0)
    expect(tries(60)).toBe(1)
    ataxia_lilyDropped() -- they got some: the hour from the drop, and the short retry is back
    expect(tries(3540)).toBe(0)
    expect(tries(60)).toBe(1)
    expect(tries(300)).toBe(1)
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
