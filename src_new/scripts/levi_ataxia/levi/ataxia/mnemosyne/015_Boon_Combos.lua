--[[mudlet
type: script
name: Boon Combos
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
    WHICH BOONS COMBO INTO WHICH  (v4.7.328, `mnem combos`)
    ============================================================================

    User, holding the reward: "With every required boon now in hand, the mist of the Mnemosyne
    parts and bestows upon you another: Lightning Soul." -- "I got that for finishing the boon
    combo. We need to boon contemplate those and add them to the database and also start to tie
    which boons combo together to get to the end path of the boon."

    The recipe is printed on the REWARD's own contemplate -- on the ONE sample we have. Whether a
    component's block also carries the line is UNPROVEN: no component has been contemplated and
    read yet. Nothing here depends on the stronger claim (a recipe found on any block is stored the
    same way), so it is written as the weaker one:

        Lightning Soul:
        Rarity:             rare
        Category:           Defence
        Can echo:           No
        Unlocked By:        Argent Scales, Electric Mastery, and Energetic

    So a chain is learnt the first time we contemplate a reward -- which the per-offer chain now
    does for every boon we are offered. `unlocksFrom` (v4.7.328) is that line as a LIST; the
    `unlockedBy` STRING it came from is still stored and still posted to the tracker.

    WHAT THIS MODULE ADDS:
      * `M.comboChains()`  -- every recipe we know, reward -> components.
      * `M.comboFeeds(name)` -- the reverse: which rewards a boon feeds. Built fresh each call
        from the catalogue, because a contemplate can add a chain at any moment.
      * `M.comboProgress(reward)` -- held / missing for THIS RUN, from the claims.
      * `M.comboOfferLines(name, held, offered)` -- the progress lines under a combo boon on the
        offer screen (v4.7.564), printed by `M._echoBoonCallouts` (004).
      * `M.comboGoals(held)` / `M.echoComboGoals(held, offered)` -- the chains this climb has
        started: final boon, parts still to get, effect (v4.7.565). `mnem goals` prints them all; the
        advisor's summary (014) prints those that a boon on the offer screen brings closer (v4.7.592).
      * `M.comboGaps()` -- named components we have never contemplated. The contemplate chain asks
        about one per offer screen, so a recipe fills itself in over a few screens instead of
        needing a command.
      * `M.reportCombos(filter)` -- `mnem combos`: what is close, what is done, what is unknown.
      * `M.onComboBoonGranted(name)` -- the bestowal line (trigger mnemosyne/095): records the free
        boon as claimed, says which chain completed, and queues it for contemplation.

    The advisor (014) reads `comboFeeds` so an option that advances or COMPLETES a chain is worth
    more, and says so.

    A note on where recipes come from: only the game's own text. Nothing here guesses a chain from
    names or themes -- an invented recipe would send the advisor chasing a reward that does not
    exist.
]]--

local M = ataxia.mnemosyne

-- reward -> { components }, from the catalogue (the seed has no recipes).
--
-- CACHED ON THE CATALOGUE (review, v4.7.328). Every caller here calls this, and `scoreBoon` calls
-- it once per offered boon -- a full scan of ~400 entries each time, for a table that only changes
-- when a boon is learnt. `_learnBoon` bumps `M._boonLibGen`; the cache also keys on the library
-- TABLE itself, because the tests (and a history reload) swap it wholesale.
function M.comboChains()
  local lib = (M.history and M.history.boonLibrary) or {}
  local gen = M._boonLibGen or 0
  local c = M._comboCache
  if c and c.lib == lib and c.gen == gen then return c.chains end
  local out = {}
  for name, rec in pairs(lib) do
    if type(rec) == "table" and type(rec.unlocksFrom) == "table" and #rec.unlocksFrom > 0 then
      local parts = {}
      for i, n in ipairs(rec.unlocksFrom) do parts[i] = n end
      out[name] = parts
    end
  end
  M._comboCache = { lib = lib, gen = gen, chains = out }
  return out
end

