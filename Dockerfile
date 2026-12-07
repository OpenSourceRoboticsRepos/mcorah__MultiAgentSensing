# Replication image for MultiAgentSensing / SubmodularMaximization.jl
# (Corah & Michael, "Scalable Distributed Planning for Multi-Robot, Multi-Target
#  Tracking", IROS 2021). CPU-only, headless (matplotlib Agg backend).
#
# Build:
#   docker build --progress=plain -t osrr/mcorah__multiagentsensing:demo .
# Run the default demo (scaled-down entropy_by_solver experiment, ~1 h on 3 cores):
#   mkdir -p out && docker run --rm --cpus=3 --name osrr_masense \
#     -v "$PWD/out:/out" osrr/mcorah__multiagentsensing:demo
# Defaults: MAS_ROBOTS="8,16" MAS_TRIALS=2 MAS_STEPS=50 MAS_BURNIN=20 (paper: 8:8:40, 20, 100, 20)
# Outputs: /out/*.png, /out/*.tex (tikzplotlib), /out/entropy_by_solver_summary.csv
FROM julia:1.6-bullseye

# Debian bullseye (LTS ended 2026-08) has moved to archive.debian.org
RUN sed -i -e 's|deb.debian.org/debian-security|archive.debian.org/debian-security|g' \
           -e 's|deb.debian.org/debian|archive.debian.org/debian|g' /etc/apt/sources.list \
    && sed -i '/bullseye-updates/d' /etc/apt/sources.list \
    && apt-get -o Acquire::Check-Valid-Until=false update && apt-get install -y --no-install-recommends \
      python3 libpython3.9 python3-matplotlib python3-yaml python3-pip git ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && pip3 install --no-cache-dir "tikzplotlib==0.9.8"

ENV PYTHON=/usr/bin/python3 \
    MPLBACKEND=Agg \
    JULIA_PROJECT=/opt/msenv \
    JULIA_NUM_THREADS=3

# Unregistered dependencies by the same author, pinned to their 2020/2022 HEADs
RUN git clone https://github.com/mcorah/HistogramFilters.jl /opt/deps/HistogramFilters.jl \
    && git -C /opt/deps/HistogramFilters.jl checkout 98e92f0 \
    && git clone https://github.com/mcorah/RosDataProcess /opt/deps/RosDataProcess \
    && git -C /opt/deps/RosDataProcess checkout 18578ac

COPY docker/Project.toml /opt/msenv/Project.toml
RUN julia -e 'using Pkg; \
      Pkg.develop([PackageSpec(path="/opt/deps/HistogramFilters.jl"), PackageSpec(path="/opt/deps/RosDataProcess")]); \
      Pkg.instantiate(); Pkg.build("PyCall"); Pkg.precompile(); Pkg.status()'

COPY . /opt/MultiAgentSensing
RUN mkdir -p /root/.julia/config \
    && echo 'push!(LOAD_PATH, "/opt/MultiAgentSensing")' > /root/.julia/config/startup.jl \
    && julia -e 'using SubmodularMaximization; println("SubmodularMaximization loaded")'

WORKDIR /opt/MultiAgentSensing
CMD ["bash", "/opt/MultiAgentSensing/docker/demo/run_demo.sh"]
