# CLAUDE.md

## What this is

`MultiAgentSensing` provides the Julia module `SubmodularMaximization` (single file
`SubmodularMaximization.jl` at the repo root plus `src/`). It implements
multi-agent planning by submodular maximization on partition matroids:
sequential greedy, myopic, random, Randomized Sequential Partitions (RSP,
`solve_n_partitions`), range-limited RSP (`solve_communication_range_limit`),
adaptive and auction-style solvers. Two application domains:

- coverage (`src/coverage/`, `example/coverage/`): agents choose disks to cover the unit square;
- multi-robot multi-target tracking (`src/target_tracking/`, `example/target_tracking/`):
  grid world, ranging sensors, histogram (Bayes) filters per target, each robot plans a
  short receding horizon with MCTS (MCTS.jl / POMDPs.jl), objective = mutual information.
  This is the IROS 2021 paper "Scalable Distributed Planning for Multi-Robot,
  Multi-Target Tracking" (Corah & Michael, arXiv 2107.08550).

## Dependencies

Registered: PyCall, PyPlot (matplotlib), Colors, Distributions, StatsBase, JLD2,
POMDPs (0.9 era), MCTS. Python: matplotlib, tikzplotlib (used by `save_fig` which
writes `.tex` figures), pyyaml. Unregistered (same author):
`HistogramFilters.jl` (required) and `RosDataProcess` (only used by plotting scripts,
e.g. `plot_trials`/`TimeSeries` in the weights scripts; it tries to import rosbag,
which is optional). No Project/Manifest in the repo: the module is found via
`push!(LOAD_PATH, "<repo>")` in `~/.julia/config/startup.jl`.

## Running experiments

Scripts in `example/target_tracking/` are meant to be run from the repo root
(`include` from a REPL); they cache trials in `./data/<experiment>/` (JLD2) via
`run_experiments` (threaded over trials with `Threads.@threads`) and write tikz
figures to `./fig/`. Paper figures:

- `entropy_by_solver.jl` -> Fig. 4a (entropy per target vs. robots 8:8:40, 20 trials, 100 steps; 7 solvers)
- `evaluate_solver_objectives.jl` -> Fig. 4b (objective on 16-robot subproblems; needs the entropy_by_solver data)
- `weights_by_number_of_robots.jl`, `large_scale_weights.jl` -> Fig. 4c (redundancy/objective per robot)

The full Fig. 4a sweep is 7 x 5 x 20 trials of 100 steps with MCTS per robot: many CPU-hours.

## Architecture

- `src/solvers.jl`: generic partition-matroid solvers, DAG solvers (`solve_dag`, RSP partitions)
- `src/communications_graphs_solvers.jl`: communication-graph / auction variants
- `src/target_tracking/target_tracking.jl`: `Grid` (12.5 cells per robot), random-walk targets, `RangingSensor`
- `filtering.jl`, `information.jl`: histogram filters, entropy, MI sampling
- `single_robot_solver.jl`: MCTS MDP for one robot (horizon 2, 512 iterations)
- `multi_robot_target_tracking_problem.jl`: `MultiRobotTargetTrackingConfigs/Problem` (PartitionProblem)
- `experiment_tools.jl`: `target_tracking_experiment`, `run_experiments`

## Docker (replication)

- `Dockerfile` (julia:1.6-bullseye, Python matplotlib + tikzplotlib 0.9.8, Julia env in
  `docker/Project.toml` with POMDPs 0.9 compat; HistogramFilters.jl/RosDataProcess cloned at pinned commits).
- `docker/demo/run_demo.sh` -> `docker/demo/entropy_by_solver_small.jl`: scaled-down
  Fig. 4a (same solvers/configs as `entropy_by_solver.jl`, sizes from env vars
  `MAS_ROBOTS`, `MAS_TRIALS`, `MAS_STEPS`, `MAS_BURNIN`), writes PNG + tex + CSV to `/out`,
  prints a table and `[demo] RESULT: PASS|FAIL` (PASS = all finite, sequential beats myopic,
  >= 4/5 paper trend checks).

```
docker build --progress=plain -t osrr/mcorah__multiagentsensing:demo .
mkdir -p out && docker run --rm --cpus=3 --name osrr_masense -v "$PWD/out:/out" osrr/mcorah__multiagentsensing:demo
```

Known upstream issue: at HEAD, teams of more than 15 robots convert filters to
`SparseHistogramFilter` (`num_robots_sparse_filtering_threshold = 15`), but
HistogramFilters.jl has no `weighted_average` for sparse filters -> MethodError.
`docker/demo/compat.jl` adds that method (included by the demo script only).

CPU-only, headless (`MPLBACKEND=Agg`), `JULIA_NUM_THREADS=3`.
