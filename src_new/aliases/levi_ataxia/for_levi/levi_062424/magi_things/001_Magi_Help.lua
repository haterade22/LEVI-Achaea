--[[mudlet
type: alias
name: Magi Help
hierarchy:
- Levi_Ataxia
- Ataxia
- Config
- Magi
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^magi help$
command: ''
packageName: ''
]]--

ataxiaEcho("Aliases for magi specific things.")
cecho("\n<green> VIBE <white>(vibration) <DimGrey>toggle usage of <x> vibe.")
cecho("\n<green> EVIBE <DimGrey>embeds wanted vibrations.")
echo("\n")
ataxiaEcho("Aliases for stormhammering.")
cecho("\n<green> SHRT <DimGrey>Stormhammers target + 2 others of the same city.")
cecho("\n<green> SHRE <DimGrey>Stormhammers target + 2 others on your enemy list.")
echo("\n")
ataxiaEcho("The water route (Tabethys's rotation).")
cecho("\n<green> WW <DimGrey>Magma, dehydrate x2, fulminate, the mudslide bonk; then emanate water, freeze until frozen, glaciate.")
cecho("\n<green> MM WATERROUTE <white>(or MM ROUTE) <DimGrey>sets that mode without attacking. MM shows its step and the lock.")
cecho("\n<green> MM GLACIATE <white>N | OFF <DimGrey>glaciate a frozen target at N% health or less (default 100: always).")
cecho("\n<DimGrey>   OFF lays hypothermia first.")
cecho("\n<green> MM OVERLOAD <white>[ON | OFF] <DimGrey>one spare vibration gives the missing piece of the focus lock.")
cecho("\n<DimGrey>   Off by default: you must have learned OVERLOAD (Crystalism).")
cecho("\n<green> MM ECHO <white>[ON | OFF] <DimGrey>one line per cast (You: Dehydrate), one per resonance that lands")
cecho("\n<DimGrey>   (Fire: Scalded), and the stage word on the prompt (Target: Burns 2 [burn 2/5]).")
echo("\n")
ataxiaEcho("Note: lowercase for aliases.")
