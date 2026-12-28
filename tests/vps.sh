#!/usr/bin/env bash
# Servidor de mentira (container com sshd) para testar os recursos remotos
# (SSH, túneis, portas, serviços, deploy) sem mexer em nenhum servidor real.
#
#   bash tests/vps.sh            sobe o container e roda os testes remotos
#   bash tests/vps.sh preparar   VPS "zerada" com systemd: "Preparar servidor"
#                                (usuário, SSH, ufw, fail2ban, Docker) e os
#                                scripts do SSH deste PC. Precisa de internet.
#   bash tests/vps.sh escola     este PC numa rede restrita (só DNS e 80/443
#                                saem, como escolas/empresas): o que funciona
#                                e se as mensagens explicam o que não funciona.
#                                ESCOLA_BLOQUEIO=reject muda o tipo de bloqueio.
#   bash tests/vps.sh bancos [banco]  publica o template python-api com cada
#                                banco da stack (Postgres, MySQL, MongoDB,
#                                Cassandra, Oracle, SQL Server), um por vez.
#                                Pesado: Oracle e SQL Server pedem 2 GB de RAM.
#   bash tests/vps.sh parar      apaga os containers
#
# Usa uma chave SSH criada só para isso e um known_hosts próprio (numa pasta
# temporária): o seu ~/.ssh não é tocado.
set -euo pipefail
cd "$(dirname "$0")/.."
NAME=nvim-teste-vps
PORT=${VPS_PORT:-2299}
DIR=${TMPDIR:-/tmp}/nvim-teste-vps

if [[ ${1:-} == parar ]]; then
  for n in "$NAME" nvim-teste-zerada nvim-teste-escola; do
    docker rm -f -v "$n" >/dev/null 2>&1 && echo "container $n apagado"
  done
  docker network rm nvim-escola >/dev/null 2>&1 || true
  rm -rf "$DIR"
  exit 0
fi

command -v docker >/dev/null || { echo "precisa do Docker"; exit 1; }
mkdir -p "$DIR"
[[ -f $DIR/chave ]] || ssh-keygen -q -t ed25519 -N '' -C nvim-teste -f "$DIR/chave"
rm -f "$DIR/known_hosts" # o container novo tem outra chave de servidor

if [[ ${1:-} == preparar ]]; then
  Z=nvim-teste-zerada
  ZPORT=${VPS_ZERADA_PORT:-2298}
  docker build -q -t "$Z" tests/vps-zerada >/dev/null
  docker rm -f -v "$Z" >/dev/null 2>&1 || true
  # systemd como PID 1 (igual a uma VPS) + Docker por dentro (--privileged)
  docker run -d --privileged --cgroupns=host -v /sys/fs/cgroup:/sys/fs/cgroup:rw -v /var/lib/docker -v /var/lib/containerd \
    --tmpfs /run --tmpfs /run/lock --name "$Z" -p "127.0.0.1:$ZPORT:22" -p "127.0.0.1:$((ZPORT - 1)):443" "$Z" >/dev/null
  docker exec -i "$Z" sh -c "cat > /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys" < "$DIR/chave.pub"
  for _ in $(seq 50); do docker exec "$Z" systemctl is-system-running 2>/dev/null | grep -qE 'running|degraded' && break; sleep 0.3; done
  for _ in $(seq 30); do nc -z 127.0.0.1 "$ZPORT" 2>/dev/null && break; sleep 0.3; done
  NVIM_TESTE_ZERADA="127.0.0.1:$ZPORT:$DIR/chave:$DIR/known_hosts:$Z" NVIM_TESTE_ZERADA_443=$((ZPORT - 1)) nvim --headless -u NONE -l tests/run.lua preparar
  exit $?
fi

