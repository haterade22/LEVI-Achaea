--- test_mnem_ldeck.lua -- Mnemosyne legend deck auto-draw (basher/010, v4.7.165)
-- The rules under test (user spec): Maran at 20% hp, Seasone (FOR ELIXIR) at 35%,
-- Morimbuul while bound, Matic at 3+ denizens, and Covenant/Xylthus only when we can
-- afford the battlerage that cashes in the affliction they plant.
--
-- The economics matter as much as the conditions: these cards hold 2-3 charges and
-- regenerate one per HOUR, so the charge gate, the per-card interval, the one-card-
-- per-round cap and the in-flight replay (which stops the 0.3s addclearfull rebuild
-- loop from stamping a draw away unsent) are all first-class assertions here.

require("mock_mudlet")

target = 7
secondTarget = "a lean dirangi"
ataxia = {
  settings = { separator = ";" },
  vitals = { rage = 0, hpp = 100 },
  afflictions = {},
  mnemosyne = { run = {} },
}
ataxiaBasher = { inMnemosyne = true }
ataxiaTemp = {}
gmcp = {
  Room = { Info = { area = "", num = 5 } },
  Char = { Status = { class = "Runewarden" } },
}
function ataxiaEcho() end
function ataxiaBasher_rageAfford(rage, cost)
  return (tonumber(rage) or 0) >= (cost + (tonumber(ataxiaBasher.rageFloor) or 0))
end
local denizenAffs = {}
function ataxiaBasher_dsHasAff(_, aff) return denizenAffs[aff] == true end
local setAffs = {}
-- FILE-SCOPE STUB OF A SHARED GLOBAL -- restored at the bottom of this file (v4.7.268). Left
-- unrestored it replaced the REAL denizen-model setter for every test file loaded after this one,
-- so their dsSetAff calls wrote into `setAffs` here and the model they were testing stayed empty.
local _realDsSetAff = ataxiaBasher_dsSetAff
function ataxiaBasher_dsSetAff(_, aff) setAffs[aff] = true end
function ataxiaBasher_dsAlert() end

local denizens = 0
ataxia.mnemosyne._denizenCount = function() return denizens end

-- A minimal ldm stand-in. `deck` is the source of truth (the rejection path zeroes
-- it, exactly as the real "lacks the power" trigger does).
ldm = {
  deck = {},
  getCharges = function(key) return (ldm.deck[key] and ldm.deck[key].charges) or 0 end,
  save = function() end,
}
local function setCharges(t)
  ldm.deck = {}
  for k, v in pairs(t) do ldm.deck[k] = { charges = v, max_charges = v } end
end

local _epoch = getEpoch
local clock = 900000
getEpoch = function() return clock end

local ok = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/basher/010_Mnemosyne_Legend_Deck.lua")
if not ok then error("Failed to load the Mnemosyne legend deck file") end

local function reset()
  ataxiaBasher.inMnemosyne = true
  ataxiaBasher.rageFloor = nil
  ataxiaBasher.mnemLdeck.enabled = true
  ataxiaBasher.mnemLdeck.maranAt, ataxiaBasher.mnemLdeck.seasoneAt = 20, 35
  ataxiaBasher.mnemLdeck.maticAt = 3
  ataxia.vitals.rage, ataxia.vitals.hpp = 0, 100
  ataxia.afflictions = {}
  ataxia.mnemosyne.run = {}
  gmcp.Char.Status.class = "Runewarden"
  gmcp.Room.Info.num = 5
  target, secondTarget = 7, "a lean dirangi"
  denizens = 0
  denizenAffs = {}
  setAffs = {}
  ataxiaTemp = {}
  setCharges({ Maran = 2, Seasone = 3, Morimbuul = 3, Matic = 3, Covenant = 3, Xylthus = 3 })
  clock = clock + 1000 -- well past every interval
end

local function pick()
  local key = ataxiaBasher_mnemLdeckPick()
  return key
end

