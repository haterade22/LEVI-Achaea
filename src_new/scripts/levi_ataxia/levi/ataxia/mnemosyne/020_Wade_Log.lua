--[[mudlet
type: script
name: Wade Log
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    ============================================================================
    THE WADE LOG -- what happened in each wade, for analysis (`wadelog`)
    ============================================================================
    User, 2026-12-03: "I want a system to track our wades, our race, stats, class and tracks the
    boons selected, tracks how many levels we got through, what did we die on (ripples), what did
    we die to? Like all of the data we can use to analyze what classes tend to be better".

    This file only WRITES FACTS. It joins nothing and concludes nothing: a wade that is paused,
    cut by a restart or resumed is several runs of rows here, and `tools/wade_db.py` joins them.
    A wrong join in the client would be in the record for good; a wrong join there is a rebuild.

    FILE: <profile>/wades/<YYYY-MM-DD_HHMMSS>.jsonl, one per client session, append only, one JSON
    object per row, pure ASCII. `t` is the epoch second, `e` the kind:

      open    ver, who            first row of a file, and again after a reload to a new version
      start   paused, who         "You begin to wade out" (paused: we paused this wade before)
      status  n, lives, rerolls, stilled, prog, objective, boss, reward, dlevel, dspeed, affixes,
              go, auto, run, who  WADE STATUS; affixes only after GO! (the game prints them there)
      offer   n, at, b            a boon screen: the names. `at` = the ripple that was beaten before it (0 at the
                                  start): WADE STATUS moves n on while the screen, a reroll or a second pick is still up
      claim   n, at, b, ok, how   a claim; ok = the game's own line confirmed it; how = "combo"; before = max pools
      claim_pools b, before, after, dt, class   next vitals after confirmation; reason excludes an ambiguous/late change
      held    n, b                the BOONS list: { name, echoes, rarity } rows
      band    n, at, arm, band,   a screen that the boon advisor judged (014, the boon bands trial): arm = bands on;
              today, how          the RECOMMEND of the bands and of today's sort; how = trial | setting
      stat    str, dex, con, int  the STAT box
      rip     n, sec, done, ...   one ripple's totals, from GO! to the next boon screen. `limb` = per limb: parry (we
                                  parried), aim (a hit with limb damage), broke, and through (aim or broke on the
                                  limb that we were parrying). `aff` = per affliction { landed, stopped by an immunity, seconds that we
                  had it }; `hid` = venoms that the game did not name; `out` = OUR hits (below)
      death   n, killer, ...      with the last 30 s: hits, health, denizens, afflictions, choices; `log` = the file with
                                  the main window's text of that ripple, <profile>/wades/deaths/<date>.txt
      pause / end (threads) / left

    The `who` block is written on every status row, so no row depends on an earlier file.

    OUR HITS (`out` on a rip row, 2026-12-04; the maintainer: "understand the impact of stacking critical hit, chance"). An
    ATTACK is the damage rows ("Damage dealt: 842 (electricity).", trigger 350) and the crit line ("You have scored a CRUSHING
    CRITICAL hit!", trigger 334) up to the cost line that ends one action ("Equilibrium used: 1.56s.", trigger Recovery Used).
    Damage rows that the prompt closes with no cost line are PASSIVE (burn ticks, pets, battlerage, a boon's own strike).
      atk, eq, bal     attacks, and how many of them a cost line of equilibrium / of balance ended
      dmg, pas         { type = damage } of the attacks / of the passive blocks
      crit, cdmg, pdmg attacks with a crit line; the damage of those and of the others
      tier             { "2" .. "64" = crit attacks }, by the highest tier seen in the attack
      pcrit            crit lines in passive blocks
      sec              fight seconds (bashStats.combatTime over the ripple, basher/003)
      pk               { pick = { attacks, damage, crit attacks } }: the pick of the last basher round that sent (034)
      lines            { tier = the crit line } the first one of each tier in a session, as the game wrote it
      procs            { boon = its count } (R.BOON_LINES: proc kinds count attacks; kill/cure/ripple kinds count lines)
    The rip row itself also has `dodge`: the attacks against us that Oracle stopped (R.DODGE_LINES; 0 when none), `focus`: the
    FOCUS cures we made (balances/009 calls R.onFocus) and `focusx`: the extra cures of Sohtanate's Suffering (trigger
    highlighting/080 calls R.onFocusExtra), both 0 when none.
    `revel` = { lines, cured, none, affs = { name = cures } }: Revel in Slaughter's lines paired with GMCP removes in either order.
    `pools` = { mp/wp/ep = { min, low, below90, observed, missing } }; `tireless` = useful percent at sampled kills.
    `thirst` = mana deficit at sampled kills, not a refill (010 states a damage condition).
    `none` means no paired remove, not proof that nothing was cured. Absent on ripples begun before this counter.
    No row of a ripple that an older version began, after a reload: its counts would start in the middle.

    Telemetry-independent: it needs no tracker token (`mnem token`), unlike 007_History.lua.

    ONE RULE FOR THE LIVE PATH: every entry runs in pcall, so a fault never reaches the fight. A fault costs the row that it hit
    and is said; the fifth one turns the recorder off for the session (until v4.7.579 the first one did, and one bad sort lost
    nine ripples of a wade). Session state is ataxiaTemp.wadeLog
    (never saved to disk); the saved setting is ataxia.settings.wadelog = { on, seen, news }.

    The analysis comes back as <profile>/wades/insights.json (written by tools/wade_report.py). With
    no such file this module only records.
    Docs: .claude/projects/mnemosyne/10-wade-log.md
    ============================================================================
]]--

ataxiaWades = ataxiaWades or {}
local R = ataxiaWades

R.TAIL       = 30    -- seconds of hits and health kept for a death
R.MAX_HITS   = 40
R.MAX_SOURCE = 15    -- distinct unattributed attack lines kept per ripple
R.SNAP_GAP   = 0.5   -- at most one denizen / affliction snapshot in this many seconds
R.STAT_EVERY = 10    -- ripples between two STAT readings
R.STATUS_WAIT = 2    -- the WADE STATUS block is complete this long after its first row
R.LOG_LINES  = 4000  -- at most this many lines of the main window are saved for a death
R.OUT_LINES  = 600   -- lines of the main window saved for a death outside the tower (there is no GO! row to cut at)
R.OUT_KEEP   = 50    -- out_ logs kept in deaths/ (a death outside the tower happens to every player, PvP too)
R.LOG_WAIT   = 3     -- seconds after the death: what the game and our code print about it belongs to the log
R.LEAVE_WAIT = 120   -- seconds that a wade stays open after the basher says "left the tower" with no end line
R.MAX_FAULTS = 5     -- faults in our own code in a session before the recorder stops
R.MAX_FAILS  = 20    -- failed writes in a row before the recorder stops (a virus scanner holds a file for a moment)
R.MAX_PICKS  = 24    -- distinct picks kept per ripple in `out.pk`; the rest are "other"
R.PICK_TTL   = 5     -- seconds that the label of an attack (a pick) holds after its round ran; then "other"
R.MAX_ROUNDS = 4     -- sent rounds that wait for the game to run their command

-- ---------------------------------------------------------------------------
-- State, settings, the fault rule
-- ---------------------------------------------------------------------------
local function now() return (getEpoch and getEpoch()) or os.time() end

local function st()
  ataxiaTemp = ataxiaTemp or {}
  local s = ataxiaTemp.wadeLog
  if type(s) ~= "table" then s = {}; ataxiaTemp.wadeLog = s end
  s.hits, s.hp, s.tac, s.row = s.hits or {}, s.hp or {}, s.tac or {}, s.row or {}
  s.aff, s.restack = s.aff or {}, s.restack or {}   -- what we have now, since when; when a stack changed its number
  return s
end

local function cfg()
  local set = ataxia and ataxia.settings
  if type(set) ~= "table" then return {} end
  if type(set.wadelog) ~= "table" then set.wadelog = {} end
  return set.wadelog
end

local function say(msg) if ataxiaEcho then ataxiaEcho("Wade log: " .. msg) end end
local function inTower() return (ataxiaBasher and ataxiaBasher.inMnemosyne) and true or st().leaving or false end
local clearClaimState -- defined beside the claim writer; also used by rearm at load and on command

-- After a stop the ripple and its number are old: the next WADE STATUS says where we are.
local function rearm(s)
  clearClaimState(s, "recorder rearmed")
  if s.dead then s.n, s.rip, s.between, s.known, s.beat, s.offer, s.pending = nil end
  s.dead, s.faults = nil, nil
end

-- Wrap an entry: off = nothing, a fault = said, and the last one that we allow = off for the session.
local function guarded(name, fn)
  return function(...)
    local s = st()
    if s.dead then return nil, "recorder stopped after faults" end
    if cfg().on == false then return nil, "recorder off" end
    local ok, r, reason = pcall(fn, s, ...)
    if ok then return r, reason end
    local what = name .. ": " .. tostring(r)
    s.faults = (s.faults or 0) + 1
    if s.faults >= R.MAX_FAULTS then s.dead = what end
    say((s.dead and "stopped for this session after a fault in " or "it goes on after a fault in ") .. what)
    return nil, what
  end
end

local function entry(name, fn) R[name] = guarded(name, fn) end

-- ---------------------------------------------------------------------------
-- JSON (own encoder: sorted keys and ASCII only, so a row is stable and always parses)
-- ---------------------------------------------------------------------------
local function quote(s)
  s = s:gsub('[%c\\"\128-\255]', function(c)
    if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" end
    local b = c:byte()
    return b < 32 and " " or "?"
  end)
  return '"' .. s .. '"'
end

local function enc(v)
  local t = type(v)
  if t == "boolean" then return tostring(v) end
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
    return (string.format("%.2f", v):gsub("0+$", ""):gsub("%.$", ""))
  end
  if t ~= "table" then return quote(tostring(v)) end
  local out = {}
  if v[1] ~= nil then
    for i = 1, #v do out[i] = enc(v[i]) end
    return "[" .. table.concat(out, ",") .. "]"
  end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for i, k in ipairs(keys) do out[i] = quote(tostring(k)) .. ":" .. enc(v[k]) end
  return "{" .. table.concat(out, ",") .. "}"
end
R._enc = enc

-- ---------------------------------------------------------------------------
-- The file
-- ---------------------------------------------------------------------------
function R.dir() return ((getMudletHomeDir and getMudletHomeDir()) or ".") .. "/wades" end

