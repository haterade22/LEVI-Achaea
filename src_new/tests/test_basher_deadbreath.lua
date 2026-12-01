--- test_basher_deadbreath.lua -- BELCH as an AoE under the Dead Breath boon (v4.7.337)
--
-- The boon: "Your belch will now cause significant damage to all denizens in the location, but
-- drains 10% of your mana in the process."  The ability (ABADMIN 136): BELCH, works on the ROOM,
-- 4.00 seconds of EQUILIBRIUM, 200 mana.
--
-- The user's live log is what sets the bar -- one belch, three kills:
--   Damage dealt: 2121 (asphyxiation).  ... 15372 ... 18000
-- and their rule: "we can use belch on denizens 2 or more".

local mock = require("mock_mudlet")

ataxia = ataxia or {}
ataxia.settings = ataxia.settings or {}
ataxia.settings.separator = ";"
ataxia.vitals = ataxia.vitals or {}
ataxiaBasher = ataxiaBasher or {}
ataxiaTemp = ataxiaTemp or {}

local NOW = 5000
local realEpoch = getEpoch
getEpoch = function() return NOW end

local denizens = 2
ataxia.mnemosyne = ataxia.mnemosyne or {}
local realCount = ataxia.mnemosyne._denizenCount
ataxia.mnemosyne._denizenCount = function() return denizens end

local ok, err = pcall(dofile, "src_new/scripts/levi_ataxia/levi/ataxia/basher/014_Dead_Breath.lua")
if not ok then error("failed to load the dead breath module: " .. tostring(err)) end

local function reset()
  NOW = 5000
  denizens = 2
  mnemDeadBreath = true
  ataxiaBasher.enabled, ataxiaBasher.shielded = true, false
  ataxiaBasher.deadBreathManaFloor = nil
  ataxia.vitals.mp = 5000
  gmcp = { Char = { Vitals = { maxmp = 6000 } }, Room = { Info = { num = 1234 } } }
  ataxiaTemp.belchAt, ataxiaTemp.belchFouledRoom, ataxiaTemp.belchFouledAt = nil, nil, nil
  ataxiaTemp.belchPendingAt, ataxiaTemp.belchPendingRoom = nil, nil
end

describe("BELCH rides the round only when it pays", function()
  it("fires in a crowd, with the separator the round uses", function()
    reset()
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
  end)

  it("holds on a single denizen -- a ROOM attack earns its mana in a crowd", function()
    reset()
    denizens = 1
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")
    denizens = 2                                   -- the user's rule: two or more
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
  end)

  it("does nothing without the boon: a bare belch is not worth the equilibrium", function()
    reset()
    mnemDeadBreath = false
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")
  end)

  it("breaks the shield first, like every other rider", function()
    reset()
    ataxiaBasher.shielded = true
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")
  end)

  it("keeps a curing pool: 200 flat plus a tenth of maximum, and a floor under that", function()
    reset()
    ataxia.vitals.mp = 700           -- 200 + 600 drain = 800 > 700
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")
    ataxia.vitals.mp = 5000
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
    reset()
    ataxia.vitals.mp = 3600          -- affordable, but would land at 46% of the pool
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")
    ataxiaBasher.deadBreathManaFloor = 0             -- ...unless the floor is switched off
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
  end)

  -- v4.7.553: the belch is its own round, and every 0.3 s rebuild re-sends the round with
  -- `queue addclearfull`. So it REPLAYS until its line (or the 4 s hold), then waits out the
  -- ability's own cooldown. Before, it was stamped at the send and dropped from the next rebuild,
  -- which wiped a belch picked off balance before it ran.
  it("replays until its line lands, then waits out the ability's own cooldown", function()
    reset()
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;") -- the replay: not run yet
    ataxiaBasher_belchLanded(false)
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")       -- 4s of equilibrium
    NOW = NOW + 6
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
  end)

  it("the replay is bounded: no line in 4 s, and it stops", function()
    reset()
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
    NOW = NOW + 4
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")       -- the hold is over, the cooldown not
    NOW = NOW + 1
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;") -- a fresh try
  end)

  it("the replay ends on a move, on a foul refusal and when the crowd thins", function()
    reset()
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
    gmcp.Room.Info.num = 5678
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")       -- not here: we moved
    reset()
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
    ataxiaBasher_belchFouled()
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")
    reset()
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
    denizens = 1
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("")
  end)
end)

