--[[mudlet
type: trigger
name: Close Capturing
hierarchy:
- Levi_Ataxia
- For Levi
- leviticus
- Ataxia
- Ataxia NDB
- Additional Information NDB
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
- pattern: ''
  type: 7
]]--

-- Write only for the person the NDB asked about. With no person (the 3 s timer of 006 cleared it)
-- or no record, skip the writes; the clean-up below still runs and switches the group off.
local _p = ataxiaNDB._honoursPerson and ataxiaNDB.players[ataxiaNDB._honoursPerson]
if _p then
  if ataxiaNDB._honoursPerson and ataxiaNDB.players[ataxiaNDB._honoursPerson] and ataxiaNDB.players[ataxiaNDB._honoursPerson].city ~= getNDBCity then
    ataxiaNDB.players[ataxiaNDB._honoursPerson].city = getNDBCity
    cecho("\n<green>Updated city for "..ataxiaNDB._honoursPerson..".")
  end

  if ataxiaNDB._mark then
    if not ataxiaNDB_isMark(ataxiaNDB._honoursPerson) then
      cecho("\n<red>Updated as being mark: "..ataxiaNDB._mark..".")
      ataxiaNDB.players[ataxiaNDB._honoursPerson].mark = ataxiaNDB._mark
    end
  else
    if ataxiaNDB_isMark(ataxiaNDB._honoursPerson) then
      cecho("\n<red>This person is no longer in the mark.")
      ataxiaNDB.players[ataxiaNDB._honoursPerson].mark = nil
    end
  end

  if ataxiaNDB._dauntless then
    if not ataxiaNDB.players[ataxiaNDB._honoursPerson].dauntless then
      cecho("\n<cyan>Updated as being Dauntless.")
      ataxiaNDB.players[ataxiaNDB._honoursPerson].dauntless = true
    end
  else
    if ataxiaNDB.players[ataxiaNDB._honoursPerson].dauntless then
      cecho("\n<cyan>This person is no longer Dauntless.")
      ataxiaNDB.players[ataxiaNDB._honoursPerson].dauntless = nil
    end
  end

  if (ataxiaNDB._armyRank or 0) > 0 then
    if ataxiaNDB_armyRank(ataxiaNDB._honoursPerson) < ataxiaNDB._armyRank then
      cecho("\n<yellow>Updated army rank to Rank "..ataxiaNDB._armyRank..".")
      ataxiaNDB.players[ataxiaNDB._honoursPerson].armyRank = ataxiaNDB._armyRank

      if ataxiaNDB._armyRank >= 3 then
        cecho("<red> - This person is attackable for sanctions.")
      end
    end
  else
    if ataxiaNDB_armyRank(ataxiaNDB._honoursPerson) > 0 then
      cecho("\n<yellow>This person is no longer in the army.")
      ataxiaNDB.players[ataxiaNDB._honoursPerson].armyRank = nil
    end
  end


  -- The lines HONOURS shows since 2026-12-11 (007-010). A field the person no longer has is
  -- removed, as for the mark and Dauntless above.
  do
    if ataxiaNDB._class and _p.class ~= ataxiaNDB._class then
      cecho("\n<green>Updated class to " .. ataxiaNDB._class .. " (was " .. tostring(_p.class) .. ").")
      _p.class = ataxiaNDB._class
    end
    _p.element = ataxiaNDB._element
    _p.elementRank = ataxiaNDB._elementRank
    if ataxiaNDB._enemyOf and _p.enemyOf ~= ataxiaNDB._enemyOf then
      cecho("\n<red>Enemy of your " .. ataxiaNDB._enemyOf .. ".")
    end
    _p.enemyOf = ataxiaNDB._enemyOf
    _p.moghedu = ataxiaNDB._moghedu or nil
  end
end

ataxiaNDB._class = nil
ataxiaNDB._element = nil
ataxiaNDB._elementRank = nil
ataxiaNDB._enemyOf = nil
ataxiaNDB._moghedu = nil
ataxiaNDB._armyRank = nil
ataxiaNDB._mark = nil
ataxiaNDB._dauntless = nil
getNDBCity = nil
ataxiaNDB._honoursPerson = nil
disableTrigger("Get Player Information")
disableTrigger("Additional Information NDB")

-- Advance refresh queue if one is active
if ataxiaNDB_onHonoursCaptureComplete then
	ataxiaNDB_onHonoursCaptureComplete()
end
