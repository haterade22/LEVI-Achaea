--[[mudlet
type: trigger
name: dealt limb damage
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- LeviAtax
- limb.1.2
- Limb
attributes:
  isActive: 'yes'
  isFolder: 'no'
  isTempTrigger: 'no'
  isMultiline: 'no'
  isPerlSlashGOption: 'no'
  isColorizerTrigger: 'no'
  isFilterTrigger: 'no'
  isSoundTrigger: 'no'
  isColorTrigger: 'no'
  isColorTriggerFg: 'no'
  isColorTriggerBg: 'no'
triggerType: 0
conditonLineDelta: 0
mStayOpen: 0
mCommand: ''
packageName: ''
mFgColor: '#ff0000'
mBgColor: '#ffff00'
mSoundFile: ''
colorTriggerFgColor: '#000000'
colorTriggerBgColor: '#000000'
patterns:
- pattern: ^As your blow lands with a crunch, you perceive that you have dealt (?<amount>.+)% damage to (?<name>\w+)'s (?<limb>.+)\.$
  type: 1
- pattern: ^As you carve into (?<name>\w+), you perceive that you have dealt (?<amount>.+)% damage to (\w+) (?<limb>.+)\.$
  type: 1
]]--

-- Both patterns can name yourself. A rebound must never become a target hit or a party call.
-- .tmp/bp/desitru.log:2855-2857. Defer the echo beyond any gags in this trigger pass.
if type(matches.name) == "string" and matches.name:lower() == "yourself" then
  local message = "<indian_red>REBOUND: your " .. matches.limb .. " took " .. matches.amount .. "%<reset>"
  tempTimer(0, function() ataxiaEcho(message) end)
  return false, "rebound damaged us, not the target"
end
lb.addHit(matches.name, matches.limb, tonumber(matches.amount))
-- The per-hit limb call, "Hit Sadey left arm for 9.2%." One per damage line: a Shikudo combo made
-- three of them, among eight party says a combo in the 2026-10-27 group log. `relaylimbs on|off`
-- (ataxia_relayLimbHits, misc_scripts/031); unset, it is off for a Monk and on for every other
-- class, as before (v4.7.456).
if partyrelay and not ataxia.afflictions.aeon and (not ataxia_relayLimbHits or ataxia_relayLimbHits()) then
if ataxia_partyCallAllowed(matches.name) then send("pt Hit " ..matches.name.." "..matches.limb.. " for "..matches.amount.."%") end
end

-- Two Handed Runewarden: remember this hit's damage per weapon AND battlefury focus (speed hits
-- harder, precision lands 2 fractures), so limb prep predicts the focus it is about to use.
if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Two Handed" and rw2h then
rw2h.recordHit(matches.amount)
end

if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Dual Cutting" then
ataxiaTables.limbData.dwcSlash = tonumber(matches.amount)
end

if gmcp.Char.Status.class == "Runewarden" and ataxia.vitals.knight == "Sword and Shield" then
ataxiaTables.limbData.snbSlice = tonumber(matches.amount)
end

if gmcp.Char.Status.class == "Infernal" and ataxia.vitals.knight == "Dual Cutting" then
ataxiaTables.limbData.dwcSlash = tonumber(matches.amount)
end


if gmcp.Char.Status.class == "Infernal" and ataxia.vitals.knight == "Sword and Shield" then
ataxiaTables.limbData.snbSlice = tonumber(matches.amount)
end



if gmcp.Char.Status.class == "Blue Dragon" or gmcp.Char.Status.class == "Red Dragon" or gmcp.Char.Status.class == "Green Dragon" or gmcp.Char.Status.class == "Black Dragon" or gmcp.Char.Status.class == "Golden Dragon" or gmcp.Char.Status.class == "Silver Dragon" then
ataxiaTables.limbData.dragonRend = tonumber(matches.amount)
end

if gmcp.Char.Status.class == "Priest" then
ataxiaTables.limbData.priestSmite = tonumber(matches.amount)
end
if gmcp.Char.Status.class == "Bard" then
ataxiaTables.limbData.bardRapier = tonumber(matches.amount)
end

if gmcp.Char.Status.class == "Psion" then
ataxiaTables.limbData.psionweaves = tonumber(matches.amount)
end
