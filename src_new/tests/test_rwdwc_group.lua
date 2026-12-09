-- Runewarden DWC group contract. Each case names the break-back it prevents.
-- These are offline command/trigger checks, not proof of game mechanics.
require("mock_mudlet")
local before = {}
for k, v in pairs(_G) do before[k] = v end
local oldContains = table.contains
local ok, err = pcall(function()
  local ROOT = "src_new/scripts/levi_ataxia/levi/"
  local FILE = ROOT .. "levi_scripts/dwc_runie/007_Runewarden_Dual_Cutting_Group.lua"
  local TL = dofile("src_new/tests/trigger_lib.lua")
  local sent, holds, picks, skips, affs, calls, frame
  local function read(path)
    local f = assert(io.open(path, "r")); local s = f:read("*a"); f:close(); return s
  end
  local ALIAS = "src_new/aliases/levi_ataxia/for_levi/levi_062424/154_Group_(All_Classes).lua"
  local function sr()
    local body = assert(read(ALIAS):match("%]%]%-%-\r?\n(.*)$"), "missing Mudlet alias header")
    assert(loadstring(body, "=" .. ALIAS))()
  end
  local function reset()
    sent, holds, picks, skips, affs, calls = {}, {}, {}, {}, {}, {}
    frame = {}
    target, tdeliverance = "Bob", nil
    ataxia = { settings = { separator = ";", weapons = { weapon1 = "scimitar11", weapon2 = "scimitar22" } },
      vitals = { knight = "Dual Cutting" }, playersHere = { "Bob", "Ada" }, afflictions = {} }
    ataxiaTemp, tAffs = {}, {}
    gmcp = { Char = { Status = { class = "Runewarden" }, Vitals = { bal = "1", eq = "1" } } }
    envenomList, envenomListTwo = { "old1" }, { "old2" }
    affConfigV3 = { enabled = true }
    haveAffV3 = function(a) calls[#calls + 1] = "v3:" .. a; return affs[a] == true end
    getLockingAffliction = function() error("core support must not enter the legacy class-lock tail") end
    runeGroupLock = nil
    dofile(ROOT .. "levi_scripts/dwc/003_Runewarden_Group_Lock.lua")
    dofile(ROOT .. "ataxia/misc_scripts/022_User_Config.lua")
    dofile(ROOT .. "ataxia/ataxia/001_Miscellaneous_Aff_Tracking_Methods.lua")
    send = function(s) sent[#sent + 1] = s end
    ataxiaEcho, leviEcho = function() end, function() end
    ataxia_pvpPress, ataxia_pvpEnd, ataxia_pvpRoute, ataxia_pvpRefuse = nil, nil, nil, nil
    combatQueue = function() calls[#calls + 1] = "combatQueue"; return "" end
    reboundHold = { gate = function(fn)
      expect(fn).toBe(rwdwcGroup_dispatch); calls[#calls + 1] = "rebound"; return false
    end }
    ataxia_proneShieldHolding = function() calls[#calls + 1] = "proneShield"; return false end
    ataxia_proneShieldHeldSay = function() end
    ataxiaWhy = {
      on = function() return true end, live = function() return true end, open = function() end,
      state = function() return { stack = { "pvp" }, frames = { pvp = frame } } end,
      hold = function(fmt, ...) holds[#holds + 1] = string.format(fmt, ...) end,
      skip = function(name, fmt, ...) skips[#skips + 1] = name .. ": " .. string.format(fmt, ...) end,
      pick = function(name, fmt, ...)
        frame.pick, frame.pickWhy = name, string.format(fmt, ...)
        picks[#picks + 1] = frame.pick .. ": " .. frame.pickWhy
      end,
    }
    table.contains = function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
  end
  -- Missing implementation is a test failure before the new file is written.
  local f = io.open(FILE, "r")
  if f then f:close(); dofile(FILE) end
  local function run()
    assert(type(rwdwcGroup_dispatch) == "function", "missing rwdwcGroup_dispatch")
    return rwdwcGroup_dispatch()
  end
  local function contains(s, part) expect(s:find(part, 1, true) ~= nil).toBeTrue() end
  local function core() affs.asthma, affs.slickness, affs.anorexia, affs.paralysis = true, true, true, true end
  local function main() return sent[#sent] end

  describe("rwdwc group: real sr alias", function()
    it("routes to the installed round; break-back: missing or misspelled alias branch", function()
      reset()
      local routes, presses, endings = {}, {}, {}
      ataxia_pvpPress = function(key) presses[#presses + 1] = key end
      ataxia_pvpEnd = function(key) endings[#endings + 1] = key end
      ataxia_pvpRoute = function(name, why) routes[#routes + 1] = { name, why } end
      sr()
      expect(#routes).toBe(1); expect(routes[1][1]).toBe("rwdwcGroup_dispatch")
      expect(routes[1][2]).toBe("damage with group-support venoms")
      expect(presses[1]).toBe("sr"); expect(endings[1]).toBe("sr")
      expect(main()).toBe("queue add free dsl Bob curare kalmia")
    end)
    it("refuses a missing dispatcher; break-back: alias errors or silently does nothing", function()
      reset()
      local dispatch = rwdwcGroup_dispatch
      local refused, echoed, routes = {}, {}, {}
      ataxia_pvpRefuse = function(text) refused[#refused + 1] = text end
      ataxiaEcho = function(text) echoed[#echoed + 1] = text end
      ataxia_pvpRoute = function(name) routes[#routes + 1] = name end
      rwdwcGroup_dispatch = nil
      local aliasOk, aliasErr = pcall(sr)
      rwdwcGroup_dispatch = dispatch
      assert(aliasOk, aliasErr)
      local reason = "sr: the Runewarden Dual Cutting group script (dwc_runie/007) is not loaded"
      expect(#refused).toBe(1); expect(refused[1]).toBe(reason)
      expect(#echoed).toBe(1); expect(echoed[1]).toBe(reason .. ".")
      expect(#routes).toBe(0); expect(#sent).toBe(0)
    end)
  end)

  describe("rwdwc group: guards", function()
    local cases = {
      { "class", function() gmcp.Char.Status.class = "Infernal" end, "class" },
      { "spec", function() ataxia.vitals.knight = "Dual Blunt" end, "Dual Cutting" },
      { "missing spec", function() ataxia.vitals = nil end, "Dual Cutting" },
      { "target", function() target = "" end, "target" },
      { "nil target", function() target = nil end, "target" },
      { "aeon", function() ataxia.afflictions.aeon = true end, "aeon" },
      { "balance", function() gmcp.Char.Vitals.bal = "0" end, "balance" },
      { "equilibrium", function() gmcp.Char.Vitals.eq = "0" end, "equilibrium" },
      { "absent", function() ataxia.playersHere = { "Ada" } end, "not in" },
      { "rebound", function() reboundHold.gate = function() return true end end, "rebound hold" },
      { "prone shield", function() ataxia_proneShieldHolding = function() return true end end, "prone-shield" },
    }
    for _, c in ipairs(cases) do
      it(c[1] .. " holds with a reason; break-back: a held round sends or overwrites venom tracking", function()
        reset(); c[2](); run()
        expect(#sent).toBe(0); expect(#holds).toBe(1); contains(holds[1], c[3])
        expect(envenomList[1]).toBe("old1"); expect(envenomListTwo[1]).toBe("old2")
        expect(table.contains(calls, "combatQueue")).toBeFalse()
      end)
    end
    it("ordered guards; break-back: a later guard runs before an earlier hold", function()
      reset(); gmcp.Char.Status.class = "Magi"; target = nil; ataxia.afflictions.aeon = true
      run(); contains(holds[1], "class")
      reset(); target = nil; ataxia.afflictions.aeon = true; run(); contains(holds[1], "target")
      reset(); ataxia.afflictions.aeon = true; gmcp.Char.Vitals.bal = "0"; run(); contains(holds[1], "aeon")
      reset(); gmcp.Char.Vitals.eq = "0"; ataxia.playersHere = {}; run(); contains(holds[1], "equilibrium")
      reset(); ataxia.playersHere = {}; run(); expect(#calls).toBe(0)
      reset(); reboundHold.gate = function() return true end; run(); expect(#calls).toBe(0)
      reset(); run(); expect(calls[1]).toBe("rebound"); expect(calls[2]).toBe("proneShield")
      expect(calls[3]).toBe("combatQueue")
    end)
    for _, change in ipairs({ "Deliverance", "target change" }) do
      it(change .. " after combatQueue; break-back: queued attack uses an unsafe target", function()
        reset()
        combatQueue = function()
          if change == "Deliverance" then tdeliverance = true else target = "Ada" end
          return "stand;"
        end
        run(); expect(#sent).toBe(0); expect(#holds).toBe(1)
        expect(envenomList[1]).toBe("old1")
      end)
    end
    it("missing helper holds; break-back: partial queue before a nil helper error", function()
      reset(); runeGroupLock = nil; run(); expect(#sent).toBe(0); contains(holds[1], "helper")
    end)
    for _, sep in ipairs({ ";", "::", "" }) do
      it("paralysis preserves combatQueue prefix with separator '" .. sep .. "'; break-back: attack clears a defensive queue", function()
        reset(); ataxia.afflictions.paralysis = true; ataxia.settings.separator = sep
        combatQueue = function() calls[#calls + 1] = "combatQueue"; return "stand" .. sep end
        -- The paralysis hold must precede helpers and venom selection.
        runeGroupLock = nil
        local echoed = {}
        leviEcho = function(_, text) echoed[#echoed + 1] = text end
        local result, reason = run()
        expect(result).toBeFalse(); contains(reason, "paralysed")
        expect(calls[3]).toBe("combatQueue")
        expect(#sent).toBe(1); expect(sent[1]).toBe("stand")
        expect(#holds).toBe(1); contains(holds[1], "paralysed")
        expect(#echoed).toBe(1); contains(echoed[1], "paralysed")
        expect(envenomList[1]).toBe("old1"); expect(envenomListTwo[1]).toBe("old2")
      end)
    end
    it("paralysis with no prefix holds; break-back: empty send or queued attack", function()
      reset(); ataxia.afflictions.paralysis = true
      run(); expect(table.contains(calls, "combatQueue")).toBeTrue()
      expect(#sent).toBe(0); contains(holds[1], "paralysed")
      expect(envenomList[1]).toBe("old1"); expect(envenomListTwo[1]).toBe("old2")
    end)
    it("reads paralysis after combatQueue; break-back: stale pre-call check allows an attack", function()
      reset()
      combatQueue = function() ataxia.afflictions.paralysis = true; return "stand;" end
      run(); expect(#sent).toBe(1); expect(sent[1]).toBe("stand"); contains(holds[1], "paralysed")
      expect(envenomList[1]).toBe("old1"); expect(envenomListTwo[1]).toBe("old2")
    end)
  end)

  describe("rwdwc group: rungs and support", function()
    it("shield before rebounding; break-back: DSL bounces off a shield", function()
      reset(); affs.shield, affs.rebounding = true, true; run()
      expect(main()).toBe("queue add free rsl Bob kalmia"); contains(picks[1], "rung 1 shield")
      expect(envenomList[1]).toBe("kalmia"); expect(#envenomListTwo).toBe(0)
    end)
    it("rebounding; break-back: DSL hits our own aura", function()
      reset(); affs.rebounding = true; run()
      expect(main()).toBe("queue add free rsl Bob kalmia"); contains(picks[1], "rung 2 rebounding")
    end)
    it("direct defence flags survive a missing V3 flag; break-back: known shield ignored", function()
      for _, a in ipairs({ "shield", "rebounding" }) do
        reset(); tAffs[a] = true; run(); expect(main()).toBe("queue add free rsl Bob kalmia")
      end
    end)
    local pairs = {
      { {}, "curare kalmia", "asthma" },
      { "asthma", "slike gecko", "slickness" },
      { { "asthma", "slickness" }, "slike gecko", "anorexia" },
      { { "asthma", "slickness", "anorexia" }, "curare kalmia", "paralysis" },
    }
    for _, row in ipairs(pairs) do
      it("support for " .. row[3] .. "; break-back: selector priority or V3 routing changes", function()
        reset()
        for _, a in ipairs(type(row[1]) == "table" and row[1] or { row[1] }) do affs[a] = true end
        tAffs.asthma, tAffs.slickness, tAffs.anorexia, tAffs.paralysis = true, true, true, true
        run(); expect(main()).toBe("queue add free dsl Bob " .. row[2])
        contains(picks[1], "rung 3 doubleslash"); contains(picks[1], row[3])
        contains(table.concat(calls, ","), "v3:")
      end)
    end
    it("core covered means damage reinforcement; break-back: legacy class-lock tail emits non-venom names", function()
      reset(); core(); run(); expect(main()).toBe("queue add free dsl Bob curare kalmia")
      contains(picks[1], "reinforce")
      reset(); core(); affs.shield = true; run(); expect(main()).toBe("queue add free rsl Bob kalmia")
    end)
    it("single-venom selector is reused; break-back: strip always applies asthma", function()
      reset(); affs.shield, affs.asthma = true, true; run()
      expect(main()).toBe("queue add free rsl Bob gecko")
    end)
    it("selection helpers are called, not copied; break-back: a solo selector fix never reaches group", function()
      reset(); runeGroupLock.selectVenoms = function() return "curare", "gecko" end
      run(); expect(main()).toBe("queue add free dsl Bob curare gecko")
      reset(); affs.shield = true; runeGroupLock.selectRSLVenom = function() return "curare" end
      run(); expect(main()).toBe("queue add free rsl Bob curare")
    end)
  end)

  describe("rwdwc group: queue, logs and tracking", function()
    it("one free queue, wield and wipe before attack; break-back: separator chain or extra clear loses entries", function()
      reset(); combatQueue = function() return "stand;g gold;" end; run()
      local expected = { "stand;g gold", "queue addclearfull free wield scimitar11 scimitar22",
        "queue add free wipe scimitar11", "queue add free wipe scimitar22", "queue add free dsl Bob curare kalmia" }
      expect(#sent).toBe(#expected)
      for i, s in ipairs(expected) do expect(sent[i]).toBe(s) end
      for i = 2, #sent do expect(sent[i]:find(";", 1, true)).toBeNil(); expect(sent[i]:find("::", 1, true)).toBeNil() end
      expect(envenomList[1]).toBe("curare"); expect(envenomListTwo[1]).toBe("kalmia")
    end)
    it("custom separator raw prefix; break-back: trailing separator changes queue shape", function()
      reset(); ataxia.settings.separator = "::"; combatQueue = function() return "stand::" end
      run(); expect(sent[1]).toBe("stand"); contains(sent[2], "queue addclearfull free ")
    end)
    it("separator in a weapon holds the whole round; break-back: configured text splits a queue entry", function()
      for _, bad in ipairs({ "scimitar;stand", "scimitar::stand", "scimitar\nstand" }) do
        reset(); ataxia.settings.weapons.weapon1 = bad; run()
        expect(#sent).toBe(0); contains(holds[1], "separator")
        expect(envenomList[1]).toBe("old1")
      end
    end)
    it("combatQueue log stays visible; break-back: parry replaces the offence decision", function()
      reset(); combatQueue = function() ataxiaWhy.pick("parry", "parry head"); return "parry head;" end
      run(); contains(frame.pick, "rung 3"); contains(table.concat(skips, " "), "TAKEN:")
    end)
    it("logging disabled still attacks; break-back: why logging becomes required for sends", function()
      reset(); ataxiaWhy = nil; run(); expect(main()).toBe("queue add free dsl Bob curare kalmia")
    end)
    it("new target uses a fresh V3 pick; break-back: old target venoms cached", function()
      reset(); run(); target = "Ada"; affs.asthma = true; sent = {}; run()
      expect(main()).toBe("queue add free dsl Ada slike gecko")
      expect(ataxia.rwdwcGroup).toBeNil()
    end)
    it("DSL landing consumes both lists; break-back: hit tracking receives stale venoms", function()
      reset(); run()
      ataxiaTemp.hitCount, ataxiaTemp.class = 0, "Runewarden"
      partyrelay, affs_to_colour = false, {}
      isTargeted = function(w) return w == target end
      erAff = function(a) affs[a] = nil end
      tarAffed = function(a) affs[a] = true end
      selectString, setBold, fg, deselect, resetFormat = function() end, function() end, function() end, function() end, function() end
      local path = "src_new/triggers/levi_ataxia/for_levi/leviticus/double_slash/008_Slash_nolimb.lua"
      -- Fixture uses the captured early phrase in kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:150.
      line = "You slash into Bob with Malice, a vicious multi-tonal scimitar."
      matches = assert(TL.captures(TL.patterns(path), line))
      dofile(path); dofile(path)
      expect(affs.paralysis).toBeTrue(); expect(affs.asthma).toBeTrue()
      expect(#envenomList).toBe(0); expect(#envenomListTwo).toBe(0)
    end)
    it("RSL landing consumes first list; break-back: putting its venom in list two drops the only hit", function()
      reset(); affs.shield = true; run()
      ataxiaTemp.hitCount, ataxiaTemp.class = 0, "Runewarden"
      partyrelay, affs_to_colour = false, {}
      isTargeted = function(w) return w == target end
      erAff = function(a) affs[a] = nil end
      tarAffed = function(a) affs[a] = true end
      selectString, setBold, fg, deselect, resetFormat = function() end, function() end, function() end, function() end, function() end
      -- Synthetic slash landing only; shield RSL jab: kb/raw/logs/ours/2026-10-27_135412_Tabethys.log:9395.
      line, matches = "You slash into Bob with a scimitar.", { "You slash into Bob with a scimitar.", "Bob" }
      dofile("src_new/triggers/levi_ataxia/for_levi/leviticus/double_slash/008_Slash_nolimb.lua")
      expect(affs.asthma).toBeTrue(); expect(#envenomList).toBe(0)
    end)
  end)

  describe("rwdwc group: dossier regression", function()
    it("records installed alias and captured game evidence; break-back: stale integration handoff", function()
      local doc = read(".claude/classes/runewarden.md")
      local group = assert(doc:match("## Group round %(`sr`%)\r?\n(.*)"))
      for _, stale in ipairs({ "PARTIAL", "not installed", "NOT RUN", "Alias branch to add", "handoff" }) do
        expect(group:find(stale, 1, true)).toBeNil()
      end
      expect(doc:find("its alias branch is not installed", 1, true)).toBeNil()
      contains(group, "154_Group_(All_Classes).lua:154")
      for _, lineNo in ipairs({ 2043, 9391, 8863 }) do
        contains(group, "2026-10-27_135412_Tabethys.log:" .. lineNo)
      end
      local loopLine = 0
      for sourceLine in read(FILE):gmatch("[^\n]*\n") do
        loopLine = loopLine + 1
        if sourceLine:find("for i, part in ipairs(r.parts) do", 1, true) then break end
      end
      contains(group, "then `queue add free` (`:" .. loopLine .. "-" .. (loopLine + 2) .. "`)")
    end)
  end)
end)
for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
table.contains = oldContains
if not ok then error("test_rwdwc_group.lua stopped early: " .. tostring(err)) end
