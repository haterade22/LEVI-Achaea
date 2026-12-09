--- test_combo_progress.lua -- how close a combo boon on the offer screen brings us to its reward, and
--- the boons we hold after a paused climb was resumed (v4.7.564).
---
--- The user, 2026-12-03, at an offer screen with Ogre's Strike on it: "how close am I to it? How many
--- more do I have to get. Would influence my decision making". The screen, the game's own list of what
--- we held, and our wrong "1/3" are in kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt; the
--- game rows below are read out of that file.
---
--- The real modules (mnemosyne/001-004, 007, 010, 014, 015) and the real triggers (013, 016's
--- handler, 118) run here. The settings loader's merge is played by the test: it is tested in
--- test_settings.lua.

local mock = require("mock_mudlet")

local RAW = "kb/raw/live/mnemosyne_resume_boons_list_2026-12-03.txt"
local DIR = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/"

local SAVED = {}
local function setGlobal(name, value)
  if SAVED[name] == nil then SAVED[name] = { v = _G[name] } end
  _G[name] = value
end

-- The tracker's answers: each POST is answered at once, /run_exists as `serverHas` says.
local posts, serverHas, lastBody, reply = {}, true, nil, nil
setGlobal("yajl", {
  to_string = function(t) lastBody = t; return "JSON" end,
  to_value = function() return reply end,
})
setGlobal("postHTTP", function(_, url) posts[#posts + 1] = { url = url, body = lastBody } end)
setGlobal("getHTTP", function() end)
setGlobal("getEpoch", function() return 5000 end)
setGlobal("ataxia", { settings = { separator = ";", reporting = { enabled = true, token = "T" } } })
setGlobal("ataxiaBasher", { inMnemosyne = true })
setGlobal("ataxiaTemp", {})
setGlobal("resetBashingStats", nil)
setGlobal("ataxiaEcho", function() end)
setGlobal("ataxiaGoWade_onWadeCeased", nil)
setGlobal("matches", nil)
setGlobal("line", nil)
local realSave, realLoad = table.save, table.load
table.save, table.load = nil, nil

for _, f in ipairs({ "001_HTTP_Client.lua", "002_Reporter_API.lua", "003_Commands.lua", "004_Parsers.lua", "007_History.lua",
                     "010_Boon_Seed.lua", "014_Boon_Advisor.lua", "015_Boon_Combos.lua" }) do
  dofile(DIR .. f)
end
local M = ataxia.mnemosyne

local function copy(v)
  if type(v) ~= "table" then return v end
  local o = {}
  for k, x in pairs(v) do o[k] = copy(x) end
  return o
end
local LIB = copy(M.history.boonLibrary) -- what the seed teaches a new install

-- What is on disk: the last thing `_historySave` wrote.
local disk
M._historySave = function() disk = copy(M.history) end

local function reset(claims, run)
  mock.reset()
  posts, serverHas, disk = {}, true, nil
  ataxiaTemp = {}
  ataxiaBasher.inMnemosyne = true
  ataxia.settings.reporting = { enabled = true, token = "T" }
  M._queue, M._busy, M._capturing, M._ownedAdded, M._histSavePending = {}, false, false, nil, nil
  M.history = { run = run or 260, claims = {}, offers = {}, affixes = {}, library = {}, boonLibrary = copy(LIB) }
  for _, n in ipairs(claims or {}) do
    table.insert(M.history.claims, { run = run or 260, ripple = 11, name = n, rarity = "", echoes = 1 })
  end
  M.run = { active = true, ripple = 0, pendingMonsters = {}, lastOffered = {} }
  M._boonLibGen = (M._boonLibGen or 0) + 1
end

-- Answer every POST in the queue, in order.
local function answerAll()
  for _ = 1, 20 do
    local head = M._queue[1]
    if not head then return end
    reply = { ok = true }
    if head.endpoint == "/run_exists" then reply = { exists = serverHas, ripple = serverHas and 36 or nil }
    elseif head.endpoint == "/run_start" then reply = { public_id = "new" } end
    M._onDone(nil, M._baseUrl() .. head.endpoint, "BODY")
  end
end

local function posted(endpoint)
  local n = 0
  for _, p in ipairs(posts) do if p.url:sub(-#endpoint) == endpoint then n = n + 1 end end
  return n
end

local function fireTimers()
  local due = mock.active_timers
  mock.active_timers = {}
  for _, t in pairs(due) do if type(t.callback) == "function" then t.callback() end end
end

-- Mudlet closes and starts again: only what was saved is left, and the settings loader runs the real
-- `_clearStaleRun`. (An old copy of the history in the settings save: test_history_file.lua.)
local function restart()
  local saved = copy(disk)
  ataxiaTemp = {}
  M._queue, M._busy = {}, false
  M.history = saved
  M.run = { active = true, ripple = 36, paused = true, pendingMonsters = {}, lastOffered = {} }
  M._clearStaleRun()                        -- 002, from ataxia_loadSettings
end

local function body(file)
  local f = assert(io.open(TRIG .. file, "rb")); local s = f:read("*a"); f:close()
  return s
end

-- Run the real trigger on one physical row. The patterns used here are simple enough to translate.
local function trigger(file, text)
  local pat = body(file):match("%- pattern: ([^\r\n]+)")
  local lp = pat:gsub("%(common|[%a|]+%)", "(%%a+)"):gsub("%.%*%?", ".-"):gsub("\\(%a)", "%%%1"):gsub("\\%.", "%%.")
  local caps = { text:match(lp) }
  if #caps == 0 then return false end
  matches, line = { text }, text
  for i, c in ipairs(caps) do matches[i + 1] = c end
  dofile(TRIG .. file)
  matches, line = nil, nil
  return true
end

local function rawRows()
  local out = {}
  for l in io.lines(RAW) do out[#out + 1] = (l:gsub("\r$", "")) end
  return out
end

-- The game's BOON CLAIMED list of that screen, through trigger 013. Returns how many rows fired.
local function claimedList()
  local n = 0
  for _, l in ipairs(rawRows()) do if trigger("013_Boons_List_Row.lua", l) then n = n + 1 end end
  return n
end

local function screen(names)
  local list = {}
  for _, n in ipairs(names) do list[#list + 1] = { name = n } end
  mock.echoed_lines = {}
  M._echoBoonCallouts(list)
  return (table.concat(mock.echoed_lines, "\n"):gsub("<[%w_:, ]+>", ""):gsub("</b>", ""))
end

local function has(text, want) return text:find(want, 1, true) ~= nil end

local function heldNames()
  local n = 0
  for _ in pairs(M._heldBoons()) do n = n + 1 end
  return n
end

-- ─── the lines on the offer screen ──────────────────────────────────────────

describe("the offer screen says how close a combo boon brings us", function()
  it("the user's screen: Ogre's Speed is held, Ogre's Strike is offered", function()
    reset({ "Ogre's Speed" })
    local out = screen({ "Cavalry", "Hyperfixate", "Might of Minia", "Demagogue", "Ogre's Strike", "Restoration" })
    expect(has(out, "It All Ogre Now: you hold 1 of 3; with this one 2, then 1 more: Ogre's Defence")).toBeTrue()
    expect(has(out, "legendary: Your critical strikes deal 100% more damage.")).toBeTrue()
    expect(has(out, "Psychic Soul: you hold 0 of 3; with this one 1, then 2 more: Aurum Scales, Psychic Mastery")).toBeTrue()
  end)

  it("says so when this boon is the last one", function()
    reset({ "Ogre's Speed", "Ogre's Strike" })
    expect(has(screen({ "Ogre's Defence" }), "It All Ogre Now: THIS ONE COMPLETES IT (you hold 2 of 3)")).toBeTrue()
  end)

  it("an echo of a part we hold moves nothing", function()
    reset({ "Ogre's Speed" })
    expect(has(screen({ "(ECHO) Ogre's Speed" }),
      "It All Ogre Now: you hold 1 of 3, this one included; 2 more: Ogre's Defence, Ogre's Strike")).toBeTrue()
  end)

  it("a reward we have is not counted again", function()
    reset({ "Ogre's Speed", "Ogre's Strike", "Ogre's Defence", "It All Ogre Now" })
    local out = screen({ "Ogre's Speed" })
    expect(has(out, "It All Ogre Now: you have it already")).toBeTrue()
    expect(has(out, "100% more damage")).toBeFalse()
  end)

  it("marks a missing part that is on the same screen, and puts the closest chain first", function()
    reset({ "Energetic" })
    local out = screen({ "Argent Scales", "Electric Mastery" })
    local soul = out:find("Lightning Soul: you hold 1 of 3; with this one 2, then 1 more: Electric Mastery (also offered)", 1, true)
    local ivory = out:find("Ivory Scales: you hold 0 of 6; with this one 1, then 5 more", 1, true)
    expect(soul ~= nil).toBeTrue()
    expect(ivory ~= nil).toBeTrue()
    expect(soul < ivory).toBeTrue()
  end)

  it("says when a missing part can no longer be taken", function()
    reset({ "Ogre's Speed", "Glass Jaw" })
    M.history.boonLibrary["Ogre's Defence"].conflictsWith = { "Glass Jaw" }
    expect(has(screen({ "Ogre's Strike" }), "then 1 more: Ogre's Defence (locked out by Glass Jaw)")).toBeTrue()
  end)

  it("a combo boon with no known recipe says that, instead of nothing", function()
    reset({})
    M.history.boonLibrary["Sinuosity"].comboBoon = true
    expect(has(screen({ "Sinuosity" }), "what it combines into is not known yet")).toBeTrue()
  end)

  it("with no run tracked it names the parts and gives no count", function()
    reset({ "Ogre's Speed" })
    M.run.active = false
    local out = screen({ "Ogre's Strike" })
    expect(has(out, "needs 3 boons, this one and Ogre's Defence, Ogre's Speed")).toBeTrue()
    expect(has(out, "no run is tracked")).toBeTrue()
    expect(has(out, "with this one")).toBeFalse()
  end)

  -- One part: the reward is offered later, never given (0 grants in 742 offers of such rewards).
  it("a one-part recipe opens its reward and completes nothing", function()
    reset({})
    M._learnBoon("Renegotiate", "Gain 1 additional rerolls.", "common", 0, { unlocksFrom = { "Negotiator" } })
    local out = screen({ "Negotiator" })
    expect(has(out, "Renegotiate: this one opens it: later screens can offer it (it is not given)")).toBeTrue()
    expect(has(out, "COMBO boon")).toBeFalse()
    expect(has(out, "COMPLETES")).toBeFalse()
    local effects = table.concat(M.scoreBoon("Negotiator").effects, "|")
    expect(has(effects, "opens Renegotiate (offered later)")).toBeTrue()
    expect(has(effects, "completes")).toBeFalse()
    local last = table.concat(M.scoreBoon("Ogre's Defence", { held = { ["Ogre's Speed"] = true, ["Ogre's Strike"] = true },
      cats = {}, immune = {}, resists = {} }).effects, "|")
    expect(has(last, "completes It All Ogre Now")).toBeTrue()
  end)
end)

-- ─── the goals of this climb ────────────────────────────────────────────────

-- The user, 2026-12-03, about a table with the count and the missing boons: "this is perfect because
-- it shows me what boon I need to get to do it", and then "I also need to know the captone and what it
-- does to weigh what I should aim for".
describe("the combo goals: what to aim for", function()
  local function printed(fn)
    mock.echoed_lines = {}
    fn()
    return (table.concat(mock.echoed_lines, "\n"):gsub("<[%w_:, ]+>", ""):gsub("</b>", ""))
  end
  -- The user's climb at ripple 40: the game's own list, and what was claimed after it.
  local function ripple40()
    reset({ "Hyperfixate", "Ogre's Strike", "Academician", "Hawk Eyes", "Alacritous", "Adroit" }, 264)
    claimedList()
    mock.echoed_lines = {}
  end
  local function at(text, want)
    local i = text:find(want, 1, true)
    if not i then error("not printed: " .. want .. "\n--- in ---\n" .. text, 2) end
    return i
  end

  it("mnem goals: each started combo with its final boon, the missing boons and the effect", function()
    ripple40()
    local out = printed(function() M.command("goals") end)
    local ogre = at(out, "2/3   LEGENDARY  It All Ogre Now  still to get: Ogre's Defence")
    at(out, "Your critical strikes deal 100% more damage.")
    at(out, "2/3   RARE  Lightning Soul  still to get: Electric Mastery")
    at(out, "2/3   RARE  Luck of Spades  still to get: Prodigy")
    at(out, "2/3   RARE  Mental Stimulant  still to get: Expansive Mind")
    local rage = at(out, "2/4   LEGENDARY  Ragestrike  still to get: Rage Within, Reckless Rage")
    local ivory = at(out, "3/6   LEGENDARY  Ivory Scales  still to get: Aurum Scales, Azure Scales, Crimson Scales")
    local frost = at(out, "1/3   RARE  Frost Soul  still to get: Azure Scales, Cold Mastery")
    expect(ogre < rage and rage < ivory and ivory < frost).toBeTrue() -- the nearest to its end first
    expect(has(out, "Elementalist")).toBeFalse()                      -- in hand
    expect(has(out, "Trainwreck")).toBeFalse()                        -- not started
  end)

  it("an effect is printed whole, however long it is", function()
    ripple40()
    local out = printed(function() M.command("goals") end)
    at(out, "It requires at least 15 battlerage and does more damage the more rage is consumed.")
  end)

  -- The maintainer, 2026-12-07: "update the rareity to be bigger and bolder? I clicked hammer and nail here instead of the
  -- providence LEGENDARY". The rarity is a bold upper-case badge on its colour, in front of the name, not a word after it.
  it("the offer screen puts the rarity as a bold badge in front of the name", function()
    ripple40()
    mock.echoed_lines = {}
    M.offerSummary({ "Arcane Will", "Inflammable", "Expansive Mind", "Restoration" })
    local raw = table.concat(mock.echoed_lines, "\n")
    at(raw, "<b><white:purple> RARE </b><reset> <gold>Expansive Mind") -- Expansive Mind is rare (the RECOMMEND line)
    expect(has(raw, "<purple>rare  <grey>score")).toBeFalse() -- the old word after the name is gone
    expect(M.rarityBadge("legendary")).toBe("<b><black:orange> LEGENDARY </b><reset>")
    expect(M.rarityBadge("rare")).toBe("<b><white:purple> RARE </b><reset>")
    expect(M.rarityBadge(nil)).toBe("")
  end)

  it("the offer screen prints the ones that it brings closer, above the recommendation, and no other", function()
    ripple40()
    local out = printed(function() M.offerSummary({ "Arcane Will", "Inflammable", "Expansive Mind", "Restoration" }) end)
    at(out, "Combo goals on this screen")
    local mental = at(out, "2/3   RARE  Mental Stimulant  still to get: Expansive Mind (on this screen)")
    at(out, "When sipping mana, you will cure yourself of a random mental affliction.")
    expect(mental < at(out, "RECOMMEND")).toBeTrue()
    expect(has(out, "It All Ogre Now")).toBeFalse() -- 2 of 3, but Ogre's Defence is not offered
    expect(has(out, "Frost Soul")).toBeFalse()
    expect(has(out, "lso started")).toBeFalse()
  end)

  -- The user's live screen, 2026-12-03, v4.7.584, with the boons that the profile held of those chains:
  -- "the combo goals should only show if the still to get in listed IN the current boon options. If not,
  -- dont worry about showing it as I cannot get it anyways!"
  local SEVEN = { "Crimson Scales", "Flameheart", "Azure Scales", "Nightwalker", "Psychic Mastery",
                  "Asphyxiation Mastery", "Evocation of Earth", "Rage-Fuelled" }
  local function sevenStarted()
    reset(SEVEN)
    -- Not in the seed; the live profile learned it from its contemplate block.
    M._learnBoon("Elementalist", "As a master of the Elements, you deal 50% bonus elemental and physical damage.", "legendary", 0,
      { unlocksFrom = { "Evocation of Air", "Evocation of Earth", "Evocation of Fire", "Evocation of Water" } })
  end
  it("the user's screen: seven started, a part of none is offered, so it says nothing about them", function()
    sevenStarted()
    local offer = { "Antimagic Shell", "Dragonsoul", "Single Minded Focus", "Prodigy", "Corrupted Blood", "Restoration" }
    local out = printed(function() M.offerSummary(offer) end)
    at(out, "RECOMMEND")
    expect(has(out, "Combo goals")).toBeFalse()
    expect(has(out, "still to get")).toBeFalse()
    expect(has(out, "lso started")).toBeFalse()
    local all = printed(function() M.command("goals") end) -- the command still has them all
    for _, r in ipairs({ "2/3   RARE  Flame Soul", "2/3   RARE  Frost Soul", "1/3   RARE  Psychic Soul", "1/3   RARE  Vapour Soul",
                         "2/6   LEGENDARY  Ivory Scales", "1/4   LEGENDARY  Elementalist", "1/4   LEGENDARY  Ragestrike" }) do at(all, r) end
    expect(has(all, "on this screen")).toBeFalse()
  end)

  it("a boon that is a part of two started combos prints both, the nearest first", function()
    sevenStarted()
    local out = printed(function() M.offerSummary({ "Aurum Scales", "Cold Mastery", "Restoration" }) end)
    local frost = at(out, "2/3   RARE  Frost Soul  still to get: Cold Mastery (on this screen)")
    local psychic = at(out, "1/3   RARE  Psychic Soul  still to get: Aurum Scales (on this screen), Hyperfixate")
    local ivory = at(out, "2/6   LEGENDARY  Ivory Scales  still to get: Argent Scales, Aurum Scales (on this screen), Onyx Scales, Verdant Scales")
    expect(frost < psychic and frost < ivory).toBeTrue()
    expect(has(out, "Flame Soul")).toBeFalse()
    expect(has(out, "Vapour Soul")).toBeFalse()
  end)

  -- The user's live screen at ripple 9, 2026-12-03 (run 265, v4.7.567): it printed only "Combos started:
  -- Lightning Soul 1/3, Mirror Calm 1/3", with no missing boon and no effect.
  it("early in a climb the offer screen gives the missing boons and the effect too", function()
    reset({ "Aspect of Kkractle", "Hot Springs", "Shattered Glass", "Forgeweaver", "Energetic", "Indomitable",
            "Demagogue", "Death's Demise", "Bloodquell" }, 265)
    local out = printed(function() M.offerSummary({ "Electric Mastery", "Corrupted Current", "Plasmatic", "Restoration" }) end)
    at(out, "1/3   RARE  Lightning Soul  still to get: Argent Scales, Electric Mastery (on this screen)")
    at(out, "Gain immunity to electric damage for 60 seconds at the start of each new ripple.")
    expect(has(out, "Mirror Calm")).toBeFalse()
  end)

  it("with nothing started the offer screen says nothing, and the command says why", function()
    reset({ "Cavalry" })
    expect(has(printed(function() M.offerSummary({ "Cavalry", "Restoration" }) end), "ombo")).toBeFalse()
    at(printed(function() M.command("goals") end), "You hold no part of an unfinished combo in this climb.")
    M.run.active = false
    at(printed(function() M.command("goals") end), "No climb is tracked now")
  end)

  it("a chain with a part that we can no longer take is last, and never a goal on the screen", function()
    reset({ "Ogre's Speed", "Ogre's Strike", "Glass Jaw", "Energetic" })
    M.history.boonLibrary["Ogre's Defence"].conflictsWith = { "Glass Jaw" }
    local out = printed(function() M.command("goals") end)
    at(out, "cannot be completed: Glass Jaw locks out Ogre's Defence")
    expect(at(out, "1/3   RARE  Lightning Soul") < at(out, "2/3   LEGENDARY  It All Ogre Now")).toBeTrue()
    expect(has(printed(function() M.offerSummary({ "Ogre's Defence", "Cavalry" }) end), "2/3   LEGENDARY  It All Ogre Now")).toBeFalse()
  end)

  it("a reward in hand is no goal when the record lacks a part, and neither is one with every part", function()
    reset({ "It All Ogre Now", "Ogre's Speed", "Argent Scales", "Electric Mastery", "Energetic" })
    local out = printed(function() M.command("goals") end)
    at(out, "1/6   LEGENDARY  Ivory Scales")
    expect(has(out, "It All Ogre Now")).toBeFalse()
    expect(has(out, "Lightning Soul")).toBeFalse()
  end)

  it("a reward that the game only opens is no goal, and an unknown effect says so", function()
    reset({ "Negotiator", "Ogre's Speed", "Ogre's Strike" })
    M._learnBoon("Renegotiate", "Gain 1 additional rerolls.", "common", 0, { unlocksFrom = { "Negotiator" } })
    M.history.boonLibrary["It All Ogre Now"].description = nil
    local out = printed(function() M.command("goals") end)
    expect(has(out, "Renegotiate")).toBeFalse()
    at(out, "what it does is not known yet")
  end)
end)

-- ─── the game's own list ────────────────────────────────────────────────────

describe("BOON CLAIMED fills in what this run's claims do not have", function()
  it("the live list: 41 rows, and the count on the screen is then right", function()
    reset({}, 264)
    expect(has(screen({ "Ogre's Strike" }), "you hold 0 of 3")).toBeTrue()
    expect(claimedList()).toBe(41)
    expect(heldNames()).toBe(41)
    expect(has(screen({ "Ogre's Strike" }), "you hold 1 of 3; with this one 2, then 1 more: Ogre's Defence")).toBeTrue()
    expect(disk).toBeNil()                     -- one save for the list, not one for each row
    fireTimers()
    expect(#disk.claims).toBe(41)
    expect(has(table.concat(mock.echoed_lines, "\n"), "added")).toBeTrue()
  end)

  it("a second list adds nothing", function()
    reset({}, 264)
    claimedList()
    local n = #M.history.claims
    claimedList()
    expect(#M.history.claims).toBe(n)
  end)

  it("takes the game's echo count, and the next claim counts on from it", function()
    reset({ "Death's Demise" }, 264)
    claimedList()
    expect(M.history.claims[1].echoes).toBe(2)  -- the row is `Death's Demise   2   common`
    M._recordClaim("Death's Demise")
    expect(M.history.claims[#M.history.claims].echoes).toBe(3)
  end)

  it("adds nothing outside the tower or with no run", function()
    reset({}, 264)
    ataxiaBasher.inMnemosyne = false
    claimedList()
    expect(#M.history.claims).toBe(0)
    ataxiaBasher.inMnemosyne = true
    M.run.active = false
    claimedList()
    expect(#M.history.claims).toBe(0)
  end)
end)

-- ─── a claim, and the game's answer ─────────────────────────────────────────

-- The screens and both answers are live rows of 2026-12-03: kb/raw/live/boon_claim_refused_2026-12-03.txt.
-- The real alias and the real triggers 077 and 126 run here.
describe("a boon claim counts when the game says so", function()
  local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/mnemosyne/002_Boon_Claim.lua"
  local YES, NO = "A fulgent eddy falls still.", "No such echo of power lingers for you to claim."
  local R30 = { "Singed Flesh", "Physical Mastery", "Corrupted Cold", "Restoration" }
  local clock
  setGlobal("bardWarmarch", nil)
  for _, f in ipairs({ "selectString", "setBold", "fg", "deselect", "resetFormat" }) do setGlobal(f, function() end) end

  local function at(names, claims)
    reset(claims)
    clock = 5000
    getEpoch = function() return clock end
    M.run.lastOffered = names
    M._offerGoneAt, M._offerGoneWhy = nil, nil
    ataxiaTemp.mnemRerolls, ataxiaTemp.mnemOfferChain = 1, true -- one reroll on this screen
    bardWarmarch = nil
  end
  local function claim(text)
    matches = { "boon claim " .. text, text }
    dofile(ALIAS)
    matches = nil
  end
  local function game(text)
    local a = trigger("077_Boon_Claim_Confirmed.lua", text)
    local b = trigger("126_Boon_Claim_Refused.lua", text)
    expect(a ~= b).toBeTrue() -- each line is the line of one trigger
  end
  local function rows()
    local out = {}
    for _, c in ipairs(M.history.claims) do out[#out + 1] = c.name .. " " .. tostring(c.echoes) end
    return table.concat(out, ", ")
  end
  local function printed()
    return (table.concat(mock.echoed_lines, "\n"):gsub("<[%w_:, ]+>", ""):gsub("</b>", ""))
  end
  local function selected()
    for i = #M._queue, 1, -1 do
      if M._queue[i].endpoint == "/boons_selected" then return M._queue[i].payload.selected[1] end
    end
  end

  it("the live screen of ripple 30: the refused claim is nothing, and the next one is the first", function()
    at(R30)
    claim("physical mastery")
    expect(mock.sent_commands[1]).toBe("boon claim physical mastery")
    expect(rows()).toBe("")                       -- sent is not claimed
    game(NO)
    expect(rows()).toBe("")
    expect(selected()).toBeNil()
    expect(has(printed(), "Not claimed -- the game knows no option 'physical mastery'. On the screen: "
      .. "Singed Flesh, Physical Mastery, Corrupted Cold, Restoration.")).toBeTrue()
    expect(M._offerGone()).toBeFalse()            -- the screen is open, and its reroll still counts
    expect(M._rerollCount()).toBe(1)
    expect(ataxiaTemp.mnemOfferChain).toBeTrue()
    claim("physical mastery")
    game(YES)
    expect(rows()).toBe("Physical Mastery 1")
    expect(selected()).toBe("Physical Mastery")
    expect(M._offerGone()).toBeTrue()
    clock = clock + 60
    fireTimers()                                  -- the timers of both claims find nothing to do
    expect(rows()).toBe("Physical Mastery 1")
    expect(has(printed(), "UNCONFIRMED")).toBeFalse()
  end)

  it("the beginning of a name goes out as the name; a number and a wrong name go out as typed", function()
    at(R30)
    claim("phys")
    claim("2")
    claim("legendary")
    expect(table.concat(mock.sent_commands, "|")).toBe("boon claim Physical Mastery|boon claim 2|boon claim legendary")
  end)

  it("the echo of a boon that we hold is claimed by its plain name", function()
    at({ "(ECHO) Legacy", "Dulled Senses", "Iron Throat", "Restoration" }, { "Legacy" })
    claim("legacy")
    game(YES)
    expect(mock.sent_commands[1]).toBe("boon claim legacy")
    expect(rows()).toBe("Legacy 1, Legacy 2")
    expect(selected()).toBe("(ECHO) Legacy")      -- the tracker gets the name of the offer
  end)

  it("the combat flags wait for the answer too", function()
    at({ "Warmarch", "Death's Demise" })
    setGlobal("mnemDeathsDemise", false)
    claim("warm")
    expect(bardWarmarch).toBeNil()
    game(NO)
    expect(bardWarmarch).toBeNil()
    claim("warm")
    game(YES)
    expect(bardWarmarch).toBeTrue()               -- a flag of the alias
    claim("death's demise")
    expect(mnemDeathsDemise).toBeFalse()
    game(YES)
    expect(mnemDeathsDemise).toBeTrue()           -- a flag of M.BOON_FLAGS
  end)

  it("the command sent twice: the game takes one and refuses the other", function()
    at(R30)
    claim("physical mastery"); claim("physical mastery")
    game(YES); game(NO)
    expect(rows()).toBe("Physical Mastery 1")
    expect(M._offerGone()).toBeTrue()             -- the first one closed the screen
  end)

  it("no answer: it counts after four seconds, and says so", function()
    at(R30)
    claim("physical mastery")
    clock = clock + 3
    expect(M.checkClaimVerify()).toBeNil()
    clock = clock + 1.1
    fireTimers()
    expect(rows()).toBe("Physical Mastery 1")
    expect(has(printed(), "the game did not answer the claim of Physical Mastery. It counts as held")).toBeTrue()
    expect(M.checkClaimVerify()).toBeNil()        -- once
    expect(rows()).toBe("Physical Mastery 1")
  end)

  it("outside of the tower no answer is no claim, and an answer with no claim is nothing", function()
    at(R30)
    M.run.active, ataxiaBasher.inMnemosyne = false, false
    claim("warmarch")
    clock = clock + 10
    fireTimers()
    expect(bardWarmarch).toBeNil()
    expect(rows()).toBe("")
    game(YES); game(NO)
    expect(rows()).toBe("")
  end)

  -- The row is verbatim from the list of that climb. The record of a climb from before v4.7.595 has the refused claim.
  it("the game's list takes a claim away that it does not count", function()
    at(R30, { "Coarse Flesh", "Heroic Strength", "Heroic Strength", "Roll Hide" })
    M.history.claims[3].echoes = 2
    expect(trigger("013_Boons_List_Row.lua", "Heroic Strength                1          common")).toBeTrue()
    expect(rows()).toBe("Coarse Flesh 1, Heroic Strength 1, Roll Hide 1")
    expect(trigger("013_Boons_List_Row.lua", "Legacy                         2          rare")).toBeTrue()
    expect(trigger("013_Boons_List_Row.lua", "Legacy                         2          rare")).toBeTrue()
    expect(rows()).toBe("Coarse Flesh 1, Heroic Strength 1, Roll Hide 1, Legacy 2")
  end)

  getEpoch = function() return 5000 end
end)

-- ─── a new season (v4.7.599) ───────────────────────────────────────────────

describe("in a new season the offer screen marks a changed or new boon", function()
  local FUTURE = { { season = 3, year = 2099, month = 1, day = 1 } }
  local PAST = { { season = 3, year = 2000, month = 1, day = 1 } }
  -- Runs `f` with these season starts, and restores the real ones also when `f` fails: all test files
  -- share one Lua state (review of v4.7.599).
  local function withStarts(starts, f)
    local real = M._setSeasonStarts(starts)
    local ok, err = pcall(f)
    M._setSeasonStarts(real)
    if not ok then error(err, 0) end
  end

  it("CHANGED and NEW in Season 3, and nothing before it", function()
    reset({})
    M.history.boonLibrary["Ogre's Strike"].changedSeason = 3
    withStarts(FUTURE, function()
      expect(has(screen({ "Ogre's Strike" }), "Season 3")).toBeFalse()
    end)
    withStarts(PAST, function()
      expect(has(screen({ "Ogre's Strike" }), "CHANGED in Season 3")).toBeTrue()
      M.history.boonLibrary["Ogre's Strike"].changedSeason = nil
      M.history.boonLibrary["Ogre's Strike"].newSeason = 3
      expect(has(screen({ "Ogre's Strike" }), "NEW in Season 3")).toBeTrue()
    end)
  end)

  it("a whole CONTEMPLATE with no conflicts removes the conflict that the game took away", function()
    reset({})
    local rec = M.history.boonLibrary["Ogre's Strike"]
    rec.conflictsWith, rec.contemplatedAt = { "Hawk Eyes" }, 1
    local realCap = M._captureContemplate
    M._captureContemplate = function(cb)
      cb({ complete = true, rarity = "legendary", description = rec.description })
    end
    local ok, err = pcall(withStarts, PAST, function() M._boonFillNext({ "Ogre's Strike" }, 1, 0) end)
    M._captureContemplate = realCap
    if not ok then error(err, 0) end
    expect(M.history.boonLibrary["Ogre's Strike"].conflictsWith).toBeNil()
  end)
end)

-- ─── one climb, one run number ──────────────────────────────────────────────

describe("a paused climb keeps its run number over a restart", function()
  -- Ripple 36, WADE STILL, Mudlet closed and started.
  local function pausedAndRestarted()
    reset({ "Ogre's Speed" })
    M.onRipple("36")
    M.onRunPause()
    fireTimers()
    restart()
    posts = {}
  end

  it("the resume is the same run, here and on the tracker, and the first screen counts right", function()
    pausedAndRestarted()
    expect(M.run.active).toBeFalse()
    M.onRunStart()
    expect(has(screen({ "Ogre's Strike" }), "you hold 1 of 3")).toBeTrue() -- before any answer or list
    answerAll()
    M.onRipple("36")
    expect(M.history.run).toBe(260)
    expect(posted("/run_exists")).toBe(1)
    expect(posted("/run_start")).toBe(0)
    expect(M.history.climb.paused).toBeNil()    -- used up
  end)

  -- The boon bands trial (014): ONE WADE, ONE ARM, in every order of a restart, a resume and a new run number (review of
  -- vNEXT). Each case starts the cell at draw 2 (off), so a second draw in the same wade (draw 3: on) shows.
  local function bandCase(f)
    local savedSet, savedWades, savedGmcp = ataxia.settings.mnemBandRank, ataxiaWades, gmcp
    local savedChar = gmcp and gmcp.Char
    reset({ "Ogre's Speed" })
    ataxia.settings.mnemBandRank = nil
    ataxiaWades = { insights = function() return { bstat = {} } end }   -- the wade analysis is here (014 M.bandRankOn)
    gmcp = gmcp or {}
    gmcp.Char = { Status = { class = "Magi" } }
    local cell = "magi|" .. tostring((M.season()))
    M.history.bandTrial = { [cell] = 2 }
    local ok, err = pcall(f, cell)
    if savedGmcp then savedGmcp.Char = savedChar end
    gmcp, ataxia.settings.mnemBandRank, ataxiaWades = savedGmcp, savedSet, savedWades
    assert(ok, err)
  end

  -- Review of v4.7.644 (E): bandCase set `gmcp = gmcp or {}` and gave back only gmcp.Char: with no gmcp the empty table leaked.
  it("bandCase gives gmcp itself back: nil stays nil", function()
    local saved = gmcp
    gmcp = nil
    local ok, err = pcall(bandCase, function() end)
    local leaked = gmcp
    gmcp = saved
    assert(ok, err)
    expect(leaked).toBeNil()
  end)

  it("the trial's arm (014) is the same after a restart of a paused climb", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)     -- the first screen, before the climb has a record
      M.onRipple("36")
      M.onRunPause()
      fireTimers()
      restart()
      M.onRunStart()
      expect(M.run.bandRank).toBeNil()             -- the load cleared the run (002 _resetRun)
      expect((M.bandRankOn(true))).toBe(false)     -- the history gives it back: no new draw
      expect(M.history.bandTrial[cell]).toBe(3)
    end)
  end)

  it("the trial's arm survives a crash at the first screen, before any ripple and any other save", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)
      expect(disk.bandArm.arm).toBe(false)         -- the draw wrote the history file
      expect(disk.bandTrial[cell]).toBe(3)
      restart()                                    -- no climb record yet: the next ripple is a new run number (004)
      M.onRipple("1")
      expect(M.history.run).toBe(261)
      expect((M.bandRankOn(true))).toBe(false)     -- the arm went with the wade (M.bandArmCarry): no second draw
      expect(M.history.bandTrial[cell]).toBe(3)
      expect(M.history.bandArm.run).toBe(261)
    end)
  end)

  it("a resume whose pause ran out: the screen before the shallower ripple and the one after it have one arm", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)
      M.onRipple("36")
      M.onRunPause()
      fireTimers()
      restart()
      M.onRunStart()
      expect((M.bandRankOn(true))).toBe(false)     -- screen 1 of the new wade, before WADE STATUS: the old number's arm
      M.onRipple("1")                              -- the game shows ripple 1: the old climb ended unseen (004)
      expect(M.history.run).toBe(261)
      expect((M.bandRankOn(true))).toBe(false)     -- screen 2: the same arm
      expect(M.history.bandTrial[cell]).toBe(3)
    end)
  end)

  it("a resume whose pause ran out, with no screen before the shallower ripple, draws for the new wade", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)
      M.onRipple("36")
      M.onRunPause()
      fireTimers()
      restart()
      M.onRunStart()
      M.onRipple("1")
      expect(M.history.run).toBe(261)
      expect((M.bandRankOn(true))).toBe(true)      -- the old wade's arm stayed behind: draw 3
      expect(M.history.bandTrial[cell]).toBe(4)
    end)
  end)

  -- The same two cases with NO restart (review of vNEXT): the old climb's screen set run.bandRankRun in this session, and
  -- without the clear at the resume (004 onRunStart) `bandArmCarry` took it as a screen of the new wade.
  it("same session: a resume whose pause ran out, with no screen before the shallower ripple, draws", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)
      M.onRipple("36")
      M.onRunPause()
      fireTimers()
      M.onRunStart()
      expect(M.run.bandRankRun).toBeNil()          -- the resume forgets the screen of the old climb
      M.onRipple("1")
      expect(M.history.run).toBe(261)
      expect((M.bandRankOn(true))).toBe(true)      -- draw 3, as after a restart
      expect(M.history.bandTrial[cell]).toBe(4)
    end)
  end)

  it("same session: a resume whose pause ran out, screen before the shallower ripple: one arm", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)
      M.onRipple("36")
      M.onRunPause()
      fireTimers()
      M.onRunStart()
      expect((M.bandRankOn(true))).toBe(false)     -- screen 1 of the new wade, before WADE STATUS
      M.onRipple("1")
      expect(M.history.run).toBe(261)
      expect((M.bandRankOn(true))).toBe(false)     -- screen 2: the same arm
      expect(M.history.bandTrial[cell]).toBe(3)
    end)
  end)

  it("a start line never carries the arm: the next wade draws", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)     -- a wade that ended at its first screen, before any ripple
      M._startLocal()
      expect(M.history.run).toBe(261)
      expect((M.bandRankOn(true))).toBe(true)
      expect(M.history.bandTrial[cell]).toBe(4)
    end)
  end)

  -- Review of v4.7.644 (H): after a reload `run.bandRank` is nil while the history knows the wade's arm.
  it("mnem bands says this wade's arm from the history when the run has none", function()
    bandCase(function(cell)
      M.history.bandTrial[cell] = 3                -- the next draw is on
      expect((M.bandRankOn(true))).toBe(true)
      M.run.bandRank = nil                         -- the load cleared the run (002 _resetRun)
      mock.echoed_lines = {}
      M.command("bands")
      expect(has(table.concat(mock.echoed_lines, "\n"), "(this wade: on)")).toBeTrue()
      M.history.bandArm.ended = true               -- an ended wade's arm is no arm of this wade
      mock.echoed_lines = {}
      M.command("bands")
      expect(has(table.concat(mock.echoed_lines, "\n"), "this wade")).toBeFalse()
    end)
  end)

  -- Review of v4.7.644 (J): a start line missed after a seen end: the next wade's first screen read the ended wade's arm (no
  -- draw), and the ripple's new number carried it. Two wades shared one arm.
  it("an ended wade's arm is not the next wade's: its first screen draws, and the ripple carries the new arm", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)     -- wade 260: draw 2
      expect(M.history.bandTrial[cell]).toBe(3)
      M.onRipple("5")
      ataxiaWades.onEnd = function() end           -- the wade log (020), as 004 calls it
      M.onRunEnd()                                 -- its end line, confirmed
      expect(M.history.bandArm.ended).toBeTrue()
      M.run.active = false
      ataxiaBasher.inMnemosyne = true
      expect((M.bandRankOn(true))).toBe(true)      -- the next wade, no start line seen: draw 3
      expect(M.history.bandTrial[cell]).toBe(4)
      M.onRipple("1")
      expect(M.history.run).toBe(261)
      expect(M.history.bandTrial[cell]).toBe(4)    -- the ripple's new number moved the new arm; no second draw
      expect(M.history.bandArm.run).toBe(261)
      expect(M.history.bandArm.arm).toBe(true)
      expect((M.bandRankOn(true))).toBe(true)
      expect(M.history.bandTrial[cell]).toBe(4)
    end)
  end)

  -- Review of e183acac (J narrower): only the CONFIRMED end line ends the arm. `mnem end` (002 _endLocal) typed inside the tower
  -- ended the local run but not the wade: its next screen redrew the arm in the same wade.
  it("mnem end (_endLocal) leaves the arm alone; the confirmed end line marks it ended", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)
      M._endLocal()
      expect(M.history.bandArm.ended).toBeNil()
      expect(M.history.bandArm.arm).toBe(false)
      ataxiaWades.onEnd = function() end
      M.onRunEnd()
      expect(M.history.bandArm.ended).toBeTrue()
    end)
  end)


  -- Review of 6da8eeb1 (4): `mnem end` inside the tower (002 _endLocal -> _resetRun) cleared `run.bandRankRun`; the next ripple made
  -- a new number, bandArmCarry saw no "used" and a rippled arm and left it, and the next screen drew a second arm in the same wade.
  it("mnem end inside the tower keeps the wade's arm: the next ripple carries it, no second draw", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)     -- draw 2: counter 3
      M.onRipple("5")
      M._endLocal()
      M.onRipple("6")
      expect((M.bandRankOn(true))).toBe(false)     -- the same arm
      expect(M.history.bandTrial[cell]).toBe(3)
    end)
  end)


  -- Review of 3cd86e16 (1): `_endLocal` kept the arm on EVERY call. `mnem end` OUTSIDE the tower (after a missed end line) kept
  -- the old wade's arm into the next wade, whose missed start line and first ripple then carried it: no draw for the new wade.
  it("mnem end outside the tower drops the arm: the next wade (missed start line) draws its own", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)     -- wade 260: draw 2, counter 3
      M.onRipple("5")                              -- the wade had ripples: its arm is not "not rippled"
      ataxiaBasher.inMnemosyne = false             -- the end line was missed; mnemLeft cleared the flag
      M._endLocal()
      expect(M.run.bandRank).toBeNil()
      ataxiaBasher.inMnemosyne = true              -- the next wade: no start line seen
      M.onRipple("1")
      expect(M.history.run).toBe(261)
      expect((M.bandRankOn(true))).toBe(true)      -- draw 3 of the pair: on
      expect(M.history.bandTrial[cell]).toBe(4)
    end)
  end)

  it("after onRunEnd the next wade's screen (no start line) draws and says the trial line again", function()
    bandCase(function(cell)
      local realEcho = M.echo
      M.echo = function() end
      local okS, errS = pcall(M.offerSummary, { "Arcane Will", "Restoration" })   -- says the trial line once: sets bandRankSaid
      M.echo = realEcho
      assert(okS, errS)
      expect(M.run.bandRank).toBe(false)
      expect(M.run.bandRankSaid).toBe(M.history.run)   -- review of 38886b46: it was nil before the end, so the check below proved nothing
      ataxiaWades.onEnd = function() end
      M.onRunEnd()                                 -- real end: mnemLeft clears inMnemosyne, then _endLocal
      expect(M.run.bandRankSaid).toBeNil()
      expect(M.run.bandRank).toBeNil()
      ataxiaBasher.inMnemosyne = true
      M.run.active = false
      expect((M.bandRankOn(true))).toBe(true)
      expect(M.history.bandTrial[cell]).toBe(4)
    end)
  end)

  -- Review of 6da8eeb1 (5): `mnem bands` showed "(this wade: ...)" from the history's arm with no in-wade test.
  it("mnem bands says nothing of this wade's arm outside a wade", function()
    bandCase(function(cell)
      M.history.bandTrial[cell] = 3
      expect((M.bandRankOn(true))).toBe(true)
      M.run.bandRank, M.run.active = nil, false
      ataxiaBasher.inMnemosyne = false
      mock.echoed_lines = {}
      M.command("bands")
      expect(has(table.concat(mock.echoed_lines, "\n"), "this wade")).toBeFalse()
      ataxiaBasher.inMnemosyne = true                -- in the tower again (a reload gap): the arm is this wade's
      mock.echoed_lines = {}
      M.command("bands")
      expect(has(table.concat(mock.echoed_lines, "\n"), "(this wade: on)")).toBeTrue()
    end)
  end)


  -- Review of 3cd86e16 (6): `mnem bands` read `run.bandRank` whatever number it was drawn under.
  it("mnem bands: a kept run.bandRank of another run's number is no arm of this wade", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)
      M.history.bandArm = nil                        -- nothing of this wade in the history
      M.run.bandRank, M.run.bandRankRun = true, M.history.run - 1
      ataxiaBasher.inMnemosyne = true
      mock.echoed_lines = {}
      M.command("bands")
      expect(has(table.concat(mock.echoed_lines, "\n"), "this wade")).toBeFalse()
      M.run.bandRankRun = M.history.run              -- its own number: the run's copy is the arm
      mock.echoed_lines = {}
      M.command("bands")
      expect(has(table.concat(mock.echoed_lines, "\n"), "(this wade: on)")).toBeTrue()
      M.run.bandRank = false                         -- review of 38886b46: `cond and false or nil` read an off arm as nil
      mock.echoed_lines = {}
      M.command("bands")
      expect(has(table.concat(mock.echoed_lines, "\n"), "(this wade: off)")).toBeTrue()
    end)
  end)

  -- Review of 38886b46: an old save holds `bandNoTrial` as the bare number; M.bandArmEnd ended only a table, and the next
  -- wade with the same number (a missed start line) stayed without the trial.
  it("an old save's bare-number bandNoTrial ends with the wade", function()
    bandCase(function(cell)
      M.history.bandArm = nil
      M.history.bandNoTrial = M.history.run
      expect(select(2, M.bandRankOn(true))).toBe("default")
      M.bandArmEnd()
      expect(type(M.history.bandNoTrial)).toBe("table")
      expect(M.history.bandNoTrial.ended).toBe(true)
      expect(select(2, M.bandRankOn(true))).toBe("trial")
      expect(M.history.bandTrial[cell]).toBe(3)
    end)
  end)

  it("a pause (WADE STILL) does not end the wade's arm", function()
    bandCase(function(cell)
      expect((M.bandRankOn(true))).toBe(false)
      M.onRipple("5")
      M.onRunPause()
      expect(M.history.bandArm.ended).toBeNil()
      expect(M.history.bandArm.run).toBe(M.history.run)
    end)
  end)

  -- K was tried and reverted (review of e183acac): a WADE STILL at ripple 0 wrote `climb { ripple = 0, paused }`; the WADE after it
  -- resumed with mnemResumedAt = 0, `deep < 0` is never true, and a new climb was filed under the old (even an ended) run number.
  it("reporting off: an ended wade, a screen with no start line, WADE STILL, restart, WADE: the next ripple 1 is a new run", function()
    bandCase(function(cell)
      ataxia.settings.reporting = { enabled = false }
      expect((M.bandRankOn(true))).toBe(false)     -- wade 260, its arm
      M.onRipple("5")
      ataxiaWades.onEnd = function() end           -- the wade log (020), as 004 calls it
      M.onRunEnd()                                 -- its end line
      M.run.active, M.run.ripple = false, 0
      ataxiaBasher.inMnemosyne = true
      expect((M.bandRankOn(true))).toBe(true)      -- no start line seen: a screen of the next wade draws
      M.onRunPause()                               -- WADE STILL before any ripple of it
      fireTimers()
      restart()
      M.onRunStart()                               -- WADE
      M.onRipple("1")
      expect(M.history.run).toBe(261)              -- not the ended climb's number 260
    end)
  end)

  it("a tracker that no longer has the run gets a new one; our number stays", function()
    pausedAndRestarted()
    serverHas = false
    M.onRunStart()
    answerAll()
    M.onRipple("36")
    expect(posted("/run_start")).toBe(1)
    expect(M.run.active).toBeTrue()
    expect(M.history.run).toBe(260)
  end)

  it("a wade that breaks off and is sent again is still the resume", function()
    pausedAndRestarted()
    M.onRunStart()
    expect(trigger("118_Wade_Ceased.lua", "You cease wading into the depths of the Mnemosyne.")).toBeTrue()
    M.onRipple("36")                            -- WADE STATUS typed outside
    M.onRunStart()
    M.onRipple("36")
    answerAll()
    expect(M.history.run).toBe(260)
    expect(posted("/run_start")).toBe(0)
  end)

  it("a shallower ripple after the resume is a new climb", function()
    pausedAndRestarted()
    M.onRunStart()
    M.onRipple("1")
    expect(M.history.run).toBe(261)
    expect(heldNames()).toBe(0)
    answerAll()
    expect(posted("/run_start")).toBe(1)
  end)

  it("after the confirmed end the next wade is a new climb", function()
    reset({ "Ogre's Speed" })
    M.onRipple("36")
    M.onRunPause()
    M.onRunEnd()
    expect(M.history.climb).toBeNil()
    restart()
    M.onRunStart()
    expect(M.history.run).toBe(261)
  end)

  it("...also when the tracker never said that the run is active", function()
    reset({ "Ogre's Speed" })
    M.onRipple("36")
    M.onRunPause()
    M.run.active = false
    M.onRunEnd()
    expect(M.history.climb).toBeNil()
    expect(disk.climb).toBeNil()
  end)

  it("a reload in the middle of a climb goes on under the same number", function()
    reset({ "Ogre's Speed" })
    M.onRipple("12")
    fireTimers()
    restart()
    M.onRipple("13")                            -- the tracker has not answered yet
    expect(M.history.run).toBe(260)
    expect(heldNames()).toBe(1)
    fireTimers()
    restart()
    M.onRipple("2")                             -- shallower: another climb, its start line missed
    expect(M.history.run).toBe(261)
  end)
