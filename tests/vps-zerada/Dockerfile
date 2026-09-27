# VPS "zerada" para testar o "Preparar servidor" (<leader>kb) e os scripts do
# SSH deste PC (<leader>kh) com systemd de verdade (tests/vps.sh preparar).
# Igual a uma VPS nova: Ubuntu com systemd, entra-se como root por chave e
# ainda não tem usuário, firewall, fail2ban nem Docker.
FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      systemd systemd-sysv openssh-server sudo iproute2 curl ca-certificates iptables \
 && rm -rf /var/lib/apt/lists/* \
 && sed -i 's/#\?PermitRootLogin .*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config \
 && mkdir -p /root/.ssh && chmod 700 /root/.ssh \
 && systemctl enable ssh
STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
