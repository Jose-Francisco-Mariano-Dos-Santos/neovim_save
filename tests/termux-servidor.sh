#!/data/data/com.termux/files/usr/bin/bash
# Testa, do celular (Termux), o que o Neovim do PC não consegue testar sozinho:
# a rede entre os dois aparelhos, a porta SSH vista de fora, o login com a
# chave do celular, o site publicado por IP:porta e um túnel SSH.
#
# Uso:  bash termux-servidor.sh IP [usuário] [porta-ssh] [portas dos sites...]
#   ex: bash termux-servidor.sh 192.168.15.10 zezinho 22 8080
#
# Não muda nada no servidor: só lê (e o túnel é fechado no fim).

IP=${1:?"uso: bash $0 IP [usuário] [porta-ssh] [portas dos sites...]"}
USR=${2:-$(whoami)}
SSH_PORT=${3:-22}
shift $(($# < 3 ? $# : 3))
SITES=("$@")

ok=0
falhas=0
verde=$'\e[32m'
verm=$'\e[31m'
amar=$'\e[33m'
fim=$'\e[0m'
passou() {
  ok=$((ok + 1))
  echo "  ${verde}ok${fim}    $1"
}
falhou() {
  falhas=$((falhas + 1))
  echo "  ${verm}FALHA${fim} $1"
  [ -n "$2" ] && echo "        → $2"
}
aviso() { echo "  ${amar}aviso${fim} $1"; }
secao() { printf '\n== %s\n' "$1"; }

# porta TCP aberta? (bash puro: funciona sem nc)
porta_aberta() { timeout 5 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null; }

secao "Programas no Termux"
faltam=()
for p in ssh curl; do
  command -v $p >/dev/null || faltam+=("$p")
done
if [ ${#faltam[@]} -gt 0 ]; then
  echo "  faltam: ${faltam[*]} — instalando (pkg install openssh curl)..."
  pkg install -y openssh curl >/dev/null 2>&1
fi
command -v ssh >/dev/null && passou "ssh instalado" || falhou "ssh não instalado" "pkg install openssh"
command -v curl >/dev/null && passou "curl instalado" || falhou "curl não instalado" "pkg install curl"

secao "Rede"
MEU_IP=$(ip -4 addr 2>/dev/null | awk '/inet / && $2 !~ /^127\./ { sub("/.*", "", $2); print $2; exit }')
[ -z "$MEU_IP" ] && MEU_IP=$(ifconfig 2>/dev/null | awk '/inet / && $2 !~ /^127\./ { print $2; exit }')
echo "  este celular: ${MEU_IP:-?}   servidor: $IP"
case "$IP" in
  10.* | 192.168.* | 172.1[6-9].* | 172.2[0-9].* | 172.3[01].*)
    if [ -n "$MEU_IP" ] && [ "${MEU_IP%.*}" != "${IP%.*}" ]; then
      falhou "celular e servidor em redes diferentes (${MEU_IP%.*}.x e ${IP%.*}.x)" \
        "conecte o celular no mesmo Wi-Fi do servidor (dados móveis não alcançam IP de rede local)"
    else
      passou "mesma rede local (${IP%.*}.x)"
    fi
    ;;
  *) echo "  (IP público: a rede local não importa)" ;;
esac
if ping -c 2 -W 2 "$IP" >/dev/null 2>&1; then
  passou "ping responde"
else
  aviso "ping não responde (normal se o firewall bloqueia ping; o teste da porta abaixo é o que vale)"
fi

secao "Porta SSH ($IP:$SSH_PORT)"
if porta_aberta "$IP" "$SSH_PORT"; then
  passou "porta $SSH_PORT aberta"
else
  falhou "porta $SSH_PORT não responde" \
    "no PC: Neovim → <leader>kh → ligar SSH (ou: sudo systemctl start ssh); confira o IP com: ip -4 addr"
fi

secao "Chave SSH deste celular"
CHAVE=""
for k in ~/.ssh/id_ed25519 ~/.ssh/id_rsa; do
  [ -f "$k" ] && CHAVE=$k && break
done
if [ -z "$CHAVE" ]; then
  falhou "nenhuma chave em ~/.ssh" "crie com: ssh-keygen -t ed25519   (Enter em tudo)"
else
  passou "chave: $CHAVE"
  echo "        impressão digital: $(ssh-keygen -lf "$CHAVE.pub" 2>/dev/null | awk '{ print $2 }')"
  echo "        (no PC: <leader>kA mostra as chaves autorizadas; esta precisa estar lá)"
fi

secao "Login SSH como $USR (só com a chave, sem senha)"
SSH=(ssh -p "$SSH_PORT" -o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new "$USR@$IP")
saida=$("${SSH[@]}" 'echo LOGIN-OK; id -un; uname -sr; (docker ps >/dev/null 2>&1 && echo docker-ok) || echo docker-sem-acesso' 2>&1)
if echo "$saida" | grep -q LOGIN-OK; then
  passou "entrou como $(echo "$saida" | sed -n 2p) ($(echo "$saida" | sed -n 3p))"
  if echo "$saida" | grep -q docker-ok; then
    passou "usuário usa o Docker sem sudo"
  else
    aviso "o usuário não usa o Docker sem sudo (deploy em container pede: sudo usermod -aG docker $USR)"
  fi
  LOGIN=1
else
  case "$saida" in
    *"Permission denied"*)
      if [ "$USR" = root ]; then
        falhou "root recusado" "servidores com PermitRootLogin no não aceitam root: use o seu usuário (ex: bash $0 $IP zezinho)"
      else
        falhou "chave recusada" "autorize a chave deste celular: no PC, <leader>kA → a → receber por curl (ou colar)"
      fi
      ;;
    *"Connection refused"*) falhou "SSH recusado" "o SSH do PC está desligado ou a porta está errada" ;;
    *"timed out"* | *"No route"*) falhou "sem resposta" "servidor desligado, IP errado ou outra rede" ;;
    *"Host key verification failed"* | *"IDENTIFICATION HAS CHANGED"*)
      falhou "a chave do servidor mudou" "se foi reinstalado: ssh-keygen -R '[$IP]:$SSH_PORT' e tente de novo"
      ;;
    *) falhou "login falhou" "$(echo "$saida" | tail -n 2)" ;;
  esac
