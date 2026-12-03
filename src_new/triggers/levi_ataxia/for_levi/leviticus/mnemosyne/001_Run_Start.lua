--[[mudlet
type: trigger
name: Mnemosyne Run Start
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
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
- pattern: ^You begin to wade out into the depths of the Mnemosyne
  type: 1
]]--

if ataxiaGoWade_onWadeStart then ataxiaGoWade_onWadeStart() end  -- gowade (019)
if ataxiaWades then ataxiaWades.onStart(ataxia.mnemosyne.run and ataxia.mnemosyne.run.paused) end  -- the wade log (020), before onRunStart clears the pause flag
ataxia.mnemosyne.onRunStart()
-- EVERY generically-latched boon goes too (v4.7.351, deep review). The confirmed run END has
-- always cleared the whole registry (M.clearBoonFlags); run START cleared only the hand-written
-- list below, which is missing 13 of the table's 20. A run that ended without its confirmation
-- line -- a disconnect, a crash -- left those boons live into normal bashing until a reimport.
if ataxia.mnemosyne.clearBoonFlags then ataxia.mnemosyne.clearBoonFlags() end
bardWarmarch = false  -- boons reset each run
bmShatteredStar = false  -- boons reset each run
magiKkractle = false  -- boons reset each run
magiHotSprings = false  -- boons reset each run
mnemHammerAnvil = false  -- boons reset each run
bmBladedReflexes = false  -- boons reset each run
mnemSleuth = false  -- boons reset each run
mnemRollHide = false  -- boons reset each run
mnemBloodscent = false  -- boons reset each run
mnemKaiUnleashed = false  -- boons reset each run
mnemDeadBreath = false    -- ...including Dead Breath (v4.7.337)
mnemDeathtempest = false  -- ...and Deathtempest (v4.7.338)
mnemSenselessFlurry = false  -- boons reset each run
mnemSpiritRend = false  -- boons reset each run
mnemObligateCarnivore = false  -- boons reset each run
mnemDeadlyFlourish = false  -- boons reset each run
mnemDeathStare = false  -- boons reset each run
mnemSearingLight = false  -- boons reset each run
mnemSerpentsMaw = false  -- boons reset each run
mnemToxicologist = false  -- boons reset each run
mnemAssassinsBlade = false  -- boons reset each run
mnemThriceCursed = false  -- boons reset each run
mnemHealingMetabolism = false  -- boons reset each run
mnemBerserkersEdge = false  -- boons reset each run
-- Defensive: a run that ended WITHOUT a confirmed run-end (a crash, a relog) would leave
-- the rage floor pinned from the last dive. A fresh wade is always the right moment to
-- put it back, whether or not the boon's own confirmed-end revert already ran.
if ataxiaBasher_berserkersEdgeRevert then ataxiaBasher_berserkersEdgeRevert() end
psionPanoply = false  -- boons reset each run
psionBloodletter = false  -- boons reset each run
psionRazorClarity = false  -- boons reset each run
psionMindbreak = false  -- boons reset each run
psionPsiwave = false  -- boons reset each run
psionEarthquake = false  -- boons reset each run
psionProphet = false  -- boons reset each run
psionRoth = false  -- boons reset each run
dragonMightSycaerunax = false  -- boons reset each run
dragonRampage = false  -- boons reset each run
dragonSweep = false  -- boons reset each run
dragonOrganPiercer = false  -- boons reset each run
dragonSparkExtant = false  -- boons reset each run
dragonKrenindalan = false  -- boons reset each run
mnemTerrorSkies = false  -- boons reset each run
dwFlashforward = false  -- boons reset each run
infArmyOfDead = false  -- boons reset each run
mnemGraveborn = false  -- boons reset each run
infDaemonJaws = false  -- boons reset each run
infIndiscriminate = false  -- boons reset each run
infNecroticAura = false  -- boons reset each run
infFuryOfAges = false  -- boons reset each run
mnemWintersHeart = false  -- boons reset each run
mnemResourceful = false  -- boons reset each run
mnemFalconersTactics = false  -- boons reset each run
mnemHomebound = false  -- boons reset each run
mnemHammerAndNail = false  -- boons reset each run
mnemHaemophiliac = false  -- affixes reset each run (re-latches from the next WADE STATUS row)
mnemLastWord = false  -- affixes reset each run (re-latches from the next WADE STATUS row)
-- The affix registry's run set (017, v4.7.511): re-read from the next WADE STATUS.
if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.affixReset then ataxia.mnemosyne.affixReset() end
mnemBravado = false  -- affixes reset each run (re-latches from the next WADE STATUS row)
mnemRimewrought = false -- ...and so does Rimewrought (v4.7.333: tattoos work again)
mnemFamine = false   -- ...and Famine (v4.7.333: hunger goes back to its own slow clock)
mnemDeluge = false  -- affixes reset each run (re-latches from the next WADE STATUS row)
mnemRageFuelled = false -- boons reset each run (re-latches from the BOONS row / claim)
mnemThunderclap = false -- boons reset each run (re-latches from the BOONS row / claim)
mnemStormcleaver = false
mnemTruthseeker = false
mnemToughCrowd, mnemElusiveFoolery, mnemApostatic = false, false, false
mnemDivineThunder = false -- boons reset each run (re-latches from the BOONS row / claim)
mnemIcyHeart = false -- boons reset each run (re-latches from the BOONS row / claim)
mnemSongstep = false -- boons reset each run (re-latches from the BOONS row / claim)
mnemTantrum = false -- boons reset each run (re-latches from the BOONS row / claim)
mnemBorrowedPower = false -- boons reset each run (re-latches from the BOONS row / claim)
if ataxiaTemp then ataxiaTemp.mnemNulled = nil end -- damage-suppression affixes re-latch per ripple
if ataxiaTemp then ataxiaTemp.mnemBoonsRelatched = nil end -- re-latch boons this run
if ataxiaTemp then ataxiaTemp.brFreeCharge = nil end
if ataxiaTemp then ataxiaTemp.tantrumRipple = nil end -- Tantrum re-banks on the first ripple

-- The wade lifecycle is the AUTHORITY on being in the tower -- this line and the confirmed
-- run-end bracket it exactly. Do not infer it from gmcp: the boon "Creville's Legacy" (attack
-- 20% faster, INCURABLE dementia, echoes 3x) fakes gmcp.Room.Info wholesale, so the area/num/
-- exits can all name a real place while we are still inside. Set unconditionally (independent
-- of telemetry), mirroring the boon flags above. SURVEY (351/352) re-syncs on demand.
if ataxiaBasher_mnemHere then ataxiaBasher_mnemHere("wade started") end
