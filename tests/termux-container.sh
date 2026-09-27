#!/data/data/com.termux/files/usr/bin/bash
# Container de testes no celular (Termux) para a IA fazer testes de rede
# SEM tocar no resto do celular.
#
#   bash termux-container.sh           cria o container e limita a chave da IA
#   bash termux-container.sh remover   tira o acesso da IA e apaga o container
#
# O que fica garantido:
#   - a chave "claude-teste-termux" só consegue entrar DENTRO do container
#     "testes" (Debian no proot-distro, modo --isolated): não vê a home do
#     Termux, o armazenamento (/sdcard, fotos) nem os outros programas;
#   - essa chave não pode abrir túneis nem encaminhar portas (restrict);
#   - o SSH do Termux passa a aceitar só chave (sem senha);
#   - tudo continua dentro do app Termux (usuário comum do Android, sem root):
#     no pior caso, apagar o container ou reinstalar o Termux resolve.
set -e
NOME=testes
CHAVE='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINpg7lbbyhwXCFPMgeCDxsqT8XxvRucCJK11LVK2EBI1 claude-teste-termux'
AK=~/.ssh/authorized_keys
ENTRAR=~/.ssh/claude-entrar.sh
ROOTFS=$PREFIX/var/lib/proot-distro/installed-rootfs/$NOME
CFG=$PREFIX/etc/ssh/sshd_config

tirar_chave() { [ -f "$AK" ] && sed -i '/claude-teste-termux/d' "$AK" || true; }

if [ "${1:-}" = remover ]; then
  tirar_chave
  rm -f "$ENTRAR"
  [ -d "$ROOTFS" ] && proot-distro remove "$NOME"
  pkill sshd 2>/dev/null || true
  echo "pronto: acesso da IA removido, container apagado e SSH do Termux desligado"
  echo "(para usar o SSH do Termux de novo: sshd)"
  exit 0
fi

echo "== 1/4 programas do Termux (pode levar alguns minutos)"
# apt-get (não "pkg"/"apt": sem o aviso "apt does not have a stable CLI"),
# com a saída visível e sem perguntas (mantém arquivos de configuração que
# você já alterou)
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold proot-distro openssh

echo "== 2/4 container '$NOME' (Debian)"
if [ ! -d "$ROOTFS" ]; then
  proot-distro install --override-alias "$NOME" debian
fi
# ferramentas de rede só DENTRO do container
proot-distro login "$NOME" --isolated -- bash -c \
  "apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq curl iproute2 iputils-ping nmap dnsutils openssh-client netcat-openbsd >/dev/null && echo 'ferramentas instaladas'"

echo "== 3/4 chave da IA presa ao container"
mkdir -p ~/.ssh && chmod 700 ~/.ssh
cat > "$ENTRAR" <<EOF
#!/data/data/com.termux/files/usr/bin/sh
# Toda conexão da chave claude-teste-termux cai aqui: roda o comando pedido
# DENTRO do container "$NOME" (isolado), nunca no Termux.
exec proot-distro login $NOME --isolated -- /bin/bash -lc "\${SSH_ORIGINAL_COMMAND:-exec /bin/bash -l}"
EOF
chmod 700 "$ENTRAR"
tirar_chave # tira uma linha antiga sem restrição, se houver
echo "restrict,pty,command=\"$ENTRAR\" $CHAVE" >> "$AK"
chmod 600 "$AK"

echo "== 4/4 SSH do Termux só com chave"
touch "$CFG"
grep -q '^PasswordAuthentication no' "$CFG" || echo 'PasswordAuthentication no' >> "$CFG"
pkill sshd 2>/dev/null || true
sshd

echo
echo "pronto. usuário: $(whoami) · porta 8022"
echo "a IA entra só no container '$NOME'. Para cortar agora: pkill sshd"
echo "para desfazer tudo: bash $0 remover"
