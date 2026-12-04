--[[mudlet
type: script
name: Decision Log
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Misc Scripts
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

--[[
    ============================================================================
    THE DECISION LOG (`why`): the system says what it chose and why
    ============================================================================
    User, 2026-11-28: "Its all about understanding its decision making. So that we can improve it."
    Plan: docs/plans/decision-log.md. Tests: src_new/tests/test_decision_log.lua.

    A FRAME is one round of one system (basher, kite, ...). Inside it the code says:
      ataxiaWhy.open(sys, facts)  ataxiaWhy.skip(name, why, ...)  ataxiaWhy.pick(name, why, ...)
      ataxiaWhy.hold(why, ...)    ataxiaWhy.close([sys])          ataxiaWhy.useLadder(name, rungs)
    A `why` with extra arguments is a string.format pattern, formatted only while the log records,
    so a caller passes numbers and builds no string when the log is off.
    One line, for a decision that is not a ladder:  ataxia_decision(sys, action, why, opts)
      (action "hold" or nil: a hold; opts.skip = { {name, why}, ... }; opts.facts = { k = v }).
    The send wrapper (misc_scripts/031) fills `sent` and `dropped`: ataxiaWhy.onSent(line),
    ataxiaWhy.onDropped(filter, why, line). A record never says "sent" because a caller said so.

    Rules (each pinned by a test):
      * No-op when off, never throws. Every entry runs its body in pcall; a fault turns the log off
        for the session with one echo, and never reaches the round.
      * Frames close by themselves at the end of the Mudlet pass (one tempTimer(0) closer). A frame
        still open when its system opens again is closed as "the round stopped before it finished".
      * One frame per system, at most MAX_FRAMES open; a further one is refused and counted.
        skip/pick/hold go to the newest open frame; with no frame open they record nothing.
      * Within a frame a name appears once (a helper called in the condition and in the body
        overwrites its own entry); at most MAX_SKIPS skips.
      * A frame with no pick, no hold, nothing sent and nothing dropped is recorded as
        "hold: nothing was sent and no reason was given" (silence is not an answer).
      * De-duplication: the same key as the system's last record (system, pick or hold with its
        digits masked, skip names, sent text, dropped filter) is a repeat: n + 1, the newest reasons
        replace the stored ones, nothing is written or printed. A new key writes the old run as an
        R row and the new record as a D row, and prints one line. A repeat only counts within
        `repeatGap` seconds (setting, default 10) of the last one: an older twin is a new D row
        (2026-11-30, a cure record folded into one 67 minutes old was never written).
      * Bounded: frames (MAX_FRAMES), the ring (RING records), skips (MAX_SKIPS per frame), the file
        buffer (MAX_BUF rows, flushed every FLUSH s), the file (FILE_CAP per part, DAY_CAP per day).

    THE FILE: <getMudletHomeDir()>/decisions/<YYYY-MM-DD>_<HHMMSS>_<Class>.log, rows in the fight
    log's shape "<HH:MM:SS.mmm> <kind> <text>":
      # LEVI decision log | version 4.7.540 | started 2026-11-28 14:02:00 | class Magi
      14:02:11.204 D 412 basher | pick hellfumes: ... | skip erode: ...; quake: ... | sent ... | facts hp=62 ...
      14:02:20.410 R 412 x14 9.2s
    D fields after "<id> <sys>" are split on " | " and each starts with its label (pick, hold, skip,
    sent, dropped, facts); an empty field is left out. Inside a reason "|" becomes "/", ";" becomes
    "," in the skip field, a line break becomes a space and a non-ASCII byte becomes "?".
      14:02:11.300 E (LEVI): [CURE] 3 afflictions: cast bloodboil
      14:02:19.800 e x6 8.5s
    E <text>: one line that our code printed in the MAIN window (2026-12-04, the maintainer: "implement
    all of those callouts/echos" into the analysis). `text` is the echo with its colour tags removed
    (cecho <name>, <r,g,b>, <:r,g,b>, </b>; decho <r,g,b:r,g,b>, <r>, <b>; hecho #RRGGBB, #,RRGGBB,
    |cRRGGBB, |r, #r, #b/#i/...; echo has none), each non-ASCII byte "?", trimmed. Each non-empty line
    of one call is its own E row; at most ECHO_ROWS (20) rows from one call, then one row
    "E (<n> more lines)"; a text over ECHO_WIDTH (240) characters is cut to 237 and ends in "...". An
    empty echo writes nothing. "|" stays as it is (an E row has no fields).
    e x<n> <sec>s: an echo repeat run. An E text equal to the LAST written E text, within `repeatGap` s
    of its last occurrence, is not written but counted. When the run ends (a different E text; a flush
    after the run is older than `repeatGap`; `why off`, `file off`, `echoes off`; a connect or a
    disconnect; a new file) one e row is written, stamped at the last occurrence: n counts every
    occurrence (the written one included), sec = last minus first. A run of 1 writes no e row.

    THE ECHO TAP: the globals cecho, decho, hecho and echo are wrapped once (ECHO_FUNCS). A call to the
    main window (one argument, or a first argument nil or "main") is recorded; another window (the Why
    tab, a GUI console) is not. A depth counter records one call once (Mudlet's cecho can call echo);
    the decision log's own main-window lines (mainLine: `why main on`, the `why` command) run one level
    deep, so they are never E rows. The record runs in pcall BEFORE the original, which gets the same
    arguments and returns all its values; a fault in the record follows the fault rule and the echo
    still prints. The true originals live in the global ataxiaWhyEchoTap (not saved, not ataxiaTemp):
    a reload builds new wrappers around them and never wraps a wrapper. Records only while the log is
    on, the file is on and `why echoes` is on (ataxia.settings.why.echoes, default on). NOT covered: a
    script that copied an echo function before 034 loaded (none in src_new at 2026-12-04 outside the
    mapper's proxyTable.disp), insertText/cinsertText/echoLink/print, and any echo to another window.

    THE LIVE VIEW: ataxiaWhy.emit(head, body, colour) writes one line to the "Why" chat tab
    (ataxiagui.Chat.Whycenter of the old layout, else ataxia.chat.whychat of the new chat; W.tabConsole) and, with `why main on`, to the main window on one
    tempTimer(0) per pass (an echo inside a trigger pass that also sends printed as one row since
    Mudlet 5.1.0).

    Session state: ataxiaTemp.why (never saved). Settings: ataxia.settings.why (saved; `or` defaults).
    ============================================================================
]]--

ataxiaWhy = ataxiaWhy or {}
local W = ataxiaWhy

W.RING = 200            -- records kept for `why`
W.MAX_FRAMES = 4        -- frames open at once
W.MAX_SKIPS = 32        -- skips per frame (16 until v4.7.538: a Serpent or Apostate PvP round passed it)
W.FLUSH = 2             -- seconds between file writes
W.MAX_BUF = 2000        -- rows waiting for a write; more are dropped with a note
W.FILE_CAP = 5 * 1024 * 1024   -- bytes per file, then a new part
W.DAY_CAP = 20 * 1024 * 1024   -- bytes per day in all, then the file stops (the tab keeps running)
W.RECENT = 60           -- `why`: the systems that decided in the last RECENT seconds
W.MAX_SENT = 400        -- characters of `sent` kept per frame
W.MAX_MAIN = 50         -- main-window lines waiting for their pass
W.TAB = "Why"           -- the chat tab; its console is ataxiagui.Chat[W.TAB .. "center"]
W.TAB_WIDTH = 0         -- cut a tab line to this many characters (0: no cut; the console wraps)
W.ECHO_ROWS = 20        -- E rows from one echo call, then "(<n> more lines)"
W.ECHO_WIDTH = 240      -- characters of one E text, then cut with "..."
W.ECHO_FUNCS = { "cecho", "decho", "hecho", "echo" }
-- E rows have their own day budget (bytes), so a chatty echo can never fill DAY_CAP and stop the D
-- rows. A prompt painted 2.3 times a second wrote about 2.5 MB an hour of E rows (review probe).
W.ECHO_DAY_CAP = 4 * 1024 * 1024

-- The echo tap's shared state: the true originals, our wrappers (weak keys) and the depth counter.
-- A global outside the saved tables (`ataxia`, `ataxiaBasher`) and outside ataxiaTemp, so a reload
-- finds the originals and never wraps a wrapper.
ataxiaWhyEchoTap = type(ataxiaWhyEchoTap) == "table" and ataxiaWhyEchoTap or {}
local TAP = ataxiaWhyEchoTap
TAP.orig = TAP.orig or {}
TAP.wrappers = TAP.wrappers or setmetatable({}, { __mode = "k" })
TAP.depth = 0

W.COLOURS = { basher = "tan", danger = "red", swarm = "cyan", kite = "orchid", reflect = "light_sky_blue",
  explore = "green", cure = "yellow", pvp = "magenta" }

local HOLD_SILENT = "nothing was sent and no reason was given"
local HOLD_STOPPED = "the round stopped before it finished (an error?)"

-- ---------------------------------------------------------------------------
-- Settings (saved) and session state (never saved)
-- ---------------------------------------------------------------------------
local function cfg()
  ataxia = ataxia or {}
  ataxia.settings = ataxia.settings or {}
  ataxia.settings.why = ataxia.settings.why or {}
  local c = ataxia.settings.why
  if c.on == nil then c.on = true end
  if c.main == nil then c.main = false end
  if c.file == nil then c.file = true end
  if c.echoes == nil then c.echoes = true end
  return c
end
W.cfg = cfg

-- The full shape at load, so a reload or a call before login finds every field.
local SHAPE = {
  dead = false,       -- a fault turned the log off for the session
  faultSaid = false,
  faults = 0,
  frames = {},        -- sys -> open frame
  stack = {},         -- open systems, oldest first
  nOpen = 0,          -- #stack: the one read the hot paths make
  pool = {},          -- sys -> a closed frame to reuse
  poolN = 0,
  closer = false,     -- the tempTimer(0) that closes this pass's frames
  nextId = 0,
  ring = {},
  last = {},          -- sys -> its newest record (the de-dup key)
  records = 0,        -- new records this session
  repeats = 0,
  refused = 0,        -- frames refused (MAX_FRAMES open)
  buf = {},
  bufLost = 0,
  flushT = false,
  path = false,       -- the file of this session (kept over a reload)
  base = false,       -- the path without ".log", for the parts
  part = 1,
  fileBytes = 0,
  dayBytes = 0,
  fileDay = false,
  fileClass = false,
  fileStop = false,   -- the day cap or a failed write stopped the file
  fileStopWhy = false,
  mainQ = {},
  mainT = false,
  handlers = {},
  eRun = false,       -- the echo repeat run: { text, first, last, n } of the last written E row
  echoRows = 0,       -- E rows written this session
  echoBytes = 0,      -- E bytes written today (own budget, W.ECHO_DAY_CAP)
  echoDropped = 0,    -- E rows refused today: the E budget was full
  echoRepeats = 0,    -- echo lines counted into a run instead of written
}

local function st()
  ataxiaTemp = ataxiaTemp or {}
  local w = ataxiaTemp.why
  if not w then
    w = {}
    ataxiaTemp.why = w
  end
  for k, v in pairs(SHAPE) do
    if w[k] == nil then w[k] = (type(v) == "table") and {} or v end
  end
  return w
end

local function now() return (getEpoch and getEpoch()) or os.time() end

local function stampOf(t, ms)
  local s = math.floor(t)
  if not ms then return os.date("%H:%M:%S", s) end
  local m = math.floor((t - s) * 1000 + 0.5)
  if m > 999 then m = 999 end
  return os.date("%H:%M:%S", s) .. string.format(".%03d", m)
end

-- Pure ASCII, one row: a non-ASCII byte becomes "?", a line break a space, "|" (the field
-- separator) "/".
local function clean(s)
  s = tostring(s == nil and "" or s)
  s = s:gsub("[\r\n]+", " "):gsub("[\128-\255]", "?"):gsub("|", "/")
  return s
end

-- The mudlet echo functions read <...> as colour tags.
local function noTags(s) return (tostring(s):gsub("<", "("):gsub(">", ")")) end

-- One display row: pure ASCII, no line break ("|" stays: it separates the parts of a live line).
local function ascii(s)
  s = tostring(s == nil and "" or s)
  s = s:gsub("[\r\n]+", " "):gsub("[\128-\255]", "?")
  return s
end

-- One call one level deep in the echo tap: the decision log's own main-window lines are never E rows
-- (a D record's copy is already a D row). pcall, so the depth always comes back down.
local function quiet(fn, ...)
  TAP.depth = (tonumber(TAP.depth) or 0) + 1
  local ok = pcall(fn, ...)
  TAP.depth = TAP.depth - 1
  return ok
end

-- The main window: a coloured head through cecho, the body through echo, which reads no tags, so a
-- reason prints exactly as written ("<-" included).
local function mainLine(head, body, colour)
  if cecho and echo then
    quiet(cecho, "\n<" .. (colour or "white") .. ">" .. noTags(head) .. "<reset> ")
    quiet(echo, ascii(body))
  elseif ataxiaEcho then
    quiet(ataxiaEcho, noTags(head .. " " .. ascii(body)))
  end
end

local function fmt(why, ...)
  if select("#", ...) > 0 then
    local ok, s = pcall(string.format, tostring(why), ...)
    if ok then return s end
    -- Lua 5.1: string.format("%s", true) and ("%s", nil) raise. Try again with every argument that
    -- is not a number or a string turned into text, so the reader gets the sentence and not the
    -- pattern (v4.7.538; found in Stage 4b).
    local n = select("#", ...)
    local a = { ... }
    for i = 1, n do
      local ty = type(a[i])
      if ty ~= "number" and ty ~= "string" then a[i] = tostring(a[i]) end
    end
    ok, s = pcall(string.format, tostring(why), unpack(a, 1, n))
    return ok and s or tostring(why)
  end
  if why == nil then return nil end
  return tostring(why)
end

local function className()
  local c = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  return type(c) == "string" and c ~= "" and c or "unknown"
end

local function say(msg)
  if ataxiaEcho then pcall(ataxiaEcho, msg) end
end

-- ---------------------------------------------------------------------------
-- The fault rule
-- ---------------------------------------------------------------------------
local function fault(w, err)
  w.dead = true
  w.faults = (tonumber(w.faults) or 0) + 1
  w.frames, w.stack, w.nOpen = {}, {}, 0
  if not w.faultSaid then
    w.faultSaid = true
    say("decision log fault: " .. noTags(clean(err)) .. "; the log is off until `why on` (or a reload).")
  end
end

-- ---------------------------------------------------------------------------
-- The facts snapshot (only for a new record)
-- ---------------------------------------------------------------------------
local function flag(v)
  if type(v) == "number" then return v > 0 and 1 or 0 end
  return v and 1 or 0
end

local function snapshot(extra)
  local a = ataxia or {}
  local v = a.vitals or {}
  local gv = (gmcp and gmcp.Char and gmcp.Char.Vitals) or {}
  local den = 0
  for _ in pairs(a.denizensHere or {}) do den = den + 1 end
  local mp, maxmp = tonumber(v.mp), tonumber(v.maxmp)
  local mpp = (mp and maxmp and maxmp > 0) and math.floor(mp / maxmp * 100 + 0.5) or "?"
  local room = gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.num
  local parts = {
    "hp=" .. tostring(v.hpp or "?"), "mp=" .. tostring(mpp),
    "eq=" .. tostring(gv.eq or "?"), "bal=" .. tostring(gv.bal or "?"),
    "den=" .. den, "tgt=" .. tostring(target or "-"), "room=" .. tostring(room or "?"),
    "shield=" .. flag(a.defences and a.defences.shield), "prone=" .. flag(a.afflictions and a.afflictions.prone),
    "class=" .. className(),
  }
  -- RECKLESS, hp=100 IS NOT REAL (2026-12-04, ripple 45: 307 s of hp=100 rows while we burned). The
  -- reckless flag, and while health is hidden its reason and our estimate (basher/018).
  if a.afflictions and a.afflictions.recklessness then parts[#parts + 1] = "reckless=1" end
  if ataxia_hiddenHpFacts then
    local okH, hf = pcall(ataxia_hiddenHpFacts)
    if okH and type(hf) == "table" then
      parts[#parts + 1] = "hidden=" .. tostring(hf.hidden)
      parts[#parts + 1] = "hpEst=" .. tostring(hf.hpEst or "?")
    end
  end
  if type(extra) == "table" then
    local keys = {}
    for k in pairs(extra) do keys[#keys + 1] = tostring(k) end
    table.sort(keys)
    for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. tostring(extra[k]) end
  end
  return clean(table.concat(parts, " "))
end

-- ---------------------------------------------------------------------------
-- The file
-- ---------------------------------------------------------------------------
function W.dir() return ((getMudletHomeDir and getMudletHomeDir()) or ".") .. "/decisions" end

local function headerRows(w, t)
  return {
    "# LEVI decision log | version " .. tostring(ataxiaVersion) .. " | started "
      .. os.date("%Y-%m-%d %H:%M:%S", math.floor(t)) .. " | class " .. clean(w.fileClass)
      .. (w.part > 1 and (" | part " .. w.part) or ""),
    "# rows: D record, R repeat run, E echo, e echo repeat run, # note. D: <id> <sys>, then labelled fields split on \" | \":"
      .. " pick|hold, skip, sent, dropped, facts (an empty field is left out)",
  }
end

local function armFlush(w)
  if w.flushT or not tempTimer then return end
  w.flushT = tempTimer(W.FLUSH, function()
    local s = ataxiaTemp and ataxiaTemp.why
    if not s then return end
    s.flushT = false
    W.flush()
  end)
end

-- The e row of an echo repeat run (nil for a run of 1).
local function runRow(r)
  if not r or (tonumber(r.n) or 0) < 2 then return nil end
  return stampOf(r.last, true) .. " e x" .. r.n .. " " .. string.format("%.1f", r.last - r.first) .. "s"
end

local flushNow  -- defined below; ensureFile writes the old file's rows first

-- A new file at the first row of a session, a new day or a new class.
local function ensureFile(w, t)
  local day, class = os.date("%Y-%m-%d", math.floor(t)), className()
  if w.path and w.fileDay == day and w.fileClass == class then return end
  -- The echo run ends with the old file: its e row goes before the new header, beside its E row.
  if w.eRun then
    local e = runRow(w.eRun)
    w.eRun = false
    if e then w.buf[#w.buf + 1] = e end
  end
  -- The rows of the old file go to the OLD path before the path changes: a file never starts with the
  -- previous day's rows (tools/wade_db.py read_decisions places a row by its file's header).
  if w.path and #w.buf > 0 then flushNow(w) end
  if w.fileDay ~= day then
    w.dayBytes = 0
    if w.fileStop and w.fileStopWhy == "day" then w.fileStop, w.fileStopWhy = false, false end
  end
  local dir = W.dir()
  if lfs and lfs.mkdir then pcall(lfs.mkdir, dir) end
  local safe = class:gsub("[^%w_%-]", "")
  w.base = dir .. "/" .. os.date("%Y-%m-%d_%H%M%S", math.floor(t)) .. "_" .. (safe ~= "" and safe or "unknown")
  w.path = w.base .. ".log"
  w.part, w.fileBytes, w.fileDay, w.fileClass = 1, 0, day, class
  for _, r in ipairs(headerRows(w, t)) do w.buf[#w.buf + 1] = r end
end

local function row(w, text, t)
  if not cfg().file or w.fileStop then return end
  t = t or now()
  ensureFile(w, t)
  if #w.buf >= W.MAX_BUF then
    w.bufLost = w.bufLost + 1
    return
  end
  w.buf[#w.buf + 1] = text
  armFlush(w)
end
W._row = row

-- End the echo repeat run: its e row (a run of 1 writes none).
local function endEchoRun(w)
  local r = w.eRun
  if not r then return end
  w.eRun = false
  local e = runRow(r)
  if e then row(w, e, r.last) end
end

-- `final` (a connect, a disconnect, `why off`, `file off`, `echoes off`) ends the echo run; the flush
-- clock ends it only when it is older than `repeatGap`, so a run that can still grow stays one run.
function flushNow(w, final)
  local r = w.eRun
  if r and (final or (now() - (tonumber(r.last) or 0)) > (tonumber(cfg().repeatGap) or 10)) then endEchoRun(w) end
  if #w.buf == 0 and w.bufLost == 0 then return end
  if not w.path or w.fileStop then
    w.buf, w.bufLost = {}, 0
    return
  end
  if w.bufLost > 0 then
    w.buf[#w.buf + 1] = "# " .. w.bufLost .. " rows dropped: more than " .. W.MAX_BUF .. " waited for one write"
    w.bufLost = 0
  end
  local data = table.concat(w.buf, "\n") .. "\n"
  w.buf = {}
  if w.dayBytes + #data > W.DAY_CAP then
    data = "# the day cap (" .. W.DAY_CAP .. " bytes) is reached: the file stops here; the tab and `why` keep running\n"
    w.fileStop, w.fileStopWhy = true, "day"
    say("Decision log: the day's file cap is reached; the file stops until tomorrow (the tab keeps running).")
  elseif w.fileBytes > 0 and w.fileBytes + #data > W.FILE_CAP then
    w.part = w.part + 1
    w.path = w.base .. "_part" .. w.part .. ".log"
    w.fileBytes = 0
    data = table.concat(headerRows(w, now()), "\n") .. "\n" .. data
  end
  local f = io.open(w.path, "a")
  if not f then
    w.fileStop, w.fileStopWhy = true, "write"
    say("Decision log: cannot write " .. tostring(w.path) .. "; the file is off (the tab keeps running).")
    return
  end
  f:write(data)
  f:close()
  w.fileBytes = w.fileBytes + #data
  w.dayBytes = w.dayBytes + #data
end

function W.flush(final)
  local w = st()
  local ok, err = pcall(flushNow, w, final)
  if not ok then fault(w, err) end
end

-- ---------------------------------------------------------------------------
-- The echoes: E and e rows (the echo tap)
-- ---------------------------------------------------------------------------
-- What Mudlet reads as a colour or style tag, by function (echo reads none).
local function stripTags(kind, s)
  if kind == "cecho" then
    s = s:gsub("<[%w_,:]*>", ""):gsub("</[biuso]>", "")
  elseif kind == "decho" then
    s = s:gsub("<[%d,:]+>", ""):gsub("<r>", ""):gsub("</?[biuso]>", "")
  elseif kind == "hecho" then
    s = s:gsub("|c%x%x%x%x%x%x,%x%x%x%x%x%x", ""):gsub("|c%x%x%x%x%x%x", ""):gsub("|r", "")
    s = s:gsub("#%x%x%x%x%x%x,%x%x%x%x%x%x%x%x", ""):gsub("#%x%x%x%x%x%x,%x%x%x%x%x%x", "")
    s = s:gsub("#,%x%x%x%x%x%x%x%x", ""):gsub("#,%x%x%x%x%x%x", ""):gsub("#%x%x%x%x%x%x", "")
    s = s:gsub("#r", ""):gsub("#/?[biuso]", "")
  end
  return s
end
W._stripTags = stripTags

-- One E text: written, or counted into the run of the last written E text.
local function echoRow(w, text, t)
  local r = w.eRun
  if r and r.text == text and (t - r.last) <= (tonumber(cfg().repeatGap) or 10) then
    r.n = r.n + 1
    r.last = t
    w.echoRepeats = (tonumber(w.echoRepeats) or 0) + 1
    return
  end
  endEchoRun(w)
  local line = stampOf(t, true) .. " E " .. text
  local day = os.date("%Y-%m-%d", math.floor(t))
  if w.echoDay ~= day then w.echoDay, w.echoBytes, w.echoDropped = day, 0, 0 end -- the budget is for one day
  local used = tonumber(w.echoBytes) or 0
  if used + #line + 1 > W.ECHO_DAY_CAP then
    -- The E budget is full: no E row; D rows still go (they have the rest of DAY_CAP).
    if (tonumber(w.echoDropped) or 0) == 0 then
      row(w, "# the echo budget (" .. W.ECHO_DAY_CAP .. " bytes of E rows a day) is reached: no more E rows today; D rows go on", t)
    end
    w.echoDropped = (tonumber(w.echoDropped) or 0) + 1
    return
  end
  w.echoBytes = used + #line + 1
  w.echoRows = (tonumber(w.echoRows) or 0) + 1
  row(w, line, t)
  w.eRun = { text = text, first = t, last = t, n = 1 }
end

-- True when the call comes from a function that only paints the prompt row: the prompt line
-- (ataxiaPromptSub: one cecho for each colour segment, about 16 for each prompt) or the Magi's
-- "Target: Burns" piece. Read from the call stack, so it needs no wrapper and no edit of those files and
-- holds in any load order and after a reload. Stack: here(1) <- recordEcho(2) <- pcall(3) <- wrapper(4)
-- <- the caller(5); the scan goes a little deeper for a helper between.
local function paintsPrompt()
  if not (debug and debug.getinfo) then return false end
  local a = type(ataxiaPromptSub) == "function" and ataxiaPromptSub or nil
  local b = type(magi) == "table" and type(magi.offense) == "table" and type(magi.offense.promptEcho) == "function"
    and magi.offense.promptEcho or nil
  if not (a or b) then return false end
  for lvl = 3, 8 do
    local info = debug.getinfo(lvl, "f")
    if not info then return false end
    if info.func == a or info.func == b then return true end
  end
  return false
end

-- One echo call: `kind` is the function's name, `n` its argument count.
local function recordEcho(kind, n, a1, a2)
  local w = (ataxiaTemp and ataxiaTemp.why) or st()
  if w.dead or w.fileStop then return end
  local c = cfg()
  if not (c.on and c.file and c.echoes ~= false) then return end
  local text
  if n <= 1 then text = a1
  elseif a1 == nil or a1 == "main" then text = a2
  else return end -- another window: the Why tab, a GUI console
  if text == nil then return end
  text = stripTags(kind, tostring(text)):gsub("[\128-\255]", "?"):gsub("\r", "\n")
  -- A prompt piece with no line break only paints the prompt row: not recorded (the prompt is not a
  -- decision, and 16 rows a prompt filled the file).
  if not text:find("\n", 1, true) and paintsPrompt() then
    w.echoPromptSkips = (tonumber(w.echoPromptSkips) or 0) + 1
    return
  end
  local t = now()
  local count = 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    line = line:match("^%s*(.-)%s*$")
    if line ~= "" then
      count = count + 1
      if count <= W.ECHO_ROWS then
        if #line > W.ECHO_WIDTH then line = line:sub(1, W.ECHO_WIDTH - 3) .. "..." end
        echoRow(w, line, t)
      end
    end
  end
  if count > W.ECHO_ROWS then echoRow(w, "(" .. (count - W.ECHO_ROWS) .. " more lines)", t) end
end
W._recordEcho = recordEcho

local function finishEcho(ok, ...)
  TAP.depth = (tonumber(TAP.depth) or 1) - 1
  if TAP.depth < 0 then TAP.depth = 0 end
  if not ok then error((...), 0) end
  return ...
end

-- A wrapper around one true original. The record first (in pcall: a fault there follows the fault
-- rule and never stops the echo), then the original with the same arguments and all its returns.
local function makeWrapper(kind, orig)
  local wrapper
  wrapper = function(...)
    TAP.depth = (tonumber(TAP.depth) or 0) + 1
    if TAP.depth == 1 then
      local w = ataxiaTemp and ataxiaTemp.why
      if not (w and w.dead) then
        local ok, err = pcall(recordEcho, kind, select("#", ...), ...)
        if not ok then
          local s = ataxiaTemp and ataxiaTemp.why
          if s then fault(s, err) end
        end
      end
    end
    return finishEcho(pcall(orig, ...))
  end
  TAP.wrappers[wrapper] = orig -- the function it wraps: a reload unwraps exactly this one
  return wrapper
end

-- Wrap each echo function once. A global that is one of our wrappers (an earlier load) is rebuilt
-- around the function IT wraps; any other function is the original now (a later replacement included).
function W.installEchoTap()
  for _, kind in ipairs(W.ECHO_FUNCS) do
    local cur = _G[kind]
    if type(cur) == "function" then
      local inner = TAP.wrappers[cur] or cur
      TAP.orig[kind] = inner
      _G[kind] = makeWrapper(kind, inner)
    end
  end
end

-- ---------------------------------------------------------------------------
-- The live view
-- ---------------------------------------------------------------------------
-- The Why tab's console: the old ataxiagui layout's when it exists (ataxiagui.Chat.Whycenter), else the
-- new chat's (ataxia.chat.whychat, build_windows/012_buildChat.lua; the live profile has
-- ataxia.usegui = false). The second result names the layout, "old" or "new"; with no console it is nil
-- and the reason.
function W.tabConsole()
  local chat = ataxiagui and ataxiagui.Chat
  local old = chat and chat[W.TAB .. "center"]
  if old then return old, "old" end
  local new = ataxia and ataxia.chat and ataxia.chat[W.TAB:lower() .. "chat"]
  if new then return new, "new" end
  return nil, "no Why tab: neither the old ataxiagui chat nor the new chat is built"
end

local function flushMain()
  local w = st()
  w.mainT = false
  local q = w.mainQ
  w.mainQ = {}
  for _, m in ipairs(q) do mainLine("[why] " .. m[1], m[2], m[3]) end
end

-- One line: `head` (the time and the system, coloured) and `body` (plain text, printed as is).
-- The tab when it exists; the main window too with `why main on`, on one tempTimer(0) per pass.
function W.emit(head, body, colour)
  local w = st()
  colour = colour or "white"
  head, body = ascii(head), ascii(body)
  if W.TAB_WIDTH and W.TAB_WIDTH > 0 and #head + 1 + #body > W.TAB_WIDTH then
    body = body:sub(1, math.max(0, W.TAB_WIDTH - #head - 4)) .. "..."
  end
  local con, layout = W.tabConsole()
  if con then
    local ok = pcall(function()
      con:cecho("<" .. colour .. ">" .. noTags(head) .. "<reset> ")
      con:echo(body .. "\n")
    end)
    -- The new chat marks a tab that is not open as unread (violet border, the count in its label).
    if ok and layout == "new" and type(ataxiagui_chatNoteLine) == "function" then
      pcall(ataxiagui_chatNoteLine, W.TAB)
    end
  end
  if cfg().main then
    if #w.mainQ < W.MAX_MAIN then w.mainQ[#w.mainQ + 1] = { head, body, colour } end
    if not w.mainT and tempTimer then
      w.mainT = tempTimer(0, function() pcall(flushMain) end)
    end
  end
end

-- ---------------------------------------------------------------------------
-- Records
-- ---------------------------------------------------------------------------
local function skipText(rec, sep, wrap)
  local out = {}
  for i = 1, #rec.sn do
    local why = clean(rec.sw[i])
    if sep == "; " then why = why:gsub(";", ",") end
    out[#out + 1] = wrap and (rec.sn[i] .. " (" .. why .. ")") or (rec.sn[i] .. ": " .. why)
  end
  for _, g in ipairs(rec.gaps or {}) do
    out[#out + 1] = wrap and (g .. " (not taken, no reason recorded)") or (g .. ": not taken (no reason recorded)")
  end
  return table.concat(out, sep)
end

local function dRow(rec)
  local p = { rec.id .. " " .. rec.sys }
  if rec.pick then p[#p + 1] = "pick " .. clean(rec.pick) .. ": " .. clean(rec.pickWhy) end
  if rec.hold then p[#p + 1] = "hold " .. clean(rec.hold) end
  if #rec.sn > 0 or (rec.gaps and #rec.gaps > 0) then p[#p + 1] = "skip " .. skipText(rec, "; ") end
  if rec.sent then p[#p + 1] = "sent " .. clean(rec.sent) end
  if rec.dropped then p[#p + 1] = "dropped " .. clean(rec.dropped) end
  p[#p + 1] = "facts " .. rec.facts
  return table.concat(p, " | ")
end
W._dRow = dRow

local function liveBody(rec)
  local b
  if rec.dropped then
    b = "DROPPED by " .. rec.dropped .. (rec.pick and (" (pick " .. rec.pick .. ")") or "")
  elseif rec.pick then
    b = rec.pick .. " <- " .. tostring(rec.pickWhy or "")
  elseif rec.hold then
    b = "HOLD <- " .. rec.hold
  else
    b = "SENT " .. tostring(rec.sent)
  end
  if #rec.sn > 0 then b = b .. " | skip: " .. skipText(rec, "; ", true) end
  return b
end
W._liveBody = liveBody

local function headOf(rec)
  local sys = rec.sys
  return stampOf(rec.t) .. " " .. sys .. string.rep(" ", math.max(1, 8 - #sys))
end

local function mask(s) return (tostring(s or ""):gsub("%d+", "#")) end

local function keyOf(f)
  return f.sys .. "\1" .. (f.pick or "") .. "\1" .. mask(f.pick and f.pickWhy or f.hold) .. "\1"
    .. table.concat(f.sn, ",", 1, f.nSkip) .. "\1" .. (f.sent or "") .. "\1" .. (f.droppedBy or "")
end

-- The frame is final: filter by its ladder, key it, and record or count it.
local function finish(w, f)
  local t = now()
  if not (f.pick or f.hold or f.sent or f.dropped) then f.hold = HOLD_SILENT end
  if f.over then
    f.nSkip = f.nSkip + 1
    f.sn[f.nSkip], f.sw[f.nSkip] = "(more)", f.over .. " further skipped option(s) were not kept"
    f.over = nil
  end
  local gaps
  if f.ladder and f.pick then
    local rank = {}
    for i, r in ipairs(f.ladder) do rank[r] = i end
    local pi = rank[f.pick]
    if pi then
      -- Rungs below the pick were never reached in an if/elseif ladder: drop their skips.
      local n = 0
      local have = {}
      for i = 1, f.nSkip do
        local ri = rank[f.sn[i]]
        if not (ri and ri > pi) then
          n = n + 1
          f.sn[n], f.sw[n] = f.sn[i], f.sw[i]
          have[f.sn[n]] = true
        end
      end
      for i = n + 1, f.nSkip do f.sn[i], f.sw[i] = nil, nil end
      f.nSkip = n
      -- Ladder order (an inline rung records its reason before the helpers run): a stable
      -- insertion sort by rank; a name off the ladder keeps its place after the rungs.
      for i = 2, n do
        local nm, wy = f.sn[i], f.sw[i]
        local ri = rank[nm] or 1000
        local j = i - 1
        while j >= 1 and (rank[f.sn[j]] or 1000) > ri do
          f.sn[j + 1], f.sw[j + 1] = f.sn[j], f.sw[j]
          j = j - 1
        end
        f.sn[j + 1], f.sw[j + 1] = nm, wy
      end
      for i = 1, pi - 1 do
        local r = f.ladder[i]
        if not have[r] then
          gaps = gaps or {}
          gaps[#gaps + 1] = r
        end
      end
    end
  end
  local key = keyOf(f)
  local last = w.last[f.sys]
  -- A REPEAT IS RECENT (2026-11-30, the Dyissan death). The class-cure heartbeat's bloodboil at
  -- 10:08:27 was keyed like `cure` #377 of 09:20:54 (the digits are masked) and folded into it: no D
  -- row, and the R row is written only when a different record of that system follows, which never
  -- came. A record whose twin is older than `repeatGap` seconds (default 10) is a new D row.
  local gap = tonumber(cfg().repeatGap) or 10
  if last and last.key == key and (t - (tonumber(last.lastAt) or t)) <= gap then
    last.n = last.n + 1
    last.lastAt = t
    last.pickWhy, last.hold, last.dropped = f.pickWhy, f.hold, f.dropped
    for i = 1, f.nSkip do last.sw[i] = f.sw[i] end
    w.repeats = w.repeats + 1
    return last
  end
  if last and last.n > 1 then
    row(w, stampOf(last.lastAt, true) .. " R " .. last.id .. " x" .. last.n .. " "
      .. string.format("%.1f", last.lastAt - last.t) .. "s", last.lastAt)
  end
  w.nextId = w.nextId + 1
  local sn, sw = {}, {}
  for i = 1, f.nSkip do sn[i], sw[i] = f.sn[i], f.sw[i] end
  local rec = { id = w.nextId, t = f.t or t, lastAt = t, sys = f.sys, key = key, n = 1,
    pick = f.pick, pickWhy = f.pickWhy, hold = f.hold, sn = sn, sw = sw, gaps = gaps,
    sent = f.sent, dropped = f.dropped, facts = snapshot(f.facts) }
  w.ring[(rec.id - 1) % W.RING + 1] = rec
  w.last[f.sys] = rec
  w.records = w.records + 1
  row(w, stampOf(rec.t, true) .. " D " .. dRow(rec), rec.t)
  W.emit(headOf(rec), liveBody(rec), W.COLOURS[rec.sys] or "white")
  return rec
end

-- ---------------------------------------------------------------------------
-- Frames
-- ---------------------------------------------------------------------------
local function closeF(w, sys)
  local f = w.frames[sys]
  if f == nil then return end
  w.frames[sys] = nil
  for i = #w.stack, 1, -1 do
    if w.stack[i] == sys then table.remove(w.stack, i) end
  end
  w.nOpen = #w.stack
  if f == false then return end -- a refused frame: nothing to record
  -- The wade log (mnemosyne/020) tags our attacks with the pick of the basher round whose command the game runs: it gets the
  -- pick and what the round sent, and stamps it at the game's run line. Read only; its entry runs in pcall.
  if sys == "basher" and f.pick and f.sent and ataxiaWades and ataxiaWades.onRound then ataxiaWades.onRound(f.pick, f.sent) end
  finish(w, f)
  if not w.pool[sys] and w.poolN < 8 then
    w.pool[sys] = f
    w.poolN = w.poolN + 1
  end
end

local function closeAll()
  local w = st()
  w.closer = false
  if w.dead then return end
  local ok, err = pcall(function()
    for i = #w.stack, 1, -1 do closeF(w, w.stack[i]) end
  end)
  if not ok then fault(w, err) end
end

local function openF(w, sys, facts)
  sys = tostring(sys or "?")
  local old = w.frames[sys]
  if old ~= nil then
    if old and not (old.pick or old.hold or old.sent or old.dropped) then old.hold = HOLD_STOPPED end
    closeF(w, sys)
  end
  local real = 0
  for _, s in ipairs(w.stack) do if w.frames[s] then real = real + 1 end end
  if real >= W.MAX_FRAMES then
    -- Refused and counted, never allocated. A marker (false) keeps this system's skip/pick/hold
    -- from landing in another system's frame until it closes.
    w.refused = w.refused + 1
    if #w.stack < 2 * W.MAX_FRAMES then
      w.frames[sys] = false
      w.stack[#w.stack + 1] = sys
      w.nOpen = #w.stack
      if not w.closer and tempTimer then w.closer = tempTimer(0, closeAll) end
    end
    return
  end
  local f = w.pool[sys]
  if f then
    w.pool[sys] = nil
    w.poolN = w.poolN - 1
    for i = 1, f.nSkip do f.sn[i], f.sw[i] = nil, nil end
  else
    f = { sn = {}, sw = {} }
  end
  f.sys, f.t, f.facts, f.nSkip = sys, now(), facts, 0
  f.pick, f.pickWhy, f.hold, f.sent, f.dropped, f.droppedBy, f.ladder = nil, nil, nil, nil, nil, nil, nil
  w.frames[sys] = f
  w.stack[#w.stack + 1] = sys
  w.nOpen = #w.stack
  if not w.closer and tempTimer then w.closer = tempTimer(0, closeAll) end
end

local function top(w) return w.frames[w.stack[#w.stack]] end

local function skipF(w, name, why, ...)
  local f = top(w)
  if not f then return end
  name = tostring(name)
  if f.pick == name then return end
  why = fmt(why, ...)
  for i = 1, f.nSkip do
    if f.sn[i] == name then f.sw[i] = why; return end
  end
  -- Over the bound: count it. finish() says how many were not kept; a silent drop would read as
  -- "this option was never looked at".
  if f.nSkip >= W.MAX_SKIPS then f.over = (f.over or 0) + 1; return end
  f.nSkip = f.nSkip + 1
  f.sn[f.nSkip], f.sw[f.nSkip] = name, why
end

local function pickF(w, name, why, ...)
  local f = top(w)
  if not f then return end
  name = tostring(name)
  f.pick, f.pickWhy = name, fmt(why, ...)
  for i = 1, f.nSkip do
    if f.sn[i] == name then
      table.remove(f.sn, i)
      table.remove(f.sw, i)
      f.nSkip = f.nSkip - 1
      break
    end
  end
end

local function holdF(w, why, ...)
  local f = top(w)
  if f then f.hold = fmt(why, ...) end
end

-- ---------------------------------------------------------------------------
-- The public API. Each entry: one read when off, its body in pcall, a fault turns the log off.
-- ---------------------------------------------------------------------------
local function S() local t = ataxiaTemp; return t and t.why end

-- True while the log records and a frame is open: callers test it before building a reason.
function W.live()
  local w = S()
  return (w and w.nOpen and w.nOpen > 0) and true or false
end

-- The session state (ataxiaTemp.why, built with its full shape if it is missing).
function W.state() return st() end

function W.on()
  local w = S()
  return (w and not w.dead and cfg().on) and true or false
end

function W.open(sys, facts)
  local w = S() or st()
  if not w or w.dead then return end
  local ok, err = pcall(function()
    if not cfg().on then return end
    openF(w, sys, facts)
  end)
  if not ok then fault(w, err) end
end

function W.close(sys)
  local w = S()
  if not (w and w.nOpen and w.nOpen > 0) then return end
  local ok, err = pcall(closeF, w, sys or w.stack[#w.stack])
  if not ok then fault(w, err) end
end

function W.skip(name, why, ...)
  local w = S()
  if not (w and w.nOpen and w.nOpen > 0) then return end
  local ok, err = pcall(skipF, w, name, why, ...)
  if not ok then fault(w, err) end
end

function W.pick(name, why, ...)
  local w = S()
  if not (w and w.nOpen and w.nOpen > 0) then return end
  local ok, err = pcall(pickF, w, name, why, ...)
  if not ok then fault(w, err) end
end

function W.hold(why, ...)
  local w = S()
  if not (w and w.nOpen and w.nOpen > 0) then return end
  local ok, err = pcall(holdF, w, why, ...)
  if not ok then fault(w, err) end
end

-- The rungs of the newest frame's ladder, in priority order (the order of an if/elseif ladder).
-- `rungs` is the caller's own table, kept by reference (no copy per round).
function W.useLadder(name, rungs)
  local w = S()
  if not (w and w.nOpen and w.nOpen > 0) then return end
  local ok, err = pcall(function()
    local f = top(w)
    if f and type(rungs) == "table" then f.ladder, f.ladderName = rungs, name end
  end)
  if not ok then fault(w, err) end
end

-- From the send wrapper (misc_scripts/031) only: what went out, after every filter.
function W.onSent(line)
  local w = S()
  if not (w and w.nOpen and w.nOpen > 0) then return end
  local ok, err = pcall(function()
    local f = top(w)
    if not f then return end
    local s = tostring(line)
    if f.sent then s = f.sent .. " + " .. s end
    if #s > W.MAX_SENT then s = s:sub(1, W.MAX_SENT) .. "..." end
    f.sent = s
  end)
  if not ok then fault(w, err) end
end

-- From the send wrapper only: a filter removed the line.
function W.onDropped(filter, why, line)
  local w = S()
  if not (w and w.nOpen and w.nOpen > 0) then return end
  local ok, err = pcall(function()
    local f = top(w)
    if not f then return end
    f.droppedBy = tostring(filter)
    f.dropped = tostring(filter) .. ": " .. tostring(why) .. " (" .. tostring(line) .. ")"
  end)
  if not ok then fault(w, err) end
end

-- One decision in one line (no frame). action "hold" (or nil) records a hold.
function ataxia_decision(system, action, why, opts)
  local w = S() or st()
  if not w or w.dead then return end
  local ok, err = pcall(function()
    if not cfg().on then return end
    local f = { sys = tostring(system or "?"), t = now(), sn = {}, sw = {}, nSkip = 0 }
    if action == nil or action == "hold" then f.hold = fmt(why) or HOLD_SILENT
    else f.pick, f.pickWhy = tostring(action), fmt(why) end
    if type(opts) == "table" then
      f.facts = opts.facts
      for _, s in ipairs(opts.skip or {}) do
        if f.nSkip < W.MAX_SKIPS then
          f.nSkip = f.nSkip + 1
          f.sn[f.nSkip], f.sw[f.nSkip] = tostring(s[1]), tostring(s[2])
        end
      end
    end
    finish(w, f)
  end)
  if not ok then fault(w, err) end
end
W.decision = ataxia_decision

-- ---------------------------------------------------------------------------
-- The `why` command (aliases/.../configs/038_Why.lua)
-- ---------------------------------------------------------------------------
local function out(s) mainLine("[why]", s, "DimGrey") end

local function recs(filter, limit)
  local w = st()
  local list = {}
  local lo = math.max(1, w.nextId - W.RING + 1)
  for id = w.nextId, lo, -1 do
    local r = w.ring[(id - 1) % W.RING + 1]
    if r and r.id == id and (not filter or filter(r)) then
      list[#list + 1] = r
      if limit and #list >= limit then break end
    end
  end
  return list
end
W._records = recs

local function oneLine(r) return "#" .. r.id .. " " .. headOf(r) .. liveBody(r) .. (r.n > 1 and (" (x" .. r.n .. ")") or "") end

local function full(r)
  out("#" .. r.id .. " " .. headOf(r) .. (r.pick and ("pick " .. r.pick .. ": " .. tostring(r.pickWhy)) or ("hold: " .. tostring(r.hold))))
  if r.pick and r.hold then out("    hold: " .. r.hold) end
  for i = 1, #r.sn do out("    skip " .. r.sn[i] .. ": " .. tostring(r.sw[i])) end
  for _, g in ipairs(r.gaps or {}) do out("    " .. g .. ": not taken (no reason recorded)") end
  if r.sent then out("    sent: " .. r.sent) end
  if r.dropped then out("    dropped: " .. r.dropped) end
  out("    facts: " .. r.facts)
  if r.n > 1 then
    out(string.format("    repeated x%d over %.1fs (last seen %.1fs ago)", r.n, r.lastAt - r.t, now() - r.lastAt))
  end
end

function W.status()
  local c, w = cfg(), st()
  out("Decision log: " .. (w.dead and "OFF (a fault)" or (c.on and "on" or "off"))
    .. " | main window " .. (c.main and "on" or "off") .. " | file " .. (c.file and "on" or "off")
    .. (w.fileStop and (" (stopped: " .. tostring(w.fileStopWhy) .. ")") or "")
    .. " | echoes " .. (c.echoes ~= false and "on" or "off")
    .. " | tab " .. (W.tabConsole() and "present" or "absent"))
  out("  records " .. w.records .. ", repeats " .. w.repeats .. ", frames refused " .. w.refused
    .. ", faults " .. w.faults .. ", frames open " .. w.nOpen
    .. ", echo rows " .. tostring(w.echoRows) .. ", echo repeats " .. tostring(w.echoRepeats))
  out("  file: " .. (w.path and (tostring(w.path) .. " (" .. w.fileBytes .. " bytes, " .. w.dayBytes .. " today)")
    or ("none yet; folder " .. W.dir())))
end

local function setFlag(key, val)
  cfg()[key] = val
  if ataxia_saveSettings then pcall(ataxia_saveSettings) end
end

function W.command(arg)
  arg = tostring(arg or ""):lower():match("^%s*(.-)%s*$")
  local w = st()
  if arg == "" then
    local t, seen, list = now(), {}, {}
    for _, r in ipairs(recs(function(r) return t - r.lastAt <= W.RECENT end)) do
      if not seen[r.sys] then seen[r.sys] = true; list[#list + 1] = r end
    end
    if #list == 0 then return out("why: no system decided in the last " .. W.RECENT .. " s (why <n> for older records).") end
    for _, r in ipairs(list) do full(r) end
    return
  end
  local n = tonumber(arg)
  if n then
    n = math.max(1, math.min(50, math.floor(n)))
    local list = recs(nil, n)
    if #list == 0 then return out("why: no records yet.") end
    for i = #list, 1, -1 do out(oneLine(list[i])) end
    return
  end
  if arg == "on" then
    w.dead, w.faultSaid = false, false
    setFlag("on", true)
    return out("Decision log: on.")
  end
  if arg == "off" then
    setFlag("on", false)
    w.frames, w.stack, w.nOpen = {}, {}, 0
    W.flush(true)
    return out("Decision log: off.")
  end
  local part, onoff = arg:match("^(%a+)%s+(%a+)$")
  if (part == "main" or part == "file" or part == "echoes") and (onoff == "on" or onoff == "off") then
    -- Off: the echo run's e row and the waiting rows go out first, while the file still takes rows.
    if (part == "file" or part == "echoes") and onoff == "off" then W.flush(true) end
    setFlag(part, onoff == "on")
    if part == "file" and onoff == "on" and w.fileStopWhy == "write" then w.fileStop, w.fileStopWhy = false, false end
    return out("Decision log: " .. (part == "main" and "main window " or (part == "file" and "file " or "echoes in the file ")) .. onoff .. ".")
  end
  if arg == "status" then return W.status() end
  if arg:match("^%a+$") then
    local list = recs(function(r) return r.sys == arg end, 10)
    if #list == 0 then return out("why: no records of '" .. arg .. "' in the last " .. W.RING .. ".") end
    for i = #list, 1, -1 do full(list[i]) end
    return
  end
  out("Usage: why | why <n> | why <system> | why on|off | why main on|off | why file on|off | why echoes on|off | why status")
end

-- ---------------------------------------------------------------------------
-- Load and reload
-- ---------------------------------------------------------------------------
do
  local w = st()
  cfg()
  -- Timers and handlers of the old copy die with the reload; frames of an interrupted pass go.
  if w.closer and killTimer then pcall(killTimer, w.closer) end
  if w.flushT and killTimer then pcall(killTimer, w.flushT) end
  if w.mainT and killTimer then pcall(killTimer, w.mainT) end
  w.closer, w.flushT, w.mainT = false, false, false
  w.frames, w.stack, w.nOpen = {}, {}, 0
  w.dead, w.faultSaid = false, false
  if w.path then
    w.buf[#w.buf + 1] = stampOf(now(), true) .. " # reloaded, version " .. tostring(ataxiaVersion)
  end
  if #w.buf > 0 then armFlush(w) end
  if killAnonymousEventHandler then
    for _, id in ipairs(w.handlers) do pcall(killAnonymousEventHandler, id) end
  end
  w.handlers = {}
  if registerAnonymousEventHandler then
    -- A new login starts a new file; a disconnect writes what waits.
    w.handlers[#w.handlers + 1] = registerAnonymousEventHandler("sysConnectionEvent", function()
      W.flush(true)
      local s = st()
      s.path = false
    end)
    w.handlers[#w.handlers + 1] = registerAnonymousEventHandler("sysDisconnectionEvent", function() W.flush(true) end)
  end
  -- The echo tap: wrapped once; a reload rebuilds the wrappers around the stored originals.
  local okTap, errTap = pcall(W.installEchoTap)
  if not okTap then say("decision log: the echo tap failed: " .. noTags(clean(errTap))) end
end
