--- test_mnemosyne_stilled_time.lua -- `Stilled time remaining:  48 hours` (wade status row added
-- 2026-11-30; capture kb/raw/live/mnemosyne_wade_status_stilled_2026-11-30.txt).
-- Only "48 hours" is CAPTURED; the other duration forms are INFERRED (see M.onStilledTime).

require("mock_mudlet")

local _saved = {
  cecho = cecho, selectString = selectString, fg = fg, setBold = setBold, getEpoch = getEpoch,
  matches = matches, run = ataxia and ataxia.mnemosyne and ataxia.mnemosyne.run,
}

ataxia = ataxia or {}
ataxia.settings = ataxia.settings or {}
ataxia.settings.reporting = ataxia.settings.reporting or {}
yajl = yajl or { to_string = function() return "" end, to_value = function() return nil end }
postHTTP = postHTTP or function() end
getHTTP = getHTTP or function() end
local dofileOnce = function(f) dofile("src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/" .. f) end
for _, f in ipairs({ "001_HTTP_Client.lua", "002_Reporter_API.lua", "003_Commands.lua",
                     "004_Parsers.lua", "007_History.lua" }) do dofileOnce(f) end
local M = ataxia.mnemosyne

local out, NOW, selected = {}, 1000, {}
cecho = function(s) out[#out + 1] = s end
getEpoch = function() return NOW end
selectString = function(s) selected[#selected + 1] = s; return 1 end
fg = function() end
setBold = function() end

local function reset()
  out, selected = {}, {}
  M.run = M.run or {}
  M.run.stilled = nil
  M.run.lives, M.run.waveProgress = nil, nil
end

-- The real trigger: pattern from its yaml header, Lua-translated, body run with `matches` set.
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/mnemosyne/116_Stilled_Time.lua"
local function readFile(p) local f = assert(io.open(p, "rb")); local t = f:read("*a"); f:close(); return t end
local function fireTrigger(line)
  local src = readFile(TRIG)
  local pat = src:match("%- pattern: ([^\r\n]+)")
  local lp = pat:gsub("\\s", "%%s")          -- backslash-s -> %s ; ^ ( ) + . $ mean the same in Lua
  -- build matches like Mudlet: [1] whole line, [2] first capture
  local cap = line:match(lp)
  if not cap then return false end
  matches = { line, cap }
  local body = src:match("%]%]%-%-(.*)$")
  assert(loadstring(body))()
  return true
end

describe("stilled time remaining", function()
  it("the trigger pattern is the anchored row and matches the captured line", function()
    local src = readFile(TRIG)
    expect(src:find("^Stilled time remaining:\\s+(.+)$", 1, true) ~= nil).toBe(true)
    reset()
    local ok = fireTrigger("Stilled time remaining:       48 hours")
    expect(ok).toBe(true)
    expect(M.run.stilled.raw).toBe("48 hours")
    expect(M.run.stilled.secs).toBe(172800)
    expect(M.run.stilled.at).toBe(1000)
    expect(fireTrigger("Remaining lives:              3")).toBe(false)
  end)

  it("parses the captured and the inferred forms", function()
    local cases = {
      { "48 hours", 172800 },                 -- CAPTURED
      { "1 hour", 3600 },                      -- inferred
      { "30 minutes", 1800 },
      { "2 hours and 15 minutes", 8100 },
      { "2 hours, 15 minutes", 8100 },
      { "45 seconds", 45 },
      { "none", 0 },
      { "0", 0 },
    }
    for _, c in ipairs(cases) do
      expect(M._parseStilledTime(c[1])).toBe(c[2])
    end
    expect(M._parseStilledTime("a good while")).toBe(nil)
    expect(M._parseStilledTime("48 fortnights")).toBe(nil)
    expect(M._parseStilledTime("")).toBe(nil)
  end)

  it("echoes once per change, not on every wade status", function()
    reset()
    M.onStilledTime("48 hours", "Stilled time remaining:       48 hours")
    expect(#out).toBe(1)
    expect(out[1]:find("Stilled time: 48 h left", 1, true) ~= nil).toBe(true)
    M.onStilledTime("48 hours", "Stilled time remaining:       48 hours")
    expect(#out).toBe(1)
    M.onStilledTime("47 hours", "x")
    expect(#out).toBe(2)
    expect(out[2]:find("47 h left", 1, true) ~= nil).toBe(true)
  end)

  it("highlights the line every time it appears", function()
    reset()
    M.onStilledTime("48 hours", "Stilled time remaining:       48 hours")
    M.onStilledTime("48 hours", "Stilled time remaining:       48 hours")
    expect(#selected).toBe(2)
  end)

  it("an unparsed form is kept raw, echoed as is and labelled", function()
    reset()
    M.onStilledTime("a good while", "line")
    expect(M.run.stilled.raw).toBe("a good while")
    expect(M.run.stilled.secs).toBe(nil)
    expect(out[1]:find("a good while", 1, true) ~= nil).toBe(true)
    expect(out[1]:find("not parsed", 1, true) ~= nil).toBe(true)
  end)

  it("is cleared at a run boundary and kept across a ripple", function()
    reset()
    M.onStilledTime("48 hours")
    M.run.active = true
    M.onRipple(3)
    expect(M.run.stilled ~= nil).toBe(true)
    M._resetRun()
    expect(M.run.stilled).toBe(nil)
    M.onStilledTime("48 hours")
    expect(#out >= 1).toBe(true)  -- first read of the new run echoes again
  end)

  it("mnem status shows it beside the lives", function()
    reset()
    M.run.lives = 3
    M.onStilledTime("48 hours")
    out = {}
    M.status()
    local all = table.concat(out)
    expect(all:find("Stilled:", 1, true) ~= nil).toBe(true)
    expect(all:find("48 h left", 1, true) ~= nil).toBe(true)
    M.onStilledTime("a good while")
    out = {}
    M.status()
    expect(table.concat(out):find("not parsed", 1, true) ~= nil).toBe(true)
  end)
end)

cecho, selectString, fg, setBold, getEpoch, matches = _saved.cecho, _saved.selectString, _saved.fg,
  _saved.setBold, _saved.getEpoch, _saved.matches
