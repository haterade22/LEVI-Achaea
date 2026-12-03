--- test_monk_aliases.lua -- the Monk branch of the vv alias (153_Fourth_Attack_(All_Classes)), v4.7.419
-- Runs the alias's REAL body. On a Shikudo monk vv once called a function that only an old, switched-off
-- script had, so every press threw.
-- Every global this file replaces is restored at the end (one shared Lua state for all test files).

local before = {}
for k, v in pairs(_G) do before[k] = v end

local VV = "src_new/aliases/levi_ataxia/for_levi/levi_062424/153_Fourth_Attack_(All_Classes).lua"

local function slurp(path)
  local fh = assert(io.open(path, "r"))
  local s = fh:read("*a")
  fh:close()
  return s
end

-- The body below the YAML header, as Mudlet runs it (test_shikudo_offense.lua's idiom). Compiled
-- before any global is replaced, so a load failure cannot leave the shared state half-changed.
local vvBody = assert(slurp(VV):match("%]%]%-%-\r?\n(.*)$"), "no YAML header in " .. VV)
local vv = assert((loadstring or load)(vvBody, "=vv"))

local calls
local function spy(name)
  return function() calls[name] = (calls[name] or 0) + 1 end
end

-- A Monk. 004_ataxia_Vitals_Update resets ataxia.vitals.stance to false on every update, and only
-- its Stance branch sets it: a Shikudo's charstats carry a Form and no Stance, so it stays false; a
-- Tekura's Stance charstat sets it to the stance's name.
local function monk(stance)
  calls = {}
  gmcp = { Char = { Status = { class = "Monk" } } }
  ataxia = { vitals = { stance = stance } }
end

-- One press. A throw is reported as the error itself, which is what the user saw in Mudlet.
local function press()
  local ok, err = pcall(vv)
  if not ok then error("vv threw: " .. tostring(err), 2) end
end

describe("vv on a Shikudo monk (no stance)", function()
  it("runs the dispatch offense while there is no Telepathy variant, and does not throw", function()
    monk(false)
    -- No dispatchMind: vv must work before its Telepathy variant exists.
    shikudo = { dispatch = spy("dispatch") }
    press()
    expect(calls.dispatch).toBe(1)
  end)

  it("runs dispatchMind instead once it exists, and not the plain dispatch", function()
    monk(false)
    shikudo = { dispatch = spy("dispatch"), dispatchMind = spy("dispatchMind") }
    press()
    expect(calls.dispatchMind).toBe(1)
    expect(calls.dispatch).toBeNil()
  end)
end)

describe("vv on a Tekura monk (a stance)", function()
  it("is unchanged: TK6 with kai cripple, and no Shikudo offense", function()
    monk("Horse")
    tekura6 = { config = { kaiMode = "surge" }, dispatch = { run = spy("tk6") } }
    shikudo = { dispatch = spy("dispatch"), dispatchMind = spy("dispatchMind") }
    press()
    expect(calls.tk6).toBe(1)
    expect(tekura6.config.kaiMode).toBe("cripple")
    expect(calls.dispatch).toBeNil()
    expect(calls.dispatchMind).toBeNil()
  end)
end)

-- Restore the shared Lua state.
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do _G[k] = v end
