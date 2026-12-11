-- test_hidden_health_2026_12_04.lua -- health hidden by recklessness (basher/018_Hidden_Health.lua)
--
-- The maintainer, 2026-12-04, after two deaths in ripple 45: "We are dying here because the wade
-- ongoing effect gives reckless and we need to be more conservative because we cannot see our health."
-- Bravado: "You are perpetually reckless and unable to benefit from shields, prismatic barriers, or
-- blood barriers." (kb/raw/live/2026-11-23_mnemosyne-affix-library.txt:10). Every game line below is
-- read from kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt (the line number is beside it), or from
-- the file named beside it.
--
-- REAL code: 004 (gotUnknownAff), basher/001, 002 (the Monk round), 003 (bash stats), 016, 018,
-- misc_scripts/004 (the retardation sip line), mnemosyne/008 (the sweep holds), 009, 017 (the spawn
-- hold), the real `rage` alias, and the real triggers 049 (the inferno), 351 (Health lost),
-- balances/002 (sip), balances/004 (potash), magi_offense_tracking/033 (the Hot Springs heal),
-- curing/003 (the CURING STATUS rows). One shared Lua state: every global is restored at the end.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local RAW = "kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt"
local RAW_STATUS = "kb/raw/live/2026-12-04_curing-status.txt"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local T_INFERNO = TRIG .. "mnemosyne/049_Ablaze_Burn.lua"
local T_LOST = TRIG .. "351_Health_Lost_By_Type.lua"
local T_SIP = TRIG .. "balances/002_Sip_Used.lua"
local T_SIPBAL = TRIG .. "balances/003_Sip_Gained.lua"
local T_POTASH = TRIG .. "balances/004_Potash_Moss_Used.lua"
local T_SPRINGS = TRIG .. "magi_offense_tracking/033_Hot_Springs_Heal.lua"
local T_STATUS = TRIG .. "curing/003_Curing_Status_Sip_Line.lua"
local A_RAGE = "src_new/aliases/levi_ataxia/for_levi/levi_062424/rageblade/002_HUNTING.lua"
local TL = dofile("src_new/tests/trigger_lib.lua")

local L_INFERNO = "The roaring inferno engulfs you as you fight to find a way out."             -- raw 3654
local L_POTASH = "You feel your health and mana replenished."                                    -- raw 3408
local L_SPRINGS = "Warmth floods your veins, lifting the pain that plagues you in body and mind." -- raw 3402
local L_SIP = "The elixir heals and soothes you."             -- kb/raw/logs/ours/2026-11-03_081009_Froedine.log:3517
local L_FIRE = "Health lost: 1360 (fire)."                    -- kb/raw/live/vampire_death_2026-12-03.txt:25
local MAX = 15159                                             -- the reckless prompt, raw 3653: [15159] [100]

