--- player_fire.lua -- a top player's fire route, as the simulator reads it (PLAYER, .tmp/debate/magi/facts.md
-- "A top player's routes", 2026-12-04): magma > bombard > shalestorm > scintilla > dehydrate > firelash >
-- conflagrate > emanation fire > firelash > destroy below 40%. "Hold fire 3 until conflagrate, then emanation fire
-- (+2 -> 4 burns), then firelash to keep burns up." The efreeti he summons first is not modelled.
-- A picker file returns function(S) -> command. S: now, air, earth, fire, water, burns, conflagrated, scalded,
-- calcifiedTorso, shalestorm, spark, hpKnown, hp (nil when unknown), shield, affs (name -> 1), mem (this fight's
-- own table), T (the target's name).
return function(S)
  local T, a, m = S.T, S.affs, S.mem
  local function c(s, x) return "cast " .. s .. " at " .. T .. (x and (" " .. x) or "") end
  local hp = S.hpKnown and S.hp or nil
  local kill = S.conflagrated and hp ~= nil and hp <= 40
  if S.shield then
    if kill then return c("erode", "maintain") end
    return c("meteorite", S.fire < 3 and "flaming 4" or "pure 4")
  end
  if kill then return c("destroy") end
  if not S.scalded and not S.conflagrated then return c("magma") end
  if not S.shalestorm and not m.storm then
    if S.earth < 2 then return c("bombard") end
    m.storm = true
    return c("shalestorm")
  end
  if S.shalestorm and not m.scint then
    m.scint = true
    return "staffcast scintilla at " .. T
  end
  if not S.conflagrated then
    if S.burns >= 2 and S.fire >= 2 then return c("conflagrate") end
    -- Hold fire 3: dehydrate stacks a burn on a weary target, firelash adds one.
    if a.weariness then return c("dehydrate") end
    if not a.nausea then return c("dehydrate") end
    return c("firelash")
  end
  if S.fire == 3 then return c("emanation", "fire") end
  return c("firelash")
end
