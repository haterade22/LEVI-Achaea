--- player_glaciate.lua -- a top player's glaciate route, as the simulator reads it (PLAYER, .tmp/debate/magi/facts.md
-- "A top player's routes", 2026-12-04): magma > bombard > (shalestorm) > mudslide > firelash > emanation earth >
-- freeze x3 > hypothermia > glaciate x2. "Scalded + emanation earth take their salve balance, so freeze stacks. One
-- shield breaks the timing; shalestorm breaks a shield raised after the emanation. If they do NOT cure the calcified
-- torso, bombard to earth 3, emanate earth again, repeat." S: see player_fire.lua.
--
-- Read from live state, not a step counter: the emanation counts as landed only when the calcified torso shows; the
-- freeze stage gets three freezes (insulation, shivering, frozen); when they do not freeze the target, or the frozen
-- was cured (hypothermia restored first), the route starts again from magma.
return function(S)
  local T, a, m = S.T, S.affs, S.mem
  local function c(s, x) return "cast " .. s .. " at " .. T .. (x and (" " .. x) or "") end
  local frozen = a.frozen ~= nil
  if S.calcifiedTorso then m.emanated = true end
  if frozen then m.wasFrozen = true end
  if S.shield then
    -- A storm cast in the opener breaks a later shield with its pummel; the cast itself is blocked by a shield.
    if frozen then return c("erode", "maintain") end
    return c("meteorite", S.water < 3 and "frozen 4" or "pure 4")
  end
  -- The torso they leave: its damage escalates, and an emanation at serious trauma kills.
  if m.emanated and (a.mildtrauma or a.serioustrauma) and not frozen then
    if S.earth == 3 then return c("emanation", "earth") end
    return c("bombard")
  end
  if frozen then
    if not a.hypothermia then return c("hypothermia") end
    if S.water < 2 or S.air < 2 then return c("freeze") end
    return c("glaciate")
  end
  if m.emanated then
    if m.wasFrozen or (m.freezes or 0) >= 3 then
      m.emanated, m.wasFrozen, m.freezes, m.storm, m.lashed = nil, nil, 0, nil, nil   -- start the route again
    else
      m.freezes = (m.freezes or 0) + 1
      return c("freeze")
    end
  end
  if not S.scalded then return c("magma") end
  if S.earth < 2 then return c("bombard") end
  if S.earth == 2 and not S.shalestorm and not m.storm then
    m.storm = true
    return c("shalestorm")
  end
  if S.earth == 2 then return c("mudslide") end
  if S.fire < 2 and not m.lashed then
    m.lashed = true
    return c("firelash")
  end
  return c("emanation", "earth")
end