describe("threshold cards -- maran / seasone / morimbuul", function()
  it("draws nothing at full health in an empty room", function()
    reset()
    expect(pick()).toBe(nil)
  end)

  it("SEASONE at 35% and MARAN at 20% -- maran outranks it when both apply", function()
    reset(); ataxia.vitals.hpp = 36
    expect(pick()).toBe(nil)
    reset(); ataxia.vitals.hpp = 35
    expect(pick()).toBe("Seasone")
    reset(); ataxia.vitals.hpp = 20
    expect(pick()).toBe("Maran") -- the barrier is the more urgent of the two
  end)

  it("draws the ELIXIR half of Seasone, not the room-poison half", function()
    reset(); ataxia.vitals.hpp = 30
    local _, cmd = ataxiaBasher_mnemLdeckPick()
    expect(cmd).toBe("ldeck draw seasone elixir")
  end)

  it("treats an hpp of 0 as blackout/unknown, never as an emergency", function()
    reset(); ataxia.vitals.hpp = 0
    expect(pick()).toBe(nil)
  end)

  it("MORIMBUUL while bound, and it outranks even the barrier", function()
    reset(); ataxia.afflictions.webbed = true
    expect(pick()).toBe("Morimbuul")
    reset(); ataxia.afflictions.entangled = true; ataxia.vitals.hpp = 15
    expect(pick()).toBe("Morimbuul")
  end)
end)

describe("MATIC -- the guaranteed crit, on a crowd", function()
  it("needs the configured denizen count", function()
    reset(); denizens = 2
    expect(pick()).toBe(nil)
    denizens = 3
    expect(pick()).toBe("Matic")
  end)

  it("is once per ROOM even after its interval lapses", function()
    reset(); denizens = 3
    expect(pick()).toBe("Matic")
    expect(ataxiaBasher_mnemLdeck(";")).toBe("ldeck draw matic;")
    ataxiaBasher_mnemLdeckConfirm("Matic")
    clock = clock + 600
    expect(pick()).toBe(nil)     -- same room
    gmcp.Room.Info.num = 6
    expect(pick()).toBe("Matic") -- new room
  end)
end)

describe("COVENANT / XYLTHUS -- only with the rage to cash them in", function()
  it("XYLTHUS needs Etch's 25 rage as Runewarden (it plants stun)", function()
    reset(); ataxia.vitals.rage = 24
    expect(pick()).toBe(nil)
    ataxia.vitals.rage = 25
    expect(pick()).toBe("Xylthus")
  end)

  it("skips when the denizen ALREADY carries the affliction", function()
    reset(); ataxia.vitals.rage = 60; denizenAffs.stun = true
    expect(pick()).toBe(nil)
  end)

  it("respects the rage floor -- the surplus, not the raw rage, must cover it", function()
    reset(); ataxia.vitals.rage = 30; ataxiaBasher.rageFloor = 40
    expect(pick()).toBe(nil)
    ataxia.vitals.rage = 65
    expect(pick()).toBe("Xylthus")
  end)

  it("never spends Xylthus on a boss -- the card cannot bind one", function()
    reset(); ataxia.vitals.rage = 60
    ataxia.mnemosyne.run.boss = "Seasone the Industrious"
    secondTarget = "Seasone, the Industrious"
    expect(pick()).toBe(nil)
    secondTarget = "a lean dirangi" -- an ordinary mob on a boss ripple is fair game
    expect(pick()).toBe("Xylthus")
  end)

  it("card -> CONFIRMED -> battlerage: the stun lands on confirmation, not on send", function()
    reset(); ataxia.vitals.rage = 60
    expect(ataxiaBasher_mnemLdeck(";")).toBe("ldeck draw xylthus 7;")
    expect(setAffs.stun).toBe(nil)   -- Etch must NOT cash a phantom this round
    ataxiaBasher_mnemLdeckConfirm("Xylthus")
    expect(setAffs.stun).toBeTrue()  -- the draw landed: now it is real
  end)

  it("a REJECTED draw stamps nothing, zeroes the charges and drops the replay", function()
    reset(); ataxia.vitals.rage = 60
    ataxiaBasher_mnemLdeck(";")
    ataxiaBasher_mnemLdeckRejected("Xylthus")
    expect(setAffs.stun).toBe(nil)
    expect(ataxiaTemp.mnemLdeckPending).toBe(nil) -- no re-send into the same wall
    expect(ataxiaBasher_mnemLdeck(";")).toBe("")  -- charge gate now holds
  end)

  it("skips the card while its payoff battlerage is still on cooldown", function()
    reset(); ataxia.vitals.rage = 60
    ataxiaTemp.rwBrAt = { etch = clock }        -- Etch just fired, 23s to go
    expect(pick()).toBe(nil)
    ataxiaTemp.rwBrAt = { etch = clock - 25 }
    expect(pick()).toBe("Xylthus")
  end)

  it("COVENANT is drawn by a class that can spend recklessness, and not otherwise", function()
    reset(); ataxia.vitals.rage = 60; gmcp.Char.Status.class = "Blademaster"
    expect(pick()).toBe("Covenant") -- Headstrike, 25 rage
    reset(); ataxia.vitals.rage = 60; gmcp.Char.Status.class = "Magi"
    expect(pick()).toBe("Covenant") -- Firefall, 25 rage
    reset(); ataxia.vitals.rage = 100; gmcp.Char.Status.class = "Psion"
    expect(pick()).toBe(nil)        -- nothing in the Psion rotation reads it
  end)

  it("needs a numeric denizen target -- inert in PvP", function()
    reset(); ataxia.vitals.rage = 60; target = "Somebody"
    expect(pick()).toBe(nil)
  end)
end)

