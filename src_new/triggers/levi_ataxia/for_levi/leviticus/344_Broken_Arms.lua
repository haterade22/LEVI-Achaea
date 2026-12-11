--[[mudlet
type: trigger
name: Broken Arms
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Basher
- Bashing
- Basher Lines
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
- pattern: You cannot do that because both of your arms must be whole and unbound.
  type: 3
- pattern: You are transfixed and cannot do that. You must writhe to escape.
  type: 3
]]--

--[[
    OUR OFFENCE IS DEAD AND THE GAME JUST SAID SO.

    This used to fire an UNTHROTTLED `diag` -- and nothing in the package parses our
    own DIAGNOSE output (greps: "afflicted by" -> 0, "You are:" -> 0; onDiagnoseV3 is
    defined but has zero call sites). So the only effect was six lines of console spam
    at the exact moment the screen mattered most; it fired 3x in 0.8s in the live log
    of 2026-07-30 while two malagmae shattered both arms. The other two diagnose
    senders are both throttled (basher/001:108-110, 004_Aff_gains_losses:36-38); this
    one never was.

    What the line is actually worth: it is an authoritative "the attack we just queued
    did NOT execute" signal. The owned battlerage rotations stamp their cooldown at
    SEND time and hold the pick in an in-flight replay, so a rejected round would
    otherwise (a) burn the client-side cooldown on an ability that never fired and
    (b) keep replaying a command the game will refuse again. Roll both back -- the same
    treatment 329_Battlerage_Global_Cooldown gives the "must wait" rejection.

    NOTE the battlerage itself is a SEPARATE command in the same queued chain, so it is
    not necessarily lost -- collide/onslaught need no arms. Only the weapon swing dies.
]]--

-- TRANSFIXED, NOT BROKEN (2026-12-11, death record 2026-12-11_144044). While we are transfixed the game
-- refuses the round twice: "You are transfixed and cannot do that. You must writhe to escape." and then this
-- trigger's line, with both arms whole (the prompt showed no broken limb; Echo of Nemuritoaure: "You are
-- transfixed by the horror of Nemuritoaure."). Same pair in kb/raw/logs/2026-12-04_bravado-blazing-deaths.txt:246-247.
-- The transfix line is stamped here (the game line is the authority; the tracker's `transfixation` is the other
-- source), and the arms line within TRANSFIX_PAIR s of it, or with `transfixation` tracked, says "transfixed".
local TRANSFIX_LINE = "You are transfixed and cannot do that. You must writhe to escape."
local TRANSFIX_PAIR = 1
local nowT = (getEpoch and getEpoch()) or 0
ataxiaTemp = ataxiaTemp or {}

-- Drop the in-flight replay on every owned rotation: the queued round was refused. The transfix line
-- refuses it too (each command of a transfixed round gets that line), so both lines drop it (review of v4.7.662).
for _, k in ipairs({"rwBrPending", "dwBrPending", "psionBrPending", "gdragonBrPending"}) do
	ataxiaTemp[k] = nil
end

if line == TRANSFIX_LINE then
	ataxiaTemp.transfixRefusedAt = nowT
	return
end
local affs = ataxia and ataxia.afflictions or {}
local lineAt = tonumber(ataxiaTemp.transfixRefusedAt)
local transfixed = affs.transfixation or affs.transfixed
	or (lineAt ~= nil and nowT - lineAt >= 0 and nowT - lineAt <= TRANSFIX_PAIR)
-- The arms first (review of v4.7.662): both arms broken is a fact the tracker holds whatever else is
-- true. Broken arms keep the old path and its stamp, transfixed or not; the echo then says both.
local armsOut = ataxia_selfArmsOut and ataxia_selfArmsOut() or false

-- v4.7.514: the game says our weapon round cannot land. The swarm's one-retreat rule reads this
-- (with ataxia_selfArmsOut) through ataxiaBasher_weaponRefused (basher/001): "what is in this room
-- we kill" is false when nothing we swing lands. Session state. Not when only the transfix refused it:
-- the arms are whole, and the transfix ends with a writhe (2026-12-11).
if armsOut or not transfixed then
	ataxiaTemp.armsRefusedAt = nowT
end

if ataxiaEcho and ataxiaBasher and ataxiaBasher.enabled then
	-- "whole AND UNBOUND": web, entanglement or binding produce this line with both arms intact. The
	-- death log of 2026-09-18 printed "Both arms broken" three times on prompts showing `web` and no
	-- broken limb, which sent the diagnosis the wrong way (v4.7.321).
	local a = affs
	if transfixed and armsOut then
		ataxiaEcho("<red>Both arms broken<reset> and <red>transfixed<reset> -- weapon attack refused; battlerage and pet still ride.")
	elseif transfixed then
		ataxiaEcho("<red>Transfixed<reset> (arms whole, not broken) -- weapon attack refused until we writhe free; battlerage and pet still ride.")
	else
		local why = (a.webbed or a.entangled or a.bound) and "Arms bound (web/entangled/bound)" or "Both arms broken"
		ataxiaEcho("<red>" .. why .. "<reset> -- weapon attack refused; battlerage and pet still ride.")
	end
end
