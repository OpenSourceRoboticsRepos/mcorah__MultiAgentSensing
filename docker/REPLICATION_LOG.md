---
venue: IROS
year: 2021
repo: mcorah__MultiAgentSensing
url: https://github.com/mcorah/MultiAgentSensing
commit: fe9162a
paper: Scalable Distributed Planning for Multi-Robot, Multi-Target Tracking
languages: Julia
ros: none
upstream_docker: none
replication_files: CLAUDE.md, Dockerfile, docker/Project.toml, docker/demo/run_demo.sh, docker/demo/entropy_by_solver_small.jl, docker/demo/compat.jl
base_image: julia:1.6-bullseye
gpu_required: "no"
data: synthetic
demo: "scaled-down Fig. 4a (entropy_by_solver): MCTS receding-horizon multi-target tracking with 7 planners (random, myopic, RSP 2/4/8 rounds, range-limited RSP, sequential), 8 and 16 robots, 2 trials x 50 steps; PNG/tikz plots + CSV"
run_command: "docker build --progress=plain -t osrr/mcorah__multiagentsensing:demo . && docker run --rm --cpus=3 --name osrr_masense -v $PWD/out:/out osrr/mcorah__multiagentsensing:demo"
result: partial
result_detail: "all 28 trials (7 planners x {8,16} robots x 2) ran in 45 min on 3 threads; entropy/target 2.59-2.96 bits (paper axis about 2.4-2.8); RSP 2/4/8 rounds beat myopic (1.6% for 8 rounds, paper 5-13%), but sequential was worse than myopic and myopic worse than random. With 2 trials the differences are within noise; demo printed RESULT: FAIL (3/5 trend checks)"
fixes: "bullseye apt moved to archive.debian.org; libpython3.9 needed for PyCall; POMDPs pinned to 0.9 (MCTS 0.5.7); unregistered HistogramFilters.jl/RosDataProcess cloned at pinned commits; upstream bug: no weighted_average for SparseHistogramFilter (used for teams above 15 robots), added in docker/demo/compat.jl; script parameters made configurable via env vars; PNG output added next to the tikz save_fig output"
image_size: 891 MB
build_minutes: 3
work_minutes: 85
date: "2026-12-07"
---

## Summary

`SubmodularMaximization.jl` is the Julia code for RSP (randomized sequential partitions) and related multi-robot planners. It builds in a `julia:1.6-bullseye` image with era-appropriate packages: POMDPs 0.9.6, MCTS 0.5.7, PyCall/PyPlot on the system matplotlib, and tikzplotlib 0.9.8. Its two unregistered dependencies by the same author, HistogramFilters.jl and RosDataProcess, are cloned at fixed commits.

The repository's paper experiment for Fig. 4a is `example/target_tracking/entropy_by_solver.jl`. In the image it runs headless as a scaled-down copy with the same solvers and configs: 8 and 16 robots (paper: 8 to 40), 2 trials (paper: 20), 50 steps with the first 20 dropped (paper: 100 steps, first 20 dropped).

One upstream bug had to be worked around. At HEAD, teams of 16 or more robots switch to sparse filters, and the code then calls `weighted_average` on them, which no version of HistogramFilters.jl defines. A one-method shim is added from the demo.

All 28 trials completed (45 min, CPU-only, 3 threads). They produced entropy-per-target values in the same range as the paper. The three RSP planners beat myopic planning on average, but only by about 1 to 2%. The paper's ordering of sequential vs. myopic vs. random was not reproduced at this sample size, because the differences are smaller than the trial-to-trial noise. Result: **partial**. The method and pipeline are reproduced, but the quantitative trends are not confirmed with 2 trials.

## Repository

