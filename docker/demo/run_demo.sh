#!/bin/bash
# Default demo: scaled-down IROS 2021 entropy-by-solver experiment (Fig. 4a).
set -o pipefail
OUT=${MAS_OUT:-/out}
mkdir -p "$OUT"
cd /opt/MultiAgentSensing
julia --threads "${JULIA_NUM_THREADS:-3}" docker/demo/entropy_by_solver_small.jl 2>&1 | tee "$OUT/demo.log"