-- GIVEN, OR ONLY OFFERED? (v4.7.564) `Unlocked By` prints on two kinds of boon. Counted on
-- 2026-12-03 over every offer and claim our history holds (27,286 offers, 6,466 claims):
--   * TWO parts or more (25 rewards): never once on an offer screen. The game gives it when the last
--     part is in hand ("bestows upon you another").
--   * ONE part (Power Up, Renegotiate, Dose of Slike, Dose of Voyria): 742 offers, and every claim of
--     one had been offered. The part only opens it: later screens can show it, and it costs a pick.
function M.comboIsUnlock(reward)
  local parts = M.comboChains()[reward]
  return parts ~= nil and #parts == 1
end

-- Which rewards does this boon feed? (A boon can appear in more than one recipe.)
function M.comboFeeds(name)
  local base = (M._baseBoonName and M._baseBoonName(name)) or name
  local out = {}
  if type(base) ~= "string" then return out end
  for reward, parts in pairs(M.comboChains()) do
    for _, p in ipairs(parts) do
      if p == base then out[#out + 1] = reward; break end
    end
  end
  table.sort(out)
  return out
end

-- This run's progress toward one reward: { reward, parts, held = {}, missing = {}, have, need,
-- complete }. `held` counts a component we have claimed this run; `complete` means the reward
-- itself is already in hand.
function M.comboProgress(reward, held)
  local parts = M.comboChains()[reward]
  if not parts then return nil end
  held = held or (M._heldBoons and M._heldBoons()) or {}
  local p = { reward = reward, parts = parts, held = {}, missing = {},
              complete = held[reward] == true }
  for _, n in ipairs(parts) do
    if held[n] then p.held[#p.held + 1] = n else p.missing[#p.missing + 1] = n end
  end
  p.have, p.need = #p.held, #parts
  return p
end

-- What the OFFER SCREEN says under a combo boon (v4.7.564). The user, at a screen with Ogre's Strike
-- on it: "how close am I to it? How many more do I have to get. Would influence my decision making".
-- For each reward this boon is part of: how many parts we hold, how many with this one, the NAMES
-- that are then still to get, and what the reward does.
--
-- `held` is this run's boons, `offered` the base names on this screen (a set). Returns lines for
-- cecho, closest chain first. A part that a held boon (or this one) rules out is said to be so: "1
-- more" would be wrong when that one can never be taken.
function M.comboOfferLines(name, held, offered)
  local base = (M._baseBoonName and M._baseBoonName(name)) or name
  held, offered = held or {}, offered or {}
  local tracked = (M._heldRunOn and M._heldRunOn()) == true   -- the same test as 004 _heldBoons
  local with = { [base or ""] = true }
  for n in pairs(held) do with[n] = true end

  local rows = {}
  for _, reward in ipairs(M.comboFeeds(base)) do
    local p = M.comboProgress(reward, held)
    local rest = {}
    for _, n in ipairs(p.missing) do if n ~= base then rest[#rest + 1] = n end end
    rows[#rows + 1] = { reward = reward, p = p, rest = rest }
  end
  table.sort(rows, function(a, b)
    if #a.rest ~= #b.rest then return #a.rest < #b.rest end
    return a.reward < b.reward
  end)

  local out = {}
  for _, r in ipairs(rows) do
    local p, names = r.p, {}
    for _, n in ipairs(r.rest) do
      local by
      for _, c in ipairs((M._conflictsFor and M._conflictsFor(n, with)) or {}) do
        if with[c] then by = c; break end
      end
      if by then
        names[#names + 1] = "<indian_red>" .. n .. "<grey> (locked out by " .. by .. ")"
      elseif offered[n] then
        names[#names + 1] = "<yellow>" .. n .. "<grey> (also offered)"
      else
        names[#names + 1] = "<white>" .. n .. "<grey>"
      end
    end
    local list = table.concat(names, ", ")
    local ln = "<gold>" .. r.reward .. "<grey>: "
    if p.complete then
      ln = ln .. "you have it already"
    elseif M.comboIsUnlock(r.reward) then
      ln = ln .. (held[base] and "open already" or "this one opens it")
        .. ": later screens can offer it (it is not given)"
    elseif not tracked then
      ln = ln .. "needs " .. p.need .. " boons, this one and " .. list
        .. " <yellow>(no run is tracked, so what you hold is not known)"
    elseif held[base] then
      ln = ln .. "you hold <white>" .. p.have .. " of " .. p.need .. "<grey>, this one included; "
        .. #r.rest .. " more: " .. list
    elseif #r.rest == 0 then
      ln = ln .. "<green>THIS ONE COMPLETES IT<grey> (you hold " .. p.have .. " of " .. p.need .. ")"
    else
      ln = ln .. "you hold <white>" .. p.have .. " of " .. p.need .. "<grey>; with this one <white>"
        .. (p.have + 1) .. "<grey>, then " .. #r.rest .. " more: " .. list
    end
    out[#out + 1] = ln
    if not p.complete then
      local rec = (M.boonInfo and M.boonInfo(r.reward)) or {}
      local desc = type(rec.description) == "string" and rec.description:gsub("%s+", " ") or ""
      if #desc > 150 then desc = desc:sub(1, 147) .. "..." end
      if desc ~= "" then
        out[#out + 1] = "   <DimGrey>" .. (type(rec.rarity) == "string" and rec.rarity ~= "" and (rec.rarity .. ": ") or "")
          .. desc
      end
    end
  end
  return out
end

-- THE GOALS OF THIS CLIMB (v4.7.565). The user wants one list to decide what to aim for: the final
-- boon, what it does, how many parts we hold, and the NAMES of the parts still to get. The lines of
-- `comboOfferLines` cannot give it: they show only the chains of the boons on the screen.
--
-- Returns the started chains (one part or more held, one or more missing), the nearest to its end
-- first. A reward we have is left out, also when the record lacks one of its parts. A one-part recipe
-- is never in the list: its part is missing (not started) or held (nothing missing). `lockedBy` is set
-- when a boon we hold rules out a missing part, so the chain cannot be completed in this climb.
function M.comboGoals(held)
  held = held or (M._heldBoons and M._heldBoons()) or {}
  local rows = {}
  for reward in pairs(M.comboChains()) do
    local p = M.comboProgress(reward, held)
    if not p.complete and p.have > 0 and #p.missing > 0 then
      for _, n in ipairs(p.missing) do
        for _, c in ipairs((M._conflictsFor and M._conflictsFor(n, held)) or {}) do
          if held[c] and not p.lockedBy then p.lockedPart, p.lockedBy = n, c end
        end
      end
      rows[#rows + 1] = p
    end
  end
  table.sort(rows, function(a, b)
    if (a.lockedBy ~= nil) ~= (b.lockedBy ~= nil) then return b.lockedBy ~= nil end
    local x, y = a.have * b.need, b.have * a.need -- a.have/a.need against b.have/b.need
    if x ~= y then return x > y end
    if #a.missing ~= #b.missing then return #a.missing < #b.missing end
    return a.reward < b.reward
  end)
  return rows
end

-- Print them, each one in full. On an offer screen (`offered` is the set of names on it) only a chain
-- with a missing part ON THAT SCREEN (v4.7.592). The user, at a screen with seven started chains and a
-- part of none of them: "should only show if the still to get is listed IN the current boon options. If
-- not, dont worry about showing it as I cannot get it anyways!" A chain that a held boon rules out is
-- no goal there either. `mnem goals` passes no `offered` and prints every one. Returns how many.
function M.echoComboGoals(held, offered)
  local full = {}
  for _, p in ipairs(M.comboGoals(held)) do
    local here = not offered
    if offered and not p.lockedBy then
      for _, n in ipairs(p.missing) do here = here or offered[n] == true end
    end
    if here then full[#full + 1] = p end
  end
  if #full > 0 then
    M.echo("<gold>Combo goals<reset> <grey>" .. (offered and "on this screen " or "")
      .. "-- the final boon, what you still need for it, and what it does:")
  end
  for _, p in ipairs(full) do
    local rec = (M.boonInfo and M.boonInfo(p.reward)) or {}
    local names = {}
    for _, n in ipairs(p.missing) do
      names[#names + 1] = (offered and offered[n]) and ("<yellow>" .. n .. " (on this screen)<grey>")
        or ("<white>" .. n .. "<grey>")
    end
    -- The rarity is a badge in front of the name, as on the offer rows (007 M.rarityBadge, v4.7.633).
    cecho("\n  <white>" .. p.have .. "/" .. p.need .. "  "
      .. ((type(rec.rarity) == "string" and rec.rarity ~= "") and (M.rarityBadge(rec.rarity) .. " ") or "")
      .. "<gold>" .. p.reward .. "<reset>"
      .. "<grey>  still to get: " .. table.concat(names, ", ") .. "<reset>")
    if p.lockedBy then
      cecho("\n       <indian_red>cannot be completed: " .. p.lockedBy .. " locks out " .. p.lockedPart .. "<reset>")
    end
    -- The whole text, never cut: what the final boon does is what the choice is about.
    local desc = type(rec.description) == "string" and rec.description:gsub("%s+", " ") or ""
    cecho("\n       <grey>" .. (desc ~= "" and desc
      or "(what it does is not known yet -- <cyan>mnem boonfill<grey> will ask)") .. "<reset>")
  end
  return #full
end

-- `mnem goals`
function M.reportGoals()
  local more = " <cyan>mnem combos<grey> lists every final boon, what it does and its parts."
  if not (M._heldRunOn and M._heldRunOn()) then
    M.echo("<grey>No climb is tracked now, so nothing counts as held." .. more)
  elseif M.echoComboGoals() == 0 then
    M.echo("<grey>You hold no part of an unfinished combo in this climb." .. more)
  end
end

-- Components a recipe names that we have never contemplated: no description of our own, or never
-- asked. These are what "add them to the database" means, and the offer-screen chain takes one at
-- a time so a recipe completes itself over a few screens.
function M.comboGaps()
  local out, seen = {}, {}
  local function consider(n)
    if type(n) ~= "string" or n == "" or seen[n] then return end
    seen[n] = true
    local rec = M.boonInfo and M.boonInfo(n)
    local known = type(rec) == "table" and rec.contemplatedAt ~= nil
    if not known and not (M.boonUnknown and M.boonUnknown(n)) then out[#out + 1] = n end
  end
  for _, parts in pairs(M.comboChains()) do
    for _, n in ipairs(parts) do consider(n) end
  end
  -- A BOON WE HOLD BUT HAVE NEVER CONTEMPLATED (review, v4.7.328). A combo REWARD is granted, never
  -- offered, so it is in none of the three sources `boonGaps` walks -- if the one contemplate after
  -- the grant does not land (the offer chain usually still holds the capture slot), nothing would
  -- ever ask again and the reward stays unknown for good. Asking here costs one contemplate.
  for n in pairs((M._heldBoons and M._heldBoons()) or {}) do consider(n) end
  table.sort(out) -- a stable queue: the same gap is asked about first every time
  return out
end

-- `mnem combos [filter]`
function M.reportCombos(filter)
  local chains = M.comboChains()
  local held = (M._heldBoons and M._heldBoons()) or {}
  local f = (type(filter) == "string" and filter ~= "") and filter:lower() or nil
  local rows = {}
  for reward in pairs(chains) do
    local p = M.comboProgress(reward, held)
    local hay = (reward .. " " .. table.concat(p.parts, " ")):lower()
    if not f or hay:find(f, 1, true) then rows[#rows + 1] = p end
  end
  -- Closest to done first: it is the one worth knowing about.
  table.sort(rows, function(a, b)
    if a.complete ~= b.complete then return b.complete end
    if a.have ~= b.have then return a.have > b.have end
    return a.reward < b.reward
  end)
  local inRun = (M._heldRunOn and M._heldRunOn()) == true     -- the same test as 004 _heldBoons
  local gaps = M.comboGaps()
  M.echo("<gold>Boon combos<reset> -- <white>" .. #rows .. "<grey> recipe(s) known"
    .. (f and (" (filter: " .. filter .. ")") or "")
    .. (#gaps > 0 and (", <cyan>" .. #gaps .. "<grey> component(s) not yet contemplated") or "")
    .. ". <grey>A recipe is learnt from the REWARD's contemplate."
    .. (inRun and "" or " <yellow>No run is being tracked, so nothing counts as held.<grey>"))
  if #rows == 0 then
    return cecho("\n  <grey>(none yet -- they arrive as offered boons are contemplated)")
  end
  for _, p in ipairs(rows) do
    local rec = (M.boonInfo and M.boonInfo(p.reward)) or {}
    local mark = p.complete and "<green>HELD" or ("<white>" .. p.have .. "/" .. p.need)
    cecho("\n  " .. mark .. "<reset> "
      .. ((type(rec.rarity) == "string" and rec.rarity ~= "") and (M.rarityBadge(rec.rarity) .. " ") or "")
      .. "<gold>" .. p.reward .. "<reset>"
      .. (rec.category and ("  <white>" .. rec.category) or "") .. "<reset>")
    local parts = {}
    for _, n in ipairs(p.parts) do
      parts[#parts + 1] = (held[n] and ("<green>" .. n) or ("<grey>" .. n)) .. "<reset>"
    end
    cecho("\n      <grey>" .. (M.comboIsUnlock(p.reward) and "can be offered once you hold: " or "needs: ")
      .. table.concat(parts, "<grey>, "))
    if rec.description and rec.description ~= "" then
      cecho("\n      <grey>" .. rec.description)
    else
      -- Also for a reward we HOLD: that is the case where the grant's own contemplate never
      -- landed, and saying nothing there hid it completely (review, v4.7.328).
      cecho("\n      <grey>(not contemplated yet -- <cyan>mnem boonfill<grey> will ask)")
    end
  end
end

-- "With every required boon now in hand, the mist of the Mnemosyne parts and bestows upon you
-- another: Lightning Soul." (trigger mnemosyne/095, live 2026-09-19)
--
-- A boon we never claimed and were never offered: without this it reached neither the run's claims
-- nor the bonuses panel, so a reward we are wearing was invisible to everything that reads them.
function M.onComboBoonGranted(name)
  name = (M._baseBoonName and M._baseBoonName(name)) or name
  if type(name) ~= "string" or name == "" then return false end
  local held = (M._heldBoons and M._heldBoons()) or {}
  -- ONCE PER GRANT (review, v4.7.328). A reconnect replaying the screen, or a pasted log, would
  -- otherwise record a second claim -- and `_recordClaim` reads that as an ECHO, announcing "now 2
  -- echo(es)" for a reward whose own block says it cannot echo.
  if held[name] then return false end
  if ataxiaWades then ataxiaWades.onGranted(name) end -- the wade log (020)
  local p = M.comboProgress(name, held)
  if not (M._quiet and M._quiet()) then
    M.echo("<green>COMBO COMPLETE<reset> -- the Mnemosyne grants <gold>" .. name .. "<reset>"
      .. (p and (" <grey>(" .. table.concat(p.parts, ", ") .. ")") or "") .. "<reset>.")
  end
  -- EVERYTHING A CLAIM DOES (review, v4.7.328). This boon is never offered and never claimed, so
  -- the claim path (`onBoonClaim`) never runs for it: before this it reached the local history and
  -- nothing else -- not the combat flags a boon can latch, not the bonuses panel, not the tracker.
  -- Recording needs a run to belong to; without one the claim would land in the PREVIOUS run's
  -- bucket, so say it and record nothing.
  if not (M.run and M.run.active) then
    M.echo("<grey>(not recorded -- no run is being tracked right now.)")
    return true
  end
  if M._recordClaim then pcall(M._recordClaim, name) end
  if M.latchBoonFlag then pcall(M.latchBoonFlag, name) end
  if M.bonuses and M.bonuses.refresh then pcall(M.bonuses.refresh) end
  -- The tracker's own endpoint for this (v4.7.330): `/boon_received`, not `/boons_selected` --
  -- a combo reward is never offered and never chosen, so reporting it as a selection described an
  -- event that did not happen. Gated like every other report.
  if M._inRun and M._inRun() and M.reportBoonReceived then pcall(M.reportBoonReceived, name) end
  -- Its own contemplate carries the recipe (and the category, and the text), and we have never
  -- seen this boon on an offer screen. The offer chain usually still holds the capture slot right
  -- after a claim, so ONE attempt would quietly do nothing: retry a few times, and `comboGaps`
  -- keeps it on the list if every attempt is beaten to the slot.
  M._contemplateGranted(name, 1)
  return true
end

-- Ask for the granted boon's own block, retrying while something else holds the capture slot.
local GRANT_TRIES, GRANT_GAP = 5, 6
function M._contemplateGranted(name, try)
  if not (tempTimer and M._boonScreenContemplate) then return end
  tempTimer(try == 1 and 1 or GRANT_GAP, function()
    local ok, started = pcall(M._boonScreenContemplate, { { name = name } })
    if not (ok and started) and try < GRANT_TRIES then
      M._contemplateGranted(name, try + 1)
    end
  end)
end
