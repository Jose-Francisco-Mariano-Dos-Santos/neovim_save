#!/usr/bin/env bash
# Servidor de mentira (container com sshd) para testar os recursos remotos
# (SSH, túneis, portas, serviços, deploy) sem mexer em nenhum servidor real.
#
#   bash tests/vps.sh            sobe o container e roda os testes remotos
#   bash tests/vps.sh preparar   VPS "zerada" com systemd: "Preparar servidor"
#                                (usuário, SSH, ufw, fail2ban, Docker) e os
#                                scripts do SSH deste PC. Precisa de internet.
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
  for n in "$NAME" nvim-teste-zerada; do
    docker rm -f -v "$n" >/dev/null 2>&1 && echo "container $n apagado"
  done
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
    --tmpfs /run --tmpfs /run/lock --name "$Z" -p "127.0.0.1:$ZPORT:22" "$Z" >/dev/null
  docker exec -i "$Z" sh -c "cat > /root/.ssh/authorized_keys && chmod 600 /root/.ssh/authorized_keys" < "$DIR/chave.pub"
  for _ in $(seq 50); do docker exec "$Z" systemctl is-system-running 2>/dev/null | grep -qE 'running|degraded' && break; sleep 0.3; done
  for _ in $(seq 30); do nc -z 127.0.0.1 "$ZPORT" 2>/dev/null && break; sleep 0.3; done
  NVIM_TESTE_ZERADA="127.0.0.1:$ZPORT:$DIR/chave:$DIR/known_hosts:$Z" nvim --headless -u NONE -l tests/run.lua preparar
  exit $?
fi

docker build -q -t "$NAME" tests/vps >/dev/null
docker rm -f -v "$NAME" >/dev/null 2>&1 || true
WEB=${VPS_WEB:-18081} # porta publicada pelo teste de deploy (IP:porta)
docker run -d --privileged -v /var/lib/docker --name "$NAME" -p "127.0.0.1:$PORT:22" -p "127.0.0.1:$WEB:$WEB" "$NAME" >/dev/null
docker exec -i "$NAME" sh -c "cat > /home/deploy/.ssh/authorized_keys && chown -R deploy:deploy /home/deploy/.ssh && chmod 600 /home/deploy/.ssh/authorized_keys" < "$DIR/chave.pub"
for _ in $(seq 30); do nc -z 127.0.0.1 "$PORT" 2>/dev/null && break; sleep 0.3; done

NVIM_TESTE_VPS="127.0.0.1:$PORT:$DIR/chave:$DIR/known_hosts" NVIM_TESTE_WEB=$WEB nvim --headless -u NONE -l tests/run.lua remoto
