# Testa os templates de IA, dados, simulação e das linguagens novas (Julia, R,
# Assembly, Rust, Zig) sem instalar nada neste PC. Usado por tests/linguagens.sh.
FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      build-essential nasm git ca-certificates curl xz-utils \
      python3 python3-venv python3-dev \
      r-base-core fontconfig fonts-dejavu-core \
 && rm -rf /var/lib/apt/lists/*
ARG JULIA=1.13.1
ARG ZIG=0.17.0
RUN curl -fsSL "https://julialang-s3.julialang.org/bin/linux/x64/${JULIA%.*}/julia-${JULIA}-linux-x86_64.tar.gz" | tar -xz -C /opt \
 && ln -s "/opt/julia-${JULIA}/bin/julia" /usr/local/bin/julia
RUN curl -fsSL "https://ziglang.org/download/${ZIG}/zig-x86_64-linux-${ZIG}.tar.xz" | tar -xJ -C /opt \
 && ln -s "/opt/zig-x86_64-linux-${ZIG}/zig" /usr/local/bin/zig
RUN curl -fsSL https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable
# Manim: no Linux o pip compila o pycairo, que precisa do Cairo de desenvolvimento
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      pkg-config libcairo2-dev libpango1.0-dev \
 && rm -rf /var/lib/apt/lists/*
# downloads (pip, crates, pacotes Julia) ficam no volume /cache entre uma rodada e outra
ENV PATH=/root/.cargo/bin:$PATH \
    PIP_CACHE_DIR=/cache/pip \
    JULIA_DEPOT_PATH=/cache/julia \
    ZIG_GLOBAL_CACHE_DIR=/cache/zig \
    MPLBACKEND=Agg
