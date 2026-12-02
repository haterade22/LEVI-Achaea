# Consequence ledger

Every design packet asks for this, and the review page holds it. One section per lever (each thing a
change could move).

## For each lever

| Order | Question |
|---|---|
| 1st | What changes directly, and by how much? |
| 2nd | Which systems react? Walk the checklist below. |
| 3rd | What do those reactions cause over a long fight or a whole run: a livelock, a stall, a resource that drains, an opponent who adapts, a user who turns the system off? |
| Evidence | File, line and quoted line for each behaviour, or UNVERIFIED. An outside model marks every claim about code it may not see UNVERIFIED, and Claude adds the line. |
| Sustain | What keeps the change alive: what arms it, what clears it, which game line confirms it, what happens when that line never comes. |
| Compensate | What must move with it so it does not break another lever. |
| Measure | The signal in a real log (or in the `why` decision log) that proves it works, and the value that means we overshot. |
| Undo | The setting, command or revert that takes it back. |

## Second-order checklist

The systems of this repo. Paths are below `src_new/scripts/levi_ataxia/levi/` unless they start
elsewhere. "Trap" names the words to grep in `.claude/AGENTS.md`. Cite the line you read, not this page.

- **Readers and writers.** Every place that reads or writes the changed value: `src_new/scripts`,
  `src_new/triggers`, `src_new/aliases`, `src_new/timers`, `src_new/keys`, and the inline scripts in each
  `_groups.yaml`. Which of them run? An inactive ancestor folder switches a file off. Trap: "Fix every
  consumer", "nil callee has four shapes".
- **The command queue.** Each attack sends `queue addclearfull`, which wipes the server queue. What does
  the change delete, and what deletes it? A `;` chain queues only its first command. Who else spends the
  same balance or equilibrium in that round? (`ataxia/ataxia/003_Queueing_Related.lua`,
  `kb/mechanics/balance-and-queueing.md`.) Trap: "must hold the dispatcher", "HOLD and a REPLAY".
- **Our own afflictions and curing.** The server cures; we steer it. Which curingset holds the priority,
  and does a class set differ from the default? (`ataxia/004_Aff_gains_losses.lua`,
  `ataxia/ataxia/002_Prio_Management.lua` with `ataxia_setAffPrio`, `.claude/projects/curing/README.md`.)
  A boon's permanent affliction counts for no class cure, tree or recovery wait (`ataxia_permanentAff`).
- **Target afflictions and locks.** The V3 tracker gives a probability, not a fact (`haveAffV3`,
  `getAffProbabilityV3` in `ataxia/affliction_tracking_core/007_Branching_State_Tracker.lua`; `tarAffed` in
  `ataxia/017_Affliction_Management.lua`). A changed threshold moves every class offence that reads it.
- **Class offences.** Which classes share the function, the table or the venom list? Each class has its
  own round (`levi_scripts/`, `ataxia/class_things/`) and its own page (`.claude/classes/<class>.md`). Does the
  change hold in PvP, in bashing and in the tower, or only in one of them?
- **The basher.** The round is built in `ataxiaBasher_assembleAttack` (`ataxia/basher/001_Bashing_Functions.lua`).
  Does the change move the battlerage it can afford, the danger level, the flee or the shield?
- **The Mnemosyne tower.** Explorer, swarm tactics, boons and affixes (`ataxia/mnemosyne/008` to `019`). Does
  an escape that waits still get its equilibrium? Does the one-retreat rule still hold?
  (`.claude/projects/mnemosyne/07-explorer.md`.)
- **Saved and session state.** `ataxia`, `ataxiaBasher` and `ataxiaNDB` go to disk
  (`ataxia/001_Save_Load_Settings.lua`); a session belief belongs on `ataxiaTemp`. What does an old save
  hold, and does a changed default reach it? What is the state after a package reload with no login? Trap:
  "one-shot migration", "login-only globals".
- **Events and game lines.** Which line confirms the action, which says it lapsed, which says it was
  refused? Each needs its own handler. Does the line wrap? Does another trigger use the same pattern? Is the
  event the exact one (`gmcp.Room.Info`, not `gmcp.Room`)? Trap: "outranks our bookkeeping", "prefix event".
- **Timing and artefacts.** Is the number BASE, ANOTHER PLAYER or OURS? Our equilibrium is the base times
  `ataxia_eqFactor` (`ataxia/misc_scripts/033_Artefacts.lua`). No fight code called it on 2026-12-02, only the
  `aconfig artefact` report, so a round does not apply it by itself. What does latency do to it?
- **The user's screen.** GUI windows, prompt tags, echoes (`ataxiaEcho`, ASCII only) and the decision log
  (`ataxia/misc_scripts/034_Decision_Log.lua`): does each new choice and each refusal give a reason?
- **Other players.** They get the change through SYSUPDATE with their own class, artefacts and settings.
  What does the default do for a player who has none of our artefacts?
- **The knowledge base and the simulator.** Some Lua files are inputs of generated pages:
  `tools/kb_rules.py --check` goes STALE when they change. Which `kb/`, `.claude/classes/` or
  `.claude/projects/` page states the old fact?
- **Failure.** What happens when the input is nil, late, zero or negative, or when the GMCP table is
  missing? What happens when we are stunned, blacked out, prone or dead in that moment? Trap: "Silent gates".
- **Cost.** Does it run on every prompt, on every game line or on every GMCP message? Does it send a
  command each time, and can two copies run at once?
