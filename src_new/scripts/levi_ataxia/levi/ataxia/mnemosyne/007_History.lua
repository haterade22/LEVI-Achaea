--[[mudlet
type: script
name: Mnemosyne History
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
    MNEMOSYNE RUN TRACKER - LOCAL HISTORY + REPORTS
    ============================================================================
    Records what we parse each run (offers, claims, ongoing-effect "affixes")
    to a local, persisted store so the player can review runs in-client, and
    keeps an all-time affix library. Separate from the remote tracker: this is
    the local mirror.

    Recording is driven from the parsers (004) at the same points we POST, so
    history is captured during tracked runs (auto-reporting on + token). The
    functions here never gate on the token themselves.

    Persistence uses table.save/table.load to <profile>/mnemosyne_history.lua,
    guarded so the module still loads in a bare (test) environment.

    Depends on 001 (M.echo/_cfg) and 002 (M.run). Loads after them.
    ============================================================================
]]--

ataxia.mnemosyne = ataxia.mnemosyne or {}
local M = ataxia.mnemosyne

-- run: local run counter (bumped by startRun). claims/offers/affixes: flat
-- per-record lists tagged with `run`. library: [affixName] = description.
-- runSeasons: { [run] = season } for the runs still in this file (v4.7.599).
M.history = M.history or { run = 0, claims = {}, offers = {}, affixes = {}, library = {}, boonLibrary = {},
                           runSeasons = {} }

-- ---------------------------------------------------------------------------
-- SEASONS (v4.7.599)
-- ---------------------------------------------------------------------------
-- The maintainer, 2026-12-03: "on the 18th of December Season 3 of the Mnem is coming out so there will
-- be new boons and boons that change". The season decides two things here: the archive file of a closed
-- climb, and which text of a boon is the old one (the change detector, `_seasonCheck`).
--
-- The season comes from the date, unless `mnem season <n>` set it. The HOUR that a season starts is not
-- known, so from midnight until the real start the date says 3 too early. The detector does not care: it
-- compares with the text a boon had BEFORE the season, not with its last text. A climb in that time is
-- put in Season 3; `mnem season 2` moves the open climb back, and `mnem season auto` returns to the date.
M.SEASON_BEFORE = 2 -- every climb before the first start below (when Season 2 began is not known)
M.SEASON_STARTS = { { season = 3, year = 2026, month = 12, day = 18 } }

function M.seasonByDate(t)
  t = t or os.time()
  local s = M.SEASON_BEFORE
  for _, d in ipairs(M.SEASON_STARTS) do
    if d.season > s and t >= os.time({ year = d.year, month = d.month, day = d.day, hour = 0 }) then s = d.season end
  end
  return s
end

-- The season now, and how we know it.
function M.season()
  local set = M.history and tonumber(M.history.seasonSet)
  if set then return set, "set by hand" end
  return M.seasonByDate(), "from the date"
end

-- The season of a run: the one it started in. A run from before v4.7.599 has none: the season before
-- the first start.
function M.runSeason(run)
  local t = M.history and M.history.runSeasons
  return (type(t) == "table" and tonumber(t[tonumber(run) or run])) or M.SEASON_BEFORE
end

-- Rarity -> colour, used wherever boons are shown (the BOONS-list annotation, reports).
-- Names verified against misc_scripts/007_Custom_Colour_Table (which wholesale-replaces
-- color_table -- there is no ansi_* namespace here).
M.RARITY_COLOUR = {
  common = "light_goldenrod", uncommon = "green", rare = "purple",
  legendary = "orange", mythical = "magenta",
}
function M.rarityColour(r)
  return M.RARITY_COLOUR[tostring(r or ""):lower()] or "white"
end

-- ---------------------------------------------------------------------------
-- Persistence (guarded so tests / bare environments don't error)
-- ---------------------------------------------------------------------------

local function histFile()
  if type(getMudletHomeDir) ~= "function" then return nil end
  return getMudletHomeDir() .. "/mnemosyne_history.lua"
end

-- No run is recorded: a new install, or a file that could not be read. (The catalogue does not count:
-- the seed fills it on a new install.)
function M._historyEmpty()
  local h = M.history or {}
  return (tonumber(h.run) or 0) == 0 and #(h.offers or {}) == 0 and #(h.claims or {}) == 0
end

-- THE HISTORY HAS ONE COPY IN THE PROFILE, AND ONE BACKUP (v4.7.596). Until then `ataxia_saveSettings`
-- wrote the whole history into the `ataxia` file too: 6.5 of its 7.4 MB, with every settings change.
-- That copy was also the only backup this file had, so the file has its own now.
--
-- The backup is written AFTER a save that went through, never before it: a client that dies while it
-- writes the first file leaves the second one whole. At most one copy in five minutes. A history with no
-- climb, or with a LOWER run number than the last backup of this session, does not replace it. (Until
-- v4.7.599 the test was the size; the file now shrinks each time a climb goes to the archive.)
local BAK_EVERY = 300
local bakAt, bakRun -- locals on purpose: everything on M is saved to disk

local function fileText(path)
  local f = io.open(path, "rb")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local function backupHistory(fn)
  local now = (getEpoch and getEpoch()) or os.time()
  if bakAt and now - bakAt < BAK_EVERY then return end
  if M._historyEmpty() then return end -- nothing to keep, and a new install has no backup to protect
  bakAt = now
  local run = tonumber(M.history.run) or 0
  if bakRun and run < bakRun then
    M.echo("<red>The run history has an older run number (" .. run .. ") than its backup (" .. bakRun
      .. "). The backup stays: <white>" .. fn .. ".bak")
    return
  end
  local new = fileText(fn)
  if type(new) ~= "string" or #new == 0 then return end
  bakRun = run
  local f = io.open(fn .. ".bak", "wb")
  if not f then return end
  f:write(new)
  f:close()
end

-- ---------------------------------------------------------------------------
-- THE ARCHIVE (v4.7.599): a closed climb is written ONCE, and then left alone
-- ---------------------------------------------------------------------------
-- This file held every climb since July: 7.1 MB after 266 climbs, written whole at each boon screen,
-- claim and affix block (0.42 s each, measured outside the game). Every reader in the client wants only
-- the open climb (`c.run == h.run`), so the closed climbs move to `mnemosyne_archive_s<season>.jsonl`
-- when the next climb starts, and at load. On a copy of the maintainer's profile the first start after
-- the update moved 245 climbs in 0.79 s; a save then took 0.010 s. Nothing in the client reads the
-- archive; `tools/wade_db.py` does.
--
-- One JSON object per line. A block is `{"at":..,"block":"run","rows":K,"run":N,"season":S}` and then its
-- K rows: the history rows, each with `kind` = offer, claim or affix. A block is appended, never changed.
-- The rows leave this file only AFTER the append went through, so a client that dies between the two
-- writes appends the block again at the next start: a reader keeps the LAST whole block of a run.
local LISTS = { "offers", "claims", "affixes" }
local KIND = { offers = "offer", claims = "claim", affixes = "affix" }

local function archiveFile(season)
  return getMudletHomeDir() .. "/mnemosyne_archive_s" .. tostring(season) .. ".jsonl"
end
M._archiveFile = archiveFile

local ESC = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }
local function jstr(s)
  local out = s:gsub('[%c"\\]', function(c) return ESC[c] or string.format("\\u%04x", c:byte()) end)
  return '"' .. out .. '"'