- `SubmodularMaximization.jl` (root module file) and `src/`: generic partition-matroid solvers (`solve_sequential`, `solve_myopic`, `solve_random`, `solve_n_partitions` = RSP, `solve_communication_range_limit` = range-limited RSP, adaptive and DAG solvers), coverage problems, and target tracking. Target tracking covers a grid world, random-walk targets, a ranging sensor, histogram filters, and per-robot MCTS over a 2-step horizon with 512 iterations.
- `example/target_tracking/entropy_by_solver.jl`: Fig. 4a (entropy per target vs. robots for each planner). `evaluate_solver_objectives.jl`: Fig. 4b. `weights_by_number_of_robots.jl` and `large_scale_weights.jl`: Fig. 4c (redundancy per robot, up to 96 robots). These reuse the cached `entropy_by_solver` data and RosDataProcess plotting.
- No Project/Manifest is tracked. The README says to add the repo to `LOAD_PATH` and `Pkg.add` the two unregistered packages. Plots go through PyPlot, and `save_fig` writes tikz `.tex` files via tikzplotlib.
- The local checkout is a single-commit shallow clone. The full history (426 commits) was cloned into scratch to investigate the sparse-filter bug.

## Steps

1. Read the README and the sources and collected the dependencies: PyCall, PyPlot, Colors, Distributions, StatsBase, JLD2, POMDPs, MCTS, HistogramFilters, RosDataProcess, plus Python tikzplotlib and yaml. The last commit dates from October 2022, and the paper from July 2021, so Julia 1.6 (the 2021 LTS) was chosen.
2. A probe in `julia:1.6-bullseye` with no pins resolved MCTS 0.5.7 with POMDPs 1.0. I added `docker/Project.toml` with compat `POMDPs = "0.9"`, which resolved POMDPs 0.9.6 and MCTS 0.5.7.
3. First build: `apt-get` returned 404 on `debian-security` pool files. Debian bullseye LTS ended in 2026-08. Fix: rewrite `sources.list` to `archive.debian.org` and drop `bullseye-updates`.
4. The first build attempt sat for minutes on `Cloning registry from "https://github.com/JuliaRegistries/General.git"` because I had set `JULIA_PKG_SERVER=""`. I removed that line so the default package server is used.
5. `Pkg.build("PyCall")` failed with `Couldn't find libpython; check your PYTHON environment variable.` Fix: install `libpython3.9`. After that the build passed: `SubmodularMaximization loaded` (about 3 min).
6. Wrote `docker/demo/entropy_by_solver_small.jl`, a copy of `entropy_by_solver.jl` with env-var sizes, PNG output, a CSV, a printed table and trend checks. A smoke run with 4 and 8 robots, 1 trial and 10 steps worked (75 s), and all 7 planners ran.
7. The first full run crashed on the 16-robot trials with `MethodError: no method matching weighted_average(::HistogramFilters.SparseHistogramFilter{Int64})`. The cause: `MultiRobotTargetTrackingProblem` converts filters to sparse when there are more than 15 robots (`num_robots_sparse_filtering_threshold = 15`), then calls `compute_filter_means`. HistogramFilters.jl only defines the dense method in every commit. The code was split out of the old `Histograms` package in January 2022, and that package is no longer on GitHub. Fix: `docker/demo/compat.jl` defines the probability-weighted mean per dimension for sparse filters, renormalized. A 16-robot smoke test then passed.
8. Full scaled-down run: 7 planners x {8, 16} robots x 2 trials, 50 steps, burn-in 20. The run took 2720 s of experiment time (2737 s wall). The container used about 300% CPU (`--cpus=3`). Host load average was 12.2 at the start and 7.7 at the end.
9. Paper numbers come from arXiv 2107.08550: Fig. 4a and Sec. VIII.

## Result

Output of the demo (`/data/ecervera/replication_scratch/mcorah__MultiAgentSensing/run.log`):

