#!/usr/bin/env bash
# DevCheck das placas em Linux "zerado": em cada distro (um container por
# gerenciador de pacotes) roda o que o DevCheck manda instalar e depois usa o
# PlatformIO de verdade. Nada é instalado neste PC. Precisa de Docker e internet.
#
#   bash tests/placas.sh              apt, dnf, pacman e zypper
#   bash tests/placas.sh apt          só um
#   MODO=rapido bash tests/placas.sh  sem baixar compilador (padrão: uno só no apt)
set -uo pipefail
cd "$(dirname "$0")/.."
NVIM_BIN=$(readlink -f "$(command -v nvim)")
NVIM_DIR=$(dirname "$(dirname "$(dirname "$NVIM_BIN")")")

# gerenciador  imagem  como instalar o sudo (o resto é o DevCheck que instala)
DISTROS="\
apt ubuntu:24.04 apt-get update -qq && apt-get install -y -qq sudo ca-certificates >/dev/null
dnf fedora:latest dnf install -y -q sudo shadow-utils util-linux >/dev/null
pacman archlinux:latest pacman -Sy --noconfirm --needed sudo >/dev/null
zypper opensuse/tumbleweed:latest zypper -n -q install sudo shadow system-group-hardware >/dev/null"

FALHOU=""
while read -r pm imagem preparo; do
  [[ -n "${1:-}" && "$1" != "$pm" ]] && continue
  modo="${MODO:-$([[ $pm == apt ]] && echo uno || echo rapido)}"
  echo
  echo "################ $pm ($imagem) · modo $modo"
  # usuário comum com sudo, como numa máquina de verdade; a config entra no mesmo caminho, só leitura
  docker run --rm -i -v "$NVIM_DIR:$NVIM_DIR:ro" -v "$PWD:$PWD:ro" "$imagem" bash -euc "
    $preparo
    useradd -m dev
    echo 'dev ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/dev
    su -l dev -c '
      set -e
      \"$NVIM_BIN\" -l \"$PWD/tests/placas.lua\"
      export PATH=\"\$HOME/.local/bin:\$PATH\"
      command -v esp >/dev/null && echo \"  ok    esp no PATH (link para o bin/esp da config)\"
      bash \"$PWD/tests/placas-real.sh\" $modo
    '
  " </dev/null || FALHOU="$FALHOU $pm"
done <<<"$DISTROS"

echo
if [[ -n "$FALHOU" ]]; then
  echo "FALHOU em:$FALHOU"
  exit 1
fi
echo "DevCheck das placas: tudo certo nas distros testadas"
