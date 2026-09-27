#!/usr/bin/env bash
# Cria cada template gráfico de C/C++ pelo motor de templates, compila e roda
# alguns segundos numa tela virtual (xvfb), num container: nada é instalado
# neste PC. Precisa de Docker e internet (o CMake baixa raylib/GLFW/glm).
#
#   bash tests/graficos.sh                 todos
#   bash tests/graficos.sh opengl-glfw     só um
set -euo pipefail
cd "$(dirname "$0")/.."
NVIM_BIN=$(readlink -f "$(command -v nvim)")
NVIM_DIR=$(dirname "$(dirname "$(dirname "$NVIM_BIN")")")
docker build -q -t nvim-teste-graficos tests/graficos >/dev/null
docker run --rm -v "$NVIM_DIR:$NVIM_DIR:ro" -v "$PWD:/cfg:ro" -e SO_UM="${1:-}" \
  nvim-teste-graficos "$NVIM_BIN" --headless -u NONE -l /cfg/tests/graficos.lua