```
[demo] experiments finished in 2720.4 s

[demo] Mean entropy per target (bits), steps 20:50, 2 trial(s)
solver                8 rob   16 rob
random                2.869    2.717
myopic                2.939    2.724
dist. 2 rnds.         2.955    2.654
dist. 4 rnds.         2.833    2.705
dist. 8 rnds.         2.849    2.723
rng. lim. 4 rnds.     2.729    2.587
sequential            2.912    2.793

[demo] Averaged over team sizes:
  random             2.793 bits
  myopic             2.831 bits
  dist. 2 rnds.      2.805 bits
  dist. 4 rnds.      2.769 bits
  dist. 8 rnds.      2.786 bits
  rng. lim. 4 rnds.  2.658 bits
  sequential         2.853 bits
  improvement of dist. 8 rnds. over myopic: 1.6% (paper: 5-13%)
  dist. 8 rnds. vs sequential: -2.3%
  check sequential < myopic: no
  check dist. 8 rnds. < myopic: yes
  check dist. 4 rnds. < myopic: yes
  check dist. 2 rnds. < myopic: yes
  check myopic < random: no
[demo] trend checks passed: 3/5
[demo] RESULT: FAIL
```

The per-configuration standard deviation over the 62 kept steps is 0.10 to 0.26 bits (`entropy_by_solver_summary.csv`), larger than the gaps between planners (at most about 0.2 bits).

Outputs: `entropy_by_solver_plot.png` (means vs. robots, the format of the paper's Fig. 4a), `entropy_by_solver.png` (box plots), the matching tikz `.tex` files in `fig/`, the CSV, and per-trial JLD2 caches.

Comparison with the paper (Fig. 4a, 20 trials, 8 to 40 robots):

- Magnitudes match: the paper's y-axis spans about 2.4 to 2.8 bits per target, and these runs give 2.59 to 2.96 bits.
- Entropy per target decreases from 8 to 16 robots for every planner. Grid cells and targets scale with the number of robots, as in the paper.
- The paper reports RSP with 8 rounds matching sequential and being 5 to 13% better than myopic. Here RSP beat myopic by only 1 to 2% on average, sequential came out worse than myopic, and random came out better than myopic. With only 2 independent trials (time-correlated steps) these orderings are not statistically meaningful.
- Range-limited RSP was best in both team sizes. The paper reports it as comparable to the other RSP variants.

## How to reproduce

```bash
git clone -b osrr-replication https://github.com/OpenSourceRoboticsRepos/mcorah__MultiAgentSensing.git
cd mcorah__MultiAgentSensing
docker build --progress=plain -t osrr/mcorah__multiagentsensing:demo .
mkdir -p out
docker run --rm --cpus=3 --name osrr_masense -v "$PWD/out:/out" osrr/mcorah__multiagentsensing:demo
# about 45 min on 3 cores; results in out/ (PNG, tex, CSV, demo.log)
# larger / paper-sized sweep (many CPU-hours):
docker run --rm --cpus=3 --name osrr_masense -v "$PWD/out:/out" \
  -e MAS_ROBOTS=8,16,24,32,40 -e MAS_TRIALS=20 -e MAS_STEPS=100 -e MAS_BURNIN=20 \
  osrr/mcorah__multiagentsensing:demo
```

Trials are cached in `out/data/entropy_by_solver/`. Re-running with the same output folder resumes them, and adding trials or team sizes only computes the missing ones.

## Limitations / notes

- Heavily scaled down: 2 of 20 trials, 2 of 5 team sizes, and 50 of 100 steps. The noise level does not allow the paper's 5 to 13% gaps to be resolved. A full Fig. 4a sweep would take several CPU-days at this host's speed: 16-robot trials took about 10 min each on a shared core, and cost grows with team size.
- Fig. 4b and 4c (`evaluate_solver_objectives.jl`, `weights_by_number_of_robots.jl`, `large_scale_weights.jl`) were not run. They post-process the `entropy_by_solver` dataset with pairwise-weight computations, and the large-scale one needs 96-robot runs. RosDataProcess is installed in the image, so they should be runnable on the cached data.
- The sparse-filter `weighted_average` was missing upstream, so the shim's renormalized mean is my reconstruction. Team sizes of 15 or fewer robots are not affected.
- Package versions are not the authors' exact ones, since there is no Manifest: POMDPs 0.9.6 and MCTS 0.5.7 on Julia 1.6.7.
- The run is CPU-only and headless (`MPLBACKEND=Agg`); no GPU is needed. Files written to `/out` are owned by root.
