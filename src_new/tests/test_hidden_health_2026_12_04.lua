-- test_hidden_health_2026_12_04.lua -- health hidden by recklessness (basher/018_Hidden_Health.lua)
--
-- The maintainer, 2026-12-04, after two deaths in ripple 45: "We are dying here because the wade
-- ongoing effect gives reckless and we need to be more conservative because we cannot see our health."
-- Bravado: "You are perpetually reckless and unable to benefit from shields, prismatic barriers, or
-- blood barriers." (kb/raw/live/2026-11-23_mnemosyne-affix-library.txt:10). Every game line below is
-- read from kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt (the line number is beside it), or from
-- the file named beside it.
--
-- REAL code: basher/001, 003 (bash stats), 016, 018, mnemosyne/009, and the real triggers 049 (the
-- inferno), 351 (Health lost), balances/002 (sip), balances/004 (potash), magi_offense_tracking/033
-- (the Hot Springs heal). One shared Lua state: every global is restored at the end.

local mock = require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local RAW = "kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt"
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local T_INFERNO = TRIG .. "mnemosyne/049_Ablaze_Burn.lua"
local T_LOST = TRIG .. "351_Health_Lost_By_Type.lua"
local T_SIP = TRIG .. "balances/002_Sip_Used.lua"
local T_POTASH = TRIG .. "balances/004_Potash_Moss_Used.lua"
local T_SPRINGS = TRIG .. "magi_offense_tracking/033_Hot_Springs_Heal.lua"

local L_INFERNO = "The roaring inferno engulfs you as you fight to find a way out."             -- raw 3664
local L_POTASH = "You feel your health and mana replenished."                                    -- raw 3405
local L_SPRINGS = "Warmth floods your veins, lifting the pain that plagues you in body and mind." -- raw 3402
local L_SIP = "The elixir heals and soothes you."             -- kb/raw/logs/ours/2026-11-03_081009_Froedine.log:3517
local L_FIRE = "Health lost: 1360 (fire)."                    -- kb/raw/live/vampire_death_2026-12-03.txt:25
local MAX = 15159                                             -- the reckless prompt, raw 3664: [15159] [100]

local clock = 90000
getEpoch = function() return clock end
local echoes, sent = {}, {}
function ataxiaEcho(m) echoes[#echoes + 1] = tostring(m) end
cecho = function() end
function get_Battlerage() end
function table.contains(t, v)
  if type(t) ~= "table" then return false end
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
send = function(c) sent[#sent + 1] = tostring(c) end
affed = function(a) return ataxia.afflictions[a] and true or false end
tempTimer = function() return 1 end
killTimer = function() end
ataxia_decision = function() end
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
}

local function load(path)
  local okL, errL = pcall(dofile, path)
  if not okL then error("failed to load " .. path .. ": " .. tostring(errL), 0) end
end
local SCR = "src_new/scripts/levi_ataxia/levi/ataxia/"
load(SCR .. "basher/001_Bashing_Functions.lua")
load(SCR .. "basher/003_Bash_Stats_Functions.lua")
load(SCR .. "basher/016_Numb_Debt.lua")
load(SCR .. "basher/018_Hidden_Health.lua")
load(SCR .. "mnemosyne/009_Swarm_Tactics.lua")
local S = ataxia.mnemosyne.swarm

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
local function lost(text)
  local n, t = text:match("^Health lost: (%d+) %(([^)]+)%)%.?$")
  assert(n, "not a Health lost line: " .. text)
  fire(T_LOST, text, { text, n, t })
end

-- GMCP as the reckless prompt shows it (raw 3664: [15159] [100]), or a real reading.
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
  mnemBravado = false
  magiHotSprings = nil
  ataxia.afflictions = {}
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
    fire(T_POTASH, "You eat a potash crystal.")  -- raw 3404: the eat line adds nothing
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
      bashStats_recordDamage(3532)               -- raw 3424: "Damage dealt: 3532 (cold)."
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
    expect(S._healBar(85)).toBe(85)                -- hidden, but no idle sip balance yet
    expect(S._mayReturn()).toBeFalse()
    fire("src_new/triggers/levi_ataxia/for_levi/leviticus/balances/003_Sip_Gained.lua",
      "You may drink another health or mana elixir.")
    clock = clock + 3.5
    expect(ataxia_hiddenHpp()).toBe(80)            -- the floor
    expect(S._healBar(85)).toBe(80)
    expect(S._healBar(95)).toBe(80)
    expect(S._healBar(70)).toBe(70)                -- a bar under the line stands
    S.recoverTarget = nil
    expect(S._mayReturn()).toBeTrue()              -- returnAt 85, proven 80
    expect(S._recoverHealed()).toBeTrue()          -- recoverAt 95, proven 80
    ataxia.retardation = true
    local back, healed = S._mayReturn(), S._recoverHealed()
    ataxia.retardation = nil
    expect(back).toBeFalse()                       -- 45 is too low to go back in on
    expect(healed).toBeFalse()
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
    expect(ataxia_hiddenHp()).toBe(4000)                    -- 26%
    fire("src_new/triggers/levi_ataxia/for_levi/leviticus/balances/003_Sip_Gained.lua",
      "You may drink another health or mana elixir.")      -- the trigger's own pattern (type 3)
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
    -- Retarded, the line we send is 45 (misc_scripts/004 setRetardationSip).
    ataxia.retardation = true
    fire("src_new/triggers/levi_ataxia/for_levi/leviticus/balances/003_Sip_Gained.lua",
      "You may drink another health or mana elixir.")
    clock = clock + 4
    expect(ataxia_hiddenHp()).toBe(6821)                    -- 45%
    ataxia.retardation = nil
    -- Curing off ("Curing disabled.", trigger 317): the server sips nothing, so an idle balance proves nothing.
    reading(4000); ataxia.afflictions = {}; mnemBravado = false
    ataxia_hiddenHpTick()
    bravado()
    ataxia.settings = ataxia.settings or {}
    local wasPaused = ataxia.settings.paused
    ataxia.settings.paused = true
    fire("src_new/triggers/levi_ataxia/for_levi/leviticus/balances/003_Sip_Gained.lua",
      "You may drink another health or mana elixir.")
    clock = clock + 4
    local est = ataxia_hiddenHp()
    ataxia.settings.paused = wasPaused
    expect(est).toBe(4000)
  end)
end)

end)

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err) end