end)

-- ─── reporting off: the shipped default (v4.7.568) ──────────────────────────
-- A player with no token had no run at all: no boon was ever held, the depth stayed 0 and the advisor's
-- block was never printed. The run is now tracked on their own disk, and nothing is sent.

describe("with reporting off the climb is tracked on our own disk, and nothing is sent", function()
  local function off(settings)
    reset({})
    ataxia.settings.reporting = settings or { enabled = false }
    M.run.active = false
    M.history.climb = nil
  end

  -- The real offer screen (RAW rows 17 to 32) through the real capture.
  local function offerScreen()
    local rows = rawRows()
    M.onBoonsOffered()
    for i = 17, 32 do
      line = rows[i]
      for _, t in pairs(mock.active_triggers) do
        if t.regex and t.pattern == "^.*$" and type(t.callback) == "function" then t.callback() end
      end
    end
    line = nil
    mock.active_triggers = {}
  end

  local function climb()
    M.onRunStart()
    M.onRipple("36")
    offerScreen()
    M.onBoonClaim("ogre's strike")
    M.onBoonClaimConfirmed()
  end

  it("a wade starts a run with its own number, and the game's ripple line is the depth", function()
    off()
    M.onRunStart()
    expect(M.run.active).toBeTrue()
    expect(M.history.run).toBe(261)
    M.onRipple("31")
    expect(M.run.ripple).toBe(31)
    expect(#posts).toBe(0)
  end)

  it("a claimed boon is held, so the next screen counts it", function()
    off()
    climb()
    expect(M.history.claims[1].name).toBe("Ogre's Strike")
    expect(M.history.claims[1].run).toBe(261)
    expect(has(screen({ "Ogre's Speed" }), "you hold 1 of 3")).toBeTrue()
    expect(#posts).toBe(0)
  end)

  it("the offer goes into the local history, once for a screen that is printed twice", function()
    off()
    M.onRunStart()
    M.onRipple("36")
    offerScreen()
    local n = #M.history.offers
    expect(n > 0).toBeTrue()
    offerScreen()
    expect(#M.history.offers).toBe(n)
  end)

  it("the advisor's block is printed for the screen", function()
    off()
    M.onRunStart()
    M.onRipple("36")
    local judged
    local realSummary, realContemplate = M.offerSummary, M._boonScreenContemplate
    M.offerSummary = function(list) judged = list end
    M._boonScreenContemplate = function() return false end
    offerScreen()
    fireTimers()
    M.offerSummary, M._boonScreenContemplate = realSummary, realContemplate
    expect(judged ~= nil and judged[1].name).toBe("Cavalry")
  end)

  it("a token with reporting switched off sends nothing either", function()
    off({ enabled = false, token = "T" })
    climb()
    M.onRunPause()
    M.onRunStart()
    M.onRipple("36")
    M.onRunEnd()
    fireTimers()
    expect(#posts).toBe(0)
  end)

  it("a pause and a restart keep the number and the boons; outside of the tower no run is active", function()
    off()
    climb()
    M.onRunPause()
    expect(M.run.active).toBeFalse()
    fireTimers()
    restart()
    ataxia.settings.reporting = { enabled = false }
    M.onRunStart()
    expect(M.run.active).toBeTrue()
    expect(M.history.run).toBe(261)
    expect(heldNames()).toBe(1)
    M.onRipple("36")
    expect(M.history.climb.paused).toBeNil()
    expect(#posts).toBe(0)
  end)

  it("a pause of a climb that we did not see start is put on no old climb", function()
    off()
    M.onRunPause()
    expect(M.history.climb).toBeNil()
  end)

  it("the confirmed end closes it: the next wade is a new climb at depth 0", function()
    off()
    climb()
    M.onRunEnd()
    expect(M.run.active).toBeFalse()
    expect(M.run.ripple).toBe(0)
    expect(M.history.climb).toBeNil()
    M.onRunStart()
    expect(M.history.run).toBe(262)
    expect(heldNames()).toBe(0)
  end)

  it("a ripple line that is read again outside of the tower starts nothing", function()
    off()
    ataxiaBasher.inMnemosyne = false
    M.onRipple("31")
    expect(M.run.active).toBeFalse()
    expect(M.run.ripple).toBe(0)
  end)

  it("WADE STATUS outside of the tower leaves a stilled climb still", function()
    off()
    climb()
    M.onRunPause()
    M.onRipple("36") -- the tower flag can be late: it is still true in this test
    expect(M.run.active).toBeFalse()
    expect(M.history.climb.paused).toBeTrue()
  end)

  it("a wade that broke off is no run", function()
    off()
    M.onRunStart()
    expect(M.run.active).toBeTrue()
    dofile(TRIG .. "118_Wade_Ceased.lua")
    expect(M.run.active).toBeFalse()
  end)

  it("a boon screen opens the climb again when we took ourselves for outside", function()
    off()
    climb()
    M.run.active = false
    offerScreen()
    expect(M.run.active).toBeTrue()
    expect(M.history.run).toBe(261)
  end)

  it("a boon that the game once did not know is asked again when the screen names it", function()
    off()
    M.onRunStart()
    M.onRipple("36")
    M.history.boonUnknown = { ["Cavalry"] = 3 }
    offerScreen()
    expect(M.history.boonUnknown["Cavalry"]).toBeNil()
  end)

  it("`mnem end` and `mnem start` work on our own record", function()
    off()
    climb()
    M.endRun()
    expect(M.run.active).toBeFalse()
    expect(M.history.climb).toBeNil()
    M.startRun()
    expect(M.run.active).toBeTrue()
    expect(M.history.run).toBe(262)
    expect(#posts).toBe(0)
  end)

  it("`mnem on` in a climb starts it on the server at our depth, and our boons stay", function()
    off({ enabled = false, token = "T" })
    climb()
    local realSettings = ataxia_saveSettings
    setGlobal("ataxia_saveSettings", function() end)
    dofile(DIR .. "003_Commands.lua")
    serverHas = false
    M.command("on")
    answerAll()
    ataxia_saveSettings = realSettings
    expect(posted("/run_start")).toBe(1)
    expect(posted("/ripple_level")).toBe(1)
    expect(M.run.active).toBeTrue()
    expect(M.run.ripple).toBe(36)
    expect(M.history.run).toBe(261)
    expect(heldNames()).toBe(1)
  end)
end)

table.save, table.load = realSave, realLoad
for name, s in pairs(SAVED) do _G[name] = s.v end
