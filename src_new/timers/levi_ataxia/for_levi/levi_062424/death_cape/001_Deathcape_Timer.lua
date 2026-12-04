--[[mudlet
type: timer
name: Deathcape Timer
hierarchy:
- Levi_Ataxia
- For Levi
- Levi_062424
- leviticus
- Levi Ataxia
- ZulahGUI - Saonji Edit
- zGUI Redux
- Death Cape
attributes:
  isActive: 'no'
  isFolder: 'no'
  isTempTimer: 'no'
  isOffsetTimer: 'no'
time: '00:00:01.000'
command: ''
packageName: ''
]]--

-- One tick a second while the cape has time left (zgui.renewCape enables it, zgui.clearCape disables it).
-- The time comes from the owner, ataxiaCape (mnemosyne/021): getEpoch since the last kill, not a count of ticks.
if zgui and zgui.showCape then zgui.showCape() end