describe("economics -- charges, intervals, one card per round", function()
  it("never draws a card with no charges left", function()
    reset(); ataxia.vitals.hpp = 15; ldm.deck.Maran.charges = 0
    expect(pick()).toBe("Seasone") -- falls through to the next applicable card
    ldm.deck.Seasone.charges = 0
    expect(pick()).toBe(nil)
  end)

  it("honours the per-card interval once a draw is confirmed", function()
    reset(); ataxia.vitals.hpp = 15
    expect(ataxiaBasher_mnemLdeck(";")).toBe("ldeck draw maran;")
    ataxiaBasher_mnemLdeckConfirm("Maran")
    clock = clock + 10
    expect(pick()).toBe("Seasone") -- maran held; the 35% card is still live
    clock = clock + 60             -- 70s > the 65s barrier interval
    expect(pick()).toBe("Maran")
  end)

  it("draws at most ONE card per round", function()
    reset(); ataxia.vitals.hpp = 15; denizens = 4; ataxia.vitals.rage = 60
    local cmd = ataxiaBasher_mnemLdeck(";")
    expect(cmd).toBe("ldeck draw maran;")
    expect(select(2, cmd:gsub("ldeck draw", ""))).toBe(1)
  end)

  it("REPLAYS the pending pick across the addclearfull rebuild loop", function()
    reset(); ataxia.vitals.hpp = 15
    local first = ataxiaBasher_mnemLdeck(";")
    clock = clock + 1
    expect(ataxiaBasher_mnemLdeck(";")).toBe(first) -- verbatim, not stamped away
    expect(ataxiaTemp.mnemLdeckAt.Maran).toBe(nil)  -- nothing stamped until confirmed
  end)

  it("stops replaying once the window lapses, and stamps so it cannot loop", function()
    reset(); ataxia.vitals.hpp = 15; ldm.deck.Seasone.charges = 0
    expect(ataxiaBasher_mnemLdeck(";")).toBe("ldeck draw maran;")
    clock = clock + 5 -- past the 4s pending window, no confirmation ever came
    expect(ataxiaBasher_mnemLdeck(";")).toBe("")
    expect(ataxiaTemp.mnemLdeckAt.Maran).toBe(clock)
  end)

  it("hands the gated-round free-queue command out exactly ONCE per pick", function()
    reset(); ataxia.afflictions.webbed = true
    ataxiaBasher_mnemLdeck(";")
    expect(ataxiaBasher_mnemLdeckFree()).toBe("ldeck draw morimbuul")
    expect(ataxiaBasher_mnemLdeckFree()).toBe(nil) -- `queue add free` accumulates
  end)
end)

describe("gates", function()
  it("is inert outside Mnemosyne -- the tower is what this layer is for", function()
    reset(); ataxia.vitals.hpp = 10; ataxiaBasher.inMnemosyne = false
    expect(pick()).toBe(nil)
    expect(ataxiaBasher_mnemLdeck(";")).toBe("")
  end)

  it("is inert when switched off", function()
    reset(); ataxia.vitals.hpp = 10; ataxiaBasher.mnemLdeck.enabled = false
    expect(pick()).toBe(nil)
  end)

  it("reset() forgets the per-room and in-flight state but keeps the intervals", function()
    reset(); ataxia.vitals.hpp = 15
    ataxiaBasher_mnemLdeck(";")
    ataxiaBasher_mnemLdeckConfirm("Maran")
    ataxiaBasher_mnemLdeckReset()
    expect(ataxiaTemp.mnemLdeckPending).toBe(nil)
    expect(ataxiaTemp.mnemLdeckAt.Maran).toBe(clock) -- charges are global, not per ripple
  end)
end)


