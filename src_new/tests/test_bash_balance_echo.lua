--- test_bash_balance_echo.lua -- the bash console shows the recovery time (v4.7.423)
--
-- User: "When bashing I cannot see my EQ recover (time)". The bash console's "Got equilibrium!" and
-- "Got limb balance!" lines carried no time, and the equilibrium line sat behind the 1s throttle
-- that dedupes the two limb-balance lines, so a balance line just before it swallowed it. The time
-- comes from the 014_Balance_Timers stopwatches, read before the recovery trigger stops them.

require("mock_mudlet")

-- Every global this file adds is removed again at the end (files share ONE Lua state).
local _before = {}
for k, v in pairs(_G) do _before[k] = v end

local _saved = {
  cecho = cecho, getStopWatchTime = getStopWatchTime, zgui = zgui, ataxiagui = ataxiagui,
  target = target, ataxiaBasher = ataxiaBasher, ataxia = ataxia, bashBalSub = bashBalSub,
  ataxia_gotbal = ataxia_gotbal, tempTimer = tempTimer, deleteFull = deleteFull,
  eqStarted = ataxiaEQStopwatchStarted, eqId = ataxiaEQStopwatch,
  balStarted = ataxiaBalStopwatchStarted, balId = ataxiaBalStopwatch,
}

local shown, watchTime = {}, 2.314
cecho = function(win, text) shown[#shown + 1] = { win = win, text = text } end
getStopWatchTime = function() return watchTime end
zgui = true
ataxia = { usegui = false }
ataxiaBasher = { manual = true }

-- The Bash Log line is drawn by bashConsoleLine in the genRunning inline script of _groups.yaml, with the tag colour
-- of the style module (v4.7.617, stage 2 of docs/plans/ui-look-migration.md): both are loaded for real.
local function _genRunningSource()
  local f = assert(io.open("src_new/scripts/_groups.yaml", "r")); local y = f:read("*a"); f:close()
  local from = select(2, y:find("- name: genRunning\n        script: \"", 1, true))
  local to = y:find("\"\n        directory: levi_ataxia/levi/ataxia/genrunning", from, true)
  local raw = y:sub(from + 1, to - 1):gsub("\\\r?\n%s*\\ ", " "):gsub("\\\r?\n%s*", "")
  return (raw:gsub("\\(.)", function(c) if c == "n" then return "\n" elseif c == "t" then return "\t" end return c end))
end
color_table = nil
ataxiagui = nil
dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/007_Custom_Colour_Table.lua")
dofile("src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/047_Style.lua")
assert((loadstring or load)(_genRunningSource()))()

dofile("src_new/scripts/levi_ataxia/levi/ataxia/014_Balance_Timers.lua")

local function reset()
  shown = {}
  ataxiaEQStopwatchStarted, ataxiaEQStopwatch = true, 7
  ataxiaBalStopwatchStarted, ataxiaBalStopwatch = true, 8
end

local function runTrigger(path, stubs)
  local fh = assert(io.open(path, "r"))
  local src = fh:read("*a"); fh:close()
  local chunk = assert((loadstring or load)(src:match("%]%]%-%-\r?\n(.*)$")))
  local saved = {}
  for k, v in pairs(stubs) do saved[k] = _G[k]; _G[k] = v end
  local ok, err = pcall(chunk)
  for k in pairs(stubs) do _G[k] = saved[k] end
  if not ok then error(err) end
end

describe("bash console recovery time", function()
  it("reads a running stopwatch without stopping it", function()
    reset()
    expect(ataxia_balWatchText("eq")).toBe("2.31s")
    expect(ataxia_balWatchText("bal")).toBe("2.31s")
  end)

  it("is empty when no stopwatch is running", function()
    reset(); ataxiaEQStopwatchStarted = false
    expect(ataxia_balWatchText("eq")).toBe("")
    reset(); ataxiaBalStopwatch = nil
    expect(ataxia_balWatchText("bal")).toBe("")
  end)

  it("puts the time on the console line, and leaves it off when there is none", function()
    reset()
    ataxia_bashBalEcho("Got equilibrium!", "eq")
    expect(shown[1].win).toBe("bashDisplay")
    expect(shown[1].text).toBe("\n<grey>BAL | <NavajoWhite>Got equilibrium! <grey>(<white>2.31s<grey>)")
    ataxiaEQStopwatchStarted = false
    ataxia_bashBalEcho("Got equilibrium!", "eq")
    expect(shown[2].text).toBe("\n<grey>BAL | <NavajoWhite>Got equilibrium!")
  end)

  it("the EQ trigger prints the time while bashing, even right after a balance line", function()
    reset()
    target = 1234
    ataxiaBasher = { enabled = true, manual = false }
    ataxia = { afflictions = {} }
    bashBalSub = 99 -- a limb-balance line printed less than 1s ago
    runTrigger("src_new/triggers/levi_ataxia/for_levi/leviticus/balances/007_EQ.lua", {
      deleteFull = function() end, ataxia_gotbal = function() end,
    })
    expect(#shown).toBe(1)
    expect(shown[1].text).toBe("\n<grey>BAL | <NavajoWhite>Got equilibrium! <grey>(<white>2.31s<grey>)")
  end)
end)

cecho, getStopWatchTime, zgui, ataxiagui = _saved.cecho, _saved.getStopWatchTime, _saved.zgui, _saved.ataxiagui
target, ataxiaBasher, ataxia, bashBalSub = _saved.target, _saved.ataxiaBasher, _saved.ataxia, _saved.bashBalSub
ataxiaEQStopwatchStarted, ataxiaEQStopwatch = _saved.eqStarted, _saved.eqId
ataxiaBalStopwatchStarted, ataxiaBalStopwatch = _saved.balStarted, _saved.balId
for k in pairs(_G) do if _before[k] == nil then _G[k] = nil end end
for k, v in pairs(_before) do _G[k] = v end
