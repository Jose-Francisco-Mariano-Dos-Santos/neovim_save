# VPS de mentira para testar os recursos remotos do Neovim (tests/vps.sh).
# Tem sshd, sudo sem senha para "deploy", rsync e Docker por dentro (o
# container roda com --privileged), para o deploy de verdade funcionar.
FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      openssh-server sudo iproute2 curl procps ca-certificates rsync docker.io docker-compose-v2 \
 && rm -rf /var/lib/apt/lists/* \
 && useradd -m -s /bin/bash -G docker deploy && echo 'deploy ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/deploy \
 && mkdir -p /run/sshd /home/deploy/.ssh && sed -i 's/#\?PasswordAuthentication .*/PasswordAuthentication no/' /etc/ssh/sshd_config
EXPOSE 22
# dockerd em segundo plano + sshd em primeiro
CMD ["sh", "-c", "dockerd >/var/log/dockerd.log 2>&1 & exec /usr/sbin/sshd -D -e"]