local clock = 90000
getEpoch = function() return clock end
local echoes, sent = {}, {}
function ataxiaEcho(m) echoes[#echoes + 1] = tostring(m) end
cecho = function() end
function get_Battlerage() end
-- A field of `table`, which the _G restore at the end does not see: kept and put back by hand.
local realContains = table.contains
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
-- Mudlet raises sysDataSendRequest for every command sent, so this send does too (basher/018 reads it).
send = function(c)
  sent[#sent + 1] = tostring(c)
  raiseEvent("sysDataSendRequest", c)
end
expandAlias = function() end
affed = function(a) return ataxia.afflictions[a] and true or false end
tempTimer = function() return 1 end
killTimer = function() end
ataxia_decision = function() end
-- The line functions a gag uses (not in mock_mudlet).
local deleted, lineTrigs, killed = 0, {}, {}
deleteLine = function() deleted = deleted + 1 end
isPrompt = function() return false end
tempLineTrigger = function(from, n, code)
  lineTrigs[#lineTrigs + 1] = { from = from, n = n, code = code }
  return #lineTrigs
end
killTrigger = function(id) killed[id] = true end
ataxiaWhy = setmetatable({ on = function() return false end, live = function() return false end },
  { __index = function() return function() end end })

gmcp = { Room = { Info = { area = "", num = 200, details = { "indoors" } } },
         Char = { Status = { class = "Magi" }, Vitals = { hp = MAX, maxhp = MAX, bal = "1", eq = "1" },
                  Defences = {} } }
ataxia = { settings = { separator = ";", sipping = {}, defences = { current = "" } },
           vitals = { hpp = 100, hp = MAX, maxhp = MAX, mp = 10000, maxmp = 10000, rage = 0 },
           afflictions = {}, defences = {}, denizensHere = {} }
ataxiaBasher = { enabled = true, manual = true, inMnemosyne = true, fleeThresholdPct = 25, shieldThresholdPct = 40 }
ataxiaTemp = {}
bashStats = {}
target = nil
mnemBravado = false

local cfg = { swarm = { enabled = true, threshold = 3 } }
ataxia.mnemosyne = {
  map = { current = 200, rooms = {} }, run = { ripple = 45 },
  explore = { on = true, lavaRooms = {}, lavaEdges = {} },
  _cfg = function() return cfg end,
  _scheduleTick = function() end,
  echo = function(m) echoes[#echoes + 1] = tostring(m) end,
  runHasAffix = function() return false end,
  _quiet = function() return cfg.quiet == true end, -- as mnemosyne/007 M._quiet
}

local function load(path)
  local okL, errL = pcall(dofile, path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
load(SCR .. "004_Aff_gains_losses.lua")
load(SCR .. "basher/001_Bashing_Functions.lua")
load(SCR .. "basher/002_Class_Bashing.lua")
load(SCR .. "basher/003_Bash_Stats_Functions.lua")
load(SCR .. "basher/016_Numb_Debt.lua")
load(SCR .. "basher/018_Hidden_Health.lua")
load(SCR .. "genrunning/001_Bashing_API.lua")
load(SCR .. "misc_scripts/004_Retardation_Management.lua")
load(SCR .. "mnemosyne/004_Parsers.lua")
load(SCR .. "mnemosyne/008_Explorer.lua")
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
load(SCR .. "mnemosyne/017_Affix_Registry.lua")
local M = ataxia.mnemosyne
local S = M.swarm

local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function echoCount(part)
  local n = 0
  for _, e in ipairs(echoes) do if has(e, part) then n = n + 1 end end
  return n
end

-- Run a trigger's real script on a real line. No basher target: the bash-window echoes are not ours.
local function fire(path, text, m)
  local realFg, realDeselect = fg, deselect
  fg, deselect = function() end, function() end
  line, matches = text, m or { text }
  local ok, err = pcall(dofile, path)
  fg, deselect = realFg, realDeselect
  if not ok then error(err, 0) end
end
-- The real pattern of trigger 351 builds `matches`, as Mudlet does.
local LOST_PATS = TL.patterns(T_LOST)
local function lost(text)
  local m = TL.captures(LOST_PATS, text)
  assert(m, "trigger 351 does not match: " .. text)
  fire(T_LOST, text, m)
end
local STATUS_PATS = TL.patterns(T_STATUS)
-- A row of CURING STATUS through trigger curing/003 when its real patterns match it. True if it fired.
local function statusRow(text)
  local m = TL.captures(STATUS_PATS, text)
  if not m then return false end
  fire(T_STATUS, text, m)
  return true
end
-- The captured block (kb/raw/live/2026-12-04_curing-status.txt), its rows in order, header left out.
local function statusRows()
  local rows = {}
  local f = assert(io.open(RAW_STATUS, "r"))
  for l in f:lines() do
    l = l:gsub("\r$", "")
    if not l:match("^# Source:") then rows[#rows + 1] = l end
  end
  f:close()
  return rows
end
-- The block as Mudlet delivers it: each row through the open gag (the tempLineTrigger 018 armed) and
-- through the trigger. Returns how many rows the permanent trigger fired on.
local function statusBlock(rows)
  local fired = 0
  for _, row in ipairs(rows or statusRows()) do
    local lt = lineTrigs[#lineTrigs]
    if lt and not killed[#lineTrigs] and ataxiaTemp.curingStatusGag then
      line = row
      assert(loadstring(lt.code))()
    end
    if statusRow(row) then fired = fired + 1 end
  end
  return fired
end
local function sipLine80() -- the game's own row, from the capture
  for _, row in ipairs(statusRows()) do
    if row:match("^Sip health at:") then return statusRow(row) end
  end
end
local function sipBalance() -- the real "sip balance back" trigger (its own type-3 pattern)
  fire(T_SIPBAL, "You may drink another health or mana elixir.")
end
local function count(cmd)
  local n = 0
  for _, c in ipairs(sent) do if c == cmd then n = n + 1 end end
  return n
end

-- GMCP as the reckless prompt shows it (raw 3653: [15159] [100]), or a real reading.
local function reading(hp)
  gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = hp, MAX
  ataxia.vitals.hp, ataxia.vitals.maxhp = hp, MAX
  ataxia.vitals.hpp = math.floor(hp * 100 / MAX)
end

local function fresh()
  clock = clock + 1000
  ataxiaTemp = { denizenState = {} }
  bashStats = {}
  echoes, sent = {}, {}
  deleted, lineTrigs, killed = 0, {}, {}
  mnemBravado, mnemFamine, mnemLastWord, mnemHaemophiliac = false, false, false, false
  ataxiaBasher.inMnemosyne = true -- an affix flag counts only in the tower (basher/001 affixInTower)
  ataxiaBasher.enabled = true
  magiHotSprings = nil
  ataxia.afflictions = {}
  ataxia.retardation = nil
  ataxia.vitals.sipbal = nil
  ataxia.vitals.mp, ataxia.vitals.maxmp = 10000, 10000
  if ataxiaTemp then ataxiaTemp.mnemHiddenWait = nil end
  M.map.current = 200
  ataxiaBasher_dmgSamples, ataxiaBasher_incSamples = {}, {}
  reading(MAX)
end

-- Bravado up, the prompt at full: the state of all 307 s of ripple 45.
local function bravado()
  mnemBravado = true
  ataxia.afflictions.recklessness = true
  reading(MAX)
end

local ok, err = pcall(function()

describe("hidden health: when is our health hidden", function()
  it("Bravado hides it; recklessness at a full prompt hides it; a reading below full is real", function()
    fresh()
    expect(ataxia_healthHidden()).toBeNil()
    mnemBravado = true
    expect(ataxia_healthHidden()).toBe("Bravado")
    mnemBravado = false
    ataxia.afflictions.recklessness = true
    expect(ataxia_healthHidden()).toBe("recklessness")
    reading(9000) -- a reckless prompt reads full; this one does not, so it is real
    expect(ataxia_healthHidden()).toBeNil()
  end)
end)

describe("hidden health: the estimate", function()
  it("under Bravado with no recent reading it starts at the maximum, said once", function()
    fresh()
    bravado()
    local hp, p = ataxia_hiddenHp()
    expect(hp).toBe(15159)
    expect(p).toBe(100)
    expect(echoCount("HEALTH HIDDEN<NavajoWhite> (Bravado): the prompt and GMCP read full. Using an estimate: 15159/15159")).toBe(1)
    ataxia_hiddenHpTick()
    ataxia_hiddenHpTick()
    expect(echoCount("HEALTH HIDDEN")).toBe(1)
  end)

  it("starts from a reading taken while our health was visible (3 s old)", function()
    fresh()
    reading(9000)
    ataxia_hiddenHpTick()
    clock = clock + 3
    bravado()
    expect(ataxia_hiddenHp()).toBe(9000)
  end)

  it("an inferno tick (the real trigger) takes 6.5% of the maximum with no measured tick", function()
    fresh()
    bravado()
    fire(T_INFERNO, L_INFERNO)
    expect(ataxia_hiddenHp()).toBe(14173) -- 15159 - 985.3
  end)

  it("a tick measured while our health was visible replaces the 6.5%", function()
    fresh()
    fire(T_INFERNO, L_INFERNO)
    lost(L_FIRE)                         -- the game's number for that tick
    clock = clock + 5
    bravado()
    fire(T_INFERNO, L_INFERNO)
    expect(ataxia_hiddenHp()).toBe(13799) -- 15159 - 1360
  end)

  it("a Health lost line right after the inferno line replaces the guess; it is not counted twice", function()
    fresh()
    bravado()
    fire(T_INFERNO, L_INFERNO)
    lost(L_FIRE)
    expect(ataxia_hiddenHp()).toBe(13799)
  end)

  it("heals add only the measured amounts: potash 7.9%, a sip 12%, Hot Springs 25%; never above the maximum", function()
    fresh()
    reading(5000)
    ataxia_hiddenHpTick()
    bravado()
    expect(ataxia_hiddenHp()).toBe(5000)
    fire(T_POTASH, "You eat a potash crystal.")  -- raw 3407: the eat line adds nothing
    expect(ataxia_hiddenHp()).toBe(5000)
    fire(T_POTASH, L_POTASH)
    expect(ataxia_hiddenHp()).toBe(6197)         -- + 1197.6
    fire(T_SIP, L_SIP)
    expect(ataxia_hiddenHp()).toBe(8016)         -- + 1819.1
    fire(T_SPRINGS, L_SPRINGS)
    expect(ataxia_hiddenHp()).toBe(11806)        -- + 3789.8
    fire(T_SPRINGS, L_SPRINGS)
    fire(T_SPRINGS, L_SPRINGS)
    expect(ataxia_hiddenHp()).toBe(15159)
  end)

  it("in combat it falls at 4.5% of the maximum a second when no rate was measured", function()
    fresh()
    bravado()
    ataxia_hiddenHpTick()
    for _ = 1, 10 do
      bashStats_recordDamage(3532)               -- raw 3430: "Damage dealt: 3532 (cold)."
      clock = clock + 1
      ataxia_hiddenHpTick()
    end
    expect(ataxia_hiddenHp()).toBe(8337)         -- 15159 - 10 x 682.2
    -- Out of combat (no hit of ours for more than 10 s) it does not fall.
    clock = clock + 11
    ataxia_hiddenHpTick()
    clock = clock + 5
    expect(ataxia_hiddenHp()).toBe(8337)
  end)

  it("a denizen rate measured while our health was visible replaces the default", function()
    fresh()
    ataxia_hiddenHpTick()
    for _ = 1, 30 do                             -- 30 s of combat, 300 a second taken
      bashStats_recordDamage(3532)
      lost("Health lost: 300 (fire).")           -- modelled on kb/raw/live/vampire_death_2026-12-03.txt:25
      clock = clock + 1
      ataxia_hiddenHpTick()
    end
    local rate, src = ataxia_hiddenHpRate(MAX)
    expect(src).toBe("measured")
    expect(math.floor(rate + 0.5)).toBe(300)
    bravado()
    ataxia_hiddenHpTick()
    for _ = 1, 10 do
      bashStats_recordDamage(3532)
      clock = clock + 1
      ataxia_hiddenHpTick()
    end
    expect(ataxia_hiddenHp()).toBe(12159)       -- 15159 - 10 x 300
  end)

  it("ends when the reading is real again, and says the reading and the estimate", function()
    fresh()
    bravado()
    fire(T_INFERNO, L_INFERNO)
    mnemBravado = false
    ataxia.afflictions.recklessness = nil
    reading(12000)
    expect(ataxia_hiddenHp()).toBeNil()
    expect(echoCount("HEALTH VISIBLE<NavajoWhite> again: 12000/15159 (the estimate was 14173)")).toBe(1)
  end)

  it("a death ends it; the rebirth under Bravado starts again at the maximum", function()
    fresh()
    bravado()
    fire(T_INFERNO, L_INFERNO)
    ataxia_hiddenHpReset("we died")
    expect(ataxia_hiddenHp()).toBe(15159)
  end)
end)

describe("hidden health: the safeties read the estimate", function()
  it("safeHp / safeHpp and the swarm's escape line", function()
    fresh()
    expect(ataxiaBasher_safeHpp()).toBe(100)
    expect(S.escapeLine()).toBe(35)
    reading(7000)
    ataxia_hiddenHpTick()
    bravado()                                    -- GMCP now reads 15159 / 100%
    expect(ataxia.vitals.hpp).toBe(100)
    expect(ataxiaBasher_safeHp()).toBe(7000)
    expect(ataxiaBasher_safeHpp()).toBe(46)
    expect(S.escapeLine()).toBe(50)              -- at least 50 while health is hidden
    expect(ataxiaBasher_lastStandCritical(ataxiaBasher_safeHpp())).toBeTrue()
  end)

  -- A heal bar that hidden health cannot prove (mnemosyne/009 healBar): with no heal line the estimate
  -- rests at the sip floor, so a bar of 85 or 95 waited out the 60 s cap and landed without proof.
  it("while the sip floor holds, a heal bar above 80 is 80; at the retarded line (45) the bar stands", function()
    fresh()
    expect(S._healBar(85)).toBe(85)                -- health visible: the bar stands
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    ataxia.afflictions.recklessness = nil          -- Bravado alone hides it; nothing left to cure
    sipLine80()                                    -- the game's row: "Sip health at:             80%"
    expect(S._healBar(85)).toBe(85)                -- hidden, but no idle sip balance yet
    expect(S._mayReturn()).toBeFalse()
    sipBalance()
    clock = clock + 3.5
    expect(ataxia_hiddenHpp()).toBe(80)            -- the floor
    expect(S._healBar(85)).toBe(80)
    expect(S._healBar(95)).toBe(80)
    expect(S._healBar(70)).toBe(70)                -- a bar under the line stands
    S.recoverTarget = nil
    expect(S._mayReturn()).toBeTrue()              -- returnAt 85, proven 80
    expect(S._recoverHealed()).toBeTrue()          -- recoverAt 95, proven 80
    setRetardationSip()                            -- the real retardation code sends `curing siphealth 45`
    local back, healed = S._mayReturn(), S._recoverHealed()
    setNormalSip()
    expect(back).toBeFalse()                       -- 45 is too low to go back in on
    expect(healed).toBeFalse()
  end)

  -- The one rule, in 018 (2026-12-04 review): the swarm's bars and the sweep's holds read it.
  it("ataxia_hiddenHealBar: a bar in, the bar to use and why out", function()
    fresh()
    expect(ataxia_hiddenHealBar(90)).toBe(90)                       -- health visible
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    local bar, why = ataxia_hiddenHealBar(90)
    expect(bar).toBe(90)
    expect(why).toBe("the sip line is not known this session") -- no episode tick yet, so nothing asked
    sipLine80()
    sipBalance()
    clock = clock + 3.5
    bar, why = ataxia_hiddenHealBar(90)
    expect(bar).toBe(80)
    expect(why).toBe("the sip floor proves 80%")
    expect(ataxia_hiddenHealBar(75)).toBe(75)
    dofile(A_RAGE)                                                  -- the real `rage` alias: curing siphealth 30
    bar, why = ataxia_hiddenHealBar(90)
    expect(bar).toBe(90)
    expect(why).toBe("the sip line 30% is under 80%, too low to go back in on")
  end)

  it("the Hot Springs heal: due under hidden health after a hit of ours, not at a visible 100%", function()
    fresh()
    magiHotSprings = true
    ataxiaTemp.hotSpringsHealAt = clock - 40     -- the 30 s clock is up
    local due, why = ataxiaBasher_magiHotSpringsHeal()
    expect(due).toBeFalse()
    expect(why).toBe("health 100% is above 75%")
    bravado()
    bashStats_recordDamage(3532)
    due, why = ataxiaBasher_magiHotSpringsHeal()
    expect(due).toBeTrue()
    expect(has(why, "health is hidden (Bravado; estimate 100%)")).toBeTrue()
    ataxiaTemp.hotSpringsHealAt = clock - 10     -- the clock still refuses
    expect((ataxiaBasher_magiHotSpringsHeal())).toBeFalse()
  end)
end)

describe("hidden health: one retreat more, once", function()
  it("an estimate at critical health lifts the spent retreat once in the episode", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    S.retreatSpentAt = clock
    local kind = S._spentExemption()
    expect(kind).toBe("hidden")
    expect(S._spendExemption("north")).toBeTrue()
    expect(S._spentExemption()).toBeNil()
    S.retreatSpentAt = nil
  end)
end)

-- THE TWO DEATHS, REPLAYED. Each line of the raw file in order, through the real triggers: the inferno
-- ticks, the potash and Hot Springs heals, and our own "Damage dealt" lines (the combat clock). The sip
-- lines are gagged in these logs (balances/002 deletes them while bashing), so no sip is counted here:
-- the estimate is lower than the live one would be.
local function seconds(ts)
  local h, m, s = ts:match("^(%d%d):(%d%d):(%d%d%.%d+)$")
  return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s)
end

local function replay(fromRow, toRow)
  local rows = {}
  local f = assert(io.open(RAW, "r"))
  local n = 0
  for l in f:lines() do
    n = n + 1
    if n >= fromRow and n <= toRow then rows[#rows + 1] = l end
  end
  f:close()
  local first50, first35, low
  for _, l in ipairs(rows) do
    local ts, text = l:match("^(%d%d:%d%d:%d%d%.%d+) (.*)$")
    if ts then
      clock = 200000 + seconds(ts)
      if text == L_INFERNO then fire(T_INFERNO, L_INFERNO)
      elseif text == L_POTASH then fire(T_POTASH, L_POTASH)
      elseif text == L_SPRINGS then fire(T_SPRINGS, L_SPRINGS)
      else
        local dealt = text:match("^Damage dealt: (%d+)")
        if dealt then bashStats_recordDamage(tonumber(dealt)) end
      end
      local _, p = ataxia_hiddenHp()
      if p then
        if p <= 50 and not first50 then first50 = ts end
        if p <= 35 and not first35 then first35 = ts end
        low = p
      end
    end
  end
  return first50, first35, low
end

describe("hidden health: the deaths of ripple 45, replayed", function()
  -- Death 2: engaged Celepharn at 09:47:16 (raw 4370 area), slain 09:47:36.143 (raw 4585). The estimate
  -- reaches the hidden escape line (50%) 4.1 s before the death, where the Magi kite (mnemosyne/018,
  -- on by default, the explorer off) would have started; the prompt read 100% to the end.
  it("death 2: from the rebirth (raw 3739) to the slain line (raw 4585) the estimate crosses 50% 4.1 s before the death", function()
    fresh()
    bravado()
    local at50, at35, last = replay(3738, 4585)
    expect(at50).toBe("09:47:32.025")
    expect(at35).toBe("09:47:33.960")
    expect(last).toBe(33)
  end)

  -- Death 1 is the limit of a replay: our sips are not in the logs (the user gags them, and so do
  -- balances/002 and 003 while bashing), so nothing raises the estimate but potash and Hot Springs,
  -- and it crosses 50% 17 s after GO in a fight we lived through for five minutes. Live, each sip
  -- adds SIP_PCT and the sip floor (next test) holds it at the sip line while SSC does not sip.
  it("death 1 without our sips: the estimate falls to 50% 17 s after GO (the replay's lower bound)", function()
    fresh()
    bravado()
    local at50, _, last = replay(5, 3657)
    expect(at50).toBe("09:40:53.104")
    expect(last).toBe(1)
  end)
end)

describe("hidden health: the sip floor", function()
  it("sip balance up 3 s with no sip lifts the estimate to the sip line (80); a sip or anorexia ends the proof", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    sipLine80()                                             -- the game's row: "Sip health at:             80%"
    expect(ataxia_hiddenHp()).toBe(4000)                    -- 26%
    sipBalance()                                            -- the trigger's own pattern (type 3)
    expect(ataxia.vitals.sipbal).toBeTrue()
    clock = clock + 2
    expect(ataxia_hiddenHp()).toBe(4000)                    -- 2 s: SSC may still be sipping
    clock = clock + 1.5
    expect(ataxia_hiddenHp()).toBe(12127)                   -- 80% of 15159
    -- Anorexia stops every sip, so no sip proves nothing.
    reading(4000); ataxia.afflictions = {}; mnemBravado = false
    ataxia_hiddenHpTick()
    bravado()
    ataxia.afflictions.anorexia = true
    clock = clock + 10
    expect(ataxia_hiddenHp()).toBe(4000)
    ataxia.afflictions.anorexia = nil
    -- A sip used ends the sip balance: no floor until it comes back.
    fire(T_SIP, L_SIP)
    expect(ataxia.vitals.sipbal).toBeFalse()
    clock = clock + 10
    expect(ataxia_hiddenHp()).toBe(5819)                    -- 4000 + 12%, no floor
    -- Retarded, the real retardation code sends `curing siphealth 45` (misc_scripts/004 setRetardationSip).
    setRetardationSip()
    sipBalance()
    clock = clock + 4
    expect(ataxia_hiddenHp()).toBe(6821)                    -- 45%
    setNormalSip()
    -- Curing off ("Curing disabled.", trigger 317): the server sips nothing, so an idle balance proves nothing.
    reading(4000); ataxia.afflictions = {}; mnemBravado = false
    ataxia_hiddenHpTick()
    bravado()
    ataxia.settings = ataxia.settings or {}
    local wasPaused = ataxia.settings.paused
    ataxia.settings.paused = true
    sipBalance()
    clock = clock + 4
    local est = ataxia_hiddenHp()
    ataxia.settings.paused = wasPaused
    expect(est).toBe(4000)
  end)
end)

-- THE SIP LINE IS THE GAME'S (2026-12-04 review). The floor assumed CURING SIPHEALTH 80; the `rage`
-- alias sends 30, and a player can type any value. The game's CURING STATUS states it
-- (kb/raw/live/2026-12-04_curing-status.txt), and every `curing siphealth N` sent is recorded.
describe("hidden health: the sip line", function()
  it("the captured CURING STATUS block: the real trigger fires on its three rows and records 80 and Sipping Yes", function()
    fresh()
    local fired = statusBlock()
    expect(fired).toBe(3)                                   -- "Curing Status:", "Sipping:", "Sip health at:"
    expect(ataxiaTemp.sipLine.pct).toBe(80)
    expect(ataxiaTemp.sipLine.src).toBe("CURING STATUS")
    expect(ataxiaTemp.sipping.on).toBeTrue()
    expect(deleted).toBe(0)                                 -- we did not ask: the player reads it all
  end)

  it("no line known: no floor; the episode asks CURING STATUS once and gags only its answer", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    expect(ataxia_hiddenHp()).toBe(4000)
    expect(count("curing status")).toBe(1)
    expect(echoCount("sip line unknown, asking CURING STATUS once")).toBe(1)
    sipBalance()
    clock = clock + 3.5
    expect(ataxia_hiddenHp()).toBe(4000)                    -- no line, no floor
    clock = clock + 0.5                                     -- the answer, 4 s after the ask
    statusBlock()
    expect(deleted).toBe(33)                                -- the title and the 32 rows after it
    expect(killed[1]).toBeTrue()                            -- the gag ends at the closing rule
    expect(ataxiaTemp.sipLine.pct).toBe(80)
    expect(ataxia_hiddenHp()).toBe(12127)                   -- now the floor holds
    -- A new episode in this session does not ask again.
    ataxia_hiddenHpReset("we died")
    ataxiaTemp.sipLine = nil
    reading(5000)
    ataxia_hiddenHpTick()
    bravado()
    ataxia_hiddenHp()
    expect(count("curing status")).toBe(1)
    -- The player's own CURING STATUS later is not gagged, and is read.
    clock = clock + 30
    statusBlock()
    expect(deleted).toBe(33)
    expect(ataxiaTemp.sipLine.pct).toBe(80)
  end)

  it("Sipping: No means no floor; `curing sipping on` brings it back", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    sipLine80()
    expect(statusRow("Sipping:                   No")).toBeTrue() -- modelled on the capture's row
    sipBalance()
    clock = clock + 3.5
    expect(ataxia_hiddenHp()).toBe(4000)
    raiseEvent("sysDataSendRequest", "CURING SIPPING ON")   -- typed by the player, any case
    expect(ataxia_hiddenHp()).toBe(12127)
  end)

  it("every `curing siphealth N` sent counts, from any sender: the player's 30, then install's 80", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    raiseEvent("sysDataSendRequest", "CURING SIPHEALTH 30") -- modelled on the `rage` alias's command
    expect(ataxiaTemp.sipLine.src).toBe("sent: curing siphealth 30")
    sipBalance()
    clock = clock + 3.5
    expect(ataxia_hiddenHp()).toBe(4547)                    -- 30% of 15159, not 80%
    setNormalSip()                                          -- the real code: curing siphealth 80
    expect(ataxia_hiddenHp()).toBe(12127)
  end)
end)

-- A PREDICTED RECKLESSNESS (2026-12-04 review). The nightmare death (kb/raw/logs/
-- 2026-11-20_mnemosyne-nightmare-death.txt): row 6 reads [15696] [100] with no `rec` in the bracket, row 21
-- is SSC's "You have already predicted that you have that affliction.", and row 69 the real 2743 after
-- the cure. gotUnknownAff (004) is the real one; trigger 715 calls it on "You are confused as to the
-- effects of the venom." (row 10).
describe("hidden health: a predicted recklessness", function()
  it("hides health at a full reading; the start is the last reading below the maximum, not the fake full one", function()
    fresh()
    reading(9000)
    ataxia_hiddenHpTick()
    clock = clock + 1
    reading(MAX)
    ataxia_hiddenHpTick()                                   -- the reckless prompt, before the venom line
    expect(ataxiaTemp.hpTrusted.hp).toBe(15159)
    gotUnknownAff()
    expect(count("curing predict recklessness")).toBe(1)
    expect(ataxiaTemp.recklessPredictedAt).toBe(clock)
    expect(ataxia_healthHidden()).toBe("recklessness")
    expect(ataxia_hiddenHp()).toBe(9000)
  end)

  it("a full reading while the stamp holds is never stored as trusted", function()
    fresh()
    reading(9000)
    ataxia_hiddenHpTick()
    reading(MAX)                                            -- no vitals tick before the venom line
    gotUnknownAff()
    clock = clock + 1; ataxia_hiddenHpTick()
    clock = clock + 1; ataxia_hiddenHpTick()
    expect(ataxiaTemp.hpTrusted.hp).toBe(9000)
  end)

  it("ends at the first reading below the maximum, and says the real reading", function()
    fresh()
    reading(9000)
    ataxia_hiddenHpTick()
    reading(MAX)
    gotUnknownAff()
    expect(ataxia_hiddenHp()).toBe(9000)
    reading(2743)                                           -- the real reading after the cure (row 69)
    expect(ataxia_hiddenHp()).toBeNil()
    expect(ataxiaTemp.recklessPredictedAt).toBeNil()
    expect(echoCount("HEALTH VISIBLE<NavajoWhite> again: 2743/15159 (the estimate was 9000)")).toBe(1)
    expect(ataxiaTemp.hpTrusted.hp).toBe(2743)
  end)

  it("ends 10 s after the last stamp: a misprediction keeps us blind no longer", function()
    fresh()
    gotUnknownAff()
    clock = clock + 9.9
    expect(ataxia_healthHidden()).toBe("recklessness")
    clock = clock + 0.2
    expect(ataxia_healthHidden()).toBeNil()
  end)

  it("the confirmed flag continues the episode: no VISIBLE echo, the estimate stays", function()
    fresh()
    reading(9000)
    ataxia_hiddenHpTick()
    reading(MAX)
    gotUnknownAff()
    fire(T_INFERNO, L_INFERNO)
    expect(ataxia_hiddenHp()).toBe(8014)
    ataxia.afflictions.recklessness = true                  -- the flag arrives
    clock = clock + 11                                      -- past the stamp's bound
    expect(ataxia_hiddenHp()).toBe(8014)
    expect(echoCount("HEALTH VISIBLE")).toBe(0)
  end)

  -- Bravado: the vitals always read full, so a full reading says nothing about the affliction.
  it("under Bravado a hidden affliction is counted, not predicted as recklessness", function()
    fresh()
    bravado()
    gotUnknownAff()
    expect(count("curing predict recklessness")).toBe(0)
    expect(ataxiaTemp.recklessPredictedAt).toBeNil()
    expect(#lineTrigs).toBe(1)
    expect(lineTrigs[1].code).toBe("confirmedUnknownAff()")
  end)
end)

describe("hidden health: a death ends it (trigger 407's path, genrunning/001)", function()
  it("ataxiaBasher_onDeath resets the estimate and the prediction; the rebirth under Bravado starts at the maximum", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    fire(T_INFERNO, L_INFERNO)
    expect(ataxia_hiddenHp()).toBe(3014)
    ataxiaTemp.recklessPredictedAt = clock
    ataxiaBasher.enabled = false                            -- the reset runs before the basher's own stop
    ataxiaBasher_onDeath(true)
    expect(ataxiaTemp.recklessPredictedAt).toBeNil()
    expect(ataxia_hiddenHp()).toBe(15159)
  end)
end)

-- THE REASON CHANGES, THE BLINDNESS DOES NOT (2026-12-04 review): at each Bravado ripple start the
-- reason goes from recklessness to Bravado.
describe("hidden health: a change of the reason", function()
  it("keeps the estimate and says so; no false HEALTH VISIBLE", function()
    fresh()
    reading(9000)
    ataxia_hiddenHpTick()
    clock = clock + 1
    ataxia.afflictions.recklessness = true
    reading(MAX)
    expect(ataxia_hiddenHp()).toBe(9000)
    fire(T_INFERNO, L_INFERNO)
    expect(ataxia_hiddenHp()).toBe(8014)
    mnemBravado = true
    expect(ataxia_hiddenHp()).toBe(8014)
    expect(echoCount("HEALTH VISIBLE")).toBe(0)
    expect(echoCount("HEALTH HIDDEN<NavajoWhite> (Bravado, was recklessness): the estimate stays at 8014/15159 (52%)")).toBe(1)
  end)

  it("after a reconnect with no trusted reading it does not raise the estimate to the maximum", function()
    fresh()
    ataxia.afflictions.recklessness = true
    reading(MAX)
    expect(ataxia_hiddenHp()).toBe(7579)                    -- no reading: 50% assumed
    mnemBravado = true
    expect(ataxia_hiddenHp()).toBe(7579)
  end)
end)

describe("hidden health: the affix flags count only in the tower", function()
  it("Bravado flag set, outside the tower: the real reading 7500/15000 is read, 50%", function()
    fresh()
    mnemBravado = true
    ataxiaBasher.inMnemosyne = false
    gmcp.Char.Vitals.hp, gmcp.Char.Vitals.maxhp = 7500, 15000
    ataxia.vitals.hp, ataxia.vitals.maxhp, ataxia.vitals.hpp = 7500, 15000, 50
    local p = ataxia_effHpp()
    ataxiaBasher.inMnemosyne = true
    expect(p).toBe(50)
  end)

  -- The review of the fixes found six readers outside the tower code that read the raw flags (the PvP
  -- shield and tree answers, the blackout tree, the mindseye keeper, the Bard back-hit bonus). Code
  -- outside the tower reads them only through the basher/001 helpers, which ask ataxiaBasher.inMnemosyne.
  it("no code outside the tower reads a raw affix flag (Bravado, Rimewrought, Shadow Tempo)", function()
    local allowed = { "/mnemosyne/", "/basher/001_Bashing_Functions.lua", "/basher/010_Mnemosyne_Legend_Deck.lua" }
    local h = assert(io.popen('find src_new/scripts src_new/triggers src_new/aliases src_new/keys src_new/timers -name "*.lua" 2>/dev/null'
      .. ' || dir /b /s src_new\\scripts\\*.lua src_new\\triggers\\*.lua src_new\\aliases\\*.lua src_new\\keys\\*.lua src_new\\timers\\*.lua 2>nul'))
    local bad, files = {}, 0
    for p in h:lines() do
      p = p:gsub("\r$", ""):gsub("\\", "/")
      local ok = false
      for _, a in ipairs(allowed) do if p:find(a, 1, true) then ok = true end end
      local f = io.open(p, "r")
      if f then
        files = files + 1
        local n = 0
        for l in f:lines() do
          n = n + 1
          local code = l:gsub("%-%-.*$", "")
          if not ok and (code:find("mnemBravado", 1, true) or code:find("mnemRimewrought", 1, true)
              or code:find("mnemShadowTempo", 1, true)) then
            bad[#bad + 1] = p:match("src_new/.*$") .. ":" .. n
          end
        end
        f:close()
      end
    end
    h:close()
    expect(files > 300).toBeTrue()                 -- the scan read the package, not an empty list
    expect(table.concat(bad, ", ")).toBe("")
  end)

  it("Shadow Tempo outside the tower: no doubled back bonus", function()
    fresh()
    mnemShadowTempo = true
    ataxiaBasher.inMnemosyne = false
    local outside = ataxiaBasher_shadowTempo()
    ataxiaBasher.inMnemosyne = true
    local inside = ataxiaBasher_shadowTempo()
    mnemShadowTempo = nil
    expect(outside).toBe(false)
    expect(inside).toBe(true)
  end)
end)

-- FAMINE: "your healing received from elixirs, moss, and potash is reduced by 20%"
-- (kb/raw/live/2026-11-23_mnemosyne-affix-library.txt:20).
describe("hidden health: Famine", function()
  it("a sip and potash heal 80% of their measure in the tower; the Hot Springs heal is not touched", function()
    fresh()
    reading(5000)
    ataxia_hiddenHpTick()
    bravado()
    mnemFamine = true
    fire(T_POTASH, L_POTASH)
    expect(ataxia_hiddenHp()).toBe(5958)                    -- + 1197.6 x 0.8
    fire(T_SIP, L_SIP)
    expect(ataxia_hiddenHp()).toBe(7413)                    -- + 1819.1 x 0.8
    fire(T_SPRINGS, L_SPRINGS)
    expect(ataxia_hiddenHp()).toBe(11203)                   -- + 3789.8, whole
  end)

  it("outside the tower the flag changes nothing", function()
    fresh()
    reading(5000)
    ataxia_hiddenHpTick()
    ataxia.afflictions.recklessness = true
    reading(MAX)
    mnemFamine = true
    ataxiaBasher.inMnemosyne = false
    fire(T_POTASH, L_POTASH)
    local hp = ataxia_hiddenHp()
    ataxiaBasher.inMnemosyne = true
    expect(hp).toBe(6197)
  end)
end)

describe("hidden health: what an inferno tick measures", function()
  it("only the first fire row after an inferno line is its number; the line's time stays for the room rate", function()
    fresh()
    bashStats_recordDamage(3532)
    fire(T_INFERNO, L_INFERNO)
    local lineAt = ataxiaTemp.infernoLineAt
    lost(L_FIRE)                                            -- the inferno's 1360
    lost("Health lost: 2600 (fire).")                       -- a fire denizen, modelled on vampire_death_2026-12-03.txt:25
    expect(#ataxiaTemp.infernoHits).toBe(1)
    expect(ataxia_hiddenInfernoHit(MAX)).toBe(1360)
    expect(ataxiaTemp.infernoLineAt).toBe(lineAt)
    clock = clock + 5
    bravado()
    fire(T_INFERNO, L_INFERNO)
    expect(ataxia_hiddenHp()).toBe(13799)                   -- 15159 - 1360, not - 2600
  end)

  it("a fire row 3 s after the inferno line is not its number", function()
    fresh()
    fire(T_INFERNO, L_INFERNO)
    clock = clock + 3
    lost(L_FIRE)
    expect(ataxiaTemp.infernoHits).toBeNil()
  end)
end)

describe("hidden health: the measured denizen rate", function()
  local function combat(sec, each, extra)
    for _ = 1, sec do
      bashStats_recordDamage(3532)
      lost("Health lost: " .. each .. " (fire).")           -- modelled on vampire_death_2026-12-03.txt:25
      if extra then lost(extra) end
      clock = clock + 1
      ataxia_hiddenHpTick()
    end
  end

  it("a hit out of combat is not counted: damage per COMBAT second", function()
    fresh()
    ataxia_hiddenHpTick()
    lost("Health lost: 5000 (fire).")                       -- no hit of ours yet
    combat(30, 300)
    local rate, src = ataxia_hiddenHpRate(MAX)
    expect(src).toBe("measured")
    expect(math.floor(rate + 0.5)).toBe(300)
  end)

  it("a raw row is not a denizen's hit", function()
    fresh()
    ataxia_hiddenHpTick()
    combat(30, 300, "Health lost: 1000 (raw).")             -- modelled on the same row
    expect(math.floor(ataxia_hiddenHpRate(MAX) + 0.5)).toBe(300)
  end)

  it("19 s of measured combat is too little: the default stands", function()
    fresh()
    ataxia_hiddenHpTick()
    combat(19, 300)
    local _, src = ataxia_hiddenHpRate(MAX)
    expect(src).toBe("default 4.5%/s")
  end)
end)

describe("hidden health: the guards of the estimate", function()
  it("a reading 61 s old is not the start under Bravado: the maximum is", function()
    fresh()
    reading(9000)
    ataxia_hiddenHpTick()
    clock = clock + 61
    bravado()
    expect(ataxia_hiddenHp()).toBe(15159)
  end)

  it("one step adds at most 5 s of combat (a missed prompt does not jump the estimate)", function()
    fresh()
    bravado()
    ataxia_hiddenHpTick()
    clock = clock + 30
    bashStats_recordDamage(3532)
    expect(ataxia_hiddenHp()).toBe(11748)                   -- 15159 - 5 x 682.2
  end)

  it("a band echo at each 25% crossing, none inside a band", function()
    fresh()
    bravado()
    -- Every band echo, up or down: a call inside the same band says nothing.
    local ANY = "HEALTH HIDDEN<NavajoWhite> (Bravado): estimate "
    for _ = 1, 3 do fire(T_INFERNO, L_INFERNO); clock = clock + 5 end
    expect(echoCount(ANY)).toBe(0)                          -- 12203, 80%: still the top band
    fire(T_INFERNO, L_INFERNO); clock = clock + 5
    expect(echoCount("HEALTH HIDDEN<NavajoWhite> (Bravado): estimate down to 11217/15159 (")).toBe(1) -- 74% to the float
    fire(T_INFERNO, L_INFERNO)
    expect(echoCount(ANY)).toBe(1)                          -- 10231, 67%: the same band, no second echo
  end)

  it("the Hot Springs heal under hidden health: not due with no hit for 31 s", function()
    fresh()
    magiHotSprings = true
    ataxiaTemp.hotSpringsHealAt = clock - 40
    bravado()
    bashStats_recordDamage(3532)
    clock = clock + 31
    local due, why = ataxiaBasher_magiHotSpringsHeal()
    expect(due).toBeFalse()
    expect(why).toBe("health 100% is above 75%")
  end)
end)

-- The consumers that act on the estimate: a trusted 900 (5% of 15159), then Bravado (the prompt reads 100).
describe("hidden health: the consumers act on the estimate", function()
  it("the wand of reflection (basher/001 assembleAttack) fires at the estimate's 5%", function()
    fresh()
    reading(900)
    ataxia_hiddenHpTick()
    bravado()
    ataxiaBasher.wandReflection = true
    ataxiaBasher_assembleAttack()
    ataxiaBasher.wandReflection = nil
    expect(count("cq all;point wand at me")).toBe(1)
  end)

  it("the phial tree (mnemosyne/004 _phialTreeTick) is spent at the estimate's 5%, not banked", function()
    fresh()
    reading(900)
    ataxia_hiddenHpTick()
    bravado()
    ataxia.afflictions.slickness = true
    ataxiaTemp.phialLockAt = clock
    M._phialTreeTick()
    expect(count("touch tree")).toBe(1)
  end)
end)

-- THE SWEEP'S 90% HOLDS (mnemosyne/008, 017) while health is hidden (2026-12-04 review). Out of combat
-- the estimate rises only on a heal line, and the sip floor holds it at 80: they waited without end.
describe("hidden health: the sweep's holds", function()
  local DEATHMARKED = "Defeating a denizen has a high chance to summon an elite Quisalis assassin to slay you."
  -- kb/raw/live/2026-11-23_mnemosyne-affix-library.txt (as test_affix_registry.lua reads it)

  it("the Last Word hold: while the sip floor proves 80, the 90 bar is met at 80", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    mnemLastWord = true
    sipLine80()
    expect(M._lastWordHold()).toBeTrue()                    -- 26%, no floor yet
    expect(type(ataxiaTemp.mnemHiddenWait)).toBe("table")  -- the wait is a session belief ...
    expect(M.explore._hiddenWait).toBeNil()                 -- ... never on the saved ataxia.mnemosyne
    expect(M._hpHoldBar()).toBe(90)                         -- the echo's bar: nothing proven yet
    sipBalance()
    clock = clock + 3.5
    expect(M._hpHoldBar()).toBe(80)                         -- the echo says what the hold waits for
    expect(M._lastWordHold()).toBeFalse()                   -- 80, proven
  end)

  it("nothing proves the bar: the hold lets go after 20 s with no rise, says why, and keeps the room released", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    mnemLastWord, mnemHaemophiliac = true, true
    ataxia.vitals.bleed = 0
    expect(M._lastWordHold()).toBeTrue()
    clock = clock + 10
    expect(M._lastWordHold()).toBeTrue()
    fire(T_POTASH, L_POTASH)                                -- a rise: the clock starts again
    expect(M._lastWordHold()).toBeTrue()                    -- the next 1.5 s check sees it
    clock = clock + 15
    expect(M._lastWordHold()).toBeTrue()
    clock = clock + 5.1
    expect(M._lastWordHold()).toBeFalse()
    expect(echoCount("Hidden health<reset> -- health is hidden (Bravado): no line raised the estimate (34%) toward 90% in 20s"
      .. " (the sip line is not known this session (CURING STATUS asked, no answer read)); moving on.")).toBe(1)
    expect(M._haemoHold()).toBeFalse()                      -- released for the room
    ataxia.vitals.bleed = 900
    expect(M._haemoHold()).toBeTrue()                       -- the bleed clause is not health
    ataxia.vitals.bleed = 0
    M.map.current = 201                                     -- the next room: a new wait
    expect(M._lastWordHold()).toBeTrue()
  end)

  it("the spawn hold (017) reads the estimate and shares the bound", function()
    fresh()
    ataxiaTemp.mnemAffixes = { Deathmarked = DEATHMARKED }
    reading(900)
    ataxia_hiddenHpTick()
    bravado()
    local hold, name = M._spawnHold()
    expect(hold).toBeTrue()
    expect(name).toBe("Deathmarked")
    clock = clock + 20.1
    expect((M._spawnHold())).toBeFalse()
  end)

  it("while health is visible the hold has no bound: the prompt shows every heal", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    mnemLastWord = true
    expect(M._lastWordHold()).toBeTrue()
    clock = clock + 60
    expect(M._lastWordHold()).toBeTrue()
  end)
end)

-- THE MONK TRANSMUTE (basher/002): no transmute while health is hidden. The amount came from the
-- estimate and from a mana reading that is the fake full one, and no line shows the heal.
describe("hidden health: the Monk transmute", function()
  local function monk()
    target = "manticore"
    ataxia.vitals.form, ataxia.vitals.kata, ataxia.vitals.stance, ataxia.vitals.rage = "Willow", 0, false, 100
    ataxia.settings.crushbash = false
    ataxia.settings.sipping = { transmuteat = 50, transmuteto = 70, manause = 30 }
    ataxiaBasher.shielded, ataxiaBasher.rageraze = false, false
    ataxiaBasher.battlerage = { Monk = { small = "sbp manticore", large = "tnk manticore",
                                         raze = "spk manticore", special = "mind scramble manticore" } }
    ataxia.vitals.sipbal = false
  end
  local function round()
    local realBrage, realWhy = ataxiaBasher_assembleBattlerage, ataxiaWhy
    local skips = {}
    ataxiaBasher_assembleBattlerage = function() return "BRAGE" end
    ataxiaWhy = setmetatable({ live = function() return true end,
      skip = function(name, fmt, ...) skips[#skips + 1] = name .. ": " .. string.format(fmt, ...) end },
      { __index = function() return function() end end })
    local okR, cmd = pcall(ataxiaBasher_monkBashing2)
    ataxiaBasher_assembleBattlerage, ataxiaWhy = realBrage, realWhy
    target = nil
    if not okR then error(cmd, 0) end
    return cmd, skips
  end

  it("health visible at 26% off sip balance: it transmutes (the control)", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    monk()
    local cmd = round()
    expect(has(cmd, "transmute 6612")).toBeTrue()
  end)

  it("health hidden (Bravado), the estimate at 26%: no transmute, and the reason", function()
    fresh()
    reading(4000)
    ataxia_hiddenHpTick()
    bravado()
    monk()
    local cmd, skips = round()
    expect(has(cmd, "transmute")).toBeFalse()
    local found = false
    for _, s in ipairs(skips) do
      if s == "transmute: health is hidden (Bravado): mana reads full and no line shows the heal" then found = true end
    end
    expect(found).toBeTrue()
  end)
end)

-- THE BLEED HOLD (2026-12-11, mnemosyne/008 M._bleedHold): the maintainer's wade (ripple 40, Bravado,
-- Haemophiliac, prompt `[ bld(2711) rec ]`, health shown as 100%): "We are in a wade with Bravado,
-- recklessness, bleeding for 1000's and we are moving to fight? ... clot to 0 bleeding first before
-- moving". The bar is 30, not 0: SSC clots only above `curing clotat 30` (ataxia/003_Install_System.lua:32).
describe("bleeding: clot before going back in or moving on (2026-12-11)", function()
  local function bleeding(n)
    ataxia.vitals.bleed = n
  end
  local function reset()
    fresh()
    ataxiaTemp.mnemBleedWait = nil
    bleeding(0)
    S.state, S.mode, S.fwdShort, S._hitRun, S.recoverTarget = "idle", "funnel", "e", nil, nil
  end
  local function done()
    bleeding(nil)
    ataxiaTemp.mnemBleedWait = nil
    mnemHaemophiliac = false
  end

  it("S._mayReturn: bleeding 2711 at full (hidden) health is false; bleeding 20 is true", function()
    reset()
    bravado()
    ataxia.afflictions.recklessness = nil -- the shown prompt is full; a held recklessness would block the return by itself
    bleeding(2711)
    expect(S._mayReturn()).toBeFalse()
    ataxiaTemp.mnemBleedWait = nil
    bleeding(20)
    expect(S._mayReturn()).toBeTrue()
    done()
  end)

  it("the trickle re-entry with bleeding 2711 recovers here; with bleeding 20 it re-enters", function()
    reset()
    bravado()
    ataxia.afflictions.recklessness = nil -- the shown prompt is full; a held recklessness would block the return by itself
    local realGo = S._tacticalGo
    local went = {}
    S._tacticalGo = function(dir, why) went[#went + 1] = tostring(dir) .. "|" .. tostring(why) end
    local okR, errR = pcall(function()
      bleeding(2711)
      S._beginReenter()
      expect(S.state).toBe("recovering")
      expect(#went).toBe(0)
      expect(echoCount("bleeding 2711")).toBe(1)
      expect(echoCount("NOT going back in")).toBe(1)
      S.state = "idle"
      ataxiaTemp.mnemBleedWait = nil
      bleeding(20)
      S._beginReenter()
      expect(S.state).toBe("reenter")
      expect(went[1]).toBe("e|trickle over (peak followers: 0) -- re-entering")
    end)
    S._tacticalGo = realGo
    done()
    if not okR then error(errR, 0) end
  end)

  it("M._bleedHold: holds at 500, releases once after 20 s with a BLEED STALLED echo, resets below 30", function()
    reset()
    bleeding(500)
    local hold, b, why = M._bleedHold()
    expect(hold).toBeTrue()
    expect(b).toBe(500)
    expect(why).toBe("clotting")
    clock = clock + 19
    expect((M._bleedHold())).toBeTrue()
    expect(echoCount("BLEED STALLED")).toBe(0)
    clock = clock + 1
    hold, b, why = M._bleedHold()
    expect(hold).toBeFalse()
    expect(why).toBe("stalled")
    expect(echoCount("BLEED STALLED")).toBe(1)
    clock = clock + 30
    hold, _, why = M._bleedHold()
    expect(hold).toBeFalse()
    expect(why).toBe("stalled")
    expect(echoCount("BLEED STALLED")).toBe(1)
    bleeding(29)
    hold, _, why = M._bleedHold()
    expect(hold).toBeFalse()
    expect(why).toBe("clotted")
    expect(ataxiaTemp.mnemBleedWait).toBeNil()
    bleeding(500)
    hold, _, why = M._bleedHold()
    expect(hold).toBeTrue()
    expect(why).toBe("clotting")
    done()
  end)

  it("M._bleedHold: a falling bleed is progress and postpones the stall", function()
    reset()
    bleeding(500)
    expect((M._bleedHold())).toBeTrue()
    clock = clock + 15
    bleeding(400)
    expect((M._bleedHold())).toBeTrue()
    clock = clock + 15
    expect((M._bleedHold())).toBeTrue()
    clock = clock + 5
    expect((M._bleedHold())).toBeFalse()
    done()
  end)

  it("M._engageHold names \"bleed\" with bleeding 500 and no Haemophiliac", function()
    reset()
    mnemHaemophiliac = nil
    bleeding(500)
    local kind, why = M._engageHold()
    expect(kind).toBe("bleed")
    expect(has(why, "bleeding 500")).toBeTrue()
    done()
  end)

  it("Haemophiliac with a stalled bleed: M._haemoHold no longer holds on the bleed alone", function()
    reset()
    mnemHaemophiliac = true
    bleeding(500)
    expect(M._haemoHold()).toBeTrue()
    clock = clock + 20
    expect(M._haemoHold()).toBeFalse()
    done()
  end)

  -- REVIEW 2026-12-11 (Gemini, confirmed at the lines): the stall watch outlived the wait it timed, so
  -- an old watch released a new bleed at once. Each point below starts the wait again.
  local RESETS = {
    { "a fight in the room (M._fightResetsWaits)", function() M._fightResetsWaits() end },
    { "a new ripple (M.onRippleReset)", function() M.onRippleReset() end },
    -- 002 and 007 (the reporter, the local history) are not loaded here, so the rest of each run hook
    -- stops on a missing function; the bleed reset sits above that point (004), and that is what is tested.
    { "a run start (M.onRunStart)", function() pcall(M.onRunStart) end },
    { "a run end (M.onRunEnd)", function() pcall(M.onRunEnd) end },
    { "a death with the explorer off (M.exploreOnDeath)", function()
      M.explore.on = false
      M.exploreOnDeath("a frost elemental")
      M.explore.on = true
    end },
    { "the explorer stopped (M._exploreStop)", function()
      M._exploreStop("a test")
      M.explore.on = true
    end },
    { "a reload of 008", function() load(SCR .. "mnemosyne/008_Explorer.lua") end },
    -- Second review 2026-12-11: a watch from a manual fight (explorer off) reached a new sweep.
    { "the explorer started (M.exploreOn)", function()
      M.explore.on = false
      local MAP = ataxia.mnemosyne.map
      local inMnem = MAP.inMnem
      MAP.inMnem = function() return true end -- the test world is not in the tower; canStart asks the map
      local ok, err = pcall(M.exploreOn)
      MAP.inMnem = inMnem
      M.explore.on = true
      assert(ok, err)
    end },
  }
  for _, r in ipairs(RESETS) do
    it("a watch from before " .. r[1] .. " does not release a new bleed at once", function()
      reset()
      bleeding(500)
      expect((M._bleedHold())).toBeTrue() -- the old wait starts its watch
      r[2]()
      clock = clock + 30                  -- older than BLEED_STALL (20)
      bleeding(2711)
      local hold, b, why = M._bleedHold()
      expect(hold).toBeTrue()
      expect(b).toBe(2711)
      expect(why).toBe("clotting")
      done()
    end)
  end

  it("a fight in the funnel room starts the wait again (S.onTick, state funnel)", function()
    reset()
    bleeding(500)
    expect((M._bleedHold())).toBeTrue()
    S.state, S.funnelRoom, S.swarmRoom, S.funnelAt = "funnel", 200, 100, clock
    ataxia.denizensHere = { ["9001"] = "a dream horror" }
    local okF, errF = pcall(S.onTick)
    ataxia.denizensHere = {}
    S.reset("a test")
    expect(okF).toBeTrue()
    if not okF then print(errF) end
    expect(ataxiaTemp.mnemBleedWait).toBeNil()
    done()
  end)

  -- AN ESCAPE NEVER WAITS ON A BLEED (review 2026-12-11, finding 3): the U-turn rule reads the
  -- bleed-free gate. The room we fled is east (100); bleeding 2711 at full health.
  it("S._retreatBlock: the U-turn escape is not blocked at bleeding 2711, and starts no bleed watch", function()
    reset()
    local LONG = { e = "east", w = "west", n = "north", s = "south" }
    M.map.rooms[200] = { visited = true, exits = { east = 100 } }
    M.map.normDir = function(d) return LONG[d] or d end
    S._fled, S.retreatSpentAt, S.pursuedAt = { room = 100, at = clock }, nil, nil
    local okU, errU = pcall(function()
      bleeding(2711)
      expect(S._isUTurn("e")).toBeTrue()
      expect(S._fitToEscape()).toBeTrue()
      expect(S._retreatBlock("e")).toBeNil()
      expect(ataxiaTemp.mnemBleedWait).toBeNil()
      expect(S._mayReturn()).toBeFalse() -- going BACK IN still waits for the bleed
      reading(math.floor(MAX * 0.6))   -- 60%: the U-turn rule itself still holds
      expect(S._retreatBlock("e")).toBe("the only way out is back into the room we just fled (going back needs 85% and cured)")
    end)
    M.map.rooms[200], M.map.normDir = nil, nil
    S._fled = nil
    done()
    if not okU then error(errU, 0) end
  end)

  it("mid-fight: the shield-safe stand's gate reads no bleed and starts no watch", function()
    reset()
    bleeding(2711)
    local ready, gate = ataxiaBasher_shieldSafeRecovered()
    expect(ready).toBeTrue()
    expect(gate).toBe("85% and cured")
    expect(ataxiaTemp.mnemBleedWait).toBeNil()
    done()
  end)

  it("S._recoverHealed: bleeding 2711 at full health is not healed; bleeding 20 is", function()
    reset()
    S.recoverTarget = 85
    bleeding(2711)
    expect(S._recoverHealed()).toBeFalse()
    bleeding(20)
    expect(S._recoverHealed()).toBeTrue()
    done()
  end)

  it("S._recoverWatch: afflictions not clearing do not end the recovery while the bleed holds", function()
    reset()
    local realLock, realOut = S._lockGoBack, S._outGoBack
    S._lockGoBack, S._outGoBack = function() return false end, function() return false end
    local function recovery()
      S.state, S.recoverGround, S.recoverStarted, S.recoverTarget = "recovering", true, clock, 85
      S._rp, S._diagAt = nil, nil
      ataxia.afflictions = { weariness = true }
      S._recoverWatch(S._cfg()) -- the watch is born
      clock = clock + 9
      S._diagAt = clock - 2      -- a fresh, settled DIAGNOSE after the last progress
    end
    local okW, errW = pcall(function()
      bleeding(2711)
      recovery()
      S._recoverWatch(S._cfg())
      expect(S.state).toBe("recovering")
      bleeding(20)
      recovery()
      S._recoverWatch(S._cfg())
      expect(S.state).toBe("idle")
      expect(echoCount("afflictions not clearing")).toBe(1)
    end)
    S._lockGoBack, S._outGoBack = realLock, realOut
    ataxia.afflictions = {}
    S.state = "idle"
    done()
    if not okW then error(errW, 0) end
  end)

  it("S._hitRunReady: bleeding 2711 next door is final, with its reason", function()
    reset()
    S._hitRun = { landedAt = clock }
    bleeding(2711)
    local ok2, why, final = S._hitRunReady()
    expect(ok2).toBeFalse()
    expect(why).toBe("clot the bleed first (bleeding 2711)")
    expect(final).toBeTrue()
    S._hitRun = nil
    done()
  end)

  it("the swarm's stall line is the swarm's, not the brazier's", function()
    reset()
    M.explore.on = false
    bleeding(500)
    expect(S._mayReturn()).toBeFalse()
    clock = clock + 20
    expect(S._mayReturn()).toBeTrue()
    M.explore.on = true
    expect(echoCount("[swarm]")).toBe(1)
    expect(echoCount("BLEED STALLED")).toBe(1)
    expect(echoCount("[brazier]")).toBe(0)
    done()
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
table.contains = realContains
if not ok then error(err) end
