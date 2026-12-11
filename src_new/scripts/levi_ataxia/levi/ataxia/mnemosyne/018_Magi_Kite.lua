--[[mudlet
type: script
name: Magi Kite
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
    THE MAGI KITE (v4.7.530; the fly out v4.7.531): cast, get out, come back
    ============================================================================
    User, 2026-11-27: "Cooldown Abilities via Boons > Stormhammer if not in danger (health) > Run if
    in danger (health) > hit and run with stormhammer". Hit and run is "Cast, step out, return":
    cast, step to a near room, come back when equilibrium is up (in a one-cast room: when healed
    up, 2026-12-04), cast again. Danger is the escape
    line the tower retreat already uses (`mnem swarm escapeat`, S._cfg().escapeAt, default 35%).
    And: "stormhammer only for denizens 3 plus, not 1 or 2. Staffcast is better usage there."
    And (v4.7.531): "both flying and moving rooms should hit and run. Fly, sip health, eat cure,
    land, hit, fly, sip, land, etc". So OUTDOORS, when flight is possible, the "out" is a FLY.

    WHO: a Magi (gmcp class), in the tower (ataxiaBasher.inMnemosyne), with the kite able to move
    (K.movable: swarm tactics on, basher on, manual movement). The EXPLORER IS NOT NEEDED (2026-11-30,
    the Tsol'dasi death, test_tsoldasi_death_2026_11_30.lua): the room graph is the ripple map, and a
    running kite is driven by its own clock and by S.onVitals. With the explorer off the ladder, the
    ground recovery and the hover cannot act, so the kite hands them nothing: it waits next door or in
    the air instead, and a lethal hit makes it leave without a cast. Nobody else: every entry point
    asks K.wanted first, and for any other class or outside the tower the kite answers no and changes
    nothing (test_magi_tower_kite.lua proves both).
    A CAUSE (2026-11-30): the reflection stand's hand-off (basher/017, K.handOff) and the danger
    level's "the swarm cannot leave" (basher/001) start a kite above the escape line; its first move
    is the way out, with no cast (K.leaveNow).

    THE CYCLE, one phase at a time, state on ataxiaTemp.magiKite (session state: never saved):
      cast  in the fight room. The basher's round carries the kite's hit (basher/002
            ataxiaBasher_magiKiteHit: stormhammer at 3 when 3+ denizens and the mana allow it,
            else `staff cast horripilation`). Attacks are NOT held.
      out   the game's CAST LINE came (K.onCast, triggers magi_offense_tracking/022 and 023): the
            step to a near cleared room is queued as one entry (S._queueMove, alias lvmove), the
            queue is cleared first, and ataxiaTemp.magiKiteHold holds the attack dispatcher
            (basher/001) so the next round's `queue addclearfull` cannot delete the step. Movement
            waits for equilibrium ("You are recovering equilibrium and cannot move yet.",
            kb/mechanics/balance-and-queueing.md), so the step goes when the cast's equilibrium is
            back, not at once.
      away  landed. After K.SETTLE (the denizen list lags the room change) a room with denizens in
            it is the new fight room (they followed: the user's rule, hit them there the same way).
            An empty one: if going back is safe (K.healthPermits), step back in, held the same way.
            In a ONE-CAST room (k.hot, below) also healed up first (K.healedUp: returnAt, cured,
            above 1.5 rounds of the known blows; the same before a LAND above a one-cast room).
      back  landed in the fight room again: the cast phase. The step back is a WALK (K.backVerb):
            a leap or a mountjump costs 1.0 s of balance and holds the first cast (OURS,
            kb/mechanics/balance-and-queueing.md, "What a move costs").
    ONE CAST PER VISIT (2026-12-04, the fire elementals death, user: "1 AOE, run, and then return,
    1 aoe, would've worked here"): above the escape line, a room whose denizens' known attacks
    (K.noteBlow from S.noteRoomHit, session memory per denizen kind, K.roomBlows) add up to half our
    safe health or more starts the kite on the first round (K.roomHot via K.owns). One cast, out,
    heal up next door, walk back in, cast first. test_magi_kite_fire_elementals_2026_12_04.lua.
    THE FLY OUT (v4.7.531), chosen at each cast line when K.flyWhyNot() is nil: outdoors
    (S._indoors), flight allowed (S._canFly: no Deluge, no ripple latch S.grounded, not bound), the
    air worth being in (S._canHover: not ablaze), and no fly refused earlier in this kite:
      up    `cq all`, then one queue entry `stand/fly` (S._queueMove), held like a step. Airborne
            only on the game's evidence: gmcp "Flying above" (S._gmcpFlying) or the ring's line
            (022 -> S.onFlightUp, stamped after this fly). Re-sent once able for K.FLY_RESEND (an
            eaten command). No evidence by S.FLY_CONFIRM_MAX (10 s), or flight became impossible:
            REFUSED -- `cq all`, no more flying this kite, and the step out instead (or a stop).
      air   up. A ground denizen cannot reach us (live 2026-07-26: "While airborne, melee cannot
            reach us", .claude/projects/mnemosyne/07-explorer.md). SSC sips and eats on its own;
            the kite sends neither. LAND when balance and equilibrium are back (S._moveAble), at
            least one eat clock up (K.EAT_WINDOW) AND a health sip seen since takeoff
            (ataxiaTemp.healthSipAt, balances/002) or one sip clock up (K.SIP_WINDOW), and landing
            is safe (K.healthPermits). Not safe, or still not ready at K.AIR_MAX: the swarm's
            recovery hover takes the flight (S._convertToHover), which lands at recoverAt and cured.
            Company in the sky (a flyer) or knocked down: no flying this ripple (S.grounded).
      down  `land` sent directly (we hold balance and equilibrium; nothing queued can be wiped), re-
            sent every K.LAND_RESEND. Landed on the land line (S.flightDownAt) or gmcp's room name
            without "Flying above". Then the cast phase. Not landed by K.MOVE_MAX: the hover owns it.
    Every stop while up lands us (or hands the flight to the hover); a stop with the fly still queued
    sends `cq all` so it cannot lift us after the kite is gone.
    The step-out and the fly are stamped on the game's line, never when the round is built or the key
    is pressed (.claude/AGENTS.md, "Stamp on the confirmation line").

    THE END: in the cast phase, health back to `returnAt` (85%) and cured (S._fitToEscape) -- the bar
    the U-turn rule uses for going back into a room we fled, and the kite goes back into its fight
    room every cycle. One definition, not a second opinion that drifts. It has no bleed clause: the
    fight is on. The clear room (S._mayReturn) and the way back in ("away", "air") wait for the bleed
    hold (mnemosyne/008 M._bleedHold, 2026-12-11).

    WHAT IT REPLACES AND WHAT IT OBEYS (the full table: .claude/projects/mnemosyne/08-magi-kite.md):
      * the one-retreat rule (v4.7.482) and the U-turn rule: the kite's steps are neither read nor
        spent as retreats. It leaves and re-enters the SAME fight, which is what "kill what is in
        this room" wanted; the ping-pong between two fights that rule stopped is stopped here by
        K.FOLLOW_MAX.
      * it does not start (K.wanted) on Prey, pursuit (S._pursued), a boon that sheds pursuers (the
        panic tumble owns that), a lethal hit here (the ladder leaves without a cast), lava, a
        recovery, a tumble or escape in flight, or a last stand already holding; nor in a room the
        escape bound holds (S._escapeBoundWhy, mnemosyne/009, 2026-12-07), which each step out reads too.
      * it stops (K.stop, with the reason echoed) on: no cleared room next door, a step that never
        happened, the denizens following K.FOLLOW_MAX steps in a row, a lethal hit in the cast phase,
        going back being unsafe (then the ground recovery heals here, S._recoverHere), the fight
        room clear, the cast line not seen K.MISS_MAX times, the tower left, the swarm off.
        A stop that is a failure leaves the room to the ladder for K.COOL seconds.
    ============================================================================
]]--

ataxia.mnemosyne = ataxia.mnemosyne or {}
local M = ataxia.mnemosyne
M.magiKite = M.magiKite or {}
local K = M.magiKite

K.SETTLE = 1.5     -- seconds after a move before the denizen list is the new room's (S.PURSUIT_SETTLE)
K.MOVE_MAX = 12    -- a step not landed this long after it was queued is lost: stormhammer's 6.00 s BASE
                   -- equilibrium, then the move, with room to spare (S.MOVE_WATCH_MAX is the same 12)
K.CAST_GRACE = 1.0 -- our equilibrium went in the cast phase; the cast line must come within this
K.MISS_MAX = 2     -- equilibrium spent this many times in a row with no cast line: the kite stops
K.FOLLOW_MAX = 2   -- steps in a row that the denizens followed: the kite stops and we fight there
K.COOL = 10        -- after a failure stop, the ladder has the room for this long
K.HIT_MEMORY = 30  -- the lethal-hit window (S.LETHAL_HIT_MEMORY)
K.TICK = 0.5       -- the kite's own clock while it runs (a quiet room sends no prompts)
K.AWAY_MAX = 20    -- seconds we may wait in the near room for balance and equilibrium before healing there
-- The fly out (v4.7.531). The two cure clocks are the medians of ALL LOGS (mostly other players;
-- kb/mechanics/foundations.md, "Sip" 4.40 and "Eat" 1.50). Cure clocks are not equilibrium, so the
-- Diadem factor does not apply; ours are not measured separately.
K.FLY_RESEND = 2   -- able (balance, equilibrium) this long and still not up: queue the fly again (the hover's 2 s tick)
K.EAT_WINDOW = 1.5 -- up at least one eat clock before we land
K.SIP_WINDOW = 4.4 -- with no health sip seen, up at least one sip clock before we land
K.AIR_MAX = 20     -- up this long without being able to land: the recovery hover has the flight
K.LAND_RESEND = 1.5 -- `land` again while gmcp still says we are up
-- ONE CAST PER VISIT (2026-12-04, the fire elementals death). The lines of one attack arrive in one
-- packet (basher/001 ATTACK_GAP), one attack prints each damage type once (a cloud: fire, then
-- asphyxiation), and its rows follow one attack line: a type seen again, or another attack line,
-- starts the next attack. File locals, not fields of K: K lives on the saved ataxia.mnemosyne, and a
-- saved field would outrank the code after the merge (review 2026-12-04).
local ATTACK_GAP = 0.25
local HEAL_MAX = 60    -- seconds waiting to heal up for a one-cast room; then one round of the known blows is enough
local HEAL_BLOWS = 1.5 -- healed up: health above this many rounds of the fight room's known blows
local HEAL_GIVEUP = 120 -- seconds: past this the heal-up wait ends whatever the reason (fix review 2026-12-04)

ataxiaTemp = ataxiaTemp or {}
-- Reload-safety: timers do not survive a reload, so no kite does either.
if ataxiaTemp.magiKiteT then pcall(killTimer, ataxiaTemp.magiKiteT) end
ataxiaTemp.magiKite, ataxiaTemp.magiKiteT, ataxiaTemp.magiKiteHold = nil, nil, nil

local function now() return (getEpoch and getEpoch()) or os.time() end
local function st() return ataxiaTemp and ataxiaTemp.magiKite end
local function S() return M.swarm end
local function cur() return M.map and M.map.current end

local function echo(msg)
  local sw = S()
  if sw and sw._echo then sw._echo("<orchid>[kite]<reset> " .. tostring(msg))
  elseif ataxiaEcho then ataxiaEcho("[kite] " .. tostring(msg)) end
end

-- The decision log (misc_scripts/034): the kite's starts, stops, refusals worth saying, and the
-- choice of the way out (fly or step) are `kite` records. A record changes no return and no state.
local function decide(action, why, opts)
  if ataxia_decision then ataxia_decision("kite", action, why, opts) end
end

-- One line per reason, at most every 5 s: these run on every prompt.
local function sayOnce(key, msg)
  local t = now()
  if ataxiaTemp.magiKiteSaid == key and (t - (tonumber(ataxiaTemp.magiKiteSaidAt) or 0)) < 5 then return end
  ataxiaTemp.magiKiteSaid, ataxiaTemp.magiKiteSaidAt = key, t
  echo(msg)
end

local function hpNow(hp)
  return tonumber(hp) or (ataxia_effHpp and ataxia_effHpp())
    or tonumber(ataxia and ataxia.vitals and ataxia.vitals.hpp) or 100
end

local function denizens()
  if ataxiaBasher_magiRoomIds then return #ataxiaBasher_magiRoomIds() end
  return (M._denizenCount and M._denizenCount()) or 0
end

local function isMagi()
  local c = gmcp and gmcp.Char and gmcp.Char.Status and gmcp.Char.Status.class
  return type(c) == "string" and c:lower():find("magi", 1, true) == 1
end

function K.enabled()
  local sw = S()
  local c = sw and sw._cfg and sw._cfg()
  return not (c and c.magiKite == false)
end

function K.active() return st() ~= nil end

-- A move of the kite is queued or under way: out, back, up, down. The class-cure heartbeat holds for
-- it (can(x)/003). The waits (away, air) are not moves: the heal-up there needs us cured, and the
-- heartbeat's cure must go (fix review 2026-12-04; magiKiteHold also stands in the waits).
local MOVE_PHASES = { out = true, back = true, up = true, down = true }
function K.movePending()
  local k = st()
  return k ~= nil and MOVE_PHASES[k.phase] == true
end

-- CAN THE KITE MOVE US? (2026-11-30, the Tsol'dasi death: "not kiting: the explorer is off" while a
-- mystic took 40% a blow.) The kite needs the swarm module's tools (the one-entry move, the move
-- watch, the verbs, the flight evidence) and the basher in manual movement, NOT the explorer: the
-- room graph is the ripple map (mnemosyne/005, kept by its own gmcp.Room.Info handler whether the
-- explorer runs or not). Swarm tactics on (`mnem swarm on`), the basher on, manual movement.
-- True, or false and why.
function K.movable()
  local sw = S()
  if not sw then return false, "the swarm module is not loaded" end
  local c = sw._cfg and sw._cfg() or {}
  if c.enabled ~= true then return false, "swarm tactics are off" end
  if not (ataxiaBasher and ataxiaBasher.enabled == true) then return false, "the basher is off" end
  if ataxiaBasher.manual ~= true then return false, "the basher is not in manual-movement mode" end
  return true
end

-- The explorer runs (and with it the swarm's ladder, its recovery loop and its hover, which are all
-- driven by the explorer's tick, mnemosyne/008 M._exploreTick). With it off, NONE of them can act:
-- the kite then keeps every job it would hand them (a yield to a path that cannot act is an attack,
-- .claude/AGENTS.md).
local function ladderLive()
  local sw = S()
  return (sw and sw._enabled and sw._enabled()) and true or false
end
K.ladderLive = ladderLive

-- The cast phase, in the fight room: the round carries the kite's hit (basher/002).
function K.castReady()
  local k = st()
  if not k then return false, "no kite" end
  if k.phase ~= "cast" then return false, "the kite is " .. tostring(k.phase) end
  if cur() ~= k.fight then return false, "not in the fight room" end
  return true
end

-- ---------------------------------------------------------------------------
-- Where to step: a CLEARED room next door (S._exitRank 1: visited, not just fled, not the swarm
-- room), never lava, never our own standing icewall, planar only. The room we came in by first
-- (S._backDir, the walked edge), then the rest in sorted order, so a room picks the same door each
-- time. An unexplored room is refused: the kite goes there every cycle, and it can hold anything.
-- ---------------------------------------------------------------------------
function K.outDir()
  local sw, MAP = S(), M.map
  local here = cur()
  if not (sw and MAP and here) then return nil, "no map" end
  local room = MAP.rooms and MAP.rooms[here]
  if not (room and room.exits) then return nil, "this room's exits are not known" end
  local walled = sw.wallRaised and sw.wallRaised[here]
  walled = (type(walled) == "string" and MAP.normDir and MAP.normDir(walled)) or nil
  local function ok(short)
    local long = short and MAP.normDir and MAP.normDir(short)
    if not long or long == walled then return false end
    if not (MAP.OFFSETS and MAP.OFFSETS[long]) then return false end
    if M.edgeIsLava and M.edgeIsLava(here, long) then return false end
    return sw._exitRank and sw._exitRank(short) == 1
  end
  local back = sw._backDir and select(1, sw._backDir())
  if back and ok(back) then return back end
  local dirs = {}
  for d in pairs(room.exits) do dirs[#dirs + 1] = d end
  table.sort(dirs)
  for _, d in ipairs(dirs) do
    local short = MAP.shortDir and MAP.shortDir(d) or d
    if ok(short) then return short end
  end
  return nil, "no cleared room next door"
end

-- Is going back into the fight room safe? Not dying fast (the damage watchdog, or raw health at the
-- panic floor), and no single attack of the last K.HIT_MEMORY seconds as big as our health (the
-- lethal rule of v4.7.514, read for any room: the fight room is where those hits were taken).
function K.healthPermits()
  local sw = S()
  if sw and sw._dyingFast and sw._dyingFast() then return false, "dying fast (damage rate or the panic floor)" end
  if ataxiaBasher_biggestHitHere then
    local big = ataxiaBasher_biggestHitHere(K.HIT_MEMORY, true)
    local hp = (ataxiaBasher_safeHp and ataxiaBasher_safeHp()) or tonumber(ataxia.vitals and ataxia.vitals.hp)
    if big and hp and hp > 0 and big >= hp then
      return false, "one hit in there took " .. big .. " and we have " .. hp
    end
  end
  return true
end

-- ---------------------------------------------------------------------------
-- ONE CAST PER VISIT (2026-12-04). The maintainer, on the fire elementals death
-- (kb/raw/live/fire_elementals_kite_death_2026-12-04.txt): "We know we can use a skill, and the balance
-- and the incoming damage (to a point) and there are 3 denizens. So, the correct decision should've been
-- use the aoe one time, and then run to safe room. Heal up. Use skill again as hit and run."
-- We stood for a quake and a surge (two equilibriums, 5.2 s) at full health, and the kite started only at
-- 67%. The incoming damage is known before the first blow when these denizens hit us before: every
-- `Health lost:` line that the swarm lays on one denizen (S.noteRoomHit, its S._roomHitSource) is summed
-- into that denizen's attack, and the biggest attack of each kind of denizen is kept per ripple.
-- Run state on ataxiaTemp: a reload keeps it; a new run (M.onRunStart, 004) or a Mudlet restart learns
-- again from the first blows.
-- ---------------------------------------------------------------------------
local function ripple() return (M.run and tonumber(M.run.ripple)) or 0 end

-- How many hostile denizens of the kind `key` (ataxiaBasher_mobKey) are in this room.
local function kindHere(key)
  local own, n = ataxiaBasher_isOwnDenizen, 0
  for _, name in pairs((ataxia and ataxia.denizensHere) or {}) do
    if type(name) == "string" and not (own and own(name)) then
      local k2 = ataxiaBasher_mobKey and ataxiaBasher_mobKey(name) or name:lower()
      if k2 == key then n = n + 1 end
    end
  end
  return n
end

-- One `Health lost:` line laid on the denizen `key` (a mob key, basher/001 ataxiaBasher_mobKey).
-- `text` is the attack line above it (S.noteRoomHit): two attackers of the same kind in one packet
-- print two attack lines (13:14:59.259: a swipe of 648, then a cloud of 932 + 1887), so another line
-- starts another attack. Returns the attack's sum so far, or nil and why nothing was filed.
function K.noteBlow(key, amount, dtype, nowT, text)
  amount = tonumber(amount) or 0
  if type(key) ~= "string" or key == "" or amount <= 0 then return nil, "no denizen or no damage" end
  local r = ripple()
  -- No ripple known (outside a run, or before its first ripple line): a blow filed under 0 would speak
  -- for every ripple after it (review 2026-12-04).
  if r <= 0 then return nil, "no ripple known" end
  nowT = tonumber(nowT) or now()
  dtype = tostring(dtype or "?"):lower()
  text = (type(text) == "string" and text:find("%S")) and text or nil
  local a = ataxiaTemp.magiKiteBlowNow
  -- Another attack line splits only when two of this kind are here (fix review 2026-12-04): with one, a
  -- hazard line between a cloud's two rows (13:14:58.149: fire 808, the heave and trauma lines, then
  -- asphyxiation 1771) would cut the cloud's 2579 to 1771.
  local split = text and a and a.text and text ~= a.text and kindHere(key) > 1
  local same = a and a.key == key and (nowT - a.last) >= 0 and (nowT - a.last) <= ATTACK_GAP
    and not a.types[dtype] and not split
  if not same then
    a = { key = key, sum = 0, last = nowT, types = {}, text = text }
    ataxiaTemp.magiKiteBlowNow = a
  end
  a.sum, a.last, a.types[dtype] = a.sum + amount, nowT, true
  a.text = a.text or text
  local rec = ataxiaTemp.magiKiteBlows
  if type(rec) ~= "table" then rec = {}; ataxiaTemp.magiKiteBlows = rec end
  local byRipple = rec[key]
  if type(byRipple) ~= "table" then byRipple = {}; rec[key] = byRipple end
  if a.sum > (tonumber(byRipple[r]) or 0) then byRipple[r] = a.sum end
  return a.sum
end

-- This kind of denizen's attack: its biggest in the MOST RECENT ripple at or below this one where it
-- was seen (review 2026-12-04, the maintainer's coordinator: a ripple with an affix such as Tenderised
-- Flesh must not speak for the rest of the session; a deeper ripple's record would overstate a shallow
-- one). The number and the ripple, or nil.
function K.knownBlow(key)
  local rec = ataxiaTemp.magiKiteBlows
  local byRipple = type(rec) == "table" and rec[key]
  if type(byRipple) ~= "table" then return nil end
  local r, at = ripple(), nil
  for rr in pairs(byRipple) do
    rr = tonumber(rr)
    if rr and rr <= r and (not at or rr > at) then at = rr end
  end
  if not at then return nil end
  return byRipple[at], at
end

-- The room's known blows: one attack from each hostile denizen here, from the record. Returns the sum,
-- how many of the denizens here are known, how many are here, and a short list ("3 lesser fire
-- elemental 3031").
function K.roomBlows()
  local own = ataxiaBasher_isOwnDenizen
  local sum, known, here, per = 0, 0, 0, {}
  for _, name in pairs((ataxia and ataxia.denizensHere) or {}) do
    if type(name) == "string" and not (own and own(name)) then
      here = here + 1
      local key = ataxiaBasher_mobKey and ataxiaBasher_mobKey(name) or name:lower()
      local b = key and K.knownBlow(key)
      if b then
        sum, known = sum + b, known + 1
        local p = per[key]
        if not p then p = { n = 0, b = b }; per[key] = p end
        p.n = p.n + 1
      end
    end
  end
  local parts = {}
  for key, p in pairs(per) do parts[#parts + 1] = p.n .. " " .. key .. " " .. p.b end
  table.sort(parts)
  return sum, known, here, table.concat(parts, ", ")
end

-- IS THIS A ONE-CAST ROOM? A cast's equilibrium (2.6 to 3.0 s OURS for the quake and the surge, this
-- death's log) is about one attack from each denizen here, so a second cast costs a second round of
-- them. When two rounds of the known blows reach our health (minus the numbness debt), the visit is one
-- cast. True and the sentence, or false and why not. Nothing known of the denizens here: false, and
-- the old start at the escape line stands.
function K.roomHot()
  local sum, known, here, list = K.roomBlows()
  if here == 0 then return false, "no denizen here" end
  if known == 0 then return false, "nothing known of the " .. here .. " denizen(s) here" end
  local hp = (ataxiaBasher_safeHp and ataxiaBasher_safeHp()) or tonumber(ataxia.vitals and ataxia.vitals.hp)
  if not hp or hp <= 0 then return false, "health unknown" end
  if sum * 2 < hp then
    return false, "the known blows here (" .. list .. ") come to " .. sum .. ", twice is under our " .. hp
  end
  return true, here .. " denizen(s) here, the known blows (" .. list .. ") come to " .. sum
    .. ": two casts cost two of those (" .. (sum * 2) .. ") and we have " .. hp
end

-- HEALED UP for a one-cast room ("Heal up", the maintainer 2026-12-04). ONE definition, read next door
-- (the away phase) and in the air (the air phase). The coordinator's decision D2 (review 2026-12-04):
--   * health at the swarm's re-entry bar `returnAt` (85%, the user's rule of v4.7.370, the bar the U-turn
--     rule and the kite's own end use; through the hidden-health bar S._healBar),
--   * cured (S._afflicted, which leaves out a boon's permanent affliction),
--   * and our health above HEAL_BLOWS (1.5) rounds of the fight room's known blows (k.hotSum, kept by
--     noteHot when we were last in there: its denizens are out of sight from here).
-- After HEAL_MAX seconds of waiting (`waited`), one round of those blows is enough: we survive the
-- round the one cast costs. SSC sips only under its sip line (80%, CURING STATUS), so the last part is
-- regeneration. True and what passed, or false and why.
-- THE WAIT HAS AN END (fix review 2026-12-04): health never climbs above our maximum, so a room whose one
-- round of known blows reaches our maximum health (five lesser fire elementals at 3031 against 14909)
-- can never pass, and the held basher waited for ever. Then, and after HEAL_GIVEUP seconds whatever the
-- reason, the third value `never` is true: the caller stops the kite and the recovery heals.
function K.healedUp(k, waited)
  local sw = S()
  local s = sw._cfg()
  local hpAbs = (ataxiaBasher_safeHp and ataxiaBasher_safeHp()) or tonumber(ataxia.vitals and ataxia.vitals.hp) or 0
  local sum = tonumber(k and k.hotSum) or 0
  waited = tonumber(waited) or 0
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local maxhp = tonumber(v and v.maxhp) or tonumber(ataxia.vitals and ataxia.vitals.maxhp)
  if maxhp and maxhp > 0 and sum >= maxhp then
    return false, "one round of the known blows (" .. sum .. ") is at or above our maximum health (" .. maxhp .. ")", true
  end
  if waited > HEAL_MAX then
    if hpAbs > sum then
      return true, "waited " .. HEAL_MAX .. "s: our " .. hpAbs .. " is above one round of the known blows (" .. sum .. ")"
    end
    if waited > HEAL_GIVEUP then
      return false, "not healed up after " .. HEAL_GIVEUP .. "s: our " .. hpAbs .. " is not above one round of the known blows ("
        .. sum .. ")", true
    end
    return false, "waited " .. HEAL_MAX .. "s, and our " .. hpAbs .. " is not above one round of the known blows (" .. sum .. ")"
  end
  local bar = tonumber(s.returnAt) or 85
  if sw._healBar then bar = sw._healBar(bar) end
  local hp = hpNow()
  if hp < bar then return false, "health " .. hp .. "% is under " .. bar .. "% (returnAt)" end
  if sw._afflicted and sw._afflicted() then
    return false, "still afflicted (" .. table.concat(sw._blockingAffs and sw._blockingAffs() or {}, ", ") .. ")"
  end
  local need = math.floor(sum * HEAL_BLOWS)
  if hpAbs <= need then
    return false, "our " .. hpAbs .. " is not above " .. HEAL_BLOWS .. " rounds of the known blows (" .. need .. ")"
  end
  return true, "health " .. hp .. "%, cured, " .. hpAbs .. " above " .. need
end

-- THE BLEED BEFORE GOING BACK IN (2026-12-11; the maintainer: "clot to 0 bleeding first before moving").
-- Next door ("away") and in the air ("air") the kite decides to go back into its fight: it asks the hold
-- every wade uses (mnemosyne/008 M._bleedHold: bleeding 30 or more, with its own 20 s stall release),
-- and waits where it is, said once per wait. True while the hold holds; the second value is the bleed.
local function bleedWaits(k, where)
  if not M._bleedHold then return false end
  local hold, bleed = M._bleedHold(echo)
  if not hold then return false end
  local key = "bleed:" .. where
  if k.waitSaid ~= key then
    k.waitSaid = key
    echo("<goldenrod>BLEED<reset> -- clot the bleed first (bleeding " .. tostring(bleed) .. "; SSC clots above "
      .. tostring(M._bleedBars and (M._bleedBars()) or 30) .. "): " .. where .. ".")
    decide("hold", "not going back in yet: bleeding " .. tostring(bleed) .. " (" .. where .. ")")
  end
  return true, bleed
end
K._bleedWaits = bleedWaits -- for the tests

-- Keep the fight room's verdict on the kite (k.hot: the sentence, or nil; k.hotSum: its known blows).
-- Read next door and in the air, where the fight room's denizens are out of sight. A list with no
-- denizen in it (the room's list not in yet, or the sky's) keeps the last verdict.
local function noteHot(k)
  local hot, why = K.roomHot()
  local sum, _, here = K.roomBlows()
  if here == 0 then return k.hot ~= nil end
  k.hot = hot and why or nil
  k.hotSum = sum
  return hot
end

-- Can the "out" be a FLY (v4.7.531)? nil when it can, else why not. The swarm's own gates, so the
-- kite and the hover never disagree about the sky: indoors (S._indoors), Deluge, the ripple latch
-- S.grounded (a dragger or a flyer lives here), bound (S._canFly), an ablaze room whose air burns
-- (S._canHover), and a fly already refused in this kite (k.noFly: a refusal costs a whole
-- S.FLY_CONFIRM_MAX on the ground, so it is not paid twice in one kite).
function K.flyWhyNot(k, quiet)
  local sw = S()
  if not sw then return "the swarm module is not loaded" end
  if sw._indoors and sw._indoors() then return "indoors" end
  if k and k.noFly then return "a fly was refused earlier in this kite" end
  if sw._canFly then
    local ok, why = sw._canFly(quiet ~= false) -- status and eligibility queries never announce a flight decision
    if not ok then return why or "bound" end
  end
  if sw._canHover and not sw._canHover(true) then return "the room is ablaze (the air burns)" end
  return nil
end

-- " (no fly: <why>)" outdoors, nothing indoors (indoors the step out is simply the kite).
local function noFlyNote(why)
  if not why or why == "indoors" then return "" end
  return " (no fly: " .. tostring(why) .. ")"
end

-- THE GAME'S EVIDENCE OF FLIGHT (v4.7.531), never the key press. Up: gmcp names the room "Flying
-- above <room>" (S._gmcpFlying), or the ring's line came after this fly was queued and no land line
-- since (022 -> S.onFlightUp stamps S.flightUpAt; S.onFlightDown clears S.flightConfirmed).
local function airborne(k)
  local sw = S()
  if sw._gmcpFlying and sw._gmcpFlying() then return true end
  local up = tonumber(sw.flightUpAt)
  return sw.flightConfirmed == true and up ~= nil and up >= (tonumber(k.flyAt) or 0)
end

-- Down: the land line since `since`, or gmcp names a room without "Flying above". Not under
-- dementia, where the room name is an invention (mnemosyne/005), and not when gmcp names no room.
local function gmcpSaysGround()
  local sw = S()
  local name = gmcp and gmcp.Room and gmcp.Room.Info and gmcp.Room.Info.name
  if type(name) ~= "string" then return false end
  if M.map and M.map.drActive and M.map.drActive() then return false end
  return not (sw._gmcpFlying and sw._gmcpFlying())
end
local function landedSince(since)
  local sw = S()
  local down = tonumber(sw.flightDownAt)
  if down and down >= (tonumber(since) or 0) then return true end
  return gmcpSaysGround()
end

local FLIGHT = { up = true, air = true, down = true }

-- ---------------------------------------------------------------------------
-- Should a kite start now? Side-effect-free. Returns true, or false, the reason and whether the
-- reason is worth saying (a context gate that is false for every other class, or above the line,
-- is not news on every prompt; it is kept in ataxiaTemp.magiKiteWhyNot for `mnem swarm magikite`).
-- ---------------------------------------------------------------------------
-- `cause` (2026-11-30): a danger other than the health line that asks the kite to take the room --
-- the reflection stand's "one more blow is too many" (basher/017) or the danger level's "the swarm
-- cannot leave" (basher/001). It stands in for the escape line, and it lifts the lethal-hit refusal
-- below (that refusal hands the room to the ladder, and with a cause the kite's first move is the
-- step out, with no cast: K.handOff).
-- `opts.room` (2026-12-04, asked only by the danger level, K.owns): above the escape line a ONE-CAST ROOM
-- (K.roomHot) starts the kite too; the fourth return is that sentence.
function K.wanted(hp, cause, opts)
  local sw = S()
  if not isMagi() then return false, "not a Magi" end
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then return false, "not in the tower" end
  -- The player's ESCAPE order owns the move while it is on (2026-12-04 review): a kite start resets the
  -- swarm, and that reset ended the order while it still waited (bound) in the room it must leave. The
  -- order ends by itself (OUT_WAIT, mnemosyne/009), and the kite can start after it.
  if ataxiaTemp and type(ataxiaTemp.mnemOut) == "table" then return false, "the ESCAPE order owns the move" end
  if not sw then return false, "the swarm module is not loaded" end
  if not K.enabled() then return false, "the kite is off (mnem swarm magikite on)" end
  local s = sw._cfg()
  hp = hpNow(hp)
  if hp <= 0 then return false, "health unknown" end
  local escLine = (sw.escapeLine and sw.escapeLine()) or tonumber(s.escapeAt) or 35
  local hot
  if not cause and hp > escLine then
    local above = "health " .. hp .. "% is above the escape line " .. escLine .. "%"
    if not (opts and opts.room) then return false, above end
    local isHot, hwhy = K.roomHot()
    if not isHot then return false, above .. "; " .. tostring(hwhy) end
    -- The swarm's pull, funnel or retreat is under way: a start would reset it (K.start).
    if sw.state ~= "idle" then return false, above .. "; the swarm's " .. tostring(sw.state) .. " owns the room" end
    hot = hwhy
  end
  -- A start asked only by the room (no cause, above the line) is asked before EVERY round: its later
  -- refusals are not news, so they are kept for `mnem swarm magikite` and not said (review 2026-12-04:
  -- the cooldown's changing seconds repeated the "not kiting" line every 5 s).
  local say = not hot
  do
    local okM, mwhy = K.movable()
    if not okM then return false, mwhy, say end
  end
  local cool = tonumber(ataxiaTemp.magiKiteCoolUntil)
  if cool and now() < cool then
    return false, "the kite stopped (" .. tostring(ataxiaTemp.magiKiteCoolWhy) .. "); the ladder has the room for "
      .. string.format("%.0f", cool - now()) .. "s", say
  end
  if sw.state == "recovering" then return false, "a recovery owns it", say end
  if sw.moveLocked and sw.moveLocked() then return false, "a tumble is in flight", say end
  if sw._escapeOwns and sw._escapeOwns() then return false, "an escape is under way", say end
  if ataxiaBasher_lastStandHolding and ataxiaBasher_lastStandHolding() then return false, "a last stand holds", say end
  if M.roomLava and M.roomLava() then return false, "standing in lava: the lava escape owns the move", say end
  -- The panic tumble and the ladder run on the explorer: with it off they cannot own anything.
  local live = ladderLive()
  if live and sw._shedsPursuers and sw._shedsPursuers() then
    return false, "a boon sheds pursuers (Roll Hide / Terror): leaving ends the fight, so the panic and the ladder own it", say
  end
  if sw._preyTracks and sw._preyTracks() then return false, "Prey: every denizen tracks a step out", say end
  if sw._pursued and sw._pursued() then return false, "the swarm follows every retreat", say end
  local lethal, lwhy = false, nil
  if sw._lethalHit then lethal, lwhy = sw._lethalHit() end
  if lethal and live and not cause then
    return false, "LETHAL: " .. tostring(lwhy) .. " -- no cast here, the ladder leaves now", say
  end
  -- THE ESCAPE BOUND (mnemosyne/009 S._escapeBoundWhy; 2026-12-07 review, C5): the kite is the Magi's
  -- escape, so a room with two stalled returns this ripple starts none. The bound's own exemptions (a
  -- lethal hit, dying fast, no survival floor at critical health, ...) are read inside it.
  local bound = sw._escapeBoundWhy and sw._escapeBoundWhy()
  if bound then return false, "the escape bound: " .. tostring(bound), say end
  if denizens() == 0 then return false, "no denizen here", say end
  -- A way out: the sky (v4.7.531), else a cleared room next door.
  local nofly = K.flyWhyNot()
  if nofly then
    local dir, dwhy = K.outDir()
    if not dir then return false, (dwhy or "no exit") .. noFlyNote(nofly), say end
  end
  return true, nil, nil, hot
end

-- ---------------------------------------------------------------------------
-- The guarded pair: start and stop
-- ---------------------------------------------------------------------------
local function armTick()
  if ataxiaTemp.magiKiteT then pcall(killTimer, ataxiaTemp.magiKiteT) end
  ataxiaTemp.magiKiteT = tempTimer(K.TICK, function()
    ataxiaTemp.magiKiteT = nil
    if not st() then return end
    pcall(K.step)
    if st() and not ataxiaTemp.magiKiteT then armTick() end
  end)
end

-- A cast of ours in this room already? Only a cast LINE counts (K.onCast stamps magiKiteCastAt and the
-- room, magiKiteCastRoom): a spent equilibrium can be a DIAGNOSE or a glance (review 2026-12-04). The
-- cast must be in this room, after we entered it: ataxiaTemp.mnemRoomEnteredAt is written only when
-- gmcp names ANOTHER room (S.onRoomInfo, mnemosyne/009). A re-push of the same room (a QL) restamped
-- mnemRoomInfoAt, which made the cast look older than the room and let a second AoE out. True and why.
local function castThisVisit()
  local castAt = tonumber(ataxiaTemp.magiKiteCastAt)
  if not castAt then return false end
  if ataxiaTemp.magiKiteCastRoom ~= cur() then return false end
  local inAt = tonumber(ataxiaTemp.mnemRoomEnteredAt) or tonumber(ataxiaTemp.mnemRoomInfoAt)
  if inAt and castAt >= inAt then return true, "one cast went out in this room" end
  return false
end

-- `hot` (2026-12-04): the one-cast room's sentence (K.wanted); the kite casts first and leaves.
function K.start(hp, cause, hot)
  if st() then return false, "already kiting" end
  local sw = S()
  if sw.state ~= "idle" then sw.reset("magi kite") end -- the ladder resets the same way before it leaves
  local s = sw._cfg()
  local t = now()
  local escLine = (sw.escapeLine and sw.escapeLine()) or tonumber(s.escapeAt) or 35
  ataxiaTemp.magiKiteCoolUntil, ataxiaTemp.magiKiteCoolWhy = nil, nil
  -- A new kite: a bleed watch from before it (a manual fight) must not release its bleed at once (review 2026-12-11).
  if M._bleedWaitReset then M._bleedWaitReset() end
  ataxiaTemp.magiKite = { phase = "cast", fight = cur(), at = t, phaseAt = t, arrivedAt = t - K.SETTLE,
                          follows = 0, cycles = 0, misses = 0, cause = cause, hot = hot,
                          byRoom = hot ~= nil } -- 2026-12-07: started by the room's blows, not by health (C5)
  -- The room's blow sum from the start (fix review 2026-12-04): a cast line before the room's denizen list
  -- would otherwise leave k.hotSum nil, and the heal-up next door would read 0 blows.
  if hot then noteHot(ataxiaTemp.magiKite) end
  armTick()
  local nofly = K.flyWhyNot()
  local how = hot and (nofly and "one cast, step out, heal up, come back" or "one cast, fly, heal, land")
    or (nofly and "cast, step out, come back" or "cast, fly, heal, land")
  local line = cause and tostring(cause) or hot and ("one cast per visit: " .. tostring(hot))
    or ("health " .. hpNow(hp) .. "% is at or under the escape line " .. escLine .. "%")
  decide("start", line .. ": " .. how .. (ladderLive() and "" or " (the explorer is off: the kite has the room alone)"),
    nofly and { skip = { { "fly", nofly } } } or nil)
  echo("<indian_red>MAGI KITE<reset> -- " .. hpNow(hp) .. "% (" .. (cause and tostring(cause)
    or hot and ("one cast per visit: " .. tostring(hot)) or ("line " .. escLine .. "%")) .. "): " .. how
    .. ". Surge at 2+ with Kkractle, stormhammer at 3+, else the staffcast. Ends at " .. (tonumber(s.returnAt) or 85) .. "% and cured"
    .. (hot and " in a room that is not one-cast" or "") .. ".")
  -- THE FIRST MOVE IS THE WAY OUT, NO CAST (2026-11-30): a kite started by a danger (the reflection
  -- stand's "one more blow is too many", the danger level's "the swarm cannot leave"), or with a
  -- lethal hit here and no ladder to leave instead, leaves before it hits. A one-cast room whose one
  -- cast already went (2026-12-04) leaves too: a second one is what killed us.
  local lethal, lwhy = false, nil
  if sw._lethalHit then lethal, lwhy = sw._lethalHit() end
  local cast, cwhy = false, nil
  if hot and not cause then cast, cwhy = castThisVisit() end
  if cause or (lethal and not ladderLive()) or cast then
    K.leaveNow(st(), cause and ("leaving first: " .. tostring(cause))
      or (lethal and not ladderLive()) and ("LETHAL: " .. tostring(lwhy) .. " -- no cast, leaving first")
      or ("one cast per visit, and " .. tostring(cwhy) .. " -- leaving after it"))
  end
  return st() ~= nil
end

-- Start one if it is wanted, and say why not when the reason is news. True when a kite runs.
-- `cause`: see K.wanted.
function K.tryStart(hp, cause, opts)
  if st() then return true end
  local ok, why, say, hot = K.wanted(hp, cause, opts)
  ataxiaTemp.magiKiteWhyNot = (not ok) and why or nil
  if not ok then
    if say then
      -- The decision log's "Why" tab carries this line (plan deviation 6, Stage 2). The main window
      -- gets it only while the log is off, so the reason is never lost.
      local W = ataxiaWhy
      if not (ataxia_decision and W and W.on and W.on()) then
        sayOnce("no:" .. tostring(why):gsub("%d", ""), "<grey>not kiting<reset>: " .. tostring(why) .. ".")
      end
      decide("hold", "not kiting: " .. tostring(why))
    end
    return false
  end
  return K.start(hp, cause, hot)
end

-- Does the kite own this moment? Read by the basher's danger level (basher/001). A running kite takes
-- one look first (K.step), so the danger level sees the move it may have just queued (2026-11-30: the
-- level answers "wait" while ataxiaTemp.magiKiteHold stands, never an attack that deletes the move).
-- The danger level runs before every round is built, so it is where a ONE-CAST ROOM (K.roomHot,
-- 2026-12-04) starts the kite above the escape line: before the first cast, not after the second.
function K.owns(hp)
  if st() then
    pcall(K.step, hp)
    if st() then return true end
    return false
  end
  return K.tryStart(hp, nil, { room = true })
end

-- THE HAND-OFF FROM THE REFLECTION STAND (basher/017, 2026-11-30; the maintainer: "when the reflection
-- rule says recast, hold, the kite steps out instead of holding in the room if stepping out is ready").
-- No reflection stands and one more blow is too many: a running kite in its cast phase leaves now (no
-- hit); no kite: one starts with `why` as its cause and leaves first. True when the kite took the room,
-- or false and why not (the stand then recasts).
function K.handOff(hp, why)
  local k = st()
  if k then
    if k.phase ~= "cast" or cur() ~= k.fight then return false, "the kite is " .. tostring(k.phase) end
    return K.leaveNow(k, "leaving now: " .. tostring(why))
  end
  if not K.tryStart(hp, why) then return false, ataxiaTemp.magiKiteWhyNot or "the kite refused" end
  return st() ~= nil, st() == nil and (ataxiaTemp.magiKiteLastStop or "the kite stopped") or nil
end

-- opts.cool: a failure; the ladder has the room for K.COOL (or opts.coolFor) seconds.
-- opts.recover: heal here first (S._recoverHere), the ground recovery the ladder lands in.
-- opts.hover: we are up and must stay up; the swarm's recovery hover takes the flight (v4.7.531).
function K.stop(why, opts)
  local k = st()
  if not k then return false end
  opts = opts or {}
  local sw = S()
  if ataxiaTemp.magiKiteT then pcall(killTimer, ataxiaTemp.magiKiteT); ataxiaTemp.magiKiteT = nil end
  ataxiaTemp.magiKite = nil
  ataxiaTemp.magiKiteHold = nil
  if k.phase == "out" or k.phase == "back" then
    -- A queued step is still ours: take it back, so it cannot fire into the next decision.
    if sw and sw._stopMoveWatch then sw._stopMoveWatch("kite stopped") end
    if sw and sw.escapeOff and sw.state == "idle" then sw.escapeOff() end
    if M._disarmMove then M._disarmMove() end
    if not (M.roomLava and M.roomLava()) then send("cq all") end
  end
  -- NEVER LEFT FLYING WITH NOTHING TO LAND US (v4.7.531). Up (or any evidence of it): land, or
  -- hand the flight to the recovery hover, which lands at its own end. The fly still queued: take
  -- it back, or it lifts us after nobody tracks the flight.
  local handed = false
  if sw and (FLIGHT[k.phase] or (sw._gmcpFlying and sw._gmcpFlying())) then
    local up = k.phase == "air" or k.phase == "down" or (sw._gmcpFlying and sw._gmcpFlying())
      or (k.flyAt and airborne(k))
    if up and opts.hover and sw.state == "idle" and sw._enabled and sw._enabled() and sw._convertToHover
        and not (M.runHasAffix and M.runHasAffix("Airborne")) then
      sw.flying = true -- the swarm's mode flag: every `land` in 009 keys on it
      sw._convertToHover(hpNow())
      handed = true
    elseif up then
      send("land")
      if M.explore then M.explore.settling = true end -- a landing settles, never decides (v4.7.125)
    elseif k.phase == "up" and not (M.roomLava and M.roomLava()) then
      send("cq all")
    end
  end
  if opts.cool then
    ataxiaTemp.magiKiteCoolUntil = now() + (tonumber(opts.coolFor) or K.COOL)
    ataxiaTemp.magiKiteCoolWhy = why
  end
  ataxiaTemp.magiKiteLastStop = why
  decide("stop", tostring(why) .. " (" .. k.cycles .. " cycle(s)"
    .. (opts.cool and "; the ladder has the room" or "") .. (opts.recover and "; heal here" or "")
    .. (handed and "; the hover holds the air" or "") .. ")")
  echo("<grey>MAGI KITE ends<reset> -- " .. tostring(why) .. " (" .. k.cycles .. " cycle(s))"
    .. (handed and "; the hover holds the air" or "") .. ".")
  if opts.recover and not handed and sw and sw._recoverHere then
    -- The ground recovery is driven by the explorer's tick: with the explorer off it would hold every
    -- attack and never end (S._armRecoverHold). The room is ours to heal in by hand; said.
    if ladderLive() then
      sw._recoverHere("kite: " .. tostring(why))
    else
      echo("<grey>no recovery loop runs with the explorer off -- healing here; the basher stays as it is.")
      decide("hold", "no ground recovery: the explorer is off (heal here)")
    end
  end
  return true
end

-- ---------------------------------------------------------------------------
-- The move. One queue entry (S._queueMove), the verb the swarm uses (S.moveVerb: leap, or tumble on
-- ice or a bad leg, mountjump mounted), the explorer armed for K.MOVE_MAX so it neither navigates
-- nor times out first (only while the explorer runs: with it off nothing would clear its `moving`
-- flag, and its timeout would call the swarm's move-failed handler), the swarm's move watch to
-- re-send a lost one, and the dispatcher held.
-- THE TUMBLE (2026-11-30; the maintainer: "Hit and Run using tumbling, flying, reflections, etc"):
-- a re-send of a lost step is a TUMBLE (`verb` "tumble"). The leap goes at once, so it stays first;
-- a leap that did not start once we could move (refused, eaten) is retried as the tumble, which needs
-- no legs (ABADMIN Tumbling 1393, "Requires legs: 0") and goes from the saddle (v4.7.346). It takes
-- about 4 s between "You begin to tumble" and "You tumble out of the room." (S.moveLocked holds every
-- other move meanwhile; the swarm's TUMBLE_CONFIRM re-sends a tumble that never lands). Without the
-- Roll Hide boon it sheds no pursuer; the kite wants distance and time, and a follower is hit there.
-- ---------------------------------------------------------------------------
-- `verb` "walk" sends the bare direction (2026-12-04, below).
-- Returns the verb and the text sent inside the `lvmove` entry (`stand/<cmd>`).
local function queueStep(dir, verb)
  local sw = S()
  verb = verb or sw.moveVerb(dir)
  ataxiaTemp.magiKiteHold = now()
  local cmd = verb == "walk" and dir or (verb .. " " .. dir)
  sw._queueMove({ "stand", cmd })
  sw._noteTumbleSent(cmd)
  if verb ~= "tumble" and verb ~= "walk" and ataxiaBasher_jumpSent then ataxiaBasher_jumpSent(dir, verb) end
  return verb, cmd
end

-- THE WAY BACK IN IS A WALK (2026-12-04, the fire elementals death). The mountjump in took "Balance used:
-- 1.0s", the cast waits for balance and equilibrium, and in that second two clouds took 5922 of our 5872
-- after the step-in at 79%. A LEAP costs the same 1.0 s (OURS, kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt
-- :2189); a WALK prints no balance cost (the explorer's walks in the same log, :367-394), so the cast goes
-- on arrival. The way back is the door we just came through. Not the swarm's verb (review 2026-12-04):
-- S.moveVerb says tumble for `mnem swarm leap off` and for ONE leg out, and a walk goes through on one
-- leg (kb/afflictions/limb-damage.md, "Moving on bad legs": CONFIRMED). So: our own wall on that door
-- -> the swarm's jump (it crosses the wall); ice, both legs out (a walk there is not captured), or prone
-- with a leg out (the stand is refused) -> the tumble (it needs no legs); else the walk. The verb and why.
function K.backVerb(dir)
  local sw = S()
  local here = cur()
  local walled = sw.wallRaised and here and sw.wallRaised[here]
  if walled then
    local ws = (type(walled) == "string" and M.map.normDir and M.map.shortDir
      and M.map.shortDir(M.map.normDir(walled))) or nil
    if ws == nil or ws == dir then return sw.moveVerb(dir), "our wall stands on that door" end
  end
  if here and sw.icyRooms and sw.icyRooms[here] then return "tumble", "ice" end
  if sw._legsOut and sw._legsOut() then return "tumble", "both legs out" end
  local a = ataxia and ataxia.afflictions or {}
  if a.prone and sw._oneLegOut and sw._oneLegOut() then return "tumble", "prone with a leg out: the stand is refused" end
  return "walk", "a walk costs no balance"
end

local function go(dir, phase, why)
  local k = st()
  local sw = S()
  local from = cur()
  if M._tacticalArm and ladderLive() then M._tacticalArm(dir, K.MOVE_MAX) end
  -- The cast's round is spent; whatever the basher queued behind it would take the equilibrium the
  -- step waits for. Never in lava (the lava escape lives in the queue).
  if not (M.roomLava and M.roomLava()) then send("cq all") end
  local function pick() return phase == "back" and (K.backVerb(dir)) or nil end
  local verb, cmd = queueStep(dir, pick())
  -- `kind` "tripped" (2026-12-04): the move ran and failed by chance (dizziness threw us, gravehands held
  -- us; S.onMoveTripped). The same kind of move again, re-picked now (a throw from the saddle leaves us on
  -- foot). Otherwise the move never started: the tumble, which needs no legs and goes from the saddle.
  -- In the death a dizzy throw was answered with a tumble: "Balance used: 6.3s" and about 4 s in the
  -- room, and the cloud that killed us came 0.5 s after it began.
  -- A trip is a new send (review 2026-12-04): its clock (k.phaseAt, read by moveLost's K.MOVE_MAX) and
  -- the explorer's arm start again, or repeated throws ran out the 12 s and K.stop's `cq all` deleted
  -- the step just re-sent. The way BACK in never becomes a tumble for a move that did not start: it
  -- is re-picked (a walk where a walk goes, K.backVerb).
  sw._watchMove(dir, function(kind)
    local kk = st()
    if not kk then return end
    if kind == "tripped" then -- S.onMoveTripped writes the row and the echo
      local v = queueStep(dir, pick())
      if sw._moveWatch then sw._moveWatch.verb = v; sw._moveWatch.legHandled = nil end
      kk.phaseAt = now()
      if M._tacticalArm and ladderLive() then M._tacticalArm(dir, K.MOVE_MAX) end
      return
    end
    local v, c = queueStep(dir, phase == "back" and pick() or "tumble")
    if sw._moveWatch then sw._moveWatch.verb = v; sw._moveWatch.legHandled = nil end
    echo("<indian_red>the " .. tostring(cmd) .. " did not start<reset> -- <cyan>" .. tostring(c) .. "<reset> again.")
    decide((v == "tumble" and "tumble " or "step ") .. tostring(dir), "the " .. tostring(cmd)
      .. " did not start once we could move: " .. tostring(c))
  end, verb, phase ~= "back")
  k.phase, k.phaseAt, k.dir, k.from = phase, now(), dir, from
  echo(why .. " -> <cyan>" .. tostring(cmd) .. "<reset>.")
end

-- THE FLY (v4.7.531). One queue entry, `stand/fly`, the way the hover sends it (S._queueMove: a raw
-- `stand;fly` would queue only the stand, .claude/AGENTS.md "chain is NOT one queue entry"), after
-- `cq all` so nothing queued behind the cast takes the balance first, and the dispatcher held so the
-- next round's `queue addclearfull` cannot delete it. It goes when the cast's equilibrium is back.
local function flyUp(why)
  local k, sw = st(), S()
  local t = now()
  if not (M.roomLava and M.roomLava()) then send("cq all") end
  ataxiaTemp.magiKiteHold = t
  sw._queueMove({ "stand", "fly" })
  k.phase, k.phaseAt, k.flyAt, k.flySentAt, k.ableAt = "up", t, t, t, nil
  k.upAt, k.gUpSeen, k.from = nil, nil, cur()
  echo(why .. " -> <cyan>fly<reset>.")
end

-- THE LAND. Sent directly, not queued: we land only with balance and equilibrium (K.landReady), so
-- it goes at once whether or not LAND costs either (not captured: kb/mechanics/launched-into-sky.md,
-- "Open"), and a queued land is what an attack's `queue addclearfull` deletes.
local function landNow(k, why)
  local t = now()
  send("land")
  k.phase, k.phaseAt, k.landSentAt = "down", t, t
  ataxiaTemp.magiKiteHold = t
  echo(why .. " -> <cyan>land<reset>.")
  return true
end

-- THE HOT SPRINGS HEAL (2026-11-29; user: "we should be using this in all situations that we can").
-- In the air, and in the next room before the step back, our equilibrium idles; bloodboil takes it
-- once per phase when ataxiaBasher_magiHotSpringsHeal (basher/001) says the heal is worth a cast
-- (the boon, a Magi, health, and the heal's 30 s clock from the game's run line). The land (K.landReady)
-- and the step back wait for its equilibrium. Not before a fly or a step: those wait for the cast's
-- equilibrium, and a bloodboil there would hold us in the fight room 3.4 s longer. Whether a cast works
-- while flying is NOT captured (UNVERIFIED: the AB names no such condition). A refusal is retried on
-- the next look; a refusal reason is recorded once per kind (digits masked), and only with the boon.
local function boilOnce(k, site)
  if k.boilFor == k.phaseAt then return false end
  if not ataxiaBasher_magiHotSpringsCast then return false end
  local okB, cast, why = pcall(ataxiaBasher_magiHotSpringsCast, site)
  if not okB then return false end
  if cast then
    k.boilFor = k.phaseAt
    echo("<cyan>bloodboil<reset> -- the Hot Springs heal (" .. tostring(why) .. ").")
    return true
  end
  local key = tostring(why):gsub("%d", "")
  if magiHotSprings and k.boilSaid ~= key then
    k.boilSaid = key
    decide("hold", "no bloodboil " .. site .. ": " .. tostring(why))
  end
  return false
end

-- Ready to come down? Balance and equilibrium back and nothing binds us (S._moveAble), at least one
-- eat clock up, and a health sip seen since takeoff or one sip clock up. "Fly, sip health, eat cure,
-- land" (user): one sip and one eat per cycle, not a hover to full health. SSC does the sipping and
-- eating; the kite only waits for the windows. The sip is the game's line (balances/002 stamps
-- ataxiaTemp.healthSipAt); with no sip (SSC above its sip line, or no sip balance) the clock bounds it.
function K.landReady(k, t)
  local sw = S()
  t = t or now()
  if sw._moveAble then
    local ok, why = sw._moveAble()
    if not ok then return false, why end
  end
  -- A bloodboil sent up here (boilOnce, the Hot Springs heal) takes the equilibrium: until gmcp shows
  -- it spent, the S._moveAble test above still reads the old "1". After that S._moveAble waits for it.
  if ataxiaBasher_magiBloodboilPending and ataxiaBasher_magiBloodboilPending(k.upAt) then
    return false, "a bloodboil was just sent: waiting for it to take the equilibrium"
  end
  local upFor = t - (tonumber(k.upAt) or t)
  if upFor < K.EAT_WINDOW then return false, "one eat clock not yet up" end
  local sip = tonumber(ataxiaTemp.healthSipAt)
  local sipped = sip ~= nil and sip >= (tonumber(k.upAt) or t)
  -- Famine: our sip heals 20% less, so the sip clock used when no sip is seen is 1.25 x as long
  -- (misc_scripts/022); a seen sip still counts as one heal.
  local sipClock = K.SIP_WINDOW * (ataxia_famineHealStretch and ataxia_famineHealStretch() or 1)
  if not sipped and upFor < sipClock then return false, "no health sip yet" end
  return true, sipped and "sipped" or "one sip clock up"
end

-- THE GAME'S CAST LINE (triggers magi_offense_tracking/022 stormhammer, 023 staffcast, 038 elemental surge). `kind` is
-- which one. Only in the cast phase, in the fight room: any other stormhammer is not the kite's.
-- Outdoors with flight possible the out is a fly (v4.7.531); otherwise the step to a cleared room.
-- Since 2026-12-04 the boon procs' lines come here too (quake 021, hellfumes 019, flood 030, gust 036,
-- the Master of Four's damage line 032): the kite's one cast is any AoE, and a proc in the cast phase
-- used to leave us standing for a second cast. Flood and gust come on their run line: a flood or gust
-- the game refuses after it ran costs the visit's one cast (review 2026-12-04).
function K.onCast(kind)
  ataxiaTemp.magiKiteCastAt, ataxiaTemp.magiKiteCastRoom = now(), cur()
  local k = st()
  if not k or k.phase ~= "cast" or cur() ~= k.fight then return false end
  noteHot(k) -- the room's verdict as we leave it: next door its denizens are out of sight
  k.misses, k.eqSpentAt = 0, nil
  k.cycles = k.cycles + 1
  local label = tostring(kind or "cast") .. " is out (cycle " .. k.cycles .. ")"
  local nofly = K.flyWhyNot(k, false)
  if not nofly then
    decide("fly", label .. ": outdoors, flight is possible")
    flyUp(label .. " -- flying up")
    return true
  end
  local dir, why = K.outDir()
  if not dir then
    K.stop((why or "no exit") .. noFlyNote(nofly), { cool = true })
    return false
  end
  decide("step " .. tostring(dir), label .. ": a cleared room next door", { skip = { { "fly", nofly } } })
  go(dir, "out", label .. " -- stepping out" .. noFlyNote(nofly))
  return true
end

-- LEAVE NOW, NO CAST (2026-11-30). The same way out as the cast line's (K.onCast): the fly where the
-- sky is open, else the step to a cleared room next door; but nothing is hit first. Used when one more
-- blow is too many (the reflection stand's hand-off, a lethal hit in the cast phase with no ladder to
-- leave instead) and by a kite started for a danger. The move is queued after `cq all` and the
-- dispatcher is held (ataxiaTemp.magiKiteHold), so no attack round deletes it; it goes when balance
-- and equilibrium are back. True when a way out is queued; otherwise the kite stops (said) and false.
function K.leaveNow(k, why)
  k = k or st()
  if not k then return false, "no kite" end
  local sw = S()
  local inFight = cur() == k.fight
  if inFight then
    -- THE ESCAPE BOUND (2026-12-07 review, C5): each step out reads it as the ladder does. Reached in the
    -- middle of a kite (the returns of this kite are counted), the kite ends and we fight here.
    local bound = sw and sw._escapeBoundWhy and sw._escapeBoundWhy()
    if bound then
      K.stop("NOT leaving -- the escape bound: " .. tostring(bound))
      return false, bound
    end
    noteHot(k)
  end
  -- A KITE STARTED FOR HEALTH IS THE MAGI'S ESCAPE: its way back in is a judged return (S._expectReturn).
  -- A kite started by the room's blows (k.byRoom, one cast per visit) is a hit and run, and is not
  -- counted, as the swarm's hit and run is not (C4).
  local function counted()
    if inFight and not k.byRoom and sw and sw._expectReturn then sw._expectReturn(k.fight) end
  end
  local nofly = K.flyWhyNot(k, false)
  if not nofly then
    counted()
    decide("fly", tostring(why) .. ": outdoors, flight is possible")
    flyUp(tostring(why) .. " -- flying up")
    return true
  end
  local dir, dwhy = K.outDir()
  if not dir then
    K.stop(tostring(dwhy or "no exit") .. noFlyNote(nofly) .. " -- cannot leave (" .. tostring(why) .. ")", { cool = true })
    return false, (dwhy or "no exit") .. noFlyNote(nofly)
  end
  counted()
  decide("step " .. tostring(dir), tostring(why) .. ": a cleared room next door", { skip = { { "fly", nofly } } })
  go(dir, "out", tostring(why) .. " -- stepping out" .. noFlyNote(nofly))
  return true
end

-- Is the move we queued lost? The swarm's watch says so, or K.MOVE_MAX passed.
local function moveLost(k)
  local sw = S()
  local stv, why = nil, nil
  if sw._escapeMoveState then stv, why = sw._escapeMoveState() end
  if stv == "lost" then return true, why end
  if now() - (tonumber(k.phaseAt) or 0) > K.MOVE_MAX then
    return true, "not landed " .. K.MOVE_MAX .. "s after it was queued" .. (why and (" (" .. tostring(why) .. ")") or "")
  end
  return false
end

-- The cast line never came (UNCONFIRMED lines, see the triggers). A LAPSE IS NOT A CONFIRMATION
-- (.claude/AGENTS.md): it never moves us. Our equilibrium going in the cast phase with no cast line,
-- and no boon cast line either, inside K.CAST_GRACE, counts once; K.MISS_MAX in a row stop the kite,
-- so a line that does not match cannot leave us standing in the fight with the ladder held off.
local function watchLapse(k)
  local v = gmcp and gmcp.Char and gmcp.Char.Vitals
  local eq = v and tostring(v.eq)
  local t = now()
  if k.lastEq == "1" and eq == "0" then k.eqSpentAt = t end
  k.lastEq = eq
  if not k.eqSpentAt or (t - k.eqSpentAt) < K.CAST_GRACE then return false end
  local spent = k.eqSpentAt
  k.eqSpentAt = nil
  local function since(key) local a = tonumber(ataxiaTemp[key]) return a and a >= spent - 0.5 end
  if since("magiKiteCastAt") or since("simultaneityCastAt") or since("hellfumesCastAt") or since("quakeCastAt") or since("floodCastAt") or since("gustCastAt")
     or since("bloodboilCastAt") or since("erodeCastAt") then
    return false
  end
  k.misses = k.misses + 1
  echo("<indian_red>equilibrium spent with no cast line seen<reset> (" .. k.misses .. "/" .. K.MISS_MAX
    .. "): the kite's cast lines are UNCONFIRMED -- paste the line you see.")
  if k.misses >= K.MISS_MAX then
    K.stop("no cast line seen after " .. k.misses .. " equilibrium spends (the line is UNCONFIRMED)", { cool = true })
    return true
  end
  return false
end

-- ---------------------------------------------------------------------------
-- One look. Run on every prompt (S.onVitals), every explorer tick (S.onTick) and the kite's own
-- K.TICK clock. Returns true while the kite owns the moment; false when it stopped (the caller's
-- normal flow then decides, on the same prompt).
-- ---------------------------------------------------------------------------
function K.step(hp)
  local k = st()
  if not k then return false end
  local sw = S()
  if not (ataxiaBasher and ataxiaBasher.inMnemosyne) then K.stop("left the tower"); return false end
  if not isMagi() then K.stop("not a Magi any more"); return false end
  do
    local okM, mwhy = K.movable()
    if not okM then K.stop(mwhy or "swarm tactics are off"); return false end
  end
  if sw.moveLocked and sw.moveLocked() then return true end -- a tumble of ours is landing
  local here, t = cur(), now()

  if k.phase == "cast" then
    if here ~= k.fight then
      -- Moved by something else (a forced move, a fling). A room with denizens is the fight now.
      if denizens() > 0 then k.fight, k.arrivedAt = here, t
      else K.stop("moved out of the fight room by something else"); return false end
    end
    local settled = (t - (tonumber(k.arrivedAt) or t)) >= K.SETTLE
    -- A fight here: the bleed wait starts again (008 M._bleedWaitReset), so a wait next door or in the
    -- air before this visit cannot release the bleed of this one at once.
    if denizens() > 0 and M._bleedWaitReset then M._bleedWaitReset() end
    if settled and denizens() == 0 then
      -- The room is clear: moving on is a quiet-room decision, so the bleed counts (S._mayReturn).
      local fit = sw._mayReturn and sw._mayReturn()
      K.stop("the fight room is clear", { recover = not fit })
      return false
    end
    -- A ONE-CAST ROOM (2026-12-04) keeps the kite at any health: back at full health, the round would
    -- otherwise be the standing fight that took two casts and killed us.
    -- Only once the denizen list is this room's (review 2026-12-04): before K.SETTLE after a walk in or a
    -- landing it can still be the empty room next door, or the sky's.
    -- Mid-fight: the bleed-free gate (S._fitToEscape), which never touches the bleed watch.
    if settled and sw._fitToEscape and sw._fitToEscape() and not noteHot(k) then
      K.stop("health is back (" .. hpNow(hp) .. "%, cured): fighting here as usual")
      return false
    end
    local lethal, lwhy = false, nil
    if sw._lethalHit then lethal, lwhy = sw._lethalHit() end
    if lethal then
      if ladderLive() then
        K.stop("LETHAL: " .. tostring(lwhy) .. " -- the ladder leaves now", { cool = true })
        return false
      end
      -- No ladder (the explorer is off, 2026-11-30): the kite leaves itself, before any hit.
      local leftOk = K.leaveNow(k, "LETHAL: " .. tostring(lwhy) .. " -- no cast, leaving now")
      return leftOk and true or false
    end
    if settled and watchLapse(k) then return false end
    return true
  end

  if k.phase == "out" or k.phase == "back" then
    local target = (k.phase == "out") and nil or k.fight
    local landed = here ~= nil and ((k.phase == "out" and here ~= k.from) or (k.phase == "back" and here == target))
    if landed then
      if sw._stopMoveWatch then sw._stopMoveWatch("arrived") end
      if k.phase == "out" then
        k.phase, k.away, k.arrivedAt, k.phaseAt, k.readyAt = "away", here, t, t, nil
        -- Still held: in this room we step back, and an attack would delete the step.
        ataxiaTemp.magiKiteHold = t
      else
        k.phase, k.arrivedAt, k.phaseAt = "cast", t, t
        ataxiaTemp.magiKiteHold = nil
      end
      return true
    end
    if k.phase == "back" and here ~= k.from then
      K.stop("lost on the way back (in another room)", { cool = true })
      return false
    end
    local lost, lwhy = moveLost(k)
    if lost then
      K.stop("the step " .. (k.phase == "out" and "out" or "back in") .. " never happened: " .. tostring(lwhy),
        { cool = true })
      return false
    end
    return true
  end

  if k.phase == "away" then
    if here ~= k.away then
      if here == k.fight then k.phase, k.arrivedAt, k.phaseAt = "cast", t, t; ataxiaTemp.magiKiteHold = nil; return true end
      K.stop("moved off the kite's rooms by something else"); return false
    end
    ataxiaTemp.magiKiteHold = t -- refreshed while we wait here
    if (t - (tonumber(k.arrivedAt) or t)) < K.SETTLE then return true end
    if denizens() > 0 then
      k.follows = k.follows + 1
      if k.follows >= K.FOLLOW_MAX then
        sw.pursuedAt = t -- the swarm's own word for it: no ground retreat or pull while it is fresh
        K.stop("the denizens followed " .. k.follows .. " steps in a row: fighting here",
          { cool = true, coolFor = tonumber(sw.PURSUIT_MEMORY) or 45 })
        return false
      end
      k.fight, k.phase, k.phaseAt = here, "cast", t
      ataxiaTemp.magiKiteHold = nil
      echo("<indian_red>they followed<reset> (" .. k.follows .. "/" .. K.FOLLOW_MAX .. ") -- hitting them here.")
      return true
    end
    local ok, why = K.healthPermits()
    if not ok then
      if ladderLive() then
        K.stop("going back in is not safe: " .. tostring(why), { recover = true })
        return false
      end
      -- No recovery loop runs with the explorer off: wait here, in a room without a denizen, until
      -- going back is safe (health climbs; a hit leaves the 30 s window).
      if k.waitSaid ~= why:gsub("%d", "") then
        k.waitSaid = why:gsub("%d", "")
        echo("<grey>waiting here<reset> -- going back in is not safe: " .. tostring(why) .. ".")
        decide("hold", "not going back in: " .. tostring(why) .. " (the explorer is off: no recovery, waiting here)")
      end
      return true
    end
    -- ONE BLOW IN THERE MUST NOT LEAVE THE NEXT ONE LETHAL (2026-11-30). Going back in costs the hit's
    -- equilibrium and the step out; a blow in that time must leave us able to take another. Wait here
    -- (an empty room) until then: SSC heals, and an old hit leaves the window.
    if ataxiaBasher_blowMargin then
      local m, big, hpv = ataxiaBasher_blowMargin(K.HIT_MEMORY, true)
      if m == "exposed" then
        local key = "exposed"
        if k.waitSaid ~= key then
          k.waitSaid = key
          echo("<grey>waiting here<reset> -- one hit in there took " .. tostring(big) .. " and we have " .. tostring(hpv)
            .. ": a blow in there would leave the next one lethal.")
          decide("hold", "not going back in yet: one hit took " .. tostring(big) .. ", we have " .. tostring(hpv)
            .. " (two of them would kill)")
        end
        return true
      end
    end
    -- The bleed clots before we go back in (bleedWaits): wait here, in a room without a denizen.
    if bleedWaits(k, "waiting next door") then return true end
    -- HEAL UP BEFORE A ONE-CAST ROOM (2026-12-04; the maintainer: "run to safe room. Heal up. Use skill
    -- again as hit and run"). In the death we stepped back in at 79% the moment equilibrium was up, and
    -- two clouds took 5922 of our 5872 before the cast went. Wait here, in a room without a denizen,
    -- until healed up (K.healedUp: returnAt, cured, above 1.5 rounds of the known blows; after HEAL_MAX
    -- one round). The Hot Springs heal goes while we wait. The coordinator's D2 (review 2026-12-04) keeps
    -- us here, said once per reason, while one round would still kill us. When healing cannot pass (one
    -- round reaches our maximum health) or HEAL_GIVEUP is over, the kite stops and the recovery heals
    -- here (fix review 2026-12-04); no cooldown, so the next visit is again one cast and out.
    -- Other rooms keep the user's "come back when eq is up" (2026-11-27).
    local healedWhy
    if k.hot then
      local healed, hwhy, never = K.healedUp(k, t - (tonumber(k.arrivedAt) or t))
      if not healed then
        if never then
          K.stop(tostring(hwhy) .. ": going back in cannot be made safe by waiting here", { recover = true })
          return false
        end
        if boilOnce(k, "in the next room") then return true end
        local key = "heal:" .. tostring(hwhy):gsub("%d", "")
        if k.waitSaid ~= key then
          k.waitSaid = key
          echo("<grey>healing up here<reset> -- " .. tostring(hwhy) .. "; a one-cast room is next door.")
          decide("hold", "not going back in yet: " .. tostring(hwhy) .. " (one cast per visit: " .. tostring(k.hot) .. ")")
        end
        return true
      end
      k.readyAt = k.readyAt or t
      healedWhy = hwhy
    end
    -- "Come back when eq is up" (user): the step is queued only once balance and equilibrium are
    -- back and nothing binds us (S._moveAble, what the free queue waits for), so it never sits in
    -- the queue while something else could take the round. Bounded by K.AWAY_MAX, counted from when
    -- nothing else held us here (k.readyAt: healed up), so a heal's equilibrium does not end the kite.
    local able, awhy = true, nil
    if sw._moveAble then able, awhy = sw._moveAble() end
    if not able then
      if (t - (tonumber(k.readyAt) or tonumber(k.arrivedAt) or t)) > K.AWAY_MAX then
        K.stop("could not move back for " .. K.AWAY_MAX .. "s (" .. tostring(awhy) .. ")", { recover = true })
        return false
      end
      return true
    end
    -- The Hot Springs heal here, once this visit (boilOnce), and the step back waits for its
    -- equilibrium: until gmcp shows it spent, then S._moveAble above.
    if boilOnce(k, "in the next room") then return true end
    if ataxiaBasher_magiBloodboilPending and ataxiaBasher_magiBloodboilPending(k.arrivedAt) then return true end
    local MAP = M.map
    local long = MAP.normDir and MAP.normDir(k.dir)
    local backLong = long and MAP.OPPOSITE and MAP.OPPOSITE[long]
    local backShort = backLong and MAP.shortDir and MAP.shortDir(backLong)
    local room = MAP.rooms and MAP.rooms[here]
    if not (backShort and room and room.exits and room.exits[backLong] ~= nil) then
      K.stop("no way back into the fight room from here", { recover = true })
      return false
    end
    local _, vwhy = K.backVerb(backShort)
    local backWhy = k.hot and ("healed up (" .. tostring(healedWhy) .. "), back in for one cast") or "equilibrium up, back in"
    decide("step " .. tostring(backShort), backWhy .. "; " .. tostring(vwhy))
    go(backShort, "back", backWhy)
    return true
  end

  -- THE FLY OUT (v4.7.531). Same room throughout: flying renames the gmcp room, nothing else
  -- (.claude/projects/mnemosyne/07-explorer.md, "same room otherwise").
  if FLIGHT[k.phase] and here ~= k.fight then
    K.stop("moved off the fight room by something else while flying", { cool = true })
    return false
  end

  if k.phase == "up" then
    ataxiaTemp.magiKiteHold = t
    if airborne(k) then
      k.phase, k.upAt, k.phaseAt = "air", t, t
      if sw._gmcpFlying and sw._gmcpFlying() then k.gUpSeen = true end
      echo("airborne -- SSC sips and eats; landing when balance and equilibrium are back.")
      return true
    end
    -- REFUSED: flight became impossible (bound, dragged, a flyer latched the ripple), or no
    -- airborne evidence in the hover's own budget. The queued fly is taken back, this kite flies no
    -- more, and the out is the step to a cleared room -- or the kite stops and says why.
    local nofly = K.flyWhyNot(k, false)
    local budget = tonumber(sw.FLY_CONFIRM_MAX) or 10
    if nofly or (t - (tonumber(k.flyAt) or t)) > budget then
      local why = nofly or ("no airborne evidence " .. budget .. "s after the fly was queued")
      if not (M.roomLava and M.roomLava()) then send("cq all") end
      k.noFly = true
      local dir = K.outDir()
      if dir then
        decide("step " .. tostring(dir), "the fly never took: stepping out instead", { skip = { { "fly", why } } })
        go(dir, "out", "the fly never took (" .. why .. ") -- stepping out instead")
        return true
      end
      K.stop("the fly never took (" .. why .. ") and there is no cleared room next door", { cool = true })
      return false
    end
    -- An eaten fly (stupidity replaces queued commands): queue it again once we have been able to
    -- go for K.FLY_RESEND, so the re-send never races the first fly's own takeoff line.
    local able = sw._moveAble and sw._moveAble()
    if able then
      k.ableAt = k.ableAt or t
      if (t - k.ableAt) >= K.FLY_RESEND and (t - (tonumber(k.flySentAt) or 0)) >= K.FLY_RESEND then
        sw._queueMove({ "stand", "fly" })
        k.flySentAt = t
      end
    else
      k.ableAt = nil
    end
    return true
  end

  if k.phase == "air" then
    ataxiaTemp.magiKiteHold = t -- refreshed while we are up
    local gUp = sw._gmcpFlying and sw._gmcpFlying()
    if gUp then k.gUpSeen = true end
    local upFor = t - (tonumber(k.upAt) or t)
    if upFor >= K.SETTLE then
      -- Knocked, dragged or dropped out of the sky: seen up, and gmcp names the ground now. We are
      -- on the floor of the fight room: that is the cast phase. The cause lives on this ripple
      -- (the hover's rule, S._hoverCompromised): no flying for the rest of it.
      if k.gUpSeen and gmcpSaysGround() then
        sw.grounded = true
        k.phase, k.arrivedAt, k.phaseAt = "cast", t, t
        ataxiaTemp.magiKiteHold = nil
        echo("<indian_red>knocked out of the sky<reset> -- in the fight on foot; no flying this ripple.")
        return true
      end
      -- Company in the sky: while up, Char.Items lists the SKY (v4.7.125), so a denizen here is a
      -- flyer, and the air is no safer than the ground. Land and step out from now on.
      if gUp and denizens() > 0 then
        sw.grounded = true
        return landNow(k, "<indian_red>company in the air<reset> -- no flying this ripple")
      end
    end
    -- The Hot Springs heal up here, once this phase (boilOnce); K.landReady then waits for it.
    if boilOnce(k, "in the air") then return true end
    local ready, rwhy = K.landReady(k, t)
    if not ready then
      if upFor > K.AIR_MAX then
        K.stop("still up after " .. K.AIR_MAX .. "s (" .. tostring(rwhy) .. ")", { hover = true })
        return false
      end
      return true
    end
    -- A ONE-CAST ROOM BELOW (the coordinator's D1, review 2026-12-04): the old rule ("fly, sip health, eat
    -- cure, land", v4.7.531) stays for a room that is not hot; above a hot one we land only healed up
    -- (K.healedUp, the same definition as next door). Not healed after HEAL_MAX and one round of the
    -- blows would still kill us: the recovery hover takes the flight (it lands at recoverAt and cured);
    -- with the explorer off no hover runs, so we stay up and say why once. When healing cannot pass
    -- (`never`, fix review 2026-12-04) the hover takes it at once; with the explorer off the player is at
    -- the keys, and the line names the way out (an automatic landing there would be into that room).
    if k.hot then
      local healed, hwhy, never = K.healedUp(k, upFor)
      if not healed then
        if (never or upFor > HEAL_MAX) and ladderLive() then
          K.stop("not healed up in the air (" .. tostring(hwhy) .. ")", { hover = true })
          return false
        end
        local key = "air:" .. tostring(hwhy):gsub("%d", "")
        if k.waitSaid ~= key then
          k.waitSaid = key
          echo("<grey>healing up here<reset> -- " .. tostring(hwhy) .. "; a one-cast room is below."
            .. (never and " Land by hand, or <cyan>mnem swarm magikite off<reset>." or ""))
          decide("hold", "not landing yet: " .. tostring(hwhy) .. " (one cast per visit: " .. tostring(k.hot) .. ")")
        end
        return true
      end
      rwhy = tostring(rwhy) .. ", healed up (" .. tostring(hwhy) .. ")"
    end
    -- The bleed clots before we land into the fight (bleedWaits): stay up; past K.AIR_MAX the recovery
    -- hover takes the flight (its landing waits for the bleed too, S._recoverHealed).
    if bleedWaits(k, "staying up") then
      if upFor > K.AIR_MAX and ladderLive() then
        K.stop("still bleeding after " .. K.AIR_MAX .. "s up", { hover = true })
        return false
      end
      return true
    end
    local safe, swhy = K.healthPermits()
    if not safe then
      if ladderLive() then
        K.stop("landing is not safe: " .. tostring(swhy), { hover = true })
        return false
      end
      -- No hover runs with the explorer off: stay up (ground denizens cannot reach us) until it is.
      if k.waitSaid ~= "land" then
        k.waitSaid = "land"
        echo("<grey>staying up<reset> -- landing is not safe: " .. tostring(swhy) .. " (no hover runs with the explorer off).")
        decide("hold", "not landing: " .. tostring(swhy) .. " (the explorer is off: no hover, staying up)")
      end
      return true
    end
    return landNow(k, "balance and equilibrium back, " .. tostring(rwhy))
  end

  if k.phase == "down" then
    ataxiaTemp.magiKiteHold = t
    if landedSince(k.phaseAt) then
      -- On the ground in the fight room. The denizen list is the sky's until the room re-pushes,
      -- so the cast phase's settle runs from now (v4.7.125: a landing settles, never decides).
      k.phase, k.arrivedAt, k.phaseAt = "cast", t, t
      ataxiaTemp.magiKiteHold = nil
      return true
    end
    if (t - (tonumber(k.phaseAt) or t)) > K.MOVE_MAX then
      K.stop("the land never took in " .. K.MOVE_MAX .. "s", { hover = true })
      return false
    end
    if (t - (tonumber(k.landSentAt) or 0)) >= K.LAND_RESEND then
      send("land")
      k.landSentAt = t
    end
    return true
  end

  K.stop("an unknown phase (" .. tostring(k.phase) .. ")")
  return false
end

-- Status for `mnem swarm magikite`.
function K.status()
  local k = st()
  if k then
    return "kiting: phase " .. tostring(k.phase) .. ", fight room " .. tostring(k.fight)
      .. ", " .. k.cycles .. " cycle(s), " .. k.follows .. " follow(s), " .. k.misses .. " missed line(s)"
      .. ", out by " .. (K.flyWhyNot(k) and ("a step" .. noFlyNote(K.flyWhyNot(k))) or "a fly")
  end
  return "not kiting" .. (ataxiaTemp.magiKiteWhyNot and (" (" .. ataxiaTemp.magiKiteWhyNot .. ")") or "")
    .. (ataxiaTemp.magiKiteLastStop and ("; last stop: " .. ataxiaTemp.magiKiteLastStop) or "")
end