describe("the room's own air decides, not a timer", function()
  it("a fouled room refuses, and moving clears it", function()
    reset()
    ataxiaBasher_belchFouled()
    NOW = NOW + 6                                     -- past the ability cooldown...
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("") -- ...but this room is still foul
    gmcp.Room.Info.num = 5678                          -- a new room: clean air
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
  end)

  it("the gas thins eventually, even standing still", function()
    reset()
    ataxiaBasher_belchFouled()
    NOW = NOW + 20
    expect(ataxiaBasher_deadBreathBelch(";")).toBe("belch;")
  end)

  it("a landed belch clears the foul mark -- the cloud is ours again", function()
    reset()
    ataxiaBasher_belchFouled()
    ataxiaBasher_belchLanded(false)
    expect(ataxiaTemp.belchFouledRoom).toBeNil()
  end)
end)

describe("the boon's own line proves the boon", function()
  it("the damage line latches the flag; the plain belch line does not", function()
    reset()
    mnemDeadBreath = false
    ataxiaBasher_belchLanded(false)
    expect(mnemDeadBreath).toBeFalse()
    ataxiaBasher_belchLanded(true)
    expect(mnemDeadBreath).toBeTrue()
  end)

  it("the triggers carry the live lines and route them", function()
    local f = io.open("src_new/triggers/levi_ataxia/for_levi/leviticus/778_Belch_Landed.lua")
    local landed = f:read("*a"); f:close()
    expect(landed:find("You belch a cloud of stinking gas out of your lungs", 1, true) ~= nil).toBeTrue()
    expect(landed:find("Your rotten breath befouls the air", 1, true) ~= nil).toBeTrue()
    expect(landed:find("ataxiaBasher_belchLanded(", 1, true) ~= nil).toBeTrue()
    f = io.open("src_new/triggers/levi_ataxia/for_levi/leviticus/779_Belch_Fouled.lua")
    local fouled = f:read("*a"); f:close()
    -- The PATTERN (v4.7.351): the full line is 128 characters, so a pattern anchored at both ends
    -- could never match the wrapped rows. It must stop early and must not carry a `$`.
    local TL = dofile("src_new/tests/trigger_lib.lua")
    local pats = TL.patterns("src_new/triggers/levi_ataxia/for_levi/leviticus/779_Belch_Fouled.lua")
    expect(pats[1].pat:sub(1, 26)).toBe("^You take in a deep breath")
    expect(pats[1].pat:find("$", 1, true)).toBeNil()
    expect(fouled:find("ataxiaBasher_belchFouled()", 1, true) ~= nil).toBeTrue()
  end)

  it("the round really asks for it", function()
    local f = io.open("src_new/scripts/levi_ataxia/levi/ataxia/basher/001_Bashing_Functions.lua")
    local src = f:read("*a"); f:close()
    expect(src:find("ataxiaBasher_deadBreathBelch", 1, true) ~= nil).toBeTrue()
    expect(src:find('ataxiaBasher_riderRound("belch"', 1, true) ~= nil).toBeTrue() -- its own round (v4.7.553)
  end)
end)

