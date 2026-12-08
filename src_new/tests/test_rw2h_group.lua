--- test_rw2h_group.lua -- the Two Handed Runewarden's group round (`sr`, 2026-12-08)
--
-- The maintainer: "Why dont we have a runewarden two handed group combat set up?" `sr` had a Runewarden
-- branch for Dual Blunt only. Now `sr` runs rw2h.dispatch("group") and `zz` rw2h.dispatch("solo"). The group
-- round: disembowel / bisect / raze first (as solo), then prone -> IMPALE, 6 tendons -> DEVASTATE + UPSET,
-- a broken leg -> UPSET + a head hit, else 1 skull fracture, then one leg with SPEED until it breaks.
-- FALCON SLAY once per target, last. Our UPSET line calls "pt <name>: prone" to the party.
-- The REAL script, aliases, trigger pattern and trigger body run here. Every global this file changes is
-- restored at the end.

require("mock_mudlet")
local TL = dofile("src_new/tests/trigger_lib.lua")

local before = {}
for k, v in pairs(_G) do before[k] = v end
local tableContains = table.contains

local now = 1000
getEpoch = function() return now end
local sent, prompts, marked = {}, {}, {}
send = function(cmd) sent[#sent + 1] = cmd end
tempTimer = function() return 1 end
tempRegexTrigger = function() return 1 end
killTrigger, killTimer = function() end, function() end
tempPromptTrigger = function(fn) prompts[#prompts + 1] = fn; return 1 end
tarAffed = function(aff) marked[#marked + 1] = aff end
isTargeted = function(who) return type(who) == "string" and type(target) == "string" and who:lower() == target:lower() end
ataxia_partyCallAllowed = function() return true, "pvp" end

ataxia = { settings = { separator = ";" }, playersHere = { "Bob", "Ada" }, vitals = { knight = "Two Handed" } }
ataxia.getWeapon = function(slot) return ({ bastard = "bastard405364", warhammer = "warhammer109410" })[slot] end
function combatQueue() return "" end
function ataxiaEcho() end
table.contains = table.contains or function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end

local ok, err = pcall(dofile, "src_new/scripts/levi_ataxia/levi/levi_scripts/rw_2h/001_RW_2H_Logic.lua")
if not ok then error("failed to load rw2h: " .. tostring(err)) end
rw2h.echo = function() end

local A = "src_new/aliases/levi_ataxia/for_levi/levi_062424/"
local UPSET = "src_new/triggers/levi_ataxia/for_levi/leviticus/602_Battlefury_Upset.lua"
local function read(p) local f = assert(io.open(p, "r"), p); local s = f:read("*a"); f:close(); return s end
local function body(p) return assert((loadstring or load)(read(p):match("%]%]%-%-\r?\n(.*)$"), "=" .. p)) end
local function has(s, part) return s ~= nil and s:find(part, 1, true) ~= nil end

local function reset()
  sent, prompts, marked = {}, {}, {}
  target = "Bob"
  engaged = true
  partyrelay = nil
  falconattack = nil
  gmcp = { Char = { Vitals = { bal = "1", eq = "1" }, Status = { class = "Runewarden" } } }
  tAffs, lb, ataxiaTemp = {}, {}, {}
  affConfigV3 = nil
  rw2h.state = { mode = "impale", dmg = {} }
  rw2h.config.groupHeadMin, rw2h.config.groupFalcon = 1, true
end

local function F(sf, cr, wf, tt)
  ataxiaTemp.fractures = { skullfractures = sf, crackedribs = cr, wristfractures = wf, torntendons = tt }
end

-- One full round started by a press: the press -> perceive -> header (clears) -> setup -> the answer is done.
local function round(press, setup)
  press()
  expect(sent[#sent]).toBe("battlefury perceive " .. target)
  rw2h.onPerceiveHeader(target)
  if setup then setup() end
  rw2h.onPerceiveDone()
  return sent[#sent]
end
local function sr() body(A .. "154_Group_(All_Classes).lua")() end
local function zz() body(A .. "152_First_Attack_(All_Classes).lua")() end
local function group(setup) return round(sr, setup) end

local Q = "queue addclearfull free "

describe("rw2h group: the keys", function()
  it("sr on a Two Handed Runewarden runs the group round", function()
    reset()
    local atk = group()
    expect(rw2h.state.group).toBeTrue()
    expect(atk).toBe(Q .. "wield bastard405364;empower priority set sowulu isaz sleizak;wipe bastard405364;"
      .. "envenom bastard405364 with euphorbia;overhand Bob speed;assess Bob;falcon slay Bob")
  end)

  it("zz after sr is the solo round again", function()
    reset()
    group(function() F(1, 0, 0, 0) end)
    local atk = round(zz, function() F(2, 0, 0, 0) end)
    expect(rw2h.state.group).toBeFalse()
    expect(has(atk, "underhand Bob")).toBeTrue()          -- solo: one cracked rib next
    expect(has(atk, "falcon slay")).toBeFalse()
  end)

  it("sr on a Dual Blunt Runewarden does not run rw2h", function()
    reset()
    ataxia.vitals.knight = "Dual Blunt"
    dwbRunie = { setMode = function() end, dispatch = function() sent[#sent + 1] = "dwb" end }
    sr()
    expect(sent[1]).toBe("dwb")
    expect(#sent).toBe(1)
    ataxia.vitals.knight, dwbRunie = "Two Handed", nil
  end)

  it("a leader's switch while the perceive waits: the new target is perceived at once", function()
    reset()
    rw2h.dispatch("group")
    expect(sent[#sent]).toBe("battlefury perceive Bob")
    target = "Ada"
    rw2h.dispatch()
    expect(sent[#sent]).toBe("battlefury perceive Ada")
    rw2h.onPerceiveHeader("Ada")
    rw2h.onPerceiveDone()
    expect(has(sent[#sent], "overhand Ada speed")).toBeTrue()
  end)

  it("a replay (the perceive answer, the rebound hold) keeps the group press", function()
    reset()
    rw2h.dispatch("group")
    rw2h.state.awaiting = false
    rw2h.dispatch()                                    -- what reboundHold.fire calls
    expect(rw2h.state.group).toBeTrue()
    expect(rw2h.modeName()).toBe("group")
  end)
end)

describe("rw2h group: the order of the round", function()
  it("one skull fracture, one cracked rib, then one leg with SPEED to break it (no wrist, no tendon stack)", function()
    reset()
    group()
    expect(group(function() F(1, 0, 0, 0) end)).toBe(Q .. "wield bastard405364;wipe bastard405364;"
      .. "envenom bastard405364 with euphorbia;underhand Bob speed;assess Bob")
    expect(group(function() F(1, 1, 0, 0) end)).toBe(Q .. "wield bastard405364;battlefury focus speed;wipe bastard405364;"
      .. "envenom bastard405364 with euphorbia;hew Bob left leg;assess Bob")
    expect(has(group(function() F(1, 1, 0, 3) end), "hew Bob left leg")).toBeTrue()
  end)

  it("a parried left leg: the right leg", function()
    reset()
    expect(has(group(function() F(1, 1, 0, 0); ataxiaTemp.parriedLimb = "left leg" end), "hew Bob right leg")).toBeTrue()
  end)

  it("a parried head: the rib, then the leg", function()
    reset()
    expect(has(group(function() ataxiaTemp.parriedLimb = "head" end), "underhand Bob speed")).toBeTrue()
    expect(has(group(function() F(0, 1, 0, 0); ataxiaTemp.parriedLimb = "head" end), "hew Bob left leg")).toBeTrue()
  end)

  it("a sip does not switch the group round to PRECISION", function()
    reset()
    group()
    rw2h.onTargetSipped()
    expect(rw2h.stackFocus()).toBe("precision")
    expect(has(group(), "overhand Bob speed")).toBeTrue()
    expect(has(group(function() F(1, 0, 0, 0) end), "underhand Bob speed")).toBeTrue()
  end)

  it("the leg break takes PRECISION when a recorded precision hit still breaks it", function()
    reset()
    rw2h.state.dmg["bastard:precision"] = 30
    lb.Bob = { hits = { ["left leg"] = 75 } }
    expect(has(group(function() F(1, 1, 0, 0) end), "battlefury focus precision;")).toBeTrue()
  end)

  it("a broken leg: UPSET, and the hit goes to the head with no focus", function()
    reset()
    local atk = group(function() F(1, 0, 0, 0); tAffs.damagedleftleg = true end)
    expect(has(atk, "battlefury upset Bob;wipe bastard405364;envenom bastard405364 with euphorbia;overhand Bob;assess Bob")).toBeTrue()
    expect(has(atk, "battlefury focus")).toBeFalse()
  end)

  it("a broken leg and a parried head: the hit after UPSET goes to the torso", function()
    reset()
    local atk = group(function() tAffs.damagedleftleg = true; ataxiaTemp.parriedLimb = "head" end)
    expect(has(atk, "battlefury upset Bob")).toBeTrue()
    expect(has(atk, "underhand Bob;")).toBeTrue()
  end)

  it("prone (by anyone) -> IMPALE; impaled -> DISEMBOWEL", function()
    reset()
    expect(has(group(function() tAffs.prone = true end), "impale Bob")).toBeTrue()
    expect(has(group(function() tAffs.prone = true; tAffs.impaled = true end), "disembowel Bob")).toBeTrue()
  end)

  it("6 torn tendons from a solo stack -> DEVASTATE LEGS + UPSET", function()
    reset()
    expect(has(group(function() F(2, 1, 1, 6) end), "devastate Bob legs;battlefury upset Bob")).toBeTrue()
  end)

  it("a shield: CARVE first; 18% from a party health call: BISECT", function()
    reset()
    expect(has(group(function() tAffs.shield = true end), "carve Bob speed")).toBeTrue()
    tAffs.shield = nil
    ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = 18, "Bob", now
    expect(has(group(), "bisect Bob")).toBeTrue()
  end)

  it("the solo mode is overwhelm: the group raze is still CARVE with the bastard (no weapon swap)", function()
    reset()
    rw2h.state.mode = "overwhelm"
    local atk = group(function() tAffs.shield = true end)
    expect(has(atk, "wield bastard405364")).toBeTrue()
    expect(has(atk, "carve Bob speed")).toBeTrue()
    expect(rw2h.state.mode).toBe("overwhelm")
  end)

  it("the old target's 18% does not BISECT the new target; a stale reading does not either", function()
    reset()
    ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = 18, "Ada", now
    expect(has(group(), "bisect")).toBeFalse()
    ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = "bob", now - 9
    expect(has(group(), "bisect")).toBeFalse()
    ataxiaTemp.lastAssessAt = now - 2
    expect(has(group(), "bisect Bob")).toBeTrue()
  end)
end)

describe("rw2h group: the falcon", function()
  it("FALCON SLAY once per target, last; the next target gets it again", function()
    reset()
    expect(has(group(), ";assess Bob;falcon slay Bob")).toBeTrue()
    expect(has(group(), "falcon slay")).toBeFalse()
    target = "Ada"
    expect(has(group(), ";assess Ada;falcon slay Ada")).toBeTrue()
  end)

  it("the game's answer to an earlier SLAY (falconattack, trigger 301) needs no second one", function()
    reset()
    falconattack = true
    expect(has(group(), "falcon slay")).toBeFalse()
    falconattack = nil
  end)

  it("off with groupFalcon = false, and never in the solo round", function()
    reset()
    rw2h.config.groupFalcon = false
    expect(has(group(), "falcon slay")).toBeFalse()
    reset()
    expect(has(round(zz), "falcon slay")).toBeFalse()
  end)

  it("a reinstall keeps the old config table: the group keys get their defaults", function()
    local old = rw2h.config
    rw2h.config = { empower = "sowulu isaz sleizak" }
    local ok2, err2 = pcall(dofile, "src_new/scripts/levi_ataxia/levi/levi_scripts/rw_2h/001_RW_2H_Logic.lua")
    expect(ok2).toBeTrue()
    expect(rw2h.config.groupHeadMin).toBe(1)
    expect(rw2h.config.groupRibsMin).toBe(1)
    expect(rw2h.config.bisectMaxAge).toBe(8)
    expect(rw2h.config.groupFalcon).toBeTrue()
    rw2h.config = old
    rw2h.echo = function() end
    if not ok2 then error(err2) end
  end)
end)

describe("rw2h group: our UPSET tells the party", function()
  local LINE = "Dropping into a low crouch, you expertly tangle a bastard sword with the legs of Bob, sending him sprawling."
  local function fire(text)
    local m = TL.captures(TL.patterns(UPSET), text)
    assert(m, "the trigger no longer takes its line")
    line, matches = text, m
    body(UPSET)()
  end

  it("our target: prone, and 'pt Bob: prone' with party relay on", function()
    reset()
    partyrelay = true
    fire(LINE)
    expect(marked[1]).toBe("prone")
    expect(sent[1]).toBe("pt Bob: prone")
  end)

  it("party relay off: prone, no party line", function()
    reset()
    fire(LINE)
    expect(marked[1]).toBe("prone")
    expect(#sent).toBe(0)
  end)

  it("somebody who is not our target: nothing", function()
    reset()
    partyrelay = true
    target = "Ada"
    fire(LINE)
    expect(#marked).toBe(0)
    expect(#sent).toBe(0)
  end)
end)

describe("rw2h group: our IMPALE tells the party", function()
  local IMPALE = "src_new/triggers/levi_ataxia/for_levi/leviticus/552_Impaled_1.lua"
  local function fire(text)
    local m = TL.captures(TL.patterns(IMPALE), text)
    assert(m, "the trigger no longer takes its line")
    line, matches = text, m
    body(IMPALE)()
  end
  local function prep()
    reset()
    selectString, fg, bg, disableTimer = function() end, function() end, function() end, function() end
    ataxia_isClass = function(c) return c == "runewarden" end
  end

  it("our target, party relay on: 'pt Bob: impaled'", function()
    prep()
    partyrelay = true
    fire("You draw your blade back and plunge it deep into the body of Bob impaling him to the hilt.")
    expect(marked[1]).toBe("impaled")
    expect(has(table.concat(sent, "|"), "pt Bob: impaled")).toBeTrue()
  end)

  it("party relay off, or the refusal row: no party line", function()
    prep()
    fire("You draw your blade back and plunge it deep into the body of Bob impaling him to the hilt.")
    expect(has(table.concat(sent, "|"), "pt ")).toBeFalse()
    prep()
    partyrelay = true
    fire("You cannot do that while your weapon remains deep in your victim's gut.")
    expect(has(table.concat(sent, "|"), "pt ")).toBeFalse()
  end)
end)

-- The review of 0c0c52ad (Gemini, 2026-12-08): one test for each confirmed finding.
describe("rw2h group: review fixes", function()
  local allow = ataxia_partyCallAllowed

  it("round 1 on a new target (not engaged): ENGAGE goes before FALCON SLAY", function()
    reset(); falconattack = nil
    engaged = false
    local atk = group()
    expect(has(atk, ";assess Bob;engage Bob;falcon slay Bob")).toBeTrue()
  end)

  it("no answer to the SLAY: it goes again after 10 s; with the game's answer it does not", function()
    reset(); falconattack = nil
    expect(has(group(), "falcon slay Bob")).toBeTrue()
    now = now + 5
    expect(has(group(), "falcon slay")).toBeFalse()
    now = now + 6
    expect(has(group(), "falcon slay Bob")).toBeTrue()
    falconattack = true                               -- trigger 301: the falcon attacks
    now = now + 11
    expect(has(group(), "falcon slay")).toBeFalse()
    falconattack = nil
  end)

  it("the same name typed twice (switchTarget: falcon passive, falconattack cleared) gets a new SLAY", function()
    reset(); falconattack = nil
    group()
    falconattack = true
    now = now + 2
    falconattack = false                              -- switchTarget on the same name, typed twice
    now = now + 9
    expect(has(group(), "falcon slay Bob")).toBeTrue()
    falconattack = nil
  end)

  it("sr on Bob, zz on Ada, sr on Bob: Bob gets a new SLAY at once", function()
    reset(); falconattack = nil
    group()
    target = "Ada"; round(zz)
    target = "Bob"
    expect(has(group(), "falcon slay Bob")).toBeTrue()
  end)

  it("zz pressed while sr's perceive waits: the answer is still the group round", function()
    reset(); falconattack = nil
    rw2h.dispatch("group")
    zz()                                              -- held: the answer is awaited
    expect(rw2h.state.group).toBeTrue()
    rw2h.onPerceiveHeader("Bob")
    F(1, 1, 0, 0)
    rw2h.onPerceiveDone()
    expect(has(sent[#sent], "hew Bob left leg")).toBeTrue()   -- solo would hit the head (headMin 2)
    expect(has(sent[#sent], "falcon slay Bob")).toBeTrue()
  end)

  it("sr pressed while zz's perceive waits: the answer is still the solo round", function()
    reset(); falconattack = nil
    rw2h.dispatch("solo")
    sr()
    expect(rw2h.state.group).toBeFalse()
    rw2h.onPerceiveHeader("Bob")
    F(1, 1, 0, 0)
    rw2h.onPerceiveDone()
    expect(has(sent[#sent], "overhand Bob")).toBeTrue()
    expect(has(sent[#sent], "falcon slay")).toBeFalse()
  end)

  it("the rebound hold replays the press it held", function()
    reset(); falconattack = nil
    rw2h.state.group = false
    local held
    reboundHold = { gate = function(fn) if held == nil then held = fn; return true end return false end }
    sr()
    expect(rw2h.state.group).toBeTrue()
    expect(#sent).toBe(0)
    held()
    expect(sent[#sent]).toBe("battlefury perceive Bob")
    rw2h.onPerceiveHeader("Bob"); F(1, 1, 0, 0); rw2h.onPerceiveDone()
    expect(has(sent[#sent], "hew Bob left leg")).toBeTrue()
    reboundHold = nil
  end)

  it("a manual warhammer key after sr, in overwhelm mode, razes with SPLINTER", function()
    reset(); falconattack = nil
    group()
    rw2h.state.mode = "overwhelm"
    tAffs.shield = true
    rw2h.manual("hh", "warhammer")
    expect(has(sent[#sent], "wield warhammer109410")).toBeTrue()
    expect(has(sent[#sent], "splinter Bob speed")).toBeTrue()
  end)

  it("BISECT: a reading exactly 8 s old counts, 8.1 s does not", function()
    reset(); falconattack = nil
    ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = 18, "Bob", now - 8
    expect(has(group(), "bisect Bob")).toBeTrue()
    ataxiaTemp.lastAssessAt = now - 8.1
    expect(has(group(), "bisect")).toBeFalse()
  end)

  it("the decision log's BISECT skip names the reading's age", function()
    reset(); falconattack = nil
    local skips = {}
    ataxiaWhy = { on = function() return true end, live = function() return true end, open = function() end,
      state = function() return { stack = { "pvp" }, frames = { pvp = {} } } end,
      skip = function(name, why, ...) skips[name] = string.format(why, ...) end,
      pick = function() end, hold = function() end }
    ataxiaTemp.lastAssess, ataxiaTemp.lastAssessWho, ataxiaTemp.lastAssessAt = 18, "Bob", now - 12
    group()
    ataxiaWhy = nil
    expect(has(skips.bisect, "12.0s ago")).toBeTrue()
  end)

  it("602: one pattern takes the upset line, so one party call even if every matching pattern runs", function()
    reset(); partyrelay = true
    local text = "Dropping into a low crouch, you expertly tangle a bastard sword with the legs of Bob, sending him sprawling."
    local n = 0
    for _, p in ipairs(TL.patterns(UPSET)) do
      if TL.matches(p.pat, p.type, text) then
        n = n + 1
        line, matches = text, TL.captures({ p }, text)
        body(UPSET)()
      end
    end
    expect(n).toBe(1)
    expect(#sent).toBe(1)
    expect(sent[1]).toBe("pt Bob: prone")
  end)

  it("602: a weapon with no article is taken; a line about somebody else is not", function()
    reset(); partyrelay = true
    local m = TL.captures(TL.patterns(UPSET), "Dropping into a low crouch, you expertly tangle Soulreaver with the legs of Bob, sending him sprawling.")
    expect(m ~= nil and m[3] == "Bob").toBeTrue()
    -- A made-up third-person row (no capture of a groupmate's UPSET exists): it must not match.
    expect(TL.anyMatches(TL.patterns(UPSET), "Dropping into a low crouch, Ada expertly tangles a bastard sword with the legs of Bob, sending him sprawling.")).toBeFalse()
  end)

  it("602 and 552: no party line when party calls are not allowed (PvE)", function()
    reset(); partyrelay = true
    ataxia_partyCallAllowed = function() return false, "pve party calls are off (pvecalls)" end
    local text = "Dropping into a low crouch, you expertly tangle a bastard sword with the legs of Bob, sending him sprawling."
    line, matches = text, TL.captures(TL.patterns(UPSET), text)
    body(UPSET)()
    ataxia_partyCallAllowed = allow
    expect(marked[1]).toBe("prone")
    expect(#sent).toBe(0)
  end)

  it("552: our impale of somebody who is not our target: no party line", function()
    reset(); partyrelay = true
    target = "Ada"
    selectString, fg, bg, disableTimer = function() end, function() end, function() end, function() end
    ataxia_isClass = function() return false end
    local IMPALE = "src_new/triggers/levi_ataxia/for_levi/leviticus/552_Impaled_1.lua"
    local text = "You draw your blade back and plunge it deep into the body of Bob impaling him to the hilt."
    line, matches = text, TL.captures(TL.patterns(IMPALE), text)
    body(IMPALE)()
    expect(has(table.concat(sent, "|"), "pt ")).toBeFalse()
  end)
end)

describe("rw2h group: deep review fixes", function()
  local function logged(setup)
    local skips = {}
    ataxiaWhy = { on = function() return true end, live = function() return true end, open = function() end,
      state = function() return { stack = { "pvp" }, frames = { pvp = {} } } end,
      skip = function(name, why, ...) skips[name] = string.format(why, ...) end,
      pick = function() end, hold = function() end }
    local ok, err = pcall(function() if setup then setup() end; group() end)
    ataxiaWhy = nil
    if not ok then error(err) end
    return skips
  end

  it("a group round with no FALCON SLAY writes its reason: the game's line, a pending slay, or the switch", function()
    reset(); falconattack = true
    expect(has(logged()["falcon slay"], "trigger 301")).toBeTrue()
    reset(); falconattack = nil
    rw2h.state.falconSent, rw2h.state.lastTarget = { who = "Bob", at = now - 3 }, "Bob"
    expect(has(logged()["falcon slay"], "sent 3.0s ago")).toBeTrue()
    reset(); rw2h.config.groupFalcon = false
    expect(has(logged()["falcon slay"], "groupFalcon is off")).toBeTrue()
    reset()
    expect(logged()["falcon slay"]).toBeNil()   -- the slay goes out: no skip row
  end)

  -- Our UPSET and IMPALE lines must reach their triggers in any fight. `sr` queues only the first command of its `;`
  -- chain (Mudlet splits it), so these lines can arrive after a prompt, when "Affs Post Queue - Gated" is off. The
  -- folder tree is read from _groups.yaml as the converter builds it (tools/convert_to_muddler.py drops the
  -- trigger names in DISSOLVED; tools/check_load.py:117: a node is live only if every node above it is).
  local DISSOLVED = { ["For Levi"] = true, ["LEVI"] = true, ["Levitax"] = true, ["Levi_062424"] = true,
    ["Levi Ataxia"] = true, ["leviticus"] = true }
  local function folders()
    local live, stack = {}, {}
    for raw in read("src_new/triggers/_groups.yaml"):gmatch("[^\n]+") do
      local l = raw:gsub("\r$", "")
      local ind, name = l:match("^(%s*)%- name: (.-)%s*$")
      if name then
        name = name:gsub("^'(.*)'$", "%1"):gsub('^"(.*)"$', "%1")
        while #stack > 0 and stack[#stack].ind >= #ind do table.remove(stack) end
        local up = stack[#stack]
        local node = { ind = #ind, path = (up and up.path .. "/" or "") .. name, on = true, up = up }
        stack[#stack + 1] = node
        live[node.path] = node
      else
        local ind2, val = l:match("^(%s*)isActive: (.-)%s*$")
        if val then
          while #stack > 0 and stack[#stack].ind >= #ind2 do table.remove(stack) end
          if stack[#stack] then stack[#stack].on = (val == "yes" or val == "'yes'" or val == "true") end
        end
      end
    end
    return function(path)
      local n = live[path]
      if not n then return nil end
      while n do if not n.on then return false end n = n.up end
      return true
    end
  end
  local function fileFolder(p)
    local head = read(p):match("^%-%-%[%[mudlet(.-)%]%]%-%-")
    local parts = {}
    for name in head:match("hierarchy:\r?\n(.-)\r?\n%a"):gmatch("%- ([^\r\n]+)") do
      if not DISSOLVED[name] then parts[#parts + 1] = name end
    end
    return table.concat(parts, "/"), head:match("\n%s*isActive: '(%a+)'")
  end

  it("the folder reader sees the gated folder as off and Classes Other as on", function()
    local isLive = folders()
    expect(isLive("Levi_Ataxia/Ataxia/Combat/Aff Tracking/Add Afflictions/Affs Post Queue - Gated")).toBeFalse()
    expect(isLive("Levi_Ataxia/Ataxia/Combat/Aff Tracking/Add Afflictions/Affs Post Queue - Gated/Classes K-S/Knight/Two-hander")).toBeFalse()
    expect(isLive("Levi_Ataxia/Ataxia/Combat/Aff Tracking/Add Afflictions/Classes Other")).toBeTrue()
  end)

  it("602 (UPSET) and 552 (IMPALE) sit in a folder whose every ancestor is on, and are on themselves", function()
    local isLive = folders()
    for _, p in ipairs({ UPSET, "src_new/triggers/levi_ataxia/for_levi/leviticus/552_Impaled_1.lua" }) do
      local folder, active = fileFolder(p)
      if isLive(folder) ~= true or active ~= "yes" then
        error(p .. ": folder " .. folder .. " live=" .. tostring(isLive(folder)) .. ", isActive " .. tostring(active))
      end
    end
  end)
end)

-- combatQueue() runs before the decision (2026-12-08 review of the Alchemist round, the same order here): on
-- Deliverance it sends `cq all` and `nt`, and the round built before it went out at the old target.
describe("rw2h group: Deliverance (combatQueue before the decision)", function()
  local function deliverance()
    combatQueue = function() sent[#sent + 1] = "cq all"; target = "Ada"; return "" end
  end
  local function noAttack()
    for _, s in ipairs(sent) do
      if has(s, "queue addclearfull") then error("an attack went out: " .. s) end
    end
  end

  it("sr: combatQueue's new target holds the round; no attack at Bob", function()
    reset()
    sr()
    expect(sent[#sent]).toBe("battlefury perceive Bob")
    rw2h.onPerceiveHeader("Bob")
    deliverance()
    local ok, e = pcall(rw2h.onPerceiveDone)
    combatQueue = function() return "" end
    if not ok then error(e) end
    expect(sent[#sent]).toBe("cq all")
    noAttack()
  end)

  it("the manual limb keys too", function()
    reset()
    deliverance()
    local ok, e = pcall(rw2h.manual, "ll", "bastard")
    combatQueue = function() return "" end
    if not ok then error(e) end
    expect(sent[#sent]).toBe("cq all")
    noAttack()
  end)
end)

-- combatQueue() runs before the round's pick (2026-12-08, second review): a choice it takes (parry, chase) must not
-- become the frame's pick. The round is the pick; the choice is a TAKEN skip (as before the move).
describe("rw2h group: the decision log pick with combatQueue first", function()
  it("combatQueue takes parry: the round is the frame's pick, parry a TAKEN skip", function()
    reset()
    local frame, skips = {}, {}
    ataxiaWhy = { on = function() return true end, live = function() return true end, open = function() end,
      state = function() return { stack = { "pvp" }, frames = { pvp = frame } } end,
      skip = function(name, why, ...) skips[name] = string.format(why, ...) end,
      pick = function(name, why, ...) frame.pick, frame.pickWhy = name, string.format(why, ...) end,
      hold = function() end }
    local ok, e = pcall(function()
      sr()
      rw2h.onPerceiveHeader(target)
      frame.pick, frame.pickWhy = nil, nil        -- a fresh frame: no key alias pick
      combatQueue = function()
        if not frame.pick then ataxiaWhy.pick("parry", "parry left leg") end
        return ""
      end
      rw2h.onPerceiveDone()
    end)
    combatQueue = function() return "" end
    ataxiaWhy = nil
    if not ok then error(e) end
    expect(frame.pick == "parry").toBeFalse()
    expect(has(frame.pickWhy, "mode ")).toBeTrue()
    expect(has(skips.parry, "TAKEN: parry left leg")).toBeTrue()
  end)
end)

-- Restore every global this file changed or made.
for k in pairs(_G) do
  if before[k] == nil then _G[k] = nil end
end
for k, v in pairs(before) do
  if _G[k] ~= v then _G[k] = v end
end
table.contains = tableContains
