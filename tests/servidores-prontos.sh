#!/usr/bin/env bash
# Sobe cada servidor pronto (templates/servidor/) com docker compose e testa.
# Tudo em containers descartáveis (down -v no fim). Precisa de Docker e internet.
#   bash tests/servidores-prontos.sh [nome-do-template]
set -euo pipefail
cd "$(dirname "$0")/.."
CFG=$PWD SO_UM="${1:-}" nvim --headless -u NONE -l tests/servidores_prontos.lua
