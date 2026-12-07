# Scaled-down, headless version of example/target_tracking/entropy_by_solver.jl
# (IROS 2021 Fig. 4a: entropy per target vs. number of robots for each planner).
#
# Same solvers, same per-trial setup (configs, target_tracking_experiment,
# run_experiments) as the upstream script; only the sizes are configurable:
#   MAS_ROBOTS  comma list of team sizes        (paper: 8,16,24,32,40)
#   MAS_TRIALS  trials per configuration          (paper: 20)
#   MAS_STEPS   time steps per trial              (paper: 100)
#   MAS_BURNIN  steps dropped at trial start      (paper: 20 -> trial_steps 20:100)
#   MAS_OUT     output folder for figures/CSV     (default /out)
# Plots are saved as PNG (matplotlib Agg) and as tikz .tex (upstream save_fig).

using SubmodularMaximization
using PyPlot
using Base.Iterators
using Base.Threads
using JLD2
using Statistics
using Printf
using Random

# Missing SparseHistogramFilter method at upstream HEAD (see compat.jl)
include(joinpath(@__DIR__, "compat.jl"))

envint(k, d) = parse(Int, get(ENV, k, string(d)))

num_robots = parse.(Int, split(get(ENV, "MAS_ROBOTS", "8,16"), ","))
trials = 1:envint("MAS_TRIALS", 2)
steps = envint("MAS_STEPS", 50)
burnin = envint("MAS_BURNIN", 20)
trial_steps = burnin:steps
out = get(ENV, "MAS_OUT", "/out")
data_folder = joinpath(out, "data")
mkpath(data_folder)
mkpath(joinpath(out, "fig"))

experiment_name = "entropy_by_solver"
println("[demo] robots=", num_robots, " trials=", length(trials), " steps=", steps,
        " burnin=", burnin, " threads=", nthreads())

# Range limits (identical to upstream script)
communication_range = 20
robot_target_range_limit = 12
range_limit_partitions = 4
range_limit_solver(x) = solve_communication_range_limit(x,
                                                        num_partitions=
                                                        range_limit_partitions,
                                                        communication_range=
                                                        communication_range)

solver_rounds = [2, 4, 8]
solvers = [(solve_random, Inf),
           (solve_myopic, Inf),
           map(num->(prob->solve_n_partitions(num, prob), Inf), solver_rounds)...,
           (range_limit_solver, robot_target_range_limit),
           (solve_sequential, Inf)]
solver_strings = ["random",
                  "myopic",
                  map(x->string("dist. ",x," rnds."), solver_rounds)...,
                  string("rng. lim. ", range_limit_partitions, " rnds."),
                  "sequential"]
solver_inds = 1:length(solvers)

all_tests = product(solver_inds, num_robots, trials)
all_configurations = product(solver_inds, num_robots)

function trial_fun(x)
  (solver_ind, num_robots, trial) = x
  solver, robot_target_range_limit = solvers[solver_ind]

  configs = MultiRobotTargetTrackingConfigs(num_robots,
                                            robot_target_range_limit=
                                            robot_target_range_limit)

  trial_data = target_tracking_experiment(steps=steps,
                                          num_robots=num_robots,
                                          configs=configs,
                                          solver=solver)
  (data=trial_data, configs=configs)
end
function print_summary(x)
  (solver_ind, num_robots, trial) = x
  _, robot_target_range_limit = solvers[solver_ind]
  println("Num. Robots: ", num_robots,
          " Solver: ", solver_strings[solver_ind],
          " Robot-Target Range Limit: ", robot_target_range_limit,
          " Trial: ", trial)
end

t0 = time()
results = run_experiments(all_tests,
                          trial_fun=trial_fun,
                          print_summary=print_summary,
                          experiment_name=experiment_name,
                          data_folder=data_folder,
                          reprocess=false)
elapsed = time() - t0
@printf("[demo] experiments finished in %.1f s\n", elapsed)

entropies = Dict(map(all_tests) do key
                   key => map(results[key].data) do x
                     entropy(x.target_filters) / length(x.target_filters)
                   end
                 end)