-- ---------------------------------------------------------------------------
-- v4.7.167 corrections, all driven by the live log of 2026-07-30.
-- ---------------------------------------------------------------------------
describe("v4.7.167 -- lapse is not confirmation, and dying mobs are not worth a card", function()
  it("a LAPSED draw stamps NOTHING -- it is not a confirmation", function()
    reset(); ataxia.vitals.rage = 60
    expect(ataxiaBasher_mnemLdeck(";")).toBe("ldeck draw xylthus 7;")
    clock = clock + 5                              -- past the 4s pending window
    expect(ataxiaBasher_mnemLdeck(";")).toBe("")   -- replay released
    expect(setAffs.stun).toBe(nil)                 -- and NO phantom stun for Etch to buy
    expect(ataxiaTemp.mnemLdeckAt.Xylthus).toBe(clock) -- interval still held
  end)

  it("skips the offensive cards on a mob that is about to die", function()
    reset(); ataxia.vitals.rage = 60
    gmcp.IRE = { Target = { Info = { hpperc = "8%" } } }
    expect(pick()).toBe(nil)
    gmcp.IRE.Target.Info.hpperc = "60%"
    expect(pick()).toBe("Xylthus")
  end)

  it("still draws the DEFENSIVE cards on a dying mob -- they protect US, not the kill", function()
    reset(); ataxia.vitals.hpp = 15
    gmcp.IRE = { Target = { Info = { hpperc = "3%" } } }
    expect(pick()).toBe("Maran")
  end)

  it("never blocks on a missing or unreadable target reading", function()
    reset(); ataxia.vitals.rage = 60
    gmcp.IRE = nil                     -- GMCP not delivered yet
    expect(pick()).toBe("Xylthus")
    gmcp.IRE = { Target = { Info = {} } }
    expect(pick()).toBe("Xylthus")
  end)
end)


describe("a malformed draw must not replay for the whole pending window", function()
  it("lapsing the pick releases the replay WITHOUT touching charges", function()
    reset(); ataxia.vitals.hpp = 30
    expect(ataxiaBasher_mnemLdeck(";")).toBe("ldeck draw seasone elixir;")
    -- What trigger 009 does on "You must draw that card for either ELIXIR or POISON."
    ataxiaBasher_mnemLdeckLapse(ataxiaTemp.mnemLdeckPending.key)
    expect(ataxiaTemp.mnemLdeckPending).toBe(nil)   -- not re-sent every rebuild
    expect(ldm.deck.Seasone.charges).toBe(3)        -- a refused draw spends nothing
    expect(ataxiaBasher_mnemLdeck(";")).toBe("")    -- interval holds it off
  end)
end)