end

-- Plain JSON with sorted keys, for the rows of the history (strings, numbers, booleans; a nested table
-- works too). Not a general encoder: a table with both list and named keys is written as a list.
local function json(v)
  local t = type(v)
  if t == "string" then return jstr(v) end
  if t == "boolean" then return tostring(v) end
  if t == "number" then
    if v ~= v or v == math.huge or v == -math.huge then return "null" end
    if v == math.floor(v) and math.abs(v) < 2 ^ 53 then return string.format("%d", v) end
    return string.format("%.14g", v)
  end
  if t ~= "table" then return "null" end
  local out = {}
  if v[1] ~= nil then
    for i = 1, #v do out[i] = json(v[i]) end
    return "[" .. table.concat(out, ",") .. "]"
  end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  for i, k in ipairs(keys) do out[i] = jstr(tostring(k)) .. ":" .. json(v[k]) end
  return "{" .. table.concat(out, ",") .. "}"
end
M._json = json

local function exists(path)
  local f = io.open(path, "rb")
  if f then f:close() end
  return f ~= nil
end

-- Move every row of a run below `keep` (default: the current run) to the archive of the run's season.
-- Returns how many runs moved, or nil and the reason; the rows then stay here. Only when this history
-- has a file: no file, nothing to keep small (a new install, the tests).
function M._historyArchive(keep)
  local h, fn = M.history, histFile()
  keep = tonumber(keep) or tonumber(h.run) or 0
  if not fn or not exists(fn) then return 0 end
  local blocks, order = {}, {}
  for _, list in ipairs(LISTS) do
    for _, r in ipairs(h[list] or {}) do
      local run = type(r) == "table" and tonumber(r.run) or nil
      if run and run < keep then
        local b = blocks[run]
        if not b then b = {}; blocks[run] = b; order[#order + 1] = run end
        local row = {}
        for k, v in pairs(r) do row[k] = v end
        row.kind = KIND[list]
        b[#b + 1] = json(row)
      end
    end
  end
  if #order == 0 then return 0 end
  table.sort(order)
  local bySeason, seasons, now = {}, {}, os.time()
  for _, run in ipairs(order) do
    local s = M.runSeason(run)
    local t = bySeason[s]
    if not t then t = {}; bySeason[s] = t; seasons[#seasons + 1] = s end
    t[#t + 1] = json({ at = now, block = "run", rows = #blocks[run], run = run, season = s })
    for _, line in ipairs(blocks[run]) do t[#t + 1] = line end
  end
  table.sort(seasons)
  for _, s in ipairs(seasons) do
    local f, err = io.open(archiveFile(s), "ab")
    if not f then return nil, tostring(err) end
    local wrote, werr = f:write(table.concat(bySeason[s], "\n") .. "\n")
    local closed, cerr = f:close()
    if not wrote then return nil, tostring(werr) end
    if not closed then return nil, tostring(cerr) end
  end
  for _, list in ipairs(LISTS) do
    local kept = {}
    for _, r in ipairs(h[list] or {}) do
      local run = type(r) == "table" and tonumber(r.run) or nil
      if not (run and run < keep) then kept[#kept + 1] = r end
    end
    h[list] = kept
  end
  if type(h.runSeasons) == "table" then
    for run in pairs(h.runSeasons) do
      if (tonumber(run) or 0) < keep then h.runSeasons[run] = nil end
    end
  end
  return #order
end

-- Archive the closed climbs and write this file: at load, and when a climb starts. `force`: write it
-- also when nothing moved. `say`: one line when climbs moved (the load does that).
function M._historyTidy(force, say)
  local n, err = M._historyArchive()
  if n == nil then
    M.echo("<red>The closed climbs were not archived (" .. tostring(err) .. "). They stay in the run history file.")
  elseif n > 0 and say then
    M.echo("<grey>The run history: <white>" .. n .. "<grey> closed climb(s) went to the archive (mnemosyne_archive_s*.jsonl).")
  end
  if force or (n or 0) > 0 then M._historySave() end
  return n
end

function M._historyLoad()
  local fn = histFile()
  if not fn or type(table.load) ~= "function" then return end
  pcall(table.load, fn, M.history)
  if M._historyEmpty() and pcall(table.load, fn .. ".bak", M.history) and not M._historyEmpty() then
    M.echo("<yellow>The run history file could not be read. Its backup is in use.")
  end
  M.history.run = tonumber(M.history.run) or 0
  M.history.claims = M.history.claims or {}
  M.history.offers = M.history.offers or {}
  M.history.affixes = M.history.affixes or {}
  M.history.library = M.history.library or {}
  M.history.boonLibrary = M.history.boonLibrary or {} -- name -> {description, rarity, maxEchoes}
  M.history.runSeasons = type(M.history.runSeasons) == "table" and M.history.runSeasons or {}
  -- ONE-TIME REPAIR (v4.7.328). Until now EVERY refused contemplate blacklisted the name for good,
  -- including the common case of claiming a boon before the chain reached it -- the refusal then
  -- means "that screen is gone", not "no such boon" (user: "It is wrong. It just means I picked it
  -- before the skill had time to look"). The list we hold was built under that rule, so it cannot
  -- be trusted; clear it once. A name that really is misspelt costs one contemplate to re-learn.
  if M.history.boonUnknownFix ~= 328 then
    local n = 0
    for _ in pairs(M.history.boonUnknown or {}) do n = n + 1 end
    M.history.boonUnknown = {}
    M.history.boonUnknownFix = 328
    if n > 0 then M._boonUnknownCleared = n end -- reported once, by the loader's echo
  end
end

function M._historySave()
  local fn = histFile()
  if not fn or type(table.save) ~= "function" then return end
  -- Mudlet's table.save answers nil and a reason when the write failed (older ones answer nothing).
  local ok, saved, why = pcall(table.save, fn, M.history)
  if ok and (saved or why == nil) then
    pcall(backupHistory, fn)
  else
    M.echo("<red>The run history was not saved: <white>" .. tostring(ok and why or saved))
  end
  -- ...and the catalogue to its own file, so a bad history write cannot take the one part
  -- that cannot be rebuilt. Both writes are already debounced by the caller.
  if M._boonDbSave then M._boonDbSave() end
end

-- Debounced save. A BOONS list calls _learnBoon once PER ROW (30+ rows is normal), and a
-- table.save of the whole history per row would be absurd -- coalesce to one write next tick.
-- Without this the rarity back-filled from the BOONS list is purely in-memory and dies with
-- the session, since every other _historySave caller sits behind a telemetry gate.
function M._historySaveSoon()
  if M._histSavePending then return end
  M._histSavePending = true
  if type(tempTimer) ~= "function" then M._histSavePending = nil; return M._historySave() end
  tempTimer(0, function()
    M._histSavePending = nil
    M._historySave()
  end)
end

function M._quiet()
  return M._cfg and M._cfg().quiet == true
end

-- ---------------------------------------------------------------------------
-- Recording (called from the parsers)
-- ---------------------------------------------------------------------------

-- Start a new local run (called synchronously from startRun).
function M._historyNewRun()
  local h = M.history
  h.run = (tonumber(h.run) or 0) + 1
  h.climb = nil -- a new climb: nothing paused, no ripple seen yet
  h.runSeasons = type(h.runSeasons) == "table" and h.runSeasons or {}
  h.runSeasons[h.run] = (M.season())
  -- The climbs before this one are closed: they go to the archive, and this file stays small (v4.7.599).
  M._historyTidy(true)
end

-- ---------------------------------------------------------------------------
-- ONE CLIMB, ONE RUN NUMBER (v4.7.564)
-- ---------------------------------------------------------------------------
-- A climb that was paused (WADE STILL) and resumed after a Mudlet restart got a NEW run number each
-- time. Live, 2026-12-03: one climb was run 260 (ripples 1-18), 263 (19-35) and 264 (36), so at
-- ripple 36 "the boons we hold" was empty while `boon claimed` printed 41 rows -- and the advisor
-- said "1/3 toward It All Ogre Now" with Ogre's Speed in hand. `M.run.paused` cannot carry the
-- pause: `_clearStaleRun` wipes the whole of `M.run` on load, and rightly so.
--
-- `history.climb = { run, ripple, paused }` is the climb the game has not ended: the run number it
-- is recorded under, the deepest ripple we have read, and whether we paused it. It is here because
-- this file is written the moment something changes.

-- The open climb, or nil. Only for the CURRENT run number: anything else is a leftover.
function M._climbOpen()
  local h = M.history
  local c = h and h.climb
  if type(c) ~= "table" or c.run ~= h.run then return nil end
  return c
end

-- `paused`: true / false sets it, nil leaves it as it is.
function M._climbMark(ripple, paused)
  local h = M.history
  if not h or (tonumber(h.run) or 0) < 1 then return nil end
  local c = M._climbOpen() or { run = h.run, ripple = 0 }
  c.ripple = math.max(tonumber(c.ripple) or 0, tonumber(ripple) or 0)
  if paused ~= nil then c.paused = paused and true or nil end
  h.climb = c
  return c
end

-- The game ended the climb (the confirmed end line, or `mnem end`).
function M._climbEnd()
  if not (M.history and M.history.climb) then return end
  M.history.climb = nil
  M._historySave()
end

-- Latest non-empty rarity/description we recorded for a boon name (offers carry
-- descriptions + rarity; a later claim borrows them).
function M._histBoonInfo(name)
  local rarity, description = "", ""
  -- `or {}` (v4.7.328): `_recordClaim` and the bonuses panel read this, and the combo GRANT path
  -- records a claim from a game line that can land at any moment -- including before a reload has
  -- finished. Every one of those callers sits behind a pcall, so a nil here would not error: it
  -- would silently lose the claim. (It is NOT read by the advisor, which reads `boonLibrary`.)
  for _, o in ipairs((M.history and M.history.offers) or {}) do
    if o.name == name then
      if o.rarity and o.rarity ~= "" then rarity = o.rarity end
      if o.description and o.description ~= "" then description = o.description end
    end
  end
  -- Offered in an earlier climb (v4.7.599): those offers are in the archive, which the client does not
  -- read. The catalogue has the newest text of every boon we were offered.
  local rec = M.history and M.history.boonLibrary and M.history.boonLibrary[name]
  if type(rec) == "table" then
    if rarity == "" and type(rec.rarity) == "string" then rarity = rec.rarity end
    if description == "" and type(rec.description) == "string" then description = rec.description end
  end
  return rarity, description
end

-- list: array of { name, description?, rarity? } (post-contemplate enrichment).
function M._recordOffers(list, ripple)
  ripple = ripple or (M.run and M.run.ripple) or 0
  for _, b in ipairs(list or {}) do
    if b.name and b.name ~= "" then
      table.insert(M.history.offers, {
        run = M.history.run, ripple = ripple, name = b.name,
        description = b.description or "", rarity = b.rarity or "",
      })
      M._learnBoon(b.name, b.description, b.rarity) -- all-time catalogue (#boonLibrary)
    end
  end
  M._historySave()
end

-- All-time boon catalogue: name -> { description, rarity, maxEchoes }.
--
-- Why it exists: the OFFER screen tells you what a boon does ("Iron Throat: Gain 25%
-- resistance to asphyxiation damage.") but the BOONS list -- the one you read to see what you
-- already own -- is only `Boon | Echoes | Rarity`, with no description at all. Learning every
-- boon we are ever offered lets us join the two and annotate BOONS with what each one does.
--
-- Merges rather than overwrites: the offer screen supplies the description, the BOONS list
-- supplies rarity, and BOON CONTEMPLATE (`mnem boonfill`) supplies maxEchoes and the rest -- each
-- fills in the fields it knows and never blanks a field another source already filled.
--
-- `extra` (v4.7.298) carries the rest of what a CONTEMPLATE block prints: quote, category,
-- unlockedBy, conflictsWith. All four were already being PARSED and then dropped on the floor --
-- `_boonFillNext` read `info.quote` and `info.meta` and passed neither on -- which is the
-- expensive kind of gap, because a contemplate is a command spent and a captured block, and
-- throwing away half of what it returned means paying for it again to get the rest.
--
-- A TABLE rather than four more positional parameters: the four existing call sites pass 2-4
-- args positionally, so a fifth table arg leaves every one of them correct untouched, and the
-- next field added does not shift anything.
--
-- Same fill-never-blank contract as the fields above -- each source (offer screen, BOONS list,
-- CONTEMPLATE) fills what it knows and never erases what another source already supplied.
local EXTRA_STRINGS = { "quote", "category", "unlockedBy" }

function M._learnBoon(name, description, rarity, maxEchoes, extra)
  if type(name) ~= "string" or name == "" then return end
  -- NEVER STORE A GLUED SCREEN LINE AS TEXT (v4.7.322). This function OVERWRITES the description,
  -- so it is the one place a corrupted one does lasting damage: it replaces good text and lands on
  -- the bonuses panel. Whatever source called us, peel off any `Label:   value` padding-glued to
  -- the front (see `_splitGluedMeta`), keep the rest, and promote what the labels said.
  if type(description) == "string" and M._splitGluedMeta then
    local rest, glued = M._splitGluedMeta(description)
    if glued then
      description = (rest ~= "") and rest or nil
      local p = M._promoteMeta and M._promoteMeta({ meta = glued }) or {}
      local x = {}
      if type(extra) == "table" then for k, v in pairs(extra) do x[k] = v end end
      if x.comboBoon == nil and type(p.comboBoon) == "boolean" then x.comboBoon = p.comboBoon end
      if x.category == nil and type(p.category) == "string" then x.category = p.category end
      extra = x
    end
  end
  M.history.boonLibrary = M.history.boonLibrary or {}
  local rec = M.history.boonLibrary[name] or {}
  local whole = type(extra) == "table" and extra.whole == true
  local season = M._seasonCheck(name, rec, {
    description = description, rarity = rarity, unlockedBy = type(extra) == "table" and extra.unlockedBy or nil,
    maxEchoes = not (type(extra) == "table" and extra.echoFloor == true) and tonumber(maxEchoes) or nil,
    conflicts = whole and (type(extra.conflictsWith) == "table" and extra.conflictsWith or {}) or nil,
  })
  if type(description) == "string" and description ~= "" then rec.description = description end
  if type(rarity) == "string" and rarity ~= "" then rec.rarity = rarity:lower() end
  if tonumber(maxEchoes) then
    -- ECHO FLOOR (v4.7.326 review). "Can echo: Yes" with no "Maximum echoes" line parses as 1: a
    -- floor, not a count. Flagged so the offer screen says "can echo" rather than "(max 1)", and
    -- never allowed to replace a real count we already hold.
    local floor = type(extra) == "table" and extra.echoFloor == true
    if not floor then
      rec.maxEchoes, rec.echoFloor = tonumber(maxEchoes), nil
    elseif rec.maxEchoes == nil or rec.echoFloor == true then
      rec.maxEchoes, rec.echoFloor = tonumber(maxEchoes), true
    end
  end
  if type(extra) == "table" then
    for _, f in ipairs(EXTRA_STRINGS) do
      if type(extra[f]) == "string" and extra[f] ~= "" then rec[f] = extra[f] end
    end
    -- Copied, not aliased: the caller's table is a parse result that may be reused or mutated,
    -- and the catalogue is persisted -- it must own its own storage.
    if type(extra.conflictsWith) == "table" and #extra.conflictsWith > 0 then
      local cw = {}
      for i, n in ipairs(extra.conflictsWith) do cw[i] = n end
      rec.conflictsWith = cw
    end
    -- The combo recipe (v4.7.328), copied for the same reason as the line above.
    if type(extra.unlocksFrom) == "table" and #extra.unlocksFrom > 0 then
      local uf = {}
      for i, n in ipairs(extra.unlocksFrom) do uf[i] = n end
      rec.unlocksFrom = uf
    end
    -- A BOOLEAN (v4.7.322): `false` is an answer ("Combo Boon?: No"), so it is stored like `true`.
    -- A truthiness test here would silently drop every "No".
    if type(extra.comboBoon) == "boolean" then rec.comboBoon = extra.comboBoon end
  end
  -- A conflict the game removed (v4.7.599). Above, a list is only REPLACED by a list that is not empty,
  -- so a removed one stayed for good. A whole CONTEMPLATE block with no conflicts says there are none --
  -- applied in a new season only, which is when the game changes a boon.
  if season and whole and not (type(extra.conflictsWith) == "table" and #extra.conflictsWith > 0) then
    rec.conflictsWith = nil
  end
  if season and type(description) == "string" and description ~= "" then rec.seenSeason = season end
  M.history.boonLibrary[name] = rec
  -- The combo index caches on this (v4.7.328): a learnt recipe must invalidate it.
  M._boonLibGen = (M._boonLibGen or 0) + 1
  return rec
end

-- ---------------------------------------------------------------------------
-- THE CHANGE DETECTOR (v4.7.599): what a new season did to a boon we knew
-- ---------------------------------------------------------------------------
-- The offer screen and a CONTEMPLATE always REPLACE a boon's text and rarity (above), so the catalogue
-- follows the game. What nobody saw was THAT a boon changed, and code with a Season 2 fact about it (the
-- seed, the combo recipes, the advisor, the immunities) would go on as before.
--
-- The first time a season (above M.SEASON_BEFORE) touches a boon, its values are kept as `base*`: the
-- boon before the season. Each later value is compared with them, so a text learned in the hours before
-- the real start (the date says 3 from midnight) cannot hide a change that comes later that day. A
-- boon we never knew is `newSeason`. One line in the main window says it, once for each new value; the
-- offer screen marks the boon; `mnem season` lists them; `tools/boon_facts.py --changed` lists the code
-- that names them. Returns the season when it is above SEASON_BEFORE, else nil (and does nothing).
local function same(a, b)
  local function n(s) return (tostring(s or ""):lower():gsub("[^%w]", "")) end
  return n(a) == n(b)
end
local function nameList(list)
  if type(list) ~= "table" then return nil end
  local out = {}
  for _, x in ipairs(list) do if type(x) == "string" and x ~= "" then out[#out + 1] = x end end
  if #out == 0 then return nil end
  table.sort(out)
  return out
end
local function listText(list) return list and table.concat(list, ", ") or "none" end

function M._seasonCheck(name, rec, new)
  local S = (M.season())
  if S <= M.SEASON_BEFORE then return nil end
  -- An echo offer has its own key, "(ECHO) <boon>"; the boon's own record carries the season.
  if name:find("^%(ECHO%)") then return nil end
  local known = rec.description ~= nil or rec.rarity ~= nil
  if tonumber(rec.baseSeason) ~= S then
    rec.baseSeason = S
    if not known then
      rec.newSeason = S
      M.echo("<yellow>Season " .. S .. ": <white>" .. name .. "<yellow> is a NEW boon.")
      return S
    end
    rec.baseDescription, rec.baseRarity, rec.baseUnlockedBy = rec.description, rec.rarity, rec.unlockedBy
    rec.baseMaxEchoes = rec.echoFloor ~= true and tonumber(rec.maxEchoes) or nil
    rec.baseConflicts = nameList(rec.conflictsWith)
    rec.baseConflictsKnown = rec.contemplatedAt ~= nil or nil -- a list only a contemplate could fill
  end
  if rec.newSeason == S then return S end -- nothing to compare with
  local said = {}
  local function check(field, label, base, cur, value, eq)
    if value == nil or value == "" or base == nil then return end
    if eq(value, base) or eq(value, cur) then return end -- as before the season, or already reported
    said[#said + 1] = label
    rec.changedSeason = S
  end
  check("description", "its text", rec.baseDescription, rec.description, new.description, same)
  check("rarity", "its rarity (" .. tostring(rec.baseRarity) .. " -> " .. tostring(new.rarity) .. ")",
    rec.baseRarity, rec.rarity, new.rarity, same)
  check("maxEchoes", "its maximum echoes (" .. tostring(rec.baseMaxEchoes) .. " -> " .. tostring(new.maxEchoes) .. ")",
    rec.baseMaxEchoes, tonumber(rec.maxEchoes), new.maxEchoes, function(a, b) return tonumber(a) == tonumber(b) end)
  check("unlockedBy", "its recipe", rec.baseUnlockedBy, rec.unlockedBy, new.unlockedBy, same)
  if new.conflicts and rec.baseConflictsKnown then
    local now, base, cur = nameList(new.conflicts), rec.baseConflicts, nameList(rec.conflictsWith)
    if listText(now) ~= listText(base) and listText(now) ~= listText(cur) then
      said[#said + 1] = "its conflicts (" .. listText(base) .. " -> " .. listText(now) .. ")"
      rec.changedSeason = S
    end
  end
  if #said > 0 then
    M.echo("<yellow>Season " .. S .. ": <white>" .. name .. "<yellow> has CHANGED -- " .. table.concat(said, "; ")
      .. ".<reset>" .. ((new.description and not same(new.description, rec.baseDescription))
        and ("\n    <grey>was: " .. tostring(rec.baseDescription) .. "\n    <reset>now: " .. new.description) or ""))
  end
  return S
end

-- `mnem season [<n> | auto | unseen]`.
function M.seasonCommand(arg)
  arg = tostring(arg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local h = M.history
  if arg == "unseen" then return M.reportSeason(true) end
  if arg == "auto" then
    h.seasonSet = nil
  elseif arg:match("^%d+$") and tonumber(arg) >= 1 then
    h.seasonSet = tonumber(arg)
  elseif arg ~= "" then
    return M.echo("Usage: <white>mnem season<reset> | <white>mnem season <n><reset> | <white>mnem season auto<reset> | <white>mnem season unseen")
  end
  if arg ~= "" then
    -- The open climb takes the season that is now in force; a closed one keeps its own.
    if (M.run and M.run.active) or M._climbOpen() then
      h.runSeasons = type(h.runSeasons) == "table" and h.runSeasons or {}
      h.runSeasons[h.run] = (M.season())
    end
    M._historySave()
  end
  M.reportSeason(false)
end

function M.reportSeason(unseenOnly)
  local S, how = M.season()
  local lib = M.history.boonLibrary or {}
  local changed, new, unseen, known = {}, {}, {}, 0
  for name, rec in pairs(lib) do
    if type(rec) == "table" and not name:find("^%(ECHO%)") then
      if rec.newSeason == S then new[#new + 1] = name
      elseif rec.description ~= nil or rec.rarity ~= nil then
        known = known + 1
        if rec.changedSeason == S then changed[#changed + 1] = name end
        if tonumber(rec.seenSeason) ~= S then unseen[#unseen + 1] = name end
      end
    end
  end
  table.sort(changed); table.sort(new); table.sort(unseen)
  local nextStart
  for _, d in ipairs(M.SEASON_STARTS) do
    if d.season > S then nextStart = string.format("Season %d starts on %04d-%02d-%02d", d.season, d.year, d.month, d.day) break end
  end
  if unseenOnly then
    M.echo("<gold>Not yet seen in Season " .. S .. " (" .. #unseen .. " of " .. known .. "):")
    if S <= M.SEASON_BEFORE then return cecho("\n  <grey>(the detector starts with the next season)") end
    for _, n in ipairs(unseen) do cecho("\n  " .. n) end
    return
  end
  M.echo("<gold>Mnemosyne season " .. S .. "<reset> (" .. how .. ")." .. (nextStart and (" " .. nextStart .. ".") or ""))
  local run = tonumber(M.history.run) or 0
  if run > 0 then cecho("\n  <grey>Run " .. run .. " is in Season " .. M.runSeason(run) .. ".") end
  if S <= M.SEASON_BEFORE then
    cecho("\n  <grey>From the next season on, each boon is compared with its text from before it, and a change is said.")
  else
    cecho("\n  <yellow>Changed in Season " .. S .. " (" .. #changed .. "):")
    for _, n in ipairs(changed) do
      local r = lib[n]
      local parts = {}
      if r.baseDescription and not same(r.baseDescription, r.description) then parts[#parts + 1] = "text" end
      if r.baseRarity and not same(r.baseRarity, r.rarity) then parts[#parts + 1] = "rarity " .. r.baseRarity .. " -> " .. tostring(r.rarity) end
      if r.baseMaxEchoes and tonumber(r.maxEchoes) ~= tonumber(r.baseMaxEchoes) then
        parts[#parts + 1] = "max echoes " .. r.baseMaxEchoes .. " -> " .. tostring(r.maxEchoes)
      end
      if r.baseUnlockedBy and not same(r.baseUnlockedBy, r.unlockedBy) then parts[#parts + 1] = "recipe" end
      if r.baseConflictsKnown and listText(r.baseConflicts) ~= listText(nameList(r.conflictsWith)) then
        parts[#parts + 1] = "conflicts " .. listText(r.baseConflicts) .. " -> " .. listText(nameList(r.conflictsWith))
      end
      cecho("\n    <white>" .. n .. "<grey> -- " .. table.concat(parts, "; "))
      if r.baseDescription and not same(r.baseDescription, r.description) then
        cecho("\n      <grey>was: " .. r.baseDescription .. "\n      <reset>now: " .. tostring(r.description))
      end
    end
    cecho("\n  <yellow>New in Season " .. S .. " (" .. #new .. "):<reset> " .. table.concat(new, ", "))
    cecho("\n  <grey>Not yet seen in Season " .. S .. ": <white>" .. #unseen .. "<grey> of " .. known
      .. " known boons (<white>mnem season unseen<grey>).")
  end
  cecho("\n  <grey>Set it by hand: <white>mnem season <n><grey>, back to the date: <white>mnem season auto")
end

-- What do we know about `name`? nil when we have never been offered it.
function M.boonInfo(name)
  if type(name) ~= "string" then return nil end
  return (M.history.boonLibrary or {})[name]
end

-- Record one claimed boon; echoes = how many times we've claimed it this run.
function M._recordClaim(name)
  if not name or name == "" then return end
  -- A spirit-gated boon we cannot benefit from is worth saying out loud at the moment it is
  -- spent, not only when it was offered (v4.7.264). pcall: history recording must not depend on
  -- the Shaman module being present.
  if M._warnAttuneOnClaim then pcall(M._warnAttuneOnClaim, name) end
  local rarity, description = M._histBoonInfo(name)
  local echoes = 1
  for _, c in ipairs(M.history.claims) do
    -- A row that came from the BOON CLAIMED list is ONE row for all its echoes (`onOwnedRow`), so
    -- its own count is read too, not only the number of rows.
    if c.run == M.history.run and c.name == name then
      echoes = math.max(echoes, tonumber(c.echoes) or 1) + 1
    end
  end
  table.insert(M.history.claims, {
    run = M.history.run, ripple = (M.run and M.run.ripple) or 0,
    name = name, rarity = rarity, echoes = echoes, description = description,
  })
  M._historySave()
  -- A claim can change a stat, so a STAT reading from before it is no longer current (v4.7.427).
  if M._statInvalidate then pcall(M._statInvalidate) end
  if not M._quiet() then
    M.echo("Claimed <gold>" .. name .. "<reset>"
      .. (rarity ~= "" and (" (" .. rarity .. ")") or "")
      .. " -- now <gold>" .. echoes .. "<reset> echo(es)")
  end
end

-- A row of BOON CLAIMED (trigger mnemosyne/013): the game's own list of what we hold (v4.7.564).
-- A boon on it that this run's claims do not have is added to them. Everything that asks "what do we
-- hold" reads the claims -- combo progress, conflicts, immunities, permanent afflictions, the bonuses
-- panel -- and the claims miss a boon taken while the reporter was off, or recorded under another run
-- number. A boon that is not on the list is left alone, because a list can be cut short. The count of one
-- that is on it is the game's, up and down (down since v4.7.595: a refused claim had been counted).
-- `boon claimed` is sent once for each wade (`_relatchBoons`).
--
-- `fromList` marks such a row, and it has no `ripple`: the list does not say when we took the boon.
function M.onOwnedRow(name, echoes, rarity)
  if not (M.run and M.run.active) then return false end
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return false end
  local base = (M._baseBoonName and M._baseBoonName(name)) or name
  if type(base) ~= "string" or base == "" then return false end
  local h = M.history
  if type(h.claims) ~= "table" then return false end
  echoes = tonumber(echoes) or 1
  local last, most, rows = nil, 0, {}
  for i, c in ipairs(h.claims) do
    if c.run == h.run and type(c.name) == "string"
      and ((M._baseBoonName and M._baseBoonName(c.name)) or c.name) == base then
      last, most = c, math.max(most, tonumber(c.echoes) or 1)
      rows[#rows + 1] = i
    end
  end
  if last then
    if echoes > most then
      last.echoes = echoes -- the game counts more copies than we saw claimed
    elseif echoes >= 1 and echoes < math.max(most, #rows) then
      for k = #rows, echoes + 1, -1 do table.remove(h.claims, rows[k]) end -- the last claims of it go
      for k = 1, math.min(echoes, #rows) do
        local c = h.claims[rows[k]]
        c.echoes = math.min(tonumber(c.echoes) or 1, echoes)
      end
      if M.bonuses and M.bonuses.refresh then pcall(M.bonuses.refresh) end
    end
    return false
  end
  local _, description = M._histBoonInfo(base)
  table.insert(h.claims, { run = h.run, name = base, rarity = rarity or "", echoes = echoes,
                           description = description, fromList = true })
  -- One save, one panel refresh and one line for the whole list, not one for each row.
  M._ownedAdded = (M._ownedAdded or 0) + 1
  if M._ownedAdded == 1 then
    tempTimer(0.5, function()
      local n = M._ownedAdded or 0
      M._ownedAdded = nil
      M._historySave()
      if M.bonuses and M.bonuses.refresh then pcall(M.bonuses.refresh) end
      if n > 0 and not M._quiet() then
        M.echo("<grey>The game's list has <white>" .. n .. "<grey> boon(s) that this run's record did not have: added.")
      end
    end)
  end
  return true
end

-- list: array of { name, description } from the "Ongoing effects:" block. New to
-- the run -> record; new ever -> add to the all-time library.
function M._recordAffixes(list)
  local run = M.history.run
  for _, a in ipairs(list or {}) do
    if a.name and a.name ~= "" then
      local seen = false
      for _, x in ipairs(M.history.affixes) do
        if x.run == run and x.name == a.name then seen = true break end
      end
      if not seen then
        table.insert(M.history.affixes, { run = run, name = a.name, description = a.description or "" })
        if not M._quiet() then M.echo("Affix <cyan>" .. a.name) end
      end
      if not M.history.library[a.name] then
        M.history.library[a.name] = a.description or ""
      end
    end
  end
  M._historySave()
end

-- Is `name` one of THIS RIPPLE's ongoing effects? The registry's set (017) answers. The history above
-- holds every affix of the run, and an affix ends with its ripple (M.affixesOver, v4.7.597).
-- Case-insensitive substring, so "sanguine" finds "Sanguine Restoration".
--
-- Combat reads this: the "Sanguine Restoration" affix ("Pools of blood shall heal nearby
-- denizens.") is exactly when Inhibit earns its rage, since Inhibit stops a denizen healing.
-- See ataxiaBasher_monkBattlerage.
function M.hasAffix(name)
  if type(name) ~= "string" or name == "" then return false end
  local want = name:lower()
  for n in pairs((ataxiaTemp and ataxiaTemp.mnemAffixes) or {}) do
    if type(n) == "string" and n:lower():find(want, 1, true) then return true end
  end
  return false
end

-- ---------------------------------------------------------------------------
-- Reports (mnem boons | affixes | library)
-- ---------------------------------------------------------------------------

function M.reportBoons()
  local run = M.history.run
  local rows = {}
  for _, c in ipairs(M.history.claims) do if c.run == run then rows[#rows + 1] = c end end
  M.echo("<gold>Run #" .. run .. " -- claimed boons (" .. #rows .. "):")
  if #rows == 0 then return cecho("\n  <grey>(none recorded yet)") end
  for _, c in ipairs(rows) do
    cecho("\n  <gold>" .. c.name .. "<reset>"
      .. ((c.rarity and c.rarity ~= "") and (" (" .. c.rarity .. ")") or "")
      .. " <grey>x" .. tostring(c.echoes or 1) .. " @ripple " .. tostring(c.ripple or "?"))
    if c.description and c.description ~= "" then cecho("\n      <grey>" .. c.description) end
  end
end

function M.reportAffixes()
  local run = M.history.run
  local rows = {}
  for _, a in ipairs(M.history.affixes) do if a.run == run then rows[#rows + 1] = a end end
  M.echo("<gold>Run #" .. run .. " -- active affixes (" .. #rows .. "):")
  if #rows == 0 then return cecho("\n  <grey>(none recorded yet)") end
  for _, a in ipairs(rows) do
    cecho("\n  <cyan>" .. a.name)
    if a.description and a.description ~= "" then cecho("\n      <grey>" .. a.description) end
  end
end

function M.reportLibrary()
  local names = {}
  for name in pairs(M.history.library) do names[#names + 1] = name end
  table.sort(names)
  M.echo("<gold>Affix library (" .. #names .. " known):")
  if #names == 0 then return cecho("\n  <grey>(empty)") end
  for _, name in ipairs(names) do
    cecho("\n  <cyan>" .. name)
    local d = M.history.library[name]
    if d and d ~= "" then cecho("\n      <grey>" .. d) end
  end
end

-- ---------------------------------------------------------------------------
-- THE BOON DATABASE (v4.7.239)
-- ---------------------------------------------------------------------------
-- User: "I would love to do a boons database that captures all of the boons and their effects
-- for safe storage."
--
-- Most of it already existed: `M.history.boonLibrary` has been learning name + description +
-- rarity + maxEchoes from every offer screen since the catalogue was added. What it did NOT
-- have was any way to LOOK at it, and -- the part that matters -- any storage of its own.
--
-- WHY ITS OWN FILE. A boon's description is shown exactly ONCE, on the offer screen, and never
-- again: the BOONS list you read to see what you own is `Boon | Echoes | Rarity` with no
-- description at all. That makes the catalogue genuinely irreplaceable -- if it is lost, the
-- only way to rebuild it is to be offered every boon in the game again. It was living inside
-- `mnemosyne_history.lua` alongside run counters, claims and offers, which are rewritten
-- constantly and are worth nothing next week. Bundling something irreplaceable with something
-- disposable means one bad write loses both.
--
-- So the catalogue is ALSO written to its own file, and loading MERGES rather than replaces --
-- same semantics as `_learnBoon`, where the offer screen supplies the description, the BOONS
-- list supplies rarity and the detail screen supplies maxEchoes, and no source ever blanks a
-- field another one filled. That makes an import safe: a backup can only ever add.
local function boonDbFile()
  if type(getMudletHomeDir) ~= "function" then return nil end
  return getMudletHomeDir() .. "/mnemosyne_boons.lua"
end

function M._boonDbSave()
  local fn = boonDbFile()
  if not fn or type(table.save) ~= "function" then return false end
  -- Saved as a wrapper table rather than the bare catalogue: a version field costs nothing now
  -- and is the difference between a readable file and a guess if the shape ever changes.
  local ok = pcall(table.save, fn, { version = 1, boons = M.history.boonLibrary or {} })
  return ok and true or false
end

-- Merge a stored catalogue in. Never blanks a field that is already filled -- see above.
--
-- FIELD-DRIVEN SINCE v4.7.298, and that is a correctness change rather than tidying: the old
-- body named description/rarity/maxEchoes three times each, so the four fields added in the same
-- release would have been silently dropped on both the add and the enrich path -- a saved
-- catalogue would round-trip through save/load LOSING them. A merge that enumerates its fields
-- inline is a merge that goes stale the next time the record grows.
M.BOON_DB_FIELDS = { "description", "rarity", "maxEchoes", "quote", "category",
                     "unlockedBy", "conflictsWith", "comboBoon", "echoFloor", "unlocksFrom",
                     -- the change detector (v4.7.599)
                     "seenSeason", "baseSeason", "baseDescription", "baseRarity", "baseMaxEchoes",
                     "baseUnlockedBy", "baseConflicts", "baseConflictsKnown", "changedSeason", "newSeason" }
-- `comboBoon` (v4.7.322) is a boolean. The merge below already treats `false` as FILLED (it is not
-- nil, "" or an empty table) and `mergeValue` passes it through, so a known "No" survives
-- save/load and is never overwritten by an import.

-- A FIELD-DRIVEN LOOP MUST STILL RESPECT THE FIELDS' TYPES (deep review, v4.7.298).
--
-- `conflictsWith` is the only entry above that is a TABLE, and making the merge generic put it
-- through a loop written for strings. Two bugs came with that, both fixed here:
--
--   * A plain `cur[f] = rec[f]` ALIASES the source table rather than copying it -- the exact
--     hazard `_learnBoon` guards against two functions above, for this same field, with a
--     comment saying why. The seed is merged at load time (`010_Boon_Seed.lua`), so aliasing
--     would hand the persisted catalogue a reference to a literal that lives for the session.
--   * A table is never `== ""`, so an empty `{}` passes the "is there anything here" test, is
--     merged as though it were data, and then permanently passes the "already filled" test.
--     Nothing would ever refill it: `boonGaps` selects on a missing DESCRIPTION alone.
local function mergeValue(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for _, item in ipairs(v) do                    -- copied, never aliased
    if type(item) == "string" and item ~= "" then out[#out + 1] = item end -- names only (v4.7.322)
  end
  if #out == 0 then return nil end               -- empty list: no information, do not store it
  return out
end

-- THE TYPE A FIELD MUST HAVE (review, v4.7.322). A hand-edited or foreign import could carry
-- `comboBoon = "yes"`: stored, it would count as FILLED and block every later real answer, and
-- only `_enrichOffer`'s own type test kept it off the wire. A value of the wrong type is now no
-- value -- not merged, and an existing one does not count as filled. Only the non-string fields
-- are listed; the rest keep their existing behaviour.
local FIELD_TYPE = { comboBoon = "boolean", conflictsWith = "table", echoFloor = "boolean",
                     unlocksFrom = "table",
                     seenSeason = "number", baseSeason = "number", baseMaxEchoes = "number",
                     changedSeason = "number", newSeason = "number", baseConflicts = "table",
                     baseConflictsKnown = "boolean" }
local function typed(f, v)
  local want = FIELD_TYPE[f]
  if want and v ~= nil and type(v) ~= want then return nil end
  return v
end

function M._boonDbMerge(src)
  if type(src) ~= "table" then return 0, 0 end
  M.history.boonLibrary = M.history.boonLibrary or {}
  local added, enriched = 0, 0
  for name, rec in pairs(src) do
    if type(name) == "string" and name ~= "" and type(rec) == "table" then
      local cur = M.history.boonLibrary[name]
      if not cur then
        local fresh = {}
        for _, f in ipairs(M.BOON_DB_FIELDS) do fresh[f] = mergeValue(typed(f, rec[f])) end
        M.history.boonLibrary[name] = fresh
        added = added + 1
      else
        local touched = false
        for _, f in ipairs(M.BOON_DB_FIELDS) do
          local have = cur[f]
          local empty = (have == nil) or (have == "")
            or (type(have) == "table" and #have == 0)
            or (have ~= nil and typed(f, have) == nil)
          if empty then
            local v = mergeValue(typed(f, rec[f]))
            if v ~= nil and v ~= "" then
              cur[f] = v
              touched = true
            end
          end
        end
        if touched then enriched = enriched + 1 end
      end
    end
  end
  return added, enriched
end

function M._boonDbLoad()
  local fn = boonDbFile()
  if not fn or type(table.load) ~= "function" then return 0, 0 end
  local blob = {}
  local ok = pcall(table.load, fn, blob)
  if not ok then return 0, 0 end
  -- Accept both shapes: the versioned wrapper, and a bare catalogue in case someone hand-edits
  -- or an older export turns up. Refusing to read a file we clearly understand would be
  -- pedantry at the cost of the backup actually working.
  return M._boonDbMerge(blob.boons or blob)
end

-- What do we actually have? Counts, not a dump -- the dump is the report below.
function M.boonDbStats()
  local total, described, rarity, echoes, combo, checked = 0, 0, 0, 0, 0, 0
  local categories = {} -- "Offence" -> count (v4.7.327); only CONTEMPLATE prints a category
  for _, rec in pairs(M.history.boonLibrary or {}) do
    total = total + 1
    if type(rec) == "table" then
      if type(rec.category) == "string" and rec.category ~= "" then
        categories[rec.category] = (categories[rec.category] or 0) + 1
      end
      if rec.description and rec.description ~= "" then described = described + 1 end
      if rec.rarity and rec.rarity ~= "" then rarity = rarity + 1 end
      if rec.maxEchoes then echoes = echoes + 1 end
      if rec.comboBoon == true then combo = combo + 1 end        -- v4.7.322
      if rec.contemplatedAt or rec.comboChecked then checked = checked + 1 end
    end
  end
  return { total = total, described = described, rarity = rarity, echoes = echoes,
           combo = combo, checked = checked, categories = categories }
end

-- The viewer. `filter` matches the name, the description OR the category, so "immune" finds
-- every immunity boon, "battlerage" everything that touches rage, and "offence" every Offence
-- boon (v4.7.327) -- which is the question you actually have when you are staring at an offer
-- screen.
function M.reportBoonDb(filter)
  local lib = M.history.boonLibrary or {}
  local names = {}
  local f = (type(filter) == "string" and filter ~= "") and filter:lower() or nil
  for name, rec in pairs(lib) do
    local hay = (name .. " " .. tostring(type(rec) == "table" and rec.description or "")
      .. " " .. tostring(type(rec) == "table" and rec.category or "")):lower()
    if not f or hay:find(f, 1, true) then names[#names + 1] = name end
  end
  table.sort(names)

  local st = M.boonDbStats()
  M.echo("<gold>Boon database<reset> -- " .. st.total .. " known, " .. st.described
    .. " described, " .. st.rarity .. " with rarity, " .. st.combo .. " combo, "
    .. st.checked .. " contemplated"
    .. (f and ("  <grey>(filter: " .. filter .. " -> " .. #names .. ")<reset>") or ""))
  -- By category (v4.7.327). The rest have not been contemplated yet: only CONTEMPLATE says.
  local cats, nCat = {}, 0
  for c, n in pairs(st.categories or {}) do cats[#cats + 1] = c; nCat = nCat + n end
  table.sort(cats)
  if #cats > 0 then
    local parts = {}
    for _, c in ipairs(cats) do parts[#parts + 1] = "<white>" .. c .. "<grey> " .. st.categories[c] end
    M.echo("<grey>By category: " .. table.concat(parts, "<grey>, ") .. "<grey>; "
      .. (st.total - nCat) .. " not yet contemplated.")
  end
  -- Say what the load-time repair changed (v4.7.322): a description it emptied is text the user
  -- used to see, and a silent change to the catalogue is indistinguishable from data loss.
  if M._repairedBoons and #M._repairedBoons > 0 then
    M.echo("<grey>Repaired at load (a screen line was glued to the text): <cyan>"
      .. table.concat(M._repairedBoons, "<grey>, <cyan>") .. "<grey>. <cyan>mnem boonfill<grey> re-learns any left blank.")
  end
  if #names == 0 then return cecho("\n  <grey>(nothing matches)") end

  for _, name in ipairs(names) do
    local rec = lib[name] or {}
    local col = (M.RARITY_COLOUR and rec.rarity and M.RARITY_COLOUR[rec.rarity]) or "cyan"
    cecho("\n  <" .. col .. ">" .. name .. "<reset>"
      .. (rec.rarity and ("  <grey>" .. rec.rarity) or "")
      .. ((type(rec.category) == "string" and rec.category ~= "") and ("  <white>" .. rec.category) or "")
      .. (rec.maxEchoes and ("  <grey>x" .. rec.maxEchoes) or "")
      .. ((rec.comboBoon == true) and "  <cyan>combo" or "") .. "<reset>")
    if type(rec.unlocksFrom) == "table" and #rec.unlocksFrom > 0 then
      cecho("\n      <cyan>combo: <grey>needs " .. table.concat(rec.unlocksFrom, ", ") .. "<reset>")
    end
    if rec.description and rec.description ~= "" then
      cecho("\n      <grey>" .. rec.description)
      -- Annotate with what we parse out of it, so the database answers the question the
      -- offer screen asks rather than just storing prose.
      local grants = M._immunitiesFrom and M._immunitiesFrom(rec.description) or {}
      local costs = M._boonDrawbacks and M._boonDrawbacks(rec.description) or {}
      if #grants > 0 then
        cecho("\n      <pale_green>immune: <cyan>" .. table.concat(grants, "<reset>, <cyan>") .. "<reset>")
      end
      if #costs > 0 then
        cecho("\n      <indian_red>costs: " .. table.concat(costs, ", ") .. "<reset>")
      end
    end
  end
end

-- REPAIR WHAT WAS ALREADY STORED (v4.7.322). `_learnBoon` now refuses a glued screen line, but a
-- catalogue saved before this version can already hold one: the user's did (Deadly Finesse's
-- "description" is two WADE STATUS lines). Nothing would ever fix it -- `boonGaps` skips a boon
-- that HAS a description -- so the text sat on the bonuses panel for good. Peeled here, once per
-- load (cheap, idempotent); a boon left with no text becomes a gap again and is re-learned.
function M._boonDbRepair()
  local lib = M.history and M.history.boonLibrary
  if type(lib) ~= "table" or not M._splitGluedMeta then return 0, {} end
  local fixed = {}
  for name, rec in pairs(lib) do
    if type(rec) == "table" and type(rec.description) == "string" then
      local rest, glued = M._splitGluedMeta(rec.description)
      if glued then
        rec.description = (rest ~= "") and rest or nil
        local p = M._promoteMeta and M._promoteMeta({ meta = glued }) or {}
        if rec.comboBoon == nil and type(p.comboBoon) == "boolean" then rec.comboBoon = p.comboBoon end
        if rec.category == nil and type(p.category) == "string" then rec.category = p.category end
        fixed[#fixed + 1] = name
      end
      -- A glued "(ECHO) Name: text" row (v4.7.428): before `_parseNamedBlock` took one-space echo
      -- rows, the row was appended to the boon above it. Prose never contains "(ECHO)".
      local d = rec.description
      local at = type(d) == "string" and d:find("%s%(ECHO%)%s")
      if at then
        local head = d:sub(1, at - 1):gsub("%s+$", "")
        rec.description = (head ~= "") and head or nil
        if fixed[#fixed] ~= name then fixed[#fixed + 1] = name end
      end
    end
  end
  table.sort(fixed)
  if #fixed > 0 then
    M._repairedBoons = fixed -- reported by `mnem boondb`
    if M._historySave then pcall(M._historySave) end
  end
  return #fixed, fixed
end

-- Load persisted history at startup, then merge the standalone catalogue over it.
M._historyLoad()
M._ownedAdded = nil -- a reload must not inherit a count whose timer is gone
if M._boonDbLoad then pcall(M._boonDbLoad) end
pcall(M._boonDbRepair)
-- Last, after the catalogue file is merged: the tidy writes both files (v4.7.599).
pcall(M._historyTidy, false, true)
