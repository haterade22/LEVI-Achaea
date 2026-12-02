--- trigger_lib.lua -- read a trigger's patterns, wrap a line the way Achaea does, and evaluate a
--- pattern against one PHYSICAL line (v4.7.351).
---
--- Not a test file (the runner only discovers test_*.lua); load it with dofile.
---
--- WHY THIS EXISTS. Three triggers shipped in v4.7.336-347 matched text that could never arrive in
--- one piece: the user's server wraps at 119-124 columns, the lines were longer, and each pattern
--- either ran past the break or straddled it. Every test passed, because the tests read the trigger
--- FILE for a phrase -- and the phrase was often in the file's own comment. These helpers test the
--- PATTERN against the line as it actually reaches Mudlet.
---
--- The evaluator is deliberately small. It understands exactly the shapes this package uses for
--- line-start matching -- literals, escaped literals, `\d+ \w+ \S+` (optionally captured), `.{m,n}`,
--- a `(?:...){m,n}` group, and a trailing `$` -- plus, since v4.7.414, character classes
--- (`[0-9\.]`, `[^,]`) and alternation inside a group (`(left leg|right leg)`), which the
--- strike triggers' damage lines use. It RAISES on anything else, so a pattern it cannot judge
--- fails loudly instead of passing quietly.

local L = {}

