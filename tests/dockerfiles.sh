#!/usr/bin/env bash
# Testa os Dockerfiles de templates/docker/ com um app mínimo de cada tipo:
# build, sobe, espera o HEALTHCHECK ficar "healthy" (ou o programa rodar) e apaga.
# Tudo em containers descartáveis. Precisa de Docker e internet.
#   bash tests/dockerfiles.sh [go|python|node|estatico|vite|cpp]
set -uo pipefail
cd "$(dirname "$0")/.."
RAIZ=$PWD
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
ok=0
falhas=0
passou() { echo "  ok    $1"; ok=$((ok + 1)); }
falhou() { echo "  FALHA $1"; [ -n "${2:-}" ] && echo "$2" | tail -15 | sed 's/^/        /'; falhas=$((falhas + 1)); }

# app mínimo de cada tipo (responde /health na porta do Dockerfile)
preparar() {
  local d=$TMP/$1
  mkdir -p "$d"
  case $1 in
  go)
    printf 'module demo\n\ngo 1.24\n' > "$d/go.mod"
    cat > "$d/main.go" <<'X'
package main

import "net/http"

func main() {
	http.HandleFunc("/health", func(w http.ResponseWriter, _ *http.Request) { w.Write([]byte("ok")) })
	http.ListenAndServe(":8080", nil)
}
X
    ;;
  python)
    printf 'fastapi\nuvicorn\n' > "$d/requirements.txt"
    printf 'from fastapi import FastAPI\napp = FastAPI()\n\n@app.get("/health")\ndef health():\n    return {"ok": True}\n' > "$d/main.py"
    ;;
  node)
    printf '{"name":"demo","version":"1.0.0","scripts":{"build":"mkdir -p dist && cp server.js dist/"}}\n' > "$d/package.json"
    (cd "$d" && npm install --package-lock-only --silent >/dev/null 2>&1)
    printf 'require("http").createServer((q,r)=>r.end("ok")).listen(3000)\n' > "$d/server.js"
    ;;
  estatico)
    echo '<h1>oi</h1>' > "$d/index.html"
    ;;
  vite)
    printf '{"name":"demo","version":"1.0.0","scripts":{"build":"mkdir -p dist && cp index.html dist/"}}\n' > "$d/package.json"
    (cd "$d" && npm install --package-lock-only --silent >/dev/null 2>&1)
    echo '<h1>spa</h1>' > "$d/index.html"
    ;;
  cpp)
    printf 'cmake_minimum_required(VERSION 3.20)\nproject(demo CXX)\nadd_executable(demo main.cpp)\n' > "$d/CMakeLists.txt"
    printf '#include <iostream>\nint main() { std::cout << "ola do container" << std::endl; }\n' > "$d/main.cpp"
    ;;
  esac
  cp "$RAIZ/templates/docker/Dockerfile.$1" "$d/Dockerfile"
  sed -i 's/{{_cursor_}}//' "$d/Dockerfile"
  echo "$d"
}

for t in ${1:-go python node estatico vite cpp}; do
  echo "== Dockerfile.$t"
  d=$(preparar "$t")
  img=nvim-teste-dockerfile-$t
  if ! out=$(docker build -q -t "$img" "$d" 2>&1); then
    falhou "build" "$out"
    continue
  fi
  passou "build"
  if [ "$t" = cpp ]; then
    out=$(docker run --rm "$img" 2>&1)
    echo "$out" | grep -q "ola do container" && passou "roda (mesma libstdc++ no build e na imagem final)" || falhou "roda" "$out"
  else
    docker rm -f "$img" >/dev/null 2>&1
    docker run -d --name "$img" "$img" >/dev/null
    estado=starting
    for _ in $(seq 60); do
      estado=$(docker inspect -f '{{.State.Health.Status}}' "$img" 2>/dev/null || echo sem)
      [ "$estado" = healthy ] || [ "$estado" = unhealthy ] && break
      sleep 2
    done
    [ "$estado" = healthy ] && passou "HEALTHCHECK: healthy" || falhou "HEALTHCHECK: $estado" "$(docker logs "$img" 2>&1)"
    usuario=$(docker exec "$img" id -un 2>/dev/null)
    [ "$t" = estatico ] || [ "$t" = vite ] || { [ -n "$usuario" ] && [ "$usuario" != root ] && passou "roda sem root ($usuario)" || falhou "roda como root"; }
    docker rm -f "$img" >/dev/null
  fi
  docker rmi -f "$img" >/dev/null 2>&1
done
echo
echo "$ok ok, $falhas falha(s)"
[ "$falhas" = 0 ]
