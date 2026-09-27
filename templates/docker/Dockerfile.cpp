# C/C++ (CMake): compila em Release e copia só o executável.
# Debian nos dois estágios: a libstdc++ do build é a mesma da imagem final
# (imagem de build ~300 MB; a gcc:14 oficial tem ~1,4 GB)
FROM debian:bookworm-slim AS build
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      g++ cmake ninja-build ca-certificates && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY . .
RUN cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release && cmake --build build \
 && find build -maxdepth 1 -type f -executable -exec cp {} /app \; -quit

FROM debian:bookworm-slim
RUN useradd -r -s /usr/sbin/nologin app
COPY --from=build /app /usr/local/bin/app
USER app
ENTRYPOINT ["/usr/local/bin/app"]{{_cursor_}}
