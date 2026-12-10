--- test_runeblade_empower.lua -- the `remweap` weapon and armour job (vNEXT)
--
-- The job probes every knight weapon and sketches + EMPOWERs only the ones that are not
-- runeblades yet, plus worn armour. An EMPOWER timeout verifies rather than stopping.
-- These tests load the REAL
-- scripts (023_Weapon_Detect and gear_system/003) and drive the line handlers the temp triggers
-- call.

require("mock_mudlet")

local replaced = { "ataxia", "ataxiaTemp", "ataxia_Echo", "ataxia_saveSettings", "ataxiaToggle",
  "ataxiaBasher", "gmcp", "matches", "tempTimer", "killTimer", "send", "tempRegexTrigger",
  "tempPromptTrigger", "killTrigger", "leviEcho", "getEpoch" }
local saved = {}
for _, name in ipairs(replaced) do saved[name] = _G[name] end
local suiteOk, suiteError = pcall(function()
ataxia = { settings = { separator = ";", paused = false } }
ataxiaTemp = {}
function ataxia_Echo() end
function ataxia_saveSettings() end
local toggles = {}
function ataxiaToggle(opt) toggles[#toggles + 1] = opt end

local timers, sent, regexes, echoes = {}, {}, {}, {}
local now = 0
getEpoch = function() return now end
leviEcho = function(tag, message) echoes[#echoes + 1] = tag .. ": " .. message end
tempTimer = function(delay, fn) timers[#timers + 1] = { delay = delay, fn = fn }; return #timers end
killTimer = function(id) if timers[id] then timers[id].killed = true end end
send = function(cmd) sent[#sent + 1] = cmd end
tempRegexTrigger = function(p, fn) regexes[#regexes + 1] = { p = p, fn = fn }; return #regexes end
local prompts = {} -- before killTrigger, which reads it
-- Mudlet's trigger IDs are unique across temp triggers: a prompt trigger's ID never names a regex one.
killTrigger = function(id)
  if type(id) == "string" and id:match("^p%d+$") then
    for _, p in ipairs(prompts or {}) do if p.id == id then p.killed = true end end
  elseif regexes[id] then regexes[id].killed = true end
end

for _, f in ipairs({
  "src_new/scripts/levi_ataxia/levi/ataxia/misc_scripts/023_Weapon_Detect.lua",
  "src_new/scripts/levi_ataxia/levi/levi_scripts/gear_system/003_Runeblade_Empower.lua",
}) do
  local ok, err = pcall(dofile, f)
  if not ok then error("failed to load " .. f .. ": " .. tostring(err)) end
end
local R = ataxia.runeblade
local triggerLib = dofile("src_new/tests/trigger_lib.lua")
local function state()
  return ataxiaTemp.runeblade
end

-- Drive the actual registered patterns, including their capture indices.
local function line(text)
  local active = {}
  for _, trigger in ipairs(regexes) do
    if not trigger.killed then active[#active + 1] = trigger end
  end
  for _, trigger in ipairs(active) do
    if not trigger.killed then
      local captures = triggerLib.captures({ { pat = trigger.p, type = 1 } }, text)
      if captures then matches = captures; trigger.fn() end
    end
  end
end

-- The user's WEAPONLIST, 2026-10-28 (a cut-down copy: 2 flails, staff and stiletto to drop).
local ROWS = {
  { id = "battleaxe590991", type = "battleaxe" }, { id = "stiletto582195", type = "stiletto" },
  { id = "staff569815", type = "staff" }, { id = "flail408566", type = "flail" },
  { id = "bastard405364", type = "bastard" }, { id = "flail343168", type = "flail" },
}
local realList = ataxia.weaponDetect.list

-- Prompt triggers armed by the job (onWpStart), fired by hand.
local promptIds = 0
tempPromptTrigger = function(fn)
  promptIds = promptIds + 1
  prompts[#prompts + 1] = { id = "p" .. promptIds, fn = fn }
  return "p" .. promptIds
end
local function livePrompts()
  local n = 0
  for _, p in ipairs(prompts) do if not p.killed then n = n + 1 end end
  return n
end
-- The next prompt fires every prompt trigger that is still alive (a one-shot trigger then goes).
local function prompt()
  while prompts[1] and prompts[1].killed do table.remove(prompts, 1) end
  local p = table.remove(prompts, 1)
  if p then p.fn() end
end

local function reset(rows)
  timers, sent, regexes, toggles, prompts, echoes = {}, {}, {}, {}, {}, {}
  now = 0
  ataxia.settings.paused = false
  ataxiaBasher = nil
  gmcp = { Char = { Vitals = { bal = "1", eq = "1", mp = "5000" } } }
  ataxiaTemp.runeblade = { running = false }
  ataxia.weaponDetect.list = function(cb) cb(rows) end
end

local function last() return sent[#sent] end

local function inventory(ids)
  line("You are wearing:")
  for _, id in ipairs(ids or {}) do line("   " .. id .. "     a shimmering suit of full plate armour") end
  line(tostring(#(ids or {})) .. " items were shown.")
end

local function start(mode, ids)
  if mode == "list" then R.list() else R.start() end
  inventory(ids)
end

-- Fire the live (not killed, not yet run) timers with this delay. Collect them first: a timer
-- that fires can start the next step, and that step's new timer must wait for the next fire().
local function fire(delay)
  now = now + delay
  local due = {}
  for _, t in ipairs(timers) do
    if t.delay == delay and not t.killed and not t.done then due[#due + 1] = t end
  end
  for _, t in ipairs(due) do
    if not t.killed then t.done = true; t.fn() end
  end
  return #due
end

-- Answer one probe step as the game does (v4.7.467): an empowered weapon's probe has the months
-- line; a bare weapon's probe has NO effects line at all. Then the wp answer (its first line,
-- "Empowered" if empowered) and the prompt after it, which ends the step.
local function probe(months)
  if months then R.onMonths(months) end
  R.onWpStart()
  if months then R.onEmpoweredLine() end
  prompt()
end

local function sentHas(cmd)
  for _, c in ipairs(sent) do if c == cmd then return true end end
  return false
end

describe("runeblade: which weapons", function()
  it("keeps the 7 knight types, by type order then ID number", function()
    local ids = R.filterWeapons(ROWS)
    expect(table.concat(ids, ",")).toBe("flail343168,flail408566,battleaxe590991,bastard405364")
  end)
end)

describe("runeblade: WEAPONLIST keeps the Months column", function()
  it("hands rows with months to the callback", function()
    reset(ROWS)
    ataxia.weaponDetect.list = realList
    local got
    realList(function(rows) got = rows end)
    -- header, separator, one row, separator
    regexes[1].fn()
    regexes[2].fn()
    matches = { "", "battleaxe590991", "174", "172", "162", "n/a" }
    regexes[3].fn()
    regexes[2].fn()
    expect(got ~= nil).toBeTrue()
    expect(got[1].id).toBe("battleaxe590991")
    expect(got[1].months).toBe("n/a")
    expect(sent[1]).toBe("WEAPONLIST")
  end)
end)

describe("runeblade: the job", function()
  it("probes each weapon, then sketches by ID, empowers and verifies a bare one", function()
    reset({ { id = "battleaxe590991", type = "battleaxe" }, { id = "bastard405364", type = "bastard" } })
    start()
    expect(last()).toBe("wp battleaxe590991"); expect(sentHas("probe battleaxe590991")).toBeTrue()
    probe(100)                                   -- already a runeblade
    expect(last()).toBe("wp bastard405364"); expect(sentHas("probe bastard405364")).toBeTrue()
    probe(nil)                                   -- bare
    expect(toggles[1]).toBe("off")
    expect(last()).toBe("sketch lagul on bastard405364")
    R.onSketchDone()
    expect(last()).toBe("sketch lagua on bastard405364")
    R.onSketchDone()
    expect(last()).toBe("sketch laguz on bastard405364")
    R.onSketchDone()
    expect(last()).toBe("empower bastard405364")
    R.onEmpowerStart()
    R.onEmpowerDone()
    expect(last()).toBe("wp bastard405364"); expect(sentHas("probe bastard405364")).toBeTrue()
    probe(100)
    expect(state().weapons["bastard405364"].status).toBe("empowered (100 months)")
    expect(state().weapons["battleaxe590991"].status).toBe("already (100 months)")
    expect(last()).toBe("sketch gebu on shield")
    for _ = 1, 2 do R.onSketchDone() end
    expect(state().running).toBeFalse()
    expect(toggles[2]).toBe("on")
  end)

  it("treats 'no need to duplicate runes' like a finished sketch", function()
    reset({ { id = "flail408566", type = "flail" } })
    start()
    probe(nil)
    expect(last()).toBe("sketch lagul on flail408566")
    R.onSketchDone()                             -- the duplicate line calls the same handler
    expect(last()).toBe("sketch lagua on flail408566")
  end)

  it("ignores lines that do not belong to the current step", function()
    reset({ { id = "flail408566", type = "flail" } })
    start()
    R.onSketchDone()
    R.onEmpowerDone()
    expect(last()).toBe("wp flail408566"); expect(sentHas("probe flail408566")).toBeTrue()
  end)

  it("reports a weapon with no empowerment after EMPOWER as FAILED", function()
    reset({ { id = "flail408566", type = "flail" } })
    start()
    probe(nil)
    for _ = 1, 3 do R.onSketchDone() end
    R.onEmpowerDone()
    probe(nil)
    expect(state().weapons["flail408566"].status:find("FAILED", 1, true) ~= nil).toBeTrue()
  end)

  it("holds EMPOWER until there is enough mana", function()
    reset({ { id = "flail408566", type = "flail" } })
    gmcp.Char.Vitals.mp = "1500"
    start()
    probe(nil)
    for _ = 1, 3 do R.onSketchDone() end
    expect(last()).toBe("sketch laguz on flail408566")
    gmcp.Char.Vitals.mp = "2400"
    fire(R.config.poll)
    expect(last()).toBe("empower flail408566")
  end)

  it("stops on a timeout and unpauses only if it paused the system", function()
    reset({ { id = "flail408566", type = "flail" } })
    start()
    probe(nil)
    fire(R.config.sketchTimeout)
    expect(state().running).toBeFalse()
    expect(toggles[1]).toBe("off")
    expect(toggles[2]).toBe("on")

    reset({ { id = "flail408566", type = "flail" } })
    ataxia.settings.paused = true
    start()
    probe(nil)
    R.stop()
    expect(#toggles).toBe(0)
  end)

  it("a stale timeout from an earlier step does nothing", function()
    reset({ { id = "flail408566", type = "flail" } })
    start()
    probe(nil)                                   -- the probe timeout is now stale
    fire(R.config.probeTimeout)
    expect(state().running).toBeTrue()
  end)

  it("list mode probes and reports, and never sketches or pauses", function()
    reset({ { id = "flail408566", type = "flail" } })
    start("list")
    probe(nil)
    expect(state().running).toBeFalse()
    expect(#toggles).toBe(0)
    expect(last()).toBe("wp flail408566"); expect(sentHas("probe flail408566")).toBeTrue()
    expect(state().weapons["flail408566"].status).toBe("needs runes + empower")
  end)

  it("will not start a run while the basher is on", function()
    reset({ { id = "flail408566", type = "flail" } })
    ataxiaBasher = { enabled = true }
    start()
    expect(#sent).toBe(0)
    expect(state().running).toBeFalse()
  end)
end)

describe("runeblade: the probe step reads probe + wp (v4.7.467)", function()
  -- The live failure, 2026-10-29: a bare flail's PROBE has no effects line, so a job that waited
  -- for one timed out on the first weapon and reported every weapon "not reached".
  it("a bare weapon: no effects line in the probe, the step ends on the prompt after wp", function()
    reset({ { id = "flail343168", type = "flail" }, { id = "flail408566", type = "flail" } })
    start("list")
    expect(sentHas("probe flail343168")).toBeTrue()
    expect(last()).toBe("wp flail343168")
    R.onWpStart()                                 -- "It is a one-handed weapon."
    R.onWpStart()                                 -- "Damage: ..." arms nothing twice
    expect(livePrompts()).toBe(1)
    prompt()
    expect(state().weapons["flail343168"].status).toBe("needs runes + empower")
    expect(last()).toBe("wp flail408566")
  end)

  it("an Empowered line without the months line still counts", function()
    reset({ { id = "flail343168", type = "flail" } })
    start("list")
    R.onWpStart(); R.onEmpoweredLine(); prompt()
    expect(state().weapons["flail343168"].status).toBe("already (empowered)")
  end)

  it("wp answered but no prompt: the timeout decides and the job goes on", function()
    reset({ { id = "flail343168", type = "flail" }, { id = "flail408566", type = "flail" } })
    start("list")
    R.onWpStart()
    fire(R.config.probeTimeout)
    expect(state().running).toBeTrue()
    expect(last()).toBe("wp flail408566")
    -- The first step's prompt trigger is stale now and must not end the second step.
    prompt()
    expect(last()).toBe("wp flail408566")
    expect(state().weapons["flail408566"].status).toBe("not reached")
  end)

  it("no wp answer at all: the timeout stops the job", function()
    reset({ { id = "flail343168", type = "flail" } })
    start("list")
    fire(R.config.probeTimeout)
    expect(state().running).toBeFalse()
  end)
end)

describe("remweap: captured end and worn armour (2026-12-10)", function()
  local finishLine = "As the flames fade, you slowly rise to your feet and see your runeblade aglow, its empowerment complete."
  local concentration = "When you feel that your concentration is perfect and complete"
  local function empowerFlail(rows)
    reset(rows or { { id = "flail408566", type = "flail" } })
    start()
    probe(nil)
    if rows then probe(nil) end
    for _ = 1, 3 do R.onSketchDone() end
    expect(last()).toBe("empower " .. (rows and "flail343168" or "flail408566"))
  end
  local function armourProbe(months)
    if months then line("This armour has " .. months .. " months of runic empowerment left.") end
    line("It will reset to you.")
    prompt()
  end

  -- Break-back: remove the flames trigger or make it depend on text beyond the first row.
  it("the captured screen waits through the channel, then verifies on the early end phrase", function()
    empowerFlail()
    local count = #sent
    line("Using a Braincrusher flail, you lightly inscribe a circle upon the ground around where you stand,")
    line("Equilibrium used: 8.50s.")
    prompt()
    fire(R.config.poll)
    expect(#sent).toBe(count)
    line(triggerLib.wrap(finishLine, 80)[1])
    expect(sent[count + 1]).toBe("probe flail408566")
    expect(sent[count + 2]).toBe("wp flail408566")
    line("This weapon has 100 months of runic empowerment left.")
    R.onWpStart(); prompt()
    expect(state().weapons.flail408566.status).toBe("empowered (100 months)")
  end)

  -- Break-back: reconnect the concentration line to onEmpowerDone.
  it("the uncaptured concentration phrase only notes the current step and sends nothing", function()
    empowerFlail()
    local count, idx = #sent, state().idx
    line(concentration)
    expect(#sent).toBe(count)
    expect(state().idx).toBe(idx)
    expect(state().steps[idx].concentrationSeen).toBeTrue()
  end)

  -- Break-back: restore the stopping timeout, or omit the no-end-line status.
  it("an empower timeout probes, records no end line seen, and continues to the next weapon", function()
    empowerFlail({ { id = "flail343168", type = "flail" }, { id = "flail408566", type = "flail" } })
    local count = #sent
    fire(R.config.empowerTimeout)
    expect(state().running).toBeTrue()
    expect(sent[count + 1]).toBe("probe flail343168")
    probe(100)
    expect(state().weapons.flail343168.status).toContain("no end line seen")
    expect(last()).toBe("sketch lagul on flail408566")
  end)

  -- Break-back: use weapon runes for armour, keep generic sketches, or omit armour verification.
  it("discovers bare worn armour, sketches by ID, waits for mana, empowers and verifies it", function()
    reset({})
    R.start()
    expect(last()).toBe("ii armour")
    inventory({ "fullplate440047" })
    expect(last()).toBe("probe fullplate440047")
    armourProbe(nil)
    expect(last()).toBe("sketch gebo on fullplate440047")
    expect(table.concat(echoes, "\n")).toContain("usable only by he who empowered it")
    R.onSketchDone()
    expect(last()).toBe("sketch gebu on fullplate440047")
    gmcp.Char.Vitals.mp = "1500"
    R.onSketchDone()
    expect(last()).toBe("sketch gebu on fullplate440047")
    gmcp.Char.Vitals.mp = "2400"
    fire(R.config.poll)
    expect(last()).toBe("empower fullplate440047")
    local count = #sent
    line(concentration)
    expect(#sent).toBe(count)
    -- Armour's own completion wording is UNVERIFIED: exercise the timeout fallback.
    fire(R.config.empowerTimeout)
    expect(last()).toBe("probe fullplate440047")
    armourProbe(100) -- UNVERIFIED armour wording, a synthetic fixture.
    expect(state().weapons.fullplate440047.status).toContain("empowered (100 months; no end line seen)")
    expect(last()).toBe("sketch gebu on shield")
    R.onSketchDone(); R.onSketchDone()
    expect(state().running).toBeFalse()
    expect(table.concat(echoes, "\n")).toContain("fullplate440047")
  end)

  -- Break-back: leave the months capture at matches[2], or always enqueue armour work.
  it("already empowered armour skips both sketches and EMPOWER but keeps the shield", function()
    reset({})
    start(nil, { "fullplate440047" })
    armourProbe(100)
    expect(state().weapons.fullplate440047.status).toBe("already (100 months)")
    expect(sentHas("sketch gebo on fullplate440047")).toBeFalse()
    expect(sentHas("sketch gebu on fullplate440047")).toBeFalse()
    expect(sentHas("empower fullplate440047")).toBeFalse()
    expect(last()).toBe("sketch gebu on shield")
  end)

  -- Break-back: omit armour from the report order or run its work in list mode.
  it("list reports the armour row without sketches, EMPOWER or pausing", function()
    reset({})
    start("list", { "fullplate440047" })
    armourProbe(nil)
    expect(state().running).toBeFalse()
    expect(#toggles).toBe(0)
    expect(last()).toBe("probe fullplate440047")
    expect(table.concat(echoes, "\n")).toContain("fullplate440047")
    expect(table.concat(echoes, "\n")).toContain("needs runes + empower")
  end)

  -- Gemini review, finding 1. Break-back: let the armour probe timeout stop the job.
  it("armour that does not reset: the months line decides, and the job goes on", function()
    reset({})
    start(nil, { "fullplate440047" })
    line("This armour has 100 months of runic empowerment left.")
    fire(R.config.probeTimeout)
    expect(state().weapons.fullplate440047.status).toBe("already (100 months)")
    expect(sentHas("empower fullplate440047")).toBeFalse()
    expect(last()).toBe("sketch gebu on shield")
  end)

  it("armour with no probe answer at all is left alone, and the job goes on", function()
    reset({})
    start(nil, { "fullplate440047" })
    fire(R.config.probeTimeout)
    expect(state().weapons.fullplate440047.status).toContain("skipped (no answer to probe")
    expect(sentHas("sketch gebo on fullplate440047")).toBeFalse()
    expect(sentHas("empower fullplate440047")).toBeFalse()
    expect(last()).toBe("sketch gebu on shield")
  end)

  -- Finding 2. Break-back: drop "No items were shown." from the end pattern (the timeout then says "did not finish").
  it("'No items were shown.' ends ii armour at once with the right reason", function()
    reset({})
    R.start()
    line("You are holding:")
    line("You are wearing:")
    line("No items were shown.")
    expect(table.concat(echoes, "\n")).toContain("no worn armour found")
    expect(last()).toBe("sketch gebu on shield")
  end)

  -- Finding 3. Break-back: drop the kill of s.promptTrig in killStepTimers.
  it("remweap stop kills the probe's prompt trigger", function()
    reset({})
    start(nil, { "fullplate440047" })
    line("It will reset to you.")
    expect(livePrompts()).toBe(1)
    R.stop()
    expect(livePrompts()).toBe(0)
  end)

  -- Break-back: select the first row without checking how many worn rows there are.
  it("two worn armours are skipped with a reason", function()
    reset({})
    start(nil, { "fullplate440047", "fullplate440048" })
    expect(sentHas("probe fullplate440047")).toBeFalse()
    expect(table.concat(echoes, "\n")).toContain("more than one worn armour")
    expect(last()).toBe("sketch gebu on shield")
  end)

  -- Break-back: retain generic armour sketches without a worn ID, or omit the skip reason.
  it("no worn armour is skipped with a reason", function()
    reset({})
    start()
    expect(sentHas("sketch gebo on armour")).toBeFalse()
    expect(table.concat(echoes, "\n")).toContain("no worn armour")
    expect(last()).toBe("sketch gebu on shield")
  end)

  -- Break-back: treat a timeout itself as successful empowerment.
  it("a timeout with a bare verification result reports FAILED and continues", function()
    empowerFlail({ { id = "flail343168", type = "flail" }, { id = "flail408566", type = "flail" } })
    fire(R.config.empowerTimeout)
    probe(nil)
    expect(state().weapons.flail343168.status).toBe("FAILED (no empowerment after EMPOWER)")
    expect(last()).toBe("sketch lagul on flail408566")
  end)

  -- Break-back: accept an item row outside the wearing block.
  it("only worn inventory rows select the armour", function()
    reset({})
    R.list()
    line("   fullplate999999     a carried suit")
    line("You are wearing:")
    line("   fullplate440047     a shimmering suit of full plate armour")
    line("You are holding:") -- synthetic other-section fixture; not a captured game claim
    line("   fullplate888888     another carried suit")
    line("3 items were shown.")
    expect(last()).toBe("probe fullplate440047")
    expect(sentHas("probe fullplate999999")).toBeFalse()
    expect(sentHas("probe fullplate888888")).toBeFalse()
  end)

  -- Break-back: trust a partial listing or stop the whole job when II does not finish.
  it("an incomplete inventory skips armour and still probes the weapons", function()
    reset({ { id = "flail408566", type = "flail" } })
    R.list()
    line("You are wearing:")
    line("   fullplate440047     a shimmering suit of full plate armour")
    fire(R.config.probeTimeout)
    expect(last()).toBe("wp flail408566")
    expect(table.concat(echoes, "\n")).toContain("ii armour did not finish")
    expect(sentHas("probe fullplate440047")).toBeFalse()
  end)

  -- Break-back: require plural months or use the item-kind capture as the number.
  it("the months trigger accepts a singular armour month and can finish without a prompt", function()
    reset({})
    start("list", { "fullplate440047" })
    line("This armour has 1 month of runic empowerment left.") -- synthetic, UNVERIFIED wording
    line("It will reset to you.")
    fire(R.config.probeTimeout)
    expect(state().running).toBeFalse()
    expect(state().weapons.fullplate440047.status).toBe("already (1 months)")
  end)

  -- Break-back: compare only per-job generation numbers on delayed callbacks.
  it("a stopped job's prompt, timeout and WEAPONLIST callback cannot alter a restarted job", function()
    reset({ { id = "flail408566", type = "flail" } })
    start("list")
    R.onWpStart()
    local oldPrompt, oldTimeout = prompts[1].fn, timers[#timers].fn
    R.stop()
    start("list")
    local count = #sent
    oldPrompt(); oldTimeout()
    expect(#sent).toBe(count)
    expect(state().weapons.flail408566.status).toBe("not reached")
    R.stop()
    local callbacks = {}
    ataxia.weaponDetect.list = function(cb) callbacks[#callbacks + 1] = cb end
    R.start(); R.stop(); R.start()
    callbacks[1]({ { id = "flail343168", type = "flail" } })
    expect(#sent).toBe(count)
    callbacks[2]({})
    expect(last()).toBe("ii armour")
  end)

  -- Break-back: put job state back on the saved table or advance readiness by poll counts.
  it("keeps runtime state off ataxia and uses elapsed epoch time for readiness", function()
    reset({})
    gmcp.Char.Vitals.bal = "0"
    start(nil, { "fullplate440047" })
    armourProbe(nil)
    expect(R.state).toBeNil()
    expect(state().running).toBeTrue()
    now = now + R.config.readyWait
    fire(R.config.poll)
    expect(state().running).toBeFalse()
    expect(table.concat(echoes, "\n")).toContain("still no balance")
  end)
end)
end)

-- Restore every replaced global even when loading or a describe body raises.
for _, name in ipairs(replaced) do _G[name] = saved[name] end
if not suiteOk then error(suiteError) end
