--[[mudlet
type: alias
name: Mnemosyne Boon Claim
hierarchy:
- Levi_Ataxia
- Ataxia
- Mnemosyne
attributes:
  isActive: 'yes'
  isFolder: 'no'
regex: ^(?i)boon claim (.+)$
command: ''
packageName: ''
]]--

-- The command goes out, and the claim counts when the game says so: M.onBoonClaim (mnemosyne/004) calls
-- this with the name of the boon then, and never for a refused claim (v4.7.595).
local function arm(name)
  local claimed = name:lower()
  -- Warmarch makes the paean refrain hit denizens (+100% psychic); flip bard bashing to paean.
  if claimed:find("warmarch") then bardWarmarch = true end
  -- White Heaven's Shattered Star buffs multislash (+3 strikes); flip blademaster bashing to multislash.
  if claimed:find("shattered star") then bmShatteredStar = true end
  -- Aspect of Kkractle makes ELEMENTAL SURGE an AoE fire nuke on all denizens; flip magi bashing to it.
  if claimed:find("kkractle") then magiKkractle = true end
  -- Hot Springs makes BLOODBOIL also heal 25% max hp + 5% willpower (30s cd); magi uses it as a heal.
  if claimed:find("hot springs") then magiHotSprings = true end
  -- Hammer and Anvil: attacks bypass denizen shields; basher skips razing and shield-swaps.
  if claimed:find("hammer and anvil") then mnemHammerAnvil = true; ataxiaBasher.shielded = false end
  -- Bladed Reflexes: 20% reduced damage while the Shindo augment (bodyaugment) is up; BM basher keeps it up via SHIN AUGMENT 1.
  if claimed:find("bladed reflexes") then bmBladedReflexes = true end
  -- Sleuth: FULLSENSE reveals all denizens in the ripple; swarm module recons each wave on GO.
  if claimed:find("sleuth") then mnemSleuth = true end
  -- Roll Hide: tumbling out of a room sheds all pursuers; swarm panic-abort (stage 2).
  -- Frontier pattern: a plain find("roll hide") would also match inside "Troll Hide".
  if claimed:find("%f[%a]roll hide") then mnemRollHide = true end
  -- Bloodscent: senses out every denizen (name/#id/room) on entering a ripple; the
  -- sense-line trigger (028) parses it into the swarm module's recon.
  if claimed:find("bloodscent") then mnemBloodscent = true end
  -- Kai Unleashed: kai choking a denizen bursts magic damage on ALL denizens in the
  -- room (30s cooldown); the Shikudo basher fires KAI CHOKE in Rain form at 2+ mobs.
  if claimed:find("kai unleashed") then mnemKaiUnleashed = true end
  -- Senseless Flurry: balance recovers 30% faster while the numbness defence is up;
  -- the Shikudo basher keeps NUMB up in Rain form (eq rider, choke outranks it).
  if claimed:find("senseless flurry") then mnemSenselessFlurry = true end
  -- Spirit Rend: KAI ENFEEBLE costs no kai, may target denizens, and HALVES their current
  -- health once every 60s; the Shikudo basher fires it in Rain form above 50% target health.
  if claimed:find("spirit rend") then mnemSpiritRend = true end
  -- Obligate Carnivore: corpses become food, so they outrank the horn's six charges.
  if claimed:find("obligate carnivore") then mnemObligateCarnivore = true end
  -- Deadly Flourish: BLADE FLOURISH may target a denizen and deals cutting damage to every denizen
  -- in the room, once every 15s; the Bard basher spends a balance on it whenever the clock is up.
  if claimed:find("deadly flourish") then mnemDeadlyFlourish = true end
  -- Death Stare: CONSIDER costs 3s of eq and instantly kills a non-boss denizen, once per ripple;
  -- the basher prepends it at 2+ denizens, or on a lone target late in the ripple.
  if claimed:find("death stare") then mnemDeathStare = true end
  -- Searing Light: conjuring a lightwall deals fire to every denizen in the room; the Serpent basher
  -- conjures one first in the round at 2+ denizens, once per room.
  if claimed:find("searing light") then mnemSearingLight = true end
  -- Serpent's Maw / Toxicologist: venoms hit denizens (unblockable +50% / relapse), so the Serpent
  -- bashes with `secrete camus;bite <target>` instead of garrote (v4.7.381, user-directed).
  if claimed:find("serpent's maw", 1, true) then mnemSerpentsMaw = true end
  if claimed:find("toxicologist", 1, true) then mnemToxicologist = true end
  -- Assassin's Blade: a backstab from hiding is instant, so the Serpent opens with BACKSTAB whenever
  -- the `hiding` defence is up (v4.7.393, user-directed; Darkwalker hides us on every kill).
  if claimed:find("assassin's blade", 1, true) then mnemAssassinsBlade = true end
  -- Thrice Cursed: swiftcurses build jinx charges, so the Shaman basher jinxes whenever one is banked
  -- and swiftcurses otherwise (v4.7.386, user-directed).
  if claimed:find("thrice cursed", 1, true) then mnemThriceCursed = true end
  -- Healing Metabolism: satiation is worth 50% on every health elixir, so it becomes upkeep
  -- rather than a hunger floor -- off a corpse when Obligate Carnivore is also held, off the horn
  -- of plenty otherwise (v4.7.303), whenever hunger reads below "utterly satiated".
  if claimed:find("healing metabolism") then mnemHealingMetabolism = true end
  -- Berserker's Edge: 1% damage per point of battlerage held, capped at 100 -- so hold rage
  -- rather than spend it. Pins ataxiaBasher.rageFloor at 100 (basher/001).
  if claimed:find("berserker's edge") then
    mnemBerserkersEdge = true
    if ataxiaBasher_berserkersEdgeApply then ataxiaBasher_berserkersEdgeApply() end
  end
  -- Panoply: WEAVE FLURRY scales with strikes landed (60-200% per attack); the Psion
  -- basher swaps its deathblow bash to flurry while it's up.
  if claimed:find("panoply") then psionPanoply = true end
  -- Bloodletter's Fury: while the RUPTURESIGHT defence stands, weaving attacks on denizens are
  -- unblockable, hit 50% harder and give balance back 20% faster -- so the basher keeps it up.
  if claimed:find("bloodletter") then psionBloodletter = true end
  -- Razor Clarity: +50% damage and +2% crit while the emulation CLARITY defence stands; same
  -- deal, an equilibrium rider that keeps a defence worth half again the round's damage.
  if claimed:find("razor clarity") then psionRazorClarity = true end
  -- Mindbreak: PSI SHATTER deals 500% more. No rotation change -- shatter fires once per full
  -- transcendence, free, and only then (v4.7.356) -- the flag is for the boon advisor.
  if claimed:find("mindbreak") then psionMindbreak = true end
  -- Psiwave: PSI RADIATE hits every denizen in the room with magic damage -- the full-transcendence
  -- action becomes radiate instead of shatter (user: "use this instead of shatter").
  if claimed:find("psiwave") then psionPsiwave = true end
  -- Earthquake: ENACT UPHEAVAL hits every denizen with blunt damage when it summons rubble -- the
  -- Psion round adds it on idle equilibrium in a crowd, above half health (v4.7.357).
  if claimed:find("earthquake") then psionEarthquake = true end
  -- Prophet of Creation: PSI FORESIGHT works against denizens and makes the next attack against us
  -- miss (v4.7.358).
  if claimed:find("prophet of creation") then psionProphet = true end
  -- Roth (combo: Razor Clarity + Bloodletter's Fury): ENACT WRATH on a 30s cooldown below 75% health
  -- (v4.7.360). The whole name, anchored -- "roth" is a substring of other words.
  if claimed:match("^%s*roth%s*$") then psionRoth = true end
  -- Might of Sycaerunax: draconic BLAST +25% damage and the breath weapon PERSISTS;
  -- the dragon basher drops the re-summon from its blast weave while it's up.
  if claimed:find("sycaerunax") then dragonMightSycaerunax = true end
  -- Draconic Rampage: TRAMPLE deals a large room-wide cutting nuke on a 40s proc;
  -- the dragon basher spends the balance swing on it at 2+ denizens, off cooldown.
  if claimed:find("%f[%a]rampage") then dragonRampage = true end
  -- Draconic Sweep: TAILSWEEP deals a large room-wide blunt nuke on a 30s proc; same
  -- basher rule as Rampage (2+ denizens, off cooldown, tailsweep first when both are ready).
  if claimed:find("draconic sweep") then dragonSweep = true end
  -- Organ Piercer: REND has a 3% chance of a large unblockable vitals strike; the dragon
  -- basher swings rend in place of gut while it is claimed (v4.7.438).
  if claimed:find("organ piercer") then dragonOrganPiercer = true end
  -- Spark Extant: incantation hits every enemy denizen in the room for 33% less willpower; the
  -- dragon basher casts it first at 2+ denizens (v4.7.440).
  if claimed:find("spark extant") then dragonSparkExtant = true end
  -- Krenindalan Storm: BREATHSTORM ticks deal unblockable damage to every denizen in the room while
  -- we stay; the dragon basher casts it once in each room (v4.7.442).
  if claimed:find("krenindalan") then dragonKrenindalan = true end
  -- Terror of the Skies (dragon): non-boss denizens cannot track or chase us, so ANY move sheds the
  -- swarm -- the swarm tactics treat it like Roll Hide, with a plain step (v4.7.447).
  if claimed:find("terror of the skies") then mnemTerrorSkies = true end
  -- Flashforward: +20% damage while the chrono blur defence is up; the Depthswalker
  -- basher keeps CHRONO BLUR up (eq rider, age-capped) while it's claimed.
  if claimed:find("flashforward") then dwFlashforward = true end
  -- Army of the Dead: SUMMON HANDS OF THE GRAVE also damages every denizen in the room;
  -- the Infernal basher casts it at 2+ denizens.
  if claimed:find("army of the dead") then infArmyOfDead = true end
  -- Graveborn (the combo of Army of the Dead + Maliceborn + Necrotic Aura): while we STAND in
  -- gravehands our attacks make them ravage the room every 15s. That turns the summon from a
  -- one-off nuke into a per-room engine, so the basher stops holding it back for a crowd.
  if claimed:find("graveborn") then mnemGraveborn = true end
  -- Daemon Jaws: hyena maul cooldown -66%; shrinks the maul safety timer to match.
  if claimed:find("daemon jaws") then infDaemonJaws = true end
  -- Indiscriminate: ARC works on denizens; the Infernal basher swings the room-wide arc
  -- instead of its single-target attack at 2+ denizens.
  if claimed:find("indiscriminate") then infIndiscriminate = true end
  -- Necrotic Aura: attacks inhibit denizen healing while the DEATHAURA defence is up;
  -- the Infernal basher keeps that defence raised.
  if claimed:find("necrotic aura") then infNecroticAura = true end
  -- Fury of Ages: FURY becomes near-permanent (+8 str, +20% balance) at the cost of
  -- quadrupled endurance; the basher holds it on while EP allows.
  if claimed:find("fury of ages") then infFuryOfAges = true end
  -- Winter's Heart: DEEPFREEZE works on denizens and hits the whole room with cold;
  -- cast at 2+ denizens (an eq cast: on balance-attack classes the swing waits for it, v4.7.553).
  if claimed:find("winter's heart") or claimed:find("winters heart") then mnemWintersHeart = true end
  -- Resourceful: -10% endurance/willpower costs, and each denizen kill restores 10% of the
  -- class resource (life essence for Infernal) -- which makes Tyranny effectively free, so
  -- the basher summons gravehands in every room with a denizen.
  if claimed:find("resourceful") then mnemResourceful = true end
  -- Falconer's Tactics: falcon rake cooldown -66% (Runewarden twin of Daemon Jaws).
  if claimed:find("falconer") then mnemFalconersTactics = true end
  -- Homebound: returning to your raido cures + full-heals; the explorer sketches raido in
  -- the holding room before descending.
  if claimed:find("homebound") then mnemHomebound = true end
  -- Hammer and NAIL (not Anvil): with a sowulu rune down, attacks splash to a second
  -- denizen; the Runewarden basher sketches sowulu at 2+ denizens.
  if claimed:find("hammer and nail") then mnemHammerAndNail = true end
  if claimed:find("rage%-fuelled") then mnemRageFuelled = true end
  if claimed:find("thunderclap") then mnemThunderclap = true end
  if claimed:find("stormcleaver") then mnemStormcleaver = true end
  if claimed:find("timequake") then dwTimequake = true end
  if claimed:find("herald of infirmity") then dwHeraldInfirmity = true end
  if claimed:find("tough crowd") then mnemToughCrowd = true end
  if claimed:find("elusive foolery") then mnemElusiveFoolery = true end
  if claimed:find("apostatic") then mnemApostatic = true end
  if claimed:find("truthseeker") then
    mnemTruthseeker = true
    if ataxia and ataxia.afflictions then ataxia.afflictions.unknown = nil end
  end
  if claimed:find("divine thunder") then mnemDivineThunder = true end
  -- Midnight Snow's Icy Heart: the cold twin of Divine Thunder (blizzard instead of
  -- thunderstorm, same 30 shin / 4s eq / room). Matched on "icy heart" so the possessive
  -- apostrophe in "Midnight Snow's" cannot break it -- the same reason the Winter's Heart
  -- check above accepts both spellings.
  if claimed:find("icy heart") then mnemIcyHeart = true end
  -- Songstep (legendary): the three Bladedance dances gain bonuses. See trigger 057 --
  -- a dance costs BALANCE and they are mutually exclusive, so it is a state we switch,
  -- not a rider we re-assert.
  if claimed:find("songstep") then mnemSongstep = true end
  -- Tantrum: "your first battlerage ability per ripple costs no rage" -- Rage-Fuelled's twin,
  -- banking the same ataxiaTemp.brFreeCharge on a per-RIPPLE trigger instead of per-kill.
  -- tantrumArm is guarded on the ripple number, so claiming mid-ripple cannot hand out a
  -- second free battlerage in a ripple whose first was already spent.
  if claimed:find("tantrum") then
    mnemTantrum = true
    if ataxia and ataxia.mnemosyne and ataxia.mnemosyne.tantrumArm then ataxia.mnemosyne.tantrumArm() end
  end
  -- Borrowed Power: plane-razing crits without a paragon, and explicitly NON-STACKING -- so the
  -- crit-tier paragon becomes dead weight. Swap it for the willpower/shifting one. Done HERE as
  -- well as from the BOONS row because claiming happens at the boon screen: out of combat, with
  -- the explorer paused, which is when prying armour apart is safe.
  if claimed:find("borrowed power") then
    mnemBorrowedPower = true
    if ataxia and ataxia.armour and ataxia.armour.borrowedPower then ataxia.armour.borrowedPower(true) end
  end
end

send("boon claim " .. ataxia.mnemosyne.claimText(matches[2]))
ataxia.mnemosyne.onBoonClaim(matches[2], arm)
