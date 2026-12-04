-- test_ui_bashlog.lua -- the Bash Log tags (stage 2 of docs/plans/ui-look-migration.md, section 11 of the UI style manual).
-- The real 007 colour table, the real 047 style module and the real genRunning inline script of _groups.yaml
-- (cut out of the YAML and unescaped here) run. The moved call sites run their real trigger files up to the
-- echo. Every global this file changes is restored at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local MISC = "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/"
local TRG = "src_new/triggers/levi_ataxia/for_levi/leviticus/"
local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end

local function genRunningSource()
  local y = read("src_new/scripts/_groups.yaml")
  local head = "- name: genRunning\n        script: \""
  local from = select(2, y:find(head, 1, true))
  assert(from, "genRunning not found")
  local to = y:find("\"\n        directory: levi_ataxia/levi/ataxia/genrunning", from, true)
  assert(to, "genRunning end not found")
  local raw = y:sub(from + 1, to - 1)
  raw = raw:gsub("\\\r?\n%s*\\ ", " "):gsub("\\\r?\n%s*", "")
  return (raw:gsub("\\(.)", function(c)
    if c == "n" then return "\n" elseif c == "t" then return "\t" end
    return c
  end))
end

local out, deleted
local function setup(style)
  out = {}; deleted = 0
  color_table = nil
  ataxiagui = nil
  dofile(MISC .. "007_Custom_Colour_Table.lua")
  dofile(MISC .. "047_Style.lua")
  if style == false then ataxiagui.style = nil end
  zgui = {}
  ataxia = {usegui = false}
  ataxiaBasher = {manual = true}
  cecho = function(win, text) out[#out + 1] = {win = win, text = text} end
  deleteFull = function() deleted = deleted + 1 end
  local chunk = assert((loadstring or load)(genRunningSource()))
  chunk()
end

local function runTrigger(path, stubs)
  local src = read(path)
  local chunk = assert((loadstring or load)(src:match("%]%]%-%-\r?\n(.*)$")))
  local saved = {}
  for k, v in pairs(stubs) do saved[k] = _G[k]; _G[k] = v end
  local ok, err = pcall(chunk)
  for k in pairs(stubs) do _G[k] = saved[k] end
  return ok, err
end

local ok, err = pcall(function()

describe("the tag decides the colour", function()
  it("each family has its colour, and the message is NavajoWhite", function()
    setup()
    local cases = {
      {"ATK", "chartreuse"}, {"PEW", "chartreuse"}, {"DEN", "indian_red"}, {"TGT", "white"},
      {"CURE", "medium_sea_green"}, {"SIP", "medium_sea_green"}, {"MOSS", "medium_sea_green"}, {"HERB", "medium_sea_green"},
      {"BRG", "DodgerBlue"}, {"CAPE", "DodgerBlue"}, {"$$$$", "white"}, {"HAR", "white"}, {"MIN", "white"},
      {"ANT", "white"}, {"FISH", "white"}, {"BAL", "grey"}, {"HELL", "grey"},
    }
    for _, c in ipairs(cases) do
      out = {}
      bashConsoleEchom(c[1], "msg", "red", "a_darkred")
      expect(#out).toBe(1)
      expect(out[1].win).toBe("bashDisplay")
      expect(out[1].text).toBe("\n<" .. c[2] .. ">" .. string.format("%-4s", c[1]) .. "| <NavajoWhite>msg")
    end
  end)

  it("the old type names map to the tags, and the caller's colours are ignored", function()
    setup()
    local map = {attack = "ATK", denizen = "DEN", curing = "CURE", battlerage = "BRG", fishing = "FISH",
      hellforge = "HELL", target = "TGT", gold = "$$$$", cape = "CAPE", balance = "BAL"}
    for old, tag in pairs(map) do
      out = {}
      bashConsoleEcho(old, "m")
      local colour = ataxiagui.style.BASHTAG[tag]
      expect(out[1].text).toBe("\n<" .. colour .. ">" .. string.format("%-4s", tag) .. "| <NavajoWhite>m")
    end
    out = {}
    bashConsoleEchom("HAR", "m", "orange", "orange")
    expect(out[1].text:find("orange", 1, true)).toBe(nil)
  end)

  it("a tag that is not in the table goes out grey under its first four letters, with no error", function()
    setup()
    bashConsoleEcho("zork", "m")
    expect(out[1].text).toBe("\n<grey>ZORK| <NavajoWhite>m")
    bashConsoleEchom("zorkology", "m", "orange", "orange")
    expect(out[2].text).toBe("\n<grey>ZORK| <NavajoWhite>m")
    bashConsoleEcho(nil, "m")
    expect(out[3].text).toBe("\n<grey>BASH| <NavajoWhite>m")
  end)

  it("a detail is grey with its number white", function()
    setup()
    bashConsoleLine("BAL", "Got equilibrium!", "2.31s")
    expect(out[1].text).toBe("\n<grey>BAL | <NavajoWhite>Got equilibrium! <grey>(<white>2.31s<grey>)")
  end)

  it("with no style module the line still prints, tag grey", function()
    setup(false)
    local r = bashConsoleEcho("attack", "m")
    expect(r).toBe(true)
    expect(out[1].text).toBe("\n<grey>ATK | <NavajoWhite>m")
  end)

  it("every colour it prints is in our colour table", function()
    setup()
    for tag in pairs(ataxiagui.style.BASHTAG) do
      out = {}
      bashConsoleEcho(tag, "m")
      for name in out[1].text:gmatch("<([%w_]+)>") do
        expect(color_table[name] ~= nil).toBe(true)
      end
    end
  end)
end)

describe("L1: an extracted mineral is a MIN line, not a HERB (a cure) line", function()
  it("Extracted Here prints the tag MIN in the gain colour, white", function()
    setup()
    local ok2, e2 = runTrigger(TRG .. "extraction/005_Extracted_Here.lua", {
      autoExtracting = true, ataxiaExtraction = { Tarnath = "gold ore" },
      gmcp = { Room = { Info = { area = "Tarnath" } } }, ataxiaHarvester_harvested = function() end })
    expect(ok2).toBe(true)
    expect(out[1].text).toBe("\n<white>MIN | <NavajoWhite>Extracted gold ore.")
  end)
end)

describe("what the window still does", function()
  it("deleteFull runs when not manual, and not when manual", function()
    setup()
    ataxiaBasher.manual = false
    bashConsoleEcho("ATK", "m"); bashConsoleEchom("HAR", "m")
    expect(deleted).toBe(2)
    ataxiaBasher.manual = true
    bashConsoleEcho("ATK", "m")
    expect(deleted).toBe(2)
  end)

  it("the old ataxiagui console path (ataxia.usegui) keeps the font size 7", function()
    setup()
    local fs, shown = {}, {}
    ataxiagui.bashConsole = {setFontSize = function(_, n) fs[#fs + 1] = n end, cecho = function(_, t) shown[#shown + 1] = t end}
    ataxia.usegui = true
    expect(bashConsoleEcho("DEN", "m")).toBe(true)
    expect(#out).toBe(0)
    expect(fs[1]).toBe(7)
    expect(shown[1]).toBe("\n<indian_red>DEN | <NavajoWhite>m")
  end)

  it("a missing console is a reason, not an error", function()
    setup()
    ataxia.usegui = true
    local r, why = bashConsoleLine("DEN", "m")
    expect(r).toBe(false)
    expect(why).toBe("no bash console is built")
  end)
end)

describe("the moved call sites run their real trigger", function()
  local function tagOf(file, stubs, matches)
    setup()
    local seen
    local s = {
      bashConsoleEcho = function(t) seen = seen or t; error("STOP") end,
      matches = matches or {"x", "a mob"}, target = 1, secondTarget = "a mob",
      ataxiaBasher = {enabled = true, manual = true, targetList = {}}, ataxiaTemp = {}, ataxia = {},
      bashStats = {mobhits = 0, blockedhits = 0, slain = 0}, ataxiaWades = false,
      ataxia_paused = function() return true end, gotUnknownAff = function() end,
      ataxiaBasher_areaKey = function() return "k" end, tempTimer = function() return 1 end,
      ataxiaBasher_dsResolveNameToId = function() return 5 end, ataxiaBasher_dsClearAff = function() end,
      mnemHammerAnvil = false,
    }
    for k, v in pairs(stubs or {}) do s[k] = v end
    s.ataxiaBasher.targetList.k = {"a mob"}
    runTrigger(TRG .. file, s)
    return seen
  end

  it("TGT: the target's state", function()
    expect(tagOf("336_Mob_Shielded.lua")).toBe("target")
    expect(tagOf("340_Slain.lua")).toBe("target")
    expect(tagOf("denizen_attacks_misc_lines/001_Defending.lua")).toBe("target")
    expect(tagOf("denizen_attacks_misc_lines/003_Target_Not_Here.lua")).toBe("target")
    expect(tagOf("denizen_attacks_misc_lines/012_Denizen_Charm_Ended.lua")).toBe("target")
  end)

  it("$$$$: the gold", function()
    expect(tagOf("clean-up/004_Gold_Dropped.lua")).toBe("gold")
    expect(tagOf("clean-up/014_Prosperian_Attractor_Gold.lua")).toBe("gold")
  end)

  it("DEN stays for a hit on us, an affliction and a blocked hit", function()
    expect(tagOf("denizen_attacks_misc_lines/007_Denizen_Attack_Find.lua")).toBe("denizen")
    expect(tagOf("denizen_attacks_misc_lines/008_Shield_Blocked!.lua")).toBe("denizen")
    expect(tagOf("715_Got_Unknown_Aff.lua")).toBe("denizen")
  end)

  it("the real pipeline: a slain line is white TGT, a gold line is white $$$$, a hit is indian_red DEN", function()
    setup()
    bashConsoleEcho("target", "7 slain!")
    bashConsoleEcho("gold", "Yoinked their gold!")
    bashConsoleEcho("denizen", "Denizen attacked us!")
    expect(out[1].text).toBe("\n<white>TGT | <NavajoWhite>7 slain!")
    expect(out[2].text).toBe("\n<white>$$$$| <NavajoWhite>Yoinked their gold!")
    expect(out[3].text).toBe("\n<indian_red>DEN | <NavajoWhite>Denizen attacked us!")
  end)

  it("the Echom callers pass no colour and the gold pickup uses the 4-character tag", function()
    local seen
    setup()
    bashConsoleEchom = function(t, m, a, b) seen = {t, a, b} end
    runTrigger(TRG .. "anti-theft_gold/002_Gold_Picked_Up.lua", {matches = {"x", "5"}, target = 1,
      ataxiaBasher = {enabled = true, manual = true}, ataxiaTemp = {}, ataxia = {}})
    expect(seen[1]).toBe("$$$$")
    expect(seen[2]).toBe(nil)
  end)
end)

describe("the direct Bash Log lines go through bashConsoleLine", function()
  local function run(file, stubs)
    setup()
    local s = {
      matches = {"We hit", "x"}, target = 1, secondTarget = "a mob", bashAttackSub = false, bashElixirSub = false,
      bashMossSub = false, bashBalSub = false, autoHarvesting = false,
      ataxiaBasher = {enabled = true, manual = true}, ataxiaTemp = {mobhealth = 1}, ataxia = {usegui = false, vitals = {}},
      gmcp = {IRE = {Target = {Info = {hpperc = "45"}}}, Room = {Info = {area = "a"}}},
      tempTimer = function() return 1 end, ataxia_paused = function() return true end,
      harvest_in_room = {"harvest moss"}, ataxiaExtraction = {}, ataxiaHarvester_manual_harvesting = true,
      send = function() end, table = table, zgui = {}, bashStats = {attacks = 0},
    }
    for k, v in pairs(stubs or {}) do s[k] = v end
    local ok, err = runTrigger(TRG .. file, s)
    return ok, err
  end

  it("ATK: chartreuse tag, NavajoWhite message, the hp number white (was red, NavajoWhite, green and tomato)", function()
    for _, f in ipairs({"337_Our_Attacks.lua", "338_Our_Attacks_2.lua", "339_Shaman_Attacks.lua"}) do
      run(f)
      expect(out[1] and out[1].text).toBe("\n<chartreuse>ATK | <NavajoWhite>We smacked 1! <grey>(<white>45<grey>)")
    end
  end)

  it("ATK: no hp detail when the mob health is 0 or unknown", function()
    run("337_Our_Attacks.lua", {ataxiaTemp = {mobhealth = 0}})
    expect(out[1].text).toBe("\n<chartreuse>ATK | <NavajoWhite>We smacked 1!")
  end)

  it("SIP, MOSS and BAL: the family colour (was purple, DarkGreen and yellow)", function()
    local cases = {
      {"balances/002_Sip_Used.lua", "\n<medium_sea_green>SIP | <NavajoWhite>Used sip balance!"},
      {"balances/003_Sip_Gained.lua", "\n<medium_sea_green>SIP | <NavajoWhite>Gained sip balance!"},
      {"balances/004_Potash_Moss_Used.lua", "\n<medium_sea_green>MOSS| <NavajoWhite>Used moss balance!"},
      {"balances/005_Potash_Moss_Gained.lua", "\n<medium_sea_green>MOSS| <NavajoWhite>Got moss balance!"},
      {"balances/008_Voice_Balance.lua", "\n<grey>BAL | <NavajoWhite>Got voice balance!"},
    }
    for _, c in ipairs(cases) do
      run(c[1])
      expect(out[1] and out[1].text).toBe(c[2])
    end
  end)

  it("the harvest suffix is the backspace on the same line, in the body colour", function()
    setup()
    local ok = bashConsoleAppend(string.char(8))
    expect(ok).toBe(true)
    expect(out[1].text).toBe(" <NavajoWhite>" .. string.char(8))
  end)
end)

end)

for k in pairs(_G) do if before[k] == nil then _G[k] = nil end end
for k, v in pairs(before) do _G[k] = v end
if not ok then error(err, 0) end
