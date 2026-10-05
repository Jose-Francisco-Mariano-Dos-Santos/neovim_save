#!/usr/bin/env bash
# Cria cada template de IA, dados, simulação e das linguagens novas (Julia, R,
# Assembly, Rust, Zig) pelo motor de templates e roda o programa e os testes
# dele, num container: nada é instalado neste PC. Precisa de Docker e internet
# (pip, crates e pacotes Julia; ficam guardados no volume nvim-teste-linguagens-cache).
#
#   bash tests/linguagens.sh                  todos (demora: baixa PyTorch, Manim...)
#   bash tests/linguagens.sh monte-carlo      só um
#   bash tests/linguagens.sh limpar           apaga a imagem e o volume de downloads
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "${1:-}" = limpar ]; then
  docker volume rm -f nvim-teste-linguagens-cache >/dev/null
  docker rmi -f nvim-teste-linguagens >/dev/null 2>&1 || true
  echo "imagem e volume apagados"
  exit 0
fi
NVIM_BIN=$(readlink -f "$(command -v nvim)")
NVIM_DIR=$(dirname "$(dirname "$(dirname "$NVIM_BIN")")")
docker build -q -t nvim-teste-linguagens tests/linguagens >/dev/null
docker run --rm -v "$NVIM_DIR:$NVIM_DIR:ro" -v "$PWD:/cfg:ro" -v nvim-teste-linguagens-cache:/cache \
  -e CARGO_HOME=/cache/cargo -e SO_UM="${1:-}" \
  nvim-teste-linguagens "$NVIM_BIN" --headless -u NONE -l /cfg/tests/linguagens.lua
