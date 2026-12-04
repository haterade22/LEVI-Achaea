--- test_magi_pharaus.lua -- Pharaus's Magi routes (v4.7.616): xx fire path 1 and 2, vv glaciate path, cc MagiLock
--
-- Sources (PLAYER): kb/raw/players/magi-pharaus-paths-2026-12-04.txt (the glaciate and fire paths),
-- kb/raw/players/magi-pharaus-lock-2026-12-04.txt (MagiLock); curated in .claude/classes/magi.md, "Pharaus's routes".
--
-- What this file loads is REAL: the affliction API (017), the V3 tracker (007, 008), 001_Resonance, 004_Magi_Offense,
-- the bodies of the vv, mm and help aliases, and the triggers enamation/004 and general/025. Resonance reaches the
-- offense through gmcp charstats and get_resonance, as in the game.
--
-- THE WALKS. No Magi model exists in tools/sim (it is Serpent only), so each route is also walked here through a
-- small model of the game: every cast raises each plane it draws on by one level (our logs, magi.md "Resonance
-- System"), a plane loses one level 8.5 s after the last cast on it (OURS: 8.4 to 8.7 s, 47 fades), and our
-- equilibrium is the BASE x0.85 (the Aldar Diadem; kb/mechanics/balance-and-queueing.md). The resonance effects are
-- the wiki's (Elementalism.wiki:62). Firelash's base is not given (ABADMIN 704: "Equilibrium"); 2.4 s is assumed.
-- Each walk asserts the order the route casts in and that every gate holds when the spell goes out.
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

local before = {}
for k, v in pairs(_G) do before[k] = v end
local savedContains = table.contains
local savedEpoch = getEpoch

local MAGE = "src_new/scripts/levi_ataxia/levi/levi_scripts/mage/"
local ALIASES = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"
local TRIGGERS = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local NAME = "Xarthus"

magi = nil
for _, k in ipairs({ "afflictionStatesV3", "affConfigV3", "simpleAffsV3", "affCacheV3", "targetBurningLevelV3",
  "affLastConfirmedV3", "targetDefensesV3", "cureBalancesV3", "cureBalanceTimerIDsV3", "passiveCooldownsV3",
  "negativeConfirmTimersV3", "tAffsV2", "tAffStacksV2" }) do
  _G[k] = nil
end
ataxia = { afflictions = {}, settings = {} }
ataxiaTemp, tAffs, affTimers = {}, {}, {}
target = NAME
partyrelay = false
targetHealth, php = nil, nil
gmcp = { Char = { Status = { class = "Magi" }, Vitals = { bal = "1", eq = "1", charstats = {} } } }

-- The clock the routes read (calcifyAge), moved by the walks.
local clock = 1000
getEpoch = function() return clock end

local loadErr
for _, f in ipairs({
  "src_new/scripts/levi_ataxia/levi/ataxia/017_Affliction_Management.lua",
  "src_new/scripts/levi_ataxia/levi/ataxia/affliction_tracking_core/007_Branching_State_Tracker.lua",
  "src_new/scripts/levi_ataxia/levi/ataxia/affliction_tracking_core/008_V3_Integration.lua",
  MAGE .. "001_Resonance.lua",
  MAGE .. "004_Magi_Offense.lua",
}) do
  local okLoad, errLoad = pcall(dofile, f)
  if not okLoad then loadErr = "Failed to load " .. f .. ": " .. tostring(errLoad); break end
end
table.contains = table.contains or function(t, v)
  for _, x in pairs(t) do if x == v then return true end end
  return false
end

local function bodyOf(path)
  local fh = assert(io.open(path, "r"))
  local src = fh:read("*a"); fh:close()
  return assert((loadstring or load)(assert(src:match("%]%]%-%-\r?\n(.*)$"), "no header: " .. path), "=" .. path))
end

local sent, echoes = {}, {}
send = function(cmd) sent[#sent + 1] = cmd end
cecho = function(s) echoes[#echoes + 1] = s end
echo = function(s) echoes[#echoes + 1] = s end
ataxiaEcho = function(s) echoes[#echoes + 1] = s end
local function said() return table.concat(echoes, "\n") end

local LEVEL = { "Minor", "Moderate", "Major" }
local function reso(r)
  local stats = {}
  for _, plane in ipairs({ "air", "earth", "fire", "water" }) do
    local n = r[plane] or 0
    if n > 0 then stats[#stats + 1] = "R" .. plane .. ": " .. LEVEL[n] end
  end
  gmcp.Char.Vitals.charstats = stats
  get_resonance()
end

local function affs(list)
  local s = {}
  for _, a in ipairs(list) do s[a] = true end
  afflictionStatesV3 = { { affs = s, prob = 1.0 } }
  simpleAffsV3 = {}
  rebuildCacheV3()
end

local function world(opts)
  opts = opts or {}
  target = NAME
  sent, echoes = {}, {}
  local st = magi.offense.state
  magi.offense.reset()
  st.sentAt = nil
  st.mode = opts.mode or "fire"
  st.scalded = opts.scalded or false
  st.conflagrated = opts.conflagrated or false
  st.shalestorm = opts.shalestorm or false
  st.burns = opts.burns or 0
  targetHealth, php = opts.hp, nil
  ataxiaTemp = {}
  -- An hp given is our ASSESS of this target (698's stamp), `hpAge` s ago: the kill decisions read only that.
  if opts.hp then
    ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = opts.hp, NAME, clock - (opts.hpAge or 0)
  end
  st.efreetiAt, st.efreetiReminded = nil, false
  -- Our target is in the room (gmcp lists it): the stormhammer needs it (magi.offense.targetHere).
  ataxia.playersHere, targetIshere = { NAME }, nil
  magi.resonanceAt = {}
  magi.resonance.air, magi.resonance.earth, magi.resonance.fire, magi.resonance.water = 0, 0, 0, 0
  affs(opts.affs or {})
  reso(opts.reso or {})
end

local function round()
  sent = {}
  magi.offense.state.sentAt = nil
  magi.offense.dispatch()
  local cmd = sent[#sent]
  return cmd and cmd:match("queue addclearfull freestand (.-)::assess") or cmd
end
local function T(spell) return (spell:gsub("<T>", NAME)) end

----------------------------------------------------------------
-- The game model for the walks
----------------------------------------------------------------
local FACTOR = 0.85
local FADE = 8.5
local BASE = { magma = 2.3, bombard = 2.4, shalestorm = 2.4, mudslide = 2.3, dehydrate = 2.3, firelash = 2.4,
  conflagrate = 2.35, emanation = 2.4, freeze = 3.0, hypothermia = 2.6, glaciate = 3.0, fulminate = 2.4,
  scintilla = 1.84, destroy = 3.6, stormhammer = 6.0 }
local PLANES = { magma = { "earth", "fire" }, bombard = { "air", "earth" }, mudslide = { "earth", "water" },
  dehydrate = { "fire", "water" }, firelash = { "fire" }, fulminate = { "air", "fire" }, freeze = { "air", "water" } }
-- What a plane gives as it grows into a level (Elementalism.wiki:62), as afflictions on the target.
local GROW = {
  air = { "asthma", "sensitivity", "healthleech" },
  earth = { "brokenleftleg", "paralysis", "crackedribs" },
  water = { "frostbite", "stuttering", "anorexia" },
}

local function newGame()
  return { t = 0, lvl = { air = 0, earth = 0, fire = 0, water = 0 }, last = {}, has = { insulation = true }, cast = {} }
end

-- The level of a plane now: one level lost per FADE since the last cast on it.
local function level(g, plane)
  local l, at = g.lvl[plane], g.last[plane]
  if not at or l == 0 then return l end
  return math.max(0, l - math.floor((g.t - at) / FADE))
end

local function give(g, a) g.has[a] = true end

local function grow(g, plane)
  local now = level(g, plane)
  if now < 3 then
    now = now + 1
    local fx = GROW[plane] and GROW[plane][now]
    if fx then give(g, fx) end
    if plane == "fire" and now == 2 then
      if g.has.scalded then g.burns = (g.burns or 0) + 1 else give(g, "scalded") end
    end
  end
  g.lvl[plane], g.last[plane] = now, g.t
end

-- Show the model to the offense: resonance through charstats, the target through V3, the offense's own state.
local function show(g)
  clock = 1000 + g.t
  local r = {}
  for _, p in ipairs({ "air", "earth", "fire", "water" }) do r[p] = level(g, p) end
  reso(r)
  local list = {}
  for a, on in pairs(g.has) do
    if on and a ~= "insulation" then list[#list + 1] = a end
  end
  if not g.has.insulation then list[#list + 1] = "nocaloric" end
  if (g.burns or 0) > 0 then list[#list + 1] = "burning" end
  affs(list)
  local st = magi.offense.state
  st.burns = g.burns or 0
  st.scalded = g.has.scalded or false
  st.shalestorm = g.shalestorm or false
  st.conflagrated = g.conflagrated or false
  return r
end

-- One cast lands in the model.
local function land(g, spell)
  local name, rest = spell:match("^%a+ (%a+) at %S+%s*(.*)$")
  for _, p in ipairs(PLANES[name] or {}) do grow(g, p) end
  clock = 1000 + g.t
  if PLANES[name] or name == "shalestorm" or name == "scintilla" then magi.offense.noteCast(name, NAME) end
  if name == "magma" then give(g, "scalded")
  elseif name == "bombard" then give(g, "clumsiness")
  elseif name == "mudslide" then give(g, "slickness"); give(g, "prone")
  elseif name == "dehydrate" then
    if g.has.weariness then g.burns = (g.burns or 0) + 1 end
    give(g, "nausea"); give(g, "weariness")
  elseif name == "firelash" then g.burns = (g.burns or 0) + 1
  elseif name == "fulminate" then
    if g.has.fulminated and g.has.epilepsy then give(g, "paralysis")
    elseif g.has.fulminated then give(g, "epilepsy") else give(g, "fulminated") end
  elseif name == "shalestorm" then g.shalestorm = true
  elseif name == "scintilla" then g.burns = (g.burns or 0) + 1      -- the spark ignites on the storm's damage
  elseif name == "conflagrate" then g.conflagrated = true
  elseif name == "freeze" then
    if g.has.insulation and g.has.frostbite then g.has.insulation, g.has.frostbite = false, false; give(g, "shivering")
    elseif g.has.insulation then g.has.insulation = false
    elseif g.has.shivering then give(g, "frozen") else give(g, "shivering") end
  elseif name == "hypothermia" then give(g, "hypothermia")
  elseif name == "emanation" then
    g.lvl[rest], g.last[rest] = 0, g.t
    if rest == "fire" then g.burns = (g.burns or 0) + 2
    elseif rest == "water" then                -- a level of freeze (or insulation stripped), disrupted, stuttering
      if g.has.insulation then g.has.insulation = false
      elseif g.has.shivering then give(g, "frozen") else give(g, "shivering") end
      give(g, "disrupted"); give(g, "stuttering")
    elseif rest == "air" then give(g, "paralysis")   -- and dizziness and a short stun (not modelled)
    elseif rest == "earth" then
      magi.offense.noteCalcify(NAME)   -- enamation/004's order: the stamps, then the record
      magi.offense.noteCast("emanation earth", NAME)
      give(g, "calcifiedtorso")
      g.calcAt = g.t
    end
  end
  if (g.burns or 0) > 5 then g.burns = 5 end
  -- The prompt after the cast: charstats at the cast's time (001_Resonance stamps a plane that grew).
  local r = {}
  for _, p in ipairs({ "air", "earth", "fire", "water" }) do r[p] = level(g, p) end
  reso(r)
  g.t = g.t + (BASE[name] or 2.4) * FACTOR
end

-- Walk a route: `n` rounds, `cure(g)` runs before each round (what the target does). Returns the spell names
-- ("emanation fire" for an emanation) and the resonance each was cast at.
local function walk(mode, n, cure, opts)
  world({ mode = mode })
  local g = newGame()
  if opts and opts.setup then opts.setup(g) end
  local names, at = {}, {}
  for i = 1, n do
    if cure then cure(g) end
    local r = show(g)
    local spell = round()
    if not spell then break end
    local name, rest = spell:match("^%a+ (%a+) at %S+%s*(.*)$")
    names[i] = (name == "emanation") and ("emanation " .. rest) or name
    at[i] = r
    land(g, spell)
    if opts and opts.stop and opts.stop(names[i]) then break end
  end
  return names, at, g
end

local function seq(names) return table.concat(names, ", ") end

-- Runs a REAL trigger body with the stubs it needs, and puts every global back (also on an error).
-- `timers`: nil = tempTimer does nothing, "now" = it runs at once, a table = it collects { secs, fn } to run later.
local STUBBED = { "isTargeted", "target_salveBal", "ataxia_boxEcho", "tempTimer", "proveAffAbsentV3", "target_salveBluff",
  "target_restorationStarted", "matches", "line", "selectCurrentLine", "fg", "bg", "raiseEvent", "checkTargetLocks",
  "selectString", "tempLineTrigger", "deselect", "resetFormat", "setBold", "killTimer", "passiveFailsafe" }
local function runTrigger(path, text, m, timers)
  local saved = {}
  for _, k in ipairs(STUBBED) do saved[k] = _G[k] end
  isTargeted = function(who) return type(who) == "string" and who:lower() == target:lower() end
  target_salveBal, ataxia_boxEcho, proveAffAbsentV3, target_salveBluff = function() end, function() end, nil, nil
  target_restorationStarted, passiveFailsafe = nil, nil
  selectCurrentLine, fg, bg, raiseEvent, checkTargetLocks = function() end, function() end, function() end, function() end, function() end
  selectString, tempLineTrigger, deselect, resetFormat, setBold = nil, function() end, function() end, function() end, function() end
  killTimer = function() end
  if timers == "now" then
    tempTimer = function(_, f) if type(f) == "function" then f() end; return 1 end
  elseif type(timers) == "table" then
    tempTimer = function(secs, f) timers[#timers + 1] = { secs, f }; return #timers end
  else
    tempTimer = function() return 1 end
  end
  line, matches = text, m
  local ran, why = pcall(bodyOf(path))
  for _, k in ipairs(STUBBED) do _G[k] = saved[k] end
  if not ran then error(why, 0) end
end

-- 393's body row on our target. Verbatim: kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt:412
-- ("Kalys takes some salve from a vial and rubs it on his body."), with our test name.
local function bodyRow(timers, who)
  local text = (who or NAME) .. " takes some salve from a vial and rubs it on his body."
  runTrigger(TRIGGERS .. "393_Applied_Torso.lua", text, { text, who or NAME }, timers)
end

-- 025's burn row. Verbatim: the same log, :413 ("The fires consuming Kalys diminish somewhat."), with our test name.
local function diminishRow(who)
  local text = "The fires consuming " .. (who or NAME) .. " diminish somewhat."
  runTrigger(TRIGGERS .. "general/025_Burns_Tracking.lua", text, { text, who or NAME })
end

-- 022's stormhammer cast line, verbatim from kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_o6UKnyyy.txt:547 (its
-- first sentence; the pattern matches that).
local function stormCastRow()
  local text = "The sky above grows dark as you call upon powerful magics. Raising your hands balefully, you cause"
  runTrigger(TRIGGERS .. "magi_offense_tracking/022_Stormhammer_Cast.lua", text, { text })
end

local ok, err = pcall(function()
if loadErr then error(loadErr, 0) end

describe("xx fire path 1: magma, bombard, shalestorm, scintilla, dehydrate, (firelash), conflagrate, then bury it", function()
  it("the walk: every step in Pharaus's order, conflagrate at burns 2 and fire 2, emanation fire only after it", function()
    local names, at = walk("fire", 11)
    expect(seq({ unpack(names, 1, 5) })).toBe("magma, bombard, shalestorm, scintilla, dehydrate")
    local conf, emFire
    for i, n in ipairs(names) do
      if n == "conflagrate" and not conf then conf = i end
      if n == "emanation fire" and not emFire then emFire = i end
    end
    expect(conf ~= nil).toBeTrue()
    expect(emFire ~= nil and emFire > conf).toBeTrue()
    expect(at[conf].fire >= 2).toBeTrue()
    expect(at[emFire].fire).toBe(3)
    -- After the conflagration only emanation fire and firelash.
    for i = conf + 1, #names do
      expect(names[i] == "emanation fire" or names[i] == "firelash").toBeTrue()
    end
  end)

  local EFREETI = TRIGGERS .. "general/025_Burns_Tracking.lua"
  local function efreeti(who)
    line = (who or NAME) .. " bursts into flame as a fiery efreeti spins into him."
    matches = { line, who or NAME }
    bodyOf(EFREETI)()
  end

  it("fire 3 before the conflagration: held for firelash only after an efreeti ignition in the last 10 s", function()
    local function fire3() world({ scalded = true, shalestorm = true, affs = { "weariness", "nausea" }, reso = { fire = 3, earth = 1 } }) end
    fire3()
    expect(round()).toBe(T("cast emanation at <T> fire"))     -- no efreeti: two burns now (plan S)
    fire3()
    efreeti()                                                  -- 025's line, our target: one burn and the stamp
    affs({ "weariness", "nausea", "burning" })
    expect(round()).toBe(T("cast firelash at <T>"))           -- hold fire 3 for after the conflagration
    fire3()
    efreeti()
    affs({ "weariness", "nausea", "burning" })
    clock = clock + 11
    expect(round()).toBe(T("cast emanation at <T> fire"))     -- the ignition is 11 s old
    fire3()
    efreeti("Somebody")                                        -- another name in the room: no hold
    expect(round()).toBe(T("cast emanation at <T> fire"))
  end)

  it("a target that mends a burn every round: emanation fire at fire 3 without an efreeti, firelash with one", function()
    -- They mend a burn before each of our rounds (no limb counted: path 1 throughout).
    local function mends(g) if (g.burns or 0) > 0 then g.burns = g.burns - 1 end end
    local names = walk("fire", 12, mends)
    local s = seq(names)
    local em = s:find("emanation fire", 1, true)
    local conf = s:find("conflagrate", 1, true)
    if not (em and (not conf or em < conf)) then error("no efreeti: " .. s) end
    -- An efreeti ignites them every 5 s: fire 3 is held for firelash until the conflagration.
    local lastIgnite = -5
    local function ignites(g)
      mends(g)
      if g.t - lastIgnite >= 5 then
        lastIgnite = g.t
        clock = 1000 + g.t
        magi.offense.noteEfreeti(NAME)
        g.burns = math.min((g.burns or 0) + 1, 5)
      end
    end
    names = walk("fire", 14, ignites)
    s = seq(names)
    conf = s:find("conflagrate", 1, true)
    local cut = conf and s:sub(1, conf) or s
    if cut:find("emanation fire", 1, true) then error("efreeti: " .. s) end
    if not s:find("firelash", 1, true) then error("efreeti: " .. s) end
  end)

  it("one scintilla per shalestorm: a mended spark burn does not bring a second one; a new storm does", function()
    local SPARK = bodyOf(TRIGGERS .. "magi_offense_tracking/010_Scintilla_Spark.lua")
    local STORM = bodyOf(TRIGGERS .. "general/023_Shalestorm.lua")
    local tt = tempTimer
    tempTimer = function() return 1 end
    world({ scalded = true, reso = { earth = 2, fire = 1 } })
    line = "You call upon the might of Elemental Earth to grind down " .. NAME .. "."
    matches = { line, NAME }
    STORM()
    expect(round()).toBe(T("staffcast scintilla at <T>"))
    clock = clock + 2
    line = "You sense a combustive spark take hold of " .. NAME .. "."
    matches = { line, NAME }
    SPARK()
    magi.offense.state.scintillaSpark = false                -- the spark ignited, and its burn was mended at once
    clock = clock + 2
    expect(round()).toBe(T("cast dehydrate at <T>"))          -- planA cast a second scintilla here (burns 0)
    clock = clock + 20
    line = "You call upon the might of Elemental Earth to grind down " .. NAME .. "."
    matches = { line, NAME }
    STORM()                                                  -- a new storm
    expect(round()).toBe(T("staffcast scintilla at <T>"))
    tempTimer = tt
  end)

  it("conflagrated: emanation fire at fire 3, firelash below it", function()
    world({ scalded = true, shalestorm = true, conflagrated = true, burns = 2, affs = { "burning" }, reso = { fire = 3 } })
    expect(round()).toBe(T("cast emanation at <T> fire"))
    world({ scalded = true, shalestorm = true, conflagrated = true, burns = 4, affs = { "burning" }, reso = { fire = 1 } })
    expect(round()).toBe(T("cast firelash at <T>"))
  end)

  it("not weary: dehydrate; weary: firelash; ready: conflagrate", function()
    world({ scalded = true, shalestorm = true, reso = { fire = 1, earth = 1 } })
    expect(round()).toBe(T("cast dehydrate at <T>"))
    world({ scalded = true, shalestorm = true, affs = { "weariness" }, reso = { fire = 1, earth = 1 } })
    expect(round()).toBe(T("cast firelash at <T>"))
    world({ scalded = true, shalestorm = true, burns = 2, affs = { "burning" }, reso = { fire = 2, earth = 1 } })
    expect(round()).toBe(T("cast conflagrate at <T>"))
  end)

  it("destroy and the stormhammer still finish: P1 under 35% conflagrated, the hammer at 25%", function()
    world({ hp = 30, scalded = true, conflagrated = true, burns = 3, affs = { "burning" }, reso = { fire = 1 } })
    expect(round()).toBe(T("cast destroy at <T>"))
    world({ hp = 20, scalded = true, reso = { fire = 1 } })
    expect(round()).toBe(T("cast stormhammer at <T>"))
  end)

  it("destroy reads only a reading of THIS target: 40 at 2 s or less, under 35 at 8 s or less, else never", function()
    local function at(hp, age)
      world({ hp = hp, hpAge = age, scalded = true, conflagrated = true, burns = 3, affs = { "burning" }, reso = { fire = 1 } })
      return round()
    end
    expect(at(40, 0)).toBe(T("cast destroy at <T>"))
    expect(at(40, 2)).toBe(T("cast destroy at <T>"))
    expect(at(40, 3)).toBe(T("cast firelash at <T>"))
    expect(at(34, 8)).toBe(T("cast destroy at <T>"))
    expect(at(34, 9)).toBe(T("cast firelash at <T>"))
    -- planA: getTargetHP let a targetHealth with no stamp count, or one from a glance at somebody else.
    world({ scalded = true, conflagrated = true, burns = 3, affs = { "burning" }, reso = { fire = 1 } })
    targetHealth = 30
    expect(round()).toBe(T("cast firelash at <T>"))
    world({ hp = 30, scalded = true, conflagrated = true, burns = 3, affs = { "burning" }, reso = { fire = 1 } })
    ataxiaTemp.lastAssessWho = "Somebody"
    expect(round()).toBe(T("cast firelash at <T>"))
  end)

  it("the plane refresh: fire 2 last cast on 6.25 s ago and a spell that does not draw on it: firelash", function()
    local function stale(age)
      world({ scalded = true, affs = { "weariness" }, reso = { earth = 2, fire = 2 } })
      magi.resonanceAt.fire = clock - age
      return round()
    end
    expect(stale(6.0)).toBe(T("cast shalestorm at <T>"))
    expect(stale(6.3)).toBe(T("cast firelash at <T>"))
    -- No stamp, no evidence: no refresh.
    world({ scalded = true, affs = { "weariness" }, reso = { earth = 2, fire = 2 } })
    magi.resonanceAt.fire = nil
    expect(round()).toBe(T("cast shalestorm at <T>"))
    -- A cast line stamps the plane (021_Spell_Outcomes): a firelash just landed, so the shalestorm goes.
    world({ scalded = true, affs = { "weariness" }, reso = { earth = 2, fire = 2 } })
    magi.resonanceAt.fire = clock - 7
    line = "You form a lash of fire, and send it to scorch the flesh of " .. NAME .. "."
    matches = { line, NAME }
    local savedFg, savedScl, savedRaise, savedLocks = fg, selectCurrentLine, raiseEvent, checkTargetLocks
    fg, selectCurrentLine = function() end, function() end
    raiseEvent, checkTargetLocks = function() end, function() end
    local ran, why = pcall(bodyOf(TRIGGERS .. "general/021_Spell_Outcomes.lua"))
    fg, selectCurrentLine, raiseEvent, checkTargetLocks = savedFg, savedScl, savedRaise, savedLocks
    if not ran then error(why, 0) end
    expect(magi.offense.planeAge("fire")).toBe(0)
    affs({ "weariness" })                                      -- (the firelash's burn mended)
    expect(round()).toBe(T("cast shalestorm at <T>"))
  end)

  it("001_Resonance stamps a plane that grows and clears one at 0", function()
    world({ reso = { earth = 1 } })
    expect(magi.offense.planeAge("earth")).toBe(0)
    clock = clock + 3
    reso({ earth = 1 })
    expect(magi.offense.planeAge("earth")).toBe(3)             -- the same level: no new cast seen
    reso({ earth = 2 })
    expect(magi.offense.planeAge("earth")).toBe(0)
    reso({})
    expect(magi.offense.planeAge("earth")).toBeNil()
  end)

  -- The second review, item F: once per SESSION (it was once per target), and only an ignition of OUR target counts.
  it("the efreeti reminder: once per session on an xx round with no efreeti on OUR target in 30 s", function()
    world({ scalded = true, reso = { fire = 1 } })
    round()
    expect(said()).toContain("No efreeti seen: ELEMENTAL SUMMON efreeti")
    echoes = {}
    clock = clock + 3
    round()
    expect(said():find("No efreeti seen", 1, true)).toBeNil()   -- once
    -- A new target (reset) in the same session: no second reminder (planS said it once per target).
    magi.offense.reset()
    target = "Othername"
    echoes = {}
    round()
    expect(said():find("No efreeti seen", 1, true)).toBeNil()
    -- An efreeti on another name (an enemy's efreeti igniting our ally) does not hide it (planS: any name did).
    world({ scalded = true, reso = { fire = 1 } })
    efreeti("Somebody")
    clock = clock + 10
    round()
    expect(said()).toContain("No efreeti seen")
    -- One on our target in the last 30 s does.
    world({ scalded = true, reso = { fire = 1 } })
    efreeti()
    affs({ "burning" })
    clock = clock + 10
    round()
    expect(said():find("No efreeti seen", 1, true)).toBeNil()
    world({ mode = "water", scalded = true, reso = { fire = 1 } })
    round()
    expect(said():find("No efreeti seen", 1, true)).toBeNil()   -- xx only
  end)
end)

describe("xx fire path 2: a target that cures burns before broken limbs", function()
  -- A MENDING: their body salve row, then the burn row at once (kb/raw/logs/2026-10-19_tabethys_magi-group_kalys_
  -- o6UKnyyy.txt:412-413). Only that counts since the second review (item C).
  local function diminish()
    bodyRow()
    diminishRow()
  end

  it("one burn mending with a limb broken moves xx to path 2 (variantAfterBurnCures 1), said once on a round sent", function()
    world({ scalded = true, burns = 3, affs = { "burning", "brokenleftleg" } })
    expect(magi.offense.firePath()).toBe(1)
    diminish()
    expect(magi.offense.firePath()).toBe(2)
    round()
    expect(said()).toContain("fire path 2")
    echoes = {}
    diminish()
    round()
    expect(said():find("fire path 2", 1, true)).toBeNil()
    world({ scalded = true })
    expect(magi.offense.firePath()).toBe(1)          -- a reset (a new target) starts at path 1
    -- The number is a setting (the sim compares 1 and 2).
    magi.offense.config.variantAfterBurnCures = 2
    world({ scalded = true, burns = 3, affs = { "burning", "brokenleftleg" } })
    diminish()
    expect(magi.offense.firePath()).toBe(1)
    diminish()
    expect(magi.offense.firePath()).toBe(2)
    magi.offense.config.variantAfterBurnCures = 1
  end)

  it("only OUR target's lines count: another name, or our target in another case", function()
    world({ scalded = true, burns = 3, affs = { "burning", "brokenleftleg" } })
    magi.offense.noteTargetSalve(NAME)                -- (their body salve row: only a mending counts)
    magi.offense.noteBurnCure("Somebody")
    expect(magi.offense.firePath()).toBe(1)
    magi.offense.noteBurnCure(NAME:lower())
    expect(magi.offense.firePath()).toBe(2)
    world({ mode = "water" })
    magi.offense.noteCalcify("Somebody")
    expect(magi.offense.calcifyAge()).toBeNil()
    magi.offense.noteTargetSalve("Somebody")
    expect(magi.offense.state.salveAt).toBeNil()
    magi.offense.noteCast("firelash", "Somebody")
    expect(magi.offense.state.firelashAt).toBeNil()
    expect(magi.offense.planeAge("fire")).toBe(0)     -- the plane is ours whoever the target
  end)

  -- The plan S review, item 4: a limb V3 holds at 30% (hasAff) is no proof that they chose the burn; and one line
  -- must not hold path 2 for the whole fight.
  it("a limb under 50% does not count; path 2 lapses 20 s after the last burn mending, and the return is said", function()
    world({ scalded = true, burns = 3, affs = { "burning" } })
    afflictionStatesV3 = { { affs = { burning = true, brokenleftleg = true }, prob = 0.4 }, { affs = { burning = true }, prob = 0.6 } }
    simpleAffsV3 = {}
    rebuildCacheV3()
    expect(magi.offense.getAffProb("brokenleftleg") > 0.3 and magi.offense.getAffProb("brokenleftleg") < 0.5).toBeTrue()
    diminish()
    expect(magi.offense.firePath()).toBe(1)
    world({ scalded = true, burns = 3, affs = { "burning", "brokenleftleg" } })
    diminish()
    round()
    expect(magi.offense.firePath()).toBe(2)
    clock = clock + 15
    expect(magi.offense.firePath()).toBe(2)
    diminish()                                          -- another one: the 20 s count again from here
    clock = clock + 15
    expect(magi.offense.firePath()).toBe(2)
    echoes = {}
    clock = clock + 6
    local path, why = magi.offense.firePath()
    expect(path).toBe(1)
    expect(why).toContain("lapsed")
    round()
    expect(said()).toContain("back to fire path 1")
  end)

  -- The second review, item C: the burn row also follows a tree or a class cure, which is no choice of burns over limbs.
  it("a burn row with no body salve row just before it (a tree, a class cure) does not count; 0.3 s is the pair", function()
    world({ scalded = true, burns = 3, affs = { "burning", "brokenleftleg" } })
    diminishRow()
    expect(magi.offense.firePath()).toBe(1)            -- planS: path 2 here
    bodyRow()
    clock = clock + 0.4                                -- the burn row 0.4 s after the salve row: not its mending
    diminishRow()
    expect(magi.offense.firePath()).toBe(1)
    bodyRow()
    clock = clock + 0.2
    diminishRow()
    expect(magi.offense.firePath()).toBe(2)
    world({ scalded = true, burns = 3, affs = { "burning", "brokenleftleg" } })
    bodyRow(nil, "Somebody")                           -- another name's salve row pairs with nothing of ours
    diminishRow()
    expect(magi.offense.firePath()).toBe(1)
  end)

  it("no broken limb, or a conflagrated target: the mending does not count", function()
    world({ scalded = true, burns = 3, affs = { "burning" } })
    diminish(); diminish()
    expect(magi.offense.firePath()).toBe(1)
    world({ scalded = true, burns = 3, conflagrated = true, affs = { "burning", "brokenrightarm" } })
    diminish(); diminish()
    expect(magi.offense.firePath()).toBe(1)
  end)

  it("the walk: mudslide, firelash, emanation earth, then conflagrate (only now: they mend burns), emanation fire", function()
    local names, at = walk("fire", 12, nil, { setup = function()
      magi.offense.state.burnsOverLimbs, magi.offense.state.burnsOverLimbsWho = 1, NAME
      magi.offense.state.burnsOverLimbsAt = clock          -- (it lapses after 20 s; the route is past its fork by then)
    end })
    local s = seq(names)
    if s:find("magma, bombard, shalestorm, mudslide, firelash, emanation earth", 1, true) ~= 1 then error(s) end
    local em, conf, emFire
    for i, n in ipairs(names) do
      if n == "emanation earth" and not em then em = i end
      if n == "conflagrate" and not conf then conf = i end
      if n == "emanation fire" and not emFire then emFire = i end
    end
    expect(conf ~= nil and conf > em).toBeTrue()       -- at the 5th cast burns 2 and fire 2 were already there
    expect(emFire ~= nil and emFire > conf).toBeTrue()
    expect(at[em].earth).toBe(3)
    expect(s:find("scintilla", 1, true)).toBeNil()
  end)
end)

describe("vv: Pharaus's glaciate route", function()
  -- The target cures the calcified torso at once (a restoration, 393 erases it about 6 s on) and so is off salve:
  -- the freezes stick.
  -- They also smoke off asthma each round, so the lock (asthma, slickness, anorexia) is not on and the finisher
  -- lays hypothermia first, as his written path does.
  -- They eat off slickness at once (a slick target cannot apply, so the freezes would stick at once: below), and they
  -- apply restoration for the torso on the round after the emanation (393's row, which opens the salve window).
  local function curesTorso(g)
    g.has.asthma, g.has.slickness = false, false
    local age = magi.offense.calcifyAge()
    if g.has.calcifiedtorso and age and not g.applied then
      g.applied = true
      clock = 1000 + g.t
      magi.offense.noteTargetSalve(NAME, 4)               -- 393's row, a restoration (calcified torso)
    end
    if g.has.calcifiedtorso and age and age >= 6 then g.has.calcifiedtorso = false end
  end

  it("the walk: magma, bombard, shalestorm, mudslide, firelash, emanation earth, freeze x2, hypothermia, glaciate x2", function()
    -- His "freeze 3x" is two here: the mudslide grew water 0 -> 1, frostbite, and "the next time you are frozen if
    -- you possess the insulation defence it will be stripped and you will be struck with the freezing attack
    -- directly" (AFFLICTION SHOW frostbite): the first freeze strips AND shivers.
    local names, at = walk("water", 11, curesTorso)
    expect(seq(names)).toBe("magma, bombard, shalestorm, mudslide, firelash, emanation earth, freeze, freeze, "
      .. "hypothermia, glaciate, glaciate")
    -- The gates held when the spell went out: emanation earth at earth 3, hypothermia and glaciate at water and air 2+.
    expect(at[6].earth).toBe(3)
    for i = 9, 11 do
      expect(at[i].water >= 2 and at[i].air >= 2).toBeTrue()
    end
    -- The air the bombard gave was gone by the first freeze (about 8 s on): the freezes grew it back.
    expect(at[7].air).toBe(0)
  end)

  -- A target whose server-side curing does what the game's does (the sim's stalling victim). The channels and what
  -- blocks them (kb/afflictions/catalog.md): HERBS (eat; anorexia blocks): kelp for asthma, else bloodroot for
  -- slickness; SMOKE (asthma blocks): valerian for slickness; SALVES (slickness blocks), one at a time: restoration of
  -- the torso the moment it is calcified (4 s, 6.5 s scalded: 393), then epidermal for anorexia, then CALORIC for
  -- frostbite, frozen (unless hypothermic) or shivering, and caloric again to raise INSULATION when nothing else waits
  -- (defence upkeep, kb/curing/server-side-curing.md). Each balance takes 1.5 s, the salve's x1.5 when scalded.
  local function sscVictim()
    local salveFree, herbFree, smokeFree = -1, -1, -1
    return function(g)
      local now = g.t
      if g.torsoCuredAt and now >= g.torsoCuredAt then g.has.calcifiedtorso, g.torsoCuredAt = false, nil end
      if not g.has.anorexia and now >= herbFree then
        if g.has.asthma then g.has.asthma, herbFree = false, now + 1.5
        elseif g.has.slickness then g.has.slickness, herbFree = false, now + 1.5 end
      end
      if not g.has.asthma and g.has.slickness and now >= smokeFree then g.has.slickness, smokeFree = false, now + 1.5 end
      if g.has.slickness then return end
      local slow = g.has.scalded and 1.5 or 1
      if g.has.calcifiedtorso and not g.torsoCuredAt then
        local at = math.max(salveFree, (g.calcAt or now) + 0.3)   -- they apply 0.3 s after the emanation
        clock = 1000 + now
        magi.offense.noteTargetSalve(NAME, 4 * slow)              -- 393's row, a restoration
        magi.offense.state.salveAt = 1000 + at
        salveFree = at + 4 * slow
        g.torsoCuredAt = salveFree
        return
      end
      if now < salveFree then return end
      local cure
      if g.has.anorexia then cure = "anorexia"
      elseif g.has.frostbite then cure = "frostbite"
      elseif g.has.frozen and not g.has.hypothermia then cure = "frozen"
      elseif g.has.shivering then cure = "shivering" end
      if cure then g.has[cure] = false; salveFree = now + 1.5 * slow
      elseif not g.has.insulation then g.has.insulation, salveFree = true, now + 1.5 * slow end
    end
  end

  it("a target that keeps INSULATION up and calorics between freezes: no stall, and the second torso window glaciates", function()
    local names, at, g = walk("water", 30, sscVictim(), { stop = function(n) return n == "glaciate" end })
    local s = seq(names)
    if names[#names] ~= "glaciate" then error("no glaciate: " .. s) end
    -- The first window (one restoration) does not hold strip, shiver, freeze and hypothermia; the route does not stall
    -- there (planA froze and mudslid for good): air 3 is spent on emanation air, then the setup's damage and a second
    -- emanation earth, whose window the frostbite of the fresh water makes short enough.
    expect(s:find("emanation air", 1, true) ~= nil).toBeTrue()
    local ems, i = 0, 0
    for _, n in ipairs(names) do if n == "emanation earth" then ems = ems + 1 end end
    expect(ems >= 2).toBeTrue()
    for _ in s:gmatch("mudslide") do i = i + 1 end
    expect(i <= 3).toBeTrue()
  end)

  it("a target that does not cure the torso: the earth kill, bombard to earth 3 and emanation earth again", function()
    -- They apply caloric for every freeze stage (not off salve), and never restoration.
    local function curesCold(g)
      g.has.insulation, g.has.shivering, g.has.slickness = true, false, false
    end
    local names = walk("water", 14, curesCold)
    local s = seq(names)
    expect(s:find("emanation earth, freeze", 1, true) ~= nil).toBeTrue()
    expect(s:find("bombard, bombard, bombard, emanation earth", 1, true) ~= nil).toBeTrue()
    expect(s:find("glaciate", 1, true)).toBeNil()
  end)

  it("frozen under water or air 2: freeze first; hypothermic: glaciate; under 60%: glaciate; else hypothermia", function()
    world({ mode = "water", affs = { "frozen" }, reso = { water = 1, air = 2 } })
    expect(round()).toBe(T("cast freeze at <T>"))
    world({ mode = "water", affs = { "frozen", "hypothermia" }, reso = { water = 2, air = 2 } })
    expect(round()).toBe(T("cast glaciate at <T>"))
    world({ mode = "water", hp = 50, affs = { "frozen" }, reso = { water = 3, air = 2 } })
    expect(round()).toBe(T("cast glaciate at <T>"))
    world({ mode = "water", hp = 70, affs = { "frozen" }, reso = { water = 3, air = 2 } })
    expect(round()).toBe(T("cast hypothermia at <T>"))
    world({ mode = "water", affs = { "frozen" }, reso = { water = 2, air = 2 } })   -- no reading: 100
    expect(round()).toBe(T("cast hypothermia at <T>"))
    -- A health with no stamp of this target is no reading (plan S): planA glaciated on it.
    world({ mode = "water", affs = { "frozen" }, reso = { water = 2, air = 2 } })
    targetHealth = 50
    expect(round()).toBe(T("cast hypothermia at <T>"))
  end)

  it("a shield in the salve window gets the erode that breaks it at once", function()
    world({ mode = "water", scalded = true, affs = { "shield", "shivering", "slickness" }, reso = { water = 2, air = 1 } })
    expect(round()).toBe(T("cast erode at <T> maintain"))
    world({ mode = "water", scalded = true, affs = { "shield" }, reso = { earth = 1 } })
    expect(round():find("meteorite", 1, true) ~= nil).toBeTrue()
  end)

  it("the freeze window opens on what we see: our emanation under 8 s, their torso application, slickness, shivering", function()
    world({ mode = "water", scalded = true, affs = { "calcifiedtorso" }, reso = { earth = 0, water = 1 } })
    magi.offense.state.calcifyAt, magi.offense.state.calcifyWho = clock - 3, NAME
    expect(round()).toBe(T("cast freeze at <T>"))
    -- The torso cured and no application seen: the emanation's branch needs the torso still calcified (the plan S
    -- review, item 2; planS asserted a freeze here, at a cured torso).
    affs({})
    expect(round()).toBe(T("cast bombard at <T>"))
    affs({ "calcifiedtorso" })
    magi.offense.state.calcifyAt = clock - 9           -- 8 s and more, nothing seen: back to the setup (planA: 12 s)
    expect(round()).toBe(T("cast bombard at <T>"))
    -- 393's row: "<T> takes some salve from a vial and rubs it on his torso." with the torso calcified and scalded is a
    -- restoration: it opens the window for its 6.5 s.
    affs({ "calcifiedtorso", "scalded" })
    local saved = {}
    for _, k in ipairs({ "isTargeted", "target_salveBal", "ataxia_boxEcho", "tempTimer", "proveAffAbsentV3" }) do saved[k] = _G[k] end
    isTargeted = function(who) return who:lower() == target:lower() end
    target_salveBal, ataxia_boxEcho, proveAffAbsentV3 = function() end, function() end, nil
    tempTimer = function() return 1 end
    line = NAME .. " takes some salve from a vial and rubs it on his torso."
    matches = { line, NAME }
    local ran, why = pcall(bodyOf(TRIGGERS .. "393_Applied_Torso.lua"))
    for _, k in ipairs({ "isTargeted", "target_salveBal", "ataxia_boxEcho", "tempTimer", "proveAffAbsentV3" }) do _G[k] = saved[k] end
    if not ran then error(why, 0) end
    affs({})
    expect(round()).toBe(T("cast freeze at <T>"))
    clock = clock + 6
    expect(round()).toBe(T("cast freeze at <T>"))
    clock = clock + 1                                  -- 7 s: their salve balance is back
    expect(round()).toBe(T("cast bombard at <T>"))
    affs({ "shivering" })                              -- shivering alone: one caloric cures it (planA froze here)
    expect(round()).toBe(T("cast dehydrate at <T>"))  -- the freeze phase: water to 2, then the mudslide
    affs({ "slickness" })                              -- slickness before the phase is the setup's: no freeze yet
    expect(round()).toBe(T("cast bombard at <T>"))
    affs({ "slickness", "shivering" })                 -- slick in the freeze phase: a caloric slides off
    expect(round()).toBe(T("cast freeze at <T>"))
  end)

  it("in the window, insulation up at water 3: emanation water strips it; out of it, air 3: emanation air", function()
    world({ mode = "water", scalded = true, affs = { "slickness", "shivering" }, reso = { water = 3, air = 1, earth = 1 } })
    magi.offense.state.calcifyAt, magi.offense.state.calcifyWho = clock - 2, NAME
    expect(round()).toBe(T("cast emanation at <T> water"))
    affs({ "nocaloric", "slickness" })
    expect(round()).toBe(T("cast freeze at <T>"))
    world({ mode = "water", scalded = true, reso = { air = 3, earth = 1 } })
    expect(round()).toBe(T("cast emanation at <T> air"))
  end)

  it("one slickness try per freeze phase: a target that smokes it off at once gets the setup, not mudslides", function()
    world({ mode = "water", scalded = true, affs = { "nocaloric" }, reso = { water = 2, earth = 1 } })
    expect(round()).toBe(T("cast mudslide at <T>"))
    magi.offense.noteCast("mudslide", NAME)           -- 021's line; they smoke it off before the next round
    clock = clock + 2
    expect(round()).toBe(T("cast bombard at <T>"))    -- planA mudslid again, for good
    world({ mode = "water", scalded = true, affs = { "nocaloric" }, reso = { water = 1, earth = 1 } })
    expect(round()).toBe(T("cast dehydrate at <T>"))  -- to water 2 first, so the mudslide gives anorexia too
    world({ mode = "water", scalded = true, affs = { "nocaloric" }, reso = { water = 3, earth = 1 } })
    expect(round()).toBe(T("cast bombard at <T>"))    -- water 3: slickness alone, no try
  end)

  it("the earth setup casts ONE firelash: a target that mends each burn at once still gets the emanation", function()
    world({ mode = "water", scalded = true, shalestorm = true, reso = { earth = 3, fire = 1 } })
    expect(round()).toBe(T("cast firelash at <T>"))
    magi.offense.noteCast("firelash", NAME)            -- 021's line; the burn is mended before the next round
    clock = clock + 2
    expect(round()).toBe(T("cast emanation at <T> earth"))   -- planA firelashed here for good
    magi.offense.noteCast("emanation earth", NAME)
    clock = clock + 3
    expect(magi.offense.setupFirelashSpent()).toBeFalse()   -- the next setup has its own firelash
    world({ mode = "water", scalded = true, shalestorm = true, reso = { earth = 3, fire = 1 } })
    magi.offense.noteCast("firelash", NAME)
    clock = clock + 11                                 -- a firelash from an earlier setup does not count
    magi.resonanceAt.earth = clock                     -- (earth fresh: no plane refresh)
    expect(round()).toBe(T("cast firelash at <T>"))
  end)

  it("the earth setup keeps earth alive: earth 3 last cast on 6.25 s ago, the firelash gives way to a mudslide", function()
    world({ mode = "water", scalded = true, shalestorm = true, reso = { earth = 3, fire = 1 } })
    magi.resonanceAt.earth = clock - 6.5
    expect(round()).toBe(T("cast mudslide at <T>"))
    magi.resonanceAt.earth = clock - 1
    expect(round()).toBe(T("cast firelash at <T>"))
  end)

  it("the torso kill says it is timed, not tracked (UNVERIFIED)", function()
    expect(magi.offense.TORSO_UNVERIFIED).toContain("UNVERIFIED")
  end)
end)

describe("C: emanation earth again at earth 3 when the torso was not cured", function()
  it("torsoUncured: 10 s or more since the emanation, still believed; the first emanation's stamp is kept", function()
    world({ mode = "salve" })
    magi.offense.noteCalcify(NAME)
    affs({ "calcifiedtorso" })
    expect(magi.offense.torsoUncured()).toBeFalse()
    clock = clock + 5
    magi.offense.noteCalcify(NAME)                   -- a second emanation while still calcified: the stamp stays
    clock = clock + 5
    expect(magi.offense.torsoUncured()).toBeTrue()
    affs({})                                           -- 393: they applied restoration
    expect(magi.offense.torsoUncured()).toBeFalse()
    magi.offense.noteCalcify("Someoneelse")
    expect(magi.offense.state.calcifyWho).toBe(NAME)   -- only our target
  end)

  it("P6 in salve mode: earth 3 with an uncured torso emanates earth before P8's mudslide; a fresh one does not", function()
    world({ mode = "salve", scalded = true, affs = { "calcifiedtorso", "asthma" }, reso = { earth = 3, water = 2 } })
    magi.offense.state.calcifyAt, magi.offense.state.calcifyWho = clock - 11, NAME
    expect(round()).toBe(T("cast emanation at <T> earth"))
    world({ mode = "salve", scalded = true, affs = { "calcifiedtorso", "asthma" }, reso = { earth = 3, water = 2 } })
    magi.offense.state.calcifyAt, magi.offense.state.calcifyWho = clock - 2, NAME
    expect(round()).toBe(T("cast mudslide at <T>"))
  end)

  it("the earth emanation's own line records the torso and the stamp (enamation/004)", function()
    world({ mode = "water" })
    local EARTH = bodyOf(TRIGGERS .. "enamation/004_Earth_Emanation.lua")
    selectCurrentLine, bg = function() end, function() end
    tempLineTrigger = function() end
    local raise, locks = raiseEvent, checkTargetLocks
    raiseEvent, checkTargetLocks = function() end, function() end
    line = "The might of elemental Earth thrumming within your bones, you point a primordial staff at " .. NAME
      .. " and an intangible wave of power strikes forth to smite him."
    local ran, why = pcall(EARTH)
    raiseEvent, checkTargetLocks = raise, locks
    if not ran then error(why, 0) end
    expect(haveAff("calcifiedtorso")).toBeTrue()
    expect(magi.offense.calcifyAge()).toBe(0)
  end)
end)

describe("cc: Pharaus's MagiLock", function()
  it("the walk with a target that cures nothing: asthma, then slickness and anorexia, mentals, freeze, glaciate", function()
    local names = walk("lock", 16, nil, { stop = function(n) return n == "glaciate" end })
    local s = seq(names)
    expect(seq({ unpack(names, 1, 3) })).toBe("magma, dehydrate, bombard")   -- the bombard's air 1 is the asthma
    local mud = s:find("mudslide", 1, true)
    local frz = s:find("freeze", 1, true)
    expect(mud ~= nil and frz ~= nil and mud < frz).toBeTrue()
    expect(names[#names]).toBe("glaciate")
  end)

  it("phase 1 holds everything behind asthma", function()
    world({ mode = "lock", reso = { fire = 1, water = 1, earth = 2, air = 3 } })
    expect(round()).toBe(T("cast emanation at <T> air"))        -- [3] comes first
    world({ mode = "lock", affs = { "slickness" }, reso = { fire = 1, water = 2, earth = 2, air = 1 } })
    expect(round()).toBe(T("cast fulminate at <T>"))            -- no asthma: E, air under 3
  end)

  it("phase 2: dehydrate to water 2, mudslide; anorexia waits for water 3 to fade", function()
    world({ mode = "lock", affs = { "asthma" }, reso = { fire = 1, water = 1, earth = 2, air = 1 } })
    expect(round()).toBe(T("cast dehydrate at <T>"))
    world({ mode = "lock", affs = { "asthma" }, reso = { fire = 1, water = 2, earth = 2, air = 1 } })
    expect(round()).toBe(T("cast mudslide at <T>"))
    world({ mode = "lock", affs = { "asthma", "slickness" }, reso = { fire = 1, water = 3, earth = 2, air = 1 } })
    expect(round()).toBe(T("cast fulminate at <T>"))
    world({ mode = "lock", affs = { "asthma", "slickness" }, reso = { fire = 1, water = 2, earth = 2, air = 1 } })
    expect(round()).toBe(T("cast mudslide at <T>"))
    -- No slickness at water 3: planA mudslid at the capped plane for good. Fulminate while it fades to 2.
    world({ mode = "lock", affs = { "asthma" }, reso = { fire = 1, water = 3, earth = 2, air = 1 } })
    expect(round()).toBe(T("cast fulminate at <T>"))
  end)

  it("the lock does not come in 12 s on this target: the glaciate route, logged; back to cc when it holds", function()
    world({ mode = "lock", affs = { "asthma" }, reso = { fire = 1, water = 1, earth = 2, air = 1 } })
    expect(round()).toBe(T("cast dehydrate at <T>"))
    clock = clock + 11.9
    expect(round()).toBe(T("cast dehydrate at <T>"))
    clock = clock + 0.2
    expect(round()).toBe(T("cast magma at <T>"))              -- the glaciate route's setup: not scalded
    affs({ "asthma", "slickness", "anorexia" })               -- the lock holds: cc again (the glaciate route would
    expect(round()).toBe(T("cast dehydrate at <T>"))          -- freeze a slick target)
    affs({ "asthma" })
    clock = clock + 13
    magi.offense.setMode("water"); magi.offense.setMode("lock") -- a new cc press: a new clock
    expect(round()).toBe(T("cast dehydrate at <T>"))
  end)

  it("[2] the full lock and two mentals: freeze; [5] epileptic: fulminate; [4] earth 3 under 55%", function()
    -- FULMINATED counts as a mental on purpose, as the top player's script counts it (MENTALS, mage/004).
    world({ mode = "lock", affs = { "asthma", "slickness", "anorexia", "stuttering", "fulminated" }, reso = { water = 2, air = 2 } })
    expect(round()).toBe(T("cast freeze at <T>"))
    -- SENSITIVITY is not a mental (kelp or aurum cure it, not focus): stuttering and sensitivity are one.
    world({ mode = "lock", affs = { "asthma", "slickness", "anorexia", "stuttering", "sensitivity" }, reso = { water = 2, air = 2 } })
    expect(round()).toBe(T("cast fulminate at <T>"))
    world({ mode = "lock", affs = { "asthma", "epilepsy" }, reso = { water = 1, air = 1 } })
    expect(round()).toBe(T("cast fulminate at <T>"))
    world({ mode = "lock", hp = 50, affs = { "asthma" }, reso = { earth = 3 } })
    expect(round()).toBe(T("cast emanation at <T> earth"))
    world({ mode = "lock", hp = 70, affs = { "asthma" }, reso = { earth = 3, water = 1 } })
    expect(round()).toBe(T("cast dehydrate at <T>"))
  end)

  it("frozen and locked: glaciate at once (no caloric reaches them)", function()
    world({ mode = "lock", affs = { "frozen", "asthma", "slickness", "anorexia" }, reso = { water = 2, air = 2 } })
    expect(round()).toBe(T("cast glaciate at <T>"))
  end)
end)

describe("the plan S review (Kimi, Grok): fixes", function()
  local GLOBALS = { "isTargeted", "target_salveBal", "ataxia_boxEcho", "tempTimer", "proveAffAbsentV3", "matches", "line" }
  -- Runs a real trigger with the stubs it needs. runTimers: 393's tempTimers run at once (the cure they schedule).
  local function fire(path, text, m, runTimers)
    local saved = {}
    for _, k in ipairs(GLOBALS) do saved[k] = _G[k] end
    isTargeted = function(who) return type(who) == "string" and who:lower() == target:lower() end
    target_salveBal, ataxia_boxEcho, proveAffAbsentV3 = function() end, function() end, nil
    tempTimer = runTimers and function(_, f) if type(f) == "function" then f() end; return 1 end or function() return 1 end
    line, matches = text, m
    local ran, why = pcall(bodyOf(path))
    for _, k in ipairs(GLOBALS) do _G[k] = saved[k] end
    if not ran then error(why, 0) end
  end
  -- Modelled on kb/raw/logs/2026-10-11_mystor_shikudo-vs-apostate_win_LcJC-rJ5.txt:1180 ("Agathon takes some salve
  -- from a vial and rubs it on his body."), with our test name; 393's torso pattern is the same row on "torso".
  local function applies(where, runTimers)
    local text = NAME .. " takes some salve from a vial and rubs it on his " .. where .. "."
    fire(TRIGGERS .. "393_Applied_Torso.lua", text, { text, NAME }, runTimers)
  end

  it("1: a body salve that cannot be a restoration (mending, epidermal) opens only the ordinary salve balance", function()
    world({ mode = "water", scalded = true, affs = { "burning", "scalded" }, reso = { earth = 1 } })
    applies("body")
    local open, why = magi.offense.freezeWindow()
    expect(open).toBeTrue()
    expect(why).toContain("an ordinary salve")
    clock = clock + 1.3                                -- 0.92 s x1.5 scalded = 1.38 s
    expect((magi.offense.freezeWindow())).toBeTrue()
    clock = clock + 0.2
    expect((magi.offense.freezeWindow())).toBeFalse() -- planS held it 6.5 s, as if it were a restoration
    expect(round()).toBe(T("cast bombard at <T>"))
  end)

  it("1: a restoration row opens its own balance; a second row inside it (a bluff) does not stamp it again", function()
    world({ mode = "water", scalded = true, affs = { "calcifiedtorso", "scalded" }, reso = { earth = 1 } })
    applies("torso")
    local _, why = magi.offense.freezeWindow()
    expect(why).toContain("a restoration")
    clock = clock + 3
    applies("torso")                                   -- the bluff: the balance counts from the FIRST
    clock = clock + 3.4                                -- 6.4 s after the first
    expect((magi.offense.freezeWindow())).toBeTrue()
    clock = clock + 0.2                                -- 6.6 s: the first application's 6.5 s are over
    affs({ "scalded" })                                -- (and the emanation branch needs a calcified torso)
    expect((magi.offense.freezeWindow())).toBeFalse()
  end)

  it("2: 393's restoration timer clears the route's torso beliefs: no earth kill at a cured torso", function()
    world({ mode = "water", scalded = true, affs = { "calcifiedtorso" }, reso = { earth = 3 } })
    local st = magi.offense.state
    st.calcifiedTorso = true                           -- 026's line
    st.calcifyAt, st.calcifyWho = clock - 11, NAME
    expect(magi.offense.torsoUncured()).toBeTrue()
    applies("torso", true)                             -- the restoration's timer runs: erAff and the route's note
    expect(st.calcifiedTorso).toBeFalse()
    expect(magi.offense.calcifyAge()).toBeNil()
    expect(magi.offense.torsoUncured()).toBeFalse()
    expect(round() ~= T("cast emanation at <T> earth")).toBeTrue()
    -- Another name's restoration changes nothing of ours.
    st.calcifiedTorso, st.calcifyAt, st.calcifyWho = true, clock - 11, NAME
    magi.offense.noteTorsoCured("Somebody")
    expect(st.calcifiedTorso).toBeTrue()
  end)

  it("3: every kill decision reads a stamped reading of this target: a glance (untimed) or a bystander kills nothing", function()
    -- Modelled on kb/raw/logs/2026-10-11_shikudo-vs-runewarden-snb_attacker.txt:35 ("You glance over Claes and see
    -- that her health is at 4463/5460 [81%]."), with our names and a low health.
    local function glance(who)
      local text = "You glance over " .. who .. " and see that his health is at 1000/5000 [20%]."
      fire(TRIGGERS .. "general/001_Assess.lua", text, { text, who, "his", "1000", "5000" })
    end
    for _, mode in ipairs({ "fire", "water", "lock", "salve", "group" }) do
      world({ mode = mode, scalded = true, reso = { earth = 1 } })
      glance(NAME)                                     -- general/001: targetHealth 20, no time, no stamp
      expect(targetHealth).toBe(20)
      local pick = round()
      if pick == T("cast stormhammer at <T>") then error(mode .. ": stormhammer on an untimed glance") end
      glance("Somebody")                               -- 001 keeps a bystander's figure off our target (v4.7.429)
      expect(targetHealth).toBe(20)
      world({ mode = mode, scalded = true, hp = 20, reso = { earth = 1 } })   -- 698's ASSESS of this target
      expect(round()).toBe(T("cast stormhammer at <T>"))
      world({ mode = mode, scalded = true, hp = 20, hpAge = 9, reso = { earth = 1 } })
      expect(round() ~= T("cast stormhammer at <T>")).toBeTrue()            -- 9 s old: over killMaxAge
    end
    -- cc's earth kill [4] and the shield kill (P2) too.
    world({ mode = "lock", reso = { earth = 3 } })
    targetHealth = 40
    expect(round() ~= T("cast emanation at <T> earth")).toBeTrue()
    world({ mode = "lock", hp = 40, reso = { earth = 3 } })
    expect(round()).toBe(T("cast emanation at <T> earth"))
    world({ mode = "fire", affs = { "shield" }, reso = { earth = 1 } })
    targetHealth = 20
    expect(round() ~= T("cast erode at <T> maintain")).toBeTrue()
    world({ mode = "fire", hp = 20, affs = { "shield" }, reso = { earth = 1 } })
    expect(round()).toBe(T("cast erode at <T> maintain"))
  end)

  it("5: path 2 casts shalestorm at earth 3 too; a target change clears the efreeti stamps", function()
    world({ scalded = true, reso = { earth = 3 } })
    local st = magi.offense.state
    st.burnsOverLimbs, st.burnsOverLimbsWho, st.burnsOverLimbsAt = 1, NAME, clock
    expect(round()).toBe(T("cast shalestorm at <T>"))
    magi.offense.noteEfreeti(NAME)
    expect(magi.offense.efreetiAge()).toBe(0)
    magi.offense.reset()
    expect(magi.offense.efreetiAge()).toBeNil()
  end)

  it("6: two salve windows on a target never frozen: the fire route, said once; a frozen one, an open window or a new target: not", function()
    local function stalledWorld(mode)
      world({ mode = mode, scalded = true, shalestorm = true, reso = { earth = 2 } })
      magi.offense.state.calcifications, magi.offense.state.calcificationsWho = 2, NAME
    end
    stalledWorld("water")
    magi.offense.state.calcifications = 1
    expect(round()).toBe(T("cast mudslide at <T>"))          -- one window: still the glaciate setup
    stalledWorld("water")
    local pick = round()
    expect(pick ~= T("cast mudslide at <T>")).toBeTrue()
    expect(said()).toContain("Glaciate stalled")
    expect(magi.offense.state.stalledWho).toBe(NAME)
    world({ mode = "fire", scalded = true, shalestorm = true, reso = { earth = 2 } })
    expect(round()).toBe(pick)                               -- the same pick as xx
    -- It stays for this target, and is said once.
    stalledWorld("water")
    magi.offense.state.stalledWho = NAME
    magi.offense.state.calcifications = 0                    -- only the stamp keeps it
    echoes = {}
    expect(round()).toBe(pick)
    expect(said():find("Glaciate stalled", 1, true)).toBeNil()
    -- Frozen once at a round we sent: no stall.
    stalledWorld("water")
    magi.offense.state.frozenSeenWho = NAME
    expect(round()).toBe(T("cast mudslide at <T>"))
    -- A window still open gets its chance first (our emanation 2 s ago, the torso calcified).
    stalledWorld("water")
    affs({ "calcifiedtorso" })
    magi.offense.state.calcifyAt, magi.offense.state.calcifyWho = clock - 2, NAME
    expect(round()).toBe(T("cast freeze at <T>"))
    -- The count is a setting.
    magi.offense.config.glaciateStallWindows = 3
    stalledWorld("water")
    expect(round()).toBe(T("cast mudslide at <T>"))
    magi.offense.config.glaciateStallWindows = 2
    -- cc chains lock -> glaciate -> fire: 12 s without the lock, and the glaciate route has stalled.
    stalledWorld("lock")
    magi.offense.state.lockWho, magi.offense.state.lockSince = NAME, clock - 13
    expect(round()).toBe(pick)
    -- A new target starts over.
    magi.offense.reset()
    expect(magi.offense.state.stalledWho).toBeNil()
    expect(magi.offense.state.calcifications).toBe(0)
  end)

  it("6: the count is of fresh calcifications: a re-emanation at a torso not cured is not a new window", function()
    world({ mode = "water", affs = { "calcifiedtorso" } })
    magi.offense.noteCalcify(NAME)
    expect(magi.offense.state.calcifications).toBe(1)
    magi.offense.noteCalcify(NAME)                           -- still calcified: the torso kill, not a window
    expect(magi.offense.state.calcifications).toBe(1)
    magi.offense.noteTorsoCured(NAME)
    affs({})
    magi.offense.noteCalcify(NAME)
    expect(magi.offense.state.calcifications).toBe(2)
  end)

  it("6: a round sent at a frozen target stamps it (the stall never comes for it)", function()
    world({ mode = "water", affs = { "frozen" }, reso = { water = 2, air = 2 } })
    expect(magi.offense.state.frozenSeenWho).toBeNil()
    round()
    expect(magi.offense.state.frozenSeenWho).toBe(NAME)
  end)
end)

describe("the stormhammer's exit (the sim's trace: vv at eq 0.779, S1 seed 1000005, 38 s of stormhammers, no kill)", function()
  local STORM = T("cast stormhammer at <T>")
  -- Our ASSESS of the target, stamped now (698).
  local function assess(hp) ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = hp, NAME, clock end
  -- A round; a stormhammer round is followed by its cast line (022), which stamps it (the second review, item D).
  local function hammer()
    local pick = round()
    if pick == STORM then stormCastRow() end
    return pick
  end

  it("the stamp is on 022's cast line: a stormhammer the queue replaced (no line) blocks nothing", function()
    world({ mode = "fire", scalded = true, hp = 20, reso = { earth = 1 } })
    expect(round()).toBe(STORM)
    expect(magi.offense.state.stormWho).toBeNil()            -- sent, not cast: planS stamped it here
    clock = clock + 1
    expect(round()).toBe(STORM)                              -- no line came: the next press casts it again
    clock = clock + 0.5
    stormCastRow()
    expect(magi.offense.state.stormWho).toBe(NAME)
    expect(magi.offense.state.stormHpBefore).toBe(20)
    clock = clock + 2
    expect(round() ~= STORM).toBeTrue()                      -- no reading after it: the route goes on
    -- A cast line long after the send (over stormPendingFor, 5 s) stamps nothing: it is not that send's.
    world({ mode = "fire", scalded = true, hp = 20, reso = { earth = 1 } })
    round()
    clock = clock + 6
    stormCastRow()
    expect(magi.offense.state.stormWho).toBeNil()
  end)

  it("our target not in the room: no stormhammer pick at any kill site, said; a line of theirs puts it back", function()
    for _, mode in ipairs({ "fire", "water", "lock", "salve", "group" }) do
      world({ mode = mode, scalded = true, hp = 20, reso = { earth = 1 } })
      ataxia.playersHere, targetIshere = { "Somebody" }, false   -- 001_ataxia_Players_Update: they left
      local pick = round()
      if pick == STORM then error(mode .. ": a stormhammer with our target out of the room") end
      local ok, why = magi.offense.stormOk()
      expect(ok).toBeFalse()
      expect(why).toContain("not in the room")
      targetIshere = true                                     -- a cure line of theirs (393 and others set it)
      expect(round()).toBe(STORM)
    end
    -- P2's shield kill too: no erode for a stormhammer that cannot go.
    world({ mode = "fire", hp = 20, affs = { "shield" }, reso = { earth = 1 } })
    ataxia.playersHere, targetIshere = {}, false
    expect(round() ~= T("cast erode at <T> maintain")).toBeTrue()
  end)

  it("again only when the reading after it fell; else the route goes on, and a retry after 10 s", function()
    for _, mode in ipairs({ "fire", "water", "lock", "salve", "group" }) do
      world({ mode = mode, scalded = true, hp = 25, reso = { earth = 1 } })
      expect(hammer()).toBe(STORM)                      -- the first one
      clock = clock + 2; assess(19)                    -- the reading after it: lower
      local ok, why = magi.offense.stormOk()
      expect(ok).toBeTrue()
      expect(why).toContain("25% before it, 19% after")
      expect(hammer()).toBe(STORM)
      clock = clock + 2; assess(27)                    -- they sipped: higher
      ok, why = magi.offense.stormOk()
      expect(ok).toBeFalse()
      expect(why).toContain("19% before it, 27% after")
      local pick = hammer()
      if pick == STORM then error(mode .. ": a stormhammer that did not lower the reading went again") end
      clock = clock + 4; assess(25)                    -- 6 s after it, still not lower than 19: the route
      expect(hammer() ~= STORM).toBeTrue()
      clock = clock + 4; assess(25)                    -- 10 s after it: the retry
      ok, why = magi.offense.stormOk()
      expect(ok).toBeTrue()
      expect(why).toContain("a retry")
      expect(why).toContain("19% before it, 25% after")
      expect(hammer()).toBe(STORM)
    end
  end)

  it("no reading after it yet counts as not lower; the retry setting is merged; a new target starts over", function()
    world({ mode = "fire", scalded = true, hp = 20, reso = { earth = 1 } })
    expect(hammer()).toBe(STORM)
    clock = clock + 2                                  -- the reading is still the one before it
    expect(hammer() ~= STORM).toBeTrue()
    magi.offense.config.stormhammerRetryAfter = 2
    expect(hammer()).toBe(STORM)
    magi.offense.config.stormhammerRetryAfter = 10
    magi.offense.reset()
    expect((magi.offense.stormOk())).toBeTrue()
  end)

  it("P2: the shield kill waits for the same exit (no erode for a stormhammer that will not go)", function()
    world({ mode = "fire", scalded = true, hp = 20, reso = { earth = 1 } })
    expect(hammer()).toBe(STORM)
    clock = clock + 2; assess(24)
    affs({ "shield" })
    expect(hammer() ~= T("cast erode at <T> maintain")).toBeTrue()
    clock = clock + 9; assess(24)
    expect(hammer()).toBe(T("cast erode at <T> maintain"))
  end)

  it("a stormhammer sent through magi.storm (005) is stamped too, for our target only", function()
    local savedStorm = magi.storm
    local ran, why = pcall(dofile, MAGE .. "005_Stormhammer_Targeting.lua")
    if not ran then magi.storm = savedStorm; error(why, 0) end
    local savedSelect = magi.storm.selectTargets
    world({ mode = "fire", scalded = true, hp = 20, reso = { earth = 1 } })
    magi.storm.selectTargets = function() magi.storm.targets = { "Somebody", NAME } end
    magi.offense.dispatch()
    local st = magi.offense.state
    expect(st.stormWho).toBeNil()                      -- sent: the names wait for the cast line
    stormCastRow()
    expect(st.stormWho).toBe(NAME)
    expect(st.stormHpBefore).toBe(20)
    expect(sent[#sent]:find("cast stormhammer at Somebody and " .. NAME, 1, true) ~= nil).toBeTrue()
    magi.storm.selectTargets = function() magi.storm.targets = { "Somebody" } end
    magi.offense.reset()
    magi.offense.dispatch()
    stormCastRow()
    expect(st.stormWho).toBeNil()
    magi.storm.selectTargets = savedSelect
    magi.storm = savedStorm
  end)
end)

describe("the second review (v4.7.616): fixes A to I", function()
  local TL = dofile("src_new/tests/trigger_lib.lua")
  -- A real trigger, with the `matches` its own pattern builds from the line (trigger_lib): the pattern must match.
  local function fireLine(path, text, timers)
    local m = TL.captures(TL.patterns(path), text)
    if not m then error("no pattern of " .. path .. " matches: " .. text, 0) end
    runTrigger(path, text, m, timers)
  end
  local function runAll(timers)
    local box = ataxia_boxEcho
    ataxia_boxEcho = function() end
    local ran, why = pcall(function() for _, t in ipairs(timers) do t[2]() end end)
    ataxia_boxEcho = box
    if not ran then error(why, 0) end
  end

  -- A: 401 with the stubs its other branches need, all put back.
  local DIED = TRIGGERS .. "401_Target_Has_Died.lua"
  local DIED_STUBS = { "resetStatesV3", "ataxia_resetTargetBals", "twohanded_resetFractures", "expandAlias", "shikudo",
    "ataxia_paused", "ataxiaToggle", "ataxia_isClass", "tAffs", "php", "targetHealth" }
  local function died(text)
    local saved = {}
    for _, k in ipairs(DIED_STUBS) do saved[k] = _G[k] end
    resetStatesV3, ataxia_resetTargetBals, twohanded_resetFractures = function() end, function() end, function() end
    expandAlias, shikudo, ataxiaToggle = function() end, nil, function() end
    ataxia_paused, ataxia_isClass = function() return false end, function() return false end
    local ran, why = pcall(fireLine, DIED, text)
    for _, k in ipairs(DIED_STUBS) do _G[k] = saved[k] end
    if not ran then error(why, 0) end
  end
  local function routeState()
    local st = magi.offense.state
    st.lockWho, st.lockSince, st.stalledWho = NAME, clock - 13, NAME
    st.calcifications, st.calcificationsWho = 2, NAME
    return st
  end

  it("A: our target's slain line (401) clears the route state; an ally's death does not", function()
    world({ mode = "lock", reso = { fire = 1, water = 1, earth = 2, air = 1 } })
    local st = routeState()
    died("Antoninus has been slain by Grounde.")        -- (test_magi_group_rounds' ally death line)
    expect(st.lockWho).toBe(NAME)
    expect(st.stalledWho).toBe(NAME)
    -- kb/raw/logs/2026-10-11_mystor_shikudo-vs-apostate_win_LcJC-rJ5.txt: "You have slain Agathon.", with our name.
    died("You have slain " .. NAME .. ".")
    expect(st.lockWho).toBeNil()
    expect(st.stalledWho).toBeNil()
    expect(st.calcifications).toBe(0)
    -- The rematch: the same name typed again (no "changed target"), cc starts on the lock, not the glaciate route.
    affs({ "asthma" })
    expect(round()).toBe(T("cast dehydrate at <T>"))
  end)

  it("A: no cc round for over 20 s on the target (lockIdleRestart): the lock clock starts again", function()
    world({ mode = "lock", affs = { "asthma" }, reso = { fire = 1, water = 1, earth = 2, air = 1 } })
    expect(round()).toBe(T("cast dehydrate at <T>"))
    clock = clock + 11.9
    expect(round()).toBe(T("cast dehydrate at <T>"))
    clock = clock + 25                                   -- they left and came back
    expect(round()).toBe(T("cast dehydrate at <T>"))    -- planS: 36.9 s on one clock, the glaciate route (magma)
    clock = clock + 12.1                                  -- with rounds: the clock runs again
    expect(round()).toBe(T("cast magma at <T>"))
  end)

  it("H: the lock clock counts from the last round its pieces ROSE: one cure does not abandon it", function()
    world({ mode = "lock", affs = { "asthma" }, reso = { fire = 1, water = 2, earth = 2, air = 1 } })
    expect(round()).toBe(T("cast mudslide at <T>"))
    clock = clock + 8
    affs({ "asthma", "slickness" })                      -- 1 -> 2 pieces: the clock starts again
    expect(round()).toBe(T("cast mudslide at <T>"))
    clock = clock + 6
    affs({ "asthma" })                                   -- they cured the slickness, 14 s after the first press
    expect(round()).toBe(T("cast mudslide at <T>"))     -- planS: 14 s from the first press, the glaciate route
    clock = clock + 6.1                                  -- 12.1 s since the pieces last rose
    expect(round()).toBe(T("cast magma at <T>"))
  end)

  it("B: a body row that the burn row proves a MENDING: the torso stays calcified, no restoration window", function()
    world({ mode = "water", affs = { "calcifiedtorso", "burning" }, burns = 2, reso = { earth = 1 } })
    magi.offense.noteCalcify(NAME)
    local timers = {}
    bodyRow(timers)                                      -- 393 reads a restoration (calcifiedtorso in V3)
    local _, why = magi.offense.freezeWindow()
    expect(why).toContain("a restoration")
    diminishRow()                                        -- 0 s later: it was a mending
    _, why = magi.offense.freezeWindow()
    expect(why).toContain("an ordinary salve")
    clock = clock + 1                                    -- past 0.92 s: no salve window of theirs
    _, why = magi.offense.freezeWindow()
    expect(tostring(why):find("applied", 1, true)).toBeNil()
    runAll(timers)                                       -- 393's restoration timer
    expect(haveAff("calcifiedtorso")).toBeTrue()          -- planS erased it here
    expect(magi.offense.calcifyAge() ~= nil).toBeTrue()
    -- The same row with no burn row after it: the restoration's timer erases it, as before.
    world({ mode = "water", affs = { "calcifiedtorso" }, reso = { earth = 1 } })
    magi.offense.noteCalcify(NAME)
    timers = {}
    bodyRow(timers)
    clock = clock + 0.5
    diminishRow()                                        -- 0.5 s later: not that row's (a tree's burn cure)
    runAll(timers)
    expect(haveAff("calcifiedtorso")).toBeFalse()
    expect(magi.offense.calcifyAge()).toBeNil()
  end)

  it("E: vv's torso kill stops after torsoKillMax (2) earth emanations at one calcification", function()
    world({ mode = "water", scalded = true, affs = { "calcifiedtorso" }, reso = { earth = 3, fire = 1 } })
    magi.offense.noteCalcify(NAME)
    clock = clock + 11
    magi.resonanceAt.earth = clock
    expect(round()).toBe(T("cast emanation at <T> earth"))
    magi.offense.noteCalcify(NAME)                       -- enamation/004's line: one torso kill spent
    clock = clock + 2
    expect(round()).toBe(T("cast emanation at <T> earth"))
    magi.offense.noteCalcify(NAME)
    clock = clock + 2
    local ok, why = magi.offense.torsoKillOk()
    expect(ok).toBeFalse()
    expect(why).toContain("torsoKillMax 2")
    expect(round()).toBe(T("cast firelash at <T>"))      -- the setup goes on (planS emanated earth for good)
  end)

  it("E: a stalled target goes to the fire route before the torso kill", function()
    world({ mode = "water", affs = { "calcifiedtorso" }, reso = { earth = 3 } })
    local st = magi.offense.state
    st.calcifyAt, st.calcifyWho = clock - 11, NAME
    st.calcifications, st.calcificationsWho = 2, NAME
    expect(round()).toBe(T("cast magma at <T>"))         -- the fire route (not scalded); planS: emanation earth
    expect(st.stalledWho).toBe(NAME)
  end)

  it("G: the earth emanation and the calcification count belong to one target (a switch that skipped reset)", function()
    world({ mode = "water", scalded = true, reso = { earth = 1 } })
    local st = magi.offense.state
    magi.offense.noteCast("emanation earth", NAME)
    st.calcifications, st.calcificationsWho = 2, NAME
    expect((magi.offense.freezePhase())).toBeTrue()
    target = "Othername"                                 -- the basher switched; no "changed target" reset
    expect((magi.offense.freezePhase())).toBeFalse()     -- planS: the old target's emanation opened this one's phase
    expect((magi.offense.glaciateStalled())).toBeFalse() -- planS: the old target's two windows stalled this one
    magi.offense.noteCalcify("Othername")
    expect(st.calcifications).toBe(1)
    target = NAME
  end)

  it("I: 026's torso line runs noteCalcify; 021's six rows stamp the planes, the counts only for our target", function()
    world({ mode = "water" })
    -- Modelled on 026's pattern (no capture of this row in kb/raw).
    fireLine(TRIGGERS .. "general/026_Calcify.lua", "You sense calcification setting in across the torso of " .. NAME .. ".")
    expect(magi.offense.calcifyAge()).toBe(0)
    expect(magi.offense.state.calcifications).toBe(1)
    expect(magi.offense.torsoCalcified()).toBeTrue()
    -- Each row built from its pattern in 021 (no first-person capture in kb/raw), at a bystander, then at our target.
    local ROWS = {
      { "You weave fire and earth and bubbling magma boils into existence to wash over %s in a skin-melting tide.", { "earth", "fire" } },
      { "Weaving the elements of fire and water, you attempt to rip the excess water from the body of %s.", { "fire", "water" } },
      { "You click your fingers and lightning strikes from the air to smite %s.", { "air", "fire" } },
      { "You tap the Elemental Plane of Earth, summoning up a flurry of rocks to bombard %s.", { "air", "earth" } },
      { "You form a lash of fire, and send it to scorch the flesh of %s.", { "fire" }, "firelashAt" },
      { "You weave earth and water and a torrent of thick mud thunders forth to roll over %s, knocking him sprawling.", { "earth", "water" }, "mudslideAt" },
    }
    local tt = tempTimer
    for _, row in ipairs(ROWS) do
      for _, who in ipairs({ "Somebody", NAME }) do
        world({ mode = "water" })
        clock = clock + 1
        fireLine(TRIGGERS .. "general/021_Spell_Outcomes.lua", string.format(row[1], who))
        for _, p in ipairs(row[2]) do
          if magi.resonanceAt[p] ~= clock then error(row[1] .. " at " .. who .. ": plane " .. p .. " not stamped", 0) end
        end
        if row[3] then expect(magi.offense.state[row[3]] ~= nil).toBe(who == NAME) end
      end
    end
    tempTimer = tt
  end)

  it("I: enamation/004's line stamps the emanation (noteCast): the freeze phase opens, the setup firelash counts again", function()
    world({ mode = "water", scalded = true, reso = { earth = 1 } })
    magi.offense.noteCast("firelash", NAME)
    expect(magi.offense.setupFirelashSpent()).toBeTrue()
    expect((magi.offense.freezePhase())).toBeFalse()
    clock = clock + 1
    fireLine(TRIGGERS .. "enamation/004_Earth_Emanation.lua", "The might of elemental Earth thrumming within your bones, you point a primordial staff at "
      .. NAME .. " and an intangible wave of power strikes forth to smite him.")
    local phase, why = magi.offense.freezePhase()
    expect(phase).toBeTrue()
    expect(why).toBe("the torso emanation is in")
    expect(magi.offense.setupFirelashSpent()).toBeFalse()
  end)
end)

describe("the settings survive a reload", function()
  it("a reload of 004 keeps a value set since, and adds a key it did not have", function()
    magi.offense.config.glaciateBelow = 45
    magi.offense.config.calcifyWindow = nil
    local ok2, e2 = pcall(dofile, MAGE .. "004_Magi_Offense.lua")
    if not ok2 then error(e2, 0) end
    expect(magi.offense.config.glaciateBelow).toBe(45)
    expect(magi.offense.config.calcifyWindow).toBe(8)
    magi.offense.config.glaciateBelow = 60
  end)
end)

describe("the player's side: mm status, help, vv", function()
  local MM = bodyOf(ALIASES .. "magi_things/006_Magi_Mode.lua")
  local HELP = bodyOf(ALIASES .. "magi_things/001_Magi_Help.lua")
  local VV = bodyOf(ALIASES .. "153_Fourth_Attack_(All_Classes).lua")

  it("mm in fire mode names the fire path; a calcified torso shows its age", function()
    world({ mode = "fire" })
    echoes = {}
    matches = { "mm", "" }
    MM()
    expect(said()).toContain("Fire path: <white>1")
    world({ mode = "water", affs = { "calcifiedtorso" } })
    magi.offense.state.calcifyAt, magi.offense.state.calcifyWho = clock - 11, NAME
    echoes = {}
    MM()
    expect(said()).toContain("NOT CURED")
    expect(said():find("[\128-\255]")).toBeNil()
  end)

  it("vv sets water mode and casts the glaciate route", function()
    world({ mode = "fire" })
    sent = {}
    VV()
    expect(magi.offense.state.mode).toBe("water")
    expect(sent[#sent]:find("cast magma at " .. NAME, 1, true) ~= nil).toBeTrue()
  end)

  it("magi help names Pharaus's three routes", function()
    echoes = {}
    HELP()
    local s = said()
    expect(s).toContain("XX")
    expect(s).toContain("VV")
    expect(s).toContain("CC")
    expect(s).toContain("Pharaus")
    expect(s:find("[\128-\255]")).toBeNil()
  end)
end)

end)

getEpoch = savedEpoch
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
table.contains = savedContains
if not ok then error(err, 0) end
