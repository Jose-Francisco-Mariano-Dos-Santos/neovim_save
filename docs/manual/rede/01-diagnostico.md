# Diagnóstico de rede

[← Manual](../00-indice.md) · Guia: [Independência de rede](../../guias/18-independencia-de-rede.md)

> [!NOTE]
> `<leader>kin`, `<leader>kis` e `<leader>kp` mostram o estado. Quando algo não
> conecta, vá **por camadas**: a primeira que falha é o problema.

## A escada

| # | Pergunta | Comando | Falhou? |
|---:|---|---|---|
| 1 | tenho IP? | `ip -br a` | cabo, Wi-Fi, DHCP |
| 2 | alcanço o roteador? | `ping -c 3 $(ip r \| awk '/default/{print $3; exit}')` | rede local |
| 3 | saio para a internet? | `ping -c 3 1.1.1.1` | roteador ou provedor (alguns bloqueiam ping) |
| 4 | o nome resolve? | `getent hosts exemplo.com` | DNS |
| 5 | a porta abre? | `nc -vz exemplo.com 443` | firewall, serviço parado |
| 6 | o TLS fecha? | `curl -vI https://exemplo.com` | certificado, relógio errado |
| 7 | a app responde? | `curl -i https://exemplo.com/health` | a aplicação |

> [!TIP]
> Na porta: **recusou na hora** = a máquina existe e ninguém escuta. **Ficou
> esperando** = algo descarta no caminho, quase sempre firewall.

## Portas e conexões: `ss`

| Comando | Mostra |
|---|---|
| `ss -tlnp` | quem escuta em TCP (`-u` para UDP); `sudo` mostra os de outros usuários |
| `ss -tnp state established` | conexões abertas |
| `ss -tn dst 1.2.3.4` | com um endereço |
| `ss -s` | resumo |

| Endereço | Quem alcança |
|---|---|
| `127.0.0.1:8080` | só este PC |
| `0.0.0.0:8080` ou `*:8080` | qualquer um na rede |
| `192.168.0.10:8080` | quem chega por essa interface |

## Endereços e rotas: `ip`

| Comando | Mostra |
|---|---|
| `ip -br a` | interfaces e IPs, resumido |
| `ip r` | rotas |
| `ip r get 8.8.8.8` | **por qual** interface sairia (ótimo com VPN ligada) |
| `ip neigh` | aparelhos vistos na rede local |
| `ip -s link show wlp2s0` | erros e descartes |

## DNS: `dig`

| Comando | Faz |
|---|---|
| `dig +short exemplo.com` | só o IP |
| `dig exemplo.com MX` | outro tipo: `AAAA`, `TXT`, `NS`, `CNAME` |
| `dig @1.1.1.1 exemplo.com` | pergunta a outro servidor: compare com o seu |
| `dig +trace exemplo.com` | desde a raiz |
| `dig -x 1.2.3.4` | do IP para o nome |
| `resolvectl status` | qual DNS cada interface usa |

"Mudei o DNS e não atualizou": o segundo campo da resposta é o TTL, em segundos.
Antes de uma mudança, baixe o TTL na véspera. O `/etc/hosts` vale **antes** do DNS, e
o `dig` não o lê; o `getent` lê.

## TLS

```sh
openssl s_client -connect exemplo.com:443 -servername exemplo.com </dev/null 2>/dev/null \
  | openssl x509 -noout -dates -subject -issuer
```

| Mensagem | Causa |
|---|---|
| `certificate has expired` | venceu, ou o **relógio** deste PC está errado |
| `unable to get local issuer certificate` | o servidor não enviou o certificado intermediário |
| `hostname mismatch` | certificado de outro domínio |

## Caminho e velocidade

| Comando | Faz |
|---|---|
| `mtr -rwc 50 exemplo.com` | perda e atraso em cada salto |
| `tracepath exemplo.com` | o caminho, sem administrador |
| `iperf3 -s` lá, `iperf3 -c IP` aqui | velocidade real entre duas máquinas (`-R` inverte) |

Perda num salto do meio que **não** continua até o fim é normal: aquele roteador só
não prioriza responder.

## Capturar: `tcpdump`

```sh
sudo tcpdump -ni any port 8080                    # chega alguma coisa?
sudo tcpdump -ni any -w cap.pcap host 1.2.3.4     # grava para abrir no Wireshark
```

Rode no **servidor** enquanto tenta conectar: não apareceu nada, o bloqueio é antes
dele. Apareceu e ninguém respondeu, é nele. Capture só na sua rede.

## Pratique

- [ ] Suba a escada inteira com um site que funciona
- [ ] Ache qual programa usa uma porta com `ss`
- [ ] Compare a resposta do seu DNS com a do `1.1.1.1`

---

[← GitHub Actions](../servidores/07-github-actions.md) · [Manual](../00-indice.md) · [Túneis →](02-tuneis.md)
