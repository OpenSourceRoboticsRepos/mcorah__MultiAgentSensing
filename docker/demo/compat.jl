# Replication shim (loaded by the demo after `using SubmodularMaximization`).
#
# Upstream HEAD (fe9162a, Oct 2022) moved the histogram code into
# HistogramFilters.jl, but that package only defines `weighted_average` for the
# dense HistogramFilter. MultiRobotTargetTrackingProblem converts filters to
# SparseHistogramFilter for teams of more than 15 robots and then calls
# `weighted_average` on them -> MethodError. This adds the missing method
# (probability-weighted mean cell coordinate per dimension, same as the dense one,
# renormalised because the sparse filter drops cells below the threshold).
using HistogramFilters
using LinearAlgebra

function HistogramFilters.weighted_average(h::HistogramFilters.SparseHistogramFilter, dim)
  data = Array(HistogramFilters.get_data(h))
  marginal = vec(sum(data, dims=(dim == 1 ? 2 : 1)))
  dot(marginal, collect(h.range[dim])) / sum(marginal)
end
HistogramFilters.weighted_average(h::HistogramFilters.SparseHistogramFilter) =
  map(d->HistogramFilters.weighted_average(h, d), 1:length(h.range))
