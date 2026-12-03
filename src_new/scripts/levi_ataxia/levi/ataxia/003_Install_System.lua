--[[mudlet
type: script
name: Install System
hierarchy:
- Levi_Ataxia
- LEVI
- Ataxia
- Ataxia
- System-related
attributes:
  isActive: 'yes'
  isFolder: 'no'
packageName: ''
]]--

function ataxia_installSystem()
	send("config prompt all")
  send("config screenwidth 0")
	send("curing on")
	send("curing afflictions on")
	send("curing defences on")
	send("config advancedcuring on")
  send("config showqueuealerts on")
  send("config wrapwidth 0")
	send("curing batch on")
	send("curing priority health")
	send("curing reporting on")
	send("curing siphealth 80")
	send("curing sipmana 80")
	send("curing mosshealth 70")
	send("curing mossmana 70")
	send("curing clotat 30")
	send("config ragemsg off")
  send("curing fallback on")
  send("config commandseparator ;")
  send("config usequeueing yes")

	ataxia_defaultSettings()

	-- Show precache config so user can set herb/mineral outrift amounts
	ataxiaEcho("Configure your herb and mineral precaching below. Use (+) and (-) to adjust:")
	ataxia_precacheShow()

	-- Prompt user about parry modes
	cecho("\n")
	ataxiaEcho("Set your parry mode with: <green>parryy <mode>")
	cecho("\n  <white>AUTO       <green>Class-aware auto parry (adapts to enemy attack patterns)")
	cecho("\n  <white>STAND      <green>Focus on parrying what will get/keep you standing")
	cecho("\n  <white>DEFEND     <green>Focus on parrying what's closest to breaking, with weights")
	cecho("\n  <white>MANUAL     <green>Manually set your parrying")
	cecho("\n  <white>RANDOMARM  <green>Parries a random arm (2.5s cooldown between swaps)")
	cecho("\n  <white>RANDOMLEG  <green>Parries a random leg (2.5s cooldown between swaps)")
	cecho("\n  <DimGrey>  e.g.: parryy auto\n")

	-- Prompt user to create a defence profile
	cecho("\n")
	ataxiaEcho("Set up a defence profile to manage your defences:")
	cecho("\n  <NavajoWhite>1. Create a profile:    <green>aconfig profile create <name>")
	cecho("\n  <NavajoWhite>2. Switch to it:        <green>defswitch <name>")
	cecho("\n  <NavajoWhite>3. Add defences:        <green>defs valid <DimGrey>-- shows clickable [D]efup/[K]eepup toggles")
	cecho("\n  <NavajoWhite>4. View your profile:   <green>ashow defup")
	cecho("\n  <DimGrey>  e.g.: aconfig profile create pvp\n")

	-- Run catalog scan to detect artefacts and talismans
	cecho("\n")
	ataxiaEcho("Scanning artefacts, talismans, and special items to understand what you own...")
	cecho("\n  <DimGrey>This helps the system know your artefact powers, talisman effects, and promo items.")
	cecho("\n  <DimGrey>Results saved automatically. View anytime with: <green>catalog show\n")
	tempTimer(2, function()
		if itemCatalog and itemCatalog.startScan then
			itemCatalog.startScan()
		else
			expandAlias("catalog scan")
		end
	end)

	-- Auto-detect earrings
	cecho("\n")
	ataxiaEcho("Detecting earring locations for instant travel...")
	cecho("\n  <DimGrey>Earrings let the system warp you to specific locations instantly.")
	cecho("\n  <DimGrey>Results saved automatically. View with: <green>levi setup earrings\n")
	tempTimer(4, function()
		if leviSetup and leviSetup.earringAutoStart then
			leviSetup.earringAutoStart()
		else
			expandAlias("levi setup earrings auto")
		end
	end)

	-- The walkthrough (misc_scripts/037_Tutorial): offered when the two scans above are done.
	if ataxiaTutorial and ataxiaTutorial.installed then ataxiaTutorial.installed() end
end

function ataxia_updateApplied(_, name)
	if ataxia.updater.isOurs(name) then -- misc_scripts/021_Auto_Update
		ataxiaEcho("System package v" .. (ataxiaVersion or "?") .. " has been successfully installed.")
		-- installPackage / self-update fire sysInstallPackage but NOT sysLoadEvent,
		-- and ataxia_loadSettings (the only thing that assigns ataxiaNDB, basher,
		-- paths, etc.) is registered only on sysLoadEvent. Without this, everything
		-- stays nil until the next reconnect -- e.g. qwp reporting the name database
		-- as not loaded right after installing/updating. Load now if not already done.
		if ataxia and not ataxia.loaded and ataxia_loadSettings then
			ataxia_loadSettings()
		end
		checkedMissingVariables = false
		ataxiaCheckForMissing()
		system_packageName = name
		
		if ataxia_changeLog then ataxia_changeLog() end
	end
end
registerAnonymousEventHandler("sysInstallPackage", "ataxia_updateApplied")

