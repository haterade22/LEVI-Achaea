--[[mudlet
type: trigger
name: Proned
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Add Afflictions
- Third Person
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
- pattern: ^A guardian angel extends a hand in the direction of (\w+), and \w+ is suddenly sent sprawling to the ground by
    an invisible force.$
  type: 1
- pattern: ^The shadow of (\w+) springs into action, violently lashing out at its corporial twin and driving \w+ to \w+ knees.$
  type: 1
- pattern: ^(\w+) closes \w+ eyes, curls up into a ball and falls asleep.$
  type: 1
- pattern: ^\w+ raises \w+ trunk into the air and trumpets mightily, knocking (\w+) to the ground.$
  type: 1
- pattern: ^\w+ tramples over (\w+) with \w+ enormous body.$
  type: 1
- pattern: ^With a synchronous, guttural rasp, \w+'s many serpentine heads breathe forth wisps of rapidly condensing smoke
    that entangle (\w+) in a tangible web.$
  type: 1
- pattern: ^A mighty, bestial roar from \w+ leaves (\w+) looking dazed.$
  type: 1
- pattern: ^The staff sweeps the legs out from under (\w+), sending \w+ sprawling.$
  type: 1
- pattern: ^(\w+) slips on a thin layer of fluid, \w+ feet flying out from under \w+.$
  type: 1
- pattern: ^Water thunders down upon (\w+), driving \w+ relentlessly to \w+ knees.$
  type: 1
- pattern: ^Drawing an enormous breath, you exhale, expelling a gale of wind with such force that (\w+) is knocked over.$
  type: 1
- pattern: ^The shadow of (\w+) springs into action, violently lashing out at its corporeal twin and driving \w+ to \w+ knees.
  type: 1
- pattern: ^A gust of wind strikes (\w+), throwing (\w+) to the ground.$
  type: 1
- pattern: ^(\w+) is flung violently from \w+ feet.$
  type: 1
- pattern: ^You lunge downward, slamming the edge of .+ into the shins of (\w+).$
  type: 1
- pattern: ^The power of your blow sweeps the legs out from under (\w+).$
  type: 1
- pattern: ^Sweeping out with a blade hand, you strike at the back of (\w+)'s knee.$
  type: 1
- pattern: ^You knock the legs out from under (\w+) and send \w+ sprawling.$
  type: 1
- pattern: ^\w+ delivers a series of lashes to (\w+) with a translucent lash.$
  type: 1
- pattern: ^(\w+)'s eyes close suddenly as \w+ falls asleep.$
  type: 1
- pattern: ^As your blow cuts deeply into the leg of (\w+), you drive savagely forward, taking \w+ clean off\w+ feet\.$
  type: 1
- pattern: ^You step inside the wide open guard of (\w+), .+ casting \w+ ruthlessly to the ground\.$
  type: 1
]]--

if isTargeted(matches[2]) then
	tAffs.prone = true
	erAff("shield")
	selectString(line,1)
	setBold(true)
	fg("violet")
	resetFormat()
  tarAffed("prone")
  confirmAffV2("prone")
  tarAffed("prone")
  -- Our Blademaster KNEES strike (2026-12-08, the group round `sr`, blademaster/005 STRATEGY 5): with party
  -- relay on, the party hears it in the shape of the Monk's call (calls/001). Our target only (above), our line
  -- only (the third person is "Sweeping out with a blade hand, <name> strikes at the back of ..."). Not while the
  -- mount flag is up: KNEES pulls a rider off the mount instead, and what it prints then is not captured
  -- (kb/CONFLICTS.md #59), so it may be this line without a prone. tmounted is one global that no target change
  -- resets: it counts only when trigger 265 recorded no owner, or this target as the owner (ataxiaTemp.mountedWho).
  -- The game line names the whole name; the owner is our target as typed, so it may be part of a name (`t bo`)
  -- until 016 completes it: a prefix then, but an owner who is a player in the room is a whole name, and only
  -- the exact name matches (a mount of Kai is not Kaiden's). Aeon: no party call, as combatQueue (003).
  if line:find("^Sweeping out with a blade hand, you strike at the back of ") and partyrelay then
    local owner, who = ataxiaTemp and ataxiaTemp.mountedWho, matches[2]:lower()
    owner = type(owner) == "string" and owner:lower() or owner
    local whole = false
    if type(owner) == "string" then
      for _, p in ipairs(ataxia and ataxia.playersHere or {}) do
        if type(p) == "string" and p:lower() == owner then whole = true end
      end
    end
    local rider = tmounted and (owner == nil or (type(owner) == "string" and owner ~= ""
      and (owner == who or (not whole and who:sub(1, #owner) == owner))))
    if rider then
      ataxiaEcho("pt " .. matches[2] .. ": prone not called -- the mount flag is up for them (KNEES dismounts a rider).")
    elseif ataxia and ataxia.afflictions and ataxia.afflictions.aeon then
      ataxiaEcho("pt " .. matches[2] .. ": prone not called -- we are in aeon.")
    elseif ataxia_partyCallAllowed(matches[2]) then
      send("pt " .. matches[2] .. ": prone")
    end
  end
end

