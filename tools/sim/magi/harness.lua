--- harness.lua -- runs a REAL Magi offense file (mage/004_Magi_Offense.lua, or another branch's copy) as a picker.
-- tools/sim/magi/magi_sim.py loads, in one Lua 5.1 runtime per picker (lupa): src_new/tests/mock_mudlet.lua,
-- mage/001_Resonance.lua, the 004 file, then this file. Each round the simulator calls SIM.pick(snap): it writes the
-- state the offense reads and calls magi.offense.selectSpell(), the function the `xx`/`vv`/`cc`/`ww` dispatch sends.
--
-- What 004 reads, and where this harness puts it (each line names the 004 reader):
--   magi.resonance.{air,fire,water,earth}         pickSpell :515, waterRoutePick :983
--   magi.offense.state.{mode,burns,conflagrated,scalded,calcifiedTorso,shalestorm,scintillaSpark}   :516-:547
--   getAffProbabilityV3(aff)  -> magi.offense.getAffProb :173
--   haveAff(aff)              -> magi.offense.hasAff :168, targetShielded :184
--   getStateProbabilityV3(l)  -> focusLockProb :919
--   targetHealth, ataxiaTemp.lastAssessAt          getTargetHP :360
--   ataxiaTemp.lastAssess/lastAssessAt/lastAssessWho  routeTargetHP :950 (the water route)
--   getEpoch()                                     the clock of both
-- The simulator's tracking is perfect: a probability is 0 or 1 (what the victim really has).

SIM = SIM or {}
SIM.now = 0
SIM.affs = {}
SIM.TARGET = "Victim"

getEpoch = function() return SIM.now end
haveAff = function(aff) return (SIM.affs[aff] or 0) >= 0.5 end
getAffProbabilityV3 = function(aff) return SIM.affs[aff] or 0 end
getStateProbabilityV3 = function(list)
  local p = 1
  for _, aff in ipairs(list) do p = p * (SIM.affs[aff] or 0) end
  return p
end
-- 004's trackers, which selectSpell's branches never call; harmless stand-ins.
tarAffed = function(aff) SIM.affs[aff] = 1 end
erAff = function(aff) SIM.affs[aff] = nil end
ataxia_isCalledAff = nil
ataxiaWhy = nil            -- the decision log stays off: wGo returns the spell unchanged (004 :122)
-- The water route echoes each round (selectWaterRouteSpell :1103); the mock would keep every line.
cecho = function() end
echo = function() end
send = function() end

-- A fresh fight: 004's own reset (:394), then the mode.
function SIM.start(mode)
  target = SIM.TARGET
  ataxia = ataxia or {}
  ataxia.settings = ataxia.settings or {}
  ataxia.afflictions = {}
  ataxiaTemp = {}
  tAffs = {}
  magi.offense.reset()
  magi.offense.state.mode = mode
  magi.offense.state.routeRefulminated = nil
  magi.offense.state.routeEarthNoted = nil
end

-- The live trigger files of the picker's own tree (general/021, 025, 026, enamation/004), loaded by the simulator
-- (magi_sim.TRIGGERS). Each runs as Mudlet runs it: `matches` and `line` set, `target` our target. They call 004's
-- hooks (noteBurnCure, noteCalcify, setScalded ...) only where that tree's code calls them, and write their stamps
-- (routeRefulminated, calcifyAt, burnsOverLimbs, ...) into magi.offense.state, which SIM.sync does not overwrite.
SIM.triggers = {}
-- Mudlet and core calls the trigger bodies make; stand-ins where the mock and 004 have none (no display, no V3).
ataxia_tarAffTimed = ataxia_tarAffTimed or function() end
selectCurrentLine = selectCurrentLine or function() end
fg = fg or function() end
bg = bg or function() end
tempLineTrigger = function() return 0 end   -- 004_Earth_Emanation reads a wrapped row; we pass the whole line

function SIM.loadTrigger(path)
  local f = assert(loadfile(path))
  SIM.triggers[#SIM.triggers + 1] = f
  return #SIM.triggers
end

-- One game line: the state as the engine holds it just before the line, then the trigger body.
function SIM.hear(snap, idx, text, cap)
  SIM.sync(snap)
  matches = { text, cap }
  multimatches = nil
  line = text
  SIM.triggers[idx]()
end

-- snap: a Lua table built by the simulator. Writes the state the offense reads.
function SIM.sync(snap)
  SIM.now = snap.now
  SIM.affs = snap.affs
  local r = magi.resonance
  r.air, r.fire, r.water, r.earth = snap.air, snap.fire, snap.water, snap.earth
  local st = magi.offense.state
  st.burns = snap.burns
  st.conflagrated = snap.conflagrated
  st.scalded = snap.scalded
  st.calcifiedTorso = snap.calcifiedTorso
  st.shalestorm = snap.shalestorm
  st.scintillaSpark = snap.spark
  -- Health: our ASSESS after each round (every round ends in `assess <target>`, 004 :1146), so the reading is about
  -- one round old (snap.hpAt), or none at all (S9).
  if snap.hpKnown then
    targetHealth = snap.hp
    ataxiaTemp.lastAssessAt = snap.hpAt
    ataxiaTemp.lastAssess = snap.hp
    ataxiaTemp.lastAssessWho = SIM.TARGET
  else
    targetHealth = nil
    php = nil
    ataxiaTemp.lastAssessAt = nil
    ataxiaTemp.lastAssess = nil
    ataxiaTemp.lastAssessWho = nil
  end
end

-- Returns the command the offense would send.
function SIM.pick(snap)
  SIM.sync(snap)
  local spell = magi.offense.selectSpell()
  return spell or "cast stormhammer at " .. SIM.TARGET
end
