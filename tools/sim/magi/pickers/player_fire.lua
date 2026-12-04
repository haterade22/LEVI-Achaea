--- player_fire.lua -- a top player's fire route, as the simulator reads it (PLAYER, .tmp/debate/magi/facts.md
-- "A top player's routes", 2026-12-04):
--   main:    magma > bombard > shalestorm > scintilla > dehydrate > firelash > conflagrate > emanation fire >
--            firelash > destroy below 40%. "Hold fire 3 until conflagrate, then emanation fire (+2 -> 4 burns), then
--            firelash to keep burns up."
--   variant: magma > bombard > shalestorm > mudslide > firelash > emanation earth > firelash > conflagrate >
--            emanation fire > firelash/destroy; "use it when the target cures burns before broken limbs".
-- He summons an efreeti first: run this picker with --efreeti-rows N (or --picker-set LABEL:efreeti_every=N).
-- The variant starts when a burn was cured while a broken limb stayed (seen across two rounds).
--
-- A picker file returns function(S) -> command. S: now, air, earth, fire, water, burns, conflagrated, scalded,
-- calcifiedTorso, shalestorm, spark, hpKnown, hp (nil when unknown), shield, affs (name -> 1), mem (this fight's
-- own table), T (the target's name).
return function(S)
  local T, a, m = S.T, S.affs, S.mem
  local function c(s, x) return "cast " .. s .. " at " .. T .. (x and (" " .. x) or "") end
  local hp = S.hpKnown and S.hp or nil
  local kill = S.conflagrated and hp ~= nil and hp <= 40
  local limb = (a.brokenleftleg or a.brokenrightleg or a.brokenleftarm or a.brokenrightarm) and true or false
  if m.prevBurns and S.burns < m.prevBurns and limb and m.prevLimb then m.variant = true end
  m.prevBurns, m.prevLimb = S.burns, limb
  if S.shalestorm then m.stormSeen = true end
  if S.calcifiedTorso then m.emanatedEarth = true end

  if S.shield then
    if kill then return c("erode", "maintain") end
    return c("meteorite", S.fire < 3 and "flaming 4" or "pure 4")
  end
  if kill then return c("destroy") end
  if not m.magma then
    m.magma = true
    return c("magma")
  end
  if not m.stormSeen then
    if S.earth < 2 then return c("bombard") end
    return c("shalestorm")
  end

  if m.variant then
    if not m.mud then m.mud = true; return c("mudslide") end
    if not m.lash1 then m.lash1 = true; return c("firelash") end
    if not m.emanatedEarth then
      if S.earth == 3 then return c("emanation", "earth") end
      return c("bombard")
    end
  else
    if S.shalestorm and not m.scint then
      m.scint = true
      return "staffcast scintilla at " .. T
    end
    if not S.conflagrated and not m.dehyd then
      m.dehyd = true
      return c("dehydrate")
    end
  end
  if not S.conflagrated then
    if S.burns >= 2 and S.fire >= 2 then return c("conflagrate") end
    return c("firelash")
  end
  if S.fire == 3 then return c("emanation", "fire") end
  return c("firelash")
end