-- Every `- pattern:` in a trigger's YAML header, with its type. Handles single-quoted patterns
-- that YAML folded across lines ('' is an escaped quote inside them).
function L.patterns(path)
  local f = assert(io.open(path), "no such trigger: " .. tostring(path))
  local src = f:read("*a"); f:close()
  local header = src:match("^(.-)%]%]%-%-") or src
  local out, lines = {}, {}
  for ln in (header .. "\n"):gmatch("([^\n]*)\n") do lines[#lines + 1] = (ln:gsub("\r$", "")) end
  local i = 1
  while i <= #lines do
    local raw = lines[i]:match("^%- pattern: (.*)$")
    if raw then
      if raw:sub(1, 1) == "'" then
        -- Closed once the text after the opening quote, with '' escapes removed, ends in a quote.
        local function closed(b)
          local body = b:sub(2):gsub("''", "")
          return body:sub(-1) == "'"
        end
        local buf = raw
        while not closed(buf) and i < #lines do
          i = i + 1
          buf = buf .. " " .. (lines[i]:gsub("^%s+", ""))
        end
        raw = (buf:sub(2, -2):gsub("''", "'"))
      else
        -- A long PLAIN scalar is folded too: its continuation rows are indented and are not the
        -- `type:` key, and YAML joins them with one space ("(left leg|right" + "leg)\.$").
        -- Without this the pattern was read half-way and its type as nil (v4.7.414).
        while lines[i + 1] and lines[i + 1]:match("^%s+%S") and not lines[i + 1]:match("^%s*type:") do
          i = i + 1
          raw = raw .. " " .. (lines[i]:gsub("^%s+", ""))
        end
      end
      local typ = tonumber((lines[i + 1] or ""):match("^%s*type:%s*(%d+)"))
      out[#out + 1] = { pat = raw, type = typ }
    end
    i = i + 1
  end
  return out
end

-- Achaea's word wrap: break at the last space that keeps a row within `width` columns.
function L.wrap(line, width)
  local rows, cur = {}, ""
  for word in line:gmatch("%S+") do
    local cand = (cur == "") and word or (cur .. " " .. word)
    if #cand <= width then cur = cand
    else rows[#rows + 1] = cur; cur = word end
  end
  rows[#rows + 1] = cur
  return rows
end

-- ---------------------------------------------------------------------------------------------
-- A tiny regex evaluator for line-START patterns (type 1, beginning with ^).
-- ---------------------------------------------------------------------------------------------
local CLASS = { d = "%d", w = "[%w_]", S = "%S", s = "%s" }

-- A character class -- `[0-9\.]`, `[\w'\-]`, `[^,]` -- starting at p[i] == "[". Returns the token
-- and the index after its `]`. Added v4.7.414 so the strike triggers' damage-line patterns can be
-- evaluated, not just their start fragments.
local function parseSet(p, i)
  local j, neg, tests = i + 1, false, {}
  if p:sub(j, j) == "^" then neg, j = true, j + 1 end
  local first = j
  while j <= #p do
    local c = p:sub(j, j)
    if c == "]" and j > first then break end
    if c == "\\" then
      local n = p:sub(j + 1, j + 1)
      local cls = CLASS[n]
      if cls then
        tests[#tests + 1] = function(ch) return ch:match("^" .. cls .. "$") ~= nil end
      else
        tests[#tests + 1] = function(ch) return ch == n end
      end
      j = j + 2
    elseif p:sub(j + 1, j + 1) == "-" and j + 2 <= #p and p:sub(j + 2, j + 2) ~= "]" then
      local lo, hi = c:byte(), p:byte(j + 2)
      tests[#tests + 1] = function(ch) local b = ch:byte(); return b >= lo and b <= hi end
      j = j + 3
    else
      tests[#tests + 1] = function(ch) return ch == c end
      j = j + 1
    end
  end
  assert(p:sub(j, j) == "]", "unterminated character class in " .. p)
  local function set(ch)
    local hit = false
    for _, t in ipairs(tests) do
      if t(ch) then hit = true; break end
    end
    return hit ~= neg
  end
  return { set = set }, j + 1
end

-- The index of the next capture group; L.captures sets it to 1 before it parses a pattern.
local nextCapture = 1

-- Parse up to `stop` (")" inside a group). Returns the list of ALTERNATIVES (token lists) -- more
-- than one only inside a group with `|`, as in `(left leg|right leg)` -- and the index of `stop`.
-- Alternation outside a group is not something this package's patterns use, so it raises.
local function parse(p, i, stop)
  local alts, toks = {}, {}
  while i <= #p do
    local c = p:sub(i, i)
    if stop and c == stop then break end
    if c == "|" then
      if not stop then error("trigger_lib: top-level alternation is unsupported in " .. p) end
      alts[#alts + 1] = toks
      toks = {}
      i = i + 1
    else
      local tok
      if c == "\\" then
        local n = p:sub(i + 1, i + 1)
        if CLASS[n] then tok = { class = CLASS[n] } else tok = { lit = n } end
        i = i + 2
      elseif c == "(" then
        local inner, j, capture
        if p:sub(i + 1, i + 2) == "?:" then inner, j = parse(p, i + 3, ")")
        else
          capture, nextCapture = nextCapture, nextCapture + 1
          inner, j = parse(p, i + 1, ")")
        end
        assert(p:sub(j, j) == ")", "unbalanced group in " .. p)
        tok = { group = inner, capture = capture }
        i = j + 1
      elseif c == "[" then
        tok, i = parseSet(p, i)
      elseif c == "." then
        tok = { class = "." }
        i = i + 1
      elseif c == "$" then
        tok = { eol = true }
        i = i + 1
      elseif c:match("[%]%*%?%^{}]") then
        error("trigger_lib: unsupported regex syntax '" .. c .. "' in " .. p)
      else
        tok = { lit = c }
        i = i + 1
      end
      -- quantifier
      local q = p:sub(i, i)
      if q == "+" then tok.min, tok.max = 1, 10000; i = i + 1
      elseif q == "*" then tok.min, tok.max = 0, 10000; i = i + 1
      elseif q == "?" then tok.min, tok.max = 0, 1; i = i + 1
      elseif q == "{" then
        local a, b, j = p:match("^{(%d+),(%d+)}()", i)
        assert(a, "unsupported quantifier in " .. p)
        tok.min, tok.max = tonumber(a), tonumber(b); i = j
      else tok.min, tok.max = 1, 1 end
      toks[#toks + 1] = tok
    end
  end
  alts[#alts + 1] = toks
  return alts, i
end

local match -- forward
local caps = {} -- capture index -> text, of the path that `match` is on

-- Can `tok` match ONE unit at `pos`? Returns the list of possible end positions.
local function one(tok, s, pos)
  if tok.lit then
    if s:sub(pos, pos) == tok.lit then return { pos + 1 } end
    return {}
  elseif tok.class then
    local ch = s:sub(pos, pos)
    if ch == "" then return {} end
    if tok.class == "." or ch:match("^" .. tok.class .. "$") then return { pos + 1 } end
    return {}
  elseif tok.set then
    local ch = s:sub(pos, pos)
    if ch ~= "" and tok.set(ch) then return { pos + 1 } end
    return {}
  elseif tok.group then
    local ends = {}
    for _, alt in ipairs(tok.group) do
      match(alt, 1, s, pos, function(e) ends[#ends + 1] = e end)
    end
    return ends
  end
  return {}
end

-- Enumerate every end position of `toks[k..]` from `pos`, calling `emit(end)`.
function match(toks, k, s, pos, emit)
  if k > #toks then return emit(pos) end
  local tok = toks[k]
  if tok.eol then
    if pos == #s + 1 then return match(toks, k + 1, s, pos, emit) end
    return
  end
  -- repeat tok between min and max times, greedy, backtracking
  local function rep(count, p)
    if count >= tok.min then match(toks, k + 1, s, p, emit) end
    if count >= tok.max then return end
    for _, e in ipairs(one(tok, s, p)) do
      if e > p then
        local old = tok.capture and caps[tok.capture]
        if tok.capture then caps[tok.capture] = s:sub(p, e - 1) end
        rep(count + 1, e)
        if tok.capture then caps[tok.capture] = old end
      end
    end
  end
  rep(0, pos)
end

-- Does the pattern match this ONE physical line (as Mudlet would see it)?
function L.matches(pat, typ, line)
  -- Mudlet's numbering (tools/convert_to_muddler.py PATTERN_TYPE_MAP): 0 substring, 1 regex,
  -- 2 startOfLine, 3 exactMatch. v4.7.351 had 3 as "starts with" -- corrected v4.7.352.
  if typ == 0 then return line:find(pat, 1, true) ~= nil end
  if typ == 2 then return line:sub(1, #pat) == pat end
  if typ == 3 then return line == pat end
  assert(typ == 1, "unknown trigger pattern type " .. tostring(typ))
  if pat:sub(1, 1) ~= "^" then
    error("trigger_lib: only ^-anchored regex patterns are supported, got " .. pat)
  end
  local toks = parse(pat, 2)[1]
  local found = false
  match(toks, 1, line, 1, function() found = true end)
  return found
end

-- The `matches` table Mudlet builds: [1] the matched text, [2].. the captures. Nil when the line does not
-- match. Of several ways to match, the longest match is taken, which is PCRE's choice for the greedy
-- quantifiers these patterns use. A capture inside a capture is not supported (v4.7.559).
function L.captures(pats, line)
  for _, p in ipairs(pats) do
    if p.type ~= 1 then
      if L.matches(p.pat, p.type, line) then return { p.type == 0 and p.pat or line } end
    else
      nextCapture, caps = 1, {}
      local toks, best = parse(p.pat, 2)[1], nil
      match(toks, 1, line, 1, function(e)
        if best and #best[1] >= e - 1 then return end
        best = { line:sub(1, e - 1) }
        for i = 1, nextCapture - 1 do best[i + 1] = caps[i] or "" end
      end)
      if best then return best end
    end
  end
  return nil
end

-- Does ANY pattern of the trigger match this physical line?
function L.anyMatches(pats, line)
  for _, p in ipairs(pats) do
    if L.matches(p.pat, p.type, line) then return true end
  end
  return false
end

return L