-- ---------------------------------------------------------------------------
-- DEATHTEMPEST: SOULSTORM once per denizen (v4.7.338). User: "We should use this once" -- "If we
-- have the boon deathtempest". The boon's value is the PROFANE debuff sitting on that mob
-- (+10% from necromancy, evileye and Infernal weaponmastery), so a second cast buys nothing.
-- ---------------------------------------------------------------------------
describe("SOULSTORM profanes a soul once", function()
  local function stormReset()
    reset()
    mnemDeathtempest = true
    target = 77001
    ataxiaTemp.profaned, ataxiaTemp.soulstormAt, ataxiaTemp.soulstormTarget = {}, nil, nil
  end

  it("storms the target, then never that one again", function()
    stormReset()
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("soulstorm 77001;")
    ataxiaBasher_soulstormLanded()                     -- the game confirms the profane
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("")
    target = 77002                                      -- a different soul is fair game
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("soulstorm 77002;")
  end)

  it("does nothing without the boon", function()
    stormReset()
    mnemDeathtempest = false
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("")
  end)

  -- v4.7.343, user: "For soulstorm, belch doesnt matter, shouldnt be a criteria. They are two
  -- seperate attacks." v4.7.338 held the storm back on any round the belch fired; that was my
  -- inference about one equilibrium, and the ability text agrees with the user -- against a
  -- denizen the storm's eq and essence costs are "greatly reduced".
  it("does not care what the belch did", function()
    stormReset()
    expect(ataxiaBasher_deathtempestStorm(";", true)).toBe("soulstorm 77001;")
  end)

  -- v4.7.553: its own round, replayed for 4 s (the rebuild's `queue addclearfull` would wipe a
  -- storm stamped at the send), then quiet until the 6 s retry.
  it("replays its round for 4 s, then waits for the confirmation", function()
    stormReset()
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("soulstorm 77001;")
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("soulstorm 77001;") -- the replay
    NOW = NOW + 5
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("")  -- the hold is over: no respam
    NOW = NOW + 3                                         -- ...but a storm the server ate retries
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("soulstorm 77001;")
  end)

  it("marks the target it was SENT for, not whatever is in front of us now", function()
    stormReset()
    ataxiaBasher_deathtempestStorm(";")                  -- sent for 77001
    target = 77002                                       -- the round moved on
    ataxiaBasher_soulstormLanded()
    expect(ataxiaTemp.profaned[77001]).toBeTrue()
    expect(ataxiaTemp.profaned[77002]).toBeNil()
  end)

  it("breaks the shield first, and needs a real target", function()
    stormReset()
    ataxiaBasher.shielded = true
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("")
    ataxiaBasher.shielded = false
    target = nil
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("")
    target = 77001
  end)

  -- v4.7.342, user: "Necromantic essence still profanes a bloated cabin boy's soul." -- "This is
  -- soulstorm already active on the target btw". The refusal carries the same fact as the landing.
  it("'still profanes' marks the soul too -- the retry must not grind on it", function()
    stormReset()
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("soulstorm 77001;")
    NOW = NOW + 8                                        -- the confirmation never arrived...
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("soulstorm 77001;") -- ...so it tries again
    ataxiaBasher_soulstormAlready()                      -- and the game says it was already done
    NOW = NOW + 8
    expect(ataxiaBasher_deathtempestStorm(";")).toBe("")  -- no more equilibrium on this mob
    expect(ataxiaTemp.profaned[77001]).toBeTrue()
  end)

  it("the already-profaned trigger routes to it", function()
    local f = io.open("src_new/triggers/levi_ataxia/for_levi/leviticus/781_Soulstorm_Already.lua")
    local src = f:read("*a"); f:close()
    expect(src:find("Necromantic essence still profanes", 1, true) ~= nil).toBeTrue()
    expect(src:find("type: 0", 1, true) ~= nil).toBeTrue()  -- substring: the mob's name is inside it
    expect(src:find("ataxiaBasher_soulstormAlready()", 1, true) ~= nil).toBeTrue()
  end)

  it("the round asks for it, and the room read forgets the old souls", function()
    local f = io.open("src_new/scripts/levi_ataxia/levi/ataxia/basher/001_Bashing_Functions.lua")
    local src = f:read("*a"); f:close()
    expect(src:find('ataxiaBasher_riderRound("soulstorm"', 1, true) ~= nil).toBeTrue() -- its own round (v4.7.553)
    expect(src:find("belchCmd ~= \"\"", 1, true)).toBeNil() -- no eq hand-off: they are separate
    f = io.open("src_new/scripts/levi_ataxia/levi/ataxia/update_stuff/003_ataxia_RoomContents_Update.lua")
    local room = f:read("*a"); f:close()
    expect(room:find("ataxiaBasher_profanedForget()", 1, true) ~= nil).toBeTrue()
    f = io.open("src_new/triggers/levi_ataxia/for_levi/leviticus/780_Soulstorm_Landed.lua")
    local trig = f:read("*a"); f:close()
    local TL = dofile("src_new/tests/trigger_lib.lua")
    local pats = TL.patterns("src_new/triggers/levi_ataxia/for_levi/leviticus/780_Soulstorm_Landed.lua")
    expect(pats[1].pat:sub(1, 30)).toBe("^You call forth an unholy tide")
    expect(pats[1].pat:find("$", 1, true)).toBeNil() -- the mob's name sets the length (v4.7.351)
    expect(trig:find("ataxiaBasher_soulstormLanded()", 1, true) ~= nil).toBeTrue()
  end)
end)

