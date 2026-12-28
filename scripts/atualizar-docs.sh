#!/usr/bin/env bash
# Atualiza a documentação gerada: mapa do código → grafo (Graphify) → Obsidian.
# O que não existir neste PC é pulado com aviso. Não gasta tokens de IA.
#
#   bash scripts/atualizar-docs.sh             atualiza tudo agora
#   bash scripts/atualizar-docs.sh --instalar  cria o hook que roda isto após cada commit
#
# OBSIDIAN_VAULT muda a pasta do vault (padrão: ~/Documentos/ObsidianVault).
set -uo pipefail
raiz="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$raiz" || exit 1
# dentro de um hook o git deixa GIT_DIR etc. apontando para o commit em curso
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

if [ "${1:-}" = "--instalar" ]; then
  hook="$(git rev-parse --git-path hooks)/post-commit"
  if [ -e "$hook" ] && ! grep -q "atualizar-docs.sh" "$hook"; then
    echo "Já existe outro hook em $hook: não sobrescrevi. Chame scripts/atualizar-docs.sh a partir dele." >&2
    exit 1
  fi
  mkdir -p "$(dirname "$hook")"
  cat >"$hook" <<'HOOK'
#!/bin/sh
# Criado por scripts/atualizar-docs.sh --instalar. Roda em segundo plano: não atrasa o commit.
raiz="$(git rev-parse --show-toplevel)"
gitdir="$(git rev-parse --absolute-git-dir)"
# no meio de um rebase cada commit chamaria isto
[ -d "$gitdir/rebase-merge" ] || [ -d "$gitdir/rebase-apply" ] && exit 0
[ -f "$raiz/scripts/atualizar-docs.sh" ] || exit 0
nohup bash "$raiz/scripts/atualizar-docs.sh" >"$gitdir/atualizar-docs.log" 2>&1 </dev/null &
exit 0
HOOK
  chmod +x "$hook"
  echo "Hook criado: $hook (saída em .git/atualizar-docs.log)"
  exit 0
fi

# dois commits seguidos: o segundo espera o primeiro terminar
if command -v flock >/dev/null; then
  exec 9>"$(git rev-parse --absolute-git-dir)/atualizar-docs.lock"
  flock 9
fi

erro=0
echo "== Mapa (docs/mapa/)"
nvim --headless -u NONE -l scripts/mapa.lua || erro=1

if ! command -v graphify >/dev/null; then
  echo "== Grafo: pulado (graphify não instalado)"
  exit "$erro"
fi
echo "== Grafo (graphify-out/)"
if ! { graphify extract . --code-only && graphify cluster-only . --no-label; }; then
  echo "Graphify falhou: o Obsidian fica com o grafo anterior." >&2
  exit 1
fi

vault="${OBSIDIAN_VAULT:-$HOME/Documentos/ObsidianVault}"
if [ ! -d "$vault" ]; then
  echo "== Obsidian: pulado (não achei $vault)"
  exit "$erro"
fi
echo "== Obsidian ($vault/Projetos/nvim)"
graphify export obsidian --dir "$vault/Projetos/nvim" || erro=1
exit "$erro"