local function append(s, text)
  if not s.file then
    if lfs and lfs.mkdir then pcall(lfs.mkdir, R.dir()) end
    s.file = R.dir() .. "/" .. os.date("%Y-%m-%d_%H%M%S") .. ".jsonl"
  end
  s.unsaved = (s.unsaved or "") .. text .. "\n"
  local f, err = io.open(s.file, "a")
  if not f then
    s.fails = (s.fails or 0) + 1
    if s.fails >= R.MAX_FAILS then error("cannot write " .. s.file .. ": " .. tostring(err), 0) end
    return
  end
  f:write(s.unsaved)
  f:close()
  s.unsaved, s.fails = nil, 0
end

-- Who we are right now. Stats only from a STAT box read in this session (charStats.at is cleared
-- when a claim can change them; the numbers then stay the last known ones).
local function who()
  local M = ataxia and ataxia.mnemosyne
  local g = gmcp and gmcp.Char and gmcp.Char.Status or {}
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals or {}
  local class, race
  if M and M._charInfo then class, race = M._charInfo() end
  local lvl, pct = tostring(g.level or ""):match("^(%d+)%s*%(?([%d%.]*)")
  return {
    class = class or g.class, race = race or g.race, spec = g.specialisation,
    lvl = lvl and (tonumber(lvl) + (tonumber(pct) or 0) / 100) or nil,
    gold = tonumber(g.gold), mhp = tonumber(v.maxhp), mmp = tonumber(v.maxmp),
  }
end

local function write(s, e, row)
  local ver = tostring(ataxiaVersion or "?")
  if s.ver ~= ver then
    s.ver = ver
    append(s, enc({ t = now(), e = "open", v = 1, ver = ver, who = who(),
                    name = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.name }))
  end
  row = row or {}
  row.t, row.e = now(), e
  append(s, enc(row))
end

-- ---------------------------------------------------------------------------
-- One ripple's totals
-- ---------------------------------------------------------------------------
-- Our hits in one ripple (the header: OUR HITS). `nb` (attacks made while the basher was off) is set only when one is.
local function newOut(held)
  local procs = {}
  for boon, row in pairs(R.BOON_LINES) do
    if held[boon] and boon ~= "Revel in Slaughter"
      and (row.kind == "kill" or row.kind == "cure" or row.kind == "ripple") then procs[boon] = 0 end
  end
  return { atk = 0, eq = 0, bal = 0, dmg = {}, crit = 0, tier = {}, cdmg = 0, pdmg = 0, pas = {}, pcrit = 0, pk = {}, npk = 0, lines = {},
           procs = procs }
end

