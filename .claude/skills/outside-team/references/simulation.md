# Simulate before you build

A design that rests on numbers (weights, thresholds, rates, caps, timings) is run in a script before
any production code is written. The script is cheap to change; the product is not.

## Look first: this repo has simulators

| Question | Tool |
|---|---|
| A Serpent attack against a victim, over many seeds; a fork from a real log row | `tools/theorycraft.py` (engine `tools/sim/fight.lua`, rules `kb/sim/rules.json`) |
| What a victim could see and do in a filed log, and whether a lock label held | `tools/kb_replay.py` |
| A logged board run 20 s forward | `tools/kb_sim.py` (engine `tools/sim/forward.lua`) |
| A Magi PvP route against a victim, row by row: the real `004_Magi_Offense.lua` and its triggers per picker (`tools/test_magi_sim.py` tests it) | `tools/sim/magi/magi_sim.py` (`--help`; e.g. `--preset all --efreeti-rows 6 --sustain-rows 0.6 --set eq_factor=0.779`). Every damage figure is an assumption in `tools/sim/magi/params.json` |
| What our own code chooses in a given state | The real Lua file under `tools/run_lua_tests.py` with `src_new/tests/mock_mudlet.lua` |

Use one of these when it answers the question. Each run is a model, not a log.

**Never edit `tools/sim/forward.lua` or `tools/sim/gates_whole.json`.** The first feeds a hash, and the
second is frozen and needs the maintainer's written word. Run the `kb_*.py` tools only with `--check`: a
plain run writes `kb/` pages (`docs/ai-includes/agent-brief.md` has the table).

## Where a new one lives

`tools/sim/<job>/`, plain Python. Inputs are JSON or CSV files beside it: the real data from phase 5 and
a folder of fake scenarios. Output is a table per run, printed and written as CSV.

Prefer to run the real Lua function (Lua 5.1 through `lupa`, as `tools/theorycraft.py` does) over a port
of it. A port can be wrong; the real function is the product. This needs the decision to be a pure
function: state in, choice out.

Its tests are in the same folder (`/c/Python314/python -m unittest discover -s tools/sim/<job>`), so CI
does not run them. A simulator that stays as a tool gets `tools/test_<job>.py` instead:
`tools/test_ci_local.py` fails for a `tools/test_*.py` with no row in `tools/ci_steps.json` and no step in
`.github/workflows/build.yml`, so add both.

## What every simulator has

1. **A fidelity check.** Each formula it ports names its source (file and line). A test recomputes at
   least two hand-worked cases from the real code and must match to 1e-6. A fresh Claude subagent
   checks the port blind: it gets the real code and the simulator, not the builder's claim. Kimi can do
   it instead when the real code may leave the machine.
2. **The user's scenarios.** Each is a small situation with the outcome the user expects. The run
   lists PASS or FAIL per scenario. A FAIL is a finding about the design or about the expectation;
   take it to the user.
3. **Sweeps.** Every weight and threshold is swept across its config range. The report names the range
   where all scenarios pass, and which scenario breaks first at each edge. A narrow pass range means
   the design is fragile.
4. **Real and fake data.** Real data shows the spread that exists (`kb/raw/logs/`, `kb/mechanics/clocks.json`).
   Fake data covers the edges it lacks (one denizen, ten times the largest hit, none).
5. **Time where time matters.** A mechanic with clocks (balance, equilibrium, herb, salve, affliction
   duration) is stepped through time, not judged at one instant: what fails first decides the outcome.
   Each clock says whose it is: BASE, ANOTHER PLAYER or OURS.
6. **A seed** for any randomness, printed in the report, so a run repeats.

## Reading the result

The simulator models what the design intends; only the real program shows what it does. Name what the
simulator leaves out next to each conclusion, and keep the real run owed: a replay against a filed log,
then a live fight. A simulator verdict counts only after it reproduces a real log.