-- A TARGETED REPLAY IS ONLY VALID FOR THE DENIZEN IT WAS DRAWN AT (v4.7.193). Covenant
-- and Xylthus bake the numeric id into `cmd` via the <t> substitution, and the pending
-- replay resends that string verbatim for up to 4s across the addclearfull rebuild loop.
-- The basher retargets the instant a denizen dies -- so a kill inside the window had us
-- redrawing an HOURLY-regenerating card at a mob that is no longer in the room. Found
-- alongside the Codex review; Codex did not flag it.
describe("in-flight replay is dropped when the target changes", function()
  it("replays verbatim while the target is unchanged", function()
    reset(); ataxia.vitals.rage = 60
    local first = ataxiaBasher_mnemLdeck(";")
    expect(first).toBe("ldeck draw xylthus 7;")
    expect(ataxiaBasher_mnemLdeck(";")).toBe(first) -- byte-stable across the rebuild
  end)

  it("drops the pick when the basher retargets mid-window", function()
    reset(); ataxia.vitals.rage = 60
    expect(ataxiaBasher_mnemLdeck(";")).toBe("ldeck draw xylthus 7;")
    target = 9 -- the mob died; the basher moved on
    local cmd = ataxiaBasher_mnemLdeck(";")
    expect(cmd:find("xylthus 7", 1, true)).toBe(nil) -- never redraw at the dead id
  end)

  it("holds the card's interval when it drops -- the first send may have landed", function()
    reset(); ataxia.vitals.rage = 60
    ataxiaBasher_mnemLdeck(";")
    target = 9
    ataxiaBasher_mnemLdeck(";")
    expect(ataxiaTemp.mnemLdeckAt.Xylthus).toBe(clock) -- Lapse held it, as on a timeout
  end)

  it("stamps NO affliction on the drop -- an unacknowledged draw is a phantom", function()
    reset(); ataxia.vitals.rage = 60
    ataxiaBasher_mnemLdeck(";")
    target = 9
    ataxiaBasher_mnemLdeck(";")
    expect(setAffs[7]).toBe(nil)
    expect(setAffs[9]).toBe(nil)
  end)

  -- The guard keys on `targeted` (the card TEMPLATE contained <t>), not on `target`.
  -- Every pending record carries `target` -- Confirm needs it to attribute stampAff --
  -- so keying on that would drop the untargeted cards too, whose commands hold no id
  -- that could have gone stale.
  it("leaves UNTARGETED cards alone -- they carry no id to go stale", function()
    reset(); ataxia.vitals.hpp = 30 -- Seasone (<=35, above Maran's 20); no <t> in its cmd
    local first = ataxiaBasher_mnemLdeck(";")
    expect(first).toBe("ldeck draw seasone elixir;")
    expect(ataxiaTemp.mnemLdeckPending.targeted).toBeFalse()
    target = 9
    expect(ataxiaBasher_mnemLdeck(";")).toBe(first) -- still replays
  end)

  it("marks the targeted cards as such", function()
    reset(); ataxia.vitals.rage = 60
    ataxiaBasher_mnemLdeck(";")
    expect(ataxiaTemp.mnemLdeckPending.targeted).toBeTrue()
  end)
end)

-- BRAVADO (v4.7.206): "unable to benefit from ... prismatic barriers". Maran IS a prismatic
-- barrier, and its charges regenerate ONE PER HOUR -- so drawing one under this affix spends
-- an hour of regeneration on literally nothing. The most wasteful draw the layer could make.
describe("Bravado kills the Maran draw", function()
  it("draws Maran normally at low hp", function()
    reset(); mnemBravado = false; ataxia.vitals.hpp = 15
    expect(pick()).toBe("Maran")
  end)

  -- At 15% hp BOTH Maran (<=20) and Seasone (<=35) qualify, so the right assertion is
  -- "not Maran" rather than "nothing": Seasone is an ELIXIR, not a barrier, and Bravado has
  -- no opinion about it. Asserting nil here was my sloppiness, not a bug.
  it("refuses Maran while the affix is up, and takes the elixir instead", function()
    reset(); mnemBravado = true; ataxia.vitals.hpp = 15
    expect(pick()).toBe("Seasone")
    mnemBravado = false
  end)

  it("refuses Maran even when it is the ONLY card that would qualify", function()
    reset(); mnemBravado = true; ataxia.vitals.hpp = 15
    setCharges({ Maran = 2 })   -- no Seasone/Morimbuul/etc to fall through to
    expect(pick()).toBe(nil)
    mnemBravado = false
  end)

  it("leaves the NON-barrier cards alone -- only prismatic is dead", function()
    reset(); mnemBravado = true; ataxia.vitals.hpp = 30 -- Seasone: an elixir, not a barrier
    expect(pick()).toBe("Seasone")
    mnemBravado = false
  end)
end)

-- RECKLESS RAGE (v4.7.635): the boon's text names "prismatic barriers", as Bravado does.
describe("Reckless Rage kills the Maran draw", function()
  it("refuses Maran while the boon is held, and takes the elixir instead", function()
    local saved = ataxiaBasher_recklessRage
    reset(); mnemBravado = false; ataxia.vitals.hpp = 15
    ataxiaBasher_recklessRage = function() return true end
    local ok, got = pcall(pick)
    ataxiaBasher_recklessRage = saved
    expect(ok).toBeTrue()
    expect(got).toBe("Seasone")
  end)
end)

-- Restore shared state for whoever runs after us (files share one Lua state).
getEpoch = _epoch
target, secondTarget = nil, nil
ldm = nil

-- Put the real denizen-model setter back for every suite that loads after this file.
ataxiaBasher_dsSetAff = _realDsSetAff