-- THE PROC LINES THAT WE COUNT (2026-12-04; the maintainer: "How many times do we have for the data we got have these boons
-- activated? In how many attacks?"). Each trigger below calls R.onProc with the boon's name. A name with "/" is a line that two
-- boons print; the analysis gives it to the one that we held. A boon that is not here has no captured line: no count.
-- THE FIRST THREE SEE ONLY THE BASHER'S ATTACKS (review of v4.7.610): 021, 024 and 026 sit in the folder "Denizen Attacks / Misc
-- Lines", which is on only while the basher is (genrunning/003 basher_engaged, ataxiaBasher_syncLineTriggers). An attack made with
-- the basher off counts in `out.nb`, and wade_stats.procs takes the base of these boons as `atk - nb` (FOLDER_GATED).
-- Every counted boon line has one owner and one counting kind. The legacy names below
-- are derived views; add rows here only. tools/check_boon_lines.py checks callers and raw evidence.
-- Kill, cure and ripple lines count individually, even in passive blocks. Proc rows keep
-- their existing once-per-attack rule. Oracle and focus keep their incoming/cure denominators.
R.BOON_LINES = {
  ["Legacy"] = { trigger = "denizen_attacks_misc_lines/021", kind = "proc" },
  ["Necrotic Aura"] = { trigger = "denizen_attacks_misc_lines/024", kind = "proc" },
  ["Cleave/Hammer and Nail"] = { trigger = "denizen_attacks_misc_lines/026", kind = "proc" },
  ["Sharp Mind"] = { trigger = "highlighting/040", kind = "proc" },
  ["Full Mettle Alchemist"] = { trigger = "highlighting/047", kind = "proc" },
  ["Timequake"] = { trigger = "highlighting/048", kind = "proc" },
  ["Baron's Bro"] = { trigger = "highlighting/057", kind = "proc" },
  ["The Human Spirit"] = { trigger = "highlighting/058", kind = "proc" },
  ["Evocation of Fire"] = { trigger = "magi_offense_tracking/020", kind = "proc" },
  ["Evocation of Earth"] = { trigger = "magi_offense_tracking/027", kind = "proc" },
  ["Master of Four"] = { trigger = "magi_offense_tracking/032", kind = "proc" },
  ["Searing Light"] = { trigger = "mnemosyne/088", kind = "proc" },
  ["Fae-Lapse"] = { trigger = "highlighting/078", kind = "proc" },
  ["Oracle"] = { trigger = "highlighting/079", kind = "dodge" },
  ["Sohtanate's Suffering"] = { trigger = "highlighting/080", kind = "focus" },
  ["Revel in Slaughter"] = { trigger = "mnemosyne/132", kind = "kill" },
  ["Master of Harmony"] = { trigger = "mnemosyne/133", kind = "kill" },
  ["Tireless"] = { trigger = "mnemosyne/134", kind = "kill" },
  ["Expansive Mind"] = { trigger = "mnemosyne/135", kind = "kill" },
  ["Bodybuilder"] = { trigger = "mnemosyne/136", kind = "kill" },
  ["Rage-Fuelled"] = { trigger = "mnemosyne/137", kind = "kill" },
  ["Shattered Glass"] = { trigger = "mnemosyne/138", kind = "kill" },
  ["Dulled Senses"] = { trigger = "mnemosyne/139", kind = "ripple" },
  ["Miracle"] = { trigger = "mnemosyne/140", kind = "cure" },
  ["Ankh's Blessing"] = { trigger = "mnemosyne/141", kind = "ripple" },
}

local function boonView(kind)
  local view = {}
  for boon, row in pairs(R.BOON_LINES) do
    if row.kind == kind then view[boon] = row.trigger end
  end
  return view
end
R.PROC_LINES = boonView("proc")
R.DODGE_LINES = boonView("dodge")
R.FOCUS_BOONS = boonView("focus")

-- These kinds use the shared per-line counter. Revel keeps its paired-cure counter.
local function lineCounted(boon, row)
  return boon ~= "Revel in Slaughter" and (row.kind == "kill" or row.kind == "cure" or row.kind == "ripple")
end
R.ANKH_WINDOW = 5 -- attribution window after GO, not a game cooldown; the vitality source is PROBABLE

-- PROC BOONS WITHOUT FILED CAPTURES. Air and Water were inferred from Fire and Earth
-- (review of v4.7.610). The older entries below cite captures that are not in kb/raw.
-- Their existing highlights and basher clocks stay; the recorder and report count nothing.
-- File the line, register it in BOON_LINES if absent, then remove its uncaptured exception.
-- wade_stats.PROC_UNCAPTURED is the same list (test_wade_analysis checks it).
R.PROC_UNCAPTURED = {
  ["Evocation of Water"] = "magi_offense_tracking/029", ["Evocation of Air"] = "magi_offense_tracking/035",
  -- Older trigger comments cite captures, but neither kb/raw nor the profile death logs file them.
  ["Necrotic Aura"] = "denizen_attacks_misc_lines/024",
  ["Full Mettle Alchemist"] = "highlighting/047", ["Timequake"] = "highlighting/048",
}

-- Is a proc of this boon counted? (the "/" names count for each of their boons)
function R.procCounted(boon)
  if type(boon) ~= "string" then return false, "boon has no name" end
  if R.PROC_UNCAPTURED[boon] then return false, "boon line is uncaptured" end
  for key in pairs(R.BOON_LINES) do
    if key == boon or ("/" .. key .. "/"):find("/" .. boon .. "/", 1, true) then return true end
  end
  return false, "boon has no counted line"
end

-- Sampled percentages, never an assumed full pool when GMCP omits a value.
local POOLS = { "mp", "wp", "ep" }
local MAX_POOLS = { "maxhp", "maxmp", "maxwp", "maxep" }
local function number(v)
  local n = tonumber(v)
  if not n or n ~= n or n == math.huge or n == -math.huge then return nil, "not a finite number" end
  return n
end

local function poolSnapshot()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals or {}
  local out = {}
  for _, key in ipairs(POOLS) do
    local cur, max = number(v[key]), number(v["max" .. key])
    if cur and cur >= 0 and max and max > 0 then out[key] = math.min(100, cur / max * 100) end
  end
  return out
end

local function maxSnapshot()
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals or {}
  local out = {}
  for _, key in ipairs(MAX_POOLS) do
    local n = number(v[key])
    if n and n > 0 then out[key] = n end
  end
  return out
end

-- Use bashStats.combatTime, exactly the clock of cbt. Hold the preceding sample over the interval.
-- A reset or an invalid sample makes the coverage incomplete, not zero seconds below the threshold.
local function samplePools(r, values)
  if not r.pools then return nil, "ripple began before resource recording" end
  local clock = number(bashStats and bashStats.combatTime)
  local delta = clock and r.poolClock and clock - r.poolClock or 0
  local reset = not clock or not r.poolClock or delta < 0 or who().class ~= r.mixClass
  delta = math.max(0, delta)
  for _, key in ipairs(POOLS) do
    local p = r.pools[key]
    if reset then p.missing = true end
    if p.last then
      p.observed = p.observed + delta
      if p.last < 90 then p.below90 = p.below90 + delta end
    elseif delta > 0 then p.missing = true end
    if values then
      local pct = values[key]
      if pct then
        p.min = math.min(p.min or pct, pct)
        p.low = p.low or pct < 90
      else p.missing = true end
      p.last = pct
    end
  end
  r.poolClock = clock
end

local function poolRows(r)
  if not r.pools then return nil, "ripple began before resource recording" end
  local out = {}
  for _, key in ipairs(POOLS) do
    local p = r.pools[key]
    out[key] = { min = p.min, low = p.low, below90 = p.below90, observed = p.observed, missing = p.missing }
  end
  return out
end

-- The command snapshot precedes the claim's GMCP, which may arrive before its text line.
-- Any other send or confirmation spoils a waiting sample, even within the same epoch tick.
-- Remove the confirming request first: its own confirmation is not an intervening claim.
local function interruptClaims(s)
  for _, request in ipairs(s.claimRequests or {}) do request.reason = request.reason or "overlapping claims" end
  for _, row in ipairs(s.poolClaims or {}) do row.reason = row.reason or "overlapping claims" end
end

local function claimSnapshot(s, request, reason)
  interruptClaims(s)
  local pending = s.poolClaims or {}
  local row = { n = s.n, b = request.name or "?", claim_t = now(), class = who().class,
    before = request.before or {}, before_t = request.at, reason = request.reason or reason }
  if not request.before then row.reason = row.reason or "no pre-claim snapshot from this send" end
  if request.class and request.class ~= row.class then row.reason = row.reason or "class changed" end
  pending[#pending + 1] = row
  s.poolClaims = pending
  return row
end

local function finishClaims(s)
  if not s.poolClaims then return nil, "no claim waiting for vitals" end
  -- inTower() includes the leave grace period for death logs. It is too broad for pool samples.
  local inside = ataxiaBasher and ataxiaBasher.inMnemosyne and not s.paused
  local after = inside and maxSnapshot() or {}
  for _, row in ipairs(s.poolClaims or {}) do
    row.after, row.dt = after, now() - row.claim_t
    if not inside then row.reason = row.reason or "outside tower" end
    if row.dt < 0 or row.dt > 2 then row.reason = row.reason or "next vitals outside 2 s" end
    if not row.before_t or row.claim_t - row.before_t > 2 or row.claim_t < row.before_t then
      row.reason = row.reason or "no recent pre-claim vitals"
    end
    if row.class ~= who().class then row.reason = row.reason or "class changed" end
    write(s, "claim_pools", row)
  end
  s.poolClaims = nil
end

clearClaimState = function(s, reason)
  -- Flush rejected confirmations before the lifecycle row closes the wade. Never invent an after-snapshot.
  local pending = s.poolClaims or {}
  s.poolClaims, s.claimRequests, s.pending, s.pendingMax, s.pendingMaxAt = nil, nil, nil, nil, nil
  s.promptMax, s.promptMaxAt, s.promptClass, s.killPools = nil, nil, nil, nil
  for _, row in ipairs(pending) do
    row.reason, row.after, row.dt = row.reason or reason, {}, now() - row.claim_t
    write(s, "claim_pools", row)
  end
end

local function unconfirmedClaims(s)
  local requests = s.claimRequests or (s.pending and { { name = s.pending } }) or {}
  for _, p in ipairs(requests) do write(s, "claim", { n = s.n, b = p.name, ok = false }) end
  s.claimRequests, s.pending = nil, nil
end

local function confirmedRequest(s)
  local requests = s.claimRequests or {}
  -- 004 supplies the same queue object at send time. No name/time matching and no prompt fallback.
  local queued = ataxiaTemp and ataxiaTemp.mnemClaims and ataxiaTemp.mnemClaims[1]
  if queued then
    for i, p in ipairs(requests) do
      if p.queued == queued then return table.remove(requests, i) end
    end
    return { name = queued.name or queued.text }, "no pre-claim snapshot for this queued request"
  end
  if requests[1] and not requests[1].queued then return table.remove(requests, 1) end
  return { name = "?" }, "no queued request"
end

local function newRip(s, partial)
  local M = ataxia and ataxia.mnemosyne
  local held = {}
  for name, value in pairs((M and M._heldBoons and M._heldBoons()) or {}) do
    if value then held[name] = true end
  end
  s.rip = {
    n = s.n, t0 = now(), partial = partial or nil, waves = 0, spawn = {}, kills = {}, nk = 0,
    mixClass = who().class, mixHeld = held,
    hit = {}, din = 0, dodge = 0, focus = 0, focusx = 0, srcs = 0, tac = {}, refused = {}, deaths = 0, limb = {}, aff = {}, hid = 0,
    out0 = tonumber(bashStats and bashStats.totalDamage) or 0,
    cbt0 = tonumber(bashStats and bashStats.combatTime) or 0,
    out = newOut(held),
    revel = { lines = 0, cured = 0, none = 0, affs = {} },
    pools = {}, poolClock = number(bashStats and bashStats.combatTime),
    tireless = { wp = 0, ep = 0, kills = 0, wpKills = 0, epKills = 0 },
    thirst = { deficit = 0, kills = 0 },
  }
  for _, key in ipairs(POOLS) do s.rip.pools[key] = { low = false, below90 = 0, observed = 0 } end
  s.killPools = poolSnapshot()
  samplePools(s.rip, s.killPools)
  s.revelRemoves, s.revelOpen = nil, nil -- a remove or a waiting line belongs only to the ripple in which it arrived
  s.blk, s.lastAtk = nil, nil      -- a block that was open at the screen belongs to no ripple
  s.pick, s.pickAt, s.rounds = nil, nil, nil
  return s.rip
end

-- The running ripple. nil between the boon screen and GO!: what lands there belongs to no wave.
local function rip(s)
  if s.between or not inTower() then return nil end
  return s.rip or newRip(s, true)
end

local function grown(cur, base)      -- a counter that can be reset under us
  cur = tonumber(cur) or 0
  return cur >= base and cur - base or cur
end

-- The ripple's numbers for one affliction: { landed, stopped, seconds }.
local function affRow(r, name)
  r.aff[name] = r.aff[name] or { 0, 0, 0 }
  return r.aff[name]
end

local function affHeld(r, name, since, till)
  local sec = till - math.max(since, r.t0)
  if sec > 0 then local a = affRow(r, name); a[3] = a[3] + sec end
end

local function finish(s, done, at)
  local r = s.rip
  s.rip = nil
  s.revelRemoves, s.revelOpen = nil, nil
  if not r then return end
  for name, since in pairs(s.aff) do affHeld(r, name, since, at or now()) end
  local hit = {}
  for key, h in pairs(r.hit) do hit[#hit + 1] = { h.who, h.kind, h.n, h.sum, h.max } end
  table.sort(hit, function(a, b)
    if a[4] ~= b[4] then return a[4] > b[4] end   -- never `x ~= y and x > y or ...`: a smaller sum then falls through to the names
    return a[1] .. a[2] < b[1] .. b[2]
  end)
  local cbt = grown(bashStats and bashStats.combatTime, r.cbt0)
  samplePools(r)
  local out = r.out
  -- NO COST LINE, NO ATTACKS (review of v4.7.610): an attack closes on "Equilibrium used" / "Balance used", which the game prints
  -- only with CONFIG SEEBALANCES (`aconfig seebalances on`; the package default is off). Without it every damage row reads as
  -- passive. Keep `out` only when it must carry tagged line counts, and exclude it from attack analysis.
  local noCosts = out and not out.cost and (next(out.pas) or next(out.dmg))
  if noCosts then
    local tagged = false
    for boon in pairs(out.procs) do
      local row = R.BOON_LINES[boon]
      if row and lineCounted(boon, row) then tagged = true; break end
    end
    -- Preserve line counts without inventing attacks. recorded() already excludes damage-only
    -- offence rows; boon_lines() reads these counters independently of attack coverage.
    if not tagged then out = nil end
  end
  if out then out.sec, out.npk, out.cost = cbt, nil, nil end
  -- 014 reads these completed rows immediately, before a report can update insights.json.
  -- Keep the boons from the START of the ripple: a claim on its closing screen changes the next attack.
  -- Session-only, and reset by a fresh start/end. A paused run keeps its rows; 014 counts a resumed ripple once.
  if out and not noCosts and not r.partial and not r.noMix and (at or now()) > r.t0 then
    s.mixRows = s.mixRows or {}
    s.mixRows[#s.mixRows + 1] = { n = r.n or s.n, class = r.mixClass, held = r.mixHeld,
      out = { atk = out.atk, cdmg = out.cdmg, pdmg = out.pdmg, dmg = out.dmg, pas = out.pas } }
  end
  write(s, "rip", {
    n = r.n or s.n, sec = (at or now()) - r.t0, done = done, partial = r.partial, waves = r.waves,
    spawn = r.spawn[1] and r.spawn or nil, boss = r.boss, kills = next(r.kills) and r.kills or nil, nk = r.nk,
    hit = hit[1] and hit or nil, din = r.din, dodge = r.dodge, focus = r.focus, focusx = r.focusx, minhp = r.minhp, deaths = r.deaths,
    dout = grown(bashStats and bashStats.totalDamage, r.out0),
    cbt = cbt, pools = poolRows(r), tireless = r.tireless, thirst = r.thirst, poolClass = r.mixClass,
    tac = next(r.tac) and r.tac or nil, refused = next(r.refused) and r.refused or nil,
    limb = next(r.limb) and r.limb or nil, aff = next(r.aff) and r.aff or nil, hid = r.hid, out = out, revel = r.revel,
  })
end

-- ---------------------------------------------------------------------------
-- Lifecycle (mnemosyne/004 and triggers 001, 006, 009, 016)
-- ---------------------------------------------------------------------------
entry("onStart", function(s, paused)
  s.paused = nil
  if s.rip then finish(s, false) end
  if not paused then s.mixRows = {} end
  clearClaimState(s, "wade started before next vitals")
  s.n, s.offer, s.pending, s.between, s.heldKey, s.statN = nil, nil, nil, true, nil, nil
  s.beat, s.known = (not paused) and 0 or nil, nil   -- the ripple beaten before this screen; a status since it?
  local coin
  if ataxiaGoWade_coinLeft and ataxiaGoWade and ataxiaGoWade.data and ataxiaGoWade.data.coin then
    local ok, left = pcall(ataxiaGoWade_coinLeft)
    if ok and (tonumber(left) or 0) > 0 then coin = tostring(ataxiaGoWade.data.coin.result or "unknown") end
  end
  write(s, "start", { paused = paused and true or false, coin = coin, who = who() })
  R.notice()
  R.news()
end)

entry("onPause", function(s)
  finish(s, false)
  clearClaimState(s, "wade paused before next vitals")
  s.paused, s.between = true, true   -- what still lands before we are out is no ripple
  write(s, "pause", { n = s.n })
end)

entry("onThreads", function(s, n) s.threads = tonumber(n) end)

entry("onEnd", function(s)
  s.leaving = nil
  finish(s, false)
  clearClaimState(s, "wade ended before next vitals")
  write(s, "end", { n = s.n, threads = s.threads, who = who() })
  s.mixRows = {}
  s.n, s.offer, s.pending, s.between, s.threads = nil, nil, nil, nil, nil
end)

-- The basher says that we are out, with no end line. After a pause that is sure. Without one it can be wrong, in the
-- middle of a fight: on 2026-12-03 a SURVEY that we sent while stunned had no answer, the flag went off, and the tower
-- killed us 45 s later. That death must be in the log: the wade stays open for R.LEAVE_WAIT seconds.
entry("onLeft", function(s)
  if not s.n then return end
  if s.leaveT then pcall(killTimer, s.leaveT) end
  s.leaving, s.outAt = true, now()
  if s.paused or not tempTimer then return R.leave() end
  s.leaveT = tempTimer(R.LEAVE_WAIT, function() s.leaveT = nil; R.leave() end)
end)

entry("leave", function(s)
  s.leaving = nil
  clearClaimState(s, "left tower before next vitals")
  if not s.n or (ataxiaBasher and ataxiaBasher.inMnemosyne) then return nil, "no open wade outside tower" end
  finish(s, false, s.outAt)
  write(s, "left", { n = s.n })
  if not s.paused then s.mixRows = {} end -- the wade is over; a paused run keeps its rows for its resume (review of vNEXT)
  s.n, s.between = nil, nil
end)

-- The WADE STATUS block: the ripple row opens it, the rest fills s.row, one row is written.
entry("onRipple", function(s, n)
  n = tonumber(n)
  if not n then return end
  if s.rip and s.rip.n and s.rip.n ~= n and not s.rip.guess then finish(s, n > s.rip.n) end
  s.n, s.known = n, true
  if s.rip and (s.rip.guess or not s.rip.n) then s.rip.n, s.rip.guess = n, nil end
  s.row = {}
  if s.rowT then pcall(killTimer, s.rowT) end
  s.rowT = tempTimer and tempTimer(R.STATUS_WAIT, function() s.rowT = nil; R.writeStatus() end)
  -- STAT costs no balance. Once per R.STAT_EVERY ripples, and only while a wave is on: at the boon
  -- screen the contemplate captures own the next lines.
  if s.rip and not s.between and (not s.statN or n - s.statN >= R.STAT_EVERY) then
    s.statN = n
    if send then send("stat") end
  end
end)

entry("onStatusRow", function(s, label, value)
  local key = ({ ["Denizen levels increased by"] = "dlevel", ["Denizen speed increased by"] = "dspeed",
                 Rerolls = "rerolls", Reward = "reward", Objective = "objective" })[label]
  if key and inTower() then s.row[key] = tonumber(value) or tostring(value):match("^%s*(.-)%s*$") end
end)

entry("onAffixes", function(s, list)
  local out = {}
  for _, a in ipairs(list or {}) do if a.name then out[#out + 1] = a.name end end
  table.sort(out)
  s.row.affixes = out[1] and out or nil
end)

entry("writeStatus", function(s)
  if not s.n then return end
  local M = ataxia and ataxia.mnemosyne or {}
  local run, row = M.run or {}, s.row
  local boss = run.boss
  if s.rip then s.rip.boss = boss end
  row.n, row.lives, row.prog, row.boss = s.n, run.lives, run.waveProgress, boss
  row.stilled = type(run.stilled) == "table" and run.stilled.secs or nil
  row.go = (s.rip and not s.between) and true or false
  row.auto = (M.explore and M.explore.on) and true or false
  row.run = M.history and tonumber(M.history.run) or nil
  row.who = who()
  s.row = {}
  write(s, "status", row)
end)

entry("onGo", function(s, spawn)
  if not inTower() then return end
  unconfirmedClaims(s)
  -- No status since the boon screen (with no tracker token nobody asks for one there): s.n is still the ripple
  -- that we beat, so this is the next one. The status of this ripple corrects a wrong guess.
  local guess = s.between and not s.known
  if guess then s.n = s.beat and s.beat + 1 or nil end
  s.between, s.beat = false, nil
  local r = s.rip
  if not r or (r.partial and r.waves == 0 and r.nk == 0 and r.din == 0) then r = newRip(s) end -- that one was the boon screen
  r.guess = (guess and r.waves == 0) or nil
  r.goAt = now() -- each GO is the only start of the Ankh attribution window
  r.waves = r.waves + 1
  if type(spawn) == "string" and spawn ~= "" then
    r.spawn[#r.spawn + 1] = spawn
    local w = R.insights().waves
    w = type(w) == "table" and w[spawn]
    if type(w) == "string" then say(w) end
  end
end)

-- ---------------------------------------------------------------------------
-- Boons
-- ---------------------------------------------------------------------------
entry("onScreen", function(s)          -- the boon screen: the wave is over
  if not s.between then s.beat, s.known = (s.rip and s.rip.n) or s.n, nil end
  s.between = true      -- before finish: a fault there must not leave us in the old ripple
  if s.rip then finish(s, true) end
  R.news()
end)

entry("onOffer", function(s, list)
  local names = {}
  for _, b in ipairs(list or {}) do if b.name then names[#names + 1] = b.name end end
  if #names == 0 then return end
  s.offer = names
  write(s, "offer", { n = s.n, at = s.beat, b = names })
end)

-- The command was sent. The game's own line (trigger 077) makes it a claim.
entry("onClaim", function(s, name, queued)
  if type(name) ~= "string" then return nil, "claim name is not text" end
  name = name:gsub("^%s+", ""):gsub("%s+$", "")
  if name == "" then return nil, "blank claim name" end
  if not inTower() then return nil, "outside tower" end
  local M = ataxia and ataxia.mnemosyne
  local full = queued and (queued.name or name) or (M and M._resolveClaim and M._resolveClaim(name, s.offer))
  interruptClaims(s)
  s.claimRequests = s.claimRequests or {}
  s.claimRequests[#s.claimRequests + 1] = { name = full or name, before = maxSnapshot(), at = now(), class = who().class, queued = queued }
end)

-- The parser calls this before removing a refusal or a timed-out request from its queue.
entry("onClaimRefused", function(s)
  local queued = ataxiaTemp and ataxiaTemp.mnemClaims and ataxiaTemp.mnemClaims[1]
  for i, request in ipairs(s.claimRequests or {}) do
    if request.queued == queued then table.remove(s.claimRequests, i); return true end
  end
  return nil, "no matching claim request"
end)

entry("onClaimed", function(s)
  if not inTower() then return nil, "outside tower" end
  local request, reason = confirmedRequest(s)
  local p = claimSnapshot(s, request, reason)
  write(s, "claim", { n = s.n, at = s.beat, b = request.name, ok = true,
    before = p.before, before_t = p.before_t, class = p.class })
  s.pending, s.pendingMax, s.pendingMaxAt = nil, nil, nil
end)

-- The boon bands trial (014): one row a screen that the advisor judged. arm = the band ranking was on; band / today = the name
-- that the band ranking and today's sort recommend (nil: no clean pick); how = "trial" (the wade's drawn arm) or "setting".
-- The pick is the claim row of the same screen (tools/wade_db.py joins them).
entry("onBand", function(s, arm, band, today, how)
  -- No inTower() check, as onOffer: the first screen can come before the basher's tower flag. 014 sends it only in a wade.
  write(s, "band", { n = s.n, at = s.beat, arm = arm and true or false, band = band, today = today, how = how })
end)

entry("onGranted", function(s, name)
  if not inTower() then return nil, "outside tower" end
  local p = claimSnapshot(s, { name = tostring(name) }, "combo grant has no send snapshot")
  write(s, "claim", { n = s.n, at = s.beat, b = tostring(name), ok = true, how = "combo",
    before = p.before, before_t = p.before_t, class = p.class })
end)

-- A row of the BOONS list: what we hold, by the game's own account. One row for the whole list.
entry("onHeldRow", function(s, name, echoes, rarity)
  if not inTower() then return end
  s.held = s.held or {}
  s.held[#s.held + 1] = { tostring(name), tonumber(echoes) or 1, tostring(rarity) }
  if s.heldT then pcall(killTimer, s.heldT) end
  s.heldT = tempTimer and tempTimer(1, function() s.heldT = nil; R.writeHeld() end)
end)

entry("writeHeld", function(s)
  local held = s.held
  s.held = nil
  if not (held and held[1]) then return end
  local key = enc(held)
  if key == s.heldKey then return end    -- the same list read again
  s.heldKey = key
  write(s, "held", { n = s.n, b = held })
end)

entry("onStats", function(s)
  if not inTower() then return end
  if s.statT then pcall(killTimer, s.statT) end
  s.statT = tempTimer and tempTimer(0.5, function() s.statT = nil; R.writeStats() end)
end)

entry("writeStats", function(s)
  local c = ataxiaTemp.charStats
  if type(c) ~= "table" then return end
  write(s, "stat", { n = s.n, str = c.strength, dex = c.dexterity, con = c.constitution, int = c.intelligence })
end)

-- ---------------------------------------------------------------------------
-- The fight
-- ---------------------------------------------------------------------------
local function trim(list, keep, age)
  local t = now()
  while list[1] and (#list > keep or t - list[1][1] > age) do table.remove(list, 1) end
end

entry("onKill", function(s, name)
  local r = rip(s)
  if not r then return nil, "no active ripple" end
  local key = (ataxiaBasher_mobKey and ataxiaBasher_mobKey(name)) or "?"
  r.kills[key] = (r.kills[key] or 0) + 1
  r.nk = r.nk + 1
  if not r.tireless then return nil, "ripple began before resource recording" end
  -- GMCP precedes the attack text (see onSent). Use the last completed prompt, not the post-kill refill.
  -- Several kills before one prompt share a sample: these are useful-refill estimates, not observed procs.
  local pre = s.killPools or {}
  r.tireless.kills = r.tireless.kills + 1
  for _, pool in ipairs({ "wp", "ep" }) do
    if pre[pool] then
      r.tireless[pool] = r.tireless[pool] + math.min(2, math.max(0, 100 - pre[pool])) -- 010 Tireless
      r.tireless[pool .. "Kills"] = r.tireless[pool .. "Kills"] + 1
    end
  end
  if pre.mp then
    -- 010 Thirst for Power: damage ABOVE 90% mana; no refill amount is stated.
    r.thirst.deficit = r.thirst.deficit + math.max(0, 100 - pre.mp)
    r.thirst.kills = r.thirst.kills + 1
  end
end)

-- What is in the room, what is on us and what we have up: read by a hit (snapshot) and by a death outside the tower.
local function denAff()
  local den, aff = {}, {}
  for _, name in pairs((ataxia and ataxia.denizensHere) or {}) do
    if type(name) == "string" then den[name] = (den[name] or 0) + 1 end
  end
  for a, v in pairs((ataxia and ataxia.afflictions) or {}) do
    if v and v ~= 0 and a ~= "unknown" then aff[#aff + 1] = tostring(a) end   -- 004 leaves a cured stack at 0
  end
  table.sort(aff)
  return den, aff
end

-- The names in ataxia.defences that are up, sorted. nil when the table is absent.
local function defsUp()
  local d = ataxia and ataxia.defences
  if type(d) ~= "table" then return nil end
  local out = {}
  for name, v in pairs(d) do if v then out[#out + 1] = tostring(name) end end
  table.sort(out)
  return out
end

local function vital(key)
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  return tonumber(type(v) == "table" and v[key] or nil)
end

local function snapshot(s)
  local t = now()
  if s.snap and t - s.snap.t < R.SNAP_GAP then return end
  local den, aff = denAff()
  local room = gmcp and gmcp.Room and gmcp.Room.Info
  s.snap = { t = t, den = den, aff = aff, room = room and room.name, defs = defsUp(), mp = vital("mp"),
             shield = (ataxia and ataxia.defences and ataxia.defences.shield) and true or false }
end

-- "Health lost: 1488 (physical cutting)." -- the attacker is the one denizen that the line before
-- it names (basher/001, the shield-safe ledger's own reading). With none, the line itself is the
-- source, digits masked: that is how a room hazard or an affix shows up by name.
entry("onHit", function(s, amount, kind)
  local r = rip(s)
  amount = tonumber(amount) or 0
  if not r or amount <= 0 then return end
  kind = tostring(kind or "?"):lower()
  local text = ataxiaBasher_attackLineBefore and ataxiaBasher_attackLineBefore()
  local src = ataxiaBasher_shieldHitWho and ataxiaBasher_shieldHitWho(text or "")
  if not src then
    src = text and ("~" .. text:gsub("%d+", "#"):sub(1, 60)) or "?"
    if not r.hit[src .. "|" .. kind] then
      if r.srcs >= R.MAX_SOURCE then src = "?" else r.srcs = r.srcs + 1 end
    end
  end
  local key = src .. "|" .. kind
  local h = r.hit[key]
  if not h then h = { who = src, kind = kind, n = 0, sum = 0, max = 0 }; r.hit[key] = h end
  h.n, h.sum, h.max = h.n + 1, h.sum + amount, math.max(h.max, amount)
  r.din = r.din + amount
  s.hits[#s.hits + 1] = { now(), amount, kind, src, text and text:sub(1, 110) or nil }
  trim(s.hits, R.MAX_HITS, R.TAIL)
  snapshot(s)
end)

-- OUR HITS (the header). Every damage row and every prompt comes here, so each entry does a few table reads and no string work
-- beyond the row's own type. The block of rows since the last cost line or prompt is s.blk = { sum, dmg = { type = n }, tier }.

-- The multiplier of a crit line by its words (HELP 13.8; trigger 334 counts the same words). Plane-razing is not in HELP 13.8:
-- 64 is our assumption (kb/mechanics/critical-hits.md).
local TIERS = { { "plane", 64 }, { "shattering", 32 }, { "annihilating", 16 }, { "obliterating", 8 }, { "crushing", 4 } }
function R.critTier(text)
  local low = tostring(text or ""):lower()
  for _, t in ipairs(TIERS) do if low:find(t[1], 1, true) then return t[2] end end
  return 2
end

local function block(s)
  local b = s.blk
  if not b then b = { sum = 0, dmg = {} }; s.blk = b end
  return b
end

-- "Damage dealt: 842 (electricity)." (trigger 350)
entry("onDealt", function(s, amount, kind)
  local r = rip(s)
  amount = tonumber(amount) or 0
  if not (r and r.out) or amount <= 0 then return end
  local b = block(s)
  kind = tostring(kind or "?"):lower()
  b.sum = b.sum + amount
  b.dmg[kind] = (b.dmg[kind] or 0) + amount
end)

-- "You have scored a CRUSHING CRITICAL hit!" (trigger 334): it comes before the damage rows of its attack. The first line of
-- each tier in a session is kept as the game wrote it: our own logs lack it (334 deletes the line while the basher is on).
entry("onCrit", function(s, text)
  local r = rip(s)
  if not (r and r.out) then return end
  local tier = R.critTier(text)
  local b = block(s)
  if not b.tier or tier > b.tier then b.tier = tier end
  s.critSeen = s.critSeen or {}
  local key = tostring(tier)
  if not s.critSeen[key] then
    s.critSeen[key] = true
    r.out.lines[key] = tostring(text):sub(1, 120)
  end
end)

-- THE PICK OF AN ATTACK IS STAMPED WHEN ITS COMMAND RUNS, not when its round is sent (review of v4.7.610). GMCP comes before
-- the text of its packet, so a round that the vitals start is sent before the rows of the attack that is landing; with
-- equilibrium down, `queue addclearfull` runs it only at the next equilibrium. So: a round sent with equilibrium and balance up
-- (gmcp.Char.Vitals) labels at once, as the game runs it at once; every round also waits in `s.rounds` for the game's
-- "[System]: Running queued <kind> command: <CMD>" (clean-up/001; kb/raw/live/shield-touch-prone_2026-11-24.txt:27), which
-- labels it when CMD is the last command of its chain (the attack). The queue runs in order: the first match wins, and the
-- rounds before it are done. A label older than R.PICK_TTL seconds is dropped. With the decision log off no round comes: `other`.

-- The command of a chain that the game runs last: "queue addclearfull freestand stand;wield left staff1;;cast quake" -> "cast
-- quake"; "CAST QUAKE" -> "cast quake"; of several sends (034 joins them with " + ") the last. nil for a text that 034 cut.
local function lastCmd(text)
  if type(text) ~= "string" or text:sub(-3) == "..." then return nil end
  local send
  for part in (text .. " + "):gmatch("(.-) %+ ") do if part:find("%S") then send = part end end
  local cmd
  for part in ((send or "") .. ";"):gmatch("([^;]*);") do if part:find("%S") then cmd = part end end
  if not cmd then return nil end
  cmd = cmd:lower():gsub("^%s*queue%s+add%a*%s+%S+%s+", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  return cmd ~= "" and cmd or nil
end
R.lastCmd = lastCmd

-- THE SEND SIDE OF A ROUND ALIAS (2026-12-07 review of the bash alias, F1). On the alias path a round sends
-- `setalias lvbash stand/<round>` and/or `queue add free lvbash` (ataxia/003), and the run line says LVBASH, which
-- onRan maps to the chain through ataxia_roundRan. The send side must name the same chain, or no alias round ever
-- gets its pick: a `setalias lv<x> <body>` is its body, a queue line that names our alias is its text
-- (ataxia_roundSentText), with `/` read as `;`. Any other send is left as it is.
local function aliasSent(sent)
  if type(sent) ~= "string" or sent:sub(-3) == "..." then return sent end
  local parts = {}
  for part in (sent .. " + "):gmatch("(.-) %+ ") do
    local body = part:match("^%s*[Ss][Ee][Tt][Aa][Ll][Ii][Aa][Ss]%s+[Ll][Vv]%a+%s+(.+)$")
    if body then
      part = (body:gsub("/", ";"))
    elseif type(ataxia_roundSentText) == "function" then
      local text = ataxia_roundSentText(part)
      if text ~= part and type(text) == "string" then part = (text:gsub("/", ";")) end
    end
    parts[#parts + 1] = part
  end
  return table.concat(parts, " + ")
end

-- A basher round that sent (misc_scripts/034, at the close of its frame): its pick and what it sent.
entry("onRound", function(s, pick, sent)
  pick = tostring(pick or ""):sub(1, 40)
  if pick == "" then return end
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  if type(v) == "table" and tostring(v.eq) == "1" and tostring(v.bal) == "1" then s.pick, s.pickAt = pick, now() end
  local cmd = lastCmd(aliasSent(sent))
  if not cmd then return end
  local rs = s.rounds or {}
  s.rounds = rs
  local last = rs[#rs]
  if last and last.cmd == cmd and last.pick == pick then last.at = now(); return end   -- a repeat while it waits: one round
  rs[#rs + 1] = { pick = pick, cmd = cmd, at = now() }
  if #rs > R.MAX_ROUNDS then table.remove(rs, 1) end
end)

-- "[System]: Running queued freestand command: STAFFCAST HORRIPILATION AT BOULDEN" (clean-up/001, after queue_Scan).
entry("onRan", function(s, ran)
  local rs = s.rounds
  if type(rs) ~= "table" or not rs[1] then return end
  if type(ataxia_roundRan) == "function" then ran = ataxia_roundRan(ran) end   -- a round alias names its chain (ataxia/003)
  local cmd = lastCmd(ran)
  if not cmd then return end
  for i = 1, #rs do
    if rs[i].cmd == cmd then
      s.pick, s.pickAt = rs[i].pick, now()
      for _ = 1, i do table.remove(rs, 1) end
      return
    end
  end
end)

-- "Equilibrium used: 1.56s." / "Balance used: 2.8s." (trigger Recovery Used): the block so far is one attack, if it did damage.
entry("onUsed", function(s, which)
  local b = s.blk
  s.blk, s.lastAtk = nil, nil
  local r = rip(s)
  local o = r and r.out
  if not o then return end
  o.cost = true                  -- the game prints cost lines (CONFIG SEEBALANCES): finish keeps this ripple's `out`
  if not b or b.sum <= 0 then return end
  o.atk = o.atk + 1
  if not (ataxiaBasher and ataxiaBasher.enabled) then o.nb = (o.nb or 0) + 1 end
  -- Its procs, once each (onProc); a proc line after this cost line and before the prompt is this attack's too.
  for boon in pairs(b.procs or {}) do o.procs[boon] = (o.procs[boon] or 0) + 1 end
  s.lastAtk = b.procs or {}
  if which == "Balance" then o.bal = o.bal + 1 else o.eq = o.eq + 1 end
  for k, v in pairs(b.dmg) do o.dmg[k] = (o.dmg[k] or 0) + v end
  if b.tier then
    local key = tostring(b.tier)
    o.crit, o.cdmg = o.crit + 1, o.cdmg + b.sum
    o.tier[key] = (o.tier[key] or 0) + 1
  else
    o.pdmg = o.pdmg + b.sum
  end
  if s.pick and now() - (tonumber(s.pickAt) or 0) > R.PICK_TTL then s.pick = nil end   -- no round ran lately
  local name = s.pick or "other"
  if not o.pk[name] and o.npk >= R.MAX_PICKS then name = "other" end
  local p = o.pk[name]
  if not p then p = { 0, 0, 0 }; o.pk[name] = p; o.npk = o.npk + 1 end
  p[1], p[2], p[3] = p[1] + 1, p[2] + b.sum, p[3] + (b.tier and 1 or 0)
end)

-- The prompt (trigger 318): damage with no cost line before it was passive.
entry("closePrompt", function(s)
  local b = s.blk
  s.blk, s.lastAtk = nil, nil
  if not b or b.sum <= 0 then return end
  local r = rip(s)
  local o = r and r.out
  if not o then return end
  for k, v in pairs(b.dmg) do o.pas[k] = (o.pas[k] or 0) + v end
  if b.tier then o.pcrit = o.pcrit + 1 end
end)

-- A boon's line (R.BOON_LINES). Kill/cure/ripple kinds count every held line directly.
-- The proc kind keeps ONE PROC PER BOON PER ATTACK (review of v4.7.610: Sharp Mind printed 3 lines in one
-- stormhammer, the Cleave line 43 in 42 attacks). The line is held in the open block and counts once when a cost line closes the
-- block as an attack (onUsed), or at once when it comes after that cost line and before the prompt (the same attack). A proc in a
-- passive block (the culling blade, a battlerage strike) is not counted. So `procs` is the number of our attacks in which the boon
-- fired, at most `atk`. Baron's Bro's line wraps into two rows, a pattern each: one block, one proc.
entry("onProc", function(s, boon)
  local row = type(boon) == "string" and R.BOON_LINES[boon]
  if not row then return nil, "unknown boon line" end
  if R.PROC_UNCAPTURED[boon] then return nil, "boon line is uncaptured" end
  local r = rip(s)
  if not (r and r.out) then return nil, "no counted ripple" end
  if lineCounted(boon, row) then
    if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return nil, "outside tower" end
    if not (r.mixHeld and r.mixHeld[boon]) then return nil, "boon not held at ripple start" end
    if r.out.procs[boon] == nil then return nil, "ripple began before this counter" end
    if boon == "Ankh's Blessing" then
      local age = r.goAt and now() - r.goAt
      if not age or age < 0 or age > R.ANKH_WINDOW then return nil, "outside Ankh GO window" end
    end
    r.out.procs[boon] = r.out.procs[boon] + 1
    return true
  end
  if row.kind ~= "proc" then return nil, "boon uses its own counter entry" end
  local a = s.lastAtk
  if a and not s.blk then
    if a[boon] then return nil, "already counted in this attack" end
    a[boon] = true; r.out.procs[boon] = (r.out.procs[boon] or 0) + 1
    return true
  end
  local b = block(s)
  b.procs = b.procs or {}
  b.procs[boon] = true
  return true
end)

-- "Foresight alerts you to an imminent assault, and by the moon's will, the attack no longer is." (Oracle, highlighting/079): an
-- attack against us that the boon stopped. Between the boon screen and GO! (no ripple) it is no one's.
entry("onForesight", function(s)
  local r = rip(s)
  if r then r.dodge = (r.dodge or 0) + 1 end
end)

-- "You focus your mind intently on curing your mental maladies." (balances/009): one FOCUS. "Your intense focus lifts another malady
-- from your mind." (highlighting/080): the extra cure of Sohtanate's Suffering. Captured 2026-11-20 (kb/raw/logs/
-- 2026-11-20_mnemosyne-nightmare-death.txt:103-105, :197-199). Between the boon screen and GO! they count for no ripple.
entry("onFocus", function(s)
  local r = rip(s)
  if r then r.focus = (r.focus or 0) + 1 end
end)

entry("onFocusExtra", function(s)
  local r = rip(s)
  if r then r.focusx = (r.focusx or 0) + 1 end
end)

-- Every prompt: retain the pre-kill vitals for the next packet, then close any outgoing attack block.
entry("onPrompt", function(s)
  if not inTower() then return nil, "outside tower" end
  s.killPools = poolSnapshot()
  if s.blk or s.lastAtk then return R.closePrompt() end
  return true
end)

-- A parry (trigger 027), a hit with limb damage (the event of self_limb_tracking/002) and a broken limb (trigger
-- 038). A parry can stop only a hit that is aimed at a body part: aim + parry is the most that parrying can do.
entry("onLimb", function(s, what, limb)
  local r = rip(s)
  if not r or type(limb) ~= "string" then return end
  local function add(k) r.limb[k] = r.limb[k] or {}; r.limb[k][limb] = (r.limb[k][limb] or 0) + 1 end
  add(what)
  local p = ataxia and ataxia.parrying
  if what ~= "parry" and type(p) == "table" and p.limb == limb then add("through") end
end)

-- What the tower gives us. The game reports each affliction by name (GMCP), and all of them after a DIAGNOSE: that is how a
-- hidden venom gets its name. The table is kept outside the tower too: one that ends there must not run on in the next wade.
local NO_AFF = { [""] = true, blindness = true, deafness = true, insomnia = true, deathsickness = true } -- defences, and the price of a death

-- Revel's text names no affliction (kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt:91,103,842).
-- ONE owner of ordered removes: this module's existing exact gmcp.Char.Afflictions.Remove handler below. 004 lostAff's
-- ataxiaTemp.lostAt is only the latest stamp per name: it loses repeats and cannot supply arrival order.
-- 0.25 s is a pairing allowance, not a game cooldown, and it works in both orders: .claude/AGENTS.md ("Do not depend on the
-- order of GMCP and text") saw GMCP first in one log but does not guarantee it. A line waits for a later remove (revelOpen).
-- UNVERIFIED until a live check. Other cures or stack changes
-- within the window can be misattributed. `none` includes missing/late GMCP; it does not prove a kill with no affliction.
local REVEL_WINDOW, REVEL_KEEP = 0.25, 32 -- bounded session buffer; this cap is an implementation limit, not a game fact

-- `wadelog revel on|off` (live check 85): one debug line per counted remove and per Revel line, with the client
-- time in ms, so a Mudlet log shows each pair, its gap, and the removes that another cure made. Session only
-- (ataxiaTemp): it is a proof tool, never left on by a saved setting. It changes no count.
local function revelClock(t)
  return os.date("%H:%M:%S", math.floor(t)) .. string.format(".%03d", math.floor((t % 1) * 1000))
end
local function revelEcho(t, msg)
  if not (ataxiaTemp and ataxiaTemp.revelEcho) then return end
  local text = "Revel " .. revelClock(t) .. " " .. msg
  if leviDebug then leviDebug("wade", text) elseif ataxiaEcho then ataxiaEcho(text) end
end

local function revelRemove(s, raw)
  if type(raw) ~= "string" or raw == "" then return nil, "remove has no name" end
  local r = s.rip
  if s.between or not inTower() or not (r and r.revel) then
    s.revelRemoves, s.revelOpen = nil, nil
    return nil, "no counted ripple"
  end
  -- The same normalisation as 004 lostAff: the shared stack name, otherwise the lower-case raw name.
  local name = (ataxia_stackAff and ataxia_stackAff(raw)) or raw:lower()
  if NO_AFF[name] then return nil, "not an affliction" end
  local t = now()
  -- The other order: a line that found no remove waits REVEL_WINDOW for one that comes after it.
  local open = s.revelOpen
  while open and open[1] and t - open[1] > REVEL_WINDOW do table.remove(open, 1) end
  if open and open[1] and t - open[1] >= 0 and t - open[1] <= REVEL_WINDOW then
    revelEcho(t, string.format("remove %s: paired with the line %.3f s before", name, t - open[1]))
    table.remove(open, 1)
    local v = r.revel
    v.none, v.cured = v.none - 1, v.cured + 1
    v.affs[name] = (v.affs[name] or 0) + 1
    return true
  end
  s.revelRemoves = s.revelRemoves or {}
  local list = s.revelRemoves
  while list[1] and (t - list[1].t > REVEL_WINDOW or #list >= REVEL_KEEP) do table.remove(list, 1) end
  list[#list + 1] = { t = t, aff = name }
  revelEcho(t, "remove " .. name .. ": no line waiting; kept " .. REVEL_WINDOW .. " s for one")
end

entry("onRevel", function(s)
  local r = s.rip
  if s.between or not inTower() or not (r and r.revel) then
    s.revelRemoves, s.revelOpen = nil, nil
    return nil, "no counted ripple"
  end
  local v, list, t = r.revel, s.revelRemoves or {}, now()
  v.lines = v.lines + 1
  while list[1] and t - list[1].t > REVEL_WINDOW do table.remove(list, 1) end
  for i, removed in ipairs(list) do
    local age = t - removed.t
    if age >= 0 and age <= REVEL_WINDOW then
      table.remove(list, i) -- exactly one unused remove, oldest first; two kill lines in a packet stay separate
      revelEcho(t, string.format("line: paired with remove %s %.3f s before", removed.aff, age))
      v.cured = v.cured + 1
      v.affs[removed.aff] = (v.affs[removed.aff] or 0) + 1
      return true
    end
  end
  v.none = v.none + 1
  s.revelOpen = s.revelOpen or {}
  local open = s.revelOpen
  while open[1] and (t - open[1] > REVEL_WINDOW or #open >= REVEL_KEEP) do table.remove(open, 1) end
  open[#open + 1] = t -- a remove that comes after it can still pair
  revelEcho(t, "line: no remove in the last " .. REVEL_WINDOW .. " s; waiting " .. REVEL_WINDOW .. " s for one")
  return nil, "no remove within the pairing window yet"
end)

local function affOn(s, name)
  if NO_AFF[name] or s.aff[name] then return end
  s.aff[name] = now()
  local restacked = s.restack[name] and now() - s.restack[name] < 0.2   -- "burning (1)" goes and "burning (2)" comes
  if s.rip and not restacked then local a = affRow(s.rip, name); a[1] = a[1] + 1 end
end

local function affOff(s, name)
  if s.aff[name] and s.rip then affHeld(s.rip, name, s.aff[name], now()) end
  s.aff[name] = nil
end

local function affName(raw)
  local low = tostring(raw or ""):lower()
  local base = low:gsub("%s*%(%d+%)$", "")
  return base, base ~= low
end

entry("onAffs", function(s, what)
  local g = gmcp and gmcp.Char and gmcp.Char.Afflictions and gmcp.Char.Afflictions[what]
  if type(g) ~= "table" then return end
  if what == "Add" then return affOn(s, (affName(g.name))) end
  if what == "Remove" then
    for _, raw in ipairs(g) do
      revelRemove(s, raw)
      local name, stack = affName(raw)
      affOff(s, name)
      s.restack[name] = stack and now() or nil
    end
    return
  end
  local here = {}
  for _, a in pairs(g) do if type(a) == "table" then here[(affName(a.name))] = true end end
  for name in pairs(here) do affOn(s, name) end
  local gone = {}
  for name in pairs(s.aff) do if not here[name] then gone[#gone + 1] = name end end
  for _, name in ipairs(gone) do affOff(s, name) end
end)

-- "Your immunity shields you from haemophilia." One line has no name in it ("...from that which would bring you harm.").
entry("onImmune", function(s, what)
  local r = rip(s)
  if not r then return end
  what = tostring(what or ""):lower()
  local a = affRow(r, what:find(" ", 1, true) and "not named" or what)
  a[2] = a[2] + 1
end)

entry("onHidden", function(s)
  local r = rip(s)
  if r then r.hid = r.hid + 1 end
end)

entry("onVitals", function(s)
  finishClaims(s) -- claims happen between ripples, and do not require a health reading
  local r = rip(s)
  if not r then return nil, "no active ripple" end
  samplePools(r, poolSnapshot())
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local hp, max = tonumber(v and v.hp), tonumber(v and v.maxhp)
  if not (hp and max and max > 0) then return nil, "no valid health vitals" end
  local pct = math.floor(hp / max * 100 + 0.5)
  if not r.minhp or pct < r.minhp then r.minhp = pct end
  local last = s.hp[#s.hp]
  if not last or last[2] ~= pct then
    s.hp[#s.hp + 1] = { now(), pct }
    trim(s.hp, 60, R.TAIL)
  end
end)

-- A choice or a refusal of the swarm ladder (009, S._why). The ladder asks again on every tick, so
-- only a CHANGE counts.
entry("onTactic", function(s, action, refused, msg)
  local r = rip(s)
  if not r then return end
  action = tostring(action or "hold")
  local key = action .. "|" .. tostring(refused or "")
  local last = s.tac[#s.tac]
  if last and last[2] == key and now() - last[4] < 5 then last[4] = now(); return end
  if action ~= "hold" then r.tac[action] = (r.tac[action] or 0) + 1
  elseif refused then r.refused[refused] = (r.refused[refused] or 0) + 1 end
  s.tac[#s.tac + 1] = { now(), key, (tostring(msg or ""):gsub("<[%w_]+>", ""):sub(1, 140)), now() }
  trim(s.tac, 14, R.TAIL * 2)
end)

-- "You have been slain by X." Read AT the line, written when the death is real (trigger 007 can hold
-- it for the Wrath and Righteousness save). GMCP comes before the text, so the room can be empty
-- already: the denizens and afflictions are the last snapshot of a hit.
entry("slainLine", function(s, killer)
  if not inTower() then return nil end
  local t, r, snap = now(), s.rip, s.snap or {}
  local hits, hp, tac = {}, {}, {}
  for _, h in ipairs(s.hits) do
    if t - h[1] <= R.TAIL then hits[#hits + 1] = { h[1] - t, h[2], h[3], h[4], h[5] } end
  end
  for _, p in ipairs(s.hp) do if t - p[1] <= R.TAIL then hp[#hp + 1] = { p[1] - t, p[2] } end end
  for _, c in ipairs(s.tac) do tac[#tac + 1] = { c[1] - t, c[2], c[3], c[4] - t } end   -- first and last time of it
  local M = ataxia and ataxia.mnemosyne or {}
  return {
    n = s.n, killer = tostring(killer or "?"), lives = M.run and M.run.lives,
    sec = r and (t - r.t0) or nil, nk = r and r.nk or nil, boss = M.run and M.run.boss,
    hits = hits[1] and hits or nil, hp = hp[1] and hp or nil, tac = tac[1] and tac or nil,
    den = snap.den and next(snap.den) and snap.den or nil, aff = snap.aff and snap.aff[1] and snap.aff or nil,
    room = snap.room, shield = snap.shield, defs = snap.defs and snap.defs[1] and snap.defs or nil, mp = snap.mp, auto = (M.explore and M.explore.on) and true or false, who = who(),
  }
end)

-- The main window's text, from the last GO! to now. tools/wade_death.py gives it to the analysis. Other players' talk
-- is left out: it is theirs, and it says nothing about the fight.
local TALK = { "^%b(): .- %l+, \"", "^%S+ tells? you[^\"]*, \"", "^You tell ", "^You say[^\"]*, \"", "^%S+ shouts, \"" }
local function talk(line)
  for _, p in ipairs(TALK) do if line:find(p) then return true end end
  return false
end

-- The one line loop of both logs: the last `keep` lines of the main window, from the last GO! row on when `cutAtGo` (a death in
-- the tower), the clock time before each. Returns the rows, or nil and the reason.
local function windowRows(keep, cutAtGo)
  if not (getLineCount and getLines) then return nil, "no window text API" end
  local last = getLineCount("main")
  local first = math.max(0, last - keep)
  local lines = getLines("main", first, last)
  if type(lines) ~= "table" then return nil, "the window gave no lines" end
  local from = 1
  if cutAtGo then
    for i = #lines, 1, -1 do if lines[i]:find("^GO!%s*$") then from = i; break end end
  end
  local out, skip = {}, 0
  for i = from, #lines do
    local l = lines[i]
    if skip > 0 or talk(l) then
      skip = l:find('"%s*$') and 0 or (skip > 0 and skip - 1 or 8)   -- a wrapped line: up to its closing quote
    else
      local at = getTimestamp and getTimestamp("main", first + i - 1)
      out[#out + 1] = (type(at) == "string" and at:gsub("%s+$", "") .. " " or "") .. l:gsub("%c", " ")
    end
  end
  return out
end

-- Write the head rows and the window rows to <wades>/<file>. Says why when it cannot.
local function writeLog(file, head, rows)
  if lfs and lfs.mkdir then pcall(lfs.mkdir, R.dir()); pcall(lfs.mkdir, R.dir() .. "/deaths") end
  local f, err = io.open(R.dir() .. "/" .. file, "w")
  if not f then return say("the death log " .. file .. " was not written: " .. tostring(err)) end
  f:write(table.concat(head, "\n"), "\n", table.concat(rows, "\n"), "\n")
  f:close()
end

entry("saveLog", function(s, file, head)
  local rows, why = windowRows(R.LOG_LINES, true)
  if not rows then return say("the death log " .. tostring(file) .. " was not written: " .. why) end
  writeLog(file, { "# " .. head }, rows)
end)

-- "You have been slain by X." OUTSIDE the tower (trigger 007 calls this when slainLine gave no record). No Wrath and
-- Righteousness hold there: it is a death at the line. No journal row (the journal is the tower's); only a log with a #json row.
entry("saveOutside", function(s, file, rec)
  local rows, why = windowRows(R.OUT_LINES, false)
  if not rows then return say("the death log " .. tostring(file) .. " was not written: " .. why) end
  writeLog(file, { string.format("# outside the tower, slain by %s, %s, v%s", rec.killer, tostring(rec.class), tostring(ataxiaVersion)),
    "#json " .. enc(rec) }, rows)
  -- Keep the newest R.OUT_KEEP out_ logs: the name holds the date, so sorted = oldest first. Only out_ files, never a tower log.
  if not (lfs and lfs.dir) then return end
  local names = {}
  local dir = R.dir() .. "/deaths"
  for name in lfs.dir(dir) do
    if type(name) == "string" and name:find("^out_.*%.txt$") then names[#names + 1] = name end
  end
  table.sort(names)
  for i = 1, #names - R.OUT_KEEP do os.remove(dir .. "/" .. names[i]) end
end)

entry("slainOutside", function(s, killer)
  if inTower() then return nil end
  local den, aff = denAff()
  local defs = defsUp()
  local room = gmcp and gmcp.Room and gmcp.Room.Info
  local rec = {
    killer = tostring(killer or "?"), room = room and room.name, area = room and room.area, num = room and tonumber(room.num),
    den = next(den) and den or nil, aff = aff[1] and aff or nil, defs = defs and defs[1] and defs or nil,
    hp = vital("hp"), maxhp = vital("maxhp"), mp = vital("mp"), class = who().class,
    version = ataxiaVersion, t = now(),
  }
  local file = "deaths/out_" .. os.date("%Y-%m-%d_%H%M%S") .. ".txt"
  if not tempTimer then return say("a death outside the tower by " .. rec.killer .. " was not logged: no timer") end
  tempTimer(R.LOG_WAIT, function() R.saveOutside(file, rec) end)
  return rec
end)

entry("onDeath", function(s, rec)
  if type(rec) ~= "table" then return end
  if s.rip then s.rip.deaths = s.rip.deaths + 1 end
  s.hits, s.hp, s.tac, s.snap = {}, {}, {}, nil
  rec.log = "deaths/" .. os.date("%Y-%m-%d_%H%M%S") .. ".txt"
  write(s, "death", rec)
  local head = string.format("ripple %s, slain by %s, %s, v%s", tostring(rec.n), tostring(rec.killer),
    tostring(rec.who and rec.who.class), tostring(ataxiaVersion))
  if tempTimer then tempTimer(R.LOG_WAIT, function() R.saveLog(rec.log, head) end) end
end)

-- ---------------------------------------------------------------------------
-- The analysis, back in the client
-- ---------------------------------------------------------------------------
R._ins = R._ins or { at = -1e9 }

function R.insights()
  local c = R._ins
  if c.data and now() - c.at < 300 then return c.data end
  c.at, c.data = now(), {}
  local f = io.open(R.dir() .. "/insights.json", "r")
  if not f then return c.data end
  local text = f:read("*a")
  f:close()
  local ok, t = pcall(function() return yajl.to_value(text) end)
  if ok and type(t) == "table" then c.data = t end
  return c.data
end

-- One line for a boon on the offer screen, or nil. The report decides which boons have enough data.
function R.boonLine(name)
  local M = ataxia and ataxia.mnemosyne
  local base = (M and M._baseBoonName and M._baseBoonName(name)) or name
  local b = R.insights().boons
  local row = type(b) == "table" and b[base]
  return type(row) == "string" and row or nil
end

-- What our wades say about one boon (tools/wade_report.py `bstat`: [verdict or "", wades held, offered, taken]), for the boon
-- bands (014): { verdict = "good" | "bad" | nil, wades, offered, taken }, or nil. The verdict is wade_stats' (sure >= 0.90).
function R.boonStat(name)
  local M = ataxia and ataxia.mnemosyne
  local base = (M and M._baseBoonName and M._baseBoonName(name)) or name
  local t = R.insights().bstat
  local row = type(t) == "table" and t[base]
  if type(row) ~= "table" then return nil end
  local v = row[1]
  return { verdict = (v == "good" or v == "bad") and v or nil, wades = tonumber(row[2]) or 0,
           offered = tonumber(row[3]) or 0, taken = tonumber(row[4]) or 0 }
end

-- How often the tower gives us this affliction: a text, the rate that scores (the share of the recorded ripples in which it came,
-- or past ripple 30, whichever is more), their number, the number of wades that they come from (0 in a file older than v4.7.600),
-- and the share of the recorded ripples that the screen shows (read from the text in a file older than it).
-- nil while too few ripples are recorded, and for a name that the analysis does not know (wade_report.insights decides).
function R.affRate(aff)
  local i = R.insights()
  local n, row = tonumber(i.affn), type(i.affs) == "table" and i.affs[aff]
  if not n or type(row) ~= "table" then return nil end
  local text = tostring(row[1])
  local share = tonumber(row[3])
  if not share then
    local p = text:match("%((%d+)%%%)")
    share = (p and tonumber(p) / 100) or (text:find("^never") and 0) or nil
  end
  return text, tonumber(row[2]) or 0, n, tonumber(i.affw) or 0, share
end

-- How much of our damage one resistance type is (011's names: "Fire", "Physical"): a text, the share, the number of recorded ripples,
-- the number of wades that they come from, and the start ripple of the row. The analysis gives one row for each start ripple (1, 11, 21, 31); a boon taken now pays
-- from now on, so this takes the deepest row at or below `ripple` that has `least` ripples from `leastWades` wades, else the deepest row
-- at or below it (its text is shown, and the caller sees its small counts).
-- nil while too few ripples are recorded (wade_report.insights decides), and for a type that the analysis does not name.
local function dmgPick(kind, ripple, least, leastWades)
  local rows = R.insights().dmg
  if type(rows) ~= "table" or type(kind) ~= "string" then return nil end
  ripple, least, leastWades = math.max(tonumber(ripple) or 1, 1), tonumber(least) or 0, tonumber(leastWades) or 0
  local best, shown
  for _, row in ipairs(rows) do
    local from = type(row) == "table" and tonumber(row.from)
    if from and from <= ripple and type(row.share) == "table" and type(row.text) == "table" and row.text[kind] ~= nil then
      local here = { from = from, row = row, n = tonumber(row.n) or 0, w = tonumber(row.w) or 0 }
      if not shown or from > shown.from then shown = here end
      if here.n >= least and here.w >= leastWades and (not best or from > best.from) then best = here end
    end
  end
  return best or shown
end

function R.dmgShare(kind, ripple, least, leastWades)
  local pick = dmgPick(kind, ripple, least, leastWades)
  if not pick then return nil end
  return tostring(pick.row.text[kind]), tonumber(pick.row.share[kind]) or 0, pick.n, pick.w, pick.from
end

-- The rank of one type among the types of the same row, by share (1 = most of our damage).
-- Equal shares share a rank. nil when dmgShare has no row for it. (The maintainer, 2026-12-07: a resistance to a type that is in our top 3 or 4 "reduces
-- the most damage we take", so 014 weights it higher.)
function R.dmgRank(kind, ripple, least, leastWades)
  local pick = dmgPick(kind, ripple, least, leastWades)
  if not pick then return nil end
  local mine, rank = tonumber(pick.row.share[kind]) or 0, 1
  for k, v in pairs(pick.row.share) do
    local s = tonumber(v) or 0
    if type(k) == "string" and k ~= kind and s > mine then rank = rank + 1 end -- equal shares share a rank (review 2026-12-07)
  end
  return rank
end

-- The rows of one class in a table keyed by class (the analysis writes the class as the wade has it: "Magi").
local function ofClass(tbl, class)
  if type(tbl) ~= "table" or type(class) ~= "string" then return nil end
  local want = class:lower()
  for k, v in pairs(tbl) do
    if type(k) == "string" and k:lower() == want then return v end
  end
  return nil
end

-- How often we FOCUS in a ripple, for one class (wade_stats.focus_rates through wade_report.hits_export, key `focus`): the FOCUS cures a
-- ripple, the recorded ripples, and the wades that they come from. nil when the analysis has no row of the class.
function R.focusRate(class)
  local row = ofClass(R.insights().focus, class)
  if type(row) ~= "table" or not tonumber(row.rate) then return nil end
  return tonumber(row.rate), tonumber(row.n) or 0, tonumber(row.w) or 0
end

-- How often we use a shield in a ripple, for one class (wade_stats.shield_rates through wade_report.hits_export, key `shields`):
-- rate, the ripples with a decision row, the wades, and the ripples with a shield pick. nil when the analysis has no row of the class.
function R.shieldRate(class)
  local row = ofClass(R.insights().shields, class)
  if type(row) ~= "table" or not tonumber(row.rate) then return nil end
  return tonumber(row.rate), tonumber(row.n) or 0, tonumber(row.w) or 0, tonumber(row.u) or 0
end

-- What a FOCUS boon gave while we held it, for one class: the FOCUS in those ripples and the extra cures (0, 0 when none). The analysis's `x`.
function R.focusHeld(class, boon)
  local row = ofClass(R.insights().focus, class)
  local x = type(row) == "table" and type(row.x) == "table" and row.x[boon]
  if type(x) ~= "table" then return 0, 0 end
  return tonumber(x.focus) or 0, tonumber(x.extra) or 0
end

-- OUR HITS, as the analysis measured them for one class (wade_stats.offence): the row of the deepest start ripple (1, 11, 21,
-- 31) at or below `ripple` that has `least` recorded ripples, else nil and the number of ripples recorded from ripple 1 on (the
-- screen says "N of 10"). A row: n, w, atk (attacks a ripple), kills (a ripple), apk (attacks a kill), p (crit attacks / attacks),
-- m (the mean multiplier of a crit, HELP 13.8), a (the attacks' share of the damage that we dealt), eq (the share of attacks that
-- equilibrium ended), f (fight seconds / ripple seconds), share = { Fire = share of the damage that we dealt }.
function R.offence(class, ripple, least)
  local rows = ofClass(R.insights().off, class)
  if type(rows) ~= "table" then return nil, 0 end
  ripple, least = math.max(tonumber(ripple) or 1, 1), tonumber(least) or 0
  local best, all = nil, 0
  for _, row in ipairs(rows) do
    local from, n = type(row) == "table" and tonumber(row.from), type(row) == "table" and tonumber(row.n)
    if from and n then
      if from == 1 then all = n end
      if from <= ripple and n >= least and (not best or from > tonumber(best.from)) then best = row end
    end
  end
  return best, all
end

-- What our wades say about a boon that changes one ability (wade_stats.abilities): { text, share = the share of our dealt
-- damage that its picks did (nil when not recorded), picks = { names } }, or nil.
function R.ability(class, boon)
  local t = ofClass(R.insights().abil, class)
  local row = type(t) == "table" and type(boon) == "string" and t[boon]
  if type(row) ~= "table" or type(row.text) ~= "string" then return nil end
  return row
end

-- How often a boon's proc line came while we held it (wade_stats.procs): a text, or nil when the analysis has nothing on it.
function R.procLine(class, boon)
  local t = ofClass(R.insights().procs, class)
  local text = type(t) == "table" and type(boon) == "string" and t[boon]
  return type(text) == "string" and text or nil
end

-- The advice, once per new report, at the start of a wade.
function R.notice(force)
  local i, c = R.insights(), cfg()
  if type(i.top) ~= "table" or not i.top[1] then return false end
  if not force and c.seen == i.made then return false end
  c.seen = i.made
  say(tostring(i.head or "new analysis") .. (force and "" or " (wadelog report opens it)"))
  for _, t in ipairs(i.top) do say("  - " .. tostring(t)) end
  return true
end

-- What the analysis says about the last death (tools/wade_death.py), once, at a moment with no fight: the timer explains
-- a death while the wade goes on.
function R.news(force)
  local w, c = R.insights().news, cfg()
  if type(w) ~= "table" or type(w.lines) ~= "table" or (not force and c.news == w.id) then return false end
  c.news = w.id
  for _, t in ipairs(w.lines) do say(tostring(t)) end
  return true
end

local function command(arg)
  arg = tostring(arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local c, s = cfg(), st()
  if arg == "on" or arg == "off" then
    c.on = arg == "on"
    if arg == "on" then rearm(s) end
    if ataxia_saveSettings then ataxia_saveSettings(false) end
    return say("recording is " .. arg .. ".")
  elseif arg == "report" then
    local path = R.dir() .. "/report.html"
    local f = io.open(path, "r")
    if not f then return say("no report yet: run tools/wade_report.py in the repository.") end
    f:close()
    if openUrl then openUrl("file:///" .. path) end
    return say("opened " .. path)
  elseif arg == "advice" then
    R._ins.at = -1e9
    local news = R.news(true)
    if not R.notice(true) and not news then say("no advice yet: run tools/wade_report.py in the repository.") end
    return
  elseif arg == "revel on" or arg == "revel off" then
    ataxiaTemp = ataxiaTemp or {}
    ataxiaTemp.revelEcho = arg == "revel on" or nil
    return say("Revel pairing lines are " .. (ataxiaTemp.revelEcho and "on" or "off")
      .. " for this session (one line per affliction remove and per Revel line, with the time in ms).")
  elseif arg ~= "" then
    return say("wadelog | wadelog report | wadelog advice | wadelog on | wadelog off | wadelog revel on | wadelog revel off")
  end
  say("recording is " .. (c.on == false and "OFF" or s.dead and ("STOPPED: " .. s.dead) or "on")
    .. (s.file and (", file " .. s.file) or ", nothing written in this session yet")
    .. (s.n and (", ripple " .. s.n) or "") .. ".")
  local i = R.insights()
  if i.head then say(tostring(i.head)) else say("no analysis yet (tools/wade_report.py).") end
end
R.command = command

-- ---------------------------------------------------------------------------
-- Load: a reload clears the session fault and replaces the handlers
-- ---------------------------------------------------------------------------
do
  local s = st()
  rearm(s)
  s.revelRemoves, s.revelOpen = nil, nil -- do not pair across a reload; an old ripple without `revel` stays uncounted
  if s.rip and not s.rip.aff then s.rip.aff, s.rip.hid = {}, 0 end   -- a ripple that an older version began
  if s.rip and s.blk then s.rip.noMix = true end                     -- an attack cut by the reload: no attack mix row from this ripple
  s.blk, s.lastAtk = nil, nil                                         -- (its `out` stays nil: its counts would start in the middle)
  for _, id in ipairs(s.handlers or {}) do if killAnonymousEventHandler then pcall(killAnonymousEventHandler, id) end end
  s.handlers = {}
  if registerAnonymousEventHandler then
    s.handlers[1] = registerAnonymousEventHandler("gmcp.Char.Vitals", function() ataxiaWades.onVitals() end)
    s.handlers[2] = registerAnonymousEventHandler("mnemosyne left", function() ataxiaWades.onLeft() end)
    s.handlers[3] = registerAnonymousEventHandler("self limb damaged", function(_, limb) ataxiaWades.onLimb("aim", limb) end)
    for _, what in ipairs({ "Add", "Remove", "List" }) do
      s.handlers[#s.handlers + 1] = registerAnonymousEventHandler("gmcp.Char.Afflictions." .. what, function() ataxiaWades.onAffs(what) end)
    end
  end
end
