-- test_ripple_button_cache.lua -- the ripple map's ESCAPE and HIT AND RUN buttons are redrawn only
-- when their shown state changes (mnemosyne/006 MAP.refreshButtons). The prompt path
-- (gmcp.Char.Vitals -> MAP.refreshMarks) reaches it about 2.3 times a second; it drew both labels
-- (a style sheet and a text each) every time.
--
-- REAL code: mnemosyne/006 (loaded over the mocks), with fake labels that count each draw.
-- One shared Lua state: every global this file replaces is restored at the end.

require("mock_mudlet")

local before = {}
for k, v in pairs(_G) do before[k] = v end

local SRC = "src_new/scripts/levi_ataxia/levi/ataxia/mnemosyne/006_Ripple_Map_Window.lua"

ataxia = ataxia or {}
ataxia.mnemosyne = { _cfg = function() return {} end, echo = function() end }
ataxiaTemp = {}
ataxiaBasher = { inMnemosyne = true }
registerAnonymousEventHandler = function() return 1 end
killAnonymousEventHandler = function() end

local okLoad, errLoad = pcall(dofile, SRC)
local MAP = ataxia.mnemosyne.map

local draws = 0
local function label()
  local l = {}
  function l:setStyleSheet(s) self.style = s; draws = draws + 1 end
  function l:echo(t) self.text = t; draws = draws + 1 end
  return l
end

local ok, err = pcall(function()
if not okLoad then error("006 failed to load: " .. tostring(errLoad), 0) end

describe("the ripple map buttons: redrawn only when the shown state changes", function()
  local function setup()
    ataxiaTemp = {}
    ataxia.mnemosyne.swarm = nil
    ataxiagui = { rippleMap = { escape = label(), hitrun = label() } }
    draws = 0
  end

  it("the first refresh draws both labels; the same state again draws nothing", function()
    setup()
    MAP.refreshButtons()
    expect(draws).toBe(4)
    expect(ataxiagui.rippleMap.escape.text).toBe("ESCAPE")
    expect(ataxiagui.rippleMap.hitrun.text).toBe("HIT AND RUN")
    MAP.refreshButtons()
    MAP.refreshButtons()
    expect(draws).toBe(4)
  end)

  it("a state change draws again, once, and the new text and colour are on the label", function()
    setup()
    MAP.refreshButtons()
    local plain = ataxiagui.rippleMap.escape.style
    ataxiaTemp.mnemOut = { stage = "leaving" }
    MAP.refreshButtons()
    expect(draws).toBe(8)
    expect(ataxiagui.rippleMap.escape.text).toBe("ESCAPE: LEAVING")
    expect(ataxiagui.rippleMap.escape.style ~= plain).toBeTrue()
    MAP.refreshButtons()
    expect(draws).toBe(8)
    ataxiaTemp.mnemOut = { stage = "out" }
    MAP.refreshButtons()
    expect(draws).toBe(12)
    expect(ataxiagui.rippleMap.escape.text).toBe("ESCAPE: HEALING")
    ataxiaTemp.mnemOut = nil
    MAP.refreshButtons()
    expect(draws).toBe(16)
    expect(ataxiagui.rippleMap.escape.text).toBe("ESCAPE")
  end)

  it("a draw that failed is tried again at the next prompt", function()
    setup()
    local G = ataxiagui.rippleMap
    local real = G.hitrun.echo
    G.hitrun.echo = function() error("label gone") end
    MAP.refreshButtons()
    expect(G.shown).toBeNil()
    G.hitrun.echo = real
    draws = 0
    MAP.refreshButtons()
    expect(draws).toBe(4)
  end)

  it("a rebuilt window (a new GUI table) starts with no cache", function()
    setup()
    MAP.refreshButtons()
    ataxiagui.rippleMap = { escape = label(), hitrun = label() }
    draws = 0
    MAP.refreshButtons()
    expect(draws).toBe(4)
  end)
end)

end)
if not ok then
  it("ripple button cache suite loads", function() error(err, 0) end)
end

for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
