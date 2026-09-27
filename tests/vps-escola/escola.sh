#!/bin/sh
# Firewall de saída "de escola". ESCOLA_BLOQUEIO=drop (padrão: o pacote some
# e a conexão espera até desistir) ou reject (recusa na hora).
set -e
iptables -A OUTPUT -o lo -j ACCEPT
iptables -A OUTPUT -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A OUTPUT -p udp --dport 53 -j ACCEPT
iptables -A OUTPUT -p tcp --dport 53 -j ACCEPT
iptables -A OUTPUT -p tcp -m multiport --dports 80,443 -j ACCEPT
if [ "${ESCOLA_BLOQUEIO:-drop}" = reject ]; then
  iptables -A OUTPUT -p tcp -j REJECT --reject-with tcp-reset
  iptables -A OUTPUT -j REJECT
else
  iptables -P OUTPUT DROP
fi
exec "$@"
