--- player_lock.lua -- a top player's lock route, as the simulator reads it (PLAYER, .tmp/debate/magi/facts.md
-- "A top player's routes", 2026-12-04; a sketch): asthma first (magma, dehydrate, bombard for air 1, dehydrate,
-- fulminate), then mudslide at water 2 (slickness + anorexia from water 2->3; at water 3 build mentals until it decays
-- to 2), then a mental flood (fulminate/dehydrate/bombard/magma), freeze when asthma + slickness + anorexia and 2+
-- mentals, then hypothermia/glaciate; emanation air at air 3 always; emanation earth at earth 3 under 55% health;
-- fulminate whenever epilepsy without paralysis. The retardation/overload variant is not modelled. S: see
-- player_fire.lua.
--
-- Asthma is put back when it is cured: an air spell grows air into it from 0, so at air 1-2 air is raised to 3 and
-- emanated (that clears it), and the next fulminate gives asthma. While water is 3 the flood leaves dehydrate out, so
-- water decays to 2 for the next mudslide. Mentals are the goldenseal/focus afflictions; stuttering is not one.
local OPENER = { "magma", "dehydrate", "bombard", "dehydrate", "fulminate" }
local MENTALS = { "epilepsy", "dizziness", "confusion", "stupidity", "shyness" }
local FLOOD = { "fulminate", "dehydrate", "bombard", "magma" }

return function(S)
  local T, a, m = S.T, S.affs, S.mem
  local function c(s, x) return "cast " .. s .. " at " .. T .. (x and (" " .. x) or "") end
  local frozen = a.frozen ~= nil
  local hp = S.hpKnown and S.hp or nil
  if S.shield then
    if frozen then return c("erode", "maintain") end
    return c("meteorite", S.water < 3 and "frozen 4" or "pure 4")
  end
  if S.air == 3 then return c("emanation", "air") end
  if a.epilepsy and not a.paralysis then return c("fulminate") end
  if S.earth == 3 and hp ~= nil and hp < 55 then return c("emanation", "earth") end
  if frozen then
    if not a.hypothermia then return c("hypothermia") end
    if S.water < 2 or S.air < 2 then return c("freeze") end
    return c("glaciate")
  end
  m.i = m.i or 0
  if m.i < #OPENER then
    m.i = m.i + 1
    return c(OPENER[m.i])
  end
  if not a.asthma then return c("fulminate") end
  local mentals = 0
  for _, x in ipairs(MENTALS) do if a[x] then mentals = mentals + 1 end end
  if a.slickness and a.anorexia and mentals >= 2 then return c("freeze") end
  if not a.slickness and S.water == 2 then return c("mudslide") end
  for _ = 1, #FLOOD do
    m.f = ((m.f or 0) % #FLOOD) + 1
    local spell = FLOOD[m.f]
    if not (spell == "dehydrate" and S.water == 3) then return c(spell) end
  end
end