concatenated_entropy = Dict(map(all_configurations) do configuration
  trial_data = map(trials) do trial
    entropies[configuration..., trial][trial_steps]
  end
  configuration=>vcat(trial_data...)
end[:])

# Table + CSV
csv = joinpath(out, "entropy_by_solver_summary.csv")
open(csv, "w") do io
  println(io, "solver,num_robots,mean_entropy_per_target_bits,std,num_samples")
  for s in solver_inds, n in num_robots
    v = concatenated_entropy[(s, n)]
    @printf(io, "%s,%d,%.4f,%.4f,%d\n", solver_strings[s], n, mean(v), std(v), length(v))
  end
end
println("\n[demo] Mean entropy per target (bits), steps ", burnin, ":", steps,
        ", ", length(trials), " trial(s)")
@printf("%-18s", "solver")
foreach(n->@printf("%9s", string(n, " rob")), num_robots); println()
for s in solver_inds
  @printf("%-18s", solver_strings[s])
  foreach(n->@printf("%9.3f", mean(concatenated_entropy[(s, n)])), num_robots)
  println()
end

# Boxplot (as upstream)
titles = map(all_configurations) do (solver_ind, num_robots)
  string(num_robots, "-robots ", solver_strings[solver_ind])
end[:]
figure(figsize=(8, 10))
boxplot([concatenated_entropy[c] for c in all_configurations][:],
        notch=false, vert=false)
title("Entropy distribution")
xlabel("Entropy per target (bits)")
yticks(1:length(titles), titles)
tight_layout()
savefig(joinpath(out, "entropy_by_solver.png"), dpi=120)
try save_fig(joinpath(out, "fig"), "entropy_by_solver") catch e; println("tikz export failed: ", e) end

# Means plot (as upstream Fig. 4a)
figure()
solver_order = [3, 4, 5, 6, 1, 2, 7]
plot_args = Dict(3=>Dict(:color=>:k),
                 4=>Dict(:color=>:k, :linestyle=>"--"),
                 5=>Dict(:color=>:k, :linestyle=>":"),
                 6=>Dict(:color=>:k, :linestyle=>"-."))
for solver_ind in solver_order
  means = map(n->mean(concatenated_entropy[solver_ind, n]), num_robots)
  plot(num_robots, means, label=solver_strings[solver_ind];
       get(plot_args, solver_ind, Dict())...)
end
ylabel("Entropy per target (bits)")
xlabel("Num. robots")
legend(loc="upper right", ncol=2)
grid()
savefig(joinpath(out, "entropy_by_solver_plot.png"), dpi=120)
try save_fig(joinpath(out, "fig"), "entropy_by_solver_plot") catch e; println("tikz export failed: ", e) end

# Trend checks against the paper's claims (informational except basic sanity)
overall(s) = mean(vcat([concatenated_entropy[(s, n)] for n in num_robots]...))
m = Dict(s=>overall(s) for s in solver_inds)
sane = all(isfinite, values(m))
checks = [
  ("sequential < myopic", m[7] < m[2]),
  ("dist. 8 rnds. < myopic", m[5] < m[2]),
  ("dist. 4 rnds. < myopic", m[4] < m[2]),
  ("dist. 2 rnds. < myopic", m[3] < m[2]),
  ("myopic < random", m[2] < m[1]),
]
println("\n[demo] Averaged over team sizes:")
for s in solver_inds
  @printf("  %-18s %.3f bits\n", solver_strings[s], m[s])
end
@printf("  improvement of dist. 8 rnds. over myopic: %.1f%% (paper: 5-13%%)\n",
        100 * (m[2] - m[5]) / m[2])
@printf("  dist. 8 rnds. vs sequential: %+.1f%%\n", 100 * (m[5] - m[7]) / m[7])
for (name, ok) in checks
  println("  check ", name, ": ", ok ? "yes" : "no")
end
npass = count(last, checks)
println("[demo] trend checks passed: ", npass, "/", length(checks))
println("[demo] outputs: ", out)
println("[demo] RESULT: ", (sane && checks[1][2] && npass >= 4) ? "PASS" : "FAIL")
