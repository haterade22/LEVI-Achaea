--- player_glaciate.lua -- a top player's glaciate route, as the simulator reads it (PLAYER, .tmp/debate/magi/facts.md
-- "A top player's routes", 2026-12-04): magma > bombard > (shalestorm) > mudslide > firelash > emanation earth >
-- freeze x3 > hypothermia > glaciate x2. "Scalded + emanation earth take their salve balance, so freeze stacks. One
-- shield breaks the timing; shalestorm breaks a shield raised after the emanation. If they do NOT cure the calcified
-- torso, bombard to earth 3, emanate earth again, repeat." S: see player_fire.lua.
return function(S)
  local T, a, m = S.T, S.affs, S.mem
  local function c(s, x) return "cast " .. s .. " at " .. T .. (x and (" " .. x) or "") end
  local frozen = a.frozen ~= nil
  if S.shield then
    if frozen then return c("erode", "maintain") end
    if m.emanated and S.earth >= 2 and not S.shalestorm then return c("shalestorm") end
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
  if not m.emanated then
    if not S.scalded and not m.magma then m.magma = true; return c("magma") end
    if S.earth < 2 then return c("bombard") end
    if S.earth == 2 then return c("mudslide") end
    if S.fire < 2 and not m.lashed then m.lashed = true; return c("firelash") end
    m.emanated = true
    return c("emanation", "earth")
  end
  return c("freeze")
end
