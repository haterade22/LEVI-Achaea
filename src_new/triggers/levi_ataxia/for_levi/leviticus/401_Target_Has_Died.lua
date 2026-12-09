--[[mudlet
type: trigger
name: Target Has Died
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Remove Afflictions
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
- pattern: ^You have slain (\w+).$
  type: 1
- pattern: ^(\w+) has been slain by (.+).$
  type: 1
- pattern: ^Unable to withstand the arrow piercing \w+ chest, (\w+) stumbles to the ground, collapsing in a pool of\w+ own
    blood.$
  type: 1
]]--

local name = matches[2]

-- v4.7.516: our own kill of an adventurer is called to the party, "Slain Tabethys", whether or not it
-- was our target. Only the first pattern ("You have slain <one word>."): another player's kill is not
-- ours to call, and a mob line ("You have slain a rat, retrieving the corpse.") has more words, so
-- the pattern does not match it. An adventurer kill is PvP, so there is no PvE switch.
if matches[1] and matches[1]:sub(1, 15) == "You have slain " then
	send("pt Slain " .. name, false)
end
local space = math.floor((13-string.len(name))/2)

if type(target) == "string" then
	if isTargeted(matches[2]) then
		cecho("\n            <DimGrey>.-'~~~~~~~`-.")
		cecho("\n          <DimGrey>.'             `.")
		cecho("\n          <DimGrey>|   <tomato>R . I . P   <DimGrey>|")
		cecho("\n          <DimGrey>|               |")
		cecho("\n          <DimGrey>| <tomato>"..string.rep(" ", space)..name..string.rep(" ",13-string.len(name)-space).." <DimGrey>|")
		cecho("\n<green>        \\\\<DimGrey>| <purple>* <violet>* <orchid>* <NavajoWhite>* <orchid>* <violet>* <purple>* <DimGrey>|<green>//")
		cecho("\n<green>        ^^^^^^^^^^^^^^^^^^^^^")
		send("cq all")
		-- The Shikudo offenses send nothing more at a corpse (006, shikudo.targetUsable; v4.7.456).
		if shikudo and shikudo.markDead then shikudo.markDead(name) end

		tAffs = {blindness = false, deafness = false, shield = false, rebounding = false, curseward = false}
		if resetStatesV3 then resetStatesV3() end
		haveshadow = false   -- a claimed shadow does not outlive its owner (Depthswalker)
		ataxia_resetTargetBals()
    if ataxiaTemp.lastAssess then ataxiaTemp.lastAssess = 100 end
    twohanded_resetFractures()
    -- The Magi routes' per-target state (mage/004 reset: the cc lock clock, the glaciate stall, the calcifications):
    -- a rematch with the same name gets no "changed target" event (016 switchTarget returns at "Same target"), so
    -- without this it started cc on the glaciate route and vv on the fire route (the second review, item A).
    if magi and magi.offense and magi.offense.reset then magi.offense.reset() end
    -- The Blademaster finisher (005: impaled, bleeding ready, bladetwists): a rematch with the same name must not
    -- start at BROKENSTAR (deep review 2026-12-08). The target-change reset in blademaster.run never sees it.
    if blademaster and blademaster.resetBrokenstarState then blademaster.resetBrokenstarState() end
    -- The Tekura group round's kai ability waiting for its answer (tekura/002): `cq all` above emptied the queue.
    if tekura6 and tekura6.state then tekura6.state.groupKaiSent = nil end
    expandAlias("res")
	end
end

if ataxia_paused() and not ataxia.defences.deliverance then
	ataxiaToggle("on")
  tzantzacurse = false


end
-- The rest is about OUR target. It ran for every death in the room, so when an ally died our target's
-- health read 100 again and a Magi's destroy (35%) went back to waiting (2026-12-02).
if type(target) == "string" and not tonumber(target) and not isTargeted(name) then return end
mindlocked = false
wantmindlock = true
lightbind = false
-- v4.7.382: tAffs is only rebuilt above when the dead player was OUR target; guard the bare
-- field writes below so a half-loaded profile does not throw on every death line.
tAffs = tAffs or {}
tAffs.bleed = 0
php = 100
targetHealth = 100
pm = 100
if type(ataxiaTemp) == "table" and type(ataxiaTemp.manaReading) == "table" and ataxiaTemp.manaReading.who == string.lower(name) then
  ataxiaTemp.manaReading = nil
end
tAffs.rebounding = false

if ataxia_isClass("depthswalker") then
dwaeon = true
tspeed = false
end