fi

secao "Sites publicados (IP:porta)"
if [ ${#SITES[@]} -eq 0 ]; then
  echo "  (nenhuma porta informada; ex: bash $0 $IP $USR $SSH_PORT 8080)"
fi
for p in "${SITES[@]}"; do
  cod=$(curl -s -m 8 -o /dev/null -w '%{http_code}' "http://$IP:$p/")
  if [ "$cod" = 200 ] || [ "${cod:0:1}" = 3 ]; then
    passou "http://$IP:$p responde ($cod)"
  elif [ "$cod" = 000 ]; then
    if [ -n "$LOGIN" ]; then
      dentro=$("${SSH[@]}" "curl -s -m 5 -o /dev/null -w '%{http_code}' http://127.0.0.1:$p/" 2>/dev/null)
      # em qual endereço a porta escuta: 127.0.0.1/::1 = só o próprio PC entra
      ends=$("${SSH[@]}" "ss -tlnH 2>/dev/null | awk '{print \$4}' | grep -E ':$p\$'" 2>/dev/null)
      fw=$("${SSH[@]}" "grep -qs '^ENABLED=yes' /etc/ufw/ufw.conf && echo ufw; systemctl is-active --quiet firewalld 2>/dev/null && echo firewalld" 2>/dev/null)
      if [ "$dentro" = 200 ] || [ "${dentro:0:1}" = 3 ]; then
        if [ -n "$ends" ] && ! echo "$ends" | grep -qvE '^(127\.|\[::1\]|\[::ffff:127\.)'; then
          falhou "http://$IP:$p não abre daqui: a app só aceita conexões do próprio PC ($(echo $ends | tr '\n' ' '))" \
            "não é firewall. Use o túnel (abaixo) ou faça a app escutar em 0.0.0.0 (Live Server/servidores de dev: opção host)"
        elif [ -n "$fw" ]; then
          falhou "http://$IP:$p não abre daqui, mas funciona dentro do servidor (escuta em $(echo $ends | tr '\n' ' '))" \
            "firewall ($fw) bloqueando: no PC, sudo ufw allow $p/tcp (ou publique de novo pelo Neovim)"
        else
          falhou "http://$IP:$p não abre daqui; a app escuta na rede e não há firewall ligado no PC" \
            "o roteador pode estar isolando aparelhos (\"isolamento de clientes\"/rede de convidados) ou há outro firewall"
        fi
      else
        falhou "http://$IP:$p não responde nem dentro do servidor" \
          "a app não está rodando: Neovim → <leader>kw → Logs ao vivo (ou Deploy agora)"
      fi
    else
      falhou "http://$IP:$p não responde" "app parada ou firewall; sem login SSH não dá para ver de dentro"
    fi
  else
    aviso "http://$IP:$p respondeu $cod (o servidor está no ar; confira a página)"
  fi
done

secao "Túnel SSH (porta do servidor → este celular)"
if [ -z "$LOGIN" ]; then
  echo "  (pulado: precisa do login SSH funcionando)"
elif [ ${#SITES[@]} -eq 0 ]; then
  echo "  (pulado: informe a porta de um site para testar o túnel)"
else
  LOCAL=$((20000 + RANDOM % 20000))
  "${SSH[@]}" -N -o ExitOnForwardFailure=yes -L "$LOCAL:127.0.0.1:${SITES[0]}" &
  TPID=$!
  sleep 3
  cod=$(curl -s -m 8 -o /dev/null -w '%{http_code}' "http://127.0.0.1:$LOCAL/")
  kill $TPID 2>/dev/null
  wait $TPID 2>/dev/null
  if [ "$cod" = 200 ] || [ "${cod:0:1}" = 3 ]; then
    passou "localhost:$LOCAL → servidor 127.0.0.1:${SITES[0]} ($cod)"
  else
    falhou "túnel não trouxe o site (código $cod)" "confira se a app escuta em 127.0.0.1:${SITES[0]} no servidor"
  fi
fi

printf '\n%d ok, %d falha(s)\n' "$ok" "$falhas"
[ "$falhas" -eq 0 ]