-- v4.7.340, user: "Can you also highlight the belch and soulstorm a specific color (orange or a
-- like color) so I can confirm working". `orange` itself is held in reserve by the colour lint,
-- so this is goldenrod -- the palette's amber.
describe("the riders are visible when they fire", function()
  local function hl(name)
    local f = io.open("src_new/triggers/levi_ataxia/for_levi/leviticus/highlighting/" .. name)
    local src = f:read("*a"); f:close()
    return src
  end

  it("colours both belch lines, and both soulstorm lines", function()
    local belch = hl("064_Belch_Highlight.lua")
    expect(belch:find("You belch a cloud of stinking gas", 1, true) ~= nil).toBeTrue()
    expect(belch:find("Your rotten breath befouls the air", 1, true) ~= nil).toBeTrue()
    local TL = dofile("src_new/tests/trigger_lib.lua")
    local heads = {}
    for _, p in ipairs(TL.patterns("src_new/triggers/levi_ataxia/for_levi/leviticus/highlighting/065_Soulstorm_Highlight.lua")) do
      heads[#heads + 1] = p.pat
    end
    local joined = table.concat(heads, "|")
    expect(joined:find("^You call forth an unholy tide", 1, true) ~= nil).toBeTrue()
    expect(joined:find("soulstorm", 1, true) ~= nil).toBeTrue()
    expect(joined:find("form withers as the necromantic storm", 1, true) ~= nil).toBeTrue()
  end)

  -- v4.7.344, user: "make this a different colour highlight please". One amber for both riders
  -- read as a single block in a busy room, which defeats the point of colouring them.
  it("gives each rider its own colour, and never the reserved orange family", function()
    local belch, storm = hl("064_Belch_Highlight.lua"), hl("065_Soulstorm_Highlight.lua")
    expect(belch:find('fg("goldenrod")', 1, true) ~= nil).toBeTrue()
    expect(storm:find('fg("medium_orchid")', 1, true) ~= nil).toBeTrue()
    expect(storm:find('fg("goldenrod")', 1, true)).toBeNil() -- they must not match each other
    for _, src in ipairs({ belch, storm }) do
      expect(src:lower():find("fg(\"orange", 1, true)).toBeNil()
      expect(src:find("selectString(line, 1)", 1, true) ~= nil).toBeTrue()
      expect(src:find("resetFormat()", 1, true) ~= nil).toBeTrue()
    end
  end)

  it("they only paint -- the bookkeeping stays with its own trigger", function()
    for _, name in ipairs({ "064_Belch_Highlight.lua", "065_Soulstorm_Highlight.lua" }) do
      local src = hl(name)
      expect(src:find("ataxiaBasher_belchLanded", 1, true)).toBeNil()
      expect(src:find("ataxiaBasher_soulstormLanded", 1, true)).toBeNil()
      expect(src:find("send(", 1, true)).toBeNil()
    end
  end)
end)

-- Restore shared state for whoever runs after us.
getEpoch = realEpoch
ataxia.mnemosyne._denizenCount = realCount
mnemDeadBreath, mnemDeathtempest, target = nil, nil, nil
ataxiaTemp.profaned, ataxiaTemp.soulstormAt, ataxiaTemp.soulstormTarget = nil, nil, nil
ataxiaTemp.belchAt, ataxiaTemp.belchFouledRoom, ataxiaTemp.belchFouledAt = nil, nil, nil
