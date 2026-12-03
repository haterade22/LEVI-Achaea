--[[mudlet
type: script
name: Target Applied Somewhere
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- Combat
- Offensive Things
- Limb Management
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

-- A restored limb is one level better, not whole: mangled -> damaged -> broken (our board and others'
-- read RL2, then rl1, at the restoration line). tAffs alone is not enough: haveAff reads V3, so the
-- next application on that spot did not see the level that was left.
local function leaves(aff)
  tAffs[aff] = true
  if applyAffV3 then applyAffV3(aff) end
end

function target_curedLimb(limb)

  if haveAff("mangled"..limb) then
    erAff("mangled"..limb)
    leaves("damaged"..limb)
  else
    erAff("damaged"..limb)
    tBals.salve = true
    if tBals.timers.salve then killTimer(tBals.timers.salve); tBals.timers.salve = nil end
    if limb ~= "head" and limb ~= "torso" then
      leaves("broken"..limb)
    end
	end
end

function target_salveBal(num)
  local offSalve = num - 0.25
  if tBals.timers.salve then killTimer(tBals.timers.salve) end
  tBals.salve = false
  tBals.timers.salve = tempTimer(offSalve, [[ tBals.salve = true; tBals.timers.salve = nil ]])
end

function target_resetLimb(limb)
  lb.resetLimb(target, limb)
end

-- ============================================
-- THE SALVE BLUFF (classlead 167)
-- ============================================
-- A restoration keeps the salve balance about 4 s, and in that time a person can still apply. The
-- salve "dissolves and quickly disappears", the balance still counts from the first application,
-- and we see the ordinary line. Measured over all logs (kb/afflictions/cure-channels.md):
--   * the extra rows come 1.1 to 3.3 s after the restoration, never after a short salve and never
--     under 1 s. Two rows under 0.65 s are a burst of late rows, so a short gap is no proof of one.
--   * a person who mended a limb with a worse one still up applied again after 0.84 to 1.23 s.
-- So a row inside a restoration we believe in is a bluff, except the next row (under 1.4 s) when
-- the first application could have been a mending: that one says the first was a mending.
local SAME_ROW = 0.1          -- 391/393 and 395/396 read the same row
local MENDING_NEXT = 1.4
local RESTORATION = 3.7       -- the shortest printed clock is 3.78 s

-- A scalded person's salves take half as long again, the cure and the balance: our own restorations ended after 5.95 s
-- (head, kb/raw/logs/ours/2026-12-02_104923_Harkon.log:2151) and 6.12 s (body, 2026-12-02_105932_Aegoth.log:3132).
function target_salveSlow()
  return haveAff("scalded") and 1.5 or 1
end

-- mending: what a short salve could have cured instead ("rightleg"), true for another spot, nil
-- when there was nothing for a short salve to cure. lasts: for the two torso salves that take 6.5 s (trigger 393).
function target_restorationStarted(mending, lasts)
  ataxiaTemp.targetRestoration = { who = target, at = getEpoch(), mending = mending, slow = target_salveSlow() }
  ataxiaTemp.targetRestoration.till = math.max(RESTORATION * target_salveSlow(), lasts or 0)
end

-- True when this application of the target's is inside a restoration we believe in.
function target_salveBluff()
  local r = ataxiaTemp.targetRestoration
  if not r or r.who ~= target then return false end
  local since = getEpoch() - r.at
  if since < SAME_ROW then return false end
  local over = since >= r.till
  local mended = not over and r.mending and since < MENDING_NEXT * r.slow
  if not over and not mended then return true end
  ataxiaTemp.targetRestoration = nil
  if mended then
    -- The limb counter began its own 4 s at that row (lb.salve), and would reset a limb that is still broken.
    local counter = lb and lb[target:lower():title()]
    if counter and counter.t and counter.t.cure then killTimer(counter.t.cure); counter.t.cure = nil end
    for _, id in ipairs({ "checkBreak", "headRestore" }) do      -- the limbs' timer (below) and the head's (trigger 392)
      if ataxiaTemp[id] then killTimer(ataxiaTemp[id]); ataxiaTemp[id] = nil end
    end
    ataxia_Echo("Looks like the last apply was mending.")
    target_salveBal(1.1)
    if r.mending ~= true then erAff("broken" .. r.mending) end
  end
  return false
end

function target_appliedTo(where)
  -- The first restoration still runs: its timer, the salve balance and the limbs stay as they are.
  if target_salveBluff() then return end

  -- Central crushedthroat check (head apply could have been pending)
  if ataxiaTemp.crushedCheck and ataxiaTemp.crushedCheck.pending then
      local now = getEpoch()
      if now - ataxiaTemp.crushedCheck.lastApply < 1.2 then
          if haveAff("crushedthroat") then
              erAff("crushedthroat")
          end
          killTimer(ataxiaTemp.crushedCheck.timer)
          ataxiaTemp.crushedCheck.pending = false
          ataxiaTemp.crushedCheck.timer = nil
          target_salveBal(1.1)
      end
  end

  local limb = where == "arms" and "arm" or "leg"
  for _, side in ipairs({ "left", "right" }) do
      if haveAff("damaged"..side..limb) or haveAff("mangled"..side..limb) then
          local who, slow = target, target_salveSlow()
          if ataxiaTemp.checkBreak then killTimer(ataxiaTemp.checkBreak) end
          ataxiaTemp.checkBreak = tempTimer(3.7 * slow, function()
              ataxiaTemp.checkBreak = nil
              if target ~= who then return end
              target_curedLimb(side..limb)
              target_resetLimb(side.." "..limb)
          end)
          target_salveBal(4 * slow)
          -- A mending cures the OTHER limb, and only when that one has nothing worse. The level-1 break of this
          -- limb stays up beside the worse one (leaves), and a mending does not reach it.
          local other = (side == "left" and "right" or "left")..limb
          local mendable = haveAff("broken"..other) and not haveAff("damaged"..other) and not haveAff("mangled"..other)
          target_restorationStarted(mendable and other or nil)
          return
      end
  end
  erAff("broken" .. (haveAff("brokenleft"..limb) and "left" or "right") .. limb)
  target_salveBal(1.1)
end
