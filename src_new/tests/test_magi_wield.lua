-- test_magi_wield.lua -- the Magi wield rule (maintainer, 2026-11-30, verbatim): "For magi we should
-- always be wielding these two things / Wielded: Left hand: staff569815 a primordial staff / Right
-- hand: shield45368 a Shield of Absorption / For every attack too!"
-- Every Magi attack the code sends carries `wield left <staff>` and `wield right <shield>` before the
-- spell, inside the SAME queued line (never a separate send: the next `queue addclearfull` would
-- delete it). The syntax WIELD LEFT|RIGHT <item> is INFERRED (no help file is captured).
-- The REAL code runs: basher/001 (the Hot Springs cast), basher/002 (the ladder and the helper),
-- levi_scripts/mage/004 (the PvP round). One shared Lua state: every global is restored at the end.
ataxia_isMaintainer = function() return true end -- the maintainer's items (misc_scripts/038); the runner puts it back

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local WL, WR = "wield left staff569815;", "wield right shield45368;"
local SCR = "src_new/scripts/levi_ataxia/levi/"

local sent = {}
send = function(c) sent[#sent + 1] = c end
getEpoch = function() return 5000 end
whyDecide = function() end
target = "101"
gmcp = { Char = { Status = { class = "Magi" }, Vitals = { bal = "1", eq = "1", hp = 8000, maxhp = 20000 } } }
ataxia = { settings = { separator = ";", sipping = { manause = 30 } }, vitals = { mp = 10000, maxmp = 10000 },
           afflictions = {}, defences = {} }
ataxiaBasher = { shielded = false }
ataxiaTemp = {}
magi = nil
ataxia.mnemosyne = { _denizenCount = function() return 0 end }

local function load(p)
  local okL, errL = pcall(dofile, p)
  if not okL then error("failed to load " .. p .. ": " .. tostring(errL), 0) end
end
local loadErr
local okLoad, errLoad = pcall(function()
  load(SCR .. "ataxia/basher/001_Bashing_Functions.lua")
  load(SCR .. "ataxia/basher/002_Class_Bashing.lua")
end)
if not okLoad then loadErr = tostring(errLoad) end
ataxiaBasher_assembleBattlerage = function() return "BRAGE" end
ataxiaBasher_magiStormPrep = function() end
ataxiaBasher_magiShouldBloodboil = function() return false end
local keep = {}
local function stub(name, v) if keep[name] == nil then keep[name] = { _G[name] } end _G[name] = v end

local function has(s, part) return tostring(s):find(part, 1, true) ~= nil end
local function wieldFirst(cmd, spell)
  local a, b, c = cmd:find(WL, 1, true), cmd:find(WR, 1, true), cmd:find(spell, 1, true)
  return a ~= nil and b ~= nil and c ~= nil and a < b and b < c
end

local ok, err = pcall(function()
if loadErr then error(loadErr, 0) end

describe("the helper", function()
  it("is the two wields in order, with the defaults, and does not crash with magi nil", function()
    magi = nil
    expect(ataxiaBasher_magiWield(";")).toBe(WL .. WR)
  end)
  it("uses magi.staff and magi.shield when they are set", function()
    magi = { staff = "staff1", shield = "shield2" }
    expect(ataxiaBasher_magiWield(";")).toBe("wield left staff1;wield right shield2;")
    magi = nil
  end)
end)

describe("the basher's Magi round: every rung goes out wielding, before battlerage and the spell", function()
  it("the default hit", function()
    magi = nil
    local c = ataxiaBasher_magiBashing()
    expect(c).toBe(WL .. WR .. "BRAGE;staff cast horripilation at 101")
  end)
  it("erode (shield up), and its battlerage after it", function()
    ataxiaBasher.shielded = true
    local c = ataxiaBasher_magiBashing()
    ataxiaBasher.shielded = false
    expect(wieldFirst(c, "cast erode at 101")).toBe(true)
  end)
  it("bloodboil (the early return)", function()
    stub("ataxiaBasher_magiShouldBloodboil", function() return true, "heal", "test" end)
    local c = ataxiaBasher_magiBashing()
    _G.ataxiaBasher_magiShouldBloodboil = keep.ataxiaBasher_magiShouldBloodboil[1]
    expect(wieldFirst(c, "cast bloodboil")).toBe(true)
  end)
  it("the ids are the overrides when set", function()
    magi = { staff = "staffX", shield = "shieldY" }
    local c = ataxiaBasher_magiBashing()
    magi = nil
    expect(has(c, "wield left staffX;wield right shieldY;")).toBe(true)
  end)
  it("a battlerage-only round has no spell of its own: it still wields", function()
    stub("ataxiaBasher_magiMasterOfFour", function() return "x" end)
    local c = ataxiaBasher_magiBashing()
    _G.ataxiaBasher_magiMasterOfFour = keep.ataxiaBasher_magiMasterOfFour[1]
    expect(wieldFirst(c, "simultaneity")).toBe(true)
  end)
end)

describe("the Hot Springs eq cast: the wield is inside the same queued line", function()
  it("one send, wield then bloodboil", function()
    stub("ataxiaBasher_magiHotSpringsHeal", function() return true, "test" end)
    ataxiaTemp = {}
    sent = {}
    local cast = ataxiaBasher_magiHotSpringsCast("test")
    expect(cast).toBe(true)
    expect(#sent).toBe(1)
    expect(sent[1]).toBe("queue addclear eq " .. WL .. WR .. "cast bloodboil")
    _G.ataxiaBasher_magiHotSpringsHeal = keep.ataxiaBasher_magiHotSpringsHeal[1]
  end)
end)

describe("the PvP round (magi.offense.buildRound)", function()
  magi = { offense = { config = {}, state = {} } }
  local okP, errP = pcall(dofile, SCR .. "levi_scripts/mage/004_Magi_Offense.lua")
  it("loads", function() expect(okP).toBe(true) end)
  it("wields left and right, then the spell as the queue entry, then assess", function()
    magi.staff, magi.shield = nil, nil
    ataxia.settings.separator = "::"
    expect(magi.offense.buildRound("cast magma at 101")).toBe(
      "wield left staff569815::wield right shield45368::queue addclearfull freestand cast magma at 101::assess 101")
    ataxia.settings.separator = ";"
  end)
  it("uses the overrides", function()
    magi.staff, magi.shield = "sA", "shB"
    expect(has(magi.offense.buildRound("cast magma at 101"), "wield left sA;wield right shB;queue addclearfull freestand cast magma")).toBe(true)
    magi.staff, magi.shield = nil, nil
  end)
end)
end)

for k, v in pairs(keep) do _G[k] = v[1] end
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