docker build -q -t "$NAME" tests/vps >/dev/null
docker rm -f -v "$NAME" >/dev/null 2>&1 || true
WEB=${VPS_WEB:-18081} # porta publicada pelo teste de deploy (IP:porta)
# VPS_WEB_HOST=0.0.0.0: o site publicado fica visível na rede local
# (para o celular abrir; com NVIM_TESTE_CELULAR o teste confere de lá)
docker run -d --privileged -v /var/lib/docker --name "$NAME" -p "127.0.0.1:$PORT:22" -p "${VPS_WEB_HOST:-127.0.0.1}:$WEB:$WEB" "$NAME" >/dev/null
docker exec -i "$NAME" sh -c "cat > /home/deploy/.ssh/authorized_keys && chown -R deploy:deploy /home/deploy/.ssh && chmod 600 /home/deploy/.ssh/authorized_keys" < "$DIR/chave.pub"
for _ in $(seq 30); do nc -z 127.0.0.1 "$PORT" 2>/dev/null && break; sleep 0.3; done

if [[ ${1:-} == escola ]]; then
  # o servidor também escuta SSH na 443 (a alternativa que passa na escola)
  docker exec "$NAME" /usr/sbin/sshd -p 443
  # faixa própria: a automática (172.18.x) é a mesma que o Docker de dentro da VPS usa
  docker network rm nvim-escola >/dev/null 2>&1 || true
  docker network create --subnet 10.213.7.0/24 nvim-escola >/dev/null
  docker network connect nvim-escola "$NAME"
  docker build -q -t nvim-teste-escola tests/vps-escola >/dev/null
  NVIM_DIR=$(dirname "$(dirname "$(dirname "$(readlink -f "$(command -v nvim)")")")")
  docker rm -f nvim-teste-escola >/dev/null 2>&1 || true
  docker run --rm --name nvim-teste-escola --cap-add NET_ADMIN --network nvim-escola \
    -e ESCOLA_BLOQUEIO="${ESCOLA_BLOQUEIO:-drop}" \
    -e NVIM_TESTE_ESCOLA="$NAME:$DIR/chave:$DIR/known_hosts" \
    -v "$NVIM_DIR:$NVIM_DIR:ro" -v "$PWD:/cfg:ro" -v "$DIR:$DIR" \
    nvim-teste-escola "$(readlink -f "$(command -v nvim)")" --headless -u NONE -l /cfg/tests/run.lua escola
  exit $?
fi

if [[ ${1:-} == bancos ]]; then
  # as imagens que este PC já tem entram no Docker do servidor de teste (sem baixar de novo)
  declare -A IMG=([postgres]=postgres:16-alpine [mysql]=mysql:8.4 [mongodb]=mongo:8 [cassandra]=cassandra:5
    [oracle]=gvenzl/oracle-free:23-slim [sqlserver]=mcr.microsoft.com/mssql/server:2022-latest)
  for _ in $(seq 60); do docker exec "$NAME" docker info >/dev/null 2>&1 && break; sleep 0.5; done
  for b in ${2:-postgres mysql mongodb cassandra oracle sqlserver}; do
    for img in python:3.13-slim "${IMG[$b]}"; do
      docker exec "$NAME" docker image inspect "$img" >/dev/null 2>&1 && continue
      docker image inspect "$img" >/dev/null 2>&1 && docker save "$img" | docker exec -i "$NAME" docker load >/dev/null
    done
    NVIM_TESTE_BANCOS="127.0.0.1:$PORT:$DIR/chave:$DIR/known_hosts" SO_BANCO=$b nvim --headless -u NONE -l tests/run.lua bancos || FALHOU=1
    docker exec "$NAME" sh -c 'docker rm -f $(docker ps -aq) >/dev/null 2>&1; docker system prune -af --volumes >/dev/null 2>&1' || true
  done
  exit "${FALHOU:-0}"
fi

NVIM_TESTE_VPS="127.0.0.1:$PORT:$DIR/chave:$DIR/known_hosts" NVIM_TESTE_WEB=$WEB VPS_WEB_HOST=${VPS_WEB_HOST:-} nvim --headless -u NONE -l tests/run.lua remoto
