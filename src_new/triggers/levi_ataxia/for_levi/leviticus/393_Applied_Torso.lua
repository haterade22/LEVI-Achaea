--[[mudlet
type: trigger
name: Applied Torso
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Combat/Aff Tracking
- Remove Afflictions
- Groups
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
- pattern: ^(\w+) takes some salve from a vial and rubs it on \w+ torso.$
  type: 1
- pattern: ^(\w+) takes some salve from a vial and rubs it on \w+ body\.$
  type: 1
]]--

if isTargeted(matches[2]) then
  -- restore passive cures if needed
  if passiveFailsafe then restorePassiveCure() end

  -- Before the erase, which would leave the branches this proof rules out standing (007).
  if proveAffAbsentV3 then proveAffAbsentV3("slickness", "salve") end
  -- slickness and bloodfire always applied
  erAff("slickness")
  erAff("bloodfire")

  -- A row inside a restoration is probably a bluff (target_salveBluff, limb_management/007).
  if target_salveBluff and target_salveBluff() then
      targetIshere = true
      return
  end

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

  local salvetimer = false
  -- The torso's damage from the limb counter (lb, limb/002), read before this application
  -- changes it: lb.salve (trigger limb/003) resets a broken torso 4.0 s after the line, so the
  -- branches below do not reset it themselves. This read the global tLimbs, which nothing defines
  -- since it was removed, so every body or torso application without hypothermia raised an error
  -- here. With a calcified torso, 391 leaves the application to this trigger, so nothing counted
  -- the restoration down.
  local L = lb and lb[target] and lb[target].hits
  local torso = (L and L.torso) or 0
  local who = target
  -- The Magi routes' beliefs go with the V3 erase (mage/004 noteTorsoCured, the plan S review's item 2).
  local function torsoCured()
    if magi and magi.offense and magi.offense.noteTorsoCured then magi.offense.noteTorsoCured(who) end
  end
  -- This application's token (mage/004 noteTargetSalve, set below; the timers read it when they run). When 025's
  -- "The fires consuming <T> diminish somewhat." follows this row, it was a MENDING, and the restoration these timers
  -- assume never happened (mage/004 noteMendingRow, the second review's item B): they then erase nothing.
  local salveToken
  local function mending()
    return magi and magi.offense and magi.offense.salveVoided and magi.offense.salveVoided(salveToken) or false
  end

  -- Hypothermia logic
  if haveAff("hypothermia") then
      if haveAff("timeflux") then
          tempTimer(6.5, function()
              if target ~= who or mending() then return end
              erAff("hypothermia")
              ataxia_boxEcho("they cured hypothermia", "DodgerBlue")
          end)
          salvetimer = 6.5
      else
          salvetimer = 3.5 * (target_salveSlow and target_salveSlow() or 1)
          tempTimer(salvetimer, function()
              if target ~= who or mending() then return end
              erAff("hypothermia")
              ataxia_boxEcho("they cured hypothermia", "DodgerBlue")
          end)
      end

  -- Scalded + Calcified Torso
  elseif haveAff("scalded") and haveAff("calcifiedtorso") and torso <= 199 then
      tempTimer(6.5, function()
          if target ~= who or mending() then return end
          erAff("calcifiedtorso")
          torsoCured()
          ataxia_boxEcho("they cured Torso Damage", "DodgerBlue")
      end)
      salvetimer = 6.5
  elseif haveAff("scalded") and haveAff("calcifiedtorso") and torso >= 200 then
      tempTimer(6.5, function()
          if target ~= who or mending() then return end
          erAff("calcifiedtorso")
          torsoCured()
          ataxia_boxEcho("they cured ******* Lvl 2 Torso *****", "DodgerBlue")
      end)
      salvetimer = 6.5

  -- Calcified torso only (no scald)
  elseif haveAff("calcifiedtorso") and not haveAff("scalded") and torso <= 199 then
      tempTimer(4, function()
          if target ~= who or mending() then return end
          erAff("calcifiedtorso")
          torsoCured()
          ataxia_boxEcho("they cured Torso Damage", "DodgerBlue")
      end)
      salvetimer = 3.5
  elseif haveAff("calcifiedtorso") and not haveAff("scalded") and torso >= 200 then
      tempTimer(4, function()
          if target ~= who or mending() then return end
          erAff("calcifiedtorso")
          torsoCured()
          ataxia_boxEcho("they cured ******* Lvl 2 Torso *****", "DodgerBlue")
      end)
      salvetimer = 3.5

  -- Normal torso break checks (lb.salve resets the counter itself). Not when 391 has just charged
  -- this row as epidermal or mending: one application, one cure. Titonus took off his anorexia so,
  -- with a trauma up, and applied again 2.55 s later (ours/2026-11-02_122916_Antoninus.log:3059).
  elseif torso >= 98 and not (salveShortV3 and salveChargedAtV3 and getEpoch() - salveChargedAtV3 < 0.1) then
      salvetimer = 3.5 * (target_salveSlow and target_salveSlow() or 1)
  end

  -- The Magi glaciate route's salve window (mage/004 noteTargetSalve, plan S review item 1): the balance this row
  -- holds, a restoration's (salvetimer) or, for any other salve, the ordinary one. A bluff row returned above, so it
  -- never re-stamps the window of the first application.
  if magi and magi.offense and magi.offense.noteTargetSalve then
    salveToken = magi.offense.noteTargetSalve(matches[2], salvetimer or nil)
  end

  -- Apply salve balance if any timer was set
  if salvetimer ~= false then
      target_salveBal(salvetimer)
      if target_restorationStarted then target_restorationStarted(nil, salvetimer - 0.3) end
  end

  -- Target still present
  targetIshere = true
end