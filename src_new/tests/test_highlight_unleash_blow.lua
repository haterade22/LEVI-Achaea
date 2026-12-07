--- test_highlight_unleash_blow.lua -- our "unleash a <word> blow" swing is highlighted as LANDED
--- (highlighting/077). The maintainer, 2026-12-07: "Highlight as our attack so it can be quickly seen".
--- The line is verbatim: kb/raw/live/2026-12-07_unleash_blow_line.txt. trigger_lib runs the real pattern.

local L = dofile("src_new/tests/trigger_lib.lua")
local TRIG = "src_new/triggers/levi_ataxia/for_levi/leviticus/highlighting/077_Unleash_Blow.lua"
local LINE = "Drawing back Apocalypse, a blackrock sword of black-hued steel, you unleash a flesh-mincing blow at a burly Ioje guard."

local SAVED = {}
for _, f in ipairs({ "selectString", "setBold", "fg", "deselect", "resetFormat", "line" }) do SAVED[f] = { v = _G[f] } end
local calls = {}
selectString = function(s) calls[#calls + 1] = "select" end
setBold = function(b) calls[#calls + 1] = "bold " .. tostring(b) end
fg = function(c) calls[#calls + 1] = "fg " .. c end
deselect = function() end
resetFormat = function() end

local function hits(row)
  for _, p in ipairs(L.patterns(TRIG)) do
    if L.matches(p.pat, p.type, row) then return true end
  end
  return false
end

describe("the unleash blow highlight", function()
  it("matches our swing and paints it LANDED: chartreuse, bold", function()
    expect(hits(LINE)).toBeTrue()
    expect(hits(L.wrap(LINE, 120)[1])).toBeTrue() -- the first row of a wrapped line
    calls = {}
    line = LINE
    dofile(TRIG)
    line = nil
    expect(table.concat(calls, ", ")).toBe("select, bold true, fg chartreuse")
  end)

  it("is also read by 337_Our_Attacks, which counts it and deletes it in autobash", function()
    local hit = false
    for _, p in ipairs(L.patterns("src_new/triggers/levi_ataxia/for_levi/leviticus/337_Our_Attacks.lua")) do
      if p.type == 1 and L.matches(p.pat, p.type, LINE) then hit = true end
    end
    expect(hit).toBeTrue()
  end)

  it("does not match another person's swing (modelled on the line above)", function()
    expect(hits("Drawing back Apocalypse, a blackrock sword of black-hued steel, Bob unleashes a flesh-mincing blow at you.")).toBeFalse()
  end)
end)

for f, s in pairs(SAVED) do _G[f] = s.v end
