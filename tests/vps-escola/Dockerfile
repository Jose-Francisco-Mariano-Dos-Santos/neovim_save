# "PC na rede da escola" (tests/vps.sh escola): o Neovim roda aqui dentro com
# um firewall de saída igual ao de escolas/empresas/Wi-Fi público — só DNS e
# as portas 80/443 (TCP) saem. O Neovim é o do PC (montado em /opt/nvim).
FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      openssh-client curl ca-certificates iptables iproute2 netcat-openbsd \
 && rm -rf /var/lib/apt/lists/*
COPY escola.sh /escola.sh
ENTRYPOINT ["sh", "/escola.sh"]
